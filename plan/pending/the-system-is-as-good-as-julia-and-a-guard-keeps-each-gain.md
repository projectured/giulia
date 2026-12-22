# The system is as good as Julia, and a guard keeps each gain

> **Status (2026-12-20):** written after a discussion with the owner, who made decisions 1 to 3 of section 2 on 2026-12-20. Approved by the
> owner on 2026-12-20 ("yes, approved, commit it and start step 1"). Step 1 started. The decisions that section 2 marks as proposals are the
> assistant's, and the owner approved them with the plan.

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
| `giulia save` after an edit, 10,000 functions, in a copy of a holder | 50 ms | 159.3 ms, a probe of 2026-12-18 | [the plan of the holders](a-holder-keeps-the-program-of-a-branch.md#7-what-step-1-gave) |
| from a failed test to its report, 10,000 functions, in a copy of a holder | 100 ms | 175.2 ms, the same probe | the same |
| the processor time of a run of the compiler, after the memory work against before | 5 % more | 22 % more: 118.8 ms against 97.7 ms, 21 runs. The owner accepted it on 2026-12-19. | [the plan of the memory](the-program-gets-its-memory-back.md#16-the-design-of-step-2) |
| the size of the seed in git | 1 MB | 1,745,467 bytes on 2026-12-20 | [the plan of the system without Julia](the-system-needs-no-julia.md#6-the-proof-and-the-measures) |

Nobody measured the two request numbers after the holders landed. Nobody measured the disk space of a store
([store.md](../../documentation/package/server/store.md)), or the use of the cores by a compile. The pauses of the search for free memory have
numbers only from a C probe.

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

A program of the measure is one file of the language in `measure/`. Stock Julia runs the same file. Each program has one function that does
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
| 11 | the compiler | a real program of 942 functions: it compiles its own source | [SelfCompileTest.jl](../../test/SelfCompileTest.jl) |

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
| worse than the record by more than the step | The exit code is 1. The agent corrects the change, or asks the owner. With the word of the owner, `record <measure> --reason <text>` writes the new record and the reason. |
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
| | | | | |

The first lines of the report are known today: the four rows of section 3, after step 2 measures them again.

## 10. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [ ] **Step 1: the probe of the exact numbers.** `probe/measure-spread.jl` runs three kinds of work 20 times alone and 20 times beside the
  test files: an executable of a program, the compiler as an executable, and a fixed list of requests to a server with 10,000 functions. It gives
  the range of the instructions, the processor time, the time, the largest memory and the memory that a process has alone. It checks the two rules
  of section 6 in Giulia and in stock Julia, with `Fibonacci.gl` and `BinaryTree.gl`.
  *Done when* this plan has the table of the ranges, the step of each unit, the list of the exact numbers, the bound of a quiet machine, and
  the time of one exact run.
- [ ] **Step 2: the table and the command.** `measure/record.tsv`, the history, and `run-measures.jl` with `exact`, `times`, `report` and
  `record`. The 15 measures of today and the six of `executable-measures.jl` become rows. A new test file checks each rule of section 7 with
  made rows.
  *Done when* `exact` and `times` give each of these rows a number for the server in the language, and the limits that do not hold have their
  reason.
- [ ] **Step 3: the programs.** The ten programs of section 6 and the compiler, with a test that compares the number of each program with
  stock Julia, and their rows.
  *Done when* this plan has the first table of Giulia against stock Julia, for the time and for the memory, from a quiet run.
- [ ] **Step 4: the other measures of section 5:** the compiler, the disk, the start, the pauses of the search, the server without a request,
  the use of the cores, and the work on Giulia itself.
  *Done when* each cell of the table in section 5 has its rows, and no document says "nobody measured" about one of them.
- [ ] **Step 5: the guard before each land.** The rule in `CLAUDE.md` and in the testing guide, and the proof of section 11.
  *Done when* measures 1 to 3 hold.
- [ ] **Step 6: the guard of each day.** The timer, the wait for a quiet machine, the finding and the report.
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
