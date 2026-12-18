# Reads commits and files of a git repository, with the command `git`.

"""
A folder of a git repository. `prefix` is the folder in the repository, such as `model/`, or an empty text. `reader` is a process that gives the objects of git.
"""
struct GitFolder
    path::String
    prefix::String
    reader::Base.Process
end

"Call a function with a folder of a git repository."
function with_git_folder(action::Function, path::String)
    prefix = chomp(run_git(path, ["rev-parse", "--show-prefix"]))
    git = GitFolder(path, prefix, open(pipeline(make_git_command(path, ["cat-file", "--batch"]); stderr = devnull), "r+"))
    try
        return action(git)
    finally
        close(git.reader)
    end
end

make_git_command(path::String, arguments::Vector{String}) = `git -C $path $arguments`

function run_git(path::String, arguments::Vector{String}, input::String = "")
    output, message = IOBuffer(), IOBuffer()
    process = try
        run(pipeline(ignorestatus(make_git_command(path, arguments)); stdin = IOBuffer(input), stdout = output, stderr = message))
    catch exception
        exception isa Base.IOError || rethrow()
        throw(RequestException("the command `git` can not run: $(sprint(showerror, exception))"))
    end
    success(process) || throw(RequestException("git says about $path: $(strip(String(take!(message))))"))
    return String(take!(output))
end

"The commit that a text such as `HEAD` or `main~2` names."
function find_commit(git::GitFolder, name::String)
    startswith(name, '-') && throw(RequestException("$name is no name of a commit"))
    return String(chomp(run_git(git.path, ["rev-parse", "--verify", "--quiet", "$name^{commit}"])))
end

"A commit, and the commits that it was made from."
struct Commit
    id::String
    parents::Vector{String}
end

"A commit with all those that it was made from, without `known_commits` and all that these were made from. Each one comes behind its parents."
function list_commits(git::GitFolder, id::String, known_commits::Vector{String})
    input = join([id; "^" .* known_commits], '\n') * "\n"
    lines = run_git(git.path, ["rev-list", "--parents", "--topo-order", "--reverse", "--ignore-missing", "--stdin"], input)
    return [Commit(ids[1], ids[2:end]) for ids in (String.(split(line)) for line in eachline(IOBuffer(lines)))]
end

"The bytes of an object of git, or `nothing` when there is none with this name."
function read_object(git::GitFolder, name::String)
    (; reader) = git
    println(reader, name)
    flush(reader)
    head = split(readline(reader), ' ')
    isempty(last(head)) && throw(RequestException("git ended while the server read $name"))
    last(head) == "missing" && return nothing
    bytes = read(reader, parse(Int, last(head)))
    read(reader, UInt8)                                          # the end of the line
    return bytes
end

"The program files of a commit in this folder: the number of the object of each one, by its name. A folder such as `.git` has none."
function get_file_objects(git::GitFolder, commit::String)
    files = Dict{String,String}()
    add_files!(files, git, "$commit:$(git.prefix)", "", div(length(commit), 2))
    return files
end

# An object with the files of a folder has for each one its mode, a space, its name, a zero byte, and its number with `id_size` bytes.
function add_files!(files::Dict{String,String}, git::GitFolder, object::String, folder::String, id_size::Int)
    bytes = something(read_object(git, object), UInt8[])
    place = 1
    while place <= length(bytes)
        last = findnext(==(0x00), bytes, place)
        mode, name = split(String(bytes[place:last-1]), ' '; limit = 2)
        id = bytes2hex(@view bytes[last+1:last+id_size])
        place = last + id_size + 1
        if mode == "40000"
            startswith(name, '.') || add_files!(files, git, id, "$folder$name/", id_size)
        elseif startswith(mode, "100") && is_program_file(folder * name)
            files[folder*name] = id
        end
    end
end
