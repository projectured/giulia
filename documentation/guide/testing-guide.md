# The tests

> **Kind:** procedure · **For:** user, developer · **Status:** current · **Stands on:** [setup-guide.md](setup-guide.md), [system-anatomy.md](../design/system-anatomy.md)

This guide says which command to run after a change, how the test command works, and what each kind of test proves.

## Which command after which change

| You changed | Run |
| --- | --- |
| a function of `library/` | `julia --project test/runtests.jl LibraryFunctionTest`, and the comparison `library` of [comparison/](#the-comparison-with-stock-julia-by-commands) |
| one file of `compiler/`, `server/`, `src/` or `runtime/` | the test files of this part: `julia --project test/runtests.jl <Name>Test …` |
| the parser, the reader or the printer, for example for a new form of the language | `PrinterTest`, `ReaderProgramTest`, `RuleReaderTest`, `ReaderComparisonTest` and `RandomReaderTest`, and for the code of a text `ParseCodeTest`, `WrittenCodeTest` and `CodeWriterTest`. A new form also needs a case in `compiler/Printer.gl`, a case in `test/JuliaReader.jl`, which reads the same text with the parser of Julia, and texts in `test/LanguageText.jl`, with the same texts in `test/LanguageText.gl` |
| a test in Giulia, or a function that it reaches | `test/give-tests.sh <store> <branch>` ([The tests in Giulia](#the-tests-in-giulia)) |
| a document | `julia --project test/runtests.jl DocumentationTest` |
| a part of the compiler, the server or the run process, before a land | the comparison of the part, which GitHub runs when the land names it, such as `--compare proof,language`: a short [random comparison](#the-random-comparisons), or a kind of [comparison/](#the-comparison-with-stock-julia-by-commands) |
| a test | `test/run-faults.jl` with `random 20` for the code that the test must guard ([The faults](#the-faults)). The report of the next night has more faults |
| a task of `test/agent-tasks/`, or its program | `julia --project test/check-agent-tasks.jl <task>`, and then `test/run-agent-tasks.jl --agent solution <task>` ([The tasks for agents](#the-tasks-for-agents)) |
| the compiler, the server or the seed, before a land | `CloneTest`, `SeedTest` and `SeedBlocksTest`, and each other file of [the list of GitHub](#the-files-that-only-github-runs) whose part the branch changes |
| before each other land | nothing more here: GitHub runs all test files ([the land on GitHub](#the-land-on-github)) |

Run the smallest set of files that covers the change first.

## The test command

`julia --project test/runtests.jl` runs them all without [the files that only GitHub runs](#the-files-that-only-github-runs), and
`julia --project test/runtests.jl StoreTest BinderTest` runs two of the files. With `--part 1/1`, the command runs all files.
`Pkg.test()` runs the same file. The exit code is 1 when a file did not pass, and 2 when a name is no test file. The answer has one line for each
file that passed, and under it a line for each test that this machine can not run. For each other one, it has the tests that did not pass:

```
StoreTest            16,918 checks         3.2 s    0.9 %
MergeTest            failed                5.2 s    2.1 %
  a merge keeps both names: MergeTest.jl:96
    Expression: get_name(merged, thing) == "wrap"
     Evaluated: "warp" == "wrap"
BinderTest           over the limit of 180 s  181.1 s    9.6 %
  in the test: random edits keep the thing of each name
  at: Edit.jl:41, BinderTest.jl:489
2 of 3 files did not pass, 18,137 checks, 181.4 s
```

## How the test command works

[TestFiles.jl](../../test/TestFiles.jl) has the list of the files, and says which 15 get the setting `copy limit=0`. 12 of them say which
functions an edit compiles, so they hold only when no function is copied into another. `RunCodeBuildTest` and `NewValueTest` compile most of the compiler as a program under
test, `RunCodeProgramTest` checks it with the same setting, and without copies this costs fewer instructions. The command gives the files the setting in the variable
`GIULIA_SETTINGS`. [runtests.jl](../../test/runtests.jl) gives each file a
process of its own. At most 8 run at the same time, and fewer with fewer cores or with less than 2 GB of free memory for each one. In a job with a memory limit, the free memory is that of the job. A file has limits:
[429 G instructions](#the-limit-of-a-test-file), 180 s and 3,500 MB. `CloneTest` can use 490 G instructions, because it compiles the whole server and grows with it. `KeptAnswerTest` and `KeptBoundTest` can use 5,000 MB, and `QuestionTest` and `SelfCompileTest` 4,500 MB, because they hold the program of the whole compiler, which grows with the compiler. The options `--processes`, `--limit` and `--memory` change the number of processes, the time and the memory. A program of the compiler lies in a region
that gives back no single value, so the check of a program with the library leaves about 1.2 GB there, where 16 MB are alive. `compile_program` of [LanguageRun.jl](../../test/LanguageRun.jl) therefore moves
a program with more than 256 MB into a region of its own before its functions get their code. The memory of a process is `Pss_Anon` of
`/proc/<pid>/smaps_rollup`. A page that many processes share counts in each one only for its part, so a fork that only reads the memory of its parent
adds little. A process that still uses the memory of its parent, because its own program did not start yet, adds nothing. The runner reads this file only for the processes of the test files, because one read takes about 0.4 ms. [Workers.jl](../../test/Workers.jl) starts the processes. When one reaches
its limit, the answer says which test ran and in which lines. When the memory of the machine is
full, the system ends a process with the signal 9, or a program that guards the memory, such as `earlyoom`, ends it with the signal 15. Such a file runs again when there is room, at most two more times, and
the answer has a line for each try before: `the file ran again, because the try 1 ended with the signal 15, as a program that guards the memory does`. Each process has a group of its own for the processes that it starts, such as a server. This group ends
with the file, and also when someone stops the command. A path in place of a name runs a file that is not a part of the tests, with all
the helpers.

Each process also has a folder of its own for temporary files, `/var/tmp/giulia-<namespace>-<number>-<start>-…`, with the namespace, the number and the start time of the command as the system gives them. The process gets it as `TMPDIR`, so
`mktempdir()` and `tempname()` of a test make their files there. The command removes the folder after the end of the process, also when it stopped the process. When a signal ended the command itself, the next run of any
test or comparison removes the folder. A run in a sandbox or a container with processes of its own removes only the folders of its own namespace, because it does not see whether the others are in use. So only two things of the tests and the comparisons can stay in `/tmp`: the texts that a run writes for a person, whose paths it prints, and the folder with the sockets of `InstanceRequest.jl`, when a signal ended
its process ([decision 313](../design/architecture-decisions.md#313-a-test-process-gets-a-folder-on-the-disk-and-its-parent-removes-it)).

The runner switches off the report that the system writes of a crash. On GitHub, a program reads all the memory of the process for it, and the end of the process waits.

The command builds the server in a process of its own before the files, when one of them uses it. The build needs up to 3 GB, so a file that made it could reach its
memory limit. The command finds these files by the names in `load_helpers`: each one loads `NewServerUse`, also through another helper.

### The prepared store

`TestProgramTest`, `ReaderProgramTest` and the seven files of `SERVER_TEST_PARTS`, such as `ServerProgramTest`, run programs that hold the compiler or the server. A new store checks and compiles all of it, which costs more than the tests of one file. So the command makes one
store before the files, in a process of its own ([prepare-store.jl](../../test/prepare-store.jl)), and each of these files starts with a copy ([PreparedStore.jl](../../test/PreparedStore.jl)):

- The store has the branch `server` with all files of `server/groups`. It also has the helpers of `test/server-groups` and the first file with tests there, whose run makes the machine code of the server.
- Each program of tests is a branch that starts with `server`. The program of the compiler takes the place of the server in one edit, and the functions that both have keep their machine code.
- The store stays in `build/store`. Its key has the texts of these files, the run process, LLVM, the processor, the settings and the server of the build. So only the first run after a change of one of them makes the store again. A build keeps the numbers of the functions of the build before it, so a build of another commit in between also makes the store again.
- The line `the store with the server: 1.4 s, made with 562 G instructions, 80 % of the limit` shows what the store cost when it was made. The limit is 700 G (`STORE_INSTRUCTION_LIMIT`), and a run with a store over it does not pass.
- With `--part`, all these files are in one part, because each machine makes a store of its own. This part gets half as many of the other files as each other part. GitHub knows the seconds of each file, and
  divides these files between [two jobs](#the-land-on-github). Three other files stand between two files with the store, because each server runs its tests in as many processes as the machine has processors.
- An error in the program of the server makes `ServerProgramTest` fail. The next run then makes the store again, because a busy machine can also give an error.

A new test file that needs the whole server or compiler as a program loads `PreparedStore` and calls `test_programs_after_server`.

**A second store has a program after the merge of the compiler** ([PreparedMerge.jl](../../test/PreparedMerge.jl)), for `RunCodeBuildTest` and `NewValueTest`. It stays in `build/merge-store`, and the run shows it as `the store with the merge: 15.4 s, made with 126 G instructions`.
It has no limit of its own, because `RunCodeProgramTest` makes the same merge as a person does, and the limit of this file holds for it. Its key has all that the merge reads: the seed of the server, the files beside the program `giulia`
that `parser/groups` and `parser/compiler-groups` name, the settings and the text of the program. Both stores use [KeptStore.jl](../../test/KeptStore.jl).

## The limit of a test file

An agent runs the files that its change reaches, and waits for the longest one. So each file has a limit of 429 G instructions in user mode, and `CloneTest` has 490 G. A file near its limit needs about 40 s when it runs alone. The limit
counts instructions, because their count does not change with the work of other processes on the machine, and the clock does. `INSTRUCTION_LIMIT` and `INSTRUCTIONS_OF_FILES` in
[TestFiles.jl](../../test/TestFiles.jl) have the numbers.

All files together have no limit, because nobody waits for their sum: GitHub runs all files before a land, in [jobs at the same time](#the-land-on-github).
[Decision 211](../design/architecture-decisions.md#211-a-test-file-has-a-limit-and-the-sum-of-all-files-has-none) says why.

The runner counts the instructions of a file with each thread and process that the file starts, such as a server. The first process of each
job is a shell that stops itself. While it is stopped, the runner opens a counter of `perf_event_open` on it, and then lets it go on into the
command of the file. The line of each file ends with its share of the limit, and the last line has the instructions of all files of the run:

```
LanguageTest           330 checks        34.8 s   55 % of the limit
CloneTest           over the limit of 490 G instructions  43.0 s  104 % of the limit
1 of 2 files did not pass, 339 checks, 41.9 s, 738 G instructions
```

The first run of new code costs up to 17 points of the limit more, because Julia compiles this code and keeps it for later runs in `build/machine-code`. For example, `TupleTypeTest` needed 373 G in its first run and 298 G in each later one.
So the command runs a file that is over its limit one more time, and the second run counts. A source file of the package that changes during a run costs much more: the next test process builds the package, and one build needs 624 G
instructions. So when a file is still over its limit, run it again without an edit beside it.

On a branch that changes the compiler, `CloneTest` can be over its limit until the branch has [a new seed](build-guide.md#a-new-seed): the server of the old seed makes a server with another compiler, and this one makes the code of all functions
again. On 2026-12-31 one such branch needed 555 G instructions with the old seed and 475 G with a new one.

**The merge of the compiler into a program and the build of this program are in two files.** `RunCodeProgramTest` has the merge and `RunCodeBuildTest` the build, which starts with a copy of [the second store](#the-prepared-store). On 2027-01-01
they needed 30 % and 64 % of the limit, and one file with both needed 90 %. Both parts grow with the compiler: on 2026-12-31 the merge needed 138 G for the check of the compiler with its new names, and the build 229 G for the machine code of its 6,600 functions.
`NewValueTest` gives its own program to a copy of the same store, so it has no merge either. A build with `--safety 0` is not cheaper.

When a file comes near its limit, make its tests cheaper, move random rounds to the [random comparison](#the-random-comparisons) of the part, or divide the file. Only the owner
changes a limit, in a commit of its own.

When a file of the run needs the server, the run builds it one time before the test files, and each file uses this build. The first line of the output has the time and the
cost of the build. The first build in a folder costs much more than a later one, so the build belongs to no file and is not in the last line.

A second command can build the server in the same folder during a run, such as a comparison or a run of chosen files, because a build keeps each file of
`build/seed` whose bytes stay the same. Do not change the source during a run: a build then replaces these files, and the check in
[HolderTest.jl](../../test/HolderTest.jl) that a holder has the same open files before and after a fault can fail. To change the source at the same time, use
another worktree.

### The files that only GitHub runs

Twenty-one files cost much, and most of them test a part that few branches change. A run without a name leaves them to GitHub, and says so in its last line. The same holds
for the files of the folder `test/adversarial`, whose cases are many and small.
GitHub runs all files at each land, so no check is lost. `FILES_ONLY_ON_GITHUB` in [TestFiles.jl](../../test/TestFiles.jl) names them, and only the owner adds a file there. A new file in
`test/adversarial` needs no change of this list.

| File | What it checks | Run it here by its name before a land |
|---|---|---|
| `CloneTest` | the seed in git starts a clone of this commit | when the branch changes the compiler, the server or the seed. Run `SeedTest` and `SeedBlocksTest` too. |
| `TestProgramTest`, `ReaderProgramTest` | [the tests of the compiler in Giulia](#the-tests-in-giulia) | when the branch changes the compiler or one of these tests |
| `LanguageProgramTest` | [the tests of the language and of a full stack in Giulia](#the-tests-in-giulia) | when the branch changes the machine code of a form of the language, the run process, or one of these tests |
| `BuildTest` | an executable gives the output and the end of the same call in a test, and a build with kept code gives the same bytes | when the branch changes `server/Build.gl`, `server/ExecutableSlots.gl`, `runtime/Executable.c`, `runtime/ExecutableMain.c`, `runtime/ExecutableBytes.S` or `runtime/compile.sh`. Such branches come often. |
| `ProfileTest` | the answers of `giulia profile`, and the list of the calls that wait after each instruction | when the branch changes `server/Profile.gl`, `runtime/ProfileRun.c` or `runtime/Samples.c`, or how the machine code uses the stack |
| `LiveProfileTest` | the answers of `giulia profile --live`: ten functions that each keep one kind of value too long, and an instance | when the branch changes `runtime/LiveValue.h`, `runtime/OldValue.h` or `server/LiveProfile.gl`, or how a search finds the values |
| `KeptAnswerTest`, `KeptBoundTest` | each kept answer and each record is equal to a new one, after random edits. The second file has the ends of a run, the sets, the code and the bounds of a call. `KeptCycleTest` has the cycles of calls, and each run has it | when the branch changes an answer that is kept |
| `ProofTest` | the server, a server with an empty store and stock Julia give the same outcome of each test, after random edits | when the branch changes what the store keeps. The land then names the comparison `proof` too. |
| `CollectTest` | what `collect` deletes and what stays, that a store that deletes gives the answers of a store that keeps all, and that a live instance takes new code after a `collect` | when the branch changes `server/Collect.gl`, or adds a table or a file to the store |
| `ManyAgentsTest` | agents at the same time lose no edit, and get the answers that each one gets alone | when the branch changes the holders, the locks or the queue of the requests |
| `InstanceComparisonTest` | random requests with edits, crashes and kills leave the values from before or from after each request | when the branch changes the start of an instance or its requests |
| `ReaderComparisonTest` | the reader accepts and refuses the same texts as the parser of Julia. `RandomReaderTest` does this for random texts, here and at GitHub | when the branch changes the reader |
| `CheckedProgramTest` | the kept answers about a program are those of a new program, after random edits, also when definitions wait for each other | when the branch changes how a question finds its answer again |
| `FaultsTest` | the command `run-faults.jl` finds random faults, and says which ones it missed | when the branch changes `test/run-faults.jl` or the parts that it names |
| `ServerEditProgramTest` | the tests of the server about the answer to an edit, declarations, facts, levels, the uses of fields and computed constants | when the branch changes this part of `server/` or one of these tests |
| `ServerGitProgramTest` | those about own comparisons, explanations, the end of a request, git and the rules of a branch | the same |
| `ServerSaveProgramTest` | those about `save` and `load`, many agents, the run of a program, `collect`, and the input and the output of a test | the same |
| `ServerStoreProgramTest` | those about profiles, questions, the rows and the form of the store, the values of an answer, faults and holders | the same |
| `ServerInstanceProgramTest` | those about instances, the file of a build, the names that an answer shows, and own operations | the same |
| `ServerExecutableProgramTest` | those about the errors of operations, the forms of a call, and executables | the same |
| the files of [test/adversarial](../../test/adversarial/README.md) | programs, edits and requests that showed a fault, or that could show one | when the branch changes what the first comment of a file names |

A session that changes `server/` names the file for its part, for example `julia --project test/runtests.jl ServerGitProgramTest` after a change of `server/GitBranch.gl`. `ServerProgramTest`, with the first part of these tests, runs without a name.

Without this run, a fault costs more: a red branch leaves the queue of the lands, and all branches behind it start again.

### The check of each day

GitHub can not count instructions, so a land does not check the limit of a file. One job each day does it for `main`: `test/check-test-files.sh <folder>`, in a job with 4 cores and 14 GB, because three files at the same time can use 13 GB
by their limits: `KeptAnswerTest`, `QuestionTest` and one other. The order of the files keeps `KeptBoundTest` away from `KeptAnswerTest`. It runs all test files one time, in 3 processes, and its job has a limit of 60 minutes. A file over its limit runs one more time, because the first run of new code also pays for the work of Julia to compile it.
[check-test-files.sh](../../test/check-test-files.sh) keeps the counts of each check in `counts.tsv` in this folder. When a file did not pass, it writes a finding:

- the files that grew and the lands since the last check
- the sum of all files, which has no limit. A jump of the sum shows a file that costs much more after one land.
- each comparison that makes fewer rounds before a land than at the last finding, because the check before a land is then weaker

**The session whose land made the file too expensive makes room,** in a commit of its own, before the next branch with more tests in this file lands. The check stops no land.

A count holds for one processor and one version of Julia and of LLVM, so a change of one of them measures the limits again. A machine that can
not count says so, and no file has a limit of instructions there.

A test that waits for another process or for an agent waits for an event, such as a file or a folder, and never with a loop that computes. Such a
loop uses the limit of the file, and the load of the machine decides if it is long enough.

Two kinds of work make a test expensive for no reason:

- **A run that reaches its time limit** uses all of this time, and one second of it is 4 to 5 % of the limit of a file. So a loop without an end gets the shortest limit that the test can give,
  such as 0.1 s, and one such run checks all that it can show.
- **A second compilation of the same program.** `find_differences` in [LanguageRun.jl](../../test/LanguageRun.jl) also takes a compiled program. Values that change from one request to the next go
  into a variable, so that all requests have one text.

A test file has no check of a time, because the load of the machine decides it. A time is a row of
[run-measures.jl](../../test/run-measures.jl).

## The land on GitHub

Many sessions change Giulia at the same time, and the tests of each land would wait for free cores of one machine. So GitHub tests each land, and `main` moves only to a
commit that GitHub tested. After the owner approved the land of a branch, run this in the checkout of `main`:

```
.github/land.sh facts --compare conditions,language
```

1. The command merges the branch with `main`, or with the last branch that waits, and pushes the merge as a temporary branch `queue/<number>-facts`. It needs no checkout
   of the branch.
2. GitHub runs all test files, and the comparisons that `--compare` names: [random comparisons](#the-random-comparisons) and kinds of
   [comparison/](#the-comparison-with-stock-julia-by-commands), in one list. For a branch that changes only documents, it runs only their check.
   With a name that is no comparison, such as `all`, the command ends before it pushes, and prints all names.
3. When a job does not pass, the run goes to its end. Then the command ends, and prints the failures and a line `repeat:` with the command for each red work. So correct all faults, and start the command again. The next run does
   only the works that [did not pass or that changed](#the-works-that-run-again). When the fault is one of the machine at GitHub, such as a download that ended, start the command again.
4. When all are green, `main` moves to exactly this commit, and the checkout of `main` follows.

| Exit code | What it means | What you do |
|---|---|---|
| 0 | the branch is on `main` | remove its worktree and the branch |
| 1 | a test did not pass, and the command printed it | correct the branch, and start again |
| 2 | the branch has a conflict with `main`, it is there already, or it has commits of another branch that left the queue | do what the message says, for example merge `main` into the branch by hand, and start again |
| 3 | GitHub gave no result | look at the state of GitHub, and start again |

- **A red branch leaves the queue,** and the branches behind it enter again without it. So they need the time of two runs. The command also stops the run of
  an entry that left the queue. GitHub refuses this for a login that can only read, so the command takes the login of the owner of the repository when `gh` has it on this computer, only for this stop.
  Without it, the command says that GitHub refused. Then the jobs that work go on to their end, and each later job ends at its first step.
- **An entry can be red before the entry in front of it has a result.** The command then ends too, and names the entry in front. When that one does not pass either, the fault can be there: start your command again.
- **A branch that has commits of a red branch does not enter again by itself.** It would bring the fault to `main`, tested only with its own comparisons. The command stops and names the red branch and
  the commits. Merge the repair into your branch, and start the command again. The command also stops when the other branch left without a result and is not back in the queue. Commits that are on `main`, or in an
  entry in front of yours, or in a green entry stop nothing.
- **A job can stop without an answer,** for example when its processes fill the memory of the machine on GitHub. The entries behind it wait too. When a job works longer than
  its limit of 30 minutes, stop your command, remove your entry with `git push origin :queue/<number>-facts`, and start the command again. When the same kind of
  comparison stops two times, look for the cause before the next start.
- **No kind with an open fault on `main` is in `--compare`,** because its result would be red without a fault of the branch.
- **GitHub refuses each other push to `main`,** also from the owner. So nobody commits on `main` or merges a branch there by hand.
- **A branch with a new seed** gets the merge with `main` first, and then its seed. Such branches land one after the other.
- **The exact measures stay on this machine** ([before a land](#before-a-land)).

### The tests at GitHub before the land

A branch can get the run of an entry before the owner approves its land, for example to find its faults early. Run this in the checkout of `main`:

```
.github/test-branch.sh facts --compare conditions,language
```

- **Nothing lands.** [test-branch.sh](../../.github/test-branch.sh) pushes the merge of the branch with `main` as `queue/test-facts`. The land command takes only the names with a number, such as `queue/5986-facts`. Never push a branch `queue/<number>-<name>`
  by hand: when its run is green, the next land command moves `main` to it.
- **One such branch is there at a time,** because its run uses the machines of the lands. The command refuses a second one.
- **The command does not wait for the result.** Look at it with `gh run list --branch queue/test-facts`. When the run ended, or when you do not need it, remove the branch with `git push origin :queue/test-facts`. Without the branch, each job that did not start ends at its first step.
- **The land takes the results of this run** when its merge has the same files, also when other documents are on `main` in the meantime. Then it needs about 2 minutes. The land still needs its own run, because `main` moves
  only to a commit that is in the queue.

## The run on GitHub

A fault that only another machine shows would reach a user, such as a library that only one machine has. So GitHub runs the tests on a clean
machine, with the newest official build of Julia 1.14 and only the needs that the [setup guide](setup-guide.md) names. The workflow is
[tests.yml](../../.github/workflows/tests.yml). Its first job checks the documents and decides which tests the commit needs. The job `build` makes the package and
the server one time ([prepare-build.jl](../../test/prepare-build.jl)), and the other jobs take them. The jobs with the tests are in three groups:

| Group | What it has | When it starts |
| --- | --- | --- |
| `early` | the kinds of [comparison/](#the-comparison-with-stock-julia-by-commands), which do not use the build | beside the job `build` |
| `first` | the test files, because most faults are there | after the job `build` |
| `second` | the random comparisons | after the jobs of `first`, also when one of these is red, but then only with a green build |

When an entry has at most 18 jobs, the random comparisons are in the group `first` too, and nothing waits. A red work does not end the other works of its job, and a red job does not end
another job. So one run shows all red works. The summary of the job `green` lists them, each one with the command that runs it on your machine.

**A job has at most 10 minutes of tests.** [share-work.jl](../../.github/share-work.jl) shares the test files and the comparisons between the jobs. The name of a job says what it runs: `test-files:2/10` is the
second of ten parts of the test files, and `proof:1/2 closures` is the first half of the rounds of `proof` and all of `closures`.

- **The seconds of each work come from the last runs.** Each run keeps them with its green works in the artifact `results`, and the median of the last five counts. So nobody corrects a table, and a new work counts 100 s until its first green run.
  When GitHub gives no results, for example because it does not answer, the older seconds in [times.tsv](../../.github/times.tsv) count.
- **The parts of the test files need about the same seconds.** The longest file goes first, each one to the part with the least seconds. The files with [the prepared store](#the-prepared-store) are in two parts, because the store costs each machine about a minute. The files that can use more than 3,500 MB go first, so each of them is in a part of its own.
- **A job has about 5 minutes of tests, and an entry has at most 18 jobs at a time.** GitHub gives the account 20 machines, and other entries and other repositories use some of them. An entry with more work gets 36 jobs, which fill two rounds. GitHub starts jobs in an order of its own, so only the groups put the test files first.
  An entry never has more than 36 jobs. The page of the run has a warning when the tests need more than 10 minutes for each of them. Then the session whose land added the most makes its comparison cheaper.
- Of the kinds of [comparison/](#the-comparison-with-stock-julia-by-commands), only `library` has parts, because almost all of its time goes to its rounds. Each other kind is one work, so it can need more than 10 minutes alone.
  The page of the run names the longest job.
- GitHub ends a job after 30 minutes, because one machine can be two times slower than another one.
- **The packages of the system come from the cache of GitHub.** Each job with tests needs LLVM, SQLite, SDL2 and `bubblewrap` ([install-libraries.sh](../../.github/install-libraries.sh)). The first job of a run fills the cache when it has no packages for
  this version of the machine. When the cache is empty or its packages do not fit, a job downloads them from Ubuntu.

| It starts | What it runs |
| --- | --- |
| for each push to `main`, and for each pull request | the check of the documents, and all test files |
| the same, when only plans and documents changed after a green commit | the check of the documents |
| for a push to `main` of a commit that has a green run | the check of the documents |
| for each push to a branch `queue/<number>-<name>` or `queue/test-<name>` | the same as for `main`, and the short comparisons that a line of the message names, such as `Comparisons: proof merges`. |
| by hand, with `gh workflow run tests.yml` | the check of the documents, and all test files, also those that were green |

So a green commit always means that its code passed all tests, in this run or in an earlier one with the same files.
The last job of each run has the name `green`, and it passes when all others passed. GitHub refuses a push to `main` when its newest commit does not have this check.
So each change lands with [land.sh](../../.github/land.sh), also one that changes only documents.

When a run is red, read its summary on the page that `gh run view <number> --web` opens. It has the output of the test command, with each test that did not pass.
`gh run view <number> --log-failed` prints the log. A test that fails by chance is a fault of `main`: correct it before more work lands, also when it passes on your machine.

### The works that run again

A work is one test file, or one kind of the comparisons with all its seeds. A work that was green does not run again while the files that it uses stay the same.
[choose-works.jl](../../.github/choose-works.jl) computes a key for each work, the hash of these files, and each run keeps its green works with their keys in the artifact `results`, also a red run.
The next run looks into the last 20 of them. The first job of a run has the list of the works that it takes from earlier runs, with the number of each run.

| What changed | What runs |
| --- | --- |
| a file of Giulia, such as in `compiler/`, `server/`, `library/` or `runtime/`, or [tests.yml](../../.github/workflows/tests.yml) | all works |
| a file in `test/` | the works that use it. A work uses the files that its file names, and the files that these name |
| a file in `comparison/` | the comparisons by commands, and the test files that name it |
| [run-comparisons.jl](../../test/run-comparisons.jl) | the random comparisons, `WorkersTest` and `LandTest` |
| only plans and documents | nothing |
| nothing, after a red run | the works that were red, and those that did not come to their end |

- **A name is a word of the text outside of the comments:** `"StoreUse"`, `StoreUse.jl` or `test/groups`. So write the name of a helper file as a whole word, and do not put it together from parts. Else a change of this file does not
  start your test.
- **A file in `test/` that no work names starts all works.** The same holds for a helper file that all test files load, such as [Setup.jl](../../test/Setup.jl).
- **Without an answer of GitHub, all works run.** A result also counts only when its run belongs to this repository.

## The run of each night

Many rounds of random work find rare faults, and nobody must wait for them. So GitHub does this work each night. The workflow is
[night.yml](../../.github/workflows/night.yml). It has a job for each [random comparison](#the-random-comparisons), with the count of a
night, a second job with other seeds for `store` and `forms`, which find the most faults in an hour, a job with three processes for 40 minutes for each kind of
[the comparison with stock Julia by commands](#the-comparison-with-stock-julia-by-commands), one for [the faults](#the-faults), with a report for each part of the compiler, one for `CloneTest`, `RunCodeProgramTest` and `RunCodeBuildTest` with a frequent search for free memory in the server, and one for [the tests of Julia](#the-tests-of-julia-in-each-night). The first seed of a night is its date
and four digits, such as `202612230000`, so each night does new work.

- **A timer on the machine of the owner starts the run at 02:17,** so that it ends before the lands of the morning. The timer calls
  [start-night.sh](../../.github/start-night.sh). GitHub also starts the run by itself, but often about six hours late. This is the reserve for a night in which the
  machine is off: when the day has a run, the second one ends after its first job.
- **The night leaves machines to a land.** It takes 12 machines when it is alone, and 4 while a land or the tests of a branch run. Each part of the night looks at its start. When a
  land runs and four jobs of the night started before it, the part gives its machine back. A last list makes these parts when the others ended. It waits until no land runs, at most two hours, and
  then it runs 12 of them at the same time, or 4 when a land still runs. They do not look again. A part that runs already goes to its end, so a land can wait for a machine for up to an hour. GitHub shows a part that gave its machine back as green, because it has no state
  for it. So the job `one result for each part` is red when a part has no result or two. [share-night.sh](../../.github/share-night.sh) makes each of these decisions.
- **A comparison ends itself after 45 minutes,** and says how many of its rounds it made. The rounds that ran then do not count. It passes when no round found a difference
  and it made at least the rounds of its short comparison. So a kind that needs more time for all its rounds opens no issue, and a kind that nearly stopped does.
  The report of the faults ends itself in the same way, and says for each part of the compiler how many faults have no result. Another part comes first in each night, so
  the last one, which has the least time, is another one too. The job passes when at least one fault has a result.
- **A job that finds a difference opens an issue** with the label `night`. The issue has the seeds, the command that repeats the first one, and the commits after
  the last night in which all jobs of the kind passed. While the issue is open, the next night adds a comment to it.
  [report-night-fault.sh](../../.github/report-night-fault.sh) writes the issue.
- **An open issue of the night is a fault of `main`.** The owner gives it to a session. The session repeats the round on its machine, corrects the fault,
  adds a test that shows it, and closes the issue.
- **A fault in the compiler that no test found is no issue.** It is in the summary of the job `faults`, because some faults change nothing that a program can see.
- **A round whose cause a plan names already is not red** ([below](#a-difference-with-a-known-cause)). So a red job shows something new.

`gh workflow run night.yml -f kind=proof -f count=20 -f seed=1000` starts one job by hand. Each of the three values can be left out, and `--ref <branch>` runs the
code of a branch that is on GitHub.

### The tests of Julia in each night

The job `julia-tests` measures how much of the language of Julia Giulia has ([the kind `julia-tests`](#the-comparison-with-stock-julia-by-commands)). It has no seed, so each night runs the same checks. The report is
the summary of the job. Read it from the top:

1. **The share:** how many of the checks that count pass. A low number is no fault.
2. **Since the night before:** how many more or fewer checks pass, each check that passed in the night before and does not pass now, and each one that passed in an earlier night, with the first
   night in which it did not pass.
3. **The faults of the server.** The server stopped its work at such a check, and gave no answer about the program. Each one is a fault of Giulia.
4. **The differences without a known cause.** Each one is a fault of Giulia, or it needs a line in `KNOWN_DIFFERENCES`.
5. **The files, and the reasons for a refused check** with the plan that brings the feature.

- **The job is red for four reasons,** and then it opens an issue as each other job: a check stops the server with a fault; a check gives another result than in Julia and has no known cause; Giulia refuses a check that passed in the night
  before; or a check that passed there has no row now, with the same version of Julia. A refused check makes one night red. After that it is only in the list, until it passes again.
- **A change can take a check away on purpose.** Then close the issue with the reason. When the check is about the implementation of Julia, add it to `IMPLEMENTATION_CHECKS`.
- **The night before** is the last night run on `main` that has a record, up to 30 days back. [find-julia-tests.sh](../../.github/find-julia-tests.sh) gets it. Without one, the report has no comparison, and this is no
  fault. A run by hand and a run of another branch compare with it too, but they keep no record. `gh workflow run night.yml -f kind=julia-tests` starts only this job.
- **On your machine,** `--before <folder>` compares with the record in a folder, such as the one that `gh run download <run> --name julia-tests --dir <folder>` gives.

### A difference with a known cause

A fault of Giulia that waits for its repair can show in many rounds each night. The file [known-differences.tsv](../../test/known-differences.tsv) has a line for each such cause: its name, the
number of the fault in the plans, the kinds of comparison that show it, the day of the line, a regular expression, and two short outputs: one of this cause, and a similar one of another cause.

- **What the runner does:** the expressions of a kind must find as many places in the output of a round as the round has differences. Then the round is not red, and the output has the line
  `known cause <name>: <kind>, seed <seed>`. When one difference more has no place, the round is red. So a known difference does not hide a new one in the same round. This is so for the
  random comparisons and for the comparison with stock Julia, at night, before a land and on your machine. The code is in [KnownDifferences.jl](../../test/KnownDifferences.jl).
- **When to add a line:** the cause is proved, a plan has its number, and its message can not come from another fault. A message such as "the program is another one after the load" can have
  many causes. It gets no line, and its rounds stay red. Let the expression say as much as possible: `^the answer has (.*) \d+\nand not \1 \d+$` fits only when nothing but the number differs.
- **What shows that a line hides nothing else:** its last two columns. `LandTest` checks that the expression finds the first output one time, and that the second one stays red. So take a second
  output that is as near as possible: the same message with one more difference, or for a definition of another kind.
- **When to take a line away:** in the commit that repairs the fault. Then the comparisons of the land show that the repair works, and the fault is red when it comes back.
- **What the night says:** its last job, `the known causes`, has a table with the rounds of each line. When no round of 30 days needed a line, the table says that the line must go away.
  Each job of a comparison gives its lines `known cause …` to the last job as a file, and [report-known-causes.sh](../../.github/report-known-causes.sh) counts them. The table of a night
  before comes from the log of its last job.
- **A fault of PCRE2 that one version of Julia has:** PCRE2 10.50 finds no line start directly behind a line end when a search starts there, the flag `m` is on and the line ends are those of
  `(*ANY)` or `(*ANYCRLF)`. Its [issue 1209](https://github.com/PCRE2Project/pcre2/issues/1209) has the fault, and Giulia has the results of the other versions. `patterns` gives a difference the cause
  `line-start-of-pcre2-10.50` only when the Julia of the run has PCRE2 10.50 and gives the answer of Giulia for the same pattern with its line starts in another form. So another place, another group or
  another version stays red. The line goes away together with `find_pattern_cause` of [PatternComparison.jl](../../test/PatternComparison.jl) when the Julia of the jobs at GitHub has another version of PCRE2.
- **A difference that only an older Julia shows:** a Julia before 1.14.0-rc1 adds the error of the product to `x ^ n` when only the run knows that `n` is 2. So `numbers` can show another last digit there for a
  result near the smallest numbers, for example with the seed 202612270984. Giulia has the value of the newer Julia, which GitHub uses.

## The helper files

A test file starts with the names of the helper files that it uses, for example
`load_helpers("Example", "StoreUse")`, and a process loads each helper one time. A helper can use other helpers, and no file uses a test file.

| Helper file | What it holds |
|---|---|
| `Setup.jl` | what each process loads first: the packages and `load_helpers`. It sets `GIULIA_CHECK_MEMORY=1`, `GIULIA_SEARCH_EACH=100` and `GIULIA_MOVE_ALL=1` for each run process ([memory.md](../package/runtime/memory.md#the-settings-of-the-tests)). |
| `ArenaUse.jl` | puts an arena around each method of a program, for a run of the tests with `GIULIA_TEST_ARENAS` ([below](#the-variables-of-the-tests)) |
| `Example.jl`, `LanguageText.jl`, `LanguageProgram.gl`, `Descriptions.gl` | the texts of programs, and pieces of text for each place of a definition |
| `Reading.gl` | the helpers of the tests of the reader in Giulia: each one reads a text with the reader of the compiler ([below](#the-tests-in-giulia)) |
| `Serving.gl`, `ProgramRun.gl` | the helpers of the tests of the server and of programs in Giulia: a server in the test or as a process of its own, its requests, and the parts of an answer ([below](#a-test-of-the-server-in-giulia)); and the endings of the tests of a program |
| `Printing.gl`, `LanguageText.gl` | the helpers of the tests of the printer in Giulia: the print of a text, the check that a printed text reads as the same definitions, the lines that are too long; and copies of the texts of `LanguageText.jl`, which `PrinterTest.jl` compares |
| `LanguageCase.gl` | the helpers of the tests of the language in Giulia: each one compares what a function gives, or the name of its exception, with what stock Julia gave |
| `LanguagePrograms.gl`, `NumberProgram.gl`, `FullStackProgram.gl` | the programs of the tests of the language in Giulia. The tests have the results that stock Julia gave, and the kind `language` of [comparison/](#the-comparison-with-stock-julia-by-commands) asks stock Julia again. |
| `Explaining.gl`, `GitUse.gl`, `StoreUse.gl`, `ProcessUse.gl` | more helpers of the tests of the server in Giulia: the first difference in a report of `explain`; a repository, another writer and a `git` with faults; the blocks of the code file; an edit that runs in a process of its own, and what the system says about a process ([below](#a-test-of-the-server-in-giulia)) |
| `Checking.gl` | the helpers of the tests of the checker in Giulia: the check of each definition of a program and of each slot without a definition that it needs, as `check_program` of `src/Questions.jl` makes it, and the comparison with expected errors, types, messages and called slots |
| `Editing.gl` | the helpers of the tests that edit a program in the memory in Giulia: a text for some definitions or for the whole program, and why the edit is refused |
| `WindowProgram.gl` | a program that draws into a window of SDL2. Its function `show_window` opens the window on the screen. |
| `AddressState.jl`, `OpenValueProgram.jl` | programs for the tests of both servers: a state with a symbol and addresses of C, tests that use the memory of C, and edits of values of open types and of addresses for a report |
| `OutputProgram.jl` | a program whose tests write to the standard output and read the standard input |
| `NamedProgram.jl` | a program with the names that an agent sees, and a command to a server in this process |
| `StoreUse.jl` | a store for a test, the run process, a new file in the place of a program that ran, and the check of the code file |
| `ServerUse.jl` | a server for a test, its commands, and a program that runs |
| `TestPrograms.jl` | the programs of the tests in Giulia: the files of each one, and the run of its tests in a server |
| `OwnMethodForms.jl` | the forms of a program that reach an own method through a method of the language, and the comparison of each one with stock Julia after each edit of the own method |
| `NewServerUse.jl` | the server in the language for a test: its build, and its start with a seed and with settings of the compiler, and the rows of its store |
| `CaseServer.jl`, `CaseComparison.jl` | one server for many small cases of a file, where each case has the branches of its commands for itself, and the comparison of a case with stock Julia |
| `ParserMerge.jl` | a new store whose branch `main` takes the parser from the branch `giulia-parser` |
| `NewStoreUse.jl` | some servers in the language, each with a store of its own, that share a git repository |
| `SmallMergeUse.jl` | what the answer of a small merge says, as a test expects it |
| `EditCost.jl` | a program whose calls select their method, edits of it, and the names of the functions that each edit checks and compiles and of the tests that it runs, read from the store of the server in the language |
| `CommandCount.jl` | the instructions, the processor time and the largest memory of a command, and the cost of a round of a program of the measure |
| `CollectUse.jl` | a `collect`, or another action, between the reads of a request and its write |
| `InstanceUse.jl` | the answers of the server in the language as values of JSON |
| `CloneUse.jl` | a clone of this commit as a person makes it, with a seed, and the start of its server in rounds |
| `JuliaComparison.jl`, `JuliaReader.jl`, `StockJulia.jl` | the same program in stock Julia; the same text with the parser of Julia; the functions of the language that stock Julia does not have |
| `GitUse.jl` | a git repository for a test, and the stores that share their programs through it |
| `GitBranchUse.jl` | a store with a git branch that follows, a command `git` with faults, another writer, and the history that git has |
| `LanguageRun.jl`, `MachineCode.jl` | the calls of compiled functions, in the run process and in the test process |
| `OpenStep.jl` | the check that the machine code of a function has a step for an open type exactly when its fact "exact types" says so |
| `CallDepths.jl` | the check in stock Julia that no more calls wait inside a call than the depth that the compiler finds, and random programs with cycles of calls and declared depths |
| `KeptObjects.jl` | the check in stock Julia that the result and the arguments of a call hold only what the summary of the method says, random programs of objects for it, and the check that the machine code of a method takes memory only where the fact "makes nothing" says so, and no more bytes than the facts of the method say |
| `KeptStore.jl` | a store that a run makes one time before the test files: its key, its lock and the copy for a file |
| `CompilerMerge.jl` | a program that takes the compiler from the branch `giulia-compiler`, for `RunCodeProgramTest` and for the store with the merge |
| `PreparedMerge.jl` | the store with this program after the merge, for `RunCodeBuildTest` and `NewValueTest` |
| `OpenPartPrograms.jl` | the library and the comparison with stock Julia for the two files about the use of a name of an open value, `OpenPartTest` and `OpenPartTypeTest` |
| `MadeTypePrograms.jl` | the types, the values and the print of a value with its type for the two files about the types that a run makes, `MadeTypeTest` and `MadeTypeCallTest` |
| `CalledTypePrograms.jl` | the types, the callers and the comparison with stock Julia for the two files about the call of a type as a value, `CalledTypeTest` and `CalledTypeListTest` |
| `StepProcess.jl`, `StepSamples.c` | the run process that stops after each instruction, and compares the list of a sample with the calls and the returns that ran |
| `MemorySearch.c` | a process without a program that leaves the addresses of dead values on the stack and searches. `MemorySearchTest.jl` compiles it with `build_test_process` of `StepProcess.jl` |
| `SlotComparison.jl` | random methods with type parameters: two of them have one slot when stock Julia finds their types equal |
| `RandomProgram.jl`, `RandomLanguageProgram.jl`, `RandomEdit.jl` | random programs, and random changes of a text and of a definition |
| `RandomTypeParameter.jl` | the structs and methods with type parameters of `RandomLanguageProgram.jl` |
| `SmallFunctionUse.jl` | the programs of `SmallFunctionTest`, `OrderFunctionTest`, `PartFunctionTest` and `CollectionFunctionTest`: random calls in a text, and the first difference of each kind from stock Julia |
| `PatternComparison.jl` | the regular expressions of the library against stock Julia: random patterns that draw the texts which they find, and PCRE2 without the parts that change a result |
| `DateComparison.jl` | the days and the moments of the library against the package `Dates` of stock Julia: random days, moments, periods, formats and texts, many of them on the last day of a month, on the 29th of February or before 1970 |
| `MatrixComparison.jl` | the matrices of the library against stock Julia: random sizes and items, reads, writes and views with a place, a range, a list of places or `:`, and the texts of the exceptions |
| `RandomListCall.jl` | the methods of `RandomLanguageProgram.jl` that take each number of values, and their calls with lists |
| `PlaceOrder.jl` | programs that show the order of the value and of the places of an assignment, also random ones and chains such as `x = left.count = value` |
| `RandomShortForm.jl` | the short forms of `RandomLanguageProgram.jl`, such as `items[f(x)] += 1`, with a log of the steps that ran |
| `RandomConstant.jl` | the constants of `RandomLanguageProgram.jl` whose values a run computes, and the run that reads them |
| `RandomOpenTuple.jl` | the tuples of `RandomLanguageProgram.jl` whose count of parts only the run knows: their types, a list in a tuple, their reads, and the fields of an exception |
| `RandomOperation.jl` | the own methods of operations in a random program, such as `Base.:(==)(a::S1, b::S1)`: their names, their calls, and which values a function can compare without a call that never ends |
| `WorkOrderComparison.jl` | two servers with the same random commands, of which one mixes the order in which it finds its answers: their stores have the same rows and the same machine code |
| `LateCodeComparison.jl` | three servers with the same random commands, of which two make the machine code of a function only when a test calls it: their answers and their stores are equal, also after signal 9 and with a function that LLVM can not compile |
| `LanguageComparison.jl`, `TypeParameterComparison.jl`, `ListArgumentComparison.jl`, `ListRuleComparison.jl`, `KeywordListComparison.jl`, `PrintComparison.jl`, `OperationComparison.jl`, `LibraryComparison.jl`, `ScopedComparison.jl`, `ArenaComparison.jl`, `PropertyComparison.jl`, `DocumentComparison.jl`, `TaskComparison.jl`, `RepeatComparison.jl`, `FileComparison.jl`, `QuestionComparison.jl`, `ErrorComparison.jl`, `BinderComparison.jl`, `MergeComparison.jl`, `LoadComparison.jl`, `QueryComparison.jl`, `FieldRenameComparison.jl`, `WholeTextComparison.jl`, `SystemComparison.jl`, `ServerComparison.jl`, `ExchangeComparison.jl`, `GitBranchComparison.jl`, `ExecutableComparison.jl`, `ExecutableTaskComparison.jl`, `ConditionComparison.jl`, `AgainComparison.jl`, `InstanceComparison.jl`, `SmallMergeComparison.jl`, `ProgramMergeComparison.jl`, `GitMergeComparison.jl`, `FormComparison.jl` | the random comparisons: of the language, of the types and the methods with type parameters, of the functions of the library, of the scoped values, of the own properties, of the tasks, of the kept answers of the compiler, of the errors behind a blocked call, of the names of things, of the merge, of the files in git, of the queries, of the lists of open uses, of the edits with a whole text, of the whole system, of the two servers, of two servers that share a program through git, of a git branch with the moves of the branch that it follows, of the executables, of the tasks and the files in executables, of the conditions and the declarations at the safety levels, of the kept results with a new run of each test, of the instances with the REPL of Julia, and of the computed tables that a server makes again |
| `ProcessLibrary.jl` | the groups of the library that a program needs to start other programs, for `ProcessTest` and `ProcessServerTest` |
| `AgentTasks.jl` | the tasks for agents: the start of each one, a solution, and the check of what an agent made |
| `LargeProgram.jl` | the large program of these tasks: it writes 66 areas of a company around the shop, from a table and the text of their functions |
| `AgentRuns.jl`, `ScriptedAgent.jl` | a run of an agent: its folder, its sandbox, its start from a prepared store and the count of what it did; the script that takes the place of a model |
| `AgentNumbers.jl` | the comparison of the two ways of work: the ratio of a number with its interval, and Fisher's exact test |
| `CompilerFaults.jl` | random faults in the compiler, and the report of each one |
| `Depot.jl` | not a helper of a test: each process of the tests keeps the compiled code of the packages in `build/depot`, so a build in another worktree does not delete it, and the machine code of single functions in `build/machine-code`, with at most 512 MB on the disk |
| `ProcessFolder.jl` | not a helper of a test: the folder for the temporary files of a process of the tests or of a comparison, and the removal of the folders whose command has ended ([above](#how-the-test-command-works)) |
| `KnownDifferences.jl` | not a helper of a comparison: the runners of the comparisons read with it which causes of differences a plan names already ([above](#a-difference-with-a-known-cause)) |
| `Workers.jl`, `TestFiles.jl`, `run-test-file.jl` | not a helper of a test: the processes of the three commands, the list of the test files, and the run of one test file in a process |
| `make-printable.jl` | writes `runtime/Printable.h` with the version of Julia that the tests compare with |
| `make-character-tables.jl` | writes the tables of characters of `library/character.gl`, `library/grapheme.gl`, `library/normalform.gl`, `library/pattern.gl` and `library/operator.gl` from the functions, the regular expressions and the parser of Julia ([library.md](../package/library/library.md#the-tables-of-characters)) |
| `make-symbol-text.jl` | writes the tables of the print of a symbol, `runtime/SymbolText.h` for the run process and `compiler/CharacterClass.gl` for the print in the language, from the parser of the version of Julia that the tests compare with, and checks the list of operators against it |

**A signal of a test goes only to a process that the test started.** A script can lose its parent before it starts. Then `$PPID` is the service manager of the user, and a
`kill` of it ends each job and each program of the user. So a script looks for a mark of its test in the environment of the process first, as `stop_parent` in
[GitBranchUse.jl](../../test/GitBranchUse.jl) does. Julia code uses the process object that `open` or `run` gave: its `kill` sends nothing to a process that ended.

## The tests in Giulia

The tests of the compiler move from Julia into Giulia, one file after the other, in
[step 4 of the plan that removes Julia](../../plan/pending/the-system-needs-no-julia.md#13-the-design-of-step-4). A test in Giulia is a function
`test_…()` without arguments that gives a `Bool`, as in each program of Giulia. A test has one version. So a Julia file such as `LanguageTest.jl` keeps only the
tests that a program of Giulia can not have: those about the end of a run, a setting of the memory or of the compiler, or the memory of C, and those that make random programs. The tests of the server
move in [step 5](../../plan/pending/the-system-needs-no-julia.md#15-the-design-of-step-5). The folder [comparison/](#the-comparison-with-stock-julia-by-commands) asks stock Julia.

There are five programs of tests. Each one has its own branch, and a file that names its files in their order:

| Branch | List of its files | What it holds |
|---|---|---|
| `tests` | [groups](../../test/groups) | the compiler in its form without a store, the helpers, and the tests of the compiler |
| `language-tests` | [language-groups](../../test/language-groups) | the programs that use each part of the language, and the results that stock Julia gave for their functions |
| `full-stack-tests` | [full-stack-groups](../../test/full-stack-groups) | a program that fills the stack on each way that a program has, and goes on |
| `server-tests` | [server-groups](../../test/server-groups) | the whole server, its helpers, and the [tests of the server](#a-test-of-the-server-in-giulia) |
| `program-tests` | [program-groups](../../test/program-groups) | the whole server, its helpers, and the [tests of programs that run](#a-test-of-a-program-in-giulia) |

**A new test is a test in Giulia.** The test files in Julia go away with [step 5](../../plan/pending/the-system-needs-no-julia.md#15-the-design-of-step-5), so a Julia file of `test/` gets
corrections, but no new test set. There are two exceptions, because no test in Giulia can have them: the start from a seed, and the runtime in C. A check that asks stock Julia goes into
[comparison/](#the-comparison-with-stock-julia-by-commands).

While you work, [give-tests.sh](../../test/give-tests.sh) runs a program of tests in a store that stays open:

```
./giulia start /var/tmp/test-store &
test/give-tests.sh /var/tmp/test-store server-tests
```

The first call gives all files to the branch. Each later call gives only the files that changed in the checkout, so the store compiles only what changed, and runs only the tests that this
change reaches. The script prints the errors of a file and the answer of `giulia test` when a test does not pass. `/var/tmp/test-store/giulia explain server-tests 'test_…()'` then shows the last calls of a test. When a
file leaves the list, start with an empty store. The script does not set how often the programs search for free memory, so the test files below still decide before a land.

- A file `<Name>Test.gl` holds the tests of one subject, and mostly takes the place of `<Name>Test.jl`. A helper file has no `Test` in its name, such as
  `Reading.gl`.
- [TestProgramTest.jl](../../test/TestProgramTest.jl) gives the first program to its branch in a copy of [the prepared store](#the-prepared-store), runs `giulia test`, and checks that
  each test passed. For each test that does not pass, it prints the answer of `giulia explain`. [LanguageProgramTest.jl](../../test/LanguageProgramTest.jl)
  does this with the two other programs in empty stores, at the same time.
- [ReaderProgramTest.jl](../../test/ReaderProgramTest.jl) runs the tests of the reader, the printer and the names of the first program, and `TestProgramTest.jl` leaves
  these files out, so the two run at the same time. Both have the compiler and all helpers. A new file with tests of the reader, the printer or the names
  goes into `READER_TEST_FILES` in [TestPrograms.jl](../../test/TestPrograms.jl). No file with tests uses another file with tests, because the two can be in different parts.
- The files of the compiler go into the branch in one edit, and then each other file goes in with an edit of its own. So a file of the tests uses only the files before it
  in the list.
- An edit must give no error: both files check that the field `errors` of its answer is empty, and print the answer when it is not. A test with an
  error can not run.
- The list `groups` names each file of the compiler in the order of `src/CompilerInJulia.jl`. `TestProgramTest.jl` checks this.
- A new test goes into the file of its subject. A new file also needs its line in the list of its program.
- A list of cases is an array of a struct, such as `RequestCase(code, answer)`, because the programs of the compiler and of its tests do not have the library.
- A test that checks a list of cases calls a helper that gives the first wrong case as a text, or `""`, and compares this text with `""`, as
  `find_wrong_request(cases) == ""`. Then `giulia explain` shows the wrong case in the result of this call.
- A test of the language gives the function as a value: `find_wrong_case(fail_index, [LanguageCase("4", "", "BoundsError")]) == ""`. A row of
  `find_wrong_row` has the results for each value of the last byte of the argument.
- Each test has 1 s of processor time. A test with many texts gets split, as the test of the printer for each place of `make_places`.
- [ServerProgramTest.jl](../../test/ServerProgramTest.jl) runs the program `program-tests` and the first part of the program `server-tests` in one copy of the prepared store. The other parts have files of their own, because one file can not run all of these tests under [its limit](#the-limit-of-a-test-file): [ServerEditProgramTest.jl](../../test/ServerEditProgramTest.jl), [ServerGitProgramTest.jl](../../test/ServerGitProgramTest.jl), [ServerSaveProgramTest.jl](../../test/ServerSaveProgramTest.jl), [ServerStoreProgramTest.jl](../../test/ServerStoreProgramTest.jl), [ServerInstanceProgramTest.jl](../../test/ServerInstanceProgramTest.jl) and [ServerExecutableProgramTest.jl](../../test/ServerExecutableProgramTest.jl).
- `SERVER_TEST_PARTS` in [TestPrograms.jl](../../test/TestPrograms.jl) names the last file of each part in the order of `test/server-groups`. A file of a part before it gives only its helpers, without its tests. When a part comes near its limit, move the end of a part, or add a part with a file.
- The program of the language searches for free memory after each 100 values, as the runs of the tests in Julia. The other programs search after each
  1,000,000 values: the compiler makes many values, and a search reads the whole stack.
  The part `ServerStoreProgramTest` has the server of an agent, without these searches and without the check of the memory (`MEASURED_PART`), because some of its tests measure memory. The Julia tests of the same 12 files run with that check, so they must stay until a run in Giulia has it too.
- A test that reaches a C function needs `declares(outside_effect)`.
- A place that asked stock Julia holds the answer that Julia gave on the day of the move. The kind `language`, `types` or `names` of [comparison/](#the-comparison-with-stock-julia-by-commands) asks
  Julia again.

### A test of the server in Giulia

The program of these tests holds the server, so an edit of the server changes what a test calls, and it runs the tests that it reaches. The helpers are in [Serving.gl](../../test/Serving.gl). There are two forms:

| Form | How it starts | What it is for | Time on a busy machine |
|---|---|---|---|
| direct | `make_test_server()` | each command that needs only the store: the test itself calls the function that answers a request | 25 ms for the store, 1 ms for a `show` |
| whole server | `start_test_server()` | the loop, the holders, the socket, an instance, `run` and `build` | 10 ms more for the server, 3 ms for a `show`, 0.1 s for the start of an instance |

```julia
function test_requests_of_whole_server()
    declares(outside_effect)
    server = start_test_server()
    answer = set_main(server, "function add(x::Int)\n    return x + 1\nend")
    shown = ask_server(server, ["show", "main", "add"])
    end_test_server(server)
    return check_parts(answer, ["\"errors\": []"]) && check_parts(shown, ["return x + 1"])
end
```

- Use the direct form when it is enough. The same functions send a request in both forms: `set_main`, `change_main`, `ask_server` and `send_request`.
- The whole server is a copy of the process of the test. So it always runs the code of the branch, no test needs a build or a seed, and the test runs again when an edit changes a function that its server ran.
  A test can not see the start from a seed: `runtime/Server.c`, the first start of a clone and the choice of the version stay with the tests that start the real program.
- `giulia explain` shows the last calls of a test with their values, but not those inside of a whole server. So such a test compares with `check_parts` and `check_text`, which stop with the text that is wrong.
- `start_command` starts a command that writes lines, such as `run`, and `read_line_bytes` reads the next one. `evaluate_code` gives the value of a code in an instance.
- **No file of the tests defines a name that a file of the server has.** The last text of a definition counts, so such a constant or function changes the server without an error. `give-tests.sh` and
  `ServerProgramTest.jl` refuse it.
- A test that needs a fault of git writes a line into the file that `use_git_with_faults` gives ([GitUse.gl](../../test/GitUse.gl)). A test never ends the parent of a process, because that can be a program of the person. It ends
  only a copy that it made with `copy_process`.
- In the direct form, a lock that lasts until the end of the process of a request lasts until the end of the test. So a test deletes a branch with one name only once.
- A store that must be on a disk comes from `make_test_server_in("/var/tmp")`, because `/tmp` is mostly in memory.
- The run process ends each program that a test leaves behind. A test that waits longer than 30 s for a server or for another copy of its process ends with the signal 14. Each copy can use 5 s of processor time, so a copy
  that computes without an end stops much earlier. With such a limit, `clock` of C gives its value in steps, and it can be 0 at the start of a process.
- `start_on_store` does what the start of a server does with a store that is there already ([StoreFormTest.gl](../../test/StoreFormTest.gl)). `check_ready_tables` then compares the computed tables with a slow reading of the
  programs. So a test of a new computed table also adds this table there.
- Two stores in one test are two calls of `make_test_server`. A request goes to the store in the working folder, so the test changes this folder before a request ([LoadTest.gl](../../test/LoadTest.gl)).
- A test that stops leaves its store in `/tmp/giulia-server-tests-<number of the user>/`, or in the same folder of `/var/tmp`, and the next test of this folder deletes it.
- **An edit of the server runs in these tests with the rights of the person.** A wrong edit in the code that ends a process or deletes a file does this wrong thing at once, and not only when somebody starts the tests.

### A test of a program in Giulia

A test of a program that runs gives the text of a program with tests of its own to `find_wrong_test` ([ProgramRun.gl](../../test/ProgramRun.gl)), and names each test that must not pass with the type of its exception or its outcome. The kind
`tests` of [comparison/](#the-comparison-with-stock-julia-by-commands) reads the same texts, and stock Julia runs their tests.

## What the tests prove

Some kinds of tests are special:

- **Comparison with Julia:** random programs and random changes must get the types and the results of stock
  Julia.
- **The proof of reuse:** after each random edit, the server, a server with an empty store and stock Julia must give the
  same outcome of each test, and the same functions must run. The kept checks and keys must be equal to new ones.
- **Programs that run:** after random edits, each state is the one that Julia computes from the state before it, while
  another agent deletes old code and makes new code.
- **Many agents:** 16 agents at the same time get the answers that each one gets alone.
- **A store that deletes:** after random edits, merges and `collect`, the answers are those of a store that keeps all.
- **The table of costs:** the real commands give each row of section 5 of the first plan.
- **The compiler:** it runs with its own machine code in all tests. The reader agrees with the parser of Julia. Each part of the language, and random programs that use all
  parts, give the results of stock Julia. After random edits of a program and of the compiler, each answer and each record is
  equal to a new one. The machine code of the compiler gives the same texts as Julia, and the compiler of a clone compiles itself to the same
  bytes.
- **The printer:** the text that it makes of a definition gives the same tree, the same comments and the same bytes again, and Julia reads
  the same program. The test uses the sources of the compiler and random programs with random spaces, lines and comments.
- **The binder:** random edits with each command, in programs where many things have the same name. After each edit, each use that meant a
  thing before means the same one, the text that an agent sees gives the same program again, and each check is equal to a new one.
- **The merge:** random edits, merges of three branches, and edits from older programs. A second description of the rules in the test says for each part which version must
  hold and where a conflict is. Each use keeps the thing that it meant in the program of its text.
- **The queries:** after random edits, `uses` gives what a search in the contents of the whole program gives, and `list` finds each line with a random text. The
  lines of `compare` make each definition of one program from the one of the other program. The open uses of a field that `uses` gives for a type have each definition in which the compiler asked for this field in
  an object that can have the type.
- **A part of a program:** a plain model selects the changes of two branches by random names, groups and definitions, and `compare` gives the same changes in each form. Each function of a random program gives the same
  result in a program that has only the definitions of `--reached-by`. After a random edit, mostly with an error, each test with another result has the edit in the part of `--reached-by` for this test.
  The reason of a `MethodError` is not a part of the result, because it also names methods that do not take the values.
- **The lists of open uses:** each field of a random program gets a new name, in both servers. Each test that then does not pass used a definition that the answer lists with a test, and a run that stops at
  a missing field stops in such a definition. With the old name again, the tests pass again and the answer has no list.
- **Random faults:** a program of the store holds the whole compiler with tests of its own. Each random fault that breaks a test gets a
  report, and the report must name the changed function or one that calls it.
- **The measures:** [run-measures.jl](../../test/run-measures.jl) measures the requests of an agent to the server in the language, the memory of
  the programs that run and of the server, and the executables. It compares each number with its row in [record.tsv](../../measure/record.tsv).
- **The cost of an edit with selections:** [run-selection-measures.jl](../../test/run-selection-measures.jl) with `edits` makes the edits of a program with abstract types and
  100 callers of each kind, and prints how many functions each edit checks and compiles and how many tests it runs. `NewServerTest` compares the names with 3 callers.
- **The limits of the selection:** the same script with `limits` measures an edit of one of 400 methods, a call that selects one of them against stock Julia, and the memory
  of 10,000 selections. It needs a machine without other work, about 4 minutes, and a job with 4 cores and 8 GB.
- **The memory:** each run process searches for free memory after each 100 values, moves each page that can move, puts a pattern into each free page,
  and checks its values after each call. Two functions of [LanguageTest.jl](../../test/LanguageTest.jl) make 20 MB of short-lived values in a run of 1 MB.
  The first one ends only when the search gives their memory back. The second one keeps each 100th value, so it ends only when the moves empty the pages.
- **The checks:** a test of the text ([CodeTextTest.gl](../../test/CodeTextTest.gl)) shows the check at the start of a function that calls a function, of its copy and of the code for a traced
  run, no check in a function that calls none, and the checks after the blocks of each kind of loop. The language program gives the results of stock Julia with a search at each check ([LanguageTest.jl](../../test/LanguageTest.jl)).
- **The seed:** the seed in git starts a clone of this commit, and the compiler of the clone compiles itself to the same bytes. `write-seed`
  writes the code of the store of this clone, and no test starts a clone from the whole written seed. A start takes a block of machine code from the seed only when nothing that makes the block differs
  ([SeedBlocksTest.jl](../../test/SeedBlocksTest.jl), [SeedBlocksTest.gl](../../test/SeedBlocksTest.gl)). A seed of the source of the clone has the same texts for LLVM as the clone. A build keeps a file whose bytes stay the same. A source with an error stops the start with the error. A first start that a signal ends leaves no part of the branch `server` ([SeedTest.jl](../../test/SeedTest.jl), [CloneTest.jl](../../test/CloneTest.jl),
  [CloneErrorTest.jl](../../test/CloneErrorTest.jl)).
- **An executable:** [BuildTest.jl](../../test/BuildTest.jl) builds a program and runs the file, also in a container of `bwrap` with only the C library
  and its loader. Two builds of one program give the same bytes, and a build after an edit of one function compiles one function. [KeptBuildTest.jl](../../test/KeptBuildTest.jl) shows which parts
  of the last build the next one takes, and after which edits it makes them again. A machine where
  `bwrap` can not make a container skips this test. It also runs a small round of the comparisons `executables` and `builds`. With the variable
  `GIULIA_EXECUTABLES`, the comparison `executables` writes each file, with the code for each x86-64 processor, and each call into a folder, and
  [executables-in-container.sh](../../probe/executables-in-container.sh) runs these calls again in a container of `podman`.
  [ExecutableSlotsTest.jl](../../test/ExecutableSlotsTest.jl) has one small program for each way in which a program can make a value for an open call. A new form of the language
  that makes such a value gets a program there.
  [executable-measures.jl](../../probe/executable-measures.jl) builds the compiler as a file and measures the build, the size and the speed.
  [measure-spread.jl](../../probe/measure-spread.jl) shows which numbers of a run are the same in each run, alone and beside the test files, with
  [ProcessCounts.c](../../measure/ProcessCounts.c), which counts the instructions, the processor time and the largest memory of a process and of
  each process that it starts.
  [ExecutableTaskTest.jl](../../test/ExecutableTaskTest.jl) runs files with tasks: the clock and the random numbers of the system, a task that fails,
  the end of `main` before its tasks, and tasks that wait for each other. It also runs a small round of the comparison `executable-tasks`.
  [FaultPlaceTest.jl](../../test/FaultPlaceTest.jl) ends a file with each kind of fault, and `explain-fault` must give the calls of a test with the same call. The comparison `executables` does this for each random program too.
  [MissingFormTest.jl](../../test/MissingFormTest.jl) runs a file that comes to forms that Giulia does not have yet: a `catch` takes them, and each text is in the error output one time.
- **A window:** a program opens a window of SDL2, draws, reads its pixels and takes an event out of the queue. A test of the program in the server, an
  executable and stock Julia give the same pixels ([WindowTest.jl](../../test/WindowTest.jl)). It uses the driver `dummy` of SDL, so it needs no
  screen.
- **The memory of C:** a C library, a program and stock Julia exchange 1,000 random structs of 25 types, and the three find the same number for the
  fields of each one ([LanguageTest.jl](../../test/LanguageTest.jl)). The compiler `cc` gives the C side its layout.
- **The documents:** [DocumentationTest.jl](../../test/DocumentationTest.jl) checks the header and the links.

## The random comparisons

A test does a random comparison with little work. [run-comparisons.jl](../../test/run-comparisons.jl) does the same one with much work, in many
processes. It has four forms, and `--time` ends each of them after some seconds:

| Command | Rounds |
| --- | --- |
| `julia --project test/run-comparisons.jl proof` | the short comparison: a fixed count for each kind, which takes at most 30 s with 8 free cores |
| `julia --project test/run-comparisons.jl proof 100` | 100 rounds |
| `julia --project test/run-comparisons.jl proof --part 2/3` | the second of three parts of the short comparison. Together the parts make each of its rounds one time. |
| `julia --project test/run-comparisons.jl proof --night --time 2700` | the count of a night, or as many of its rounds as end in 2,700 s |

When a command of the server in the language gets no answer in time, the round also prints the state of each thread of the server, of the processes that work for its requests and of the client, two times with 1 s between them. A thread whose time grows works, and one with the state `S` waits. A request whose client waits, and which has no process below the server, is lost.

`COMPARISONS` in [run-comparisons.jl](../../test/run-comparisons.jl) has both counts. When a kind gets slower, make its round smaller or its count
lower, so that the short comparison stays in its 30 s. The second form prints for example:

```
seed 1007: a difference
┌ Error: the three systems do not agree
…
seed 1031: over the limit of 120 s, at: Merge.jl:41, Edit.jl:92
proof: 100 rounds, 2 with a difference or a fault, 124.8 s
  blocked 84200, changed 5610, compiled 19410, different 1, edits 9900, …
```

A round that throws has a fault and not a difference, and it is red too. In `programs`, a program that ends, or that gives no line in 30 s, is such a fault.

A round has a seed of its own. `proof 1 --seed 1007` runs one round again alone. The first round with a difference shows
what it printed, and each other one names the file with what it printed. With `--full`, as in the night, the end of the output has all that each of these rounds printed, because
the files of a runner of GitHub go away. The second line has the sum of what the rounds counted, so it also shows what the random work reached.

| Kind | One round | Run it after a change of |
|---|---|---|
| `proof` | 60 edits: the server, an empty store and stock Julia give the same outcome of each test | what the server keeps |
| `programs` | 50 edits: a program that runs has the states of Julia | the run process, the layout of values |
| `agents` | 16 agents at the same time get the answers that each one gets alone. An agent takes back an edit that gives more than two tests no end, because each later test would wait for them | the locks, the store |
| `collect` | 300 commands: a server that deletes gives the answers of one that keeps all, and each delete leaves the texts, the machine code and the test results of each branch in the store. At the end, a compiler without an answer checks each branch | `collect`, the store |
| `servers` | 300 commands: the server in the language gives the answers and the programs of the server in Julia, and each form of a random part of a `compare` that a plain model gives; the stopped tests that the store has for each branch are those of a new search | the server in the language, the interface of the store in the compiler, the queries |
| `reached` | 4 programs as in `language`: each function that a program runs gives the same result in a program that has only the definitions that `--reached-by` gives for it | what a definition uses, a call that the run selects, `--reached-by`, `merge --with-used` |
| `reached-edits` | 60 edits of one definition in a random program with tests: when a test gets another result or an error blocks it, `compare --reached-by` with this test has the edit. Half of the tests call their function through a method with type parameters | `--reached-by`, a new input of the compiler |
| `store` | 300 commands as `servers`, and then 15 small merges in the server in the language alone: the compiler makes no answer that its search finds in the store, and a new store gives each answer of the kept one | the store of the server in the language, the records |
| `forms` | 300 commands as `store`, and the server starts about 15 times on computed tables of another version: it makes them again, and they are equal to those before and to a slow reading of all programs | the tables of the store, what a content says about a definition, the start of a server |
| `work-orders` | 30 commands, also builds of executables: a server that mixes the order in which it finds its answers has the rows and the machine code of one that does not, and each question that the record of a state reads has a state | the order of the states, the questions of the compiler, what the memory of a holder keeps |
| `late-code` | 30 commands: a server that makes the machine code of a function only when a test calls it gives the answers, the results of the tests and the executables of one that makes all before the tests, and its store has the same rows without the blocks that no test called. With one processor and with many, the store has the same bytes. A process that gets signal 9 leaves a good store, and a function that LLVM can not compile blocks only the tests that call it | the machine code of the tests, the run process of the tests, the compile processes |
| `small-merges` | 60 steps: edits, merges of single functions with each option and full merges give the program and the report that a plain model says, also about what a function of both programs reaches, with a slow search for the start of each merge, also when a program has an origin with a larger number; small merges and then a full one give the program of one full merge; and a server that collects between the commands gives the same answers | the graph of each definition, `merge --only`, `merge --known`, `collect` |
| `program-merges` | 200 steps in the server in the language: random edits of all kinds of definitions, small merges with each option, full merges, decisions and `collect` in three branches. Each part of each thing has a version that the second description of the rules allows, as in `merges`. A thing that a merge did not look at does not change, and each thing that a definition uses has a name. Small merges and then a full one give the program of one full merge | `merge --only`, `merge --known`, the merge, the graph of each definition |
| `agent-texts` | 100 steps in the server in the language: three agents change their texts in one branch, and each edit has the number of the answer that gave its texts. The branch has what a plain model says, which knows no numbers of programs: an edit of a text that another agent changed is a conflict, and each other edit stays | the merge of an edit, the number in the answer of an edit, `collect` |
| `git-merges` | 60 steps: two servers share four branches through git, and a third server has all four. Edits, small merges and full merges give the same answers and the same programs in both ways, each commit gives the same files in both stores, and the file `origins` names only programs of commits. A round ends when two programs have the same files | the file `origins`, `save`, `load`, the graph of each definition |
| `field-renames` | a new name for each field of a program where many functions find a field when they run, and the old name again after it, by `rename` or by a new text of the struct, in both servers: the answers are equal, each test that a new name breaks used a definition of the lists `open_uses` and `texts`, and a merge lists the open use and the text that its source brings. A method with a type parameter that also has an exact code is in `open_uses`, also when no test runs its use | the lists of open uses, `rename`, `set` of a struct, the merge |
| `histories` | 100 edits of a method and of its struct by a new text, a new name or a merge: type parameters, limits, default values, keywords, inner constructors and errors come and go. The branch gives the errors, the blocked functions and the outcomes of the tests of a new branch with the same text. Each blocked test has an error that says why, the answer to the edit counts each blocked test, and each other test passes when it passes in stock Julia. `waiting` counts the states with a test that an error of another function blocks | the slots that the compiler makes from a method, the search for the blocked functions, the store |
| `obstacles` | 40 edits of a program whose functions call each other with exact values, with values of open types and as values: a method with another body or other types, a method less, a new name of a function, a merge, a second branch from the same holder and a new start of the server. Some functions read a field of an object whose type a function with an error hides. The branch gives the errors, the blocked functions with the error that stops each one, and the outcomes of a new branch with the same text. The definition that stops a test is one in the list of the errors. `moved` counts the states with the errors of the state before and other blocked tests | the search for the functions that can not run, and its result in the memory of a holder |
| `orders` | 4 programs, half of them of the whole language and half of them with errors, circles of calls and missing names. Each one goes into four branches: all definitions in one step, in the order of the text and in a random order; one step for each definition in a random order; and random groups, where some definitions have a wrong text first and some go away and come back. With names in the place of numbers, the branches give the same texts, errors, facts, uses, answers of the compiler and outcomes of tests, and stock Julia gives these outcomes too. Then each branch gets one more edit: the functions that compile are those with a new text for LLVM, the tests that run are those for which no kept result holds, and the branches are equal to a new one with the text after the edit. Differences with a known cause count apart: `union_order`, `list_order`, `member_order` and `examples` come from the order of the long numbers, `error_in` from the way to a circle of calls in a program with errors, `circles` from the function whose answer keeps the list of a circle while a person reads the same errors, and `old_fields` from a use that keeps the field of an old type (so a use that gets a wrong field while an error hides a type counts there too, and only `obstacles` finds it) | the binder, the questions of the compiler and what they depend on, the kept results |
| `own-errors` | 80 errors, one after the other, in the functions of the library, of a random program of the whole language, and of methods whose statements have an error for a value of a wrong type, such as `count(items[2:end])`, or use the value of a call that never comes back. Each error blocks the callers of its function. No other function gets an error or a warning of its own, and in half of the cases an own error of a second function stays | what the checker says behind a blocked call |
| `own-edits` | 200 edits of a program that edits itself with `edit_program`: each version has the definitions and the answers of the check of `giulia set` with the same text, `readers` has a row for each read of a state, the questions with a fault that the process keeps are those of the store, and no edit goes away while other agents edit the same branch | [the edit of a program](../package/parser/program-edit.md), the edit and the merge of the server |
| `program-changes` | 300 changes of a program that runs, to versions that it makes with `edit_program`, and back: the picture is that of stock Julia for the text of the version, a closure whose code changed gives the value of its own version, and the table has the code of the compiler for the version. The edits also add and delete calls of values such as `(pack::Pack{Float64})(first::Int)`, delete a struct that comes back with its fields in another order, and give structs, fields and a function new names | [the change of a program](../package/parser/program-change.md), the number of a slot, the layout of a closure, `NewCode.h` |
| `exchange` | 60 steps: two servers edit one program in two copies of a git repository, and have the same program after each exchange | `save`, `load`, the merge |
| `git-moves` | 40 steps with a git branch that follows: edits, merges, 5 agents at the same time, another writer, `collect`, and faults: a kill of git, of a client or of the server, a lock file, a text for git that ends too early, and a commit of another writer between two tries. The setting `tests` changes too, and the edits break tests and definitions. At the end, git has one commit for each move, in their order, with the text and the files of its program. Each move is one that the setting of its time lets pass, and a refused edit moved nothing | the moves of a branch, the setting `tests`, the commits of a git branch, the start of a server |
| `instances` | 15 requests to an instance, with edits by code, edits by the agent with `update`, a `collect` before a third of them, crashes and kills: the variables and the branch are both from before or both from after each request, the outcome, the value and the output are those of the REPL of Julia, where the types of a shown union can have another order and a call that stops because only Julia finds a winner counts as a `no_winner`, and an edit by code gives the program and the test results of `set` | the instances, the tools of an agent, the request of the compiler |
| `kills` | about 90 kills of a process of a holder, each before one of its system calls, alone or at the same time as the process that made it or that it made: the agent gets one answer, the store has the whole edit or nothing of it, one process at most did the request, and the server goes on. 8 rounds reach nearly each call | the messages between the server and a holder, the end of a request |
| `type-parameters` | 1,500 pairs of random types, 600 functions with random methods with type parameters, half of them with five methods of close types, and 150 structs with constructors of a type in braces: which type is below which one, which method a call selects and with which types, and which methods accept the same calls are as in stock Julia. In 30 functions with random methods, the run process selects the method of stock Julia for values of the type `Any`. General codes make 40 arrays and fields without a value of random structs that hold each other and themselves, and the same ones are `nothing` as in stock Julia. Ten random structs with a number as a part of their type, such as `P1{2,Int}`, have the values, the prints and the methods of stock Julia. For pairs of random methods, one that surely does not win against the other one does not win in stock Julia. A call for which only Julia finds a winner counts as a `no_winner`, not as a difference | `compiler/TypeMatch.gl`, `compiler/Selection.gl`, `compiler/BracesType.gl`, `compiler/SelectionCode.gl`, `runtime/TypeMatch.h`, `runtime/MadeType.h` |
| `keyword-lists` | about 600 calls of 60 functions, also of functions and structs that are values and of local functions, with random keywords and with `options...`, with keywords from lists whose names the compiler knows and from lists whose names only the run knows: each call has the result or the exception of stock Julia | keywords from a value |
| `closures` | 900 comparisons of closures of 30 random methods with type parameters, alone and in structs, tuples and other closures. Each value goes to the exact code of a method or to its general code: `===`, `==`, `isequal`, `objectid`, `hash`, the keys of a `Dict` and of a `Set`, and `===` of the two types give what stock Julia gives, or the language says that only the values tell the types apart | the type of a closure, the description of a type, `===` and `objectid` |
| `list-arguments` | about 600 calls of 60 functions whose methods can take each number of values, with values, with lists whose count the compiler knows and with lists whose count only the run knows: each call selects the method of stock Julia, or the language says that it does not know the winner, or that it does not have the call yet | the order of the methods, a call with a list |
| `list-rules` | 50 lists from a rule, each one for 4 texts: with one to three loops, with tests, with values whose types the compiler knows or only the run knows, in brackets, with a type before the bracket, and without brackets as an argument of a function of the library. The values, the type of the list and the exceptions are those of stock Julia. The type of an empty list has room for the elements that the same rule makes for another text | a list from a rule, the functions of the library that take a rule, the type of an array |
| `numbers` | 60 operations and places with two types of numbers, of 3,996: each one gives the bits and the type of stock Julia, or throws the type of its exception, for 10,000 random pairs with the limits of each type among them; and the compiler knows each type that a function throws | the operations on numbers in the checker, the summary and the machine code |
| `operations` | 4,000 of 78,537 operations on values whose types only the run knows, with 47 values: each one gives the result of stock Julia or throws the type of its exception, or it stops where Julia has a method and the language has none, which counts as `limited` | `runtime/OpenOperation.h`, the operations with open types in the checker and the machine code |
| `prints` | 200 values of random types, some with own methods of `show` and `print`: `show`, `print`, `repr` and `string` give the texts of stock Julia, and `ismutable` and `isbits` its answers. 50 pairs of random types: `<:`, `nameof`, `supertype`, `get_type_without_braces`, the four tests such as `isabstracttype`, `subtypes` and `list_argument_types` give the answers of stock Julia, for types in the text and for types that only the run knows | the print, the questions about a type |
| `patterns` | 3,000 random regular expressions with 8 texts each, some with bytes that belong to no character: the match, its groups and its print, the search in a part of the text and from a place, `eachmatch`, and the error of a wrong pattern are those of stock Julia. A form that the library does not have counts as `missing`, and an answer where only one of the two stops at the limit of the steps as `limited`; its other results must be equal. 1,000 more patterns with 6 texts each go through `replace` with groups, `split`, `findall`, `startswith` and the other functions for texts | `library/pattern.gl`, `library/match.gl`, `library/replacement.gl` |
| `scopes` | 20 programs with scoped values, exceptions and closures give the results of stock Julia, at the safety levels 1 and 2, with and without copies of small functions, and with a frequent or a rare search | a `with`, the read of a scoped value, the end of a `with` by an exception, `runtime/Machine.c` |
| `arenas` | 20 programs that write their values into older and younger ones, inside and outside of `run_in_arena`, `make_beside` and `place_beside`, with tasks, closures and exceptions: each call gives the result of stock Julia, where a block is the call of its function. Each program runs with one of 10 settings of the memory, such as a join at each write. A quarter of the programs has the normal limits of a search and more than 2 MB of live values, so the first search of the common memory gives up between two arenas | `compiler/Arena.gl`, `runtime/Arena.h`, `runtime/ArenaValue.h`, the search of one arena |
| `properties` | 15 programs whose structs have own methods of `getproperty`, `setproperty!`, `hasproperty` and `propertynames` in the forms of the editor: a cell, an exception for one name, another name in the place of a name, a name that goes on to the value inside, a new value, an error, and a `setproperty!` that takes only values of one type. 4 more programs have documents with a type parameter for each cell, maps and references. Each read, write and question gives the result of stock Julia, for a known struct, for a value of an open type and with a name that is a value. After 30 random edits of such methods, the compiler gives the answers of a new program. And after 20 random edits of own methods for abstract types and for structs with type parameters, and of the types above them, each use of an open type has the answers of a new program, the search by the name of a type leaves out no method that can take a value of it, and the search for the callers of these methods finds each selection | the code of a method for one name, the question `ASK_TAKES_PROPERTY`, the lists `ASK_PROPERTY_METHODS`, the selection of an own method in the run, the questions about a circle of properties |
| `structs` | 40 programs whose methods break the conditions of their structs, make them true again and give the values to each other, with exceptions, `finally` and shared arrays, at the safety level 2: each run gives the log and the reason of a model in stock Julia, with and without copies of small functions, and with a frequent or a rare search | the check of a `maintains`, the list of the touched values in `runtime/Machine.c`, the facts of a `catch` |
| `tasks` | 10 programs with tasks, locks, conditions, events, semaphores, channels, calls of `asyncmap`, scoped values and exceptions that one task gives another one: each call has the result and the order of stock Julia, at the safety levels 1 and 2, with and without copies of small functions, and with a frequent or a rare search. And the report of a random edit of 3 other programs names the changed function | `runtime/Task.c`, `compiler/Task.gl`, `library/task.gl`, `library/channel.gl`, `library/asyncmap.gl`, `runtime/TracedRun.c` |
| `repeats` | 10 programs with tasks, locks, semaphores, channels, calls of `asyncmap`, timers, random numbers and files run 10 times each with the clock and the files of a test. In half of the runs other work takes all processors, and in some the agent has another folder for temporary files and other rights for a new file. Each run gives the same values in the same order | `runtime/Task.c`, `runtime/TestFolder.c`, `runtime/Random.c`, `library/task.gl`, `library/channel.gl`, `library/asyncmap.gl`, `library/file.gl` |
| `files` | 20 series of 40 calls that make, change, read and ask for files, folders and links, with random paths and wrong ones among them: each call gives the same result or exception in Giulia, in stock Julia with the code of the library, and with the functions of stock Julia, and the same files stand there at the end. The calls also run with the files of a test, against stock Julia. Then 20 series of 60 actions on files that stay open: reads, writes, and moves of the position | `runtime/File.c`, `runtime/TestFolder.c`, `compiler/File.gl`, `library/path.gl`, `library/file.gl`, `library/stream.gl` |
| `memory` | 20 random programs that use the whole language: each call gives the same with no search, with the settings of the tests, with a search after each value, with a search at each check of the code, and with the normal start, and the result of stock Julia | the search, the moves, the checks, the run process |
| `queues` | 2,100 series of `push!`, `pop!`, `popfirst!`, `copy` and writes, for 21 types of an element with 0 to 40 bytes, in the settings of `memory`: each array holds what it holds in stock Julia | the arrays in the run process, the search |
| `questions` | 75 edits, of which some make and break cycles of calls, some change a field of an argument, some give a method a declaration, or a method or a function a set of restrictions, and some change the condition of a struct: each kept answer is equal to a new one, the rule of a set agrees with the facts of its method, the steps that can break the condition agree with the text of the method, each method that a call can select has the facts of the set of its function, the depth of the calls of each method and the bytes that a call makes are those of a second search through the calls, the code of a method with exact types selects no method and makes no box, and each summary stays the same when the functions get other names | the questions of the compiler, what an answer reads, the facts of a method, the sets of restrictions |
| `circles` | 200 programs of one function with several methods, a call of it with values of open types, and two functions that call it, each after eight histories of one to five edits that make and break circles of calls: the functions have the errors of a new program with the same text, in each order of the answers; and with other names of the types, the same functions have an error | the search for the answers of the compiler, the errors of a circle |
| `lost-types` | 25 edits that take structs with type parameters away, give them back, change the number of their type parameters, or make them abstract types or constants, while the program still has the questions about the exact codes for them: each kept answer is equal to a new one. For an answer in a circle, the reads outside of the circle and the members of the circle are equal, because the reads inside of it depend on the order of the questions | the questions of the compiler about a type that is gone |
| `struct-edits` | 25 edits of a struct that methods, structs and unions of the program name. An edit adds a field at the start, in the middle or at the end, gives a field another type, takes one away, or changes the order of the fields, the supertype, the type parameters, the constructor, or whether the struct can change. Some edits add or take away a method with the struct in its signature, or make the name a function and later a struct again: each kept answer is equal to a new one | the questions of the compiler about a type |
| `binder` | 1,500 edits: each name keeps its thing | the binder, the commands |
| `merges` | 1,000 edits, merges and edits from older programs: each part has the version that the rules say. An edit from an older program gives what the merge of the same edit gives. Some merges join two structs of one name, or methods whose types get the same name in two branches | the merge, the binder |
| `loads` | 200 edits: the files for git give the same program again, whatever program was there before | `save`, `load`, the files of a program |
| `queries` | 100 edits: `uses`, `list` and `compare` give what a search in all texts gives, and the open uses of a field have a method with a type parameter that an open call and an exact call reach | the queries, the texts that an agent sees |
| `texts` | 60 edits: a whole text that did not change changes nothing, and a changed one gives the program of this text | the binder, the text of a program, `set --whole` |
| `reports` | 3 faults in the compiler: the report names the changed function, or one that calls it | `explain` |
| `harmless` | a change without an effect in a quarter of the functions of the compiler whose text starts with `function`: the report of a broken test names none of them. The seed says which quarter, so four rounds in a row are all the rounds of this kind | `explain` |
| `executables` | 20 programs with a start function: each call of a file gives the output, the error output and the exit code of the same call with the code of the tests, and prints what stock Julia prints. Each second file has the code for each x86-64 processor. | the build, the run process, `runtime/Executable.c` |
| `executable-tasks` | 8 programs with tasks as in `tasks`, 15 series of 40 calls and 15 series of 60 actions as in `files`, each as an executable: each file writes what stock Julia gives, and leaves the same files | the tasks, the files and `runtime/Executable.c` |
| `executable-types` | 60 small programs with the library that call a type that only the run knows: the type of an open value, a type with braces that the run makes, and a type that a method names. Each is an executable, and it prints what stock Julia prints. A call of a type whose constructor is not in the file counts as a difference when Julia gives a value. 60 random tuple types, unions and list types have parts that only the run knows, such as `Tuple{Int,typeof(value)}`, and each one is the type that stock Julia makes | the blocks with the constructors in an executable, `server/ExecutableSlots.gl` |
| `builds` | 15 edits: a build after the delete of all code of the store gives the answer and the bytes of a build with kept code. After an edit that breaks the start function, the build gives the same error with and without the kept code, and the program from before the edit gives its file again. Most edits lead to a file. Then 15 edits and builds come with starts of the server between them: the file gives what the file of a new store gives, and `readers` has a row for each read of a state | the build, the code of the store, `collect`, the answers that a build and an edit share |
| `build-texts` | 30 edits of a program with many names and conditions, on two branches: new bodies, other fields, names that two definitions have, definitions that go away, and `collect`. A build that takes the names and the texts of the conditions from an earlier build gives the answer and the bytes of a build without them | the names and the texts in an executable, the kept builds of the store, `rename`, `collect` |
| `conditions` | 7 edits of a program with conditions, declarations and sets of restrictions in the server in the language. A run that checks each word of each set, of a method and of its function, gives each test the same outcome, so no method that the compiler accepted breaks its set. At each safety level each test gives the outcome of an empty store; at level 2 that of stock Julia, and at the levels 1 and 0 that of level 2 when no condition and no declaration ends it; the text of `show` comes back; and a merge of a new body with a new side statement of the same method has both. About one edit in seven changes a declaration `!outside_effect`, `same_result`, `outside_effect`, `!writes`, `writes`, `!throws`, `throws`, `!makes` or `makes`, or adds a call that reaches a C function, a print, one that changes a field of its argument or the memory of the run, or one that throws or catches an exception. Each exception that ends a test is in the list of the types that can leave this test | the conditions, the declarations of a method and their checks at level 2, the exceptions that can leave a method, the safety levels, the merge of the parts of a method |
| `again` | 50 edits as in `conditions`, where an edit that gives more than two tests no end goes back as in `agents`, and edits that add, change and delete methods of functions that are values, such as `measure`, `show` and `print`, and methods for the types of tuples: `test --again` gives each test its kept outcome with the same reason and names no change, and `test --again-outside` runs as many tests as `can_be_old_count` says. After some kept outcomes in the store became wrong, it names exactly these tests, and the right outcome takes the place of the wrong one | the kept results of tests, `test --again` |

The seeds start at 1000, or at `--seed <number>`. A round can take 120 s (`--limit`), a process can use 7,000 MB, or 8,000 MB for `harmless` (`--memory`), and a process ends
after at most 5 rounds. The exit code is 1 when a round found a difference, or did not end. When a
process ends in a round, this round has a fault, and another process does the rounds after it. A kind that uses the server builds it one time before its rounds, in a process of its own, and the line
`the server:` has the time of this build. The build needs almost 4 GB, also when no function changed, so such a kind needs a job with 5 GB.

A round with the same seed has the same random work each time, and its server gives the new things of a program the same long numbers. The rounds of three kinds can differ with the same seed.
`git-moves` stops its server and its clients at random times, `agents` lets many agents work at the same time, and the server of `tasks` takes its long numbers from the system. So for these
three kinds, a round without a difference does not prove that a fault is gone.

A random edit can miss what the kind compares: an edit that breaks the start function gives no file, so `builds` compares nothing there. So the
table of the kinds in [run-comparisons.jl](../../test/run-comparisons.jl) can name a count and its least mean for a round, and the comparison does not pass with a smaller mean.

The last line of a comparison has its memory: the most memory of a process, the number of processes at the same time, the least free memory of the machine, and how many processes
ended because the memory was full. The system or a program that guards the memory ends such a process, and the command then runs it again, at most two times. So a number over 0 there says that the kind
needs fewer processes at the same time, also when no round has a fault. A runner of GitHub has 16 GB for up to 4 processes.

Two rounds of `conditions` used 1,343 MB in a process, so a job with 5 GB is enough for a few rounds. But a random edit can make a test that fills the memory, and such a test has 4 GB before the run process
stops it. So many rounds of `conditions` or `again` need a job with 8 GB, also with `--processes 1`. `questions`, `reports` and `instances` need 4.6 to 6.5 GB for one process, and `harmless` needs up to 7.1 GB (`MEMORY_OF_KINDS` in [run-comparisons.jl](../../test/run-comparisons.jl)).

## The comparison with stock Julia by commands

The folder [comparison/](../../comparison/compare.jl) compares Giulia with stock Julia, and it uses only the commands of `giulia`. Run it after a change of the language, of its library or of the
machine code, or name its kinds in [the land](#the-land-on-github):

```bash
julia --project=comparison comparison/compare.jl                         # each kind with a few rounds: 7 to 9 minutes with 2 cores, and 3 GB
julia --project=comparison comparison/compare.jl language 1 --seed 1007  # one round of one kind
julia --project=comparison comparison/compare.jl --time 2400             # each kind for its part of 2,400 s, with at least one round
julia --project=comparison comparison/compare.jl reader --time 300 --processes 3  # in three processes, each one with a server and seeds of its own; only the first one runs the chosen programs
julia --project=comparison comparison/compare.jl reader --land --processes 3  # the rounds of a land, which are the same ones in each run
julia --project=comparison comparison/compare.jl library --land --processes 3 --part 1/2  # one half of these rounds; only the first part runs the chosen programs
julia --project=comparison comparison/compare.jl julia-tests             # the tests of Julia: 20 to 45 minutes with 2 cores by an estimate, and 3 GB
julia --project=comparison comparison/compare.jl julia-tests --only core:3153  # one check of core.jl, with its program and the answer of Giulia
```

| Kind | The chosen programs | A round | Time of a round |
| --- | --- | --- | --- |
| `names` | the names that no function can have, and the order of the operators | none | |
| `reader` | chosen texts, and the slots of methods with type parameters | 11,000 random texts: the reader and the parser of Julia accept the same texts and give the same trees | 4 s |
| `printer` | the texts of the compiler, of the programs of the language, and of each layout at each place | 60 random programs and 1,260 texts with another layout: the reader and the parser of Julia read the same program from the printed text, and no comment is lost. Each note has the same node, kind and text; the order of the notes of two nodes has no meaning | 6 s |
| `language` | the tests of the language in Giulia, which stock Julia runs too; each call of the program `LanguageProgram.gl`, in an executable and in an instance; programs with conditions, restrictions and declarations; and the summaries of random programs, also with faults that the check must find | 20 random programs with 6 calls each, 20 programs of objects, some of them with exceptions, `Ref`, scoped values or tasks, and 5 programs with cycles of calls: the results and the exceptions are those of stock Julia, and the compiler selects the method that `which` of stock Julia gives. What the summary of a method says holds in the run of stock Julia, and so do the depth of its calls and the bytes that it makes | 25 s |
| `tests` | the programs of the tests that [program-groups](../../test/program-groups) names: stock Julia runs their tests, and each one ends as the test in Giulia says | none | |
| `library` | each character | 1,250 calls of each function of the folder `library`, and 10 random programs that call them, and 25 random bodies that give them collections and texts of many types, also lists with `missing` and `Union{}[]`: Giulia, stock Julia with the code of the library, and the functions of stock Julia give the same results | 100 s |
| `types` | programs with branches that never run, with keywords, and with arrays; methods for each value that are ambiguous for an array; and the requests of `RequestTest.jl` | 4,000 random changes of a program: stock Julia finds the same types of the results for each one that the compiler accepts | 1 s |
| `code` | an example, large structs, and structs without data | 20 random programs: 5 calls of each function give the values of stock Julia, in an executable and in an instance | 6 s |
| `compiler` | the source of the compiler, the program of the language, and a text with errors | 20 random programs, and 2,000 random changes of definitions of the compiler: the machine code of the compiler and its source in stock Julia read, print and check them in the same way, and make the same text for LLVM | 6 s |
| `commands` | none | 18 random functions, all of them in an executable or all in an instance: commands with values in their words, chains of programs, conversations with a program and with a connection through a port or a path, up to 600,000 bytes between tasks, signals, tasks that wait at a `close`, and the environment. Each action gives one line with its result, its end or its exception, and stock Julia gives the same lines | 25 to 55 s |
| `julia-tests` | a small test file with known answers, and each check in the tests of Julia for the language, each one as a program of its own | none | |

- **How it works:** it starts a server with a new store from the seed, puts [CompilerAnswer.gl](../../comparison/CompilerAnswer.gl) into a branch with the compiler, and builds an executable that answers questions about texts and about a program. The start and the
  build need about 30 s with 2 cores. The process of this executable stays open for the whole run.
- **How a random program runs:** [ProgramRun.jl](../../comparison/ProgramRun.jl) gives the program a start function that calls one of its functions. The argument comes from a file and the result goes into another one, so both can have any byte and any size. An executable
  calls the methods for a value of an open type itself, and an instance asks its run process for the method. So the two ways test different code. The draw of a round chooses the way for a program of `language`.
  When the program throws a value, an executable writes the text of its `showerror`, and an instance prints the value. Only the answer of an instance has the type of a thrown tuple.
- **Which kind to run:** `names`, `reader` and `printer` after a change of the reader or of the printer; `types` after one of the checker; `language` and `code` after one of the checker, the summaries, the selection
  of a method, the machine code or the run process; `library` after one of `library/`; `compiler` after one of the machine code; and `commands` after one of `command.gl`, `process.gl`, `pipe.gl`, `socket.gl` or `environment.gl` of the library, or of the tasks.
- **What a round of `language` checks beside the results:** each method that makes no value declares it, and each other one declares its bytes when the compiler knows them, so a run ends when a method made
  more. The machine code of each method takes memory only where this fact says so. Stock Julia checks after each call of a method that the result and the objects of the arguments hold only what the
  summary says, that nothing else refers to a fresh result, and that no more calls wait inside the call than its depth. A call that stops for two methods without a winner where Julia finds one
  counts as a `no_winner`, and one that needs an operation that only Julia has as `limited`. Both are no difference. An instance also stops a call that needs a type which the code of its run does not name,
  because its program can change. This stop counts as `limited` too, and the call then runs in an executable, which makes the type. A difference there counts.
- **What a round of `commands` leaves out,** because the two systems differ there for a known reason: `pwd` without a folder, because an instance runs in the folder of its store; a signal to a chain such as `sleep 50 | cat`,
  because `cat` can end through its input before its own signal comes; and in an instance, a task that did not end at the end of the function.
- **The checks of the memory:** each process of Giulia in the comparison, also the server, runs with [the settings of the tests](../package/runtime/memory.md#the-settings-of-the-tests).
- **The definitions of other folders:** it takes the random programs and the rules of the comparisons out of the files of `test/` by their names ([Definition.jl](../../comparison/Definition.jl)), and the checks of the conditions in stock Julia from
  `src/ConditionChecks.jl`. When a branch deletes one of these definitions or gives it another name, `NamesTest` fails and says
  which name is missing.
- **A difference:** the output has the program and both results, and a line `repeat:` with the command that repeats the round. The exit code is 1. A job of [the night](#the-run-of-each-night) runs all kinds.
- **What a land tests:** the chosen programs, and a fixed number of rounds with the same seeds each time (`--land`, the field `land` in [compare.jl](../../comparison/compare.jl)). So an entry of the queue does not
  fail for an old fault that only another seed shows. The last line of a process has the number of its rounds. On a slow machine, no round starts after 600 s. The job then passes, and a warning on the page
  of the run says which seeds did not run.
- **Before the land of a branch that changes the library or a comparison, run the same rounds here:** `julia --project=comparison comparison/compare.jl library --land --processes 3`. For `library` these are 18 rounds with the
  seeds 1000 to 1005, 4000 to 4005 and 7000 to 7005. A test file can not replace them, because it runs stock Julia with `optimize = 0` and makes fewer calls. When an entry was red, read each round of the log: two rounds can have
  two faults.
- **What a land does not test:** new seeds. Only [the night](#the-run-of-each-night) looks for them, with other seeds each time and three processes for 40 minutes for each kind. It opens an issue for a difference.
- **The tests of Julia:** `julia-tests` measures how much of the language of Julia Giulia has. It runs alone and only by its name, and GitHub runs it [each night](#the-tests-of-julia-in-each-night). Stock Julia cuts each check out of its
  test file with the definitions that it needs, and runs it and its opposite. A check counts when stock Julia passes it, and it is about the language and not about the implementation of Julia. Giulia
  then gets the same text. The folder `build/julia-tests` has the results: `report.md` with the two numbers, the checks of each file, and the reasons why Giulia refuses a check with the plan that changes
  this; `record.tsv` with a line for each check; and `night.tsv` with what a night keeps for the next one. Two runs of the same commit write the same report and record. A low number is no fault. The run fails
  when a check gives another answer than in Julia and `KNOWN_DIFFERENCES` in [TestLists.jl](../../comparison/julia-tests/TestLists.jl) does not name it, when a check stops the server with a fault, when an entry of a list there fits no
  check any more, or when a check of the small test file does not give its known answer. When a difference is wanted, add the check to the list with the place in the documents that describes
  it. `IMPLEMENTATION_CHECKS` in the same file names the checks that only a person can see to be about the implementation.
- **What it does not compare:** the test `test_language_fail_deep_calls`, because stock Julia has another rule for a full stack ([language.md](../package/compiler/language.md)).

## The faults

A test is only worth something when it fails for a wrong program. [run-faults.jl](../../test/run-faults.jl) puts one fault after the other into
the code, runs the test files that you name, and shows each fault that none of them found:

```
fault 18 was missed: get_thing_name(BoundProgram, Int), compiler/Edit.gl:59
  -     if thing.name == 0
  +     if thing.name == 1
156 different faults: 131 found, 25 missed, 69.9 s with 7 processes
  BinderTest found 131: 130 failed, 1 over the limit of 2145 MB of memory
  StoreTest found 0
```

- **`random 200 --in Binder,Edit -- BinderTest StoreTest`** takes 200 random faults in two files of `compiler/`. A fault is another word, another number or a
  line less in a function. Its number is its seed, so the same command gives the same faults until the source changes. `random --only 18,44` with the same
  files runs two of them again. The last line says how many of the found faults end at a broken condition of the compiler, and where this condition
  is: in the function with the fault, in one that calls it, in one that it calls, or in another one. The files get a fault in the order of the command, and the
  first one that finds it ends its tests. So the line of a later file also has the numbers of its faults, which each file before it missed.
- **`random 200 --in Reader -- TestProgramTest`** gives the faults to all tests in Giulia, also those of `ReaderProgramTest`, as the next paragraphs say.
- **`listed faults.txt -- TestRunTest`** takes the faults of a file, for the server and for the C program. The head of `run-faults.jl` shows its form. Each of these faults
  gets a copy of the project, which is built. A test file that starts a server builds it in each copy, so a copy without a fault gives the limits of the files here.
  Such a file needs more than the 3,000 MB that the command allows, so give it `--memory 6000` and one process.

- **`report 30`** takes 30 random faults in each part of the compiler, such as the reader or the merge, and runs the test files of this part.
  `COMPILER_PARTS` in [run-faults.jl](../../test/run-faults.jl) has the parts, and each file of the compiler needs its place there. The answer has the form
  of Markdown. A missed fault does not change the exit code of a report. With `--time 2700`, the report ends after 2,700 s: each part gets the same share of the time that is
  left, and says how many of its faults have no result. The seed says which part comes first. The exit code is 1 when no fault has a result.

A random fault needs no build. The command compiles the changed functions once, and the process of a test gets their machine code in place of the real one. This
process does one test file with one fault and ends, so a fault can not change the result of the next one. A server that a test starts as
a process of its own does not have the fault. The command builds this server before the first fault, because a build in a process with a fault gets the fault.

**The tests in Giulia** run in a server, so a random fault goes into them as an edit. One server without the fault holds two branches: the compiler with its tests, and
the program of the server.

1. The first branch gets the fault, and the server runs the tests that the changed function reaches. The compiler is a program there, so its tests run its code with the fault.
2. If all of them pass, the second branch gets the fault, and `giulia write-seed` gives a server that has the fault. This server runs the
   language tests and the full-stack tests, so a fault of the machine code shows in their results.

The answer says which of the two found the fault: `by the tests of the compiler`, or `by the server with language-tests`.
A fault can make the compiler ask for memory without an end. So the command ends each process of these servers that uses more than 1 GB, and the tests then find the fault.

First, the command runs the test files without a fault. This also gives their limits: with a fault, a file can take five times as long and 10 s more, and two times the
memory and 200 MB more. A fault that passes a limit, or ends its process, counts as found. Some faults change nothing that a program can
see, such as `> 0` in place of `!= 0` for a count. A missed fault is a question to the agent, and not always a missing test.

## The measures

[run-measures.jl](../../test/run-measures.jl) measures the server in the language with the real commands of an agent, in a program of 10,000
functions, and the executables that `giulia build` makes. The table [record.tsv](../../measure/record.tsv) has one row for each number: its unit,
its kind, its limit, its step and its record.

- An `exact` row has a number that the same commit gives again: the instructions of a request or of a run, a count, a size in bytes. The counter
  [ProcessCounts.c](../../measure/ProcessCounts.c) counts the instructions of the server and of each process under it. An exact run gives
  the server and each executable fixed addresses, because some work costs more with some addresses, such as a call that selects its method
  when the program runs. It does six parts of the groups at a time, because other work does not change a count of instructions.
  With fixed addresses a commit gives the same number each time. But a change of the code moves addresses, so a row can also change by a work that
  the commit did not touch. The types that a run makes are the one known case: a table with one type at each place would cost a program of the
  editor 3.5 % more with some addresses. The table has two types at each place, so this does not occur
  ([runtime.md](../package/runtime/runtime.md)). The server and the programs of `measure/` make no type when they run.
- A `time` row has a time, a ratio of times, or a memory that depends on the moment of the look. Other work on the machine changes it, so it has
  only a limit.

| Command | What it does |
| --- | --- |
| `julia --project test/run-measures.jl exact` | the exact numbers, with few runs. Each exact row must be within its step of its record. |
| `julia --project test/run-measures.jl times` | each number, with many runs. Run it on a quiet machine. |
| `julia --project test/run-measures.jl report` | each row, with its limit, its record and the values of the last 30 days |
| `julia --project test/run-measures.jl record <measure>...` | the newest exact value of this commit becomes the record of the row |
| `... record <measure>... --reason <text>` | the same for a worse value, or the reason of a row of a time |
| `... record <measure>... --reason <text> --owner` | the same for a value that is worse than the record on `main` by more than 2 %, with the word of the owner |
| `julia --project test/run-measures.jl record --new` | the record of each exact row that has none, such as a new row |

The instructions of a request and its time are the median of its runs. The server still works after an answer: the process of a request ends,
and a holder searches for free memory after 100 ms without a request. So an exact run waits before each counted request until the server is quiet.

The first edit of a program with 10,000 functions needs up to 19 s of processor time. So the parts that do not measure this edit start with a copy of one store that
has the program. Their holder loads the program from the store.

`--only <group>` runs one group, such as `cycles`, `git` or `executables`; the help of the command names each group. The group `programs`
builds each program of [measure/](../../measure/) and gives the cost of a round: that of a run with 2R rounds, less that of a run with R rounds,
divided by R. A run of the times also runs each program in stock Julia, and compares the processor time and the memory of the two systems. `Hanoi.gl` prints
lines and also has a version in C, `Hanoi.c`, so it has a ratio against C too.
`SetHits.gl` and `SetMisses.gl` read the group `set.gl` of the library in Giulia, and use the `IdSet` of stock Julia there. `DictionaryCopies.gl` also reads
`pair.gl` and `dictionary.gl`, and uses the `Dict` of stock Julia.
[MeasureProgramTest.jl](../../test/MeasureProgramTest.jl) checks that each program writes the same lines in each system. The group `disk` gives
the bytes of the seed in git, of `giulia`, of the small run process in it, and of a store after a fixed list of edits: the pages of its database
and its code files, without the log of SQLite. Five groups give only times, so `exact` leaves them out: `server-memory`, the
memory of the server between two requests; `idle-server`, the processor time of a server in 60 s without a request; `clone`, the first start of a
clone from the seed; `long-chain`, the longest chain of calls that the compiler checks; and `work`, all test files in 8 processes and a build of
the server into an empty folder. Run `exact` in a job with 4 cores and 8 GB, and `times` in a job with 8 cores. The server splits a
compile among the processors that it can use, and each more compile process counts more instructions. So `exact` gives each server 4 processors, and
stops when the job has fewer. In a job with more cores each server still gets 4.
The server of the rows `from the edit to its results` has one processor. With 4, one to three compile processes got a function of this small edit, and each one costs 5.9 million instructions, so the same commit gave three
values. With one processor, these rows count the work of the edit, and they do not show when the start of more compile processes becomes more expensive. The rows of the builds have 4 processors and show it.
The group `work` runs the test files, so its job needs 24 GB. Each result goes into the history
`~/.local/state/giulia-measures/history.tsv`, with the commit, the load of the machine and the configuration: the processor and the versions
of LLVM, the C compiler, the C library and Julia. The variable `GIULIA_MEASURES_HOME` puts the history into another folder. An exact value of
another configuration is not compared with the record. The exit code is 1 when a rule of the table does not hold, when a result has no row,
or when a measure finds a fault in the work of the server, such as a rename that compiles a function.

### Before a land

The exact run is the guard of the numbers before a land, as the test files are the guard of the results
([decision 126](../design/architecture-decisions.md#126-a-measure-is-a-row-of-one-table-in-git-and-an-exact-row-keeps-its-record)). A branch needs it when it changes the
compiler, the server, the run process or the library.

1. Run `julia --project test/run-measures.jl exact` in a job with 4 cores and 8 GB. It takes about one minute.
2. If a value is better than its record by more than the step, write the new record: `run-measures.jl record <measure>`. Then the gain stays.
3. If a value is worse than its record by more than the step, correct the change. If the loss is the price of the change, write
   `record <measure> --reason <text>`. A loss of more than 2 % against the record on `main`, or one that goes over a limit which holds on `main`, needs
   the word of the owner first, and then `--owner`. The losses of one branch count together.
4. The end of the run lists each record that the branch makes worse. Name these records and the gains in the report of the land.
5. A merge of `main` into the branch needs no second run. But a conflict in `measure/record.tsv` says that two branches moved one number,
   so measure the merged code again and write the record of the merged code.

The group `instances` measures the limits of [the plan of the tools](../../plan/done/the-tools-of-an-agent-are-functions.md#11-the-proof-and-the-measures):
a request in an instance with 100 MB and with 1,000 MB, the memory of a new instance, and an edit of 100 definitions by code against `set`. The group
`queries` measures its queries.

### A time on a busy computer

Other work on the computer makes a run slower, and it changes from minute to minute. It can also use so much power that the clock of all processors falls, and then a run needs about twice the time. So two runs one after the other do not show a small gain. Compare the two sides in this way:

1. Look at `grep MHz /proc/cpuinfo` before a measure of time, and again while the program runs. Write the clock beside the seconds. A processor without work can show a low clock too, so the clock of the processor that runs the program counts.
2. Start the program of both sides at the same time, each one on a processor of its own (`taskset -c <processor>`).
3. Do it again with the processors exchanged, because one of them can share its core with other work.
4. Compare only the two runs of one pair, and give the gain in percent. The seconds say nothing about a quiet computer.
5. Check that both sides give the same result, such as the same states of the store.

On 2026-12-27, a check of the whole ProjecturEd took 102 s, 173 s, 176 s and 191 s with the same code. The first run was before the clock fell from up to 5.2 GHz to about 2.2 GHz, and the other three were after it. Two such pairs gave 13 % and 17 % for [decision 282](../design/architecture-decisions.md#282-a-search-fetches-the-next-values-before-it-follows-them).

## The tasks for agents

[test/agent-tasks/](../../test/agent-tasks/) has ten tasks that compare two ways of work of an agent: with the tools of Giulia, and with text files and Julia. All tasks
use one program, a small shop in `program/`, alone or as a part of a large program. The folder of a task has two files: `task.md` is the text that the agent gets,
and `Task.jl` has the start, a solution, some wrong solutions and the requirements. The check runs the program of the agent in stock Julia, so it is the same for both
ways.

`julia --project test/check-agent-tasks.jl [--program large] [<task>...]` checks the tasks without an agent. For each task, the check must refuse the start
and each wrong solution, and it must accept the solution, also in the text that Giulia prints. The start and the solution must have no error in Giulia, and the same
tests must fail at the start in Giulia and in stock Julia. Each task has a process of its own, and so has each wrong solution. The command needs two to three minutes
for the shop, and 13 minutes for the large program with one process. It is not a part of `runtests.jl`.

A task in the large program needs up to 7 GB of memory. The server keeps a process for each version that it holds, with 0.4 to 1 GB each, and the process that compiles
and tests a changed version needs up to 2 GB more. `--processes 1` does one part at a time.

An agent that solves a task must not see this folder, because `Task.jl` has the solution.

**The large program** has 1.65 MB, 7,255 definitions and 2,914 tests. It is the shop and 66 other areas of the same company, such as vehicles, suppliers and rooms.
[LargeProgram.jl](../../test/LargeProgram.jl) writes the areas, so the repository does not have their text:

- [areas.txt](../../test/agent-tasks/areas.txt) is the table: for each area, the names of its thing, its fields, its states and the steps between them.
- [area-parts.txt](../../test/agent-tasks/area-parts.txt) has the text of the functions and tests of an area, with `{thing}` in the place of a name. Many functions have
  two or three forms that do the same, and an area gets one of them.
- An area can use the things of other areas, up to four areas together. All of them use the texts of the shop, and some use its money, its days and its customers.
- The generator computes the expected value of each test from the sample values and not with the text of the functions.

In `Task.jl`, the part `large` says what is different in the large program: the changes in the areas in each version of the start, the areas in the solution, and more
wrong solutions. The tasks 1, 2, 5, 6 and 8 have more places in it, and the tasks 3 and 10 have more changes in their history. The check runs only the tests that
reach a change, because all of them need more time. In task 3, many tests of the areas fail too, because they use the function with the fault.

`julia --project test/run-agent-tasks.jl` lets agents solve the tasks. `--agent` says who solves them:

- **`--agent solution`** uses no model. Claude Code runs, but a script in the process of the command answers its requests, and puts the solution of each task into
  the program. So this checks the whole way of a run in less than a minute: the start, the sandbox, the tools, the count and the check. Each task must be solved, and no
  request can have an error.
- **`--agent claude --runs 5`** uses a model. **It starts Claude Code with the login of the account** one time for each task, way and run, and it uses the limits
  of this account. The head of the file has the options.

`--program large` gives the agents the large program. To store it in Giulia takes half a minute, so the command prepares a store for each task one time, and a run gets a
copy of it. A run needs up to 4 GB of memory, and `--processes` says how many run at the same time.

An agent gets the text of its way of work, the rules ([both.md](../../test/agent-tasks/ways/both.md)) and the task. With the tools, the text is the guide that each user gives
to an agent ([agent-guide.md](agent-guide.md)), and then the points of this program ([tools.md](../../test/agent-tasks/ways/tools.md)). With text files, it is
[files.md](../../test/agent-tasks/ways/files.md). It gets no setting, no instruction and no memory of the person who starts it. Both ways have the same
tools of Claude Code: the shell, and the tools that read, write, change and search files. The file tools reach only the folder of the run, and each shell command
runs in a sandbox without a network and without the home folder. The command prints a row for each run and a table with the medians, and keeps the lines of each agent.

With two or more runs in both ways, the command also compares the ways. For each number, it prints the ratio of the tools to the files as a geometric mean over the
tasks, so each task has the same weight. The interval of 95 % comes from 10,000 new samples of the runs. When 1 is in the interval, no difference is shown. For the
solved runs, Fisher's exact test says whether one way is less safe.

## The variables of the tests

| Variable | What it does |
| --- | --- |
| `GIULIA_SETTINGS` | the settings of the compiler for a test file, such as `copy limit=0` |
| `GIULIA_TEST_SERVER` | the path of the server that a run of all files built before the test files |
| `GIULIA_CHECK_MEMORY`, `GIULIA_SEARCH_EACH`, `GIULIA_MOVE_ALL` | the settings of the search for free memory, which `Setup.jl` sets |
| `GIULIA_SEARCH_IN_SERVER` | with `1`, the servers of `CloneTest`, `RunCodeProgramTest`, `RunCodeBuildTest` and `NewValueTest` also get `GIULIA_SEARCH_EACH`, as in [the run of each night](#the-run-of-each-night). Without it, `CloneTest` needs 54 G instructions less, and the merge and the build of a program with the compiler 69 G |
| `GIULIA_SEARCH_EACH_CHECKS` | a search at the checks of the code, for the test of the checks and the random comparison `memory` |
| `GIULIA_TEST_ARENAS` | a file. Each program that a test compiles and runs gets an [arena](../package/runtime/memory.md#the-open-arenas) around nearly each of its methods, and the file gets a line with the number of these methods. The results must stay the same. A test of the names or the count of the called methods fails with it. |
| `GIULIA_SEED` | gives the server in the language the random numbers of the server in Julia, for the comparisons |
| `GIULIA_LATE_CODE` | lets the tests of a program wait for the machine code of a function at its first call, for the comparison `late-code`. A server of the tests takes it from the environment, so a test file can also run with it. |
| `GIULIA_ORDER_SEED` | mixes the order in which the server in the language finds its answers, for the comparison `work-orders` |
| `GIULIA_EXECUTABLES` | a folder into which the comparison `executables` writes each file and each call |
| `GIULIA_MISSING_FORM` | with `stop`, a missing form ends an executable, as it ends a test. `run_executable` and the comparisons of executables set it |
| `GIULIA_TEST_POINTS` | the points at which a build of `giulia` for the tests stops an instance |

The tests of the holders and of the instances also set variables of the server, such as `GIULIA_HOLDERS`, `GIULIA_HOLDER_PAUSE` and
`GIULIA_INSTANCE_PAUSE` ([server.md](../package/server/server.md#the-variables-of-the-environment)).

## Limits of today

- The tests need Julia, because the helpers compare each result with stock Julia, and because the Julia package builds the server for them.
  Step 5 of [the plan](../../plan/pending/the-system-needs-no-julia.md) changes this.
- A test file can not run inside the store as a program of the language yet.
- A machine where `bwrap` can not make a container skips the container test of `BuildTest`, and a machine without `libSDL2-2.0.so.0` skips `WindowTest`.
- A machine that can not count instructions checks no limit of instructions.
