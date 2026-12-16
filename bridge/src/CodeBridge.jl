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

const EMPTY_PROGRAM = CheckedProgram(Program(Dict()), Dict(), Dict(), Dict(), Questions())

"""
Check a program and compute its keys. `previous` is a program that is checked already, such as the one before an edit. Its
answers hold again when all that they read is the same.
"""
make_checked_program(program::Program, previous::CheckedProgram = EMPTY_PROGRAM) = @lock COMPILER_LOCK begin
    questions = previous === EMPTY_PROGRAM ? Questions() : previous.questions
    change_definitions!(questions, program.definitions)
    NewCompiler.update_program!(questions.program)
    checked = CheckedProgram(program, Dict(), Dict(), Dict(), questions)
    for (slot, definition) in program.definitions
        record = checked.records[slot] = get_answer_question(questions, slot).reads
        if get(previous.records, slot, nothing) === record && haskey(previous.keys, slot) &&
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
compute_keys(program::Program, checks::Dict{String,Check}) = @lock COMPILER_LOCK begin
    is_last = isassigned(LAST_CHECKS) && first(LAST_CHECKS[]) === checks
    questions = is_last ? last(LAST_CHECKS[]) : make_checked_program(program).questions
    Dict(slot => compute_function_key(questions, slot) for (slot, check) in checks if check isa FunctionCheck && is_valid(check))
end

const SlotNumbers = Dict{String,Int}

function make_compile_work(store::Store, checked::CheckedProgram, key::String, slot::String)
    text, names = @lock COMPILER_LOCK begin
        # Another program of the chain can have the questions now.
        if checked.questions.definitions != checked.program.definitions
            change_definitions!(checked.questions, checked.program.definitions)
            NewCompiler.update_program!(checked.questions.program)
        end
        text, names = get_llvm_text(checked.questions, slot)
        NewCompiler.fill_slot_numbers(text, [get_slot_number!(store, name) for name in names]), names
    end
    return CompileWork(key, () -> text, Base.Event(), nothing)
end

make_compile_work(::Store, ::CheckedProgram, key::String, signature::SignatureInput) =
    (text = get_llvm_text(signature); CompileWork(key, () -> text, Base.Event(), nothing))

"The text for LLVM of the code that calls a function of a signature from outside."
get_llvm_text(signature::SignatureInput) = @lock COMPILER_LOCK begin
    questions = Questions()
    change_definitions!(questions, Dict{String,Definition}(definition.name => definition for definition in signature.structs))
    number = NewCompiler.get_number!(questions.program.names, join([signature.result_type; signature.argument_types], '\n'))
    NewCompiler.ask(questions.program, NewCompiler.ASK_CALLER, number)
end

# A program that runs compares the key of its state, so the key holds the names of the fields too.
describe_struct(definition::StructDefinition) = join([definition.name; ["$(field.name)::$(field.type)" for field in definition.fields]], ' ')
compute_key(signature::SignatureInput) = compute_key(join([get_llvm_text(signature); map(describe_struct, signature.structs)], '\n'))
