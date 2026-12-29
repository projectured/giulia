# The files of the machine as inputs of a test: which tests run again after an edit, after a change of a file, and for another agent.

load_helpers("Example", "FileComparison", "InstanceUse", "NewServerUse", "ServerUse")

using Sockets

const INPUT_PROGRAM = """
    function read_person()::String
        return read("person.json", String)
    end

    function add_step(x::Int)::Int
        return x + 1
    end

    function test_read()
        return read_person() == "{}"
    end

    function test_size()
        return filesize("person.json") == 2 && isfile("person.json")
    end

    function test_status()
        return stat("person.json").size == 2
    end

    function test_list()
        return readdir("examples") == ["a.txt"]
    end

    function test_missing()
        return !ispath("later.txt")
    end

    function test_folder()
        return isabspath(pwd())
    end

    function test_task()
        return fetch(@async add_step(1))::Int > 1
    end

    function test_plain()
        return 1 + 1 == 2
    end

    function test_outside()
        declares(outside_effect)
        return isfile("person.json")
    end
    """

"Make the folder of an agent with the files of the tests."
function make_agent_folder(path)
    mkpath(joinpath(path, "examples"))
    write(joinpath(path, "person.json"), "{}")
    write(joinpath(path, "examples", "a.txt"), "a")
    return path
end

"""
Do edits and changes of files, one after the other, and send `test` after each one. Return for each step its name, the tests that ran, and the tests that did not pass. `send`
sends a command to a server from the working folder of this process.
"""
function follow_steps(send, place)
    first_folder, second_folder = make_agent_folder(joinpath(place, "first")), joinpath(place, "second")
    steps = []
    function look(name, folder = first_folder)
        answer = cd(() -> send("test", "main"), folder)
        value = first(read_json_value(answer))
        haskey(value, "ran") || error(answer)
        push!(steps, (name, sort!(map(test -> chopsuffix(chopprefix(test, "test_"), "()"), value["ran"])), sort!([problem["test"] for problem in value["problems"]])))
    end
    "The tests that the edit runs. Only their number is in its answer, and the next `test` finds their results."
    function set(name, text)
        value = first(read_json_value(cd(() -> send("set", "main"; input = text), first_folder)))
        value["errors"] == [] && haskey(value["tests"], "ran_count") || error("the edit did not run its tests: ", value)
        push!(steps, (name, value["tests"]["ran_count"], []))
    end
    change(file, text) = write(joinpath(first_folder, file), text)
    set("the program", replace(FILE_LIBRARY, r"\A(#.*\n)+\n" => "") * "\n" * INPUT_PROGRAM)
    look("nothing")
    set("a function that no test uses", "function use_nothing(x::Int)::Int\n return x\nend\n")
    set("the body of a task", "function add_step(x::Int)::Int\n return x + 2\nend\n")
    change("person.json", "[]")
    look("other bytes of the same number")
    touch(joinpath(first_folder, "person.json"))
    look("another time of the file")
    change("person.json", "{}")
    look("the old bytes")
    change("examples/b.txt", "b")
    look("one more file in a folder")
    rm(joinpath(first_folder, "examples/b.txt"))
    look("the old names")
    change("later.txt", "")
    look("a file that did not exist")
    rm(joinpath(first_folder, "later.txt"))
    look("the file is gone")
    cp(first_folder, second_folder)
    look("another agent with equal files", second_folder)
    change("person.json", "{ }")
    look("the files of another agent are other ones", second_folder)
    look("a longer file")
    return steps
end

# The result of `test_outside` stays in each step, because only a name of its record or `--again-outside` makes it run again.
const INPUT_STEPS = [
    ("the program", 9, []), ("nothing", [], []), ("a function that no test uses", 0, []), ("the body of a task", 1, []),
    ("other bytes of the same number", ["read", "status"], ["test_read()"]), ("another time of the file", ["status"], ["test_read()"]),
    ("the old bytes", ["status"], []), ("one more file in a folder", ["list"], ["test_list()"]), ("the old names", [], []),
    ("a file that did not exist", ["missing"], ["test_missing()"]), ("the file is gone", [], []),
    ("another agent with equal files", ["folder", "status"], []), ("the files of another agent are other ones", [], []),
    ("a longer file", ["read", "size", "status"], ["test_read()", "test_size()", "test_status()"])]

@testset "a kept result holds as long as each file that the test asked about gives the same answer" begin
    # The command `giulia` sends the folder of the agent to both servers.
    mktempdir() do place
        with_open_server() do _, send
            steps = follow_steps((arguments...; options...) -> last(send(arguments...; options...)), place)
            foreach((step, expected) -> @test(step == expected), steps, INPUT_STEPS)
        end
    end
    mktempdir() do place
        temporary = mkdir(joinpath(place, "temporary"))
        withenv(() -> with_new_server(mkdir(joinpath(place, "store"))) do send
            ask(arguments...; options...) = last(send(arguments...; options...))
            steps = follow_steps(ask, place)
            foreach((step, expected) -> @test(step == expected), steps, INPUT_STEPS)
            ran(folder) = first(read_json_value(cd(() -> ask("test", "main"), joinpath(place, folder))))["ran"]
            # A collect keeps the results that hold for the agent that asks for it.
            cd(() -> ask("collect"), joinpath(place, "first"))
            @test ran("first") == []
            @test ran("second") != [] && ran("second") == []
            # The agent can delete its folder while it works there. A relative path then starts at `/`.
            gone = mkdir(joinpath(place, "gone"))
            answers = cd(gone) do
                rm(gone)
                [ask("test", "main"), ask("test", "main", "--again-outside")]
            end
            get_problems(answer) = sort!([problem["test"] for problem in first(read_json_value(answer))["problems"]])
            @test get_problems(answers[1]) == ["test_list()", "test_read()", "test_size()", "test_status()"]
            @test get_problems(answers[2]) == ["test_outside()"]
            # A file that changes during the test: the result has both answers, so it holds for no later request.
            write(joinpath(place, "first", "person.json"), "{}")
            text = "function test_change()\n text = read_person()\n mktempdir()\n while read_person() == text\n end\n return true\nend\n"
            task = Threads.@spawn cd(() -> ask("set", "main"; input = text), joinpath(place, "first"))
            @test timedwait(() -> !isempty(readdir(temporary)), 20.0; pollint = 0.002) == :ok
            write(joinpath(place, "first", "person.json"), "{ }")
            @test contains(fetch(task), "\"errors\": []")
            for _ in 1:2
                @test "test_change()" in ran("first")
            end
        end, "TMPDIR" => temporary)
    end
end

"Send a request as a client that sends no folder: the number of its texts is positive. Return the answer."
function ask_without_folder(folder, arguments...; input = "")
    text = join(argument * '\0' for argument in arguments) * input
    connection = Sockets.connect(joinpath(folder, "socket"))
    # One write: the server can end the connection when it has the whole request, and a write after that has an error.
    write(connection, [reinterpret(UInt8, [sizeof(text), length(arguments)]); codeunits(text)])
    return String(read(connection))
end

"Check that the server of a folder refuses each request without the folder of the agent, and that the program stays."
function check_old_client(send, folder)
    send("set", "main"; input = "function one()\n    return 1\nend\n\nfunction two()\n    return 2\nend\n")
    program = last(send("show", "main"))
    refusal = "1{\"error\": \"this giulia is older than its server: start the server again, and it writes the right giulia into the folder of the store\"}\n"
    # Without the refusal, the server takes the last argument as the folder, and `show main one` shows the whole program.
    for (arguments, input) in ((["show", "main", "one"], ""), (["set", "main"], "function one()\n    return 3\nend\n"), (["branch", "other", "main"], ""), ([], ""))
        @test ask_without_folder(folder, arguments...; input) == refusal
    end
    # An input that is larger than what a connection holds: the server reads all of it, so the client gets the answer and no error.
    @test ask_without_folder(folder, "set", "main"; input = "# a comment\n"^100_000) == refusal
    @test last(send("show", "main")) == program && first(send("show", "other")) == 1
end

@testset "a client that sends no folder gets one sentence, and changes nothing" begin
    with_open_server((server, send) -> check_old_client(send, dirname(server.runtime_path)))
    mktempdir(folder -> with_new_server(send -> check_old_client(send, folder), folder))
end

@testset "a test sees one version of a file at each open, and a pipe is no input" begin
    text = """
        function read_whole(path::String)::String
            return string(length(read(path)), " ", filesize(path), " ", isdir(path))
        end
        function read_parts(path::String)::String
            file = call_system(:openread, path)
            bytes = Vector{UInt8}(undef, 3)
            numbers = Vector{Int}(undef, 14)
            results = [call_system(:pread, file, bytes, 1), call_system(:fstat, file, numbers), call_system(:pwrite, file, "x", 0), call_system(:ftruncate, file, 0),
                       call_system(:lseek, file, 4), call_system(:lseek, file, -1), call_system(:close, file), call_system(:close, file)]
            texts = String[]
            for result in results
                push!(texts, string(result))
            end
            return string(String(copy(bytes)), " ", numbers[8], " ", join(texts, ","))
        end
        function read_folder(path::String)::String
            file = call_system(:openread, path)
            return string(call_system(:pread, file, Vector{UInt8}(undef, 8), 0), " ", join(readdir(path), ","), " ", basename(realpath(path)))
        end
        """
    program = compile_program(replace(FILE_LIBRARY, r"\A(#.*\n)+\n" => "") * "\n" * text)
    ask(name, path) = (result = only(run_calls(program, [name => path]; has_test_clock = true)); result.text)
    mktempdir() do folder
        path = joinpath(folder, "a.txt")
        write(path, "text of a file")
        symlink("a.txt", joinpath(folder, "link"))
        @test ask("read_whole", path) == ask("read_whole", joinpath(folder, "link")) == "14 14 false"
        @test ask("read_parts", path) == "ext 14 3,0,-9,-22,4,4,0,-9"
        @test ask("read_folder", folder) == "-21 a.txt,link $(basename(realpath(folder)))"
        write(joinpath(folder, "empty"), "")
        @test ask("read_whole", joinpath(folder, "empty")) == "0 0 false"
        @test contains(ask("read_whole", joinpath(folder, "none")), "opening file")
        run(`mkfifo $folder/pipe`)
        @test endswith(ask("read_whole", joinpath(folder, "pipe")), "its run called `openread` with the path $folder/pipe, which is no file and no folder")
        run(`truncate -s 1073741825 $folder/large`)
        @test endswith(ask("read_whole", joinpath(folder, "large")), "with the path $folder/large, which has more than 1 GB")
    end
end
