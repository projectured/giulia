# A program, and what the compiler knows about each definition of it. An error belongs to the definition that holds it. A definition
# that needs another one with an error is blocked by it: it has no error of its own, and it can not run.

"""
A set of definitions, each in its slot.
"""
struct Program
    definitions::Dict{String,Definition}
end

"""
Make a program from definitions, or from a text.
"""
make_program(definitions::Vector{Definition}) =
    Program(Dict{String,Definition}(get_slot(definition) => definition for definition in definitions))
make_program(text::String) = make_program(read_definitions(text))

abstract type Check end

"What the compiler knows about a struct or a constant."
struct StructCheck <: Check
    errors::Vector{CodeError}
    blocked_by::Union{String,Nothing}
end

"""
What the compiler knows about a function. `result_type` is `nothing` when the function has an error or is blocked.
"""
struct FunctionCheck <: Check
    result_type::Union{String,Nothing}
    called_slots::Vector{String}
    errors::Vector{CodeError}
    blocked_by::Union{String,Nothing}
end

"""
Whether a definition has no error and needs no definition with an error for its types.
"""
is_valid(check::Check) = isempty(check.errors) && check.blocked_by === nothing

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
        foreach(called_slot -> push!(get!(() -> String[], callers, called_slot), slot), check.called_slots)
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
        check isa FunctionCheck && foreach(slot -> haskey(callers, slot) && push!(callers[slot], caller), check.called_slots)
    end
    return callers
end

"""
Each function that a run from some slots can reach through its calls, with these slots.
"""
function find_reached_slots(checks::Dict{String,Check}, slots)
    reached = Set{String}(slots)
    waiting = collect(String, reached)
    while !isempty(waiting)
        for slot in (checks[pop!(waiting)]::FunctionCheck).called_slots
            slot in reached && continue
            push!(reached, slot)
            push!(waiting, slot)
        end
    end
    return reached
end

"""
What the code of a signature is made from. This code calls a function of the signature: `function(table, address, result, arguments)`. It
reads the arguments from memory, where they lie as the fields of a struct, and it writes the result into memory. A process that is not
written in the language calls each function in this way. `structs` holds each struct that a type of the signature reaches.
"""
struct SignatureInput
    argument_types::Vector{String}
    result_type::String
    structs::Vector{StructDefinition}
end

function make_signature_input(program::Program, argument_types::Vector{String}, result_type::String)
    structs = Dict{String,StructDefinition}()
    foreach(type -> collect_structs!(structs, program, type), [argument_types; result_type])
    return SignatureInput(argument_types, result_type, sort!(collect(values(structs)); by = definition -> definition.name))
end

function collect_structs!(structs::Dict{String,StructDefinition}, program::Program, type::String)
    definition = get(program.definitions, type, nothing)
    definition isa StructDefinition && !haskey(structs, type) || return
    structs[type] = definition
    foreach(field -> collect_structs!(structs, program, field.type), definition.fields)
end

find_struct(structs::Vector{StructDefinition}, name::String) = structs[findfirst(definition -> definition.name == name, structs)]
