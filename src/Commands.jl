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
      giulia delete-branch <branch>             remove a branch; its own edits are lost
      giulia show <branch> [<slot>]             print the program, or one definition and what uses it
      giulia test <branch>                      give the result of each test
      giulia explain <branch> <test>            say why a test does not pass: the first call that gives another
                                                result than in the last program where the test passed
      giulia run <branch> [<milliseconds>]      run the program until this command ends, and print each state and
                                                each edit that it takes; the time is the pause between two steps
      giulia merge <from> <into> [<slot>...] [-]
                                                bring the edits of one branch into another one; for a slot that
                                                both changed, the input after `-` has the definition that holds,
                                                and a slot in the command is removed
      giulia collect                            delete each old definition, code and result that no branch and no
                                                program that runs needs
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
    elseif command == "delete-branch" && length(parameters) == 1
        return answer_branch_end!(server, parameters[1])
    elseif command == "set" && length(parameters) == 1
        changes = make_changes(input)
        return answer_edit!(program -> edit_branch!(server.store, parameters[1], changes, program), server, parameters[1])
    elseif command == "delete" && length(parameters) == 2
        return answer_edit!(program -> delete_definition!(server.store, parameters[1], parameters[2], program), server, parameters[1])
    elseif command == "show" && length(parameters) == 1
        return Answer(true, write_program(get_branch_state!(server, parameters[1]).checked.program))
    elseif command == "show" && length(parameters) == 2
        return answer_definition!(server, parameters...)
    elseif command == "test" && length(parameters) == 1
        return answer_tests!(server, parameters[1])
    elseif command == "explain" && length(parameters) == 2
        return answer_explanation!(server, parameters...)
    elseif command == "run" && length(parameters) in (1, 2)
        pause = tryparse(Int, get(parameters, 2, "100"))
        pause in 0:MAXIMUM_PAUSE || throw(RequestException("the pause is a number of milliseconds from 0 to $MAXIMUM_PAUSE"))
        return answer_run!(server, parameters[1], pause)
    elseif command == "merge" && length(parameters) >= 2
        return answer_merge!(server, parameters[1], parameters[2], parameters[3:end], input)
    elseif command == "collect" && isempty(parameters)
        return answer_collect!(server)
    end
    return Answer(false, USAGE)
end

function answer_branch!(server::Server, name::String, source::String)
    @lock server.store.lock begin
        create_branch!(server.store, name, source)
        state = server.branches[name] = get_branch_state!(server, source)
        return make_answer(true, (; branch = name, program = state.number))
    end
end

function answer_branch_end!(server::Server, name::String)
    @lock server.store.lock begin
        any(run -> run.branch == name, server.runs) && throw(RequestException("a program runs with the branch $name"))
        delete_branch!(server.store, name)
        delete!(server.branches, name)
        return make_answer(true, (; deleted = name))
    end
end

function answer_collect!(server::Server)
    @lock server.store.lock begin
        checked_programs = [get_branch_state!(server, branch).checked for branch in get_branches(server.store)]
        return make_answer(true, collect_garbage!(server.store, checked_programs, server.runtime_version))
    end
end

"Start a program. `answer_connection!` serves it and takes it out of `server.runs`."
function answer_run!(server::Server, branch::String, pause::Int)
    (; number, checked) = get_branch_state!(server, branch)
    run = start_run!(server.store, branch, number, checked, pause, server.time_limit)
    @lock server.store.lock if branch in get_branches(server.store)
        push!(server.runs, run)
        return run
    end
    foreach(code -> release_code!(server.store, code), run.uses)
    throw(RequestException("the branch $branch was deleted"))
end

"Edit a branch with a function that gets its program. Answer with what changed and what is wrong now."
function answer_edit!(edit::Function, server::Server, branch::String)
    (; store) = server
    get_branch_state!(server, branch)                  # a long check of the program comes before the lock
    old_state, number, program = @lock store.lock begin
        old_state = get_branch_state!(server, branch)
        number = edit(old_state.checked.program)
        foreach(run -> run.branch == branch && notify(run.news), server.runs)
        old_state, number, get_program(store, number, old_state.number, old_state.checked.program)
    end
    state = number == old_state.number ? old_state : make_branch_state!(server, branch, old_state, number, program)
    before, after = old_state.checked, state.checked
    slots = sort!([slot for slot in union(keys(before.program.definitions), keys(after.program.definitions))
                   if get(before.program.definitions, slot, nothing) !== get(after.program.definitions, slot, nothing)])
    error_slots = [slot for (slot, check) in after.checks if !isempty(check.errors)]
    errors = sort!([(; slot, error.line, error.message) for slot in error_slots for error in after.checks[slot].errors])
    blocked_count = length(find_obstacles(after.checks)) - count(slot -> after.checks[slot] isa FunctionCheck, error_slots)
    return make_answer(true, (; program = state.number, changes = describe_changes(before, after, slots), errors, blocked_count))
end

"What an edit changed in some slots. The callers matter when the result type changed, because their types can change too."
function describe_changes(before::CheckedProgram, after::CheckedProgram, slots::Vector{String})
    results = Dict(slot => (; old = get_result_type(get(before.checks, slot, nothing)), new = get_result_type(get(after.checks, slot, nothing))) for slot in slots)
    new_result_slots = filter(slot -> results[slot].old != results[slot].new, slots)
    old_callers, new_callers = find_callers(before.checks, new_result_slots), find_callers(after.checks, new_result_slots)
    return map(slots) do slot
        change = !haskey(before.checks, slot) ? "added" : !haskey(after.checks, slot) ? "removed" : "changed"
        get(after.checks, slot, get(before.checks, slot, nothing)) isa StructCheck && return (; slot, change)
        result = results[slot]
        result.old == result.new && return (; slot, change, result)
        callers = filter(caller -> haskey(after.checks, caller), union(old_callers[slot], new_callers[slot]))
        return (; slot, change, result, callers = sort!(collect(callers)))
    end
end

get_result_type(check::FunctionCheck) = check.result_type
get_result_type(::Union{StructCheck,Nothing}) = nothing

function answer_definition!(server::Server, branch::String, slot::String)
    (; program, checks) = get_branch_state!(server, branch).checked
    haskey(program.definitions, slot) || throw(RequestException("the branch $branch has no $slot"))
    check, text = checks[slot], program.definitions[slot].text
    errors = [(; error.line, error.message) for error in check.errors]
    check isa StructCheck && return make_answer(true, (; slot, text, errors, check.blocked_by))
    return make_answer(true, (; slot, text, result = check.result_type, callers = sort!(collect(only(values(find_callers(checks, [slot]))))), errors, check.blocked_by))
end

function answer_tests!(server::Server, branch::String)
    report = run_branch_tests!(server, branch)
    passed_count = count(result -> result.outcome == passed, report.results)
    problems = [describe_problem(result) for result in report.results if result.outcome != passed]
    blocked = [(; test, error_in = report.obstacles[test]) for test in sort!(collect(keys(report.obstacles)))]
    return make_answer(isempty(problems) && isempty(blocked),
                       (; passed = passed_count, problems, blocked, report.compiled, report.ran))
end

function describe_problem(result::TestResult)
    outcome, used = string(result.outcome), sort!(collect(result.used_slots))
    result.outcome == stopped && return (; result.test, outcome, result.reason, used)
    return (; result.test, outcome, result.signal, used)
end

function answer_merge!(server::Server, source::String, target::String, options::Vector{String}, input::String)
    resolutions = Changes(slot => nothing for slot in options if slot != "-")
    "-" in options && merge!(resolutions, make_changes(input))
    return answer_edit!(_ -> merge_branch!(server.store, source, target; resolutions), server, target)
end

"""
The text of a program, which `read_definitions` reads to the same definitions. It is also a program of Julia: the
constants are first, a struct comes after those that it holds, the functions come after the structs, and the tests are last.
"""
function write_program(program::Program)
    definitions = [program.definitions[slot] for slot in sort!(collect(keys(program.definitions)))]
    structs = StructDefinition[]
    foreach(definition -> definition isa StructDefinition && add_struct!(structs, program, definition), definitions)
    functions = filter(definition -> definition isa FunctionDefinition, definitions)
    constants = filter(definition -> definition isa ConstantDefinition, definitions)
    parts = [constants; structs; filter(!is_test, functions); filter(is_test, functions)]
    return join((definition.text * "\n" for definition in parts), '\n')
end

function add_struct!(structs::Vector{StructDefinition}, program::Program, definition::StructDefinition, visited::Set{String} = Set{String}())
    (definition in structs || definition.name in visited) && return
    push!(visited, definition.name)
    for field in definition.fields
        held = get(program.definitions, get_innermost_type(field.type), nothing)
        held === nothing || add_struct!(structs, program, held, visited)
    end
    push!(structs, definition)
end

"The type of the elements of an array, also of an array of arrays. Each other type stays."
get_innermost_type(type::String) = startswith(type, "Vector{") ? get_innermost_type(type[8:end-1]) : type
