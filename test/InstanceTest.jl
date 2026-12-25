# An instance in the run process: requests that keep their variables, the print of each kind of value compared with `repr` of stock Julia,
# and a request that takes effect completely or not at all, also when the instance is killed during it.

load_helpers("InstanceUse", "LanguageRun", "StoreUse")

using Sockets

const INSTANCE_PROGRAM = """
    struct Point
        x::Int
        y::Int
    end
    struct Empty
    end
    struct Measure
        flag::Bool
        size::Float64
        part::Float32
    end
    struct Lettered
        letter::Char
        code::Int
    end
    struct Named
        name::Symbol
        code::Int
    end
    struct Wide
        small::Int32
        byte::UInt8
        middle::UInt32
        large::UInt64
        flag::Bool
        name::String
    end
    struct Link
        next::Ptr{Link}
        count::Cint
    end
    mutable struct Table
        rows::Vector{Int}
        name::String
    end
    mutable struct Tree
        children::Vector{Tree}
    end
    mutable struct Slot
        text::String
        size::Int
        label::Any
        function Slot(text::String)
            return new(text, 5)
        end
        function Slot()
            slot = new()
            slot.size = 5
            return slot
        end
    end
    abstract type Shape end
    struct Box <: Shape
        side::Int
    end
    struct Round <: Shape
        radius::Int
    end
    struct Label
        text::String
    end
    struct Row
        shape::Shape
        flag::Any
        label::Union{Nothing,Label}
    end
    mutable struct Holder
        item::Any
    end
    function make_values()
        values = Any[]
        push!(values, 1)
        push!(values, "a")
        push!(values, true)
        push!(values, nothing)
        push!(values, UInt8(3))
        push!(values, Box(1))
        push!(values, [true])
        push!(values, typeof(Box(1)))
        push!(values, typeof([1]))
        return values
    end
    function make_shapes()
        shapes = Shape[]
        push!(shapes, Box(1))
        push!(shapes, Round(2))
        return shapes
    end
    function make_labels()
        labels = Union{Nothing,Label}[]
        push!(labels, nothing)
        push!(labels, Label("a"))
        return labels
    end
    function scale_number(number::Int; by::Int = 2)
        return number * by
    end
    function make_holder()
        holder = Holder(nothing)
        holder.item = holder
        return holder
    end
    function make_table(count::Int)
        rows = Int[]
        for index in 1:count
            push!(rows, index)
        end
        return Table(rows, "t")
    end
    function sum_rows(table::Table)
        total = 0
        for row in table.rows
            total = total + row
        end
        return total
    end
    function add_row!(table::Table, row::Int)
        push!(table.rows, row)
    end
    function make_short_lived(count::Int)
        total = 0
        for index in 1:count
            total = total + sum_rows(make_table(3))
        end
        return total
    end
    # Make `count` tuples with different lists of types: the digits of the index say which types the parts have.
    function make_tuples(count::Int)
        values = Any[]
        push!(values, 1)
        push!(values, "a")
        push!(values, 1.5)
        push!(values, UInt8(1))
        push!(values, true)
        push!(values, nothing)
        push!(values, Point(1, 2))
        push!(values, [1])
        kept = Any[]
        push!(kept, nothing)
        size = 0
        for index in 1:count
            kept[1] = (values[rem(index, 8) + 1], values[rem(div(index, 8), 8) + 1], values[rem(div(index, 64), 8) + 1],
                values[rem(div(index, 512), 8) + 1], values[rem(div(index, 4096), 8) + 1])
            if kept[1] isa Tuple{Int,Any,Any,Any,Any}
                size = size + 1
            end
        end
        return size
    end
    function make_wide()
        return Wide(Int32(-3), UInt8(7), UInt32(9), UInt64(11), true, "w")
    end
    function make_tree()
        tree = Tree(Tree[])
        push!(tree.children, tree)
        push!(tree.children, Tree(Tree[]))
        return tree
    end
    function add_code_point!(bytes::Vector{UInt8}, code::Int)
        if code < 128
            push!(bytes, UInt8(code))
        elseif code < 2048
            push!(bytes, UInt8(192 + div(code, 64)))
            push!(bytes, UInt8(128 + rem(code, 64)))
        elseif code < 65536
            push!(bytes, UInt8(224 + div(code, 4096)))
            push!(bytes, UInt8(128 + rem(div(code, 64), 64)))
            push!(bytes, UInt8(128 + rem(code, 64)))
        else
            push!(bytes, UInt8(240 + div(code, 262144)))
            push!(bytes, UInt8(128 + rem(div(code, 4096), 64)))
            push!(bytes, UInt8(128 + rem(div(code, 64), 64)))
            push!(bytes, UInt8(128 + rem(code, 64)))
        end
    end
    function make_code_points(first::Int, last::Int)
        bytes = UInt8[]
        for code in first:last
            add_code_point!(bytes, code)
        end
        return String(copy(bytes))
    end
    function make_nul_before_digit()
        bytes = UInt8[]
        push!(bytes, UInt8(0))
        push!(bytes, UInt8(55))
        return String(copy(bytes))
    end
    function make_bytes(seed::Int, count::Int)
        bytes = UInt8[]
        state = seed
        for index in 1:count
            state = rem(state * 1103515245 + 12345, 2147483648)
            push!(bytes, UInt8(rem(div(state, 256), 256)))
        end
        return String(copy(bytes))
    end
    function make_characters(first::Int, last::Int)
        characters = Char[]
        for code in first:last
            push!(characters, Char(code))
        end
        return characters
    end
    function make_byte_characters(seed::Int, count::Int)
        characters = Char[]
        for character in make_bytes(seed, count)
            push!(characters, character)
        end
        return characters
    end
    function get_symbol_pieces()
        return ["a", "Z", "_", "1", "!", "+", "-", "=", "<", ">", ".", ":", "'", "%", "&", "|", "~", "^", "?", "\\\$", "\\"", "\\\\", " ", "\\n",
                "é", "π", "′", "₁", "∘", "−", "÷", "→", "√", "≔", "end", "true", "in", String(copy([UInt8(255)])), String(copy([UInt8(226), UInt8(136)]))]
    end
    function make_symbol_text(seed::Int, count::Int)
        pieces = get_symbol_pieces()
        bytes = UInt8[]
        state = seed
        for index in 1:count
            state = rem(state * 1103515245 + 12345, 2147483648)
            piece = pieces[rem(div(state, 256), length(pieces)) + 1]
            for place in 1:ncodeunits(piece)
                push!(bytes, codeunit(piece, place))
            end
        end
        return String(copy(bytes))
    end
    function make_symbols(seed::Int, count::Int)
        symbols = Symbol[]
        for index in 1:count
            push!(symbols, Symbol(make_symbol_text(seed * 100 + index, rem(index, 4) + 1)))
        end
        return symbols
    end
    function make_values(count::Int)
        values = Int[]
        for index in 1:count
            push!(values, 0)
        end
        return values
    end
    function fill_values!(values::Vector{Int}, value::Int)
        for index in 1:length(values)
            values[index] = value
        end
    end
    function is_filled(values::Vector{Int})
        for value in values
            if value != values[1]
                return false
            end
        end
        return true
    end
    const LIBC = "libc.so.6"
    function go_deep(depth::Int)::Int
        if depth == 0
            return 1
        end
        return 0 - go_deep(depth - 1)
    end
    function count_forever()
        total = 0
        while total >= 0
            total = rem(total + 1, 1000)
        end
        return total
    end
    function fill_memory()
        rows = Int[]
        while length(rows) >= 0
            push!(rows, length(rows))
        end
        return length(rows)
    end
    function crash()
        return ccall((:raise, LIBC), Int32, (Int32,), Int32(6))
    end
    # Ask the copy of the holder a question, as the tools of an agent do.
    const RUN_PROCESS = ""
    function ask_copy(text::String)
        return ccall((:giulia_send_question, RUN_PROCESS), Int, (Ptr{UInt8}, Int), text, ncodeunits(text))
    end
    """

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
    # The program 1 of the code file 1, and the safety level 2, which only the server reads.
    header = Int64[length(compiled.slot_numbers), length(compiled.offsets), memory_limit, has_backup, control === nothing ? -1 : 4, 3, 1, 1, 2]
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
    process, memory, program, code_file, age, backup, safety_level = (read(io, Int64) for _ in 1:7)
    name, branch, origin = read_instance_text(io), read_instance_text(io), read_instance_text(io)
    variables = [read_instance_text(io) => read_instance_text(io) for _ in 1:read(io, Int64)]
    return (; process, memory, program, code_file, age, has_backup = backup == 1, safety_level, name, branch, origin, variables)
end

"""
Give an instance the number of a newer program and its branch. Return the outcome, 0 or -1, the process and the reason of a refusal, or `nothing` when it is
gone.
"""
function update!(instance::TestInstance, program::Integer; branch = "main")
    message = IOBuffer()
    write(message, Int64[5, program])
    write_instance_text(message, branch)
    write(message, Int64[0, 0, 0, 0])   # no slot, no entry, no name of a type, and no function that a value can keep
    io = request!(instance, take!(message))
    io === nothing && return nothing
    return (read(io, Int64), read(io, Int64), read_instance_text(io))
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

"The answer of the copy of the holder to a question that it took as an edit: good, the request has an edit now, and an empty text."
answer_as_edit(text) = [collect(reinterpret(UInt8, Int64[1, 1])); collect(reinterpret(UInt8, Int64[0]))]

"""
Say a word to an instance at the end of a request with an edit: 1 to keep the edit, 0 to drop it, or `nothing` to close the connection as a copy of the
holder that ended. Return the first number of the answer, or `nothing` when none came.
"""
function say_word!(instance::TestInstance, word)
    word === nothing && (close(instance.connection); return nothing)
    io = request!(instance, collect(reinterpret(UInt8, Int64[word])))
    return io === nothing ? nothing : read(io, Int64)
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

"""
Run a request with an edit in an instance with test points, and say `word` at its end. Return the outcome of the request, the answer to the word, and
then the value of `values[1]`, or `:gone` when the instance ended. Each is `nothing` when no answer came.
"""
function stop_edit_at_points(compiled, runtime, points, word)
    instance = start_instance(compiled; runtime, points)
    evaluate!(instance, "values = make_values(10)")
    answer = evaluate!(instance, "fill_values!(values, 1)\nask_copy(\"set\\nmain\\n\\n\")"; answer_question = answer_as_edit)
    said = answer isa InstanceAnswer ? say_word!(instance, word) : nothing
    if word === nothing || said === nothing
        found = is_gone(instance) ? :gone : :there
        found == :gone || stop_instance(instance)
        return (answer isa InstanceAnswer ? answer.outcome : answer, said, found)
    end
    state = evaluate!(instance, "values[1]")
    stop_instance(instance)
    return (answer isa InstanceAnswer ? answer.outcome : answer, said, state isa InstanceAnswer ? state.text : state)
end

"""
Stop an instance at test points in a request, and return the outcome of the request and then the value of `values[1]`. Each is `nothing` when no
answer came.
"""
function stop_at_points(compiled, runtime, points, code)
    instance = start_instance(compiled; runtime, points)
    evaluate!(instance, "values = make_values(10)")
    answer = evaluate!(instance, code)
    answer isa InstanceAnswer && answer.outcome == Giulia.stopped && @test (points, answer.text) == (points, "no")
    state = evaluate!(instance, "values[1]")
    state isa InstanceAnswer && @test (points, evaluate!(instance, "is_filled(values)").text) == (points, "true")
    stop_instance(instance)
    return (answer isa InstanceAnswer ? answer.outcome : answer, state isa InstanceAnswer ? state.text : state)
end

"""
Copy an instance with test points after its second request. Return the first number of the answer, and then the value of `values[1]` in the instance and in
the copy, or `:gone` when no process of it is there.
"""
function copy_at_points(compiled, runtime, points)
    instance = start_instance(compiled; runtime, points)
    evaluate!(instance, "values = make_values(10)")
    evaluate!(instance, "fill_values!(values, 1)")
    outcome, copy = copy_instance!(instance, "copy")
    found = map((instance, copy)) do process
        process === instance && (process.connection = try Sockets.connect(process.path) catch; nothing end)
        answer = evaluate!(process, "values[1]")
        value = answer isa InstanceAnswer ? answer.text : is_gone(process) ? :gone : :there
        stop_instance(process)
        value
    end
    return (outcome, found...)
end

"What the answer shows of `repr` of stock Julia for the value of a request that uses no variable."
function repr_in_julia(program_module, code)
    value = Core.eval(program_module, Meta.parse("begin\n$code\nend"))
    return cut_answer_text(repr(value; context = IOContext(stdout, :limit => true, :module => program_module)))
end

# A program whose requests leave tasks: one that waits, one that did not start to run, one that sleeps, and one that nobody can wake.
const INSTANCE_TASKS = """
    const DEPTH = ScopedValue{Int}(0)
    struct Work
        tasks::Vector{Task}
        steps::Vector{Int}
        changed::Base.Condition
    end
    function make_work()
        return Work(Task[], Int[], Base.Condition())
    end
    function add_step(work::Work, step::Int)::Int
        push!(work.steps, step)
        return step
    end
    function add_steps(work::Work, count::Int)
        for step in 1:count
            push!(work.tasks, @async begin
                yield()
                add_step(work, step)
            end)
        end
        for task in work.tasks
            wait(task)
        end
    end
    function leave_waiting(work::Work)
        push!(work.tasks, @async wait(work.changed))
        yield()
    end
    function leave_ready(work::Work)
        push!(work.tasks, @async add_step(work, 10))
        push!(work.tasks, @async add_step(work, 11))
    end
    function leave_asleep(work::Work)
        push!(work.tasks, @async sleep(60))
        yield()
    end
    function leave_lost(work::Work)
        for step in 1:3
            @async wait(Base.Condition())
        end
        yield()
    end
    function make_step(work::Work, step::Int)
        return Task(() -> add_step(work, step + DEPTH[]))
    end
    function get_states(work::Work)
        states = Symbol[]
        for task in work.tasks
            push!(states, task.state)
        end
        return states
    end
    """

@testset "instances" begin
    compiled = compile_program(INSTANCE_PROGRAM)
    program_module = define_in_julia(INSTANCE_PROGRAM)

    @testset "the variables stay between the requests" begin
        instance = start_instance(compiled)
        answer = evaluate!(instance, "table = make_table(3)")
        @test (answer.outcome, answer.changed, answer.text) == (Giulia.passed, ["table"], "Table([1, 2, 3], \"t\")")
        @test evaluate!(instance, "add_row!(table, 4)").text == ""
        @test evaluate!(instance, "sum_rows(table)").text == "10"
        answer = evaluate!(instance, "total = sum_rows(table)")
        @test (answer.changed, answer.text) == (["total"], "10")
        @test evaluate!(instance, "total = total + 1\ntotal * 2").text == "22"
        @test evaluate!(instance, "total = \"x\"").text == "\"x\""
        @test instance.types == ["Table", "String"]
        forget!(instance, "total")
        @test evaluate!(instance, "total") == [(1, "there is no variable or constant total")]
        @test evaluate!(instance, "table.rows").text == "[1, 2, 3, 4]"
        stop_instance(instance)
    end

    @testset "a request with a `try` keeps what its variables got before the throw, and its `catch` can give one the exception" begin
        instance = start_instance(compiled; has_backup = true)
        evaluate!(instance, "total = 1")
        evaluate!(instance, "try\n    total = 2\n    error(\"no\")\ncatch exception\nend")
        @test evaluate!(instance, "total").text == "2"
        evaluate!(instance, "try\n    error(\"no\")\ncatch total\nend")
        @test evaluate!(instance, "total").text == "ErrorException(\"no\")"
        stop_instance(instance)
    end

    @testset "the values of the variables live through the searches for free memory" begin
        # The setting of the tests searches after each 100 values and moves each page that can move.
        instance = start_instance(compiled)
        evaluate!(instance, "table = make_table(5)\npoint = Point(1, 2)\nname = \"kept\"\ntrees = [make_tree()]")
        for round in 1:3
            @test evaluate!(instance, "make_short_lived(20000)").text == "120000"
            @test evaluate!(instance, "table = Table(copy(table.rows), table.name)\nadd_row!(table, $round)").text == ""
        end
        @test evaluate!(instance, "[table.rows, [point.x, point.y]]").text == "[[1, 2, 3, 4, 5, 1, 2, 3], [1, 2]]"
        @test evaluate!(instance, "name").text == "\"kept\""
        @test evaluate!(instance, "trees").text == repr_in_julia(program_module, "[make_tree()]")
        stop_instance(instance)
    end

    @testset "tuples with 10,000 different lists of types leave nothing behind" begin
        # An update of the instance searches its memory, and the state names the memory after it. From some hundred values on, the searches use a page
        # more than for 100 values, also when all tuples have the same types.
        memory = map((100, 1000, 10000)) do count
            instance = start_instance(compiled)
            @test evaluate!(instance, "make_tuples($count)").text == string(div(count, 8))
            @test first(update!(instance, 5)) == 0
            memory = get_state(instance).memory
            stop_instance(instance)
            memory
        end
        @test memory[2] == memory[3] <= memory[1] + 65536
    end

    @testset "a request that fails takes no effect" begin
        for has_backup in (true, false)
            instance = start_instance(compiled; has_backup)
            first_process = evaluate!(instance, "table = make_table(2)").process
            answer = evaluate!(instance, "push!(table.rows, 3)\nx = 1\nerror(\"no\")")
            @test (answer.outcome, answer.changed, answer.text) == (Giulia.stopped, [], "no")
            @test evaluate!(instance, "x") == [(1, "there is no variable or constant x")]
            answer = evaluate!(instance, "table.rows")
            # Without a backup, the change in place stays, and the process stays.
            @test answer.text == (has_backup ? "[1, 2]" : "[1, 2, 3]")
            @test (answer.process != first_process) == has_backup
            stop_instance(instance)
        end
    end

    @testset "a seed stays between the requests, and a request that fails gives its random numbers back" begin
        instance = start_instance(compiled; has_backup = true)
        evaluate!(instance, "Random.seed!(0)")
        @test evaluate!(instance, "rand()").text == "0.4056994708920292"
        @test evaluate!(instance, "rand()\nerror(\"no\")").outcome == Giulia.stopped
        @test evaluate!(instance, "rand()").text == string(reinterpret(Float64, 4589603667849803528))
        stop_instance(instance)
    end

    @testset "a request ends with its tasks" begin
        for has_backup in (true, false)
            instance = start_instance(compile_program(INSTANCE_TASKS); has_backup)
            get_text(code) = (answer = evaluate!(instance, code); answer isa InstanceAnswer && answer.outcome == Giulia.passed ? answer.text : answer)
            find_reason(code) = (answer = evaluate!(instance, code); (answer.outcome, answer.text))
            @test get_text("work = make_work()\nadd_steps(work, 3)\nwork.steps") == "[1, 2, 3]"
            @test get_text("get_states(work)") == "[:done, :done, :done]"
            # A task that nobody can wake goes away.
            @test get_text("leave_lost(work)\n1") == "1"
            @test find_reason("leave_waiting(work)") == (Giulia.stopped, "1 task of the request did not end")
            @test find_reason("leave_ready(work)") == (Giulia.stopped, "2 tasks of the request did not end")
            @test find_reason("leave_asleep(work)") == (Giulia.stopped, "1 task of the request did not end")
            @test find_reason("leave_waiting(work)\nerror(\"no\")") == (Giulia.stopped, "no")
            # Without a backup, the tasks stay in the array. None of them goes on, and nobody waits for the condition.
            @test get_text("get_states(work)") == (has_backup ? "[:done, :done, :done]" : "[:done, :done, :done, :failed, :failed, :failed, :failed, :failed]")
            @test get_text("notify(work.changed, 1)") == "0"
            has_backup || @test get_text("work.tasks[4].exception") == "InterruptException()"
            has_backup || @test find_reason("schedule(work.tasks[4], 1; error = true)") == (Giulia.stopped, "schedule: Task not runnable")
            # A task that did not start is a value as each other one, and a later request can start it.
            @test get_text("late = make_step(work, 5)\n1") == "1"
            @test get_text("late.state") == ":runnable"
            @test get_text("schedule(late)\nfetch(late)") == "5"
            @test get_text("work.steps") == "[1, 2, 3, 5]"
            @test find_reason("scoped = with(() -> make_step(work, 5), DEPTH => 2)\n1") == (Giulia.stopped, "1 task of the request did not end")
            # The task of a request ends with it.
            @test get_text("own = current_task()\nown.state") == ":runnable"
            @test get_text("wait(own)\nown.state") == ":done"
            stop_instance(instance)
        end
    end

    @testset "each way to end a request leaves the variables as they were, or without a backup keeps the instance" begin
        for has_backup in (true, false)
            instance = start_instance(compiled; has_backup, memory_limit = 2^26)
            first_process = evaluate!(instance, "table = make_table(2)").process
            for (code, outcome, reason) in [("go_deep(100000000)", Giulia.stack_full, "the stack is full"), ("count_forever()", Giulia.time_over, ""),
                                            ("fill_memory()", Giulia.stopped, "the run used")]
                # A loop without an end uses its whole time, so it has less.
                answer = evaluate!(instance, "push!(table.rows, 9)\n$code"; time_limit = outcome == Giulia.time_over ? 0.1 : 0.5)
                @test (answer.outcome, startswith(answer.text, reason), answer.changed) == (outcome, true, [])
            end
            answer = evaluate!(instance, "table.rows")
            @test answer.text == (has_backup ? "[1, 2]" : "[1, 2, 9, 9, 9]")
            @test (answer.process != first_process) == has_backup
            answer = evaluate!(instance, "push!(table.rows, 9)\ncrash()")
            if has_backup
                @test answer.outcome == Giulia.crashed
                @test evaluate!(instance, "table.rows").text == "[1, 2]"
                stop_instance(instance)
            else
                # A crash without a backup ends the instance with all its variables.
                @test answer === nothing
                @test timedwait(() -> process_exited(instance.process), 30.0) == :ok
            end
        end
    end

    @testset "an instance gives its state, and forgets only the variables that it has" begin
        instance = start_instance(compiled; name = "first", branch = "work")
        evaluate!(instance, "table = make_table(2)\ncount = 3")
        state = get_state(instance)
        @test (state.process, state.name, state.branch, state.program, state.code_file, state.has_backup) ==
              (instance.process_number, "first", "work", 1, 1, true)
        @test sort(state.variables) == ["count" => "Int", "table" => "Table"]
        @test state.memory > 0 && state.age >= 0
        @test forget!(instance, "count", "other") == ["count"]
        @test get_state(instance).variables == ["table" => "Table"]
        @test stop_instance(instance) == instance.process_number
    end

    @testset "an update takes the number of a newer program and its branch, and waits while C keeps the address of a value" begin
        instance = start_instance(compiled)
        evaluate!(instance, "table = make_table(2)")
        @test update!(instance, 5; branch = "work") == (0, instance.process_number, "")
        @test (get_state(instance).program, get_state(instance).branch, evaluate!(instance, "table.rows").text) == (5, "work", "[1, 2]")
        evaluate!(instance, "fix_address!(table.rows)\n0")
        @test update!(instance, 6) ==
              (-1, instance.process_number, "the update waits until `free_address!` frees each value whose address C keeps, and C keeps 1 now")
        @test (get_state(instance).program, get_state(instance).branch) == (5, "work")
        evaluate!(instance, "free_address!(table.rows)\n0")
        @test first(update!(instance, 6)) == 0
        @test get_state(instance).program == 6
        @test stop_instance(instance) == instance.process_number
    end

    @testset "a copy has the variables, a name and an origin of its own, and lives on alone" begin
        instance = start_instance(compiled; name = "first", branch = "work")
        evaluate!(instance, "table = make_table(4)\nsame = table\nvalues = make_values(200000)\nfill_values!(values, 1)")
        # The backup is the instance after a request that failed, so this is a copy of the process that was the backup.
        @test evaluate!(instance, "error(\"no\")").outcome == Giulia.stopped
        first_process = get_state(instance).process
        outcome, copy = copy_instance!(instance, "second")
        connect_again!(instance)
        state = get_state(copy)
        @test (outcome, state.process, state.name, state.origin, state.branch, state.program, state.code_file, state.has_backup, state.safety_level) ==
              (0, copy.process_number, "second", "first", "work", 1, 1, true, 2)
        @test (get_state(instance).process, get_state(instance).name, get_state(instance).origin) == (first_process, "first", "")
        @test sort(state.variables) == sort(get_state(instance).variables)
        # Each process changes only its own values, and two variables with one value still share it.
        @test evaluate!(copy, "push!(table.rows, 5)\nlength(same.rows)").text == "5"
        @test evaluate!(instance, "fill_values!(values, 2)\nmake_short_lived(20000)\nlength(same.rows)").text == "4"
        @test evaluate!(copy, "make_short_lived(20000)\nis_filled(values) && values[1] == 1").text == "true"
        @test evaluate!(instance, "is_filled(values) && values[1] == 2").text == "true"
        # A request that fails takes no effect in the copy, and a request that crashes ends neither of them.
        @test evaluate!(copy, "push!(table.rows, 6)\ncrash()").outcome == Giulia.crashed
        @test (evaluate!(copy, "table.rows").text, evaluate!(instance, "table.rows").text) == ("[1, 2, 3, 4, 5]", "[1, 2, 3, 4]")
        # The end of the instance does not reach the copy, and a copy of a copy names the copy.
        stop_instance(instance)
        outcome, last = copy_instance!(copy, "third")
        connect_again!(copy)
        @test (outcome, get_state(last).name, get_state(last).origin) == (0, "third", "second")
        @test evaluate!(last, "table.rows").text == "[1, 2, 3, 4, 5]"
        stop_instance(last)
        @test evaluate!(copy, "length(table.rows)").text == "5"
        # A copy gives back the memory that no variable reaches: here 16 MB, which this process keeps until its next search.
        evaluate!(copy, "dead = make_values(2000000)")
        forget!(copy, "dead")
        _, small = copy_instance!(copy, "small")
        connect_again!(copy)
        @test get_state(small).memory + 15000000 < get_state(copy).memory
        @test evaluate!(small, "is_filled(values) && values[1] == 1 && length(table.rows) == 5").text == "true"
        stop_instance(small)
        # A copy that ended leaves no process behind after the next connection.
        connect_again!(copy)
        get_state(copy)
        @test !isdir("/proc/$(last.process_number)")
        stop_instance(copy)
    end

    @testset "the control socket of a copy ends only the copy, and C keeps an address in both" begin
        instance = start_instance(compiled)
        evaluate!(instance, "table = make_table(2)\nfix_address!(table.rows)\n0")
        _, copy = copy_instance!(instance, "copy")
        connect_again!(instance)
        @test evaluate!(copy, "free_address!(table.rows)\n0").outcome == Giulia.passed
        @test (first(update!(copy, 2)), first(update!(instance, 2))) == (0, -1)
        close_descriptor(copy.control)
        copy.control = -1
        @test evaluate!(copy, "1") === nothing
        @test is_gone(copy)
        @test evaluate!(instance, "table.rows").text == "[1, 2]"
        stop_instance(instance)
    end

    @testset "a request that does not fit the variables of the instance is refused, and the instance stays" begin
        instance = start_instance(compiled)
        evaluate!(instance, "count = 3\nname = \"n\"")
        names, types = copy(instance.names), copy(instance.types)
        forget!(instance, "count")
        instance.names, instance.types = names, types
        answer = evaluate!(instance, "count + 1")
        @test (answer.outcome, answer.changed, answer.text) == (:refused, [], "the request uses a variable that the instance does not have with this type")
        instance.types[2] = "Int"
        @test evaluate!(instance, "name").outcome == :refused
        instance.types[2] = "String"
        @test evaluate!(instance, "name").text == "\"n\""
        stop_instance(instance)
    end

    @testset "a second connection waits until the first one closes" begin
        instance = start_instance(compiled)
        second = Sockets.connect(instance.path)
        write(second, Int64(8), Int64(3))
        answer = @async read(second, Int64)
        sleep(0.3)
        @test !istaskdone(answer)
        close(instance.connection)
        @test fetch(answer) > 0
        close(second)
        instance.connection = Sockets.connect(instance.path)
        stop_instance(instance)
    end

    @testset "a connection that closes during the code ends the instance, and its copy keeps the values from before the request" begin
        instance = start_instance(compiled)
        # The code needs minutes, so it runs when the connection closes, also on a fast machine.
        evaluate!(instance, "values = make_values(10)\nlimit = 1000000000")
        request = @async evaluate!(instance, "fill_values!(values, 1)\nmake_short_lived(limit)")
        sleep(0.3)
        close(instance.connection)
        @test fetch(request) === nothing
        @test timedwait(() -> process_exited(instance.process), 30.0) == :ok
        process_exited(instance.process) || kill(instance.process, 9)
        @test instance.process.termsignal == 9
        instance.connection = Sockets.connect(instance.path)
        answer = evaluate!(instance, "values[1]")
        @test (answer.text, answer.process != instance.process_number) == ("0", true)
        stop_instance(instance)
    end

    @testset "the control socket ends the instance between two requests" begin
        for how in (:message, :close)
            ends = make_control_pair()
            instance = start_instance(compiled; control = ends[2])
            close_descriptor(ends[2])
            @test evaluate!(instance, "1 + 1").text == "2"
            if how == :message
                @test ccall(:write, Cssize_t, (Cint, Ptr{UInt8}, Csize_t), ends[1], "e", 1) == 1
            else
                close_descriptor(ends[1])
            end
            wait(instance.process)
            @test (how, success(instance.process)) == (how, true)
            @test evaluate!(instance, "1 + 1") === nothing
            how == :message && close_descriptor(ends[1])
            close(instance.connection)
        end
    end

    @testset "the server gives an instance another place on the control socket, and the instance tells the server its branch there" begin
        ends = make_control_pair()
        instance = start_instance(compiled; control = ends[2], name = "first")
        close_descriptor(ends[2])
        evaluate!(instance, "table = make_table(2)")
        get_place() = (state = get_state(instance); (state.name, state.origin))
        send_place(text) = (message = [collect(reinterpret(UInt8, Int64[11, 0, 0, 0, 0])); codeunits(text)];
                            @test ccall(:write, Cssize_t, (Cint, Ptr{UInt8}, Csize_t), ends[1], message, length(message)) == length(message))
        # The instance reads the message before its next request on the same connection, and before each request that waits for it.
        send_place("second\nfirst")
        @test get_place() == ("second", "first")
        # The backup that takes the place of the instance has the last of two messages.
        foreach(send_place, ("third\nsecond", "fourth\n"))
        @test evaluate!(instance, "push!(table.rows, 3)\nerror(\"no\")").outcome == Giulia.stopped
        @test get_place() == ("fourth", "")
        @test first(update!(instance, 5; branch = "work")) == 0
        message = zeros(UInt8, 100)
        @test ccall(:read, Cssize_t, (Cint, Ptr{UInt8}, Csize_t), ends[1], message, length(message)) == 44
        @test (reinterpret(Int64, message[1:8])[1], String(message[41:44])) == (8, "work")
        @test evaluate!(instance, "table.rows").text == "[1, 2]"
        stop_instance(instance)
        close_descriptor(ends[1])
    end

    @testset "the print is the one of Julia" begin
        instance = start_instance(compiled)
        codes = ["5", "Int32(-5)", "UInt8(7)", "UInt32(9)", "UInt64(11)", "Int8(-5)", "Int16(-300)", "UInt16(7)", "[Int8(1), Int8(-128)]",
                 "[UInt16(65535)]", "true", "[true, false]", "UInt8[]", "[UInt8(1), UInt8(255)]", "[[1, 2], Int[]]",
                 "[Int[]]", "Vector{Int}[]", "[[UInt8(1)]]", "[Int32(1)]", "[UInt64(1)]", "make_wide()", "[make_wide(), make_wide()]", "Empty()",
                 "[Empty(), Empty()]", "Empty[]", "Point(1, -2)", "[Point(1, 2)]", "[[Point(1, 2)]]", "make_table(0)", "make_table(25)",
                 "make_table(25).rows", "make_table(21).rows", "make_table(20).rows", "[make_table(2), make_table(1)]", "make_tree()",
                 "[make_tree()]", "\"\"", "\"a\\\$b\\\"c\\\\d\"", "\"\$(1 + 1)a\$(nothing)\"", "x = 1.5f0\n\"\$x\$(x)a\"", "string('a', :b, true)", "make_code_points(0, 127)", "make_nul_before_digit()",
                 "[make_code_points(1, 2), \"\"]", "String[]", "[[\"a\"]]", "Box(2)", "make_shapes()", "make_shapes()[2]",
                 "make_values()", "make_labels()", "Slot()", "[Slot(), Slot(\"a\")]", "slot = Slot(\"a\")\nslot.label = slot\nslot", "isdefined(Slot(), :text)", "[nothing, nothing]", "Nothing[]", "x = nothing\nx", "Row(Box(1), true, nothing)",
                 "Row(Round(1), 2, Label(\"x\"))", "[Row(Box(1), [1], nothing)]", "typeof(Box(1))", "typeof([Box(1)])", "[typeof(Box(1))]",
                 "Vector{Shape}[]", "make_holder()", "[make_holder()]",
                 "1.5", "-0.0", "0.1 + 0.2", "1.0e16", "1.0e15", "123456.0", "1234567.0",
                 "0.0001", "0.00001", "-1.5e-7", "5.0e-324", "1.7976931348623157e308", "NaN", "-Inf", "[1.5, 2.0]", "[[1.5], Float64[]]", "Float64[]",
                 "1.5f0", "Float32(0.1)", "1.0f10", "-1.0f-45", "Inf32", "NaN32", "[1.5f0, 2.0f0]", "[NaN32, -Inf32, 3.0f7]", "Float32[]",
                 "Measure(true, 1.5, 2.5f0)", "[Measure(false, -0.0, 1.0f10)]", "'a'", "'\\n'", "'\\\\'", "'\\''", "'\"'", "'\\\$'", "'é'", "'😀'",
                 "Char(0)", "Char(7)", "Char(27)", "Char(127)", "Char(160)", "Char(173)", "Char(8203)", "Char(55296)", "Char(65535)", "Char(1114111)",
                 "Char(1114112)", "Char(2097151)", "['a', 'b']", "Char[]", "[['a'], Char[]]", "Lettered('x', 2)", "[Lettered('\\t', 9)]",
                 "make_characters(1114100, 1114200)", ":size", ":push!", ":nothing", "Symbol(\"a b\")", "Symbol(\"\")", "Symbol(\"+\")",
                 "Symbol(\"==\")", "Symbol(\"'\")", "Symbol(\"end\")", "Symbol(\"true\")", "Symbol(\"é\")", "[:a, :b]", "Symbol[]",
                 "[[:a], Symbol[]]", "Named(:x, 2)", "[Named(Symbol(\"a b\"), 1)]",
                 "C_NULL", "C_NULL + 255", "Ptr{Cint}(C_NULL)", "Ptr{Int}(C_NULL) - 1", "Ptr{Ptr{UInt8}}(C_NULL)", "Ptr{Link}(C_NULL)", "[C_NULL, C_NULL + 1]",
                 "Ptr{Cdouble}[]", "typeof(C_NULL)", "Link(Ptr{Link}(C_NULL), Cint(1))", "[Link(Ptr{Link}(C_NULL + 16), Cint(1))]", "Int(C_NULL + 7)",
                 "Int[1, UInt8(2), true]", "Any[1, \"a\", nothing]", "Shape[Box(1), Round(2)]", "[4, 5, 6][end - 1]", "make_shapes()[end]", "\"é\"[end]",
                 "Vector{String}(undef, 2)", "[Vector{Any}(undef, 1)]", "Vector{Symbol}(undef, 1)", "Vector{Table}(undef, 25)", "Vector{Union{Nothing,Label}}(undef, 2)",
                 "Vector{Union{Nothing,Int}}(undef, 2)", "Union{Nothing,Bool}[true, nothing]", "Union{Nothing,Float32}[1.5f0, nothing]", "Union{Bool,Float32}[1.5f0, true]",
                 "Tuple{Union{Nothing,Bool},Any}[(true, true)]", "Vector{Int}[Vector{Int}(undef, 0)]", "rows = Vector{Table}(undef, 2)\nrows[end] = make_table(1)\nrows",
                 "\"\"\"\n  a\n    \"b\"\n  \"\"\"", "\"\\x41\\u00e9\\U1F600\"", "['\\x41', '\\u00e9']",
                 "values = Any[]\npush!(values, C_NULL)\nvalues", "typeof(Link(Ptr{Link}(C_NULL), Cint(1)).next)",
                 "word = ccall((:strchr, LIBC), Ptr{UInt8}, (Ptr{UInt8}, Cint), \"a word\", Cint(119))\n[unsafe_string(word), unsafe_string(word, 2)]",
                 "links = ccall((:calloc, LIBC), Ptr{Link}, (Csize_t, Csize_t), Csize_t(2), Csize_t(16))\n" *
                 "unsafe_store!(links, Link(Ptr{Link}(C_NULL + 8), Cint(5)), 2)\n[unsafe_load(links), unsafe_load(links, 2)]",
                 "()", "(1,)", "(1, 2)", "(1, \"a\", 2.5, 'x', :y, true, nothing)", "(Int32(1), UInt8(2), 1.5f0)", "((1, 2), (\"a\",), ())", "(Point(1, 2), [1, 2])",
                 "[(1, 2), (3, 4)]", "[(1, \"a\")]", "[(Int32(1), 2)]", "[((1, 2), Point(1, 2))]", "[(1,)]", "Tuple{Int,Int}[]", "[[(1, 2)], Tuple{Int,Int}[]]",
                 "[()]", "[(UInt8(1), UInt8(2))]", "([UInt8(1)], Int[])", "a, b = 1, \"x\"", "c, d = 1, 2\nc, d = d, c", "(b, a, c, d)", "typeof((1, \"a\"))",
                 "typeof((1, 2, 3, 4))", "typeof(())", "[typeof((1,))]", "values = Any[]\npush!(values, (1, \"a\"))\npush!(values, ())\nvalues",
                 "values[1]", "objectid(values[1]) == objectid((1, \"a\"))", "values[1] === (1, \"a\")", "(1, \"a\", 2)[end]", "Tuple{Int,Any}[(1, \"a\"), (2, 3)]",
                 "Vector{Tuple{String,Int}}(undef, 2)", "Vector{Tuple{Any,Int}}(undef, 1)", "Vector{Tuple{Int,Int}}(undef, 0)", "[(Vector{String}(undef, 1), 1)]",
                 "(width = 3, height = 4)", "(a = 1,)", "(;)", "(; b, d)", "by = 3", "scale_number(2; by)", "(; by, d = 1)", "(a = 1, b = \"a\", c = 2.5, d = (x = :y, z = nothing), e = (1, 'x'))", "[(a = 1, b = \"x\")]",
                 "@NamedTuple{a::Int,b}[]", "NamedTuple[]", "typeof((a = 1, b = \"x\"))", "size = (width = 3, height = 4)\nsize.width + size.height", "size",
                 "note = (point = Point(1, 2), rows = [1, 2])\nnote.point.x + length(note.rows)", "note", "held = (value = values[1], count = 2)", "held", "held.value",
                 "held === (value = (1, \"a\"), count = 2)", "options = NamedTuple[]\npush!(options, size)\npush!(options, (;))\npush!(options, held)\noptions",
                 "option = options[1]", "option", "option === size", "objectid(option) == objectid(size)", "notes = @NamedTuple{value}[]\npush!(notes, (value = 1,))\nnotes",
                 "notes[1]", "values = Any[]\npush!(values, notes[1])\npush!(values, option)\nvalues", "values[1] === notes[1]", "values[1] === (value = 1,)"]
        for code in codes
            answer = evaluate!(instance, code)
            @test (code, answer isa InstanceAnswer ? answer.text : answer) == (code, repr_in_julia(program_module, code))
        end
        # Each request gives `number` the next value, so all requests have one text, and LLVM compiles it one time.
        function check_prints(code, numbers; is_whole = false)
            evaluate!(instance, "number = $(first(numbers) - 1)")
            for number in numbers
                expected = repr_in_julia(program_module, "number = $number\n$code")
                answer = evaluate!(instance, "number = number + 1\n$code")
                @test (code, number, answer isa InstanceAnswer ? answer.text : answer) == (code, number, expected)
                is_whole && @test !contains(expected, " bytes ⋯ ")
            end
        end
        # A code point has at most 12 bytes in the print, as `\xed\xa0\x80` of a surrogate, so the answer shows each text of 832 code points whole.
        check_prints("make_code_points(832 * number, 832 * number + 831)", 0:1338; is_whole = true)
        check_prints("make_code_points(832 * number, 1114111)", [1339]; is_whole = true)
        check_prints("make_bytes(number, rem(number, 40) + 1)", 1:200)
        # A variable of an open type keeps its value, which carries its type.
        @test evaluate!(instance, "shape = make_shapes()[2]").changed == ["shape"]
        @test evaluate!(instance, "shape").text == "Round(2)"
        @test evaluate!(instance, "objectid(shape) == objectid(Round(2))").text == "true"
        check_prints("make_characters(16384 * number, 16384 * number + 1023)", 0:67)
        check_prints("make_byte_characters(number, rem(number, 40) + 1)", 1:100)
        check_prints("make_symbols(number, 8)", 1:300)
        stop_instance(instance)
    end

    @testset "a kill at each point of a request gives one answer, and the old values, the new values or no instance" begin
        succeeds, fails = "fill_values!(values, 1)", "fill_values!(values, 1)\nerror(\"no\")"
        # The points of `runtime/InstanceRun.c`, and for each: the outcome of a request that ends well and `values[1]` after it, then the same for a
        # request that fails. The copy is the instance after the points 2, 3, 4, 9, 10 and 11. Point 8 comes after a complete answer.
        expected = ["" => (Giulia.passed, "1", Giulia.stopped, "0"),
                    "1" => (nothing, nothing, nothing, nothing),
                    "2" => (Giulia.crashed, "0", Giulia.crashed, "0"),
                    "3" => (Giulia.crashed, "0", Giulia.stopped, "0"),
                    "4" => (Giulia.crashed, "0", Giulia.stopped, "0"),
                    "5" => (nothing, nothing, Giulia.stopped, "0"),
                    "6" => (nothing, nothing, Giulia.stopped, "0"),
                    "7" => (nothing, nothing, Giulia.stopped, "0"),
                    "8" => (Giulia.passed, nothing, Giulia.stopped, "0"),
                    "9" => (Giulia.passed, "1", Giulia.crashed, "0"),
                    "10" => (Giulia.passed, "1", Giulia.crashed, "0"),
                    "11" => (Giulia.passed, "1", Giulia.stopped, "0"),
                    "12" => (Giulia.passed, "1", nothing, nothing),
                    "13" => (Giulia.passed, "1", nothing, nothing),
                    "2,13" => (nothing, nothing, nothing, nothing)]
        for (points, outcomes) in expected
            found = (stop_at_points(compiled, get_test_point_runtime(), points, succeeds)..., stop_at_points(compiled, get_test_point_runtime(), points, fails)...)
            @test (points, found) == (points, outcomes)
        end
    end

    @testset "a request with an edit waits for the word of the copy, and a kill or a copy that ends before the word ends the instance" begin
        # For each point: keep, drop, and a copy that ends before its word, each as the outcome of the request, the answer to the word, and `values[1]`.
        # The answer to keep is 1. The answer to drop is the failure that the backup sends, `stopped`, or 0 without a backup.
        stopped = Int(Giulia.stopped)
        kept, dropped, ended = (Giulia.passed, 1, "1"), (Giulia.passed, stopped, "0"), (Giulia.passed, nothing, :gone)
        lost = (Giulia.passed, nothing, :gone)
        expected = ["" => (kept, dropped, ended),
                    "14" => (kept, lost, ended),
                    "15" => ((nothing, nothing, :gone), (nothing, nothing, :gone), (nothing, nothing, :gone)),
                    "8" => (lost, lost, lost),
                    "16" => (kept, lost, ended),
                    "17" => (lost, dropped, ended),
                    "18" => (lost, dropped, ended)]
        for (points, outcomes) in expected
            found = Tuple(stop_edit_at_points(compiled, get_test_point_runtime(), points, word) for word in (1, 0, nothing))
            @test (points, found) == (points, outcomes)
        end
        # Without a backup, drop keeps the variables of the request.
        instance = start_instance(compiled; has_backup = false)
        evaluate!(instance, "values = make_values(10)")
        @test evaluate!(instance, "fill_values!(values, 1)\nask_copy(\"set\\nmain\\n\\n\")"; answer_question = answer_as_edit).outcome == Giulia.passed
        @test say_word!(instance, 0) == 0
        @test evaluate!(instance, "values[1]").text == "1"
        # A question with no edit ends the request as before, with no word.
        reads(text) = [collect(reinterpret(UInt8, Int64[1, 0])); collect(reinterpret(UInt8, Int64[2])); collect(codeunits("ok"))]
        @test evaluate!(instance, "fill_values!(values, 2)\nask_copy(\"show\\nmain\\n\\n\")"; answer_question = reads).text == "2"
        @test evaluate!(instance, "values[1]").text == "2"
        stop_instance(instance)
    end

    @testset "a kill of a copy at each point of its start leaves the instance as it was, and a kill of the instance leaves a whole copy or none" begin
        # For each point: the first number of the answer, and `values[1]` in the instance and in the copy. The points 19 and 24 kill the instance before and
        # after the copy exists, and the others kill the copy. Point 23 comes after the answer.
        expected = ["" => (0, "1", "1"),
                    "19" => (nothing, :gone, :gone),
                    "20" => (nothing, "1", :gone),
                    "21" => (nothing, "1", :gone),
                    "22" => (nothing, "1", :gone),
                    "23" => (0, "1", :gone),
                    "24" => (0, :gone, "1"),
                    "20,24" => (nothing, :gone, :gone)]
        for (points, outcomes) in expected
            @test (points, copy_at_points(compiled, get_test_point_runtime(), points)) == (points, outcomes)
        end
    end

    @testset "a kill during a request gives one answer, and the old values or no instance" begin
        # A kill between the copy and its end gives the answer `crashed`, and the copy keeps the values from before the request. A kill
        # before the copy exists, or after it ended, loses the instance: no answer, or the answer `passed`, and then nothing more.
        counts = Dict(:crashed => 0, :passed => 0, :lost => 0)
        restart() = (instance = start_instance(compiled); (instance, evaluate!(instance, "values = make_values(4000000)").process))
        instance, process = restart()
        duration = @elapsed evaluate!(instance, "fill_values!(values, 0)")
        for round in 1:60
            request = @async evaluate!(instance, "fill_values!(values, $round)")
            sleep(2 * duration * rand())
            ccall(:kill, Cint, (Cint, Cint), process, 9)
            answer = fetch(request)
            if answer isa InstanceAnswer && answer.outcome == Giulia.crashed
                counts[:crashed] += 1
                state = evaluate!(instance, "is_filled(values) && values[1] == 0")
                @test (round, state isa InstanceAnswer ? state.text : state) == (round, "true")
                state isa InstanceAnswer && (process = state.process; continue)
            else
                counts[answer === nothing ? :lost : :passed] += 1
                answer === nothing || @test (round, answer.outcome) == (round, Giulia.passed)
                @test (round, evaluate!(instance, "1")) == (round, nothing)
            end
            stop_instance(instance)
            instance, process = restart()
        end
        stop_instance(instance)
        @info "the kills of the instance" counts
        @test sum(values(counts)) == 60
        @test counts[:crashed] > 0
    end
end
