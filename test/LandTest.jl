# The command that lands a branch, `.github/land.sh`, the command that only tests one, `.github/test-branch.sh`, the jobs of an entry in the workflow, the start of the night run, `.github/start-night.sh`, its jobs, the known causes of its differences, its record of the tests of Julia, and the check of each day, `check-test-files.sh`. A repository in a folder stands for GitHub, and a
# program `gh` gives the results. An entry has no result while the file `held` names a file of its branch. An entry with a file `red` did not pass, and each
# other one is green. The number of a run is its commit. The file `faulty` names the files of the branches whose runs have a red job before their end, and
# `stopped` the runs that a command stopped, which GitHub refuses when there is a file `refused`. The command of a branch in the file `cut-off` gets no answer. For the check, a program `julia` gives the text of the file `answer`.

load_helpers("KnownDifferences")

"The files of the tool that compares two nights of the tests of Julia."
module NightOfTests
    using SHA: sha1
    foreach(name -> include(joinpath(dirname(@__DIR__), "comparison", "julia-tests", "$name.jl")), ("TestRow", "TestLists", "TestReason", "TestRecord", "TestReport"))
end

const LAND_COMMAND, CHECK_COMMAND = joinpath(dirname(@__DIR__), ".github", "land.sh"), joinpath(@__DIR__, "check-test-files.sh")
const TEST_COMMAND = joinpath(dirname(@__DIR__), ".github", "test-branch.sh")
const SHARE_COMMAND = joinpath(dirname(@__DIR__), ".github", "share-work.jl")
const NIGHT_COMMAND = joinpath(dirname(@__DIR__), ".github", "start-night.sh")
const PROGRAM_OF_RESULTS = raw"""
    #!/bin/bash
    cd "$TRIED_FOLDER"
    # Without a list of commits, the command asks for the page or the log of a run.
    case "$*" in
      "run list "*headSha*) ;;
      "run cancel "*) echo "$3 $GH_TOKEN" >> stopped; [ ! -e refused ]; exit ;;
      "repo view "*) echo owner; exit 0 ;;
      "auth token -u "*) echo "login-of-$4"; exit 0 ;;
      "api "*/runs/*/jobs*) commit=${2#*/runs/}; git -C github ls-tree --name-only "${commit%%/*}^2" | grep -qxFf faulty && echo true; exit 0 ;;
      *) echo "the page of the run"; exit 0 ;;
    esac
    tr '\0' '\n' < /proc/$PPID/cmdline | grep -qxFf cut-off && exit 1
    echo look >> looks
    git -C github for-each-ref --format='%(objectname)' refs/heads/queue >> seen
    sort -u seen | while read -r commit; do
      if git -C github ls-tree --name-only $commit^2 | grep -qxFf held; then echo "$commit waiting $commit"
      elif git -C github ls-tree --name-only $commit | grep -qx red; then echo "$commit red $commit"
      else echo "$commit green $commit"; fi
    done
    """

const PROGRAM_OF_COUNTS = raw"""
    #!/bin/bash
    cd "$TRIED_FOLDER"
    echo run >> runs
    cat answer
    """

"""
Call a function with a folder that has the repository `github` and a clone `work` with some branches, and with functions for the clone. A branch adds a file
with its name. `hold` names the files of the branches whose entries have no result, `add_red_job` those of the branches whose runs have a red job, and `cut_off` the branches whose commands get no
answer of GitHub.
"""
with_queue(action, branches...) = mktempdir() do folder
    settings = ["PATH" => "$folder:$(ENV["PATH"])", "TRIED_FOLDER" => folder, "GIT_CONFIG_GLOBAL" => "/dev/null", "GIT_CONFIG_SYSTEM" => "/dev/null",
                ("GIT_$(role)_$part" => "agent" for role in ("AUTHOR", "COMMITTER") for part in ("NAME", "EMAIL"))...]
    work = joinpath(folder, "work")
    run_git(arguments...) = readchomp(addenv(`git -C $work $(collect(arguments))`, settings...))
    programs = ("gh" => PROGRAM_OF_RESULTS, "julia" => PROGRAM_OF_COUNTS, "notify-send" => "#!/bin/bash\n")
    foreach(((name, text),) -> (write(joinpath(folder, name), text); chmod(joinpath(folder, name), 0o755)), programs)
    run(`git init -q --bare -b main $(joinpath(folder, "github"))`)
    run(pipeline(`git clone -q $(joinpath(folder, "github")) $work`; stderr = devnull))
    add_commit(file, text = "") = (mkpath(dirname(joinpath(work, file))); write(joinpath(work, file), text); run_git("add", "-A"); run_git("commit", "-q", "-m", "add $file"))
    add_branch(branch, file, text = "") = (run_git("checkout", "-q", "-b", branch); add_commit(file, text); run_git("checkout", "-q", "main"))
    add_commit("start")
    run_git("push", "-q", "origin", "main")
    foreach(branch -> add_branch(branch, branch), branches)
    hold(files...) = write(joinpath(folder, "held"), join(files .* "\n"))
    add_red_job(files...) = write(joinpath(folder, "faulty"), join(files .* "\n"))
    cut_off(branches...) = write(joinpath(folder, "cut-off"), join(branches .* "\n"))
    hold()
    add_red_job()
    cut_off()
    start_command(command) = open(pipeline(ignorestatus(addenv(Cmd(command; dir = work), settings...)); stderr = joinpath(folder, "errors")))
    start(arguments...) = start_command(`$LAND_COMMAND --pause 0.05 $(collect(arguments))`)
    check_files(arguments...) = finish(start_command(`$CHECK_COMMAND $(collect(arguments))`))
    finish_with_errors(process) = (result = finish(process); (; result.code, text = result.text * read(joinpath(folder, "errors"), String)))
    land(arguments...) = finish_with_errors(start(arguments...))
    test_branch(arguments...) = finish_with_errors(start_command(`$TEST_COMMAND $(collect(arguments))`))
    action((; folder, run_git, add_branch, hold, add_red_job, cut_off, start, land, test_branch, check_files))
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

    @testset "a branch that is there only for its tests never lands" begin
        with_queue("facts", "area/tasks") do (; run_git, land)
            # The first parent of this merge is the newest `main`, as that of an entry.
            foreach(arguments -> run_git(arguments...), [("checkout", "-q", "-b", "merge"), ("merge", "-q", "--no-ff", "--no-edit", "facts"), ("push", "-q", "origin", "merge:queue/test-facts"), ("checkout", "-q", "main")])
            (; code, text) = land("area/tasks")
            @test code == 0 && startswith(text, "queue/3-area/tasks is entry 1 of the queue") && contains(text, "\nlanded queue/3-area/tasks\n") && !contains(text, "test-facts")
            (; files, entries) = read_state(run_git)
            @test files == ["area", "start"] && endswith(only(entries), "refs/heads/queue/test-facts")
        end
    end

    @testset "the command for the tests of a branch lands nothing" begin
        with_queue("facts", "tasks") do (; run_git, add_branch, land, test_branch)
            @test land("tasks").code == 0
            (; code, text) = test_branch("facts", "--compare", "proof,merges")
            @test code == 0 && startswith(text, "GitHub tests queue/test-facts, commit ") && endswith(text, "remove it: git push origin :queue/test-facts\n")
            commit = first(split(only(read_state(run_git).entries)))
            # The run gets the merge with the newest `main`, and its comparisons, but the merge does not stand on the newest `main`.
            @test split(run_git("ls-tree", "--name-only", commit)) == ["facts", "start", "tasks"] && run_git("log", "-1", "--format=%B", commit) == "Test facts: add facts\n\nComparisons: proof merges\n"
            @test run_git("rev-parse", "$commit^1") == run_git("rev-parse", "origin/main^1") && run_git("rev-parse", "$commit^2") == run_git("rev-parse", "facts")
            @test test_branch("facts") == (; code = 2, text = "there is a test already. When its run ended, remove it: git push origin :queue/test-facts\n")
            add_branch("more", "more")
            @test land("more").code == 0 && read_state(run_git).files == ["more", "start", "tasks"] && length(read_state(run_git).entries) == 1
            run_git("push", "-q", "origin", ":queue/test-facts")
            foreach(branch -> add_branch(branch, "start", branch), ["changed", "moved"])
            @test land("moved").code == 0
            @test test_branch("changed") == (; code = 2, text = "changed has a conflict with main. Merge it by hand, and start the command again. The files: start\n")
            @test test_branch("nothing") == (; code = 2, text = "there is no branch nothing\n") && all(arguments -> test_branch(arguments...).code == 2, [(), ("facts", "more"), ("facts", "--compare", "a; b"), ("--pause", "3")])
            @test isempty(read_state(run_git).entries)
        end
    end

    @testset "a name that is no comparison ends the command before the queue" begin
        with_queue() do (; run_git, add_branch, land)
            add_branch("facts", "test/run-comparisons.jl", "    \"proof\" => (; helper = 1),\n    \"git-merges\" => (; helper = 1),\n")
            @test land("facts", "--compare", "all,proof,merges") == (; code = 2, text = "there is no comparison all merges. The comparisons are git-merges proof\n")
            @test read_state(run_git) == (; files = ["start"], entries = [])
            @test land("facts", "--compare", "proof,git-merges").code == 0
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

    @testset "a red job ends the command and the run of its entry before the end of the run" begin
        with_queue("facts", "faulty", "tasks") do (; folder, run_git, hold, add_red_job, start)
            hold("facts", "faulty", "tasks")
            facts, faulty, tasks = map(branch -> (process = start(branch); readline(process); process), ["facts", "faulty", "tasks"])
            runs = map(branch -> first(split(run_git("ls-remote", "origin", "refs/heads/queue/*-$branch"))), ["faulty", "tasks"])
            add_red_job("faulty")
            touch(joinpath(folder, "refused"))
            # The entry before it has no result, so its fault can be there.
            (; code, text) = finish(faulty)
            @test code == 1 && startswith(text, "the tests of queue/5-faulty did not pass\nqueue/3-facts before it has no result yet. ") &&
                  endswith(text, "the page of the run\nGitHub did not stop the run $(first(runs)), so its jobs that work now go on to their end\n")
            @test contains(readline(tasks), "GitHub did not stop the run $(last(runs))") && contains(readline(tasks), "so tasks enters again") && contains(readline(tasks), "is entry 2 of the queue")
            # The stop of a run has the login of the owner of the repository.
            @test readlines(joinpath(folder, "stopped")) == runs .* " login-of-owner" && read_state(run_git).files == ["start"]
            hold()
            @test finish(facts).code == finish(tasks).code == 0 && read_state(run_git) == (; files = ["facts", "start", "tasks"], entries = [])
        end
    end

    # `on-red` has the commit of `red` too, and `on-facts` the one of `facts`.
    with_two_branches(action) = with_queue("red", "facts") do queue
        foreach(base -> (queue.run_git("checkout", "-q", base); queue.add_branch("on-$base", "on-$base")), ("red", "facts"))
        enter(branch) = (process = queue.start(branch); readline(process); process)
        action((; queue..., enter))
    end

    @testset "a branch with the commit of a red entry enters again only by hand" begin
        with_two_branches() do (; folder, run_git, enter, hold, land)
            hold("red")
            red, on_red = enter.(["red", "on-red"])
            commit = run_git("log", "-1", "--format=%h %s", "red")
            hold()
            @test finish(red).code == 1 && finish(on_red) == (; code = 2, text = "")
            @test startswith(read(joinpath(folder, "errors"), String), "queue/3-red left the queue and is not green, and on-red has 1 of its commits that are not on main:\n  $commit\non-red does not enter again")
            @test read_state(run_git) == (; files = ["start"], entries = [])
            foreach(arguments -> run_git(arguments...), [("checkout", "-q", "on-red"), ("rm", "-q", "red"), ("commit", "-q", "-m", "the repair")])
            @test land("on-red").code == 0 && read_state(run_git) == (; files = ["on-red", "start"], entries = [])
        end
    end

    @testset "a branch enters again behind the entry whose commit it has" begin
        with_two_branches() do (; run_git, enter, hold, cut_off)
            hold("red", "facts")
            red, facts, on_facts = enter.(["red", "facts", "on-facts"])
            cut_off("on-facts")
            hold("facts")
            @test finish(red).code == 1 && contains(readline(facts), "so facts enters again") && contains(readline(facts), "is entry 1 of the queue")
            cut_off()
            @test contains(readline(on_facts), "so on-facts enters again") && contains(readline(on_facts), "is entry 2 of the queue")
            hold()
            @test finish(facts).code == finish(on_facts).code == 0 && read_state(run_git) == (; files = ["facts", "on-facts", "start"], entries = [])
        end
    end

    @testset "without its command, an entry with $result keeps the branch behind it $place" for (result, place, held) in (("no result", "out", "facts"), ("a green result", "in", "on-facts"))
        with_two_branches() do (; run_git, enter, hold)
            hold("red", held)
            red, facts, on_facts = enter.(["red", "facts", "on-facts"])
            kill(facts, Base.SIGKILL)
            hold(held)
            @test finish(red).code == 1 && contains(readline(on_facts), "so on-facts enters again") == (place == "in")
            hold()
            @test finish(on_facts).code == (place == "in" ? 0 : 2) && read_state(run_git).files == (place == "in" ? ["facts", "on-facts", "start"] : ["start"])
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

"The groups of jobs of some works at GitHub, each job with its works. `runs` has the lines of the last runs with the seconds of their works, the oldest run first."
share_work(works, runs = String[]; messages = devnull) = mktempdir() do folder
    foreach((number, lines) -> write(joinpath(folder, "$(number + 8).tsv"), lines), eachindex(runs), runs)
    lines = readlines(pipeline(`$(Base.julia_cmd()) --startup-file=no $SHARE_COMMAND $folder $works`; stderr = messages))
    return NamedTuple(Symbol(first(split(line, '='))) => [split(found[1]) for found in eachmatch(r"\"([^\"]*)\"", line)] for line in lines)
end

@testset "a red job ends the other jobs of its group in an entry, and not in a run that only tests a branch" begin
    workflow = read(joinpath(dirname(@__DIR__), ".github", "workflows", "tests.yml"), String)
    groups = [found[1] for found in eachmatch(r"^      matrix:\n        work: \$\{\{ fromJSON\(needs\.documents\.outputs\.(\w+)\) \}\}$"m, workflow)]
    @test groups == ["early", "first", "second"]
    @test [found[1] for found in eachmatch(r"^      fail-fast: (.*)$"m, workflow)] == fill("\${{ !startsWith(github.ref, 'refs/heads/queue/test-') }}", length(groups))
end

@testset "a red work ends its job in $name: $(length(works)) of 3 works run" for (name, works) in ("queue/3-facts" => ["test-files", "proof"], "main" => ["test-files", "proof"], "queue/test-facts" => ["test-files", "proof", "language"])
    folder = dirname(@__DIR__)
    step = match(r"^        name: The tests\n        shell: bash\n        run: \|\n((?:          .*\n)+)"m, read(joinpath(folder, ".github", "workflows", "tests.yml"), String))[1]
    mktempdir() do job
        symlink(joinpath(folder, "comparison"), joinpath(job, "comparison"))
        write(joinpath(job, "step"), replace(step, r"^          "m => ""))
        # The program stands for Julia. It names its work, and the work in the file `red` does not pass.
        write(joinpath(job, "julia"), "#!/bin/bash\necho \"\$*\"\n! grep -q -- \"\$(cat red)\" <<< \"\$*\"\n")
        chmod(joinpath(job, "julia"), 0o755)
        environment = ("PATH" => "$job:$(ENV["PATH"])", "GITHUB_REF" => "refs/heads/$name", "WORK" => "test-files:2/11 proof:1/2 language")
        # GitHub starts a step with these options.
        run_step(red) = (write(joinpath(job, "red"), red); success(addenv(Cmd(`bash --noprofile --norc -eo pipefail step`; dir = job), environment...)))
        commands = ["--project test/runtests.jl --part 2/11 --limit 360", "--project test/run-comparisons.jl proof --part 1/2 --limit 600", "--project=comparison comparison/compare.jl language --land --time 600 --processes 3"]
        @test !run_step(" proof ") && readlines(joinpath(job, "tests.txt")) == commands[eachindex(works)]
        foreach(file -> rm(joinpath(job, file); force = true), ("tests.txt", "times.tsv"))
        @test run_step("nothing") && readlines(joinpath(job, "tests.txt")) == commands && first.(split.(readlines(joinpath(job, "times.tsv")), '\t')) == ["test-files", "proof", "language"]
    end
end

@testset "the random comparisons start after a red test file only in a run that only tests a branch" begin
    workflow = read(joinpath(dirname(@__DIR__), ".github", "workflows", "tests.yml"), String)
    condition = match(r"^  second:\n    needs: \[documents, build, first\]\n    if: \$\{\{ (.*) \}\}$"m, workflow)[1]
    # The condition reads as Julia with other quotes.
    starts = eval(:((ref, first, build, second, is_cancelled) -> begin
        cancelled() = is_cancelled
        startsWith(text, start) = startswith(text, start)
        github = (; ref = "refs/heads/$ref")
        needs = (; first = (; result = first), build = (; result = build), documents = (; outputs = (; second)))
        $(Meta.parse(replace(condition, '\'' => '"')))
    end))
    does_start(ref, first; build = "success", second = "[\"proof\"]", is_cancelled = false) = @invokelatest starts(ref, first, build, second, is_cancelled)
    names = ["main", "queue/3-facts", "queue/test-facts"]
    @test all(name -> does_start(name, "success") && does_start(name, "skipped"), names)
    @test filter(name -> does_start(name, "failure"), names) == filter(name -> does_start(name, "cancelled"), names) == ["queue/test-facts"]
    @test !does_start("queue/test-facts", "failure"; build = "failure")
    @test !any(name -> does_start(name, "success"; second = "[]") || does_start(name, "success"; second = "") || does_start(name, "success"; is_cancelled = true), names)
end

@testset "the jobs of an entry make each round of its comparisons one time" begin
    folder = dirname(@__DIR__)
    random_kinds = [found[1] for found in eachmatch(r"^    \"([a-z-]+)\" => \(; helper"m, read(joinpath(folder, "test", "run-comparisons.jl"), String))]
    command_kinds = [found[1] for found in eachmatch(r"^    ([a-z]+) = \(; file"m, read(joinpath(folder, "comparison", "compare.jl"), String))]
    # The workflow finds the command of a kind by its name.
    @test length(random_kinds) > 30 && length(command_kinds) >= 8 && allunique(["test-files"; random_kinds; command_kinds])
    # With rounds until a time, each run tests other seeds, and an entry can fail for a fault that it did not make.
    @test contains(read(joinpath(folder, ".github", "workflows", "tests.yml"), String), " comparison/compare.jl \"\$kind\" --land ")

    works = ["test-files"; random_kinds; command_kinds]
    seconds = Dict(work => 10 + 37 * place % 300 for (place, work) in enumerate(works))
    seconds["test-files"], seconds[first(command_kinds)] = 3000, 900
    times = join("$work\t$count\n" for (work, count) in seconds)
    groups = share_work(works, [times])
    jobs = reduce(vcat, groups)
    # A kind of the commands has no parts. The parts of each other work are all there, one time.
    get_work(part) = first(split(part, ':'))
    parts = sort!(reduce(vcat, jobs))
    for work in works
        found = [part for part in parts if get_work(part) == work]
        @test found == [work] || !(work in command_kinds) && sort(found) == sort(["$work:$part/$(length(found))" for part in eachindex(found)])
    end
    count_seconds(part) = (words = split(part, ('/', ':')); seconds[words[1]] / (length(words) == 1 ? 1 : parse(Int, words[3])))
    @test all(job -> job == [first(command_kinds)] || sum(count_seconds, job) <= 520, jobs)
    # The comparisons by commands do not wait for the build, and the random comparisons wait for the test files.
    @test keys(groups) == (:early, :first, :second) && issubset(get_work.(reduce(vcat, groups.early)), command_kinds)
    @test count(job -> any(==("test-files") ∘ get_work, job), groups.first) == length(groups.first) == count(startswith("test-files"), parts) == 10
    # A round has 18 jobs, and the works fill two rounds.
    @test 18 * 520 < sum(values(seconds)) <= 2 * 18 * 520 && length(groups.early) + length(groups.first) == length(groups.second) == 18

    # Two rounds are the most, also when their jobs become too long. Then a warning comes.
    for (seconds_of_all, has_warning) in ((0.98 * 36 * 520, false), (1.02 * 36 * 520, true), (2 * 36 * 520, true))
        messages, factor = IOBuffer(), seconds_of_all / sum(values(seconds))
        @test sum(length, share_work(works, [join("$work\t$(round(Int, factor * count))\n" for (work, count) in seconds)]; messages)) == 36
        @test startswith(String(take!(messages)), "::warning::the tests need ") == has_warning
    end

    # A short entry has all jobs at the same time. A new work counts 100 s, a job has 300 s, and there are never more jobs than works.
    @test share_work(["new", "newer"]) == (; early = [], first = [["new", "newer"]], second = []) && share_work(String[]) == (; early = [], first = [], second = [])
    @test share_work(["proof", "test-files", "language"], ["proof\t100\ntest-files\t200\nlanguage\t9000\n"]) == (; early = [["language"]], first = [["test-files", "proof"]], second = [])
    @test sort(only.(share_work(["new"], ["new\t2400\n"]).first)) == sort(["new:$part/8" for part in 1:8])
    @test length(share_work(["new", "proof"], ["proof\t301\n"]).first) == 2
    # When GitHub gives no times of the last runs, the file in the repository still has a time of each long work, so no job is longer than 10 minutes.
    @test sum(length, share_work(works)) == 36 && share_work(works, ["proof\t301\n"]) != share_work(works) && length(share_work(["test-files"]).first) >= 8
    # The middle one of the last five times counts, so the two slow machines and the old time change nothing.
    @test share_work(["proof"], ["proof\t$count\n" for count in (9000, 9000, 290, 280, 9000, 270, 9000)]).first == [["proof"]]
    # Together the parts have the seeds of the whole comparison.
    @test all(sort!(reduce(vcat, [select_part(1000:999+count, "$part/$parts") for part in 1:parts])) == 1000:999+count for parts in 1:4, count in (4, 8, 24, 200))
end

@testset "a day has one night run" begin
    make_run(; number = 5, title = "night", day = "today", conclusion = "failure") =
        """{"databaseId": $number, "displayTitle": "$title", "createdAt": "$(readchomp(`date -u -d $day +%FT%TZ`))", "conclusion": "$conclusion"}"""
    # What the command prints for the runs that GitHub has. The program `gh` prints its command when it does not ask for the runs.
    start_night(runs, arguments...) = mktempdir() do folder
        write(joinpath(folder, "runs"), "[$(join(runs, ", "))]")
        write(joinpath(folder, "gh"), "#!/bin/bash\n[ \"\$1 \$2\" = 'run list' ] && cat $folder/runs || echo \"\$*\"\n")
        chmod(joinpath(folder, "gh"), 0o755)
        readchomp(addenv(`$NIGHT_COMMAND $(collect(arguments))`, "PATH" => "$folder:$(ENV["PATH"])", "GITHUB_RUN_ID" => "7"))
    end
    start = "workflow run night.yml --ref main"
    @test start_night([make_run()]) == "the run 5 is the night run of $(readchomp(`date -u +%F`))"
    @test start_night([make_run(; conclusion = "")], "--find") == "5"
    @testset "a day with $name has no night run" for (name, runs) in ("no run" => [], "a run of the day before" => [make_run(; day = "yesterday")],
            "a run by hand" => [make_run(; title = "by hand proof 20 1000")], "a cancelled run" => [make_run(; conclusion = "cancelled")], "the run that asks" => [make_run(; number = 7)])
        @test start_night(runs) == start
        @test isempty(start_night(runs, "--find"))
    end
end

@testset "a night has the tests of Julia, and a run by hand has them only by their name" begin
    plan = match(r"^ +has_julia_tests=true.*?GITHUB_OUTPUT\"$"ms, read(joinpath(dirname(@__DIR__), ".github", "workflows", "night.yml"), String)).match
    # The jobs of a run, and whether it has the tests of Julia. `night` is the number of an earlier night run of the day.
    plan_night(; kind = "", event = "workflow_dispatch", night = "") = mktempdir() do folder
        mkpath(joinpath(folder, ".github")), mkpath(joinpath(folder, "comparison"))
        write(joinpath(folder, "comparison", "compare.jl"), "    reader = (; file = \"ReaderComparison\")\n    var\"julia-tests\" = (; file = \"JuliaTestsComparison\")\n")
        for (path, text) in (".github/start-night.sh" => "echo $night", "julia" => "echo '[{\"name\": \"store\", \"kind\": \"store\", \"skipped\": 0}]'")
            write(joinpath(folder, path), "#!/bin/bash\n$text\n")
            chmod(joinpath(folder, path), 0o755)
        end
        output = joinpath(folder, "output")
        run(pipeline(addenv(Cmd(`bash -euo pipefail -c $plan`; dir = folder), "PATH" => "$folder:$(ENV["PATH"])", "KIND" => kind, "SEED" => "", "EVENT" => event,
                            "GITHUB_OUTPUT" => output, "GITHUB_STEP_SUMMARY" => joinpath(folder, "summary")); stdout = devnull))
        answers = Dict(split(line, '='; limit = 2) for line in eachline(output))
        [found[1] for found in eachmatch(r"\"name\":\"([a-z-]+)\"", answers["jobs"])], answers["has_julia_tests"] == "true"
    end
    all_jobs = ["store", "reader", "faults", "clone"]
    @test plan_night() == plan_night(; event = "schedule") == (all_jobs, true)
    @test plan_night(; event = "schedule", night = "5") == ([], false)
    @test plan_night(; kind = "julia-tests") == ([], true)
    @test plan_night(; kind = "store") == (["store"], false)
end

@testset "a night compares the tests of Julia with the last night that has a record" begin
    make_artifact(run; branch = "main", repository = 1, expired = false) =
        """{"expired": $expired, "created_at": "2026-12-2$(run)T02:00:00Z", "workflow_run": {"id": $run, "repository_id": 1, "head_repository_id": $repository, "head_branch": "$branch"}}"""
    # The run whose record the command takes, or `nothing`. The program `gh` prints its command when it does not ask for the records.
    find_night(artifacts...) = mktempdir() do folder
        write(joinpath(folder, "artifacts"), "{\"artifacts\": [$(join(artifacts, ", "))]}")
        write(joinpath(folder, "gh"), "#!/bin/bash\n[ \"\$1\" = api ] && cat $folder/artifacts || echo \"\$*\"\n")
        chmod(joinpath(folder, "gh"), 0o755)
        command = joinpath(dirname(@__DIR__), ".github", "find-julia-tests.sh")
        text = readchomp(addenv(`$command before`, "PATH" => "$folder:$(ENV["PATH"])", "GITHUB_RUN_ID" => "7", "GITHUB_REPOSITORY" => "owner/project"))
        found = match(r"^run download (\d+) -R owner/project --name julia-tests --dir before\n", text)
        found === nothing ? nothing : found[1]
    end
    @test find_night(make_artifact(3), make_artifact(5), make_artifact(4)) == "5"
    @test find_night(make_artifact(3), make_artifact(5; branch = "other"), make_artifact(6; repository = 2), make_artifact(4; expired = true), make_artifact(7)) == "3"
    @test find_night() === nothing
end

@testset "a night is red for a check of Julia that passed in the night before" begin
    (; TestRow, write_night, read_night, compare_with_night, list_refused_rows, list_missing_rows, print_report) = NightOfTests
    make_row(check, result; line = 1, class = "counts", program = "f() = $check") = TestRow("core", line, class, "", 1, check, class == "counts" ? program : "", result, result == "passes" ? "" : "no `$check`")
    # What a night says about the rows of the night before, and its report.
    function compare(before, rows; julia = string(VERSION), lost = Dict{String,String}())
        mktempdir() do folder
            write_night(folder, before, julia, "2026-12-29", lost)
            change = compare_with_night(read_night(folder), rows, "2026-12-30")
            return change, sprint(output -> print_report(output, rows, "abc", change))
        end
    end
    get_checks(rows) = [row.check for row in rows]
    before = [make_row("a", "passes"), make_row("b", "passes"; line = 2), make_row("c", "refused"; line = 3), make_row("d", "passes"; line = 4)]

    change, report = compare(before, before)
    @test isempty(list_refused_rows(change)) && isempty(list_missing_rows(change, string(VERSION))) && isempty(change.lost)
    @test contains(report, "## Since the night of 2026-12-29\n\nAs many checks pass as in the night of 2026-12-29.\n") && !contains(report, "Passed in")

    # `b` is refused and `d` gives another result, which is red without the night before. A check that did not pass before is not red. The place of a check can change.
    now = [make_row("c", "refused"; line = 1), make_row("a", "passes"; line = 7), make_row("b", "refused"; line = 8), make_row("d", "differs"; line = 9)]
    change, report = compare(before, now)
    @test get_checks(list_refused_rows(change)) == ["b"] && get_checks(change.stopped) == ["b", "d"] && isempty(list_missing_rows(change, string(VERSION)))
    @test contains(report, "\n2 fewer checks pass than in the night of 2026-12-29.\n") && contains(report, "| core.jl:8 | `` b `` | no `b` |\n| core.jl:9 | `` d `` | no `d` |\n")

    # The next night has the same checks. It is not red again, and it keeps the first night of each lost check until the check passes.
    lost = change.lost
    change, report = compare(now, [now[1:3]; make_row("d", "passes")]; lost)
    @test isempty(change.stopped) && length(lost) == 2 && change.lost == filter(((key, _),) -> key in keys(change.lost), lost) && length(change.lost) == 1
    @test contains(report, "| Passed in an earlier night, and does not pass now | Code | First night without a pass |\n|---|---|---|\n| core.jl:8 | `` b `` | 2026-12-30 |\n")

    # A check without a row is red with the same version of Julia. The tool can cut a check in another way, and a person can say that a check is about the implementation.
    change, _ = compare(before, before[1:3])
    @test get_checks(list_missing_rows(change, string(VERSION))) == ["d"] && isempty(list_missing_rows(change, "1.99.0"))
    change, _ = compare(before, [make_row("a", "passes"; program = "g() = a"), make_row("b", "refused"; program = "g() = b"), make_row("c", "refused"), make_row("d", ""; class = "implementation")])
    @test get_checks(change.stopped) == ["b"] && isempty(change.missing_rows) && length(change.lost) == 1
    @test get_checks(first(compare(before, [before[1:3]; make_row("d", ""; class = "can not be cut")])).missing_rows) == ["d"]
end

@testset "a fault of the server is no refused check of Julia" begin
    (; TestRow, read_result, print_report) = NightOfTests
    make_answer(problems...; errors = [], passed = 0) = Dict("errors" => [Dict("message" => error) for error in errors], "tests" => Dict("passed" => passed, "problems" => collect(problems)))
    problem = Dict("outcome" => "stopped", "exception" => "MethodError", "reason" => "no method fits")
    @testset "$result" for (answer, result, message) in ((make_answer(; passed = 1), "passes", ""), (make_answer(), "refused", "the test does not run"), (make_answer(; errors = ["one", "two", "one"]), "refused", "one ⏎ two"),
            (make_answer(problem), "differs", "stopped: MethodError no method fits"), (make_answer(Dict("outcome" => "failed")), "differs", "failed"), (Dict("error" => "a fault in the server: the stack is full"), "fault", "a fault in the server: the stack is full"),
            (Dict("error" => "a fault in the server in the command set: killed"), "fault", "a fault in the server in the command set: killed"), (Dict("error" => "there is no branch a"), "refused", "the text"), (nothing, "refused", "the text"))
        @test read_result(answer, "the text") == (result, message)
    end
    rows = [TestRow("core", line, "counts", "", 1, "@test $line", "f() = $line", result, message) for (line, (result, message)) in enumerate(["passes" => "", "refused" => "no `a`", "fault" => "the stack is full", "differs" => "failed"])]
    report = sprint(output -> print_report(output, rows, "abc"))
    @test contains(report, "\n1 checks are refused, because Giulia does not have a feature, 1 give another result than in Julia, and 1 stop the server with a fault.\n")
    @test contains(report, "## Faults of the server: 1\n\n| Check | Code | Giulia |\n|---|---|---|\n| core.jl:3 | `` @test 3 `` | the stack is full |\n")
    @test contains(report, "| `core.jl` | 4 | 1 | 1 | 1 | 1 | 25.0 % | 0 |\n") && contains(report, "## The reasons for a refused check: 1\n")
end

@testset "a round is not red when each of its differences has a known cause" begin
    known = [KnownDifference("one-number", 1, ["store", "forms"], r"^the answer has (.*) \d+\nand not \1 \d+$"m, Date(2026, 1, 1), "", ""),
             KnownDifference("lost-line", 2, ["store"], r"^no line for .*$"m, Date(2026, 1, 1), "", "")]
    find(text, count; kind = "store") = find_known_causes(known, kind, text, count)
    number, line, other = "the answer has blocked 2\nand not blocked 1\n", "no line for f(Int)\n", "the answer has blocked 2\nand not passed 1\n"
    @test find(number, 1) == find(number * number, 2) == ["one-number"]
    @test find(line * number, 2) == ["one-number", "lost-line"]
    @testset "$name" for (name, causes) in ("one of two differences has no known cause" => find(number * other, 2), "a difference has no known cause" => find(other, 1),
            "the cause belongs to other kinds" => find(line, 1; kind = "forms"), "the round has no difference" => find(number, 0), "the round printed nothing" => find("", 1))
        @test isempty(causes)
    end
    # A line of the file with a kind that does not exist never fits.
    folder = dirname(@__DIR__)
    kinds = [found[1] for file in ("test/run-comparisons.jl", "comparison/compare.jl") for found in eachmatch(r"^    \"?([a-z-]+)\"? (?:=>|=) \(; (?:helper|file)"m, read(joinpath(folder, file), String))]
    causes = read_known_differences()
    @test all(difference -> !isempty(difference.kinds) && issubset(difference.kinds, kinds) && difference.fault > 0, causes) && allunique(difference.cause for difference in causes)
    # Each line has a text that it finds, and a similar text of another cause that stays red.
    @testset "$(difference.cause)" for difference in causes, kind in difference.kinds
        @test find_known_causes(causes, kind, difference.example, 1) == [difference.cause]
        @test isempty(find_known_causes(causes, kind, difference.example, 2)) && isempty(find_known_causes(causes, kind, difference.other, 1))
    end
end

@testset "the night run counts the rounds of each known cause, and names a line that nobody needs" begin
    list = ["old-and-needed", "old-and-lost", "new-and-lost", "old-and-back"]
    report = mktempdir() do folder
        write(joinpath(mkpath(joinpath(folder, "test")), "known-differences.tsv"),
              "# a comment\ncause\tfault\tkinds\tdate\tpattern\n" * join("$cause\t1\tstore\t$(startswith(cause, "new") ? "2999" : "2020")-01-01\tx\n" for cause in list))
        # This night is the run 7, and two of its jobs gave a file. The run 6 is the night before, and its last job has the counts.
        for (job, text) in ("store" => "known cause old-and-back: store, seed 1\n", "store 2" => "known cause old-and-back, other: store, seed 2\n", "forms" => "")
            write(joinpath(mkpath(joinpath(folder, "causes", "causes of $job")), "causes.txt"), text)
        end
        write(joinpath(folder, "gh"), raw"""
            #!/bin/bash
            time=2026-01-01T02:00:00.1Z
            case "$*" in
              "run list"*) echo 7; echo 6 ;;
              *runs/6/jobs*) echo 61 ;;
              *jobs/61/logs*) printf "$time old-and-needed: 3 rounds\r\n$time old-and-lost: 0 rounds\n" ;;
              *) echo "no answer for $*" >&2; exit 1 ;;
            esac
            """)
        chmod(joinpath(folder, "gh"), 0o755)
        command = joinpath(dirname(@__DIR__), ".github", "report-known-causes.sh")
        readlines(addenv(Cmd(`$command causes`; dir = folder), "PATH" => "$folder:$(ENV["PATH"])", "GITHUB_REPOSITORY" => "owner/project", "GITHUB_RUN_ID" => "7", "GITHUB_STEP_SUMMARY" => nothing))
    end
    @test report == ["old-and-needed: 0 rounds", "old-and-lost: 0 rounds, no round of 30 days needed this line: take it away", "new-and-lost: 0 rounds", "old-and-back: 2 rounds"]
end

@testset "the check of each day" begin
    with_queue() do (; folder, run_git, add_branch, check_files)
        check_folder, runs = joinpath(folder, "checks"), joinpath(folder, "runs")
        set_answer(lines...) = write(joinpath(folder, "answer"), join(lines, '\n'), '\n')
        land_file(branch, file, text = "") = (run_git("checkout", "-q", "main"); add_branch(branch, file, text); run_git("merge", "-q", branch); run_git("push", "-q", "origin", "main"); run_git("rev-parse", "--short", "main"))
        read_finding(text) = read(match(r"the finding is (.*)", text)[1], String)
        make_kinds(proof, merges) = "const COMPARISONS = Dict(\n    \"proof\" => (; helper = \"One\", short = $proof, night = 300),\n    \"small-merges\" => (; helper = \"Two\", short = $merges, night = 900))\n"

        # All files run one time, and the sum has no limit.
        commit = land_file("kinds", "test/run-comparisons.jl", make_kinds(16, 40))
        set_answer("the server: 8.6 s, 145 G instructions", "CloneTest   9 checks   39.0 s   98 % of the limit", "BinderTest   293 checks   9.0 s   15 % of the limit", "2 files passed, 302 checks, 48.1 s, 123,456 G instructions")
        @test check_files(check_folder) == (; code = 0, text = "all test files of main $commit need 123456 G instructions. All files passed\n") && countlines(runs) == 1
        @test check_files(check_folder) == (; code = 0, text = "main is $commit, as in the last run\n") && countlines(runs) == 1
        @test read(joinpath(check_folder, "counts.tsv"), String) |> contains(Regex("^\\S+\t$commit\tCloneTest\t98\n\\S+\t$commit\tBinderTest\t15\n\\S+\t$commit\tall\t123456\n\$"))

        # The finding also names the kind whose count became smaller before this check.
        land_file("fewer", "test/run-comparisons.jl", make_kinds(8, 41))
        last_commit = land_file("tasks", "tasks")
        @test check_files(check_folder).code == 0
        commit = land_file("facts", "test/FactsTest.jl")
        set_answer("CloneTest  over the limit of 462 G instructions  41.0 s   104 % of the limit", "BinderTest   293 checks   9.0 s   16 % of the limit", "FactsTest   7 checks   9.0 s   60 % of the limit",
                   "1 of 3 files did not pass, 300 checks, 59.1 s, 123,999 G instructions")
        (; code, text) = check_files(check_folder)
        @test code == 1 && startswith(text, "all test files of main $commit need 123999 G instructions. 1 of 3 files did not pass, 300 checks")
        finding = read_finding(text)
        @test contains(finding, "| File | Before | Now |\n|---|---|---|\n| FactsTest | 0 % | 60 % |\n| CloneTest | 98 % | 104 % |\n| all files | 123456 G | 123999 G |\n\n")
        @test contains(finding, "## The lands since $last_commit, with the test files that they changed\n\n- $commit add test/FactsTest.jl: FactsTest.jl\n")
        @test contains(finding, "| Kind | Before | Now |\n|---|---|---|\n| proof | 16 | 8 |\n\n") && contains(finding, "\nCloneTest  over the limit of 462 G instructions")

        # The next finding names only what changed after this one.
        land_file("values", "values")
        @test (finding = read_finding(check_files(check_folder).text); !contains(finding, "| Kind |") && !contains(finding, "| CloneTest |"))

        # A store over its limit is a finding too, also when each file passed.
        commit = land_file("store", "store")
        set_answer("the store with the server: 1.4 s, made with 714 G instructions, 102 % of the limit", "CloneTest   9 checks   39.0 s   98 % of the limit", "1 files passed, 9 checks, 48.1 s, 123,456 G instructions",
                   "the store with the server did not pass: it is over the limit of 700 G instructions")
        (; code, text) = check_files(check_folder)
        @test code == 1 && startswith(text, "all test files of main $commit need 123456 G instructions. the store with the server did not pass: it is over the limit of 700 G instructions\n")

        land_file("signs", "signs")
        set_answer("ERROR: no build")
        @test all(arguments -> check_files(arguments...).code == 2, [(), ("--limit",), (check_folder, "--limit", "100"), (check_folder,)])
    end
end
