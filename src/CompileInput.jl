# What the machine code of a function is made from. The key of a function is the hash of this
# object, and the object is the only input of the step that makes machine code. So the key holds
# each fact that the machine code can depend on.

using SHA: sha256

"""
The only input of the step that makes machine code. `structs` holds each struct that a type of the
function reaches, sorted by name. The lines and the text of a definition are not in the key, so no
machine code can depend on them.
"""
struct CompileInput
    definition::FunctionDefinition
    result_type::String
    expression_types::Vector{String}
    called_slots::Dict{Int,String}
    structs::Vector{StructDefinition}
end

"""
Make the input for the function in a slot of a checked program. Its check must be valid.
"""
function make_compile_input(program::Program, checks::Dict{String,Check}, slot::String)
    definition = program.definitions[slot]::FunctionDefinition
    check = checks[slot]::FunctionCheck
    is_valid(check) || throw(ArgumentError("$slot has an error or is blocked"))
    expression_types = convert(Vector{String}, check.expression_types)
    structs = Dict{String,StructDefinition}()
    collect_structs!(structs, program, check.result_type)
    foreach(argument -> collect_structs!(structs, program, argument.type), definition.arguments)
    foreach(type -> collect_structs!(structs, program, type), expression_types)
    return CompileInput(definition, check.result_type, expression_types, check.called_slots,
                        sort!(collect(values(structs)); by = definition -> definition.name))
end

function collect_structs!(structs::Dict{String,StructDefinition}, program::Program, type::String)
    definition = get(program.definitions, type, nothing)
    definition isa StructDefinition && !haskey(structs, type) || return
    structs[type] = definition
    foreach(field -> collect_structs!(structs, program, field.type), definition.fields)
end

# The sources of the compiler, so that a change of the compiler gives each function a new key.
const COMPILER_VERSION = bytes2hex(sha256(string(
    VERSION, Base.libllvm_version, (read(joinpath(@__DIR__, file), String) for file in sort!(readdir(@__DIR__)))...)))

"""
The key of an input: equal keys mean equal machine code.
"""
function compute_key(input)
    text = IOBuffer(; sizehint = 1024)
    print(text, COMPILER_VERSION, ' ')
    join(text, get_processor(), ' ')
    print(text, '\n')
    write_compile_input(text, input)
    return bytes2hex(sha256(take!(text)))
end

"The key of each valid function of a checked program, by slot."
compute_keys(program::Program, checks::Dict{String,Check}) =
    Dict{String,String}(slot => compute_key(make_compile_input(program, checks, slot))
                        for (slot, check) in checks if check isa FunctionCheck && is_valid(check))

function write_compile_input(io::IO, input::CompileInput)
    write_content(io, input.definition)
    print(io, '\n', input.result_type)
    for (index, type) in enumerate(input.expression_types)
        print(io, '\n', type)
        haskey(input.called_slots, index) && print(io, ' ', input.called_slots[index])
    end
    for definition in input.structs
        print(io, '\n')
        write_content(io, definition)
    end
end

# The content of a definition, without comments, spaces and lines. A name holds no space and no
# parenthesis, so two different contents never give one text.

function write_content(io::IO, definition::StructDefinition)
    print(io, "(struct ", definition.name)
    write_content(io, definition.fields)
    print(io, ')')
end

function write_content(io::IO, definition::FunctionDefinition)
    print(io, "(function ", definition.name)
    write_content(io, definition.arguments)
    print(io, ' ', something(definition.result_type, "()"))
    write_content(io, definition.body)
    print(io, ')')
end

write_content(io::IO, name::TypedName) = print(io, "(:: ", name.name, ' ', name.type, ')')

function write_content(io::IO, parts::Vector)
    print(io, " (")
    foreach(part -> write_content(io, part), parts)
    print(io, ')')
end

function write_content(io::IO, statement::AssignmentStatement)
    print(io, "(= ", statement.name, ' ')
    write_content(io, statement.value)
    print(io, ')')
end

function write_content(io::IO, statement::IfStatement)
    print(io, "(if ")
    write_content(io, statement.condition)
    write_content(io, statement.then_block)
    write_content(io, statement.else_block)
    print(io, ')')
end

function write_content(io::IO, statement::ReturnStatement)
    print(io, "(return ")
    write_content(io, statement.value)
    print(io, ')')
end

write_content(io::IO, expression::LiteralExpression) = print(io, "(literal ", expression.value, ')')
write_content(io::IO, expression::VariableExpression) = print(io, "(variable ", expression.name, ')')

function write_content(io::IO, expression::OperationExpression)
    print(io, '(', expression.operator, ' ')
    write_content(io, expression.left)
    write_content(io, expression.right)
    print(io, ')')
end

function write_content(io::IO, expression::CallExpression)
    print(io, "(call ", expression.name)
    write_content(io, expression.arguments)
    print(io, ')')
end

function write_content(io::IO, expression::FieldExpression)
    print(io, "(field ", expression.field, ' ')
    write_content(io, expression.object)
    print(io, ')')
end

"""
Each function that a run from some slots can reach through its calls, with these slots.
"""
function find_reached_slots(checks::Dict{String,Check}, slots)
    reached = Set{String}(slots)
    waiting = collect(String, reached)
    while !isempty(waiting)
        for slot in values((checks[pop!(waiting)]::FunctionCheck).called_slots)
            slot in reached && continue
            push!(reached, slot)
            push!(waiting, slot)
        end
    end
    return reached
end
