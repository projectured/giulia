# Methods that take each number of values, `count_cells(title, cells::Cell...)`, and calls with a list, `count_cells(title, row...)`. Each run is compared with stock Julia.

load_helpers("LanguageRun", "LanguageText")

const VALUES_START = TEXT_FUNCTIONS * """
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    abstract type Shape end
    struct Box <: Shape
        size::Int
    end
    struct Ring <: Shape
        size::Int
    end
    function name_error(exception)
        if exception isa MethodError
            return "MethodError"
        end
        return string(typeof(exception))
    end
    """

const REPEATED_METHODS = """
    function keep_all(items...)
        return items
    end
    function add_all(items::Int...)
        total = 0
        for item in items
            total = total + item
        end
        return total
    end
    function keep_others(first, items...)
        return items
    end
    function find_size(shapes::Shape...)
        return shapes[1].size
    end
    # The order of the methods.
    function choose(a::Int, b::Int)
        return "two"
    end
    function choose(a::Int, b...)
        return "a number and others"
    end
    function choose(a...)
        return "all"
    end
    function choose()
        return "none"
    end
    function choose(a::Int, b::Int, c::Int...)
        return "numbers"
    end
    function prefer(shape)
        return "one value"
    end
    function prefer(shapes::Box...)
        return "boxes"
    end
    function prefer(shape::Shape, numbers::Integer...)
        return "a shape and numbers"
    end
    function open_pair(a::Int, b...)
        return 1
    end
    function open_pair(a, b::Int)
        return 2
    end
    # Default values and keywords.
    function fill_pair(a, b = 2, c...)
        return (a, b, c)
    end
    function draw(a, c::Int...; k = 1, m::Int = 2)
        return (a, c, k, m)
    end
    function draw_named(c::Int...; name)
        return (c, name)
    end
    # Type parameters.
    function keep_same(items::T...) where {T}
        return items
    end
    function count_same(first::T, items::Vector{T}...) where {T}
        return length(items)
    end
    # Constructors, a struct that a program calls, a recursion and a closure.
    struct Path
        parts::Any
        function Path(parts...)
            return new(parts)
        end
    end
    struct Row
        cells::Tuple{Vararg{Int}}
    end
    function Row(cells::Int...)
        return Row(cells)
    end
    function Base.iterate(row::Row, state...)
        return iterate(row.cells, state[1])
    end
    struct Adder
        base::Int
    end
    function (adder::Adder)(items::Int...)
        return adder.base + length(items)
    end
    function join_all(first::String, others::String...)::String
        if length(others) == 0
            return first
        end
        return string(first, "-", join_all(others[1]), length(others))
    end
    function apply(f)
        return f()
    end
    function count_later(items...)
        return apply(() -> length(items))
    end
    """

const REPEATED_CALLS = [
    "keep_all()", "keep_all(1)", "keep_all(1, \"a\", 2.5)", "keep_all((), nothing)", "keep_all(hide(1), hide(\"a\"))", "keep_all(Box(1), hide(Ring(2)))",
    "add_all()", "add_all(1)", "add_all(1, 2, 3)", "add_all(hide(1), 2, hide(3))", "add_all(1, hide(\"a\"))",
    "keep_others(1)", "keep_others(1, 2, \"a\")", "keep_others(1, hide(2), [1, 2])",
    "find_size(Box(3))", "find_size(Ring(4), Box(3))", "find_size(hide(Box(3)), Ring(1))", "find_size()",
    "choose()", "choose(1)", "choose(1, 2)", "choose(1, 2, 3)", "choose(1, 2, \"a\")", "choose(\"a\")", "choose(\"a\", 1)", "choose(hide(1), hide(2))",
    "choose(hide(1), 2, hide(3))", "choose(hide(\"a\"))", "choose(1, hide(\"a\"))",
    "prefer(Box(1))", "prefer(Ring(1))", "prefer(1)", "prefer()", "prefer(Box(1), Box(2))", "prefer(Box(1), 2)", "prefer(hide(Box(1)))", "prefer(hide(Box(1)), hide(2))",
    "prefer(hide(1), hide(Box(2)))",
    "open_pair(\"a\", 2)", "open_pair(hide(\"a\"), 2)", "open_pair(1, \"a\")",
    "fill_pair(1)", "fill_pair(1, 3)", "fill_pair(1, 3, 4)", "fill_pair(hide(1))", "fill_pair(hide(1), 3, hide(4), 5)",
    "draw(1)", "draw(1; k = 5)", "draw(1, 2)", "draw(1, 2, 3; m = 4)", "draw(1, 2; m = 4, k = \"x\")", "draw(hide(1), hide(2); k = hide(3))", "draw(1, 2; m = hide(\"a\"))",
    "draw_named(1; name = 5)", "draw_named(; name = 5)", "draw_named(1, 2; name = \"a\")",
    "keep_same(1)", "keep_same(1, 2)", "keep_same(\"a\", \"b\", \"c\")", "keep_same(hide(1), hide(2))", "keep_same(hide(1), hide(\"a\"))",
    "count_same(1)", "count_same(1, [1])", "count_same(1, [1], [2])",
    "Path().parts", "Path(1, \"a\").parts", "Row(1, 2, 3).cells", "Row(hide(1), hide(2)).cells", "Row().cells", "iterate(Row(5, 6), 2)", "Adder(3)()", "Adder(3)(1, 2)",
    "Adder(3)(hide(1), hide(2))",
    "join_all(\"a\")", "join_all(\"a\", \"b\")", "count_later()", "count_later(1, 2)",
    "hasmethod(add_all, Tuple{})", "hasmethod(add_all, Tuple{Int,Int})", "hasmethod(add_all, Tuple{Int,String})", "hasmethod(keep_others, Tuple{})"]

"A method `run_1`, `run_2` and so on for each call, which gives the text of its value or the name of its exception."
make_runs(calls) = join("function run_$index(text::String)::String\n    try\n        return string($call)\n    catch exception\n        return name_error(exception)\n    end\nend\n"
                        for (index, call) in enumerate(calls))

"The calls of a list whose value or exception is another one in stock Julia."
function find_call_differences(methods, calls)
    differences = find_differences(VALUES_START * methods * make_runs(calls), ["run_$index" => "" for index in eachindex(calls)])
    return [(calls[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in differences]
end

@testset "a method that takes each number of values" begin
    @test find_call_differences(REPEATED_METHODS, REPEATED_CALLS) == []
end

"The errors of the program with one method more, without the slot and the line."
find_added_errors(text, methods = REPEATED_METHODS) = [message for (_, _, message) in find_errors(ask_about(VALUES_START * methods * text))]
find_body_errors(body, methods = REPEATED_METHODS) = find_added_errors("function f(x::Int)\n$body\nend\n", methods)

const REPEATED_ERRORS = [
    "return keep_others()" => "there is no keep_others(); keep_others exists as keep_others(Any, Vararg{Any})",
    "return add_all(1, \"a\")" => "there is no add_all(Int, String); add_all exists as add_all(Vararg{Int})",
    "return keep_same(1, \"a\")" => "there is no keep_same(Int, String); keep_same exists as keep_same(Vararg{#1})",
    "return draw(1, 2; j = 1)" => "draw(Any, Vararg{Int}) has no keyword j",
    "return Adder(3)(\"a\")" => "there is no ::(Adder, String); the methods for this value are ::(Adder, Vararg{Int})",
    "return open_pair(1, 2)" => "the call open_pair(Int, Int) fits open_pair(Any, Int) and open_pair(Int, Vararg{Any}), and none of them accepts fewer types; write a method for " *
                                 "open_pair(Int, Int), or make one of them narrower"]

@testset "the errors of a call of a method that takes each number of values" begin
    @test [body => found for (body, expected) in REPEATED_ERRORS for found in [find_body_errors(body)] if found != [expected]] == []
    @test find_added_errors("function f(items::T...) where {T}\n    return T\nend\n") == ["a call can leave T without a type, and this place uses it"]
    @test find_added_errors("function f(a::T, b::T, items::Vector{T}...) where {T}\n    return 1\nend\n") ==
          ["T is the type of two arguments, and stands in braces only in an argument with `...`. A call without a value there is not in the language yet; write another argument with T " *
           "in braces, or a method for this call"]
end

# ------------------------------------------------------------------------------------------------------------- a call with the elements of a list

const SPREAD_METHODS = """
    function pair(a, b)
        return (a, b)
    end
    function pair(a::Int)
        return "one number"
    end
    function pair()
        return "none"
    end
    function gather(a, items::Int...)
        return (a, items)
    end
    function fill_three(a, b = a, c = 3)
        return (a, b, c)
    end
    function draw(a, b::Int = 1; k = 5, m::Int = 6)
        return (a, b, k, m)
    end
    function same(a::T, b::T) where {T}
        return a
    end
    # The values of the list come at their place among the others, and the keywords in the order of stock Julia.
    function note(log::Vector{String}, name::String, value)
        push!(log, name)
        return value
    end
    function note_list(log::Vector{String}, name::String, list::Tuple{Int})
        push!(log, name)
        return list
    end
    function list_order()
        log = String[]
        draw(note(log, "a", 1), note_list(log, "list", (2,))...; k = note(log, "k", 3), m = note(log, "m", 4))
        return string(log)
    end
    # The call of a value.
    struct Adder
        base::Int
    end
    function (adder::Adder)(a::Int, b::Int)
        return adder.base + a * b
    end
    function call_with(f, a, b)
        values = (a, b)
        return f(values...)
    end
    function run_later(f, a, b)
        return f(a, b)
    end
    function add_later(base::Int)
        values = (1, 2)
        return run_later((a, b) -> a + b + base, values...)
    end
    # Constructors.
    struct Point
        x::Int
        y::Float64
    end
    struct Couple{T}
        a::T
        b::T
    end
    # A method of the program for a function of the language.
    struct Stack
        items::Vector{Int}
    end
    function Base.push!(stack::Stack, item::Int)
        push!(stack.items, item)
        return stack
    end
    # Calls that give no value, that throw, and that call themselves.
    function add_item(log::Vector{Int}, item::Int)
        push!(log, item)
        return
    end
    function list_items()
        log = Int[]
        values = (log, 5)
        add_item(values...)
        return log
    end
    function fail(x::Int)
        if x > 0
            error(("too large",)...)
        end
        return x
    end
    function count_down(a::Int, b::Int)::Int
        if a == 0
            return b
        end
        return count_down((a - 1, b + 1)...)
    end
    """

const SPREAD_CALLS = [
    "pair((1, 2)...)", "pair((1,)...)", "pair(()...)", "pair(1, (2,)...)", "pair((1,)..., 2)", "pair((1,)..., (\"a\",)...)", "pair(()..., 1, ()..., 2)", "pair(5...)", "pair('a'..., 6...)",
    "pair((hide(1), 2)...)", "pair((hide(1),)...)", "pair((hide(\"a\"),)...)", "pair((x = 1, y = 2)...)",
    "gather((1, 2)...)", "gather(1, (2, 3)..., 4)", "gather((\"a\", hide(2))..., 5)", "fill_three((1,)...)", "fill_three((1, 2)...)", "fill_three((1, 2)..., 4)",
    "draw((1,)...)", "draw((1,)...; k = 2)", "draw((1, 2)...; m = 3, k = \"a\")", "draw(1, (4,)...; m = hide(3))", "draw(1, (4,)...; m = hide(\"a\"))", "draw((1,)..., k = 2)", "list_order()",
    "same((1, 2)...)", "same((hide(1), hide(2))...)", "same((hide(1), hide(\"a\"))...)",
    "Adder(3)((1, 2)...)", "call_with(pair, 1, 2)", "call_with((a, b) -> a - b, 5, 3)", "call_with(Adder(2), 1, 4)", "call_with(+, 1, 4)", "call_with(hide(pair), 1, 4)", "add_later(4)",
    "Point((1, 2)...).y", "Couple((1, 2)...).b", "Couple{Int}((1, 2)...).b", "Point((hide(1), hide(2.0))...).x", "Point((1.5, 2)...)",
    "string((1, \"a\", 'b')...)", "length(((1, 2),)...)", "ncodeunits((\"abc\",)...)", "iterate(([4, 5], 2)...)", "Int((2.0,)...)",
    "push!((Stack([5]), 2)...).items", "list_items()", "fail(0)", "fail(1)", "count_down(5, 0)"]

@testset "a call with a list whose count the compiler knows" begin
    @test find_call_differences(SPREAD_METHODS, SPREAD_CALLS) == []
end

const SPREAD_ERRORS = [
    "return pair((1, 2, 3)...)" => "there is no pair(Int, Int, Int); pair exists as pair(), pair(Any, Any), pair(Int)",
    "return draw((1,)...; j = 1)" => "draw(Any) has no keyword j",
    "return same((1, \"a\")...)" => "there is no same(Int, String); same exists as same(#1, #1)",
    "return Point((1,)...)" => "Point has 2 fields, it gets 1 values",
    "error((\"a\", 1)...)" => "`error` needs 1 values",
    "return pair(nothing...)" => "`...` needs a tuple, an array, a text, a character or a number, nothing gives Nothing"]

@testset "the errors of a call with a list" begin
    @test [body => found for (body, expected) in SPREAD_ERRORS for found in [find_body_errors(body, SPREAD_METHODS)] if found != [expected]] == []
end
