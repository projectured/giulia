# `T.parameters`: the types and the values in the braces of a type, or the types of the parts of a tuple type. Stock Julia runs the same program. It has a `Core.SimpleVector` where the language has a
# tuple, so the programs take the elements one after the other.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const PARAMETER_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "fold.gl")

const LISTED_PARAMETER_TYPES = """
    abstract type Shape end
    abstract type Holder{T} <: Shape end
    struct Empty
    end
    struct Dot <: Shape
        size::Int
    end
    struct Box{T}
        value::T
    end
    mutable struct Slot{T,S} <: Holder{T}
        value::T
        other::S
    end
    struct Tag{K}
    end
    struct Pick{K,N}
    end
    function add_one(number::Int)
        return number + 1
    end
    function open_value(value)::Any
        return value
    end
    function describe_parts(parts)::String
        text = string(length(parts))
        for part in parts
            text = string(text, "|", part, ":", part isa Type, ":", part isa DataType)
        end
        return text
    end
    function describe_type(::Type{T})::String where {T}
        return describe_parts(T.parameters)
    end
    # The two functions of a program that write the name of a type with the names of its parameters.
    function get_type_name(type)::String
        type isa DataType || return string(type)
        name = string(nameof(type))
        isempty(type.parameters) && return name
        length(type.parameters) > 3 && return name * "{…}"
        words = [parameter isa DataType ? string(nameof(parameter)) : string(parameter) for parameter in type.parameters]
        return name * "{" * join(words, ", ") * "}"
    end
    function collect_names(T, found = String[], depth::Int = 0)::Any
        depth > 4 && return found
        if T isa DataType
            push!(found, String(nameof(T)))
            foreach(P -> P isa Type && collect_names(P, found, depth + 1), T.parameters)
        end
        return found
    end
    function get_name_text(name::Val)::String
        return String(only(typeof(name).parameters))
    end
    function describe_name(name::Val)::String
        return describe_parts(typeof(name).parameters)
    end
    function try_call(action::F)::String where {F}
        try
            return string(action())
        catch exception
            return string(typeof(exception))
        end
    end
    """

const LISTED_TYPES = ["Int", "Any", "Nothing", "Symbol", "String", "DataType", "Real", "Shape", "Empty", "Dot", "typeof(add_one)", "Box{Int}", "Box{Any}", "Box{Shape}", "Box{Box{Int}}", "Box{Vector}",
                      "Box{Union{Nothing,Int}}", "Box{Tuple{Int,String}}", "Slot{Int,String}", "Slot{Box{Int},Vector{Dot}}", "Holder{Int}", "Holder{Vector{Int}}", "Tag{1}", "Tag{true}", "Tag{Int}",
                      "Pick{2,3}", "Pick{Dot,false}", "Vector{Int}", "Vector{Any}", "Vector{Vector{Int}}", "Vector{Union{Nothing,Dot}}", "Matrix{Int}", "Dict{String,Int}", "Set{Symbol}", "Pair{Int,String}",
                      "UnitRange{Int}", "Tuple{}", "Tuple{Int}", "Tuple{Int,String}", "Tuple{Int,Any}", "Tuple{Union{Nothing,Int},Shape}", "Tuple{Box{Int},Tuple{Int,Dot}}", "Tuple{Int,Int,Int,Int}"]
# The text of a union has the order of the program and not that of Julia (decision 358), so the last one is written as Julia shows it.
const TYPES_WITHOUT_LIST = ["Box", "Vector", "Slot{Int}", "NamedTuple", "Union{Nothing,Int}", "Union{Empty,Dot}"]

"The text of an expression with each type of a list, which only the run knows."
write_loop(expression, types) = "text = \"\"\nfor type in Any[$(join(types, ", "))]\n text = string(text, $expression, \"; \")\nend\nreturn text"

const EXACT_BODIES = [["return describe_parts($type.parameters)" for type in LISTED_TYPES]; ["return describe_type($type)" for type in LISTED_TYPES]]
const OPEN_BODIES = [write_loop("describe_type(type)", LISTED_TYPES), write_loop("describe_parts((type::DataType).parameters)", LISTED_TYPES), write_loop("get_type_name(type)", [LISTED_TYPES; TYPES_WITHOUT_LIST]),
                     write_loop("join(collect_names(type), \" \")", [LISTED_TYPES; TYPES_WITHOUT_LIST]),
                     write_loop("try_call(() -> length((type::Type).parameters))", ["Box{Int}"; "Tuple{Int,Int}"; TYPES_WITHOUT_LIST])]
const PART_BODIES = ["return string(Box{Int}.parameters[1] === Int, Slot{Int,String}.parameters[2] === Int)", "return string(first(Slot{Int,String}.parameters), last(Slot{Int,String}.parameters))",
                     "return string(Tag{3}.parameters[1] + 1)", "return string(Pick{Dot,3}.parameters[1] === Dot, Pick{Dot,3}.parameters[2] === 3)", "return try_call(() -> Box{Int}.parameters[open_value(2)::Int])",
                     "return try_call(() -> only(Slot{Int,String}.parameters))", "return get_name_text(Val(:size))", "return get_name_text(open_value(Val(:other)))", "return describe_name(Val(:size))",
                     "return describe_name(Val(3))", "return describe_name(Val(true))", "return string(typeof(Box(1)).parameters[1])", "return describe_parts(typeof(open_value(Slot(1, \"a\"))).parameters)",
                     "return describe_parts(typeof((1, open_value(\"a\"))).parameters)", "return describe_parts(supertype(Slot{Int,String}).parameters)"]

@testset "the parameters of a type, and one of them, are those of stock Julia" begin
    @test compare_bodies(PARAMETER_LIBRARY, LISTED_PARAMETER_TYPES, [EXACT_BODIES; OPEN_BODIES; PART_BODIES]) == []
end

# Stock Julia has parameters for each of these types that the language does not keep, or one that is no value of the language.
@testset "a type whose parameters the language does not have ends the run" begin
    types = ["Tuple" => "Tuple", "Tuple{Vararg{Int}}" => "Tuple{Vararg{Int64}}", "@NamedTuple{a::Int}" => "@NamedTuple{a::Int64}", "IOBuffer" => "IOBuffer", "Base.Condition" => "Base.Condition"]
    text = LISTED_PARAMETER_TYPES * join("function run_$index(text::String)\n try\n  return describe_parts((open_value($(first(pair)))::DataType).parameters)\n catch\n  return \"caught\"\n end\nend\n" for (index, pair) in enumerate(types))
    results = run_calls(compile_program(PARAMETER_LIBRARY * text), ["run_$index" => "" for index in eachindex(types)])
    @test [result.text for result in results] == ["the field `parameters` of the type $(last(pair)) is not in the language yet" for pair in types]
    @test all(result -> result.outcome == Giulia.stopped, results)
end
