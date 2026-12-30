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
            @test read_rows("SELECT * FROM lines") == [(1, 0, 0), (5, 3, 1)]
            @test isempty(read_rows("SELECT changes.program FROM changes JOIN programs ON programs.number = changes.program WHERE changes.line != programs.line"))
        end
    end

    # Without this, a branch gets one more piece of a line for each merge while others work, until the next `collect`.
    @testset "a new line takes the changes of the small pieces before it" begin
        mktempdir() do parent_folder
            folder, old_folder = joinpath(parent_folder, "store"), joinpath(parent_folder, "old-store")
            mkpath(folder)
            read_rows(query, values...; store = folder) = Tuple.(run_store_query(store, query, values...))
            find_program(branch) = only(only(read_rows("SELECT program FROM branches WHERE name = ?", branch)))
            find_start(program; store = folder) = only(read_rows("SELECT start, start_line FROM lines WHERE line = ?", program; store))
            make_functions(range, value) = join(("function part_$index(x::Int)\n    return x + $value\nend" for index in range), "\n")
            program_of = Dict{String,Int}()
            show_all(send, branches) = Dict(branch => replace(last(send("show", branch, "--numbers")), r"^# program \d+" => "") for branch in branches)
            texts = with_new_server(folder; seed = 1) do send
                edit(branch, text) = (send("set", branch; input = text); program_of[branch] = find_program(branch))
                # The line has two versions of `part_3`, and the newest one holds.
                edit("main", make_functions(1:12, 0)), edit("main", make_functions(3, 8))
                start = program_of["main"]
                # `main` goes on with its line, so `first` starts one, which has only its own changes.
                send("branch", "first", "main"), edit("main", make_functions(1, 1)), edit("first", make_functions(2, 2))
                @test find_start(program_of["first"]) == (start, 1)
                # `early` keeps the first program of `first` and goes on with its line. No branch keeps the second one after `first` and `third` went away below.
                program_of["shared"] = program_of["first"]
                send("branch", "early", "first"), edit("early", make_functions(12, 12)), edit("first", make_functions(11, 11))
                # `second` and `third` start from `first`, which goes on. The piece of `first` is small, so they take its changes, and they go on from its start.
                foreach(branch -> send("branch", branch, "first"), ("second", "third"))
                edit("first", make_functions(3, 3)), edit("second", make_functions(4, 4)), edit("third", make_functions(2, 5))
                # The rows with the text of a function, and those among them that the program did not take from its parent.
                count_texts(branch) = only(only(read_rows("SELECT COUNT(*) FROM changes JOIN texts ON texts.number = version WHERE program = ? AND part = 3 AND text LIKE '%return%'",
                                                          program_of[branch])))
                count_new_texts(branch) = count(((_, part, version),) -> part == 3 && contains(version, "return"), read_new_parts(folder, program_of[branch]))
                for (branch, taken_count) in ("second" => 2, "third" => 1)
                    @test find_start(program_of[branch]) == (start, 1)
                    @test (count_texts(branch), count_new_texts(branch)) == (1 + taken_count, 1)
                end
                # A program with more changes than half of all rows before it takes all of them, and its line goes on from nothing.
                send("branch", "large", "second"), edit("second", make_functions(5, 6)), edit("large", make_functions(6:40, 7))
                @test find_start(program_of["large"]) == (0, 0)
                @test (count_texts("large"), count_new_texts("large")) == (40, 35)
                @test contains(last(send("compare", "main", "second")), "part_5") && !contains(last(send("compare", "third", "first")), "part_4")
                return show_all(send, ("main", "first", "early", "second", "third", "large"))
            end
            read_values(branch) = [parse(Int, found[1]) for found in eachmatch(r"return x \+ (\d+)", texts[branch])]
            make_values(values...) = (all = [0; 0; 8; zeros(Int, 9)]; foreach(((place, value),) -> all[place] = value, values); all)
            @test read_values("main") == make_values(1 => 1) && read_values("early") == make_values(2 => 2, 12 => 12)
            @test read_values("first") == make_values(2 => 2, 11 => 11, 3 => 3) && read_values("third") == make_values(2 => 5, 11 => 11)
            @test read_values("second") == make_values(2 => 2, 11 => 11, 4 => 4, 5 => 6) && read_values("large") == [0; 2; 8; 4; 0; fill(7, 35)]

            # A server of an older version made no table `lines`. Each line then goes on from the parent of its first program.
            mkpath(old_folder)
            foreach(name -> isfile(joinpath(folder, name)) && cp(joinpath(folder, name), joinpath(old_folder, name)), readdir(folder))
            foreach(query -> run_store_query(old_folder, query), ("DROP TABLE lines", "PRAGMA user_version = 2000000000"))
            for store in (folder, old_folder)
                with_new_server(store; seed = 1) do send
                    @test show_all(send, keys(texts)) == texts
                    store == old_folder && @test find_start(program_of["large"]; store) ==
                        only(read_rows("SELECT number, line FROM programs WHERE number = (SELECT parent FROM programs WHERE number = ?)", program_of["large"]; store))
                    foreach(branch -> send("delete-branch", branch), ("first", "third"))
                    send("collect")
                    left = filter(((branch, _),) -> branch ∉ ("first", "third"), texts)
                    @test show_all(send, keys(left)) == left
                    # The parent of the first program of `second` went away. So this program has the changes since the one that `early` keeps, and its line goes on from there.
                    @test (program_of["shared"], program_of["shared"]) in read_rows("SELECT parent, start FROM programs JOIN lines ON lines.line = number"; store)
                    @test isempty(read_rows("SELECT lines.line FROM lines LEFT JOIN programs ON programs.number = start WHERE start != 0 AND programs.line IS NOT start_line"; store))
                    @test read_rows("SELECT line FROM lines ORDER BY line"; store) == read_rows("SELECT number FROM programs WHERE line = number ORDER BY number"; store)
                    foreach(branch -> send("set", branch; input = make_functions(1, 9)), keys(left))
                    @test show_all(send, keys(left)) == Dict(branch => replace(text, r"return x \+ \d+" => "return x + 9"; count = 1) for (branch, text) in left)
                end
            end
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
            @test read_rows("SELECT thing, part, program, version FROM changes WHERE part IN (9, 100, 255) ORDER BY part") == [(thing, part, find_program("main"), thing) for part in (9, 100, 255)]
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

    # The first start changes the mode of the new file, and SQLite refuses this while another program reads the file.
    @testset "a first start waits for a program that reads the store" begin
        mktempdir() do folder
            reader = Giulia.open_database(joinpath(folder, "store.sqlite"))
            foreach(command -> run_query!(reader, command), ("BEGIN", "SELECT COUNT(*) FROM sqlite_master"))
            end_of_read = Timer(_ -> run_query!(reader, "COMMIT"), 0.5)
            process = start_new_server(folder; seed = 1)
            try
                @test !isopen(end_of_read)
                @test contains(last(send_command(folder, "set", "main"; input = make_own("own"))), "\"errors\": []")
            finally
                kill(process, Base.SIGKILL), wait(process), Giulia.close_database!(reader)
            end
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

    # After a start with tables of another version, no program has a check. The first edit checks the newest program, where `measure_box` calls `measure(Any)`. The edit from the older
    # program checks that one, which does not need this call, but the record of `measure_box` names it.
    @testset "an open call that an older program does not need" begin
        mktempdir() do folder
            make_box(type) = "struct Box\n    item::$type\nend"
            older = with_new_server(folder; seed = 1) do send
                answer = last(send("set", "main"; input = make_box("Int") * """

                    function measure(item::Int)
                        return item
                    end
                    function measure(item::String)
                        return length(item)
                    end
                    function measure_box(box::Box)
                        return measure(box.item) == 4
                    end
                    function test_box()
                        return measure_box(Box(4))
                    end
                    """))
                @test contains(last(send("set", "main"; input = make_box("Any"))), "\"errors\": []")
                return match(r"\"program\": (\d+)", answer)[1]
            end
            process, differences = start_with_spoiled_tables(() -> start_new_server(folder; seed = 1), folder)
            try
                @test isempty(differences)
                @test contains(last(send_command(folder, "set", "main"; input = "const LIMIT = 1")), "\"errors\": []")
                @test contains(last(send_command(folder, "set", "main", "--from", older; input = "const LARGEST = 2")), "\"errors\": []")
                @test contains(last(send_command(folder, "test", "main")), "\"passed\": 1, \"problems\": []")
            finally
                kill(process, Base.SIGKILL), wait(process)
            end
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
