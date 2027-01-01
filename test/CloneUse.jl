# A clone of this commit, as a person makes it, and the start of its server.

load_helpers("NewServerUse")

const ROOT_FOLDER = dirname(@__DIR__)
const SEED_FILES = ["code", "table", "source"]
const SEED_BLOCKS_FILE = "blocks"
const SEED_LLVM = 22

"The names of the files of a seed. The seed of a build has no blocks."
list_seed_files(folder) = isfile(joinpath(folder, SEED_BLOCKS_FILE)) ? [SEED_FILES; SEED_BLOCKS_FILE] : SEED_FILES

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
    foreach(name -> cp(joinpath(seed, name), joinpath(folder, "seed", name)), list_seed_files(seed))
    return cp(Giulia.build_runtime(joinpath(ROOT_FOLDER, "build", "giulia")), joinpath(folder, "giulia"))
end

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

"Compile the program `giulia` of a clone with the command that the documents give, in place of its copy."
function compile_as_documented!(clone)
    rm(joinpath(clone, "giulia"))
    run(Cmd(`sh runtime/compile.sh giulia`; dir = clone))
end

"""
Start the server of a clone on the store `store` of the clone. Call a function with the folder of the store and the round in which the server got ready, or
return the error of a server that did not start.
"""
function with_clone_server(action, clone)
    store = joinpath(clone, "store")
    errors = joinpath(clone, "errors")
    process = open(pipeline(addenv(`$(joinpath(clone, "giulia")) start $store`, "GIULIA_SEARCH_EACH" => get_search_of_large_server()); stderr = errors))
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

"The hash of the texts for LLVM of all functions of a seed, which its file `blocks` has. It does not depend on the version of LLVM."
read_texts_hash(folder) = read(joinpath(folder, SEED_BLOCKS_FILE))[33:64]

"""
The variable that lets a server work with LLVM 22, which makes the seed in git, on a computer whose newest version is another one. So the start of a clone takes the blocks of the seed also there. A run with a chosen
library keeps it.
"""
function choose_seed_llvm()
    path = "/usr/lib/x86_64-linux-gnu/libLLVM-$SEED_LLVM.so"
    return "GIULIA_LLVM" => haskey(ENV, "GIULIA_LLVM") || !isfile(path) ? get(ENV, "GIULIA_LLVM", nothing) : path
end

"The version of LLVM that made the blocks of a seed."
read_seed_version(folder) = VersionNumber(rstrip(String(read(joinpath(folder, SEED_BLOCKS_FILE))[65:80])))

"The line of a seed with the hash of the source that it was made from."
read_seed_program(folder) = readline(joinpath(folder, "source"))
