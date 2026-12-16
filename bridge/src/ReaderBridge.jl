# Gives the definitions of the new reader in the data types of the prototype.

using .NewCompiler: TextTable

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

# The server needs no statements, so the function of the prototype has none here.
function convert_definition(names::TextTable, definition::NewCompiler.Definition, text::String)
    tree = definition.tree
    get_line(node) = node.line - definition.line + 1
    get_name(node) = names.texts[node.name]
    convert_names(nodes) = [TypedName(get_name(node), get_name(node.children[1]), get_line(node)) for node in nodes]
    NewCompiler.is_struct(tree) && return StructDefinition(get_name(tree), tree.kind == NewCompiler.NODE_MUTABLE_STRUCT, convert_names(tree.children), get_line(tree), text)
    tree.kind == NewCompiler.NODE_CONSTANT && return ConstantDefinition(get_name(tree), get_line(tree), text)
    result_type = tree.children[2].kind == NewCompiler.NODE_NONE ? nothing : get_name(tree.children[2])
    return FunctionDefinition(get_name(tree), convert_names(tree.children[1].children), result_type, [], 0, Set(), get_line(tree), text)
end
