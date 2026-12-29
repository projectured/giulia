# An instance in the run process alone, without the server: its start, its requests and their answers. The tests make the bytes of each request as
# `server/Instance.gl` does.

load_helpers("LanguageRun", "StoreUse")

using Sockets

"An instance of a compiled program in the run process, its connection, and the names and the types of its variables as the tests know them."
mutable struct TestInstance
    compiled::CompiledProgram
    process::Union{Base.Process,Nothing}     # `nothing` for a copy of an instance, which the tests did not start
    process_number::Int                      # of the process that the tests started, or of the copy
    path::String                             # of the socket
    connection::Union{Base.PipeEndpoint,Nothing}        # `nothing` when no process listened
    names::Vector{String}
    types::Vector{String}
    slots::Set{String}                       # the slots that have code in the table of the instance
    control::Cint                            # the end of the control socket of a copy in the tests, or -1
end

"The slots that the code of each slot uses, for each slot that a request added to the code file of a compiled program."
const ADDED_SLOT_USES = Dict{Tuple{String,String},Vector{String}}()

"The folder of the sockets of the instances. Its path is short, because the path of a socket has at most 107 bytes."
const INSTANCE_FOLDER = mktempdir("/tmp")
const INSTANCE_COUNT = Ref(0)

"""
What a request gave: the outcome, or `:refused` when the request does not fit the instance; the process that answered; the microseconds of
the code; the changed variables; and the text.
"""
struct InstanceAnswer
    outcome::Union{Giulia.TestOutcome,Symbol}
    process::Int
    microseconds::Int
    changed::Vector{String}
    text::String
end

"""
Start an instance. A run process with test points stops at the points that `points` names, in its second request, as `2,13`. `control` is
the file that the instance gets as its control socket, or `nothing`. The tests make the socket that listens, as the server does.
"""
function start_instance(compiled::CompiledProgram; has_backup = true, memory_limit = 2^30, runtime = get_runtime_path(), points = "",
                        control = nothing, name = "a", branch = "main")
    path = joinpath(INSTANCE_FOLDER, "instance-$(INSTANCE_COUNT[] += 1)")
    input, output, listener = Pipe(), Pipe(), listen_at(path)
    command = addenv(`$runtime run-instance $(compiled.code_path)`, "GIULIA_TEST_POINTS" => points)
    process = run(command, input, output, stderr, RawFD(listener), (control === nothing ? () : (RawFD(control),))...; wait = false)
    foreach(close, (input.out, output.in))
    close_descriptor(listener)
    # The program 1 of the code file 1, and the safety level 2, which only the server reads, and no number of threads for a search.
    header = Int64[length(compiled.slot_numbers), length(compiled.offsets), memory_limit, has_backup, control === nothing ? -1 : 4, 3, 1, 1, 2, 0]
    for (slot, offset) in compiled.offsets
        push!(header, compiled.slot_numbers[slot], offset)
    end
    type_slots = filter(slot -> startswith(slot, Compiler.TYPE_SLOT_START), collect(keys(compiled.offsets)))
    push!(header, length(type_slots))
    write(input, header)
    foreach(slot -> (write(input, Int64(compiled.slot_numbers[slot])); write_instance_text(input, get_type_name(compiled, slot))), type_slots)
    foreach(text -> write_instance_text(input, text), (name, branch))
    close(input)
    @test read(output, UInt8) == UInt8('r')
    close(output)
    return TestInstance(compiled, process, getpid(process), path, Sockets.connect(path), String[], String[], Set(keys(compiled.offsets)), -1)
end

"The name that Julia prints of the type of a slot `type X`, which the print of the instance reads."
function get_type_name(compiled::CompiledProgram, slot)
    program = compiled.questions
    return Compiler.get_julia_type_name(program, Compiler.get_number!(program.names, chopprefix(slot, Compiler.TYPE_SLOT_START)))
end

"Close the connection of an instance, and open a new one."
function connect_again!(instance::TestInstance)
    close_connection!(instance)
    instance.connection = Sockets.connect(instance.path)
end

function close_connection!(instance::TestInstance)
    instance.connection === nothing || close(instance.connection)
    instance.connection = nothing
end

close_descriptor(file) = @test ccall(:close, Cint, (Cint,), file) == 0

"The two ends of a pair of sockets, as the server makes one for the control of an instance."
function make_control_pair()
    ends = zeros(Cint, 2)
    @test ccall(:socketpair, Cint, (Cint, Cint, Cint, Ptr{Cint}), 1, 5 | 0x80000, 0, ends) == 0
    return ends
end

"""
The file of a new socket that listens at a path, as the server makes one for an instance. Julia deletes the path of a socket that it closes, so this is no socket
of Julia.
"""
function listen_at(path)
    address = zeros(UInt8, 110)
    address[1:2] = reinterpret(UInt8, [UInt16(1)])
    address[3:ncodeunits(path)+2] = codeunits(path)
    listener = ccall(:socket, Cint, (Cint, Cint, Cint), 1, 1 | 0x80000, 0)
    @test ccall(:bind, Cint, (Cint, Ptr{UInt8}, UInt32), listener, address, length(address)) == 0
    @test ccall(:listen, Cint, (Cint, Cint), listener, 8) == 0
    return listener
end

"Send a number with files on a connection."
function send_files(connection, files::Vector{Cint})
    number, size = Int64[0], 16 + 4 * length(files)
    part = zeros(UInt8, cld(size, 8) * 8)
    part[1:size] = [reinterpret(UInt8, [UInt(size)]); reinterpret(UInt8, Cint[1, 1]); reinterpret(UInt8, files)]
    GC.@preserve number part begin
        place = [UInt(pointer(number)), UInt(8)]
        GC.@preserve place begin
            message = [UInt(0), UInt(0), UInt(pointer(place)), UInt(1), UInt(pointer(part)), UInt(length(part)), UInt(0)]
            @test ccall(:sendmsg, Cssize_t, (Cint, Ptr{UInt}, Cint), Base._fd(connection), message, 0x4000) == 8
        end
    end
end

"""
Make a copy of an instance as the server does: the tests make the sockets of the copy, and send them behind the request. Return the first number of the
answer, or `nothing` when none came, and the copy.
"""
function copy_instance!(instance::TestInstance, name)
    path = joinpath(INSTANCE_FOLDER, "instance-$(INSTANCE_COUNT[] += 1)")
    ends, listener = make_control_pair(), listen_at(path)
    message = IOBuffer()
    write(message, Int64(6))
    write_instance_text(message, name)
    io = request!(instance, take!(message); files = [ends[2], listener])
    foreach(close_descriptor, (ends[2], listener))
    outcome, process = io === nothing ? (nothing, 0) : (read(io, Int64), read(io, Int64))
    # After the answer, the connection closes, so no later request of the client reaches the copy by it.
    outcome === nothing || @test read_instance_text(io) == "" && eof(instance.connection)
    connection = try Sockets.connect(path) catch exception; exception isa Base.IOError || rethrow(); nothing end
    close_connection!(instance)
    names, types, slots = copy(instance.names), copy(instance.types), copy(instance.slots)
    return outcome, TestInstance(instance.compiled, nothing, process, path, connection, names, types, slots, ends[1])
end

number_slot!(compiled::CompiledProgram, slot) = get!(() -> length(compiled.slot_numbers) + 1, compiled.slot_numbers, slot)

"""
Compile each made slot that a request uses and that the instance does not have, with the slots that their code uses, and add each to the slots of
the instance. Return a number and an offset for each, and the number and the name that Julia prints for each type among them.
"""
function add_needed_slots!(instance::TestInstance, slots)
    compiled = instance.compiled
    program = compiled.questions
    entries, names, waiting = Int[], Tuple{Int,String}[], collect(slots)
    while !isempty(waiting)
        slot = pop!(waiting)
        (slot in instance.slots || !Giulia.is_made_slot(slot)) && continue
        if !haskey(compiled.offsets, slot)
            code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
            uses = [program.names.texts[name] for name in code.slots]
            numbers = [number_slot!(compiled, name) for name in uses]
            compiled.offsets[slot] = add_code_block!(compiled, Compiler.fill_slot_numbers(code.text, numbers))
            ADDED_SLOT_USES[(compiled.code_path, slot)] = uses
        end
        push!(instance.slots, slot)
        push!(entries, compiled.slot_numbers[slot], compiled.offsets[slot])
        startswith(slot, Compiler.TYPE_SLOT_START) && push!(names, (compiled.slot_numbers[slot], get_type_name(compiled, slot)))
        append!(waiting, ADDED_SLOT_USES[(compiled.code_path, slot)])
    end
    return entries, names
end

"Put a block of code at the end of the code file, and return its offset."
add_code_block!(compiled::CompiledProgram, llvm_text) = open(file -> append_block!(file, llvm_text), compiled.code_path, "a")

write_instance_text(io, text) = (write(io, Int64(ncodeunits(text))); write(io, text))
read_instance_text(io) = String(read(io, read(io, Int64)))

"""
Send a request on the connection of an instance, and `files` behind it. Return its answer as an `IOBuffer`, or `nothing` when the instance or the connection
is gone. The tests answer each question of the code with `answer_question`, which gives the bytes of the answer to the text of a question.
"""
function request!(instance::TestInstance, message::Vector{UInt8}; answer_question = nothing, files = Cint[])
    instance.connection === nothing && return nothing
    try
        write(instance.connection, Int64(length(message)), message)
        isempty(files) || send_files(instance.connection, files)
        size = read(instance.connection, Int64)
        bytes = read(instance.connection, size)
        while answer_question !== nothing && length(bytes) == size && size >= 8 && reinterpret(Int64, bytes[1:8])[1] == -2
            answer = answer_question(read_instance_text(IOBuffer(bytes[9:end])))
            write(instance.connection, Int64(length(answer)), answer)
            size = read(instance.connection, Int64)
            bytes = read(instance.connection, size)
        end
        return length(bytes) == size ? IOBuffer(bytes) : nothing
    catch exception
        exception isa Union{EOFError,Base.IOError} || rethrow()
        return nothing
    end
end

"""
Run a request. Return the errors of the compiler as `(line, message)`, an `InstanceAnswer`, or `nothing` when the instance is gone. `names`
are the variables that the request can use, which are those that the tests know of by default.
"""
function evaluate!(instance::TestInstance, code; time_limit = 10.0, names = instance.names, answer_question = nothing)
    program = instance.compiled.questions
    types = [instance.types[findfirst(==(name), instance.names)] for name in names]
    text = Compiler.make_request_text(names, types, code)
    answer = Compiler.read_request_answer(program, get_answer(program, Compiler.ASK_REQUEST, text))
    isempty(answer.error_lines) || return collect(zip(answer.error_lines, answer.error_messages))
    code_text = Compiler.read_code(program, answer.code)
    used_slots = [program.names.texts[slot] for slot in code_text.slots[2:end]]
    numbers = [0; [number_slot!(instance.compiled, slot) for slot in used_slots]]
    entries, type_names = add_needed_slots!(instance, used_slots)
    offset = add_code_block!(instance.compiled, Compiler.fill_slot_numbers(code_text.text, numbers))
    layout = answer.layout
    message = IOBuffer()
    write(message, Int64[1, length(instance.compiled.slot_numbers), length(entries) ÷ 2, entries..., length(type_names)])
    foreach(((number, name),) -> (write(message, Int64(number)); write_instance_text(message, name)), type_names)
    # The 0 is the count of the types that a variable can keep in a place of an open type, which only the server reads again.
    write(message, Int64[0, offset, round(Int, 1e6 * time_limit), layout.argument_size, length(answer.arguments)])
    for (index, variable) in enumerate(answer.arguments)
        write_instance_text(message, names[variable])
        write_instance_text(message, types[variable])
        write(message, Int64[layout.argument_offsets[index], layout.argument_sizes[index]])
    end
    write(message, Int64(layout.value_size))
    write(message, Int64(answer.value_type == 0 ? 0 : number_slot!(instance.compiled, Compiler.TYPE_SLOT_START * program.names.texts[answer.value_type])))
    write(message, Int64[layout.result_size, length(answer.result_names)])
    result_types = Dict{String,String}()
    for (index, name) in enumerate(answer.result_names)
        result_types[program.names.texts[name]] = program.names.texts[answer.result_types[index]]
        write_instance_text(message, program.names.texts[name])
        write_instance_text(message, result_types[program.names.texts[name]])
        write(message, Int64[layout.flag_offsets[index], layout.result_offsets[index], layout.result_sizes[index]])
    end
    io = request!(instance, take!(message); answer_question)
    io === nothing && return nothing
    outcome, process, microseconds, count = (read(io, Int64) for _ in 1:4)
    changed = [read_instance_text(io) for _ in 1:count]
    for name in changed
        index = findfirst(==(name), instance.names)
        index === nothing ? (push!(instance.names, name); push!(instance.types, result_types[name])) : (instance.types[index] = result_types[name])
    end
    read(io, Int64), read(io, Int64), read(io, Int64)          # the kind of the fault and its two numbers
    return InstanceAnswer(outcome == -1 ? :refused : Giulia.TestOutcome(outcome), process, microseconds, changed, read_instance_text(io))
end

"Forget variables. Return the names that the instance forgot, or `nothing` when it is gone."
function forget!(instance::TestInstance, names...)
    message = IOBuffer()
    write(message, Int64[2, length(names)])
    foreach(name -> write_instance_text(message, name), names)
    io = request!(instance, take!(message))
    io === nothing && return nothing
    read(io, Int64)
    forgotten = [read_instance_text(io) for _ in 1:read(io, Int64)]
    keep = .!in(names).(instance.names)
    instance.names, instance.types = instance.names[keep], instance.types[keep]
    return forgotten
end

"The state of an instance, or `nothing` when it is gone."
function get_state(instance::TestInstance)
    io = request!(instance, collect(reinterpret(UInt8, Int64[3])))
    io === nothing && return nothing
    process, memory, program, code_file, age, backup, safety_level, search_threads = (read(io, Int64) for _ in 1:8)
    name, branch, origin = read_instance_text(io), read_instance_text(io), read_instance_text(io)
    variables = [read_instance_text(io) => read_instance_text(io) for _ in 1:read(io, Int64)]
    return (; process, memory, program, code_file, age, has_backup = backup == 1, safety_level, search_threads, name, branch, origin, variables)
end

"""
Give an instance the number of a newer program and its branch. Return the outcome, 0, 1 or -1, the process and the reason of a refusal, or `nothing` when it is
gone.
"""
function update!(instance::TestInstance, program::Integer; settings...)
    answer = send_update!(instance, program; settings...)
    return answer === nothing ? nothing : answer[1:3]
end

"""
Send an update as the server does. `old` has the types whose values can not stay, `holders` those that hold one in their own memory, and `pairs` the type of a place with
that of a value that does not fit any more. `entries` has a slot and an offset for each type with a new description. Return the outcome, the process, the reason, and the old
values of `read_old_values`, or `nothing` when the instance is gone.
"""
function send_update!(instance::TestInstance, program::Integer; branch = "main", old = String[], holders = String[], pairs = Pair{String,String}[], entries = Int[], only_checks = false)
    slots = [Compiler.TYPE_SLOT_START * type for type in instance.types]
    type_entries, type_names = add_needed_slots!(instance, slots)
    # The server knows only the types that the instance has.
    has_type(type) = Compiler.TYPE_SLOT_START * type in instance.slots
    old, holders, pairs = filter(has_type, old), filter(has_type, holders), filter(pair -> all(has_type, pair), pairs)
    get_number(type) = instance.compiled.slot_numbers[Compiler.TYPE_SLOT_START * type]
    message = IOBuffer()
    write(message, Int64[5, program])
    write_instance_text(message, branch)
    write(message, Int64[length(instance.compiled.slot_numbers), length(type_entries) ÷ 2, type_entries..., length(type_names)])
    foreach(((number, name),) -> (write(message, Int64(number)); write_instance_text(message, name)), type_names)
    write(message, Int64[0, length(old) + length(holders)])
    foreach(type -> write(message, Int64[get_number(type), 1]), old)
    foreach(type -> write(message, Int64[get_number(type), 2]), holders)
    write(message, Int64(length(pairs)))
    foreach(((place, type),) -> write(message, Int64[get_number(place), get_number(type)]), pairs)
    write(message, Int64[!isempty(entries) + 2 * only_checks, length(instance.names)])
    foreach((name, slot) -> (write_instance_text(message, name); write(message, Int64(instance.compiled.slot_numbers[slot]))), instance.names, slots)
    # The new entries, without a name of a type and without a type that a variable can keep, and no constant whose value goes away.
    write(message, Int64[0, length(entries) ÷ 2, entries..., 0, 0, 0])
    io = request!(instance, take!(message))
    io === nothing && return nothing
    return (read(io, Int64), read(io, Int64), read_instance_text(io), read_old_values(instance, io))
end

"The old values of an answer in the order of the names of their types: the type, how many values it has, and the ways to the first ones."
function read_old_values(instance::TestInstance, io)
    types = Dict(number => chopprefix(slot, Compiler.TYPE_SLOT_START) for (slot, number) in instance.compiled.slot_numbers)
    values = [(types[read(io, Int64)], read(io, Int64), [read_way(instance, io, types) for _ in 1:read(io, Int64)]) for _ in 1:read(io, Int64)]
    return sort(values)
end

"""
A way as a request can write it, such as `table.rows[2]`. A way that starts at no variable has the start and the type of the first value before it, as
`stack 0: Table.rows[2]`.
"""
function read_way(instance::TestInstance, io, types)
    program = instance.compiled.questions
    start, number, first_type, whole_count, count = (read(io, Int64) for _ in 1:5)
    text = start == 0 ? instance.names[number] : start == 1 ? "scoped value" : start == 2 ? "C" : start == 3 ? "word of $(instance.names[number])" :
           (start == 4 ? "task " : "stack ") * (number == 0 ? "0" : types[number])
    start == 0 || first_type == 0 || (text *= ": " * types[abs(first_type)])
    for index in 1:count
        type, part, names = types[read(io, Int64)], read(io, Int64), read_instance_text(io)
        whole_count > count && index == count ÷ 2 + 1 && (text *= " ⋯ $(whole_count - count) parts ⋯ ")
        number = Compiler.get_number!(program.names, type)
        if !isempty(names)
            text *= "." * split(names, ',')[part]
        elseif Compiler.is_vector_type(program.names, number) || type == "Tuple" || startswith(type, "Tuple{")
            text *= "[$part]"
        elseif !Compiler.is_shared_type(program.names, number)
            text *= "." * program.names.texts[Compiler.ask_layout(program, number).field_names[part]]
        end
    end
    return text
end

"Stop an instance, and wait for the end of the process that the tests started, or of each process of a copy. Return the process that answered, or `nothing`."
function stop_instance(instance::TestInstance)
    io = request!(instance, collect(reinterpret(UInt8, Int64[4])))
    close_connection!(instance)
    instance.process === nothing ? (@test is_gone(instance)) : wait(instance.process)
    instance.control >= 0 && close_descriptor(instance.control)
    return io === nothing ? nothing : read(io, Int64)
end

"The run process with its test points."
const get_test_point_runtime = OncePerProcess{String}() do
    path = joinpath(mktempdir(), "giulia")
    run(`sh $(joinpath(Giulia.RUNTIME_FOLDER, "compile.sh")) $path -DTEST_POINTS`)
    return path
end

"Whether an instance ended with each of its processes, so that no process listens on its socket."
function is_gone(instance::TestInstance)
    instance.process === nothing || timedwait(() -> process_exited(instance.process), 30.0) == :ok || return false
    for _ in 1:300
        connection = try
            Sockets.connect(instance.path)
        catch
            return true
        end
        close(connection)
        sleep(0.1)
    end
    return false
end
