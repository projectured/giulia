# The programs that run. A program runs in the process of the command `giulia run`, which
# `runtime/ProgramRun.c` describes. The server sends it the code at the start, and then one message for
# each new program of its branch. The process answers each message with one byte.

"""
A program that runs, as the server knows it. `uses` holds the code that its process can call: that of its program
table, and during an update also that of the table before. `state_key` is the key of the code that calls `advance`.
This key holds the numbers and the types of the fields of each struct in the state, so an equal key means an equal state. The
names of the fields in the text of a state are those at the start of the run.
"""
mutable struct ProgramRun
    const branch::String
    const state_type::String
    const state_key::String
    const start::Vector{UInt8}                 # the answer to the command, with the first message
    const uses::Vector{CodeUse}
    const taken::Channel{Nothing}              # an item for each message that the process took, until its end
    const news::Base.Event                     # the branch has a new program, or the process ended
    number::Int
end

"A program can not start, or it can not take an edit."
struct RefusedException <: Exception
    message::String
end

"""
Start a run of a checked program, which is the program of `branch` with the number `number`. `pause` is the time
between two calls of `advance`, in milliseconds. `time_limit` is in seconds of processor time, for each call.
"""
function start_run!(store::Store, branch::String, number::Int, checked::CheckedProgram, pause::Int, time_limit::Float64)
    first_slot = find_entry_slot(checked, "make_state", String[])
    state_type = find_result_type(checked, first_slot)
    check_state_type(checked, state_type)
    advance_slot = find_advance_slot(checked, state_type)
    advance_signature, first_signature = make_signature_input(checked.program, [state_type], state_type), make_signature_input(checked.program, String[], state_type)
    code = use_code!(store, checked, find_reached_slots(checked.checks, [first_slot, advance_slot]), [advance_signature, first_signature])
    (; structs) = advance_signature
    places, text = Int[], IOBuffer()
    write_state_text!(text, places, checked.program, structs, state_type, 0)
    start = IOBuffer()
    write(start, 'r')                          # the answer to the command
    @lock store.lock write(start, get_slot_number!(store, first_slot), code.callers[2], get_slot_number!(store, advance_slot), code.callers[1])
    name = basename(store.code_path)
    write(start, pause, round(Int, time_limit * 1_000_000), 0, compute_layout(structs, state_type).size, length(places), text.size, ncodeunits(name), places,
          take!(text), name)
    names = show_slot_names(store, checked, code.offsets)
    write_message(start, store, code.offsets, names, (; program = number, changed = list_changed(checked, code.offsets)))
    return ProgramRun(branch, state_type, compute_key(advance_signature), take!(start), [code], Channel{Nothing}(1), Base.Event(true), number)
end

"""
Make the message that gives a program that runs a new program of its branch. The program refuses it when its state
does not fit. The code that the message needs is then the last one in `run.uses`.
"""
function make_update!(store::Store, run::ProgramRun, checked::CheckedProgram)
    try
        advance_slot = find_advance_slot(checked, run.state_type)
        signature = make_signature_input(checked.program, [run.state_type], run.state_type)
        compute_key(signature) == run.state_key ||
            refuse_run(checked, "$(run.state_type), or a struct in it, changed; the program runs with the old one")
        code = use_code!(store, checked, find_reached_slots(checked.checks, [advance_slot]), [signature])
        old_offsets = last(run.uses).offsets
        changed = filter(((slot, offset),) -> get(old_offsets, slot, nothing) != offset, code.offsets)
        # A rename changes the name of a type and keeps its code, so each message gives the names of all the types and blocks that the run reaches.
        names = show_slot_names(store, checked, code.offsets)
        message = make_message(store, changed, names, (; program = run.number, changed = list_changed(checked, changed)))
        push!(run.uses, code)
        return message
    catch exception
        exception isa RefusedException || rethrow()
        return make_refusal(store, run, exception.message)
    end
end

make_refusal(store::Store, run::ProgramRun, reason::String) =
    make_message(store, Dict{String,Int}(), Pair{Int,String}[], (; program = run.number, refused = reason))

"""
The names of the types, of the fields and of the blocks `methods f(T)` that a run reaches, as the program shows them, because the process of a run
prints for the person itself. The name of a block holds the names of the call and of its methods, for the text of a selection that stops.
"""
function show_slot_names(store::Store, checked::CheckedProgram, offsets::Dict{String,Int})
    slot_numbers = @lock store.lock Dict{String,Int}(slot => get_slot_number!(store, slot) for slot in keys(offsets))
    names = find_run_names(checked, slot_numbers)
    blocks = filter(slot -> startswith(slot, Compiler.METHODS_SLOT_START), collect(keys(offsets)))
    isempty(blocks) || @lock COMPILER_LOCK begin
        (; program) = use_questions!(checked)
        append!(names, [slot_numbers[slot] => Compiler.make_methods_names(program, Compiler.get_number!(program.names, slot)) for slot in blocks])
    end
    shown = isempty(names) ? String[] : show_names(checked, last.(names))
    return Pair{Int,String}[number => text for (number, text) in zip(first.(names), shown)]
end

list_changed(checked::CheckedProgram, offsets::Dict{String,Int}) = sort!(show_names(checked, collect(keys(offsets))))

refuse_run(checked::CheckedProgram, reason::String) = throw(RefusedException(show_names(checked, reason)))

"The slot of the function with a name that a run calls."
function find_entry_slot(checked::CheckedProgram, name::String, types::Vector{String})
    things = find_things(checked, make_slot(name, types))
    isempty(things) && refuse_run(checked, "the program has no $(make_slot(name, types))")
    length(things) == 1 || refuse_run(checked, "the program has more than one $(make_slot(name, types))")
    return get_thing_slot(checked.program, only(things))
end

function find_result_type(checked::CheckedProgram, slot::String)
    error_slot = get(find_obstacles(checked), slot, nothing)
    error_slot === nothing && return (checked.checks[slot]::FunctionCheck).result_type::String
    refuse_run(checked, error_slot == slot ? "$slot has an error" : "$slot can not run, because $error_slot has an error")
end

# The memory of a call is free after the call, so a state holds only numbers, `Bool` values and addresses of C.
function check_state_type(checked::CheckedProgram, type::String)
    find_state_type(type) === nothing || return
    definition = get(checked.program.definitions, type, nothing)
    definition isa StructDefinition && !definition.is_mutable ||
        refuse_run(checked, "a state holds only numbers, Bool values, addresses of C and structs of them that can not change, so it can not hold $type")
    foreach(field -> check_state_type(checked, field.type), definition.fields)
end

function find_advance_slot(checked::CheckedProgram, state_type::String)
    slot = find_entry_slot(checked, "advance", [state_type])
    type = find_result_type(checked, slot)
    type == state_type || refuse_run(checked, "$slot gives $type and not $state_type")
    return slot
end

function make_message(store::Store, entries::Dict{String,Int}, names::Vector{Pair{Int,String}}, line::NamedTuple)
    message = IOBuffer()
    write_message(message, store, entries, names, line)
    return take!(message)
end

function write_message(io::IO, store::Store, entries::Dict{String,Int}, names::Vector{Pair{Int,String}}, line::NamedTuple)
    slot_numbers = @lock store.lock [get_slot_number!(store, slot) for slot in keys(entries)]
    text = sprint(write_json, line)
    # The code file stays the same, so a message names no new one, and no code that calls `advance` in it.
    write(io, maximum(slot_numbers; init = 0), length(entries), ncodeunits(text), 0, 0)
    foreach((number, offset) -> write(io, number, offset), slot_numbers, values(entries))
    write_slot_names(io, names)
    write(io, text)
end

"""
Serve a program that runs until its process ends. `update` makes the message for the newest program of its branch, or
`nothing` when the process has this program.
"""
function serve_run!(update::Function, store::Store, run::ProgramRun, connection::IO)
    errormonitor(Threads.@spawn :interactive listen_to_run(run, connection))
    try
        message = run.start
        while isopen(run.taken)
            if message !== nothing
                write(connection, message)
                take!(run.taken)
                # The process has the new table, so it can not call the code of the table before.
                length(run.uses) > 1 && release_code!(store, popfirst!(run.uses))
            end
            message = update()
            message === nothing && wait(run.news)
        end
    catch exception
        exception isa Union{Base.IOError,InvalidStateException} || rethrow()           # the process ended
    finally
        foreach(use -> release_code!(store, use), run.uses)
    end
end

# The process sends one byte for each message that it took.
function listen_to_run(run::ProgramRun, connection::IO)
    try
        while !eof(connection)
            read(connection, UInt8)
            put!(run.taken, nothing)
        end
    catch exception
        exception isa Union{Base.IOError,InvalidStateException} || rethrow()
    finally
        close(run.taken)
        notify(run.news)
    end
end

# The types in a state, and their sizes in memory. `Ptr` stands for the addresses of C.
const STATE_TYPES = ("Int", "Bool", "UInt8", "Int32", "UInt32", "UInt64", "Int8", "Int16", "UInt16", "Float64", "Float32", "Char", "Symbol", "Ptr")
const STATE_SIZES = (8, 1, 1, 4, 4, 8, 1, 2, 2, 8, 4, 4, 8, 8)
const STATE_ADDRESS = length(STATE_TYPES)

"The place of a type in `STATE_TYPES`, or `nothing` for a struct."
find_state_type(type::String) = startswith(type, "Ptr{") ? STATE_ADDRESS : findfirst(==(type), STATE_TYPES)

"""
The size and the alignment of a type in memory, and the offset of each field, in bytes. LLVM puts a struct into
memory in the same way.
"""
function compute_layout(structs::Vector{StructDefinition}, type::String)
    index = find_state_type(type)
    index === nothing || return (; size = STATE_SIZES[index], alignment = STATE_SIZES[index], offsets = Int[])
    size, alignment, offsets = 0, 1, Int[]
    for field in find_struct(structs, type).fields
        layout = compute_layout(structs, field.type)
        push!(offsets, cld(size, layout.alignment) * layout.alignment)
        size = offsets[end] + layout.size
        alignment = max(alignment, layout.alignment)
    end
    return (; size = cld(size, alignment) * alignment, alignment, offsets)
end

# The text is JSON, with a byte from 1 to 14 in the place of each value: the place of its type in `STATE_TYPES`.
# JSON has no such bytes. `places` gets the place of each of these values in memory.
function write_state_text!(io::IO, places::Vector{Int}, program::Program, structs::Vector{StructDefinition}, type::String, place::Int)
    index = find_state_type(type)
    if index !== nothing
        push!(places, place)
        # An address has the text of `show`, and the run process writes the number.
        index == STATE_ADDRESS && print(io, '"', replace(type, r"\bInt\b" => "Int64", r"~\w+" => number -> get(program.names, number, number)), '(')
        write(io, UInt8(index))
        index == STATE_ADDRESS && print(io, ")\"")
        return
    end
    print(io, '{')
    for (index, (field, offset)) in enumerate(zip(find_struct(structs, type).fields, compute_layout(structs, type).offsets))
        index == 1 || print(io, ", ")
        write_json(io, program.names[field.name])
        print(io, ": ")
        write_state_text!(io, places, program, structs, field.type, place + offset)
    end
    print(io, '}')
end
