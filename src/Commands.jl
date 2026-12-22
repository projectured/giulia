# The commands of an agent. An answer is JSON, or a text: the text of a program or of a group, or the help after a
# wrong command. A request names a thing as `compiler/Edit.gl` says, and an answer has names and no long numbers of things.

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
      giulia delete-branch <branch>             remove a branch; its own edits are lost
      giulia show <branch> [<thing>...] [--numbers]
                                                print the program, a group such as motion.gl, or definitions and what
                                                calls them; with --numbers, each definition and each field has its number
      giulia uses <branch> <thing>... [--in <group>...]
                                                give each definition that uses a thing, with the lines of the uses
      giulia list <branch> [<text>] [--in <group>...]
                                                give the groups, the definitions of some groups, or the definitions with
                                                a text and the lines that contain it
      giulia compare <branch> <branch>          give each definition that the second branch has in another way than the
                                                first one, with the lines that changed
      giulia set <branch> --from <program> [<group>]
                                                put the definitions of the input into a branch; new ones go to the
                                                end of the group
      giulia set <branch> --from <program> [<group>] --whole
                                                let the input be the whole program, or the whole group, in the form that
                                                show prints; a definition that is not in it is deleted
      giulia rename <branch> --from <program> <thing> <name>
      giulia delete <branch> --from <program> <thing>
      giulia move <branch> --from <program> <thing> <group> [<thing>]
                                                put a thing at the end of a group, or behind another thing
      giulia bind <branch> --from <program> <thing> <thing>
                                                let each use of the first thing mean the second one
      giulia test <branch>                      give the result of each test
      giulia test <branch> --again [<test>...]  run the tests of the branch, or only the named ones, also when there is a
                                                result; "changed" names each test with another outcome than before
      giulia explain <branch> <test>            say why a test does not pass: the first call that gives another
                                                result than in the last program where the test passed
      giulia explain <branch> <method> --facts  give the facts of a method: whether it only reads its arguments, and
                                                whether it has no effect outside of the program, each with its cause
      giulia run <branch> [<milliseconds>]      run the program until this command ends, and print each state and
                                                each edit that it takes; the time is the pause between two steps
      giulia start <branch> <name> [--no-backup]
                                                start an instance: a process with the program of the branch that keeps
                                                variables between requests; with --no-backup, a request that fails can
                                                leave a part of its changes
      giulia evaluate <name> <code> [--time <seconds>]
                                                run code in an instance, with - for the input as the code; a request
                                                that fails changes no variable, and the answer has the value; the code
                                                stops after 10 s of processor time, or after the seconds of --time
      giulia copy-instance <name> <new name>    make a copy of an instance with all its variables; the copy is an
                                                instance with a name of its own, and lives until giulia stop
      giulia update <name> [--branch <branch>]  give an instance the newest program of its branch, or of another
                                                branch, to which it belongs then; it is refused when a variable holds
                                                a struct that changed
      giulia forget <name> <variable>...        remove variables from an instance
      giulia stop <name>                        end an instance
      giulia instances                          give the state of each instance: its branch, program, memory and
                                                variables; an instance that runs a request is busy
      giulia merge <from> <into> [<thing>...] [-]
                                                bring the edits of one branch into another one; for a definition
                                                that both changed, the input after `-` has the one that holds, and
                                                a thing in the command is removed
      giulia merge <from> <into> [<thing>...] --only <definition>... [-]
                                                bring only the edits of these definitions; a function comes with its
                                                methods, a struct with its fields and methods, and a group with all
                                                that is in it; a later merge knows what came
      giulia save <branch> <folder>             write the program into a folder of a git repository: a file for each
                                                group, and the files `numbers` and `hash`
      giulia load <folder> <branch> [<commit>]  let a branch have the program of a commit of git, which is HEAD when the
                                                command names none; the folder is the one that `save` wrote into
      giulia collect                            delete each old definition, code and result that no branch and no
                                                program that runs needs
      giulia write-seed <branch> <folder>       write the machine code of the server that the program of a branch is,
                                                for each x86-64 processor, as the seed of a clone into a folder
      giulia build <branch> <function> <file>   write a file that runs a function, such as `count_words(Vector{String})`,
                                                with the arguments of its command line, on each x86-64 processor

    <program> is the number of the program in which you read the names and the text; each answer has this number.
    When the branch has a newer program, the edit is merged into it. When another agent changed the same part of a
    definition, nothing changes, and the answer has the texts of both under "conflicts".
    The answers of set, delete, bind and merge also have the results of the tests.
    With --safety <level>, test, explain, run, start and build run at a safety level: 2 checks each condition of a
    method, 1 each one with the level 1, and 0 none. The level is 2 without it. A build below 2 runs the tests first.
    <thing> is a name, such as wrap, 'wrap(Int)' or State.speed. When more than one thing has the name, the answer
    lists them with their numbers, such as wrap₄₁₂. A definition with a number in the input of set is this thing,
    also when the name before the number is a new one.
    In the input of set, a line such as `# group motion.gl` says the group of the definitions below it.
    An answer of a query, of an edit and of test has at most 10,000 characters of entries, and says how many entries
    it left out. With --all, it has each one.
    """

"""
Answer one request, with an `Answer` or with a `ProgramRun` for the command `run`. A request that fails changes nothing.
"""
function answer_request!(server::Server, arguments::Vector{String}, input::String)
    try
        return answer_command!(server, arguments, input)
    catch exception
        exception isa ReadException && return make_answer(false, (; errors = [(; error.line, error.message) for error in exception.errors]))
        exception isa MergeException && return make_answer(false, (; exception.program, conflicts = map(describe_conflict, exception.conflicts)))
        exception isa Union{StoreException,EditException,RequestException,RefusedException} && return make_answer(false, (; error = exception.message))
        exception isa InterruptException && rethrow()
        report_fault!(server, "a request gave a fault in the server: $(join(arguments, ' '))", exception)
        return make_answer(false, (; error = describe_fault(exception)))
    end
end

function answer_command!(server::Server, arguments::Vector{String}, input::String)
    command, parameters = isempty(arguments) ? ("", String[]) : (arguments[1], arguments[2:end])
    # This server runs at the safety level of `GIULIA_SETTINGS`.
    command in ("test", "explain", "run", "start", "build") && "--safety" in parameters &&
        throw(RequestException("only the server in the language takes --safety"))
    command == "explain" && "--facts" in parameters &&
        throw(RequestException("only the server in the language takes --facts"))
    command == "merge" && "--only" in parameters &&
        throw(RequestException("only the server in the language takes --only"))
    command == "test" && "--again" in parameters &&
        throw(RequestException("only the server in the language takes --again"))
    if command == "branch" && length(parameters) == 2
        return answer_branch!(server, parameters...)
    elseif command == "delete-branch" && length(parameters) == 1
        return answer_branch_end!(server, parameters[1])
    elseif command in ("set", "rename", "delete", "move", "bind") && length(parameters) >= 3 && parameters[2] == "--from"
        edit = make_edit(command, filter(!=("--all"), parameters[4:end]), input)
        edit === nothing || return answer_edit!(edit, server, parameters[1], parameters[3], read_answer_limit(parameters[4:end]); has_tests = command in ("set", "delete", "bind"))
    elseif command == "show" && length(parameters) >= 1
        return answer_text!(server, parameters[1], filter(!=("--numbers"), parameters[2:end]), "--numbers" in parameters[2:end])
    elseif command in ("uses", "list", "compare") && length(parameters) >= 1
        query = read_query_parameters(parameters[2:end])
        count = query === nothing ? -1 : length(query.references)
        command == "uses" && count >= 1 && return answer_query!(find_uses, server, parameters[1], query)
        command == "list" && count in (0, 1) && return answer_query!(list_program, server, parameters[1], query)
        command == "compare" && count == 1 && isempty(query.groups) && return answer_comparison!(server, parameters[1], only(query.references), query)
    elseif command == "test" && length(filter(!=("--all"), parameters)) == 1
        return answer_tests!(server, only(filter(!=("--all"), parameters)), read_answer_limit(parameters))
    elseif command == "explain" && length(parameters) == 2
        return answer_explanation!(server, parameters...)
    elseif command == "run" && length(parameters) in (1, 2)
        pause = tryparse(Int, get(parameters, 2, "100"))
        pause in 0:MAXIMUM_PAUSE || throw(RequestException("the pause is a number of milliseconds from 0 to $MAXIMUM_PAUSE"))
        return answer_run!(server, parameters[1], pause)
    elseif command == "merge" && length(parameters) >= 2
        removed = filter(word -> word != "-" && word != "--all", parameters[3:end])
        return answer_merge!(server, parameters[1], parameters[2], Resolutions("-" in parameters ? input : "", removed), read_answer_limit(parameters[3:end]))
    elseif command == "save" && length(parameters) == 2
        return answer_save!(server, parameters...)
    elseif command == "load" && length(parameters) in (2, 3)
        return answer_load!(server, parameters[1], parameters[2], get(parameters, 3, "HEAD"))
    elseif command == "collect" && isempty(parameters)
        return answer_collect!(server)
    elseif command == "write-seed" && length(parameters) == 2
        throw(RequestException("only the server in the language writes a seed"))
    elseif command == "build" && length(parameters) == 3
        throw(RequestException("only the server in the language builds an executable"))
    elseif command in ("start", "evaluate", "copy-instance", "update", "forget", "stop", "instances")
        throw(RequestException("only the server in the language has instances"))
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

function answer_save!(server::Server, branch::String, folder::String)
    number, written, deleted = try
        save_branch!(server, branch, folder)
    catch exception
        exception isa Union{SystemError,Base.IOError} || rethrow()
        throw(RequestException("the folder $folder can not have the files: $(sprint(showerror, exception))"))
    end
    return make_answer(true, (; program = number, written, deleted))
end

function answer_load!(server::Server, folder::String, branch::String, commit::String)
    (; state, commit_count, skipped) = load_branch!(server, folder, branch, commit)
    answer = (; branch, program = state.number, commits = commit_count, describe_faults(state.checked)...)
    return make_answer(true, isempty(skipped) ? answer : (; answer..., skipped))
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

"The edit of a command, as a function that gets the things of a program in the memory of the compiler; or `nothing` for a wrong command."
function make_edit(command::String, parameters::Vector{String}, input::String)
    if command == "set"
        names = filter(!=("--whole"), parameters)
        length(names) <= 1 || return nothing
        set! = "--whole" in parameters ? Compiler.set_whole_text! : Compiler.set_text!
        return bound -> set!(bound, remove_head(input), get(names, 1, ""))
    end
    count = length(parameters)
    command == "rename" && count == 2 && return bound -> Compiler.rename_thing!(bound, parameters...)
    command == "delete" && count == 1 && return bound -> Compiler.delete_thing!(bound, parameters...)
    command == "move" && count in (2, 3) && return bound -> Compiler.move_thing!(bound, parameters[1], parameters[2], get(parameters, 3, ""))
    command == "bind" && count == 2 && return bound -> Compiler.bind_thing!(bound, parameters...)
    return nothing
end

"""
Edit a branch. `from` is the number of the program in which the agent read the names and the text. When the branch has another program now, the edit is made in
the old one, and then merged. Return the program before the edit, the state of the branch, and the edit.
"""
function edit_branch!(edit::Function, server::Server, branch::String, from::String)
    known, seed = get_branch_state!(server, branch), server.draw_seed()
    number = something(tryparse(Int, from), 0)
    program = number == known.number ? known.checked.program : get_old_program(server, branch, known, number, from)
    edited = edit_program(edit, known.checked.questions, program, seed, server.store.last_number)
    while true
        merged = number == known.number ? edited : merge_edit(program, edited, known.checked, known.number, seed, server.store.last_number)
        state = put_branch_state!(server, branch, known, [known.number], merged)
        state === nothing || return known.checked, state, merged
        # Another agent was faster.
        known = get_branch_state!(server, branch)
    end
end

"Make an edit, and say what it did. The entries of the answer have at most `limit` characters together."
function answer_edit!(edit::Function, server::Server, branch::String, from::String, limit::Int; has_tests::Bool)
    before, state, edited = edit_branch!(edit, server, branch, from)
    return has_tests ? answer_tested_edit!(server, before, state, edited, limit) : make_answer(true, describe_edit(before, state, edited, limit))
end

"""
The answer of an edit that can change the results of tests. It runs each test that has no result yet. The changes and the faults get one half of the room of
the answer, and the tests the other half.
"""
function answer_tested_edit!(server::Server, before::CheckedProgram, state::BranchState, edited::EditedProgram, limit::Int)
    room = limit == typemax(Int) ? limit : div(limit, 2)
    return make_answer(true, (; describe_edit(before, state, edited, room)..., tests = describe_edit_tests!(server, state, room)))
end

# The program is in the store already, so a fault in the run of the tests is no fault of the edit.
function describe_edit_tests!(server::Server, state::BranchState, limit::Int)
    try
        report = run_state_tests!(server, state)
        shown, left_out = share_room(list_test_faults(report), limit)
        return (; passed = count_passed(report), shown..., compiled_count = length(report.compiled), ran_count = length(report.ran), describe_left_out(left_out)...)
    catch exception
        exception isa InterruptException && rethrow()
        report_fault!(server, "the tests after an edit gave a fault in the server", exception)
        return (; error = describe_fault(exception))
    end
end

"A program that the program of a branch was made from."
function get_old_program(server::Server, branch::String, known::BranchState, number::Int, from::String)
    (; store) = server
    @lock store.lock begin
        is_ancestor(store, number, get_program_number(store, branch)) ||
            throw(EditException("the history of the branch $branch has no program $from; read the program again"))
        return get_program(store, number, known.number, known.checked.program)
    end
end

function answer_merge!(server::Server, source::String, target::String, resolutions::Resolutions, limit::Int)
    while true
        source_state, known = get_branch_state!(server, source), get_branch_state!(server, target)
        bases, base_programs = @lock server.store.lock begin
            bases = find_merge_bases(server.store, source_state.number, known.number, isempty(resolutions))
            bases, [get_program(server.store, number, known.number, known.checked.program) for number in something(bases, Int[])]
        end
        bases === nothing && return answer_tested_edit!(server, known.checked, known, EditedProgram(known.checked.program, [], Set()), limit)
        if bases == [known.number]
            state = move_branch_state!(server, target, known, source_state)
            changes = find_changes(known.checked.program, source_state.checked.program)
            edited = EditedProgram(source_state.checked.program, changes, Set(change.thing for change in changes))
        else
            edited = merge_programs(base_programs, source_state.checked.program, known.checked, known.number; resolutions, seed = server.draw_seed(),
                                    server.store.last_number)
            state = put_branch_state!(server, target, known, [known.number, source_state.number], edited)
        end
        # Another agent can change the branch before this merge ends. Then the merge starts again.
        state === nothing || return answer_tested_edit!(server, known.checked, state, edited, limit)
    end
end

"Say what an edit changed, and what is wrong now. The entries have at most `limit` characters together."
function describe_edit(before::CheckedProgram, state::BranchState, edited::EditedProgram, limit::Int)
    after = state.checked
    changes = sort!(show_names(after, describe_changes(before, after, edited), before.program); by = change -> change.slot)
    (; errors, blocked_count, warnings) = find_faults(after)
    lists = (; changes = AnswerList(changes, map(shorten_change, changes)), errors = AnswerList(errors), warnings = AnswerList(warnings),
             same_names = AnswerList(find_same_names(before, after, edited.changes)))
    shown, left_out = share_room(lists, limit)
    # An answer names the warnings and the equal names only when there are some.
    others = NamedTuple(name => shown[name] for name in (:warnings, :same_names) if !isempty(lists[name].entries))
    return (; program = state.number, shown.changes, shown.errors, blocked_count, others..., describe_left_out(left_out)...)
end

"The short form of a change. It has the number of the callers and not their names."
shorten_change(change::NamedTuple) =
    haskey(change, :callers) ? (; Base.structdiff(change, NamedTuple{(:callers,)})..., caller_count = length(change.callers)) : change

"""
The errors in a program, and the number of the other functions that can not run because of them. The warnings of the functions follow when there
are some. A slot that the compiler makes, such as `boxed f(T)` behind a call with values of open types, is no function of the program, so it does not count.
"""
function describe_faults(checked::CheckedProgram)
    (; errors, blocked_count, warnings) = find_faults(checked)
    return isempty(warnings) ? (; errors, blocked_count) : (; errors, blocked_count, warnings)
end

function find_faults(checked::CheckedProgram)
    errors = [(; error.slot, error.line, error.message) for (slot, check) in checked.checks if !isempty(check.errors) for error in describe_errors(checked, slot)]
    # A slot without a definition is no function of the program, so it does not count.
    blocked_count = count(!is_made_slot, keys(find_obstacles(checked))) - count(check -> check isa FunctionCheck && !isempty(check.errors), values(checked.checks))
    warnings = [warning for (slot, check) in checked.checks if check isa FunctionCheck && !isempty(check.warnings)
                for warning in describe_warnings(checked, slot)]
    return (; errors = sort!(errors; by = Tuple), blocked_count, warnings = sort!(warnings; by = Tuple))
end

"""
The names that an edit gave to a thing while another thing has them too. Each one is a list of the things, with their numbers. An agent can have two
functions for one purpose after a merge, and no error says so.
"""
function find_same_names(before::CheckedProgram, after::CheckedProgram, changes::Vector{PartChange})
    is_named(program, thing, name) = haskey(program.contents, thing) && get(program.names, thing, nothing) == name
    names = Set(name for (; thing) in changes for name in (get(after.program.names, thing, nothing),)
                if name !== nothing && is_named(after.program, thing, name) && !is_named(before.program, thing, name))
    found = [find_things(after, name) for name in names]
    return sort!([sort!(show_names(after, "~" .* things)) for things in found if length(things) > 1])
end

"""
How each thing changed: the thing, its slot before it gets its names, and the kind of the change. A thing with more than one new part has the most important
change. A function without its methods is in the list only when its methods do not say the same.
"""
function find_change_kinds(before::CheckedProgram, after::CheckedProgram, edited::EditedProgram)
    things = unique(change.thing for change in edited.changes)
    versions(thing, part) = get_version(before.program, thing, part), get_version(after.program, thing, part)
    kinds = map(things) do thing
        (old_content, new_content), (old_name, new_name), (old_number, new_number) = (versions(thing, part) for part in (PART_CONTENT, PART_NAME, PART_SHORT_NUMBER))
        change = old_content === nothing && new_content !== nothing ? "added" : old_content !== nothing && new_content === nothing ? "removed" :
                 old_content != new_content || any(part -> !=(versions(thing, part)...), SIDE_PARTS) ?
                     (thing in edited.given ? "changed" : "bound") :
                 old_name != new_name ? (old_name !== nothing !== new_name ? "renamed" : "") :
                 !=(versions(thing, PART_PLACE)...) ? "moved" :
                 # Two branches can make the same group, each with a number of its own. This says nothing to an agent.
                 old_number !== nothing !== new_number && !is_group(after.program, thing) ? "renumbered" : ""
        slot = get_thing_slot(haskey(after.program.contents, thing) || !haskey(before.program.contents, thing) ? after.program : before.program, thing)
        return (; thing, slot, change)
    end
    # A field that is new or that goes away is in the content of its struct. A method says the change of its function too, but not the comment of the function.
    # A struct has a text of its own, so a method does not say its change.
    is_function(thing) = (content = get_content(after, before, thing); content !== nothing && content.definition === nothing && !is_group(content))
    said = Set((get_thing(content.definition), change) for (; thing, change) in kinds for content in (get_content(after, before, thing),)
               if content !== nothing && content.definition isa FunctionDefinition && is_function(get_thing(content.definition)))
    has_comment(thing) = startswith(get_content(after, before, thing).text, '#')
    is_said(thing, change) = change != "changed" && (thing, change) in said && !(change in ("added", "removed") && has_comment(thing))
    # Two things can have the same slot, such as a method that went away and a new one. Then the long numbers give the order.
    return sort!(filter(((; thing, change),) -> change != "" && !is_said(thing, change), kinds); by = kind -> kind.thing)
end

"What an answer says about another name, another place or another short number of a thing."
function describe_part_change(before::CheckedProgram, after::CheckedProgram, (; thing, change))
    change == "renamed" && return (; old_name = before.program.names[thing])
    change == "moved" && return (; group = get_group(after.program, thing))
    # The other agent worked in another store, where the thing got another number after a merge.
    old_number, number = (parse(Int, checked.program.short_numbers[thing]) for checked in (before, after))
    return (; old_number, number)
end

"What an edit changed in each thing. The callers matter when the result type changed, because their types can change too."
function describe_changes(before::CheckedProgram, after::CheckedProgram, edited::EditedProgram)
    kinds = find_change_kinds(before, after, edited)
    get_result(checked, slot) = get_result_type(get(checked.checks, slot, nothing))
    results = Dict(slot => (; old = get_result(before, slot), new = get_result(after, slot)) for (; slot) in kinds)
    new_result_slots = String[slot for (slot, result) in results if result.old != result.new]
    old_callers, new_callers = find_callers(before.checks, new_result_slots), find_callers(after.checks, new_result_slots)
    return map(kinds) do kind
        (; slot, change) = kind
        change in ("renamed", "moved", "renumbered") && return (; slot, change, describe_part_change(before, after, kind)...)
        get(after.checks, slot, get(before.checks, slot, nothing)) isa FunctionCheck || return (; slot, change)
        result = results[slot]
        result.old == result.new && return (; slot, change, result)
        # A function that selects the method when it runs calls it only through slots that the compiler makes, so it is no direct caller.
        callers = filter(caller -> haskey(after.checks, caller) && !is_selection_slot(caller), union(old_callers[slot], new_callers[slot]))
        return (; slot, change, result, callers = sort_by_names!(after, collect(String, callers)))
    end
end

get_content(after::CheckedProgram, before::CheckedProgram, thing::String) = get(() -> get(before.program.contents, thing, nothing), after.program.contents, thing)
get_result_type(check::FunctionCheck) = check.result_type
get_result_type(::Union{StructCheck,Nothing}) = nothing

"The errors of the definition in a slot. The lines are those of the text that an agent reads."
describe_errors(checked::CheckedProgram, slot::String) = describe_messages(checked, slot, checked.checks[slot].errors, answer -> answer.error_nodes)

"The warnings of the function in a slot, as its errors."
describe_warnings(checked::CheckedProgram, slot::String) =
    describe_messages(checked, slot, checked.checks[slot].warnings, answer -> answer.warning_nodes)

function describe_messages(checked::CheckedProgram, slot::String, messages::Vector{CodeError}, get_nodes)
    isempty(messages) && return []
    lines = @lock COMPILER_LOCK begin
        questions = use_questions!(checked)
        (; bound, program) = questions
        number = Compiler.get_number!(program.names, slot)
        nodes = get_nodes(read_answer(questions, slot))
        Compiler.find_shown_lines(bound, Compiler.find_slot_thing(bound, number), nodes)
    end
    return show_names(checked, [(; slot, line, message.message) for (line, message) in zip(lines, messages)])
end

describe_conflict(conflict::MergeConflict) =
    (; conflict.slot, part = ("name", "place", "content", "number", "requires", "provides", "declares")[conflict.part], from = conflict.source, into = conflict.target)

"Show a program, a group, or definitions. The first line of a text, and the JSON of a definition, have the number of the program."
function answer_text!(server::Server, branch::String, references::Vector{String}, has_numbers::Bool)
    (; number, checked) = get_branch_state!(server, branch)
    if isempty(references)
        groups = sort!(show_names(checked, [thing for (thing, content) in checked.program.contents if is_group(content)]))
        head = isempty(groups) ? "# program $number" : "# program $number, groups: $(join(groups, ", "))"
        return Answer(true, string(head, "\n\n", write_program(checked, has_numbers)))
    end
    things = map(reference -> find_shown_thing(checked, reference), references)
    if length(things) > 1
        return make_answer(true, (; program = number, things = map(thing -> describe_thing(checked, thing, has_numbers), things)))
    elseif is_group(checked.program, only(things))
        return Answer(true, string("# program $number\n\n", show_text(checked, only(things), has_numbers)))
    end
    return make_answer(true, (; program = number, describe_thing(checked, only(things), has_numbers)...))
end

"The one thing with a text that a request means."
function find_shown_thing(checked::CheckedProgram, reference::String)
    things = find_things(checked, reference)
    isempty(things) && throw(EditException("the program has no $reference"))
    length(things) == 1 || throw(EditException("more than one thing has the name $reference: " * use_things(bound -> Compiler.list_things(bound, Compiler.find_things(bound, reference)), checked)))
    haskey(checked.program.contents, only(things)) || throw(EditException("$reference has no text of its own"))
    return only(things)
end

"A thing as `show` answers it: its text, and what the compiler knows about it."
function describe_thing(checked::CheckedProgram, thing::String, has_numbers::Bool = false)
    (; program, checks) = checked
    is_group(program, thing) && return (; group = only(show_names(checked, [thing])), text = show_text(checked, thing, has_numbers))
    methods, users = use_things(checked) do bound
        (; kind, members, owner, users) = bound.things[get_index(bound, thing)]
        show(indices) = [get_text(bound, bound.things[index].number) for index in indices]
        show(kind == Compiler.NODE_FUNCTION_NAME ? members : Int[]), show(kind == Compiler.NODE_FUNCTION ? bound.things[owner].users : users)
    end
    # A function with one method is this method.
    length(methods) == 1 && !startswith(show_text(checked, thing), '#') && (thing = only(methods); methods = String[])
    slot, text, group = get_thing_slot(program, thing), show_text(checked, thing, has_numbers), get_group(program, thing)
    haskey(checks, slot) || return show_names(checked, (; slot, group, text, methods = sort_by_names!(checked, [get_thing_slot(program, method) for method in methods])))
    check = checks[slot]
    errors = [(; error.line, error.message) for error in describe_errors(checked, slot)]
    check isa StructCheck && return show_names(checked, (; slot, group, text, errors, check.blocked_by))
    # A struct with an error can name a function in the place of a type.
    is_caller(user) = (user_check = get(checks, user, nothing); user_check isa FunctionCheck && slot in user_check.called_slots)
    callers = filter(is_caller, [get_thing_slot(program, user) for user in users])
    sort_by_names!(checked, callers)
    return show_names(checked, (; slot, group, text, result = check.result_type, callers, errors, check.blocked_by))
end

"The result of each test of a branch. The entries of the answer have at most `limit` characters together."
function answer_tests!(server::Server, branch::String, limit::Int)
    report = run_branch_tests!(server, branch)
    show(slots) = sort!(show_names(report.checked, slots))
    passed_count = count_passed(report)
    shown, left_out = share_room(list_test_faults(report), limit)
    compiled, room = describe_names_or_count(:compiled, show(report.compiled), limit - sum(measure_entries, shown))
    ran, _ = describe_names_or_count(:ran, show(report.ran), room)
    is_good = isempty(report.obstacles) && passed_count == length(report.results)
    return make_answer(is_good, (; passed = passed_count, shown..., compiled..., ran..., describe_left_out(left_out)...))
end

count_passed(report::TestReport) = count(result -> result.outcome == passed, report.results)

"The tests that did not pass, and the tests that can not run, in the order of the names."
function list_test_faults(report::TestReport)
    (; checked) = report
    show(values) = show_names(checked, values)
    results = filter(result -> result.outcome != passed, report.results)
    problems = show([describe_problem(checked, result) for result in results])
    order = sortperm(problems; by = problem -> problem.test)
    short_problems = map(shorten_problem, problems)
    blocked = sort!(show([(; test, error_in) for (test, error_in) in report.obstacles]); by = entry -> entry.test)
    return (; problems = AnswerList(problems[order], short_problems[order]), blocked = AnswerList(blocked))
end

function describe_problem(checked::CheckedProgram, result::TestResult)
    outcome, used = string(result.outcome), sort_by_names!(checked, collect(result.used_slots))
    result.outcome == stopped && return (; result.test, outcome, describe_stop(checked, result.fault)..., used)
    return (; result.test, outcome, result.signal, used)
end

"The short form of a problem. It has the number of the functions that the test used and not their names."
shorten_problem(problem::NamedTuple) = (; Base.structdiff(problem, NamedTuple{(:used,)})..., used_count = length(problem.used))
