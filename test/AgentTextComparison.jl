# The random comparison of the edits of some agents in one branch. Each agent keeps the texts that it read, each one with the number of the answer that gave it, and sends an edit with this
# number. After the edit, the number in its answer takes the place of the one that the agent sent. A plain model says what the branch must have. It knows no number of a program: it compares the
# text that the agent read, the text that it sends, and the text of the branch. So an edit that makes the edit of another agent go away without a conflict is a difference.

load_helpers("NewServerUse")

"A definition as an agent read it or wrote it, with the number of the program for `--from`."
struct HeldText
    text::String
    number::Int
end

"""
An agent with its texts. `order` has the names in the order of the group when all texts of the group come from one program, and it is empty otherwise. Only then the agent can send the
whole group.
"""
mutable struct Agent
    held::Dict{String,HeldText}
    order::Vector{String}
end

make_function(name, value) = "function $name(position::Int)\n    return position + $value\nend"

"The functions in the text of a program, in their order."
read_functions(text) = [String(found[1]) => String(found.match) for found in eachmatch(r"function (\w+)\(.*?\nend"s, text)]

"""
The text that the branch must have after an edit. The agent read `old` and sends `new`, and the branch has `current`. A definition that is not there is `nothing`. When the agent and
another one changed the same definition, the result is `:conflict`.
"""
function merge_text(old, new, current)
    new == old && return current
    current in (old, new) && return new
    return :conflict
end

"Make random edits of three agents in one branch, and compare the branch with the model after each step."
function compare_agent_texts(random, step_count)
    counts = Dict(name => 0 for name in (:different, :reads, :edits, :merged, :whole, :conflicts, :collects, :gone))
    mktempdir() do folder
        with_new_server(folder; seed = rand(random, 1:1_000_000)) do send
            branch = Dict(name => make_function(name, 0) for name in string.("work_", 1:6))
            code, answer = send("set", "main"; input = join((branch[name] for name in sort!(collect(keys(branch)))), "\n"))
            code == 0 || error("the first program gives $answer")
            agents = [Agent(Dict(), []) for _ in 1:3]
            foreach(agent -> read_texts!(agent, send, nothing), agents)
            for step in 1:step_count
                description = run_agent_step!(counts, random, agents, branch, send, step)
                shown = Dict(read_functions(last(send("show", "main"))))
                shown == branch && continue
                counts[:different] += 1
                println("step $step: $description")
                for name in sort!(collect(union(keys(shown), keys(branch))))
                    get(shown, name, nothing) == get(branch, name, nothing) || println("$name is\n$(get(shown, name, nothing))\nand must be\n$(get(branch, name, nothing))")
                end
                return
            end
        end
    end
    return counts
end

"Let an agent read the whole program, or only the functions with some names."
function read_texts!(agent, send, names)
    _, text = send("show", "main")
    number = parse(Int, match(r"^# program (\d+)", text)[1])
    functions = read_functions(text)
    if names === nothing
        agent.held = Dict(name => HeldText(content, number) for (name, content) in functions)
        agent.order = first.(functions)
        return
    end
    for name in names
        place = findfirst(==(name) ∘ first, functions)
        place === nothing ? delete!(agent.held, name) : agent.held[name] = HeldText(last(functions[place]), number)
    end
    agent.order = String[]
end

"Do one step, and return what it was."
function run_agent_step!(counts, random, agents, branch, send, step)
    index = rand(random, 1:length(agents))
    agent = agents[index]
    choice = rand(random)
    if choice < 0.03
        counts[:collects] += 1
        code, answer = send("collect")
        code == 0 || error("a collect gives $answer")
        return "collect"
    elseif choice < 0.2 || isempty(agent.held)
        counts[:reads] += 1
        names = rand(random, Bool) || isempty(agent.held) ? nothing : [rand(random, sort!(collect(keys(agent.held))))]
        read_texts!(agent, send, names)
        return "agent $index reads $(names === nothing ? "the program" : only(names))"
    end
    # A request has one number, so all its texts have the same one.
    number = agent.held[rand(random, sort!(collect(keys(agent.held))))].number
    known = sort!([name for (name, held) in agent.held if held.number == number])
    is_whole = !isempty(agent.order) && choice < 0.4
    changes = Dict{String,Union{String,Nothing}}()
    for name in rand(random, known, rand(random, 1:3))
        # Two agents sometimes write the same text.
        changes[name] = make_function(name, rand(random, 1:4))
    end
    if is_whole || choice < 0.5
        changes["new_$step"] = make_function("new_$step", 0)
    end
    is_whole && rand(random, Bool) && (changes[rand(random, known)] = nothing)
    words, input = if is_whole
        counts[:whole] += 1
        names = [agent.order; "new_$step"]
        texts = [haskey(changes, name) ? changes[name] : agent.held[name].text for name in names]
        ["set", "main", "--from", "$number", "main.gl", "--whole"], join(filter(!isnothing, texts), "\n")
    elseif choice > 0.9
        name = rand(random, known)
        changes = Dict(name => nothing)
        ["delete", "main", "--from", "$number", name], ""
    else
        ["set", "main", "--from", "$number"], join((changes[name] for name in sort!(collect(keys(changes)))), "\n")
    end
    counts[:edits] += 1
    counts[:merged] += parse(Int, match(r"^# program (\d+)", last(send("show", "main")))[1]) != number
    code, answer = send(words...; input)
    description = "agent $index sends $(join(words, ' '))\n$input\n$answer"
    if counts[:collects] > 0 && contains(answer, "; read the program again")
        counts[:gone] += 1
        read_texts!(agent, send, nothing)
        return description
    end
    get_old(name) = haskey(agent.held, name) ? agent.held[name].text : nothing
    merged = Dict(name => merge_text(get_old(name), new, get(branch, name, nothing)) for (name, new) in changes)
    if :conflict in values(merged)
        counts[:conflicts] += 1
        code == 1 && contains(answer, "\"conflicts\": ") || push!(branch, "a conflict" => description)
        # The agent reads the texts of the conflict, or the program.
        read_texts!(agent, send, rand(random, Bool) ? nothing : [name for (name, text) in merged if text === :conflict])
        return description
    end
    code == 0 || error("$description\nwhich must be no conflict")
    for (name, text) in merged
        text === nothing ? delete!(branch, name) : branch[name] = text
    end
    new_number = parse(Int, match(r"^\{\"program\": (\d+)", answer)[1])
    # An edit that changes nothing in the branch stores no program, so the texts of the agent stay those of the program that it sent.
    new_number == number || take_number!(agent, number, new_number, changes)
    return description
end

"The number in the answer of an edit takes the place of the one that the agent sent, for each text that had it."
function take_number!(agent, number, new_number, changes)
    for (name, held) in collect(agent.held)
        held.number == number && (agent.held[name] = HeldText(held.text, new_number))
    end
    for (name, text) in changes
        text === nothing ? delete!(agent.held, name) : agent.held[name] = HeldText(text, new_number)
    end
    isempty(agent.order) && return
    # The program of the agent has each new function at the end of the group.
    agent.order = [filter(name -> haskey(agent.held, name), agent.order); [name for name in keys(changes) if !(name in agent.order) && haskey(agent.held, name)]]
end
