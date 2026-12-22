# A model of stores that copy the versions of each other: part 2 of step 1 of plan/pending/a-store-copies-the-versions-of-another-store.md.
#
# The model holds only versions. A version has origins and a state, which is one number for each part of a program. Each store edits, merges, makes
# and deletes branches, copies from another store, and runs `collect` at random times. Some copies fail after the store that gives wrote its rows.
# Beside the stores, the model keeps the graph of all versions, as a store that deletes nothing has it. For each merge, it compares the versions
# from which the merge starts in the store with those in this graph. Where they differ, it also compares the result:
#
#   more conflicts   a part has a conflict, and it has none with the right start;
#   lost changes     a part has another version than with the right start, and the merge says nothing.
#
# `find_needed` does what `find_needed_programs` of server/Collect.gl does, and `merge_part` follows `choose_version!` of compiler/Merge.gl.
#
# With `has_equal_names`, two stores that make a version with the same origins and the same state have one version, as the name of the plan gives
# it. Without it, each version that a store makes is another one.
#
#   julia --startup-file=no probe/two-stores-model.jl [<histories>] [<steps>]
using Random

const HISTORY_COUNT = length(ARGS) > 0 ? parse(Int, ARGS[1]) : 10_000
const STEP_COUNT = length(ARGS) > 1 ? parse(Int, ARGS[2]) : 80
const PART_COUNT = 4
const FIRST_VERSION = 1                      # the empty program, which each new store has

"""
What a design of the copy says.

- `keeps_known` is proposal 12: `collect` keeps each version that another store also has.
- `request` says which versions a request names beside those of the branches and of the records: none (`:heads`), those that the other store also
  has (`:known`), those that any other store also has (`:all_known`), or of these only the ones from which no other one was made (`:newest`).
- With `gives_known`, an answer also has each version that the store that gives has in common with any other store, and not only what its branches
  need. So these versions reach each store, with their links.
- With `has_first`, each version was made from the empty program, also when the store no longer has a row that says so.
- With `sends_links`, the answer also says from which versions the versions of the request were made, and the store that gets the answer adds
  these origins, also to a version that it had.
- `counts_made` is about versions that another store can make too, because it has all their origins. They count as versions of `known`: none of
  them (`:none`), those with two origins (`:merges`), or each one (`:all`).
"""
Base.@kwdef struct Design
    keeps_known::Bool = true
    request::Symbol = :heads
    has_first::Bool = false
    sends_links::Bool = false
    gives_known::Bool = false
    counts_made::Symbol = :none
end

const DESIGNS = [
    "no proposal 12"                         => Design(; keeps_known = false),
    "the plan, with proposal 12"             => Design(),
    "+ a request names `known`"              => Design(; request = :known),
    "+ the empty program is in each line"    => Design(; request = :known, has_first = true),
    "+ the answer has the links"             => Design(; request = :known, has_first = true, sends_links = true),
    "+ `known` of each other store"          => Design(; request = :all_known, has_first = true, sends_links = true),
    "+ the answer has all of `known`"        => Design(; request = :all_known, has_first = true, sends_links = true, gives_known = true),
    "+ a merge of `known` is `known`"        => Design(; request = :all_known, has_first = true, sends_links = true, gives_known = true, counts_made = :merges),
    "+ an edit of `known` is `known`"        => Design(; request = :all_known, has_first = true, sends_links = true, gives_known = true, counts_made = :all),
    "without edits, newest `known` only"     => Design(; request = :newest, has_first = true, sends_links = true, gives_known = true, counts_made = :merges),
]

mutable struct Store
    origins::Dict{Int,Vector{Int}}           # the versions of the store, each with the nearest ones that the store has
    branches::Dict{Int,Int}
    records::Dict{Tuple{Int,Int},Int}        # the version of a branch of another store
    known::Dict{Int,Set{Int}}                # the versions that another store also has
    saves::Set{Int}                          # the programs that git has
end

make_store(count) = Store(Dict(FIRST_VERSION => Int[]), Dict(1 => FIRST_VERSION), Dict(), Dict(store => Set{Int}() for store in 1:count), Set{Int}())

"All versions of a history, in the order in which the stores made them, and the stores."
struct History
    random::Xoshiro
    has_equal_names::Bool
    origins::Vector{Vector{Int}}
    states::Vector{Vector{Int}}
    numbers::Dict{Any,Int}
    stores::Vector{Store}
    counts::Dict{Symbol,Int}
end

count!(history, name, value = 1) = history.counts[name] = get(history.counts, name, 0) + value

"The number of a version, which is a new one when no store made it before."
function add_version!(history, origins, state)
    name = history.has_equal_names ? (sort(origins), state) : length(history.origins)
    return get!(history.numbers, name) do
        push!(history.origins, origins)
        push!(history.states, state)
        length(history.origins)
    end
end

# ------------------------------------------------------------------------------------------------------------------------------ the graph

"The versions that some versions were made from, and these versions."
function find_ancestors(get_origins, numbers)
    found, waiting = Set{Int}(), append!(Int[], numbers)
    while !isempty(waiting)
        number = pop!(waiting)
        number in found && continue
        push!(found, number)
        append!(waiting, get_origins(number))
    end
    return found
end

"The versions from which a merge of two versions starts. The empty program stands for no common version."
function find_bases(get_origins, source, target; has_first)
    shared = intersect(find_ancestors(get_origins, source), find_ancestors(get_origins, target))
    older = Set(origin for number in shared for origin in get_origins(number))
    bases = sort!(collect(setdiff(shared, older)))
    has_first && setdiff!(bases, FIRST_VERSION)
    return isempty(bases) ? [FIRST_VERSION] : bases
end

"The versions that stay with some heads: the heads, and each version from which a merge of two of them can start."
function find_needed(origins, heads)
    users = Dict(number => Set{Int}() for number in keys(origins))
    made = Dict(number => Int[] for number in keys(origins))
    foreach(head -> push!(users[head], head), heads)
    needed = Set{Int}(heads)
    for number in sort!(collect(keys(origins)); rev = true)
        foreach(other -> union!(users[number], users[other]), made[number])
        isempty(users[number]) && continue
        any(other -> users[other] == users[number], made[number]) || push!(needed, number)
        foreach(origin -> push!(made[origin], number), origins[number])
    end
    return needed
end

"The nearest versions of a set that each version was made from."
function find_nearest(origins, kept)
    nearest = Dict{Int,Vector{Int}}()
    for number in sort!(collect(keys(origins)))
        nearest[number] = unique(other for origin in origins[number] for other in (origin in kept ? [origin] : nearest[origin]))
    end
    return nearest
end

"The versions of a set from which no other one of the set was made."
function find_newest(origins, numbers)
    older = Set(number for start in numbers for number in find_ancestors(number -> origins[number], origins[start]))
    return setdiff(Set(numbers), older)
end

# ------------------------------------------------------------------------------------------------------------------------------- the steps

"The version of a part after a merge, or `nothing` for a conflict."
function merge_part(source, target, bases)
    source == target && return target
    all(==(source), bases) && return target
    all(==(target), bases) && return source
    return nothing
end

merge_states(history, source, target, bases) =
    [merge_part(history.states[source][part], history.states[target][part], [history.states[base][part] for base in bases]) for part in 1:PART_COUNT]

function merge!(history, design, store, source, branch)
    target = store.branches[branch]
    bases = find_bases(number -> store.origins[number], source, target; design.has_first)
    right_bases = find_bases(number -> history.origins[number], source, target; has_first = true)
    count!(history, :merges)
    merged = merge_states(history, source, target, bases)
    if bases != right_bases
        count!(history, :wrong_starts)
        right = merge_states(history, source, target, right_bases)
        count!(history, :more_conflicts, any(part -> merged[part] === nothing && right[part] !== nothing, 1:PART_COUNT))
        count!(history, :lost_changes, any(part -> merged[part] !== nothing && merged[part] !== right[part], 1:PART_COUNT))
    end
    bases == [source] && return
    if bases == [target]
        store.branches[branch] = source
        return
    end
    # An agent decides each conflict: it takes one of the two versions, or writes a new one.
    state = map(1:PART_COUNT) do part
        merged[part] === nothing || return merged[part]
        rand(history.random, (history.states[source][part], history.states[target][part], length(history.origins) + 1))
    end
    number = add_version!(history, [target, source], state)
    get!(store.origins, number, [target, source])
    store.branches[branch] = number
end

"Change one part. Sometimes an edit brings back a version that the part had in a version of the store."
function edit!(history, store, branch)
    old = store.branches[branch]
    state, part = copy(history.states[old]), rand(history.random, 1:PART_COUNT)
    state[part] = rand(history.random) < 0.15 ? history.states[rand(history.random, sort!(collect(keys(store.origins))))][part] : length(history.origins) + 1
    state == history.states[old] && return
    number = add_version!(history, [old], state)
    get!(store.origins, number, [old])
    store.branches[branch] = number
end

get_heads(store) = union(Set(values(store.branches)), values(store.records), store.saves)

"The versions of a store that another store also has, or can make too."
function find_known(design, store, others = keys(store.known))
    known = union(Set{Int}(), (store.known[other] for other in others)...)
    design.counts_made === :none && return known
    for number in sort!(collect(keys(store.origins)))
        origins = store.origins[number]
        length(origins) >= (design.counts_made === :merges ? 2 : 1) && issubset(origins, known) && push!(known, number)
    end
    return known
end

function collect!(store, design)
    heads = get_heads(store)
    design.keeps_known && union!(heads, find_known(design, store))
    kept = find_needed(store.origins, heads)
    nearest = find_nearest(store.origins, kept)
    store.origins = Dict(number => nearest[number] for number in kept)
end

"One request of the store `reader`, and the answer of the store `giver`."
function copy!(history, design, reader_number, giver_number; is_lost)
    reader, giver = history.stores[reader_number], history.stores[giver_number]
    known = design.request === :heads ? Set{Int}() : find_known(design, reader, design.request === :known ? [giver_number] : keys(reader.known))
    design.request === :newest && (known = find_newest(reader.origins, known))
    request = union(Set(values(reader.branches)), values(reader.records), known)
    # The store that gives goes back from its branches to the versions that the request names.
    shared = filter(number -> haskey(giver.origins, number), request)
    reached = find_ancestors(number -> number in shared ? Int[] : giver.origins[number], values(giver.branches))
    common = design.gives_known ? find_known(design, giver) : Set{Int}()
    needed = find_needed(giver.origins, union(Set(values(giver.branches)), shared, common))
    sent = setdiff(design.gives_known ? needed : intersect(needed, reached), shared)
    nearest = find_nearest(giver.origins, union(sent, shared))
    received = design.gives_known ? union(sent, shared) : sent
    union!(giver.known[reader_number], received)
    count!(history, :copies)
    count!(history, :named, length(request))
    count!(history, :sent, length(sent))
    is_lost && return
    for number in sort!(collect(sent))
        haskey(reader.origins, number) || (reader.origins[number] = nearest[number])
    end
    if design.sends_links
        for number in union(sent, shared), origin in nearest[number]
            origin in find_ancestors(number -> reader.origins[number], number) || push!(reader.origins[number], origin)
        end
    end
    union!(reader.known[giver_number], received)
    filter!(((name, _),) -> name[1] != giver_number, reader.records)
    foreach(((branch, number),) -> reader.records[(giver_number, branch)] = number, giver.branches)
end

function step!(history, design)
    (; random, stores) = history
    store_number = rand(random, eachindex(stores))
    store = stores[store_number]
    branch, choice = rand(random, sort!(collect(keys(store.branches)))), rand(random)
    records = sort!(collect(values(store.records)))
    if choice < 0.45
        edit!(history, store, branch)
    elseif choice < 0.65
        isempty(records) || merge!(history, design, store, rand(random, records), branch)
    elseif choice < 0.72
        merge!(history, design, store, rand(random, sort!(collect(values(store.branches)))), branch)
    elseif choice < 0.85
        copy!(history, design, store_number, rand(random, setdiff(eachindex(stores), store_number)); is_lost = rand(random) < 0.1)
    elseif choice < 0.92
        collect!(store, design)
    elseif choice < 0.96
        # A new branch starts from a branch of one of the stores, or from a commit of git.
        length(store.branches) < 3 && (store.branches[maximum(keys(store.branches))+1] = rand(random, sort!(collect(get_heads(store)))))
    elseif choice < 0.98
        length(store.branches) > 1 && delete!(store.branches, branch)
    else
        push!(store.saves, store.branches[branch])
    end
end

"Run one history. Return what it counted, and its seed when a merge of it had a wrong start."
function run_history(design, store_count, has_equal_names, seed)
    history = History(Xoshiro(seed), has_equal_names, [Int[]], [zeros(Int, PART_COUNT)], Dict(), [make_store(store_count) for _ in 1:store_count], Dict())
    history.numbers[has_equal_names ? (Int[], zeros(Int, PART_COUNT)) : 0] = FIRST_VERSION
    foreach(_ -> step!(history, design), 1:STEP_COUNT)
    return history.counts, get(history.counts, :wrong_starts, 0) > 0 ? seed : typemax(Int)
end

"The sums of all histories, and the first seed whose history had a wrong start."
function run_histories(design, store_count, has_equal_names)
    tasks = map(Iterators.partition(1:HISTORY_COUNT, cld(HISTORY_COUNT, 4 * Threads.nthreads()))) do seeds
        Threads.@spawn mapreduce(seed -> run_history(design, store_count, has_equal_names, seed), ((counts, seed), (others, other)) -> (mergewith(+, counts, others), min(seed, other)), seeds)
    end
    results = map(fetch, tasks)
    return mergewith(+, map(first, results)...), minimum(last, results)
end

function main()
    println("$HISTORY_COUNT histories with $STEP_COUNT steps each")
    for store_count in (2, 3), has_equal_names in (false, true)
        println("\n$store_count stores, and ", has_equal_names ? "two stores can make the same version" : "each version comes from one store")
        println(rpad("design", 40), join((lpad(name, 14) for name in ("merges", "wrong starts", "conflicts", "lost changes", "named / copy", "sent / copy", "first seed"))))
        for (name, design) in DESIGNS
            counts, seed = run_histories(design, store_count, has_equal_names)
            get_count(name) = get(counts, name, 0)
            get_share(name) = string(round(get_count(name) / get_count(:copies); digits = 1))
            values = [string(get_count(name)) for name in (:merges, :wrong_starts, :more_conflicts, :lost_changes)]
            println(rpad(name, 40), join(lpad(value, 14) for value in [values; get_share(:named); get_share(:sent); seed == typemax(Int) ? "-" : string(seed)]))
        end
    end
end

abspath(PROGRAM_FILE) == (@__FILE__) && main()
