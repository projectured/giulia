# `issingletontype`, `nonnothingtype` and `uniontypes` of a type in the text and of a type that only the run knows. Stock Julia runs the same program with its own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

const MEMBER_TYPES = """
    abstract type Shape end
    struct Empty
    end
    struct Holder
        empty::Empty
    end
    struct Dot <: Shape
        size::Int
    end
    struct Circle <: Shape
        name::String
    end
    mutable struct Open
    end
    struct Box{T}
        value::T
    end
    struct Tag{K}
    end
    function open_value(value)::Any
        return value
    end
    function add_one(number::Int)
        return number + 1
    end
    function describe_members(members::Vector{Any})::String
        parts = String[]
        for member in members
            push!(parts, string(member))
        end
        return join(parts, "|")
    end
    function try_call(action::F)::String where {F}
        try
            return string(action())
        catch exception
            return string(typeof(exception))
        end
    end
    function list_members(::Type{T})::String where {T}
        return describe_members(uniontypes(T))
    end
    # A function of a program that takes one member after the other, as a reader of a file does.
    function find_first_member(type::Type)
        for member in uniontypes(type)
            if member !== Nothing
                return member
            end
        end
        return Nothing
    end
    """
const DRAFT = read("/tmp/claude-1001/s/243812326778/scratchpad/three-faults/small/new-type.gl", String)
const NAMES_OF_JULIA = "const issingletontype, nonnothingtype, uniontypes = Base.issingletontype, Base.nonnothingtype, Base.uniontypes\n"

const ONE_TYPES = ["Nothing", "Int", "Bool", "Float64", "Char", "Empty", "Holder", "Dot", "Circle", "Open", "Box{Nothing}", "Box{Int}", "Box{Empty}", "Box", "Shape", "Any", "Tuple{}", "Tuple{Nothing}", "Tuple{Int}",
                   "Tuple{Nothing,Empty}", "Tuple", "NamedTuple", "@NamedTuple{a::Nothing}", "@NamedTuple{a::Int}", "DataType", "Tag{1}", "Tag", "typeof(add_one)", "String", "Symbol", "Vector{Int}", "Integer", "Function"]
# Julia sorts the members: the types with one value, those whose values are only bits, the other ones, and then the types with an open type parameter.
const UNIONS = ["Union{Nothing,Int}", "Union{Nothing,Int,String}", "Union{Float64,Float32,Int8}", "Union{String,Vector{Int}}", "Union{Dot,Holder,Nothing,Empty}", "Union{Circle,Dot,Int}", "Union{Circle,Dot,String}", "Union{Shape,Int,Empty}",
                "Union{Nothing,Box}", "Union{Box,Box2}", "Union{Box{Int},Float64}", "Union{Box{Int},Box{String},Box{Nothing}}", "Union{Symbol,Tuple{Int,String},Bool}", "Union{Tag{1},Nothing}", "Union{Vector{Int},Vector{String}}",
                "Union{Open,Circle,Char}", "Union{@NamedTuple{a::Int},Nothing}", "Union{Nothing,Dot}"]

@testset "the questions about the members of a type give the answers of stock Julia" begin
    text = replace(MEMBER_TYPES, "    struct Tag{K}" => "    struct Box2{T}\n        value::T\n        other::T\n    end\n    struct Tag{K}")
    types = [ONE_TYPES; UNIONS]
    bodies = [["return string(issingletontype($type), issingletontype(open_value($type)))" for type in types];
              ["return describe_members(uniontypes($type)) * list_members($type)" for type in types]; ["return describe_members(uniontypes(open_value($type)))" for type in types];
              ["return string(find_first_member($type))" for type in types]; ["return describe_members(uniontypes(nonnothingtype($type)))" for type in types if type != "Nothing"];
              ["return describe_members(uniontypes(nonnothingtype(open_value($type))))" for type in types if type != "Nothing"];
              ["return describe_members(uniontypes($type))" for type in ("open_value(3)", "open_value(nothing)", "open_value(\"a\")")]; "return string(issingletontype(open_value(3)), issingletontype(open_value(nothing)))";
              "return try_call(() -> nonnothingtype(open_value(3)))"; "return string(typeof(uniontypes(Union{Int,Nothing})))"]
    @test compare_bodies(CALL_LIBRARY * "\n" * DRAFT, text, bodies; julia_head = NAMES_OF_JULIA) == []
end
