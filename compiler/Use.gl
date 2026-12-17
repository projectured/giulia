# The names in a definition that can mean a thing. The binder, the printer and the index of the things walk through them in the same way.

const USE_OWNER = 1                          # the name of the definition itself; for a method, that of its function
const USE_MEMBER = 2                         # the name of a field in its struct
const USE_TYPE = 3                           # a struct as a type, which can be the one of an array
const USE_NAME = 4                           # a constant
const USE_CALL = 5                           # a function, or a struct whose value the call makes
const USE_FIELD = 6                          # a field of an object

struct Use
    node::Node
    role::Int
end

# The variables of a definition: the arguments of a function, and each name that gets a value.
function collect_definition_variables(tree::Node)
    variables = Int[]
    if tree.kind == NODE_FUNCTION
        for argument in tree.children[1].children
            push!(variables, argument.name)
        end
        collect_variables!(variables, tree.children[3])
    end
    return variables
end

# The uses of a definition, in the order of the text. A variable is no use.
function collect_uses(names::TextTable, tree::Node)
    uses = [Use(tree, USE_OWNER)]
    if is_struct(tree)
        for field in tree.children
            push!(uses, Use(field, USE_MEMBER))
            add_type_use!(uses, names, field.children[1])
        end
    elseif tree.kind == NODE_FUNCTION
        for argument in tree.children[1].children
            add_type_use!(uses, names, argument.children[1])
        end
        if tree.children[2].kind != NODE_NONE
            add_type_use!(uses, names, tree.children[2])
        end
        collect_block_uses!(uses, names, tree.children[3], collect_definition_variables(tree))
    end
    return uses
end

function add_type_use!(uses::Vector{Use}, names::TextTable, node::Node)
    if find_named_struct(names, node.name) != 0
        push!(uses, Use(node, USE_TYPE))
    end
end

function collect_block_uses!(uses::Vector{Use}, names::TextTable, node::Node, variables::Vector{Int})
    if node.kind == NODE_EMPTY_ARRAY
        add_type_use!(uses, names, node.children[1])
        return
    elseif node.kind == NODE_NAME
        if !has_number(variables, node.name)
            push!(uses, Use(node, USE_NAME))
        end
    elseif node.kind == NODE_FIELD
        push!(uses, Use(node, USE_FIELD))
    elseif node.kind == NODE_CALL && !is_language_name(node.name)
        push!(uses, Use(node, USE_CALL))
    end
    for index in 1:length(node.children)
        # The types of a call of C are types of the language.
        if node.kind != NODE_C_CALL || index != 2 && index != 3
            collect_block_uses!(uses, names, node.children[index], variables)
        end
    end
end

# Whether a name is an operator, or a type or a function of the language.
function is_language_name(name::Int)
    return name >= FIRST_SIGN && name <= LAST_SIGN || name >= FIRST_TYPE && name <= LAST_FUNCTION
end

# The name of a use. For an array, it is the struct of its elements.
function get_used_name(names::TextTable, use::Use)
    if use.role == USE_TYPE
        return find_named_struct(names, use.node.name)
    end
    return use.node.name
end

function set_used_name!(names::TextTable, use::Use, name::Int)
    node = use.node
    if use.role == USE_TYPE
        node.name = replace_struct(names, node.name, name)
    else
        node.name = name
    end
end

# The type with another struct in the place of its own one.
function replace_struct(names::TextTable, type::Int, name::Int)::Int
    if is_vector_type(names, type)
        return get_vector_type(names, replace_struct(names, get_element_type(names, type), name))
    end
    return name
end
