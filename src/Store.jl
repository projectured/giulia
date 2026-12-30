# The store holds the contents of things, the programs, the branches and the machine code. A content, a
# program and a block of code never change. An edit adds contents and one program, and it moves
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
The machine code of some functions could not be made. `keys` has the keys of all of them, and `message` says why the first one has none. `compiled` holds the
slots whose code was made and is in the store.
"""
struct MachineCodeException <: Exception
    message::String
    keys::Set{String}
    compiled::Vector{String}
end

Base.showerror(io::IO, exception::MachineCodeException) = print(io, exception.message)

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
    # What this process read: the contents by hash, the number of each slot, the place of the code
    # of each key, and the places without code in their order. A change that fails empties the last three.
    contents::Dict{String,Content}
    slot_numbers::Dict{String,Int}
    code_offsets::Dict{String,Int}
    free_places::Vector{UnitRange{Int}}
    # What the tasks do now.
    last_number::Base.RefValue{Int}              # the short number of the newest thing; an edit changes it under `COMPILER_LOCK`
    compile_works::Dict{String,CompileWork}
    code_uses::Base.IdSet{CodeUse}
end

# `programs.parent` is the program that `changes` counts from. A change has a thing, one of its parts and the
# new version of this part: a name, a place, the hash of a content, or a short number. A change without a version
# takes the part away. `origins` holds each program that a program was made from: its parent, and for a merge also the
# other one. The number of a program is greater than those of its origins. `saves` holds the hash of the files of each
# program that `giulia save` wrote into a folder or that `giulia load` read. `commits` holds the program of each commit
# of git that a load read, for one folder of its repository. A commit whose files are no program stands there with the
# programs of its parents. `test_runs` holds each set of slots that ran for a test, where `test` is the key of the test.
# `results` has an outcome for one set of keys in these slots, whether it can be old, and why the test stopped. `code` has the offset of each block in the code file and its size with the parts
# behind it (`server/CodeBlock.gl`). The size of the block alone stands in the `BLOCK_START_SIZE` bytes before its offset.
const STORE_VERSION = 8
const STORE_TABLES = """
    PRAGMA locking_mode = EXCLUSIVE;
    PRAGMA journal_mode = WAL;
    PRAGMA synchronous = NORMAL;
    PRAGMA user_version = $STORE_VERSION;
    CREATE TABLE IF NOT EXISTS slots (number INTEGER PRIMARY KEY, slot TEXT NOT NULL UNIQUE);
    CREATE TABLE IF NOT EXISTS contents (hash TEXT PRIMARY KEY, text TEXT NOT NULL) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS programs (number INTEGER PRIMARY KEY AUTOINCREMENT, parent INTEGER);
    CREATE TABLE IF NOT EXISTS origins (program INTEGER, origin INTEGER, PRIMARY KEY (program, origin)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS changes (program INTEGER, thing TEXT, part INTEGER, version TEXT, PRIMARY KEY (program, thing, part)) WITHOUT ROWID;
    CREATE INDEX IF NOT EXISTS changes_of_things ON changes (thing, part);
    CREATE TABLE IF NOT EXISTS branches (name TEXT PRIMARY KEY, program INTEGER NOT NULL) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS saves (hash TEXT, program INTEGER, PRIMARY KEY (hash, program)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS commits (folder TEXT, id TEXT, program INTEGER, PRIMARY KEY (folder, id, program)) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS code (key TEXT PRIMARY KEY, offset INTEGER NOT NULL, size INTEGER NOT NULL, hash TEXT NOT NULL) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS test_runs (number INTEGER PRIMARY KEY, test TEXT NOT NULL, slots TEXT NOT NULL, UNIQUE (test, slots));
    CREATE TABLE IF NOT EXISTS results (run INTEGER, keys TEXT, outcome INTEGER NOT NULL, can_be_old INTEGER NOT NULL, ending TEXT NOT NULL, PRIMARY KEY (run, keys)) WITHOUT ROWID;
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
    is_new || version == STORE_VERSION || throw(StoreException(
        "the store has the form $version, and this version of Giulia needs the form $STORE_VERSION; use the version that made it, or a new folder"))
    run_commands!(database, STORE_TABLES)
    code_path = joinpath(folder, "code")
    code_file = open(code_path; read = true, write = true, create = true)
    wait_for_old_processes(code_file)
    last_number = Ref(something(only(only(run_query!(database, "SELECT MAX(CAST(version AS INTEGER)) FROM changes WHERE part = ?", PART_SHORT_NUMBER))), 0))
    store = Store(ReentrantLock(), database, code_path, code_file, Dict(), Dict(), Dict(), [], last_number, Dict(), Base.IdSet{CodeUse}())
    remove_damaged_code!(store)
    run_transaction!(database) do
        if isempty(run_query!(database, "SELECT 1 FROM programs LIMIT 1"))
            add_branch!(store, "main", add_program!(store, Int[], EditedProgram(EMPTY_PROGRAM.program, [], Set())))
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

"Add a program that an edit made from others. Its changes count from the first one. Return its number."
function add_program!(store::Store, origins::Vector{Int}, edited::EditedProgram)
    run_query!(store.database, "INSERT INTO programs (parent) VALUES (?)", isempty(origins) ? nothing : first(origins))
    program = only(only(run_query!(store.database, "SELECT last_insert_rowid()")))::Int
    foreach(origin -> run_query!(store.database, "INSERT INTO origins VALUES (?, ?)", program, origin), origins)
    for change in edited.changes
        add_change!(store, program, change)
        change.part == PART_CONTENT && change.version !== nothing || continue
        content = store.contents[change.version] = edited.program.contents[change.thing]
        run_query!(store.database, "INSERT OR IGNORE INTO contents VALUES (?, ?)", content.hash, content.text)
    end
    return program
end

add_change!(store::Store, program::Int, change::PartChange) =
    run_query!(store.database, "INSERT INTO changes VALUES (?, ?, ?, ?)", program, change.thing, change.part, change.version)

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

get_program(store::Store, number::Int) = apply_changes(change -> get_content!(store, change.version), EMPTY_PROGRAM.program, get_parts(store, number))

"Each part of each thing of a program, as a change of the empty program."
function get_parts(store::Store, number::Int)
    # The newest change of a part in the line of parents holds. SQLite gives the other columns of
    # the row that has the maximum.
    rows = run_query!(store.database, """
        WITH RECURSIVE line(program) AS (
            SELECT ? UNION ALL
            SELECT programs.parent FROM line JOIN programs ON programs.number = line.program WHERE programs.parent IS NOT NULL)
        SELECT changes.thing, changes.part, changes.version, MAX(changes.program)
        FROM line JOIN changes ON changes.program = line.program
        GROUP BY changes.thing, changes.part""", number)
    return PartChange[PartChange(thing, part, version) for (thing, part, version, _) in rows if version !== nothing]
end

"""
The parts that can differ between the programs with two numbers, each with its version in the first one. A part can differ when a program that is in only
one of the two lines of parents changed it. The program 0 is empty.
"""
function find_changed_parts(store::Store, number::Int, other_number::Int)
    rows = run_query!(store.database, """
        WITH RECURSIVE
            line(program) AS (
                SELECT ? UNION ALL
                SELECT programs.parent FROM line JOIN programs ON programs.number = line.program WHERE programs.parent IS NOT NULL),
            other_line(program) AS (
                SELECT ? UNION ALL
                SELECT programs.parent FROM other_line JOIN programs ON programs.number = other_line.program WHERE programs.parent IS NOT NULL),
            parts(thing, part) AS (
                SELECT DISTINCT thing, part FROM changes
                WHERE program IN (SELECT program FROM line EXCEPT SELECT program FROM other_line)
                   OR program IN (SELECT program FROM other_line EXCEPT SELECT program FROM line))
        SELECT thing, part, (
            SELECT version FROM changes WHERE changes.thing = parts.thing AND changes.part = parts.part AND program IN line
            ORDER BY program DESC LIMIT 1)
        FROM parts""", number, other_number)
    return PartChange[PartChange(thing, part, version) for (thing, part, version) in rows]
end

"The changes from one program to another."
function get_changes(store::Store, old_number::Int, new_number::Int)
    old_versions = Dict((change.thing, change.part) => change.version for change in find_changed_parts(store, old_number, new_number))
    return filter(change -> change.version != old_versions[(change.thing, change.part)], find_changed_parts(store, new_number, old_number))
end

"""
The program with a number. `known` is the program with the number `known_number`, and only the parts that differ from it are read. So the
two programs share the other parts, and a comparison of them is short.
"""
function get_program(store::Store, number::Int, known_number::Int, known::Program)
    number == known_number && return known
    isempty(run_query!(store.database, "SELECT 1 FROM programs WHERE number = ?", known_number)) && return get_program(store, number)
    changes = filter(change -> change.version != get_version(known, change.thing, change.part), find_changed_parts(store, number, known_number))
    return apply_changes(change -> get_content!(store, change.version), known, changes)
end

get_content!(store::Store, hash::String) =
    get!(() -> make_content(only(only(run_query!(store.database, "SELECT text FROM contents WHERE hash = ?", hash))), hash), store.contents, hash)

"""
Make a branch that points to the program of another branch.
"""
function create_branch!(store::Store, name::String, source::String)
    change_store!(store) do
        isempty(run_query!(store.database, "SELECT 1 FROM branches WHERE name = ?", name)) || throw(StoreException("the branch $name exists"))
        add_branch!(store, name, get_program_number(store, source))
    end
    return nothing
end

add_branch!(store::Store, name::String, program::Int) = run_query!(store.database, "INSERT INTO branches VALUES (?, ?)", name, program)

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

"""
Give a branch an edited program, which was made from the programs `origins`. Return its number, or `nothing` when the branch has not the
first one of them. An edit without a change adds no program. `own` has the number of an older program and this program with the edit alone. The store
gets it before the new program, which was made from it too.
"""
function put_program!(store::Store, branch::String, origins::Vector{Int}, edited::EditedProgram; own::Union{Pair{Int,EditedProgram},Nothing} = nothing)
    return change_store!(store) do
        get_program_number(store, branch) == first(origins) || return nothing
        isempty(edited.changes) && length(origins) == 1 && return first(origins)
        own === nothing || (origins = [origins; add_program!(store, [first(own)], last(own))])
        number = add_program!(store, origins, edited)
        move_branch!(store, branch, number)
        return number
    end
end

"""
Edit a branch with a function that gets its checked program and returns an `EditedProgram`. Return the number of its program. A server
uses the program that it has in memory, and not this function.
"""
function edit_branch!(edit::Function, store::Store, branch::String)
    number = get_program_number(store, branch)
    return put_program!(store, branch, [number], edit(make_checked_program(get_program(store, number))))::Int
end

"Put the definitions of a text into a branch, as one edit. Return the number of its program."
set_definitions!(store::Store, branch::String, text::String) = edit_branch!(checked -> set_text(checked, text), store, branch)

"Remove a thing from a branch. Return the number of its program."
delete_definition!(store::Store, branch::String, reference::String) =
    edit_branch!(checked -> edit_program(bound -> Compiler.delete_thing!(bound, reference), checked), store, branch)
