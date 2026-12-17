# The functions of C libraries. A C function has a slot too, with a name such as `ccall((:strlen, LIBC))`, where `LIBC` is a constant
# with the name of the library. The code in this slot is a function of the program that gives the address of the C function. It asks
# the machine, which opens the library at the first call. So the C function has a key and a mark as each other function.

# The slot of a C function, with the names of the function and of its library.
function get_c_slot!(names::TextTable, name::Int, library::Int)
    return get_number!(names, combine_texts(["ccall((:", get_text(names, name), ", ", get_text(names, library), "))"]))
end

const C_SLOT_START = "ccall((:"

function is_c_slot(names::TextTable, slot::Int)
    return starts_with(get_text(names, slot), C_SLOT_START)
end

# The place of the comma in the name of the slot of a C function.
function find_c_comma(text::String)
    place = ncodeunits(C_SLOT_START) + 1
    while get_byte(text, place) != 44
        place = place + 1
    end
    return place
end

function get_c_name(names::TextTable, slot::Int)
    text = get_text(names, slot)
    return get_text_part(text, ncodeunits(C_SLOT_START) + 1, find_c_comma(text) - 1)
end

# The constant with the name of the library of a C function.
function get_c_library(names::TextTable, slot::Int)
    text = get_text(names, slot)
    return get_text_part(text, find_c_comma(text) + 2, ncodeunits(text) - 2)
end

# The text for LLVM of the function that gives the address of a C function. The text has the version of the library and what the program
# declares about the function. So when one of them changes, the slot gets another key, and no result of a test with the old key holds.
function write_c_function(program::Program, slot::Int)
    library = ask_tree(program, get_number!(program.names, get_c_library(program.names, slot)))
    if !is_library_constant(library)
        return ""
    end
    value = library.children[1]
    file_name = get_text(program.names, value.name)
    version = ask(program, ASK_LIBRARY, value.name)
    bytes = UInt8[]
    append_text!(bytes, combine_texts(["; the version of the library is ", version, "\n"]))
    if is_c_function_pure(program, slot)
        append_text!(bytes, "; the result depends only on the arguments\n")
    end
    append_c_text!(bytes, "@library", file_name)
    append_c_text!(bytes, "@name", get_c_name(program.names, slot))
    append_text!(bytes, combine_texts(["define ptr @f\$0(ptr %table) #0 {\n  %k = getelementptr i8, ptr %table, i64 -\$0\n  store i8 1, ptr %k\n",
        read_machine(9), "  %r = call ptr %f(ptr %table, i64 \$0, ptr @library, ptr @name)\n  ret ptr %r\n}\n", LLVM_ATTRIBUTES]))
    return make_text(bytes)
end

# A constant in LLVM with the bytes of a text and a zero byte.
function append_c_text!(bytes::Vector{UInt8}, name::String, text::String)
    append_text!(bytes, combine_texts([name, " = private unnamed_addr constant [", make_number_text(ncodeunits(text) + 1), " x i8] c\""]))
    append_constant_bytes!(bytes, text)
    append_text!(bytes, "\\00\"\n")
end

function is_library_constant(tree::Node)
    if tree.kind != NODE_CONSTANT
        return false
    end
    value = tree.children[1]
    return value.kind == NODE_TEXT
end

# Whether the program declares that the result of a C function depends only on its arguments, and that the function changes nothing. The
# declaration is a constant such as `const LIBC_strlen_is_pure = true`.
function is_c_function_pure(program::Program, slot::Int)
    names = program.names
    library = ask_shown_name(program, get_number!(names, get_c_library(names, slot)))
    constant = get_number!(names, combine_texts([library, "_", get_c_name(names, slot), "_is_pure"]))
    numbers = read_lines(program, ask(program, ASK_CONSTANTS, constant))
    if length(numbers) > 1
        return false
    elseif length(numbers) == 1
        constant = numbers[1]
    end
    declaration = ask_tree(program, constant)
    if declaration.kind != NODE_CONSTANT
        return false
    end
    value = declaration.children[1]
    return value.kind == NODE_BOOL && value.name == 1
end

function find_c_call_type!(checker::FunctionChecker, node::Node)
    names = checker.program.names
    library = node.children[1].name
    if is_library_constant(ask_tree(checker.program, library))
        add_call!(checker, node, get_c_slot!(names, node.name, library))
    else
        add_check_error!(checker, node, combine_texts(["there is no constant ", get_text(names, library), " with the name of a library"]))
    end
    types = node.children[3].children
    for index in 1:length(types)
        check_c_argument!(checker, node.children[index + 3], types[index].name)
    end
    if node.children[2].name == NAME_CVOID
        return NAME_NOTHING
    end
    return node.children[2].name
end

# A text, and an array of numbers or of addresses, go to C as the address of their first byte.
function check_c_argument!(checker::FunctionChecker, node::Node, type::Int)
    found = find_value_type!(checker, node)
    if found == 0 || found == type || type == NAME_POINTER && is_c_memory(checker.program.names, found)
        return
    end
    add_check_error!(checker, node, combine_texts(["C needs ", get_text(checker.program.names, type), ", ", describe_value(checker, node), " gives ",
        get_text(checker.program.names, found)]))
end

function is_c_memory(names::TextTable, type::Int)
    if type == NAME_STRING
        return true
    elseif !is_vector_type(names, type)
        return false
    end
    element_type = get_element_type(names, type)
    return is_number_type(element_type) || element_type == NAME_POINTER
end

function write_c_call!(writer::LlvmWriter, node::Node)
    types = node.children[3].children
    arrays = String[]                        # that C can change, and the types of these arrays
    array_types = Int[]
    call = UInt8[]
    append_text!(call, combine_texts([" @f\$", make_number_text(node.target), "(ptr %table"]))
    for index in 1:length(types)
        argument = node.children[index + 3]
        value = write_value!(writer, argument)
        if types[index].name == NAME_POINTER
            if is_vector_type(writer.checker.program.names, argument.type)
                push!(arrays, value)
                push!(array_types, argument.type)
            end
            value = write_c_address!(writer, argument, value)
        end
        append_text!(call, combine_texts([", ", get_c_type(types[index].name), " ", value]))
    end
    append_text!(call, ")")
    note_node!(writer, node)
    result = add_call_line!(writer, node, make_text(call))
    for index in 1:length(arrays)
        note_write!(writer, array_types[index], arrays[index], "-1")
    end
    return result
end

# The address that C gets for a text or an array: that of the first byte.
function write_c_address!(writer::LlvmWriter, node::Node, value::String)
    if node.type == NAME_STRING
        return add_value!(writer, ["getelementptr i8, ptr ", value, ", i64 8"])
    elseif node.type == NAME_POINTER
        return value
    end
    return add_value!(writer, ["load ptr, ptr ", value])
end

# The type of an argument of a C function.
function get_c_type(type::Int)
    return combine_texts([get_plain_llvm_type(type), get_c_attribute(type)])
end

# The code that calls a C function. The function in the slot gives the address.
function write_c_caller(node::Node, result::String, number::String, entry::String)
    types = String[]
    for type in node.children[3].children
        push!(types, get_c_type(type.name))
    end
    call = UInt8[]
    append_text!(call, combine_texts([get_c_attribute(node.children[2].name), " ", result, " %c("]))
    for place in 1:length(types)
        if place > 1
            append_text!(call, ", ")
        end
        append_text!(call, combine_texts([types[place], " %a", make_number_text(place)]))
    end
    append_text!(call, ")")
    return write_caller_function(result, number, types, combine_texts([entry, "  %c = call ptr %f(ptr %table)\n"]), make_text(call))
end
