"""
Reads a text with the parser of Julia, and says which definitions of the language it holds. It knows only the syntax. The new reader
can reject more, such as a read of a variable without a value.

Both readers give their trees as texts here, such as `(function f ((x Int)) Int (return (+ x 1)))`.
"""
module JuliaReader

"The text holds something that is not in the language."
struct NotInLanguageException <: Exception end

reject() = throw(NotInLanguageException())
check(is_allowed) = is_allowed || reject()
join_parts(parts...) = string("(", join(parts, ' '), ")")
is_line(value) = value isa LineNumberNode
get_parts(block) = filter(!is_line, block.args)

"The definitions of a text, or `nothing` when the text holds anything else."
function describe_definitions(text::String)
    try
        return map(describe_definition, collect_definitions(Meta.parseall(text)))
    catch exception
        exception isa NotInLanguageException && return nothing
        # The parser of Julia stops with such errors for some wrong texts, such as `.:=`.
        exception isa Union{BoundsError,MethodError,AssertionError,ErrorException,Meta.ParseError} && return nothing
        rethrow()
    end
end

"The definitions of a text. Those with a `;` between them are a list in the list."
collect_definitions(expression) = Meta.isexpr(expression, :toplevel) ? mapreduce(collect_definitions, vcat, get_parts(expression); init = []) : [expression]

"The name of a definition or of a type."
describe_name(name) = (check(name isa Symbol && Base.isidentifier(name)); string(name))

function describe_definition(expression)
    check(expression isa Expr)
    (; head, args) = expression
    if head === :struct
        return join_parts(args[1] ? "mutable" : "struct", describe_name(args[2]), map(describe_typed_name, get_parts(args[3]))...)
    elseif head === :const
        check(Meta.isexpr(args[1], :(=), 2) && args[1].args[2] isa Union{Int,Bool,String})
        return join_parts("const", describe_name(args[1].args[1]), repr(args[1].args[2]))
    elseif head === :function
        length(args) == 1 && return join_parts("function", describe_name(args[1]))
        check(length(args) == 2)
        signature, result_type = Meta.isexpr(args[1], :(::), 2) ? args[1].args : (args[1], nothing)
        check(Meta.isexpr(signature, :call) && signature.args[1] isa Symbol)
        arguments = join_parts(map(describe_typed_name, signature.args[2:end])...)
        return join_parts("function", describe_name(signature.args[1]), arguments, result_type === nothing ? "-" : describe_type(result_type), describe_block(args[2]))
    end
    reject()
end

function describe_typed_name(expression)
    check(Meta.isexpr(expression, :(::), 2) && expression.args[1] isa Symbol)
    return join_parts(expression.args[1], describe_type(expression.args[2]))
end

function describe_type(type)
    type isa Symbol && return (check(!(type in (:Vector, :Ptr, :nothing, :Cvoid))); describe_name(type))
    check(Meta.isexpr(type, :curly, 2) && type.args[1] in (:Vector, :Ptr))
    check(type.args[1] === :Vector || type.args[2] === :UInt8)
    return string(type.args[1], "{", describe_type(type.args[2]), "}")
end

# `x ? y : z` is an `if` without blocks in the tree of Julia.
describe_block(block) = (check(Meta.isexpr(block, :block)); join_parts("block", map(describe_statement, get_parts(block))...))

function describe_statement(statement)
    check(statement isa Expr)
    (; head, args) = statement
    if head === :(=)
        check(args[1] isa Symbol || Meta.isexpr(args[1], :., 2) || Meta.isexpr(args[1], :ref, 2))
        return join_parts("=", describe_value(args[1]), describe_value(args[2]))
    elseif head in (:if, :elseif)
        condition = Meta.isexpr(args[1], :block) && head === :elseif ? only(get_parts(args[1])) : args[1]
        other = length(args) == 2 ? "(block)" : Meta.isexpr(args[3], :elseif) ? join_parts("block", describe_statement(args[3])) : describe_block(args[3])
        return join_parts("if", describe_value(condition), describe_block(args[2]), other)
    elseif head === :while
        return join_parts("while", describe_value(args[1]), describe_block(args[2]))
    elseif head === :for
        check(Meta.isexpr(args[1], :(=), 2) && args[1].args[1] isa Symbol)
        values = args[1].args[2]
        is_range = Meta.isexpr(values, :call, 3) && values.args[1] === :(:)
        return join_parts("for", args[1].args[1], is_range ? join_parts(":", map(describe_value, values.args[2:3])...) : describe_value(values), describe_block(args[2]))
    elseif head === :return
        return args[1] === nothing ? "(return)" : join_parts("return", describe_value(args[1]))
    elseif head in (:break, :continue)
        return join_parts(head)
    end
    check(head === :call)
    return describe_value(statement)
end

const OPERATORS = [:+, :-, :*, :<, :>, :<=, :>=, :(==), :!=, :!, :&, :|, :<<, :>>>]

function describe_value(value)
    value isa Union{Int,Bool,String} && return repr(value)
    value isa Symbol && return (check(Base.isidentifier(value) && !(value in (:end, :begin))); string(value))
    check(value isa Expr)
    (; head, args) = value
    if head in (:&&, :||)
        return join_parts(head, map(describe_value, args)...)
    elseif head === :.
        check(length(args) == 2 && args[2] isa QuoteNode && args[2].value isa Symbol && Base.isidentifier(args[2].value))
        return join_parts(".", describe_value(args[1]), args[2].value)
    elseif head === :ref
        length(args) == 1 && return join_parts("empty", describe_type(args[1]))
        check(length(args) == 2)
        return join_parts("index", describe_value(args[1]), describe_value(args[2]))
    elseif head === :vect
        check(!isempty(args))
        return join_parts("array", map(describe_value, args)...)
    end
    check(head === :call && args[1] isa Symbol)
    args[1] === :ccall && return describe_c_call(args)
    values = map(describe_value, args[2:end])
    # The language has `a + b + c` as `(a + b) + c`.
    args[1] in (:+, :*) && length(values) > 2 && return foldl((left, right) -> join_parts(args[1], left, right), values)
    check(args[1] in OPERATORS || Base.isidentifier(args[1]) && !(args[1] in (:Bool, :Vector, :Ptr, :nothing, :Cvoid, :begin, :end)))
    check(args[1] !== :+ || length(values) == 2)                 # the language has no `+x`
    return join_parts(args[1], values...)
end

function describe_c_call(args)
    check(length(args) >= 4 && Meta.isexpr(args[2], :tuple, 2) && args[2].args[1] isa QuoteNode && args[2].args[2] isa Symbol)
    check(args[2].args[1].value isa Symbol && Meta.isexpr(args[4], :tuple))
    return join_parts("ccall", args[2].args[1].value, args[2].args[2], args[3] === :Cvoid ? "Cvoid" : describe_type(args[3]), join_parts(map(describe_type, args[4].args)...),
                      map(describe_value, args[5:end])...)
end

end

"The definitions of a text as the compiler reads them, or `nothing` when it rejects the text."
function describe_definitions(text::String)
    names = Compiler.make_names()
    reading = Compiler.read_definitions(text, names)
    isempty(reading.error_lines) || return nothing
    return [describe_node(names, definition.tree) for definition in reading.definitions]
end

function describe_node(names, node)
    (; kind, children) = node
    name = kind in (Compiler.NODE_INTEGER, Compiler.NODE_BOOL) || node.name == 0 ? "" : names.texts[node.name]
    parts = [describe_node(names, child) for child in children]
    join_parts = JuliaReader.join_parts
    kind == Compiler.NODE_STRUCT && return join_parts("struct", name, parts...)
    kind == Compiler.NODE_MUTABLE_STRUCT && return join_parts("mutable", name, parts...)
    kind == Compiler.NODE_CONSTANT && return join_parts("const", name, parts...)
    kind == Compiler.NODE_FUNCTION && return join_parts("function", name, parts...)
    kind == Compiler.NODE_FUNCTION_NAME && return join_parts("function", name)
    kind == Compiler.NODE_LIST && return join_parts(parts...)
    kind == Compiler.NODE_NONE && return "-"
    kind == Compiler.NODE_TYPED_NAME && return join_parts(name, parts...)
    kind == Compiler.NODE_BLOCK && return join_parts("block", parts...)
    kind == Compiler.NODE_ASSIGNMENT && return join_parts("=", parts...)
    kind == Compiler.NODE_IF && return join_parts("if", parts...)
    kind == Compiler.NODE_RETURN && return join_parts("return", parts...)
    kind == Compiler.NODE_INTEGER && return repr(node.name)
    kind == Compiler.NODE_BOOL && return repr(node.name == 1)
    kind == Compiler.NODE_TEXT && return repr(name)
    kind == Compiler.NODE_NAME && return name
    kind == Compiler.NODE_CALL && return join_parts(name, parts...)
    kind == Compiler.NODE_FIELD && return join_parts(".", parts..., name)
    kind == Compiler.NODE_ARRAY && return join_parts("array", parts...)
    kind == Compiler.NODE_EMPTY_ARRAY && return join_parts("empty", parts...)
    kind == Compiler.NODE_INDEX && return join_parts("index", parts...)
    kind == Compiler.NODE_WHILE && return join_parts("while", parts...)
    kind == Compiler.NODE_FOR && return join_parts("for", name, parts...)
    kind == Compiler.NODE_BREAK && return "(break)"
    kind == Compiler.NODE_CONTINUE && return "(continue)"
    kind == Compiler.NODE_C_CALL && return join_parts("ccall", name, parts...)
    error("a tree holds a node of kind $kind")
end
