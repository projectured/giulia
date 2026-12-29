# The short forms of Julia in the store, such as `area(box) = …` and `x += 1`: an edit from a short form to the long one, and back, changes the text and compiles nothing. The server in the
# language and the server in Julia give the same answers.

load_helpers("EditCost", "Example", "NamedProgram", "NewServerUse", "ServerUse")

# Each definition with the short form and with the long one.
const FORM_PAIRS = [
    "area(box::Box)::Int = box.width * box.height" => "function area(box::Box)::Int\n    return box.width * box.height\nend",
    "function grow!(box::Box, sizes::Vector{Int})\n    box.width += 1\n    sizes[1] *= 2\n    return box\nend" =>
        "function grow!(box::Box, sizes::Vector{Int})\n    box.width = box.width + 1\n    sizes[1] = sizes[1] * 2\n    return box\nend",
    "is_small(size::Int) = 0 < size <= 9" => "function is_small(size::Int)\n    return 0 < size && size <= 9\nend",
    "is_other(size::Int, other::Int) = size ≠ other" => "is_other(size::Int, other::Int) = size != other",
    "function count_pairs(count::Int)\n    total = 0\n    for i = 1:count, j = i:count\n        total += 1\n    end\n    return total\nend" =>
        "function count_pairs(count::Int)\n    total = 0\n    for i in 1:count\n        for j in i:count\n            total = total + 1\n        end\n    end\n    return total\nend",
    "function use_numbers(x::Int)\n    return 2x + 3(x + 1) + 0x1f\nend" => "function use_numbers(x::Int)\n    return 2 * x + 3 * (x + 1) + UInt8(31)\nend",
    "@inline function get_last(items::Vector{Int})\n    @inbounds return items[end]\nend" => "function get_last(items::Vector{Int})\n    return items[end]\nend",
    "function half(x::Int)\n    requires(0 <= x <= 0x64)\n    return x ÷ 2\nend" => "function half(x::Int)\n    requires(0 <= x && x <= UInt8(100))\n    return x ÷ 2\nend",
    "\"\"\"\nTwo times a number.\n\"\"\"\ndouble(x::Int) = 2x" => "double(x::Int) = 2x"]

const FORM_TESTS = """
    mutable struct Box
        "How wide it is."
        width::Int
        height::Int
    end
    test_area() = area(Box(2, 3)) == 6
    test_grow() = area(grow!(Box(2, 3), [1])) == 9
    test_small() = is_small(9) && !is_small(10) && !is_small(0)
    test_other() = is_other(1, 2)
    test_pairs() = count_pairs(3) == 6
    test_numbers() = use_numbers(1) == 39
    test_last() = get_last([1, 2]) == 2
    test_half() = half(9) == 4
    test_double() = double(4) == 8
    """

"How many functions an edit compiled and how many tests it ran."
find_edit_counts(answer) = Tuple(parse.(Int, match(r"\"compiled_count\": (\d+), \"ran_count\": (\d+)", answer).captures))

"The name of the function of a definition."
find_function_name(text) = match(r"(?:^|\n)(?:@inline )?(?:function )?([\w!]+)\(", text)[1]

@testset "an edit of the form alone compiles nothing" begin
    with_both_servers() do ask
        set(input) = ask("set"; input)
        write_text(text) = replace(text, '\\' => "\\\\", '"' => "\\\"", '\n' => "\\n")
        @test contains(set(join([first.(FORM_PAIRS); FORM_TESTS], '\n')), "\"passed\": 9")
        @testset "$(find_function_name(short))" for (short, long) in FORM_PAIRS, text in (long, short)
            answer = set(text)
            @test contains(answer, "\"passed\": 9") && find_edit_counts(answer) == (0, 0)
            @test contains(ask("show", find_function_name(short)), write_text(text))
        end
        # All forms in one edit, and another meaning of one of them.
        @test find_edit_counts(set(join(last.(FORM_PAIRS), '\n'))) == (0, 0)
        answer = set("is_small(size::Int) = 0 < size < 9")
        @test contains(answer, "\"test\": \"test_small()\", \"outcome\": \"failed\"") && last(find_edit_counts(answer)) == 1
    end
end
