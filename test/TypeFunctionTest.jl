# The functions of the library that take a type: `typemax`, `typemin`, `bitcast`, `zero`, `ceil(Int, x)`, `floor(Int, x)`, `eltype`, `keytype`, `valtype`, `ndims`, `sizeof`, `one`, `float`, `bswap` and `unsigned`, and those whose result has a type that
# the arguments decide: `oftype` and `prod`. The program calls each one with a type of the text and with a type that only the run knows, and stock Julia runs the same program with its own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const TYPE_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "order.gl", "number.gl", "list.gl", "array.gl", "function.gl", "text.gl", "character.gl", "type.gl"]), "\n")

const TYPE_PROGRAM = """
    abstract type Shape end
    struct Dot <: Shape
        x::Int
    end
    struct Box{T}
        value::T
    end
    struct Track{T} <: AbstractVector{T}
        values::Vector{T}
    end
    function size(items::Track{T}) where {T}
        return (length(items.values),)
    end
    function Base.getindex(items::Track{T}, place::Int)::T where {T}
        return items.values[place]
    end
    struct Total{T}
        values::Vector{T}
    end
    function add_all(total::Total{T})::T where {T}
        sum = zero(T)
        for value in total.values
            sum = sum + value
        end
        return sum
    end
    function open_value(value)::Any
        return value
    end
    function try_call(call::F)::String where {F}
        try
            return string(call())
        catch exception
            return string("throws ", nameof(typeof(exception)))
        end
    end

    function run_limits(text::String)
        parts = String[string(typemax(Int), " ", typemin(Int), " ", typemax(Int32), " ", typemin(Int32), " ", typemax(Float64), " ", typemin(Float64))]
        push!(parts, string(typemax(Int32) isa Int32, typemin(Int32) isa Int32, typemax(Int) >> 1, " ", typemin(Int) ÷ 4, " ", Int(typemax(Int32)), " ", ncodeunits(text) == typemax(Int)))
        for type in Any[Int, Int32, Float64]
            append!(parts, [string(typemax(type)), string(typemin(type)), string(typeof(typemax(type)), typeof(typemin(type)))])
        end
        append!(parts, [try_call(() -> typemax(open_value(String))), try_call(() -> typemin(open_value(Dot))), try_call(() -> typemax(open_value(nothing)))])
        return join_texts(parts, "; ")
    end
    function run_zeros(text::String)
        parts = String[string(zero(Int), " ", zero(Float64), " ", zero(3), " ", zero(2.5), " ", zero(-0.0), " ", zero(Float64) isa Float64)]
        push!(parts, string(add_all(Total([1, 2, ncodeunits(text)])), " ", add_all(Total([0.5, 1.5])), " ", add_all(Total(Float64[])), " ", add_all(Total(Int[]))))
        for value in Any[3, 2.5]
            push!(parts, string(zero(value), " ", typeof(zero(value)), " ", zero(typeof(value))))
        end
        append!(parts, [try_call(() -> zero(open_value("a"))), try_call(() -> zero(open_value(String)))])
        return join_texts(parts, "; ")
    end
    function run_rounds(text::String)
        parts = String[]
        for number in [0.0, -0.0, 0.2, -0.2, 2.5, -2.5, 3.0, 254.5, 1.0e15 + 0.5, -9.223372036854776e18]
            append!(parts, [string(ceil(Int, number), " ", floor(Int, number), " ", ceil(Int, open_value(number)), " ", floor(open_value(Int), number), " ", floor(open_value(Int), open_value(number)))])
            push!(parts, string(typeof(ceil(Int, open_value(number)))))
        end
        for number in [1.0e30, 0.0 / 0.0, 1.0 / 0.0, 9.223372036854776e18]
            append!(parts, [try_call(() -> ceil(Int, number)), try_call(() -> floor(Int, open_value(number)))])
        end
        push!(parts, string(ceil(Int, 5), floor(Int, 7), ceil(Int, open_value(5)), " ", ceil(Int, round(2.0000001; digits = 6)), ceil(Int, round(open_value(2.25); digits = 6))))
        return join_texts(parts, "; ")
    end
    function run_elements(text::String)
        parts = String[string(eltype([1, 2]), eltype(["a"]), eltype(Any[]), eltype(Track([1.5])), eltype("ab"), eltype(3), eltype(2.5), eltype(Dot(1)), eltype(Box(1)))]
        push!(parts, string(eltype(Vector{Int}), eltype(Vector{Vector{String}}), eltype(Track{Dot}), eltype(String), eltype(Int), eltype(Dot), eltype(Shape), eltype(Box{Int}), eltype(Any), eltype(AbstractVector{Dot})))
        push!(parts, string(eltype([1]) === Int, eltype(["a"]) === Int))
        words = Set(["a", text])
        sizes = Dict("a" => 1)
        push!(parts, string(eltype(words), eltype(Set{Int}()), eltype(sizes), eltype(IdDict{Any,Int}()), eltype(keys(sizes)), eltype(values(sizes)), eltype(Ref(2.5))))
        push!(parts, string(eltype(Set{Int}), eltype(IdSet{Any}), eltype(AbstractSet{Dot}), eltype(Dict{String,Int}), eltype(AbstractDict{Symbol,Any}), eltype(Ref{Int}), eltype(AbstractString)))
        for type in Any[Set{Int}, IdSet{Any}, Dict{String,Int}, IdDict{Any,String}, typeof(keys(sizes)), typeof(values(sizes)), Ref{Int}, AbstractString]
            push!(parts, string(eltype(type), " ", eltype(type) isa DataType))
        end
        for value in Any[words, sizes, IdDict{Any,Any}(), keys(sizes), values(sizes), Ref("a")]
            push!(parts, string(eltype(value)))
        end
        for type in Any[Vector{Int}, Vector{Any}, Vector{Shape}, Track{String}, String, Int, Float64, Dot, Shape, Box{Int}, Any, Nothing, Symbol, Char, Bool]
            push!(parts, string(eltype(type), " ", eltype(type) isa DataType))
        end
        for value in Any[[1], Any[1], Shape[Dot(1)], Track(["a"]), "ab", 3, 2.5, Dot(1), Box(1), nothing, :a, 'c', true]
            push!(parts, string(eltype(value)))
        end
        return join_texts(parts, "; ")
    end
    """

"The text for stock Julia, where a method of a function of `Base` names the module."
write_for_julia(text) = replace(text, "function size(" => "function Base.size(")

@testset "the functions that take a type give the results of stock Julia" begin
    calls = ["run_limits" => "", "run_zeros" => "abc", "run_rounds" => "", "run_elements" => ""]
    for is_direct in (false, true)
        @test find_differences(compile_program(string(TYPE_LIBRARY, TEXT_FUNCTIONS, TYPE_PROGRAM); is_direct), write_for_julia(TEXT_FUNCTIONS * TYPE_PROGRAM), calls) == []
    end
end

const VALUE_PROGRAM = """
    function open_value(value)::Any
        return value
    end
    function describe_value(value)::String
        return string(value, " ", typeof(value), "; ")
    end
    struct Row{T} <: AbstractVector{T}
        values::Vector{T}
    end
    function size(row::Row{T}) where {T}
        return (length(row.values),)
    end
    function Base.getindex(row::Row{T}, place::Int)::T where {T}
        return row.values[place]
    end
    primitive type Mark 16 end
    """

"Each call with its argument as it stands, and with one that only the run knows."
write_both_calls(name, arguments) = ["$name($argument)" for value in arguments for argument in (value, "open_value($value)")]
"Bodies with 12 calls each. A call of them throws nothing."
write_bodies(calls) = [string("result = \"\"\n", join("result = string(result, describe_value($call))\n" for call in part), "return result") for part in Iterators.partition(calls, 12)]

const KEYED_VALUES = ["Dict(\"a\" => 1.5)", "IdDict{Any,Int}()", "[1, 2]", "Any[1]", "Row([\"a\"])", "2:3", "Dict{String,Float64}", "IdDict{Any,Int}", "Vector{Any}", "Row{String}", "AbstractVector{Bool}"]
const DIMENSION_VALUES = ["[1]", "Row([1.5])", "1:0", "3", "2.5", "true", "UInt8(3)", "'c'", "Vector{Int}", "Row{Int}", "AbstractMatrix{Bool}", "Int", "Real", "Char"]
const WHOLE_TYPES = ["Int8", "Int16", "Int32", "Int", "UInt8", "UInt16", "UInt32", "UInt64"]
const WHOLE_NUMBERS = [[string(type, "(", number, ")") for type in WHOLE_TYPES for number in (0, 1, 100)]; "Int8(-128)"; "Int16(-32768)"; "Int32(-2147483648)"; "typemin(Int)"; "typemax(Int)"; "true"; "false"]
const GENERAL_TYPES = ["Number", "Real", "Integer", "Signed", "Unsigned", "AbstractFloat"]
const FLOAT_VALUES = ["2.5", "-0.0", "0.0 / 0.0", "Float32(1.5)", "Float64", "Float32", "Bool"]
const FACTOR_LISTS = ["Int[]", "Int32[]", "UInt8[]", "Bool[]", "[7]", "Int32[7]", "UInt8[7]", "Int8[-7]", "UInt16[9]", "[true]", "[2, 3, -4]", "Int8[100, 100, -100]", "Int16[30000, 30000]", "Int32[2000000000, 2, 3]", "UInt8[200, 200]",
                      "UInt32[4000000000, 4000000000, 3]", "[true, true]", "[true, false]", "[4611686018427387904, 2, 3]", "collect(1:30)", "1:12", "Row([5, 6])", "fill(3, 2000)", "(4,)", "(UInt8(4),)", "(true,)", "(2, 3)", "(-2, UInt8(3))", "(UInt8(200), Int32(3))",
                      "(Int32(2000000000), Int32(4))", "(true, Int8(100), Int8(100))", "(true, true)", "(1.5, 2, true)", "(2, 1.5)", "()"]
# Three factors for each pair of types: the first product has one of each type, and the second one has the result of the first one.
const FACTOR_PAIRS = ["($first, $second, $second)" for first in ["$type(100)" for type in WHOLE_TYPES] ∪ ["true", "Float32(1.5)", "2.5"] for second in ["$type(101)" for type in WHOLE_TYPES] ∪ ["false", "Float32(0.5)", "-3.25"]]
const LIMITED_TYPES = [WHOLE_TYPES; "Bool"; "Char"; "Float32"; "Float64"]
# `Base.bitcast` of Julia, which takes the exact type of a value.
const BIT_CALLS = ["bitcast(UInt32, 'a')", "bitcast(Char, 0xc3a90000)", "bitcast(Char, 0xffffffff)", "bitcast(UInt64, 1.5)", "bitcast(Float32, Int32(5))", "bitcast(Int8, 0xff)", "bitcast(Mark, 0x0005)", "bitcast(Int16, bitcast(Mark, 0xffff))",
                   "bitcast(UInt32, typemax(Char))", "typemax(Char) == typemin(Char)", "typemax(Char) > '\\U10ffff'", "bitcast(Mark, 0x0005) === bitcast(Mark, Int16(5))"]
const VALUE_CALLS = [BIT_CALLS; write_both_calls("typemax", LIMITED_TYPES); write_both_calls("typemin", LIMITED_TYPES); write_both_calls("keytype", KEYED_VALUES); write_both_calls("valtype", KEYED_VALUES); write_both_calls("ndims", DIMENSION_VALUES); write_both_calls("sizeof", [WHOLE_TYPES; "Bool"; "Char"; "Float32"; "Float64"; "[1, 2]"; "UInt8[]"; "UInt8[1, 2, 3]"; "['a']"; "[true, false]"; "[1.5]"]); write_both_calls("unsigned", [WHOLE_NUMBERS; WHOLE_TYPES; "Bool"]);
                     write_both_calls("isone", [WHOLE_NUMBERS; "1.0"; "1.5"; "0.0 / 0.0"; "Float32(1)"]); write_both_calls("prod", FACTOR_LISTS);
                     write_both_calls("zero", [WHOLE_NUMBERS; WHOLE_TYPES; GENERAL_TYPES; FLOAT_VALUES]); write_both_calls("one", [WHOLE_NUMBERS; WHOLE_TYPES; GENERAL_TYPES; FLOAT_VALUES; "\"ab\""; "String"]); write_both_calls("float", [WHOLE_NUMBERS; WHOLE_TYPES; FLOAT_VALUES]); write_both_calls("bswap", WHOLE_NUMBERS); ["prod(open_value($factors))" for factors in FACTOR_PAIRS];
                     ["oftype($first, $second)" for (one, other) in ("3" => "2.0", "3" => "true", "3" => "UInt8(7)", "2.5" => "300", "UInt8(1)" => "7", "Int32(1)" => "-1", "\"b\"" => "\"a\"", "Any[1]" => "[1]", "[1.5]" => "[2]")
                      for (first, second) in ((one, other), ("open_value($one)", "open_value($other)"))]]
# Each of these calls throws. Stock Julia writes the methods that it has into the next lines of the text of a `MethodError`.
# `unsigned("a")` is not here, because the `MethodError` of stock Julia names a function inside of `unsigned`.
const REFUSED_CALLS = ["oftype(3, open_value(2.5))", "oftype(UInt8(1), open_value(300))", "oftype(open_value(3), open_value(\"a\"))", "oftype(\"b\", open_value(nothing))", "keytype(open_value(3))", "ndims(open_value(\"a\"))"]

@testset "the keys, the dimensions, and the numbers of another type are those of stock Julia" begin
    @test compare_bodies(CALL_LIBRARY, VALUE_PROGRAM, [write_bodies(VALUE_CALLS); write_body.(REFUSED_CALLS)]; julia_head = "import Base: size, bitcast\n", forget = text -> first(eachsplit(text, '\n'))) == []
end
