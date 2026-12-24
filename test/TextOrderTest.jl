# The order of the work of `string`, of a text with values and of the prints: as in Julia, all values come first, and then the text of each one. So the text shows what
# a later value changed. Stock Julia runs each program too, and gives the same texts and the same order of the calls.

load_helpers("LanguageRun", "LanguageText")

# `World` holds the values that a program prints. `change!` changes each of them, and `notes` holds the order of the changes and of the own methods of `show`.
const ORDER_TYPES = TEXT_FUNCTIONS * """
    abstract type Shape end

    mutable struct Counter <: Shape
        total::Int
    end

    struct Point
        x::Int
        y::Float64
    end

    struct Box
        value::Any
    end

    struct Cell{T}
        value::T
    end

    mutable struct World
        counter::Counter
        items::Vector{Int}
        values::Vector{Any}
        chosen::Union{Nothing,Counter}
        point::Point
        notes::Vector{String}
    end

    # Its `show` reads the count of the notes, and adds one.
    struct Noisy
        name::String
        world::World
    end

    # Its `show` throws.
    struct Wrong
        world::World
    end

    function Base.show(io::IO, noisy::Noisy)
        push!(noisy.world.notes, noisy.name)
        noisy.world.counter.total = noisy.world.counter.total * 2
        return print(io, noisy.name, length(noisy.world.notes))
    end

    function Base.show(io::IO, wrong::Wrong)
        push!(wrong.world.notes, "wrong")
        throw(ArgumentError("no text"))
    end

    function hide(value::Any)::Any
        return value
    end

    function make_shape(world::World)::Shape
        return world.counter
    end

    function make_world()
        return World(Counter(1), [1], Any[1, "a"], Counter(5), Point(1, 2.5), String[])
    end

    function change!(world::World)::Int
        push!(world.notes, "change")
        count = length(world.notes)
        world.counter.total = world.counter.total + 1
        push!(world.items, count)
        push!(world.values, world.counter)
        chosen = world.chosen
        if chosen !== nothing
            chosen.total = chosen.total + 10
        end
        world.chosen = nothing
        world.point = Point(count, 0.5)
        return count
    end

    function change_text!(world::World)::String
        return string("t", change!(world))
    end

    function stop!(world::World)::Int
        change!(world)
        throw(ArgumentError("no value"))
    end
    """

# `sprint` is a function of the library, and Julia has its own.
const TEXT_OUTPUT_FUNCTIONS = replace(read(joinpath(dirname(@__DIR__), "library", "library", "output.gl"), String), r"[₀-₉]+" => "")

# The values: some of them change, the others are here because the text of each part has its own code.
const ORDER_VALUES = ["world.counter", "hide(world.counter)", "make_shape(world)", "world.chosen", "world.items", "world.values", "hide(world.items)", "[world.counter]", "(world.counter, 1)",
                      "(a = world.items, b = 2)", "Box(world.counter)", "Cell(world.items)", "Cell(1)", "world.point", "hide(world.point)", "hide(world.counter.total)", "world.counter.total", "1.5f0", "\"text\"", "nothing",
                      "Noisy(\"n\", world)", "hide(Noisy(\"n\", world))", "Wrong(world)", "hide(Wrong(world))", "[Wrong(world)]"]

# The calls. `V` is the value, `W` a value with an own `show`, and `C` a later value that changes the first one.
const ORDER_FORMS = ["string(V, \" \", C)", "\"\$(V) \$(C)\"", "string(C, V, C, V)", "string(V, W, C)", "string(W, V, C)", "string(\"\$(V)\", C, V)", "\"\$(\"<\$(V)>\")\$(C)\$(V)\"", "string(\"\$(V)\$(C)\", V, C)",
                     "string(string(V), C)", "string(V, string(W, C), W)", "string(V, S)", "string(W, V, S)", "string(V, W)", "string(V, Wrong(world), C)", "string(W, Wrong(world))", "string(\"\$(V)\", \"\$(Wrong(world))\", C)",
                     "string(repr(V), C, V)", "string(V, repr(W), C)", "string(V, change_text!(world))", "string(V)", "\"\$(V)\"", "repr(V)", "string(V, (() -> C)())", "ArgumentError(string(V, C)).msg",
                     "print(output, V, \" \", C)", "print(output, C, V, W, C)", "println(output, V, C)", "println(output, \"\$(V)\", C, V)", "print(output, V, S)", "print(output, W, V, Wrong(world), C)", "print(output, \"\$(V)\$(C)\", V)",
                     "show(output, string(V, C))", "sprint((io, item) -> print(io, item, C, item), V)"]

const ORDER_CALLS = [(value, form) for value in ORDER_VALUES for form in ORDER_FORMS]

fill_form(value, form) = replace(form, r"\bV\b" => value, r"\bW\b" => "Noisy(\"w\", world)", r"\bC\b" => "change!(world)", r"\bS\b" => "stop!(world)")

"A function for a call, whose text has the result, what went to the output, and the order of the changes and of the own methods."
function write_order_function(index::Int, value::String, form::String)
    call = fill_form(value, form)
    statement = startswith(form, r"print|show") ? call : "result = $call"
    return """
        function run_$index(text::String)::String
            world = make_world()
            output = IOBuffer()
            result = ""
            try
                $statement
            catch exception
                result = string("thrown ", exception isa ArgumentError)
            end
            return join_texts([result, String(Base.take!(output)), join_texts(world.notes, ","), string(world.counter.total)], "|")
        end
        """
end

@testset "a text is made after all its values" begin
    text = ORDER_TYPES * join(write_order_function(index, call...) for (index, call) in enumerate(ORDER_CALLS))
    for is_direct in (false, true)
        differences = find_differences(text, ["run_$index" => "" for index in eachindex(ORDER_CALLS)]; known_text = TEXT_OUTPUT_FUNCTIONS, is_interpreted = true, is_direct)
        foreach(((call, expected, result),) -> println(fill_form(ORDER_CALLS[parse(Int, chopprefix(call[1], "run_"))]...), "\n  Julia: ", expected, "\n  here:  ", result.text), first(differences, 20))
        @test length(differences) == 0
    end
end
