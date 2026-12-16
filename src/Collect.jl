# Deletes what nobody uses: old programs, definitions, machine code and results of tests.

"""
Delete what no branch needs and no process uses. `states` holds the checked program of each branch. Return the
number of programs, definitions, blocks of code and results that were deleted, and the number of those that stay.

What stays gives the same answers as before. Only an edit that brings back an old definition compiles and tests again.
"""
function collect_garbage!(store::Store, checked_programs::Vector{CheckedProgram}, runtime_version::String)
    return change_store!(store) do
        tables = (; programs = "programs", definitions = "definitions", code = "code", results = "results")
        count_rows() = map(table -> only(only(run_query!(store.database, "SELECT COUNT(*) FROM $table")))::Int, tables)
        before = count_rows()
        collect_programs!(store)
        run_query!(store.database, "DELETE FROM definitions WHERE hash NOT IN (SELECT definition FROM changes WHERE definition IS NOT NULL)")
        collect_code!(store, checked_programs)
        collect_results!(store, checked_programs, runtime_version)
        kept_hashes = Set(hash for (hash,) in run_query!(store.database, "SELECT hash FROM definitions"))
        filter!(((hash, _),) -> hash in kept_hashes, store.definitions)
        kept = count_rows()
        return (; deleted = map(-, before, kept), kept)
    end
end

"""
Delete the programs between those that a branch needs. A branch needs its own program, and each program that a merge
can start from. The changes of a deleted program go into the next program that stays.
"""
function collect_programs!(store::Store)
    parents = Dict{Int,Union{Int,Nothing}}(number => parent for (number, parent) in run_query!(store.database, "SELECT number, parent FROM programs"))
    origins = Dict(number => Int[] for number in keys(parents))
    foreach(((program, origin),) -> push!(origins[program], origin), run_query!(store.database, "SELECT program, origin FROM origins"))
    heads = [number for (number,) in run_query!(store.database, "SELECT DISTINCT program FROM branches")]
    kept = find_needed_programs(origins, heads)
    new_origins = find_kept_origins(origins, kept)
    # The programs whose parent goes away. Their new changes are computed before any program is deleted.
    rewrites = [(number, get_changes(store, maximum(new_origins[number]; init = 0), number))
                for number in kept if parents[number] !== nothing && !(parents[number] in kept)]
    for (number, changes) in rewrites
        parent = isempty(new_origins[number]) ? nothing : maximum(new_origins[number])
        run_query!(store.database, "UPDATE programs SET parent = ? WHERE number = ?", parent, number)
        run_query!(store.database, "DELETE FROM changes WHERE program = ?", number)
        foreach(((slot, hash),) -> run_query!(store.database, "INSERT INTO changes VALUES (?, ?, ?)", number, get_slot_number!(store, slot), hash), changes)
    end
    for number in keys(parents)
        number in kept && new_origins[number] == Set(origins[number]) && continue
        run_query!(store.database, "DELETE FROM origins WHERE program = ?", number)
        if number in kept
            foreach(origin -> run_query!(store.database, "INSERT INTO origins VALUES (?, ?)", number, origin), new_origins[number])
        else
            run_query!(store.database, "DELETE FROM changes WHERE program = ?", number)
            run_query!(store.database, "DELETE FROM programs WHERE number = ?", number)
        end
    end
end

# A merge of two branches starts from the last programs that both were made from. Such a program is in the line of
# more branches than each program that was made from it. So a program can go when a program that was made from it
# is in the lines of the same branches.
function find_needed_programs(origins::Dict{Int,Vector{Int}}, heads::Vector{Int})
    users = Dict{Int,BitSet}()                           # the heads that were made from a program, by index
    foreach(((index, head),) -> push!(get!(BitSet, users, head), index), enumerate(heads))
    needed = Set(heads)
    made_programs = Dict{Int,Vector{Int}}()              # the programs that were made from a program
    for number in sort!(collect(keys(origins)); rev = true)
        made = get(made_programs, number, Int[])
        foreach(program -> union!(get!(BitSet, users, number), users[program]), made)
        haskey(users, number) || continue                # no branch was made from it
        any(program -> users[program] == users[number], made) || push!(needed, number)
        foreach(origin -> push!(get!(() -> Int[], made_programs, origin), number), origins[number])
    end
    return needed
end

"For each program, the nearest programs of `kept` that it was made from."
function find_kept_origins(origins::Dict{Int,Vector{Int}}, kept::Set{Int})
    kept_origins = Dict{Int,Set{Int}}()
    for number in sort!(collect(keys(origins)))
        kept_origins[number] = union(Set{Int}(), (origin in kept ? Set(origin) : kept_origins[origin] for origin in origins[number])...)
    end
    return kept_origins
end

"The changes from one program to another: each slot with the hash of its new definition. The program 0 is empty."
function get_changes(store::Store, old_number::Int, new_number::Int)
    old, new = get_hashes(store, old_number), get_hashes(store, new_number)
    changes = Pair{String,Union{String,Nothing}}[slot => hash for (slot, hash) in new if get(old, slot, nothing) != hash]
    return append!(changes, [slot => nothing for slot in keys(old) if !haskey(new, slot)])
end

# A block stays when it belongs to a function of a branch, or when a process uses it.
function collect_code!(store::Store, checked_programs::Vector{CheckedProgram})
    used_keys = Set([compute_key(TEST_SIGNATURE)])
    foreach(checked -> union!(used_keys, values(checked.keys)), checked_programs)
    foreach(use -> union!(used_keys, use.keys), store.code_uses)
    for (key,) in run_query!(store.database, "SELECT key FROM code")
        key in used_keys || run_query!(store.database, "DELETE FROM code WHERE key = ?", key)
    end
    foreach(empty!, (store.code_offsets, store.free_places))
end

# A result stays when it answers a test of a branch.
function collect_results!(store::Store, checked_programs::Vector{CheckedProgram}, runtime_version::String)
    runs = Dict{String,Vector{Tuple{Int,Vector{SubString{String}}}}}()
    for (number, test, slots) in run_query!(store.database, "SELECT number, test, slots FROM test_runs")
        push!(get!(() -> [], runs, test), (number, split(slots, '\n')))
    end
    used_results = Set{Tuple{Int,String}}()
    for checked in checked_programs, key in values(checked.keys), (number, slots) in get(runs, key, ())
        all(slot -> haskey(checked.keys, slot), slots) && push!(used_results, (number, compute_result_key(checked, runtime_version, slots)))
    end
    for (run, keys) in run_query!(store.database, "SELECT run, keys FROM results")
        (run, keys) in used_results || run_query!(store.database, "DELETE FROM results WHERE run = ? AND keys = ?", run, keys)
    end
    run_query!(store.database, "DELETE FROM test_runs WHERE number NOT IN (SELECT run FROM results)")
end
