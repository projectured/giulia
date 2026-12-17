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
end
