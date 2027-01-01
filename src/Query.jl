# The queries of an agent. `compiler/Query.gl` finds the answers. This file writes them as JSON.

"What an agent wrote after the branch in a query. Without `groups`, the query is about all. `--all` takes the limit away."
struct QueryParameters
    references::Vector{String}
    groups::Vector{String}
    limit::Int
end

"Read the parameters of a query, or return `nothing` when no group is behind `--in`."
function read_query_parameters(parameters::Vector{String})
    limit = read_answer_limit(parameters)
    parameters = filter(!=("--all"), parameters)
    place = something(findfirst(==("--in"), parameters), length(parameters) + 1)
    place == length(parameters) && return nothing
    return QueryParameters(parameters[1:place-1], parameters[place+1:end], limit)
end

# The entries of one answer. After the first one that does not fit, no other one is in the answer.
mutable struct AnswerEntries
    const limit::Int
    size::Int
    left_out_count::Int
end

AnswerEntries(limit::Int) = AnswerEntries(limit, 0, 0)

"The entries that fit into the answer. `make_entry` can return `nothing` for an entry that does not fit."
function take_entries!(make_entry::Function, entries::AnswerEntries, values)
    taken = NamedTuple[]
    for value in values
        entry = entries.left_out_count == 0 ? make_entry(value) : nothing
        entry === nothing || (entries.size += measure_entry(entry))
        entry === nothing || entries.size > entries.limit ? (entries.left_out_count += 1) : push!(taken, entry)
    end
    return taken
end

"Answer a query about the program of a branch. `find` gives the fields of the answer. It gets the entries, the program and the parameters."
function answer_query!(find::Function, server::Server, branch::String, query::QueryParameters)
    (; number, checked) = get_branch_state!(server, branch)
    entries = AnswerEntries(query.limit)
    return make_query_answer(entries, (; program = number, find(entries, checked, query)...))
end

make_query_answer(entries::AnswerEntries, value::NamedTuple) =
    make_answer(true, entries.left_out_count == 0 ? value : (; value..., left_out = entries.left_out_count))

"Call a function with the things of a program in the memory of the compiler. A query uses more of this memory too."
use_things(action::Function, checked::CheckedProgram) = @lock COMPILER_LOCK begin
    limit_size!(checked.questions)
    action(use_questions!(checked).bound)
end

"The places of the things that a request can mean, in the order of their names. The compiler has them in an order that depends on the edits before."
find_sorted_things(bound::Compiler.BoundProgram, reference::String) = sort!(collect(Compiler.find_things(bound, reference)); by = thing -> Compiler.show_slot(bound, thing))

"The places of the groups that a query names."
function find_groups(bound::Compiler.BoundProgram, query::QueryParameters)
    return mapreduce(vcat, query.groups; init = Int[]) do name
        groups = filter(index -> bound.things[index].kind == Compiler.KIND_GROUP, find_sorted_things(bound, name))
        isempty(groups) && throw(EditException("the program has no group $name"))
        return groups
    end
end

"The part of a program with some groups, or the whole program without one."
make_group_part(bound::Compiler.BoundProgram, groups::Vector{Int}) = Compiler.make_group_part(CompilerMemory.make_array(bound, groups))

"The definitions that a query found, each one with its lines. The compiler gives no lines for those that can not fit."
describe_found_texts!(entries::AnswerEntries, bound::Compiler.BoundProgram, texts) =
    take_entries!(text -> isempty(text.lines) ? nothing : (; slot = Compiler.show_slot(bound, text.thing), lines = collect(text.lines)), entries, texts)

"""
Say where some things are used. `open_uses` has the definitions where only the run finds the field, in an object that can have it, and `unbound` those with the same
name where it has no thing yet.
"""
find_uses(entries::AnswerEntries, checked::CheckedProgram, query::QueryParameters) = use_things(checked) do bound
    part = make_group_part(bound, find_groups(bound, query))
    search = Compiler.make_use_search(bound, part, query.limit)
    uses, open_uses, unbound = NamedTuple[], NamedTuple[], NamedTuple[]
    for reference in query.references
        things = find_sorted_things(bound, reference)
        fields = sort!(collect(Compiler.find_field_references(bound, reference)); by = field -> Compiler.show_field_reference(bound, field))
        field_uses = [Compiler.find_open_field_uses(bound, field, part, query.limit) for field in fields]
        unbound_uses = Compiler.find_unbound_uses(bound, reference, search)
        isempty(things) && isempty(unbound_uses) && all(found -> isempty(found.open) && isempty(found.unbound), field_uses) &&
            throw(EditException("the program has no $reference"))
        for thing in things
            bound.things[thing].kind == Compiler.KIND_GROUP && throw(EditException("$reference is a group, and no definition uses a group"))
            found = Compiler.find_uses(bound, thing, search)
            push!(uses, (; thing = Compiler.show_slot(bound, thing), definitions = describe_found_texts!(entries, bound, found)))
        end
        isempty(unbound_uses) || push!(unbound, (; name = reference, definitions = describe_found_texts!(entries, bound, unbound_uses)))
        for (field, found) in zip(fields, field_uses)
            name = Compiler.show_field_reference(bound, field)
            isempty(found.open) || push!(open_uses, (; field = name, definitions = describe_found_texts!(entries, bound, found.open)))
            isempty(found.unbound) || push!(unbound, (; name, definitions = describe_found_texts!(entries, bound, found.unbound)))
        end
    end
    lists = (; open_uses, unbound)
    return (; uses, (name => list for (name, list) in pairs(lists) if !isempty(list))...)
end

"Give the groups of a program, the definitions of some groups, or the definitions that contain a text."
list_program(entries::AnswerEntries, checked::CheckedProgram, query::QueryParameters) = use_things(checked) do bound
    groups = find_groups(bound, query)
    if !isempty(query.references)
        text = only(query.references)
        (isempty(text) || contains(text, '\n')) && throw(RequestException("the text to search is a part of one line"))
        return (; definitions = describe_found_texts!(entries, bound, Compiler.find_definitions(bound, text, make_group_part(bound, groups), query.limit)))
    elseif isempty(groups)
        return (; groups = take_entries!(file -> describe_group(bound, file), entries, Compiler.list_group_files(bound)))
    end
    definitions = (index for group in groups for index in Compiler.list_definitions!(bound, group))
    return (; definitions = take_entries!(index -> describe_head(bound, checked, index), entries, definitions))
end

add_comment(entry::NamedTuple, comment::String) = isempty(comment) ? entry : (; entry..., comment)

describe_group(bound::Compiler.BoundProgram, file) =
    add_comment((; group = file.name, definitions = length(Compiler.list_definitions!(bound, file.index))), Compiler.get_first_comment(bound, file.index))

"""
The line of a definition in a list: its name with the types of its arguments, its kind when it is no method, the result type of a method or of a
computed constant, and the first line of its comment.
"""
function describe_head(bound::Compiler.BoundProgram, checked::CheckedProgram, index::Int)
    thing = bound.things[index]
    slot = Compiler.show_slot(bound, index)
    line = thing.kind == Compiler.NODE_FUNCTION ? (; slot) : (; slot, kind = Compiler.describe_kind(thing.kind))
    code_slot = Compiler.find_thing_code(bound, index)
    if code_slot != 0
        check = get(checked.checks, get_text(bound, code_slot), nothing)
        line = (; line..., result = check isa FunctionCheck && check.result_type !== nothing ? Compiler.write_names(bound, check.result_type) : nothing)
    end
    return add_comment(line, Compiler.get_first_comment(bound, index))
end

get_text(bound::Compiler.BoundProgram, number::Int) = number == 0 ? "" : bound.program.names.texts[number]

"Say what the second branch has that the first one does not have."
function answer_comparison!(server::Server, old_branch::String, new_branch::String, query::QueryParameters)
    old, new = get_branch_state!(server, old_branch), get_branch_state!(server, new_branch)
    entries = AnswerEntries(query.limit)
    return make_query_answer(entries, (; old_program = old.number, program = new.number, changes = compare_programs(entries, old.checked, new.checked)))
end

"How each thing differs in two programs. The lines of a definition are those that an agent sees in the two programs."
function compare_programs(entries::AnswerEntries, before::CheckedProgram, after::CheckedProgram)
    changes = find_changes(before.program, after.program)
    # No content of the second program is there only because a name got its thing.
    kinds = find_change_kinds(before, after, EditedProgram(after.program, changes, Set(change.thing for change in changes)))
    show(value) = show_names(after, value, before.program)
    # In the second program, the name of a removed thing can mean another one.
    is_removed = [kind.change == "removed" for kind in kinds]
    slots = [kind.slot for kind in kinds]
    slots[is_removed], slots[.!is_removed] = show_names(before, slots[is_removed]), show(slots[.!is_removed])
    old_texts, new_texts = (show_compared_texts(checked, [kind.thing for kind in kinds]) for checked in (before, after))
    # Two things can have the same slot, such as a method that went away and a new one.
    order = sortperm(collect(zip(slots, [kind.thing for kind in kinds])))
    return take_entries!(entries, order) do index
        (; thing, change), slot = kinds[index], slots[index]
        change in ("renamed", "moved", "renumbered") && return show((; slot, change, describe_part_change(before, after, kinds[index])...))
        change == "added" && return add_text((; slot, change), new_texts[index])
        change == "removed" && return add_text((; slot, change), old_texts[index])
        lines = [(; change.line, old = collect(change.old), new = collect(change.new)) for change in Compiler.compare_texts(old_texts[index], new_texts[index])]
        # With equal texts, a name means another thing now.
        entry = isempty(lines) ? (; slot, change = "bound") : (; slot, change)
        is_group(after.program, thing) || get_group(before.program, thing) == get_group(after.program, thing) || (entry = show((; entry..., group = get_group(after.program, thing))))
        return isempty(lines) ? entry : (; entry..., lines)
    end
end

add_text(entry::NamedTuple, text::String) = isempty(text) ? entry : (; entry..., text)

"The text of each of some things in a program, or an empty one. For a group, it is the comment."
show_compared_texts(checked::CheckedProgram, things::Vector{String}) = use_things(checked) do bound
    map(things) do thing
        haskey(checked.program.contents, thing) || return ""
        index = get_index(bound, thing)
        return bound.things[index].kind == Compiler.KIND_GROUP ? Compiler.show_group_comment(bound, index) : Compiler.show_definition(bound, index)
    end
end
