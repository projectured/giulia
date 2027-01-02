# The first start of a clone takes the machine code of a function from the seed when the same text for LLVM made it, and compiles the text otherwise. `SeedBlocksTest.gl` tests the file `blocks` alone,
# also with another processor, and `CloneTest` starts a clone from the seed in git.

using Giulia: sha256

load_helpers("CloneUse")

# A small server whose start writes a file into its store. The text for LLVM of `write_mark` has the check of its condition only above the safety level 0.
const MARK_OF_LLVM, MARK_OF_SEED = "from-llvm", "from-seed"
make_marked_server(library) = """
    const LIBC = "libc.so.6"
    const NUMBERS = "$library"

    function write_mark(count::Int)
        requires(count > 0)
        ccall((:give_number, NUMBERS), Int32, ())
        ccall((:system, LIBC), Int32, (Ptr{UInt8},), "echo > $MARK_OF_LLVM")
        ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), "The server is ready.\\n", 21)
        return count
    end

    function make_state()
        return write_mark(1)
    end

    function advance(state::Int)
        ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(10000))
        return state
    end
    """

"Compile a C library whose function gives a number, in the place of the one that is there."
function write_number_library(library, number)
    write("$library.c", "int give_number(void) { return $number; }\n")
    run(`cc -shared -fPIC -o $library.new $library.c`)
    mv("$library.new", library; force = true)
end

"Start the server of a clone on a new store. Return the files of the code that the store got, the mark that the code wrote, and what the start says about the seed."
function start_clone(clone, settings...)
    store = joinpath(clone, "store")
    rm(store; recursive = true, force = true)
    seed, marks = nothing, String[]
    fault = withenv(settings...) do
        with_clone_server(clone) do store, round
            seed = read_seed_files(joinpath(store, "server"))
            append!(marks, filter(mark -> isfile(joinpath(store, mark)), [MARK_OF_LLVM, MARK_OF_SEED]))
        end
    end
    @test fault == ""
    return seed, marks, read(joinpath(clone, "errors"), String)
end

"The bytes of a code with another mark."
mark_code(code) = Vector{UInt8}(replace(String(copy(code)), MARK_OF_LLVM => MARK_OF_SEED))

"""
Give the seed of a clone a file `blocks` for its server: the blocks that a seed of this server in another folder has, with another mark. The code of these blocks goes behind the code of the seed,
which is the server that makes the one of the clone. So the mark of the new server says where its code comes from.
"""
function add_marked_blocks!(clone, small_seed)
    code = read(joinpath(clone, "seed", "code"))
    content = read(joinpath(small_seed, SEED_BLOCKS_FILE))[33:end]
    for number in 1:only(reinterpret(Int64, content[49:56]))
        place = 56 + 48 * (number - 1) + 32
        offset = only(reinterpret(UInt32, content[(place + 1):(place + 4)]))
        content[(place + 1):(place + 4)] = reinterpret(UInt8, [UInt32(offset + length(code))])
    end
    code = [code; mark_code(read(joinpath(small_seed, "code")))]
    write(joinpath(clone, "seed", "code"), code)
    write(joinpath(clone, "seed", SEED_BLOCKS_FILE), [sha256([code; content]); content])
end

"Call a function while a file has other bytes."
function with_changed_file(action, change, path)
    bytes = read(path)
    write(path, change(copy(bytes)))
    try
        action()
    finally
        write(path, bytes)
    end
end

"Change the lowest bit of the byte at a place."
change_byte(place) = bytes -> (bytes[place] ⊻= 0x01; bytes)

"The library of a version of LLVM that made no code of the build, or `nothing`. The start of a clone takes the version of the build, whose seed it has."
function find_other_llvm()
    place = findfirst(!=(Giulia.get_llvm_version().major), list_llvm_numbers())
    return place === nothing ? nothing : "libLLVM-$(list_llvm_numbers()[place]).so"
end

@testset "a clone takes the block of a function from the seed only when nothing that makes the block differs" begin
    mktempdir() do folder
        library = joinpath(folder, "libnumbers.so")
        write_number_library(library, 1)
        clone = make_small_clone(joinpath(folder, "clone"), make_marked_server(library))
        blocks = joinpath(clone, "seed", SEED_BLOCKS_FILE)
        made, marks, line = start_clone(clone)
        @test (marks, line) == ([MARK_OF_LLVM], "")
        # The store keeps no file `blocks`, and a server without the code of the store writes the seed of its branch.
        @test !isfile(joinpath(clone, "store", "server", SEED_BLOCKS_FILE))
        mv(joinpath(clone, "store", "server"), joinpath(folder, "server"))
        small_seed = joinpath(folder, "small-seed")
        with_new_server(send -> (@test first(send("write-seed", "server", small_seed)) == 0), joinpath(clone, "store"))
        @test read_seed_files(small_seed) == made
        add_marked_blocks!(clone, small_seed)
        # The same things: each block comes from the seed, and the rest of the code stays as it is.
        seed, marks, line = start_clone(clone)
        @test marks == [MARK_OF_SEED]
        @test contains(line, r"^The seed gave ([1-9]\d*) of \1 blocks of machine code\. LLVM \d+\.\d+\.\d+ made the seed\.\n$")
        @test seed == [[mark_code(first(made))]; made[2:end]]
        function is_made_by_llvm()
            seed, marks, line = start_clone(clone)
            return (seed, marks) == (made, [MARK_OF_LLVM]) && startswith(line, "The file `blocks` of the seed is damaged")
        end
        gives_no_mark(line) = contains(line, r"^The seed gave \d+ of \d+ blocks of machine code\. LLVM \S+ made the seed, and LLVM \S+ compiled the other blocks\.\n$")
        @testset "a damaged file" begin
            size = filesize(blocks)
            for place in (1, 40, 65, 81, 89, 121, size)
                @test with_changed_file(is_made_by_llvm, change_byte(place), blocks)
            end
            @test with_changed_file(is_made_by_llvm, bytes -> bytes[1:(end - 1)], blocks)
            @test with_changed_file(is_made_by_llvm, change_byte(filesize(joinpath(clone, "seed", "code"))), joinpath(clone, "seed", "code"))
        end
        @testset "another source of the code that makes a block" begin
            change(bytes) = replace(String(bytes), r"^blocks .*$"m => "blocks " * "0"^64)
            seed, marks, line = with_changed_file(() -> start_clone(clone), change, joinpath(clone, "seed", "source"))
            @test (first(seed), marks) == (first(made), [MARK_OF_LLVM])
            @test startswith(line, "The seed gave 0 of ")
        end
        @testset "another safety level" begin
            settings = "GIULIA_SETTINGS" => "safety level=0"
            seed, marks, line = start_clone(clone, settings)
            @test marks == [MARK_OF_LLVM]
            @test gives_no_mark(line)
            @test first(seed) != first(made)
            @test with_changed_file(() -> start_clone(clone, settings), bytes -> UInt8[], blocks) == (seed, marks, "")
        end
        # The text for LLVM of a C function has the version of its library. Each system has another library of C than the one that wrote the seed.
        @testset "another version of a C library" begin
            write_number_library(library, 2)
            other, marks, line = start_clone(clone)
            @test marks == [MARK_OF_SEED]
            @test contains(line, r"^The seed gave ([1-9]\d*) of \1 blocks of machine code\. LLVM \d+\.\d+\.\d+ made the seed\.\n$")
            @test other == [[mark_code(first(made))]; made[2:end]]
        end
        @testset "another version of LLVM" begin
            path = find_other_llvm()
            if path === nothing
                @info "this system has one version of LLVM, so only `SeedBlocksTest.gl` tests another version"
            else
                settings = "GIULIA_LLVM" => path
                seed, marks, line = start_clone(clone, settings)
                @test marks == [MARK_OF_LLVM]
                @test startswith(line, "The seed gave 0 of ") && gives_no_mark(line)
                @test with_changed_file(() -> start_clone(clone, settings), bytes -> UInt8[], blocks) == (seed, marks, "")
            end
        end
    end
end

# The server of a small clone does not choose a version of LLVM. So these tests start the server of the build on a store that has its code, as the store of a clone has the code of its own server.
function make_store_with_server(store)
    seed = joinpath(dirname(get_server_program()), "seed")
    mkpath(joinpath(store, "server"))
    foreach(name -> cp(joinpath(seed, name), joinpath(store, "server", name)), list_seed_files(seed))
    return store
end

"""
Start the server of a store with a value for `GIULIA_LLVM`, and run a test there. Return the first number of the version of LLVM that made the code of the test, the count of the blocks that the store got, and what the start says.
"""
function run_test_of_store(store, library = nothing)
    count_blocks() = isfile(joinpath(store, "store.sqlite")) ? only(only(run_store_query(store, "SELECT COUNT(*) FROM code"))) : 0
    before, errors = count_blocks(), joinpath(store, "errors")
    withenv("GIULIA_LLVM" => library) do
        with_new_server(store; errors) do send
            code, answer = before == 0 ? send("set", "main"; input = "add(x::Int) = x + 1\n\ntest_add() = add(1) == 2\n") : send("test", "main")
            @test code == 0 && contains(answer, "\"passed\": 1")
        end
    end
    machines = run_store_query(store, "SELECT text FROM texts JOIN code ON code.machine = texts.number ORDER BY code.place DESC LIMIT 1")
    return parse(Int, match(r"^LLVM (\d+)\.", only(only(machines)))[1]), count_blocks() - before, read(errors, String)
end

@testset "a server takes the version of LLVM that made its code" begin
    numbers, built = list_llvm_numbers(), Int(Giulia.get_llvm_version().major)
    newest = maximum(numbers)
    mktempdir() do folder
        store = make_store_with_server(joinpath(folder, "store"))
        file = joinpath(store, "server", LLVM_VERSION_FILE)
        @test read(file, String) == string(Giulia.get_llvm_version())
        number, count, line = run_test_of_store(store)
        @test number == built && count > 0 && line == ""
        # The next start compiles nothing, also when the variable names the same version.
        @test run_test_of_store(store)[2:3] == run_test_of_store(store, "libLLVM-$built.so")[2:3] == (0, "")
        # Each other version of the system gives the test new code, and the variable is stronger than the file.
        for other in filter(!=(built), numbers)
            write(file, "$other.1.0")
            @test run_test_of_store(store, "libLLVM-$built.so")[2:3] == (0, "")
            number, count, line = run_test_of_store(store)
            @test number == other && count > 0 && line == ""
        end
    end
    # A store without the file is one of an older server, which took the newest version.
    mktempdir() do folder
        store = make_store_with_server(joinpath(folder, "store"))
        file = joinpath(store, "server", LLVM_VERSION_FILE)
        rm(file)
        @test run_test_of_store(store, "libLLVM-$newest.so")[1] == newest
        @test run_test_of_store(store)[2:3] == (0, "")
        # The system does not have the version of the store any more.
        write(file, "19.1.0")
        number, count, line = run_test_of_store(store)
        @test (number, count) == (newest, 0)
        @test contains(line, r"^LLVM 19\.1\.0 made the code of this store, and the system does not have this version any more\. So LLVM \d+\.\d+\.\d+ compiles each function again\.\n$")
    end
end

@testset "the first start of a clone writes the version of LLVM into the store" begin
    mktempdir() do folder
        library = joinpath(folder, "libnumbers.so")
        write_number_library(library, 1)
        clone = make_small_clone(joinpath(folder, "clone"), make_marked_server(library))
        server, seed = joinpath(clone, "store", "server"), joinpath(clone, "seed")
        read_number() = Int(VersionNumber(read_code_version(server)).major)
        start_clone(clone, "GIULIA_LLVM" => nothing)
        @test read_code_version(server) == read_code_version(seed) == string(Giulia.get_llvm_version())
        for number in list_llvm_numbers()
            start_clone(clone, "GIULIA_LLVM" => "libLLVM-$number.so")
            @test read_number() == number
        end
        # A system without the version of the seed.
        write(joinpath(seed, LLVM_VERSION_FILE), "19.1.0")
        _, _, line = start_clone(clone, "GIULIA_LLVM" => nothing)
        @test line == "" && read_number() == maximum(list_llvm_numbers())
    end
end
