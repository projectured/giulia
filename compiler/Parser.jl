# Makes the tree of each definition from the tokens of a text. The parser knows the syntax of Julia so far that it finds the end
# of each construct that is not in the language. It makes a `NODE_OTHER` for it. A text that is no syntax of Julia
# gives a fault, and the parser then continues at the next definition.

const NOT_IN_LANGUAGE = "this is not in the language"
const IF_GIVES_NO_VALUE = "an `if` is a statement and gives no value"
const NO_TEXT_VALUES = "the language has no text values"
const OPERATORS_ARE = "the operators are `+`, `-`, `*`, `<` and `==`"
const TOP_LEVEL_HOLDS = "the top level holds only `struct` and `function`"
const FUNCTION_FORM = "write a function as `function name(argument::Type)`, with an optional `::Type` after it"

mutable struct Parser
    text::String
    names::TextTable
    tokens::Vector{Token}
    place::Int                               # the next token
    parentheses::Int                         # how many are open; in them, a new line is a space
    is_in_question::Bool                     # between `?` and `:`, where `:` is not an operator
    has_fault::Bool                          # after a fault, the parser stands at the end of the text
    fault_place::Int
    fault_line::Int
    fault_message::String
end

function make_parser(text::String, names::TextTable, tokens::Vector{Token})
    return Parser(text, names, tokens, 1, 0, false, false, 0, 0, "")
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
        elseif start.name == NAME_FOR || start.name == NAME_WHILE
            skip_block!(parser)
            return finish_other(parser, start, "the language has no loops")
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

# Whether a keyword starts a statement that has no `end`.
function is_statement_keyword(name::Int)
    return name == NAME_BREAK || name == NAME_CONTINUE || name == NAME_CONST || name == NAME_GLOBAL || name == NAME_LOCAL ||
           name == NAME_IMPORT || name == NAME_USING || name == NAME_EXPORT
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
    then_block = parse_block!(parser)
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
        elseif parser.is_in_question && token.name == NAME_COLON
            return left
        end
        take_token!(parser)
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
        elseif rank == RANK_OR || rank == RANK_AND
            left = finish_other(parser, start, "write an `if` in place of `&&` and `||`")
        elseif rank == RANK_COMPARISON && is_comparison
            left = finish_other(parser, start, "compare two values at a time")
        else
            left = finish_node(parser, start, NODE_CALL, token.name, [left, right])
        end
        is_comparison = rank == RANK_COMPARISON
    end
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
    if is_sign(next, NAME_LEFT_PARENTHESIS) && is_adjacent(parser)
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
    if start.name == NAME_DECLARE || start.name == NAME_SUBTYPE || start.name == NAME_SUPERTYPE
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
        type_start = get_token(parser)
        type = parse_suffixes!(parser, type_start, parse_value!(parser))
        if node.kind == NODE_NAME
            node = finish_node(parser, start, NODE_TYPED_NAME, node.name, [type])
        else
            node = finish_other(parser, start, NOT_IN_LANGUAGE)
        end
    end
    if is_sign(parser.tokens[parser.place - 1], NAME_RIGHT_PARENTHESIS) && !parser.has_fault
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
        elseif token.name == NAME_LEFT_PARENTHESIS
            arguments = parse_arguments!(parser)
            if node.kind == NODE_NAME
                node = finish_node(parser, start, NODE_CALL, node.name, arguments)
            else
                node = finish_other(parser, start, NOT_IN_LANGUAGE)
            end
        elseif token.name == NAME_LEFT_BRACKET || token.name == NAME_LEFT_BRACE
            take_token!(parser)
            skip_bracket!(parser)
            node = finish_other(parser, start, NOT_IN_LANGUAGE)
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
    parser.is_in_question = false
    parser.parentheses = parser.parentheses + 1
    arguments = Node[]
    while !is_sign(get_token(parser), NAME_RIGHT_PARENTHESIS) && !parser.has_fault
        start = get_token(parser)
        if is_sign(start, NAME_SEMICOLON)
            return finish_arguments!(parser, start, arguments, was_in_question)
        end
        argument = parse_expression!(parser, false)
        if is_sign(get_token(parser), NAME_DOTS)
            take_token!(parser)
            argument = finish_other(parser, start, NOT_IN_LANGUAGE)
        elseif is_keyword(get_token(parser), NAME_FOR)
            return finish_arguments!(parser, start, arguments, was_in_question)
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
    return arguments
end

# The rest of the arguments is one value that is not in the language.
function finish_arguments!(parser::Parser, start::Token, arguments::Vector{Node}, was_in_question::Bool)
    skip_bracket!(parser)
    push!(arguments, finish_other(parser, start, NOT_IN_LANGUAGE))
    parser.parentheses = parser.parentheses - 1
    parser.is_in_question = was_in_question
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
        return finish_other(parser, start, NO_TEXT_VALUES)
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
    elseif start.name == NAME_LEFT_BRACKET || start.name == NAME_LEFT_BRACE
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
    parser.is_in_question = false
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

# A value directly after a number or after a `)` is a product in Julia, as in `2x`.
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
        return parse_struct!(parser)
    elseif is_block_start(parser)
        skip_block!(parser)
        return finish_other(parser, start, TOP_LEVEL_HOLDS)
    elseif start.kind == TOKEN_NAME && start.name == NAME_MUTABLE && is_keyword(parser.tokens[parser.place + 1], NAME_STRUCT)
        skip_statement!(parser)
        return finish_other(parser, start, "a struct can not be mutable")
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
            type_start = get_token(parser)
            result_type = parse_suffixes!(parser, type_start, parse_value!(parser))
        end
        # A parenthesis in the same line continues the signature in Julia.
        if !is_sign(get_token(parser), NAME_WHERE) && !is_sign(get_token(parser), NAME_LEFT_PARENTHESIS)
            block = parse_block!(parser)
            take_end!(parser, start)
            return finish_node(parser, start, NODE_FUNCTION, name.name, [arguments, result_type, block])
        end
    end
    if !parser.has_fault
        parser.place = place - 1
        skip_block!(parser)
    end
    return finish_other(parser, start, FUNCTION_FORM)
end

function parse_struct!(parser::Parser)::Node
    start = take_token!(parser)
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
    block = parse_block!(parser)
    take_end!(parser, start)
    return finish_node(parser, start, NODE_STRUCT, name.name, block.children)
end
