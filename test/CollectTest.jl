using Giulia: run_query!

load_helpers("CollectUse", "Example", "GitBranchUse", "InstanceUse", "NamedProgram", "NewServerUse", "ServerUse", "StoreUse", "SystemComparison")

count_rows(store, table) = @lock store.lock only(only(run_query!(store.database, "SELECT COUNT(*) FROM $table")))

"A function that calls itself so often that a call with 35 needs a long time. Its result is 14930352 times `value`."
count_calls(value) = "function count_calls(x::Int)::Int\n if x < 2\n return $value\n end\n return count_calls(x - 1) + count_calls(x - 2)\nend\n"

"Delete the old code of a store, and put new code into the places that are free then."
function replace_old_code(send)
    @test first(send("collect")) == 0
    send("set", "other"; input = join("function test_$i()\n return $i * 3 == $(3i)\nend\n" for i in 1:100))
    @test first(send("test", "other")) == 0
end

write_one(value) = "function get_one()\n    return $value\nend"
write_functions(value) = write_one(value) * "\n\nfunction use_one()\n    return get_one() + 1\nend\n\nfunction test_one()\n    return use_one() == 2\nend"

"Call a function while this process has a shared lock of a folder, as a request has it."
function with_shared_lock(action, folder)
    file = ccall(:open, Cint, (Cstring, Cint), folder, 0)
    @test file >= 0 && ccall(:flock, Cint, (Cint, Cint), file, 1) == 0
    try
        return action()
    finally
        ccall(:close, Cint, (Cint,), file)
    end
end

"Does no request about an instance run? The process of such a request has a shared lock of the folder `instances` until it ends, and its answer comes before its end."
function has_no_instance_request(folder)
    file = ccall(:open, Cint, (Cstring, Cint), joinpath(folder, "instances"), 0)
    is_free = file >= 0 && ccall(:flock, Cint, (Cint, Cint), file, 2 | 4) == 0                             # alone, and do not wait
    ccall(:close, Cint, (Cint,), file)
    return is_free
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

    # A function with an error has no code. The slots of its calls that the compiler makes keep their code for the edit that repairs the function.
    @testset "a function with an error keeps the code of the slots that it calls" begin
        program = """
            function add_size(size::Int, other::Int = 2)
                return size + other
            end
            function find_first(items::Vector{T}) where {T}
                return items[1]
            end
            function use_calls()
                return add_size(find_first([1]))
            end
            function test_calls()
                return use_calls() == 3
            end
            """
        with_server(; draw_seed = () -> UInt64(7)) do server
            with_new_server(mktempdir(); seed = 7) do send
                function ask(arguments...; input = "")
                    expected, (code, text) = ask_server(server, arguments...; input), send(arguments...; input)
                    @test (code == 0, hide_numbers(remove_versions(text))) == (expected.is_good, hide_numbers(expected.text))
                    return text
                end
                ask("set", "main"; input = program)
                @test contains(ask("test", "main"), "\"passed\": 1")
                ask("set", "main"; input = "function use_calls()\n    return find_nothing(add_size(find_first([1])))\nend")
                # The code that stays: the one that calls the tests, `add_size`, its default value, and the exact code of `find_first`.
                @test contains(ask("collect"), "\"kept\": {\"programs\": 1, \"contents\": 9, \"code\": 4, \"results\": 0}")
            end
        end
    end

    @testset "a store that deletes gives the answers of a store that keeps all" begin
        counts = compare_with_twin(MersenneTwister(63), 120)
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
            @test_throws StoreException("the store has the form 1, and this version of Giulia needs the form 8; use the version that made it, or a new folder") open_store(folder)
        end
    end

    @testset "a merge that read its program before a collect gives git the whole program" begin
        # The `collect` ends before the merge writes, or while git works, and the tests of the merge run after it.
        for (has_edits, is_paused) in ((false, false), (true, false), (false, true))
            with_followed_store() do followed
                with_new_server(followed.folder; seed = 1) do send
                    # The `collect` deletes the program that has the first line of the store.
                    send("set", "main", "tools.gl"; input = write_functions(1)), send("branch", "agent", "main")
                    foreach(value -> send("set", "agent", "main.gl"; input = "const A = $value"), 1:2)
                    has_edits && send("set", "main", "main.gl"; input = "const B = 1")
                    send("branch-settings", "main", "git=$(followed.repository):main:program")
                    answer = ""
                    if is_paused
                        touch(followed.faults * "-pause")
                        merge = @async send("merge", "agent", "main")
                        @test timedwait(() -> run_store_query(followed.folder, "SELECT COUNT(*) FROM waiting_commits") == [[1]], 20; pollint = 0.01) == :ok
                        send("collect"), rm(followed.faults * "-pause")
                        answer = last(fetch(merge))
                    else
                        answer = collect_before_write(followed.folder, "merge", "agent", "main")
                    end
                    @test contains(answer, "\"tests\": {\"passed\": 1,") && read_commit_files(followed, "main") == read_saved_files(send, "main")
                end
            end
        end
    end

    @testset "a request that read its program before a collect names no deleted answer" begin
        mktempdir() do folder
            is_sound(send, branch, type) = run_store_query(folder, "SELECT question FROM states WHERE record != 0 AND ABS(record) NOT IN (SELECT number FROM records)") == [] &&
                                           contains(last(send("show", branch, "use_one")), "\"result\": \"$type\", \"callers\": [\"test_one()\"]")
            with_new_server(folder; seed = 1) do send
                # A deleted branch leaves an old text, whose answers go away with the `collect`.
                leave_text(value) = (send("branch", "old", "main"), send("set", "old"; input = write_one(value)), send("delete-branch", "old"))
                send("set", "main", "tools.gl"; input = write_functions(1)), leave_text(1.0)
                @test contains(collect_before_write(folder, "set", "main"; input = write_one(1.0)), "\"callers\": [\"use_one()\"]") && is_sound(send, "main", "Float64")
                # A merge whose program needs an answer that only the deleted branch had.
                write_use(value) = "function use_one()\n    return get_one() + $value\nend"
                send("branch", "agent", "main"), send("set", "agent"; input = write_one(3)), send("set", "main"; input = write_use(2))
                send("branch", "old", "main"), send("set", "old"; input = write_one(3)), send("delete-branch", "old")
                @test contains(collect_before_write(folder, "merge", "agent", "main"), "\"callers\": [\"use_one()\"]") && is_sound(send, "main", "Int")
                # The source of a merge goes away, and the `collect` deletes its program.
                send("delete-branch", "agent"), send("branch", "agent", "main"), send("set", "agent"; input = "const A = 1")
                @test collect_before_write(folder, "merge", "agent", "main"; action = () -> send("delete-branch", "agent")) == "{\"error\": \"there is no branch agent\"}\n"
                @test is_sound(send, "main", "Int")
                # Two commits of another store. The first one starts from the empty program.
                mktempdir() do clone
                    git(clone, "init", "-q", "-b", "main")
                    mktempdir() do other_folder
                        with_new_server(other_folder) do ask
                            ask("set", "main", "tools.gl"; input = write_functions(1)), ask("save", "main", clone), commit_folder(clone)
                            @test contains(last(send("load", clone, "loaded")), "\"commits\": 1")
                            ask("set", "main"; input = write_one(2.0)), ask("save", "main", clone), commit_folder(clone)
                        end
                    end
                    send("branch", "old", "loaded"), send("set", "old"; input = write_one(2.0)), send("delete-branch", "old")
                    @test contains(collect_before_write(folder, "load", clone, "loaded"), "\"commits\": 1") && is_sound(send, "loaded", "Float64")
                end
                # The merge of a program with the tools of an instance.
                send("start", "main", "a"), send("stop", "a"), send("set", "main", "main.gl"; input = "const A = 1"), leave_text(3.0)
                @test contains(collect_before_write(folder, "start", "main", "b"), "\"instance\": \"b\"") && is_sound(send, "main", "Int")
                send("stop", "b"), send("branch", "old", "loaded"), send("set", "old", "main.gl"; input = "const A = 1")
            end
            # With other settings of the compiler, the first request checks a program again, and finds the answers of the check of `old`. This file has
            # the setting `copy limit=0`.
            with_new_server(folder; seed = 1, settings = "copy limit=1") do send
                send("show", "old", "use_one"), send("delete-branch", "old")
                @test contains(collect_before_write(folder, "show", "loaded", "use_one"), "\"result\": \"Float64\"") && is_sound(send, "loaded", "Float64")
            end
        end
    end

    @testset "a check writes a row of `readers` for each question that a record read" begin
        mktempdir() do folder
            with_new_server(folder; seed = 1) do send
                read_readers() = Set(Tuple.(run_store_query(folder, "SELECT question, reader FROM readers")))
                # The versions of the compiler, of the kinds 3 and 8, and the possible slots of a call, of the kind 52, have no rows.
                read_records() = Set((Int(read), reader) for (reader, reads) in run_store_query(folder, "SELECT question, reads FROM records") for read in reinterpret(Int32, Vector{UInt8}(reads))[1:2:end] if !(read % KIND_ROOM in (3, 8, 52)))
                # The third program has so many rows that the check sorts them before it writes them.
                many = join("function work_$index(x::Int)\n    return wrap(x) + $index\nend\n" for index in 1:3200)
                for (input, least) in (EXAMPLE => 100, "function wrap(x::Int)\n    return x - 40\nend" => 0, many => 50_000)
                    before = read_readers()
                    @test first(send("set", "main"; input)) == 0
                    written = read_readers()
                    @test length(setdiff(written, before)) >= least
                    @test written == read_records()
                    # A write of a text takes the hash of its search. Each text has its own hash, and stands in one row.
                    texts = run_store_query(folder, "SELECT hash, text FROM texts")
                    @test all(((hash, text),) -> hash == Int(Giulia.CompilerInJulia.compute_text_hash(String(text)) >>> 1), texts) && allunique(last.(texts))
                    # `collect` makes the table again from the reads of each record that stays.
                    @test first(send("collect")) == 0
                    @test length(read_readers()) > 100 && issubset(read_readers(), written) && read_readers() == read_records()
                end
            end
        end
    end

    @testset "a first start of an instance holds when another one makes the tools before its write, and after a collect" begin
        for change in (send -> send("start", "main", "b"), send -> send("collect"))
            mktempdir() do folder
                with_new_server(folder; seed = 1) do send
                    send("set", "main"; input = write_functions(1)), send("branch", "old", "main"), send("set", "old"; input = write_one(2.0)), send("delete-branch", "old")
                    @test contains(act_before_write(() -> (@test first(change(send)) == 0), folder, "start", "main", "a"), "\"instance\": \"a\"")
                    @test contains(last(send("evaluate", "a", "get_text(program, \"get_one\")")), "return 1")
                end
            end
        end
    end

    # `collect` asks each instance for its program, and then it writes. Between the two, a request can give an instance another program.
    @testset "an instance keeps its program when it gets it beside a collect" begin
        mktempdir() do folder
            with_new_server(folder; seed = 1) do send
                set_next(value) = ask_json(send, "set", "main"; input = "function compute_next(value::Int)\n    return value + $value\nend")["program"]
                read_programs() = Dict(entry["name"] => entry["program"] for entry in ask_json(send, "instances")["instances"])
                count_requests() = only(only(run_store_query(folder, "SELECT COUNT(*) FROM kept WHERE reason = 'instance'")))
                # The rows as after a `collect`, with each program of before.
                forget_requests() = run_store_query(folder, "DELETE FROM kept WHERE reason = 'instance'")
                collect_again() = (answer = ask_json(send, "collect"); (answer["code"], answer["kept"]["programs"]))
                first_program = set_next(1)
                @test contains(act_before_write(() -> send("start", "main", "a"), folder, "collect"), "\"kept\": {\"programs\": 3,")
                @test read_programs() == Dict("a" => first_program) && collect_again() == (0, 3) && count_requests() == 0
                @test ask_json(send, "evaluate", "a", "compute_next(1)")["value"] == "2"
                send("stop", "a")

                # The program of the update stays, and the one before it goes away.
                send("start", "main", "b"), forget_requests()
                newest = set_next(2)
                @test contains(act_before_write(() -> (@test first(send("update", "b")) == 0), folder, "collect"), "\"kept\": {\"programs\": 3,")
                @test read_programs() == Dict("b" => newest) && collect_again() == (0, 3)
                @test ask_json(send, "evaluate", "b", "compute_next(1)")["value"] == "3"

                # The branch moves, and a `collect` deletes the program that the request read. No instance has it.
                send("stop", "b"), forget_requests()
                @test contains(collect_before_write(folder, "start", "main", "c"; action = () -> (newest = set_next(3))), "\"instance\": \"c\"")
                @test read_programs()["c"] == newest
                send("stop", "c")

                # Another `collect` deletes the same programs first.
                set_next(4), forget_requests()
                @test contains(act_before_write(() -> (@test first(send("collect")) == 0), folder, "collect"), "\"deleted\": {\"programs\": 0,")
            end
        end
    end

    # The code file stays while an instance lives, because an instance knows only the places of this file.
    @testset "an instance takes new code after a collect, and the first collect without an instance makes the file small" begin
        mktempdir() do folder
            with_new_server(folder; seed = 1) do send
                set_next(value) = ask_json(send, "set", "main"; input = "function compute_next(value::Int)\n    return value + $value\nend")["program"]
                read_value(name, code) = get(ask_json(send, "evaluate", name, code), "value", "none")
                find_unused_code() = get(ask_json(send, "collect"), "unused_code", nothing)
                set_next(1)
                process = ask_json(send, "start", "main", "a")["process"]
                files = list_code_files(folder)
                # The code of the closure belongs to no program, so its rows go away. The next request that calls the closure makes its code again.
                @test ask_json(send, "evaluate", "a", "step = (value::Int) -> value * 3")["outcome"] == "passed"
                unused = find_unused_code()
                @test unused["bytes"] > 0 && unused["instances"] == ["a"] && list_code_files(folder) == files
                @test read_value("a", "step(14)") == "42" && read_value("a", "compute_next(step(1))") == "4"

                # An update and a copy take new code too, and each `collect` can only find more unused code.
                set_next(2)
                @test ask_json(send, "update", "a")["code"] == 0 && find_unused_code()["bytes"] > unused["bytes"]
                @test ask_json(send, "copy-instance", "a", "b")["code"] == 0 && find_unused_code()["instances"] == ["a", "b"]
                @test all(name -> read_value(name, "compute_next(step(2))") == "8", ("a", "b"))
                @test list_code_files(folder) == files && isempty(find_block_faults(folder))

                # A process that a kill ended uses no code. The `collect` after the last instance deletes no program, and still writes the small file.
                send("stop", "b")
                size = filesize(get_code_path(folder))
                @test ccall(:kill, Cint, (Cint, Cint), process, 9) == 0 && wait_until(() -> !isdir("/proc/$process"))
                @test find_unused_code() === nothing && list_code_files(folder) != files && filesize(get_code_path(folder)) < size
                files = list_code_files(folder)
                @test find_unused_code() === nothing && list_code_files(folder) == files

                # A request that died left bytes without a row at the end of the file. New code goes behind them, and a `collect` removes them.
                size = filesize(get_code_path(folder))
                open(file -> write(file, zeros(UInt8, 1001)), get_code_path(folder), "a")
                set_next(3)
                @test ask_json(send, "start", "main", "c")["code"] == 0 && read_value("c", "compute_next(1)") == "4"
                @test isempty(find_block_faults(folder)) && filesize(get_code_path(folder)) > size + 1001
                send("stop", "c")
                @test find_unused_code() === nothing && isempty(find_block_faults(folder)) && filesize(get_code_path(folder)) < size + 1001
            end
        end
    end

    # No code of the program names these types as values, so a `collect` deletes the rows of their descriptions, and the next request makes the blocks again.
    @testset "a type that an instance holds as a value stays the same type after a collect" begin
        mktempdir() do folder
            with_new_server(folder; seed = 1) do send
                set_program(change; small = "struct Small") = ask_json(send, "set", "main"; input = """
                    abstract type Item end
                    $small
                        size::Int
                    end
                    struct Box{T}
                        value::T
                    end
                    mutable struct Cell
                        cell_type::Type
                    end
                    function open_it(value)::Any
                        return value
                    end
                    function has_type(cell::Cell, value)::Bool
                        return typeof(value) === cell.cell_type
                    end
                    function get_change()
                        return $change
                    end""")
                set_program(1)
                @test ask_json(send, "start", "main", "a")["code"] == 0
                @test ask_json(send, "evaluate", "a", "kind = open_it(Small); kinds = Any[Small, Box{Int}, Tuple{Int,Int}]; value = open_it(Small(1)); cell = Cell(Box{Int})")["outcome"] == "passed"
                questions = ["kind === Small", "kind == Small", "kinds[2] === Box{Int}", "kinds[3] === Tuple{Int,Int}", "typeof(value) === Small", "typeof(value) === kind",
                             "value isa Small", "cell.cell_type === Box{Int}", "has_type(cell, open_it(Box(3)))", "kinds == Any[Small, Box{Int}, Tuple{Int,Int}]"]
                find_wrong(name) = [question for question in questions if get(ask_json(send, "evaluate", name, question), "value", "none") != "true"]
                collect_unused() = ask_json(send, "collect")["unused_code"]["bytes"]
                @test find_wrong("a") == []
                for _ in 1:2
                    @test collect_unused() > 0 && find_wrong("a") == []
                end
                # A copy has the values and the descriptions of its instance, and an update brings other code beside them.
                @test ask_json(send, "copy-instance", "a", "b")["code"] == 0 && collect_unused() > 0
                set_program(2)
                @test ask_json(send, "update", "a")["code"] == 0 && collect_unused() > 0
                @test find_wrong("a") == [] && find_wrong("b") == []
                # An update that is refused changes no description. Another supertype gives a new one, and then the old supertype gives the first one again.
                set_program(2; small = "struct Small\n    weight::Int")
                @test ask_json(send, "update", "a")["update"] == "refused" && collect_unused() > 0 && find_wrong("a") == []
                for small in ("struct Small <: Item", "struct Small")
                    set_program(2; small)
                    @test ask_json(send, "update", "a")["code"] == 0 && find_wrong("a") == [] && collect_unused() > 0 && find_wrong("a") == []
                end
                @test find_wrong("b") == [] && isempty(find_block_faults(folder))
            end
        end
    end

    # `collect` asked the instance, and then a request starts in it. The rows of the code of this request go away, and other new code must not go to its places.
    @testset "a request that runs in an instance beside a collect keeps its code" begin
        mktempdir() do folder
            with_new_server(folder; seed = 1) do send
                started, go = joinpath(folder, "wait.started"), joinpath(folder, "wait.go")
                send("set", "main"; input = """
                    const LIBC = "libc.so.6"
                    function wait_for_test(started::String, go::String)
                        ccall((:mkdir, LIBC), Int32, (Ptr{UInt8}, UInt32), started, UInt32(448))
                        while ccall((:access, LIBC), Int32, (Ptr{UInt8}, Int32), go, Int32(0)) != Int32(0)
                            ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(2000))
                        end
                        return 0
                    end""")
                # The first `collect` deletes the row of `start`. So the second one writes only after it asked the instance.
                send("start", "main", "a"), send("evaluate", "a", "1 + 1"), send("collect")
                code = "wait_for_test($(repr(started)), $(repr(go)))\ntotal = 0\nfor index in 1:9\n    total = total + index\nend\ntotal"
                running = Ref{Task}()
                function start_request()
                    running[] = @async ask_json(send, "evaluate", "a", code)
                    @test wait_until(() -> isdir(started))
                end
                @test contains(act_before_write(start_request, folder, "collect"), "\"unused_code\"")
                send("branch", "other", "main")
                send("set", "other"; input = join("function test_$index()\n    return $index * 3 == $(3index)\nend\n" for index in 1:40))
                @test contains(last(send("test", "other")), "\"passed\": 40")
                write(go, "")
                answer = fetch(running[])
                @test (answer["outcome"], get(answer, "value", "none")) == ("passed", "45")
                @test isempty(find_block_faults(folder))
            end
        end
    end

    @testset "the row of a request about an instance goes away with the first collect that no such request is beside" begin
        mktempdir() do folder
            with_new_server(folder; seed = 1) do send
                count_requests() = only(only(run_store_query(folder, "SELECT COUNT(*) FROM kept WHERE reason = 'instance'")))
                collect_now() = (answer = ask_json(send, "collect"); (answer["code"], answer["kept"]["programs"], count_requests()))
                collect_again() = (@test wait_until(() -> has_no_instance_request(folder)); collect_now())
                send("set", "main"; input = write_one(1)), send("start", "main", "a")
                # An instance, the backup that takes its place after a request that failed, and a copy have no lock of the request that made them.
                @test ask_json(send, "evaluate", "a", "error(\"no\")")["outcome"] == "stopped"
                @test count_requests() == 1 && collect_again() == (0, 3, 0)
                @test ask_json(send, "copy-instance", "a", "b")["code"] == 0 && count_requests() == 1 && collect_again() == (0, 3, 0)
                @test ask_json(send, "exchange-instances", "a", "b")["code"] == 0 && count_requests() == 1 && collect_again() == (0, 3, 0)
                send("stop", "a"), send("stop", "b")
                @test collect_again() == (0, 2, 0)                                                     # `main` and the tools

                # `collect` does not wait for a request about an instance. It keeps the program of the row, and a later `collect` deletes it.
                send("start", "main", "a"), send("stop", "a")
                with_shared_lock(() -> (@test collect_now() == (0, 3, 1)), joinpath(folder, "instances"))
                @test collect_again() == (0, 2, 0)

                # A request that dies after its row and before its answer.
                run_store_query(folder, "DELETE FROM kept WHERE reason = 'instance'")
                starting = @async send("start", "main", "a")
                @test wait_until(() -> count_requests() == 1)
                server = only(process.id for process in list_process_tree(getpid()) if process.depth == 1 && endswith(rstrip(process.command), " start $folder"))
                foreach(process -> process.name == "request" && ccall(:kill, Cint, (Cint, Cint), process.id, 9), list_process_tree(server))
                wait(starting), send("stop", "a")
                @test collect_again() == (0, 2, 0)
            end
        end
    end
end
