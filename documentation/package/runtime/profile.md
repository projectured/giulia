# The profile of a program

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [machine-code.md](../compiler/machine-code.md), [architecture-decisions.md](../../design/architecture-decisions.md)

A program is slow or takes much memory, and an agent wants to know which function is the cause, and which calls lead to it. This document says what `giulia profile` answers, how the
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

## The profile of the memory

With `--memory`, the shares count the bytes of the values that the program makes, and not the time:

```json
{"program": 2, "function": "test_large()", "samples": 1381, "taken_bytes": 89920000, "unknown": 0,
 "methods": [{"method": "make_line(Int)", "own": 50, "with_calls": 50}, {"method": "make_tree(Int)", "own": 28, "with_calls": 28}],
 "calls": [{"share": 49, "calls": [{"method": "make_line(Int)", "expression": "push!(bytes, UInt8(97 + index % 7))"}, {"method": "run_rounds(Int)", "expression": "make_line(1000)"},
                                   {"method": "test_large()", "expression": "run_rounds(20000)"}]}]}
```

| Field | What it says |
| --- | --- |
| `taken_bytes` | the bytes of all values that one run makes, with the values that it does not use any more. It is no sample but the count of the machine. |
| `samples` | how many values the shares stand on. A run that takes at most 4 MB has a sample for each value, so its shares are exact. |
| `unknown` | the share of the bytes without a list of calls |
| `calls` | as in a profile of the time, but the innermost call has its expression too: the one that makes the value |

The answer says who makes the values, and not who keeps them alive: that is [the next section](#the-values-that-stay-alive). `runs`, `processor_ms`, `waiting_ms` and `where` are not there. Two runs of the command give the same answer, because no clock has a part in it, unless the time is over.

## The values that stay alive

A program that needs much memory can make many values that it drops soon, or it can hold values that it does not need. A search for free memory helps only in the first case. With `--live`, the answer says what lives at the moment with the most living bytes,
and what holds it ([decision 304](../../design/architecture-decisions.md#304-the-list-of-the-living-values-has-one-way-to-each-value)):

```json
{"program": 2, "function": "test_table()", "taken_bytes": 1681728, "living_bytes": 417072,
 "moment": {"taken_bytes": 1408584, "calls": [{"method": "make_line(Int)", "expression": "push!(bytes, UInt8(97 + (index + number) % 7))"}, …]},
 "types": [{"type": "String", "count": 4000, "bytes": 288000, "share": 69}, {"type": "Row", "count": 4000, "bytes": 96000, "share": 23}, …],
 "holders": [{"share": 69, "count": 4000, "type": "String", "way": "Vector{Row}[…].text", "start": "a value of test_table()"}, …]}
```

| Field | What it says |
| --- | --- |
| `living_bytes` | the bytes of all values that live at the moment. The sum of `types` is this number. |
| `moment` | the bytes that the run took until then, and the calls that waited |
| `types` | how many values of each type live, and their bytes. The block of the elements of an array counts for the array. |
| `holders` | the values with the same way from the same start. `[…]` stands for each element of an array. `…` at the end of steps stands for any number of these steps, as in `Link.next….text` for the texts of a list. |
| `start` | what holds the first value of the way: a value of a call that waits, a constant, a scoped value, a task, or an address that C keeps |

`giulia profile <instance> --live` gives the values that an instance has between two requests. There, `start` is a variable and the way begins with its name, as in `table.rows[…].text`. The answer has `instance` in place of `function`, and no `moment`.

- **Each value counts one time,** for the shortest way to it. When two things hold a value, the answer names the nearer one, and the value still lives when only this one goes away.
- **Two runs give the same answer,** when the function takes the same values each time.

## How the list of the living values comes

```text
first run:   search ─── search ─── search ───── search ──── … ─── end        each search counts the living bytes; the largest count gives the moment
second run:  ──────────────────────────────── search at the moment ──> the walk from the starts to each living value ──> the list; the run ends here
instance:    a copy of its process makes the search and the list; the instance takes its next request
```

- **The next search of the first run** comes when 1/8 more bytes than the most until now can live. Until then no moment can be much larger. So the bytes at the moment are at least 8/9 of the true maximum, or at most 1/256 of the taken bytes less than it.
- **The cost.** The searches of a program whose living bytes grow all the time cost together about nine times the last one. A run of 0.4 s with 4 million living values needs 6 s, and most programs need less than two times their time. The list needs 16 bytes for each living value.
- **The walk goes to the nearest values first,** and gives each value the group of its way. An index of an array makes no other way. A value whose type is on its way already belongs to the group of the first value of this type, so a list has one group and not one for each member.
- **A value on the stack belongs to a call.** The run process reads the stack from the outermost call to the innermost one. A function saves a register of its caller in its own frame, and the walk gives this value to the call that uses the register.
  The C code of the machine changes the registers too. So the process that makes the list writes 23 bytes of code before each entry of the machine, and this code notes the registers of the call.
- **A run with `--live` opens no arenas.** A block of `run_in_arena` is then the plain call of its function, because the two runs must take the same bytes. So `taken_bytes` has no copies of the results of blocks. An instance has no open arena between two requests, and its list has the values that came out of one.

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

## How a sample of the memory works

```text
the code takes values from its room      | a  b  c  d  ...          |          |
                                         ^ next                     ^ end of the room = the next sample place, or the end of the page
a value that does not fit           ──>  the machine gives it a place, counts the taken bytes, and makes a sample when they went over the sample place
```

- **A sample place is a number of taken bytes,** and the value that goes over it is the sample. The sample stands for the bytes from the last place to this one. The machine ends the room of the code at the next place, so the code calls the machine there.
  The code of the program is the same as without a profile ([Machine.c](../../../runtime/Machine.c), `sample_values`).
- **The distance between two places changes,** from a half of the step to one and a half of it, with the same numbers in each run. With equal distances, a loop whose values take a part of the step would give the same value each time.
- **At most two runs.** The first one has a step of 64 KB. When it gives less than 1,000 samples, a second run has a smaller step: the taken bytes divided by 1,000, or each value when the run took at most 4 MB. Then only the second run counts.
- **An array that grows at its place** counts with its new block, as an array that moves does. Near a sample place, the machine moves an array that grows at its place without a profile, and the count stays the same.
- **The error of a share** is that of a poll with this number of samples, so about 1.5 points with 1,000 samples. The bytes of all samples differ from the taken bytes by at most one and a half steps.

## The profile of the server

The server is a program of the language too, so its developers use the same samples. The code of a normal server has no tables of its calls. `write-seed --profile` writes a server with the same code and with these tables:

```text
giulia write-seed server /tmp/profiled/seed --profile          in the store with the branch `server`
cp giulia /tmp/profiled/giulia
GIULIA_MEMORY_PROFILE=/tmp/samples /tmp/profiled/giulia start <a store without a server of its own>
…                                                              the commands to measure
giulia profile /tmp/samples                                    in the first store, which has the program of this server
```

`GIULIA_PROFILE` gives the samples of the time in the same way. The answer has the fields of a profile, and `processes` in place of `function`: how many processes have samples.

- **Each process has a file of its own in the folder,** which its memory maps. The server makes a copy of its process for each request, and it ends some of them by a signal. So the samples are in the file at each moment, and no process must write them at its end.
- **A copy goes on in the middle of the run of its parent.** The code asks the machine for the address of `fork` and of `syscall`, and gets the address of a function that also starts the samples of the copy.
- **A sample stands for 1 MB,** and the places of each process are others, because the first distance comes from the number of the process. So many small processes have the right share together, but two runs do not give the same answer. `taken_bytes` is the sum of the samples.
- **The names come from the store.** The file `slots` of the seed has the number and the hash of the program, and the name of each function in this store. The folder of the samples gets a copy of it. A store without this program refuses the samples.
- **The folder must be new,** so the samples of two servers do not come together by mistake.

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
| [Samples.c](../../../runtime/Samples.c), [Samples.h](../../../runtime/Samples.h) | the timer, a sample, the sum of equal lists, the entries of the C functions, the notes of the registers for `--live`, the samples of the memory, and the files of the processes of a server |
| [ProfileRun.c](../../../runtime/ProfileRun.c) | `giulia run-profile`: the runs of the function, each in a new copy of the process |
| [LiveValue.h](../../../runtime/LiveValue.h) | the moment with the most living bytes, and the list of the living values of a run or of an instance |
| [Server.c](../../../runtime/Server.c) | `start_profile`: the two settings of a server |
| [Seed.gl](../../../server/Seed.gl) | `write-seed --profile`: the code of a server with the tables of its calls, and the file `slots` |
| [Profile.gl](../../../server/Profile.gl) | the command: the names, the shares, and the answer |
| [LiveProfile.gl](../../../server/LiveProfile.gl) | the option `--live`: the types, the ways and the starts with the names of the program |

## The tests

[ProfileTest.jl](../../../test/ProfileTest.jl) checks the answers. It also runs small programs with a process that stops after each instruction ([StepSamples.c](../../../test/StepSamples.c)). At each stop, this process compares the list of a sample
with the calls and the returns that ran. [SeedTest.jl](../../../test/SeedTest.jl) checks the profile of a small server, and that its code has the same bytes with and without the tables. `probe/profile.jl step` does the same with each function of the language program, and its other cases compare the shares with `perf` and measure the cost.
[LiveProfileTest.jl](../../../test/LiveProfileTest.jl) checks `--live` with thirteen functions that each keep one kind of value too long.

## Limits of today

- A word on the stack can look like an address, or can have a value that the program does not use any more. So a call can hold a value that no variable of the program names, as in each search for free memory.
- The code does not know the names of the variables of a function. So a start names the call and the type of the value.
- An executable and a request of an instance have no profile of their time. A server has no list of its living values. The
  [plan](../../../plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md) has these steps.
- `methods` names no expression, so the loop inside of a long function that needs the time is not in the answer.
- A copy of a small function counts for the function that has the copy, when the sample comes at no call.
- The call at the end of a function can be a jump. Then the function does not wait any more, and it is in no list. So a value that `make_line` makes in its last call counts for the method that called `make_line`, with the expression `make_line(1000)`.
- A profile of the memory does not count what a C function takes, such as LLVM in the server.
- The tests that a server runs are other programs, so its samples do not have them.
- A C function that calls the program back does not exist yet, so a list has no C function in its middle.
- `memcmp`, which the code calls to compare two texts, and `memmove`, which a `popfirst!` can call, count for `machine`.
- The run has the code of the tests. An executable calls the methods of a value of an open type itself ([decision 161](../../design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)), so such
  a call costs less there than the profile shows.
- A search for free memory counts for the method that made the value before it. A run with few searches gives their time to a few methods by chance, so more rounds in the function give better shares when `search` is high.
- A run of a function that changes files changes them in each run.
- When the first runs of a function come to their end and a later one runs without end, the answer does not say it. Then `runs` is small, and the lists show the loop.
- The server in Julia does not have the command.
