# Gives the answers of the new compiler in the data types of the prototype.

"""
The questions of the new compiler about a program, with the definitions that it has now. `source` is the table that gave them.
Each edit uses more memory. When the questions use more than `size_limit` bytes, they start again.
"""
mutable struct Questions
    const definitions::Dict{String,Definition}
    source::Dict{String,Definition}
    size_limit::Int
    program::NewCompiler.Program
    Questions(::Nothing) = new(Dict(), Dict(), typemax(Int))          # the questions of no program
end

# The variable `GIULIA_SETTINGS` of the environment has the settings of the compiler, such as `copy limit=0`. A `,` is between two.
Questions() = (questions = Questions(nothing); questions.program = make_program_with_settings(); questions)

function make_program_with_settings()
    program = NewCompiler.make_marked_program()
    for setting in eachsplit(get(ENV, "GIULIA_SETTINGS", ""), ','; keepempty = false)
        name, value = split(setting, '=')
        NewCompiler.set_input!(program, NewCompiler.ASK_SETTING, NewCompiler.get_number!(program.names, String(name)), String(value))
    end
    return program
end

get_used_size(questions::Questions) = CompilerMemory.get_used_size(CompilerMemory.get_region(questions.program))

# What is in the memory of the first check stays, and what the edits add is for the most part not used again.
set_size_limit!(questions::Questions) = questions.size_limit == typemax(Int) && (questions.size_limit = 2 * get_used_size(questions) + 1 << 28)

"Forget all answers when they use too much memory. The programs of the chain give their definitions again."
function limit_size!(questions::Questions)
    get_used_size(questions) > questions.size_limit || return
    questions.program = make_program_with_settings()
    questions.size_limit = typemax(Int)
    empty!(questions.definitions)
    questions.source = questions.definitions
    return nothing
end

"Change the program of the questions into another one."
function change_definitions!(questions::Questions, definitions::Dict{String,Definition})
    (; program) = questions
    change(slot, text) = NewCompiler.set_definition!(program, NewCompiler.get_number!(program.names, slot), text)
    for slot in setdiff(keys(questions.definitions), keys(definitions))
        change(slot, "")
        delete!(questions.definitions, slot)
    end
    for (slot, definition) in definitions
        known = get(questions.definitions, slot, nothing)
        known !== nothing && known.text == definition.text && continue
        change(slot, definition.text)
        questions.definitions[slot] = definition
    end
    questions.source = definitions
    return nothing
end

function get_question(questions::Questions, kind::Int, slot::String)
    (; program) = questions
    return program.questions[NewCompiler.get_question!(program, kind, NewCompiler.get_number!(program.names, slot))]
end

get_answer_kind(slot::String) = endswith(slot, ')') ? NewCompiler.ASK_FUNCTION : NewCompiler.ASK_LAYOUT
get_answer_question(questions::Questions, slot::String) = get_question(questions, get_answer_kind(slot), slot)
get_answer_text(questions::Questions, slot::String) = questions.program.answers.texts[get_answer_question(questions, slot).answer]

find_name(questions::Questions, name::Int) = name == 0 ? nothing : questions.program.names.texts[name]

"The answer about the definition in a slot, as a check of the prototype. A constant has the check of a struct without errors."
function make_check(questions::Questions, slot::String)
    (; program, definitions) = questions
    definition = definitions[slot]
    definition isa ConstantDefinition && return StructCheck([], nothing)
    number = NewCompiler.get_number!(program.names, slot)
    answer = definition isa StructDefinition ? NewCompiler.ask_layout(program, number) : NewCompiler.read_function_answer(program, get_answer_text(questions, slot))
    errors = map(CodeError, NewCompiler.find_lines(program, number, answer.error_nodes), answer.error_messages)
    obstacle = find_name(questions, answer.obstacle)
    definition isa StructDefinition && return StructCheck(errors, obstacle)
    called_slots = Dict(index => program.names.texts[name] for (index, name) in enumerate(answer.called_slots))
    return FunctionCheck(find_name(questions, answer.result_type), [], called_slots, errors, obstacle)
end

is_c_slot(slot::String) = startswith(slot, NewCompiler.C_SLOT_START)

"Add a check without errors for each C function that the functions of a program call, because its code has a key and a slot too."
function add_c_functions!(checks::Dict{String,Check})
    called_slots = Set(slot for check in values(checks) if check isa FunctionCheck for slot in values(check.called_slots) if is_c_slot(slot))
    foreach(slot -> checks[slot] = C_FUNCTION_CHECK, called_slots)
    return called_slots
end

const C_FUNCTION_CHECK = FunctionCheck(nothing, [], Dict(), [], nothing)

"""
Check each definition of a program, with no answer from before.
"""
check_program(program::Program) = @lock COMPILER_LOCK begin
    questions = Questions()
    change_definitions!(questions, program.definitions)
    NewCompiler.update_program!(questions.program)
    checks = Dict{String,Check}(slot => make_check(questions, slot) for slot in keys(program.definitions))
    add_c_functions!(checks)
    LAST_CHECKS[] = (checks, questions)
    return checks
end

# The last `checks` of `check_program` or `check_slot!`, with their questions.
const LAST_CHECKS = Ref{Tuple{Any,Questions}}()

"Check the definition in one slot, with the answers that `checks` has already."
check_slot!(checks::Dict{String,Check}, program::Program, slot::String) = @lock COMPILER_LOCK begin
    if !isassigned(LAST_CHECKS) || first(LAST_CHECKS[]) !== checks
        LAST_CHECKS[] = (checks, Questions())
        change_definitions!(last(LAST_CHECKS[]), program.definitions)
    end
    questions = last(LAST_CHECKS[])
    name = NewCompiler.get_number!(questions.program.names, slot)
    NewCompiler.find_answer!(questions.program, NewCompiler.get_question!(questions.program, get_answer_kind(slot), name))
    return checks[slot] = make_check(questions, slot)
end
