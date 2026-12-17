# Makes definitions from a text. After the parser, the reader checks what one definition shows alone: the rules of the language,
# the names, and the paths through a function. What depends on other definitions is the work of the checker.

mutable struct Definition
    slot::Int                                # the number of `State`, of `LIMIT` or of `wrap(Int)`
    tree::Node
    line::Int                                # the first line of its text
    first::Int                               # the bytes of its text, with its comments
    last::Int
    notes::Vector{Note}                      # its comments, and the spelling of its numbers
end

const TYPES_ARE = "a type is `Int`, `UInt8`, `Int32`, `UInt32`, `UInt64`, `Bool`, `String`, `Ptr{UInt8}`, the name of a struct, or `Vector{T}`"

# The result of `read_definitions`. The definitions hold only when there is no error.
mutable struct Reading
    text::String
    names::TextTable
    comment::String                          # the one of the whole text: it stands first, with an empty line after it
    definitions::Vector{Definition}
    error_lines::Vector{Int}                 # they grow
    error_messages::Vector{String}
end

# A variable has a value on each path to a place when it is assigned there.
mutable struct PathReader
    reading::Reading
    variables::Vector{Int}                   # the names of the arguments and of each variable
    gives_value::Bool                        # whether each path through the function returns a value
    loops::Int                               # how many loops are around a statement
end

function read_definitions(text::String, names::TextTable)
    reading = Reading(text, names, "", Definition[], Int[], String[])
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
            push!(reading.definitions, Definition(0, node, start.line, start.first, parser.tokens[parser.place - 1].last, Note[]))
        end
    end
    if length(reading.definitions) == 0 && length(reading.error_lines) == 0
        add_error!(reading, 1, "the text holds no definition")
    elseif !has_fault && length(reading.definitions) > 0
        add_comments!(reading, lexer.comments)
    end
    find_slots!(reading)
    if length(reading.error_lines) == 0
        read_notes!(reading, lexer.comments)
    end
    return reading
end

# Give the nodes their numbers, and each definition its notes.
function read_notes!(reading::Reading, comments::Vector{Token})
    reader = NoteReader(reading.text, comments, 1, Note[])
    reading.comment = take_text_comment!(reader, reading.definitions[1].tree)
    for definition in reading.definitions
        number_nodes!(definition.tree, 1)
        definition.notes = read_definition_notes!(reader, definition.tree, definition.last + 1)
    end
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
        is_start = token.kind == TOKEN_KEYWORD && (token.name == NAME_FUNCTION || token.name == NAME_STRUCT || token.name == NAME_CONST) ||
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
    return !has_new_line(text, definition.last + 1, comment.first - 1)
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

# The number of the place of a definition in a program: `State` for a struct, `LIMIT` for a constant, `wrap(Int)` for a function.
function find_slot(names::TextTable, tree::Node)
    if tree.kind != NODE_FUNCTION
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

# Whether a type has no definition in a program, and no type in it.
function is_plain_type(type::Int)
    return type >= FIRST_TYPE && type <= LAST_PLAIN_TYPE
end

function is_number_type(type::Int)
    return type >= FIRST_TYPE && type <= LAST_NUMBER_TYPE
end

function is_vector_type(names::TextTable, type::Int)
    return starts_with(get_text(names, type), "Vector{")
end

function get_vector_type(names::TextTable, element_type::Int)
    return get_number!(names, combine_texts(["Vector{", get_text(names, element_type), "}"]))
end

# The type between the braces of `Vector{Int}`.
function get_element_type(names::TextTable, type::Int)
    text = get_text(names, type)
    return get_number!(names, get_text_part(text, 8, ncodeunits(text) - 1))
end

function check_definition!(reading::Reading, node::Node)
    if node.kind == NODE_OTHER
        add_code_error!(reading, node, get_text(reading.names, node.name))
        return
    end
    check_name!(reading, node.name, node.line)
    name = get_text(reading.names, node.name)
    if node.name >= FIRST_TYPE && node.name <= LAST_TYPE
        add_error!(reading, node.line, combine_texts([name, " is a type of the language"]))
    elseif node.name >= FIRST_FUNCTION && node.name <= LAST_FUNCTION && node.name != NAME_CCALL
        add_error!(reading, node.line, combine_texts([name, " is a function of the language"]))
    elseif node.kind == NODE_CONSTANT && is_julia_name(name)
        add_error!(reading, node.line, combine_texts(["a constant can not have the name ", name, ", because Julia uses it"]))
    elseif node.kind == NODE_FUNCTION_NAME
        check_function_name!(reading, node)
    end
    if is_struct(node)
        check_typed_names!(reading, node.children, "field")
    elseif node.kind == NODE_FUNCTION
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

# A variable belongs to one definition, so it is no thing.
function check_variable_name!(reading::Reading, name::Int, line::Int)
    text = get_text(reading.names, name)
    if find_thing_number(text) != 0
        add_error!(reading, line, combine_texts(["`", text, "` is the name of a thing, so it can not be a variable"]))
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
    # A type in braces becomes one name, which is the same for each way to write it.
    if node.kind == NODE_PARAMETERS && length(node.children) == 1
        parameter = node.children[1]
        if node.name == NAME_VECTOR
            check_type!(reading, parameter)
            node.name = get_vector_type(reading.names, parameter.name)
            node.kind = NODE_NAME
            node.children = Node[]
            return
        elseif node.name == NAME_PTR && parameter.kind == NODE_NAME && parameter.name == NAME_UINT8
            node.name = NAME_POINTER
            node.kind = NODE_NAME
            node.children = Node[]
            return
        end
    end
    if node.kind == NODE_NAME && (node.name < NAME_VECTOR || node.name > LAST_TYPE)
        check_name!(reading, node.name, node.line)
    else
        add_code_error!(reading, node, TYPES_ARE)
        node.kind = NODE_NAME
        node.name = NAME_INT
        node.children = Node[]
    end
end

function check_function_name!(reading::Reading, node::Node)
    name = get_text(reading.names, node.name)
    if is_julia_name(name)
        add_error!(reading, node.line, combine_texts(["a function can not have the name ", name, ", because Julia uses it"]))
    end
end

function check_function_definition!(reading::Reading, node::Node)
    check_function_name!(reading, node)
    arguments = node.children[1].children
    check_typed_names!(reading, arguments, "argument")
    reader = PathReader(reading, Int[], has_result(node.children[3]), 0)
    assigned = Bool[]
    for argument in arguments
        # An argument that is no name with a type has no name, and it gave an error already.
        if argument.name != 0
            check_variable_name!(reading, argument.name, argument.line)
        end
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
        reader.gives_value = true
        check_inner_type!(reader, result_type)
    end
    if check_block!(reader, block, assigned) && reader.gives_value
        add_error!(reading, node.line, combine_texts(["a path through ", get_text(reading.names, node.name), " ends without `return`"]))
    end
end

# Check a type that Julia reads inside a function, where a variable with its name hides it.
function check_inner_type!(reader::PathReader, node::Node)
    check_type!(reader.reading, node)
    names = reader.reading.names
    type = node.name
    while is_vector_type(names, type)
        type = get_element_type(names, type)
        check_not_variable!(reader, NAME_VECTOR, node)
    end
    if type == NAME_POINTER
        check_not_variable!(reader, NAME_PTR, node)
        type = NAME_UINT8
    end
    check_not_variable!(reader, type, node)
end

function check_not_variable!(reader::PathReader, name::Int, node::Node)
    if has_number(reader.variables, name)
        add_error!(reader.reading, node.line, combine_texts([get_text(reader.reading.names, name), " is a variable here"]))
    end
end

function collect_variables!(variables::Vector{Int}, node::Node)
    if node.kind == NODE_ASSIGNMENT && node.children[1].kind == NODE_NAME
        if !has_number(variables, node.children[1].name)
            push!(variables, node.children[1].name)
        end
    elseif node.kind == NODE_FOR && !has_number(variables, node.name)
        push!(variables, node.name)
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
            add_code_error!(reader.reading, statement, "this can never run, because no path before it continues")
            return false
        end
        can_continue = check_statement!(reader, statement, assigned)
    end
    return can_continue
end

function check_statement!(reader::PathReader, node::Node, assigned::Vector{Bool})::Bool
    if node.kind == NODE_ASSIGNMENT
        check_assignment_paths!(reader, node, assigned)
    elseif node.kind == NODE_RETURN
        if length(node.children) > 0
            check_expression!(reader, node.children[1], assigned)
        elseif reader.gives_value
            add_error!(reader.reading, node.line, "`return` needs a value, because another path gives one")
        end
        return false
    elseif node.kind == NODE_IF
        return check_if!(reader, node, assigned)
    elseif node.kind == NODE_FOR || node.kind == NODE_WHILE
        check_loop!(reader, node, assigned)
        return !is_endless(node)
    elseif node.kind == NODE_BREAK || node.kind == NODE_CONTINUE
        if reader.loops == 0
            add_code_error!(reader.reading, node, "no loop is around this statement")
        end
        return false
    elseif node.kind == NODE_C_CALL
        check_expression!(reader, node, assigned)
    elseif node.kind == NODE_CALL && (node.name < FIRST_SIGN || node.name > LAST_SIGN)
        check_call!(reader, node, assigned)
        return node.name != NAME_ERROR
    elseif node.kind == NODE_OTHER
        add_code_error!(reader.reading, node, get_text(reader.reading.names, node.name))
    elseif node.kind == NODE_TYPED_NAME
        add_code_error!(reader.reading, node, NOT_IN_LANGUAGE)
    else
        add_code_error!(reader.reading, node, "nothing uses this value; write `return` before it, or give it to a variable")
    end
    return true
end

function check_assignment_paths!(reader::PathReader, node::Node, assigned::Vector{Bool})
    target = node.children[1]
    if target.kind == NODE_NAME
        check_expression!(reader, node.children[2], assigned)
        check_name!(reader.reading, target.name, target.line)
        check_variable_name!(reader.reading, target.name, target.line)
        assigned[find_variable(reader, target.name)] = true
    elseif target.kind == NODE_FIELD || target.kind == NODE_INDEX
        check_expression!(reader, target, assigned)
        check_expression!(reader, node.children[2], assigned)
    else
        add_code_error!(reader.reading, node, "only a variable, a field or an element can get a value, as `name = value`")
    end
end

# A loop can end before its first pass. So after it, only the variables that had a value before it have one on each path. The variable
# of a `for` is a new one in each pass, and it hides another one with its name.
function check_loop!(reader::PathReader, node::Node, assigned::Vector{Bool})
    body_assigned = copy(assigned)
    if node.kind == NODE_WHILE
        check_expression!(reader, node.children[1], assigned)
    else
        check_name!(reader.reading, node.name, node.line)
        check_variable_name!(reader.reading, node.name, node.line)
        values = node.children[1]
        if values.kind == NODE_CALL && values.name == NAME_COLON && length(values.children) == 2
            check_expression!(reader, values.children[1], assigned)
            check_expression!(reader, values.children[2], assigned)
        else
            check_expression!(reader, values, assigned)
        end
        body_assigned[find_variable(reader, node.name)] = true
    end
    reader.loops = reader.loops + 1
    check_block!(reader, node.children[2], body_assigned)
    reader.loops = reader.loops - 1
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
        # A name that is no variable can be a constant, and only the checker knows the constants.
        variable = find_variable(reader, node.name)
        if variable != 0 && !assigned[variable]
            name = get_text(reader.reading.names, node.name)
            add_error!(reader.reading, node.line, combine_texts(["a path reads ", name, " before it has a value"]))
        end
    elseif node.kind == NODE_FIELD
        check_expression!(reader, node.children[1], assigned)
        check_name!(reader.reading, node.name, node.line)
    elseif node.kind == NODE_INDEX || node.kind == NODE_ARRAY
        for value in node.children
            check_expression!(reader, value, assigned)
        end
    elseif node.kind == NODE_EMPTY_ARRAY
        check_inner_type!(reader, node.children[1])
    elseif node.kind == NODE_CALL
        check_call!(reader, node, assigned)
        if node.name == NAME_PUSH || node.name == NAME_ERROR
            add_code_error!(reader.reading, node, "this call gives no value")
        end
    elseif node.kind == NODE_C_CALL
        check_c_call!(reader, node, assigned)
    elseif node.kind == NODE_OTHER
        add_code_error!(reader.reading, node, get_text(reader.reading.names, node.name))
    elseif node.kind == NODE_ASSIGNMENT
        add_code_error!(reader.reading, node, "an assignment is a statement and gives no value")
    elseif node.kind != NODE_INTEGER && node.kind != NODE_BOOL && node.kind != NODE_TEXT
        add_code_error!(reader.reading, node, NOT_IN_LANGUAGE)
    end
end

function check_call!(reader::PathReader, node::Node, assigned::Vector{Bool})
    for argument in node.children
        check_expression!(reader, argument, assigned)
    end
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
    elseif node.name == NAME_NOT
        if count != 1
            add_code_error!(reader.reading, node, "`!` needs one value")
        end
    elseif is_operator(node.name)
        if node.name == NAME_MINUS && count == 1
            add_code_error!(reader.reading, node, "write `0 - value`")
        elseif count != 2
            add_code_error!(reader.reading, node, combine_texts(["`", name, "` needs two values"]))
        end
    elseif node.name >= FIRST_SIGN && node.name <= LAST_SIGN
        add_code_error!(reader.reading, node, OPERATORS_ARE)
    else
        check_called_name!(reader, node, name)
    end
end

# Whether a sign is an operator between two values in the language.
function is_operator(name::Int)
    return name == NAME_PLUS || name == NAME_MINUS || name == NAME_TIMES || name >= NAME_LESS && name <= NAME_NOT_EQUAL || name == NAME_AND ||
           name == NAME_OR || name == NAME_AMPERSAND || name == NAME_BAR || name == NAME_SHIFT_LEFT || name == NAME_SHIFT_RIGHT
end

function check_called_name!(reader::PathReader, node::Node, name::String)
    check_name!(reader.reading, node.name, node.line)
    if find_variable(reader, node.name) != 0
        add_code_error!(reader.reading, node, combine_texts([name, " is a variable here, so it can not be called"]))
    end
    count = get_argument_count(node.name)
    if count != 0 && count != length(node.children)
        add_code_error!(reader.reading, node, combine_texts(["`", name, "` needs ", make_number_text(count), " values"]))
    elseif node.name == NAME_STRING && count == 1
        value = node.children[1]
        if value.kind != NODE_CALL || value.name != NAME_COPY
            add_code_error!(reader.reading, node, "write `String(copy(bytes))`, because `String(bytes)` empties the array in Julia")
        end
    elseif node.name == NAME_BOOL || node.name >= NAME_POINTER && node.name <= LAST_TYPE
        add_code_error!(reader.reading, node, NOT_IN_LANGUAGE)
    end
end

# The number of values that a function or a type of the language needs, or 0 for each other name.
function get_argument_count(name::Int)
    if is_number_type(name) || name == NAME_STRING || name == NAME_LENGTH || name == NAME_POP || name == NAME_COPY || name == NAME_NCODEUNITS ||
       name == NAME_ERROR
        return 1
    elseif name >= FIRST_FUNCTION && name < LAST_FUNCTION
        return 2
    end
    return 0
end

function check_c_call!(reader::PathReader, node::Node, assigned::Vector{Bool})
    library = node.children[1]
    check_name!(reader.reading, library.name, library.line)
    check_not_variable!(reader, library.name, library)
    result_type = node.children[2]
    if result_type.kind == NODE_NAME && result_type.name == NAME_CVOID
        check_not_variable!(reader, NAME_CVOID, result_type)
    else
        check_inner_type!(reader, result_type)
        if !is_c_type(result_type.name)
            add_code_error!(reader.reading, result_type, C_TYPES_ARE)
        end
    end
    types = node.children[3].children
    for type in types
        check_inner_type!(reader, type)
        if !is_c_type(type.name)
            add_code_error!(reader.reading, type, C_TYPES_ARE)
        end
    end
    if length(node.children) - 3 != length(types)
        add_code_error!(reader.reading, node, "the number of values is not the number of types")
    end
    for index in 4:length(node.children)
        check_expression!(reader, node.children[index], assigned)
    end
end

const C_TYPES_ARE = "C takes and gives only numbers, `Bool` and `Ptr{UInt8}`; a text or an array goes as `Ptr{UInt8}`"

function is_c_type(type::Int)
    return is_number_type(type) || type == NAME_BOOL || type == NAME_POINTER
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
