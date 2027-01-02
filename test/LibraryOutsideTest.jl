# The groups of the library for the outside, compared with stock Julia: the standard streams and the environment.

load_helpers("NewServerUse", "StreamComparison")

# Each group has its name, because the first comment of a text for a server belongs to a group.
const OUTSIDE_GROUPS = ("text.gl", "character.gl", "number.gl", "path.gl", "file.gl", "stream.gl", "output.gl", "array.gl", "set.gl", "standard.gl", "write.gl", "environment.gl", "substring.gl", "pair.gl", "dictionary.gl",
                        "reference.gl", "order.gl", "list.gl", "function.gl", "range.gl", "type.gl")
const OUTSIDE_LIBRARY = join((["# group library/$name\n" * read_library_file(name) for name in OUTSIDE_GROUPS]..., "# group use.gl\n\nstruct EOFError <: Exception end"), "\n")

const FAILURE_TEXT = """
    function describe_outside_failure(exception)::String
        if exception isa KeyError
            return string("KeyError ", repr(exception.key), " ", sprint(showerror, exception))
        elseif exception isa EOFError
            return "EOFError"
        end
        return describe_failure(exception)
    end

    function describe_outside(action::Function)::String
        try
            return repr(action())
        catch exception
            return describe_outside_failure(exception)
        end
    end
    """

# Each letter is an action on the standard input.
const INPUT_TEXT = FAILURE_TEXT * """
    function read_input(action::Char)::String
        if action == 'p'
            return describe_outside(() -> peek(stdin))
        elseif action == 'e'
            return describe_outside(() -> eof(stdin))
        elseif action == 'l'
            return describe_outside(() -> readline())
        elseif action == 'k'
            return describe_outside(() -> readline(stdin; keep = true))
        elseif action == 'u'
            return describe_outside(() -> readuntil(stdin, 'x'))
        elseif action == 'b'
            return describe_outside(() -> readuntil(stdin, UInt8(121); keep = true))
        elseif action == 't'
            return describe_outside(() -> readuntil(stdin, "ab"))
        elseif action == 'c'
            return describe_outside(() -> read(stdin, 3))
        elseif action == 'a'
            return describe_outside(() -> !eof(stdin) && bytesavailable(stdin) > 0)
        elseif action == 'n'
            count = 0
            for line in eachline()
                count = count * 7 + ncodeunits(line) + 1
                if count > 100
                    return string(count)
                end
            end
            return string(count)
        elseif action == 's'
            return describe_outside(() -> readlines())
        end
        return describe_text(read(stdin, String))
    end

    function use_streams(arguments::Vector{String})::Int
        for action in arguments[1]
            println(action, " ", read_input(action))
        end
        count = write(stderr, "ab") + write(stderr, UInt8(65)) + write(stderr, UInt8[66, 10])
        print(stderr, 1, 'a', "b")
        println(stderr, [1, 2], " ", 2.5)
        show(stderr, "q")
        flush(stderr)
        count = 10 * count + write(stdout, "text ") + write(stdout, UInt8[66, 10])
        println(stdout, "count ", count)
        flush(stdout)
        println(IOContext(stdout, :limit => true), get(stdout, :limit, false), " ", isreadable(stdout), iswritable(stdout), isopen(stdout))
        print(devnull, "a", 1)
        flush(devnull)
        println(write(devnull, "abc"), write(devnull, UInt8(1)), write(devnull, UInt8[1, 2]), isopen(devnull), iswritable(devnull), isreadable(devnull), eof(devnull), bytesavailable(devnull))
        println(repr(read(devnull, String)), read(devnull), read(devnull, 3), repr(readline(devnull)), readlines(devnull), repr(readuntil(devnull, 'a')))
        return 3
    end

    # Answers each line before the next one comes. The other task writes its answer while this one waits for a line.
    function answer_lines(arguments::Vector{String})::Int
        count = 0
        for line in eachline()
            count = count + 1
            if line == "later"
                @async begin
                    sleep(0.01)
                    # `stdout` has no key `:color`, so the line has no codes.
                    printstyled("now\\n"; color = :red, bold = true)
                    flush(stdout)
                end
            else
                println(stdout, count, " ", line)
                flush(stdout)
            end
        end
        return count
    end
    """

"The errors in the answer of an edit, or the whole answer when it has none."
function find_answer_errors(answer)
    found = match(r"\"errors\": (\[.*?\]), \"", answer)
    return found === nothing ? answer : String(only(found.captures))
end

"The first lines of two runs that are not equal, each with its line in both. A run is its exit code, its output and its errors."
function list_differences(given, expected)
    given == expected && return []
    lines = zip((split(join(part, "\n--- "), '\n') for part in (given, expected))...)
    return [collect(Iterators.take((pair for pair in lines if pair[1] != pair[2]), 3)); (map(ncodeunits ∘ string, given), map(ncodeunits ∘ string, expected))]
end

"Give a random text with short lines, and at times with a long one."
function draw_input(random)
    pieces = ["a", "b", "x", "y", "\n", "\r\n", "é", "\0", "ab", "123456789"]
    return join(rand(random) < 0.02 ? "z"^rand(random, (255, 256, 300, 800, 40000)) : rand(random, pieces) for _ in 1:rand(random, (0, 5, 40, 200)))
end

# The tests of a program that use the outside. The last one only writes, so it needs no statement.
const TEST_PROGRAM = """
    function test_environment()
        return haskey(ENV, "PATH") && !haskey(ENV, "")
    end
    function test_process()
        return getpid() > Int32(1)
    end
    function test_input()
        return readline() == "" && eof(stdin)
    end
    function test_outputs()
        println(stdout, "a line")
        println(stderr, "to the person")
        println(devnull, "to nobody")
        return true
    end
    """

@testset "the standard streams give what those of stock Julia give" begin
    random = MersenneTwister(5)
    mktempdir() do folder
        with_new_server(folder) do send
            answer = send("set", "main"; input = join((OUTSIDE_LIBRARY, STREAM_ACTION_TEXT, ACTION_TEXT, INPUT_TEXT), "\n"))
            @test (answer[1], find_answer_errors(answer[2])) == (0, "[]")
            path = joinpath(folder, "use-streams")
            @test first(send("build", "main", "use_streams(Vector{String})", path)) == 0
            answers_path = joinpath(folder, "answer-lines")
            @test first(send("build", "main", "answer_lines(Vector{String})", answers_path)) == 0
            process = open(ignorestatus(`$answers_path`), "r+")
            with_time_limit(process) do
                for (line, answer) in ("a" => "1 a", "" => "2 ", "later" => "now", "é" => "4 é")
                    println(process, line)
                    @test readline(process) == answer
                end
                close(process.in)
                wait(process)
            end
            @test process.exitcode == 4
            answer = send("set", "main"; input = TEST_PROGRAM)
            for name in ("test_environment()", "test_process()", "test_input()")
                @test contains(answer[2], Regex("\"\\Q$name\\E\", \"line\": 2, \"message\": \"[^\"]*has an effect outside of the program"))
            end
            @test (answer[1], !contains(answer[2], "test_outputs()\", \"line\"")) == (0, true)
            send("set", "main"; input = replace(TEST_PROGRAM, r"(function test_(?!outputs).*\n)" => s"\1    declares(outside_effect)\n"))
            @test contains(last(send("test", "main")), "\"passed\": 4")
            script = joinpath(folder, "driver.jl")
            write(script, "using Base: IOError\n", STREAM_ACTION_TEXT, "\n", ACTION_TEXT, "\n", INPUT_TEXT, "\nexit(use_streams(ARGS))\n")
            function run_with(command, input, is_file)
                output, errors = IOBuffer(), IOBuffer()
                if is_file
                    write(joinpath(folder, "input"), input)
                    process = run(pipeline(ignorestatus(command); stdin = joinpath(folder, "input"), stdout = output, stderr = errors))
                else
                    # The writer waits between the two halves.
                    process = open(pipeline(ignorestatus(command); stdout = output, stderr = errors), "w")
                    half = ncodeunits(input) ÷ 2
                    write(process, codeunits(input)[1:half])
                    sleep(0.05)
                    write(process, codeunits(input)[half+1:end])
                    close(process.in)
                    wait(process)
                end
                return (process.exitcode, String(take!(output)), String(take!(errors)))
            end
            cases = [(join(rand(random, "peelllkkuubbtccann", rand(random, 5:40))) * rand(random, "rsp") * "leprs", draw_input(random), rand(random, Bool)) for _ in 1:8]
            answers = asyncmap(((actions, input, is_file),) -> run_with(`$(Base.julia_cmd()) --startup-file=no $script $actions`, input, is_file), cases; ntasks = 1)
            for ((actions, input, is_file), expected) in zip(cases, answers)
                @test (actions, input, list_differences(run_with(`$path $actions`, input, is_file), expected)) == (actions, input, [])
            end
        end
    end
end

const ENVIRONMENT_TEXT = FAILURE_TEXT * """
    function use_environment(name::String)::String
        steps = [describe_outside(() -> haskey(ENV, name)), describe_outside(() -> ENV[name]), describe_outside(() -> get(ENV, name, 3)), describe_outside(() -> get(() -> "made", ENV, name))]
        for value in ("a value", "", "é", repeat("long ", 200))
            push!(steps, describe_outside(() -> set_variable(name, value)))
        end
        push!(steps, describe_outside(() -> set_variable(name, 5)))
        push!(steps, describe_outside(() -> set_variable(name, nothing)))
        push!(steps, describe_outside(() -> haskey(ENV, name)))
        push!(steps, describe_outside(() -> has_variable(name)))
        push!(steps, describe_outside(() -> get(ENV, name, 3)))
        push!(steps, describe_outside(() -> delete!(ENV, name) === ENV))
        push!(steps, describe_outside(() -> delete!(ENV, name) === ENV))
        push!(steps, describe_outside(() -> haskey(ENV, name)))
        push!(steps, describe_outside(() -> has_variable(name)))
        for wrong in ("", "a=b", String(copy(UInt8[97, 0, 98])))
            push!(steps, describe_outside(() -> haskey(ENV, wrong)))
            push!(steps, describe_outside(() -> ENV[wrong]))
            push!(steps, describe_outside(() -> set_variable(wrong, "x")))
            push!(steps, describe_outside(() -> delete!(ENV, wrong) === ENV))
        end
        push!(steps, describe_outside(() -> set_variable(name, String(copy(UInt8[120, 0, 121])))))
        return join(steps, "\\n")
    end
    function find_display(text::String)::String
        sizes = Any[displaysize(), displaysize(IOBuffer()), displaysize(IOContext(IOBuffer(), :displaysize => (5, 7))), withenv(() -> displaysize(), "LINES" => "30"), withenv(() -> displaysize(IOBuffer()), "COLUMNS" => "100")]
        return string(sizes, describe_outside(() -> withenv(() -> displaysize(), "LINES" => "many")))
    end
    function set_variable(name::String, value)
        ENV[name] = value
        return ENV[name]
    end
    function has_variable(name::String)::Bool
        for other in keys(ENV)
            if other == name
                return true
            end
        end
        return false
    end
    function list_names(text::String)::String
        names = String[]
        for name in keys(ENV)
            push!(names, name)
        end
        return join(names, "\\n")
    end
    # The variables of the process in the order of the loop, and what the other functions say about them. Stock Julia puts some variables of its own behind them.
    function describe_variables()::String
        parts = String[]
        count = 0
        last_values = Dict{String,String}()
        for (name, value) in ENV
            count = count + 1
            last_values[name] = value
            if !startswith(name, "OPENBLAS")
                push!(parts, string(repr(name), " => ", repr(value)))
            end
        end
        names = String[]
        for name in keys(ENV)
            if !startswith(name, "OPENBLAS")
                push!(names, repr(name))
            end
        end
        dictionary = Dict{String,String}(ENV)
        for name in keys(last_values)
            if dictionary[name] != last_values[name]
                push!(parts, string("another value for ", repr(name)))
            end
        end
        return string(join(parts, ", "), "; ", join(names, ", "), "; ", length(ENV) == count, " ", length(dictionary) == length(last_values))
    end
    # The program sets, changes and deletes variables, also in a loop over them.
    function change_variables(text::String)::String
        steps = [describe_variables()]
        ENV["NEW"] = "x=y"
        ENV["EMPTY"] = "changed"
        delete!(ENV, "EQUAL")
        push!(steps, describe_variables())
        seen = String[]
        for (name, value) in ENV
            if !startswith(name, "OPENBLAS")
                push!(seen, repr(name))
            end
            if name == "TWICE"
                delete!(ENV, "TWICE")
            elseif name == "NEW"
                ENV["LATE"] = value
            end
        end
        push!(steps, join(seen, ", "))
        push!(steps, describe_variables())
        return join(steps, "\\n")
    end
    function find_home(text::String)::String
        return homedir()
    end
    function find_process(text::String)::String
        return string(getpid() > Int32(1), " ", getpid() isa Int32)
    end
    """

# The name of this user, and that of the user with a number or the number of the error. The texts get 1 byte at first, so C needs a larger memory each time.
const USER_TEXT = """
    function find_user(text::String)::String
        return username()
    end
    function find_processor_count(text::String)::String
        return string(count_processors())
    end
    function find_user_by_number(text::String)::String
        return string(find_user_text(UInt32(parse(Int, text)), USER_NAME, 1))
    end
    """

# The reads and the writes of values that are no text and no array of bytes, with a stream of a known and of an open type, and the reads at the end of the file.
const VALUE_TEXT = """
    function open_value(value)::Any
        return value
    end
    function read_byte(io::IO)
        return read(io, UInt8)
    end
    function add_byte(io::IO)
        return Int(read(io, UInt8)) + 1
    end
    function use_values(path::String)::String
        file = open(path, "w+")
        stream = open_value(file)
        parts = String[]
        for action in Function[() -> write(file, "ab", 'é', UInt8(1), UInt8[2, 3]), () -> write(file, '€'), () -> write(stream, "x", open_value("y")), () -> write(file, SubString("abc", 2), 'z', "", 'a', "b"),
                               () -> write(stream, UInt8[254, 255, 255, 255, 0, 0, 0, 128, 1, 0, 0, 0, 7, 8, 9, 10, 11, 12, 13]), () -> position(seekstart(file)), () -> read_byte(file), () -> add_byte(file),
                               () -> read(stream, UInt8), () -> read(file, Int32(2)), () -> read(file, UInt8(3)), () -> position(skip(file, Int32(-1))), () -> position(skip(file, UInt8(11))), () -> read(stream, Int32),
                               () -> read(file, Int32), () -> read(file, Int32) + Int32(1), () -> typeof(read(file, UInt32(0))), () -> read(file, Int32(-1)), () -> read(file, Int32), () -> read(file, Int32),
                               () -> position(file), () -> read(file, String), () -> read(file, Int32), () -> read(stream, UInt8), () -> read(file, UInt32(3)), () -> read(file, String), () -> read(path, String),
                               () -> read(devnull, UInt8), () -> read(devnull, Int32), () -> write(devnull, "ab", 'c'), () -> write(open_value(devnull), 'é', "b", UInt8(1))]
            push!(parts, describe_outside(action))
        end
        close(file)
        return join(parts, "; ")
    end
    function use_paths(path::String)::String
        parts = String[]
        for name in String["", "~", "~/", "~/a b", "~//a", "a~", "/~", "~root", "~root/a", "~nobody-has-this-name/a", "~a b/c", "~é/a", string("~", Char(0), "/a")]
            push!(parts, expanduser(name))
            push!(parts, expanduser(SubString(string("x", name), 2)))
        end
        for number in 0:135
            push!(parts, strerror(number))
        end
        for number in Int32[-1, 2, 1000]
            push!(parts, strerror(number))
        end
        folder = string(tempname(path; cleanup = false))
        other = tempname(; cleanup = false)
        push!(parts, string(dirname(folder) == path, dirname(other) == tempdir(), ispath(folder), ispath(other)))
        return join(parts, "; ")
    end
    """

@testset "the values in a file, the paths with a home folder and the texts of the errors are those of stock Julia" begin
    text = join((ACTION_TEXT, STREAM_ACTION_TEXT, FAILURE_TEXT, VALUE_TEXT), "\n")
    program = compile_program(join((OUTSIDE_LIBRARY, text), "\n"))
    julia_module = define_in_julia("const IOError = Base.IOError\nconst strerror = Libc.strerror\n" * text)
    call_julia(name, text) = Base.invokelatest(() -> getglobal(julia_module, Symbol(name))(text))
    mktempdir() do folder
        file = joinpath(folder, "file")
        given = only(run_calls(program, ["use_values" => file])).text
        rm(file)
        @test split(given, "; ") == split(call_julia("use_values", file), "; ")
        given = split(only(run_calls(program, ["use_paths" => folder])).text, "; ")
        # A test that fails prints its values, and the home folder belongs to the person.
        different = [index for (index, (a, b)) in enumerate(zip(given, split(call_julia("use_paths", folder), "; "))) if a != b]
        @test (length(given), different) == (166, [])
    end
end

@testset "the environment, the home folder and the number of the process are those of stock Julia" begin
    program = compile_program(join((OUTSIDE_LIBRARY, ACTION_TEXT, ENVIRONMENT_TEXT), "\n"))
    julia_module = define_in_julia("const IOError = Base.IOError\n" * ACTION_TEXT * "\n" * ENVIRONMENT_TEXT)
    call_julia(name, text) = Base.invokelatest(() -> getglobal(julia_module, Symbol(name))(text))
    calls = [["use_environment" => "GIULIA_TEST_VARIABLE", "find_home" => "", "find_process" => "", "find_display" => ""]; "list_names" => ""]
    withenv("GIULIA_TEST_VARIABLE" => nothing) do
        for value in (nothing, "first")
            value === nothing || (ENV["GIULIA_TEST_VARIABLE"] = value)
            given = [result.text for result in run_calls(program, calls)]
            value === nothing || (ENV["GIULIA_TEST_VARIABLE"] = value)
            for ((name, text), result) in zip(calls[1:end-1], given)
                @test (name, split(result, '\n')) == (name, split(call_julia(name, text), '\n'))
            end
            # A test that fails prints its values, and the names of an environment belong to the person.
            value === nothing || (ENV["GIULIA_TEST_VARIABLE"] = value)
            has_all_names = sort(split(given[end], '\n')) == sort(split(call_julia("list_names", ""), '\n'))
            @test has_all_names
        end
    end
    withenv(() -> (@test only(run_calls(program, ["find_home" => ""])).text |> contains("homedir(): no such file or directory (ENOENT)")), "HOME" => nothing)
end

@testset "a loop over the environment gives the variables of stock Julia in their order" begin
    program = compile_program(join((OUTSIDE_LIBRARY, ACTION_TEXT, ENVIRONMENT_TEXT), "\n"))
    script = "const IOError = Base.IOError\n" * ACTION_TEXT * "\n" * ENVIRONMENT_TEXT * "\nprint(change_variables(\"\"))"
    # An empty value, a `=` in a value, a text without a `=`, one that starts with it, a name that is there twice, and bytes that belong to no character.
    texts = ["EMPTY=", "EQUAL=a=b", "PLAIN=é", "without", "TWICE=1", "=A=1", "BAD\xff=\xfe\xc3", "TWICE=2", "\xc3=1", "LINE=\n", "=", "LAST=1"]
    for variables in (texts, String[], ["ONE=1"])
        expected = read(pipeline(setenv(`$(Base.julia_cmd()) --startup-file=no -e $script`, variables); stderr = devnull), String)
        given = only(run_calls(program, ["change_variables" => ""]; runtime_path = setenv(`$(get_runtime_path())`, variables))).text
        @test split(given, '\n') == split(expected, '\n')
    end
end

@testset "the name of a user and the count of the processors are those of stock Julia" begin
    program = compile_program(join((OUTSIDE_LIBRARY, USER_TEXT), "\n"))
    find_user_in_julia(number) = something(Libc.getpwuid(number, false), (; username = "-2")).username
    # The user 3999999999 does not exist.
    numbers = [[parse(UInt32, split(line, ':')[3]) for line in eachline("/etc/passwd") if count(':', line) == 6]; 0xee6b27ff]
    user, others... = [result.text for result in run_calls(program, ["find_user" => ""; ["find_user_by_number" => string(number) for number in numbers]])]
    # A test that fails prints its values, and the names of the users belong to the persons.
    is_same_user = user == Sys.username()
    @test is_same_user
    are_same_users = others == find_user_in_julia.(numbers)
    @test are_same_users
    @test length(numbers) > 1 && last(others) == "-2"
    # Stock Julia takes the variable `JULIA_CPU_THREADS` before the count of the system.
    @test only(run_calls(program, ["find_processor_count" => ""])).text == string(get(ENV, "JULIA_CPU_THREADS", "") == "" ? Sys.CPU_THREADS : ccall(:jl_cpu_threads, Int32, ()))
end

@testset "the number of the newest method is that of the running code, because no code of a program adds a method" begin
    text = """
        function describe_worlds(text::String)::String
            return string(typeof(get_world_counter()), typeof(tls_world_age()), get_world_counter() > 0, get_world_counter() == tls_world_age())
        end
        """
    program = compile_program(join((OUTSIDE_LIBRARY, text), "\n"))
    julia_module = define_in_julia("using Base: get_world_counter, tls_world_age\n" * text)
    @test only(run_calls(program, ["describe_worlds" => ""])).text == Base.invokelatest(() -> julia_module.describe_worlds(""))
end
