# The random comparison of two servers that share a program through git. Each one has a store and a copy of the repository of its own. An agent edits the
# program, commits it, and brings the commits of the other agent into its own copy. After this, both servers have the same program.

using Giulia: HASH_FILE, RequestException, answer_merge!

load_helpers("GitUse", "MergeComparison")

"An agent with a server, a copy of the repository, and the branch that it edits."
mutable struct Agent
    const server::Giulia.Server
    const folder::String
    branch::String
end

"Make random edits in two copies of a repository, and stop when the two servers do not have the same program after an exchange. Return how often each step came."
function compare_exchanges(random, step_count)
    counts = Dict(name => 0 for name in (:edits, :exchanges, :moves, :git_merges, :stops, :merges, :decisions, :new_branches, :commits))
    with_stores(3) do folder, ask, servers
        git(folder, "config", "receive.denyCurrentBranch", "ignore")
        git(folder, "commit", "-q", "--allow-empty", "-m", "start")
        mktempdir() do copies
            agents = map(enumerate(servers[1:2])) do (number, server)
                git(copies, "clone", "-q", folder, "copy$number")
                Agent(server, joinpath(copies, "copy$number"), "main")
            end
            for _ in 1:step_count
                agent = rand(random, agents)
                for _ in 1:rand(random, 1:6)
                    checked = Giulia.get_branch_state!(agent.server, agent.branch).checked
                    arguments, input = choose_random_edit(random, checked)
                    answer = ask_server(agent.server, arguments[1], agent.branch, arguments[2:end]...; input)
                    counts[:edits] += answer.is_good
                end
                rand(random) < 0.6 && continue
                exchange!(random, agent, counts)
                counts[:exchanges] += 1
                other = only(setdiff(agents, [agent]))
                exchange!(random, other, counts)
                exchange!(random, agent, counts)
                is_same_program(agent.server, other.server, agent.branch, other.branch) || error("the two servers do not have the same program")
            end
            # A server that comes later gets the same program, with each one that it was made from.
            exchange!(random, agents[1], counts)
            contains(ask(servers[3], "load", folder, "main", "main"), "\"skipped\"") && error("a commit has no program")
            is_same_program(agents[1].server, servers[3], agents[1].branch, "main") || error("a new store has another program")
            counts[:commits] = parse(Int, git(folder, "rev-list", "--count", "main"))
        end
    end
    return counts
end

"Commit the program of an agent, bring the commits of the other one into it, and send the result back."
function exchange!(random, agent, counts)
    (; server, folder) = agent
    send(arguments...) = (answer = ask_server(server, arguments...); answer.is_good ? answer.text : error("$(join(arguments, ' ')): $(answer.text)"))
    commit() = (send("save", agent.branch, folder); git(folder, "status", "--porcelain") == "" || commit_folder(folder))
    commit()
    # A commit without a change of the program.
    rand(random) < 0.2 && (write(joinpath(folder, basename(folder) * ".md"), string(rand(random, UInt32))); commit_folder(folder))
    git(folder, "fetch", "-q")
    base, own, other = (git(folder, "rev-parse", name) for name in (git(folder, "merge-base", "HEAD", "origin/main"), "HEAD", "origin/main"))
    get_hash(commit) = contains(git(folder, "ls-tree", "--name-only", commit), HASH_FILE) ? git(folder, "show", "$commit:$HASH_FILE") : ""
    if base != other && base != own && get_hash(base) != get_hash(own) != get_hash(other) != get_hash(base)
        # Both sides changed the program, so git must stop.
        contains(git(folder, "merge", "-q", "origin/main"; is_refused = true), "Merge conflict in $HASH_FILE") || error("git did not stop at the file $HASH_FILE")
        counts[:stops] += 1
        theirs = "theirs-$(counts[:stops])"
        send("load", folder, theirs, "MERGE_HEAD")
        if merge_branches!(random, server, theirs, agent.branch, counts)
            send("save", agent.branch, folder)
            commit_folder(folder, "merge")
        else
            # The agent takes the program of the other one.
            git(folder, "merge", "--abort")
            git(folder, "reset", "-q", "--hard", "origin/main")
            agent.branch = theirs
            counts[:new_branches] += 1
        end
    else
        counts[base == own ? :moves : :git_merges] += base != other
        git(folder, "merge", "-q", "--no-edit", "origin/main")
        send("load", folder, agent.branch)
    end
    git(folder, "push", "-q", "origin", "HEAD:main")
end

"Merge two branches, where an agent takes one of the two versions of each conflict. Return whether it could."
function merge_branches!(random, server, source, target, counts)
    resolutions = Resolutions()
    try
        answer_merge!(server, source, target, resolutions, typemax(Int))
    catch exception
        exception isa MergeException || exception isa EditException && contains(exception.message, "has another method") || rethrow()
        exception isa MergeException || return false
        resolutions, _ = choose_resolutions(random, filter(conflict -> conflict.part == PART_CONTENT, exception.conflicts))
        try
            answer_merge!(server, source, target, resolutions, typemax(Int))
        catch exception
            exception isa Union{EditException,MergeException,ReadException} || rethrow()
            return false
        end
        counts[:decisions] += 1
    end
    counts[:merges] += 1
    return true
end
