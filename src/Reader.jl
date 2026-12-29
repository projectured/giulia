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
read_definitions(text::String) = @lock COMPILER_LOCK begin
    reading = Compiler.read_definitions(text, get_reader_names())
    isempty(reading.error_lines) || throw(ReadException(map(CodeError, reading.error_lines, reading.error_messages)))
    return Definition[convert_definition(reading.names, definition, Compiler.get_read_definition_text(reading, index)) for (index, definition) in enumerate(reading.definitions)]
end

"The text of a definition with its side parts, as `compiler/Condition.gl` joins its parts."
join_definition(content::String, side_parts::String...) =
    all(isempty, side_parts) ? content : @lock COMPILER_LOCK Compiler.join_side_texts(get_reader_names(), content, collect(side_parts))

# The names of the last texts. A program has many contents, and each one is a text, so they share one table. A table holds the memory of
# each text that it read, so a new one comes after some texts.
const READER_NAMES = Ref{TextTable}()
const READER_SIZE = 1 << 24

function get_reader_names()
    is_known = isassigned(READER_NAMES) && CompilerMemory.get_used_size(CompilerMemory.get_region(READER_NAMES[])) < READER_SIZE
    return is_known ? READER_NAMES[] : (READER_NAMES[] = Compiler.make_names())
end

function convert_definition(names::TextTable, definition::Compiler.Definition, text::String)
    tree = definition.tree
    get_line(node) = node.line - definition.line + 1
    get_text(name) = name == 0 ? "" : names.texts[name]
    get_name(node) = get_text(node.name)
    convert_names(nodes) = [TypedName(get_name(node), get_name(node.children[1]), get_line(node)) for node in nodes]
    if Compiler.is_type_definition(tree)
        supertype = get_text(Compiler.get_supertype(tree))
        tree.kind == Compiler.NODE_ABSTRACT_TYPE && return AbstractTypeDefinition(get_name(tree), supertype, get_line(tree), text)
        fields = convert_names(Compiler.get_fields(tree))
        return StructDefinition(get_name(tree), supertype, tree.kind == Compiler.NODE_MUTABLE_STRUCT, fields, get_line(tree), text)
    end
    tree.kind == Compiler.NODE_CONSTANT && return ConstantDefinition(get_name(tree), get_line(tree), text)
    tree.kind == Compiler.NODE_MACRO_CALL && throw(ReadException([CodeError(definition.line, "the server in Julia knows no call of a macro")]))
    tree.kind == Compiler.NODE_FUNCTION_NAME && return FunctionName(get_name(tree), Compiler.has_function_set(tree), get_line(tree), text)
    result_type = tree.children[2].kind == Compiler.NODE_NONE ? nothing : get_name(tree.children[2])
    arguments = tree.children[1].children
    positional = filter(argument -> argument.kind != Compiler.NODE_KEYWORD, arguments)
    keywords = [Compiler.get_argument(argument) for argument in arguments if argument.kind == Compiler.NODE_KEYWORD]
    return FunctionDefinition(get_name(tree), get_text(definition.slot), convert_names(positional), convert_names(keywords), result_type, get_line(tree), text)
end
