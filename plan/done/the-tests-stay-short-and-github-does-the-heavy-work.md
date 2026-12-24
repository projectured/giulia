# The tests stay short, and GitHub does the heavy work

> **Status (2026-12-20):** written after a discussion with the owner, who made decisions 1 and 2 of section 2 on 2026-12-20. Approved by the
> owner on 2026-12-20 ("yes, approved, commit it and start step 1"). All 6 steps are on `main` since 2026-12-22, and measures 3 to 6 and 8 hold.
> The owner moved the plan here with two results open: the runs on a quiet machine (measures 1 and 2) and the three nights (measure 7). Section 16 has the results. The decisions that section 2 marks as proposals are the
> assistant's, and the owner approved them with the plan.

## 1. The goal

The owner, 2026-12-20: "I want GitHub CI tests for the giulia project. I also want to add guards to protect against the test framework becoming
so big and slow that the development cycle becomes slow and agents are continuously waiting on test results. Let's create a plan for this."

**The problem.** The tests grow with each plan, and one machine does all of their work:

- A test file has a limit of 60 s and 3,000 MB. All files together have no limit. [The plan of 2026-12-17](the-tests-run-in-many-processes.md)
  set 35 s for all files on 8 cores and measured 23.9 s. No command checks this number, and three days later all files take 60 to 116 s.
- A file that reaches its limit is split, so each file keeps its limit and the whole still grows. `SeedTest` became three files on 2026-12-20.
- On 2026-12-20, the test jobs of all sessions took 442 minutes together. The random comparisons and the fault runs were 326 of them.
- The same files take 60 s at night and 116 s beside other work. A limit by the clock then stops a run that has no fault, and the agent
  runs it again.
- No other machine runs the tests. [README.md](../../README.md) says what Giulia needs, and nothing shows that a clean machine with the
  official Julia can run it.

This plan answers one question:

**Which test work does an agent wait for, what bounds it, and which machine does the rest?**

| What the owner asked for | What the plan gives | Section |
|---|---|---|
| "GitHub CI tests" | A run of all test files on a clean machine of GitHub after each push, and a run of the heavy random work each night. | 6, 7 |
| "guards to protect against the test framework becoming so big and slow" | A budget for all test files, a limit of a file in the same unit, and a fixed size of the comparison before a land. | 4, 5 |
| "agents are continuously waiting on test results" | An agent waits for at most 90 s of test work before a land, with 8 free cores. No agent waits for GitHub. | 4, 8 |

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The job of GitHub: "agreed, it's B". Option B was: after each push to `main`, GitHub runs all test files on a clean machine with the official Julia. Each night, GitHub also runs the random comparisons with many rounds, and the fault runs. Before a land, an agent runs all test files and a short comparison of its part. The cost: a fault that only many rounds find reaches `main`, and shows up to one day later. | the owner, 2026-12-20 |
| 2 | The budget of all test files before a land: "agreed, the budget is 60 s". The number is the time that an agent waits for all files, with 8 free cores. | the owner, 2026-12-20 |
| 3 | The cuts of section 14: "agreed, make all the cuts and drop the SeedTest clone". Step 2 makes the cuts a to f, and for d it removes the clone of `SeedTest` and keeps the second clone of `CloneTest`. | the owner, 2026-12-21 |
| 4 | The limit of one file: "agreed, the limit of a file is 13 %". It replaces the 10 % of P4, because `CloneTest` keeps both of its clones and costs 11.8 % of the budget. | the owner, 2026-12-22 |
| 5 | "agreed, remove the second clone from CloneTest". It replaces the part of decision 3 that keeps this clone. The limit of a file stays 13 %. | the owner, 2026-12-22 |

The other decisions are proposals of the assistant, approved with the plan on 2026-12-20.

| | Proposal | Rejected |
|---|---|---|
| P1 | The test command counts the budget in a unit that the load of the machine does not move: the instructions in user mode, or the processor time. Step 1 selects the unit, and gives the count that equals 60 s. | The clock: the same files took 60 to 116 s on one day, so the work of other sessions would stop a run. |
| P2 | When all files run and their cost is over the budget, `runtests.jl` ends with exit code 1 and names the largest files. From 90 % on, it prints a line. Only the owner changes the budget. | A report of each day only: the whole grows between two reports, and the agent that adds a test does not see its cost. |
| P3 | The budget is a constant of the test command, beside the limits of a file. The clock number of decision 2 is also the limit of the row "the time of all test files on 8 cores" of [the plan of the measures](../pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md), which a quiet machine measures each day. | A second record of results in this plan. A row of the table of the measures as the only guard: its exact run would run all test files a second time before each land. |
| P4 | The limit of a file counts in the same unit, and it is a share of the budget. Decision 4 sets the share to 13 %. With 8 processes, such a file needs about 48 s. The clock keeps one job: it ends a file that hangs, after 180 s. | The limit of 60 s by the clock: `CloneTest` takes 52.6 s beside other work, so the load decides if it passes. |
| P5 | A test file has no check of a time. A check of a time is a measure, with a limit in [run-measures.jl](../../test/run-measures.jl). | The check `@elapsed(...) < 2` in `CheckerTest`, which got 2.4 s at a load of 9. |
| P6 | The comparison before a land has a fixed count of rounds for each kind, which takes at most 30 s with 8 free cores. `run-comparisons.jl <kind>` without a count runs it. | "20 to 100 rounds" as text in the guide: each agent selects a count, and the counts grow. |
| P7 | GitHub runs the tests on its standard runner, with the official build of the Julia version that the project names. | A runner on this machine: a pull request of a stranger can run code on it, and it takes the cores of the agents. A build of our branch of Julia on GitHub: a user has the official build, and that build takes about an hour. |
| P8 | The run after a push starts for each push to `main`, for each pull request, and by hand. It has a limit of 15 minutes. A push that changes only plans and documents runs only the check of the documents. | A run for each branch: the branches of the agents are not on GitHub. |
| P9 | A red run on `main` is a fault of `main`. The session that pushed reads the result before it ends, and corrects the fault before more work lands. It does not wait for the run while it has other work. | A land that waits for GitHub: each land then waits some minutes. |
| P10 | The night run has one job for each kind of comparison and one for the faults, each with a limit of 60 minutes. The first seed of a night comes from its date, so each night does new random work. | The same seeds each night, which test the same work again. One job for all kinds, which ends at the first fault. |
| P11 | A job of the night that finds a fault opens an issue with the commit, the seed and the command that repeats the round. While the issue of a kind is open, the next night adds a comment to it. No agent starts. | An agent that the workflow starts. A mail only, which keeps no state. |
| P12 | The fault run of the night is a report: the faults that no test found, for each part of the compiler. A missed fault does not make the job red. | A red job for each missed fault: some faults change nothing that a program can see, so the job would always be red. |
| P13 | A new requirement, `GR-BOUNDED-TESTS`: the tests of the system have a budget, and an agent does not wait for more. | The rule only in the testing guide. |

## 3. What exists today

- **Three commands.** [runtests.jl](../../test/runtests.jl) runs the 39 test files, each in a process of its own, at most 8 at a time.
  [run-comparisons.jl](../../test/run-comparisons.jl) runs one of 21 kinds of random comparison with many rounds, and a round has a limit of
  120 s. [run-faults.jl](../../test/run-faults.jl) puts random faults into the compiler and shows which ones no test finds.
  [The testing guide](../../documentation/guide/testing-guide.md) describes them.
- **No workflow.** The repository on GitHub is public and has no file in `.github/`.
- **The plan of the measures** is approved, and its step 1 is in work. Its run of each day measures "the time of all test files on 8 cores",
  without a limit. It leaves GitHub out.

**How the tests grew.** The source is the record of the jobs of `bounded-run` in the checkouts of Giulia. A time is from the ask of a job to
its end, and the runs used 1 to 8 processes.

| Day | Test files | All files: median of the runs that passed | Runs of chosen files |
|---|---|---|---|
| 2026-12-17 | 25 | 31 s (1 run) | 0 |
| 2026-12-18 | 34 | 91 s (8 runs) | 75, median 8 s |
| 2026-12-19 | 37 | 79 s (3 runs) | 120, median 13 s |
| 2026-12-20 | 39 | 103 s (10 runs) | 142, median 17 s |

- On 2026-12-20, two runs of all files at night took 60 s each, and one run with one process took 420 s.
- 36 of the 60 runs of all files since 2026-12-16 ended with exit code 1. Nobody looked at the causes.
- The 442 minutes of 2026-12-20: 46 for all files, 70 for chosen files, 80 for 41 runs of comparisons, and 246 for four fault runs. One fault
  run with 2,000 faults took 212 minutes.

**One run of all files,** on the `main` of 2026-12-20 (7bd1294), with 8 processes and a load of about 9 from other sessions: 110.7 s, 70,647
checks. The memory cap of the job was 12 GB, the system ended two processes, and their files ran again, so the time is some seconds too
long. The times of the files add up to 662 s, and eleven files have 382 s of them:

| File | Time | File | Time |
|---|---|---|---|
| `CloneTest` | 52.6 s | `SelfCompileTest` | 33.4 s |
| `LanguageTest` | 40.0 s | `InstanceCommandTest` | 29.8 s |
| `QuestionTest` | 39.5 s | `CheckerTest` | 25.1 s, failed at its check of a time |
| `ExplanationTest` | 38.2 s | `ProgramRunTest` | 24.8 s |
| `SeedTest` | 38.0 s | `WorkersTest` | 24.8 s |
| `MergeTest` | 36.2 s | the other 28 files | 279.6 s |

**What GitHub gives, and what Giulia needs.** The numbers of GitHub are those of its documents, and step 3 checks them.

| Giulia needs | The standard runner of GitHub |
|---|---|
| Linux on x86-64 | Ubuntu 24.04, 4 cores, 16 GB, without a cost for a public repository |
| Julia 1.14. The Julia of this machine is a build of our own from a branch of 1.14.0-beta2. | The official build. The newest one is 1.14.0-rc1 of 2026-12-19. Nobody ran the tests with an official build. |
| LLVM 20 to 23 as a library of the system, SQLite 3, `cc` | `cc` is there. Step 3 finds the package of LLVM. |
| `bwrap` for one test of `BuildTest` | Not sure. The test skips itself where `bwrap` can not make a container. |
| a counter of instructions, if step 1 selects this unit | No counter. So the budget is a guard of this machine, and GitHub has limits by the clock. |

A job of GitHub can run for 6 hours at most, and 20 jobs can run at the same time. A run by a schedule uses the files of `main`, and it can
start late.

## 4. Where each kind of test work runs

| Test work | When | Machine | Bound | Who waits |
|---|---|---|---|---|
| the test files that a change reaches | after an edit | this one | a file: 13 % of the budget, and 3,500 MB | the agent |
| all test files | before a land | this one | the budget: 60 s with 8 free cores | the agent |
| the short comparison of the changed part | before a land | this one | 30 s with 8 free cores | the agent |
| all test files on a clean machine | after each push | GitHub | 15 minutes | nobody |
| each comparison with many rounds and new seeds | each night | GitHub | 60 minutes a job | nobody |
| the faults that no test finds | each night | GitHub | 60 minutes a job | nobody |
| the measures of speed and size | before a land, and each day | this one | the plan of the measures | that plan says |

So before a land, an agent waits for at most 90 s of test work when 8 cores are free.

## 5. The budget of all test files

The problem that it solves: each new test adds a little time, no single test is the cause, and nothing stops the sum.

**The cost of a file** is the count of the unit for all processes that the file starts: its own process, each server, each run process and
each compiler. `runtests.jl` shows it for each file, as a share of the budget. When all files run, the last line shows the sum. The two
shares of this example are not measured:

```
CloneTest                   7 checks        52.6 s    8.1 %
…
39 files passed, 70,647 checks, 110.7 s, 93 % of the budget
```

| The cost | What the command does |
|---|---|
| all files: at most 90 % of the budget | Nothing. |
| all files: over 90 % | It prints that the budget is nearly full, with the five largest files. |
| all files: over the budget | The exit code is 1, and it prints the five largest files. |
| one file: over 13 % of the budget | This file did not pass, as with the limit of today. |
| a run of chosen files | It shows the cost of each file, and checks no sum. |

**When the budget is full,** the agent that adds a test makes room. It makes a test cheaper, or it moves random rounds from a test file to
the comparison of the night, or it asks the owner. A change of the budget is a commit of its own with the word of the owner, and the report of
the land names it.

**The unit (P1).** The cost must be equal on a quiet machine and beside other work. Step 1 measures the instructions in user mode and the
processor time of each file 20 times, and selects the unit with the smaller range. The limit for the range is 3 %. The budget is the cost of
all files of today, times 60 s, divided by the time that they take with 8 free cores on a quiet machine. A count of instructions holds for one
processor and one version of Julia and of LLVM. A change of one of them is a commit of its own, which measures the budget again. On a machine
that can not count the unit, the command says so and checks nothing.

**A test that waits.** A file that waits and does no work has nearly no cost in the unit. Two things keep it short: the clock ends a file
after 180 s, and the run of each day of the plan of the measures measures the time of all files on a quiet machine against 60 s (P3).

**No check of a time (P5).** The check of `CheckerTest` at line 562 becomes a limit of `run-measures.jl`, and the test keeps the check of
the result.

## 6. GitHub after each push

The problem that it solves: a fault that only another machine shows reaches a user, such as a library that only this machine has.

The workflow `.github/workflows/tests.yml` has two jobs:

1. **The documents:** `julia test/DocumentationTest.jl`, which needs no package. It runs for each push.
2. **The tests:** it installs the official Julia, LLVM, SQLite and `bwrap`, and runs `julia --project test/runtests.jl` with the limits of a
   file for this machine, which step 3 gives. The summary of the run shows the line of each file. The job has a limit of 15 minutes.

The run is the proof of the list in the README. So the workflow installs only what the README names, and a new need of Giulia changes both in
one commit. The README gets the badge of the workflow.

A session that pushed reads the result with `gh run list --commit <commit>` before it ends its work (P9).

## 7. GitHub each night

The problem that it solves: many rounds of random work find rare faults, and they are most of the time that the agents wait today.

The workflow `.github/workflows/night.yml` starts by a schedule on `main`, and by hand with a kind, a count and a seed.

- **A job for each kind** runs `julia --project test/run-comparisons.jl <kind> --night --seed <the seed of the night>`. The count of rounds
  of a night is in the table of the kinds, beside the count of the short comparison (P6). Step 5 fits it to half of the limit of the job.
- **The job of the faults** runs `test/run-faults.jl random` for each part of the compiler with the test files of this part, and writes the
  faults that no test found into the summary of the run (P12).
- **A job that finds a difference** opens an issue (P11). Its text has the kind, the commit, each seed with a difference, the command that
  repeats one round on this machine, and the commits of `main` after the last night without a fault.
- **An open issue of the night is a fault of `main`.** The owner gives it to a session.

## 8. What an agent runs, and when

These rules go into [CLAUDE.md](../../CLAUDE.md) and into the testing guide. Step 6 changes the rule of the comparison, when the night run
works.

| When | Today | With this plan |
|---|---|---|
| after an edit | the test files of the part | the same |
| before a land | all test files | the same, with the budget |
| before a land | the comparison of the part "with much work", such as `proof 100` | the short comparison of the part: `run-comparisons.jl proof` |
| after new tests for a part of the compiler | `run-faults.jl random 200` for this part | `random 20` for a first look, and the report of the next night |
| after a push | nothing | read the result of GitHub before the session ends |
| a plan that needs a heavy proof | the heavy run on this machine | the same. The plan says so, and the agent does other work while it runs. |

## 9. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. Each push to GitHub needs the yes
of the owner.

- [x] **Step 1: the probe of the unit.** *Done on 2026-12-20; section 14 has the results.* The files need 71 s with the order by cost, so
  the owner decides the cuts before step 2. `probe/test-cost-spread.jl` runs each test file 10 times alone on a quiet machine, and all files 10
  times with 8 processes, 5 of them beside other work. It measures the time, the processor time and the instructions in user mode of each file,
  and the time of one round of each kind of comparison.
  *Done when* this plan has the cost of each file, the range of each unit, the selected unit, the time of all files with 8 free cores on a
  quiet machine, and the budget in the unit. If the files of today need more than 60 s, the step ends with the cuts that give the room, and
  the owner decides before step 2.
  *The form of the probe (2026-12-20):* `perf stat -e instructions:u,task-clock` counts each test file with each process that the file starts,
  because its counters go to each new process. A process that ends after the file does not count. The probe uses the job runner of the
  tests, so a file runs as `runtests.jl` runs it, with a limit of 180 s. It has four modes, each a job of `bounded-run` of its own:
  `together` (all files in 8 processes on 8 held cores, 5 runs), `beside` (the same on 11 held cores, with all files again and again in 3
  processes more, 5 runs), `comparisons` (each kind with 4 and 8 rounds in 4 processes) and `alone` (each file alone, 10 runs). Each line
  of its values has the cores of the machine that were busy at the same time. The session of the plan of the measures found on the same
  day that the instructions of the compiler as an executable differ by 108 of 5,221,171,088, and those of stock Julia by up to 43 % at its
  start. A trial with three small files agrees: two runs of `NamesTest` differ by 12.7 % in instructions and by 3 % in processor time.
  The same session runs its times at night, because the load of the machine is below 2 from 03:00 to 08:00. So if the runs of the day
  give no clear time of all files with 8 free cores, the probe runs `together` once more in that window.
- [ ] **Step 2: the budget in the test command.** The cuts a to f of section 14 (decision 3). The cost of a file, the sum, the table of
  section 5, the limit of a file in the unit, and the clock of 180 s. The check of a time moves to `run-measures.jl`. A new test checks each row of the table of section 5 with made jobs.
  The plan of the measures adds the row of the time of all test files with the limit of 60 s (P3) in its step 4, on its branch `measures`:
  a new group `work` of `run-measures.jl` runs `runtests.jl --processes 8` and measures the clock time. That row stays a clock time on a
  quiet machine. Its session confirmed this on 2026-12-20.
  *Part 1, the cuts b to e (done 2026-12-21):*
  - `ExplanationTest` and `LanguageTest` lose their random rounds. The comparisons `reports`, `language` and `memory` call the same
    functions with new seeds.
  - The rounds of `QuestionTest` and `MergeTest` also check that the random edits reach each kind of case, for example that they make and
    break cycles of calls. So these files keep a small round with these checks: `compare_questions` with 100 edits in place of 500 (3.7 s in
    place of 15.3 s alone), and `compare_merges` with 300 steps in place of 1,500 (1.2 s in place of 10.8 s). The comparisons `questions`
    and `merges` do the large rounds. No comparison has the random merges of a store, so that set keeps 10 stores of its 30 (2.2 s in place
    of 6.6 s), with limits for its counts that fit the 10 stores.
  - `CheckerTest` makes 200 random programs. They still give 2,484 checks of a function without a known result, and the limit is 1,000.
  - The check of a time of `CheckerTest` is row 16 of `run-measures.jl` (P5): 700 ms, with the limit of 2 s. The branch `measures` rewrites
    `run-measures.jl` in a table, so its merge of `main` moves this row into the table.
  - `SeedTest` keeps only "only the program of a server gives a seed". Its clone also checked three things that no other test checked: the
    answer of `write-seed` names the functions, a second `write-seed` writes the same files, and a new start of the store compiles nothing.
    These checks moved to the second clone of `CloneTest`.
  - `SelfCompileTest` does not compile the compiler a second time with its own machine code.
  - The 8 changed files pass with 8 processes. Their times there: `CloneTest` 32.6 s, `LanguageTest` 22.2 s, `ExplanationTest` 19.7 s,
    `SelfCompileTest` 16.2 s, `QuestionTest` 12.9 s, `MergeTest` 12.3 s, `SeedTest` 6.0 s and `CheckerTest` 5.4 s.
  - The session of the plan of the measures agreed on 2026-12-21: the branch that lands second merges. In the table of `measures`, row 16
    is a time row in a group of its own, for example `long-chain`, which is also in `TIME_GROUPS`, with the unit ms, the step 10 % and the
    limit 2,000.
  *Part 2, the count of a job and cut f (done 2026-12-21):*
  - `perf stat` can not be the first process of a job: it gives a death by a signal as the exit code 128 + the signal, so the runner would not
    see that the system ended a full process.
  - So the first process of each job is a shell that stops itself. While it is stopped, the runner writes its score for the end by the system,
    and opens a counter of `perf_event_open` with `inherit`, which counts the process and each thread and process that it starts later. Then
    the shell continues and becomes the command with `exec`. The runner reads the count after the end of the processes of the job, and
    `JobResult` has it. A machine that can not count gives `nothing`.
  - The write of the score happens while the process is stopped, so the race of `Workers.jl:77` is gone: a job that ended at once gave
    "Permission denied" there.
  - The count agrees with `perf stat`: 469 M against 463 M instructions for one start of Julia with a loop, in each of 3 rounds. The
    difference is the shell before Julia, and it is the same in each round.
  - `Endless.jl` of `WorkersTest` waits in C in its loop, so its count no longer depends on the speed of the machine. The first form of this
    change showed a second fault of the runner: when a job ended just at its time limit, the question to its input stopped the whole runner with
    `EPIPE`. `ask_for_waiting_tasks` accepts a job without input; the plan of the tools found the same fault and has the same function. `WorkersTest` passed 3 times of 3.
  *Part 3, the budget in the test command (done 2026-12-21):*
  - `TestFiles.jl` has `BUDGET` (3,300 G), `FILE_SHARE` (10 %, and 13 % since decision 4), `FULL_SHARE` (90 %) and `describe_budget`, beside the list of the files
    (P3). The runner has `instruction_limit`, a limit of a job beside the time and the memory, and `runtests.jl` gives it this share of
    the budget. The clock of a file is 180 s.
  - Each line of a file ends with its share of the budget. A run of all files adds the share of all of them to its last line, and the lines
    of the table of section 5. A machine that can not count says so and checks no budget.
  - `WorkersTest` checks each row of the table: the sums with made results, and the limit of a file with a real job of more than 1 G
    instructions. On a machine that can not count, it checks only that the result has no count. `WorkersTest` now costs 1.6 % of the budget,
    about 53 G, against 105 to 150 G before, because its endless loop waits in C.
  *Part 4, the order and the rules (done 2026-12-21):*
  - 3 runs of all files after the cuts and the merge of `main` (8ff44b4, step 1 of the facts with new tests in `QuestionTest` and
    `NewServerTest`), in the old order: 71.4 to 73.1 s, and 91.4 to 94.0 % of the budget. The first run built the machine code of the
    server again. The share of a file moved by at most 0.5 % of the budget.
  - `TEST_FILES` has the order of the median time of each file in these runs. 3 runs in this order: 58.6, 59.3 and 62.0 s, with a load of
    6 to 19 from other sessions, and 90.9 to 91.4 % of the budget.
  - `CLAUDE.md` and the testing guide have the rule of the budget, and the guide has the table of section 5.
  - `CloneTest` costs 11.8 % of the budget, so with a limit of a file of 10 % each run of all files failed. Section 14 gave it 225 G after
    cut d, but that was the second form of d. With the first form, which decision 3 chose, `CloneTest` keeps both of its clones. The cost of
    the checks that came from `SeedTest` is too small to see. The owner set the limit to 13 % (decision 4). One percent of the budget takes
    about 3.7 s with 8 processes, so a file at the limit needs about 48 s, and `CloneTest` can grow by about 10 %.
  - **Measure 3 holds.** `NamesTest` and `RequestTest` got a loop of 1.15 × 10^10 steps each, 7.1 % of the budget each, in a change that was
    not committed. 5 runs of all files: 105.0 to 105.3 % of the budget, and each run printed "the test files are over the budget" with the
    five largest files, and ended with exit code 1. A loop of 10^10 steps costs 6.0 % of the budget.
  *Part 5, the merge of `main` with the steps 2 and 3 of the facts (87a3c8f, 2026-12-22):*
  - The new tests of the facts need about 5 % of the budget, so all files need 95 to 96 %.
  - The small round of `QuestionTest` keeps its 100 edits (4.6 s alone). It also checks that the edits reach the declared facts, with limits
    that fit the 100 edits. The small round of `MergeTest` makes 37 requests now, so its limit for them is 25.
  - `QuestionTest` peaks at 3,023 to 3,096 MB, in its form of `main` too, over the limit of 3,000 MB. The limit of each test file is 3,500 MB
    now, as the owner decided on 2026-12-20 for [the plan of the tools](the-tools-of-an-agent-are-functions.md) ("yes, raise the limit to
    3,500 MB"). The branch of that plan has the same change.
  *Part 6, room in the budget again (done 2026-12-22):*
  - At 91 % of the budget, the median of the quiet runs was 58.9 s, so 95 to 96 % would need about 62 s, over the limit of measure 1.
  - Three sets of `InstanceCommandTest` waited with a loop that computed for 2 to 3 s, and one of them did it two times. Now the code of
    the request makes a folder when it waits, and goes on when the test makes a file. The file went from 6.5 to 3.7 % of the budget and from
    27.5 s to 16 s alone, and the speed of the machine no longer decides if the wait is long enough.
  - `ProgramRunTest` makes one random program in place of two, because the comparison `programs` does the large rounds: 2.8 % in place of
    3.3 %. The round of `BuildTest` stays, because a smaller one saves nearly nothing and never reaches a refused build.
  - All files need 91.4 %, and `TEST_FILES` has the order of the new times.
  - 10 runs of all files beside other work, with 3.8 to 9.6 cores of it: each one passed, in 49.0 to 56.1 s.
  *Part 7, the merge of `main` with the proof of the tools (07ae1a5, 2026-12-22):*
  - The 40th file, `InstanceComparisonTest`, and the new checks of the instances need about 4 % of the budget.
  - With two clones, `CloneTest` needed 14.2 %, and all files 99.9 %. The seed in git is older than the compiler of this commit, so the clone
    needs 3 rounds in place of 2, which is the maximum. That is the normal state after a change of the compiler, because a new seed is needed
    only when the server uses a new part of the language. The 11.8 % of decision 4 came from a commit with a new seed.
  - `CloneTest` has one clone now (decision 5), and needs 8.1 % with 3 rounds. The start of the clone checks that the compiler gives its own code
    again. The test compares the three files of the store with those that `write-seed` writes, and starts the same store a second time. No test
    starts a clone from the written seed: a fault there shows when a commit puts a new seed into git, because the test then starts from it.
  - **A race of `HolderTest`, which `main` has too.** One of 5 runs beside other work did not pass: after an edit, the test took the old holder for
    the new one. The next holder is a copy of the process of the request, and has the name `request` until it runs. A loop on one core for 6
    processes found the wrong holder 6 times of 80 with the wait of the test, and 0 times of 80 with a wait that also asks for no process with
    the name `request`. The test has this wait now.
  *Part 8, the merges of `main` and the land (2026-12-22):*
  - 10 of 10 runs beside other work passed on a428a6c, in 50.6 to 65.0 s, with 5 to 14 cores of other work. All files needed 91 to 92 %.
  - Then `main` got the exceptions, the first part of the closures and new seeds. All files pass on the merge in 51 to 53 s, with 93 % of the
    budget, and 96.5 % in the run that builds the server again. These runs used about 10 cores.
  - Rejected: the level `-O1` of Julia for the test processes. All files then needed 103 % and 64.9 s, against 93 % and 52.1 s by turns.
  - `main` moves faster than a quiet machine comes, and each merge starts the measures again. So the owner decided: "yes, land and push step 2
    now, quiet runs tonight". **Open:** 5 quiet runs for measure 1, and the 10 quiet runs of measure 2, on `main`. Before the merges, measure 1
    was 58.9 s at 91 % of the budget. If the median is over 60 s, a commit of its own makes room.
  *Done when* measures 1 to 3 hold, and `CLAUDE.md` and the testing guide have the rule of the budget.
- [x] **Step 3: the probe on GitHub** (done 2026-12-22; section 15 has the results). A workflow on a branch that the owner lets me push
  ("yes, push the github-probe branch"). It installs what the README names and runs all test files. It starts with a push to this branch, because
  a start by hand works only for a workflow of the default branch.
  *Done when* this plan has the package of LLVM, the result of each file with the official Julia, the time of the setup, of the build and of
  each file, and the list of what must change. If the official Julia can not run the tests, or the run can not fit into 15 minutes, the work
  stops for the owner.
- [x] **Step 4: the run after each push** (done 2026-12-22, on `main` with a9a978d). `tests.yml` with its two jobs, the badge, and the rule of a red run.
  *The form of the workflow (2026-12-22):*
  - A file can use 3,500 MB, as on this machine, and 360 s in place of 180 s. The runner has 4 cores, so 4 files run at the same time. The first form had
    180 s, but the runners differ: in 7 green runs, all files needed 225 to 381 s, and the slowest file 73 to 131 s.
  - The version of Julia is `~1.14.0-rc1`: the newest official 1.14, with its release candidates. A new one can make the run red without a
    change of Giulia. That is wanted, because a user gets the same build.
  - **A change to P8:** a push of only documents runs only their check when the commit before it is green, and all tests otherwise. With the
    first form, a push of a document after a red push gave a green commit and a green badge, and the fault stayed in the code.
  - The summary of the run is the output of the test command, so it names each test that did not pass.
  - The first green run of `tests.yml` on the branch (9845b8b): 41 files, 28,664 checks, 230.8 s for all test files, and 5 min 53 s from the push to the
    result.
  - A push of only this document after it (186d0c5) ran only the check of the documents.
  - **Measure 5 holds.** The pull request 1 had one broken test in `NamesTest`. Its run was red after 5 min 47 s, and its summary names the test, with the
    file, the line and both values. The other 40 files passed. The pull request is closed, and its commit is on no branch of this repository.
  - **Measure 4 holds.** The first five pushes to `main` in a row are green: a9a978d after 6 min 20 s, 310e73a after 6 min 24 s, 3e320a8 after 5 min
    45 s, 1275f02 after 7 min 40 s, and 1f17ad9, which changed only documents, after 18 s.
  *Done when* measures 4 and 5 hold.
- [x] **Step 5: the two counts of each comparison** (done 2026-12-22). The table of the kinds gets the count of the short comparison and the count of a night.
  `run-comparisons.jl` gets the run without a count and `--night`, and `run-faults.jl` gets the form of a report.
  *What changed (2026-12-22):*
  - `COMPARISONS` has the two counts beside the round of each kind. `--night` is the first option without a value, so `read_options` has this form.
  - Five kinds needed more than 30 s for 8 rounds, because their rounds got slower since step 1 or were too large before. Their rounds are smaller:
    `proof` 60 edits in place of 100, `questions` 150 in place of 500, `conditions` 7 in place of 100, `instances` 15 requests in place of 50, and
    `reports` 3 faults in place of 5. The count of a night is an estimate from the time of a round here, for 4 cores that are 2 times slower.
  - `run-faults.jl report <count>` takes the parts of the compiler from a new table, `COMPILER_PARTS`, with the test files of each part. The command
    stops when a file of the compiler has no part. A report with 3 faults in each part took 4 min 42 s with 4 processes.
  - **The faults of step 1:** `servers` and `store` find no difference with their first seeds any more, because another change corrected the kept meaning
    of a name.
  - **`reader`** found 6 differences in 40 rounds. Giulia refuses these texts on purpose, and the comparison did not know it: a condition such
    as `requires(x).y` inside of a value, and a field with the name `^` or `$`. `LanguageComparison.jl` has both forms now. The seed 1018 also showed a fault of the parser, which came with
    the closures: it read `! () -> 1` as `!(() -> 1)`, and Julia refuses this text. Now the parser refuses it too.
  - The texts of `reader` come from the sources of the compiler, so each change of the compiler gives other texts for the same seeds. After the merge with the
    exceptions, the short comparison found 2 differences again, and 120 rounds with new seeds found 12. Most are forms that Giulia refuses on purpose, such as
    `requires(x, )`, `32 *==(x)` and an operator as a field. The comparison knows them now. In one text the comparison itself was wrong: the name of a
    keyword in a call can be `Vector`.
  - These 120 rounds also found two faults of the parser, in the head of an `if` or of a `while`: Giulia accepted `if kind"text"` and
    `if x || abstract type == y`, and Julia refuses both. Step 6 corrects them.
  - **Room in the budget.** After the merge with the exceptions, all files needed 94.3 %, and 100.4 % in a run that builds the server again, so such a run did not
    pass. In `ExplanationTest`, one test started a server with the whole compiler, for 5.4 % of the budget: a change without an effect in many functions
    of the compiler is in no report. It is a random comparison of its own now, `harmless`, and each round changes other functions.
    `ExplanationTest` needs 2.2 % in place of 7.6 %, and all files needed 87.8 %. With the tests of the copy of an instance, they need 91.7 % in a run that
    builds the server again.
  - **`texts`** found 2 differences in 200 rounds, with the seeds 1045 and 1103. A program has two structs or functions of one name, and the text of
    one group removes one of them. The result is another one than with the whole text. This fault needs a task of its own, and the owner approved the
    land with it open ("yes, land and push step 5 with the texts fault open").
  - **Measure 6 holds** for the 23 kinds. 22 of them find no difference, and `texts` finds the 2 of above. The first row of the table has the times on 8 held cores,
    beside 10 to 19 cores of other work. For the other rows, 8 free cores did not come, so these kinds ran with the same work for each core:

    | How | The kinds, with their times in s |
    |---|---|
    | 8 cores | `programs` 16, `reader` 17, `queries` 19, `reports` 21, `harmless` 22, `merges` 24, `agents` 24, `builds` 25, `proof` 25, `servers` 26, `collect` 26, `executables` 27, `exchange` 29, `store` 30 |
    | calculated for 8 cores, after their rounds became smaller | `questions` 22, `conditions` 25 |
    | all rounds on 4 cores | `instances` 23, `memory` 26, `printer` 26, `language` 27, `binder` 28, `loads` 30 |
    | half of the rounds on 4 cores | `texts` 25 |

    `questions` needed 42 s with 300 edits, and `conditions` 32 s with 10 edits. So a round has 150 and 7 edits now, and the counts of a night went up. The longest
    round alone on 2 cores needs 12.4 s in place of 23.1 s, and 14.1 s in place of 18.3 s. The two calculated times have the same ratio.
    A round of `reports` needs up to 6 GB. With 3.9 GB, the system ended its process, and the round then looks like a difference.
  - **`InstanceComparisonTest`** needed between 1.3 % and 10.5 % of the budget, because the seed decided it. The model of the REPL interpreted a function that counts
    for the processor of the compiled code. The model compiles it now, and 7 seeds need 1.3 to 1.5 %.
  - **Before the land,** all 43 files pass and need 93.9 % of the budget in a run that builds the server again. The branch `full-stack`, which has `main` of the same
    hour, needs 101.5 and 103.5 %.
  - **The exact measures** of [the other plan](../pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) end with exit code 1: 5 rows are better than their record, and
    "an edit that no test reaches" is 0.62 % worse. By turns, this row gave 33.39 and 33.42 million instructions on `main`, and 33.43 and 33.37 million on the
    branch, so it moves without a change. The owner approved the land with these rows ("yes, land and push steps 5 and 6 under that condition").
  *Done when* measure 6 holds for each kind.
- [x] **Step 6: the night run** (done 2026-12-22, on `main` with 9c6a04c). `night.yml` with a job for each kind, the seed of the night, the issue, and the report of the faults. The
  rules of section 8 go into `CLAUDE.md` and into the testing guide.
  *What changed (2026-12-22):*
  - `night.yml` starts at 01:17 UTC, and by hand with a kind, a count and a seed. Its first job reads the kinds with the new command
    `run-comparisons.jl kinds`, so a new kind needs no change of the workflow. Each kind and the faults have a job of their own.
  - The seed of a night is its date and four zeros, so two nights never do the same work. A round can take 360 s there, because the runner is slower.
  - The rounds stop after 50 minutes and the job after 60, so a run that takes too long still gives its issue.
  - `.github/report-night-fault.sh` opens the issue with the label `night`, or adds a comment to the open issue of the kind. Only its step gets the
    token that can write issues. With a false `gh`, it did the correct thing in three cases: no open issue, an open issue, and a run over the time.
  - A fault in the compiler that no test finds opens no issue. It is in the summary of the run.
  - The two open faults of the parser of step 5 are corrected: Giulia refuses `if kind"text"` and `if x || abstract type == y` now, as Julia does. The seeds
    6001, 6010 and 6028 of `reader` give no difference.
  - The first form of this correction called a function for each name in a program, which cost 0.085 % of the instructions of the compiler. This broke the rule of one
    exact row, because the lands before it had used 0.44 % of its step of 0.5 %. The last form compares two names first and has no error text of its own. It costs
    less than 0.001 %.
  - [Decision 146](../../documentation/design/architecture-decisions.md#146-github-does-the-heavy-work-of-the-tests) has
    the budget, the two counts and the night.
  - GitHub starts a workflow by hand only when its file is on `main`. So measures 7 and 8 come after the land.
  - *The land:* all test files pass, the short comparison `reader` has no difference, and each rule of the exact measures holds. The first run of all files
    needed 108.4 % of the budget and the second run of the same commit 98.0 %, both after a build of the server.
  - *The proof (measure 8)* holds. Section 16 has it.
  *Done when* measure 8 holds. Measure 7 needs three nights, and the owner moved the plan before them: "after the proof, clean up and move the plan to
  done".

## 10. The proof and the measures

A guard that stops nothing proves nothing, and a guard that stops a good run makes an agent wait. So each guard gets a change that it must
stop, and runs that it must not stop. The limits of the measures 3 to 8 are proposals of the assistant.

| | Measure | Limit |
|---|---|---|
| 1 | all test files with 8 free cores on a quiet machine, the median of 5 runs | 60 s |
| 2 | 20 runs of all files of one commit, 10 of them beside other work: the runs that do not pass | 0 |
| 3 | a branch with new tests in two files, which make the cost of all files 5 % larger than the budget, 5 runs: the runs that the budget stops | 5 |
| 4 | the run of GitHub, from the push to its result, for 5 pushes to `main` in a row | 15 minutes each, and each one green |
| 5 | a pull request with one broken test: the run | is red, and its summary names the test |
| 6 | the short comparison of each kind, with 8 free cores | 30 s |
| 7 | each job of the night, in three nights in a row | 60 minutes |
| 8 | a fault that all test files and the short comparison miss, and that 100 rounds find: a night run by hand on its branch | opens one issue, and the command of the issue shows the fault on this machine. A second run adds a comment and no second issue. |

At its end, the plan also records the minutes of the test jobs of one work day from the record of the jobs, beside the 442 minutes of
2026-12-20. This number has no limit, because it grows with the number of sessions.

## 11. What changes in the system

- **New:** the folder `.github/workflows/` with `tests.yml` and `night.yml`; the cost and the budget in [Workers.jl](../../test/Workers.jl),
  [runtests.jl](../../test/runtests.jl) and [TestFiles.jl](../../test/TestFiles.jl); the two counts of each kind in `run-comparisons.jl`; the
  form of a report in `run-faults.jl`; the probe of step 1; one limit more in `run-measures.jl`.
- **`CLAUDE.md`** gets the rules of sections 5 and 8.
- **The documents:** the testing guide gets the budget, the two runs of GitHub and the table of section 8; the setup guide and the README
  name the run that proves their list; a decision for each proposal of section 2; the requirement of P13; a row in the roadmap.
- **Nothing changes** in the language, the compiler, the server or the commands of an agent.

## 12. Not in this plan

- A heavy run on GitHub for a branch that is not on `main`. It needs a push of the branch without a yes of the owner.
- A map from a changed source file to the test files that it reaches. The agent selects the files, as today.
- A report of the time that the agents wait, from the records of the sessions.
- The measures of speed and size, and the row of the time of all test files. They belong to the plan of the measures (P3).
- A limit for the share of the faults that no test finds.
- A second version of Julia or of LLVM on GitHub, and a system other than Linux on x86-64.

## 13. Risks

- **The official Julia does not run the tests, or runs them much slower.** Our build has changes that the official one does not have. Step 3
  shows it before a workflow is built, and the owner decides.
- **The runner of GitHub has 4 slower cores.** A test that depends on a time or on the count of the cores can fail there. Step 3 lists each
  such test, and step 4 corrects it or gives it a reason.
- **No unit has a range below 3 %.** Then step 1 ends with the ranges, and the owner decides between a wider margin and a guard of each day
  only.
- **The files of today are over the budget.** Step 1 shows it, with the cuts, before the guard exists.
- **A fault of the night is one day old,** and many lands can be between two nights. The issue names these commits, and its seed repeats the
  round.
- **A change of a workflow has its test only on GitHub.** Each try is a push, which needs the yes of the owner.
- **GitHub changes what it gives without a cost,** or starts a night run late. The limits of the measures 4 and 7 show it.
- **Two plans change `run-measures.jl`, `CLAUDE.md` and the testing guide.** Each step looks at the other branches first.

## 14. What step 1 gave

The probe ran on the `main` of 2026-12-20 (7e7d981), with 39 test files. Other sessions used 4 to 7 cores of the 32 at the same time.

**All files in 8 processes on 8 held cores,** 5 runs, 19:20 to 19:28:

| Run | Time | Instructions in user mode | Processor time | Files that did not pass |
|---|---|---|---|---|
| 1 | 88.1 s | 4,046.6 G | 545.1 s | 0 |
| 2 | 84.4 s | 3,896.8 G | 515.8 s | 1: `WorkersTest` |
| 3 | 84.2 s | 3,896.2 G | 512.3 s | 0 |
| 4 | 86.6 s | 3,892.6 G | 524.4 s | 0 |
| 5 | 95.4 s | 3,884.5 G | 567.0 s | 0 |

- **The sum of the instructions is exact,** and the processor time is not. Runs 2 to 5 differ by 0.3 % in instructions, by 10.5 % in
  processor time and by 13 % in time.
- **Run 1 had 150 G more.** The tests keep the machine code of the server in `build/` of the checkout, and the first run of a checkout builds
  it. A run after an edit of the compiler or of the server builds the changed functions again. So the budget must count a run with this
  build.
- **A file alone is less exact.** The files that mostly run machine code of Giulia differ by less than 0.1 %: `CloneTest` 0.05 %, `SeedTest`
  0.08 %. The files with much Julia work differ by up to 26 % in instructions, and by up to 48 % in processor time. A part of the work moves
  between files: the first process that needs the server builds it, and the others wait for it and use it.
- **`WorkersTest` failed in 1 of 5 runs.** The memory notes of another session name a race in `Workers.jl`. A test that fails without a fault
  makes each agent run all files again.

**All modes,** 19:20 to 21:47. In each of these runs, `build/` has the machine code of the server.

| Runs | Count | Instructions: median and range | Processor time: range | Time |
|---|---|---|---|---|
| together: runs 2 to 5, and 3 runs more at 21:39 | 7 | 3,897 G, 0.6 % | 11.9 % | 83.2 to 95.4 s |
| beside 3 more test processes, on 11 held cores | 5 | 3,890 G, 0.9 % | 6.4 % | 85.8 to 95.5 s |
| each file alone, one after the other | 10 | 3,924 G, 1.0 % | 13.8 % | 383 to 441 s |
| together, in the order by cost, at 21:39 | 3 | 3,909 G, 0.3 % | 0.8 % | 70.9 to 71.2 s |
| all of them | 25 | 3,904 G, 1.7 % | 23 % | |

- **The unit is the count of instructions in user mode (P1).** The sum of all files differs by 1.7 % over all 25 runs, below the limit of
  3 %. The processor time differs by 23 %: alone, the files need about 10 % less processor time than in 8 processes, which share the caches
  and the memory.
- **A file with much work in Julia moves more.** Alone, the instructions of `LanguageTest` differ by 14.2 %, of `CheckerTest` by 9.0 %, of
  `ExplanationTest` by 8.1 % and of `InstanceTest` by 7.8 %. Their random work has fixed seeds, so the spread comes from the Julia process.
  Beside other work, 35 of the 39 files differ by less than 3 %.
- **`WorkersTest` costs 105 to 150 G.** Its work depends on the time: a loop fills memory with a wait of 1 ms between two steps, and other
  checks wait 2 and 3 s. It also failed in 1 of the 26 runs of all files.

**Why 8 cores need 84 s.** A simulation of the order of `TestFiles.jl` with the median time of each file gives 86.6 s. `InstanceCommandTest`
takes 27.5 s, starts last at 59.1 s, and ends at 86.6 s. The same files in the order of their measured times need 72.2 s. The times of the
files add up to 564 s, so 8 processes need at least 70.5 s. A file uses 0.74 to 1.33 cores, because it waits for its servers and for a core.

Three runs in the order by cost took 70.9 to 71.2 s, by turns with three runs in the order of today, which took 83.2 to 84.2 s. Both orders
have the same instructions. In the order by cost, 7.3 of the 8 cores are busy, against 6.1.

**The budget in the unit.** The median sum of the 25 runs is 3,904 G. With the order of today, 60 s are 3,904 G × 60 s / 84.2 s = 2,780 G.
With the order by cost, 60 s are 3,904 G × 60 s / 71.0 s = 3,300 G. Step 2 brings the order by cost, so the budget is 3,300 G. The limit of a
file was 330 G here, 10 % of the budget. Decision 4 makes it 429 G.

- The files of today need 118 % of the budget.
- `CloneTest` (392 G) and `ExplanationTest` (336 G) are over the limit of a file. `SeedTest` (324 G) is just below it, and its range is
  0.13 %.
- A run after a change of the compiler or of the server builds machine code again. It needs up to 150 G more, 4.5 % of the budget, but only 2
  to 4 s more, because other files run beside the build.

**The largest files,** with the share of the instructions of all files, and the sets that take most of their time when the file runs alone on 3
held cores:

| File | Instructions | Alone | The largest sets |
|---|---|---|---|
| `CloneTest` | 392 G, 10.1 % | 38.7 s | a clone with the seed in git: 21.8 s; a second clone with the seed that the first one writes: 16.5 s |
| `ExplanationTest` | 331 G, 8.5 % | 23.8 s | 5 random faults in the compiler: 7.8 s; a change without an effect in each 4th function: 2.7 s |
| `SeedTest` | 324 G, 8.3 % | 29.2 s | a clone with the seed of the build compiles itself to the same bytes: 28.6 s |
| `LanguageTest` | 257 G, 6.6 % | 27.3 s | the checks: 10.5 s; one round of the comparisons `language` and `memory`: 7.0 s |
| `MergeTest` | 233 G, 6.0 % | 23.0 s | one round of `merges` with 1,500 edits: 12.1 s; 30 random merges: 5.9 s |
| `InstanceCommandTest` | 215 G, 5.5 % | 26.1 s | two agents on one branch: 7.2 s |
| `SelfCompileTest` | 177 G, 4.6 % | 22.4 s | the compiler compiles itself: 13.2 s; its result compiles it to the same bytes: 8.7 s |
| `QuestionTest` | 176 G, 4.5 % | 19.2 s | one round of `questions` with 500 edits: 16.2 s |
| `WorkersTest` | 128 G, 3.3 % | 19.9 s | a file that ends in a bad way: 10.0 s; a piece of work that ends its process: 7.6 s |
| `CheckerTest` | 109 G, 2.8 % | 11.4 s | 2,000 random programs in random orders of the checks: 7.8 s |

Four of these sets are one round of a random comparison. So before each land, each agent runs one round of `questions`, `merges`,
`language`, `memory` and `reports`, also when its change reaches none of these parts.

**A round of each random comparison,** 21:22 to 21:34, with `run-comparisons.jl <kind> 4` and `<kind> 8` in 4 processes on 6 held cores.
The first time is one round in each process, with the start of the processes. It is about the time of a short comparison of 8 rounds with 8
free cores (P6). The second time is the time of one round more in a process.

| Kind | One round in each process | One round more | | Kind | One round in each process | One round more |
|---|---|---|---|---|---|---|
| `conditions` | 53.6 s | 42.5 s | | `agents` | 9.3 s | 3.7 s |
| `proof` | 23.3 s | 14.7 s | | `language` | 9.2 s | 5.0 s |
| `reports` | 20.8 s | 14.0 s | | `merges` | 9.2 s | 3.2 s |
| `questions` | 20.0 s | 16.5 s | | `collect` | 8.0 s | 3.0 s |
| `servers` | 17.4 s | 5.0 s | | `exchange` | 7.2 s | 2.1 s |
| `store` | 16.8 s | 9.0 s | | `programs` | 7.1 s | 2.0 s |
| `executables` | 16.8 s | 8.2 s | | `reader` | 5.3 s | 2.9 s |
| `binder` | 10.6 s | 6.2 s | | `printer` | 4.9 s | 1.8 s |
| `memory` | 10.2 s | 4.9 s | | `queries` | 3.0 s | 0.1 s |
| `builds` | 10.1 s | 1.7 s | | `texts` | 2.6 s | below 0.1 s |
| | | | | `loads` | 1.8 s | below 0.1 s |

- Only `conditions` needs more than 30 s, because one of its rounds takes 42.5 s. Step 5 makes its round smaller.
- For `loads`, `queries` and `texts`, the start of the processes is nearly all of the time. Their short comparison can have many more rounds.

**Two faults of `main`.** Three kinds found a difference with their first 8 seeds, and a second run with the same seeds finds it again:

- `reader`, seed 1007: Julia reads `struct State position::Int speed::Int .. end` with a field `..`, and the new reader gives `nothing`
  with "a value is missing before `..`".
- `servers` and `store`, seed 1003: after `set main --from 107`, the server says "f has 3 fields, it gets 1 values" where a new check says
  "k₂₇ is no constant", and "f has 3 fields, it gets 2 values" where a new check says "there is no f(Int, Int); f exists as f(Int), f(C),
  f(Int, Int, C)". So the server keeps an older meaning of `f`.

So today the short comparison of these three kinds does not pass on `main`, and measure 6 can not hold until a session corrects them. They are
not a part of this plan.

**The cuts.** The gain of a set is its share of the time of its file alone, times the instructions of the file. So each gain is an estimate,
and step 2 measures it. The sum starts at 3,904 G, which is 118 % of the budget of 3,300 G.

| | Cut | Gain | Sum after this cut and the cuts above | What it costs |
|---|---|---|---|---|
| a | `TEST_FILES` gets the order of the measured cost | 0 G; the time goes from 84 s to 71 s, and the budget from 2,780 G to 3,300 G | 3,904 G, 118 % | Nothing. A new file needs its place in the list. |
| b | The random rounds of `QuestionTest` (500 edits), `MergeTest` (1,500 edits and 30 merges), `ExplanationTest` (5 faults) and `LanguageTest` (`language` and `memory`) move to the short comparison of their parts | about 510 G | 3,394 G, 103 % | A fault in one of these parts that a change reaches without a plan shows at night, not before the land. |
| c | `CheckerTest` makes 200 random programs in place of 2,000 | about 65 G | 3,329 G, 101 % | Fewer random orders of the checks before a land. |
| d | The fixed point of a clone is checked once. `SeedTest` and the second clone of `CloneTest` both start a clone from a new seed and check that it compiles itself to the same bytes. | without the clone of `SeedTest`: about 315 G; without the second clone of `CloneTest`: about 165 G | 3,014 G, 91 %, or 3,164 G, 96 % | No test starts a clone from the seed of the build, or no test starts a clone from a seed that a clone wrote. |
| e | `SelfCompileTest` does not compile the compiler a second time with its own machine code | about 70 G | 2,944 G, 89 %, or 3,094 G, 94 % | After d and e, one test checks the fixed point of the compiler. |
| f | `WorkersTest` gets a correction of its race and of the work that depends on the time | none in the median | the same | Nothing. Its cost then moves by less than 45 G, and it fails no good run. |

A run after a change of the compiler or of the server needs about 150 G more. With a to f and the first form of d, such a run needs 94 % of
the budget. With the second form of d, it needs 98 %.

**What the owner decides before step 2:** which cuts step 2 makes, and which form of d. The owner chose a to f with the first form of d
(decision 3). The recommendation of the assistant is a to f with
the first form of d. The seed that `write-seed` gives is the seed that git gets next, so the second clone of `CloneTest` tests the seed of
the next commit. Then a normal run needs 89 % of the budget, just below the line of 90 %. The room up to the budget is about 360 G: about
30 s of new test work in one process alone, or 6.5 s of the time of all files.

## 15. What step 3 gave

Three runs on the runner `ubuntu-26.04` of GitHub, with Julia 1.14.0-rc1, the newest official build. The runs got two models of processor
of the same family (Xeon 6973P-C and 6975P-C), each with 4 cores and 16 GB of memory.

| | Run 1 (cc89f1e) | Run 3 (a805178), after the correction |
|---|---|---|
| Julia and the libraries | 7 s | 7 s |
| the build | 37 s | 42 s |
| all test files | 236.5 s | 224.9 s |
| the whole job | 4 min 45 s | 4 min 46 s |
| files that passed | 39 of 40 | 40 of 40, 28,643 checks |

- **The official Julia runs all test files,** and the job needs a third of its limit of 15 minutes.
- **The packages:** `libsqlite3-0` and `libllvm22`, as the README says. The runner has LLVM 20 and 21 too, and `cc` is GCC 15.2. `bubblewrap` is
  only for the container test of `BuildTest`, and `bwrap` can make a container there.
- **The longest files** of run 3: `NewServerTest` 72.7 s, `LanguageTest` 63.3 s, `ExplanationTest` 63.1 s, `CloneTest` 50.8 s and `InstanceTest`
  37.8 s. So the limit of 180 s fits.
- **The runner can not count instructions** (`perf_event_paranoid` is 4), so the command checks no budget there. The budget is checked before each
  land on this machine.

**What had to change:**

1. **A fault of Giulia: the answer to a crash in an instance came late.** In run 1, `InstanceCommandTest` got no answer in 30 s after `crash()`.
   On the runner, the system writes a report of each crash (`core_pattern` gives it to `systemd-coredump`), and the copy of the instance sees the
   end of the instance only after the report. Run 2 showed the cause: with the setting of the runner, the file took 54.9 and 52.3 s, and with
   `core_pattern=core`, 22.7 and 22.9 s. The processes that run tests already told the system to write no report, and the instance did not. Now
   it does while the code of a request runs ([instance.md](../../documentation/package/runtime/instance.md)).
2. **A test that failed on one free core.** Another session saw `NewServerTest` fail 4 times of 4 in a job with one core, on `main` too. It looks
   for a process that lives for less than a millisecond, and its loop kept the core. In 6 runs on one core, 3 hits needed 4 to 40 tries, and in 4
   of 18 cases, 40 tries gave fewer than 3 hits. With a sleep of 50 µs between two looks, they needed 3 to 10 tries. With 4 cores, both forms are equal.
3. **A time limit that was too near.** In the first run of `tests.yml` (95c5bea), one set of `LanguageTest` did not pass: it gave 0.1 s of
   processor time to five calls, and only the endless one needs a short limit. The machine of this run was slower: all files needed 300 s in place of
   225 s. With limits that are 5 times smaller, as on a machine that is 5 times slower, `ExplanationTest`, `ProgramRunTest` and `TestRunTest` pass, and
   `LanguageTest` failed only there. Now only the endless call has the short limit.

## 16. The results at the end of the plan

**The proof of the night run (measure 8), 2026-12-22.** The branch `night-proof` had `main` without the correction of the parser of step 6, and without its
tests. So Giulia accepted `value.name"text"` again, which Julia refuses.

- The tests of the parser pass on this branch, and the short comparison `reader` (32 rounds) has no difference.
- A night run by hand with `reader`, 100 rounds and the first seed 6054 found a difference at four seeds, first at 6083, the planted fault. It took 6 minutes
  and opened one issue with the label `night`.
- The command of the issue shows the fault on this machine in 5 s.
- The second run with the same seeds added a comment to this issue, and opened no second one.
- The issue is closed, and the branch is deleted.

**The other three seeds are faults of `main`.** They are open, and the first night opens an issue for them. The seeds hold for the source of 9c6a04c:

| Seed | The text | Julia | Giulia |
|---|---|---|---|
| 6018, 6096 | a parameter without a default value after one with it: `f(a::Int, b::Int = c, ::Int)` | refuses | accepts |
| 6053, 6143 | a field of a struct with the name of an operator: `~` or `\` | accepts | refuses |
| 6135 | a name directly after a number: `return 1end` | refuses | accepts |

**The minutes of the test jobs.** This count takes the jobs of all sessions whose command is a test command. It has no jobs that start their tests in a script.

| Day | All files | Chosen files | Comparisons | Runs with faults | Together |
|---|---|---|---|---|---|
| 2026-12-20, when the plan was written | 46 | 70 | 80 | 246 | 442 |
| 2026-12-20, the whole day | 80 | 93 | 121 | 246 | 541 |
| 2026-12-22, until 19:06 | 140 | 537 | 393 | 35 | 1,105 |

More sessions work on 2026-12-22, and they run more jobs: 645 runs of chosen files against 187, and 221 runs of comparisons against 43. One run of a comparison
takes 1.8 minutes against 2.8. The runs with faults lost most of their time.

**The quiet runs (measures 1 and 2), 2026-12-23, 06:00 to 06:17,** on `main` at 674a9774. Each run had 8 held cores and less than 0.6 cores of other work.

| | Result | Limit |
|---|---|---|
| 1, the time of all test files | a median of 71.0 s, from 70.2 to 71.4 s, with 103.5 to 104.1 % of the budget | 60 s: **does not hold** |
| 2, the runs of ten in which a file did not pass | 0 | 0: holds. The other half of this measure, 10 runs beside other work, passed in step 2 |

- **The run before them, which builds the package and does not count, had a file that did not pass.** The check of `InstanceTest` "a connection that closes during
  the code" took the length of its loop from one time of a short call. The call took 39 ms in place of about 6 ms, so the loop ended before the connection closed.
- **The budget is no longer 60 s.** On the same cores, by turns, the 40 files of 418e2cfe (step 2) need 58.7 s with 93.3 % of the budget, and the 51 files of
  674a9774 need 70.6 s with 102.9 %. The clock of the cores is the same, 4.8 GHz. The new tests run more processes, and wait more for them. So 100 % of
  the budget takes about 68 s now.
- **Where the instructions go:** the processes of Julia 66 %, the programs of Giulia 28 %, and the C compiler 6 %. Julia compiles its code in 128 of the 547
  seconds that the files take together. About 39 of these seconds compile a function that the process of another file compiles too.

**Room, first part (2026-12-23, 96466a5b).** A complete run compiled the C program of the run process 13 times, and 6 of them made a
file that was there. Now a server in a process of its own gets the run process of the tests, and `InstanceTest` compiles the one with test points one
time. The endless loop of the check above needs no time measurement. All files need 68.9 s and 99.5 % of the budget.

**Room, second part (2026-12-23).** The owner asked for two changes of this list, with their measured gain:

- **The clone whose server has an error has a server of three functions.** Its start took the whole server and the compiler before, only to find one error. `CloneErrorTest` needs 0.7 %
  in place of 4.1 %, and 2.6 s in place of 20.4 s. Without the error, the same clone stops at a later step with another message. `CloneTest` starts a clone with the whole server.
- **Rejected: a package with the compiled code that many test processes need.** The trial had 695 functions of Julia and of the package, each one compiled by five or more files. All files
  went from 101.5 % to 97.3 and 99.2 % of the budget, and from 99.8 s to 95 s beside other work. Each build after a change of the compiler or of the package needs 4.5 s
  more, and the list gets old. An agent runs few files after most changes, so it would wait longer.

In the same runs, the tests of the calls with keywords came to `main`, and `LanguageTest` went from 6.2 to 10.3 % of the budget. So all files need 101.5 % again, with both parts of the
room.

**Room, third part (2026-12-23).** The branches of the calls with keywords, of the text with values, of the small forms and of the two kinds of numbers brought all files to 108.3 % of the budget
in one run, and 113.8 % in another one with one process. A copy of `run-test-file.jl` counted the instructions of each set of tests, and showed work that no check needs. The
same run with one process needs 101.7 % after the change:

| File | Share before | Share after | Checks before | Checks after | What changed |
|---|---|---|---|---|---|
| `SelfCompileTest` | 7.2 % | 3.2 % | 16 | 17 | LLVM compiled the whole compiler again. Now the test takes the machine code from the build of the server, for about nine of ten functions. |
| `LanguageTest` | 7.5 % | 5.4 % | 298 | 298 | It compiles each program one time for all checks with the same settings. |
| `InstanceCommandTest` | 6.5 % | 4.6 % | 442 | 441 | Runs up to a time limit took 5 s, and take 2 s now. One request with a print without an end checks what two requests checked, and `collect` meets a request that waits for a file. |
| `InstanceTest` | 3.1 % | 1.8 % | 3,061 | 4,435 | About 2,000 requests for a print have six texts. The check that the answer shows the whole text is a check of its own now. |
| `TestRunTest` | 3.0 % | 1.9 % | 52 | 52 | The test of a run process with another version gets a C compiler that copies the finished file. |
| `ExplanationTest` | 2.7 % | 1.6 % | 64 | 63 | Both this file and `NewServerTest` ran 24 cases in the server in Julia. |
| `NewServerTest` | 6.6 % | 5.9 % | 555 | 575 | It checks the expected difference of the 24 cases too. |

**All files need 95.3 % now.** This is the second complete run of the branch, with two processes, which is the run that the daily check takes. The first run after the build used
120.0 %, because it also filled the cache of machine code of Julia. The shares after the change in the table are those of the run with one process.

The shares before are those of the run with 108.3 %. `InstanceTest` and `NewServerTest` send kills at random times, so their numbers of checks and their shares change from run to run.

- **`SelfCompileTest` finds the same faults.** With the same 14 random faults in `LlvmText`, `LlvmOperation`, `CodeText` and `Checker`, the old and the new test find the same 6 and miss the same 8.
  With the code of `starts_with` in the function `is_before` of the server, the new test fails.
- **It tests the code that the server has.** This code is for each processor of the kind x86-64, and the code of the old test was for the processor of the machine.
- **`run-faults.jl` builds the server before the first fault.** Without this, a process with a fault in the compiler built a server with this fault into the folder `build`.
- **A shorter time limit of the random programs won nothing,** because their tests seldom reach it.
- **The random rounds that also exist as a comparison** need about 19 % of the budget together. They are the next way to 60 s, and a loss for a run on this machine.

**Room, fourth part (2026-12-23).** With the branch of the tasks, all files need 136 % of the budget: the log of its last run has 139.8 %, and `PrintTest` needs 3.8 points less since then.
**The owner** decided two changes, and that the check of each day has a limit of 145 % until they are on `main`, and 110 % after that:

- **`CloneTest`, `KeptAnswerTest` and `ProofTest` run only on GitHub.** They need 21.4 % of the budget together. A run without a name leaves them out and says so, and the budget
  does not count them. GitHub runs all files at each land. The guide names the branches that run one of them by its name before the land.
- **Four files do the same checks with less work:**

| File | Share before | Share after | What changed |
|---|---|---|---|
| `NewServerTest` | 8.0 % | 6.4 % | 36 cases with values of open types share one pair of servers in place of 36 pairs, and a branch for each of their 8 first programs. Each answer is equal to that of a server of its own. |
| `ProfileTest` | 6.9 % | 5.2 % | One profile of 1 s checks a method that calls itself and the list of a task, in place of two longer ones. |
| `SelfCompileTest` | 4.0 % | 3.7 % | Both tests of the whole compiler use one compiled program. |
| `TaskTest` | 3.5 % | 3.0 % | The second run with deep stacks has 2 tasks in place of 20. It still uses the stacks of the first run again. |

| All files, in the second run with one process | Before | After |
|---|---|---|
| a run without a name, which has the limit | 136 % | 109.5 % |
| with the files that only GitHub runs | 136 % | 130.9 % |

- **So 21.4 points moved to GitHub, and the four files need 4.1 points less.** The rest of the difference is between two runs.
- **The first run after another build** needed 124.5 and 147.6 %, for the reason that the third part gives.
- **The merged profile finds the same faults.** With a count for each call of a method that calls itself, and with such a method two times in a list, `ProfileTest` fails.
- **After the merge of the tasks and of the operations with values of open types** (2083d1b0 and 805b3988), the second run needs 116.5 %, and 137.9 % with the files
  of GitHub. `OpenOperationTest` needs 2.5 %, `NumberTextTest` 1.7 %, `OperationServerTest` 1.4 %, `TaskTest` 3.1 % and `TaskLibraryTest` 1.2 %.
- **The owner** then decided that `CollectTest`, `ManyAgentsTest`, `InstanceComparisonTest` and `ReaderComparisonTest` run only on GitHub too, and later `TestProgramTest`,
  `CheckedProgramTest` and `FaultsTest`, when the branches that make them necessary land. With seven files on GitHub, a run here needs 107.0 %, and 137.3 % with all files. This is a first run
  after a build, so a second one needs less.
- **Rejected: a prepared store for the servers of the tests.** A start of a server with its program costs 0.01 %, and a start from a copy of a store 0.008 %.
- **Rejected: test processes with less optimization.** Seven files need 23.9 % with `-O0` and 24.2 % without it, because Julia uses the time for the types and not for LLVM. With
  `--compile=min`, `BuildTest` needs 30 % in place of 4.7 %, and `QuestionTest` 11.7 % in place of 2.1 %.
- **The start of a server was not the large cost of the cases.** One pair of servers alone won 0.35 points. The compilation of the first programs was the cost, so the shared branches won 1.1 more.

**What is open:**

- **The way to 60 s** has no work any more. On 2026-12-24, the owner decided that one file and one job have a limit in place of the sum of all files
  ([the plan of the limits](../pending/the-tests-have-a-limit-for-one-file-and-for-one-job.md)).
- **Measure 7, three nights.** GitHub started no scheduled run in the first night, 2026-12-23. The counts of a night change when a job does not fit into its time.
