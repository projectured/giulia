# The functions that make one value from a collection, such as `reduce`, also from a collection without items, beside stock Julia.

load_helpers("LibraryCalls")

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

"The collections of the calls with a first value."
const COLLECTIONS = ["[3, 5]", "Int[]", "(3, 5)", "()", "(a = 3, b = 5)", "values(Dict(\"a\" => 3))", "Set([3, 5])", "Set{Int}()", "1:3", "Any[2, 2.5]", "(x for x in [3, 5])", "(x for x in Int[])", "[1 2; 3 4]"]

"The largest and the smallest item, both, the sum and the product, with a first value, a function and each kind of collection. The order of a product of 16 floats depends on the processor in stock Julia."
const FIRST_VALUE_CALLS = [
    ["$name($items; init = $(name == "extrema" ? "(4, 4)" : "4"))" for name in ("maximum", "minimum", "extrema", "sum", "prod") for items in COLLECTIONS];
    ["$name(x -> x + 1, $items; init = $(name == "extrema" ? "(4, 4)" : "4"))" for name in ("maximum", "minimum", "extrema", "sum", "prod") for items in ("[3, 5]", "(3, 5)", "Set{Int}()", "(x for x in [3, 5])", "[1 2; 3 4]")];
    ["prod($items)" for items in COLLECTIONS]; ["prod(x -> x / 2, $items)" for items in COLLECTIONS];
    ["maximum([1, 2]; init = 1.5)", "maximum([1, 2]; init = nothing)", "minimum([\"b\", \"a\"]; init = \"c\")", "maximum(length, [\"a\", \"bcd\"]; init = 0)", "minimum([0.0 / 0.0, 1.0]; init = 0.0)", "extrema([\"b\", \"a\"]; init = (\"c\", \"\"))",
     "maximum(\"abc\"; init = 'z')", "maximum(\"abc\")", "maximum(Steps(4))", "minimum(Steps(4); init = 0)", "extrema(Steps(4); init = (2, 2))", "prod(Steps(4))", "prod(Int8[100, 2]; init = Int8(1))", "prod(UInt8[200, 2])", "prod([true, false])", "prod([\"a\", \"b\"])", "prod(String[])", "prod(Any[])", "prod(x for x in Char[])", "prod(x for x in String[])", "prod(x for x in Any[])"];
    ["prod([1 + 1 / (x + 1) for x in 1:$count]$start)" for (count, start) in ((2, ""), (15, ""), (15, "; init = 2"), (40, "; init = 1.0"), (3000, "; init = 1.0"))]]

"A value without an order, and a value that a `for` loop takes."
const FOLD_TYPES = "struct Plain\n    x::Int\nend\nstruct Steps\n    count::Int\nend\nBase.iterate(steps::Steps, place = 1) = place > steps.count ? nothing : (place, place + 1)\nBase.length(steps::Steps) = steps.count\n"

"The text of a call, or the type of its exception."
write_guarded(call) = "try\n    result = $call\n    return string(repr(result), \" \", typeof(result))\ncatch exception\n    return string(typeof(exception))\nend"

"Sums and folds of a plain list. Without `init` they have methods of their own."
const LIST_SUMS = ["sum(items)", "sum(x -> x, items)", "mapreduce(x -> x, +, items)", "sum(x for x in items)", "maximum(x for x in items)", "minimum(x for x in items)", "sum(items; init = start)", "mapreduce(x -> x, +, items; init = start)"]

"The struct of a program with an addition and without a 0, and the text of each result or of its exception."
const LENGTHS = """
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

@testset "a collection becomes one value, also without items" begin
    library = CALL_LIBRARY * read_groups("fold.gl", "flags.gl", "iterator.gl", "generator.gl", "matrix.gl")
    bodies = [["items = [1, 2, 3]\nresult = $call\nreturn string(result, \" \", typeof(result), items)" for call in FOLD_CALLS]; map(write_guarded, FIRST_VALUE_CALLS)]
    @test compare_bodies(library, FOLD_TYPES, bodies) == []
    # One program has both, because each program with the library needs many instructions.
    failed = ["try\n    return string($call)\ncatch exception\n    return string(typeof(exception))\nend" for call in FAILED_FOLDS]
    sums = [["return describe_sums($list)" for list in SUMMED_LISTS]; ["return describe_open_folds($list)" for list in ONE_ITEM_LISTS]; "return string(foldr(+, [true]), typeof(foldr(+, [true])), typeof(foldr(*, ['a'])), typeof(prod(('a',))))"]
    @test compare_bodies(CALL_LIBRARY * read_groups("fold.gl", "generator.gl", "iterator.gl"), FOLD_TYPES * LENGTHS * FIRST_FOLD_TEXT, [failed; sums]) == []
end
