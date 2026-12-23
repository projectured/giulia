# Two agents that both merge the same two versions, each one in its own direction: part 3 of step 1 of
# plan/pending/a-store-copies-the-versions-of-another-store.md.
#
# In each round, both agents start from one program, make 1 to 6 random edits, get the version of the other one, and merge it into their own. Where
# both edited a part, a person decides, and both agents get the same decision. The probe compares the two results part by part. Then each agent gets
# the result of the other one and merges again. A person has nothing more to decide, so each conflict of these merges is one that no person made.
# The two agents go on until both have the same program, at most 3 times. The counts say if a round had no decision, one decision, or a decision with
# two texts: a merge shows the version of the source without the conditions that only the target has, so the text of one side can differ between the
# two directions.
#
#   today    Two servers in Julia, each with a store and a clone of one git repository, exchange with `save` and `load`.
#   copied   The programs go from one agent to the other one as they are, with each key of a place, as `giulia copy` brings them. Each agent
#            counts its short numbers on from the largest one that it knows, as a store does today.
#   apart    The same, but no two agents give one short number. This stands for a number with the identifier of a store.
#
# The last part loads one commit into two stores and compares the keys of the places.
#
#   julia --startup-file=no --project probe/merges-in-both-directions.jl <today|copied|apart|load> <rounds> <seed>
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("GitUse", "MergeComparison")
using Giulia: PARTS, answer_merge!, find_bases, get_files

const PART_NAMES = Dict(PART_NAME => "name", PART_PLACE => "place", PART_CONTENT => "content", PART_SHORT_NUMBER => "short number",
                        PART_REQUIRES => "requires", PART_PROVIDES => "provides", PART_DECLARES => "declares")
const FIRST_NUMBERS = 1_000_000              # the short numbers of the second agent start here in the kind `apart`

count!(counts, name, value = 1) = (counts[name] = get(counts, name, 0) + value)

# ------------------------------------------------------------------------------------------------------------ programs that go over as they are

"The versions of both agents, with their origins. `theirs` is the version that an agent got from the other one."
struct CopiedPrograms
    random::MersenneTwister
    is_apart::Bool
    versions::Vector{Giulia.CheckedProgram}
    origins::Dict{Int,Vector{Int}}
    heads::Vector{Int}
    theirs::Vector{Int}
    last_numbers::Vector{Int}
end

make_copied_programs(random, is_apart) =
    CopiedPrograms(random, is_apart, [make_checked_program(Giulia.EMPTY_PROGRAM.program)], Dict(1 => Int[]), [1, 1], [1, 1], [0, is_apart ? FIRST_NUMBERS : 0])

get_checked(world::CopiedPrograms, agent) = world.versions[world.heads[agent]]
get_theirs(world::CopiedPrograms, agent) = world.versions[world.theirs[agent]]

"Take the largest short number that an agent knows now. The one of the kind `apart` counts only its own numbers."
function take_last_number!(world, agent, program)
    numbers = [parse(Int, number) for number in values(program.short_numbers)]
    world.is_apart && filter!(number -> (number > FIRST_NUMBERS) == (agent == 2), numbers)
    world.last_numbers[agent] = maximum(numbers; init = world.last_numbers[agent])
end

"Give an agent a version. Two agents that make the same program from the same versions have one version."
function add_version!(world, agent, program, origins)
    take_last_number!(world, agent, program)
    found = findfirst(number -> length(origins) > 1 && issetequal(world.origins[number], origins) && has_same_parts(world.versions[number].program, program), eachindex(world.versions))
    if found === nothing
        push!(world.versions, make_checked_program(program, get_checked(world, agent)))
        found = length(world.versions)
        world.origins[found] = origins
    end
    world.heads[agent] = found
end

function edit!(world::CopiedPrograms, agent, arguments, input)
    edited = edit_program(Giulia.make_edit(arguments[1], arguments[2:end], input), get_checked(world, agent), rand(world.random, UInt64), Ref(world.last_numbers[agent]))
    add_version!(world, agent, edited.program, [world.heads[agent]])
end

"Give each agent the version of the other one."
function exchange!(world::CopiedPrograms)
    world.theirs .= reverse(world.heads)
    foreach(agent -> take_last_number!(world, agent, get_theirs(world, agent).program), 1:2)
end

function merge_theirs!(world::CopiedPrograms, agent, resolutions)
    source, target = world.theirs[agent], world.heads[agent]
    source_ancestors, target_ancestors = find_number_ancestors(world.origins, source), find_number_ancestors(world.origins, target)
    haskey(target_ancestors, source) && return
    haskey(source_ancestors, target) && return world.heads[agent] = source
    bases = [world.versions[number].program for number in find_bases(source_ancestors, target_ancestors)]
    merged = merge_programs(bases, world.versions[source].program, get_checked(world, agent), target; resolutions, seed = rand(world.random, UInt64),
                            last_number = Ref(world.last_numbers[agent]))
    add_version!(world, agent, merged.program, [target, source])
    return
end

take_theirs!(world::CopiedPrograms, agent) = (world.heads[agent] = world.theirs[agent])

# ------------------------------------------------------------------------------------------------------------------------------- two servers and git

"An agent has a server and a clone. `commits` has the last commit of each one, and `theirs` the branch with the version of the other one."
mutable struct GitPrograms
    const servers::Vector{Giulia.Server}
    const folders::Vector{String}
    const branches::Vector{String}
    const theirs::Vector{String}
    const commits::Vector{String}
    const their_commits::Vector{String}
    round::Int
end

get_checked(world::GitPrograms, agent) = get_checked_program(world.servers[agent].store, world.branches[agent])
get_theirs(world::GitPrograms, agent) = get_checked_program(world.servers[agent].store, world.theirs[agent])

function send!(world, agent, arguments...; input = "")
    answer = ask_server(world.servers[agent], arguments...; input)
    answer.is_good || throw(EditException(answer.text))
    return answer.text
end

edit!(world::GitPrograms, agent, arguments, input) = send!(world, agent, arguments[1], world.branches[agent], arguments[2:end]...; input)

"Save the program of an agent as a commit that was made from some commits."
function commit!(world, agent, parents)
    folder = world.folders[agent]
    send!(world, agent, "save", world.branches[agent], folder)
    git(folder, "add", "-A")
    parent_words = collect(Iterators.flatten(("-p", parent) for parent in unique(parents)))
    world.commits[agent] = git(folder, "commit-tree", git(folder, "write-tree"), parent_words..., "-m", "round $(world.round)")
    git(folder, "update-ref", "HEAD", world.commits[agent])
end

function exchange!(world::GitPrograms)
    world.round += 1
    for agent in 1:2
        git(world.folders[agent], "diff", "--quiet", "HEAD"; is_refused = false)
    end
    for agent in 1:2
        folder, other = world.folders[agent], 3 - agent
        git(folder, "fetch", "-q", world.folders[other], "HEAD:refs/other/$(world.round)")
        world.theirs[agent], world.their_commits[agent] = "theirs-$(world.round)", world.commits[other]
        send!(world, agent, "load", folder, world.theirs[agent], world.commits[other])
    end
end

function merge_theirs!(world::GitPrograms, agent, resolutions)
    answer_merge!(world.servers[agent], world.theirs[agent], world.branches[agent], resolutions, typemax(Int))
    commit!(world, agent, [world.commits[agent], world.their_commits[agent]])
end

function take_theirs!(world::GitPrograms, agent)
    world.branches[agent] = world.theirs[agent]
    world.commits[agent] = world.their_commits[agent]
    git(world.folders[agent], "reset", "-q", "--hard", world.commits[agent])
end

# ---------------------------------------------------------------------------------------------------------------------------------- the rounds

"The parts that differ between two programs, each as its thing and its part."
find_different_parts(program, other) = [(thing, part) for thing in union(keys(program.contents), keys(other.contents), keys(program.names), keys(other.names))
                                        for part in PARTS if get_hash(get_part(program, thing, part)) != get_hash(get_part(other, thing, part))]
has_same_parts(program, other) = isempty(find_different_parts(program, other))

"How many things of the version of the other agent have another short number after the merge."
count_new_numbers(theirs, merged) = count(((thing, number),) -> get(merged.short_numbers, thing, number) != number, theirs.short_numbers)

"What a person decides about some conflicts: the version of one side holds."
function decide_for(conflicts, side)
    chosen = [conflict => getfield(conflict, side) for conflict in conflicts]
    texts = unique(String[text for (_, text) in chosen if text !== nothing])
    removed = String[conflict.slot for (conflict, text) in chosen if text === nothing || text === conflict.source && conflict.target !== nothing && get_head(text) != get_head(conflict.target)]
    return Resolutions(join(texts, "\n"), removed)
end

"The text of a decision without the short numbers, which can differ between two agents."
hide_short_numbers(conflicts, side) = sort!(unique(replace(string(getfield(conflict, side)), r"[₀-₉]+" => "") for conflict in conflicts))

"The conflicts of a merge, which are none when it was made."
function find_conflicts!(world, agent)
    try
        merge_theirs!(world, agent, Resolutions())
        return Giulia.MergeConflict[]
    catch exception
        exception isa MergeException || rethrow()
        return exception.conflicts
    end
end

"Merge the version of the other agent, where the version of the agent `winner` holds in each conflict. Return the conflicts."
function merge_with_winner!(world, agent, winner)
    conflicts = find_conflicts!(world, agent)
    isempty(conflicts) || merge_theirs!(world, agent, decide_for(conflicts, winner == agent ? :target : :source))
    return conflicts
end

"One round. It returns why it stopped early, or `nothing`."
function play_round!(random, world, counts)
    for agent in 1:2, _ in 1:rand(random, 1:6)
        arguments, input = choose_random_edit(random, get_checked(world, agent))
        try
            edit!(world, agent, arguments, input)
            count!(counts, "edits")
        catch exception
            exception isa Union{EditException,ReadException} || rethrow()
        end
    end
    world isa GitPrograms && foreach(agent -> commit!(world, agent, [world.commits[agent]]), 1:2)
    winner, kind = rand(random, 1:2), "no decision"
    add!(name, value = 1) = count!(counts, "$kind, $name", value)
    for turn in 1:4
        exchange!(world)
        theirs = [get_theirs(world, agent).program for agent in 1:2]
        if turn == 4 || has_same_parts(theirs...)
            return add!(turn == 1 ? "rounds without a merge" : turn == 4 ? "rounds that end with two programs" : "rounds that end with one program after $(turn - 1) merges")
        end
        bases = [get_checked(world, agent).program for agent in 1:2]
        conflicts = [merge_with_winner!(world, agent, winner) for agent in 1:2]
        if turn == 1 && any(!isempty, conflicts)
            texts = [hide_short_numbers(conflicts[agent], winner == agent ? :target : :source) for agent in 1:2]
            kind = allequal(texts) ? "one decision" : "a decision with two texts"
        end
        merged = [get_checked(world, agent).program for agent in 1:2]
        foreach(conflict -> add!("turn $turn: conflicts in the part $(PART_NAMES[conflict.part])"), Iterators.flatten(conflicts))
        add!("turn $turn: things of the other agent with a new short number", sum(count_new_numbers(theirs[agent], merged[agent]) for agent in 1:2))
        differences = find_different_parts(merged...)
        foreach(part -> add!("turn $turn: things with two versions of the part $(PART_NAMES[part])"), last.(differences))
        add!("turn $turn: pairs of merges", 1)
        add!("turn $turn: pairs of merges with the same result", isempty(differences))
        # The first pairs of merges in the kind `apart` that differ and that no person decided.
        examples = get!(() -> [], counts, "examples")
        is_example = turn == 1 && kind == "no decision" && !isempty(differences) && world isa CopiedPrograms && world.is_apart && length(examples) < 3
        is_example && push!(examples, (; round = counts["rounds"], versions = [(thing, PART_NAMES[part], [get_part(program, thing, part) for program in (bases..., merged...)])
                                                                              for (thing, part) in differences]))
    end
end

function play_rounds!(random, world, round_count)
    counts = Dict{String,Any}()
    for _ in 1:round_count
        count!(counts, "rounds")
        try
            play_round!(random, world, counts)
        catch exception
            exception isa Union{EditException,MergeException,ReadException} || rethrow()
            count!(counts, "rounds that stopped: " * describe_stop(exception))
        end
        # Both agents start the next round from one program.
        world isa GitPrograms && foreach(agent -> commit!(world, agent, [world.commits[agent]]), 1:2)
        exchange!(world)
        has_same_parts(get_theirs(world, 1).program, get_theirs(world, 2).program) || take_theirs!(world, 2)
    end
    return counts
end

describe_stop(exception::MergeException) = "a conflict of the parts " * join(sort!(unique(PART_NAMES[conflict.part] for conflict in exception.conflicts)), ", ")
describe_stop(exception::ReadException) = "a decision that is not clear"
describe_stop(exception::EditException) = contains(exception.message, "has another method") ? "two methods with the same types" : first(exception.message, 60)

"Load one commit into two stores, where one store is empty and the other one has another program or an older commit. Compare the keys."
function compare_loads(random, round_count)
    counts = Dict{String,Any}()
    with_stores(4) do folder, ask, servers
        for round in 1:round_count
            commits = map(1:2) do _
                foreach(1:3) do _
                    arguments, input = choose_random_edit(random, get_checked_program(servers[1].store, "main"))
                    ask_server(servers[1], arguments[1], "main", arguments[2:end]...; input)
                end
                ask(servers[1], "save", "main", folder)
                commit_folder(folder)
            end
            # The second server loads each commit, the third one only the last one, and the fourth one loads it into a new branch.
            ask(servers[2], "load", folder, "main", commits[1])
            ask(servers[2], "load", folder, "main", commits[2])
            ask(servers[3], "load", folder, "main", commits[2])
            ask(servers[4], "load", folder, "branch-$round", commits[2])
            programs = [get_checked_program(servers[index].store, index == 4 ? "branch-$round" : "main").program for index in 1:4]
            for (name, first, second) in (("the store that made the commit, and one that loaded it", 1, 2), ("two stores that loaded each commit", 2, 3), ("two stores with other branches", 2, 4))
                differences = find_different_parts(programs[first], programs[second])
                count!(counts, "$name: commits", 1)
                count!(counts, "$name: commits with the same keys", isempty(differences))
                foreach(part -> count!(counts, "$name: things with two versions of the part $(PART_NAMES[part])"), last.(differences))
            end
        end
    end
    return counts
end

function run_kind(kind, round_count, seed)
    random = MersenneTwister(seed)
    kind == "load" && return compare_loads(random, round_count)
    kind == "today" || return play_rounds!(random, make_copied_programs(random, kind == "apart"), round_count)
    return with_stores(2) do folder, _, servers
        mktempdir() do copies
            folders = [joinpath(copies, "copy$agent") for agent in 1:2]
            git(folder, "commit", "-q", "--allow-empty", "-m", "start")
            foreach(copy -> git(copies, "clone", "-q", folder, copy), folders)
            start = git(folder, "rev-parse", "HEAD")
            world = GitPrograms(servers, folders, ["main", "main"], ["", ""], [start, start], ["", ""], 0)
            foreach(agent -> commit!(world, agent, [start]), 1:2)
            play_rounds!(random, world, round_count)
        end
    end
end

const KIND, ROUND_COUNT, SEED = ARGS[1], parse(Int, ARGS[2]), parse(Int, ARGS[3])
const COUNTS = run_kind(KIND, ROUND_COUNT, SEED)
println("kind $KIND, $ROUND_COUNT rounds, seed $SEED")
for (name, value) in sort!(collect(COUNTS); by = first)
    name == "examples" || println(lpad(value, 7), "  ", name)
end
describe(version) = version isa Giulia.Content ? repr(version.text) : repr(version)
for (; round, versions) in get(COUNTS, "examples", [])
    println("round $round: two merges without a decision gave two versions of")
    for (thing, part, (first, second, merged, other)) in versions
        println("  $thing, $part\n    agent 1: $(describe(first))\n    agent 2: $(describe(second))\n    merge 1: $(describe(merged))\n    merge 2: $(describe(other))")
    end
end
