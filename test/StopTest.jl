# The places where an exact code of a method with type parameters stops because of its types. Each method runs for values of many types, and each call is compared with
# stock Julia: its result, or the type of its exception, and what it did before.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const STOP_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Item
    end
    struct Label <: Item
        size::Int
    end
    struct Box{T}
        value::T
    end
    mutable struct Slot{T}
        value::T
        count::Int
    end
    struct Quantity
        count::Int
    end
    function show_number(value::Int)
        return make_number_text(value)
    end
    function show_number(value::String)
        return value
    end
    function get_largest(items::Vector{T}) where {T}
        largest = items[1]
        for place in 2:length(items)
            if largest < items[place]
                largest = items[place]
            end
        end
        return largest
    end
    function get_size(value::T) where {T}
        return value.size
    end
    function get_typed(value::T) where {T}
        return value::Int
    end
    function use_both(value::T, log::Vector{String}) where {T}
        push!(log, "before")
        if length(log) > 5
            return show_number(value)
        end
        push!(log, show_number(value))
        push!(log, "after")
        return "done"
    end
    function check_condition(value::T, log::Vector{String}) where {T}
        push!(log, "condition")
        if value
            return "yes"
        end
        return "no"
    end
    function check_both(value::T, first::Bool) where {T}
        if first && value
            return "both"
        end
        return "not both"
    end
    function note(log::Vector{String}, text::String)
        push!(log, text)
        return text
    end
    function join_three(a, b, c)
        return "joined"
    end
    function use_order(value::T, log::Vector{String}) where {T}
        return join_three(note(log, "first"), show_number(value), note(log, "third"))
    end
    function use_order_after(value::T, log::Vector{String}) where {T}
        return join_three(note(log, "first"), note(log, "second"), show_number(value))
    end
    function use_closure(value::T, log::Vector{String}) where {T}
        compute = () -> begin
            push!(log, "in the closure")
            return show_number(value)
        end
        push!(log, "made")
        return compute()
    end
    function catch_method(value::T, log::Vector{String}) where {T}
        result = "none"
        try
            push!(log, "try")
            result = show_number(value)
            push!(log, "not here")
        catch exception
            if exception isa MethodError
                result = "caught a method error"
            elseif exception isa TypeError
                result = "caught a type error"
            end
        finally
            push!(log, "finally")
        end
        return result
    end
    function catch_type(value::T, log::Vector{String}) where {T}
        try
            push!(log, make_number_text(value::Int))
        catch exception
            if exception isa TypeError
                return "caught a type error"
            end
            return "another"
        end
        return "right"
    end
    function with_keyword(value::T; other::T = value, log::Vector{String} = String[]) where {T}
        push!(log, "keyword")
        push!(log, show_number(other))
        return show_number(value)
    end
    # Each default value of a keyword fits only for some types.
    function with_count(value::T; count::Int = value) where {T}
        return string("count ", count)
    end
    function with_part(value::T; start::Int = 1, part::Union{Int,String} = value, log::Vector{String} = String[])::String where {T}
        push!(log, "part")
        return string(start, " ", part)
    end
    function with_missing(value::T; start::Int, count::Int = value)::Int where {T}
        return start + count
    end
    function with_field(value::T; count::Int = value.size) where {T}
        return string("field ", count)
    end
    function with_same(value::T; same::T = 1) where {T}
        return string("same ", same)
    end
    function with_parts(value::T; count::Int = 1, parts::Vector{T} = [1])::String where {T}
        return string(count, " ", parts)
    end
    function with_default(value::T, count::Int = 2) where {T}
        if count > 1
            return show_number(value)
        end
        return "small"
    end
    function store_field(value::T, log::Vector{String}) where {T}
        slot = Slot{String}("a", 1)
        slot.count = 2
        push!(log, slot.value)
        slot.value = value
        push!(log, slot.value)
        return slot.value
    end
    function store_element(value::T, log::Vector{String}) where {T}
        values = [note(log, "a"), "b"]
        values[1] = value
        push!(log, values[1])
        return values[1]
    end
    function push_value(value::T, values::Vector{S}) where {T,S}
        push!(values, value)
        return length(values)
    end
    function make_result(value::T)::String where {T}
        return value
    end
    function make_box(value::T) where {T}
        return Box{String}(value)
    end
    function walk(value::T, log::Vector{String}) where {T}
        count = 0
        for part in value
            push!(log, "a part")
            count = count + 1
        end
        return make_number_text(count)
    end
    function repeat_call(value::T, log::Vector{String}) where {T}
        count = 0
        while count < 3
            count = count + 1
            push!(log, make_number_text(count))
            if count == 2
                push!(log, show_number(value))
            end
        end
        return make_number_text(count)
    end
    function call_twice(value::T, log::Vector{String}) where {T}
        text = use_order(value, log)
        push!(log, text)
        return text
    end
    function get_count(value::T) where {T}
        return length(value)
    end
    function add_all(value::T, other::S) where {T,S}
        return value + other
    end
    function get_second(value::T) where {T}
        return value[2]
    end
    function never_back(value::T, log::Vector{String}) where {T}
        push!(log, "start")
        text = use_order(value, log)
        push!(log, "not here")
        return text
    end
    function never_in_value(value::T, log::Vector{String}) where {T}
        push!(log, join_three(note(log, "one"), use_order(value, log), note(log, "three")))
        return "end"
    end
    function never_in_condition(value::T, log::Vector{String}) where {T}
        if use_order(value, log) == "joined"
            push!(log, "joined")
        end
        while use_order_after(value, log) != "joined"
            push!(log, "again")
        end
        return "end"
    end
    function never_in_try(value::T, log::Vector{String}) where {T}
        try
            push!(log, use_order(value, log))
        finally
            push!(log, "finally")
        end
        return "end"
    end
    function never_in_closure(value::T, log::Vector{String}) where {T}
        compute = (text::String) -> use_order(value, log)
        push!(log, "made")
        push!(log, compute("a"))
        return "end"
    end
    function never_as_result(value::T, log::Vector{String}) where {T}
        return use_order(value, log)
    end
    function never_as_statement(value::T, log::Vector{String}) where {T}
        use_order(value, log)
        return "end"
    end
    function negate(value::T) where {T}
        return !value
    end
    function join_log(log::Vector{String}, text::String)
        return join_texts([join_texts(log, ","), text], ":")
    end
    function describe(exception, log::Vector{String})
        if exception isa MethodError
            return join_log(log, "MethodError")
        elseif exception isa TypeError
            return join_log(log, "TypeError")
        elseif exception isa ArgumentError
            return join_log(log, exception.msg)
        end
        return join_log(log, "another exception")
    end
    function is_done(value::T) where {T}
        return "done"
    end
    function get_kind(value::T) where {T}
        if T === Int
            return 1
        end
        return "other"
    end
    function get_value_kind(value::T) where {T}
        if typeof(value) !== Int
            return "other"
        end
        return 2
    end
    function get_type_text(value::T) where {T}
        if T === Int
            return "Int"
        elseif T === String
            return "String"
        elseif T === Any
            return "Any"
        end
        return "a type"
    end
    function get_type_text(value::T, other::S; more::Int = 1) where {T,S}
        if T === S && more > 1
            return "one type"
        end
        return "types"
    end
    struct Row
        count::Int
    end
    function Row(count::Int, other::Int)
        return Row(count + other)
    end
    function Box(first::Int, second::Int)
        return Box{Float64}(first + second)
    end
    function is_whole(value::Float64)
        if value == round(value)
            return "whole"
        end
        return "not whole"
    end
    function use_twice(compute, value::T) where {T}
        compute(value)
        compute(value)
        return "twice"
    end
    function make_note(log::Vector{String}, text::String)
        push!(log, text)
        return
    end
    function short_nothing(value::T, log::Vector{String}) where {T}
        return use_twice(x -> make_note(log, "short"), value)
    end
    function short_never(value::T, log::Vector{String}) where {T}
        return use_twice(x -> use_order(value, log), value)
    end
    function short_own(value::T, log::Vector{String}) where {T}
        run = () -> make_note(log, "own")
        run()
        run()
        return use_twice(x -> show_number(x), value)
    end
    function use_choice(value::T, flag::Bool, log::Vector{String}) where {T}
        push!(log, "before")
        text = flag ? show_number(value) : note(log, "other")
        push!(log, "after")
        return text
    end
    function use_choice_part(value::T, flag::Bool, log::Vector{String}) where {T}
        return join_three(note(log, "first"), flag ? "one" : length(log) > 5 ? "two" : show_number(value), note(log, "third"))
    end
    function use_choice_condition(value::T, log::Vector{String}) where {T}
        text = value ? note(log, "yes") : note(log, "no")
        return text
    end
    function use_choice_place(value::T, flag::Bool, log::Vector{String}) where {T}
        slot = Slot{String}("a", 1)
        text = begin
            push!(log, "block")
            if flag
                slot.value = value
            else
                show_number(slot.count)
            end
        end
        push!(log, slot.value)
        return show_number(text)
    end
    function use_choice_try(value::T, log::Vector{String}) where {T}
        text = try
            show_number(value)
        catch exception
            exception isa MethodError ? note(log, "caught") : note(log, "another")
        end
        return text
    end
    # Each of these methods calls its own code for another type, and this code can stop.
    function call_other(value::T, log::Vector{String}) where {T}
        push!(log, "call")
        if value isa Int
            return join_three("a", call_other(2.5, log), "c")
        end
        return show_number(value)
    end
    function call_default(value::T, text = show_number(value))::String where {T}
        if value isa Int
            return join_three("a", call_default(2.5), "c")
        end
        return text
    end
    function call_first(value::T, log::Vector{String}) where {T}
        push!(log, "first")
        if value isa Int
            return join_three("a", call_second(2.5, log), "c")
        end
        return show_number(value)
    end
    function call_second(value::T, log::Vector{String}) where {T}
        push!(log, "second")
        if value isa String
            return join_three("a", call_first(2.5, log), "c")
        end
        return show_number(value)
    end
    """

const STOP_VALUES = ["text", "3", "2.5", "true", "nothing", "Label(4)", "[1, 2]"]

# The calls by the names of their functions, with `_` for the value.
const STOP_CALLS = [
    "use_both" => "use_both(_, log)", "condition" => "check_condition(_, log)", "right" => "check_both(_, true)", "left" => "check_both(_, false)",
    "negate" => "check_both(negate(_), true)", "order" => "use_order(_, log)", "order_after" => "use_order_after(_, log)", "closure" => "use_closure(_, log)",
    "catch_method" => "catch_method(_, log)", "catch_type" => "catch_type(_, log)", "keyword" => "with_keyword(_; log = log)", "default" => "with_default(_)",
    "count" => "with_count(_)", "count_given" => "with_count(_; count = 2)", "part" => "with_part(_; log = log)", "part_given" => "with_part(_; log = log, part = \"b\", start = 2)",
    "missing" => "string(with_missing(_; start = 3))", "missing_given" => "string(with_missing(_; start = 3, count = 4))", "field_default" => "with_field(_)",
    "same" => "with_same(_)", "same_given" => "with_same(_; same = _)", "parts" => "with_parts(_)", "parts_given" => "with_parts(_; count = 2)",
    "default_small" => "with_default(_, 1)", "field" => "store_field(_, log)", "element" => "store_element(_, log)", "push" => "make_number_text(push_value(_, [text]))",
    "push_number" => "make_number_text(push_value(_, [1]))", "result" => "make_result(_)", "box" => "make_box(_).value", "walk" => "walk(_, log)", "repeat" => "repeat_call(_, log)",
    "twice" => "call_twice(_, log)", "length" => "make_number_text(get_count(_))", "typed" => "make_number_text(get_typed(_))", "size" => "make_number_text(get_size(_))",
    "add" => "is_done(add_all(_, 1))", "largest" => "is_done(get_largest([_, _]))", "second" => "is_done(get_second(_))", "never" => "never_back(_, log)",
    "never_value" => "never_in_value(_, log)", "never_condition" => "never_in_condition(_, log)", "never_try" => "never_in_try(_, log)", "never_closure" => "never_in_closure(_, log)",
    "never_result" => "never_as_result(_, log)", "never_statement" => "never_as_statement(_, log)", "type" => "get_type_text(_)", "types" => "get_type_text(_, 3; more = 2)",
    "invoke" => "invoke(get_type_text, Tuple{Any}, _)", "short_nothing" => "short_nothing(_, log)", "short_never" => "short_never(_, log)", "short_own" => "short_own(_, log)",
    "choice" => "use_choice(_, true, log)", "choice_other" => "use_choice(_, false, log)", "choice_part" => "use_choice_part(_, false, log)",
    "choice_part_other" => "use_choice_part(_, true, log)", "choice_condition" => "use_choice_condition(_, log)", "choice_place" => "use_choice_place(_, true, log)",
    "choice_try" => "use_choice_try(_, log)", "call_other" => "call_other(_, log)",
    "call_default" => "call_default(_)", "call_first" => "call_first(_, log)", "call_second" => "call_second(_, log)"]

"A function that calls a method with one value, and gives what the method did, and its result or the type of its exception."
make_stop_call(name, call) = """
    function $name(text::String)::String
        log = String[]
        result = ""
        try
            result = $call
        catch exception
            return describe(exception, log)
        end
        return join_log(log, result)
    end
    """

# The calls that stop because the language does not have what Julia does there.
const NOT_YET_CALLS = Set([
    "add_7" => "`+` needs two numbers, it gets Vector{Int} and Int", "largest_1" => "`<` needs two numbers, it gets String and String",
    "largest_7" => "`<` needs two numbers, it gets Vector{Int} and Vector{Int}",
    "length_2" => "length needs an array or a text, value gives Int", "length_3" => "length needs an array or a text, value gives Float64",
    "length_4" => "length needs an array or a text, value gives Bool", "second_2" => "an index needs an array or a text, value gives Int",
    "second_3" => "an index needs an array or a text, value gives Float64", "second_4" => "an index needs an array or a text, value gives Bool",
    "size_7" => "Vector{Int} has no field size", "field_default_7" => "Vector{Int} has no field size", "walk_2" => "`for` needs an array or a text, value gives Int",
    "walk_3" => "`for` needs an array or a text, value gives Float64", "walk_4" => "`for` needs an array or a text, value gives Bool"])

@testset "an exact code stops where its types do not fit" begin
    names = String[]
    text = STOP_PROGRAM
    for (name, call) in STOP_CALLS, (index, value) in enumerate(STOP_VALUES)
        push!(names, "stop_$(name)_$index")
        text *= make_stop_call(last(names), replace(call, "_," => "$value,", "(_" => "($value", "_)" => "$value)", "[_" => "[$value", "_]" => "$value]"))
    end
    differences = find_differences(text, [(name, "ab") for name in names])
    @test Set(chopprefix(call, "stop_") => result.text for ((call, _), _, result) in differences) == NOT_YET_CALLS
    # No `catch` takes such a stop, so it has no type of an exception.
    @test all(((_, _, result),) -> result.outcome == Giulia.stopped && result.exception == "ErrorException", differences)
end

# Julia has methods for each type below `Number`, `AbstractString`, `AbstractChar`, `IO` and `Function`, so an operation on a value of such a type of the program
# gives a value there, or throws another exception than a `MethodError`. A method of the program for the operation can also give a value that the place does not take.
const SUPERTYPE_PROGRAM = """
    struct Point
        place::Int
    end
    struct Money <: Number
        cents::Int
    end
    struct Pair <: Number
        first::Int
        second::Int
    end
    struct Level <: Integer
        level::Int
    end
    struct Word <: AbstractString
        text::String
    end
    struct Letter <: AbstractChar
        code::Int
    end
    struct Stream <: IO
        count::Int
    end
    struct Compute <: Function
        count::Int
    end
    struct Row
        place::Int
    end
    function Base.length(row::Row)
        return 7
    end
    function Base.getindex(row::Row, index::Int)
        return index
    end
    mutable struct Slot{T}
        value::T
        count::Int
    end
    function double(value::Int)
        return 2 * value
    end
    function get_one(value)
        return 1
    end
    function name_exception(exception)
        if exception isa MethodError
            return "MethodError"
        end
        return "another exception"
    end
    """

# Each operation on `a` and `b`, with the values for which the language does not have what Julia does, and with the values for which Julia has no method.
const SUPERTYPE_CALLS = [
    ("isless(a, b)", [":b, :a", "Level(1), 1"], ["Point(1), Point(2)", ":b, 1", "nothing, 1"]),
    ("a < b", [":b, :a", "Level(1), 1", "Word(\"b\"), Word(\"b\")"], ["Point(1), 1", "1, \"b\""]),
    ("a + b", ["Money(1), 1", "2.5, Level(1)"], ["Point(1), 1", "Money(1), Point(1)", "\"a\", 1"]),
    ("div(a, b)", ["Level(1), 2"], ["Point(1), 2"]),
    ("xor(a, b)", ["Level(1), 2"], ["Point(1), 2"]),
    ("in(a)", ["Point(1), 1", "2, 1", "nothing, 1"], []),
    ("round(a)", ["Level(1), 1"], ["Point(1), 1"]),
    ("length(a)", ["Money(1), 1", "Letter(98), 1"], ["Point(1), 1", "nothing, 1"]),
    ("a[1]", ["Money(1), 1", "Stream(1), 1"], ["Point(1), 1", ":b, 1"]),
    ("!a", ["Compute(1), 1"], ["Point(1), 1", "Money(1), 1"]),
    ("a ∘ b", ["double, Point(1)", "Point(1), :b"], []),
    ("a |> b", ["Point(1), get_one"], []),
    ("<(a)", ["Point(1), 1"], []),
    ("push!(Money[], a)", ["1, 1", "2.5, 1"], ["Point(1), 1", "\"a\", 1"]),
    ("push!(Union{Money,Nothing}[], a)", ["1, 1"], ["Point(1), 1", ":b, 1"]),
    ("push!(Union{Int,Nothing}[], a)", [], ["Point(1), 1", "\"a\", 1"]),
    ("push!(Word[], a)", ["\"a\", 1"], ["Point(1), 1"]),
    ("Slot{Letter}(Letter(1), 1).value = a", ["98, 1"], ["Point(1), 1"]),
    ("Slot{Nothing}(nothing, 1).value = a", ["1, 1", "Point(1), 1"], []),
    ("Pair(a, b)", [], ["Point(1), 1"]),
    ("Int(a)", [], ["\"a\", 1", "[1], 1", "Point(1), 1", ":b, 1"]),
    ("invoke(double, Tuple{Int}, a)", ["2.5, 1", "Point(1), 1"], []),
    ("true && length(a)", [], ["Point(1), 1"]),
    ("true && a[b]", [], ["Point(1), 1", "Row(1), :b"]),
    ("for part in length(a) end", ["Row(1), 1"], ["Point(1), 1"]),
]

@testset "an exact code throws a MethodError only where Julia has no method" begin
    text, names, missing_calls = SUPERTYPE_PROGRAM, Dict{String,String}(), Set{String}()
    for (place, (operation, others, missing_methods)) in enumerate(SUPERTYPE_CALLS)
        text *= """
            function act_$place(a::T, b::S) where {T,S}
                $(occursin(r" = |^for ", operation) ? "" : "result = ")$operation
                return "a value"
            end
            """
        for (index, values) in enumerate([others; missing_methods])
            name = "call_$(place)_$index"
            names[name] = "$operation with $values"
            index > length(others) || push!(missing_calls, names[name])
            text *= """
                function $name(text::String)::String
                    try
                        return act_$place($values)
                    catch exception
                        return name_exception(exception)
                    end
                end
                """
        end
    end
    differences = find_differences(text, [(name, "") for name in sort!(collect(keys(names)))])
    @test Set(names[call] for ((call, _), _, _) in differences) == missing_calls
    # No `catch` takes such a stop.
    @test [names[call] => result.text for ((call, _), _, result) in differences if result.outcome != Giulia.stopped || result.exception != "ErrorException"] == []
    results = run_calls(compile_program(text), [("call_$(place)_$index", "") for (place, (_, others, missing_methods)) in enumerate(SUPERTYPE_CALLS)
                                                for index in length(others) .+ eachindex(missing_methods)])
    @test Set(result.text for result in results) == Set(["MethodError"])
end

# The language has the method of `fetch` for a value that is no task, so an exact code calls it.
@testset "an exact code calls a method that the language has for each value" begin
    calls = ["string(fetch_exact($value))" for value in ("Point(1)", "2", "nothing", "\"b\"", "Money(1)")]
    @test find_call_differences(SUPERTYPE_PROGRAM * "function fetch_exact(a::T) where {T}\n    return fetch(a)\nend\n", calls) == []
end

# The right value of `&&` can have each type, so an exact code calls the own method there.
@testset "an exact code gives the right value of && of each type" begin
    functions = join("function test_$name(a::T, b::S) where {T,S}\n    return true && $value\nend\n" for (name, value) in ("one" => "get_one(a)", "length" => "length(a)", "index" => "a[b]"))
    calls = ["test_one(1, 1)", "test_one(Point(1), 1)", "test_length(Row(1), 1)", "test_length([1, 2], 1)", "test_index(Row(1), 1)", "test_index([2.5], 1)"]
    @test find_call_differences(SUPERTYPE_PROGRAM * functions, ["string(typeof($call), $call)" for call in calls]) == []
end

# The check of a closure finds only after the stops in its block that it never comes back. So a call of it can stand before the stop of another error.
@testset "a closure that never comes back stands before the stop of another error" begin
    definitions = STOP_PROGRAM * """
        function count_all(value::Int)
            return value
        end
        function give_pair(value::T) where {T}
            return ((() -> count_all(value))() + 1, show_number(value))
        end
        function give_named(value::T) where {T}
            count() = count_all(value)
            return (1, count() + 1, show_number(value), 3)
        end
        function give_part(value::T) where {T}
            return [1, 2][end - 1, (() -> count_all(value))() + 1, show_number(value)]
        end
        function give_part_before(value::T) where {T}
            return [1, 2][end - (() -> count_all(value))()::Int, show_number(value)]
        end
        function give_first(value::T) where {T}
            for part in ((() -> count_all(value))() + 1, show_number(value))
                return part
            end
            return "no part"
        end
        function give_log(value::T) where {T}
            log = String[]
            try
                push!(log, string((note(log, "first"), (() -> count_all(value))() + 1, note(log, "second"), show_number(value))))
            catch exception
                push!(log, string(exception isa MethodError))
            end
            return string(log)
        end
        """
    calls = ["string($name($value))" for name in ("give_pair", "give_named", "give_part", "give_part_before", "give_first", "give_log") for value in ("1.5", "\"a\"", "1")]
    # An array has one index in the language, so a code without another error stops at the second index before it computes a part.
    has_one_index(call) = startswith(call, "string(give_part") && !endswith(call, "(1.5))")
    text, runs = make_call_program(definitions, filter(!has_one_index, calls))
    # The code of a server, and that of an executable.
    for is_direct in (false, true)
        @test find_differences(compile_program(text; is_direct), text, runs) == []
    end
    messages = find_errors(ask_about("function give_both(value::T) where {T}\n    return ((() -> missing_first)() + 1, missing_second)\nend\nfunction use_both()\n    return give_both(3)\nend\n"))
    @test messages == [("give_both(Any)", 2, "there is no variable or constant missing_$name") for name in ("first", "second")]
end

# A method can call itself with a type around the type of its value. Each call has an exact code of its own, up to 8 types inside each other.
@testset "the exact codes of a method that calls itself have an end" begin
    text = STOP_PROGRAM * """
        function grow(value::T, count::Int)::Int where {T}
            if count == 0
                return 1
            end
            return grow(Box{T}(value), count - 1) + 1
        end
        function grow_free(value::T, count::Int) where {T}
            if count == 0
                return "end"
            end
            return grow_free([value], count - 1)
        end
        function deepen(compute::T, count::Int)::Int where {T}
            if count == 0
                return 1
            end
            return deepen(() -> compute, count - 1) + 1
        end
        struct Level{T}
            number::Int
        end
        function Level{T}(number::Int, count::Int) where {T}
            if count == 0
                return Level{T}(number)
            end
            return Level{T}(Level{Box{T}}(number + 1, count - 1).number)
        end
        function use_grow(text::String)
            return make_number_text(grow(1, length_of(text)))
        end
        function use_free(text::String)
            return grow_free(1, length_of(text))
        end
        function use_closure(text::String)
            return make_number_text(deepen(1, length_of(text)))
        end
        function use_level(text::String)
            return make_number_text(Level{Int}(0, length_of(text)).number)
        end
        function length_of(text::String)
            return ncodeunits(text)
        end
        """
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, [("use_grow", "abcdefg"), ("use_free", "abcdefg"), ("use_closure", "abc"), ("use_level", "abcdefg")]) == []
    types = ["use_grow" => ("grow(T, Int)", "Box{Box{Box{Box{Box{Box{Box{Box{Int}}}}}}}}"),
             "use_free" => ("grow_free(T, Int)", "Vector{Vector{Vector{Vector{Vector{Vector{Vector{Vector{Int}}}}}}}}"),
             "use_closure" => ("deepen(T, Int)", "Closure {1, deepen(Any, Int) where {Closure {1, deepen(Any, Int) where {Closure {1, deepen(Any, Int) where {Closure {1, deepen(Any, Int) where {Int}}}}}}}}"),
             "use_level" => ("Level{T}(Int, Int)", "Box{Box{Box{Box{Box{Box{Box{Box{Int}}}}}}}}")]
    results = run_calls(compile_program(text), [(name, "abcdefgh") for (name, _) in types])
    @test [(result.outcome, first(split(result.text, ", which has more than 8 types inside each other, is not in the language yet"))) for result in results] ==
        [(Giulia.stopped, "a call of $method with T = $type") for (_, (method, type)) in types]
end
