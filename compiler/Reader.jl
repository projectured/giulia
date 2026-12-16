# Makes definitions from a text. After the parser, the reader checks what one definition shows alone: the rules of the language,
# the names, and the paths through a function. What depends on other definitions is the work of the checker.

mutable struct Definition
    slot::Int                                # the number of `State` or of `wrap(Int)`
    tree::Node
    line::Int                                # the first line of its text
    first::Int                               # the bytes of its text, with its comments
    last::Int
end

# The result of `read_definitions`. The definitions hold only when there is no error.
mutable struct Reading
    text::String
    names::TextTable
    definitions::Vector{Definition}
    error_lines::Vector{Int}                 # they grow
    error_messages::Vector{String}
end

# A variable has a value on each path to a place when it is assigned there.
mutable struct PathReader
    reading::Reading
    variables::Vector{Int}                   # the names of the arguments and of each variable
end

function read_definitions(text::String, names::TextTable)
    reading = Reading(text, names, Definition[], Int[], String[])
    lexer = read_tokens(text, names)
    parser = make_parser(text, names, lexer.tokens)
    has_fault = false
    while skip_to_definition!(parser)
        place = parser.place
        start = parser.tokens[place]
        node = parse_definition!(parser)
        token = get_token(parser)
        if !parser.has_fault && token.kind != TOKEN_NEW_LINE && token.kind != TOKEN_END_OF_TEXT && !is_sign(token, NAME_SEMICOLON)
            fail!(parser, "a new line or `;` is missing after a definition")
        end
        if parser.has_fault
            add_error!(reading, parser.fault_line, parser.fault_message)
            continue_after_fault!(parser, place)
            has_fault = true
        else
            check_definition!(reading, node)
            push!(reading.definitions, Definition(0, node, start.line, start.first, parser.tokens[parser.place - 1].last))
        end
    end
    if length(reading.definitions) == 0 && length(reading.error_lines) == 0
        add_error!(reading, 1, "the text holds no definition")
    elseif !has_fault && length(reading.definitions) > 0
        add_comments!(reading, lexer.comments)
    end
    find_slots!(reading)
    return reading
end

# Insert the error after those of the lines before it.
function add_error!(reading::Reading, line::Int, message::String)
    push!(reading.error_lines, line)
    push!(reading.error_messages, message)
    place = length(reading.error_lines)
    while place > 1 && reading.error_lines[place - 1] > line
        reading.error_lines[place] = reading.error_lines[place - 1]
        reading.error_messages[place] = reading.error_messages[place - 1]
        place = place - 1
    end
    reading.error_lines[place] = line
    reading.error_messages[place] = message
end

# An error with the first line of the code that it is about.
function add_code_error!(reading::Reading, node::Node, message::String)
    code = get_first_line(reading.text, node.first, node.last)
    add_error!(reading, node.line, combine_texts(["`", code, "`: ", message]))
end

# The first line of a part of a text, or its first 40 letters. The bytes 128 to 191 continue a letter.
function get_first_line(text::String, first::Int, last::Int)
    count = 0
    place = first
    while place <= last && get_byte(text, place) != 10
        byte = get_byte(text, place)
        if byte < 128 || byte > 191
            count = count + 1
            if count > 40
                return combine_texts([get_text_part(text, first, place - 1), "…"])
            end
        end
        place = place + 1
    end
    return get_text_part(text, first, place - 1)
end

# Go to the next definition. Return whether there is one.
function skip_to_definition!(parser::Parser)
    while parser.tokens[parser.place].kind == TOKEN_NEW_LINE || is_sign(parser.tokens[parser.place], NAME_SEMICOLON)
        parser.place = parser.place + 1
    end
    return parser.tokens[parser.place].kind != TOKEN_END_OF_TEXT
end

# After a fault, the next definition is the first one whose keyword starts a line without a space before it.
function continue_after_fault!(parser::Parser, place::Int)
    parser.has_fault = false
    parser.parentheses = 0
    parser.is_in_question = false
    parser.place = place + 1
    while parser.tokens[parser.place].kind != TOKEN_END_OF_TEXT
        token = parser.tokens[parser.place]
        is_start = token.kind == TOKEN_KEYWORD && (token.name == NAME_FUNCTION || token.name == NAME_STRUCT) ||
                   token.kind == TOKEN_NAME && token.name == NAME_MUTABLE
        if is_start && parser.tokens[parser.place - 1].kind == TOKEN_NEW_LINE && parser.tokens[parser.place - 1].last + 1 == token.first
            return
        end
        parser.place = parser.place + 1
    end
end

# A comment before the end of the line belongs to the definition before it, and each other comment to the definition after it.
function add_comments!(reading::Reading, comments::Vector{Token})
    index = 1                                # the first definition that ends after the comment
    for comment in comments
        while index <= length(reading.definitions) && reading.definitions[index].last < comment.first
            index = index + 1
        end
        is_inside = index <= length(reading.definitions) && reading.definitions[index].first < comment.first
        if !is_inside
            if index > 1 && is_on_line(reading.text, reading.definitions[index - 1], comment)
                reading.definitions[index - 1].last = comment.last
            elseif index > length(reading.definitions)
                add_error!(reading, comment.line, "no definition is below this comment; write a comment above its definition")
                return
            elseif comment.first < reading.definitions[index].first
                reading.definitions[index].first = comment.first
                reading.definitions[index].line = comment.line
                # The other comments before this definition are inside its text now.
            end
        end
    end
end

# Whether no new line is between the end of a definition and a comment. A comment in between can hold one.
function is_on_line(text::String, definition::Definition, comment::Token)
    for place in (definition.last + 1):(comment.first - 1)
        if get_byte(text, place) == 10
            return false
        end
    end
    return true
end

function find_slots!(reading::Reading)
    for definition in reading.definitions
        if definition.tree.kind != NODE_OTHER
            definition.slot = find_slot(reading.names, definition.tree)
        end
    end
    slots = make_text_table()
    count = 0
    for definition in reading.definitions
        if definition.slot != 0
            slot = get_text(reading.names, definition.slot)
            count = count + 1
            if get_number!(slots, slot) != count
                add_error!(reading, definition.tree.line, combine_texts(["the text defines ", slot, " two times"]))
                count = count - 1
            end
        end
    end
end

# The number of the place of a definition in a program: `State` for a struct, `wrap(Int)` for a function.
function find_slot(names::TextTable, tree::Node)
    if tree.kind == NODE_STRUCT
        return tree.name
    end
    types = Int[]
    for argument in tree.children[1].children
        push!(types, argument.children[1].name)
    end
    return get_slot!(names, tree.name, types)
end

function get_slot!(names::TextTable, name::Int, types::Vector{Int})
    bytes = UInt8[]
    append_text!(bytes, get_text(names, name))
    append_byte!(bytes, 40)
    for index in 1:length(types)
        if index > 1
            append_text!(bytes, ", ")
        end
        append_text!(bytes, get_text(names, types[index]))
    end
    append_byte!(bytes, 41)
    return get_number!(names, make_text(bytes))
end

function is_builtin_type(name::Int)
    return name == NAME_INT || name == NAME_BOOL
end

function check_definition!(reading::Reading, node::Node)
    if node.kind == NODE_OTHER
        add_code_error!(reading, node, get_text(reading.names, node.name))
    elseif node.kind == NODE_STRUCT
        check_name!(reading, node.name, node.line)
        if is_builtin_type(node.name)
            add_error!(reading, node.line, combine_texts([get_text(reading.names, node.name), " is a type of the language"]))
        end
        check_typed_names!(reading, node.children, "field")
    else
        check_function_definition!(reading, node)
    end
end

# Whether a name has the same meaning in Julia.
function check_name!(reading::Reading, name::Int, line::Int)
    text = get_text(reading.names, name)
    is_name = false
    for index in 1:ncodeunits(text)
        if get_byte(text, index) != 95
            is_name = true
        end
    end
    if !is_name || text == "ccall" || text == "cglobal"
        add_error!(reading, line, combine_texts(["`", text, "` can not be a name"]))
    end
end

function check_typed_names!(reading::Reading, nodes::Vector{Node}, role::String)
    for index in 1:length(nodes)
        node = nodes[index]
        if node.kind != NODE_TYPED_NAME
            add_code_error!(reading, node, combine_texts(["write each ", role, " as `name::Type`"]))
            # The other checks then see a name with a type.
            nodes[index] = Node(NODE_TYPED_NAME, 0, [make_node(NODE_NAME, NAME_INT, Node[])], node.first, node.last, node.line, 0, 0, 0)
        else
            check_name!(reading, node.name, node.line)
            for other in 1:(index - 1)
                if nodes[other].name == node.name
                    name = get_text(reading.names, node.name)
                    add_error!(reading, node.line, combine_texts(["there are two ", role, "s with the name ", name]))
                end
            end
            check_type!(reading, node.children[1])
        end
    end
end

function check_type!(reading::Reading, node::Node)
    if node.kind == NODE_NAME
        check_name!(reading, node.name, node.line)
    else
        add_code_error!(reading, node, "a type is `Int`, `Bool` or the name of a struct")
        node.kind = NODE_NAME
        node.name = NAME_INT
    end
end

function check_function_definition!(reading::Reading, node::Node)
    name = get_text(reading.names, node.name)
    check_name!(reading, node.name, node.line)
    if is_julia_name(name)
        add_error!(reading, node.line, combine_texts(["a function can not have the name ", name, ", because Julia uses it"]))
    end
    arguments = node.children[1].children
    check_typed_names!(reading, arguments, "argument")
    reader = PathReader(reading, Int[])
    assigned = Bool[]
    for argument in arguments
        push!(reader.variables, argument.name)
        push!(assigned, true)
    end
    block = node.children[3]
    collect_variables!(reader.variables, block)
    while length(assigned) < length(reader.variables)
        push!(assigned, false)
    end
    result_type = node.children[2]
    if result_type.kind != NODE_NONE
        check_type!(reading, result_type)
        # Julia reads the result type inside the function, so a variable with its name hides it.
        if has_number(reader.variables, result_type.name)
            add_error!(reading, result_type.line, combine_texts([get_text(reading.names, result_type.name), " is a variable here"]))
        end
    end
    if check_block!(reader, block, assigned)
        add_error!(reading, node.line, combine_texts(["a path through ", name, " ends without `return`"]))
    end
end

function collect_variables!(variables::Vector{Int}, node::Node)
    if node.kind == NODE_ASSIGNMENT && node.children[1].kind == NODE_NAME
        if !has_number(variables, node.children[1].name)
            push!(variables, node.children[1].name)
        end
    end
    for child in node.children
        collect_variables!(variables, child)
    end
end

# Check the statements of a block. `assigned` says which variables have a value on each path to the block, and after it, on each
# path to its end. Return whether a path reaches the end of the block.
function check_block!(reader::PathReader, block::Node, assigned::Vector{Bool})::Bool
    can_continue = true
    for statement in block.children
        if !can_continue
            add_code_error!(reader.reading, statement, "this can never run, because each path before it returns")
            return false
        end
        can_continue = check_statement!(reader, statement, assigned)
    end
    return can_continue
end

function check_statement!(reader::PathReader, node::Node, assigned::Vector{Bool})::Bool
    if node.kind == NODE_ASSIGNMENT
        variable = node.children[1]
        if variable.kind != NODE_NAME
            add_code_error!(reader.reading, node, "only a variable can get a value, as `name = value`")
        else
            check_expression!(reader, node.children[2], assigned)
            check_name!(reader.reading, variable.name, variable.line)
            assigned[find_variable(reader, variable.name)] = true
        end
    elseif node.kind == NODE_RETURN
        if length(node.children) == 0
            add_error!(reader.reading, node.line, "`return` needs a value")
        else
            check_expression!(reader, node.children[1], assigned)
        end
        return false
    elseif node.kind == NODE_IF
        return check_if!(reader, node, assigned)
    elseif node.kind == NODE_OTHER
        add_code_error!(reader.reading, node, get_text(reader.reading.names, node.name))
    elseif node.kind == NODE_TYPED_NAME
        add_code_error!(reader.reading, node, NOT_IN_LANGUAGE)
    else
        add_code_error!(reader.reading, node, "nothing uses this value; write `return` before it, or give it to a variable")
    end
    return true
end

function check_if!(reader::PathReader, node::Node, assigned::Vector{Bool})::Bool
    check_expression!(reader, node.children[1], assigned)
    then_assigned = copy(assigned)
    else_assigned = copy(assigned)
    then_continues = check_block!(reader, node.children[2], then_assigned)
    else_continues = check_block!(reader, node.children[3], else_assigned)
    for index in 1:length(assigned)
        assigned[index] = (then_assigned[index] || !then_continues) && (else_assigned[index] || !else_continues)
    end
    return then_continues || else_continues
end

# The place of a name in `variables`, or 0.
function find_variable(reader::PathReader, name::Int)
    for index in 1:length(reader.variables)
        if reader.variables[index] == name
            return index
        end
    end
    return 0
end

function check_expression!(reader::PathReader, node::Node, assigned::Vector{Bool})
    if node.kind == NODE_NAME
        check_name!(reader.reading, node.name, node.line)
        variable = find_variable(reader, node.name)
        if variable == 0
            add_error!(reader.reading, node.line, combine_texts(["there is no variable ", get_text(reader.reading.names, node.name)]))
        elseif !assigned[variable]
            name = get_text(reader.reading.names, node.name)
            add_error!(reader.reading, node.line, combine_texts(["a path reads ", name, " before it has a value"]))
        end
    elseif node.kind == NODE_FIELD
        check_expression!(reader, node.children[1], assigned)
        check_name!(reader.reading, node.name, node.line)
    elseif node.kind == NODE_CALL
        for argument in node.children
            check_expression!(reader, argument, assigned)
        end
        check_call_name!(reader, node)
    elseif node.kind == NODE_OTHER
        add_code_error!(reader.reading, node, get_text(reader.reading.names, node.name))
    elseif node.kind == NODE_ASSIGNMENT
        add_code_error!(reader.reading, node, "an assignment is a statement and gives no value")
    elseif node.kind != NODE_INTEGER && node.kind != NODE_BOOL
        add_code_error!(reader.reading, node, NOT_IN_LANGUAGE)
    end
end

function check_call_name!(reader::PathReader, node::Node)
    count = length(node.children)
    name = get_text(reader.reading.names, node.name)
    if node.name == NAME_PLUS || node.name == NAME_TIMES
        if count < 2
            add_code_error!(reader.reading, node, combine_texts(["`", name, "` needs two values"]))
        end
        # Julia computes `+(a, b, c)` as `(a + b) + c`.
        while length(node.children) > 2
            join_first_values!(node)
        end
    elseif node.name == NAME_MINUS || node.name == NAME_LESS || node.name == NAME_EQUAL
        if node.name == NAME_MINUS && count == 1
            add_code_error!(reader.reading, node, "write `0 - value`")
        elseif count != 2
            add_code_error!(reader.reading, node, combine_texts(["`", name, "` needs two values"]))
        end
    elseif node.name >= FIRST_SIGN && node.name <= LAST_SIGN
        add_code_error!(reader.reading, node, OPERATORS_ARE)
    else
        check_name!(reader.reading, node.name, node.line)
        if find_variable(reader, node.name) != 0
            add_code_error!(reader.reading, node, combine_texts([name, " is a variable here, so it can not be called"]))
        end
    end
end

# Make one value of the first two values of an operation.
function join_first_values!(node::Node)
    first = Node(NODE_CALL, node.name, [node.children[1], node.children[2]], node.first, node.last, node.line, 0, 0, 0)
    values = [first]
    for index in 3:length(node.children)
        push!(values, node.children[index])
    end
    node.children = values
end
