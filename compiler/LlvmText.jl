# Writes the text for LLVM of a function whose types are known.
#
# Each function gets the program table as a hidden first argument. The entry of the slot `n` is the address at `table + 8n`, and
# the mark of the slot is the byte at `table - n`. A function marks its slot when it starts. The entry at `table` itself is the
# address of the machine, which `LlvmHelper.jl` describes.
#
# The text does not hold the numbers of the slots, because each store has its own: `$0` stands for the number of the function
# itself, and `$2` for the one of the second slot that it calls. So `@f$2` is the function of this slot, and `@t$0_1` is the first
# literal text of the function itself. `fill_slot_numbers` puts the numbers in.
#
# The code for a traced run does the same, and it also tells the machine what it does. The function has a record of its call on its stack,
# with the number of the expression that it computes now. It tells the start and the end of the call, and each write into an array or into a
# struct that can change. The machine gives it the program table for its own calls. `runtime/TracedRun.c` uses this code.

mutable struct LlvmWriter
    checker::FunctionChecker
    constants::Vector{UInt8}                 # the literal texts
    bytes::Vector{UInt8}                     # the body
    count::Int                               # the values and the labels that have a number
    constant_count::Int
    label::String                            # the block that gets the next instruction
    loop_ends::Vector{String}                # for each loop around a statement, where a `break` goes
    loop_steps::Vector{String}               # and where a `continue` goes
    helpers::Vector{Int}
    is_traced::Bool                          # the code is for a traced run
    written_types::Vector{Int}               # the types of the arrays and the structs that a traced function writes into
end

function write_function_code(checker::FunctionChecker, is_traced::Bool)
    writer = LlvmWriter(checker, UInt8[], UInt8[], 0, 0, "start", String[], String[], Int[], is_traced, Int[])
    arguments = checker.tree.children[1].children
    append_text!(writer.bytes, "{\nstart:\n")
    if is_traced
        write_call_start!(writer)
    end
    mark = add_value!(writer, ["getelementptr i8, ptr %table, i64 -\$0"])
    add_line!(writer, ["store i8 1, ptr ", mark])
    # LLVM turns the memory of a variable into registers.
    for index in 1:length(checker.variables)
        add_line!(writer, [get_variable(index), " = alloca ", get_llvm_type!(checker, checker.variable_types[index])])
    end
    types = String[]
    for index in 1:length(arguments)
        type = get_llvm_type!(checker, checker.variable_types[index])
        push!(types, type)
        add_line!(writer, ["store ", type, " %a", make_number_text(index), ", ptr ", get_variable(index)])
    end
    if write_statements!(writer, checker.tree.children[3])
        write_end!(writer, NAME_NOTHING, "")
    end
    append_text!(writer.bytes, "}\n")
    code = make_function_code()
    code.constants = make_text(writer.constants)
    code.signature = write_signature(get_result_type(checker, checker.result_type), "\$0", get_table_name(is_traced), types)
    code.body = make_text(writer.bytes)
    code.helpers = writer.helpers
    for index in 1:length(checker.called_slots)
        push!(code.callers, write_caller(checker, checker.tree.children[3], index))
    end
    code.written_types = writer.written_types
    return code
end

# The name of the program table in the arguments of a function. The body always uses `%table`.
function get_table_name(is_traced::Bool)
    if is_traced
        return "%caller_table"
    end
    return "%table"
end

# The record of a call has this many numbers of 64 bits, and the number of the expression has this place, counted from 0. `Call` in
# `runtime/Runtime.h` has the same.
const CALL_SIZE = 6
const CALL_NODE_PLACE = 2

# Tell the machine the start of a call. It gives the table for the calls in it.
function write_call_start!(writer::LlvmWriter)
    checker = writer.checker
    types = String[]
    for index in 1:length(checker.tree.children[1].children)
        push!(types, get_llvm_type!(checker, checker.variable_types[index]))
    end
    structure = combine_texts(["{ ", join_texts(types, ", "), " }"])
    add_line!(writer, ["%call = alloca [", make_number_text(CALL_SIZE), " x i64]"])
    add_line!(writer, ["%node = getelementptr i64, ptr %call, i64 ", make_number_text(CALL_NODE_PLACE)])
    add_line!(writer, ["%arguments = alloca ", structure])
    for index in 1:length(types)
        number = make_number_text(index)
        add_line!(writer, ["%p", number, " = getelementptr ", structure, ", ptr %arguments, i32 0, i32 ", make_number_text(index - 1)])
        add_line!(writer, ["store ", types[index], " %a", number, ", ptr %p", number])
    end
    result = "null"
    if has_data(checker, checker.result_type)
        result = "%result"
        add_line!(writer, ["%result = alloca ", get_llvm_type!(checker, checker.result_type)])
    end
    add_line!(writer, ["%table = call ptr ", use_helper!(writer, HELPER_START_CALL), "(ptr %caller_table, ptr %call, i64 \$0, ptr %arguments, ptr ",
        result, ")"])
end

# End the function with a value of a type, or without a value.
function write_end!(writer::LlvmWriter, type::Int, value::String)
    has_value = has_data(writer.checker, type)
    if writer.is_traced
        if has_value
            add_line!(writer, ["store ", get_llvm_type!(writer.checker, type), " ", value, ", ptr %result"])
        end
        add_line!(writer, ["call void ", use_helper!(writer, HELPER_END_CALL), "(ptr %table, ptr %call)"])
    end
    if has_value
        add_line!(writer, ["ret ", get_llvm_type!(writer.checker, type), " ", value])
    else
        add_line!(writer, ["ret void"])
    end
end

# Tell which expression the function computes now, because it calls another function or can end the run. The time limit can stop the run
# between two calls, so LLVM must not remove a note (`volatile`).
function note_node!(writer::LlvmWriter, node::Node)
    if writer.is_traced
        add_line!(writer, ["store volatile i64 ", make_number_text(node.number), ", ptr %node"])
    end
end

# Tell the machine about a write into a struct or an array of a type. `index` is the place of the field or of the element, 0 when only the
# number of the elements changed, or -1 when each element can have changed.
function note_write!(writer::LlvmWriter, type::Int, object::String, index::String)
    if writer.is_traced
        add_line!(writer, ["call void ", use_helper!(writer, HELPER_NOTE_WRITE), "(ptr %table, ptr ", object, ", i64 ", index, ", i64 ",
            get_type_number!(writer, type), ")"])
    end
end

# The number of a type in the text. It comes after those of the called slots.
function get_type_number!(writer::LlvmWriter, type::Int)
    place = 1
    while place <= length(writer.written_types) && writer.written_types[place] != type
        place = place + 1
    end
    if place > length(writer.written_types)
        push!(writer.written_types, type)
    end
    return combine_texts(["\$", make_number_text(length(writer.checker.called_slots) + place)])
end

# The head of a function, such as `i64 @f$2(ptr %table, i64 %a1)`.
function write_signature(result_type::String, number::String, table::String, types::Vector{String})
    bytes = UInt8[]
    append_text!(bytes, combine_texts([result_type, " @f", number, "(ptr ", table]))
    append_arguments!(bytes, types)
    append_text!(bytes, ")")
    return make_text(bytes)
end

function append_arguments!(bytes::Vector{UInt8}, types::Vector{String})
    for index in 1:length(types)
        append_text!(bytes, combine_texts([", ", types[index], " %a", make_number_text(index)]))
    end
end

function get_variable(index::Int)
    return combine_texts(["%v", make_number_text(index)])
end

function get_llvm_type!(checker::FunctionChecker, type::Int)
    if is_plain_type(type)
        return get_plain_llvm_type(type)
    elseif is_vector_type(checker.program.names, type)
        return "ptr"
    end
    return get_layout_type(get_layout!(checker, type))
end

function get_value_type(writer::LlvmWriter, node::Node)
    return get_llvm_type!(writer.checker, node.type)
end

# The type that a call gives. LLVM 20 to 23 crash when a call gives a struct without data.
function get_result_type(checker::FunctionChecker, type::Int)
    if has_data(checker, type)
        return get_llvm_type!(checker, type)
    end
    return "void"
end

function has_data(checker::FunctionChecker, type::Int)
    if type == NAME_NOTHING
        return false
    elseif is_plain_type(type) || is_vector_type(checker.program.names, type)
        return true
    end
    layout = get_layout!(checker, type)
    return layout.has_data
end

function add_line!(writer::LlvmWriter, texts::Vector{String})
    append_text!(writer.bytes, "  ")
    for text in texts
        append_text!(writer.bytes, text)
    end
    append_byte!(writer.bytes, 10)
end

# Write an instruction that gives a value. Return the name of the value.
function add_value!(writer::LlvmWriter, texts::Vector{String})
    writer.count = writer.count + 1
    value = combine_texts(["%x", make_number_text(writer.count)])
    append_text!(writer.bytes, "  ")
    append_text!(writer.bytes, value)
    append_text!(writer.bytes, " = ")
    for text in texts
        append_text!(writer.bytes, text)
    end
    append_byte!(writer.bytes, 10)
    return value
end

# A new number for the labels of a construct.
function make_label_number!(writer::LlvmWriter)
    writer.count = writer.count + 1
    return make_number_text(writer.count)
end

function add_label!(writer::LlvmWriter, name::String, number::String)
    writer.label = combine_texts([name, number])
    append_text!(writer.bytes, writer.label)
    append_text!(writer.bytes, ":\n")
end

# The name of a function of `LlvmHelper.jl`, which the code of this function needs now.
function use_helper!(writer::LlvmWriter, helper::Int)
    if !has_number(writer.helpers, helper)
        push!(writer.helpers, helper)
    end
    return get_helper_name(helper)
end

# Write the statements of a block. Return whether a path reaches its end.
function write_statements!(writer::LlvmWriter, block::Node)::Bool
    for statement in block.children
        if !write_statement!(writer, statement)
            return false
        end
    end
    return true
end

function write_statement!(writer::LlvmWriter, node::Node)::Bool
    if node.kind == NODE_ASSIGNMENT
        write_assignment!(writer, node)
    elseif node.kind == NODE_IF
        return write_if!(writer, node)
    elseif node.kind == NODE_WHILE
        return write_while!(writer, node)
    elseif node.kind == NODE_FOR
        write_for!(writer, node)
    elseif node.kind == NODE_RETURN
        write_return!(writer, node)
        return false
    elseif node.kind == NODE_BREAK
        add_line!(writer, ["br label %", writer.loop_ends[length(writer.loop_ends)]])
        return false
    elseif node.kind == NODE_CONTINUE
        add_line!(writer, ["br label %", writer.loop_steps[length(writer.loop_steps)]])
        return false
    elseif node.name == NAME_ERROR && node.kind == NODE_CALL
        write_error!(writer, node)
        return false
    else
        write_value!(writer, node)
    end
    return true
end

function write_return!(writer::LlvmWriter, node::Node)
    if length(node.children) == 0
        write_end!(writer, NAME_NOTHING, "")
        return
    end
    value = write_value!(writer, node.children[1])
    write_end!(writer, node.children[1].type, value)
end

# Julia computes the new value of an element before the array and the index, but the object of a field before its new value.
function write_assignment!(writer::LlvmWriter, node::Node)
    target = node.children[1]
    type = get_value_type(writer, node.children[2])
    if target.kind == NODE_NAME
        value = write_value!(writer, node.children[2])
        add_line!(writer, ["store ", type, " ", value, ", ptr ", get_variable(node.target)])
    elseif target.kind == NODE_FIELD
        object = write_value!(writer, target.children[1])
        address = write_field_address!(writer, target, object)
        value = write_value!(writer, node.children[2])
        add_line!(writer, ["store ", type, " ", value, ", ptr ", address])
        note_write!(writer, target.children[1].type, object, make_number_text(target.target))
    else
        value = write_value!(writer, node.children[2])
        array = write_value!(writer, target.children[1])
        index = write_value!(writer, target.children[2])
        address = write_element_address!(writer, target, array, index)
        add_line!(writer, ["store ", type, " ", value, ", ptr ", address])
        note_write!(writer, target.children[1].type, array, index)
    end
end

function write_if!(writer::LlvmWriter, node::Node)::Bool
    condition = write_value!(writer, node.children[1])
    number = make_label_number!(writer)
    add_line!(writer, ["br i1 ", condition, ", label %then", number, ", label %else", number])
    add_label!(writer, "then", number)
    then_continues = write_statements!(writer, node.children[2])
    if then_continues
        add_line!(writer, ["br label %end", number])
    end
    add_label!(writer, "else", number)
    else_continues = write_statements!(writer, node.children[3])
    if else_continues
        add_line!(writer, ["br label %end", number])
    end
    if then_continues || else_continues
        add_label!(writer, "end", number)
    end
    return then_continues || else_continues
end

function write_while!(writer::LlvmWriter, node::Node)::Bool
    number = make_label_number!(writer)
    add_line!(writer, ["br label %loop", number])
    add_label!(writer, "loop", number)
    if !is_endless(node)
        condition = write_value!(writer, node.children[1])
        add_line!(writer, ["br i1 ", condition, ", label %body", number, ", label %end", number])
        add_label!(writer, "body", number)
    end
    write_loop_body!(writer, node.children[2], combine_texts(["end", number]), combine_texts(["loop", number]))
    if is_endless(node)
        return false
    end
    add_label!(writer, "end", number)
    return true
end

# Write the block of a loop. After its last statement, the loop continues at the label `step`.
function write_loop_body!(writer::LlvmWriter, block::Node, loop_end::String, step::String)
    push!(writer.loop_ends, loop_end)
    push!(writer.loop_steps, step)
    if write_statements!(writer, block)
        add_line!(writer, ["br label %", step])
    end
    pop!(writer.loop_ends)
    pop!(writer.loop_steps)
end

function write_for!(writer::LlvmWriter, node::Node)
    values = node.children[1]
    if values.kind == NODE_CALL && values.name == NAME_COLON
        write_range_loop!(writer, node)
    else
        write_array_loop!(writer, node)
    end
end

# The loop ends after the pass with the last number, so it also ends when this is the largest number of all.
function write_range_loop!(writer::LlvmWriter, node::Node)
    values = node.children[1]
    first = write_value!(writer, values.children[1])
    last = write_value!(writer, values.children[2])
    number = make_label_number!(writer)
    counter = get_variable(node.target + 1)
    add_line!(writer, ["store i64 ", first, ", ptr ", counter])
    has_pass = add_value!(writer, ["icmp sle i64 ", first, ", ", last])
    add_line!(writer, ["br i1 ", has_pass, ", label %body", number, ", label %end", number])
    add_label!(writer, "body", number)
    value = add_value!(writer, ["load i64, ptr ", counter])
    add_line!(writer, ["store i64 ", value, ", ptr ", get_variable(node.target)])
    write_loop_body!(writer, node.children[2], combine_texts(["end", number]), combine_texts(["step", number]))
    add_label!(writer, "step", number)
    value = add_value!(writer, ["load i64, ptr ", counter])
    is_last = add_value!(writer, ["icmp eq i64 ", value, ", ", last])
    next = add_value!(writer, ["add i64 ", value, ", 1"])
    add_line!(writer, ["store i64 ", next, ", ptr ", counter])
    add_line!(writer, ["br i1 ", is_last, ", label %end", number, ", label %body", number])
    add_label!(writer, "end", number)
end

# The loop reads the length of the array before each pass, because the array can grow in the loop.
function write_array_loop!(writer::LlvmWriter, node::Node)
    values = write_value!(writer, node.children[1])
    type = get_llvm_type!(writer.checker, writer.checker.variable_types[node.target])
    number = make_label_number!(writer)
    counter = get_variable(node.target + 1)
    add_line!(writer, ["store i64 0, ptr ", counter])
    add_line!(writer, ["br label %loop", number])
    add_label!(writer, "loop", number)
    index = add_value!(writer, ["load i64, ptr ", counter])
    count = write_length!(writer, values)
    has_pass = add_value!(writer, ["icmp ult i64 ", index, ", ", count])
    add_line!(writer, ["br i1 ", has_pass, ", label %body", number, ", label %end", number])
    add_label!(writer, "body", number)
    elements = add_value!(writer, ["load ptr, ptr ", values])
    address = add_value!(writer, ["getelementptr ", type, ", ptr ", elements, ", i64 ", index])
    element = add_value!(writer, ["load ", type, ", ptr ", address])
    add_line!(writer, ["store ", type, " ", element, ", ptr ", get_variable(node.target)])
    write_loop_body!(writer, node.children[2], combine_texts(["end", number]), combine_texts(["step", number]))
    add_label!(writer, "step", number)
    index = add_value!(writer, ["load i64, ptr ", counter])
    next = add_value!(writer, ["add i64 ", index, ", 1"])
    add_line!(writer, ["store i64 ", next, ", ptr ", counter])
    add_line!(writer, ["br label %loop", number])
    add_label!(writer, "end", number)
end

# Write the instructions of an expression. Return the name of its value, or its constant.
function write_value!(writer::LlvmWriter, node::Node)::String
    if node.kind == NODE_INTEGER
        return make_number_text(node.name)
    elseif node.kind == NODE_BOOL
        if node.name == 1
            return "true"
        end
        return "false"
    elseif node.kind == NODE_TEXT
        return write_text!(writer, node)
    elseif node.kind == NODE_NAME
        return add_value!(writer, ["load ", get_value_type(writer, node), ", ptr ", get_variable(node.target)])
    elseif node.kind == NODE_FIELD
        return write_field!(writer, node)
    elseif node.kind == NODE_INDEX
        array = write_value!(writer, node.children[1])
        index = write_value!(writer, node.children[2])
        address = write_element_address!(writer, node, array, index)
        return add_value!(writer, ["load ", get_value_type(writer, node), ", ptr ", address])
    elseif node.kind == NODE_ARRAY
        return write_array!(writer, node)
    elseif node.kind == NODE_EMPTY_ARRAY
        return write_array!(writer, node)
    elseif node.kind == NODE_C_CALL
        return write_c_call!(writer, node)
    elseif node.name >= FIRST_SIGN && node.name <= LAST_SIGN
        return write_operator!(writer, node)
    elseif node.name >= FIRST_FUNCTION && node.name <= LAST_FUNCTION
        return write_language_call!(writer, node)
    elseif is_number_type(node.name)
        return write_conversion!(writer, node)
    elseif node.name == NAME_STRING
        return write_new_text!(writer, node)
    end
    return write_call!(writer, node)
end

# A literal text lies in the block of the function, in the form of each other text.
function write_text!(writer::LlvmWriter, node::Node)
    text = get_text(writer.checker.program.names, node.name)
    writer.constant_count = writer.constant_count + 1
    name = combine_texts(["@t\$0_", make_number_text(writer.constant_count)])
    size = make_number_text(ncodeunits(text) + 1)
    type = combine_texts(["{ i64, [", size, " x i8] }"])
    append_text!(writer.constants, combine_texts([name, " = private unnamed_addr constant ", type, " { i64 ", make_number_text(ncodeunits(text)),
        ", [", size, " x i8] c\""]))
    append_constant_bytes!(writer.constants, text)
    append_text!(writer.constants, "\\00\" }, align 8\n")
    return name
end

# Each byte that is no letter or digit is `\` and two digits with the base 16.
function append_constant_bytes!(bytes::Vector{UInt8}, text::String)
    digits = "0123456789ABCDEF"
    for index in 1:ncodeunits(text)
        byte = get_byte(text, index)
        if is_name_start(byte) || is_digit(byte)
            append_byte!(bytes, byte)
        else
            append_byte!(bytes, 92)
            append_byte!(bytes, get_byte(digits, div(byte, 16) + 1))
            append_byte!(bytes, get_byte(digits, rem(byte, 16) + 1))
        end
    end
end

function write_field!(writer::LlvmWriter, node::Node)
    layout = get_layout!(writer.checker, node.children[1].type)
    object = write_value!(writer, node.children[1])
    if layout.is_mutable
        address = write_field_address!(writer, node, object)
        return add_value!(writer, ["load ", get_value_type(writer, node), ", ptr ", address])
    end
    return add_value!(writer, ["extractvalue ", layout.fields_type, " ", object, ", ", make_number_text(node.target - 1)])
end

# The address of a field in a struct that can change.
function write_field_address!(writer::LlvmWriter, node::Node, object::String)
    layout = get_layout!(writer.checker, node.children[1].type)
    return add_value!(writer, ["getelementptr ", layout.fields_type, ", ptr ", object, ", i32 0, i32 ", make_number_text(node.target - 1)])
end

# The address of an element, after the check of the index.
function write_element_address!(writer::LlvmWriter, node::Node, array::String, index::String)
    count = write_length!(writer, array)
    note_node!(writer, node)
    helper = use_helper!(writer, HELPER_CHECK_INDEX)
    add_line!(writer, ["call void ", helper, "(ptr %table, i64 ", index, ", i64 ", count, ")"])
    elements = add_value!(writer, ["load ptr, ptr ", array])
    place = add_value!(writer, ["sub i64 ", index, ", 1"])
    return add_value!(writer, ["getelementptr ", get_value_type(writer, node), ", ptr ", elements, ", i64 ", place])
end

# An array is the address of three numbers: the address of its elements, how many there are, and how many have room.
function write_length!(writer::LlvmWriter, array::String)
    address = add_value!(writer, ["getelementptr i64, ptr ", array, ", i64 1"])
    return add_value!(writer, ["load i64, ptr ", address])
end

# The size of a value in an array, as a constant that LLVM computes.
function get_size(type::String)
    return combine_texts(["ptrtoint (ptr getelementptr (", type, ", ptr null, i64 1) to i64)"])
end

function write_array!(writer::LlvmWriter, node::Node)
    if node.kind == NODE_EMPTY_ARRAY
        return add_value!(writer, ["call ptr ", use_helper!(writer, HELPER_MAKE_ARRAY), "(ptr %table, i64 0, i64 0)"])
    end
    values = String[]
    for element in node.children
        push!(values, write_value!(writer, element))
    end
    type = get_value_type(writer, node.children[1])
    count = make_number_text(length(values))
    array = add_value!(writer, ["call ptr ", use_helper!(writer, HELPER_MAKE_ARRAY), "(ptr %table, i64 ", count, ", i64 ", get_size(type), ")"])
    elements = add_value!(writer, ["load ptr, ptr ", array])
    for index in 1:length(values)
        address = add_value!(writer, ["getelementptr ", type, ", ptr ", elements, ", i64 ", make_number_text(index - 1)])
        add_line!(writer, ["store ", type, " ", values[index], ", ptr ", address])
    end
    return array
end

function write_call!(writer::LlvmWriter, node::Node)
    arguments = String[]
    for argument in node.children
        value = write_value!(writer, argument)
        push!(arguments, combine_texts([get_value_type(writer, argument), " ", value]))
    end
    if node.target == 0
        return write_struct!(writer, node, arguments)
    end
    call = UInt8[]
    append_text!(call, combine_texts([" @f\$", make_number_text(node.target), "(ptr %table"]))
    for argument in arguments
        append_text!(call, ", ")
        append_text!(call, argument)
    end
    append_text!(call, ")")
    note_node!(writer, node)
    return add_call_line!(writer, node, make_text(call))
end

# Write a call. A function that gives no bytes has the type `void` in LLVM.
function add_call_line!(writer::LlvmWriter, node::Node, call::String)
    if has_data(writer.checker, node.type)
        return add_value!(writer, ["call ", get_value_type(writer, node), call])
    end
    add_line!(writer, ["call void", call])
    return "zeroinitializer"
end

# Make a value of a struct from its fields. A struct that can change gets memory of its own.
function write_struct!(writer::LlvmWriter, node::Node, arguments::Vector{String})
    layout = get_layout!(writer.checker, node.type)
    type = layout.fields_type
    if layout.is_mutable
        object = add_value!(writer, ["call ptr ", use_helper!(writer, HELPER_ALLOCATE), "(ptr %table, i64 ", get_size(type), ")"])
        for index in 1:length(arguments)
            address = add_value!(writer, ["getelementptr ", type, ", ptr ", object, ", i32 0, i32 ", make_number_text(index - 1)])
            add_line!(writer, ["store ", arguments[index], ", ptr ", address])
        end
        return object
    end
    value = "zeroinitializer"
    for index in 1:length(arguments)
        value = add_value!(writer, ["insertvalue ", type, " ", value, ", ", arguments[index], ", ", make_number_text(index - 1)])
    end
    return value
end

# The code that calls the function in the slot `index` of `called_slots` through the program table. The compiler can put the function
# itself into its place. `body` holds a call of it.
function write_caller(checker::FunctionChecker, body::Node, index::Int)
    node = find_call(body, index)
    number = combine_texts(["\$", make_number_text(index)])
    entry = combine_texts(["  %e = getelementptr ptr, ptr %table, i64 ", number, "\n  %f = load ptr, ptr %e\n"])
    result = get_result_type(checker, node.type)
    if node.kind == NODE_C_CALL
        return write_c_caller(node, result, number, entry)
    end
    types = String[]
    for argument in node.children
        push!(types, get_llvm_type!(checker, argument.type))
    end
    call = UInt8[]
    append_text!(call, combine_texts([result, " %f(ptr %table"]))
    append_arguments!(call, types)
    append_text!(call, ")")
    return write_caller_function(result, number, types, entry, make_text(call))
end

# A function that only calls another one.
function write_caller_function(result::String, number::String, types::Vector{String}, entry::String, call::String)
    signature = combine_texts([write_signature(result, number, "%table", types), " alwaysinline #0 {\n", entry])
    if result == "void"
        return combine_texts([signature, "  call ", call, "\n  ret void\n}\n"])
    end
    return combine_texts([signature, "  %r = call ", call, "\n  ret ", result, " %r\n}\n"])
end

# The first call in a tree that goes to the slot `index` of `called_slots`.
function find_call(node::Node, index::Int)::Node
    if node.target == index && (node.kind == NODE_C_CALL || node.kind == NODE_CALL)
        return node
    end
    for child in node.children
        call = find_call(child, index)
        if call.kind != NODE_NONE
            return call
        end
    end
    return make_node(NODE_NONE, 0, Node[])
end

# C has small numbers in a whole register.
function get_c_attribute(type::Int)
    if type == NAME_BOOL || type == NAME_UINT8
        return " zeroext"
    end
    return ""
end

# Put the numbers of the slots into the text of a function. The first number is that of the function itself.
function fill_slot_numbers(text::String, numbers::Vector{Int})
    bytes = UInt8[]
    append_filled!(bytes, text, numbers, "")
    return make_text(bytes)
end

# Append a text with other numbers in the place of `$0`, `$1`, …, and with a text before each of them.
function append_filled!(bytes::Vector{UInt8}, text::String, numbers::Vector{Int}, start::String)
    place = 1
    while place <= ncodeunits(text)
        byte = codeunit(text, place)
        place = place + 1
        if byte == UInt8(36)
            index = 0
            while is_digit(peek_byte(text, place))
                index = index * 10 + get_byte(text, place) - 48
                place = place + 1
            end
            append_text!(bytes, start)
            append_number!(bytes, numbers[index + 1])
        else
            push!(bytes, byte)
        end
    end
end

# The text of the code that calls a function from outside: `function(table, address, result, arguments)`. It reads the arguments
# from memory, where they lie as the fields of a struct, and it writes the result into memory. A process that is not written in
# the language calls each function in this way. The signature has the type of the result and those of the arguments, one in each
# line.
function compute_caller(program::Program, signature::Int)
    types = read_lines(program, get_text(program.names, signature))
    result = "void"
    if ask_has_data(program, types[1])
        result = ask_llvm_type(program, types[1])
    end
    arguments = String[]
    for index in 2:length(types)
        push!(arguments, ask_llvm_type(program, types[index]))
    end
    structure = combine_texts(["{ ", join_texts(arguments, ", "), " }"])
    bytes = UInt8[]
    append_text!(bytes, "define void @function(ptr %table, ptr %address, ptr %result, ptr %arguments) #0 {\n")
    call = [result, " %address(ptr %table"]
    for index in 1:length(arguments)
        number = make_number_text(index)
        append_text!(bytes, combine_texts(["  %p", number, " = getelementptr ", structure, ", ptr %arguments, i32 0, i32 ", make_number_text(index - 1), "\n"]))
        append_text!(bytes, combine_texts(["  %a", number, " = load ", arguments[index], ", ptr %p", number, "\n"]))
        push!(call, combine_texts([", ", arguments[index], " %a", number]))
    end
    push!(call, ")\n")
    if result == "void"
        append_text!(bytes, combine_texts(["  call ", combine_texts(call)]))
    else
        append_text!(bytes, combine_texts(["  %x = call ", combine_texts(call)]))
        append_text!(bytes, combine_texts(["  store ", result, " %x, ptr %result\n"]))
    end
    append_text!(bytes, "  ret void\n}\n")
    append_text!(bytes, LLVM_ATTRIBUTES)
    return make_text(bytes)
end
