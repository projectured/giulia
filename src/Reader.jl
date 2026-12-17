# Reads a text with the reader of the compiler.

using .Compiler: TextTable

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
    reading = @lock COMPILER_LOCK Compiler.read_definitions(text, Compiler.make_names())
    isempty(reading.error_lines) || throw(ReadException(map(CodeError, reading.error_lines, reading.error_messages)))
    return Definition[convert_definition(reading.names, definition, String(codeunits(text)[definition.first:definition.last]))
                      for definition in reading.definitions]
end

function convert_definition(names::TextTable, definition::Compiler.Definition, text::String)
    tree = definition.tree
    get_line(node) = node.line - definition.line + 1
    get_name(node) = names.texts[node.name]
    convert_names(nodes) = [TypedName(get_name(node), get_name(node.children[1]), get_line(node)) for node in nodes]
    Compiler.is_struct(tree) && return StructDefinition(get_name(tree), tree.kind == Compiler.NODE_MUTABLE_STRUCT, convert_names(tree.children), get_line(tree), text)
    tree.kind == Compiler.NODE_CONSTANT && return ConstantDefinition(get_name(tree), get_line(tree), text)
    result_type = tree.children[2].kind == Compiler.NODE_NONE ? nothing : get_name(tree.children[2])
    return FunctionDefinition(get_name(tree), convert_names(tree.children[1].children), result_type, get_line(tree), text)
end
