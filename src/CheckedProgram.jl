# What the compiler knows about a whole program, and how it learns this again after an edit.

"""
A program with the check of each definition and the key of each valid function. It never changes.
`order` holds each function after the functions that gave a result type for its check.
"""
struct CheckedProgram
    program::Program
    checks::Dict{String,Check}
    keys::Dict{String,String}
    order::Vector{String}
end

const EMPTY_PROGRAM = CheckedProgram(Program(Dict()), Dict(), Dict(), [])

"""
Check a program and compute its keys. `previous` is a program that is checked already, such as the
one before an edit. It changes the time, and never the result.
"""
function make_checked_program(program::Program, previous::CheckedProgram = EMPTY_PROGRAM)
    changed_names = find_changed_names(previous.program, program)
    checked = CheckedProgram(program, Dict(), Dict(), [])
    foreach(dict -> sizehint!(dict, length(program.definitions)), (checked.checks, checked.keys))
    # The old order puts a function after those that gave it a result type, so `can_keep` finds their
    # new answers. Two functions that begin to call each other can not both keep an old answer: the
    # one with a new text is first, and its check asks for the other.
    for slot in Iterators.flatten((previous.order, keys(program.definitions)))
        (haskey(checked.checks, slot) || !haskey(program.definitions, slot)) && continue
        if can_keep(checked, previous, changed_names, slot)
            checked.checks[slot] = previous.checks[slot]
            checked.keys[slot] = previous.keys[slot]
            push!(checked.order, slot)
        else
            check_slot!(checked.checks, program, slot, checked.order)
        end
    end
    for slot in checked.order
        (haskey(checked.keys, slot) || !is_valid(checked.checks[slot])) && continue
        checked.keys[slot] = compute_key(make_compile_input(program, checked.checks, slot))
    end
    return checked
end

# A check reads four things: the text of its function, the definitions that the text names, the
# result type of each function that it calls, and the structs of all these types. The key holds
# no other thing. So a valid check and its key hold again when all four are the same.
function can_keep(checked::CheckedProgram, previous::CheckedProgram, changed_names::Set{String}, slot::String)
    check = get(previous.checks, slot, nothing)
    check isa FunctionCheck && is_valid(check) || return false
    definitions = checked.program.definitions
    definition = definitions[slot]::FunctionDefinition
    definition === previous.program.definitions[slot] || return false
    definition.name in changed_names && return false
    isdisjoint(definition.used_names, changed_names) || return false
    for called_slot in values(check.called_slots)
        type = (definitions[called_slot]::FunctionDefinition).result_type
        if type === nothing
            type = checked.checks[called_slot].result_type
            type == previous.checks[called_slot].result_type || return false
        end
        type in changed_names && return false
    end
    return true
end

"""
The names that can mean another thing in the program `new` than in `old`: each function with another
set of signatures, each struct with another text, and each struct that holds such a struct.
"""
function find_changed_names(old::Program, new::Program)
    names = Set{String}()
    for (some, others) in ((old.definitions, new.definitions), (new.definitions, old.definitions)), (slot, definition) in some
        has_same_signature(definition, get(others, slot, nothing)) || push!(names, definition.name)
    end
    isempty(names) && return names
    structs = [definition for program in (old, new) for definition in values(program.definitions) if definition isa StructDefinition]
    holds_changed_name(definition) = !(definition.name in names) && any(field -> field.type in names, definition.fields)
    while (index = findfirst(holds_changed_name, structs)) !== nothing
        push!(names, structs[index].name)
    end
    return names
end

has_same_signature(definition::Definition, other::Union{Definition,Nothing}) =
    definition === other || definition isa FunctionDefinition && other isa FunctionDefinition && definition.result_type == other.result_type

"""
The functions that can not run, each with the definition whose error stops it. A function can not run
when a run of it can reach a function that is not valid. When it can reach more than one, the first one in the
order of the slots counts, so the answer does not depend on the edits before.
"""
function find_obstacles(checks::Dict{String,Check})
    obstacles = Dict{String,String}()
    callers = Dict{String,Vector{String}}()
    all(is_valid, values(checks)) && return obstacles
    for (slot, check) in checks
        check isa FunctionCheck || continue
        is_valid(check) || (obstacles[slot] = find_error_slot(checks, slot))
        foreach(called_slot -> push!(get!(() -> String[], callers, called_slot), slot), values(check.called_slots))
    end
    for invalid_slot in sort!(collect(keys(obstacles)))
        waiting = [invalid_slot]
        while !isempty(waiting)
            for caller in get(callers, pop!(waiting), String[])
                haskey(obstacles, caller) && continue
                obstacles[caller] = obstacles[invalid_slot]
                push!(waiting, caller)
            end
        end
    end
    return obstacles
end

function find_error_slot(checks::Dict{String,Check}, slot::String)
    while isempty(checks[slot].errors)
        slot = checks[slot].blocked_by::String
    end
    return slot
end

"For each of some slots, the functions that call the function in it."
function find_callers(checks::Dict{String,Check}, slots::Vector{String})
    callers = Dict(slot => Set{String}() for slot in slots)
    isempty(callers) && return callers
    for (caller, check) in checks
        check isa FunctionCheck && foreach(slot -> haskey(callers, slot) && push!(callers[slot], caller), values(check.called_slots))
    end
    return callers
end

"Whether what the function in a slot does depends only on its arguments. The language has no function that does not."
depends_only_on_arguments(::CheckedProgram, ::String) = true

"Whether a library of C has another version than at the check of the program. The language has no calls of C."
has_new_library(::CheckedProgram) = false
