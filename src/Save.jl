# The files of a program in a folder of a git repository: one for each group, the file `numbers`, and the file `hash`, which says that the others
# fit together. `compiler/SavedText.gl` makes their texts.

const HASH_FILE = "hash"
const UNFINISHED_HASH = "a `giulia save` did not end\n"           # the file `hash` while the others change

"The texts of the files of a program by their names, without the file `hash`."
get_files(checked::CheckedProgram) = get_files(checked.questions, checked.program)
get_files(questions::Questions, program::Program) = @lock COMPILER_LOCK begin
    Dict{String,String}(file.name => file.saved.text for file in Compiler.print_files!(use_program!(questions, program).bound))
end

"The files of a program for a save. A program whose files no load could read is refused."
function get_saved_files(checked::CheckedProgram)
    return @lock COMPILER_LOCK begin
        files = get_files(checked)
        reason = Compiler.describe_unlisted_thing(use_program!(checked.questions, checked.program).bound)
        isempty(reason) || throw(EditException(reason))
        files
    end
end

"""
The hash of the files of a program, from the SHA-256 of each one by its name. It is the SHA-256 of the list that `sha256sum` gives for them, in the order of their
names. So a program with another text has another hash, and git stops at each merge where both sides changed the program.
"""
compute_list_hash(hashes::Dict{String,String}) = compute_hash(join("$hash  $name\n" for (name, hash) in sort!(collect(hashes); by = first)))

compute_hashes(files::Dict{String,String}) = Dict{String,String}(name => compute_hash(text) for (name, text) in files)
compute_files_hash(files::Dict{String,String}) = compute_list_hash(compute_hashes(files))

is_program_file(name::AbstractString) = endswith(name, ".gl") || name == Compiler.NUMBERS_FILE || name == HASH_FILE

"""
Write the files of a branch into a folder. Only a file with another text is written, and the file of a group that the program does not have any more is deleted. Return
the number of the program, and the names of both kinds of files.
"""
function save_branch!(server::Server, branch::String, folder::String)
    state = get_branch_state!(server, branch)
    files = get_saved_files(state.checked)
    hash = compute_files_hash(files)
    @lock server.folder_lock begin
        found = read_folder(folder)
        check_folder(server, state, folder, copy(found))
        files[HASH_FILE] = hash * "\n"
        written = sort!([name for (name, text) in files if get(found, name, nothing) != text])
        deleted = sort!(collect(setdiff(keys(found), keys(files))))
        isempty(written) && isempty(deleted) || foreach(name -> check_no_link(folder, name), [HASH_FILE; written])
        change_store!(() -> add_save!(server.store, hash, state.number), server.store)
        isempty(written) && isempty(deleted) && return state.number, written, deleted
        write_file(folder, HASH_FILE, UNFINISHED_HASH)
        foreach(name -> name == HASH_FILE || write_file(folder, name, files[name]), written)
        foreach(name -> delete_file(folder, name), deleted)
        write_file(folder, HASH_FILE, files[HASH_FILE])
        return state.number, written, deleted
    end
end

"Stop when a name that a save must write is a link, or a folder around it. The folder of the save can be a link."
function check_no_link(folder::String, name::String)
    for path in accumulate(joinpath, splitpath(name))
        islink(joinpath(folder, path)) || continue
        throw(RequestException("the folder $folder can not have the files: $path is a link, and a save writes only into its own folder"))
    end
end

function write_file(folder::String, name::String, text::String)
    path = joinpath(folder, name)
    mkpath(dirname(path))
    write(path, text)
end

"Delete a file, and each folder that is empty then."
function delete_file(folder::String, name::String)
    rm(joinpath(folder, name))
    while (name = dirname(name)) != "" && isempty(readdir(joinpath(folder, name)))
        rm(joinpath(folder, name))
    end
end

"The texts of the files in a folder that belong to a program, by their names. A folder such as `.git` has none. Stop when one of them is a link, a pipe or a device."
function read_folder(folder::String, start::String = "", files::Dict{String,String} = Dict{String,String}())
    isdir(joinpath(folder, start)) || return files
    for name in readdir(joinpath(folder, start))
        path = joinpath(folder, start, name)
        if isdir(path)
            startswith(name, '.') || islink(path) || read_folder(folder, "$start$name/", files)
        elseif is_program_file(start * name)
            # The text of a pipe or of a device can have no end.
            check_no_link(folder, start * name)
            isfile(path) || throw(RequestException("the folder $folder can not have the files: $start$name is no plain file"))
            files[start * name] = read(path, String)
        end
    end
    return files
end

"""
Stop when a save would destroy the work of a person: when the folder has files that no save wrote, or that changed after the save. After a merge of git that
stopped, the file `hash` has the marks of the conflict, and git has both versions of each file.
"""
function check_folder(server::Server, state::BranchState, folder::String, files::Dict{String,String})
    hash = pop!(files, HASH_FILE, nothing)
    if hash === nothing
        isempty(files) && return
        throw(RequestException("no `giulia save` wrote the files in $folder: $(list_files(keys(files))); use a folder without such files"))
    end
    (hash == UNFINISHED_HASH || startswith(hash, "<<<<<<<") || chomp(hash) == compute_files_hash(files)) && return
    saved = find_saved_files(server, state, String(chomp(hash)))
    changed = saved === nothing ? String[] : [name for name in union(keys(files), keys(saved)) if get(files, name, nothing) != get(saved, name, nothing)]
    throw(RequestException(string("the files in $folder changed after the last `giulia save`", isempty(changed) ? "" : ": $(list_files(changed))",
                                  "; take the change back with git, or bring it into a branch with `giulia set`")))
end

list_files(names) = (names = sort!(collect(names)); length(names) > 5 ? "$(join(names[1:5], ", ")) and $(length(names) - 5) more" : join(names, ", "))

"The files of the program with a hash, when the store has this program."
function find_saved_files(server::Server, state::BranchState, hash::String)
    (; store) = server
    program = @lock store.lock begin
        number = minimum(find_saves(store, hash); init = typemax(Int))
        number == typemax(Int) && return nothing
        get_program(store, number, state.number, state.checked.program)
    end
    return get_files(make_checked_program(program, state.checked))
end

"Remember that a program has the files with a hash."
add_save!(store::Store, hash::String, number::Int) = run_query!(store.database, "INSERT OR IGNORE INTO saves SELECT ?, number FROM programs WHERE number = ?", hash, number)

"The programs whose files have a hash."
find_saves(store::Store, hash::String) = Int[number for (number,) in run_query!(store.database, "SELECT program FROM saves WHERE hash = ?", hash)]
