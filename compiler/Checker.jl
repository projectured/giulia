# Finds the type of each expression of a function, and the type of its result. An error belongs to the function that holds it. A
# function that needs a definition with an error is blocked by it: it has no error of its own, and it can not run.

mutable struct FunctionChecker
    program::Program
    slot::Int
    tree::Node
    variables::Vector{Int}
    variable_types::Vector{Int}              # 0 when an error hides the type
    layout_names::Vector{Int}                # the structs that the function already asked for
    layouts::Vector{Layout}
    called_slots::Vector{Int}
    error_nodes::Vector{Int}
    error_messages::Vector{String}
    result_type::Int                         # 0 when it is not known
    obstacle::Int                            # the first definition that gives this function no answer, or 0
    obstacle_node::Int
end

# The answer about a function: the types, the calls and the errors.
mutable struct FunctionAnswer
    result_type::Int                         # 0 when the function has an error or an obstacle
    error_nodes::Vector{Int}
    error_messages::Vector{String}
    obstacle::Int
    called_slots::Vector{Int}
    llvm_text::String
end

# The type that the function in a slot gives, or "" when an error hides it. `NO_FUNCTION` says that the slot has no function.
const NO_FUNCTION = "-"

function compute_result_type(program::Program, slot::Int)
    tree = ask_tree(program, slot)
    if tree.kind != NODE_FUNCTION
        return NO_FUNCTION
    end
    written = tree.children[2]
    if written.kind == NODE_NONE
        answer = ask(program, ASK_FUNCTION, slot)
        if program.needed != 0
            return ""
        end
        return read_field!(TextReader(answer, 1))
    elseif is_builtin_type(written.name) || has_layout(program, written.name)
        return get_text(program.names, written.name)
    end
    return ""
end

# The answer about the function in a slot, as a text, or "" when there is none.
function compute_function(program::Program, slot::Int)
    tree = ask_tree(program, slot)
    if tree.kind != NODE_FUNCTION
        return ""
    end
    checker = check_function(program, slot, tree)
    if program.needed != 0 && length(program.circle) == 0
        return ""
    end
    answer = FunctionAnswer(0, checker.error_nodes, checker.error_messages, checker.obstacle, checker.called_slots, "")
    if program.needed != 0
        add_circle_error!(checker)
        answer.obstacle = 0
        answer.called_slots = Int[]
    elseif length(checker.error_nodes) == 0 && checker.obstacle == 0
        answer.result_type = checker.result_type
        answer.llvm_text = write_function_text(checker)
    end
    return write_function_answer(program, answer)
end

function write_function_answer(program::Program, answer::FunctionAnswer)
    bytes = UInt8[]
    append_name_field!(bytes, program, answer.result_type)
    append_errors!(bytes, answer.error_nodes, answer.error_messages)
    append_name_field!(bytes, program, answer.obstacle)
    append_number_field!(bytes, length(answer.called_slots))
    for slot in answer.called_slots
        append_name_field!(bytes, program, slot)
    end
    append_field!(bytes, answer.llvm_text)
    return make_text(bytes)
end

function read_function_answer(program::Program, text::String)
    reader = TextReader(text, 1)
    answer = FunctionAnswer(read_name_field!(reader, program), Int[], String[], 0, Int[], "")
    read_errors!(reader, answer.error_nodes, answer.error_messages)
    answer.obstacle = read_name_field!(reader, program)
    count = read_number_field!(reader)
    for index in 1:count
        push!(answer.called_slots, read_name_field!(reader, program))
    end
    answer.llvm_text = read_field!(reader)
    return answer
end

function check_function(program::Program, slot::Int, tree::Node)
    checker = FunctionChecker(program, slot, tree, Int[], Int[], Int[], Layout[], Int[], Int[], String[], 0, 0, 0)
    name = get_text(program.names, tree.name)
    if has_layout(program, tree.name)
        add_check_error!(checker, tree, combine_texts([name, " is also the name of a struct"]))
    end
    for argument in tree.children[1].children
        push!(checker.variables, argument.name)
        push!(checker.variable_types, find_type!(checker, argument.children[1].name, argument))
    end
    if tree.children[2].kind != NODE_NONE
        checker.result_type = find_type!(checker, tree.children[2].name, tree)
    end
    check_statements!(checker, tree.children[3])
    if starts_with(name, "test_") && length(tree.children[1].children) == 0
        if checker.result_type != 0 && checker.result_type != NAME_BOOL
            type = get_text(program.names, checker.result_type)
            add_check_error!(checker, tree, combine_texts(["a test gives a Bool, ", get_text(program.names, slot), " gives ", type]))
        end
    end
    return checker
end

function add_check_error!(checker::FunctionChecker, node::Node, message::String)
    push!(checker.error_nodes, node.number)
    push!(checker.error_messages, message)
end

# Say that the functions in `program.circle` wait for each other. The error is at the call that closes the circle for this function,
# and it goes between the other errors in the order of the nodes.
function add_circle_error!(checker::FunctionChecker)
    program = checker.program
    texts = String[]
    for index in 2:length(program.circle)
        push!(texts, get_text(program.names, program.circle[index]))
    end
    message = combine_texts([get_text(program.names, checker.slot), " calls itself and has no written result type"])
    if length(texts) > 0
        message = combine_texts([get_text(program.names, checker.slot), " calls itself through ", join_texts(texts, ", "),
                                 ", and none of them has a written result type"])
    end
    push!(checker.error_nodes, checker.obstacle_node)
    push!(checker.error_messages, message)
    place = length(checker.error_nodes)
    while place > 1 && checker.error_nodes[place - 1] > checker.obstacle_node
        checker.error_nodes[place] = checker.error_nodes[place - 1]
        checker.error_messages[place] = checker.error_messages[place - 1]
        place = place - 1
    end
    checker.error_nodes[place] = checker.obstacle_node
    checker.error_messages[place] = message
end

function set_obstacle!(checker::FunctionChecker, slot::Int, node::Node)
    if checker.obstacle == 0
        checker.obstacle = slot
        checker.obstacle_node = node.number
    end
end

# The type with a name, or 0 when no value of it can exist.
function find_type!(checker::FunctionChecker, name::Int, node::Node)
    if is_builtin_type(name)
        return name
    elseif !has_layout(checker.program, name)
        add_check_error!(checker, node, combine_texts(["there is no type ", get_text(checker.program.names, name)]))
        return 0
    elseif !is_layout_valid(get_layout!(checker, name))
        set_obstacle!(checker, name, node)
        return 0
    end
    return name
end

# The layout of a struct that exists.
function get_layout!(checker::FunctionChecker, name::Int)
    for index in 1:length(checker.layout_names)
        if checker.layout_names[index] == name
            return checker.layouts[index]
        end
    end
    layout = ask_layout(checker.program, name)
    push!(checker.layout_names, name)
    push!(checker.layouts, layout)
    return layout
end

function check_statements!(checker::FunctionChecker, block::Node)
    for statement in block.children
        if statement.kind == NODE_ASSIGNMENT
            check_assignment!(checker, statement)
        elseif statement.kind == NODE_IF
            check_type_of!(checker, statement.children[1], NAME_BOOL, "`if`")
            check_statements!(checker, statement.children[2])
            check_statements!(checker, statement.children[3])
        else
            check_result!(checker, statement)
        end
    end
end

function check_assignment!(checker::FunctionChecker, node::Node)
    type = find_value_type!(checker, node.children[2])
    name = node.children[1].name
    variable = find_checked_variable(checker, name)
    if variable == 0
        push!(checker.variables, name)
        push!(checker.variable_types, 0)
        variable = length(checker.variables)
    end
    node.target = variable
    if checker.variable_types[variable] == 0
        checker.variable_types[variable] = type
    elseif type != 0 && type != checker.variable_types[variable]
        add_check_error!(checker, node, combine_texts([get_text(checker.program.names, name), " is ",
            get_text(checker.program.names, checker.variable_types[variable]), ", ", describe_value(checker, node.children[2]), " gives ",
            get_text(checker.program.names, type)]))
    end
end

function check_result!(checker::FunctionChecker, node::Node)
    type = find_value_type!(checker, node.children[1])
    if checker.result_type == 0 && checker.tree.children[2].kind == NODE_NONE
        checker.result_type = type
    elseif type != 0 && checker.result_type != 0 && type != checker.result_type
        add_check_error!(checker, node, combine_texts(["the result of ", get_text(checker.program.names, checker.slot), " is ",
            get_text(checker.program.names, checker.result_type), ", ", describe_value(checker, node.children[1]), " gives ",
            get_text(checker.program.names, type)]))
    end
end

function find_checked_variable(checker::FunctionChecker, name::Int)
    for index in 1:length(checker.variables)
        if checker.variables[index] == name
            return index
        end
    end
    return 0
end

# Check that a value has a type. `user` names what needs the value.
function check_type_of!(checker::FunctionChecker, node::Node, type::Int, user::String)
    found = find_value_type!(checker, node)
    if found != 0 && found != type
        add_check_error!(checker, node, combine_texts([user, " needs ", get_text(checker.program.names, type), ", ",
            describe_value(checker, node), " gives ", get_text(checker.program.names, found)]))
    end
end

function describe_value(checker::FunctionChecker, node::Node)
    if node.kind == NODE_NAME
        return get_text(checker.program.names, node.name)
    elseif node.kind == NODE_CALL && (node.name < FIRST_SIGN || node.name > LAST_SIGN)
        if node.target != 0
            return get_text(checker.program.names, checker.called_slots[node.target])
        end
        return get_text(checker.program.names, node.name)
    end
    return "the value"
end

# Find the type of a value, and write it into its node. It is 0 after an error in the value, so that one error gives one message.
function find_value_type!(checker::FunctionChecker, node::Node)::Int
    type = 0
    if node.kind == NODE_INTEGER
        type = NAME_INT
    elseif node.kind == NODE_BOOL
        type = NAME_BOOL
    elseif node.kind == NODE_NAME
        node.target = find_checked_variable(checker, node.name)
        if node.target != 0
            type = checker.variable_types[node.target]
        end
    elseif node.kind == NODE_FIELD
        type = find_field_type!(checker, node)
    elseif node.name == NAME_EQUAL
        type = find_equality_type!(checker, node)
    elseif node.name >= FIRST_SIGN && node.name <= LAST_SIGN
        type = find_operation_type!(checker, node)
    else
        type = find_call_type!(checker, node)
    end
    node.type = type
    return type
end

function find_operation_type!(checker::FunctionChecker, node::Node)
    user = combine_texts(["`", get_text(checker.program.names, node.name), "`"])
    check_type_of!(checker, node.children[1], NAME_INT, user)
    check_type_of!(checker, node.children[2], NAME_INT, user)
    if node.name == NAME_LESS
        return NAME_BOOL
    end
    return NAME_INT
end

function find_equality_type!(checker::FunctionChecker, node::Node)
    left = find_value_type!(checker, node.children[1])
    right = find_value_type!(checker, node.children[2])
    if left != 0 && right != 0 && !(left == right && is_builtin_type(left))
        add_check_error!(checker, node, combine_texts(["`==` needs two Int or two Bool, it gets ", get_text(checker.program.names, left),
            " and ", get_text(checker.program.names, right)]))
    end
    return NAME_BOOL
end

function find_field_type!(checker::FunctionChecker, node::Node)
    type = find_value_type!(checker, node.children[1])
    if type == 0
        return 0
    end
    if !is_builtin_type(type)
        layout = get_layout!(checker, type)
        for index in 1:length(layout.field_names)
            if layout.field_names[index] == node.name
                node.target = index
                return layout.field_types[index]
            end
        end
    end
    add_check_error!(checker, node, combine_texts([get_text(checker.program.names, type), " has no field ", get_text(checker.program.names, node.name)]))
    return 0
end

# A call of a struct makes a value of it. The types of the arguments select the function of another call.
function find_call_type!(checker::FunctionChecker, node::Node)
    if has_layout(checker.program, node.name)
        return find_struct_type!(checker, node)
    end
    types = Int[]
    has_error = false
    for argument in node.children
        type = find_value_type!(checker, argument)
        push!(types, type)
        has_error = has_error || type == 0
    end
    if has_error
        return 0
    end
    return find_called_type!(checker, node, get_slot!(checker.program.names, node.name, types))
end

# After its first obstacle, a function asks for no other result type. So a function waits for one other function at most.
function find_called_type!(checker::FunctionChecker, node::Node, slot::Int)
    program = checker.program
    if checker.obstacle != 0
        if has_number(read_lines(program, ask(program, ASK_METHODS, node.name)), slot)
            add_call!(checker, node, slot)
        else
            add_missing_function!(checker, node, slot)
        end
        return 0
    end
    result = ask(program, ASK_RESULT_TYPE, slot)
    if result == NO_FUNCTION
        add_missing_function!(checker, node, slot)
        return 0
    end
    add_call!(checker, node, slot)
    if result == ""
        set_obstacle!(checker, slot, node)
        return 0
    end
    return find_type!(checker, get_number!(program.names, result), node)
end

function add_call!(checker::FunctionChecker, node::Node, slot::Int)
    for index in 1:length(checker.called_slots)
        if checker.called_slots[index] == slot
            node.target = index
            return
        end
    end
    push!(checker.called_slots, slot)
    node.target = length(checker.called_slots)
end

function add_missing_function!(checker::FunctionChecker, node::Node, slot::Int)
    name = get_text(checker.program.names, node.name)
    slots = ask(checker.program, ASK_METHODS, node.name)
    if slots == ""
        add_check_error!(checker, node, combine_texts(["there is no function or struct ", name]))
    else
        texts = String[]
        for other in read_lines(checker.program, slots)
            push!(texts, get_text(checker.program.names, other))
        end
        text = get_text(checker.program.names, slot)
        add_check_error!(checker, node, combine_texts(["there is no ", text, "; ", name, " exists as ", join_texts(texts, ", ")]))
    end
end

function find_struct_type!(checker::FunctionChecker, node::Node)
    type = find_type!(checker, node.name, node)
    layout = get_layout!(checker, node.name)
    name = get_text(checker.program.names, node.name)
    if length(node.children) != length(layout.field_names)
        for argument in node.children
            find_value_type!(checker, argument)
        end
        add_check_error!(checker, node, combine_texts([name, " has ", make_number_text(length(layout.field_names)), " fields, it gets ",
            make_number_text(length(node.children)), " values"]))
        return 0
    end
    for index in 1:length(node.children)
        field = get_text(checker.program.names, layout.field_names[index])
        check_type_of!(checker, node.children[index], layout.field_types[index], combine_texts(["field ", field]))
    end
    return type
end
