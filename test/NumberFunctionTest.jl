# The functions `digits`, `nextfloat`, `prevfloat` and `signed` of a number, `isprimitivetype` of a type, and `circshift`, `permute!` and `isdisjoint` of collections. Stock Julia runs the same program with its own functions.

using Random: Xoshiro

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

"The definitions of the group of the matrices that `permute!` needs. The whole group costs more than the limit of this file."
const MOVE_LIBRARY = join(filter(contains(r"^(struct DimensionMismatch|function (Base\.showerror|permute!))"m), split(read_library_group("matrix.gl"), r"\n\n(?=\S)")), "\n\n")

const NUMBER_FUNCTIONS = """
    struct Pixel
        color::UInt8
    end
    abstract type Shape end
    function open_value(value)::Any
        return value
    end
    function try_call(action::F)::String where {F}
        try
            value = action()
            return string(typeof(value), value)
        catch exception
            return sprint(showerror, exception)
        end
    end
    function describe_digits(number::N)::String where {N}
        parts = String[try_call(() -> digits(number)), try_call(() -> digits(open_value(number); base = 3, pad = 4))]
        for base in [2, 3, 10, 16, 200, 9223372036854775807, -2, -3, -10, 0, 1, -1, typemin(Int)]
            for pad in [-1, 0, 5, 70]
                push!(parts, try_call(() -> digits(number; base, pad)))
            end
        end
        return join(parts, "|")
    end
    function describe_digits_of_type(::Type{T}, number::N)::String where {T, N}
        parts = String[try_call(() -> digits(T, number))]
        for base in [2, 3, 10, 128, 129, 256, 257, 32768, 32769, 65536, 65537, 2147483648, 2147483649, 4294967296, 4294967297, 9223372036854775807, -2, -3, -128, -129, 0]
            for pad in [1, 5]
                push!(parts, try_call(() -> digits(T, number; base, pad)))
            end
        end
        return join(parts, "|")
    end
    # `repr` shows the sign of a zero, and each different float has another text.
    function describe_floats(number::N)::String where {N}
        parts = String[repr(nextfloat(number)), repr(prevfloat(number)), repr(nextfloat(open_value(number))), repr(prevfloat(open_value(number), 2))]
        for count in [0, 1, -1, 2, 5, -5, 1000, -1000, 2139095040, 2139095041, 4278190080, -4278190081, 9218868437227405311, 9218868437227405312, -9218868437227405313, typemax(Int), typemin(Int)]
            push!(parts, repr(nextfloat(number, count)))
            push!(parts, repr(prevfloat(number, count)))
        end
        return join(parts, "|")
    end
    function describe_shifts(items::A)::String where {A}
        parts = String[]
        for count in [0, 1, 2, -1, -2, 7, -7, 100, typemax(Int), typemin(Int)]
            push!(parts, try_call(() -> circshift(items, count)))
        end
        push!(parts, try_call(() -> circshift(open_value(items), 3)))
        moved = circshift(items, 0)
        return string(join(parts, "|"), moved === items)
    end
    # The list after the call shows that a wrong place throws before an item moves.
    function describe_moves(items::A, places::P)::String where {A, P}
        parts = [try_call(() -> permute!(items, places) === items), repr(items), try_call(() -> repr(permute!(open_value(items), open_value(places)))), repr(items)]
        return join(parts, "|")
    end
    function describe_common(first::A, second::B)::String where {A, B}
        return string(isdisjoint(first, second), isdisjoint(second, first), isdisjoint(open_value(first), open_value(second)))
    end
    """

const WHOLE_NUMBERS = ["0", "1", "7", "10", "123", "-1", "-123", "255", "1000000", "typemax(Int)", "typemin(Int)", "typemin(Int) + 1", "Int8(-128)", "Int16(300)", "Int32(-7)", "true", "false", "UInt8(200)", "UInt16(65535)",
                       "UInt32(4000000000)", "0xffffffffffffffff", "0x8000000000000000", "0x7fffffffffffffff", "0x0000000000000005"]
const DIGIT_NUMBERS = ["-123", "70000", "0xffffffffffffffff"]
const FLOATS = ["0.0", "-0.0", "1.0", "-1.0", "0.1", "5.0e-324", "-5.0e-324", "1.0e-323", "2.2250738585072014e-308", "1.7976931348623157e308", "-1.7976931348623157e308", "Inf", "-Inf", "NaN",
                "0.0f0", "-0.0f0", "1.5f0", "-1.5f0", "1.0f-45", "-1.0f-45", "3.4028235f38", "Inf32", "-Inf32", "NaN32"]
const WHOLE_TYPES = ["Int", "Int32", "Int16", "Int8", "UInt64", "UInt32", "UInt16", "UInt8", "Bool"]
const OTHER_TYPES = ["Float64", "Float32", "Char", "String", "Symbol", "Nothing", "Any", "Integer", "Number", "Union{Int,Nothing}", "Vector{Int}", "Vector", "AbstractVector{Int}", "Tuple{Int,Int}", "Tuple", "Pixel", "Shape", "Ptr{Int}",
                     "Ptr{Cvoid}", "typeof(open_value)", "Function", "Set{Int}", "3", "nothing", "\"Int\""]
const SHIFTED = ["[1, 2, 3, 4, 5]", "Int[]", "[\"a\"]", "Any[1, \"b\", nothing]", "2:9", "3:2", "10:-3:1", "view([1, 2, 3, 4], 2:4)", "[1.5, 2.5]"]
const MOVES = ["[1, 2, 3, 4], [4, 1, 3, 2]", "[1, 2, 3], [1, 1, 1]", "[1, 2, 3], [2]", "[1, 2, 3], [2, 1]", "[1, 2, 3], [1, 2, 4]", "[1, 2, 3], [0, 1, 2]", "[1, 2], [2, 1, 1]", "[1, 2, 3], Int[]", "Int[], Int[]", "Int[], [1]", "[7], [1]",
               "Any[1, \"b\", nothing], [3, 1, 2]", "[\"a\", \"b\", \"c\"], 3:-1:1", "view([1, 2, 3, 4], 2:4), [3, 1, 2]"]

"A list, a tuple, a range or a set. The numbers are small, so many of them stand in two collections. A list with 70 and more items becomes a set in both systems."
function draw_collection(random)
    numbers = rand(random, ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "1.0", "-0.0", "0.0", "2.5", "NaN", "true"], rand(random, (0, 1, 2, 3, 6)))
    list = isempty(numbers) ? "Int[]" : "[$(join(numbers, ", "))]"
    first_number = rand(random, -20:20)
    return rand(random, [list, "($(join(numbers, ", "))$(length(numbers) == 1 ? "," : ""))", "Any[$(join(numbers, ", "))]", "Set($list)", "$first_number:$(first_number + rand(random, 0:9))",
                         "$first_number:$(rand(random, (2, -3))):$(first_number + rand(random, -9:9))", "collect($first_number:$(first_number + 80))", "[1 => 2, 2 => 3]", "view([1, 2, 3], 2:3)"])
end

# Collections of other items. The pairs of a dictionary stand beside pairs, and the characters of a text beside characters.
const OTHER_COLLECTIONS = [("\"ab€\"", "['a', '€']"), ("\"ab€\"", "\"cd\""), ("\"\"", "\"cd\""), ("Set(['x'])", "\"wxy\""), ("Dict(1 => 2)", "[1 => 2, 2 => 3]"), ("Dict(1 => 2)", "Dict(1 => 3)"),
                           ("Dict(1 => 2, 3 => 4)", "Set([3 => 4])"), ("[\"a\", \"b\"]", "(\"c\", :a)"), ("(:a, nothing)", "Any[nothing]")]

@testset "the small functions of numbers, types and collections give the results of stock Julia" begin
    random = Xoshiro(340)
    numbers = [["return describe_digits($number)" for number in WHOLE_NUMBERS]; ["return describe_digits_of_type($type, $number)" for type in WHOLE_TYPES for number in DIGIT_NUMBERS]]
    others = [["return describe_floats($number)" for number in FLOATS]; ["return describe_shifts($items)" for items in SHIFTED];
              ["return string(typeof(signed($number)), signed($number), typeof(signed(open_value($number))))" for number in WHOLE_NUMBERS]; ["return string(signed($type), signed(open_value($type)))" for type in WHOLE_TYPES];
              ["return string(isprimitivetype($type), isprimitivetype(open_value($type)))" for type in [WHOLE_TYPES; OTHER_TYPES]]]
    collections = ["return describe_common($(draw_collection(random)), $(draw_collection(random)))" for _ in 1:24]
    append!(collections, ["return describe_common($first, $second)" for (first, second) in OTHER_COLLECTIONS])
    append!(collections, ["return describe_moves($values)" for values in MOVES])
    # Three programs, because one with all of them needs more memory than a test file can have.
    @testset "program $number" for (number, bodies) in enumerate((numbers, others, collections))
        @test compare_bodies("$CALL_LIBRARY\n$MOVE_LIBRARY", NUMBER_FUNCTIONS, bodies) == []
        GC.gc()
    end
end
