# The system is as good as Julia, and a guard keeps each gain

> **Status (2026-12-22):** written after a discussion with the owner, who made decisions 1 to 3 of section 2 on 2026-12-20. Approved by the
> owner on 2026-12-20 ("yes, approved, commit it and start step 1"). Steps 1 to 4 are done (sections 15 to 18). Step 5 is in work (section 19). The decisions that section 2 marks as
> proposals are the assistant's, and the owner approved them with the plan.

## 1. The goal

The owner, 2026-12-20: "Your task is to optimize the giulia project: optimize the compiler and the compiled programs for execution speed, memory
consumption, binary size, CPU utilization, latency for requests, etc. you name it. Let's create a plan for the optimization goals, the various
measurements, tracking measurement results, setting up gaurds, etc."

**The problem.** A change can make Giulia slower or larger, and nothing shows it:

- The plans hold about 100 measured numbers, and [probe/](../../probe/) holds about 75 probes. One command checks limits:
  [run-measures.jl](../../test/run-measures.jl), with 15 limits of the cycle of an agent. Each other number is text in a plan.
- No file keeps the results of a measure over time. No guard runs a measure. An agent starts each one by hand.
- The requirement [GR-FAST-CODE](../../documentation/requirement/accepted-requirements.md#gr-fast-code) says that a program is as fast as the
  same program in Julia. One number shows it, of 2026-12-17: the compiler compiles itself in 0.6 to 0.7 times the time of Julia. No command
  repeats this measure, and the run process changed after it.

This plan answers one question:

**How does each number of the system get a target, a command that measures it, a record and a guard, and how does the work then reach the targets?**

| What the owner asked for | What the plan gives | Section |
|---|---|---|
| "the optimization goals" | A target for each number: stock Julia, a fixed limit, or the record. | 5, 6 |
| "the various measurements" | One table of the measures, and one command that runs them. | 4, 5 |
| "tracking measurement results" | A record in git, a history of each run, and a report. | 4, 8 |
| "setting up gaurds" | A guard before each land, and a guard of each day. | 7, 8 |
| "optimize the giulia project" | Rounds: each round removes one cost, and the guard keeps the gain. | 9 |

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The target: "as good as Julia, then rounds without a fixed end". First each limit holds, and each program of the measure needs at most the time and the memory of stock Julia. Then each round removes the largest cost that a profile shows. | the owner, 2026-12-20 |
| 2 | The programs of the measure: "this should be self-contained and not depend on projectured editor, so it's option B but we can also use performance measurements from stock Julia". Option B is the compiler of Giulia, and about 10 small programs that we write, each for one kind of work. | the owner, 2026-12-20 |
| 3 | The guards: "both, exact numbers before each land and times daily". | the owner, 2026-12-20 |

The other decisions are proposals of the assistant.

| | Proposal | Rejected |
|---|---|---|
| P1 | The performance suites of stock Julia are a source for the small programs: the micro benchmarks of Julia, `BaseBenchmarks.jl` and `GCBenchmarks`. Stock Julia runs each program, and gives the number that Giulia must reach. This is the reading of the second half of decision 2. | Only programs of our own design. |
| P2 | A measure is a row of one table in git, `measure/record.tsv`: its name, unit, kind, limit, step and record (section 4). | Numbers in the text of the plans, as today. |
| P3 | An exact number is a count of instructions in user mode, a size in bytes, a size of memory in kB, or a count. Each other number is a time. | Times before a land: a time moves with the load of the machine. |
| P4 | The record of an exact number is in git, and it moves in one direction without a word (section 7). | A run of `main` beside each branch, which takes two times as long. A record outside of git, which a branch can not show in its diff. |
| P5 | The cost of a program is the difference of two runs, with `R` and with `2R` rounds of the same work. The start and the compile drop out, in both systems (section 6). | A clock inside the program. A harness that only Julia has. |
| P6 | "As good as Julia" is a rule about the processor time and about the memory, which the run of each day measures. The count of instructions keeps the state between two such runs. | The count of instructions as the target: two programs with equal counts can need different times. |
| P7 | The history of the results is outside of git, in `~/.local/state/giulia-measures/`. | A file in git, which each land changes and each merge must join. Notes of git, which the usual commands do not show. |
| P8 | The run of each day waits for a quiet machine. A result under load goes into the history, and no guard compares it. | A fixed hour without a look at the load. |
| P9 | The run of each day writes a finding as text, and starts no agent. A round starts from the report (section 9). | An agent that the timer starts. |
| P10 | The order of the rounds: a finding, then a limit that does not hold, then a program that is slower than Julia, then the largest cost of a profile. | A list of optimizations that is fixed today, before a profile. |
| P11 | A plan that states a limit adds its measure to the table in the step that builds it. A plan that adds a part of the language adds a program for it, or a part of one. | This plan takes over the measures of each other plan. |
| P12 | A new requirement, `GR-KEPT-GAIN`: a measured number does not get worse without a decision. | The rule only in the testing guide. |

## 3. What exists today

- **One command with limits.** `julia --project test/run-measures.jl` measures 15 numbers with a real server and the real commands, and its
  exit code is 1 when a limit does not hold ([testing-guide.md](../../documentation/guide/testing-guide.md#the-measures)).
  [executable-measures.jl](../../probe/executable-measures.jl) measures six numbers of the executables.
- **No record and no guard.** The repository has no file of results, no timer and no CI.
- **The machine.** Many agents work on it, and its load moves between 3 and 30 on 32 hardware threads. `perf stat` counts instructions here.
  A small C program, 20 runs at a load of 11: the count of instructions differs by about 20 of 4,000,131,650, and the time by 0.3 %.
- **The compiler.** LLVM runs `verify,default<O2>` for each function alone, and a function holds a copy of each small function that it calls.

Four limits do not hold in the plans today. They are the first work of the rounds.

| What | Limit | Value | Source |
|---|---|---|---|
| `giulia save` after an edit, 10,000 functions, in a copy of a holder | 50 ms | 159.3 ms, a probe of 2026-12-18 | [the plan of the holders](../done/a-holder-keeps-the-program-of-a-branch.md#7-what-step-1-gave) |
| from a failed test to its report, 10,000 functions, in a copy of a holder | 100 ms | 175.2 ms, the same probe | the same |
| the processor time of a run of the compiler, after the memory work against before | 5 % more | 22 % more: 118.8 ms against 97.7 ms, 21 runs. The owner accepted it on 2026-12-19. | [the plan of the memory](the-program-gets-its-memory-back.md#16-the-design-of-step-2) |
| the size of the seed in git | 1 MB | 1,745,467 bytes on 2026-12-20 | [the plan of the system without Julia](the-system-needs-no-julia.md#6-the-proof-and-the-measures) |

When this plan started, nobody had measured the two request numbers after the holders landed, the disk space of a store
([store.md](../../documentation/package/server/store.md)), or the use of the cores by a compile. Steps 2 and 4 give them rows (sections 16 and 18).
The pauses of the search for free memory have numbers only from a C probe.

## 4. The things

| Thing | What it is | Where it is |
|---|---|---|
| a measure | one number about one piece of work, with its target | a row of `measure/record.tsv`, in git |
| a result | the value of a measure for one commit, in one run | a line of the history, outside of git |
| the record | the accepted value of an exact measure | the column `record` of the row |
| a finding | a time that got worse, with the commits between the last good run and this one | a file of the history, until a round closes it |
| a round | one change that removes one cost | a branch, and a row of the table in section 9 |

**A row of the table.** The values of the two rows are real: the first one is of 2026-12-19, and the second one is the probe of section 3.

```
measure                                      unit     kind    limit    step    record    reason
the executable that gives a number           bytes    exact   60,000   1 %     49,243
`giulia save`, 10,000 functions              ms       time    50       10 %              open: does not hold on 2026-12-20
```

- **kind** is `exact` or `time` (P3). The guard before a land reads the exact rows. The run of each day reads all rows.
- **limit** is a fixed bound, or empty. A measure against stock Julia has the unit `times Julia` and the limit 1.0.
- **step** is how far a new value can be from the record without a word. Step 1 of this plan gives the step of each unit.
- **record** is the accepted value of an exact row. A row of the kind `time` has none: its reference is the least median of the last seven
  quiet runs in the history.
- **reason** is empty, or it says why a limit does not hold or why a record got worse, with the date and the source of the decision.

The head of the file names the configuration of the record: the processor, and the versions of LLVM, of the C compiler, of the C library and
of Julia. A count of instructions holds for one configuration. On another one, the command says so and compares nothing.

**A line of the history** has the time, the commit, the branch, the measure, the value, and for a time also the count of runs, the least and
the largest value, and the load of the machine. The record in git says what is accepted. The history says what each run gave, also inside the
step, so a report can show a number that moves a little with each land.

## 5. The measures

The table names each number that the plan measures. Steps 2 to 4 give each one its row.

| Subject | Exact numbers, before each land | Times, each day |
|---|---|---|
| a program of the measure (section 6) | the instructions of a round; the memory of the work; the bytes of its executable | the processor time of a round against stock Julia, limit 1.0; the memory of the work against stock Julia, limit 1.0; the longest pause of a search for free memory |
| the compiler | the instructions and the memory when it compiles its own source, as an executable; the bytes of this executable and of its machine code | the same work against stock Julia, which runs the same source, limit 1.0; the first build of the compiler as a program, limit 2 s; how much of the cores this build uses |
| a request to the server | the memory that the server, one more run process, one more compile process and one more process of the tests have alone; the copies of the machine code in memory; the instructions of the server and its processes for a fixed list of requests, if step 1 shows that this count is exact | the 12 times of `run-measures.jl` with their limits: the cycle of an edit, the report of a fault, a rename, an edit of an older program, `save`, `load`, the queries, `set --whole`, an edit that no test reaches; the processor time of a server without a request in 60 s |
| the disk | the bytes of a store after a fixed list of edits; the bytes of the seed in git, limit 1 MB; the bytes of `giulia` and of the small run process | |
| the start | the instructions from the start to the end of the executable that gives a number | the same in ms, limit 1 ms; the build after an edit of one function, limit 50 ms; the first start of a clone from the seed, limit 20 s |
| the work on Giulia itself | | the time of all test files on 8 cores; the time of the build of the server |

The limits in this table are those of the plans that made the measures. This plan changes none of them.

## 6. The programs of the measure

A program of the measure is one file of the language in `measure/`. Stock Julia runs the same file. The parts that each program shares, the
count of the rounds from the command line and the print of the number, are in `measure/Rounds.gl`, and both systems read it first. Each program has one function that does
the same work a given number of rounds, and gives a number that depends on each result. The number must be equal in both systems, so a
program that computes another thing in Giulia fails its test.

**The cost of a round (P5)** is the cost of a run with `2R` rounds, less the cost of a run with `R` rounds, divided by `R`. The start of the
process and the compile in Julia are equal in both runs, so they drop out. **The memory of the work** is the largest memory of a run with `R`
rounds, less that of a run with no round. Step 1 checks both rules with two programs before the others are written.

| | Program | Kind of work | Model |
|---|---|---|---|
| 1 | `Fibonacci.gl` | calls of a small function | the micro benchmarks of Julia |
| 2 | `Quicksort.gl` | reads and writes of an array | the micro benchmarks of Julia |
| 3 | `Mandelbrot.gl` | floats in a loop, with a struct of two floats | the micro benchmarks of Julia |
| 4 | `Bodies.gl` | floats in the fields of structs that change | `BaseBenchmarks.jl` |
| 5 | `Fannkuch.gl` | whole numbers and small arrays | `BaseBenchmarks.jl` |
| 6 | `MatrixProduct.gl` | three loops over arrays of floats | the micro benchmarks of Julia, with the loops in place of the library call |
| 7 | `BinaryTree.gl` | many small values, and the search for free memory | `GCBenchmarks` |
| 8 | `GrownArray.gl` | arrays that grow, and a linked list | `GCBenchmarks` |
| 9 | `TextWork.gl` | texts: make, compare, read a number, write a number | the micro benchmarks of Julia, `GCBenchmarks` |
| 10 | `Shapes.gl` | calls with values of open types | our own |
| 11 | `CompilerRounds.gl` | a real program of 942 functions: it compiles its own source | [SelfCompileTest.jl](../../test/SelfCompileTest.jl) |
| 12 | `Hanoi.gl` | many short lines of output, also against C ([section 23.7](#237-the-towers-of-hanoi-in-the-measures)) | [the example](../../example/hanoi.gl) |

A program uses only what the language has today. So no program has a closure, a tuple, a dictionary, an exception or a task yet. The plan that
adds such a part adds its program (P11). A program that we write from the description of an algorithm needs no notice. A program that is a copy
keeps its notice, and `THIRD-PARTY.md` names its file and its version.

## 7. The guard before each land

The problem that it solves: a change makes a number worse, and the agent of the change does not see it.

```
julia --project test/run-measures.jl exact
```

The command builds each program of the measure, runs each exact measure, adds the results to the history, and compares each one with its row:

| The new value | What the command does |
|---|---|
| within the step of the record | Nothing. The record stays, so many small changes can not add up to more than one step. |
| better than the record by more than the step | The exit code is 1 until the branch writes the new record: `run-measures.jl record <measure>`. So the gain is kept. |
| worse than the record by more than the step | The exit code is 1. The agent corrects the change, or writes the new record and the reason with `record <measure> --reason <text>`. A loss of more than 2 % against `main` needs the word of the owner first, and then `--owner` (section 19.6). |
| over its limit, and the row has no reason | The exit code is 1. |

The rule for each agent goes into [CLAUDE.md](../../CLAUDE.md): before a land, run the exact measures as you run the tests, and name each
record that moved in the report of the land. After a merge of `main` into a branch, run them again, as for the seed. A conflict in the table
says that two branches moved one number, so the merged code needs a new measure.

## 8. The guard of each day

The problem that it solves: a time can get worse while each count of instructions stays, and a time is true only on a quiet machine.

`julia --project test/run-measures.jl timer` writes a timer of systemd for the user. Each day, its job does these steps:

1. It makes a clean checkout of `main`, and it builds the server there.
2. It waits until the machine is quiet. Step 1 gives the bound of the load and the longest wait.
3. It runs `run-measures.jl times`: each row of the table, and for each program a run of Giulia and a run of stock Julia in turns.
4. It adds the results to the history. A run that started under load has a mark, and the next step leaves it out.
5. It compares each time with its limit and with its reference. For a time that is over its limit without a reason, or worse than its
   reference by more than its step, it writes a finding and shows a desktop notification.

A finding names the measure, the limit or the reference, the new value, and the commits between the last good run and this one, with the
exact numbers of each of them from the history. While a finding of a measure is open, the job writes no second one for it.

`julia --project test/run-measures.jl report` shows each row with its limit, its record, its newest value and the values of the last 30 days,
and the findings that are open. `report <finding> --fixed <commit>` and `report <finding> --accepted <reason>` close a finding. After a close,
the reference of the measure starts again.

## 9. The rounds

A round removes one cost. It has the same parts each time:

1. **Take the first line of the report,** in the order of P10: a finding; a limit that does not hold; the program with the largest number
   against stock Julia above 1.0; then the largest cost in a profile of the measured work.
2. **Look at the other branches** for work on the same part, before a design question and before a change.
3. **Find the cause** with a profile of the work of that measure, and write it into this plan: the function, its share, and the change.
4. **Stop for the owner** when the change needs a new decision of the design, or changes a decision of
   [architecture-decisions.md](../../documentation/design/architecture-decisions.md).
5. **Change the code** in a worktree, with the tests and the random comparisons of the part, as each change.
6. **Measure before and after,** and write the new record. A round that gives no gain is closed with what it found, and changes no code.
7. **Land** with the yes of the owner, as each change.

| Round | Measure | Before | After | Commit |
|---|---|---|---|---|
| 1, 2026-12-22 | the size of a file that only gives a number | 151,643 bytes | 114,779 bytes | the text of an operator stands in its entry of the table |
| 2, 2026-12-23 | instructions of a round of `Shapes` and `GrownArray` | 117,379 and 1,503,297 | 26,175 and 662,054 | on the branch `measures`, section 21 |
| 3, 2026-12-23 | memory of `Shapes`, `GrownArray`, `TextWork` and `BinaryTree` | 266 to 268 MB | 66, 67, 66 and 102 MB | on the branch `measures`, section 22 |

**Round 1** came early, because the report of the searches (18.4) made each executable 8,536 bytes larger: two segments of the file were almost full,
and each took one more page. The table `operators` had a pointer to the text of each of its 1,318 operators, and each pointer needs 24 bytes in
`.rela.dyn` for its correction at the start. Now the text stands in the entry, which has 8 bytes. The small run process has 114,472 bytes with
the report, against 150,720 without it. `giulia` has 294,312 bytes, against 371,688, and the start of the small file needs 7.9 % fewer instructions.
The limit of 60,000 bytes does not hold yet.

The first lines of the report are known today: the four rows of section 3 and the rows of section 15.6, after step 2 measures them again.

## 10. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the probe of the exact numbers.** Done 2026-12-20, section 15. `probe/measure-spread.jl` runs three kinds of work 20 times alone and 20 times beside the
  test files: an executable of a program, the compiler as an executable, and a fixed list of requests to a server with 10,000 functions. It gives
  the range of the instructions, the processor time, the time, the largest memory and the memory that a process has alone. It checks the two rules
  of section 6 in Giulia and in stock Julia, with `Fibonacci.gl` and `BinaryTree.gl`.
  *Done when* this plan has the table of the ranges, the step of each unit, the list of the exact numbers, the bound of a quiet machine, and
  the time of one exact run.
- [x] **Step 2: the table and the command.** `measure/record.tsv`, the history, and `run-measures.jl` with `exact`, `times`, `report` and
  `record`. The 15 measures of today and the six of `executable-measures.jl` become rows. A new test file checks each rule of section 7 with
  made rows.
  *Done when* `exact` and `times` give each of these rows a number for the server in the language, and the limits that do not hold have their
  reason. **Done 2026-12-20, section 16.**
- [x] **Step 3: the programs.** The ten programs of section 6 and the compiler, with a test that compares the number of each program with
  stock Julia, and their rows.
  *Done when* this plan has the first table of Giulia against stock Julia, for the time and for the memory, from a quiet run.
  **Done 2026-12-21, section 17,** with the table of the quiet run in 17.4.
- [x] **Step 4: the other measures of section 5:** the compiler, the disk, the start, the pauses of the search, the server without a request,
  the use of the cores, and the work on Giulia itself.
  *Done when* each cell of the table in section 5 has its rows, and no document says "nobody measured" about one of them.
  **Done 2026-12-22, section 18.** The owner approved the report of the run process for the longest search on 2026-12-22.
- [ ] **Step 5: the guard before each land.** The rule in `CLAUDE.md` and in the testing guide, and the proof of section 11.
  *Done when* measures 1 to 3 hold.
  In work (section 19): the counted server of an exact run has fixed addresses, and an exact run runs three groups at a time. The rule is in
  `CLAUDE.md` and in the testing guide, with decisions 126 and 127 and the requirement `GR-KEPT-GAIN`. The proof of measures 2 and 3 is open.
- [ ] **Step 6: the guard of each day.** The timer, the wait for a quiet machine, the finding and the report. The report also names each exact row that
  the lands made worse since the last report, with the sum of their losses, and each row that used more than half of its step.
  *Done when* measures 4 to 6 hold, and the history has five quiet runs.
- [ ] **Step 7: the rounds to the target.** Rounds by section 9, until each limit holds or has a reason with the word of the owner, and each
  program needs at most the time and the memory of stock Julia.
  *Done when* measures 7 to 9 hold. Then this plan moves to `plan/done/`.

After step 7, the rounds go on without a fixed end (decision 1). They are no step of a plan: the guide of the measures says how a round goes,
and each move of a record is a commit with its reason. The owner starts and stops them.

## 11. The proof and the measures

**The proof of the guards.** A guard that finds nothing proves nothing, so step 5 gives it ten changes with a known cost of 2 % or more, each
in a branch of its own. They cover each kind: slower code of a program, more work in the compiler, one more read of the store in a request,
more bytes in an executable, and more memory in a run. The guard must stop each one. It must also stop nothing in 20 runs of one commit.

The limits are proposals of the assistant.

| | Measure | Limit |
|---|---|---|
| 1 | the time of one exact run before a land, on 8 cores | 120 s |
| 2 | 20 exact runs of one commit, 10 of them beside the test files: the runs that stop | 0 |
| 3 | the ten changes with a known cost: the changes that the exact run stops | 10 |
| 4 | the time of the run of each day, on 8 cores | 30 minutes |
| 5 | the medians of a time in five quiet runs of one commit: their range | less than the step of its row |
| 6 | a commit with a known cost of 10 % in the time of one program: the run of each day | writes one finding, which names the measure |
| 7 | each program: the processor time of a round against stock Julia | at most 1.0 |
| 8 | each program: the memory of the work against stock Julia | at most 1.0 |
| 9 | each row with a limit | holds, or has a reason with the word of the owner |

## 12. What changes in the system

- **New:** the folder `measure/` with the table and the programs; the commands `exact`, `times`, `report`, `record` and `timer` of
  `test/run-measures.jl`; a test file for the rules of the guard and one for the programs; the probe of step 1.
- **The run of the measures today** keeps its 15 numbers. They become rows, and the command without a word gets a help text.
- **`CLAUDE.md`** gets the rule of section 7.
- **The documents:** a guide of the measures in `documentation/guide/`, which says how to run them, how to read a finding, how to add a
  measure and how a round goes; a decision for each proposal of section 2; the requirement of P12, and the state of `GR-FAST-CODE`; the
  section of the measures in the testing guide; a row in the roadmap.
- **Nothing changes** in the language, the store or the commands of an agent. A round changes what its cause needs.

## 13. Not in this plan

- The projectured editor as a program of the measure (decision 2).
- C as a second yardstick beside stock Julia.
- Another machine, another processor, and CI on GitHub. The record holds for one configuration.
- The measures that only a probe of another plan has today. Each plan moves its own (P11).
- A page with pictures of the history.
- A list of the optimizations. A round finds each one from a profile.

## 14. Risks

- **The count of instructions of a request is not exact,** because many processes and SQLite take part. Then the guard before a land keeps the
  requests by their memory and their bytes, and the run of each day keeps their times. Step 1 shows it before more is built.
- **A change keeps the instructions and loses time,** for example with more reads of memory that is not in the cache. The run of each day
  finds it up to one day late.
- **The machine is never quiet.** Then the job compares no time with a limit in ms. The number against stock Julia still holds, because both
  systems run in turns under the same load.
- **Each land takes up to two minutes more,** for each agent that works on Giulia.
- **A new version of LLVM, of the C compiler or of Julia moves each exact number.** Such a change is a commit of its own, which changes the
  version and the records and nothing else.
- **The work fits the programs of the measure and not real programs.** The compiler stays the largest program of the set, and each new part
  of the language adds a program.
- **A round and another plan change the same files.** Part 2 of each round looks for this first.

## 15. What step 1 gave

**The probe.** [measure-spread.jl](../../probe/measure-spread.jl) runs three kinds of work 20 times alone and 20 times beside the test files,
and then the two programs of section 6 in both systems. [ProcessCounts.c](../../measure/ProcessCounts.c) counts each run: the instructions in
user mode, the processor time, the time and the largest memory of the process and of each process that it starts. A line at a signal gives the
counts of a part of a run, such as the list of requests. The run of 2026-12-20, at 7bd1294 with the probe: one job of 8 cores, the addresses of
Linux at random, the load 6.9 to 9.5 alone and 8.4 to 9.3 beside the test files in 3 processes. The second half of each table below is "beside".

The three kinds of work:

- **the Fibonacci executable:** `measure/Fibonacci.gl` with 2,000 rounds;
- **the compiler executable:** the compiler as an executable compiles its own source, as in
  [executable-measures.jl](../../probe/executable-measures.jl), whose program is now in the helper file `test/CompilerExecutable.jl`;
- **the list of requests:** five edits of `wrap`, four queries and one `test`, to a server in the language with 10,000 functions, each of which
  reaches `wrap`. The count starts after the first edit and three more.

### 15.1 The ranges

The range is the largest value less the least one, in % of the median, for 20 runs.

| Work | Quantity | Median alone | Range alone | Median beside | Range beside |
|---|---|---|---|---|---|
| Fibonacci executable | instructions | 1,003,167,449 | 14 instructions | 1,003,167,448 | 25 instructions |
| | processor time | 39.4 ms | 73.7 %, one run | 39.6 ms | 18.6 % |
| | largest memory | 1,400 kB | 312 kB: 1,396 or 1,708 | 1,400 kB | the same |
| compiler executable | instructions | 5,221,171,088 | 108 instructions | 5,221,171,094 | 78 instructions |
| | processor time | 405.8 ms | 19.8 % | 426.0 ms | 7.2 % |
| | largest memory | 303,046 kB | 0.46 % | 302,992 kB | 0.44 % |
| list of requests | instructions | 13,339,586,573 | 0.0102 % | 13,339,662,022 | 0.0131 % |
| | processor time | 1,604 ms | 18.3 % | 1,819 ms | 22.3 % |
| | memory that the server and its holders have alone after the list | 406,808 kB | 0.003 % | 406,820 kB | 79 %, one run: 85,548 kB |

The time from the start to the end follows the processor time in each row. The count of the instructions does not depend on the load, and the
test files beside it change its median by 0.0006 % at most. A time does: in the first 10 runs alone, the load fell from 9.2 to 6.9, and the median
of the list of requests fell by 9 %. Beside the test files, the medians of the processor time grew by 0.4 % for the Fibonacci executable, 5 % for
the compiler and 13 % for the list. The probe did not need `--fixed-addresses`: with addresses at random, the largest range of a count is 0.013 %.

### 15.2 The rules of section 6

The median of 5 runs with 0, R, 2R and 4R rounds, alone. The cost of a round comes from R and 2R, and again from 2R and 4R; the rule holds when the
two are equal. The memory of the work is the largest memory with the rounds, less the largest memory without a round.

| Program | System | Instructions of a round, R to 2R and 2R to 4R | Processor time of a round | The start | Memory of the work at R, 2R and 4R |
|---|---|---|---|---|---|
| `Fibonacci.gl`, R = 2,000 | Giulia | 501,497 and 501,497 | 19.8 and 18.6 µs | 174,362 instructions | 0 kB |
| | Julia | 644,742 and 644,738 | 26.6 and 27.8 µs | 210,999,950 instructions, 77 ms | 0 kB |
| `BinaryTree.gl`, R = 100 | Giulia | 2,126,966 and 2,288,313 | 263 and 217 µs | | 89,596, 179,404 and 265,932 kB |
| | Julia | 6,001,470 and 5,878,112 | 292 and 339 µs | 198,379,498 instructions, 86 ms | 40,992, 40,960 and 41,008 kB |

- **The cost of a round drops the start and the compile.** The start of stock Julia, with its compile, is 211 million instructions and 77 ms, and
  the cost of a round of `Fibonacci.gl` is the same from R and from 2R to 6 parts in a million. So the rule of P5 holds for the instructions.
- **A round must do the same work at each count.** In `BinaryTree.gl` the two costs differ by 7.6 % in Giulia, because the first search for free
  memory comes between 2R and 4R, and by 2 % in Julia, with its collections. So step 3 gives each program a count R with many searches or
  collections in each run, and the test of the programs checks that the two costs of the instructions differ by less than their step.
- **The processor time of a round needs longer runs and a quiet machine.** At the load of 9, the two costs of a round differ by 4 to 18 %. Step 3
  gives each program at least 1 s of work at R in the slower system, and the run of each day measures it on a quiet machine.
- **The memory of the work holds for Julia, and not for Giulia.** Julia keeps 41 MB at each count. Giulia grows until its first search, because a
  search starts only after a run took 256 MB of pages ([memory.md](../../documentation/package/runtime/memory.md)). So the measure takes the
  largest memory of a run with a search, and the comparison of the two systems shows the cost of this rule: 266 MB against 41 MB.
- **Both systems write the same number** at each count, in each run.

### 15.3 The exact numbers, and the step of each unit

| Number | Kind | Step | Why |
|---|---|---|---|
| the instructions of an executable, of the compiler and of a list of requests | exact | 0.5 % | their range is 0.013 % at most, beside the test files too |
| the bytes of a file, of a store and of the seed | exact | 1 % | two builds of one program give the same bytes ([BuildTest.jl](../../test/BuildTest.jl)) |
| a count, such as the functions that a build compiles or the tests that ran | exact | 0 | it is the result of the work |
| the largest memory of an executable | exact | 2 %, and at least 512 kB | the pages of the C library that a small run touches differ: 1,396 or 1,708 kB |
| the memory that the server and its holders have alone | time | 10 % | one run of 20 beside the test files gave 85,548 kB in place of 406,808 kB, and the probe did not find the cause |
| a processor time and a time | time | 10 % | the medians of 10 runs differ by up to 9 % at a load of 7 to 9; measure 5 of step 6 sets the step from five quiet runs |

A step of 0.5 % is 40 times the range of the instructions, and a quarter of the 2 % of the changes of measure 3, so the guard stops each change of
2 % and no run of one commit. Decision 3 of the owner keeps the time kind for the run of each day.

### 15.4 The bound of a quiet machine

The probe found no quiet hour in its run. The records of `sysstat` of 9 days, with the load of each 10 minutes, give one:

| Hours | Median of the load | Points with a load below 2 |
|---|---|---|
| 02:00 to 08:00 | 0.2 to 0.4 | 75 to 90 % |
| 09:00 to 18:00 | 0.8 to 4.6 | 35 to 69 % |
| 19:00 to 01:00 | 0.4 to 3.0 | 45 to 67 % |

So the bound is a load below 2 of the 32 hardware threads in the last minute. The job of each day starts at 03:00, waits for this bound, and
checks it again before each kind of work and before each pair of a run of Giulia and a run of Julia. It waits until 08:00 at most. A result
with a load above the bound gets the mark of section 8.

### 15.5 The time of one exact run

**7.5 s:** a new store, the three executables with the compiler, one run of each program at R and 2R, one run of the compiler, and one count of
the list of requests with its store of 10,000 functions. The build of the server is not in it, because the tests build it before. Measure 1 of
section 11, 120 s, holds with room for the 15 measures of `run-measures.jl` that step 2 adds.

### 15.6 Limits that do not hold on `main` today

`executable-measures.jl` ran after the move of its program, with 3 runs at a load of 9 on 2026-12-20. Three of its limits do not hold. The plan of
[the executables](a-program-becomes-an-executable.md) measured all three on 2026-12-19, and no command measured them since then:

| Measure of that plan | Limit | 2026-12-19 | 2026-12-20 |
|---|---|---|---|
| 3. the size of a file that only gives a number | 60,000 bytes | 49,243 bytes | 151,643 bytes |
| 1. the first build of the compiler, `set` and `build` | 2 s | 634 + 405 ms, 504 functions | 1,299 + 732 ms, 856 functions |
| 2. a build after an edit of one function | 50 ms | 27.3 ms | 66.1 ms, a time at a load of 9 |

The size is an exact number, so it grew 3.1 times in one day. The compiler as an executable has 896,033 bytes against 432,481 bytes, and its
output for its own source has 8,815,539 bytes against 5,180,937 bytes, so the work of measure 1 also grew. Step 2 puts these rows into the
table with their reasons, and the rounds start with them.

### 15.7 First numbers against Julia

These numbers come from 5 runs at a load of 9, and they are no target yet. Step 3 measures them on a quiet machine.

| Program | Instructions of a round, Giulia against Julia | Processor time of a round | Memory of the work |
|---|---|---|---|
| `Fibonacci.gl` | 0.78 | 0.70 | 0 kB in both |
| `BinaryTree.gl` | 0.37 | 0.64 to 0.90 | 266 MB against 41 MB, 6.5 times |


## 16. What step 2 gave

[run-measures.jl](../../test/run-measures.jl) has the commands `exact`, `times`, `report`, `record` and `record --new`, and 11 groups of
measures. [record.tsv](../../measure/record.tsv) has 96 rows: 49 exact rows with their records, and 47 rows of a time. The records come from
an exact run of 2026-12-20 on the commit of step 1 with the changes of step 2, which change nothing in the server. The history is
`~/.local/state/giulia-measures/history.tsv`. [MeasureTableTest.jl](../../test/MeasureTableTest.jl) checks each rule of section 7 with made
rows, with 37 checks.

### 16.1 Decisions of the implementation

- **Only the server in the language.** The option `--server julia` and the count of the functions are gone. Agents use the server in the
  language, and the server in Julia stays the reference of the comparisons. The program has 10,000 functions in each run, so the name of
  each row stays the same.
- **Each request has an exact twin:** the instructions that the server and each process under it run for the request. The counter
  [ProcessCounts.c](../../measure/ProcessCounts.c), which moved from `probe/` to `measure/`, counts the server, the keeper, the holders and
  each copy. The command reads it before and after each request, outside of the time.
- **The runs of each mode.** `exact`: 3 edits before and 5 counted edits, 2 and 5 of each other request, 100 starts of a file. `times`: 20
  and 100, 5 and 20, 1,000 starts, and 30 runs of the compiler as a file against the code of the tests. One `load` reads 10 commits in
  both modes, so the name of its row is the same.
- **An exact run judges no time.** Section 7 says that the exact run compares the exact measures: its few runs under load give no time. A
  run of the times judges each row by its limit. An exact value of another configuration is not compared with its record.
- **The memory of the server** is the memory of the server, its keeper and its holder. Since the holders landed, the server keeps no
  program: it has 240 kB alone. The limit of 40 MB stays on the row of the example. No plan gives a limit for the row of 10,000 functions.
- **The checks of the work of the server stay,** and a fault gives the exit code 1: a rename compiles nothing, the edit of `wrap` compiles 3
  functions in each program, a report names `wrap(`, the other store has the same program, no query has an error, a whole text changes
  one function, and the compiler as a file gives the bytes of the code of the tests.
- **`record --new`** writes the record of each exact row that has none, because each plan adds its rows (P11).
- **The copies of the machine code** gave 1.07 in two runs and 1.00 in two runs of one commit, so this row is a row of a time.
- **The decisions of section 2** go into `architecture-decisions.md` with step 5, with the rule in `CLAUDE.md` and the guide of the
  measures. Two other branches take the next number of a decision now.
- `probe/executable-measures.jl` stays as the probe of its plan.

### 16.2 The ranges of two exact runs of one commit

| Number | Range of 2 runs |
|---|---|
| the instructions of the edit of the example, and of its report | 0.20 % and 0.28 % |
| the instructions of each other request, and of the executables | 0.11 % at most |
| each count, each size in bytes, the version of the C library | 0 |
| the memory that one of 16 programs has alone | 140 to 164 kB, and 300 to 364 kB, in 4 runs |
| the largest memory of the compiler as a file | 0.19 % |
| the memory of the server, its keeper and its holder | 0 with the example, 0.07 % with 10,000 functions |
| the clean pages, and the memory of a process at the first look | 14 to 33 % |

A step of 0.5 % is less than two times the range of the two rows of the example. Measure 2 of section 11, with 20 runs of one commit,
shows whether it stops a run. The step of 2 % and at least 512 kB holds the range of the memory of the programs.

### 16.3 The time of one exact run

The 11 groups took 135.9 s on 6 cores at a load of 11, and the job 2 min 29 s with the start of Julia and the build of the programs. So
measure 1 of section 11, 120 s, does not hold yet. Step 5 makes it hold. The longest groups are `late-edits` (30.1 s), `git` (27.5 s) and
`reports` (20.9 s).

### 16.4 Limits that do not hold

19 rows have the reason "open since 2026-12-20". The run of the times had a load of 6 to 8 on 6 cores:

| Row | Value | Limit |
|---|---|---|
| from the edit to its results, 10,000 functions: `advance` reaches all, all others reach `wrap`, no other reaches `wrap` | 169.1, 113.7, 121.5 ms | 100 ms |
| from a failed test to its report, 10,000 functions, `advance` reaches all | 478.3 ms | 100 ms |
| from an edit of an older program to its results, 1 and 20 edits by others | 149.2, 147.0 ms | 100 ms |
| `save` after an edit, 10,000 functions in one file | 364.1 ms | 50 ms |
| `show main wrap`, `show main wrap State work_1`, `uses main wrap`, `compare main other` | 12.85, 14.38, 13.99, 16.52 ms | 10 ms |
| `list main`, `list main --in main.gl`, `list main position` | 64.89, 71.34, 171.4 ms | 10 ms |
| `set --whole` after a change of one function | 250.9 ms | 250 ms |
| an edit that no test reaches | 72.28 ms | 10 ms |
| the first build of the compiler, `set` and `build` | 2,185 ms | 2,000 ms |
| a build after an edit of one function | 66.35 ms | 50 ms |
| the size of a file that only gives a number | 151,643 bytes | 60,000 bytes |

One more fact for the rounds: the server, its keeper and its holder of a program of 10,000 functions have 421,344 kB alone, about 42 kB
for each function. The memory of one of 16 programs, the copies of the machine code, the rename, the start of a file and the compiler as a
file against the code of the tests hold their limits.

## 17. What step 3 gave

The 11 programs are in [measure/](../../measure/), the list with the count of rounds R of each is in
[MeasurePrograms.jl](../../test/MeasurePrograms.jl), and [MeasureProgramTest.jl](../../test/MeasureProgramTest.jl) checks that each program
writes the same number in both systems. The group `programs` of `run-measures.jl` gives 8 rows for each program, so the table has 184 rows.

### 17.1 Decisions of the implementation

- **R gives about 1 s of work** in the slower system, from 40,000 rounds of `Fibonacci.gl` to 3 rounds of `CompilerRounds.gl`.
- **`BinaryTree.gl` counts each tree 8 times.** One search for free memory costs about 70 million instructions, and the count of searches in
  a run changes by one between R and 2R. With one count of each tree, the two costs of a round differed by 0.7 to 0.8 % at each R from
  3,000 to 8,000. With 8 counts, the search is a smaller share, and they differ by 0.018 %.
- **The compiler is `CompilerRounds.gl`:** both systems read the files of the compiler and `compile_text` before it, and a round compiles the
  source of the compiler. Its two costs of a round differ by 1.3 %, because a round makes about 300 MB of values in 3 rounds, so the check
  of the rule has a step of 2 % for it. Two exact runs give the same cost of a round to 80 instructions.
- **Stock Julia reads each program with the checks of the conditions** (`add_condition_checks`), as the tests of the language do, each
  program in a module of its own.
- **The build of the programs has a fixed seed,** so each build gives the same bytes.
- **An exact run gives each executable fixed addresses.** With random addresses, `Shapes.gl` counts 162 or 324 million instructions more in 2
  runs of 10; with fixed addresses, the 10 runs are within 180 instructions. A run of the times keeps random addresses, as a user has them.
- **The memory of the work has a step of 2 % and at least 2,048 kB.** With fixed addresses, the memory of the work of `Bodies.gl` went from
  20,904 to 22,016 kB in five runs. Pages of 2 MB that the system gives to a heap that grows fit these jumps; the probe did not check it.
- **A memory below 1,024 kB counts as 1,024 kB in the ratio,** so a program without values gives 1. A negative memory of the work counts as 0.

### 17.2 The first table, at a load of 15

This run of the times is not quiet, so the table of the done criterion of step 3 waits for a run at night. Processor time of a round, and
memory of the work, Giulia against Julia:

| Program | R | Instructions of a round in Giulia | Processor time | Memory of the work |
|---|---|---|---|---|
| `Fibonacci.gl` | 40,000 | 501,497 | 0.72 | 1, none in Giulia |
| `BinaryTree.gl` | 2,000 | 8,066,283 | 0.42 | 57.4: 268,644 against 4,684 kB |
| `Quicksort.gl` | 4,000 | 1,584,317 | 1.15 | 1 |
| `Mandelbrot.gl` | 8,000 | 1,830,035 | 1.19 | 1 |
| `Bodies.gl` | 50,000 | 388,769 | 1.01 | 21.0: 21,452 kB against none |
| `Fannkuch.gl` | 12,000 | 2,190,683 | 1.48 | 0.97 |
| `MatrixProduct.gl` | 45,000 | 939,532 | 1.03 | 1 |
| `GrownArray.gl` | 9,000 | 1,488,274 | 3.13 | 12.9: 266,700 against 20,752 kB |
| `TextWork.gl` | 15,000 | 638,274 | 0.35 | 40.0: 266,188 against 6,648 kB |
| `Shapes.gl` | 180,000 | 116,458 | 1.86 | 32.6: 266,188 against 8,168 kB |
| `CompilerRounds.gl` | 3 | 5,239,290,218 | 0.39 | 15.7: 311,904 against 19,904 kB |

13 ratios are over their limit of 1, and each has the reason "open since 2026-12-20". The group took 537.6 s in the run of the times, and
36 s in an exact run.

### 17.3 Findings for the rounds

- **The memory of the work** is about 266 MB in each program that makes many values, because the first search for free memory starts after
  a run took 256 MB of pages. Julia needs 4.7 to 20.8 MB for the same work.
- **A call that selects its method when the program runs** costs about 900 or 4,800 instructions more in about one run of five with random
  addresses, likely from a table whose keys are addresses.
- **`GrownArray.gl` needs 3.1 times the processor time of Julia,** and `Shapes.gl` 1.9 times.
- **The first run of the times at night was not quiet.** It started at 21:38, when the load fell below 2, but the jobs of step 4 ran beside it,
  and the load was 14 at its end. Its ratios of the processor time moved much against those of 17.2: `CompilerRounds.gl` 1.025, `Shapes.gl`
  3.11, `GrownArray.gl` 1.65, `Fannkuch.gl` 1.73. So a ratio of the processor time is true only from a quiet run, and the wait for it starts
  only after 02:00.

### 17.4 The first table from a quiet run

The run of 2026-12-21 at 02:00 on commit 4485ef2 had a load of 0.3 at its start and 1.3 at its end, and took 479 s on 4 cores. A ratio is
Giulia against stock Julia, and a memory below 1,024 kB counts as 1,024 kB in it.

| Program | Processor time of a round in Giulia, µs | in Julia, µs | Ratio | Memory of the work in Giulia, kB | in Julia, kB | Ratio |
|---|---|---|---|---|---|---|
| `Fibonacci.gl` | 18.81 | 26.55 | 0.709 | 0 | 0 | 1 |
| `BinaryTree.gl` | 412.8 | 952.8 | 0.433 | 268,400 | 7,480 | 35.88 |
| `Quicksort.gl` | 264.7 | 228.4 | 1.159 | 0 | 0 | 1 |
| `Mandelbrot.gl` | 129.3 | 105.9 | 1.221 | 0 | 112 | 1 |
| `Bodies.gl` | 19.44 | 19.3 | 1.007 | 21,452 | 0 | 20.95 |
| `Fannkuch.gl` | 87.11 | 60.29 | 1.445 | 2,508 | 3,944 | 0.636 |
| `MatrixProduct.gl` | 22.19 | 18.41 | 1.205 | 0 | 0 | 1 |
| `GrownArray.gl` | 102.4 | 36.7 | 2.789 | 266,444 | 20,164 | 13.21 |
| `TextWork.gl` | 32.61 | 68.72 | 0.474 | 265,936 | 14,300 | 18.6 |
| `Shapes.gl` | 5.48 | 1.74 | 3.147 | 265,676 | 8,488 | 31.3 |
| `CompilerRounds.gl` | 357,044 | 622,351 | 0.574 | 311,564 | 37,520 | 8.304 |

- **The time:** 4 of the 11 programs need less processor time than in Julia, and the compiler needs 0.574 times that of Julia. `Bodies.gl` is
  equal. `Shapes.gl` and `GrownArray.gl` are the slowest, with 3.147 and 2.789, and the other four need 1.16 to 1.45 times the time of Julia.
- **The memory:** 6 programs are over the limit. In five of them, the first search starts only after 256 MB of pages. `Bodies.gl` needs 21 MB
  without a search, and its cause is not known.
- **The check of the rule failed once.** A round of `Shapes.gl` had 116,458 instructions from R to 2R and 118,265 from 2R to 4R, which is
  1.55 % more. A run of the times has random addresses, and 17.1 says what they do to `Shapes.gl`. So the run ended with exit code 1 without a
  fault of the system. The check now has three runs of its own with fixed addresses.

## 18. What step 4 gave

The table has 226 rows, and each cell of section 5 has its rows.

### 18.1 Decisions of the implementation

| Cell of section 5 | Rows | Group | Kind |
|---|---|---|---|
| a program: the bytes of its executable | `<program>: the size of its file`, 11 rows | `programs` | exact |
| the compiler: the bytes of its machine code | `the machine code of the compiler as a file`: the seventh number of the list behind the end of the file | `executables` | exact |
| the compiler: the use of the cores by the first build | `cores that the first build of the compiler leaves unused` | `executables` | time |
| a request: the server without a request | `processor time of a server without a request in 60 s, 10000 functions` | `idle-server` | time |
| the disk | `the seed in git`, limit 1 MB; `the size of `giulia``; `the small run process that `giulia` carries`; `a store after an edit of 10000 functions and 20 edits of `wrap`` | `disk` | exact |
| the start: the first start of a clone | `the first start of a clone from the seed`, limit 20 s | `clone` | time |
| the work on Giulia itself | `all test files in 8 processes`, limit 60 s; `a build of the server into an empty folder` | `work` | time |

- **A smaller value is better in each row.** So the row of the cores has the cores of the process that the build leaves unused:
  `Sys.EFFECTIVE_CPU_THREADS`, which are the cores of the job, less the processor time of the server and its processes divided by the time.
- **The bytes of a store are the pages of its database and its code files.** The database gives its pages with `PRAGMA page_count`, also when
  some of them are still in the log of SQLite. The log stays out, because its size depends on when the keeper writes it into the database,
  10 s after a change. Two runs gave the same 47,570,837 bytes.
- **The bytes of the small run process** are the space between the names `executable_run_process` and `executable_run_process_end` of `giulia`,
  as `nm` gives them.
- **The server without a request** gets the program of 10,000 functions and 5 edits. Its 60 s start 15 s after the last edit, after the keeper
  wrote the log into the database.
- **The first start of a clone** uses one clone with the C compile of its run process, and three starts with a new store each. The row has the
  median, and each start must end in two or three rounds.
- **The work on Giulia** runs `test/runtests.jl --processes 8` and `server/build.jl` into an empty folder as processes of their own. A command
  that fails is a fault that the run names. The limit of 60 s of all test files is decision 2 of the plan of the short tests
  ([the-tests-stay-short-and-github-does-the-heavy-work.md](../done/the-tests-stay-short-and-github-does-the-heavy-work.md)), with the word of the
  owner of 2026-12-20, and its P3 makes it the limit of this row.
- **`exact` leaves out the groups of times only,** `idle-server`, `clone` and `work`, so the exact run keeps its time. The group `work` runs the
  test files, so its job needs 24 GB.
- **Stock Julia reads each file in the newest world.** Julia 1.14 warned once for each process about the world age: `include` with a
  `mapexpr` keeps the function in a constant of `Main`, and the next `include` reads it in an older world. Each `include` and the call of the
  start function now go through `invokelatest`.

### 18.2 The first values

The exact values are from an exact run at a load of 10 to 15, and two runs of the group `disk` gave the same numbers. The times are from one run
at a load of 1 to 9, on 8 cores.

| Row | Value | Limit |
|---|---|---|
| the executable of a program, from `Fibonacci.gl` to `Shapes.gl` | 153,825 to 161,313 bytes | |
| `CompilerRounds.gl` as an executable | 899,041 bytes | |
| the machine code of the compiler as a file | 719,889 of 896,033 bytes | |
| cores that the first build of the compiler leaves unused | 3.3 of 6 | |
| the seed in git | 1,745,467 bytes | 1 MB, does not hold |
| `giulia` | 371,688 bytes | |
| the small run process that `giulia` carries | 150,720 bytes | |
| a store after an edit of 10,000 functions and 20 edits of `wrap` | 47,570,837 bytes | |
| processor time of a server without a request in 60 s | 0.09 ms | |
| the first start of a clone from the seed | 5,226 ms | 20 s |
| all test files in 8 processes | 85,971 ms | 60 s, does not hold |
| a build of the server into an empty folder | 3,589 ms | |

### 18.3 Findings for the rounds

- **The small run process grew from 45,280 to 150,720 bytes** with the merge 638df2b, which brought the print of floats and of symbols. The
  tables of `show` of a `Symbol` in `SymbolText.h` take 37,440 bytes, and the list `operators` alone 21,088. So the file that only gives a number
  has 151,643 bytes against its limit of 60,000. Before, the selection of a method when the program runs (c7e34be) added 4,464 bytes, and the
  merge 3d3619c 12,752.
- **The table `texts` holds 59 % of a store:** 28.2 of 47.6 MB after an edit of 10,000 functions and 20 edits. The answers of the compiler
  (decision 69) hold 9.2 MB. Right after these edits, the log of SQLite has 49.9 MB more, although `journal_size_limit` is 16 MB, because the
  limit holds only when the log starts again.
- **The seed in git has 1,745,467 bytes** against the limit of 1 MB, which the plan of the system without Julia set when the seed had only
  the compiler.
- **A server without a request costs nothing:** 0.09 ms of processor time in 60 s.
- **The first build of the compiler uses 2.7 of 6 cores.**

### 18.4 The longest search for free memory

The owner approved a new report of the run process on 2026-12-22. With `GIULIA_SEARCH_REPORT=<path>`, an executable adds a line with the count of its
searches and the longest one to this file at its end
([decision 129](../../documentation/design/architecture-decisions.md#129-an-executable-reports-its-searches-for-free-memory-when-a-variable-of-the-environment-names-a-file)).
Each program has the row `<program>: longest search for free memory`, in ms, from the median of 3 runs with R rounds. The rows have no limit yet.
One run of each program at a load of about 13, on 2026-12-22:

| Program | Searches in R rounds | Longest search, ms |
|---|---|---|
| `BinaryTree.gl` | 6 | 5.6 |
| `GrownArray.gl` | 31 | 6.6 |
| `TextWork.gl` | 9 | 5.9 |
| `Shapes.gl` | 9 | 5.5 |
| `CompilerRounds.gl` | 15 | 44.5 |
| each other program | 0 | 0 |

## 19. What step 5 gave

### 19.1 Decisions of the implementation

- **The counted server of an exact run has fixed addresses,** as the executables have since step 3. Five exact runs of the group `cycles`
  with random addresses gave the edit of the example 53,548,715 to 53,796,616 instructions, a range of 0.46 %, and one of the five runs
  stopped. With fixed addresses, five runs gave 53,574,189 to 53,615,772, a range of 0.078 %, and the edit with 10,000 functions differed by
  300 instructions. No record moved out of its step.
- **An exact run runs three groups at a time.** Section 19.5 replaces this with six parts. A whole exact run took 173 s on 8 cores at a load of 3 to 8 with one group at a time, and
  91 s at a load of 7 to 9 with three. A run of the times keeps one group at a time.
- **The rule before a land** is in `CLAUDE.md` and in the section "Before a land" of the testing guide.
- **The proposals of section 2 became two decisions:** 126 for the table, the kinds, the record, the history and the measures of each plan
  (P2, P3, P4, P7, P11), and 127 for the programs and the cost of a round (P1, P5, P6). P12 is the requirement `GR-KEPT-GAIN`. P8 to P10 get
  their decision with steps 6 and 7, which build them.
- **An exact run gives each server 8 processors,** and 4 since section 19.7. The server splits a compile among the processors that it can use. In a job with 4, 6 and 8
  processors, `set` with 100 texts counted 950.6, 967.5 and 984.2 million instructions, the same in two runs each: 8.3 million for each more compile
  process. A row with a step of 0.5 % then stops a land for a reason that is no change of the code. The counter has the option `--processors`, and
  an exact run in a job with fewer than 8 processors stops with an error.
- **The instructions of a request are the least of its runs, in different states of the holder.** A request runs in a copy of the holder of the
  branch. When the holder took nearly 256 MB since its last search for free memory, each copy pays for a search of its own. With 10,000
  functions this is 100 to 450 million instructions: `list main position` needs 1,937 million without a search, and 2,185 to 2,345 million with
  one. The median of 3 or 5 runs in one state found or missed the search by chance.
  Section 19.5 replaces the next rule with a wait. An exact run makes three edits of 125 functions before each of the five counted runs. With both corrections, 13 such edits bring the holder from
  one search to the next one, and 5 of the 13 states have no search. 31 small edits were not enough: they left the holder in one
  state, and all five runs had the search. Two runs of one commit then differ by less than 0.1 % in most rows. The two
  rows of an edit of an older program and the three smallest queries differ by up to 0.84 %, so their step is 1 %, and at least 200,000 instructions for the queries.
- **A line of the counts counts only with its end.** Linux writes a line that crosses a page of the file in two parts, so a server with more than
  about 60 counts could give `instructions 4` as a count, and the next difference was then the total since its start.
- **The guide of the measures** of section 12 comes with step 6, which adds the findings that it describes.

### 19.2 The proof, open

- **The code without a change** must hold each rule before the proof starts. On 529b07e, one row did not: "`show main wrap` after an edit of 100
  functions of another branch" gave 3,080,081 instructions, against a record of 8,575,434 that an exact run of the same code wrote 31 minutes
  before. Two causes came together. The holder of `main` reads an edit of another branch one time since it answers a read itself, so only
  the first of the seven requests after the one edit had the cost that the row names. The server also works on after the answer to an edit, for 180
  million instructions, and each request before the end of this work counted a part of them. Now each counted request has its own edit
  of the other branch, and waits until the processes of the server need less than 100,000 instructions in 200 ms. Three runs gave
  28,010,591 to 28,025,179, a range of 0.05 %.
- **The steps of three more rows are wider than before.** A whole exact run of ca54270 took 114 s on 8 cores at a load of 9 to 13. Two rows broke
  their rule against the records, which an exact run of the same code wrote: `list main` by 0.65 % and `set` with the same 100 texts by 1.03 %.
  The samples show no other cause than the spread of the row. The reads of `list main` in one run differ by 50,000 and 100,000 instructions, which is
  0.35 to 0.65 % of its 15.8 million, so `list main` and `list main --in main.gl` have the step of the smallest queries, at least 200,000
  instructions. The counted runs of `set` with the 100 texts differ by 1.8 % in one run, and the least of them by 1.0 to 1.8 % between runs, so its
  step is 2 %. A wait for a quiet server before each request changes neither spread. More rows can need a wider step: ten exact runs of one
  commit give the range of each row before the proof of measure 2.
- **Measure 1 holds since the exact run is shorter:** 44 s from its start to its end at a load of 21, and 82 s with the compile of the package
  first. Before, it took 91 s on 8 cores at a load of 7 to 9, 114 s at a load of 9 to 13, and
  142 s at a load of 12 to 21. Section 19.5 has the changes.
- **Measure 2:** the first two of the 20 exact runs of b4b62e7 ended with each rule held. The owner asked to stop at a safe point, so the run
  stopped there. [guard-proof-runs.sh](../../probe/guard-proof-runs.sh) runs 10 exact runs alone and 10 beside a loop of all test
  files.
- **The steps of more rows** come from the spread of their values over the exact runs of one day on the same code: 1 % for the edit that no test
  reaches, for two of the edits of a large program, for one report and for `show` of the whole program, and a least step for the rename, the `set` of one
  function, the smallest executable and the first read after an edit of another branch. Three records were at the edge of the spread, so they moved to
  its middle: `wrap` with all others, `load` into an empty store, and `set --whole`. The memory of the compiler rounds moved from 328,120 to
  334,052 kB for the same reason.
- **Each small request waits for a quiet server before its count.** The samples of the rename had two levels, 2.0 and 2.6 million instructions, because
  the process of the request before it ended just before or just after the count. With the wait, its samples are 1.9 to 2.1 million, and `show main wrap`
  has a middle of 0.5 % over its least in place of 30 %. A pause after the answer changes nothing. The rename and the edit that no test reaches also
  count ten runs in place of five.
- **Measure 3 holds: the exact run stopped each of the ten changes** on 2026-12-22, one at a time in a detached worktree. Each change was stopped by
  rows that it makes worse. [guard-proof-change.py](../../probe/guard-proof-change.py) applies one change, and
  [guard-proof-changes.sh](../../probe/guard-proof-changes.sh) runs the groups that show its cost.

| | Change | What stopped it |
|---|---|---|
| 1 | LLVM optimizes with `default<O1>` | a round of `MatrixProduct` +19.5 %, `Bodies` +5.7 %, `Quicksort` +2.1 % |
| 2 | 1,000 more steps for each new page of values | a round of `GrownArray` +2.9 %, `TextWork` +2.4 %, the compiler rounds, `Shapes` and `BinaryTree` +1.0 to +1.1 % |
| 3 | the reader reads each text two times | `set --whole` +44 %, `load` of one more commit +23 %, the compiler rounds +15 %, and more rows |
| 4 | the text for LLVM of each function is written two times | the compiler rounds +22 %, the compiler as a file +20 % |
| 5 | a count of `texts` in each request | `show main wrap` +61 %, `uses main wrap` +25 %, and 8 more rows |
| 6 | a count of `records` in each edit | the rename +35 %, an edit that no test reaches +2.0 % |
| 7 | a table of 4,096 bytes in the small run process | the size of each of the ten small executables +3 % |
| 8 | the code of an executable starts one page later | the size of each of the ten small executables +3 % |
| 9 | the first search for free memory after 320 MB | the memory of the work of four programs +25 %, the compiler rounds +19 % |
| 10 | 8 MB that an executable writes at its start | the largest memory of the smallest executable: 5.8 times its record; its instructions +152 %; the memory of the compiler as a file +2.5 % |

**What the proof found:**

- **The rows of the small requests are not stable enough yet.** The code without a change held each rule at 15:18, and broke four of them at 15:42, at a
  load of 20: the rename by −7.0 %, the smallest executable by 1.16 %, the first read after an edit of another branch by −1.1 %, and `show` of the whole
  program by 0.61 %. The small requests are measured in another way since then, and the code without a change held each rule at 15:56, at a load of 15. A step
  from a few runs of one day is a guess, so measure 2 gets
  two sets of 20 exact runs: the first one gives each row its step, and the second one is the proof.
- **Two changes were weak at first.** Change 2 had 40 more steps for each new page, not for each value, so it cost 0.05 to 0.14 %, and only a row
  that became better stopped it. It has 1,000 steps now. Change 6 was stopped in the edits of a large program by 0.76 % only, so it runs on the small edits.
- **The memory at the start of an executable had no row.** The rows of the programs have only the memory that the work adds, because they take away the
  memory of a run with zero rounds. So 8 MB more at the start broke no rule of the programs. The row "the largest memory of this file" shows it now.

**A finding for a round:** an edit that no test reaches costs 33 million instructions when the new text calls another function than the old one, and 5
million when it calls the same function. The difference of 28 million is the work that follows from the changed call. It is a
candidate for step 7. Nobody measured how often an edit of an agent changes a call.

### 19.3 The first merge with `main` after the guard

The merge with `main` at 8ff44b4 on 2026-12-22 brought step 1 of
[the summary of a method holds its facts](the-summary-of-a-method-holds-its-facts.md). The branch of the measures changes no code of the
compiler, of the server and of the run process, so the exact run of the merged code measures `main`. It found 28 rows that are worse than their
record by more than the step, and one that is better: `save` needs 9.7 % fewer instructions. The largest moves:

| Measure, in instructions unless the row says another unit | Record | Merged code | Move |
|---|---|---|---|
| an edit that no test reaches, 10,000 functions | 32.2 million | 61.7 million | +91.7 % |
| the `set` of the edit of one function of the compiler | 16.0 million | 21.9 million | +36.8 % |
| from the edit to its results, all others reach `wrap` | 89.4 million | 120.7 million | +35.0 % |
| from the edit to its results, no other reaches `wrap` | 98.5 million | 128.1 million | +30.1 % |
| `list main position` | 1,963 million | 2,338 million | +19.1 % |
| `show` of the whole program | 1,123 million | 1,285 million | +14.4 % |
| a round of the compiler | 5,239 million | 5,738 million | +9.5 % |
| `load` into an empty store | 28,102 million | 30,599 million | +8.9 % |
| the compiler compiles its source, largest memory in kB | 303,584 | 325,824 | +7.3 % |
| the size of the compiler as a file, in bytes | 896,033 | 929,569 | +3.7 % |

- **The moves of `list main position` and of `show` in this table are no losses.** Both values contain a search by chance (19.1). With the
  least of runs, `list` and `show` have the same count before and after the facts.
- **An edit of a program with 10,000 functions costs about 30 million instructions more,** nearly the same in each kind of edit, and the edit
  of the small example did not move by more than its step. So this cost grows with the count of functions. The session of the facts found the
  commits: 25 million come with 67634b6, which brought the cycles of calls.

**The second merge,** with `main` at 87a3c8f, brought steps 2 and 3 of the facts, and one more exact run found much larger losses:

| Measure, in instructions unless the row says another unit | Record | `main` at 87a3c8f | Times |
|---|---|---|---|
| an edit that no test reaches, 10,000 functions | 32.2 million | 1,666 million | 51.8 |
| from the edit to its results, all others reach `wrap` | 89.4 million | 1,744 million | 19.5 |
| from a failed test to its report, no other reaches `wrap` | 48.2 million | 226 million | 4.7 |
| from a failed test to its report, all others reach `wrap` | 44.9 million | 226 million | 5.0 |
| from an edit of an older program to its results, 1 edit by others | 761 million | 2,102 million | 2.8 |
| `set --whole` after a change of one function | 1,214 million | 2,897 million | 2.4 |
| `load` into an empty store | 28,102 million | 40,242 million | 1.4 |
| the compiler as a file compiles its source | 5,221 million | 6,285 million | 1.2 |
| a store after an edit of 10,000 functions and 20 edits, in bytes | 47,570,837 | 55,477,525 | 1.2 |

- **The session of the facts measured the same** on its own (1,658 million for the first row), and corrects it on the branch `facts`.
- **The records keep the numbers of the code before the facts,** so the exact run shows how much of the loss the correction takes away. Only `save`
  has the better number of the first merge. The new records of this merge are the gains of round 1. The records of the requests come from a new
  run of the code before the facts (2bb1785) with the least of runs, so a row compares two numbers of one measure.
- **The land of the branch waits:** a worse number stops a land without the word of the owner (decision 3).

**The third merge,** with `main` at 114ce67, brought the proof of [the tools of an agent](../done/the-tools-of-an-agent-are-functions.md), with measures of
its own under the option `--tools` of `run-measures.jl`. They are now the group `instances`, with 10 rows, and the queries are in the group `queries`.
An exact run of the group takes 6 s. Its five exact rows get their first records after the correction of the facts, because their values contain
the same losses.

**The fourth merge,** with `main` at c075e9b, brought part 1 of the exceptions ([step 3 of the memory plan](the-program-gets-its-memory-back.md)).
The count of a round of each program was the same in each version before it, so the exact run shows its cost. The last column is the same code
without `"frame-pointer"="all"`, which each function got so that a throw can walk through the calls:

| A round, in instructions | Before the exceptions | `main` at c075e9b | Move | Without the frame pointer |
|---|---|---|---|---|
| Fibonacci | 501,497 | 573,139 | +14.3 % | 501,497 |
| BinaryTree | 8,066,283 | 9,041,761 | +12.1 % | 8,067,623 |
| Mandelbrot | 1,830,035 | 2,018,618 | +10.3 % | 1,830,035 |
| Shapes | 116,458 | 122,201 | +4.9 % | 118,285 |
| GrownArray | 1,488,274 | 1,524,416 | +2.4 % | 1,501,972 |
| Fannkuch | 2,190,683 | 2,236,375 | +2.1 % | 2,190,689 |
| TextWork | 638,274 | 651,867 | +2.1 % | 646,361 |
| the compiler as a file compiles its source | | 6,771 million | | 6,639 million |

The records keep the numbers of the code before the exceptions. The session of the exceptions takes the attribute away, because no code on `main`
walks through the calls yet.

**Findings for a round:**

- **A copy of the holder searches in place of the holder.** In 8 of 13 states of the holder, each `list` with a text, `show` and `set --whole`
  of a program with 10,000 functions pays about 400 million instructions more, a fifth of its cost. The holder forgets the result of
  the copy, so the next request pays again. A search of the holder itself, while it waits for a request, would pay once.
- **The compiler needs more than its share for a larger source.** The compiler with both corrections needs 5,317 million instructions for the
  source of 2bb1785, which has 792,267 bytes, and 6,816 million for its own source of 928,290 bytes: 28 % more for 17 % more text.
  With the source of 2bb1785, the facts and the exceptions cost 1.8 %. The row of its own source grows with each feature, so the row "the compiler as a
  file compiles its source of 2bb1785" shows the cost of the compiler alone.
- **A query reads the edits of another branch again each time.** After an edit of 100 functions of another branch, each
  request on `main` needs 26.5 million instructions more, until the next edit of `main`: `show main wrap` needs 29.0 million in place of 2.5. A request most likely reads the new rows of the store again each time,
  because only an edit moves the holder. The row "`show main wrap` after an edit of 100 functions of another branch" keeps this number.
  Since the holder answers a read itself, only the first request pays: 28.0 million, and 1.8 million for each next one. Section 19.2 says what this did to the row.

**The owner decided on 2026-12-22:** "wait for the correction, then measure again and land". After the exact run with the exceptions:
"wait for both corrections, then measure again and land". The two corrections are that of the facts and that of the frame pointer.

### 19.4 The land

Both corrections were on `main` at f65125c, also with part 1 of the closures and step 2 of the short tests. The exact run of the merge (cbc2cd7) gave
37 rows that are worse than the code before the facts, 11 that are better, 5 new rows, and 41 within their step. No row is many times worse. The
records are the values of this run, and each worse row has its reason in the table.

| Measure, in instructions unless the row says another unit | Before the facts | cbc2cd7 | Move |
|---|---|---|---|
| from an edit of an older program to its results | 761 million | 431 million | −43 % |
| from the edit to its results, all others reach `wrap` | 89.3 million | 63.1 million | −29 % |
| from the edit to its results, no other reaches `wrap` | 98.3 million | 73.6 million | −25 % |
| a round of each of the ten programs | | | none |
| the compiler as a file compiles the source of 2bb1785 | 5,221 million | 5,343 million | +2.3 % |
| the compiler as a file compiles its own source, which grew by 21 % | 5,221 million | 7,093 million | +36 % |
| `load` into an empty store | 28,102 million | 34,497 million | +23 % |
| a build without an edit | 465 million | 553 million | +19 % |
| a store after an edit of 10,000 functions and 20 edits, in bytes | 47,570,837 | 55,960,853 | +18 % |
| `save` after an edit | 3,516 million | 4,041 million | +15 % |
| the seed in git, in bytes | 1,745,467 | 1,964,017 | +13 % |
| an edit that no test reaches | 32.2 million | 34.5 million | +7 % |
| the size of the file of a small program, in bytes | 121,121 | 125,601 | +4 % |

The loss of `save` came with the closures: a trial without them gave 3,517 million.

Before the land, `main` also got the exceptions of the faults, the copy of an instance, the addresses of C, and the reads in the holder. The exact
run of the merge (e74befb) gave 23 rows that are worse than the records of cbc2cd7, 24 that are better, and 47 within their step. The branch adds no
loss of its own: its part of the runtime was in both runs. The owner accepted the losses on 2026-12-22. Their causes are not measured apart.

| Measure, in instructions unless the row says another unit | cbc2cd7 | e74befb | Move |
|---|---|---|---|
| `list main` | 1,082 million | 16 million | −98 % |
| `show` of the whole program | 928 million | 88 million | −91 % |
| `save` after an edit | 4,041 million | 1,146 million | −72 % |
| `uses main wrap` | 4.01 million | 2.60 million | −35 % |
| from the edit to its results, `advance` reaches all | 462 million | 447 million | −3.3 % |
| the size of the file of a small program, in bytes | 125,601 | 133,857 | +6.6 % |
| the size of `giulia`, in bytes | 302,792 | 319,976 | +5.7 % |
| the memory of the compiler when it compiles its own source, in kB | 318,132 | 330,376 | +3.8 % |
| the first build of the compiler | 66,225 million | 67,418 million | +1.8 % |

**The tests before the land:** all 43 files passed on e74befb, in four jobs of 3.9 GB. `FaultsTest` ran again alone, because the kernel stopped some
of its processes when its first job was out of memory. The shares of the budget add up to 101.4 %. The owner allowed the land over the budget on 2026-12-22.

**A finding for step 5:** an exact run needs 8 cores, and on 2026-12-22 a job waited for one hour and did not get them, because up to 12 sessions worked
on the machine. Eight jobs that hold one core each got them in 4 to 8 minutes. A guard that each session runs before a land needs fewer cores, or a way
to collect them.

### 19.5 The exact run gets shorter

The owner asked on 2026-12-22: "make the exact run shorter". A whole run took 131 s from its start to its end at a load of 14 to 18, and used 377 s of
processor time: 2.9 of its 8 cores. Each line of this table is one whole run, or two.

| What changed | All groups | From start to end | Processor time |
|---|---|---|---|
| before | not measured apart | 131 s | 377 s |
| independent parts at the same time, six in place of three, the longest first | 61 s | about 85 s | 434 s |
| a prepared store, a wait in place of three edits, fewer loads | 40 to 49 s | 53 s | 274 s |
| no memory of the server | 41 to 42 s | 44 s | 201 s |

- **A group has parts,** and no part uses a server of another part. The programs run three at a time, and the comparison of the compiler with stock Julia
  runs beside its rounds.
- **A prepared store:** the first edit of the program in which `advance` reaches all needs 19 s of processor time, and seven parts made such a program from
  zero. Now the first part that needs a program makes its store, and each other part starts with a copy. Only the three parts of the edit of the example
  still make their program in their own server.
- **A wait for a quiet server** before each counted request replaces the three edits of 125 functions, which brought the holder into another state.
  Since step 4 of the holder, a holder searches for free memory itself after 100 ms without a request, so no counted request pays for a search. The
  spread also got smaller: the reports of a failed test differ by 0.00 to 0.06 % between three runs, and before by up to 0.6 %.
- **Fewer runs of `load`:** two counted runs in place of five, because its instructions differ by 0.1 %.
- **Left to the run of each day:** the memory of the server; and the check that the compiler as a
  file gives the same bytes as the code of the tests. `SelfCompileTest` and the program `CompilerRounds` check the same code before a land.
- **Seven records moved** with the new way to measure, not with the code. A holder that loaded its program from the store needs less for three queries
  than a holder that made the program itself: `compare` −44 %, `list` with a text −19 %, `show` of the whole program −12 %. The three
  reports need 1.4 to 1.8 % less. The edit that no test reaches needs 3.2 % more. Why a holder that made its program needs more for a query is a
  question for step 7.
- **A finding for step 7: after a load from the store, each edit of a large program costs more.** The edit of `wrap` in the program that no other function
  reaches needs 73 million instructions in a server that made the program itself, and 111 million in a server that loaded it from the store: 52 % more. In
  the program in which `advance` reaches all, it needs 445 and 677 million. All of 24 edits after the load cost the same, so the loss stays
  until the server ends. Each start of a server with a store has this state.
- **Eight rows got new records with the word of the owner.** Several lands of 2026-12-22 were each worse by less than the step of a row, so none of them
  stopped, and the sum was 67 to 99 % of the step. The next branch with a small cost would get a stop for the cost of the others. The run of each day in
  step 6 must name each row that used more than half of its step.
- **The package compiled again in most runs.** Each worktree has its own compiled file of `Giulia` in one folder, and the environment of this machine keeps
  only four files of a package. With 26 checkouts, the sessions deleted the files of each other: the logs of the jobs name 144 runs that compiled
  the package again, for 28 s on average and 67 minutes together. [Setup.jl](../../test/Setup.jl) now sets the limit to 40 files for the processes of the
  tests, which needs 1.5 GB. It helps when each branch has this line, because a process without it still deletes the others.

### 19.6 A land can make a row 2 % worse without a question

Built on 2026-12-22. The owner asked if the tests before a land can get faster, because the other agents wait for them. The tests were not the slow part. A
complete check of the branch of the closures took about 15 minutes: the random comparisons 10 minutes, all tests 2 minutes, the new seed 2 minutes, and the
exact run 40 s. A part of the wait came from the guard: `facts` passed its tests at 20:36 and got the word of the owner about four worse rows at about 21:09.

The owner decided a limit of 2 % for one land ("yes, send both points and build the 2 % limit"):

- **`exact` stops as before** at each value that is worse than its record by more than the step. So no loss passes without a line in the diff of the table.
- **`record --reason` writes a loss of up to 2 %.** The comparison uses the record on `main`, so a branch can not add up several losses of 2 %.
- **`--owner` is for a larger loss,** and for a loss that goes over a limit of a plan which holds on `main`. Without it, `record` refuses the value.
- **`exact` lists the records that the branch makes worse** than those of `main`, with their share. The report of the land names them.
- **What the limit does not see:** many lands with 1 to 2 % each. The report of each day in step 6 gets the sum of the losses for this.
- **It does not cover each question of that evening.** The largest loss of `facts` was 10.9 %.

### 19.7 The exact run needs 4 cores

Built on 2026-12-22. A job that asks for 8 cores waited for minutes, because small jobs held most of the 24 cores that the jobs can use. So only the branch
that landed made the exact run. The session that keeps the order of the lands asked if the run works with 4 cores.

- **Each server gets 4 processors in place of 8.** Two of the 95 exact rows moved, and both got better, because fewer processes compile: `set` with 100
  texts by 3.1 %, and an edit of 100 definitions by code by 2.6 %.
- **Five parts run at a time in place of six,** so the run needed 4.5 GB in place of 7.5 GB.
- **The time:** 70 s from its start to its end on 4 cores without a compile of the package, and 44 s on 8 cores with the form before.
- **The counter chooses the processors by its process number.** With the first ones for each command, all servers of a job with 8 cores would use the same 4.
- **The gain is the wait:** a session can make the exact run before its turn, beside the checks of the branch that lands.
- **The four rows `from the edit to its results` have one processor since 2026-12-30,** with the word of the owner. 19 of 120 single edits of one commit were 5.97 million instructions higher or lower than the others. One rule gives all values:
  48.0 million for the request in the large program, 2.4 million for each compile process that starts, and 5.9 million for each one that gets a function. With 4 processors, three processes start, and one, two or three get a function. The
  five edits of a row, in millions of instructions:

  | Row | 4 processors | 1 processor |
  |---|---|---|
  | all others reach `wrap` | 56.8, 62.8, 63.0, 57.1, 63.3 | 46.0, 46.1, 46.3, 46.3, 46.5 |
  | no other reaches `wrap` | 67.1, 72.9, 66.8, 66.9, 67.0 | 56.3, 56.2, 56.2, 56.2, 56.2 |
  | `advance` reaches all | 276.0, 276.0, 270.1, 276.1, 270.0 | 265.3, 265.2, 265.3, 265.3, 265.3 |

## 20. What the probes for step 7 found

Made on 2026-12-22, on the commit 5ad9f10b, for the question of the owner which changes can improve the numbers against Julia. Nothing of it is in the
product. [program-losses.jl](../../probe/program-losses.jl) builds the programs with a changed server, and
[compare-executables.jl](../../probe/compare-executables.jl) runs the executables in turns with stock Julia.
[program-losses.patch](../../probe/program-losses.patch) has all changes of the probes for this commit. The least of 3 to 5 runs counts. Other sessions
loaded the machine, so a time has an error of about 5 %, and the times of Julia for `GrownArray` and `Shapes` moved more. The instructions are exact.

### 20.1 Each change alone

| Change | Gain | Cost and limits |
|---|---|---|
| **A call with an open value compares the type numbers in its code** and calls the method. With one method that takes all types, it compares nothing. | `Shapes` 5.5 to 1.9 µs, `GrownArray` 101 to 65 µs, with 77 % and 55 % fewer instructions | 128 more bytes in `Shapes`, and 640 fewer in `GrownArray`. The run process stays the way for each other case. |
| **Alias notes (TBAA)** for the header of an array, elements, fields, and words of the machine | `Fannkuch` 14 % less time, the others up to 3 % | text for each load and store |
| **A copy of a small function holds its own copies,** and LLVM decides which ones it puts in place | `Mandelbrot` 15 %, `MatrixProduct` 10 %, `Fannkuch` about 10 % less time | without a limit, only for small programs. The compiler as a program: limit 20 gives 1.7 % fewer instructions and 0.5 % more size, limit 40 gives 5 % and 76 %, limit 80 gives 5 % and 323 % |
| **One counter of passes for each function,** in place of one for each `while` loop | `Quicksort` 10 % and `Fannkuch` 7 % fewer instructions, 2 to 3 % less time | without any check, `Quicksort` needs 12 % and `Fannkuch` 18 % less time, and both are as fast as Julia |
| **A search after 64 MB** in place of 256 MB | 67 MB in place of 262 MB, the same times | the compiler as a program needs 31 % more instructions, because many of its values live |
| **A search after 8 MB** | 10 MB in place of 262 MB, `GrownArray` and `Shapes` 14 to 20 % less time, because the pages stay in the cache | `BinaryTree` 19 % more time |
| **Code for the processor of this machine** in an executable | `MatrixProduct` 7 %, the others 0 to 3 % less time | the executable runs only on such a processor. Stock Julia has this advantage in each comparison |

A limit that follows the memory in use solves the problem of the compiler: a search after 32 times the bytes that live, at least 8 MB and at most 256 MB.
The compiler then keeps its numbers, and `BinaryTree` needs 85 MB and 3.3 % more instructions. With at least 64 MB, no small program needs more than about
2 % more instructions.

### 20.2 All changes together

Without the code for this processor, and with a search after 64 MB. The columns with Julia divide by the time of stock Julia in the same minutes.

| Program | Now, µs | With the changes, µs | Now / Julia | With the changes / Julia |
|---|---|---|---|---|
| `Fibonacci` | 18.6 | 17.8 | 0.69 | 0.66 |
| `BinaryTree` | 410 | 438 | 0.36 | 0.38 |
| `TextWork` | 31.7 | 31.5 | 0.35 | 0.34 |
| `Bodies` | 19.4 | 19.3 | 1.04 | 1.03 |
| `Quicksort` | 268 | 279 | 1.18 | 1.23 |
| `MatrixProduct` | 22.2 | 20.7 | 1.18 | 1.10 |
| `Mandelbrot` | 128 | 109 | 1.26 | 1.06 |
| `Fannkuch` | 87.4 | 66.4 | 1.46 | 1.11 |
| `GrownArray` | 101 | 70.5 | 2.07 | 1.44 |
| `Shapes` | 5.5 | 1.9 | 2.83 | 0.99 |

With a search after 8 MB, `GrownArray` is at 1.16 and `Shapes` at 0.79. All variants gave the same results as the executables of now.

### 20.3 What did not help

- **A larger limit for the copies alone.** With 40 nodes in place of 20, `Mandelbrot` needs two times the time: the copy of a larger function calls its own
  small functions through the table.
- **The pass IRCE of LLVM after the others.** `MatrixProduct` needs 26 % fewer instructions, but 30 % more time.
- **The compiler as a program** gains almost nothing from the changes of the code: between 1 % more and 5 % fewer instructions. In a profile, the search
  and the correction of the pointers after a move are about 20 % of its time, the copies of memory 7 %, and the clear of pages 7 %.

### 20.4 The order that these numbers suggest

1. The direct calls. They have the largest gain, and also a program of an agent with abstract types gets it.
2. The limit of the search that follows the memory in use.
3. The alias notes.
4. The copies that hold copies, with the limit of now.
5. A cheaper check in a `while` loop. It needs a new idea, because one counter for each function gives only a small part of the possible gain.

Each one is a land of its own with the exact run. The direct calls change what `select f(T)` depends on: its code then names the methods, so an edit that
adds a method makes this code again. The probe did not measure this cost for an edit.

## 21. Round 2: direct calls

Built on 2026-12-22 and 2026-12-23, after the word of the owner: "yes, build the direct calls, then the memory limit". The owner approved the land and the push of this round and of
round 3 on 2026-12-23, with the exception to decision 67 and with the two rows of section 22.2 that are above 2 %.

### 21.1 The design

[Decision 161](../../documentation/design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process) has the rule, the
alternatives and the cost. The facts that decided it:

- **It makes an exception to decision 67 of the owner:** an executable has the same form of code as the tests. The calls go through the program table as before. Only the slot
  `select f(T)` has a second form, which finds the method itself. The question to the owner did not name this, so the report of the round must.
- **The tests keep the old form.** A test records which method won for which types, and a new method runs again only the tests whose selection it changes. Direct code has no record.
- **A new kind of question, `ASK_DIRECT_CODE`,** gives the second form. `giulia build` and the seed ask it. Tests, `giulia run`, instances and `explain` do not.
- **`collect` keeps the direct code of a program after a build,** as it keeps the other code of an executable. Without this, the next build made it again.
- **A keyword and a written type of an `invoke` get no test.** `main` got both for calls with values of open types after this round was built, so the merge has this rule and its tests.
- **`giulia run` keeps the old form.** It takes a new program while it runs, and it names the changed slots with the answers of the tests. A program that runs there does not get the gain.

### 21.2 The numbers

One call in a loop over 1,000 values, with [open-call-limit.jl](../../probe/open-call-limit.jl). The machine was loaded, and the instructions are exact.

| Methods | Run process, values in a random order | Direct code, values in a random order | Run process, one type | Direct code, one type |
|---|---|---|---|---|
| 2 | 12.1 ns, 174 instructions | 1.1 ns, 19 | 7.5 ns, 174 | 1.0 ns, 20 |
| 8 | 14.3 ns, 174 | 1.4 ns, 23 | 7.6 ns, 175 | 1.0 ns, 24 |
| 32 | 15.1 ns, 176 | 1.8 ns, 24 | 7.7 ns, 176 | 1.4 ns, 25 |

LLVM makes one jump from the tests of the types, so 32 tests need as much time as 4. The limit of 32 bounds the work of the compiler, and not the time of a call.

The exact run, against the records of `main`:

| Row | Before | After | Change |
|---|---|---|---|
| `Shapes`, instructions of a round | 117,379 | 26,175 | 78 % fewer |
| `GrownArray`, instructions of a round | 1,503,297 | 662,054 | 56 % fewer |
| the size of `GrownArray` and `Shapes` as files | 136,417 and 137,249 bytes | 135,777 and 137,313 bytes | 640 fewer and 64 more |
| the size of the compiler as a file | 1,138,657 bytes | 1,160,161 bytes | 1.9 % more |
| a build without an edit | 625.5 million | 637.6 million | 1.9 % more |
| the first build of the compiler, and a build after an edit | 75,484 and 705.5 million | 76,780 and 717.5 million | 1.7 % more |
| the compiler as a file compiles its source | 8,358 million | 8,467 million | 1.3 % more |
| `load` of 10,000 functions | 35,473 million | 35,673 million | 0.6 % more |
| from an edit to its results, all functions reach the edited one | 62.85 million | 63.18 million | 0.5 % more |

Most of the losses come from the new source of the compiler: it has 8 more functions, and the rows of the compiler compile its own source. Each loss is below the 2 % of one land.

The time in turns with stock Julia: `Shapes` 5.42 to 1.77 µs, and Julia needs 1.23 µs. `GrownArray` 108 to 73 µs, and Julia needs 46 µs. In the probe of section 20 Julia needed 1.9 µs for
`Shapes`, so the ratio of this program to Julia moves between 1.0 and 1.4.

### 21.3 The checks

- **Tests:** two new test sets in [LanguageTest.jl](../../test/LanguageTest.jl) with a program for each form of the call: 85 calls, with and without copies of small functions, in both forms, and each
  gives the result of stock Julia. "the language" compares the whole program of the language in both forms too. After the merge with `main` the program also has a call with a keyword and
  an `invoke` with a written type, so it has 115 calls.
- **Random comparisons:** `language` 40 rounds, `memory` 24, `questions` 8, `store` 8, `executables` 8 and `builds` 8, with no difference. `language` and `memory` take one of the two forms by chance for each
  program, and `questions` compares the kept answers of both.
- **Test files:** LanguageTest, QuestionTest, BuildTest, NewServerTest, InstanceTest, ProgramRunTest, ExplanationTest, TestRunTest, SeedTest, OperationServerTest, MeasureProgramTest, NamesTest and
  DocumentationTest pass. All test files pass on the joined branch (section 22.7), and it is on `main` since ec5593f2.

## 22. Round 3: the limit of the search follows the live values

Built on 2026-12-23, after the same word of the owner. [Decision 162](../../documentation/design/architecture-decisions.md#162-the-next-search-starts-after-32-times-the-bytes-that-live-from-64-mb-to-256-mb)
has the rule and the alternatives.

### 22.1 What the work found

The rule of section 20 was not enough: a search after 32 times the live bytes, from 64 MB to 256 MB. It needs the live bytes of the last search, and before the first search nobody knows them. A run of the
compiler that takes 64 to 256 MB then has a search that it did not have, at a time when almost all of its memory lives. The table has the instructions against the records of `main`. The direct calls of
section 21 are in each column.

| Row | First search at 256 MB | At 128 MB | At 64 MB | At 64 and 128 MB, each gives up | **At 64 MB, gives up** |
|---|---|---|---|---|---|
| a build without an edit | +2.4 % | +9.3 % | +4.1 % | +5.9 % | **+2.5 %** |
| a build after an edit of one function | +2.1 % | +8.8 % | +3.3 % | +5.7 % | **+2.2 %** |
| the compiler as a file compiles its source | +1.4 % | +2.8 % | +2.5 % | +2.0 % | **+1.7 %** |

So the first search gives up when more than 2 MB live. A bound of 1 MB costs the same, and with 0.5 MB `BinaryTree` keeps its 268 MB.

### 22.2 The numbers

The complete exact run with both rounds, against the records of `main`:

| Row | Before | After | Change |
|---|---|---|---|
| memory of the work of `Shapes`, `GrownArray`, `TextWork` | 266 to 267 MB | 66 to 67 MB | 75 % less |
| memory of the work of `BinaryTree` | 268 MB | 102 MB | 62 % less |
| `BinaryTree`, instructions of a round | 8.07 million | 8.22 million | 1.9 % more |
| `GrownArray`, instructions of a round | 1,503,297 | 669,762 | 55 % fewer |
| `Shapes`, instructions of a round | 117,379 | 26,276 | 78 % fewer |
| **a build without an edit** | 625.5 million | 641.2 million | **2.5 % more** |
| **a build after an edit of one function** | 705.5 million | 721.7 million | **2.3 % more** |
| the size of the compiler as a file | 1,138,657 bytes | 1,158,945 bytes | 1.8 % more |
| the compiler as a file compiles its source | 8,358 million | 8,491 million | 1.6 % more |
| an edit of 100 definitions by code | 1,268 million | 1,282 million | 1.1 % more |
| the edits of an agent, five rows | | | 0.4 to 0.8 % more |

Two rows are above the 2 % that one land can lose without a question. The memory limit has 0.2 % of it, and the direct calls the rest. These rows also move with each change of the text of the server,
also of code that a build does not run: with the old text of `Collect.gl`, a build without an edit needed 644.3 million, and with the new one 641.2 million.

The time in turns with stock Julia, the least of 3 runs: `Shapes` 6.3 to 1.9 µs with Julia at 1.7 µs, `GrownArray` 124 to 65 µs with Julia at 45 µs, `TextWork` 30 to 31 µs with Julia at 108 µs. For
`BinaryTree`, 4 runs in turns gave 922 ms before and 952 ms after as the least time, with 27 % fewer page faults. It has 25 searches in place of 6, and the longest one needs 4.0 ms in place of 7.1 ms.

**The checks:** BuildTest, LanguageTest, InstanceTest, HolderTest, ProgramRunTest, QuestionTest, SelfCompileTest, NamesTest and DocumentationTest pass. The random comparisons `memory` with 12 rounds,
`language` with 12, `executables` with 6, `instances` with 6 and `store` with 4 give no difference. The four programs give the same number with the old and the new executable.

### 22.3 A row that is not exact

"from an edit of an older program to its results, 1 edits by others, instructions" has two values: 427.6 million and 464 million, which is 9 % more. All five samples of one run have the same one. Both came
with a first search after 256 MB and with one after 64 MB: 427.6 in 7 runs, and 464 in 6 runs of this evening. So `exact` can stop a branch that changed nothing. The cause is not known. The row with 20 edits by others had
the smaller value in each run.

### 22.4 What is missing: a profile with names

The work of this evening needed three questions that no tool of the project answers: which part of a search costs the time, why a build needs 0.5 % more after a change of code that it does not run, and what the two states of 22.3 do differently.
`perf` takes samples of the server and of an executable, but it shows only addresses, and the code has no frame pointers, so it can not follow the calls. The owner asked for the tools in the same evening.
The owner ordered such a tool on 2026-12-23: [the plan of the profile](a-profile-names-the-functions-that-cost-time-and-memory.md). Its command `giulia profile` needs no frame pointers.

### 22.5 The land together with the profile

**The owner, 2026-12-23:** rounds 2 and 3 land together with steps 1 and 2 of the profile, with `giulia` 3.8 % larger. The joined branch also has the small forms and `main` a5459ec6.

The exact run on it shows two rows above 2 % that no branch had alone. The memory of the compiler as a file is 3.9 % more, and the memory of the work of `CompilerRounds` 5.8 % more. The cause is the place of the last search
for free memory. The compiler of `small-forms` and the new one, each with the source of both:

| Compiler | Source of `small-forms` | Its own new source, 0.7 % larger |
|---|---|---|
| of `small-forms` | 383,708 kB | 393,692 kB |
| of this branch | 383,464 kB | 393,964 kB |

Each of these runs has 5 searches. With 60 more small functions in the old source, both compilers need 376 MB. So the number follows the text that the compiler reads, and the new compiler needs 0.1 % more for the same text.

**The owner, 2026-12-23,** approved a limit for three rows of this land, against the records of `main` just before it: the largest memory of the compiler 8 % more, the memory of the work of `CompilerRounds` 8 % more, and the seed in
git 3 % more. The land asks again when a row is over its limit, or when another row is more than 2 % worse than before.

**The exact run of the land,** on fad9ff86 with all branches before this one: the largest memory of the compiler is 0.7 % more, the memory of `CompilerRounds` 1.6 %, the seed 1.3 % and `giulia` 2.5 %. So all are inside the limits.
**The owner, 2026-12-23,** accepted two more rows:

- A round of `GrownArray` needs 3.3 % more instructions, 560,016 to 578,246. The earlier first search costs this: with a first search after 256 MB, the row is at 560,855. The program uses 75 % less memory.
- A rename of a function with 1,000 callers needs 11 % more than its record. This land does not change it: six runs before it have the mean 2,259,751, and six runs with it 2,244,276. The row moves by about 4 % between runs.

### 22.6 The first profile of the programs

**The owner** asked for a profile of the programs of the measures on 2026-12-23. `giulia profile` ran each of the eleven programs with the code of the tests, about 1,000 samples each.

| Program | Code | Machine | Search | The method with the most time of its own |
|---|---|---|---|---|
| `Shapes` | 25 % | 72 % | 4 % | `run_shapes`, 100 % |
| `GrownArray` | 31 % | 46 % | 23 % | `run_grown_array`, 95 % |
| `TextWork` | 56 % | 38 % | 6 % | `make_digit_text`, 74 % |
| `BinaryTree` | 93 % | 3 % | 4 % | `count_nodes`, 72 % |
| the six others without a compiler | 100 % | 0 % | 0 % | one loop each, 67 to 100 % |
| the compiler compiles its source, 8 rounds | 63 % | 24 % | 13 % | `append_text!`, 16 % |

The 72 % of `Shapes` are the selections of the tests. An executable has direct code there.

The compiler with no search, 2,104 samples:

- **39 % of the time builds texts byte by byte:** `get_text_part` 12 %, `append_text!` 8 %, `make_text` 8 %, `append_filled!` 5 %, `join_texts` 3 % and `append_number!` 3 %. Each has a loop with a `push!` for one byte. **An idea:** one copy
  for all bytes of a text. The probe of 22.8 shows no gain.
- **13 % looks for names in the table of texts:** `find_place` 7 % and `compute_text_hash` 6 %.
- **4 % is `find_line_stop`** in [Note.gl](../../compiler/Note.gl). For each construct it goes through all comments up to the end of the text. The comments are in order, so **an idea:** it can stop at the first one behind its limit. The probe of 22.8 shows a gain.

A profile of one round with its five searches gave 14 % to `append_filled!`, because a search came in it. With 8 rounds it has 4 %, and with no search 5 %. The requests of the server have no profile before step 4 of
[the plan of the profile](a-profile-names-the-functions-that-cost-time-and-memory.md).

### 22.7 The checks of the joined branch

On f5c68ade, which has the final seed of 3,473 functions, all 61 test files pass, and eight comparisons find no difference: `language`, `memory`, `scopes`, `queues`, `executables`, `questions`, `servers` and `builds`.

**A round of `questions` needs up to 4.6 GB.** The largest memory without files of the process, read four times in each second:

| Run | Limit of the collector of Julia | Largest memory | Time |
|---|---|---|---|
| seeds 1001 to 1003 | that of the job, 7 GB | 4,159 MB | 115 s |
| seeds 1006 and 1007 | 2,250 MB | 4,618 MB | 84 s |
| seed 1007 | that of the job, 7 GB | 4,618 MB | 48 s |

The limit does not change the memory, so it is not free memory that Julia did not give back yet. **A guess, not measured:** a round changes functions of the compiler and makes machine code for them again, and the process keeps the code of each
change, because Julia does not free the modules. **Open, for a round after the land:** find what the memory is, and let a round use less of it.

### 22.8 The probe of two ideas of the profile

**The owner** asked for this probe on 2026-12-23. Each compiler is a file that `giulia build` made, with the source of f9dd5614 and the changes of its row. Each one compiles the same source, that of f9dd5614. The processor time is the least
one of 15 runs in turns, on a machine with other work, so a difference of 2 % says nothing.

| Compiler | Instructions | Processor time | Largest memory |
|---|---|---|---|
| f9dd5614 | 8,423 M | 733 ms | 391.6 MB |
| the search for comments ends early | −8.9 % | −5.2 % | −0.1 % |
| and the texts get their size first | −8.0 % | −7.0 % | +3.7 % |
| and `append_text!` and `get_text_part` are functions of the machine | −8.1 % | −6.0 % | +3.3 % |

The first three compilers write the same text for LLVM, byte for byte. The last one gives other code to these two functions, so its text differs.

- **The early end gives all of the gain.** `find_line_stop` in [Note.gl](../../compiler/Note.gl) returns at the first comment that starts at `limit` or behind it. The comments are in the order of the text, so no later one can count. Without this end, the work
  grows with the square of the number of comments. So a text with one definition gains little; this is not measured.
- **The size first gives nothing.** It needs 1 % more instructions than the early end alone, and 3.7 % more memory. The copies in the machine change this by 0.2 %. Both changes are out.

**The owner, 2026-12-23:** the early end gets a branch of its own after the land of `measures`. The steps:

- [x] Make the branch `comment-search` from `main` when `measures` is there, and change `find_line_stop`.
- [x] Add a test of a text with comments before the limit and behind it. A comment can not start at the limit, which is the place of a statement or of an `end`. The test is in
  [PrinterTest.jl](../../test/PrinterTest.jl), because Julia can not make the struct that the function needs. It finds each of four faults in the new code, and it accepts the old
  form. The tests of the reader, the printer, the whole text, the files, the load and the queries pass. The comparisons `reader` with 32 rounds and `printer` with 40 rounds find no difference.
- [x] Measure an edit too, because the probe measured only the source of the compiler. The median of 7 edits, and of 3 for the whole text:

  | Edit | Before | After | Change |
  |---|---|---|---|
  | a function with 1 line | 4.53 M | 4.56 M | in the spread of 4 % |
  | a function with 20 comments | 6.85 M | 6.89 M | in the spread of 3 % |
  | a function with 200 comments | 30.3 M | 29.2 M | in the spread of 13 % |
  | `set --whole` with the source of the compiler | 4,936 M | 4,163 M | −15.7 %, with a spread of 0.8 % |

- [x] Run `CloneTest` and `SeedTest` with the committed seed: 11.1 % and 0.2 % of the budget. The branch makes no seed of its own. The branch `open-operations`, which lands after it, makes the next
  one, because each seed adds about 3.3 MB to git.
- [x] Merge the last commit of `tasks` (2b65b494) and make the exact run on 96dadfa1. 14 test files pass, `CloneTest` with 12.0 % of the budget. Three rows are better by more than their step and
  have new records:

  | Row | The record of `tasks` | This branch | Change |
  |---|---|---|---|
  | the compiler as a file compiles its source | 9,863 M | 8,902 M | −9.7 % |
  | the compiler as a file compiles its source of 2bb1785 | 3,852 M | 3,662 M | −4.9 % |
  | a round of `CompilerRounds` | 9,962 M | 8,994 M | −9.7 % |

  One row is over its step: `show main wrap` after an edit of 100 functions of another branch, 2.1 % over its record. This is not the work of the branch (section 22.9), so it gets no record here.
- [x] The owner said yes to the land and the push on 2026-12-23.

### 22.9 Why the row of the rename moves

The least of 10 counts of `a rename of a function with 1000 callers, instructions` moved by 10 % between three exact runs of one commit, and by 3 to 5 % in the history. Section 19.1 took the
least value because a search for free memory could be in the median. Each counted request waits for a quiet server now (section 19.5), so this reason is gone.

**The counts have steps of about 50,000 instructions.** Five requests of `show main wrap` gave 1,869, 1,959, 1,969, 1,913 and 1,916 thousand in one run, and 1,869, 1,858, 1,868, 1,913 and
1,916 thousand in another one.

**The cause is the work of the server at each event.** [Server.gl](../../server/Server.gl) reads the table of the holders before each wait and after it, for the pauses, and again for a message.
The server handles some events after the answer to a request, so the time decides which of them the count has. A connection that sends nothing:

| The table has | The connection comes | The connection ends |
|---|---|---|
| no row | 4,037 | 14,151 |
| one row | 17,653 | 27,767 |
| two rows | 29,593 | 39,707 |

So a row costs about 12,000 to 14,000 instructions at each event, while no holder ends and nothing changes. The program reads the 344 bytes of a row one by one.

The range of a row between three runs, in % of its median, for the two ways to take its value:

| Row | The least | The median |
|---|---|---|
| a rename of a function with 1000 callers | 9.96 | 1.18 |
| `show main wrap State work_1` | 1.88 | 0.05 |
| `compare main other` | 1.07 | 0.02 |
| `uses main wrap` | 1.82 | 1.62 |
| `show main wrap` | 2.92 | 4.66 |

**The probe of a cheap read of the table:** `list_holder_rows` in [Holder.gl](../../server/Holder.gl) reads the table into an array of `Int`, so each number is one element and not eight bytes, and only
the bytes of the name need a loop. It changes seven lines. With one row, an event needs 2,700 instructions more than without a row, and not 13,600. The median of 12 requests `show main wrap` on 2 processors falls from 1.488 M to
1.384 M, which is −7.0 %. Their range falls from 2.7 % to 1.3 %, and 10 of the 12 are in 0.4 %. The time is not measured.

**The row `show main wrap` after an edit of 100 functions of another branch** has the same fault. Its record is 28.77 M, and six branches measured 29.3 M on 2026-12-23, so the exact run stopped each of
them. The history has 96 exact runs of this day. In a run, one count of five can be about 0.3 M lower than the others, and this is seldom at a load below 14. The largest count of a run is stable: 29.25 M at
12:37 and 29.45 M at 17:29. So the record is such a low count, and the code of the day costs about 0.7 % more, in small parts from some lands.

**The owner approved the proposal on 2026-12-23,** on the branch `holder-table`, which starts from `comment-search` and lands after it:

- [x] Make the read of the table cheap: `read_file_words` in [System.gl](../../server/System.gl), and `list_holder_rows`. The counts are those of the probe: 1.488 M before and 1.384 M after. A new test in
  [HolderTest.jl](../../test/HolderTest.jl) gives a holder to branches with names of 1 to 9 and of 200 bytes.
- [x] Take the median of the counts in place of the least. The function for the least value is gone.
- [x] Show the range of each row with ten exact runs of one commit, e8805ba5, on 2026-12-23 at a load of 9 to 15. The range of a row between the ten runs, in % of its median, for each row of a
  request that moves by more than 1 % in one of the two ways:

  | Row | The least | The median |
  |---|---|---|
  | `show main wrap` | 8.24 | 1.25 |
  | `uses main wrap` | 6.16 | 1.32 |
  | `show main wrap State work_1` | 5.68 | 0.91 |
  | a rename of a function with 1000 callers | 5.50 | 1.97 |
  | `show main wrap` after an edit of 100 functions of another branch | 1.08 | 0.40 |

  Each other row of instructions moves by at most 0.6 %. The step of the first four rows is 200,000 instructions and that of the last one 500,000. Each range is
  below its step, so none of the five stops a branch that changed nothing. The rows have new records with
  this reason. That of `show main wrap State work_1` is 3.8 % higher, because the old one was a rare low count: the least counts of the branches before were 2.59 to 2.65 million, and the median is 2.53 million now. The owner approved the change with its new records and the land on 2026-12-23.

### 22.10 The towers of Hanoi against C and Julia, and a print without a text

**The owner** asked on 2026-12-23 how fast [the towers of Hanoi](../../example/hanoi.gl) are against C and Julia, and if the comparison is fair. 20 disks print 1,048,575 lines. The time is the least one of
runs in turns, on a machine with other work.

| Version | Its code | Its output | To `/dev/null` | To a file |
|---|---|---|---|---|
| Giulia before | LLVM, `O2`, each x86-64 processor | each line alone | 127 ms | 217 ms |
| Giulia with the print of this section | the same | each line alone | 120 ms | 201 ms |
| C with `write` | gcc, `O2`, each x86-64 processor | each line alone | 157 ms | 238 ms |
| C with `printf` | the same | a buffer | 44 ms | 48 ms |
| Julia with a `flush` after each line | `O2`, this processor | each line alone | 274 ms | 516 ms |
| Julia, without its start | `O2`, this processor | a buffer | 144 ms | 227 ms |

With code for this processor, C with `write` needs 164 and 228 ms, and C with `printf` 46 and 49 ms. So the code for the processor changes nothing in this program, and the buffer changes the most.

**The cause of the memory:** `println("Move disk $count from $from to $to")` made a `String` first and then printed it. So 20 disks needed 42.7 MB. The machine takes the parts of a print in a row, and
the parts of a text have the same form. **The owner approved the change on 2026-12-23,** on the branch `print-parts`:

- [x] A print gives the parts of a text to the machine as they are, also those of a text in a text. No `String` is made, so a method that declares `makes_nothing` can print such a text. All values run before the
  output starts, as before. [LlvmOperation.gl](../../compiler/LlvmOperation.gl), [Checker.gl](../../compiler/Checker.gl) and [Summary.gl](../../compiler/Summary.gl) use one function for the parts.
- [x] The program needs 1.7 MB in place of 42.7 MB, and 22 % fewer instructions: 548.6 M in place of 699.7 M. [PrintTest.jl](../../test/PrintTest.jl) compares nested texts, texts with side effects and texts
  with an exception with stock Julia.
- [x] The exact run with both changes, on the merge with `short-forms` 37fd9f7d: each rule holds. Against the records of `short-forms`, a round of `CompilerRounds` needs 0.03 % more instructions and
  `set --whole` after a change of one function the same. The compiler has one function more.

## 23. Three questions of the owner about the speed: the buffer, the processor and the check in a loop

**The owner, 2026-12-23,** after the comparison with Julia and C: "we can have a buffer if that helps. Also, we should compile for the native CPU by default unless a different is asked for. As for the check in the
loop, we should think about that". The points below are proposals of the assistant. **The owner approved them on the same day:** "yes, build the buffer and native code, probe the page read".

- [x] The buffer (23.1). [Section 23.4](#234-the-buffer-and-the-native-code-as-built) has the results.
- [x] The native code (23.2).
- [x] The probe of the read of a page (23.3). [Section 23.5](#235-the-probe-of-the-read-of-a-page) has the results. It changed nothing in the product.
- [x] The towers of Hanoi in the measures, against Julia and against C, ([section 23.7](#237-the-towers-of-hanoi-in-the-measures)).
- [x] The read of a page in the `while` loops: not built. **The owner, 2026-12-24:** the count stays ([section 23.8](#238-a-fault-in-the-design-of-the-read-and-other-forms)).
- [x] The probe of the notes about writes and reads ([section 23.9](#239-the-probe-of-the-notes-about-writes-and-reads)). It changed nothing in the product.
- [x] An edit that joins cycles of calls solves the new cycle one time ([section 23.10](#2310-an-edit-that-joins-cycles-of-calls)). **The owner, 2026-12-25:** "Yes, land and push". On `main` since 2026-12-29 (8cba3b03f).
- [x] The notes in the product, with two repairs ([section 23.11](#2311-the-notes-come-back)). **The owner, 2026-12-24:** "I agree", and later "Yes, I approve the land". On `main` (35abd24f, 45e9f445).

**The owner, 2026-12-23,** after the results: "Yes to both". So `buffer-and-native` lands with new records for native code and with the three rows above 2 % of section 23.4, and the read of a page follows after this
land.

**Before this land, all 71 test files run** on the merge with `exact-types`, and not only those that the change reaches. On 0a3d70fc, which holds `steady-random` a604cfa3, only 31 of them ran. `SmallMergeTest` was not one
of them, and the session of `steady-random` found that it fails with a604cfa3. The repair is 1d7743b5, three lines in `server/MergeReport.gl`, and it comes with `exact-types`.

### 23.1 A buffer for the output of an executable

This changes P5 of [the plan of the print](../done/a-program-prints-values-and-reads-numbers.md) and
[decision 173](../../documentation/design/architecture-decisions.md#173-a-print-is-an-effect-of-a-method-and-not-of-a-test). In section 22.10, C needs 48 ms with a buffer and 238 ms without one for the same lines.

- **The buffer is that of the C library** (`stdout`). So the lines of a C library that prints with `printf` stay in the order of the program. This was one of the two reasons against a buffer.
- **At a terminal, each line goes out at once.** A file or a pipe gets blocks, as in C.
- **The text goes out** at the end of the run, also when an error ends it, and before the program waits: for a time, for a task or for input.
- **What stays lost:** the last block of a process that the system or a person kills. This was the other reason against a buffer.
- **`evaluate`, `explain` and the tests** keep their way. Their text lies in shared memory and makes no call of the system.

### 23.2 Code for the processor of this machine

- **`giulia build` makes code for this processor.** `--processor x86-64` makes a file for each x86-64 processor, as today. The store already keeps the code of both kinds, and the key of a block holds its kind.
- **The tests already run code for this processor.** So a build can perhaps take a block of the tests from the store and not compile it again. A
  probe must show it.
- **A file on another processor** must end with a reason and not with an illegal instruction. The file holds the name of the processor and the features that its code can use. The run process compares them with
  `cpuid` before the first call.
- **The seed and the server keep the code of each x86-64 processor**
  ([decision 83](../../documentation/design/architecture-decisions.md#83-the-server-and-a-seed-have-the-code-of-each-x86-64-processor)). The seed in git must run on each machine, and the server copies its own code
  into a seed. Native code made the compiler 3 % faster there.
- **The gain** in section 20: 7 % less time in `MatrixProduct`, and 0 to 3 % in the others. The comparison with Julia then has the same processor on both sides.
- **The cost:** the bytes of a file depend on the machine that makes it. The table of the measures already names its processor.

### 23.3 The check in a `while` loop

The check exists because a thread must stop at a known place: for a search, for a stop by a person, and for the turns of the tasks
([decision 59](../../documentation/design/architecture-decisions.md#59-a-thread-stops-at-a-check)). A `for` loop pays almost nothing. A `while` loop counts its passes, so it has two ways out.

A probe in C with clang 23 sorts 5,000 numbers as [Quicksort.gl](../../measure/Quicksort.gl) does, with the same bounds checks. The least of 7 runs in turns, on one core of a machine with other work:

| The check | Time of a sort | Against no check | What it needs |
|---|---|---|---|
| none | 220.8 µs | | a loop without a call can not stop |
| a count of the passes, as built | 257.7 µs | 17 % more | |
| the same, and LLVM unrolls the scans 8 times | 246.4 µs | 12 % more | more code |
| a read of a page in each pass; a stop takes the access to the page away | 241.6 µs | 9 % more | a signal handler |
| one comparison for the bounds of the array and for the end of the block | 236.5 µs | 7 % more | the compiler must see that an index moves by one in each pass |

In a loop that turns 2 to 7 numbers of an array around, as in [Fannkuch.gl](../../measure/Fannkuch.gl), the count needs 12 % more time than no check, and the read of a page 1 % more.

**The proposal:** the read of a page in place of the count, after a probe in Giulia with all programs of the measure. [Section 23.6](#236-the-design-of-the-read-of-a-page) has the design: one code for the tests and the
executables.

### 23.4 The buffer and the native code, as built

Decisions [182](../../documentation/design/architecture-decisions.md#182-an-executable-keeps-its-output-in-the-buffer-of-the-c-library) and
[183](../../documentation/design/architecture-decisions.md#183-a-build-makes-code-for-the-processor-of-the-machine) have the rules.

**The towers of Hanoi with 20 disks,** 1,048,575 lines, the least of 11 runs in turns on 2026-12-23, on 4 cores of a machine with other work. All programs have code for this processor. The time of a file of
Giulia and of C has its start in it, and Julia runs in a warm process:

| Program | Into a file | Into `/dev/null` |
|---|---|---|
| Giulia, a call of the system for each line | 207 ms | 119 ms |
| **Giulia with the buffer** | **30 ms** | **27 ms** |
| C with `printf` and its buffer | 46 ms | 43 ms |
| C, a call of the system for each line | 219 ms | 126 ms |
| Julia, as it prints without a word | 149 ms | 158 ms |

**Native code against x86-64 code,** the least of 21 runs in turns: `MatrixProduct` needs 9 to 10 % less time, `Quicksort` 3 % less, and the other eight programs of the measure stay within 1.5 %. The instructions
of a round fall much more: `GrownArray` 29 %, `MatrixProduct` 22 %, `Quicksort` 14 %, `Mandelbrot` 14 %, `Bodies` 12 %. So a count of instructions is no measure for the gain of vector code.

**Against Julia with code for the same processor,** the least of 3 to 7 runs in turns: `Fibonacci` 0.7, `BinaryTree` 0.4, `TextWork` 0.4, `Shapes` and `GrownArray` about 0.9, `Bodies` 1.0, `Mandelbrot` 1.1,
`Quicksort` 1.2, `MatrixProduct` 1.2 and `Fannkuch` 1.4 times the time of Julia. The medians of `Shapes` and `GrownArray` move much, because the times of Julia depend on when it searches for free memory.

**What the work showed:**

- **A build takes the blocks of the tests.** In the test of the option, the build makes 8 of 14 functions, and the tests gave the other 6. A function with a call of an open type has another code in a test, so
  the build makes it itself.
- **The text goes out also at a signal.** This is more than 23.1 says: `SIGTERM`, `SIGHUP`, `abort` and a crash write the buffer. Only `SIGKILL` loses it.
- **The order against a C function that calls `write` itself is another one.** The comparison `executables` found it: its start function wrote with `write` of C, and the text came before older prints. Its programs
  use `print` now. The output of C itself and of Julia into a file have the same limit.
- **The start of a file has 5 % more instructions,** 168,707 to 177,323. The run process uses 8 more functions of the C library for the buffer, and the loader looks up each name. This is about 2 µs of the 213 µs
  from the start to the end of a file. The check of the processor asks `cpuid` eleven times, and it costs almost nothing in this count.
- **The first build of the compiler has 6.8 % more instructions,** and its file is 1.2 % larger, because LLVM works more for the vectors of this processor.
- **An edit of `server/Llvm.gl` makes the first start of a clone 60 % more work.** Its hash is a part of the key of each block, so the second round compiled the server again: 448 G instructions in place of 276 G.
  `CloneTest` found it. The two new constants are in `server/Build.gl` now.
- **A measuring script must take away the variables of the tests.** `Setup.jl` sets `GIULIA_SEARCH_EACH` and two others. With them, `TextWork` needed 14 times its time.
- **The records** of the exact run can have the native code or the code for each x86-64 processor. The table already holds for one processor only, so native code costs no comparison. In the exact run of 4ddb9b7b,
  which has `main` 7ac756d4, 13 rows get better and 4 get worse. The owner accepted native code for the records, and each row above 2 %:

| Row that gets worse | Record | Now | Change | Reason |
|---|---|---|---|---|
| the first build of the compiler, `set` and `build` | 127.35 G instructions | 135.40 G | +6.3 % | LLVM works more for the vectors of this processor |
| from the start to the end of a file that only gives a number | 168,707 instructions | 177,047 | +4.9 % | 8 more functions of the C library for the buffer |
| the size of `giulia`, on the merge with `steady-random` a604cfa3 | 570,480 bytes | 583,672 | +2.3 % | the buffer and the table of the instruction sets, also in the small run process inside |
| a build after an edit of one function | 1.130 G instructions | 1.144 G | +1.2 % | LLVM, as in the first row |

**The common entry of 2026-12-24.** `CloneTest` needed 13.8 % of the budget on a merge with `exact-types`, and its limit is 13 %. A new clone compiles each function of the server that the seed does not have: 314 G
instructions in the first start in place of 269 G. So this branch lands together with `exact-types` (cfcf3a96) and `open-write-box` (09a681f8), with one new seed (ffad9769), and `CloneTest` needs 11.5 %.

- **The tests:** `CloneTest` and the 74 other test files pass, 44,076 checks. The comparisons `executables` (3 rounds), `builds`, `servers`, `questions`, `proof` and `language` (2 rounds each) find no difference.
- **The cost of the local test files** is 136.6 % of their budget. It is over the budget because of `exact-types`, which alone needs 145.3 % in a run of all files.
- **The exact run** against that of cfcf3a96: the rounds of `GrownArray` need 29 % fewer instructions, `MatrixProduct` 22 %, `Quicksort` 14 %, `Mandelbrot` 14 % and `Bodies` 12 %. The compiler needs 0.6 % fewer. The three
  rows that the owner accepted get worse by 6.1 % (the first build), 4.3 % (the start of a file) and 2.3 % (the size of `giulia`).
- **Three more rows are above 2 %.** The owner accepted them on 2026-12-24:

| Row that gets worse | cfcf3a96 | ffad9769 | Change |
|---|---|---|---|
| the file of `Shapes` | 240,673 bytes | 248,865 | +3.4 % |
| the file of `MatrixProduct` | 239,201 bytes | 244,065 | +2.03 % |
| the small run process that `giulia` carries | 231,448 bytes | 236,536 | +2.2 % |

The other files of the measure get 1.6 to 1.9 % larger. The buffer and the table of the instruction sets add 5,088 bytes to the small run process. Its constant data now ends 1,632 bytes after the end of a page, so each
file gets one page of 4,096 bytes more. The code of `Shapes` for this processor needs one page more too. A table without the names would save 1,344 bytes, which is not enough, and an error could then not name what the
processor does not have.

**The records of 2026-12-24** come from the exact run of 54edc37c, which also has the repair of `giulia save` and the longer pause of a holder. 11 rows get better and 18 get worse. The start of a file is
5.6 % above its record, 168,707 to 178,177 instructions: this branch adds 4.3 %, and `exact-types` adds 1.3 %, which was inside the step of the row. `CloneTest` needs 12.4 % of the budget on this code.

### 23.5 The probe of the read of a page

Three copies of the compiler wrote another check into each `while` loop, and each copy built the same programs. A `for` loop and the start of a function kept their check. The least time of 15 to 41 runs in turns on
2026-12-23, on 4 cores of a machine with other work, against the count of the passes as built:

| Program | A read of a page in each pass | A read of the number of the stop, and a comparison with 0 | No check |
|---|---|---|---|
| `Fannkuch` | **8 to 10 % less** | 1.7 % more | 11 % less |
| `Quicksort` | **5.5 % less** | 2.2 % less | 6 % less |
| the compiler | 0.5 to 2.7 % less | 2.3 % less | 1.3 to 2.8 % less |
| `GrownArray` | within 3 % | within 2 % | within 4 % |
| the other seven, which have no `while` loop that matters | within 1.5 % | | within 1.5 % |

- **The read of a page costs almost nothing:** it is within 3 % of a loop without a check. The file of the compiler gets 1.2 % smaller. Each pass has one instruction more and no second way out.
- **The probe read the program table,** which has the same cost as a page beside it. So it shows the time of the check, and no stop.
- **A read with a comparison does not help.** It would need no page and no signal, but the loop keeps two ways out. The probe read the word beside the number of the stop, which lies in the same line of the
  cache.
- **Against Julia,** `Fannkuch` would go from 1.4 to about 1.3 times its time, and `Quicksort` from 1.2 to about 1.15.

**What it needs.** A stop takes the access to the page away with `mprotect`. The next read gives a `SIGSEGV`, and the handler lets the thread continue at a piece of code that saves all registers on the stack, calls
`arrive_at_check` and goes back into the loop. The handler of a full stack already continues a run at another place. The search for free memory reads the stack, so it finds the values of the saved registers.

**The proposal of the assistant:** build it, as a step of its own after the land of the buffer and of the native code. It changes
[decision 59](../../documentation/design/architecture-decisions.md#59-a-thread-stops-at-a-check), which is one of the owner. The owner approved it.

### 23.6 The design of the read of a page

**Section 23.8 shows a fault in the points 1 and 3, and other forms of the read.** No right form meets the end of this step, so the count stays and nobody builds this design.

**What changes for a person: nothing but the speed.** Ctrl-C still stops a loop without a call in an executable, and a `finally` and a `disable_sigint` still delay the stop.

1. **The code.** A `while` loop reads the page in each pass and has no count, in a test, in an executable and in the server. **The owner, 2026-12-23:** "We want to share the compilation work". So there is one code, and
   a build takes the blocks of the tests from the store. A `for` loop, a loop over a text and the start of a function keep the count.
2. **The page.** The run process has one page, and its address is at a fixed place beside the program table, so the loop needs no register for it. `ask_for_stop` writes 0 into `checks_left` as today, and also takes the
   access to the page away.
3. **The arrival.** The handler of `SIGSEGV` knows the address of the page. It gives the access back, and lets the thread continue at a piece of code in assembler. This code goes below the 128 bytes under the stack
   pointer that LLVM can use without a word, saves the flags and all registers, also those of the vectors, calls `arrive_at_check`, and goes back to the read.
   `arrive_at_check` can switch to another task, which then arrives too. So the address of the read and all registers go on the stack of the task, and never into a fixed place. The reserve of 128 kB below the
   limit of the stack has room for them.
4. **A stop that must wait** does not close the page again by itself. The timer of the stop does it each millisecond **until the stop is taken** (`is_stop_asked` is false), and not only until the first arrival, as it writes
   0 into `checks_left` today. So a loop inside of a `disable_sigint` stays fast. The stop can also come while another task computes: `take_stop` then moves the first task to the front of the line, and this task gets
   the exception at its next check. When it is in a `while` loop there, only the timer brings it to a check.
5. **The search for free memory** reads the stack, and the saved registers lie there. So it finds each value that only a register has.
6. **The tests with `GIULIA_SEARCH_EACH_CHECKS`** start a search at each n-th check, and a `while` loop counts no more. With this setting, the run process closes the page at a counted check, so a `while` loop still
   arrives and searches.
7. **The traced run** (`runtime/TracedRun.c`) runs the same blocks in a process with a `SIGSEGV` handler of its own. So it needs an open page at the same place too.

**The count has no other use in a test today.** The owner decided on 2026-12-23 that a task of `@async` gives way only when it waits, also in a test
([the plan of the tasks](a-program-has-tasks-files-and-processes.md)). Its step 5 brings turns of 10,000 checks for the tasks of `@spawn`. The starts of functions and the `for` loops still count there, so the order
of a test stays the same in each run. Only a `while` loop without a call, such as `while !done[] end`, does not end its turn. A correct loop of this kind reads an atomic value, so step 5 can count this read as a check.

**A test on 2026-12-23 shows that no turn exists today.** The test starts a task with `@async` that sets a field of a `mutable struct`, and then waits with `while !signal.is_ready end`:

- **In Giulia** (code of 0a3d70fc, with the count) the test ends as `time_over`. With a `yield()` in the loop, it passes.
- **In stock Julia with one thread** the same function did not end in 6 s, and we stopped it. With the `yield()`, it gives `true`.
- **The code agrees.** `arrive_at_check` of `main` (8e3d67fe) starts a search when the setting asks for it, and handles a stop.
  Only this stop can move a task to the end of the line, and it closes the page too.

So no test gets a turn from the count today, and a program with tasks does not need to keep the count in its `while` loops. The build of this step runs the two tests again.

**What it costs:**

- The text for LLVM of each function with a `while` loop changes one time. A clone then compiles these functions of the server again in its second round, so the land probably needs a new seed.
- The run of a program with a loop can now stop at any pass, and not at each 1,024th one. So the random programs of the comparisons `executables` and `memory` run with a page that a timer closes at random moments, with
  a search for free memory at each arrival, and must give the results of stock Julia.

**Rejected: the read of a page only in executables.** Each function with a `while` loop then has two blocks, a build compiles them after the tests did, and the tests check another code than people run.

**The end of the step:** `Fannkuch` needs at least 6 % less time and `Quicksort` at least 4 % less, no program of the measure gets slower by more than 1 %, and each test of a stop passes with an executable. The
comparison `tasks`, `TaskTest` and `TaskLibraryTest` pass. One new test lets a stop arrive while another task computes and the first task is in a `while` loop without a call. When one of these does not hold, the count stays, and the plan gets the reason.

### 23.7 The towers of Hanoi in the measures

**The owner, 2026-12-24:** "yes, add Hanoi with both rows after the land". No program of the measures prints lines today, so nothing guards the gain of the buffer and of the print without a text. Only the count of the
writes has a test ([PrintTest.jl](../../test/PrintTest.jl)). This step comes before the read of a page, because it is small.

1. **The program** `measure/Hanoi.gl` prints the steps of [the towers of Hanoi](../../example/hanoi.gl). A round moves a fixed number of disks. It has the rows of the other programs, also those against Julia, and
   the outputs of the systems must be the same, line by line.
2. **The C version** `measure/Hanoi.c` prints with `printf`. It is built with `-O2` for the processor of this machine, and it has a buffer of 64 kB as Giulia has. So the row compares the code and not the size of the
   buffer. The new rows are the processor time of a round in C, and Giulia against C with the limit 1.
3. **No start counts,** for no system, because a round is the difference of two runs. So the ratios can differ from the first ones of 2026-12-23: 0.20 against Julia and 0.65 against C.
4. **Before each land** the exact run compares the size of the file, the instructions of a round and the memory of the work. The two ratios are times, so only the run of the times compares them. No timer starts that run
   before step 6 is done.

**The end of the step:** the rows have records, and a version of Giulia without the buffer or with a text for each print fails a check. **Not in this step:** C versions of the other programs.

**As built on 2026-12-24,** on `main` 39fd2f2b. The numbers are from three runs with 2 cores on a machine with other work, so they are not a quiet run:

- **A round moves 12 disks,** which is 4,095 lines, and R is 2,000 rounds. A run with R rounds prints 220 MB, so the output of each counted run goes to `/dev/null`. Two places of the script read the whole
  output before: the counter, and the measure of the longest search. The second one read a text that nobody used, and it needed more than 3 GB with this program.
- **The lines are compared in [MeasureProgramTest.jl](../../test/MeasureProgramTest.jl),** with 0, 1 and 3 rounds, between Giulia, Julia and C. The test needs 0.7 % of the budget with all programs.
- **The number at the end** goes through `println` and not through `write_number`, which calls `write` of C and does not wait for the lines in the buffer.

| A round | Giulia | C | Julia |
|---|---|---|---|
| processor time | 83 to 102 µs | 158 to 162 µs | 644 to 722 µs |
| Giulia against it | | 0.51 to 0.65 | 0.12 to 0.15 |

- **The guard works.** Two versions with a fault, each measured one time:

| Version | Instructions of a round, step 0.5 % | Memory of the work, step 2,048 kB | Against C, limit 1 |
|---|---|---|---|
| as it is | 2,506,406 | 0 kB | 0.51 to 0.65 |
| without the buffer | 2,657,727, +6.0 % | 0 kB | 7.33 |
| with a text for each print | 3,100,279, +23.7 % | 66,816 kB | 0.89 |

So the exact run before a land finds both faults with the count of the instructions, and it does not need the run of the times for this.

**The first records,** from the exact run on the merge with `own-show` and the tuples of each length: the file has 239,713 bytes, a round needs 2,723,441 instructions, and the work takes no memory. These are 8.7 % more
instructions than the 2,506,406 on 39fd2f2b. The merge with `own-show` alone has the same count, so the cause is there. No row guarded a print before.

**The cause of the 8.7 %** is the commit ee6df909 of `own-show`. Before each print, `print_parts` in `runtime/Machine.c` now calls `open_parts` in `runtime/ShownValue.h`. It tests the kind of each part of the line, because a part
can be a value of an open type or the name of a type. A line of Hanoi has only texts and one `Int`, so no test finds work. The code of `print_steps` for LLVM is the same as before. The proof is a build of the same commit without this
one call: a round needs 2,440,885 instructions, and the output is the same. So the call takes 69 instructions for each of the 4,095 lines, and the other changes since 39fd2f2b save about 16. A print with a value of an open type needs
the call.

**The repair** (the owner approved it on 2026-12-24) goes through the parts of a line one time: `write_parts`, which already had a loop over all parts, opens the few parts that need it. The compiler and the code of a program do not
change, so no new seed is needed. A text with values in it uses the same loop. The numbers for one line of Hanoi, as the least and the median of 9 runs of 1,000 rounds on a machine with work of others:

| Form | Instructions | Cycles, least | Cycles, median |
| --- | --- | --- | --- |
| `open_parts` before each print | 665 | 130.3 | 131.1 |
| no `open_parts` (wrong for open values, only a limit) | 596 | 118.8 | 120.4 |
| **as built:** one loop, in its callers (`inline`), first a comparison with `PART_TEXT` | 602 | 120.0 | 121.0 |
| the same, but first a comparison with the kinds that must be opened | 615 | 121.9 | 124.4 |
| the same, not `inline` | 620 | 121.6 | 123.0 |
| the memory for the texts from a function with the mark `RARE` in each print | 531 | 141.8 | 142.4 |

A round needs 2,465,455 instructions in place of 2,723,440, also fewer than the 2,506,406 before `own-show`.

**An instruction count alone can say the wrong thing.** The last row has the fewest instructions and is the slowest. A call of a function with the mark `RARE` makes the C compiler prefer small code around it, and then it copies a text with `rep movsb`,
which counts as one instruction and needs many cycles. So a change of the C code that makes a count much smaller needs a look at the cycles too (`perf stat -e cycles:u,instructions:u`).

### 23.8 A fault in the design of the read, and other forms

**The fault.** LLVM does not know that other code can run at the read of the page. So it keeps values of the memory in registers over the read, for example the length of an array. When other code makes the array longer
at a stop and the loop then continues, it has the old length and the new block of elements. This can damage the memory. The loop of today is right, because it calls a function after each block of passes, and LLVM reads
the memory again after a call.

**When other code runs at a stop, and the loop then continues:**

- **Today only after Ctrl-C:** a second task computes in a `while` loop without a call, and the first task goes on after the exception, because it catches it or a `finally` of it waits. No task lives between two requests of
  an instance today: `end_tasks` in `runtime/Task.c` ends each one that did not end with its request.
- **At each request, when an instance keeps its background tasks** ([decision 60](../../documentation/design/architecture-decisions.md#60-an-instance-keeps-its-background-tasks), and sections 3.2 and 3.3 of
  [the plan of the copy](an-agent-works-on-a-copy-of-a-live-program.md)). All tasks stop at a check, the request changes the data, and the tasks continue from the same place.

A search for free memory changes no value that a loop reads, so it is no problem.

**The forms** in a probe on 2026-12-24, on main bd4d3e0a, with 2 cores of a machine with other work. Each number is the median of the ratios of 15 to 41 runs in turns, against the count of today. Two numbers are the least and
the greatest median of the jobs:

| Form | `Fannkuch` | `Quicksort` | `TextWork` | Right when the loop continues |
|---|---|---|---|---|
| 1. A plain read, the design of 23.6 | 0.915 to 0.918 | 0.946 to 0.947 | 0.978 to 0.982 | no |
| 2. An instruction that LLVM sees as a read of all of the memory | 0.914 to 0.924 | 0.926 to 0.929 | 0.981 to 0.982 | no |
| 3. A read with a fence: LLVM reads all of the memory again after it | 0.926 | 0.990 to 0.994 | 0.976 to 1.007 | yes |
| 4. A read that can jump to a call | 1.000 to 1.005 | 0.970 to 0.971 | 0.984 to 0.985 | yes |
| 5. The form 4, and the call keeps all registers | 1.005 | 0.967 | 0.986 | yes |
| 6. The form 5, and LLVM can join the loop with the way out | 0.946 | 0.986 | 0.993 | yes |

The other programs stay within 1 %, but `GrownArray` shows 1.022 in the form 6. The forms 5 and 6 ran in one job with six of the programs.

- **The gain of `Quicksort` comes from values that stay in registers** over the check. This is the fault itself. The right forms gain 1 to 3 % there.
- **A read that can jump costs more than a plain read** because LLVM can not join the jump with the test at the end of the pass. Each pass of the inner loop of `Fannkuch` then has one more counter (forms 4 and 5) or one
  more jump (form 6).
- **The form 2 needs a rule** that a loop never continues after another task ran at its read, and that the task ends with an `InterruptException`. With decision 60, each request would then end a task that computes in such a
  loop. So this form is out.
- **The fence would take gains away later.** LLVM gets no notes today about which writes can change which reads. With such notes, a loop with the count can keep the length and the address of an array in registers for a
  whole block of passes. With the fence it reads them in each pass. No probe measured this yet.

**No right form meets the end of the step in 23.6:** `Quicksort` needs at least 4 % less time. So the count stays.

**The owner, 2026-12-24:** "Yes to both questions then", to the proposal of the assistant to keep the count and to probe the notes about writes and reads next.

**An arrival needs no code in assembler,** if a later step takes a read of a page. The handler of `SIGSEGV` opens the page and sends the thread a second signal, which waits until this handler ends. The kernel then saves
all registers on the stack of the task, below the 128 bytes that LLVM uses, and the second handler calls `arrive_at_check` there. The test [closed-page.c](../../probe/closed-page.c) closes the page about 640 times in a loop
with sums of floats. Each time gives one arrival on the stack of the loop, and the sum stays the same. An exception leaves the second handler 200 of 200 times. The walk of the profile (`find_running_frame` in
`runtime/WaitingCalls.c`) already starts at an instruction that is no call, so the exception can list its calls.

### 23.9 The probe of the notes about writes and reads

**The question.** An array is an object with the address of its elements and their number. LLVM does not know that a write of an element never changes these two words. So a loop reads both words again after each write. A
note at each read and write tells LLVM the kind of the memory (`!tbaa` metadata), and two different kinds never share memory. What does Giulia gain?

**The forms.** The probe ran on 2026-12-24, on main a429fae3, with code for the processor of this machine:

1. Two kinds: the header of an array, and its elements.
2. Four kinds: also the fields of objects that change, and the marks that say which functions ran.
3. The kinds of the form 2, where numbers, floats and addresses are apart in elements and in fields.

**The programs of the measure**, against the code without notes. The instructions are the difference of two runs. The times are 13 runs in turns, with 2 cores of a machine with other work:

| Program | Instructions, form 1 | Instructions, form 2 | Time, form 2: least / median |
|---|---|---|---|
| `Fannkuch` | **0.880** | **0.880** | 0.880 / 0.926 |
| `Bodies` | 1.000 | 0.959 | 0.998 / 0.998 |
| `Quicksort` | 0.965 | 0.965 | 0.997 / 0.999 |
| `MatrixProduct` | 0.993 | 0.993 | 0.998 / 1.000 |
| the other six | 1.000 | 1.000 | 0.965 to 1.010 / 0.977 to 1.010 |

- **The form 3 gives the same counts as the form 2,** so it is not needed.
- **`Fannkuch` gains as much as with the read of a page,** and the check in the loop does not change. Its inner loop reads the header one time in each pass, and not three times.
- **The outputs of all ten programs are the same** in each form.

**The compiler as a program,** a round is the work on its own source, with fixed addresses:

| Compiler | Instructions of a round | Cycles of a round | Size of the file |
|---|---|---|---|
| without notes | 1.000 | 1.000 | 2,356,513 bytes |
| the same source, compiled with notes; its output is the same | 0.996 | 0.980 | 2,362,145 bytes |
| it also writes the notes | 1.011 | 1.012 | 2,362,273 bytes |

So the compiler gets 0.4 % faster from its own notes, and it needs 1.5 % more instructions to write them. The probe joins each note from parts. The form 2 needs only four fixed texts, so a build can lower this cost. One
build of the compiler took 9.3 s without notes and 9.1 s with them, so LLVM does not need clearly more time.

**Why the notes are right.** Each place of the memory keeps its kind until the run process takes it away in a search, and a search runs only in a call. LLVM reads all of the memory again after a call that it does not know. A
read or a write without a note can touch each kind, so a place that the compiler forgets costs speed and gives no wrong result. A wrong note can give a wrong result. So `unsafe_load`, `unsafe_store!`, the boxes of
variables and the words of the machine get no note.

**The rule that the notes need: an address gets a new use only behind an instruction that LLVM sees as a write of all of the memory.** Today this holds. The code takes new memory itself (`allocate` in
`compiler/LlvmHelper.gl`), but only the search gives memory back, and the search is a call of the run process. A release of memory in the code of a function, without a search, would break the rule: LLVM could move a write
to the old value behind a write to the new one. So such a release must call a function of the run process that LLVM does not know, or have an instruction that LLVM sees as a write of all of the memory. The session that
plans the memory management got this rule.

**The proposal of the assistant,** which the owner approved on 2026-12-24 ("I agree"): build the form 2, on the branch `write-notes`. Its land needs a new yes.

- **The end of the step:** `Fannkuch` needs at least 10 % fewer instructions, `Bodies` and `Quicksort` at least 3 % fewer, and the compiler at most 1 % more. The comparison `executables` with random programs passes, and one
  new test reads the text for LLVM and finds a note at each read and write of an element, a header and a field.
- **A planted fault** shows that a wrong note does not pass: a version that gives a header the note of an element must fail in `executables` or in the new test. The session for adversarial tests then searches for faults
  in the last commit before the land.
- **The marks of a field without a value,** which another branch brings, get one kind at each read and at each write, or no note.
- **The cost:** the text for LLVM of most functions changes one time, so the land needs a new seed. No row of the records gets worse by more than 2 %.

**As built on 2026-12-24,** on a6d062ec, which has tuples of each length, `Ref` and the functions of arrays:

- **The notes have the name "kinds of the memory" in the code.** The ends of the lines are four constants, so the compiler joins no text for them.
- **The instructions of a round** are those of the probe: `Fannkuch` 0.880, `Bodies` 0.959, `Quicksort` 0.965, `MatrixProduct` 0.993, and the others 1.000.
- **The new places since the probe:** `setfield!` and `getfield` with a name, and the array that a function makes.
- **The planted faults:** three versions of the compiler had a wrong kind at one place each: the count at `pop!`, the count at `push!`, and the write of a field. Each one failed in
  `MemoryKindTest.jl`, in the test of the text and in the test of the results. The second one also stopped the compiler itself.
- Decision 207 and `machine-code.md` have the rule, on the branch `write-notes`.

**Not on `main`: the shared entry of 2026-12-25 took this part out again, with the word of the owner.** The complete tests found a loss that the measures do not show. LLVM knows the length of `[depth]` now, so a register
keeps the address of the new array through the call of a recursion. Each frame of the stack then holds a word that points into a page with new values. For each such word, `find_value` of
[Machine.c](../../runtime/Machine.c) walks from the start of the page.

- **The loss:** one call of `run_array` in [FullStackProgram.gl](../../test/FullStackProgram.gl), with 280,000 frames, needs 15,707 million instructions in place of 268 million. The test goes over its limit of 1 s.
- **Three rows of the measures get worse with this part, against `main` 316024ac:** `show main wrap` after an edit of 100 functions of another branch needs 13.8 % more instructions, a round of `CompilerRounds` 2.3 %, and the
  first build of the compiler 2.0 %. Without the part they are 0 to 0.8 % worse. The cause of the first row is not known yet, so the next step looks for it.
- **The same weakness is there without the kinds:** a recursion whose frames use their array after the call needs 2,520 million instructions when a search comes after each 300,000 values. With the usual limits of a search, no
  search falls into this recursion, and it needs 25 million.
- **The next step, as an own land with its own yes:** a search writes the start of each value of such a page into the marks, one time for each page. The marks are free then, because the search clears them after it read the
  stack. The step also gets a test, and `write-notes` comes back with it.

### 23.10 An edit that joins cycles of calls

**The fault (98):** the methods of the compiler form a cycle of calls with 1,070 methods. An edit that takes `try_answer!(program, number)` out of `prepare_answer!` cuts it into many small cycles. The edit back
joins them again. It did not end in the test, and the process passed 8,000 MB. The round 1001 of the comparison `reports` found it, because it went over its limit of 7,000 MB.

- **The cause:** `ASK_CYCLE_FACTS` has the first method of a cycle as its name. After the edit back, each old small cycle still has its question. Each of these questions solved the whole large cycle, in about 2 s, and
  gave an answer of 4.6 MB. Only `compute_summary` reads such an answer, and it always asks with the first method of the cycle.
- **The repair:** `compute_cycle_facts` gives an empty answer for a method that is not the first one of its cycle. It does so before it reads the local facts, so a later edit of a method of the cycle does not reach
  the old question.
- **The result of a probe on 09d6da93:** the edit back ends in 0.2 s and adds 119 MB.
- **The tests** are in `QuestionTest.gl`. In one, a method joins a cycle before the first one. In the other, an edit cuts a cycle of 16 methods into 8 pairs, and the edit back joins them: then one question has an answer
  with facts, and not 8. Both fail without the repair. They count answers and no time.

### 23.11 The notes come back

The branch `write-notes-again` starts from `main` a18ba666. It has the notes of section 23.9 again, with a repair for each of the two losses that took them out.

**The search walks one time through a page (35abd24f).** The first word of the stack that points into a new page writes the start of each value of the page into the marks (`mark_starts` in
[Machine.c](../../runtime/Machine.c)). Each other word finds its value with a search backward in the marks, 64 bits at a time. `clear_marks` clears them after the search read the stack, as before. One call of `run_array`, with a
search after each 1,000,000 values, in millions of instructions:

| | Without the notes | With the notes |
|---|---|---|
| without this repair | 268 | 15,707 |
| with this repair | 206 | 339 |

So a deep recursion is also cheaper without the notes. The new test `test_full_stack_run_kept_array` keeps an array in each of 100,000 frames, and the last call searches, ten times. It needs 1,170 million instructions. On `main` it
came to the time limit of 10 s of the count, after more than 109,000 million, so it fails there under the limit of 1 s of a test.

**The fixed end of a text for LLVM is no part of the text (45e9f445).** The cause of the row `show main wrap` after an edit of 100 functions of another branch was the length of the texts. The names of the kinds are nine lines, about
230 bytes, and each text for LLVM had them at its end, behind the attributes of about 100 bytes. After an edit, the holder reads the new texts from the store and computes the hash of each byte. A profile of this one request
showed the whole difference in the loop of `compute_text_hash`. Now the end is `LLVM_TEXT_END` in `server/CodeBlock.gl`, and `parse_llvm_text` adds it. This file is a part of the number of each block, so another end still gives new blocks.

| `show main wrap` after an edit of 100 functions | Instructions |
|---|---|
| without the notes | 17,142,797 |
| with the notes in each text | 19,366,200 |
| with the notes, and the end outside of the text | 16,342,679 |

The last value is from a run with two processors, and the first two with four. Without the notes, two processors gave 17.16 million in a profile run, so the number of the processors changes little.

- **Green on 45e9f445:** `MemoryKindTest`, `WaitingCallsTest`, `CodeTest`, `LanguageProgramTest`, `LanguageTest`, `ExplanationTest`, `ProfileTest`, `BuildTest`, `NewServerTest`, `InstanceCommandTest`, `ProgramRunTest`, `StoreTest`,
  `DocumentationTest`. The comparisons `memory`, `tasks` and `scopes` with 4 rounds each found no difference on the commit before it, which has the notes and the repair of the search.
- **The branch has `main` 5d3e31b6 now** (e482a09d), and `MemoryKindTest`, `WaitingCallsTest`, `LanguageProgramTest`, `TaskTest`, `StructFunctionTest`, `DocumentationTest` and `NamesTest` are green on it.
- **All test files are green at GitHub** on 8910133b, in a run without a land and without the random comparisons (2026-12-25). `main` changed only tests and documents between this state and d3aa50e6.

**The exact run against `main` (2026-12-25).** The branch at 565f917e with a seed of its own, and `main` at d3aa50e6, one after the other on one machine. `main` kept each rule of the table. On the branch, 11 rows moved by more than their
step: seven better and four worse, and none of the four is more than 2 % over its record.

| Row | `main` | Branch | Against `main` | Against the record |
|---|---|---|---|---|
| `Fannkuch`, instructions of a round | 2,071,743 | 1,822,755 | -12.0 % | -12.0 % |
| `show main wrap` after an edit of 100 functions of another branch | 17,163,355 | 16,366,310 | -4.6 % | -4.4 % |
| `Bodies`, instructions of a round | 357,207 | 342,707 | -4.1 % | -4.1 % |
| `Quicksort`, instructions of a round | 1,335,396 | 1,288,566 | -3.5 % | -3.5 % |
| `MatrixProduct`, instructions of a round | 732,217 | 727,107 | -0.7 % | -0.7 % |
| `GrownArray`, instructions of a round | 397,680 | 395,356 | -0.6 % | -0.6 % |
| a build without an edit, instructions | 1,117,515,514 | 1,110,822,182 | -0.6 % | -0.6 % |
| the first build of the compiler, instructions | 197,314,763,068 | 200,674,210,950 | +1.7 % | +1.6 % |
| `CompilerRounds`, instructions of a round | 15,460,425,649 | 15,702,688,088 | +1.6 % | +1.4 % |
| an edit of 100 definitions by code, instructions | 1,350,620,956 | 1,366,547,703 | +1.2 % | +1.5 % |
| the machine code of the compiler as a file, bytes | 2,601,937 | 2,610,065 | +0.3 % | +1.3 % |

The row `show main wrap` with 10,000 functions looked 9.7 % worse in this pair of runs. Two more runs on each side gave 1,830,492 and 1,835,995 on `main`, and 1,835,855 and 1,834,889 on the branch. So the branch does not change it, and the
1,682,080 of the first run of `main` was an exception.

- **The next steps, in this order:**
  1. [x] Merge `main`, make a seed for the measure, and make the exact run. The first new seed stayed equal in the next two. It is not in a commit, because the entries before this one change the file.
  2. [x] Read what the session "Giulia adversarial" found in the change of the search. It found no fault in 1adcef40 (2026-12-26). It put the old `find_value` beside the new one, and about 200 million words gave the same answer. Three
     faults that it planted stopped the server at its start. 1,628 random programs that write an object through one name and read it through another one print the same as stock Julia. The run process of these checks also had the change
     of `moves-beside-a-copy`.
  3. [x] Ask the owner for the land, with the numbers above. The owner approved it on 2026-12-25 ("Yes, I approve the land"), with the new records and the push, when four conditions hold: the look of step 2 finds no fault; the team
     entry and `processes` are on `main`; a new exact run on that `main` shows no row more than 2 % worse, else the owner decides again; all tests are green at GitHub.
  4. [x] At its turn: merge `main`, make the seed again, and make the exact run again. The team entry and `processes` are not on `main`. **The owner dropped this condition on 2026-12-26** ("Yes to the landings"): the branch lands before
     them when its tests pass and no number is more than 2 % worse.
  5. [x] Write the records, measured at 1adcef40 whose compiler, server, run process and seed are the same: 10 better and 4 worse.
  6. Land. The branch `moves-beside-a-copy` changes the same search for free memory, in other functions. A trial merge of both has no conflict, and 11 test files with 12,800 checks pass on it. The branch that lands second needs only a
     short check.

**The branch on the `main` of 2026-12-26 (97da649e).** The merge (5ef7997c) had one conflict, in the list of the test files. `main` had three new places that read or write a field: two for a field with a fixed place in a struct with type
parameters, and one for `getfield(value, number)`. They have the kind of a field now, and `MemoryKindTest` has their forms in both of its parts. The seed (1adcef40) stayed equal in the next two. The exact run of the branch and of `main`, one
after the other:

| Row | `main` | Branch | Against `main` | Against the record |
|---|---|---|---|---|
| `Fannkuch`, instructions of a round | 2,071,743 | 1,822,755 | -12.0 % | -12.0 % |
| `show main wrap` after an edit of 100 functions of another branch | 17,160,185 | 16,352,810 | -4.7 % | -4.5 % |
| `CompilerRounds`, memory of the work, kB | 515,032 | 493,788 | -4.1 % | -5.9 % |
| `Bodies`, instructions of a round | 357,207 | 342,707 | -4.1 % | -4.1 % |
| `SetHits`, instructions of a round | 6,389,243 | 6,153,743 | -3.7 % | -3.7 % |
| `Quicksort`, instructions of a round | 1,335,396 | 1,288,566 | -3.5 % | -3.5 % |
| the report of a failed test with 100 names of fields, instructions | 232,835,424 | 225,440,747 | -3.2 % | -3.2 % |
| the first build of the compiler, instructions | 219,218,187,303 | 222,310,557,039 | +1.4 % | +1.1 % |
| an edit of 100 definitions by code, instructions | 1,325,162,398 | 1,339,069,986 | +1.0 % | +0.9 % |
| `DictionaryCopies`, instructions of a round | 570,130 | 571,259 | +0.2 % | +0.6 % |
| `CompilerRounds`, instructions of a round | 15,839,905,290 | 15,926,093,250 | +0.5 % | +0.5 % |

The last four are the only rows that are worse than their record by more than their step.

**The rows that are over their record and that the branch does not change.** Four rows have the same value on `main` and on the branch, at most 0.13 % apart, and stay as they are in the table: the memory of a new instance (228 kB, record
212), the largest memory of the smallest file (1,976 kB, record 1,708), `show main wrap` (+2.6 %) and `show main wrap State work_1` (+3.2 %). Each is inside its step.

**The memory of one of 16 programs moves without a cause in the code.** With 10,000 functions it was 244 kB on `main` and 276 kB on the branch in the two exact runs. The row keeps only the largest of the 16 processes, so one process with
some more pages of 4 kB moves it. Eight runs on each side in turn, with the values of all processes:

| | Processes | Median | Mean | More than 255 kB | Largest |
|---|---|---|---|---|---|
| `main` | 128 | 240 kB | 240.8 kB | 1 | 264 kB |
| Branch | 128 | 240 kB | 240.8 kB | 1 | 268 kB |

**The row takes the median of the 16 processes since 2026-12-30,** as the owner approved on that day. Before, it took the largest one. The history of the row still has the least and the largest value.

**The JSON editor gains 1.0 % of the instructions of 1,000 keys, and nothing that the time shows.** One text of the converted editor (38c3d160c916d354), compiled by both compilers with 4 processors, and two runs of each in turn:

| | `main` | Branch |
|---|---|---|
| 1,000 keys with a walk through the picture after each, instructions | 16.89 G | 16.73 G (-1.0 %) |
| 1,000 keys without the walks, instructions | 6.15 G | 6.07 G (-1.4 %) |
| one key press, the middle one | 0.83 and 0.86 ms | 0.85 and 0.85 ms |
| one full draw | 6.74 and 6.74 ms | 6.54 and 6.91 ms |

A probable reason, which no measure shows yet: the kinds help a loop that writes the elements of an array, and the editor mostly reads and writes fields of many objects.
