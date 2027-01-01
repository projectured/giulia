# A first start of a clone that fails: the error of its server names the function, and the store starts again after the repair. The script of the example compiles
# an older program `giulia` before its start.

load_helpers("CloneUse", "InstanceUse")

# The clone has a server of some small functions, so the start checks only them. `CloneTest` starts a clone with the whole server.
# The server writes the variable `GIULIA_CLONE` that it gets into a file of its store.
const SMALL_SERVER = """
    const LIBC = "libc.so.6"

    function make_state()
        ccall((:system, LIBC), Int32, (Ptr{UInt8},), "printenv GIULIA_CLONE > variable")
        ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), "The server is ready.\\n", 21)
        return 1
    end

    function advance(state::Int)
        ccall((:usleep, LIBC), Int32, (UInt32,), UInt32(10000))
        return state
    end
    """

# The start of this server ends with an error that names the function.
const SERVER_WITH_ERROR = "$SMALL_SERVER\nfunction count_usage_lines()\n    return undefined_count + 1\nend\n"

# With so many functions, a test can stop the start while it makes the program of the branch `server`.
const MANY_FUNCTIONS = join("\nfunction add_$index(x::Int)\n    return x + $index\nend\n" for index in 1:2000)

# A seed names the version of the groups that make a block of machine code.
const BLOCK_FILES = ["Llvm", "CodeBlock", "CallTable", "FrameSizes"]

"Make a clone whose server has the functions of a text."
function make_small_clone(folder, text)
    make_clone(folder, joinpath(dirname(get_server_program()), "seed"))
    write(joinpath(folder, "server", "groups"), join("server/$name.gl\n" for name in [BLOCK_FILES; "Small"]))
    foreach(name -> write(joinpath(folder, "server", "$name.gl"), "const VERSION_OF_$name = 1\n"), BLOCK_FILES)
    write(joinpath(folder, "server", "Small.gl"), text)
    return folder
end

"The number of things in the program of a branch, or `nothing` without the branch, or without a store."
function count_branch_things(store, branch)
    isfile(joinpath(store, "store.sqlite")) || return nothing
    rows = try
        run_store_query(store, "SELECT (SELECT COUNT(DISTINCT thing) FROM changes WHERE changes.program = branches.program) FROM branches WHERE name = ?", branch)
    catch
        # The start did not make the tables yet.
        return nothing
    end
    return isempty(rows) ? nothing : only(only(rows))
end

"Start the server of a clone, and end it with all its copies when a condition holds. A start that ended by itself shows its error."
function end_first_start(condition, clone)
    errors = joinpath(clone, "errors")
    process = open(pipeline(`$(joinpath(clone, "giulia")) start $(joinpath(clone, "store"))`; stderr = errors))
    try
        @test (wait_until(() -> condition() || !process_running(process)), read(errors, String)) == (true, "")
        @test process_running(process)
    finally
        copies = process_running(process) ? [copy.id for copy in list_process_tree(getpid(process))] : Int[]
        kill(process, Base.SIGKILL)
        foreach(id -> ccall(:kill, Cint, (Cint, Cint), id, Base.SIGKILL), copies)
        wait(process)
        # A copy has the lock of the store until its end.
        @test wait_until(() -> !any(id -> ispath("/proc/$id"), copies))
    end
end

@testset "a clone whose server has an error does not start" begin
    mktempdir() do folder
        clone = make_small_clone(joinpath(folder, "clone"), SERVER_WITH_ERROR)
        # Each other clone of the tests has a copy of the program.
        compile_as_documented!(clone)
        @test readchomp(`$(joinpath(clone, "giulia")) runtime-version`) == Giulia.compute_runtime_version()
        fault = with_clone_server((store, round) -> nothing, clone)
        @test contains(fault, "the program has errors")
        @test contains(fault, "count_usage_lines()")
        @test !isfile(joinpath(clone, "store", "server", "table"))
    end
end

"The paths of the programs whose working folder is a folder. The server of a store is one of them."
function list_programs_in(folder)
    paths = String[]
    for id in filter(name -> all(isdigit, name), readdir("/proc"))
        try
            readlink("/proc/$id/cwd") == realpath(folder) && push!(paths, readlink("/proc/$id/exe"))
        catch
            # The process ended, or it belongs to another user.
        end
    end
    return unique(paths)
end

@testset "a store that has its own server runs its own `giulia`" begin
    mktempdir() do folder
        clone = make_small_clone(joinpath(folder, "clone"), SMALL_SERVER)
        store, program, version = joinpath(clone, "store"), joinpath(clone, "giulia"), joinpath(clone, "store", "server", "runtime-version")
        command = joinpath(realpath(clone), "store", "giulia")
        read_variable() = readchomp(joinpath(store, "variable"))
        function check_start()
            fault = with_clone_server(clone) do store, round
                # A person compiles the program of the clone again while the server runs.
                cp(program, "$program.new"; follow_symlinks = true)
                mv("$program.new", program; force = true)
                @test list_programs_in(store) == [command]
            end
            @test fault == ""
            return read(joinpath(clone, "errors"), String)
        end
        @test check_start() == ""
        @test occursin(Regex("^[0-9]+ \\Q$(realpath(clone))/\\E\$"), read_variable())
        @test read(joinpath(store, "tools", "groups")) == read(joinpath(clone, "tools", "groups"))
        # A program with other bytes and the same version, as another C compiler makes it.
        write(program, [read(program); 0x00])
        kept = read(command)
        errors = check_start()
        @test contains(errors, "This start runs $command,")
        @test contains(errors, "`cp $(realpath(clone))/giulia $command`")
        @test read(command) == kept
        write(version, "the version of another source")
        @test check_start() == "This start runs $command, which belongs to the server of this store.\n"
        @test read(command) == kept
        write(version, Giulia.compute_runtime_version())
        @test check_start() == ""
        @test read(command) == read(program)
        # A start over a link finds the program of the store. A folder that a person sets has no effect.
        rm(program)
        symlink(command, program)
        @test withenv(check_start, "GIULIA_CLONE" => "/another/clone/") == ""
        @test read_variable() == ""
    end
end

@testset "a server that another version of `giulia` runs gives a warning, and leaves the `giulia` of the store" begin
    mktempdir() do folder
        mkpath(joinpath(folder, "store", "server"))
        write(joinpath(folder, "store", "server", "runtime-version"), "the version of another source")
        write(joinpath(folder, "store", "giulia"), "the program of the store")
        with_new_server(send -> nothing, joinpath(folder, "store"); errors = joinpath(folder, "errors"))
        @test startswith(read(joinpath(folder, "errors"), String), "Warning: this giulia is not compiled from the source of this server")
        @test read(joinpath(folder, "store", "giulia"), String) == "the program of the store"
    end
end

@testset "a store starts only with a path that is short enough for the socket of the server" begin
    mktempdir() do folder
        # `sun_path` has 108 bytes, with a zero byte at its end.
        limit = 107
        store = joinpath(folder, "s"^(limit - ncodeunits(folder) - ncodeunits("//socket")))
        @test ncodeunits(joinpath(store, "socket")) == limit
        with_new_server(send -> (@test first(send("branches")) == 0), store)
        long_store, errors = store * "s", joinpath(folder, "errors")
        @test run(pipeline(ignorestatus(`$(get_server_program()) start $long_store`); stdout = devnull, stderr = errors)).exitcode == 100
        @test read(errors, String) == "the path of the store is too long: $long_store/socket has 108 bytes, and the path of a socket can have 107\n"
        @test isempty(readdir(long_store))
    end
end

@testset "a program does not see the variables of the start of the server" begin
    mktempdir() do folder
        # The shell gives its number to the server.
        server = `sh -c 'GIULIA_START_ROUND=3 GIULIA_CLONE="$$ /a/clone/" exec "$0" "$@"' $(get_server_program())`
        with_new_server(folder; server) do send
            text = "const LIBC = \"libc.so.6\"\n\nfunction has_variable(name::String)\n    return ccall((:getenv, LIBC), Int, (Ptr{UInt8},), name) != 0\nend\n"
            @test first(send("set", "main"; input = text)) == 0
            @test first(send("start", "main", "work")) == 0
            has_variable(name) = ask_json(send, "evaluate", "work", "has_variable(\"$name\")")["value"]
            @test has_variable.(["GIULIA_SEED", "GIULIA_START_ROUND", "GIULIA_CLONE"]) == ["true", "false", "false"]
        end
    end
end

@testset "the script that starts a store compiles a program `giulia` that is older than its source, and keeps a current one" begin
    mktempdir() do folder
        # The server does not start, so the script ends with its error. `CloneTest` starts a store with it.
        clone = make_small_clone(joinpath(folder, "clone"), SERVER_WITH_ERROR)
        program, errors = joinpath(clone, "giulia"), joinpath(folder, "errors")
        run_script(name) = run(pipeline(ignorestatus(`sh $(joinpath(clone, "example", "start-store.sh")) $(joinpath(folder, name))`); stdout = devnull, stderr = errors)).exitcode
        write(program, "#!/bin/sh\necho the version of an older source\n")
        @test run_script("first") == 1
        @test contains(read(errors, String), "the program has errors")
        @test readchomp(`$program runtime-version`) == Giulia.compute_runtime_version()
        file = stat(program).inode
        @test run_script("second") == 1
        @test stat(program).inode == file
    end
end

@testset "a first start that ends early or is refused leaves no branch `server`, and the next start is a first one" begin
    mktempdir() do folder
        clone = make_small_clone(joinpath(folder, "clone"), SMALL_SERVER * MANY_FUNCTIONS)
        store = joinpath(clone, "store")
        for branch in ("main", "server")
            end_first_start(() -> count_branch_things(store, branch) !== nothing, clone)
            count = count_branch_things(store, "server")
            @test count === nothing || count > 2000
            @test with_clone_server((store, round) -> (@test read(joinpath(clone, "errors"), String) == ""), clone) == ""
            @test count_branch_things(store, "server") > 2000
            rm(store; recursive = true)
        end
        write(joinpath(clone, "server", "Small.gl"), "$SMALL_SERVER\nfunction add_one(x::Int)\n    return x +\nend\n")
        fault = with_clone_server((store, round) -> nothing, clone)
        @test contains(fault, "the server of the clone can not be made: ")
        @test count_branch_things(store, "main") == 0
        @test count_branch_things(store, "server") === nothing
        write(joinpath(clone, "server", "Small.gl"), SMALL_SERVER)
        @test with_clone_server((store, round) -> nothing, clone) == ""
    end
end

@testset "a start fills an empty branch `server`, and says so" begin
    mktempdir() do folder
        clone = make_small_clone(joinpath(folder, "clone"), SMALL_SERVER)
        store = joinpath(clone, "store")
        end_first_start(() -> count_branch_things(store, "main") !== nothing, clone)
        run_store_query(store, "DELETE FROM branches WHERE name = 'server'")
        run_store_query(store, "INSERT INTO branches (name, program) SELECT 'server', program FROM branches WHERE name = 'main'")
        @test count_branch_things(store, "server") == 0
        fault = with_clone_server(clone) do store, round
            @test read(joinpath(clone, "errors"), String) == "The branch server was empty. It has the files of $clone now.\n"
        end
        @test fault == ""
        @test count_branch_things(store, "server") > 2
        # The next start has nothing to repair.
        @test with_clone_server((store, round) -> (@test read(joinpath(clone, "errors"), String) == ""), clone) == ""
    end
end
