# A store for a test, the run process, and the check of the code file.

using Giulia: run_query!, sha256

"Call a function with a new store, and remove the store after it."
function with_store(action)
    mktempdir() do folder
        store = open_store(folder)
        try
            action(store)
        finally
            close_store!(store)
        end
    end
end

"""
Put other bytes in the place of a program that ran. The system refuses a write into the file of a program while any process holds its memory, also when the program ended: the watch of the
memory in `Workers.jl` holds it for the time of a read of `smaps_rollup`. So this function makes a new file.
"""
function replace_program(path, bytes)
    rm(path)
    write(path, bytes)
    chmod(path, 0o700)
end

"The run process for the tests of each process, which is also the program of the server. The first process builds it, and it stays in the folder `build` until a file of `runtime/` changes."
const get_runtime_path = OncePerProcess{String}() do
    folder = joinpath(dirname(@__DIR__), "build")
    Giulia.with_folder_lock(() -> build_runtime(joinpath(folder, "giulia")), folder)
end

"Make the code that some tests reach, and run the tests."
function compile_and_run_tests(runtime_path, store, checked, tests; options...)
    code = use_code!(store, checked, find_reached_slots(checked.checks, tests), [Giulia.TEST_SIGNATURE])
    try
        return run_tests(runtime_path, store, checked, code, tests; options...)
    finally
        release_code!(store, code)
    end
end

"The faults in the code file: blocks that share a place, and blocks with other bytes than the compiler made."
function find_code_faults(store)
    rows = run_query!(store.database, "SELECT key, offset, size, hash FROM code ORDER BY offset")
    bytes = read(store.code_path)
    faults = ["$key has other bytes" for (key, offset, size, hash) in rows if bytes2hex(sha256(bytes[offset-7:offset+size])) != hash]
    ends = [offset + size for (_, offset, size, _) in rows]
    return append!(faults, [rows[index][1] * " has a place of another block" for index in 2:length(rows) if rows[index][2] - 8 < ends[index-1]])
end

"The code files in the folder of a store of the server in the language, in the order of their numbers."
list_code_files(folder) = sort!(filter(startswith("code-"), readdir(folder)); by = name -> parse(Int, chopprefix(name, "code-")))

"The path of the code file of a store of the server in the language, when no request holds an older one."
get_code_path(folder) = joinpath(folder, only(list_code_files(folder)))

"The blocks of a store of the server in the language whose bytes are not those of their row, or whose place is in another block."
function find_block_faults(folder)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    rows = try
        run_query!(database, "SELECT answer, place, size, hash FROM code ORDER BY place")
    finally
        Giulia.close_database!(database)
    end
    bytes = read(get_code_path(folder))
    hash(block) = Int(Giulia.CompilerInJulia.compute_text_hash(String(block)) >>> 1)
    faults = ["$answer has other bytes" for (answer, place, size, stored) in rows if hash(bytes[place-7:place+size]) != stored]
    return append!(faults, ["$(rows[index][1]) has a place of another block" for index in 2:length(rows) if rows[index][2] - 8 < rows[index-1][2] + rows[index-1][3]])
end

"The code of a stored block, whose start has the size of the code and that of the sizes of its frames."
get_block_code(block) = block[9:8+first(reinterpret(UInt32, block[1:8]))]
