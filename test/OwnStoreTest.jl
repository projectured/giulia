# The store of a program that compiles new code: what `giulia build` writes into the file and into the store, what the program finds there, and what `collect` keeps for it.

load_helpers("NewServerUse", "ExecutableComparison")

"""
A program that opens its own store, and looks at it again for each byte of its input. Each look writes a line: the number of the program of the build, that of the last slot that
the program knows, and the count of the things that the store has for this program, or the reason why the program can not use the store.
"""
const OWN_STORE_PROGRAM = join(("# group $path\n" * read(joinpath(dirname(@__DIR__), path), String)
                                for path in ("compiler/Text.gl", "compiler/TextTable.gl", "server/System.gl", "server/Database.gl", "server/OwnStore.gl")), "\n") * """
    # group main.gl
    const STORE_FILE = "store.sqlite"

    function describe_look(own::OwnStore)
        reason = start_reading_own_store!(own)
        if reason != ""
            return reason
        end
        number = make_number_text(own.program)
        things = read_first_number(own.database, combine_texts(["SELECT COUNT(*) FROM changes WHERE part = 3 AND program = ", number]))
        end_reading_own_store!(own)
        return combine_texts(["program ", number, ", last slot ", make_number_text(own.last_slot), ", things ", make_number_text(things)])
    end

    function look()
        own = open_own_store()
        byte = make_bytes(1)
        while read_bytes!(0, byte, 1, 1) == 1
            write_text(1, combine_texts([describe_look(own), "\\n"]))
        end
        close_own_store!(own)
    end

    function greet()
        write_text(1, "hello\\n")
    end

    function test_without_file()
        declares(outside_effect)
        return describe_look(open_own_store()) == "this program has no store, because `giulia build` did not make its file"
    end
    """

"Start a program, and return it with a function that lets it look at its store and gives its line."
function start_looking(path)
    program = open(`$path`, "r+")
    return program, () -> (write(program, "x"); flush(program); with_time_limit(() -> readline(program), program))
end

"Let a new process of a program look at its store one time."
look_once(path) = chomp(read(pipeline(IOBuffer("x"), `$path`), String))

"The rows of the table with the builds: the path, the program, and whether the store still has this program."
list_builds(folder) = run_store_query(folder, "SELECT path, program, program IN (SELECT number FROM programs) FROM builds ORDER BY number")

find_main_program(folder) = only(only(run_store_query(folder, "SELECT program FROM branches WHERE name = 'main'")))

const MISSING_BUILD = "does not have the build of this program any more, so build the program again"

@testset "the store of a program that compiles new code" begin
    mktempdir() do folder
        store, path, other = joinpath(folder, "store"), joinpath(folder, "look"), joinpath(folder, "moved")
        mkdir(store)
        with_new_server(store) do send
            code, answer = send("set", "main"; input = OWN_STORE_PROGRAM)
            @test code == 0
            code == 0 || (println(answer); return)
            code, tests = send("test", "main")
            @test code == 0
            code == 0 || (println(last(split(answer, "\"errors\"")), tests); return)
            build(path, start = "look()") = (found = send("build", "main", start, path); first(found) == 0 || println(last(found)); first(found) == 0)

            @testset "only a program that opens its own store has the part in its file and a row in the store" begin
                greet_path = joinpath(folder, "greet")
                @test build(greet_path, "greet()") && read(`$greet_path`, String) == "hello\n"
                bytes = read(greet_path)
                list = only(reinterpret(Int, bytes[end-15:end-8]))
                code_place, code_size = reinterpret(Int, bytes[list+1:list+56])[6:7]
                @test length(bytes) == code_place + code_size + 16
                @test isempty(list_builds(store))
            end

            @testset "the run process of such a program is the file `giulia`, which looks for its libraries beside the program" begin
                @test build(path)
                bytes = read(path)
                run_process = String(bytes[1:only(reinterpret(Int, bytes[end-15:end-8]))])
                @test run_process == replace(String(read(get_server_program())), "/giulia/no-lib" => raw"$ORIGIN/../lib"; count = 1)
                @test first(send("collect")) == 0
                rm(path)
                @test first(send("collect")) == 0 && isempty(list_builds(store))
            end

            first_program = find_main_program(store)
            @testset "a program finds the store that built it, and a second build is the same one" begin
                @test build(path) && list_builds(store) == [[path, first_program, 1]]
                bytes = read(path)
                @test build(path) && read(path) == bytes && length(list_builds(store)) == 1
                @test startswith(look_once(path), "program $first_program, last slot ")
            end

            program, look = start_looking(path)
            line = look()
            @test line == look_once(path) && !endswith(line, "things 0")
            @testset "the program stays after an edit and a `collect`, also when no branch has it" begin
                @test first(send("set", "main"; input = "function greet()\n    write_text(1, \"good morning\\n\")\nend\n\nfunction test_new()\n    return 1 + 1 == 2\nend")) == 0
                @test first(send("test", "main")) == 0
                @test find_main_program(store) != first_program && look() == line
                @test first(send("collect")) == 0
                @test list_builds(store) == [[path, first_program, 1]]
                # A new process knows the slots that came with the edit, and the old one does not.
                @test startswith(look(), "program $first_program, last slot ") && split(look(), ", ")[2] == split(line, ", ")[2]
                @test startswith(look_once(path), "program $first_program, ") && split(look_once(path), ", ")[2] != split(line, ", ")[2]
            end

            @testset "after a new build at the same path, the old process has its store until the next `collect`" begin
                @test build(path) && length(list_builds(store)) == 2
                second_program = find_main_program(store)
                @test startswith(look(), "program $first_program, ") && startswith(look_once(path), "program $second_program, ")
                @test first(send("collect")) == 0
                @test list_builds(store) == [[path, second_program, 1]]
                @test look() == "the store in $store $MISSING_BUILD"
                @test startswith(look_once(path), "program $second_program, ")
            end
            close(program)

            @testset "a file that moved has its store until the next `collect`" begin
                mv(path, other)
                @test startswith(look_once(other), "program ")
                @test first(send("collect")) == 0
                @test isempty(list_builds(store)) && look_once(other) == "the store in $store $MISSING_BUILD"
                @test build(path) && startswith(look_once(path), "program ")
            end
        end

        @testset "a program without its store, and with another store in its place" begin
            mv(store, store * "-old")
            @test look_once(path) == "there is no store in $store, which built this program"
            mkdir(store)
            with_new_server(store) do send
                @test look_once(path) == "the store in $store $MISSING_BUILD"
                # A store of a version of Giulia that does not know builds.
                run_store_query(store, "DROP TABLE builds")
                @test look_once(path) == "the store in $store $MISSING_BUILD"
            end
            rm(store; recursive = true)
            mv(store * "-old", store)
            @test startswith(look_once(path), "program ")
        end
    end
end

"The program above, whose start also calls a function that the run selects. `count_shapes` calls it too, and it opens no store."
const CHANGING_PROGRAM = OWN_STORE_PROGRAM * """

    abstract type Shape end

    struct Dot <: Shape
        size::Int
    end

    struct Line <: Shape
        size::Int
    end

    function measure(dot::Dot)::Int
        return dot.size + 1
    end

    function measure(line::Line)::Int
        return 2 * line.size
    end

    function make_shape(size::Int)::Shape
        if size > 3
            return Line(size)
        end
        return Dot(size)
    end

    function count_shapes()::Int
        return measure(make_shape(2)) + measure(make_shape(5))
    end

    function make_adder(size::Int)
        return number::Int -> number + size
    end

    function add_twice(size::Int)::Int
        add = make_adder(size)
        return add(add(1))
    end

    function look_at_shapes()::Int
        look()
        return count_shapes() + add_twice(3)
    end
    """

"The rows of `build_readers`: what was read, and by whom."
list_build_readers(folder) = Set(Tuple.(run_store_query(folder, "SELECT question, reader FROM build_readers")))

const ASK_CLOSURE = 35
const ASK_LAYOUT = 10

"""
Which closures the codes of the last build hold, as rows of `build_readers`. A kept build has the size of each of its lists before the list: the second one has five numbers for each function, with
the number of its code in the second place, and the third one has the names of the slots.
"""
function list_held_closures(folder)
    lists = Int.(reinterpret(Int32, Vector{UInt8}(only(only(run_store_query(folder, "SELECT lists FROM kept_builds ORDER BY rowid DESC LIMIT 1"))))))
    entries = 6 + lists[5]
    slots = entries + lists[entries] + 1
    text(number) = only(only(run_store_query(folder, "SELECT text FROM texts WHERE number = ?", number)))
    pairs = Set{Tuple{Int,Int}}()
    for index in 1:lists[slots]
        slot = lists[slots+index]
        head = first(split(text(lists[entries+5(index-1)+2]), "; the description of"; limit = 2))
        for found in eachmatch(r"\d+:(?:[a-z]+ )?(Closure \{\d+, [^{}]*\})", first(split(head, "\ndefine "; limit = 2)))
            closure = only(only(run_store_query(folder, "SELECT number FROM texts WHERE text = ?", String(found[1]))))
            push!(pairs, (KIND_ROOM * closure + ASK_CLOSURE, KIND_ROOM * slot + (startswith(text(slot), "select ") ? 40 : 14)))
        end
    end
    return pairs
end

"What the answers without a state read, as `list_build_readers`, without versions of the compiler and settings, which no edit changes."
function list_unstated_reads(folder)
    rows = run_store_query(folder, "SELECT question, reads FROM records WHERE number NOT IN (SELECT record FROM states UNION SELECT 0 - record FROM states)")
    pairs = Set{Tuple{Int,Int}}()
    for (reader, reads) in rows, read in reinterpret(Int32, Vector{UInt8}(reads))[1:2:end]
        read % KIND_ROOM in (3, 4, 8) || push!(pairs, (Int(read), reader))
    end
    return pairs
end

@testset "the store knows what the code of a program with an own store read" begin
    mktempdir() do folder
        store, path, other = joinpath(folder, "store"), joinpath(folder, "look"), joinpath(folder, "count")
        mkdir(store)
        with_new_server(store) do send
            send_all(commands...; options...) = ((code, answer) = send(commands...; options...); code == 0 || println(answer); code == 0)
            has_readers() = only.(run_store_query(store, "SELECT has_readers FROM builds ORDER BY number"))
            count_direct(table, column) = only(only(run_store_query(store, "SELECT COUNT(DISTINCT $column) FROM $table WHERE $column % $KIND_ROOM = 40")))
            edit = "function measure(dot::Dot)::Int\n    return dot.size + 100\nend\n"
            @test send_all("set", "main"; input = CHANGING_PROGRAM)

            @testset "the build of another program writes no row" begin
                @test send_all("build", "main", "count_shapes()", other) && count_direct("records", "question") > 0
                @test isempty(list_build_readers(store)) && isempty(has_readers())
            end

            @testset "a build has the rows of each answer, also of one that the other build made" begin
                @test send_all("build", "main", "look_at_shapes()", path) && has_readers() == [1]
                rows = list_build_readers(store)
                held = list_held_closures(store)
                # The code of the closure, `add_twice`, which has a copy of `make_adder`, and `look_at_shapes`, which has a copy of `add_twice`.
                @test length(held) == 3 && length(unique(first.(collect(held)))) == 1
                @test count_direct("records", "question") == count_direct("build_readers", "reader") && rows == union(list_unstated_reads(store), held)
                @test count_direct("readers", "reader") == 0
                run_store_query(store, "DELETE FROM build_readers")
                run_store_query(store, "DELETE FROM kept_builds")
                @test send_all("build", "main", "look_at_shapes()", path) && list_build_readers(store) == rows
            end

            @testset "an edit in the server and a second build change only what they need" begin
                rows = list_build_readers(store)
                @test send_all("build", "main", "look_at_shapes()", path) && list_build_readers(store) == rows && has_readers() == [1]
                @test send_all("set", "main"; input = edit) && list_build_readers(store) == rows
            end

            @testset "`collect` keeps the answers and the rows of the last build of each file" begin
                # The code of the selection holds a copy of the small method, so the edit gives it a second record.
                count_versions() = only(only(run_store_query(store, "SELECT MAX(count) FROM (SELECT COUNT(*) AS count FROM records WHERE question % $KIND_ROOM = 40 GROUP BY question)")))
                rows = list_build_readers(store)
                @test send_all("collect")
                kept = list_build_readers(store)
                @test issubset(kept, rows) && issubset(list_unstated_reads(store), kept) && count_versions() == 1
                # The build also asks for the names of the fields of each type, for new code. No code reads these layouts, so an edit needs neither them nor an answer that only they read.
                gone = collect(setdiff(rows, kept))
                @test all(((read, reader),) -> reader % KIND_ROOM == ASK_LAYOUT || reader in first.(gone), gone) && isdisjoint(last.(gone), first.(collect(kept)))
                @test send_all("build", "main", "look_at_shapes()", path) && has_readers() == [1, 1] && count_versions() == 2
                @test issubset(list_unstated_reads(store), list_build_readers(store))
                @test send_all("collect") && has_readers() == [1] && count_versions() == 1
                @test issubset(list_unstated_reads(store), list_build_readers(store)) && count_direct("build_readers", "reader") > 0
                rm(path)
                @test send_all("collect") && isempty(list_build_readers(store)) && isempty(list_unstated_reads(store))
            end

            @testset "a build at another safety level says that it has no rows" begin
                @test send_all("build", "main", "look_at_shapes()", path, "--safety", "1") && has_readers() == [0] && isempty(list_build_readers(store))
            end

            # Each build has the bytes of a build that uses nothing of the last one, and all of its rows. It can have more: it compares the result type of each changed function with that in the last build.
            # The last build of a branch can be that of another branch.
            @testset "a build after $name writes the rows that it lacks" for (name, branch, command, text) in [
                    ("an edit of a closure", "main", ["set", "main"], "function make_adder(size::Int)\n    return number::Int -> number - size\nend\n"),
                    ("a new closure", "main", ["set", "main"], "function add_twice(size::Int)::Int\n    add = make_adder(size)\n    take = number::Int -> add(number) * size\n    return take(add(1))\nend\n"),
                    ("an edit that leaves a function out", "main", ["set", "main"], "function add_twice(size::Int)::Int\n    return size + 2\nend\n"),
                    ("a new branch", "side", ["branch", "side", "main"], ""),
                    ("an edit on the branch", "side", ["set", "side"], "function add_twice(size::Int)::Int\n    return make_adder(size)(2) + make_adder(1)(size)\nend\n"),
                    ("another edit of the first branch", "main", ["set", "main"], "function measure(line::Line)::Int\n    return 3 * line.size\nend\n"),
                    ("a merge", "main", ["merge", "side", "main"], "")]
                rows = list_build_readers(store)
                @test send_all(command...; input = text) && send_all("build", branch, "look_at_shapes()", path)
                new_rows, bytes = list_build_readers(store), read(path)
                run_store_query(store, "DELETE FROM build_readers")
                @test send_all("build", branch, "look_at_shapes()", path) && isempty(list_build_readers(store)) && read(path) == bytes
                run_store_query(store, "DELETE FROM kept_builds")
                @test send_all("build", branch, "look_at_shapes()", path) && read(path) == bytes
                complete_rows = union(rows, list_build_readers(store))
                @test issubset(complete_rows, new_rows) && all(((read, reader),) -> reader % KIND_ROOM == ASK_RESULT_TYPE, setdiff(new_rows, complete_rows))
                @test issubset(list_held_closures(store), new_rows)
            end
        end
    end
end
