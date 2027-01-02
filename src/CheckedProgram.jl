# A program with the keys of its functions, and the text for LLVM of each function.

"""
A program with the check of each definition and the key of the code of each valid function. `records` says which record the last answer about each
definition has: for a function, the answer with its code, which also read the answer with its check. `made_callers` are the functions and the constants that need a slot
without a definition: a C function, the value of a computed constant, the description of a type, or a slot behind a call with values of open types. The programs of one chain of edits share `questions`, which has the last of them.
"""
struct CheckedProgram
    program::Program
    checks::Dict{String,Check}
    keys::Dict{String,String}
    records::Dict{String,Tuple{Int,Ptr{UInt8}}}
    made_callers::Set{String}
    questions::Questions
end

const EMPTY_PROGRAM = CheckedProgram(Program(Dict{String,Definition}()), Dict(), Dict(), Dict(), Set(), Questions(nothing))

"""
Check a program and compute its keys. `previous` is a program that is checked already, such as the one before an edit. Its
answers hold again when all that they read is the same. When the compiler had this program before, only the slots with another answer are visited, and those that another definition blocks.
"""
make_checked_program(program::Program, previous::CheckedProgram = EMPTY_PROGRAM) = @lock COMPILER_LOCK begin
    questions = previous === EMPTY_PROGRAM ? Questions() : previous.questions
    limit_size!(questions)
    use_program!(questions, program)
    slots = find_answered_slots!(questions, previous.program)
    checked = slots === nothing ? CheckedProgram(program, Dict(), Dict(), Dict(), Set(), questions) :
              CheckedProgram(program, map(copy, (previous.checks, previous.keys, previous.records, previous.made_callers))..., questions)
    if slots !== nothing
        # The methods that block a call with open values are in the answer about the selection. The answer about the caller stays the same when they change.
        append!(slots, (slot for (slot, check) in previous.checks if !isempty(check.blocked_by)))
        # The message about a circle of calls has a mark, and the answer about the first function of the circle has its methods. So the message can change, and the answer with it does not.
        has_circle(slot) = haskey(program.definitions, slot) && contains(get_answer_text(questions, slot), Compiler.CIRCLE_MARK)
        append!(slots, filter(has_circle, [slot for (slot, check) in previous.checks if !isempty(check.errors)]))
        made_slots = get_made_slots(previous.checks, previous.made_callers)
        foreach(table -> foreach(slot -> delete!(table, slot), Iterators.flatten((slots, made_slots))), (checked.checks, checked.keys, checked.records, checked.made_callers))
    end
    for slot in something(slots, keys(program.definitions))
        haskey(program.definitions, slot) || continue
        definition = program.definitions[slot]
        kind, answer_slot = find_answer_kind(questions, slot)
        kind == Compiler.ASK_FUNCTION && (kind = Compiler.ASK_CODE)
        record = checked.records[slot] = CompilerMemory.get_identity(get_question(questions, kind, answer_slot).reads)
        if get(previous.records, slot, nothing) == record && haskey(previous.keys, slot) && isempty(previous.checks[slot].blocked_by) &&
           previous.program.definitions[slot].text == definition.text
            checked.checks[slot] = previous.checks[slot]
            checked.keys[slot] = previous.keys[slot]
        else
            check = checked.checks[slot] = make_check(questions, slot)
            add_key!(checked.keys, questions, slot, check)
        end
        isempty(get_made_slots(checked.checks, (slot,))) || push!(checked.made_callers, slot)
    end
    for slot in add_made_checks!(checked.checks, questions, checked.made_callers)
        add_key!(checked.keys, questions, slot, checked.checks[slot])
    end
    set_size_limit!(questions)
    return checked
end

# What changes the text for LLVM into a block of code: four files, the version of LLVM, and the processor.
const BLOCK_SOURCE = bytes2hex(sha256(string((read(joinpath(@__DIR__, "..", file), String) for file in ("src/Llvm.jl", "server/CodeBlock.gl", "server/CallTable.gl", "server/FrameSizes.gl"))...)))

compute_key(text::String) = bytes2hex(sha256(join((BLOCK_SOURCE, get_llvm_version(), get_processor()..., text), '\n')))

"The text for LLVM of the function in a slot, and the slots whose numbers it needs. `kind` says which code of the function."
function get_llvm_text(questions::Questions, slot::String, kind::Int = Compiler.ASK_CODE)
    (; program) = questions
    is_c_slot(slot) && !(slot in MEMORY_SLOTS) && update_library!(questions, slot)
    number = Compiler.get_question!(program, kind, Compiler.get_number!(program.names, slot))
    Compiler.find_answer!(program, number)
    code = Compiler.read_code(program, program.answers.texts[program.questions[number].answer])
    return code.text, [program.names.texts[name] for name in code.slots]
end

# Give the compiler the version of the library of a C function. It is the hash of the file that the system finds now.
function update_library!(questions::Questions, slot::String)
    (; program) = questions
    library = Compiler.ask_tree(program, Compiler.get_number!(program.names, Compiler.get_c_library(program.names, Compiler.get_number!(program.names, slot))))
    Compiler.is_library_constant(library) || return
    name = only(library.children).name
    Compiler.set_input!(program, Compiler.ASK_LIBRARY, name, compute_library_version(program.names.texts[name]))
    Compiler.update_program!(program)
end

const LIBRARY_VERSIONS = Dict{Tuple{String,Float64,Int},String}()

"The hash of the file of a library, or an empty text when the system finds none."
function compute_library_version(name::String)
    path = Libdl.find_library(name)
    path = path == "" ? "" : Libdl.dlpath(path)
    path == "" && return ""
    status = stat(path)
    return get!(() -> bytes2hex(open(sha256, path)), LIBRARY_VERSIONS, (path, status.mtime, status.size))
end

"A result of a test holds again when each C function that ran depends only on its arguments. The program declares this."
depends_only_on_arguments(checked::CheckedProgram, slot::String) = !is_c_slot(slot) || @lock COMPILER_LOCK begin
    (; program) = use_questions!(checked)
    Compiler.is_c_function_pure(program, Compiler.get_number!(program.names, slot))
end

"Whether a method declares `outside_effect`. A test that does has the clocks of the system."
declares_outside_effect(checked::CheckedProgram, slot::String) = @lock COMPILER_LOCK begin
    (; program) = use_questions!(checked)
    Compiler.declares_outside_effect(program, Compiler.get_number!(program.names, slot))
end

"Whether a library of C has another version than at the check of the program. An agent can build a library and change no definition."
function has_new_library(checked::CheckedProgram)
    slots = filter(is_c_slot, get_made_slots(checked.checks, checked.made_callers))
    isempty(slots) && return false
    @lock COMPILER_LOCK begin
        questions = use_questions!(checked)
        return any(slot -> compute_function_key(questions, slot) != checked.keys[slot], slots)
    end
end

compute_function_key(questions::Questions, slot::String, kind::Int = Compiler.ASK_CODE) = compute_code_key(get_llvm_text(questions, slot, kind)...)

compute_code_key(text::String, slots::Vector{String}) = compute_key(string(text, join(slots, '\n')))

"The key of each valid function of a program."
compute_keys(program::Program, checks::Dict{String,Check}) = @lock COMPILER_LOCK begin
    is_last = isassigned(LAST_CHECKS) && first(LAST_CHECKS[]) === checks
    questions = is_last ? last(LAST_CHECKS[]) : make_checked_program(program).questions
    function_keys = Dict{String,String}()
    foreach(((slot, check),) -> add_key!(function_keys, questions, slot, check), checks)
    return function_keys
end

"""
Put the key of the code of a slot into `keys`. A function with an error has no code. A method with type parameters has none either, because only its exact
codes run, and each one has a slot of its own.
"""
function add_key!(keys::Dict{String,String}, questions::Questions, slot::String, check::Check)
    check isa FunctionCheck && is_valid(check) || return
    text, slots = get_llvm_text(questions, slot)
    isempty(text) || (keys[slot] = compute_code_key(text, slots))
end

"The questions of a program. Another program of its chain can have them now, so they get this one again."
use_questions!(checked::CheckedProgram) = use_program!(checked.questions, checked.program)

"The text for LLVM of the code that calls a function of a signature from outside."
get_llvm_text(signature::SignatureInput) = @lock COMPILER_LOCK begin
    questions = use_program!(Questions(), make_program(Definition[signature.structs; signature.targets]))
    number = Compiler.get_number!(questions.program.names, join([signature.result_type; signature.argument_types], '\n'))
    Compiler.ask(questions.program, Compiler.ASK_CALLER, number)
end

# A program that runs compares the key of its state, so the key holds the names of the fields too.
describe_struct(definition::StructDefinition) = join([definition.name; ["$(field.name)::$(field.type)" for field in definition.fields]], ' ')
compute_key(signature::SignatureInput) = compute_key(join([get_llvm_text(signature); map(describe_struct, signature.structs)], '\n'))
