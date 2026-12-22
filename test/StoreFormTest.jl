# The form of the data that somebody made. It only grows, so each later version of the server reads the stores of this one.

load_helpers("NewServerUse")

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
            for part in (8, 100, 255)
                read_rows("INSERT INTO changes VALUES (?, ?, ?, ?, ?)", thing, part, find_program("main"), line, thing)
            end
            ask("set", "main"; input = make_own("own")), ask("set", "main"; input = make_own("other"))
            @test collect_programs(ask) == (2, 2)
            read_rows("DELETE FROM kept")
            @test collect_programs(ask) == (1, 1)
            @test read_rows("SELECT thing, part, program, version FROM changes WHERE part > 7 ORDER BY part") == [(thing, part, find_program("main"), thing) for part in (8, 100, 255)]
            @test contains(show("main"), "return x + 3") && contains(show("main"), "function other(")

            # A new branch never has the number of an old one, also when it has its name.
            read_numbers() = Dict(read_rows("SELECT name, number FROM branches"))
            ask("branch", "agent-a", "main")
            number = read_numbers()["agent-a"]
            ask("delete-branch", "agent-a"), ask("branch", "agent-a", "main")
            @test read_numbers() == Dict("main" => 1, "agent-a" => number + 1)
        end
    end
end
