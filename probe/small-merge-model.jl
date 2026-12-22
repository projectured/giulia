# A model of merges that bring single definitions: part 1 of step 1 of plan/pending/a-merge-brings-single-definitions.md.
#
# A program is a list of definitions, each with a version. Three branches get random edits, full merges, small merges and `collect`. An entry of a
# program names another program that it was made from, for all definitions or for a list of them. Beside the store, which `collect` makes smaller,
# the model keeps the whole history. For each merge, it finds the common versions of each definition in two ways:
#
#   by the graph     in the store: one search in the entries for all definitions, and one more for each definition that an entry with a list names;
#   by the history   in the whole history: the common programs of all pairs, without those that another common program has.
#
# The model counts where the two ways differ, and what a merge then does:
#
#   more conflicts   a definition has a conflict, and it has none with the start of the whole history;
#   lost changes     a definition has another version than with the start of the whole history, the merge says nothing, and the version that stays was not
#                    made from the one that goes away.
#
# It also counts how often a `collect` changes what the file `origins` of a branch says: when a line names the program of its entry, and when it names the
# nearest programs behind the entry that git has.
#
# It tests the rule of section 3.2 of the plan: small merges of a source in any order, and then the full merge of the same source, give the same
# program, and ask the same questions, as one full merge with the same decisions. A `collect` can come between any two of these merges.
#
# A conflict is no question when one of its two versions was made from the other one. A decision about a conflict was made from both versions. `one_start`
# counts those of them where the definition has one last common program, and not more.
#
# `merge_versions` follows `choose_version!` of compiler/Merge.gl, and `mark_needed!` does what `find_needed_programs` of server/Collect.gl does.
#
#   julia --startup-file=no --threads=8 probe/small-merge-model.jl [<histories>] [<steps>] [<seed>]
using Random

const HISTORY_COUNT = length(ARGS) > 0 ? parse(Int, ARGS[1]) : 10_000
const STEP_COUNT = length(ARGS) > 1 ? parse(Int, ARGS[2]) : 60
const SEED = length(ARGS) > 2 ? parse(Int, ARGS[3]) : 1
const BRANCH_COUNT = 3
const DEFINITION_COUNT = 4
const DEFINITIONS = 1:DEFINITION_COUNT
const FOR_ALL = 0                            # the definition of an entry for all definitions, and of the graph with only these entries
const FIRST_PROGRAM = 1                      # the empty program
const NO_TEXT = 0                            # the text of a definition that a program does not have

"""
What a design says.

- `small_merges` says what an agent does that needs some definitions of another branch: a small merge (`:small`), a full merge as today (`:full`), or
  nothing (`:none`).
- `has_entries`: a small merge writes an entry with its list.
- `search` says for which definitions a merge searches again: those of an entry that one side has and whose program the other side has (`:shared`),
  or those of each entry that one side has (`:each`).
- `collect` says what `collect` keeps: what it keeps today (`:today`), also each program that an entry names when another program that stays has all
  its edits (`:named`), or each program from which a merge of one definition can start (`:each_definition`).
- `moves_entries`: when the program of an entry goes away, the entry names the nearest programs that stay. Otherwise the entry goes away.
"""
Base.@kwdef struct Design
    small_merges::Symbol = :small
    has_entries::Bool = true
    search::Symbol = :each
    collect::Symbol = :each_definition
    moves_entries::Bool = true
end

const DESIGNS = [
    "full merges in the place of the small ones, as today"     => Design(; small_merges = :full, collect = :today),
    "no merge in the place of the small ones"                  => Design(; small_merges = :none, collect = :today),
    "small merges without entries"                             => Design(; has_entries = false, collect = :today),
    "entries, `collect` as today"                              => Design(; collect = :today),
    "entries, `collect` of proposal 10"                        => Design(; collect = :named, moves_entries = false),
    "the same, an entry moves to the nearest program"          => Design(; collect = :named),
    "entries, `collect` for each definition"                   => Design(),
    "the same, a search only for entries that both sides have" => Design(; search = :shared),
]

struct Entry
    origin::Int
    definition::Int                          # `FOR_ALL`, or the one definition
end

counts_for(entry, definition) = entry.definition == FOR_ALL || entry.definition == definition

"One change of a definition: its text, and all changes that it was made from, with itself."
struct Change
    text::Int
    made_from::BitSet
end

mutable struct History
    const random::Xoshiro
    const design::Design
    const has_deletions::Bool                # branches go away, and new ones come in their places
    const has_saves::Bool                    # some programs are in git
    const origins::Vector{Vector{Entry}}     # the whole history
    const known::Vector{Vector{BitSet}}      # for each program and each definition, the programs whose edits of this definition it has
    const states::Vector{Vector{Int}}        # the change of each definition in each program
    const changes::Vector{Change}
    store::Dict{Int,Vector{Entry}}           # the programs that the store has, with their entries
    const branches::Vector{Int}
    const saves::BitSet                      # the programs that git has; `collect` keeps each of them
    is_counted::Bool
    const counts::Dict{Symbol,Int}
end

function make_history(random, design, has_deletions, has_saves)
    known = [BitSet(FIRST_PROGRAM) for _ in DEFINITIONS]
    return History(random, design, has_deletions, has_saves, [Entry[]], [known], [fill(1, DEFINITION_COUNT)], [Change(NO_TEXT, BitSet(1))],
                   Dict(FIRST_PROGRAM => Entry[]), fill(FIRST_PROGRAM, BRANCH_COUNT), BitSet(), true, Dict{Symbol,Int}())
end

count!(history, name, value = 1) = history.is_counted && (history.counts[name] = get(history.counts, name, 0) + value)
get_text(history, program, definition) = history.changes[history.states[program][definition]].text

function add_change!(history, text, origins...)
    push!(history.changes, Change(text, union(BitSet(length(history.changes) + 1), (history.changes[origin].made_from for origin in origins)...)))
    return length(history.changes)
end

function add_program!(history, state, entries)
    push!(history.origins, entries)
    push!(history.states, state)
    number = length(history.origins)
    push!(history.known, [union(BitSet(number), (history.known[entry.origin][definition] for entry in entries if counts_for(entry, definition))...) for definition in DEFINITIONS])
    history.store[number] = entries
    return number
end

# ----------------------------------------------------------------------------------------------------------------------- the common programs

"The programs that a program was made from in the graph of a definition, and itself."
function find_line(store, definition, start)
    found, waiting = BitSet(), [start]
    while !isempty(waiting)
        number = pop!(waiting)
        number in found && continue
        push!(found, number)
        foreach(entry -> counts_for(entry, definition) && push!(waiting, entry.origin), store[number])
    end
    return found
end

"The last common programs of two programs in the graph of a definition. The empty program stands for none."
function find_bases_in_graph(store, definition, source, target)
    shared = intersect(find_line(store, definition, source), find_line(store, definition, target))
    older = BitSet(entry.origin for number in shared for entry in store[number] if counts_for(entry, definition))
    bases = collect(setdiff(shared, older))
    return isempty(bases) ? [FIRST_PROGRAM] : bases
end

"The last common programs of each definition, as section 3.2 of the plan finds them."
function find_bases_by_graph(history, source, target)
    (; store, design) = history
    for_all = find_bases_in_graph(store, FOR_ALL, source, target)
    return map(DEFINITIONS) do definition
        source_line, target_line = find_line(store, definition, source), find_line(store, definition, target)
        has_entry(line, other_line) = any(entry.definition == definition && (design.search === :each || entry.origin in other_line) for number in line for entry in store[number])
        is_named = has_entry(source_line, target_line) || has_entry(target_line, source_line)
        return is_named ? find_bases_in_graph(store, definition, source, target) : for_all
    end
end

"The same by a slow search through the whole history."
function find_bases_by_history(history, source, target)
    return map(DEFINITIONS) do definition
        shared = intersect(history.known[source][definition], history.known[target][definition])
        bases = [number for number in shared if !any(other -> other != number && number in history.known[other][definition], shared)]
        return isempty(bases) ? [FIRST_PROGRAM] : bases
    end
end

# ------------------------------------------------------------------------------------------------------------------------------- the merges

"The text of a definition after a merge, or `nothing` for a conflict."
function merge_versions(source, target, bases)
    source == target && return target
    all(==(source), bases) && return target
    all(==(target), bases) && return source
    return nothing
end

merge_texts(history, source, target, definition, bases) =
    merge_versions(get_text(history, source, definition), get_text(history, target, definition), [get_text(history, base, definition) for base in bases])

"""
Merge some definitions of a source into a target. `decisions` says for each definition what an agent takes in a conflict: the version of the source, the
one of the target, or a new text. Return the state and the definitions with a conflict.
"""
function merge_definitions!(history, source, target, definitions, decisions; replaces = false)
    by_graph, by_history = find_bases_by_graph(history, source, target), find_bases_by_history(history, source, target)
    state, conflicts = copy(history.states[target]), Int[]
    count!(history, :merges)
    for definition in definitions
        ours, theirs = history.states[target][definition], history.states[source][definition]
        text = merge_texts(history, source, target, definition, by_graph[definition])
        count!(history, :searches)
        if by_graph[definition] != by_history[definition]
            count!(history, :other_starts)
            right = merge_texts(history, source, target, definition, by_history[definition])
            text === nothing && right !== nothing && count!(history, :more_conflicts)
            if text !== nothing && text !== right
                kept, dropped = text == get_text(history, target, definition) ? (ours, theirs) : (theirs, ours)
                count!(history, :lost_changes, !(dropped in history.changes[kept].made_from))
            end
        end
        if replaces
            state[definition] = get_text(history, source, definition) == get_text(history, target, definition) ? ours : add_change!(history, get_text(history, source, definition), ours, theirs)
        elseif text === nothing
            push!(conflicts, definition)
            count!(history, :conflicts)
            is_older(change, other) = change in history.changes[other].made_from
            if is_older(ours, theirs) || is_older(theirs, ours)
                count!(history, :no_questions)
                count!(history, :one_start, length(by_graph[definition]) == 1)
            end
            choice = decisions[definition]
            text = choice === :source ? get_text(history, source, definition) : choice === :target ? get_text(history, target, definition) : length(history.changes) + 1
            state[definition] = add_change!(history, text, ours, theirs)
        elseif get_text(history, source, definition) == get_text(history, target, definition)
            # Both sides have one text, so each later change of it was made from both.
            ours == theirs || (state[definition] = add_change!(history, text, ours, theirs))
        else
            state[definition] = text == get_text(history, target, definition) ? ours : theirs
        end
    end
    return state, conflicts
end

draw_decisions(random) = [rand(random, (:source, :target, :new)) for _ in DEFINITIONS]

"Merge all definitions. Return the program and the definitions with a conflict."
function merge_all!(history, source, target, decisions)
    source in find_line(history.store, FOR_ALL, target) && return target, Int[]
    target in find_line(history.store, FOR_ALL, source) && return source, Int[]
    state, conflicts = merge_definitions!(history, source, target, DEFINITIONS, decisions)
    return add_program!(history, state, [Entry(target, FOR_ALL), Entry(source, FOR_ALL)]), conflicts
end

"Merge only some definitions."
function merge_only!(history, source, target, definitions, decisions; replaces = false)
    # The target has each edit of the source in these definitions.
    open = filter(definition -> !(source in find_line(history.store, definition, target)), definitions)
    isempty(open) && return target, Int[]
    state, conflicts = merge_definitions!(history, source, target, open, decisions; replaces)
    entries = history.design.has_entries ? [Entry(source, definition) for definition in open] : Entry[]
    return add_program!(history, state, [Entry(target, FOR_ALL); entries]), conflicts
end

# ------------------------------------------------------------------------------------------------------------------------------- `collect`

"Mark the programs from which a merge in the graph of a definition can start: those that no program made from them replaces for the same branches."
function mark_needed!(needed, store, numbers, definition, heads)
    users = Dict(number => BitSet(index for (index, head) in enumerate(heads) if head == number) for number in numbers)
    made = Dict(number => Int[] for number in numbers)
    for number in numbers
        foreach(other -> union!(users[number], users[other]), made[number])
        isempty(users[number]) && continue
        any(other -> users[other] == users[number], made[number]) || push!(needed, number)
        foreach(entry -> counts_for(entry, definition) && push!(made[entry.origin], number), store[number])
    end
    return needed
end

"The programs that stay, from the rule of the design. `numbers` are those of the store, the newest one first."
function find_kept(history, numbers)
    (; store, design) = history
    branches = [history.branches; collect(history.saves)]
    kept = mark_needed!(BitSet(branches), store, numbers, FOR_ALL, branches)
    if design.collect === :each_definition
        foreach(definition -> mark_needed!(kept, store, numbers, definition, branches), DEFINITIONS)
    elseif design.collect === :named
        reached = union((find_line(store, definition, branch) for definition in DEFINITIONS, branch in branches)...)
        named = BitSet(entry.origin for number in reached for entry in store[number] if entry.definition != FOR_ALL)
        for number in numbers
            has_newer = any(other -> other > number && number in find_line(store, FOR_ALL, other), kept)
            number in named && has_newer && push!(kept, number)
        end
    end
    return kept
end

"""
What the file `origins` of a program says: the entries with a list behind it that no later entry replaced. Such an entry names a program whose edits no
entry for all definitions brings.
"""
function find_lines(store, program)
    for_all = find_line(store, FOR_ALL, program)
    named = Set(entry for number in for_all for entry in store[number] if entry.definition != FOR_ALL && !(entry.origin in for_all))
    is_replaced(entry) = any(other -> other != entry && other.definition == entry.definition && entry.origin in find_line(store, entry.definition, other.origin), named)
    return filter(!is_replaced, named)
end

"The same with another rule: the file names the nearest programs behind the entries that git has."
function find_saved_lines(history, program)
    (; store, saves) = history
    for_all, lines = find_line(store, FOR_ALL, program), Set{Entry}()
    for definition in DEFINITIONS
        saved = setdiff(intersect(find_line(store, definition, program), saves), for_all)
        for number in saved
            any(other -> other != number && number in find_line(store, definition, other), saved) || push!(lines, Entry(number, definition))
        end
    end
    return lines
end

"Delete what no branch needs. Each entry of a program that stays names the nearest programs that stay."
function collect!(history)
    (; store, design) = history
    lines = [find_lines(store, branch) for branch in history.branches]
    saved_lines = [find_saved_lines(history, branch) for branch in history.branches]
    numbers = sort!(collect(keys(store)); rev = true)
    kept = find_kept(history, numbers)
    nearest = Dict{Tuple{Int,Int},BitSet}()
    for number in reverse(numbers), definition in FOR_ALL:DEFINITION_COUNT
        found = BitSet()
        for entry in store[number]
            counts_for(entry, definition) || continue
            if entry.origin in kept
                push!(found, entry.origin)
            elseif entry.definition == FOR_ALL || design.moves_entries
                union!(found, nearest[entry.origin, definition])
            end
        end
        nearest[number, definition] = found
    end
    history.store = Dict(number => [[Entry(origin, FOR_ALL) for origin in nearest[number, FOR_ALL]];
                                    [Entry(origin, definition) for definition in DEFINITIONS for origin in setdiff(nearest[number, definition], nearest[number, FOR_ALL])]] for number in kept)
    count!(history, :collects)
    count!(history, :branches_with_lines, count(!isempty, lines))
    count!(history, :branches_with_other_lines, count(((branch, old_lines),) -> find_lines(history.store, branch) != old_lines, zip(history.branches, lines)))
    count!(history, :branches_with_saved_lines, count(!isempty, saved_lines))
    count!(history, :other_saved_lines, count(((branch, old_lines),) -> find_saved_lines(history, branch) != old_lines, zip(history.branches, saved_lines)))
    count!(history, :programs, length(kept))
    count!(history, :list_entries, sum(count(entry -> entry.definition != FOR_ALL, entries) for entries in values(history.store)))
end

# --------------------------------------------------------------------------------------------------------------------------------- the rule

"Test the rule for two branches. The history is the same after it."
function test_rule!(history, source_branch, target_branch)
    (; random, branches) = history
    source, target, decisions = branches[source_branch], branches[target_branch], draw_decisions(random)
    old_store, program_count, change_count = copy(history.store), length(history.origins), length(history.changes)
    history.is_counted = false
    describe(program) = [(text = get_text(history, program, definition)) > change_count ? :new : text for definition in DEFINITIONS]
    merged, conflicts = merge_all!(history, source, target, decisions)
    expected = describe(merged)
    delete!(history.store, merged == source || merged == target ? 0 : merged)
    asked, waiting = Int[], shuffle(random, collect(DEFINITIONS))
    resize!(waiting, rand(random, 1:DEFINITION_COUNT))
    while !isempty(waiting)
        definitions = splice!(waiting, 1:rand(random, 1:length(waiting)))
        branches[target_branch], found = merge_only!(history, source, branches[target_branch], definitions, decisions)
        append!(asked, found)
        rand(random) < 0.3 && collect!(history)
    end
    branches[target_branch], found = merge_all!(history, source, branches[target_branch], decisions)
    append!(asked, found)
    is_equal = describe(branches[target_branch]) == expected && sort!(asked) == conflicts
    branches[target_branch] = target
    history.store = old_store
    foreach(list -> resize!(list, program_count), (history.origins, history.known, history.states))
    resize!(history.changes, change_count)
    history.is_counted = true
    count!(history, :rule_tests)
    is_equal || count!(history, :rule_breaks)
end

# -------------------------------------------------------------------------------------------------------------------------------- the steps

"Change, add or delete one definition. Sometimes an edit brings back an old text."
function edit!(history, branch)
    (; random, branches) = history
    old, definition = branches[branch], rand(random, DEFINITIONS)
    choice, current = rand(random), get_text(history, old, definition)
    text = choice < 0.08 ? NO_TEXT : choice < 0.2 ? rand(random, history.changes).text : length(history.changes) + 1
    text == current && return
    state = copy(history.states[old])
    state[definition] = add_change!(history, text, state[definition])
    branches[branch] = add_program!(history, state, [Entry(old, FOR_ALL)])
    history.has_saves && rand(random) < 0.3 && push!(history.saves, branches[branch])
end

"The definitions of a small merge: some by their names, or all that both programs have."
function choose_definitions(history, source, target)
    has_both(definition) = get_text(history, source, definition) != NO_TEXT && get_text(history, target, definition) != NO_TEXT
    rand(history.random) < 0.25 && return filter(has_both, DEFINITIONS)
    return sort!(shuffle(history.random, collect(DEFINITIONS))[1:rand(history.random, 1:2)])
end

function step!(history)
    (; random, branches, design) = history
    target, source = shuffle(random, collect(1:BRANCH_COUNT))
    choice = rand(random)
    if choice < 0.45
        edit!(history, target)
    elseif choice < 0.65
        design.small_merges === :none && return
        if design.small_merges === :full
            branches[target], _ = merge_all!(history, branches[source], branches[target], draw_decisions(random))
            return
        end
        definitions = choose_definitions(history, branches[source], branches[target])
        branches[target], _ = merge_only!(history, branches[source], branches[target], definitions, draw_decisions(random); replaces = rand(random) < 0.1)
    elseif choice < 0.77
        branches[target], _ = merge_all!(history, branches[source], branches[target], draw_decisions(random))
    elseif choice < 0.87
        collect!(history)
    elseif choice < 0.97
        design.small_merges === :small && test_rule!(history, source, target)
    elseif history.has_deletions
        # A branch goes away, and a new one starts from another branch.
        branches[target] = branches[source]
    end
end

function play_history(design, has_deletions, has_saves, number)
    history = make_history(Xoshiro(hash((SEED, number))), design, has_deletions, has_saves)
    foreach(_ -> step!(history), 1:STEP_COUNT)
    return history.counts
end

function play_histories(design, has_deletions, has_saves)
    parts = collect(Iterators.partition(1:HISTORY_COUNT, max(1, HISTORY_COUNT ÷ (4 * Threads.nthreads()))))
    tasks = [Threads.@spawn mapreduce(number -> play_history(design, has_deletions, has_saves, number), mergewith!(+), part; init = Dict{Symbol,Int}()) for part in parts]
    return mapreduce(fetch, mergewith!(+), tasks)
end

# ------------------------------------------------------------------------------------------------------------------------------ the example

"""
The smallest history that shows why a merge looks at each entry that one side has, and why `collect` looks at each definition:

    1 ── 2 ── 3 ───── 5      Alice   3 changes another definition, and 5 merges the library
    │    └─── 4 ─────┘       library 2 has the text 2 of the definition 1, and 4 changes it to the text 4
    └──────── 6              Bob     took the definition 1 from the program 3 of Alice, and changed nothing

Then Bob merges the library. The library made the text 4 from the text of Bob, so it must come without a conflict.
"""
function play_example(design)
    history = make_history(Xoshiro(1), design, false, false)
    alice, library, bob = 1:3
    edit(branch, definition, text) = begin
        state = copy(history.states[history.branches[branch]])
        state[definition] = add_change!(history, text, state[definition])
        history.branches[branch] = add_program!(history, state, [Entry(history.branches[branch], FOR_ALL)])
    end
    edit(library, 1, 2)
    history.branches[alice] = history.branches[library]
    edit(alice, 2, 3)
    edit(library, 1, 4)
    history.branches[alice], _ = merge_all!(history, history.branches[library], history.branches[alice], fill(:target, DEFINITION_COUNT))
    history.branches[bob], _ = merge_only!(history, 3, history.branches[bob], [1], fill(:target, DEFINITION_COUNT))
    results = map((false, true)) do has_collect
        has_collect && collect!(history)
        source, target = history.branches[library], history.branches[bob]
        bases = find_bases_by_graph(history, source, target)[1]
        text = merge_texts(history, source, target, 1, bases)
        return "from the program $(join(bases, ", ")): " * (text === nothing ? "a conflict" : "the text $text")
    end
    return "before `collect` $(results[1]); after it $(results[2])"
end

const COLUMNS = [:rule_tests, :rule_breaks, :searches, :other_starts, :more_conflicts, :lost_changes, :conflicts, :no_questions, :one_start, :collects, :programs, :list_entries, :branches_with_lines,
                 :branches_with_other_lines, :branches_with_saved_lines, :other_saved_lines]

println("the example")
foreach(((name, design),) -> design.small_merges === :small && design.has_entries && println("  ", rpad(name, 58), play_example(design)), DESIGNS)
println("$HISTORY_COUNT histories with $STEP_COUNT steps each, seed $SEED")
const WORLDS = ["three branches that stay" => (false, false), "branches go away, and new ones come" => (true, false), "the same, and git has some programs" => (true, true)]
for (world, (has_deletions, has_saves)) in WORLDS
    println("\n", world)
    for (name, design) in DESIGNS
        counts = play_histories(design, has_deletions, has_saves)
        println("  ", name)
        for column in COLUMNS
            haskey(counts, column) && println("    ", rpad(column, 26), lpad(counts[column], 10))
        end
        haskey(counts, :conflicts) && println("    ", rpad("no question", 26), lpad(round(100 * get(counts, :no_questions, 0) / counts[:conflicts]; digits = 1), 10), " % of the conflicts")
        println("    ", rpad("programs", 26), lpad(round(counts[:programs] / counts[:collects]; digits = 2), 10), " after a `collect`")
    end
end
