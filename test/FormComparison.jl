# The proof that a server makes the computed tables of a store again: it starts with a store whose computed tables are from another version of Giulia, and what it
# writes agrees with the tables before and with a slow reading of the tables that somebody made.

using Giulia: run_query!

load_helpers("NewServerUse")

# The part of a thing that a number in the table `changes` stands for.
const PART_PLACE, PART_CONTENT, SIDE_PARTS = 2, 3, (5, 6, 7, 8)
# The numbers of the lists that must be there before the first request.
const LIST_GROUPS, LIST_OPEN_FIELDS = 1, 2

"""
What the four tables say that must be there before the first request, with the texts in the place of their numbers: for each definition with its side parts, its row
of `contents`; and the rows of `users`, `places` and of two lists.
"""
function read_ready_tables(folder)
    texts = Dict(number => text for (number, text) in run_store_query(folder, "SELECT number, text FROM texts"))
    get_text(number) = number == 0 ? "" : texts[number]
    get_texts(digits) = [get_text(Int(number)) for number in reinterpret(Int32, hex2bytes(digits))]
    contents = Dict(Tuple(get_text.(row[1:5])) => (; kind = row[6], slot = get_text(row[7]), owner = get_text(row[8]), uses = get_texts(row[9]), members = get_texts(row[10]),
                                                   open_names = get_texts(row[11]), has_open_field = row[12] != 0)
                    for row in run_store_query(folder, """SELECT content, requires, provides, declares, keeps, kind, slot, owner, HEX(uses), HEX(members), HEX(open_names),
                        has_open_field FROM contents"""))
    users = Set((get_text(used), get_text(user)) for (used, user) in run_store_query(folder, "SELECT used, user FROM users"))
    places = Set((get_text(container), key, get_text(thing)) for (container, key, thing) in run_store_query(folder, "SELECT container, key, thing FROM places"))
    lists = Set((list, get_text(item)) for (list, item) in run_store_query(folder, "SELECT list, item FROM lists WHERE list IN ($LIST_GROUPS, $LIST_OPEN_FIELDS)"))
    return (; contents, users, places, lists)
end

"""
The same tables from a slow reading of each program: the parts of its parent with its own changes. `contents` says what each definition says, because only the
compiler can read one.
"""
function compute_ready_tables(folder, contents)
    changes = Dict{Int,Vector{NTuple{3,Any}}}()
    for (program, thing, part, version) in run_store_query(folder, """SELECT program, things.text, part, versions.text FROM changes
            JOIN texts AS things ON things.number = thing LEFT JOIN texts AS versions ON versions.number = version AND part != 4""")
        push!(get!(changes, program, []), (thing, part, something(version, "")))
    end
    programs, definitions, places = Dict(0 => Dict{Tuple{String,Int},String}()), Set{Tuple{String,NTuple{5,String}}}(), Set{NTuple{3,String}}()
    for (program, parent) in run_store_query(folder, "SELECT number, parent FROM programs ORDER BY number")
        parts = programs[program] = copy(programs[parent])
        for (thing, part, version) in get(changes, program, [])
            parts[thing, part] = version
            if part == PART_PLACE && !isempty(version)
                container, key = split(version, ' '; limit = 2)
                push!(places, (container, key, thing))
            end
        end
        for (thing, part) in keys(parts)
            part == PART_CONTENT && !isempty(parts[thing, part]) && push!(definitions, (thing, Tuple(get(parts, (thing, other), "") for other in (PART_CONTENT, SIDE_PARTS...))))
        end
    end
    users, lists = Set{Tuple{String,String}}(), Set{Tuple{Int,String}}()
    for (thing, definition) in definitions
        row = contents[definition]
        foreach(used -> push!(users, (used, thing)), Iterators.flatten((isempty(row.owner) ? () : (row.owner,), row.uses, row.members, row.open_names)))
        row.kind == Giulia.CompilerInJulia.KIND_GROUP && push!(lists, (LIST_GROUPS, thing))
        row.has_open_field && push!(lists, (LIST_OPEN_FIELDS, thing))
    end
    return (; contents = Dict(definition => contents[definition] for (_, definition) in definitions), users, places, lists)
end

"Give a store computed tables that this version of the server can not use: another number, a table less, other columns, and wrong rows."
function spoil_computed_tables(folder)
    foreach(query -> run_store_query(folder, query), ("DROP TABLE users", "ALTER TABLE places RENAME COLUMN key TO other_key", "CREATE INDEX places_by_thing ON places (thing)",
                                                      "UPDATE contents SET uses = NULL, slot = 0", "DELETE FROM lists", "UPDATE states SET answer = 1", "DROP INDEX changes_by_program",
                                                      "PRAGMA user_version = 2000000000"))
end

"""
Spoil the computed tables of a store without a server, and start one with a function. Return its process, and the differences between the tables that it made, the
ones before and a slow reading of the programs.
"""
function start_with_spoiled_tables(start, folder)
    before = read_ready_tables(folder).contents
    expected = compute_ready_tables(folder, before)
    spoil_computed_tables(folder)
    process = start()
    tables = read_ready_tables(folder)
    differences = ["the table `$name` has $(first(symdiff(collect(tables[name]), collect(expected[name])))) only before or only after the start"
                   for name in keys(tables) if tables[name] != expected[name]]
    return process, differences
end
