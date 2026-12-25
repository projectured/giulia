# The form of the data that somebody made. It only grows, so each later version of the server reads the stores of this one.

load_helpers("Example", "FormComparison", "NewServerUse")

make_wrap(value) = "function wrap(x::Int)\n    return x + $value\nend"
make_own(name) = "function $name(x::Int)\n    return x\nend"
const TEST_OF_WRAP = "function test_wrap()\n    return wrap(1) == 2\nend"

"""
Call a function with a new server: `ask` gives the answer of a command, `read_rows` the rows of a query on the store, `find_program` the number of the program of a
branch, and `show` its text without this number.
"""
function with_new_store(action)
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            ask(arguments...; input = "") = String(chomp(last(send(arguments...; input))))
            read_rows(query, values...) = Tuple.(run_store_query(folder, query, values...))
            find_program(branch) = only(only(read_rows("SELECT program FROM branches WHERE name = ?", branch)))
            show(branch) = replace(ask("show", branch), r"^# program \d+" => "")
            action(ask, read_rows, find_program, show)
        end
    end
end

const PROGRAMS_QUERY = "SELECT number, parent, line FROM programs ORDER BY number"
const COUNTS = r"\"(\w+)\": \{\"programs\": (\d+)"
"How many programs a `collect` deleted, and how many it kept."
collect_programs(ask) = Tuple(parse(Int, found[2]) for found in eachmatch(COUNTS, ask("collect")))

@testset "the form of a store" begin
    # A store keeps these values, and a later version compares them with its own ones. So a difference here is a fault of the change, and never of the test.
    @testset "the values that a server computes for the first tables never change" begin
        with_new_store() do ask, read_rows, _, _
            ask("set", "main"; input = "# group shape.gl\n\n" * make_wrap(1))
            @test read_rows("SELECT text, hash FROM texts WHERE text IN ('wrap', 'shape.gl') ORDER BY text") ==
                  [("shape.gl", 3726348124973122998), ("wrap", 5332377580816010833)]
            @test read_rows("SELECT things.text FROM changes JOIN texts AS names ON names.number = changes.version
                JOIN texts AS things ON things.number = changes.thing WHERE changes.part = 1 AND names.text = 'shape.gl'") == [("~qfpbcaybf7",)]
            ask("set", "main"; input = make_wrap(2)), ask("branch", "other", "main")
            foreach(((branch, value),) -> ask("set", branch; input = make_wrap(value)), (("other", 3), ("main", 4), ("main", 5), ("other", 6)))
            # A program goes on with the line of its parent when no other program did it before.
            @test read_rows(PROGRAMS_QUERY) == [(1, 0, 1), (2, 1, 1), (3, 2, 1), (4, 3, 1), (5, 3, 5), (6, 5, 5), (7, 4, 1)]
            @test isempty(read_rows("SELECT changes.program FROM changes JOIN programs ON programs.number = changes.program WHERE changes.line != programs.line"))
        end
    end

    # A copy from another store can say that an old program was made from a newer one.
    @testset "an origin with a larger number than its program" begin
        with_new_store() do ask, read_rows, find_program, show
            ask("set", "main"; input = make_wrap(1) * "\n" * TEST_OF_WRAP), ask("branch", "other", "main")
            ask("set", "main"; input = make_wrap(2)), ask("set", "other"; input = make_own("own"))
            program, origin = find_program("main"), find_program("other")
            @test program < origin
            read_rows("INSERT INTO origins VALUES (?, ?, 0)", program, origin)
            texts = show.(["main", "other"])
            @test startswith(ask("merge", "other", "main"), "{\"program\": $program, \"changes\": []")
            @test contains(ask("explain", "main", "test_wrap()"), "\"passed_in\": $origin")
            # The two programs are behind the same branches as the ones before them. A program never counts its changes from one with a larger number.
            @test collect_programs(ask) == (2, 2)
            @test read_rows(PROGRAMS_QUERY) == [(program, 0, program), (origin, 0, origin)]
            @test read_rows("SELECT * FROM origins") == [(program, origin, 0)]
            @test show.(["main", "other"]) == texts
            ask("delete-branch", "other")
            @test collect_programs(ask) == (1, 1) && isempty(read_rows("SELECT * FROM origins"))
            @test show("main") == texts[1]
        end
    end

    @testset "what a server keeps for a newer one" begin
        with_new_store() do ask, read_rows, find_program, show
            # `collect` keeps each program in the table `kept`, whatever the reason is.
            ask("set", "main"; input = make_wrap(1))
            old = find_program("main")
            read_rows("INSERT INTO kept VALUES (?, 'a reason of a newer version')", old)
            ask("set", "main"; input = make_wrap(2)), ask("set", "main"; input = make_wrap(3))
            @test collect_programs(ask) == (2, 2)
            @test first.(read_rows(PROGRAMS_QUERY)) == [old, find_program("main")]

            # The versions of parts that this server does not know stay with their things, also when their program goes away.
            thing, line = only(read_rows("SELECT thing, line FROM changes WHERE part = 3 AND program = ?", find_program("main")))
            for part in (9, 100, 255)
                read_rows("INSERT INTO changes VALUES (?, ?, ?, ?, ?)", thing, part, find_program("main"), line, thing)
            end
            ask("set", "main"; input = make_own("own")), ask("set", "main"; input = make_own("other"))
            @test collect_programs(ask) == (2, 2)
            read_rows("DELETE FROM kept")
            @test collect_programs(ask) == (1, 1)
            @test read_rows("SELECT thing, part, program, version FROM changes WHERE part > 8 ORDER BY part") == [(thing, part, find_program("main"), thing) for part in (9, 100, 255)]
            @test contains(show("main"), "return x + 3") && contains(show("main"), "function other(")

            # A new branch never has the number of an old one, also when it has its name.
            read_numbers() = Dict(read_rows("SELECT name, number FROM branches"))
            ask("branch", "agent-a", "main")
            number = read_numbers()["agent-a"]
            ask("delete-branch", "agent-a"), ask("branch", "agent-a", "main")
            @test read_numbers() == Dict("main" => 1, "agent-a" => number + 1)
        end
    end

    # A server throws the computed tables of another version away and makes them again. It keeps all that somebody made.
    @testset "a store with the computed tables of another version" begin
        mktempdir() do folder
            commands = (("show", "main"), ("show", "main", "--numbers"), ("show", "other"), ("list", "main"), ("list", "main", "shape.gl"), ("uses", "main", "wrap"),
                        ("uses", "main", "Row.width"), ("compare", "main", "other"), ("explain", "main", "is_even(Int)", "--facts"))
            old_answers = with_new_server(folder; seed = 1) do send
                send("set", "main"; input = EXAMPLE), send("branch", "other", "main"), send("set", "other"; input = make_wrap(7))
                make_share(sides...) = "function share(row::Row, x::Int)\n$(join("    " .* sides .* "\n"))    return row.width + LIMIT + x + missing_name(row.missing_field)\nend"
                sides = ("requires(x > 0)", "provides(result -> result >= 0)", "declares(reads_only)", "keeps(no_outside_effect)")
                send("set", "main", "shape.gl"; input = """
                    abstract type Shape end
                    mutable struct Row <: Shape
                        width::Int
                    end
                    const LIMIT = 9
                    function share(row::Row)
                        return row.width
                    end
                    function test_share()
                        return share(Row(1)) == 1
                    end
                    function find_width(value)
                        return value.width
                    end
                    function test_width()
                        return find_width(Row(1)) == 1
                    end
                    const LIBC = "libc.so.6"
                    const LIBC_abs_is_pure = true
                    function is_even(x::Int)::Bool
                        return x == 0 || is_odd(x - 1)
                    end
                    function is_odd(x::Int)::Bool
                        return x != 0 && is_even(x - 1)
                    end
                    function test_cycle()
                        return is_even(Int(ccall((:abs, LIBC), Int32, (Int32,), Int32(-4))))
                    end
                    """ * make_share(sides...))
                # A store also has the old programs. In each of them one part of a definition changed: a side part, the content, or the name of a group. One
                # definition has the slot of another one that went away.
                foreach(count -> send("set", "main"; input = make_share(sides[1:count]...)), (3, 2, 1, 0))
                send("delete", "main", "share(Row,Int)"), send("set", "main"; input = make_share(sides...))
                send("delete", "main", "share(Row,Int)")
                send("rename", "main", "shape.gl", "form.gl"), send("rename", "main", "form.gl", "shape.gl")
                foreach(branch -> send("test", branch), ("main", "other"))
                [send(command...) for command in commands]
            end
            process, differences = start_with_spoiled_tables(() -> start_new_server(folder; seed = 1), folder)
            try
                @test isempty(differences)
                send(arguments...; options...) = send_command(folder, arguments...; options...)
                @test [send(command...) for command in commands] == old_answers
                @test filter(startswith("code-"), readdir(folder)) == ["code-2"]
                # The compiler and the tests did all work again. An edit works as before.
                @test contains(last(send("test", "main")), "\"passed\": 7, \"problems\": []")
                @test contains(last(send("explain", "other", "test_wrap()")), "\"passed_in\": 2")
                @test contains(last(send("set", "main"; input = make_own("own"))), "\"errors\": []")
                @test contains(last(send("merge", "main", "other")), "\"errors\": []") && contains(last(send("show", "other")), "function own(")
                # A `collect` makes the table of the open uses again, and the next server reads it.
                send("collect")
            finally
                kill(process, Base.SIGKILL), wait(process)
            end
            # An equal number changes nothing, and a store of a version before these tables is refused.
            numbers = run_store_query(folder, "SELECT COUNT(*), (SELECT COUNT(*) FROM records) FROM states")
            process = start_new_server(folder; seed = 1)
            @test contains(last(send_command(folder, "uses", "main", "Row.width")), "\"open_uses\": [{\"field\": \"Row.width\", \"definitions\": [{\"slot\": \"find_width(Any)\"")
            kill(process, Base.SIGKILL), wait(process)
            @test run_store_query(folder, "SELECT COUNT(*), (SELECT COUNT(*) FROM records) FROM states") == numbers
            run_store_query(folder, "DROP TABLE kept"), run_store_query(folder, "PRAGMA user_version = 106")
            errors = IOBuffer()
            @test !success(pipeline(ignorestatus(`$(get_server_program()) start $folder`); stderr = errors))
            @test contains(String(take!(errors)), "the store has the form 106, which this version of Giulia can not read; use the version that made it, or a new folder")
        end
    end

    # An edit that changes a struct and a method of its name changes the list of its fields and methods two times.
    @testset "the fields of a struct keep the order of its text" begin
        mktempdir() do folder
            with_new_server(folder; seed = 1) do send
                send("set", "main"; input = "struct First\nend\nstruct Second\nend\nstruct Row\n a::Int\n b::First\n c::Int\nend\nfunction Row(value::First)\n return 1\nend")
                @test contains(last(send("bind", "main", "First", "Second")), "\"slot\": \"Row(Second)\"")
            end
            process, differences = start_with_spoiled_tables(() -> start_new_server(folder; seed = 1), folder)
            kill(process, Base.SIGKILL), wait(process)
            @test isempty(differences)
        end
    end

    # A constant whose value is in a row belongs to the number of the computed tables, so a new one needs its place in the list.
    @testset "the constants in the number of the computed tables" begin
        folder = dirname(@__DIR__)
        text = read(joinpath(folder, "server", "ComputedTables.gl"), String)
        listed = Set(found[1] for found in eachmatch(r"(\w+)", match(r"function list_row_constants\(\)(.*?)\nend"s, text)[1]))
        for (path, start) in (("compiler/Question.gl", "ASK_"), ("server/Store.gl", "LIST_"))
            names = [found[1] for found in eachmatch(r"^const (\w+)"m, read(joinpath(folder, path), String)) if startswith(found[1], start)]
            @test !isempty(names) && issubset(names, listed)
        end
    end
end
