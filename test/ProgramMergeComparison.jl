# The random comparison of small and full merges of programs with all kinds of definitions, in the server in the language. After each merge, the second
# description of the rules in `MergeComparison.jl` says which versions each part of each thing can have, with the programs from which the merge of this thing
# starts. A slow search through the whole history finds these programs, also those that a `collect` deleted from the store. `VersionModel.jl` checks the versions of the
# definitions in each program, and the answers about them.

using Giulia: CheckedProgram, PartChange, apply_changes, make_content

load_helpers("InstanceUse", "MergeComparison", "NewServerUse", "VersionModel")

"""
A program of the store, and the programs that it was made from. The name `:all` in an origin stands for all things, and the number of a thing for this thing
alone.
"""
struct StoredProgram
    checked::CheckedProgram
    origins::Vector{Tuple{Int,Symbol}}
end

"""
The programs from which the merge of a thing starts. Each origin of a program behind both sides is behind both sides too. So the nearest ones are those that are the
origin of no other one.
"""
function find_thing_starts(programs, source, target, thing)
    shared = intersect(find_graph_ancestors(programs, source, thing), find_graph_ancestors(programs, target, thing))
    return sort!(collect(setdiff(shared, (origin for number in shared for (origin, name) in programs[number].origins if name in (:all, thing)))))
end

"Read the programs that the store got after the known ones, and check the versions of their definitions."
function read_new_programs!(programs, history, folder)
    last_number = maximum(keys(programs); init = 0)
    for (number, parent) in run_store_query(folder, "SELECT number, parent FROM programs WHERE number > ? ORDER BY number", last_number)
        known = parent == 0 ? Giulia.EMPTY_PROGRAM : programs[parent].checked
        changes = [PartChange(thing, part, version) for (thing, part, version) in read_new_parts(folder, number)]
        program = apply_changes(change -> make_content(change.version), known.program, changes)
        origins = [(origin, name === nothing ? :all : Symbol(name)) for (origin, name) in
                   run_store_query(folder, "SELECT origin, (SELECT text FROM texts WHERE number = definition) FROM origins WHERE program = ?", number)]
        check_field_structs(program)
        programs[number] = StoredProgram(make_checked_program(program, known), origins)
        add_versioned_program!(history, folder, number, parent, origins, program)
    end
end

"The name of a thing of a program with its small number, as an agent writes it."
show_reference(checked, thing) = only(show_names(checked, [replace(Giulia.get_thing_slot(checked.program, thing), "~" => "~~")]))

"Stop when a thing that a small merge did not look at has another version than the target."
function check_other_things(source, target, merged, noted)
    for thing in setdiff(list_things(target, merged), noted), part in (PART_NAME, PART_PLACE, PART_CONTENT, PART_REQUIRES, PART_PROVIDES, PART_DECLARES, PART_KEEPS)
        into, new = (get_part(program, thing, part) for program in (target, merged))
        # A used thing that did not come has only its name, and a name that nothing uses can go away.
        part == PART_NAME && (into === nothing || new === nothing) && !haskey(merged.contents, thing) && continue
        # A function that the source renamed and deleted can stay for a method outside of the merge. It gets the new name, and no origin.
        part == PART_NAME && !haskey(source.contents, thing) && has_members(merged, thing) && is_version(merged, new, get_part(source, thing, part)) && continue
        is_version(merged, new, into) || error("the small merge changed the part $part of $thing: $(describe_versions(["into" => into, "merged" => new]))")
    end
end

"""
Make random edits, some of them in an older program, small merges, full merges and collects in three branches of a server, and check each merge. Return how many steps of each kind there were.
"""
function compare_program_merges(random, step_count)
    counts = Dict(name => 0 for name in (:different, :edits, :merged_edits, :refused, :small, :known, :used, :replaced, :full, :unchanged, :conflicts, :field_conflicts, :decisions, :unclear, :same_types, :rules, :collects, :versions, :first_versions, :shown, :returned))
    mktempdir() do folder
        with_new_server(folder; seed = rand(random, 1:1_000_000)) do send
            programs, branches, history = Dict{Int,StoredProgram}(), Dict{String,Int}(), VersionHistory()
            read_new_programs!(programs, history, folder)
            for branch in ("main", "a", "b")
                branch == "main" || send("branch", branch, "main")
                branches[branch] = maximum(keys(programs))
            end
            for _ in 1:step_count
                run_random_step!(counts, random, programs, history, branches, folder, send)
                rand(random) < 0.2 && ask_versions!(counts, random, programs, history, branches, folder, send)
            end
        end
    end
    return counts
end

function run_random_step!(counts, random, programs, history, branches, folder, send)
    target, source = first(shuffle(random, sort!(collect(keys(branches)))), 2)
    choice = rand(random)
    if choice < 0.5
        # An agent can have read an older program of the branch that no `collect` deleted. The store then gets a program with this edit alone too, and the merges below find their starts in a history
        # with both. The programs that came only for some things are not in the history of an edit.
        kept = Set(number for (number,) in run_store_query(folder, "SELECT number FROM programs"))
        former_programs = sort!(collect(intersect(find_graph_ancestors(programs, branches[target], nothing), kept)))
        from = rand(random) < 0.3 ? rand(random, last(former_programs, 6)) : branches[target]
        arguments, input = choose_random_edit(random, programs[from].checked)
        code, answer = send(arguments[1], target, "--from", "$from", arguments[2:end]...; input)
        counts[code == 0 ? :edits : :refused] += 1
        counts[:merged_edits] += code == 0 && contains(answer, "\"merged\": ")
        code == 0 && take_program!(programs, history, branches, folder, target, answer)
    elseif choice < 0.55
        counts[:collects] += 1
        code, answer = send("collect")
        code == 0 || error("a collect gives $answer")
        ask_first_versions!(counts, programs, history, branches, folder, send)
    elseif choice < 0.8
        counts[:small] += 1
        named = choose_things(random, programs[branches[source]].checked.program, programs[branches[target]].checked.program)
        options = [option for (option, share) in ("--with-used" => 0.3, "--replace" => 0.3) if rand(random) < share]
        counts[:used] += "--with-used" in options
        counts[:replaced] += "--replace" in options
        isempty(named) || merge_and_check!(counts, random, programs, history, branches, folder, send, source, target, named, options)
    elseif choice < 0.85
        counts[:known] += 1
        merge_and_check!(counts, random, programs, history, branches, folder, send, source, target, nothing, rand(random) < 0.3 ? ["--known", "--with-used"] : ["--known"])
    elseif choice < 0.95
        counts[:full] += 1
        merge_and_check!(counts, random, programs, history, branches, folder, send, source, target, nothing, String[])
    else
        counts[:rules] += 1
        check_order!(counts, random, programs, history, branches, folder, send, source, target)
    end
end

"""
After a `collect`, ask each branch for the first version of each definition with the row 0. Such a program got a parent with a later version, and it has no other row of the definition when only the
version is another one.
"""
function ask_first_versions!(counts, programs, history, branches, folder, send)
    kept = [history.programs[number] for (number,) in run_store_query(folder, "SELECT number FROM programs")]
    for (thing,) in run_store_query(folder, "SELECT DISTINCT texts.text FROM changes JOIN texts ON texts.number = thing WHERE part = ? AND version = 0 ORDER BY thing", PART_VERSION)
        any(program -> haskey(program.states, thing) && get(program.versions, thing, 1) == 1, kept) || continue
        for (branch, number) in sort!(collect(branches))
            haskey(history.programs[number].states, thing) || continue
            reference = show_reference(programs[number].checked, thing)
            code, answer = send("show", branch, reference, "--version", "1")
            contains(answer, "more than one thing has the name") && continue
            code == 0 || contains(answer, "does not fit into the program") || error("the version 1 of $reference in $branch gives $answer")
            counts[:first_versions] += 1
            get(history.programs[number].versions, thing, 1) == 1 || continue
            code, answer = send("versions", branch, reference, "--all")
            code == 0 || error("the versions of $reference give $answer")
            check_versions_answer(history, answer, number, thing, true)
        end
    end
end

"""
Ask for the versions of a definition of a branch, and check the answer. Then show one of them, and put its text into a new branch: the definition says there what the version says, when the program
still has all that the version uses.
"""
function ask_versions!(counts, random, programs, history, branches, folder, send)
    branch = rand(random, sort!(collect(keys(branches))))
    number = branches[branch]
    (; checked) = programs[number]
    things = sort!(collect(keys(history.programs[number].states)))
    isempty(things) && return
    thing = rand(random, things)
    reference = show_reference(checked, thing)
    code, answer = send("versions", branch, reference, "--all")
    if code != 0
        # A type without a definition has no number, so no command can name one of two methods such as `isless(C, C)`.
        contains(answer, "more than one thing has the name") || error("the versions of $reference give $answer")
        return
    end
    counts[:versions] += 1
    versions = check_versions_answer(history, answer, number, thing, counts[:collects] > 0)
    version = rand(random, versions)
    code, answer = send("show", branch, reference, "--version", string(version))
    if code != 0
        contains(answer, "does not fit into the program") || error("the version $version of $reference gives $answer")
        return
    end
    counts[:shown] += 1
    text, (old_text, sides, fields, methods) = first(read_json_value(answer))["text"], history.states[(thing, version)]
    (; contents, names) = checked.program
    # Only a single method can come back without the other methods of the function.
    haskey(contents, thing) && contents[thing].definition isa FunctionDefinition || return
    used_things = [used.match for part in [old_text; filter(!isnothing, sides)] for used in eachmatch(r"~\w+", part)]
    all(used -> haskey(contents, used) || haskey(names, used), used_things) || return
    send("branch", "x", branch)
    code, answer = send("set", "x", "main.gl"; input = text)
    if code == 0
        branches["x"] = number
        taken = take_program!(programs, history, branches, folder, "x", answer)
        states = history.programs[taken].states
        counts[:returned] += haskey(states, thing) && isequal(states[thing][1:2], (old_text, sides))
        delete!(branches, "x")
    end
    send("delete-branch", "x")
end

"Read the program that a command gave a branch, and return its number."
function take_program!(programs, history, branches, folder, branch, answer)
    read_new_programs!(programs, history, folder)
    return branches[branch] = parse(Int, match(r"^\{\"program\": (?:\d+, \"merged\": \{\"program\": )?(\d+)", answer)[1])
end

"One to three things that a small merge can name: definitions, functions, structs and groups of the source, and seldom one that only the target has."
function choose_things(random, source, target)
    things = sort!(collect(keys(rand(random) < 0.1 ? target.contents : source.contents)))
    return isempty(things) ? things : unique(rand(random, things, rand(random, 1:3)))
end

"""
Merge a branch into another one, and check the program. `named` are the things that a small merge names. When the merge has conflicts, an agent sometimes decides
them. Return whether the target has the merged program.
"""
function merge_and_check!(counts, random, programs, history, branches, folder, send, source, target, named, options; can_decide = true)
    from, into = branches[source], branches[target]
    is_small = named !== nothing || !isempty(options)
    references = named === nothing ? String[] : map(named) do thing
        side = haskey(programs[from].checked.program.contents, thing) ? from : into
        return show_reference(programs[side].checked, thing)
    end
    words = [isempty(references) ? String[] : ["--only"; references]; options]
    command = "merge $source $from into $target $into $(join(words, ' '))"
    code, answer = send("merge", source, target, words...)
    is_decided = false
    if contains(answer, "\"conflicts\": ")
        counts[:conflicts] += 1
        counts[:field_conflicts] += contains(answer, "\"part\": \"struct\"")
        can_decide && rand(random) < 0.7 || return false
        conflicts = [(; slot = found["slot"], part = found["part"], source = found["from"], target = found["into"]) for found in first(read_json_value(answer))["conflicts"]]
        resolutions, _ = choose_resolutions(random, conflicts)
        code, answer = send("merge", source, target, resolutions.removed..., words..., "-"; input = resolutions.text)
        if code != 0 || contains(answer, "\"conflicts\": ")
            counts[:unclear] += 1
            return false
        end
        is_decided = true
        counts[:decisions] += 1
    elseif code != 0
        # A new name can give two methods the same types. A function that only the target has can come from no start of the merge. And a type without a definition has no
        # number, so no command can name one of two methods such as `isless(C, C)`.
        contains(answer, r"has another method| has no |more than one thing has the name") || error("$command gives $answer")
        counts[:same_types] += 1
        return false
    end
    number = take_program!(programs, history, branches, folder, target, answer)
    if !is_small && from in find_graph_ancestors(programs, into, :all) || !is_small && into in find_graph_ancestors(programs, from, :all)
        expected = from in find_graph_ancestors(programs, into, :all) ? into : from
        number == expected || error("$command gives the program $number, and not $expected")
        return true
    elseif number == into
        is_small || error("$command gives the old program")
        counts[:unchanged] += 1
        return true
    end
    try
        check_program!(programs, from, into, number, named, is_small; is_decided, is_replaced = "--replace" in options, is_used = "--with-used" in options)
    catch
        println("$command gives the program $number:\n$answer")
        rethrow()
    end
    return true
end

"Check the parts and the origins of the program of a merge."
function check_program!(programs, from, into, number, named, is_small; is_decided, options...)
    source, target, merged = (programs[side].checked.program for side in (from, into, number))
    texts = [[content.text for content in values(merged.contents)]; [text for text in (get_part(merged, thing, part) for thing in keys(merged.contents), part in SIDE_PARTS) if text !== nothing]]
    nameless = setdiff((used.match for text in texts for used in eachmatch(r"~\w+", text)), keys(merged.names))
    isempty(nameless) || error("the program $number uses the things $(collect(nameless)), which have no name")
    origins = programs[number].origins
    noted = Set(String(name) for (origin, name) in origins if origin == from && name != :all)
    (into, :all) in origins && ((from, :all) in origins) == !is_small && length(origins) == length(noted) + 2 - is_small ||
        error("the program $number has the wrong origins $origins")
    if is_small
        # A name means a definition of the source first, so the name of a definition of the target can bring a method of the source with the same types.
        is_noted(thing) = thing in noted || !haskey(source.contents, thing)
        named === nothing || all(is_noted, named) || error("the program $number has no origin for $(filter(!is_noted, named))")
        # The text of a decision can make a new thing.
        is_new(thing) = is_decided && !any(program -> haskey(program.contents, thing) || haskey(program.names, thing), (source, target))
        check_other_things(source, target, merged, union(noted, filter(is_new, list_things(merged))))
    end
    things_by_starts = Dict{Vector{Int},Vector{String}}()
    for thing in (is_small ? noted : list_things(source, target, merged))
        push!(get!(() -> String[], things_by_starts, find_thing_starts(programs, from, into, Symbol(thing))), thing)
    end
    for (starts, things) in things_by_starts
        check_merged_parts([programs[start].checked.program for start in starts], source, target, merged; things, is_decided, options...)
    end
end

"The part of each thing that a slot of an answer can mean, by the number of the thing. A slot has a small number only when it needs one."
function find_slot_parts(checked, slot, part)
    normalize(name) = sort_union_members(Dict{String,String}(), replace(name, r"[₀-₉]+| " => ""))
    things = filter(thing -> normalize(show_reference(checked, thing)) == normalize(slot), collect(keys(checked.program.contents)))
    return [thing => get_part(checked.program, thing, part) for thing in things if get_part(checked.program, thing, part) !== nothing]
end

"Whether a part of a definition says the same in two programs, except that a name can be open in one of them."
function have_same_text(checked, other, slot, part)
    sides = [[sort_union_members(side.program.names, version isa String ? version : version.text) for (_, version) in find_slot_parts(side, slot, part)] for side in (checked, other)]
    show_name(side, name) = (number = match(r"~\w+", name); number === nothing ? lstrip(name, '.') : get(side.program.names, number.match, ""))
    has_same_names(from, into) = all(((name, other_name),) -> name == other_name || show_name(checked, name) == show_name(other, other_name), zip(find_content_names(from), find_content_names(into)))
    return any(is_same_but_open(from, into) && has_same_names(from, into) for from in sides[1], into in sides[2])
end

"""
Whether the target changed a part only in names that are open in one of the two versions. A merge takes this for an edit when the thing has another name now, because no
program says which name it had then, and also when a name became open.
"""
function has_only_open_edits(programs, from, into, slot, part)
    return any(find_slot_parts(programs[into].checked, slot, part)) do (thing, version)
        all(start -> is_same_but_open(get_part(programs[start].checked.program, thing, part), version), find_thing_starts(programs, from, into, Symbol(thing)))
    end
end

"""
Check that small merges without a conflict and then a full merge give the same program as one full merge. The two merges can also have the same conflicts.
"""
function check_order!(counts, random, programs, history, branches, folder, send, source, target)
    for branch in ("x", "y")
        send("branch", branch, target)
        branches[branch] = branches[target]
    end
    for _ in 1:rand(random, 1:3)
        named = choose_things(random, programs[branches[source]].checked.program, programs[branches[source]].checked.program)
        isempty(named) || merge_and_check!(counts, random, programs, history, branches, folder, send, source, "x", named, String[]; can_decide = false)
    end
    results = [merge_and_check!(counts, random, programs, history, branches, folder, send, source, branch, nothing, String[]; can_decide = false) for branch in ("x", "y")]
    if !allequal(results)
        branch = first(results) ? "y" : "x"
        conflicts = first(read_json_value(last(send("merge", source, branch))))["conflicts"]
        sides = [programs[branches[name]].checked for name in (source, branch)]
        find_part(conflict) = findfirst(==(conflict["part"]), ("name", "place", "content", "number", "requires", "provides", "declares", "keeps", "struct"))
        # An open name can get a thing of the source with a small merge, and another one in the source. Then only a later merge asks which one the use means.
        is_about_names(conflict) = conflict["from"] !== nothing && conflict["into"] !== nothing && hide_names(conflict["from"]) == hide_names(conflict["into"]) ||
                                   has_only_open_edits(programs, branches[source], branches[branch], conflict["slot"], find_part(conflict))
        # An open name in the head of a definition of the target can get its thing with a small merge, as the `B` of `maintains(B, x -> x.b == x)`. This definition and another one of the
        # source then have one slot, and a later merge asks which one holds. A full merge can leave the name open, and both definitions stay. The definition with the open name can also
        # come from the source: when the source gave the struct `B` the name `C`, its `h(x::B)` is about no struct, and a small merge brings it to a target where `B` is still this struct.
        # All parts of the conflict come from this one definition. A type can have two names in the two programs, so the slots are compared by their things.
        function has_new_slot(conflict)
            source_things = first.(find_slot_parts(sides[1], conflict["slot"], PART_CONTENT))
            slots = [Giulia.get_thing_slot(sides[1].program, thing) for thing in source_things]
            return any(setdiff(keys(sides[2].program.contents), source_things)) do thing
                version = get_part(sides[2].program, thing, PART_CONTENT)
                is_open_there(old) = old !== nothing && get_hash(old) != get_hash(version) && is_same_but_open(old, version)
                return Giulia.get_thing_slot(sides[2].program, thing) in slots &&
                       any(program -> is_open_there(get_part(program, thing, PART_CONTENT)), (programs[branches[target]].checked.program, sides[1].program))
            end
        end
        # A name can be open in one version of a text only: in that of one side, or in that of the target and not in the one before it. After a small merge brought its thing,
        # the two versions are the same.
        is_answered(conflict) = have_same_text(sides..., conflict["slot"], find_part(conflict)) ||
                                has_only_open_edits(programs, branches[source], branches[branch], conflict["slot"], find_part(conflict))
        all(first(results) ? is_answered : conflict -> is_about_names(conflict) || has_new_slot(conflict), conflicts) || error("only one of the two ways to merge $source into $target has a conflict: $results")
    end
    first_program, second_program = (programs[branches[branch]].checked.program for branch in ("x", "y"))
    if all(results)
        for thing in list_things(first_program, second_program), part in (PART_PLACE, PART_CONTENT, PART_REQUIRES, PART_PROVIDES, PART_DECLARES, PART_KEEPS)
            versions = [get_part(program, thing, part) for program in (first_program, second_program)]
            part == PART_PLACE && !all(program -> haskey(program.contents, thing), (first_program, second_program)) && continue
            is_same_but_open(versions...) ||
                error("two ways to merge $source into $target give other versions of the part $part of $thing: $(describe_versions(["small" => versions[1], "full" => versions[2]]))")
        end
    end
    for branch in ("x", "y")
        send("delete-branch", branch)
        delete!(branches, branch)
    end
end
