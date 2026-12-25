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
function find_call_differences(methods, calls; known_text = "")
    differences = find_differences(VALUES_START * methods * make_runs(calls), ["run_$index" => "" for index in eachindex(calls)]; known_text)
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
    # A closure with a default value takes two counts.
    function fill_closure(a, row::Tuple{Int})
        fill = (first, second = first, third = 3) -> (first, second, third)
        return fill(a, row...)
    end
    function call_row(f, row::Tuple{Int})
        return f(row...)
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
    "call_with((a, b, c = a) -> (a, b, c), 1, 4)", "call_with(hide((a, b = 2) -> (a, b)), 1, 4)", "call_with((a = 1) -> a, 1, 4)",
    "fill_closure(1, (2,))", "call_row((a, b = 2) -> (a, b), (1,))", "call_row(hide((a = 0, b = a) -> (a, b)), (1,))", "call_row((a, b, c = 3) -> (a, b, c), (1,))",
    "Point((1, 2)...).y", "Couple((1, 2)...).b", "Couple{Int}((1, 2)...).b", "Point((hide(1), hide(2.0))...).x", "Point((1.5, 2)...)",
    "string((1, \"a\", 'b')...)", "length(((1, 2),)...)", "ncodeunits((\"abc\",)...)", "iterate(([4, 5], 2)...)", "Int((2.0,)...)",
    "push!((Stack([5]), 2)...).items", "list_items()", "fail(0)", "fail(1)", "count_down(5, 0)"]

@testset "a call with a list whose count the compiler knows" begin
    @test find_call_differences(SPREAD_METHODS, SPREAD_CALLS) == []
    pairs = ["pair((1 => 2)...)", "pair((1 => \"a\")...)", "pair(hide(1 => 2)...)", "gather(3, (1 => 2)..., hide(4 => 5)...)"]
    @test find_call_differences(SPREAD_METHODS, pairs; known_text = PAIR_TEXT) == []
end

const SPREAD_ERRORS = [
    "return pair((1, 2, 3)...)" => "there is no pair(Int, Int, Int); pair exists as pair(), pair(Any, Any), pair(Int)",
    "return draw((1,)...; j = 1)" => "draw(Any) has no keyword j",
    "return same((1, \"a\")...)" => "there is no same(Int, String); same exists as same(#1, #1)",
    "return Point((1,)...)" => "Point has 2 fields, it gets 1 values",
    "error((\"a\", 1)...)" => "`error` needs 1 values",
    "return pair(nothing...)" => "`...` needs a tuple, a pair, an array, a text, a character or a number, nothing gives Nothing"]

@testset "the errors of a call with a list" begin
    @test [body => found for (body, expected) in SPREAD_ERRORS for found in [find_body_errors(body, SPREAD_METHODS)] if found != [expected]] == []
end

# Lists whose count only the run knows. `pass(…)` gives a call each number of values.
const LIST_METHODS = """
    function pair(a, b)
        return (a, b)
    end
    function pair(a::Int)
        return "one number"
    end
    function pair()
        return "none"
    end
    function pass_pair(items...)
        return pair(items...)
    end
    # The order of the methods.
    function choose(a::Int, rest::Int...)
        return (1, a, rest)
    end
    function choose(a::Int, rest...)
        return (2, a, rest)
    end
    function choose(rest...)
        return (3, rest)
    end
    function choose(a::Int, b::Int, c::Int)
        return (4, a, b, c)
    end
    function choose(a::String, b::String, rest::String...)
        return (5, a, b, rest)
    end
    function pass(items...)
        return choose(items...)
    end
    # Default values and keywords.
    function fill_three(a, b = 2, c...)
        return (a, b, c)
    end
    function pass_three(items...)
        return fill_three(items...)
    end
    function draw(a, rest::Int...; k = 5, m::Int = 6)
        return (a, rest, k, m)
    end
    function draw(a::String; k = 1)
        return (a, k)
    end
    function pass_drawn(items...)
        return draw(items...; k = 2)
    end
    function draw_all(items, m)
        return draw(items...; m)
    end
    # The call of a struct, and functions as values.
    struct Adder
        base::Int
    end
    function (adder::Adder)(a::Int, b::Int...)
        return (adder.base + a, b)
    end
    function (adder::Adder)()
        return adder.base
    end
    function call_none(f)
        return f()
    end
    function call_two(f, a, b)
        return f(a, b)
    end
    function call_seven(f, a, b, c, d, e, g, h)
        return f(a, b, c, d, e, g, h)
    end
    # A loop over a value of the program, a recursion, and calls that give no value.
    struct Row
        cells::Vector{Int}
    end
    function Base.iterate(row::Row, state...)
        return iterate(row.cells, state...)
    end
    function list_cells(row::Row)
        cells = Any[]
        for cell in row
            push!(cells, cell)
        end
        return cells
    end
    function count_all(first, rest...)::Int
        return 1 + count_all(rest...)
    end
    function count_all()::Int
        return 0
    end
    function add_items(log::Vector{Int}, items::Int...)
        for item in items
            push!(log, item)
        end
        return
    end
    function list_items(items...)
        log = Int[]
        add_items(log, items...)
        return log
    end
    # The values of a call that no method takes.
    function take_one(a::Int)
        return a
    end
    function list_refused(items...)
        try
            return take_one(items...)
        catch exception
            if exception isa MethodError
                return exception.args
            end
        end
        return "another exception"
    end
    function list_refused_by(adder::Adder, items...)
        try
            return adder(items...)
        catch exception
            if exception isa MethodError
                return exception.args
            end
        end
        return "another exception"
    end
    function make_numbers(count::Int)
        numbers = Int[]
        for number in 1:count
            push!(numbers, number)
        end
        return numbers
    end
    """

const LIST_CALLS = [
    "pair([1, 2]...)", "pair([1]...)", "pair(Int[]...)", "pair(1, [2]...)", "pair([1]..., [\"a\"]...)", "pair([1, 2, 3]...)", "pair([\"a\"]...)", "pair(\"ab\"...)", "pair(hide((1, 2))...)",
    "pair(hide([1.5])...)", "pair(hide(7)...)", "pair(hide(\"é\")...)", "pass_pair()", "pass_pair(1)", "pass_pair(1, 'a')", "pass_pair(1, 2, 3)",
    "pass()", "pass(1)", "pass(1, 2)", "pass(1, 2, 3)", "pass(1, 2, 3, 4)", "pass(1, 2, 3, \"a\")", "pass(1, 'a')", "pass('a')", "pass(\"a\", \"b\")", "pass(\"a\")", "pass(\"a\", \"b\", \"c\")",
    "pass(\"a\", \"b\", 1)", "pass(\"a\", \"b\", \"c\", \"d\", 'e')", "choose([1, 2, 3, 4]...)", "choose(1, [2.5]...)", "choose(\"a\", [\"b\"]..., \"c\", [1]...)", "choose((1, 2)..., [3]...)",
    "pass_three(1)", "pass_three(1, 3)", "pass_three(1, 3, 4, 5)", "pass_three()",
    "pass_drawn(1)", "pass_drawn(1, 2, 3)", "pass_drawn(\"a\")", "pass_drawn(\"a\", 4)", "pass_drawn()", "draw_all([1, 2], 7)", "draw_all([\"a\"], 7)", "draw_all((1, 2), hide(5))",
    "draw_all([1], hide(\"a\"))", "Adder(3)([1, 2]...)", "Adder(3)(Int[]...)", "Adder(3)([1.5]...)", "Adder(3)(1, Any[2, 5, 6]...)", "Adder(3)(1, Any[2, 5, 'a']...)",
    "call_none(choose)", "call_none(pair)", "call_two(choose, 1, 'a')", "call_two(fill_three, 1, 2)", "call_seven(choose, 1, 2.5, 'a', \"b\", nothing, true, [1])", "call_seven(fill_three, 1, 2, 3, 4, 5, 6, 7)",
    "call_seven(pair, 1, 2, 3, 4, 5, 6, 7)", "call_seven(Adder(4), 1, 2, 3, 4, 5, 6, 7)", "call_seven(Adder(4), 1, 2, 3, 4, 5, 6, 'c')", "call_seven(hide(choose), 1, 2, 3, 4, 5, 6, 7)",
    "list_cells(Row([4, 5]))", "iterate(Row([4, 5]), 2)", "iterate(Row([4, 5]), 3)", "count_all(1, 'a', \"b\", 2.5)", "list_items(5, 6)", "list_items()",
    "list_refused(1)", "list_refused()", "list_refused(\"a\")", "list_refused(1, 2)", "list_refused(1, \"a\", 'b', nothing, [2.5], (3, \"c\"))", "list_refused_by(Adder(1), 2, 3)",
    "list_refused_by(Adder(1), 2, \"a\", 4)",
    "list_items(1, 'a')", "length(pass_three(make_numbers(1000)...)[3])", "pass_three(pass_three(1, 2, 3)...)"]

@testset "a call with a list whose count only the run knows" begin
    @test find_call_differences(LIST_METHODS, LIST_CALLS) == []
end

const LIST_ERRORS = [
    "return string(make_numbers(x)...)" => "the call of `string` with a list whose count only the run knows is not in the language yet",
    "return no_such(make_numbers(x)...)" => "there is no function or struct no_such",
    "return no_such(x, make_numbers(x)...; width = 1)" => "there is no function or struct no_such",
    "return no_such((1, 2)...)" => "there is no function or struct no_such",
    "return (a -> a)(make_numbers(x)...)" => "the call of a value with a list whose count only the run knows is not in the language yet"]

@testset "the errors of a call with a list whose count only the run knows" begin
    @test [body => found for (body, expected) in LIST_ERRORS for found in [find_body_errors(body, LIST_METHODS)] if found != [expected]] == []
    # The own check of a method with type parameters finds a missing function too.
    @test find_added_errors("function f(items::Vector{T}) where {T}\n    return no_such(items...)\nend\n") == ["there is no function or struct no_such"]
    # A struct with an error blocks the call, and has the only message.
    @test find_added_errors("struct Wrong\n    item::NoSuch\nend\nfunction f(items::Vector{Int})\n    return Wrong(items...)\nend\n") == ["there is no type NoSuch"]
end

# Methods that share some lists and where none wins. The run ends only for such a list, and Julia throws a `MethodError` there or has a winner by a rule that the language does not have.
const SHARED_LISTS = """
    function mark(items::Int...)
        return (1, items)
    end
    function mark(items::String...)
        return (2, items)
    end
    function pass_marks(items...)
        return mark(items...)
    end
    function rate(a, items::Int...)
        return (1, a, items)
    end
    function rate(a::Int, items...)
        return (2, a, items)
    end
    function pass_rates(items...)
        return rate(items...)
    end
    """
const NO_WINNER = ", and none of them accepts fewer types; Julia can prefer one of them, and the language does not know which one"
const SHARED_CALLS = [
    "pass_marks()" => "the call mark() fits mark(Vararg{Int}) and mark(Vararg{String})", "mark(Int[]...)" => "the call mark() fits mark(Vararg{Int}) and mark(Vararg{String})",
    "pass_rates(1, 2, 3)" => "a list fits rate(Any, Vararg{Int}) and rate(Int, Vararg{Any})", "rate(1, [2, 3]...)" => "a list fits rate(Any, Vararg{Int}) and rate(Int, Vararg{Any})"]

@testset "a list that fits two methods where none wins" begin
    calls = ["pass_marks(1, 2)", "pass_marks(\"a\")", "pass_marks(1, \"a\")", "mark([1]...)", "mark([\"a\", \"b\"]...)", "mark(Any[1, 2.5]...)", "pass_rates(1, 'a', 2)", "pass_rates('a', 1, 2)",
             "pass_rates('a', 'b', 1)", "pass_rates()", "rate(\"a\", [2, 3]...)"]
    @test find_call_differences(SHARED_LISTS, calls) == []
    program = compile_program(VALUES_START * SHARED_LISTS * make_runs(first.(SHARED_CALLS)))
    results = run_calls(program, ["run_$index" => "" for index in eachindex(SHARED_CALLS)])
    @test [result.text for result in results] == [expected * NO_WINNER for (_, expected) in SHARED_CALLS]
    # No `catch` takes such an end.
    @test all(result -> result.outcome == Giulia.stopped, results)
end

# Constructors with types in braces that take each number of values, in the struct and outside.
const CONSTRUCTOR_METHODS = """
    struct Frame{A, B}
        first::A
        second::B
    end
    function Frame(first)
        return Frame(first, "none")
    end
    function Frame{Int,String}(items...)
        return Frame(items...)
    end
    # In the struct, with a type parameter.
    struct Shelf{T}
        cells::Vector{T}
        function Shelf{T}(cells...) where {T}
            items = T[]
            for cell in cells
                push!(items, cell)
            end
            return new(items)
        end
    end
    # In the struct, for one type.
    struct Count{T}
        value::T
        function Count{Int}(items::Int...)
            return new{Int}(length(items))
        end
    end
    # Beside methods with a fixed count of values and with default values.
    struct Span{T}
        first::T
        count::Int
    end
    function Span{Int}(first::Int, others::Int...)
        return Span(first, 1 + length(others))
    end
    function Span{Int}(first::Int, count::Int)
        return Span(first, 100 + count)
    end
    function Span{String}(first::Int, count::Int = 7)
        return Span(string(first), count)
    end
    function Span{Float64}(; count::Int = 2)
        return Span(1.5, count)
    end
    function Span{Bool}(items...; more::Int = 5)
        return Span(length(items) > 1, length(items) + more)
    end
    function fill_shelf(value::T, other) where {T}
        return Shelf{T}(value, other)
    end
    function fill_shelf(value::T) where {T}
        return Shelf{T}(value)
    end
    function fill_type(::Type{T}, value) where {T}
        return Shelf{T}(value, value, value)
    end
    function has_shelf(value)
        return hasmethod(fill_shelf, Tuple{typeof(value)})
    end
    function make_empty(::Type{T}) where {T}
        return Shelf{T}()
    end
    function fill_frame(items...)
        return Frame{Int,String}(items...)
    end
    """

const CONSTRUCTOR_CALLS = [
    "Frame{Int,String}(1).second", "Frame{Int,String}(\"a\").first", "Frame{Int,String}()", "Frame{Int,String}(1, 2, 3)", "Frame{Int,String}(hide(1)).second",
    "Frame{Int,String}(1, hide(2)).second", "Frame{Int,Int}(1, 2).second", "Frame{Int,String}([3]...).second", "Frame{Int,String}((hide(1), 2)...).second",
    "fill_frame(1).second", "fill_frame(hide(1)).second", "fill_frame(1, 2, 3)", "fill_frame()", "Shelf{Int}().cells", "Shelf{Int}(1).cells", "Shelf{Int}(1, 2, 3).cells",
    "Shelf{String}(\"a\", \"b\").cells", "Shelf{Int}(\"a\").cells", "Shelf{Any}(1, \"a\").cells", "Shelf{Int}(hide(1), 2).cells",
    "Shelf{Int}(hide(1), hide(\"a\")).cells", "Shelf{Int}((1, 2)...).cells", "fill_shelf(1).cells", "fill_shelf(1, 2).cells", "fill_shelf(\"a\", 2).cells",
    "fill_shelf(hide(1), 2).cells", "fill_shelf(hide(\"a\"), \"b\").cells", "fill_shelf(hide(1), \"b\").cells", "fill_type(Int, 1).cells",
    "fill_type(String, \"a\").cells", "fill_type(Any, hide(1)).cells", "fill_type(typeof(hide(1)), 4).cells", "fill_type(Int, \"a\").cells", "make_empty(String).cells",
    "make_empty(typeof(hide(1))).cells", "Count{Int}().value", "Count{Int}(1).value", "Count{Int}(1, 2, 3).value", "Count{Int}(hide(1), hide(2)).value",
    "Span{Int}(1).count", "Span{Int}(1, 2).count", "Span{Int}(1, 2, 3).count", "Span{Int}(hide(1), hide(2)).count", "Span{Int}(hide(1)).count",
    "Span{Int}(hide(1), 2, hide(3)).count", "Span{String}(4).first", "Span{String}(4, 5).count", "Span{String}(hide(4)).count", "Span{String}(\"a\", 5).count",
    "Span{Float64}().count", "Span{Float64}(; count = 8).count", "Span{Bool}().count", "Span{Bool}(1, 2, 3).count", "Span{Bool}(1; more = 1).count",
    "Span{Bool}(hide(1), 2; more = hide(3)).count", "hasmethod(fill_shelf, Tuple{Int,String})", "hasmethod(fill_frame, Tuple{Int,Int,Int})", "has_shelf(hide(1))",
    "has_shelf(\"a\")"]

@testset "a constructor with types in braces that takes each number of values" begin
    @test find_call_differences(CONSTRUCTOR_METHODS, CONSTRUCTOR_CALLS) == []
end

# Julia takes `Frame{Int,String}(items...)` for two values, because the constructor of the struct is a method for each `Frame{A,B}`. The language does not know this rule.
const CONSTRUCTOR_ERRORS = [
    "return Frame{Int,String}(1, \"a\")" => "the call Frame{Int,String}(Int, String) fits Frame{Int,String}(Vararg{Any}) and Frame{Int,String}(Int, String), and none of them accepts fewer " *
                                            "types; write a method for Frame{Int,String}(Int, String), or make one of them narrower",
    "return Count{Int}(\"a\")" => "there is no Count{Int}(String); Count{Int} exists as Count{Int}(Vararg{Int})",
    "return Count{String}(1)" => "there is no Count{String}(Int); Count{String} exists as Count{Int}(Vararg{Int})",
    "return Shelf{Int}([1, 2]...)" => "the call of Shelf{#1}(Vararg{Any}) with a list whose count only the run knows is not in the language yet: the method has a type parameter or an " *
                                      "argument for one type"]

@testset "the errors of a call of a constructor with types in braces" begin
    @test [body => found for (body, expected) in CONSTRUCTOR_ERRORS for found in [find_body_errors(body, CONSTRUCTOR_METHODS)] if found != [expected]] == []
    # The same limit for a call whose types only the run knows.
    methods = CONSTRUCTOR_METHODS * "function run_open(first, second)\n    return Frame{Int,String}(first, second)\nend\n"
    (_, _, result) = only(find_call_differences(methods, ["run_open(1, \"a\").second"]))
    @test result.outcome == Giulia.stopped && endswith(result.text, NO_WINNER)
end
