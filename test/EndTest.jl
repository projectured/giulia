# The end of a program: `atexit(action)`, `exit(code)` and the signal `SIGTERM`. Each case runs as an executable and as a script of stock Julia. The other processes that run functions of a program are here
# too: a test, a program of `giulia run-functions` and an instance.

load_helpers("NewServerUse", "InstanceUse", "StreamComparison")

const END_GROUPS = ("text.gl", "character.gl", "number.gl", "path.gl", "task.gl", "file.gl", "stream.gl", "output.gl", "array.gl", "set.gl", "function.gl", "substring.gl", "standard.gl", "write.gl", "pair.gl",
                    "dictionary.gl", "reference.gl", "order.gl", "list.gl", "type.gl", "range.gl", "sum.gl", "fold.gl", "exception.gl")
const END_LIBRARY = join(("# group library/$name\n" * read_library_file(name) for name in END_GROUPS), "\n")

const END_PROGRAM = """
    struct NoLabel <: Exception
        label::String
    end
    function Base.showerror(io::IO, exception::NoLabel)
        print(io, "there is no label ", exception.label)
    end
    function hide(value)::Any
        return value
    end

    function exit_in_try()
        try
            exit(3)
        catch
            println("catch")
        finally
            println("finally")
        end
    end
    function fill_stack(count::Int)::Int
        return xor(3 * fill_stack(count + 1), count)      # no loop can do this
    end
    # The last action that runs takes the values that the actions before it left.
    function use_values()
        values = Int[]
        atexit(() -> println(sum(values), " of ", length(values)))
        for index in 1:20
            atexit(() -> push!(values, index))
        end
        atexit(() -> println(length(collect(1:20000))))
        return nothing
    end
    function wait_in_action()
        steps = String[]
        task = @async begin
            sleep(0.01)
            push!(steps, "task")
        end
        atexit(() -> begin
            wait(task)
            println(join(steps, " "), " ended")
        end)
        return nothing
    end
    function fill_memory()
        total = 0
        for number in 1:20000
            total = total + length([number, number + 1])
        end
        return total
    end
    # The exception must not free the values that the action made before it.
    function print_after_catch(name::String)
        names = [string(name, number) for number in 1:3]
        try
            error("in an action")
        catch
            fill_memory()
        end
        println(join(names, ","))
    end
    function exit_in_arena(depth::Int)::Int
        if depth > 0
            return exit_in_arena(depth - 1) + 1
        end
        return run_in_arena() do
            words = ["a new text"]
            if length(words) == 1
                exit(length([words, words]) + 5)
            end
            return length(words)
        end
    end
    # A task ends the run inside its arena, while the first task waits inside its own one. A third task still waits in its arena. It goes on when the action waits.
    function end_in_arenas()
        steps = String[]
        last = @async run_in_arena() do
            words = ["the last", "task"]
            sleep(0.05)
            fill_memory()
            push!(words, "ended")
            push!(steps, join(words, " "))
        end
        atexit(() -> begin
            print_after_catch("action")
            wait(last)
            println(join(steps, ","))
        end)
        run_in_arena() do
            words = ["first"]
            @async run_in_arena() do
                push!(words, "a new text")
                run_in_arena(() -> exit_in_arena(3))
            end
            sleep(5)
            println(length(words))
        end
    end
    function choose_end(kind::String)
        atexit(() -> println("first"))
        if kind == "order"
            atexit(() -> println("second"))
            println("function")
        elseif kind == "exception"
            atexit(() -> throw(NoLabel("a")))
            atexit(() -> println("third"))
        elseif kind == "exit"
            exit_in_try()
        elseif kind == "exit without a code"
            exit()
        elseif kind == "exit of actions"
            atexit(() -> exit(4))
            atexit(() -> begin
                println("before")
                exit(5)
            end)
            exit(3)
        elseif kind == "exit of one action"
            atexit(() -> println("second"))
            atexit(() -> exit(5))
        elseif kind == "error"
            throw(NoLabel("b"))
        elseif kind == "full stack"
            println(fill_stack(1))
        elseif kind == "action in an action"
            atexit(() -> atexit(() -> println("inner")))
        elseif kind == "values"
            use_values()
        elseif kind == "wait"
            wait_in_action()
        elseif kind == "exit in a task"
            @async exit(6)
            sleep(5)
            println("not here")
        elseif kind == "exit in arenas"
            end_in_arenas()
        elseif kind == "exit deep in an arena"
            atexit(() -> print_after_catch("deep"))
            exit_in_arena(20)
        elseif kind == "named function"
            atexit(hide(print_end))
        elseif kind == "function that only throws"
            atexit(throw_end)
            atexit(() -> throw_end())
        end
        return nothing
    end
    function throw_end()
        throw(NoLabel("c"))
    end
    function print_end()
        println("named")
        return nothing
    end
    function end_run(arguments::Vector{String})
        if arguments[1] == "code"
            exit(parse(Int, arguments[2]))
        end
        choose_end(arguments[1])
        return parse(Int, arguments[2])
    end

    function test_order()
        atexit(() -> println("the end"))
        println("the test")
        return true
    end
    function test_exit()
        declares(outside_effect)
        exit(1)
        return true
    end
    # All functions of the end of a test have the rest of its time, so this test ends too.
    function start_again()
        atexit(start_again)
        return nothing
    end
    function test_again()
        start_again()
        return true
    end
    function count_forever()
        count = 0
        while true
            count = xor(3 * count, 1)
        end
    end
    function keep_end(path::String)
        atexit(() -> begin
            write(path, "the end")
        end)
        return nothing
    end
    """

const END_KINDS = ["order", "exception", "exit", "exit without a code", "exit of actions", "exit of one action", "error", "full stack", "action in an action", "values", "wait",
                   "exit in a task", "exit in arenas", "exit deep in an arena", "named function", "function that only throws"]

"The exit code, the output and the error output of a command."
function run_end(command)
    output, errors = IOBuffer(), IOBuffer()
    process = run(pipeline(ignorestatus(command); stdout = output, stderr = errors))
    return process.termsignal != 0 ? -process.termsignal : process.exitcode, String(take!(output)), String(take!(errors))
end

@testset "the end of a program" begin
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = join((END_LIBRARY, "# group use.gl\n", END_PROGRAM), "\n"))
            @test (code, code == 0 || answer) == (0, true)
            path, script = joinpath(folder, "ends"), joinpath(folder, "ends.jl")
            code, answer = send("build", "main", "end_run(Vector{String})", path)
            @test (code, code == 0 || answer) == (0, true)
            write(script, "run_in_arena(call) = call()\n", END_PROGRAM, "exit(end_run(ARGS))\n")
            julia = `$(Base.julia_cmd()) --startup-file=no -O0 $script`
            cases = [[[kind, "0"] for kind in END_KINDS]; [["order", "7"]]; [["code", code] for code in ("0", "3", "255", "259", "-1")]]
            results = asyncmap(case -> (run_end(`$path $case`), run_end(`$julia $case`)), cases; ntasks = 2)
            @testset "`$(join(case, " "))`" for (case, (result, expected)) in zip(cases, results)
                @test result[1:2] == expected[1:2]
                @test isempty(result[3]) == isempty(expected[3])
            end
            # The search looks at each reference of each value, so it finds a value of an arena that ended.
            @testset "$kind with $setting" for kind in ("exit in arenas", "exit deep in an arena"), setting in ("GIULIA_CHECK_MEMORY" => "1", "GIULIA_SEARCH_EACH" => "40")
                expected = results[findfirst(==([kind, "0"]), cases)][2]
                result = withenv(() -> run_end(`$path $([kind, "0"])`), "GIULIA_CHECK_MEMORY" => "1", setting)
                @test result == (expected[1], expected[2], "")
            end
            get_errors(kind) = results[findfirst(==([kind, "0"]), cases)][1][3]
            @test get_errors("exception") == "there is no label a\n"
            @test get_errors("function that only throws") == "there is no label c\n"^2
            @test startswith(get_errors("error"), "ends: there is no label b\n")

            @testset "a test and an instance" begin
                answer = ask_json(send, "test", "main")
                reasons = [(problem["test"], problem["outcome"], get(problem, "reason", "")) for problem in answer["problems"]]
                @test (answer["passed"], reasons) == (2, [("test_exit()", "stopped", "`exit(1)` ended the run")])

                send("start", "main", "instance")
                evaluate(code) = ask_json(send, "evaluate", "instance", code)
                path = joinpath(folder, "end.txt")
                @test evaluate("keep_end(\"$path\")")["outcome"] == "passed"
                answer = evaluate("exit(2)")
                @test (answer["outcome"], answer["reason"]) == ("stopped", "`exit(2)` ended the run")
                @test evaluate("1 + 1")["value"] == "2" && !ispath(path)
                # The functions also run when the last request went over its time.
                @test ask_json(send, "evaluate", "instance", "count_forever()", "--time", "1")["outcome"] == "time_over"
                send("stop", "instance")
                @test timedwait(() -> ispath(path) && read(path, String) == "the end", 10) == :ok
            end

            @testset "a C function that ends the process in a function of `atexit` ends the test" begin
                exit_program = """
                    const EXIT_LIBC = "libc.so.6"
                    function end_process_by_c()
                        ccall((:exit, EXIT_LIBC), Int32, (Int32,), Int32(0))
                        return nothing
                    end
                    function test_c_exit()
                        declares(outside_effect)
                        atexit(end_process_by_c)
                        return true
                    end
                    """
                send("set", "main"; input = exit_program)
                problem = only(filter(problem -> problem["test"] == "test_c_exit()", ask_json(send, "test", "main")["problems"]))
                @test (problem["outcome"], problem["reason"]) == ("stopped", "a C function ended the process of the test with the status 0")
            end
        end
    end
end

# Each kind waits for the signal in another way, or has another function of `atexit`.
const SIGNAL_PROGRAM = """
    function say(text::String)
        println(text)
        flush(stdout)
        return nothing
    end
    function compute_forever()
        count = 1
        while true
            count = xor(3 * count, 1)
        end
    end
    function wait_forever(kind::String)
        if kind == "loop"
            compute_forever()
        elseif kind == "catch"
            try
                sleep(1000)
            catch
                say("catch")
            finally
                say("finally")
            end
        elseif kind == "finally in a loop"
            try
                compute_forever()
            finally
                say("finally")
            end
        elseif kind == "delayed stop"
            disable_sigint(() -> sleep(1000))
        elseif kind == "loop in a task"
            wait(@async compute_forever())
        elseif kind == "C function"
            # The second lock of a folder waits for the first one, which the same process holds.
            for _ in 1:2
                file = ccall((:open, LIBC), Int32, (Ptr{UInt8}, Int32), ".", Int32(0))
                ccall((:flock, LIBC), Int32, (Int32, Int32), file, Int32(2))
            end
        else
            sleep(1000)
        end
        say("not here")
        return nothing
    end
    function add_action(kind::String)
        if kind == "slow action" || kind == "signal in an action"
            atexit(() -> begin
                say("starts")
                sleep(1000)
            end)
        elseif kind == "endless action"
            atexit(() -> begin
                say("starts")
                compute_forever()
            end)
        elseif kind == "exit of an action"
            atexit(() -> exit(5))
        elseif kind == "exception of an action"
            atexit(() -> throw(ErrorException("no label")))
        elseif kind == "action in an action"
            atexit(() -> atexit(() -> println("inner")))
        elseif kind == "task in an action"
            atexit(() -> begin
                wait(@async begin
                    sleep(0.05)
                    println("task")
                end)
            end)
        end
        return nothing
    end
    function wait_for_signal(arguments::Vector{String})
        kind = arguments[1]
        atexit(() -> println("first"))
        add_action(kind)
        atexit(() -> println("last"))
        say("ready")
        if kind != "signal in an action"
            wait_forever(kind)
        end
        return 0
    end
    """

# After which lines of its output each program gets the signal.
const SIGNAL_CASES = [[kind => ["ready"] for kind in ("sleep", "loop", "catch", "finally in a loop", "delayed stop", "loop in a task", "C function", "exit of an action",
                                                      "exception of an action", "action in an action", "task in an action")];
                      ["slow action" => ["ready", "starts"], "endless action" => ["ready", "starts"], "signal in an action" => ["starts"]]]

"""
The exit code, or the number of the signal as a negative number, and the output of a command that gets `SIGTERM` after some lines of its output. Stock Julia needs a `pause` before the
signal, because it prints a part of the line again when the signal comes in its write.
"""
function run_until_signals(command, lines; pause = 0.1)
    process = open(pipeline(ignorestatus(command); stderr = devnull))
    output = String[]
    for line in lines
        while (push!(output, readline(process)); last(output) != line && !eof(process)) end
        sleep(pause)
        kill(process, Base.SIGTERM)
    end
    append!(output, readlines(process))
    wait(process)
    return process.termsignal != 0 ? -process.termsignal : process.exitcode, output
end

@testset "the end of a program by `SIGTERM`" begin
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = join((END_LIBRARY, "# group use.gl\n", SIGNAL_PROGRAM), "\n"))
            @test (code, code == 0 || answer) == (0, true)
            path, script = joinpath(folder, "signals"), joinpath(folder, "signals.jl")
            code, answer = send("build", "main", "wait_for_signal(Vector{String})", path)
            @test (code, code == 0 || answer) == (0, true)
            write(script, "const LIBC = \"libc.so.6\"\n", SIGNAL_PROGRAM, "exit(wait_for_signal(ARGS))\n")
            julia = `$(Base.julia_cmd()) --startup-file=no -O0 $script`
            results = asyncmap(((kind, lines),) -> (run_until_signals(Cmd(`$path $kind`; dir = folder), lines), run_until_signals(Cmd(`$julia $kind`; dir = folder), lines)), SIGNAL_CASES; ntasks = 2)
            @testset "$kind" for ((kind, _), (result, expected)) in zip(SIGNAL_CASES, results)
                @test result == expected
            end
            # The signal can come between the read and the write of the word of a check, so these run many times.
            for kind in ("loop", "loop in a task", "sleep"), _ in 1:20
                @test run_until_signals(`$path $kind`, ["ready"]; pause = 0) == (-Base.SIGTERM, ["ready", "last", "first"])
            end
        end
    end
end
