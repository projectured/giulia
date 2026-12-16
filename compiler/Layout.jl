# The fields of a struct, and its type in LLVM. A function that uses a struct reads its layout.
#
# A value of a struct that can not change is its fields. A value of a struct that can change is the address of its fields, and so a
# text and an array are addresses too.

mutable struct Layout
    error_nodes::Vector{Int}                 # the numbers of the nodes with an error
    error_messages::Vector{String}
    obstacle::Int                            # the first struct in it that has an error or an obstacle, or 0
    is_mutable::Bool
    field_names::Vector{Int}
    field_types::Vector{Int}
    fields_type::String                      # the type of LLVM for the fields
    has_data::Bool                           # whether a value has any byte
end

function make_layout(is_mutable::Bool)
    return Layout(Int[], String[], 0, is_mutable, Int[], Int[], "", is_mutable)
end

function is_layout_valid(layout::Layout)
    return length(layout.error_nodes) == 0 && layout.obstacle == 0
end

# The type of LLVM for a value.
function get_layout_type(layout::Layout)
    if layout.is_mutable
        return "ptr"
    end
    return layout.fields_type
end

# The layout of the struct with a name, as a text, or "" when there is none.
function compute_layout(program::Program, name::Int)
    tree = ask_tree(program, name)
    if !is_struct(tree)
        return ""
    end
    layout = make_layout(tree.kind == NODE_MUTABLE_STRUCT)
    if holds_itself(program, tree, name)
        add_layout_error!(layout, tree, combine_texts([get_text(program.names, name), " holds itself"]))
    else
        types = String[]
        for field in tree.children
            push!(layout.field_names, field.name)
            push!(layout.field_types, field.children[1].name)
            push!(types, add_field_type!(program, layout, field, field.children[1].name))
        end
        layout.fields_type = combine_texts(["{ ", join_texts(types, ", "), " }"])
    end
    return write_layout(program, layout)
end

# Find the type of LLVM for a field. A field that is an address needs only the name of its struct, and not its layout.
function add_field_type!(program::Program, layout::Layout, field::Node, type::Int)
    if is_plain_type(type)
        layout.has_data = true
        return get_plain_llvm_type(type)
    end
    is_address = is_vector_type(program.names, type)
    struct_name = find_named_struct(program.names, type)
    if struct_name != 0
        tree = ask_tree(program, struct_name)
        if !is_struct(tree)
            add_layout_error!(layout, field, combine_texts(["there is no type ", get_text(program.names, struct_name)]))
            return ""
        end
        is_address = is_address || tree.kind == NODE_MUTABLE_STRUCT
    end
    if is_address
        layout.has_data = true
        return "ptr"
    end
    field_layout = ask_layout(program, type)
    layout.has_data = layout.has_data || field_layout.has_data
    if layout.obstacle == 0 && !is_layout_valid(field_layout)
        layout.obstacle = type
    end
    return field_layout.fields_type
end

# The struct that a type names, alone or as the element of an array, or 0.
function find_named_struct(names::TextTable, type::Int)
    name = type
    while is_vector_type(names, name)
        name = get_element_type(names, name)
    end
    if is_plain_type(name)
        return 0
    end
    return name
end

function add_layout_error!(layout::Layout, node::Node, message::String)
    push!(layout.error_nodes, node.number)
    push!(layout.error_messages, message)
end

function get_plain_llvm_type(type::Int)
    if type == NAME_INT || type == NAME_UINT64
        return "i64"
    elseif type == NAME_INT32 || type == NAME_UINT32
        return "i32"
    elseif type == NAME_UINT8
        return "i8"
    elseif type == NAME_BOOL
        return "i1"
    end
    return "ptr"
end

# Whether no value of a struct can exist in Julia. A struct can hold an array of itself, because this array can be empty. It can not
# do so through another struct, because Julia needs each of the two before the other one.
function holds_itself(program::Program, tree::Node, name::Int)
    visited = Int[]
    for field in tree.children
        struct_name = find_named_struct(program.names, field.children[1].name)
        if field.children[1].name == name
            return true
        elseif struct_name != 0 && struct_name != name && reaches_struct(program, struct_name, name, visited)
            return true
        end
    end
    return false
end

function reaches_struct(program::Program, from::Int, name::Int, visited::Vector{Int})::Bool
    if has_number(visited, from)
        return false
    end
    push!(visited, from)
    tree = ask_tree(program, from)
    if is_struct(tree)
        for field in tree.children
            struct_name = find_named_struct(program.names, field.children[1].name)
            if struct_name == name || struct_name != 0 && reaches_struct(program, struct_name, name, visited)
                return true
            end
        end
    end
    return false
end

function write_layout(program::Program, layout::Layout)
    bytes = UInt8[]
    append_errors!(bytes, layout.error_nodes, layout.error_messages)
    append_name_field!(bytes, program, layout.obstacle)
    append_flag!(bytes, layout.is_mutable)
    append_field!(bytes, layout.fields_type)
    append_flag!(bytes, layout.has_data)
    append_number_field!(bytes, length(layout.field_names))
    for index in 1:length(layout.field_names)
        append_name_field!(bytes, program, layout.field_names[index])
        append_name_field!(bytes, program, layout.field_types[index])
    end
    return make_text(bytes)
end

function append_flag!(bytes::Vector{UInt8}, flag::Bool)
    append_number_field!(bytes, Int(flag))
end

function append_errors!(bytes::Vector{UInt8}, nodes::Vector{Int}, messages::Vector{String})
    append_number_field!(bytes, length(nodes))
    for index in 1:length(nodes)
        append_number_field!(bytes, nodes[index])
        append_field!(bytes, messages[index])
    end
end

function read_errors!(reader::TextReader, nodes::Vector{Int}, messages::Vector{String})
    count = read_number_field!(reader)
    for index in 1:count
        push!(nodes, read_number_field!(reader))
        push!(messages, read_field!(reader))
    end
end

# The number 0 is no name, and its text is empty.
function append_name_field!(bytes::Vector{UInt8}, program::Program, name::Int)
    if name == 0
        append_field!(bytes, "")
    else
        append_field!(bytes, get_text(program.names, name))
    end
end

function read_name_field!(reader::TextReader, program::Program)
    text = read_field!(reader)
    if text == ""
        return 0
    end
    return get_number!(program.names, text)
end

# Whether a program has a struct with a name.
function has_layout(program::Program, name::Int)
    return ask(program, ASK_LAYOUT, name) != ""
end

# The layout of a struct that exists.
function ask_layout(program::Program, name::Int)
    reader = TextReader(ask(program, ASK_LAYOUT, name), 1)
    layout = make_layout(false)
    read_errors!(reader, layout.error_nodes, layout.error_messages)
    layout.obstacle = read_name_field!(reader, program)
    layout.is_mutable = read_number_field!(reader) == 1
    layout.fields_type = read_field!(reader)
    layout.has_data = read_number_field!(reader) == 1
    count = read_number_field!(reader)
    for index in 1:count
        push!(layout.field_names, read_name_field!(reader, program))
        push!(layout.field_types, read_name_field!(reader, program))
    end
    return layout
end

# The type of LLVM for a type that exists.
function ask_llvm_type(program::Program, type::Int)
    if is_plain_type(type)
        return get_plain_llvm_type(type)
    elseif is_vector_type(program.names, type)
        return "ptr"
    end
    return get_layout_type(ask_layout(program, type))
end

# Whether a value of a type has any byte. A function that gives no value has the type `nothing`.
function ask_has_data(program::Program, type::Int)
    if type == NAME_NOTHING
        return false
    elseif is_plain_type(type) || is_vector_type(program.names, type)
        return true
    end
    layout = ask_layout(program, type)
    return layout.has_data
end
