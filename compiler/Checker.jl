# Finds the type of each expression of a function, and the type of its result. An error belongs to the function that holds it. A
# function that needs a definition with an error is blocked by it: it has no error of its own, and it can not run.

mutable struct FunctionChecker
    program::Program
    slot::Int
    tree::Node
    variables::Vector{Int}                   # the names; 0 after the loop of a variable, and for a number that a loop counts with
    variable_types::Vector{Int}              # 0 when an error hides the type
    layout_names::Vector{Int}                # the structs that the function already asked for
    layouts::Vector{Layout}
    called_slots::Vector{Int}
    error_nodes::Vector{Int}
    error_messages::Vector{String}
    result_type::Int                         # 0 when it is not known
    obstacle::Int                            # the first definition that gives this function no answer, or 0
    obstacle_node::Int
    field_nodes::Vector{Int}                 # the uses of fields that the binder or the printer must know about
    field_names::Vector{Int}
end

# The text for LLVM of a function, in the parts that `compute_code` puts together.
mutable struct FunctionCode
    constants::String                        # the literal texts
    signature::String
    body::String
    callers::Vector{String}                  # for each called slot, the code that calls it through the program table
    helpers::Vector{Int}                     # the numbers of the functions of `LlvmHelper.jl` that it calls
    written_types::Vector{Int}               # only in the code for a traced run: the types whose numbers it needs
end

function make_function_code()
    return FunctionCode("", "", "", String[], Int[], Int[])
end

# The answer about a function: the types, the calls and the errors. `field_nodes` holds the uses of two kinds. The first kind has no
# number yet: then `field_names` has the field that the use means, or 0 when more than one field has its name. The second kind has a
# number and the entry 0: the object has no such field, or its type is not known.
mutable struct FunctionAnswer
    result_type::Int                         # 0 when the function has an error or an obstacle
    error_nodes::Vector{Int}
    error_messages::Vector{String}
    obstacle::Int
    called_slots::Vector{Int}
    code::FunctionCode
    field_nodes::Vector{Int}
    field_names::Vector{Int}
end

# The type that the function in a slot gives, or "" when an error hides it. `NO_FUNCTION` says that the slot has no function.
const NO_FUNCTION = "-"

function compute_result_type(program::Program, slot::Int)
    tree = ask_tree(program, slot)
    if tree.kind != NODE_FUNCTION
        return NO_FUNCTION
    end
    written = tree.children[2]
    if written.kind == NODE_NONE && !has_result(tree.children[3])
        return get_text(program.names, NAME_NOTHING)
    elseif written.kind == NODE_NONE
        answer = ask(program, ASK_FUNCTION, slot)
        if program.needed != 0
            return ""
        end
        return read_field!(TextReader(answer, 1))
    elseif has_type(program, written.name)
        return get_text(program.names, written.name)
    end
    return ""
end

# Whether a type exists.
function has_type(program::Program, type::Int)
    struct_name = find_named_struct(program.names, type)
    return struct_name == 0 || has_layout(program, struct_name)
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
    answer = FunctionAnswer(0, checker.error_nodes, checker.error_messages, checker.obstacle, checker.called_slots, make_function_code(),
                            checker.field_nodes, checker.field_names)
    if program.needed != 0
        add_circle_error!(checker)
        answer.obstacle = 0
        answer.called_slots = Int[]
    elseif length(checker.error_nodes) == 0 && checker.obstacle == 0
        answer.result_type = checker.result_type
        answer.code = write_function_code(checker, false)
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
    append_field!(bytes, answer.code.constants)
    append_field!(bytes, answer.code.signature)
    append_field!(bytes, answer.code.body)
    append_number_field!(bytes, length(answer.code.callers))
    for caller in answer.code.callers
        append_field!(bytes, caller)
    end
    append_number_field!(bytes, length(answer.code.helpers))
    for helper in answer.code.helpers
        append_number_field!(bytes, helper)
    end
    append_number_field!(bytes, length(answer.field_nodes))
    for index in 1:length(answer.field_nodes)
        append_number_field!(bytes, answer.field_nodes[index])
        append_name_field!(bytes, program, answer.field_names[index])
    end
    return make_text(bytes)
end

function read_function_answer(program::Program, text::String)
    reader = TextReader(text, 1)
    answer = FunctionAnswer(read_name_field!(reader, program), Int[], String[], 0, Int[], make_function_code(), Int[], Int[])
    read_errors!(reader, answer.error_nodes, answer.error_messages)
    answer.obstacle = read_name_field!(reader, program)
    count = read_number_field!(reader)
    for index in 1:count
        push!(answer.called_slots, read_name_field!(reader, program))
    end
    answer.code.constants = read_field!(reader)
    answer.code.signature = read_field!(reader)
    answer.code.body = read_field!(reader)
    count = read_number_field!(reader)
    for index in 1:count
        push!(answer.code.callers, read_field!(reader))
    end
    count = read_number_field!(reader)
    for index in 1:count
        push!(answer.code.helpers, read_number_field!(reader))
    end
    count = read_number_field!(reader)
    for index in 1:count
        push!(answer.field_nodes, read_number_field!(reader))
        push!(answer.field_names, read_name_field!(reader, program))
    end
    return answer
end

function check_function(program::Program, slot::Int, tree::Node)
    checker = FunctionChecker(program, slot, tree, Int[], Int[], Int[], Layout[], Int[], Int[], String[], 0, 0, 0, Int[], Int[])
    name = get_text(program.names, tree.name)
    if find_thing_number(name) == 0
        # The number of a thing belongs to nothing else. Only a program without numbers can have this error.
        if has_layout(program, tree.name)
            add_check_error!(checker, tree, combine_texts([name, " is also the name of a struct"]))
        end
        constant = ask_tree(program, tree.name)
        if constant.kind == NODE_CONSTANT
            add_check_error!(checker, tree, combine_texts([name, " is also the name of a constant"]))
        end
    end
    for argument in tree.children[1].children
        push!(checker.variables, argument.name)
        push!(checker.variable_types, find_type!(checker, argument.children[1].name, argument))
    end
    if tree.children[2].kind != NODE_NONE
        checker.result_type = find_type!(checker, tree.children[2].name, tree)
    elseif !has_result(tree.children[3])
        checker.result_type = NAME_NOTHING
    end
    check_statements!(checker, tree.children[3])
    if length(tree.children[1].children) == 0 && starts_with(ask_shown_name(program, tree.name), "test_")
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
function find_type!(checker::FunctionChecker, type::Int, node::Node)::Int
    names = checker.program.names
    if is_plain_type(type)
        return type
    elseif is_vector_type(names, type)
        if find_type!(checker, get_element_type(names, type), node) == 0
            return 0
        end
        return type
    elseif !has_layout(checker.program, type)
        add_check_error!(checker, node, describe_missing_thing(checker.program, type, "there is no type ", "type"))
        return 0
    elseif !is_layout_valid(get_layout!(checker, type))
        set_obstacle!(checker, type, node)
        return 0
    end
    return type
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
        elseif statement.kind == NODE_RETURN && length(statement.children) > 0
            check_result!(checker, statement)
        elseif statement.kind == NODE_WHILE
            check_type_of!(checker, statement.children[1], NAME_BOOL, "`while`")
            check_loop_body!(checker, statement.children[2], length(checker.variables))
        elseif statement.kind == NODE_FOR
            check_for!(checker, statement)
        elseif statement.kind == NODE_CALL
            statement.type = find_call_type!(checker, statement)
        elseif statement.kind == NODE_C_CALL
            statement.type = find_c_call_type!(checker, statement)
        end
    end
end

# A variable that gets its first value in a loop is a variable of this loop. Julia makes a new one in each pass, and the reader
# accepts no read that could see the old one.
function check_loop_body!(checker::FunctionChecker, block::Node, variable_count::Int)
    check_statements!(checker, block)
    for index in (variable_count + 1):length(checker.variables)
        checker.variables[index] = 0
    end
end

# The variable after the one of the loop counts the passes.
function check_for!(checker::FunctionChecker, node::Node)
    values = node.children[1]
    variable_count = length(checker.variables)
    type = NAME_INT
    if values.kind == NODE_CALL && values.name == NAME_COLON
        check_type_of!(checker, values.children[1], NAME_INT, "`for`")
        check_type_of!(checker, values.children[2], NAME_INT, "`for`")
    else
        type = find_array_element!(checker, values, "`for`")
    end
    push!(checker.variables, node.name)
    push!(checker.variable_types, type)
    push!(checker.variables, 0)
    push!(checker.variable_types, NAME_INT)
    node.target = variable_count + 1
    check_loop_body!(checker, node.children[2], variable_count)
end

# The type of the elements of an array, or 0 after an error.
function find_array_element!(checker::FunctionChecker, node::Node, user::String)
    names = checker.program.names
    type = find_value_type!(checker, node)
    if type == 0
        return 0
    elseif !is_vector_type(names, type)
        add_check_error!(checker, node, combine_texts([user, " needs an array, ", describe_value(checker, node), " gives ", get_text(names, type)]))
        return 0
    end
    return get_element_type(names, type)
end

function check_assignment!(checker::FunctionChecker, node::Node)
    target = node.children[1]
    if target.kind != NODE_NAME
        check_place_assignment!(checker, node, target)
        return
    end
    type = find_value_type!(checker, node.children[2])
    variable = find_checked_variable(checker, target.name)
    if variable == 0
        push!(checker.variables, target.name)
        push!(checker.variable_types, 0)
        variable = length(checker.variables)
    end
    node.target = variable
    if checker.variable_types[variable] == 0
        checker.variable_types[variable] = type
    else
        check_new_value!(checker, node, get_text(checker.program.names, target.name), checker.variable_types[variable], type)
    end
end

# Check an assignment to a field or to an element.
function check_place_assignment!(checker::FunctionChecker, node::Node, target::Node)
    names = checker.program.names
    type = find_value_type!(checker, target)
    if target.kind == NODE_FIELD
        struct_type = target.children[1].type
        if type != 0
            layout = get_layout!(checker, struct_type)
            if !layout.is_mutable
                add_check_error!(checker, node, combine_texts([get_text(names, struct_type), " is no `mutable struct`, so its fields can not change"]))
            end
        end
        check_new_value!(checker, node, combine_texts(["field ", get_text(names, target.name)]), type, find_value_type!(checker, node.children[2]))
    else
        check_new_value!(checker, node, "the element", type, find_value_type!(checker, node.children[2]))
    end
end

# Check that a place of a type can get a value of the type `found`.
function check_new_value!(checker::FunctionChecker, node::Node, place::String, type::Int, found::Int)
    if type != 0 && found != 0 && type != found
        add_check_error!(checker, node, combine_texts([place, " is ", get_text(checker.program.names, type), ", ", describe_value(checker, node.children[2]), " gives ",
            get_text(checker.program.names, found)]))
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

# The variable with a name that a statement can see. The one of the innermost loop hides the others.
function find_checked_variable(checker::FunctionChecker, name::Int)
    index = length(checker.variables)
    while index > 0 && checker.variables[index] != name
        index = index - 1
    end
    return index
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
    elseif node.kind == NODE_TEXT
        type = NAME_STRING
    elseif node.kind == NODE_NAME
        type = find_name_type!(checker, node)
    elseif node.kind == NODE_FIELD
        type = find_field_type!(checker, node)
    elseif node.kind == NODE_INDEX
        type = find_array_element!(checker, node.children[1], "an index")
        check_type_of!(checker, node.children[2], NAME_INT, "an index")
    elseif node.kind == NODE_ARRAY
        type = find_array_type!(checker, node)
    elseif node.kind == NODE_EMPTY_ARRAY
        type = find_type!(checker, node.children[1].name, node)
        if type != 0
            type = get_vector_type(checker.program.names, type)
        end
    elseif node.kind == NODE_C_CALL
        type = find_c_call_type!(checker, node)
    elseif node.name >= FIRST_SIGN && node.name <= LAST_SIGN
        type = find_operation_type!(checker, node)
    else
        type = find_call_type!(checker, node)
    end
    if type == NAME_NOTHING
        add_check_error!(checker, node, combine_texts([describe_value(checker, node), " gives no value"]))
        type = 0
    end
    node.type = type
    return type
end

# The type of a variable or of a constant. The node of a constant becomes its value.
function find_name_type!(checker::FunctionChecker, node::Node)
    node.target = find_checked_variable(checker, node.name)
    if node.target != 0
        return checker.variable_types[node.target]
    end
    constant = ask_tree(checker.program, node.name)
    if constant.kind != NODE_CONSTANT
        add_check_error!(checker, node, describe_missing_thing(checker.program, node.name, "there is no variable or constant ", "constant"))
        return 0
    end
    value = constant.children[1]
    node.kind = value.kind
    node.name = value.name
    return find_value_type!(checker, node)
end

function find_array_type!(checker::FunctionChecker, node::Node)
    type = find_value_type!(checker, node.children[1])
    for index in 2:length(node.children)
        if type == 0
            find_value_type!(checker, node.children[index])
        else
            check_type_of!(checker, node.children[index], type, "this array")
        end
    end
    if type == 0
        return 0
    end
    return get_vector_type(checker.program.names, type)
end

function find_operation_type!(checker::FunctionChecker, node::Node)
    if node.name == NAME_AND || node.name == NAME_OR || node.name == NAME_NOT
        for value in node.children
            check_type_of!(checker, value, NAME_BOOL, describe_operator(checker, node))
        end
        return NAME_BOOL
    elseif node.name == NAME_EQUAL || node.name == NAME_NOT_EQUAL
        return find_equality_type!(checker, node)
    elseif node.name == NAME_SHIFT_LEFT || node.name == NAME_SHIFT_RIGHT
        type = find_value_type!(checker, node.children[1])
        check_type_of!(checker, node.children[2], NAME_INT, describe_operator(checker, node))
        if type == 0 || is_number_type(type)
            return type
        end
        add_check_error!(checker, node, combine_texts([describe_operator(checker, node), " needs a number, it gets ", get_text(checker.program.names, type)]))
        return 0
    elseif node.name >= NAME_LESS && node.name <= NAME_GREATER_EQUAL
        find_number_type!(checker, node, false)
        return NAME_BOOL
    end
    return find_number_type!(checker, node, node.name == NAME_AMPERSAND || node.name == NAME_BAR)
end

function describe_operator(checker::FunctionChecker, node::Node)
    return combine_texts(["`", get_text(checker.program.names, node.name), "`"])
end

# The type of two numbers that an operation needs. They have one type, because the language changes no type by itself.
function find_number_type!(checker::FunctionChecker, node::Node, accepts_bool::Bool)
    left = find_value_type!(checker, node.children[1])
    right = find_value_type!(checker, node.children[2])
    if left == 0 || right == 0
        return 0
    elseif left == right && (is_number_type(left) || accepts_bool && left == NAME_BOOL)
        return left
    end
    add_check_error!(checker, node, combine_texts([describe_operator(checker, node), " needs two numbers of one type, it gets ",
        get_text(checker.program.names, left), " and ", get_text(checker.program.names, right)]))
    return 0
end

function find_equality_type!(checker::FunctionChecker, node::Node)
    left = find_value_type!(checker, node.children[1])
    right = find_value_type!(checker, node.children[2])
    if left != 0 && right != 0 && !(left == right && is_plain_type(left))
        add_check_error!(checker, node, combine_texts([describe_operator(checker, node), " needs two numbers, two Bool or two texts, it gets ",
            get_text(checker.program.names, left), " and ", get_text(checker.program.names, right)]))
    end
    return NAME_BOOL
end

function find_field_type!(checker::FunctionChecker, node::Node)
    names = checker.program.names
    is_bound = find_thing_number(get_text(names, node.name)) != 0
    type = find_value_type!(checker, node.children[1])
    if type == 0
        if is_bound
            add_field_use!(checker, node, 0)
        end
        return 0
    end
    if !is_plain_type(type) && !is_vector_type(names, type)
        layout = get_layout!(checker, type)
        for index in 1:length(layout.field_names)
            if layout.field_names[index] == node.name
                node.target = index
                return find_type!(checker, layout.field_types[index], node)
            end
        end
        if !is_bound
            return find_named_field_type!(checker, node, type, layout)
        end
    end
    if is_bound
        add_field_use!(checker, node, 0)
        # The struct can have another field with the same name, so the message always has the number: `~` and `~k3f9a2m7qd`.
        add_check_error!(checker, node, combine_texts([get_text(names, type), " has no field ~", get_text(names, node.name)]))
    else
        add_check_error!(checker, node, combine_texts([get_text(names, type), " has no field ", get_text(names, node.name)]))
    end
    return 0
end

function add_field_use!(checker::FunctionChecker, node::Node, field::Int)
    push!(checker.field_nodes, node.number)
    push!(checker.field_names, field)
end

# The type of a field that the use names without its number.
function find_named_field_type!(checker::FunctionChecker, node::Node, type::Int, layout::Layout)
    names = checker.program.names
    name = get_text(names, node.name)
    found = 0
    for index in 1:length(layout.field_names)
        if ask_shown_name(checker.program, layout.field_names[index]) == name
            if found != 0
                add_field_use!(checker, node, 0)
                add_check_error!(checker, node, combine_texts([get_text(names, type), " has more than one field ", name, ": ~", get_text(names, layout.field_names[found]),
                    ", ~", get_text(names, layout.field_names[index])]))
                return 0
            end
            found = index
        end
    end
    if found == 0
        add_check_error!(checker, node, combine_texts([get_text(names, type), " has no field ", name]))
        return 0
    end
    add_field_use!(checker, node, layout.field_names[found])
    node.target = found
    return find_type!(checker, layout.field_types[found], node)
end

# A call of a struct makes a value of it. The types of the arguments select the function of another call.
function find_call_type!(checker::FunctionChecker, node::Node)
    if node.name >= FIRST_FUNCTION && node.name <= LAST_FUNCTION
        return find_language_call_type!(checker, node)
    elseif is_number_type(node.name) || node.name == NAME_STRING
        return find_conversion_type!(checker, node)
    elseif has_layout(checker.program, node.name)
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

# The type that a function of the language gives. The reader already counted its arguments.
function find_language_call_type!(checker::FunctionChecker, node::Node)
    user = get_text(checker.program.names, node.name)
    first = node.children[1]
    if node.name == NAME_DIV || node.name == NAME_REM
        return find_number_type!(checker, node, false)
    elseif node.name == NAME_XOR
        return find_number_type!(checker, node, true)
    elseif node.name == NAME_CODEUNIT
        check_type_of!(checker, first, NAME_STRING, user)
        check_type_of!(checker, node.children[2], NAME_INT, user)
        return NAME_UINT8
    elseif node.name == NAME_NCODEUNITS
        check_type_of!(checker, first, NAME_STRING, user)
        return NAME_INT
    elseif node.name == NAME_ERROR
        check_type_of!(checker, first, NAME_STRING, user)
        return NAME_NOTHING
    end
    type = find_array_element!(checker, first, user)
    if node.name == NAME_PUSH
        if type == 0
            find_value_type!(checker, node.children[2])
        else
            check_type_of!(checker, node.children[2], type, "this array")
        end
        return NAME_NOTHING
    elseif node.name == NAME_LENGTH
        return NAME_INT
    elseif node.name == NAME_COPY
        return first.type
    end
    return type
end

# A type as a function changes a number into this type. `String(copy(bytes))` makes a text.
function find_conversion_type!(checker::FunctionChecker, node::Node)
    names = checker.program.names
    value = node.children[1]
    if node.name == NAME_STRING
        check_type_of!(checker, value, get_vector_type(names, NAME_UINT8), "String")
        return NAME_STRING
    end
    type = find_value_type!(checker, value)
    is_address = type == NAME_POINTER && (node.name == NAME_INT || node.name == NAME_UINT64)
    if type != 0 && type != NAME_BOOL && !is_number_type(type) && !is_address
        add_check_error!(checker, node, combine_texts([get_text(names, node.name), " needs a number, ", describe_value(checker, value), " gives ", get_text(names, type)]))
    end
    return node.name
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
    type = get_number!(program.names, result)
    if type == NAME_NOTHING
        return NAME_NOTHING
    end
    return find_type!(checker, type, node)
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
    if slots == "" && find_thing_number(name) != 0 && ask_shown_name(checker.program, node.name) != "" && !is_constant(checker.program, node.name)
        add_check_error!(checker, node, combine_texts([name, " has no method"]))
    elseif slots == ""
        add_check_error!(checker, node, describe_missing_thing(checker.program, node.name, "there is no function or struct ", "function"))
    else
        texts = String[]
        for other in read_lines(checker.program, slots)
            push!(texts, get_text(checker.program.names, other))
        end
        text = get_text(checker.program.names, slot)
        add_check_error!(checker, node, combine_texts(["there is no ", text, "; ", name, " exists as ", join_texts(texts, ", ")]))
    end
end

function is_constant(program::Program, name::Int)
    tree = ask_tree(program, name)
    return tree.kind == NODE_CONSTANT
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
