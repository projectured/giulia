# Runs the machine code of a program in the test process, with a program table of its own. The programs take no memory, so the machine has
# only the number that each check counts down, and it is too large to reach 0.

const PROTECTION_READ_RUN, MAP_SHARED = 1 | 4, 1

struct RunningProgram
    store::Giulia.Store
    program::Giulia.Program
    code::Ptr{Cvoid}
    code_size::Int
    memory::Vector{UInt64}                        # the marks, and then the addresses
    machine::Vector{UInt64}                       # the 19 entries of the machine
    table::Ptr{Cvoid}
end

"Make the code of the functions in some slots. Return their offsets, and the slots whose code was made now."
function compile_functions!(store, checked, slots)
    code = use_code!(store, checked, slots)
    release_code!(store, code)
    return code.offsets, code.compiled
end

"The offset of the code that calls a function of a signature from outside."
function compile_signature!(store, program, argument_types, result_type)
    code = use_code!(store, make_checked_program(program), [], [make_signature_input(program, argument_types, result_type)])
    release_code!(store, code)
    return only(code.callers)
end

"Compile the functions in some slots, map the code file, and fill a program table."
function start_program(store, program, slots)
    checked = make_checked_program(program)
    offsets, compiled = compile_functions!(store, checked, slots)
    foreach(slot -> compile_signature!(store, program, get_argument_types(program, slot), checked.checks[slot].result_type), slots)
    code_size = filesize(store.code_path)
    code = open(store.code_path) do file
        @ccall mmap(C_NULL::Ptr{Cvoid}, code_size::Csize_t, PROTECTION_READ_RUN::Cint, MAP_SHARED::Cint, fd(file)::Cint, 0::Int64)::Ptr{Cvoid}
    end
    numbers = Dict(slot => get_slot_number!(store, slot) for slot in slots)
    size = maximum(values(numbers)) + 1
    memory = zeros(UInt64, 2size)
    table = Ptr{Cvoid}(pointer(memory, size + 1))
    foreach(slot -> unsafe_store!(Ptr{Ptr{Cvoid}}(table), code + offsets[slot], numbers[slot] + 1), slots)
    machine = zeros(UInt64, 19)
    machine[18] = 2^62
    unsafe_store!(Ptr{Ptr{UInt64}}(table), pointer(machine))
    return RunningProgram(store, program, code, code_size, memory, machine, table), compiled
end

stop_program(running) = @ccall munmap(running.code::Ptr{Cvoid}, running.code_size::Csize_t)::Cint

get_argument_types(program, slot) = [argument.type for argument in program.definitions[slot].arguments]

"Call the function in a slot with values of Julia. `type` is the type of its result in Julia."
function call_function(running, slot, result_type, type, arguments...)
    (; store, program, code, memory, machine, table) = running
    caller = code + compile_signature!(store, program, get_argument_types(program, slot), result_type)
    result, argument_values = Ref{type}(), Ref(arguments)
    GC.@preserve memory machine result argument_values begin
        address = unsafe_load(Ptr{Ptr{Cvoid}}(table), get_slot_number!(store, slot) + 1)
        @ccall $caller(table::Ptr{Cvoid}, address::Ptr{Cvoid}, result::Ptr{Cvoid}, argument_values::Ptr{Cvoid})::Cvoid
    end
    return result[]
end

"The slots whose functions ran since the last call of this function."
function take_marks!(running)
    marks = reinterpret(UInt8, running.memory)
    last_mark = Int(running.table - Ptr{Cvoid}(pointer(running.memory)))
    numbers = Dict(get_slot_number!(running.store, slot) => slot for slot in keys(running.program.definitions))
    marked = Set(slot for (number, slot) in numbers if number <= last_mark && marks[last_mark-number+1] != 0)
    marks[1:last_mark] .= 0
    return marked
end
