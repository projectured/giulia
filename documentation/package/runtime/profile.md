# The profile of a program

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [machine-code.md](../compiler/machine-code.md), [architecture-decisions.md](../../design/architecture-decisions.md)

A program is slow, and an agent wants to know which function is the cause, and which calls lead to it. This document says what `giulia profile` answers, how the
run process finds it, and where the answer has a limit ([decision 166](../../design/architecture-decisions.md#166-a-profile-is-a-walk-over-the-calls-that-wait-after-each-millisecond)).

## What the profile holds

`giulia profile <branch> <function>` runs a test, or another function without arguments, and says where its processor time went:

```json
{"program": 2, "function": "test_report()", "runs": 3170, "samples": 1000, "processor_ms": 1756, "waiting_ms": 7,
 "where": {"code": 99, "machine": 1, "search": 0, "c_functions": 0, "unknown": 0},
 "methods": [{"method": "find_word(String, String)", "own": 97, "with_calls": 97}, {"method": "make_line()", "own": 2, "with_calls": 2}],
 "calls": [{"share": 97, "calls": [{"method": "find_word(String, String)"}, {"method": "count_words(String)", "expression": "find_word(text, word)"},
                                   {"method": "test_report()", "expression": "count_words(make_line())"}]},
           {"share": 2, "calls": [{"method": "make_line()"}, {"method": "test_report()", "expression": "make_line()"}]}]}
```

A share is a part of the processor time, in percent.

| Field | What it says |
| --- | --- |
| `runs` | how many times the function ran. A short function runs again until there are 1,000 samples or the time is over. |
| `end` | how the first run ended that gave no result, with the fields of a test: `outcome`, `exception`, `reason` and `calls`. It is there only for such a run. The samples count all the same. The last run has only the rest of the time. When it does not end in it, and a run before it came to its end, the answer has no `end`. |
| `processor_ms`, `waiting_ms` | the processor time of all runs, and the time in which they waited, such as for a file. The profile has no samples of the second one. |
| `where` | the shares of the code of the program, of the machine, of the search for free memory, and of C functions that the program calls. `unknown` is the share without a list of calls. |
| `own` | the share in which this method is the innermost one. The work of the machine and of a C function counts for the method that called it. |
| `with_calls` | the share in which this method waits or runs. A method that calls itself counts one time. |
| `calls` | the most frequent lists of the calls that wait, the innermost one first, with the expression that each one computes |

The answer has at most 10 methods with a share of 1 % or more, and 5 lists with 5 calls each. `--all` gives each method and each whole list. A method that calls itself, also through other methods, is in a list one time.
So the lists of a recursion are equal, whatever its depth is. Two calls with the same text at two places of a method have a list each.

## How it works

```text
the program runs              the run process `giulia run-profile`       the server
─────────────────             ────────────────────────────────────       ──────────────────────────────
1 ms of processor time   ──>  the place and the stack pointer
                              the walk: slot and call of each frame
                              the time of this list + 1 ms
the function ends        ──>  a new copy runs it again
1,000 samples            ──>  each list with its time              ──>   the names, the shares, the answer
```

- **A sample is a walk over the calls that wait,** as the list of a fault is ([runtime.md](runtime.md#the-calls-that-waited)). The code of the program does nothing for it, so a run without a profile costs nothing
  more, and the program is the one that the tests run.
- **The clock** is a timer on the processor time of the thread, with one signal for each millisecond. It never ends a wait of a C function, because a thread that waits uses no processor time.
- **A sample counts for the time since the last one,** and not for 1 ms. A system with fewer ticks gives fewer samples, and the shares stay right. The time after the last sample of a run counts for
  the first sample of the next run. So a function that needs 0.1 ms has samples too.
- **The cost.** The time of a sample itself does not count. After a sample, the program runs at least 20 times as long as the sample needed, so a deep recursion gets fewer samples, and the run
  is at most 5 % longer.
- **The memory.** The handler of the signal asks the system for nothing: the lists lie in memory that the process shares with its copies. There is room for 131,072 different lists. A list has at most 1,000 calls:
  of a deeper recursion, the first 900 and the last 100.
- **A task.** The list of a sample in a [task](tasks.md) ends at the function of the task, and does not name the function that made the task. No sample comes during a switch to another task, and the next one counts for
  this time. The start and the end of a task belong to no function, so their share is in `unknown`. A sleep counts for `waiting_ms`. A test has [the clock of a test](tasks.md#the-line), so its sleeps take no time.
- **A place inside of a function.** The walk of a fault starts only at a call. A sample can come at each instruction, so two rules are new ([WaitingCalls.c](../../../runtime/WaitingCalls.c)). The instructions that pop registers at the
  end of a function have no rows in the table, and the walk counts them. The code of a copy that lies behind the function gets its name from the calls in it.

## A sample outside of the code

The machine and a C function have no table. The walk then starts where the program left its code. Each function of the machine has an entry, which writes the stack pointer to
`entry_stack` ([machine-code.md](../compiler/machine-code.md#the-entries-of-the-machine)). In a process with a profile, a C function has one too:

```text
without a profile:   the code  ──>  strlen
with a profile:      the code  ──>  entry: entry_stack = the stack pointer; jump to strlen  ──>  strlen
```

The code asks the machine for the address of a C function before each call, and the process of a profile gives the address of the entry. It writes the entry at the first call of the function: 23 bytes of machine code, which change
only two registers that each call can change. No page is open for a write and for code at the same time. A system that lets no process write code gives an error for a program that calls C.

## The files

| File | What it does |
| --- | --- |
| [Samples.c](../../../runtime/Samples.c), [Samples.h](../../../runtime/Samples.h) | the timer, a sample, the sum of equal lists, and the entries of the C functions |
| [ProfileRun.c](../../../runtime/ProfileRun.c) | `giulia run-profile`: the runs of the function, each in a new copy of the process |
| [Profile.gl](../../../server/Profile.gl) | the command: the names, the shares, and the answer |

## The tests

[ProfileTest.jl](../../../test/ProfileTest.jl) checks the answers. It also runs small programs with a process that stops after each instruction ([StepSamples.c](../../../test/StepSamples.c)). At each stop, this process compares the list of a sample
with the calls and the returns that ran. `probe/profile.jl step` does the same with each function of the language program, and its other cases compare the shares with `perf` and measure the cost.

## Limits of today

- It shows the time and not the memory. An executable, the server and a request of an instance have no profile. The
  [plan](../../../plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md) has these steps.
- `methods` names no expression, so the loop inside of a long function that needs the time is not in the answer.
- A copy of a small function counts for the function that has the copy, when the sample comes at no call.
- The call at the end of a function can be a jump. Then the function does not wait any more, and it is in no list.
- A C function that calls the program back does not exist yet, so a list has no C function in its middle.
- `memcmp`, which the code calls to compare two texts, and `memmove`, which a `popfirst!` can call, count for `machine`.
- The run has the code of the tests. An executable calls the methods of a value of an open type itself ([decision 161](../../design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)), so such
  a call costs less there than the profile shows.
- A search for free memory counts for the method that made the value before it. A run with few searches gives their time to a few methods by chance, so more rounds in the function give better shares when `search` is high.
- A run of a function that changes files changes them in each run.
- When the first runs of a function come to their end and a later one runs without end, the answer does not say it. Then `runs` is small, and the lists show the loop.
- The server in Julia does not have the command.
