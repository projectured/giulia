# The random comparison of small merges through git. Two servers in the language share four branches through a git repository, and a third one has all four
# branches itself. Each merge gives the same answer and the same program in both ways.

load_helpers("GitUse", "NewServerUse", "SmallMergeComparison", "VersionModel")

"""
A branch: the server whose agents edit it, the folder with its files, and its last commit. Each edit of a branch also changes a constant with the name of the
branch, so that two programs seldom have the same files.
"""
mutable struct GitBranch
    const name::String
    const owner::Int
    const folder::String
    commit::String
    is_committed::Bool                                               # whether the commit has the program of the branch
end

make_mark(branch, step) = "const $(uppercase(branch.name)) = $step"

"""
An answer without the numbers, which come from chance. Two stores can give one small number to two things, and then the load gives one of them another number.
"""
function make_plain(answer)
    text = replace(sort_results(replace(remove_versions(remove_small_numbers(answer)), r"\"program\": \d+" => "", r"\"(compiled|ran)_count\": \d+" => "", r"^# program \d+" => "")),
                   r"(, )?\{\"slot\": \"[^\"]*\", \"change\": \"renumbered\"[^{}]*\}" => "")
    return replace(text, "[, " => "[")
end

"""
Make random edits, small merges and full merges. Return how many steps of each kind there were. With `has_all_commits`, each program gets a commit, and each merge
is compared with that of the third server. Without it, only some programs get one, and only the files are compared.
"""
function compare_git_merges(random, step_count; has_all_commits = rand(random) < 0.7)
    counts = Dict(name => 0 for name in (:different, :edits, :small, :known, :full, :conflicts, :groups, :commits, :loads, :marks, :collects, :lines, :copies, :same_files))
    with_folders(action, count, folders = String[]) = length(folders) == count ? action(folders) : mktempdir(folder -> with_folders(action, count, [folders; folder]))
    with_folders(5) do folders
        seeds = rand(random, 1:1_000_000, 3)
        with_new_server(folders[1]; seed = seeds[1]) do left
            with_new_server(folders[2]; seed = seeds[2]) do right
                with_new_server(folders[3]; seed = seeds[3]) do single
                    make_git_steps!(counts, random, step_count, [left, right], single, folders[4], folders[5], has_all_commits)
                    # Each store gives its versions their own numbers, and none of them means two things there.
                    foreach(check_store_versions, folders[1:3])
                end
            end
        end
    end
    return counts
end

function make_git_steps!(counts, random, step_count, servers, single, repository, copy_folder, has_all_commits)
    hashes = Set{String}()                                           # the files `hash` of all commits
    waiting_commits = (Tuple{GitBranch,String}[], Tuple{GitBranch,String}[])      # for each server, the commits of the other one that it does not have
    has_same_files = Ref(false)                                      # whether two programs have the same files, so that git can not tell which one an entry names
    name_count = Ref(4)
    function fail(message)
        counts[:different] += 1
        println(message)
    end
    function ask(server, arguments...; input = "")
        if rand(random) < 0.2
            counts[:collects] += 1
            code, answer = servers[server]("collect")
            code == 0 || fail("a collect gives $answer")
        end
        return last(servers[server](arguments...; input))
    end
    "Send a command to the server of a branch, and to the one that has all branches. Return the answer of the first one."
    function ask_both(branch, arguments...; input = "")
        answer = ask(branch.owner, arguments...; input)
        has_all_commits || return answer
        other = last(single(arguments...; input))
        make_plain(answer) == make_plain(other) || fail("through git, $(join(arguments, ' ')) gives\n$(answer)and in one store\n$other")
        return answer
    end
    "Write the program of a branch into its folder, and commit it with the commits that it was made from."
    function commit!(branch, message, parents...)
        answer = ask(branch.owner, "save", branch.name, branch.folder)
        startswith(answer, "{\"program\"") || return fail("save $(branch.name) gives $answer")
        git(branch.folder, "add", "-A")
        tree = git(branch.folder, "write-tree")
        words = [word for parent in unique([branch.commit; parents...]) if parent != "" for word in ("-p", parent)]
        branch.commit = git(branch.folder, "commit-tree", tree, words..., "-m", message)
        git(branch.folder, "reset", "-q", "--soft", branch.commit)
        branch.is_committed = true
        push!(waiting_commits[3-branch.owner], (branch, branch.commit))
        hash = strip(read(joinpath(branch.folder, "hash"), String))
        has_same_files[] |= hash in hashes
        push!(hashes, hash)
        counts[:commits] += 1
        path = joinpath(branch.folder, "origins")
        for line in (isfile(path) ? eachline(path) : ())
            counts[:lines] += 1
            last(split(line, ' ')) in hashes || fail("the file `origins` of $(branch.name) names a program that git does not have: $line")
        end
    end
    """
    Bring the commits of the other server into a server, and compare the files that it gives for the last one of a branch. The commits come in the order in which
    they were made, but in any order when only the files are compared. Then one load can bring many commits, and a program can come after one that was made from it.
    """
    function load!(server)
        commits = has_all_commits ? copy(waiting_commits[server]) : shuffle(random, waiting_commits[server])
        empty!(waiting_commits[server])
        for (branch, commit) in commits
            counts[:loads] += 1
            answer = ask(server, "load", branch.folder, branch.name, commit)
            contains(answer, "\"program\"") && !contains(answer, "\"skipped\"") || fail("load $(branch.name) gives $answer")
            if commit == branch.commit && rand(random) < 0.3
                counts[:copies] += 1
                foreach(path -> rm(path; recursive = true), readdir(copy_folder; join = true))
                ask(server, "save", branch.name, copy_folder)
                files, others = (Dict(name => read(joinpath(folder, name), String) for name in readdir(folder) if name != ".git") for folder in (copy_folder, branch.folder))
                is_last = git(branch.folder, "status", "--porcelain") == ""
                !is_last || files == others || fail("the other store gives other files for $(branch.name): $files\nand not\n$others")
            end
        end
    end

    git(repository, "init", "-q", "-b", "start")
    names = [Symbol("f$index") for index in 1:4]
    first_input = STRUCTS * join((make_text(name, (; number = 1, called = nothing)) for name in names), "\n") * "\nconst A = 0\nconst B = 0\nconst C = 0\nconst D = 0"
    for server in (servers[1], single)
        # The first edit makes the branch `main`.
        contains(last(server("set", "main"; input = first_input)), "\"program\"") || error("the first program is wrong")
        server("branch", "a", "main")
    end
    start = GitBranch("a", 1, repository, "", false)
    commit!(start, "start")
    foreach(empty!, waiting_commits)
    branches = map(zip(("a", "b", "c", "d"), (1, 1, 2, 2))) do (name, owner)
        folder = joinpath(repository, "copy-$name")
        git(repository, "worktree", "add", "-q", "--detach", folder, start.commit)
        name == "a" || single("branch", name, "a")
        owner == 1 ? name == "a" || servers[1]("branch", name, "a") : servers[2]("load", folder, name, start.commit)
        return GitBranch(name, owner, folder, start.commit, true)
    end
    foreach(branch -> push!(waiting_commits[3-branch.owner], (branch, branch.commit)), branches)
    for step in 1:step_count
        source, target = shuffle(random, branches)[1:2]
        kind = rand(random)
        texts = read_functions(ask(target.owner, "show", target.name))
        parents, is_changed = String[], true
        if kind < 0.45
            counts[:edits] += 1
            groups = String[]
            if isempty(texts) || rand(random) < 0.2
                # Each new function has a group of its own. Two functions that two branches put at one place get their order from chance.
                name = Symbol("f", name_count[] += 1)
                push!(groups, "$name.gl")
            else
                name = rand(random, sort!(collect(keys(texts))))
                rand(random) < 0.15 && (ask_both(target, "delete", target.name, make_reference(name)); name = nothing)
            end
            older = name === nothing ? [] : sort!(filter(other -> get_age(other) < get_age(name), collect(keys(texts))))
            text = name === nothing ? "" : make_text(name, (; number = rand(random, 1:3), called = isempty(older) || rand(random) < 0.7 ? nothing : rand(random, older)))
            answer = ask_both(target, "set", target.name, groups...; input = "$text\n$(make_mark(target, step))")
            contains(answer, "\"program\"") || fail("the edit of $(target.name) gives $answer")
        else
            source.owner == target.owner || load!(target.owner)
            if kind < 0.82 || rand(random) < 0.5
                ask_both(target, "set", target.name; input = make_mark(target, step))
                target.is_committed = false
                rand(random) < 0.5 && commit!(target, "mark $step")
            end
            others = read_functions(ask(target.owner, "show", source.name))
            before = read_program(ask, target.owner, target.name)
            if kind < 0.75 && !isempty(others)
                counts[:small] += 1
                chosen = unique(rand(random, sort!(collect(keys(others))), rand(random, 1:2)))
                words = ["--only"; make_reference.(chosen); [option for option in ("--with-used", "--replace") if rand(random) < 0.2]]
            elseif kind < 0.82
                counts[:known] += 1
                words = ["--known"]
            else
                counts[:full] += 1
                words = String[]
                # The merge gets the commit of the source as a parent, so this one must have its program.
                source.is_committed || commit!(source, "before step $step")
            end
            answer = ask_both(target, "merge", source.name, target.name, words..., "--all")
            if contains(answer, "\"conflicts\"")
                slots = [find_name(found["name"], found["index"]) for found in eachmatch(r"\{\"slot\": \"(?:length\(S(?<index>\d+)\)|(?<name>\w+)\((?:Int)?\))\", \"part\"", answer)]
                counts[:conflicts] += length(slots)
                texts = Dict(name => make_text(name, (; number = Int(hash((step, name)) % 3 + 1), called = nothing)) for name in slots)
                # Only one branch edits a mark, so the newer one holds.
                input = ""
                for (name, from, into) in eachmatch(r"\{\"slot\": \"([A-D])\", \"part\": \"content\", \"from\": \"const [A-D] = (\d+)\", \"into\": \"const [A-D] = (\d+)\"", answer)
                    counts[:marks] += 1
                    input *= "const $name = $(max(parse(Int, from), parse(Int, into)))\n"
                end
                # When only one side deleted a group, the text of its function can not decide about it. So the function and the group go.
                groups = [Symbol(found[1]) for found in eachmatch(r"\{\"slot\": \"(f\d+)\.gl\", \"part\": \"content\"", answer)]
                counts[:groups] += length(groups)
                input *= join((texts[name] for name in slots if !(name in groups)), "\n")
                removed = [word for name in groups for word in (name in slots ? (make_reference(name), "$name.gl") : ("$name.gl",))]
                answer = ask_both(target, "merge", source.name, target.name, removed..., words..., "--all", "-"; input)
            end
            contains(answer, "\"program\"") && !contains(answer, "\"conflicts\"") || fail("the merge of $(source.name) into $(target.name) with $words gives $answer")
            after = read_program(ask, target.owner, target.name)
            is_changed = after != before
            if is_changed && after == read_program(ask, target.owner, source.name)
                # The branch has all edits of the target already, so git only moves too.
                target.commit, target.is_committed = source.commit, true
                push!(waiting_commits[3-target.owner], (target, target.commit))
                git(target.folder, "reset", "-q", "--hard", target.commit)
                is_changed = false
            end
            isempty(words) && push!(parents, source.commit)
        end
        ask_both(target, "show", target.name)
        target.is_committed &= !is_changed
        !target.is_committed && (has_all_commits || rand(random) < 0.4 || !isempty(parents)) && commit!(target, "step $step", parents...)
        # The files stay right when two programs have the same ones, but a merge can start from the other one of the two.
        has_same_files[] && has_all_commits && return counts[:same_files] += 1
        counts[:different] > 0 && return println("in step $step: $(source.name) $(target.name)")
    end
end

read_program(ask, server, branch) = match(r"^# program (\d+)", ask(server, "show", branch))[1]
