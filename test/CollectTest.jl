using Giulia: run_query!

load_helpers("Example", "NamedProgram", "ServerUse", "StoreUse", "SystemComparison")

# The numbers of the signals that stop a process and let it go on.
const STOP_SIGNAL, CONTINUE_SIGNAL = 19, 18

count_rows(store, table) = @lock store.lock only(only(run_query!(store.database, "SELECT COUNT(*) FROM $table")))

"A function that calls itself so often that a call with 35 needs a long time. Its result is 14930352 times `value`."
count_calls(value) = "function count_calls(x::Int)::Int\n if x < 2\n return $value\n end\n return count_calls(x - 1) + count_calls(x - 2)\nend\n"

"Delete the old code of a store, and put new code into the places that are free then."
function replace_old_code(send)
    @test first(send("collect")) == 0
    send("set", "other"; input = join("function test_$i()\n return $i * 3 == $(3i)\nend\n" for i in 1:100))
    @test first(send("test", "other")) == 0
end

@testset "collect" begin
    @testset "what stays and what goes" begin
        with_server() do server
            ask(arguments...; input = "") = chomp(ask_server(server, arguments...; input).text)
            set_wrap(branch, limit) = (ask("set", branch; input = "function wrap(x::Int)\n return x - $limit\nend"); ask("test", branch))
            ask("set", "main"; input = EXAMPLE), ask("test", "main")
            first_size = filesize(server.store.code_path)
            foreach(limit -> set_wrap("main", limit), 1:5)
            # The program of `main` stays, with a group, a struct, 7 functions with a method each, and 4 results. One block calls the tests.
            @test ask("collect") == """{"deleted": {"programs": 6, "contents": 5, "code": 5, "results": 15}, "kept": {"programs": 1, "contents": 16, "code": 8, "results": 4}}"""
            foreach(limit -> (set_wrap("main", limit); ask("collect")), 6:30)
            @test filesize(server.store.code_path) < 2first_size                                       # old places have the new code
            @test isempty(find_code_faults(server.store))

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
            @test ask("delete-branch", "agent-a") == """{"error": "there is no branch agent-a"}"""
            @test ask("delete-branch", "main") == """{"error": "main is the only branch"}"""
        end
    end

    @testset "a store that deletes gives the answers of a store that keeps all" begin
        counts = compare_with_twin(MersenneTwister(43), 120)
        @test counts.different == 0
        @test counts.deleted > 20 && counts.conflicts > 3 && counts.kept_work > 20
    end

    @testset "a program that runs keeps the code that it can call" begin
        with_open_server() do server, send
            send("set", "main"; input = count_calls(1) * "function make_state()\n return 0\nend\nfunction advance(state::Int)\n return count_calls(35)\nend")
            send("branch", "other", "main")
            with_run(server, "main", 0) do process
                state(line) = match(r"\"state\": (\d+)", line)[1]
                @test [readline(process) for _ in 1:2][2] == """{"step": 0, "state": 0}"""
                @test state(readline(process)) == "14930352"
                # Stop the process in the middle of a step. It has not taken the edit, so it will go on with the old code.
                sleep(0.02)
                kill(process, STOP_SIGNAL)
                send("set", "main"; input = count_calls(2))
                @test wait_until(() -> length(only(server.runs).uses) == 2)
                replace_old_code(send)
                kill(process, CONTINUE_SIGNAL)
                states = String[]
                while is_state((line = readline(process);))
                    push!(states, state(line))
                end
                @test all(==("14930352"), states)                  # one check, because the number of states depends on the machine
                @test line == """{"program": 3, "changed": ["count_calls(Int)"]}"""
                @test state(readline(process)) == "29860704"
                @test wait_until(() -> length(only(server.runs).uses) == 1)
                @test last(send("delete-branch", "main")) == "{\"error\": \"a program runs with the branch main\"}\n"
                @test contains(last(send("collect")), "\"code\": 1,")                                  # the old `count_calls`
            end
        end
    end

    @testset "a test that runs keeps its code" begin
        with_open_server() do server, send
            set_without_tests(server, "main", count_calls(1) * "function test_calls()\n return count_calls(35) == 14930352\nend")
            send("branch", "other", "main")
            testing = @async send("test", "main")
            @test wait_until(() -> !isempty(server.store.code_uses) && count_rows(server.store, "code") == 3)
            sleep(0.02)                                                                                # the test runs now
            foreach(branch -> (send("delete", branch, "count_calls(Int)"), send("delete", branch, "test_calls()")), ("main", "other"))
            replace_old_code(send)
            @test contains(last(fetch(testing)), "\"passed\": 1, \"problems\": []")
            @test wait_until(() -> isempty(server.store.code_uses))
        end
    end

    @testset "a new server waits for a program of the old one" begin
        mktempdir() do folder
            process = with_server_process(folder) do send
                send("set", "main"; input = EXAMPLE)
                process = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) run main 1`); stderr = devnull))
                readline(process)
                kill(process, STOP_SIGNAL)
                process
            end
            opening = @async open_store(folder)
            @test timedwait(() -> istaskdone(opening), 0.3; pollint = 0.01) == :timed_out
            kill(process, CONTINUE_SIGNAL)
            store = fetch(opening)
            @test length(get_program(store, "main").definitions) == 8
            run_query!(store.database, "PRAGMA user_version = 1")
            close_store!(store)
            @test_throws StoreException("the store has the form 1, and this version of Giulia needs the form 6; use the version that made it, or a new folder") open_store(folder)
        end
    end
end
