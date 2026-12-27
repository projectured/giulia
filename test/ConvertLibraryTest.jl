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
