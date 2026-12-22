# The command that lands a branch, `.github/land.sh`. A repository in a folder stands for GitHub, and a program `gh` gives the results. An entry has no
# result while the file `held` names a file of its branch. An entry with a file `red` did not pass, and each other one is green.

const LAND_COMMAND = joinpath(dirname(@__DIR__), ".github", "land.sh")
const PROGRAM_OF_RESULTS = raw"""
    #!/bin/bash
    # Without a list, the command asks for the page or the log of a run.
    [ "$1 $2" = "run list" ] && [[ "$*" != *databaseId* ]] || { echo "the page of the run"; exit 0; }
    cd "$TRIED_FOLDER"
    echo look >> looks
    git -C github for-each-ref --format='%(objectname)' refs/heads/queue >> seen
    sort -u seen | while read -r commit; do
      if git -C github ls-tree --name-only $commit^2 | grep -qxFf held; then echo "$commit waiting"
      elif git -C github ls-tree --name-only $commit | grep -qx red; then echo "$commit red"
      else echo "$commit green"; fi
    done
    """

"""
Call a function with a folder that has the repository `github` and a clone `work` with some branches, and with functions for the clone. A branch adds a file
with its name. `hold` names the files of the branches whose entries have no result.
"""
with_queue(action, branches...) = mktempdir() do folder
    settings = ["PATH" => "$folder:$(ENV["PATH"])", "TRIED_FOLDER" => folder, "GIT_CONFIG_GLOBAL" => "/dev/null", "GIT_CONFIG_SYSTEM" => "/dev/null",
                ("GIT_$(role)_$part" => "agent" for role in ("AUTHOR", "COMMITTER") for part in ("NAME", "EMAIL"))...]
    work = joinpath(folder, "work")
    run_git(arguments...) = readchomp(addenv(`git -C $work $(collect(arguments))`, settings...))
    write(joinpath(folder, "gh"), PROGRAM_OF_RESULTS)
    chmod(joinpath(folder, "gh"), 0o755)
    run(`git init -q --bare -b main $(joinpath(folder, "github"))`)
    run(pipeline(`git clone -q $(joinpath(folder, "github")) $work`; stderr = devnull))
    add_commit(file, text = "") = (write(joinpath(work, file), text); run_git("add", "-A"); run_git("commit", "-q", "-m", "add $file"))
    add_branch(branch, file, text = "") = (run_git("checkout", "-q", "-b", branch); add_commit(file, text); run_git("checkout", "-q", "main"))
    add_commit("start")
    run_git("push", "-q", "origin", "main")
    foreach(branch -> add_branch(branch, branch), branches)
    hold(files...) = write(joinpath(folder, "held"), join(files .* "\n"))
    hold()
    start(arguments...) = open(pipeline(ignorestatus(addenv(Cmd(`$LAND_COMMAND --pause 0.05 $(collect(arguments))`; dir = work), settings...)); stderr = joinpath(folder, "errors")))
    land(arguments...) = (result = finish(start(arguments...)); (; result.code, text = result.text * read(joinpath(folder, "errors"), String)))
    action((; folder, run_git, add_branch, hold, start, land))
end

"Wait for the end of a command. Return its exit code, and what it printed after the lines that the test read."
finish(process) = (text = read(process, String); wait(process); (; code = process.exitcode, text))

"The files of `main` of the repository that stands for GitHub, and the entries that stay there."
read_state(run_git) = (; files = split(run_git("ls-tree", "--name-only", "origin/main")), entries = split(run_git("ls-remote", "origin", "refs/heads/queue/*"), '\n'; keepempty = false))

@testset "the queue of the lands" begin
    @testset "a green branch lands as the tested commit, and the checkout of main follows" begin
        with_queue("facts", "other") do (; run_git, land)
            # The message names the last commit of the branch that is no merge.
            foreach(arguments -> run_git(arguments...), [("push", "-q", "origin", "other:main"), ("checkout", "-q", "facts"), ("merge", "-q", "--no-edit", "other"), ("checkout", "-q", "main")])
            (; code, text) = land("facts", "--compare", "proof,merges")
            @test code == 0 && contains(text, r"^landed queue/5-facts$"m)
            @test read_state(run_git) == (; files = ["facts", "other", "start"], entries = [])
            @test run_git("log", "-1", "--format=%B", "origin/main") == "Merge facts: add facts\n\nComparisons: proof merges\n"
            @test run_git("rev-parse", "main") == run_git("rev-parse", "origin/main")
            @test land("facts") == (; code = 2, text = "facts is already in main\n")
        end
    end

    @testset "a red branch leaves the queue, and those after it land without it" begin
        with_queue("facts", "red", "tasks") do (; run_git, hold, start)
            hold("facts", "red", "tasks")
            processes = map(["facts", "red", "tasks"], 1:3) do branch, place
                process = start(branch)
                @test contains(readline(process), "is entry $place of the queue")
                process
            end
            hold()
            results = finish.(processes)
            @test [code for (; code) in results] == [0, 1, 0]
            @test contains(results[2].text, "did not pass\nthe page of the run\n") && contains(results[3].text, "so tasks enters again")
            @test read_state(run_git) == (; files = ["facts", "start", "tasks"], entries = [])
        end
    end

    @testset "a green branch waits for the entry before it" begin
        with_queue("facts", "tasks") do (; folder, run_git, hold, start)
            hold("facts")
            processes = map(branch -> (process = start(branch); readline(process); process), ["facts", "tasks"])
            count_looks() = countlines(joinpath(folder, "looks"))
            last_look = count_looks() + 6                       # some looks of the two commands later
            @test timedwait(() -> count_looks() >= last_look, 30.0; pollint = 0.02) == :ok
            @test read_state(run_git).files == ["start"] && length(read_state(run_git).entries) == 2
            hold()
            results = finish.(processes)
            @test all(result -> result.code == 0 && !contains(result.text, "enters again"), results)
            @test read_state(run_git) == (; files = ["facts", "start", "tasks"], entries = [])
        end
    end

    @testset "a branch enters again when main moved" begin
        with_queue("facts", "other") do (; run_git, hold, start)
            hold("facts")
            process = start("facts")
            readline(process)
            run_git("push", "-q", "origin", "other:main")
            @test contains(readline(process), "main moved, so facts enters again")
            hold()
            @test finish(process).code == 0 && read_state(run_git) == (; files = ["facts", "other", "start"], entries = [])
        end
    end

    @testset "the next command lands an entry whose command stopped" begin
        with_queue("facts", "tasks") do (; run_git, hold, start, land)
            hold("facts")
            process = start("facts")
            readline(process)
            kill(process, Base.SIGKILL)
            wait(process)
            hold()
            (; code, text) = land("tasks")
            @test code == 0 && contains(text, "is entry 2 of the queue") && contains(text, "landed queue/3-facts\n") && contains(text, "landed queue/5-tasks\n")
            @test read_state(run_git) == (; files = ["facts", "start", "tasks"], entries = [])
        end
    end

    @testset "a gap in the network does not end the command" begin
        with_queue("facts") do (; folder, run_git, hold, start, land)
            github, away, errors = joinpath.(folder, ("github", "away", "errors"))
            hold("facts")
            process = start("facts")
            readline(process)
            count_failed_looks() = count("Could not read from remote repository", read(errors, String))
            mv(github, away)
            @test timedwait(() -> count_failed_looks() >= 3, 30.0; pollint = 0.02) == :ok
            (; code, text) = land("facts")
            @test code == 3 && contains(text, "GitHub gives no answer\n")
            mv(away, github)
            hold()
            @test finish(process).code == 0 && read_state(run_git) == (; files = ["facts", "start"], entries = [])
        end
    end

    @testset "a branch that can not land leaves no entry" begin
        with_queue("facts") do (; run_git, add_branch, hold, land)
            hold("facts")
            (; code, text) = land("facts", "--patience", "1")
            @test code == 3 && startswith(text, "queue/3-facts is entry 1") && endswith(text, "GitHub gave no result for queue/3-facts in 1 s\n")
            add_branch("changed", "start", "one")
            add_branch("moved", "start", "two")
            run_git("push", "-q", "origin", "moved:main")
            @test land("changed") == (; code = 2, text = "changed has a conflict with main. Merge it by hand, and start the command again. The files: start\n")
            @test land("nothing") == (; code = 2, text = "there is no branch nothing\n")
            @test all(arguments -> land(arguments...).code == 2, [(), ("facts", "moved"), ("facts", "--compare", "a; b"), ("facts", "--compare"), ("--unknown",)])
            @test isempty(read_state(run_git).entries)
        end
    end
end
