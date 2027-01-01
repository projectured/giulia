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

@testset "a collection becomes one value, also without items" begin
    @test compare_bodies(CALL_LIBRARY * read_groups("fold.gl"), "", ["items = [1, 2, 3]\nresult = $call\nreturn string(result, \" \", typeof(result), items)" for call in FOLD_CALLS]) == []
    @test compare_bodies(CALL_LIBRARY * read_groups("fold.gl"), "struct Plain\n    x::Int\nend\n", ["try\n    return string($call)\ncatch exception\n    return string(typeof(exception))\nend" for call in FAILED_FOLDS]) == []
end
