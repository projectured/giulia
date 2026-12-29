# A clone of this commit, as a person makes it, and the start of its server.

load_helpers("NewServerUse")

const ROOT_FOLDER = dirname(@__DIR__)
const SEED_FILES = ["code", "table", "source"]

# A clone compiles the whole server, one time or two times, so its start can take much longer than a request.
const CLONE_START_LIMIT = 600

"""
Make a clone in a folder as a person does: the folders of the source, a seed, and the program `giulia`, whose path it returns. The program is a copy of that of the
build, because a compile costs 43 G instructions. `compile_as_documented!` compiles it in the clone.
"""
function make_clone(folder, seed)
    mkpath(folder)
    foreach(name -> cp(joinpath(ROOT_FOLDER, name), joinpath(folder, name)), ("compiler", "server", "runtime", "example", "tools", "parser"))
    mkpath(joinpath(folder, "seed"))
    foreach(name -> cp(joinpath(seed, name), joinpath(folder, "seed", name)), SEED_FILES)
    return cp(Giulia.build_runtime(joinpath(ROOT_FOLDER, "build", "giulia")), joinpath(folder, "giulia"))
end

"Compile the program `giulia` of a clone with the command that the documents give, in place of its copy."
function compile_as_documented!(clone)
    rm(joinpath(clone, "giulia"))
    run(Cmd(`sh runtime/compile.sh giulia`; dir = clone))
end

"""
Start the server of a clone on the store `store` of the clone. Call a function with the folder of the store and the round in which the server got ready, or
return the error of a server that did not start.

The server searches for free memory as often as that of a person, because the setting `GIULIA_SEARCH_EACH` of the tests makes the compile of the whole server 15 %
more expensive. With `GIULIA_SEARCH_IN_CLONE=1`, as in the run of each night, it searches as often as the servers of the other tests.
"""
function with_clone_server(action, clone)
    store = joinpath(clone, "store")
    errors = joinpath(clone, "errors")
    search_each = get(ENV, "GIULIA_SEARCH_IN_CLONE", "") == "1" ? ENV["GIULIA_SEARCH_EACH"] : nothing
    process = open(pipeline(addenv(`$(joinpath(clone, "giulia")) start $store`, "GIULIA_SEARCH_EACH" => search_each); stderr = errors))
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
