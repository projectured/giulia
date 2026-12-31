# `x % T` and `rem(x, T)` with a type of whole numbers, which give the low bits of a whole number or of a character. Stock Julia runs the same program.

using Random: Xoshiro

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const LOW_BITS = """
    abstract type Shape end
    struct Level
        height::Int
    end
    struct Grade
        height::Int
    end
    function Base.rem(number::Int, level::Level)::Level
        return Level(number * level.height)
    end
    function open_value(value)::Any
        return value
    end
    function try_call(action::F)::String where {F}
        try
            value = action()
            return string(typeof(value), value)
        catch exception
            return string(typeof(exception))
        end
    end
    function take_bits(::Type{T}, number::N)::T where {T, N}
        return number % T
    end
    function describe_bits(::Type{T}, number::N)::String where {T, N}
        parts = String[string(typeof(number % T), number % T), string(rem(number, T)), string(take_bits(T, number)), string(open_value(number) % T), string(typeof(open_value(number) % T))]
        push!(parts, string(open_value(number) % open_value(T)))
        return join(parts, "|")
    end
    # The low bits of each number of a list, as a loop of a hash has them.
    function sum_bits(numbers::Vector{T})::UInt8 where {T}
        sum = 0x00
        for number in numbers
            sum = xor(sum * 0x1f, number % UInt8)
        end
        return sum
    end
    """

const WHOLE_TYPES = ["Int", "Int32", "Int16", "Int8", "UInt64", "UInt32", "UInt16", "UInt8", "Bool"]
const CHARACTERS = ["'a'", "Char(0)", "'é'", "'€'", "'\\U1f600'"]

"A number of a type: one at the ends of its range, a small one, or each one."
function draw_number(random, type)
    type == "Bool" && return rand(random, ("true", "false"))
    bits = Dict("Int" => 64, "UInt64" => 64)
    size = get(bits, type, parse(Int, something(match(r"\d+", type), (; match = "64")).match))
    is_signed = !startswith(type, "U")
    lowest, highest = is_signed ? (-(big(1) << (size - 1)), (big(1) << (size - 1)) - 1) : (big(0), (big(1) << size) - 1)
    number = rand(random, (lowest, lowest + 1, highest, highest - 1, clamp(big(rand(random, -3:300)), lowest, highest), rand(random, lowest:highest)))
    number == typemin(Int) && return "typemin(Int)"
    return is_signed ? "$type($number)" : "$type(0x$(string(number; base = 16, pad = 16)))"
end

@testset "`x % T` gives the low bits of a number as stock Julia" begin
    random = Xoshiro(41)
    known = ["return describe_bits($to, $(draw_number(random, from)))" for from in WHOLE_TYPES for to in WHOLE_TYPES for _ in 1:3]
    characters = ["return describe_bits($to, $character)" for character in CHARACTERS for to in WHOLE_TYPES]
    # Julia throws an error for each of these: the text after a broken character, a float, a value that is no number, and a type that is no whole number.
    refused = [["return try_call(() -> open_value($value) % open_value($type))" for value in ["1.5", "2.0f0", "NaN", "nothing", "\"a\"", "[1]", ":a", "Level(1)"] for type in ["UInt8", "Bool", "Int"]];
               ["return try_call(() -> open_value($value) % open_value($type))" for value in ["1", "'a'", "true"] for type in ["Float64", "Float32", "Char", "String", "Number", "Any", "Shape", "Grade", "Vector{Int}"]];
               ["return try_call(() -> \"\\xff\"[1] % $type)" for type in WHOLE_TYPES]; "return try_call(() -> open_value(\"\\xff\"[1]) % UInt8)"]
    others = ["return string(5 % Level(2), open_value(5) % Level(2), open_value(5) % open_value(Level(2)))", "return string(sum_bits([300, -1, typemin(Int), 77]), sum_bits(UInt32[4000000000, 1]))",
              "return string(sum_bits(['a', '€']))", "return string((300 % UInt8) + 1, 7 % 4, open_value(7) % open_value(4), 7.5 % 2)"]
    @testset "program $number" for (number, bodies) in enumerate((known, [characters; refused; others]))
        @test compare_bodies(CALL_LIBRARY, LOW_BITS, bodies) == []
        GC.gc()
    end
end
