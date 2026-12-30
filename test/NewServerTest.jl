load_helpers("AddressState", "EditCost", "Example", "GitUse", "InstanceUse", "NewServerUse", "NewStoreUse", "OpenValueProgram", "OutputProgram", "StoreUse")

"The text of an answer of a server in the language."
ask_text(send, arguments...; input = "") = remove_versions(last(send(arguments...; input)))

"Whether two servers in the language give the same text and the same numbers for the branch `main`. The numbers of the programs can differ."
has_same_main(one, other) = all(([], ["--numbers"])) do words
    show(send) = replace(ask_text(send, "show", "main", words...), r"^# program \d+" => "# program")
    return show(one) == show(other)
end

"The number of the rows of some tables in a store of the server in the language."
function read_row_counts(folder, tables)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    try
        return [only(only(run_query!(database, "SELECT COUNT(*) FROM $table"))) for table in tables]
    finally
        Giulia.close_database!(database)
    end
end

"The path and the size of each library in the table `libraries` of a store of the server in the language."
function read_library_rows(folder)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    try
        return [(path, size) for (path, size) in run_query!(database, "SELECT path, size FROM libraries")]
    finally
        Giulia.close_database!(database)
    end
end

"Whether a process holds a lock of a file."
function has_file_lock(path)
    file = stat(path).inode
    return any(eachline("/proc/locks")) do line
        words = split(line)
        return length(words) == 8 && parse(Int, last(split(words[6], ':'))) == file
    end
end

"""
Wait for a process under the server that `is_target` takes, and send `SIGKILL` to it. A process that the loop sees can have ended its work and wait for its
parent, so the loop stops it first. Return the process, or `nothing` when the request task ended.
"""
function kill_first_process(is_target, server, request)
    while !istaskdone(request)
        for process in list_process_tree(server)
            if is_target(process) && stop_process(process.id)
                ccall(:kill, Cint, (Cint, Cint), process.id, 9)
                return process
            end
        end
        pause_look()
    end
    return nothing
end

"The example with two functions that give `mark`, so that a part of an edit shows, and a test that runs for some milliseconds."
make_fault_program(mark) = EXAMPLE * """

    function first_mark()
        return $mark
    end

    function second_mark()
        return $mark
    end

    function spin(count::Int)
        value = 1
        index = 0
        while index < count
            value = value * 31 + index
            index = index + 1
        end
        return value
    end

    function test_marks()
        return first_mark() == second_mark()
    end

    function test_spin()
        return spin(20000000) != 0
    end
    """

"The marks of the program of the branch `main`, which are equal when the store has each edit whole."
read_marks(folder) = [parse(Int, found[1]) for found in eachmatch(r"_mark\(\)\n    return (\d+)", last(send_command(folder, "show", "main")))]

@testset "the server in the language" begin
    @testset "a wrong command gives the help" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test send("tset", "main") == (1, Giulia.write_usage("giulia"))
                @test send("list") == (1, Giulia.write_usage("list"))
                # Many agents ask at the same time, and some leave before the answer.
                answers = asyncmap(_ -> send("what"), 1:200; ntasks = 40)
                @test all(==((1, Giulia.write_usage("giulia"))), answers)
                @test !success(pipeline(`$(get_server_program()) start $folder`; stdout = devnull, stderr = devnull))
                @test send("what") == (1, Giulia.write_usage("giulia"))
            end
            # A new server takes the store of one that ended.
            with_new_server(send -> (@test send("what") == (1, Giulia.write_usage("giulia"))), folder)
        end
    end

    @testset "a command reads its input at each place of the `-`, and a command without an input does not wait for one" begin
        make_wrap(value) = "function wrap(value::Int)\n    return value - $value\nend\n"
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = make_wrap(1))) == 0
                orders = [["-"], ["-", "--all"], ["--all", "-"], ["--known", "-", "--all"], ["-", "--only", "wrap", "--all"], ["--message", "a text", "-"]]
                foreach(name -> send("branch", name, "main"), ["alice"; string.("bob", eachindex(orders))])
                @test first(send("set", "alice"; input = make_wrap(2))) == 0
                for (index, words) in enumerate(orders)
                    @test first(send("set", "bob$index"; input = make_wrap(3))) == 0
                    # Without the words, both edits of `wrap` are a conflict.
                    code, answer = send("merge", "alice", "bob$index", filter(!=("-"), words)...; input = make_wrap(4))
                    @test (words, code, contains(answer, "\"conflicts\": [{\"slot\": \"wrap(Int)\"")) == (words, 1, true)
                    code, answer = send("merge", "alice", "bob$index", words...; input = make_wrap(4))
                    @test (words, code, contains(answer, "\"conflicts\"")) == (words, 0, false)
                    @test contains(ask_text(send, "show", "bob$index"), "value - 4")
                end
                # An agent gives the input through a pipe. The end of the text comes after the 65,536 bytes that a pipe holds, so the client reads it to the end.
                send("branch", "carol", "main"), send("set", "carol"; input = make_wrap(3))
                long_text = replace(make_wrap(5), "    return" => "    # A comment.\n"^6000 * "    return")
                @test first(run_client(folder, ["merge", "alice", "carol", "-"], IOBuffer(long_text))) == 0
                @test contains(ask_text(send, "show", "carol"), "value - 5")
                # In these commands, `-` is a text or a name, and the input of an agent can stay open.
                number = match(r"^# program (\d+)", ask_text(send, "show", "main"))[1]
                for words in (["list", "main", "-"], ["show", "main", "-"], ["delete", "main", "--from", number, "-"], ["merge", "-", "main"], ["evaluate", "-", "1"],
                              ["merge", "--message", "-", "main", "bob1"], ["evaluate", "--message", "-", "main", "1"])
                    client = open(ignorestatus(`$(joinpath(folder, "giulia")) $words`), "r+")
                    with_time_limit(() -> wait(client), client, 10)
                    @test (words, client.termsignal) == (words, 0)
                    close(client)
                end
                @test contains(ask_text(send, "list", "main", "-"), "wrap(Int)")
            end
        end
    end

    @testset "a result of a test holds until the code that ran changes" begin
        tests(answer) = match(r"\"tests\": (\{.*\})\}\n$", answer)[1]
        program = """
            function wrap(value::Int)
                return value + 1
            end
            function test_wrap()
                return wrap(1) == 2
            end
            function test_wrong()
                return wrap(1) == 3
            end
            function other(value::Int)
                return value * 2
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = program)
                @test code == 0
                @test tests(answer) ==
                      """{"passed": 1, "problems": [{"test": "test_wrong()", "outcome": "failed", "signal": 0, "used": ["test_wrong()", "wrap(Int)"]}], "blocked": [], "compiled_count": 3, "ran_count": 2}"""
                # The same text again, and an edit of a function that no test calls, compile nothing and run nothing.
                @test endswith(tests(last(send("set", "main"; input = program))), "\"compiled_count\": 0, \"ran_count\": 0}")
                @test endswith(tests(last(send("set", "main"; input = "function other(value::Int)\n    return value * 3\nend\n"))), "\"compiled_count\": 0, \"ran_count\": 0}")
                # An edit of `wrap` runs both tests again.
                code, answer = send("set", "main"; input = "function wrap(value::Int)\n    return value + 2\nend\n")
                @test startswith(tests(answer), """{"passed": 1, "problems": [{"test": "test_wrap()", "outcome": "failed", """)
                @test endswith(tests(answer), "\"ran_count\": 2}")
            end
            # A new server finds the kept results.
            with_new_server(folder) do send
                @test send("test", "main") == (1, """{"passed": 1, "problems": [{"test": "test_wrap()", "outcome": "failed", "signal": 0, "used": ["test_wrap()", "wrap(Int)"]}], """ *
                                                  """"blocked": [], "compiled": [], "ran": []}\n""")
            end
        end
    end

    @testset "a test whose stack was full runs each time, also when it caught the exception" begin
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = FULL_STACK_TESTS)
                @test code == 0 && contains(answer, "\"passed\": 1, ") && endswith(answer, "\"ran_count\": 2}}\n")
                code, answer = send("test", "main")
                @test code == 1 && startswith(answer, """{"passed": 1, "problems": [{"test": "test_parser()", "outcome": "stack_full", "signal": 0, """)
                @test endswith(answer, """"blocked": [], "runs_again": [{"test": "test_caught()", "reason": "its calls filled the whole stack"}], "compiled": [], "ran": ["test_caught()", "test_parser()"]}\n""")
            end
        end
    end

    @testset "the result of a test can be old when a search made one of its weak references empty" begin
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = WEAK_REFERENCE_TESTS)
                @test code == 0 && contains(answer, "\"passed\": 2, \"problems\"") && endswith(answer, "\"ran_count\": 2}}\n")
                @test send("test", "main") == (0, "{\"passed\": 2, \"can_be_old_count\": 1, \"problems\": [], \"blocked\": [], \"compiled\": [], \"ran\": []}\n")
                @test last(send("test", "main", "--again-outside")) ==
                      "{\"passed\": 1, \"changed\": [], \"problems\": [], \"blocked\": [], \"compiled\": [], \"ran\": [\"test_empty()\"]}\n"
            end
        end
    end

    # `test_nothing_outside` and `test_nothing_outside_again` declare the effect, and their runs have none. Each other test uses one thing outside of the program.
    @testset "a result stays until a name of its record changes, and the answer counts those that something outside of the program can change" begin
        program = """
            const LIBC = "libc.so.6"
            function test_time()
                declares(outside_effect)
                return time() > 1.78e9
            end
            function test_clock()
                declares(outside_effect)
                return time_ns() > 0
            end
            function test_sleep()
                declares(outside_effect)
                sleep(0.001)
                return true
            end
            function test_random()
                declares(outside_effect)
                return rand(1:3) < 4
            end
            function test_c_function()
                declares(outside_effect)
                return ccall((:getppid, LIBC), Int32, ()) == Int32(0)
            end
            function test_nothing_outside()
                declares(outside_effect)
                return length([1, 2]) == 2
            end
            function test_nothing_outside_again()
                declares(outside_effect)
                return fetch(@async 3) == 3
            end
            function test_plain()
                return time() == 1.7672256e9
            end
            """
        touching = ["test_c_function()", "test_clock()", "test_random()", "test_sleep()", "test_time()"]
        list(names) = string("[", join(repr.(names), ", "), "]")
        ask_all(ask) = [ask("set", "main"; input = program), ask("test", "main"), ask("set", "main"; input = "function test_more()\n    return true\nend"),
                        ask("set", "main"; input = "function test_time()\n    declares(outside_effect)\n    return time() > 1.79e9\nend"), ask("test", "main")]
        function check_answers(answers)
            problem = "{\"test\": \"test_c_function()\", \"outcome\": \"failed\", "
            @test contains(answers[1], "\"passed\": 7, \"problems\": [$problem\"signal\"") && contains(answers[1], "\"ran_count\": 8")
            @test startswith(answers[2], "{\"passed\": 7, \"can_be_old_count\": 5, \"problems\": [$problem\"signal\": 0, \"can_be_old\": true, ") && endswith(answers[2], "\"ran\": []}\n")
            @test contains(answers[3], "\"passed\": 8, \"can_be_old_count\": 5, ") && contains(answers[3], "\"ran_count\": 1")
            @test contains(answers[4], "\"can_be_old_count\": 4, ") && contains(answers[4], "\"ran_count\": 1")
            @test contains(answers[5], "\"can_be_old_count\": 5, ") && endswith(answers[5], "\"ran\": []}\n")
        end
        check_answers(with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text)))
        mktempdir() do folder
            with_new_server(folder) do send
                check_answers(ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input)))))
                code, answer = send("test", "main", "--again-outside")
                @test code == 1 && contains(answer, "\"changed\": [], \"problems\": [{\"test\": \"test_c_function()\"") && endswith(answer, "\"ran\": $(list(touching))}\n")
                send("set", "main"; input = join(("function $test\n    return true\nend\n" for test in touching)))
                @test send("test", "main", "--again-outside") == (0, "{\"passed\": 0, \"changed\": [], \"problems\": [], \"blocked\": [], \"compiled\": [], \"ran\": []}\n")
            end
        end
    end

    @testset "the store keeps the end of a test that an error of the program stopped, with its reason, the calls and the tasks" begin
        program = """
            struct Limited
                size::Int
            end
            maintains(Limited, limited -> limited.size < 10)
            struct OwnError <: Exception
                size::Int
            end
            function make_limited(size::Int)
                return Limited(size)
            end
            function test_condition()
                return make_limited(12).size == 12
            end
            function test_error()::Bool
                error("a \\\"text\\\"\\nin two lines")
            end
            function test_index()
                return Int[][1] == 1
            end
            function test_own_error()::Bool
                throw(OwnError(3))
            end
            function test_tuple()::Bool
                throw((1, "a"))
            end
            function test_wait()
                condition = Base.Condition()
                wait(@async wait(condition))
                return true
            end
            """
        ask_all(ask) = [ask("set", "main"; input = program), ask("test", "main"), ask("set", "main"; input = "function test_error()\n    return true\nend"), ask("test", "main")]
        get_problems(answer) = answer[findfirst("\"problems\": ", answer)[1]:findfirst("\"blocked\": ", answer)[1]-1]
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                for found in (julia_answers, answers)
                    @test contains(found[1], "\"passed\": 0, ") && contains(found[1], "\"ran_count\": 6")
                    @test contains(found[2], "{\"passed\": 0, \"problems\": [") && endswith(found[2], "\"ran\": []}\n") && count("\"outcome\": \"stopped\"", found[2]) == 6
                    @test get_problems(found[1]) == get_problems(found[2])
                    @test contains(found[4], "\"passed\": 1, ") && endswith(found[4], "\"ran\": []}\n")
                end
                @test get_problems(answers[2]) == get_problems(julia_answers[2])
                # A new run gives the same answer as the kept one.
                again = last(send("test", "main", "--again"))
                @test contains(again, "\"changed\": [], ") && get_problems(again) == get_problems(answers[4])
                explained = last(send("explain", "main", "test_index()"))
                @test contains(explained, "\"outcome\": \"stopped\"") && contains(explained, "BoundsError")
            end
        end
    end

    @testset "a test that ended at a limit, in a crash or at a missing C function, or whose record can not name a symbol or a missing type, runs each time" begin
        program = """
            const LIBC = "libc.so.6"
            const LIBC_no_such_function_is_pure = true
            function test_time_over()
                values = [1]
                while length(values) == 1
                    values[1] = rem(values[1] + 1, 1000)
                end
                return true
            end
            function hide(value::Any)::Any
                return value
            end
            function count_parts(value::T) where {T}
                return length(value)
            end
            function test_crash()
                declares(outside_effect)
                count_parts(hide((hide(1), hide("one"), hide(1.5))))
                return ccall((:abort, LIBC), Int32, ()) == Int32(0)
            end
            function test_end()
                declares(outside_effect)
                count_parts(hide((hide(1), hide("one"), hide(1.5))))
                return ccall((:exit, LIBC), Int32, (Int32,), Int32(1)) == Int32(0)
            end
            function test_missing()
                return ccall((:no_such_function, LIBC), Int32, ()) == Int32(0)
            end
            function read_kind(value::Val)
                return 1
            end
            function read_kind(value::Val{:dark})
                return 2
            end
            function test_named_symbol()
                return read_kind(hide(Val(Symbol(string("a", "-b"))))) == 2
            end
            function test_symbol()
                count_parts(hide((hide(1), hide("one"), hide(1.5))))
                return read_kind(hide(Val(Symbol(string("a", ",b"))))) == 2
            end
            struct Label
                size::Int
            end
            struct Couple{S,T}
                first::S
                second::T
            end
            function make_open_couples(::T) where {T}
                return Couple{T}[]
            end
            function get_part(::Vector{T}) where {T}
                return T
            end
            function test_open_field()
                return fieldtype(get_part(make_open_couples(hide(Label(1))))::Type, :second) === Int
            end
            function test_memory()
                return length(Vector{Int}(undef, 1000000000000)) == 1
            end
            """
        tests = "[\"test_crash()\", \"test_end()\", \"test_memory()\", \"test_missing()\", \"test_open_field()\", \"test_symbol()\", \"test_time_over()\"]"
        ask_all(ask) = [ask("set", "main"; input = program), ask("test", "main"), ask("test", "main")]
        # The field names the tests that the program ended. For each other one, the problem says why it runs again.
        again = "\"runs_again\": [" * join(("{\"test\": \"$test()\", \"reason\": \"its run used a type that a kept result can not name\"}" for test in ("test_open_field", "test_symbol")), ", ") * "], "
        is_expected(answers) = contains(answers[1], "\"ran_count\": 8") && all(contains(again), answers) && all(answer -> startswith(answer, "{\"passed\": 0, \"problems\"") && endswith(answer, "\"ran\": $tests}\n"), answers[2:3])
        # A wrong answer can depend on the numbers of the program, which come from the seed. So a red run shows the seed and what each answer says about the tests.
        function check_answers(answers, seed)
            is_expected(answers) && return true
            println("the seed of the server: $seed")
            for answer in answers
                println("an answer: ", first(answer, 150))
                foreach(part -> println("  ", part.match), eachmatch(r""""(ran_count|passed)": \d+|"ran": \[[^\]]*\]|"test": "[^"]*", "outcome": "[^"]*"(, "reason": "[^"]*")?""", answer))
            end
            return false
        end
        seed = (Giulia.draw_seed() >> 34) + 1
        @test check_answers(with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text); draw_seed = () -> seed), seed)
        mktempdir() do folder
            with_new_server(folder; seed) do send
                @test check_answers(ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input)))), seed)
            end
        end
    end

    # The declaration of `access` is wrong: whether a file exists is no argument. So the test gives three outcomes with one code, and other functions run.
    @testset "a test runs again with --again, and the answer names each kept outcome that is not the new one" begin
        mktempdir() do folder
            with_new_server(folder) do send
                first_file, second_file, third_file = joinpath.(folder, ("first", "second", "third"))
                touch(first_file)
                send("set", "main"; input = """
                    const LIBC = "libc.so.6"
                    const LIBC_access_is_pure = true
                    function has_file(path::String)
                        return ccall((:access, LIBC), Int32, (Ptr{UInt8}, Int32), path, Int32(0)) == Int32(0)
                    end
                    const LIBC_abort_is_pure = true
                    function check_file()
                        return true
                    end
                    function end_process()
                        return ccall((:abort, LIBC), Int32, ()) == Int32(0)
                    end
                    function test_file()::Bool
                        if has_file("$first_file")
                            return check_file()
                        elseif has_file("$second_file")
                            return false
                        elseif has_file("$third_file")
                            return end_process()
                        end
                        error("there is no file")
                    end
                    function test_wrong()
                        return 1 == 2
                    end
                    """)
                test(words...) = send("test", "main", words...)
                wrong = """{"test": "test_wrong()", "outcome": "failed", "signal": 0, "used": ["test_wrong()"]}"""
                # Each test runs again, no code compiles again, and nothing changed.
                @test test("--again") == (1, """{"passed": 1, "changed": [], "problems": [$wrong], "blocked": [], "compiled": [], "ran": ["test_file()", "test_wrong()"]}\n""")
                # A test that the command names, also two times. The answer has only this test.
                @test test("--again", "test_file", "test_file()") == (0, """{"passed": 1, "changed": [], "problems": [], "blocked": [], "compiled": [], "ran": ["test_file()"]}\n""")
                # A wrong row in the store. The answer is not good, although each test of it passes now.
                database = Giulia.open_database(joinpath(folder, "store.sqlite"))
                run_query!(database, "UPDATE results SET outcome = 1 - outcome")
                Giulia.close_database!(database)
                @test startswith(last(test()), """{"passed": 1, "problems": [{"test": "test_file()", "outcome": "failed", """)
                @test test("--again", "test_file") ==
                      (1, """{"passed": 1, "changed": [{"test": "test_file()", "before": "failed", "now": "passed"}], "problems": [], "blocked": [], "compiled": [], "ran": ["test_file()"]}\n""")
                @test startswith(last(test()), """{"passed": 2, "problems": [], """)
                @test contains(last(test("--again")), """"changed": [{"test": "test_wrong()", "before": "passed", "now": "failed"}], "problems": [$wrong]""")
                # The new run uses other functions, and only its result stays.
                mv(first_file, second_file)
                @test startswith(last(test()), "{\"passed\": 1, ")
                @test contains(last(test("--again")), """"changed": [{"test": "test_file()", "before": "passed", "now": "failed"}], """)
                @test endswith(last(test()), """"used": ["ccall((:access, LIBC))", "has_file(String)", "test_file()"]}, $wrong], "blocked": [], "compiled": [], "ran": []}\n""")
                @test read_row_counts(folder, ["results"]) == [2]
                rm(second_file)
                @test contains(last(test("--again")), """"changed": [{"test": "test_file()", "before": "failed", "now": "stopped"}], """)
                @test read_row_counts(folder, ["results"]) == [2]
                # A new outcome that the store does not keep also takes the old one away.
                touch(third_file)
                @test contains(last(test("--again")), """"changed": [{"test": "test_file()", "before": "stopped", "now": "crashed"}], """)
                @test read_row_counts(folder, ["results"]) == [1]
                @test contains(last(test("--again")), "\"changed\": [], ")
                @test endswith(last(test()), "\"ran\": [\"test_file()\"]}\n")
                @test test("--again", "check_file") == (1, "{\"error\": \"the branch main has no test check_file\"}\n")
                @test send("test", "--again", "main") == (1, Giulia.write_usage("test"))
            end
        end
        @test chomp(with_server(server -> ask_server(server, "test", "main", "--again").text)) == "{\"error\": \"only the server in the language takes --again\"}"
    end

    # A change of the text of the machine gives the store of a computer with another processor.
    @testset "on another processor, only the tests that give C a float or take one run again" begin
        program = """
            const LIBC = "libc.so.6"
            const LIBM = "libm.so.6"
            const LIBC_strlen_is_pure = true
            const LIBC_memcmp_is_pure = true
            const LIBM_fabs_is_pure = true
            struct Point
                x::Float64
                y::Float64
            end
            struct Shape
                number::Int
                corner::Point
            end
            function find_distance(x::Float64)
                return ccall((:fabs, LIBM), Float64, (Float64,), x)
            end
            function test_distance()
                return find_distance(-2.5) == 2.5
            end
            function test_length()
                return ccall((:strlen, LIBC), Int, (Ptr{UInt8},), "four") == 4
            end
            function test_shapes()
                shapes = [Shape(1, Point(2.0, 3.0))]
                return ccall((:memcmp, LIBC), Int32, (Ptr{Shape}, Ptr{Shape}, Int), shapes, shapes, 24) == Int32(0)
            end
            function test_sum()
                return 0.5 + 0.25 == 0.75
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test contains(last(send("set", "main"; input = program)), "\"tests\": {\"passed\": 4, ")
                @test send("test", "main") == (0, """{"passed": 4, "problems": [], "blocked": [], "compiled": [], "ran": []}\n""")
            end
            database = Giulia.open_database(joinpath(folder, "store.sqlite"))
            run_query!(database, "UPDATE texts SET text = text || ',+other' WHERE number IN (SELECT machine FROM code)")
            Giulia.close_database!(database)
            with_new_server(folder) do send
                code, answer = send("test", "main")
                @test code == 0 && startswith(answer, "{\"passed\": 4, ")
                @test endswith(answer, "\"ran\": [\"test_distance()\", \"test_shapes()\"]}\n")
                @test contains(answer, "\"find_distance(Float64)\", \"test_distance()\", \"test_shapes()\", \"type ")
                @test !contains(answer, "test_length()") && !contains(answer, "test_sum()")
                @test endswith(last(send("test", "main")), "\"compiled\": [], \"ran\": []}\n")
            end
        end
    end

    # Both tests call `area` through `measure` with a value of the open type `Shape`. The new method changes the selection only for a `Box`.
    # The call selects in the same way with a keyword.
    @testset "a new method runs again only the tests whose selection it changes$given" for (keyword, given) in (("", ""), ("; scale::Int = 1", "; scale = 2"))
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function area(shape::Shape$keyword)
                return 0
            end
            function measure(shapes::Vector{Shape})
                total = 0
                for shape in shapes
                    total = total + area(shape$given)
                end
                return total
            end
            function test_boxes()
                shapes = Shape[]
                push!(shapes, Box(2))
                return measure(shapes) == 0
            end
            function test_circles()
                shapes = Shape[]
                push!(shapes, Circle(3))
                return measure(shapes) == 0
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                code, answer = send("set", "main"; input = "function area(box::Box$keyword)\n    return 4\nend\n")
                @test code == 0 && endswith(answer, "\"ran_count\": 1}}\n")
                @test contains(answer, "\"test\": \"test_boxes()\", \"outcome\": \"failed\"")
                code, answer = send("set", "main"; input = "function area(box::Box$keyword)\n    return 0\nend\n")
                @test code == 0 && contains(answer, "\"passed\": 2, ") && endswith(answer, "\"ran_count\": 1}}\n")
            end
            # A new server finds the selections of the kept results in the store.
            with_new_server(folder) do send
                @test send("test", "main") == (0, """{"passed": 2, "problems": [], "blocked": [], "compiled": [], "ran": []}\n""")
            end
        end
    end

    @testset "a test runs again only when a field that it found by its name changes" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = FOUND_FIELD_PROGRAM)) == 0
                @test [arguments => send_tested_edit(send, arguments, input) for ((arguments, input), _) in FOUND_FIELD_EDITS] ==
                      [arguments => expected for ((arguments, _), expected) in FOUND_FIELD_EDITS]
            end
            # A new server finds what a kept result found by a name in the store.
            with_new_server(folder) do send
                @test send("test", "main") == (0, """{"passed": 3, "problems": [], "blocked": [], "compiled": [], "ran": []}\n""")
                @test send_tested_edit(send, MORE_FIELDS_EDIT, "") == (0, 1, ["test_box()"])
                @test contains(last(send("test", "main")), "\"reason\": \"Box has more than one field size\"")
            end
        end
    end

    @testset "an edit of a field compiles and runs only what uses it" begin
        mktempdir(folder -> with_new_server(folder) do send
            @test first(send("set", "main"; input = make_field_use_program(5))) == 0
            @test startswith(last(send("test", "main")), "{\"passed\": 10, \"problems\": []")
            edits = make_field_use_edits(5)
            @test [arguments => send_tested_edit(send, arguments, input)[1:2] for ((arguments, input), _) in edits] == [arguments => counts for ((arguments, _), counts) in edits]
        end)
    end

    # No code of a function has the abstract types above `Box`: the run reads them in the description of the type.
    @testset "a new supertype runs again only the tests that read the supertypes of the struct: $reader" for (reader, reads, outcome, first_difference) in
            (("isa", "return value isa Shape", "failed", "\"first_difference\": {\"call\": \"read_shape(Box(2))\", \"place\": \"result\", \"before\": \"true\", \"now\": \"false\""),
             ("declares", "try\n    leave(value)\ncatch\n    return true\nend\nreturn false", "stopped", "\"first_difference\": {\"call\": \"leave(Box(2))\""),
             ("a selection", "return is_known(value)", "failed", "\"first_difference\": {\"call\": \"is_known(Box(2))\", \"place\": \"result\", \"before\": \"true\", \"now\": \"false\""),
             ("hasmethod", "return hasmethod(name_shape, Tuple{typeof(value)})", "failed", "\"first_difference\": {\"call\": \"read_shape(Box(2))\", \"place\": \"result\", \"before\": \"true\", \"now\": \"false\""))
        program = """
            abstract type Shape <: Exception end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function throw_value(value::Exception)
                throw(value)
            end
            function leave(value::Exception)
                declares(throws, Shape)
                throw_value(value)
            end
            function is_known(value::Exception)
                return false
            end
            function is_known(shape::Shape)
                return true
            end
            function name_shape(shape::Shape)
                return "a shape"
            end
            function read_shape(value::Exception)
                $reads
            end
            function test_box()
                return read_shape(Box(2))
            end
            function test_circle()
                return read_shape(Circle(3))
            end
            """
        make_box(supertype) = "struct Box <: $supertype\n    size::Int\nend\n"
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                code, answer = send("set", "main"; input = make_box("Exception"))
                @test code == 0 && endswith(answer, "\"ran_count\": 1}}\n")
                @test contains(answer, "\"test\": \"test_box()\", \"outcome\": \"$outcome\"") && !contains(answer, r"\"used\": \[[^\]]*\"type ")
                @test contains(last(send("explain", "main", "test_box()")), first_difference)
                code, answer = send("set", "main"; input = make_box("Shape"))
                @test code == 0 && contains(answer, "\"passed\": 2, ") && endswith(answer, "\"ran_count\": 0}}\n")
            end
            # A new server finds the types of the kept results in the store.
            with_new_server(folder) do send
                @test send("test", "main") == (0, """{"passed": 2, "problems": [], "blocked": [], "compiled": [], "ran": []}\n""")
            end
        end
    end

    @testset "an edit of a program with selections checks, compiles and runs only what it reaches" begin
        mktempdir() do folder
            with_new_server(folder) do send
                measure_selection_edits(send, folder, 3) do edit, code, answer, cost
                    blocked = String[found[1] for found in eachmatch(r"\{\"test\": \"([^\"]*)\", \"error_in\"", answer)]
                    counts = "\"compiled_count\": $(length(edit.compiled)), \"ran_count\": $(length(edit.ran))}}\n"
                    @test [[edit.name, string(code), last(answer, length(counts))], cost.checked, cost.compiled, cost.ran, blocked] ==
                          [[edit.name, "0", counts], edit.checked, edit.compiled, edit.ran, edit.blocked]
                end
                # The method that broke its promise gets a repair, and the tests that waited for it have their kept results.
                (code, answer), cost = measure_edit(() -> send("set", "edit-8"; input = "function width(item::Image)::Int\n    return 5\nend\n"), folder)
                @test code == 0 && contains(answer, "\"passed\": 15, \"problems\": [], \"blocked\": []")
                @test [cost.checked, cost.compiled, cost.ran] == [["width(Image)"], String[], String[]]
            end
        end
    end

    @testset "a new method for the type of a tuple runs each test again whose selection it changes" begin
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = TUPLE_SELECTION_PROGRAM)
                @test code == 0 && contains(answer, "\"passed\": $(length(TUPLE_SELECTIONS)), ")
                for (result, passed) in ((2, 1), (1, length(TUPLE_SELECTIONS)))
                    code, answer = send("set", "main"; input = make_tuple_methods(result))
                    @test code == 0 && contains(answer, "\"passed\": $passed, ") && endswith(answer, "\"ran_count\": $(length(CHANGED_TUPLE_TESTS))}}\n")
                    @test contains(last(send("test", "main", "--again")), "\"changed\": []")
                end
            end
        end
    end

    # The run process answers the `hasmethod` of both tests. The new method changes its answer only for a `Box`.
    @testset "a new method runs again only the tests whose hasmethod it changes" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function corner(circle::Circle)
                return 1
            end
            function count_corners(shapes::Vector{Shape})
                count = 0
                for shape in shapes
                    if hasmethod(corner, Tuple{typeof(shape)})
                        count = count + 1
                    end
                end
                return count
            end
            function test_boxes()
                shapes = Shape[]
                push!(shapes, Box(2))
                return count_corners(shapes) == 0
            end
            function test_circles()
                shapes = Shape[]
                push!(shapes, Circle(3))
                return count_corners(shapes) == 1
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = program)
                @test code == 0 && contains(answer, "\"passed\": 2, ")
                code, answer = send("set", "main"; input = "function corner(box::Box)\n    return 4\nend\n")
                @test code == 0 && endswith(answer, "\"ran_count\": 1}}\n")
                @test contains(answer, "\"test\": \"test_boxes()\", \"outcome\": \"failed\"")
            end
            with_new_server(folder) do send
                code, answer = send("test", "main")
                @test contains(answer, "\"passed\": 1, ") && endswith(answer, "\"ran\": []}\n")
            end
        end
    end

    # The run process selects the method of the `invoke` of both tests for the type of the shape and for `Any`. A new method for a `Box` and an `Int`
    # changes nothing, and one for a `Box` and `Any` changes one test.
    @testset "a new method runs again only the tests whose invoke it changes" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function corner(circle::Shape, scale::Any)
                return 0
            end
            function corner(circle::Circle, scale::Any)
                return 1
            end
            function count_corners(shapes::Vector{Shape})
                count = 0
                for shape in shapes
                    count = count + invoke(corner, Tuple{typeof(shape), Any}, shape, 2)
                end
                return count
            end
            function test_boxes()
                shapes = Shape[]
                push!(shapes, Box(2))
                return count_corners(shapes) == 0
            end
            function test_circles()
                shapes = Shape[]
                push!(shapes, Circle(3))
                return count_corners(shapes) == 1
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = program)
                @test code == 0 && contains(answer, "\"passed\": 2, ")
                # The call selects for `Any` at the second place, so a method for an `Int` there does not take part.
                code, answer = send("set", "main"; input = "function corner(box::Box, scale::Int)\n    return 4\nend\n")
                @test code == 0 && endswith(answer, "\"ran_count\": 0}}\n")
                code, answer = send("set", "main"; input = "function corner(box::Box, scale::Any)\n    return 4\nend\n")
                @test code == 0 && endswith(answer, "\"ran_count\": 1}}\n")
                @test contains(answer, "\"test\": \"test_boxes()\", \"outcome\": \"failed\"")
            end
            with_new_server(folder) do send
                code, answer = send("test", "main")
                @test contains(answer, "\"passed\": 1, ") && endswith(answer, "\"ran\": []}\n")
            end
        end
    end

    @testset "an edit gives a warning for a call that fits two methods without a winner, and the program runs" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            function combine(a::Box, b::Shape)
                return 1
            end
            function combine(a::Shape, b::Box)
                return 2
            end
            function combine_all(a::Shape, b::Shape)
                return combine(a, b)
            end
            """
        warnings = """"blocked_count": 0, "warnings": [{"slot": "combine_all(Shape, Shape)", "line": 2, "message": "the call combine(Shape, Shape) fits """ *
                """combine(Box, Shape) and combine(Shape, Box) for values of the types (Box, Box), and none of them accepts fewer types, so the run stops """ *
                """for them; write a method for combine(Box, Box), or make one of them narrower"}]"""
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = program)
                @test code == 0 && contains(sort_selection_names(answer), warnings)
            end
            # A new process reads the warnings from the list of the store.
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = "function other()\n    return 1\nend\n")
                @test code == 0 && contains(sort_selection_names(answer), warnings)
                code, answer = send("set", "main"; input = "function combine(a::Box, b::Box)\n    return 3\nend\n")
                @test code == 0 && !contains(answer, "warnings")
            end
        end
    end

    @testset "the list of warnings has the line in the newest text of each function" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            function combine(a::Box, b::Shape)
                return 1
            end
            function combine(a::Shape, b::Box)
                return 2
            end
            function combine_all(a::Shape, b::Shape)
                return combine(a, b)
            end
            """
        find_warnings(answer) = [(found[1], parse(Int, found[2]), found[3]) for found in
                                 eachmatch(r"\{\"slot\": \"([^\"]*)\", \"line\": (\d+), \"message\": \"the call (\w+)", answer)]
        mktempdir() do folder
            # One process keeps the program from edit to edit, so it can keep the lines of a text too.
            with_new_server(folder) do send
                _, answer = send("set", "main"; input = program)
                @test find_warnings(answer) == [("combine_all(Shape, Shape)", 2, "combine")]
                _, answer = send("set", "main"; input = "function other()\n    return 1\nend\n")
                @test find_warnings(answer) == [("combine_all(Shape, Shape)", 2, "combine")]
                _, answer = send("set", "main"; input = "function combine_all(a::Shape, b::Shape)\n    count = 1\n    return count + combine(a, b)\nend\n")
                @test find_warnings(answer) == [("combine_all(Shape, Shape)", 3, "combine")]
                number = match(r"^\{\"program\": (\d+)", answer)[1]
                code, _ = send("rename", "main", "--from", number, "combine", "join_shapes")
                @test code == 0
                _, answer = send("set", "main"; input = "function other()\n    return 2\nend\n")
                @test find_warnings(answer) == [("combine_all(Shape, Shape)", 3, "join_shapes")]
                _, answer = send("set", "main"; input = "# Join two shapes.\nfunction combine_all(a::Shape, b::Shape)\n    return join_shapes(a, b)\nend\n")
                @test find_warnings(answer) == [("combine_all(Shape, Shape)", 3, "join_shapes")]
            end
        end
    end

    @testset "an edit of an abstract type changes the order of two methods" begin
        # No value fits both methods of `combine` until each `Shape` is a `Solid`. The names of the types say so before the edit, and the edit changes no method.
        program = """
            abstract type Solid end
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            function combine(a::Box, b)
                return 1
            end
            function combine(a::Solid, b::Box)
                return 2
            end
            function combine_all(a, b)
                return combine(a, b)
            end
            function test_boxes()
                return combine_all(Box(1), Box(2)) == 1
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = program)
                @test code == 0 && contains(answer, "\"passed\": 1") && !contains(answer, "warnings")
                for _ in 1:2
                    _, answer = send("set", "main"; input = "abstract type Shape <: Solid end\n")
                    @test contains(answer, "for values of the types (Box, Box), and none of them accepts fewer types") && contains(answer, "\"passed\": 0")
                    code, answer = send("set", "main"; input = "abstract type Shape end\n")
                    @test code == 0 && contains(answer, "\"passed\": 1") && !contains(answer, "warnings")
                end
            end
        end
    end

    @testset "an error in a function with keywords is an error of its method, as in the server in Julia" begin
        # The call with keywords has a slot that the compiler makes, and the definition of the method has the lines of the error.
        program = """
            function f1(a3::Int; k1::Int = 1)::Int
                x = g(1)
                return 1
            end
            """
        julia_answer = with_server(server -> ask_server(server, "set", "main"; input = program).text)
        @test contains(julia_answer, """"errors": [{"slot": "f1(Int)", "line": 2, "message": "there is no function or struct g"}]""")
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = program)
                @test code == 0 && chomp(remove_versions(answer)) == chomp(julia_answer)
            end
        end
    end

    @testset "a call with an open value that can reach a method with an error blocks its function, as in the server in Julia" begin
        # The written result type keeps the result of `select f(Any)` known, so the block `methods f(Any)` holds the entries of `f(Int)`. They are
        # slots that the compiler makes: no test and no function that the count names.
        callers = """
            function g(x)
                return f(x)
            end

            function test_g()
                return g(1) === 1
            end
            """
        wrong_body = "function f(x::Int)::Union{Nothing,Int}\n return x + :a\nend\n"
        # No value of a type with an error can exist, so the entries of a method with such an argument have no code.
        wrong_type = "struct Wrong\n self::Wrong\nend\nfunction f(x::Wrong)::Int\n return 1\nend\nfunction f(x::Int)::Int\n return x\nend\n"
        for (program, count, slot) in ((wrong_body * callers, 2, "f(Int)"), (wrong_type * callers, 3, "Wrong"))
            # Both servers name only the direct callers of a method in `callers`, and `g` selects `f` when it runs.
            julia_answer = with_server(server -> ask_server(server, "set", "main"; input = program).text)
            @test contains(julia_answer, """"blocked_count": $count, "tests": {"passed": 0, "problems": [], "blocked": [{"test": "test_g()", "error_in": "$slot"}]""")
            mktempdir() do folder
                with_new_server(folder) do send
                    code, answer = send("set", "main"; input = program)
                    @test code == 0 && chomp(remove_versions(answer)) == chomp(julia_answer)
                end
            end
        end
    end

    @testset "a field whose type is a struct with an error and with types in braces names the struct as the reason, as in the server in Julia" begin
        program = """
            struct Wrong{T}
                self::Wrong
            end
            struct Holder
                item::Wrong{Vector{Int}}
            end
            function copy_holder(holder::Holder)::Holder
                return holder
            end
            function make_holder()::Holder
                return copy_holder(make_holder())
            end
            function test_holder()
                return copy_holder(make_holder()) isa Holder
            end
            """
        julia_answer = with_server(server -> ask_server(server, "set", "main"; input = program).text)
        @test contains(julia_answer, """"blocked": [{"test": "test_holder()", "error_in": "Wrong"}]""")
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = program)
                @test code == 0 && chomp(remove_versions(answer)) == chomp(julia_answer)
            end
        end
    end

    @testset "a valid struct can name a type with an error, and the tests that need its type number run, as in the server in Julia" begin
        # A field that is an address needs only the names of its types. No value of `Holder` can exist, and `x isa Holder` needs its description all the same.
        wrong_types = ("struct Wrong\n self::Wrong\nend\nstruct Holder\n items::Vector{Wrong}\nend\n",
                       "mutable struct Wrong\n lost::Lost\nend\nstruct Holder\n item::Wrong\nend\n",
                       "abstract type Wrong <: Lost end\nstruct Holder\n item::Wrong\nend\n")
        test = "function is_holder(x)\n return x isa Holder\nend\nfunction test_holder()\n return !is_holder(1)\nend\n"
        for program in wrong_types .* test
            julia_answer = with_server(server -> ask_server(server, "set", "main"; input = program).text)
            @test contains(julia_answer, """"blocked_count": 0, "tests": {"passed": 1,""")
            mktempdir() do folder
                with_new_server(folder) do send
                    code, answer = send("set", "main"; input = program)
                    @test code == 0 && chomp(remove_versions(answer)) == chomp(julia_answer)
                end
            end
        end
    end

    @testset "a struct keeps its methods when the server checks a program again with other settings" begin
        # No check of the program asks for the methods of `Span`, because the body of its method calls no `Span`. The check with the other settings must
        # bring them into its line all the same, or the next call of `Span(Int)` finds only the fields.
        program = """
            struct Span
                low::Int
                high::Int
            end
            function Span(value::Int)
                return make_span(value)
            end
            """
        error = """{"slot": "Span(Int)", "line": 2, "message": "there is no function or struct make_span"}"""
        mktempdir() do folder
            for (settings, input) in (("", program), ("copy limit=0", "function get_high()\n    return Span(2).high\nend\n"))
                process = start_new_server(folder; settings)
                try
                    code, answer = send_command(folder, "set", "main"; input)
                    @test code == 0 && contains(answer, """"errors": [$error]""")
                finally
                    kill(process, Base.SIGKILL)
                    wait(process)
                end
            end
        end
    end

    @testset "a struct that a whole text leaves out is the function of its methods, as in the server in Julia" begin
        program = "# group first.gl\n\nstruct Row\n    a::Int\nend\n\nconst A = 1\n\n# group more.gl\n\nfunction Row(a::Bool)\n    return 1\nend\n"
        # The last text has the struct again, but its thing is a function now.
        requests = [["set", "main", "--whole"] => program, ["set", "main", "first.gl", "--whole"] => "const A = 1\n", ["show", "main", "--numbers"] => "",
                    ["set", "main", "first.gl"] => "struct Row\n    a::Int\nend\n"]
        julia_answers = with_server(server -> [chomp(ask_server(server, arguments...; input).text) for (arguments, input) in requests])
        @test contains(julia_answers[2], """{"slot": "Row", "change": "changed\"""") && contains(julia_answers[3], "function Row₃(a::Bool)")
        mktempdir() do folder
            with_new_server(folder) do send
                @test [chomp(remove_versions(last(send(arguments...; input)))) for (arguments, input) in requests] == julia_answers
            end
        end
    end

    @testset "a text with a space in front of its first group line is no good answer without the definitions" begin
        text = "# group motion.gl\n\nfunction double(x::Int)\n    return 2 * x\nend\n"
        mktempdir() do folder
            with_new_server(folder) do send
                for input in (" " * text, "\t" * text, "\n " * text, replace(text, r"^(?=.)"m => "    ")), form in ((), ("--whole",))
                    @test send("set", "main", form...; input) == (1, """{"error": "the line `# group motion.gl` has a space in front of it; write it at the start of the line"}\n""")
                end
                @test first(send("set", "main"; input = "\n" * text)) == 0 && contains(last(send("show", "main")), text)
            end
        end
    end

    @testset "a new method in an older program brings its deleted struct back with the names of the fields, as in the server in Julia" begin
        side = "struct Side\n    s::Int\nend\n"
        point = "struct Point\n    x::Int\n    y::Side\nend\n"
        # Each branch starts from the program 2. It deletes some things, and then a request that read the program 2 adds a method.
        requests = [["set", "main", "--from", "1"] => "$side$point\nconst quiet = restrictions(reads_only)\nkeeps(f, quiet)\nfunction f(x::Int)\n    return x\nend\n",
                    ["branch", "good", "main"] => "", ["delete", "good", "--from", "2", "Point"] => "",
                    ["set", "good", "--from", "2"] => "function Point(x::Bool)\n    return Point(1, Side(2))\nend\n",
                    ["show", "good", "Point"] => "", ["show", "good", "--numbers"] => "",
                    # Only the struct that comes back uses `Side`, and only the line of the function uses `quiet`. So nothing else brings these two names.
                    ["branch", "bad", "main"] => "", ["set", "bad", "--from", "2", "--whole"] => "# group main.gl\n\nconst A = 1\n",
                    ["set", "bad", "--from", "2"] => "function Point(x::Bool)\n    return new(1, nothing)\nend\nfunction f(x::Bool)\n    return 2\nend\n",
                    ["show", "bad", "--numbers"] => ""]
        julia_answers = with_server(server -> [chomp(ask_server(server, arguments...; input).text) for (arguments, input) in requests])
        mktempdir() do folder
            with_new_server(folder) do send
                answers = [chomp(remove_versions(last(send(arguments...; input)))) for (arguments, input) in requests]
                @testset "the struct has no error" begin
                    @test contains(answers[4], "\"errors\": []") && contains(answers[5], "struct Point\\n    x::Int\\n    y::Side\\nend")
                    @test answers[1:6] == julia_answers[1:6]
                end
                @testset "the struct and the line of the function have an error" begin
                    @test contains(answers[9], "{\"slot\": \"Point\", \"line\": 3, \"message\": \"Side₁ was deleted\"}") && contains(answers[9], "quiet₄ was deleted")
                    @test answers[7:10] == julia_answers[7:10]
                end
            end
        end
    end

    @testset "a merge gives an abstract type a method, and an agent decides about a method of a constant, as in the server in Julia" begin
        program = "struct Shape\n    size::Int\nend\n\nfunction get_shape(shape::Shape)\n    return shape\nend\n\nfunction limit(size::Int)\n    return size\nend\n\nfunction get_limit()\n    return limit(1)\nend\n"
        requests = [["set", "main"] => program, ["branch", "agent", "main"] => "",
                    ["delete", "agent", "Shape"] => "", ["set", "agent"] => "abstract type Shape₁ end\n", ["set", "main"] => "function Shape(good::Bool)\n    return 1\nend\n",
                    ["merge", "agent", "main"] => "", ["show", "main", "Shape"] => "", ["show", "main", "Shape(Bool)"] => "",
                    ["set", "main"] => "function test_shape()\n    return Shape(true) == 1\nend\n", ["uses", "main", "Shape(Bool)"] => "", ["uses", "main", "Shape"] => "",
                    ["delete", "agent", "limit"] => "", ["set", "agent"] => "const limit₄ = 3\n", ["set", "main"] => "function limit(good::Bool)\n    return 1\nend\n",
                    ["merge", "agent", "main"] => "", ["merge", "agent", "main", "limit(Bool)"] => "", ["show", "main", "--numbers"] => ""]
        julia_answers = with_server(server -> [chomp(ask_server(server, arguments...; input).text) for (arguments, input) in requests])
        with_new_stores(2) do folder, (one, other)
            answers = [chomp(remove_versions(last(one(arguments...; input)))) for (arguments, input) in requests]
            # The place of a new thing in its group comes by chance, so the whole programs can have another order.
            @test answers[1:end-1] == julia_answers[1:end-1]
            @test contains(answers[6], "\"errors\": []") && contains(answers[7], "abstract type Shape end") && contains(answers[8], "function Shape(good::Bool)")
            @test contains(answers[9], "\"passed\"") && contains(answers[10], "test_shape()")
            @test contains(answers[15], """"conflicts": [{"slot": "limit(Bool)", "part": "content", "from": null, "into": "function limit(good::Bool)""")
            @test contains(answers[16], "limit is no function") && contains(answers[17], "const limit₄ = 3") && !contains(answers[17], "function limit₄")
            # Another store gets the same program from the files.
            ask_text(one, "save", "main", folder), commit_folder(folder)
            @test contains(ask_text(other, "load", folder, "main"), "\"commits\": 1") && has_same_main(one, other)
            @test contains(ask_text(other, "delete", "main", "Shape(Bool)"), "\"change\": \"removed\"") && contains(ask_text(other, "show", "main", "Shape"), "abstract type Shape end")
        end
    end

    # Without the method for a `Symbol`, `make_box` changes the value in its own code, so the first method of the program changes that code.
    @testset "a method of a struct runs again only the tests whose selection it changes" begin
        program = """
            struct Box
                size::Int
            end
            function Box(name::Symbol)
                return Box(0)
            end
            function make_box(value)
                return Box(value)
            end
            function test_number()
                return make_box(2).size == 2
            end
            function test_text()
                return make_box("2").size == 2
            end
            """
        method = "function Box(text::String)\n    return Box(ncodeunits(text) + 1)\nend\n"
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = program)
                @test code == 0 && contains(answer, "\"test\": \"test_text()\", \"outcome\": \"stopped\"")
                code, answer = send("set", "main"; input = method)
                @test code == 0 && contains(answer, "\"passed\": 2, ") && endswith(answer, "\"ran_count\": 1}}\n")
            end
            with_new_server(folder) do send
                @test send("test", "main") == (0, """{"passed": 2, "problems": [], "blocked": [], "compiled": [], "ran": []}\n""")
            end
        end
    end

    # No text of the program names the types that these tests make. Each method takes one of them.
    @testset "a test that makes a type keeps its result, and only a method that takes the type runs it again" begin
        made = ["number" => ("wrap(find_number())", "Box{Float64}"),
                "list" => ("[wrap(find_number())]", "Vector{Box{Float64}}"),
                "pair" => ("wrap((find_number(), 1))", "Box{Tuple{Float64,Int}}"),
                "named" => ("wrap((size = find_number(), name = 1))", "Box{@NamedTuple{size::Float64,name::Int}}"),
                "nested" => ("wrap(wrap(find_text()))", "Box{Box{String}}"),
                "union" => ("make_places(find_text())", "Vector{Union{Nothing,Box{String}}}"),
                "type" => ("wrap(typeof(wrap(find_text())))", "Box{DataType}"),
                "symbol" => ("find_symbol()", "Val{Symbol(\"no-name\")}")]
        program = """
            struct Box{T}
                value::T
            end
            function wrap(value::T) where {T}
                return Box{T}(value)
            end
            function make_places(value::T) where {T}
                return Union{Nothing,Box{T}}[nothing]
            end
            function find_number()::Any
                return 2.5
            end
            function find_text()::Any
                return "a"
            end
            function find_symbol()::Any
                return Val(Symbol(string("no", "-name")))
            end
            function describe(value)
                return 1
            end
            """
        tests = join("function test_$name()\n    value::Any = $value\n    return describe(value) == 1\nend\n" for (name, (value, _)) in made)
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = program * tests)
                @test code == 0 && contains(answer, "\"passed\": $(length(made)), ") && contains(answer, "\"problems\": []")
                @test send("test", "main") == (0, """{"passed": $(length(made)), "problems": [], "blocked": [], "compiled": [], "ran": []}\n""")
            end
            with_new_server(folder) do send
                @test send("test", "main") == (0, """{"passed": $(length(made)), "problems": [], "blocked": [], "compiled": [], "ran": []}\n""")
                for (name, (_, type)) in made
                    send("branch", name, "main")
                    code, answer = send("set", name; input = "function describe(value::$type)\n    return 2\nend\n")
                    @test code == 0 && contains(answer, "\"test\": \"test_$name()\", \"outcome\": \"failed\"") && endswith(answer, "\"ran_count\": 1}}\n")
                end
                # Each test makes a `Box`, but that of the symbol.
                code, answer = send("set", "main"; input = "struct Box{T}\n    value::T\n    is_new::Bool\nend\nfunction wrap(value::T) where {T}\n    return Box{T}(value, true)\nend\n")
                @test code == 0 && contains(answer, "\"passed\": $(length(made)), ") && endswith(answer, "\"ran_count\": $(length(made) - 1)}}\n")
            end
        end
    end

    # The text of the call leaves `T` open, and only the run knows that it is `Float64` or `Int`.
    @testset "a method of a type in braces runs again only the tests whose call it takes" begin
        program = """
            struct Wrap{T}
                size::Int
                item::Vector{T}
            end
            function Wrap{T}(value) where {T}
                return Wrap{T}(1, T[])
            end
            function wrap_as(item::Vector{T}, value) where {T}
                return Wrap{T}(value)
            end
            function make_numbers()::Any
                return [2.5]
            end
            function make_counts()::Any
                return [2]
            end
            function get_size(value)
                return value.size
            end
            function test_same()
                return get_size(wrap_as(make_numbers(), make_numbers())) == 1
            end
            function test_other()
                return get_size(wrap_as(make_counts(), make_numbers())) == 1
            end
            """
        with_new_server(mktempdir()) do send
            code, answer = send("set", "main"; input = program)
            @test code == 0 && contains(answer, "\"passed\": 2, ")
            code, answer = send("set", "main"; input = "function Wrap{T}(value::Vector{T}) where {T}\n    return Wrap{T}(2, value)\nend\n")
            @test code == 0 && contains(answer, "\"test\": \"test_same()\", \"outcome\": \"failed\"") && endswith(answer, "\"ran_count\": 1}}\n")
            code, answer = send("test", "main", "--again")
            @test contains(answer, "\"passed\": 1, \"changed\": [], ")
        end
    end

    @testset "a new version of a library of C runs the tests that call it again" begin
        mktempdir() do folder
            library = joinpath(folder, "libvalues.so")
            function build_library(value)
                source = joinpath(folder, "values.c")
                write(source, "int giulia_value(void) { return $value; }\n")
                run(`cc -shared -fPIC -o $library.new $source`)
                mv("$library.new", library; force = true)
            end
            build_library(1)
            program = """
                const VALUES = "$library"
                const VALUES_giulia_value_is_pure = true
                function test_value()
                    return ccall((:giulia_value, VALUES), Int32, ()) == Int32(1)
                end
                """
            store = joinpath(folder, "store")
            mkpath(store)
            with_new_server(store) do send
                code, answer = send("set", "main"; input = program)
                @test code == 0 && contains(answer, "\"tests\": {\"passed\": 1, ")
                @test send("test", "main") == (0, """{"passed": 1, "problems": [], "blocked": [], "compiled": [], "ran": []}\n""")
                build_library(2)
                code, answer = send("test", "main")
                @test code == 1 && startswith(answer, """{"passed": 0, "problems": [{"test": "test_value()", "outcome": "failed", """)
                @test endswith(answer, "\"ran\": [\"test_value()\"]}\n")
                # The new version is in a check of its own, so the next request finds the kept result.
                @test endswith(last(send("test", "main")), "\"compiled\": [], \"ran\": []}\n")
            end
        end
    end

    @testset "the result of a test that uses the memory of C can be old" begin
        mktempdir() do folder
            with_new_server(folder) do send
                code, answer = send("set", "main"; input = C_MEMORY_PROGRAM)
                @test code == 0 && contains(answer, "\"tests\": {\"passed\": 5, ")
                @test send("test", "main") == (0, C_MEMORY_ANSWER)
            end
        end
    end

    # The function is not pure, so no check stores the question about its library. Only the code of its C function asks for the version.
    @testset "the store keeps the version of a library until the size or the time of its file changes" begin
        mktempdir() do folder
            library, reference = joinpath(folder, "libkept.so"), joinpath(folder, "time-of-the-library")
            function build_kept_library(value)
                source = joinpath(folder, "kept.c")
                write(source, "int giulia_kept(void) { return $value; }\n")
                run(`cc -shared -fPIC -o $library.new $source`)
                mv("$library.new", library; force = true)
            end
            build_kept_library(1)
            touch(reference)
            run(`touch -r $library $reference`)
            program = """
                const KEPT = "$library"
                function give_kept()::Int
                    return Int(ccall((:giulia_kept, KEPT), Int32, ()))
                end
                """
            store = joinpath(folder, "store")
            mkpath(store)
            with_new_server(store) do send
                build() = parse(Int, match(r"\"compiled\": (\d+)", last(send("build", "main", "give_kept()", joinpath(folder, "give-kept"))))[1])
                @test first(send("set", "main"; input = program)) == 0
                @test build() == 2
                @test read_library_rows(store) == [(library, filesize(library))]
                # Other bytes with the same size and the same time: the version comes from the table, so the code of the C function stays.
                library_size = filesize(library)
                build_kept_library(2)
                run(`touch -r $reference $library`)
                @test filesize(library) == library_size
                @test build() == 0
                # Another time: the version is the hash of the new bytes, so the code of the C function is new.
                run(`touch $library`)
                @test build() == 1
                @test read_library_rows(store) == [(library, library_size)]
            end
        end
    end

    @testset "an answer of a query has a limit" begin
        mktempdir() do folder
            with_new_server(folder) do send
                ask(arguments...; input = "") = remove_versions(last(send(arguments...; input)))
                ask("set", "main"; input = "const LIMIT = 1\nstruct Box\nend\nfunction wrap(box::Box)\n return 1\nend\nfunction wrap(count::Int)\n return count\nend\n" *
                                           join("# The comment of ÿ.\nfunction work_$index()\n return wrap(LIMIT)\nend\n" for index in 1:500) *
                                           join("function measure_$index()\n return wrap(Box()) + guess().$(isodd(index) ? "size" : "width")\nend\n" for index in 1:100))
                ask("branch", "agent-a", "main")
                ask("set", "agent-a"; input = join("function work_$index()\n return LIMIT + 1\nend\n" for index in 1:500))
                count_entries(answer) = count(r"\{\"slot\"", answer)
                for (query, total) in ((("uses", "main", "LIMIT"), 500), (("uses", "main", "wrap(Int)"), 500), (("list", "main", "ÿ"), 500),
                                       (("list", "main", "--in", "main.gl"), 604))
                    answer = ask(query...)
                    left_out = parse(Int, match(r", \"left_out\": (\d+)\}\n$", answer)[1])
                    @test 0.95Giulia.ANSWER_LIMIT < length(answer) < Giulia.ANSWER_LIMIT + 100
                    @test count_entries(answer) + left_out == total
                    answer = ask(query..., "--all")
                    @test count_entries(answer) == total && !contains(answer, "left_out")
                end
            end
        end
    end

    @testset "an answer of an edit and of the tests has a limit" begin
        name(index) = "compute_$(repeat("long_", 30))name_$index"
        program = "function advance(count::Int)\n return count + 1\nend\n" *
                  join("function $(name(index))()\n return advance($index) + 0\nend\nfunction test_$(name(index))()\n return $(name(index))() == $(index + 1)\nend\n" for index in 1:40)
        set_result(ask, result, words...) = ask("set", "main", "--from", match(r"^# program (\d+)", ask("show", "main"))[1], words...;
                                                input = "function advance(count::Int)\n return $result\nend")
        ask_all(ask) = [ask("set", "main"; input = program), set_result(ask, "count + 2"), ask("test", "main"), ask("test", "main", "--all"), set_result(ask, "nothing"),
                        ask("test", "main"), set_result(ask, "true", "--all"), set_result(ask, "count + 1", "--all"), set_result(ask, "div(count, 0)")]
        remove_counts(answer) = replace(answer, r"\"(compiled|ran)_count\": \d+" => "", r"\"compiled\": \[[^\]]*\], \"ran\": \[[^\]]*\]" => "")
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        # Only the server in the language has `--again`.
        ask_again(ask) = [set_result(ask, "count + 2"), ask("test", "main", "--again"), ask("test", "main", "--again", "--all"), ask("test", "main", "--again", "--all", "test_$(name(7))")]
        ask_new_server(ask) = (ask_all(ask), ask_again(ask))
        answers, new_runs = mktempdir(folder -> with_new_server(send -> ask_new_server((arguments...; input = "") -> last(send(arguments...; input))), folder))
        # The first answer has the versions of its new definitions, so fewer changes fit into it.
        for index in 2:length(answers)
            @test (index, remove_counts(remove_versions(answers[index]))) == (index, remove_counts(julia_answers[index]))
        end
        first_answer, failed, tested, all_tested, broken, all_blocked, all_broken, repaired, stopped = map(answer -> first(read_json_value(answer)), answers)
        limit = Giulia.ANSWER_LIMIT
        # The changes are the 81 definitions and their group, and not all of them fit into the half of an edit. Each test passes.
        @test length(first_answer["changes"]) + first_answer["left_out"]["changes"] == 82 && length(answers[1]) < limit / 2 + 300
        @test first_answer["tests"]["passed"] == 40 && !haskey(first_answer["tests"], "left_out")
        # The problems have the number of the functions that the test used, because the names do not fit.
        @test all(problem -> problem["used_count"] == 3, [failed["tests"]["problems"]; tested["problems"]]) && 0.95limit < length(remove_versions(answers[2])) + limit / 2 < limit + 300
        @test length(failed["tests"]["problems"]) + failed["tests"]["left_out"]["problems"] == 40
        @test length(tested["problems"]) == 40 && !haskey(tested, "left_out")
        @test length(all_tested["problems"]) == 40 && length(all_tested["problems"][1]["used"]) == 3 && !haskey(all_tested, "left_out")
        # The names of the callers do not fit into the part of the changes. So the change has their number, and the errors get the rest of the half.
        @test only(broken["changes"])["caller_count"] == 40 && !haskey(broken["left_out"], "changes")
        @test length(broken["errors"]) + broken["left_out"]["errors"] == 40 && length(broken["errors"]) > 10
        @test length(all_blocked["blocked"]) + all_blocked["left_out"]["blocked"] == 40 && all_blocked["problems"] == []
        @test length(only(all_broken["changes"])["callers"]) == 40 && !haskey(all_broken, "left_out")
        @test repaired["errors"] == [] && repaired["tests"]["passed"] == 40
        # The calls that waited have names too, so a problem that is short has their number.
        @test all(problem -> problem["call_count"] == 3 && !haskey(problem, "calls"), stopped["tests"]["problems"]) && length(answers[9]) < limit + 300
        _, again, all_again, one_again = map(answer -> first(read_json_value(answer)), new_runs)
        @test again["changed"] == [] && length(again["problems"]) == 40 && again["problems"][1]["used_count"] == 3 && again["ran_count"] == 40 && length(new_runs[2]) < limit + 300
        @test length(all_again["problems"][1]["used"]) == 3 && length(all_again["ran"]) == 40 && !haskey(all_again, "left_out")
        @test one_again["ran"] == ["test_$(name(7))()"] && length(one_again["problems"]) == 1
    end

    @testset "a broken `provides` in a run names the struct of its value" begin
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = replace(EXAMPLE, "function make_state()\n" => "function make_state()\n    provides(state -> state.speed > 2)\n"))
                process = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) run main 10`); stderr = devnull))
                try
                    @test startswith(readline(process), "{\"program\": ")
                    line = readline(process)
                    @test startswith(line, "{\"step\": 0, \"fault\": \"stopped\"") && endswith(line, "with the value State(0, 2)\"}")
                finally
                    kill(process, Base.SIGKILL)
                    wait(process)
                end
            end
        end
    end

    @testset "a selection that stops in a run names the call and its methods as the program shows them" begin
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = STOPPED_SELECTION_EXAMPLE)
                process = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) run main 10`); stderr = devnull))
                try
                    @test startswith(readline(process), "{\"program\": ")
                    @test sort_selection_names(readline(process)) == """{"step": 0, "fault": "stopped", "reason": "$STOPPED_SELECTION"}"""
                finally
                    kill(process, Base.SIGKILL)
                    wait(process)
                end
            end
        end
    end

    @testset "a program that runs finds a field by its name of now" begin
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = FOUND_FIELD_RUN)
                process = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) run main 1`); stderr = devnull))
                try
                    @test edit_found_field_run(send, process) == FOUND_FIELD_RUN_LINES
                finally
                    kill(process, Base.SIGKILL)
                    wait(process)
                end
            end
        end
    end

    @testset "a program runs, takes each new program of its branch, and refuses another state" begin
        mktempdir() do folder
            errors = IOBuffer()
            run_branch(branch) = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) run $branch 10`); stderr = errors))
            # The lines until the next one that is no state.
            read_message(process) = (while is_state((line = readline(process);)) end; line)
            other = process = nothing
            with_new_server(folder) do send
                @test send("run", "main") == (1, "{\"error\": \"the program has no make_state()\"}\n")
                @test send("run", "nobody") == (1, "{\"error\": \"there is no branch nobody\"}\n")
                send("set", "main"; input = replace(EXAMPLE, "return 0" => "return false"))
                @test send("run", "main") == (1, "{\"error\": \"advance(State) can not run, because wrap(Int) has an error\"}\n")
                send("set", "main"; input = EXAMPLE)
                @test all(pause -> contains(last(send("run", "main", pause)), "the pause is a number"), ("x", "-1", "3600001"))
                send("branch", "agent-a", "main")
                other, process = run_branch("main"), run_branch("agent-a")
                set(changes...) = @test first(send("set", "agent-a"; input = replace(EXAMPLE, changes...))) == 0
                @test readline(process) == """{"program": 3, "changed": ["advance(State)", "make_state()", "wrap(Int)"]}"""
                @test [readline(process) for _ in 0:30] == ["{\"step\": $step, \"state\": {\"position\": $(2step), \"speed\": 2}}" for step in 0:30]
                @test send("delete-branch", "agent-a") == (1, "{\"error\": \"a program runs with the branch agent-a\"}\n")
                # `advance` holds a copy of `wrap`.
                set("< 100" => "< 50")
                @test read_message(process) == """{"program": 4, "changed": ["advance(State)", "wrap(Int)"]}"""
                set("    speed::Int\n" => "    speed::Int\n    paused::Bool\n", "State(0, 2)" => "State(0, 2, false)", "), state.speed)" => "), state.speed, state.paused)")
                @test read_message(process) == """{"program": 5, "refused": "State, or a struct in it, changed; the program runs with the old one"}"""
                @test is_state(readline(process))
                set("< 100" => "< 2")
                @test read_message(process) == """{"program": 6, "changed": ["advance(State)", "wrap(Int)"]}"""
                @test parse(Int, match(r"\"position\": (\d+)", readline(process))[1]) == 0
                @test startswith(readline(other), "{\"program\": 3, ") && all(is_state, [readline(other) for _ in 1:40])
                kill(process)
                wait(process)
                @test wait_until(() -> first(send("delete-branch", "agent-a")) == 0)
            end
            # The run ends with its server.
            read(other)
            wait(other)
            @test other.exitcode == 100
            @test String(take!(errors)) == "the server stopped, so the program stops too\n"
        end
    end

    @testset "a step of a program uses closures, takes an edit of one, and its state holds no function" begin
        program = """
            struct State
                position::Int
            end
            function apply(f::Function, value::Int)::Int
                return f(value)::Int
            end
            function make_state()
                return State(0)
            end
            function advance(state::State)
                next = state.position
                apply(2) do step::Int
                    next = next + step
                    return next
                end
                return State(next)
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                process = open(ignorestatus(`$(joinpath(folder, "giulia")) run main 10`))
                @test contains(readline(process), "\"called closure 1 of advance(State)(Int)\", \"closure 1 of advance(State)(Int)\"")
                @test [readline(process) for _ in 0:5] == ["{\"step\": $step, \"state\": {\"position\": $(2step)}}" for step in 0:5]
                send("set", "main"; input = replace(program, "next + step" => "next - step"))
                @test read_edit_line(process) == """{"program": 3, "changed": ["called closure 1 of advance(State)(Int)", "closure 1 of advance(State)(Int)"]}"""
                positions = [parse(Int, match(r"-?\d+}", readline(process)).match[1:end-1]) for _ in 1:3]
                @test diff(positions) == [-2, -2]
                kill(process)
                wait(process)
                send("set", "main"; input = replace(program, "position::Int" => "position::Int\n    act::Function", r"State\((0|next)\)" => s"State(\1, (x::Int) -> x)"))
                @test contains(last(send("run", "main")), "so it can not hold Function")
            end
        end
    end

    @testset "`giulia run` has the number of the threads of a search that its option gives" begin
        program = """
            struct State
                count::Int
            end
            function make_state()
                return State(0)
            end
            function advance(state::State)
                texts = String[]
                for index in 1:20000
                    push!(texts, string(index))
                end
                return State(length(texts))
            end
            """
        # Whether the process of the run has more than one thread at one time in the next seconds. A helper lives only during a search.
        has_helper(process, seconds) = timedwait(() -> isdir("/proc/$(getpid(process))/task") && length(readdir("/proc/$(getpid(process))/task")) > 1, seconds; pollint = 0.001) == :ok
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program)) == 0
                for (options, is_expected, seconds) in ((["--search-threads", "3"], true, 20), (String[], false, 1))
                    process = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) run main 0 $options`); stderr = devnull))
                    @test startswith(readline(process), """{"program": 2""")
                    reader = @async foreach(identity, eachline(process))
                    @test has_helper(process, seconds) == is_expected
                    kill(process)
                    wait(process)
                    wait(reader)
                end
            end
        end
    end

    @testset "a symbol and an address of C in the state are texts of JSON with their repr" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = ADDRESS_STATE_PROGRAM)) == 0
                process = open(ignorestatus(`$(joinpath(folder, "giulia")) run main 10`))
                @test startswith(readline(process), """{"program": 2""")
                @test [readline(process) for _ in 1:3] == ADDRESS_STATE_LINES
                send("set", "main"; input = ADDRESS_STATE_EDIT)
                @test read_edit_line(process) == """{"program": 3, "changed": []}"""
                kill(process)
                wait(process)
            end
        end
    end

    @testset "a report says why a test does not pass" begin
        mktempdir() do folder
            with_new_server(folder) do send
                explain(test) = last(send("explain", "main", test))
                send("branch", "output", "main")
                send("set", "main"; input = EXAMPLE)
                @test explain("test_advance") == "{\"test\": \"test_advance()\", \"outcome\": \"passed\"}\n"
                send("set", "main"; input = replace(EXAMPLE, "position < 100" => "position < 7"))
                @test explain("test_advance()") == string(
                    "{\"test\": \"test_advance()\", \"outcome\": \"failed\", \"passed_in\": 2, \"first_difference\": {\"call\": \"wrap(7)\", ",
                    "\"place\": \"result\", \"before\": \"7\", \"now\": \"0\", \"callers\": [",
                    "{\"call\": \"advance(State(5, 2))\", \"expression\": \"wrap(state.position + state.speed)\"}, ",
                    "{\"call\": \"test_advance()\", \"expression\": \"advance(State(5, 2))\"}]}}\n")
                @test explain("test_nothing()") == "{\"error\": \"the branch main has no test test_nothing()\"}\n"
                send("set", "main"; input = "function test_new()\n return advance(make_state()).position == 3\nend\n")
                @test explain("test_new()") == string("{\"test\": \"test_new()\", \"outcome\": \"failed\", \"passed_in\": null, \"last_calls\": [",
                                                      "{\"call\": \"make_state()\", \"result\": \"State(0, 2)\"}, {\"call\": \"advance(State(0, 2))\", \"result\": \"State(2, 2)\"}]}\n")
                send("set", "main"; input = replace(EXAMPLE, "return 0" => "return false"))
                @test explain("test_advance()") == "{\"error\": \"test_advance() can not run, because wrap(Int) has an error\"}\n"
                # What a test writes to the standard output is not in the answers of the processes that run it.
                @test contains(last(send("set", "output"; input = OUTPUT_PROGRAM)), "\"passed\": 4, \"problems\": [], \"blocked\": []")
                answer = last(send("set", "output"; input = replace(OUTPUT_PROGRAM, "return write_text(text)" => "return write_text(text) + 1", ">= Int32(0)" => "< Int32(0)")))
                @test contains(answer, "\"passed\": 2, \"can_be_old_count\": 1, \"problems\": [{\"test\": ")
                @test contains(last(send("explain", "output", "test_write()")), "\"first_difference\": {\"call\": " *
                               "\"compute_size(\\\"hello from a test\\\\n\\\")\", \"place\": \"result\", \"before\": \"18\", \"now\": \"19\"")
                @test contains(last(send("explain", "output", "test_puts()")), "{\"call\": \"test_puts()\", \"place\": \"result\", \"before\": \"true\", \"now\": \"false\"")
            end
        end
    end

    @testset "explain gives the facts of a method, each with its cause" begin
        program = """
            function get_size(values::Vector{Int})
                return length(values)
            end
            function add(values::Vector{Int}, value::Int)
                total = get_size(values)
                push!(values, value)
                return total
            end
            function add_two(others::Vector{Int}, values::Vector{Int})
                total = get_size(others)
                add(values, 1)
                return total + add(values, 2)
            end
            function clean(values::Vector{Int})
                total = get_size(values)
                GC.gc()
                return total
            end
            const LIBC = "libc.so.6"
            function report(values::Vector{Int})
                total = get_size(values)
                ccall((:getppid, LIBC), Int32, ())
                return total
            end
            function read_memory(place::Ptr{Int})
                return unsafe_load(place) + ncodeunits(unsafe_string(Ptr{UInt8}(place)))
            end
            function write_memory(place::Ptr{Int})
                unsafe_store!(place, read_memory(place))
                return 1
            end
            function set_first(values::Vector{Int})
                values[1] = 0
                return clean(values) + report(values)
            end
            function broken(values::Vector{Int})
                return missing_function(values)
            end
            function uses_broken(values::Vector{Int})
                return get_size(values) + broken(values)
            end
            function reports_broken(values::Vector{Int})
                return report(values) + broken_typed(values)
            end
            function broken_typed(values::Vector{Int})::Int
                return missing_function(values)
            end
            function uses_typed(values::Vector{Int})
                total = get_size(values)
                return total + broken_typed(values)
            end
            function walk(values::Vector{Int}, count::Int)::Int
                if count == 0
                    return 0
                end
                return step(values, count - 1)
            end
            function step(values::Vector{Int}, count::Int)::Int
                push!(values, count)
                return walk(values, count)
            end
            function walk(values::Vector{Int})
                return walk(values, 3)
            end
            struct Bundle
                left::Vector{Int}
                right::Int
            end
            function Bundle(left::Vector{Int})
                return Bundle(left, add(left, 1))
            end
            function keep(values::Vector{Int}; size::Int = 1)
                return add(values, size)
            end
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function describe(shape::Box)
                return shape.size
            end
            function describe(shape::Circle)
                return 0
            end
            function show_shape(shape::Shape)
                declares(no_outside_effect)
                return describe(shape)
            end
            function label_shape(shape::Shape)
                declares(same_result)
                return describe(shape)
            end
            function use_label(box::Box)
                return label_shape(box) + get_number(Int[])
            end
            function get_number(values::Vector{Int})
                return Int(objectid(values) & UInt64(1))
            end
            function print_shape(shape::Shape)
                declares(outside_effect)
                return describe(shape)
            end
            function use_shapes(box::Box)
                return show_shape(box) + print_shape(box)
            end
            mutable struct Counter
                total::Int
                items::Vector{Int}
            end
            function count!(counter::Counter, item::Int)
                push!(counter.items, item)
                counter.total = counter.total + item
                return counter.total
            end
            function count_two!(first::Counter, second::Counter)
                return count!(second, 2)
            end
            function count_shape!(shape::Shape, counter::Counter)
                declares(writes, counter)
                counter.total = counter.total + describe(shape)
                return counter.total
            end
            function count_box!(box::Box, counter::Counter)
                return count_shape!(box, counter)
            end
            function measure(shape::Shape, counter::Counter)
                declares(reads_only)
                return describe(shape) + counter.total
            end
            function set_shape!(shape::Shape, first::Counter, second::Counter)
                declares(writes, Counter.total, second)
                first.total = describe(shape)
                return first.total
            end
            function apply(action::Function, size::Int)
                return action(size)
            end
            function use_closure(size::Int)
                change = (values::Vector{Int}) -> push!(values, size)
                values = Int[]
                change(values)
                return apply(value -> value, size)
            end
            struct Action
                run::Function
            end
            function run_action(action::Action)
                return action.run()
            end
            function ask_inside(values::Vector{Int})
                ask = () -> begin
                    push!(values, 1)
                    while length(values) > 100
                        pop!(values)
                    end
                    return ccall((:getppid, LIBC), Int32, ())
                end
                return ask()
            end
            function count_down(count::Int)
                total = 0
                while count > 0
                    count = count - 1
                    total = total + 1
                end
                return total
            end
            function grow(values::Vector{Int})
                for value in values
                    push!(values, value)
                end
                return length(values)
            end
            function sum_items(values::Vector{Int})
                total = 0
                for value in values
                    total = total + value
                end
                return total
            end
            const LIBC_getpid_is_pure = true
            function get_process()
                return ccall((:getpid, LIBC), Int32, ())
            end
            function is_even(number::Int)::Bool
                declares(ends, measure = number)
                if number == 0
                    return true
                end
                return is_odd(number - 1)
            end
            function is_odd(number::Int)::Bool
                if number == 0
                    return false
                end
                return is_even(number - 1)
            end
            function use_even(number::Int)
                requires(is_even(number))
                return number
            end
            function test_is_even()
                return is_even(4) && use_even(2) == 2
            end
            struct NotFound <: Exception
                place::Int
            end
            function find_part(values::Vector{Int}, index::Int)
                requires(index > 0)
                if index > length(values)
                    throw(NotFound(index))
                end
                return values[index]
            end
            function use_part(values::Vector{Int})
                return find_part(values, 1)
            end
            function get_half(values::Vector{Int})
                requires(length(values) > 0)
                declares(throws_nothing)
                return div(find_part(values, 1), 2)
            end
            function use_half(values::Vector{Int})
                return get_half(values)
            end
            function show_part(shape::Shape)
                declares(throws, NotFound)
                return describe(shape)
            end
            function use_show(box::Box)
                return show_part(box)
            end
            function find_again(values::Vector{Int})
                try
                    return find_part(values, 1)
                catch
                    rethrow()
                end
            end
            """
        write_cause(steps) = string("\"cause\": [", join((string("{\"method\": \"", method, "\", ", line == 0 ? "" : "\"line\": $line, ", "\"step\": \"", step, "\"}")
                                                         for (method, line, step) in steps), ", "), "]")
        yes = "\"value\": \"yes\""
        changes(names, steps...) = string("\"value\": \"no\", \"changes\": [", join((string('"', name, '"') for name in (names isa String ? (names,) : names)), ", "), "], ",
                                          write_cause(steps))
        write_list(texts) = string("[", join((string('"', text, '"') for text in texts), ", "), "]")
        changes_fields(names, fields, steps...) = string("\"value\": \"no\", \"changes\": ", write_list(names), ", \"fields\": ", write_list(fields), ", ", write_cause(steps))
        has_effect(steps...) = string("\"value\": \"no\", ", write_cause(steps))
        unknown(steps...) = string("\"value\": \"unknown\", ", write_cause(steps))
        declared(value, steps...) = string("\"value\": \"", value, "\", \"from\": \"the declaration\", ", write_cause(steps))
        declared_changes(names, fields, steps...) =
            string("\"value\": \"no\", \"from\": \"the declaration\", \"changes\": ", write_list(names),
                   isempty(fields) ? "" : string(", \"fields\": ", write_list(fields)), ", ", write_cause(steps))
        # The step that makes the fact "no effect outside of the program" a no makes the fact "the same result each time" a no too, and so does
        # `outside_effect`. `no_outside_effect` says nothing about the second fact, which is then unknown with the same cause.
        find_same_result(effect) =
            startswith(effect, "\"value\": \"yes\", \"from\"") ? replace(effect, "\"value\": \"yes\", \"from\": \"the declaration\"" => "\"value\": \"unknown\"") :
            replace(effect, "has an effect outside of the program" => "can give another result each time")
        write_facts(method, reads_only, no_outside_effect, ends = yes, same_result = find_same_result(no_outside_effect)) =
            string("{\"method\": \"", method, "\", \"facts\": {\"reads_only\": {", reads_only, "}, \"no_outside_effect\": {", no_outside_effect, "}, \"ends\": {", ends,
                   "}, \"same_result\": {", same_result, "}}}")
        write_answer(methods...) = (0, string("{\"methods\": [", join(methods, ", "), "]}\n"))
        mktempdir() do folder
            with_new_server(folder) do send
                # The exceptions that can leave a method, the exact types, the made values, the kept objects, the fresh result and the depth of the calls have checks of their own below, so the text of
                # the other facts comes without them.
                find_fact(name) = Regex(", \"$name\": (\\{(?:[^{}]|(?1))*\\})")
                throws_fact = find_fact("throws_nothing")
                function explain(method)
                    code, answer = send("explain", "main", method, "--facts")
                    return code, replace(answer, (find_fact(name) => "" for name in ("throws_nothing", "exact_types", "makes_nothing", "keeps_nothing", "fresh_result", "call_depth", "made_bytes"))...)
                end
                explain_fact(name, method) = only(match(find_fact(name), last(send("explain", "main", method, "--facts"))))
                explain_throws(method) = [found[1] for found in eachmatch(throws_fact, last(send("explain", "main", method, "--facts")))]
                set_answer = last(send("set", "main"; input = program))
                push_step = ("add(Vector{Int}, Int)", 3, "`push!` changes a value")
                call_of_add(method, line) = (method, line, "calls add(Vector{Int}, Int)")
                @test explain("get_size") == write_answer(write_facts("get_size(Vector{Int})", yes, yes))
                # The depth of the calls has the way of the calls that goes deepest. An unknown one has the way to the reason.
                @test explain_fact("call_depth", "get_size") == "{\"value\": 1}"
                @test explain_fact("call_depth", "use_part") == "{\"value\": 2, $(write_cause([("use_part(Vector{Int})", 2, "calls find_part(Vector{Int}, Int)")]))}"
                @test explain_fact("call_depth", "use_show") ==
                      "{$(unknown(("use_show(Box)", 2, "calls show_part(Shape)"), ("show_part(Shape)", 3, "calls select describe(Shape)"),
                                  ("select describe(Shape)", 0, "selects its method when the program runs")))}"
                # A method that makes a value has the first step that makes one, and a method that keeps an object has who keeps what.
                step(method, line, text) = "{\"method\": \"$method\", \"line\": $line, \"step\": \"$text\"}"
                give_no(cause...; keeps = "") = "{\"value\": \"no\"$keeps, \"cause\": [$(join(cause, ", "))]}"
                @test explain_fact("makes_nothing", "get_size") == explain_fact("keeps_nothing", "get_size") == explain_fact("keeps_nothing", "add") == "{\"value\": \"yes\"}"
                @test explain_fact("makes_nothing", "add") == give_no(step("add(Vector{Int}, Int)", 3, "makes a value of the type `Vector{Int}`"))
                keep_program = "function add_group!(groups::Vector{Vector{Int}}, group::Vector{Int})\n    push!(groups, group)\n    return nothing\nend\n" *
                               "function add_both!(groups::Vector{Vector{Int}}, group::Vector{Int})\n    add_group!(groups, group)\n    return groups\nend\n" *
                               "function box_size(size::Int)::Any\n    return size\nend\n"
                send("branch", "kept", "main")
                send("set", "kept"; input = keep_program)
                explain_kept(name, method) = only(match(find_fact(name), last(send("explain", "kept", method, "--facts"))))
                add_group, add_both = "add_group!(Vector{Vector{Int}}, Vector{Int})", "add_both!(Vector{Vector{Int}}, Vector{Int})"
                store_step = step(add_group, 2, "`push!` puts a value into an argument")
                @test explain_kept("keeps_nothing", "add_group!") == give_no(store_step; keeps = ", \"keeps\": [\"groups keeps group\"]")
                @test explain_kept("keeps_nothing", "add_both!") == give_no(step(add_both, 2, "calls $add_group"), store_step;
                                                                            keeps = ", \"keeps\": [\"the result keeps groups\", \"groups keeps group\"]")
                @test explain_kept("makes_nothing", "box_size") ==
                      give_no(step("box_size(Int)", 2, "puts a value of the type `Int` into a box, because its place has an open type"))
                # The most bytes that a call makes have no cause. Unknown ones have the way to the reason.
                @test explain_fact("made_bytes", "get_size") == "{\"value\": 0}"
                @test explain_kept("made_bytes", "box_size") == "{\"value\": 16}"
                @test explain_fact("made_bytes", "add") ==
                      "{$(unknown(("add(Vector{Int}, Int)", 3, "makes a value of the type `Vector{Int}`, and the compiler does not know how many bytes")))}"
                # A result that is not fresh has the step that gives a value from before the call, or the step after which another value can hold it.
                fresh_program = """
                    function make_group(size::Int)::Vector{Int}
                        return [size]
                    end
                    function add_new!(groups::Vector{Vector{Int}}, size::Int)::Vector{Int}
                        group = make_group(size)
                        push!(groups, group)
                        return group
                    end
                    function put_group!(groups::Vector{Vector{Int}}, group::Vector{Int})
                        push!(groups, group)
                        return nothing
                    end
                    function put_new!(groups::Vector{Vector{Int}}, size::Int)::Vector{Int}
                        group = make_group(size)
                        put_group!(groups, group)
                        return group
                    end
                    function get_name(size::Int)::String
                        return "name"
                    end
                    function call_name(size::Int)::String
                        return get_name(size)
                    end
                    function give_twice(size::Int)::Tuple{Vector{Int},Vector{Int}}
                        group = [size]
                        return (group, group)
                    end
                    function make_chain(size::Int)::Vector{Any}
                        values = Any[]
                        for index in 1:size
                            next = Any[]
                            push!(next, values)
                            values = next
                        end
                        return values
                    end
                    """
                send("branch", "fresh", "main")
                send("set", "fresh"; input = fresh_program)
                explain_fresh(method) = only(match(find_fact("fresh_result"), last(send("explain", "fresh", method, "--facts"))))
                @test explain_fresh("make_group") == "{\"value\": \"yes\"}"
                add_new, put_new = ("$name(Vector{Vector{Int}}, Int)" for name in ("add_new!", "put_new!"))
                put_group = "put_group!(Vector{Vector{Int}}, Vector{Int})"
                name_step = step("get_name(Int)", 2, "the result can be a value that existed before the call")
                @test explain_fresh("add_new!") == give_no(step(add_new, 3, "another value can hold the result after the call"))
                @test explain_fresh("put_new!") == give_no(step(put_new, 3, "calls $put_group, and another value can hold the result after it"))
                @test explain_fresh("get_name") == give_no(name_step)
                @test explain_fresh("call_name") == give_no(step("call_name(Int)", 2, "calls get_name(Int)"), name_step)
                give_unknown(cause) = replace(give_no(cause), "\"no\"" => "\"unknown\"")
                @test explain_fresh("give_twice") == give_unknown(step("give_twice(Int)", 3, "the result can hold one object at two places"))
                @test explain_fresh("make_chain") ==
                      give_unknown(step("make_chain(Int)", 8, "the compiler can not tell the result from another value that the method made"))
                @test explain("add") == write_answer(write_facts("add(Vector{Int}, Int)", changes("values", push_step), yes))
                # A cause goes through the calls, down to the method whose own step it is. Only the second argument of `add_two` changes.
                add_two = "add_two(Vector{Int}, Vector{Int})"
                @test explain(add_two) == write_answer(write_facts(add_two, changes("values", call_of_add(add_two, 3), push_step), yes))
                # `GC.gc` changes the memory of the run, which is no effect outside of the program. Only a C function is one.
                gc_step = ("clean(Vector{Int})", 3, "`GC.gc` changes the memory of the run")
                @test explain("clean") == write_answer(write_facts("clean(Vector{Int})", changes("the memory of the run", gc_step), yes))
                c_step = ("report(Vector{Int})", 3, "`ccall((:getppid, LIBC))` has an effect outside of the program")
                # A C function without the pure declaration can wait for the outside, so the method is not known to end.
                wait_step = ("report(Vector{Int})", 3, "`ccall((:getppid, LIBC))` can wait for the outside")
                @test explain("report") == write_answer(write_facts("report(Vector{Int})", yes, has_effect(c_step), unknown(wait_step)))
                # A read of the memory of C changes nothing, but it can give another value each time. A write is an effect outside of the program too.
                read_step = ("read_memory(Ptr{Int})", 2, "`unsafe_load` can give another result each time")
                store_step = ("write_memory(Ptr{Int})", 2, "`unsafe_store!` changes the memory of C")
                @test explain("read_memory") == write_answer(write_facts("read_memory(Ptr{Int})", yes, yes, yes, has_effect(read_step)))
                # The read comes before the write in the line, so it is the cause that the result can be another one.
                @test explain("write_memory") ==
                      write_answer(write_facts("write_memory(Ptr{Int})", changes("the memory of the run", store_step), has_effect(store_step), yes,
                                               has_effect(("write_memory(Ptr{Int})", 2, "calls read_memory(Ptr{Int})"), read_step)))
                # Each fact has its own cause.
                @test explain("set_first") ==
                      write_answer(write_facts("set_first(Vector{Int})", changes(("values", "the memory of the run"), ("set_first(Vector{Int})", 2, "an assignment changes a value")),
                                               has_effect(("set_first(Vector{Int})", 3, "calls report(Vector{Int})"), c_step),
                                               unknown(("set_first(Vector{Int})", 3, "calls report(Vector{Int})"), wait_step)))
                # Nothing is known about a method with an error, about a method that the compiler can not check, and about a method that calls one of them.
                has_error = unknown(("broken(Vector{Int})", 0, "has an error"))
                @test explain("broken") == write_answer(write_facts("broken(Vector{Int})", has_error, has_error, has_error))
                no_check = unknown(("uses_broken(Vector{Int})", 0, "the compiler can not check it, because broken(Vector{Int}) has an error"))
                @test explain("uses_broken") == write_answer(write_facts("uses_broken(Vector{Int})", no_check, no_check, no_check))
                through_call = unknown(("uses_typed(Vector{Int})", 3, "calls broken_typed(Vector{Int})"), ("broken_typed(Vector{Int})", 0, "has an error"))
                @test explain("uses_typed") == write_answer(write_facts("uses_typed(Vector{Int})", through_call, through_call, through_call))
                # A step that shows an effect is stronger than a call about which nothing is known.
                @test explain("reports_broken") ==
                      write_answer(write_facts("reports_broken(Vector{Int})", unknown(("reports_broken(Vector{Int})", 2, "calls broken_typed(Vector{Int})"), ("broken_typed(Vector{Int})", 0, "has an error")),
                                               has_effect(("reports_broken(Vector{Int})", 2, "calls report(Vector{Int})"), c_step),
                                               unknown(("reports_broken(Vector{Int})", 2, "calls report(Vector{Int})"), wait_step)))
                # The two methods of a cycle of calls: the cause of each one ends at the step of `step`. A name gives each of its methods. A
                # method of a cycle is not known to end, and the cause is its call of a method of the cycle.
                step_cause = ("step(Vector{Int}, Int)", 2, "`push!` changes a value")
                walk_cause = ("walk(Vector{Int}, Int)", 5, "calls step(Vector{Int}, Int)")
                walk_end = ("walk(Vector{Int}, Int)", 5, "calls step(Vector{Int}, Int), which is in the same cycle of calls")
                step_end = ("step(Vector{Int}, Int)", 3, "calls walk(Vector{Int}, Int), which is in the same cycle of calls")
                walk_facts = write_facts("walk(Vector{Int}, Int)", changes("values", walk_cause, step_cause), yes, unknown(walk_end))
                @test explain("step") == write_answer(write_facts("step(Vector{Int}, Int)", changes("values", step_cause), yes, unknown(step_end)))
                @test explain("walk(Vector{Int}, Int)") == write_answer(walk_facts)
                @test explain("walk") == write_answer(walk_facts, write_facts("walk(Vector{Int})", changes("values", ("walk(Vector{Int})", 2, "calls walk(Vector{Int}, Int)"),
                                                                                                           walk_cause, step_cause), yes,
                                                                    unknown(("walk(Vector{Int})", 2, "calls walk(Vector{Int}, Int)"), walk_end)))
                # A struct gives the methods that make it. The code for a call without keywords has no line, and the body of the method has its lines.
                @test explain("Bundle") == write_answer(write_facts("Bundle(Vector{Int})", changes("left", call_of_add("Bundle(Vector{Int})", 2), push_step), yes))
                @test explain("keep") == write_answer(write_facts("keep(Vector{Int})", changes("values", ("keep(Vector{Int})", 0, "calls keep(Vector{Int}; size::Int)"),
                                                                                               call_of_add("keep(Vector{Int}; size::Int)", 2), push_step), yes))
                # An assignment to a field names the field, and a write of the array of a field changes the parts of the argument. A caller has
                # the fields of the method that it calls.
                count_step = ("count!(Counter, Int)", 2, "`push!` changes a value")
                @test explain("count!") == write_answer(write_facts("count!(Counter, Int)", changes_fields(("counter", "the parts of counter"), ("Counter.total",), count_step), yes))
                @test explain("count_two!") ==
                      write_answer(write_facts("count_two!(Counter, Counter)", changes_fields(("second", "the parts of second"), ("Counter.total",),
                                                                                              ("count_two!(Counter, Counter)", 2, "calls count!(Counter, Int)"), count_step), yes))
                # A call with a value of an open type selects its method when the program runs, so the compiler can not say. The declaration of
                # the method gives the value then, and the cause says why the compiler can not find it.
                selects(method) = ((method, 3, "calls select describe(Shape)"), ("select describe(Shape)", 0, "selects its method when the program runs"))
                @test explain("show_shape") ==
                      write_answer(write_facts("show_shape(Shape)", unknown(selects("show_shape(Shape)")...), declared("yes", selects("show_shape(Shape)")...),
                                               unknown(selects("show_shape(Shape)")...)))
                @test explain("print_shape") ==
                      write_answer(write_facts("print_shape(Shape)", unknown(selects("print_shape(Shape)")...), declared("no", selects("print_shape(Shape)")...),
                                               unknown(selects("print_shape(Shape)")...)))
                # Only the run knows the method behind the call of a value, so this call is the last step of the cause.
                calls_value = ("apply(Function, Int)", 2, "calls a value, whose code the run finds")
                through_apply = ("use_closure(Int)", 5, "calls apply(Function, Int)")
                @test explain("apply") == write_answer(write_facts("apply(Function, Int)", unknown(calls_value), unknown(calls_value), unknown(calls_value)))
                @test explain("use_closure") ==
                      write_answer(write_facts("use_closure(Int)", unknown(through_apply, calls_value), unknown(through_apply, calls_value),
                                               unknown(through_apply, calls_value)))
                calls_field = unknown(("run_action(Action)", 2, "calls a value, whose code the run finds"))
                @test explain("run_action") == write_answer(write_facts("run_action(Action)", calls_field, calls_field, calls_field))
                # Each fact of a method that calls its closure is that of the code of the closure, and the cause goes to the line in the text of the method.
                inside = "closure 1 of ask_inside(Vector{Int})()"
                call_inside = ("ask_inside(Vector{Int})", 9, "calls $inside")
                @test explain("ask_inside") ==
                      write_answer(write_facts("ask_inside(Vector{Int})", changes("values", call_inside, (inside, 3, "`push!` changes a value")),
                                               has_effect(call_inside, (inside, 7, "`ccall((:getppid, LIBC))` has an effect outside of the program")),
                                               unknown(call_inside, (inside, 4, "a `while` has no known last pass"))))
                # A declared yes is a yes for a caller. The cause of a no ends at the method that declares it.
                through_show = unknown(("use_shapes(Box)", 2, "calls show_shape(Shape)"), selects("show_shape(Shape)")...)
                @test explain("use_shapes") ==
                      write_answer(write_facts("use_shapes(Box)", through_show,
                                               has_effect(("use_shapes(Box)", 2, "calls print_shape(Shape)"), ("print_shape(Shape)", 0, "declares `outside_effect`")),
                                               through_show))
                # `same_result` gives two facts their value. The number of an array is another result, and no effect outside of the program.
                selects_label = selects("label_shape(Shape)")
                @test explain("label_shape") ==
                      write_answer(write_facts("label_shape(Shape)", unknown(selects_label...), declared("yes", selects_label...), unknown(selects_label...),
                                               declared("yes", selects_label...)))
                number_step(does) = ("get_number(Vector{Int})", 2, "`objectid`$does")
                asks_number, gives_number = number_step(" changes the memory of the run"), number_step(" of a value that can change can give another result each time")
                @test explain("get_number") == write_answer(write_facts("get_number(Vector{Int})", changes("the memory of the run", asks_number), yes, yes,
                                                                        string("\"value\": \"no\", ", write_cause([gives_number]))))
                # A yes that comes from the declaration of a called method rests on a promise, and its way ends at this method.
                promise(steps...) = string(yes, ", \"from\": \"a promise in what the method calls\", ", write_cause(steps))
                call_of_label = ("use_label(Box)", 2, "calls label_shape(Shape)")
                @test explain("use_label") ==
                      write_answer(write_facts("use_label(Box)", unknown(("use_label(Box)", 2, "calls label_shape(Shape)"), selects_label...),
                                               promise(call_of_label, ("label_shape(Shape)", 0, "declares `same_result`")),
                                               unknown(("use_label(Box)", 2, "calls label_shape(Shape)"), selects_label...),
                                               has_effect(("use_label(Box)", 2, "calls get_number(Vector{Int})"), gives_number)))
                # A method declares what it changes: an argument, which is its object with each part, and a field, which can be in each
                # object of an argument. `reads_only` declares that it changes nothing. The cause says why the compiler can not find it.
                selects_shape = selects("count_shape!(Shape, Counter)")
                @test explain("count_shape!") ==
                      write_answer(write_facts("count_shape!(Shape, Counter)", declared_changes(("counter", "the parts of counter"), (), selects_shape...), unknown(selects_shape...),
                                               unknown(selects_shape...)))
                @test explain("measure") ==
                      write_answer(write_facts("measure(Shape, Counter)", declared("yes", selects("measure(Shape, Counter)")...), unknown(selects("measure(Shape, Counter)")...),
                                               unknown(selects("measure(Shape, Counter)")...)))
                selects_set = selects("set_shape!(Shape, Counter, Counter)")
                @test explain("set_shape!") ==
                      write_answer(write_facts("set_shape!(Shape, Counter, Counter)",
                                               declared_changes(("shape", "the parts of shape", "first", "the parts of first", "second", "the parts of second"), ("Counter.total",),
                                                                selects_set...),
                                               unknown(selects_set...), unknown(selects_set...)))
                # A caller has the declared changes, and its cause ends at the method that declares them.
                call_of_count = ("count_box!(Box, Counter)", 2, "calls count_shape!(Shape, Counter)")
                @test explain("count_box!") ==
                      write_answer(write_facts("count_box!(Box, Counter)", changes(("counter", "the parts of counter"), call_of_count, ("count_shape!(Shape, Counter)", 0, "declares `writes`")),
                                               unknown(call_of_count, selects_shape...), unknown(call_of_count, selects_shape...)))
                # A `while` has no known last pass. A `for` over an array has a last pass when its body can not change the array. A C function
                # with the pure declaration does not wait.
                @test explain("count_down") == write_answer(write_facts("count_down(Int)", yes, yes, unknown(("count_down(Int)", 3, "a `while` has no known last pass"))))
                @test explain("grow") ==
                      write_answer(write_facts("grow(Vector{Int})", changes("values", ("grow(Vector{Int})", 3, "`push!` changes a value")), yes,
                                               unknown(("grow(Vector{Int})", 2, "the body of a `for` can change the array of the loop"))))
                @test explain("sum_items") == write_answer(write_facts("sum_items(Vector{Int})", yes, yes, yes))
                @test explain("get_process") == write_answer(write_facts("get_process()", yes, yes, yes))
                # One measure cuts the cycle of calls of `is_even` and `is_odd`, so both end by it, and the cause is the call in the cycle. A
                # condition can call them, and the program runs.
                by_measure(steps...) = string("\"value\": \"yes\", \"from\": \"the declarations of the cycle of calls\", ", write_cause(steps))
                @test explain("is_even") == write_answer(write_facts("is_even(Int)", yes, yes,
                                                                     by_measure(("is_even(Int)", 6, "calls is_odd(Int), which is in the same cycle of calls"))))
                @test explain("is_odd") == write_answer(write_facts("is_odd(Int)", yes, yes,
                                                                    by_measure(("is_odd(Int)", 5, "calls is_even(Int), which is in the same cycle of calls"))))
                @test explain("use_even") == write_answer(write_facts("use_even(Int)", yes, yes,
                                                                      promise(("use_even(Int)", 2, "calls is_even(Int)"), ("is_even(Int)", 0, "declares `ends`"))))
                # A call that selects its method is a step whose cost depends on a type that only the run knows, and a value of an exact type gets a box.
                explain_types(method) = [explain_fact("exact_types", method)]
                @test explain_types("add") == ["{$yes}"]
                selects_type = ("label_shape(Shape)", 3, "the call describe(Shape) selects its method when the program runs")
                @test explain_types("label_shape") == ["{$(has_effect(selects_type))}"]
                @test explain_types("use_label") == ["{$(has_effect(("use_label(Box)", 2, "a value of the type Box gets a box in a place of an open type")))}"]
                # The fact about the exceptions has the types that can leave the method, and its cause is the first step that throws.
                throws(value, types, steps...) = ["{\"value\": \"$value\", \"types\": $(write_list(types)), $(write_cause(steps))}"]
                declares_throws(value, types, steps...) =
                    ["{\"value\": \"$value\", \"from\": \"the declaration\", $(isempty(types) ? "" : "\"types\": $(write_list(types)), ")$(write_cause(steps))}"]
                throw_step, throw_in_part = ("find_part(Vector{Int}, Int)", 4, "can throw `NotFound`"), ("get_half(Vector{Int})", 4, "calls find_part(Vector{Int}, Int)")
                @test explain_throws("add") == ["{$yes}"]
                @test explain_throws("find_part") == throws("unknown", ("BoundsError", "NotFound"), throw_step)
                # The caller also has the exception of the `requires`, which is its own fault.
                @test explain_throws("use_part") ==
                      throws("unknown", ("BoundsError", "ConditionError", "NotFound"), ("use_part(Vector{Int})", 2, "calls find_part(Vector{Int}, Int)"), throw_step)
                @test explain_throws("get_half") == declares_throws("yes", (), throw_in_part, throw_step)
                @test explain_throws("use_half") ==
                      throws("unknown", ("ConditionError",), ("use_half(Vector{Int})", 2, "calls get_half(Vector{Int}), which can throw before its body, as for a broken `requires`"))
                @test explain_throws("show_part") == declares_throws("no", ("NotFound",), selects("show_part(Shape)")...)
                @test explain_throws("use_show") ==
                      throws("unknown", ("NotFound",), ("use_show(Box)", 2, "calls show_part(Shape)"), ("show_part(Shape)", 0, "declares `throws`"))
                @test explain_throws("find_again") ==
                      throws("unknown", ("BoundsError", "ConditionError", "NotFound"), ("find_again(Vector{Int})", 5, "`rethrow()` throws an exception of its `try` again"))
                @test explain_throws("apply") == throws("unknown", ("Any",), calls_value)
                @test explain_throws("run_action") == throws("unknown", ("Any",), ("run_action(Action)", 2, "calls a value, whose code the run finds"))
                @test explain_throws("ask_inside") == throws("unknown", ("ArgumentError", "ErrorException"), call_inside, (inside, 5, "can throw `ArgumentError`"))
                @test explain_throws("broken") == throws("unknown", ("Any",), ("broken(Vector{Int})", 0, "has an error"))
                @test contains(set_answer, "\"tests\": {\"passed\": 1, \"problems\": []")
                @test explain("nothing_here") == (1, "{\"error\": \"the branch main has no method nothing_here\"}\n")
                @test explain("Bundle.left") == (1, "{\"error\": \"the branch main has no method Bundle.left\"}\n")
                @test send("explain", "main", "--facts") == send("explain", "main", "add", "--facts", "more") == (1, Giulia.write_usage("explain"))
                # An edit moves the step of `add`: the cause has the new line. Then `add` writes no more, and each method that changed its argument
                # through `add` only reads it.
                send("set", "main"; input = "function add(values::Vector{Int}, value::Int)\n total = get_size(values)\n total = total + 1\n push!(values, value)\n return total\nend\n")
                @test explain(add_two) == write_answer(write_facts(add_two, changes("values", call_of_add(add_two, 3), ("add(Vector{Int}, Int)", 4, "`push!` changes a value")), yes))
                send("set", "main"; input = "function add(values::Vector{Int}, value::Int)\n return get_size(values) + value\nend\n")
                @test explain("add") == write_answer(write_facts("add(Vector{Int}, Int)", yes, yes))
                @test explain(add_two) == write_answer(write_facts(add_two, yes, yes))
                @test explain("keep") == write_answer(write_facts("keep(Vector{Int})", yes, yes))
            end
        end
        with_server() do server
            for (option, command) in (("--facts", ("explain", "main", "add", "--facts")), ("--only", ("merge", "main", "main", "--only", "add")),
                                      ("--message", ("merge", "main", "main", "--message", "x")),
                                      (option => ("merge", "main", "main", option) for option in ("--known", "--with-used", "--replace"))...)
                @test chomp(ask_server(server, command...).text) == "{\"error\": \"only the server in the language takes $option\"}"
            end
            @test chomp(ask_server(server, "branches").text) == "{\"error\": \"only the server in the language has branches\"}"
        end
    end

    @testset "a line `precompile` has no facts" begin
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = "function draw(size::Int)\n return size\nend\nprecompile(draw, (Int,))")
                @test first(send("explain", "main", "draw", "--facts")) == 0
                @test last(send("explain", "main", "precompile(draw, Int)", "--facts")) ==
                      "{\"error\": \"precompile(draw, Int) has no facts, because it is no code: it names the types for which a method has a code of its own\"}\n"
            end
        end
    end

    @testset "explain gives the condition of a struct, with each step that can break it" begin
        program = """
            mutable struct List
                items::Vector{Int}
                count::Int
                name::String
            end
            maintains(List, list -> list.count <= length(list.items))
            function List(name::String)
                return List(Int[], 0, name)
            end
            function add!(list::List, item::Int)
                push!(list.items, item)
                list.count = list.count + 1
            end
            function clear!(items::Vector{Int})
                pop!(items)
            end
            function clear_list!(list::List)
                items = list.items
                clear!(items)
            end
            function set_count!(list::List; count::Int = 0)
                list.count = count
            end
            function add_later(list::List)
                add = (item::Int) -> push!(list.items, item)
                add(1)
            end
            function read_list(list::List)
                return length(list.items) + list.count
            end
            function rename!(list::List)
                list.name = "a"
            end
            struct Range
                low::Int
                high::Int
                function Range(low::Int)
                    return new(low, low)
                end
            end
            maintains(Range, range -> range.low <= range.high)
            function use_range()
                return Range(1).low
            end
            struct Point
                x::Int
            end
            """
        write_steps(key, steps) = join(("{\"$key\": \"$name\", \"line\": $line, \"step\": \"$step\"}" for (name, line, step) in steps), ", ")
        assign, add = "an assignment changes a value of the type List", "`push!` changes an array of List"
        steps = [("List(String)", 2, "makes a value of the type List"), ("add!(List, Int)", 2, add), ("add!(List, Int)", 3, assign),
                 ("clear_list!(List)", 3, "gives an array of List to clear!(Vector{Int})"), ("set_count!(List)", 2, assign), ("add_later(List)", 2, add)]
        mktempdir() do folder
            with_new_server(folder) do send
                explain(name) = send("explain", "main", name, "--facts")
                "The part of an answer about a method that says what the method can break, or nothing."
                find_breaks(name) = (found = match(r"\"can_break\": \[([^\[\]]*)\]\}\]\}\n$", last(explain(name))); found === nothing ? nothing : only(found))
                @test contains(last(send("set", "main"; input = program)), "\"errors\": []")
                # A struct with a condition gives it with the steps of all methods, in the order of the text, and then the methods that make the struct.
                code, answer = explain("List")
                @test code == 0 && startswith(answer, "{\"conditions\": [{\"condition\": \"maintains(List)\", \"can_break\": [$(write_steps("method", steps))]}], " *
                                                      "\"methods\": [{\"method\": \"List(String)\", \"facts\": {")
                @test startswith(last(explain("Range")), "{\"conditions\": [{\"condition\": \"maintains(Range)\", \"can_break\": [" *
                                                         "$(write_steps("method", [("Range(Int)", 2, "makes a value of the type Range")]))]}], \"methods\": [{\"method\": \"Range(Int)\", ")
                # A method gives its own steps, those of its closures and those of its body with keywords.
                for method in unique(first.(steps))
                    @test (method, find_breaks(method)) == (method, write_steps("condition", [("maintains(List)", line, step) for (name, line, step) in steps if name == method]))
                end
                @test all(name -> find_breaks(name) === nothing, ("read_list", "rename!", "clear!", "use_range", "maintains(List)"))
                # These methods call the condition, and the lines of its uses are those of the steps.
                callers = sort!(unique(first.(steps)))
                @test contains(last(send("show", "main", "maintains(List)")), "\"callers\": [$(join(("\"$name\"" for name in callers), ", "))], ")
                uses = last(send("uses", "main", "maintains(List)"))
                @test sort!([String(found[1]) for found in eachmatch(r"\"slot\": \"([^\"]*)\"", uses)]) == callers
                @test contains(uses, "\"slot\": \"add_later(List)\", ") && contains(uses, "add = (item::Int) -> push!(list.items, item)") && !contains(uses, "add(1)")
                # The exception of a broken condition can leave the method, and the way of a caller ends at the step that can break the condition.
                @test contains(last(explain("use_range")), "\"throws_nothing\": {\"value\": \"unknown\", \"types\": [\"ConditionError\"], \"cause\": [" *
                      "{\"method\": \"use_range()\", \"line\": 2, \"step\": \"calls Range(Int)\"}, " *
                      "{\"method\": \"Range(Int)\", \"line\": 2, \"step\": \"can break maintains(Range)\"}]}")
                # A struct without a condition and without a method that makes it has no answer.
                @test explain("Point") == (1, "{\"error\": \"the branch main has no method Point\"}\n")
                send("delete", "main", "maintains(List)")
                @test find_breaks("add!") === nothing && startswith(last(explain("List")), "{\"methods\": [{\"method\": \"List(String)\"")
            end
        end
    end

    @testset "a test that calls a slot with keywords or of default values is blocked by the definition of its method" begin
        program = """
            function bad()
                return nothing_here()
            end
            function f(a::Int; j::Int = 1, k::Int = 2)
                return a + j + k + bad()
            end
            function test_keyword()
                return f(1; k = 3) == 6
            end
            function h(a::Int; j::Int = nothing_here(), k::Int = 2)::Int
                return a
            end
            function test_written()
                return h(1; j = 1) == 1
            end
            function d(a::Int, b::Int = nothing_here())::Int
                return a
            end
            function test_default()
                return d(1) == 1
            end
            function f(a::Any; k::Int = 1)
                return k
            end
            function test_selected()
                items = Any[]
                push!(items, "a")
                return f(items[1]; k = 3) == 3
            end
            """
        row = """
            struct Row
                size::Missing
            end
            function Row()
                return
            end
            function use(value)
                return Row(value)
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                explain(test) = last(send("explain", "main", test))
                @test contains(last(send("set", "main"; input = program)), "\"blocked_count\": 5, ")
                @test explain("test_selected()") == "{\"error\": \"test_selected() can not run, because bad() has an error\"}\n"
                @test explain("test_keyword()") == "{\"error\": \"test_keyword() can not run, because bad() has an error\"}\n"
                @test explain("test_written()") == "{\"error\": \"test_written() can not run, because h(Int) has an error\"}\n"
                @test explain("test_default()") == "{\"error\": \"test_default() can not run, because d(Int, Int) has an error\"}\n"
                @testset "a call that can select the default constructor of a struct with an error is blocked by the struct" begin
                    # The compiler makes this constructor from the struct, so no question asks for the answer about its slot. The answer of the edit
                    # names the struct, and the next edit gets the same answer.
                    struct_error = "{\"slot\": \"Row\", \"line\": 2, \"message\": \"there is no type Missing\"}"
                    for text in (row, "function other()\n    return 1\nend\n")
                        code, answer = send("set", "main"; input = text)
                        @test code == 0 && contains(answer, struct_error) && contains(answer, "\"blocked_count\": 6, ")
                    end
                    @test endswith(last(send("show", "main", "use")), "\"errors\": [], \"blocked_by\": \"Row\"}\n")
                    # `Holder` has no error, because its field can hold a `Good`. So the type with the error blocks its constructor. `Holder` has a method, so
                    # `hold` selects between the two. Without the method, `hold` changes the value in its own code, and nothing blocks it.
                    holder = "struct Loop\n    loop::Loop\nend\nstruct Good\n    size::Int\nend\nstruct Holder\n    part::Union{Good,Loop}\nend\n" *
                             "function Holder(size::Int)\n    return Holder(Good(size))\nend\nfunction hold(part)\n    return Holder(part)\nend\n"
                    for text in (holder, "function third()\n    return 1\nend\n")
                        code, answer = send("set", "main"; input = text)
                        @test code == 0 && contains(answer, "{\"slot\": \"Loop\", \"line\": 1, \"message\": \"Loop holds itself\"}") && contains(answer, "\"blocked_count\": 7, ")
                    end
                    @test endswith(last(send("show", "main", "hold")), "\"errors\": [], \"blocked_by\": \"Loop\"}\n")
                end
            end
        end
    end

    @testset "a valid method with a default value beside a method with an error gives the error, and no fault of the server" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Ring <: Shape
                size::Int
            end
            function measure(shape::Box, scale::Int = 1)
                return no_such_function(shape, scale)
            end
            function measure(shape::Shape, scale::Int = 1)
                return shape
            end
            function label(shape::Ring)
                return measure(shape)
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                for text in (program, "function other()\n    return 1\nend\n")
                    code, answer = send("set", "main"; input = text)
                    @test code == 0 && contains(answer, "{\"slot\": \"measure(Box, Int)\", \"line\": 2, \"message\": \"there is no function or struct no_such_function\"}")
                    @test contains(answer, "\"blocked_count\": 1, ")
                end
                @test endswith(last(send("show", "main", "label")), "\"errors\": [], \"blocked_by\": \"measure(Box, Int)\"}\n")
                @test endswith(last(send("show", "main", "measure(Shape, Int)")), "\"errors\": [], \"blocked_by\": null}\n")
            end
        end
    end

    @testset "an error in the call with the default values blocks the callers, and each request has an answer" begin
        types = "abstract type Shape end\nstruct Box <: Shape\n    size::Int\nend\n"
        label = "function label(shape::Box)\n    return measure(shape)\nend\n"
        two = "function measure(shape::Box, scale::Any = 1)\n    return shape\nend\nfunction measure(shape::Shape, scale::Int)::Any\n    return shape\nend\n"
        # The order of the two methods is that of their long numbers, which each store draws.
        message = "\"line\": 1, \"message\": \"without scale: the call measure(Box, Int) fits measure("
        function check_answers(methods, blocked_count, method)
            mktempdir() do folder
                with_new_server(folder) do send
                    for text in (types * methods * label, "function other()\n    return 1\nend\n")
                        code, answer = send("set", "main"; input = text)
                        @test code == 0 && contains(answer, "\"errors\": [{\"slot\": \"$method\", $message")
                        @test contains(answer, "\"}], \"blocked_count\": $blocked_count, ")
                    end
                    @test endswith(last(send("show", "main", "label")), "\"errors\": [], \"blocked_by\": \"$method\"}\n")
                    @test contains(last(send("show", "main", method)), "\"errors\": [{$message")
                end
            end
        end
        # The call with the default value fits two methods. The error stands at the method with the default value, and this method blocks each caller.
        check_answers(two, 1, "measure(Box, Any)")
        # The method calls itself without the default value, so the way to the error comes back to it.
        check_answers(replace(two, "return shape" => "return measure(shape)"; count = 1), 2, "measure(Box, Any)")
    end

    @testset "a broken condition gives the reason of the server in Julia" begin
        program = """
            function get_share(part::Int, whole::Int)
                requires(0 <= part && part <= whole)
                provides(share -> 0 <= share && share <= 100)
                if part > 40 && part < 100
                    return 500
                end
                return div(part * 100, whole)
            end
            function get_second(values::Vector{Int}, place::Int)
                requires(place >= 1)
                requires(values[place] > 0)
                return values[place]
            end
            function test_requires()
                return get_share(500, 100) == 5
            end
            function test_provides()
                return get_share(50, 100) == 50
            end
            function test_second()
                return get_second([50], 2) == 50
            end
            struct Mark
                place::Int
                notes::Vector{String}
            end
            function make_mark(place::Int)
                provides(mark -> mark.place < 3)
                return Mark(place, ["far"])
            end
            function test_mark()
                return make_mark(5).place == 5
            end
            """
        # A result of a test holds the long number of a struct, so after a rename it names the struct with its new name.
        function ask_all(ask)
            ask("set", "main"; input = program)
            tests = ("test_requires()", "test_provides()", "test_second()", "test_mark()")
            answers = [ask("test", "main"); [ask("explain", "main", test) for test in tests]]
            ask("rename", "main", "Mark", "Spot")
            return chomp.([answers; ask("test", "main"); ask("explain", "main", "test_mark()")])
        end
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test all(contains.(julia_answers[2:5], ("the caller broke", "broke its", "in the `requires`", "with mark = Mark(5, [\\\"far\\\"])")))
        @test contains(julia_answers[1], "with mark = Mark(5, [\\\"far\\\"])")
        @test all(answer -> contains(answer, "with mark = Spot(5, [\\\"far\\\"])") && !contains(answer, "Mark("), julia_answers[6:7])
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input)))) == julia_answers
            end
        end
    end

    @testset "the store keeps the `declares` of a method, and the answers are those of the server in Julia" begin
        method = "function get_share(part::Int, whole::Int)\n    requires(0 <= part && part <= whole)\n    # the part gets small\n" *
                 "    declares(terminates, decreases = part)\n    return div(part * 100, whole)\nend"
        edited = replace(method, "decreases = part" => "decreases = whole")
        ask_all(ask) = chomp.([ask("set", "main"; input = method), ask("show", "main", "get_share"), ask("set", "main"; input = edited), ask("show", "main", "get_share"),
                               ask("set", "main"; input = edited)])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        # No fact takes a declaration, so the method has an error. An edit of the declaration is a change of the method.
        @test contains(julia_answers[1], "`terminates` is no fact that a method can declare")
        @test contains(julia_answers[2], "    # the part gets small\\n    declares(terminates, decreases = part)\\n    return part * 100 ÷ whole\\n")
        @test contains(julia_answers[3], "\"change\": \"changed\"") && contains(julia_answers[4], "    declares(terminates, decreases = whole)\\n")
        @test contains(julia_answers[5], "\"changes\": []")
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input)))) == julia_answers
            end
            # Another server reads the part from the store, so the same text is no edit.
            with_new_server(folder) do send
                @test chomp(last(send("show", "main", "get_share"))) == julia_answers[4]
                @test chomp(remove_versions(last(send("set", "main"; input = edited)))) == julia_answers[5]
            end
        end
    end

    @testset "the store keeps the `keeps` of a method and the errors of a set, and the answers are those of the server in Julia" begin
        method = "function get_share(part::Int, whole::Int)\n    requires(0 <= part)\n    # the smaller language\n    keeps(Algorithm, ends)\n    return part * whole\nend"
        edited = replace(method, "Algorithm, ends" => "Algorithm")
        ask_all(ask) = chomp.([ask("set", "main"; input = method), ask("set", "main"; input = "const Algorithm = restrictions(no_outside_effect)"),
                               ask("show", "main", "get_share"), ask("set", "main"; input = edited), ask("show", "main", "get_share"), ask("set", "main"; input = edited),
                               ask("set", "main"; input = "const Algorithm = restrictions(Missing)"), ask("show", "main", "Algorithm"),
                               ask("set", "main"; input = "const Algorithm = 1"), ask("show", "main", "Algorithm"), ask("show", "main", "get_share")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test contains(julia_answers[1], "there is no restriction and no set Algorithm")
        @test contains(julia_answers[3], "    # the smaller language\\n    keeps(Algorithm, ends)\\n    return part * whole\\n")
        @test contains(julia_answers[4], "\"change\": \"changed\"") && contains(julia_answers[5], "    keeps(Algorithm)\\n") && contains(julia_answers[6], "\"changes\": []")
        @test all(answer -> contains(answer, "there is no restriction and no set Missing"), julia_answers[7:8])
        @test contains(julia_answers[11], "Algorithm is no set of restrictions")
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input)))) == julia_answers
            end
            # Another server reads the part from the store, and the error again.
            with_new_server(folder) do send
                @test chomp(last(send("show", "main", "Algorithm"))) == julia_answers[10]
                @test chomp(last(send("show", "main", "get_share"))) == julia_answers[11]
            end
        end
    end

    @testset "the store keeps the set of a function and the errors of its line, and the answers are those of the server in Julia" begin
        method = "function area(size::Int)\n    return size * size\nend"
        broken = "function area(size::Float64)\n    GC.gc()\n    return size\nend"
        ask_all(ask) = chomp.([ask("set", "main"; input = "const Algorithm = restrictions(reads_only)\n\n# The size.\nkeeps(area, Algorithm, ends)\n\n$method"), ask("show", "main", "area"),
                               ask("set", "main"; input = broken), ask("show", "main", "area"), ask("show", "main", "area(Float64)"), ask("set", "main"; input = "keeps(area, Missing)"),
                               ask("show", "main", "area"), ask("show", "main", "area(Int)"), ask("show", "main"), ask("uses", "main", "Algorithm"),
                               ask("set", "main"; input = "keeps(area, Algorithm)"), ask("uses", "main", "Algorithm"), ask("rename", "main", "Algorithm", "Query"), ask("show", "main"),
                               ask("set", "main"; input = "function area end"), ask("set", "main"; input = "keeps(area, Query)"), ask("delete", "main", "Query"), ask("show", "main", "area")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        added, shown, new_method, two, wrong, line, missing_set, blocked, _, unused, _, used, _, renamed, without, again, deleted, last_shown = julia_answers
        @test contains(added, "{\"slot\": \"area\", \"change\": \"added\"}") && contains(shown, "\"text\": \"# The size.\\nkeeps(area, Algorithm, ends)\"")
        @test contains(shown, "\"methods\": [\"area(Int)\"], \"errors\": [], \"blocked_by\": null")
        @test contains(new_method, "\"slot\": \"area(Float64)\", \"line\": 2, \"message\": \"`area(Float64)` keeps `reads_only` of `Algorithm`, which the function `area` keeps, and")
        @test contains(two, "\"methods\": [\"area(Float64)\", \"area(Int)\"], \"errors\": []") && contains(wrong, "`GC.gc` changes the memory of the run")
        # The line has the error, and each method waits for it.
        @test contains(line, "{\"slot\": \"area\", \"line\": 1, \"message\": \"there is no restriction and no set Missing\"}") && contains(missing_set, "no set Missing")
        @test contains(blocked, "\"errors\": [], \"blocked_by\": \"area\"")
        @test !contains(unused, "keeps(") && contains(used, "keeps(area, Algorithm)") && contains(renamed, "keeps(area, Query)")
        @test contains(without, "{\"slot\": \"area\", \"change\": \"changed\"}") && contains(again, "{\"slot\": \"area\", \"change\": \"changed\"}")
        @test contains(deleted, "was deleted") && contains(last_shown, "was deleted")
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input)))) == julia_answers
            end
            # Another server reads the part from the store, and the error again.
            with_new_server(folder) do send
                @test chomp(last(send("show", "main", "area"))) == last_shown
            end
        end
    end

    @testset "a call that selects its method has the facts of the set of the function" begin
        program = "abstract type Shape end\n\nstruct Box <: Shape\n    size::Int\nend\n\nstruct Circle <: Shape\n    size::Int\nend\n\n" *
                  join(("function $name(shape::$type)\n    return shape.size\nend\n\n" for name in ("area", "width") for type in ("Box", "Circle"))) *
                  join(("function find_$name(shape::Shape)\n    return $name(shape)\nend\n\n" for name in ("area", "width")))
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = "keeps(area, no_outside_effect, ends)\n\n$program")) == 0
                area, width = (last(send("explain", "main", name, "--facts")) for name in ("find_area", "find_width"))
                @test contains(area, "\"no_outside_effect\": {\"value\": \"yes\"}, \"ends\": {\"value\": \"yes\"}, \"same_result\": {\"value\": \"unknown\"")
                @test contains(area, "\"reads_only\": {\"value\": \"unknown\", \"cause\": [{\"method\": \"find_area(Shape)\", \"line\": 2, \"step\": \"calls select area(Shape)\"}")
                @test all(name -> contains(width, "\"$name\": {\"value\": \"unknown\""), ("no_outside_effect", "ends"))
            end
        end
    end

    @testset "the store keeps a side statement of a method with keywords and of a method with an argument without a name" begin
        # The language has no side statement of a method with keywords yet, so both servers answer with the error, and the store keeps the text.
        keyword = "function get_scaled(number::Int; scale::Int = 1)\n    requires(scale > 0)\n    return number * scale\nend"
        declared = replace(keyword, "requires(scale > 0)" => "declares(no_outside_effect)")
        kept = replace(keyword, "requires(scale > 0)" => "keeps(no_outside_effect)")
        unnamed = "function get_fixed(::Int, size::Int)\n    requires(size > 0)\n    return size\nend"
        ask_all(ask) = chomp.([ask("set", "main"; input = keyword), ask("show", "main", "get_scaled"), ask("set", "main"; input = declared),
                               ask("show", "main", "get_scaled"), ask("set", "main"; input = unnamed), ask("show", "main", "get_fixed"),
                               ask("set", "main"; input = kept), ask("show", "main", "get_scaled")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test contains(julia_answers[1], "\"message\": \"a condition of a method with keywords is not in the language yet\"")
        @test contains(julia_answers[2], "    requires(scale > 0)\\n    return number * scale\\n")
        @test contains(julia_answers[3], "\"message\": \"a `declares` of a method with keywords is not in the language yet\"")
        @test contains(julia_answers[4], "    declares(no_outside_effect)\\n    return number * scale\\n")
        @test contains(julia_answers[5], "{\"slot\": \"get_fixed(Int, Int)\", \"change\": \"added\"")
        @test contains(julia_answers[6], "    requires(size > 0)\\n    return size\\n")
        @test contains(julia_answers[7], "\"message\": \"a `keeps` of a method with keywords is not in the language yet\"")
        @test contains(julia_answers[8], "    keeps(no_outside_effect)\\n    return number * scale\\n")
        mktempdir() do folder
            with_new_server(folder) do send
                @test ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input)))) == julia_answers
            end
        end
    end

    @testset "a test with an effect outside of the program does not run, unless it declares the effect" begin
        program = """
            const LIBC = "libc.so.6"
            function get_parent()
                return ccall((:getppid, LIBC), Int32, ())
            end
            function test_parent()
                return get_parent() != Int32(0)
            end
            function test_plain()
                return 1 + 1 == 2
            end
            """
        declared = "function test_parent()\n    declares(outside_effect)\n    return get_parent() != Int32(0)\nend"
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("set", "main"; input = declared), ask("test", "main")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        # The edit that gives the test its effect shows the error, and the test is blocked by its own error. The other test runs.
        @test contains(julia_answers[1], "\"errors\": [{\"slot\": \"test_parent()\", \"line\": 2, \"message\": " *
                                         "\"a test keeps `no_outside_effect` of `test` unless it declares `outside_effect`, and this call can have an effect outside of the program: in get_parent(), `ccall((:getppid, LIBC))` has an effect outside of the program\"}]")
        @test contains(julia_answers[2], "\"passed\": 1, \"problems\": [], \"blocked\": [{\"test\": \"test_parent()\", \"error_in\": \"test_parent()\"}]")
        @test contains(julia_answers[3], "\"errors\": []") && contains(julia_answers[4], "\"passed\": 2, \"can_be_old_count\": 1, \"problems\": [], \"blocked\": []")
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                @test answers[[1, 3]] == julia_answers[[1, 3]]
                @test contains(answers[2], "\"passed\": 1, \"problems\": [], \"blocked\": [{\"test\": \"test_parent()\", \"error_in\": \"test_parent()\"}]")
                @test contains(answers[4], "\"passed\": 2, \"can_be_old_count\": 1, \"problems\": [], \"blocked\": []")
            end
        end
    end

    @testset "the answer of a run that stopped names the type of the exception, with the names of now" begin
        program = """
            struct NotFound <: Exception
                key::String
            end
            function find_key(keys::Vector{String}, key::String)
                requires(key != "bad")
                for index in 1:length(keys)
                    if keys[index] == key
                        return index
                    end
                end
                throw(NotFound(key))
            end
            function test_thrown()
                return find_key(["a"], "b") == 1
            end
            function test_number()::Bool
                throw(7)
            end
            function test_domain()::Bool
                throw(DomainError(3, "the domain"))
            end
            function test_index()
                keys = ["a"]
                return keys[find_key(["b", "a"], "a")] == "a"
            end
            function test_limit()
                exponent = 30000
                return 1.5^exponent > 1.0
            end
            function test_condition()
                return find_key(["a"], "bad") == 1
            end
            mutable struct Cell
                value::String
                function Cell()
                    return new()
                end
            end
            function test_field()
                return Cell().value == "a"
            end
            """
        list_ends(answer) = Dict(found[1] => (something(found[2], ""), found[3]) for found in
                                 eachmatch(r"\"test\": \"test_(\w+)\(\)\", \"outcome\": \"stopped\", (?:\"exception\": \"([^\"]*)\", )?\"reason\": \"((?:[^\"\\]|\\.)*)\"", answer))
        list_expected(type, name, field) = Dict(
            "thrown" => (type, "$type(\\\"b\\\")"), "number" => ("Int", "7"), "domain" => ("DomainError", "DomainError(3, \\\"the domain\\\")"),
            "index" => ("BoundsError", "the index 2 is outside, the number of elements is 1"),
            "limit" => ("", "the exponent 30000 of a float is outside of -4096 to 24576, where Julia computes the power with `log` and `exp`, which the language does not have"),
            "condition" => ("ConditionError", "the caller broke `key != \\\"bad\\\"` of `$name(Vector{String}, String)`"),
            "field" => ("UndefRefError", "the program reads the field `$field` of Cell before its first write"))
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("explain", "main", "test_thrown()"),
                               ask("rename", "main", "NotFound", "Missing"), ask("rename", "main", "find_key", "search_key"),
                               ask("rename", "main", "Cell.value", "content"), ask("test", "main"), ask("explain", "main", "test_thrown()")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test list_ends(julia_answers[2]) == list_expected("NotFound", "find_key", "value")
        @test list_ends(julia_answers[7]) == list_expected("Missing", "search_key", "content")
        @test contains(julia_answers[8], "\"ended\": {\"exception\": \"Missing\", \"reason\": \"Missing(\\\"b\\\")\"")
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                @test answers[2:3] == julia_answers[2:3] && answers[7:8] == julia_answers[7:8]
            end
        end
    end

    @testset "a run at level 2 ends when a test or a method that declares `no_outside_effect` reaches a C function" begin
        # A call with a value of an open type selects its method when the program runs. So the compiler can not say whether the callers have an
        # effect outside of the program: the declaration of `sum_sources` counts, and no test has an error.
        program = """
            const LIBC = "libc.so.6"
            abstract type Source end
            struct Fixed <: Source
                number::Int
            end
            struct Parent <: Source
                scale::Int
            end
            function read_source(source::Fixed)
                return source.number
            end
            function read_source(source::Parent)
                return source.scale
            end
            function sum_sources(sources::Vector{Source})
                declares(no_outside_effect)
                sum = 0
                for source in sources
                    sum = sum + read_source(source)
                end
                return sum
            end
            function read_same(source::Source)
                declares(same_result)
                return read_source(source)
            end
            function make_sources()
                sources = Source[]
                push!(sources, Fixed(3))
                push!(sources, Parent(4))
                return sources
            end
            function test_sum()
                return sum_sources(make_sources()) == 7
            end
            function test_sources()
                sources = make_sources()
                return read_source(sources[1]) + read_source(sources[2]) == 7
            end
            """
        with_effect = "function read_source(source::Parent)\n    return Int(ccall((:getppid, LIBC), Int32, ())) * 0 + source.scale\nend"
        declared = "function test_sources()\n    declares(outside_effect)\n    sources = make_sources()\n" *
                   "    return read_source(sources[1]) + read_source(sources[2]) == 7\nend"
        of_test = "the test `test_sources()` has no effect outside of the program unless it declares `outside_effect`, and its run called the function `getppid`"
        of_method = "`sum_sources(Vector{Source})` declares `no_outside_effect`, and its run called the function `getppid`"
        # The reason of each test that stopped.
        list_reasons(answer) = Dict(found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"stopped\", \"reason\": \"([^\"]*)\"", answer))
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("set", "main"; input = with_effect), ask("test", "main"),
                               ask("explain", "main", "test_sources()"), ask("explain", "main", "test_sum()")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test contains(julia_answers[1], "\"errors\": []") && contains(julia_answers[2], "\"passed\": 2, \"problems\": []")
        # The edit gives a method an effect. It has no error, and each test stops at the C function.
        @test contains(julia_answers[3], "\"errors\": []")
        @test list_reasons(julia_answers[4]) == Dict("test_sources()" => of_test, "test_sum()" => of_method)
        # The test did not change, and the method with the C function did: the report has the call and the expression where the run ended.
        @test contains(julia_answers[5], "\"ended\": {\"reason\": \"$of_test\", \"call\": \"read_source(Parent(4))\", " *
                                         "\"expression\": \"ccall((:getppid, LIBC), Int32, ())\"")
        @test contains(julia_answers[6], "\"first_difference\": {\"call\": \"read_source(Parent(4))\", \"before\": \"4\", \"now\": \"$of_method\"")
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                @test answers[2:6] == julia_answers[2:6]
                # The levels 1 and 0 have no check: the tests, the method that declares and the C function get other code.
                level_1 = last(send("test", "main", "--safety", "1"))
                @test contains(level_1, "\"passed\": 2, \"problems\": []")
                @test contains(level_1, "\"compiled\": [\"ccall((:getppid, LIBC))\", \"sum_sources(Vector{Source})\", \"test_sources()\", \"test_sum()\"]")
                # A C function without the pure declaration can give something else each time, so the answer counts the kept results. The level 0 has the same code.
                for level in ("1", "0")
                    @test last(send("test", "main", "--safety", level)) == "{\"passed\": 2, \"can_be_old_count\": 2, \"problems\": [], \"blocked\": [], \"compiled\": [], \"ran\": []}\n"
                end
                # A request declares nothing. A run that stopped leaves no declaration active for the next request.
                send("start", "main", "first")
                @test contains(last(send("evaluate", "first", "sum_sources(make_sources())")), "\"outcome\": \"stopped\", \"reason\": \"$of_method\"")
                of_result = "`read_same(Source)` declares `same_result`, and its run called the function `getppid`"
                @test contains(last(send("evaluate", "first", "read_same(Parent(4))")), "\"outcome\": \"stopped\", \"reason\": \"$of_result\"")
                @test contains(last(send("evaluate", "first", "read_source(make_sources()[2])")), "\"outcome\": \"passed\", \"value\": \"4\"")
                send("stop", "first")
                # A new name compiles nothing, and the next reason has it.
                send("rename", "main", "sum_sources", "add_sources")
                answer = last(send("test", "main"))
                @test list_reasons(answer) == Dict("test_sources()" => of_test, "test_sum()" => replace(of_method, "sum_sources" => "add_sources"))
                @test contains(answer, "\"compiled\": []")
                # A test that declares `outside_effect` has no check.
                send("set", "main"; input = declared)
                @test list_reasons(last(send("test", "main"))) == Dict("test_sum()" => replace(of_method, "sum_sources" => "add_sources"))
            end
        end
    end

    @testset "a test has a clock of its own and keeps its result, and one that declares the effect has the clocks of the system and a result that can be old" begin
        program = """
            const LIBC = "libc.so.6"
            function wait_long(seconds::Float64)
                start = time()
                tasks = [(@async sleep(seconds)), (@async sleep(2.0 * seconds))]
                for task in tasks
                    wait(task)
                end
                return time() - start
            end
            function test_wait()
                return wait_long(1.0e6) >= 2.0e6
            end
            function test_start()
                return time() == 1.7672256e9
            end
            function test_system()
                declares(outside_effect)
                return time() > 1.78e9 && ccall((:getppid, LIBC), Int32, ()) != Int32(0)
            end
            """
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("test", "main"), ask("set", "main"; input = "function test_start()\n    return time() == 1.0\nend"),
                               ask("set", "main"; input = "function test_start()\n    declares(outside_effect)\n    sleep(3600)\n    return true\nend")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        again = "\"passed\": 3, \"can_be_old_count\": 1, \"problems\": [], \"blocked\": [], \"compiled\": [], \"ran\": []"
        check_answers(answers) = contains(answers[1], "\"passed\": 3, \"problems\": []") && contains(answers[2], again) && contains(answers[3], again) &&
                                 contains(answers[4], "\"test\": \"test_start()\", \"outcome\": \"failed\"") && contains(answers[5], "\"test\": \"test_start()\", \"outcome\": \"time_over\"") &&
                                 contains(answers[5], "\"passed\": 2, \"can_be_old_count\": 1")
        @test check_answers(julia_answers)
        mktempdir() do folder
            with_new_server(folder) do send
                @test check_answers(ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input)))))
                # The report runs the test again with the same clock.
                send("set", "main"; input = "function test_start()\n    return time() == 1.7672256e9\nend")
                send("set", "main"; input = "function test_start()\n    return wait_long(5.0) == 1.0\nend")
                @test contains(last(send("explain", "main", "test_start()")), "{\"call\": \"wait_long(5.0)\", \"result\": \"10.000004053115845\"}")
                # A result that the store keeps at a safety level does not hold for the same test with the declaration.
                send("set", "main"; input = "function test_start()\n    return time() == 1.7672256e9\nend")
                for level in 0:2
                    @test contains(last(send("test", "main", "--safety", string(level))), r"\"passed\": 3, (\"can_be_old_count\": 1, )?\"problems\": \[\]")
                end
                send("set", "main"; input = "function test_start()\n    declares(outside_effect)\n    return time() == 1.7672256e9\nend")
                for level in 0:2
                    answer = last(send("test", "main", "--safety", string(level)))
                    @test contains(answer, "\"problems\": [{\"test\": \"test_start()\", \"outcome\": \"failed\"")
                end
            end
        end
    end

    @testset "when each task waits for another one, the answer has the calls of each task" begin
        program = """
            function wait_in_task(condition::Base.Condition)
                wait(condition)
                return 1
            end
            function wait_with(count::Int)
                condition = Base.Condition()
                tasks = Task[]
                for number in 1:count
                    push!(tasks, @async wait_in_task(condition))
                end
                wait(tasks[count])
                return true
            end
            function test_two()
                return wait_with(1)
            end
            function test_many()
                return wait_with(29)
            end
            """
        in_test(name, count) = "{\"calls\": [{\"method\": \"wait_with(Int)\", \"expression\": \"wait(tasks[count])\"}, {\"method\": \"test_$name()\", \"expression\": \"wait_with($count)\"}]}"
        in_task = "{\"calls\": [{\"method\": \"wait_in_task(Base.Condition)\", \"expression\": \"wait(condition)\"}, " *
                  "{\"method\": \"closure 1 of wait_with(Int)()\", \"expression\": \"wait_in_task(condition)\"}]}"
        reason = "\"outcome\": \"stopped\", \"reason\": \"each task waits for another one\", "
        with_both_servers() do ask
            ask("set"; input = program)
            answer = ask("test")
            @test contains(answer, "{\"test\": \"test_many()\", $reason\"tasks\": [" * join([in_test("many", 29); fill(in_task, 19)], ", ") * "], \"more_tasks\": 10, \"used\": ")
            @test contains(answer, "{\"test\": \"test_two()\", $reason\"tasks\": [$(in_test("two", 1)), $in_task], \"used\": ")
            @test contains(ask("explain", "test_two()"), "{\"test\": \"test_two()\", $reason\"tasks\": [$(in_test("two", 1)), $in_task], \"passed_in\": null")
        end
    end

    @testset "the report of a test that now reaches a task, a closure or an operation of an open type" begin
        functions = """
            function run_closure(count::Int)
                add = value -> value + count
                return add(1)
            end
            function run_task(count::Int)
                tasks = [(@async count + 1), (@async sleep(count))]
                for task in tasks
                    wait(task)
                end
                return count
            end
            """
        write_tests(closure, task) = "function test_closure()\n    return $closure\nend\nfunction test_task()\n    return $task\nend\n"
        with_both_servers() do ask
            ask("set"; input = functions * write_tests("true", "true"))
            ask("set"; input = write_tests("run_closure(5) == 1", "run_task(5) == 1"))
            @test contains(ask("explain", "test_closure()"), "{\"call\": \"test_closure()\", \"place\": \"result\", \"before\": \"true\", \"now\": \"false\", \"callers\": []}")
            answer = ask("explain", "test_task()")
            @test contains(answer, "\"first_difference\": {\"call\": \"test_task()\"") && contains(answer, "{\"call\": \"run_task(5)\", \"result\": \"5\"}")
        end
    end

    @testset "a run at level 2 ends when an exception leaves a method whose declaration does not name it" begin
        program = """
            struct NotFound <: Exception
                place::Int
            end
            struct Refused <: Exception
                reason::String
            end
            function find_part(values::Vector{Int}, index::Int)
                if index > length(values)
                    throw(NotFound(index))
                end
                return values[index]
            end
            function get_half(values::Vector{Int}, index::Int)
                declares(throws, NotFound)
                return div(find_part(values, index), 2)
            end
            function test_half()
                return get_half([8], 1) == 4
            end
            function test_missing()
                try
                    return get_half([8], 2) == 0
                catch
                    return true
                end
            end
            """
        with_others = "function find_part(values::Vector{Int}, index::Int)\n    if index > length(values)\n        throw(Refused(\"no\"))\n    end\n" *
                      "    return values[index + 1]\nend"
        threw(name) = "`get_half(Vector{Int}, Int)` declares `throws, NotFound`, and its run threw `$name`"
        # The reason of each test that stopped.
        list_reasons(answer) = Dict(found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"stopped\", \"reason\": \"([^\"]*)\"", answer))
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("set", "main"; input = with_others), ask("test", "main"),
                               ask("explain", "main", "test_half()"), ask("explain", "main", "test_missing()")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test contains(julia_answers[1], "\"errors\": []") && contains(julia_answers[2], "\"passed\": 2, \"problems\": []")
        # The edit lets a method throw other exceptions. It has no error, and no `catch` takes the broken declaration.
        @test contains(julia_answers[3], "\"errors\": []")
        @test list_reasons(julia_answers[4]) == Dict("test_half()" => threw("BoundsError"), "test_missing()" => threw("Refused"))
        # The run ends at the place of the throw, so the report has the call and the expression that threw.
        @test contains(julia_answers[5], "\"ended\": {\"reason\": \"$(threw("BoundsError"))\", \"call\": \"find_part([8], 1)\", \"expression\": \"values[index + 1]\"")
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                @test answers[2:6] == julia_answers[2:6]
                # The levels 1 and 0 have no check, so the exception ends the one test, and the `catch` of the other one takes it.
                for level in ("1", "0")
                    @test contains(last(send("test", "main", "--safety", level)), "\"passed\": 1, \"problems\": [{\"test\": \"test_half()\", \"outcome\": \"stopped\", \"exception\": \"BoundsError\"")
                end
                # A run that stopped leaves no record for the next request.
                send("start", "main", "first")
                @test contains(last(send("evaluate", "first", "get_half([8], 1)")), "\"outcome\": \"stopped\", \"reason\": \"$(threw("BoundsError"))\"")
                @test contains(last(send("evaluate", "first", "find_part([8], 1)")), "\"outcome\": \"stopped\", \"exception\": \"BoundsError\"")
                send("stop", "first")
                # New names compile nothing, and the next reason has them.
                for (old, new) in ("get_half" => "take_half", "NotFound" => "Missing", "Refused" => "Rejected")
                    send("rename", "main", old, new)
                end
                answer = last(send("test", "main"))
                show_new(reason) = replace(reason, "get_half" => "take_half", "NotFound" => "Missing")
                @test list_reasons(answer) == Dict("test_half()" => show_new(threw("BoundsError")), "test_missing()" => show_new(threw("Rejected")))
                @test contains(answer, "\"compiled\": []")
            end
        end
    end

    @testset "a run at level 2 ends when a method that declares `makes_nothing` made a value" begin
        program = """
            abstract type Shape end
            mutable struct Ring <: Shape
                size::Int
            end
            mutable struct Box <: Shape
                sides::Vector{Int}
            end
            function get_size(shape::Ring)
                return shape.size
            end
            function get_size(shape::Box)
                return shape.sides[1]
            end
            function read_size(shape::Shape)
                declares(makes_nothing)
                return get_size(shape)
            end
            function read_ring(ring::Ring)
                return read_size(ring)
            end
            function test_box()
                return read_size(Box([4])) == 4
            end
            function test_ring()
                return read_ring(Ring(4)) == 4
            end
            """
        with_copy = "function get_size(shape::Box)\n    return copy(shape.sides)[1]\nend"
        reason = "`read_size(Shape)` declares `makes_nothing`, and its run made a value"
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("set", "main"; input = with_copy), ask("test", "main"),
                               ask("explain", "main", "test_box()")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test contains(julia_answers[1], "\"errors\": []") && contains(julia_answers[2], "\"passed\": 2, \"problems\": []")
        # The edit makes a value behind the declaration. It has no error, and the test stops at the end of the method that declares.
        @test contains(julia_answers[3], "\"errors\": []")
        @test contains(julia_answers[4], "\"passed\": 1, \"problems\": [{\"test\": \"test_box()\", \"outcome\": \"stopped\", \"reason\": \"$reason\"")
        @test contains(julia_answers[5], "\"ended\": {\"reason\": \"$reason\", \"call\": \"read_size(")
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                @test answers[2:5] == julia_answers[2:5]
                for level in ("1", "0")
                    @test contains(last(send("test", "main", "--safety", level)), "\"passed\": 2, \"problems\": []")
                end
                # A run in the pages of an instance: each call that made a value ends its run, and the next one starts without this fault.
                send("start", "main", "first")
                for (text, answer) in ("read_size(Box([4]))" => "\"outcome\": \"stopped\", \"reason\": \"$reason\"", "read_ring(Ring(4))" => "\"outcome\": \"passed\", \"value\": \"4\"")
                    @test contains(last(send("evaluate", "first", text)), answer)
                end
                send("stop", "first")
                # A caller of the method that declares makes no value by this declaration, and `explain` says whose declaration it is.
                explain_makes(method) = match(r"\"makes_nothing\": (\{(?:[^{}]|(?1))*\})", last(send("explain", "main", method, "--facts"))).captures[1]
                own = "{\"value\": \"yes\", \"from\": \"the declaration\", \"cause\": [{\"method\": \"read_size(Shape)\", \"line\": 3, \"step\": \"calls select get_size(Shape)\"}"
                @test startswith(explain_makes("read_size"), own)
                @test explain_makes("read_ring") == "{\"value\": \"yes\", \"from\": \"a promise in what the method calls\", \"cause\": [" *
                    "{\"method\": \"read_ring(Ring)\", \"line\": 2, \"step\": \"calls read_size(Shape)\"}, " *
                    "{\"method\": \"read_size(Shape)\", \"step\": \"declares `makes_nothing`\"}]}"
            end
        end
    end

    @testset "a run at level 2 ends when a call makes more bytes than its method declares, and each kind of run counts the same bytes" begin
        # The first array grows in its place in a run that does not keep its history. The second one uses the places of the elements that it dropped. For the third
        # one the run process does the `push!`, and each number gets a box.
        write_program(change, wrong = 0) = """
            function add_numbers!(numbers::Vector{Int}, count::Int)::Int
                declares(makes, bytes = 496 * length(numbers) + $change)
                for number in 1:count
                    push!(numbers, number)
                end
                return length(numbers)
            end
            function turn_numbers!(numbers::Vector{Int}, count::Int)::Int
                declares(makes, bytes = $(128 + change))
                for number in 1:count
                    push!(numbers, popfirst!(numbers))
                end
                return numbers[1]
            end
            # After the drops, the array has room for all 16 places again, and only the last number needs more.
            function change_numbers!(numbers::Vector{Int}, count::Int)::Int
                declares(makes, bytes = $(16 + 32 * 8 + change))
                for number in 1:count
                    popfirst!(numbers)
                end
                for number in 0:count
                    push!(numbers, number)
                end
                return length(numbers)
            end
            function add_open!(numbers::Any, count::Int)::Int
                declares(makes, bytes = $(496 + 19 * 16 + change))
                for number in 1:count
                    push!(numbers, number)
                end
                return count
            end
            function use_turned(count::Int)::Int
                return turn_numbers!([1, 2, 3, 4, 5, 6, 7, 8], count)
            end
            function test_add()
                return add_numbers!([1], 19) == $(20 + wrong)
            end
            function test_open()
                return add_open!([1], 19) == $(19 + wrong)
            end
            function test_turn()
                return use_turned(100) == $(5 + wrong)
            end
            function test_change()
                return change_numbers!([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16], 10) == $(17 + wrong)
            end
            """
        reasons = ["`add_numbers!(Vector{Int}, Int)` declares `makes`, and its run made more bytes than `496 * length(numbers) + -1`",
                   "`add_open!(Any, Int)` declares `makes`, and its run made more bytes than `799`",
                   "`turn_numbers!(Vector{Int}, Int)` declares `makes`, and its run made more bytes than `127`",
                   "`change_numbers!(Vector{Int}, Int)` declares `makes`, and its run made more bytes than `271`"]
        tests = ["test_add()", "test_open()", "test_turn()", "test_change()"]
        # `explain` runs a test that failed again and keeps its history. So the tests of the second program are wrong, and their methods make the bytes that they declare.
        ask_all(ask) = chomp.([answer for (change, wrong) in ((0, 0), (0, 1), (-1, 0))
                               for answer in [ask("set", "main"; input = write_program(change, wrong)); ask("test", "main"); [ask("explain", "main", test) for test in tests]]])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test all(contains("\"errors\": []"), julia_answers[[1, 7, 13]])
        @test contains(julia_answers[2], "\"passed\": 4, \"problems\": []") && all(contains("\"passed\": 0"), julia_answers[[8, 14]])
        for (index, reason) in enumerate(reasons)
            @test contains(julia_answers[8 + index], "\"outcome\": \"failed\"") && !contains(julia_answers[8 + index], "more bytes")
            @test contains(julia_answers[14], "{\"test\": \"$(tests[index])\", \"outcome\": \"stopped\", \"reason\": \"$reason\"")
            @test contains(julia_answers[14 + index], "\"ended\": {\"reason\": \"$reason\"")
        end
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                @test answers[[2:6; 8:12; 14:18]] == julia_answers[[2:6; 8:12; 14:18]]
                # A run in the pages of an instance.
                for (change, outcomes) in (0 => ["\"passed\", \"value\": \"$value\"" for value in (20, 19, 5, 17)], -1 => ["\"stopped\", \"reason\": \"$reason\"" for reason in reasons])
                    send("set", "main"; input = write_program(change))
                    send("start", "main", "first")
                    for (text, outcome) in zip(("add_numbers!([1], 19)", "add_open!([1], 19)", "use_turned(100)", "change_numbers!([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16], 10)"), outcomes)
                        @test contains(last(send("evaluate", "first", text)), "\"outcome\": $outcome")
                    end
                    send("stop", "first")
                end
                # A caller reads a declared number, and `explain` says whose declaration it is. It can not read an expression of the arguments.
                explain_bytes(method) = match(r"\"made_bytes\": (\{(?:[^{}]|(?1))*\})", last(send("explain", "main", method, "--facts"))).captures[1]
                @test startswith(explain_bytes("turn_numbers!"), "{\"value\": 127, \"from\": \"the declaration\"")
                @test explain_bytes("use_turned") == "{\"value\": 239, \"from\": \"a promise in what the method calls\", \"cause\": [" *
                    "{\"method\": \"use_turned(Int)\", \"line\": 2, \"step\": \"calls turn_numbers!(Vector{Int}, Int)\"}, " *
                    "{\"method\": \"turn_numbers!(Vector{Int}, Int)\", \"step\": \"declares `makes`\"}]}"
                @test explain_bytes("test_add") == "{\"value\": \"unknown\", \"cause\": [" *
                    "{\"method\": \"test_add()\", \"line\": 2, \"step\": \"calls add_numbers!(Vector{Int}, Int)\"}, " *
                    "{\"method\": \"add_numbers!(Vector{Int}, Int)\", \"step\": \"declares `makes` with bytes that depend on its arguments\"}]}"
            end
        end
    end

    @testset "a run at level 2 ends when a method that declares what it changes writes more" begin
        # A call with a value of an open type selects its method when the program runs. So the compiler can not say what `sum_sources` changes:
        # its declaration counts, and no method has an error.
        program = """
            abstract type Source end
            mutable struct Fixed <: Source
                number::Int
            end
            mutable struct Used <: Source
                number::Int
                uses::Int
            end
            function read_source(source::Fixed)
                return source.number
            end
            function read_source(source::Used)
                return source.number
            end
            function sum_sources(sources::Vector{Source})
                declares(reads_only)
                sum = 0
                for source in sources
                    sum = sum + read_source(source)
                end
                return sum
            end
            function make_sources()
                sources = Source[]
                push!(sources, Fixed(3))
                push!(sources, Used(4, 0))
                return sources
            end
            function test_sum()
                return sum_sources(make_sources()) == 7
            end
            """
        with_write = "function read_source(source::Used)\n    source.uses = source.uses + 1\n    return source.number\nend"
        with_search = "function read_source(source::Used)\n    GC.gc()\n    return source.number\nend"
        with_field = "function sum_sources(sources::Vector{Source})\n    declares(writes, Used.uses)\n    sum = 0\n    for source in sources\n" *
                     "        sum = sum + read_source(source)\n    end\n    return sum\nend"
        of_write = "`sum_sources(Vector{Source})` declares `reads_only`, and its run changed the argument `sources`"
        of_search = "`sum_sources(Vector{Source})` declares `reads_only`, and its run changed the memory of the run with `GC.gc`"
        # The reason of each test that stopped.
        list_reasons(answer) = Dict(found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"stopped\", \"reason\": \"([^\"]*)\"", answer))
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("set", "main"; input = with_write), ask("test", "main"),
                               ask("explain", "main", "test_sum()"), ask("set", "main"; input = with_search), ask("test", "main")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test contains(julia_answers[1], "\"errors\": []") && contains(julia_answers[2], "\"passed\": 1, \"problems\": []")
        # The edit lets a method change its argument. It has no error, and the test stops at the end of the method that declares.
        @test contains(julia_answers[3], "\"errors\": []")
        @test list_reasons(julia_answers[4]) == Dict("test_sum()" => of_write)
        # The report has the write that the declaration does not have, and the call and the statement where the run ended.
        @test contains(julia_answers[5], "\"first_difference\": {\"call\": \"read_source(Used(4, 0))\", \"place\": \"source.uses\", " *
                                         "\"before\": \"0\", \"now\": \"1\"")
        @test contains(julia_answers[5], "\"ended\": {\"reason\": \"$of_write\", \"call\": \"sum_sources([Fixed(3), Used(4, 1)])\", " *
                                         "\"expression\": \"declares(reads_only)\"")
        @test contains(julia_answers[6], "\"errors\": []")
        @test list_reasons(julia_answers[7]) == Dict("test_sum()" => of_search)
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                @test answers[2:7] == julia_answers[2:7]
                # The levels 1 and 0 have no check.
                @test contains(last(send("test", "main", "--safety", "1")), "\"passed\": 1, \"problems\": []")
                @test contains(last(send("test", "main", "--safety", "0")), "\"passed\": 1, \"problems\": []")
                # A request declares nothing. A run that stopped leaves no declaration active for the next request.
                send("start", "main", "first")
                @test contains(last(send("evaluate", "first", "sum_sources(make_sources())")), "\"outcome\": \"stopped\", \"reason\": \"$of_search\"")
                @test contains(last(send("evaluate", "first", "read_source(make_sources()[2])")), "\"outcome\": \"passed\", \"value\": \"4\"")
                send("stop", "first")
                # A new name compiles nothing, and the next reason has it.
                send("rename", "main", "sum_sources", "add_sources")
                answer = last(send("test", "main"))
                @test list_reasons(answer) == Dict("test_sum()" => replace(of_search, "sum_sources" => "add_sources"))
                @test contains(answer, "\"compiled\": []")
                # A method that declares the field which the run changes has no fault.
                send("set", "main"; input = with_write)
                @test list_reasons(last(send("test", "main"))) == Dict("test_sum()" => replace(of_write, "sum_sources" => "add_sources"))
                send("set", "main"; input = replace(with_field, "sum_sources" => "add_sources"))
                @test contains(last(send("test", "main")), "\"passed\": 1, \"problems\": []")
            end
        end
    end

    @testset "a run at level 2 ends when the measure of a method or of a loop is not smaller, or below 0" begin
        # `first` and `second` call each other, and both have a measure. One measure cuts the cycle of `is_even` and `is_odd`.
        count_up(measure) = "function count_up(depth::Int, limit::Int)::Int\n    declares(ends, measure = $measure)\n    if depth >= limit\n        return 0\n" *
                            "    end\n    return 1 + count_up(depth + 1, limit)\nend"
        is_even(measure) = "function is_even(number::Int)::Bool\n    declares(ends, measure = $measure)\n    if number == 0\n        return true\n    end\n" *
                           "    return is_odd(number - 1)\nend"
        # A loop in a loop starts with a new limit at each pass of the outer one, and so does the loop of a call inside of a call. An exception
        # that leaves a loop leaves nothing behind.
        search(measure) = "function search(values::Vector{Int}, value::Int)\n    low = 1\n    high = length(values)\n    while low < high\n" *
                          "        declares(ends, measure = $measure)\n        middle = div(low + high, 2)\n        if values[middle] < value\n" *
                          "            low = middle + 1\n        else\n            high = middle\n        end\n    end\n    return low\nend"
        count_pairs(measure) = "function count_pairs(size::Int)\n    count = 0\n    outer = size\n    while outer > 0\n        declares(ends, measure = outer)\n" *
                               "        inner = outer\n        while true\n            declares(ends, measure = $measure)\n            if inner == 0\n                break\n" *
                               "            end\n            inner = inner - 1\n            count = count + 1\n        end\n        outer = outer - 1\n    end\n    return count\nend"
        program = """
            $(count_up("limit - depth"))
            $(is_even("number"))
            function is_odd(number::Int)::Bool
                if number == 0
                    return false
                end
                return is_even(number - 1)
            end
            function first(number::Int)::Int
                declares(ends, measure = number)
                if number == 0
                    return 0
                end
                return 1 + second(number)
            end
            function second(number::Int)::Int
                declares(ends, measure = number)
                return 1 + first(number - 1)
            end
            function test_count()
                return count_up(0, 3) == 3 && is_even(4) && first(3) == 6 && count_up(1, 2) == 1
            end
            $(search("high - low"))
            $(count_pairs("inner"))
            function count_calls(depth::Int)::Int
                declares(ends, measure = depth)
                count = 1
                rest = depth
                while rest > 0
                    declares(ends, measure = rest)
                    rest = rest - 1
                    count = count + count_calls(rest)
                end
                return count
            end
            function skip_faults(values::Vector{Int})
                place = 0
                count = 0
                while place < length(values)
                    declares(ends, measure = length(values) - place)
                    place = place + 1
                    try
                        while true
                            declares(ends, measure = 10 - values[place])
                            values[place] = values[place] + div(6, values[place])
                        end
                    catch
                        count = count + 1
                        continue
                    end
                end
                return count
            end
            function count_named(start::Int; step::Int = 1)
                count = 0
                while start > 0
                    declares(ends, measure = start)
                    start = start - step
                    count = count + 1
                end
                return count
            end
            function test_loops()
                return search([1, 3, 5, 7], 5) == 3 && count_pairs(3) == 6 && count_calls(4) == 16 && skip_faults([0, 0]) == 2 && count_named(3) == 3
            end
            """
        declares(method) = "`$method` declares `ends`, and its measure is "
        not_smaller(method) = declares(method) * "not smaller than the measure of the call of `$method` that it runs in"
        describe_loop(method, measure, rest) = "`$method` declares `ends` for a `while`, and its measure `$measure` is $rest"
        list_reasons(answer) = Dict(found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"stopped\", \"reason\": \"([^\"]*)\"", answer))
        make_loop_test(value) = "function test_loops()\n    return $value == 3\nend"
        # Each edit breaks a measure of a method and one of a loop, so each run of the tests has both reasons.
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("set", "main"; input = count_up("depth") * "\n" * search("high + low")),
                               ask("test", "main"), ask("explain", "main", "test_count()"), ask("explain", "main", "test_loops()"),
                               ask("set", "main"; input = join((count_up("limit - depth - 4"), search("high - low"), count_pairs("inner - 1")), "\n")), ask("test", "main"),
                               ask("set", "main"; input = join((count_up("limit - depth"), is_even("2"), make_loop_test("count_named(3; step = 0)")), "\n")), ask("test", "main"),
                               ask("explain", "main", "test_loops()"), ask("show", "main", "search")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test contains(julia_answers[1], "\"errors\": []") && contains(julia_answers[2], "\"passed\": 2, \"problems\": []")
        # A measure that grows has no error, because the compiler does not show that a measure gets smaller. The run ends at the second call, and at the
        # pass in which the search goes to the right.
        @test contains(julia_answers[3], "\"errors\": []")
        larger = describe_loop("search(Vector{Int}, Int)", "high + low", "not smaller than at the pass before")
        @test list_reasons(julia_answers[4]) == Dict("test_count()" => not_smaller("count_up(Int, Int)"), "test_loops()" => larger)
        @test contains(julia_answers[5], "\"ended\": {\"reason\": \"$(not_smaller("count_up(Int, Int)"))\", \"call\": \"count_up(1, 3)\", " *
                                         "\"expression\": \"declares(ends, measure = depth)\"")
        @test contains(julia_answers[6], "\"ended\": {\"reason\": \"$larger\"") && contains(julia_answers[6], "\"expression\": \"declares(ends, measure = high + low)\"")
        # A measure below 0 ends the run at the first call. The second loop of `count_pairs` with a measure is the inner one.
        @test list_reasons(julia_answers[8]) == Dict("test_count()" => declares("count_up(Int, Int)") * "less than 0",
                                                     "test_loops()" => describe_loop("count_pairs(Int)", "inner - 1", "less than 0"))
        # The nearest call of `is_even` is two calls away, behind a call of `is_odd`. The loop is that of a method with a keyword.
        named = describe_loop("count_named(Int)", "start", "not smaller than at the pass before")
        @test list_reasons(julia_answers[10]) == Dict("test_count()" => not_smaller("is_even(Int)"), "test_loops()" => named)
        @test contains(julia_answers[11], "\"expression\": \"declares(ends, measure = start)\"")
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                # The server in Julia shows a call of the body of a method with keywords without its arguments.
                @test contains(answers[11], "\"call\": \"count_named(3, 0)\"")
                @test answers[2:12] == replace.(julia_answers[2:12], "\"count_named()\"" => "\"count_named(3, 0)\"")
                @test contains(last(send("explain", "main", "search", "--facts")),
                               "\"ends\": {\"value\": \"yes\", \"from\": \"the measure of a loop\", \"cause\": [{\"method\": \"search(Vector{Int}, Int)\", " *
                               "\"line\": 4, \"step\": \"a `while` ends by its measure\"}]}")
                # A run that stopped leaves no measure active for the next request. A request has no facts, so its run checks no measure of its own loops, and
                # it checks those of the methods that it calls.
                send("start", "main", "first")
                @test contains(last(send("evaluate", "first", "is_even(4)")), "\"outcome\": \"stopped\", \"reason\": \"$(not_smaller("is_even(Int)"))\"")
                @test contains(last(send("evaluate", "first", "is_even(0) && first(2) == 4")), "\"outcome\": \"passed\", \"value\": \"true\"")
                @test contains(last(send("evaluate", "first", "count = 3\nwhile count > 0\n    declares(ends, measure = 5)\n    count = count - 1\nend\ncount")), "\"value\": \"0\"")
                @test contains(last(send("evaluate", "first", "count_named(3; step = 0)")), "\"outcome\": \"stopped\", \"reason\": \"$named\"")
                @test contains(last(send("evaluate", "first", "count_calls(3)")), "\"outcome\": \"passed\", \"value\": \"8\"")
                send("stop", "first")
                # A new name compiles nothing, and the next reason has it.
                send("rename", "main", "is_even", "has_even_size")
                answer = last(send("test", "main"))
                @test list_reasons(answer) == Dict("test_count()" => not_smaller("has_even_size(Int)"), "test_loops()" => named)
                @test contains(answer, "\"compiled\": []")
                # The levels 1 and 0 have no check.
                send("set", "main"; input = search("high + low") * "\n" * make_loop_test("search([1, 3, 5, 7], 5)"))
                @test list_reasons(last(send("test", "main")))["test_loops()"] == larger
                @test contains(last(send("test", "main", "--safety", "1")), "\"passed\": 2, \"problems\": []")
                @test contains(last(send("test", "main", "--safety", "0")), "\"passed\": 2, \"problems\": []")
            end
        end
    end

    @testset "a run at level 2 ends when more calls of a method wait than its depth, and a new depth runs the tests again" begin
        set_depth(depth) = "const MOST_CALLS = $depth"
        program = """
            $(set_depth(3))
            function climb(number::Int)::Int
                declares(ends, depth = MOST_CALLS)
                if number == 1
                    return 1
                end
                return climb(number - 1) + 1
            end
            function test_climb()
                return climb(3) == 3
            end
            function test_deep()
                return climb(4) == 4
            end
            """
        deeper = "`climb(Int)` declares `ends`, and more calls of it than its depth `MOST_CALLS` wait inside each other"
        list_reasons(answer) = Dict(found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"stopped\", \"reason\": \"([^\"]*)\"", answer))
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("explain", "main", "test_deep()"), ask("set", "main"; input = set_depth(4)),
                               ask("test", "main"), ask("set", "main"; input = set_depth(2)), ask("test", "main")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test contains(julia_answers[1], "\"errors\": []") && list_reasons(julia_answers[2]) == Dict("test_deep()" => deeper)
        @test contains(julia_answers[3], "\"ended\": {\"reason\": \"$deeper\", \"call\": \"climb(1)\", \"expression\": \"declares(ends, depth = MOST_CALLS)\"")
        @test contains(julia_answers[5], "\"passed\": 2, \"problems\": []")
        @test list_reasons(julia_answers[7]) == Dict("test_climb()" => deeper, "test_deep()" => deeper)
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                @test answers[2:7] == julia_answers[2:7]
                @test contains(last(send("explain", "main", "test_deep()", "--facts")),
                               "\"call_depth\": {\"value\": 3, \"from\": \"a promise in what the method calls\", \"cause\": [{\"method\": \"test_deep()\", \"line\": 2, " *
                               "\"step\": \"calls climb(Int)\"}, {\"method\": \"climb(Int)\", \"line\": 6, \"step\": \"calls climb(Int), which is in the same cycle of calls\"}]}")
                @test contains(last(send("explain", "main", "climb", "--facts")), "\"call_depth\": {\"value\": 2, \"from\": \"the declarations of the cycle of calls\", ")
                # The calls of a request count too, and a run that stopped leaves no call behind.
                send("start", "main", "first")
                @test contains(last(send("evaluate", "first", "climb(3)")), "\"outcome\": \"stopped\", \"reason\": \"$deeper\"")
                @test contains(last(send("evaluate", "first", "climb(2)")), "\"outcome\": \"passed\", \"value\": \"2\"")
                send("stop", "first")
                # A new name of the constant compiles nothing, and the next reason has it.
                send("rename", "main", "MOST_CALLS", "LARGEST_WAY")
                answer = last(send("test", "main"))
                @test list_reasons(answer)["test_climb()"] == replace(deeper, "MOST_CALLS" => "LARGEST_WAY")
                @test contains(answer, "\"compiled\": []")
                # The levels 1 and 0 have no check.
                @test contains(last(send("test", "main", "--safety", "1")), "\"passed\": 2, \"problems\": []")
                @test contains(last(send("test", "main", "--safety", "0")), "\"passed\": 2, \"problems\": []")
            end
        end
    end

    @testset "a run at level 2 ends in a closure, and the reason names the method whose text declares" begin
        program = """
            function count_passes(start::Int; step::Int = 1)
                down = (limit::Int) -> begin
                    passes = 0
                    while start > limit
                        declares(ends, measure = start)
                        start = start - step
                        passes = passes + 1
                    end
                    return passes
                end
                return down(0)
            end
            function call_quietly(action::Function, value::Int)
                declares(throws_nothing)
                return action(value)
            end
            function test_passes()
                return count_passes(3) == 3
            end
            function test_quietly()
                return call_quietly((value::Int) -> div(6, value), 2) === 3
            end
            """
        edit = "function test_passes()\n    return count_passes(3; step = 0) == 3\nend\n" *
               "function test_quietly()\n    return call_quietly((value::Int) -> div(6, value), 0) === 3\nend"
        list_reasons(answer) = Dict(found[1] => found[2] for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"stopped\", \"reason\": \"([^\"]*)\"", answer))
        reasons = Dict("test_passes()" => "`count_passes(Int)` declares `ends` for a `while`, and its measure `start` is not smaller than at the pass before",
                       "test_quietly()" => "`call_quietly(Function, Int)` declares `throws_nothing`, and its run threw `DivideError`")
        ask_all(ask) = chomp.([ask("set", "main"; input = program), ask("test", "main"), ask("set", "main"; input = edit), ask("test", "main"),
                               ask("explain", "main", "test_passes()"), ask("explain", "main", "test_quietly()")])
        julia_answers = with_server(server -> ask_all((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        @test contains(julia_answers[1], "\"errors\": []") && contains(julia_answers[2], "\"passed\": 2, \"problems\": []")
        @test list_reasons(julia_answers[4]) == reasons
        for (answer, test, expression) in ((julia_answers[5], "test_passes()", "declares(ends, measure = start)"), (julia_answers[6], "test_quietly()", "6 ÷ value"))
            @test contains(answer, "\"ended\": {\"reason\": \"$(reasons[test])\"") && contains(answer, "\"expression\": \"$expression\"")
        end
        mktempdir() do folder
            with_new_server(folder) do send
                answers = ask_all((arguments...; input = "") -> remove_versions(last(send(arguments...; input))))
                # The server in Julia shows a call of the body of a method with keywords without its arguments.
                @test answers[2:6] == replace.(julia_answers[2:6], "\"count_passes()\"" => "\"count_passes(3, 0)\"")
                # A run of a request has the reason too, and a new name of the method is in it without a new compilation.
                send("start", "main", "first")
                @test contains(last(send("evaluate", "first", "count_passes(3; step = 0)")), "\"outcome\": \"stopped\", \"reason\": \"$(reasons["test_passes()"])\"")
                # A loop in a closure of the request has no check, as each loop of the request.
                @test contains(last(send("evaluate", "first", "down = (count::Int) -> begin\n    while count > 0\n        declares(ends, measure = 5)\n        count = count - 1\n    end\n" *
                                                              "    return count\nend\ndown(3)")), "\"value\": \"0\"")
                send("stop", "first")
                send("rename", "main", "count_passes", "count_steps")
                answer = last(send("test", "main"))
                @test list_reasons(answer)["test_passes()"] == replace(reasons["test_passes()"], "count_passes" => "count_steps")
                @test contains(answer, "\"compiled\": []")
            end
        end
    end

    @testset "a report with values of open types and calls that select their method is the same as that of the server in Julia" begin
        # Each case has a branch of its own with its edits. It comes from a branch with the first program of the case, which many cases share.
        first_programs = unique(first(programs) for (_, programs, _) in OPEN_VALUE_CASES)
        function explain_cases(ask)
            for (index, program) in enumerate(first_programs)
                ask("branch", "program-$index", "main")
                ask("set", "program-$index"; input = program)
                ask("test", "program-$index")
            end
            return map(enumerate(OPEN_VALUE_CASES)) do (index, (test, (program, edits...), _))
                branch = "case-$index"
                ask("branch", branch, "program-$(findfirst(==(program), first_programs))")
                for edit in edits
                    edit isa Pair ? ask(first(edit), branch, vcat(last(edit))...) : ask("set", branch; input = edit)
                    ask("test", branch)
                end
                return ask("explain", branch, test)
            end
        end
        julia_answers = with_server(server -> explain_cases((arguments...; input = "") -> ask_server(server, arguments...; input).text))
        answers = mktempdir(folder -> with_new_server(send -> explain_cases((arguments...; input = "") -> remove_versions(last(send(arguments...; input)))), folder))
        for (answer, julia_answer, (_, _, expected)) in zip(answers, julia_answers, OPEN_VALUE_CASES)
            @test answer == julia_answer
            @test read_difference(answer) == expected
        end
    end

    @testset "the answers about a program with closures are those of the server in Julia" begin
        program = """
            struct Cell
                name::String
                compute::Function
            end
            function double(value::Int)::Int
                return 2 * value
            end
            function make_adder(limit::Int)
                return (value::Int) -> value + limit
            end
            function each(f::Function, numbers::Vector{Int})
                for number in numbers
                    f(number)
                end
            end
            function sum_all(numbers::Vector{Int}, limit::Int)
                found = Int[]
                each(numbers) do number::Int
                    if number > limit
                        push!(found, double(number))
                    end
                end
                total = 0
                for number in found
                    total = total + number
                end
                return total
            end
            function apply(cell::Cell, value::Int)
                return cell.compute(value)::Int
            end
            function count_large(numbers::Vector{Int})
                count = 0
                each(numbers) do number::Int
                    if number > 4
                        count = count + 1
                    end
                end
                return count
            end
            function find_depth(value::Int)
                calls = 0
                function walk(rest::Int)::Int
                    calls = calls + 1
                    if rest < 1
                        return calls
                    end
                    return walk(rest - 2)
                end
                return walk(value)
            end
            function test_large()
                return count_large([1, 5, 9]) == 2
            end
            function test_depth()
                return find_depth(5) == 4
            end
            function apply_twice(cell::Cell, value::Int)
                return apply(cell, apply(cell, value))
            end
            function put_value(numbers::Vector{Int}, value::Int)
                numbers[1] = value
            end
            function fill_one(cell::Cell, numbers::Vector{Int})
                cell.compute(numbers, 1)
            end
            function test_twice()
                return apply_twice(Cell("a", make_adder(1)), 2) == 4
            end
            function test_put()
                numbers = [0]
                fill_one(Cell("a", put_value), numbers)
                return numbers[1] == 1
            end
            function test_wrong()
                cell = Cell("a", make_adder(1))
                return cell.compute(2)::Int == 4
            end
            function test_sum()
                return sum_all([1, 2, 3], 1) == 10
            end
            function test_adder()
                return make_adder(3)(4) == 7
            end
            function test_cell()
                return apply(Cell("a", make_adder(1)), 2) == 3 && apply(Cell("b", double), 4) == 8
            end
            function test_count()
                return apply(Cell("a", () -> 1), 2) == 3
            end
            function test_type()
                return apply(Cell("a", (value::Int) -> "a"), 2) == 3
            end
            function test_nothing()
                return apply(Cell("a", (value::Int) -> each(double, [value])), 2) == 3
            end
            function test_index()
                return apply(Cell("a", (value::Int) -> [1, 2][value]), 3) == 3
            end
            """
        function drive(send)
            answers = String[]
            ask(arguments...; input = "") = push!(answers, send(arguments...; input))
            ask("set", "main"; input = program)
            foreach(slot -> ask("show", "main", slot), ("double", "sum_all", "find_depth"))
            ask("uses", "main", "double")
            # The number of the values is wrong, the result has another type, there is no result, and the run ends in the code of a closure.
            foreach(test -> ask("explain", "main", test), ("test_count", "test_type", "test_nothing", "test_index", "test_wrong"))
            for (edit, tests) in (("number > limit" => "number > 2") => ("test_sum",), ("value + limit" => "value - limit") => ("test_adder", "test_cell", "test_twice"), ("(numbers, 1)" => "(numbers, 2)") => ("test_put",),
                                  ("2 * value" => "3 * value") => ("test_sum", "test_cell"),
                                  # A closure changes a variable that its method reads, and a local function calls itself.
                                  ("count + 1" => "count + 2") => ("test_large",), ("rest - 2" => "rest - 1") => ("test_depth",),
                                  # A method can not run when it can reach `double`: by the call in its closure, or because it has `double` as a value, also in a closure.
                                  ("2 * value" => "2 * other") => (),
                                  # The closure that was the first one of its method is the second one now.
                                  ("make_adder(limit::Int)\n" => "make_adder(limit::Int)\n    show = () -> limit\n") => ())
                ask("set", "main"; input = replace(program, edit))
                ask("test", "main")
                foreach(test -> ask("explain", "main", test), tests)
            end
            # The closure of `sum_all` holds a variable with the new name, so the call in it has a number. The shown text gives the same program.
            ask("rename", "main", "double", "limit"), ask("show", "main", "sum_all")
            ask("set", "main", "--whole"; input = String(send("show", "main"; input = ""))), ask("test", "main")
            # One branch changes a closure, and the other one gives a function that the closure calls another name.
            ask("branch", "other", "main"), ask("rename", "other", "limit", "twice")
            ask("set", "main", "--whole"; input = replace(send("show", "main"; input = ""), "number > limit" => "number > 2")), ask("merge", "other", "main")
            ask("show", "main", "sum_all"), ask("test", "main")
            return answers
        end
        julia_answers = with_server(server -> drive((arguments...; input) -> chomp(ask_server(server, arguments...; input).text)))
        answers = mktempdir(folder -> with_new_server(send -> drive((arguments...; input) -> chomp(remove_versions(last(send(arguments...; input))))), folder))
        @test answers == julia_answers
        has_answer(part) = any(answer -> contains(answer, part), answers)
        # The method that has the closure is the caller.
        @test has_answer(""""slot": "double(Int)", "group": "main.gl", "text": "function double(value::Int)::Int\\n    return 2 * value\\nend", "result": "Int", "callers": ["sum_all(Vector{Int}, Int)"]""")
        @test has_answer(""""reason": "no method fits the call of closure 1 of test_count() with 1 value\"""")
        @test has_answer(""""reason": "the value has the type String, and its place needs a value of the type Int64\"""")
        @test has_answer(""""reason": "the called function gives no value, and the place of its call needs one\"""")
        @test has_answer(""""reason": "the index 3 is outside, the number of elements is 2", "call": "closure 1 of test_index()(3)", "expression": "[1, 2][value]\"""")
        @test has_answer(""""first_difference": {"call": "closure 1 of make_adder(Int)(4)", "place": "result", "before": "7", "now": "1", "callers": [{"call": "test_adder()", "expression": "make_adder(3)(4)"}]}""")
        # The value of a shared variable in its box, and the call of a local function that calls itself.
        @test has_answer(""""call": "closure 1 of count_large(Vector{Int})(5)", "place": "count", "before": "1", "now": "2\"""")
        @test has_answer(""""call": "closure 1 of find_depth(Int)(5)", "place": "result", "before": "4", "now": "6\"""")
        # A function that calls a value is a caller of its code, a write in this code is a difference of the changed function, and the test calls it too.
        @test has_answer(""""callers": [{"call": "apply(Cell(\\"a\\", closure 1 of make_adder(Int)), 2)", "expression": "cell.compute(value)"}, {"call": "apply_twice(""")
        @test has_answer(""""first_difference": {"call": "fill_one(Cell(\\"a\\", typeof(put_value)), [0])", "place": "numbers[1]", "before": "1", "now": "2\"""")
        @test has_answer(""""last_calls": [{"call": "make_adder(1)", "result": "closure 1 of make_adder(Int)"}, {"call": "closure 1 of make_adder(Int)(2)", "result": "3"}]""")
        @test has_answer(""""blocked": [{"test": "test_cell()", "error_in": "double(Int)"}, {"test": "test_nothing()", "error_in": "double(Int)"}, {"test": "test_sum()", "error_in": "double(Int)"}]""")
        @test has_answer(r"if number > limit\\n +push!\(found, limit[₀-₉]+\(number\)\)") && has_answer(r"if number > 2\\n +push!\(found, twice\(number\)\)")
    end

    @testset "the answers about a program with tuples are those of the server in Julia" begin
        tuple_program = """
            abstract type Source end
            mutable struct Counter <: Source
                total::Int
            end
            struct Problem <: Exception
                value::Any
            end
            function read_total(counter::Counter)
                counter.total = counter.total + 1
                return counter.total
            end
            function add_total(pair::Tuple{Counter,Int}, limit::Int)::Int
                requires(pair[2] < limit)
                counter, number = pair
                return counter.total + number
            end
            function read_pair(pair::Tuple{Source,Int})
                declares(reads_only)
                return read_total(pair[1]) + pair[2]
            end
            function read_items(items::Vector{Any}, pair::Tuple{Source,Int})
                declares(writes, pair)
                item = items[1]
                if item isa Tuple{Source,Int}
                    return read_total(item[1]) + read_total(pair[1])
                end
                return 0
            end
            function make_items(total::Int)
                items = Any[]
                push!(items, (Counter(total), 2))
                return items
            end
            function test_add()
                return add_total((Counter(1), 2), 5) == 3
            end
            function test_limit()
                return add_total((Counter(1), 7), 5) == 8
            end
            function test_pair()
                return read_pair((Counter(1), 2)) == 4
            end
            function test_items()
                return read_items(make_items(1), (Counter(3), 1)) == 6
            end
            function test_shared()
                counter = Counter(1)
                items = Any[]
                push!(items, (counter, 2))
                return read_items(items, (counter, 1)) == 5
            end
            function test_throw()
                items = make_items(1)
                if length(items) == 1
                    throw(Problem((1, items[1], ())))
                end
                return true
            end
            function read_counters(counters::Tuple{Vararg{Source}}, others::Tuple)
                declares(writes, others)
                return length(others) + read_total(counters[1])
            end
            function test_counters()
                return read_counters((Counter(1), Counter(2)), (Counter(3), 1)) == 4
            end
            function test_thrown()
                items = make_items(1)
                if length(items) == 1
                    throw(items[1])
                end
                return true
            end
            """
        added_text = "function swap(pair::Tuple{Counter,Int})::Tuple{Int,Counter}\n    return (pair[2], pair[1])\nend\nfunction test_swap()\n    return swap((Counter(1), 3))[1] == 3\nend"
        # The same program with names of the parts. An argument converts nothing, so a function gives the tuple with a part of the type `Source`.
        named_tuple_program = """
            abstract type Source end
            mutable struct Counter <: Source
                total::Int
            end
            struct Problem <: Exception
                value::Any
            end
            function read_total(counter::Counter)
                counter.total = counter.total + 1
                return counter.total
            end
            function add_total(pair::@NamedTuple{counter::Counter,step::Int}, limit::Int)::Int
                requires(pair.step < limit)
                counter, number = pair
                return counter.total + number
            end
            function make_pair(counter::Counter, step::Int)::@NamedTuple{source::Source,step::Int}
                return (source = counter, step = step)
            end
            function read_pair(pair::@NamedTuple{source::Source,step::Int})
                declares(reads_only)
                return read_total(pair.source) + pair.step
            end
            function read_items(items::Vector{Any}, pair::@NamedTuple{source::Source,step::Int})
                declares(writes, pair)
                item = items[1]
                if item isa @NamedTuple{source::Source,step::Int}
                    return read_total(item.source) + read_total(pair.source)
                end
                return 0
            end
            function make_items(total::Int)
                items = Any[]
                push!(items, make_pair(Counter(total), 2))
                return items
            end
            function test_add()
                return add_total((counter = Counter(1), step = 2), 5) == 3
            end
            function test_limit()
                return add_total((counter = Counter(1), step = 7), 5) == 8
            end
            function test_pair()
                return read_pair(make_pair(Counter(1), 2)) == 4
            end
            function test_items()
                return read_items(make_items(1), make_pair(Counter(3), 1)) == 6
            end
            function test_shared()
                counter = Counter(1)
                items = Any[]
                push!(items, make_pair(counter, 2))
                return read_items(items, make_pair(counter, 1)) == 5
            end
            function test_throw()
                items = make_items(1)
                if length(items) == 1
                    throw(Problem((first = 1, item = (counter = Counter(1), step = 2), rest = (;))))
                end
                return true
            end
            """
        added_named_text = "function swap(pair::@NamedTuple{counter::Counter,step::Int})::@NamedTuple{step::Int,counter::Counter}\n    return (step = pair.step, counter = pair.counter)\nend\n" *
                           "function test_swap()\n    return swap((counter = Counter(1), step = 3)).step == 3\nend"
        function drive(send, folder, with_other, program, added)
            answers = String[]
            ask(arguments...; input = "") = push!(answers, send(arguments...; input))
            ask("set", "main"; input = program)
            ask("test", "main")
            foreach(thing -> ask("uses", "main", thing), ("Counter", "Counter.total"))
            foreach(test -> ask("explain", "main", test), [test for test in ("test_limit", "test_pair", "test_items", "test_throw", "test_counters", "test_thrown") if contains(program, "function $test()")])
            # One branch gives the struct another name, and the other one uses it in a new tuple type.
            ask("branch", "agent", "main")
            ask("rename", "main", "Counter", "Tally")
            ask("test", "main")
            ask("set", "agent"; input = added)
            ask("merge", "agent", "main")
            ask("show", "main", "swap")
            # A struct in a tuple of an open place gets a field.
            ask("set", "main"; input = "mutable struct Tally <: Source\n    total::Int\n    uses::Int\nend")
            foreach(slot -> ask("show", "main", slot), ("make_items", "test_swap"))
            repository = joinpath(folder, "work")
            git(folder, "init", "-q", "-b", "main", repository)
            send("save", "main", repository)
            append!(answers, [readline(joinpath(repository, "main.gl")), join(filter(contains('('), [replace(line, r" \S+$" => "") for line in eachline(joinpath(repository, "numbers"))]), ' ')])
            commit_folder(repository)
            with_other() do other
                other("load", repository, "main")
                push!(answers, replace(other("show", "main", "--numbers"), r"^# program \d+" => "# program"), other("test", "main"))
            end
            return answers
        end
        ask_julia(server) = (arguments...; input = "") -> chomp(ask_server(server, arguments...; input).text)
        ask_new(send) = (arguments...; input = "") -> chomp(remove_versions(last(send(arguments...; input))))
        cases = [(tuple_program, added_text, [
                      """"reason": "the caller broke `pair[2] < limit` of `add_total(Tuple{Counter,Int}, Int)`", "call": "add_total((Counter(1), 7), 5)", "expression": "requires(pair[2] < limit)\"""",
                      # The check of a declaration reads the objects that a tuple holds, also in a place of an open type. An object in two arguments, of which the declaration names one,
                      # has no check.
                      """"reason": "`read_pair(Tuple{Source,Int})` declares `reads_only`, and its run changed the argument `pair`", "call": "read_pair((Counter(2), 2))\"""",
                      """its run changed the argument `items` at a place that the declaration does not name", "call": "read_items([(Counter(2), 2)], (Counter(4), 1))\"""",
                      """"reason": "Problem((1, (Counter(1), 2), ()))\"""", """"reason": "Problem((1, (Tally(1), 2), ()))\"""",
                      """its run changed the argument `counters` at a place that the declaration does not name", "call": "read_counters((Counter(2), Counter(2)), (Counter(3), 1))\"""",
                      """"exception": "Tuple{Counter, Int64}", "reason": "(Counter(1), 2)\"""", """"exception": "Tuple{Tally, Int64}", "reason": "(Tally(1), 2)\"""",
                      # A new name compiles nothing, and the merge gives it to the types in the tuple types.
                      "function swap(pair::Tuple{Tally,Int})::Tuple{Int,Tally}"]),
                 (named_tuple_program, added_named_text, [
                      """"reason": "the caller broke `pair.step < limit` of `add_total(@NamedTuple{counter::Counter,step::Int}, Int)`", "call": "add_total((counter = Counter(1), step = 7), 5)\"""",
                      """"reason": "`read_pair(@NamedTuple{source::Source,step::Int})` declares `reads_only`, and its run changed the argument `pair`", "call": "read_pair((source = Counter(2), step = 2))\"""",
                      """its run changed the argument `items` at a place that the declaration does not name", "call": "read_items([(source = Counter(2), step = 2)], (source = Counter(4), step = 1))\"""",
                      """"reason": "Problem((first = 1, item = (counter = Counter(1), step = 2), rest = NamedTuple()))\"""",
                      """"reason": "Problem((first = 1, item = (counter = Tally(1), step = 2), rest = NamedTuple()))\"""",
                      "function swap(pair::@NamedTuple{counter::Tally,step::Int})::@NamedTuple{step::Int,counter::Tally}"])]
        for (program, added, parts) in cases
            julia_answers = mktempdir(folder -> with_server(server -> drive(ask_julia(server), folder, action -> with_server(other -> action(ask_julia(other))), program, added)))
            answers = mktempdir() do folder
                with_new_server(send -> drive(ask_new(send), folder, action -> mktempdir(second -> with_new_server(other -> action(ask_new(other)), second)), program, added), folder)
            end
            @test answers == julia_answers
            for part in [parts; "{\"passed\": 2, "; """"message": "Tally has 2 fields, it gets 1 values\""""]
                @test (part, any(answer -> contains(answer, part), answers)) == (part, true)
            end
        end
    end

    @testset "a request runs at its safety level" begin
        program = """
            function get_share(part::Int, whole::Int)
                requires(0 <= part && part <= whole)
                provides(share -> 0 <= share && share <= 100)
                if part > 40 && part < 100
                    return 500
                end
                return div(part * 100, whole)
            end
            function get_checked(part::Int, whole::Int)
                requires(whole > 0, 2)
                return div(part, whole)
            end
            function count_up(count::Int)
                return count + 1
            end
            function test_requires()
                return get_share(500, 100) == 5
            end
            function test_provides()
                return get_share(50, 100) == 50
            end
            function test_division()
                return get_share(5, 0) == 0
            end
            function test_checked()
                return get_checked(5, 0) == 0
            end
            function test_count()
                return count_up(1) == 2
            end
            """
        # The outcome of each test that did not pass, or the reason when it stopped.
        list_problems(answer) = Dict(found[1] => something(found[3], found[2])
                                     for found in eachmatch(r"\"test\": \"([^\"]+)\", \"outcome\": \"(\w+)\"(?:, \"exception\": \"[^\"]*\")?(?:, \"reason\": \"([^\"]*)\")?", answer))
        requires = "the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)`"
        division = "a division by zero, or the smallest number divided by -1"
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = program)
                @test contains(last(send("show", "main", "get_checked")), "requires(whole > 0, 2)")
                @test list_problems(last(send("test", "main"))) ==
                      Dict("test_requires()" => requires, "test_division()" => requires, "test_checked()" => "the caller broke `whole > 0` of `get_checked(Int, Int)`",
                           "test_provides()" => "`get_share(Int, Int)` broke its `0 <= share && share <= 100`, with share = 500")
                level_1 = last(send("test", "main", "--safety", "1"))
                @test list_problems(level_1) == Dict("test_requires()" => requires, "test_division()" => requires, "test_checked()" => division, "test_provides()" => "failed")
                # Only the methods with a condition and the tests compile again. Each test declares `no_outside_effect`, and only the level 2 has
                # the code of this declaration. A method without a condition and without this declaration has one code for the three levels.
                @test contains(level_1, "\"compiled\": [\"get_checked(Int, Int)\", \"get_share(Int, Int)\", \"test_checked()\", \"test_count()\", " *
                                        "\"test_division()\", \"test_provides()\", \"test_requires()\"]")
                level_0 = last(send("test", "--safety", "0", "main"))
                @test list_problems(level_0) == Dict("test_requires()" => "failed", "test_division()" => division, "test_checked()" => division, "test_provides()" => "failed")
                @test contains(level_0, "\"compiled\": [\"get_share(Int, Int)\"]")
                @test last(send("test", "main", "--safety", "3")) == "{\"error\": \"the option --safety takes the level 0, 1 or 2\"}\n"
                # `explain` runs the test again at its level.
                @test contains(last(send("explain", "main", "test_provides()", "--safety", "1")), "\"outcome\": \"failed\"")
                @test contains(last(send("explain", "main", "test_division()", "--safety", "0")), "\"expression\": \"part * 100 ÷ whole\"")
                @test contains(last(send("explain", "main", "test_division()")), "\"expression\": \"requires(0 <= part && part <= whole)\"")
                # An instance keeps its level.
                @test contains(last(send("start", "main", "first", "--safety", "0")), "\"safety\": 0")
                @test contains(last(send("evaluate", "first", "get_share(500, 100)")), "\"value\": \"500\"")
                @test contains(last(send("instances")), "\"safety\": 0")
                send("stop", "first")
            end
        end
        @test chomp(with_server(server -> ask_server(server, "test", "main", "--safety", "1").text)) == "{\"error\": \"only the server in the language takes --safety\"}"
    end

    # The groups of the methods are inputs about the whole program, so no thing holds them. A server with other settings is another compiler, which
    # checks the program again and writes a new set of answers from its things.
    @testset "a check by another compiler keeps the methods of the groups of the program" begin
        program = """
            function wrap(value::Int)
                return value + 1
            end
            function test_wrap()
                return wrap(1) == 2
            end
            """
        "The methods in the newest groups of the store of a folder. The number of a question is that of its name, times 64, and its kind."
        function read_all_methods(folder)
            database = Giulia.open_database(joinpath(folder, "store.sqlite"))
            function read_newest_lines(kind, name)
                rows = run_query!(database, """SELECT answers.text FROM states JOIN texts AS names ON names.number = states.question / 64
                    JOIN texts AS answers ON answers.number = states.answer
                    WHERE names.text = ? AND states.question % 64 = ? ORDER BY states.check_number DESC LIMIT 1""", String(name), kind)
                return isempty(rows) ? String[] : split(only(only(rows)), '\n'; keepempty = false)
            end
            try
                groups = read_newest_lines(Giulia.CompilerInJulia.ASK_METHOD_GROUPS, "module")
                return reduce(vcat, (read_newest_lines(Giulia.CompilerInJulia.ASK_GROUP_METHODS, group) for group in groups); init = String[])
            finally
                Giulia.close_database!(database)
            end
        end
        function with_settings(action, folder, settings)
            process = start_new_server(folder; seed = 1, settings)
            try
                action((arguments...; options...) -> send_command(folder, arguments...; options...))
            finally
                kill(process, Base.SIGKILL)
                wait(process)
            end
        end
        mktempdir() do folder
            with_settings(folder, "") do send
                @test first(send("set", "main"; input = program)) == 0
                @test length(read_all_methods(folder)) == 2
            end
            with_settings(folder, "copy limit=0") do send
                @test first(send("set", "main"; input = "function other(value::Int)\n    return value * 2\nend\n")) == 0
                @test length(read_all_methods(folder)) == 3
                @test length(unique(read_all_methods(folder))) == 3
            end
        end
    end

    # The list of the methods of a name is an input that a call of the name reads. A method of a struct belongs to the thing of the struct, and no
    # thing of a function name holds its list. The new set of answers must have the list, also when no function called the struct before.
    @testset "a check by another compiler keeps the methods of a struct" begin
        program = """
            struct Couple
                first::Int
            end
            function Couple(first::Int, second::Int)
                return new(first + second)
            end
            """
        caller = """
            function make_couple()
                return Couple(1, 2)
            end
            """
        for settings in ("", "copy limit=0")
            mktempdir() do folder
                with_new_server(folder; seed = 1) do send
                    @test contains(last(send("set", "main"; input = program)), "\"errors\": []")
                end
                process = start_new_server(folder; seed = 1, settings)
                try
                    answer = last(send_command(folder, "set", "main"; input = caller))
                    @test contains(answer, "\"errors\": []")
                    @test contains(answer, "{\"slot\": \"make_couple()\", \"change\": \"added\", \"version\": 1, \"result\": {\"old\": null, \"new\": \"Couple\"}")
                finally
                    kill(process, Base.SIGKILL)
                    wait(process)
                end
            end
        end
    end

    # The structs that have a field with a name are an input too. A compiler from before the open uses of fields did not give it.
    @testset "a check by another compiler finds the structs of an open use of a field again" begin
        program = """
            struct Box
                size::Int
            end
            function get_size(value)
                return value.size
            end
            function test_size()
                return get_size(Box(2)) == 2
            end
            """
        mktempdir() do folder
            with_new_server(send -> (@test first(send("set", "main"; input = program)) == 0), folder)
            database = Giulia.open_database(joinpath(folder, "store.sqlite"))
            try
                run_query!(database, "DELETE FROM states WHERE question % 64 = ?", Giulia.CompilerInJulia.ASK_FIELD_STRUCTS)
            finally
                Giulia.close_database!(database)
            end
            process = start_new_server(folder; seed = 1, settings = "copy limit=0")
            try
                answer = last(send_command(folder, "set", "main"; input = "function other()\n    return 1\nend"))
                @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 1, \"problems\": [], \"blocked\": []")
            finally
                kill(process, Base.SIGKILL)
                wait(process)
            end
        end
    end

    # An older version of Giulia could store a program with one field in two structs. A test of it read the field of one struct with the type of the other one, so its
    # run could end with signal 11.
    @testset "a stored program with one field in two structs has errors, runs no test, and one definition repairs it" begin
        make_struct(name, type) = "struct $name\n    size::$type\nend"
        reader = "function count_size(value)\n    return ncodeunits(value.size)\nend\nfunction test_size()\n    return count_size(Bag(\"abc\")) == 3\nend"
        errors = r"\{\"slot\": \"(Bag|Box)\", \"line\": 2, \"message\": \"size is a field of (Bag|Box) too; define (Bag|Box) or (Bag|Box) again, and it gets a field of its own\"\}"
        list_structs(answer) = sort!([found.captures for found in eachmatch(errors, answer)])
        expected = [["Bag", "Box", "Bag", "Box"], ["Box", "Bag", "Box", "Bag"]]
        mktempdir() do folder
            files = joinpath(folder, "files")
            mkdir(files), git(files, "init", "-q", "-b", "main")
            with_new_server(folder; seed = 1) do send
                ask(arguments...; input = "") = remove_versions(last(send(arguments...; input)))
                ask("set", "main"; input = join((make_struct("Box", "Int"), make_struct("Bag", "String"), reader), "\n")), ask("save", "main", files)
                path = joinpath(files, "main.gl")
                box_field, bag_field = (found.match for found in eachmatch(r"\bsize[₀-₉]+(?=::)", read(path, String)))
                write(path, replace(read(path, String), bag_field => box_field))
                # No definition has the old field of `Bag` now, so it has no line in the file `numbers`.
                number, numbers = map(digit -> '0' + (digit - '₀'), match(r"[₀-₉]+", bag_field).match), joinpath(files, "numbers")
                write(numbers, join(line for line in eachline(numbers; keep = true) if !startswith(line, "$number "))), write_hash(files), commit_folder(files)
                @test list_structs(ask("load", files, "again")) == expected
                @test startswith(ask("test", "again", "--safety", "2"), "{\"passed\": 0, \"problems\": [], \"blocked\": [{\"test\": \"test_size()\"")
            end
            # A check by another compiler finds the two structs again.
            database = Giulia.open_database(joinpath(folder, "store.sqlite"))
            try
                run_query!(database, "DELETE FROM states WHERE question % 64 = ?", Giulia.CompilerInJulia.ASK_SHARED_FIELDS)
            finally
                Giulia.close_database!(database)
            end
            with_new_server(folder; seed = 1, settings = "copy limit=0") do send
                @test list_structs(last(send("set", "again"; input = "function other()\n    return 1\nend"))) == expected
                answer = last(send("set", "again"; input = make_struct("Bag", "String")))
                @test isempty(list_structs(answer)) && contains(answer, "\"errors\": [") && contains(last(send("show", "again")), make_struct("Bag", "String"))
            end
        end
    end

    @testset "save writes only what changed, and keeps the work of a person" begin
        mktempdir() do folder
            with_new_server(folder) do send
                mktempdir() do files
                    save() = replace(last(send("save", "main", files)), files => "<folder>")
                    send("set", "main"; input = EXAMPLE)
                    send("set", "main", "model/other.gl"; input = "const OTHER = 1")
                    @test save() == "{\"program\": 3, \"written\": [\"hash\", \"main.gl\", \"model/other.gl\", \"numbers\"], \"deleted\": []}\n"
                    @test save() == "{\"program\": 3, \"written\": [], \"deleted\": []}\n"
                    @test Giulia.read_folder(files)[Giulia.HASH_FILE][1:64] ==
                          read(setenv(`sh -c "sha256sum model/*.gl *.gl numbers | sort -k 2 | sha256sum"`, "LC_ALL" => "C", "PATH" => ENV["PATH"]; dir = files), String)[1:64]
                    send("move", "main", "OTHER", "main.gl")
                    send("delete", "main", "model/other.gl")
                    @test save() == "{\"program\": 5, \"written\": [\"hash\", \"main.gl\", \"numbers\"], \"deleted\": [\"model/other.gl\"]}\n"
                    @test !isdir(joinpath(files, "model"))
                    path = joinpath(files, "main.gl")
                    text = read(path, String)
                    write(path, "# mine\n" * text)
                    write(joinpath(files, "new.gl"), "")
                    send("set", "main"; input = "const OTHER = 2")
                    @test save() == string("{\"error\": \"the files in <folder> changed after the last `giulia save`: main.gl, new.gl; take the change back with git, ",
                                           "or bring it into a branch with `giulia set`\"}\n")
                    @test read(path, String) == "# mine\n" * text
                    write(joinpath(files, Giulia.HASH_FILE), Giulia.UNFINISHED_HASH)
                    @test save() == "{\"program\": 6, \"written\": [\"hash\", \"main.gl\"], \"deleted\": [\"new.gl\"]}\n"
                    # A save that ended after it opened the file `hash` and before it wrote the text leaves an empty file.
                    write(joinpath(files, Giulia.HASH_FILE), ""), write(path, "")
                    @test save() == "{\"program\": 6, \"written\": [\"hash\", \"main.gl\"], \"deleted\": []}\n"
                    rm(joinpath(files, Giulia.HASH_FILE))
                    @test save() == "{\"error\": \"no `giulia save` wrote the files in <folder>: main.gl, numbers; use a folder without such files\"}\n"
                    @test startswith(last(send("save", "main", joinpath(path, "sub"))), "{\"error\": \"the folder $path/sub can not have the files: ")
                end
            end
        end
    end

    @testset "load brings the programs of a git repository into another store" begin
        with_new_stores(2) do folder, (one, other)
            save(message = "edit") = (ask_text(one, "save", "main", folder); commit_folder(folder, message))
            ask_text(one, "set", "main"; input = EXAMPLE), ask_text(one, "set", "main", "model/other.gl"; input = "# Others.\n\n# One.\nconst OTHER = 1")
            first = save()
            @test replace(ask_text(other, "load", folder, "main"), r"\"errors\": \[.*\]" => "…") == """{"branch": "main", "program": 2, "commits": 1, …, "blocked_count": 0}\n"""
            @test has_same_main(one, other)
            # Each later commit is one edit. A branch that does not exist is made, and a commit can have a name.
            ask_text(one, "set", "main"; input = "const OTHER = 2"), save()
            ask_text(one, "rename", "main", "State", "Body"), save("rename")
            @test contains(ask_text(other, "load", folder, "main"), "\"program\": 4, \"commits\": 2")
            @test has_same_main(one, other)
            @test contains(ask_text(other, "load", folder, "old", first), "\"branch\": \"old\", \"program\": 2, \"commits\": 0") && contains(ask_text(other, "show", "old"), "State")
            @test contains(ask_text(other, "load", folder, "old", "HEAD~1"), "\"program\": 3, \"commits\": 0")
            # A commit that the program has already changes nothing.
            @test contains(ask_text(other, "load", folder, "main", "HEAD~2"), "\"program\": 4, \"commits\": 0")
            # Git takes an edit back. Its program has the files of an old one, and it was made from the new one.
            git(folder, "revert", "--no-edit", "HEAD")
            @test contains(ask_text(other, "load", folder, "main"), "\"program\": 5, \"commits\": 1") && contains(ask_text(other, "show", "main"), "State")
        end
        # One side gives `wrap` another name, and the other side writes a new call of it, in another file.
        with_new_stores(2) do folder, (one, other)
            ask_text(one, "set", "main", "a.gl"; input = "function wrap(x::Int)\n return rem(x, 100)\nend"), ask_text(one, "set", "main", "b.gl"; input = "function use()\n return wrap(5)\nend")
            ask_text(one, "save", "main", folder), commit_folder(folder), ask_text(other, "load", folder, "main")
            git(folder, "checkout", "-q", "-b", "other")
            ask_text(one, "rename", "main", "wrap", "turn"), ask_text(other, "set", "main", "c.gl"; input = "function use_again()\n return wrap(7)\nend")
            ask_text(other, "save", "main", folder), commit_folder(folder), git(folder, "checkout", "-q", "main")
            ask_text(one, "save", "main", folder), commit_folder(folder)
            @test contains(git(folder, "merge", "other"; is_refused = true), "conflict in $(Giulia.HASH_FILE)")
            @test ask_text(one, "load", folder, "theirs", "MERGE_HEAD") == make_load_answer(5, 2; branch = "theirs")
            @test ask_text(one, "load", folder, "main", "MERGE_HEAD") == string("{\"error\": \"the branch main has edits that the commit does not have; load the commit into another ",
                                                                         "branch, and bring the two together with `giulia merge`\"}\n")
            ask_text(one, "merge", "theirs", "main")
            @test contains(ask_text(one, "show", "main", "use_again"), "turn(7)")
            ask_text(one, "save", "main", folder), commit_folder(folder, "merge")
            @test contains(ask_text(other, "load", folder, "main"), "\"commits\": 3") && has_same_main(one, other)
            @test ask_text(one, "load", folder, "main") == make_load_answer(6, 2)
        end
        # The things of the second parent of a merge of git keep their places.
        with_new_stores(2) do folder, (one, other)
            ask_text(one, "set", "main"; input = "const A = 1\nconst E = 1"), ask_text(one, "save", "main", folder), commit_folder(folder), ask_text(other, "load", folder, "main")
            git(folder, "checkout", "-q", "-b", "other"), ask_text(other, "set", "main", "other.gl"; input = "struct P\n x::Int\nend"), ask_text(other, "move", "main", "A", "other.gl")
            ask_text(other, "save", "main", folder), commit_folder(folder), git(folder, "checkout", "-q", "main")
            ask_text(one, "set", "main"; input = "const B = 1\nconst C = 1\nconst D = 1"), ask_text(one, "save", "main", folder), commit_folder(folder)
            ask_text(one, "load", folder, "theirs", "other"), ask_text(one, "merge", "theirs", "main")
            git(folder, "merge", "other"; is_refused = true), ask_text(one, "save", "main", folder), commit_folder(folder, "merge")
            ask_text(other, "load", folder, "merged")
            answer = ask_text(other, "merge", "merged", "main")
            @test contains(answer, "\"change\": \"renumbered\"") && !contains(answer, "moved") && has_same_main(one, other)
        end
    end

    @testset "load refuses files that are no program, and skips them in an older commit" begin
        with_new_stores(2) do folder, (one, other)
            function refuse(arguments...)
                answer = other("load", arguments...)
                return answer[1] == 0 ? "good: $(answer[2])" : replace(answer[2], folder => "<folder>", r"\b[0-9a-f]{40}\b" => "<commit>")
            end
            mktempdir(path -> (@test contains(refuse(path, "main"), "not a git repository")))
            @test contains(refuse(joinpath(folder, "none"), "main"), "No such file or directory")
            @test refuse(folder, "main") == "{\"error\": \"git says about <folder>: \"}\n" && contains(refuse(folder, "main", "-x"), "-x is no name of a commit")
            write(joinpath(folder, "README.md"), "#"), commit_folder(folder)
            @test refuse(folder, "main") == "{\"error\": \"the commit HEAD has no program in <folder>: the file `hash` is missing\"}\n"
            ask_text(one, "set", "main"; input = "const A = 1"), ask_text(one, "save", "main", folder), commit_folder(folder)
            # A person changed a file. The next save takes this back, so the commits behind it are good.
            path = joinpath(folder, "main.gl")
            text = read(path, String)
            write(path, replace(text, "1" => "2"))
            bad = commit_folder(folder)
            @test refuse(folder, "main") == string("{\"error\": \"the files of the commit <commit> do not fit to its file `hash`; only `giulia save` writes files that a program can ",
                                                   "come from\"}\n")
            write(path, text), ask_text(one, "set", "main"; input = "const B = 1"), ask_text(one, "save", "main", folder), commit_folder(folder)
            @test ask_text(other, "load", folder, "main") == string("""{"branch": "main", "program": 3, "commits": 4, "errors": [], "blocked_count": 0, "skipped": [{"commit": "$bad", """,
                "\"error\": \"the files of the commit $bad do not fit to its file `hash`; only `giulia save` writes files that a program can come from\"}]}\n")
            @test has_same_main(one, other)
            # Files with the right hash that fit to no program.
            for (name, old, new, fault) in (("main.gl", "B", "B₁", "main.gl has a definition of"), ("main.gl", "const B", "const B + ", "main.gl, line 2: "),
                                            ("numbers", "\n", "x\n", "numbers has a wrong line: "), ("numbers", r"^\d+"m => "7", "", "numbers has a wrong line: "),
                                            ("main.gl", " = 1", "  =  1", "another program would come from main.gl"))
                path = joinpath(folder, name)
                text = read(path, String)
                write(path, old isa Pair ? replace(text, old) : replace(text, old => new)), write_hash(folder), commit_folder(folder)
                @test contains(refuse(folder, "main"), fault)
                git(folder, "reset", "-q", "--hard", "HEAD~1")
            end
            @test ask_text(other, "load", folder, "main") == make_load_answer(3, 0)
            # The program files of a folder in the repository. The five commits are new for it, and only the last one has a program there.
            ask_text(one, "save", "main", joinpath(folder, "one")), commit_folder(folder)
            @test ask_text(other, "load", joinpath(folder, "one"), "one") == make_load_answer(3, 5; branch = "one")
        end
    end
    @testset "collect deletes what no branch and no save needs" begin
        mktempdir() do folder
            with_new_server(folder) do send
                ask(arguments...; input = "") = chomp(ask_text(send, arguments...; input))
                set_wrap(branch, limit) = (ask("set", branch; input = "function wrap(x::Int)\n return x - $limit\nend"); ask("test", branch))
                ask("set", "main"; input = EXAMPLE), ask("test", "main")
                first_size = filesize(get_code_path(folder))
                foreach(limit -> set_wrap("main", limit), 1:5)
                # The program of `main` stays, with a group, a struct, 7 functions with a method each, and 4 results. The functions that are copied into others
                # give more blocks of code.
                @test ask("collect") == """{"deleted": {"programs": 6, "contents": 5, "code": 15, "results": 15}, "kept": {"programs": 1, "contents": 16, "code": 8, "results": 4}}"""
                @test ask("collect") == """{"deleted": {"programs": 0, "contents": 0, "code": 0, "results": 0}, "kept": {"programs": 1, "contents": 16, "code": 8, "results": 4}}"""
                text = ask("show", "main")
                # Each collect that deletes a block writes the blocks that stay into a new code file, so the file stays small.
                foreach(limit -> (set_wrap("main", limit); ask("collect")), 6:30)
                @test filesize(get_code_path(folder)) < 2first_size
                @test isempty(find_block_faults(folder))
                # A merge needs the program from which two branches started. It goes when the branches need it no more.
                ask("branch", "agent-a", "main"), ask("branch", "agent-b", "main")
                set_wrap("agent-a", 40), set_wrap("agent-b", 50), set_wrap("agent-b", 60)
                ask("set", "main"; input = "function unused()\n return 1\nend")
                @test contains(ask("collect"), """"kept": {"programs": 4, """)
                @test contains(ask("merge", "agent-a", "main"), "wrap(Int)")
                @test contains(ask("merge", "agent-b", "main"), """"conflicts": [{"slot": "wrap(Int)",""")
                @test ask("delete-branch", "agent-b") == """{"deleted": "agent-b"}"""
                @test contains(ask("collect"), """"kept": {"programs": 2, """)                             # `main`, and `agent-a` before it
                ask("delete-branch", "agent-a")
                @test contains(ask("collect"), """"kept": {"programs": 1, """)
                # The program that stays has its whole text, and its tests run again with the code that stays.
                without_number(text) = replace(text, r"^# program \d+" => "# program")
                @test without_number(ask("show", "main")) == without_number(replace(text, "x - 5\n" => "x - 40\n")) * "\n\nfunction unused()\n    return 1\nend"
                @test contains(ask("test", "main"), """"compiled": [], "ran": []""")
                @test isempty(find_block_faults(folder))
                # A branch that went away leaves no row of its things and questions.
                tables = ("users", "places", "readers")
                ask("collect")
                counts = read_row_counts(folder, tables)
                ask("branch", "temp", "main")
                ask("set", "temp"; input = "function gone_a()\n return 1\nend\nfunction gone_b()\n return gone_a()\nend\nfunction test_gone()\n return gone_b() == 1\nend")
                @test all(read_row_counts(folder, tables) .> counts)
                ask("delete-branch", "temp")
                ask("collect")
                @test read_row_counts(folder, tables) == counts
            end
        end
    end

    @testset "a program that runs keeps its code file until it takes a new program" begin
        mktempdir() do folder
            read_message(process) = (while is_state((line = readline(process);)) end; line)
            deletes_code(answer) = contains(answer, r"\"deleted\": \{[^}]*\"code\": [1-9]")
            with_new_server(folder) do send
                send("set", "main"; input = EXAMPLE)
                send("branch", "other", "main")
                process = open(pipeline(`$(joinpath(folder, "giulia")) run main 10`; stderr = devnull))
                @test endswith(readline(process), """"changed": ["advance(State)", "make_state()", "wrap(Int)"]}""")
                @test [readline(process) for _ in 0:3] == ["{\"step\": $step, \"state\": {\"position\": $(2step), \"speed\": 2}}" for step in 0:3]
                # The code of `other` goes away, so collect writes a new code file. The run holds the old one.
                send("set", "other"; input = replace(EXAMPLE, "< 100" => "< 50"))
                send("delete-branch", "other")
                @test deletes_code(last(send("collect")))
                @test list_code_files(folder) == ["code-1", "code-2"]
                # A new program brings the whole table of the new file. Its line names only the functions whose code changed.
                send("set", "main"; input = replace(EXAMPLE, "< 100" => "< 60"))
                @test endswith(read_message(process), """"changed": ["advance(State)", "wrap(Int)"]}""")
                @test all(is_state, [readline(process) for _ in 1:5])
                @test deletes_code(last(send("collect")))
                @test list_code_files(folder) == ["code-2", "code-3"]
                kill(process)
                wait(process)
                # The request of the run ends a short time after the run, and then it lets the file go.
                timedwait(() -> !has_file_lock(joinpath(folder, "code-2")), 10)
                @test !deletes_code(last(send("collect")))
                @test list_code_files(folder) == ["code-3"]
                @test isempty(find_block_faults(folder))
            end
        end
    end

    @testset "requests that run tests give good answers while other requests collect" begin
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = EXAMPLE)
                # One agent edits and collects, so each collect deletes the code of the program before. Three agents test at the same time.
                answers = Tuple{Int,String}[]
                @sync begin
                    @async for limit in 1:20
                        push!(answers, send("set", "main"; input = "function wrap(x::Int)\n return x - $limit\nend"), send("collect"))
                    end
                    foreach(_ -> @async(foreach(_ -> push!(answers, send("test", "main")), 1:15)), 1:3)
                end
                @test length(answers) == 85 && filter(answer -> startswith(last(answer), "{\"error\""), answers) == []
                # The last collect deletes each older code file, because no request holds one now.
                @test first(send("collect")) == 0
                @test isempty(find_block_faults(folder))
                @test length(list_code_files(folder)) == 1
            end
        end
    end

    # Both servers make the answer of a request that changes a branch before they store the change. Here the text of the stored answer about `bad` is
    # shorter than it says, so each answer about the errors of the program has a fault. The check of an edit elsewhere does not read this text.
    @testset "a fault in the answer of a request changes no branch" begin
        make_good(value) = "function good()\n    return $value\nend\n"
        "Replace a part of the stored answer about `bad`."
        function change_answer!(folder, change)
            database = Giulia.open_database(joinpath(folder, "store.sqlite"))
            try
                run_query!(database, "UPDATE texts SET text = replace(text, ?, ?) WHERE number IN (SELECT answer FROM states WHERE question % 64 = ?)", change...,
                           Giulia.CompilerInJulia.ASK_FUNCTION)
            finally
                Giulia.close_database!(database)
            end
        end
        mktempdir() do folder
            files = mkdir(joinpath(folder, "files"))
            git(files, "init", "-q", "-b", "main")
            read_branches(send) = [last(send("show", branch, "good")) for branch in ("main", "newer", "other")]
            with_new_server(folder) do send
                @test first(send("set", "main"; input = "function bad()\n    return nothing_here()\nend\n" * make_good(1))) == 0
                send("branch", "newer", "main"), send("branch", "other", "main")
                @test first(send("set", "newer"; input = make_good(2))) == 0
                @test first(send("set", "other"; input = "const LIMIT = 3\n")) == 0
                send("save", "newer", files), commit_folder(files)
            end
            message = "there is no function or struct nothing_here"
            change = "$(length(message)):$message" => "$(length(message)):there"
            change_answer!(folder, change)
            requests = [(["set", "main", "--from", "2"], make_good(3)), (["merge", "newer", "main"], ""), (["merge", "newer", "other", "--only", "good"], ""),
                        (["merge", "newer", "other"], ""), (["load", files, "main"], "")]
            with_new_server(folder) do send
                branches, programs = read_branches(send), read_row_counts(folder, ["programs"])
                for (arguments, input) in requests
                    code, answer = send_request(folder, arguments, input)
                    @test code == 1 && startswith(answer, "{\"error\": \"a fault in the server: ")
                    @test read_branches(send) == branches && read_row_counts(folder, ["programs"]) == programs
                end
            end
            change_answer!(folder, reverse(change))
            with_new_server(folder) do send
                @test all(((arguments, input),) -> first(send(arguments...; input)) == 0, requests[2:4])
            end
        end
    end

    # LLVM can not read the stored text of a function here, so this function gets no machine code.
    @testset "a function without machine code takes the result only from the tests that reach it" begin
        mktempdir() do folder
            settings = "copy limit=0"                                                          # each function has code of its own
            bad_names = ["get_bad", "get_worse"]
            input = """
                function get_bad()
                    return 77001
                end
                function get_worse()
                    return 77002
                end
                function get_good()
                    return 1
                end
                function use_bad()
                    return get_bad() + get_good()
                end
                function test_bad()
                    return use_bad() == 77002
                end
                function test_worse()
                    return get_worse() == 77002
                end
                function test_both()
                    return get_bad() < get_worse()
                end
                function test_good()
                    return get_good() == 1
                end
                function test_failed()
                    return get_good() == 2
                end
                """
            "Change the stored text for LLVM of the two functions, and delete all machine code."
            function change_code!(changes...)
                for (before, after) in changes
                    run_store_query(folder, "UPDATE texts SET text = replace(text, ?, ?) WHERE number IN (SELECT answer FROM states WHERE question % 64 = ?)", before, after,
                                    Giulia.CompilerInJulia.ASK_CODE)
                end
                run_store_query(folder, "DELETE FROM code")
            end
            count_blocks() = only(only(run_store_query(folder, "SELECT COUNT(*) FROM code")))
            good_count = with_new_server(folder; settings) do send
                @test contains(last(send("set", "main"; input)), "\"passed\": 4, \"problems\": [{\"test\": \"test_failed()\"")
                count_blocks()
            end
            change_code!("i64 77001" => "i64 7700x", "i64 77002" => "i64 7700y")
            with_new_server(folder; settings) do send
                code, text = send("test", "main", "--again")
                answer = read_json_answer((code, text))
                @test code == 1 && startswith(text, "{\"error\": \"a fault in the server: the machine code of get_")
                @test contains(answer["error"], r"^a fault in the server: the machine code of get_(bad|worse)\(\): .*LLVM: .*; the machine code of 1 more could not be made$"s)
                @test answer["passed"] == 1 && [problem["test"] for problem in answer["problems"]] == ["test_failed()"] && answer["ran"] == ["test_failed()", "test_good()"]
                @test [(entry["test"], entry["error_in"]) for entry in answer["blocked"]] in
                      [[("test_bad()", "get_bad()"), ("test_both()", name), ("test_worse()", "get_worse()")] for name in ("get_bad()", "get_worse()")]
                @test isempty(intersect(answer["compiled"], ["get_bad()", "get_worse()"])) && "use_bad()" in answer["compiled"]
                # The good code stays, so the next run makes no code.
                @test count_blocks() == good_count - 2 && ask_json(send, "test", "main", "--again")["compiled"] == []
                # A branch takes no edit when a test has no result.
                @test first(send("branch-settings", "main", "tests=no-worse")) == 0
                code, text = send("set", "main"; input = "function test_other()\n    return get_worse() > 1\nend")
                @test code == 1 && contains(text, "\"setting\": \"tests=no-worse\", \"tests\": [\"test_other()\"]") && contains(text, "the machine code of get_worse(): ")
            end
            change_code!("i64 7700x" => "i64 77001", "i64 7700y" => "i64 77002")
            with_new_server(folder; settings) do send
                @test contains(last(send("test", "main")), "{\"passed\": 4, \"problems\": [{\"test\": \"test_failed()\"")
            end
        end
    end

    # A constant that the code can change needs memory that is no part of the code. No program gives such a text for LLVM, so the test writes it into the store.
    @testset "the answer about a function that can have no machine code names no fault in the server" begin
        mktempdir() do folder
            settings = "copy limit=0"
            input = """
                function get_word()
                    return "planted"
                end
                function count_letters()
                    return ncodeunits(get_word())
                end
                function test_letters()
                    return count_letters() == 7
                end
                function test_good()
                    return 1 + 1 == 2
                end
                """
            with_new_server(folder; settings) do send
                @test contains(last(send("set", "main"; input)), "\"passed\": 2, \"problems\": []")
            end
            constant = "private unnamed_addr constant"
            run_store_query(folder, "UPDATE texts SET text = replace(text, ?, ?) WHERE text LIKE '%planted%' AND number IN (SELECT answer FROM states WHERE question % 64 = ?)", constant,
                            rpad("dso_local global", length(constant)), Giulia.CompilerInJulia.ASK_CODE)
            run_store_query(folder, "DELETE FROM code")
            with_new_server(folder; settings) do send
                reason = "Giulia can not make the machine code of get_word(): LLVM needs the section .data for it, which Giulia does not take"
                code, text = send("test", "main", "--again")
                answer = read_json_answer((code, text))
                @test (code, answer["error"], answer["passed"]) == (1, reason, 1)
                @test [(entry["test"], entry["error_in"]) for entry in answer["blocked"]] == [("test_letters()", "get_word()")]
                code, text = send("build", "main", "count_letters()", joinpath(folder, "count-letters"))
                @test code == 1 && contains(text, reason) && !contains(text, "a fault in the server")
            end
        end
    end

    # No known program gives a text that LLVM refuses, so the test writes one into the store.
    @testset "each command that needs the machine code of a function names the function as the program writes it" begin
        mktempdir() do folder
            settings = "copy limit=0"
            make_changed(supertype, number, last) = """
                struct State$supertype
                    position::Int
                end
                function (state::State)(value::Int)
                    return value + $number
                end
                function get_last()
                    return $last
                end
                """
            input = """
                abstract type Shape end
                $(make_changed(" <: Shape", 77001, 5))
                function make_state()
                    return State(0)
                end
                function advance(state::State)
                    return State(state.position + 77002)
                end
                function test_advance()
                    return advance(make_state()).position + get_last() == 77007
                end
                """
            # Break the texts for LLVM with a number, and forget all machine code.
            function break_texts(number)
                run_store_query(folder, "UPDATE texts SET text = replace(text, ?, ?) WHERE number IN (SELECT answer FROM states WHERE question % 64 = ?)", "$number", "$(number ÷ 10)x",
                                Giulia.CompilerInJulia.ASK_CODE)
                run_store_query(folder, "DELETE FROM code")
            end
            # The answer of a command that fails, up to the message of LLVM.
            function find_reason(send, command...)
                code, text = send(command...)
                return (code, first(split(get(read_json_answer((code, text)), "error", text), " LLVM: ")))
            end
            make_expected(name) = (1, "a fault in the server: the machine code of $name:")
            with_new_server(folder; settings) do send
                @test first(send("set", "main"; input)) == 0
                @test first(send("start", "main", "a")) == 0
                @test first(send("evaluate", "a", "state = State(4)")) == 0
                @test first(send("set", "main"; input = make_changed("", 77003, 6))) == 0
                # A program that runs asks for its code again after each edit of its branch.
                @testset "an update of `run`" begin
                    process = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) run main 10`); stderr = devnull))
                    try
                        with_time_limit(process, 30) do
                            @test startswith(readline(process), "{\"program\"") && is_state(readline(process))
                            break_texts(77002)
                            send("set", "main"; input = "const OTHER = 1")
                            line = readline(process)
                            while is_state(line)
                                line = readline(process)
                            end
                            @test contains(line, "\"refused\": \"$(last(make_expected("advance(State)")))")
                        end
                    finally
                        kill(process, Base.SIGKILL)
                        wait(process)
                    end
                end
                # An update of an instance needs the code of the program of the instance and that of the newest one: the description of a type names the methods of its call.
                @testset "`update`, and the fault is in the program with $number" for number in (77001, 77003)
                    break_texts(number)
                    @test find_reason(send, "update", "a") == make_expected("(::State)(Int)")
                end
            end
            with_new_server(folder; settings) do send
                @test first(send("start", "main", "b")) == 0
                commands = (("run", "main", "200"), ("profile", "main", "test_advance()"), ("explain", "main", "test_advance()"), ("evaluate", "b", "advance(State(1))"))
                @testset "`$(first(command))`" for command in commands
                    @test find_reason(send, command...) == make_expected("advance(State)")
                end
            end
        end
    end

    # The compile processes take the functions from one list, so with more than one process nobody knows which one makes a function.
    @testset "the machine code and the fault of a request do not depend on the count of the compile processes" begin
        count, bad = 40, [7, 8, 23, 40]
        # The texts have different lengths, and many functions have the same length.
        make_function(index) = "function get_$index()\n    return $(77000 + index)$(repeat(" + get_one()", index % 7))\nend\n"
        make_test(index) = "function test_$index()\n    return get_$index() == $(77000 + index + index % 7)\nend\n"
        input = "function get_one()\n    return 1\nend\n" * join(make_function.(1:count)) * join(make_test.(1:count))
        function run_with(has_one_processor)
            mktempdir() do folder
                options = (; settings = "copy limit=0", seed = 1, has_one_processor)
                first_answer = with_new_server(send -> send("set", "main"; input), folder; options...)
                code = read(joinpath(folder, "code-1"))
                for index in bad
                    run_store_query(folder, "UPDATE texts SET text = replace(text, ?, ?) WHERE number IN (SELECT answer FROM states WHERE question % 64 = ?)", "i64 $(77000 + index)",
                                    "i64 $(77000 + index)x", Giulia.CompilerInJulia.ASK_CODE)
                end
                run_store_query(folder, "DELETE FROM code")
                second_answer = with_new_server(send -> send("test", "main", "--again"), folder; options...)
                return (first_answer, code, second_answer, read(joinpath(folder, "code-1")))
            end
        end
        one, many = run_with(true), run_with(false)
        @test contains(last(one[1]), "\"passed\": $count, \"problems\": []")
        answer = read_json_answer(one[3])
        @test contains(answer["error"], r"^a fault in the server: the machine code of get_7\(\): .*LLVM: .*; the machine code of 3 more could not be made$"s)
        @test answer["passed"] == count - length(bad) && Set(entry["error_in"] for entry in answer["blocked"]) == Set("get_$index()" for index in bad)
        @test one == many
    end

    @testset "a process of the server that gets SIGKILL stops only its own work" begin
        mktempdir() do folder
            # With more compile processes, the others take the functions of the one that ends, so no function stays without machine code.
            server = start_new_server(folder; has_one_processor = true)
            try
                send(arguments...; input = "") = send_command(folder, arguments...; input)
                root = getpid(server)
                keeper = only(list_process_tree(root)).id
                @test first(send("set", "main"; input = make_fault_program(1))) == 0
                mark = Ref(1)
                start_set(value) = @async send_request(folder, ["set", "main", "--from", match(r"^# program (\d+)", last(send("show", "main")))[1]], make_fault_program(value))
                # Edit with a new mark, and kill a process. When the process ended before the kill, or the kill hit another process, edit again.
                function set_until(is_target, is_hit)
                    for _ in 1:20
                        mark[] += 1
                        request = start_set(mark[])
                        kill_first_process(is_target, root, request)
                        answer = fetch(request)
                        is_hit(answer) && return answer
                    end
                    return (0, "")
                end
                # A compile process: the edit is in the store, its answer names the function, and the next test compiles it again. The process of the tests
                # is a copy of the server too, until it starts `run-tests`.
                code, answer = set_until(process -> process.depth == 3, ((code, answer),) -> contains(answer, "the machine code of "))
                @test code == 0 && contains(answer, "\"tests\": {\"error\": \"a fault in the server: the machine code of ") &&
                      contains(answer, "the process ended with the signal 9")
                @test read_marks(folder) == [mark[], mark[]]
                @test first(send("test", "main")) == 0
                # The process that runs the tests.
                code, answer = set_until(process -> contains(process.command, "run-tests"), ((code, answer),) -> contains(answer, "the run process stopped"))
                @test code == 0 && contains(answer, "\"tests\": {\"error\": \"a fault in the server: the run process stopped with the signal 9")
                @test first(send("test", "main")) == 0
                # A request, or its copy for the tests, while it writes into the store. The store has each edit whole, or nothing of it. A write is short, so
                # each kind has some tries.
                hits = Dict((:set, 1) => 0, (:collect, 1) => 0, (:set, 2) => 0)
                for (kind, depth) in ((:set, 1), (:collect, 1), (:set, 2))
                    # Under a high load, the test process often looks too late at a write, so the first hit of a kind has a bound of time and not of tries.
                    tries, start = 0, time()
                    while hits[(kind, depth)] < 3 && (tries < 40 || hits[(kind, depth)] == 0 && time() - start < 120)
                        tries += 1
                        mark[] += 1
                        old_mark = only(unique(read_marks(folder)))
                        request = kind == :collect ? @async(send_request(folder, ["collect"])) : start_set(mark[])
                        killed = kill_first_writer(folder, depth, root, request)
                        code, answer = fetch(request)
                        marks = read_marks(folder)
                        @test length(unique(marks)) == 1 && only(unique(marks)) in (old_mark, mark[])
                        if killed === nothing
                            @test code == 0
                        elseif depth == 1
                            hits[(kind, depth)] += 1
                            @test (code, answer) == (1, "{\"error\": \"a fault in the server: the process of the request ended with the signal 9\"}\n")
                        else
                            hits[(kind, depth)] += 1
                            @test code == 0 && contains(answer, "\"tests\": {\"error\": \"a fault in the server: the process of the tests ended with the signal 9\"}")
                        end
                    end
                end
                @test all(>(0), values(hits))
                @test first(send("test", "main")) == 0
                @test first(send("collect")) == 0
                @test length(list_code_files(folder)) == 1 && isempty(find_block_faults(folder))
                # The copy that makes the message of a run: the run gets a refusal, and takes the next program.
                run = open(pipeline(`$(joinpath(folder, "giulia")) run main 10`; stderr = devnull))
                @test endswith(readline(run), """"changed": ["advance(State)", "make_state()", "wrap(Int)"]}""")
                list_requests() = filter(process -> process.depth == 1 && process.id != keeper && process.name != "holder", list_process_tree(root))
                # The process of a request that answered can still be there for a short time.
                timedwait(() -> length(list_requests()) == 1, 10)
                runner = only(list_requests()).id
                read_message(process) = (while is_state((line = readline(process);)) end; line)
                refusal = "\"refused\": \"a fault in the server: the process of the update ended with the signal 9\"}"
                code, answer = set_until(process -> process.parent == runner, _ -> endswith(read_message(run), refusal))
                @test code == 0 && answer != ""
                mark[] += 1
                request = start_set(mark[])
                @test endswith(read_message(run), """"changed": []}""") && first(fetch(request)) == 0
                # The request of the run. Its program prints the fault in the place of the next message.
                ccall(:kill, Cint, (Cint, Cint), runner, 9)
                @test read_message(run) == "{\"error\": \"a fault in the server: the process of the request ended with the signal 9\"}"
                wait(run)
                @test run.exitcode == 1
                # The keeper. Without it, the last request that closes the store writes the log of SQLite into it.
                ccall(:kill, Cint, (Cint, Cint), keeper, 9)
                @test first(send("set", "main"; input = make_fault_program(0))) == 0
                @test read_marks(folder) == [0, 0]
                @test first(send("collect")) == 0
                @test length(list_code_files(folder)) == 1 && isempty(find_block_faults(folder))
            finally
                kill(server, Base.SIGKILL)
                wait(server)
            end
        end
    end

    @testset "a copy of load that gets SIGKILL stops the load, and the store keeps each program whole" begin
        with_new_stores(1) do files, (one,)
            mktempdir() do folder
                server = start_new_server(folder)
                try
                    other(arguments...; input = "") = send_command(folder, arguments...; input)
                    # 300 functions make the write of a commit long enough to find it. Only the copy for a commit writes into the store in this load.
                    make_program(value) = join("function work_$index(x::Int)\n    return x + $(index == 1 ? value : index)\nend\n" for index in 1:300)
                    fault = r"^\{\"error\": \"a fault in the server: the process of the commit [0-9a-f]{40} ended with the signal 9\"\}\n$"
                    # A kill that came too late leaves the commits loaded, so each try has a new commit.
                    answer = (0, "")
                    for value in 1:20
                        ask_text(one, "set", "main"; input = make_program(value)), ask_text(one, "save", "main", files), commit_folder(files)
                        request = @async send_request(folder, ["load", files, "main"])
                        kill_first_writer(folder, 2, getpid(server), request)
                        answer = fetch(request)
                        occursin(fault, last(answer)) && break
                    end
                    @test occursin(fault, last(answer))
                    @test first(other("load", files, "main")) == 0
                    @test has_same_main(one, other)
                finally
                    kill(server, Base.SIGKILL)
                    wait(server)
                end
            end
        end
    end
end
