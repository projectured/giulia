# Writes the text for LLVM of the operators and of the functions of the language.

# Each operator has its own function. So a change of one operator reaches only the functions that use it.
function write_operator!(writer::LlvmWriter, node::Node)
    if node.name == NAME_PLUS
        return write_plus!(writer, node)
    elseif node.name == NAME_MINUS
        return write_minus!(writer, node)
    elseif node.name == NAME_TIMES
        return write_times!(writer, node)
    elseif node.name == NAME_LESS
        return write_less!(writer, node)
    elseif node.name == NAME_GREATER
        return write_greater!(writer, node)
    elseif node.name == NAME_LESS_EQUAL
        return write_less_equal!(writer, node)
    elseif node.name == NAME_GREATER_EQUAL
        return write_greater_equal!(writer, node)
    elseif node.name == NAME_EQUAL
        return write_equal!(writer, node)
    elseif node.name == NAME_NOT_EQUAL
        return write_not_equal!(writer, node)
    elseif node.name == NAME_NOT
        return write_not!(writer, node)
    elseif node.name == NAME_AND || node.name == NAME_OR
        return write_choice!(writer, node)
    elseif node.name == NAME_AMPERSAND
        return write_operation!(writer, node, "and ")
    elseif node.name == NAME_BAR
        return write_operation!(writer, node, "or ")
    end
    return write_shift!(writer, node)
end

function write_plus!(writer::LlvmWriter, node::Node)
    return write_operation!(writer, node, "add ")
end

function write_minus!(writer::LlvmWriter, node::Node)
    return write_operation!(writer, node, "sub ")
end

function write_times!(writer::LlvmWriter, node::Node)
    return write_operation!(writer, node, "mul ")
end

function write_less!(writer::LlvmWriter, node::Node)
    return write_comparison!(writer, node, "lt ")
end

function write_greater!(writer::LlvmWriter, node::Node)
    return write_comparison!(writer, node, "gt ")
end

function write_less_equal!(writer::LlvmWriter, node::Node)
    return write_comparison!(writer, node, "le ")
end

function write_greater_equal!(writer::LlvmWriter, node::Node)
    return write_comparison!(writer, node, "ge ")
end

function write_comparison!(writer::LlvmWriter, node::Node, comparison::String)
    if is_signed(node.children[1].type)
        return write_operation!(writer, node, combine_texts(["icmp s", comparison]))
    end
    return write_operation!(writer, node, combine_texts(["icmp u", comparison]))
end

function is_signed(type::Int)
    return type == NAME_INT || type == NAME_INT32
end

function write_equal!(writer::LlvmWriter, node::Node)
    if node.children[1].type != NAME_STRING
        return write_operation!(writer, node, "icmp eq ")
    end
    left = write_value!(writer, node.children[1])
    right = write_value!(writer, node.children[2])
    return add_value!(writer, ["call i1 ", use_helper!(writer, HELPER_EQUAL_TEXTS), "(ptr %table, ptr ", left, ", ptr ", right, ")"])
end

function write_not_equal!(writer::LlvmWriter, node::Node)
    if node.children[1].type != NAME_STRING
        return write_operation!(writer, node, "icmp ne ")
    end
    return add_value!(writer, ["xor i1 ", write_equal!(writer, node), ", true"])
end

function write_not!(writer::LlvmWriter, node::Node)
    return add_value!(writer, ["xor i1 ", write_value!(writer, node.children[1]), ", true"])
end

function write_operation!(writer::LlvmWriter, node::Node, instruction::String)
    left = write_value!(writer, node.children[1])
    right = write_value!(writer, node.children[2])
    return add_value!(writer, [instruction, get_value_type(writer, node.children[1]), " ", left, ", ", right])
end

# `&&` and `||` compute their second value only when the first one does not decide.
function write_choice!(writer::LlvmWriter, node::Node)
    left = write_value!(writer, node.children[1])
    number = make_label_number!(writer)
    left_label = writer.label
    if node.name == NAME_AND
        add_line!(writer, ["br i1 ", left, ", label %right", number, ", label %end", number])
    else
        add_line!(writer, ["br i1 ", left, ", label %end", number, ", label %right", number])
    end
    add_label!(writer, "right", number)
    right = write_value!(writer, node.children[2])
    right_label = writer.label
    add_line!(writer, ["br label %end", number])
    add_label!(writer, "end", number)
    return add_value!(writer, ["phi i1 [ ", left, ", %", left_label, " ], [ ", right, ", %", right_label, " ]"])
end

# A shift works on 64 bits, and the rest of the bits goes away after it. A negative distance shifts to the other side.
function write_shift!(writer::LlvmWriter, node::Node)
    type = node.children[1].type
    value = write_value!(writer, node.children[1])
    distance = write_value!(writer, node.children[2])
    if node.name == NAME_SHIFT_LEFT
        wide = write_wide!(writer, type, value, is_signed(type))
        result = add_value!(writer, ["call i64 ", use_helper!(writer, HELPER_SHIFT_LEFT), "(i64 ", wide, ", i64 ", distance, ", i1 ", get_flag_text(is_signed(type)), ")"])
        return write_narrow!(writer, type, result)
    end
    wide = write_wide!(writer, type, value, false)
    result = add_value!(writer, ["call i64 ", use_helper!(writer, HELPER_SHIFT_RIGHT), "(i64 ", wide, ", i64 ", distance, ")"])
    return write_narrow!(writer, type, result)
end

function get_flag_text(flag::Bool)
    if flag
        return "true"
    end
    return "false"
end

# A number with 64 bits. With `is_signed`, the highest bit of a smaller number fills the new bits.
function write_wide!(writer::LlvmWriter, type::Int, value::String, is_signed::Bool)
    if type == NAME_POINTER
        return add_value!(writer, ["ptrtoint ptr ", value, " to i64"])
    elseif type == NAME_INT || type == NAME_UINT64
        return value
    elseif is_signed
        return add_value!(writer, ["sext ", get_plain_llvm_type(type), " ", value, " to i64"])
    end
    return add_value!(writer, ["zext ", get_plain_llvm_type(type), " ", value, " to i64"])
end

# The lowest bits of a number with 64 bits.
function write_narrow!(writer::LlvmWriter, type::Int, value::String)
    if type == NAME_INT || type == NAME_UINT64
        return value
    end
    return add_value!(writer, ["trunc i64 ", value, " to ", get_plain_llvm_type(type)])
end

# Change a number into another type. A number that does not fit ends the run.
function write_conversion!(writer::LlvmWriter, node::Node)
    from = node.children[1].type
    value = write_value!(writer, node.children[1])
    note_node!(writer, node)
    wide = write_wide!(writer, from, value, is_signed(from))
    if from == node.name || from == NAME_BOOL || from == NAME_UINT8 || from == NAME_INT32 && node.name == NAME_INT
        return write_narrow!(writer, node.name, wide)
    elseif is_signed(from) && node.name == NAME_INT32
        # The numbers from -2^31 to 2^31 - 1 are those from 0 to 2^32 - 1 after this addition.
        moved = add_value!(writer, ["add i64 ", wide, ", 2147483648"])
        write_check!(writer, ["icmp ult i64 ", moved, ", 4294967296"], FAULT_NUMBER, wide, "0")
    elseif is_signed(from) || node.name != NAME_UINT64
        write_check!(writer, ["icmp ult i64 ", wide, ", ", get_limit(node.name)], FAULT_NUMBER, wide, "0")
    end
    return write_narrow!(writer, node.name, wide)
end

# The first number that does not fit into a type. The bits of a negative number mean a number from 2^63 on here, so it fits into no
# type that this function is asked for. The last limit is 2^63.
function get_limit(type::Int)
    if type == NAME_UINT8
        return "256"
    elseif type == NAME_INT32
        return "2147483648"
    elseif type == NAME_UINT32
        return "4294967296"
    end
    return "-9223372036854775808"
end

# Write a check. The run ends when the condition is false, and the report gets the fault and two numbers.
function write_check!(writer::LlvmWriter, condition::Vector{String}, fault::Int, first::String, second::String)
    is_good = add_value!(writer, condition)
    add_line!(writer, ["call void ", use_helper!(writer, HELPER_CHECK), "(ptr %table, i1 ", is_good, ", i64 ", make_number_text(fault), ", i64 ", first,
        ", i64 ", second, ")"])
end

function write_error!(writer::LlvmWriter, node::Node)
    text = write_value!(writer, node.children[1])
    note_node!(writer, node)
    address = add_value!(writer, ["ptrtoint ptr ", text, " to i64"])
    add_line!(writer, ["call void ", use_helper!(writer, HELPER_STOP), "(ptr %table, i64 ", make_number_text(FAULT_ERROR), ", i64 ", address, ", i64 0)"])
    add_line!(writer, ["unreachable"])
end

# A call of a function of the language.
function write_language_call!(writer::LlvmWriter, node::Node)
    if node.name == NAME_XOR
        return write_operation!(writer, node, "xor ")
    elseif node.name == NAME_DIV || node.name == NAME_REM
        return write_division!(writer, node)
    elseif node.name == NAME_LENGTH
        return write_length!(writer, write_value!(writer, node.children[1]))
    elseif node.name == NAME_PUSH
        return write_push!(writer, node)
    elseif node.name == NAME_POP
        return write_pop!(writer, node)
    elseif node.name == NAME_COPY
        return write_copy!(writer, node)
    elseif node.name == NAME_CODEUNIT
        return write_codeunit!(writer, node)
    end
    text = write_value!(writer, node.children[1])
    return add_value!(writer, ["load i64, ptr ", text])
end

# The smallest number divided by -1 does not fit, so it ends the run in Julia too. The rest of this division is 0.
function write_division!(writer::LlvmWriter, node::Node)
    type = get_value_type(writer, node)
    left = write_value!(writer, node.children[1])
    right = write_value!(writer, node.children[2])
    note_node!(writer, node)
    write_check!(writer, ["icmp ne ", type, " ", right, ", 0"], FAULT_DIVISION, "0", "0")
    if !is_signed(node.type)
        if node.name == NAME_DIV
            return add_value!(writer, ["udiv ", type, " ", left, ", ", right])
        end
        return add_value!(writer, ["urem ", type, " ", left, ", ", right])
    end
    is_minus_one = add_value!(writer, ["icmp eq ", type, " ", right, ", -1"])
    if node.name == NAME_REM
        divisor = add_value!(writer, ["select i1 ", is_minus_one, ", ", type, " 1, ", type, " ", right])
        return add_value!(writer, ["srem ", type, " ", left, ", ", divisor])
    end
    smallest = make_number_text(SMALLEST_INTEGER)
    if node.type == NAME_INT32
        smallest = "-2147483648"
    end
    is_smallest = add_value!(writer, ["icmp eq ", type, " ", left, ", ", smallest])
    is_too_large = add_value!(writer, ["and i1 ", is_minus_one, ", ", is_smallest])
    write_check!(writer, ["xor i1 ", is_too_large, ", true"], FAULT_DIVISION, "0", "0")
    return add_value!(writer, ["sdiv ", type, " ", left, ", ", right])
end

function write_push!(writer::LlvmWriter, node::Node)
    array = write_value!(writer, node.children[1])
    value = write_value!(writer, node.children[2])
    type = get_value_type(writer, node.children[2])
    place = add_value!(writer, ["call i64 ", use_helper!(writer, HELPER_ADD_ELEMENT), "(ptr %table, ptr ", array, ", i64 ", get_size(type), ")"])
    elements = add_value!(writer, ["load ptr, ptr ", array])
    address = add_value!(writer, ["getelementptr ", type, ", ptr ", elements, ", i64 ", place])
    add_line!(writer, ["store ", type, " ", value, ", ptr ", address])
    if writer.is_traced
        note_write!(writer, node.children[1].type, array, add_value!(writer, ["add i64 ", place, ", 1"]))
    end
    return "zeroinitializer"
end

function write_pop!(writer::LlvmWriter, node::Node)
    array = write_value!(writer, node.children[1])
    type = get_value_type(writer, node)
    note_node!(writer, node)
    place = add_value!(writer, ["call i64 ", use_helper!(writer, HELPER_REMOVE_ELEMENT), "(ptr %table, ptr ", array, ")"])
    note_write!(writer, node.children[1].type, array, "0")
    elements = add_value!(writer, ["load ptr, ptr ", array])
    address = add_value!(writer, ["getelementptr ", type, ", ptr ", elements, ", i64 ", place])
    return add_value!(writer, ["load ", type, ", ptr ", address])
end

function write_copy!(writer::LlvmWriter, node::Node)
    array = write_value!(writer, node.children[1])
    type = get_llvm_type!(writer.checker, get_element_type(writer.checker.program.names, node.type))
    return add_value!(writer, ["call ptr ", use_helper!(writer, HELPER_COPY_ARRAY), "(ptr %table, ptr ", array, ", i64 ", get_size(type), ")"])
end

# `String(copy(bytes))` makes the text directly from `bytes`, because nothing else can see the copy.
function write_new_text!(writer::LlvmWriter, node::Node)
    bytes = node.children[1]
    array = write_value!(writer, bytes.children[1])
    return add_value!(writer, ["call ptr ", use_helper!(writer, HELPER_MAKE_TEXT), "(ptr %table, ptr ", array, ")"])
end

# A text is the address of its length, and its bytes are after it.
function write_codeunit!(writer::LlvmWriter, node::Node)
    text = write_value!(writer, node.children[1])
    index = write_value!(writer, node.children[2])
    count = add_value!(writer, ["load i64, ptr ", text])
    note_node!(writer, node)
    add_line!(writer, ["call void ", use_helper!(writer, HELPER_CHECK_INDEX), "(ptr %table, i64 ", index, ", i64 ", count, ")"])
    place = add_value!(writer, ["add i64 ", index, ", 7"])
    address = add_value!(writer, ["getelementptr i8, ptr ", text, ", i64 ", place])
    return add_value!(writer, ["load i8, ptr ", address])
end
