# The programs that run. A program runs in the process of the command `giulia run`, which
# `runtime/ProgramRun.c` describes. The server sends it the code at the start, and then one message for
# each new program of its branch.

"""
A program that runs, as the server knows it. `offsets` is what its program table holds: the place of the code of
each function that `advance` can reach. `state_key` is the key of the code that calls `advance`. This key holds
the name, the fields and the types of each struct in the state, so an equal key means an equal state.
"""
mutable struct ProgramRun
    const branch::String
    const state_type::String
    const state_key::String
    const messages::Channel{Vector{UInt8}}
    number::Int
    offsets::Dict{String,Int}
end

"A program can not start, or it can not take an edit."
struct RefusedException <: Exception
    message::String
end

"""
Start a run of a checked program, which is the program of `branch` with the number `number`. `pause` is the time
between two calls of `advance`, in milliseconds. `time_limit` is in seconds of processor time, for each call.
The first message of the run holds all that its process needs.
"""
function start_run!(store::Store, branch::String, number::Int, checked::CheckedProgram, pause::Int, time_limit::Float64)
    (; program) = checked
    first_slot = "make_state()"
    state_type = find_result_type(checked, find_obstacles(checked.checks), first_slot)
    advance_slot = find_advance_slot(checked, state_type)
    offsets, _ = compile_functions!(store, checked, find_reached_slots(checked.checks, [first_slot, advance_slot]))
    callers = [compile_signature!(store, program, types, state_type) for types in (String[], [state_type])]
    structs = make_signature_input(program, String[], state_type).structs
    places, text = Int[], IOBuffer()
    write_state_text!(text, places, structs, state_type, 0)
    message = IOBuffer()
    write(message, get_slot_number!(store, first_slot), callers[1], get_slot_number!(store, advance_slot), callers[2],
          pause, round(Int, time_limit * 1_000_000), compute_layout(structs, state_type).size, length(places), text.size, places, take!(text))
    write_message(message, store, offsets, (; program = number, changed = sort!(collect(keys(offsets)))))
    messages = Channel{Vector{UInt8}}(Inf)
    put!(messages, take!(message))
    return ProgramRun(branch, state_type, compute_state_key(program, state_type), messages, number, offsets)
end

"""
Send a new program of its branch to a program that runs. The program refuses it when its state does not fit.
"""
function update_run!(store::Store, run::ProgramRun, number::Int, checked::CheckedProgram)
    run.number = number
    try
        advance_slot = find_advance_slot(checked, run.state_type)
        compute_state_key(checked.program, run.state_type) == run.state_key ||
            throw(RefusedException("$(run.state_type), or a struct in it, changed; the program runs with the old one"))
        offsets, _ = compile_functions!(store, checked, find_reached_slots(checked.checks, [advance_slot]))
        changed = filter(((slot, offset),) -> get(run.offsets, slot, nothing) != offset, offsets)
        send_message!(run, store, changed, (; program = number, changed = sort!(collect(keys(changed)))))
        run.offsets = offsets
    catch exception
        exception isa RefusedException || rethrow()
        refuse_update!(run, store, exception.message)
    end
end

refuse_update!(run::ProgramRun, store::Store, reason::String) =
    send_message!(run, store, Dict{String,Int}(), (; program = run.number, refused = reason))

compute_state_key(program::Program, type::String) = compute_key(make_signature_input(program, [type], type))

function find_result_type(checked::CheckedProgram, obstacles::Dict{String,String}, slot::String)
    haskey(checked.program.definitions, slot) || throw(RefusedException("the program has no $slot"))
    error_slot = get(obstacles, slot, nothing)
    error_slot === nothing && return (checked.checks[slot]::FunctionCheck).result_type::String
    throw(RefusedException(error_slot == slot ? "$slot has an error" : "$slot can not run, because $error_slot has an error"))
end

function find_advance_slot(checked::CheckedProgram, state_type::String)
    slot = make_slot("advance", [state_type])
    type = find_result_type(checked, find_obstacles(checked.checks), slot)
    type == state_type || throw(RefusedException("$slot gives $type and not $state_type"))
    return slot
end

function send_message!(run::ProgramRun, store::Store, entries::Dict{String,Int}, line::NamedTuple)
    message = IOBuffer()
    write_message(message, store, entries, line)
    isopen(run.messages) && put!(run.messages, take!(message))   # the process can end at any time
    return nothing
end

function write_message(io::IO, store::Store, entries::Dict{String,Int}, line::NamedTuple)
    slot_numbers = [get_slot_number!(store, slot) for slot in keys(entries)]
    text = sprint(write_json, line)
    write(io, maximum(slot_numbers; init = 0), length(entries), ncodeunits(text))
    foreach((number, offset) -> write(io, number, offset), slot_numbers, values(entries))
    write(io, text)
end

"""
The size and the alignment of a type in memory, and the offset of each field, in bytes. LLVM puts a struct into
memory in the same way.
"""
function compute_layout(structs::Vector{StructDefinition}, type::String)
    type == "Int" && return (; size = 8, alignment = 8, offsets = Int[])
    type == "Bool" && return (; size = 1, alignment = 1, offsets = Int[])
    size, alignment, offsets = 0, 1, Int[]
    for field in find_struct(structs, type).fields
        layout = compute_layout(structs, field.type)
        push!(offsets, cld(size, layout.alignment) * layout.alignment)
        size = offsets[end] + layout.size
        alignment = max(alignment, layout.alignment)
    end
    return (; size = cld(size, alignment) * alignment, alignment, offsets)
end

# The text is JSON, with the byte 1 in the place of each `Int` and the byte 2 for each `Bool`. JSON
# has no such bytes. `places` gets the place of each of these values in memory.
function write_state_text!(io::IO, places::Vector{Int}, structs::Vector{StructDefinition}, type::String, place::Int)
    if type in BUILTIN_TYPES
        push!(places, place)
        write(io, type == "Int" ? 0x01 : 0x02)
        return
    end
    print(io, '{')
    for (index, (field, offset)) in enumerate(zip(find_struct(structs, type).fields, compute_layout(structs, type).offsets))
        index == 1 || print(io, ", ")
        write_json(io, field.name)
        print(io, ": ")
        write_state_text!(io, places, structs, field.type, place + offset)
    end
    print(io, '}')
end
