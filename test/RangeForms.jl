# The calls of the function `range` for `RangeFormTest` and `RangeTypeTest`, and the functions that their programs call. The process of one file with all checks needs more memory than a file can have.

load_helpers("LibraryCalls")

# The calls of `range`. `FloatRangeTest` has many more numbers of the type `Float64`.
const RANGE_FORMS = ["range(3; length = 4)", "range(3; length = 0)", "range(3; length = -1)", "range(3, 8)", "range(5, 3)", "range(3; stop = 8)", "range(3; stop = 8, step = 2)", "range(3; step = 2, length = 4)",
                     "range(3; step = -2, length = 4)", "range(3; step = 2, length = 0)", "range(3, 10; step = 2)", "range(10, 3; step = -2)", "range(; stop = 8, length = 3)", "range(; start = 2, stop = 4)",
                     "range(; start = 2, length = 4)", "range(; stop = 9, step = 2, length = 3)", "range(; stop = 5)", "range(; length = 5)", "range(; length = -2)", "range(typemax(Int); length = 0)", "range(1, 10; length = 4)", "range(1; stop = 10, length = 4)", "range(0, 1; length = 0)", "range(3, 3; length = 1)", "range(0.0, 1.0; length = 3)",
                     "range(0, 0.7; length = 8)", "range(0.0; stop = 1, step = 0.25)", "range(1, 2; step = 0.1)", "range(0.0; step = 0.1, length = 4)", "range(1; step = 0.1, length = 4)", "range(; stop = 1.0, length = 3)",
                     "range(; stop = 1, step = 0.1, length = 3)", "range(1.5, 4)", "range(; stop = 2.5)", "0.1:0.1:0.3", "1:0.5:3", "1.5:4", "3:-0.5:1", "(0.1:0.1:0.9)[2:2:8]", "reverse(0.1:0.1:0.3)",
                     "range(0x01, 0x09; length = 3)", "range(0x01, 0x09)", "range(0x09, 0x01; length = 5)", "range(Int32(1), 9; length = 5)", "range(1, 0x04)", "range(1, 0x04; length = 4)", "range(true, false; length = 2)"]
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

"""
The bodies with another result in Giulia than in stock Julia, with both results. Julia prints the names of `Base.OneTo` and of `Base.TwicePrecision` with their module.
"""
compare_range_bodies(bodies) = compare_bodies(CALL_LIBRARY * read_groups("trigonometry.gl", "floatrange.gl"), RANGE_FORM_TEXT, bodies; julia_head = "using Base: Fix1, Fix2\n", forget = text -> replace(text, "Base." => ""))
