# Brings the edits of one program into another one. `compiler/Merge.gl` compares each part of each thing. This file finds the last
# common programs in the store, and gives the compiler the parts that differ.

"""
A part of a thing that both sides changed, with the version of each, or `nothing` where it went away. The texts are as an agent reads them in
the merged program. So each of them can come back as the decision of the agent.
"""
struct MergeConflict
    slot::String
    part::Int
    source::Union{String,Nothing}
    target::Union{String,Nothing}
end

"The target of a merge is the program with the number `program`."
struct MergeException <: Exception
    program::Int
    conflicts::Vector{MergeConflict}
end

Base.showerror(io::IO, exception::MergeException) =
    print(io, "MergeException: both sides changed ", join((conflict.slot for conflict in exception.conflicts), ", "))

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
Without this, the merge throws a `MergeException` and changes nothing. When one branch has all edits of the other one, there is
no conflict, and the merge refuses `resolutions`.
"""
function merge_branch!(store::Store, source::String, target::String; resolutions::Resolutions = Resolutions())
    source_number, target_number = get_program_number(store, source), get_program_number(store, target)
    bases = find_merge_bases(store, source_number, target_number, true)
    check_decisions(bases, target_number, source, target, resolutions)
    bases === nothing && return target_number
    bases == [target_number] && return (change_store!(() -> move_branch!(store, target, source_number), store); source_number)
    target_program = make_checked_program(get_program(store, target_number))
    edited = merge_programs([get_program(store, number) for number in bases], get_program(store, source_number), target_program, target_number; resolutions)
    return put_program!(store, target, [target_number, source_number], edited)::Int
end

"""
The programs that two others were made from, for a merge of the first one into the second one. It is `nothing` when the second one has all edits already. When
it is only the second one and `can_move` is true, the first one is the result of the merge. Two programs from two git repositories were made from no
common one, and then it is the program 0, which is empty.
"""
function find_merge_bases(store::Store, source_number::Int, target_number::Int, can_move::Bool)
    source_ancestors, target_ancestors = find_ancestors(store, source_number), find_ancestors(store, target_number)
    haskey(target_ancestors, source_number) && return nothing
    haskey(source_ancestors, target_number) && can_move && return [target_number]
    bases = find_bases(source_ancestors, target_ancestors)
    return isempty(bases) ? [0] : bases
end

"""
Throw a `RequestException` when an agent sent `resolutions`, and the merge has no conflict because one side has all edits of the other one. Another agent can
have decided the conflict meanwhile. `bases` comes from `find_merge_bases`.
"""
function check_decisions(bases::Union{Nothing,Vector{Int}}, target_number::Int, source::String, target::String, resolutions::Resolutions)
    isempty(resolutions) && return
    bases === nothing && throw(RequestException("$target has all edits of $source already, so there is no conflict to decide; `giulia set` and `giulia delete` change a definition"))
    bases == [target_number] && throw(RequestException("$source has all edits of $target already, so there is no conflict to decide; send the merge without a text and without things that go away"))
    return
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

"Whether a program was made from another one, or is this one. A program has a larger number than those that it was made from."
is_ancestor(store::Store, ancestor::Int, number::Int) = !isempty(run_query!(store.database, """
    WITH RECURSIVE ancestors(number) AS (
        SELECT ? UNION SELECT origins.origin FROM ancestors JOIN origins ON origins.program = ancestors.number WHERE origins.origin >= ?)
    SELECT 1 FROM ancestors WHERE number = ?""", number, ancestor, ancestor))

"""
The program `target`, which has the number `target_number`, with the edits that `source` has and `bases` do not have. `bases` are the last programs that
both were made from. Throw a `MergeException` when there are conflicts about which `resolutions` says nothing.
"""
function merge_programs(bases::Vector{Program}, source::Program, target::CheckedProgram, target_number::Int; resolutions::Resolutions = Resolutions(),
                        seed::UInt64 = draw_seed(), last_number::Ref{Int} = find_last_number(target.program))
    things, edited = merge_things(bases, source, target, target_number, false, resolutions, seed, last_number)
    return EditedProgram(edited.program, edited.changes, union!(edited.given, things))
end

"""
The program `target` with an edit that a request made in the program `old`, which `target` was made from. The whole edit holds, or the merge throws a
`MergeException`.
"""
function merge_edit(old::Program, edit::EditedProgram, target::CheckedProgram, target_number::Int, seed::UInt64 = draw_seed(),
                    last_number::Ref{Int} = find_last_number(target.program))
    _, edited = merge_things([old], edit.program, target, target_number, true, Resolutions(), seed, last_number)
    return EditedProgram(edited.program, edited.changes, edit.given)
end

"""
Merge in the memory of the compiler. Return the things that the source changed, and the program. An open name can have got its thing in the source by a name that
only the target changed. This is no edit, so the merge also gets the things that have two names.
"""
function merge_things(bases::Vector{Program}, source::Program, target::CheckedProgram, target_number::Int, is_request::Bool, resolutions::Resolutions, seed::UInt64,
                      last_number::Ref{Int})
    has_left_name(thing) = !is_request && !any(base -> haskey(base.names, thing), bases)
    get_base_version(base, thing, part) = part == PART_NAME && has_left_name(thing) ? find_left_name(source, target.program, thing) : get_version(base, thing, part)
    # The merge also needs what the target does not have, because the source can use it.
    is_needed(thing) = any(PARTS) do part
        version = get_version(source, thing, part)
        version != get_version(target.program, thing, part) && (get_version(target.program, thing, part) === nothing || any(base -> get_base_version(base, thing, part) != version, bases))
    end
    has_other_name(thing) = haskey(source.names, thing) && get(target.program.names, thing, source.names[thing]) != source.names[thing]
    things = sort!(filter!(thing -> is_needed(thing) || has_other_name(thing), collect(find_changed_things(target.program, source))))
    get_text(side, thing, part) = part == PART_NAME && side !== source ? something(get_base_version(side, thing, part), "") : get_version_text(side, thing, part)
    versions = String[get_text(side, thing, part) for thing in things for side in (source, bases...) for part in PARTS]
    edited = edit_program(target, seed, last_number) do bound
        conflicts = Compiler.merge_things!(bound, things, versions, length(bases), is_request, resolutions.removed, remove_head(resolutions.text))
        isempty(conflicts) && return nothing
        show(version) = isempty(version) ? nothing : version
        return MergeException(target_number, sort!([MergeConflict(conflict.slot, conflict.part, show(conflict.source), show(conflict.target)) for conflict in conflicts];
                                                   by = conflict -> (conflict.slot, conflict.part)))
    end
    return filter(is_needed, things), edited
end

"""
The name that each program before a merge gets for a thing when none of them has a name for it: the one of a side that has only the name. Such a side uses the thing and does
not have it, so its name is no edit.
"""
function find_left_name(source::Program, target::Program, thing::String)
    has_thing(target, thing) || return get_version(target, thing, PART_NAME)
    return has_thing(source, thing) ? nothing : get_version(source, thing, PART_NAME)
end

"Whether a program has a thing, and not only its name in a use. A field is in the definition of its struct."
has_thing(program::Program, thing::String) = haskey(program.contents, thing) || find_field_owner(program, thing) !== nothing

"The version of a part as the compiler has it, where the text \"\" is no part, and a content is its text."
get_version_text(program::Program, thing::String, part::Int) =
    part == PART_CONTENT ? (haskey(program.contents, thing) ? program.contents[thing].text : "") : something(get_version(program, thing, part), "")

"The function of a method. Each other thing is its own one."
function get_function(program::Program, thing::String)
    content = get(program.contents, thing, nothing)
    return content !== nothing && content.definition isa FunctionDefinition ? get_thing(content.definition) : thing
end

is_group(program::Program, thing::String) = haskey(program.contents, thing) && is_group(program.contents[thing])

"The number of the group of a thing."
get_group(program::Program, thing::String) = String(first(eachsplit(program.places[thing], ' ')))
