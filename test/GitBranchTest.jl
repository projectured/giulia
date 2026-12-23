# A git branch that follows a branch of the store: a commit for each move, the commits of other writers, and faults of git and of the server.

load_helpers("GitBranchComparison", "GitBranchUse")

const SETTING = "program"

"Send a command that must have a good answer, and return the answer."
function ask_good(send, arguments...; options...)
    code, answer = send(arguments...; options...)
    code == 0 || error("$(join(arguments, ' ')): $answer")
    return answer
end

"Let a git branch follow `main`, and return a function that sends a command that must have a good answer."
function follow(send, followed)
    ask(arguments...; options...) = ask_good(send, arguments...; options...)
    ask("branch-settings", "main", "git=$(followed.repository):main:$SETTING")
    return ask
end

count_waiting(followed) = only(only(run_store_query(followed.folder, "SELECT COUNT(*) FROM waiting_commits")))

"Make a program known to the store that another writer brought into git: load it into a branch with the clone in `folder`, and merge this branch."
function bring_in(ask, followed, folder, branch)
    isdir(folder) || git(dirname(folder), "clone", "-q", followed.repository, folder)
    git(folder, "fetch", "-q")
    git(folder, "checkout", "-q", "origin/main")
    ask("load", joinpath(folder, SETTING), branch)
    return ask("merge", branch, "main")
end

@testset "git branch" begin
    @testset "each move has a commit with its text" begin
        with_followed_store() do followed
            with_new_server(followed.folder; seed = 1) do send
                send("set", "main", "main.gl"; input = "const A = 1")
                @test last(send("branches")) == """{"branches": [{"branch": "main", "program": 2, "settings": {}, "tests": {"passed": 0, "not_passed": 0, "without_result": 0}}]}\n"""
                ask = follow(send, followed)
                answers = [ask("set", "main"; input = "const B = 2"), ask("set", "main", "main.gl", "--whole"; input = "const A = 1\n\nconst B = 3\n"),
                           ask("rename", "main", "B", "C", "--message", "a better name\n\nThe old one said nothing.\n"), ask("move", "main", "C", "other.gl"),
                           ask("set", "main"; input = "function use()\n return A\nend"), ask("bind", "main", "A", "C"), ask("delete", "main", "A")]
                ask("branch", "agent", "main"), ask("set", "agent"; input = "const D = 4")
                push!(answers, ask("merge", "agent", "main"))
                ask("set", "agent"; input = "const D = 5\nconst E = 5"), push!(answers, ask("set", "main"; input = "const F = 6"))
                push!(answers, ask("merge", "agent", "main", "--only", "E", "--message", "only E")), push!(answers, ask("merge", "agent", "main"))
                history = read_history(followed)
                @test [entry.program for entry in history] == [2; read_program.(answers)]
                @test [entry.commit for entry in history[2:end]] == read_commit.(answers)
                @test all(entry -> entry.author == "Bob Miller <bob@example.com>", history)
                @test [entry.message for entry in history] == ["the program of the branch main\n", "set: B\n\nchanged: B\n", "set: B\n\nchanged: B\n",
                    "a better name\n\nThe old one said nothing.\n\nchanged: B to C\n", "move: C, other.gl\n\nchanged: C, other.gl\n", "set: use()\n\nchanged: use()\n",
                    "bind: use()\n\nchanged: use()\n", "delete: A\n\nremoved: A\n", "merge agent: D\n\nfrom: agent\nchanged: D\n", "set: F\n\nchanged: F\n",
                    "only E\n\nfrom: agent\nchanged: E\n", "merge agent: D\n\nfrom: agent\nchanged: D\n"]
                @test read_commit_files(followed, "main") == read_saved_files(send, "main")
                # An edit that changes nothing makes no commit, and a branch without a git branch has none.
                @test read_commit(ask("set", "main"; input = "const F = 6")) === nothing && read_commit(ask("set", "agent"; input = "const F = 6")) === nothing
                @test read_tip(followed) == history[end].commit
                @test contains(ask("branches"), "\"commit\": \"$(history[end].commit)\", \"tests\"")
                # Another store reads the whole history, and this one knows each commit.
                clone = joinpath(followed.folder, "clone")
                git(followed.folder, "clone", "-q", followed.repository, clone)
                for entry in history[[1, 5, end]]
                    @test read_program(ask("load", joinpath(clone, SETTING), "old", entry.commit)) == entry.program
                    ask("delete-branch", "old")
                end
                with_new_server(mkdir(joinpath(dirname(followed.folder), "other"))) do send_other
                    @test contains(ask_good(send_other, "load", joinpath(clone, SETTING), "main"), "\"commits\": 12, \"errors\": []")
                end
                @test contains(git(followed.repository, "fsck", "--strict", "--full"), r"\A\z|dangling")
            end
        end
    end

    @testset "the commit of a small merge has the file `origins`" begin
        with_followed_store() do followed
            with_new_server(followed.folder) do send
                ask = follow(send, followed)
                ask("set", "main"; input = "const A = 1\nconst B = 1"), ask("branch", "agent", "main"), ask("set", "agent"; input = "const A = 2\nconst B = 2")
                hash = read_saved_files(send, "agent")["hash"]
                ask("merge", "agent", "main", "--only", "A")
                files = read_commit_files(followed, "main")
                @test files == read_saved_files(send, "main") && all(line -> endswith(line, " " * chomp(hash)), eachline(IOBuffer(files["origins"])))
                # The next commit keeps the file, and a merge of the whole branch takes it away.
                ask("set", "main"; input = "const C = 1")
                @test read_commit_files(followed, "main")["origins"] == files["origins"]
                ask("merge", "agent", "main")
                @test read_commit_files(followed, "main") == read_saved_files(send, "main") && !haskey(read_commit_files(followed, "main"), "origins")
                # A commit of another writer that changes only this file is a change of the program. The server does not write over it.
                theirs = commit_other(followed, "$SETTING/origins" => files["origins"])
                @test contains(ask("set", "main"; input = "const C = 2"), "has the commit $theirs of another writer") && read_tip(followed) == theirs
            end
        end
    end

    @testset "16 agents edit one branch at the same time" begin
        with_followed_store() do followed
            with_new_server(followed.folder) do send
                ask = follow(send, followed)
                answers = asyncmap(agent -> ask("set", "main", "--from", "1", "agent$agent.gl", "--message", "agent $agent"; input = "const AGENT$agent = $agent"), 1:16; ntasks = 16)
                order = sortperm(read_program.(answers))
                history = read_history(followed)[2:end]
                @test [entry.program for entry in history] == read_program.(answers[order])
                @test [entry.commit for entry in history] == read_commit.(answers[order])
                @test [first(split(entry.message, '\n')) for entry in history] == ["agent $agent" for agent in order]
                @test length(read_commit_files(followed, "main")) == 18
            end
        end
    end

    @testset "another writer" begin
        with_followed_store() do followed
            with_new_server(followed.folder) do send
                ask = follow(send, followed)
                clone = joinpath(dirname(followed.folder), "clone")
                ask("set", "main", "a.gl"; input = "const A = 1")
                # A commit without a file of the program: the store goes on from it, and `load` knows it.
                readme = commit_other(followed, "README.md" => "hi", "$SETTING/.hidden/x.gl" => "no program")
                second = read_commit(ask("set", "main"; input = "const A = 2"))
                @test git(followed.repository, "rev-parse", "$second^") == readme && git(followed.repository, "show", "main:README.md") == "hi"
                git(dirname(clone), "clone", "-q", followed.repository, clone)
                @test read_program(ask("load", joinpath(clone, SETTING), "readme", readme)) == 2
                # The same at the moment when the store writes.
                write(followed.faults, "other notes.txt\n")
                @test read_commit(ask("set", "main"; input = "const A = 3")) == read_tip(followed)
                @test git(followed.repository, "log", "-1", "--format=%an", "main^") == "Eve"
                # A change of the program stops the commits, and not the moves. Then the edits of both are in git.
                ask("branch", "other", "main"), ask("set", "other", "b.gl"; input = "const B = 1")
                theirs = commit_other(followed, ("$SETTING/$name" => text for (name, text) in read_saved_files(send, "other"))...)
                answer = ask("set", "main"; input = "const A = 4")
                @test contains(answer, "\"waiting_commits\": {\"count\": 1, \"reason\": \"the branch main of $(followed.repository) has the commit $theirs of another writer")
                @test contains(ask("set", "main"; input = "const A = 5"), "\"waiting_commits\": {\"count\": 2,") && read_tip(followed) == theirs
                @test contains(ask("branches"), "\"waiting_commits\": {\"count\": 2,") && contains(last(send("delete-branch", "main")), "2 commits of the branch main are not in git yet")
                # `collect` keeps the programs of the commits that wait. One text for git has all of them with the merge, although others have at most 50.
                foreach(value -> ask("set", "main"; input = "const A = $value"), 6:56)
                ask("collect")
                merge = read_commit(bring_in(ask, followed, clone, "theirs"))
                @test merge == read_tip(followed) && git(followed.repository, "rev-parse", "$merge^2") == theirs
                @test git(followed.repository, "log", "--format=%s", "--first-parent", "-3", "main") == "merge theirs: B, b.gl\nset: A\nset: A"
                @test read_commit_files(followed, "main", "$SETTING/")["b.gl"] == read_commit_files(followed, theirs, "$SETTING/")["b.gl"]
                # When no commit waits, the change of another writer comes in without a merge of git. The branch itself can also load it.
                ask("set", "other"; input = "const B = 2")
                theirs = commit_other(followed, ("$SETTING/$name" => text for (name, text) in read_saved_files(send, "main"))..., "$SETTING/hash" => "no hash\n")
                @test contains(ask("set", "main"; input = "const A = 6"), "\"waiting_commits\": {\"count\": 1,")
                # Git takes a change back that is no program. The store then knows the commit, and goes on from it.
                back = commit_other(followed, ("$SETTING/$name" => text for (name, text) in read_commit_files(followed, merge))...)
                @test !contains(bring_in(ask, followed, clone, "back"), "waiting_commits") && git(followed.repository, "rev-parse", "main^") == back
                @test run_store_query(followed.folder, "SELECT * FROM kept") == [] && run_store_query(followed.folder, "SELECT * FROM waiting_commits") == []
                @test allunique(entry.program for entry in read_history(followed))
            end
        end
    end

    @testset "faults of git and of the server lose no commit and make none two times" begin
        with_followed_store() do followed
            with_new_server(followed.folder) do send
                ask = follow(send, followed)
                first_tip = read_tip(followed)
                # A text that ends too early: git makes no commit, and the commit waits.
                for size in (20, 150, 300)
                    write(followed.faults, "cut $size\n")
                    @test contains(ask("set", "main", "a.gl"; input = "const A = $size"), "\"waiting_commits\"") && read_tip(followed) == first_tip
                end
                @test read_commit(ask("set", "main"; input = "const A = 1")) == read_tip(followed) && length(read_history(followed)) == 5
                # The server stops after git has the commit. Another writer adds one, and the next try finds the first one.
                write(followed.faults, "starter\n")
                @test first(send("set", "main", "--from", "5"; input = "const A = 2")) == 1
                @test count_waiting(followed) == 1
                commit_other(followed, "README.md" => "hi")
                @test read_commit(ask("set", "main"; input = "const A = 3")) == read_tip(followed) && length(read_history(followed)) == 7
                # A git that ended with the lock of the branch.
                write(followed.faults, "lock\n")
                lock, head_lock = joinpath(followed.repository, "refs", "heads", "main.lock"), joinpath(followed.repository, "HEAD.lock")
                @test contains(ask("set", "main"; input = "const A = 4"), "git finds the lock $lock and $head_lock;") && isfile(lock)
                @test contains(ask("branches"), "git finds the lock $lock and $head_lock;")
                # The lock files are older than the start of the computer.
                run(`touch -d 2001-01-01 $lock $head_lock`)
                @test read_commit(ask("set", "main"; input = "const A = 5")) == read_tip(followed) && !isfile(lock) && !isfile(head_lock)
                write(lock, ""), ask("set", "main"; input = "const A = 6"), rm(lock)
            end
            # The next server goes on with the list.
            with_new_server(followed.folder) do send
                @test timedwait(() -> count_waiting(followed) == 0, 20; pollint = 0.02) == :ok
                history = read_history(followed)
                @test length(history) == 10 && issorted(entry.program for entry in history) && allunique(entry.program for entry in history)
                @test read_commit_files(followed, "main") == read_saved_files(send, "main")
            end
            @test count_missed_faults(followed) == 0
        end
    end

    # A shell can get the service manager of the user as its parent. So here `kill` only prints, and no signal goes to any process.
    @testset "a fault ends only a process of its test" begin
        mktempdir() do folder
            script, faults = joinpath(folder, "stop"), joinpath(folder, "faults")
            write(script, "kill() { echo \"kill \$*\"; }\n", STOP_PARENT, "stop_parent\necho \"parent \$PPID\"\n")
            read_stops(command, mark) = readlines(addenv(command, "GIT_FAULTS" => mark))
            # A shell that runs the script as its child, and one that ends before the script starts.
            stopped, parent = read_stops(`sh -c "sh $script; exit"`, faults)
            @test stopped == "kill -9 $(chopprefix(parent, "parent "))" && !isfile(faults * "-missed")
            orphan = read_stops(`sh -c "(sleep 0.1; exec sh $script) & echo \$\$"`, faults)
            @test length(orphan) == 2 && orphan[2] != "parent $(orphan[1])" && countlines(faults * "-missed") == 1
            # The parent is a process of another test.
            other = read_stops(`sh -c "GIT_FAULTS=$faults-other sh $script; exit"`, faults)
            @test length(other) == 1 && countlines(faults * "-other-missed") == 1
        end
    end

    # A small round. The comparison `git-moves` of `run-comparisons.jl` does the large rounds, with new seeds.
    @testset "random moves, other writers and kills" begin
        counts = compare_followed_moves(MersenneTwister(25), 15)
        @test counts[:commits] > 10
    end

    @testset "the settings" begin
        with_followed_store() do followed
            with_new_server(followed.folder) do send
                refuse(arguments...) = ((code, answer) = send(arguments...); code == 1 ? answer : error("$(join(arguments, ' ')): $answer"))
                value = "$(followed.repository):main:$SETTING"
                @test contains(refuse("branch-settings", "none"), "there is no branch none") && contains(refuse("branch-settings", "main", "color=red"), "has no setting color=red")
                for (wrong, message) in ("shop.git" => "is <repository>:<branch>:<folder>", "$(followed.folder):main:" => "not a git repository", "$(followed.repository):a..b:" => "no name of a branch",
                                         "$(followed.repository):main:../x" => "no folder", "$(followed.repository):main:/x" => "no folder", "$(followed.repository):main:a*" => "no folder")
                    @test contains(refuse("branch-settings", "main", "git=$wrong"), message)
                end
                work = joinpath(dirname(followed.folder), "work")
                git(dirname(work), "init", "-q", "-b", "main", work), commit_folder(work)
                @test contains(refuse("branch-settings", "main", "git=$work:main:"), "the folder $work has the branch main open")
                @test contains(ask_good(send, "branch-settings", "main", "git=$work:giulia:"), "\"settings\": {\"git\": \"$work/.git:giulia:\"}, \"commit\"")
                @test git(work, "ls-tree", "--name-only", "giulia") == "hash\nnumbers"
                ask = follow(send, followed)
                tip = read_tip(followed)
                @test ask("branch-settings", "main") == """{"branch": "main", "program": 1, "settings": {"git": "$value"}, "commit": "$tip"}\n"""
                ask("branch", "other", "main")
                @test contains(refuse("branch-settings", "other", "git=$(followed.repository):main:"), "the branch main has the setting git=$value")
                ask("branch-settings", "other", "git=$(followed.repository):main:tools")
                # The two branches write different folders, and each one goes on from the commits of the other.
                ask("set", "main", "a.gl"; input = "const A = 1"), ask("set", "other", "b.gl"; input = "const B = 1"), ask("set", "main"; input = "const A = 2")
                @test git(followed.repository, "log", "--format=%s", "main") == "set: A\nset: B, b.gl\nset: A, a.gl\nthe program of the branch other\nthe program of the branch main"
                # Without the setting, a move makes no commit. The setting can come back when the branch has all edits of git.
                @test ask("branch-settings", "main", "git=") == """{"branch": "main", "program": 4, "settings": {}}\n"""
                tip = read_tip(followed)
                @test read_commit(ask("set", "main"; input = "const A = 3")) === nothing && read_tip(followed) == tip
                @test contains(ask("branch-settings", "main", "git=$value"), "\"commit\": \"$(read_tip(followed))\"") && read_tip(followed) != tip
                @test contains(refuse("branch-settings", "other", "git=$(followed.repository):main:program"), "the branch main has the setting") && first(send("branch-settings", "main", "git=")) == 0
                @test contains(refuse("branch-settings", "other", "git=$(followed.repository):main:program"), "has a program that the branch other does not have")
                @test contains(refuse("set", "main", "--from", "1", "--message"), "the option --message takes one text")
                ask("branch-settings", "other", "git="), ask("delete-branch", "other")
                @test run_store_query(followed.folder, "SELECT * FROM branch_settings") == [] && run_store_query(followed.folder, "SELECT * FROM git_branches") == []
            end
        end
    end
end
