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

const HELP_PATH = joinpath(RUNTIME_FOLDER, "Help.txt")
include_dependency(HELP_PATH)

"The pages of the help. The line `== <name>` starts the page of a command, and the page `giulia` lists the commands."
const HELP_PAGES = Dict(Pair(split(page, '\n'; limit = 2)...) for page in split(chopprefix(read(HELP_PATH, String), "== "), "\n== "))

"What an agent reads after a wrong command: the page of the command, or the page that lists the commands."
write_usage(command::AbstractString) = get(HELP_PAGES, command, HELP_PAGES["giulia"])

"""
Answer one request, with an `Answer` or with a `ProgramRun` for the command `run`. A request that fails changes nothing.
"""
function answer_request!(server::Server, arguments::Vector{String}, input::String)
    try
        return answer_command!(server, arguments, input)
    catch exception
        exception isa ReadException && return make_answer(false, (; errors = [(; error.line, error.message) for error in exception.errors]))
        exception isa MergeException && return make_answer(false, (; exception.program, conflicts = map(describe_conflict, exception.conflicts), describe_shared_slots(exception.conflicts)...))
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
    if command == "merge"
        for option in ("--only", "--known", "--with-used", "--replace")
            option in parameters && throw(RequestException("only the server in the language takes $option"))
        end
    end
    if command in ("uses", "list", "compare")
        for option in (command == "compare" ? ("--reached-by", "--in", "--names", "--counts") : ("--reached-by",))
            option in parameters[2:end] && throw(RequestException("only the server in the language takes $option in `$command`"))
        end
    end
    command == "test" && "--again" in parameters &&
        throw(RequestException("only the server in the language takes --again"))
    command == "test" && "--again-outside" in parameters &&
        throw(RequestException("only the server in the language takes --again-outside"))
    command in ("set", "rename", "delete", "move", "bind", "merge", "load") && "--message" in parameters &&
        throw(RequestException("only the server in the language takes --message"))
    if command == "branch" && length(parameters) == 2
        return answer_branch!(server, parameters...)
    elseif command == "delete-branch" && length(parameters) == 1
        return answer_branch_end!(server, parameters[1])
    elseif command in ("set", "rename", "delete", "move", "bind") && length(parameters) >= 3 && parameters[2] == "--from"
        edit = make_edit(command, filter(!=("--all"), parameters[4:end]), input)
        edit === nothing || return answer_edit!(edit, server, parameters[1], parameters[3], read_answer_limit(parameters[4:end]), command)
    elseif command == "show" && length(parameters) >= 1
        return answer_text!(server, parameters[1], filter(!=("--numbers"), parameters[2:end]), "--numbers" in parameters[2:end])
    elseif command in ("uses", "list", "compare") && length(parameters) >= 1
        query = read_query_parameters(parameters[2:end])
        count = query === nothing ? -1 : length(query.references)
        command == "uses" && count >= 1 && return answer_query!(find_uses, server, parameters[1], query)
        command == "list" && count in (0, 1) && return answer_query!(list_program, server, parameters[1], query)
        command == "compare" && count > 1 && throw(RequestException("only the server in the language compares the named things alone"))
        command == "compare" && count == 1 && return answer_comparison!(server, parameters[1], only(query.references), query)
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
    elseif command == "profile" && length(parameters) >= 2
        throw(RequestException("only the server in the language makes a profile"))
    elseif command == "build" && length(parameters) >= 3
        throw(RequestException("only the server in the language builds an executable"))
    elseif command in ("start", "evaluate", "copy-instance", "exchange-instances", "update", "forget", "stop", "instances")
        throw(RequestException("only the server in the language has instances"))
    elseif command in ("branches", "branch-settings")
        throw(RequestException("only the server in the language has $command"))
    end
    return Answer(false, write_usage(command))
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
        return make_answer(true, collect_garbage!(server, checked_programs))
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
    (; state, faults, commit_count, skipped) = load_branch!(server, folder, branch, commit)
    answer = (; branch, program = state.number, commits = commit_count, faults...)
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
the old one, and then merged. The store then also gets the old program with the edit alone, whose number is the right one for the next edit of the agent. Return
the state of the branch and the answer that describes the edit, with at most `room` characters of entries.
"""
function edit_branch!(edit::Function, server::Server, branch::String, from::String, room::Int)
    known, seed = get_branch_state!(server, branch), server.draw_seed()
    number = something(tryparse(Int, from), 0)
    program = number == known.number ? known.checked.program : get_old_program(server, branch, known, number, from)
    edited = edit_program(edit, known.checked.questions, program, seed, server.store.last_number)
    while true
        is_merged = number != known.number
        merged = is_merged ? merge_edit(program, edited, known.checked, known.number, seed, server.store.last_number) : edited
        stored = put_branch_state!(server, branch, known, [known.number], merged, room; source = is_merged ? edited.program : nothing, own = is_merged ? number => edited : nothing)
        if stored !== nothing
            is_merged || return stored
            (; state, answer) = stored
            # The program of the agent comes directly before the merged one. An edit that changes nothing in the branch stores none of them.
            own_number = state.number == known.number ? number : state.number - 1
            fields = (; program = own_number, merged = (; program = state.number, with = known.number), answer.fields...)
            return (; state, answer = EditAnswer(fields, answer.left_out, answer.lost_uses, answer.use_room, answer.field_names))
        end
        # Another agent was faster.
        known = get_branch_state!(server, branch)
    end
end

"""
What an answer says about the changes of a request, before the tests of the request ran. The two lists of `lost_uses` can have `use_room` characters of entries together, and `field_names` has the
names that fields got or lost. The number of the program is not here, because the store gives it later.
"""
struct EditAnswer
    fields::NamedTuple
    left_out::NamedTuple
    lost_uses::Vector{LostUse}
    use_room::Int
    field_names::Set{String}
end

"""
Make an edit, and say what it did. The entries of the answer have at most `limit` characters together. A `move` can not change the result of a test, and a `rename` only when the
program finds a field by its name.
"""
function answer_edit!(edit::Function, server::Server, branch::String, from::String, limit::Int, command::String)
    room = get_change_room(limit, command != "move")
    (; state, answer) = edit_branch!(edit, server, branch, from, room)
    is_tested = command == "rename" ? has_field_users(state.checked, answer.field_names) : command != "move"
    return is_tested ? answer_tested_edit!(server, state, answer, room) : make_answer(true, finish_edit_answer(state, answer))
end

"""
Whether the run can look for a field with one of some names: the program has an open use of it, or gets a field by a name that is a value. Then a new name of the field can change
what a test finds.
"""
has_field_users(checked::CheckedProgram, names::Set{String}) = !isempty(names) && use_things(checked) do bound
    has_users(name) = !isempty(Compiler.load_field_users!(bound, Compiler.get_number!(bound.program.names, name)))
    return !isempty(Compiler.load_name_value_users!(bound)) || any(has_users, names)
end

"""
The room of what a request did, when the entries of its answer have at most `limit` characters together. The changes and the faults get one half of them, and
the tests the other half.
"""
get_change_room(limit::Int, has_tests::Bool) = has_tests && limit != typemax(Int) ? div(limit, 2) : limit

"The answer of an edit that can change the results of tests, from the answer that describes it. It runs each test that has no result yet."
function answer_tested_edit!(server::Server, state::BranchState, answer::EditAnswer, room::Int)
    tests, counts = describe_edit_tests!(server, state, answer.lost_uses, room)
    return make_answer(true, (; finish_edit_answer(state, answer, counts)..., tests))
end

"The results of the tests, and the number of the tests of each lost use. The program is in the store already, so a fault in the run of the tests is no fault of the edit."
function describe_edit_tests!(server::Server, state::BranchState, lost_uses::Vector{LostUse}, limit::Int)
    try
        report = run_state_tests!(server, state)
        shown, left_out = share_room(list_test_faults(report), limit)
        tests = (; describe_code_fault(report)..., passed = count_passed(report), describe_old_tests(report)..., shown..., compiled_count = length(report.compiled), ran_count = length(report.ran), describe_left_out(left_out)...)
        return tests, count_use_tests(report, lost_uses)
    catch exception
        exception isa InterruptException && rethrow()
        report_fault!(server, "the tests after an edit gave a fault in the server", exception)
        return (; error = describe_fault(exception)), zeros(Int, length(lost_uses))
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
    room = get_change_room(limit, true)
    while true
        source_state, known = get_branch_state!(server, source), get_branch_state!(server, target)
        bases, base_programs = @lock server.store.lock begin
            bases = find_merge_bases(server.store, source_state.number, known.number, true)
            bases, [get_program(server.store, number, known.number, known.checked.program) for number in something(bases, Int[])]
        end
        check_decisions(bases, known.number, source, target, resolutions)
        if bases === nothing
            edited = EditedProgram(known.checked.program, [], Set())
            return answer_tested_edit!(server, known, describe_edit(known.checked, known.checked, edited, room), room)
        end
        if bases == [known.number]
            changes = find_changes(known.checked.program, source_state.checked.program)
            edited = EditedProgram(source_state.checked.program, changes, Set(change.thing for change in changes))
            answer = describe_edit(known.checked, source_state.checked, edited, room)
            state = move_branch_state!(server, target, known, source_state)
            stored = state === nothing ? nothing : (; state, answer)
        else
            edited = merge_programs(base_programs, source_state.checked.program, known.checked, known.number; resolutions, seed = server.draw_seed(),
                                    server.store.last_number)
            stored = put_branch_state!(server, target, known, [known.number, source_state.number], edited, room; source = source_state.checked.program)
        end
        # Another agent can change the branch before this merge ends. Then the merge starts again.
        stored === nothing || return answer_tested_edit!(server, stored.state, stored.answer, room)
    end
end

"Say what an edit changed, and what is wrong now. The entries have at most `room` characters together. `source` is the program from which a merge took its parts."
function describe_edit(before::CheckedProgram, after::CheckedProgram, edited::EditedProgram, room::Int; source::Union{Program,Nothing} = nothing)
    changes = sort!(show_names(after, describe_changes(before, after, edited), before.program); by = change -> change.slot)
    (; errors, blocked_count, warnings) = find_faults(after)
    lists = (; changes = AnswerList(changes, map(shorten_change, changes)), errors = AnswerList(errors), warnings = AnswerList(warnings),
             same_names = AnswerList(find_same_names(before, after, edited.changes)))
    lost_uses = find_lost_uses(before, after, edited.changes, source)
    find_entries(is_text) = AnswerList([describe_lost_use(use) for use in lost_uses if use.is_text == is_text])
    shown, left_out = share_room((; lists..., open_uses = find_entries(false), texts = find_entries(true)), room)
    left_out = Base.structdiff(left_out, NamedTuple{(:open_uses, :texts)})
    use_room = room - sum(measure_entries(shown[name]) for name in keys(lists))
    # An answer names the warnings and the equal names only when there are some.
    others = NamedTuple(name => shown[name] for name in (:warnings, :same_names) if !isempty(lists[name].entries))
    fields = (; shown.changes, shown.errors, blocked_count, others...)
    return EditAnswer(fields, left_out, lost_uses, use_room, find_changed_field_names(before, after, edited.changes))
end

"The fields of the answer to an edit. `counts` has the number of the tests of each lost use, and those with a test come first for their field."
function finish_edit_answer(state::BranchState, answer::EditAnswer, counts::Vector{Int} = zeros(Int, length(answer.lost_uses)))
    order = sort(collect(eachindex(counts)); by = place -> (answer.lost_uses[place].field, counts[place] == 0))
    places = map(is_text -> filter(place -> answer.lost_uses[place].is_text == is_text, order), (; open_uses = false, texts = true))
    shown, left_out = share_room(map(list -> AnswerList([describe_lost_use(answer.lost_uses[place], counts[place]) for place in list]), places), answer.use_room)
    groups = map(places, shown) do list, entries
        fields = [answer.lost_uses[place].field for place in list[eachindex(entries)]]
        return [(; field, definitions = entries[fields .== field]) for field in unique(fields)]
    end
    # An answer names a list only when it has entries.
    lists = NamedTuple(name => groups[name] for name in keys(groups) if !isempty(places[name]))
    return (; program = state.number, answer.fields..., lists..., describe_left_out((; answer.left_out..., left_out...))...)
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
    blocked_count = count(!is_made_slot, keys(find_obstacles(checked))) -
        count(((slot, check),) -> check isa FunctionCheck && !isempty(check.errors) && !is_made_slot(slot), checked.checks)
    warnings = [warning for (slot, check) in checked.checks if check isa FunctionCheck && !isempty(check.warnings)
                for warning in describe_warnings(checked, slot)]
    return (; errors = sort!(errors; by = Tuple), blocked_count, warnings = sort!(warnings; by = Tuple))
end

"""
The names that an edit gave to a thing while another thing has them too. Each one is a list of the things, with their numbers. An agent can have two
functions for one purpose after a merge, and no error says so. The name of a field counts in its struct.
"""
function find_same_names(before::CheckedProgram, after::CheckedProgram, changes::Vector{PartChange})
    is_named(program, thing, name) = haskey(program.contents, thing) && get(program.names, thing, nothing) == name
    names = Set(name for (; thing) in changes for name in (get(after.program.names, thing, nothing),)
                if name !== nothing && is_named(after.program, thing, name) && !is_named(before.program, thing, name))
    found = ["~" .* find_things(after, name) for name in names]
    # A field has no content of its own.
    has_new_name(thing) = !haskey(after.program.contents, thing) && get(before.program.names, thing, nothing) != get(after.program.names, thing, nothing)
    fields = unique(find_same_fields(after.program, change.thing) for change in changes if has_new_name(change.thing))
    return sort!([sort!(show_names(after, things)) for things in [found; fields] if length(things) > 1])
end

"The fields of the struct of a field that have its name, as `get_thing_slot` names them."
function find_same_fields(program::Program, field::String)
    owner = find_field_owner(program, field)
    owner === nothing && return String[]
    get_name(thing) = get(program.names, thing, nothing)
    return ["$owner.$(other.name)" for other in program.contents[owner].definition.fields if get_name(other.name) == get_name(field)]
end

"""
How each thing changed: the thing, its slot before it gets its names, and the kind of the change. A thing with more than one new part has the most important
change. A function without its methods is in the list only when its methods do not say the same.
"""
function find_change_kinds(before::CheckedProgram, after::CheckedProgram, edited::EditedProgram)
    things = unique(change.thing for change in edited.changes)
    versions(thing, part) = get_version(before.program, thing, part), get_version(after.program, thing, part)
    # A text that leaves a struct out makes its thing a function when a method of it stays.
    has_other_kind(thing) = typeof(before.program.contents[thing].definition) != typeof(after.program.contents[thing].definition)
    kinds = map(things) do thing
        (old_content, new_content), (old_name, new_name), (old_number, new_number) = (versions(thing, part) for part in (PART_CONTENT, PART_NAME, PART_SHORT_NUMBER))
        change = old_content === nothing && new_content !== nothing ? "added" : old_content !== nothing && new_content === nothing ? "removed" :
                 old_content != new_content || any(part -> !=(versions(thing, part)...), SIDE_PARTS) ?
                     (thing in edited.given || has_other_kind(thing) ? "changed" : "bound") :
                 old_name != new_name ? (old_name !== nothing !== new_name ? "renamed" : "") :
                 !=(versions(thing, PART_PLACE)...) ? "moved" :
                 # Two branches can make the same group, each with a number of its own. This says nothing to an agent.
                 old_number !== nothing !== new_number && !is_group(after.program, thing) ? "renumbered" : ""
        slot = get_thing_slot(haskey(after.program.contents, thing) || !haskey(before.program.contents, thing) ? after.program : before.program, thing)
        return (; thing, slot, change)
    end
    # A field that is new or that goes away is in the content of its struct. A method says the change of its function too, but not the comment
    # and the set of the function. A struct has a text of its own, so a method does not say its change.
    is_function(thing) = (content = get_content(after, before, thing); content !== nothing && content.definition === nothing && !is_group(content))
    said = Set((get_thing(content.definition), change) for (; thing, change) in kinds for content in (get_content(after, before, thing),)
               if content !== nothing && content.definition isa FunctionDefinition && is_function(get_thing(content.definition)))
    get_program(thing) = haskey(after.program.contents, thing) ? after.program : before.program
    has_text(thing) = haskey(get_program(thing).keeps, thing) || startswith(get_program(thing).contents[thing].text, '#')
    is_said(thing, change) = change != "changed" && (thing, change) in said && !(change in ("added", "removed") && has_text(thing))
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

"What an edit changed in each thing. A method and a computed constant have a result type. The callers matter when the result type changed, because their types can change too."
function describe_changes(before::CheckedProgram, after::CheckedProgram, edited::EditedProgram)
    kinds = find_change_kinds(before, after, edited)
    get_check((; checks), slot) = get(checks, get_code_slot(checks, slot), nothing)
    results = Dict(slot => (; old = get_result_type(get_check(before, slot)), new = get_result_type(get_check(after, slot))) for (; slot) in kinds)
    new_result_slots = String[slot for (slot, result) in results if result.old != result.new]
    list_callers((; checks)) = find_callers(checks, [get_code_slot(checks, slot) for slot in new_result_slots])
    old_callers, new_callers = list_callers(before), list_callers(after)
    return map(kinds) do kind
        (; slot, change) = kind
        change in ("renamed", "moved", "renumbered") && return (; slot, change, describe_part_change(before, after, kind)...)
        any(checked -> get_check(checked, slot) isa FunctionCheck, (before, after)) || return (; slot, change)
        result = results[slot]
        result.old == result.new && return (; slot, change, result)
        # A function that selects the method when it runs calls it only through slots that the compiler makes, so it is no direct caller.
        # The code of a closure is a part of its method, which is the caller.
        is_shown(caller) = haskey(after.checks, caller) && !is_selection_slot(caller) && !is_closure_slot(caller)
        callers = filter(is_shown, union(old_callers[get_code_slot(before.checks, slot)], new_callers[get_code_slot(after.checks, slot)]))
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
    is_made_slot(slot) && return describe_made_messages(checked, slot, messages === checked.checks[slot].errors ? Compiler.list_made_errors : list_exact_warnings)
    nodes, lines = @lock COMPILER_LOCK begin
        questions = use_questions!(checked)
        (; bound, program) = questions
        number = Compiler.get_number!(program.names, slot)
        nodes = get_nodes(read_answer(questions, slot))
        nodes, Compiler.find_shown_lines(bound, Compiler.find_slot_thing(bound, number), nodes)
    end
    shown = show_names(checked, [(; slot = get_shown_slot(slot), line, message.message) for (line, message) in zip(lines, messages)])
    # Two messages at one node, such as those of two members of a union, have no order in the program, so they get the one of their texts.
    return shown[sort(eachindex(shown); by = index -> (findfirst(==(nodes[index]), nodes), shown[index].message))]
end

list_exact_warnings(bound, slot) = Compiler.list_exact_warnings(bound, Compiler.make_exact_callers(bound.program, false, Int[]), slot)

"The messages about a slot that the compiler makes. They stand at definitions, because its code has no text."
function describe_made_messages(checked::CheckedProgram, slot::String, list_messages)
    messages = @lock COMPILER_LOCK begin
        (; bound, program) = use_questions!(checked)
        [(; slot = program.names.texts[message.slot], message.line, message.message) for message in list_messages(bound, Compiler.get_number!(program.names, slot))]
    end
    return show_names(checked, messages)
end

describe_conflict(conflict::MergeConflict) =
    (; conflict.slot, part = ("name", "place", "content", "number", "requires", "provides", "declares", "keeps", "struct")[conflict.part], from = conflict.source, into = conflict.target)

"The field `note` of the answer when more than one method with a conflict has the same slot. A new name can give two methods the same types."
function describe_shared_slots(conflicts::Vector{MergeConflict})
    slots = sort!([conflict.slot for conflict in conflicts if conflict.part == PART_CONTENT])
    shared = filter(slot -> count(==(slot), slots) > 1, unique(slots))
    notes = ["$(count(==(slot), slots)) conflicts have the slot $slot; write $slot in the command once for each one that must go away" for slot in shared]
    return isempty(notes) ? (;) : (; note = join(notes, "; "))
end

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
    methods = use_things(checked) do bound
        (; kind, members) = bound.things[get_index(bound, thing)]
        [get_text(bound, bound.things[index].number) for index in members if kind == Compiler.NODE_FUNCTION_NAME]
    end
    # A function with one method is this method.
    has_text = haskey(program.keeps, thing) || startswith(show_text(checked, thing), '#')
    length(methods) == 1 && !has_text && (thing = only(methods); methods = String[])
    slot, text, group = get_thing_slot(program, thing), show_text(checked, thing, has_numbers), get_group(program, thing)
    definition_slot = something(find_definition_slot(program, thing), "")
    is_function_line = program.contents[thing].definition === nothing
    line = is_function_line ? (; slot, group, text, methods = sort_by_names!(checked, [get_thing_slot(program, method) for method in methods])) : (; slot, group, text)
    haskey(checks, definition_slot) || return show_names(checked, line)
    check = checks[definition_slot]
    # The own check of a method does not find the errors of the slots that the compiler makes from it.
    made_slots = filter(other -> is_made_slot(other) && checks[other].definition == definition_slot, keys(checks))
    made_errors = sort!([error for other in made_slots for error in describe_errors(checked, other)]; by = Tuple)
    errors = [(; error.line, error.message) for error in [describe_errors(checked, definition_slot); made_errors]]
    code_slot = is_function_line ? slot : get_code_slot(checks, slot)
    code_check = get(checks, code_slot, nothing)
    blocked_by = sort_by_names!(checked, unique(get_shown_slot(obstacle) for obstacle in check.blocked_by))
    code_check isa FunctionCheck || return show_names(checked, (; line..., errors, blocked_by))
    callers = sort_by_names!(checked, collect(String, only(values(find_callers(checks, [code_slot])))))
    return show_names(checked, (; slot, group, text, result = code_check.result_type, callers, errors, blocked_by))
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
    return make_answer(is_good, (; describe_code_fault(report)..., passed = passed_count, describe_old_tests(report)..., shown..., compiled..., ran..., describe_left_out(left_out)...))
end

"Why the server could not make some machine code. An answer has this field only then."
describe_code_fault(report::TestReport) = isempty(report.faults) ? (;) : (; error = describe_fault(first(report.faults)))

count_passed(report::TestReport) = count(result -> result.outcome == passed, report.results)

"Whether a result of a report comes from an earlier run and can be old."
is_old(report::TestReport, result::TestResult) = result.validity == result_can_be_old && !(result.test in report.ran)

"How many results of a report can be old. An answer has the number when it is not 0."
function describe_old_tests(report::TestReport)
    can_be_old_count = count(result -> is_old(report, result), report.results)
    return can_be_old_count == 0 ? (;) : (; can_be_old_count)
end

"The tests that did not pass, the tests that can not run, and the tests that run again at each request, in the order of the names. An answer has the last list only when it has a test."
function list_test_faults(report::TestReport)
    (; checked) = report
    show(values) = show_names(checked, values)
    results = filter(result -> result.outcome != passed, report.results)
    problems = show([describe_problem(checked, result, is_old(report, result)) for result in results])
    order = sortperm(problems; by = problem -> problem.test)
    short_problems = map(shorten_problem, problems)
    blocked = sort!(show([(; test, error_in = get_shown_slot(error_in)) for (test, error_in) in report.obstacles]); by = entry -> entry.test)
    unkept = sort!(show([(; result.test, reason = UNKEPT_REASONS[result.validity]) for result in report.results if haskey(UNKEPT_REASONS, result.validity) && has_own_end(result)]);
                   by = entry -> entry.test)
    return (; problems = AnswerList(problems[order], short_problems[order]), blocked = AnswerList(blocked), (isempty(unkept) ? (;) : (; runs_again = AnswerList(unkept)))...)
end

"Why the store does not keep the result of a test that the program ended. For each other test that runs again, `problems` says why."
const UNKEPT_REASONS = Dict(result_of_full_stack => "its calls filled the whole stack",
                            result_of_long_names => "its types have names of more than 256 KB",
                            result_of_unnamed_type => "its run used a type that a kept result can not name")

function describe_problem(checked::CheckedProgram, result::TestResult, is_old::Bool)
    outcome, used = string(result.outcome), sort_by_names!(checked, get_shown_slot.(collect(result.used_slots)))
    calls, tasks = describe_waiting_calls(checked, result.calls), describe_waiting_tasks(checked, result.tasks)
    age = is_old ? (; can_be_old = true) : (;)
    result.outcome == stopped && return (; result.test, outcome, describe_stop(checked, result.fault)..., age..., calls..., tasks..., used)
    return (; result.test, outcome, result.signal, age..., calls..., used)
end

"The short form of a problem. It has the numbers of the functions that the test used, of the calls that waited and of the tasks, and not their names."
function shorten_problem(problem::NamedTuple)
    call_count = length(get(problem, :calls, [])) + get(problem, :more_calls, 0)
    task_count = length(get(problem, :tasks, [])) + get(problem, :more_tasks, 0)
    counts = (; (call_count == 0 ? (;) : (; call_count))..., (task_count == 0 ? (;) : (; task_count))...)
    return (; Base.structdiff(problem, NamedTuple{(:calls, :more_calls, :tasks, :more_tasks, :used)})..., counts..., used_count = length(problem.used))
end
