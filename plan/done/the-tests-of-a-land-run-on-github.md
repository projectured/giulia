# The tests of a land run on GitHub

> **Status (2026-12-22):** written after a discussion with the owner. Approved by the owner on 2026-12-22 ("yes, land and push the plan, then start
> step 1"). The decisions that section 2 marks as proposals are the assistant's, and the owner approved them with the plan. The owner decided about P10 after the two rounds
> of step 3, on 2026-12-23 ("Yes, refuse without being green"). All 5 steps are done. The owner closed the plan on 2026-12-30 with the numbers of section 19. Measure 1 does not hold any more,
> and [the plan of the limits](../pending/the-tests-have-a-limit-for-one-file-and-for-one-job.md) goes on with it.

## 1. The goal

The owner, 2026-12-22: "maybe we should set up a merge queue in the GitHub CI and use PRs to land, so the actual landing tests would be done by the
GitHub runners and not this machine, so it would not slow down development".

**The problem.** Today each land needs two things of this machine, and all lands share them:

- **The cores.** A branch runs all test files here before its land. On 2026-12-22, the land of 44d33974 waited 10 minutes for free cores, and
  then its tests took 6 minutes with 4 cores.
- **The turn.** A land changes `main`, so the next branch merges it and tests again. One session at a time has the turn, and the others wait.

The tests also find some faults too late. On 2026-12-22, GitHub ended the run of 57 pushes to `main`, and 4 of these runs were red, after the push.

This plan answers one question: **how does a branch land so that GitHub runs its tests, many branches are tested at the same time, and `main`
gets only commits that passed?**

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | GitHub runs the tests of a land, not this machine. | the owner, 2026-12-22, section 1 |
| 2 | The queue is our own script. GitHub gives its merge queue for a public repository only to an organization, and `projectured` is a personal account: "hmm, can't move to an organization". Then: "yes, write the plan for the queue". | the owner, 2026-12-22 |

The other decisions are proposals of the assistant.

| | Proposal | Rejected |
|---|---|---|
| P1 | The queue is a chain of temporary branches on GitHub, `queue/<number>-<branch>`. Each one is a merge of a branch with the entry before it. Nothing else holds the state of the queue. | A file or a service with the state: it can differ from the branches. |
| P2 | `main` moves only forward, to exactly the commit that GitHub tested. | A new merge after the tests: nobody tested that commit. |
| P3 | An entry lands when its own run and the runs of all entries before it are green. | A green entry that also lands a red one before it: a test that fails by chance then hides. |
| P4 | A red entry leaves the queue. The entries after it are merged and tested again without it. There is no second try by itself. | A second try for each red run: it hides the tests that fail by chance. |
| P5 | The queue solves no conflict. The command names the files, and the session merges `main` and starts the command again. | A rule for each kind of file. |
| P6 | The test files run in three parts on three runners. | One runner, as today: 5 to 8 minutes for each entry. |
| P7 | The short comparison of the changed part also runs on GitHub. The session names the kinds in the command. | The comparison on this machine, as today. |
| P8 | The budget of the test files is checked after the lands, in the run of each day. When it is over 100 %, one commit makes room before the next branch with more test work lands. | A complete run here before each land. GitHub can not count instructions. |
| P9 | The exact measures stay on this machine and before the land, one time for a branch that changes the compiler, the server, the run process or the library. A merge of `main` needs no second run, and the run of each day looks at the sum. | The exact measures after the land only: a loss then has no branch that must explain it. |
| P10 | GitHub refuses a push to `main` whose commit has no green run (a protected branch). | A rule only in the guide, which nothing enforces. |
| P11 | No pull request. The word of the owner stays the condition for each land, before the command. | A pull request for each branch: one step more, and nobody reads it. |

P7, P8 and P9 change [decision 146](../../documentation/design/architecture-decisions.md) and the rules of a land in
[CLAUDE.md](../../CLAUDE.md). They also change P9 of [the plan of the short tests](the-tests-stay-short-and-github-does-the-heavy-work.md), which
rejected "a land that waits for GitHub". A session now waits for GitHub, but it uses no core of this machine, and it can do other work.

## 3. What exists today

- **The workflow** [tests.yml](../../.github/workflows/tests.yml) runs the check of the documents, and then all test files on one runner with 4 cores.
- **The time of a run,** measured on 2026-12-22: 16 complete runs of the test job took 324 to 502 s. In one of them, the start took 15 s, the build 45 s, and the
  test files 285 s. The longest file was `NewServerTest` with 102 s, and the times of all 45 files add up to 1,122 s.
- **The wait for a runner:** 5 to 8 s in most runs, and up to 105 s.
- **The limit of GitHub:** 20 jobs at the same time for the account, which all its repositories share. Standard runners cost nothing for a public repository.
- **The run of the night** starts one job for each kind of comparison at 01:17 UTC. Each job can take 60 minutes, so they can use all 20 places.
- **The conflicts:** 111 of the 189 merges in `main` of 2026-12-22 had a conflict, 65 of them outside the plan map, and 34 in code or tests. So many
  branches need a merge by hand before they can enter the queue. The plan map has one writer since that day.
- **The seed:** 10 of the 78 commits that `main` got on that day changed the seed. Its files are binary, so two new seeds always conflict.

## 4. How a branch lands

The command is a shell script with `git` and `gh`, because Giulia moves away from Julia:

```
.github/land.sh facts --compare conditions,proof
```

1. **The merge.** The script takes a lock, reads the branches `queue/*` of GitHub, and merges the branch with the last entry, or with `main` when the queue is empty.
   It uses `git merge-tree` and `git commit-tree`, so it needs no checkout. A conflict ends the script with the names of the files.
2. **The push.** It pushes the merge as `queue/<number>-<branch>` and gives the lock back. The message of the merge has the line `Comparisons: conditions proof`.
3. **The tests.** GitHub runs the workflow for this commit. The script asks for the result each 30 s.
4. **The land.** When the entry and all entries before it are green, the script pushes the commit to `main` without `--force`, compares `main` of GitHub with
   the commit, and removes the temporary branch.
5. **The failure.** When the entry is red, the script removes it, prints the tests that failed, and ends with exit code 1.

An example with three branches:

| Entry | Its commit has | Result | What happens |
|---|---|---|---|
| `queue/12-facts` | `main`, `facts` | green | lands |
| `queue/13-values` | `main`, `facts`, `values` | red | leaves the queue |
| `queue/14-tasks` | `main`, `facts`, `values`, `tasks` | not used | the script makes `queue/15-tasks` from `main`, `facts` and `tasks`, and GitHub tests it |

**When something else happens:**

- **`main` moved without the queue.** Git refuses the push, because it is not a step forward. The script then merges and tests again.
- **A script stops before its end.** Its entry stays on GitHub. The next script in the queue lands a green entry before its own, and removes a red one.
- **A branch changes only plans and documents.** GitHub runs only the check of the documents, and the entry still waits for the entries before it.
- **GitHub does not answer for 30 minutes.** The script removes its entry and says so. When GitHub gives no result for a long time, the owner can switch the
  protection of `main` off, and then a land needs a complete run on this machine.

## 5. The workflow

- `tests.yml` also starts for a push to `queue/**`.
- `runtests.jl` gets the option `--part 1/3`. It takes each third file of the list, which starts with the longest files. A part builds the server first, as a run of
  all files does, and checks no budget.
- One more job runs the short comparisons that the message of the commit names.
- A push to `main` starts no second run when its commit already has a green one.
- The run of the night uses at most 12 runners at the same time, so that a land at night still gets one.

An entry uses at most 5 jobs, so 4 entries can run at the same time. I expect about 3 minutes for a part: 60 s for the start and the build, and 95 to 110 s for its
files. Step 1 measures it.

## 6. What stays on this machine

| Work | When | Load |
|---|---|---|
| the test files that a change reaches | while a session works | as today |
| the exact measures (P9) | one time before the land of a branch with compiler work | about one minute with 8 cores |
| a new seed, and the merge that it needs | before the land of a branch with a new seed | as today |
| the budget of all test files (P8) | in the run of each day | one complete run |

Branches with a new seed must land one after the other. The session "Giulia coordinator" can give the order of these branches. The others need no order.

## 7. The measures

| | Measure | Limit |
|---|---|---|
| 1 | The time from the command to `main` for one branch with an empty queue, the median of 5 lands | 6 minutes |
| 2 | Three branches that start in the same minute: the time until all three are on `main` | 10 minutes |
| 3 | A branch with a planted fault between two good ones | only this branch leaves the queue, and `main` never has it |
| 4 | The processor time of this machine for the command | 10 s |
| 5 | Red runs of commits that landed through the queue, in the first three days | 0 |

## 8. The steps

Each push of a step, also one to a branch `queue/*`, needs the word of the owner.

- [x] **Step 1: the workflow.** The start for `queue/**`, the three parts, the job for the comparisons, no second run on `main`, and the limit of the night. Proof: one push to a
  branch `queue/0-try` shows the time of each part, and the parts together have all test files and all checks. On `main` since 2026-12-22 (56c9e782); section 11 has the results.
- [x] **Step 2: the command.** `.github/land.sh` and the test file `LandTest`. The test uses a git repository in a temporary folder in place of GitHub, and a file in place of
  the results. It has one test for each row of section 4: a conflict, a red entry, a red entry before this one, a green chain, a `main` that moved, a script that stopped, and
  a GitHub without an answer. Its limit is 0.3 % of the budget. On `main` since 2026-12-22 (2538fa36); section 12 has the results.
- [x] **Step 3: the proof on GitHub.** Three branches at the same time, then a planted fault between two good branches. Then the owner decides about P10, and a push
  of a commit without a green run must be refused. This step gives the measures 1 to 4.
  The two rounds ran in the night to 2026-12-23, and the measures 2 to 4 hold. The protection of `main` is on since then. Section 13 has the results.
- [x] **Step 4: the rules.** `CLAUDE.md`, the testing guide, decision 146 and the requirement `GR-BOUNDED-TESTS` describe the new way. A message tells the other sessions.
  The step also has the check of the budget of each day, `test/check-budget.sh`; section 14 says why.
- [x] **Step 5: three days of use.** The plan gets the results of the five measures, and then it moves to `plan/done/`. It had eight days of use; section 19 has the results.

## 9. Not in this plan

- A seed that GitHub makes, so that no branch carries one. It would remove the order of section 6, and it needs a plan of its own.
- A merge that solves a conflict by itself.
- A runner of GitHub on this machine. A pull request of a stranger can run code on it.
- The queue for other repositories.

## 10. Risks

- **Tests that fail by chance** cost more, because a red entry makes each entry after it start again. On 2026-12-22, 4 of 57 runs of `main` were red: three times the test of
  a killed holder in `HolderTest`, and one time a wrong count of the memory in `BuildTest`. Both tests are corrected. When a test fails by chance in
  the queue, its correction comes before new branches enter.
- **GitHub is slower than this machine.** One land takes longer than a complete run here with 8 free cores. The gain is that nobody waits for cores or for the turn.
- **The 20 jobs are shared** with the other repositories of the account. A long run there makes the queue wait.
- **A fault that only this machine shows** is found after the land. The sessions run the files that their change reaches here, which finds most of them.
- **The budget goes over 100 % between two days.** P8 says who corrects it, and the number can be higher for one day.
- **A temporary branch is public** before its tests pass. The owner approved the land before, and the repository is public.

## 11. What step 1 gave

The branch `queue/0-try` had the merge of step 1 with `main`, and the comparison `proof`. All jobs were green, and `main` moved to exactly this commit, 56c9e782.

| Job | Files or rounds | Checks | Build | Tests | Whole job |
|---|---|---|---|---|---|
| `runtests.jl --part 1/3` | 15 files | 7,396 | 58 s | 144 s | 223 s |
| `runtests.jl --part 2/3` | 15 files | 1,716 | 56 s | 140 s | 214 s |
| `runtests.jl --part 3/3` | 15 files | 20,771 | 37 s | 101 s | 155 s |
| `run-comparisons.jl proof` | 8 rounds | | 47 s | 201 s | 267 s |

- **The parts together have all 45 files** and 29,883 checks.
- **The time from the push to the result was 4 minutes 53 s,** and 4 minutes 9 s without the comparison. A complete run on one runner took 6 to 9 minutes on that day.
- **A comparison is the longest job.** `proof` takes 30 s with 8 free cores here, and 201 s on a runner with 4 cores.
- **The push of the tested commit to `main`** started only the check of the documents, and the delete of the branch started nothing.
- **The number of an entry** is the count of the commits in its history, so no place must keep the last number.

## 12. What step 2 gave

The command landed its own branch as the entry `queue/986-land-command`.

- **The time from the command to `main` was 4 minutes 40 s,** with three parts and no comparison. The limit of measure 1 is 6 minutes.
- **The processor time on this machine was 1.1 s.** The limit of measure 4 is 10 s.
- **`LandTest` has 24 checks** and needs 0.3 % of the budget. Four planted faults in the command, one at a time, did not pass: a red entry that stays in the queue, a
  green entry that lands before an older one without a result, an entry that starts from `main` and not from the end of the queue, and a good branch that
  counts as red because of the branch before it.
- **The command lands each green entry before its own.** So it does not fit with entries that a person makes by hand and wants to land later.
- **A check of `WorkersTest` failed by chance** in one run on GitHub. Julia has two ways to show the calls of a task that waits, and the test knew only one of them. It now
  knows both.

## 13. What step 3 gave

**Round 1: three branches at the same time.** `land-messages`, `land-results` and `group-comparisons` entered the queue in 16 s, and the last one named 17 comparisons.

- **All three were on `main` after 8 minutes 26 seconds.** The limit of measure 2 is 10 minutes. The first two were there after 5 minutes 14 seconds.
- **At most eight jobs share the comparisons of an entry.** Before, each of 17 comparisons had its own job. GitHub runs 20 jobs at a time, so four of them waited for more than two
  minutes, and the entry needed 10 minutes. Now the same comparisons need about 7.5 minutes, and the longest job has 419 s.
- **The network had two short gaps** in this time, and the commands went on. But a look in a gap gave an empty list of results. Now such a look counts as no look, and `LandTest`
  has a test for it.

**Round 2: a planted fault between two good branches.** The branch `planted-fault` had one test that always fails.

| Entry | Result | Time from the command |
|---|---|---|
| `own-depot` | on `main` | 4 minutes 7 seconds |
| `planted-fault` | exit code 1, with the page of the run, the name of the test and its line | 4 minutes 55 seconds |
| `land-network-gap` | it entered again without the fault, and then it was on `main` | 10 minutes 26 seconds |

- **Only the branch with the fault left the queue, and `main` never had it.** Measure 3 holds.
- **A good branch behind a red one needs the time of two runs.** Its first run goes on after the entry left the queue, but nobody reads its result.
- **Measure 1 has three lands with an empty queue** and three parts: 4:40, 5:14 and 4:07. The limit is 6 minutes, and the median needs two more lands.

**The protection of `main`.** The last job of each run has the name `green`, and it passes when all others passed. The names of the other jobs change with each entry, so
GitHub can not ask for them. The setting of the branch has these values:

| Setting | Value |
|---|---|
| the check that a commit needs | `green`, from GitHub Actions |
| it is also true for the owner of the repository | yes |
| a push with `--force`, a delete of `main` | refused |
| a pull request, a review | not needed |

- **A direct push of a commit without a green run was refused.** The next land of the queue took the same commit after its run.
- **Each change lands through the queue,** also one that changes only documents. Only the owner can switch the protection off, in the settings of the repository.

## 14. What step 4 gave

**The check of each day did not exist.** P8 needs a run of each day on this machine. The guard of each day is step 6 of
[the plan of the measures](../pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md), and it is not built. So step 4 has a small one for the budget alone. The owner approved this
way on 2026-12-23.

- **`test/check-budget.sh`** runs all test files of `main` two times, compares the second run with the limit, and writes a finding. `LandTest` has its test. Four planted faults
  did not pass: one run in place of two, a limit that is ignored, a file that failed without a finding, and a file without growth in the list.
- **A timer of systemd on the machine of the agents** starts it each day at 08:40, from 2026-12-24 on. The hours from 02:00 to 08:30 belong to the measures.
- **The session "Giulia coordinator" reads the finding** and gives it to the session whose land added the most.
- **The limit is 110 % until the branches that wait on 2026-12-23 are on `main`,** and 100 % after that.
- **When step 6 of the plan of the measures is done,** its guard takes this check over.

**The sum has no limit any more.** On 2026-12-24, the owner decided that one file and one job have a limit. So [check-test-files.sh](../../test/check-test-files.sh) takes the place of `check-budget.sh`, and it has no
limit for the sum ([the plan of the limits](../pending/the-tests-have-a-limit-for-one-file-and-for-one-job.md)).

## 15. What the first night of use changed (2026-12-23)

The entry `queue/1182-waiting-calls` hung in the job of the comparisons `again` and `harmless`, past the limit of 15 minutes, and GitHub gave no log. One process of
`harmless` takes up to 5.2 GB, and the command planned 2 GB, so its processes probably filled the 16 GB of the machine. The owner approved these corrections:

- **`harmless` and `reports` plan 5 GB for each process,** so two or three run at the same time on GitHub.
- **A run of chosen test files builds the server first,** in a process of its own, when one of the files uses it. Such a file made the build itself before, and came to
  3,300 to 3,400 MB of its 3,500 MB.
- **`times` in the workflow has the seconds of twelve kinds,** measured in runs on GitHub.
- **The testing guide says what a session does** when a job on GitHub does not answer.

**A check of `WorkersTest` failed by chance** in the entry `queue/1217-plain-tuples` on the same day. A process that crashes must end within 5 s there, and it did not. The runner
of the tests did not switch off the report of a crash, which takes seconds on GitHub (section 15 of
[the plan of the short tests](the-tests-stay-short-and-github-does-the-heavy-work.md) has the same cause for an instance). Now it does, and the check has 8 s.

## 16. What the night of 2026-12-24 changed

The night made its rounds on cccc7295, with 37 kinds of comparisons and the report of the faults. The faults of Giulia that it found went to the sessions of these parts. The other
differences were faults of the tests, and the branch `builds-comparison` corrects them:

- **`agents` and `again` take an edit back that gives more than two tests no end.** Each later test waits for such tests, so a round reached its limit.
- **`git-moves`, `proof`, `library`, `texts` and `instances`** expected something that Giulia does not promise, such as an exact first value after a `push!` of an open value.
- **`--full` prints all that a round with a difference printed,** because the files of a runner go away.
- **The report of the faults ends itself after 45 minutes,** as a comparison does, and each part of the compiler gets the same share of the time that is left.

**The comparison `builds` compared little.** One edit broke the start function, and no later edit repaired it, so 267 of 1,200 edits led to a file. Now half of the edits give a
function a new body with the same types, and an edit that breaks the start function goes back. So 338 of 360 edits lead to a file, in 140 s in place of 130 s on the same 4 cores. The
memory of a process is up to 3,768 MB in place of 3,573 MB. The comparison finds a planted fault in the first round: a new block of code that lies over kept ones. A kind can
now name the least mean of a count, and `builds` needs 10 files in a round.

**One fault that the old comparison found is outside the new one.** Seed 202612240266 of `builds` gave the message "the machine code: there is no code" for a program with an error, in
place of the message that names the error. An own `<` or `<=` has an error, and the program uses `>=` as a value. The new comparison takes a refused edit back and does not read its
message. So the test of the repair has this program.

**`store` and `forms` have a second job.** The faults of the server came from there: 8 differences in 500 rounds of `store` and `forms`, 1 in 260 rounds of `servers`, and none in 435
rounds of `loads`, `git-merges` and `exchange`. So these three make 3,500, 330 and 500 rounds in place of 8,100, 700 and 1,100. The night has 40 jobs in place of 38 and needs about 1,650 minutes of
work in place of 1,630.

**An entry with all kinds lost three jobs at the limit of 15 minutes,** with no difference. Its 38 kinds shared eight jobs, and `times` in the workflow had old seconds for twelve
kinds. Now `times` has the seconds of the runs of two days for 27 kinds, and the count of the jobs follows their sum: about 300 s for a job while eight jobs are enough, and about 450 s with
more. All kinds need 14 jobs. The short comparison `builds` has 20 rounds in place of 24.

**A comparison that needs more than 450 s alone has parts in different jobs.** `collect` was alone in a job of the entry own-show, and the job reached 15 minutes. With this branch, its programs have own `show` methods and prints,
and its 24 rounds need 758 s on the machine of the owner, about two times as long as on `main`. A list of the jobs can not help, because one kind was the smallest piece of work. Now `run-comparisons.jl` has
the option `--part 2/3`, as `runtests.jl` has it, and the workflow gives such a kind parts of at most 300 s, such as `collect:2/3`. The count of the rounds stays in `COMPARISONS`, and all parts together make each round one time.
[LandTest.jl](../../test/LandTest.jl) checks this with the text of the workflow. `collect` counted 850 s and had three parts, not two: a runner can be two times slower than another one, and a job with a half of `collect` would then reach the limit again.

**`times` has new seconds for all 39 kinds, and a job has a limit of 20 minutes.** The next run of own-show with all kinds stopped the job of `builds`, `store` and `prints` at 15 minutes, with no difference. `builds` needed 407 s, and the table
had 220 s. `prints` needed 258 s and had no number. It was the fifth job in two days that the limit stopped without a fault. Two runs of own-show gave the seconds of each kind, and the table has the larger one. `builds`, `language` and `questions` have parts now, no job counts more than
450 s, and LandTest checks this sum. With the 75 to 150 s before the tests, a job with 450 s needs up to 17.5 minutes on a runner that is two times slower, so the limit is 20 minutes and not 15. All kinds need 21 jobs. With the three jobs of the test files, four of them wait for a runner.

**A job has a limit of 30 minutes, and `land.sh` waits 90 minutes for a result.** The owner approved both on 2026-12-29. On this day, the limit of 20 minutes stopped four jobs without a fault: three with a third of the test files, and one with
`questions:2/2`, `loads` and `keyword-lists`, whose comparisons had all ended with no difference. In 18 runs of the day, 41 of 549 jobs with tests needed more than 15 minutes. The limit is only for a job that hangs, which holds the queue for up to 10 minutes longer now.
`land.sh` counts its time from the commit of the entry, so 30 minutes were less than one job can need.

**`times` has the medians of nine entries of 2026-12-29.** The sum of the table was right, 8,340 s against 8,285 s, but the kinds had other shares: `loads` needs 260 s and had 110 s, `type-parameters` 499 s and 115 s, `builds` 360 s and 735 s, and `instances` 77 s and 355 s.
So the longest job had 788 s of comparisons and the shortest one 114 s. With the new numbers they should have about 457 s and 365 s. This is computed from the logs with the shell code of the workflow. The number of jobs stays 33, and an entry needs about as long as before,
19 minutes by the same computation, because the work is the same. The rounds of `questions` do not divide evenly: each of its three parts needs about 290 s, and the table counts 260 s.

**Four kinds have fewer processes, because the memory of a runner was nearly full.** With four processes, `builds` left 318 MB of 16 GB free, `instances` 453 MB, `kills` 619 MB and `git-merges` 1,274 MB. Now `instances` has two
processes, and the other three have three. The 20 rounds of `builds` do not divide well over three processes, so it counts 735 s and has three parts.

**The check of each day makes up to four runs.** The second run of `main` gave 123.8 %, the third one 116.0 % and the fourth one 117.2 %. So when the second run is over the limit, the files run
again, at most two times, until two runs differ by less than 1 point. It has 3 processes in place of 4: with 4 of them, the system ended processes because the 8 GB were full, and
`FaultsTest` did not pass.

**An entry that contains the commit of a red entry does not enter again by itself.** The owner decided this on 2026-12-24. Some branches merge the branch in front of them, to solve a conflict
before the land. When the entry in front is red, `land.sh` enters the ones behind it again without it, but such a branch brings the red code along. The tests of its own entry can miss
the fault, because it can name fewer comparisons. On this day, `hanoi-measure` was behind the red entry of the tuples and had its commits, and it named two comparisons. Its session stopped the command in time.

- **`land.sh` looks at each entry that was before the branch and is not on `main`.** When the branch has a commit of an entry that is not green, the command ends with the exit code 2, and names the
  entry and up to five of the commits.
- **An entry without a result counts as not green too.** When the first of three entries is red, the second one leaves the queue without a fault of its own and enters again. If the third one has its commits
  and enters first, these commits land with the comparisons of the third one only. So the third one enters again only behind the second one, or its command stops.
- **The start of the command by hand does not look at this,** because a branch with the repair still has the red commit in its history.
- **The tests in LandTest** give one command no answer of GitHub, so that the two branches enter in a known order. A first form of the test stopped the command with a signal. It hung in 3 of 10 runs under load,
  because the program `flock` of the stopped command still got the lock.

## 17. What the second night of 2026-12-24 changed

The schedule started its first night run at 08:29 on aa2bcbf3, with the seeds from 202612240000. 22 of the 38 kinds had a difference. I ran one or more red seeds of 14 of these kinds on the
machine of the agents, on aa2bcbf3 and on the compiler of 39fd2f2b.

- **A red seed runs again with the comparison files of its night.** A changed generator makes other programs from the same seed, so a green run on a newer `main` proves nothing. The counts
  of the commands must be equal in both runs.
- **The night found faults of Giulia that no session knew.** The gravest one: `set` never answers for a method with a type parameter that calls itself and has no written result. The
  sessions of these parts have the programs.
- **The branch `night-seeds` corrects four faults of the tests.** An own `show` of an exception is newer than the function that calls it. A decision about a merge can delete a group and keep
  a function in it. Two branches can have no function left. An edit can give a running program a call without an end, where Giulia says `stack_full` and Julia throws a `StackOverflowError`.
- **A job of an entry that left the queue ends in its first step.** GitHub goes on with the run of a deleted branch, and on this day such a run took eight machines from the entries that
  waited. A failure of the network does not end the job.

## 18. What the third night changed (2026-12-25)

**A timer on the machine of the owner starts the night run at 02:17.** GitHub starts the run of a schedule late: the workflow asked for 02:17, and the runs of 12-23 and 12-24 started at 08:22 and 08:29.
They took 2:18 and 2:46 hours with up to 12 of the 20 runners, in the time of the first lands of the day. With the timer, a run ends at about 05:00. The owner approved this on 12-25.

- **The schedule of GitHub stays as the reserve,** 30 minutes after the time of the timer, for a night in which the machine is off or nobody is logged in.
- **A day has one night run.** Two runs of one day take the same seeds, so the second one does the same work again. The script [start-night.sh](../../.github/start-night.sh) looks for a run of the day. The
  timer starts no run when there is one, and a run that GitHub starts then ends after its first job. A run by hand with a kind, a count or a seed has another title and does not count.
- **Not chosen: an earlier time in the schedule alone.** Two delays of about six hours do not say how long the next one is. Without a delay, the run comes in the evening, in the time of the lands.
- The timer is a unit of systemd in the home folder of the owner, `giulia-night.timer`, and it is not in the repository, as the timer of the check of each day.
- [x] The proof is the night of 12-26: the run started at 02:17, and the run that GitHub started at 08:50 ended after its first job. Each night until 12-30 did the same.

## 19. What step 5 gave (2026-12-30)

The numbers come from the list of all runs at GitHub, from 2026-12-23 00:00 UTC, when the protection of `main` was on, to 2026-12-30 08:43 UTC. The time of a run goes from its start to its end at GitHub.
So it does not have the seconds of the command before the push and after the result.

| | Measure | Limit | Result |
|---|---|---|---|
| 1 | from the command to `main` with an empty queue | 6 minutes | held at the start, with 4:40, 5:14 and 4:07 minutes. It does not hold any more, see below. |
| 2 | three branches that start in the same minute | 10 minutes | 8:26 minutes, in step 3 |
| 3 | a planted fault between two good branches | only this branch leaves the queue | holds, in step 3. In the eight days, 92 runs of entries were red, and none of these commits reached `main`. |
| 4 | the processor time of this machine for the command | 10 s | holds, in step 3 |
| 5 | red runs of commits that landed through the queue | 0 | 0 of 241 |

- **241 entries landed in eight days,** and each push to `main` was green. The queue had 410 runs: 313 green, 92 red and 5 stopped.
- **An entry with tests needs more time than at the start.** The median was 9 minutes from 12-23 to 12-25, for 133 entries, and 21 minutes from 12-26 to 12-29, for 77 entries. The longest one had 51 minutes. The language
  grew, so an entry has more kinds of comparisons and more test files. An entry that changes only documents needs half a minute.
- **A green entry does not say that `main` has no fault.** A land runs fixed seeds, and each night runs new ones. Each night until 12-30 found differences on a `main` whose entries were all green.
- The time of an entry is now a part of [the plan of the limits](../pending/the-tests-have-a-limit-for-one-file-and-for-one-job.md): one job has at most 10 minutes of tests.
