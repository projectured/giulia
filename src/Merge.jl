# Brings the edits of one branch into another one.

"A slot that both branches changed, with the definition of each, or `nothing` where it was removed."
struct MergeConflict
    slot::String
    source::Union{Definition,Nothing}
    target::Union{Definition,Nothing}
end

struct MergeException <: Exception
    conflicts::Vector{MergeConflict}
end

Base.showerror(io::IO, exception::MergeException) =
    print(io, "MergeException: both branches changed ", join((conflict.slot for conflict in exception.conflicts), ", "))

"""
Bring the edits of the branch `source` into the branch `target`. Return the number of the program
of `target`.

When only one branch changed a slot, its definition holds. When both changed it, `resolutions`
gives the definition; without one, the merge throws a `MergeException` and changes nothing.
"""
function merge_branch!(store::Store, source::String, target::String; resolutions::Changes = Changes())
    return run_transaction!(store.database) do
        source_number, target_number = get_program_number(store, source), get_program_number(store, target)
        source_ancestors, target_ancestors = find_ancestors(store, source_number), find_ancestors(store, target_number)
        haskey(target_ancestors, source_number) && return target_number
        if haskey(source_ancestors, target_number) && isempty(resolutions)
            move_branch!(store, target, source_number)
            return source_number
        end
        bases = [get_program(store, number) for number in find_bases(source_ancestors, target_ancestors)]
        target_program = get_program(store, target_number)
        merged = merge_programs(bases, get_program(store, source_number), target_program, resolutions)
        program = add_program!(store, target_number, source_number, find_changes(target_program, merged))
        move_branch!(store, target, program)
        return program
    end
end

"The programs that a program was made from, and the program: each number with the numbers it was made from."
function find_ancestors(store::Store, number::Int)
    rows = run_query!(store.database, """
        WITH RECURSIVE ancestors(number, parent, merged) AS (
            SELECT number, parent, merged FROM programs WHERE number = ? UNION
            SELECT programs.number, programs.parent, programs.merged
            FROM ancestors JOIN programs ON programs.number IN (ancestors.parent, ancestors.merged))
        SELECT number, parent, merged FROM ancestors""", number)
    return Dict{Int,Vector{Int}}(number => Int[origin for origin in (parent, merged) if origin !== nothing] for (number, parent, merged) in rows)
end

# The programs that both sides were made from, without those that another one of them was made from.
# After merges in both directions there can be more than one.
function find_bases(source_ancestors::Dict{Int,Vector{Int}}, target_ancestors::Dict{Int,Vector{Int}})
    shared = intersect(keys(source_ancestors), keys(target_ancestors))
    origins = Set{Int}()
    foreach(number -> union!(origins, source_ancestors[number]), shared)
    return sort!(collect(setdiff(shared, origins)))
end

# A side did not change a slot when the slot has the definition of each base. So with more than one
# base, a merge can ask for a resolution that a person would not need, but it never drops an edit.
function merge_programs(bases::Vector{Program}, source::Program, target::Program, resolutions::Changes)
    changes = Changes()
    conflicts = MergeConflict[]
    for slot in union(keys(source.definitions), keys(target.definitions))
        source_definition, target_definition = get(source.definitions, slot, nothing), get(target.definitions, slot, nothing)
        is_unchanged(definition) = all(base -> get_text(get(base.definitions, slot, nothing)) == get_text(definition), bases)
        if get_text(source_definition) == get_text(target_definition) || is_unchanged(source_definition)
            continue
        elseif is_unchanged(target_definition)
            changes[slot] = source_definition
        elseif !haskey(resolutions, slot)
            push!(conflicts, MergeConflict(slot, source_definition, target_definition))
        end
    end
    isempty(conflicts) || throw(MergeException(sort!(conflicts; by = conflict -> conflict.slot)))
    return merge!(changes, resolutions)
end
