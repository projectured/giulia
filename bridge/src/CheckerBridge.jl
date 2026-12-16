# Gives the answers of the new compiler in the data types of the prototype.

"The questions of the new compiler about a program, with the definitions that it has now."
struct Questions
    program::NewCompiler.Program
    definitions::Dict{String,Definition}
end

Questions() = Questions(NewCompiler.make_marked_program(), Dict())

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
end

function get_question(questions::Questions, kind::Int, slot::String)
    (; program) = questions
    return program.questions[NewCompiler.get_question!(program, kind, NewCompiler.get_number!(program.names, slot))]
end

get_answer_kind(slot::String) = endswith(slot, ')') ? NewCompiler.ASK_FUNCTION : NewCompiler.ASK_LAYOUT
get_answer_question(questions::Questions, slot::String) = get_question(questions, get_answer_kind(slot), slot)
get_answer_text(questions::Questions, slot::String) = questions.program.answers.texts[get_answer_question(questions, slot).answer]

find_name(questions::Questions, name::Int) = name == 0 ? nothing : questions.program.names.texts[name]

"The answer about the definition in a slot, as a check of the prototype."
function make_check(questions::Questions, slot::String)
    (; program) = questions
    number = NewCompiler.get_number!(program.names, slot)
    text = get_answer_text(questions, slot)
    is_struct = get_answer_kind(slot) == NewCompiler.ASK_LAYOUT
    answer = is_struct ? NewCompiler.ask_layout(program, number) : NewCompiler.read_function_answer(program, text)
    errors = map(CodeError, NewCompiler.find_lines(program, number, answer.error_nodes), answer.error_messages)
    is_struct && return StructCheck(errors, find_name(questions, answer.obstacle))
    types, called_slots = Union{String,Nothing}[], Dict{Int,String}()
    if !get_answer_question(questions, slot).is_in_circle
        tree = NewCompiler.ask_tree(program, number)
        checker = NewCompiler.check_function(program, number, tree)
        collect_types!(types, called_slots, questions, checker, tree.children[3])
    end
    return FunctionCheck(find_name(questions, answer.result_type), types, called_slots, errors, find_name(questions, answer.obstacle))
end

"Collect the type of each expression in the order of `convert_expression`, and the slot of each call."
function collect_types!(types, called_slots, questions::Questions, checker::NewCompiler.FunctionChecker, node::Node)
    children = node.kind == NewCompiler.NODE_ASSIGNMENT ? node.children[2:2] : node.children
    foreach(child -> collect_types!(types, called_slots, questions, checker, child), children)
    node.kind in (NewCompiler.NODE_BLOCK, NewCompiler.NODE_ASSIGNMENT, NewCompiler.NODE_IF, NewCompiler.NODE_RETURN) && return
    push!(types, find_name(questions, node.type))
    if node.kind == NewCompiler.NODE_CALL && node.target != 0
        called_slots[length(types)] = questions.program.names.texts[checker.called_slots[node.target]]
    end
end

"""
Check each definition of a program, with no answer from before.
"""
check_program(program::Program) = @lock COMPILER_LOCK begin
    questions = Questions()
    change_definitions!(questions, program.definitions)
    NewCompiler.update_program!(questions.program)
    checks = Dict{String,Check}(slot => make_check(questions, slot) for slot in keys(program.definitions))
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
