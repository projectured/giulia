# The seed: a clone starts from it, and the compiler that the clone makes compiles itself to the same bytes.

load_helpers("NewServerUse")

const ROOT_FOLDER = dirname(@__DIR__)
const SEED_FILES = ["code", "table", "source"]

# A clone compiles the whole server, one time or two times, so its start can take much longer than a request.
const CLONE_START_LIMIT = 600

"""
Make a clone in a folder as a person does: the folders of the source, and a seed. Compile its run process without a version, with the command that the
documents give. Return the path of the program `giulia`.
"""
function make_clone(folder, seed)
    mkpath(folder)
    foreach(name -> cp(joinpath(ROOT_FOLDER, name), joinpath(folder, name)), ("compiler", "server", "runtime"))
    mkpath(joinpath(folder, "seed"))
    foreach(name -> cp(joinpath(seed, name), joinpath(folder, "seed", name)), SEED_FILES)
    sources = filter(endswith(".c"), readdir(joinpath(folder, "runtime"); join = true))
    run(`cc -std=c11 -D_GNU_SOURCE -O2 -rdynamic -o $(joinpath(folder, "giulia")) $sources`)
    return joinpath(folder, "giulia")
end

"""
Start the server of a clone on the store `store` of the clone. Call a function with the folder of the store and the round in which the server got ready, or
return the error of a server that did not start.
"""
function with_clone_server(action, clone)
    store = joinpath(clone, "store")
    errors = joinpath(clone, "errors")
    process = open(pipeline(`$(joinpath(clone, "giulia")) start $store`; stderr = errors))
    limit = Timer(_ -> kill(process, Base.SIGKILL), CLONE_START_LIMIT)
    line = try
        readline(process)
    finally
        close(limit)
    end
    try
        startswith(line, "The server is ready.") || return read(errors, String)
        variables = split(read("/proc/$(getpid(process))/environ", String), '\0')
        round = something(findfirst(startswith("GIULIA_START_ROUND="), variables), 0)
        action(store, round == 0 ? 1 : parse(Int, chopprefix(variables[round], "GIULIA_START_ROUND=")))
        return ""
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

read_seed_files(folder) = [read(joinpath(folder, name)) for name in SEED_FILES]

@testset "the seed" begin
    # The seed in git can be older than the source. It only must compile it. A change that needs a new seed fails here.
    @testset "the seed in git starts a clone of this commit" begin
        mktempdir() do folder
            clone = joinpath(folder, "clone")
            make_clone(clone, joinpath(ROOT_FOLDER, "seed"))
            fault = with_clone_server(clone) do store, round
                @test round <= 3
                @test send_command(store, "branch", "x", "main") == (0, "{\"branch\": \"x\", \"program\": 1}\n")
            end
            @test fault == ""
        end
    end

    @testset "a clone starts from a seed, and its compiler compiles itself to the same bytes" begin
        mktempdir() do folder
            build_seed = joinpath(dirname(get_server_program()), "seed")
            clone = joinpath(folder, "clone")
            make_clone(clone, build_seed)
            second_seed = joinpath(folder, "second-seed")
            fault = with_clone_server(clone) do store, round
                # The seed of the build has another maker, so the new compiler compiled the server again, and got the same code.
                @test round == 2
                @test isfile(joinpath(store, "server", "source"))
                @test send_command(store, "branch", "x", "main") == (0, "{\"branch\": \"x\", \"program\": 1}\n")
                code, answer = send_command(store, "write-seed", "server", second_seed)
                @test code == 0
                @test contains(answer, "\"functions\": ")
                @test read_seed_files(second_seed) == read_seed_files(joinpath(store, "server"))
                again = joinpath(folder, "again")
                @test first(send_command(store, "write-seed", "server", again)) == 0
                @test read_seed_files(again) == read_seed_files(second_seed)
            end
            @test fault == ""
            # The store has its own server now, so a new start compiles nothing.
            @test with_clone_server((store, round) -> (@test round == 1), clone) == ""

            # A clone with this seed makes the code one time, and it is the seed.
            second_clone = joinpath(folder, "second-clone")
            make_clone(second_clone, second_seed)
            fault = with_clone_server(second_clone) do store, round
                @test round == 2
                @test read_seed_files(joinpath(store, "server")) == read_seed_files(second_seed)
            end
            @test fault == ""
        end
    end

    @testset "a clone whose server has an error does not start" begin
        mktempdir() do folder
            clone = joinpath(folder, "clone")
            make_clone(clone, joinpath(dirname(get_server_program()), "seed"))
            usage = joinpath(clone, "server", "Usage.gl")
            write(usage, read(usage, String) * "\nfunction count_usage_lines()\n    return undefined_count + 1\nend\n")
            fault = with_clone_server((store, round) -> nothing, clone)
            @test contains(fault, "the program has errors")
            @test contains(fault, "count_usage_lines()")
            @test !isfile(joinpath(clone, "store", "server", "table"))
        end
    end

    @testset "only the program of a server gives a seed" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = "function wrap(position::Int)\n    return position\nend\n")) == 0
                code, answer = send("write-seed", "main", joinpath(folder, "seed"))
                @test code == 1
                @test contains(answer, "make_state")
                @test !isdir(joinpath(folder, "seed"))
            end
        end
    end
end
