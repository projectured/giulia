# The store holds the definitions, the programs, the branches and the machine code. A definition, a
# program and a block of code never change. An edit adds definitions and one program, and it moves
# one branch.

struct StoreException <: Exception
    message::String
end

Base.showerror(io::IO, exception::StoreException) = print(io, "StoreException: ", exception.message)

"""
The machine code that a process uses: the offset of each function by its slot, and the offset of the code for each
signature. `compiled` holds the slots whose code was made for this use. `collect_garbage!` leaves the code of `keys`
in its place until `release_code!`.
"""
struct CodeUse
    keys::Set{String}
    offsets::Dict{String,Int}
    callers::Vector{Int}
    compiled::Vector{String}
end

"""
Machine code that a task makes now. `result` is the block of code, or the exception that stopped the compiler.
"""
mutable struct CompileWork
    const key::String
    const write_text::Function                    # writes the LLVM text
    const done::Base.Event
    result::Union{Vector{UInt8},Exception,Nothing}
end

"""
A store in a folder on disk. One process at a time can open it. The machine code is in a file of its
own, so that each process can map this file as shared memory.

Many tasks use a store. A task holds `lock` while it uses the database or a field below it.
"""
struct Store
    lock::ReentrantLock
    database::Database
    code_path::String
    code_file::IOStream
    # What this process read: the definitions by hash, the number of each slot, the place of the code
    # of each key, and the places without code in their order. A change that fails empties the last three.
    definitions::Dict{String,Definition}
    slot_numbers::Dict{String,Int}
    code_offsets::Dict{String,Int}
    free_places::Vector{UnitRange{Int}}
    # What the tasks do now.
    compile_works::Dict{String,CompileWork}
    code_uses::Base.IdSet{CodeUse}
end

# `programs.parent` is the program that `changes` counts from. A change without a definition removes the
# slot. `origins` holds each program that a program was made from: its parent, and for a merge also the
# other one. The number of a program is greater than those of its origins. `test_runs` holds each set of
# slots that ran for a test, where `test` is the key of the test. `results` has an outcome for one set of
# keys in these slots.
const STORE_VERSION = 2
const STORE_TABLES = """
    PRAGMA locking_mode = EXCLUSIVE;
    PRAGMA journal_mode = WAL;
    PRAGMA synchronous = NORMAL;
    PRAGMA user_version = $STORE_VERSION;
    CREATE TABLE IF NOT EXISTS slots (number INTEGER PRIMARY KEY, slot TEXT NOT NULL UNIQUE);
    CREATE TABLE IF NOT EXISTS definitions (hash TEXT PRIMARY KEY, text TEXT NOT NULL) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS programs (number INTEGER PRIMARY KEY AUTOINCREMENT, parent INTEGER);
    CREATE TABLE IF NOT EXISTS origins (program INTEGER, origin INTEGER, PRIMARY KEY (program, origin)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS changes (program INTEGER, slot INTEGER, definition TEXT, PRIMARY KEY (program, slot)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS branches (name TEXT PRIMARY KEY, program INTEGER NOT NULL) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS code (key TEXT PRIMARY KEY, offset INTEGER NOT NULL, size INTEGER NOT NULL, hash TEXT NOT NULL) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS test_runs (number INTEGER PRIMARY KEY, test TEXT NOT NULL, slots TEXT NOT NULL, UNIQUE (test, slots));
    CREATE TABLE IF NOT EXISTS results (run INTEGER, keys TEXT, outcome INTEGER NOT NULL, PRIMARY KEY (run, keys)) WITHOUT ROWID;
    """

"""
Open the store in a folder, and make it when it does not exist. A new store has the branch `main`
with an empty program.
"""
function open_store(folder::String)
    mkpath(folder)
    database = open_database(joinpath(folder, "store.sqlite"))
    version = only(only(run_query!(database, "PRAGMA user_version")))
    is_new = isempty(run_query!(database, "SELECT 1 FROM sqlite_master LIMIT 1"))
    is_new || version == STORE_VERSION || throw(StoreException("the store has the form $version, and this version of Giulia needs the form $STORE_VERSION"))
    run_commands!(database, STORE_TABLES)
    code_path = joinpath(folder, "code")
    code_file = open(code_path; read = true, write = true, create = true)
    wait_for_old_processes(code_file)
    store = Store(ReentrantLock(), database, code_path, code_file, Dict(), Dict(), Dict(), [], Dict(), Base.IdSet{CodeUse}())
    remove_damaged_code!(store)
    run_transaction!(database) do
        if isempty(run_query!(database, "SELECT 1 FROM programs LIMIT 1"))
            run_query!(database, "INSERT INTO branches VALUES ('main', ?)", add_program!(store, Int[], Dict()))
        end
    end
    return store
end

# Each process that uses the code file has a shared lock of it. A program of the last server ends soon after that
# server. Until then, this server must not write into the places of its code.
function wait_for_old_processes(code_file::IOStream)
    exclusive, without_wait, release = 2, 4, 8
    set_lock(kind) = (@ccall flock(fd(code_file)::Cint, kind::Cint)::Cint) == 0
    timedwait(() -> set_lock(exclusive | without_wait), 5.0; pollint = 0.01) == :ok ||
        throw(StoreException("a program of another server still uses the code of this store"))
    set_lock(release)
end

"""
Run `action` as one change of the store. When `action` throws, the store stays as it was.
"""
function change_store!(action::Function, store::Store)
    @lock store.lock try
        return run_transaction!(action, store.database)
    catch
        foreach(empty!, (store.slot_numbers, store.code_offsets, store.free_places))
        rethrow()
    end
end

function close_store!(store::Store)
    close(store.code_file)
    close_database!(store.database)
end

get_branches(store::Store) = String[name for (name,) in run_query!(store.database, "SELECT name FROM branches ORDER BY name")]

"The number of a slot. It never changes, and it is the same in each program."
function get_slot_number!(store::Store, slot::String)
    return get!(store.slot_numbers, slot) do
        run_query!(store.database, "INSERT OR IGNORE INTO slots (slot) VALUES (?)", slot)
        only(only(run_query!(store.database, "SELECT number FROM slots WHERE slot = ?", slot)))::Int
    end
end

const Changes = Dict{String,Union{Definition,Nothing}}

compute_hash(definition::Definition) = bytes2hex(sha256(definition.text))

"Add a program that is made from others. `changes` counts from the first one. Return its number."
function add_program!(store::Store, origins::Vector{Int}, changes)
    run_query!(store.database, "INSERT INTO programs (parent) VALUES (?)", isempty(origins) ? nothing : first(origins))
    program = only(only(run_query!(store.database, "SELECT last_insert_rowid()")))::Int
    foreach(origin -> run_query!(store.database, "INSERT INTO origins VALUES (?, ?)", program, origin), origins)
    for (slot, definition) in changes
        hash = definition === nothing ? nothing : compute_hash(definition)
        definition === nothing || run_query!(store.database, "INSERT OR IGNORE INTO definitions VALUES (?, ?)", hash, definition.text)
        run_query!(store.database, "INSERT INTO changes VALUES (?, ?, ?)", program, get_slot_number!(store, slot), hash)
    end
    return program
end

"""
The number of the program that a branch points to.
"""
function get_program_number(store::Store, branch::String)
    rows = run_query!(store.database, "SELECT program FROM branches WHERE name = ?", branch)
    isempty(rows) && throw(StoreException("there is no branch $branch"))
    return only(only(rows))::Int
end

"""
The program with a number, or the program of a branch.
"""
get_program(store::Store, branch::String) = get_program(store, get_program_number(store, branch))

get_program(store::Store, number::Int) =
    Program(Dict{String,Definition}(slot => get_definition!(store, hash) for (slot, hash) in get_hashes(store, number)))

"The hash of the definition in each slot of a program."
function get_hashes(store::Store, number::Int)
    # The newest change of a slot in the line of parents holds. SQLite gives the other columns of
    # the row that has the maximum.
    rows = run_query!(store.database, """
        WITH RECURSIVE line(program) AS (
            SELECT ? UNION ALL
            SELECT programs.parent FROM line JOIN programs ON programs.number = line.program WHERE programs.parent IS NOT NULL)
        SELECT slots.slot, changes.definition, MAX(changes.program)
        FROM line JOIN changes ON changes.program = line.program JOIN slots ON slots.number = changes.slot
        GROUP BY changes.slot""", number)
    return Dict{String,String}(slot => hash for (slot, hash, _) in rows if hash !== nothing)
end

"The program with a number. `known` is the program with the number `known_number`, which can be its parent."
function get_program(store::Store, number::Int, known_number::Int, known::Program)
    number == known_number && return known
    only(only(run_query!(store.database, "SELECT parent FROM programs WHERE number = ?", number))) == known_number || return get_program(store, number)
    definitions = copy(known.definitions)
    for (slot, hash) in run_query!(store.database, "SELECT slots.slot, changes.definition FROM changes JOIN slots ON slots.number = changes.slot WHERE changes.program = ?", number)
        hash === nothing ? delete!(definitions, slot) : (definitions[slot] = get_definition!(store, hash))
    end
    return Program(definitions)
end

get_definition!(store::Store, hash::String) =
    get!(store.definitions, hash) do
        text = only(only(run_query!(store.database, "SELECT text FROM definitions WHERE hash = ?", hash)))::String
        only(read_definitions(text))
    end

"""
Make a branch that points to the program of another branch.
"""
function create_branch!(store::Store, name::String, source::String)
    change_store!(store) do
        isempty(run_query!(store.database, "SELECT 1 FROM branches WHERE name = ?", name)) || throw(StoreException("the branch $name exists"))
        run_query!(store.database, "INSERT INTO branches VALUES (?, ?)", name, get_program_number(store, source))
    end
    return nothing
end

"Remove a branch. Its program stays until `collect_garbage!`."
function delete_branch!(store::Store, name::String)
    change_store!(store) do
        get_program_number(store, name)
        only(only(run_query!(store.database, "SELECT COUNT(*) FROM branches"))) > 1 || throw(StoreException("$name is the only branch"))
        run_query!(store.database, "DELETE FROM branches WHERE name = ?", name)
    end
    return nothing
end

move_branch!(store::Store, branch::String, program::Int) =
    run_query!(store.database, "UPDATE branches SET program = ? WHERE name = ?", program, branch)

make_changes(text::String) = Changes(get_slot(definition) => definition for definition in read_definitions(text))

"Put the definitions of a text into a branch, as one edit. Return the number of its program."
set_definitions!(store::Store, branch::String, text::String) = edit_branch!(store, branch, make_changes(text))

"""
Remove the definition in a slot from a branch. Return the number of its program. `program` is the program of the
branch, when the caller has it.
"""
function delete_definition!(store::Store, branch::String, slot::String, program::Program = get_program(store, branch))
    haskey(program.definitions, slot) || throw(StoreException("the branch $branch has no $slot"))
    return edit_branch!(store, branch, Changes(slot => nothing), program)
end

function edit_branch!(store::Store, branch::String, changes::Changes, program::Program = get_program(store, branch))
    return change_store!(store) do
        parent = get_program_number(store, branch)
        changes = find_changes(program, changes)
        isempty(changes) && return parent
        number = add_program!(store, [parent], changes)
        move_branch!(store, branch, number)
        return number
    end
end

get_text(::Nothing) = nothing
get_text(definition::Definition) = definition.text

"The changes that give a slot another text than it has in a program."
find_changes(program::Program, changes::Changes) =
    filter(((slot, definition),) -> get_text(definition) != get_text(get(program.definitions, slot, nothing)), changes)
