# Makes the tree of each definition from the tokens of a text. The parser knows the syntax of Julia so far that it finds the end
# of each construct that is not in the language. It makes a `NODE_OTHER` for it. A text that is no syntax of Julia
# gives a fault, and the parser then continues at the next definition.

const NOT_IN_LANGUAGE = "this is not in the language"
const IF_GIVES_NO_VALUE = "an `if` is a statement and gives no value"
const OPERATORS_ARE = "the operators are `+`, `-`, `*`, `<`, `>`, `<=`, `>=`, `==`, `!=`, `&&`, `||`, `!`, `&`, `|`, `<<` and `>>>`"
const TOP_LEVEL_HOLDS = "the top level holds only `struct`, `function` and `const`"
const CONSTANT_FORM = "write a constant as `const NAME = value`, where the value is an integer, `true`, `false` or a text"
const LOOP_FORM = "write a loop as `for name in first:last`, as `for name in values`, or with `while`"
const C_CALL_FORM = "write a call of C as `ccall((:name, LIBRARY), Result, (Type,), value)`, where LIBRARY is a constant"
const TEXT_FORM = "a text has the form `\"…\"`, with `\\n`, `\\t`, `\\r`, `\\\\`, `\\\"` and `\\\$` as the only signs that start with `\\`"
const FUNCTION_FORM = "write a function as `function name(argument::Type)`, with an optional `::Type` after it"

mutable struct Parser
    text::String
    names::TextTable
    tokens::Vector{Token}
    place::Int                               # the next token
    parentheses::Int                         # how many are open; in them, a new line is a space
    is_in_brackets::Bool                     # directly in `[…]`, where a space ends a value before an operator such as the one of `[a -b]`
    is_in_question::Bool                     # between `?` and `:`, where `:` is not an operator
    has_fault::Bool                          # after a fault, the parser stands at the end of the text
    fault_place::Int
    fault_line::Int
    fault_message::String
end

function make_parser(text::String, names::TextTable, tokens::Vector{Token})
    return Parser(text, names, tokens, 1, 0, false, false, false, 0, 0, "")
end

# The next token. The end of the text stays the next token.
function get_token(parser::Parser)
    while parser.parentheses > 0 && parser.tokens[parser.place].kind == TOKEN_NEW_LINE
        parser.place = parser.place + 1
    end
    return parser.tokens[parser.place]
end

function take_token!(parser::Parser)
    token = get_token(parser)
    if token.kind == TOKEN_FAULT
        fail!(parser, get_text(parser.names, token.name))
    elseif token.kind != TOKEN_END_OF_TEXT
        parser.place = parser.place + 1
    end
    return token
end

# Only the first fault counts, because the others can follow from it.
function fail!(parser::Parser, message::String)
    token = get_token(parser)
    if !parser.has_fault
        parser.has_fault = true
        parser.fault_place = parser.place
        parser.fault_line = token.line
        parser.fault_message = message
        if token.kind == TOKEN_FAULT
            parser.fault_message = get_text(parser.names, token.name)
        end
    end
    parser.place = length(parser.tokens)
    return make_node(NODE_NONE, 0, Node[])
end

function is_sign(token::Token, name::Int)
    return token.kind == TOKEN_SIGN && token.name == name
end

function is_keyword(token::Token, name::Int)
    return token.kind == TOKEN_KEYWORD && token.name == name
end

# Whether no space is between the next token and the one before it.
function is_adjacent(parser::Parser)
    token = get_token(parser)
    if parser.place == 1 || token.kind == TOKEN_NEW_LINE
        return false
    end
    previous = parser.tokens[parser.place - 1]
    return previous.last + 1 == token.first && previous.kind != TOKEN_NEW_LINE
end

function skip_new_lines!(parser::Parser)
    while parser.tokens[parser.place].kind == TOKEN_NEW_LINE
        parser.place = parser.place + 1
    end
end

# Make the node of the tokens from `start` to the one before the next one.
function finish_node(parser::Parser, start::Token, kind::Int, name::Int, children::Vector{Node})
    last = start.last
    if parser.place > 1 && parser.tokens[parser.place - 1].last > last
        last = parser.tokens[parser.place - 1].last
    end
    return Node(kind, name, children, start.first, last, start.line, 0, 0, 0)
end

function finish_other(parser::Parser, start::Token, message::String)
    return finish_node(parser, start, NODE_OTHER, get_number!(parser.names, message), Node[])
end

# Whether a token ends a statement, so that no value follows.
function is_statement_end(token::Token)
    return token.kind == TOKEN_NEW_LINE || token.kind == TOKEN_END_OF_TEXT || is_sign(token, NAME_SEMICOLON) || is_block_end(token)
end

# Whether a token ends a block of statements.
function is_block_end(token::Token)
    return token.kind == TOKEN_END_OF_TEXT ||
           token.kind == TOKEN_KEYWORD && (token.name == NAME_END || token.name == NAME_ELSE || token.name == NAME_ELSEIF ||
                                           token.name == NAME_CATCH || token.name == NAME_FINALLY)
end

# Whether the next tokens start a construct that ends with its own `end`.
function is_block_start(parser::Parser)
    token = parser.tokens[parser.place]
    if token.kind == TOKEN_NAME && (token.name == NAME_ABSTRACT || token.name == NAME_PRIMITIVE)
        next = parser.tokens[parser.place + 1]
        return next.kind == TOKEN_NAME && next.name == NAME_TYPE
    end
    return token.kind == TOKEN_KEYWORD &&
           (token.name == NAME_BEGIN || token.name == NAME_LET || token.name == NAME_QUOTE || token.name == NAME_FOR ||
            token.name == NAME_WHILE || token.name == NAME_IF || token.name == NAME_TRY || token.name == NAME_FUNCTION ||
            token.name == NAME_MACRO || token.name == NAME_MODULE || token.name == NAME_BAREMODULE ||
            token.name == NAME_STRUCT || token.name == NAME_DO)
end

# Go over a construct to its `end`. In brackets, `end` is the last index, and `for` and `if` belong to a list.
function skip_block!(parser::Parser)
    depth = 0
    brackets = 0
    while !parser.has_fault
        token = parser.tokens[parser.place]
        if brackets == 0 && is_block_start(parser)
            depth = depth + 1
        elseif token.kind == TOKEN_END_OF_TEXT || token.kind == TOKEN_FAULT
            fail!(parser, "an `end` is missing")
        elseif is_sign(token, NAME_LEFT_BRACKET)
            brackets = brackets + 1
        elseif is_sign(token, NAME_RIGHT_BRACKET)
            brackets = brackets - 1
        elseif brackets == 0 && is_keyword(token, NAME_END)
            depth = depth - 1
        end
        if !parser.has_fault
            parser.place = parser.place + 1
        end
        if depth == 0
            return
        end
    end
end

# Go over the rest of a statement, with the brackets and the blocks in it.
function skip_statement!(parser::Parser)
    depth = 0
    while depth > 0 || !is_statement_end(parser.tokens[parser.place])
        token = parser.tokens[parser.place]
        if token.kind == TOKEN_END_OF_TEXT || token.kind == TOKEN_FAULT
            fail!(parser, "a bracket has no end")
            return
        elseif depth == 0 && is_block_start(parser)
            skip_block!(parser)
        else
            depth = depth + get_bracket_step(token)
            if depth < 0
                return
            end
            parser.place = parser.place + 1
        end
    end
end

function get_bracket_step(token::Token)
    if token.kind == TOKEN_SIGN
        if token.name == NAME_LEFT_PARENTHESIS || token.name == NAME_LEFT_BRACKET || token.name == NAME_LEFT_BRACE
            return 1
        elseif token.name == NAME_RIGHT_PARENTHESIS || token.name == NAME_RIGHT_BRACKET || token.name == NAME_RIGHT_BRACE
            return -1
        end
    end
    return 0
end

# Go over the rest of a bracket that is open, and over its end.
function skip_bracket!(parser::Parser)
    depth = 1
    while depth > 0
        token = parser.tokens[parser.place]
        if token.kind == TOKEN_END_OF_TEXT || token.kind == TOKEN_FAULT
            fail!(parser, "a bracket has no end")
            return
        end
        depth = depth + get_bracket_step(token)
        parser.place = parser.place + 1
    end
end

# The statements up to the end of a block, which stays the next token.
function parse_block!(parser::Parser)::Node
    start = get_token(parser)
    statements = Node[]
    while true
        while parser.tokens[parser.place].kind == TOKEN_NEW_LINE || is_sign(parser.tokens[parser.place], NAME_SEMICOLON)
            parser.place = parser.place + 1
        end
        if is_block_end(get_token(parser))
            return finish_node(parser, start, NODE_BLOCK, 0, statements)
        end
        push!(statements, parse_statement!(parser))
        if !is_statement_end(get_token(parser))
            fail!(parser, "a new line or `;` is missing between two statements")
        end
    end
end

# Take the `end` of a construct whose first token is `start`.
function take_end!(parser::Parser, start::Token)
    if is_keyword(get_token(parser), NAME_END)
        take_token!(parser)
    else
        line = make_number_text(start.line)
        fail!(parser, combine_texts(["the `end` of the `", get_text(parser.names, start.name), "` in line ", line, " is missing"]))
    end
end

function parse_statement!(parser::Parser)::Node
    start = get_token(parser)
    if start.kind == TOKEN_KEYWORD
        if start.name == NAME_IF
            return parse_if!(parser)
        elseif start.name == NAME_RETURN
            return parse_return!(parser)
        elseif start.name == NAME_WHILE
            return parse_while!(parser)
        elseif start.name == NAME_FOR
            return parse_for!(parser)
        elseif start.name == NAME_BREAK
            return parse_jump!(parser, NODE_BREAK)
        elseif start.name == NAME_CONTINUE
            return parse_jump!(parser, NODE_CONTINUE)
        elseif is_statement_keyword(start.name)
            skip_statement!(parser)
            return finish_other(parser, start, NOT_IN_LANGUAGE)
        end
    elseif is_block_start(parser)
        skip_block!(parser)
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    elseif start.kind == TOKEN_NAME && start.name == NAME_MUTABLE && is_keyword(parser.tokens[parser.place + 1], NAME_STRUCT)
        take_token!(parser)
        skip_block!(parser)
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    end
    return parse_expression!(parser, true)
end

# A `break` or a `continue`. Julia takes no `else` behind it in the same line.
function parse_jump!(parser::Parser, kind::Int)::Node
    start = take_token!(parser)
    next = get_token(parser)
    if is_keyword(next, NAME_ELSE) || is_keyword(next, NAME_ELSEIF)
        return fail!(parser, combine_texts(["a new line or `;` is missing after `", get_text(parser.names, start.name), "`"]))
    end
    return finish_node(parser, start, kind, 0, Node[])
end

# Whether a keyword starts a statement that has no `end`.
function is_statement_keyword(name::Int)
    return name == NAME_CONST || name == NAME_GLOBAL || name == NAME_LOCAL || name == NAME_IMPORT || name == NAME_USING || name == NAME_EXPORT
end

function parse_return!(parser::Parser)::Node
    start = take_token!(parser)
    values = Node[]
    if !is_statement_end(get_token(parser)) && !is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS)
        push!(values, parse_expression!(parser, true))
    end
    return finish_node(parser, start, NODE_RETURN, 0, values)
end

# An `elseif` is an `if` alone in the other block. Both have one `end`.
function parse_if!(parser::Parser)::Node
    start = get_token(parser)
    node = parse_branch!(parser)
    take_end!(parser, start)
    node.last = parser.tokens[parser.place - 1].last
    return node
end

function parse_branch!(parser::Parser)::Node
    start = take_token!(parser)
    if is_statement_end(get_token(parser))
        fail!(parser, "the condition is missing")
    end
    condition = parse_operation!(parser, RANK_PAIR)
    then_block = parse_body!(parser)
    next = get_token(parser)
    else_block = finish_node(parser, next, NODE_BLOCK, 0, Node[])
    if is_keyword(next, NAME_ELSEIF)
        push!(else_block.children, parse_branch!(parser))
    elseif is_keyword(next, NAME_ELSE)
        take_token!(parser)
        if is_keyword(get_token(parser), NAME_IF)
            fail!(parser, "use `elseif` instead of `else if`")
        end
        else_block = parse_block!(parser)
    end
    return finish_node(parser, start, NODE_IF, 0, [condition, then_block, else_block])
end

# The block after the head of a construct. A bracket in the same line is no start of a statement in Julia.
function parse_body!(parser::Parser)::Node
    if get_bracket_step(get_token(parser)) == 1
        return fail!(parser, "a new line is missing before this bracket")
    end
    return parse_block!(parser)
end

function parse_while!(parser::Parser)::Node
    start = take_token!(parser)
    skip_new_lines!(parser)
    if is_statement_end(get_token(parser))
        fail!(parser, "the condition is missing")
    end
    condition = parse_operation!(parser, RANK_PAIR)
    block = parse_body!(parser)
    take_end!(parser, start)
    return finish_node(parser, start, NODE_WHILE, 0, [condition, block])
end

function parse_for!(parser::Parser)::Node
    start = take_token!(parser)
    place = parser.place
    skip_new_lines!(parser)
    name = take_token!(parser)
    if name.kind == TOKEN_NAME && is_sign(get_token(parser), NAME_IN)
        take_token!(parser)
        skip_new_lines!(parser)
        values = parse_operation!(parser, RANK_PIPE)
        if !is_sign(get_token(parser), NAME_COMMA)
            block = parse_body!(parser)
            take_end!(parser, start)
            return finish_node(parser, start, NODE_FOR, name.name, [values, block])
        end
    end
    if !parser.has_fault
        parser.place = place - 1
        skip_block!(parser)
    end
    return finish_other(parser, start, LOOP_FORM)
end

# An expression, or an assignment. With `has_list`, values with a comma between them are one value.
function parse_expression!(parser::Parser, has_list::Bool)::Node
    start = get_token(parser)
    left = parse_operation!(parser, RANK_PAIR)
    if has_list && is_sign(get_token(parser), NAME_COMMA)
        while is_sign(get_token(parser), NAME_COMMA)
            take_token!(parser)
            if !is_statement_end(get_token(parser)) && !is_sign(get_token(parser), NAME_ASSIGN)
                parse_operation!(parser, RANK_PAIR)
            end
        end
        left = finish_other(parser, start, NOT_IN_LANGUAGE)
    end
    token = get_token(parser)
    if get_rank(token.name) != RANK_ASSIGNMENT || token.kind != TOKEN_SIGN && token.kind != TOKEN_DOTTED_SIGN
        return left
    end
    take_token!(parser)
    skip_new_lines!(parser)
    value = parse_expression!(parser, has_list)
    if token.kind == TOKEN_DOTTED_SIGN || token.name == NAME_TILDE
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    elseif token.name != NAME_ASSIGN
        return finish_other(parser, start, "write the whole assignment, as `x = x + 1`")
    end
    return finish_node(parser, start, NODE_ASSIGNMENT, 0, [left, value])
end

# An operation whose operators have at least the rank `lowest`.
function parse_operation!(parser::Parser, lowest::Int)::Node
    start = get_token(parser)
    left = parse_prefix!(parser)
    is_comparison = false
    while true
        token = get_token(parser)
        rank = get_rank(token.name)
        if rank < lowest || rank == 0 || token.kind != TOKEN_SIGN && token.kind != TOKEN_DOTTED_SIGN
            return left
        elseif parser.is_in_question && token.name == NAME_COLON || is_bracket_space(parser)
            return left
        end
        take_token!(parser)
        if token.name == NAME_COLON && parser.parentheses == 0 && parser.tokens[parser.place].kind == TOKEN_NEW_LINE
            return fail!(parser, "a new line can not be after the `:` of a range")
        end
        skip_new_lines!(parser)
        was_in_question = parser.is_in_question
        parser.is_in_question = was_in_question || rank == RANK_CONDITIONAL
        # These operators take the rest first: `a || b || c` is `a || (b || c)`.
        is_right_first = rank <= RANK_AND || rank == RANK_POWER
        if is_right_first
            right = parse_operation!(parser, rank)
        else
            right = parse_operation!(parser, rank + 1)
        end
        parser.is_in_question = was_in_question
        if rank == RANK_CONDITIONAL
            if !is_sign(get_token(parser), NAME_COLON)
                return fail!(parser, "the `:` of a `?` is missing")
            end
            take_token!(parser)
            skip_new_lines!(parser)
            parse_operation!(parser, RANK_CONDITIONAL)
            left = finish_other(parser, start, IF_GIVES_NO_VALUE)
        elseif token.kind == TOKEN_DOTTED_SIGN || token.name == NAME_SUBTYPE || token.name == NAME_SUPERTYPE || rank == RANK_ARROW
            left = finish_other(parser, start, NOT_IN_LANGUAGE)
        elseif rank == RANK_COMPARISON && is_comparison
            left = finish_other(parser, start, "compare two values at a time")
        else
            left = finish_node(parser, start, NODE_CALL, token.name, [left, right])
        end
        is_comparison = rank == RANK_COMPARISON
    end
end

# Whether the space before an operator ends a value in `[…]`. Julia reads `[a -b]` as two values.
function is_bracket_space(parser::Parser)
    token = parser.tokens[parser.place]
    return parser.is_in_brackets && !is_adjacent(parser) && token.last + 1 == parser.tokens[parser.place + 1].first &&
           parser.tokens[parser.place + 1].kind != TOKEN_NEW_LINE && (is_prefix_operator(token.name) || token.name == NAME_COLON)
end

# A value with the operators before it.
function parse_prefix!(parser::Parser)::Node
    start = get_token(parser)
    if start.kind == TOKEN_DOTTED_SIGN
        take_token!(parser)
        parse_prefix!(parser)
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    elseif start.kind != TOKEN_SIGN || is_bracket_or_other_start(start.name)
        return parse_typed!(parser)
    end
    take_token!(parser)
    next = get_token(parser)
    if start.name == NAME_MINUS || start.name == NAME_PLUS
        if next.kind == TOKEN_INTEGER && is_adjacent(parser) && !is_sign(parser.tokens[parser.place + 1], NAME_POWER)
            take_token!(parser)
            return parse_product!(parser, start, make_integer(parser, start))
        end
    end
    if (start.name == NAME_AND || start.name == NAME_OR) && !parser.has_fault
        return fail!(parser, combine_texts(["a value is missing before `", get_text(parser.names, start.name), "`"]))
    end
    if is_sign(next, NAME_LEFT_PARENTHESIS) && is_adjacent(parser) && start.name != NAME_AMPERSAND
        # `+(a, b)` is a call, and `-(a)` is the operator before a value in parentheses.
        place = parser.place
        arguments = parse_arguments!(parser)
        if length(arguments) != 1 || arguments[1].kind == NODE_OTHER || !is_prefix_operator(start.name)
            return parse_suffixes!(parser, start, finish_node(parser, start, NODE_CALL, start.name, arguments))
        end
        if !parser.has_fault
            parser.place = place
        end
    end
    if !is_prefix_operator(start.name)
        return fail!(parser, combine_texts(["a value is missing before `", get_text(parser.names, start.name), "`"]))
    end
    value = parse_prefix!(parser)
    if start.name == NAME_DECLARE || start.name == NAME_AMPERSAND || start.name == NAME_SUBTYPE || start.name == NAME_SUPERTYPE
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    end
    return finish_node(parser, start, NODE_CALL, start.name, [value])
end

# Whether a sign starts a value by itself, and is not an operator before a value.
function is_bracket_or_other_start(name::Int)
    return name >= NAME_QUOTE_SIGN && name != NAME_WHERE || name == NAME_COLON || name == NAME_DOT || name == NAME_DOTS || name == NAME_ARROW
end

function is_prefix_operator(name::Int)
    return name == NAME_MINUS || name == NAME_PLUS || name == NAME_NOT || name == NAME_TILDE || name == NAME_AMPERSAND ||
           name == NAME_DECLARE || name == NAME_SUBTYPE || name == NAME_SUPERTYPE
end

# A value with a power, a type or the body of a function without a name after it.
function parse_typed!(parser::Parser)::Node
    start = get_token(parser)
    node = parse_suffixes!(parser, start, parse_value!(parser))
    while is_sign(get_token(parser), NAME_DECLARE)
        take_token!(parser)
        skip_new_lines!(parser)
        type = parse_type!(parser)
        if node.kind == NODE_NAME
            node = finish_node(parser, start, NODE_TYPED_NAME, node.name, [type])
        else
            node = finish_other(parser, start, NOT_IN_LANGUAGE)
        end
    end
    if !parser.has_fault && get_bracket_step(parser.tokens[parser.place - 1]) == -1
        node = parse_product!(parser, start, node)
    end
    if is_sign(get_token(parser), NAME_WHERE)
        take_token!(parser)
        parse_suffixes!(parser, get_token(parser), parse_value!(parser))
        node = finish_other(parser, start, NOT_IN_LANGUAGE)
    end
    if is_sign(get_token(parser), NAME_ARROW)
        take_token!(parser)
        skip_new_lines!(parser)
        parse_expression!(parser, false)
        node = finish_other(parser, start, NOT_IN_LANGUAGE)
    end
    return node
end

# What follows a value directly: the arguments of a call, the name of a field, or a bracket.
function parse_suffixes!(parser::Parser, start::Token, value::Node)::Node
    node = value
    while true
        token = get_token(parser)
        if token.kind == TOKEN_KEYWORD && token.name == NAME_DO && node.kind == NODE_CALL
            skip_block!(parser)
            node = finish_other(parser, start, NOT_IN_LANGUAGE)
        elseif !is_adjacent(parser)
            return node
        elseif token.kind == TOKEN_TEXT && node.kind == NODE_NAME
            take_token!(parser)
            node = finish_other(parser, start, NOT_IN_LANGUAGE)
        elseif token.kind != TOKEN_SIGN
            return node
        elseif token.name == NAME_LEFT_PARENTHESIS && node.kind == NODE_NAME && node.name == NAME_CCALL
            node = parse_c_call!(parser, start)
        elseif token.name == NAME_LEFT_PARENTHESIS
            arguments = parse_arguments!(parser)
            if node.kind == NODE_NAME
                node = finish_node(parser, start, NODE_CALL, node.name, arguments)
            else
                node = finish_other(parser, start, NOT_IN_LANGUAGE)
            end
        elseif token.name == NAME_LEFT_BRACKET
            node = parse_index!(parser, start, node)
        elseif token.name == NAME_LEFT_BRACE
            types = Node[]
            if parse_list!(parser, types, NAME_RIGHT_BRACE) && node.kind == NODE_NAME
                node = finish_node(parser, start, NODE_PARAMETERS, node.name, types)
            else
                node = finish_other(parser, start, NOT_IN_LANGUAGE)
            end
        elseif token.name == NAME_QUOTE_SIGN
            take_token!(parser)
            node = finish_other(parser, start, OPERATORS_ARE)
        elseif token.name == NAME_DOT
            node = parse_field!(parser, start, node)
        else
            return node
        end
    end
end

# Read the values in the `[…]` or `{…}` that starts here. Return whether they are a list with a `,` between two values.
function parse_list!(parser::Parser, values::Vector{Node}, end_name::Int)::Bool
    take_token!(parser)
    was_in_question = parser.is_in_question
    was_in_brackets = parser.is_in_brackets
    parentheses = parser.parentheses
    parser.is_in_question = false
    parser.is_in_brackets = true
    parser.parentheses = 0
    is_list = true
    skip_new_lines!(parser)
    while is_list && !is_sign(get_token(parser), end_name)
        push!(values, parse_expression!(parser, false))
        skip_new_lines!(parser)
        if is_sign(get_token(parser), NAME_COMMA)
            take_token!(parser)
            skip_new_lines!(parser)
        else
            is_list = is_sign(get_token(parser), end_name)
        end
    end
    if is_list
        take_token!(parser)
    elseif !parser.has_fault
        skip_bracket!(parser)
    end
    parser.is_in_question = was_in_question
    parser.is_in_brackets = was_in_brackets
    parser.parentheses = parentheses
    return is_list
end

# What follows a value in `[…]`: an index, or nothing after the type of the elements of an empty array.
function parse_index!(parser::Parser, start::Token, object::Node)::Node
    values = Node[]
    is_list = parse_list!(parser, values, NAME_RIGHT_BRACKET)
    if is_list && length(values) == 0 && (object.kind == NODE_NAME || object.kind == NODE_PARAMETERS)
        return finish_node(parser, start, NODE_EMPTY_ARRAY, 0, [object])
    elseif is_list && length(values) == 1
        return finish_node(parser, start, NODE_INDEX, 0, [object, values[1]])
    end
    return finish_other(parser, start, "an array has one index, and `T[]` is an empty array")
end

# A call of C, after its name `ccall`.
function parse_c_call!(parser::Parser, start::Token)::Node
    place = parser.place
    parser.parentheses = parser.parentheses + 1
    was_in_brackets = parser.is_in_brackets
    parser.is_in_brackets = false
    take_token!(parser)
    children = Node[]
    name = parse_c_name!(parser, children)
    if name != 0 && is_sign(get_token(parser), NAME_COMMA)
        take_token!(parser)
        push!(children, parse_type!(parser))
        if is_sign(get_token(parser), NAME_COMMA)
            take_token!(parser)
            push!(children, parse_type_list!(parser))
        end
    end
    is_complete = length(children) == 3 && children[length(children)].kind == NODE_LIST
    while is_complete && is_sign(get_token(parser), NAME_COMMA)
        take_token!(parser)
        if !is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS)
            push!(children, parse_expression!(parser, false))
        end
    end
    is_complete = is_complete && is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS)
    if is_complete
        take_token!(parser)
    elseif !parser.has_fault
        parser.place = place + 1
        skip_bracket!(parser)
    end
    parser.parentheses = parser.parentheses - 1
    parser.is_in_brackets = was_in_brackets
    if is_complete
        return finish_node(parser, start, NODE_C_CALL, name, children)
    end
    return finish_other(parser, start, C_CALL_FORM)
end

# Read `(:name, LIBRARY)`. Return the name of the C function, or 0 when the form is another one.
function parse_c_name!(parser::Parser, children::Vector{Node})
    if !is_sign(get_token(parser), NAME_LEFT_PARENTHESIS)
        return 0
    end
    take_token!(parser)
    if !is_sign(get_token(parser), NAME_COLON)
        return 0
    end
    take_token!(parser)
    name = get_token(parser)
    if name.kind != TOKEN_NAME || !is_adjacent(parser) || find_thing_number(get_text(parser.names, name.name)) != 0
        return 0
    end
    take_token!(parser)
    if !is_sign(get_token(parser), NAME_COMMA)
        return 0
    end
    take_token!(parser)
    library = get_token(parser)
    if library.kind != TOKEN_NAME
        return 0
    end
    take_token!(parser)
    push!(children, finish_node(parser, library, NODE_NAME, library.name, Node[]))
    if is_sign(get_token(parser), NAME_COMMA)
        take_token!(parser)
    end
    if !is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS)
        return 0
    end
    take_token!(parser)
    return name.name
end

function parse_type!(parser::Parser)::Node
    start = get_token(parser)
    return parse_suffixes!(parser, start, parse_value!(parser))
end

# The types in the parentheses that start here, as a list. One type has a `,` after it, because `(Int)` is no list in Julia.
function parse_type_list!(parser::Parser)::Node
    start = get_token(parser)
    types = Node[]
    has_comma = true
    if !is_sign(start, NAME_LEFT_PARENTHESIS)
        return make_node(NODE_NONE, 0, types)
    end
    take_token!(parser)
    while has_comma && !is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS) && !parser.has_fault
        push!(types, parse_type!(parser))
        has_comma = is_sign(get_token(parser), NAME_COMMA)
        if has_comma
            take_token!(parser)
        end
    end
    if !is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS) || length(types) == 1 && !has_comma
        return make_node(NODE_NONE, 0, types)
    end
    take_token!(parser)
    return finish_node(parser, start, NODE_LIST, 0, types)
end

function parse_field!(parser::Parser, start::Token, object::Node)::Node
    take_token!(parser)
    skip_new_lines!(parser)
    token = get_token(parser)
    if token.kind == TOKEN_NAME || token.kind == TOKEN_KEYWORD && token.name != NAME_TRUE && token.name != NAME_FALSE
        take_token!(parser)
        return finish_node(parser, start, NODE_FIELD, token.name, [object])
    elseif is_sign(token, NAME_LEFT_PARENTHESIS)
        parse_arguments!(parser)
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    end
    return fail!(parser, "the name of a field is missing after `.`")
end

# The values in the parentheses that start here.
function parse_arguments!(parser::Parser)::Vector{Node}
    take_token!(parser)
    was_in_question = parser.is_in_question
    was_in_brackets = parser.is_in_brackets
    parser.is_in_question = false
    parser.is_in_brackets = false
    parser.parentheses = parser.parentheses + 1
    arguments = Node[]
    while !is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS) && !parser.has_fault
        start = get_token(parser)
        if is_sign(start, NAME_SEMICOLON)
            return finish_arguments!(parser, start, arguments, was_in_question, was_in_brackets)
        end
        argument = parse_expression!(parser, false)
        if is_sign(get_token(parser), NAME_DOTS)
            take_token!(parser)
            argument = finish_other(parser, start, NOT_IN_LANGUAGE)
        elseif is_keyword(get_token(parser), NAME_FOR)
            return finish_arguments!(parser, start, arguments, was_in_question, was_in_brackets)
        end
        push!(arguments, argument)
        if is_sign(get_token(parser), NAME_COMMA)
            take_token!(parser)
        elseif !is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS) && !is_sign(get_token(parser), NAME_SEMICOLON)
            fail!(parser, "`,` or `)` is missing")
        end
    end
    take_token!(parser)
    parser.parentheses = parser.parentheses - 1
    parser.is_in_question = was_in_question
    parser.is_in_brackets = was_in_brackets
    return arguments
end

# The rest of the arguments is one value that is not in the language.
function finish_arguments!(parser::Parser, start::Token, arguments::Vector{Node}, was_in_question::Bool, was_in_brackets::Bool)
    skip_bracket!(parser)
    push!(arguments, finish_other(parser, start, NOT_IN_LANGUAGE))
    parser.parentheses = parser.parentheses - 1
    parser.is_in_question = was_in_question
    parser.is_in_brackets = was_in_brackets
    return arguments
end

function parse_value!(parser::Parser)::Node
    start = get_token(parser)
    if start.kind == TOKEN_NAME
        take_token!(parser)
        return finish_node(parser, start, NODE_NAME, start.name, Node[])
    elseif start.kind == TOKEN_INTEGER
        take_token!(parser)
        return parse_product!(parser, start, make_integer(parser, start))
    elseif start.kind == TOKEN_OTHER_NUMBER
        take_token!(parser)
        return parse_product!(parser, start, finish_other(parser, start, "each number is a decimal `Int`"))
    elseif start.kind == TOKEN_TEXT
        take_token!(parser)
        if is_adjacent(parser) && get_token(parser).kind == TOKEN_KEYWORD
            return fail!(parser, "a space is missing after this text")
        end
        return parse_product!(parser, start, make_text_node(parser, start))
    elseif start.kind == TOKEN_KEYWORD
        return parse_keyword_value!(parser)
    elseif start.kind == TOKEN_SIGN
        return parse_sign_value!(parser)
    end
    return fail!(parser, "a value is missing")
end

function parse_keyword_value!(parser::Parser)::Node
    start = get_token(parser)
    if start.name == NAME_TRUE || start.name == NAME_FALSE
        take_token!(parser)
        node = finish_node(parser, start, NODE_BOOL, 0, Node[])
        if start.name == NAME_TRUE
            node.name = 1
        end
        return node
    elseif start.name == NAME_RETURN
        parse_return!(parser)
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    elseif start.name == NAME_BREAK || start.name == NAME_CONTINUE
        take_token!(parser)
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    elseif parser.is_in_brackets && (start.name == NAME_END || start.name == NAME_BEGIN)
        take_token!(parser)
        return finish_other(parser, start, "write the index itself, such as `length(values)` for `end`")
    elseif is_block_start(parser) && start.name != NAME_DO
        skip_block!(parser)
        if start.name == NAME_IF
            return finish_other(parser, start, IF_GIVES_NO_VALUE)
        end
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    end
    return fail!(parser, combine_texts(["a value is missing before `", get_text(parser.names, start.name), "`"]))
end

function parse_sign_value!(parser::Parser)::Node
    start = get_token(parser)
    if start.name == NAME_LEFT_PARENTHESIS
        return parse_parentheses!(parser)
    elseif start.name == NAME_LEFT_BRACKET
        values = Node[]
        if !parse_list!(parser, values, NAME_RIGHT_BRACKET)
            return finish_other(parser, start, NOT_IN_LANGUAGE)
        elseif length(values) == 0
            return finish_other(parser, start, "write the type of the elements before `[]`, as `Int[]`")
        end
        return finish_node(parser, start, NODE_ARRAY, 0, values)
    elseif start.name == NAME_LEFT_BRACE
        take_token!(parser)
        skip_bracket!(parser)
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    elseif start.name == NAME_AT
        skip_statement!(parser)
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    elseif start.name == NAME_COLON || start.name == NAME_DOLLAR
        take_token!(parser)
        if is_adjacent(parser) && get_token(parser).kind != TOKEN_KEYWORD
            parse_value!(parser)
            return finish_other(parser, start, NOT_IN_LANGUAGE)
        end
    end
    return fail!(parser, combine_texts(["a value is missing before `", get_text(parser.names, start.name), "`"]))
end

# One value in parentheses is the value itself. The places of the node are those of the value.
function parse_parentheses!(parser::Parser)::Node
    start = take_token!(parser)
    was_in_question = parser.is_in_question
    was_in_brackets = parser.is_in_brackets
    parser.is_in_question = false
    parser.is_in_brackets = false
    parser.parentheses = parser.parentheses + 1
    node = finish_other(parser, start, NOT_IN_LANGUAGE)
    if !is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS) && !is_sign(get_token(parser), NAME_SEMICOLON)
        node = parse_expression!(parser, false)
    end
    if is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS)
        take_token!(parser)
    else
        token = get_token(parser)
        if is_sign(token, NAME_COMMA) || is_sign(token, NAME_SEMICOLON) || is_sign(token, NAME_DOTS) || is_keyword(token, NAME_FOR)
            skip_bracket!(parser)
            node = finish_other(parser, start, NOT_IN_LANGUAGE)
        else
            node = fail!(parser, "`)` is missing")
        end
    end
    parser.parentheses = parser.parentheses - 1
    parser.is_in_question = was_in_question
    parser.is_in_brackets = was_in_brackets
    return node
end

# The integer that ends before the next token. A sign can be before its digits.
function make_integer(parser::Parser, start::Token)
    node = finish_node(parser, start, NODE_INTEGER, 0, Node[])
    if !is_integer_in_range(parser.text, node.first, node.last)
        return finish_other(parser, start, "the number does not fit into 64 bits")
    end
    node.name = read_integer(parser.text, node.first, node.last)
    return node
end

# The text in quotes that a token holds.
function make_text_node(parser::Parser, token::Token)
    bytes = UInt8[]
    if !read_quoted_text!(parser.text, token.first, token.last, bytes)
        return finish_other(parser, token, TEXT_FORM)
    end
    return finish_node(parser, token, NODE_TEXT, get_number!(parser.names, make_text(bytes)), Node[])
end

# Read the text in the quotes from `first` to `last`. Return whether it has a form of the language.
function read_quoted_text!(text::String, first::Int, last::Int, bytes::Vector{UInt8})
    if get_byte(text, first) != 34 || last >= first + 5 && get_byte(text, first + 1) == 34 && get_byte(text, first + 2) == 34
        return false
    end
    place = first + 1
    while place < last
        byte = get_byte(text, place)
        if byte == 92
            place = place + 1
            byte = find_escaped_byte(get_byte(text, place))
            if byte == 0
                return false
            end
        elseif byte == 36 || byte < 32 && byte != 10 && byte != 9 || byte == 127
            return false
        elseif byte >= 128
            size = get_letter_size(text, place, last - 1)
            if size == 0
                return false
            end
            for distance in 1:(size - 1)
                append_byte!(bytes, byte)
                place = place + 1
                byte = get_byte(text, place)
            end
        end
        append_byte!(bytes, byte)
        place = place + 1
    end
    return true
end

# The byte that a letter after a `\` means, or 0.
function find_escaped_byte(letter::Int)
    if letter == 110
        return 10
    elseif letter == 116
        return 9
    elseif letter == 114
        return 13
    elseif letter == 92 || letter == 34 || letter == 36
        return letter
    end
    return 0
end

# The number of bytes of the letter that starts at `place`, or 0 when the bytes are no letter of UTF-8. It is also 0 for the letters
# from U+202A to U+202E and from U+2066 to U+2069, which change the direction of the text. Julia accepts them only in pairs.
function get_letter_size(text::String, place::Int, last::Int)
    byte = get_byte(text, place)
    size = 0
    lowest = 0                               # the first letter that needs this size
    letter = 0
    if byte >= 194 && byte <= 223
        size = 2
        lowest = 128
        letter = byte - 192
    elseif byte >= 224 && byte <= 239
        size = 3
        lowest = 2048
        letter = byte - 224
    elseif byte >= 240 && byte <= 244
        size = 4
        lowest = 65536
        letter = byte - 240
    end
    if size == 0 || place + size - 1 > last
        return 0
    end
    for index in (place + 1):(place + size - 1)
        next = get_byte(text, index)
        if next < 128 || next > 191
            return 0
        end
        letter = letter * 64 + next - 128
    end
    if letter < lowest || letter > 1114111 || letter >= 55296 && letter <= 57343 || letter >= 8234 && letter <= 8238 || letter >= 8294 && letter <= 8297
        return 0
    end
    return size
end

# A value directly after a number, a text or a bracket is a product in Julia, as in `2x`.
function parse_product!(parser::Parser, start::Token, number::Node)::Node
    token = get_token(parser)
    if is_adjacent(parser) && (token.kind == TOKEN_NAME || token.kind == TOKEN_TEXT || is_sign(token, NAME_LEFT_PARENTHESIS))
        parse_typed!(parser)
        return finish_other(parser, start, NOT_IN_LANGUAGE)
    end
    return number
end

# The next definition. Each other construct gives a `NODE_OTHER` that says what to write.
function parse_definition!(parser::Parser)::Node
    start = get_token(parser)
    if is_keyword(start, NAME_FUNCTION)
        return parse_function!(parser)
    elseif is_keyword(start, NAME_STRUCT)
        return parse_struct!(parser, start, NODE_STRUCT)
    elseif start.kind == TOKEN_NAME && start.name == NAME_MUTABLE && is_keyword(parser.tokens[parser.place + 1], NAME_STRUCT)
        take_token!(parser)
        return parse_struct!(parser, start, NODE_MUTABLE_STRUCT)
    elseif is_keyword(start, NAME_CONST)
        return parse_constant!(parser)
    elseif is_block_start(parser)
        skip_block!(parser)
        return finish_other(parser, start, TOP_LEVEL_HOLDS)
    elseif start.kind == TOKEN_TEXT
        return parse_documented!(parser)
    end
    node = parse_statement!(parser)
    if node.kind == NODE_ASSIGNMENT
        target = node.children[1]
        if target.kind == NODE_CALL
            return finish_other(parser, start, "write the function with `function`, `return` and `end`")
        end
    end
    return finish_other(parser, start, TOP_LEVEL_HOLDS)
end

function parse_documented!(parser::Parser)::Node
    start = get_token(parser)
    skip_statement!(parser)
    place = parser.place
    if parser.tokens[place].kind == TOKEN_NEW_LINE
        parser.place = place + 1
        next = parser.tokens[parser.place]
        if next.kind != TOKEN_NEW_LINE && next.kind != TOKEN_END_OF_TEXT
            parse_definition!(parser)
            return finish_other(parser, start, "write the text about a definition as a comment")
        end
        parser.place = place
    end
    return finish_other(parser, start, TOP_LEVEL_HOLDS)
end

function parse_function!(parser::Parser)::Node
    start = take_token!(parser)
    place = parser.place
    skip_new_lines!(parser)
    name = take_token!(parser)
    next = get_token(parser)
    if name.kind == TOKEN_NAME && is_sign(next, NAME_LEFT_PARENTHESIS) && is_adjacent(parser)
        arguments = finish_node(parser, next, NODE_LIST, 0, parse_arguments!(parser))
        result_type = make_node(NODE_NONE, 0, Node[])
        if is_sign(get_token(parser), NAME_DECLARE)
            take_token!(parser)
            skip_new_lines!(parser)
            result_type = parse_type!(parser)
        end
        # A parenthesis in the same line continues the signature in Julia.
        if !is_sign(get_token(parser), NAME_WHERE) && !is_sign(get_token(parser), NAME_LEFT_PARENTHESIS)
            block = parse_block!(parser)
            take_end!(parser, start)
            return finish_node(parser, start, NODE_FUNCTION, name.name, [arguments, result_type, block])
        end
    elseif name.kind == TOKEN_NAME
        skip_new_lines!(parser)
        if is_keyword(get_token(parser), NAME_END)
            take_token!(parser)
            return finish_node(parser, start, NODE_FUNCTION_NAME, name.name, Node[])
        end
    end
    if !parser.has_fault
        parser.place = place - 1
        skip_block!(parser)
    end
    return finish_other(parser, start, FUNCTION_FORM)
end

# `start` is the first token, which can be `mutable`.
function parse_struct!(parser::Parser, start::Token, kind::Int)::Node
    keyword = take_token!(parser)
    place = parser.place
    skip_new_lines!(parser)
    name = take_token!(parser)
    next = get_token(parser)
    if name.kind != TOKEN_NAME || is_sign(next, NAME_LEFT_BRACE) || is_sign(next, NAME_SUBTYPE)
        if !parser.has_fault
            parser.place = place - 1
            skip_block!(parser)
        end
        return finish_other(parser, start, "a struct has a name, without type parameters and without a supertype")
    end
    block = parse_body!(parser)
    take_end!(parser, keyword)
    return finish_node(parser, start, kind, name.name, block.children)
end

function parse_constant!(parser::Parser)::Node
    start = take_token!(parser)
    if is_statement_end(get_token(parser))
        return fail!(parser, CONSTANT_FORM)
    end
    node = parse_expression!(parser, true)
    if node.kind == NODE_ASSIGNMENT
        value = node.children[2]
        if node.children[1].kind == NODE_NAME && (value.kind == NODE_INTEGER || value.kind == NODE_BOOL || value.kind == NODE_TEXT)
            return finish_node(parser, start, NODE_CONSTANT, node.children[1].name, [value])
        end
    end
    return finish_other(parser, start, CONSTANT_FORM)
end
