# The comments of a text, and the spelling of its numbers. The compiler needs neither of them, so they are no part of the tree: they
# stand beside it, each one with the number of its node.

const NOTE_ABOVE = 1                         # the comment in the lines before a definition, a field or a statement
const NOTE_BEHIND = 2                        # the comment in its line, which is the line of the head when it has a block; or behind `else`
const NOTE_LAST = 3                          # the comment in the last lines of a block or of a struct
const NOTE_DIGITS = 4                        # an integer that is not written in the usual way, such as `1_000`

struct Note
    node::Int
    kind::Int
    text::String                             # the lines of a comment have no `#`; behind code, a comment has one line
end

# Gives each comment to a node. The comments are in the order of the text, and the walk through the tree has the same order.
mutable struct NoteReader
    text::String
    comments::Vector{Token}
    next::Int                                # the first comment that has no node yet
    notes::Vector{Note}
end

# Read the notes of a definition, whose nodes have their numbers. `stop` is the place after its last comment.
function read_definition_notes!(reader::NoteReader, tree::Node, stop::Int)
    reader.notes = Note[]
    read_digits!(reader, tree)
    if reader.next <= length(reader.comments) && reader.comments[reader.next].first < stop
        read_statement_notes!(reader, tree, stop)
    end
    return reader.notes
end

# Take the comment that stands before the first definition with an empty line between them. It belongs to the whole text.
function take_text_comment!(reader::NoteReader, definition::Node)
    for comment in reader.comments
        if comment.first > definition.first
            return ""
        elseif has_empty_line(reader.text, comment.last + 1)
            return take_comments!(reader, comment.last + 1)
        end
    end
    return ""
end

function read_digits!(reader::NoteReader, node::Node)
    if node.kind == NODE_INTEGER
        digits = get_text_part(reader.text, node.first, node.last)
        if digits != make_number_text(node.name)
            push!(reader.notes, Note(node.number, NOTE_DIGITS, digits))
        end
    end
    for child in node.children
        read_digits!(reader, child)
    end
end

# The notes of a definition, a field or a statement. `limit` is the place of the next one, or of the end of the block.
function read_statement_notes!(reader::NoteReader, node::Node, limit::Int)
    if is_struct(node) || node.kind == NODE_FUNCTION || node.kind == NODE_IF || node.kind == NODE_FOR || node.kind == NODE_WHILE
        # A comment behind the `end` belongs to the last block.
        read_construct_notes!(reader, node, find_line_stop(reader, node.last, limit))
    else
        read_head_notes!(reader, node, node.last, limit)
    end
end

# The place after the last comment in the line of some code, whose last byte is at `last`. Without such a comment, it is `last`.
function find_line_stop(reader::NoteReader, last::Int, limit::Int)
    stop = last
    for index in reader.next:length(reader.comments)
        comment = reader.comments[index]
        if comment.first >= stop && comment.first < limit && !has_new_line(reader.text, stop, comment.first)
            stop = comment.last + 1
        end
    end
    return stop
end

# The comments of a construct with an `end`, up to the place `stop`.
function read_construct_notes!(reader::NoteReader, node::Node, stop::Int)
    if is_struct(node)
        read_head_notes!(reader, node, node.first, get_start(node, stop))
        read_block_notes!(reader, node, stop)
    elseif node.kind == NODE_IF
        read_if_notes!(reader, node, stop)
    elseif node.kind == NODE_FUNCTION
        head = node.children[1]
        if node.children[2].kind != NODE_NONE
            head = node.children[2]
        end
        read_head_notes!(reader, node, head.last, get_start(node.children[3], stop))
        read_block_notes!(reader, node.children[3], stop)
    else
        read_head_notes!(reader, node, node.children[1].last, get_start(node.children[2], stop))
        read_block_notes!(reader, node.children[2], stop)
    end
end

function read_if_notes!(reader::NoteReader, node::Node, stop::Int)
    then_block = node.children[2]
    else_block = node.children[3]
    # Without an `else`, the second block starts at the `end`. An `elseif` starts it too, and after an `else` it starts later.
    then_stop = then_block.last
    if length(else_block.children) > 0 && else_block.children[1].kind == NODE_IF && else_block.children[1].first == else_block.first
        then_stop = else_block.first
    elseif length(else_block.children) == 0 && get_text_part(reader.text, else_block.first, else_block.first + 2) == "end"
        then_stop = stop
    end
    read_head_notes!(reader, node, node.children[1].last, get_start(then_block, then_stop))
    read_block_notes!(reader, then_block, then_stop)
    if then_stop == else_block.first
        read_construct_notes!(reader, else_block.children[1], stop)
    elseif then_stop != stop
        add_note!(reader, else_block, NOTE_BEHIND, join_lines(take_comments!(reader, else_block.first)))
        read_block_notes!(reader, else_block, stop)
    end
end

# The place of the first statement of a block, or of its end.
function get_start(block::Node, stop::Int)
    if length(block.children) > 0
        return block.children[1].first
    end
    return stop
end

# The comments before a statement and in it stand above it. Those after the place `last` in the same line stand behind it.
function read_head_notes!(reader::NoteReader, node::Node, last::Int, limit::Int)
    add_note!(reader, node, NOTE_ABOVE, take_comments!(reader, last))
    add_note!(reader, node, NOTE_BEHIND, join_lines(take_comments!(reader, find_line_stop(reader, last, limit))))
end

function read_block_notes!(reader::NoteReader, block::Node, stop::Int)
    for index in 1:length(block.children)
        limit = stop
        if index < length(block.children)
            limit = block.children[index + 1].first
        end
        read_statement_notes!(reader, block.children[index], limit)
    end
    add_note!(reader, block, NOTE_LAST, take_comments!(reader, stop))
end

# A comment without a word is no comment.
function add_note!(reader::NoteReader, node::Node, kind::Int, text::String)
    if text != ""
        push!(reader.notes, Note(node.number, kind, text))
    end
end

# The lines of the comments that start before a place. An empty line between two comments becomes an empty line of the comment.
function take_comments!(reader::NoteReader, stop::Int)
    bytes = UInt8[]
    while reader.next <= length(reader.comments) && reader.comments[reader.next].first < stop
        comment = reader.comments[reader.next]
        append_comment!(bytes, reader.text, comment)
        if has_empty_line(reader.text, comment.last + 1)
            append_line!(bytes, "")
        end
        reader.next = reader.next + 1
    end
    while length(bytes) > 0 && bytes[length(bytes)] == UInt8(10)
        pop!(bytes)
    end
    return make_text(bytes)
end

# Add the lines of a comment, without the spaces around them. A space more at the start of a line after `#` belongs to the comment.
function append_comment!(bytes::Vector{UInt8}, text::String, comment::Token)
    first = comment.first + 1
    last = comment.last
    if first > last || get_byte(text, first) != 61
        if first <= last && get_byte(text, first) == 32
            first = first + 1
        end
        append_line!(bytes, get_text_part(text, first, find_last_letter(text, first, last)))
        return
    end
    first = first + 1
    last = last - 2
    while first <= last + 1
        while first <= last && is_space(get_byte(text, first)) && get_byte(text, first) != 10
            first = first + 1
        end
        line_end = first
        while line_end <= last && get_byte(text, line_end) != 10
            line_end = line_end + 1
        end
        append_line!(bytes, get_text_part(text, first, find_last_letter(text, first, line_end - 1)))
        first = line_end + 1
    end
end

# A comment does not start with an empty line.
function append_line!(bytes::Vector{UInt8}, line::String)
    if line != "" || length(bytes) > 0
        append_text!(bytes, line)
        append_byte!(bytes, 10)
    end
end

function is_space(byte::Int)
    return byte == 32 || byte >= 9 && byte <= 13
end

# The place of the last byte that is no space, or the one before `first`.
function find_last_letter(text::String, first::Int, last::Int)
    place = last
    while place >= first && is_space(get_byte(text, place))
        place = place - 1
    end
    return place
end

function has_new_line(text::String, first::Int, last::Int)
    for place in first:last
        if get_byte(text, place) == 10
            return true
        end
    end
    return false
end

# Whether an empty line is at this place of a text, which is after a comment.
function has_empty_line(text::String, first::Int)
    count = 0
    place = first
    while place <= ncodeunits(text) && is_space(get_byte(text, place))
        if get_byte(text, place) == 10
            count = count + 1
        end
        place = place + 1
    end
    return count > 1
end

# Make one line of the lines of a comment.
function join_lines(text::String)
    bytes = UInt8[]
    for index in 1:ncodeunits(text)
        if get_byte(text, index) == 10
            append_byte!(bytes, 32)
        else
            push!(bytes, codeunit(text, index))
        end
    end
    return make_text(bytes)
end
