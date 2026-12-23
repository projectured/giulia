# A profile names the functions that cost time and memory

> **Status (2026-12-23):** written after two answers of the owner, and approved by the owner on the same day, with the start of step 1. Section 2 says which decisions are the
> owner's. All others are proposals of the assistant, and the owner approved them with the plan.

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
| P6 | Before the code calls a C function, it writes its stack pointer to the place where the entries of the machine write theirs. Then a sample in a C library also has its callers. [The plan of the tasks](a-program-has-tasks-files-and-processes.md) needs the same word, so the plan that comes first builds it. | A search through the stack for the first address in the code: section 5.3 shows how it gives a wrong function. |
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

With `--memory`, the shares count the bytes that the program took. `taken_bytes` stands in place of `processor_ms`, and `where` and `waiting_ms` are not there. The answer says who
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

### 5.2 The memory

The same walk starts when the machine takes a page for the program. The page counts for the list with its size, and a value of more than 16 KB counts with the size of its own pages. A
smaller step works as today's setting that counts values: the code gets only a part of the page as its room, so it calls the machine earlier. The samples do not depend on
a clock, so two runs give the same answer.

### 5.3 A sample in a C function

The code has a table, and a C function has none. So the walk needs the place where the program left its own code. The entries of the machine already write it (`entry_stack`). A direct
call of a C function does not, so P6 adds it.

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

- [ ] **Step 1: the probe.** A patch in `probe/`, no change of the product. It gives measures 1, 2, 3 and 5 for a function of a branch, the cost of the word before a call of C (measure 4), and
  the share of the functions whose second compile gives the same bytes (section 5.5). **When measure 1, 2 or 3 does not hold, the plan stops for a decision of the owner.**
- [ ] **Step 2: the time.** The sampler, the word before a call of C, and `giulia profile <branch> <function>`. Measures 1 to 5 and 7. Tests: measure 2, and the answer for a program in which one
  function does almost all work.
- [ ] **Step 3: the memory.** `--memory`. Measure 6, and its test.
- [ ] **Step 4: the programs outside of a test.** An executable, the server, and a request of an instance. Measure 8, and its test. The first profile of the server goes into the plan of the
  measures.
- [ ] **Step 5: the expression** of a sample inside of a function. A test with a function that has two loops, where one does almost all work.
- [ ] **Step 6: the proof.** Measure 9, all measures again, and the two open questions of the plan of the measures: why a build needs 0.5 % more after a change of code that it does not run, and
  what the row with two states does differently. An answer to them is no condition of this plan. Then the documents, and the plan moves to `plan/done/`.

Each step is a land of its own, and each land needs the word of the owner. The steps need nothing that is not on `main`. The JSON editor goes first in the order of the lands.

## 8. Not in this plan

- Which values stay alive, and who keeps them.
- The time in which a program waits, beyond its sum.
- A profile of a program that runs already, such as an open editor, without a request.
- Samples for each count of instructions in place of the time. They need rights that a container often does not give.
- The functions inside of a C library, a picture of the profile, and a command that compares two profiles.

## 9. Other plans

- **[The tasks](a-program-has-tasks-files-and-processes.md):** each task has a stack of its own, so the walk must know the end of the stack of the task that runs. The plan that lands
  second does this. A program with many threads needs one timer for each thread.
- **[The measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md):** it keeps the exact numbers and the guard. A profile explains a number, and it is no record.
