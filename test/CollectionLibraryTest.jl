# The functions of the library for the items of arrays and tuples, for a comparison that waits for a value, and for a value that can be `nothing`: `append!`, `first`, `last`, `reverse`,
# `pushfirst!`, `isassigned`, `filter!`, `argmax`, `minimum`, `==(x)`, `something` and `isnothing`, `all`, and `in`, `any` and `map` for a tuple. The JSON window of ProjecturEd calls them, often with values of open types.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const COLLECTION_LIBRARY = join(map(read_library_group, ["array.gl", "function.gl", "some.gl", "number.gl", "output.gl"]), "\n")

"""
Programs that make arrays of many types of items from the numbers of a text, and describe what the functions give for them. `open_value` hides the type of a value, so that the
run selects the method.
"""
const COLLECTION_PROGRAM = """
    struct Point
        x::Int
        y::Float64
    end
    mutable struct Box
        value::Int
    end
    abstract type Step end
    struct Field <: Step
        name::String
    end
    struct Place <: Step
        index::Int
    end
    # Two amounts are equal when they differ by a number of dozens.
    struct Amount
        value::Int
    end
    function Base.:(==)(first::Amount, second::Amount)
        return (first.value - second.value) % 12 == 0
    end
    # The opposite order of the two values has no own method, so it is `false`.
    function Base.:(==)(first::Amount, second::Int)
        return first.value == second
    end
    function Base.isless(first::Amount, second::Amount)
        return (first.value + 1200) % 12 < (second.value + 1200) % 12
    end

    function open_value(value)::Any
        return value
    end
    function read_numbers(text::String)::Vector{Int}
        numbers = Int[]
        number = 0
        sign = 1
        for character in text
            if character == '-'
                sign = -1
            elseif character == ' '
                push!(numbers, sign * number)
                number = 0
                sign = 1
            else
                number = number * 10 + (Int(character) - 48)
            end
        end
        return numbers
    end
    function make_items(make::F, numbers::Vector{Int}, items::Vector{T})::Vector{T} where {F, T}
        for number in numbers
            push!(items, make(number)::T)
        end
        return items
    end
    function make_step(number::Int)::Step
        if number % 2 == 0
            return Place(number)
        end
        return Field(string("f", number))
    end
    function make_open(number::Int)::Any
        kind = (number + 1200) % 5
        if kind == 0
            return number
        elseif kind == 1
            return string(number)
        elseif kind == 2
            return nothing
        elseif kind == 3
            return number / 2
        end
        return Amount(number)
    end
    function make_float(number::Int)::Float64
        if number == 7
            return 0.0 / 0.0
        elseif number == 0
            return -0.0
        end
        return number / 4
    end
    # The text of a call, or the type of its exception.
    function try_call(call::F)::String where {F}
        try
            return string(call())
        catch exception
            return string("throws ", nameof(typeof(exception)))
        end
    end

    function describe_array(items::Vector{T}, others::Vector{T}, item::T)::String where {T}
        parts = String[]
        push!(parts, string(items, " ", reverse(items), " ", reverse(items) === items))
        push!(parts, try_call(() -> first(items)))
        push!(parts, try_call(() -> last(items)))
        longer = append!(copy(items), others)
        push!(parts, string(longer, " ", length(others)))
        same = append!(longer, longer)
        push!(parts, string(same === longer, " ", same))
        push!(parts, string(pushfirst!(longer, item) === longer, " ", longer))
        push!(parts, string(isassigned(longer, 1), isassigned(longer, 0), isassigned(longer, length(longer)), isassigned(longer, length(longer) + 1), isassigned(longer, -3)))
        return join_texts(parts, "; ")
    end
    function run_arrays(text::String)
        numbers = read_numbers(text)
        others = [3, 1, 2]
        parts = String[describe_array(numbers, others, 5), describe_array(numbers, numbers, 6)]
        push!(parts, describe_array(make_items(make_float, numbers, Float64[]), [0.5], 1.5))
        push!(parts, describe_array(make_items(number -> string(number), numbers, String[]), String["a", "b"], "c"))
        push!(parts, describe_array(make_items(number -> Symbol(string("s", number)), numbers, Symbol[]), Symbol[], :c))
        push!(parts, describe_array(make_items(number -> Point(number, number / 2), numbers, Point[]), [Point(1, 0.5)], Point(2, 0.5)))
        push!(parts, describe_array(make_items(number -> Box(number), numbers, Box[]), [Box(1)], Box(2)))
        push!(parts, describe_array(make_items(make_step, numbers, Step[]), Step[Place(1), Field("a")], make_step(3)))
        push!(parts, describe_array(make_items(make_open, numbers, Any[]), Any[1, "a", nothing], make_open(length(numbers))))
        push!(parts, describe_array(make_items(number -> (number::Int, string(number)), numbers, Tuple{Int,String}[]), [(1, "a")], (2, "b")))
        push!(parts, describe_array(make_items((number::Int) -> [number], numbers, Vector{Int}[]), [numbers], numbers))
        return join_texts(parts, "\\n")
    end

    # An array gets the items of a collection of another type. The items that do not fit are an error.
    function run_conversions(text::String)
        numbers = read_numbers(text)
        floats = append!([0.5], numbers)
        open = append!(append!(Any[], numbers), floats)
        steps = append!(Step[], make_items(number -> Place(number), numbers, Place[]))
        append!(steps, (Field("a"), Place(3)))
        append!(open, (1, "b", nothing))
        append!(floats, (1, 2.5, true))
        append!(open, ())
        parts = String[string(floats), string(open), string(steps), string(pushfirst!(floats, 3)), string(pushfirst!(open, 'c')), string(pushfirst!(steps, Place(1)))]
        append!(parts, [try_call(() -> append!(numbers, (1, 2.0))), try_call(() -> append!(numbers, (1, 2.5))), try_call(() -> append!(numbers, (1, "a")))])
        append!(parts, [try_call(() -> pushfirst!(numbers, 2.5)), try_call(() -> pushfirst!(numbers, "a")), try_call(() -> pushfirst!(numbers, 4.0))])
        append!(parts, [string(numbers), try_call(() -> append!(numbers, ["a"])), try_call(() -> append!(steps, [1])), string(steps)])
        # The items before the one that does not fit stay in the array.
        append!(parts, [try_call(() -> append!(numbers, Any[1, 2.0, "a", 4])), string(numbers)])
        return join_texts(parts, "; ")
    end
    function run_tuples(text::String)
        numbers = read_numbers(text)
        steps = (numbers...,)
        mixed = (1, "a", numbers..., nothing)
        parts = String[string(reverse(steps)), string(reverse(mixed)), string(reverse((1, "a", 2.5))), string(reverse(()))]
        append!(parts, [try_call(() -> first(steps)), try_call(() -> last(steps)), string(first(mixed), last(mixed)), string(first((1.5, "a")) + 1, last((1.5, 2)) + 1)])
        append!(parts, [try_call(() -> first(())), try_call(() -> last(()))])
        for step in reverse((Field("a"), Place(2)))
            push!(parts, string(step))
        end
        return join_texts(parts, "; ")
    end
    function run_open_calls(text::String)
        numbers = read_numbers(text)
        parts = String[]
        for value in Any[numbers, make_items(make_open, numbers, Any[]), make_items(make_step, numbers, Step[]), (1, "a", 'c'), (numbers...,), Float64[], [(1, "a"), (2, "b")], Any[(1, "a"), (2,)], ((1, 2), (3,))]
            append!(parts, [try_call(() -> first(value)), try_call(() -> last(value)), string(reverse(value))])
            append!(parts, [string(append!(Any[], value)), try_call(() -> append!(open_value(copy(numbers)), value))])
            push!(parts, string(append!(make_items(make_open, numbers, Any[]), value)))
        end
        append!(parts, [string(pushfirst!(open_value(copy(numbers)), open_value(8))), try_call(() -> pushfirst!(open_value(copy(numbers)), open_value("a")))])
        push!(parts, string(isassigned(open_value(numbers), open_value(1)::Int)))
        push!(parts, string(filter!(number -> number > 2, open_value(copy(numbers)))))
        return join_texts(parts, "; ")
    end
    function run_places(text::String)
        numbers = read_numbers(text)
        names = Vector{String}(undef, 5)
        steps = Vector{Any}(undef, 5)
        counts = Vector{Int}(undef, 5)
        for number in numbers
            if number >= 1 && number <= 5
                names[number] = string(number)
                steps[number] = nothing
            end
        end
        result = ""
        for place in 0:6
            result = string(result, isassigned(names, place), isassigned(steps, place), isassigned(counts, place), " ")
        end
        return result
    end

    function run_filters(text::String)
        numbers = read_numbers(text)
        steps = make_items(make_step, numbers, Step[])
        open = make_items(make_open, numbers, Any[])
        seen = Int[]
        kept = filter!(copy(numbers)) do number
            push!(seen, number)
            return number % 3 != 0
        end
        parts = String[string(kept), string(seen), string(filter!(step -> step isa Place, steps)), string(filter!(item -> item !== nothing, open)), string(filter!(item -> false, open), filter!(item -> true, Int[]))]
        limit = length(numbers) ÷ 2
        append!(parts, [string(filter!(number -> number != first(numbers), copy(numbers))), try_call(() -> filter!(number -> number, copy(numbers)))])
        # A test that throws leaves the array as in Julia: the items before the place stand at their new places.
        changed = copy(numbers)
        calls = 0
        push!(parts, try_call(() -> filter!(changed) do number
            calls = calls + 1
            calls > limit && error("stop")
            return number % 2 == 0
        end))
        push!(parts, string(changed))
        return join_texts(parts, "; ")
    end
    # The function changes the array that the loop reads.
    function run_changes(text::String)
        numbers = read_numbers(text)
        steps = 0
        for number in numbers
            steps = steps + 1
            if length(numbers) < 40
                append!(numbers, (number, steps))
                pushfirst!(numbers, steps)
            end
        end
        for number in numbers
            if number % 2 == 0
                filter!(other -> other != number, numbers)
            end
        end
        open = Any[numbers]
        for item in open
            length(open) < 5 && append!(open, open)
            length(open) < 9 && pushfirst!(open, length(open))
        end
        reversed = reverse(numbers)
        push!(numbers, 1000)
        return string(steps, " ", numbers, " ", length(open), " ", reversed)
    end

    function run_largest(text::String)
        numbers = read_numbers(text)
        calls = 0
        function measure(number)
            calls = calls + 1
            return -abs_of(number)
        end
        parts = String[try_call(() -> argmax(measure, numbers)), string(calls), try_call(() -> argmax(make_float, numbers)), try_call(() -> argmax(number -> Amount(number), numbers))]
        push!(parts, string(argmax(measure, (3, -1, 1)), argmax(number -> number, (0.5, 2)), argmax(number -> number, (2, 2.0)), argmax(item -> 1, ("a", 2, 'c'))))
        append!(parts, [try_call(() -> argmax(measure, open_value(numbers))), try_call(() -> argmax(number -> number % 4, (numbers...,))), try_call(() -> argmax(measure, ()))])
        return join_texts(parts, "; ")
    end
    function abs_of(number)
        if number < 0
            return -number
        end
        return number
    end

    function run_waiting(text::String)
        numbers = read_numbers(text)
        names = make_items(number -> Symbol(string("s", number)), numbers, Symbol[])
        open = make_items(make_open, numbers, Any[])
        floats = make_items(make_float, numbers, Float64[])
        number = length(numbers)
        parts = String[string(findfirst(==(number), numbers), " ", findfirst(==(:s3), names), " ", findfirst(==(nothing), open), " ", findfirst(==(Amount(4)), open), " ", findfirst(==(string(number)), open))]
        append!(parts, [string(any(==(2.0), numbers), any(==(0.0 / 0.0), floats), any(==(0.0), floats), any(==(1), floats)), string(filter!(==(first((1, 2))), copy(numbers)))])
        test = ==(open_value(number))
        append!(parts, [string(test(number), test("a"), test(open_value(number + 0.0)), findfirst(test, open), (==(2))(2.0), ==(1)(2), test isa Function)])
        return join_texts(parts, "; ")
    end

    # Whether each item of `items` and of `others` is in a collection.
    function describe_members(items::I, others::Vector{T})::String where {I, T}
        text = ""
        for other in others
            text = string(text, other in items)
        end
        for item in items
            text = string(text, " ", item in items)
        end
        return text
    end
    function run_members(text::String)
        numbers = read_numbers(text)
        open = make_items(make_open, numbers, Any[])
        steps = make_items(make_step, numbers, Step[])
        parts = String[]
        for collection in Any[(numbers...,), (open...,), (steps...,), (1, "a", 2.0, nothing, 'c', :s3), (1.0, 0.0 / 0.0, -0.0), ((1, 2), (3,)), (width = 3, name = "7", step = Place(4)), (list = numbers,), (), (;), numbers, open, steps]
            append!(parts, [describe_members(collection, numbers), describe_members(collection, open), describe_members(collection, steps)])
        end
        for number in numbers
            name = Symbol(string("s", number))
            word = string(number)
            push!(parts, string(number in (1, 7, 20), number in (7.0, 1), number / 2 in (1, 0.5), number in (), number in (;), number in (width = 3, height = 7), number in ("7", nothing, 7)))
            push!(parts, string(name in (:s1, :s7, :s0), name in (first = :s7, second = 1), word in ("7", "1"), word[1] in ('-', '1', '2'), !(name in (:s1, :s2)), in(name, (:s1, :s2))))
            # The item of the collection is the first value of `==`.
            push!(parts, string(number in (Amount(1), Amount(7)), Amount(number) in (1, 7), Amount(number) in (Amount(1), 7), Amount(number) in (first = Amount(7),)))
            push!(parts, string([number] in ([7], [1]), (number, word) in ((7, "7"), (1, "1")), Place(number) in (Place(2), Field("a")), make_step(number) in (Place(2), Field("f7"))))
        end
        push!(parts, string(0.0 in (-0.0,), 0.0 / 0.0 in (0.0 / 0.0,), true in (1,), 'a' in ("a",), nothing in (nothing,), nothing in (1, "a")))
        return join_texts(parts, "; ")
    end

    # What `any` and `all` give, and the items that they show to the test.
    function describe_tests(test::F, items::I)::String where {F, I}
        seen = Any[]
        function show_item(item)
            push!(seen, item)
            return test(item)
        end
        parts = String[try_call(() -> any(show_item, items)), string(seen)]
        append!(parts, [try_call(() -> all(show_item, items)), string(seen)])
        return join_texts(parts, " ")
    end
    function is_large(value)::Bool
        return value isa Int && value > 3 || value isa Float64 && value > 3.0
    end
    function run_tests(text::String)
        numbers = read_numbers(text)
        open = make_items(make_open, numbers, Any[])
        steps = make_items(make_step, numbers, Step[])
        parts = String[]
        for items in Any[numbers, open, steps, make_items(make_float, numbers, Float64[]), (numbers...,), (open...,), (4, 5.0, 6), (4, "a"), (width = 4, height = 2.0), (width = 4, step = make_step(length(numbers))), (;), (), Float64[]]
            append!(parts, [describe_tests(is_large, items), describe_tests(item -> !is_large(item), items), describe_tests(item -> item isa Step, items)])
            # A test that gives no `Bool`, and one that throws.
            append!(parts, [describe_tests(item -> item, items), describe_tests(items) do item
                item isa Int && item > 5 && error("stop")
                return item isa Int
            end])
        end
        limit = length(numbers)
        append!(parts, [string(all((number::Int) -> number < limit, numbers), any((number::Int) -> number < limit, numbers), all(==(7), numbers)), string(all(is_large, (4, limit)), any(is_large, (2, limit)), any(==(limit), (width = 3, height = 7)))])
        # The test makes the list longer while `all` reads it.
        calls = 0
        growing = copy(numbers)
        push!(parts, string(all(growing) do number
            calls = calls + 1
            calls < 20 && push!(growing, number)
            return calls < 30
        end, calls, growing))
        return join_texts(parts, "; ")
    end

    # The least item and the least result of a function, and the results for the parts of a tuple.
    function run_least(text::String)
        numbers = read_numbers(text)
        floats = make_items(make_float, numbers, Float64[])
        parts = String[]
        for items in Any[numbers, floats, (numbers...,), (floats...,), (3, 1, 2), (width = 4, height = 2), (), Int[], [2.5, 0.0 / 0.0, 1.0], (0.0, -0.0)]
            append!(parts, [try_call(() -> minimum(items)), try_call(() -> minimum(number -> number * number, items))])
        end
        append!(parts, [try_call(() -> minimum(numbers)), try_call(() -> minimum(make_float, numbers)), try_call(() -> minimum(number -> length(numbers) - number, floats)), string(minimum((2, 1)) + 1)])
        return join_texts(parts, "; ")
    end
    function run_maps(text::String)
        numbers = read_numbers(text)
        parts = String[string(map(number -> number + 1, (numbers...,))), string(map(item -> item, make_items(make_open, numbers, Any[]) |> items -> (items...,)))]
        append!(parts, [string(map(value -> string(value), (1, "a", nothing))), string(map(item -> item isa Int, (1, 2.5))), string(map(value -> string(value), ())), string(map(item -> Int(item), (1.0, 2, true))), try_call(() -> map(item -> Int(item), (1.5, 2)))])
        width, height = map(number -> 2 * number, (length(numbers), 4))
        push!(parts, string(width, height, map(make_step, (length(numbers), 1)) isa Tuple{Step,Step}))
        return join_texts(parts, "; ")
    end

    struct Role
        weight::Union{Nothing,Int}
        name::Union{Nothing,Symbol}
    end
    function find_name(number::Int)::Union{Nothing,String}
        if number % 3 == 0
            return nothing
        end
        return string("n", number)
    end
    # The place of a number, or `nothing`.
    function find_place(numbers::Vector{Int}, number::Int)
        for place in eachindex(numbers)
            if numbers[place] == number
                return (numbers, place)
            end
        end
        return nothing
    end
    function run_something(text::String)
        numbers = read_numbers(text)
        parts = String[]
        for number in numbers
            role = Role(nothing, nothing)
            if number > 2
                role = Role(number, nothing)
            end
            push!(parts, string(something(role.weight, 400) + 1, something(role.name, :text), something(find_name(number), "")))
            place = something(find_place(numbers, number + 1), find_place(numbers, number - 1), Some(nothing))
            push!(parts, string(place === nothing, " ", something(find_name(number), role.weight, "none")))
            append!(parts, [try_call(() -> something(find_name(number))), try_call(() -> something(find_name(number), role.weight)), try_call(() -> something(find_name(number), nothing, role.name)), string(something(role.weight, find_name(number), role.name, 1.5))])
            push!(parts, string(something(make_open(number), Some(make_open(number + 1)))))
        end
        append!(parts, [string(something(Some(1), 2) + 1, something(nothing, Some("a")), something(Some(nothing), 2) === nothing, something(Some(Some(1)))), try_call(() -> something(open_value(nothing)))])
        append!(parts, [string(Some(1), Some("a"), [Some(1), Some(2)], Any[Some(1)], Some(nothing), Some([1]), Some(Some(:a)), (Some(1.5),)), repr(Some("a"))])
        push!(parts, string(Some(1) == Some(1), Some(1) == Some(2), Some(1) isa Some{Int}, Some(1).value))
        return join_texts(parts, "; ")
    end
    function find_role(numbers::Vector{Int}, number::Int)::Union{Nothing,Role}
        number in numbers || return nothing
        return Role(number, nothing)
    end
    function describe_role(role)::String
        return string("role ", role.weight)
    end
    function run_nothing(text::String)
        numbers = read_numbers(text)
        parts = String[]
        for number in -1:3
            role = find_role(numbers, number)
            place = findfirst(==(number), numbers)
            push!(parts, string(isnothing(role), !isnothing(place), isnothing(open_value(place)), isnothing(number), isnothing(Some(nothing)), isnothing([])))
            if isnothing(role) || isnothing(role.weight)
                push!(parts, "none")
                continue
            end
            push!(parts, isnothing(place) ? "no place" : string(describe_role(role), " ", role.weight + 1, " ", numbers[place]))
        end
        values = Any[number > 0 ? number : nothing for number in numbers]
        push!(parts, string(any(isnothing, values), all(isnothing, values), any(!isnothing, values), count(isnothing, values), length(filter(!isnothing, values)), findfirst(isnothing, values)))
        push!(parts, string(map(isnothing, (1, nothing)), any(isnothing, (1, :a)), findfirst(isnothing, [nothing, nothing])))
        return join_texts(parts, "; ")
    end
    """

const COLLECTION_FUNCTIONS = ["run_arrays", "run_conversions", "run_tuples", "run_open_calls", "run_places", "run_filters", "run_changes", "run_largest", "run_waiting", "run_members", "run_tests", "run_least", "run_maps", "run_something", "run_nothing"]

"Random numbers as a text, with a space behind each one. Most of them are small, so that some are equal."
draw_numbers(random) = join(string(rand(random, rand(random) < 0.8 ? (-9:20) : (-1000:1000)), " ") for _ in 1:rand(random, 0:rand(random, (3, 8, 30))))

const NUMBER_TEXTS = let random = MersenneTwister(1)
    ["", "0 ", "7 7 -7 ", "3 7 5 -7 1 1 1 0 ", (draw_numbers(random) for _ in 1:20)...]
end

@testset "the functions give what those of stock Julia give" begin
    calls = [name => numbers for name in COLLECTION_FUNCTIONS for numbers in NUMBER_TEXTS]
    for is_direct in (false, true)
        @test find_differences(compile_program(string(COLLECTION_LIBRARY, TEXT_FUNCTIONS, COLLECTION_PROGRAM); is_direct), TEXT_FUNCTIONS * COLLECTION_PROGRAM, calls) == []
    end
end

@testset "the compiler knows the type of the result" begin
    program = ask_about("$COLLECTION_LIBRARY\n" * """
        function read_first(items::Vector{Int})
            return first(items)
        end
        function read_part(pair::Tuple{Float64,String})
            return first(pair)
        end
        function read_last(items::Vector{String})
            return last(items)
        end
        function find_largest(items::Vector{Int})
            return argmax((item::Int) -> 0 - item, items)
        end
        function find_name(names::Vector{Symbol}, name::Symbol)
            return findfirst(==(name), names)
        end
        function join_all(items::Vector{Int}, others::Vector{Any})
            return append!(items, others)
        end
        function choose_weight(weight::Union{Nothing,Int})
            return something(weight, 400)
        end
        function is_side(name::Symbol)
            return name in (:left, :right)
        end
        function has_value(value, values::NamedTuple)
            return value in values || any(other -> other === nothing, values) || all(other -> other isa Int, values)
        end
        """)
    @test find_errors(program) == []
    types = ["read_first(Vector{Int})" => "Int", "read_part(Tuple{Float64,String})" => "Float64", "read_last(Vector{String})" => "String", "find_largest(Vector{Int})" => "Int",
             "find_name(Vector{Symbol}, Symbol)" => "Union{Nothing,Int}", "join_all(Vector{Int}, Vector{Any})" => "Vector{Int}",
             "is_side(Symbol)" => "Bool", "has_value(Any, NamedTuple)" => "Bool",
             "choose_weight(Union{Nothing,Int})" => "Any"] # The run selects the method of `something` for a union, so the result is open.
    @test [slot => string(get_answer(program, Compiler.ASK_RESULT_TYPE, slot)) for (slot, _) in types] == types
end

@testset "the limits have a reason" begin
    program = compile_program("""
        $COLLECTION_LIBRARY
        function run_empty_place(text::String)
            return string(length(append!(Any[], Vector{Any}(undef, ncodeunits(text)))))
        end
        """)
    results = run_calls(program, ["run_empty_place" => "", "run_empty_place" => "ab"])
    @test (results[1].outcome, results[1].text) == (Giulia.passed, "0")
    # Julia copies a place without a value.
    @test (results[2].outcome, results[2].exception) == (Giulia.stopped, "UndefRefError")
    find_first_errors(call) = last.(find_errors(ask_about("$COLLECTION_LIBRARY\nfunction f(items::Vector{Int})\n return $call\nend")))
    @test only(find_first_errors("first(items, 2.5)")) |> startswith("there is no first(Vector{Int}, Float64)")
end
