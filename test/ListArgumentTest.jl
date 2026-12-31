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

# In Julia, `texts::Vararg{String,N}` takes the same values as `texts::String...`, and `N` is their count.
const COUNTED_METHODS = """
    stop_inside(texts::Vararg{String,N}) where {N} = error(string("Internal error: ", texts[1]))
    count_texts(texts::Vararg{String,N}) where {N} = N
    function name_count(first::Int, texts::Vararg{String,N}; size = 1) where {N}
        find = other -> N + other
        if N == 0
            return "none"
        end
        return string(N, " ", first, " ", size, " ", texts, " ", find(1))
    end
    function add_counted(items::Vararg{Int,N}) where {N}
        requires(length(items) > 0)
        return count_all(items...) + N
    end
    count_all(items::Vararg{Int}) = length(items)
    keep_texts(items::Vararg) = items
    count_equal(items::Vararg{T,N}) where {T,N} = N
    count_nameless(::Int, ::Vararg{Any,N}) where {N} = "a number and others"
    """
const COUNTED_CALLS = ["stop_inside(\"a\", \"b\")", "count_texts()", "count_texts(\"a\", \"b\")", "count_texts(hide(1))", "count_texts(\"a\", hide(\"b\"), \"c\")", "count_texts([\"a\", \"b\"]...)", "name_count(1)",
                       "name_count(1, \"a\", \"b\"; size = 3)", "name_count(hide(1), hide(\"a\"))", "name_count(hide(\"a\"))", "add_counted(1, 2, 3)", "count_all()", "keep_texts(1, \"a\")", "count_equal(1, 2)",
                       "count_equal(hide(1), \"a\")", "count_nameless(1)", "count_nameless(1, 2, \"a\")", "hasmethod(count_texts, Tuple{String,String})", "hasmethod(count_texts, Tuple{Int})"]

@testset "an argument with the type Vararg{T,N}" begin
    @test find_call_differences(COUNTED_METHODS, COUNTED_CALLS) == []
    # A second type with the count needs a comparison of the counts.
    for text in ("function f(first::NTuple{N,Int}, items::Vararg{Int,N}) where {N}\n    return 1\nend\n", "function f(items::Vararg{Int,2})\n    return 1\nend\n",
                 "function f(items::Vararg{Int,N}) where {N}\n    return Val{N}\nend\n")
        message = only(Compiler.read_definitions(text, Compiler.make_program().names).error_messages)
        @test (text, contains(message, "write each other argument as `items::Int...`")) == (text, true)
    end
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
    # The errors have the order of their places in the text.
    @test find_added_errors("function f(items::T...) where {T}\n    empty = T[]\n    return absent_size\nend\n") ==
          ["a call can leave T without a type, and this place uses it", "there is no variable or constant absent_size"]
    @test find_added_errors("function f(a::T, b::T, items::Vector{T}...) where {T}\n    return 1\nend\n") ==
          ["T is the type of two arguments, and stands in braces only in an argument with `...`. A call without a value there is not in the language yet; write another argument with T " *
           "in braces, or a method for this call"]
end

const DECLARED_METHODS = """
    mutable struct Counter
        total::Int
    end
    abstract type Action end
    struct Keep <: Action end
    struct Change <: Action end
    # The call of `act!` selects its method when the program runs, so the run checks each declaration.
    function act!(action::Keep, items::Vector{Int})
        return items[1]
    end
    function act!(action::Change, items::Vector{Int})
        items[1] = items[1] + 5
        return items[1]
    end
    function find_action(text::String)::Action
        if text == ""
            return Keep()
        end
        return Change()
    end
    function read_lists(action::Action, lists::Vector{Int}...)
        declares(reads_only)
        return act!(action, lists[2])
    end
    function count_lists!(action::Action, counter::Counter, lists...)
        declares(writes, counter)
        counter.total = length(lists)
        return act!(action, [1])
    end
    function change_lists!(action::Action, lists::Vector{Int}...)
        declares(writes, lists)
        return act!(action, lists[1])
    end
    function read_unnamed(action::Action, count::Int, ::Vector{Int}...)
        declares(reads_only)
        return act!(action, [count])
    end
    function add_positive(first::Int, others::Int...)
        requires(first > 0)
        requires(length(others) < 2)
        return first + length(others)
    end
    """

const DECLARED_RUNS = ["read_lists(find_action(text), [1], [2])", "count_lists!(find_action(text), Counter(0), [1], 2)", "change_lists!(find_action(text), [1], [2])",
                       "read_unnamed(find_action(text), 3, [1])", "add_positive(1, 2)", "add_positive(ncodeunits(text), 2)", "add_positive(1, 2, 3)"]

@testset "a declaration of a method that takes each number of values" begin
    runs = join("function run_$index(text::String)::String\n    return string($call)\nend\n" for (index, call) in enumerate(DECLARED_RUNS))
    @test find_differences(VALUES_START * DECLARED_METHODS * runs, ["run_$index" => text for index in eachindex(DECLARED_RUNS) for text in ("", "a")]) == []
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
        length(log) == 1 && add_item(values...)
        length(log) == 1 || add_item(log, (6,)...)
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
    "(+)((1, 2)...)", "(+)(1, (2, 3.5)...)", "(-)((5,)...)", "(-)((5, 3)...)", "(÷)((7, 0)...)", "(%)((-7, 3)...)", "(<)((hide(1), 2)...)", "(==)((1, hide(1.0))...)", "(!)((true,)...)", "(+)((1, hide(\"a\"))...)",
    "+((1, 2)...)", "+(1, (2, 3.5)...)", "-((5,)...)", "-((5, 3)...)", "-((5, 3)...)^2 + 1", "*(2, (3,)...)", "<((hide(1), 2)...)", "!((true,)...)", "+((1, hide(\"a\"))...)",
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
    "throw((\"a\", 1)...)" => "`throw` needs 1 values",
    "return (+)(()...)" => "`+` needs two values",
    "return (-)([1, 2]...)" => "the call of `-` with a list whose count only the run knows is not in the language yet",
    "return -([1, 2]...)" => "the call of `-` with a list whose count only the run knows is not in the language yet",
    "return pair(nothing...)" => "`...` needs a tuple, a pair, an array, a text, a character, a number or a value with an `iterate`, nothing gives Nothing"]

@testset "the errors of a call with a list" begin
    @test [body => found for (body, expected) in SPREAD_ERRORS for found in [find_body_errors(body, SPREAD_METHODS)] if found != [expected]] == []
    # An operator that is no function has its error in the reader.
    @test_throws "`===((1, 2)...)`: the call of `===` with a list is not in the language yet; give it each value" find_body_errors("return ===((1, 2)...)", SPREAD_METHODS)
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
    function stop_always()
        error("always")
    end
    function stop_rest(first, rest...)
        error(string("stopped at ", first))
    end
    function call_for_text(action::F, parts::Vector{Any})::String where {F<:Function}
        return action(parts...)
    end
    """

const LIST_CALLS = [
    "stop_always(Any[]...)", "stop_always(Any[1]...)", "stop_rest([1, 2]...)", "stop_rest(Any[]...)", "call_for_text(stop_always, Any[])", "call_for_text(stop_always, Any[1])", "call_for_text(stop_rest, Any[1])",
    "call_for_text(stop_rest, Any[])", "call_for_text(hide(stop_always), Any[])", "call_for_text(() -> error(\"a closure\"), Any[])", "call_for_text(string, Any[1, 'a'])",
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
    "list_items(1, 'a')", "length(pass_three(make_numbers(1000)...)[3])", "pass_three(pass_three(1, 2, 3)...)", "(a -> a)([3]...)", "(a -> a)([1, 2]...)", "((a, b) -> a + b)(1, [2]...)"]

@testset "a call with a list whose count only the run knows" begin
    @test find_call_differences(LIST_METHODS, LIST_CALLS) == []
end

const LIST_ERRORS = [
    "return div(make_numbers(x)...)" => "the call of `div` with a list whose count only the run knows is not in the language yet",
    "return no_such(make_numbers(x)...)" => "there is no function or struct no_such",
    "return no_such(x, make_numbers(x)...; width = 1)" => "there is no function or struct no_such",
    "return no_such((1, 2)...)" => "there is no function or struct no_such"]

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
const NO_WINNER = ", and none of them accepts fewer types"
const SHARED_CALLS = [
    "pass_marks()" => "the call mark() fits mark(Vararg{Int}) and mark(Vararg{String})", "mark(Int[]...)" => "the call mark() fits mark(Vararg{Int}) and mark(Vararg{String})",
    "pass_rates(1, 2, 3)" => "a list fits rate(Any, Vararg{Int}) and rate(Int, Vararg{Any})", "rate(1, [2, 3]...)" => "a list fits rate(Any, Vararg{Int}) and rate(Int, Vararg{Any})"]

@testset "a list that fits two methods where none wins" begin
    calls = ["pass_marks(1, 2)", "pass_marks(\"a\")", "pass_marks(1, \"a\")", "mark([1]...)", "mark([\"a\", \"b\"]...)", "mark(Any[1, 2.5]...)", "pass_rates(1, 'a', 2)", "pass_rates('a', 1, 2)",
             "pass_rates('a', 'b', 1)", "pass_rates()", "rate(\"a\", [2, 3]...)"]
    @test find_call_differences(SHARED_LISTS, calls) == []
    program = compile_program(VALUES_START * SHARED_LISTS * make_runs(first.(SHARED_CALLS)))
    results = run_calls(program, ["run_$index" => "" for index in eachindex(SHARED_CALLS)])
    @test [result.text for result in results] == [NO_WINNER_FACT * expected * NO_WINNER for (_, expected) in SHARED_CALLS]
    # No `catch` takes such an end.
    @test all(result -> result.outcome == Giulia.stopped, results)
end

# Two methods with a part that repeats, where one part is a union. Julia compares each member of the union: a type that is a member itself is not more specific, so the places before it decide.
const UNION_ORDERS = """
    struct Score <: AbstractVector{Int}
        size::Int
    end
    function name(first, rest::String...)
        return 1
    end
    function name(items::Union{Int,String}...)
        return 2
    end
    function grow(first::Integer, rest::Int...)
        return 1
    end
    function grow(first::Int, rest::Union{Int,String}...)
        return 2
    end
    function meet(first, second::Union{Int,Nothing}, rest::Int...)
        return 1
    end
    function meet(items::Union{Int,Nothing}...)
        return 2
    end
    function pair(first::Union{Int,String}, second, rest::Int...)
        return 1
    end
    function pair(first::Int, rest::Union{Int,Nothing}...)
        return 2
    end
    function wide(first, rest::Union{Int,String}...)
        return 1
    end
    function wide(items::Union{Int,String,Nothing}...)
        return 2
    end
    # A type parameter without a limit counts as `Any` in a method where no part repeats.
    function free(first::A, second::B) where {A, B}
        return 1
    end
    function free(first::Int, rest::Int...)
        return 2
    end
    function half(first::A, second::Int) where {A}
        return 1
    end
    function half(items::Int...)
        return 2
    end
    # `Box` is below a member of the union, and `Score` has the name `AbstractVector` above it. Julia has no winner.
    function draw(first, rest::Box...)
        return 1
    end
    function draw(items::Union{Shape,Nothing}...)
        return 2
    end
    function list(first, rest::Score...)
        return 1
    end
    function list(first::Int, rest::AbstractVector{String}...)
        return 2
    end
    """
const UNION_ORDER_NAMES = ["name", "grow", "meet", "pair", "wide", "free", "half"]
const NO_ORDER_NAMES = ["draw", "list"]
const UNION_ORDER_VALUES = ["1", "1, 2", "1, 2, 3", "\"a\"", "\"a\", \"b\"", "1, \"b\"", "\"a\", 2", "nothing", "nothing, 1", "1, nothing", "1, nothing, 2", "Box(1)", "Box(1), Box(2)", "Box(1), Ring(2)",
                            "nothing, Box(1)", "1, Score(1)", "'a', 1", "'a', \"b\""]

"A method `pass_name` with a list, and a method `hidden_name` that knows no type of its values, for each name."
make_open_callers(names) = join("""
    function pass_$name(items...)
        return $name(items...)
    end
    function hidden_$name(items...)
        if length(items) == 1
            return $name(hide(items[1]))
        elseif length(items) == 2
            return $name(hide(items[1]), hide(items[2]))
        end
        return $name(hide(items[1]), hide(items[2]), hide(items[3]))
    end
    """ for name in names)

@testset "the order of two methods whose part that repeats is a union" begin
    methods = UNION_ORDERS * make_open_callers([UNION_ORDER_NAMES; NO_ORDER_NAMES])
    make_calls(names) = ["$call($values)" for name in names for call in ("pass_$name", "hidden_$name") for values in UNION_ORDER_VALUES]
    @test find_call_differences(methods, make_calls(UNION_ORDER_NAMES)) == []
    # Where Julia throws a `MethodError` because none of the two wins, the run can end with the reason.
    differences = find_call_differences(methods, make_calls(NO_ORDER_NAMES))
    @test filter(((_, expected, result),) -> expected[2] != "MethodError" || !is_no_winner(result.text), differences) == []
    # The compiler knows each type, and the call has a winner.
    exact = ["name(1)", "name(\"a\")", "name(\"a\", \"b\")", "name(\"a\", 2)", "grow(1)", "grow(1, 2)", "meet(1, nothing)", "meet(nothing, 1, 2)", "pair(1, 2)", "pair(1, 2, 3)", "wide(1)", "wide(1, \"b\")", "free(1, 2)", "free(1, \"b\")", "half(1, 2)", "half(\"a\", 2)"]
    @test find_call_differences(UNION_ORDERS, exact) == []
end

# "3" wins against "2", which wins against "4", and "3" and "4" have no order.
const CIRCLE_ORDERS = """
    function order(first)
        return 2
    end
    function order(first::Union{Int,Nothing}, rest::T...) where {T}
        return 3
    end
    function order(first, rest::Vector...)
        return 4
    end
    """

@testset "a method wins only against each other method that fits" begin
    @test find_call_differences(CIRCLE_ORDERS, ["order(\"a\")", "order(hide(\"a\"))", "order(\"a\", [1])", "order(1, 2)"]) == []
    errors = find_added_errors("function f()\n    return order(nothing)\nend\n", CIRCLE_ORDERS)
    @test length(errors) == 1 && contains(errors[1], "the call order(Nothing) fits ")
    result = only(run_calls(compile_program(VALUES_START * CIRCLE_ORDERS * make_runs(["order(hide(nothing))"])), ["run_1" => ""]))
    @test contains(result.text, "the call order(Any) fits order(Any, Vararg{Vector}) and order(Union{Nothing,Int}, Vararg{#1}) with the types of its values, and none of them accepts fewer types")
end

# A type with a type parameter in its braces decides as each other type, when no other argument names the type parameter. The methods of `step` are those of a loop over a rule with a test: the
# library has two, and a program has one of its own that takes each number of states.
const PARAMETER_ORDERS = """
    struct Turned{I}
        items::I
    end
    struct Rule{F,I}
        test::F
        items::I
    end
    function step(rule::Rule{F,I}) where {F, I}
        return 1
    end
    function step(rule::Rule{F,I}, state::S) where {F, I, S}
        return 2
    end
    function step(rule::Rule{F,Turned{T}}, state...) where {F, T<:Union{Box,Ring}}
        return 3
    end
    function limit(items::Vector{T}) where {T}
        return 1
    end
    function limit(items::Vector{T}, rest::Any...) where {T<:Shape}
        return 2
    end
    function limit(items::A, first::Int) where {T, A<:AbstractVector{T}}
        return 3
    end
    # The two arguments share a type parameter, and Julia finds no winner for a `Vector{Int}` and an `Int`.
    function share(items::Vector{T}, item::T) where {T}
        return 1
    end
    function share(items::Vector{Int}, rest::Any...)
        return 2
    end
    """

@testset "a type parameter that one argument names is no reason for two methods without a winner" begin
    rules = ["Rule(1, Turned(Box(1)))", "Rule(1, Turned(Ring(1)))", "Rule(1, Turned(2))", "Rule(1, Box(1))", "hide(Rule(1, Turned(Box(1))))", "hide(Rule(1, Turned(2)))"]
    calls = [["step($rule)" for rule in rules]; ["step($rule, 1)" for rule in rules]; ["step($rule, (1, 2)...)" for rule in rules[1:2]];
             ["limit($items)" for items in ("[1]", "[Box(1)]", "hide([1])", "hide([Box(1)])", "Shape[Box(1)]")]; "limit([1], 1)"; "limit([Box(1)], \"a\")"; "limit([Box(1)], 1, 2)";
             "share([\"a\"], \"b\")"; "share([1])"; "share([1], \"a\")"; "share([1], 1, 2)"]
    @test find_call_differences(PARAMETER_ORDERS, calls) == []
end

# For a list with one element, the first method is possible for the names of the types, and it does not fit: `Box` and `Int` give `T` two types.
const EMPTY_LISTS = """
    function drain(first::Union{T,Nothing}, second::T, rest::Tuple{Int,Int}...) where {T}
        return 1
    end
    function drain(first::Vector, second::Union{Int,String})
        return 2
    end
    function drain(first::Shape)
        return 3
    end
    function drain()
        return 4
    end
    """

@testset "a call with a list whose elements fit no method for some counts" begin
    @test find_call_differences(EMPTY_LISTS, ["drain(Box(1), Int[]...)", "drain(Box(1), [1]...)", "drain(Int[]...)", "drain([1], [2]...)", "drain([1], Int[]...)", "drain(Box(1), Int[]..., ()...)"]) == []
end
