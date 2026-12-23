# The random comparison of a git branch with the moves of the branch that it follows. A trigger in the database notes each move, in the transaction of the move. At
# the end, git must have one commit for each of them, in their order, with the files of the program and its text.

load_helpers("GitBranchUse")

"The state of a round: what sends a command, the clone of the other writer, and what came until now."
mutable struct MoveRound
    const random::MersenneTwister
    const followed::FollowedStore
    const clone::String
    process::Base.Process
    count::Int                               # each edit has a text and a value of its own
    const messages::Dict{Int,String}         # the text of each program whose request got its answer
    const counts::Dict{Symbol,Int}
end

count_step!(round, name) = round.counts[name] = get(round.counts, name, 0) + 1
send(round, arguments...; options...) = send_command(round.followed.folder, arguments...; options...)

"Send a command that must have a good answer."
function ask(round, arguments...; options...)
    code, answer = send(round, arguments...; options...)
    code == 0 || error("$(join(arguments, ' ')): $answer")
    return answer
end

"The number of the program of `main`, for a request that starts from it while others move the branch."
find_newest_program(round) = string(only(only(run_store_query(round.followed.folder, "SELECT program FROM branches WHERE name = 'main'"))))

"Edit a branch with a text of its own. The answer can miss when the test stopped a process."
function edit!(round, branch = "main"; is_sure = false)
    number = round.count += 1
    group = "part$(rand(round.random, 1:4)).gl"
    message = "edit $number"
    code, answer = send(round, "set", branch, group, "--message", message; input = "const VALUE_$(rand(round.random, 1:12)) = $number")
    code == 0 ? note_move!(round, branch, answer, message) : is_sure ? error(answer) : note_lost_answer!(round, answer)
    return answer
end

function note_move!(round, branch, answer, message)
    branch == "main" && (round.messages[read_program(answer)] = message)
    has_wrong_reason(round.followed, answer) && error("the commits wait for a commit of the store: $answer")
    contains(answer, "waiting_commits") && count_step!(round, :waits)
end

"A request without its answer: the test stopped its process. Each other reason is a fault."
function note_lost_answer!(round, answer)
    contains(answer, "ended with the signal 9") || error("a request without a reason to fail: $answer")
    count_step!(round, :lost_answers)
end

"Edit another branch, and merge it with all its edits or with one definition."
function merge!(round)
    ask(round, "branch", "agent$(round.count += 1)", "main")
    agent = "agent$(round.count)"
    ask(round, "set", agent, "$agent.gl"; input = "const OWN_$(round.count) = 1\nconst MORE_$(round.count) = 2")
    rand(round.random) < 0.5 && edit!(round)
    message = "merge $(round.count += 1)"
    options = rand(round.random) < 0.3 ? ["--only", last(split(agent, "agent")) |> number -> "OWN_$number"] : []
    # The commit of a small merge names its source in the file `origins` when git has the program of the source.
    isempty(options) || mktempdir(folder -> ask(round, "save", agent, folder))
    code, answer = send(round, "merge", agent, "main", options..., "--message", message)
    code == 0 ? note_move!(round, "main", answer, message) : note_lost_answer!(round, answer)
    ask(round, "delete-branch", agent)
    count_step!(round, :merges)
end

"Let some agents edit the branch at the same time."
function edit_together!(round)
    numbers = [round.count += 1 for _ in 1:5]
    program = find_newest_program(round)
    answers = asyncmap(numbers; ntasks = 5) do number
        send_request(round.followed.folder, ["set", "main", "--from", program, "agent$number.gl", "--message", "edit $number"], "const AGENT_$number = 1")
    end
    for (number, (code, answer)) in zip(numbers, answers)
        code == 0 ? note_move!(round, "main", answer, "edit $number") : note_lost_answer!(round, answer)
    end
    count_step!(round, :together)
end

"Stop a client at a random time, and the server then stops the process of its request."
function stop_client!(round)
    folder = round.followed.folder
    client = run(pipeline(`$(joinpath(folder, "giulia")) set main --from $(find_newest_program(round)) part1.gl --message stopped`; stdin = IOBuffer("const STOPPED_$(round.count += 1) = 1"), stdout = devnull); wait = false)
    sleep(rand(round.random) * 0.05)
    kill(client, Base.SIGKILL)
    wait(client)
    count_step!(round, :stopped_clients)
end

"Stop the server and all its processes at a random time of a request, and start the next one."
function stop_server!(round)
    client = run(pipeline(`$(joinpath(round.followed.folder, "giulia")) set main --from $(find_newest_program(round)) part2.gl`; stdin = IOBuffer("const LAST_$(round.count += 1) = 1"),
                          stdout = devnull, stderr = devnull); wait = false)
    sleep(rand(round.random) * 0.05)
    kill(round.process, Base.SIGKILL)
    wait(round.process)
    wait(client)
    round.process = start_new_server(round.followed.folder)
    count_step!(round, :stopped_servers)
end

"Commit a file outside of the program, as another writer."
function write_notes!(round)
    remove_locks!(round; is_person = true)
    commit_other(round.followed, "notes$(round.count += 1).txt" => "x")
    count_step!(round, :other_commits)
end

"Bring the newest commit of git into the clone and into a branch of the store."
function load_tip!(round)
    git(round.clone, "fetch", "-q")
    git(round.clone, "checkout", "-q", "-f", "origin/main")
    branch = "tip$(round.count += 1)"
    ask(round, "load", joinpath(round.clone, "program"), branch)
    return branch
end

"Change the program in git as another member does: from the newest commit there, with a store, `save` and a push."
function write_program!(round)
    remove_locks!(round; is_person = true)
    branch = load_tip!(round)
    ask(round, "set", branch, "theirs.gl"; input = "const THEIRS_$(round.count) = 1")
    ask(round, "save", branch, joinpath(round.clone, "program"))
    git(round.clone, "add", "-A")
    git(round.clone, "commit", "-q", "-m", "theirs $(round.count)")
    # A git that a stopped request left can move the branch after the fetch. The other writer then begins again another time.
    is_pushed = success(pipeline(`$REAL_GIT -C $(round.clone) push -q origin HEAD:main`; stderr = devnull))
    count_step!(round, is_pushed ? :other_programs : :late_pushes)
end

"Merge what is in git into the branch, so that the commits go on."
function bring_in!(round)
    branch = load_tip!(round)
    code, answer = send(round, "merge", branch, "main")
    code == 0 || note_lost_answer!(round, answer)
    count_step!(round, :loads)
end

"Remove the lock files that a git left. An old one goes away with the next commit, and a person deletes another one."
function remove_locks!(round; is_person = rand(round.random) < 0.5)
    for name in ("refs/heads/main.lock", "HEAD.lock")
        path = joinpath(round.followed.repository, name)
        isfile(path) || continue
        is_person ? rm(path) : run(`touch -d 2001-01-01 $path`)
        count_step!(round, :locks)
    end
end

"Let git or the server have a fault at the next commit, and make this commit."
function edit_with_fault!(round)
    fault = rand(round.random, ("cut $(rand(round.random, 1:900))", "starter", "starter", "other notes$(round.count += 1).txt", "lock"))
    write(round.followed.faults, fault * "\n")
    edit!(round)
    # The commit can wait for another reason, and then no git reads the fault.
    is_read = isempty(read(round.followed.faults, String))
    write(round.followed.faults, "")
    count_step!(round, is_read ? Symbol(first(split(fault))) : :unread_faults)
end

"""
Make random moves of a branch with a git branch, while other writers commit to it, and git, the clients and the server stop at random times. Then let the commits that wait
come, and compare the history. Return how often each step came.
"""
function compare_followed_moves(random, step_count)
    with_followed_store() do followed
        process = start_new_server(followed.folder)
        clone = joinpath(dirname(followed.folder), "clone")
        round = MoveRound(random, followed, clone, process, 0, Dict(), Dict())
        try
            ask(round, "set", "main", "part1.gl"; input = "const VALUE_1 = 0")
            run_store_query(followed.folder, "CREATE TABLE test_moves (number INTEGER PRIMARY KEY, program INTEGER)")
            run_store_query(followed.folder, "CREATE TRIGGER test_move AFTER UPDATE ON branches WHEN new.name = 'main' BEGIN INSERT INTO test_moves (program) VALUES (new.program); END")
            ask(round, "branch-settings", "main", "git=$(followed.repository):main:program")
            git(dirname(clone), "clone", "-q", followed.repository, clone)
            steps = [edit!, edit!, merge!, edit_together!, stop_client!, write_notes!, write_program!, bring_in!, bring_in!, remove_locks!, remove_locks!,
                     edit_with_fault!, edit_with_fault!, edit_with_fault!, round -> ask(round, "collect")]
            for _ in 1:step_count
                rand(random) < 0.03 ? stop_server!(round) : rand(random, steps)(round)
            end
            finish_round!(round)
            check_history(round)
            round.counts[:missed_faults] = count_missed_faults(followed)
        finally
            kill(round.process, Base.SIGKILL)
            wait(round.process)
        end
        return round.counts
    end
end

"Remove what stops git, bring the commits of the other writers in, and make a last move."
function finish_round!(round)
    remove_locks!(round; is_person = true)
    bring_in!(round)
    answer = edit!(round; is_sure = true)
    contains(answer, "waiting_commits") && error("commits wait at the end: $answer")
    # A program with the file `origins` keeps its row in `kept`.
    for table in ("waiting_commits", "kept WHERE reason != 'origins'")
        isempty(run_store_query(round.followed.folder, "SELECT * FROM $table")) || error("the table $table has rows at the end")
    end
end

"Compare the history of git with the moves of the branch, and each commit with the files of its program."
function check_history(round)
    (; followed, clone, counts) = round
    first_program = 2
    moves = [first_program; Int[program for (program,) in run_store_query(followed.folder, "SELECT program FROM test_moves ORDER BY number")]]
    history = read_history(followed)
    # A version that the branch took from git has the commit of the other writer, and also his later ones that changed no file of the program.
    taken = [program for program in moves if any(row -> row[1] > 0, run_store_query(followed.folder,
             "SELECT COUNT(*) FROM commits WHERE program = ? AND id NOT IN ($(join(("'$(entry.commit)'" for entry in history), ", ")))", program)) &&
             !any(entry -> entry.program == program, history)]
    [entry.program for entry in history] == filter(!in(taken), moves) || error("the moves are $moves, those from git are $taken, and git has $([entry.program for entry in history])")
    counts[:commits], counts[:taken] = length(history), length(taken)
    git(clone, "fetch", "-q")
    for entry in history
        message = get(round.messages, entry.program, nothing)
        message === nothing || first(split(entry.message, '\n')) == message || error("the commit $(entry.commit) has the text $(repr(entry.message)) and not $message")
        read_program(ask(round, "load", joinpath(clone, "program"), "check", entry.commit)) == entry.program || error("`load` gives another program for $(entry.commit)")
        files = read_commit_files(followed, entry.commit)
        read_saved_files((arguments...) -> send(round, arguments...), "check") == files || error("the commit $(entry.commit) has other files")
        haskey(files, "origins") && count_step!(round, :origins)
        ask(round, "delete-branch", "check")
    end
    contains(git(followed.repository, "fsck", "--strict", "--full"), r"error|missing|broken") && error("the repository has a fault")
    # A new store reads the whole history, also the commits of the other writers.
    git(clone, "checkout", "-q", "-f", "origin/main")
    with_new_server(mkdir(joinpath(dirname(followed.folder), "other"))) do send_other
        code, answer = send_other("load", joinpath(clone, "program"), "main")
        code == 0 && !contains(answer, "\"skipped\"") || error("a new store can not load the history: $answer")
        read_saved_files(send_other, "main") == read_commit_files(followed, "main") || error("a new store has another program")
    end
end
