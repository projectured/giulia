# A profile names the functions that cost time and memory

> **Status (2026-12-23):** written after two answers of the owner, and approved by the owner on the same day, with the start of step 1. Section 2 says which decisions are the
> owner's. All others are proposals of the assistant, and the owner approved them with the plan. Step 1, the probe, is done: all its measures hold (section 10). It changed P6, and the owner approved
> the new form and the start of step 2 on 2026-12-23. Step 2, `giulia profile` for the time, is done, and its measures hold too (section 11). Steps 1 and 2 are on `main`. The owner started the profile of the memory
> on 2026-12-28. Step 3 and the part of step 4 for the server are done on the branch `memory-profile` (sections 12 and 14), and their land needs another word of the owner. Section 13 is a proposal that nobody approved yet.

## 1. The goal

The owner, 2026-12-23: "Let's write a plan for supporting profiling".

**The problem.** When a program in Giulia is slow or needs much memory, no tool says which function is the cause. An agent can only guess, change a function, and measure the
whole program again. `perf` takes samples of a program, but it shows only addresses, and it can not follow the calls, because the code has no frame pointers. The
rounds of [the plan of the measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) have the same problem with the server and the compiler: each round starts from "the
largest cost of a profile", and each profile until now needed a changed server and a probe of its own.

This plan answers one question: **which functions of a program cost its time and its memory, and through which calls?**

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The profile is a command of `giulia` for each program, as `test` and `explain` are. The server is a program in the language too, so our own rounds use the same command. | the owner, 2026-12-23: "Yes it's option A" |
| 2 | It shows the time and the memory. | the owner, 2026-12-23: "time and memory, then write the plan" |

The other decisions are proposals of the assistant.

| | Proposal | Rejected |
|---|---|---|
| P1 | A sample is the list of the calls that wait at this moment. The run process makes it with the table behind each block of code, as it makes the list of a fault. The code of the program does nothing for it. | Frame pointers in the code: each call then costs more, also without a profile. Code that counts its own calls: it changes what it measures, most of all for small functions. |
| P2 | The time is the processor time of the thread that runs the program, with one sample for each millisecond. | The time of a clock on the wall: its signal also comes while the program waits, and it can end a wait of a C function too early. |
| P3 | The memory has one sample for each new page of 64 KB that the program takes. When this gives less than 1,000 samples, the run starts again with a smaller step, down to each value. | A sample for each value of each program: a program that makes 10 million values then needs many times its time. |
| P4 | The profile runs the function again and again, each time in a new copy of the process, until it has 1,000 samples or its time is over. A request of an instance and an executable run one time, because they can change something. | One run: a function that needs 5 ms gives 5 samples, which say nothing. |
| P5 | The run process gives only numbers, and the server finds the names, as for the list of a fault. | Names in the run process. |
| P6 | **Changed by step 1, and approved by the owner in this form on 2026-12-23.** The code asks the machine for the address of a C function before each call of it. So in a run with a profile, the machine gives the address of a small entry, which writes the stack pointer to the place where the entries of the machine write theirs, and goes on with the C function. The code of a program stays the same, and a run without a profile does nothing for it. | The first form of P6: the code itself writes the word before each call of C. Each program then pays for it, also without a profile. A search through the stack for the first address in the code: section 5.3 shows how it gives a wrong function. |
| P7 | An executable has its tables only with `giulia build … --profile`. Its code has the same bytes as without the option. | Tables in each executable: about 10 % more code for each user. |
| P8 | The expression of a sample inside of a function comes from a second compile of only the functions at the top of the answer. | A larger table behind each block of the store. |
| P9 | A profile stores nothing: no program, no result of a test, no row. | A history of profiles. The exact measures already keep the numbers that must stay good. |

## 3. What exists today

- **The table of the calls** ([machine-code.md](../../documentation/package/compiler/machine-code.md#the-table-of-the-calls)). Behind each block of code in the store lies a table. It says for each place in the
  code how many words lie between the stack pointer and the return address, and for each call which expression it is, also in the copy of a small function. It has
  about 96 bytes for each 1,000 bytes of code.
- **The walk** ([runtime.md](../../documentation/package/runtime/runtime.md#the-calls-that-waited)). `add_waiting_calls` starts with a place in the code and the stack pointer there, and goes over all
  calls that wait. The signal of a full stack already starts it in the middle of a function. The list of a fault holds only 20 calls.
- **The names.** The server gives each call its method and its expression (`server/WaitingCalls.gl`).
- **One way to run code.** Each run goes through `call_function` of `runtime/Call.c`: a test, a program, a request of an instance, an executable and the server. So the
  sampler has one place where it starts and stops.
- **A known place for each new page.** The code calls the machine when its page is full, and the machine then knows the place of this call.

**What is missing:**

- Nothing takes samples and counts equal lists.
- An executable and the server have no tables, and their run process does not have the walk.
- A C function has no table, so a sample in SQLite or in LLVM has no callers. This matters most for the server.
- The table names the expression of a call, but not that of other work, such as an addition in a loop.

**The clock,** measured on 2026-12-23 on this machine with a C program: a timer of 1 ms on the processor time of one thread gave 949 samples in 1 s of work. In 100 waits of 10 ms each it
gave 2 samples, and no wait ended too early.

## 4. What an agent sees

### 4.1 The commands

```text
giulia profile <branch> <function> [--memory] [--time <seconds>] [--all]      a test, or another function without arguments
giulia evaluate <name> <code> --profile [--memory]                            code in an instance, with its variables
giulia build <branch> <function> <file> --profile                             an executable with its tables
GIULIA_PROFILE=<samples> ./file …                                             a run of it writes its samples into a file
giulia profile <samples> [--all]                                              gives the samples of the file their names
```

`--safety` works as in the other commands. A profile of a test runs the code of the tests, and an executable has another code for a call with a value of an open type. So the profile
of a program that people use is that of its executable.

### 4.2 The answer

The numbers of this example are invented:

```json
{"program": 14, "function": "test_report()", "runs": 212, "samples": 1003, "processor_ms": 1058, "waiting_ms": 0,
 "where": {"code": 74, "machine": 9, "search": 11, "c_functions": 6, "unknown": 0},
 "methods": [{"method": "find_word(String, String)", "own": 61, "with_calls": 63, "expression": "text[place + index]"},
             {"method": "count_words(String)", "own": 12, "with_calls": 97}],
 "calls": [{"share": 58, "calls": [{"method": "find_word(String, String)"},
                                   {"method": "count_words(String)", "expression": "find_word(text, word)"},
                                   {"method": "test_report()", "expression": "count_words(text)"}]}]}
```

| Field | What it says |
|---|---|
| `where` | the share of the samples in the code of the program, in the machine, in the search for free memory, and in C functions. `unknown` is the share without a complete list. |
| `own` | the share of the samples in which this method is the innermost one of the program. The work of the machine and of a C function counts for the method that called it. |
| `with_calls` | the share of the samples in which this method is in the list. A method that calls itself counts one time for each sample. |
| `expression` | in `methods`, the expression of the method with the most samples; in `calls`, the call that waits, as in the list of a fault |
| `waiting_ms` | the time in which the program did not run, such as a wait for a file. The profile has no samples of it. |

With `--memory`, the shares count the bytes that the program took. `taken_bytes` and `unknown` stand in place of `processor_ms`, and `runs`, `where` and `waiting_ms` are not there. The answer says who
**makes** the values, and not who keeps them alive.

The answer has the 10 methods with the most own samples and the 5 most frequent lists, so it stays small. `--all` gives all. A run that ends with a fault or at its time still gives its
samples, and the answer names this end.

## 5. How it works

```text
the program runs              the run process                        the server
─────────────────             ─────────────────────────────          ──────────────────────────────
1 ms of processor time   ──>  the place and the stack pointer
or a new page of 64 KB        the walk: slot and call of each frame
                              the count of this list + 1
the function ends        ──>  each list with its count          ──>  the names, the shares, the answer
```

### 5.1 The sampler

`call_function` starts a timer on the processor time of its thread, and stops it at each end of the run. The time limit keeps its own timer and its own signal. The handler runs on the
stack of the signals. It calls the walk and adds 1 to the count of the list. The lists lie in memory that the run process takes before the run, so the handler asks the
system for nothing. A list holds at most 1,000 calls: of a deeper recursion, the first 900 and the last 100. When the memory for the lists is full, a new list counts as `unknown`.

A copy of a process does not get the timer of the system, so each copy starts its own.

A sample can stop at an instruction that pops a register at the end of a function. The table has no rows for these places, because no call can wait there. The walk counts such
instructions up to the next row: each one takes one word from the stack. So the table does not grow.

The walk of a fault keeps the frames that it read. A sample can come while it writes such a frame, so the samples keep frames of their own.

### 5.2 The memory

The same walk starts when a value goes over a sample place, which is a number of taken bytes. The code gets only the part of the page up to the next place as its room, so it calls the machine there. The
samples do not depend on a clock, so two runs give the same answer. Section 12 says why this replaced the first form, a sample for each page.

### 5.3 A sample in a C function

The code has a table, and a C function has none. So the walk needs the place where the program left its own code. The entries of the machine already write it (`entry_stack`). A direct
call of a C function does not. The code gets the address of the function from `find_c_function` before each call, so with a profile the machine gives the address of an entry:

```text
without a profile:   the code  ──>  strlen
with a profile:      the code  ──>  entry: entry_stack = the stack pointer; jump to strlen  ──>  strlen
```

The entry changes no register and no word of the stack, so the C function does not see it. `memcmp`, which the code calls through the machine to compare texts, gets such an entry too.

**Why a search through the stack is wrong:**

```text
f() calls g(), and g() ends. Then f() calls the C function strlen.

the stack of now:   | strlen … old return address into g … | the place in f after the call | f … |
                                                 └─ g had its frame here, and it ends exactly at the place in f
```

`strlen` does not write each word of its frame, so an old address into `g` can stay there. The walk from this address is complete, and it says that `g` called `strlen`. It is wrong, and nothing in the
list shows it.

### 5.4 An executable and the server

`giulia build … --profile` puts the size and the table back behind each block, and takes the whole `giulia` as the run process, because the small run process does not have the walk. `giulia
write-seed <branch> <folder> --profile` does the same for the server. With `GIULIA_PROFILE`, each process adds its lists to the file at its end, as `GIULIA_SEARCH_REPORT` does. The file has the
branch, the number of the program and the numbers of the slots, so only the store that made the executable can name them. When `collect` deleted this program, the
answer has the methods but no expressions.

### 5.5 The expression of a sample inside of a function

Each sample keeps its place in the block. For the functions at the top of the answer, the server compiles the same text one more time, with a line for each instruction and not only for
each call. When the new block has the same bytes as the old one, its lines name the expressions of the samples. When it has other bytes, the answer has no expression for this function.

## 6. The measures

| | Measure | Limit |
|---|---|---|
| 1 | Complete lists: the share of the samples whose list reaches the start of the run, in `Shapes`, `TextWork`, `BinaryTree` and the compiler that compiles itself | at least 99 % |
| 2 | Each instruction: a small program stops after each of its instructions, also in the machine, and makes its list. From one instruction to the next, a list changes only by the call or the return that ran. | no wrong list; a place where the table knows no distance gives `unknown` |
| 3 | The shares against `perf`: the own share of each block of code with more than 5 % of the samples, in the programs of measure 1 | at most 3 points of difference |
| 4 | The cost without a profile: the instructions of each program of the exact run. The rows of the server move by about 0.5 % with each change of its text, so for them the 2 % of each land hold. | at most 0.1 % more for each program |
| 5 | The cost with a profile: the processor time of the programs of measure 1 | at most 5 % more |
| 6 | The memory: two runs of one program | the same answer; the sum differs by at most 1 % from the bytes that the machine gave |
| 7 | The answer for a test that needs 5 ms | at most 3 s, and at most 4 KB |
| 8 | An executable with `--profile` | the code of each block has the same bytes as without it |
| 9 | The proof: ten changes, each of which makes one function of a program slower or lets it take more memory | the profile has this function in its first three rows for at least nine |

Measures 2, 6 and 8 do not depend on the clock, so tests hold them. The others are runs by hand, and step 6 repeats them.

## 7. The steps

- [x] **Step 1: the probe.** A patch in `probe/`, no change of the product. It gives measures 1, 2, 3 and 5 for a function of a branch, the cost of the word before a call of C (measure 4), and
  the share of the functions whose second compile gives the same bytes (section 5.5). **When measure 1, 2 or 3 does not hold, the plan stops for a decision of the owner.** Done on
  2026-12-23: all of them hold (section 10).
- [x] **Step 2: the time.** The sampler, the entries of the C functions, and `giulia profile <branch> <function>`. Measures 1 to 5 and 7. Tests: measure 2, and the answer for a program in which one
  function does almost all work. Done on 2026-12-23: section 11 has the measures and what the step changed in the design.
- [x] **Step 3: the memory.** `--memory`. Measure 6, and its test. Done on 2026-12-28: section 12.
- [ ] **Step 4: the programs outside of a test.** An executable, the server, and a request of an instance. Measure 8, and its test. The first profile of the server goes into the plan of the
  measures. The part for the server is done on 2026-12-28 (section 14). The executable and the request of an instance are open.
- [ ] **Step 5: the expression** of a sample inside of a function. A test with a function that has two loops, where one does almost all work.
- [ ] **Step 6: the proof.** Measure 9, all measures again, and the two open questions of the plan of the measures: why a build needs 0.5 % more after a change of code that it does not run, and
  what the row with two states does differently. An answer to them is no condition of this plan. Then the documents, and the plan moves to `plan/done/`.

Each step is a land of its own, and each land needs the word of the owner. The steps need nothing that is not on `main`. The JSON editor goes first in the order of the lands.

## 8. Not in this plan

- Which values stay alive, and who keeps them. Section 13 has a proposal for this, and nobody approved it yet.
- The time in which a program waits, beyond its sum.
- A profile of a program that runs already, such as an open editor, without a request.
- Samples for each count of instructions in place of the time. They need rights that a container often does not give.
- The functions inside of a C library, a picture of the profile, and a command that compares two profiles.

## 9. Other plans

- **[The tasks](a-program-has-tasks-files-and-processes.md):** each task has a stack of its own. So the walk needs three facts of the task that runs: the end of its stack, the block that started it,
  and the stack pointer that its last entry of the machine kept. The plan that lands second does this. A signal can come between two writes, so one pointer to a record of the task is
  the best form. A program with many threads needs one timer for each thread. With the new form of P6, the profile gives the tasks no mark that a thread is in a C function.
- **[The measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md):** it keeps the exact numbers and the guard. A profile explains a number, and it is no record.

## 10. The results of step 1

Measured on 2026-12-23 with `probe/profile.patch` and `probe/profile.jl` of commit 5c85018f, on the machine of the development with other work on it. The programs are those of measure 1.

| | Measure | Limit | Result |
|---|---|---|---|
| 1 | Complete lists | at least 99 % | 100.0 % in each of the four programs, with 13,000 to 34,000 samples each |
| 2 | The list after each instruction | no wrong list | 129 million instructions of all functions `run_…` of the language program, also with a search for free memory after each 100 values: 0 wrong lists, and 880 stops without a list. All 880 are at one instruction: the jump of a throw to its handler, after the change of the stack pointer. One function, `run_object_ids` with these searches, reached its time limit of 40 s after 43 million instructions. |
| 3 | The own shares against `perf` | at most 3 points | at most 2.1 points with these samples, and at most 2.7 points with 2,000 to 6,000 samples |
| 4 | The instructions without a profile | at most 0.1 % more | at most 0.0002 % more |
| 5 | The processor time with a profile | at most 5 % more | between 0.8 % less and 0.3 % more, the middle of 21 runs. Other work on the machine moves the runs by about 2 %. With only 7 runs, `Shapes` had 6.5 % more one time and 0.5 % less another time, so step 2 also needs about 20 runs. |
| P8 | The second compile with a line for each instruction gives the same code | no limit | 1,767 of 1,767 functions |

**What the probe changed in the design:**

- **The first walk had wrong lists,** at the instructions that pop registers at the end of a function: 45 of 37,577 instructions of a small program. Section 5.1 has the correction. Measure 2 found
  it. `perf` can not find it, because it compares only the innermost function.
- **A sample can come while the walk of a fault writes a frame** that it keeps. The first walk of a sample used the same frames, and 4 stops had no list for this reason. In another moment, it
  could give a wrong list, also to a fault. Section 5.1 has the correction, and the numbers above are those after it.
- **P6 has a cheaper form,** which changes no code (section 5.3).

**What the probe does not show:**

- It writes each sample alone. Step 2 counts equal lists in the handler, so measure 5 must hold again there.
- A sample inside of the copy of a small function counts for the function that has the copy, when the sample is at no call. The lines of the second compile also have the chain of the
  copies, so step 5 can name the small function too.
- An executable and the server have no part in it (step 4).

**A first look at two programs.** `Shapes` spends 80 % of its time outside of its own code: 50 % in the machine, 27 % in C functions and 3 % in the search for free memory. With the direct calls of the branch
`measures`, the program needs 78 % fewer instructions. The compiler spends 24 % of its time in the search for free memory.

## 11. The results of step 2

[profile.md](../../documentation/package/runtime/profile.md) says how the command works, and [decision 166](../../documentation/design/architecture-decisions.md#166-a-profile-is-a-walk-over-the-calls-that-wait-after-each-millisecond)
says why. Measured on 2026-12-23 with `giulia run-profile` and `probe/profile.jl`, which has no patch any more:

| | Measure | Limit | Result |
|---|---|---|---|
| 1 | Complete lists | at least 99 % | 100.0 % in each of the four programs, with 12,000 to 34,000 samples each |
| 2 | The list after each instruction | no wrong list | 90 million instructions of all functions `run_…` of the language program: 0 wrong lists, and 880 stops without a list, at the jump of a throw to its handler. `run_large_arrays` and `run_object_ids` with a search after each 100 values reached their limit of 40 s. The test does the same with 0.13 million instructions of a small program. |
| 3 | The own shares against `perf` | at most 3 points | at most 0.4 points in the last run, and 1.5 points in a run before, with both tools in one run of the program |
| 4 | The instructions without a profile | at most 0.1 % more | no difference in the four programs |
| 5 | The processor time with a profile | at most 5 % more | 0.2 % to 1.1 % more, the middle of 21 runs |
| 7 | The answer for a test of 5 ms | at most 3 s and 4 KB | 1.5 s and 569 bytes for a test of 2.4 ms with 1,000 samples |

**Measure 3 needs the same time in both tools.** `perf` counted only the time in user mode first, and a profile counts all processor time. A page fault then counts for the function that writes to a new page, and `perf` had
no sample of it. So `BinaryTree` differed by up to 3.4 points. Now `perf` takes the time of the system too, with the place in the program where it started, and both tools look at one run.

**What the step decided or found:**

- **A sample counts for the time since the last one,** and the time after the last sample of a run counts for the next run. So a function that is shorter than 1 ms has samples too.
- **A function that does nothing** has about 40 % `unknown`, because most of its samples come before its code starts. This is so only for a function of a few µs.
- **The answer folds a recursion.** A list has each method one time, so all depths of a recursion are one list. The innermost call has no expression until step 5.
- **The answer has the field `end`** when a run does not come to its end. The samples stay.
- **The code of a made slot,** such as that of a selection, counts for the method that called it.
- **`memcmp` counts for the machine,** because the code calls it through the machine.
- **The process writes the entry of a C function at its first call.** The first form had 2,048 entries in the file `giulia`. The exact run showed that they made the file 18 % larger.
- **The small run process of an executable pays almost nothing:** one test at the start and at the end of a run, and one write in each search for free memory, together about 150 bytes in the file. The first form needed one more page of 4 KB in each
  executable. Only the process of a profile changes the handlers of the signals and the table of the machine now.
- **The table of the calls lost some rows.** Code of a second function in a block starts with a row that has no call, and the server dropped it when the row before it had no call either. The compiler had this in 10 of 1,063 places. A sample there could get
  the name of the helper before it. The server keeps these rows now.
- **A tail call is missing in the lists,** as in the list of a fault: the function that made it does not wait any more.
- **The size of `giulia`.** With `main` of 2026-12-23, 10:30, and the branch `measures`, `giulia` has 383,096 bytes against 369,136 on `main`, which is 3.8 % more. The small run process has 147,376 bytes against 147,224, and each executable
  keeps its size, because the bytes stay in the last page. **Rejected: to leave the names for a debugger out of the small run process.** The owner decided on 2026-12-23 that only an option of a build does this.
- **The step needs a new seed at its land.** A changed run process gives each block another key, so a clone with the old seed compiles the whole server one more time. The clone test then goes over its limit.

## 12. The results of step 3

[profile.md](../../documentation/package/runtime/profile.md#how-a-sample-of-the-memory-works) says how a sample of the memory works, and
[decision 297](../../documentation/design/architecture-decisions.md#297-a-sample-of-the-memory-is-the-value-that-goes-over-a-place-in-the-count-of-the-taken-bytes) says why. Measured on 2026-12-28:

| | Measure | Limit | Result |
|---|---|---|---|
| 4 | The cost without a profile | at most 0.1 % more instructions | one test for each page of 64 KB; the small run process has 48 bytes more and no new page |
| 6 | Two runs of one program | the same answer | the same text for a run of 13 KB, of 90 MB, with a fault and with two tasks. A run that its time ends has other numbers. |
| 6 | The sum of the samples against the bytes that the machine gave | at most 1 % | with a sample for each value, the same number; else at most one and a half steps, which is 0.15 % of 1,000 samples |
| 7 | The answer for a small test | at most 3 s and 4 KB | 0.1 s for a run of 90 MB with 1,381 samples, and 1.4 KB |

**What the step decided or found:**

- **A sample is a value that goes over a place, and not a page.** With a sample for each page, a loop whose rounds take a part of a page gives the same value each time, and the profile names only this one. So the distance between two places changes.
- **A short run has a sample for each value.** A test takes often less than 100 KB, which is one or two pages. So the function runs a second time with a smaller step when the first run gave less than 1,000 samples.
- **The innermost call has its expression,** such as `push!(bytes, UInt8(97 + index % 7))`. So the memory does not need step 5.
- **A value that a function makes in its last call** counts for the caller, because this call is a jump. The expression of the caller still names the function: `make_line(1000)`.
- **`count_memory` is the count,** and not a new one. It has each byte that a program without a profile counts, also an array that grows at its place. The arenas and the time limit that sets a mark change the places where the machine gives memory. The
  branch that lands second calls `follow_taken_bytes` at each place that sets the end of the room.

## 13. A proposal: the values that stay alive

> Written on 2026-12-28 as a design without code. The owner approved it on the same day: way 2 with the moment of 13.4, as `giulia profile <branch> <function> --live`, on the local branch `live-values`, which starts from `memory-profile`, and without a land. The list of an instance and of a server, and way 4, come later.

**The problem.** `--memory` says who makes the values. A program that needs 3 GB can have two causes, and this profile does not tell them apart:

```text
it makes many values that nobody uses any more    a search for free memory gives them back    the cure is to make fewer values
it keeps values that it does not need             no search can give them back                 the cure is to find what holds them
```

For the second cause, a person must know which values live, and what holds them.

### 13.1 An example of the answer

The numbers are invented:

```json
{"program": 14, "function": "test_report()", "taken_bytes": 89920000, "living_bytes": 31457280,
 "moment": {"taken_bytes": 52428800, "calls": [{"method": "make_table(Int)", "expression": "push!(table.rows, row)"}, {"method": "test_report()", "expression": "make_table(4000)"}]},
 "types": [{"type": "String", "count": 120000, "share": 60}, {"type": "Row", "count": 4000, "share": 12}],
 "holders": [{"share": 58, "type": "String", "way": "table.rows[…].text", "start": "a value of make_table(Int)"},
             {"share": 12, "type": "Row", "way": "table.rows[…]", "start": "a value of make_table(Int)"}]}
```

`moment` is the point of the run at which the most bytes live. `types` says what lives. `holders` says what holds it: a start, and the fields from there to the values. A start is a call that waits, a variable of an instance, a constant, a task,
or a value that C has.

### 13.2 What exists

| Part | Where | What it gives |
|---|---|---|
| The marks of a search | `Machine.c` | each value that lives, one after the other |
| The type and the size of a value | the 8 bytes before it, and the description of its type | the table `types` |
| The walk from the starts to the values, the nearest ones first | `find_ways` of `OldValue.h`, for the update of an instance | for each value the shortest way, with the same number for all indexes of an array |
| The text of a way, such as `table.rows[3]` | `InstanceUpdate.gl` | the field `way` |
| The calls that wait, with the place of each frame on the stack | `WaitingCalls.c` | which call has the word of the stack that holds a value |

So the largest part exists. New are the choice of the moment, the sum of the bytes for each way, the starts of a run outside of an instance, and the answer.

### 13.3 The ways to build it

| | Way | What it says | Cost while it runs | New code, a guess |
|---|---|---|---|---|
| 1 | Only the types | what lives | one walk over the marks | 100 lines |
| 2 | The types, and the shortest way to each value | what lives, and one holder of it. When two things hold a value, the answer names the nearer one. | 32 bytes for each value that lives, so 1 GB for 30 million values, and the time of about two searches | 350 lines |
| 3 | The types, and what holds each value alone | what lives, and how many bytes become free when a holder goes away. Each value counts for the last thing that all ways to it have in common. | all pointers in both directions: 2 to 3 times the memory of way 2 | 700 lines |
| 4 | The samples of `--memory`, but only those whose value still lives | which call made the values that live. It does not say what holds them. | one list of the samples, which each search shortens | 150 lines |

### 13.4 The moment

- **At the end of a run,** nothing of a test lives. So the list needs a moment inside of the run.
- **The moment with the most living bytes.** A first run makes a search after each 1/32 of the bytes that the run takes, and notes after which one the most bytes live. A second run stops at this search and makes the list there. A search starts at a count
  of taken bytes and at no clock, so both runs have the same searches. The error is at most 1/32 of the taken bytes.
- **In a server,** a process can not run a second time. There, a process makes the list at a search when a quarter more bytes live than at its last list, and the last list stays in the file of the process.
- **Rejected: a function that the program calls at the moment.** Julia has none with this meaning, so the program would not run in Julia, and an agent must change the program to measure it.

### 13.5 The recommendation of the assistant

**Way 2, with the moment of the most living bytes, as `giulia profile <branch> <function> --live`.** It answers both questions, what lives and what holds it, and most of its code exists. Way 1 is a part of it.

- **Way 4 as a second step,** because it is small and it uses the samples of step 3. Together with way 2, the answer then says who made a value and what holds it.
- **Not way 3 now.** It is the exact answer when many things hold one value, but it costs twice the code, and 2 to 3 times the memory in a run that has too little memory already. When the answers of way 2 name a wrong holder in practice, way 3 can replace the sum and
  keep the form of the answer.
- **First for a function of a branch and for an instance,** then for the server. An instance needs no choice of a moment: its variables hold what lives between two requests.

**The limits of way 2.** A word on the stack can look like an address, so a call can hold a value that the program does not use any more, as in each search. The code does not know the name of a variable of a function, so a start names the call and the type of the
value, and only an instance has the names of its variables.

**The checks, when it is built.** A program with a known tree of values, for which the test counts the bytes of each type itself; two runs give the same answer; the sum of `types` is the number of living bytes of the search; and ten programs that each keep one kind of value too
long, for which the first three rows of `holders` must name the cause in at least nine.

### 13.6 What is built

The command works for a function of a branch (`runtime/LiveValue.h`, `server/LiveProfile.gl`). Ten programs that each keep one kind of value too long have the cause in the first three rows, and the sum of `types` is the number of living bytes.

- **A walk needs 16 bytes for each value and not 32,** because the way belongs to the group of the value.
- **A list or a tree has one group.** A value whose type is already on its way belongs to the group of the first value of this type there, with a way such as `Link.next….text`. Without this, a list with 4,000 members has 4,000 ways.
- **A start names the call that holds the value, and not the call whose frame has the word.** A function saves the registers of its callers in its own frame. The run process reads from the code which register a frame saved, and gives its value to the call that uses the register.
- **Changed: how the list gets the registers** (2026-12-30). The first form read them with the descriptions of the C compiler for each frame. Since 1c661307e, `giulia` has no such descriptions, so the list got no registers and gave
  a value that only a register holds to the innermost call. No test saw it, because in each of the ten programs a frame also saved the register. Now the process that makes the list writes some code before each entry of the machine, and this code notes the
  registers. `test_register` of `LiveProfileTest` has the case.
- **Changed: when a search of the first run comes.** A search after each 1/32 of the taken bytes made a run of 0.4 s need 8.6 s. Now the next search comes when 1/8 more than the most living bytes can live. So the moment of the answer has at least 8/9 of the most bytes, or at most 1/256 of the
  taken bytes less.

- **An instance has the list too,** as `giulia profile <instance> --live`. A copy of its process searches and makes the list, so the instance takes its next request at once. The copy gets the entries of the types of the variables, because the table can lack the type of a value that lies in a
  variable. The way begins with the name of the variable, as in `table.rows[…].text`.
- **The time of a run with many living values is accepted.** The living bytes of such a run grow all the time, so the searches cost about nine times the last one. A run of 0.4 s with 4 million living values needs 6 s. With 1/4 in place of 1/8 it would need about 3 s, and the moment could have only 4/5 of the most
  bytes.

- [x] The list of a function and of an instance, the help text, `profile.md`, the guides and [decision 304](../../documentation/design/architecture-decisions.md#304-the-list-of-the-living-values-has-one-way-to-each-value).
- [x] The near tests, with the new file `LiveProfileTest`: 7 files pass.
- [x] `CloneTest` uses 96 % of its limit of instructions with a trial seed of this branch. With the older seed in git it uses 116 %.
- [x] The land with a new seed, the exact run and the comparisons, on 2026-12-31. It is one land on the branch `memory-joined` with the holder that keeps the answers of a test request, and with the open arenas. The owner approved it on 2026-12-29, and also the four larger sizes that the open
  arenas bring.

The exact run of that land, against the state of `main` before it:

| Measure | Change |
| --- | --- |
| the size of `giulia` | +8.2 % |
| the small run process that `giulia` carries | +7.4 % |
| the file of a small program | up to +6.9 % |
| the seed in git | +3.9 % |
| the compiler compiles its source, instructions | -6.6 % |
| the compiler compiles its source, largest memory | -21.7 % |
| a round of `CompilerRounds`, instructions | -9.6 % |

The owner accepted +7.0 %, +5.9 % and +2.3 % for the first, second and fourth row on 2026-12-30. The rest came with the edits of a program that runs, and with lists and matrices of the library. A run process has about 9,500 bytes
more for the arenas, 8,000 for the living values and 3,000 for the edits. `giulia` has this code two times, because it carries the small run process too. One copy in place of two is a possible gain for a later plan.

The user approved this land and its push on 2026-12-31 with these prices: `giulia` +10.3 %, the small run process +8.8 %, the smallest executable +9.5 %, the seed +3.9 %, the answers that the first edit computes +10.2 %,
and other rows up to about 5 %.

**The comparison `harmless` got a limit of 8,000 MB in place of 7,000 MB,** also with the word of the user on 2026-12-31. The first check of the whole compiler takes about 5,080 MB in place of 4,850 MB, and a round needs up to
7,109 MB. This is growth and not garbage: the seeds 1001 and 1003 need 7,029 and 7,038 MB alone in a new process, and a full collection between the rounds lowers the most memory by 12 to 21 MB. A change of each sixth function in
place of each fourth gives 6,421 to 6,862 MB, which is too near to the old limit for the next land. The seed now says which quarter of the functions changes, so the four rounds of a land are four different ones. With one
process, they take 322 s and up to 7,030 MB on this machine, with no difference.

**An edit without an end stopped the land one time (fault 500).** A struct with a constructor inside it and one with only keywords, `Box()`, and a call of a type that only the run knows: the check refused the code that the compiler
makes for `Box(Int)` with a list of keywords, as if a person wrote it. Two tests reached this code only together, so `run_waiting_tests!` blocked none of them and called itself again without an end. The check now asks only a
method of the program. The user approved this condition for the land on 2026-12-31 ("yes to both, land and push"). The call without an end stays for a later land: another function without machine code that two tests reach only
together can still give it. Its repair, with a test, is on the local branch `memory-joined-ends`.

The three parts meet at these places:

- **A run with `--live` opens no arenas,** because the two runs must take the same bytes, and an arena opens and ends at another place when a search comes. An instance has no open arena between two
  requests, because a request whose task still waits is taken back. Its list has the values that came out of an arena.
- **The walk also takes the values that only a word of a stack names,** and at the end each value that the search kept and no start reached. So the sum of `types` stays the number of living bytes.
- **A search notes its time and starts the walk in a function of its own** (`note_search`). The frame of `search_from` has no more words than without them, because an old word there would keep a dead value alive.
- **A process searches before it makes copies of itself only when it has 256 MB of garbage and free pages.** The holder of the whole ProjecturEd always has more than 256 MB of living values, and a search of it needs 0.4 to 0.7 s, so a rule that counts the written pages would search in each
  repeated test.

### 13.7 The whole editor in an instance: the cause and a proposal

**State:** a cause and a proposal of 2026-12-29. Nothing of it is built, and nothing is approved but the option `--profile` of `build` as a part of step 4 ([section 5.4](#54-an-executable-and-the-server)).

**What happened.** Another session wanted the living values of the whole editor in an instance. Its program file had 138,318 functions, from `build --processor x86-64`. The request `evaluate` that opens a file in the new
instance had no answer after 277 s, and its job had 8.2 GB. So `profile work --live` never ran. A child of the server had the memory, and the process of the instance had 2 MB.

**The cause.** An instance never reads a program file. It takes its code from the store, and the store had no code that this instance can take:

1. **Another processor.** The file has the code for each x86-64 processor. An instance, a test and a profile take only the code for the processor of this computer.
2. **Another run process.** The key of a code holds the hash of the run process. The store was a copy from another version of Giulia, so its 144,526 codes did not count.
3. **Another form of the calls.** A call with a value of an open type records its selection in a test and in an instance, and not in a file ([decision 161](../../documentation/design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)).
4. **More methods.** A file leaves out the methods for which the program can make no value.

The server writes the new codes into the store only when all of them are ready. So the request that was stopped left none of its codes there.

**The numbers.** Later, the two tests of the same program needed the same kind of code as an instance. They give the counts:

| Codes that the tests need | Count |
| --- | ---: |
| all | 155,619 |
| with the same text as a code of the file: only the processor is different | 104,108 |
| calls that record their selection | 30,549 |
| lists of methods for these calls | 14,072 |
| methods that the file leaves out | 6,465 |
| others | 425 |

**The memory, from the code and from the peaks of the jobs.** Nobody measured the parts:

- **About 4 GB are there without a compile.** A job that added three functions to this program and built it, with one function to compile, had a peak of 4.4 GB.
- **Each text for LLVM is in memory three times,** 446 MB for all codes each time. `get_answer_text!` keeps the answer until the end of the request. `make_code_text!` makes a copy without the list of the slots, and then the text with the
  numbers of the slots. The list of the works keeps the last one until all codes are ready.
- **The rest is open.** Each copy of the server that runs LLVM starts with the pages of the request, and a page that it writes becomes its own. A memory profile of the server (section 14) shows the values, and not these pages.

**Proposal 1, first: the program file gives the list itself.** `giulia build … --profile` puts the whole run process into the file, as section 5.4 says. A signal then lets the running program write its living values into a
folder, from a copy of its process, and `giulia profile <folder>` gives the names. The code of the file stays as it is, so the question compiles nothing. It also works in the window of a person. The same file gives the profiles of the time and
of the memory. **Cost:** the file is larger, and the list needs a build with the option.

**Proposal 2, after it: an instance takes the code that is there.** Three parts, each one is useful alone:

- **The codes go into the store in parts,** so a request that is stopped keeps its work. The texts of a part can go away before the next one, which saves about 1 GB here. The 4 GB of the program stay.
- **An instance takes the code for each x86-64 processor** when the store has no code for this processor. For this program that is two thirds of the codes. **Cost:** such code can be slower. So a profile of the time keeps the code for this processor.
- **An instance takes the direct calls of a file,** because no test reads its selections. Then about 6,900 codes are left, and those that they reach. This changes decision 161, which gives an instance the code of the tests
  because it takes a new program while it runs. So it first needs a proof with updates of an instance.

**Rejected: a key without the hash of the run process.** The code depends on the layout of the values and on the functions of the run process. A key with too little gives wrong code without an error. The gain comes only at a new version of Giulia.

**Until then:** the tests of the branch, run with the same Giulia, bring most of the code that an instance needs. In the trial they ran after the `evaluate`. Nobody tried the `evaluate` again.

## 14. The results of step 4, the part for the server

[profile.md](../../documentation/package/runtime/profile.md#the-profile-of-the-server) has the commands. `write-seed --profile` writes a server with the tables of its calls. `GIULIA_PROFILE` and `GIULIA_MEMORY_PROFILE` name a folder in which each process of this server has a file with its
samples, and `giulia profile <samples>` gives them their names.

| | Measure | Limit | Result |
|---|---|---|---|
| 1 | Complete lists | at least 99 % | 100.0 % of 203.8 GB in a load of the whole editor, 100 % of the time with a small program |
| 8 | The code of each block of a server with the tables | the same bytes | the same bytes, which `SeedTest` holds for a small server. All 5,668 functions of the real server have them too. |

**What the step decided:**

- **A file for each process, which its memory maps.** Section 5.4 said that each process adds its lists to one file at its end. But the server ends some of its processes by a signal, and a holder ends with the server. **Rejected: one memory for all processes with a lock,** because a process that a
  signal ends inside of the lock stops all others.
- **The samples of a copy start when the copy starts,** and not at its next run, because a copy of the server goes on in the middle of `advance`.
- **`GIULIA_MEMORY_PROFILE` is a setting of its own,** because a profile of the time and one of the memory have other samples.
- **A sample for each 1 MB,** with other places in each process.
- **The test uses a small server,** a program of 60 lines with `make_state` and `advance`. The same test with the server of Giulia in `CloneTest` passed too, but it took this file over its limit of instructions.

### The first check of the whole editor

Measured on 2026-12-28 with the server of this branch, 4 processors and a new store: `giulia load` of the text of the editor, which was 36 MB with its history. It took 156 s, found no error, and ran no test. One process did almost all work. It took 203.5 GB, and it needed 3.3 GB at the end.

| The method | own | with its calls | What the values are |
|---|---|---|---|
| `get_text_part(String, Int, Int)` | 32 % | 42 % | a part of a text, such as one line of an answer or the name in a type. The bytes go one by one into an array that grows, then into a copy, and then into the text. |
| `make_text(Vector{UInt8})` | 15 % | 15 % | the copy and the text at the end of this work. Two thirds of it belong to `get_text_part`. |
| `make_node(Int, Int, Vector{Node})` | 7 % | 7 % | the nodes of syntax trees, half of them from trees that the server reads again from a stored answer |
| `append_text!(Vector{UInt8}, String)` | 6 % | 6 % | the array of a text that comes from several parts |
| `copy_marks(Program)` | 4 % | 4 % | a list with a mark for each part of a definition, a new one for each question |
| `append_number!(Vector{UInt8}, Int)` | 4 % | 4 % | the digits of a number in a text |
| `read_lines(Program, String)` | 3 % | 13 % | the list of the names in an answer |
| `read_node_start!(TextReader, TextTable)` | 3 % | 9 % | the start of a node in a stored tree |
| `split_type_list(TextTable, String, Int)` | 3 % | 7 % | the parts of the name of a type |
| `get_slot_types(TextTable, Int)` | 2 % | 7 % | the types in the name of a method |

- **Most of the memory is short text.** The compiler keeps types, methods and answers as texts, and it reads the parts of these texts again and again. The three largest callers of `get_text_part` are the names of all types of the program (`ask_type_names`, 7 % with its list), the fields of an answer
  about a function (5 %), and the arguments of a type (4 %).
- **The profile does not say what fills the 3.3 GB.** The memory of the process grew from 1.4 GB after 13 s to 3.3 GB at the end. The searches for free memory gave back almost all of the 203.5 GB. The rest is values that live, and
  up to 1 GB of values that no search looked at yet, because a request of the server searches late. Section 13 is about the values that live.
- **The 8.9 GB of another job are not in this run.** That job had a store with the editor from an older compiler, and its first edit also ran 1,421 tests. This run has no tests.

### The time of the same load

Measured on 2026-12-28 with `GIULIA_PROFILE`, the same text, a new store and 4 processors: 134 s, of which one process used 131.5 s of processor time. There are 132,296 samples, and none is without a list. 54 % of the time is in the code of the server, **28 % in the search for free memory**, 12 % in the machine and 6 % in C functions.

| The method | own | with its calls | own share of the bytes |
|---|---|---|---|
| `get_text_part(String, Int, Int)` | 16.2 % | 21.8 % | 32 % |
| `find_place(TextTable, String)` | 11.9 % | 18.1 % | below 1 % |
| `make_text(Vector{UInt8})` | 8.6 % | 8.6 % | 15 % |
| `compute_text_hash(String)` | 7.6 % | 7.6 % | below 1 % |
| `next_row!(Int)` | 5.2 % | 5.2 % | below 1 % |
| `get_slot_types(TextTable, Int)` | 2.8 % | 7.6 % | 2 % |
| `append_number!(Vector{UInt8}, Int)` | 2.4 % | 2.4 % | 4 % |
| `append_text!(Vector{UInt8}, String)` | 2.2 % | 2.2 % | 6 % |
| `split_type_list(TextTable, String, Int)` | 1.6 % | 5.7 % | 3 % |
| `copy_marks(Program)` | 1.6 % | 1.6 % | 4 % |

The own time of a method has the searches that start at its values. So a method with many bytes has a part of the 28 % in its row, and the profile does not say how large this part is.

- **One check takes 20.9 % of the time with its calls: `check_tuple_selection!`.** For a call with a tuple whose types only the run knows, it reads the list of all methods that can fit, and for each method its types again. Almost all of its time comes from the uses of a property (`select_property!`). It
  is no method of the table, because it does its work in others: `get_method_types` needs 16.2 % with its calls, 12.3 % of it for this check, and `find_possible_methods` 11.1 %, 6.1 % of it for this check.
- **`get_text_part`: fewer calls help more.** 21.8 % with its calls. No caller is large: the largest one is `ask_type_names` with 3.3 %. Many of them read an answer again that they read before. Fewer bytes for each call would help only through the search. When its cost follows the bytes, the 42 % of the bytes stand for about 12 % of
  the time, and half of these bytes for about 6 %. This is an estimate and no measure. The probe that gave the texts their size first
  ([section 22.8](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md)) found no gain, but in a compile that needed only 392 MB. The search has a much larger part in the load of the editor.
- **`ask_type_names`: fewer calls, and not fewer bytes.** 5.3 % with its calls, and 0.3 % of it is the question itself. The rest cuts the same answer into the same lines and looks up the same names, while the answer does not change. 4.7 % comes from `get_method_types`, for the types of a method inside of `check_tuple_selection!`.
- **So the best place is above both.** `get_method_types` reads three things for a method each time: its types from its name (7.2 %), the names of all types (5.3 %), and the meaning of each type (3.3 %). When the types of a method, or the answer of the check for a method, stay for the next call, all of this goes away for the second
  call. The upper limit of the gain is 16 % for the types of the methods and 21 % for the check, and the searches for their values are in these numbers. How often the same method comes again is not measured.
- **`find_place` and `compute_text_hash`** need 18.1 % together. They look up the number of a text, and 5.2 % of it comes from the lines of an answer that is a list of names. An answer with numbers in place of names would not need this.

Nothing of this is repaired.

## 16. Fault 402: `explain` answers "Segmentation fault" for a function without code (2026-12-30, no repair)

The traced run of `explain` has machine code only for the functions that the test called in its normal run. When the traced run takes another way, it can call a function without code. Then the answer
must say "the run called a function that the test did not call before". When this function gives a struct of more than two numbers, the answer says "Segmentation fault".

```julia
struct Four
    a::Int
    b::Int
    c::Int
    d::Int
end
make_new(x::Int)::Four = Four(x, x, x, x)

function test_other_way()
    declares(outside_effect)
    if is_first_time()        # true only in the normal run: a file, a lock or a clock can do this
        error("not yet")
    end
    made = make_new(5)        # only the traced run comes here
    return false
end
```

- **The cause:** `fill_table` in `runtime/TracedRun.c` puts `stop_unknown_function` into each slot without code. This function takes the table from its first argument. A function whose result is a larger struct
  gets the address of the result as its first argument, and the table comes after it. So the stop reads the memory of the result as the table.
- **The proof:** with `Int`, `String`, a mutable struct and a struct of two numbers as the result, the same test gives the right message. With `Four`, it gives the fault each time. The fault is also on
  354cb181f, the base of `memory-joined`, and probably since `explain` exists.
- **What is safe:** only the answer of `explain` is wrong. Each normal run has the code of all its functions. The entry of a late function (`enter_late_call` in `runtime/Call.c`) keeps all registers and does
  not read the table.
- **How it showed:** `test_end_of_process_of_commit()` stopped in its normal run, because the helper `change_tables` did not wait for a lock of the store. The traced run got no lock. The helper waits now.

## 17. The load of one more commit

The land of this plan with the arenas and the kept answers makes the row "`load` of one more commit, 10000 functions, instructions" 2.2 % larger in an exact run: 6,930 M in place of 6,780 M.

**The cause is the moment of one search for free memory, and not more work.** The request makes three searches on both states. The second one leaves 7.1 MB in place of 2.6 MB, so the third one comes after 188 MB in place of
64 MB, when 0.51 million values live in place of 0.18 million.

| Measure | Before | With the land |
| --- | --- | --- |
| no search in the request | 6,709.8 M | 6,722.9 M (+0.2 %) |
| an exact run | 6,780 M | 6,930 M (+2.2 %) |
| an exact run, the second search 20 MB later | 6,905 M | |
| normal use, where a request searches late | 6,710 M | 6,937 M (+3.4 %) |

In normal use, a request searches after 512 MB in place of 1 GB. This load takes a number of bytes between the two, so it has one search in place of none. The owner accepted this row, up to 3.4 %, on 2026-12-30.

**A related fact for a later plan, not a part of this one:** `giulia load <folder> <branch> <commit>` goes through each older commit of the repository, also when the store is new. For this repository, that is 6,600 commits, about six
minutes and more than 1 GB. A new repository with only the one commit loads in some seconds within 1 GB.

**This work found a fault of the arenas.** A search that gives up left a part of its marks on the new pages, and took the marks of the pages that a search of an arena left. Then a later search ended the process or freed values that
the program still used. The two rules are in [decision 162](../../documentation/design/architecture-decisions.md). The test "a search that gives up keeps the values of the arenas" in
[ArenaTest.jl](../../test/ArenaTest.jl) has a program for each rule, and the random comparison `arenas` finds a break of each rule in 24 rounds: 9 rounds fail without the first one and 3 without the second one.
