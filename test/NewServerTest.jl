load_helpers("Example", "NewServerUse")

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

    @testset "a report says why a test does not pass" begin
        mktempdir() do folder
            with_new_server(folder) do send
                explain(test) = last(send("explain", "main", test))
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
                    rm(joinpath(files, Giulia.HASH_FILE))
                    @test save() == "{\"error\": \"no `giulia save` wrote the files in <folder>: main.gl, numbers; use a folder without such files\"}\n"
                    @test startswith(last(send("save", "main", joinpath(path, "sub"))), "{\"error\": \"the folder $path/sub can not have the files: ")
                end
            end
        end
    end
end
