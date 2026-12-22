# How often a store finds the program of an entry that came through git: part 4 of step 1 of plan/pending/a-merge-brings-single-definitions.md.
#
# Two servers, each with a store of its own, share four branches through one git repository. Two agents work in each store, and each one has a clone
# and a branch of its own. The program has eight functions. An agent edits one function, commits its program with `giulia save`, or takes one or two
# functions of another agent: from the branch of the other one in the same store, or from its last commit, which `giulia load` brings.
#
# No server has a small merge now. So the probe sets the text of the other agent, and keeps the entry itself. It writes the file `origins` as section
# 3.6 of the plan says, and the hash of all files with it. The two servers ignore both files. The probe computes this hash for each program from
# which an agent takes a function, also when nobody saved it.
#
# When a store loads a commit, the probe looks for each new line of its file `origins`. The store finds it when it has a program with this hash: one
# that an agent of the store saved, or one of a commit that it loaded. The probe counts this at the load, and again when each store has the last commit
# of each agent. `saved` is another rule: the entry names the newest saved program of the other branch in which the function has the same text as in the
# newest program, and only without such a program it names the newest one.
#
# It stops when a commit has another hash in the store that loads it than in the one that made it.
#
#   julia --startup-file=no --project probe/small-merge-git.jl <steps> <edits for each commit> <seed>
include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("GitUse")
using Giulia: compute_files_hash, find_programs, get_files

const STEP_COUNT, EDITS_EACH_COMMIT, SEED = parse.(Int, ARGS)
const FUNCTION_COUNT = 8
const HASH_NAME = "hash-with-origins"

struct Line
    definition::Int
    from::String                             # the agent whose function it is
    hash::String                             # the program of the entry
    saved_hash::String                       # the one that the other rule names
end

"A program of an agent. `texts` has the number in each function, and `lines` what its file `origins` says."
struct Step
    number::Int
    texts::Vector{Int}
    lines::Vector{Line}
end

mutable struct Agent
    const name::String
    const store::Int
    const folder::String
    const steps::Vector{Step}                # in the store of the agent, in their order
end

mutable struct World
    const random::MersenneTwister
    const servers::Vector{Giulia.Server}
    const agents::Vector{Agent}
    const copies::Dict{Tuple{Int,String},Vector{Step}}        # the commits of an agent in the other store, in their order
    const hashes::Vector{Dict{String,Int}}                    # for each store, the programs that it finds by a hash
    const commits::Dict{Tuple{Int,String},String}             # the last commit of each agent that a store loaded
    const loaded::Dict{Tuple{Int,String,Line},Bool}           # each line that came into a store, and whether the store found it then
    last_text::Int
    counts::Dict{String,Int}
end

count!(world, name, value = 1) = world.counts[name] = get(world.counts, name, 0) + value

function send!(world, store, arguments...; input = "")
    answer = ask_server(world.servers[store], arguments...; input)
    answer.is_good || error("$(join(arguments, ' ')): $(answer.text)")
    return answer.text
end

make_text(index, value) = "function f$index(x::Int)\n    return x + $value\nend\n"
write_lines(lines) = "# origins\n" * join("f$(line.definition)  $(line.hash)\n" for line in sort(lines; by = line -> (line.definition, line.hash)))

"The hash of the files of a branch and of its file `origins`, which a program without a line does not have."
function compute_hash(world, store, branch, lines)
    files = copy(get_files(get_checked_program(world.servers[store].store, branch)))
    isempty(lines) || (files["origins"] = write_lines(lines))
    return compute_files_hash(files)
end

get_number(world, store, branch) = get_program_number(world.servers[store].store, branch)

"Set some functions of an agent, and remember the program with its lines."
function set_functions!(world, agent, changes, new_lines)
    old = last(agent.steps)
    texts = copy(old.texts)
    foreach(((index, value),) -> texts[index] = value, changes)
    send!(world, agent.store, "set", agent.name; input = join((make_text(index, value) for (index, value) in changes), "\n"))
    # A newer entry about a function of the same agent takes the place of the old one.
    lines = [filter(line -> !any(new -> new.definition == line.definition && new.from == line.from, new_lines), old.lines); new_lines]
    push!(agent.steps, Step(get_number(world, agent.store, agent.name), texts, lines))
end

function edit!(world, agent)
    set_functions!(world, agent, [rand(world.random, 1:FUNCTION_COUNT) => (world.last_text += 1)], Line[])
    count!(world, "edits")
end

function commit!(world, agent)
    (; folder, name, store) = agent
    (; number, lines) = last(agent.steps)
    hash = compute_hash(world, store, name, lines)
    haskey(world.hashes[store], hash) && return
    send!(world, store, "save", name, folder)
    isempty(lines) ? rm(joinpath(folder, "origins"); force = true) : write(joinpath(folder, "origins"), write_lines(lines))
    write(joinpath(folder, HASH_NAME), hash * "\n")
    commit_folder(folder)
    git(folder, "push", "-q", "origin", "HEAD:refs/heads/$name")
    world.hashes[store][hash] = number
    count!(world, "commits")
end

"Bring the commits of an agent into the other store, and look for each new line."
function load!(world, store, other)
    reader = first(agent for agent in world.agents if agent.store == store)
    git(reader.folder, "fetch", "-q", "origin")
    newest, known = git(reader.folder, "rev-parse", "origin/$(other.name)"), world.commits[store, other.name]
    newest == known && return
    send!(world, store, "load", reader.folder, "copy-$(other.name)", newest)
    by_hash = Dict(line_hash(world, other, step) => step for step in other.steps if haskey(STEP_HASHES, (other.name, step.number)))
    for commit in split(git(reader.folder, "rev-list", "--reverse", "$known..$newest"))
        hash = git(reader.folder, "show", "$commit:$HASH_NAME")
        number = only(find_programs(world.servers[store].store, "", String(commit)))
        step = by_hash[hash]
        push!(world.copies[store, other.name], Step(number, step.texts, step.lines))
        world.hashes[store][hash] = number
    end
    world.commits[store, other.name] = newest
    copied = last(world.copies[store, other.name])
    compute_hash(world, store, "copy-$(other.name)", copied.lines) == git(reader.folder, "show", "$newest:$HASH_NAME") || error("a commit has another hash in the other store")
    # A line stands in many commits of a branch, and it counts one time.
    for step in world.copies[store, other.name], line in step.lines
        get!(() -> haskey(world.hashes[store], line.hash), world.loaded, (store, other.name, line))
    end
    count!(world, "loads")
end

const STEP_HASHES = Dict{Tuple{String,Int},String}()
line_hash(world, agent, step) = STEP_HASHES[agent.name, step.number]

"Remember the hash of the newest program of an agent."
function keep_hash!(world, agent)
    step = last(agent.steps)
    return get!(() -> compute_hash(world, agent.store, agent.name, step.lines), STEP_HASHES, (agent.name, step.number))
end

function take_functions!(world, agent, other)
    is_same_store = agent.store == other.store
    is_same_store || load!(world, agent.store, other)
    steps = is_same_store ? other.steps : world.copies[agent.store, other.name]
    source, own = last(steps), last(agent.steps)
    different = filter(index -> source.texts[index] != own.texts[index], 1:FUNCTION_COUNT)
    isempty(different) && return
    taken = shuffle(world.random, different)[1:min(rand(world.random, 1:2), end)]
    hash = is_same_store ? keep_hash!(world, other) : find_hash(world, agent.store, source.number)
    lines = map(taken) do index
        saved = findlast(step -> step.texts[index] == source.texts[index] && find_hash(world, agent.store, step.number) !== nothing, steps)
        # Between this program and the newest one, the function must not change.
        is_steady = saved !== nothing && all(step -> step.texts[index] == source.texts[index], steps[saved:end])
        return Line(index, other.name, hash, is_steady ? find_hash(world, agent.store, steps[saved].number) : hash)
    end
    set_functions!(world, agent, [index => source.texts[index] for index in taken], lines)
    count!(world, is_same_store ? "small merges in one store" : "small merges from git")
end

"The hash of a program that a store finds by it, or `nothing`."
function find_hash(world, store, number)
    for (hash, other) in world.hashes[store]
        other == number && return hash
    end
    return nothing
end

function run_probe(folder, servers, copies)
    git(folder, "commit", "-q", "--allow-empty", "-m", "start")
    agents = map(enumerate(("a", "b", "c", "d"))) do (index, name)
        git(copies, "clone", "-q", folder, name)
        Agent(name, (index + 1) ÷ 2, joinpath(copies, name), Step[])
    end
    world = World(MersenneTwister(SEED), servers, agents, Dict(), [Dict(), Dict()], Dict(), Dict(), 0, Dict())
    # All agents start from one commit.
    texts = zeros(Int, FUNCTION_COUNT)
    send!(world, 1, "set", "main"; input = join((make_text(index, 0) for index in 1:FUNCTION_COUNT), "\n"))
    hash = compute_hash(world, 1, "main", Line[])
    send!(world, 1, "save", "main", agents[1].folder)
    write(joinpath(agents[1].folder, HASH_NAME), hash * "\n")
    start = commit_folder(agents[1].folder)
    git(agents[1].folder, "push", "-q", "origin", "HEAD:refs/heads/start")
    for agent in agents
        git(agent.folder, "fetch", "-q", "origin")
        git(agent.folder, "reset", "-q", "--hard", start)
        agent.store == 1 ? send!(world, 1, "branch", agent.name, "main") : send!(world, 2, "load", agent.folder, agent.name, start)
        push!(agent.steps, Step(get_number(world, agent.store, agent.name), texts, Line[]))
        world.hashes[agent.store][hash] = last(agent.steps).number
        git(agent.folder, "push", "-q", "origin", "HEAD:refs/heads/$(agent.name)")
        world.commits[3-agent.store, agent.name] = start
    end
    foreach(agent -> world.copies[3-agent.store, agent.name] = [Step(world.hashes[3-agent.store][hash], texts, Line[])], agents)
    commit_agent!(agent) = (keep_hash!(world, agent); commit!(world, agent))
    for _ in 1:STEP_COUNT
        agent = rand(world.random, agents)
        if rand(world.random) < 0.75
            edit!(world, agent)
            rand(world.random) < 1 / EDITS_EACH_COMMIT && commit_agent!(agent)
        else
            take_functions!(world, agent, rand(world.random, filter(!=(agent), agents)))
            rand(world.random) < 1 / EDITS_EACH_COMMIT && commit_agent!(agent)
        end
    end
    foreach(commit_agent!, agents)
    foreach(agent -> load!(world, 3 - agent.store, agent), agents)
    return world
end

show_part(count, total) = string(lpad(count, 6), " of ", lpad(total, 6), total == 0 ? "" : " ($(round(Int, 100 * count / total)) %)")

const WORLD = with_stores(2) do folder, _, servers
    git(folder, "config", "receive.denyCurrentBranch", "ignore")
    mktempdir(copies -> run_probe(folder, servers, copies))
end
println("$STEP_COUNT steps, one commit for $EDITS_EACH_COMMIT edits, seed $SEED: ", join(("$value $name" for (name, value) in sort!(collect(WORLD.counts))), ", "))
for is_same_store in (true, false)
    get_store(name) = only(agent.store for agent in WORLD.agents if agent.name == name)
    found = [(store, line, is_found) for ((store, name, line), is_found) in WORLD.loaded if (get_store(name) == get_store(line.from)) == is_same_store]
    println(is_same_store ? "  lines about a branch of the same store" : "  lines about a commit from the other store")
    println("    found at the load                ", show_part(count(last, found), length(found)))
    println("    found when all commits are there ", show_part(count(((store, line, _),) -> haskey(WORLD.hashes[store], line.hash), found), length(found)))
    println("    the same with the rule `saved`   ", show_part(count(((store, line, _),) -> haskey(WORLD.hashes[store], line.saved_hash), found), length(found)))
end
