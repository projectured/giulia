# The types, the functions that show a value with the name of its type, and the values that the tests of the made types use.

# A general code makes values of types that name its type parameters, and tests values for such types. The text of a value has the name of its type.
const NAMED_TYPES = ["Int", "Float64", "String", "Nothing", "Bool", "Char", "Symbol", "UInt8", "Float32", "Int8", "Label", "Tag", "Vector{Int}", "Vector{Float64}", "Vector{Any}", "Vector{Item}",
                     "Vector{Label}", "Box{Int}", "Box{Any}", "Box{Union{Nothing,Int}}", "Cell{Int}", "Tuple{Int,Int}", "Tuple{Int,String}", "@NamedTuple{first::Int,second::String}", "Empty{Int}"]

"A function that names the type of a value by a comparison with each type of a list. It has no type parameter, so its code is exact."
const NAME_TYPE = let types = unique([NAMED_TYPES; ["$name{$type}" for type in NAMED_TYPES for name in ("Vector", "Box", "Cell", "Empty", "Vector{Vector", "Box{Vector")]])
    types = [type * "}"^(count('{', type) - count('}', type)) for type in types]
    append!(types, ["Items{Label}", "Items{Tag}", "Items{Item}", "Nested{Int,String}", "Nested{Label,Vector{Int}}", "Cell{Union{Int,String}}"])
    string("function name_type(value::Any)::String\n", ("    if typeof(value) === $type\n        return \"$type\"\n    end\n" for type in types)..., "    return \"another type\"\nend\n")
end

"A method for each type that `string` takes."
const SHOW_PLAIN = join("function show_content(value::$type)::String\n    return string(value)\nend\n" for type in NAMED_TYPES[1:10])

const SHOWN_TYPES = NAME_TYPE * SHOW_PLAIN * """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Tag <: Item
        text::String
    end
    abstract type AbstractBox{T} end
    struct Box{T} <: AbstractBox{T}
        value::T
    end
    mutable struct Cell{T}
        value::T
        size::Int
    end
    struct Items{T<:Item}
        values::Vector{T}
        last::Union{Nothing,T}
    end
    struct Empty{T}
    end
    struct Nested{T,S}
        box::Box{T}
        cell::Cell{Vector{S}}
        other::Union{Nothing,AbstractBox{S}}
    end
    function hide(value::Any)::Any
        return value
    end
    function show_value(value::Any)::String
        if value isa Tuple{Any,Any}
            return "a tuple; "
        elseif value isa NamedTuple
            return "a tuple with names; "
        end
        return string(name_type(value), " ", show_content(value), "; ")
    end
    function show_content(label::Label)::String
        return string(label.size)
    end
    function show_content(tag::Tag)::String
        return tag.text
    end
    function show_content(values::Vector)::String
        text = ""
        for value in values
            text = string(text, show_value(value))
        end
        return string("[", text, "]")
    end
    function show_content(box::Box)::String
        return string("(", show_value(box.value), ")")
    end
    function show_content(cell::Cell)::String
        return string("(", show_value(cell.value), cell.size, ")")
    end
    function show_content(items::Items)::String
        return string("(", show_value(items.values), show_value(items.last), ")")
    end
    function show_content(nested::Nested)::String
        return string("(", show_value(nested.box), show_value(nested.cell), show_value(nested.other), ")")
    end
    function show_content(value::Any)::String
        return ""
    end
    """

# The values of a call, and all pairs of them.
const MADE_VALUES = ["1", "2.5", "\"x\"", "nothing", "true", "'a'", ":name", "UInt8(7)", "Label(1)", "Tag(\"a\")", "[1]", "[2.5]", "Any[1, \"x\"]", "Item[Label(1)]", "[Label(2)]",
                     "Box{Int}(1)", "Box{Any}(1)", "Box{Union{Nothing,Int}}(1)", "Cell{Int}(1, 2)", "[(1, 2)]", "[(1, \"x\")]", "[(first = 1, second = \"x\")]", "Empty{Int}()"]
const MADE_PAIRS = [(value, other) for value in MADE_VALUES for other in MADE_VALUES]
