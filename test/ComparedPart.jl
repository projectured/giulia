# The model of the parts and the forms of an answer of `compare`: a plain walk over the whole answer, which both servers give, with the things of the two programs.

using Giulia: CheckedProgram, FunctionDefinition, find_field_owner, find_things, get_branch_state!, get_group, get_thing, is_group, show_names

load_helpers("InstanceUse", "NewServerUse")

"The entries of the whole answer of `compare`, each one with the long number of its thing. Two things can have the same name, and then their long numbers give the order."
function read_compared_changes(before::CheckedProgram, after::CheckedProgram, entries)
    changes = Giulia.find_changes(before.program, after.program)
    kinds = Giulia.find_change_kinds(before, after, Giulia.EditedProgram(after.program, changes, Set(change.thing for change in changes)))
    slots = [kind.change == "removed" ? show_names(before, kind.slot) : show_names(after, kind.slot, before.program) for kind in kinds]
    order = sortperm(collect(zip(slots, [kind.thing for kind in kinds])))
    slots[order] == [entry["slot"] for entry in entries] || error("the answer has the changes $([entry["slot"] for entry in entries]), and the model has $(slots[order])")
    return [(; kinds[index].thing, entry) for (index, entry) in zip(order, entries)]
end

"The definition of a thing: the struct of a field, and each other thing itself."
find_model_definition(program, thing) = haskey(program.contents, thing) ? thing : something(find_field_owner(program, thing), thing)

"The group of a thing: a group is in itself, a field in the group of its struct, and a thing that the program does not have in none."
function find_model_group(checked::CheckedProgram, thing)
    (; program) = checked
    thing = find_model_definition(program, thing)
    haskey(program.contents, thing) || return nothing
    return is_group(program, thing) ? thing : get_group(program, thing)
end

"Add the line of the function of each method to some definitions."
function add_function_lines!(definitions, (; contents))
    owners = [get_thing(contents[thing].definition) for thing in definitions if haskey(contents, thing) && contents[thing].definition isa FunctionDefinition]
    return union!(definitions, filter(owner -> haskey(contents, owner) && contents[owner].definition === nothing, owners))
end

"The definitions that a name means in a program: a function and a type come with their methods, a method with the line of its function, and a field is a part of its struct."
function list_model_definitions(checked::CheckedProgram, name)
    (; program) = checked
    found = Set{String}()
    methods = [(thing, content.definition) for (thing, content) in program.contents if content.definition isa FunctionDefinition]
    for thing in find_things(checked, name)
        thing = find_model_definition(program, thing)
        push!(found, thing)
        # The value that a method calls is its first argument, and the method has the name `::`.
        union!(found, (method for (method, definition) in methods if thing in (get_thing(definition), definition.name == "::" ? first(eachsplit(definition.arguments[1].type, '{')) : "")))
    end
    return add_function_lines!(found, program)
end

"""
Whether a program has a thing in the part of an answer. An empty list and `nothing` take no thing away. A thing that the program deleted is in no group, and a name with its number, such
as `limit₅`, means it while a definition uses it.
"""
function is_in_model_part(checked::CheckedProgram, thing, names, groups, reached)
    group = find_model_group(checked, thing)
    isempty(groups) || any(name -> group in find_things(checked, name), groups) || return false
    thing = find_model_definition(checked.program, thing)
    isempty(names) || any(name -> thing in list_model_definitions(checked, name), names) || return false
    return reached === nothing || thing in reached
end

"""
The changes in the forms with the groups: for each group its name with the names of the changed things, or with their number. The changes have the order of the answer. A deleted
thing that a definition still uses is in no group, and its changes stand in the group with the empty name.
"""
function group_model_changes(before::CheckedProgram, after::CheckedProgram, changes, has_names)
    groups = Dict{String,Dict{String,Any}}()
    for (; thing, entry) in changes
        group = something(find_model_group(entry["change"] == "removed" ? before : after, thing), "")
        found = get!(() -> Dict{String,Any}("group" => isempty(group) ? "" : show_names(after, group, before.program)), groups, group)
        found[entry["change"]] = has_names ? push!(get(found, entry["change"], []), entry["slot"]) : get(found, entry["change"], 0) + 1
    end
    return [groups[number] for number in sort!(collect(keys(groups)); by = number -> (groups[number]["group"], number))]
end

"""
Ask the server in the language for a random part of the changes between two branches, in each form. The part has the changes of some names, of some groups and of what some
definitions reach, as the server says it for each branch. Return how many changes the part has and how many answers differ from the model.
"""
function compare_random_part(random, server, folder, old_branch, branch, choose_names)
    ask(arguments...) = (answer = send_request(folder, collect(String, arguments)); (answer[1] == 0, first(read_json_value(answer[2]))))
    before, after = get_branch_state!(server, old_branch).checked, get_branch_state!(server, branch).checked
    is_good, whole = ask("compare", old_branch, branch, "--all")
    is_good || error("the server does not compare $old_branch with $branch: $whole")
    names = [choose_names(before); choose_names(after)]
    is_group_name(name) = any(checked -> any(thing -> is_group(checked.program, thing), find_things(checked, name)), (before, after))
    groups = [filter(is_group_name, names); "main.gl"]
    names = filter(!is_group_name, names)
    choose(list, share) = rand(random) < share && !isempty(list) ? rand(random, list, rand(random, 1:2)) : String[]
    names, groups, starts = choose(names, 0.4), choose(groups, 0.4), choose(names, 0.4)
    reached = map((old_branch => before, branch => after)) do (name, checked)
        isempty(starts) && return nothing
        known = filter(start -> !isempty(find_things(checked, start)), starts)
        isempty(known) && return Set{String}()
        is_good, answer = ask("list", name, "--reached-by", known..., "--all")
        is_good || error("the server does not list what $known reach in $name: $answer")
        found = Set(thing for definition in answer["definitions"] for thing in find_things(checked, definition["slot"]))
        # The list has no deleted thing, and the name of one means it.
        union!(found, (thing for start in known for thing in find_things(checked, start) if find_model_group(checked, thing) === nothing))
        return add_function_lines!(found, checked.program)
    end
    has_unknown = any(name -> all(checked -> isempty(find_things(checked, name)), (before, after)), [names; groups; starts])
    changes = filter(read_compared_changes(before, after, whole["changes"])) do (; thing)
        return is_in_model_part(before, thing, names, groups, reached[1]) || is_in_model_part(after, thing, names, groups, reached[2])
    end
    words = [names; isempty(groups) ? [] : ["--in"; groups]; isempty(starts) ? [] : ["--reached-by"; starts]]
    lines, named, counted = [entry for (; entry) in changes], (group_model_changes(before, after, changes, has_names) for has_names in (true, false))...
    different = 0
    for (forms, key, expected) in ((["--all"], "changes", lines), (["--names", "--all"], "groups", named), (["--counts"], "groups", counted), (String[], "", nothing))
        is_good, answer = ask("compare", old_branch, branch, words..., forms...)
        if has_unknown
            is_right = !is_good && startswith(answer["error"], "the two programs have no ")
        elseif key == ""
            # Without an option, the answer has one of the forms, and the lines when they are few.
            is_right = !haskey(answer, "left_out") && (haskey(answer, "changes") ? answer["changes"] == lines : answer["groups"] in (named, counted))
        else
            is_right = is_good && answer[key] == expected && !haskey(answer, "left_out")
        end
        is_right && continue
        different += 1
        println("compare $old_branch $branch $(join([words; forms], ' ')) gives\n$answer\nand the model gives\n$expected\nfrom the changes\n$(whole["changes"])\n")
    end
    return (; changes = length(changes), bound = count(change -> change.entry["change"] == "bound", changes), different)
end
