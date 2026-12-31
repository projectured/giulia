"""
The compiler in the folder `compiler`, which is written in its own language and compiled by itself. Each function of the compiler is
a function of this module too, which calls the machine code.
"""
module Compiler

using Libdl: Libdl
using SHA: sha256
using ..Giulia: C_COMPILER, CompilerCode, CompilerInJulia, RUNTIME_FOLDER, compile_compiler, number_slots
using ..CompilerMemory: CompilerMemory, Elements, FIRST_PLACE, Place, RESULT_PLACE, Region, Value, compute_offsets, get_end, set_next!

const CODE = compile_compiler(CompilerInJulia, CompilerInJulia.SOURCE)
const PART_NAMES, PART_TEXTS = CODE.slots, CODE.texts

compute_part_version(text::String) = bytes2hex(sha256(string(text, "\n", join(CODE.other_texts, "\n"))))
const SLOT_NUMBERS = number_slots(PART_NAMES, CODE.closures)
const PART_VERSIONS = map(compute_part_version, PART_TEXTS)

const MACHINE_SOURCE = joinpath(@__DIR__, "CompilerMachine.c")
const TASK_SOURCE = joinpath(RUNTIME_FOLDER, "Task.c")
const RANDOM_SOURCE = joinpath(RUNTIME_FOLDER, "Random.c")
const FILE_SOURCE = joinpath(RUNTIME_FOLDER, "File.c")
const COMMAND_SOURCE = joinpath(RUNTIME_FOLDER, "Command.c")
# A change of any of these files builds the library again. The files contain most headers of the folder, so the list has all of them.
foreach(include_dependency, [MACHINE_SOURCE, TASK_SOURCE, RANDOM_SOURCE, FILE_SOURCE, COMMAND_SOURCE, joinpath(RUNTIME_FOLDER, "Machine.c"), joinpath(RUNTIME_FOLDER, "Print.c"),
                             filter(endswith(".h"), readdir(RUNTIME_FOLDER; join = true))...])
const MACHINE_LIBRARY = mktempdir() do folder
    path = joinpath(folder, "machine.so")
    run(`$C_COMPILER -shared -fPIC -o $path $MACHINE_SOURCE $TASK_SOURCE $RANDOM_SOURCE $FILE_SOURCE $COMMAND_SOURCE`)
    read(path)
end

"The machine code of the compiler in the memory of this process. One task at a time can call it."
struct LoadedCode
    lock::ReentrantLock
    call::Ptr{Cvoid}                         # `call_compiler` in `CompilerMachine.c`
    get_fault_reason::Ptr{Cvoid}
    table::Vector{Ptr{UInt8}}                # the marks, then the machine, and then the address of each slot
    first_entry::Int                         # the place of the machine in `table`
    callers::Vector{Ptr{UInt8}}
    shared::Region                           # it holds the array with the marks
    free::Region                             # for the calls whose arguments and whose result are numbers and texts
end

const READ_WRITE, READ_EXECUTE, PRIVATE_MEMORY, NO_RESERVE = 3, 5, 0x22, 0x4000

"Put blocks of code into the memory of this process. Return the address of each block."
function map_code(blocks::Vector{Vector{UInt8}})
    offsets = cumsum([0; [(length(block) + 63) & -64 for block in blocks]])
    start = @ccall mmap(C_NULL::Ptr{Cvoid}, last(offsets)::Csize_t, READ_WRITE::Cint, PRIVATE_MEMORY::Cint, -1::Cint, 0::Int)::Ptr{UInt8}
    start == Ptr{UInt8}(-1) && throw(OutOfMemoryError())
    foreach((offset, block) -> GC.@preserve(block, unsafe_copyto!(start + offset, pointer(block), length(block))), offsets, blocks)
    status = @ccall mprotect(start::Ptr{Cvoid}, last(offsets)::Csize_t, READ_EXECUTE::Cint)::Cint
    status == 0 || error("the system gives no memory for machine code")
    return start .+ offsets[1:end-1]
end

# The entries of a program table and the most slots of a program: `PLACE_COUNT` and `SLOT_LIMIT` of `runtime/Runtime.h`.
const PLACE_COUNT, SLOT_LIMIT = 16842753, 1 << 24

"The marks, the machine and the entries of a program table. Behind them lies the list with the values of the constants. Only the pages that a program writes use memory."
function map_table(mark_entries::Int, count::Int)
    size = (mark_entries + PLACE_COUNT + SLOT_LIMIT + 1) * sizeof(Ptr{UInt8})
    start = @ccall mmap(C_NULL::Ptr{Cvoid}, size::Csize_t, READ_WRITE::Cint, (PRIVATE_MEMORY | NO_RESERVE)::Cint, -1::Cint, 0::Int)::Ptr{Ptr{UInt8}}
    start == Ptr{Ptr{UInt8}}(-1) && throw(OutOfMemoryError())
    return unsafe_wrap(Array, start, mark_entries + 1 + count)
end

const get_loaded_code = OncePerProcess{LoadedCode}() do
    library = mktemp() do path, file
        write(file, MACHINE_LIBRARY)
        close(file)
        Libdl.dlopen(path)
    end
    count, closure_count = length(PART_NAMES), length(CODE.closures)
    mark_entries = cld(count + closure_count + 1, 8)
    table = map_table(mark_entries, count + closure_count)
    @ccall $(Libdl.dlsym(library, :prepare_table))(pointer(table, mark_entries + 1)::Ptr{Cvoid})::Cvoid
    table[mark_entries+1+count:-1:mark_entries+2] = map_code(CODE.blocks)
    table[mark_entries+2+count:end] = map_code(CODE.closure_blocks)
    signatures = collect(keys(CODE.callers))
    callers = Dict(zip(signatures, map_code([CODE.callers[signature] for signature in signatures])))
    return LoadedCode(ReentrantLock(), Libdl.dlsym(library, :call_compiler), Libdl.dlsym(library, :get_fault_reason), table, mark_entries + 1,
                      [callers[signature] for signature in CODE.signatures], Region(; is_shared = true), Region())
end

"The marks of the functions of the compiler: the byte `n` is 1 when the function `n` ran."
function get_part_marks()
    (; table, first_entry, shared) = get_loaded_code()
    marks = Elements{UInt8}(shared.start + FIRST_PLACE, shared)
    CompilerMemory.write_array!(marks.address, Ptr{UInt8}(pointer(table, first_entry)) - length(PART_NAMES), length(PART_NAMES), length(PART_NAMES))
    return marks
end

"The place of the address of the function `index` in the table."
get_part_entry(code::LoadedCode, index::Int) = code.first_entry + length(PART_NAMES) + 1 - index
get_part_code(index::Int) = (code = get_loaded_code(); code.table[get_part_entry(code, index)])

"Give the function `index` of the compiler other machine code, which `map_code` put into the memory."
set_part_code!(index::Int, address::Ptr{UInt8}) = (code = get_loaded_code(); code.table[get_part_entry(code, index)] = address)

"Call the function `index` of the compiler. Its arguments are at the start of the region, and it writes its result there too."
function run_part!(code::LoadedCode, region::Region, index::Int)
    (; table, first_entry) = code
    next = Ref(region.next)
    is_complete = GC.@preserve table @ccall gc_safe = true $(code.call)(
        pointer(table, first_entry)::Ptr{Cvoid}, code.callers[index]::Ptr{Cvoid}, table[get_part_entry(code, index)]::Ptr{Cvoid},
        (region.start + RESULT_PLACE)::Ptr{Cvoid}, region.start::Ptr{Cvoid}, next::Ptr{Ptr{UInt8}}, get_end(region)::Ptr{UInt8})::Bool
    is_complete || stop_call(code)
    set_next!(region, next[])
    return nothing
end

function stop_call(code::LoadedCode)
    size = Ref(0)
    text = @ccall $(code.get_fault_reason)(size::Ptr{Int})::Ptr{UInt8}
    error(unsafe_string(text, size[]))
end

# The functions below define the structs, the constants and the functions of the compiler in this module.

convert_type(type) = Meta.isexpr(type, :curly) && type.args[1] === :Vector ? :(Elements{$(convert_type(type.args[2]))}) : type === :nothing ? :Nothing : type
holds_place(type::Type) = type <: Union{Place,Elements,Value}

function define_struct(expression::Expr)
    is_mutable, name, body = expression.args
    fields = [field for field in body.args if field isa Expr]
    names = [field.args[1] for field in fields]
    types = [convert_type(field.args[2]) for field in fields]
    if is_mutable
        Core.eval(Compiler, :(struct $name <: Place
            address::Ptr{UInt8}
            region::Region
        end))
    else
        Core.eval(Compiler, Expr(:struct, false, :($name <: Value), Expr(:block, (:($field::$type) for (field, type) in zip(names, types))...)))
    end
    offsets = compute_offsets((Core.eval(Compiler, type) for type in types)...)
    parts = collect(zip(names, types, offsets))
    Core.eval(Compiler, :(CompilerMemory.move_parts!(::Type{$name}, data::Ptr{UInt8}, old::Region, new::Region) =
        ($((:(CompilerMemory.move_part!($type, data + $offset, old, new)) for (_, type, offset) in parts)...); nothing)))
    if is_mutable
        Core.eval(Compiler, quote
            function Base.getproperty(place::$name, name::Symbol)
                address, region = getfield(place, :address), getfield(place, :region)
                GC.@preserve region begin
                    $((:(name === $(QuoteNode(field)) && return CompilerMemory.read_value($type, address + $offset, region)) for (field, type, offset) in parts)...)
                end
                error("a ", $(string(name)), " has no field ", name)
            end
            function Base.setproperty!(place::$name, name::Symbol, value)
                address, region = getfield(place, :address), getfield(place, :region)
                GC.@preserve region begin
                    $((:(name === $(QuoteNode(field)) && return (CompilerMemory.write_value!($type, address + $offset, value, region); value)) for (field, type, offset) in parts)...)
                end
                error("a ", $(string(name)), " has no field ", name)
            end
            Base.propertynames(::$name) = $(Tuple(names))
            CompilerMemory.get_data_size(::Type{$name}) = $(last(offsets))
        end)
    else
        Core.eval(Compiler, quote
            CompilerMemory.read_value(::Type{$name}, address::Ptr{UInt8}, region::Region) =
                $name($((:(CompilerMemory.read_value($type, address + $offset, region)) for (_, type, offset) in parts)...))
            function CompilerMemory.write_value!(::Type{$name}, address::Ptr{UInt8}, value::$name, region::Region)
                $((:(CompilerMemory.write_value!($type, address + $offset, getfield(value, $(QuoteNode(field))), region)) for (field, type, offset) in parts)...)
            end
        end)
    end
end

function define_part(index::Int, text::String)
    signature = Meta.parse(text).args[1]
    signature.head === :(::) && (signature = signature.args[1])
    types = [Core.eval(Compiler, convert_type(Meta.parse(type))) for type in split(CODE.signatures[index], '\n')]
    result_type, argument_types = types[1], types[2:end]
    offsets = compute_offsets(argument_types...)
    last(offsets) <= RESULT_PLACE && CompilerMemory.get_size(result_type) <= FIRST_PLACE - RESULT_PLACE || error("the arguments or the result of $(PART_NAMES[index]) are too large")
    arguments = [Symbol(:argument, number) for number in eachindex(argument_types)]
    Core.eval(Compiler, quote
        function $(signature.args[1])($(arguments...))
            code = get_loaded_code()
            @lock code.lock begin
                known_region = CompilerMemory.find_region(($(arguments...),))
                region = known_region !== nothing ? known_region : $(holds_place(result_type)) ? Region() : code.free
                region === code.free && (region.next = region.start + FIRST_PLACE)
                GC.@preserve region begin
                    $((:(CompilerMemory.write_value!($type, region.start + $offset, $argument, region)) for (type, offset, argument) in zip(argument_types, offsets, arguments))...)
                    run_part!(code, region, $index)
                    return CompilerMemory.read_value($result_type, region.start + RESULT_PLACE, region)
                end
            end
        end
    end)
end

for expression in Meta.parseall(CompilerInJulia.SOURCE).args
    Meta.isexpr(expression, :struct) && define_struct(expression)
    Meta.isexpr(expression, :const) && Core.eval(Compiler, expression)
end
foreach(define_part, eachindex(PART_TEXTS), PART_TEXTS)

"""
Make the questions about an empty program, with the functions of this compiler as inputs.
"""
function make_marked_program()
    program = make_program()
    program.worker.part_marks = get_part_marks()          # one set of marks, so one task at a time can use the compiler
    for (name, version) in zip(PART_NAMES, PART_VERSIONS)
        number = get_number!(program.names, name)
        push!(program.part_names, number)
        set_input!(program, ASK_COMPILER_PART, number, version)
    end
    return program
end

end
