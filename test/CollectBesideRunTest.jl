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

# The tables whose rows belong to no program. The second connection of a request writes them (`Store.gl`).
const SHARED_TABLES = ["texts", "slots", "code", "code_file", "runs", "results", "libraries"]

"The first text in each call of some functions in a source of the server, behind the name of the function."
read_calls(source, names) = [match[1] => match[2] for match in eachmatch(Regex("\\b($names)\\([^\"()]*\"((?:[^\"\\\\]|\\\\.)*)\"", "s"), source)]
list_named_tables(query) = [match[1] for match in eachmatch(r"\b(?:FROM|JOIN|INTO|UPDATE) +(\w+)", query)]

@testset "each query goes to the connection that has its rows" begin
    folder = joinpath(dirname(@__DIR__), "server")
    sources = Dict(name => read(joinpath(folder, name), String) for name in readdir(folder) if endswith(name, ".gl"))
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

@testset "a request that runs code reads one state of the store" begin
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            send("set", "main"; input = RUN_PROGRAM)
            passes(answer) = contains(answer, "\"passed\": 2") && !contains(answer, "fault")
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
