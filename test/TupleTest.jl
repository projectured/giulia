# Tuples with a known number of parts: their types, their values, the places that get their parts, and the same tuples in the places of open types. Each run is
# compared with stock Julia, also where it ends with an error.

load_helpers("KeptObjects", "LanguageRun", "LanguageText")

const TUPLE_FUNCTIONS = TEXT_FUNCTIONS * """
    struct Point
        x::Int
        y::Int
    end
    struct Named
        name::String
        pair::Tuple{Int,Float64}
    end
    mutable struct Cell
        value::Int
        pair::Tuple{Int,String}
        open::Any
    end
    # The text of a value which is no tuple.
    function tell(value)::String
        if value isa Int
            return make_number_text(value)
        elseif value isa String
            return value
        elseif value isa Bool
            if value
                return "true"
            end
            return "false"
        elseif value === nothing
            return "nothing"
        elseif value isa UInt8
            return make_number_text(Int(value))
        elseif value isa Float64
            return make_number_text(Int(2.0 * value))
        elseif value isa Point
            return make_number_text(value.x + 10 * value.y)
        elseif value isa Vector{Int}
            return join_texts([tell(length(value)), " numbers"], "")
        end
        return "another value"
    end
    function join_shown(values::Vector{Any})
        texts = String[]
        for value in values
            push!(texts, tell(value))
        end
        return join_texts(texts, " ")
    end
    # The same value, for a caller that does not know its type.
    function hide(value)
        return value
    end
    """

# ---------------------------------------------------------------------------------------------------------------- tuples whose types the code knows

const KNOWN_TUPLES = TUPLE_FUNCTIONS * """
    function make_pair(text::String)
        return (ncodeunits(text), text)
    end
    function split_number(value::Int, unit::Int)::Tuple{Int,Int}
        return div(value, unit), rem(value, unit)
    end
    function find_pair(text::String)::Union{Nothing,Tuple{Int,Int}}
        if ncodeunits(text) > 0
            return (ncodeunits(text), 7)
        end
        return nothing
    end
    function make_empty()
        return ()
    end
    function sum_four(numbers::NTuple{4,Int})
        return numbers[1] + 10 * numbers[2] + 100 * numbers[3] + 1000 * numbers[4]
    end
    function pick(pair::Tuple{Int,Int})
        return "two numbers"
    end
    function pick(pair::Tuple{Int,String})
        return "a number and a text"
    end
    function pick(pair::Tuple{Any,Any})
        return "two values"
    end
    function pick(pair::Tuple{Int})
        return "one number"
    end
    function pick(pair::Tuple{})
        return "no part"
    end
    function pick(pair::Vector{Tuple{Int,Int}})
        return "pairs"
    end
    function each_pair(f, pairs::Vector{Tuple{Int,Int}})
        for pair in pairs
            f(pair)
        end
    end

    function run_index(text::String)
        pair = make_pair(text)
        deep = ((1, text), (2.5, (UInt8(3), nothing)), pair)
        return join_texts([tell(pair[1]), tell(pair[2]), tell(deep[1][1]), tell(deep[1][2]), tell(deep[2][1]), tell(deep[2][2][1]),
            tell(deep[2][2][2]), tell(deep[3][2]), tell((4,)[1]), tell(length(deep)), tell(length(())), tell(length((1,))),
            tell(length(pair))], " ")
    end
    function run_assignment(text::String)
        count, name = make_pair(text)
        high, low = split_number(count + 37, 10)
        first, second = 8, 9
        first, second = second, first
        (only,) = (6,)
        extra, _ = (1, 2, 3)
        third, = split_number(99, 10)
        first, name = (first + 1, "new", 3)
        return join_texts([tell(count), tell(name), tell(high), tell(low), tell(first), tell(second), tell(only), tell(extra), tell(third)], " ")
    end
    # A text of the values on the right side reads all values first. Another right side gives each variable its part when it reads the part, and the fields and
    # the elements get theirs after the last part.
    function run_places(text::String)
        numbers = [1, 2, 3, 4]
        i = 1
        numbers[i], i = 2, 4
        numbers[i], numbers[1] = numbers[1], numbers[i]
        cell = Cell(0, (0, ""), nothing)
        cell.value, cell.pair, cell.open = i, make_pair(text), i
        both = (2, 30)
        i, numbers[i] = both
        numbers[3], cell.value = both
        numbers[i], i = [7, 3]
        numbers[2], numbers[1] = numbers
        return join_texts([tell(numbers[1]), tell(numbers[2]), tell(numbers[3]), tell(numbers[4]), tell(i), tell(cell.value), tell(cell.pair[1]),
            tell(cell.pair[2]), tell(cell.open)], " ")
    end
    function run_array_parts(text::String)
        a, b = [ncodeunits(text), 5]
        values = Any[]
        push!(values, text)
        push!(values, b)
        c, d = values
        x, y = [(1, "one"), (2, "two")]
        return join_texts([tell(a), tell(b), tell(c), tell(d), tell(x[2]), tell(y[1])], " ")
    end
    function run_loops(text::String)
        total = 0
        pairs = [(1, 2), (3, ncodeunits(text))]
        for (left, right) in pairs
            total = 10 * total + left * right
        end
        for pair in pairs
            total = 10 * total + pair[2]
        end
        for (left, _) in pairs
            total = 10 * total + left
        end
        for part in (4, 5, ncodeunits(text))
            part == 5 && continue
            total = 10 * total + part
        end
        for part in split_number(27, 10)
            part == 7 && break
            total = 10 * total + part
        end
        for (index, name) in ((1, "a"), (2, text))
            total = 10 * total + index + ncodeunits(name)
        end
        for (a, b) in [[1, 2], [3, 4, 5]]
            total = total + a * b
        end
        return tell(total)
    end
    # The body gives each kind of a loop variable the value `nothing`, which the variable has no place for in the element.
    function run_changed_variables(text::String)
        texts = String[]
        for number in [1, 2]
            push!(texts, tell(number))
            number = nothing
            push!(texts, tell(number))
        end
        for index in 1:2
            push!(texts, tell(index))
            index = nothing
            push!(texts, tell(index))
        end
        for part in (text, "b")
            push!(texts, tell(part))
            part = nothing
            push!(texts, tell(part))
        end
        for (left, right) in [(1, 2.5)]
            push!(texts, tell(right))
            left, right = left + 1, nothing
            push!(texts, tell(left))
            push!(texts, tell(right))
        end
        return join_texts(texts, " ")
    end
    # Each pass of a loop has variables of its own, also when the loop gives them the parts of a tuple.
    function run_closures(text::String)
        functions = Function[]
        for (left, right) in [(1, 2), (3, 4)]
            push!(functions, (value::Int) -> value + 10 * left + 100 * right + ncodeunits(text))
        end
        found = Any[]
        for f in functions
            push!(found, f(1))
        end
        pairs = [(1, 2), (3, 4)]
        each_pair(((left, right)::Tuple{Int,Int},) -> push!(found, left + right), pairs)
        each_pair(pairs) do (left, right)::Tuple{Int,Int}
            push!(found, left * right)
        end
        add = ((a, b)::Tuple{Int,String}, c::Int) -> a + ncodeunits(b) + c
        push!(found, add((1, text), 5))
        pair = (7, text)
        read = () -> pair[1] + ncodeunits(pair[2])
        push!(found, read())
        push!(found, (((_, last)::NTuple{2,Int},) -> last)((1, 9)))
        return join_shown(found)
    end
    function run_equal(text::String)
        pair = make_pair(text)
        float = Float64(ncodeunits(text))
        nan = float * NaN
        return join_texts([tell(pair == (3, "abc")), tell(pair != (3, "abc")), tell(pair == (3, "abd")), tell(pair === (3, "abc")),
            tell(pair !== (3, "abc")), tell(pair == (3, "abc", 1)), tell(pair === (3,)), tell((float, 1) == (float, 1)),
            tell((nan, 1) == (nan, 1)), tell((nan, 1) === (nan, 1)), tell((0.0, 1) == (-0.0, 1)), tell((0.0, 1) === (-0.0, 1)),
            tell(() == ()), tell(() === ()), tell((1, (2, text)) == (1, (2, "abc"))), tell((1, (2, text)) === (1, (2, "abd"))),
            tell((nothing, 1) === (nothing, 1)), tell((1, true) === (1, 1)), tell((Int, :a) === (Int, :a)),
            tell((Point(1, 2), 3) === (Point(1, 2), 3)), tell((Point(1, 2), 3) === (Point(1, 3), 3))], " ")
    end
    function run_identity(text::String)
        numbers = [1]
        others = [1]
        pair = (1, hide(text))
        return join_texts([tell((numbers, 1) === (numbers, 1)), tell((numbers, 1) === (others, 1)), tell(pair === (1, "abc")),
            tell(pair === (1, text)), tell(pair === (1, 2)), tell((hide(1), hide(nothing)) === (1, nothing)),
            tell((hide(1.5), 2) === (1.5, hide(2)))], " ")
    end
    function run_selection(text::String)
        return join_texts([tell(pick((1, 2))), tell(pick((1, text))), tell(pick((text, 1))), tell(pick((1,))), tell(pick(())), tell(pick([(1, 2)])),
            tell(pick((1, 2.5))), tell(pick((nothing, text)))], " ")
    end
    function run_types(text::String)
        pair = find_pair(text)
        if pair === nothing
            return "nothing"
        end
        first, second = pair
        four = (first, 2, 3, 4)
        mixed = (1, text, 1.5)
        return join_texts([tell(first), tell(second), tell(sum_four(four)), tell(pair isa Tuple{Int,Int}), tell(four isa NTuple{4,Int}),
            tell(mixed isa Tuple{Int,Any,Any}), tell(mixed isa Tuple{Int,Int,Any}), tell((1, hide(text)) isa Tuple{Int,String}),
            tell((1, hide(text)) isa Tuple{Int,Int}), tell((1, hide(text)) isa Tuple{Any,Union{Int,String}}),
            tell(typeof(four) === NTuple{4,Int}), tell(typeof(mixed) === typeof((2, "", 2.0))), tell(typeof(()) === Tuple{}),
            tell(find_pair("") isa Nothing)], " ")
    end
    # A tuple changes its form where a place has another tuple type, as in a field, an array, an argument and a result.
    function make_wide(text::String)::Tuple{Any,Union{Nothing,String},Tuple{Any,Int}}
        return (ncodeunits(text), text, (text, 5))
    end
    function run_conversions(text::String)
        wide = make_wide(text)
        places = Tuple{Any,Int}[]
        push!(places, (1, 2))
        push!(places, (text, 3))
        push!(places, (nothing, 4))
        places[1] = (2.5, 6)
        named = Named(text, (1, 2.5))
        found = Any[]
        for value in (wide[1], wide[2], wide[3][1], wide[3][2], length(places), named.pair[1], named.pair[2])
            push!(found, value)
        end
        for (value, number) in places
            push!(found, value)
            push!(found, number)
        end
        return join_shown(found)
    end
    function run_chosen(text::String)
        numbers = (4, 5, 6)
        total = 0
        for index in 1:length(numbers)
            total = 10 * total + numbers[index]
        end
        names = ("a", text)
        return join_texts([tell(total), tell(names[div(ncodeunits(text), 3) + 1]), tell(numbers[rem(ncodeunits(text), 3) + 1])], " ")
    end
    # The search for free memory finds what only a tuple names, in an array, in a field and in a variable.
    function run_memory(text::String)
        pairs = Tuple{Int,Vector{Int},Tuple{String,Any}}[]
        kept = ([0], (join_texts([text, "x"], "-"), hide([1, 2])))
        for index in 1:20000
            pair = (index, [index, index], (join_texts([text, "y"], "-"), [index]))
            if rem(index, 1000) == 0
                push!(pairs, pair)
            end
        end
        total = 0
        for (index, numbers, name) in pairs
            total = total + index + numbers[2] + ncodeunits(name[1])
        end
        return join_texts([tell(total), tell(kept[1]), tell(kept[2][1]), tell(kept[2][2])], " ")
    end
    # A branch and a loop meet with tuples of other types, and the type of now is that of the last value.
    function run_joined(text::String)
        pair = (1, 2)
        if ncodeunits(text) > 1
            pair = (3, nothing)
        end
        last = pair[2]
        while length(pair) == 2 && !(pair[2] === nothing)
            pair = (pair[1], nothing)
        end
        texts = [tell(last), tell(pair[1]), tell(pair[2] === nothing)]
        value = (hide(text), 1)
        if value[1] isa String && value isa Tuple{String,Int}
            push!(texts, value[1])
        end
        return join_texts(texts, " ")
    end
    function fail_few(text::String)
        a, b, c = [ncodeunits(text), 2]
        return tell(a)
    end
    function fail_order(text::String)
        a = 5
        try
            a, b = [7]
        catch
            return tell(a)
        end
        return "no error"
    end
    function fail_index(text::String)
        return tell((1, 2)[ncodeunits(text) + 1])
    end
    function fail_type(text::String)
        a, b = (hide(text), 2)
        return tell(a::Int)
    end
    """

"The calls of the functions of a program that get a text."
make_calls(program::String) = [String(m.captures[1]) => argument for m in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, program) for argument in ("", "abc")]

@testset "tuples whose types the code knows" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(KNOWN_TUPLES, make_calls(KNOWN_TUPLES); copy_limit) == []
    end
end

# A place of a tuple with a written type, as in `first, second::Int = value`. The variable changes each value into its type, also the ones after the first.

const TYPED_PLACE_FUNCTIONS = TUPLE_FUNCTIONS * """
    struct Steps
        first::Any
        second::Any
    end
    function Base.iterate(steps::Steps, place::Int = 1)
        if place > 2
            return nothing
        end
        return (place == 1 ? steps.first : steps.second, place + 1)
    end
    """

const TYPED_PLACE_VALUES = ["(3, 4)", "hide((3, 4))", "hide((3, 4.0))", "hide((3, 4.5))", "hide((3, \"a\"))", "hide((3.0, 0x04, 5))", "[3, 4]", "hide([3.5, 4.0])", "Steps(3, 4.0)", "hide(Steps(2.0, 4))", "hide(Steps(3, nothing))", "hide((3,))", "hide(nothing)"]

const TYPED_PLACE_FORMS = ["first, second::Int = VALUE\nreturn join_shown(Any[first, second])", "first::Int, second = VALUE\nreturn join_shown(Any[first, second])", "(first::Any, second::Float64) = VALUE\nreturn join_shown(Any[first, second])",
                           "local first, second::Int = VALUE\nsecond = 7.0\nreturn join_shown(Any[first, second])", "second = 5\nlet (first, second::Int) = VALUE\nreturn join_shown(Any[first, second])\nend",
                           "total = 0\nfor index in 1:3\nfirst, second::Int = VALUE\ntotal += second\nsecond = hide(2.0 * index)\ntotal += second\nend\nreturn tell(total)",
                           "first, second::Int = VALUE\nread = () -> second\nsecond = hide(9.0)\nreturn join_shown(Any[first, read()])", "first, second::Int = VALUE\nchange = () -> begin\nsecond = hide(8.0)\nreturn second\nend\nreturn join_shown(Any[change(), second])",
                           "first, second::Int = VALUE\nread = () -> second\nsecond = hide(9.5)\nreturn join_shown(Any[first, read()])", "whole = (first, second::Int) = VALUE\nreturn join_shown(Any[whole isa Tuple, first, second])",
                           "first, second::Union{Nothing,Int} = VALUE\nreturn join_shown(Any[first, second])", "first, second::Int = hide(1), hide(2.0)\nthird, second = VALUE\nreturn join_shown(Any[first, second, third])"]

@testset "a place of a tuple with a written type" begin
    bodies = [replace(form, "VALUE" => value) for form in TYPED_PLACE_FORMS for value in TYPED_PLACE_VALUES]
    runs = join("function run_$place(text::String)\n$body\nend\n" for (place, body) in enumerate(bodies))
    calls = ["run_$place" => "a" for place in eachindex(bodies)]
    for is_direct in (false, true)
        found = find_differences(TYPED_PLACE_FUNCTIONS * runs, calls; is_direct)
        @test [(bodies[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in found] == []
    end
end

# An assignment to a tuple keeps the call that gives the elements of an open value. This call is no list of written types, also for the search for the variables of a closure behind it.
const OPEN_TUPLE_FORMS = ["first, _ = VALUE\nread(place) = place + first\nreturn join_shown(Any[read(1)])", "_, second = VALUE\nread = place -> place + second\nreturn join_shown(Any[read(1), read(2)])",
                          "first, second = VALUE\nread = () -> second\nsecond = hide(9)\nreturn join_shown(Any[first, read()])", "first, second = VALUE\nchange = () -> begin\nsecond = 7\nreturn 1\nend\nreturn join_shown(Any[change(), first, second])",
                          "first, second, third = (VALUE..., 5)\nread = () -> third\nthird = hide(6)\nreturn join_shown(Any[first, second, read()])", "local first, _ = VALUE\nread = () -> first\nfirst = hide(8)\nreturn join_shown(Any[read()])",
                          "let (first, _) = VALUE\nread = () -> first\nreturn join_shown(Any[read()])\nend", "total = 0\nfor index in 1:3\n_, second = VALUE\nadd() = (total += second)\nadd()\nend\nreturn tell(total)"]

@testset "a tuple of an open value before a closure" begin
    bodies = [replace(form, "VALUE" => value) for form in OPEN_TUPLE_FORMS for value in ["(3, 4)", "hide((3, 4))", "hide((3, 4.5))", "hide([3, 4])", "hide(Steps(2.0, 4))"]]
    runs = join("function run_$place(text::String)\n$body\nend\n" for (place, body) in enumerate(bodies))
    calls = ["run_$place" => "a" for place in eachindex(bodies)]
    for is_direct in (false, true)
        found = find_differences(TYPED_PLACE_FUNCTIONS * runs, calls; is_direct)
        @test [(bodies[parse(Int, chopprefix(name, "run_"))], expected, result) for ((name, _), expected, result) in found] == []
    end
end

@testset "a value with too few elements says how many it has" begin
    values = ["3" => 1, "2.5" => 1, "0x07" => 1, "true" => 1, "'c'" => 1, "\"a\"" => 1, "\"\"" => 0, "1 => 2" => 2, "[7, 8]" => 2, "Any[7]" => 1, "(7,)" => 1, "(a = 7, b = 8)" => 2]
    pairs = "struct Pair{A,B}\nfirst::A\nsecond::B\nend\nfunction Base.:(=>)(first::A, second::B) where {A, B}\nreturn Pair{A,B}(first, second)\nend\n"
    runs = join("function run_$place(text::String)\nfirst, second, third = hide($value)\nreturn text\nend\n" for (place, (value, _)) in enumerate(values))
    results = run_calls(compile_program(TUPLE_FUNCTIONS * pairs * runs), ["run_$place" => "a" for place in eachindex(values)])
    @test [value => result.text for ((value, count), result) in zip(values, results) if result.text != "the index $(count + 1) is outside, the number of elements is $count"] == []
end

# Tuples together with the own methods of the operations, and with the variables that closures share.
const TUPLES_AND_OTHERS = TUPLE_FUNCTIONS * """
    struct Color
        red::Int
        name::String
    end
    function Base.:(==)(a::Color, b::Color)
        return a.red == b.red
    end
    mutable struct Grid
        numbers::Vector{Int}
        count::Int
    end
    function Base.getindex(grid::Grid, row::Int, column::Int)
        return grid.numbers[2 * row + column - 2]
    end
    function Base.setindex!(grid::Grid, number::Int, row::Int, column::Int)
        grid.numbers[2 * row + column - 2] = number
        grid.count = grid.count + 1
    end
    function Base.getindex(grid::Grid)
        return grid.count
    end
    function Base.setindex!(grid::Grid, count::Int)
        grid.count = count
    end
    function make_grid()
        return Grid([1, 2, 3, 4], 0)
    end
    function show_grid(grid::Grid)
        shown = Any[]
        push!(shown, grid[1, 1])
        push!(shown, grid[1, 2])
        push!(shown, grid[2, 1])
        push!(shown, grid[2, 2])
        push!(shown, grid[])
        return join_shown(shown)
    end
    function make_three(number::Int)
        return (number, number + 1, number + 2)
    end

    function run_own_equal(text::String)
        a = Color(ncodeunits(text), "a")
        b = Color(3, "b")
        shown = Any[]
        push!(shown, (a, 1) == (b, 1))
        push!(shown, (a, 1) != (b, 1))
        push!(shown, (a, 1) === (b, 1))
        push!(shown, (1, a) == (2, b))
        push!(shown, (a,) == (a, b))
        push!(shown, (a, (2, b)) == (b, (2, a)))
        push!(shown, ([a, b], "x") == ([b, b], "x"))
        push!(shown, [(a, 1), (b, 2)] == [(b, 1), (a, 2)])
        push!(shown, [(a, 1)] != [(b, 1)])
        return join_shown(shown)
    end
    function run_equal_parts(text::String)
        nan = 0.0 / 0.0
        count = ncodeunits(text)
        shown = Any[]
        push!(shown, ([count], 1.5) == ([3], 1.5))
        push!(shown, (nan, 1) == (nan, 1))
        push!(shown, (0.0, count) == (-0.0, 3))
        push!(shown, (0.0,) === (-0.0,))
        push!(shown, () == ())
        push!(shown, () != ())
        push!(shown, (nothing, text) == (nothing, "abc"))
        push!(shown, (Point(1, count), true) == (Point(1, 3), true))
        push!(shown, (count, 1) == [count, 1])
        return join_shown(shown)
    end
    # The next parts are not compared after two that are not equal.
    function run_equal_order(text::String)
        long = [Color(1, "a"), Color(ncodeunits(text), "b")]
        shown = Any[]
        push!(shown, (1, long, 2) == (2, long, 2))
        push!(shown, (1, long, 2) == (1, [Color(1, "c"), Color(3, "d")], 2))
        return join_shown(shown)
    end

    function run_own_places(text::String)
        grid = make_grid()
        cell = Cell(1, (2, "b"), nothing)
        grid[2, 1], grid[], cell.value = make_three(ncodeunits(text))
        shown = Any[]
        push!(shown, show_grid(grid))
        push!(shown, cell.value)
        grid[1, 1], grid[2, 2] = grid[2, 2], grid[1, 1]
        push!(shown, show_grid(grid))
        grid[], total, grid[1, 2] = [7, 8, 9]
        push!(shown, total)
        push!(shown, show_grid(grid))
        for (row, column) in [(1, 1), (2, 2)]
            grid[row, column], _ = (row * 10 + column, "no")
        end
        push!(shown, show_grid(grid))
        return join_shown(shown)
    end
    function fail_own_place(text::String)
        grid = make_grid()
        a, grid[5, 1] = make_three(ncodeunits(text))
        return tell(a)
    end

    function run_shared_parts(text::String)
        a, b = ncodeunits(text), 2
        name = text
        add = () -> begin
            a = a + b
            name = combine_texts([name, "."])
            return a
        end
        shown = Any[]
        push!(shown, add())
        push!(shown, a)
        a, b = b, a
        GC.gc()
        push!(shown, add())
        a, name = (add(), "new")
        push!(shown, a)
        push!(shown, name)
        return join_shown(shown)
    end
    function run_shared_texts(text::String)
        name, number = (text, 1)
        add = () -> begin
            name, number = combine_texts([name, "."]), number + ncodeunits(name)
            return number
        end
        shown = Any[]
        push!(shown, add())
        push!(shown, add())
        push!(shown, name)
        GC.gc()
        name, number = (combine_texts(["new", text]), 5)
        GC.gc()
        push!(shown, add())
        push!(shown, name)
        return join_shown(shown)
    end
    # Each pass of a loop has its own parts, and the closures of the pass share them.
    function run_shared_loop(text::String)
        actions = Function[]
        for (number, name) in [(1, "a"), (2, text), (3, "ccc")]
            push!(actions, () -> begin
                number = number + ncodeunits(name)
                name = combine_texts([name, "+"])
                return number
            end)
            number = number * 100
        end
        GC.gc()
        shown = Any[]
        for action in actions
            push!(shown, action())
            push!(shown, action())
        end
        return join_shown(shown)
    end
    function run_shared_argument(text::String)
        make = ((number, name)::Tuple{Int,String},) -> begin
            return () -> begin
                number = number + 1
                name = combine_texts([name, "!"])
                return combine_texts([tell(number), name])
            end
        end
        first = make((ncodeunits(text), text))
        second = make((10, "b"))
        shown = Any[]
        push!(shown, first())
        push!(shown, first())
        push!(shown, second())
        push!(shown, first())
        return join_shown(shown)
    end
    # A shared variable that holds a tuple, and one that is nothing at first.
    function run_shared_tuple(text::String)
        pair = (ncodeunits(text), text)
        found = nothing
        change = () -> begin
            found = pair
            pair = (pair[1] + 1, combine_texts([pair[2], "."]))
            return pair[1]
        end
        shown = Any[]
        push!(shown, found === nothing)
        push!(shown, change())
        push!(shown, change())
        push!(shown, pair[2])
        GC.gc()
        held = found
        if held !== nothing
            push!(shown, held == (4, "abc."))
        end
        push!(shown, pair == (5, "abc.."))
        return join_shown(shown)
    end
    function run_local_function(text::String)
        first, second = 1, ncodeunits(text)
        function step(count::Int)::Int
            if count == 0
                return first
            end
            first, second = second, first + second
            return step(count - 1)
        end
        shown = Any[]
        push!(shown, step(5))
        push!(shown, first)
        push!(shown, second)
        return join_shown(shown)
    end
    """

@testset "tuples with own operations and with shared variables" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(TUPLES_AND_OTHERS, make_calls(TUPLES_AND_OTHERS); copy_limit) == []
    end
end

# Each use of a tuple whose types the code knows, and two functions that make a value in memory.
const REGISTER_PROGRAM = """
    struct Point
        x::Int
        corner::Tuple{Int,Float64}
    end
    mutable struct Cell
        value::Int
    end
    function split_number(value::Int, unit::Int)
        return div(value, unit), rem(value, unit)
    end
    function add_parts(pair::Tuple{Int,Float64}, scale::Int)
        count, size = pair
        return (count * scale, (size, true))
    end
    function use_tuples(value::Int, pairs::Vector{Tuple{Int,Int}})
        high, low = split_number(value, 10)
        high, low = low, high
        point = Point(high, (low, 1.5))
        total = add_parts(point.corner, 2)[1]
        for (a, b) in pairs
            total = total + a * b
        end
        for part in (high, low, total)
            total = total + part
        end
        pairs[1], total = (total, 1), total + length((1, 2))
        if (high, low) == (low, high) || (high, point) === (low, point) || typeof((high, 1)) === Tuple{Int,Int}
            return (total, nothing)
        end
        return (high, nothing)
    end
    function make_open(value::Int)::Any
        return (value, 1.5)
    end
    function make_cell(value::Int)
        return (Cell(value), 1)
    end
    """

@testset "a tuple whose types the code knows makes no value in memory" begin
    program = ask_about(REGISTER_PROGRAM)
    @test find_errors(program) == []
    takes_memory(slot) = occursin(r"call [^\n]*@(make_object|make_tuple|allocate|make_array)\(", get_answer(program, Compiler.ASK_CODE, slot))
    @test takes_memory.(["split_number(Int, Int)", "add_parts(Tuple{Int,Float64}, Int)", "use_tuples(Int, Vector{Tuple{Int,Int}})"]) == [false, false, false]
    @test takes_memory.(["make_open(Int)", "make_cell(Int)"]) == [true, true]
end

# ---------------------------------------------------------------------------------------------------------------- tuples in the places of open types

const OPEN_TUPLES = TUPLE_FUNCTIONS * """
    # The reason of the end of the run is the print of this exception.
    struct Shown <: Exception
        value::Any
    end
    struct Small
        a::UInt8
        b::Int16
    end
    struct Mixed
        a::Bool
        text::String
        b::UInt8
    end
    struct Holder
        pair::Tuple{Int,Any}
        other::Union{Nothing,Tuple{Bool,Int}}
    end
    struct Tree
        parts::Tuple{Any,Any}
    end
    # A value with its place in a list, so that the function gives each kind of a part.
    function make_part(place::Int, text::String)::Any
        if place == 1
            return UInt8(7)
        elseif place == 2
            return text
        elseif place == 3
            return true
        elseif place == 4
            return Small(UInt8(1), Int16(2))
        elseif place == 5
            return nothing
        elseif place == 6
            return [1, 2]
        elseif place == 7
            return Mixed(true, text, UInt8(9))
        elseif place == 8
            return 1.5f0
        elseif place == 9
            return (UInt8(3), (text, 2.5), 'x')
        elseif place == 10
            return Cell(1, (2, text), nothing)
        elseif place == 11
            return Int16(300)
        elseif place == 12
            return :name
        elseif place == 13
            return ()
        elseif place == 14
            return Int
        end
        return place
    end
    function make_box(value::Int, text::String)::Any
        return (value, text)
    end
    function is_known(value)
        return value isa Tuple{Int,String}
    end
    # Which types a value has.
    function describe(value)::String
        texts = String[]
        if value isa Tuple{Int,Int}
            push!(texts, "Int Int")
        end
        if value isa Tuple{Any,Any}
            push!(texts, "two")
        end
        if value isa Tuple{Int,String}
            push!(texts, "Int String")
        end
        if value isa Tuple{Union{Int,Nothing},Any}
            push!(texts, "Int or nothing")
        end
        if value isa Tuple{Tuple{Int,Any},Any}
            push!(texts, "nested")
        end
        if value isa Tuple{Any,Union{Tuple{Int},Tuple{Any,String}}}
            push!(texts, "nested in a union")
        end
        if value isa Union{Nothing,Tuple{Any}}
            push!(texts, "nothing or one")
        end
        if value isa Tuple{}
            push!(texts, "empty")
        end
        if value isa Tuple{Any,Vector{Int},Any}
            push!(texts, "an array")
        end
        return join_texts(texts, ", ")
    end
    function make_values(text::String)
        values = Any[]
        push!(values, (1, 2))
        push!(values, (1, text))
        push!(values, (nothing, 2.5))
        push!(values, ((1, text), 2))
        push!(values, (1, (2,)))
        push!(values, (1, (hide(text), text)))
        push!(values, nothing)
        push!(values, (text,))
        push!(values, ())
        push!(values, (hide(1), [1], ()))
        push!(values, 5)
        push!(values, ((hide(nothing), 1), 1))
        return values
    end

    function run_unbox(text::String)
        value = make_box(4, text)
        if value isa Tuple{Int,String}
            count, name = value
            return join_texts([tell(count), name, tell(value[1])], " ")
        end
        return "another type"
    end
    function run_describe(text::String)
        texts = String[]
        for value in make_values(text)
            push!(texts, describe(value))
        end
        return join_texts(texts, "; ")
    end
    # Each kind of a part, at each place after a part of another size.
    function run_parts(text::String)
        texts = String[]
        for place in 1:15
            first = make_part(place, text)
            for other in 1:15
                tuple = (first, true, make_part(other, text), UInt8(place))
                value = hide(tuple)
                again = hide((make_part(place, text), true, hide(make_part(other, text)), UInt8(place)))
                if value isa Tuple{Any,Bool,Any,UInt8}
                    if !(value[1] === first) || !value[2] || Int(value[4]) != place
                        push!(texts, "a part is wrong")
                    end
                    a, b, c = value
                    if value === again
                        push!(texts, "same")
                    end
                else
                    push!(texts, "another type")
                end
            end
        end
        return join_texts(texts, " ")
    end
    function run_identity(text::String)
        values = make_values(text)
        others = make_values(text)
        texts = String[]
        for value in values
            for other in others
                if value === other
                    push!(texts, "1")
                else
                    push!(texts, "0")
                end
            end
        end
        return join_texts(texts, "")
    end
    # `objectid` is the same for equal tuples, and also for a tuple whose types the code knows.
    function run_object_id(text::String)
        values = make_values(text)
        others = make_values(text)
        texts = String[]
        for index in 1:length(values)
            push!(texts, tell(objectid(values[index]) == objectid(others[index])))
        end
        pair = (4, (text, 2.5), hide(text))
        push!(texts, tell(objectid(pair) == objectid(hide(pair))))
        push!(texts, tell(objectid((1, 2)) == objectid(hide((1, 3)))))
        push!(texts, tell(objectid(()) == objectid(hide(()))))
        return join_texts(texts, " ")
    end
    function run_loops(text::String)
        texts = String[]
        for part in (1, text, nothing, 2.5)
            push!(texts, tell(part))
        end
        for part in (1, (2, text), [1])
            push!(texts, describe(part))
        end
        names = (4, text, nothing)
        for index in 1:3
            push!(texts, tell(names[index]))
        end
        for pair in (("a", 1), (2, "b"))
            push!(texts, describe(pair))
        end
        return join_texts(texts, " ")
    end
    function count_parts(value::Union{Nothing,Tuple{Int,Int}})
        if value === nothing
            return 0
        end
        return value[1] + value[2]
    end
    function run_union(text::String)
        pair = nothing
        if ncodeunits(text) > 0
            pair = (ncodeunits(text), 2)
        end
        holder = Holder((1, text), (true, 3))
        cell = Cell(1, (2, text), (text, 3))
        cell.pair = (5, "new")
        cell.open = cell.pair
        other = holder.other
        texts = [tell(count_parts(pair)), tell(holder.pair[2]), describe(cell.open)]
        if !(other === nothing)
            push!(texts, tell(other[2]))
        end
        return join_texts(texts, " ")
    end
    # The search for free memory finds and moves what an open tuple names.
    function run_memory(text::String)
        kept = Any[]
        for index in 1:3000
            value = hide((UInt8(rem(index, 200)), join_texts([text, "x"], "-"), (index, [index, hide(index)::Int]), hide(Mixed(true, join_texts([text, "z"], "-"), UInt8(1)))))
            if rem(index, 100) == 0
                push!(kept, value)
            end
        end
        total = 0
        for value in kept
            if value isa Tuple{UInt8,String,Tuple{Int,Vector{Int}},Mixed}
                total = total + Int(value[1]) + ncodeunits(value[2]) + value[3][1] + value[3][2][2] + ncodeunits(value[4].text)
            end
        end
        return tell(total)
    end
    function run_catch(text::String)
        texts = String[]
        for index in 0:3
            try
                push!(texts, tell((1, text)[index]))
            catch exception
                if exception isa BoundsError
                    value = exception.a
                    push!(texts, describe(value))
                end
            end
        end
        return join_texts(texts, " ")
    end
    function fail_show_simple(text::String)
        throw(Shown((1, text, 'b', :c, 1.5f0, nothing, Int, [1], (2,), ())))
    end
    function fail_show_small(text::String)
        throw(Shown((UInt8(1), true, Small(UInt8(1), Int16(2)), (Int16(3), hide(text)), -0.0, (true, 1.5f0))))
    end
    function fail_show_arrays(text::String)
        first = [(1, 2), (3, 4)]
        second = [(1, text)]
        third = [(UInt8(1), 2.0f0)]
        fourth = [(true, 1)]
        fifth = Tuple{Int,Int}[]
        sixth = [()]
        seventh = Tuple{Int,Any}[]
        push!(seventh, (1, 2))
        push!(seventh, (1, text))
        eighth = Union{Nothing,Tuple{Int,Bool}}[]
        push!(eighth, nothing)
        push!(eighth, (1, true))
        ninth = [((1, true), text)]
        tenth = [([(true, 1)], 1)]
        throw(Shown((first, second, third, fourth, fifth, sixth, seventh, eighth, ninth, tenth)))
    end
    function fail_show_any(text::String)
        values = make_values(text)
        push!(values, Holder((1, true), (true, 1)))
        push!(values, Tuple{}[])
        push!(values, (1, 2, 3, 4))
        push!(values, NTuple{4,Int}[])
        throw(Shown(values))
    end
    # An array in a tuple which is in the array.
    function fail_show_circle(text::String)
        values = Any[]
        push!(values, (values, text))
        push!(values, Tree((values, 1)))
        throw(Shown((1, values)))
    end
    function fail_show_type(text::String)
        throw(Shown((typeof((1, text)), Tuple{Int,Any}, NTuple{4,Int}, Tuple{String,Int,Int,Int,Int})))
    end
    function fail_assert(text::String)
        value = make_box(1, text)
        pair = value::Tuple{Int,Int}
        return tell(pair[1])
    end
    function fail_assert_number(text::String)
        return tell(make_box(1, text)::Int)
    end
    function run_assert(text::String)
        pair = make_box(1, text)::Tuple{Any,String}
        return join_texts([tell(pair[1]), pair[2]], " ")
    end
    function fail_index(text::String)
        return tell((1, text)[ncodeunits(text) + 2])
    end
    # The call of a value tests each type in the tuple that it gives.
    function sum_two(pair::Tuple{Int,Int})
        return pair[1] + pair[2]
    end
    function get_first(pair::Tuple{Any,Any})
        return pair[1]
    end
    function get_first(pair::Tuple{Any,Any}, other::Int)
        return other
    end
    function count_pair(pair::Union{Nothing,Tuple{Int,Any}})
        if pair === nothing
            return 0
        end
        return pair[1]
    end
    function call_with(f, value)
        return tell(f(value))
    end
    function run_calls_of_values(text::String)
        texts = [call_with(sum_two, (1, 2)), call_with(get_first, (text, 2)), call_with(count_pair, nothing), call_with(count_pair, (4, text)),
            call_with(((a, b)::Tuple{Int,String},) -> a, (6, text)), call_with((pair::Tuple{Any,String}) -> pair[2], (6, text)),
            call_with((pair::Union{Nothing,Tuple{Int,Int}}) -> pair === nothing, nothing), call_with(((a, b)::Vector{Int},) -> b, [1, 2])]
        return join_texts(texts, " ")
    end
    function fail_call_function(text::String)
        return call_with(sum_two, (1, text))
    end
    function fail_call_count(text::String)
        return call_with(get_first, (1, 2, 3))
    end
    function fail_call_number(text::String)
        return call_with(get_first, 1)
    end
    function fail_call_union(text::String)
        return call_with(count_pair, (text, 1))
    end
    function fail_call_closure(text::String)
        return call_with(((a, b)::Tuple{Int,Int},) -> a, (1, text))
    end
    function fail_call_closure_number(text::String)
        return call_with(((a, b)::Tuple{Int,Int},) -> a, 5)
    end
    function fail_call_closure_array(text::String)
        return call_with(((a, b)::Vector{Int},) -> b, [1])
    end
    """

@testset "tuples in the places of open types" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(OPEN_TUPLES, make_calls(OPEN_TUPLES); copy_limit) == []
    end
end

# The ways of a tuple into memory that need no box of the whole tuple in the text of the method, and a loop whose variable gets values of other types.
const MEMORY_OF_TUPLES = TUPLE_FUNCTIONS * """
    function read_tested(value)
        if value isa Tuple{Int,Any}
            return value[1]
        end
        return 0
    end
    function read_exact(value)
        if value isa Tuple{Int,Int}
            return value[1]
        end
        return 0
    end
    function widen(value::Int)::Tuple{Int,Any}
        return (1, value)
    end
    function widen_text(value::String)::Tuple{Int,Any}
        return (1, value)
    end
    function count_changed(values::Vector{Int})
        count = 0
        for value in values
            count = count + value
            value = nothing
        end
        return count
    end
    function count_changed_parts(values::Vector{Tuple{Int,String}})
        count = 0
        for (value, text) in values
            count = count + value
            value = nothing
        end
        return count
    end
    function limit(index::Int, last::Int)
        if index > last
            return last
        end
        return index
    end
    function choose(index::Int)
        return (1, 2, 3)[index]
    end
    function choose_mixed(index::Int)
        return (1, "a")[index] isa Int
    end
    function count_mixed()
        count = 0
        for part in (1, "a")
            count = count + 1
        end
        return count
    end
    # The part with names lies in a box, which is a new object. The box holds a text of the program.
    function name_parts(first, second)::NamedTuple
        return (; first, second)
    end
    function widen_named(value::Int)::Tuple{NamedTuple,Int}
        return (name_parts([value], "written"), value)
    end
    function run_all(text::String)
        size = ncodeunits(text) + 1
        count = read_tested(hide((size, 2))) + read_exact(hide((size, 2))) + widen(size)[1] + widen_text(text)[1] + widen_named(size)[2] + count_changed([1, 2, size])
        count = count + count_changed_parts([(size, text), (3, text)]) + choose(limit(size, 3)) + count_mixed()
        return tell((count, choose_mixed(limit(size, 2))))
    end
    """

@testset "a method with tuples makes and keeps only what its summary says" begin
    # Julia writes this type with `Vararg{Int64, 5}`.
    @test describe_exact_type(Tuple{String,Int,Int,Int,Int,Int}) == "Tuple{String,Int,Int,Int,Int,Int}"
    declared_methods = 0
    for text in (KNOWN_TUPLES, TUPLES_AND_OTHERS, OPEN_TUPLES, MEMORY_OF_TUPLES)
        program = ask_about(text)
        check = start_kept_check!(slot -> Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)), (slot, result) -> list_result_objects(program, slot, result))
        declared_text, declared, with_bytes = declare_made_bytes(program, text)
        @test find_differences(declared_text, make_calls(text); safety_level = 2, change = add_kept_check) == []
        @test unique(check.faults) == []
        @test find_memory_differences(program) == []
        declared_methods += declared
    end
    println(declared_methods)
    makes_nothing(slot) = Compiler.read_fact_value(get_answer(ask_about(MEMORY_OF_TUPLES), Compiler.ASK_MAKES_NOTHING, slot)) == Compiler.FACT_YES
    @test makes_nothing.(["read_exact(Any)", "widen_text(String)", "choose(Int)"]) == [true, true, true]
    @test makes_nothing.(["read_tested(Any)", "widen(Int)", "count_changed(Vector{Int})", "count_changed_parts(Vector{Tuple{Int,String}})", "choose_mixed(Int)", "count_mixed()"]) ==
          fill(false, 6)
end

# ------------------------------------------------------------------------------------------------------------------------- the keywords and `invoke`

const TUPLES_AND_KEYWORDS = TUPLE_FUNCTIONS * """
    # The declared type of the keyword has parts of exact types, so the run tests each part that can have another type.
    function add_pair(value::Int; pair::Tuple{Int,Int} = (1, 2))
        return value + pair[1] * 10 + pair[2] * 100
    end
    function add_pair(value::String; pair::Tuple{Int,Any} = (3, value))
        return pair[1]
    end
    function describe(pair::Tuple{Int,Any}; times::Int = 2)
        return tell(pair[1] * times)
    end
    @noinline function describe(pair::Tuple{String,Any}; times::Int = 3, other::Union{Nothing,Tuple{Int,Int}} = nothing)
        if other === nothing
            return join_texts([pair[1], tell(times)], " ")
        end
        return tell(other[1] + times)
    end
    # Only the first method has a keyword, so a call with one never selects by the types in the tuple.
    function mark(value; size::Int = 1)
        return size
    end
    function mark(pair::Tuple{Int,Int})
        return 0
    end
    function pick(pair::Tuple{Any,Any})
        return "two values"
    end
    function pick(pair::Tuple{Int,Int})
        return "two numbers"
    end
    function join_two(first::Int, second)
        return "a number"
    end
    function join_two(first, second::Tuple{Any,Int})
        return "a pair with a number"
    end
    function join_two(first::String, second::Tuple{Int,Int})
        return "two numbers"
    end
    # Keep the place of each value in the order of the run.
    function note!(places::Vector{Int}, place::Int)
        push!(places, place)
        return place
    end

    function run_keywords(text::String)
        known = (4, 5)
        open = (hide(4), 5)
        return join_texts([tell(add_pair(1)), tell(add_pair(1; pair = known)), tell(add_pair(1; pair = open)), tell(add_pair(1; pair = hide(known))),
            tell(add_pair(text)), tell(add_pair(text; pair = (hide(7), hide(text)))), tell(add_pair(hide(1); pair = open)),
            tell(add_pair(hide(text); pair = (6, text)))], " ")
    end
    function run_values(text::String)
        return join_texts([describe((4, text)), describe((4, hide(text)); times = 5), describe((text, 1)), describe((text, 1); times = 5, other = (6, 7)),
            describe((text, 1); other = hide((6, 7))), describe((text, 1); other = hide(nothing))], " ")
    end
    function run_selection(text::String)
        value = hide((1, 2))
        return join_texts([tell(mark(value; size = 5)), tell(mark((1, 2))), tell(mark((1, 2); size = 6))], " ")
    end
    function run_invoke(text::String)
        known = (1, 2)
        open = (hide(1), 2)
        first = hide(text)
        return join_texts([pick(known), invoke(pick, Tuple{Tuple{Any,Any}}, known), invoke(pick, Tuple{Tuple{Any,Any}}, open),
            invoke(pick, Tuple{Tuple{Int,Int}}, open), invoke(pick, Tuple{Tuple{Int,Int}}, hide(known)), invoke(pick, Tuple{typeof(known)}, hide(known)),
            invoke(join_two, Tuple{typeof(first), Tuple{Any,Int}}, first, known), invoke(join_two, Tuple{typeof(first), Tuple{Any,Int}}, first, hide(known)),
            invoke(join_two, Tuple{typeof(first), Tuple{Int,Int}}, first, open),
            invoke(describe, Tuple{Tuple{Int,Any}}, open; times = 7)], ", ")
    end
    function fail_keyword(text::String)
        return tell(add_pair(1; pair = (hide(text), 2)))
    end
    function fail_open_keyword(text::String)
        return tell(add_pair(1; pair = hide((1, text))))
    end
    function fail_union(text::String)
        return describe((text, 1); other = hide((1, text)))
    end
    function fail_selected_keyword(text::String)
        return tell(add_pair(hide(1); pair = (3, hide(text))))
    end
    function fail_invoke(text::String)
        return invoke(pick, Tuple{Tuple{Int,Int}}, (1, hide(text)))
    end
    function fail_open_invoke(text::String)
        return invoke(pick, Tuple{Tuple{Any,Any}}, hide((1, 2, text)))
    end
    function fail_selected_invoke(text::String)
        first = hide(1.5)
        return invoke(join_two, Tuple{typeof(first), Tuple{Any,Any}}, first, (1, 2))
    end
    # The run computes each value before it tests one.
    function run_order(text::String)
        places = Int[]
        try
            invoke(join_two, Tuple{Any,Tuple{Any,Int}}, hide((note!(places, 1), text)), (note!(places, 2), hide(text)))
        catch
            push!(places, 3)
        end
        return tell(places[1] * 100 + places[2] * 10 + places[3])
    end
    """

@testset "tuples with keywords and with invoke" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(TUPLES_AND_KEYWORDS, make_calls(TUPLES_AND_KEYWORDS); copy_limit) == []
    end
end

# ------------------------------------------------------------------------------------------------------------------------------------- the errors

const CHECKED_FUNCTIONS = """
    struct Point
        x::Int
    end
    struct Odd
        a::Any
    end
    mutable struct Cell
        value::Int
    end
    function get_pair()
        return (1, "a")
    end
    function get_open(x::Int)::Any
        return x
    end
    function use(pair::Tuple{Int,Int})
        return 1
    end
    function use(pair::Tuple{Int,String})
        return 2
    end
    function wide(pair::Tuple{Any,Any})
        return 3
    end
    function named(pair::Tuple{Int,Int}; size::Int = 1)
        return size
    end
    function named(value)
        return 4
    end
    function drop(x::Int)
    end
    """

"The type of the result of `f(x::Int)` with a body, or the messages of its errors."
function check_body(body::String)
    program = ask_about("$(CHECKED_FUNCTIONS)function f(x::Int)\n$body\nend\n")
    errors = find_errors(program)
    isempty(errors) || return [message for (_, _, message) in errors]
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, "f(Int)"))
    return program.names.texts[answer.result_type]
end

# The bodies that the checker accepts, with the type that it finds.
const GOOD_BODIES = [
    "return (x, 1.5, \"a\")" => "Tuple{Int,Float64,String}",
    "return x, get_open(x)" => "Tuple{Int,Any}",
    "return typeof((1, get_open(1)))" => "DataType",
    "return (x,)" => "Tuple{Int}",
    "return ()" => "Tuple{}",
    "return (1, 2, 3, 4)" => "Tuple{Int,Int,Int,Int}",
    "return ((x, 1), nothing)" => "Tuple{Tuple{Int,Int},Nothing}",
    "return (x, 1.5)[2]" => "Float64",
    "return (x, 1)[x]" => "Int",
    "return (x, 1.5)[x]" => "Any",
    "return length((x, 1))" => "Int",
    "return (1, 2) == (1, 2, 3)" => "Bool",
    "return typeof((1, 2)) === Tuple{Int,Int}" => "Bool",
    "a, b = get_pair()\nreturn b" => "String",
    "a, _ = get_pair()\nreturn a" => "Int",
    "a, a = 1, 2\nreturn a" => "Int",
    "a, b = [x]\nreturn b" => "Int",
    "a, b = get_open(x)\nreturn a" => "Any",
    "f = ((a, b), c::Int) -> a\nreturn f((x, 2), 1)" => "Any",
    "return (get_open(1)::Tuple{Int,Bool})[2]" => "Bool",
    "value = get_open(1)\nif value isa Tuple{Int,Any}\nreturn value\nend\nreturn (1, 2)" => "Tuple{Int,Any}",
    "value = nothing\nif x > 1\nvalue = (1, x)\nend\nreturn value" => "Union{Nothing,Tuple{Int,Int}}",
    "value = (x, nothing)\nif x > 1\nvalue = (1, \"a\")\nend\nreturn value" => "Tuple{Int,Union{Nothing,String}}",
    "return use((x, \"a\"))" => "Int",
    "return named((x, 1); size = 2)" => "Int",
    "return invoke(wide, Tuple{Tuple{Any,Any}}, (x, get_open(1)))" => "Int",
    "return invoke(use, Tuple{Tuple{Int,Int}}, get_open(1))" => "Int",
    "return use((x, get_open(1)))" => "Int",
    "return wide(get_open(1))" => "Int",
    "return named(get_open(1); size = 2)" => "Int",
    "value = get_open(1)\nreturn invoke(wide, Tuple{typeof(value)}, value)" => "Int",
    "value = get_open(1)\nreturn hasmethod(wide, Tuple{typeof(value)})" => "Bool",
    "g = use\nreturn g((1, 2))" => "Int"]

const WRONG_BODIES = [
    "return (x, 1)[3]" => ["the value gives Tuple{Int,Int}, which has no part 3"],
    "return get_pair()[0]" => ["get_pair() gives Tuple{Int,String}, which has no part 0"],
    "return ()[x]" => ["`()` has no part"],
    "return (x, 1)[true]" => ["an index needs Int, the value gives Bool"],
    "a, b, c = get_pair()\nreturn a" => ["get_pair() gives Tuple{Int,String}, which has fewer than 3 parts"],
    "a, b = 5\nreturn a" => ["only a tuple, a pair or an array gives its parts, the value gives Int"],
    "a, b = \"xy\"\nreturn a" => ["only a tuple, a pair or an array gives its parts, the value gives String"],
    "a, b = get_pair()\na, b = b, a\nreturn a" => ["a is Int, b gives String; write `a::Any = …` at its first value", "b is String, a gives Int; write `b::Any = …` at its first value"],
    "p = Point(1)\np.x, b = get_pair()\nreturn b" => ["Point is no `mutable struct`, so its fields can not change"],
    "c = Cell(1)\nb, c.value = get_pair()\nreturn b" => ["field value is Int, part 2 of get_pair() gives String"],
    "v = [1]\nv[1], v[2] = 1, \"a\"\nreturn v" => ["the element is Int, the value gives String"],
    "return (1, drop(x))" => ["drop(Int) gives no value; a block of lines gives a value only with `return`"],
    "for (a, b) in [1, 2]\nend\nreturn 1" => ["only a tuple, a pair or an array gives its parts, each pass of the loop gives Int"],
    "for (a, b, c) in [(1, 2)]\nend\nreturn 1" => ["each pass of the loop gives Tuple{Int,Int}, which has fewer than 3 parts"],
    "return (1, 2) < (1, 2)" => ["`<` needs two numbers, it gets Tuple{Int,Int} and Tuple{Int,Int}"],
    "return named((x, 1.5); size = 2)" => ["named(Any) has no keyword size"],
    "pair = (1, get_open(1))\nreturn invoke(wide, Tuple{typeof(pair)}, pair)" =>
        ["a `hasmethod` and an `invoke` need a tuple whose parts have exact types, or a value of the type `Any`, pair gives Tuple{Int,Any}"],
    "return invoke(use, Tuple{Tuple{Int,Int}}, (1, \"a\"))" => ["the `invoke` needs Tuple{Int,Int} here, the value gives Tuple{Int,String}"],
    "f = ((a, b, c)::Tuple{Int,Int}, d::Int) -> a\nreturn 1" => ["argument 1 gives Tuple{Int,Int}, which has fewer than 3 parts"],
    "return (1, 2).x" => ["Tuple{Int,Int} has no field x"],
    "t = (1, 2)\nt[1] = 5\nreturn t" => ["the parts of a tuple can not change; make a new tuple"],
    "v = Tuple{Int,Any}[]\npush!(v, (\"a\", 1))\nreturn v" => ["this array needs Tuple{Int,Any}, the value gives Tuple{String,Int}"]]

@testset "the checker of tuples" begin
    @test [body => found for (body, expected) in GOOD_BODIES for found in [check_body(body)] if found != expected] == []
    @test [body => found for (body, expected) in WRONG_BODIES for found in [check_body(body)] if found != expected] == []
end
