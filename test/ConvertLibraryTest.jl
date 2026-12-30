# The methods of `convert` of the library: each type of a place with each value, at a field, in a written call and in an array. Each call is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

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
