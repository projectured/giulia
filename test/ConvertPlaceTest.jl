# The places that a method of `convert` fills: a field, an element, `push!`, an array, the result of a method, `new` and a scoped value. Each call is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const PLACE_PROGRAM = """
    abstract type Shape end
    struct Circle <: Shape
        size::Int
    end
    struct Square <: Shape
        size::Int
    end
    struct Radius
        size::Float64
    end
    struct Wrong
        size::Int
    end
    struct Raw
        log::Vector{String}
        size::Int
    end
    mutable struct Disc
        radius::Radius
        shape::Union{Nothing,Shape}
        limit::Union{Nothing,Radius}
        count::Int
    end
    struct Spot{T}
        value::T
    end
    struct Both
        first::Radius
        second::Radius
        function Both(first, second)
            return new(note(first), note(second))
        end
    end
    struct Two
        first::Radius
        second::Radius
    end
    struct Faulty
        value::Wrong
    end
    const SCOPED_SHAPE = ScopedValue{Union{Nothing,Shape}}(nothing)
    const SCOPED_LIMIT = ScopedValue{Union{Nothing,Radius}}(nothing)
    function Base.convert(::Type{Radius}, value::Real)
        return Radius(value)
    end
    function Base.convert(::Type{Radius}, value::Raw)
        push!(value.log, string("change ", value.size))
        return Radius(value.size)
    end
    function Base.convert(::Type{Shape}, value::Int)
        return Circle(value)
    end
    function Base.convert(::Type{Shape}, value::Square)
        return Square(value.size + 100)
    end
    function Base.convert(::Type{Int}, value::Circle)
        return value.size
    end
    function Base.convert(::Type{Wrong}, value::Symbol)
        return 5
    end
    function hide(value::Any)::Any
        return value
    end
    function note(value)
        return value
    end
    function note(value::Raw)
        push!(value.log, string("value ", value.size))
        return value
    end
    function make_disc()
        return Disc(Radius(0.5), nothing, nothing, 0)
    end
    function set_radius(value)
        disc = make_disc()
        disc.radius = value
        return string(disc.radius)
    end
    function set_shape(value)
        disc = make_disc()
        disc.shape = value
        return string(disc.shape)
    end
    function set_limit(value)
        disc = make_disc()
        disc.limit = value
        return string(disc.limit)
    end
    function set_count(value)
        disc = make_disc()
        disc.count = value
        return string(disc.count)
    end
    function set_by_name(value)
        disc = make_disc()
        setproperty!(disc, :limit, value)
        return string(disc.limit)
    end
    function set_element(::Type{T}, start, value) where {T}
        items = T[start]
        items[1] = value
        return string(items[1])
    end
    function push_element(::Type{T}, value) where {T}
        items = T[]
        push!(items, value)
        push!(items, value)
        return string(length(items), " ", items[2])
    end
    function make_array(::Type{T}, value) where {T}
        items = T[value, value]
        return string(length(items), " ", items[2])
    end
    function make_disc_of(value)
        disc = Disc(value, nothing, value, 1)
        return string(disc.radius, " ", disc.limit)
    end
    function make_spot(::Type{T}, value) where {T}
        return string(Spot{T}(value))
    end
    function make_both(value)
        return string(Both(value, value))
    end
    function give_radius(value)::Radius
        return value
    end
    function give_limit(value)::Union{Nothing,Radius}
        return value
    end
    function give_shape(value)::Shape
        return value
    end
    function give_count(value)::Int
        return value
    end
    function hold_shape(value)
        return with(() -> string(SCOPED_SHAPE[]), SCOPED_SHAPE => value)
    end
    function hold_limit(value)
        return with(() -> string(SCOPED_LIMIT[]), SCOPED_LIMIT => value)
    end
    """

const PLACES = ["set_radius(#)", "set_shape(#)", "set_limit(#)", "set_count(#)", "set_by_name(#)", "set_element(Radius, Radius(0.5), #)", "set_element(Union{Nothing,Radius}, nothing, #)",
                "set_element(Shape, Circle(0), #)", "set_element(Int, 0, #)", "push_element(Radius, #)", "push_element(Union{Nothing,Radius}, #)", "push_element(Shape, #)", "push_element(Int, #)",
                "make_array(Radius, #)", "make_array(Union{Nothing,Radius}, #)", "make_array(Shape, #)", "make_array(Int, #)", "make_disc_of(#)", "make_spot(Shape, #)", "make_spot(Radius, #)",
                "make_spot(Union{Nothing,Radius}, #)", "make_both(#)", "string(give_radius(#))", "string(give_limit(#))", "string(give_shape(#))", "string(give_count(#))", "hold_shape(#)",
                "hold_limit(#)"]
const PLACED_VALUES = ["1", "2.5", "UInt8(5)", "true", "'a'", "nothing", ":name", "\"text\"", "Circle(4)", "Square(5)", "Radius(6.0)"]

const JULIA_PLACES = define_in_julia(PLACE_PROGRAM)

"Whether stock Julia finds a method for a call. For another call with these types, the compiler has an error."
function has_methods_in_julia(call)
    try
        Base.invokelatest(() -> Core.eval(JULIA_PLACES, Meta.parse(call)))
        return true
    catch exception
        return !(exception isa MethodError)
    end
end

@testset "a place gets what the place of stock Julia gets" begin
    calls = [replace(place, "#" => value) for place in PLACES for value in PLACED_VALUES]
    @test find_call_differences(PLACE_PROGRAM, filter(has_methods_in_julia, calls)) == []
    @test find_call_differences(PLACE_PROGRAM, [replace(place, "#" => "hide($value)") for place in PLACES for value in PLACED_VALUES]) == []
end

# Each function gives the order in which its values and their changes run.
const ORDER_PROGRAM = PLACE_PROGRAM * """
    function get_items(log::Vector{String}, items::Vector{Radius})
        push!(log, "items")
        return items
    end
    function get_index(log::Vector{String}, index::Int)
        push!(log, "index")
        return index
    end
    function get_disc(log::Vector{String})
        push!(log, "disc")
        return make_disc()
    end
    function give(log::Vector{String})::Radius
        return note(Raw(log, 1))
    end
    function order_array(log::Vector{String})
        items = Radius[note(Raw(log, 1)), note(Raw(log, 2))]
        return length(items)
    end
    function order_struct(log::Vector{String})
        Two(note(Raw(log, 1)), note(Raw(log, 2)))
        return 0
    end
    function order_new(log::Vector{String})
        Both(Raw(log, 1), Raw(log, 2))
        return 0
    end
    function order_element(log::Vector{String})
        items = [Radius(0.5)]
        get_items(log, items)[get_index(log, 1)] = note(Raw(log, 1))
        return 0
    end
    function order_bounds(log::Vector{String})
        items = [Radius(0.5)]
        try
            get_items(log, items)[get_index(log, 9)] = note(Raw(log, 1))
        catch exception
            push!(log, string(typeof(exception)))
        end
        return 0
    end
    function order_field(log::Vector{String})
        get_disc(log).radius = note(Raw(log, 1))
        return 0
    end
    function order_push(log::Vector{String})
        items = [Radius(0.5)]
        push!(get_items(log, items), note(Raw(log, 1)))
        return length(items)
    end
    function order_result(log::Vector{String})
        give(log)
        return 0
    end
    function order_with(log::Vector{String})
        return with(() -> length(log), SCOPED_LIMIT => note(Raw(log, 1)), SCOPED_SHAPE => Circle(1))
    end
    function show_order(run::Function)
        log = String[]
        result = run(log)
        text = string(result)
        for word in log
            text = string(text, ", ", word)
        end
        return text
    end
    """

@testset "the values and their changes run in the order of stock Julia" begin
    names = ["array", "struct", "new", "element", "bounds", "field", "push", "result", "with"]
    @test find_call_differences(ORDER_PROGRAM, ["show_order(order_$name)" for name in names]) == []
end

# A method of `convert` that gives a value of another type, and a value whose type grows in a loop.
const FAULT_PROGRAM = PLACE_PROGRAM * """
    mutable struct Box
        value::Wrong
    end
    function set_wrong(value)
        box = Box(Wrong(1))
        box.value = value
        return "set"
    end
    function push_wrong(value)
        items = Wrong[]
        push!(items, value)
        return "pushed"
    end
    function give_wrong(value)::Wrong
        return value
    end
    function make_wrong(value)
        Faulty(value)
        return "made"
    end
    function tell_exception(run::Function, value)
        try
            run(value)
            return "no exception"
        catch exception
            return string(typeof(exception))
        end
    end
    function grow(count::Int)
        items = Union{Nothing,Radius}[]
        value = 1
        for index in 1:count
            push!(items, value)
            if index == 1
                value = nothing
            else
                value = index
            end
        end
        return string(items[1], " ", items[2], " ", items[3])
    end
    """

@testset "a wrong result of a method, and a value whose type grows" begin
    calls = ["tell_exception($run, $value)" for run in ["set_wrong", "push_wrong", "give_wrong", "make_wrong"] for value in [":name", "hide(:name)", "hide(1)", "Wrong(3)"]]
    @test find_call_differences(FAULT_PROGRAM, [calls; "grow(3)"]) == []
end

@testset "the errors of a place" begin
    check(text) = [message for (_, _, message) in find_errors(ask_about(PLACE_PROGRAM * text))]
    @test only(check("function find(disc::Disc)\n disc.radius = \"text\"\n return 0\nend")) |> contains("is Radius")
    @test only(check("function find(disc::Disc, items::Vector{Int})\n disc.radius, items[1] = (1, 2)\n return 0\nend")) |> contains("a part of a tuple changes by no method of `convert` yet")
end

# The places whose type only the run finds: the object, the array or the type has an open type.
const OPEN_PROGRAM = PLACE_PROGRAM * """
    function write_open_element(items::Any, value)
        items[1] = value
        return string(items[1])
    end
    function push_open(items::Any, value)
        push!(items, value)
        return string(length(items), " ", items[length(items)])
    end
    function write_open_field(disc::Any, value)
        disc.limit = value
        return string(disc.limit)
    end
    function write_named_field(disc::Any, name::Symbol, value)
        given = setproperty!(disc, name, value)
        return string(getfield(disc, name), " ", typeof(given))
    end
    function make_open_spot(type::Any, value)
        return string(make_typed_spot(type, value))
    end
    function make_typed_spot(::Type{T}, value) where {T}
        return Spot{T}(value)
    end
    function make_open_array(::Type{T}, value) where {T}
        items = T[value, value]
        return string(length(items), " ", items[2])
    end
    function give_open(::Type{T}, value)::T where {T}
        return value
    end
    """

@testset "a place that only the run finds gets what the place of stock Julia gets" begin
    arrays = ["Radius[Radius(0.5)]", "Union{Nothing,Radius}[nothing]", "Shape[Circle(0)]", "[1]", "Any[1]"]
    types = ["Radius", "Union{Nothing,Radius}", "Shape", "Int", "Any"]
    places = ["write_open_field(make_disc(), #)", "write_open_field(hide(make_disc()), #)",
              ["write_named_field(make_disc(), hide(:$name)::Symbol, #)" for name in ["radius", "shape", "limit", "count"]]...,
              ["write_open_element($array, #)" for array in arrays]..., ["push_open($array, #)" for array in arrays]...,
              ["make_open_spot($type, #)" for type in types]..., ["make_open_array(hide($type), #)" for type in types]..., ["string(give_open(hide($type), #))" for type in types]...]
    @test find_call_differences(OPEN_PROGRAM, [replace(place, "#" => value) for place in places for value in PLACED_VALUES]) == []
    @test find_call_differences(OPEN_PROGRAM, [replace(place, "#" => "hide($value)") for place in places for value in PLACED_VALUES]) == []
end

# The type of a constant is a place: its value changes one time, before the first use.
const CONSTANT_PROGRAM = PLACE_PROGRAM * """
    const FIRST_RADIUS::Radius = 2
    const NO_RADIUS::Union{Nothing,Radius} = nothing
    const SOME_RADIUS::Union{Nothing,Radius} = 1 + 2
    const OPEN_RADIUS::Radius = hide(4)
    const KEPT_RADIUS::Radius = Radius(5.0)
    const SHAPES::Vector{Shape} = Shape[6, Circle(7)]
    """

@testset "the value of a constant with a type calls a method" begin
    calls = ["string($name, \" \", typeof($name))" for name in ["FIRST_RADIUS", "NO_RADIUS", "SOME_RADIUS", "OPEN_RADIUS", "KEPT_RADIUS", "SHAPES[1]"]]
    @test find_call_differences(CONSTANT_PROGRAM, [calls; "string(FIRST_RADIUS === FIRST_RADIUS)"]) == []
    # Julia computes the value when it reads the definition, so the error stands at another place there.
    @test find_errors(ask_about(PLACE_PROGRAM * "const WRONG::Radius = \"text\"\n")) |> !isempty
end
