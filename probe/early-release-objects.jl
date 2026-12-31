# Computes for each value that a method makes where the compiler can show its end: the probe of step 1 of the plan
# plan/pending/a-part-of-a-program-runs-without-a-search.md, part 2.
#
# It reads the steps of each method from the compiler of today, and solves them in four ways:
#
#   today    the solution and the summaries of the compiler. For a call, they have one object for the new result, one for the parts of a result such as a tuple,
#            and one for all other new values that the call leaves behind.
#   groups   a solver of the probe, with two objects for the other new values: those that an argument, C or a task holds, and those that only the result
#            holds
#   sets     the same, with an object for each set of arguments that hold a new value
#   one      the same with one object for the other new values, to compare the solver with that of the compiler
#
# A value leaves its method in one of these forms:
#
#   M        it is the new result, and nothing else holds it
#   P        it is a part of a result that is a part of its place
#   O        another value that the call leaves behind
#   R        a new value that only the result holds, also through others
#   K<set>   a new value that arguments hold; the set only for `sets`
#   X        C or a task can hold it
#   A<n>     it is a block of an array that is the object `n` of the arguments, or that lies in it
#   ?        nothing is known
#
# The program writes one line for each fact into `<name>.<way>.objects`:
#
#   U <method>                                            nothing is known about the objects of the method
#   N <method> <type> <end>                               a place that makes a value of the type; an array and its block have one type
#   C <method> <called method> <form> <end>               a call in it, for each form of a new value that the called method gives
#
# `<end>` is `-` when nothing holds the value at the end of the method, or its form. The methods and the types have the numbers of `<name>.slots`.
#
#   julia --project=<checkout> probe/early-release-objects.jl <folder> <name of a program> ...
include(joinpath(@__DIR__, "..", "test", "Depot.jl"))
using Giulia
const C = Giulia.CompilerInJulia
include("early-release-programs.jl")

struct Method
    facts::C.LocalFacts
    solution::C.FactSolution
    summaries::Vector{C.Summary}
    nodes::Dict{Int,C.Node}
    box_types::Vector{Int}                                  # the types of the boxes of the shared variables
end

answer!(program, kind, slot) = C.find_answer!(program, C.get_question!(program, kind, slot))

function add_nodes!(nodes, node)
    get!(nodes, node.number, node)
    foreach(child -> add_nodes!(nodes, child), node.children)
end

"The solution of a method with the summaries of the methods that it calls, or nothing when the compiler knows nothing about it."
function solve_method(program, slot)
    answer!(program, C.ASK_SUMMARY, slot)
    tree = C.get_code_tree(program, slot, C.ask_tree(program, slot))
    tree.kind == C.NODE_FUNCTION || return nothing
    checker = C.check_function(program, slot, tree)
    isempty(checker.error_nodes) && isempty(checker.obstacles) || return nothing
    facts = C.make_local_facts(length(tree.children[1].children), length(checker.variables))
    C.set_argument_objects!(facts, program, checker.argument_types)
    C.add_all_steps!(facts, checker)
    foreach(called -> answer!(program, C.ASK_SUMMARY, called), unique(facts.slots[step] for step in eachindex(facts.kinds) if C.has_method_step(facts.kinds[step])))
    summaries = C.read_called_summaries!(facts, program)
    program.needed == 0 || error("the program has no answer for ", program.names.texts[slot])
    solution = C.make_fact_solution(facts)
    C.solve_local_facts!(solution, facts, summaries)
    nodes = Dict{Int,C.Node}()
    add_nodes!(nodes, checker.tree)
    box_types = [C.make_shared_type(program.names, checker.variable_types[index]) for index in eachindex(checker.box_scopes)
                 if checker.box_scopes[index] >= 0 && checker.variable_types[index] != 0]
    return Method(facts, solution, summaries, nodes, box_types)
end

"The forms in which the objects `bits` of a method leave it, in the solution of the compiler. `is_block` is for a block of an array that is one of the objects."
function find_ends(method::Method, bits::Int, is_block::Bool)
    solution = method.solution
    solution.is_known && solution.is_kept_known || return Set(["?"])
    ends = Set{String}()
    if is_block
        foreach(object -> C.has_object(bits & solution.arguments, object) && push!(ends, "A$object"), 1:C.OBJECT_COUNT)
    end
    made = bits & ~solution.arguments
    is_made(objects) = (C.compute_reach(solution, objects) & made) != 0
    parts = C.compute_placed_objects(solution, solution.result) & ~solution.result
    (solution.result & made) != 0 && push!(ends, "M")
    (parts & made) != 0 && push!(ends, "P")
    whole = (solution.result | parts) & ~solution.placed & ~solution.arguments
    if is_made(C.compute_contents(solution, whole)) || any(keeper -> is_made(solution.kept_objects[keeper]), 1:C.KEEPER_C-1)
        push!(ends, "O")
    end
    is_made(solution.kept_objects[C.KEEPER_C] | solution.kept_objects[C.KEEPER_TASK]) && push!(ends, "X")
    isempty(ends) && push!(ends, "-")
    return ends
end

is_push(method, step) = (node = get(method.nodes, method.facts.nodes[step], nothing); node !== nothing && node.kind == C.NODE_CALL && node.name == C.NAME_PUSH)

"The types of the values that a step `STEP_NEW` makes in the memory of the program."
function find_made_types(method, step)
    facts = method.facts
    facts.sources[step] == 0 || return Int[]
    facts.targets[step] == facts.box_value && return method.box_types
    node = get(method.nodes, facts.nodes[step], nothing)
    return node === nothing || node.type == 0 ? Int[] : [node.type]
end

function write_method(file, names, slot, method)
    facts, solution = method.facts, method.solution
    number = get_number(names, slot)
    solution.is_known || println(file, "U ", number)
    write_place(type, ends) = foreach(name -> println(file, "N ", number, ' ', get_type_number(names, type), ' ', name), ends)
    for step in eachindex(facts.kinds)
        kind = facts.kinds[step]
        if kind == C.STEP_NEW
            foreach(type -> write_place(type, find_ends(method, solution.made[step], false)), find_made_types(method, step))
        elseif kind == C.STEP_STORE && is_push(method, step)
            write_place(method.nodes[facts.nodes[step]].children[1].type, find_ends(method, solution.values[facts.targets[step]], true))
        elseif kind == C.STEP_CALL
            summary = method.summaries[facts.places[step]]
            called = get_number(names, facts.slots[step])
            write_call(form, ends) = foreach(name -> println(file, "C ", number, ' ', called, ' ', form, ' ', name), ends)
            if !summary.is_known || !summary.is_kept_known
                write_call("?", ["?"])
                continue
            end
            solution.made[step] == 0 || write_call("M", find_ends(method, solution.made[step], false))
            solution.parts[step] == 0 || write_call("P", find_ends(method, solution.parts[step], false))
            solution.others[step] == 0 || write_call("O", find_ends(method, solution.others[step], false))
            for object in 1:C.KEPT_NEW_VALUES-1
                C.has_object(summary.array_changed, object) || continue
                write_call("A$object", find_ends(method, C.compute_called_objects(solution, facts, step, C.get_object_bit(object)), true))
            end
        end
    end
end

# ------------------------------------------------------------------------------------------------------------------------- the solver of the probe
#
# An object is a number: those of the arguments and of their parts are as in the compiler, 1 to 62, 63 is C or a task, and each other one is a step that
# makes a value, or a step of a call with a form. There is no limit for their count.

const OUTSIDE = 63
struct ProbeSummary
    result::Set{String}                                     # the forms of the new result, and `A<n>` for an object of an argument
    held::Dict{String,Set{String}}                          # what an object of an argument, `X`, and each form of a new value can hold after the call
    grown::Set{Int}                                         # the objects of the arguments whose arrays the call can give a new block
end
Base.:(==)(summary::ProbeSummary, other::ProbeSummary) = summary.result == other.result && summary.held == other.held && summary.grown == other.grown
make_empty() = ProbeSummary(Set{String}(), Dict{String,Set{String}}(), Set{Int}())

mutable struct ProbeSolution
    values::Vector{BitSet}
    contents::Vector{BitSet}
    kept::Vector{BitSet}                                    # for each object of an argument and for `OUTSIDE`, what the method put into it
    objects::Dict{Tuple{Int,String},Int}                    # the object of a step and a form
    placed::BitSet
    constants::BitSet
    result::BitSet
    grown::Set{Int}
end

list_bits(bits) = BitSet(object for object in 1:62 if C.has_object(bits, object))

"The solution of the steps of a method with the summaries of the called methods."
function solve(method, summaries)
    facts = method.facts
    count = facts.argument_count
    arguments = list_bits(C.compute_argument_bits(count))
    holders, changing = list_bits(facts.holders), list_bits(facts.changing)
    values = [value <= count ? BitSet(C.get_argument_object(value)) : BitSet() for value in 1:facts.value_count]
    solution = ProbeSolution(values, [BitSet() for _ in 1:63], [BitSet() for _ in 1:63], Dict{Tuple{Int,String},Int}(), BitSet(), BitSet(), BitSet(), Set{Int}())
    contents = solution.contents
    for object in 1:min(count, C.ARGUMENT_LIMIT)
        object in holders && (push!(contents[object], object + C.ARGUMENT_LIMIT); push!(contents[object+C.ARGUMENT_LIMIT], object + C.ARGUMENT_LIMIT))
    end
    is_changed = true
    add!(set, other) = (old = length(set); union!(set, other); length(set) != old && (is_changed = true))
    get_object!(step, form) = get!(solution.objects, (step, form)) do
        push!(contents, BitSet())
        is_changed = true
        length(contents)
    end
    function store!(targets, stored)
        isempty(stored) && return
        outside = [object for object in targets if object <= 62 && object in holders]
        foreach(object -> object > 63 && add!(contents[object], stored), collect(targets))
        isempty(outside) && return
        # Two arguments can be one object, so a read of each of them can give what the write put into one of them.
        foreach(object -> add!(contents[object], stored), holders)
        foreach(object -> add!(solution.kept[object], stored), outside)
    end
    is_changing(object) = object > 63 || object in changing
    while is_changed
        is_changed = false
        for step in eachindex(facts.kinds)
            kind, target, source = facts.kinds[step], facts.targets[step], facts.sources[step]
            if kind == C.STEP_NEW || kind == C.STEP_CONSTANT
                object = get_object!(step, "")
                kind == C.STEP_NEW && source == 1 && push!(solution.placed, object)
                kind == C.STEP_CONSTANT && (push!(solution.constants, object); add!(contents[object], BitSet(object)))
                add!(values[target], BitSet(object))
            elseif kind == C.STEP_COPY
                add!(values[target], values[source])
            elseif kind == C.STEP_LOAD
                add!(values[target], find_contents(solution, values[source]))
            elseif kind == C.STEP_STORE
                targets = filter(is_changing, values[target])
                source != 0 && store!(targets, values[source])
                is_push(method, step) && foreach(object -> object <= 62 && !(object in solution.grown) && (push!(solution.grown, object); is_changed = true), targets)
            elseif kind == C.STEP_HOLD
                foreach(object -> add!(contents[object], values[source]), collect(values[target]))
            elseif kind == C.STEP_RETURN
                add!(solution.result, values[source])
            elseif kind == C.STEP_KEEP
                add!(solution.kept[OUTSIDE], values[source])
            elseif kind == C.STEP_CATCH
                object = get_object!(step, "")
                reached = union(arguments, BitSet(64:length(contents)))
                add!(contents[object], reached)
                add!(values[target], reached)
            elseif kind == C.STEP_RUN_READ && target != 0
                return nothing
            elseif kind == C.STEP_CALL
                haskey(summaries, facts.slots[step]) || return nothing
                summary = summaries[facts.slots[step]]
                called = facts.call_values[facts.call_starts[step]:C.get_call_end(facts, step)]
                find(name) = startswith(name, 'A') ? find_called(solution, called, parse(Int, name[2:end])) : BitSet(get_object!(step, name))
                for (holder, held) in summary.held
                    objects = foldl(union!, (find(name) for name in held); init = BitSet())
                    if holder == "X"
                        add!(solution.kept[OUTSIDE], objects)
                    elseif startswith(holder, 'A')
                        store!(filter(is_changing, find(holder)), objects)
                    else
                        add!(contents[get_object!(step, holder)], objects)
                    end
                end
                target == 0 || foreach(name -> add!(values[target], find(name)), summary.result)
                "P" in summary.result && push!(solution.placed, get_object!(step, "P"))
                for name in summary.grown, object in find_called(solution, called, name)
                    object <= 62 && is_changing(object) && !(object in solution.grown) && (push!(solution.grown, object); is_changed = true)
                end
            end
        end
    end
    return solution
end

find_contents(solution, objects) = foldl(union!, (solution.contents[object] for object in objects); init = BitSet())
function find_reach(solution, objects)
    reach, work = BitSet(objects), collect(objects)
    while !isempty(work)
        for object in solution.contents[pop!(work)]
            object in reach || (push!(reach, object); push!(work, object))
        end
    end
    return reach
end

"The objects of a caller that the object `name` of a called method is."
function find_called(solution, called, name)
    objects = BitSet()
    for (place, value) in enumerate(called)
        value == 0 && continue
        object = C.get_argument_object(place)
        object == name && union!(objects, solution.values[value])
        object + C.ARGUMENT_LIMIT == name && union!(objects, find_reach(solution, find_contents(solution, solution.values[value])))
    end
    return objects
end

"The form in which each new object of a method leaves it, or `-`."
function find_forms(solution, way)
    keepers = [Int[] for _ in solution.contents]
    for keeper in 1:OUTSIDE, object in find_reach(solution, solution.kept[keeper])
        push!(keepers[object], keeper)
    end
    result = filter(object -> object > 63, solution.result)
    top = copy(result)                                      # the result and the parts of a result that is a part of its place
    foreach(object -> object in solution.placed && union!(top, find_reach(solution, BitSet(object))), result)
    inner = find_reach(solution, find_contents(solution, setdiff(result, solution.placed)))
    forms = fill("-", length(solution.contents))
    for object in 64:length(forms)
        if OUTSIDE in keepers[object]
            forms[object] = "X"
        elseif !isempty(keepers[object])
            forms[object] = way == "sets" ? "K" * join(keepers[object], '+') : way == "groups" ? "K" : "O"
        elseif object in result && !(object in inner)
            forms[object] = object in solution.placed ? "P" : "M"
        elseif object in top || object in inner
            forms[object] = way == "one" ? "O" : "R"
        end
    end
    return forms
end

function summarize(solution, forms)
    get_form(object) = object <= 62 ? "A$object" : forms[object]
    summary = ProbeSummary(Set(get_form(object) for object in solution.result), Dict{String,Set{String}}(), copy(solution.grown))
    add!(holder, objects) = isempty(objects) || union!(get!(() -> Set{String}(), summary.held, holder), (get_form(object) for object in objects))
    foreach(object -> add!("A$object", solution.kept[object]), 1:62)
    add!("X", solution.kept[OUTSIDE])
    foreach(object -> forms[object] == "-" || add!(forms[object], solution.contents[object]), 64:length(forms))
    return summary
end

"The solution and the forms of each method. The solver starts with empty summaries, and solves a method again after a summary of a called method changed."
function solve_all(methods, way)
    summaries = Dict{Int,ProbeSummary}(slot => make_empty() for slot in keys(methods))
    callers = Dict(slot => Set{Int}() for slot in keys(methods))
    for (slot, method) in methods, step in eachindex(method.facts.kinds)
        method.facts.kinds[step] == C.STEP_CALL && haskey(callers, method.facts.slots[step]) && push!(callers[method.facts.slots[step]], slot)
    end
    found, work, rounds = Dict{Int,Any}(), sort!(collect(keys(methods))), Dict{Int,Int}()
    waiting = Set(work)
    while !isempty(work)
        slot = popfirst!(work)
        delete!(waiting, slot)
        (rounds[slot] = get(rounds, slot, 0) + 1) > 200 && error("the solver finds no end")
        solution = solve(methods[slot], summaries)
        solution === nothing && (found[slot] = nothing; delete!(summaries, slot); continue)
        forms = find_forms(solution, way)
        found[slot] = (solution, forms)
        summary = summarize(solution, forms)
        summary == summaries[slot] && continue
        summaries[slot] = summary
        foreach(caller -> caller in waiting || (push!(waiting, caller); push!(work, caller)), callers[slot])
    end
    return found
end

function write_solution(file, names, slot, method, solution, forms)
    facts, number = method.facts, get_number(names, slot)
    find_block_ends(objects) = Set(object <= 62 ? "A$object" : forms[object] for object in objects if object != OUTSIDE)
    write_place(type, ends) = foreach(name -> println(file, "N ", number, ' ', get_type_number(names, type), ' ', name), ends)
    for step in eachindex(facts.kinds)
        kind = facts.kinds[step]
        if kind == C.STEP_NEW
            foreach(type -> write_place(type, [forms[solution.objects[step, ""]]]), find_made_types(method, step))
        elseif kind == C.STEP_STORE && is_push(method, step)
            write_place(method.nodes[facts.nodes[step]].children[1].type, find_block_ends(solution.values[facts.targets[step]]))
        elseif kind == C.STEP_CALL
            called = facts.call_values[facts.call_starts[step]:C.get_call_end(facts, step)]
            for name in 1:62
                ends = find_block_ends(find_called(solution, called, name))
                foreach(form -> println(file, "C ", number, ' ', get_number(names, facts.slots[step]), " A$name ", form), ends)
            end
        end
    end
    for ((step, form), object) in solution.objects
        form == "" || println(file, "C ", number, ' ', get_number(names, facts.slots[step]), ' ', form, ' ', forms[object])
    end
end

# ---------------------------------------------------------------------------------------------------------------------------------- the program

"The numbers of the slots, from the run. A called slot that the run did not number, such as one that selects its method, gets a number after them."
struct SlotNumbers
    texts::Vector{String}
    numbers::Dict{String,String}
    new_slots::Vector{String}
end
function get_number(names::SlotNumbers, slot::Int)
    return get!(names.numbers, names.texts[slot]) do
        push!(names.new_slots, names.texts[slot])
        string(length(names.numbers) + 1)
    end
end
get_type_number(names, type) = (text = C.TYPE_SLOT_START * names.texts[type]; get!(() -> (push!(names.new_slots, text); string(length(names.numbers) + 1)), names.numbers, text))

function main(folder, names)
    for name in names
        text, _, _ = PROGRAMS[name]()
        program = C.make_program()
        reading = C.read_definitions(text, program.names)
        for (index, definition) in enumerate(reading.definitions)
            C.set_definition!(program, definition.slot, C.get_read_definition_text(reading, index))
        end
        C.update_program!(program)
        numbers = SlotNumbers(program.names.texts, Dict(slot => number for (number, slot) in (split(line, '\t') for line in eachline(joinpath(folder, "$name.slots")))), String[])
        slots = sort!([slot for slot in keys(numbers.numbers) if endswith(slot, ')') && !startswith(slot, "type ")])
        methods, unknown = Dict{Int,Method}(), String[]
        time = @elapsed for slot_name in slots
            slot = C.get_number!(program.names, slot_name)
            method = solve_method(program, slot)
            method === nothing ? push!(unknown, slot_name) : (methods[slot] = method)
        end
        println("$name: ", length(methods), " methods in ", round(time; digits = 1), " s, without facts: ", join(unknown, ", "))
        write_file(write, way) = open(file -> foreach(slot -> write(file, slot), sort!(collect(keys(methods)))), joinpath(folder, "$name.$way.objects"), "w")
        write_file((file, slot) -> write_method(file, numbers, slot, methods[slot]), "today")
        # A called slot that selects its method when the program runs has only the summary of the compiler, so the solver knows nothing about it.
        for way in ("one", "groups", "sets")
            time = @elapsed found = solve_all(methods, way)
            println("   ", way, ": solved in ", round(time; digits = 1), " s, ", count(isnothing, values(found)), " methods are unknown")
            write_file(way) do file, slot
                found[slot] === nothing ? println(file, "U ", get_number(numbers, slot)) : write_solution(file, numbers, slot, methods[slot], found[slot]...)
            end
        end
        open(file -> foreach(slot -> println(file, numbers.numbers[slot], '\t', slot), numbers.new_slots), joinpath(folder, "$name.slots"), "a")
    end
end

if abspath(PROGRAM_FILE) == (@__FILE__)
    main(ARGS[1], ARGS[2:end])
end
