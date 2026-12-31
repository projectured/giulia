# A name such as `_` takes a value that nobody reads: as the variable of a `for` and of a list from a rule, as an argument, in `_ = value` and in `catch _`. Stock Julia runs the same calls.

load_helpers("LibraryCalls", "GeneratorUse")

const UNUSED_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end
    function note!(visits::Vector{Any}, value)
        push!(visits, value)
        return value
    end
    function call_each(change, items)
        return Any[change(item) for item in items]
    end
    function call_each(change, items, others)
        return Any[change(items[place], others[place]) for place in 1:length(items)]
    end
    function take_second(_, value)
        return value
    end
    function take_third(_::Int, _::String, value = 7)
        return value
    end
    function take_first(value, _...)
        return value
    end
    # Julia refuses an argument with a default value behind the `_ = 2`.
    function use_default(value, _ = 2)
        return value
    end
    function draw(text::String; size = 1, _...)
        return string(text, size)
    end
    function name_type(_::T)::String where {T}
        return string(T)
    end
    function choose(_::Int)
        return "a number"
    end
    function choose(_::String)
        return "a text"
    end
    function choose(_)
        return "another value"
    end
    function count_items(_, _::Vector{Int}, items::Vector{Int}, _...)::Int
        declares(reads_only)
        return length(items)
    end
    struct Scale
        size::Int
    end
    function (scale::Scale)(_, value::Int)
        return scale.size * value
    end
    """

const UNUSED_BODIES = [
    "count = 0\nfor _ in 1:3\n    count = count + 1\nend\nreturn string(count)",
    "count = 0\nfor _ in numbers\n    for _ in \"ab\"\n        for __ in (1, \"a\", nothing)\n            count = count + 1\n        end\n    end\nend\nreturn string(count)",
    "count = 0\nfor _ in open_value(numbers)\n    count = count + 1\n    count == 2 && break\nend\nfor _ in Dict(1 => 2)\n    count = count + 10\nend\nreturn string(count)",
    "count = 0\nfor _ = 1:2, _ in numbers\n    count += 1\nend\nreturn string(count)",
    "found = Any[]\nfor _ in 1:2\n    push!(found, () -> length(found))\nend\nreturn string(found[1](), found[2]())",
    "count = 0\nfor _ in enumerate(numbers)\n    count = count + 1\nend\nfor _ in zip(numbers, numbers)\n    count = count + 10\nend\nreturn string(count)",
    "visits = Any[]\n_ = note!(visits, 1)\n_ = \"a\"\n_, __ = note!(visits, 2), 3\nfirst, _ = visits\nreturn string(first, visits)",
    "change = value -> begin\n    _ = value + 1\n    return value\nend\n_ = nothing\n_ = change(1)\nreturn string(change(2))",
    "count = 0\nwhile count < 3\n    _ = open_value(count)\n    count = count + 1\nend\nreturn string(count)",
    "visits = Any[]\nlet _ = note!(visits, 1)\n    note!(visits, 2)\nend\nlet (_, second) = (5, 6)\n    note!(visits, second)\nend\nlocal _ = note!(visits, 3)\nlocal _, third = 7, 8\nreturn string(visits, third)",
    "_ = first = open_value(4)\nsecond = _ = 5\nthird = (_ = 6)\nfourth = (_ = 7; 8)\nreturn string(first, second, third, fourth)",
    "try\n    error(\"a\")\ncatch _\n    return \"stopped\"\nend",
    "texts = String[]\ntry\n    error(\"a\")\ncatch _\n    try\n        throw(numbers[9])\n    catch _\n        push!(texts, \"inner\")\n    finally\n        push!(texts, \"last\")\n    end\n    push!(texts, \"outer\")\nend\nreturn string(texts)",
    "try\n    _ = numbers[4]\ncatch exception\n    return string(exception isa BoundsError)\nend\nreturn \"no exception\"",
    ["return string($value)" for value in (
        "[1 for _ in 1:3]", "[value for _ in 1:2 for value in numbers]", "[(value, 0) for value in numbers for _ in 1:value if value > 1]", "[[0 for _ in 1:value] for value in numbers]", "Any[Any[] for _ in numbers]",
        "sum(2 for _ in numbers)", "Tuple(\"a\" for _ in 1:3)", "any(true for _ in Int[])", "collect(value for _ in 1:2 for value in numbers if value > 1)", "take_first((nothing for _ in 1:3)...)",
        "call_each(_ -> 1, numbers)", "call_each((_, value) -> value, numbers, numbers)", "call_each((_, _) -> 5, numbers, numbers)", "call_each(((_, value),) -> value, [(1, 2)])", "call_each(_ -> call_each(_ -> 3, numbers), numbers)", "(_::Int -> 4)(1)",
        "take_second(1, 2)", "take_second(\"a\", nothing)", "take_third(1, \"a\")", "take_third(1, \"a\", 3)", "take_first(1)", "take_first(1, 2, \"a\")", "use_default(1)", "use_default(1, 5)",
        "draw(\"a\")", "draw(\"a\"; size = 2, color = 3)", "count_items(numbers, numbers, numbers)", "count_items(\"a\", [1], numbers, 1, 2)", "name_type(1)", "name_type(\"a\")", "(choose(1), choose(\"a\"), choose(nothing), choose(open_value(2)))", "Scale(3)(\"a\", 4)",
        "call_each(open_value(take_second), numbers, numbers)")]...,
    "values = call_each(numbers) do _\n    return 8\nend\nreturn string(values)"]

@testset "a name such as `_` takes a value that nobody reads" begin
    bodies = ["numbers = [1, 2, 3]\n$body" for body in UNUSED_BODIES]
    @test compare_bodies(GENERATOR_LIBRARY, UNUSED_FUNCTIONS, bodies) == []
end

const UNUSED_ERROR = "`_` can not be a name here, because it only takes a value that nobody reads, as in `for _ in items`"
const REFUSED_READS = ["for _ in 1:3\n    println(_)\nend", "return [_ for _ in 1:3]", "return sum(_ for _ in 1:3)", "return [1 for _ in 1:3 if _ > 1]", "return map(_ -> _, [1])", "_ = 1\nreturn _", "try\n    println(1)\ncatch _\n    println(_)\nend"]
const REFUSED_DEFINITIONS = ["function f(_)\n    return _\nend", "function f(; _ = 1)\n    return 1\nend", "function _(value)\n    return value\nend", "struct Item\n    _::Int\nend",
                             "function f()\n    _(value) = value\n    return 1\nend", "function f()\n    function _()\n        return 1\n    end\n    return 1\nend", "function f()\n    local _(value) = value\n    return 1\nend"]

@testset "no code can read such a name" begin
    texts = [["function f()\n    $(replace(body, "\n" => "\n    "))\nend" for body in REFUSED_READS]; REFUSED_DEFINITIONS]
    found = [text => Compiler.read_definitions("$text\n", Compiler.make_program().names).error_messages for text in texts]
    @test [text => messages for (text, messages) in found if !(UNUSED_ERROR in messages)] == []
end
