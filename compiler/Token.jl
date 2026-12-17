# Cuts a text into tokens. Spaces and comments are between the tokens. A new line is a token, because
# it ends a statement. A text in quotes is one token, with the code that it can hold.

const TOKEN_END_OF_TEXT = 1
const TOKEN_NEW_LINE = 2
const TOKEN_NAME = 3
const TOKEN_KEYWORD = 4
const TOKEN_INTEGER = 5
const TOKEN_OTHER_NUMBER = 6
const TOKEN_TEXT = 7
const TOKEN_SIGN = 8
const TOKEN_DOTTED_SIGN = 9                 # an operator with a dot before it, such as `.+`
const TOKEN_FAULT = 10                      # `name` is the number of a message

# `first` and `last` are the places of its bytes in the text.
struct Token
    kind::Int
    name::Int
    first::Int
    last::Int
    line::Int
end

mutable struct Lexer
    text::String
    names::TextTable
    tokens::Vector{Token}
    comments::Vector{Token}
    place::Int                              # the next byte
    line::Int
end

# Read all tokens and comments of a text. The last token is the end of the text.
function read_tokens(text::String, names::TextTable)
    lexer = Lexer(text, names, Token[], Token[], 1, 1)
    while lexer.place <= ncodeunits(text)
        read_token!(lexer)
    end
    add_token!(lexer, TOKEN_END_OF_TEXT, 0, lexer.place, lexer.line)
    return lexer
end

# Add the token from `first` to the byte before the next one.
function add_token!(lexer::Lexer, kind::Int, name::Int, first::Int, line::Int)
    push!(lexer.tokens, Token(kind, name, first, lexer.place - 1, line))
end

function add_fault!(lexer::Lexer, message::String, first::Int, line::Int)
    add_token!(lexer, TOKEN_FAULT, get_number!(lexer.names, message), first, line)
end

# The byte that is `distance` after the next one.
function peek(lexer::Lexer, distance::Int)
    return peek_byte(lexer.text, lexer.place + distance)
end

function is_digit(byte::Int)
    return byte >= 48 && byte <= 57
end

function is_name_start(byte::Int)
    return byte >= 97 && byte <= 122 || byte >= 65 && byte <= 90 || byte == 95
end

function is_operator_byte(byte::Int)
    return is_byte_in(byte, "+-*/\\^%<>=!&|~?:.\$")
end

function read_token!(lexer::Lexer)
    first = lexer.place
    line = lexer.line
    byte = peek(lexer, 0)
    if byte == 10
        lexer.place = first + 1
        lexer.line = line + 1
        add_token!(lexer, TOKEN_NEW_LINE, 0, first, line)
    elseif byte == 32 || byte >= 9 && byte <= 13
        lexer.place = first + 1
    elseif byte == 35
        read_comment!(lexer)
    elseif is_name_start(byte)
        read_name!(lexer)
    elseif is_digit(byte) || byte == 46 && is_digit(peek(lexer, 1))
        read_number!(lexer)
    elseif byte == 34 || byte == 96
        if skip_quoted!(lexer)
            add_token!(lexer, TOKEN_TEXT, 0, first, line)
        else
            add_fault!(lexer, "this text has no end", first, line)
        end
    elseif byte == 39
        read_single_quote!(lexer)
    elseif is_byte_in(byte, "()[]{},;@")
        lexer.place = first + 1
        add_token!(lexer, TOKEN_SIGN, get_number!(lexer.names, get_text_part(lexer.text, first, first)), first, line)
    elseif is_operator_byte(byte)
        read_operator!(lexer)
    else
        lexer.place = first + 1
        while peek(lexer, 0) >= 128
            lexer.place = lexer.place + 1
        end
        add_fault!(lexer, "a name holds only the letters `a` to `z` and `A` to `Z`, digits, `_` and `!`", first, line)
    end
end

# A comment goes to the end of the line, or from `#=` to its `=#`, also with such comments in it.
function read_comment!(lexer::Lexer)
    first = lexer.place
    line = lexer.line
    if peek(lexer, 1) != 61
        while peek(lexer, 0) != 10 && peek(lexer, 0) != -1
            lexer.place = lexer.place + 1
        end
    else
        depth = 1
        lexer.place = first + 2
        while depth > 0
            if peek(lexer, 0) == -1
                add_fault!(lexer, "this comment has no end", first, line)
                return
            elseif peek(lexer, 0) == 35 && peek(lexer, 1) == 61
                depth = depth + 1
                lexer.place = lexer.place + 2
            elseif peek(lexer, 0) == 61 && peek(lexer, 1) == 35
                depth = depth - 1
                lexer.place = lexer.place + 2
            else
                skip_byte!(lexer)
            end
        end
    end
    push!(lexer.comments, Token(0, 0, first, lexer.place - 1, line))
end

# Go over one byte of a comment or of a quoted text, which can be a new line.
function skip_byte!(lexer::Lexer)
    if peek(lexer, 0) == 10
        lexer.line = lexer.line + 1
    end
    lexer.place = lexer.place + 1
end

# The number of a thing has a `~` before it, then a letter and nine more letters or digits, such as `~k3f9a2m7qd`. A name with a number,
# as in `var"wrap~k3f9a2m7qd"` or `var"~k3f9a2m7qd"`, means this thing. It is one name in the table of the names.
const THING_MARK = 126
const THING_NUMBER_SIZE = 11                # with the `~`
const THING_NAME_FORM = "a name in `var\"…\"` has the number of a thing, as `var\"wrap~k3f9a2m7qd\"`"

# Whether the number of a thing is at this place of a text.
function has_thing_number(text::String, first::Int)
    if peek_byte(text, first) != THING_MARK || peek_byte(text, first + 1) < 97 || peek_byte(text, first + 1) > 122
        return false
    end
    for index in (first + 2):(first + THING_NUMBER_SIZE - 1)
        byte = peek_byte(text, index)
        if !is_digit(byte) && (byte < 97 || byte > 122)
            return false
        end
    end
    return true
end

# The place of the number in a name such as `wrap~k3f9a2m7qd`, or 0 for a name without one.
function find_thing_number(text::String)
    place = ncodeunits(text) - THING_NUMBER_SIZE + 1
    if place > 0 && has_thing_number(text, place)
        return place
    end
    return 0
end

# Whether the bytes from `first` to `last` are a name. A `!` can not be the first one.
function is_name_text(text::String, first::Int, last::Int)
    for index in first:last
        byte = get_byte(text, index)
        if !is_name_start(byte) && (index == first || !is_digit(byte) && byte != 33)
            return false
        end
    end
    return last >= first
end

# A `!` belongs to a name, but not in `a!=b`.
function read_name!(lexer::Lexer)
    first = lexer.place
    while is_name_start(peek(lexer, 0)) || is_digit(peek(lexer, 0)) || peek(lexer, 0) == 33 && peek(lexer, 1) != 61
        lexer.place = lexer.place + 1
    end
    text = get_text_part(lexer.text, first, lexer.place - 1)
    if text == "var" && peek(lexer, 0) == 34
        read_quoted_name!(lexer, first)
        return
    end
    name = get_number!(lexer.names, text)
    if name <= LAST_KEYWORD
        add_token!(lexer, TOKEN_KEYWORD, name, first, lexer.line)
    elseif name == NAME_IN || name == NAME_ISA || name == NAME_WHERE
        add_token!(lexer, TOKEN_SIGN, name, first, lexer.line)
    else
        add_token!(lexer, TOKEN_NAME, name, first, lexer.line)
    end
end

# The name in the quotes after `var`.
function read_quoted_name!(lexer::Lexer, first::Int)
    start = lexer.place + 1
    lexer.place = start
    while peek(lexer, 0) != 34
        if peek(lexer, 0) == 10 || peek(lexer, 0) == -1
            add_fault!(lexer, "this text has no end", first, lexer.line)
            return
        end
        lexer.place = lexer.place + 1
    end
    text = get_text_part(lexer.text, start, lexer.place - 1)
    lexer.place = lexer.place + 1
    place = find_thing_number(text)
    if place == 1 || place > 1 && is_name_text(text, 1, place - 1)
        add_token!(lexer, TOKEN_NAME, get_number!(lexer.names, text), first, lexer.line)
    else
        add_fault!(lexer, THING_NAME_FORM, first, lexer.line)
    end
end

# An integer has digits, and `_` between two digits. Each other number is one token too.
function read_number!(lexer::Lexer)
    first = lexer.place
    kind = TOKEN_INTEGER
    if peek(lexer, 0) == 48 && is_byte_in(peek(lexer, 1), "xbo")
        kind = TOKEN_OTHER_NUMBER
        lexer.place = first + 2
        while is_name_start(peek(lexer, 0)) || is_digit(peek(lexer, 0))
            lexer.place = lexer.place + 1
        end
    else
        skip_digits!(lexer)
        if peek(lexer, 0) == 46 && peek(lexer, 1) != 46
            kind = TOKEN_OTHER_NUMBER
            lexer.place = lexer.place + 1
            skip_digits!(lexer)
        end
        if is_byte_in(peek(lexer, 0), "eEf")
            distance = 1
            if peek(lexer, 1) == 43 || peek(lexer, 1) == 45
                distance = 2
            end
            if is_digit(peek(lexer, distance))
                kind = TOKEN_OTHER_NUMBER
                lexer.place = lexer.place + distance
                skip_digits!(lexer)
            end
        end
    end
    add_token!(lexer, kind, 0, first, lexer.line)
end

function skip_digits!(lexer::Lexer)
    while is_digit(peek(lexer, 0)) || peek(lexer, 0) == 95 && is_digit(peek(lexer, 1))
        lexer.place = lexer.place + 1
    end
end

# Go over a text in quotes. Return whether it has an end. The code in `\$(…)` can hold other texts.
function skip_quoted!(lexer::Lexer)::Bool
    quote_byte = peek(lexer, 0)
    size = 1
    if peek(lexer, 1) == quote_byte && peek(lexer, 2) == quote_byte
        size = 3
    end
    lexer.place = lexer.place + size
    while peek(lexer, 0) != -1
        if peek(lexer, 0) == 92
            lexer.place = lexer.place + 1
            skip_byte!(lexer)
        elseif peek(lexer, 0) == 36 && peek(lexer, 1) == 40
            if !skip_code!(lexer)
                return false
            end
        elseif peek(lexer, 0) == quote_byte && (size == 1 || peek(lexer, 1) == quote_byte && peek(lexer, 2) == quote_byte)
            lexer.place = lexer.place + size
            return true
        else
            skip_byte!(lexer)
        end
    end
    return false
end

function skip_code!(lexer::Lexer)::Bool
    depth = 0
    while peek(lexer, 0) != -1
        byte = peek(lexer, 0)
        if byte == 34 || byte == 96
            if !skip_quoted!(lexer)
                return false
            end
        else
            if byte == 40
                depth = depth + 1
            elseif byte == 41
                depth = depth - 1
            end
            skip_byte!(lexer)
            if byte == 41 && depth == 0
                return true
            end
        end
    end
    return false
end

# A single quote directly after a value is an operator. Another one starts a letter in quotes.
function read_single_quote!(lexer::Lexer)
    first = lexer.place
    if is_after_value(lexer)
        lexer.place = first + 1
        add_token!(lexer, TOKEN_SIGN, NAME_QUOTE_SIGN, first, lexer.line)
        return
    end
    lexer.place = first + 1
    if peek(lexer, 0) == 92
        lexer.place = lexer.place + 2
    elseif peek(lexer, 0) == 39 && peek(lexer, 1) == 39
        lexer.place = lexer.place + 1
    end
    while peek(lexer, 0) != 39
        if peek(lexer, 0) == 10 || peek(lexer, 0) == -1
            add_fault!(lexer, "this letter in quotes has no end", first, lexer.line)
            return
        end
        lexer.place = lexer.place + 1
    end
    lexer.place = lexer.place + 1
    add_token!(lexer, TOKEN_TEXT, 0, first, lexer.line)
end

function is_after_value(lexer::Lexer)
    if length(lexer.tokens) == 0
        return false
    end
    token = lexer.tokens[length(lexer.tokens)]
    if token.last + 1 != lexer.place
        return false
    end
    if token.kind == TOKEN_SIGN
        return token.name == NAME_RIGHT_PARENTHESIS || token.name == NAME_RIGHT_BRACKET || token.name == NAME_RIGHT_BRACE ||
               token.name == NAME_QUOTE_SIGN
    elseif token.kind == TOKEN_KEYWORD
        return token.name == NAME_END || token.name == NAME_TRUE || token.name == NAME_FALSE
    end
    return token.kind == TOKEN_NAME || token.kind == TOKEN_INTEGER || token.kind == TOKEN_OTHER_NUMBER || token.kind == TOKEN_TEXT
end

# The longest operator that starts here. A dot before another operator belongs to it.
function read_operator!(lexer::Lexer)
    first = lexer.place
    kind = TOKEN_SIGN
    if peek(lexer, 0) == 46 && is_operator_byte(peek(lexer, 1)) && !is_byte_in(peek(lexer, 1), ".:?\$")
        kind = TOKEN_DOTTED_SIGN
        lexer.place = first + 1
    end
    start = lexer.place
    size = 1
    while size < 4 && is_operator_byte(peek(lexer, size))
        size = size + 1
    end
    while size > 0
        name = find_number(lexer.names, get_text_part(lexer.text, start, start + size - 1))
        if name >= FIRST_SIGN && name <= LAST_SIGN
            lexer.place = start + size
            add_token!(lexer, kind, name, first, lexer.line)
            return
        end
        size = size - 1
    end
    error("an operator byte is not an operator")
end
