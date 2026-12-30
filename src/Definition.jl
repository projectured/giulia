# The parts of a program. A type is named by its text: "Int", "Vector{Int}", or the name of a struct or of an abstract type.
# A line is always counted from the first line of the text of its definition.

"A field of a struct, or an argument of a function. The name of an argument can be empty."
struct TypedName
    name::String
    type::String
    line::Int
end

abstract type Definition end

"A struct. Without a supertype in the text, `supertype` is `Any`."
struct StructDefinition <: Definition
    name::String
    supertype::String
    is_mutable::Bool
    fields::Vector{TypedName}
    line::Int
    text::String
end

"An abstract type. Without a supertype in the text, `supertype` is `Any`."
struct AbstractTypeDefinition <: Definition
    name::String
    supertype::String
    line::Int
    text::String
end

"A constant. Its value is in the text."
struct ConstantDefinition <: Definition
    name::String
    line::Int
    text::String
end

"""
A function. `arguments` are those before the `;`, whose types give its slot, and `keywords` those after it. The slot has no name of a type
parameter: `find(Vector{<:Item})` for `find(a::Vector{T}) where {T<:Item}`. `result_type` is the written one, or `nothing`. Its body is in the text.
"""
struct FunctionDefinition <: Definition
    name::String
    slot::String
    arguments::Vector{TypedName}
    keywords::Vector{TypedName}
    result_type::Union{String,Nothing}
    line::Int
    text::String
end

"""
The line of a function, which is written as `function wrap end`, or as `keeps(wrap, Algorithm)` when the function has a set of restrictions. Only a line
with a set has a slot of its own, `keeps wrap`, and a place in `definitions` of a program.
"""
struct FunctionName <: Definition
    name::String
    has_set::Bool
    line::Int
    text::String
end

"""
An error in a text or in a definition.
"""
struct CodeError
    line::Int
    message::String
end

make_function_set_slot(name::String) = string("keeps ", name)
"The slot that a person sees: `wrap` for the slot of the line of `wrap`, `WHITE` for `value WHITE()`, and each other slot as it is."
get_shown_slot(slot::String) = startswith(slot, "value ") ? slot[length("value ")+1:end-length("()")] : String(chopprefix(slot, "keeps "))
get_shown_slot(::Nothing) = nothing
make_slot(name::String, types) = string(name, "(", join(types, ", "), ")")

"""
The place of a definition in a program: `State` for a struct, `LIMIT` for a constant, `wrap(Int)` for a function.
"""
get_slot(definition::Union{StructDefinition,AbstractTypeDefinition,ConstantDefinition}) = definition.name
get_slot(definition::FunctionName) = definition.has_set ? make_function_set_slot(definition.name) : definition.name
get_slot(definition::FunctionDefinition) = definition.slot

"Whether a definition is a test: a function without arguments and keywords whose name starts with `test_`. `name` is the name that a person sees."
is_test(definition::Definition, name::String = definition.name) =
    definition isa FunctionDefinition && startswith(name, "test_") && isempty(definition.arguments) && isempty(definition.keywords)
