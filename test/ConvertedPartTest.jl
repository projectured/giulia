# The places that get a value whose type only the run knows, with the methods of `convert` of the library: tuples, unions, types that leave a part open, and a method of `convert` that gives a wrong value. Each call is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

# Each function gives a tuple whose parts have a type that only the run knows, as the helpers of a drawing do. The places have tuples with exact types.
const OPEN_TUPLE_PROGRAM = """
    struct Mark
        point::Tuple{Float64,Float64}
        other::Union{Nothing,Tuple{Int,Int}}
    end
    function hide(value::Any)::Any
        return value
    end
    function get_centre(box)
        return (box[1] + box[3] / 2, box[2] + box[4] / 2)
    end
    function get_between(first_box, last_box, share)
        return (first_box[1] + share * (last_box[1] - first_box[1]), first_box[2] + share * (last_box[2] - first_box[2]))
    end
    function round_point(point)
        return (round(Int, point[1]), round(Int, point[2]))
    end
    function get_direction(box)
        size = box[1] + box[2]
        if size == 0
            return (0.0, 0.0)
        end
        return (box[1] / size, box[2] / size)
    end
    function get_corner(box)
        return (box[1], box[2])
    end
    function draw_centres(first_box, last_box)
        points = Tuple{Float64,Float64}[get_centre(first_box), get_centre(last_box)]
        push!(points, get_centre(first_box))
        return string(points)
    end
    function draw_part(first_box, last_box)
        points = Tuple{Float64,Float64}[get_between(first_box, last_box, 0.25)]
        push!(points, get_between(first_box, last_box, 1))
        points[1] = get_corner(first_box)
        return string(points)
    end
    function draw_rounded(first_box, last_box)
        line = Tuple{Int,Int}[round_point(get_centre(first_box))]
        append!(line, Tuple{Int,Int}[round_point(get_centre(last_box)), get_corner(last_box)])
        return string(line)
    end
    function draw_directions(first_box, last_box)
        directions = Tuple{Float64,Float64}[get_direction(first_box)]
        push!(directions, get_direction(last_box))
        return string(directions)
    end
    function change_corner(box)::Tuple{Float64,Float64}
        return get_corner(box)
    end
    function draw_mark(first_box, last_box)
        mark = Mark(get_corner(first_box), get_corner(last_box))
        return string(mark.point, mark.other, change_corner(last_box))
    end
    const FIRST_CORNER::Tuple{Float64,Float64} = get_corner(hide((1, 2, 3, 4)))
    const SOME_SIZES::Vector{Float64} = [1, 2]
    struct Radius
        size::Float64
    end
    Base.convert(::Type{Radius}, size::Real) = Radius(size)
    struct Disc
        parts::@NamedTuple{range::Tuple{Float64,Int},radius::Radius,name::Symbol}
    end
    struct Row
        parts::Tuple{Radius,Int,Any,Vector{Float64}}
    end
    function give_parts(value)::@NamedTuple{range::Tuple{Float64,Int},radius::Radius,name::Symbol}
        return value
    end
    function name_parts(range, radius, name)::@NamedTuple{range::Tuple{Float64,Int},radius::Radius,name::Symbol}
        return (range = range, radius = radius, name = name)
    end
    function find_parts(range, radius)::Union{Nothing,@NamedTuple{range::Tuple{Float64,Int},radius::Radius}}
        return (range = range, radius = radius)
    end
    function give_inner_parts(value)::@NamedTuple{inner::@NamedTuple{range::Tuple{Float64,Int},other::Any}}
        return value
    end
    function name_inner_parts(range, other)
        return string(give_inner_parts((inner = (range = range, other = other),)).inner.range)
    end
    function give_row(value)::Tuple{Radius,Int,Any,Vector{Float64}}
        return value
    end
    function find_row(kind::Int)
        if kind == 1
            return (1, 2, "any", [1, 2])
        elseif kind == 2
            return (Radius(1.5), 2, "any", [1.5])
        end
        return nothing
    end
    function push_parts(range)
        rows = @NamedTuple{range::Tuple{Float64,Int}}[]
        push!(rows, (range = range,))
        return string(rows[1].range)
    end
    function convert_parts(range)
        return string(convert(@NamedTuple{range::Tuple{Float64,Int},radius::Radius}, (range = range, radius = 2)))
    end
    const FIRST_RANGES::@NamedTuple{first::Tuple{Float64,Float64},last::Tuple{Float64,Float64}} = (first = get_corner(hide((1, 2, 3, 4))), last = get_corner(hide(Any[5, 6, 7, 8])))
    """
# An own method of `convert` for each tuple with two parts whose second one is an `Int`. It adds 100 to the second part, so the text shows each place that calls it.
const OWN_TUPLE_METHOD = """
    function Base.convert(::Type{Tuple{A,Int}}, parts::Tuple)::Tuple{A,Int} where {A}
        return (convert(A, parts[1])::A, (convert(Int, parts[2]) + 100)::Int)
    end
    """
const GIVEN_RANGES = ["(1, 2)", "(1.0, 2)", "hide((1, 2))", "hide((1.0, 2))", "(hide(1), 2)", "hide((1.5, 2.5))", "hide(\"text\")", "hide((1, \"a\"))"]
const GIVEN_PARTS = ["(range = (1, 2), radius = 3, name = :disc)", "(range = (1.0, 2), radius = Radius(3.0), name = :disc)", "(range = (1, 2), radius = 3)", "(radius = 3, range = (1, 2), name = :disc)", "(range = 1, radius = 3, name = :disc)",
                     "nothing", "1"]
const BOX_PAIRS = ["(1, 2, 30, 40)" => "(100, 200, 31, 43)", "(1.5, 2, 30.0, 40)" => "(100, 200.25, 31, 43)", "Any[1, 2, 30, 40]" => "Any[100, 2.5, 31, 43]", "(1, 2)" => "(3.5, 4)", "(1, 2, 3)" => "(4, 5)",
                   "(1, \"a\", 3, 4)" => "(1, 2, 3, 4)", "(0, 0, 0, 0)" => "(true, UInt8(2), 1, 1)"]

@testset "a tuple whose parts only the run knows changes into a tuple with exact types" begin
    calls = ["$name(hide($first_box), hide($last_box))" for name in ("draw_centres", "draw_part", "draw_rounded", "draw_directions", "draw_mark") for (first_box, last_box) in BOX_PAIRS]
    @test find_call_differences(OPEN_TUPLE_PROGRAM, [calls; "string(FIRST_CORNER, SOME_SIZES, FIRST_RANGES)"]; library = CONVERT_LIBRARY) == []
    # A part that needs a method of `convert`, with the method of the library for a tuple and with an own one.
    calls = ["string(name_parts($range, $radius, $name))" for range in GIVEN_RANGES for (radius, name) in [("3", ":disc"), ("hide(Radius(3))", "hide(:disc)"), ("hide(\"a\")", ":disc"), ("3", "hide(4)")]]
    append!(calls, ["$place" for range in GIVEN_RANGES for place in ["string(find_parts($range, 4))", "name_inner_parts($range, 4)", "push_parts($range)", "convert_parts($range)", "string(Disc((range = $range, radius = hide(5), name = :disc)).parts)"]])
    append!(calls, ["string(give_parts(hide($parts)))" for parts in GIVEN_PARTS])
    append!(calls, ["string($place($row)$field)" for (place, field) in ["Row" => ".parts[4]", "give_row" => "[1]"] for row in ["(1, 2, \"any\", [1, 2])", "hide((1, 2, 3, [4]))", "hide((1, 2, 3, 4))", "hide((1, 2, 3))", "(hide(1), 2, nothing, hide([1.5]))", "find_row(0)", "find_row(1)", "find_row(2)"]])
    @test find_call_differences(OPEN_TUPLE_PROGRAM, calls; library = CONVERT_LIBRARY) == []
    @test find_call_differences(OPEN_TUPLE_PROGRAM * OWN_TUPLE_METHOD, calls; library = CONVERT_LIBRARY) == []
end

# A value of a union, and a part of a tuple, for a place that a method of the library can fill.
const UNION_PLACE_PROGRAM = """
    mutable struct Sizes
        table::Dict{Int,Any}
        items::Vector{Int}
        corner::Union{Nothing,Tuple{Float64,Float64}}
    end
    struct Table
        entries::Dict{Any,Any}
    end
    function hide(value::Any)::Any
        return value
    end
    function make_sizes()
        return Sizes(Dict{Int,Any}(1 => "a"), [1, 2], nothing)
    end
    function find_table(kind::Int)::Union{Nothing,Dict{Int,Any}}
        if kind > 1
            return Dict{Int,Any}(kind => "b")
        end
        return nothing
    end
    function find_items(kind::Int)
        items = nothing
        if kind > 1
            items = [kind]
        end
        return items
    end
    function find_corner(kind::Int, value)
        if kind > 1
            return (value, value)
        end
        return nothing
    end
    function set_sizes(kind::Int)
        sizes = make_sizes()
        sizes.table = find_table(kind)
        sizes.items = find_items(kind)
        return string(length(sizes.table), " ", sizes.items[1])
    end
    function make_sizes_of(kind::Int, value)
        sizes = Sizes(find_table(kind), [3], find_corner(kind, value))
        return string(length(sizes.table), " ", sizes.corner)
    end
    function push_items(kind::Int)
        lists = Vector{Int}[]
        push!(lists, find_items(kind))
        return string(lists[1][1])
    end
    function push_corners(kind::Int, value)
        corners = Union{Nothing,Tuple{Float64,Float64}}[]
        push!(corners, find_corner(kind, value))
        push!(corners, find_corner(kind + 1, value))
        return string(corners[1], " ", corners[2])
    end
    function set_parts(items, corner)
        sizes = make_sizes()
        names = [0]
        lists = Vector{Int}[Int[]]
        names[1], lists[1] = 4, items
        sizes.items, sizes.corner = items, corner
        return string(names[1], " ", length(lists[1]), " ", sizes.items[1], " ", sizes.corner)
    end
    function Base.iterate(table::Table)::Union{Nothing,Tuple{Pair,Any}}
        return iterate(table.entries)
    end
    function Base.iterate(table::Table, state)::Union{Nothing,Tuple{Pair,Any}}
        return iterate(table.entries, state)
    end
    function add_table()
        count = 0
        for (key, value) in Table(Dict{Any,Any}(1 => 2, "a" => 3))
            count = count + value
        end
        return string(count)
    end
    """

@testset "a union and a part of a tuple get into a place that a method of the library can fill" begin
    kinds = ["$name($kind)" for name in ("set_sizes", "push_items") for kind in 1:2]
    corners = ["$name($kind, hide($value))" for name in ("make_sizes_of", "push_corners") for kind in 1:2 for value in ("1.5", "2", "\"text\"", "nothing")]
    parts = ["set_parts(hide($items), hide($corner))" for items in ("[1, 2]", "[1.0, 2.0]", "Any[1, 2]", "1:0", "nothing", "\"text\"") for corner in ("nothing", "(1, 2)", "(1.5, 2.5)", "(1, 2, 3)", "7")]
    @test find_call_differences(UNION_PLACE_PROGRAM, [kinds; corners; parts; "add_table()"]; library = CONVERT_LIBRARY) == []
end

# A method for `Type{AbstractVector{T}}` does not take the type `AbstractVector`, which leaves its elements open.
const OPEN_PLACE_PROGRAM = """
    struct Group
        items::AbstractVector
    end
    mutable struct Slot
        items::Union{Nothing,Vector}
        pair::Pair
    end
    function hide(value::Any)::Any
        return value
    end
    function get_list(value)::AbstractVector
        return value
    end
    function get_numbers(value)::Vector{<:Integer}
        return value
    end
    function make_group(value)
        return Group(value).items
    end
    function set_slot(value, pair)
        slot = Slot(nothing, 1 => 2)
        slot.items = value
        slot.pair = pair
        return string(slot.items, " ", slot.pair)
    end
    function push_list(value)
        lists = AbstractVector[]
        push!(lists, value)
        return lists[1]
    end
    """

@testset "a type that leaves a part open is the type of a place" begin
    values = ["[1, 2]", "[\"a\"]", "nothing", "5", "(1 => 2)"]
    lists = ["string($name(hide($value)))" for name in ("get_list", "get_numbers", "make_group", "push_list") for value in values]
    ranges = ["string($name(hide(1:3)))" for name in ("get_list", "make_group", "push_list")]
    slots = ["set_slot(hide($value), hide($pair))" for value in values for pair in ("(3 => \"b\")", "4")]
    @test find_call_differences(OPEN_PLACE_PROGRAM, [lists; ranges; slots]; library = CONVERT_LIBRARY) == []
end

# Julia tests the type of each value that a method of `convert` gives, also in a tuple.
const WRONG_CHANGE_PROGRAM = """
    struct Radius
        size::Int
    end
    function Base.convert(::Type{Radius}, value::Int)
        return value
    end
    function hide(value::Any)::Any
        return value
    end
    function collect_parts(::Type{T}, value) where {T}
        try
            items = T[value]
            return string(length(items))
        catch exception
            return string("throws ", nameof(typeof(exception)))
        end
    end
    """

@testset "a method of convert that gives a value of another type ends with an error" begin
    tuples = ["collect_parts($type, hide($value))" for (type, value) in ("Radius" => "3", "Tuple{Int,Radius}" => "(1, 3)", "Tuple{Radius,Float64}" => "(1, 3)", "Tuple{Int,Radius,Int}" => "(1, 3, 4)", "Tuple{Int,Radius}" => "(1, Radius(3))",
                                                                         "Pair{Int,Radius}" => "(1 => 3)", "Some{Radius}" => "Some(3)", "Vector{Radius}" => "[3]")]
    @test find_call_differences(WRONG_CHANGE_PROGRAM, tuples; library = CONVERT_LIBRARY) == []
end
