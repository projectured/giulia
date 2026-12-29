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
