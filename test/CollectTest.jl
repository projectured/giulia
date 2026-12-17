using Giulia: run_query!, sha256

"The faults in the code file: blocks that share a place, and blocks with other bytes than the compiler made."
function find_code_faults(store)
    rows = run_query!(store.database, "SELECT key, offset, size, hash FROM code ORDER BY offset")
    bytes = read(store.code_path)
    faults = ["$key has other bytes" for (key, offset, size, hash) in rows if bytes2hex(sha256(bytes[offset+1:offset+size])) != hash]
    ends = [offset + size for (_, offset, size, _) in rows]
    return append!(faults, [rows[index][1] * " has a place of another block" for index in 2:length(rows) if rows[index][2] < ends[index-1]])
end

count_rows(store, table) = @lock store.lock only(only(run_query!(store.database, "SELECT COUNT(*) FROM $table")))

"The text of an answer without what depends on the code and the results that the store has."
remove_work(text) = replace(text, r", \"compiled\": .*" => "")

"""
Send the same random commands to two servers, where only the first one deletes what nobody needs. Each answer must be
the same, so both servers draw the same numbers for new things. Return the number of answers that differ, and how many
programs the first server deleted.
"""
function compare_with_twin(random, command_count)
    counts = (; different = Ref(0), deleted = Ref(0), conflicts = Ref(0), kept_work = Ref(0))
    seed = Ref(UInt64(0))
    draw_seed() = seed[]
    with_server(server -> with_server(; draw_seed) do twin
        function ask(arguments...; input = "")
            seed[] = rand(random, UInt64)
            answer, expected = (ask_server(one, arguments...; input) for one in (server, twin))
            counts.different[] += remove_work(answer.text) != remove_work(expected.text)
            return answer
        end
        ask("set", "main"; input = make_tested_program(random))
        branches = ["main"]
        for index in 1:command_count
            branch, choice = rand(random, branches), rand(random)
            if choice < 0.15 && length(branches) < 6
                ask("branch", "agent-$index", branch)
                push!(branches, "agent-$index")
            elseif choice < 0.22 && length(branches) > 2
                ask("delete-branch", branch)
                filter!(!=(branch), branches)
                continue
            elseif choice < 0.5
                source = rand(random, branches)
                answer = ask("merge", source, branch)
                if !answer.is_good
                    counts.conflicts[] += 1
                    definitions = get_named_program(server.store, source).definitions
                    slots = [match[1] for match in eachmatch(r"\{\"slot\": \"([^\"]*)\"", answer.text)]
                    removed = filter(slot -> !haskey(definitions, slot), slots)
                    ask("merge", source, branch, removed..., "-"; input = join((definitions[slot].text for slot in setdiff(slots, removed)), "\n"))
                end
            else
                definitions = get_named_program(server.store, branch).definitions
                slots = sort!([slot for (slot, definition) in definitions if definition isa FunctionDefinition])
                slot = rand(random, slots)
                # A function goes with its methods, or only one method goes.
                choice < 0.55 ? ask("delete", branch, choice < 0.52 ? slot : definitions[slot].name) : ask("set", branch; input = make_edit(random, definitions[slot]))
            end
            ask("test", branch), ask("show", branch)
            rand(random) < 0.3 || continue
            foreach(name -> ask("test", name), branches)
            ask_collect() = ask_server(server, "collect").text
            counts.deleted[] += parse(Int, match(r"\"programs\": (\d+)", ask_collect())[1])
            # Nothing more goes, and each test that a branch has is still answered.
            counts.different[] += !startswith(ask_collect(), """{"deleted": {"programs": 0, "contents": 0, "code": 0, "results": 0}""")
            counts.kept_work[] += count(name -> endswith(ask("test", name).text, "\"compiled\": [], \"ran\": []}\n"), branches) == length(branches)
            counts.different[] += !isempty(find_code_faults(server.store))
        end
    end; draw_seed)
    return map(getindex, counts)
end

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
            @test contains(ask("merge", "agent-b", "main"), """{"conflicts": [{"slot": "wrap(Int)",""")
            @test ask("delete-branch", "agent-b") == """{"deleted": "agent-b"}"""
            @test contains(ask("collect"), """"kept": {"programs": 2, """)                             # `main`, and `agent-a` before it
            ask("delete-branch", "agent-a")
            @test contains(ask("collect"), """"kept": {"programs": 1, """)
            @test ask("delete-branch", "agent-a") == """{"error": "there is no branch agent-a"}"""
            @test ask("delete-branch", "main") == """{"error": "main is the only branch"}"""
        end
    end

    @testset "a store that deletes gives the answers of a store that keeps all" begin
        counts = compare_with_twin(MersenneTwister(34), 120)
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
                while is_state((line = readline(process);))
                    @test state(line) == "14930352"
                end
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
            send("set", "main"; input = count_calls(1) * "function test_calls()\n return count_calls(35) == 14930352\nend")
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
            @test_throws StoreException("the store has the form 1, and this version of Giulia needs the form 3") open_store(folder)
        end
    end
end
