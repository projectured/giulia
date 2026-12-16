# The commands of an agent. An answer is JSON, or a text: the text of a program, or the help after a
# wrong command.

struct Answer
    is_good::Bool
    text::String
end

make_answer(is_good::Bool, value::NamedTuple) = Answer(is_good, string(sprint(write_json, value), '\n'))

struct RequestException <: Exception
    message::String
end

const MAXIMUM_PAUSE = 3_600_000

const USAGE = """
    usage:
      giulia branch <new branch> <branch>       make a branch from another one
      giulia set <branch>                       put the definitions of the input into a branch
      giulia delete <branch> <slot>             remove a definition, such as 'wrap(Int)'
      giulia show <branch> [<slot>]             print the program, or one definition and what uses it
      giulia test <branch>                      give the result of each test
      giulia run <branch> [<milliseconds>]      run the program until this command ends, and print each state and
                                                each edit that it takes; the time is the pause between two steps
      giulia merge <from> <into> [<slot>...] [-]
                                                bring the edits of one branch into another one; for a slot that
                                                both changed, the input after `-` has the definition that holds,
                                                and a slot in the command is removed
    """

"""
Answer one request, with an `Answer` or with a `ProgramRun` for the command `run`. A request that fails changes nothing.
"""
function answer_request!(server::Server, arguments::Vector{String}, input::String)
    try
        return answer_command!(server, arguments, input)
    catch exception
        exception isa ReadException && return make_answer(false, (; errors = [(; error.line, error.message) for error in exception.errors]))
        exception isa MergeException && return make_answer(false, (; conflicts = [
            (; conflict.slot, from = get_text(conflict.source), into = get_text(conflict.target)) for conflict in exception.conflicts]))
        exception isa Union{StoreException,RequestException,RefusedException} && return make_answer(false, (; error = exception.message))
        exception isa InterruptException && rethrow()
        report_fault!(server, "a request gave a fault in the server: $(join(arguments, ' '))", exception)
        return make_answer(false, (; error = describe_fault(exception)))
    end
end

function answer_command!(server::Server, arguments::Vector{String}, input::String)
    command, parameters = isempty(arguments) ? ("", String[]) : (arguments[1], arguments[2:end])
    if command == "branch" && length(parameters) == 2
        return answer_branch!(server, parameters...)
    elseif command == "set" && length(parameters) == 1
        return answer_edit!(program -> set_definitions!(server.store, parameters[1], input, program), server, parameters[1])
    elseif command == "delete" && length(parameters) == 2
        return answer_edit!(program -> delete_definition!(server.store, parameters[1], parameters[2], program), server, parameters[1])
    elseif command == "show" && length(parameters) == 1
        return Answer(true, write_program(get_branch_state!(server, parameters[1]).checked.program))
    elseif command == "show" && length(parameters) == 2
        return answer_definition!(server, parameters...)
    elseif command == "test" && length(parameters) == 1
        return answer_tests!(server, parameters[1])
    elseif command == "run" && length(parameters) in (1, 2)
        pause = tryparse(Int, get(parameters, 2, "100"))
        pause in 0:MAXIMUM_PAUSE || throw(RequestException("the pause is a number of milliseconds from 0 to $MAXIMUM_PAUSE"))
        state = get_branch_state!(server, parameters[1])
        return start_run!(server.store, parameters[1], state.number, state.checked, pause, server.time_limit)
    elseif command == "merge" && length(parameters) >= 2
        return answer_merge!(server, parameters[1], parameters[2], parameters[3:end], input)
    end
    return Answer(false, USAGE)
end

function answer_branch!(server::Server, name::String, source::String)
    create_branch!(server.store, name, source)
    state = server.branches[name] = get_branch_state!(server, source)
    return make_answer(true, (; branch = name, program = state.number))
end

"Edit a branch with a function that gets its program. Answer with what changed and what is wrong now."
function answer_edit!(edit::Function, server::Server, branch::String)
    before = get_branch_state!(server, branch).checked
    edit(before.program)
    state = get_branch_state!(server, branch)
    after = state.checked
    slots = sort!([slot for slot in union(keys(before.program.definitions), keys(after.program.definitions))
                   if get(before.program.definitions, slot, nothing) !== get(after.program.definitions, slot, nothing)])
    errors = sort!([(; slot, error.line, error.message) for (slot, check) in after.checks for error in check.errors])
    blocked_count = length(find_obstacles(after.checks)) - count(check -> check isa FunctionCheck && !isempty(check.errors), values(after.checks))
    return make_answer(true, (; program = state.number, changes = [describe_change(before, after, slot) for slot in slots], errors, blocked_count))
end

# The callers matter when the result type changed, because their types can change too.
function describe_change(before::CheckedProgram, after::CheckedProgram, slot::String)
    old_check, new_check = get(before.checks, slot, nothing), get(after.checks, slot, nothing)
    change = old_check === nothing ? "added" : new_check === nothing ? "removed" : "changed"
    (old_check isa StructCheck || new_check isa StructCheck) && return (; slot, change)
    result = (; old = get_result_type(old_check), new = get_result_type(new_check))
    result.old == result.new && return (; slot, change, result)
    callers = filter!(caller -> haskey(after.checks, caller), union!(find_callers(before.checks, slot), find_callers(after.checks, slot)))
    return (; slot, change, result, callers = sort!(callers))
end

get_result_type(::Nothing) = nothing
get_result_type(check::FunctionCheck) = check.result_type

function answer_definition!(server::Server, branch::String, slot::String)
    (; program, checks) = get_branch_state!(server, branch).checked
    haskey(program.definitions, slot) || throw(RequestException("the branch $branch has no $slot"))
    check, text = checks[slot], program.definitions[slot].text
    errors = [(; error.line, error.message) for error in check.errors]
    check isa StructCheck && return make_answer(true, (; slot, text, errors, check.blocked_by))
    return make_answer(true, (; slot, text, result = check.result_type, callers = find_callers(checks, slot), errors, check.blocked_by))
end

function answer_tests!(server::Server, branch::String)
    report = run_branch_tests!(server, branch)
    passed_count = count(result -> result.outcome == passed, report.results)
    problems = [(; result.test, outcome = string(result.outcome), result.signal, used = sort!(collect(result.used_slots)))
                for result in report.results if result.outcome != passed]
    blocked = [(; test, error_in = report.obstacles[test]) for test in sort!(collect(keys(report.obstacles)))]
    return make_answer(isempty(problems) && isempty(blocked),
                       (; passed = passed_count, problems, blocked, report.compiled, report.ran))
end

function answer_merge!(server::Server, source::String, target::String, options::Vector{String}, input::String)
    resolutions = Changes(slot => nothing for slot in options if slot != "-")
    if "-" in options
        foreach(definition -> resolutions[get_slot(definition)] = definition, read_definitions(input))
    end
    return answer_edit!(_ -> merge_branch!(server.store, source, target; resolutions), server, target)
end

"""
The text of a program, which `read_definitions` reads to the same definitions. It is also a program of Julia: a
struct comes after those that it holds. The functions come after the structs, and the tests are last.
"""
function write_program(program::Program)
    definitions = [program.definitions[slot] for slot in sort!(collect(keys(program.definitions)))]
    structs = StructDefinition[]
    foreach(definition -> definition isa StructDefinition && add_struct!(structs, program, definition), definitions)
    functions = filter(definition -> definition isa FunctionDefinition, definitions)
    parts = [structs; filter(!is_test, functions); filter(is_test, functions)]
    return join((definition.text * "\n" for definition in parts), '\n')
end

function add_struct!(structs::Vector{StructDefinition}, program::Program, definition::StructDefinition, visited::Set{String} = Set{String}())
    (definition in structs || definition.name in visited) && return
    push!(visited, definition.name)
    for field in definition.fields
        held = get(program.definitions, field.type, nothing)
        held === nothing || add_struct!(structs, program, held, visited)
    end
    push!(structs, definition)
end
