# The random comparison of a git branch with the moves of the branch that it follows. A trigger in the database notes each move, in the transaction of the move, with the
# setting `tests` that the branch has then. At the end, git must have one commit for each of them, in their order, with the files of the program and its text. The tests of
# the program say something about its constants, so the texts of two programs decide here, without the server, whether the setting allows a move.

load_helpers("GitBranchUse")

"The state of a round: what sends a command, the clone of the other writer, and what came until now."
mutable struct MoveRound
    const random::MersenneTwister
    const followed::FollowedStore
    const clone::String
    process::Base.Process
    count::Int                               # each edit has a text and a value of its own
    rule::String                             # the setting `tests` of the branch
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

"The test of a constant passes when 5 does not divide the value. So a fifth of the edits of a constant makes its test fail."
make_value_text(place, value) = "const VALUE_$place = $value\n\nfunction test_value_$place()\n    return rem(VALUE_$place, 5) != 0\nend"

"The tests that do not pass in a program with some text."
find_failed_tests(text) = Set("test_value_$(found[1])()" for found in eachmatch(r"const VALUE_(\d+) = (\d+)", text) if parse(Int, found[2]) % 5 == 0)

"The tests for which a setting refuses the move from a program to another one, from the tests that do not pass in each of them."
find_refused_tests(rule, before, after) = rule == "all-pass" ? after : rule == "no-worse" ? setdiff(after, before) : Set{String}()

"Edit the branch with a text of its own. The answer can miss when the test stopped a process."
function edit!(round; is_sure = false)
    number = round.count += 1
    place, group = rand(round.random, 1:12), "part$(rand(round.random, 1:4)).gl"
    message = "edit $number"
    before = find_failed_tests(last(send(round, "show", "main")))
    code, answer = send(round, "set", "main", group, "--message", message; input = make_value_text(place, number))
    after = number % 5 == 0 ? union(before, ["test_value_$place()"]) : setdiff(before, ["test_value_$place()"])
    is_sure && code != 0 && error(answer)
    note_answer!(round, code, answer, message, find_refused_tests(round.rule, before, after))
    return answer
end

"Take the answer of a request that moves the branch. `refused` has the tests for which the setting must refuse it."
function note_answer!(round, code, answer, message, refused)
    if contains(answer, "\"refused\"")
        names = Set(found.match for found in eachmatch(r"test_value_\d+\(\)", match(r"\"refused\": \{(.*?)\}", answer)[1]))
        names == refused && !isempty(refused) || error("the setting $(round.rule) must refuse the move for $refused: $answer")
        count_step!(round, :refused)
    elseif code == 0
        isempty(refused) || error("the setting $(round.rule) must refuse the move for $refused: $answer")
        note_move!(round, "main", answer, message)
    else
        note_lost_answer!(round, answer)
    end
end

"Give the branch another value of the setting, or none."
function change_rule!(round, rule = rand(round.random, ("", "no-worse", "no-worse", "all-pass")))
    ask(round, "branch-settings", "main", "tests=$rule")
    round.rule = rule
    count_step!(round, isempty(rule) ? :no_rule : Symbol(replace(rule, '-' => '_')))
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
    failed = find_failed_tests(last(send(round, "show", "main")))
    code, answer = send(round, "merge", agent, "main", options..., "--message", message)
    note_answer!(round, code, answer, message, find_refused_tests(round.rule, failed, failed))
    ask(round, "delete-branch", agent)
    count_step!(round, :merges)
end

"Let some agents edit the branch at the same time."
function edit_together!(round)
    numbers = [round.count += 1 for _ in 1:5]
    program = find_newest_program(round)
    failed = find_failed_tests(last(send(round, "show", "main")))
    answers = asyncmap(numbers; ntasks = 5) do number
        send_request(round.followed.folder, ["set", "main", "--from", program, "agent$number.gl", "--message", "edit $number"], "const AGENT_$number = 1")
    end
    for (number, (code, answer)) in zip(numbers, answers)
        note_answer!(round, code, answer, "edit $number", find_refused_tests(round.rule, failed, failed))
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
    # The other branch can have constants that a refused edit did not bring, so the check at the end decides about this move.
    code == 0 || contains(answer, "\"refused\"") || note_lost_answer!(round, answer)
    count_step!(round, :loads)
end

"Remove the lock files that a git left. An old one goes away with the next commit, and a person deletes another one."
function remove_locks!(round; is_person = rand(round.random) < 0.5)
    for name in ("refs/heads/main.lock", "HEAD.lock")
        path = joinpath(round.followed.repository, name)
        isfile(path) || continue
        # The server can remove an old file at the same time.
        is_person ? rm(path; force = true) : run(`touch -c -d 2001-01-01 $path`)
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
        round = MoveRound(random, followed, clone, process, 0, "", Dict(), Dict())
        try
            # No edit has this number, so also the first edit makes a new program.
            ask(round, "set", "main", "part1.gl"; input = make_value_text(1, -1))
            run_store_query(followed.folder, "CREATE TABLE test_moves (number INTEGER PRIMARY KEY, program INTEGER, before INTEGER, rule TEXT)")
            run_store_query(followed.folder, "CREATE TRIGGER test_move AFTER UPDATE ON branches WHEN new.name = 'main' BEGIN INSERT INTO test_moves (program, before, rule)
                VALUES (new.program, old.program, IFNULL((SELECT value FROM branch_settings WHERE branch = new.number AND name = 'tests'), '')); END")
            ask(round, "branch-settings", "main", "git=$(followed.repository):main:program")
            git(dirname(clone), "clone", "-q", followed.repository, clone)
            steps = [edit!, edit!, merge!, edit_together!, stop_client!, write_notes!, write_program!, bring_in!, bring_in!, remove_locks!, remove_locks!,
                     edit_with_fault!, edit_with_fault!, edit_with_fault!, change_rule!, change_rule!, round -> ask(round, "collect")]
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

"Remove what stops git and the moves, bring the commits of the other writers in, and make a last move."
function finish_round!(round)
    change_rule!(round, "")
    remove_locks!(round; is_person = true)
    bring_in!(round)
    answer = edit!(round; is_sure = true)
    contains(answer, "waiting_commits") && error("commits wait at the end: $answer")
    # A program with the file `origins` keeps its row in `kept`.
    for table in ("waiting_commits", "kept WHERE reason != 'origins'")
        isempty(run_store_query(round.followed.folder, "SELECT * FROM $table")) || error("the table $table has rows at the end")
    end
end

"Check each move against the setting that the branch had then, with the texts of the two programs in git."
function check_rules(round, history)
    commits = Dict(entry.program => entry.commit for entry in history)
    find_failed(program) = find_failed_tests(join(values(read_commit_files(round.followed, commits[program])), '\n'))
    for (program, before, rule) in run_store_query(round.followed.folder, "SELECT program, before, rule FROM test_moves WHERE rule != '' ORDER BY number")
        haskey(commits, program) && haskey(commits, before) || continue
        refused = find_refused_tests(rule, find_failed(before), find_failed(program))
        isempty(refused) || error("the branch moved from $before to $program with the setting $rule, although $refused do not pass")
        count_step!(round, :checked_rules)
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
    check_rules(round, history)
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
