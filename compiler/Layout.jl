# The fields of a struct, and its type in LLVM. A function that uses a struct reads its layout.

mutable struct Layout
    error_nodes::Vector{Int}                 # the numbers of the nodes with an error
    error_messages::Vector{String}
    obstacle::Int                            # the first struct in it that has an error or an obstacle, or 0
    field_names::Vector{Int}
    field_types::Vector{Int}
    llvm_type::String
    has_data::Bool                           # whether a value has any byte
end

function is_layout_valid(layout::Layout)
    return length(layout.error_nodes) == 0 && layout.obstacle == 0
end

# The layout of the struct with a name, as a text, or "" when there is none.
function compute_layout(program::Program, name::Int)
    tree = ask_tree(program, name)
    if tree.kind != NODE_STRUCT
        return ""
    end
    layout = Layout(Int[], String[], 0, Int[], Int[], "", false)
    if holds_struct(program, tree, name, Int[])
        add_layout_error!(layout, tree, combine_texts([get_text(program.names, name), " holds itself"]))
    else
        types = String[]
        for field in tree.children
            type = field.children[1].name
            push!(layout.field_names, field.name)
            push!(layout.field_types, type)
            if is_builtin_type(type)
                push!(types, get_builtin_llvm_type(type))
                layout.has_data = true
            elseif !has_layout(program, type)
                add_layout_error!(layout, field, combine_texts(["there is no type ", get_text(program.names, type)]))
            else
                field_layout = ask_layout(program, type)
                push!(types, field_layout.llvm_type)
                layout.has_data = layout.has_data || field_layout.has_data
                if layout.obstacle == 0 && !is_layout_valid(field_layout)
                    layout.obstacle = type
                end
            end
        end
        layout.llvm_type = combine_texts(["{ ", join_texts(types, ", "), " }"])
    end
    return write_layout(program, layout)
end

function add_layout_error!(layout::Layout, node::Node, message::String)
    push!(layout.error_nodes, node.number)
    push!(layout.error_messages, message)
end

function get_builtin_llvm_type(type::Int)
    if type == NAME_INT
        return "i64"
    end
    return "i1"
end

# Whether a struct holds a value of the struct `name`, directly or through other structs.
function holds_struct(program::Program, tree::Node, name::Int, visited::Vector{Int})::Bool
    for field in tree.children
        type = field.children[1].name
        if type == name
            return true
        elseif !is_builtin_type(type) && !has_number(visited, type)
            push!(visited, type)
            field_tree = ask_tree(program, type)
            if field_tree.kind == NODE_STRUCT
                if holds_struct(program, field_tree, name, visited)
                    return true
                end
            end
        end
    end
    return false
end

function write_layout(program::Program, layout::Layout)
    bytes = UInt8[]
    append_errors!(bytes, layout.error_nodes, layout.error_messages)
    append_name_field!(bytes, program, layout.obstacle)
    append_field!(bytes, layout.llvm_type)
    append_number_field!(bytes, count_data(layout))
    append_number_field!(bytes, length(layout.field_names))
    for index in 1:length(layout.field_names)
        append_name_field!(bytes, program, layout.field_names[index])
        append_name_field!(bytes, program, layout.field_types[index])
    end
    return make_text(bytes)
end

function count_data(layout::Layout)
    if layout.has_data
        return 1
    end
    return 0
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
    layout = Layout(Int[], String[], 0, Int[], Int[], "", false)
    read_errors!(reader, layout.error_nodes, layout.error_messages)
    layout.obstacle = read_name_field!(reader, program)
    layout.llvm_type = read_field!(reader)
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
    if is_builtin_type(type)
        return get_builtin_llvm_type(type)
    end
    layout = ask_layout(program, type)
    return layout.llvm_type
end

function ask_has_data(program::Program, type::Int)
    if is_builtin_type(type)
        return true
    end
    layout = ask_layout(program, type)
    return layout.has_data
end
