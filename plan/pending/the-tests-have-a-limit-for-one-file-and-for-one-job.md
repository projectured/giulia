# The tests have a limit for one file and for one job

> **Status (2026-12-24):** approved by the owner on 2026-12-24, with 10 minutes of tests for each job. Step 1 is done, and the steps go in their order. The owner paused
> the plan from 2026-12-25 to 2026-12-30, and then approved step 2. Step 4 needs a new word of the owner after the probe of step 3.

## 1. The goal

The owner, 2026-12-24: "What's this recurring issue about the percentage budget?" and "I want to fix the budget issue".

This plan answers one question: **which limits keep the tests fast for the person and the agents who wait for them, without a limit that each new feature of the language breaks?**

## 2. The problem

Today all test files of a run without a name share one budget: 3,300 G instructions, which are 60 s with 8 free cores
([decision 146](../../documentation/design/architecture-decisions.md#146-github-does-the-heavy-work-of-the-tests)). Each feature adds tests, so the sum grows with the language:

| Commit | All files | The files that only GitHub runs | The files that count for the budget |
|---|---|---|---|
| `main` on 2026-12-23 | 103 % of the budget | none | 103 % |
| `main` on 2026-12-24, in the morning | 153 % | 7 files | 117 % |
| the entry with the tuples of each length, 2026-12-24 | 215 % | 14 files | 136 % |
| the branch with own `==` and `hash`, 2026-12-24 | 241 % | 14 files | 159 % |

So 14 files moved out of the budget in two days, and four rounds of work made tests cheaper. The sum still grew.

**Nobody waits for this sum.** GitHub runs all files before a land, in three jobs. An agent runs only the files that its change reaches: 832 such runs on 2026-12-24, of about one minute each. So the budget costs
decisions of the owner and work of the sessions, and it makes no wait shorter.

**What people wait for** is a chosen file on this machine, and an entry of the queue on GitHub. The entry with the tuples ran two times on 2026-12-24, with all 41 kinds of comparisons:

| | Run 51616863091 | Run 51621545026 |
|---|---|---|
| jobs with tests | 24 | 24 |
| from the push to the end | 27 min, with other entries at the same time | 15 min |
| the longest job | 15:06, and 6:12 of it was one slow download | 9:53 |
| the machine time of all jobs | 186 min | 164 min |
| – the tests | 133 min | 120 min |
| – the build of the package, again in each job | 38 min | 35 min |
| – the libraries of the system | 11 min | 5 min |

So a fourth of the machine time is not a test. In the tests, the random comparisons take 121 min of the first run, and the test files 12 min.

## 3. What is decided

| | Decision | Source |
|---|---|---|
| 1 | One test file has a limit, and one job on GitHub has a limit. There is no limit for the sum of all test files any more. | the owner, 2026-12-24, "Yes" to this question |
| 2 | The limit of one file stays 13 % of the old budget, and `CloneTest` has 14 %. | the owner, 2026-12-22 and 2026-12-24 |

The owner approved the other decisions with the plan, on 2026-12-24. The question named P2, the 10 minutes for each job. The others are proposals of the assistant.

| | Proposal | Rejected |
|---|---|---|
| P1 | The limit of a file is a count of its own: 429 G instructions, and 462 G for `CloneTest`. The owner set 490 G for `CloneTest` on 2026-12-25, when the shared entry of repairs needed 462.8 G, and on the same day for `TestProgramTest`, which needed 425 G on `main`. The line of a file shows its share of this limit. | A share of a budget that has no meaning any more. |
| P2 | The tests of one job take at most 10 minutes. The workflow shares the kinds of comparisons between the jobs with a table of their seconds. The daily check computes the median of the last five runs for each kind and for each part of the test files, and it writes a finding when a job of a land with all kinds needs more than 10 minutes with these numbers. GitHub stops a job after 25 minutes, and not after 20: a job needs up to 2.5 minutes before its tests, and one machine can be two times slower than another one. | A red job after 10 minutes. Then a good branch leaves the queue by chance, because its machine is slow. Also a limit of 8 minutes with the stop at 20: the comparisons of today fill 84 to 95 % of it, so the next features break it again. With 10 minutes they fill 67 to 76 %. |
| P3 | An entry has at most 40 jobs with tests, in two rounds of 20, because GitHub gives 20 machines at a time. The owner set 40 in place of 20 on 2026-12-30: "Yes on CI", to the question if a land can use at most 40 test jobs of 10 minutes in place of 20. | No limit for the count. Then more jobs hide the growth, and the entries wait for each other. |
| P4 | The daily check still computes the sum and keeps it in its table. The sum alone is never a finding. | No sum. Then nobody sees a jump, such as a file that costs two times more after one land. |
| P5 | When the work does not fit into 40 jobs of 10 minutes, the session whose land added the most makes the rounds of a comparison cheaper. A smaller count of rounds stays possible, as [the testing guide](../../documentation/guide/testing-guide.md#the-random-comparisons) says today, but it makes the check before a land weaker. So each finding names every count that became smaller since the check before, and the owner sees it. | An entry that waits, or a decision of the owner for each feature. |
| P6 | Two test programs with equal functions use one compiled function. A probe measures the gain first, and the owner decides after it. | The build without a probe. The gain is only an estimate today. |

**P2 and P3 together are the limit for the growth.** Decision 146 rejected "a limit for each file only, because a file that reaches it is split, and the whole still grows". A split file now goes into the same
20 jobs. So all tests of one entry can use at most 200 minutes of machine time, and on 2026-12-24 they used 120 to 133. Since 2026-12-30 the count is 40, and section 10 has the numbers. With the medians of the
three complete runs of 2026-12-24, 3 jobs of test files and 17 jobs of comparisons are enough, and the longest one has 7:22 minutes of tests.

## 4. What an agent sees

Today a run of three files prints a share of the budget. A file with 60 % of its limit then looks small:

```
LanguageTest        2,411 checks   27.3 s   7.8 %
```

With this plan, the number says how near the file is to its own limit:

```
LanguageTest        2,411 checks   27.3 s   60 % of the limit
CloneTest               9 checks   41.0 s   104 % of the limit: this file did not pass
```

The numbers are examples. The daily check writes a finding for three cases only: a file did not pass, a file is over its limit, or a job is over its 10 minutes. The finding names the file or the kinds, the lands since the last check, and
the session that makes room.

## 5. The steps

The plan has five steps, and no step adds another one.

- [x] **Step 1: the limits.** P1, P4 and P5: [TestFiles.jl](../../test/TestFiles.jl), [runtests.jl](../../test/runtests.jl) and the daily check, whose limit of 150 % for the sum goes away. The new decision 211 takes the place of
  the budget in decision 146. The requirement `GR-BOUNDED-TESTS`, `CLAUDE.md` and the testing guide get the new limits. *Done when* a run of all files over the old budget ends with the exit code 0, a planted file
  over its limit does not pass, and the daily check writes no finding for the sum. Section 9 has the design and the results.
- [ ] **Step 2: the jobs on GitHub.** It starts after step 5 of [the tests of a land](../done/the-tests-of-a-land-run-on-github.md), which is done since 2026-12-30. Section 10 has the design and the numbers.
  Three parts:
  - [x] **Part 1: the libraries.** They come from a cache of GitHub, or `apt` gets a limit of one minute and a second try.
  - [x] **Part 2: one build for all jobs.** A probe first: one job builds the package, and the others take the files. Julia makes these files for the processor of the machine, and the machines of GitHub differ. So all
    jobs set `JULIA_CPU_TARGET` to one general x86-64 processor. When a machine does not accept the files, it builds again, and the plan gets the reason. This part saves about 30 minutes of machine time, so other entries
    wait less. It does not make one entry shorter, because all jobs wait for the build.
  - [x] **Part 3: the limits P2 and P3.** At most 40 jobs with tests. A program plans a job with up to 520 s in place of 450 s, and it takes the seconds of each work from the last runs.
  - [x] **Part 4: a failure shows early.** The test files run first, and the first red job ends the land. The owner asked for it on 2026-12-30.
  - [x] **Part 5: only the red and the changed works run again.** The user asked for it on 2027-01-02: "this has to be fixed, we are wasting a lot of time of testing,failure,testing,failure…". It replaces the stop of part 4: a red
    run goes to its end and shows all its faults ([decision 211](../../documentation/design/architecture-decisions.md#211-a-test-file-has-a-limit-and-the-sum-of-all-files-has-none)).
    - **Found:** from 2026-12-30 12:00 UTC to 2027-01-01, 30 of 77 runs of an entry were green. The other 47 used 1,137 minutes, and most of them had one red job.
    - **The key of a work** has the contents of the files that it uses. A table of the folders was the alternative. The names in the texts are enough: with 374 test files and 68 kinds, a change of one test file in Julia starts one work in the
      middle, a file with tests in Giulia about 26, and `run-comparisons.jl` the random comparisons and two test files that start it.
    - **Traps that the count showed:** comments name many other files, so they do not count. The lists of all works, such as `TestFiles.jl`, also name the helper files that they prepare for some works, so there only a name with its ending counts. The two
      folders `test` and `comparison` have files with equal names.
    - **The parts of the test files have equal seconds.** The user saw on 2027-01-02 that one part needed much longer than the others: 756 s, and 232 to 540 s for the other 17. The results of a work have its seconds, so they take the place of the
      artifact `times`. A part is now a list of names, which [share-work.jl](../../.github/share-work.jl) makes.
    - **Open, not decided:** whether green comparisons of an earlier run are enough for a land after a small change of Giulia. Today a change of Giulia runs all works.

  *Done when* five entries with all kinds have at most 40 jobs with tests, no job but `library` needs more than 10 minutes with the medians of these entries, and the machine time outside of the tests is at most 20 minutes for each entry. Without part 2 this
  last number is 40 minutes.
- [ ] **Step 3: the probe of equal functions.** It changes nothing on `main`. Most of a test file with a program is the work of LLVM, and some files compile the same functions many times: in `ArrayLibraryTest` of the branch `array-functions`,
  four programs share their base, and 22 of 24 s are the compile. A process keeps each compiled function by its text for LLVM (`CODE_BLOCKS` in [LanguageRun.jl](../../test/LanguageRun.jl)). But the text has the numbers of the
  functions that it calls, and each program counts from 1, so equal functions have other texts. The probe counts, for each test file, the functions whose texts differ only in these numbers, and the
  instructions that they cost. *Done when* the plan has this table.
- [ ] **Step 4: equal functions compile one time.** Only with the word of the owner after step 3, and only when the probe shows at least 20 % fewer instructions for all test files together. Else this step falls away. Two
  parts: equal functions get equal numbers, and the test files share one folder with the compiled functions. The night runs all test files one time without this folder, so that no kept function hides a
  fault of the compiler. *Done when* all test files pass with the folder and without it, and the gain is there.
- [ ] **Step 5: the proof.** Seven days in a row with the measures of section 6. The plan gets their table and moves to `plan/done/`.

No step changes the compiler, the server or the seed.

## 6. The measures

| | Measure | On 2026-12-24 | Target |
|---|---|---|---|
| 1 | the longest tests of a job in an entry with all kinds | 9:46 and 7:30 | 10 min, with the medians of five runs |
| 2 | the jobs with tests of such an entry | 24 | 20 |
| 3 | from the push to the end, when no other entry runs | 15 min | 12 min was the plan. With 40 jobs it is about 25 min (section 10). |
| 4 | the machine time outside of the tests | 44 and 53 min | 20 min |
| 5 | the test files over their limit | 0 on `main` | 0 |
| 6 | the instructions of all test files | 7,100 G | no limit. After step 4, 20 % less than before it. |
| 7 | the questions to the owner about the cost of all tests | at least 4 on this day | 0 |

## 7. The risks

- **The work grows until the 40 jobs are full.** The tests of 2026-12-30 can grow by about 25 to 30 %. Then P5 applies, or the owner decides about more time for a job.
- **A slow machine of GitHub gives a wrong finding.** So P2 takes medians of five runs, and it stops no land.
- **A shared folder hides a fault of the compiler.** A test then uses a function that an older compiler made. So the name of a kept function has the version of the compiler and its settings, and the night runs
  without the folder.
- **One build for all jobs is a single point that can fail.** Then each job builds by itself, as today.

## 8. Not in this plan

- **Fewer comparisons for a land.** A change of the compiler reaches nearly all 41 kinds, and the sessions name the kinds of a smaller change already. The rounds stay as they are.
- **The tests move from Julia into Giulia.** [The system needs no Julia](the-system-needs-no-julia.md) does this.
- **A second try for a red run.** Decision 146 rejects it, because it hides the tests that fail by chance.
- **The pushes of the editor,** which use the machines of the same account. The coordinator of the lands gives them a time.

## 9. What step 1 gave

**The design.**

- **A test file has a limit of its own.** `INSTRUCTION_LIMIT` in [TestFiles.jl](../../test/TestFiles.jl) is 429 G instructions, and `INSTRUCTIONS_OF_FILES` names the files with another limit, today only `CloneTest`
  with 462 G. The pool of the workers got a limit for each job. It compares the count after the file ended, because Linux gives the count of a process only then. The limit of the time stops a file that does not end.
- **The last line of a run shows the sum,** and the sum never changes the exit code. A run ends with the exit code 1 only when a file did not pass.
- **[check-test-files.sh](../../test/check-test-files.sh) takes the place of the check of the budget.** It has no option for a limit. It runs all files of `main` and writes their counts into `counts.tsv`: two times until
  2026-12-30, with the counts of the second run, and one time since then. A file over its limit runs one more time by itself. The table of the old check, `budget.tsv`, stays in the folder as it is.
- **A finding compares the rounds of the comparisons with the last finding,** and not with the last check. On a day without a finding nobody reads the difference, so a smaller count of that day must stay for the next finding.
- **A finding names the files that grew** by 2 points of their limit or more, the sum before and now, and the lands since the last check.
- **The limit of a job is not in the check yet.** It is part 3 of step 2.

**The checks.** A planted file with 848 G instructions did not pass: `over the limit of 429 G instructions 104.8 s  198 % of the limit`, and the exit code was 1. A run of all 90 files on 2026-12-24, on the
merge with `main` fe293417, used 8,181 G instructions in 7:42 minutes, with 3 processes. This is 248 % of the old budget, and the sum stopped nothing. 89 files passed. The only fault was the link of `CLAUDE.md` to the old
heading of the testing guide, and `CLAUDE.md` changes with the land. The files nearest to their limits are `CloneTest` with 90 %, `TestProgramTest` with 88 %, `KeptAnswerTest` with 85 %, `NewServerTest` with 73 % and
`LanguageTest` with 70 %.

**The count of a file does not depend on the memory of its job.** `KeptAnswerTest` needed 12.0 to 13.7 % and once 28.7 % of the old budget in several jobs, so its count was measured on 2026-12-24, on the end commit of the
branch with own `==` and `hash` (bead666e):

| Run | Share of the limit of 429 G |
|---|---|
| collector of Julia with a limit of 4,096 MB, the first run of the new code | 107.3 % |
| the same, with the code of Julia from the run before | 94.2 % |
| limit of 5,120 MB | 95.4 % |
| limit of 8,192 MB | 94.8 % |
| 8,192 MB, with an empty object cache of Julia | 102.1 % |
| the same, with the cache of the run before | 93.3 % |

- The limit of the collector changes nothing, also with 3.2 GB of live data. So no test process gets a fixed limit.
- The first run of new code costs 9 to 13 points more. 13.7 % of the old budget is 105 % of the limit, as such a first run. So a file over its limit runs one more time.
- One build of the package needs 624 G instructions, 18.9 % of the old budget. A test process builds the package when a source file changed after the start of the run. This fits the 28.7 %, but the log of that run is gone, so it is not proven.
- **`KeptAnswerTest` has only 5 to 7 % of room on this branch,** and its cost grows with the program of the compiler, which it edits. Step 3 does not help it, because it runs few test programs. When it is over the limit, the
  session whose land made it so moves edits to the comparison `questions`, or divides the file.
- **`KeptAnswerTest` is two files since 2026-12-26.** It needed 451 G instructions on `main` 34d4f2231, 105 % of its limit. `KeptBoundTest` took 4 of its 8 seeds. The two files need 257 G and 274 G
  instructions, 60 % and 64 % of the limit. Each one has a peak of about 4,800 MB, because each one holds the program of the whole compiler, so both have the memory limit of 5,000 MB.
- **The program of the compiler has a region of its own since 2026-12-29.** The calls that find its answers left 2,580 MB in its region, and the program holds 86 MB. After the move, the peaks are 2,881 MB for
  `KeptBoundTest`, 2,876 MB for `KeptAnswerTest`, 2,766 MB for `SelfCompileTest` and 2,938 MB for `QuestionTest`. Before it, `main` needed 4,891, 4,390, 4,498 and 3,880 MB. The limits stay, and the common limit
  of 3,500 MB is enough for each of these files now.

**The machine code of the tests has a folder of its own in each worktree.** Julia keeps the machine code of single functions in one file for all projects of the machine. This file reached its largest size, 17.2 GB, on
2026-12-24, and `BuildTest` was over its limit without a change. The shares of the limit of a file, on the branch of step 1:

| File | The shared file, full | No kept code | A folder of its own, runs 2 to 5 | A folder of its own that is too small |
|---|---|---|---|---|
| `BuildTest` | 113 and 116 % | 65 % | 54 % | 65 % |
| `QuestionTest` | 59 and 60 % | 26 % | 17 to 18 % | 24 to 25 % |
| `TypeParameterTest` | 20 and 22 % | 56 % | 19 % | 22 to 23 % |

- The owner approved a folder for each worktree on 2026-12-24, with a limit of at most 512 MB. The limit is 256 MB, and the file can have two times this size on the disk.
- These three files need 25 MB. In the last column the limit was 8 MB, so a small file that is full costs no more than no kept code. The large cost of the shared file comes from its size,
  and not from a full cache.
- **All 98 files on 2026-12-25,** two runs with 3 processes that started with an empty folder: 9,035 and then 8,732 G instructions, and 276 and then 334 MB on the disk. All files passed. The files nearest to their limits were
  `CloneTest` with 94 %, `TestProgramTest` with 92 %, `KeptAnswerTest` with 85 % and `ProofTest` with 71 %. The two runs used at most 8.7 GB of memory.
- **A run without `--processes` counts 2 GB for each process.** With 1 GB for each one, a job with 14 GB and 8 cores started 8 processes, and the system ended three of them. The owner approved this on 2026-12-25.
- **`TestProgramTest` stays one file.** It needed 99 % of 429 G on `main` a624d097. Two files were measured: the tests of the checker, the requests and the binder need 88 % and 48 s, and the other tests of the compiler 79 % and
  41 s. The whole file needs 98 % and 46 s. The compiler as a program costs 23 %, and with the 15 tests of `RequestTest.gl`, which use it, 73 %. So two files make all tests more expensive, and nobody waits less.
  Step 3 looks at this common part.
- **`TestProgramTest` and `ReaderProgramTest` run without copies of functions since 2026-12-25,** with the setting `copy limit=0`. `TestProgramTest` needed 99 % of its 490 G on the branch `type-families`. Now it needs 89 %, and
  `ReaderProgramTest` 51 % in place of 54 %. Most of the cost is the work of LLVM for the 3,121 functions of the compiler that the tests of `RequestTest.gl` use: 21 s in place of 30 s. The code with copies has its test in each file
  that uses the built server. A split was measured again: 89 % of 490 G and 94 % of 429 G, which is 354 G more in each complete run, so the file stays one file.
- **Rejected:** no kept code, because `TypeParameterTest` then needs almost three times the instructions. A link in `build/depot` to a cache, because a copy of the project for a fault must use the folder of its project: the
  setting `JULIA_OBJCACHE_PATH` goes to each child process by itself.

## 10. The design of step 2

**The numbers before it.** Nine entries with all kinds ran on 2026-12-29 and 2026-12-30:

| | Nine entries |
|---|---|
| jobs with tests | 33 to 37 |
| the tests | 229 to 289 min of machine time |
| the build of the package, again in each job | 52 to 63 min |
| the libraries of the system | 7 to 13 min, and one job needed 337 s |
| from the start of the first job to the end of the last one | 21 to 36 min |
| jobs with more than 10 minutes of tests | 1 to 6 |

The longest works are a part of the test files with 581 to 694 s and once 1,160 s, then `language` with 516 s, `compiler` with 492 s, `library` with 463 s and `reader` with 453 s. These are medians. A kind
of `compare.jl` uses no package, so its job never built it.

**P2 and 20 jobs do not hold together.** 20 jobs of 10 minutes have room for 200 minutes of tests, and the tests of all kinds need 229 to 289. Three ways exist:

| | Way | The time of an entry with all kinds, an estimate |
|---|---|---|
| a | At most 10 minutes for each job, and at most 40 jobs, which are two full rounds of 20 | 19 min. The second proof run showed that this was wrong: it is about 25 min. |
| b | Also at most 20 jobs. Then about 90 minutes of tests leave the check before a land. | 14 min |
| c | 20 jobs with up to 15 minutes each | 18 min |

The owner chose way a on 2026-12-30: "Yes on CI". 40 jobs of 520 s have room for 347 minutes of tests, and all kinds need 263 minutes
with the median times. The page of an entry has a warning when its tests need more
than 90 % of this room, and then P5 applies. An entry that needs more than all of the room still runs in 40 jobs, and they are longer.

**One job builds for all jobs.** The job `build` makes the package and the server with [prepare-build.jl](../../test/prepare-build.jl), and packs the folder `build`. Each job with tests unpacks it. All jobs set
`JULIA_CPU_TARGET` to `x86-64-v3`. The keys of the machine code of Giulia have the processor. So on another processor the server is built again, and no job uses code that its processor does not have. A trial on this
machine with the official Julia 1.14.0-rc2:

| | Without the packed build | With it |
|---|---|---|
| the package | 103 s | 1 s |
| the server | 16.7 s | 4.3 s |
| the prepared store | 35.2 s | 1.1 s |
| the packed file | | 92 MB, from 479 MB in 1 s |

When the job `build` fails, each job builds by itself.

The first proof run on GitHub, on 2026-12-30, took the shared build on all 16 machines that began their tests:

| | A job before | A job with the shared build |
|---|---|---|
| the package | 100 to 174 s | 1 s, and 2 to 8 s for the download |
| the server | 25 to 45 s | 5.7 to 8.9 s |

The job `build` needed 222 s: 128 s for the package, 33 s for the server and 59 s for the store. All jobs with tests wait for it.

**The jobs share the tests by the times of the last runs.** [share-work.jl](../../.github/share-work.jl) takes the place of the table of seconds in the workflow, so no person corrects a table when a file or a kind grows. Each green run
keeps the seconds of its works in the artifact `times` for 90 days, and the next run takes the median of the last five times of each work. A work with more than 300 s is divided into parts. The kinds of `compare.jl` have no parts,
because each one makes its rounds in three processes. All kinds give 40 jobs, and the longest one is `language` with 629 s, the median of 11 runs. The test files alone give 10 jobs.

**A run that finds no recorded times takes them from a file.** [times.tsv](../../.github/times.tsv) has the medians of the runs of three days. The first proof run on 2026-12-30 had no such file, so each kind counted 100 s. It got 20 jobs, and
some of them had about 27 minutes of tests, such as `agents field-renames library questions`, near the end of a job after 30 minutes. A land would get such jobs each time when GitHub gives no answer about the last runs. With the file,
the same run has 40 jobs, and the longest one has 629 s. A recorded time always goes before the file, so nobody has to correct the file when the times change slowly.

**The second proof run** had all kinds and was green in all 40 jobs, on 2026-12-30. At its start, 19 other jobs of the account ran. The other run is the entry before it with all kinds, `language-joined`, with 37 jobs:

| | Without the shared build | With it |
|---|---|---|
| the tests | 283 min of machine time | 284 min |
| the build of the package in the jobs | 63 min | 1 min, and 5 min for the job `build` |
| the libraries, the downloads and the rest | 17 min | 20 min |
| all jobs together | 363 min | 310 min |
| from the start of the first job to the end of the last one | 31.9 min | 29.8 min |
| the longest tests | 959 s | 691 s |
| jobs with more than 10 minutes of tests | 4 | 3 |
| the wait of a job for a machine | 186 s as the median, 925 s at most | 366 s and 804 s |
| the same jobs alone on 20 machines, calculated | 27.1 min | 26.4 min |

- **The gain is machine time, 15 % of it.** So the next entries wait less. One entry alone is not faster, because the tests wait 5.4 minutes for the job `build`. The estimate of 19 minutes forgot this wait, and it took the longest job
  first. GitHub starts the jobs of a run in an order of its own: `language`, the first one of the list, began after 341 s.
- **The prepared store is not in the shared build.** The job `build` needed 67 s for it, and all jobs waited. Only one job uses it, and this job made it again in 77 s. The probable cause is another processor. Without it, the tests start
  about one minute earlier.
- **The three long jobs** are `language` with 691 s, `library` with 662 s and the part of the test files with the prepared store and `servers` with 622 s. `language` and `library` have no parts. Their medians are 629 s and 582 s. The medians
  of the next five entries decide if `language` gets parts.
- **`library` has parts since 2027-01-02.** In the run 53226177395 it needed 846 s, and each of its three processes made only 4 of its 6 rounds before its 600 s ended. Almost all of its time goes to the rounds, so two or three jobs share the
  same 18 rounds and the same seeds. `language` still has none: its chosen programs need much of its time, and only one process makes them.
- **The general processor costs nothing.** One round of `language` on this machine needed 154.5 s with `x86-64-v3` and 154.9 s with the code for its own processor.

**The owner approved the land and the push** on 2026-12-30: "Yes to all 3", with 363 against 310 machine minutes and the condition that the run at GitHub is green. The step is done when five entries with all kinds keep the measures of
section 5.

**A failure shows early.** The owner, on 2026-12-30: "Can't we make the tests faster on CI? It takes too long to get a failure or pass. Perhaps make it more parallel?" The last 57 runs of the queue say where the time goes:

- GitHub gives the account 20 machines at a time, and an entry with all kinds already has 40 jobs. So more jobs do not help. The plan Pro of GitHub has 40 machines.
- 15 entries were red by a test. The first red job ended after 16.6 minutes as the median, and the land command waited for the end of the run, after 26.7 minutes. In nine of them the first red job had test files.
- 43 % of the machine time went to red runs, while other entries waited.
- GitHub does not start the older job first: of two jobs that waited, the one that waited 1 to 5 minutes longer began first in only 14 % of 108 cases.

The owner chose: "yes, test files first and stop at the first red job". So the jobs have three groups. The ten kinds of `compare.jl` use no build and run beside the job `build`, where 19 machines had no work for 4 minutes. The test
files come next, and the random comparisons start when all test files passed. [land.sh](../../.github/land.sh) looks at the jobs of its run. At the first red one it prints the failure and ends. It also asks GitHub to stop
the run, and the run of an entry that left the queue. GitHub refuses this for the login that `gh` uses on this computer, because it can only read. The owner answered "Yes" to
"Can the land command use your login `projectured` to stop the GitHub run of an entry that is red or that left the queue?" So the command takes this login for the stop, and for nothing else. With all kinds, 8 jobs are early, 12 have the test files, and 20 follow. An estimate for an entry alone: a fault in a test file shows after about 11 minutes in place of 27, and all
is green after about 22 minutes in place of 26. The price is that a run shows only its first fault.

**The first run with the new order,** of the change itself, on 2026-12-30, with all kinds and no other land beside it. All 43 jobs were green:

| | Estimate | Real |
|---|---|---|
| the last test file | 11 min | 14.7 min, and 11 of the 12 jobs with test files at 11.6 min |
| the end | 22 min | 28.9 min |
| all jobs together | | 308 min |

Only 19 machines worked for the run, because ProjecturEd used one. So one job of each round waited, and the next round waited for it. In the first round it was the job with the prepared store, the second longest one. A calculation with 19 machines and
the recorded seconds gives 29.2 minutes, so it fits the real run. With 18 jobs for each round it gives 24.6 minutes with 18 machines and 24.3 minutes with 19 or 20. So a round has 18 jobs, and an entry at most 36, which is less than the
40 of the owner. The warning still comes at 312 minutes of tests, which is now the time of all 36 jobs. The owner, on the same day: "yes, land
two-places-stay-free with the next complete land".

**What grew, and the room that is left.** All kinds need 285 minutes of tests on 2026-12-30, so 27 minutes are left before the warning. The first column has the medians of nine runs before, and the second one those of three runs with recorded times:

| | Before | On 2026-12-30 |
|---|---|---|
| all test files, the seconds of a machine | 2,732 | 3,172 |
| `reader` | 442 | 591 |
| `questions` | 875 | 1,007 |
| `printer` | 358 | 471 |
| `code` | 359 | 457 |
| `commands` | 268 | 350 |
| `library` | 582 | 661 |
| `tasks` | 153 | 220 |
| `harmless` | 220 | 285 |

- **The test files grow by new files.** From the evening of 2026-12-29 to the next afternoon, 206 files became 238. The 32 new ones need 1,638 s of 11,065 s. The most expensive of them: `ComputedItemsTest` 120 s, `GeneratorValueTest` 118 s,
  `ServerSaveProgramTest` 108 s, `ClosurePlaceTest` 104 s and `DateTest` 99 s. The files that existed before need less than before. A machine runs four files at the same time.
- **An estimate:** a new file needs 51 s in the mean, so 74 more files need about 16 minutes of a machine. With them, 11 minutes are left.
- **The most expensive files now:** `NewServerTest` 200 s, `ReaderComparisonTest` 171 s, `MadeTypeTest` 170 s, `KeptAnswerTest` 145 s and `GeneralCodeTest` 143 s.
- The machines of GitHub differ by up to 1.6 times, so the change of one kind is certain only from about 30 %: `reader`, `printer`, `commands`, `tasks`, `harmless`.

**"Done when" of step 2:** four of the five entries with all kinds ran, and the medians of five entries decide:

| Entry | Jobs with tests | Outside of the tests | Jobs over 10 minutes | The longest one |
|---|---|---|---|---|
| `jobs-share-one-build` | 40 | 33 min | 2 | `library`, 709 s |
| `test-files-go-first` | 40 | 23 min | 7 | `types names`, 693 s |
| `ten-repairs`, the first one with 18 jobs for each round | 36 | 22 min | 7 | `library`, 765 s |
| `definition-versions` | 36 | 23 min | 7 | `compiler names`, 729 s |

`ten-repairs` needed 38.7 minutes, because the CI of ProjecturEd and another entry had machines at the same time. With the length of its jobs and a free machine for each one, it is 23.5 minutes, and the last test file ends after 11.7.
`definition-versions` had a free machine for each job, and needed 28.2 minutes. The last test file ended after 15.4.

With the medians of these four entries, only `library` needs more than 10 minutes: 701 s. `language` has 532 s. All kinds together need 267 minutes, so 45 minutes are left before the warning.

**`library` stays whole, and can need more than 10 minutes.** The owner decided it on 2026-12-30: "Yes" to the question that said what a split gives. `library` runs beside the test files, and nothing waits for its end. With two jobs of about
450 s, a complete entry does not get faster: 23 to 25 minutes in place of 22 by a calculation, and 3 minutes more of a machine, because each job starts three servers again. A fault in `library` shows about 3 minutes earlier. The split comes when
`library` ends an entry as the last job, or when its median is over 900 s. The local branch `library-in-two-parts` (26e6a2456) has it, with its tests.

**The machines make a job long, and not the parts.** In the four entries, the parts of one kind were not equally long, up to 1.6 times the mean. But no part was the long one each time: `proof:1/2` had 1.12, 0.76, 1.00 and 0.69 of the mean. And in a slow job, all works
are slow together: `proof:2/2 conditions exchange` needed 1.38, 1.32 and 1.28 times the usual seconds. So another division of the parts gives nothing. The slowest machine of each round decides when an entry ends. In
`definition-versions`, the longest job of the test files needed 10.8 minutes and the mean one 6.7, and in the second round it was 12.5 against 9.1.

**A branch gets the tests of GitHub before its land, and does not land.** On 2026-12-30, "Giulia macro" found that [land.sh](../../.github/land.sh) took each branch below `queue/` as an entry when its first parent was the newest `main`. So a green
`queue/test-<name>` could land without the word of the owner. No branch landed in this way. The land command takes only the names with a number now, and [test-branch.sh](../../.github/test-branch.sh) pushes the merge for the tests alone. The owner approved the land with the
push on 2026-12-31: "Yes to all".

**Later, when the tests are written in Giulia.** The owner, on the same day: "Later when the tests are bootstrapped we can do only tests based on what changed and run the full tests after the land to detect incremental testing
issues". So a land then runs only the tests that its change reaches, and all tests run on `main` after it. A test that is red only there shows a fault in the choice of the tests. This is no step of this plan. It changes the answer of the owner
from the same morning that no test leaves the check before a land, so it needs a plan of its own.

**The libraries.** [install-libraries.sh](../../.github/install-libraries.sh) gives a try of the download 60 s, and the next try goes on with the files that are complete.

**Rejected:**

- **The first 20 jobs do not wait for the job `build`,** and make the package by themselves. An entry then ends about 3 minutes earlier, and needs about 44 minutes more machine time, which is most of the gain.
- **A cache of GitHub in place of an artifact.** A cache belongs to a branch, and each entry of the queue has a branch of its own. So an entry finds only the cache of `main`, whose build is never the build of the entry.
- **The times come from the logs of the jobs,** as part 3 planned it. Then the program reads the log of each job of the last runs, and finds its times in the text of the output. One small file for each run needs neither.
- **The times of a pull request from another repository.** Its workflow can write any number, so the program takes only the artifacts of this repository.
