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

# Variables of a `let`, of a `local`, of a loop and of a `try` with the name of a function or of a constant.
const HIDDEN_NAMES = """
    const limit = 4
    first_of(a::Int) = a + 100
    grow(a::Int) = a + 1
    function add_limit(x::Int)
        let limit::Int = x
            x += limit
        end
        return x + limit
    end
    function add_first(x::Int)
        let first_of = first_of(x), last = first_of + 1
            limit = last
            x = limit
        end
        return x + limit
    end
    function add_each(x::Int)
        for i in 1:3
            local first_of, last = i, i
            x += grow(first_of) + last
        end
        return first_of(x)
    end
    function add_small(x::Int)
        for i in 1:3
            local limit = i * 2
            if limit > 3
                limit = 3
            end
            x += limit
        end
        try
            local first_of
            first_of = x
            first_of += 1
            x = first_of
        finally
            x += limit
        end
        return first_of(x)
    end
    function add_loops(x::Int)
        for limit in limit:6
            x += limit
        end
        for last in 1:2
            x += grow(last)
        end
        while x < 21
            first_of = x
            x += first_of
        end
        try
            error("a")
        catch limit
            x += limit isa ErrorException ? 1 : 100
        end
        return first_of(x) + grow(x) + limit
    end
    test_limit() = add_limit(10) == 24
    test_first() = add_first(1) == 106
    test_each() = add_each(0) == 115
    test_small() = add_small(0) == 113
    test_loops() = add_loops(0) == 187
    """

@testset "a variable hides a thing with its name only in its block" begin
    with_both_servers() do ask
        @test contains(ask("set"; input = HIDDEN_NAMES), "\"passed\": 5")
        # The text shows the number of a thing when a variable of the definition has its name.
        @test contains(ask("show", "add_first"), r"let first_of = first_of[₀-₉]+\(x\), last = first_of \+ 1\\n        limit = last\\n.*return x \+ limit[₀-₉]+")
        @test contains(ask("show", "add_loops"), r"for limit in limit[₀-₉]+:6\\n.*return first_of[₀-₉]+\(x\) \+ grow\(x\) \+ limit[₀-₉]+\\n")
        answer = ask("rename", "grow", "last")
        @test contains(answer, "\"errors\": []") && !contains(answer, "compiled_count")
        @test contains(ask("show", "add_each"), r"x \+= last[₀-₉]+\(first_of\) \+ last\\n")
        @test contains(ask("show", "add_loops"), r"for last in 1:2\\n        x \+= last[₀-₉]+\(last\)\\n.*return first_of[₀-₉]+\(x\) \+ last[₀-₉]+\(x\) \+ limit[₀-₉]+\\n")
        @test contains(ask("test"), "\"passed\": 5")
    end
end
