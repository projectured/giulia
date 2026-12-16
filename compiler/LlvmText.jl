# Writes the text for LLVM of a function whose types are known.
#
# Each function gets the program table as a hidden first argument. The entry of the slot `n` is the address at `table + 8n`, and
# the mark of the slot is the byte at `table - n`. A function marks its slot when it starts, and it calls another function through
# the entry of its slot. The text does not hold the numbers of the slots, because each store has its own: `$0` stands for the number
# of the function itself, and `$2` for the one of the second slot that it calls. `fill_slot_numbers` puts the numbers in.

# Optimizations must not call a function of the C library, because the code can hold no address. A function with a large frame
# touches each page of it, so that a full stack always reaches the pages without access at its end.
const LLVM_ATTRIBUTES = " nounwind \"no-builtins\" \"probe-stack\"=\"inline-asm\" {\n"

mutable struct LlvmWriter
    checker::FunctionChecker
    bytes::Vector{UInt8}
    count::Int                               # the values and the labels that have a number
end

function write_function_text(checker::FunctionChecker)
    writer = LlvmWriter(checker, UInt8[], 0)
    append_text!(writer.bytes, combine_texts(["define ", get_result_type(checker, checker.result_type), " @function(ptr %table"]))
    arguments = checker.tree.children[1].children
    for index in 1:length(arguments)
        append_text!(writer.bytes, combine_texts([", ", get_llvm_type!(checker, checker.variable_types[index]), " %a", make_number_text(index)]))
    end
    append_text!(writer.bytes, ")")
    append_text!(writer.bytes, LLVM_ATTRIBUTES)
    mark = add_value!(writer, ["getelementptr i8, ptr %table, i64 -\$0"])
    add_line!(writer, ["store i8 1, ptr ", mark])
    # LLVM turns the memory of a variable into registers.
    for index in 1:length(checker.variables)
        add_line!(writer, [get_variable(index), " = alloca ", get_llvm_type!(checker, checker.variable_types[index])])
    end
    for index in 1:length(arguments)
        type = get_llvm_type!(checker, checker.variable_types[index])
        add_line!(writer, ["store ", type, " %a", make_number_text(index), ", ptr ", get_variable(index)])
    end
    write_statements!(writer, checker.tree.children[3])
    append_text!(writer.bytes, "}\n")
    return make_text(writer.bytes)
end

function get_variable(index::Int)
    return combine_texts(["%v", make_number_text(index)])
end

function get_llvm_type!(checker::FunctionChecker, type::Int)
    if is_builtin_type(type)
        return get_builtin_llvm_type(type)
    end
    layout = get_layout!(checker, type)
    return layout.llvm_type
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
    if is_builtin_type(type)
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

function add_label!(writer::LlvmWriter, name::String, number::String)
    append_text!(writer.bytes, name)
    append_text!(writer.bytes, number)
    append_text!(writer.bytes, ":\n")
end

# Write the statements of a block. Return whether a path reaches its end.
function write_statements!(writer::LlvmWriter, block::Node)::Bool
    for statement in block.children
        if statement.kind == NODE_ASSIGNMENT
            value = write_value!(writer, statement.children[2])
            type = get_value_type(writer, statement.children[2])
            add_line!(writer, ["store ", type, " ", value, ", ptr ", get_variable(statement.target)])
        elseif statement.kind == NODE_IF
            if !write_if!(writer, statement)
                return false
            end
        else
            write_return!(writer, statement.children[1])
            return false
        end
    end
    return true
end

function write_return!(writer::LlvmWriter, node::Node)
    value = write_value!(writer, node)
    if has_data(writer.checker, node.type)
        add_line!(writer, ["ret ", get_value_type(writer, node), " ", value])
    else
        add_line!(writer, ["ret void"])
    end
end

function write_if!(writer::LlvmWriter, node::Node)::Bool
    condition = write_value!(writer, node.children[1])
    writer.count = writer.count + 1
    number = make_number_text(writer.count)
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

# Write the instructions of an expression. Return the name of its value, or its constant.
function write_value!(writer::LlvmWriter, node::Node)::String
    if node.kind == NODE_INTEGER
        return make_number_text(node.name)
    elseif node.kind == NODE_BOOL
        if node.name == 1
            return "true"
        end
        return "false"
    elseif node.kind == NODE_NAME
        return add_value!(writer, ["load ", get_value_type(writer, node), ", ptr ", get_variable(node.target)])
    elseif node.kind == NODE_FIELD
        return write_field!(writer, node)
    elseif node.name == NAME_PLUS
        return write_plus!(writer, node)
    elseif node.name == NAME_MINUS
        return write_minus!(writer, node)
    elseif node.name == NAME_TIMES
        return write_times!(writer, node)
    elseif node.name == NAME_LESS
        return write_less!(writer, node)
    elseif node.name == NAME_EQUAL
        return write_equal!(writer, node)
    end
    return write_call!(writer, node)
end

function write_field!(writer::LlvmWriter, node::Node)
    object = write_value!(writer, node.children[1])
    type = get_value_type(writer, node.children[1])
    return add_value!(writer, ["extractvalue ", type, " ", object, ", ", make_number_text(node.target - 1)])
end

# Each operator has its own function. So a change of one operator reaches only the functions that use it.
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
    return write_operation!(writer, node, "icmp slt ")
end

function write_equal!(writer::LlvmWriter, node::Node)
    return write_operation!(writer, node, "icmp eq ")
end

function write_operation!(writer::LlvmWriter, node::Node, instruction::String)
    left = write_value!(writer, node.children[1])
    right = write_value!(writer, node.children[2])
    return add_value!(writer, [instruction, get_value_type(writer, node.children[1]), " ", left, ", ", right])
end

function write_call!(writer::LlvmWriter, node::Node)
    arguments = String[]
    for argument in node.children
        value = write_value!(writer, argument)
        push!(arguments, combine_texts([get_value_type(writer, argument), " ", value]))
    end
    type = get_value_type(writer, node)
    if node.target == 0
        # The name is a struct, and the call makes a value of it.
        value = "zeroinitializer"
        for index in 1:length(arguments)
            value = add_value!(writer, ["insertvalue ", type, " ", value, ", ", arguments[index], ", ", make_number_text(index - 1)])
        end
        return value
    end
    entry = add_value!(writer, ["getelementptr ptr, ptr %table, i64 \$", make_number_text(node.target)])
    address = add_value!(writer, ["load ptr, ptr ", entry])
    call = UInt8[]
    append_text!(call, address)
    append_text!(call, "(ptr %table")
    for argument in arguments
        append_text!(call, ", ")
        append_text!(call, argument)
    end
    append_text!(call, ")")
    if has_data(writer.checker, node.type)
        return add_value!(writer, ["call ", type, " ", make_text(call)])
    end
    add_line!(writer, ["call void ", make_text(call)])
    return "zeroinitializer"
end

# Put the numbers of the slots into the text of a function. The first number is that of the function itself.
function fill_slot_numbers(text::String, numbers::Vector{Int})
    bytes = UInt8[]
    place = 1
    while place <= ncodeunits(text)
        byte = get_byte(text, place)
        place = place + 1
        if byte == 36
            index = 0
            while is_digit(peek_byte(text, place))
                index = index * 10 + get_byte(text, place) - 48
                place = place + 1
            end
            append_number!(bytes, numbers[index + 1])
        else
            append_byte!(bytes, byte)
        end
    end
    return make_text(bytes)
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
    append_text!(bytes, "define void @function(ptr %table, ptr %address, ptr %result, ptr %arguments)")
    append_text!(bytes, LLVM_ATTRIBUTES)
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
    return make_text(bytes)
end
