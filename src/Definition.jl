# The parts of a program. A type is named by its text: "Int", "Bool", or the name of a struct.
# A line is always counted from the first line of the text of its definition.

abstract type Expression end

struct LiteralExpression <: Expression
    value::Union{Int,Bool}
    index::Int
    line::Int
end

struct VariableExpression <: Expression
    name::String
    index::Int
    line::Int
end

"An operator of the language with its two values."
struct OperationExpression <: Expression
    operator::String
    left::Expression
    right::Expression
    index::Int
    line::Int
end

"A call of a function, or of a struct, which makes a value of it."
struct CallExpression <: Expression
    name::String
    arguments::Vector{Expression}
    index::Int
    line::Int
end

struct FieldExpression <: Expression
    object::Expression
    field::String
    index::Int
    line::Int
end

abstract type Statement end

struct AssignmentStatement <: Statement
    name::String
    value::Expression
    line::Int
end

struct IfStatement <: Statement
    condition::Expression
    then_block::Vector{Statement}
    else_block::Vector{Statement}
    line::Int
end

struct ReturnStatement <: Statement
    value::Expression
    line::Int
end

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
A function. `result_type` is the written one, or `nothing`. The expressions have the indexes
1 to `expression_count`. `used_names` holds each name of a type or of a function in the text.
"""
struct FunctionDefinition <: Definition
    name::String
    arguments::Vector{TypedName}
    result_type::Union{String,Nothing}
    body::Vector{Statement}
    expression_count::Int
    used_names::Set{String}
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

const BUILTIN_TYPES = ("Int", "Bool")
const OPERATORS = ("+", "-", "*", "<", "==")

make_slot(name::String, types) = string(name, "(", join(types, ", "), ")")

"""
The place of a definition in a program: `State` for a struct, `LIMIT` for a constant, `wrap(Int)` for a function.
"""
get_slot(definition::Union{StructDefinition,ConstantDefinition}) = definition.name
get_slot(definition::FunctionDefinition) = make_slot(definition.name, [argument.type for argument in definition.arguments])

"Whether a definition is a test: a function without arguments whose name starts with `test_`."
is_test(definition::Definition) =
    definition isa FunctionDefinition && startswith(definition.name, "test_") && isempty(definition.arguments)
