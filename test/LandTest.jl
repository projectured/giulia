# The command that lands a branch, `.github/land.sh`, the jobs of an entry in the workflow, and the check of the budget after the lands, `check-budget.sh`. A repository in a folder stands for
# GitHub, and a program `gh` gives the results. An entry has no result while the file `held` names a file of its branch. An entry with a file `red` did not
# pass, and each other one is green. For the check, a program `julia` gives the text of the file `answer`, with the next line of the file
# `shares` in the place of `SHARE`.

const LAND_COMMAND, BUDGET_COMMAND = joinpath(dirname(@__DIR__), ".github", "land.sh"), joinpath(@__DIR__, "check-budget.sh")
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

const PROGRAM_OF_SHARES = raw"""
    #!/bin/bash
    cd "$TRIED_FOLDER"
    echo run >> runs
    touch shares
    sed "s/SHARE/$(head -1 shares)/" answer
    sed -i 1d shares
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
    programs = ("gh" => PROGRAM_OF_RESULTS, "julia" => PROGRAM_OF_SHARES, "notify-send" => "#!/bin/bash\n")
    foreach(((name, text),) -> (write(joinpath(folder, name), text); chmod(joinpath(folder, name), 0o755)), programs)
    run(`git init -q --bare -b main $(joinpath(folder, "github"))`)
    run(pipeline(`git clone -q $(joinpath(folder, "github")) $work`; stderr = devnull))
    add_commit(file, text = "") = (mkpath(dirname(joinpath(work, file))); write(joinpath(work, file), text); run_git("add", "-A"); run_git("commit", "-q", "-m", "add $file"))
    add_branch(branch, file, text = "") = (run_git("checkout", "-q", "-b", branch); add_commit(file, text); run_git("checkout", "-q", "main"))
    add_commit("start")
    run_git("push", "-q", "origin", "main")
    foreach(branch -> add_branch(branch, branch), branches)
    hold(files...) = write(joinpath(folder, "held"), join(files .* "\n"))
    hold()
    start_command(command) = open(pipeline(ignorestatus(addenv(Cmd(command; dir = work), settings...)); stderr = joinpath(folder, "errors")))
    start(arguments...) = start_command(`$LAND_COMMAND --pause 0.05 $(collect(arguments))`)
    check_budget(arguments...) = finish(start_command(`$BUDGET_COMMAND $(collect(arguments))`))
    land(arguments...) = (result = finish(start(arguments...)); (; result.code, text = result.text * read(joinpath(folder, "errors"), String)))
    action((; folder, run_git, add_branch, hold, start, land, check_budget))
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

@testset "the jobs of an entry make each round of its comparisons one time" begin
    folder = dirname(@__DIR__)
    # The jobs come from the text of the workflow, with one more kind that needs 1,000 s.
    share_command = match(r"^ +times='.*?^ +share_kinds\(\) \{.*?^          \}$"ms, read(joinpath(folder, ".github", "workflows", "tests.yml"), String)).match
    kinds = ["slow"; [found[1] for found in eachmatch(r"^    \"([a-z-]+)\" => \(; helper"m, read(joinpath(folder, "test", "run-comparisons.jl"), String))]]
    share(kinds) = readlines(`bash -euo pipefail -c $(replace(share_command, "times='" => "times=' slow 1000"; count = 1) * "\nkinds='$(join(kinds, ' '))'\nshare_kinds")`)
    jobs = share(kinds)
    works = sort!(reduce(vcat, [split(chopprefix(job, "run-comparisons.jl ")) for job in jobs]))
    @test length(kinds) > 30 && all(startswith("run-comparisons.jl "), jobs)
    @test unique(first.(split.(works, ':'))) == sort(kinds)
    for kind in kinds
        parts = [work for work in works if first(split(work, ':')) == kind]
        @test parts == [kind] || length(parts) > 1 && parts == ["$kind:$part/$(length(parts))" for part in eachindex(parts)]
    end
    # A runner can be two times slower than the one of the table, and a job with 450 s then ends in its limit.
    seconds = Dict(found[1] => parse(Int, found[2]) for found in eachmatch(r"([a-z-]+) (\d+)", match(r"times='(.*?)'"s, share_command)[1]))
    count_seconds(work) = (parts = split(work, ('/', ':')); get(seconds, parts[1], 100) / (length(parts) == 1 ? 1 : parse(Int, parts[3])))
    @test all(job -> sum(count_seconds, split(job)[2:end]) <= 450, share(kinds[2:end]))
    @test sort(share(["slow"])) == ["run-comparisons.jl slow:$part/4" for part in 1:4] && share(["numbers", "queues"]) == ["run-comparisons.jl numbers queues"]
    # Together the parts have the seeds of the whole comparison.
    @test all(sort!(reduce(vcat, [select_part(1000:999+count, "$part/$parts") for part in 1:parts])) == 1000:999+count for parts in 1:4, count in (4, 8, 24, 200))
end

@testset "the budget after the lands" begin
    with_queue() do (; folder, run_git, add_branch, check_budget)
        budget_folder, runs = joinpath(folder, "budget"), joinpath(folder, "runs")
        set_answer(lines...) = write(joinpath(folder, "answer"), join(lines, '\n'), '\n')
        land_file(branch, file) = (run_git("checkout", "-q", "main"); add_branch(branch, file); run_git("merge", "-q", branch); run_git("push", "-q", "origin", "main"); run_git("rev-parse", "--short", "main"))
        first_commit = run_git("rev-parse", "--short", "main")
        set_answer("the server: 8.6 s, 4.4 % beside the budget", "StoreTest   16,918 checks   3.2 s   0.9 %", "BinderTest   293 checks   9.0 s   2.0 %", "2 files passed, 17,211 checks, 9.1 s, 95.0 % of the budget",
                   "with the files that only GitHub runs: 115.0 % of the budget")
        @test check_budget(budget_folder) == (; code = 0, text = "main $first_commit needs 95.0 % of the budget, and the limit is 100 %. With the files that only GitHub runs, it is 115.0 %\nthe shares of the runs: 95.0, 95.0\n")
        # The first run of new code costs more, so the second one counts.
        @test countlines(runs) == 2
        @test check_budget(budget_folder) == (; code = 0, text = "main is $first_commit, as in the last run\n") && countlines(runs) == 2

        commit = land_file("facts", "test/FactsTest.jl")
        set_answer("StoreTest   16,918 checks   3.2 s   1.0 %", "BinderTest   293 checks   9.0 s   3.5 %", "FactsTest   7 checks   9.0 s   8.0 %", "3 files passed, 17,218 checks, 9.1 s, 104.6 % of the budget",
                   "the test files are over the budget. The files with the largest cost: FactsTest 8.0 %", "with the files that only GitHub runs: 124.6 % of the budget")
        (; code, text) = check_budget(budget_folder)
        @test code == 1 && contains(text, "main $commit needs 104.6 % of the budget, and the limit is 100 %. With the files that only GitHub runs, it is 124.6 %\n")
        finding = read(match(r"the finding is (.*)", text)[1], String)
        @test contains(finding, "| File | Before | Now |\n|---|---|---|\n| here | 95.0 % | 104.6 % |\n| all | 115.0 % | 124.6 % |\n| FactsTest | 0.0 % | 8.0 % |\n| BinderTest | 2.0 % | 3.5 % |\n\n")
        @test contains(finding, "\n- $commit add test/FactsTest.jl: FactsTest.jl\n")
        @test contains(finding, "The files with the largest cost: FactsTest 8.0 %\n")

        commit = land_file("tasks", "tasks")
        set_answer("StoreTest   16,918 checks   3.2 s   1.0 %", "FactsTest   failed   9.0 s   8.0 %", "1 of 2 files did not pass, 16,918 checks, 9.1 s, 104.0 % of the budget",
                   "with the files that only GitHub runs: 124.0 % of the budget")
        (; code, text) = check_budget(budget_folder, "--limit", "110")
        @test code == 1 && contains(read(match(r"the finding is (.*)", text)[1], String), "all files need 124.0 %. 1 of 2 files did not pass")

        # Each case has the shares that the runs give, the number of the runs, the exit code, and the share that counts.
        cases = [("138.3 109.9 90.0 90.0", 2, 0, "109.9"), ("138.3 128.1 121.2 120.3", 4, 1, "120.3"), ("138.3 128.1 127.2 90.0", 3, 1, "127.2"), ("138.3 128.1 109.0 90.0", 3, 0, "109.0"),
                 ("120.0 120.9 90.0 90.0", 2, 1, "120.9"), ("150.0 140.0 130.0 120.0", 4, 1, "120.0"), ("118.0 119.5 121.0 121.9", 4, 1, "121.9")]
        for (number, (shares, run_count, expected_code, share)) in enumerate(cases)
            commit = land_file("shares-$number", "shares-$number")
            rm(runs)
            write(joinpath(folder, "shares"), join(split(shares), '\n'), '\n')
            set_answer("StoreTest   16,918 checks   3.2 s   1.0 %", "1 files passed, 16,918 checks, 9.1 s, SHARE % of the budget", "with the files that only GitHub runs: 130.0 % of the budget")
            (; code, text) = check_budget(budget_folder, "--limit", "110")
            @test (code, countlines(runs)) == (expected_code, run_count)
            @test startswith(text, "main $commit needs $share % of the budget, ") && contains(text, "the shares of the runs: $(join(split(shares)[1:run_count], ", "))\n")
            @test filter(line -> contains(line, "$commit\there"), readlines(joinpath(budget_folder, "budget.tsv"))) |> only |> endswith("\t$share")
        end

        land_file("values", "values")
        set_answer("ERROR: no build")
        @test all(arguments -> check_budget(arguments...).code == 2, [(), ("--limit", "100"), (budget_folder, "--limit"), (budget_folder, "--limit", "much"), (budget_folder,)])
    end
end
