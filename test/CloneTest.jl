# The start of a clone of this commit with the seed in git, and the script of the example. The clone compiles itself until the code stays the same,
# `write-seed` writes the code of its store, and a new start of a store with its own server compiles nothing.

load_helpers("CloneUse")

# The seed in git can be older than the source. It only must compile it. A change that needs a new seed fails here.
@testset "the seed in git starts a clone of this commit" begin
    mktempdir() do folder
        clone = joinpath(folder, "clone")
        make_clone(clone, joinpath(ROOT_FOLDER, "seed"))
        # The check of a merge from the parser needs only one name, and a store compiles the whole parser for it. The list of the compiler names each file of the parser.
        write(joinpath(clone, "parser", "groups"), "parser/Small.gl\n")
        write(joinpath(clone, "parser", "compiler-groups"), read(joinpath(clone, "parser", "compiler-groups"), String) * "parser/Small.gl\n")
        write(joinpath(clone, "parser", "Small.gl"), "const PARSER_LIMIT = 7\n")
        fault = with_clone_server(clone) do store, round
            # The clone is ready when a round gives the code of the round before it.
            @test 2 <= round <= 3
            @test send_command(store, "branch", "x", "main") == (0, "{\"branch\": \"x\", \"program\": 1}\n")
            @test isfile(joinpath(store, "server", "source"))
            @test read(joinpath(store, "server", "runtime-version"), String) == Giulia.compute_runtime_version()
            written_seed = joinpath(folder, "written-seed")
            code, answer = send_command(store, "write-seed", "server", written_seed)
            @test code == 0
            @test contains(answer, "\"functions\": ")
            @test read_seed_files(written_seed) == read_seed_files(joinpath(store, "server"))
        end
        @test fault == ""
        # The store has its own server now, so a new start compiles nothing.
        @test with_clone_server(clone) do store, round
            @test round == 1
            # The store has the files of the compiler, and its program reads them for a merge. Each name of these files gets a prefix there. `ParseCodeTest` merges the whole parser, and `RunCodeProgramTest` the whole compiler.
            names = ["parser/groups"; "parser/compiler-groups"; readlines(joinpath(clone, "parser", "compiler-groups"))]
            @test all(name -> read(joinpath(store, name)) == read(joinpath(clone, name)), names)
            code, answer = send_command(store, "merge", "giulia-parser", "x", "--only", "COMPILER_PARSER_LIMIT")
            @test code == 0 && contains(answer, "COMPILER_PARSER_LIMIT")
        end == ""
        # The script of the example makes an executable in the store of the clone, whose branch `main` is still empty.
        output = read(`sh $(joinpath(clone, "example", "hanoi.sh")) $clone 3`, String)
        @test endswith(output, """
            Move disk 1 from A to C
            Move disk 2 from A to B
            Move disk 1 from C to B
            Move disk 3 from A to C
            Move disk 1 from B to A
            Move disk 2 from B to C
            Move disk 1 from A to C
            """)
        # A second run would add the same functions to the program again, so it names the executable.
        errors = joinpath(folder, "errors")
        @test run(pipeline(ignorestatus(`sh $(joinpath(clone, "example", "hanoi.sh")) $clone 5`); stderr = errors)).exitcode == 2
        @test contains(read(errors, String), "run it with $clone/hanoi 5")
    end
end
