# Closures, functions as values, the call of a value, and the type of a value, compared with stock Julia, also where a run ends with an error.

load_helpers("LanguageRun", "LanguageText")

const CLOSURE_TEXT = TEXT_FUNCTIONS * """
    abstract type Shape end
    struct Box <: Shape
        size::Int
    end
    struct Label <: Shape
        text::String
    end
    struct Cell
        name::String
        compute::Function
    end
    mutable struct Watcher
        action::Union{Nothing, Function}
        count::Int
    end

    function width(box::Box)
        return box.size
    end
    function width(label::Label)
        return ncodeunits(label.text)
    end
    function width(box::Box, scale::Int)
        return box.size * scale
    end
    function double(value::Int)
        return 2 * value
    end
    function add(value::Int, other::Int)
        return value + other
    end
    function drop(value::Int)
    end
    function show(value)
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
        elseif value isa Float64
            return "a float"
        end
        return "another value"
    end
    # Give the result of a function for each number.
    function map_numbers(f::Function, numbers::Vector{Int})
        texts = String[]
        for number in numbers
            push!(texts, show(f(number)))
        end
        return join_texts(texts, " ")
    end
    function each_number(f, numbers::Vector{Int})
        for number in numbers
            f(number)
        end
    end
    function count_numbers(f::Function, numbers::Vector{Int})
        count = 0
        for number in numbers
            if f(number)::Bool
                count = count + 1
            end
        end
        return count
    end
    function find_shape(text::String)::Shape
        if ncodeunits(text) > 1
            return Label(text)
        end
        return Box(9)
    end
    function find_text(text::String)::Union{Nothing, String}
        if ncodeunits(text) > 1
            return nothing
        end
        return text
    end
    # The same value, for a caller that does not know which function it is.
    function hide(value)
        return value
    end
    function make_adder(limit::Int)
        return (value::Int) -> value + limit
    end
    function make_text_adder(text::String, others::Vector{String})
        return () -> begin
            push!(others, text)
            return length(others)
        end
    end

    # ------------------------------------------------------------------------------------------------------------- the forms and the variables

    function run_forms(text::String)
        limit = ncodeunits(text)
        numbers = [1, 2, 3]
        texts = [map_numbers((value::Int) -> value * limit, numbers)]
        push!(texts, map_numbers((value::Int) -> value + 1, numbers))
        push!(texts, map_numbers(function (value::Int) return value - limit end, numbers))
        push!(texts, map_numbers(numbers) do value
            half = div(value::Int, 2)
            if half == 0
                return "none"
            end
            return half
        end)
        push!(texts, map_numbers(double, numbers))
        push!(texts, show(((a::Int, b::Int) -> a * b)(limit, 7)))
        push!(texts, show((() -> limit)()))
        return join_texts(texts, ", ")
    end
    function run_effect(text::String)
        found = Int[]
        each_number((value::Int) -> push!(found, value), [4, 5])
        each_number([6, 7]) do value::Int
            value == 7 || return
            push!(found, value)
        end
        each_number(drop, [8])
        return map_numbers(value -> value, found)
    end
    # Each pass of the loop has its own `scale`, and a closure keeps the value that a variable has when the closure is made.
    function run_passes(text::String)
        functions = Function[]
        for index in 1:3
            scale = index * 10
            push!(functions, (value::Int) -> value + scale + index)
        end
        total = 0
        for f in functions
            total = 100 * total + (f(1)::Int)
        end
        return show(total)
    end
    # The variables have each kind of value: a number, a byte, a float, a text, a struct, a value of an open type, and a value that can be nothing.
    function run_kinds(text::String)
        byte = UInt8(200)
        half = 0.5
        word = text
        box = Box(4)
        shape = find_shape(text)
        found = find_text(text)
        empty = nothing
        letter = 'x'
        f = (value::Int) -> begin
            if found === nothing && empty === nothing
                return Int(byte) + value + box.size + width(shape) + ncodeunits(word)
            end
            if half * 3.0 == 1.5 && letter == 'x'
                return 77
            end
            return 78
        end
        g = hide(f)
        return combine_texts([show(f(1)), " ", show(g(1))])
    end
    function run_nested(text::String)
        a = ncodeunits(text)
        make = (b::Int) -> (c::Int) -> (d::Int) -> a * 1000 + b * 100 + c * 10 + d
        first = make(1)
        add_all = first(2)
        outer = (x::Int) -> begin
            inner = (y::Int) -> x + y + a
            return inner(x) + inner(1)
        end
        return combine_texts([show(add_all(3)), " ", show(make(4)(5)(6)), " ", show(outer(10))])
    end
    function run_returned(text::String)
        adder = make_adder(ncodeunits(text))
        others = String[]
        add_text = make_text_adder(text, others)
        add_text()
        add_text()
        return combine_texts([show(adder(5)), " ", show(add_text()), " ", show(length(others)), " ", show(make_adder(3)(4))])
    end
    # A closure and its variables are alive after the search for free memory.
    function run_kept(text::String)
        cells = Cell[]
        for index in 1:20
            name = combine_texts([text, make_number_text(index)])
            push!(cells, Cell(name, () -> name))
        end
        GC.gc()
        total = 0
        for cell in cells
            name = cell.compute()
            if (name::String) == cell.name
                total = total + 1
            end
        end
        return show(total)
    end

    # A closure with a `try`, and closures in each block of a `try`.
    function run_try(text::String)
        half = (value::Int) -> begin
            try
                return div(100, value)
            catch exception
                if exception isa DivideError
                    return value - 1
                end
                rethrow()
            finally
                GC.gc()
            end
        end
        texts = [show(half(0)), show(half(5))]
        actions = Function[]
        try
            push!(actions, () -> text)
            error("stop")
        catch exception
            push!(actions, () -> exception isa ErrorException)
        finally
            push!(actions, () -> 7)
        end
        for action in actions
            push!(texts, show(action()))
        end
        return join_texts(texts, " ")
    end
    # The type that a test gives a variable is its type in the closure.
    function run_narrow(text::String)
        found = find_text(text)
        shape = find_shape(text)
        actions = Function[]
        if found !== nothing
            push!(actions, () -> ncodeunits(found) + 1)
        end
        if shape isa Box
            push!(actions, () -> shape.size)
        end
        push!(actions, () -> width(shape))
        texts = String[]
        for action in actions
            push!(texts, show(action()))
        end
        return join_texts(texts, " ")
    end
    struct Counter
        count::Function
        function Counter(limit::Int)
            count = (value::Int) -> value + limit
            return new(count)
        end
    end
    function call_later(value::Int, action::Function = (other::Int) -> other + value)
        return action(10)
    end
    function call_named(value::Int; action::Function = (other::Int) -> other * value, scale::Int = 2)
        return show(action(scale))
    end
    function run_defaults(text::String)
        size = ncodeunits(text)
        texts = [show(Counter(size).count(2)), show(call_later(size)), show(call_later(size, double)), call_named(size), call_named(size; scale = 5)]
        push!(texts, call_named(size; action = (value::Int) -> value - size))
        push!(texts, call_named(size; action = double, scale = 9))
        # A function as a value has the methods of its default values too.
        later = hide(call_later)
        push!(texts, show(later(size)))
        push!(texts, show(later(size, double)))
        named = hide(call_named)
        push!(texts, show(named(size)))
        return join_texts(texts, " ")
    end

    # ----------------------------------------------------------------------------------------------------------------- functions as values

    function run_places(text::String)
        cell = Cell("a", double)
        functions = [double, value -> 3, (value::Int) -> value + ncodeunits(text)]
        watcher = Watcher(nothing, 0)
        texts = [show(cell.compute(4)), show(functions[1](5)), show(functions[2](5)), show(functions[3](5)), show(watcher.action === nothing)]
        watcher.action = double
        action = watcher.action
        if action !== nothing
            push!(texts, show(action(8)))
        end
        if action isa Function
            push!(texts, show(action(9)))
        end
        push!(texts, show(double isa Function))
        push!(texts, show(cell isa Function))
        return join_texts(texts, " ")
    end
    function run_methods(text::String)
        measure = hide(width)
        shapes = Shape[]
        push!(shapes, Box(3))
        push!(shapes, Label("abcd"))
        texts = String[]
        for shape in shapes
            push!(texts, show(measure(shape)))
        end
        push!(texts, show(measure(Box(3), 5)))
        same = width
        push!(texts, show(same(Label("ab"))))
        push!(texts, show(same(Box(3), 6)))
        return join_texts(texts, " ")
    end
    function run_same(text::String)
        a = make_adder(1)
        b = make_adder(1)
        c = make_adder(2)
        f = hide(double)
        g = hide(add)
        if ncodeunits(text) == 0
            g = hide(double)
        end
        values = [a === b, a === c, f === g, f === double, f === a, a === a, objectid(a) == objectid(b), objectid(a) == objectid(c)]
        texts = String[]
        for value in values
            push!(texts, show(value))
        end
        return join_texts(texts, " ")
    end
    function has_wide(value)
        return value isa Shape
    end
    function run_hasmethod(text::String)
        # The first question needs the type of the run. The compiler answers the other two.
        asks = [shape -> hasmethod(width, Tuple{typeof(shape)}), shape -> hasmethod(width, Tuple{Box}), shape -> hasmethod(width, Tuple{String}) || has_wide(shape)]
        texts = String[]
        for ask in asks
            push!(texts, show(ask(find_shape(text))))
            push!(texts, show(ask(ncodeunits(text))))
        end
        return join_texts(texts, " ")
    end
    # The result of a call of a value has the type `Any`, so a method for its type can get it.
    function run_result(text::String)
        make = hide(function (size::Int)
            if size > 2
                return Box(size)
            end
            return Label("abcdefg")
        end)
        return combine_texts([show(width(make(3))), " ", show(width(make(1))), " ", show(count_numbers((value::Int) -> value > 1, [1, 2, 3]))])
    end
    function run_typed(text::String)
        values = Any[]
        push!(values, 4)
        push!(values, "abc")
        push!(values, nothing)
        push!(values, Box(6))
        shape = values[4]::Shape
        number = values[1]::Union{Nothing, Int}
        return combine_texts([show((values[1]::Int) + 1), " ", values[2]::String, " ", show(width(shape)), " ", show(number === nothing), " ",
                              show(3::Int), " ", show(values[3]::Nothing)])
    end

    # ------------------------------------------------------------------------------------------------------------------------- the faults

    # The function for the first letter of a text.
    function find_function(text::String)
        functions = Any[]
        push!(functions, double)
        push!(functions, add)
        push!(functions, width)
        push!(functions, (value::Int) -> value)
        push!(functions, (value::String) -> value)
        push!(functions, () -> 1)
        push!(functions, 5)
        push!(functions, "text")
        push!(functions, nothing)
        push!(functions, Box(1))
        push!(functions, value -> error("stop"))
        return functions[ncodeunits(text) + 1]
    end
    function fail_no_argument(text::String)
        return show(find_function(text)())
    end
    function fail_number(text::String)
        return show(find_function(text)(1))
    end
    function fail_text(text::String)
        return show(find_function(text)(text))
    end
    function fail_box(text::String)
        return show(find_function(text)(Box(2)))
    end
    function fail_two(text::String)
        return show(find_function(text)(2, 3))
    end
    function fail_type(text::String)
        return show(find_function(text)::Int)
    end
    function fail_union_type(text::String)
        value = find_function(text)::Union{Nothing, String}
        return show(value)
    end
    function fail_shape_type(text::String)
        value = find_function(text)::Shape
        return show(width(value))
    end
    function run_catch(text::String)
        try
            f = find_function(text)
            return show(f(1)::Int)
        catch exception
            if exception isa MethodError
                return "method"
            elseif exception isa TypeError
                return "type"
            elseif exception isa ErrorException
                return exception.msg
            end
            return "other"
        end
    end
    """

const PLACES_OF_FUNCTIONS = ["a"^count for count in 0:10]

"The calls of the functions of the program that get a text."
function make_value_slots()
    names = [String(m.captures[1]) for m in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, CLOSURE_TEXT)]
    has_places(name) = startswith(name, "fail_") || name == "run_catch"
    return [name => argument for name in names for argument in (has_places(name) ? PLACES_OF_FUNCTIONS : ["", "abc"])]
end

@testset "closures and functions as values" begin
    calls = make_value_slots()
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(CLOSURE_TEXT, calls; copy_limit) == []
    end
end
