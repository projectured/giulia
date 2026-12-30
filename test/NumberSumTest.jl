# The sum of numbers of each two types beside stock Julia. A sum of small whole numbers is an `Int` or a `UInt64`, and the first two numbers decide which one.

using Random: Xoshiro
load_helpers("LibraryCalls")

const NUMBER_TYPES = [Bool, Int8, Int16, Int32, Int64, UInt8, UInt16, UInt32, UInt64, Float32, Float64]

"The code of a random number of a type. Half of the numbers are the largest or the smallest one, so that a sum in a small type passes its limit."
function write_number(rng, type)
    type === Bool && return string(rand(rng, Bool))
    type <: AbstractFloat && return "$type($(rand(rng, -4000:4000) / 16))"
    number = rand(rng, Bool) ? rand(rng, (typemin(type), typemax(type))) : rand(rng, type)
    # The language reads the smallest `Int` only as a call.
    return number === typemin(Int64) ? "typemin(Int)" : type === UInt64 ? "reinterpret(UInt64, $(reinterpret(Int64, number) === typemin(Int64) ? "typemin(Int)" : reinterpret(Int64, number)))" : "$(type === Int64 ? "Int" : type)($(Int64(number)))"
end

"The sums of two numbers `a` and `b`: in a tuple, in a list, with a function, with an `init`, and from a rule."
const SUM_CALLS = ["sum((a, b))", "sum(Any[a, b])", "sum([a, a])", "sum([a, a]; init = b)", "sum(Any[a, b, a]; init = b)", "sum(value -> a, [b, b])", "sum(value -> a, [1, 2, 3]; init = b)", "sum(value for value in [a, a])",
                   "sum((value for value in [a, a]); init = b)", "sum((value for value in [a, a] if false); init = b)"]

const SUM_FUNCTIONS = """
    function describe_number(value)::String
        return string(typeof(value), " ", value, "; ")
    end

    function describe_open_sums(a::Any, b::Any)::String
        return string($(join(("describe_number($call)" for call in SUM_CALLS), ", ")))
    end

    function describe_all_sums(numbers::Vector{Any})::String
        return join([describe_open_sums(a, b) for a in numbers for b in numbers], "\\n")
    end

    function describe_known_sums(a::A, b::B)::String where {A, B}
        return string($(join(("describe_number($call)" for call in SUM_CALLS), ", ")))
    end
    """

"Sums that pass the limit of the type of their numbers, sums of a mix of types, and sums of no numbers."
const LIMIT_CALLS = ["sum((-5, UInt8(3)))", "sum(Int16[30000, 30000])", "sum(UInt16[60000, 60000])", "sum(Int8[100, 100])", "sum((UInt8(200), Int32(3)))", "sum(Int8[-3, 5]; init = UInt8(0))", "sum(Int8[100, 100]; init = Int8(0))",
                     "sum(UInt8[200, 100]; init = Int8(-1))", "sum(Int8[])", "sum(UInt16[])", "sum(Float32[])"]

# One program has all bodies, because each program with the library needs much memory.
@testset "a sum has the type and the value of stock Julia for each two types of numbers" begin
    rng = Xoshiro(308)
    # The compiler knows no type in the one function, which goes through each two numbers of a list. It makes a code of the other one for each two types.
    lists = ["Any[$(join((write_number(rng, type) for type in NUMBER_TYPES), ", "))]" for _ in 1:4]
    known = [join((write_number(rng, type) for type in rand(rng, NUMBER_TYPES, 2)), ", ") for _ in 1:6]
    bodies = [["return describe_all_sums($list)" for list in lists]; ["return describe_known_sums($numbers)" for numbers in known]; ["return describe_number($call)" for call in LIMIT_CALLS]]
    @test compare_bodies(CALL_LIBRARY * read_groups("generator.gl", "iterator.gl", "fold.gl"), SUM_FUNCTIONS, bodies) == []
end
