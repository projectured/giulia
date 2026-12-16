# The store holds the definitions, the programs, the branches and the machine code. A definition, a
# program and a block of code never change. An edit adds definitions and one program, and it moves
# one branch.

struct StoreException <: Exception
    message::String
end

Base.showerror(io::IO, exception::StoreException) = print(io, "StoreException: ", exception.message)

"""
A store in a folder on disk. One process at a time can open it. The machine code is in a file of its
own, so that each process can map this file as shared memory.
"""
struct Store
    database::Database
    code_path::String
    code_file::IOStream
    # What this process read: the definitions by hash, the number of each slot, and the place of
    # the code of each key. A change that fails empties the last two.
    definitions::Dict{String,Definition}
    slot_numbers::Dict{String,Int}
    code_offsets::Dict{String,Int}
end

# `programs.parent` is the program that `changes` counts from. `programs.merged` is the other
# program of a merge. The number of a program is greater than that of its parent. A change without
# a definition removes the slot. `test_runs` holds each set of slots that ran for a test, where `test` is
# the key of the test. `results` has an outcome for one set of keys in these slots.
const STORE_TABLES = """
    PRAGMA locking_mode = EXCLUSIVE;
    PRAGMA journal_mode = WAL;
    PRAGMA synchronous = NORMAL;
    CREATE TABLE IF NOT EXISTS slots (number INTEGER PRIMARY KEY, slot TEXT NOT NULL UNIQUE);
    CREATE TABLE IF NOT EXISTS definitions (hash TEXT PRIMARY KEY, text TEXT NOT NULL) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS programs (number INTEGER PRIMARY KEY AUTOINCREMENT, parent INTEGER, merged INTEGER);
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
    run_commands!(database, STORE_TABLES)
    code_path = joinpath(folder, "code")
    store = Store(database, code_path, open(code_path; read = true, write = true, create = true), Dict(), Dict(), Dict())
    remove_damaged_code!(store)
    run_transaction!(database) do
        if isempty(run_query!(database, "SELECT 1 FROM programs LIMIT 1"))
            run_query!(database, "INSERT INTO branches VALUES ('main', ?)", add_program!(store, nothing, nothing, Dict()))
        end
    end
    return store
end

"""
Run `action` as one change of the store. When `action` throws, the store stays as it was.
"""
function change_store!(action::Function, store::Store)
    try
        return run_transaction!(action, store.database)
    catch
        empty!(store.slot_numbers)
        empty!(store.code_offsets)
        rethrow()
    end
end

function close_store!(store::Store)
    close(store.code_file)
    close_database!(store.database)
end

"The number of a slot. It never changes, and it is the same in each program."
function get_slot_number!(store::Store, slot::String)
    return get!(store.slot_numbers, slot) do
        run_query!(store.database, "INSERT OR IGNORE INTO slots (slot) VALUES (?)", slot)
        only(only(run_query!(store.database, "SELECT number FROM slots WHERE slot = ?", slot)))::Int
    end
end

const Changes = Dict{String,Union{Definition,Nothing}}

compute_hash(definition::Definition) = bytes2hex(sha256(definition.text))

function add_program!(store::Store, parent::Union{Int,Nothing}, merged::Union{Int,Nothing}, changes)
    run_query!(store.database, "INSERT INTO programs (parent, merged) VALUES (?, ?)", parent, merged)
    program = only(only(run_query!(store.database, "SELECT last_insert_rowid()")))::Int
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

function get_program(store::Store, number::Int)
    # The newest change of a slot in the line of parents holds. SQLite gives the other columns of
    # the row that has the maximum.
    rows = run_query!(store.database, """
        WITH RECURSIVE line(program) AS (
            SELECT ? UNION ALL
            SELECT programs.parent FROM line JOIN programs ON programs.number = line.program WHERE programs.parent IS NOT NULL)
        SELECT slots.slot, changes.definition, MAX(changes.program)
        FROM line JOIN changes ON changes.program = line.program JOIN slots ON slots.number = changes.slot
        GROUP BY changes.slot""", number)
    return Program(Dict{String,Definition}(slot => get_definition!(store, hash) for (slot, hash, _) in rows if hash !== nothing))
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

move_branch!(store::Store, branch::String, program::Int) =
    run_query!(store.database, "UPDATE branches SET program = ? WHERE name = ?", program, branch)

"""
Put the definitions of a text into a branch, as one edit. Return the number of its program. `program`
is the program of the branch, when the caller has it.
"""
set_definitions!(store::Store, branch::String, text::String, program::Program = get_program(store, branch)) =
    edit_branch!(store, branch, Changes(get_slot(definition) => definition for definition in read_definitions(text)), program)

"""
Remove the definition in a slot from a branch. Return the number of its program.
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
        number = add_program!(store, parent, nothing, changes)
        move_branch!(store, branch, number)
        return number
    end
end

get_text(::Nothing) = nothing
get_text(definition::Definition) = definition.text

"The changes that give a slot another text than it has in a program."
find_changes(program::Program, changes::Changes) =
    filter(((slot, definition),) -> get_text(definition) != get_text(get(program.definitions, slot, nothing)), changes)
