# The commits of a store in git after a kill: part 1 of step 1 of plan/pending/a-team-has-a-common-program.md.
#
#   make     A store of the server in the language gets a program with 300 files, and then random edits: other texts, new functions, new files, names,
#            moves, deletions and merges. After each one, `giulia save` gives the files of the version. The list of the commits that wait has them, with an
#            author, a time and a text.
#   kills    A process, the starter, makes the commits of the list with `git fast-import`. The probe kills git, or the starter, or both, at random
#            times or when git has a lock file, and starts the next starter at once, also when the git of the last one still runs. Another writer
#            commits a file outside of the program at random times. At the end, the probe compares each commit with the list, and with the version that `giulia load` finds for it in the store.
#   calls    One commit, where git dies before its first system call, before its second one, and so on, and then a second try.
#   streams  One commit, where the text for git ends after each line, with the command `done` and without it.
#   syncs    What git and the store write to the disk for sure before they answer, from the system calls.
#   costs    The time of a commit, with the settings of git and with a sync of all that it writes.
#
#   julia --startup-file=no --project probe/git-after-a-kill.jl make <folder> <functions> <edits> <seed>
#   julia --startup-file=no --project probe/git-after-a-kill.jl kills <folder> <name of a repository> <seed>
#   julia --startup-file=no --project probe/git-after-a-kill.jl calls <folder> <part> <parts>
#   julia --startup-file=no --project probe/git-after-a-kill.jl streams|syncs|costs <folder>
#
# `make` comes first. The folder must be on a disk for `syncs` and `costs`.
using Random: MersenneTwister
using SHA: sha1
using Giulia: close_database!, open_database, run_commands!, run_query!

const KIND, FOLDER = ARGS[1], abspath(ARGS[2])
const LIST_PATH = joinpath(FOLDER, "list.sqlite")
const PROGRAM_FOLDER = "program"             # the folder of the program in the repository
const STORE_WRITER = "store <store@example.com>"
const SYNC_ALL = ["-c", "core.fsync=all"]
get_median(values) = sort(values)[cld(length(values), 2)]

# ------------------------------------------------------------------------------------------------------------------------------------- git

"Run git in a repository, with a file as its input. Return the exit code, the signal, what it wrote, and its messages."
function run_git(repository, arguments...; input = "", settings = String[], prefix = String[])
    output, messages, path = IOBuffer(), IOBuffer(), isempty(input) ? devnull : tempname()
    isempty(input) || write(path, input)
    process = run(pipeline(ignorestatus(`$prefix git --git-dir $repository $settings $(collect(String, arguments))`); stdin = path, stdout = output, stderr = messages))
    isempty(input) || rm(path)
    return (; code = process.exitcode, signal = process.termsignal, output = String(take!(output)), messages = String(take!(messages)))
end

function ask_git(repository, arguments...; options...)
    result = run_git(repository, arguments...; options...)
    result.code == 0 && result.signal == 0 || error("git $(join(arguments, ' ')): $(result.messages)")
    return String(chomp(result.output))
end

"The newest commit of the branch `main`, or \"\"."
read_tip(repository) = (result = run_git(repository, "rev-parse", "--verify", "--quiet", "refs/heads/main"); String(chomp(result.output)))

"Make a repository with one commit of a person, who wrote a file outside of the program."
function make_repository(repository)
    rm(repository; recursive = true, force = true)
    run(`git init -q --bare -b main $repository`)
    write_note(repository, "The program of the team.\n")
end

"Commit a file outside of the program as another writer does. Return what git says."
function write_note(repository, text)
    tip = read_tip(repository)
    stream = "feature done\ncommit refs/heads/main\ncommitter Person <person@example.com> $(floor(Int, time())) +0000\ndata 4\nnote\n" *
             (isempty(tip) ? "" : "from $tip\n") * "M 100644 inline README.md\ndata $(sizeof(text))\n$text\ndone\n"
    return run_git(repository, "fast-import", "--quiet"; input = stream)
end

"""
The text for `git fast-import` that makes the commit of an entry of the list. The mark of the commit gives its number back. With `has_end`, git makes no commit
when a part of the text is missing.
"""
function make_stream(entry, parent, files; has_end = true)
    io = IOBuffer()
    has_end && print(io, "feature done\n")
    print(io, "commit refs/heads/main\nmark :1\nauthor ", entry.author, " ", entry.time, " +0100\ncommitter ", STORE_WRITER, " ", entry.time, " +0100\ndata ",
          sizeof(entry.text), "\n", entry.text, "\nfrom ", parent, "\n")
    for (name, text) in files
        path = "$PROGRAM_FOLDER/$name"
        text === nothing ? print(io, "D ", path, "\n") : print(io, "M 100644 inline ", path, "\ndata ", sizeof(text), "\n", text, "\n")
    end
    print(io, "get-mark :1\n")
    has_end && print(io, "done\n")
    return String(take!(io))
end

# ------------------------------------------------------------------------------------------------------------------------------------- the list

read_entry(database, number) = only((; author, time, text) for (author, time, text) in run_query!(database, "SELECT author, time, text FROM versions WHERE number = ?", number))

"The files that a version has in another way than the version before it. A file that went away has no text."
read_files(database, number) =
    [name => is_deleted == 1 ? nothing : text for (name, text, is_deleted) in run_query!(database, "SELECT name, text, is_deleted FROM files WHERE version = ? ORDER BY name", number)]

function open_list(path)
    database = open_database(path)
    run_commands!(database, "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; PRAGMA busy_timeout = 10000")
    return database
end

# ------------------------------------------------------------------------------------------------------------------------------------- make

"Edit the program of a store at random, and keep the files of each version. `names` has the functions with their files, and `roots` those that no function calls."
function make_versions(function_count, edit_count, seed)
    Base.include(Main, joinpath(dirname(@__DIR__), "test", "Setup.jl"))
    Base.invokelatest(Base.invokelatest(getglobal, Main, :load_helpers), "NewServerUse")
    Base.invokelatest(make_versions_with_server, function_count, edit_count, seed)
end

const TEXTS = ["round prices up, as the tax law says", "a name in \"quotes\", a \\ and a \$HOME", "the first line\n\nfrom: bob:main\ndone\ndata 3\nM 100644 inline x", "größer: ₄₁₂ → ∞\n",
               "# a line with a number sign\r\n", "one word"]
const AUTHORS = ["Alice <alice@example.com>", "Bob <bob@example.com>", "Zoë Müller <zoe@example.com>", "store of Alice <a+b@example.com>"]

function make_versions_with_server(function_count, edit_count, seed)
    random = MersenneTwister(seed)
    store, saved = joinpath(FOLDER, "store"), joinpath(FOLDER, "saved")
    foreach(mkpath, (store, saved))
    file_count = 300
    get_file(index) = "part_$(index % 20)/group_$(index % file_count).gl"
    bodies = Dict("work_$index" => index <= 2 ? "x + $index" : "x + $index + work_$(1 + index ÷ 2)(x)" for index in 1:function_count)
    files = Dict("work_$index" => get_file(index) for index in 1:function_count)
    roots = Set("work_$index" for index in function_count÷2+2:function_count)
    make_text(name) = "function $name(x::Int)\n    return $(bodies[name])\nend\n"
    groups = Dict{String,Vector{String}}()
    foreach(index -> push!(get!(groups, get_file(index), String[]), "work_$index"), 1:function_count)
    program = join("# group $file\n\n" * join(make_text(name) for name in groups[file]) for file in sort!(collect(keys(groups)))) *
              "# group tests.gl\n\n" * join("function test_work_$index()\n    return work_$index(1) > 0\nend\n" for index in 1:10)
    database = open_list(LIST_PATH)
    run_commands!(database, """
        CREATE TABLE versions (number INTEGER PRIMARY KEY, program INTEGER, author TEXT, time INTEGER, text TEXT, kind TEXT);
        CREATE TABLE files (version INTEGER, name TEXT, text TEXT, is_deleted INTEGER, PRIMARY KEY (version, name));""")
    counts, next_name = Dict{String,Int}(), function_count
    server = start_new_server(store; seed)
    try
        # The program of each branch, so that no edit must read it first.
        programs = Dict("main" => 1)
        function send(command, branch, arguments...; input = "")
            words = command in EDIT_COMMANDS ? [command, branch, "--from", string(programs[branch]), arguments...] : [command, branch, arguments...]
            code, answer = send_command(store, words...; input)
            code == 0 || error("$(join(words, ' ')): $answer")
            changed = command == "merge" ? arguments[1] : branch
            programs[changed] = parse(Int, match(r"\"program\": (\d+)", answer)[1])
            return answer
        end
        function add_version(number, kind)
            answer = send("save", "main", saved)
            get_names(field) = [String(found[1]) for found in eachmatch(r"\"([^\"]*)\"", match(Regex("\"$field\": \\[([^\\]]*)\\]"), answer)[1])]
            run_commands!(database, "BEGIN")
            run_query!(database, "INSERT INTO versions VALUES (?, ?, ?, ?, ?, ?)", number, parse(Int, match(r"\"program\": (\d+)", answer)[1]), rand(random, AUTHORS),
                       1766400000 + 60 * (number % 10^6), rand(random, TEXTS), kind)
            foreach(name -> run_query!(database, "INSERT INTO files VALUES (?, ?, ?, 0)", number, name, read(joinpath(saved, name), String)), get_names("written"))
            foreach(name -> run_query!(database, "INSERT INTO files VALUES (?, ?, '', 1)", number, name), get_names("deleted"))
            run_commands!(database, "COMMIT")
            counts[kind] = get(counts, kind, 0) + 1
        end
        send("set", "main"; input = program)
        add_version(0, "first")
        for number in 1:edit_count
            choice, names = rand(random), collect(keys(bodies))
            name = rand(random, sort!(names))
            change_body(name) = bodies[name] = replace(bodies[name], r"x \+ \d+" => "x + $(rand(random, 1:10^6))"; count = 1)
            if choice < 0.5
                change_body(name)
                send("set", "main", files[name]; input = make_text(name))
                add_version(number, "text")
            elseif choice < 0.62
                next_name += 1
                name = "work_$next_name"
                files[name] = rand(random) < 0.4 ? "new/group_$next_name.gl" : rand(random, sort!(unique(values(files))))
                bodies[name] = "x + $next_name + work_1(x)"
                push!(roots, name)
                send("set", "main", files[name]; input = "# Made by an agent: größer → ₄.\n" * make_text(name))
                add_version(number, "new function")
            elseif choice < 0.72
                # A function that no other one calls, and more often one of a small file, so that files go away.
                small = sort!([name for name in roots if startswith(files[name], "new/")])
                name = isempty(small) || rand(random) < 0.5 ? rand(random, sort!(collect(roots))) : rand(random, small)
                delete!(roots, name); delete!(bodies, name); delete!(files, name)
                send("delete", "main", name)
                add_version(number, "deletion")
            elseif choice < 0.8
                # The callers have the new name too, in their files.
                name = rand(random, sort!(filter(!=("work_1"), names)))
                next_name += 1
                new_name = "work_$next_name"
                name in roots && (delete!(roots, name); push!(roots, new_name))
                bodies[new_name] = pop!(bodies, name)
                foreach(caller -> bodies[caller] = replace(bodies[caller], "$name(" => "$new_name("), collect(keys(bodies)))
                files[new_name] = pop!(files, name)
                send("rename", "main", name, new_name)
                add_version(number, "name")
            elseif choice < 0.88
                files[name] = rand(random, sort!(unique(values(files))))
                send("move", "main", name, files[name])
                add_version(number, "move")
            else
                branch = "agent_$number"
                send("branch", branch, "main")
                other = rand(random, filter(!=(name), names))
                foreach(change_body, (name, other))
                send("set", branch, files[name]; input = make_text(name))
                send("set", "main", files[other]; input = make_text(other))
                add_version(number, "text")
                # The merge is a move of its own, with no other edit after it in the list.
                send("merge", branch, "main")
                run_query!(database, "UPDATE versions SET kind = 'text before a merge' WHERE number = ?", number)
                add_version(number + 10^6, "merge")
            end
        end
    finally
        kill(server, Base.SIGKILL)
        wait(server)
    end
    # The numbers of the list go from 1 on, in the order of the moves.
    order = sort!([number for (number,) in run_query!(database, "SELECT number FROM versions")]; by = number -> (number % 10^6, number))
    run_commands!(database, "BEGIN; ALTER TABLE versions RENAME TO old_versions; ALTER TABLE files RENAME TO old_files;
        CREATE TABLE versions (number INTEGER PRIMARY KEY, program INTEGER, author TEXT, time INTEGER, text TEXT, kind TEXT);
        CREATE TABLE files (version INTEGER, name TEXT, text TEXT, is_deleted INTEGER, PRIMARY KEY (version, name))")
    for (place, number) in enumerate(order)
        run_query!(database, "INSERT INTO versions SELECT ?, program, author, time, text, kind FROM old_versions WHERE number = ?", place, number)
        run_query!(database, "INSERT INTO files SELECT ?, name, text, is_deleted FROM old_files WHERE version = ?", place, number)
    end
    run_commands!(database, "DROP TABLE old_versions; DROP TABLE old_files; COMMIT; PRAGMA wal_checkpoint(TRUNCATE)")
    file_counts = [count for (count,) in run_query!(database, "SELECT COUNT(*) FROM files WHERE version > 1 GROUP BY version")]
    ((first_count, first_size),) = run_query!(database, "SELECT COUNT(*), SUM(LENGTH(text)) FROM files WHERE version = 1")
    println("$(length(order)) versions of a program with $function_count functions, ", join(("$kind $count" for (kind, count) in sort!(collect(counts); by = last, rev = true)), ", "))
    println("the first one has $first_count files with $(first_size ÷ 1000) kB; an edit changes $(get_median(file_counts)) files, at most $(maximum(file_counts))")
    close_database!(database)
end

# ------------------------------------------------------------------------------------------------------------------------------------- the starter

"""
The process that starts git. It makes the commits of the list from the first one that waits. It says on its output what it does. Before git starts, the list has the
parent of the commit, so a second try makes the same commit.
"""
function make_waiting_commits(repository, list_path)
    database = open_list(list_path)
    run_query!(database, "SELECT number, parent FROM waiting ORDER BY number LIMIT 1")
    say(words...) = (println(stdout, join(words, '\t')); flush(stdout))
    say("ready")
    readline(stdin) == "go" || return
    while true
        waiting = run_query!(database, "SELECT number, parent FROM waiting ORDER BY number LIMIT 1")
        isempty(waiting) && return say("end")
        ((number, parent),) = waiting
        entry, files = read_entry(database, number), read_files(database, number)
        if isempty(parent)
            parent = read_tip(repository)
            run_query!(database, "UPDATE waiting SET parent = ? WHERE number = ?", parent, number)
        end
        output, messages = IOBuffer(), IOBuffer()
        process = open(pipeline(ignorestatus(`git --git-dir $repository fast-import --quiet`); stdout = output, stderr = messages), "w")
        say("git", number, getpid(process))
        try
            write(process, make_stream(entry, parent, files))
        catch exception
            exception isa Base.IOError || rethrow()                  # git ended
        end
        close(process.in)
        wait(process)
        message, commit = String(take!(messages)), String(chomp(String(take!(output))))
        lock = match(r"Unable to create '([^']*\.lock)': File exists", message)
        is_made = process.termsignal == 0 && process.exitcode == 0
        if process.termsignal != 0
            say("killed", number)
            continue
        elseif lock !== nothing
            say("lock", number, lock[1])
            readline(stdin) == "go" || return
            continue
        elseif !is_made
            # The branch has another commit than the parent, or it moved while git worked. When it has this commit already, all is well.
            tip = read_tip(repository)
            if !isempty(commit) && run_git(repository, "merge-base", "--is-ancestor", commit, tip).code == 0
                is_made = true
                say("behind", number)
            elseif tip == parent
                say("again", number, replace(message, r"\s+" => " "))
                continue
            elseif isempty(ask_git(repository, "diff", "--name-only", parent, tip, "--", PROGRAM_FOLDER))
                run_query!(database, "UPDATE waiting SET parent = ? WHERE number = ?", tip, number)
                say("parent", number)
                continue
            else
                return say("fault", number, "another writer changed the program: " * replace(message, r"\s+" => " "))
            end
        end
        run_commands!(database, "BEGIN IMMEDIATE")
        run_query!(database, "INSERT INTO made VALUES (?, ?)", number, commit)
        run_query!(database, "DELETE FROM waiting WHERE number = ?", number)
        run_commands!(database, "COMMIT")
        say("made", number, commit)
    end
end

# ------------------------------------------------------------------------------------------------------------------------------------- kills

find_locks(repository) = [joinpath(folder, name) for (folder, _, names) in walkdir(repository) for name in names if endswith(name, ".lock")]
is_git(process_id, repository) = contains(try read("/proc/$process_id/cmdline", String) catch; "" end, repository)

function run_kills(name, seed)
    random = MersenneTwister(seed)
    repository, list_path = joinpath(FOLDER, "$name.git"), joinpath(FOLDER, "$name.sqlite")
    make_repository(repository)
    cp(LIST_PATH, list_path)
    database = open_list(list_path)
    run_commands!(database, """
        CREATE TABLE waiting (number INTEGER PRIMARY KEY, parent TEXT); CREATE TABLE made (number INTEGER PRIMARY KEY, commit_id TEXT);
        INSERT INTO waiting SELECT number, '' FROM versions""")
    start_starter() = open(`$(Base.julia_cmd()) --startup-file=no --project=$(dirname(@__DIR__)) $(@__FILE__) commit $FOLDER $repository $list_path`, "r+")
    starter, next_starter = start_starter(), start_starter()
    counts, lock_contents = Dict{String,Int}(), Dict{String,Int}()
    count!(what) = counts[what] = get(counts, what, 0) + 1
    durations, start_time, gits, targets, note_count = Float64[], 0.0, Int[], Set{String}(), 0
    try
        readline(starter)
        println(starter, "go")
        while true
            words = split(readline(starter), '\t')
            what = words[1]
            if what == "git"
                last_git = parse(Int, words[3])
                push!(gits, last_git)
                start_time = time()
                target = rand(random, ("git", "git at a lock file", "starter", "both", "", "", "", ""))
                isempty(target) && continue
                # Most kills hit git at work, and some come between the end of git and the change of the list.
                longest = 1.3 * (isempty(durations) ? 0.02 : get_median(last(durations, 50)))
                pause = longest * rand(random)
                if target == "git at a lock file"
                    # git holds these files for a very short time, so the signal goes out with no other work before it. The process was git a moment ago.
                    lock_path = joinpath(repository, "refs", "heads", "main.lock")
                    while is_git(last_git, repository)
                        any(_ -> (@ccall access(lock_path::Cstring, 0::Cint)::Cint) == 0, 1:200) || continue
                        ccall(:kill, Cint, (Cint, Cint), last_git, Base.SIGKILL)
                        break
                    end
                else
                    while time() - start_time < pause end
                end
                target in ("starter", "both") && kill(starter, Base.SIGKILL)
                target != "starter" && is_git(last_git, repository) && ccall(:kill, Cint, (Cint, Cint), last_git, Base.SIGKILL)
                count!("kill $target")
                push!(targets, target)
                if target in ("starter", "both")
                    wait(starter)
                    is_git(last_git, repository) && target == "starter" && count!("the git of the last starter still ran")
                    rand(random) < 0.2 && (note_count += write_note(repository, "note $(rand(random, UInt32))\n").code == 0)
                    starter, next_starter = next_starter, start_starter()
                    readline(starter)
                    println(starter, "go")
                end
            elseif what == "made"
                push!(durations, time() - start_time)
                foreach(empty!, (gits, targets))
                rand(random) < 0.03 && (note_count += write_note(repository, "note $(rand(random, UInt32))\n").code == 0)
            elseif what == "lock"
                count!("lock $(relpath(words[3], repository)), after a kill of $(issubset(targets, ["starter"]) ? "the starter alone" : "git")")
                # The git of a starter that died can still run, and then the lock is its own.
                while any(process_id -> is_git(process_id, repository), gits) end
                ispath(words[3]) || count!("the lock went away without help")
                for lock in find_locks(repository)
                    content = strip(read(lock, String))
                    kind = isempty(content) ? "empty" : content == read_tip(repository) ? "the commit that the branch has" : "a commit that the branch does not have"
                    lock_contents["$(basename(lock)): $kind"] = get(lock_contents, "$(basename(lock)): $kind", 0) + 1
                    rm(lock)
                end
                println(starter, "go")
            elseif what == "end"
                break
            elseif what in ("behind", "parent", "again", "killed")
                count!(Dict("behind" => "the branch had the commit under a commit of the other writer", "parent" => "a new parent, because the other writer was faster",
                            "again" => "git refused, and the branch was as before", "killed" => "the starter saw that git died")[what])
            else
                error("the starter says: $(join(words, ' '))")
            end
        end
    finally
        foreach(process -> kill(process, Base.SIGKILL), (starter, next_starter))
    end
    kill_count = sum(get(counts, "kill $target", 0) for target in ("git", "git at a lock file", "starter", "both"))
    println("$name: $kill_count kills in $(length(durations)) commits, and $note_count commits of the other writer; a commit takes $(round(1000get_median(durations); digits = 1)) ms from the start of git to the end of the change of the list")
    foreach(((what, count),) -> println("  ", lpad(count, 5), "  ", what), sort!(collect(counts)))
    foreach(((what, count),) -> println("  ", lpad(count, 5), "  content of a lock file: ", what), sort!(collect(lock_contents)))
    remains = [name for (_, _, names) in walkdir(repository) for name in names if startswith(name, "tmp_") || startswith(name, "fast_import_crash")]
    println("  files that the kills left in the repository: ", length(remains))
    close_database!(database)
    compare_commits(name, repository, list_path)
end

# ------------------------------------------------------------------------------------------------------------------------------------- the comparison

compute_blob_name(text) = bytes2hex(sha1("blob $(sizeof(text))\0$text"))

"""
Compare the commits of a repository with the list: one commit for each entry, in the order of the list, with its author, its time and its text, and with exactly
the files of its version. Then let the store load the newest commit, and compare the version that it finds for each commit.
"""
function compare_commits(name, repository, list_path)
    database = open_list(list_path)
    faults = String[]
    commits = split(ask_git(repository, "log", "--first-parent", "--reverse", "--format=%H", "--committer=store@example.com", "main"), '\n'; keepempty = false)
    numbers = [number for (number,) in run_query!(database, "SELECT number FROM versions ORDER BY number")]
    made = [commit for (commit,) in run_query!(database, "SELECT commit_id FROM made ORDER BY number")]
    commits == made || push!(faults, "git has $(length(commits)) commits of the program, and the list has $(length(made)), or their order differs")
    length(commits) == length(numbers) || push!(faults, "git has $(length(commits)) commits for $(length(numbers)) versions")
    blobs = Dict{String,String}()
    for (number, commit) in zip(numbers, commits)
        entry = read_entry(database, number)
        for (file, text) in read_files(database, number)
            text === nothing ? delete!(blobs, "$PROGRAM_FOLDER/$file") : (blobs["$PROGRAM_FOLDER/$file"] = compute_blob_name(text))
        end
        found = Dict(name => words[3] for (words, name) in ((split(first(parts)), last(parts)) for parts in
                     split.(split(ask_git(repository, "ls-tree", "-r", "-z", String(commit), "--", PROGRAM_FOLDER), '\0'; keepempty = false), '\t')))
        found == blobs || push!(faults, "the commit of version $number has other files")
        content = run_git(repository, "cat-file", "commit", String(commit)).output
        head, text = split(content, "\n\n"; limit = 2)
        text == entry.text || push!(faults, "the commit of version $number has another text")
        contains(head, "\nauthor $(entry.author) $(entry.time) +0100\n") && contains(head, "\ncommitter $STORE_WRITER $(entry.time) +0100") ||
            push!(faults, "the commit of version $number has another author or another time")
    end
    check = run_git(repository, "fsck", "--full", "--strict", "--no-dangling")
    check.code == 0 || push!(faults, "git fsck: $(check.messages)")
    println("  $(length(commits)) commits compared with the list, ", isempty(faults) ? "each one is equal" : "faults: $(join(first(faults, 10), "; "))")
    close_database!(database)
    Base.include(Main, joinpath(dirname(@__DIR__), "test", "Setup.jl"))
    Base.invokelatest(Base.invokelatest(getglobal, Main, :load_helpers), "NewServerUse")
    Base.invokelatest(compare_versions, name, repository, list_path)
    isempty(faults) || exit(1)
end

"Let a copy of the store load the newest commit of a repository. Compare the version that it finds for each commit with that of the list."
function compare_versions(name, repository, list_path)
    store, clone = joinpath(FOLDER, "$name-store"), joinpath(FOLDER, "$name-clone")
    mkdir(store)
    for file in readdir(joinpath(FOLDER, "store"))
        path = joinpath(FOLDER, "store", file)
        issocket(path) || cp(path, joinpath(store, file))
    end
    run(`git clone -q $repository $clone`)
    server = start_new_server(store)
    try
        code, answer = send_command(store, "load", joinpath(clone, PROGRAM_FOLDER), "from_git")
        code == 0 || error("load: $answer")
        contains(answer, "skipped") && error("load: $answer")
    finally
        kill(server, Base.SIGKILL)
        wait(server)
    end
    list, database = open_list(list_path), open_database(joinpath(store, "store.sqlite"))
    found = Dict(id => program for (id, program) in run_query!(database, "SELECT id, program FROM commits"))
    expected = run_query!(list, "SELECT made.commit_id, versions.program FROM made JOIN versions ON versions.number = made.number")
    differences = count(((commit, program),) -> get(found, commit, 0) != program, expected)
    println("  the store finds its own version for $(length(expected) - differences) of $(length(expected)) commits")
    foreach(close_database!, (list, database))
    foreach(folder -> rm(folder; recursive = true), (store, clone))
    differences == 0 || exit(1)
end

# ------------------------------------------------------------------------------------------------------------------------------------- calls, streams

"A repository with the first versions of the list, and the entry of the next one, which changes some files."
function prepare_commit(name)
    repository = joinpath(FOLDER, "$name.git")
    make_repository(repository)
    database = open_list(LIST_PATH)
    ((number,),) = run_query!(database, "SELECT version FROM files WHERE version BETWEEN 2 AND 200 GROUP BY version ORDER BY SUM(is_deleted) > 0 DESC, COUNT(*) BETWEEN 3 AND 8 DESC, version LIMIT 1")
    for before in 1:number-1
        ask_git(repository, "fast-import", "--quiet"; input = make_stream(read_entry(database, before), read_tip(repository), read_files(database, before)))
    end
    entry, files = read_entry(database, number), read_files(database, number)
    close_database!(database)
    ask_git(repository, "repack", "-adq")
    return repository, entry, files
end

"""
Let git die before each one of its system calls, and then try again as the starter does. The second try must give the commit of a git that nobody killed. A lock file must go
away first.
"""
function run_calls(part, part_count)
    base, entry, files = prepare_commit("calls-$part")
    parent = read_tip(base)
    stream = make_stream(entry, parent, files)
    whole = joinpath(FOLDER, "calls-$part-whole.git")
    cp(base, whole; force = true)
    expected = ask_git(whole, "fast-import", "--quiet"; input = stream)
    trace = joinpath(FOLDER, "calls-$part.trace")
    cp(base, whole; force = true)
    run_git(whole, "fast-import", "--quiet"; input = stream, prefix = ["strace", "-f", "-qq", "-o", trace])
    # `strace` counts the calls of each kind in each process apart, so a place is a kind and a number.
    call_counts = Dict{Tuple{String,String},Int}()
    for found in eachmatch(r"^(\d+) +(\w+)\("m, read(trace, String))
        call_counts[(found[1], found[2])] = get(call_counts, (found[1], found[2]), 0) + 1
    end
    kinds = Dict{String,Int}()
    foreach((((_, kind), count),) -> kinds[kind] = max(get(kinds, kind, 0), count), call_counts)
    places = [(kind, number) for kind in sort!(collect(keys(kinds))) for number in 1:kinds[kind]]
    results, locks = Dict{String,Int}(), Dict{String,Int}()
    for (kind, number) in places[part:part_count:end]
        repository = joinpath(FOLDER, "calls-$part-one.git")
        cp(base, repository; force = true)
        first_try = run_git(repository, "fast-import", "--quiet"; input = stream, prefix = ["strace", "-f", "-o", trace, "-e", "inject=$kind:signal=SIGKILL:when=$number"])
        has_moved = read_tip(repository) != parent
        second_try = run_git(repository, "fast-import", "--quiet"; input = stream)
        left = [relpath(lock, repository) * (filesize(lock) == 0 ? ", empty" : ", with $(strip(read(lock, String)) == expected ? "this commit" : "another text")") for lock in find_locks(repository)]
        if !isempty(left)
            foreach(rm, find_locks(repository))
            foreach(name -> locks[name] = get(locks, name, 0) + 1, left)
            second_try = run_git(repository, "fast-import", "--quiet"; input = stream)
        end
        is_good = second_try.code == 0 && read_tip(repository) == expected && run_git(repository, "fsck", "--full", "--strict", "--no-dangling").code == 0
        result = string(is_good ? "good" : "WRONG", first_try.signal == 0 && first_try.code == 0 ? (contains(read(trace, String), "killed by SIGKILL") ? ", only the second process of git died" : ", no process died") : has_moved ? ", the branch had the commit" : ", the branch was as before",
                        isempty(left) ? "" : ", with a lock file")
        results[result] = get(results, result, 0) + 1
        rm(repository; recursive = true)
    end
    foreach(folder -> rm(folder; recursive = true), (base, whole))
    println("calls $part of $part_count, a commit of $(length(files)) files; the two processes of git make $(sum(values(call_counts))) system calls, of $(length(places)) places")
    foreach(((what, count),) -> println("  ", lpad(count, 4), "  ", what), sort!(collect(results)))
    foreach(((what, count),) -> println("  ", lpad(count, 4), "  lock file ", what), sort!(collect(locks)))
end

"Give git the first lines of the text of a commit, as it gets them when the starter dies, for each number of lines."
function run_streams()
    base, entry, files = prepare_commit("streams")
    parent, expected_files = read_tip(base), length(files)
    for has_end in (true, false)
        stream = make_stream(entry, parent, files; has_end)
        places = [0; findall('\n', stream)]
        whole = joinpath(FOLDER, "streams-whole.git")
        cp(base, whole; force = true)
        expected = ask_git(whole, "fast-import", "--quiet"; input = stream)
        chosen = length(places) > 400 ? unique([places[1:150]; places[151:length(places)÷250+1:end-100]; places[end-99:end]]) : places
        counts = Dict("no commit" => 0, "the right commit" => 0, "A WRONG COMMIT" => 0)
        for place in chosen
            repository = joinpath(FOLDER, "streams-one.git")
            cp(base, repository; force = true)
            run_git(repository, "fast-import", "--quiet"; input = stream[1:place])
            tip = read_tip(repository)
            counts[tip == parent ? "no commit" : tip == expected ? "the right commit" : "A WRONG COMMIT"] += 1
        end
        println("a text of $(length(places) - 1) lines for $expected_files files, cut at $(length(chosen)) places, ", has_end ? "with `done`" : "without `done`", ": ",
                join(("$count $what" for (what, count) in sort!(collect(counts))), ", "))
    end
end

# ------------------------------------------------------------------------------------------------------------------------------------- the disk

"The syncs and the writes that count for a crash of the computer, from the system calls of a commit and of an edit in the store."
function run_syncs()
    base, entry, files = prepare_commit("syncs")
    stream = make_stream(entry, read_tip(base), files)
    for (name, settings) in ("the settings of git" => String[], "core.fsync=all" => SYNC_ALL)
        repository, trace = joinpath(FOLDER, "syncs-one.git"), joinpath(FOLDER, "syncs.trace")
        cp(base, repository; force = true)
        run_git(repository, "fast-import", "--quiet"; input = stream, settings, prefix = ["strace", "-f", "-y", "-qq", "-e", "trace=fsync,fdatasync,sync_file_range", "-o", trace])
        synced = [replace(match(r"<([^>]*)>", line)[1], repository * "/" => "", r"[0-9a-f]{2}/tmp_obj_\w+" => "xx/tmp_obj", r"tmp_pack_\w+" => "tmp_pack") for line in readlines(trace) if contains(line, "sync")]
        counts = Dict(file => count(==(file), synced) for file in unique(synced))
        println("$name: ", isempty(counts) ? "no sync" : join(("$file $count" for (file, count) in sort!(collect(counts))), ", "))
    end
    Base.include(Main, joinpath(dirname(@__DIR__), "test", "Setup.jl"))
    Base.invokelatest(Base.invokelatest(getglobal, Main, :load_helpers), "NewServerUse", "Example")
    Base.invokelatest(count_store_syncs)
end

"The syncs of the server while it answers 20 edits."
function count_store_syncs()
    store, trace = mktempdir(FOLDER), joinpath(FOLDER, "store.trace")
    server = open(pipeline(`strace -f -y -qq -e trace=fsync,fdatasync,sync_file_range -o $trace $(get_server_program()) start $store`; stderr))
    try
        startswith(readline(server), "The server is ready.") || error("the server did not start")
        send_command(store, "set", "main"; input = Main.EXAMPLE)
        sleep(2)
        count_syncs() = (names = [basename(found[1]) for found in eachmatch(r"sync\(\d+<([^>]*)>", read(trace, String))]; Dict(name => count(==(name), names) for name in unique(names)))
        describe(counts, others) = join(("$name $(count - get(others, name, 0))" for (name, count) in sort!(collect(counts)) if count > get(others, name, 0)), ", ")
        before = count_syncs()
        for index in 1:20
            send_command(store, "set", "main"; input = "function wrap(position::Int)\n    return position - $index\nend\n")
        end
        after = count_syncs()
        sleep(3)
        println("the store: syncs while it answers 20 edits: $(describe(after, before)); in the 3 s after them: $(describe(count_syncs(), after))")
    finally
        foreach(process -> ccall(:kill, Cint, (Cint, Cint), process.id, Base.SIGKILL), list_process_tree(getpid(server)))
        kill(server, Base.SIGKILL)
        wait(server)
    end
end

"Write a file or the names of a folder to the disk for sure."
function sync_file(path)
    file = @ccall open(path::Cstring, 0::Cint)::Cint
    file >= 0 && (@ccall fsync(file::Cint)::Cint) == 0 || error("can not sync $path")
    @ccall close(file::Cint)::Cint
end

"The time of the first commit, and the median time of the next ones, with one starter that waits for git."
function run_costs()
    database = open_list(LIST_PATH)
    numbers = [number for (number,) in run_query!(database, "SELECT number FROM versions ORDER BY number")]
    streams = [(read_entry(database, number), read_files(database, number)) for number in numbers]
    println("load of the machine: ", round(Sys.loadavg()[1]; digits = 1))
    # The log of the store after a small edit, as the store writes it.
    log = joinpath(FOLDER, "costs.log")
    log_times = [(open(file -> write(file, zeros(UInt8, 100_000)), log, "a"); @elapsed sync_file(log)) for _ in 1:100]
    println("a sync of a file after 100 kB more: median $(round(1000get_median(log_times); digits = 1)) ms, largest $(round(1000maximum(log_times); digits = 1)) ms")
    for (name, settings) in ("the settings of git" => String[], "core.fsync=all" => SYNC_ALL, "core.fsync=all, and a sync of the folder of the branch" => SYNC_ALL)
        repository = joinpath(FOLDER, "costs.git")
        rm(repository; recursive = true, force = true)
        make_repository(repository)
        times, parent_times = Float64[], Float64[]
        for (entry, files) in streams
            push!(parent_times, @elapsed parent = read_tip(repository))
            stream = make_stream(entry, parent, files)
            push!(times, @elapsed begin
                ask_git(repository, "fast-import", "--quiet"; input = stream, settings)
                contains(name, "folder") && sync_file(joinpath(repository, "refs", "heads"))
            end)
        end
        has_numbers = [any(file -> first(file) == "numbers", files) for (_, files) in streams[2:end]]
        median_of(chosen) = round(1000get_median(times[2:end][chosen]); digits = 1)
        count_files() = sum(length(names) for (_, _, names) in walkdir(joinpath(repository, "objects")))
        println("$name: the first commit $(round(1000times[1]; digits = 1)) ms; $(length(times) - 1) more commits, median $(median_of(trues(length(times) - 1))) ms, ",
                "largest $(round(1000maximum(times[2:end]); digits = 1)) ms; without the file `numbers` $(median_of(.!has_numbers)) ms, with it $(median_of(has_numbers)) ms; ",
                "the read of the parent $(round(1000get_median(parent_times); digits = 1)) ms")
        before, before_size = count_files(), parse(Int, split(read(`du -sk $repository`, String))[1])
        time = @elapsed ask_git(repository, "gc", "--quiet")
        println("  the repository has $before files of objects with $before_size kB, and after `git gc`, which takes $(round(time; digits = 2)) s, $(count_files()) files with ",
                split(read(`du -sk $repository`, String))[1], " kB")
        rm(repository; recursive = true)
    end
end

if KIND == "make"
    make_versions(parse.(Int, ARGS[3:5])...)
elseif KIND == "commit"
    make_waiting_commits(ARGS[3], ARGS[4])
elseif KIND == "kills"
    run_kills(ARGS[3], parse(Int, ARGS[4]))
elseif KIND == "calls"
    run_calls(parse.(Int, ARGS[3:4])...)
elseif KIND == "streams"
    run_streams()
elseif KIND == "syncs"
    run_syncs()
elseif KIND == "costs"
    run_costs()
else
    error("the kinds are make, kills, calls, streams, syncs and costs")
end
