# A program with the keys of its functions, and the text for LLVM of each function.

"""
A program with the check of each definition and the key of each valid function. `records` says which record the last answer about each
definition has: for a function, the answer with its code, which also read the answer with its check. The programs of one chain of
edits share `questions`, which has the last of them.
"""
struct CheckedProgram
    program::Program
    checks::Dict{String,Check}
    keys::Dict{String,String}
    records::Dict{String,Tuple{Int,Ptr{UInt8}}}
    questions::Questions
end

const EMPTY_PROGRAM = CheckedProgram(Program(Dict()), Dict(), Dict(), Dict(), Questions(nothing))

"""
Check a program and compute its keys. `previous` is a program that is checked already, such as the one before an edit. Its
answers hold again when all that they read is the same.
"""
make_checked_program(program::Program, previous::CheckedProgram = EMPTY_PROGRAM) = @lock COMPILER_LOCK begin
    questions = previous === EMPTY_PROGRAM ? Questions() : previous.questions
    limit_size!(questions)
    change_definitions!(questions, program.definitions)
    Compiler.update_program!(questions.program)
    checked = CheckedProgram(program, Dict(), Dict(), Dict(), questions)
    for (slot, definition) in program.definitions
        kind = definition isa FunctionDefinition ? Compiler.ASK_CODE : Compiler.ASK_LAYOUT
        record = checked.records[slot] = CompilerMemory.get_identity(get_question(questions, kind, slot).reads)
        if get(previous.records, slot, nothing) == record && haskey(previous.keys, slot) &&
           previous.program.definitions[slot].text == definition.text
            checked.checks[slot] = previous.checks[slot]
            checked.keys[slot] = previous.keys[slot]
        else
            check = checked.checks[slot] = make_check(questions, slot)
            check isa FunctionCheck && is_valid(check) && (checked.keys[slot] = compute_function_key(questions, slot))
        end
    end
    foreach(slot -> checked.keys[slot] = compute_function_key(questions, slot), add_c_functions!(checked.checks))
    set_size_limit!(questions)
    return checked
end

# What changes the text for LLVM into a block of code.
const BLOCK_VERSION = bytes2hex(sha256(string(VERSION, Base.libllvm_version, (read(joinpath(@__DIR__, file), String) for file in ("Llvm.jl", "CodeBlock.jl"))...)))

compute_key(text::String) = bytes2hex(sha256(join((BLOCK_VERSION, get_processor()..., text), '\n')))

"The text for LLVM of the function in a slot, and the slots whose numbers it needs. `kind` says which code of the function."
function get_llvm_text(questions::Questions, slot::String, kind::Int = Compiler.ASK_CODE)
    (; program) = questions
    is_c_slot(slot) && update_library!(questions, slot)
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

"Whether a library of C has another version than at the check of the program. An agent can build a library and change no definition."
function has_new_library(checked::CheckedProgram)
    slots = filter(is_c_slot, keys(checked.checks))
    isempty(slots) && return false
    @lock COMPILER_LOCK begin
        questions = use_questions!(checked)
        return any(slot -> compute_function_key(questions, slot) != checked.keys[slot], slots)
    end
end

compute_function_key(questions::Questions, slot::String, kind::Int = Compiler.ASK_CODE) =
    ((text, slots) = get_llvm_text(questions, slot, kind); compute_key(string(text, join(slots, '\n'))))

"The key of each valid function of a program."
compute_keys(program::Program, checks::Dict{String,Check}) = @lock COMPILER_LOCK begin
    is_last = isassigned(LAST_CHECKS) && first(LAST_CHECKS[]) === checks
    questions = is_last ? last(LAST_CHECKS[]) : make_checked_program(program).questions
    Dict(slot => compute_function_key(questions, slot) for (slot, check) in checks if check isa FunctionCheck && is_valid(check))
end

"The questions of a program. Another program of its chain can have them now, so they get its definitions again."
function use_questions!(checked::CheckedProgram)
    (; questions, program) = checked
    if questions.source !== program.definitions
        change_definitions!(questions, program.definitions)
        Compiler.update_program!(questions.program)
    end
    return questions
end

"The number of each slot in the program table. The numbers never change in a store."
const SlotNumbers = Dict{String,Int}

function make_compile_work(store::Store, checked::CheckedProgram, key::String, slot::String, kind::Int = Compiler.ASK_CODE)
    text, names = @lock COMPILER_LOCK begin
        text, names = get_llvm_text(use_questions!(checked), slot, kind)
        Compiler.fill_slot_numbers(text, [get_slot_number!(store, name) for name in names]), names
    end
    return CompileWork(key, () -> text, Base.Event(), nothing)
end

make_compile_work(::Store, ::CheckedProgram, key::String, signature::SignatureInput) =
    (text = get_llvm_text(signature); CompileWork(key, () -> text, Base.Event(), nothing))

"The text for LLVM of the code that calls a function of a signature from outside."
get_llvm_text(signature::SignatureInput) = @lock COMPILER_LOCK begin
    questions = Questions()
    change_definitions!(questions, Dict{String,Definition}(definition.name => definition for definition in signature.structs))
    number = Compiler.get_number!(questions.program.names, join([signature.result_type; signature.argument_types], '\n'))
    Compiler.ask(questions.program, Compiler.ASK_CALLER, number)
end

# A program that runs compares the key of its state, so the key holds the names of the fields too.
describe_struct(definition::StructDefinition) = join([definition.name; ["$(field.name)::$(field.type)" for field in definition.fields]], ' ')
compute_key(signature::SignatureInput) = compute_key(join([get_llvm_text(signature); map(describe_struct, signature.structs)], '\n'))
