# Computes for each value that a method makes where the compiler can show its end: the probe of step 1 of the plan
# plan/pending/a-part-of-a-program-runs-without-a-search.md, part 2.
#
# The summary of today has one object for all values that a method makes, and no texts. Here each place that makes a value has an object of its own,
# a text and the block of an array too. A call gives two kinds of new values: those that only its result reaches, `R`, and those that some of its
# arguments hold after it, `H` with the bits of these arguments. It writes one line for each fact into `<name>.objects`:
#
#   L <method>                                            the call leaves no new value behind
#   B <method>                                            each new value that the call leaves behind is reached only from its result
#   T <method>                                            the summary of today shows this too
#   N <method> <type> <end>                               a place that makes a value of the type; an array and its block have one type
#   C <method> <called method> <kind> <end>               a call in it, for each kind of new value that the called method gives
#
# `<end>` is `-` when nothing holds the value at the end of the method, `R` or `H<bits>`. The methods and the types have the numbers of `<name>.slots`.
#
#   julia --project=<checkout> probe/early-release-objects.jl <folder> <name of a program> ...
using Giulia
const C = Giulia.CompilerInJulia
include("early-release-programs.jl")

const RESULT = -1                       # the kind of a new value that only the result reaches; each other kind is the bits of arguments
mutable struct Facts
    argument_count::Int
    value_count::Int
    steps::Vector{Tuple{Symbol,Int,Int,Int}}                # the kind, the target, the source, and the object of a new value or the call
    types::Vector{Int}                                      # the type of each place that makes a value
    calls::Vector{Tuple{Int,Vector{Int},Int}}               # the called slot, the values of the arguments, the value of the result
end

"Whether a value of a type is, or has in it, the address of a value of the run. A text counts."
function can_point(program, type::Int)
    type == C.NAME_STRING && return true
    (type == 0 || type == C.NAME_NOTHING || C.is_plain_or_address(program.names, type)) && return false
    (type == C.NAME_ANY || C.is_vector_type(program.names, type) || C.is_open_type(program, type)) && return true
    layout = C.ask_layout(program, type)
    return layout.is_mutable || any(field -> can_point(program, field), layout.field_types)
end

add_value!(facts) = facts.value_count += 1
add_step!(facts, kind, target, source, extra = 0) = push!(facts.steps, (kind, target, source, extra))
function add_new!(facts, type)
    push!(facts.types, type)
    value = add_value!(facts)
    add_step!(facts, :new, value, 0, length(facts.types))
    return value
end

function add_statement!(facts, checker, node)
    kind = node.kind
    if kind == C.NODE_ASSIGNMENT
        target = node.children[1]
        value = add_value_steps!(facts, checker, node.children[2])
        if target.kind == C.NODE_NAME
            value != 0 && node.target != 0 && add_step!(facts, :copy, node.target, value)
            return
        end
        object = add_value_steps!(facts, checker, target.children[1])
        target.kind == C.NODE_INDEX && add_value_steps!(facts, checker, target.children[2])
        object != 0 && value != 0 && add_step!(facts, :store, object, value)
    elseif kind == C.NODE_IF || kind == C.NODE_WHILE
        add_value_steps!(facts, checker, node.children[1])
        foreach(block -> add_block!(facts, checker, block), node.children[2:end])
    elseif kind == C.NODE_FOR
        values = node.children[1]
        if values.kind == C.NODE_CALL && values.name == C.NAME_COLON
            foreach(child -> add_value_steps!(facts, checker, child), values.children)
        else
            array = add_value_steps!(facts, checker, values)
            array != 0 && can_point(checker.program, checker.variable_types[node.target]) && add_step!(facts, :load, node.target, array)
        end
        add_block!(facts, checker, node.children[2])
    elseif kind == C.NODE_RETURN
        if !isempty(node.children)
            value = add_value_steps!(facts, checker, node.children[1])
            value != 0 && add_step!(facts, :return, 0, value)
        end
    elseif kind == C.NODE_TRY
        error("the probe does not follow a `try`")
    elseif kind != C.NODE_BREAK && kind != C.NODE_CONTINUE && !C.is_condition(node) && kind != C.NODE_DECLARES
        add_value_steps!(facts, checker, node)
    end
end
add_block!(facts, checker, block) = foreach(statement -> add_statement!(facts, checker, statement), block.children)

function add_held!(facts, checker, node, owner)
    value = add_value_steps!(facts, checker, node)
    value != 0 && add_step!(facts, :store, owner, value)
end

function add_value_steps!(facts, checker, node)::Int
    program, kind = checker.program, node.kind
    if kind == C.NODE_NAME
        return node.target != 0 && can_point(program, node.type) ? node.target : 0
    elseif kind == C.NODE_FIELD || kind == C.NODE_INDEX
        object = add_value_steps!(facts, checker, node.children[1])
        kind == C.NODE_INDEX && add_value_steps!(facts, checker, node.children[2])
        (object == 0 || !can_point(program, node.type)) && return 0
        value = add_value!(facts)
        add_step!(facts, :load, value, object)
        return value
    elseif kind == C.NODE_ARRAY || kind == C.NODE_EMPTY_ARRAY
        value = add_new!(facts, node.type)
        kind == C.NODE_ARRAY && foreach(child -> add_held!(facts, checker, child, value), node.children)
        return value
    elseif kind == C.NODE_C_CALL
        foreach(child -> add_value_steps!(facts, checker, child), node.children[4:end])
        return 0
    elseif kind == C.NODE_CALL
        return add_call!(facts, checker, node)
    end
    return 0
end

function add_call!(facts, checker, node)::Int
    program, name = checker.program, node.name
    if name == C.NAME_PUSH || name == C.NAME_POP
        array = add_value_steps!(facts, checker, node.children[1])
        element = name == C.NAME_PUSH ? add_value_steps!(facts, checker, node.children[2]) : 0
        array == 0 && return 0
        element != 0 && add_step!(facts, :store, array, element)
        if name == C.NAME_PUSH
            # The array can get a new block, which only the array holds.
            add_step!(facts, :store, array, add_new!(facts, node.children[1].type))
            return 0
        end
        can_point(program, node.type) || return 0
        value = add_value!(facts)
        add_step!(facts, :load, value, array)
        return value
    elseif name == C.NAME_COPY
        array = add_value_steps!(facts, checker, node.children[1])
        array == 0 && return 0
        value = add_new!(facts, node.type)
        element = add_value!(facts)
        add_step!(facts, :load, element, array)
        add_step!(facts, :store, value, element)
        return value
    elseif C.FIRST_FUNCTION <= name <= C.LAST_FUNCTION || C.FIRST_SIGN <= name <= C.LAST_SIGN || C.is_number_type(name) || name == C.NAME_CHAR ||
           name == C.NAME_SYMBOL || name == C.NAME_STRING || C.is_address_type(program.names, name)
        # A function of the language that gives a text makes it.
        foreach(child -> add_value_steps!(facts, checker, child), node.children)
        return can_point(program, node.type) ? add_new!(facts, node.type) : 0
    elseif C.has_layout(program, name)
        if !can_point(program, node.type)
            foreach(child -> add_value_steps!(facts, checker, C.get_argument(child)), node.children)
            return 0
        end
        # A struct that can not change is no object of its own, but it holds what its fields hold, so it is one here, without a type.
        value = add_new!(facts, C.ask_layout(program, node.type).is_mutable ? node.type : 0)
        foreach(child -> add_held!(facts, checker, C.get_argument(child), value), node.children)
        return value
    end
    arguments = [add_value_steps!(facts, checker, C.get_argument(child)) for child in node.children]
    node.target == 0 && return 0
    value = can_point(program, node.type) ? add_value!(facts) : 0
    push!(facts.calls, (checker.called_slots[node.target], arguments, value))
    add_step!(facts, :call, value, 0, length(facts.calls))
    return value
end

function make_facts(program, slot)
    tree = C.get_code_tree(program, slot, C.ask_tree(program, slot))
    tree.kind == C.NODE_FUNCTION || return nothing
    checker = C.check_function(program, slot, tree)
    program.needed != 0 && error("the program has no answer for ", program.names.texts[slot])
    facts = Facts(length(tree.children[1].children), length(checker.variables), [], [], [])
    add_block!(facts, checker, tree.children[3])
    return facts
end

# In the solution of a method, an object is a number: the argument `a` is `a`, what it reaches is `n + a`, and the new values follow: first the places
# of the method, and then one for each call and kind.
"What a caller must know: what the result can be, what each argument holds after the call, and what each kind of new value holds."
struct Summary
    result::Set{Tuple{Symbol,Int}}                          # (:argument, a), (:part, a) or (:new, kind)
    held::Dict{Tuple{Symbol,Int},Set{Tuple{Symbol,Int}}}    # for (:argument, a), (:part, a) and (:new, kind)
end
make_empty() = Summary(Set{Tuple{Symbol,Int}}(), Dict{Tuple{Symbol,Int},Set{Tuple{Symbol,Int}}}())

struct Solution
    values::Vector{BitSet}
    contents::Vector{BitSet}
    call_objects::Dict{Tuple{Int,Int},Int}                  # the object of a call and a kind
    result::BitSet
end

function solve(facts, summaries)
    n = facts.argument_count
    first_new = 2n
    contents = [BitSet() for _ in 1:2n+length(facts.types)]
    for a in 1:n
        push!(contents[a], n + a)
        push!(contents[n+a], n + a)
    end
    solution = Solution([index <= n ? BitSet(index) : BitSet() for index in 1:facts.value_count], contents, Dict(), BitSet())
    is_changed = true
    function add!(set, other)
        old = length(set)
        union!(set, other)
        length(set) != old && (is_changed = true)
    end
    get_contents(objects) = foldl(union!, (contents[object] for object in objects); init = BitSet())
    function get_reach(objects)
        reach, work = copy(objects), collect(objects)
        while !isempty(work)
            for object in contents[pop!(work)]
                object in reach || (push!(reach, object); push!(work, object))
            end
        end
        return reach
    end
    while is_changed
        is_changed = false
        for (kind, target, source, extra) in facts.steps
            if kind == :new
                add!(solution.values[target], first_new + extra)
            elseif kind == :copy
                add!(solution.values[target], solution.values[source])
            elseif kind == :load
                add!(solution.values[target], get_contents(solution.values[source]))
            elseif kind == :store
                foreach(object -> add!(contents[object], solution.values[source]), collect(solution.values[target]))
            elseif kind == :return
                add!(solution.result, solution.values[source])
            else
                slot, arguments, value = facts.calls[extra]
                summary = get(summaries, slot, nothing)
                summary === nothing && continue
                function find_objects((word, number))
                    word == :new && return BitSet(get!(solution.call_objects, (extra, number)) do
                        push!(contents, BitSet())
                        is_changed = true
                        length(contents)
                    end)
                    arguments[number] == 0 && return BitSet()
                    objects = solution.values[arguments[number]]
                    return word == :argument ? objects : get_reach(get_contents(objects))
                end
                for (holder, held) in summary.held
                    objects = foldl(union!, (find_objects(name) for name in held); init = BitSet())
                    foreach(object -> add!(contents[object], objects), collect(find_objects(holder)))
                end
                value != 0 && foreach(name -> add!(solution.values[value], find_objects(name)), summary.result)
            end
        end
    end
    return solution, get_reach
end

"The kind of each new object at the end of the method: `nothing` when nothing holds it, `RESULT`, or the bits of the arguments that hold it."
function find_kinds(facts, solution, get_reach)
    n = facts.argument_count
    kinds = Vector{Union{Nothing,Int}}(nothing, length(solution.contents))
    foreach(object -> kinds[object] = RESULT, get_reach(solution.result))
    bits = zeros(Int, length(kinds))
    for a in 1:n, object in get_reach(BitSet((a, n + a)))
        bits[object] |= 1 << (a - 1)
    end
    foreach(object -> bits[object] != 0 && (kinds[object] = bits[object]), eachindex(kinds))
    return kinds
end

function make_summary(facts, solution, kinds)
    n = facts.argument_count
    name(object) = object <= n ? (:argument, object) : object <= 2n ? (:part, object - n) : (:new, kinds[object]::Int)
    summary = make_empty()
    foreach(object -> push!(summary.result, name(object)), solution.result)
    for object in eachindex(kinds)
        object > 2n && kinds[object] === nothing && continue
        held = Set(name(other) for other in solution.contents[object])
        object <= 2n && setdiff!(held, ((:part, object <= n ? object : object - n),))
        isempty(held) || union!(get!(() -> Set{Tuple{Symbol,Int}}(), summary.held, name(object)), held)
    end
    return summary
end

is_same(summary, other) = summary.result == other.result && summary.held == other.held

function solve_all(all_facts)
    summaries = Dict(slot => make_empty() for slot in keys(all_facts))
    callers = Dict(slot => Set{Int}() for slot in keys(all_facts))
    for (slot, facts) in all_facts, (called, _, _) in facts.calls
        haskey(callers, called) && push!(callers[called], slot)
    end
    solutions = Dict{Int,Any}()
    work = Set(keys(all_facts))
    while !isempty(work)
        slot = pop!(work)
        facts = all_facts[slot]
        solution, get_reach = solve(facts, summaries)
        kinds = find_kinds(facts, solution, get_reach)
        solutions[slot] = (solution, kinds)
        summary = make_summary(facts, solution, kinds)
        is_same(summary, summaries[slot]) && continue
        summaries[slot] = summary
        union!(work, callers[slot])
    end
    return solutions
end

"Whether the summary of today shows that a call leaves no new value behind: its result, and each field that it changes, holds no address, and it changes no array."
function is_shown_today(program, slot)
    C.find_answer!(program, C.get_question!(program, C.ASK_SUMMARY, slot))
    summary = C.read_summary(C.ask(program, C.ASK_SUMMARY, slot))
    summary.is_known && summary.array_changed == 0 || return false
    tree = C.get_code_tree(program, slot, C.ask_tree(program, slot))
    can_point(program, C.check_function(program, slot, tree).result_type) && return false
    return all(summary.fields) do text
        type, field = rsplit(text, '.'; limit = 2)
        layout = C.ask_layout(program, C.get_number!(program.names, String(type)))
        place = findfirst(==(C.get_number!(program.names, String(field))), layout.field_names)
        !can_point(program, layout.field_types[place])
    end
end

function main(folder, names)
    for name in names
        text, _, _ = PROGRAMS[name]()
        program = C.make_program()
        reading = C.read_definitions(text, program.names)
        for (index, definition) in enumerate(reading.definitions)
            C.set_definition!(program, definition.slot, C.get_read_definition_text(reading, index))
        end
        C.update_program!(program)
        numbers = Dict(slot => number for (number, slot) in (split(line, '\t') for line in eachline(joinpath(folder, "$name.slots"))))
        all_facts = Dict{Int,Facts}()
        work = [slot for slot in keys(numbers) if endswith(slot, ')') && !startswith(slot, "type ")]
        unknown = Set{String}()
        for slot_name in work
            slot = C.get_number!(program.names, String(slot_name))
            facts = try make_facts(program, slot) catch exception; exception isa InterruptException ? rethrow() : (push!(unknown, slot_name); nothing) end
            facts === nothing || (all_facts[slot] = facts)
        end
        called = Set(slot for facts in values(all_facts) for (slot, _, _) in facts.calls)
        missing_slots = [program.names.texts[slot] for slot in called if !haskey(all_facts, slot)]
        println("$name: ", length(all_facts), " methods, ", length(unknown), " without facts, ", length(missing_slots), " called methods without facts: ", first(missing_slots, 5), first(unknown, 5))
        time = @elapsed solutions = solve_all(all_facts)
        println("$name: solved in ", round(time; digits = 1), " s")
        get_number(slot) = numbers[program.names.texts[slot]]
        describe(kind) = kind === nothing ? "-" : kind == RESULT ? "R" : string('H', string(kind; base = 16))
        open(joinpath(folder, "$name.objects"), "w") do file
            for (slot, (solution, kinds)) in solutions
                facts = all_facts[slot]
                first_new = 2facts.argument_count
                all(isnothing, kinds[first_new+1:end]) && println(file, "L ", get_number(slot))
                all(kind -> kind === nothing || kind == RESULT, kinds[first_new+1:end]) && println(file, "B ", get_number(slot))
                is_shown_today(program, slot) && println(file, "T ", get_number(slot))
                for (place, type) in enumerate(facts.types)
                    type == 0 && continue
                    type_name = C.TYPE_SLOT_START * program.names.texts[type]
                    println(file, "N ", get_number(slot), ' ', get(numbers, type_name, 0), ' ', describe(kinds[first_new+place]))
                end
                for ((call, kind), object) in solution.call_objects
                    println(file, "C ", get_number(slot), ' ', get(numbers, program.names.texts[facts.calls[call][1]], 0), ' ', describe(kind), ' ', describe(kinds[object]))
                end
            end
        end
    end
end

main(ARGS[1], ARGS[2:end])
