# The tests run in many processes

> **Status (2026-12-17):** approved by the owner. The owner asked for this plan on the same day, after a study of where the time of
> the agents goes. Step 1 is done (2026-12-17, [section 9](#9-what-step-1-gave)), and step 2 too ([section 10](#10-what-step-2-gave)). Step 3 is next.

## 1. The goal

Agents wait for the tests of Giulia much longer than necessary. The tests, the random comparisons and the runs with faults use one
processor core, on a machine with 32. An agent also can not run one test file alone, because most files use functions of other test
files. And a run that never ends makes the agent wait for the limit of the whole run.

This plan answers one question:

**Can an agent get the result of each kind of test with one command, as fast as the free cores allow?**

### What the study found

The numbers are from the four sessions that worked on Giulia from 2026-12-16 18:47 to 2026-12-17 11:00.

| What the agents waited for | Minutes |
|---|---|
| random comparisons | 97 |
| some tests, or a small script | 78 |
| runs with a fault put into the code, to see if a test finds it | 76 |
| the whole suite | 51 |

- **One core:** 84 % of the time in which the agents waited for any run of their own, the run used one core.
- **Files that need others:** 17 of the 25 test files fail when they run alone. 11 files define about 30 names that other files use.
- **Runs without an end:** in two sessions, the agents waited 66 minutes for runs that ended at their limit or were stopped.
- **Tools written again:** the agents wrote scripts for these runs again in each session. This is the smallest part, about 12 minutes.

### What a first try showed

One run of each, on a copy of the branch `store-and-binder` (13ebf34), with the package already built:

| | One process, 2 cores | 8 processes, 8 cores |
|---|---|---|
| time of the whole suite | 96 s | 32 s |
| processor time | 105 s | 179 s |
| memory | 2.6 GB | 5.5 GB |

Two of the 25 files had errors in the second run, because the try found their files in the wrong folder. So 32 s is not exact.
The processor time grows, because each process compiles the Julia code of the tests for itself.

## 2. What is decided

The owner decided that there is a plan for the test command and for the tools for faults and random comparisons (2026-12-17). All
other choices in this plan are proposals of the assistant, which the owner approved with the plan.

| | Proposal | What it replaces |
|---|---|---|
| 1 | A test file uses helper files, and never another test file. | Each process could load all test files without their tests. This takes up to 3 s for each file, and hides which file needs what. |
| 2 | `test/runtests.jl` is the test command, and `Pkg.test()` runs the same file. | A second command beside `Pkg.test()`. The two would become different with time. |
| 3 | The agent names the files. | A rule that guesses which tests a change needs. A wrong guess hides a fault. |
| 4 | Each kind of run has one limit for each process, and not one for the whole run. | One long limit, as today. |
| 5 | Random comparisons get their size from the command, and no longer from variables such as `GIULIA_EDITS`. | Two ways to do the same. |

## 3. What an agent types

```
julia --project test/runtests.jl                                  all tests
julia --project test/runtests.jl StoreTest BinderTest             two files
julia --project test/run-comparisons.jl questions 40              40 rounds of one random comparison
julia --project test/run-faults.jl random 200 --in Binder,Edit -- BinderTest StoreTest
julia --project test/run-faults.jl listed faults.txt -- TestRunTest
```

Each command knows three options: `--processes <count>`, `--limit <seconds>` and `--memory <MB>`. The random comparisons and the random
faults also know `--seed <number>`. The tests have fixed seeds, because some of them check that the random work reached each case.

The answer is short when all is well, because an agent reads each line of it:

```
StoreTest      11,293 checks    2.8 s
BinderTest     failed           5.9 s
  a merge keeps both names: BinderTest.jl:212
    Expression: get_name(merged, thing) == "wrap"
     Evaluated: "warp" == "wrap"
MergeTest      over the limit of 60 s, in the test "a merge of two renames"
               MergeTest.jl:96, Merge.jl:41
2 of 3 files did not pass, 61 s
```

The exit code is 1 when a file did not pass.

## 4. The design

### The helper files

The functions that more than one test file uses move out of the test files. A test file then holds only tests and the functions that
it alone uses. Its first line names the helpers that it uses, and `load_helpers` in `Setup.jl` loads each one a single time.
Five new files in `test/` take the functions:

| File | What it holds | Comes from |
|---|---|---|
| `StoreUse.jl` | a store for a test, the run process, the check of a store: `with_store`, `compile_and_run_tests`, `find_code_faults`, `get_runtime_path` | `StoreTest`, `TestRunTest`, `CollectTest` |
| `ServerUse.jl` | a server for a test, its commands, and a program that runs: `with_server`, `send_command`, `with_run`, `wait_until` | `ServerTest`, `ProgramRunTest`, `CollectTest` |
| `RandomEdit.jl` | random changes of a text, of a definition and of a program: `mutate`, `make_random_definition`, `make_edit` | `MutationTest`, `CheckedProgramTest`, `ServerTest` |
| `LanguageText.jl` | the texts that use the whole language: `LANGUAGE_PROGRAM`, `C_PROGRAM`, `PIECES`, `PLACES` | `LanguageTest`, `LanguageServerTest`, `ReaderComparisonTest` |
| `SystemComparison.jl` | the random comparisons of the whole system: `compare_three_systems`, `compare_runs`, `compare_agents`, `compare_with_twin` | `ProofTest`, `ProgramRunTest`, `ManyAgentsTest`, `CollectTest` |

The comparisons of the compiler alone, such as `compare_questions` and `compare_readers`, have one user until step 3. That step moves them into a
file of their own, so a test of the server does not load what only a test of the compiler needs.

`get_runtime_path` builds the C program at its first use, so a process that does not need the C program does not build it.

### One file runs all processes

`test/Workers.jl` starts the processes of the three commands, so there is one place that can be wrong. It gets a list of jobs, and it
does this:

1. It builds the package in a process of its own. This time is not part of any limit, and no process is stopped while it builds.
2. It starts as many processes as there are cores that it can use, and at most 8. `Sys.EFFECTIVE_CPU_THREADS` gives the right number
   when the run is limited to some cores: with 2 cores it gave 2.
3. Each process is the leader of a group of its own. At the end of a job, the whole group ends, so no server of a test stays behind.
4. When a job passes its limit, it asks the process for the place where it runs, and ends the group 2 seconds later at most.
5. A process that ends with a signal, or uses more than 3,000 MB of memory, is a result like each other one. The other jobs go on.
6. The end of the command, also by `kill -9`, closes the input of each process. The process then ends its own group.

### The suite

`runtests.jl` has the list of the test files. The files that take the longest come first, because the last one then does not run
alone at the end. The list also says which files need the setting `copy limit=0`. A process runs one file and ends.

The normal limit is 60 s for a file. The slowest file took 16 s beside seven others.

### The random comparisons

`run-long-comparisons.jl` already does this for four comparisons: `proof`, `programs`, `agents` and `collect`. It gets the name
`run-comparisons.jl`, uses `Workers.jl`, and gets the comparisons that run on one core today:

| New kind | One round |
|---|---|
| `reader` | random texts: the reader and the parser of Julia accept the same ones, and give the same tree |
| `printer` | random programs: the printed text gives the same tree again |
| `language` | random programs of the whole language give the results of stock Julia |
| `questions` | random edits of a program and of the compiler: a kept answer is equal to a new one |
| `binder` | random edits: each name keeps its thing |
| `reports` | random faults in the compiler: the report names the changed function, or one that calls it |

Each round has a seed of its own, so a round with a difference can run again alone. The tests keep their small number of rounds, with
the same functions.

### The faults

A test is only worth something when it fails for a wrong program. `run-faults.jl` puts one fault after the other into the code, runs the
named test files, and lists each fault that no test found.

- **`random`** changes a word, a number or a line in a function of the compiler, with `make_fault`, which exists. The functions of
  the compiler are machine code that a process can exchange, so a fault needs no build of the package. A worker takes one fault
  after the other. A fault that ends the process, passes the limit or fills the memory counts as found, and a new worker goes on.
- **`listed`** takes its faults from a file: the path of a source, the old text and the new text. This is for the server in Julia and
  for the C program, which a process can not exchange. Each fault gets a copy of the project, and the copies run side by side. A
  fault in the server also needs a build of the package, which takes about 16 s today. The copies use a package cache of their
  own, because Julia keeps only a few builds of a package and would delete those of other agents.

Both forms first run the tests without a fault. If they do not pass, the command stops.

The answer has one line for each fault that was missed: its number, the function, and the old and the new line. The option
`--only 17,93` runs some faults again, after an agent wrote a test for them.

## 5. The steps

The work is in one worktree. Each step ends with a commit that also brings the documents up to date.

- [x] **Step 1: each test file runs alone** (2026-12-17, section 9). The five helper files, and the list of the files in `runtests.jl`.
      *Check:* each file passes in a process of its own. The whole suite has the same number of checks as before the step.
- [x] **Step 2: the test command** (2026-12-17, section 10). `Workers.jl`, and `runtests.jl` with files and options. The section about tests in `CLAUDE.md`
      names the command.
      *Check:* the number of checks is the one of step 1. A file that never ends, one that crashes and one that fills the memory each give
      a result that names the file, and no process stays behind. The suite passes 20 times in a row while other work
      uses all cores, because some tests measure a time.
- [ ] **Step 3: the random comparisons.** `run-comparisons.jl` with the ten kinds. The variables for the size go away.
      *Check:* the same seeds give the same counts with one process and with eight. With a fault in the system that it compares,
      each kind reports a difference.
- [ ] **Step 4: the faults.** `run-faults.jl` with both forms.
      *Check:* the same seeds find and miss the same faults with one worker and with eight. A test that is taken out makes a fault
      appear in the list. A list with one fault in the server and one in the C program works.

At the end, the measures of section 6 go into this plan.

## 6. The measures

The package is built before each measure, and 8 cores are free. Each number is the median of 5 runs.

| | Today | Limit |
|---|---|---|
| the whole suite | 96 s in one process (one run) | 35 s |
| `StoreTest` alone, from the command to its result | it does not run alone | 8 s |
| memory of the whole suite | 2.6 GB in one process | 7 GB |
| 40 rounds of `questions`, with 8 processes against one | one process | 5 times faster |
| the random faults, with 8 workers against one | one worker | 5 times faster |

If a limit does not hold, the work stops, and the report says why.

## 7. Not in this plan

- The build of the package after each change, about 16 s. It needs a change of its own: the machine code of the compiler can stay on disk
  until a file in `compiler/` changes.
- The memory that the machine allows for all runs together. That is a tool outside this project.
- `run-measures.jl`. It measures times, so it must run alone.

## 8. Risks

- **The tools have a short life.** After step 7 of [the compiler that compiles itself](the-compiler-compiles-itself.md), the server
  runs the tests of a compiler function. Then these tools serve the comparisons with Julia, the C program and the whole
  server. For this reason the plan stays small, and it makes no process that waits for the next edit.
- **Tests that measure a time** can fail when all cores work. Step 2 looks for them. Such a test waits for a result, and not for a time.
- **More processor time.** The suite needs about 1.7 times as much as in one process. On a full machine, `--processes 2` is better.
- **Less memory for others.** Eight processes used 5.5 GB. An agent that has less uses fewer processes.

## 9. What step 1 gave

Step 1 ran on 2026-12-17. Each of the 23 test files passes in a process of its own, with `julia --project test/runtests.jl <file>`. The
longest one needs 10.8 s and the shortest one 0.4 s, with 3 threads and the package already built. One after the other, all 23 need 131 s.
One process for all files needs 86 s.

**The number of checks is the same as before: 67,234.** Two tests had to change first. They made one check for each state that a program printed
before it took an edit, so a slow machine gave other numbers: 67,273 in one run and 67,277 in another. Now they make one check for all
these states. Without these two changes, each part of the suite has the number of checks that it had.

**What the files showed:**

- **`C_PROGRAM` had two meanings.** Two files defined it, and the order of the suite decided which one `QuestionTest` used. The one that three files know
  stays, and the C source of `LanguageTest` is `C_SOURCE` now.
- **`ReaderComparisonTest` changed a list of `MutationTest`.** Now it gives its own list to `mutate`.
- **The C program was built two times,** by two files. Now a process builds it one time.
- **Some files used names that another file imported.** Now each file imports what it uses.

**What changed in the plan** (proposals of the assistant):

- `find_result_types` is in `JuliaComparison.jl`, beside the function that gives the types of Julia, and `is_same` is in `NamedProgram.jl`. The files
  that use them need these helpers anyway.
- The comparisons of the compiler alone move in step 3, and not in step 1 (section 4).
- `runtests.jl` takes the names of files already now. It runs them in one process until step 2.
- A test file that is not in the list of `runtests.jl` is an error, so no file stays out of the suite.

**For step 2:** the memory is the open question. The eight largest processes have a sum of 10.2 GB, and `ExplanationTest` alone has 1.8 GB. Up to
0.3 GB of each process are pages that all processes share, because a process with nearly no work has this size. The limit of section 6 is 7 GB
for the whole suite. The first try had 5.5 GB with eight processes at the same time.

## 10. What step 2 gave

Step 2 ran on 2026-12-17. `test/runtests.jl` starts a process for each file, and `Pkg.test()` gives the same answer.

| | Before | Now | Limit |
|---|---|---|---|
| the whole suite, 8 cores | 86 s in one process | 21.0 s | 35 s |
| the whole suite, 3 cores | 86 s in one process | 45 s (one run) | |
| `StoreTest` alone, from the command to its result | it did not run alone | 3.7 s | 8 s |
| memory of the whole suite, 8 cores | 3.0 GB in one process | 5.2 to 6.6 GB | 7 GB |

The times without a remark are the median of 5 runs, while other work used a part of the machine.

**The check:** the 23 files of step 1 have 67,234 checks, as before. A new file, `WorkersTest.jl`, has 13 more. It gives the command seven files: one
passes, one fails, one never ends, one waits, one crashes, one fills the memory, and one ends its process with `exit(0)`. The answer names
each file with its fault, the test, and the line. Each of them started a process that does not end alone, and none of these stays. This also
holds after `kill -9` of the command.

**Under load:** the suite passed 20 times in a row with 8 processes on 8 cores, while 8 other processes used the same cores all the time. Each run
needed 37 to 47 s. So no test of Giulia had to change because of its time. Only a first form of `WorkersTest.jl` was wrong.

**What the work decided** (proposals of the assistant):

- **The place of a fault comes from Julia itself.** A signal makes it print the calls of each thread. A test that only waits is in no thread, so the command then
  asks the process for all its tasks. The answer shows only the lines that are not of Julia.
- **The answer shows the output of a file only when the file did not pass,** and at most 100 lines of it. The rest is in a file, and the answer has its path.
- **`--memory` is new,** and the tests have no `--seed` (section 3).
- **A path runs a file that is not a part of the tests,** with all helpers. The agents wrote many small scripts, and each one needed the same start.
- **The number of processes** is the smallest of 8, the cores that the command can use, and its free memory in GB. In a job with a limit of 4 GB it was 3.
