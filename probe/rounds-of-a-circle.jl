# The result types of methods that call each other, solved in rounds, and what an edit of one of them costs. It is the probe of step 6 of
# plan/pending/the-language-takes-more-code-of-julia-as-it-is.md. The compiler in the language needs a written result type in each circle of types. The probe runs its checker in Julia with two
# changes: a method of a circle loses its written result type, and each caller gets the result of the last round in its place.
#
#   A round     checks each method of a circle with the results of the round before. Before the first round, no result is known, and a call without a known result ends its path, as
#               a call that never comes back does today. A result only grows, and a method with an error keeps its last result, because an error can go away when another result
#               grows. The rounds end when no result changes, and then the errors count.
#   An edit     changes the body of one method of a circle. The comparison by rounds checks this method with the results of each round. When it gives the old result each time, the old
#               solution stays, and no other method is checked. Otherwise the circle is solved again, and a method is checked only for results that it did not see before. Beside the
#               result, a caller reads whether a method without a value comes back, and a check can read a closure of the edited method. For a closure the probe compares the
#               whole text of the method around it, so it can check a method that the compiler does not need to check.
#   The faults  of a shorter comparison: the edited method is checked only with the last results, and the old solution counts when the method still gives its old result. The
#               probe counts the edits where this is wrong.
#
# The edits are the last changes in the history of the compiler, taken back one after the other, and random changes: a number, an operator, a statement that goes away, and an `if` that goes away.
# For each tenth edit, the probe solves the circle again without any known check, and stops when a result differs. The setting `ROUNDS_PROOF_STEP=1` does this for each edit, and
# `ROUNDS_SEED` gives other random edits.
#
#   julia --startup-file=no probe/rounds-of-a-circle.jl small
#   julia --startup-file=no probe/rounds-of-a-circle.jl compiler [<random edits>]
#   julia --startup-file=no probe/rounds-of-a-circle.jl <texts of a program that uses the library, with commas between> [<random edits> [<folder of the library>]]
using Random: MersenneTwister
using Base.JuliaSyntax: JuliaSyntax, SyntaxNode, @K_str
const ROOT = dirname(@__DIR__)
const ROUND_LIMIT = 60
const PROOF_STEP, SEED = parse(Int, get(ENV, "ROUNDS_PROOF_STEP", "10")), parse(Int, get(ENV, "ROUNDS_SEED", "20261226"))

include(joinpath(ROOT, "src", "ConditionChecks.jl"))

# ------------------------------------------------------------------------------------------------------------------------- the changed compiler

get_function_name(expression) = expression isa Symbol ? expression : get_function_name(expression.args[1])
replace_symbol(expression, pair) = expression === first(pair) ? last(pair) : expression isa Expr ? Expr(expression.head, (replace_symbol(argument, pair) for argument in expression.args)...) : expression

"The own result type of a method gets another name, and the two functions that read a written result type ask `drops_type` whether the method loses it."
function change_compiler(expression)
    if Meta.isexpr(expression, :function) && length(expression.args) == 2 && get_function_name(expression.args[1]) in (:compute_method_result_type, :check_function)
        expression = replace_symbol(replace_symbol(expression, :drops_written_type => :drops_type), :compute_method_result_type => :compute_own_result_type)
    end
    return add_condition_checks(expression)
end

module C
const METHOD_SLOTS = Set{Int}()              # the slots that take their result type from their own body or from their written type

get_member_setting(program, slot) = get_number!(program.names, "member $(get_text(program.names, slot))")
get_round_setting(program, slot) = get_number!(program.names, "round $(get_text(program.names, slot))")

"Whether a method loses its written result type: a method of a circle does."
drops_type(program, slot, tree) = ask(program, ASK_SETTING, get_member_setting(program, slot)) != "" || drops_written_type(program, slot, tree)

"What a caller reads: the result of the last round for a method of a circle."
function compute_method_result_type(program, slot, tree)
    push!(METHOD_SLOTS, slot)
    if ask(program, ASK_SETTING, get_member_setting(program, slot)) != ""
        return chop(ask(program, ASK_SETTING, get_round_setting(program, slot)); head = 1, tail = 0) |> String
    end
    return compute_own_result_type(program, slot, tree)
end
end

const FILES = eval(Meta.parse(match(r"const FILES = (\[[^\]]*\])", read(joinpath(ROOT, "src", "CompilerInJulia.jl"), String))[1]))
foreach(file -> invokelatest(Base.include, change_compiler, C, joinpath(ROOT, "compiler", "$file.gl")), FILES)

# ------------------------------------------------------------------------------------------------------------------------------- the program

function read_texts(program, text; shows_errors = false)
    reading = C.read_definitions(text, program.names)
    if !isempty(reading.error_lines)
        shows_errors && foreach((line, message) -> println("line $line: $message: ", split(text, '\n')[line]), first(reading.error_lines, 9), first(reading.error_messages, 9))
        return nothing
    end
    return [definition.slot => C.get_read_definition_text(reading, index) for (index, definition) in enumerate(reading.definitions)]
end

"Mark each question that a changed input can reach. A marked question compares its record before its answer is used."
function mark!(program)
    waiting = copy(program.changed_inputs)
    empty!(program.changed_inputs)
    while !isempty(waiting)
        for reader in C.load_readers!(program, pop!(waiting))
            if C.get_question_state(program, reader) == C.STATE_VALID
                C.set_question_state!(program, reader, C.STATE_MARKED)
                push!(waiting, reader)
            end
        end
    end
end

find!(program, kind, slot) = (number = C.get_question!(program, kind, slot); C.find_answer!(program, number); number)
get_answer(program, number) = C.get_answer_text!(program, program.questions[number].answer)
get_name(program, slot) = C.get_text(program.names, slot)

"Call a function of the compiler outside of a question, and find each answer that it misses."
function compute(action, program)
    while true
        value = action()
        needed = program.needed
        needed == 0 && return value
        program.needed = 0
        C.find_answer!(program, needed)
    end
end

const WAITS = "waits for "

"The first error of the check of a body, or the thing that it waits for, or an empty text."
function find_error(program, answer)
    answer == "" && return "no answer"
    reader = C.TextReader(answer, 1)
    C.read_field!(reader)
    nodes, messages = Int[], String[]
    C.read_errors!(reader, nodes, messages)
    isempty(messages) || return first(messages)
    obstacle = C.read_field!(reader)
    return obstacle == "" ? "" : WAITS * obstacle
end

# ------------------------------------------------------------------------------------------------------------------------------- the solution

"One check of a method: the results of the circle that it read, the texts of other methods of the circle that it read, the result that it gave, and its error."
struct Check
    reads::Vector{Pair{Int,String}}
    texts::Vector{Pair{Int,String}}
    result::String
    error::String
end

mutable struct Solver
    program::Any
    texts::Dict{Int,String}                  # the text of the definition in each slot
    members::Vector{Int}                     # the methods of all circles
    values::Dict{Int,String}                 # the results that the callers of the members read now
    never_ends::Dict{Int,Bool}               # whether a member without a value never comes back to its caller, which a caller reads beside the result
    checks::Dict{Tuple{Int,String},Vector{Check}}   # the known checks of a method with a text
    without_member::Set{Int}                 # questions that reach no member; no answer about a body is among them, because an edit can change it
    missing::Set{Int}                        # methods of a circle that has no member: without a written result type, a call can select another method
    count::Int                               # how many checks ran
end

const UNKNOWN = "!"

function assign!(solver, values)
    is_changed = false
    for member in solver.members
        if solver.values[member] != values[member]
            C.set_input!(solver.program, C.ASK_SETTING, C.get_round_setting(solver.program, member), ":" * values[member])
            solver.values[member] = values[member]
            is_changed = true
        end
    end
    is_changed && mark!(solver.program)
end

"What the callers of a member read: its result, and whether it never comes back when it has no value."
function get_read_value(solver, values, member)
    never_ends = get!(() -> compute(() -> C.never_comes_back(solver.program, member), solver.program), solver.never_ends, member)
    return never_ends ? values[member] * " or never" : values[member]
end

"The results of members that the check of a member rests on, and the texts of other members. A closure has no text of its own: its check reads the text of the method around it."
function list_member_reads(solver, member, number, members)
    program = solver.program
    reads, texts, found = Pair{Int,String}[], Pair{Int,String}[], Dict{Int,Bool}()
    add_text!(slot) = slot in members && slot != member && haskey(solver.texts, slot) && push!(texts, slot => solver.texts[slot])
    function reaches_member(number)
        number in solver.without_member && return false
        haskey(found, number) && return found[number]
        found[number] = false                # the questions of a circle without a member come back here
        question = program.questions[number]
        if question.kind == C.ASK_RESULT_TYPE && question.name in members
            push!(reads, question.name => get_read_value(solver, solver.values, question.name))
            return found[number] = true
        elseif question.is_in_circle && question.kind == C.ASK_RESULT_TYPE && question.name in C.METHOD_SLOTS
            push!(solver.missing, question.name)
        end
        is_body = question.kind in (C.ASK_BODY, C.ASK_CLOSURE, C.ASK_PROPERTY_BODY)
        reaches = is_body || question.kind == C.ASK_TREE && question.name in members
        is_body && haskey(solver.texts, question.name) && add_text!(question.name)
        for index in 1:2:length(question.reads)
            read = program.questions[question.reads[index]]
            is_body && read.kind == C.ASK_TREE && !haskey(solver.texts, question.name) && add_text!(read.name)
            reaches |= reaches_member(question.reads[index])
        end
        reaches || push!(solver.without_member, number)
        return found[number] = reaches
    end
    reaches_member(number)
    return sort!(reads), sort!(unique!(texts))
end

"Whether a check read these results, and the texts of now."
is_known(solver, check, values) = all(read -> get_read_value(solver, values, first(read)) == last(read), check.reads) && all(read -> solver.texts[first(read)] == last(read), check.texts)

function check!(solver, member, values, members)::Check
    known = get!(() -> Check[], solver.checks, (member, get(solver.texts, member, "")))
    for check in known
        is_known(solver, check, values) && return check
    end
    assign!(solver, values)
    solver.count += 1
    program = solver.program
    number = find!(program, C.ASK_BODY, member)
    error_text = find_error(program, get_answer(program, number))
    result = compute(() -> C.compute_own_result_type(program, member, C.ask_tree(program, member)), program)
    reads, texts = list_member_reads(solver, member, number, members)
    check = Check(reads, texts, result, error_text)
    push!(known, check)
    return check
end

"The result of a method after a round. A result only grows: with an error, with no result or with a narrower type, the method keeps the result of the round before."
function get_next_result(solver, before, check)
    (check.error != "" || check.result in ("", UNKNOWN)) && return before
    before in (UNKNOWN, check.result) && return check.result
    names = solver.program.names
    is_narrower = compute(() -> C.is_subtype(solver.program, C.get_number!(names, check.result), C.get_number!(names, before)), solver.program)
    return is_narrower ? before : check.result
end

"Show the methods whose results change in each round, and stop."
function stop_without_end(solver, rounds, members)
    changing = [member for member in solver.members if length(unique(round[member] for round in rounds[end-9:end])) > 1]
    println("the rounds do not end: $(length(changing)) methods change their results")
    first_change(member) = findfirst(index -> !(rounds[index][member] in (UNKNOWN, rounds[end][member])), eachindex(rounds))
    for member in first(sort!(changing; by = member -> something(first_change(member), 999)), 14)
        checks = [check!(solver, member, round, members) for round in rounds[end-3:end]]
        println("  $(get_name(solver.program, member)): ", join((round[member] for round in Iterators.flatten((first(rounds, 7), rounds[end-3:end]))), " | "))
        for check in unique(checks)
            println("      gives $(check.result)$(check.error == "" ? "" : " with the error $(check.error)") for ", join(("$(get_name(solver.program, first(read))) = $(last(read))" for read in check.reads if first(read) in changing), ", "))
        end
    end
    error("the rounds do not end")
end

"The results of each round, the first one without a known result, and the check of each method in each round; or nothing when a circle has no member."
function solve!(solver)
    members = Set(solver.members)
    rounds, used = [Dict(member => UNKNOWN for member in solver.members)], Set{Tuple{Int,Check}}()
    while true
        length(rounds) > ROUND_LIMIT && stop_without_end(solver, rounds, members)
        checks = [member => check!(solver, member, last(rounds), members) for member in solver.members]
        isempty(solver.missing) || return nothing
        foreach(((member, check),) -> push!(used, (member, check)), checks)
        next = Dict(member => get_next_result(solver, last(rounds)[member], check) for (member, check) in checks)
        next == last(rounds) && return (; rounds, used)
        push!(rounds, next)
    end
end

# --------------------------------------------------------------------------------------------------------------------------------- the circles

"The sets of nodes that reach each other (Tarjan), without a set of one node that does not reach itself."
function find_circles(nodes, list_next)
    order, low, waiting, sets = Dict{Int,Int}(), Dict{Int,Int}(), Int[], Vector{Int}[]
    is_waiting = Set{Int}()
    for root in nodes
        haskey(order, root) && continue
        walk = [(root, list_next(root), Ref(1))]
        order[root] = low[root] = length(order) + 1
        push!(waiting, root); push!(is_waiting, root)
        while !isempty(walk)
            node, targets, place = last(walk)
            if place[] <= length(targets)
                target = targets[place[]]
                place[] += 1
                if !haskey(order, target)
                    order[target] = low[target] = length(order) + 1
                    push!(waiting, target); push!(is_waiting, target)
                    push!(walk, (target, list_next(target), Ref(1)))
                elseif target in is_waiting
                    low[node] = min(low[node], order[target])
                end
            else
                pop!(walk)
                isempty(walk) || (low[first(last(walk))] = min(low[first(last(walk))], low[node]))
                if low[node] == order[node]
                    set = Int[]
                    while true
                        member = pop!(waiting)
                        delete!(is_waiting, member)
                        push!(set, member)
                        member == node && break
                    end
                    (length(set) > 1 || node in targets) && push!(sets, set)
                end
            end
        end
    end
    return sets
end

"The methods whose result types need each other when no method of the program has a written result type."
function find_members(program, slots)
    foreach(slot -> find!(program, C.ASK_BODY, slot), slots)
    bodies = Dict{Int,Vector{Int}}()         # the next questions of the result type of a method
    function list_next(number)
        question = program.questions[number]
        targets = [question.reads[index] for index in 1:2:length(question.reads) if C.get_layer(program.questions[question.reads[index]].kind) == 1 && !C.is_input(program.questions[question.reads[index]].kind)]
        if question.kind == C.ASK_RESULT_TYPE && question.name in C.METHOD_SLOTS
            append!(targets, get!(bodies, number) do
                tree = compute(() -> C.ask_tree(program, question.name), program)
                loses_type = tree.children[2].kind != C.NODE_NONE && C.has_result(tree.children[3]) && !C.is_maintained_condition(tree) && C.get_needed_result(tree) == 0
                return loses_type ? [find!(program, C.ASK_BODY, question.name)] : Int[]
            end)
        end
        return targets
    end
    circles = find_circles([C.get_question!(program, C.ASK_BODY, slot) for slot in slots], list_next)
    return sort!(unique(program.questions[number].name for circle in circles for number in circle if program.questions[number].kind == C.ASK_RESULT_TYPE && program.questions[number].name in C.METHOD_SLOTS))
end

function set_member!(solver, member, is_member)
    C.set_input!(solver.program, C.ASK_SETTING, C.get_member_setting(solver.program, member), is_member ? "1" : "")
    C.set_input!(solver.program, C.ASK_SETTING, C.get_round_setting(solver.program, member), is_member ? ":" * UNKNOWN : "")
end

function forget_checks!(solver)
    mark!(solver.program)
    foreach(empty!, (solver.checks, solver.never_ends, solver.without_member, solver.missing))
end

"Solve the circles of a program. A method whose results have two types that no type joins gets its written result type back."
function make_solver(all_texts)
    program = C.make_program()
    texts = Dict{Int,String}()
    for text in all_texts, (slot, definition) in read_texts(program, text; shows_errors = true)
        C.set_definition!(program, slot, definition)          # a definition of a later text takes the place of an earlier one
        texts[slot] = definition
    end
    C.update_method_groups!(program)
    slots = sort!(filter(slot -> C.find_function_name(program, slot) != 0, collect(keys(texts))))
    members = find_members(program, slots)
    errors = Dict(member => find_error(program, get_answer(program, find!(program, C.ASK_BODY, member))) for member in members)
    written = Dict(member => get_answer(program, find!(program, C.ASK_RESULT_TYPE, member)) for member in members if compute(() -> C.ask_tree(program, member), program).children[2].kind != C.NODE_NONE)
    println("$(length(slots)) functions, $(count(slot -> find_error(program, get_answer(program, find!(program, C.ASK_BODY, slot))) != "", slots)) of them with an error or an obstacle")
    println("$(length(members)) methods in circles of result types, $(length(written)) of them with a written result type, $(count(!=(""), values(errors))) with an error before")
    solver = Solver(program, texts, members, Dict(member => UNKNOWN for member in members), Dict{Int,Bool}(), Dict{Tuple{Int,String},Vector{Check}}(), Set{Int}(), Set{Int}(), 0)
    foreach(member -> set_member!(solver, member, true), members)
    mark!(program)
    given_back, added = Pair{Int,String}[], 0
    while true
        solution = solve!(solver)
        if solution === nothing
            for member in solver.missing
                tree = compute(() -> C.ask_tree(program, member), program)
                tree.children[2].kind == C.NODE_NONE || (written[member] = get_name(program, tree.children[2].name))
                errors[member] = ""
                solver.values[member] = UNKNOWN
                set_member!(solver, member, true)
            end
            added += length(solver.missing)
            solver.members = sort!(union(solver.members, solver.missing))
            forget_checks!(solver)
            continue
        end
        wrong = [member => check for (member, check) in solution.used if check.error != "" && errors[member] == "" && is_known(solver, check, last(solution.rounds))]
        candidates = [member => check for (member, check) in wrong if haskey(written, member)]
        causes = filter(((_, check),) -> !startswith(check.error, WAITS), candidates)
        isempty(causes) && (causes = candidates)
        if isempty(causes)
            println("$added more methods are in a circle only without the written types")
            isempty(wrong) || println("$(length(wrong)) methods without a written result type have an error at the end")
            return solver, solution, written, given_back
        end
        failed = first.(causes)
        append!(given_back, [member => check.error for (member, check) in causes])
        solver.members = filter(!in(failed), solver.members)
        foreach(member -> set_member!(solver, member, false), failed)
        forget_checks!(solver)
    end
end

"The circles of the members, from the results that their checks read."
function find_member_circles(solution, members)
    reads = Dict(member => Int[] for member in members)
    foreach(((member, check),) -> append!(reads[member], first.(check.reads)), solution.used)
    return sort!(find_circles(members, member -> unique!(reads[member])); by = length, rev = true)
end

# ----------------------------------------------------------------------------------------------------------------------------------- the edits

"The text of a method after a random change of a kind, or nothing."
function change_text(random, text, kind)
    tree = JuliaSyntax.parsestmt(SyntaxNode, text; ignore_errors = true)
    body = JuliaSyntax.children(tree)[end]
    places = Any[]
    function visit(node, around)
        node_kind = JuliaSyntax.kind(node)
        if kind == :number && node_kind == K"Integer"
            push!(places, node)
        elseif kind == :operator && node_kind == K"Identifier" && JuliaSyntax.sourcetext(node) in ("<", ">", "<=", ">=", "==", "!=", "+", "-")
            push!(places, node)
        elseif kind == :statement && around !== nothing && JuliaSyntax.kind(around) == K"block"
            push!(places, node)
        elseif kind == :branch && node_kind == K"if"
            push!(places, node)
        end
        foreach(child -> visit(child, node), something(JuliaSyntax.children(node), ()))
    end
    visit(body, nothing)
    isempty(places) && return nothing
    node = rand(random, places)
    old = JuliaSyntax.sourcetext(node)
    new = if kind == :number
        string(parse(Int, old) + 1)
    elseif kind == :operator
        old in ("+", "-") ? (old == "+" ? "-" : "+") : rand(random, filter(!=(old), ["<", ">", "<=", ">=", "==", "!="]))
    elseif kind == :statement
        ""
    else
        JuliaSyntax.sourcetext(JuliaSyntax.children(node)[2])
    end
    range = JuliaSyntax.byte_range(node)
    return string(String(codeunits(text)[1:first(range)-1]), new, String(codeunits(text)[last(range)+1:end]))
end

"The earlier texts of each function of the compiler, by its first line: `versions[line][1]` is the text of now, and each next one is the text before a commit."
function read_history(source)
    split_functions(text) = Dict(String(first(split(block.match, '\n'))) => String(block.match) for block in eachmatch(r"^function .*?^end$"ms, text))
    versions = Dict(line => [text] for (line, text) in split_functions(source))
    blobs = Dict{String,Dict{String,String}}()
    read_blob(hash) = get!(() -> split_functions(read(`git -C $ROOT cat-file blob $hash`, String)), blobs, hash)
    for line in eachline(`git -C $ROOT log --no-merges --format= --raw --no-abbrev --diff-filter=M -- compiler`)
        parts = split(line)
        length(parts) == 6 || continue
        old, new = read_blob(String(parts[3])), read_blob(String(parts[4]))
        for (name, text) in new
            if haskey(old, name) && old[name] != text && haskey(versions, name) && last(versions[name]) == text
                push!(versions[name], old[name])
            end
        end
    end
    return versions
end

"Show the first round in which the solution without known checks differs, with the check that was known and the one that ran, and stop."
function stop_at_difference(solver, edited, known, changed, proof)
    index = findfirst(index -> get(changed.rounds, index, nothing) != get(proof.rounds, index, nothing), 1:max(length(changed.rounds), length(proof.rounds)))
    get_slot_name(slot) = get_name(solver.program, slot)
    println("an edit of $(get_slot_name(edited)): round $index of $(length(changed.rounds)) and $(length(proof.rounds)) differs\n$(solver.texts[edited])")
    before = proof.rounds[index-1]
    for member in solver.members
        changed.rounds[index][member] == proof.rounds[index][member] && continue
        println("  $(get_slot_name(member)): $(changed.rounds[index][member]) with known checks, $(proof.rounds[index][member]) without")
        for (name, checks) in ("known" => known, "without" => solver.checks), check in get(checks, (member, solver.texts[member]), Check[])
            is_known(solver, check, before) || continue
            println("      $name: $(check.result) $(check.error), reads ", join(("$(get_slot_name(first(read))) = $(last(read))" for read in check.reads), ", "))
        end
    end
    error("the solution without known checks differs")
end

function set_text!(solver, member, text)
    C.set_definition!(solver.program, member, text)
    solver.texts[member] = text
    empty!(solver.never_ends)
    mark!(solver.program)
end

const PROOFS = Ref(0)                        # the edits whose solution without known checks was the same

"The numbers of one edit of a method of a circle."
function measure_edit!(solver, solution, member, text, circle, is_proof)
    program, old_text = solver.program, solver.texts[member]
    definitions = try read_texts(program, text) catch; nothing end
    definitions !== nothing && length(definitions) == 1 && first(only(definitions)) == member || return nothing
    text = last(only(definitions))
    set!(new) = set_text!(solver, member, new)
    old_value = get_read_value(solver, last(solution.rounds), member)
    old_tree = compute(() -> C.ask(program, C.ASK_TREE, member), program)
    set!(text)
    if compute(() -> C.ask(program, C.ASK_TREE, member), program) == old_tree
        set!(old_text)
        return nothing                       # only a comment changed
    end
    members, before = Set(solver.members), solver.count
    results = [check!(solver, member, round, members) for round in solution.rounds]
    own_checks = solver.count - before
    expected = [solution.rounds[min(index + 1, end)][member] for index in eachindex(solution.rounds)]
    given = [get_next_result(solver, round[member], check) for (round, check) in zip(solution.rounds, results)]
    is_equal = get_read_value(solver, last(solution.rounds), member) == old_value
    stays, fits = is_equal && given == expected, is_equal && last(given) == last(expected)
    changed = isempty(solver.missing) ? solve!(solver) : nothing
    if changed === nothing
        set!(old_text)
        forget_checks!(solver)
        solve!(solver)
        return :new_circle
    end
    checks = solver.count - before
    has_error = any(((changed_member, check),) -> changed_member == member && check.error != "" && is_known(solver, check, last(changed.rounds)), changed.used)
    is_same = last(changed.rounds) == last(solution.rounds)
    stays && (changed.rounds == solution.rounds || error("$(get_name(program, member)): the rounds differ after a comparison without a difference"))
    if is_proof
        known, solver.checks = solver.checks, Dict{Tuple{Int,String},Vector{Check}}()
        foreach(empty!, (solver.never_ends, solver.without_member))
        proof = solve!(solver)
        proof.rounds == changed.rounds || stop_at_difference(solver, member, known, changed, proof)
        solver.checks = known
        PROOFS[] += 1
    end
    row = (; member, text, stays, fits, is_same, has_error, own_checks, checks, whole = count(((other, _),) -> other in circle, changed.used), size = length(circle),
           differences = [other => (last(solution.rounds)[other], last(changed.rounds)[other]) for other in solver.members if last(solution.rounds)[other] != last(changed.rounds)[other]])
    set!(old_text)
    return row
end

"Whether an edit counts, and the count of the edits that make a circle with a method outside of all circles of the first solution."
const NEW_CIRCLES = Ref(0)
is_row(row) = row === :new_circle ? (NEW_CIRCLES[] += 1; false) : row !== nothing

get_middle(numbers) = isempty(numbers) ? 0 : sort(numbers)[(length(numbers) + 1) ÷ 2]
get_mean(numbers) = isempty(numbers) ? 0.0 : round(sum(numbers) / length(numbers); digits = 1)

function report_edits(solver, title, rows)
    good = filter(row -> !row.has_error, rows)
    println("\n$title: $(length(rows)) edits, $(length(rows) - length(good)) of them give an error in the edited method and do not count below")
    isempty(good) && return
    for (name, part) in ("the old result in each round" => filter(row -> row.stays, good), "another result in a round, the same solution" => filter(row -> !row.stays && row.is_same, good),
                         "another solution" => filter(row -> !row.is_same, good))
        println("  $name: $(length(part)) edits; checks of a method, mean $(get_mean([row.checks for row in part])), middle $(get_middle([row.checks for row in part])), most $(maximum((row.checks for row in part); init = 0)); " *
                "for the whole circle, mean $(get_mean([row.whole for row in part])), middle $(get_middle([row.whole for row in part]))")
    end
    println("  all: checks by rounds $(sum(row.checks for row in good)), checks of the whole circle each time $(sum(row.whole for row in good))")
    wrong = filter(row -> row.fits && !row.is_same, good)
    println("  the old solution fits the last results and is wrong: $(length(wrong)) edits")
    for row in first(wrong, 5)
        println("    $(get_name(solver.program, row.member)): ", join(("$(get_name(solver.program, slot)) $old => $new" for (slot, (old, new)) in first(row.differences, 4)), ", "))
    end
end

function report_solution(solver, solution, written, given_back)
    circles = find_member_circles(solution, solver.members)
    println("$(length(given_back)) methods get their written result type back; $(length(solver.members)) methods lose it or have none")
    reasons = Dict{String,Vector{Int}}()
    foreach(((member, reason),) -> push!(get!(() -> Int[], reasons, replace(reason, r"^the result of .*? is " => "the result is ", r", .* gives " => ", … gives ")), member), given_back)
    for (reason, methods) in first(sort!(collect(reasons); by = pair -> -length(last(pair))), 8)
        println("    $(length(methods)) methods, such as $(get_name(solver.program, first(methods))): $reason")
    end
    println("$(length(solution.rounds)) rounds with the one that changes nothing, $(length(solution.used)) different checks for $(length(solver.members)) methods")
    println("circles by size: ", join(("$size: $(count(circle -> length(circle) == size, circles))" for size in sort!(unique(length.(circles)); rev = true)), ", "))
    for (index, circle) in enumerate(first(circles, 3))
        println("circle $index: $(length(circle)) methods, $(count(((member, _),) -> member in circle, solution.used)) checks")
    end
    steps = [length(unique(round[member] for round in solution.rounds)) - 1 for member in solver.members]
    println("changes of a result: ", join(("$step: $(count(==(step), steps)) methods" for step in sort!(unique(steps))), ", "))
    results = last(solution.rounds)
    same = count(member -> haskey(written, member) && results[member] == written[member], solver.members)
    others = [member for member in solver.members if haskey(written, member) && results[member] != written[member]]
    println("the solution is the written type for $same methods, and another one for $(length(others)): $(count(member -> written[member] == "Any", others)) of these have a written `Any`")
    foreach(member -> println("    $(get_name(solver.program, member)): written $(written[member]), solved $(results[member])"), first(others, 12))
    return circles
end

function measure_program(all_texts, random_count, versions)
    seconds = @elapsed (solver, solution, written, given_back) = make_solver(all_texts)
    println("the first solution took $(round(Int, seconds)) s and $(solver.count) checks")
    circles = report_solution(solver, solution, written, given_back)
    circle_of = Dict(member => Set(circle) for circle in circles for member in circle)
    edited = sort!([member for member in keys(circle_of) if haskey(solver.texts, member) && !occursin('#', get_name(solver.program, member))])
    println("$(length(edited)) methods of circles have a definition of their own that an edit can change")
    real = []
    for (_, texts) in sort!(collect(versions); by = first)
        definition = read_texts(solver.program, first(texts))
        definition === nothing || length(definition) != 1 || !haskey(circle_of, first(only(definition))) && continue
        member = first(only(definition))
        member in edited || continue
        now = solver.texts[member]
        base = solution
        for version in Iterators.drop(texts, 1)
            row = measure_edit!(solver, base, member, version, circle_of[member], length(real) % PROOF_STEP == 0)
            is_row(row) || continue
            push!(real, row)
            row.has_error && break
            set_text!(solver, member, row.text)
            base = solve!(solver)
        end
        set_text!(solver, member, now)
    end
    isempty(versions) || report_edits(solver, "the last changes in the history, taken back", real)
    random, rows = MersenneTwister(SEED), Dict(kind => [] for kind in (:number, :operator, :statement, :branch))
    for kind in (:number, :operator, :statement, :branch)
        for _ in 1:10*random_count
            length(rows[kind]) >= random_count ÷ 4 && break
            member = rand(random, edited)
            text = change_text(random, solver.texts[member], kind)
            text === nothing && continue
            row = measure_edit!(solver, solution, member, text, circle_of[member], length(rows[kind]) % PROOF_STEP == 0)
            is_row(row) && push!(rows[kind], row)
        end
        report_edits(solver, "random change of a $kind", rows[kind])
    end
    println("\n$(PROOFS[]) edits gave the same rounds without known checks")
    println("$(NEW_CIRCLES[]) edits made a circle with a method that was in none; the probe leaves them out")
end

# ------------------------------------------------------------------------------------------------------------------------------- the programs

const SMALL = """
function count_down(n::Int)
    if n == 0
        return 0
    end
    return step_down(n)
end
function step_down(n::Int)
    return count_down(n - 1)
end
function find_even(n::Int)
    if n < 0
        return nothing
    end
    if n == 0
        return 0
    end
    return find_odd(n - 1)
end
function find_odd(n::Int)
    if n == 1
        return 1
    end
    return find_even(n - 1)
end
"""

function report_small()
    solver, solution, written, given_back = make_solver([SMALL])
    circles = report_solution(solver, solution, written, given_back)
    slot(name) = C.get_number!(solver.program.names, "$name(Int)")
    for (index, round) in enumerate(solution.rounds)
        println("after round $(index - 1): ", join(("$name $(round[slot(name)])" for name in ("count_down", "step_down", "find_even", "find_odd")), ", "))
    end
    for (name, old, new) in (("count_down", "return 0", "return 7"), ("count_down", "n == 0", "n < 1"), ("count_down", "    if n == 0\n        return 0\n    end\n", ""), ("find_even", "    if n < 0\n        return nothing\n    end\n", ""))
        member = slot(name)
        row = measure_edit!(solver, solution, member, replace(solver.texts[member], old => new), Set(only(circle for circle in circles if member in circle)), true)
        println("$name, $(repr(old)) => $(repr(new)): ", (; row.stays, row.fits, row.is_same, row.own_checks, row.checks, row.whole), " ",
                join(("$(get_name(solver.program, other)) $before => $after" for (other, (before, after)) in row.differences), ", "))
    end
end

read_library(root) = join((replace(read(joinpath(folder, file), String), r"[₀-₉]+" => "") for (folder, _, files) in walkdir(root) for file in sort(files) if endswith(file, ".gl")), "\n")

random_count = length(ARGS) > 1 ? parse(Int, ARGS[2]) : 200
if ARGS[1] == "small"
    report_small()
elseif ARGS[1] == "compiler"
    source = join((read(joinpath(ROOT, "compiler", "$file.gl"), String) for file in FILES), "\n")
    measure_program([source], random_count, random_count == 0 ? Dict{String,Vector{String}}() : read_history(source))
else
    measure_program([read_library(length(ARGS) > 2 ? ARGS[3] : joinpath(ROOT, "library")); map(name -> read(name, String), split(ARGS[1], ','))], random_count, Dict{String,Vector{String}}())
end
