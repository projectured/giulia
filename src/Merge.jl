# Brings the edits of one branch into another one. A merge compares each part of each thing.

"""
A part of a thing that both branches changed, with the version of each, or `nothing` where it went away. The text of a content is as an
agent reads it in the branch.
"""
struct MergeConflict
    slot::String
    part::Int
    source::Union{String,Nothing}
    target::Union{String,Nothing}
end

struct MergeException <: Exception
    conflicts::Vector{MergeConflict}
end

Base.showerror(io::IO, exception::MergeException) =
    print(io, "MergeException: both branches changed ", join((conflict.slot for conflict in exception.conflicts), ", "))

"What an agent says about the conflicts of a merge: a text with the definitions that hold, and the things that go away."
struct Resolutions
    text::String
    removed::Vector{String}
end

Resolutions() = Resolutions("", [])
Base.isempty(resolutions::Resolutions) = isempty(resolutions.text) && isempty(resolutions.removed)

"""
Bring the edits of the branch `source` into the branch `target`. Return the number of the program
of `target`. A server uses the programs that it has in memory, and not this function.

When only one branch changed a part, its version holds. When both changed it, `resolutions` decides.
Without this, the merge throws a `MergeException` and changes nothing.
"""
function merge_branch!(store::Store, source::String, target::String; resolutions::Resolutions = Resolutions())
    source_number, target_number = get_program_number(store, source), get_program_number(store, target)
    bases = find_merge_bases(store, source_number, target_number, isempty(resolutions))
    bases === nothing && return target_number
    bases == [target_number] && return (change_store!(() -> move_branch!(store, target, source_number), store); source_number)
    get_checked(number) = make_checked_program(get_program(store, number))
    edited = merge_programs([get_program(store, number) for number in bases], get_checked(source_number), get_checked(target_number), resolutions)
    return put_program!(store, target, [target_number, source_number], edited)::Int
end

"""
The programs that two others were made from, for a merge of the first one into the second one. It is `nothing` when the second one has all edits already. When
it is only the second one, the first one is the result of the merge, unless there are resolutions.
"""
function find_merge_bases(store::Store, source_number::Int, target_number::Int, can_move::Bool)
    source_ancestors, target_ancestors = find_ancestors(store, source_number), find_ancestors(store, target_number)
    haskey(target_ancestors, source_number) && return nothing
    haskey(source_ancestors, target_number) && can_move && return [target_number]
    return find_bases(source_ancestors, target_ancestors)
end

"The programs that a program was made from, and the program: each number with the numbers it was made from."
function find_ancestors(store::Store, number::Int)
    rows = run_query!(store.database, """
        WITH RECURSIVE ancestors(number) AS (
            SELECT ? UNION SELECT origins.origin FROM ancestors JOIN origins ON origins.program = ancestors.number)
        SELECT ancestors.number, origins.origin FROM ancestors LEFT JOIN origins ON origins.program = ancestors.number""", number)
    ancestors = Dict{Int,Vector{Int}}()
    for (ancestor, origin) in rows
        origins = get!(() -> Int[], ancestors, ancestor)
        origin === nothing || push!(origins, origin)
    end
    return ancestors
end

# The programs that both sides were made from, without those that another one of them was made from.
# After merges in both directions there can be more than one.
function find_bases(source_ancestors::Dict{Int,Vector{Int}}, target_ancestors::Dict{Int,Vector{Int}})
    shared = intersect(keys(source_ancestors), keys(target_ancestors))
    origins = Set{Int}()
    foreach(number -> union!(origins, source_ancestors[number]), shared)
    return sort!(collect(setdiff(shared, origins)))
end

# A part that both sides changed. Two methods of one function with the same types are a conflict too, and then the things are two.
struct PartConflict
    part::Int
    source_thing::String
    target_thing::String
end

"""
The program `target` with the edits that `source` has and `bases` do not have. `bases` are the last programs that both were made from.
"""
function merge_programs(bases::Vector{Program}, source::CheckedProgram, target::CheckedProgram, resolutions::Resolutions, seed::UInt64 = draw_seed())
    merged, conflicts = merge_parts(bases, source.program, target.program)
    descriptions = [describe_conflict(conflict, source, target) for conflict in conflicts]
    things = find_changed_things(target.program, merged)
    removed = String[]
    edited = edit_program(target, seed) do bound
        foreach(thing -> set_thing!(bound, merged, thing), things)
        for reference in resolutions.removed
            found = [conflict.target_thing for (conflict, description) in zip(conflicts, descriptions) if description.slot == reference]
            append!(removed, found)
            references = map(thing -> find_removed_thing(thing, merged, source.program, target.program), found)
            foreach(reference -> Compiler.delete_thing!(bound, reference), isempty(found) ? [reference] : references)
        end
        isempty(resolutions.text) || Compiler.set_text!(bound, remove_head(resolutions.text), "")
    end
    given = union!(Set(get_function(edited.program, thing) for thing in edited.given), edited.given, removed)
    open = [description for (conflict, description) in zip(conflicts, descriptions) if !(conflict.target_thing in given)]
    isempty(open) || throw(MergeException(sort!(open; by = conflict -> (conflict.slot, conflict.part))))
    return EditedProgram(edited.program, edited.changes, union!(given, things))
end

"The function of a method. Each other thing is its own one."
function get_function(program::Program, thing::String)
    content = get(program.contents, thing, nothing)
    return content !== nothing && content.definition isa FunctionDefinition ? get_thing(content.definition) : thing
end

"What goes away with a thing in a conflict. A function that one side deleted came back only for its method."
function find_removed_thing(thing::String, merged::Program, sides::Program...)
    owner = get_function(merged, thing)
    all(side -> haskey(side.contents, owner), sides) && return thing
    return any(other -> !(other in (owner, thing)) && get_function(merged, other) == owner, keys(merged.contents)) ? thing : owner
end

"The program after a merge of the parts, and the conflicts in it. A conflict leaves the version of the target, or the content that only one side still has."
function merge_parts(bases::Vector{Program}, source::Program, target::Program)
    changes, conflicts = PartChange[], PartConflict[]
    for change in find_changes(target, source)
        (; thing, part, version) = change
        is_unchanged(side_version) = all(base -> get_version(base, thing, part) == side_version, bases)
        target_version = get_version(target, thing, part)
        if is_unchanged(version)
            continue
        elseif is_unchanged(target_version)
            push!(changes, change)
        elseif part == PART_PLACE || version === target_version === nothing || part == PART_CONTENT && is_group(source, thing) && is_group(target, thing)
            continue
        elseif part == PART_NAME && (version === nothing || target_version === nothing)
            version === nothing || push!(changes, change)
        else
            push!(conflicts, PartConflict(part, thing, thing))
            target_version === nothing && push!(changes, change)
        end
    end
    get_content((; thing, version)) = get_hash(get(source.contents, thing, nothing)) == version ? source.contents[thing] : target.contents[thing]
    merged = apply_changes(get_content, target, changes)
    doubles = find_double_methods(changes, merged, source, target)
    append!(conflicts, filter(conflict -> source.contents[conflict.source_thing].hash != target.contents[conflict.target_thing].hash, doubles))
    filter!(change -> !any(conflict -> conflict.source_thing == change.thing, doubles), changes)
    return restore_parts(get_content, apply_changes(get_content, target, changes), source, target), conflicts
end

"""
Give the merged program what its things need: a name, a place, a group, and the function of a method. One side can delete what the
other one uses. A thing without a content has no place.
"""
function restore_parts(get_content::Function, merged::Program, sides::Program...)
    while true
        changes = Set(PartChange(thing, PART_PLACE, nothing) for thing in keys(merged.places) if !haskey(merged.contents, thing))
        restore(thing, part) = get_version(merged, thing, part) === nothing &&
                               push!(changes, PartChange(thing, part, something((get_version(side, thing, part) for side in sides)...)))
        for thing in keys(merged.contents)
            get_function(merged, thing) == thing ? restore(thing, PART_NAME) : restore(get_function(merged, thing), PART_CONTENT)
            is_group(merged, thing) && continue
            restore(thing, PART_PLACE)
            haskey(merged.places, thing) && restore(get_group(merged, thing), PART_CONTENT)
        end
        isempty(changes) && return merged
        merged = apply_changes(get_content, merged, collect(changes))
    end
end

is_group(program::Program, thing::String) = haskey(program.contents, thing) && is_group(program.contents[thing])

"The number of the group of a thing."
get_group(program::Program, thing::String) = String(first(eachsplit(program.places[thing], ' ')))

"The methods that came from the source and have the types of another method in the merged program."
function find_double_methods(changes::Vector{PartChange}, merged::Program, source::Program, target::Program)
    is_method(content) = content.definition isa FunctionDefinition
    new_things = [change.thing for change in changes if change.part == PART_CONTENT && change.version !== nothing && is_method(source.contents[change.thing])]
    get_new_slot(thing) = get_slot(source.contents[thing].definition)
    any(thing -> haskey(target.definitions, get_new_slot(thing)), new_things) || return PartConflict[]
    things = Dict(get_slot(content.definition) => thing for (thing, content) in merged.contents if is_method(content) && haskey(target.contents, thing) && target.contents[thing] === content)
    return [PartConflict(PART_CONTENT, thing, things[get_new_slot(thing)]) for thing in new_things if haskey(things, get_new_slot(thing))]
end

function describe_conflict(conflict::PartConflict, source::CheckedProgram, target::CheckedProgram)
    (; part, source_thing, target_thing) = conflict
    side, thing = haskey(target.program.contents, target_thing) ? (target, target_thing) : (source, source_thing)
    get_part(checked, thing) = part == PART_NAME ? get(checked.program.names, thing, nothing) : show_text(checked, thing)
    return MergeConflict(show_names(side, get_thing_slot(side.program, thing)), part, get_part(source, source_thing), get_part(target, target_thing))
end
