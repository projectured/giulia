# The random comparison of the merge: three branches of one program get random edits, requests from older programs, and merges. After each step, a second
# description of the rules says which versions each part can have. It compares texts and does not know how the compiler merges.

using Giulia: PART_CONTENT, PART_DECLARES, PART_KEEPS, PART_NAME, PART_PLACE, PART_PROVIDES, PART_REQUIRES, PART_SHORT_NUMBER, SIDE_PARTS, get_version, merge_edit, merge_programs

load_helpers("NamedProgram", "BinderComparison")

get_part(program, thing, part) = part == PART_CONTENT ? get(program.contents, thing, nothing) : get_version(program, thing, part)
describe_versions(versions) = join(("\n$name: $(version isa Giulia.Content ? version.text : repr(version))" for (name, version) in versions))
get_hash(version) = version isa Giulia.Content ? version.hash : version
is_method(content) = content !== nothing && content.definition isa FunctionDefinition
is_side_part(part) = part in SIDE_PARTS

hide_names(text::AbstractString) = replace(text, r"var\"[~#]\w+\"|[A-Za-z_]\w*" => "_", r"\s" => "")
hide_names(content) = hide_names(content.text)

"""
Whether a version is another one where open names got things, and each thing has this name in the program. A version is a content, or the text of a name, of a
place or of conditions.
"""
function is_version(program, version, old)
    get_hash(version) == get_hash(old) && return true
    version isa Giulia.Content && old isa Giulia.Content || version isa String && old isa String || return false
    text, old_text = (sort_union_members(program.names, value isa String ? value : value.text) for value in (version, old))
    names, old_names = find_content_names(text), find_content_names(old_text)
    length(names) == length(old_names) && hide_names(text) == hide_names(old_text) || return false
    return all(zip(names, old_names)) do (name, old_name)
        name == old_name || !contains(old_name, '~') && contains(name, '~') && get(program.names, match(r"~\w+", name).match, nothing) == lstrip(old_name, '.')
    end
end

"""
Two texts in which each union has the members first that both texts have, and then the open names of one text stand where the other one has things. A union keeps its
members in the order of their texts, so a name that gets its thing can move in it.
"""
function align_union_members(text, other)
    sides = [[strip.(split(found[1], ',')) for found in eachmatch(r"Union\{([^{}]*)\}", value)] for value in (text, other)]
    allequal(length.(sides)) || return text, other
    function align(value, members, other_members, is_open_first)
        place = 0
        return replace(value, r"Union\{[^{}]*\}" => _ -> begin
            place += 1
            single = sort(setdiff(members[place], other_members[place]); by = member -> contains(member, '~') == is_open_first)
            return "Union{$(join([sort(intersect(members[place], other_members[place])); single], ','))}"
        end)
    end
    return align(text, sides[1], sides[2], true), align(other, sides[2], sides[1], false)
end

"""
Whether two versions differ only in names that are open in one of them. An open name gets its thing when there is exactly one with this name, and this can be so only
after the first of two merges.
"""
function is_same_but_open(version, other)
    get_hash(version) == get_hash(other) && return true
    version isa Giulia.Content && other isa Giulia.Content || version isa String && other isa String || return false
    texts = align_union_members((value isa String ? value : value.text for value in (version, other))...)
    names = find_content_names.(texts)
    return allequal(hide_names.(texts)) && allequal(length.(names)) && all(((name, other_name),) -> name == other_name || contains(name, '~') != contains(other_name, '~'), zip(names...))
end

"""
The types of the arguments of a method in a text, also a union with its members, the types in the braces of its name, and its type parameters with their limits. The
condition of a struct has the struct, and a `precompile` its function and its list. A struct and a constant have none.
"""
function get_head(text)
    condition = match(r"^maintains\((\S+), "m, text)
    condition === nothing || return [condition[1]]
    list = match(r"^precompile\((.*)\)$"m, text)
    list === nothing || return [list[1]]
    line = match(r"^function .*"m, text)
    line === nothing && return []
    braces = match(r"^function [^\s({]*(\{[^(]*\})?\(", line.match)
    return push!([match[1] for match in eachmatch(r"::((?:[^,(){}]|\{[^{}]*\})*)", line.match)], something(braces === nothing ? nothing : braces[1], ""),
                 match(r"(?: where .*)?$", line.match).match)
end

"Whether something in a program needs a function or a group."
has_members(program, thing) = any(content -> is_method(content) && content.definition.name == thing, values(program.contents)) ||
                              any(place -> startswith(place, thing), values(program.places))

"Whether a program has another method with the types of this one, or with the content that this one has in the program `merged`."
has_twin(program, thing, content, merged = program) = is_method(content) && any(program.contents) do (other, other_content)
    other != thing && is_method(other_content) && (get_slot(other_content.definition) == get_slot(content.definition) ||
                                                   is_version(merged, content, other_content) || is_version(merged, other_content, content))
end

"Whether the merged program has the definition of a thing under another number, because an open name got its thing and gave two equal methods of one side the same types."
has_equal_method(merged, program, thing) = is_method(get_part(program, thing, PART_CONTENT)) && any(keys(merged.contents)) do other
    other != thing && all(part -> is_version(merged, get_part(merged, other, part), get_part(program, thing, part)), (PART_CONTENT, SIDE_PARTS...))
end

"""
Whether two contents say the same with names in the place of numbers. A text that an agent sends back says only the names. `program` is the merged one, and a thing of the old
content can have two names: the one in `old_program`, and the one in `program`. An agent reads the new name of a field that the other side renamed. When the other side has
the field in another struct, the merge gives this struct a new field with the old name.
"""
function has_same_names(program, content, old_program, old)
    list_names(name, programs...) = (number = match(r"~\w+", name); number === nothing ? [lstrip(name, '.')] : [get(program.names, number.match, "") for program in programs])
    # Another name of a thing would give the members of a union another order, so both texts take the names of the first program.
    text, old_text = sort_union_members(program.names, content.text), sort_union_members(merge(old_program.names, program.names), old.text)
    return hide_names(text) == hide_names(old_text) && all(zip(find_content_names(text), find_content_names(old_text))) do (name, old_name)
        name == old_name || only(list_names(name, program)) in list_names(old_name, old_program, program)
    end
end

"Whether two structs differ only in the numbers of their fields. Each new field has the name of the old one."
has_separate_fields(program, content, old_program, old) =
    all(side -> side !== nothing && side.definition isa StructDefinition, (content, old)) && has_same_names(program, content, old_program, old)

"The things that some programs have, or that a definition of them names."
list_things(programs...) = union((keys(table) for program in programs for table in (program.contents, program.names))...)

"""
Stop when a part of a merged program has a version that the rules do not allow. With `is_decided`, an agent chose one of the two versions of each conflict. With
`is_replaced`, the version of the source always holds too, and with `is_used`, it holds for a thing that the target deleted. `things` are those that get a check.
"""
function check_merged_parts(bases, source, target, merged; is_decided = false, is_replaced = false, is_used = false,
                            things = list_things(source, target, merged))
    for thing in things, part in (PART_NAME, PART_PLACE, PART_CONTENT, PART_REQUIRES, PART_PROVIDES, PART_DECLARES, PART_KEEPS)
        old = [get_part(base, thing, part) for base in bases]
        from, into, new = (get_part(program, thing, part) for program in (source, target, merged))
        # A thing that the merge deleted has no conditions.
        is_side_part(part) && !haskey(merged.contents, thing) && (new === nothing ? continue : error("the deleted thing $thing has the side part $new"))
        # The name of a thing that nothing uses is nowhere. A name or a place that a side does not have is no edit of it.
        part in (PART_NAME, PART_PLACE) && (new === nothing || !haskey(merged.contents, thing)) && continue
        # A side without the thing did not change its conditions. No conditions are a version too.
        # Also the name of a thing that a side only uses is no edit, when no program before it has a name for the thing.
        has_left_name(program) = part == PART_NAME && all(isnothing, old) && !Giulia.has_thing(program, thing)
        is_changed(program, version) = is_side_part(part) ? haskey(program.contents, thing) : part == PART_CONTENT || version !== nothing && !has_left_name(program)
        has_edit(program, version) = is_changed(program, version) && any(base -> !is_version(program, version, base), old)
        has_source_edit, has_target_edit = has_edit(source, from), has_edit(target, into)
        # Two methods with the same types. The number of the one of the target stays. The edit of each side is there, perhaps under the number of the other method.
        if part == PART_CONTENT && (has_twin(target, thing, from, merged) || from === nothing && has_twin(source, thing, into, merged) && is_version(merged, new, into))
            is_decided || is_replaced || is_used || foreach(((version, has_side_edit),) -> check_kept_method(merged, thing, version, has_side_edit), ((from, has_source_edit), (into, has_target_edit)))
            continue
        end
        part == PART_CONTENT && new === nothing && any(program -> has_equal_method(merged, program, thing), (source, target)) && continue
        # An agent can also choose a version with other types, and then the method has another number. But each method comes from one of the two sides.
        if is_decided && any(program -> is_method(get_part(program, thing, PART_CONTENT)), (source, target, merged))
            part == PART_CONTENT && new !== nothing && !any(program -> any(content -> has_same_names(merged, new, program, content), values(program.contents)), (source, target)) &&
                error("no side has the method $thing: $(new.text)")
            continue
        end
        # A function that an agent removes can come back with one of its methods.
        is_decided && part == PART_PLACE && continue
        # An agent gave the struct of the source a field of its own, because another struct of the target has the old one.
        is_decided && part == PART_CONTENT && has_separate_fields(merged, new, source, from) && continue
        is_owner = part == PART_CONTENT && any(content -> content !== nothing && content.definition === nothing, (from, into))
        # One side deleted the line of a function, and the other one gave it another set: a conflict.
        has_new_set(program) = any(base -> !is_version(program, get_part(program, thing, PART_KEEPS), get_part(base, thing, PART_KEEPS)), bases)
        is_line_conflict = is_owner && !(nothing in old) && (from === nothing) != (into === nothing) && has_new_set(from === nothing ? target : source)
        # An open name got its thing on each side, and the two things are not the same: a conflict, in a body, in a condition and in each other definition.
        has_two_things = (is_side_part(part) || part == PART_CONTENT && !is_owner) && from !== nothing && into !== nothing && !is_same_but_open(from, into)
        allowed = is_line_conflict ? (is_decided ? [from, into] : []) :
                  has_source_edit && has_target_edit ? (get_hash(from) == get_hash(into) ? [from] : is_decided ? [from, into] : part == PART_PLACE || is_owner ? [into] : []) :
                  has_source_edit ? [from] : has_target_edit ? [into] : has_two_things ? (is_decided ? [from, into] : []) : [from, into, old...]
        # A function, a type and a group stay while something is in them.
        is_type = part == PART_CONTENT && any(content -> content !== nothing && content.definition isa Union{StructDefinition,Giulia.AbstractTypeDefinition}, (from, into))
        (is_owner || is_type) && has_members(merged, thing) && (allowed = filter(!isnothing, [from, into]))
        # The version of the source comes, and a name in it stays open when its thing does not come.
        takes_source = is_replaced || is_used && !haskey(target.contents, thing)
        any(version -> is_version(merged, new, version), allowed) || takes_source && (is_version(merged, new, from) || is_version(source, from, new)) ||
            error("a wrong version of the part $part of $thing: $(describe_versions([("old" => version for version in old)..., "from" => from, "into" => into, "merged" => new]))")
    end
end

"Stop when the merged program has the edit of a method under no number. No conflict named it, so nobody would know that it went away."
function check_kept_method(merged, thing, version, has_edit)
    !has_edit || version === nothing || any(content -> is_method(content) && is_version(merged, content, version), values(merged.contents)) ||
        error("an edit of the method $thing went away, and no conflict names it: $(version.text)")
end

"""
Stop when a request from an older program holds and does not give what the same edit gives as a branch of its own with a merge. A request refuses more than a merge, so only a request
that holds must agree with it.
"""
function check_request_as_merge(merged, other)
    merged === nothing && return
    other === nothing && error("the request holds, and the merge of the same edit has conflicts")
    for thing in list_things(merged.program, other.program), part in (PART_NAME, PART_PLACE, PART_CONTENT, PART_REQUIRES, PART_PROVIDES, PART_DECLARES, PART_KEEPS)
        version, other_version = get_part(merged.program, thing, part), get_part(other.program, thing, part)
        get_hash(version) == get_hash(other_version) || error("the request and the merge give two versions of the part $part of $thing: $(describe_versions(["request" => version, "merge" => other_version]))")
    end
end

"Stop when a part that a request changed has another version in the merged program. `edited` is the program of the request, with its edit."
function check_request(old, edited, target, merged)
    for (; thing, part) in edited.changes
        version, new = get_part(edited.program, thing, part), get_part(merged, thing, part)
        is_version(merged, new, version) && continue
        # A deleted thing has no place, and it has a name only while something uses it.
        part in (PART_NAME, PART_PLACE, PART_SHORT_NUMBER) && version === nothing && continue
        # The target has the thing already, or another thing has the short number there, so the new thing got another one.
        part == PART_SHORT_NUMBER && (haskey(target.short_numbers, thing) || version in values(target.short_numbers)) && continue
        # An open name that got its thing is no edit.
        (part == PART_CONTENT || is_side_part(part)) && is_version(edited.program, version, get_part(old, thing, part)) && continue
        # Another agent wrote an equal method, or the group without a comment is there already.
        part == PART_CONTENT && has_twin(target, thing, version) && any(content -> content.text == version.text, values(merged.contents)) && continue
        is_method(get_part(edited.program, thing, PART_CONTENT)) && has_twin(target, thing, get_part(edited.program, thing, PART_CONTENT)) && continue
        version isa Giulia.Content && version.text == "# $thing" && haskey(target.contents, thing) && continue
        error("a part of a request does not hold: $thing, part $part: $(describe_versions(["request" => version, "merged" => new]))")
    end
end

"""
What an agent decides about some conflicts: one of the two texts of each one holds. The conflicts of the parts of one method show the same two definitions, so
the agent chooses one side for each slot. A method with other types is another one. Return also the texts.
"""
function choose_resolutions(random, conflicts)
    sides = Dict(slot => rand(random, (:source, :target)) for slot in unique(conflict.slot for conflict in conflicts))
    chosen = [conflict => getfield(conflict, sides[conflict.slot]) for conflict in conflicts]
    texts = unique(String[text for (_, text) in chosen if text !== nothing])
    removed = String[conflict.slot for (conflict, text) in chosen if text === nothing || text === conflict.source && conflict.target !== nothing && get_head(text) != get_head(conflict.target)]
    return Resolutions(join(texts, "\n"), removed), texts
end

"The numbers of the programs that a program was made from, each with the numbers it was made from."
function find_number_ancestors(origins, number)
    ancestors, waiting = Dict{Int,Vector{Int}}(), [number]
    while !isempty(waiting)
        program = pop!(waiting)
        haskey(ancestors, program) && continue
        ancestors[program] = origins[program]
        append!(waiting, origins[program])
    end
    return ancestors
end

"""
Edits for two branches whose merge has to compare the types of two methods, or `nothing`: one edit before the second branch starts, then the edits of the source, and those of the target. They use the
name of a struct that the program does not have.

- `:twins`: both branches change a method for a struct. The source also gets a second method, for the open name, and the target gives the struct this name. So the two methods of the source get the same
  types.
- `:same_names`: a method has the open name as its type. Each branch gets a struct of its own with this name, and changes the method. So the method has other types in each branch.
"""
function make_branch_edits(random, kind, checked)
    open_names = [name for name in [RANDOM_NAMES["struct"]; "D"; "E"; "F"] if isempty(get_live_things(checked.program, name))]
    structs = show_names(checked, sort!([thing for (thing, content) in checked.program.contents if content.definition isa StructDefinition]))
    (isempty(open_names) || kind == :twins && isempty(structs)) && return nothing
    open_name, name = rand(random, open_names), rand(random, RANDOM_NAMES["function"])
    make_method(type) = "function $name(value::$type)\n    return $(rand(random, 0:9))\nend\n"
    if kind == :twins
        type = rand(random, structs)
        return (["set"], make_method(type)), [(["set"], make_method(type) * make_method(open_name))], [(["rename", type, open_name], ""), (["set"], make_method(open_name))]
    end
    make_struct() = "struct $open_name\n    $(rand(random, RANDOM_NAMES["field"]))::Int\nend\n"
    return (["set"], make_method(open_name)), [(["set"], make_struct() * make_method(open_name))], [(["set"], make_struct() * make_method(open_name))]
end

"""
Make random edits, requests and merges in three branches. Stop at the first fault. Return how often each kind of step came.
"""
function compare_merges(random, step_count)
    counts = Dict(name => 0 for name in (:edits, :refused, :requests, :stopped_requests, :merges, :conflicts, :field_conflicts, :decisions, :unclear, :twins, :same_names, :same_types))
    programs, origins, branches = [make_checked_program(Giulia.EMPTY_PROGRAM.program)], Dict(1 => Int[]), [1, 1, 1]
    function try_edit(checked, arguments, input)
        try
            return edit_program(Giulia.make_edit(arguments[1], arguments[2:end], input), checked, rand(random, UInt64))
        catch exception
            exception isa Union{EditException,ReadException} || rethrow()
            counts[:refused] += 1
            return nothing
        end
    end
    function add_program!(branch, edited, numbers...)
        checked = make_checked_program(edited.program, programs[first(numbers)])
        check_edited_program(checked)
        push!(programs, checked)
        branches[branch] = length(programs)
        origins[length(programs)] = collect(Int, numbers)
    end
    "Merge, or return the conflicts."
    function try_merge(merge)
        try
            return merge(), []
        catch exception
            exception isa MergeException || rethrow()
            return nothing, exception.conflicts
        end
    end
    next_merge = nothing
    for _ in 1:step_count
        branch, choice = rand(random, 1:3), rand(random)
        source_branch = rand(random, setdiff(1:3, branch))
        if next_merge !== nothing
            (source_branch, branch), choice, next_merge = next_merge, 1.0, nothing
        end
        number = branches[branch]
        target, ancestors = programs[number], find_number_ancestors(origins, number)
        if choice < 1 && rand(random) < 0.02
            kind = rand(random, (:twins, :same_names))
            edits = make_branch_edits(random, kind, programs[branches[source_branch]])
            edits === nothing && continue
            common_edit, source_edits, target_edits = edits
            edited = try_edit(programs[branches[source_branch]], common_edit...)
            edited === nothing && continue
            add_program!(source_branch, edited, branches[source_branch])
            # The other branch starts again from this program, and the next step merges the two branches.
            branches[branch] = branches[source_branch]
            next_merge = source_branch, branch
            for (place, edits) in ((source_branch, source_edits), (branch, target_edits)), edit in edits
                edited = try_edit(programs[branches[place]], edit...)
                edited === nothing || add_program!(place, edited, branches[place])
            end
            counts[kind] += 1
        elseif choice < 0.4
            edited = try_edit(target, choose_random_edit(random, target)...)
            edited === nothing || (add_program!(branch, edited, number); counts[:edits] += 1)
        elseif choice < 0.7
            # A request from one of the last programs of the branch.
            old_number = rand(random, last(sort!(collect(keys(ancestors))), 8))
            edited = try_edit(programs[old_number], choose_random_edit(random, programs[old_number])...)
            edited === nothing && continue
            old = programs[old_number].program
            merged, conflicts = try
                try_merge(() -> merge_edit(old, edited, target, number, rand(random, UInt64)))
            catch exception
                # A new name can give two methods of the branch the same types. Then the request is refused too.
                exception isa EditException && contains(exception.message, r"is not empty now|has another method") || rethrow()
                nothing, [exception]
            end
            # The same edit as a branch of its own, and then a merge.
            seed = rand(random, UInt64)
            as_merge, _ = try
                try_merge(() -> merge_programs([old], edited.program, target, number; seed))
            catch exception
                exception isa EditException && contains(exception.message, r"is not empty now|has another method") || rethrow()
                nothing, []
            end
            check_request_as_merge(merged, as_merge)
            if merged === nothing
                old_number == number && error("a request from the newest program has a conflict: $conflicts")
                counts[:stopped_requests] += 1
                continue
            end
            check_request(old, edited, target.program, merged.program)
            check_merged_parts([old], edited.program, target.program, merged.program)
            add_program!(branch, merged, number)
            counts[:requests] += 1
        else
            source_number = branches[source_branch]
            source, source_ancestors = programs[source_number].program, find_number_ancestors(origins, source_number)
            haskey(ancestors, source_number) && continue
            if haskey(source_ancestors, number)
                branches[branch] = source_number
                continue
            end
            bases = [programs[base].program for base in Giulia.find_bases(source_ancestors, ancestors)]
            merge(; options...) = merge_programs(bases, source, target, number; seed = rand(random, UInt64), options...)
            merged, conflicts = try
                try_merge(merge)
            catch exception
                # A new name in one branch can give two methods of the other one the same types.
                exception isa EditException && contains(exception.message, "has another method") || rethrow()
                counts[:same_types] += 1
                continue
            end
            if merged === nothing
                counts[:conflicts] += 1
                counts[:field_conflicts] += any(conflict -> conflict.part == Compiler.CONFLICT_STRUCT, conflicts)
                if any(conflict -> conflict.part == PART_NAME, conflicts)
                    # An agent gives each thing one name in both branches, and merges again later.
                    for (thing, name) in target.program.names
                        get(source.names, thing, name) == name && continue
                        # A branch that deleted the thing can not rename it.
                        is_renamed = false
                        for (renamed_branch, new_name) in ((source_branch, name), (branch, source.names[thing]))
                            renamed = is_renamed ? nothing : try_edit(programs[branches[renamed_branch]], ["rename", thing, new_name], "")
                            renamed === nothing && continue
                            add_program!(renamed_branch, renamed, branches[renamed_branch])
                            is_renamed = true
                        end
                    end
                    continue
                end
                resolutions, texts = choose_resolutions(random, conflicts)
                merged = try
                    merge(; resolutions)
                catch exception
                    exception isa MergeException && error("the decision $(resolutions.removed)\n$(resolutions.text)\nleaves conflicts of $(conflicts):\n$(exception.conflicts)")
                    # One slot can have two conflicts, when the source has another method under the number of the one of the target.
                    has_two_texts = exception isa ReadException && all(error -> contains(error.message, "two times"), exception.errors)
                    # A name keeps its kind in an edit, so a decision puts no constant in the place of a struct, and it gives a constant no method.
                    # A decision can delete a group and keep a definition that the source has in it.
                    is_full_group = exception isa EditException && any(name -> exception.message == "the group $name is not empty", resolutions.removed)
                    exception isa EditException && contains(exception.message, r"more than one thing|and the command removes it|has another method|, and the text has a") ||
                        is_name_unclear(exception, texts) || has_two_texts || is_full_group || rethrow()
                    counts[:unclear] += 1
                    continue
                end
                counts[:decisions] += 1
                after = make_checked_program(merged.program, target)
                hide_form(text) = replace(text, r"[₀-₉]+|\s" => "")
                shown = Dict(thing => hide_form(Giulia.show_text(after, thing)) for thing in keys(merged.program.contents))
                # A side can have a method in another group than its struct. The text of the struct then does not have the method.
                bare = copy(shown)
                foreach(((method, owner),) -> bare[owner] = replace(bare[owner], shown[method] => ""; count = 1), find_inner_methods(merged.program))
                all(text -> hide_form(text) in values(shown) || hide_form(text) in values(bare), texts) || error("the program does not have the texts of the decision: $texts")
            end
            check_merged_parts(bases, source, target.program, merged.program; is_decided = !isempty(conflicts))
            add_program!(branch, merged, number, source_number)
            counts[:merges] += 1
        end
    end
    return counts
end
