# Brings the programs of a git repository into the store: that of a commit, and those of the commits that it was made from. So the store knows from which
# program each one was made, and a merge of two branches has its start. `compiler/Load.gl` reads the files of one program.

"""
What a load has in memory. `program` is the last program that it read, with its number. The next commit mostly was made from it. `hashes` has the SHA-256 of each of its
files, or `nothing` while no commit needs them.
`object_hashes` has the SHA-256 of each file that the load read, by its number in git.
"""
mutable struct Load
    const server::Server
    const git::GitFolder
    const questions::Questions
    const object_hashes::Dict{String,String}
    number::Int
    program::Program
    hashes::Union{Dict{String,String},Nothing}
end

"""
What a load gave. `state` is that of the branch, and `faults` describes the errors of its program. `commit_count` says how many commits were new, and
`skipped` has the commits whose files are no program.
"""
struct LoadReport
    state::BranchState
    faults::NamedTuple
    commit_count::Int
    skipped::Vector{@NamedTuple{commit::String, error::String}}
end

"""
Let a branch have the program that a commit has in a folder. A branch that does not exist is made. One that exists keeps its program when this was made from that of
the commit, and gets the one of the commit when this was made from its own.
"""
function load_branch!(server::Server, folder::String, branch::String, name::String)
    (; store) = server
    return with_git_folder(folder) do git
        id = find_commit(git, name)
        known = find_near_state!(server, branch)
        load = Load(server, git, known.checked.questions, Dict(), known.number, known.checked.program, nothing)
        hashes = read_hashes!(load, id)
        hashes === nothing && throw(RequestException("the commit $name has no program in $folder: the file `$HASH_FILE` is missing"))
        known_commits = @lock store.lock list_known_commits(store, git.prefix)
        commits = list_commits(git, id, known_commits)
        skipped = @NamedTuple{commit::String, error::String}[]
        for commit in commits
            try
                load_commit!(load, commit)
            catch exception
                exception isa Union{EditException,RequestException} && commit.id != id || rethrow()
                push!(skipped, (; commit = commit.id, error = exception.message))
                skip_commit!(load, commit)
            end
        end
        numbers = @lock store.lock intersect(find_programs(store, git.prefix, id), find_saves(store, compute_list_hash(hashes)))
        isempty(numbers) && throw(EditException("the files of the commit $name are no program, as the load of a later commit said"))
        return LoadReport(give_program!(load, branch, only(numbers))..., length(commits), skipped)
    end
end

"The state of a branch, or that of another one when the branch does not exist. It saves time, because most definitions are the same."
function find_near_state!(server::Server, branch::String)
    branches = @lock server.store.lock get_branches(server.store)
    return get_branch_state!(server, branch in branches ? branch : first(branches))
end

# -------------------------------------------------------------------------------------------------------------------------- the commits

"""
Give a commit its program: one that the store has already and that was made from the programs of all parents, or a new one.
"""
function load_commit!(load::Load, commit::Commit)
    (; server, git) = load
    (; store) = server
    hashes = read_hashes!(load, commit.id)
    hashes === nothing && return skip_commit!(load, commit)
    hash = compute_list_hash(hashes)
    find_number(origins) = find_saved_program(store, hash, origins)
    origins, number = @lock store.lock (origins = find_origins(store, git, commit); (origins, find_number(origins)))
    edited = number === nothing ? load_program!(load, commit.id, hashes, origins) : nothing
    change_store!(store) do
        # Another agent can load the same commit at the same time.
        number = find_number(origins)
        if number === nothing
            number = add_program!(store, origins, edited)
            add_save!(store, hash, number)
            load.number, load.program, load.hashes = number, edited.program, hashes
        end
        add_commit!(store, git.prefix, commit.id, number)
    end
    return nothing
end

"A commit without a program of its own stands for the programs of its parents."
skip_commit!(load::Load, commit::Commit) = change_store!(load.server.store) do
    (; store) = load.server
    foreach(number -> add_commit!(store, load.git.prefix, commit.id, number), find_origins(store, load.git, commit))
end

"The programs of the parents of a commit, without those that another one of them was made from."
function find_origins(store::Store, git::GitFolder, commit::Commit)
    numbers = unique(Iterators.flatten(find_programs(store, git.prefix, parent) for parent in commit.parents))
    return filter(number -> !any(other -> other != number && is_ancestor(store, number, other), numbers), numbers)
end

"The first program with a hash that was made from all of some others, or `nothing`."
function find_saved_program(store::Store, hash::String, origins::Vector{Int})
    numbers = sort!(find_saves(store, hash))
    index = findfirst(number -> all(origin -> is_ancestor(store, origin, number), origins), numbers)
    return index === nothing ? nothing : numbers[index]
end

add_commit!(store::Store, folder::String, id::String, number::Int) = run_query!(store.database, "INSERT OR IGNORE INTO commits VALUES (?, ?, ?)", folder, id, number)

"The programs that a commit stands for in a folder: its own one, or those of its parents when it has none."
find_programs(store::Store, folder::String, id::String) =
    Int[number for (number,) in run_query!(store.database, "SELECT program FROM commits WHERE folder = ? AND id = ? ORDER BY program", folder, id)]

list_known_commits(store::Store, folder::String) = String[id for (id,) in run_query!(store.database, "SELECT DISTINCT id FROM commits WHERE folder = ?", folder)]

# ---------------------------------------------------------------------------------------------------------------------------- the files

"""
The SHA-256 of each file of a commit but the file `hash`; or `nothing` when the commit does not have this file. The files must fit to it.
"""
function read_hashes!(load::Load, commit::String)
    (; git, object_hashes) = load
    objects = get_file_objects(git, commit)
    haskey(objects, HASH_FILE) || return nothing
    hash = chomp(String(read_object(git, pop!(objects, HASH_FILE))))
    hashes = Dict{String,String}(name => get!(() -> compute_hash(String(read_object(git, object))), object_hashes, object) for (name, object) in objects)
    compute_list_hash(hashes) == hash || throw(RequestException(
        "the files of the commit $commit do not fit to its file `$HASH_FILE`; only `giulia save` writes files that a program can come from"))
    return hashes
end

"The program of a commit, as an edit of the first one of `origins`. `hashes` has the SHA-256 of each file."
function load_program!(load::Load, commit::String, hashes::Dict{String,String}, origins::Vector{Int})
    (; git, questions) = load
    (; store) = load.server
    number = isempty(origins) ? 0 : first(origins)
    if load.number != number
        load.program = @lock store.lock get_program(store, number, load.number, load.program)
        load.number, load.hashes = number, nothing
    end
    load.hashes === nothing && (load.hashes = compute_hashes(get_files(questions, load.program)))
    read_text(name) = String(read_object(git, "$commit:$(git.prefix)$name"))
    places = find_other_places(load, origins)
    !isempty(origins) && haskey(hashes, Compiler.NUMBERS_FILE) && add_former_places!(places, load, origins, read_text(Compiler.NUMBERS_FILE))
    try
        return load_files(read_text, questions, load.program, load.hashes, hashes, parse(UInt64, commit[1:16]; base = 16), store.last_number, sort!(collect(places); by = first))
    catch exception
        exception isa EditException || rethrow()
        throw(EditException("the files of the commit $commit are no program: $(exception.message)"))
    end
end

"""
The places that the origins behind the first one gave to things that the first one does not have, and to those that only they moved, by the numbers of these things.
`load.program` is that of the first one. Without them, each thing that came with a merge of git would look like one that moved.
"""
function find_other_places(load::Load, origins::Vector{Int})
    (; store) = load.server
    places = Dict{String,String}()
    for number in Iterators.drop(origins, 1)
        source, bases = @lock store.lock begin
            read_program(number) = get_program(store, number, load.number, load.program)
            read_program(number), map(read_program, find_merge_bases(store, number, load.number, false))
        end
        for thing in find_changed_things(load.program, source)
            place, own_place = get_version(source, thing, PART_PLACE), get_version(load.program, thing, PART_PLACE)
            is_old(place) = any(base -> get_version(base, thing, PART_PLACE) == place, bases)
            place !== nothing && (own_place === nothing || !is_old(place) && is_old(own_place)) && (places[thing] = place)
        end
    end
    return places
end

"""
Add the places of the things that come back: the file `numbers` names such a thing, no origin has it, and an older program had it. It gets its place in the newest of
these programs.
"""
function add_former_places!(places::Dict{String,String}, load::Load, origins::Vector{Int}, numbers::String)
    (; store) = load.server
    first_byte = 1
    while first_byte <= ncodeunits(numbers)
        line = Compiler.read_number_line(numbers, first_byte)
        first_byte = line.last + 2
        line.is_right || continue
        thing = "~" * numbers[line.long_first:line.long_first+Compiler.LONG_SIZE-1]
        (haskey(places, thing) || get_version(load.program, thing, PART_PLACE) !== nothing) && continue
        rows = @lock store.lock run_query!(store.database,
            "SELECT program, version FROM changes WHERE thing = ? AND part = ? AND version IS NOT NULL ORDER BY program DESC", thing, PART_PLACE)
        for (program, place) in rows
            if @lock store.lock any(origin -> is_ancestor(store, program, origin), origins)
                places[thing] = place
                break
            end
        end
    end
    return places
end

"""
The program that some files have, as an edit of another one. `hashes` has the SHA-256 of each file, `read_text` gives the text of one, and `old_hashes` are those of
the files of the old program. Only the definitions with another text are read. `places` has places that other programs gave to things,
by the numbers of the things in their order. The files do not have them.
"""
function load_files(read_text::Function, questions::Questions, old::Program, old_hashes::Dict{String,String}, hashes::Dict{String,String}, seed::UInt64, last_number::Ref{Int},
                    places::Vector{Pair{String,String}} = Pair{String,String}[])
    haskey(hashes, Compiler.NUMBERS_FILE) || throw(EditException("the file `$(Compiler.NUMBERS_FILE)` is missing"))
    numbers = read_text(Compiler.NUMBERS_FILE)
    group_files = setdiff(keys(hashes), [Compiler.NUMBERS_FILE])
    find_other_files(old_hashes) = filter(name -> get(old_hashes, name, nothing) != hashes[name], group_files)
    names, is_complete = find_other_files(old_hashes), false
    while true
        read_names, is_last = sort!(collect(names)), is_complete && names == group_files
        texts = map(read_text, read_names)
        edited, files = @lock COMPILER_LOCK begin
            limit_size!(questions)
            edited = try
                edit_program(questions, old, seed, last_number) do bound
                    Compiler.load_files!(bound, read_names, texts, numbers, is_complete, is_last)
                    isempty(bound.fault) && Compiler.take_places!(bound, String[first(place) for place in places], String[last(place) for place in places])
                end
            catch exception
                exception isa EditException && !is_last || rethrow()
                nothing
            end
            set_size_limit!(questions)
            edited, edited === nothing ? nothing : get_files(questions, edited.program)
        end
        # A name in a text that did not change can mean another thing now. So the files that differ are read completely, and at last all files. A definition that
        # was not read can also be the reason of a refusal.
        if edited === nothing
            names, is_complete = group_files, true
            continue
        end
        new_hashes = compute_hashes(files)
        new_hashes == hashes && return edited
        if is_last
            wrong_files = [name for name in union(keys(hashes), keys(files)) if get(new_hashes, name, nothing) != get(hashes, name, nothing)]
            throw(EditException("another program would come from $(list_files(wrong_files))"))
        end
        wrong_names = find_other_files(new_hashes)
        names, is_complete = is_complete && issubset(wrong_names, names) ? group_files : union(names, wrong_names), true
    end
end

# --------------------------------------------------------------------------------------------------------------------------- the branch

"""
Let a branch have a program that the load knows. Return its state and the errors of its program. The errors are found before the branch changes, so a fault
of the server in this work changes no branch.
"""
function give_program!(load::Load, branch::String, number::Int)
    (; server) = load
    (; store) = server
    while true
        known = find_near_state!(server, branch)
        is_new, is_old = @lock store.lock (!(branch in get_branches(store)), is_ancestor(store, number, known.number))
        !is_new && is_old && return known, describe_faults(known.checked)
        is_new || is_made_from(store, number, known) || throw(RequestException(
            "the branch $branch has edits that the commit does not have; load the commit into another branch, and bring the two together with `giulia merge`"))
        program = @lock store.lock get_program(store, number, known.number, known.checked.program)
        source = BranchState(number, make_checked_program(program, known.checked), Dict())
        faults = describe_faults(source.checked)
        state = is_new ? add_branch_state!(server, branch, known, source) : move_branch_state!(server, branch, known, source)
        # Another agent can change the branch, or make it, before this load ends.
        state === nothing || return state, faults
    end
end

"Whether a program has each edit of a state. An edit that was taken back is in no file, so a program of git with the same files counts as the one of the state."
function is_made_from(store::Store, number::Int, state::BranchState)
    (; checked) = state
    (isempty(checked.program.contents) || @lock store.lock is_ancestor(store, state.number, number)) && return true
    hash = compute_files_hash(get_files(checked))
    return @lock store.lock any(saved_number -> is_ancestor(store, saved_number, number), find_saves(store, hash))
end

"Make a branch with the program of a state. Return its state, or `nothing` when the branch exists."
function add_branch_state!(server::Server, branch::String, known::BranchState, source::BranchState)
    (; store) = server
    @lock store.lock begin
        branch in get_branches(store) && return nothing
        change_store!(() -> add_branch!(store, branch, source.number), store)
        return keep_branch_state!(server, branch, known, source.number, source.checked)
    end
end
