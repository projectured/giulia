# Methods that take an address of C with a type parameter, such as `f(address::Ptr{T}) where {T}`. Stock Julia runs the same calls.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const ADDRESS_METHODS = """
    describe(address::Ptr{T}) where {T} = string("an address of ", T)
    describe(value) = "another value"
    describe_deep(address::Ptr{Ptr{T}}) where {T} = string("an address of an address of ", T)
    describe_deep(address::Ptr{UInt8}) = "an address of bytes"
    describe_deep(address::Ptr{T}) where {T<:Integer} = string("an address of numbers ", T)
    describe_deep(address::Ptr{T}) where {T} = string("an address to ", T)
    describe_two(one::Ptr{T}, two::Ptr{T}) where {T} = string("two of ", T)
    describe_two(one::Ptr{T}, two::Ptr{S}) where {T, S} = string(T, " and ", S)
    describe_list(list::Vector{Ptr{T}}) where {T} = string(length(list), " of ", T)
    get_item(address::Ptr{T}, item::T) where {T} = item
    get_item(address, item) = "no item"
    hide(value)::Any = value
    """

const ADDRESSES = ["Ptr{UInt8}(C_NULL)", "Ptr{Int32}(C_NULL)", "C_NULL", "Ptr{Ptr{UInt8}}(C_NULL)", "Ptr{Ptr{Int}}(C_NULL)"]

"Calls whose types the check knows, and calls of an open value that is no address."
const KNOWN_CALLS = [["$name($address)" for name in ("describe", "describe_deep") for address in ADDRESSES]; ["describe_two($one, $two)" for one in ADDRESSES[1:3] for two in ADDRESSES[1:3]];
                     ["string(typeof(hide($address)), hide($address) isa Ptr{UInt8})" for address in ADDRESSES]; ["describe($value)" for value in ("3", "\"a\"", "hide(3)", "hide(\"a\")", "hide(nothing)")];
                     "describe_list(Ptr{UInt8}[C_NULL])"; "describe_list(Ptr{Int32}[C_NULL])"; "string(get_item(Ptr{UInt8}(C_NULL), 0x01))"; "string(get_item(Ptr{UInt8}(C_NULL), 1))"]

"The run process does not know the target of an open address, so each of these calls stops there."
const OPEN_BODIES = ["return $name(hide($address))" for name in ("describe", "describe_deep") for address in ADDRESSES[1:3]]

@testset "a method with a type parameter takes an address, and only an open address stops the run" begin
    known_bodies = ["return join([$(join(part, ", "))], \"\\n\")" for part in Iterators.partition(KNOWN_CALLS, 10)]
    differences = compare_bodies(CALL_LIBRARY, ADDRESS_METHODS, [known_bodies; OPEN_BODIES])
    @test sort!(first.(differences)) == sort!(repeat(OPEN_BODIES, 2))
    @test filter(stop -> !startswith(last(last(stop)), "a call that selects a method with type parameters by the type of an address"), differences) == []
end
