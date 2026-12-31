# The sum of numbers of each two types beside stock Julia. A sum of small whole numbers is an `Int` or a `UInt64`, and the first two numbers decide which one.
# And the other functions that make one value from a collection, such as `reduce`, also from a collection without items.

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

"Sums that pass the limit of the type of their numbers, sums of a mix of types, sums of no numbers, and sums of a range, which Julia takes from the ends of the range."
const LIMIT_CALLS = ["sum((-5, UInt8(3)))", "sum(Int16[30000, 30000])", "sum(UInt16[60000, 60000])", "sum(Int8[100, 100])", "sum((UInt8(200), Int32(3)))", "sum(Int8[-3, 5]; init = UInt8(0))", "sum(Int8[100, 100]; init = Int8(0))",
                     "sum(UInt8[200, 100]; init = Int8(-1))", "sum(Int8[])", "sum(UInt16[])", "sum(Float32[])",
                     "sum(0x64:0xff)", "sum(0x04:0x02)", "sum(0x07:0x07)", "sum(Int32(2147483646):Int32(2147483647))", "sum(x -> x, 0x02:0x04)", "sum(1:100)", "sum(-7:9)", "sum(4:2)", "sum(1:typemax(Int))", "sum(typemin(Int):(typemin(Int) + 7))", "sum((typemax(Int) - 4):typemax(Int))",
                     "sum(Int32(-9):Int32(40))", "sum(eachindex([5, 6, 7]))", "sum(1:3; init = 0.7)", "sum(x for x in 1:typemax(Int))", "sum((x for x in 1:3); init = 0.7)", "sum(x for x in Int32(4):Int32(2))", "sum(0x02:0x04; init = 0x01)", "sum(0x02:0x04; init = 1.5)", "sum(Any[0x02:0x04][1])", "sum(x for x in 0x02:0x04)",
                     "sum(x for x in 0x04:0x02)", "sum((x for x in 0x02:0x04); init = 0x01)", "sum((x for x in 0x04:0x02); init = 0x01)", "sum(x for x in 0x02:0x04 if x > 0x02)", "sum(x + 0x01 for x in 0x02:0x04)"]

# One program has all bodies, because each program with the library needs much memory.
@testset "a sum has the type and the value of stock Julia for each two types of numbers" begin
    rng = Xoshiro(308)
    # The compiler knows no type in the one function, which goes through each two numbers of a list. It makes a code of the other one for each two types.
    lists = ["Any[$(join((write_number(rng, type) for type in NUMBER_TYPES), ", "))]" for _ in 1:4]
    known = [join((write_number(rng, type) for type in rand(rng, NUMBER_TYPES, 2)), ", ") for _ in 1:6]
    bodies = [["return describe_all_sums($list)" for list in lists]; ["return describe_known_sums($numbers)" for numbers in known]; ["return describe_number($call)" for call in LIMIT_CALLS]]
    @test compare_bodies(CALL_LIBRARY * read_groups("generator.gl", "iterator.gl"), SUM_FUNCTIONS, bodies) == []
end

"The calls that make one value from a list, also from one without items, for which Julia knows the value of some calls."
const FOLD_CALLS = [
    ["mapreduce($change, $join, $type[])" for (change, join, type) in (("identity", "+", "Int"), ("identity", "max", "Int"), ("abs", "+", "Float64"), ("abs", "max", "Int"), ("abs2", "*", "Int"), ("abs2", "max", "Float64"), ("x -> x", "+", "Int"))];
    ["foldl($join, $type[])" for (join, type) in (("+", "Int"), ("+", "Bool"), ("+", "UInt8"), ("*", "Float64"), ("*", "Char"), ("*", "String"), ("&", "Bool"), ("|", "Bool"), ("max", "Int"), ("(a, b) -> a", "Int"))]; "foldr(+, Bool[])"; "reduce(*, Char[])";
    ["foldl(-, items)", "foldr(-, items)", "foldr(-, Int[]; init = 4)", "foldl(+, ())", "mapreduce(x -> x * 2, *, (1, 2, 3))", "mapreduce(x -> string(x), *, items)", "mapreduce(abs, max, items; init = 1.5)",
     "mapreduce(x -> x / 3, +, 1:3000)", "mapreduce(x -> x, (a, b) -> a, ())", "extrema([2.5, 0.0 / 0.0, 1.0])", "extrema((3, 1.5))", "extrema((a = 4, b = -1))", "extrema([0.0, -0.0])", "extrema(Int[])",
     "extrema(x -> x * 0.5, (1, 2, -9))", "extrema(abs, Int[])"]]

"Folds of a collection without items, or of items without an order. Many of them throw. The type of the exception is that of Julia, and a `catch` takes it."
const FAILED_FOLDS = [["$start$type[])" for start in ("reduce(+, ", "foldl(+, ", "foldr(*, ", "mapreduce(identity, +, ", "mapreduce(abs2, max, ") for type in ("Any", "String", "Plain")];
                      "mapreduce(x -> x, +, Any[])"; "reduce(max, Any[])"; "extrema(Any[])"; "extrema(abs, Any[])"; "extrema([Plain(1), Plain(2)])"; "extrema(Any[1, \"a\"])";
                      ["mapreduce(abs, *, $items)" for items in ("String[]", "Bool[]", "()", "Set{Int}()")]; ["sum(abs, $items)" for items in ("Char[]", "()", "Set{Int8}()", "values(Dict{Int,Float64}())")];
                      ["reduce(+, $items)" for items in ("Set{Bool}()", "Set{String}()", "values(Dict{Int,Float64}())", "\"\"")]; "reduce(*, \"\")"; "foldl(&, values(Dict{Int,Bool}()))"; "mapreduce(abs2, max, Set{Int}())"]

@testset "a collection becomes one value, also without items" begin
    @test compare_bodies(CALL_LIBRARY * read_groups("fold.gl"), "", ["items = [1, 2, 3]\nresult = $call\nreturn string(result, \" \", typeof(result), items)" for call in FOLD_CALLS]) == []
    @test compare_bodies(CALL_LIBRARY * read_groups("fold.gl"), "struct Plain\n    x::Int\nend\n", ["try\n    return string($call)\ncatch exception\n    return string(typeof(exception))\nend" for call in FAILED_FOLDS]) == []
end
