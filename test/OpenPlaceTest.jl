# A value of an open type at a place that needs another type: the default value of a keyword, the count of a new array, `sleep` and `errormonitor`, and a later list of a `zip`. The run tests the value there, and each result and each exception is that of stock Julia.

load_helpers("LibraryCalls")

const PLACE_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "fold.gl")

const PLACE_START = """
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    # A `MethodError` of a default value names a hidden method of Julia, so only its type is compared.
    function describe_error(exception)::String
        if exception isa MethodError
            return "MethodError"
        end
        return string(exception)
    end
    """

"The runs of some expressions in a program, each one with its expression as the name: the text of the value, or that of the exception."
function make_place_runs(expressions)
    return join("function run_$number(text::String)::String\n    try\n        return string($expression)\n    catch exception\n        return describe_error(exception)\n    end\nend\n"
                for (number, expression) in enumerate(expressions))
end

"The expressions that the check refuses or whose text or exception is another one in stock Julia."
function find_place_differences(methods, expressions)
    text = PLACE_START * methods * make_place_runs(expressions)
    errors = find_errors(ask_about(PLACE_LIBRARY * text))
    isempty(errors) || return errors
    differences = find_differences(text, ["run_$number" => "" for number in eachindex(expressions)]; known_text = PLACE_LIBRARY)
    return [(expressions[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in differences]
end

# ------------------------------------------------------------------------------------------------------------------------- the default value of a keyword

const DEFAULT_METHODS = """
    const STYLE = Dict{Symbol,Any}(:gap => 4, :name => "line", :none => nothing, :part => 2.5)
    get_style(name::Symbol) = STYLE[name]
    struct Mark
        size::Int
    end
    # Write the name of a default value into the list of those that the call computed.
    function see(seen::Vector{Any}, name::Int, value)::Any
        push!(seen, name)
        return value
    end
    function make_row(; gap::Integer = get_style(:gap))
        return gap + 1
    end
    function make_named(name::Symbol; gap::Int = get_style(name))
        return gap + 1
    end
    function make_either(name::Symbol; gap::Union{Nothing,Int} = get_style(name))
        return gap === nothing ? 0 : gap + 1
    end
    function make_wide(name::Symbol; gap = get_style(name), other::Any = get_style(name))
        return (gap, other)
    end
    function make_two(first, second, seen = Any[]; one::Int = see(seen, 1, first), two::String = see(seen, 2, second))
        return (one, two)
    end
    function make_next(first; one::Int = first, two::Int = one + 1)
        return one + two
    end
    function make_rest(first; one::Int = first, others...)
        return (one, length(others))
    end
    function make_rest_of(first::T, second; one::T = second, others...) where {T}
        return (one, length(others))
    end
    function make_mark(first; mark::Mark = first, count::Int = 1)
        return mark.size + count
    end
    function make_list(first::Vector{T}; one::T = first[1], other::Int = hide(5)) where {T}
        return (one, other)
    end
    function make_text(first::Union{Nothing,Int}; size::Int = first)
        return string(size)
    end
    function make_closure(first)
        draw = (x; size::Int = hide(first)) -> x + size
        return draw(1)
    end
    function make_short(first, second)
        draw = (x, size::Int = hide(first); wide::String = hide(second)) -> string(x + size, wide)
        return draw(1)
    end
    function make_both(first, second = first; size::Int = second)
        return size
    end
    function count_seen(run)
        seen = Any[]
        text = try
            string(run(seen))
        catch exception
            describe_error(exception)
        end
        return (text, seen)
    end
    """

const DEFAULT_CALLS = ["make_row()", "make_row(gap = get_style(:gap))", "make_row(gap = get_style(:name))", "make_row(; hide((gap = 7,))...)", "make_row(; hide((;))...)", "make_row(; hide((gap = \"a\",))...)",
    "make_named(:gap)", "make_named(:name)", "make_named(:none)", "make_named(:part)", "make_named(:name; gap = 2)", "make_named(hide(:gap))", "make_named(hide(:name))", "make_named(:name; hide((;))...)",
    "make_either(:gap)", "make_either(:none)", "make_either(:name)", "make_wide(:gap)", "make_wide(:name)",
    "make_two(1, \"b\")", "count_seen(seen -> make_two(1, \"b\", seen))", "count_seen(seen -> make_two(\"a\", \"b\", seen))", "count_seen(seen -> make_two(1, 2, seen))", "count_seen(seen -> make_two(\"a\", 2, seen; one = 3))",
    "make_next(1)", "make_next(hide(1))", "make_next(hide(\"a\"))", "make_next(hide(1.5); two = 2)", "make_rest(hide(1))", "make_rest(hide(1); other = 2)", "make_rest(hide(\"a\"); other = 2)", "make_rest_of(1, 2)", "make_rest_of(1, \"a\")", "make_rest_of(1, 2; other = 3)", "make_rest_of(1, 2.5; other = 3)", "make_rest_of(1, 2; hide((other = 3,))...)",
    "make_mark(Mark(3))", "make_mark(hide(Mark(3)))", "make_mark(hide(3))", "make_mark(hide(3); mark = Mark(1))", "make_list([1])", "make_list([1.5])", "make_list(hide([1]))",
    "make_text(3)", "make_text(nothing)", "make_text(hide(3))", "make_text(hide(nothing))", "make_closure(1)", "make_closure(\"a\")", "make_closure(hide(2))", "make_short(1, \"b\")", "make_short(1, 2)", "make_short(\"a\", \"b\")",
    "make_both(1)", "make_both(hide(1))", "make_both(1, hide(2))", "make_both(1, hide(\"a\"))"]

@testset "the default value of a keyword can have an open type" begin
    @test find_place_differences(DEFAULT_METHODS, DEFAULT_CALLS) == []
    # A value that never fits is an error of the method.
    messages = [message for (_, _, message) in find_errors(ask_about(PLACE_LIBRARY * PLACE_START * "function f(; size::Int = \"a\")\n    return size\nend\nfunction g(size::Int = \"a\")\n    return size\nend\n"))]
    @test length(messages) == 2 && all(contains("needs Int"), messages)
end

# The call without an argument before the `;` selects its method with the default value, so another method can take the value.
const ARGUMENT_METHODS = """
    abstract type Items
    end
    struct Empty <: Items
    end
    struct Cell <: Items
        value::Int
        next::Items
    end
    function read_value(items::Items, state::Cell = items)
        return state.value
    end
    function make_caret(list, index::Integer = length(list), other::Int = index)
        return string(index, " ", other)
    end
    function choose(list, size::Int = list[1])::Int
        return size + 1
    end
    function choose(list, size::String)::String
        return string("text ", size)
    end
    function choose_more(list, size::Int = list[1]; gap::Int = list[2])::Int
        return size + gap
    end
    function choose_more(list, size::Float64; gap::Float64 = 0.5)::Float64
        return size + gap
    end
    function choose_part(list::Vector{T}, size::T = hide(list[1])) where {T}
        return string(typeof(size), " ", size)
    end
    """

const ARGUMENT_CALLS = ["read_value(Cell(4, Empty()))", "read_value(Empty())", "read_value(hide(Cell(4, Empty())))", "read_value(Empty(), Cell(3, Empty()))", "make_caret([1, 2])", "make_caret(hide([1, 2]))", "make_caret(hide(\"abc\"))",
    "make_caret([1], 5)", "make_caret([1], hide(5))", "make_caret([1], hide(\"a\"))", "choose([1])", "choose(Any[1])", "choose(Any[\"a\"])", "choose(Any['a'])", "choose(hide(Any[\"a\"]))", "choose([1], \"b\")",
    "choose_more(Any[1, 2])", "choose_more(Any[1, 2.5])", "choose_more(Any[1.5, 2])", "choose_more(Any[1.5, 2]; gap = 1.0)", "choose_more(Any[1.5, 2]; gap = 1)", "choose_more(Any[1, 2]; gap = hide(3))", "choose_part([1, 2])", "choose_part([\"a\"])",
    "choose_part(Any[1.5])"]

@testset "the default value of an argument before the `;` can have an open type" begin
    @test find_place_differences(ARGUMENT_METHODS, ARGUMENT_CALLS) == []
end

@testset "a default value that only the run knows can not stand before a default value that reads a field of its argument" begin
    find_messages(arguments) = [message for (_, _, message) in find_errors(ask_about("struct Cell\n    value::Int\nend\nfunction hide(value)::Any\n    return value\nend\nfunction get_cell(cell::Cell)\n    return cell\nend\n" *
        "function f($arguments)\n    return 1\nend\n"))]
    for value in ("second.value", "getfield(second, :value)", "[second][1].value", "get_cell(second).value", "[second.value for index in 1:2]"), separator in (",", ";")
        messages = find_messages("first$separator second::Cell = hide(first), third = $value")
        @test length(messages) == 1 && startswith(messages[1], "the $(separator == "," ? "argument" : "keyword") second needs Cell, ") && contains(messages[1], " gives Any")
    end
    for arguments in ("first::Cell, second::Int = hide(1), third = first.value", "first, second::Cell = hide(first), third = second", "first, second = hide(first), third = second.value", "first, second::Cell = get_cell(first), third = second.value")
        @test find_messages(arguments) == []
    end
end

# -------------------------------------------------------------------------------------------------------- the count of a new array, and the functions of the tasks

const COUNT_METHODS = """
    abstract type OwnNumber <: Integer
    end
    struct Ten <: OwnNumber
    end
    function Base.Int(count::Ten)
        return 10
    end
    function make_sizes(count)
        return Vector{Float64}(undef, count)
    end
    function make_items(count, ::Type{T}) where {T}
        return Vector{T}(undef, count)
    end
    function make_few(count::Union{Nothing,Int})
        return Vector{String}(undef, count)
    end
    function make_field(pair::Pair)
        return length(Vector{Int}(undef, pair.first))
    end
    function start(is_task::Bool)
        task = is_task ? Threads.@spawn(1 + 1) : nothing
        errormonitor(task)
        return task === nothing ? 0 : fetch(task)
    end
    function monitor(task)
        return errormonitor(task) === task
    end
    function rest(seconds)
        return sleep(seconds)
    end
    function rest_some(seconds::Union{Nothing,Int,Float64})
        return sleep(seconds)
    end
    """

const COUNT_CALLS = ["length(make_sizes(hide(3)))", "length(make_sizes(3))", "length(make_sizes(hide(true)))", "length(make_sizes(hide(0x03)))", "length(make_sizes(hide(Int8(4))))", "length(make_sizes(hide(0)))",
    "length(make_sizes(hide(Ten())))", "make_sizes(hide(\"a\"))", "make_sizes(hide(3.0))", "make_sizes(hide(nothing))", "make_sizes(hide(typemax(UInt64)))", "make_sizes(hide([1]))",
    "length(make_items(hide(2), Int))", "length(make_items(hide(2), String))", "make_items(hide('a'), Int)", "length(make_few(hide(2)))", "length(make_few(2))", "make_few(nothing)", "make_field(hide(3 => 1))", "make_field(hide(\"a\" => 1))",
    "start(true)", "start(false)", "monitor(Threads.@spawn 1)", "monitor(hide(Threads.@spawn 1))", "monitor(3)", "monitor(hide(3))", "monitor(hide(nothing))",
    "rest(hide(0))", "rest(hide(0.001))", "rest(hide(false))", "rest(hide(0x00))", "rest(hide(0.0f0))", "rest(hide(\"a\"))", "rest(hide(nothing))", "rest(hide(-1))", "rest(hide(-0.5))", "rest_some(hide(nothing))", "rest_some(0)", "rest_some(nothing)"]

@testset "the count of a new array and the value of a function of the tasks can have an open type" begin
    @test find_place_differences(COUNT_METHODS, COUNT_CALLS) == []
end

# ---------------------------------------------------------------------------------------------------------------------------------- a later list of a `zip`

const ZIP_METHODS = """
    struct Steps
        count::Int
    end
    function Base.iterate(steps::Steps, state::Int = 1)
        return state > steps.count ? nothing : (10 * state, state + 1)
    end
    function Base.length(steps::Steps)
        return steps.count
    end
    struct Endless
    end
    function Base.iterate(list::Endless, state::Int = 1)
        return (state, state + 1)
    end
    # Each step writes the name of its list into the list `seen`.
    struct Seen
        name::String
        count::Int
        seen::Vector{Any}
    end
    function Base.iterate(list::Seen, state::Int = 1)
        push!(list.seen, list.name)
        return state > list.count ? nothing : (state, state + 1)
    end
    function see_steps(first_count, second_count, third_count)
        seen = Any[]
        for (first, second, third) in zip(Seen("a", first_count, seen), hide(Seen("b", second_count, seen)), hide(Seen("c", third_count, seen)))
            push!(seen, first + second + third)
        end
        return join(seen, " ")
    end
    function join_items(firsts, seconds)
        text = ""
        for (first, second) in zip(firsts, seconds)
            text = string(text, first, "-", second, " ")
        end
        return text
    end
    function join_three(firsts, seconds, thirds)
        text = ""
        for (first, second, third) in zip(firsts, seconds, thirds)
            second == 20 && continue
            text = string(text, first, "-", second, "-", third, " ")
        end
        return text
    end
    function join_pairs(firsts::Vector{Int}, seconds)
        text = ""
        for pair in zip(firsts, seconds)
            text = string(text, pair, length(pair))
        end
        return text
    end
    function list_items(firsts, seconds)
        return [second for (first, second) in zip(firsts, seconds)]
    end
    function list_long(firsts, seconds)
        return String[string(first, second) for (first, second) in zip(firsts, seconds) if first != 1]
    end
    function add_all(firsts, seconds)
        total = 0
        for (first, second) in zip(firsts, seconds)
            total += first * second
        end
        return total
    end
    function add_inside(firsts, seconds)
        total = 0
        for first in firsts, (one, other) in zip(seconds, firsts)
            total += first * one + other
        end
        return total
    end
    """

const ZIP_LISTS = ["[1, 2, 3]", "(4, 5)", "Any[]", "\"xyőz\"", "7", "nothing", "Steps(2)", "Endless()", "(a = 1, b = 2)", "1:2", "Dict(1 => 2)", "3 => 4", ":name", "(x for x in [5, 6])", "Any[1, \"b\", nothing]"]

const ZIP_CALLS = [["join_items([1, 2, 3], $list)" for list in ZIP_LISTS]; ["join_items(hide([1, 2, 3]), hide($list))" for list in ZIP_LISTS]; ["join_items(hide(Steps(3)), hide($list))" for list in ZIP_LISTS];
    "join_items((), hide(nothing))"; "join_items(hide(\"ab\"), hide(\"cd\"))"; ["join_three([1, 2, 3], $list, hide(Steps(3)))" for list in ZIP_LISTS]; "join_three(hide([1, 2]), [3, 4], hide(\"ab\"))";
    ["join_pairs([1, 2], $list)" for list in ZIP_LISTS]; "list_items([1, 2], hide([3, 4]))"; "list_items([1, 2], hide(Steps(2)))"; "list_long([1, 2], hide(\"xy\"))"; "add_all([1, 2], (3, 4))"; "add_all([1, 2], [1.5, 2])";
    "add_all(hide([1, 2]), hide([\"a\"]))"; "add_inside([1, 2], [3, 4])"; "add_inside(hide([1, 2]), hide((3, 4)))";
    "see_steps(2, 1, 3)"; "see_steps(1, 2, 3)"; "see_steps(3, 2, 1)"; "see_steps(0, 1, 1)"; "see_steps(1, 0, 1)"; "see_steps(1, 1, 0)"]

@testset "a later list of a `zip` can have an open type" begin
    @test find_place_differences(ZIP_METHODS, ZIP_CALLS) == []
end
