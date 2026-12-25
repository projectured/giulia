# The outside of a program through `call_system`: a task that waits until an open file is ready, the environment, the process, and the text for the standard
# error output. The tests of `call_system` in `FileTest.jl` have the calls for files.

load_helpers("InstanceUse", "LanguageRun", "LanguageText", "NewServerUse")

# Each function gets the path of a pipe with a name. An open for reads and writes together (2) does not wait for another process, and with 2048 no call on the
# file waits. The events of a wait: 1 for bytes to read, 4 for room for more bytes.
const WAIT_TEXT = TEXT_FUNCTIONS * """
    const FAULT = "the wait ends"

    function show_number(number::Int)
        return make_number_text(number)
    end
    function open_pipe(path::String)
        return call_system(:open, path, 2 + 2048, 0)
    end
    # What a wait gives, and the text that is there after it.
    function read_ready(file::Int)
        events = call_system(:poll, file, 1)
        bytes = Vector{UInt8}(undef, 100)
        if events < 0 || call_system(:pread, file, bytes, -1) < 0
            return show_number(events)
        end
        return combine_texts([show_number(events), " ", String(copy(bytes))])
    end
    function start_reader(log::Vector{String}, file::Int)
        return @async begin
            push!(log, "wait")
            push!(log, read_ready(file))
        end
    end

    # The other task runs during the wait, and its write ends the wait.
    function run_write(path::String)
        file = open_pipe(path)
        log = String[]
        reader = start_reader(log, file)
        yield()
        push!(log, "write")
        push!(log, show_number(call_system(:write, file, "some text", 5)))
        wait(reader)
        return join_texts(log, ",")
    end
    # The first task waits, and another one ends the wait after a sleep, when no task could run.
    function run_first(path::String)
        file = open_pipe(path)
        writer = @async begin
            sleep(0.002)
            call_system(:write, file, UInt8[97, 98, 99], 1)
        end
        text = read_ready(file)
        wait(writer)
        return text
    end
    function run_close(path::String)
        file = open_pipe(path)
        log = String[]
        reader = start_reader(log, file)
        other = start_reader(log, file)
        sleep(0.002)
        push!(log, show_number(call_system(:close, file)))
        wait(reader)
        wait(other)
        push!(log, read_ready(file))
        push!(log, read_ready(-1))
        push!(log, read_ready(4294967296))
        return join_texts(log, ",")
    end
    # A sleep ends before the wait does, and a task with its time before a task with a later one.
    function run_sleeps(path::String)
        file = open_pipe(path)
        log = String[]
        reader = start_reader(log, file)
        late = @async begin
            sleep(0.006)
            push!(log, "late")
            call_system(:write, file, "x", 0)
        end
        early = @async begin
            sleep(0.002)
            push!(log, "early")
        end
        wait(reader)
        wait(early)
        wait(late)
        return join_texts(log, ",")
    end
    # All tasks that wait for one file go on, and one of them reads the text.
    function run_many(path::String)
        file = open_pipe(path)
        counts = [0, 0]
        tasks = Task[]
        for index in 1:200
            push!(tasks, @async begin
                events = call_system(:poll, file, 1)
                counts[1] = counts[1] + events
                bytes = Vector{UInt8}(undef, 10)
                if call_system(:pread, file, bytes, -1) > 0
                    counts[2] = counts[2] + length(bytes)
                end
            end)
        end
        sleep(0.002)
        call_system(:write, file, "four", 0)
        for task in tasks
            wait(task)
        end
        return combine_texts([show_number(counts[1]), " ", show_number(counts[2])])
    end
    # A task that always has work gives the others a turn with `yield`, and the wait ends soon then.
    function run_busy(path::String)
        file = open_pipe(path)
        found = String[]
        reader = @async push!(found, read_ready(file))
        yield()
        call_system(:write, file, "busy", 0)
        start = time_ns()
        while length(found) == 0 && time_ns() - start < UInt64(5000000000)
            yield()
        end
        return found[1]
    end
    # A search for the values in use reaches the values of a task that waits for a file.
    function run_search(path::String)
        file = open_pipe(path)
        tasks = Task[]
        for index in 1:20
            push!(tasks, @async begin
                texts = [combine_texts(["text ", show_number(index)])]
                call_system(:poll, file, 1)
                return ncodeunits(texts[1])
            end)
        end
        sleep(0.001)
        for index in 1:5
            GC.gc()
            texts = [combine_texts(["other ", show_number(index)])]
        end
        call_system(:write, file, "x", 0)
        total = 0
        for task in tasks
            total = total + fetch(task)::Int
        end
        return show_number(total)
    end
    function wait_or_catch(file::Int)
        try
            return show_number(call_system(:poll, file, 1))
        catch exception
            if exception isa ErrorException
                return exception.msg
            end
            return "another exception"
        end
    end
    function run_failure(path::String)
        file = open_pipe(path)
        reader = @async wait_or_catch(file)
        yield()
        schedule(reader, ErrorException(FAULT); error = true)
        return fetch(reader)::String
    end
    # A pipe takes 65,536 bytes, or fewer when a person has many pipes. The write that finds no room says so, and a wait for room ends when another task reads.
    function run_full(path::String)
        file = open_pipe(path)
        bytes = Vector{UInt8}(undef, 100000)
        log = String[]
        count = call_system(:write, file, bytes, 0)
        push!(log, string(count > 0 && count <= 65536))
        push!(log, show_number(call_system(:write, file, bytes, count)))
        reader = @async begin
            part = Vector{UInt8}(undef, 65536)
            return call_system(:pread, file, part, -1)
        end
        push!(log, show_number(call_system(:poll, file, 4)))
        push!(log, show_number(fetch(reader)::Int - count))
        written = call_system(:write, file, bytes, count)
        push!(log, string(written == count || written == 100000 - count))
        push!(log, show_number(call_system(:write, file, bytes, 100000)))
        push!(log, show_number(call_system(:write, file, bytes, 100001)))
        push!(log, show_number(call_system(:write, file, "text", -1)))
        push!(log, show_number(call_system(:write, 99, "text", 0)))
        return join_texts(log, ",")
    end
    # Nothing ends this wait, so the limit of the run does.
    function run_endless(path::String)
        return show_number(call_system(:poll, open_pipe(path), 1))
    end
    """

@testset "a task waits until an open file is ready, and the other tasks run" begin
    calls = ["run_write" => "wait,write,4,1 text", "run_first" => "1 bc", "run_close" => "wait,wait,0,-9,-9,-9,-9,-9", "run_sleeps" => "wait,early,late,1 x", "run_many" => "200 4",
             "run_busy" => "1 busy", "run_search" => "131", "run_failure" => "the wait ends", "run_full" => "true,-11,4,0,true,0,-22,-22,-9"]
    for settings in ((;), (; copy_limit = 0), (; safety_level = 2))
        program = compile_program(WAIT_TEXT; settings...)
        mktempdir() do folder
            paths = [joinpath(folder, name) for (name, _) in calls]
            foreach(path -> run(`mkfifo $path`), paths)
            results = run_calls(program, [name => path for ((name, _), path) in zip(calls, paths)])
            @test (settings, setdiff([name => result.text for ((name, _), result) in zip(calls, results)], calls)) == (settings, [])
            # The run after a stop starts without the task that waited.
            results = run_calls(program, ["run_endless" => first(paths), "run_first" => paths[2]]; time_limit = 0.1)
            @test results[1].outcome == Giulia.time_over && results[2].text == "1 bc"
        end
    end
end

const ENVIRONMENT_TEXT = TEXT_FUNCTIONS * """
    function show_number(number::Int)
        return make_number_text(number)
    end
    function find_variable(name::String)
        bytes = Vector{UInt8}(undef, 0)
        size = call_system(:getenv, name, bytes)
        if size < 0
            return show_number(size)
        end
        bytes = Vector{UInt8}(undef, size)
        call_system(:getenv, name, bytes)
        return combine_texts([show_number(size), ":", String(copy(bytes))])
    end
    function run_variables(name::String)
        log = [find_variable(name)]
        push!(log, show_number(call_system(:setenv, name, "a value")))
        push!(log, find_variable(name))
        push!(log, show_number(call_system(:setenv, name, "")))
        push!(log, find_variable(name))
        push!(log, show_number(call_system(:unsetenv, name)))
        push!(log, show_number(call_system(:unsetenv, name)))
        push!(log, find_variable(name))
        push!(log, show_number(call_system(:setenv, "", "x")))
        push!(log, show_number(call_system(:setenv, "a=b", "x")))
        push!(log, show_number(call_system(:setenv, name, String(copy(UInt8[97, 0])))))
        return join_texts(log, ",")
    end
    function run_list(text::String)
        few = UInt8[1]
        size = call_system(:environ, few)
        bytes = Vector{UInt8}(undef, size + 10)
        call_system(:environ, bytes)
        if length(few) == 1 && length(bytes) == size
            return String(copy(bytes))
        end
        return "wrong"
    end
    function run_process(text::String)
        return show_number(call_system(:getpid))
    end
    function run_error_text(text::String)
        return show_number(call_system(:print_error, text))
    end
    """

@testset "the environment and the number of the process" begin
    program = compile_program(ENVIRONMENT_TEXT)
    calls = ["run_variables" => "GIULIA_TEST_VARIABLE", "run_list" => "", "run_process" => "", "run_error_text" => "nobody reads it"]
    variables, list, number, written = withenv(() -> [result.text for result in run_calls(program, calls)], "GIULIA_TEST_VARIABLE" => "first")
    @test variables == "5:first,0,7:a value,0,0:,0,0,-2,-22,-22,-4096"
    expected = withenv(() -> Set("$name=$value" for (name, value) in ENV), "GIULIA_TEST_VARIABLE" => "first")
    # A test that fails prints its values, and an environment can hold a secret.
    is_equal = Set(split(list, '\0'; keepempty = false)) == expected
    @test is_equal
    @test parse(Int, number) != getpid() && parse(Int, number) > 1
    @test written == "0"
end

const TEST_PROGRAM = """
    function find_home()
        bytes = Vector{UInt8}(undef, 1000)
        return call_system(:getenv, "HOME", bytes)
    end
    function test_home()
        return find_home() > 0
    end
    function test_wait()
        return call_system(:poll, 99, 1) == -9
    end
    function test_error_text()
        call_system(:print_error, "to the person\\n")
        println("a line")
        return call_system(:print_error, "é \\"end\\"") == 0
    end
    """

@testset "a test reaches the outside only with the statement, and a text for the error output is no such effect" begin
    with_both_servers() do ask
        find_messages(answer) = [match[1] => match[2] for match in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\": \"([^\"]*)\"", answer)]
        messages = find_messages(ask("set"; input = TEST_PROGRAM))
        @test first.(messages) == ["test_home()", "test_wait()"] && all(message -> contains(last(message), "`call_system` has an effect outside of the program"), messages)
        for name in ("test_home()", "test_wait()")
            ask("set"; input = replace(match(Regex("function \\Q$name\\E.*?\nend", "s"), TEST_PROGRAM).match, "()\n" => "()\n    declares(outside_effect)\n"; count = 1))
        end
        answer = ask("test")
        @test contains(answer, "\"passed\": 3") && !contains(answer, "to the person")
        ask("set"; input = replace(match(r"function test_error_text.*?\nend"s, TEST_PROGRAM).match, "== 0" => "== 1"))
        answer = ask("explain", "test_error_text()")
        @test endswith(chomp(answer), "\"output\": \"a line\\n\", \"error_output\": \"to the person\\né \\\"end\\\"\"}")
    end
end

@testset "the text for the error output in an instance and in `run`" begin
    program = """
        struct State
            position::Int
        end
        function make_state()
            call_system(:print_error, "start\\n")
            return State(0)
        end
        function advance(state::State)
            println("from ", state.position)
            call_system(:print_error, "to")
            return State(state.position + 1)
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            ask_json(send, "set", "main"; input = program)
            ask_json(send, "start", "main", "a")
            answer = ask_json(send, "evaluate", "a", "call_system(:print_error, \"é\")\nprintln(\"b\")\ncall_system(:print_error, \"c\\n\")")
            @test (answer["value"], answer["output"], answer["error_output"]) == ("0", "b\n", "éc\n")
            answer = ask_json(send, "evaluate", "a", "1 + 1")
            @test answer["value"] == "2" && !haskey(answer, "output") && !haskey(answer, "error_output")
            # The outside is there for a request.
            @test ask_json(send, "evaluate", "a", "call_system(:poll, 99, 1)")["value"] == "-9"
            answer = ask_json(send, "evaluate", "a", "call_system(:print_error, \"before\")\ndiv(1, 0)")
            @test (answer["outcome"], answer["error_output"]) == ("stopped", "before")
        end
    end
    mktempdir() do folder
        with_new_server(folder) do send
            @test ask_json(send, "set", "main"; input = program)["errors"] == []
            process = open(ignorestatus(`$(joinpath(folder, "giulia")) run main 10`))
            lines = with_time_limit(() -> [readline(process) for _ in 1:6], process)
            kill(process)
            wait(process)
            @test lines[2:end] == ["{\"step\": 0, \"error_output\": \"start\\n\"}", "{\"step\": 0, \"state\": {\"position\": 0}}", "{\"step\": 1, \"output\": \"from 0\\n\"}",
                                   "{\"step\": 1, \"error_output\": \"to\"}", "{\"step\": 1, \"state\": {\"position\": 1}}"]
        end
    end
end

@testset "an executable: a task that waits for the input lets another task run, Ctrl-C ends the wait, and the error output goes out at once" begin
    program = """
        # A look at the input takes nothing from it, and the program says how much it used.
        function read_input()
            first = Vector{UInt8}(undef, 2)
            while call_system(:peekinput, first) == -11
                call_system(:poll, 0, 1)
            end
            bytes = Vector{UInt8}(undef, 100)
            count = call_system(:peekinput, bytes)
            if count <= 0 || length(first) != 2 || first[2] != bytes[2] || call_system(:skipinput, count + 1) != -22 || call_system(:skipinput, count) != count
                return ""
            end
            return String(copy(bytes))
        end
        function wait_for_input(arguments::Vector{String})::Int
            if length(arguments) == 1
                println("ready")
                call_system(:fflush)
                try
                    read_input()
                catch exception
                    exception isa InterruptException && return 7
                end
                return 8
            end
            other = @async begin
                for index in 1:3
                    sleep(0.002)
                    println("turn ", index)
                end
            end
            first = read_input()
            wait(other)
            call_system(:print_error, "got ")
            call_system(:print_error, first)
            text = read_input()
            while text != ""
                text = read_input()
            end
            print("the end")
            call_system(:print_error, "done")
            return 0
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            @test ask_json(send, "set", "main"; input = program)["errors"] == []
            path = joinpath(folder, "wait-for-input")
            @test first(send("build", "main", "wait_for_input(Vector{String})", path)) == 0
            errors = Pipe()
            process = open(pipeline(`$path`; stderr = errors), "r+")
            close(errors.in)
            with_time_limit(process) do
                @test [readline(process) for _ in 1:3] == ["turn 1", "turn 2", "turn 3"]
                write(process, "a line\n")
                # It comes while the program still runs.
                @test readline(errors) == "got a line"
                close(process.in)
                @test read(process, String) == "the end" && read(errors, String) == "done"
                wait(process)
            end
            @test process.exitcode == 0
            for _ in 1:20
                process = open(ignorestatus(`$path wait`), "r+")
                @test readline(process) == "ready"
                kill(process, Base.SIGINT)
                with_time_limit(() -> wait(process), process)
                @test (process.exitcode, process.termsignal) == (7, 0)
            end
        end
    end
end
