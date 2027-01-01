# The folds without a first value, such as `sum(items)` and `reduce(+, items)`, beside stock Julia: of no items, of one item, of a plain list, and of values that only the run knows.

load_helpers("LibraryCalls")

"Folds of a collection without items, or of items without an order. Many of them throw. The type of the exception is that of Julia, and a `catch` takes it."
const FAILED_FOLDS = [["$start$type[])" for start in ("reduce(+, ", "foldl(+, ", "foldr(*, ", "mapreduce(identity, +, ", "mapreduce(abs2, max, ") for type in ("Any", "String", "Plain")];
                      "mapreduce(x -> x, +, Any[])"; "reduce(max, Any[])"; "extrema(Any[])"; "extrema(abs, Any[])"; "extrema([Plain(1), Plain(2)])"; "extrema(Any[1, \"a\"])";
                      ["mapreduce(abs, *, $items)" for items in ("String[]", "Bool[]", "()", "Set{Int}()")]; ["sum(abs, $items)" for items in ("Char[]", "()", "Set{Int8}()", "values(Dict{Int,Float64}())")];
                      ["reduce(+, $items)" for items in ("Set{Bool}()", "Set{String}()", "values(Dict{Int,Float64}())", "\"\"")]; "reduce(*, \"\")"; "foldl(&, values(Dict{Int,Bool}()))"; "mapreduce(abs2, max, Set{Int}())"]

"Sums and folds of a plain list. Without `init` they have methods of their own."
const LIST_SUMS = ["sum(items)", "sum(x -> x, items)", "mapreduce(x -> x, +, items)", "sum(x for x in items)", "maximum(x for x in items)", "minimum(x for x in items)", "sum(items; init = start)", "mapreduce(x -> x, +, items; init = start)"]

"The struct of a program with an addition and without a 0, and the text of each result or of its exception."
const LENGTHS = """
    struct Plain
        x::Int
    end
    struct Length
        size::Int
    end
    function Base.:+(a::Length, b::Length)
        return Length(a.size + b.size)
    end
    @noinline function describe_result(result::Any)::String
        return string(result, " ", typeof(result), "; ")
    end
    function describe_sum(compute::F)::String where {F}
        try
            return describe_result(compute())
        catch exception
            return string(typeof(exception), "; ")
        end
    end
    function describe_sums(items::A, start::S)::String where {A, S}
        return string($(join(("describe_sum(() -> $call)" for call in LIST_SUMS), ", ")))
    end
    """

"Stock Julia does not give the same bits in each process for 16 floats or more."
const SUMMED_LISTS = ["Int[], 0.5", "collect(1:3000), 0.5", "Float64[], 1", "[1.0e16, 1.0, -1.0e16, 1.0, 0.1], 1", "Any[], 0", "Any[1, 2.5], 0", "Any[Length(1)], 0", "Bool[], true", "Bool[true, true, false], true", "String[], 0",
                      "Length[], 0", "[Length(1), Length(2)], 0", "Int8[100, 100], 0x01", "UInt8[200], 0", "3:7, 0.5", "3:2, 0.5"]

"Folds of a value that only the run knows, so one code has all of them. With only one item, `+` makes an `Int` of a `Bool`, and `*` makes a `String` of a `Char`."
const FIRST_FOLDS = ["sum(items)", "sum(x -> x, items)", ["$call$join, items)" for call in ("mapreduce(x -> x, ", "mapreduce(identity, ", "reduce(", "foldl(") for join in ("+", "*")]..., "reduce(+, items; init = first)", "mapreduce(x -> x, *, items; init = first)"]
const FIRST_FOLD_TEXT = """
    @noinline function describe_open_folds(items::Any, first::Any)::String
        return string($(join(("describe_sum(() -> $call)" for call in FIRST_FOLDS), ", ")))
    end
    """
const ONE_ITEM_LISTS = [["$list, $item" for item in ("true", "'a'", "Int8(3)", "0x03", "Int32(3)", "UInt32(3)", "3", "3.0f0") for list in ("[$item]", "Any[$item]", "(x for x in [$item])", "($item,)", "Set([$item])")];
                        ["$type[], $item" for (type, item) in ("Bool" => "true", "Int8" => "Int8(3)", "UInt8" => "0x03", "Int32" => "Int32(3)", "UInt32" => "UInt32(3)", "Float32" => "3.0f0")];
                        ["(x > 2 for x in 3:3), true", "(3:3), 3", "(0x03:0x03), 0x03", "(Int32(3):Int32(3)), Int32(3)", "[true, true], true", "['a', 'b'], 'c'", "fill(true, 1500), true"]]

@testset "a fold without a first value has the result and the exception of stock Julia" begin
    # One program has both, because each program with the library needs many instructions.
    failed = ["try\n    return string($call)\ncatch exception\n    return string(typeof(exception))\nend" for call in FAILED_FOLDS]
    sums = [["return describe_sums($list)" for list in SUMMED_LISTS]; ["return describe_open_folds($list)" for list in ONE_ITEM_LISTS]; "return string(foldr(+, [true]), typeof(foldr(+, [true])), typeof(foldr(*, ['a'])), typeof(prod(('a',))))"]
    @test compare_bodies(CALL_LIBRARY * read_groups("fold.gl", "generator.gl", "iterator.gl"), LENGTHS * FIRST_FOLD_TEXT, [failed; sums]) == []
end
