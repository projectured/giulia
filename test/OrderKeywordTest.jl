# The orders of texts, floats and places, such as `By(length, Reverse)` and `Perm(Forward, weights)`, and the keywords `lt`, `by`, `rev` and `order` together. Stock Julia runs the same calls with
# `Base.Order`. `OrderValueTest.jl` has the orders of numbers.

load_helpers("OrderProgram")

const TEXT_ORDERS = ["Forward", "Reverse", "By(length)", "By(length, Reverse)", "By(text -> [text, uppercase(text)], By(last, Reverse))", "By(text -> (length(text), text), Reverse)", "Lt((a, b) -> uppercase(a) < uppercase(b))"]
const FLOAT_ORDERS = ["Forward", "Reverse", "By(abs)", "By(number -> -number)", "Lt(<)"]
const PLACE_ORDERS = ["Perm(Forward, weights)", "Perm(Reverse, weights)", "Perm(By(abs), weights)", "ReverseOrdering(Perm(By(abs, Reverse), weights))", "Perm(Perm(Forward, weights), [3, 1, 4, 2, 6, 5])", "By(place -> weights[place], Reverse)"]
const KEYWORDS = ["isless, identity, nothing, Forward", "isless, abs, true, Reverse", ">, identity, false, Forward", ">, abs, true, Reverse", "isless, abs, false, By(number -> number % 4)", "isless, identity, true, EvenFirst(3)",
                  "(a, b) -> a % 4 < b % 4, abs, nothing, Reverse"]

"Calls whose results need no list: the parts of an order, the types that it compares, and the exceptions."
const SINGLE_CALLS = ["ReverseOrdering(Reverse) === Forward", "reverse(Forward) === Reverse", "ReverseOrdering() === Reverse", "By(abs).order === Forward", "ReverseOrdering(By(abs)).order === Reverse", "ReverseOrdering(By(abs)) isa By",
                      "ReverseOrdering(Perm(Forward, [2, 1])).data", "ReverseOrdering(Perm(Forward, [2, 1])).order === Reverse", "Reverse isa DirectOrdering, By(abs) isa DirectOrdering, Forward isa DirectOrdering, ReverseOrdering(Lt(<)) isa DirectOrdering",
                      "ord(isless, identity, nothing) === Forward", "ord(isless, identity, true) === Reverse", "ord(isless, abs, nothing) isa By", "ord(>, identity, nothing) isa Lt", "ord(>, abs, true) isa By",
                      "ordtype(Forward, [1.5])", "ordtype(Reverse, [\"a\"])", "ordtype(By(length), [\"ab\"])", "ordtype(By(first), Vector{Int}[])", "ordtype(Perm(Reverse, [\"a\"]), [1])", "ordtype(Lt(<), Any[1])",
                      "try_call(() -> sort([2, 1]; lt = >, order = By(abs)))", "try_call(() -> ord(>, abs, true, EvenFirst(1)))", "try_call(() -> sort(Any[1, \"a\"]; order = Reverse))", "try_call(() -> sort([2, 1]; order = Lt((a, b) -> nothing)))",
                      "try_call(() -> sort([2, 1]; order = open_value(3)))", "try_call(() -> sort([2, 1]; rev = open_value(1)))", "sort([3, 1, 2]; by = open_value(-), lt = open_value(<))",
                      "sort([Rated(2, \"b\"), Rated(1, \"c\"), Rated(2, \"a\")]; order = Reverse)[1].name", "sort([3, 1, 2], rev = nothing)", "issorted([3, 2, 1]; order = Reverse, rev = false)", "sort(3:-1:1; order = Reverse)", "sort(\"cab\" |> collect; order = By(uppercase, Reverse))"]

"Sorts of a list and of a part of a list, with and without a keyword. A part of a list changes the list."
const LIST_CALLS = ["sort(items)", "sort!(items)", "sortperm(items)", "sort(items; rev = true)", "sort!(items; by = abs)", "sortperm(items; lt = >)", "sort!(view(items, 3:27))", "sort!(view(items, 3:27); rev = true)",
                    "sort!(view(items, 2:5); by = abs, rev = true)", "sort!(view(items, 2:5); lt = >)", "sort!(view(items, 2:5); order = By(abs))", "sort!(view(items, 1:0))", "sort(view(items, 3:27))", "sortperm(view(items, 3:27))"]

@testset "an order of texts and floats gives the results of stock Julia" begin
    rng = Xoshiro(330)
    draw_text() = repr(join(rand(rng, ['a', 'B', 'c', 'é'], rand(rng, 1:4))))
    draw_float() = rand(rng, ["0.0", "-0.0", "1.5", "-2.5", "NaN", "Inf", "3.25"])
    bodies = [
        ["return describe_both($order, $(write_random_list(draw_text, count)), $(write_random_list(draw_text, 2)))" for order in TEXT_ORDERS for count in (5, 25)];
        ["return describe_both($order, $(write_random_list(draw_float, 9)), $(write_random_list(draw_float, 2)))" for order in FLOAT_ORDERS]
    ]
    @test compare_orders(bodies) == []
end

@testset "the order of places, the keywords and single calls give the results of stock Julia" begin
    rng = Xoshiro(331)
    draw_number() = rand(rng, -9:9)
    bodies = [
        ["weights = $(write_random_list(draw_number, 6))\nreturn describe_both($order, [3, 1, 6, 2, 5, 4], [2, 5])" for order in PLACE_ORDERS];
        ["return describe_keywords($keywords, $(write_random_list(draw_number, 12)))" for keywords in KEYWORDS];
        ["return string($call)" for call in SINGLE_CALLS];
        ["items = $(write_random_list(draw_number, 30))\nsorted = $call\nreturn string(items, sorted, typeof(sorted) == typeof(items))" for call in LIST_CALLS]
    ]
    @test compare_orders(bodies) == []
end
