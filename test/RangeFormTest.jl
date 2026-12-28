# The function `range` for numbers of the types `Int` and `Float64`, and `Fix1`, which holds the first value of a call. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

# The calls of `range`. `FloatRangeTest` has many more numbers of the type `Float64`.
const RANGE_FORMS = ["range(3; length = 4)", "range(3; length = 0)", "range(3; length = -1)", "range(3, 8)", "range(5, 3)", "range(3; stop = 8)", "range(3; stop = 8, step = 2)", "range(3; step = 2, length = 4)",
                     "range(3; step = -2, length = 4)", "range(3; step = 2, length = 0)", "range(3, 10; step = 2)", "range(10, 3; step = -2)", "range(; stop = 8, length = 3)", "range(; start = 2, stop = 4)",
                     "range(; start = 2, length = 4)", "range(; stop = 9, step = 2, length = 3)", "range(; stop = 5)", "range(; length = 5)", "range(; length = -2)", "range(typemax(Int); length = 0)", "range(1, 10; length = 4)", "range(1; stop = 10, length = 4)", "range(0, 1; length = 0)", "range(3, 3; length = 1)", "range(0.0, 1.0; length = 3)",
                     "range(0, 0.7; length = 8)", "range(0.0; stop = 1, step = 0.25)", "range(1, 2; step = 0.1)", "range(0.0; step = 0.1, length = 4)", "range(1; step = 0.1, length = 4)", "range(; stop = 1.0, length = 3)",
                     "range(; stop = 1, step = 0.1, length = 3)", "range(1.5, 4)", "range(; stop = 2.5)", "0.1:0.1:0.3", "1:0.5:3", "1.5:4", "3:-0.5:1", "(0.1:0.1:0.9)[2:2:8]", "reverse(0.1:0.1:0.3)"]
const RANGE_FORM_TEXT = """
function name_exception(action)
    try
        action()
    catch exception
        return string(typeof(exception))
    end
    return "no exception"
end

function add_items(items)
    total = 0
    for item in items
        total = total + item
    end
    return total
end
"""
const WAITING_CALLS = ["Fix1(-, 3)(10)", "Fix2(-, 3)(10)", "Fix1(-, 3).x", "Fix1(-, 3).f(5, 1)", "Fix1(<, 1) isa Function", "Fix1(<, 1) isa Fix2", "(==(3)) isa Fix2", "(==(3)) isa Fix1", "(==(3)).f(4, 4)", "(<(3)).x",
                       "filter(Fix1(<, 1), [1, 2, 3])", "filter(Fix2(>, 1), [1, 2, 3])", "Any[Fix1(-, 3)][1](10)", "Any[Fix1(-, 3)][1] isa Fix1"]

@testset "`range`, and a function that has its first value, give what stock Julia gives" begin
    bodies = [write_body.(RANGE_FORMS); [write_body("$call($form)") for form in RANGE_FORMS for call in ("typeof", "add_items")];
              [write_body("name_exception(() -> $form)") for form in ("range()", "range(1; step = 2)", "range(; step = 2)", "range(; start = 1)", "range(; step = 2, length = 3)", "range(1, 10; step = 0)", "range(1; length = 3)", "range(1, 10; length = 4, step = 1)", "range(1, 2; length = 1)", "range(0.0, 1; length = -1)", "0.0:0.0:1.0", "(0.0:0.1:0.5)[7]")];
              write_body.(WAITING_CALLS)]
    # Julia prints the names of `Base.OneTo` and of `Base.TwicePrecision` with their module.
    @test compare_bodies(CALL_LIBRARY * read_groups("trigonometry.gl", "floatrange.gl"), RANGE_FORM_TEXT, bodies; julia_head = "using Base: Fix1, Fix2\n", forget = text -> replace(text, "Base." => "")) == []
end
