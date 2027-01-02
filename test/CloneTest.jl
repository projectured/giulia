# The start of a clone of this commit with the seed in git, and a build of an example with its store. The clone compiles itself until the code stays the same,
# `write-seed` writes the code of its store, and a new start of a store with its own server compiles nothing.

load_helpers("CloneUse")

"Start a clone in a folder, write its seed, start it again, and build an example with its store."
function check_clone(folder)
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
        # A seed of this source: the compiler of the clone gives the same text for LLVM for each function, also when the machine code came from the seed and
        # when this system has another library of C.
        git_seed = joinpath(ROOT_FOLDER, "seed")
        made_version = read_seed_version(git_seed)
        @test contains(read(joinpath(ROOT_FOLDER, "server", "make-seed.sh"), String), "llvm=libLLVM-$(made_version.major).so\n")
        @test read_code_version(git_seed) == string(made_version)
        use = match(r"^The seed gave (\d+) of (\d+) blocks of machine code\. LLVM (\S+) made the seed(?:, and LLVM (\S+) compiled the other blocks)?\.\n$", read(joinpath(clone, "errors"), String))
        @test use !== nothing
        if read_seed_program(git_seed) == read_seed_program(written_seed)
            @test read_texts_hash(written_seed) == read_texts_hash(git_seed)
            # With the version of LLVM that made the seed, LLVM compiles nothing.
            use[4] in (nothing, use[3]) && @test use[1] == use[2]
            # A system with this version and newer ones takes this version. The server of an older seed can take another one.
            used_version = VersionNumber(read_code_version(joinpath(store, "server")))
            haskey(ENV, "GIULIA_LLVM") || @test used_version.major == (made_version.major in list_llvm_numbers() ? made_version.major : maximum(list_llvm_numbers()))
        end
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
    # The scripts of the examples: one starts the store of the clone, and the other one builds an example with this store. `ExampleTest` has the other examples.
    run_script(name, arguments...) = read(`sh $(joinpath(clone, "example", name)) $arguments`, String)
    store = joinpath(clone, "store")
    server = parse(Int, only(match(r"is ready\. To stop it: kill (\d+)\n$", run_script("start-store.sh", store))))
    try
        @test endswith(run_script("start-store.sh", store), "\n\$ $store/giulia branches\nThe server of $store works already.\n")
        run_script("build.sh", store, joinpath(clone, "example", "hello.gl"), joinpath(folder, "hello"))
    finally
        run(`kill $server`)
    end
    # The executable needs no server.
    @test read(`$(joinpath(folder, "hello"))`, String) == "Hello, world!\n"
end

# The seed in git can be older than the source. It only must compile it. A change that needs a new seed fails here.
@testset "the seed in git starts a clone of this commit" begin
    mktempdir() do folder
        check_clone(folder)
    end
end
