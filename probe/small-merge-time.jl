# The time that entries with a list add to a merge: part 2 of step 1 of plan/pending/a-merge-brings-single-definitions.md.
#
# The store has the tables of the server, and the table `origins` has the column `definition`. Two branches start from a program with 10,000 functions.
# The branch `library` gets 1,000 edits, each of one function. The branch `main` gets their versions in one of these ways:
#
#   each    one small merge after each edit of the library, so 1,000 entries name 1,000 programs;
#   known   one small merge with 1,000 definitions at the end, as `--known` makes it, so 1,000 entries name one program;
#   past    as `each`, and then a full merge in each direction. Each branch gets one more edit after it.
#
# The probe measures the search for the last common programs in these ways, and stops when two of them give other programs:
#
#   today       the query of server/MergeAnswer.gl, which looks only at the entries for all definitions
#   queries     the same query once more for each definition that an entry names
#   one sweep   one query reads the entries behind both programs. A loop in memory then goes one time through the programs, from the newest one to the
#               oldest one, for each 64 definitions. A program has a larger number than those that it was made from.
#
# `lines` is the time to read the line of each program from which a definition starts. `collect` is the time to find the programs that `collect` keeps
# in the graph of each definition, with 3 and with 40 branches.
#
# Each time is the median of 20 runs in Julia, in milliseconds, with the lowest and the highest one.
#
#   julia --startup-file=no --project probe/small-merge-time.jl [<edits>]
using Giulia
using Giulia: open_database, close_database!, run_commands!, run_query!
using Statistics: median

const EDIT_COUNT = length(ARGS) > 0 ? parse(Int, ARGS[1]) : 1_000
const FUNCTION_COUNT = 10_000
const RUN_COUNT = 20
const FOR_ALL = 0
const SERVER_TEXT = read(joinpath(dirname(@__DIR__), "server", "Store.gl"), String)

"The tables of the server, where an entry has a definition."
function make_tables()
    tables = match(r"const STORE_TABLES = \"(.*?)\"\n"s, SERVER_TEXT)[1]
    old = "origins (program INTEGER, origin INTEGER, PRIMARY KEY (program, origin))"
    contains(tables, old) || error("the server has another table `origins`")
    return replace(tables, old => "origins (program INTEGER, origin INTEGER, definition INTEGER, PRIMARY KEY (program, origin, definition))")
end

get_method(index) = 2 * index                # the number of the thing that is the method of a function

mutable struct Branches
    const database::Giulia.Database
    last::Int
    library::Int
    main::Int
end

"Write a program with one changed method, or with none."
function add_program!(branches, parent, line, thing, entries)
    (; database) = branches
    number = branches.last += 1
    run_query!(database, "INSERT INTO programs VALUES (?, ?, ?)", number, parent, line)
    foreach(((origin, definition),) -> run_query!(database, "INSERT INTO origins VALUES (?, ?, ?)", number, origin, definition), entries)
    thing == 0 || run_query!(database, "INSERT INTO changes VALUES (?, 3, ?, ?, ?)", thing, number, line, 100_000 + number)
    return number
end

function make_store(path, kind)
    database = open_database(path)
    run_commands!(database, "PRAGMA journal_mode = WAL; PRAGMA synchronous = OFF;")
    run_commands!(database, make_tables())
    run_commands!(database, "BEGIN")
    branches = Branches(database, 0, 0, 0)
    first_program = add_program!(branches, 0, 1, 0, [])
    for index in 1:FUNCTION_COUNT, thing in (get_method(index) - 1, get_method(index)), part in 1:4
        run_query!(database, "INSERT INTO changes VALUES (?, ?, ?, 1, ?)", thing, part, first_program, thing * 8 + part)
    end
    branches.library = add_program!(branches, first_program, 1, 0, [(first_program, FOR_ALL)])
    main_line = branches.last + 1
    branches.main = add_program!(branches, first_program, main_line, 0, [(first_program, FOR_ALL)])
    methods = [get_method(index * (FUNCTION_COUNT ÷ EDIT_COUNT)) for index in 1:EDIT_COUNT]
    for thing in methods
        branches.library = add_program!(branches, branches.library, 1, thing, [(branches.library, FOR_ALL)])
        entries = kind === :known ? [(branches.main, FOR_ALL)] : [(branches.main, FOR_ALL), (branches.library, thing)]
        branches.main = add_program!(branches, branches.main, main_line, thing, entries)
    end
    if kind === :known
        branches.main = add_program!(branches, branches.main, main_line, 0, [(branches.main, FOR_ALL); [(branches.library, thing) for thing in methods]])
    elseif kind === :past
        branches.main = add_program!(branches, branches.main, main_line, 0, [(branches.main, FOR_ALL), (branches.library, FOR_ALL)])
        branches.library = branches.main
    end
    # Each side changes each of these methods once more, so the merge reads a version of each one.
    kind === :past || (branches.library = add_program!(branches, branches.library, 1, 0, [(branches.library, FOR_ALL)]))
    branches.library = add_program!(branches, branches.library, kind === :past ? main_line : 1, methods[1], [(branches.library, FOR_ALL)])
    branches.main = add_program!(branches, branches.main, branches.last + 1, methods[2], [(branches.main, FOR_ALL)])
    run_commands!(database, "COMMIT; ANALYZE")
    return branches, methods
end

# ----------------------------------------------------------------------------------------------------------------------- the common programs

"The query of server/MergeAnswer.gl, for the entries that a condition gives."
make_query(condition) = """WITH RECURSIVE
    source_ancestors(number) AS (SELECT ?1 UNION SELECT origins.origin FROM source_ancestors JOIN origins ON origins.program = source_ancestors.number WHERE $condition),
    target_ancestors(number) AS (SELECT ?2 UNION SELECT origins.origin FROM target_ancestors JOIN origins ON origins.program = target_ancestors.number WHERE $condition),
    shared(number) AS (SELECT number FROM source_ancestors INTERSECT SELECT number FROM target_ancestors)
    SELECT number FROM shared WHERE number NOT IN (SELECT origins.origin FROM shared JOIN origins ON origins.program = shared.number WHERE $condition) ORDER BY number"""

const TODAY_QUERY = make_query("origins.definition = 0")
const DEFINITION_QUERY = make_query("origins.definition IN (0, ?3)")
const ENTRIES_QUERY = """WITH RECURSIVE ancestors(number) AS (SELECT ?1 UNION SELECT ?2 UNION
    SELECT origins.origin FROM ancestors JOIN origins ON origins.program = ancestors.number)
    SELECT origins.program, origins.origin, origins.definition FROM ancestors JOIN origins ON origins.program = ancestors.number"""

take_numbers(rows) = Int[number for (number,) in rows]
find_bases_today((; database, library, main)) = take_numbers(run_query!(database, TODAY_QUERY, library, main))

"The definitions with an entry behind one of the two programs, each with its last common programs."
function find_bases_by_queries(branches)
    (; database, library, main) = branches
    definitions = sort!(unique(definition for (_, _, definition) in run_query!(database, ENTRIES_QUERY, library, main) if definition != FOR_ALL))
    return Dict(definition => take_numbers(run_query!(database, DEFINITION_QUERY, library, main, definition)) for definition in definitions)
end

"The entries behind both programs, in the order of a sweep: `places` has the place of each program, and the newest one is the first."
struct Entries
    numbers::Vector{Int}
    starts::Vector{Int}                      # the first entry of each program
    origins::Vector{Int}                     # the place of the program of each entry
    definitions::Vector{Int}                 # the place of its definition in `named`, or 0
    named::Vector{Int}
end

function read_entries((; database, library, main))
    rows = run_query!(database, ENTRIES_QUERY, library, main)
    sort!(rows; by = row -> (-row[1]::Int, -row[2]::Int, row[3]::Int))
    numbers = sort!(unique!(append!(Int[library, main], (row[1]::Int for row in rows), (row[2]::Int for row in rows))); rev = true)
    places = Dict(number => place for (place, number) in enumerate(numbers))
    named = sort!(unique(row[3]::Int for row in rows if row[3] != FOR_ALL))
    named_places = Dict(definition => place for (place, definition) in enumerate(named))
    starts, index = Int[], 1
    for number in numbers
        push!(starts, index)
        while index <= length(rows) && rows[index][1] == number
            index += 1
        end
    end
    push!(starts, index)
    return Entries(numbers, starts, [places[row[2]::Int] for row in rows], [get(named_places, row[3]::Int, 0) for row in rows], named)
end

"One bit for each of 64 definitions: whether the source has the edits of a program in this definition, whether the target has them, and whether a newer common program has them."
function find_bases_by_sweep(branches)
    entries = read_entries(branches)
    (; numbers, starts, origins, definitions, named) = entries
    count = length(numbers)
    bases = Dict(definition => Int[] for definition in named)
    source, target, older = zeros(UInt64, count), zeros(UInt64, count), zeros(UInt64, count)
    for first_named in 1:64:length(named)
        foreach(words -> fill!(words, 0), (source, target, older))
        source[findfirst(==(branches.library), numbers)] = typemax(UInt64)
        target[findfirst(==(branches.main), numbers)] = typemax(UInt64)
        for place in 1:count
            shared = source[place] & target[place]
            last_common = shared & ~older[place]
            while last_common != 0
                index = first_named + trailing_zeros(last_common)
                index <= length(named) && push!(bases[named[index]], numbers[place])
                last_common &= last_common - 1
            end
            for entry in starts[place]:starts[place+1]-1
                definition = definitions[entry]
                bits = definition == 0 ? typemax(UInt64) : first_named <= definition < first_named + 64 ? UInt64(1) << (definition - first_named) : UInt64(0)
                origin = origins[entry]
                source[origin] |= source[place] & bits
                target[origin] |= target[place] & bits
                older[origin] |= (shared | older[place]) & bits
            end
        end
    end
    foreach(sort!, values(bases))
    return bases
end

"Read the line of each program from which a definition starts, as `read_line` of server/ProgramStore.gl does."
function read_lines((; database), bases)
    lines = Dict{Int,Vector{Tuple{Int,Int}}}()
    for number in unique(Iterators.flatten(values(bases)))
        found, next = Tuple{Int,Int}[], number
        while next != 0
            line = only(run_query!(database, "SELECT parent, line FROM programs WHERE number = ?", next))[2]::Int
            push!(found, (line, next))
            next = only(run_query!(database, "SELECT parent, line FROM programs WHERE number = ?", line))[1]::Int
        end
        lines[number] = found
    end
    return lines
end

"Count the programs from which a merge of one definition can start. It looks at the graph of each definition. `heads` has the places of the branches."
function count_kept(entries, heads)
    (; numbers, starts, origins, definitions, named) = entries
    kept = falses(length(numbers))
    users, has_same = zeros(UInt64, length(numbers)), falses(length(numbers))
    made = [Int[] for _ in numbers]
    for graph in 0:length(named)
        fill!(users, 0)
        foreach(empty!, made)
        foreach(((index, head),) -> users[head] |= UInt64(1) << (index - 1), enumerate(heads))
        for place in eachindex(numbers)
            foreach(other -> users[place] |= users[other], made[place])
            users[place] == 0 && continue
            all(other -> users[other] != users[place], made[place]) && (kept[place] = true)
            for entry in starts[place]:starts[place+1]-1
                (definitions[entry] == 0 || definitions[entry] == graph) && push!(made[origins[entry]], place)
            end
        end
    end
    return count(kept)
end

# ----------------------------------------------------------------------------------------------------------------------------- the measures

function measure(action, name)
    action()
    times = [1000 * @elapsed(action()) for _ in 1:RUN_COUNT]
    println("    ", rpad(name, 34), lpad(round(median(times); digits = 3), 9), " ms   (", round(minimum(times); digits = 3), " to ", round(maximum(times); digits = 3), ")")
end

println("$EDIT_COUNT edits in a program of $FUNCTION_COUNT functions; the load of the machine is ", round(Sys.loadavg()[1]; digits = 1))
for kind in (:each, :known, :past)
    mktempdir() do folder
        branches, _ = make_store(joinpath(folder, "store.sqlite"), kind)
        by_sweep, by_queries = find_bases_by_sweep(branches), find_bases_by_queries(branches)
        by_sweep == by_queries || error("the sweep gives other programs than the queries")
        entries = read_entries(branches)
        starts = unique(Iterators.flatten(values(by_sweep)))
        println("  ", kind, ": ", length(entries.numbers), " programs, ", count(>(0), entries.definitions), " entries with a list; ", length(by_sweep), " definitions start from ",
                length(starts), " programs, and all others from ", join(find_bases_today(branches), ", "))
        measure(() -> find_bases_today(branches), "today")
        kind === :known || measure(() -> read_entries(branches), "one sweep, only its query")
        measure(() -> find_bases_by_sweep(branches), "one sweep")
        measure(() -> read_lines(branches, by_sweep), "lines")
        for head_count in (3, 40)
            # The two branches, and other ones that stay at older programs.
            heads = [findfirst(==(branches.library), entries.numbers); findfirst(==(branches.main), entries.numbers); [length(entries.numbers) * index ÷ (head_count - 1) for index in 1:head_count-2]]
            measure(() -> count_kept(entries, heads), "`collect`, $head_count branches")
        end
        times = [1000 * @elapsed(find_bases_by_queries(branches)) for _ in 1:3]
        println("    ", rpad("queries", 34), lpad(round(median(times); digits = 1), 9), " ms   (3 runs)")
        close_database!(branches.database)
    end
end
println("the load of the machine is ", round(Sys.loadavg()[1]; digits = 1), " at the end")
