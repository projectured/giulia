# The start of a clone of this commit with the seed in git, and the scripts of the examples. The clone compiles itself until the code stays the same,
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
            # The store has the files of the compiler, and its program reads them for a merge. Each name of these files gets a prefix there. `ParseCodeTest` merges the whole parser, and `RunCodeTest` the whole compiler.
            names = ["parser/groups"; "parser/compiler-groups"; readlines(joinpath(clone, "parser", "compiler-groups"))]
            @test all(name -> read(joinpath(store, name)) == read(joinpath(clone, name)), names)
            code, answer = send_command(store, "merge", "giulia-parser", "x", "--only", "COMPILER_PARSER_LIMIT")
            @test code == 0 && contains(answer, "COMPILER_PARSER_LIMIT")
        end == ""
        # The scripts of the examples: one starts the store of the clone, and the other one builds each example with this store.
        run_script(name, arguments...) = read(`sh $(joinpath(clone, "example", name)) $arguments`, String)
        build_example(name, start...) = run_script("build.sh", store, joinpath(clone, "example", "$name.gl"), joinpath(folder, name), start...)
        store = joinpath(clone, "store")
        server = parse(Int, only(match(r"is ready\. To stop it: kill (\d+)\n$", run_script("start-store.sh", store))))
        try
            @test endswith(run_script("start-store.sh", store), "\n\$ $store/giulia branches\nThe server of $store works already.\n")
            # Four examples have a function `main()`, and none of them changes the branch `main`. A build needs no library of a window.
            foreach(build_example, ("hello", "zero", "hello-window", "mandelbrot"))
            # The script prints each command that it runs.
            commands = [match(r"giulia (\S+)", line)[1] for line in eachline(IOBuffer(build_example("hanoi", "solve_hanoi(Vector{String})"))) if startswith(line, "\$ ")]
            @test commands == ["branch", "set", "build", "delete-branch"]
            build_example("cart", "print_sample_total()")
            # A script edits the program of the Mandelbrot set. A build after an edit compiles only what changed, and nothing for a comment or for an older text.
            counts = [parse(Int, line[1]) for line in eachmatch(r"compiled +(\d+) of 43 functions", run_script("edit-mandelbrot.sh", store, joinpath(folder, "edited")))]
            @test length(counts) == 5 && counts[1] > 10 && counts[2] == 0 && counts[3] in 1:5 && counts[4] == 0 && counts[5] == 1
            @test send_command(store, "show", "main") == (0, "# program 1\n\n")
            # A program with an error gives no file, and leaves no branch.
            write(joinpath(folder, "wrong.gl"), "function main()\n    println(missing_name)\nend\n")
            branches = send_command(store, "branches")
            wrong = `sh $(joinpath(clone, "example", "build.sh")) $store $(joinpath(folder, "wrong.gl")) $(joinpath(folder, "wrong"))`
            @test !success(pipeline(wrong; stdout = devnull, stderr = devnull))
            @test !ispath(joinpath(folder, "wrong"))
            @test send_command(store, "branches") == branches
        finally
            run(`kill $server`)
        end
        # The executables need no server.
        @test read(`$(joinpath(folder, "hello"))`, String) == "Hello, world!\n"
        @test read(`$(joinpath(folder, "zero"))`, String) == ""
        @test read(`$(joinpath(folder, "cart"))`, String) == "The cart costs 16.\n"
        @test read(`$(joinpath(folder, "hanoi")) 3`, String) == """
            Move disk 1 from A to C
            Move disk 2 from A to B
            Move disk 1 from C to B
            Move disk 3 from A to C
            Move disk 1 from B to A
            Move disk 2 from B to C
            Move disk 1 from A to C
            """
    end
end
