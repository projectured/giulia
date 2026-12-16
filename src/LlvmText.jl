# Writes the LLVM text of a function from its `CompileInput`.
#
# Each function gets the program table as a hidden first argument. The entry of the slot `n` is the
# address at `table + 8n`, and the mark of the slot is the byte at `table - n`. A function marks its
# slot when it starts, and it calls another function through the entry of its slot.

"""
The number of each slot in the program table. The numbers never change in a store.
"""
const SlotNumbers = Dict{String,Int}

mutable struct LlvmWriter
    const input::CompileInput
    const slot_numbers::SlotNumbers
    const text::IOBuffer
    const variable_types::Dict{String,String}     # the LLVM type of each variable
    name_count::Int
end

# Optimizations must not call a function of the C library, because the code can hold no address. A
# function with a large frame touches each page of it, so that a full stack always reaches the pages
# without access at its end, and never the memory behind them.
const LLVM_ATTRIBUTES = "nounwind \"no-builtins\" \"probe-stack\"=\"inline-asm\""

"The text of a module with one function, whose name is `function`."
function write_llvm_function(input::CompileInput, slot_numbers::SlotNumbers)
    writer = LlvmWriter(input, slot_numbers, IOBuffer(), Dict(), 0)
    definition = input.definition
    parameters = [string(", ", get_llvm_type(input.structs, argument.type), " %argument", index)
                  for (index, argument) in enumerate(definition.arguments)]
    print(writer.text, "define ", get_llvm_result_type(input.structs, input.result_type), " @function(ptr %table", join(parameters), ") ", LLVM_ATTRIBUTES, " {\n")
    mark = add_value!(writer, "getelementptr i8, ptr %table, i64 -$(slot_numbers[get_slot(definition)])")
    add_line!(writer, "store i8 1, ptr $mark")
    for (index, argument) in enumerate(definition.arguments)
        add_variable!(writer, argument.name, argument.type)
        add_line!(writer, "store $(writer.variable_types[argument.name]) %argument$index, ptr $(get_variable(argument.name))")
    end
    add_variables!(writer, definition.body)
    write_block!(writer, definition.body)
    print(writer.text, "}\n")
    return String(take!(writer.text))
end

function get_llvm_type(structs::Vector{StructDefinition}, type::String)
    type == "Int" && return "i64"
    type == "Bool" && return "i1"
    definition = structs[findfirst(definition -> definition.name == type, structs)]
    return string("{ ", join((get_llvm_type(structs, field.type) for field in definition.fields), ", "), " }")
end

has_data(structs::Vector{StructDefinition}, type::String) =
    type in BUILTIN_TYPES || any(field -> has_data(structs, field.type), structs[findfirst(definition -> definition.name == type, structs)].fields)

"The type that a function returns. LLVM 20 to 23 crash when a call gives a struct without data."
get_llvm_result_type(structs::Vector{StructDefinition}, type::String) = has_data(structs, type) ? get_llvm_type(structs, type) : "void"

get_type(writer::LlvmWriter, expression::Expression) =
    get_llvm_type(writer.input.structs, writer.input.expression_types[expression.index])

# A name of Julia can hold each letter of Unicode, and a quoted LLVM name can hold each byte.
get_variable(name::String) = "%\"variable $name\""

add_line!(writer::LlvmWriter, line::String) = print(writer.text, "  ", line, '\n')

function add_value!(writer::LlvmWriter, instruction::String)
    value = string("%value", writer.name_count += 1)
    add_line!(writer, "$value = $instruction")
    return value
end

function add_variable!(writer::LlvmWriter, name::String, type::String)
    haskey(writer.variable_types, name) && return
    writer.variable_types[name] = get_llvm_type(writer.input.structs, type)
    add_line!(writer, "$(get_variable(name)) = alloca $(writer.variable_types[name])")
end

# The memory of each variable is made at the start of the function, and LLVM turns it into registers.
function add_variables!(writer::LlvmWriter, block::Vector{Statement})
    for statement in block
        if statement isa AssignmentStatement
            add_variable!(writer, statement.name, writer.input.expression_types[statement.value.index])
        elseif statement isa IfStatement
            add_variables!(writer, statement.then_block)
            add_variables!(writer, statement.else_block)
        end
    end
end

"Write the statements of a block. Return whether a path reaches the end of the block."
write_block!(writer::LlvmWriter, block::Vector{Statement}) = all(statement -> write_statement!(writer, statement), block)

function write_statement!(writer::LlvmWriter, statement::AssignmentStatement)
    value = write_expression!(writer, statement.value)
    add_line!(writer, "store $(get_type(writer, statement.value)) $value, ptr $(get_variable(statement.name))")
    return true
end

function write_statement!(writer::LlvmWriter, statement::ReturnStatement)
    value = write_expression!(writer, statement.value)
    add_line!(writer, has_data(writer.input.structs, writer.input.result_type) ? "ret $(get_type(writer, statement.value)) $value" : "ret void")
    return false
end

function write_statement!(writer::LlvmWriter, statement::IfStatement)
    condition = write_expression!(writer, statement.condition)
    number = writer.name_count += 1
    add_line!(writer, "br i1 $condition, label %then$number, label %else$number")
    can_continue = false
    for (label, block) in ("then" => statement.then_block, "else" => statement.else_block)
        print(writer.text, label, number, ":\n")
        if write_block!(writer, block)
            add_line!(writer, "br label %end$number")
            can_continue = true
        end
    end
    can_continue && print(writer.text, "end", number, ":\n")
    return can_continue
end

"Write the instructions of an expression. Return the name of its value, or its constant."
write_expression!(writer::LlvmWriter, expression::LiteralExpression) = string(expression.value)

write_expression!(writer::LlvmWriter, expression::VariableExpression) =
    add_value!(writer, "load $(get_type(writer, expression)), ptr $(get_variable(expression.name))")

const LLVM_OPERATIONS = Dict("+" => "add", "-" => "sub", "*" => "mul", "<" => "icmp slt", "==" => "icmp eq")

function write_expression!(writer::LlvmWriter, expression::OperationExpression)
    left = write_expression!(writer, expression.left)
    right = write_expression!(writer, expression.right)
    return add_value!(writer, "$(LLVM_OPERATIONS[expression.operator]) $(get_type(writer, expression.left)) $left, $right")
end

function write_expression!(writer::LlvmWriter, expression::FieldExpression)
    object = write_expression!(writer, expression.object)
    type = writer.input.expression_types[expression.object.index]
    definition = writer.input.structs[findfirst(definition -> definition.name == type, writer.input.structs)]
    position = findfirst(field -> field.name == expression.field, definition.fields)
    return add_value!(writer, "extractvalue $(get_type(writer, expression.object)) $object, $(position - 1)")
end

function write_expression!(writer::LlvmWriter, expression::CallExpression)
    type = get_type(writer, expression)
    arguments = [string(get_type(writer, argument), ' ', write_expression!(writer, argument)) for argument in expression.arguments]
    slot = get(writer.input.called_slots, expression.index, nothing)
    if slot === nothing
        # The name is a struct, and the call makes a value of it.
        return foldl((value, (position, argument)) -> add_value!(writer, "insertvalue $type $value, $argument, $(position - 1)"),
                     enumerate(arguments); init = "zeroinitializer")
    end
    entry = add_value!(writer, "getelementptr ptr, ptr %table, i64 $(writer.slot_numbers[slot])")
    address = add_value!(writer, "load ptr, ptr $entry")
    call = "$address($(join(["ptr %table"; arguments], ", ")))"
    has_data(writer.input.structs, writer.input.expression_types[expression.index]) && return add_value!(writer, "call $type $call")
    add_line!(writer, "call void $call")
    return "zeroinitializer"
end

"""
The only input of the step that makes the code of a signature. This code calls a function of the
signature: `function(table, address, result, arguments)`. It reads the arguments from memory, where
they lie as the fields of a struct, and it writes the result into memory. A process that is not
written in the language calls each function in this way.
"""
struct SignatureInput
    argument_types::Vector{String}
    result_type::String
    structs::Vector{StructDefinition}
end

function make_signature_input(program::Program, argument_types::Vector{String}, result_type::String)
    structs = Dict{String,StructDefinition}()
    foreach(type -> collect_structs!(structs, program, type), [argument_types; result_type])
    return SignatureInput(argument_types, result_type, sort!(collect(values(structs)); by = definition -> definition.name))
end

function write_compile_input(io::IO, input::SignatureInput)
    print(io, "(signature ", join(input.argument_types, ' '), ") ", input.result_type)
    for definition in input.structs
        print(io, '\n')
        write_content(io, definition)
    end
end

function write_llvm_signature(input::SignatureInput)
    types = [get_llvm_type(input.structs, type) for type in input.argument_types]
    result_type = get_llvm_result_type(input.structs, input.result_type)
    structure = string("{ ", join(types, ", "), " }")
    loads = join("  %place$index = getelementptr $structure, ptr %arguments, i32 0, i32 $(index - 1)\n  %argument$index = load $type, ptr %place$index\n"
                 for (index, type) in enumerate(types))
    arguments = join([", $type %argument$index" for (index, type) in enumerate(types)])
    call = "call $result_type %address(ptr %table$arguments)"
    call_and_store = result_type == "void" ? call : "%value = $call\n  store $result_type %value, ptr %result"
    return """
        define void @function(ptr %table, ptr %address, ptr %result, ptr %arguments) $LLVM_ATTRIBUTES {
        $loads  $call_and_store
          ret void
        }
        """
end
