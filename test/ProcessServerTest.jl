# The programs that a program starts in a server, in an instance and as an executable: their output, their order, their end, and what stays of them after a test.
# `ProcessTest` compares the commands and the programs of the library with stock Julia.

load_helpers("InstanceUse", "NewServerUse", "ProcessLibrary")

# A program and a script of Julia with the same text. The texts of both outputs show the order of what the programs and the process itself write.
const EXECUTABLE_TEXT = """
    function use_programs(arguments::Vector{String})::Int
        println("first")
        run(`echo one`)
        println("second")
        run(`sh -c 'echo two; echo three >&2'`)
        println(stderr, "error text")
        for line in eachline(`printf 'a\\nb\\n'`)
            println("line ", line)
        end
        run(`head -n 1`)
        run(pipeline(`printf 'b\\na\\n'`, `sort`))
        run(Cmd(`sh -c 'pwd; echo \$A'`; dir = arguments[1], env = ["A=1", "PATH=/usr/bin:/bin"]))
        run(pipeline(`sh -c 'echo to the errors; echo to the output >&2'`; stdout = stderr, stderr = stdout))
        process = run(`sh -c 'echo nobody; exit 7'`; wait = false)
        wait(process)
        println(process.exitcode)
        try
            run(`false`)
        catch exception
            println(sprint(showerror, exception))
        end
        return 5
    end

    # Writes until nobody reads. It wrote into a pipe before, so the process holds back the signal of a closed pipe.
    function write_lines(arguments::Vector{String})::Int
        println(open(`cat`, "w"), "a text")
        while true
            println("a line")
        end
    end

    # Runs many programs one after the other, and gives the count of the open files and of the programs that ended without a wait, beyond those of the start.
    function run_many(arguments::Vector{String})::Int
        run(`true`)
        before = length(readdir("/proc/self/fd"))
        for index in 1:parse(Int, arguments[1])
            if index % 3 == 0
                read(`echo a`, String)
            elseif index % 3 == 1
                run(`true`)
            else
                success(pipeline(`true`, `true`))
            end
        end
        states = read(`ps -o stat= --ppid \$(getpid())`, String)
        dead = 0
        for letter in states
            if letter == 'Z'
                dead = dead + 1
            end
        end
        println(length(readdir("/proc/self/fd")) - before, " ", dead)
        return 0
    end
    """

# `SECONDS` stands for a number that no other program of the machine has, so that a test can look for the programs that are left.
const SERVER_TESTS = """
    function test_without_statement()
        run(`true`)
        return true
    end
    function test_output()
        declares(outside_effect)
        run(`echo from the test`)
        return read(`echo a`, String) == "a\\n"
    end
    function test_left_programs()
        declares(outside_effect)
        run(`sleep SECONDS`; wait = false)
        run(detach(`sh -c 'sleep SECONDS & sleep SECONDS'`); wait = false)
        return true
    end
    function test_left_programs_of_a_fault()
        declares(outside_effect)
        run(`sleep SECONDS`; wait = false)
        return parse(Int, "no number") == 1
    end
    function test_left_programs_of_a_crash()
        declares(outside_effect)
        run(`sleep SECONDS`; wait = false)
        run(detach(`sh -c 'sleep SECONDS & sleep SECONDS'`); wait = false)
        ccall((:abort, LIBC), Cvoid, ())
        return true
    end
    function test_late_output()
        declares(outside_effect)
        run(`echo from the late program`, devnull, stdout, stderr; wait = false)
        ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(300000))
        return parse(Int, "no number") == 1
    end
    function test_variable_before()
        declares(outside_effect)
        return !haskey(ENV, "GIULIA_TEST_CHANGE")
    end
    function test_variable_change()
        declares(outside_effect)
        ENV["GIULIA_TEST_CHANGE"] = "new"
        return ENV["GIULIA_TEST_CHANGE"] == "new" && read(`printenv GIULIA_TEST_CHANGE`, String) == "new\\n"
    end
    function test_variable_last()
        declares(outside_effect)
        return !haskey(ENV, "GIULIA_TEST_CHANGE")
    end
    """

# Each step of `giulia run` starts a program and does not wait for it.
const STEP_TEXT = """
    # group step.gl
    function print_step(step::Int)::Int
        run(`echo step \$step`, devnull, stdout; wait = false)
        ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(300000))
        return step
    end
    function make_state()
        return print_step(0)
    end
    function advance(state::Int)
        return print_step(state + 1)
    end
    """

# The process that runs the tests ends in the middle of a test, as when a person stops the server.
const KILL_TEST = """
    function test_left_programs_of_a_kill()
        declares(outside_effect)
        run(detach(`sleep SECONDS`); wait = false)
        parent = ccall((:getppid, LIBC), Int32, ())
        run(`sh -c 'kill -9 \$(ps -o ppid= -p "\$1")' sh \$parent`)
        sleep(100)
        return true
    end
    """

@testset "a program that starts programs in a server and as an executable" begin
    mktempdir() do folder
        with_new_server(folder) do send
            answer = send("set", "main"; input = join((PROCESS_LIBRARY, "# group use.gl\n", EXECUTABLE_TEXT), "\n"))
            @test first(answer) == 0
            first(answer) == 0 || return
            send("start", "main", "first")
            run_code(code) = (answer = ask_json(send, "evaluate", "first", code); (answer["outcome"], answer["value"], get(answer, "output", ""), get(answer, "error_output", "")))
            @test run_code("println(\"a\"); run(`echo b`); println(\"c\"); run(`sh -c 'echo d; echo e >&2'`); println(stderr, \"f\"); 0") == ("passed", "0", "a\nb\nc\nd\n", "e\nf\n")
            # The text of a program is in the answer of its own request, also when the program ended before the first look at it, because the process slept and no task
            # ran. The request waits for the program then, or it ends in one of the other ways. Without a wait, the task that waits for the program did not end.
            late = "program = run(`sh -c 'echo a; echo b >&2'`, devnull, stdout, stderr; wait = false); ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(300000)); "
            for (code, outcome, output) in [("wait(program); println(\"c\")", "passed", "a\nc\n"), ("println(\"c\")", "stopped", "c\na\n"), ("parse(Int, \"no number\")", "stopped", "a\n"),
                                            ("while true\nend", "time_over", "a\n"), ("ccall((:abort, LIBC), Cvoid, ())", "crashed", "a\n")]
                answer = ask_json(send, "evaluate", "first", late * code, "--time", "1")
                @test (code, get(answer, "outcome", answer), get(answer, "output", ""), get(answer, "error_output", "")) == (code, outcome, output, "b\n")
                @test run_code("0") == ("passed", "0", "", "")
            end
            send("start", "main", "third")
            answer = ask_json(send, "evaluate", "third", late * "ccall((:abort, LIBC), Cvoid, ())")
            @test (answer["outcome"], get(answer, "output", ""), get(answer, "error_output", "")) == ("crashed", "a\n", "b\n")
            send("stop", "third")
            # A program that still runs writes later, and its text goes only to the instance that started it, and not to a copy of this instance or to its origin.
            send("copy-instance", "first", "second")
            for (instance, other) in ("first" => "second", "second" => "first")
                # The program writes when the other instance runs a request that says so, and this request waits until the program closed its output.
                go, number = joinpath(folder, "go in $instance"), joinpath(folder, "number in $instance")
                answer = ask_json(send, "evaluate", instance, "program = run(`sh -c 'while [ ! -e \"$go\" ]; do sleep 0.01; done; echo late in $instance; echo e >&2; echo \$\$ > \"$number\"'`, " *
                                                              "devnull, stdout, stderr; wait = false); 0")
                @test answer["reason"] == "1 task of the request did not end"
                wait_for_end = "run(`sh -c 'touch \"$go\"; while [ ! -s \"$number\" ] || [ -e /proc/\$(cat \"$number\")/fd/1 ]; do sleep 0.01; done'`); 0"
                answers = [ask_json(send, "evaluate", name, code) for (name, code) in (other => wait_for_end, instance => "0")]
                @test [(answer["outcome"], get(answer, "output", ""), get(answer, "error_output", "")) for answer in answers] == [("passed", "", ""), ("passed", "late in $instance\n", "e\n")]
            end
            send("stop", "second")
            @test run_code("run(`cat`); length(read(`cat`))") == ("passed", "0", "", "")
            # Stock Julia 1.14 throws `shutdown: socket operation on non-socket` here.
            @test run_code("process = open(`cat`, \"r+\"); write(process, \"text\"); closewrite(process); count = length(read(process)); wait(process); count") == ("passed", "4", "", "")
            # The library names each type that these calls make, because an instance makes no other one.
            for (code, value) in ["readlines(`printf 'a\\nb'`)" => "[\"a\", \"b\"]", "[line for line in eachline(`printf 'a\\nb'`; keep = true)]" => "[\"a\\n\", \"b\"]",
                                  "readlines(pipeline(`printf 'b\\na'`, `sort`))" => "[\"a\", \"b\"]", "process = open(`echo a`, \"r\"); lines = [line for line in eachline(process)]; wait(process); lines" => "[\"a\"]",
                                  "read(addenv(`/bin/sh -c 'echo \$A \$B'`, \"A\" => \"x\", \"B\" => 2), String)" => "\"x 2\\n\"", "setenv(`git`, Dict(\"A\" => 1)).env" => "[\"A=1\"]",
                                  "Cmd(`git`; env = Dict(\"A\" => \"x\", \"B\" => \"y\")).env" => "[\"A=x\", \"B=y\"]", "read(pipeline(`cat`; stdin = IOBuffer(\"abc\")), String)" => "\"abc\""]
                @test (code, run_code(code)) == (code, ("passed", value, "", ""))
            end
            # Stock Julia takes each stream here.
            answer = ask_json(send, "evaluate", "first", "run(`cat`, IOContext(IOBuffer(\"a\"), :key => 1))")
            @test (answer["outcome"], answer["reason"]) == ("stopped", "ArgumentError(\"a program can read only from a file, a pipe, a connection or an `IOBuffer`\")")
            # A program goes on at the place of a stream. Stock Julia gives it only the bytes that the process does not hold.
            write(joinpath(folder, "lines"), "a\nb\nc\n")
            @test run_code("stream = open(\"$folder/lines\"); line = readline(stream); rest = read(pipeline(`cat`; stdin = stream), String); string(line, rest, eof(stream))") ==
                  ("passed", repr("ab\nc\ntrue"), "", "")
            send("stop", "first")
            send("branch", "steps", "main")
            @test first(send("set", "steps"; input = STEP_TEXT)) == 0
            process = open(`$(joinpath(folder, "giulia")) run steps`)
            with_time_limit(process) do
                readline(process)
                lines = [readline(process) for _ in 1:6]
                kill(process)
                @test lines == [line for step in 0:2 for line in ("{\"step\": $step, \"output\": \"step $step\\n\"}", "{\"step\": $step, \"state\": $step}")]
            end
            seconds = "98765.$(getpid())"
            answer = send("set", "main"; input = replace(SERVER_TESTS, "SECONDS" => seconds))
            # A change of `ENV` in a test reaches the programs that the test starts, and no other test.
            @test contains(answer[2], "\"passed\": 5, \"problems\": ")
            reasons = Dict(found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"stopped\",(?: \"exception\": \"ArgumentError\",)? \"reason\": \"((?:[^\"\\]|\\.)*)\"", answer[2]))
            @test sort(collect(keys(reasons))) == ["test_late_output()", "test_left_programs_of_a_fault()", "test_without_statement()"]
            @test contains(get(reasons, "test_without_statement()", ""), "has no effect outside of the program unless it declares `outside_effect`, and its run called the function `call_system`")
            @test contains(answer[2], r"\"test\": \"test_left_programs_of_a_crash\(\)\", \"outcome\": \"crashed\"")
            has_left_programs() = success(`pgrep -f $("sleep $seconds")`)
            @test !has_left_programs()
            @test contains(last(send("explain", "main", "test_left_programs_of_a_fault()")), "no number")
            @test contains(last(send("explain", "main", "test_late_output()")), "from the late program")
            @test !has_left_programs()
            send("set", "main"; input = replace(KILL_TEST, "SECONDS" => seconds))
            @test timedwait(() -> !has_left_programs(), 20.0; pollint = 0.05) === :ok

            paths = Dict(name => joinpath(folder, name) for name in ("use_programs", "write_lines", "run_many"))
            for (name, path) in paths
                @test first(send("build", "main", "$name(Vector{String})", path)) == 0
            end
            script = joinpath(folder, "driver.jl")
            write(script, EXECUTABLE_TEXT, "\nexit(use_programs(ARGS))\n")
            results = map((`$(paths["use_programs"])`, `$(Base.julia_cmd()) --startup-file=no $script`)) do command
                output, errors = IOBuffer(), IOBuffer()
                process = run(pipeline(ignorestatus(`$command $folder`); stdin = IOBuffer("the input\nrest\n"), stdout = output, stderr = errors))
                return (process.exitcode, String(take!(output)), String(take!(errors)))
            end
            @test results[1] == results[2]
            writer = open(pipeline(ignorestatus(`$(paths["write_lines"])`), `head -n 1`))
            with_time_limit(first(writer.processes)) do
                @test read(writer, String) == "a line\n"
                wait(writer)
            end
            @test first(writer.processes).termsignal == Base.SIGPIPE
            @test readchomp(`$(paths["run_many"]) 300`) == "0 0"
        end
    end
end
