# Makes definitions from a text with the parser of Julia. The reader rejects each text that is
# outside the language, and each error that the text of one definition shows alone. An error that
# depends on other definitions is the work of the checker.

using Base: JuliaSyntax
using Base.JuliaSyntax: SyntaxNode, @K_str, children, has_flags, kind, numchildren

"""
A text is not a set of definitions of the language. The lines are those of the text.
"""
struct ReadException <: Exception
    errors::Vector{CodeError}
end

function Base.showerror(io::IO, exception::ReadException)
    print(io, "ReadException:")
    for error in exception.errors
        print(io, "\n  line ", error.line, ": ", error.message)
    end
end

mutable struct Reader
    const errors::Vector{CodeError}
    first_line::Int                  # the line of the text where the definition starts
    local_names::Set{String}         # the arguments, and each name that the function gives a value
    expression_count::Int
    used_names::Set{String}
end

get_text_line(node::SyntaxNode) = JuliaSyntax.source_location(node)[1]
get_line(reader::Reader, node::SyntaxNode) = get_text_line(node) - reader.first_line + 1

add_error!(reader::Reader, node::SyntaxNode, message::String) =
    push!(reader.errors, CodeError(get_text_line(node), message))

function add_syntax_error!(reader::Reader, node::SyntaxNode, message::String)
    source = first(split(strip(JuliaSyntax.sourcetext(node)), '\n'))
    add_error!(reader, node, string("`", first(source, 40), length(source) > 40 ? "…" : "", "`: ", message))
end

"""
Read the definitions of a text, in the order of the text. Throw a `ReadException` with each error
when the text holds anything else.

A definition keeps its comments: those above it, and the one that ends its last line.
"""
function read_definitions(text::String)
    reader = Reader(CodeError[], 1, Set{String}(), 0, Set{String}())
    nodes = collect_definition_nodes(parse_text(text))
    definitions = Definition[]
    slots = Set{String}()
    for (node, range) in zip(nodes, find_definition_ranges!(reader, text, nodes))
        reader.first_line = count(==(UInt8('\n')), view(codeunits(text), 1:first(range)-1)) + 1
        definition = read_definition!(reader, node, String(codeunits(text)[range]))
        definition === nothing && continue
        get_slot(definition) in slots && add_error!(reader, node, "the text defines $(get_slot(definition)) two times")
        push!(slots, get_slot(definition))
        push!(definitions, definition)
    end
    isempty(nodes) && push!(reader.errors, CodeError(1, "the text holds no definition"))
    isempty(reader.errors) || throw(ReadException(sort!(reader.errors; by = error -> error.line)))
    return definitions
end

function parse_text(text::String)
    try
        return JuliaSyntax.parseall(SyntaxNode, text)
    catch exception
        exception isa JuliaSyntax.ParseError || rethrow()
        errors = [CodeError(JuliaSyntax.source_location(exception.source, diagnostic.first_byte)[1], diagnostic.message)
                  for diagnostic in exception.diagnostics if diagnostic.level === :error]
        throw(ReadException(unique(errors)))
    end
end

# A `;` between two definitions puts them into a node of their own.
function collect_definition_nodes(node::SyntaxNode)
    nodes = SyntaxNode[]
    for child in children(node)
        kind(child) == K"toplevel" ? append!(nodes, collect_definition_nodes(child)) : push!(nodes, child)
    end
    return nodes
end

# The bytes of each definition with its comments. Between two definitions are only spaces, `;` and
# comments. A comment before the end of the line belongs to the definition before it, and each
# other comment to the definition after it.
function find_definition_ranges!(reader::Reader, text::String, nodes::Vector{SyntaxNode})
    isempty(nodes) && return UnitRange{Int}[]
    starts = [first(JuliaSyntax.byte_range(node)) for node in nodes]
    ends = [last(JuliaSyntax.byte_range(node)) for node in nodes]
    for gap in 0:length(nodes)
        offset = gap == 0 ? 0 : ends[gap]
        stop = gap == length(nodes) ? ncodeunits(text) : starts[gap+1] - 1
        is_before_line_end = gap > 0
        for token in JuliaSyntax.tokenize(String(codeunits(text)[offset+1:stop]))
            if kind(token) == K"NewlineWs"
                is_before_line_end = false
            elseif kind(token) == K"Comment"
                if is_before_line_end
                    ends[gap] = offset + last(token.range)
                elseif gap == length(nodes)
                    line = count(==(UInt8('\n')), view(codeunits(text), 1:offset+first(token.range))) + 1
                    push!(reader.errors, CodeError(line, "no definition is below this comment; write a comment above its definition"))
                    break
                else
                    starts[gap+1] = offset + first(token.range)
                    break
                end
            end
        end
    end
    return [start:stop for (start, stop) in zip(starts, ends)]
end

function read_definition!(reader::Reader, node::SyntaxNode, text::String)
    if kind(node) == K"struct"
        return read_struct!(reader, node, text)
    elseif kind(node) == K"function" && !has_flags(node, JuliaSyntax.SHORT_FORM_FUNCTION_FLAG)
        return read_function!(reader, node, text)
    elseif kind(node) == K"function"
        add_syntax_error!(reader, node, "write the function with `function`, `return` and `end`")
    elseif kind(node) == K"doc"
        add_syntax_error!(reader, node, "write the text about a definition as a comment")
    else
        add_syntax_error!(reader, node, "the top level holds only `struct` and `function`")
    end
    return nothing
end

function read_struct!(reader::Reader, node::SyntaxNode, text::String)
    has_flags(node, JuliaSyntax.MUTABLE_FLAG) && add_syntax_error!(reader, node, "a struct can not be mutable")
    name_node, block = children(node)
    if kind(name_node) != K"Identifier"
        add_syntax_error!(reader, name_node, "a struct has a name, without type parameters and without a supertype")
        return nothing
    end
    name = read_name!(reader, name_node)
    name in BUILTIN_TYPES && add_error!(reader, name_node, "$name is a type of the language")
    fields = read_typed_names!(reader, children(block), "field")
    return StructDefinition(name, false, fields, get_line(reader, node), text)
end

function read_function!(reader::Reader, node::SyntaxNode, text::String)
    signature = node[1]
    result_node = nothing
    if kind(signature) == K"::" && numchildren(signature) == 2
        signature, result_node = children(signature)
    end
    if kind(signature) != K"call" || kind(signature[1]) != K"Identifier" || numchildren(node) != 2
        add_syntax_error!(reader, node, "write a function as `function name(argument::Type)`, with an optional `::Type` after it")
        return nothing
    end
    name = read_name!(reader, signature[1])
    is_function_name(name) || add_error!(reader, signature[1], "a function can not have the name $name, because Julia uses it")
    arguments = read_typed_names!(reader, children(signature)[2:end], "argument")
    reader.local_names = union!(Set(argument.name for argument in arguments), collect_assigned_names(node[2]))
    reader.expression_count = 0
    reader.used_names = Set(argument.type for argument in arguments)
    result_type = nothing
    if result_node !== nothing
        result_type = read_type!(reader, result_node)
        push!(reader.used_names, result_type)
        # Julia reads the result type inside the function, so a variable with its name hides it.
        result_type in reader.local_names && add_error!(reader, result_node, "$result_type is a variable here")
    end
    body, can_continue = read_block!(reader, node[2], Set(argument.name for argument in arguments))
    can_continue && add_error!(reader, node, "a path through $name ends without `return`")
    return FunctionDefinition(name, arguments, result_type, body, reader.expression_count, reader.used_names, get_line(reader, node), text)
end

function read_typed_names!(reader::Reader, nodes, role::String)
    names = TypedName[]
    for node in nodes
        if kind(node) != K"::" || numchildren(node) != 2 || kind(node[1]) != K"Identifier"
            add_syntax_error!(reader, node, "write each $role as `name::Type`")
            continue
        end
        name = read_name!(reader, node[1])
        any(other -> other.name == name, names) && add_error!(reader, node, "there are two $(role)s with the name $name")
        push!(names, TypedName(name, read_type!(reader, node[2]), get_line(reader, node)))
    end
    return names
end

function read_type!(reader::Reader, node::SyntaxNode)
    kind(node) == K"Identifier" && return read_name!(reader, node)
    add_syntax_error!(reader, node, "a type is `Int`, `Bool` or the name of a struct")
    return "Int"
end

function read_name!(reader::Reader, node::SyntaxNode)
    name = string(node.val)
    if !Base.isidentifier(name) || all(==('_'), name) || name in ("ccall", "cglobal")
        add_error!(reader, node, "`$name` can not be a name")
    end
    return name
end

# In stock Julia, a method of a type of Julia changes that type, and each module has its own
# functions `eval` and `include`.
const JULIA_NAMES = Set{String}(string(name) for owner in (Core, Base) for name in names(owner)
                                if isdefined(owner, name) && getglobal(owner, name) isa Type)

is_function_name(name::String) = !(name in JULIA_NAMES) && !(name in ("eval", "include"))

function collect_assigned_names(node::SyntaxNode, names::Set{String} = Set{String}())
    children(node) === nothing && return names
    kind(node) == K"=" && kind(node[1]) == K"Identifier" && push!(names, string(node[1].val))
    foreach(child -> collect_assigned_names(child, names), children(node))
    return names
end

"""
Read the statements of a block. `assigned` holds the variables that have a value on each path to
the block, and then on each path to its end. Return the statements, and whether a path reaches the
end of the block.
"""
function read_block!(reader::Reader, node::SyntaxNode, assigned::Set{String})
    statements = Statement[]
    can_continue = true
    for child in children(node)
        if !can_continue
            add_syntax_error!(reader, child, "this can never run, because each path before it returns")
            break
        end
        can_continue = read_statement!(reader, child, assigned, statements)
    end
    return statements, can_continue
end

function read_statement!(reader::Reader, node::SyntaxNode, assigned::Set{String}, statements::Vector{Statement})
    line = get_line(reader, node)
    if kind(node) == K"=" && kind(node[1]) == K"Identifier"
        value = read_expression!(reader, node[2], assigned)
        name = read_name!(reader, node[1])
        push!(assigned, name)
        push!(statements, AssignmentStatement(name, value, line))
    elseif kind(node) == K"="
        add_syntax_error!(reader, node, "only a variable can get a value, as `name = value`")
    elseif kind(node) == K"return"
        if numchildren(node) == 1
            push!(statements, ReturnStatement(read_expression!(reader, node[1], assigned), line))
        else
            add_error!(reader, node, "`return` needs a value")
        end
        return false
    elseif kind(node) == K"if"
        return read_if!(reader, node, assigned, statements)
    elseif kind(node) in (K"call", K"Identifier", K"Integer", K"Bool", K".")
        add_syntax_error!(reader, node, "nothing uses this value; write `return` before it, or give it to a variable")
    else
        add_syntax_error!(reader, node, describe_rejection(node))
    end
    return true
end

# An `elseif` is an `if` alone in the other block.
function read_if!(reader::Reader, node::SyntaxNode, assigned::Set{String}, statements::Vector{Statement})
    condition = read_expression!(reader, node[1], assigned)
    then_assigned = copy(assigned)
    else_assigned = copy(assigned)
    then_block, then_continues = read_block!(reader, node[2], then_assigned)
    else_block, else_continues = Statement[], true
    if numchildren(node) == 3 && kind(node[3]) == K"elseif"
        else_continues = read_if!(reader, node[3], else_assigned, else_block)
    elseif numchildren(node) == 3
        else_block, else_continues = read_block!(reader, node[3], else_assigned)
    end
    push!(statements, IfStatement(condition, then_block, else_block, get_line(reader, node)))
    if then_continues && else_continues
        union!(assigned, intersect(then_assigned, else_assigned))
    else
        union!(assigned, then_continues ? then_assigned : else_assigned)
    end
    return then_continues || else_continues
end

function read_expression!(reader::Reader, node::SyntaxNode, assigned::Set{String})
    if kind(node) == K"Bool" || kind(node) == K"Integer"
        node.val isa Union{Int,Bool} && return LiteralExpression(node.val, take_index!(reader), get_line(reader, node))
        add_syntax_error!(reader, node, "the number does not fit into 64 bits")
    elseif kind(node) == K"Identifier"
        name = read_name!(reader, node)
        if !(name in reader.local_names)
            add_error!(reader, node, "there is no variable $name")
        elseif !(name in assigned)
            add_error!(reader, node, "a path reads $name before it has a value")
        end
        return VariableExpression(name, take_index!(reader), get_line(reader, node))
    elseif kind(node) == K"." && numchildren(node) == 2 && kind(node[2]) == K"Identifier"
        object = read_expression!(reader, node[1], assigned)
        return FieldExpression(object, read_name!(reader, node[2]), take_index!(reader), get_line(reader, node))
    elseif kind(node) == K"call" && kind(first(get_call_parts(node))) == K"Identifier"
        return read_call!(reader, node, assigned)
    else
        add_syntax_error!(reader, node, describe_rejection(node))
    end
    return LiteralExpression(0, take_index!(reader), get_line(reader, node))
end

# The called name and the arguments. The parser keeps them in the order of the text.
function get_call_parts(node::SyntaxNode)
    nodes = children(node)
    position = JuliaSyntax.is_infix_op_call(node) ? 2 : JuliaSyntax.is_postfix_op_call(node) ? length(nodes) : 1
    return nodes[position], deleteat!(copy(nodes), position)
end

function read_call!(reader::Reader, node::SyntaxNode, assigned::Set{String})
    name_node, argument_nodes = get_call_parts(node)
    name = string(name_node.val)
    line = get_line(reader, node)
    arguments = Expression[read_expression!(reader, child, assigned) for child in argument_nodes]
    if name in OPERATORS
        if length(arguments) == 2 || length(arguments) > 2 && name in ("+", "*")
            # Julia computes `a + b + c` as `(a + b) + c`.
            return foldl((left, right) -> OperationExpression(name, left, right, take_index!(reader), line), arguments)
        end
        add_syntax_error!(reader, node, name == "-" && length(arguments) == 1 ? "write `0 - value`" : "`$name` needs two values")
    elseif JuliaSyntax.is_infix_op_call(node) || JuliaSyntax.is_prefix_op_call(node) ||
           JuliaSyntax.is_postfix_op_call(node) || !Base.isidentifier(name)
        add_syntax_error!(reader, node, "the operators are `+`, `-`, `*`, `<` and `==`")
    else
        push!(reader.used_names, read_name!(reader, name_node))
        name in reader.local_names && add_error!(reader, node, "$name is a variable here, so it can not be called")
        return CallExpression(name, arguments, take_index!(reader), line)
    end
    return LiteralExpression(0, take_index!(reader), line)
end

take_index!(reader::Reader) = reader.expression_count += 1

function describe_rejection(node::SyntaxNode)
    kind(node) in (K"for", K"while") && return "the language has no loops"
    kind(node) == K"op=" && return "write the whole assignment, as `x = x + 1`"
    kind(node) in (K"&&", K"||") && return "write an `if` in place of `&&` and `||`"
    kind(node) == K"comparison" && return "compare two values at a time"
    kind(node) in (K"if", K"?") && return "an `if` is a statement and gives no value"
    kind(node) == K"=" && return "an assignment is a statement and gives no value"
    kind(node) in (K"Float", K"Float32", K"BinInt", K"OctInt", K"HexInt") && return "each number is a decimal `Int`"
    kind(node) in (K"string", K"String", K"char", K"Char") && return "the language has no text values"
    return "this is not in the language"
end
