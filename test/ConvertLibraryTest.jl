# The methods of `convert` of the library: each type of a place with each value, at a field, in a written call and in an array. Each call is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

"The groups of the library with a method of `convert`, and those that they use."
const CONVERT_LIBRARY = string(join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "list.gl", "range.gl", "array.gl", "function.gl", "text.gl", "character.gl",
                                                              "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl"]), "\n"), "\n", TEXT_FUNCTIONS)

const CONVERT_LIBRARY_PROGRAM = """
    struct Spot{T}
        value::T
    end
    function hide(value::Any)::Any
        return value
    end
    function describe(value)
        return string(typeof(value), " ", value)
    end
    function describe(parts::Tuple)
        return string("a tuple ", parts)
    end
    function describe(items::AbstractSet)
        return string(typeof(items), " ", sort(collect(items)))
    end
    function describe(entries::AbstractDict)
        lines = String[]
        for (key, value) in entries
            push!(lines, string(key, " ", value))
        end
        return string(typeof(entries), " ", sort(lines))
    end
    function name_exception(exception)
        return string("throws ", nameof(typeof(exception)))
    end
    function place(::Type{T}, value) where {T}
        try
            spot = Spot{T}(value)
            return string(spot.value === value, " ", describe(spot.value))
        catch exception
            return name_exception(exception)
        end
    end
    function call(::Type{T}, value) where {T}
        try
            changed = convert(T, value)
            return string(changed === value, " ", describe(changed))
        catch exception
            return name_exception(exception)
        end
    end
    function collect_two(::Type{T}, value) where {T}
        try
            items = T[value, value]
            return describe(items[2])
        catch exception
            return name_exception(exception)
        end
    end
    function try_forms(::Type{T}, value) where {T}
        return string(place(T, value), "; ", call(T, value), "; ", collect_two(T, value))
    end
    function check_copy()
        items = [1, 2]
        spot = Spot{Vector{Float64}}(items)
        push!(items, 3)
        same = Spot{Vector{Int}}(items)
        push!(items, 4)
        return string(length(spot.value), " ", length(same.value))
    end
    """

const PLACE_TYPES = ["Vector{Int}", "Vector{Float64}", "Vector{Any}", "Vector{Union{Nothing,Int}}", "Vector{Vector{Float64}}", "Union{Nothing,Vector{Float64}}", "AbstractVector{Float64}", "AbstractVector{Int}", "UnitRange{Int}", "StepRange{Int,Int}", "Set{Int}", "Set{Float64}",
                     "Dict{String,Int}", "Dict{String,Float64}", "Dict{Any,Any}", "Dict{Int,String}", "Pair{String,Float64}", "Pair{Any,Any}", "Some{Float64}", "Some{Any}", "Tuple{Float64,Int}", "Tuple{Float64,Any,Int}", "String", "SubString{String}"]
const GIVEN_VALUES = ["[1, 2]", "[1.0, 2.0]", "[1.5]", "Any[1, 2.0]", "Any[\"a\"]", "Union{Nothing,Int}[1, nothing]", "Int[]", "1:3", "1:2:5", "eachindex([1, 2, 3])", "[true]", "[[1, 2]]", "Set([1, 2])", "Set([1.5])", "Dict(\"a\" => 1)",
                      "Dict(\"a\" => 1.5, \"b\" => 2.0)", "Dict(1 => \"b\")", "\"a\" => 1", "\"a\" => \"b\"", "\"text\"", "SubString(\"text\", 2, 3)", "Some(1)", "Some(\"a\")", "nothing", "1", ":name", "(1, 2)", "(1.0, 2)", "(1, \"a\", 3.0)", "(1,)"]

# The type of a `OneTo` has another print in Giulia, so `describe` can not show it.
const LEFT_OUT = [("AbstractVector{Int}", "eachindex([1, 2, 3])")]

@testset "a value changes into the types of the collections as in stock Julia" begin
    pairs = [(type, value) for type in PLACE_TYPES for value in GIVEN_VALUES if (type, value) ∉ LEFT_OUT]
    @test find_call_differences(CONVERT_LIBRARY_PROGRAM, ["try_forms($type, $value)" for (type, value) in pairs]; library = CONVERT_LIBRARY) == []
    @test find_call_differences(CONVERT_LIBRARY_PROGRAM, ["try_forms($type, hide($value))" for (type, value) in pairs]; library = CONVERT_LIBRARY) == []
    @test find_call_differences(CONVERT_LIBRARY_PROGRAM, ["check_copy()"]; library = CONVERT_LIBRARY) == []
end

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
    """
const BOX_PAIRS = ["(1, 2, 30, 40)" => "(100, 200, 31, 43)", "(1.5, 2, 30.0, 40)" => "(100, 200.25, 31, 43)", "Any[1, 2, 30, 40]" => "Any[100, 2.5, 31, 43]", "(1, 2)" => "(3.5, 4)", "(1, 2, 3)" => "(4, 5)",
                   "(1, \"a\", 3, 4)" => "(1, 2, 3, 4)", "(0, 0, 0, 0)" => "(true, UInt8(2), 1, 1)"]

@testset "a tuple whose parts only the run knows changes into a tuple with exact types" begin
    calls = ["$name(hide($first_box), hide($last_box))" for name in ("draw_centres", "draw_part", "draw_rounded", "draw_directions", "draw_mark") for (first_box, last_box) in BOX_PAIRS]
    @test find_call_differences(OPEN_TUPLE_PROGRAM, [calls; "string(FIRST_CORNER, SOME_SIZES)"]; library = CONVERT_LIBRARY) == []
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
