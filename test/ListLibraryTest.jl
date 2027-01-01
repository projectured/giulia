# The functions of the library for each list: an array, and a value of an own type below `AbstractVector` that has the methods `size` and `getindex`. The program calls each function with
# known and with open types, and stock Julia runs the same program with its own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const LIST_LIBRARY = join(map(read_library_group, ["list.gl", "array.gl", "function.gl", "text.gl", "character.gl", "number.gl"]), "\n")

"The own lists. `Track` holds its items, `Steps` computes them, `Row` can change, and `Names` has methods of its own for `length`, `iterate` and `==`."
const LIST_TYPES = """
    struct Track{T} <: AbstractVector{T}
        values::Vector{T}
    end
    struct Steps <: AbstractVector{Int}
        last::Int
    end
    abstract type Series{T} <: AbstractVector{T} end
    mutable struct Row <: Series{Any}
        first::Any
        others::Vector{Any}
    end
    struct Names <: AbstractVector{String}
        text::String
        count::Int
    end
    struct Point
        x::Int
        y::Float64
    end

    function size(items::Track{T}) where {T}
        return (length(items.values),)
    end
    function Base.getindex(items::Track{T}, place::Int)::T where {T}
        return items.values[place]
    end
    function size(items::Steps)
        return (items.last,)
    end
    function Base.getindex(items::Steps, place::Int)::Int
        if place < 1 || place > items.last
            throw(BoundsError(items, place))
        end
        return 3 * place - 7
    end
    function size(items::Row)
        return (length(items.others) + 1,)
    end
    function Base.getindex(items::Row, place::Int)
        if place == 1
            return items.first
        end
        return items.others[place - 1]
    end
    function size(items::Names)
        return (items.count,)
    end
    function Base.length(items::Names)
        return items.count
    end
    function Base.getindex(items::Names, place::Int)::String
        return string(items.text, place)
    end
    function Base.iterate(items::Names, left::Int = items.count)
        if left < 1
            return nothing
        end
        return (items[items.count - left + 1], left - 1)
    end
    function Base.:(==)(first::Names, second::Names)::Bool
        return first.count == second.count
    end
    """

const LIST_PROGRAM = LIST_TYPES * """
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
    function make_track(make::F, numbers::Vector{Int}, items::Vector{T})::Track{T} where {F, T}
        for number in numbers
            push!(items, make(number)::T)
        end
        return Track{T}(items)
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
        return Point(number, 0.5)
    end
    function make_float(number::Int)::Float64
        if number == 7
            return 0.0 / 0.0
        elseif number == 0
            return -0.0
        end
        return number / 4
    end
    function make_row(numbers::Vector{Int})::Row
        row = Row(length(numbers), Any[])
        for number in numbers
            push!(row.others, make_open(number))
        end
        return row
    end
    # The text of a call, or the type of its exception.
    function try_call(call::F)::String where {F}
        try
            return string(call())
        catch exception
            return string("throws ", nameof(typeof(exception)))
        end
    end

    function describe_list(items::A)::String where {A}
        parts = String[string(length(items), firstindex(items), lastindex(items), isempty(items)), string(items)]
        append!(parts, [try_call(() -> first(items)), try_call(() -> last(items)), try_call(() -> items[end]), try_call(() -> items[end - 1])])
        for item in items
            push!(parts, string(item))
        end
        collected = collect(items)
        append!(parts, [string(collected, typeof(collected)), string(copy(items), typeof(copy(items))), string(reverse(items), typeof(reverse(items)))])
        append!(parts, [string(collected == items, items == collected, items != collected, isequal(items, collected), isequal(collected, items)), string(items == items, isequal(items, items))])
        push!(parts, string(hash(items) == hash(collected), hash(items, UInt64(7)) == hash(collected, UInt64(7)), !isequal(items, reverse(items)) || hash(items) == hash(reverse(items))))
        count = 0
        foreach(items) do item
            count = count + 1
        end
        push!(parts, string(count, append!(Any[1], items)))
        return join_texts(parts, "; ")
    end
    function compare_lists(items::A, others::B, item::T)::String where {A, B, T}
        parts = String[string(items == others, others == items, items != others, isequal(items, others), items == collect(others)), string(item in items, item in others, in(item, collect(items)))]
        append!(parts, [string(any(==(item), items), all(==(item), items), all(other -> other == other, items), findfirst(==(item), items), any(other -> other === item, others)), string(findfirst(other -> other != item, others))])
        push!(parts, string(append!(append!(Any[], items), others)))
        return join_texts(parts, "; ")
    end
    function run_lists(text::String)
        numbers = read_numbers(text)
        parts = String[describe_list(numbers), describe_list(Track(numbers)), describe_list(Steps(length(numbers))), describe_list(make_row(numbers)), describe_list(Names(text, length(numbers)))]
        push!(parts, describe_list(make_track(make_float, numbers, Float64[])))
        push!(parts, describe_list(make_track(number -> string(number), numbers, String[])))
        push!(parts, describe_list(make_track(number -> Symbol(string("s", number)), numbers, Symbol[])))
        push!(parts, describe_list(make_track(number -> Point(number, number / 2), numbers, Point[])))
        push!(parts, describe_list(make_track((number::Int) -> [number], numbers, Vector{Int}[])))
        push!(parts, describe_list(make_track(number -> Steps(abs_of(number) % 4), numbers, Steps[])))
        push!(parts, describe_list(make_track(make_open, numbers, Any[])))
        return join_texts(parts, "\\n")
    end
    function run_comparisons(text::String)
        numbers = read_numbers(text)
        floats = make_track(make_float, numbers, Float64[])
        parts = String[compare_lists(numbers, Track(copy(numbers)), 3), compare_lists(Track(numbers), Steps(length(numbers)), 2), compare_lists(floats, Track(numbers), 0)]
        append!(parts, [compare_lists(floats, floats.values, 0.0 / 0.0), compare_lists(Steps(3), [-4, -1, 2], -1.0), compare_lists(Steps(3), Track([-4.0, -1.0, 2.0]), 2), compare_lists(make_row(numbers), numbers, 1)])
        push!(parts, compare_lists(Names(text, 2), Names("a", 2), "a1"))
        push!(parts, compare_lists(Track([Steps(1), Steps(2)]), [[-4], [-4, -1]], [-4]))
        return join_texts(parts, "\\n")
    end
    function run_open_lists(text::String)
        numbers = read_numbers(text)
        values = Any[numbers, Track(numbers), Steps(length(numbers)), make_row(numbers), Names(text, length(numbers)), make_track(make_float, numbers, Float64[]), make_track(make_open, numbers, Any[])]
        parts = String[]
        for value in values
            push!(parts, describe_list(open_value(value)))
            for item in value
                push!(parts, string(item, " ", item in value))
            end
            for other in values
                push!(parts, string(value == other, value != other, isequal(value, other), hash(value) == hash(other)))
            end
        end
        for value in Any[text, "", "aé", (1, "a"), (a = 1,)]
            push!(parts, try_call(() -> value[lastindex(value)]))
        end
        return join_texts(parts, "\\n")
    end
    # The loop asks for the length one time. An item that comes later has no pass, and an item that goes away ends the loop with an exception.
    function run_changes(text::String)
        numbers = read_numbers(text)
        track = Track(numbers)
        count = 0
        for number in track
            count = count + 1
            push!(numbers, number)
        end
        parts = String[string(count, track)]
        push!(parts, try_call(() -> remove_in_loop(Track(copy(numbers)))))
        push!(parts, try_call(() -> remove_in_loop(open_value(Track(copy(numbers))))))
        row = make_row(numbers)
        for item in row
            row.first = item
            pop!(row.others)
            length(row.others) == 0 && break
            push!(row.others, item)
        end
        push!(parts, string(row))
        return join_texts(parts, "; ")
    end
    function remove_in_loop(track)
        count = 0
        for number in track
            count = count + 1
            pop!(track.values)
        end
        return count
    end
    function abs_of(number)
        if number < 0
            return -number
        end
        return number
    end
    function run_texts(text::String)
        parts = String[string(firstindex(text), lastindex(text), collect(text)), try_call(() -> text[lastindex(text)])]
        return join_texts(parts, "; ")
    end
    function run_sizes(text::String)
        numbers = read_numbers(text)
        sizes = string(size(numbers), size(numbers, 1), size(numbers, 2), size(Track(numbers)), size(Track(numbers), 1), size(Steps(4), 3), lastindex((1, text)), lastindex(()), lastindex(numbers, 1), lastindex(Steps(4), 1), lastindex(Track(numbers), 2))
        return join_texts([sizes, try_call(() -> size(numbers, 0)), try_call(() -> size(Steps(4), -1))], "; ")
    end
    # A part at a place, or a default. The places are those of the list, the two beside it, and wrong ones.
    function describe_part(items, place, default)
        made = Int[]
        function make_default()
            push!(made, 1)
            return default
        end
        return string(get(items, place, default), " ", get(make_default, items, place), " ", length(made))
    end
    function run_defaults(text::String)
        numbers = read_numbers(text)
        parts = String[]
        for place in Any[0, 1, 2, length(numbers), length(numbers) + 1, -1, 0x02, Int16(3), 0xffffffffffffffff]
            push!(parts, join_texts([string(get(text, place, 'x')), describe_part(numbers, place, "none"), describe_part(Track(numbers), place, nothing), describe_part(Steps(2), place, 0),
                                     describe_part((7, text), place, 1.5), describe_part(Any[nothing, text], place, "none")], ", "))
        end
        for key in Any[1, 2, 3, :width, :name, :height]
            push!(parts, describe_part((width = length(numbers), name = text), key, "none"))
        end
        known = string(get(numbers, 2, 0) + 1, get(numbers, Int8(1), 0) + 1, get(() -> 5, numbers, 4) + 1, get((1, 2), 3, 0), get((), 1, 0), get((width = 3,), :width, 0), get((width = 3,), :height, 0), get(text, 2, '-'))
        push!(parts, known)
        return join_texts(parts, "; ")
    end
    function run_text_defaults(text::String)
        parts = [try_call(() -> get(text, place, 'x')) for place in 0:ncodeunits(text) + 1]
        append!(parts, [try_call(() -> get(Steps(2), isempty(text), 0)), try_call(() -> get(() -> 0, [1, 2], isempty(text)))])
        return join_texts(parts, "; ")
    end
    # The print reads each item with the own `getindex`: with a place of another type, with a place that has no item, and with an exception of its own.
    struct Wide <: AbstractVector{Int}
        count::Int
    end
    struct Hollow <: AbstractVector{Any}
        count::Int
    end
    struct Broken <: AbstractVector{Int}
        count::Int
    end
    function size(items::Wide)
        return (items.count,)
    end
    function size(items::Hollow)
        return (items.count,)
    end
    function size(items::Broken)
        return (items.count,)
    end
    function Base.getindex(items::Wide, place::Integer)
        return 2 * Int(place)
    end
    function Base.getindex(items::Hollow, place::Int)::Any
        if place % 3 == 2
            throw(BoundsError(items, place))
        end
        return place == 1 ? Wide(2) : string(place)
    end
    function Base.getindex(items::Broken, place::Int)
        if place == 3
            error("no third item")
        end
        return place
    end
    function run_prints(text::String)
        count = length(read_numbers(text))
        parts = String[]
        for items in Any[Wide(count), Hollow(count), Broken(count)]
            push!(parts, try_call(() -> string(items)))
            push!(parts, try_call(() -> string(Any[items, 1])))
        end
        return join_texts(parts, "; ")
    end
    """

const LIST_FUNCTIONS = ["run_lists", "run_comparisons", "run_open_lists", "run_changes", "run_sizes", "run_defaults", "run_prints"]

"Random numbers as a text, with a space behind each one. Most of them are small, so that some are equal."
draw_numbers(random) = join(string(rand(random, rand(random) < 0.8 ? (-9:20) : (-1000:1000)), " ") for _ in 1:rand(random, 0:rand(random, (3, 8, 24))))

const LIST_NUMBERS = let random = MersenneTwister(1)
    ["", "0 ", "7 7 -7 ", "-4 -1 2 ", "3 7 5 -7 1 1 1 0 ", (draw_numbers(random) for _ in 1:10)...]
end
const LIST_TEXTS = ["", "a", "é", "aé", "a😀", "日本", "a\xc3", "\xa9", "é\xa9", "\xf0\x9f\x98", "\xff\xff", "\0"]

"The text for stock Julia, where a method of a function of `Base` names the module."
write_for_julia(text) = replace(text, "function size(" => "function Base.size(")

@testset "the functions give what those of stock Julia give" begin
    calls = [[name => numbers for name in LIST_FUNCTIONS for numbers in LIST_NUMBERS]; [name => text for name in ["run_texts", "run_text_defaults"] for text in LIST_TEXTS]]
    for is_direct in (false, true)
        @test find_differences(compile_program(string(LIST_LIBRARY, "\n", TEXT_FUNCTIONS, LIST_PROGRAM); is_direct), write_for_julia(TEXT_FUNCTIONS * LIST_PROGRAM), calls) == []
    end
end

# Julia has a method for each array that throws a `CanonicalIndexError`, and Giulia does not have it, so the run ends with this reason.
@testset "the print of a list without a method for its items ends the run" begin
    program = """
        struct Named <: AbstractVector{Int}
            count::Int
        end
        function size(items::Named)
            return (items.count,)
        end
        function Base.getindex(items::Named, name::Symbol)
            return items.count
        end
        function run_print(text::String)
            items = Any[Named(length(text))]
            return string(items[1])
        end
        """
    results = run_calls(compile_program(string(LIST_LIBRARY, "\n", program)), ["run_print" => text for text in ("", "ab")])
    @test [result.text for result in results] == ["Int64[]", "Giulia has no `getindex` of `Named` and `Int64` yet, and Julia has one"]
end

@testset "the compiler knows the type of the result" begin
    calls = [("Track{Int}", "first(items)", "Int"), ("Steps", "last(items)", "Int"), ("Track{Point}", "items[end]", "Point"), ("Names", "collect(items)", "Vector{String}"), ("Track{Int}", "reverse(items)", "Vector{Int}"),
             ("Track{Int}", "copy(items)", "Vector{Int}"), ("Steps", "size(items)", "Tuple{Int}"), ("Track{Any}", "findfirst(==(1), items)", "Union{Nothing,Int}"), ("Vector{Symbol}", "first(items)", "Symbol")]
    program = ask_about(string(LIST_LIBRARY, "\n", LIST_TYPES, join("function f_$index(items::$type)\n return $call\nend\n" for (index, (type, call, _)) in enumerate(calls))))
    @test find_errors(program) == []
    @test [string(get_answer(program, Compiler.ASK_RESULT_TYPE, "f_$index($type)")) for (index, (type, _, _)) in enumerate(calls)] == last.(calls)
end
