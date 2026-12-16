# The keys and the machine code of a program that the new compiler checked.

"""
A program with the check of each definition and the key of each valid function. `records` holds what the answer about each
definition read. The programs of one chain of edits share `questions`, which has the last of them.
"""
struct CheckedProgram
    program::Program
    checks::Dict{String,Check}
    keys::Dict{String,String}
    records::Dict{String,Vector{Int}}
    questions::Questions
end

"""
Check a program and compute its keys. `previous` is a program that is checked already, such as the one before an edit. Its
answers hold again when all that they read is the same.
"""
function make_checked_program(program::Program, previous::Union{CheckedProgram,Nothing} = nothing)
    questions = previous === nothing ? Questions() : previous.questions
    change_definitions!(questions, program.definitions)
    NewCompiler.update_program!(questions.program)
    checked = CheckedProgram(program, Dict(), Dict(), Dict(), questions)
    for (slot, definition) in program.definitions
        record = checked.records[slot] = get_answer_question(questions, slot).reads
        if previous !== nothing && get(previous.records, slot, nothing) === record && haskey(previous.keys, slot) &&
           previous.program.definitions[slot].text == definition.text
            checked.checks[slot] = previous.checks[slot]
            checked.keys[slot] = previous.keys[slot]
        else
            check = checked.checks[slot] = make_check(questions, slot)
            check isa FunctionCheck && is_valid(check) && (checked.keys[slot] = compute_function_key(questions, slot))
        end
    end
    return checked
end

# What changes the text for LLVM into a block of code.
const BLOCK_VERSION = bytes2hex(sha256(string(VERSION, Base.libllvm_version, (read(joinpath(PROTOTYPE, file), String) for file in ("Llvm.jl", "CodeBlock.jl"))...)))

compute_key(text::String) = bytes2hex(sha256(join((BLOCK_VERSION, get_processor()..., text), '\n')))

"The text for LLVM of the function in a slot, and the slots whose numbers it needs."
function get_llvm_text(questions::Questions, slot::String)
    answer = NewCompiler.read_function_answer(questions.program, get_answer_text(questions, slot))
    return answer.llvm_text, [slot; [questions.program.names.texts[name] for name in answer.called_slots]]
end

compute_function_key(questions::Questions, slot::String) = ((text, slots) = get_llvm_text(questions, slot); compute_key(string(text, join(slots, '\n'))))

"The key of each valid function of a program."
function compute_keys(program::Program, checks::Dict{String,Check})
    is_last = isassigned(LAST_CHECKS) && first(LAST_CHECKS[]) === checks
    questions = is_last ? last(LAST_CHECKS[]) : make_checked_program(program).questions
    return Dict(slot => compute_function_key(questions, slot) for (slot, check) in checks if check isa FunctionCheck && is_valid(check))
end

const SlotNumbers = Dict{String,Int}

"""
Make sure that the store has the machine code of functions of a checked program. Return the offset of each function in the code
file, and the slots of those that the compiler made now.
"""
function compile_functions!(store::Store, checked::CheckedProgram, slots)
    offsets, compiled = Dict{String,Int}(), String[]
    change_definitions!(checked.questions, checked.program.definitions)
    NewCompiler.update_program!(checked.questions.program)
    change_store!(store) do
        for slot in slots
            key = checked.keys[slot]
            offset = find_code(store, key)
            if offset === nothing
                text, names = get_llvm_text(checked.questions, slot)
                text = NewCompiler.fill_slot_numbers(text, [get_slot_number!(store, name) for name in names])
                offset = add_code!(store, key, make_code_block(compile_llvm_text(text)))
                push!(compiled, slot)
            end
            offsets[slot] = offset
        end
    end
    return offsets, compiled
end

"""
Make sure that the store has the code that calls a function of a signature from outside. Return its offset in the code file.
"""
function compile_signature!(store::Store, program::Program, argument_types::Vector{String}, result_type::String)
    questions = Questions()
    change_definitions!(questions, filter(((_, definition),) -> definition isa StructDefinition, program.definitions))
    signature = NewCompiler.get_number!(questions.program.names, join([result_type; argument_types], '\n'))
    text = NewCompiler.ask(questions.program, NewCompiler.ASK_CALLER, signature)
    key = compute_key(text)
    return change_store!(store) do
        @something find_code(store, key) add_code!(store, key, make_code_block(compile_llvm_text(text)))
    end
end

"The structs that the types of a signature reach, sorted by name. A program that runs compares those of its state."
struct SignatureInput
    structs::Vector{StructDefinition}
end

function make_signature_input(program::Program, argument_types::Vector{String}, result_type::String)
    structs = Dict{String,StructDefinition}()
    foreach(type -> collect_structs!(structs, program, type), [argument_types; result_type])
    return SignatureInput(sort!(collect(values(structs)); by = definition -> definition.name))
end

describe_struct(definition::StructDefinition) = join([definition.name; ["$(field.name)::$(field.type)" for field in definition.fields]], ' ')
compute_key(input::SignatureInput) = compute_key(join(map(describe_struct, input.structs), '\n'))
