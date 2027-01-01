# The sum and the sign of numbers of each two types, and the operator `~`, beside stock Julia. A sum of small whole numbers is an `Int` or a `UInt64`, and the first two numbers decide which one.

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

"The size and the sign of `a`, also with the sign of `b`."
const SIGN_CALLS = ["abs(a)", "abs2(a)", "sign(a)", "signbit(a)", "copysign(a, b)", "flipsign(a, b)"]

const NUMBER_FUNCTIONS = """
    function describe_number(value)::String
        return string(typeof(value), " ", value, "; ")
    end

    function describe_open_numbers(a::Any, b::Any)::String
        return string($(join(("describe_number($call)" for call in [SUM_CALLS; SIGN_CALLS]), ", ")))
    end

    function describe_all_numbers(numbers::Vector{Any})::String
        return join([describe_open_numbers(a, b) for a in numbers for b in numbers], "\\n")
    end

    function describe_known_numbers(a::A, b::B)::String where {A, B}
        return string($(join(("describe_number($call)" for call in [SUM_CALLS; SIGN_CALLS]), ", ")))
    end
    """

"The bits that two whole numbers do not have, signs of a zero and of the smallest number of a type, sums that pass the limit of the type of their numbers, sums of a mix of types, sums of no numbers, and sums of a range, which Julia takes from the ends of the range."
const LIMIT_CALLS = ["nand(0x0f, Int8(-3))", "nor(true, false)", "0x0f ⊼ 0x35", "true ⊽ 5", "typemin(Int) ⊼ -1", "Int32(7) ⊽ 0x0003", "nand(true, true)", "map(x -> x ⊼ 0x03, Any[0x0f, true, 9])[1]", "map(⊽, [1, 2], [4, 8])[2]",
                     "abs(typemin(Int8))", "abs(-0.0f0)", "sign(-0.0f0)", "signbit(-0.0f0)", "copysign(0.0f0, -0.0)", "flipsign(typemin(Int16), -1)", "sum((-5, UInt8(3)))", "sum(Int16[30000, 30000])", "sum(UInt16[60000, 60000])", "sum(Int8[100, 100])", "sum((UInt8(200), Int32(3)))", "sum(Int8[-3, 5]; init = UInt8(0))", "sum(Int8[100, 100]; init = Int8(0))",
                     "sum(UInt8[200, 100]; init = Int8(-1))", "sum(Int8[])", "sum(UInt16[])", "sum(Float32[])",
                     "sum(0x64:0xff)", "sum(0x04:0x02)", "sum(0x07:0x07)", "sum(Int32(2147483646):Int32(2147483647))", "sum(x -> x, 0x02:0x04)", "sum(1:100)", "sum(-7:9)", "sum(4:2)", "sum(1:typemax(Int))", "sum(typemin(Int):(typemin(Int) + 7))", "sum((typemax(Int) - 4):typemax(Int))",
                     "sum(Int32(-9):Int32(40))", "sum(eachindex([5, 6, 7]))", "sum(1:3; init = 0.7)", "sum(x for x in 1:typemax(Int))", "sum((x for x in 1:3); init = 0.7)", "sum(x for x in Int32(4):Int32(2))", "sum(0x02:0x04; init = 0x01)", "sum(0x02:0x04; init = 1.5)", "sum(Any[0x02:0x04][1])", "sum(x for x in 0x02:0x04)",
                     "sum(x for x in 0x04:0x02)", "sum((x for x in 0x02:0x04); init = 0x01)", "sum((x for x in 0x04:0x02); init = 0x01)", "sum(x for x in 0x02:0x04 if x > 0x02)", "sum(x + 0x01 for x in 0x02:0x04)"]

# One program has all bodies, because each program with the library needs much memory.
@testset "a sum and the sign of a number have the type and the value of stock Julia for each two types of numbers" begin
    rng = Xoshiro(308)
    # The compiler knows no type in the one function, which goes through each two numbers of a list. It makes a code of the other one for each two types.
    lists = ["Any[$(join((write_number(rng, type) for type in NUMBER_TYPES), ", "))]" for _ in 1:4]
    known = [join((write_number(rng, type) for type in rand(rng, NUMBER_TYPES, 2)), ", ") for _ in 1:6]
    bodies = [["return describe_all_numbers($list)" for list in lists]; ["return describe_known_numbers($numbers)" for numbers in known]; ["return describe_number($call)" for call in LIMIT_CALLS]]
    @test compare_bodies(CALL_LIBRARY * read_groups("generator.gl", "iterator.gl"), NUMBER_FUNCTIONS, bodies) == []
end

"The programs of the operator `~`: an own method, a method for the operator itself as `getindex` of a package has it, and the number behind a type that only the run knows."
const BIT_FUNCTIONS = """
    mutable struct Mask
        bits::Int
    end
    struct Items
        values::Vector{Int}
    end
    function Base.:(~)(mask::Mask)::Mask
        return Mask(~mask.bits)
    end
    Base.getindex(items::Items, ::typeof(~), name) = string("deep ", name, " ", length(items.values))
    Base.getindex(items::Items, ::typeof(~), name, value) = select_deep(items, ~, name, value)
    Base.getindex(items::Items, ::Colon, name) = string("flat ", name)
    select_deep(items, ::typeof(~), name::Symbol, value) = string("deep ", name, " ", value)
    select(kind::Union{typeof(~),Colon}, value) = string(kind === (~), " ", value)
    call_with(change, value) = change(value)
    hold(value::Any) = Any[value][1]
    describe_value(value)::String = string(typeof(value), " ", value)
    function catch_error(value::Any)::String
        try
            return describe_value(~value)
        catch exception
            return string(startswith(sprint(showerror, exception), "MethodError: no method matching ~(::"), " ", exception.args)
        end
    end
    """

const BIT_CALLS = ["~missing", "~hold(missing)", "(~Mask(3)).bits", "(~hold(Mask(3))).bits", "12 & ~4", "~4 & 12 | 1", "~~7", "-~7", "~-7", "~2 + 1", "~2^2", "!~true", "typeof(~)", "string(~)", "(~) === (~)", "(~)(3)",
                   "map(~, [1, 2])", "map(~, hold([1, 2]))", "call_with(~, 0x01)", "call_with(hold(~), 0x01)", "hold(~) isa Function", "(~) isa typeof(~)", "[~x for x in 1:3]", "Any[~, 1][1](4)",
                   "Items([1])[~, :name]", "hold(Items([1]))[~, :name]", "Items([1, 2])[~, :name, 3]", "Items([1])[:, :name]", "Items([1])[hold(~), :name]", "hold(Items([1]))[hold(:), hold(2)]",
                   "select(~, 2)", "select(:, 2)", "catch_error(hold(\"a\"))", "catch_error(hold(1.5))"]

@testset "the operator `~` changes the bits of a whole number, and is a function with a type" begin
    rng = Xoshiro(14)
    numbers = [write_number(rng, type) for type in NUMBER_TYPES if type <: Integer for _ in 1:4]
    bodies = ["return describe_value($call)" for call in [["~" * number for number in numbers]; ["~hold($number)" for number in numbers]; BIT_CALLS]]
    @test compare_bodies(CALL_LIBRARY * read_groups("missing.gl"), BIT_FUNCTIONS, bodies) == []
    message = only(find_errors(ask_about("f(x::Int) = ~x")))[3]
    @test message == "there is no method ~(Int); `~x` needs a method of the program, such as `function Base.:(~)(x::Int)`, which the library has for whole numbers and `missing`"
    @test_throws "a method of `Base.:(~)` has one argument, as the operator" ask_about("struct Mask\n    bits::Int\nend\nBase.:(~)(a::Mask, b::Mask) = a")
end
