# Writes definitions as a text. Only the tree and its notes decide how the text looks, so the same definition always has the same
# text. The reader makes the same tree and the same notes of it again.

const LINE_LIMIT = 100                       # only a comment, or a text or a name without a place for a new line, is longer
const COMMENT_COLUMN = 46                    # a comment behind a shorter line starts here
const LAST_ALIGNED_COLUMN = 50               # what starts after more letters goes on at the left, and not below its start

mutable struct Printer
    names::TextTable
    notes::Vector{Note}
    bytes::Vector{UInt8}
    line_start::Int                          # the number of the bytes before the line
    indent::Int                              # the spaces before the statement
    is_flat::Bool                            # whether the code stays in its line
end

# The text of a reading. An empty line is between two definitions, but not between two constants.
function print_definitions(reading::Reading)
    printer = Printer(reading.names, Note[], UInt8[], 0, 0, false)
    if reading.comment != ""
        print_comment_lines!(printer, reading.comment)
        end_line!(printer)
    end
    for index in 1:length(reading.definitions)
        definition = reading.definitions[index]
        printer.notes = definition.notes
        if index > 1
            is_after_constant = reading.definitions[index - 1].tree.kind == NODE_CONSTANT
            if !is_after_constant || definition.tree.kind != NODE_CONSTANT || find_note(printer, definition.tree, NOTE_ABOVE) != ""
                end_line!(printer)
            end
        end
        print_statement!(printer, definition.tree)
    end
    return make_text(printer.bytes)
end

function print_definition(names::TextTable, tree::Node, notes::Vector{Note})
    printer = Printer(names, notes, UInt8[], 0, 0, false)
    print_statement!(printer, tree)
    return make_text(printer.bytes)
end

# The text of a note, or "" when the node has none of this kind.
function find_note(printer::Printer, node::Node, kind::Int)
    for note in printer.notes
        if note.node == node.number && note.kind == kind
            return note.text
        end
    end
    return ""
end

# ---------------------------------------------------------------------------------------------------------------------------- lines

function print!(printer::Printer, text::String)
    append_text!(printer.bytes, text)
end

function print_name!(printer::Printer, name::Int)
    append_text!(printer.bytes, get_printed_name(printer.names, name))
end

# A name or a type as the text has it. A name with the number of a thing is in quotes.
function get_printed_name(names::TextTable, name::Int)::String
    text = get_text(names, name)
    if is_vector_type(names, name)
        return combine_texts(["Vector{", get_printed_name(names, get_element_type(names, name)), "}"])
    elseif find_thing_number(text) != 0
        return combine_texts(["var\"", text, "\""])
    end
    return text
end

function print_spaces!(printer::Printer, count::Int)
    for index in 1:count
        append_byte!(printer.bytes, 32)
    end
end

function end_line!(printer::Printer)
    append_byte!(printer.bytes, 10)
    printer.line_start = length(printer.bytes)
end

# The number of the letters in the line. The bytes 128 to 191 continue a letter.
function get_width(printer::Printer)
    width = 0
    for index in (printer.line_start + 1):length(printer.bytes)
        byte = Int(printer.bytes[index])
        if byte < 128 || byte > 191
            width = width + 1
        end
    end
    return width
end

# Remove what was printed after the first `count` bytes, which is in the last line.
function remove_bytes!(printer::Printer, count::Int)
    while length(printer.bytes) > count
        pop!(printer.bytes)
    end
end

function print_comment_lines!(printer::Printer, text::String)
    first = 1
    for index in 1:(ncodeunits(text) + 1)
        if index > ncodeunits(text) || get_byte(text, index) == 10
            print_spaces!(printer, printer.indent)
            print!(printer, "#")
            if index > first
                print!(printer, " ")
                print!(printer, get_text_part(text, first, index - 1))
            end
            end_line!(printer)
            first = index + 1
        end
    end
end

function print_note_lines!(printer::Printer, node::Node, kind::Int)
    text = find_note(printer, node, kind)
    if text != ""
        print_comment_lines!(printer, text)
    end
end

# End the line of a node, with the comment behind it.
function end_node_line!(printer::Printer, node::Node)
    text = find_note(printer, node, NOTE_BEHIND)
    if text != ""
        print!(printer, " ")
        print_spaces!(printer, COMMENT_COLUMN - 1 - get_width(printer))
        print!(printer, "# ")
        print!(printer, text)
    end
    end_line!(printer)
end

# ----------------------------------------------------------------------------------------------------------------------- statements

# Print a definition, a field or a statement.
function print_statement!(printer::Printer, node::Node)
    print_note_lines!(printer, node, NOTE_ABOVE)
    print_spaces!(printer, printer.indent)
    if is_struct(node)
        if node.kind == NODE_MUTABLE_STRUCT
            print!(printer, "mutable ")
        end
        print!(printer, "struct ")
        print_name!(printer, node.name)
        print_body!(printer, node, node)
    elseif node.kind == NODE_FUNCTION
        print_signature!(printer, node)
        print_body!(printer, node, node.children[3])
    elseif node.kind == NODE_IF
        print_branch!(printer, node, "if ")
        print_end!(printer)
    elseif node.kind == NODE_WHILE
        print!(printer, "while ")
        print_value!(printer, node.children[1], false, 0)
        print_body!(printer, node, node.children[2])
    elseif node.kind == NODE_FOR
        print!(printer, "for ")
        print_name!(printer, node.name)
        print!(printer, " in ")
        values = node.children[1]
        print_value!(printer, values, is_operation(values) && get_rank(values.name) < RANK_PIPE, 0)
        print_body!(printer, node, node.children[2])
    else
        print_simple_statement!(printer, node)
        end_node_line!(printer, node)
    end
end

function print_simple_statement!(printer::Printer, node::Node)
    if node.kind == NODE_CONSTANT
        print!(printer, "const ")
        print_name!(printer, node.name)
        print!(printer, " = ")
        print_value!(printer, node.children[1], false, 0)
    elseif node.kind == NODE_ASSIGNMENT
        print_value!(printer, node.children[1], false, 2)
        print!(printer, " =")
        column = get_width(printer) + 1
        if column > LAST_ALIGNED_COLUMN
            column = get_next_column(printer)
        end
        print_next_value!(printer, node.children[2], false, 0, " ", column)
    elseif node.kind == NODE_RETURN
        print!(printer, "return")
        if length(node.children) > 0
            print!(printer, " ")
            print_value!(printer, node.children[1], false, 0)
        end
    elseif node.kind == NODE_FUNCTION_NAME
        print!(printer, "function ")
        print_name!(printer, node.name)
        print!(printer, " end")
    elseif node.kind == NODE_BREAK
        print!(printer, "break")
    elseif node.kind == NODE_CONTINUE
        print!(printer, "continue")
    else
        print_value!(printer, node, false, 0)
    end
end

# Print the rest of a construct after its head. `block` holds its statements, or the fields of a struct.
function print_body!(printer::Printer, node::Node, block::Node)
    end_node_line!(printer, node)
    print_block!(printer, block)
    print_end!(printer)
end

function print_block!(printer::Printer, block::Node)
    printer.indent = printer.indent + 4
    for statement in block.children
        print_statement!(printer, statement)
    end
    print_note_lines!(printer, block, NOTE_LAST)
    printer.indent = printer.indent - 4
end

function print_end!(printer::Printer)
    print_spaces!(printer, printer.indent)
    print!(printer, "end")
    end_line!(printer)
end

function print_signature!(printer::Printer, node::Node)
    print!(printer, "function ")
    print_name!(printer, node.name)
    print!(printer, "(")
    result_type = node.children[2]
    size = 1
    if result_type.kind != NODE_NONE
        size = 3 + ncodeunits(get_printed_name(printer.names, result_type.name))
    end
    print_list!(printer, node.children[1].children, 1, size)
    print!(printer, ")")
    if result_type.kind != NODE_NONE
        print!(printer, "::")
        print_name!(printer, result_type.name)
    end
end

# Print an `if` or an `elseif` up to the `end`.
function print_branch!(printer::Printer, node::Node, keyword::String)
    print!(printer, keyword)
    print_value!(printer, node.children[1], false, 0)
    end_node_line!(printer, node)
    print_block!(printer, node.children[2])
    else_block = node.children[3]
    has_comment = find_note(printer, else_block, NOTE_BEHIND) != "" || find_note(printer, else_block, NOTE_LAST) != ""
    if length(else_block.children) == 0 && !has_comment
        return
    end
    print_spaces!(printer, printer.indent)
    if length(else_block.children) == 1 && else_block.children[1].kind == NODE_IF && !has_comment &&
       find_note(printer, else_block.children[1], NOTE_ABOVE) == ""
        print_branch!(printer, else_block.children[1], "elseif ")
    else
        print!(printer, "else")
        end_node_line!(printer, else_block)
        print_block!(printer, else_block)
    end
end

# ---------------------------------------------------------------------------------------------------------------------- expressions

# Print a value at this place. `rest` letters after it must fit into its last line. A value that does not fit into this line is
# broken into several lines.
function print_value!(printer::Printer, node::Node, is_enclosed::Bool, rest::Int)
    if printer.is_flat
        print_parts!(printer, node, is_enclosed, rest)
    elseif !print_in_line!(printer, node, is_enclosed, rest)
        print_parts!(printer, node, is_enclosed, rest)
    end
end

# Print a value after `space`. When it does not fit into this line, it starts a new one at `column`, if that is another place.
function print_next_value!(printer::Printer, node::Node, is_enclosed::Bool, rest::Int, space::String, column::Int)
    count = length(printer.bytes)
    print!(printer, space)
    if printer.is_flat || get_width(printer) == column
        print_value!(printer, node, is_enclosed, rest)
    elseif !print_in_line!(printer, node, is_enclosed, rest)
        remove_bytes!(printer, count)
        end_line!(printer)
        print_spaces!(printer, column)
        print_value!(printer, node, is_enclosed, rest)
    end
end

# Print a value without a new line. When it does not fit, remove it and return `false`.
function print_in_line!(printer::Printer, node::Node, is_enclosed::Bool, rest::Int)
    count = length(printer.bytes)
    printer.is_flat = true
    print_parts!(printer, node, is_enclosed, rest)
    printer.is_flat = false
    if get_width(printer) + rest <= LINE_LIMIT
        return true
    end
    remove_bytes!(printer, count)
    return false
end

# The number of the letters of a value in one line.
function measure_value!(printer::Printer, node::Node)
    count = length(printer.bytes)
    width = get_width(printer)
    was_flat = printer.is_flat
    printer.is_flat = true
    print_parts!(printer, node, false, 0)
    printer.is_flat = was_flat
    width = get_width(printer) - width
    remove_bytes!(printer, count)
    return width
end

# The spaces before the next lines of a list or of an operation that starts here.
function get_next_column(printer::Printer)
    column = get_width(printer)
    if column > LAST_ALIGNED_COLUMN
        return printer.indent + 8
    end
    return column
end

# Print values with a `,` between them.
function print_list!(printer::Printer, nodes::Vector{Node}, first::Int, rest::Int)
    column = get_next_column(printer)
    for index in first:length(nodes)
        size = 1
        if index == length(nodes)
            size = rest
        end
        if index == first
            print_next_value!(printer, nodes[index], false, size, "", column)
        else
            print!(printer, ",")
            print_next_value!(printer, nodes[index], false, size, " ", column)
        end
    end
end

function print_parts!(printer::Printer, node::Node, is_enclosed::Bool, rest::Int)
    if is_enclosed
        print!(printer, "(")
        print_parts!(printer, node, false, rest + 1)
        print!(printer, ")")
    elseif node.kind == NODE_INTEGER
        digits = find_note(printer, node, NOTE_DIGITS)
        if digits == ""
            append_number!(printer.bytes, node.name)
        else
            print!(printer, digits)
        end
    elseif node.kind == NODE_BOOL
        if node.name == 1
            print!(printer, "true")
        else
            print!(printer, "false")
        end
    elseif node.kind == NODE_TEXT
        print_quoted_text!(printer, get_text(printer.names, node.name))
    elseif node.kind == NODE_FIELD
        name = get_printed_name(printer.names, node.name)
        object = node.children[1]
        print_value!(printer, object, !can_have_suffix(object), rest + 1 + ncodeunits(name))
        print!(printer, ".")
        print!(printer, name)
    elseif node.kind == NODE_INDEX
        # An index in one piece stays in the line of the bracket.
        size = 1
        if length(node.children[2].children) == 0
            size = rest + 2 + measure_value!(printer, node.children[2])
        end
        print_value!(printer, node.children[1], !can_have_suffix(node.children[1]), size)
        print!(printer, "[")
        print_list!(printer, node.children, 2, rest + 1)
        print!(printer, "]")
    elseif node.kind == NODE_ARRAY
        print!(printer, "[")
        print_list!(printer, node.children, 1, rest + 1)
        print!(printer, "]")
    elseif node.kind == NODE_EMPTY_ARRAY
        print_name!(printer, node.children[1].name)
        print!(printer, "[]")
    elseif node.kind == NODE_LIST
        print_type_list!(printer, node.children, rest)
    elseif node.kind == NODE_C_CALL
        print_c_call!(printer, node, rest)
    elseif node.kind == NODE_CALL
        print_call!(printer, node, rest)
    else
        print_name!(printer, node.name)
        if node.kind == NODE_TYPED_NAME
            print!(printer, "::")
            print_name!(printer, node.children[1].name)
        end
    end
end

function print_call!(printer::Printer, node::Node, rest::Int)
    if is_operation(node)
        print_operation!(printer, node, rest)
    elseif node.name == NAME_NOT
        print!(printer, "!")
        print_value!(printer, node.children[1], is_operation(node.children[1]), rest)
    else
        print_name!(printer, node.name)
        print!(printer, "(")
        print_list!(printer, node.children, 1, rest + 1)
        print!(printer, ")")
    end
end

# Print an operator between two values. A new line can start after it, but not after the `:` of a range.
function print_operation!(printer::Printer, node::Node, rest::Int)
    column = get_next_column(printer)
    operator = get_text(printer.names, node.name)
    right = node.children[2]
    if node.name == NAME_COLON
        print_value!(printer, node.children[1], is_operation(node.children[1]), 1)
        print!(printer, ":")
        print_value!(printer, right, is_operation(right), rest)
        return
    end
    print_value!(printer, node.children[1], needs_parentheses(node, node.children[1], true), 1 + ncodeunits(operator))
    print!(printer, " ")
    print!(printer, operator)
    # All values of `a || b || c` are parts of one list.
    while is_operation(right) && right.name == node.name && !needs_parentheses(node, right, false)
        print_next_value!(printer, right.children[1], needs_parentheses(node, right.children[1], true), 1 + ncodeunits(operator), " ", column)
        print!(printer, " ")
        print!(printer, operator)
        right = right.children[2]
    end
    print_next_value!(printer, right, needs_parentheses(node, right, false), rest, " ", column)
end

function print_type_list!(printer::Printer, types::Vector{Node}, rest::Int)
    print!(printer, "(")
    if length(types) == 1
        print_list!(printer, types, 1, rest + 2)
        print!(printer, ",")
    else
        print_list!(printer, types, 1, rest + 1)
    end
    print!(printer, ")")
end

function print_c_call!(printer::Printer, node::Node, rest::Int)
    print!(printer, "ccall(")
    column = get_next_column(printer)
    print!(printer, "(:")
    print_name!(printer, node.name)
    print!(printer, ", ")
    print_name!(printer, node.children[1].name)
    print!(printer, ")")
    for index in 2:length(node.children)
        size = 1
        if index == length(node.children)
            size = rest + 1
        end
        print!(printer, ",")
        print_next_value!(printer, node.children[index], false, size, " ", column)
    end
    print!(printer, ")")
end

# Print a text in quotes, with the signs that `read_quoted_text!` reads. A text that does not fit into its line keeps its line ends.
function print_quoted_text!(printer::Printer, text::String)
    append_byte!(printer.bytes, 34)
    for index in 1:ncodeunits(text)
        byte = get_byte(text, index)
        if byte == 10 && printer.is_flat
            print!(printer, "\\n")
        elseif byte == 10
            end_line!(printer)
        elseif byte == 9
            print!(printer, "\\t")
        elseif byte == 13
            print!(printer, "\\r")
        else
            if byte == 92 || byte == 34 || byte == 36
                append_byte!(printer.bytes, 92)
            end
            append_byte!(printer.bytes, byte)
        end
    end
    append_byte!(printer.bytes, 34)
end

# Whether a node has an operator between two values.
function is_operation(node::Node)
    return node.kind == NODE_CALL && get_rank(node.name) > 0
end

# Whether a field or an index can follow a value without parentheses.
function can_have_suffix(node::Node)
    return node.kind == NODE_NAME || node.kind == NODE_FIELD || node.kind == NODE_INDEX || node.kind == NODE_ARRAY || node.kind == NODE_EMPTY_ARRAY ||
           node.kind == NODE_C_CALL || node.kind == NODE_CALL && !is_operation(node) && node.name != NAME_NOT
end

# Whether a value of an operation is in parentheses. The operators of bits always need them beside another operator, because
# few people know their order.
function needs_parentheses(node::Node, value::Node, is_left::Bool)
    if !is_operation(value)
        return false
    elseif is_bit_operator(node.name) || is_bit_operator(value.name)
        return value.name != node.name || !is_left
    end
    rank = get_rank(node.name)
    value_rank = get_rank(value.name)
    if rank != value_rank
        return value_rank < rank
    end
    return rank == RANK_COMPARISON || is_left == (rank <= RANK_AND)
end

function is_bit_operator(name::Int)
    return name == NAME_AMPERSAND || name == NAME_BAR || name == NAME_SHIFT_LEFT || name == NAME_SHIFT_RIGHT
end
