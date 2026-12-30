# The places that a method of `convert` fills: a field, an element, `push!`, an array, the result of a method, `new` and a scoped value. Each call is compared with stock Julia.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText")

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

# The parts of a tuple go to places. The type of a part is open or exact, and a part can need a method, a change of the language, or no change.
const PART_PROGRAM = ORDER_PROGRAM * """
    function set_fields(value)
        disc = make_disc()
        disc.count, disc.radius = 7, value
        return string(disc.count, " ", disc.radius)
    end
    function set_limits(value)
        disc = make_disc()
        disc.limit, disc.radius = value, value
        return string(disc.limit, " ", disc.radius)
    end
    function set_from_tuple(value)
        disc = make_disc()
        pair = (value, 8)
        disc.shape, disc.count = pair
        return string(disc.shape, " ", disc.count)
    end
    function set_from_list(value)
        disc = make_disc()
        disc.radius, disc.count = Any[value, value]
        return string(disc.radius, " ", disc.count)
    end
    function set_elements(::Type{T}, start, value) where {T}
        items = T[start, start]
        items[2], items[1] = value, items[2]
        return string(items[1], " ", items[2])
    end
    function set_open_places(disc::Any, items::Any, value)
        disc.radius, items[1] = value, value
        return string(disc.radius, " ", items[1])
    end
    function set_exact(value::T) where {T}
        disc = make_disc()
        disc.count, disc.radius = 7, value
        return string(disc.count, " ", disc.radius)
    end
    function set_number(value::Int)
        disc = make_disc()
        disc.radius, disc.shape, disc.limit = value, value, value
        return string(disc.radius, " ", disc.shape, " ", disc.limit)
    end
    function set_circle(value::Circle)
        disc = make_disc()
        disc.shape, disc.count = value, value
        return string(disc.shape, " ", disc.count)
    end
    function order_parts(log::Vector{String})
        items = [Radius(0.5)]
        get_disc(log).radius, get_items(log, items)[get_index(log, 1)] = note(Raw(log, 1)), note(Raw(log, 2))
        return items[1].size
    end
    function order_open_parts(log::Vector{String})
        items = [Radius(0.5)]
        get_disc(log).radius, get_items(log, items)[get_index(log, 1)] = hide(note(Raw(log, 1))), hide(note(Raw(log, 2)))
        return items[1].size
    end
    function order_part_bounds(log::Vector{String})
        disc = make_disc()
        try
            disc.radius, get_items(log, [Radius(0.5)])[get_index(log, 9)] = note(Raw(log, 1)), hide(note(Raw(log, 2)))
        catch exception
            push!(log, string(typeof(exception)))
        end
        return disc.radius.size
    end
    """

const PART_PLACES = ["set_fields(#)", "set_limits(#)", "set_from_tuple(#)", "set_from_list(#)", "set_elements(Radius, Radius(0.5), #)", "set_elements(Union{Nothing,Radius}, nothing, #)",
                     "set_elements(Shape, Circle(0), #)", "set_elements(Int, 0, #)", "set_open_places(make_disc(), Radius[1], #)", "set_open_places(make_disc(), Any[1], #)"]

@testset "a part of a tuple gets into its place as in stock Julia" begin
    calls = [replace(place, "#" => "hide($value)") for place in PART_PLACES for value in PLACED_VALUES]
    exact = ["set_exact(1)", "set_exact(2.5)", "set_exact(Radius(6.0))", "set_number(3)", "set_circle(Circle(4))"]
    @test find_call_differences(PART_PROGRAM, [calls; exact]) == []
    @test find_call_differences(PART_PROGRAM, ["show_order(order_$name)" for name in ["parts", "open_parts", "part_bounds"]]) == []
    @test find_missing_facts(PART_PROGRAM, [replace(place, "#" => "hide(1)") for place in PART_PLACES]) == []
end

# The places of a tuple type. Each part of the value changes into the type of its part, also one whose type only the run knows. No program here has a method of `convert`.
const ROW = "@NamedTuple{name::Symbol,width::Float64}"
const LINE = "Tuple{Symbol,Float64,Union{Nothing,Float64},Int}"
const TUPLE_PROGRAM = """
    mutable struct Table
        row::$ROW
        last::Union{Nothing,$ROW}
        line::$LINE
    end
    struct Frame
        row::$ROW
        line::Union{Nothing,$LINE}
        function Frame(name, width)
            return new((name = name, width = width), (name, width, width, 1))
        end
    end
    struct View
        row::$ROW
        parts::@NamedTuple{pair::Tuple{Float64,Int},kind::Union{Nothing,Symbol}}
    end
    struct Bag
        row::$ROW
    end
    function Bag(count::Int, width::Float64)
        return Bag((name = :bag, width = count * width))
    end
    @noinline function hide(value)
        return value
    end
    function make_table()
        return Table((name = :none, width = 0.5), nothing, (:none, 0.5, nothing, 0))
    end
    function set_row(name, width)
        table = make_table()
        table.row = (name = name, width = width)
        table.last = (name = name, width = width)
        return string(table.row, table.last)
    end
    function set_line(name, width)
        table = make_table()
        table.line = (name, width, width, 1)
        return string(table.line)
    end
    function set_count(name, width)
        table = make_table()
        table.line = (:count, 1, nothing, width)
        return string(table.line)
    end
    function set_by_name(name, width)
        table = make_table()
        setproperty!(table, :last, (name = name, width = width))
        return string(table.last)
    end
    function set_part(name, width)
        table = make_table()
        table.row, table.last = (name = name, width = width), (name = :last, width = width)
        return string(table.row, table.last)
    end
    function set_element(name, width)
        rows = $ROW[(name = :none, width = 0.5)]
        rows[1] = (name = name, width = width)
        lines = Union{Nothing,$LINE}[nothing]
        lines[1] = (name, width, width, 1)
        return string(rows[1], lines[1])
    end
    function push_rows(name, width)
        rows = $ROW[]
        push!(rows, (name = name, width = width))
        push!(rows, (name = :last, width = width))
        lines = Union{Nothing,$LINE}[]
        push!(lines, (name, width, width, 1))
        return string(length(rows), rows[1], rows[2], lines[1])
    end
    function make_array(name, width)
        rows = $ROW[(name = name, width = width), (name = :last, width = 1)]
        return string(length(rows), rows[1], rows[2])
    end
    function make_structs(name, width)
        view = View((name = name, width = width), (pair = (width, 1), kind = name))
        return string(view.row, view.parts, Frame(name, width).row, Frame(name, width).line)
    end
    function give_row(name, width)::$ROW
        return (name = name, width = width)
    end
    function give_line(name, width)::Union{Nothing,$LINE}
        return (name, width, width, 1)
    end
    function keep_row(name, width)
        row::$ROW = (name = :first, width = 1)
        first = string(row)
        row = (name = name, width = width)
        return string(first, row, row.width + 1)
    end
    function keep_shared_row(name, width)
        row::$ROW = (name = :first, width = 1)
        change = () -> begin
            row = (name = name, width = width)
            return nothing
        end
        change()
        return string(row)
    end
    function change_row(name, width)
        return string(convert($ROW, (name = name, width = width)), convert(Union{Nothing,$LINE}, (name, width, width, 1)))
    end
    function list_rows(name, width)
        rows = $ROW[]
        for index in 1:200
            push!(rows, (name = name, width = width))
        end
        total = 0.0
        for row in rows
            total += row.width
        end
        return string(total)
    end
    """
const TUPLE_PLACES = ["set_row", "set_line", "set_count", "set_by_name", "set_part", "set_element", "push_rows", "make_array", "make_structs", "string(give_row", "string(give_line", "keep_row",
                      "keep_shared_row", "change_row", "list_rows"]

"The calls of the places with some values."
list_tuple_calls(values) = [string(place, "(", value, ")", ")"^count('(', place)) for place in TUPLE_PLACES for value in values]

@testset "a place changes each part of a tuple as in stock Julia" begin
    open_values = ["hide(:name), hide($width)" for width in ["1", "2.5", "UInt8(5)", "true", "'a'", "nothing", ":width", "\"text\"", "(1, 2)"]]
    calls = list_tuple_calls([open_values; "hide(1), hide(1)"; "hide(\"text\"), hide(2.5)"; ":name, hide(3)"; "hide(:name), 3"])
    @test find_call_differences(TUPLE_PROGRAM, calls) == []
    @test find_call_differences(TUPLE_PROGRAM, list_tuple_calls([":name, 1", ":name, 2.0", ":name, UInt8(3)", ":name, true"])) == []
    @test find_memory_differences(ask_about(first(make_call_program(TUPLE_PROGRAM, calls)))) == []
end

@testset "a place refuses a tuple with another count, with other names or with a part that never fits" begin
    find_messages(body) = [message for (_, _, message) in find_errors(ask_about(TUPLE_PROGRAM * "function check(name)\n    rows = $ROW[]\n    lines = $LINE[]\n    $body\n    return 0\nend\n"))]
    for body in ["push!(rows, (width = 1, name = name))", "push!(rows, (name = name,))", "push!(rows, (name, 1))", "push!(rows, (name = name, width = \"text\"))", "push!(rows, (name = \"text\", width = name))",
                 "push!(lines, (name, 1, 2))", "push!(lines, (name, 1, 2, nothing))"]
        @test only(find_messages(body)) |> contains("needs")
    end
    @test find_messages("push!(rows, (name = name, width = 1))\n    push!(lines, (name, name, 1, 2))") == []
    # A struct with a method of its own gets each value that changes as an open value, and the run changes no tuple.
    @test only(find_messages("Bag((name = :bag, width = 1))")) |> contains("there is no Bag(")
end

# A value of a union: a method takes some of its types, the place holds others, and none takes `nothing`.
const UNION_PROGRAM = PLACE_PROGRAM * """
    function find_radius(kind::Int)::Union{Nothing,Radius}
        if kind > 1
            return Radius(kind)
        end
        return nothing
    end
    function find_number(kind::Int)::Union{Nothing,Int,Radius}
        if kind > 2
            return Radius(kind)
        elseif kind > 1
            return kind
        end
        return nothing
    end
    function find_text(kind::Int)::Union{Nothing,String}
        if kind > 1
            return "text"
        end
        return nothing
    end
    function set_union(kind::Int)
        disc = make_disc()
        disc.radius = find_radius(kind)
        disc.limit = find_number(kind)
        return string(disc.radius, " ", disc.limit)
    end
    function set_number_union(kind::Int)
        disc = make_disc()
        disc.count, disc.radius = kind, find_number(kind)
        return string(disc.radius, " ", disc.count)
    end
    function push_union(kind::Int)
        items = Radius[]
        push!(items, find_number(kind))
        push!(items, find_radius(kind + 1))
        return string(items[1], " ", items[2])
    end
    function make_union_array(kind::Int)
        items = Radius[find_radius(kind), find_number(kind)]
        return string(items[1], " ", items[2])
    end
    function make_union_disc(kind::Int)
        disc = Disc(find_number(kind), nothing, find_number(kind), kind)
        return string(disc.radius, " ", disc.limit)
    end
    function give_union(kind::Int)::Radius
        return find_number(kind)
    end
    function give_empty_union(kind::Int)::Union{Nothing,Radius}
        return find_text(kind)
    end
    """

@testset "a value of a union gets into its place as in stock Julia" begin
    names = ["set_union(#)", "set_number_union(#)", "push_union(#)", "make_union_array(#)", "make_union_disc(#)", "string(give_union(#))", "string(give_empty_union(#))"]
    @test find_call_differences(UNION_PROGRAM, [replace(name, "#" => kind) for name in names for kind in 1:3]) == []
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
    function set_wrong_part(value)
        box = Box(Wrong(1))
        items = [1]
        items[1], box.value = 2, value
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
    calls = ["tell_exception($run, $value)" for run in ["set_wrong", "set_wrong_part", "push_wrong", "give_wrong", "make_wrong"] for value in [":name", "hide(:name)", "hide(1)", "Wrong(3)"]]
    @test find_call_differences(FAULT_PROGRAM, [calls; "grow(3)"]) == []
end

# The owner of a place, or its value, is a variable that a closure also gives a value of an open type. So the first check of a method finds the type of the variable, and a later check only `Any`. `value` is
# the text of the value from `count`, and a method of `convert` changes it.
make_growing_program(value) = """
    struct Radius
        size::Int
    end
    mutable struct Disc
        radius::Radius
    end
    mutable struct Shelf
        first::Any
    end
    function Base.convert(::Type{Radius}, value::$(value == "count" ? "Int" : "Tuple"))
        return Radius($(value == "count" ? "value" : "10 * value[1] + value[2]"))
    end
    function Disc(text::String)
        return Disc(Radius(length(text)))
    end
    function hide(value)::Any
        return value
    end
    $(join(["""
    function build_$name(count::Int)
        item = nothing
        function change()
            item = hide($first)
            return nothing
        end
        item = $first
        $(replace(change, "VALUE" => value))
        return (item, change)
    end
    function show_$name()
        return string(build_$name(3)[1])
    end
    """ for (name, first, change) in [("push", "Radius[]", "push!(item, VALUE)"), ("two_pushes", "Radius[]", "push!(item, VALUE)\npush!(item, VALUE)"), ("element", "[Radius(0)]", "item[1] = VALUE"),
                                      ("field", "Disc(Radius(0))", "item.radius = VALUE"), ("setproperty", "Disc(Radius(0))", "setproperty!(item, :radius, VALUE)"),
                                      ("part_of_element", "[Radius(0)]", "item[1], other = VALUE, 1"), ("part_of_field", "Disc(Radius(0))", "item.radius, other = VALUE, 1")]]))
    $(join(["""
    function build_$name(count::Int)
        item = nothing
        function change()
            item = hide($value)
            return nothing
        end
        item = $value
        return ($result, change)
    end
    function show_$name()
        return string(build_$name(3)[1])
    end
    """ for (name, result) in [("struct", "Disc(item)"), ("array", "Radius[item, item]"), ("typed", "Radius[item][1]")]]))
    """

const OWN_PLACE_METHODS = """
    function Base.push!(shelf::Shelf, value)
        shelf.first = value
        return shelf
    end
    function Base.setindex!(shelf::Shelf, value, index::Int)
        shelf.first = value
        return shelf
    end
    function Base.setproperty!(shelf::Shelf, name::Symbol, value)
        setfield!(shelf, name, value)
        return value
    end
    """

@testset "a place whose owner or value gets an open type in a later check: $value$(isempty(methods) ? "" : ", with own methods")" for value in ["count", "(count, count + 1)"],
                                                                                                                                      methods in ["", OWN_PLACE_METHODS]
    owners = ["push", "two_pushes", "element", "field", "setproperty", "part_of_element", "part_of_field"]
    values = ["struct", "array", "typed"]
    @test find_call_differences(make_growing_program(value) * methods, ["show_$name()" for name in [owners; values]]) == []
end

@testset "the errors of a place" begin
    check(text) = [message for (_, _, message) in find_errors(ask_about(PLACE_PROGRAM * text))]
    @test only(check("function find(disc::Disc)\n disc.radius = \"text\"\n return 0\nend")) |> contains("is Radius")
    @test only(check("function find(disc::Disc, items::Vector{Int})\n disc.radius, items[1] = (\"text\", 2)\n return 0\nend")) |> contains("is Radius")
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

# A method of `convert` with a type parameter can stop because of the type of the place: `Radius` has one field, and the method gives it two values. Julia throws at the place, after the values that it
# computes before the change, so the program runs until there.
const STOPPING_PROGRAM = """
    abstract type Length end
    struct Radius <: Length
        size::Int
    end
    struct Edge <: Length
        low::Int
        high::Int
    end
    mutable struct Disc
        limit::Radius
        other::Union{Nothing,Radius}
    end
    struct Span
        low::Radius
        count::Int
    end
    struct Closed
        low::Radius
        count::Int
        function Closed(low::Int, notes::Vector{Int})
            return new(low, note!(notes))
        end
    end
    const SCOPED = ScopedValue{Union{Nothing,Radius}}(nothing)
    function Base.convert(::Type{T}, value::Int) where {T<:Length}
        return T(value, value)
    end
    function note!(notes::Vector{Int})::Int
        push!(notes, 1)
        return length(notes)
    end
    function give_radius(value::Int)::Radius
        return value
    end
    function give_some(value::Int)::Union{Nothing,Radius}
        return value
    end
    function run_place(name::Symbol, notes::Vector{Int})
        disc = Disc(Radius(1), nothing)
        items = Radius[Radius(1)]
        if name == :field
            disc.limit = note!(notes)
        elseif name == :union
            disc.other = note!(notes)
        elseif name == :setproperty
            setproperty!(disc, :limit, note!(notes))
        elseif name == :push
            push!(items, note!(notes))
        elseif name == :element
            items[note!(notes)] = note!(notes)
        elseif name == :array
            items = Radius[1, Radius(note!(notes)), note!(notes)]
        elseif name == :fields
            return string(Span(1, note!(notes)).low.size)
        elseif name == :new
            return string(Closed(1, notes).low.size)
        elseif name == :scoped
            return with(() -> string(note!(notes)), SCOPED => note!(notes))
        elseif name == :result
            return string(give_radius(note!(notes)).size)
        elseif name == :union_result
            return string(give_some(note!(notes)) === nothing)
        elseif name == :closure
            give = value::Int -> give_radius(value)
            return string(give(note!(notes)).size)
        end
        note!(notes)
        return string(disc.limit.size, " ", length(items))
    end
    function try_place(name::Symbol)
        notes = Int[]
        try
            return string(run_place(name, notes), " after ", length(notes))
        catch exception
            return string(typeof(exception), " after ", length(notes))
        end
    end
    function give_edge(value::Int)::Edge
        return value
    end
    """

@testset "a place whose convert stops because of the types gives an exception of the run" begin
    @test find_errors(ask_about(STOPPING_PROGRAM)) == []
    names = ["field", "union", "setproperty", "push", "element", "array", "fields", "new", "scoped", "result", "union_result", "closure", "none"]
    @test find_call_differences(STOPPING_PROGRAM, [["try_place(:$name)" for name in names]; "string(give_edge(3).high)"; "string(give_radius(3).size)"; "string(give_some(3) === nothing)"]) == []
end

# Nobody writes the call that the compiler puts around the value of a place, so a message names the `convert` in it.
# The type of a closure comes from the check of the whole method around it, so the call that changes the value can not wait for this method. A local function is such a closure too.
const CLOSURE_PLACE_PROGRAM = """
    struct Call
        make::Function
    end
    function Base.convert(::Type{Call}, make::Function)
        return Call(make)
    end
    struct Named
        form::Pair{String,Function}
    end
    mutable struct Chosen
        form::Union{Nothing,Pair{String,Function}}
    end
    function call_form(form::Union{Nothing,Pair{String,Function}})
        if form === nothing
            return 0
        end
        return form.second()
    end
    function sum_forms(number::Int)
        forms = Pair{String,Function}["plain" => (() -> number + 1), "other" => (() -> number + 2)]
        sum = 0
        for (name, make) in forms
            sum = sum + make()::Int
        end
        return sum
    end
    function use_local_function()
        function make_cells()
            return Any[1, 2]
        end
        forms = Pair{String,Function}["plain" => (() -> make_cells()), "other" => (() -> length(make_cells()))]
        return (forms[1].second(), forms[2].second())
    end
    function change_variable(number::Int)
        forms = Pair{String,Function}["a" => (() -> number + 1)]
        number = 10
        return forms[1].second()
    end
    function push_forms()
        forms = Pair{String,Function}[]
        push!(forms, "a" => (() -> 1))
        push!(forms, "b" => ((x::Int, y::Int) -> x + y))
        forms[1] = "c" => (x -> x + 1)
        return (forms[1].second(1), forms[2].second(2, 3), forms[1].first)
    end
    function make_forms(value::T) where {T}
        return Pair{String,Any}["a" => (() -> value isa Int), "b" => value]
    end
    function make_form(number::Int)::Pair{String,Function}
        return "a" => (() -> number)
    end
    function count_down(number::Int)::Int
        if number == 0
            return 0
        end
        forms = Pair{Function,String}[(() -> count_down(number - 1)) => "a"]
        return forms[1].first() + 1
    end
    function fill_fields(number::Int)
        chosen = Chosen("a" => (() -> number))
        first = call_form(chosen.form)
        chosen.form = "b" => (() -> number + 1)
        second = call_form(chosen.form)
        chosen.form = nothing
        return (first, second, call_form(chosen.form), Named("c" => (() -> number + 2)).form.second())
    end
    function fill_unions(number::Int)
        forms = Union{Nothing,Pair{String,Function}}["a" => (() -> number), nothing]
        return (call_form(forms[1]), call_form(forms[2]), call_form(convert(Union{Nothing,Pair{String,Function}}, "b" => (() -> number + 1))))
    end
    function make_calls(number::Int)
        calls = Call[() -> number, () -> number + 1]
        return (calls[1].make(), calls[2].make())
    end
    function nest_forms()
        forms = Pair{String,Pair{String,Function}}["a" => ("b" => (() -> 6))]
        make = () -> Pair{String,Function}["c" => (() -> 7)]
        return (forms[1].second.second(), make()[1].second())
    end
    function use_wrong_type()
        return length(Pair{String,Int}["a" => (() -> 1)])
    end
    """

@testset "a value with a closure of the method gets into its place as in stock Julia" begin
    calls = ["sum_forms(3)", "use_local_function()", "change_variable(3)", "push_forms()", "make_forms(4)[1].second()", "make_forms(\"abc\")[1].second()", "make_form(5).second()", "count_down(3)",
             "fill_fields(3)", "fill_unions(4)", "make_calls(8)", "nest_forms()", "use_wrong_type()"]
    @test find_call_differences(CLOSURE_PLACE_PROGRAM, ["string($call)" for call in calls]; library = CONVERT_LIBRARY) == []
end

@testset "a message names the convert of a place" begin
    printing = STOPPING_PROGRAM * "function Base.convert(::Type{Radius}, value::Int)\n println(\"change\")\n return Radius(value)\nend\n"
    circle = STOPPING_PROGRAM * "function Base.convert(::Type{Radius}, value::Int)\n return get_loop()\nend\nfunction get_loop()\n items = Radius[1]\n return items[1]\nend\n"
    for (text, name) in (printing * "const FIRST::Radius = 1\n" => "convert(Type{Radius}, Int)", printing * "const OTHER::Union{Nothing,Radius} = 1\n" => "convert(Type{Radius}, Int)",
                         printing * "function use_it()::Radius\n declares(no_outside_effect)\n return 1\nend\n" => "convert(Type{Radius}, Int)",
                         printing * "function use_it()::Radius\n keeps(no_outside_effect)\n return 1\nend\n" => "convert(Type{Radius}, Int)",
                         printing * "function use_it()\n keeps(no_outside_effect)\n return with(() -> 1, SCOPED => 1)\nend\n" => "convert(Type{Radius}, Int)",
                         STOPPING_PROGRAM * "function Base.convert(::Type{Union{Nothing,Radius}}, value::Int)\n println(\"change\")\n return Radius(value)\nend\n" *
                             "function use_it()\n keeps(no_outside_effect)\n return with(() -> 1, SCOPED => 1)\nend\n" => "convert(Type{Union{Nothing,Radius}}, Int)",
                         printing * "function use_it()\n keeps(no_outside_effect)\n items = [Radius(3)]\n items[1], count = 1, 2\n return count\nend\n" => "it selects its method when the program runs",
                         circle => "convert(Type{Radius}, Int)")
        messages = [message for (_, _, message) in find_errors(ask_about(text))]
        @test any(contains(name), messages)
        @test filter(message -> contains(message, "%placed") || contains(message, "%converted"), messages) == []
    end
end
