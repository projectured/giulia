# The parts of a program. A type is named by its text: "Int", "Bool", or the name of a struct.
# A line is always counted from the first line of the text of its definition.

"A field of a struct, or an argument of a function."
struct TypedName
    name::String
    type::String
    line::Int
end

abstract type Definition end

struct StructDefinition <: Definition
    name::String
    is_mutable::Bool
    fields::Vector{TypedName}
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
A function. `result_type` is the written one, or `nothing`. Its body is in the text.
"""
struct FunctionDefinition <: Definition
    name::String
    arguments::Vector{TypedName}
    result_type::Union{String,Nothing}
    line::Int
    text::String
end

"A function without a method, which is written as `function wrap end`."
struct FunctionName <: Definition
    name::String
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

make_slot(name::String, types) = string(name, "(", join(types, ", "), ")")

"""
The place of a definition in a program: `State` for a struct, `LIMIT` for a constant, `wrap(Int)` for a function.
"""
get_slot(definition::Union{StructDefinition,ConstantDefinition,FunctionName}) = definition.name
get_slot(definition::FunctionDefinition) = make_slot(definition.name, [argument.type for argument in definition.arguments])

"Whether a definition is a test: a function without arguments whose name starts with `test_`. `name` is the name that a person sees."
is_test(definition::Definition, name::String = definition.name) =
    definition isa FunctionDefinition && startswith(name, "test_") && isempty(definition.arguments)
