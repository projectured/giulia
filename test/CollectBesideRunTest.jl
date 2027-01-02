# A request that compiles or runs code writes the code and the results into the store in the middle of its work. A `collect` that ends there changes nothing for the
# request: its programs stay in one state of the store until its end.

load_helpers("CollectUse", "NamedProgram", "NewServerUse", "ServerUse")

# The run finds the fields of `Cell` and of `Row` by their names, so its code needs what the program says about each type.
const RUN_PROGRAM = """
    struct Cell
        first::Int
        second::Int
    end

    mutable struct Row
        size::Int
    end

    function open_value(x)::Any
        return x
    end

    function give_zero()
        return 0
    end

    function test_caught()
        row = open_value(Row(1))
        try
            row.size = 4 + give_zero()
            return row.size == 4
        catch
            return false
        end
    end

    function test_field()
        row = open_value(Row(1))
        row.size = 4
        return row.size == 4
    end

    struct State
        step::Int
    end

    function make_state()
        return State(give_zero())
    end

    function advance(state::State)
        return State(state.step + 1)
    end

    function main_run()
        cell = open_value(Cell(3, 4))
        println(cell.first + give_zero(), " ", cell.second)
        println(cell)
        return 0
    end
    """

# The tables that a request writes beside its state (`Store.gl`). The rows of the first seven belong to no program. A row of `stopped_tests` belongs to a program
# of the store and names the check that it is right for. No later program gets the same number, also after a `collect`, so the row can stay when the request fails.
const SHARED_TABLES = ["texts", "slots", "code", "code_file", "runs", "results", "libraries", "stopped_tests"]

"The first text in each call of some functions in a source of the server, behind the name of the function."
read_calls(source, names) = [match[1] => match[2] for match in eachmatch(Regex("\\b($names)\\([^\"()]*\"((?:[^\"\\\\]|\\\\.)*)\"", "s"), source)]
list_named_tables(query) = [match[1] for match in eachmatch(r"\b(?:FROM|JOIN|INTO|UPDATE) +(\w+)", query)]

@testset "each query goes to the connection that has its rows" begin
    folder = joinpath(dirname(@__DIR__), "server")
    sources = Dict(name => read(joinpath(folder, name), String) for name in readdir(folder) if endswith(name, ".gl"))
    # `OwnStore.gl` runs in a program and not in the server. It has a connection of its own, which only reads, and no file of the server calls its functions.
    own_functions = [match[1] for match in eachmatch(r"^function (\w+!?)\("m, pop!(sources, "OwnStore.gl"))]
    @test "open_own_store" in own_functions && [name for (name, source) in sources if any(own -> contains(source, own * "("), own_functions)] == []
    names_shared(query) = (tables = list_named_tables(query); !isempty(tables) && issubset(tables, SHARED_TABLES))
    calls = [(name, call) for (name, source) in sources for call in read_calls(source, "prepare_query!|prepare_shared_query!")]
    # A query of only these tables that goes to the first connection does not see what the request wrote, and no error says so.
    @test [(name, query) for (name, (call, query)) in calls if names_shared(query) != (call == "prepare_shared_query!") && !isempty(list_named_tables(query))] == []
    @test count(((name, (call, query)),) -> call == "prepare_shared_query!", calls) >= 25 && count(((name, (call, query)),) -> call == "prepare_query!", calls) >= 80
    # `collect` and the start of a server write each table in one transaction, so they need no second connection.
    direct = [(name, query) for (name, source) in sources if name ∉ ("Collect.gl", "ComputedTables.gl")
              for (_, query) in read_calls(source, "prepare_statement|read_first_number|run_commands!") if any(in(SHARED_TABLES), list_named_tables(query))]
    @test direct == []
    # Only the functions of `Store.gl` begin and end a transaction, because each of them also ends the state of the second connection.
    @test [name for (name, source) in sources if contains(source, r"\"[^\"\n]*\b(COMMIT|ROLLBACK|BEGIN)\b")] == ["Store.gl"]
end

"Give `give_zero()` another text with the same result. So a `collect` has a program to delete, and the next request has code to compile."
edit_zero(round) = "function give_zero()\n    return $round - $round\nend\n"

passes(answer; count = 2) = contains(answer, "\"passed\": $count") && !contains(answer, "fault")

@testset "a request that runs code reads one state of the store" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            send("set", "main"; input = RUN_PROGRAM)
            @testset "build" begin
                send("set", "main"; input = edit_zero(1))
                path = joinpath(folder, "program")
                answer = collect_before_write(folder, "build", "main", "main_run()", path)
                @test !contains(answer, "error") && read(ignorestatus(`$path`), String) == "3 4\nCell(3, 4)\n"
            end
            @testset "test, whose result the store keeps" begin
                send("set", "main"; input = edit_zero(2))
                @test passes(collect_before_write(folder, "test", "main", "--again", "--all"))
                @test passes(last(send("test", "main", "--all")))
                # The slot of a named test belongs to the memory of the request, and a copy of the request runs the test.
                send("set", "main"; input = edit_zero(3))
                @test contains(collect_before_write(folder, "test", "main", "--again", "--all", "test_caught"), "\"passed\": 1")
                @test passes(last(send("test", "main", "--all")))
            end
            @testset "profile" begin
                send("set", "main"; input = edit_zero(4))
                answer = collect_before_write(folder, "profile", "main", "test_field")
                @test contains(answer, "\"runs\": ") && !contains(answer, "\"end\"") && !contains(answer, "fault")
            end
            @testset "explain, whose older program goes away" begin
                send("set", "main"; input = edit_zero(5))
                send("set", "main"; input = "function give_zero()\n    return 1\nend\n")
                answer = collect_before_write(folder, "explain", "main", "test_caught")
                @test contains(answer, "\"passed_in\": ") && !contains(answer, "null") && !contains(answer, "fault")
            end
        end
    end
end

# The test waits in the middle of its run, after the request wrote its machine code. The run has the file `started` then, and it goes on with the file `go`.
make_wait_program(started, go) = """
    const LIBC = "libc.so.6"
    function test_wait()
        declares(outside_effect)
        ccall((:mkdir, LIBC), Int32, (Ptr{UInt8}, UInt32), $(repr(started)), UInt32(448))
        while ccall((:access, LIBC), Int32, (Ptr{UInt8}, Int32), $(repr(go)), Int32(0)) != Int32(0)
            ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(2000))
        end
        return test_field()
    end
    """

"The most connections to the store that one process below this one opened itself: a copy also has the files of its request."
function count_own_connections()
    names_store(link) = endswith(link, "store.sqlite")
    counts = map(list_process_tree(getpid())) do process
        folder = "/proc/$(process.id)/fd"
        return count(name -> names_store(try readlink(joinpath(folder, name)) catch; "" end), try readdir(folder) catch; String[] end)
    end
    return maximum(counts; init = 0)
end

# The state of a request stays over its own write. A `collect` directly after this write changes the lines of the program, and the request then reads more of it.
@testset "a request writes with its first connection while nobody else wrote, and a collect after this write changes nothing for it" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            started, go = joinpath(folder, "started"), joinpath(folder, "go")
            write(go, "")                     # an edit runs the test too, and then it does not wait
            send("set", "main"; input = RUN_PROGRAM * make_wait_program(started, go))
            connections = Dict{Bool,Int}()
            # With another write before the one of the request, it needs its second connection.
            for has_other_write in (false, true)
                send("set", "main"; input = edit_zero(10 + has_other_write))
                rm(started; recursive = true), rm(go)
                command = ("test", "main", "--again", "--all", "test_wait", "test_caught")
                waiting = @async has_other_write ? act_before_write(() -> send("branch", "other", "main"), folder, command...) : last(send(command...))
                @test wait_until(() -> isdir(started))
                connections[has_other_write] = count_own_connections()
                code, answer = send("collect")
                @test code == 0 && !contains(answer, "{\"deleted\": {\"programs\": 0,")
                write(go, "")
                @test passes(fetch(waiting))
                @test passes(last(send("test", "main", "--all")); count = 3)
            end
            @test connections[true] == connections[false] + 1
        end
    end
end

@testset "the rows that a request wrote stay, and a program that runs holds no state" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            send("set", "main"; input = RUN_PROGRAM)
            # A request can have the number of a text or of a slot in its memory while a `collect` ends. So the number must never name another one.
            send("branch", "old", "main"), send("set", "old"; input = "function test_old()\n    return \"only here\" == \"only here\"\nend\n"), send("delete-branch", "old")
            read_rows() = [run_store_query(folder, "SELECT * FROM $table ORDER BY number") for table in ("texts", "slots")]
            before = read_rows()
            @test contains(last(send("collect")), "\"deleted\": {\"programs\": 2,") && read_rows() == before
            @test any(row -> contains(row[3], "only here"), before[1])
            # The log of the store gets no smaller while a process reads an old state.
            with_run((; runtime_path = joinpath(folder, "giulia")), "main", 10) do process
                foreach(_ -> readline(process), 1:3)
                send("set", "main"; input = edit_zero(1))
                @test wait_until(() -> run_store_query(folder, "PRAGMA wal_checkpoint(TRUNCATE)")[1][1] == 0) && filesize(joinpath(folder, "store.sqlite-wal")) == 0
            end
        end
    end
end

@testset "a request beside collects gives the right result at each moment" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            send("set", "main"; input = RUN_PROGRAM)
            # Run a command while collects run, and return its answer.
            function send_beside_collects(arguments...; options...)
                is_done = Ref(false)
                collects = @async while !is_done[]
                    send("collect")
                end
                _, answer = send(arguments...; options...)
                is_done[] = true
                wait(collects)
                return answer
            end
            edits, runs, kept = String[], String[], String[]
            for round in 1:12
                push!(edits, send_beside_collects("set", "main", "--all"; input = edit_zero(round)))
                push!(kept, last(send("test", "main", "--all")))
                push!(runs, send_beside_collects("test", "main", "--again", "--all", "test_caught", "test_field"))
                push!(kept, last(send("test", "main", "--all")))
            end
            @test filter(answer -> !contains(answer, "\"passed\": 2"), [edits; runs; kept]) == []
        end
    end
end
