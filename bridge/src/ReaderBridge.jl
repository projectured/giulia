# Gives the definitions of the new reader in the data types of the prototype.

using .NewCompiler: Node, TextTable

# The marks of the functions of the compiler are in one place, so one task at a time runs the compiler.
const COMPILER_LOCK = ReentrantLock()

"""
A text is not a set of definitions of the language. The lines are those of the text.
"""
struct ReadException <: Exception
    errors::Vector{CodeError}
end

Base.showerror(io::IO, exception::ReadException) =
    print(io, "ReadException:", ("\n  line $(error.line): $(error.message)" for error in exception.errors)...)

"""
Read the definitions of a text, in the order of the text. Throw a `ReadException` with each error when the text holds
anything else.
"""
function read_definitions(text::String)
    reading = @lock COMPILER_LOCK NewCompiler.read_definitions(text, NewCompiler.make_names())
    isempty(reading.error_lines) || throw(ReadException(map(CodeError, reading.error_lines, reading.error_messages)))
    return Definition[convert_definition(reading.names, definition, String(codeunits(text)[definition.first:definition.last]))
                      for definition in reading.definitions]
end

"Converts a tree. The numbers of the expressions go up in the order in which the old reader gives them."
mutable struct TreeConverter
    const names::TextTable
    const first_line::Int
    const used_names::Set{String}
    expression_count::Int
end

function convert_definition(names::TextTable, definition::NewCompiler.Definition, text::String)
    tree = definition.tree
    converter = TreeConverter(names, definition.line, Set{String}(), 0)
    line = get_line(converter, tree)
    tree.kind == NewCompiler.NODE_STRUCT && return StructDefinition(get_name(converter, tree), convert_typed_names(converter, tree.children), line, text)
    arguments = convert_typed_names(converter, tree.children[1].children)
    result_type = tree.children[2].kind == NewCompiler.NODE_NONE ? nothing : get_name(converter, tree.children[2])
    union!(converter.used_names, (argument.type for argument in arguments))
    result_type === nothing || push!(converter.used_names, result_type)
    body = convert_block(converter, tree.children[3])
    return FunctionDefinition(get_name(converter, tree), arguments, result_type, body, converter.expression_count, converter.used_names, line, text)
end

get_line(converter::TreeConverter, node::Node) = node.line - converter.first_line + 1
get_name(converter::TreeConverter, node::Node) = converter.names.texts[node.name]
take_index!(converter::TreeConverter) = converter.expression_count += 1

convert_typed_names(converter::TreeConverter, nodes::Vector{Node}) =
    [TypedName(get_name(converter, node), get_name(converter, node.children[1]), get_line(converter, node)) for node in nodes]

convert_block(converter::TreeConverter, block::Node) = Statement[convert_statement(converter, node) for node in block.children]

function convert_statement(converter::TreeConverter, node::Node)
    line = get_line(converter, node)
    if node.kind == NewCompiler.NODE_ASSIGNMENT
        return AssignmentStatement(get_name(converter, node.children[1]), convert_expression(converter, node.children[2]), line)
    elseif node.kind == NewCompiler.NODE_IF
        return IfStatement(convert_expression(converter, node.children[1]), convert_block(converter, node.children[2]),
                           convert_block(converter, node.children[3]), line)
    end
    return ReturnStatement(convert_expression(converter, node.children[1]), line)
end

function convert_expression(converter::TreeConverter, node::Node)
    line = get_line(converter, node)
    node.kind == NewCompiler.NODE_INTEGER && return LiteralExpression(node.name, take_index!(converter), line)
    node.kind == NewCompiler.NODE_BOOL && return LiteralExpression(node.name == 1, take_index!(converter), line)
    node.kind == NewCompiler.NODE_NAME && return VariableExpression(get_name(converter, node), take_index!(converter), line)
    children = Expression[convert_expression(converter, child) for child in node.children]
    name = get_name(converter, node)
    node.kind == NewCompiler.NODE_FIELD && return FieldExpression(only(children), name, take_index!(converter), line)
    name in OPERATORS && return OperationExpression(name, children..., take_index!(converter), line)
    push!(converter.used_names, name)
    return CallExpression(name, children, take_index!(converter), line)
end
