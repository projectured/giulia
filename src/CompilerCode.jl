# Compiles the compiler into machine code.

# The source of the compiler takes the block of a function out of an object file, and Julia runs it for this.
using .CompilerInJulia: BLOCK_ALIGNMENT, BLOCK_START_SIZE, NO_BLOCK_START, SECTION_REASON, has_changed_section, make_code_block, make_stored_block

"""
The machine code of the compiler. The place of a function in `slots` is its number `n`, and its slot has the number
`length(slots) + 1 - n`. The marks of the slots lie in memory in the other direction, so the mark of the function `n` is the
byte `n` of an array. The compiler reads this array when it records which of its functions ran. The closures in these functions
have the numbers after `length(slots)`, and no record names them: the function with a closure ran too.
"""
struct CompilerCode
    slots::Vector{String}
    texts::Vector{String}                    # the definitions of the functions
    other_texts::Vector{String}              # the structs and the constants, which each function can depend on
    signatures::Vector{String}               # the type of the result and those of the arguments, one in each line
    blocks::Vector{Vector{UInt8}}
    closures::Vector{String}                 # their slots
    closure_blocks::Vector{Vector{UInt8}}
    callers::Dict{String,Vector{UInt8}}      # for each signature, the code that calls a function of it
end

make_block(llvm_text::String, machine::Ptr{Cvoid}) = make_code_block(compile_llvm_text(llvm_text, machine))

"""
Compile the source of the compiler with `compiler`: the module `CompilerInJulia`, or the module `Compiler`, which runs the
machine code that this function made. The code runs on each processor, because the build of the package holds it.
"""
function compile_compiler(compiler::Module, source::String)
    program = compiler.make_program()
    reading = compiler.read_definitions(source, program.names)
    isempty(reading.error_lines) || error("the source of the compiler has errors:", ("\n  line $line: $message" for (line, message) in zip(reading.error_lines, reading.error_messages))...)
    texts = Dict(definition.slot => compiler.get_read_definition_text(reading, index) for (index, definition) in enumerate(reading.definitions))
    foreach(definition -> compiler.set_definition!(program, definition.slot, texts[definition.slot]), reading.definitions)
    compiler.update_program!(program)
    get_text(definition) = texts[definition.slot]

    is_function(definition) = compiler.find_function_name(program, definition.slot) != 0
    functions, others = filter(is_function, reading.definitions), filter(!is_function, reading.definitions)
    slots = [program.names.texts[definition.slot] for definition in functions]
    signatures = [compute_signature(compiler, program, definition) for definition in functions]
    closures = find_closures(compiler, program, slots)
    numbers = number_slots(slots, closures)
    make_slot_block(slot, machine) = make_block(compute_llvm_text(compiler, program, compiler.get_number!(program.names, slot), numbers), machine)
    blocks, closure_blocks, callers = with_target_machine(GENERAL_PROCESSOR) do machine
        map(slot -> make_slot_block(slot, machine), slots), map(slot -> make_slot_block(slot, machine), closures),
        Dict(signature => make_block(ask_compiler(compiler, program, compiler.ASK_CALLER, compiler.get_number!(program.names, signature)), machine)
             for signature in signatures)
    end
    return CompilerCode(slots, map(get_text, functions), map(get_text, others), signatures, blocks, closures, closure_blocks, callers)
end

"The number of the slot of each function and of each closure of the compiler, as `CompilerCode` describes them."
number_slots(slots::Vector{String}, closures::Vector{String}) =
    merge(Dict{String,Int}(slot => length(slots) + 1 - index for (index, slot) in enumerate(slots)), Dict{String,Int}(slot => length(slots) + index for (index, slot) in enumerate(closures)))

"The slots of the closures that some functions call, and of those inside of these closures."
function find_closures(compiler::Module, program, slots::Vector{String})
    closures = String[]
    for caller in Iterators.flatten((slots, closures))
        called = compiler.read_code(program, ask_compiler(compiler, program, compiler.ASK_CODE, compiler.get_number!(program.names, caller))).slots
        union!(closures, filter(startswith(compiler.CLOSURE_TYPE_START), program.names.texts[called]))
    end
    return closures
end

function ask_compiler(compiler::Module, program, kind::Int, name::Int)
    compiler.find_answer!(program, compiler.get_question!(program, kind, name))
    return compiler.ask(program, kind, name)
end

"""
The text for LLVM of a function, with the numbers of the slots that it calls. A type and a slot such as `ended String` have the number 0, because the compiler reads none. A function that the compiler makes, such as
the comparison of two arrays with `==`, has no number, so the source of the compiler can not call one.
"""
function compute_llvm_text(compiler::Module, program, slot::Int, numbers::Dict{String,Int})
    code = compiler.read_code(program, ask_compiler(compiler, program, compiler.ASK_CODE, slot))
    called = program.names.texts[code.slots]
    get_number(name) = get(numbers, name) do
        startswith(name, r"type |ended ") ? 0 : error("the function $(program.names.texts[slot]) of the compiler calls $name, which is no definition of its source")
    end
    return compiler.fill_slot_numbers(code.text, map(get_number, called))
end

function compute_signature(compiler::Module, program, definition)
    answer = compiler.read_function_answer(program, ask_compiler(compiler, program, compiler.ASK_FUNCTION, definition.slot))
    get_name(number) = program.names.texts[number]
    if answer.result_type == 0
        errors = [string("line ", line, ": ", message) for (line, message) in zip(compiler.find_lines(program, definition.slot, answer.error_nodes), answer.error_messages)]
        obstacles = [string("it needs ", get_name(obstacle)) for obstacle in compiler.list_obstacle_definitions(program, answer.obstacles)]
        error("the compiler does not accept its function $(get_name(definition.slot)): ", join([errors; obstacles], "; "))
    end
    arguments = definition.tree.children[1].children
    return join([get_name(answer.result_type); [get_name(argument.children[1].name) for argument in arguments]], '\n')
end
