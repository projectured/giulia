# The tree of a definition. Each node has a kind, a name and its children.

const NODE_NONE = 1                          # a part that is not written
const NODE_STRUCT = 2                        # its fields
const NODE_FUNCTION = 3                      # its arguments as a list, its written result type or none, its block
const NODE_LIST = 4
const NODE_TYPED_NAME = 5                    # the name of a field or of an argument; the child is its type
const NODE_BLOCK = 6
const NODE_ASSIGNMENT = 7                    # what gets the value: a variable, a field or an element; and the value
const NODE_IF = 8                            # the condition, and two blocks
const NODE_RETURN = 9                        # the value, or no child
const NODE_INTEGER = 10                      # `name` is the number itself
const NODE_BOOL = 11                         # `name` is 1 for `true`
const NODE_NAME = 12                         # a variable, a constant or a type; the name of `Vector{Int}` is its whole text
const NODE_CALL = 13                         # the arguments; `name` is a function, a struct, a type or an operator
const NODE_FIELD = 14                        # the object; `name` is the field
const NODE_OTHER = 15                        # not in the language; `name` is the number of a message
const NODE_MUTABLE_STRUCT = 16               # as `NODE_STRUCT`
const NODE_CONSTANT = 17                     # its value, which is an integer, a `Bool` or a text
const NODE_TEXT = 18                         # `name` is the number of the text itself
const NODE_ARRAY = 19                        # the elements, at least one
const NODE_EMPTY_ARRAY = 20                  # the type of its elements
const NODE_INDEX = 21                        # the array, and the index
const NODE_WHILE = 22                        # the condition, and the block
const NODE_FOR = 23                          # the array, or a call of `:` with the first and the last number; and the block
const NODE_BREAK = 24
const NODE_CONTINUE = 25
const NODE_C_CALL = 26                       # the constant with the library, the result type, the types as a list, and the arguments
const NODE_PARAMETERS = 27                   # a name with types in braces, such as `Vector{Int}`; only until the reader checks it
const NODE_FUNCTION_NAME = 28                # a function without a method, as `function wrap end`

# `first`, `last` and `line` say where the node is in the text. `number` counts the nodes from the start of the tree, so that an
# error can name its node without a place in the text. The checker writes `type`, and `target`: the variable of a name, of an
# assignment or of a `for`, the place of a field, or the called slot of a call.
mutable struct Node
    kind::Int
    name::Int
    children::Vector{Node}
    first::Int
    last::Int
    line::Int
    number::Int
    type::Int
    target::Int
end

function make_node(kind::Int, name::Int, children::Vector{Node})
    return Node(kind, name, children, 0, 0, 0, 0, 0, 0)
end

# Number a node and all that is in it, from `number` on. Return the next number.
function number_nodes!(node::Node, number::Int)::Int
    node.number = number
    next = number + 1
    for child in node.children
        next = number_nodes!(child, next)
    end
    return next
end

function is_struct(node::Node)
    return node.kind == NODE_STRUCT || node.kind == NODE_MUTABLE_STRUCT
end

# Whether a `break` in a block ends the loop of this block, and not a loop in it.
function has_break(node::Node)::Bool
    for child in node.children
        if child.kind == NODE_BREAK || child.kind != NODE_FOR && child.kind != NODE_WHILE && has_break(child)
            return true
        end
    end
    return false
end

# Whether a loop has no end but a `return`, an `error` or a `break` in it.
function is_endless(node::Node)
    return node.kind == NODE_WHILE && node.children[1].kind == NODE_BOOL && node.children[1].name == 1 && !has_break(node.children[2])
end

# Whether a block returns a value somewhere.
function has_result(node::Node)::Bool
    if node.kind == NODE_RETURN
        return length(node.children) > 0
    end
    for child in node.children
        if has_result(child)
            return true
        end
    end
    return false
end

# Write a tree as a text, without its places. Equal texts mean equal trees. After the kind of a node come its name with a zero
# byte, its children, and the end of the node.
const NODE_END = 127

function append_tree!(bytes::Vector{UInt8}, names::TextTable, node::Node)
    append_byte!(bytes, node.kind)
    if node.kind == NODE_INTEGER || node.kind == NODE_BOOL
        append_number!(bytes, node.name)
    elseif node.name != 0
        append_text!(bytes, get_text(names, node.name))
    end
    append_byte!(bytes, 0)
    for child in node.children
        append_tree!(bytes, names, child)
    end
    append_byte!(bytes, NODE_END)
end

# Reads a text from its start to its end.
mutable struct TextReader
    text::String
    place::Int
end

function read_tree!(reader::TextReader, names::TextTable)::Node
    kind = get_byte(reader.text, reader.place)
    first = reader.place + 1
    last = first
    while get_byte(reader.text, last) != 0
        last = last + 1
    end
    name = 0
    if kind == NODE_INTEGER || kind == NODE_BOOL
        name = read_integer(reader.text, first, last - 1)
    elseif last > first || kind == NODE_TEXT
        name = get_number!(names, get_text_part(reader.text, first, last - 1))
    end
    node = make_node(kind, name, Node[])
    reader.place = last + 1
    while get_byte(reader.text, reader.place) != NODE_END
        push!(node.children, read_tree!(reader, names))
    end
    reader.place = reader.place + 1
    return node
end

const SMALLEST_INTEGER = -9223372036854775808

# Whether the digits from `first` to `last` give a number that fits into 64 bits. A `-` can be before them.
function is_integer_in_range(text::String, first::Int, last::Int)
    is_negative = get_byte(text, first) == 45
    number = 0
    for index in first:last
        if is_digit(get_byte(text, index))
            digit = get_byte(text, index) - 48
            if number < div(SMALLEST_INTEGER + digit, 10)
                return false
            end
            number = number * 10 - digit
        end
    end
    return is_negative || number != SMALLEST_INTEGER
end

# The number that the digits from `first` to `last` give. A `-` can be before them, and `_` between them.
function read_integer(text::String, first::Int, last::Int)
    number = 0
    for index in first:last
        if is_digit(get_byte(text, index))
            number = number * 10 - (get_byte(text, index) - 48)
        end
    end
    if get_byte(text, first) == 45
        return number
    end
    return 0 - number
end
