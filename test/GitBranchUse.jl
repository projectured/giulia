# A repository that a git branch of a server follows, a `git` with faults, and what the history of the branch must have.

load_helpers("GitUse", "NewServerUse")

const REAL_GIT = something(Sys.which("git"))

# Ends the parent of a script, but only when it is a process of this test: the server and each git that it starts have the path of the file with the faults in their
# environment, and no other process has it. The parent can end before the script starts. Then the script has another one, which can be the service manager of the user,
# and the end of that one stops everything that the user runs. A fault without a process of the test ends nothing, and adds a line to a file beside the faults.
const STOP_PARENT = raw"""
stop_parent() {
    grep -qzxF "GIT_FAULTS=$GIT_FAULTS" "/proc/$PPID/environ" 2> /dev/null && kill -9 "$PPID" && return
    echo missed >> "$GIT_FAULTS-missed"
}
"""

# The `git` of the server. When the file of the faults has a line, the next text for git gets this fault.
#   cut <size>      git gets only the first bytes of the text
#   starter         the process of the server that gave the text ends when git has the commits
#   other <path>    another writer makes a commit with this file just before git reads the text
#   lock            git ends while it has the lock file of the branch; the hook of the repository does this
# While a file with the ending `-pause` is beside the file of the faults, a git that reads the newest commit of the branch waits.
const FAULTY_GIT = """
#!/bin/sh
$STOP_PARENT
case "\$*" in
*fast-import*) ;;
*for-each-ref*) while [ -e "\$GIT_FAULTS-pause" ]; do sleep 0.01; done; exec $REAL_GIT "\$@";;
*) exec $REAL_GIT "\$@";;
esac
read -r fault value < "\$GIT_FAULTS" 2> /dev/null || exec $REAL_GIT "\$@"
[ "\$fault" = lock ] && exec $REAL_GIT "\$@"
: > "\$GIT_FAULTS"
case \$fault in
cut) head -c "\$value" | $REAL_GIT "\$@";;
starter) $REAL_GIT "\$@"; stop_parent;;
other)
    printf 'commit refs/heads/main\\ncommitter Eve <eve> 1800000000 +0000\\ndata 6\\nother\\n\\nfrom refs/heads/main^0\\nM 100644 inline %s\\ndata 2\\nx\\n\\n' "\$value" | $REAL_GIT -C "\$2" fast-import --quiet
    exec $REAL_GIT "\$@";;
esac
"""

const LOCK_HOOK = """
#!/bin/sh
$STOP_PARENT
read -r fault < "\$GIT_FAULTS" 2> /dev/null
[ "\$fault" = lock ] && [ "\$1" = prepared ] && : > "\$GIT_FAULTS" && stop_parent
exit 0
"""

"What a test needs: the folder of the store, the repository, and the file with the next fault of git."
struct FollowedStore
    folder::String
    repository::String
    faults::String
end

"How many faults ended no process, because the process that they were for had ended before."
count_missed_faults(followed) = (path = followed.faults * "-missed"; isfile(path) ? countlines(path) : 0)

"Call a function with a store and an empty repository without files. A server that starts in it uses the `git` with faults, and the settings of git name Bob."
function with_followed_store(action)
    mktempdir() do folder
        followed = FollowedStore(joinpath(folder, "store"), joinpath(folder, "shop.git"), joinpath(folder, "faults"))
        mkdir(followed.folder), mkdir(joinpath(folder, "bin")), touch(followed.faults)
        for (path, text) in (joinpath(folder, "bin", "git") => FAULTY_GIT, joinpath(folder, "hook") => LOCK_HOOK)
            write(path, text), chmod(path, 0o755)
        end
        write(joinpath(folder, "config"), "[user]\nname = Bob Miller\nemail = bob@example.com\n")
        git(folder, "init", "-q", "--bare", "-b", "main", followed.repository)
        mkpath(joinpath(followed.repository, "hooks"))
        mv(joinpath(folder, "hook"), joinpath(followed.repository, "hooks", "reference-transaction"))
        withenv(() -> action(followed), "PATH" => "$(joinpath(folder, "bin")):$(ENV["PATH"])", "GIT_FAULTS" => followed.faults,
                "GIT_CONFIG_GLOBAL" => joinpath(folder, "config"), "GIT_CONFIG_SYSTEM" => "/dev/null")
    end
end

"Let another writer commit files to the git branch, without a folder. A text of `nothing` deletes the file."
function commit_other(followed, files...; message = "other")
    text = "commit refs/heads/main\ncommitter Eve <eve> 1800000000 +0000\ndata $(sizeof(message))\n$message\nfrom refs/heads/main^0\n"
    for (path, content) in files
        text *= content === nothing ? "D $path\n" : "M 100644 inline $path\ndata $(sizeof(content))\n$content\n"
    end
    # A git that a stopped request left can move the branch at the same moment. This writer then begins again.
    write_text(errors) = success(pipeline(`$REAL_GIT -C $(followed.repository) fast-import --quiet`; stdin = IOBuffer(text), stderr = errors))
    write_text(devnull) || write_text(devnull) || write_text(stderr) || error("the other writer made no commit")
    return read_tip(followed)
end

read_tip(followed) = git(followed.repository, "rev-parse", "refs/heads/main")

"""
The program of each commit that the store made, from the first one on, and the text of each one. A commit with two programs, or with none, is a fault. So is a commit
outside of the line of the first parents, because the store then made its entry again.
"""
function read_history(followed)
    commits = split(git(followed.repository, "log", "--first-parent", "--reverse", "--format=%H%x00%an <%ae>%x00%cn%x00%B%x01", "main"), '\x01'; keepempty = false)
    history = NamedTuple{(:commit, :program, :author, :message),Tuple{String,Int,String,String}}[]
    for commit in commits
        id, author, committer, message = split(lstrip(commit, '\n'), '\0')
        committer == "Giulia" || continue
        rows = run_store_query(followed.folder, "SELECT program FROM commits WHERE id = ?", String(id))
        push!(history, (; commit = id, program = only(only(rows)), author, message))
    end
    made_count = count(==("Giulia"), eachsplit(git(followed.repository, "log", "--format=%cn", "main"), '\n'))
    made_count == length(history) || error("the store made $made_count commits, and $(length(history)) of them are the history of the branch")
    return history
end

"Whether an answer says that a commit of another writer stops the commits, although the store made this commit."
function has_wrong_reason(followed, answer)
    found = match(r"has the commit (\w+) of another writer", answer)
    return found !== nothing && git(followed.repository, "log", "-1", "--format=%cn", found[1]) == "Giulia"
end

"The number of the program that the branch has after a request, and its commit, or `nothing`. An edit that the server merged gives the number for the next edit first."
read_program(answer) = parse(Int, something(match(r"\"merged\": \{\"program\": (\d+)", answer), match(r"\"program\": (\d+)", answer))[1])
read_commit(answer) = (found = match(r"\"commit\": \"(\w+)\"", answer); found === nothing ? nothing : found[1])

"The files of a folder of a commit, by their names."
function read_commit_files(followed, commit, prefix = "program/")
    names = split(git(followed.repository, "ls-tree", "-r", "--name-only", commit, "--", prefix), '\n'; keepempty = false)
    return Dict(chopprefix(name, prefix) => read(`$REAL_GIT -C $(followed.repository) show $commit:$name`, String) for name in names)
end

"The files that `save` writes for a branch."
function read_saved_files(send, branch)
    mktempdir() do folder
        first(send("save", branch, folder)) == 0 || error("the branch $branch can not be saved")
        return Dict(relpath(joinpath(root, name), folder) => read(joinpath(root, name), String) for (root, _, names) in walkdir(folder) for name in names)
    end
end
