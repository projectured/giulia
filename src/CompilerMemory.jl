"""
The memory of the compiler, when its machine code runs in this process. The values lie there as the machine code has them, and
this module gives them to Julia. The numbers of the types, which lie before the data of each object, are all 0, because the compiler reads none.

A value of a struct that can not change is a value of a Julia struct too. A struct that can change and an array have an address, so
Julia reads and writes their parts in their place. A text is copied.
"""
module CompilerMemory

const REGION_SIZE = 1 << 34                  # the system gives memory only for the pages that a call writes
const READ_WRITE, NO_ACCESS = 3, 0           # `PROT_READ | PROT_WRITE`, `PROT_NONE`
const PRIVATE_MEMORY = 0x4022                # `MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE`
const FIXED_PLACE = 0x10                     # `MAP_FIXED`

# The start of a region has the arguments and the result of a call.
const RESULT_PLACE, FIRST_PLACE = 512, 1024
const HEADER_SIZE, ELEMENTS_START = 8, 16    # as in `runtime/Runtime.h`

# The garbage collector does not see the regions. So it runs when they used this much memory since it last ran, and after this many new
# regions, because a process has addresses for only 8,192 of them.
const COLLECTION_SIZE, COLLECTION_COUNT = 1 << 29, 1 << 12
const USED_SIZE = Threads.Atomic{Int}(0)
const REGION_COUNT = Threads.Atomic{Int}(0)

"""
A part of the memory that becomes free as a whole: when the code ends its use with `free_memory!`, or else when Julia has no value in it. A call of the compiler puts all that it makes into
the region of its arguments. `is_shared` is a region whose values the other regions can hold.
"""
mutable struct Region
    const number::Int                        # no other region of this process has it
    const start::Ptr{UInt8}
    const is_shared::Bool
    next::Ptr{UInt8}                         # the first free byte
    function Region(; is_shared = false)
        number = Threads.atomic_add!(REGION_COUNT, 1)
        if USED_SIZE[] > COLLECTION_SIZE || number % COLLECTION_COUNT == COLLECTION_COUNT - 1
            USED_SIZE[] = 0
            GC.gc()
        end
        start = @ccall mmap(C_NULL::Ptr{Cvoid}, REGION_SIZE::Csize_t, READ_WRITE::Cint, PRIVATE_MEMORY::Cint, -1::Cint, 0::Int)::Ptr{UInt8}
        start == Ptr{UInt8}(-1) && throw(OutOfMemoryError())
        return finalizer(free_region!, new(number, start, is_shared, start + FIRST_PLACE))
    end
end

free_region!(region::Region) = @ccall munmap(region.start::Ptr{Cvoid}, REGION_SIZE::Csize_t)::Cint

"""
Give the memory of a region back to the system when the code knows that it uses no value of the region again. The addresses stay taken until
Julia holds no value of the region. A value that the code still holds by a fault can then not read another region: a read stops the process.
"""
function free_memory!(region::Region)
    region.is_shared && error("the values of a shared region can be in other regions")
    start = @ccall mmap(region.start::Ptr{Cvoid}, REGION_SIZE::Csize_t, NO_ACCESS::Cint, (PRIVATE_MEMORY | FIXED_PLACE)::Cint, -1::Cint, 0::Int)::Ptr{UInt8}
    start == region.start || error("the system did not take the memory of a region")
    region.next = region.start
    return region
end

get_end(region::Region) = region.start + REGION_SIZE
get_used_size(region::Region) = Int(region.next - region.start)

"Set the first free byte after a call."
function set_next!(region::Region, next::Ptr{UInt8})
    Threads.atomic_add!(USED_SIZE, Int(next - region.next))
    region.next = next
end

function allocate!(region::Region, size::Int)
    address = region.next
    next = address + (size + 7) & -8
    next <= get_end(region) || error("the compiler used $REGION_SIZE bytes of memory")
    set_next!(region, next)
    return address
end

"Give memory for the data of an object, with the place for the number of its type before it. The system gives memory that is 0."
make_object!(region::Region, size::Int) = allocate!(region, HEADER_SIZE + size) + HEADER_SIZE

"Give memory for the elements of an array, after the number of those that have room. The number of the type of the array is 0 here too."
function make_elements!(region::Region, room::Int, size::Int)
    block = allocate!(region, ELEMENTS_START + room * size)
    unsafe_store!(Ptr{Int}(block + HEADER_SIZE), room)
    return block + ELEMENTS_START
end

"A struct that can change. Its fields are at `address`."
abstract type Place end

"A struct that can not change."
abstract type Value end

"An array. Its elements, their number, and the number of those that have room are at `address`."
struct Elements{T} <: AbstractVector{T}
    address::Ptr{UInt8}
    region::Region
end

const Number = Union{Int,Int32,UInt32,UInt64,UInt8,Ptr{UInt8}}

get_size(::Type{T}) where {T} = T <: Value ? last(compute_offsets(fieldtypes(T)...)) : T === Bool ? 1 : T <: Number ? sizeof(T) : 8
get_alignment(::Type{T}) where {T} = T <: Value ? maximum(get_alignment, fieldtypes(T)) : get_size(T)
round_up(size::Int, alignment::Int) = (size + alignment - 1) & -alignment

"The place of each value that lies with the others in one struct, and then the size of the struct."
function compute_offsets(types::Type...)
    offsets, place = Int[], 0
    for type in types
        place = round_up(place, get_alignment(type))
        push!(offsets, place)
        place += get_size(type)
    end
    return push!(offsets, round_up(place, maximum(get_alignment, types; init = 1)))
end

read_address(address::Ptr{UInt8}) = unsafe_load(Ptr{Ptr{UInt8}}(address))

# The caller keeps the region alive. `Compiler.jl` adds the structs.
read_value(::Type{T}, address::Ptr{UInt8}, ::Region) where {T<:Number} = unsafe_load(Ptr{T}(address))
read_value(::Type{Bool}, address::Ptr{UInt8}, ::Region) = unsafe_load(address) != 0
read_value(::Type{Nothing}, ::Ptr{UInt8}, ::Region) = nothing
read_value(::Type{String}, address::Ptr{UInt8}, ::Region) = (text = read_address(address); unsafe_string(text + 8, unsafe_load(Ptr{Int}(text))))
read_value(::Type{T}, address::Ptr{UInt8}, region::Region) where {T<:Union{Place,Elements}} = T(read_address(address), region)

write_value!(::Type{T}, address::Ptr{UInt8}, value, ::Region) where {T<:Number} = unsafe_store!(Ptr{T}(address), convert(T, value))
write_value!(::Type{Bool}, address::Ptr{UInt8}, value::Bool, ::Region) = unsafe_store!(address, UInt8(value))
write_address!(address::Ptr{UInt8}, value::Ptr{UInt8}) = unsafe_store!(Ptr{Ptr{UInt8}}(address), value)

function write_value!(::Type{String}, address::Ptr{UInt8}, value::AbstractString, region::Region)
    bytes = codeunits(value)
    text = make_object!(region, 8 + length(bytes) + 1)
    unsafe_store!(Ptr{Int}(text), length(bytes))
    GC.@preserve bytes unsafe_copyto!(text + 8, pointer(bytes), length(bytes))
    unsafe_store!(text + 8 + length(bytes), 0x00)
    write_address!(address, text)
end

function write_value!(::Type{T}, address::Ptr{UInt8}, value::T, region::Region) where {T<:Union{Place,Elements}}
    owner = get_region(value)
    owner === region || owner.is_shared || error("a value can not hold a value of another region")
    write_address!(address, getfield(value, :address))
end

function write_value!(::Type{Elements{T}}, address::Ptr{UInt8}, values::Vector, region::Region) where {T}
    array = make_object!(region, 24)
    write_array!(array, make_elements!(region, length(values), get_size(T)), length(values), length(values))
    elements = Elements{T}(array, region)
    foreach(index -> elements[index] = values[index], eachindex(values))
    write_address!(address, array)
end

function write_array!(array::Ptr{UInt8}, elements::Ptr{UInt8}, count::Int, room::Int)
    write_address!(array, elements)
    unsafe_store!(Ptr{Int}(array + 8), count)
    unsafe_store!(Ptr{Int}(array + 16), room)
end

Base.size(values::Elements) = GC.@preserve values (unsafe_load(Ptr{Int}(values.address + 8)),)
Base.IndexStyle(::Type{<:Elements}) = IndexLinear()

Base.@propagate_inbounds function Base.getindex(values::Elements{T}, index::Int) where {T}
    @boundscheck checkbounds(values, index)
    return GC.@preserve values read_value(T, read_address(values.address) + (index - 1) * get_size(T), values.region)
end

Base.@propagate_inbounds function Base.setindex!(values::Elements{T}, value, index::Int) where {T}
    @boundscheck checkbounds(values, index)
    GC.@preserve values write_value!(T, read_address(values.address) + (index - 1) * get_size(T), value, values.region)
    return values
end

function Base.push!(values::Elements{T}, value) where {T}
    GC.@preserve values begin
        (; address, region) = values
        count, room = length(values), unsafe_load(Ptr{Int}(address + 16))
        elements = read_address(address)
        if count == room
            room = max(8, 2 * room)
            new_elements = make_elements!(region, room, get_size(T))
            unsafe_copyto!(new_elements, elements, count * get_size(T))
            elements = new_elements
        end
        write_array!(address, elements, count + 1, room)
    end
    values[count+1] = value
    return values
end

Base.empty!(values::Elements) = (GC.@preserve values unsafe_store!(Ptr{Int}(values.address + 8), 0); values)

get_region(value::Union{Place,Elements}) = getfield(value, :region)

"Make an array with some values in the memory of another value. A struct with this array can then be an argument beside the other value."
function make_array(owner::Union{Place,Elements}, values::Vector{T}) where {T}
    region = get_region(owner)
    GC.@preserve region begin
        address = allocate!(region, 8)
        write_value!(Elements{T}, address, values, region)
        return read_value(Elements{T}, address, region)
    end
end

"What an array has that no other one has. It keeps no memory alive."
get_identity(values::Elements) = (get_region(values).number, values.address)

"""
Copy a struct and all that it holds into the region `new`, which holds nothing yet, and clear the region where they were. The calls of the compiler leave all that they make in a
region, and the new one gets only what the struct holds. The caller has no other value of the old region after this call, and it can use this region again. Two places that hold the
same value hold the same copy. The copy follows a value inside of another one by a call, so a deep tree needs a deep stack.
"""
function move_value!(value::T, new::Region) where {T<:Place}
    old = get_region(value)
    old !== new && new.next == new.start + FIRST_PLACE || error("a value moves only into an empty region")
    old.is_shared && error("the values of a shared region can be in other regions")
    GC.@preserve old new begin
        write_address!(new.start, getfield(value, :address))
        move_part!(T, new.start, old, new)
        @ccall memset(old.start::Ptr{Cvoid}, 0::Cint, get_used_size(old)::Csize_t)::Ptr{Cvoid}
        old.next = old.start + FIRST_PLACE
        return T(read_address(new.start), new)
    end
end

# `Compiler.jl` adds a method of each one for the structs of the compiler: move all that the fields at an address hold, and the size of a struct that can change.
function move_parts! end
function get_data_size end

# Move what the part of a value at `place` holds.
move_part!(::Type{<:Union{Number,Bool,Nothing}}, ::Ptr{UInt8}, ::Region, ::Region) = nothing
move_part!(::Type{T}, place::Ptr{UInt8}, old::Region, new::Region) where {T<:Value} = move_parts!(T, place, old, new)

move_part!(::Type{String}, place::Ptr{UInt8}, old::Region, new::Region) =
    move_object!(Returns(nothing), text -> 8 + unsafe_load(Ptr{Int}(text)) + 1, place, old, new)

move_part!(::Type{T}, place::Ptr{UInt8}, old::Region, new::Region) where {T<:Place} =
    move_object!(data -> move_parts!(T, data, old, new), Returns(get_data_size(T)), place, old, new)

function move_part!(::Type{Elements{T}}, place::Ptr{UInt8}, old::Region, new::Region) where {T}
    move_object!(Returns(24), place, old, new) do array
        count, size = unsafe_load(Ptr{Int}(array + 8)), get_size(T)
        elements = make_elements!(new, count, size)
        unsafe_copyto!(elements, read_address(array), count * size)
        write_array!(array, elements, count, count)
        foreach(index -> move_part!(T, elements + (index - 1) * size, old, new), 1:(T <: Union{Number,Bool} ? 0 : count))
    end
end

# The place before the data of an object that moved has the address of its copy. A value outside of the old region stays where it is.
function move_object!(move_content!::Function, get_object_size::Function, place::Ptr{UInt8}, old::Region, new::Region)
    source = read_address(place)
    old.start <= source < get_end(old) || return nothing
    target = read_address(source - HEADER_SIZE)
    if !(new.start <= target < get_end(new))
        size = get_object_size(source)
        target = make_object!(new, size)
        unsafe_copyto!(target, source, size)
        write_address!(source - HEADER_SIZE, target)
        move_content!(target)
    end
    write_address!(place, target)
    return nothing
end

"The region of the first value that has one, or `nothing`."
find_region(::Tuple{}) = nothing
find_region(values::Tuple) = first(values) isa Union{Place,Elements} ? get_region(first(values)) : find_region(Base.tail(values))

end
