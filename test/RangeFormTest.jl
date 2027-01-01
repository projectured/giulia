# The function `range` for whole numbers and for numbers of the type `Float64`, and `Fix1`, which holds the first value of a call. Stock Julia runs the same calls.

load_helpers("RangeForms")

const WAITING_CALLS = ["Fix1(-, 3)(10)", "Fix2(-, 3)(10)", "Fix1(-, 3).x", "Fix1(-, 3).f(5, 1)", "Fix1(<, 1) isa Function", "Fix1(<, 1) isa Fix2", "(==(3)) isa Fix2", "(==(3)) isa Fix1", "(==(3)).f(4, 4)", "(<(3)).x",
                       "filter(Fix1(<, 1), [1, 2, 3])", "filter(Fix2(>, 1), [1, 2, 3])", "Any[Fix1(-, 3)][1](10)", "Any[Fix1][1](-, 3)(10)", "Any[Fix1(-, 3)][1] isa Fix1"]

@testset "`range`, and a function that has its first value, give what stock Julia gives" begin
    bodies = [write_body.(RANGE_FORMS); [write_body("name_exception(() -> $form)") for form in ("range()", "range(1; step = 2)", "range(; step = 2)", "range(; start = 1)", "range(; step = 2, length = 3)", "range(1, 10; step = 0)", "range(1; length = 3)", "range(1, 10; length = 4, step = 1)", "range(1, 2; length = 1)", "range(0.0, 1; length = -1)", "0.0:0.0:1.0", "(0.0:0.1:0.5)[7]")];
              write_body.(WAITING_CALLS)]
    @test compare_range_bodies(bodies) == []
end
