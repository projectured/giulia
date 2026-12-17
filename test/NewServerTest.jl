load_helpers("NewServerUse")

@testset "the server in the language" begin
    @testset "a wrong command gives the help" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test send("tset", "main") == (1, Giulia.USAGE)
                # Many agents ask at the same time, and some leave before the answer.
                answers = asyncmap(_ -> send("what"), 1:200; ntasks = 40)
                @test all(==((1, Giulia.USAGE)), answers)
                @test !success(pipeline(`$(get_server_program()) start $folder`; stdout = devnull, stderr = devnull))
                @test send("what") == (1, Giulia.USAGE)
            end
            # A new server takes the store of one that ended.
            with_new_server(send -> (@test send("what") == (1, Giulia.USAGE)), folder)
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

    @testset "an answer of a query has a limit" begin
        mktempdir() do folder
            with_new_server(folder) do send
                ask(arguments...; input = "") = last(send(arguments...; input))
                ask("set", "main"; input = "const LIMIT = 1\nstruct Box\nend\nfunction wrap(box::Box)\n return 1\nend\nfunction wrap(count::Int)\n return count\nend\n" *
                                           join("# The comment of ÿ.\nfunction work_$index()\n return wrap(LIMIT)\nend\n" for index in 1:500) *
                                           join("function measure_$index()\n return wrap(Box()) + guess().$(isodd(index) ? "size" : "width")\nend\n" for index in 1:100))
                ask("branch", "agent-a", "main")
                ask("set", "agent-a"; input = join("function work_$index()\n return LIMIT + 1\nend\n" for index in 1:500))
                count_entries(answer) = count(r"\{\"slot\"", answer)
                for (query, total) in ((("uses", "main", "LIMIT"), 500), (("uses", "main", "wrap(Int)"), 500), (("list", "main", "ÿ"), 500),
                                       (("list", "main", "--in", "main.gl"), 604), (("compare", "main", "agent-a"), 500))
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
end
