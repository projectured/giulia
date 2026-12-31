# A program has tasks, files and processes

> **Status (2026-12-23):** approved by the owner, who decided its main points in a discussion on 2026-12-17. Step 1, the probe, is done: measures 1 to 4 hold, and
> [section 18](#18-the-probe-of-step-1) has the numbers. The owner accepted its proposal on 2026-12-20: a check counts down a word of the thread. Part 1 of step 2, the checks,
> is done and on `main` since 2026-12-20. The owner accepted one change of point 2 of section 6 with it: a function that calls no function has no check at
> its start ([section 19](#19-the-checks-part-1-of-step-2)). Part 2 of step 2, the tasks on one thread, is done too: the owner approved its design on 2026-12-23
> ([section 20](#20-the-tasks-on-one-thread-part-2-of-step-2)). Step 3, the deterministic tests, is built: the owner approved its design on 2026-12-23,
> and its parts came to `main` from 2026-12-24 on ([section 21](#21-the-deterministic-tests-step-3)). The last one is the second half of part 2, the files that stay open. The owner approved its land on 2026-12-24.
> The owner approved the design of step 6 for one thread on 2026-12-25 ([section 23](#23-tasks-between-the-requests-step-6-on-one-thread)). On 2026-12-30 the owner ordered the design of step 5, the threads, before step 6 is built. It is in
> [section 24](#24-threads-step-5) as text, and nothing of it is built. Step 6 keeps its approval and comes later. This is the last of five language plans for the port of the projectured editor.
>
> **The order with the other plans (the owner, 2026-12-27):** step 5 takes what a thread owns from the design of [the memory with threads](../../documentation/design/memory-with-threads.md) and makes no other. [section 7.1 of the roadmap](the-roadmap.md#71-the-plans-that-work-on-the-same-parts) has the rules.

## 1. The goal

A program of Giulia computes on one thread, and it reaches the world only through C functions. The editor reads and watches files, starts programs, waits for timers and does
work in the background, most of it at the same time. Such work makes three promises of Giulia hard: a kept test result equals a new one, a request of an agent takes effect completely or not
at all, and a running program takes an update.

This plan answers one question:

**Can a program work with tasks, threads, files and processes as in Julia, and keep these three promises?**

| Goal | What this plan gives |
|---|---|
| short cycle | Each test is deterministic, so the store keeps its result. A test that waits for 10 seconds needs no real time. |
| the agent knows what to do | A test that uses the outside fails and names the place. A test whose tasks all wait for each other ends, and the answer lists them. |
| many agents | An instance keeps its background tasks when a request fails. |
| the port of the editor | Tasks, locks, channels, timers, files, processes, sockets, and C code that calls Giulia. |

**The five language plans for the port:** A. [values](the-language-gets-the-values-of-julia.md), such as tuples, symbols and keyword arguments;
B. [types and functions](a-call-selects-its-method-when-the-program-runs.md); C. [memory and faults](the-program-gets-its-memory-back.md);
D. [fields by name](a-field-is-found-by-its-name.md); E. this plan.

**Four words of this plan:**

- A **task** is a function that runs beside others, with a stack of its own. A **thread** is what the system gives to a processor. Many tasks share a few threads.
- The **outside** is all that a program can reach without its own memory: files, other processes, the network, the clock, random numbers and environment variables.
- A **check** is a place in the machine code where a thread looks if it must stop.

## 2. What is decided

The owner agreed to each of these points on 2026-12-17.

| | Decision |
|---|---|
| 1 | Tasks run as in Julia: many tasks on a few threads, with shared memory. |
| 2 | A thread checks for a stop at the start of each function, in each loop, and when it takes memory. A short loop without calls checks after each 1,024 passes. On 2026-12-20 the owner accepted that a function that calls no function has no check at its start ([section 19](#19-the-checks-part-1-of-step-2)). |
| 3 | The search for free memory and the stop by a person use the same checks. A thread inside a C function counts as stopped for the search, and waits when it comes back. |
| 4 | A stop by a person is an `InterruptException` at the next check. Each `finally` runs. Inside `disable_sigint() do ... end` the stop waits until the end of the block. |
| 5 | Before a request of an agent, all tasks of the instance stop, the process makes its backup, and then the tasks continue. So a request can wait for a background task. |
| 6 | When the request fails, the backup continues all tasks from the time of the copy. |
| 7 | A task that was inside a C function at the copy gets an exception in the backup. The answer names it, and each task that used the outside after the copy. |
| 8 | Each test is deterministic, and Giulia checks this. A test that reaches a real process, the network or an environment variable fails, and the error names the place. Only a test with a declaration can do this, and it runs each time. |
| 9 | A file that a test reads is an input of its result, with a hash of what the test read. A list of a folder and the answer "it does not exist" are inputs too. |
| 10 | Each run of a test gets an empty temporary folder of its own. What is in it is no input. |
| 11 | The system gives each test a fixed order of its tasks, a clock of its own, and a fixed start for `rand()`. `giulia test --threads 4` uses real threads and the real clock, and keeps no result. |
| 12 | Giulia has its own code for waits, on the functions of Linux. The functions of the library keep the names and the meaning of Julia. |
| 13 | The tests of the editor become deterministic in Julia, before the port. This is a separate plan in the repository of the editor. |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

## 3. What the measures showed

**What the editor uses.** [count-outside.jl](../../probe/count-outside.jl) searched the text of the editor on 2026-12-17. The lines are those of `source/` that are no comment:

| Part | Lines |
|---|---|
| locks | 257 |
| `Timer`, `sleep`, `timedwait` | 53 |
| atomic values | 51 |
| `@spawn`, `@async` | 50 |
| HTTP and web sockets | 37 |
| watch files | 30 |
| start a process | 27 |
| `Channel` | 24 |
| look at a process or stop it | 22 |
| open a socket | 6 |
| `@cfunction` | 2 |

**What its 741 test files use:**

| The test file uses | Files |
|---|---|
| nothing from outside | 512 |
| files, and nothing else | 107, and 69 of them use a temporary folder |
| tasks, waits and the clock, and no process, network, random number or variable | 82 |
| a process, the network, random numbers or an environment variable | 40 |

A search of the text does not see what the code under test does. So the real numbers come with the port.

**What a check costs.** [stop-place-costs.jl](../../probe/stop-place-costs.jl) in Julia, the least of 2,000 rounds, in ns for each pass:

| Loop | No check | Check in each pass | Check after 1,024 passes |
|---|---|---|---|
| sum of integers | 0.04 | 0.46 | 0.06 |
| count of one byte in a text | 0.03 | 0.38 | 0.05 |
| sum of floats | 0.42 | 0.43 | 0.42 |
| hash of a text | 0.87 | 0.87 | 0.84 |
| look-up in a `Dict` | 3.7 | 3.7 | 3.7 |

A check in each pass costs much only where the processor does many passes at the same time. One more check in each call of a small function, about 2 ns for a call, was smaller than the
difference between two runs.

**A copy of a process can continue its tasks.** [task-copy.c](../../probe/task-copy.c) has 64 tasks with stacks of their own on 4 threads. In five runs, the process made 100 copies of itself while the tasks
computed. Each copy continued all tasks on new threads, and all results were right. One more task was inside the C function `read`, and in each copy its call ended with an error. The stop of
all threads took 0.1 ms in the mean of one run and 3 to 40 ms in the other four. The copies ran beside the process, with up to 84 threads on 8 processors.

**What tasks cost in Julia.** [task-costs.jl](../../probe/task-costs.jl), 4 threads, one run, the median of 9 rounds. These are the limits of section 14:

| Work | Time |
|---|---|
| start `@async` and wait for it | 0.48 µs |
| start `@spawn` and wait for it | 1.5 µs |
| send a value to another task of the same thread, and one back | 1.4 µs |
| take a free lock and give it back | 12 ns |
| put a value into a `Channel` with room, and take it | 37 ns |
| run a program that does nothing | 0.19 ms |
| run a program and read its text | 1.0 ms |

## 4. What the language gets

| Part | Syntax |
|---|---|
| tasks | `@async`, `@spawn`, `Threads.@spawn :default`, `wait`, `fetch`, `istaskdone`, `current_task`, `yield`, `errormonitor`, `@sync`. `@sync` comes with the macros ([section 20](#lock-and-sync-come-with-the-macros)) |
| tasks that wait for each other | `ReentrantLock`, `lock`, `@lock`, `Threads.Condition`, `Base.Event`, `Channel` with `put!`, `take!`, `close` and `bind`. `@lock` comes with the macros |
| atomic values | `Threads.Atomic`, `@atomic` fields |
| time | `time`, `time_ns`, `now`, `sleep`, `Timer`, `timedwait` |
| a stop | `schedule(task, InterruptException(); error = true)`, `disable_sigint` |
| files | `open`, `read`, `write`, `close`, `readdir`, `mkpath`, `rm`, `cp`, `mv`, `stat`, `mktempdir`, `FolderMonitor` |
| processes | `` `git status` ``, `run`, `open`, `pipeline`, `wait`, `kill`, `success`, `stdin`, `stdout`, `stderr`, `ENV` |
| sockets | `listen`, `accept`, `connect`, for addresses of the network and for paths |
| random numbers | `rand`, `Random.seed!`, `Xoshiro`, with the numbers of Julia |
| C code that calls Giulia | `@cfunction(f, Cint, (Ptr{Cvoid},))`, when a program needs it |
| only in Giulia | the statement `declares(outside_effect)` of a test, section 9. It is built. |

As in plan A, a function of the library comes in when a program needs it, as our own simple code. The generator of the random numbers is a hard part, so it is a copy from Julia with its notice.

**The rule stays:** each accepted program gives a result that stock Julia can give. With threads, Julia can give more than one. There is one difference in what a program can do:
`schedule` with an `InterruptException` also stops a task that computes.

## 5. Tasks and threads

- **A task has a stack of its own** in the memory of the process. It reserves 4 MB of addresses, and it takes memory only for the pages that it uses. The page behind the end is closed, so a full stack gives the
  exception of plan C. A new task gets the stack of one that ended.
- **The number of threads** comes from `--threads`, as in Julia. Without it, a program has the two threads of Julia since version 1.12: one in the pool `:interactive` for the first task, and one in `:default`
  (the owner, 2026-12-30, [section 24](#how-many-threads-a-program-has)). The pools work as in Julia.
- **`@async` stays on the thread of its parent.** So two such tasks never run at the same time, and one gives way only when it waits. The editor depends on this. A task of `@spawn` goes to each free thread.
- **Scoped values.** A new task gets those of the task that started it (plan C).
- **An exception that ends a task** comes out of `wait` and `fetch` as a `TaskFailedException`, as in Julia.

**The memory of the program with many threads:**

- **Each thread takes whole pages** and puts its new values into them. So a new value needs no lock.
- **The search** runs when all threads stopped, on the thread that asked for it. Measure 6 shows if it needs more threads.
- **The table of selections** of plan B is one for the process. A read takes no lock. A new row is complete before another thread can see it, and only one thread at a time adds rows.
- **Locks and channels** are ordinary code in the library, on atomic values and on the list of section 7. A task that waits for a lock gives its thread to another task.
- **Two tasks that write the same field without a lock** are a fault of the program, as in Julia. One value of 8 bytes or less is always one of the two. A larger value or a `Dict` can be broken.

**Rejected:** one thread of the system for each task. `@async` then loses its meaning, and code of the editor that needs no lock today needs one.

## 6. The stop of a thread

```julia
for i in 1:length(samples)
    total += samples[i]          # no call and no new value: a check after each 1,024 passes
end
```

- **A check counts down a word of the thread.** When the word goes below 0, the thread saves its registers on the stack of its task and calls the run process. Outside of a test
  the word is large. In a test with tasks of `@spawn` it is 10,000 at the start of each turn, so the run process counts the turns and not each check. A stop writes 0 into the word of each thread that
  runs, again and again until the thread stops, because the thread can write over it once (the owner, 2026-12-20, after the probe of step 1).
- **Four things write 0 into the word:** a search for free memory, the copy for a backup, the check before an update, and a stop of a task.
- **The compiler places the checks from the text of the function,** and not LLVM. So the code for the report of a fault has the same checks as the normal code.
- **A thread that calls C** first writes the end of its stack to a known place. From then on, it counts as stopped. The search sees all values that the call got, because the code writes their addresses onto the stack of the caller before the call.
- **A stop of one task** does not stop the others. If the task waits, its wait ends with the exception. If it is inside a C function, the exception comes after the function.
- **During `finally`** a second stop waits until the block ends.
- **`giulia run` and Ctrl-C:** the first task of the program gets the `InterruptException`, as in Julia.

**Rejected:** stop a thread at any instruction with a signal. It needs no check. But an exception could then come in the middle of a change of a dictionary, and no two runs would stop at the same place.

## 7. The wait for the outside

**One list for the process** has each task that waits for the outside. A thread without a task that can run waits for this list in `epoll_wait`. When a task becomes ready, another thread can take it.

| A task waits for | The function of Linux |
|---|---|
| data of a process or a socket | `epoll_wait` says that a `read` gives data now |
| a timer | the time until the next timer is the limit of `epoll_wait` |
| the end of a process | `pidfd_open` gives a file that becomes ready at the end |
| a change of a file | `inotify` |
| another task | nothing: the other task puts it into the list of tasks that can run |

- **A program starts** with `posix_spawn`, which copies no memory.
- **A read of a file on the disk** does not wait in the list. It holds its thread until the data is there, as in Julia.
- **The address of a name** comes from a function of C that can wait for long, so it runs on a thread of its own.
- **A C function that computes for long** holds its thread. The other tasks of this thread wait, as in Julia.

**Rejected:** the library libuv, as in Julia. It also supports Windows and macOS. But it gives each result through a call from C into Giulia, the backup of an instance needs a special function of it, and a test
clock needs a second list of waits beside it. The names of section 4 stay the same, so a later change to libuv is possible.

## 8. C code that calls Giulia

This section waits until a program needs it (the owner, 2026-12-25, [section 22](#four-points-that-the-owner-approved)).

```julia
drop_focus_event(user_data::Ptr{Cvoid}, event::Ptr{Cvoid})::Cint = ...

filter = @cfunction(drop_focus_event, Cint, (Ptr{Cvoid}, Ptr{Cvoid}))
SDL_SetEventFilter(filter, C_NULL)
```

- **The function can not be a closure,** and its types are those that a C function can have.
- **The address stays the same** when the function gets a new version, because it leads to the slot of the function. So a C library can keep it through an update.
- **The call comes on a thread of Giulia.** If a thread of a C library makes the call, the process ends with a reason. Both uses in the editor are on the thread of the window.
- **An exception must not leave the function,** because the C functions in between are then in an unknown state. The process ends with the exception as its reason. In an instance, the backup takes over.

## 9. A test is deterministic

### What the system gives

- **The order.** All tasks of a test run on one thread, also those of `@spawn`. The tasks that can run stand in a line. The first one runs until it waits, ends or calls `yield`. Then it goes to the
  end of the line. A task of `@spawn` also goes there after 10,000 checks, and a task of `@async` does not ([section 21](#three-changes-of-the-approved-plan)).
  The number of the checks depends only on the program, and never on the machine or its load.
- **The clock.** It starts at 2026-01-01 00:00:00 UTC. Each read of the clock moves it by 1 µs. When all tasks wait, it jumps to the next timer. So `sleep(10)` needs no real time, and a loop that looks at the clock ends.
- **The random numbers.** Each test starts with the same numbers.
- **A temporary folder.** It is empty at the start, and `mktempdir` and `tempname` give paths in it. It is deleted after the test.

```julia
function test_load()
    task = @spawn load_document("person.json")
    limit = time() + 10
    while !istaskdone(task) && time() < limit
        sleep(0.01)                          # the clock jumps when the other task waits too
    end
    return istaskdone(task) && fetch(task).name == "Ada"
end
```

This test gives the same result in each run. Its record holds the functions that it used and the file `person.json`.

**When all tasks wait for each other,** and no timer can wake one, the test ends with the outcome `stopped`. The answer lists each task with the calls that wait. In Julia, such a test never ends.

### Files as inputs

| The test does | The record holds |
|---|---|
| reads a file | its path and the hash of what the test read |
| asks if a path exists | the path and the answer |
| lists a folder | the path and the hash of the names |
| asks for the size or the time of a change | the path and the answer |

- **Before the server uses a kept result,** it reads each of these again. One command reads each file only once. The time and the size of a file are no proof that its content is the same.
- **A path in the record** is the one that the program wrote. A relative path belongs to the folder of the agent that sent the command. So two agents with equal files share the results.
- **The temporary folder** makes no record. A special file, such as those in `/proc`, is the outside.
- **A write outside of the temporary folder** is a use of the outside.

### A test that needs the outside

```julia
function test_git_status()
    declares(outside_effect)                         # starts git
    return occursin("On branch", read(`git status`, String))
end
```

Without the first line, the compiler finds the effect, and the test has an error at the step that is the cause. It does not run
([decision 122](../../documentation/design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)).
Behind a call that selects its method in the run, only the run sees the effect. It then ends, and the test fails:

```json
{"test": "test_git_status()", "outcome": "failed",
 "outside": {"use": "starts the program git", "function": "test_git_status()", "expression": "read(`git status`, String)"}}
```

- **With `declares(outside_effect)`,** the test has the real clock, processes, the network, environment variables and writes to each folder. It runs each time, and the answer counts these tests. Its tasks still run in the fixed order.
- **Only the test itself can say it.** The statement in a function that the test calls is a fact about this function, and the test still needs its own.
- **What a test needs no statement for** (the owner, 2026-12-22): a file that it reads through the library, the clock of the test, and its random numbers. The record holds them as inputs,
  or the system replaces them, so they are no effect outside. The functions of the library for them reach C, so each one must say that it is an input. Step 3 decides the form of this word,
  and the compiler, the run and the record of the test read the same one.
- **A C function of the program** is the outside too, if it has no declaration that it depends only on its arguments ([decision 9](../../documentation/design/architecture-decisions.md#9-a-library-is-a-definition)). Today, such a
  test needs `declares(outside_effect)` or the declaration, and this is built.

### Real threads

`giulia test main --threads 4` runs the tests with 4 threads and the real clock. It keeps no result. It looks for faults that need two threads at the same moment. The tests of the fixed order can not find these.

**Rejected:** only the tests change, and the system trusts them. A test can not order the tasks that the code under test starts, and one forgotten use of the clock would give a wrong kept result.
**Rejected:** a test with a second thread runs each time, as the plan of the port said before. 82 test files of the editor would then keep nothing.

## 10. Background tasks in an instance

```julia
watcher = @spawn while true                          # a request of yesterday
    wait_for_change(folder)
    put!(changes, read_documents(folder))
end
```

1. **The copy.** The request comes. All tasks stop at their checks, the process makes its backup, and the tasks continue.
2. **The request runs.** The background tasks run beside it. The request can wait for them.
3. **A good end.** The backup ends. The background tasks continue.
4. **A failure.** The instance ends. The backup starts new threads, makes a new list of waits from the tasks that wait, and continues all tasks from the time of the copy.

| In the backup, a task that | does this |
|---|---|
| computed | continues after its check |
| waited for a lock, a channel, a timer, data or a file | waits again; a timer ends at the same time of day |
| was inside a C function | gets an exception from this call |
| waits for the end of a program that it started | gets an exception, because Linux gives the result of a program only to the process that started it |

```json
{"outcome": "stopped", "reason": "BoundsError",
 "instance": "as before the request",
 "ended_calls": [{"task": "watch_display()", "c_function": "XNextEvent"}],
 "used_outside": [{"task": "save_documents()", "use": "wrote /home/agent/a.json"}]}
```

- **What a task did outside after the copy stays.** It can write a file again, or miss data that the instance already read.
- **The limit of time of a request** counts all that the process does since the request stands in the line (the owner, 2026-12-25, [section 23](#five-points-that-the-owner-approved)).
- **A background task that ends with an exception** is in the next answer, with its reason. Nobody has to wait for it to see this.

**Rejected:** the background tasks stand still during a request. A request that waits for one of them never ends. **Rejected:** no backup while tasks run. Each request that fails then ends the editor.

## 11. The update of a running program

The check of plan C finds values of old structs. This plan adds the second condition: **no task is inside a function whose machine code changes.** All tasks stop, and the system looks at the calls that wait on each stack.

```json
{"update": "refused", "running_functions": [
  {"function": "watch_files(String)", "task": 7, "started_by": "start_editor()"}]}
```

The agent then stops this task, asks for the update, and starts the task again. A function that the task only calls from time to time changes without this step.
[The plan of the changed structs](a-live-program-takes-a-changed-struct.md) then takes both refusals away: the update converts the old values, and `--restart` stops and starts the task.

**Rejected:** the task continues with the old function until it ends. Two versions of a function then work on the same data. A task such as a watcher never ends.

## 12. The cost of an edit

The table says what must occur. Step 7 compares it with the real server. 100 tests use tasks, 10 of them read the file `person.json`, and 5 have `declares(outside_effect)`.

| Edit | Tests that run |
|---|---|
| a function that no test uses | the 5 |
| the file `person.json` gets other bytes | the 10 and the 5 |
| `person.json` gets a new time of its change, with the same bytes | the 5 |
| another file in the same folder | the 5, and those that listed the folder |
| the body of a task that one test starts | this test and the 5 |

## 13. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the probe.** A small C program without the compiler: tasks with stacks, checks, the list of waits with a timer, a pipe, a program and a watched file, the fixed order with the test clock, and a backup that continues
  tasks in each state of section 10.
  *Done when* this plan has the numbers for measures 1 to 4 of section 14. **If one of them does not hold, the plan stops for a decision of the owner.**
  **Done on 2026-12-19** with [task-system.c](../../probe/task-system.c). Measures 1 to 4 hold. [Section 18](#18-the-probe-of-step-1) has the numbers.
- [x] **Step 2: tasks on one thread.** The checks, `@async`, locks, channels, timers and the stop of a task.
  *Done when* each part has a test that compares with stock Julia, and a loop without calls stops.
  *Needs* the closures of plan B, and the exceptions and scoped values of plan C, except for part 1.
  - [x] **Part 1: the checks.** The compiler places them, and the run process gets the word and the function that a check calls. [Section 19](#19-the-checks-part-1-of-step-2)
    has the design. **Done on 2026-12-20**, with a new seed in a commit of its own. The owner accepted the rule for the start of a function and the land on the
    same day.
  - [x] **Part 2:** `@async`, locks, channels, timers and the stop of a task. [Section 20](#20-the-tasks-on-one-thread-part-2-of-step-2) has the design and its six parts. **Done on 2026-12-23.**
- [x] **Step 3: the deterministic tests.** Section 9, but for processes and sockets: the order, the clock, the random numbers, files as inputs, the temporary folder, and the word for a function of the library that is an input.
  [Section 21](#21-the-deterministic-tests-step-3) has the design and its six parts.
  *Done when* the first part of the proof holds for tasks on one thread, and the rows of section 12 come from the real server.
  Reads and writes of files come in this step.
- [ ] **Step 4: processes, sockets and watched files.** Section 7, and not `@cfunction` of section 8, which waits until a program needs it (the owner, 2026-12-25).
  [Section 22](#22-programs-streams-sockets-and-watched-folders-step-4) has the design and its five parts.
  *Done when* each function of section 4 has a test, and a test that starts a program has an error without `declares(outside_effect)`.
- [ ] **Step 5: threads.** `@spawn`, the pools, atomic values, the search and the table of selections with many threads, and `--threads`.
  [Section 24](#24-threads-step-5) has the design and its eight parts. The owner ordered the build of part 1 on 2026-12-30. The other parts wait for the open arenas and the word of the owner.
  The turns of 10,000 checks in a test come here, for the tasks of `@spawn`. A `while` loop will read a page and count no passes
  ([the plan of the speed](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md)). So the read of an atomic value counts as a check, and also `istaskdone`, `isready`, `isopen` and
  `islocked`. If they do not count, `while !istaskdone(task) end` holds the only thread of a test for ever (a proposal of the assistant).
  Fact 8, no shared state, of [the summary of a method holds its facts](the-summary-of-a-method-holds-its-facts.md) is a part of this step (the owner, 2026-12-24).
  *Done when* the second part of the proof holds, and the start of a task on another thread warns about a method with shared state.
  *Needs* step 2 of plan B, and the search of plan C.
  **`@atomic` comes to the language in this step** (the owner, 2026-12-24). Until then, Giulia refuses it with a message, and the converter of the projectured editor writes a plain field, a plain read and a plain write in place of
  the three simple forms, which is right on one thread. The converter refuses all other forms, such as `@atomic x.count += value()`, because `value()` can wait, and `@atomicswap`. A check of the converter fails when Giulia gets `@atomic`.
- [ ] **Step 6: instances and updates.** Sections 10 and 11.
  [Section 23](#23-tasks-between-the-requests-step-6-on-one-thread) has the design for one thread and its five parts, which the owner approved on 2026-12-25. It comes after the design of step 5 (the owner, 2026-12-30).
  *Done when* each row of the table of section 10 has a test, and each refusal of section 11 too.
  *Needs* the instances of [the tools of an agent](../done/the-tools-of-an-agent-are-functions.md), and the check of plan C.
- [ ] **Step 7: the proof and the measures.** Section 14, with a report in this plan.

## 14. The proof and the measures

**The proof has four parts.** One difference stops the plan until its cause is known.

1. **Tests are deterministic.** 1,000 random programs with tasks, locks, channels, timers and files run 10 times each, half of them while other work takes all processors. Each run gives the same result and the same order of the tasks.
2. **Threads are correct.** The same programs, made so that their result does not depend on the order, run with 1, 4 and 16 threads, and a search at each 100th check. Each result is that of stock Julia.
3. **Kept results.** 10,000 random edits of programs and of the files that they read. Each kept result is equal to one of an empty store.
4. **Instances.** 1,000 random requests, half of which fail, to an instance with 20 background tasks in random states. After each failure, the state is the one from the time of the copy, and each task continues or has its exception.

**The measures.** The limits are proposals of the assistant. The limits 1 and 2 come from Julia. Nobody measured any of them in Giulia.

| | Measure | Limit |
|---|---|---|
| 1 | start of a task and the wait for it, on the same thread / on another one | 0.48 / 1.5 µs |
| 2 | a value to another task and back; a free lock; a program that does nothing | 1.4 µs; 12 ns; 0.19 ms |
| 3 | the stop of all threads, 4 threads that compute, processors free | 1 ms |
| 4 | from the failure of a request to the moment when 20 tasks continue in the backup, 150 MB | 20 ms |
| 5 | the compile of the compiler by itself, with the checks | 2 % slower than before this plan |
| 6 | a full search of the editor's 150 MB of live data, when 4 threads compute | the limit of plan C for one thread, and 1 ms more |
| 7 | 1,000 tests that each call `sleep(10)` | 1 s in all |
| 8 | the look at 100 files of 100 KB each, before the server uses kept results | 20 ms |

If a limit does not hold, the report names the cause. The owner then decides how to continue. Step 1 measured 1 to 4 and 7 in C, without the compiler:
[section 18](#18-the-probe-of-step-1).

## 15. What changes in the system

- **The compiler** places the checks, and it gets tasks, atomic values and `@cfunction`.
- **The run process** gets the tasks, the threads, the list of waits and the test clock. The limits of a test and of a request count the time of their own tasks.
- **The record of a test** holds files, and the use of the outside that ended the run.
- **The server** looks at the files of a record before it uses the result. It keeps no result of a test with `declares(outside_effect)`.
- **The commands:** `giulia test` and `giulia run` get `--threads`. The answer of `evaluate` and of `update` gets the fields of sections 10 and 11.
- **The report of a fault** needs no special case for a test with tasks, because both runs have the same order. The limit in decision 8 then holds only for a test with `declares(outside_effect)`.
- **The documents** get the new parts in the anatomy. Decisions 59 to 63 become "built". Decisions 8 and 9 change.

## 16. Not in this plan

- **HTTP, web sockets and the connection with a password or a key.** [The plan of the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md) decides if the converter takes the code of a Julia package or a C library takes its place.
- **The change of the tests of the editor.** It is a separate plan in the repository of the editor.
- **A search with more than one thread.** Measure 6 shows if it is needed.
- **Other orders of the tasks in a test.** A run could take another order for each number that an agent gives, and so find faults of the order. The fixed order makes this possible later.
- **Windows and macOS.** Giulia runs on Linux with an x86-64 processor only.
- **`Threads.@threads`.** The editor does not use it.

## 17. Risks

- **A fault that needs two threads** stays hidden in the normal tests. Somebody must run `--threads` from time to time, such as before a release.
- **The order of a test changes with the program.** One more check in a function can move the place where a task gives way. A test with a hidden fault of the order can then fail after a change that has nothing to do with it. The failure comes
  again in each run, so an agent can find it.
- **The time of a file.** Files have the real time, and a test has its own clock. A test that compares the two gives a wrong result. It must set the time of the file itself, or use `declares(outside_effect)`.
- **An address as a number.** A test that prints or compares the address of a value can give another result in each run. Plan C makes `objectid` a counter, so most code never sees an address.
- **`declares(outside_effect)` in too many tests.** The store then keeps little. The answer counts these tests, so an agent sees the number grow.
- **A C library with threads of its own** loses them in the backup. [The tools of an agent](../done/the-tools-of-an-agent-are-functions.md) already names this limit.
- **A stop in the middle of a change.** Code without `disable_sigint` can leave its data half changed. The stop undoes nothing. An agent has the backup, and a person who uses the editor does not.
- **Faults of threads in the run process** come rarely and are hard to find. The second part of the proof looks for them with many more searches than a real program has.

## 18. The probe of step 1

**Done on 2026-12-19.** [task-system.c](../../probe/task-system.c) has the tasks of the run process in C, without the compiler. Measures 1 to 4 hold.
The probe has four parts, and each is a word of its command line:

| Part | What it does |
|---|---|
| `costs` | the nine costs of [task-costs.jl](../../probe/task-costs.jl), with 4 threads |
| `stop` | 1,000 stops of 4 threads that compute: first where Linux puts the threads, then with each thread on a processor of its own |
| `order` | random programs run as tests, 10 times each; the example of section 9; 1,000 tests that sleep 10 s; a test that starts a program; a test whose tasks wait for each other; the cost of a check |
| `backup` | an instance with 150 MB, 8 threads and 20 tasks in each state of section 10 fails a request, and its backup continues the tasks |

**What the probe has:**

- **A task** has a stack of 4 MB of addresses, with a closed page behind its end. It gets the stack when it runs for the first time: the stack of the last task that ended on its
  thread, or one from a pool.
- **A switch of tasks** saves six registers, the stack pointer and the address where the task continues, in about 20 instructions of the machine. The shadow stack of the
  processor does not allow such a switch, so the probe is compiled with `-fcf-protection=none`.
- **A check** reads one word. A thread inside a C function, or in a wait of Linux, counts as stopped. When it comes back while a stop lasts, it waits and changes nothing.
- **The list of waits** is one list of `epoll`. The time of the next timer is the limit of `epoll_pwait2`, `pidfd_open` gives the end of a program, and `inotify` gives the change of a
  file. One thread waits in the list, and the other threads without a task sleep.
- **A test** runs on one thread. Its tasks stand in a line, a turn ends after 10,000 checks, and the clock of the test jumps to the next timer when all tasks wait.
  The system has such turns only for the tasks of `@spawn` ([section 21](#three-changes-of-the-approved-plan)).
- **The backup** works as in the run process of today: a `fork` before the request, and a pipe that says how the request ended. The copy then makes a new list of waits, gives an
  exception to each task in a C function and to each task that waits for a program, and starts new threads.

### The measures

The processors were those of one group of cores (9 to 12, 14 and 15), and no other work ran on them. A cost is the median of 9 rounds, and the table gives the range of
3 runs. The column "Julia" is [task-costs.jl](../../probe/task-costs.jl) on the same processors, 3 runs.

| | Measure | Limit | Probe | Julia |
|---|---|---|---|---|
| 1 | start of a task and the wait for it, on the same thread | 0.48 µs | 0.07 to 0.11 µs | 0.43 to 0.47 µs |
| 1 | the same for a task of `@spawn`; for a task on a given other thread | 1.5 µs | 0.48 to 0.54 µs; 0.38 to 0.40 µs | 0.71 to 0.74 µs |
| 2 | a value to another task of the same thread and back | 1.4 µs | 0.05 to 0.07 µs | 1.28 to 1.38 µs |
| 2 | a free lock | 12 ns | 9 to 10 ns | 11 to 12 ns |
| 2 | a program that does nothing | 0.19 ms | 0.16 to 0.17 ms | 0.17 to 0.19 ms |
| 3 | the stop of all threads, 4 threads that compute, each on a processor of its own; median and most of 1,000 stops, 3 runs | 1 ms | 1.2 µs; 1.7 to 302 µs | |
| 4 | from the failure of a request to the moment when 20 tasks continue in the backup, 150 MB; median and most of 100 runs | 20 ms | 0.35 ms; 4.2 ms | |
| 7 | 1,000 tests that each call `sleep(10)` | 1 s | 0.1 ms | |

**A program that does nothing** costs about the same in all three ways: 0.16 to 0.17 ms in the probe, 0.17 to 0.19 ms in Julia, and 0.15 to 0.16 ms with only `posix_spawn` and
`waitpid`. Linux starts the program, and this is nearly all of the time. While other work ran on the machine, the probe gave 0.17 to 0.20 ms.

**Other costs, which have no limit:**

| Work | Probe | Julia |
|---|---|---|
| start 10,000 tasks, then wait for all, for each task | 0.39 to 0.43 µs; 0.11 µs with one thread | 0.15 to 0.16 µs |
| put a value into a channel with room and take it | 11 to 12 ns | 36 to 37 ns |
| `sleep(0.001)` | 1.06 to 1.07 ms | 2.09 to 2.36 ms |
| run a program and read its text | 0.73 to 0.76 ms | 0.76 to 0.80 ms |
| the copy before a request: the stop of 8 threads, and `fork` of 150 MB; median of 100 runs | 1 µs, and 2.6 ms | |

### The fixed order of a test

1,000 random programs ran 10 times each, the last 5 times while 32 threads of other work took the processors of the job. Each program has 2 to 6 tasks with random steps: calls,
loops, two locks, two channels, timers, yields, tasks that a task starts and waits for, and reads of the clock.

- **No run differed** from the first run of its program, in the result, the order of the tasks, the clock and the list of the tasks that wait.
- **454 programs ended with `done`, and 546 with `stopped`,** because all their tasks waited for each other. The answer lists each task with what it waits for, for example
  "task 1 waits for a task; task 2 waits for a channel; task 3 waits for a lock".
- **4,307 turns ended after 10,000 checks,** and the clock jumped 8,474 times. The clocks of the tests counted 43,893 s, in 3.1 s of real time.
- **The example of section 9** ends with `done` after 0.2 s of its clock, in 0.001 ms of real time.
- **A test that starts a program** fails with `{"use": "starts the program /usr/bin/true", "function": "test_program()"}`. With the permission of the test, it runs and the program ends with 0.

### The backup

100 runs, each with 20 tasks in 11 states. Each of the 2,000 tasks had the outcome of its row in section 10:

| In the backup, a task that | does this | Right |
|---|---|---|
| computed, and was at a check | continues after its check | 300 of 300 |
| held a lock and waited for a timer | the timer ends at the same time, at most 0.32 ms late | 100 of 100 |
| waited for a lock, a channel or another task | waits again, and gets the lock, the value or the result | 500 of 500 |
| waited for a timer | the timer ends at the same time; a task that only sleeps woke at most 0.10 ms late | 300 of 300 |
| waited for data of a pipe, or for the change of a file | waits again, and gets the data or the change that came after the failure | 400 of 400 |
| was inside a C function (`read`) | gets an exception from this call | 200 of 200 |
| waited for the end of a program that it started | gets an exception | 200 of 200 |

A wait for a lock, a channel or a task needs nothing in the backup, because its list is in the memory of the copy.

### What the probe found

1. **Linux can put two threads of the process on one processor.** A run with a record of the processors showed that Linux started the four threads that compute and the thread that
   stops them on one processor, though the job had five, and moved them only slowly. A stop then waited up to 3 ms for a thread that Linux did not run, and 194 of 1,000 stops took
   longer than 1 ms. With each thread on a processor of its own, a stop takes 1.2 µs in the median. So a stop takes as long as Linux waits before it runs the last thread. Julia
   does not fix its threads on processors either.
2. **A check in a test costs 1.3 ns.** In a test, the word is set during the whole run, and each check calls the run process, which counts it. A call of a small function then
   takes 2.30 ns in a test and 1.02 ns outside of one. A check that counts down a word of the thread costs 1.17 ns in a test and 1.02 ns outside of one. Proposal 1 is about this.
3. **A task gets its stack when it runs for the first time.** When a task got its stack when it was made, the start of 10,000 tasks took 0.41 µs for each task with one thread, because
   each task used a stack that was not in the cache. With the stack at the first run, the tasks use the stack of the task before, and it takes 0.11 µs. Section 5 already says this.
4. **One lock for all lines of tasks costs with more threads.** The probe has one lock for the line of each thread, the list of the timers and the waits for a lock or a channel.
   With 4 threads on free processors, the start of 10,000 tasks takes 0.39 to 0.43 µs for each task, against 0.11 µs with one thread and 0.15 µs in Julia. While other work ran on
   the machine, it took up to 0.81 µs, and a task on a given other thread up to 1.4 µs. Step 5 decides the lines of the threads; Julia has one line for each thread.
5. **The copy shares the list of waits with the instance.** A list of `epoll` stays one list after `fork`, so the instance can change the list of the backup. The backup makes a new list
   from the wait that each task notes. The thread of the list can hold events at the time of the copy. They are not lost: data stays in a pipe until a read, and the end of a program and
   the change of a file also stay until a read.
6. **`sleep(0.001)` takes 1.06 ms,** and 2.06 ms in Julia, because libuv counts the time of a timer in whole milliseconds.

### Proposals for the owner

1. **The check counts down a word of the thread,** in place of a read of one word of the process. **Accepted by the owner on 2026-12-20.** Outside of a test the word is large, and in a test it is 10,000 at the start of each
   turn. A stop writes 0 into the word of each thread that runs, again and again until the thread stops, because the thread can write over it once. This changes section 6 and
   decision 59, which say that a check reads one word. In 3 runs of 1,000 stops, the stop with this check took 3.3 µs in the median and 249 µs at most; with a check that
   reads one word, 1.2 µs and 302 µs. Both are far below the limit of 1 ms. The cause of the 2 µs more was not looked for.

## 19. The checks: part 1 of step 2

The compiler places the checks of section 6, and the run process gets the word and the function that a check calls. No stop uses them yet: the stops come with the tasks,
the backup and the update. In this part, a check can only start a search, with a setting of the tests. The points below are proposals of the assistant, except where they
name the owner.

### The word and the call

The machine of the process gets two more entries: 25 is `checks_left`, the word, and 26 is `arrive_at_check(table)`, the function that a check calls when the word goes below 0.
The code reaches both through the entry of the slot 0, as it reaches the room. A run has one thread, so the machine is that of the thread. When step 5 gives each thread a room
of its own, the thread gets its word in the same way. The old entries keep their places, so the code of the seed in git runs with the new run process.

**Rejected:** the word in a slot of its own. All threads share the table, so the word would be one of the process.

### The places

```julia
function add_numbers(count::Int)     # a check at the start, because the function calls `add_small`
    total = 0
    for number in 1:count            # a check after each block of 1,024 passes, when more passes follow
        total = add_small(total, number)
    end
    return total
end

function add_small(first::Int, second::Int)    # no check: the function calls no function
    return first + second
end
```

- **At the start of each function that calls a function of the program,** after its mark. This changes point 2 of section 6, where the owner said "at the start of each
  function". The assistant proposed it, and the owner accepted it on 2026-12-20 with the land. A function that calls none does a bounded number of steps between the checks of its
  loops, so it needs no check at its start. A call of the run process, of a C function or of the constructor of a struct does not count. A function in a cycle of calls calls a
  function, so each pass of a recursion checks. The rule reads only the text of the function, so a copy of a small function and the code for a traced run have the checks of the
  function. So the number of the checks depends only on the program and its inputs, and not on the copy limit or on the kind of the run. The code of a request follows the
  same rule.
- **In each loop.** A loop runs in blocks of 1,024 passes, and it checks after each block. A `for` loop knows its last pass, so it checks only when more passes follow. A
  `while` loop and a loop over the characters of a text count the passes that their block has left in a `phi` value at their head, so they need no
  variable. A loop over a text checks only when more characters follow. The passes of a block hold no call.
- **When the code takes memory.** The code calls `allocate` of the machine when the room is full, so the run process gets control there already, and the place needs no check
  of its own.

**Rejected:** a check at the start of each function. It was the second form that was built. Each copy of a small function in a loop then counted down the word in memory and
had a call on a rare path, so LLVM could not keep the sum in a register: a loop that adds the elements of an array with a call of a small function took 0.816 ns for each element
in place of 0.224 ns. The server in the language became slower too: the query `list main` took 3.6 ms in place of 1.3 ms, `compare` of two versions 15.2 ms in place of
7.4 ms, and the code file of a program of 10,000 functions had 1,407 kB in place of 782 kB. A function that calls no function can not make the time between two checks
long, so its check gives no place to stop that the checks of its caller and of its loops do not give.

**Rejected:** one count of the passes of all loops of a function, with a check after each 1,024 passes. It was the first form that was built. A loop then has a call on a rare path
in each pass, and LLVM can not use vector instructions in it or keep what it reads in a register. The sum of an array took 0.336 ns for each element in place of 0.024 ns, and a
`while` loop 0.803 ns for each pass in place of 0.104 ns. **Rejected:** a check in each pass of a loop without calls. Decision 59 says that it makes a sum of integers 10 times
slower.

### The check in LLVM

`@count_down(table)` reads the word with an atomic load, writes it less 1 with an atomic store, both `monotonic`, and calls `arrive_at_check` when the result is below 0. The
atomic forms keep LLVM from holding the word in a register through a loop, so a 0 from another thread or from a signal handler reaches the next check. The call has the
attribute `cold`, so LLVM puts it out of the way of the code that runs.

### The run process

`arrive_at_check` gives the word its large value again, 2^62, which a run does not count down in a hundred years. With the setting `GIULIA_SEARCH_EACH_CHECKS=n`, it starts a search
at each n-th check, or after as many checks as values were alive after the last search when this is more, as `GIULIA_SEARCH_EACH` does with values. A traced run has no search, so
there `arrive_at_check` only gives the word its large value again.

The test of the checks and the random comparison `memory` set it to 1. They show that a search at a check finds each value that lives: a value that the code holds in a register at
a check must be on the stack or in a register that the search reads. The tests do not set it for each run, as the first design said. With 100, 8 of 37 test files failed: a
deep recursion reached its time limit before its stack was full, because each search reads the whole stack, and the server in the language compiled too slowly for the limits
of the files.

### What part 1 does not do

The stop of a task, a thread in a C function, `finally` and Ctrl-C come with the tasks and the exceptions. The turns of 10,000 checks in a test come with `@spawn` in step 5. The time limit of a run still
stops the thread with a signal at any instruction.

### Done when

1. A test of the text shows the check at the start of a function that calls a function, of its copy and of the code for a traced run, no check in a function that calls none,
   and the checks after the blocks of each kind of loop.
2. All tests pass, and the language program and the random programs of the language give the result of stock Julia with a search at each check.
3. This section has the time of a small call and of four loops, before and after the change.

### The result

- The test of the checks passes for the code, the code for a traced run and the copy limit 0.
- 36 of the 37 test files pass. SeedTest goes over its limit of 60 s in a run of all files on 6 processors: 61.2 s. `main` at 5891cab does the same on the same
  processors: 60.4 s. Alone, SeedTest takes 47 to 50 s on `main` and 51 s on the branch, because each clone compiles the whole server, and the checks give LLVM
  more text.
- The random comparisons give no difference: `memory` with a search at each check, 200 rounds and 24,000 calls; `language`, 200 rounds and 24,000 calls;
  `executables`, 10 rounds and 1,200 calls; `proof`, 10 rounds and 1,000 edits, with no crash.
- `main` got the values of step 2 of plan A and the selection at run time of plan B while this part was built. The merge put the two entries of the checks
  after theirs, at 25 and 26, and gave the new loop over the characters of a text its blocks and its check. The test of the checks has such a loop.
- The seed in git has the checks. A clone of the branch gets ready in round 2, and its `write-seed` gives the same bytes. The code of the seed has 1,345,531 bytes
  in place of 1,033,083.

### The measures

The time of a function of the language in the run process, the least of 7 runs, on 2 processors (11 and 12) while the machine had a load of about 8 of 32. Both checkouts ran
in the same job, one after the other. The counts come from the argument, so that LLVM can not compute a loop before the run. The code before is that of `main` at 5891cab.

| Function | Before | After |
|---|---|---|
| a small call: `add_fibonacci(35)`, 29.9 million calls | 0.583 ns for each call | 0.655 ns |
| `for` over 300 million numbers that mixes them | 0.129 ns for each pass | 0.129 ns |
| `for` over an array of 1,000 numbers, 300,000 times, that adds them | 0.023 ns for each element | 0.023 ns |
| the same loop, with a call of a small function that adds | 0.227 ns for each element | 0.418 ns |
| `while` over 300 million numbers that mixes them | 0.104 ns for each pass | 0.217 ns |

The `while` loop has two ways out after the change: its condition and the end of a block. LLVM unrolled the loop eight times before, and does not unroll it now. A probe in C
with clang gave the same three numbers: 0.102 ns without a check, 0.821 ns with a count in each pass, and 0.221 ns with blocks.

The loop over an array with a call costs more because the copy of the small function writes its mark in each pass. LLVM then can not show that the array stays the same, so
it reads the length of the array in each pass, before and after the change. After the change, each pass also takes the least of the length and the end of the block: 10
instructions for each pass in place of 7. Without the mark, LLVM reads the length once, and the least once for each block. A probe in C with clang compared three forms of the
loop over an array, in ns for each element:

| Form | With the mark in each pass | Without the mark |
|---|---|---|
| no check | 0.220 | 0.026 |
| the least of the length and the end of the block, as built | 0.295 | 0.026 |
| a count of the passes that the block has left, as in a `while` loop | 0.226 | 0.203 |

**Rejected:** the count of the passes left for a loop over an array. It costs almost nothing in a loop with a call, but a loop with two ways out loses the vector instructions,
so a loop without calls becomes 8 times slower. The form as built has the same 10 instructions in C and in the language, so the text for LLVM does not explain the difference between
0.295 ns and 0.418 ns. The probe did not find its cause.

**The server in Julia.** `test/run-measures.jl` ran for both checkouts in one job, on 4 processors (9 to 12) while the machine had a load of 5 to 7 of 32. Each number
stays in its limit, and most stay near their old value. The numbers that moved:

| Measure | Before | After |
|---|---|---|
| the code file of a program of 10,000 small functions | 782 kB | 1,250 kB |
| `list main`, 10,000 functions | 1.2 ms | 1.4 ms |
| `compare main other`, 10,000 functions | 8.2 ms | 8.9 ms |

Each small function that calls a function gets about 47 bytes: the check, and its call on the rare path. With a check at the start of each function, the code file had 1,407 kB.

**The checks reach the run process.** A loop of 2,000,000 passes without calls ran with `GIULIA_SEARCH_EACH_CHECKS=1`. `strace` counted 1,956 opens of `/proc/self/pagemap`,
one for each search: the check at the start, 1,953 checks after the blocks of the loop, and 2 checks in the functions that write the result. Without the setting, it
counted none. The count stayed the same with the rule that a function that calls no function has no check at its start.

## 20. The tasks on one thread: part 2 of step 2

**Status: the owner approved the design on 2026-12-23,** with its six parts. The points below are proposals of the assistant inside of it, except where they name the owner.

Part 2 gives a program tasks that share one thread. One task runs until it waits or ends, and then the next one runs:

```julia
function add_in_tasks(numbers::Vector{Int})
    total = 0
    tasks = Task[]
    for number in numbers
        push!(tasks, @async begin
            yield()                          # the other tasks run now
            total = total + number           # no lock: one task never stops another one here
        end)
    end
    for task in tasks
        wait(task)
    end
    return total
end
```

### The order is the one of Julia

The tasks that can run stand in one line. `@async`, `schedule` and `yield` put a task at the end of the line, and a wait takes the first one. Stock Julia with one thread does the same: a program with
tasks, a lock, a channel and a stop gave one order in 200 runs. So a test compares the exact order with stock Julia, and not only the result. Only timers can change the order from run to run.

### What is in the language, and what is in the library

| Where | What |
|---|---|
| the language: types | `Task`, `Base.Condition`, `InterruptException`, `TaskFailedException` |
| the language: functions | `@async`, `Task(f)`, `current_task`, `schedule`, `yield`, `wait`, `notify`, `fetch`, `sleep`, `time`, `time_ns`, `disable_sigint`; and since part 2.5 `errormonitor`, `Base.isempty`, `Base._wait2` |
| the library | `istaskdone`, `istaskfailed`, `ReentrantLock`, `lock`, `unlock`, `trylock`, `islocked`, `Threads.Condition`, `Base.Event`, `Channel`, `put!`, `take!`, `isready`, `isopen`, `close`, `bind`, `Timer`, `timedwait` |

- **`Base.Condition` is a list of tasks that wait.** `wait(condition)` adds the task to it, and `notify(condition, value)` wakes one of them or all. A lock, a channel, an event and a timer are ordinary code of
  the library on this one type:

  ```julia
  function lock(owned::ReentrantLock)
      while owned.owner !== nothing && owned.owner !== current_task()
          wait(owned.is_free)                    # a `Base.Condition`
      end
      owned.owner = current_task()
      owned.count = owned.count + 1
  end
  ```

- **Why the list is in the run process:** a stop takes a task out of the list in which it waits. With a list in the library, `unlock` can wake a task that a stop already took, and then no other task gets the lock.
- **Why the name has `Base.`:** the editor has a struct `Condition` of its own. The parser reads `Base.Condition` as one name, as it reads `GC.gc`.
- **The program can write `wait`, `fetch` and `notify` for its own structs,** as `Base.wait(event::Event)`. The editor has two such methods, and the library uses it for the channel and the event.
- **`task.state`, `task.result` and `task.exception`** are the fields that a program can read, with the values of Julia. `istaskdone` and `istaskfailed` read them.

### `@async`

- **`@async value` is `schedule(Task(() -> value))`,** with the rules of a closure: it shares the variables around it, and a block gives a value only with `return`, as in Julia. The printed form is `@async f(x)`, or
  `@async begin` … `end` for each other body. A `$` in it, which copies a value in Julia, is an error with a message. The editor has none.
- **A new task gets** the scoped values of the task that made it (section 5), no handler, no measure and no declared exceptions. It also gets the declaration that is active, so a C function in the task still
  breaks the `no_outside_effect` of the method that started it.
- **`fetch(task)` has the type `Any`,** as in Julia. `fetch(task)::Int` makes it exact.

### The run process

A new file `runtime/Task.c` has the line, the switch and the stacks.

- **The record of a task** holds its place in the code (six registers, the stack pointer and the address), its stack, and the words of the machine that belong to it: the handler, the scoped values, the active
  declarations, the records of the measures, and the record of the declared exceptions. A switch saves these words in the record and takes those of the next task.
- **The words that only C reads** are in the record, and C reaches them through one pointer: the end of the stack and the code that started the task. So the walk of the calls and the search need no copy. While
  a switch lasts, a word says so, and the signal of [the profile](a-profile-names-the-functions-that-cost-time-and-memory.md) takes no sample then.
- **The stacks** are those of section 5: 4 MB of addresses, a closed page and the reserve of 128 KB. The first task keeps its 8 MB. A task gets its stack at its first run. Each search gives the pages of the free
  stacks back to the system.
- **A full stack** in a task is the `StackOverflowError` of this task.
- **The search** reads the stack of each task that it reaches. It reaches the task that runs, those in the line, those that sleep, and each task in a value that lives. A task that waits for a lock that nobody can
  reach goes away with its stack, without its `finally`, as in Julia. The pages that a stack points into do not move.
- **When the first task ends, the run ends.** The other tasks go away, as at the end of a program in Julia.
- **When all tasks wait and none sleeps,** the run ends with a fault: "each task waits for another one". Stock Julia hangs there. No `catch` takes it, as for the other limits of Giulia. The list of all tasks
  with their calls comes with step 3 (section 9).

### An exception in a task

- **`wait(task)` and `fetch(task)`** throw a `TaskFailedException` when an exception ended the task. Its field `task` gives the task, and `task.exception` the exception.
- **The reason of a run** that such an exception ends names the exception of the task and the calls that waited there, because these are what the reader looks for.
- **`errormonitor(task)`** writes one line with the reason to the standard error when the task fails. A failed task that nobody waits for and nobody monitors says nothing, as in Julia.

### The stop

- **`schedule(task, exception; error = true)`** ends the wait of a task with this exception. A task that did not start yet fails with it.
- **Ctrl-C** writes 0 into the word of the checks. At the next check, the first task gets the `InterruptException`. When another task computes at this moment, it goes to the end of the line, and the first task runs.
  This is the one case in which a task gives way at a check. The turns of 10,000 checks come with `@spawn` in step 5.
- **A second Ctrl-C** before the first one arrived ends the process, because a C function can hold the thread for ever.
- **`giulia run`** ends when the exception leaves the step, and between two steps at once.
- **During `finally` and inside `disable_sigint`** a stop waits until the end of the block (section 6). The machine counts these blocks for each task, and a handler takes the count back as it takes the
  scoped values back.

### The time

- **`sleep(seconds)`** puts the task into a list in the order of the time. When no task can run, the thread sleeps until the first time in the list. `epoll_wait` replaces this sleep in step 4.
- **The time limit of a run** counts processor time, and a `sleep` uses none. So the time in which all tasks sleep counts too. A test that sleeps longer than its limit fails until step 3 gives it a clock that
  jumps. An executable has no limit.
- **`sleep`, `time` and `time_ns` are an effect outside** until step 3, because their result depends on the machine. So a test that uses them needs `declares(outside_effect)` for now.
- **`now()`** needs the struct `DateTime`. It comes with step 3, which gives the clock its rules.

### The facts of a method

| The method | `reads_only` | `no_outside_effect` | `same_result` | `ends` | `throws_nothing` |
|---|---|---|---|---|---|
| starts a task | no | as the body of the task | no | as the rest of the method | as the rest of the method |
| waits: `wait`, `fetch`, `yield`, `sleep` | no | as the rest, and `sleep` a no | no | unknown | unknown |

Another task can change each object while a task waits. A test sees an effect outside of a task that it only starts, because the start already counts the body.

**As built in part 2.2:**

- **`ends` of a method that starts a task** is a plain yes when only the task calls the method again: the start is no call that waits. A `notify`, a `schedule` and a start change the memory of the run, so they
  are a no for `reads_only`, and their result depends on the line, so they are a no for `same_result`.
- **The effect of a task counts where the program makes it:** at `@async` and at `Task(f)`. A `schedule(task)` counts nothing. `Task(f)` with the name of a function, or with a value whose function only the run knows,
  is code that the compiler does not know, so `no_outside_effect` is unknown there.
- **No `writes` can have a wait or a start,** because no `writes` can have the memory of the run. A `requires` and a `provides` can not wait or start a task.
- **At the safety level 2** the run checks each function of the tasks against the declarations that are active, as it does for `objectid` and `GC.gc`. A broken declaration ends the run, also in a task.

### A function that passes on what a block gives

This is a gap of today, and most uses of a lock need it:

```julia
function lock(action::Function, owned::ReentrantLock)
    lock(owned)
    try
        return action()                  # today the run ends here when `action` gives no value
    finally
        unlock(owned)
    end
end

lock(owned) do
    push!(values, 1)                     # gives no value, and nobody uses one
end
```

A test on 2026-12-23 showed this: the run ends with "the called function gives no value, and the place of its call needs one". The same occurs for a function around a `with`. The editor calls `lock` in about
190 places of its code, and about 60 of them stand behind `=` or `return`.

**The new rule:** a `return` of such a call is no use of its value. The method then gives no value either, and the check is at the place that uses the value of the method. A call as a statement uses none. So
`value = lock(owned) do … end` still ends the run when the block gives nothing, because Julia would give the value of the last statement there.

**As built:** each use of the value of a call with the result type `Any` has the check, and not only the calls of a method with such a `return`. The check is one comparison of an address. To know which
methods can pass on a missing value, the compiler would need one more question, which waits for itself in a cycle of calls. A `provides` that names the result is a use of it. The report of a failed test
shows `no value` for the result of such a call.

### Reports, instances and executables

- **The report of a failed test** runs the test in two programs side by side. Each of the two runs has its own line of tasks, and each task has its own list of open calls.
- **An instance:** a request whose tasks did not all end fails, and its answer names this reason. Background tasks come with step 6. Without this rule, a variable could keep a task that never ends.
- **An executable** has the same tasks as a test.

### The parts of part 2

The number of the parts is fixed. Each one ends with its tests green, the documents up to date, and one commit or more.

- [x] **Part 2.1: a function passes on that a block gave no value.** **Done on 2026-12-23.** *Done when* wrappers of a call and of a `with`, in a chain and in a cycle of calls, give what stock Julia gives, and a use of the missing value
  ends the run.
- [x] **Part 2.2: the tasks.** **Done on 2026-12-23** ([below](#facts-of-part-22)). The types, `@async`, the line, the switch, the stacks, the search, `schedule`, `wait`, `notify`, `fetch`, `yield`, and the exceptions of a task. *Done when* the order of random
  programs is that of stock Julia, also with a search at each check, and a task that nobody reaches gives its stack back.
- [x] **Part 2.3: the stop.** **Done on 2026-12-23** ([below](#facts-of-part-23)). *Done when* a loop without calls stops at Ctrl-C with an `InterruptException` that a `catch` takes, and each rule of "The stop" has a test.
- [x] **Part 2.4: the time.** **Done on 2026-12-23** ([below](#facts-of-part-24)). `sleep`, `time`, `time_ns`, and the limit of a run that sleeps. *Done when* each one has a test against stock Julia that does not depend on the load of the machine.
- [x] **Part 2.5: the library.** **Done on 2026-12-23** ([below](#facts-of-part-25)). The locks, the conditions, the events, the timers and the channels. *Done when* each function gives the result, the exception and the order of stock Julia.
- [x] **Part 2.6: the reports, the comparison and the measures.** **Done on 2026-12-23** ([below](#facts-of-part-26)). The report of a failed test with tasks, the rule for an instance, the comparison `tasks`, and measures 1 and 2 of section 14. *Done when* 1,000
  random programs with tasks, locks, channels and stops have the result and the order of stock Julia, and this section has the numbers.

#### Facts of part 2.2

- **The order:** 87 written calls and 3,000 random programs with up to 14 tasks have the order, the results and the exceptions of stock Julia, also without copies of small functions, at the safety level 2, and with a
  search at each check. The programs use `@async`, `Task`, `schedule` with a value and with an exception, `yield`, `wait`, `fetch`, `notify` with each keyword, scoped values and `finally`.
- **A task that nobody can wake** gives its stack back at the next search. 200 such tasks leave the process as large as before.
- **The list of the values that the stacks name grows.** Its first form took 4 GB of addresses at the start, and an executable with a limit of 1 GB on its addresses could not start.
- **The tests of the reader** compare the parser of Julia with 7,562 texts with a piece of the tasks, and with 15,000 random texts. Two rules came out of them: `@async x -1` has two values in Julia, and
  `f(@async for …)` is an error there.
- **Names:** `runtime/Task.c` and `compiler/Task.gl`. `tasks.md` is their document, and decision 169 has the reasons.
- **Three differences from the text above:**
  - A `wait` of the task that runs throws an `ErrorException` with the text of Julia. Julia throws a `ConcurrencyViolationError`, which the language does not have.
  - Stock Julia does not survive a full stack in a task, so this test runs without Julia.
  - `Base.@async value` is refused with the message of `@async`. The parser of Julia takes it.

#### Facts of part 2.3

- **The form:** the machine has the word `stop_delays`, and a handler has a ninth word for it. The function of the language is `disable_sigint(f)`, as in Julia. [tasks.md](../../documentation/package/runtime/tasks.md#the-stop-by-a-person)
  describes the stop.
- **A signal can be lost.** The check is three instructions, and a signal between the read and the write of the word has no effect. So a timer sends the signal again each millisecond until the stop arrived. The other
  way is a check of one instruction with a lock, which costs time at each check.
- **The first task in the line** keeps the value of its wait, and gets the exception at its next check. So a `notify` or a lock that woke it is not lost.
- **A task that computes gives way** only when the first task can take the stop. While the first task is in a `disable_sigint`, the other tasks compute as before.
- **The tests:** 19 programs with a stop at a fixed place, which the program makes with `raise`, at each safety level and with a search at each check. 40 real signals to an executable in a loop and in a recursion. The
  ends of an executable and of `giulia run`. Stock Julia is no reference here, because it takes the signal at another place in each run.
- **`giulia run`** ends with the signal `SIGINT`, so a shell knows why.

#### Facts of part 2.4

- **The names** are functions of the language beside those of the tasks: `sleep`, `time` and `time_ns`. The machine has three entries for them. A program can still have a variable `time`, as it can have a variable `length`. The
  editor names a variable or an argument so in about 220 lines.
- **A sleep has no whole milliseconds.** Julia rounds up to a millisecond and adds one. So the order of two sleeps that differ by less than 1 ms can differ from the one of Julia.
- **The numbers that throw** have the exception and the text of Julia, also for a `Float32` and for `NaN`.
- **The reason of a broken `no_outside_effect`** now says ``its run called the function `getppid` ``, and no longer "the C function", because `sleep` and `time` break it too.
- **A test with `declares(outside_effect)` keeps its result today,** also when it calls a C function. The rule that it runs each time ([section 9](#a-test-that-needs-the-outside)) comes with step 3, for all of these tests.
- **The tests:** 7 programs give what stock Julia gives, also at the safety level 2 and with a search at each check. Two tasks whose order a test compares have times that lie 60 ms apart. A run whose tasks
  sleep for an hour ends at its limit of 0.3 s. 20 real signals end a sleep in an executable.

#### Facts of part 2.5

- **The group `library/task.gl`** has the locks, the condition with a lock, the event, the timers and `timedwait`. [library.md](../../documentation/package/library/library.md#the-tasks) describes it.
- **Three functions went into the language,** as proposals of the assistant. The table above has them:
  - `Base.isempty(condition)` says whether a task still waits. An `unlock` must know it to do what Julia does. A count of the waiting tasks in the library gave another order than Julia in 1 of 1,000 random programs, and a
    condition for each waiting task in 215 of 20,000.
  - `Base._wait2(task, waiter)` lets a task start at the end of another one. `bind` of a channel needs it.
  - `errormonitor` moved from the library to the language, because the library can not write the text of an exception yet. It counts as an effect outside of the program.
- **Two names differ from Julia:** `LockedCondition` for `Threads.Condition`, and `Event` for `Base.Event`, because a definition has no module.
- **A struct can now have the name of a function or of a type of Julia, also when it has methods inside.** `ReentrantLock`, `Event` and `Timer` need this. Before, only a struct without own methods could.
- **The comparison:** random programs with up to 12 tasks, two locks, two conditions and two events. The library in stock Julia had 0 differences from Julia in 40,000 programs, and in Giulia 0 in 3,000. The tests run
  650 programs in Giulia: at the default settings, without copies of small functions, at the safety level 2, and with a search at each check. 14 programs with timers give what Julia gives.
- **The channel holds values of each type,** because part 2 of the type parameters is not on `main` yet ([below](#how-a-channel-gets-the-type-of-its-values)). `Channel{T}` replaces it later. It is code of its own
  group `library/channel.gl`, on three `Base.Condition`s and without a lock. In stock Julia, 40,000 random programs with four channels gave the log of the channel of Julia, and so did 23,000 in Giulia.
- **Not in the library:** the keyword `first` of `wait(condition)`, `trylock(action, owned)`, `lock` of a timer or of a channel, `Channel(f)`, `for value in channel`, `isfull`, and `push!`, `popfirst!` and `empty!` of a channel.
  The editor has one loop over a channel and one read of its number of values (`Base.n_avail`), both in the web backend, and uses none of the others.

#### Facts of part 2.6

- **An instance:** a request fails when one of its tasks can still run or wait. The reason is `2 tasks of the request did not end`. The changes of the variables go away, as for each failed request. A task that nobody started stays a
  value, and a task that the request before made and that ended keeps its state.
- **The report of a failed test** has a list of open calls for each task, as designed. Three rules came with the work, as proposals of the assistant:
  - The two runs also compare the memory where a changed call gives way to another task. Without this rule, the report could not name a call whose wrong value another task takes while the call waits.
  - The tasks that can run, the values that they get, and the object that a call waits for are a part of this comparison.
  - A task that a changed function makes starts with the normal code, as the test does.
- **A limit that stays:** the comparison knows no difference between two times of a `sleep`.
- **An exception in a traced run** that a `catch` takes now also takes the calls that it leaves out of the list. So one of the limits of the report is smaller. The rest stays part 5 of step 3 of the plan of the memory.
- **The comparison `tasks`:** 1,000 random programs with 8,000 calls had 0 differences from stock Julia. The programs have up to 60 tasks, with locks, conditions, events, channels, scoped values, `disable_sigint`, `try` and
  `finally`, and one task gives an exception to another one. Of 480 random edits of other programs, 253 changed the result of a test, and each of the 253 reports named the changed
  function.
- **One difference from stock Julia came out of it:** `task.result` and `task.exception` of a task that did not end. In stock Julia they show a value on its way to the wait of the task. Here they are `nothing` until the end.
  [language.md](../../documentation/package/compiler/language.md) says so.
- **The measures** on 2026-12-23, with the plain memory settings at the safety level 1, on a machine with other work. "A program that does nothing" of measure 2 comes with step 4.

| Measure | One operation | Giulia | Stock Julia | Limit |
| --- | --- | --- | --- | --- |
| 1 | start a task and wait for it | 153 ns | 600 ns | 480 ns |
| 2 | a value to another task and back, by a channel without room | 310 ns | 1,417 ns | 1,400 ns |
| 2 | the same by a channel with room for one value | 110 ns | 528 ns | |
| 2 | the same by two conditions | 91 ns | 534 ns | |
| 2 | a free lock and its `unlock` | 4.3 ns | 11.8 ns | 12 ns |
| 2 | `lock(owned) do … end` | 11 ns | 24 ns | |
| 2 | `yield` to another task and back | 82 ns | 473 ns | |

Facts of the merge with `main` 98a46cec, on 2026-12-23

- **The new forms of `main` work in a task without a change of the compiler:** a text with values, `Vector{Task}(undef, count)`, `end` in an index, a loop with a step, and two kinds of numbers. A test compares them
  with stock Julia.
- **An address 0 has two meanings in the report of a failed test.** `#undef` is an element that the program did not write, as in Julia. `no value` is the result of a function that gave none. The first one always
  lies inside of a value, and the second one is always the whole value, so the place says which one it is.
- **A second value in the line of an `@async` is an error in each place.** The parser found it only at the end of a statement. In `if @async f(x) g(x)`, it read `g(x)` as the block of the `if`, and Julia gives both
  values to the macro. The comparison `reader` found it.
- **Three faults of `main` that the comparisons found are repaired here:** the report of a failed test crashed when only one of two runs wrote a text into an array; a keyword behind a `.`, as in `Base.module` or
  `range.end`, counted as the start or the end of a block in a function that the reader refuses; and the tests could not print an exception below `Signed` in stock Julia.

Facts of the merge with the fields of a value of an open type and the tuples with names, on 2026-12-23

- **A field of a task that only the run knows,** such as `value.state` with `value::Any`, uses the search of the run for a field by its name. The search knows `state`, `result` and `exception`, and the fields that
  only Julia has. The other fields of the run process have no name there, so a use of them throws a `FieldError`, as in Julia.
- **A write into a field of such a task ends the run,** as the compiler refuses it for a known task.
- **The result of a task whose function gave no value** has the same check here as `task.result`: each use of it ends the run, and a `return` passes it on.

Facts of the merge with `giulia profile`, 2026-12-23:

- A sample that comes while `is_switching` is true returns before it changes the start time in `runtime/Samples.c`. The next sample then gets the time of this one, so the shares stay right.
- `entry_stack` is one word of the process, and a switch keeps it for each task. So the entries in `runtime/Samples.c` need no change. When the function of a task ended, the word points at the base of the stack of
  the task, where no walk finds code. Without this, a sample could read the calls of a function that ended.
- The list of a sample in a task ends at the function of the task, because the machine calls this function. The time of the start and of the end of a task has no list, so it counts as `unknown`.
- `sleep_in_run` sets the timer of the limit again, but not the limit of the run. The other function starts the samples, so a sleep would start them a second time.
- The description of a task has the places of `state`, `result` and `exception`, and says that a print shows the first one. A use such as `value.result`, where only the run knows that `value` is a task, reads them there.
- `test/ProfileTest.jl` has a program with switches, a sleep and a task that fails, and checks the list of the calls after each of its instructions. `StepSamples.c` keeps the calls of each task apart.

Facts of the merge with the memory of C (`c-memory` 146768eb) and the facts about memory, 2026-12-23. The answers of the facts are a proposal of the assistant:

| The method | `makes_nothing` | `keeps_nothing` | `fresh_result` |
|---|---|---|---|
| `Task(f)` | no | as the rest, and the task holds what `f` holds | the task is fresh |
| `@async f(job)` | no | no: a task keeps `job` | no: the line of the tasks holds the new task |
| `schedule(task, job)`, `notify(condition, job)` | as the rest | no: a task keeps `job`, and the line keeps the task | as the rest |
| waits | no | unknown | unknown |

- **A task is a second keeper beside C.** The line of the tasks that can run holds a task that no argument reaches. Without this keeper, a caller could take the memory of `job` back while a task still reads it. The
  step that keeps an object now names its keeper, `KEEPER_C` or `KEEPER_TASK`.
- **A wait counts as a step that makes values,** because the other tasks run in it, and the check at the safety level 2 counts all bytes that the run took.
- **The function of a task lies in a place of an open type,** so a closure there gets a box. The facts name the task first, because it is the first value that the method makes.
- The entries of the tasks in the machine are 119 to 132. The entries 133 to 135 are empty, and 136 is `print_parts`. The entries 137 and 138 are empty, and 139 is `parse_number`. The helpers of the tasks are 73 to
  84, and `FAULT_WAIT` is 33.

Facts of the merge with the structs that are functions and with the print, 2026-12-23. The rules are proposals of the assistant:

- **`Task(value)` also takes a struct with a method of its call,** such as `(step::Step)()`, as Julia does. The compiler accepts each type that can have such a method, and the run refuses a value without one.
- **One function says which functions of the language change the memory of the run:** `changes_run_memory` in `compiler/Summary.gl`. C, the clock and a print do not change it. A `sleep` and an `errormonitor` do, so a
  method with `declares(reads_only)` can not use them, and it can print.
- **A print gives no other task a turn.** Stock Julia gives a turn when it prints into a pipe or a terminal, and none when it prints into a file. So the comparison with stock Julia prints into a file.
- **The word of a test that can print is below 0** at the safety level 2. So each check before an effect asks whether the word is not 0.
- **A request of the tests gets its input from a file.** The write into a pipe failed when a command ended without a read of its input, and one test of the server was then red. One test keeps the pipe.

Facts of the merge with `parse` and `tryparse`, 2026-12-23:

- **A `parse` without a number in a task fails this task** with the `ArgumentError` or the `OverflowError` of Julia. `fetch` gives it in a `TaskFailedException`, and `TaskTest` checks the texts.
- **The run process keeps the message of the last `parse` that failed in one word,** `number_message` in `runtime/Machine.c`. This is right on one thread, because the exception copies the message at once. Step 5 needs
  one word for each thread.

Facts of the first land, 2026-12-23:

- **Two programs of `TaskLibraryTest` were red on GitHub, and the test was wrong.** Their order or their upper bound came from the clock. On a slow machine, stock Julia itself gives another order. Such a program now looks at
  the clock before each wait and tries again with longer pauses, and an upper bound holds for one of five tries. All programs with a clock gave one result in both languages with eight busy processes on two cores.
- **Two late timers had another order than in Julia.** When a program made two timers and computed past both times without a wait, their functions ran in the order in which the program made them. The task of a timer started to
  sleep at the first wait of the program. Now `Base._wait2(seconds, waiter)` puts this task into the list of the tasks that sleep when the program makes the timer. `time_late` in `TaskLibraryTest` compares it with stock Julia.
- **The form is a proposal of the assistant.** `Base._wait2` of Julia takes more than one kind of thing to wait for, so a time is one more kind. It needs no new name, no new entry of the machine and no new helper, because `sleep_task`
  takes the task that sleeps. Rejected: a sleep until a fixed time, because the tasks of the timers start one after the other, and each late one then wakes at once.
- **A task that fails drops the place of its last call first,** so a sample of a profile reads no old frame.

The checks of the whole part, on 2026-12-23, with the code of all branches before this one:

- All 65 test files pass. `TaskTest` needs 3.5 % of the budget of the test files, and `TaskLibraryTest` 1.1 %.
- The comparisons `questions`, `conditions`, `instances` and `programs` show no difference in 8, 8, 8 and 24 rounds. In `servers`, the seeds 71003 and 71005 differ, and they differ in the same way without the tasks.
- The exact measures against the state before the tasks (`instance-faults` a4136812). They are the records of the table of the measures:

| The number | Before | With the tasks | More |
| --- | --- | --- | --- |
| the size of `giulia` | 435,808 bytes | 476,504 bytes | 9.3 % |
| the file of a program that only gives a number | 172,123 bytes | 188,507 bytes | 9.5 % |
| the same with `--small` | 155,739 bytes | 168,027 bytes | 7.9 % |
| the start and the end of this file | 163,604 instructions | 168,707 instructions | 3.1 % |
| the compiler as a file | 1,872,737 bytes | 1,936,417 bytes | 3.4 % |
| the first build of the compiler | 117.9 billion instructions | 120.7 billion instructions | 2.4 % |
| a build without an edit | 976 million instructions | 1,001 million instructions | 2.6 % |
| the memory that a new instance has alone | 184 kB | 188 kB | 2.2 % |

- **`giulia` does not export the names of the functions of the tasks,** because the server calls none of them. This makes the file one page smaller, and a `ccall` of a program does not find such a function.
- **The start needs 5,103 more instructions,** because the run process uses 8 more functions of the C library, for a sleep, the timer and Ctrl-C, and the system finds each one at the start.

**Not in part 2:** `@spawn`, `Threads.Atomic` and the pools (step 5), the turns of 10,000 checks (step 5), the clock of a test (step 3), data, files and programs in the list of waits (step 4), and `task_local_storage`,
whose five uses in the editor become scoped values. The owner changed the last point on 2026-12-30: the library gets it ([section 24](#the-storage-of-a-task)).

### How a channel gets the type of its values

**The owner, on 2026-12-23: build the channels last.** `Channel{Int}(8)` needs the type parameters of plan B. Their text is on `main`, and the compiler does not take them yet. So the channels are the last piece of
part 2.5:

- **When part 2 of the type parameters is on `main` then,** the library gets `Channel{T}`.
- **Else** it gets a `Channel` for each value, which is `Channel{Any}` in Julia, and a program writes `take!(channel)::Int`. `Channel{T}` later replaces it. No program changes then, because `Channel(8)` stays
  right. Of the 14 places where the editor makes a channel, 8 make a `Channel{Any}`.

**What `Channel{T}` needs from [part 2 of the type parameters](a-call-selects-its-method-when-the-program-runs.md#the-parts-of-step-4):** a struct with a parameter and a field `Vector{T}`, a method of a type in
braces, `Channel{T}(size::Int) where {T}`, and a method whose result is the parameter, `take!(channel::Channel{T})::T where {T}`. That part has all three already, so its order does not change.

**Rejected:** the compiler knows `Channel{T}` itself, as it knows `Vector{T}`. Its code in the compiler goes away again when the type parameters come. **Rejected:** the channels wait for the type parameters.

### `@lock` and `@sync` come with the macros

**The owner, on 2026-12-23.** Both are macros in Julia, and [the plan of the macros](the-macros-are-a-program-of-their-own.md) gives them. The editor has 4 uses of `@lock` and none of `@sync`, and
`lock(owned) do … end` does the same work as `@lock`. One difference: a `return` in the `do` block leaves only the block. Until then, the reader refuses both with a message that names the other form.
**Rejected:** a rule for each one in the parser, the printer and the checker, which goes away again when the macros come.

## 21. The deterministic tests: step 3

**Status: the owner approved this design on 2026-12-23,** with its three changes of the plan and its six parts. The other points are proposals of the assistant inside of it. It builds [section 9](#9-a-test-is-deterministic) for tasks on one thread.

```julia
function test_save()
    folder = mktempdir()                         # an empty folder of this test, with the same name in each run
    path = joinpath(folder, "a.txt")
    task = @async begin
        sleep(10)                                # needs no real time: the clock of the test jumps
        write(path, read("person.json", String)) # `person.json` is an input of the result
    end
    wait(task)
    return filesize(path) == filesize("person.json")
end
```

Today this test can not be written: the language has no files, and `sleep` needs `declares(outside_effect)`. After step 3 it needs no statement, it does not wait for the 10 seconds, and the store keeps its
result until `person.json` has other bytes.

### Three changes of the approved plan

These three points differ from sections 4 and 9. **The owner approved them on 2026-12-23.**

**1. A task of `@async` gives way only when it waits, also in a test.** Section 9 says that a task goes to the end of the line after 10,000 checks. Section 20 then took the order of stock Julia with one thread, where only
a wait lets another task run. With turns, a test could show what no run of Julia can show:

```julia
for index in 1:20000                             # two tasks do this, and `compute_step` gives 1; Julia gives 40,000
    before = total
    total = before + compute_step(index)         # a turn that ends in this call loses the additions of the other task
end
```

Stock Julia with one thread gave 40,000 in 100 runs. With a `yield()` after each 10,000 calls of `compute_step`, which does what a turn does, it gave 29,999.

`@async` keeps a task on the thread of its maker, so in Julia this loop is right without a lock. The turns come with `@spawn` in step 5, for the tasks of `@spawn` only. There, Julia has no fixed order either.
*What it costs:* `while !istaskdone(task) end` without a wait ends at the time limit of the test. In Julia with one thread it never ends.

**2. `now()` and `Dates` are not in step 3.** The source of the editor names `Dates` in 80 places, and nearly all of them compute with dates or write them. Only `Dates.now`, with two uses, reads the clock. So `Dates` is a part of the library that stands
on `time()`, and it needs nothing else of this plan. It gets a plan of its own when the port needs it.

**3. Random numbers get only the forms that the editor uses:** `rand()`, `rand(n)`, `rand(1:6)`, `rand(values)`, the last two with a count, and `Random.seed!(number)`. The source of the editor has one use, a key from the system, which
is the outside. Its tests have 11 uses of `rand` and 3 of `randn`. `randn`, `Xoshiro` and `shuffle` wait until a program needs them.

### The word for an input is no new word

Section 9 left open how a function of the library says that it is an input. **The proposal: nobody says it.** The run process does the work itself, so it knows each input.

- **The language gets a few functions for files and random numbers,** each one an entry of the run process, as `sleep` and `time` are today. The library makes `open`, `read`, `readdir` and the others from them, as plain code. No
  function of the library calls C for a file.
- **The compiler already has a kind of step that fits:** `objectid` of a value that can change. It changes the memory of the run, gives another result each time, and is no effect outside. A read of the clock, a random number and
  a read of a file get the same facts:

| Step | `reads_only` | `no_outside_effect` | `same_result` | In a test |
|---|---|---|---|---|
| `time()`, `time_ns()`, `sleep`, and the new `rand()` | no | **yes**; the clock has a no today | no | the clock and the numbers of the test |
| a read of a file, a question about a path, a list of a folder | no | yes | no | an input |
| a write of a file | no | no, but one that a test can have | no | only in the temporary folder |
| a `ccall` without the pure declaration | no | no | no | needs `declares(outside_effect)`, as today |

- **A write has the value that a print has** ([decision 173](../../documentation/design/architecture-decisions.md#173-a-print-is-an-effect-of-a-method-and-not-of-a-test)): an effect of a method that a test can have, because the run process
  holds it. The compiler can not know the folder, so the run decides. `FACT_ONLY_PRINTS` gets a name that fits both.
- **A condition still can not read the clock or a file,** because it must only read.

**Rejected:** a constant beside a `ccall`, as `LIBC_open_is_input = true`. A program could then call a C function an input that nobody records, and the store would keep a wrong result.

### The clock

- **It starts at 2026-01-01 00:00:00 UTC,** each read moves it by 1 µs, and it jumps to the first time in the list of the tasks that sleep when no task can run. `sleep`, `Timer` and `time_ns` use the same clock.
- **The run process gets one word that says which clock it has.** `run-tests` and the traced run of a report set it for a test. `giulia run`, an instance and an executable have the real clock.
- **A test with `declares(outside_effect)`** has the real clock and writes to each folder. It runs each time, and the answer has `"outside_count"`, the number of these tests. Today the store keeps the result of such a test when it calls no C function.
- **When each task waits,** the answer lists the tasks, each one with the calls that wait. At most 20 tasks have their calls, and the others are a number.

### Files

| Part | Functions |
|---|---|
| whole files | `read(path, String)`, `read(path)`, `write(path, text)`, `write(path, bytes)`, `readlines`, `eachline` |
| parts of a file | `open(path, mode)` and `open(path, mode) do file`, `read`, `readline`, `readuntil`, `write`, `print`, `println`, `eof`, `seek`, `position`, `truncate`, `flush`, `close` |
| questions | `isfile`, `isdir`, `ispath`, `islink`, `filesize`, `mtime`, `stat`, `readdir`, `walkdir`, `realpath`, `pwd` |
| changes | `mkdir`, `mkpath`, `rm`, `cp`, `mv`, `touch`, `chmod`, `symlink` |
| temporary | `tempdir`, `tempname`, `mktempdir` |
| names of paths | `joinpath`, `dirname`, `basename`, `splitext`, `splitdir`, `splitpath`, `abspath`, `normpath`, `relpath`, `isabspath` |

- **An error is the exception of Julia,** `SystemError` or `IOError`, with its text.
- **A file has the type `IOStream`.** The supertype `IO` is also a part of step 4 of [the plan of the values](the-language-gets-the-values-of-julia.md). That step has started, so it adds `IO`, and
  this one only uses it. A file then needs one method that writes bytes, and `print(file, x)` and `show(file, x)` reach it.
- **A file that nobody closes stays open until the end of the run.** Julia closes it when the search for free memory finds it, and Giulia runs no code there.
- **`homedir()` and `ENV`** read environment variables, which are the outside. They come with step 4.

### Files as inputs of a test

- **The record of a test gets one more kind of name,** beside `selected f(M)` and `type Box`: a question about a path. The key of such a name is the answer. So a result holds when each function has its code and each question has its answer:

| Name in the record | Its key |
|---|---|
| `read person.json` | the hash of the bytes |
| `kind person.json` | none, a file, a folder or a link |
| `size person.json`, `time person.json` | the number |
| `list examples` | the hash of the names |
| `folder` | the folder of the agent, when the test asks for `pwd()` or `abspath` |

- **A test reads a copy.** The first read of a file takes all its bytes into memory, and the hash is that of this copy. So the record holds exactly what the test could see, also when another process writes the file at this moment.
- **The command sends the folder of the agent** with each request that can run a test. A relative path in a record belongs to the folder of the request that asks, so two agents with equal files share a result.
- **One request reads each file once,** also when 100 tests used it. Part 4 measures the hash first, because 100 files of 100 KB must take at most 20 ms.
- **`/proc`, `/sys`, `/dev`, a pipe and a socket** are the outside.

### The temporary folder

- **A test sees the folder `/tmp/giulia-test`,** and `mktempdir()` gives `/tmp/giulia-test/jl_1`, then `jl_2`. The real folder has another name in each run, and the run process puts it in the place of the first part of a path. So a test that
  compares or prints such a path has the same result each time, and 20 tests at the same time do not meet.
- **The time of a file there** comes from the clock of the test. So `mtime` gives the same number in each run.
- **The run process makes the folder at the first use** and deletes it after the test, also after a crash.
- **A write to another place ends the run,** at each safety level: ``the test `test_save()` has no effect outside of the program unless it declares `outside_effect`, and its run wrote the file /home/agent/a.txt``. A link that leaves the
  folder counts as another place.
- **A C function does not know the name `/tmp/giulia-test`.** A test that gives such a path to C has `declares(outside_effect)` for the C function already, and then its paths are the real ones.

**Rejected:** a folder with a random name, as in Julia. The name would be in texts of the test, and the result would then depend on the run. **Rejected:** a file system of its own for each test, from the kernel. It needs a right that
some systems do not give.

### The random numbers

- **They are those of Julia** for the same seed, and each task has its own numbers, which come from those of its maker. So a test compares them with stock Julia. The code is a copy from Julia, with its notice.
- **A test starts as after `Random.seed!(0)`.** Each other run starts with numbers from the system.

### The parts of step 3

Each part ends with green tests, the documents up to date and one commit. Each part can come to `main` alone.

- [x] **Part 1: the clock of a test.** The clock, the jump, the facts of `time`, `time_ns` and `sleep`, the rule that a test with `declares(outside_effect)` runs each time, and the list of the tasks that wait.
  *Done when* 1,000 tests that each call `sleep(10)` need at most 1 s in all.
- [x] **Part 2: files.** The functions of the language and the library. *Done when* each function above has a test that compares with stock Julia, also for the errors. A test with a file needs `declares(outside_effect)` until part 4.
  **Built on 2026-12-24:** the first half on the branch `files`, which is on `main`, and the second half on the branch `open-files`.
- [x] **Part 3: the temporary folder.** *Done when* a test that writes and reads there needs no statement, and a test that writes to another place ends with the reason above. **Built on 2026-12-24** on the branch `test-folder`, on top of the
  first half of part 2.
- [x] **Part 4: files as inputs.** The copy, the record, the folder of the agent, and the look at the files before a kept result counts. *Done when* the rows of [section 12](#12-the-cost-of-an-edit) come from the real server. **Built on 2026-12-24** on the
  branch `test-inputs`, on top of part 3.
- [x] **Part 5: the random numbers.** *Done when* 1,000 random calls give the numbers of stock Julia, also in tasks. **Built on 2026-12-23,** before part 2, which waits for `IO` and `write` of the plan of the values.
- [x] **Part 6: the proof.** 1,000 random programs with tasks, locks, channels, timers and files run 10 times each, half of them while other work takes all processors. Then measures 7 and 8 of [section 14](#14-the-proof-and-the-measures).
  **Done on 2026-12-24** on the branch `test-inputs`.

**What part 1 built (2026-12-23), with the decisions of the assistant:**

- **The clock is one number in the line of the tasks** ([Task.c](../../runtime/Task.c)), so `time()`, `time_ns()`, `sleep` and a timer of the library read one clock. A time that the clock can not reach stays a sleep, and the test
  ends at its limit, as before.
- **The request of `run-tests` has a second number for each test:** whether it declares `outside_effect`. The traced run of a report has this number for each of its two programs, and the profile has the word too, so a profile of a
  test shows what the test does. No new entry of the run process, no helper and no kind of question.
- **`tasks` and `more_tasks`** are in the answers of `test` and `explain`. The first entry is the task of the test. `giulia run`, an instance and an executable give only the reason.
- **A test that called C without the pure declaration had to declare the effect before,** and its result could stay when the C function was declared pure later. Such a test now runs each time.
- **Two older faults of `giulia explain` are repaired with it,** because the test of the clock found them. When a changed test reached a task for the first time, the server in the language ended with `the index 1 is outside`: it did not
  follow the description of the type of a closure to its code. When a changed test reached a call such as `+(Any, Int)` for the first time, both servers said `the run called a function that the test did not call before`: a call that
  selects its method had code only when both programs have it.
- **A small merge does not follow a function that is only a value to its methods.** The repair of `giulia explain` made `list_called_slots` follow the type of such a function, and the merge uses the same function. For `apply(total, 1)`, the
  merge then named only `total(Int)` as missing, and not `total` with each method. `SmallMergeTest` found it, and `list_reached_slots` in [MergeReport.gl](../../server/MergeReport.gl) now stops at a type.
- **The code of a test says that it declares the effect.** A test passed at the safety level 0 with its own clock, and then got `declares(outside_effect)`. Its machine code stayed equal, so the server showed the kept result and did not
  run it. The text of the code now has the line `; a test with the clocks of the system`, so the two forms have two keys. Rejected: a look at the declaration of each test before the store is asked, because it costs 5,000 instructions
  for each test of the program after each edit.
- **`outside_count` counts only the tests that ran,** because the store keeps no result of such a test. The count over all tests made an edit in a program with 1,000 other tests 6.5 % more expensive.
- **Measured:** 1,000 tests that each call `sleep(10)` need 0.83 s in all with the compile of their 1,042 functions, and 0.13 s when they run again, while 7 other jobs ran on the machine.

**How part 2 is built (started on 2026-12-24), with the decisions of the assistant:**

```julia
function mkdir(path::String; mode::Int = 511)::String        # a function of the library, in library/file.gl
    check_mode(mode)
    result = call_system(:mkdir, path, mode)                 # a function of the language
    if result < 0
        throw_file_error(string("mkdir(", quote_name(path), "; mode=", make_octal_text(mode), ")"), result)
    end
    return path
end
```

- **One function of the language and not a few: `call_system(:name, values...)`.** The first value is the written name of a function of Linux, such as `:open`, `:stat` or `:rename`, as `ccall` has the name of its C function. So the
  compiler knows the types of the other values. The result is a number, or the number of the error below 0, as the kernel gives it. The table of section "Files" is library code on it.
- **Why:** each path passes one place in the run process ([File.c](../../runtime/File.c)). Part 3 changes the path of the temporary folder there, and part 4 writes down the inputs there. It needs one entry of the run process, one helper
  and one name, and not seven. Step 4 can add names for processes and sockets. **Rejected:** a function of the language for each function of Linux, because each one costs a name, a check, its facts and its code.
- **It is no word of Julia.** A program can call it, but the functions of the library have the names of Julia. The tests give stock Julia a `call_system` of its own, so the library code runs there too.
- **A function that gives bytes writes them into an array of the program** and sets its count. When the array is too small, the call gives the number of bytes that it needs. So the run process makes no value.
- **The facts are those of a C function without the pure declaration:** an effect outside of the program, and another result each time. Part 4 makes the reads inputs, and it knows them by their names.
- **The names of a folder come in the order of their bytes,** also with `sort = false`, so that a result does not depend on the disk.
- **`walkdir` and `eachline` give an array.** Julia gives the values while the program goes on. The language has no loop over a value of an own type yet.
- **`read(path, String)`** takes the type as a value of the type `DataType`, because a method can not have `::Type{String}` yet. Another type throws an `ArgumentError`.
- **`tempdir()` is `/tmp`,** because `ENV` comes with step 4, and `mktempdir()` without a `do` deletes nothing at the end of the program. Part 3 changed `tempdir()`, and in a test nothing stays.
- **The order of the work.** First the names of paths, the questions, the changes, and the read and the write of a whole file, which need nothing else. Then `open`, `eof`, `seek` and the others, when `IO` and `write` of the plan of the
  values are on `main`.

**The first half of part 2 is built (2026-12-24):**

- **What a program can do:** ask about a path, change files and folders, copy and move them, read and write a whole file, list a folder and a tree of folders, make a temporary folder and a temporary name, and work with the names of paths.
- **What it can not do yet:** hold a file open (`open`, `eof`, `seek`, `readline` of a part). That is the second half. A test with a file still needs `declares(outside_effect)`, until parts 3 and 4.
- **Proof:** 600 rounds of the comparison `files`, each with 20 lists of 40 random calls, and 8 rounds of `library` with 680,000 calls. The last 400 rounds had no difference from stock Julia.
- **The random calls found two rare differences,** which [FileTest.jl](../../test/FileTest.jl) now tests each time. `tempname` made a folder and deleted it, so it failed in a folder without the right to write. It now makes ten letters from
  `/dev/urandom`, so the numbers of `rand()` do not change, as in Julia. And `mv` with `force` gave the error of the rename and not that of the copy, when its start went away with the old target, as in `mv("a/../b", "a"; force = true)`.
- **An older fault of `giulia explain`** is repaired with it, which the comparison `tasks` found in the night. A changed value led the new run to a function that no changed function calls, such as that of a new task. The request had no code
  for it, the run ended there, and both servers then failed at an empty list of calls.

**The second half of part 2 is built (2026-12-24), with the decisions of the assistant:**

```julia
open(path, "a") do file                                      # an `IOStream <: IO` of the library, in library/stream.gl
    println(file, "one ", 1)
end
```

- **It is only library code.** `:open`, `:pread`, `:pwrite`, `:ftruncate`, `:fstat` and `:close` were there, so the compiler, the run process and the seed did not change. A program and a test use the same code, and a file that a test opens only
  for reads is an input of the test.
- **What a program can do:** `open` with each mode and each keyword of Julia but `lock`, also for the time of a call, all reads and writes of the table of section "Files", and in addition `peek`, `skip`, `seekstart`, `seekend`, `mark`, `reset`, `unmark`, `ismarked`,
  `isopen`, `isreadable`, `iswritable` and `filesize`. The tests of the cells of the editor need `peek`, with methods of the program.
- **What it can not do yet:** `read(file, UInt8)` and `read(file, Char)`, because a method can not take `Type{T}` yet. `println(stderr, …)` and `stdin` come with step 4.
- **A write goes to the file at once** ([decision 212](../../documentation/design/architecture-decisions.md#212-a-write-to-an-open-file-goes-to-the-file-at-once)), because Giulia runs no code at the end of a run, and bytes in a value of the program
  would be lost. This is a proposal of the assistant.
- **A test can have 1,000 open files,** and the next `open` throws the `SystemError` with the number 24. This limit was there, and `StreamTest` now shows it.
- **Proof:** 3,000 rounds of 60 random actions on two files, in four ways: stock Julia, stock Julia with the code of the library, Giulia, and a test of Giulia. No round had a difference.
- **The random actions found four faults of stock Julia.** After a read, `truncate` to a size before the position leaves a wrong size of the buffer (`ios_trunc` subtracts without a check), so later reads give other bytes, and some end Julia with
  the signal 11. A `truncate` with a number below 0 throws and keeps the lock of the file. `readuntil(file, byte)` keeps a byte from 128 on (`jl_readuntil` compares a `char` with a `uint8_t`). And a file that is open only for writes gives bytes of its
  buffer to a read after a `skip` back. The comparison leaves out these four, and `StreamTest` has the first and the third with fixed values.
- **One difference stays:** after the end of a file, `readline`, `readuntil` and `peek` of Julia find no bytes that come later, up to an `eof` or a `seek`. In Giulia, each read asks the file again.
- **Measured** with `giulia profile`, for 300,000 lines of 21 bytes, against stock Julia: `readline` in a loop 16 ms (10 ms), `println` 53 ms (16 ms), `read(file, String)` 8 ms (1.2 ms).

**How part 3 is built, the design of the assistant (2026-12-24):**

```julia
function test_save()                                         # no `declares(outside_effect)`
    folder = mktempdir()                                     # "/tmp/giulia-test/jl_1", in each run
    write(joinpath(folder, "a.txt"), "text")
    return read(joinpath(folder, "a.txt"), String) == "text"
end
```

- **The run process makes one real folder for a test** at the first use, `giulia-` with 16 hexadecimal digits in the folder of `TMPDIR` or in `/tmp`, and it is the root of all paths of the test. In it stands `tmp/giulia-test`. So the path `/tmp/giulia-test/jl_1` needs no
  change: the kernel finds it below the root, with `openat2` and `RESOLVE_IN_ROOT`. A link keeps the text that the test gave it, and `readlink` and `realpath` give what the test expects.
- **No path leaves the root.** The probe [closed-folder.c](../../probe/closed-folder.c) tried `..`, links with an absolute name, links with `..`, and links to a name that does not exist: each one ended at the root. An open with its close costs 530 ns.
- **A link that leaves the folder counts as another place** and ends the run, as section "The temporary folder" says. The kernel alone would give "no such file" there. So `find_place` follows the links of a path first and finds the place
  that it names. It costs one question to the kernel for each name in the path. The first design left this out, because no code of the run process should be the only guard. It is not: the root of the kernel stays behind it.
- **A question about `/tmp` and `/`** gets an answer, because `mkpath` and `cp` ask about the folders above. They have the numbers of a folder that is always the same.
- **A path of another place** ends the run, for a write and a change. A read of another place ends it too until part 4 makes it an input. The reason names the function of the system and the path: ``a test has no effect outside of the
  program unless it declares `outside_effect`, and its run called `open` with the path /home/agent/a.txt``. It does not name the test, as section "The temporary folder" does, because the run process knows the test only at the safety
  level 2, and the answer has the name in its field `test`.
- **What `stat` gives depends only on the test:** the times come from the clock of the test, the inodes are 1, 2, 3 in the order of the questions, the device is 1, a folder has 4,096 bytes, and the blocks come from the size. The
  rights of a new file do not depend on the `umask` of the agent.
- **`tempdir()` asks the run process,** with one more name for `call_system`. It gives `/tmp/giulia-test` in a test, and else the folder of the environment variable `TMPDIR`, or `/tmp`, as Julia does.
- **A test can write 1 GB in all.** `/tmp` can lie in the memory of the machine, and a loop without an end fills it in seconds. Then the run ends with a reason.
- **A small process deletes the folder.** The run process starts it when it makes the folder. It waits until the run process ends in any way, and then it deletes the folder. So a crash, a time limit and a kill leave
  nothing, and a test without files pays nothing. `explain` has one folder for each of its two runs. *Rejected:* the process that waits for the test deletes the folder. Then a kill of this process leaves it.
- **The number of an open file** is the smallest free one from 3 on, for each test alone. A test can only use the files that it opened, so it can not close a file of the run process.
- **`tempname` gets its letters from `call_system(:getrandom, bytes)`,** which gives numbers of the system, and in a test the same ones in each run. The file `/dev/urandom` is another place for a test.
- **An effect that a test can have:** one more value of a fact, `FACT_ONLY_FILES`, beside `FACT_ONLY_PRINTS`. Both are a no that a test can have. Section "The word for an input is no new word" says that one name fits both, but a test that
  declares `outside_effect` and only prints gets a warning, and one that uses files can need the declaration for the real files.
- **A path of another place is a fault of a new kind,** which no `catch` takes, as the break of a declaration.
- **The code stands in a file of its own,** [TestFolder.c](../../runtime/TestFolder.c), which an executable does not have.
- **A report compares the files of its two runs,** at the end of each changed call. The test of the two servers showed the need: after an edit that wrote `;` in place of a new line, `explain` said that the two runs differ and that no changed function did
  it. It names the call that wrote the file now, with the path and the byte.
- **`run-functions` has one more number in its request:** whether the calls have the clock and the files of a test. So the comparison `files` runs the same random calls in a test too, against stock Julia. It leaves out `abspath`, `relpath` and
  `pwd`, which ask for the folder of the agent.

**How part 4 is built, the design of the assistant (2026-12-24):**

```julia
function test_person()                                        # no `declares`
    return filesize("person.json") == 2 && read("person.json", String) == "{}"
end
```

The record of this test has the functions that ran, and two more names:

| Name in the record | Its key |
|---|---|
| `input getsize person.json` | `2` |
| `input openread person.json` | the hash of the bytes |

- **No new kind of question, no new table and no new entry of the run process.** A question about a file is a name with a key, as a function that ran is. The key comes from the machine and not from the program.
- **The names are those of the calls of `call_system`,** and not `read`, `kind`, `size`, `time` and `list` of section "Files as inputs of a test". So one function, `ask_system` in [Input.c](../../runtime/Input.c), answers the test, and later the server.
- **Four more calls:** `:getmode`, `:getlinkmode` and `:getsize` ask for one part of a `stat`, and `:openread` opens a file only for reads. With `stat` alone, a test with `isfile` would run again after each write of the file, because a `stat` also gives the time.
  An `open` with the flags of a read counts as `openread`.
- **The hash is BLAKE2b with 256 bits,** in plain C ([Hash.c](../../runtime/Hash.c)). Measured for 100 files with 100 KB each, with the reads: 7 ms. SHA-256 in plain C takes 25 ms, more than the limit of 20 ms. The reads alone take 0.3 ms.
- **The folder of the agent is the last text of each request,** and an argument of `run-tests`, `run-profile` and `compare-test-runs`. When the agent deleted its folder, a relative path starts at `/`.
- **An older `giulia` gets one sentence, and no wrong answer.** The number of the texts in the header is negative. Without this sign, a new server takes the last argument of an older
  client as the folder, and `show main one` shows the whole program. An older server that gets a negative number reads no argument, and answers with its list of commands.
- **Each `open` takes a new copy.** The first design kept the first copy for the whole run. Then a test that waits for a change of a file never sees it. A file that changed during the test stands in the record with two keys, so the result holds for no
  later request.
- **The facts:** a call that only reads is no effect outside, and changes the memory of the run, as section "The word for an input is no new word" says.
- **The run ends** at a file of `/proc`, `/sys` or `/dev`, a pipe, a socket, more than 1 GB of files, and more than 16 MB of questions.
- **The real folder of a test comes at the first path of the test.** A test that only reads files of the machine makes none.
- **`collect` keeps the results that hold for the agent that sends it.** The results of an agent in another folder with other files go away, and its next `test` runs these tests again.
- **Proof:** [TestInputTest.jl](../../test/TestInputTest.jl) has the rows of section 12 for both servers, in 14 steps with changes of functions, of files and of the agent. 100 rounds of the comparison `files`, which now asks for `pwd()`, `abspath` and
  `relpath` in a test too, had no difference from stock Julia.
- **Open:** when only a file changed, `explain` says that no version of the program passed. It does not name the file.

- **A method that declares something about its effects** gets the same answer from the compiler and from the run at the safety level 2. The first version of part 4 ended a run with `declares(no_outside_effect)` at each read, and it let a read pass
  in a run with `declares(reads_only)`. [FileTest.jl](../../test/FileTest.jl) now compares three declarations with the compiler for each of the 27 forms of `call_system`.

**The proof of part 6 (2026-12-24):**

- **The random comparison `repeats`** ([RepeatComparison.jl](../../test/RepeatComparison.jl)) makes the programs of the comparison `tasks`, with timers, sleeps, the clock, files and the first random numbers of a test. Each program writes one log with the values in
  their order. It runs 10 times, for 4 arguments. In runs 6 to 10, other work takes all processors of the job. In each second run, the agent has another folder for temporary files and other rights for a new file, and more searches for free memory run.
- **Result:** 1,000 programs, 40,000 runs, no difference, and no run reached a limit. With the clock and the random numbers of the machine, 3 of 6 programs gave another log in each of 3 runs, so the comparison can see a difference.
- **The job had 2 processors.** So "all processors" means these 2, and not the 32 of the machine.

| | Measure | Limit | Measured |
|---|---|---|---|
| 7 | 1,000 tests that each call `sleep(10)` | 1 s | 0.83 s with the compile of their functions, 0.13 s when they run again (part 1) |
| 8 | the look at 100 files of 100 KB each, before the server uses kept results | 20 ms | 13 ms in `test`, 10 ms in an edit |

- **Measure 8** is the difference between 100 tests that each read a file of their own and 100 tests that all read one small file, in the server in the language, the middle of 31 and of 21 runs, while 3 other jobs ran. It first took about 30 ms, because the
  loops of the hash hid its constants from the C compiler. With the rounds written out, the hash takes a third of the time.

**What part 5 built (2026-12-23), with the decisions of the assistant:**

- **The generator is a copy of the rules of Julia in C** ([Random.c](../../runtime/Random.c)): the numbers of 64 bits, the ranges, the arrays of floats with their 8 generators in turn, the seeds with SHA-256, and the state of a new
  task. The compiler has the forms in [Random.gl](../../compiler/Random.gl), because a function of the library can not have the type of the elements of an array yet.
- **Three entries of the run process** and not two: one number, one array, one seed. The code makes the float of `rand()` from a number of the full range.
- **A test that declares `outside_effect` starts with numbers of the system,** as it has the clock of the system. It runs each time.
- **A seed holds in an instance for the later requests,** and a request that fails gives its numbers back, because the state is a part of the memory that a backup keeps.
- **`Random.seed!` gives no value.** Julia gives the generator, which is no value of the language.
- **Refused with a message:** a range with a step, a range of another type than `Int`, `rand(Bool)`, and two counts.
- **The comparison `tasks`** has random numbers, elements, arrays and seeds in the tasks of its programs.
- **Proof:** 24 rounds of the comparison `tasks` with 1,961 calls, and 5,000 seeds with 20 steps each for the C file alone, gave the results of stock Julia. Random faults in [Random.gl](../../compiler/Random.gl) showed two gaps of the
  tests, which are closed: the array that a drawn element belongs to, and the call of `rand` that the report of a failed test names. The faults that no test finds change nothing that a program can see.

**The merge with the shared entry (2026-12-24),** the branches of the names as values, of the four signs and of the own `show` methods at 6e5d0631:

- **Numbers:** the helper of `call_system` has the number 100 and the entry 146. The name `call_system` stands behind `Random.seed!` in the fixed names.
- **`write(path, text)` is a method of the library for a function of the language.** The shared entry made `write` a function of the language, which writes into an `IO`, and a method of a program needed a type of its own. The reader takes a method of
  `write` with a `String` first now, because the language gives such a call no meaning. **A proposal.** The design of the prints wanted this method in the language. Its exceptions and helpers belong to the library, so the language can not have it
  without them.
- **The value "only a use of files" of a fact** needs no rule in the sets `condition` and `test`: only a sure effect breaks the set `test`, and each no breaks the set `condition`.
- **The library** comes from the other side, with the groups `library/path.gl` and `library/file.gl` given by `giulia set` and written by `giulia save`. Their things have new numbers.
- **The stock Julia of the comparison `files`** has the two methods of `write` as functions of its own module, because a method of `Base.write` for two texts would replace the one of Julia in the whole process.
- **The last merge** has the shared entry at 83ff6dfb, without a conflict, and a new seed. The first clone and the second clone wrote the same seed: 4,322 functions in
  4,124,321 bytes, 17 functions and 22,707 bytes more than the seed of the shared entry.
- **Deep folders (2026-12-24).** The session "Giulia adversarial" found that the deletion never ended for a test with more folders inside each other than a process can open files. It had one open folder and 100 rounds for each level.
  Now each folder that is not empty moves up into the real folder, so two folders are open at a time. The comparison of `explain` had the same form: with 256 open files it missed a difference 600 folders deep. It also ended with a
  fault at a folder with the mode 0600, whose names can be read but not opened. Now it opens each place by its path. A path of 4,096 bytes or more is no place for it, as for a call of the test.

**Not in step 3:** processes, sockets, watched files, `ENV`, `stdin` and `stderr` (step 4), turns, `@spawn` and `--threads` (step 5).

**What it needs:** about 10 entries of the run process, 7 for files and 3 for random numbers, and no new kind of question if the keys of the inputs can come from the server alone. Part 4 checks this first. The names of the language are in the
seed, so a part with new names needs a new seed only when [CloneTest.jl](../../test/CloneTest.jl) passes its limit.

## 22. Programs, streams, sockets and watched folders: step 4

**Status: the owner approved this design on 2026-12-25,** with its [four points](#four-points-that-the-owner-approved) and its five parts. The other points are proposals of the assistant inside of it.

```julia
function read_branch(folder::String)::String
    command = Cmd(`git branch --show-current`; dir = folder)
    return readchomp(pipeline(command; stderr = devnull))   # other tasks go on while git runs
end

function follow_log(path::String)
    process = open(`tail -f $path`, "r")                    # a path with a space stays one word
    for line in eachline(process)
        println(stderr, "log: ", line)
    end
end
```

Today a program can write neither of them: the language has no commands, no `stderr`, and no task can wait for something outside. The library can start a program only through C, and then all tasks stand still.

### What the editor uses

A search of `source/` of the editor on 2026-12-24, without the lines that are only a comment:

| Part | What it uses | What it does not use |
|---|---|---|
| commands | `` `…` `` with values in it, `Cmd` with `dir` and `detach`, `addenv`, `setenv`, `ignorestatus`, `pipeline` with `stdin`, `stdout` and `stderr`, and `pipeline(a, b, path)` in the tool for the builds | `&`, `cpu_affinity` |
| a program that runs | `run`, `open` with `"r"` and `"r+"`, `read`, `readchomp`, `success`, `wait`, `kill`, `getpid`, `process_running`, `process_exited`, `process_signaled`, `exitcode`, `termsignal` | |
| streams | `stdin`, `stdout`, `stderr`, `devnull`, `Pipe`, `eachline`, `readavailable`, `bytesavailable` | |
| the environment | `ENV[name]`, `ENV[name] = value`, `get`, `haskey`, `withenv`, `homedir` | |
| watched folders | `FolderMonitor`, with `wait` and `close` | `watch_folder` and `watch_file` of Julia. The names in the editor are functions of its own. |
| sockets | `listenany` and `getaddrinfo` in one place. All others are inside of the package HTTP. | UDP |
| C code that calls the program | `@cfunction` in two places: the workload that warms up the precompile of Julia, and a window of macOS | |

### One wait for all of them

**A task waits until an open file is ready.** This is the only new wait, because Linux gives an open file for each thing of the outside:

| A task waits for | The open file that becomes ready |
|---|---|
| the text of a program, a terminal, a socket | the pipe, the terminal or the socket itself |
| room for more bytes to write | the same |
| a new connection, or the end of a `connect` | the socket |
| the end of a program | the one of `pidfd_open` |
| a change in a folder | the one of `inotify` |
| the address of a name | a pipe. The slow function of C runs on a thread that sees nothing of the program, and writes its answer there. |

- **`call_system(:poll, file, events)`** is the wait. The task stands in a list, as a task that sleeps, and the others go on. It is the only name of `call_system` that gives other tasks a turn, so the compiler treats it as a `sleep`.
- **When no task can run,** the run process waits in `ppoll` until the first file is ready or the first sleep ends. When tasks can run, it looks at the files without a wait, at most once in a millisecond, so a busy task does not keep the
  others from their data.
- **Ctrl-C** ends this wait, as it ends a sleep.
- **`close` wakes each task that waits for the file.** Its call gives -9, and the library makes the result of Julia from it: `eof` gives `true`, and the `wait` of a `FolderMonitor` throws an `EOFError`, which the editor uses.
- **A change at the build, by the assistant:** the approved design had `epoll_pwait2` in place of `ppoll`, and a new list of `epoll` in each copy of the process ([section 18](#what-the-probe-found)). `ppoll` gets the list at each wait, so there is no
  second state to keep right ([decision 220](../../documentation/design/architecture-decisions.md#220-a-task-waits-for-an-open-file-and-the-kernel-gets-the-list-at-each-wait)). Step 6 gives the waits to the backup of an instance.
- **A wait that nothing can end:** a task that waits for a file can always go on, so the answer "each task waits" does not come for it. A test with such a wait ends at its time limit, and another run waits, as in Julia.

**Everything else is code of the library** on new names of `call_system`. The run process knows no `Process`, no buffer and no command:

| For | New names |
|---|---|
| the wait | `:poll` |
| programs | `:outputfile`; the other parts are functions of the library on the C library since 2026-12-27 |
| streams | `:write`, which writes what fits now and gives the count of the bytes, and `:print_error`. Three more at the build: `:peekinput` and `:skipinput`, because a constant such as `stdin` can hold no buffer, so the run process holds the bytes that a read took and nobody used, and `:fflush` for `flush(stdout)`. |
| the environment | none: functions of the library on the C library since 2026-12-27 |
| watched folders | `:inotify_init`, `:inotify_add_watch` |
| sockets | `:socket`, `:bind`, `:listen`, `:accept`, `:connect`, `:getsockname`, `:lookup` |

### Commands

- **`` `git log $name` `` is a value of the type `Cmd`,** and no shell reads it. The words end at spaces, quotes keep a space, and a value never splits: a `String`, a number, a `Symbol` and a `Char` are a part of one word, a `Vector{String}` gives a word for each
  element, and a `Cmd` gives its words. These are the rules of Julia, also the error for a sign such as `|` or `*` without quotes.
- **The literal calls a function of the library,** as a `for` calls `iterate`. The store keeps its form, so `giulia show` gives the text that the agent wrote.
- **`Cmd`, `pipeline` and `Process` are types of the library.** `run` throws the `ProcessFailedException` of Julia with its text, and a program that is not there gives its `IOError`.
- **Each program that runs has a task of the library,** which waits for its end and notes the exit code. So Linux keeps no dead program, `process_running` needs no call, and many tasks can wait for one end.
- **The new program gets** only its three files, the signals as at the start of a process, and with `detach` a session of its own.

### `stdout`, `stderr`, `stdin` and `ENV`

- **`stdout` and `stderr` are values of a type below `IO`,** so `show(stderr, value)`, `println(stderr, …)` and `io::IO = stdout` work. `print(stdout, x)` is `print(x)`.
- **A text for `stderr` is an effect as a print:** a test can write it without a statement. An executable writes it at once to file 2. The answer of `evaluate` and `explain` has it in the field `error_output`, beside `output`, and `giulia run` gives it a line of its own.
- **`stdin`** is file 0 of an executable. In each run of the server it is empty, so `readline()` gives `""` and does not wait.
- **`ENV`** is the environment of the process that runs the program. For an executable it is that of the person who starts it. For a run of the server it is that of the server, and not that of the agent who sent the command.
- **They need a new form of a constant.** Today a constant holds a number, a text or a type. The proposal: it can also hold a struct that can not change, made from such values, as `const stderr = StandardStream(2)`. Each use makes the value, and `===` sees
  no difference. The editor has 195 constants whose value is a call of a type. Nobody counted yet how many of them fit.

**Rejected:** `stdout`, `stderr`, `stdin`, `devnull` and `ENV` as five words of the language, because each one costs a name, a check and its code.

### In a test

- **Each new name of the table is the outside,** but `:print_error` is none. A test that reaches one of them needs `declares(outside_effect)`. Without it, the test has an error at the step that is the cause, as for a C function ([section 9](#a-test-that-needs-the-outside)).
- **A test with the statement** has the real clock, real programs and the environment of the server, and it runs each time.
- **At the end of a test, the run process ends each program that the test started and that still runs,** with `SIGKILL`, also the group of one with `detach`. A forgotten `sleep 1000` then does not stay on the machine. In each other run the programs go on, as in Julia.

### Sockets and watched folders

- **Sockets:** `listen`, `listenany`, `accept`, `connect`, `getsockname`, `getaddrinfo`, `IPv4`, `IPv6` and `closewrite`, for addresses and for paths. `TCPSocket` and the pipe of a program share one code for `read`, `readline`, `eof`, `write` and `close`.
- **Watched folders:** `FolderMonitor(path)`, `wait(monitor)`, which gives `name => FileEvent`, and `close(monitor)`.

### Four points that the owner approved

The first three change the approved plan, and the last one is a new form of the language.

1. **`@cfunction` leaves step 4 and waits until a program needs it** (a change of the plan). No run of the editor on Linux uses it. Section 8 stays its design.
2. **`FolderMonitor` comes in place of `watch_folder` and `watch_file`** (a change of section 4), because the editor uses only this one.
3. **`redirect_stdout`, `redirect_stderr` and `atexit` are not in step 4.** The editor uses them in 3 and 2 places. `atexit` came later, with step 11 of [the plan of the language](the-language-takes-more-code-of-julia-as-it-is.md).
4. **A constant can hold a struct that can not change** (a new form of the language).

### The parts of step 4

The number is fixed. Each part ends with green tests, the documents up to date and one commit, and can come to `main` alone. The order follows the port: the JSON editor asks the environment, and it starts `xrdb` and `xrandr` for the size of its text.

- [ ] **Part 1: the wait, the streams and the environment.** `:poll`, the constant with a struct, `stdout`, `stderr`, `stdin`, `devnull`, `ENV`, `withenv`, `homedir`, `getpid`.
  *Done when* each function has a test against stock Julia, a task that waits for `stdin` lets another task run, Ctrl-C ends the wait, and a test that reads `ENV` without the statement has an error at this step.
  It has five pieces, and the last one waits for another branch:
  - [x] **The constant that holds a struct** ([decision 219](../../documentation/design/architecture-decisions.md#219-a-constant-can-hold-a-struct-that-can-not-change)). `compiler/Constant.gl` has the check, and puts the call in the place of the name at each use. So the code of a use is that
    of a call written there: nothing is stored, and an instance needs no new state. The facts of the build:
    - A constant with type parameters needs them in braces, as `Box{Int}(1)`, because no use says them.
    - A name of a constant can not be called: `COUNTER(5)` gives an error, and `value = COUNTER` before it works.
    - At the safety level 2, each use checks the `maintains` of the struct, as each call does.
    - Tests: `test/StructConstantTest.jl` compares the value in each place with stock Julia, and has the errors and the servers. 31 texts for the readers of both sides.
  - [x] **The wait and the calls of the outside** in the run process and in the compiler ([language.md](../../documentation/package/compiler/language.md#a-wait-for-an-open-file)). The facts of the build:
    - A wait needs 0.9 µs beside 1 other file, 9.4 µs beside 100 and 89 µs beside 1,000, with its write and its read.
    - A `:close` wakes the tasks that wait for the file, with the error of a number without a file. Linux would leave them in the wait.
    - A run of `evaluate`, `explain` and `giulia run` has the text for `stderr` in a field of its own, `error_output`.
    - A function that a test of Giulia calls in a copy of the run process has an empty standard input. The input of this process is the request.
    - Tests: `test/OutsideTest.jl` has the wait with pipes, the environment and the texts of both outputs in a run, an instance, a report and an executable.
  - [x] **The library:** the streams, `ENV`, `homedir` and `getpid` ([library.md](../../documentation/package/library/library.md#the-standard-streams)). `withenv` and a loop over `ENV` need the type `Pair`, which part 3 of the plan
    of the memory brings. So these two came after it. The facts of the build:
    - **One read for each kind of input.** The group `library/stream.gl` has the abstract type `InputStream` above `IOStream` and `StandardInput`. A type gives `has_byte!`, `move_bytes!` and `read_up_to!`, and `read`, `readline`,
      `readlines`, `readuntil` and `eof` are methods with a type parameter on top of these three. The pipes and the sockets of parts 2 and 4 use them too.
    - `eachline(stdin)` gives each line when the loop asks for it, and `eachline` of a file still gives an array.
    - `iswritable(stdin)` is `false`. Julia gives `true` when the input is a file, and `false` for a pipe.
    - The branch `dictionaries` has the type `KeyError` too, in `library/library/set.gl`, and both branches have the same text of it. The branch that comes to `main` second deletes its own copy when it merges `main`. `dictionaries` came first, so `KeyError`, `haskey`, `delete!` and `keys` are now the names of the sets and the dictionaries, and `isspace` is that of the functions for characters. `ENV` has its own methods of these names.
    - Tests: `test/LibraryOutsideTest.jl` runs 8 random programs with the standard streams as an executable and as a script of Julia. On 2026-12-25, 200 more with another seed gave the same output, errors and exit code.
  - [x] **The proof:** the comparison with stock Julia, and the documents. On 2026-12-25, with `main` 4d6c58bf1 merged:
    - The comparisons `files` (48,000 actions) and `library` (1,360,000 calls) show no difference.
    - Of 38 random faults in `Constant.gl`, `StructConstantTest` finds 29 and `ReaderComparisonTest` 2 more. The faults that both missed gave two new cases and one new text for the readers. Six others change nothing that a program sees.
    - A test that reads `ENV` or `stdin` or asks `getpid()` without the statement has an error at this step. A test that only writes to `stdout`, `stderr` or `devnull` needs no statement.
  - [x] **`withenv`, and four small functions beside it** (branch `environment-functions`, 2026-12-27): `addenv` and `setenv` with pairs or a dictionary, `path_separator`, `which` and `isexecutable`. The facts of the build:
    - Giulia has no modules, so `Sys.which` is `which` and `Base.Filesystem.path_separator` is `path_separator`. The converter will write the short name.
    - A call can not select a method by the types inside a tuple. So `setenv` takes each tuple and checks its values one by one.
    - Stock Julia takes `addenv(command, texts)` for an array of `SubString` and then throws a `MethodError`. Here the array must be a `Vector{String}`.
    - `addenv` works on a `Dict`, which keeps the first order of the names. Before, it searched the whole list for each name.
    - `withenv` gives back only the variables of its pairs, also after an exception. When a change of a variable itself throws, the changes before it stay, as in Julia.
    - **`showerror` of a `SystemError` gives the text of Julia.** Before, it printed the fields. The user said yes to this part on 2026-12-27. The words are a table of 134 texts in the library, beside that for an `IOError`. A call of `strerror` would be an effect of C:
      a test that shows an exception of an open type could then need `declares(outside_effect)`. `test/FileTest.jl` compares each number from -3 to 140, three other numbers and a value in the third field with stock Julia.
    - Tests: three new functions in `test/ProcessTest.jl` compare 32 commands with a changed environment, 38 results with `withenv`, and 74 searches for a program with stock Julia. The short comparisons `library` (235,000 calls) and `files` (48,000 actions) show no difference.
  - [x] **`username()`** (branch `user-name`, 2026-12-27), which Julia has as `Sys.username`. The editor calls it at one place, when a person saves a version of a document. The user said yes to this part on 2026-12-27. The facts of the build:
    - It calls `getpwuid_r` of C with the number of the effective user, as the library libuv does for Julia. The memory for the texts starts with 2,000 bytes and doubles when they need more.
    - The texts are in memory that C gives, and not in an array. Nothing keeps an array alive while the program copies the name.
    - A user that is not in the list of the system gives the `IOError` of Julia, `getpw: no such file or directory (ENOENT)`.
    - `test/LibraryOutsideTest.jl` compares this user, each user of `/etc/passwd` and a number without a user with stock Julia. There the memory starts with 1 byte. A test that fails shows no name of a user.
    - `homedir()` without `HOME` still throws. Julia reads the folder from the same list, so `find_user_name` is the place for it when a program needs this case.
  - [x] **The loop over `ENV`** (branch `environment-loop`, 2026-12-30), with `length(ENV)` and `Dict{String,String}(ENV)`. A converted program needs it. The facts of the build:
    - The state of the loop is the place in the list of C, as in Julia. A copy of the list at the start would hide the changes that the program makes in the loop.
    - `keys(ENV)` and the variables of `addenv` and `setenv(command, ENV)` come from this loop. Before, `keys` split `=A=1` behind the second `=`, and `addenv` took the first value of a name that is there twice. Julia takes the first `=` and the last value.
    - A command splits `=A=1` behind the second `=` in Julia too, so `find_name_end` stays for the texts of a command.
    - Bytes that belong to no character need no rule: both languages keep them.
    - Tests: `test/LibraryOutsideTest.jl` starts a program and stock Julia with the same 12 unusual texts, and with none. The comparison `commands` has a loop after random changes.
    - The cost: the load of the library into a new store needs 15,112 million instructions, where `main` 5e06518f8 needs 15,050 million, so 0.4 % more. Each number is the median of 4 loads with 2 processors.
  - [ ] **`ENV` as an `AbstractDict{String,String}`,** as in Julia, is the next small step. This is a proposal, and nobody built or tried it. It rests on the methods of `library/library/dictionary.gl` as they stand on 2026-12-30:
    - **What comes with the supertype:** `Dict(ENV)` without types, `isempty`, `pairs`, `values`, `collect`, `filter`, `==`, `isequal`, `hash`, `eltype`, `in` with a pair, and `get!` with a type. They need only `iterate`, `length`, `get` and `setindex!`, which `ENV` has.
      The own method of `keys` can go away. Then `keys(ENV)` is a `KeySet` as in Julia, and `keys(ENV)[1]` is an error as there.
    - **What stays an error, and gives no wrong result:** `copy`, `empty!`, `merge`, `pop!`, `filter!`, and `get!` with a default. Their methods take only a `StoredDict`, `Dict` or `IdDict`. In Julia, `copy(ENV)` is a `Dict{String,String}`.
    - **What needs a look:** the print. Julia writes a line `name=value` for each variable, so `show(ENV)` shows the secrets of the environment. The method of `show` in the library takes only a `StoredDict`, so `ENV` prints as a struct without fields until it has its own.
      `summary(ENV)` gives the count of the entries.
    - **A name that is there twice** makes `ENV == ENV` false, because `get` gives the first value and the loop both. The code of Julia for `==` works in the same way.
    - **The cost to measure:** a call with an open dictionary then takes `ENV` too, so its code can come into a program that never reads the environment.
  - **What the whole editor uses,** counted on 2026-12-27 by the names in its source, and not compiled: this part has each form of `ENV`, `homedir` and `getpid` that it needs. It also writes into `ENV` at two places, before its window opens.
    Four small things lacked: `addenv` and `setenv` with pairs or a dictionary, `Base.Filesystem.path_separator`, `Sys.which` and `withenv`. The branch `environment-functions` has them.
- [x] **Part 2: commands.** The literal, `Cmd`, `pipeline`, `Pipe`, `run`, `open`, `read`, and all functions of the table for a program that runs.
  *Done when* each one has a test against stock Julia, also for the errors, no test leaves a program behind, and 10,000 programs one after the other leave no open file and no dead process.
  It has four pieces. The facts of the build stand at each one, and each choice there is one of the assistant:
  - [x] **The literal** ([decision 246](../../documentation/design/architecture-decisions.md#246-a-command-is-a-literal-and-its-meaning-is-a-method-of-cmd_gen), [language.md](../../documentation/package/compiler/language.md#a-command)).
    `compiler/Command.gl` reads the words and puts the call of `cmd_gen` in the place of the literal. Two rules of the language came with it:
    - `in` is the name of a field and `:in` is a symbol, because the input of a program is `process.in` in Julia. An argument and a variable can not have this name.
    - `wait`, `fetch` and `notify` select their method in the run when the first value can only have types of the program, such as `Union{Process,ProcessChain}`.
    - Tests: `test/CommandTest.jl` has the words, the print and the errors, and the random comparisons of the language have a program with commands.
  - [x] **The calls of the run process** ([decision 247](../../documentation/design/architecture-decisions.md#247-a-program-that-runs-has-a-task-of-the-library-which-waits-for-its-end)): `:pipe`, `:spawn`, `:waitid` and `:kill` in `runtime/Command.c`.
    - The new name `:lseek` is not in the design: a program and an open `IOStream` share one place in the file, so the stream must move there before the start of the program and ask for it afterwards. The design had `:read`, and `:pread` with a place below 0 does it.
    - `vfork` and `execvp` start a program, and not a function of a C library.
    - A program that writes to file 1 or 2 in a run of the server gets a pipe, and its text goes to the output of the run ([runtime.md](../../documentation/package/runtime/runtime.md#the-programs-that-a-program-starts)). This is not in the design.
  - [x] **The library:** `library/command.gl` and `library/process.gl` ([library.md](../../documentation/package/library/library.md#commands-and-programs)). `addenv` with a pair came with `withenv` in part 1. These parts of Julia stay out, because the editor
    does not use them: `&`, `cpus`, `uid`, `gid`, and `kill` with a number of a process. The facts of the build:
    - `EachLine` has a type parameter for its stream, so `eachline` of a command gives each line when the loop asks for it.
    - A program goes on at the place of an `IOStream`, also when the stream holds bytes. In stock Julia the program needs a `flush`, and a stream with a used line gives it nothing.
    - `closewrite(process)` closes the input of the program. Stock Julia 1.14 throws `shutdown: socket operation on non-socket`.
    - `addenv` keeps the first order of the names. Julia gives them in the order of a hash table.
    - `IOError` got the `showerror` of Julia, `chomp` and `isspace` are new. The look at each character found that `U+2028` and `U+2029` are spaces since Julia 1.14.
  - [x] **The proof.** On 2026-12-25:
    - `test/ProcessTest.jl` compares 14 programs with stock Julia: the print, the pipelines, buffers and files as streams, 32 ends of a program, 17 errors at the start, signals, `detach`, and 400,000 bytes through `cat`. It has a server with tests that leave programs behind,
      and an executable with the output, the errors and the exit code of a script of Julia.
    - 10,000 turns with 13,333 programs, one after the other, leave no open file and no dead process. They need 6.2 s, and 5.8 s in stock Julia.
    - The short comparisons `library` (175,000 calls), `reader`, `printer`, `language` and `tasks` show no difference. `reader` and `printer` did not start with part 1 or part 2,
      because `JuliaReader.jl` used the package and `comparison/Compiler.jl` did not know the commands. Both are repaired.
    - Of 35 random faults in `Command.gl`, `CommandTest` finds 26. Two of the others gave new texts, and one of these showed a message that did not name the rule. The seven others change nothing that a program sees.
    - On 2026-12-26 with `main` 615b5a0a2 merged, 705 commits later: the literal of a command keeps the kind 64 of its node, and `cmd_gen` is the last name of a function, 221. The 14 near test files pass.
    - The exact measures of the merge broke a limit of the owner: no measure more than 2 % worse than on `main`. The owner asked for the causes first (2026-12-26). Three repairs came from this look: an executable has no code
      for the pipes and the list of the programs of a run in the server (`server_programs`), both buffers wait until their first use, and one function writes both outputs of an executable.
    - **The causes of the losses that stay** (2026-12-26). A small executable has 8,192 bytes more, from 5.0 kB of code in C and from the names of 17 functions of the C library. Its start needs 9,700 instructions more, 7,900 of them for the lookup of these names.
      The compiler as an executable needs 4.3 % more instructions for its own source: the source is 0.8 % longer, and so there are 10 searches for free memory in place of 9. For the source of `main` it needs 0.02 % more.
    - **The code for programs and for the environment is in the library.** The rule for the plain parts ([the roadmap](the-roadmap.md)) says that such a part becomes functions in Giulia. The owner said yes on 2026-12-27, before the land. Measured with the small run process:

      | The run process | Its bytes | Pages of 4 kB | Names of the C library |
      |---|---|---|---|
      | `main` before the merge | 322,368 | 79 | 112 |
      | with `:pipe`, `:spawn`, `:waitid`, `:kill` and the environment in C | 327,904 | 81 | 128 |
      | with these in the library | 322,832 | 79 | 112 |
      | `main` 80c05cd08 | 322,880 | 79 | 113 |
      | the branch after the merge of this `main` | 327,448 | 80 | 113 |

      The last two rows differ by 4,568 bytes. 2,736 of them are code: the wait for open files, the standard input, the write into a pipe and the text for `stderr`. 954 bytes are constants, tables and names for a debugger, and the
      rest is the round up of the code to a page. An executable has one page more, and `Hanoi` two, because its list of names and its source do not fit into the rest of the page behind the run process any more. The start needs as many instructions as on `main`.

      What the build found:
      - The library starts a program with `posix_spawn`, looks for it in the `PATH` of the new environment itself, and starts a script without `#!` with the shell. The order and the errors are those of `execvp`, which stock Julia uses.
      - `call_system(:outputfile, 1)` is the one new name of the run process: in a run of the server, a program gets a pipe in the place of the file 1.
      - A test that declares an outside effect has one more process, which ends all programs of the test. It replaces the list of the programs and `PR_SET_PDEATHSIG`. It also finds the programs of a program, and those of a test that crashes.
      - The number of an error of C stands at a place that the next search for a C function can change. So the library asks for this place before each call.
      - **The text of a program could come in the answer of the next request** (found on 2026-12-27 by a check that failed one time). `:poll` returns at once when the file is ready and no other task can run, and on this way it did not take the text from the
        pipe. This happened when a program ended before the first look at it. Now each `:poll` takes the text, and so does each answer: after the end of a request, an exception, the time limit and a crash, after each step of `giulia run`, and in the report of
        `explain`. `ProcessTest` checks each of these ways. Each check but that of `giulia run`, which came after the repair, failed before it.
      - **The text of a program could go to another instance.** `copy-instance` makes a copy of the process, and both processes read one pipe. Now the copy closes the pipes and makes its own. An instance makes them before the copy that waits for the end of a
        request, so the text of a program is not lost when its request fails or crashes. The checks for both failed before the repair.
      - A test can give an open `IOStream` to a program only with `declares(outside_effect)`. Without it, `call_system(:lseek, …)` ended the whole run process, because the files of a test did not know this call. Now they do, and the test fails with the error of the declaration.
    - **An idea, not built:** with the option `-z lazy` of the linker, the system looks up each C function at its first call. The start of the small run process then needs 140,684 in place of 210,891 instructions. Two risks: the table of the addresses stays writable during the run, and the first
      call of a function needs some stack, which nobody measured on the stack of a task.
    - **Fault 208, repaired on the branch `names-in-evaluate`.** `evaluate` refused a keyword when the same code used a constant with the name of the keyword:

      ```julia
      const width = 3
      function get_width(; width::Int = 1)::Int
          return width
      end
      get_width(; width = width)       # in `evaluate`: get_width() has no keyword width
      ```

      `bind_request_code!` found that `width` means the constant, and wrote the number of the constant at each token with this text, also at the name of the keyword. Now it writes the number only at the places where `collect_uses` finds a use, as the binder does
      for a definition. A list of the places that are no use was the first repair. It was not complete: it missed the argument of a closure, `width -> width + 1`, and the parts of `@NamedTuple{width::Int}`. The usual form `pipeline(command; stdout = stdout)` meets the
      fault.
    - **Fault 221, repaired on the same branch.** A function could not give a constant to a keyword without a `;`: `get_width(width = width)` was refused with "a path reads width before it has a value". The keyword is an assignment in the tree until the check of the
      call, so it made `width` a variable of the function. Each other use of the name in the function had the same error, as in `get_width(width = 4) + width`, `Item(width = 4).width + width` for a struct, and `get_width(length = 4) + length(items)`. A tuple
      `(width = width,)` was free of it, because the parser makes its parts keywords at once. The collection of the variables now leaves out the keywords of a call.
    - On 2026-12-27, an executable that only prints one text has 332 kB, one that reads a file has 406 kB, one with ``run(`true`)`` has 504 kB, and one that uses `run`, `read`, `pipeline`, `ENV`, `homedir` and `getpid` has 520 kB.
    - **The first run of all tests at GitHub** (2026-12-27, commit d6f29c4af, a test and no land) had one red job of 32: `compare.jl reader`, seed 7010. The reader took `mutable struct Runner{T, S<:Item}in::IO`. Stock Julia reads `in` there as an operator and refuses
      the struct. Now a field with the name `in` needs a new line or a `;` before it. Without the repair, 12 of 17 forms of `ReaderComparisonTest` differ from Julia.
    - **`giulia` needed the C library 2.38,** and the limit is 2.35. With `_GNU_SOURCE`, new headers turn `fscanf` into `__isoc23_fscanf`. The code now reads the numbers itself, and `BuildTest` also checks `giulia`, not only an executable.
    - **The memory of `CompilerRounds` is 5.0 % more, and only the longer source of the compiler is the cause.** For one source, the compilers of `main` and of this branch need the same memory: 518,168 and 518,480 kB. The row does not grow with the source: with 2.4 % more
      source it has 574,712 kB, and with 8.9 % more it has 543,908 kB. The moment of a search for free memory decides it.
    - **`giulia` has 17,888 bytes more:** about 5.2 kB of code for the text of started programs and for the end of the programs that a test leaves behind, 4.8 kB in the small run process and in texts, 2.3 kB in the tables of the file, and the rest rounds its parts up to whole pages.
    - **Five measures are more than 2 % worse than on `main`, and the owner approved the land with them on 2026-12-27.** The values are of the branch with the limit of 8 GB for the server and the repairs of the faults 208 and 221. The base is `main` before that limit,
      which itself makes each of the three files 4 or 8 kB larger:

      | Measure | `main` | This branch | |
      |---|---|---|---|
      | the size of `giulia` | 843,608 bytes | 861,624 bytes | +2.1 % |
      | the size of the file of Hanoi | 325,729 bytes | 333,921 bytes | +2.5 % |
      | the size of a file that only gives a number | 323,675 bytes | 331,867 bytes | +2.5 % |
      | the memory of `CompilerRounds` | 493,148 to 502,572 kB | 518,024 kB | +3.1 to +5.0 % |
      | the memory that a new instance has alone | 228 kB | 236 kB | +3.5 % |

      The cause of the last row is not measured. An instance now keeps the text for `stderr` apart, and it opens two pipes for the output of the programs of a request.

**Parts 3 to 5 wait.** On 2026-12-25 the owner decided that the JSON editor goes first, and work that it does not need stops after its land. The JSON editor uses parts 1 and 2: it asks the environment and starts `xrdb` and `xrandr`.

- [x] **Part 3: watched folders.** *Done when* a test changes, adds, renames and removes files, and gets the events of stock Julia.
  - [x] **The library:** `library/monitor.gl` has `FolderMonitor` with `wait`, `take!`, `isopen` and `close`, and `FileEvent` ([library.md](../../documentation/package/library/library.md#watched-folders)). `inotify_init1` and `inotify_add_watch` are calls of the C library, as for
    the connections ([decision 305](../../documentation/design/architecture-decisions.md#305-the-connections-are-code-of-the-library-and-not-names-of-call_system)), so `call_system` gets none of the two names above, and the part needs no new seed.
  - [x] **All monitors of a program share one open file of `inotify`,** which a line at the start of the program gives them, as the line for the log: `with(WATCH_PLACE => make_watch_place()) do` ([decision 306](../../documentation/design/architecture-decisions.md#306-all-monitors-of-a-program-share-one-open-file-which-its-start-gives-them)). The owner approved it on 2026-12-29. Linux gives a user 128 of these files at one time, the sum over all
    programs, and the explorer of the editor watches the opened folder and each folder shown in it. With one file for each monitor, a folder with 160 folders in it takes all of them, and no other program of the person gets a watch any more. Without the line, each monitor has a file of its own.
    *Rejected:* the list of the monitors in the run process, which needs no line, but new code in C, a new seed, and bytes in each executable.
  - [x] **One task at a time reads the file for all monitors,** and it waits for a second number of this file. The end of a monitor closes this number, so the task wakes up and the file stays open. No task runs in the background, so a monitor in an instance can wait for the next request.
  - [x] **A fact of stock Julia:** it reads the changes only while a task waits. So Linux joins equal changes that follow each other in the same way for both, and the test needs no wait for a time.
  - [x] **The tests:** [MonitorTest.jl](../../test/MonitorTest.jl) runs six cases in Giulia and in stock Julia and compares each line: 19 actions in a folder, one of them with 300 new files, the changes of the watched file or folder itself, the end of a monitor while three tasks wait, four monitors with a task for each, two of them of one folder,
    and the exceptions. The cases with several monitors run with and without a shared place. 200 watched folders use one file of `inotify`. A monitor in an instance gets the changes between two requests, and an executable writes the changes of a folder.
- [x] **Part 4: sockets.** *Done when* two tasks of one program send each other 100 MB through a port and through a path, and each error is that of Julia.
  - [x] **The library:** `library/pipe.gl` has the code that the pipe of a program and a connection share, `library/address.gl` the addresses, and `library/socket.gl` the servers, the connections and the search for the address of a name
    ([library.md](../../documentation/package/library/library.md#connections)). `getpeername`, `nagle` and `quickack` came with them, because a server of the editor uses them.
  - [x] **A change of the design:** the connections are code of the library, and `call_system` gets none of the seven names above ([decision 305](../../documentation/design/architecture-decisions.md#305-the-connections-are-code-of-the-library-and-not-names-of-call_system)). So an executable
    that opens no connection has no code for one, and the part needs no new seed.
  - [x] **A fact of stock Julia:** `close` waits until the writes of other tasks end. The pipes of part 2 closed at once and lost these bytes. Now both wait.
  - [x] **The tests:** [SocketTest.jl](../../test/SocketTest.jl) runs seven cases in Giulia and in stock Julia and compares each line: the bytes, the states, the prints and the exceptions. It also has 1,200 random addresses, the text of each error of Linux, a server and a client in an instance, and two
    executables beside a script of stock Julia.
  - [x] **The numbers,** on the computer of the owner on 2026-12-29. The time is the median of three runs of [the program of the test](../../test/SocketTest.jl): two tasks send each other 100 MB at the same time, through a port and then through a path, 400 MB in total.

    | Measure | Before | Now | Julia |
    |---|---|---|---|
    | the time to send the 400 MB and to add up the bytes | | 354 ms | 300 ms |
    | an executable that connects to a port, sends a line and reads the answer | | 406 kB | |
    | the same with the search for the name of a computer | | 527 kB | |
    | an executable that prints a text | 353 kB | 353 kB | |
    | an executable that reads a file | 453 kB | 458 kB | |
    | an executable that runs a program and reads its text | 557 kB | 566 kB | |
- [ ] **Part 5: the proof.** A random comparison with stock Julia: commands with values in them, exit codes, signals, pipelines, streams that close early, and connections between tasks.
  - [x] **The comparison is the kind `commands`** ([CommandsComparison.jl](../../comparison/CommandsComparison.jl)), because a kind `programs` exists. A round makes 18 random functions and runs all of them in an executable or all in an instance. Each action gives one line with its result, its end or its exception.
  - [x] **The faults, all repaired:** the comparison found 303, and the work on it found 304 and 309. After the repairs, 41 rounds with different seeds gave no difference. They have 738 random functions.
  - [x] **Three differences stay, and a round leaves them out:** `pwd` without a folder, because an instance runs in the folder of its store; a signal to a chain whose last program can end by itself before; and in an instance, a task that did not end at the end of the function (step 6).
  - [x] **A difference that no round compares:** when the write of an `IOBuffer` to a program fails, Julia also writes the warning `Process I/O error` to `stderr`. The exception is the same.
  - [x] **A race in a test of part 2:** `true` can end before it gets a small text, and then the write fails in both systems. `ProcessTest` compared the lines of the calls of this exception. This was red one time at GitHub, on 2026-12-29. Now the test takes both ends of a small write.
  - [x] **The measures** of [command-costs.gl](../../probe/command-costs.gl), on the computer of the owner on 2026-12-29. Other jobs used about half of its processors, so the times are rough. The table shows the range of four runs with two processors.
    Each run has the median of five starts of each system, by turns. The last column divides the time of Giulia by that of Julia in the same run.

    | Measure | Limit | Giulia | Julia | Giulia / Julia |
    |---|---|---|---|---|
    | a program that does nothing | 0.19 ms | 0.17 to 0.29 ms | 0.18 to 0.29 ms | 0.98 to 1.06 |
    | run a program and read its text | 1.0 ms | 0.79 to 1.92 ms | 0.80 to 1.83 ms | 0.89 to 1.06 |
    | a byte to another task through two pipes, and back | that of Julia | 2.1 to 3.5 µs | 2.4 to 4.0 µs | 0.85 to 0.88 |
    | the same through a path | none | 2.7 to 4.3 µs | 3.6 to 5.9 µs | 0.73 to 0.75 |
    | the same through a port | none | 4.7 to 7.5 µs | 5.9 to 9.3 µs | 0.78 to 0.81 |
    | two tasks send each other 100 MB, through a port and then through a path | none | 342 to 432 ms | 294 to 300 ms | 1.16 to 1.44 |

    The compile of the compiler by itself had the limit of 2 % more. `CompilerRounds` in `run-measures.jl exact` needs 18,101,538,370 instructions with parts 3 to 5, and its record has 18,175,335,127, so it is 0.4 % less.
    Parts 1 and 2 needed 0.02 % more for the same source, and 4.3 % more for the longer source of the compiler.
  - [x] **Large data between tasks is 1.16 to 1.44 times slower than in Julia.** For the 400 MB of the table, Giulia needs 379 ms of processor time and Julia 308 ms. About 265 ms of both are the loop that adds up the bytes.
    Giulia needs 43 ms more in the system: a read takes at most 32,768 bytes (`STREAM_PART_SIZE`), so there are about 13,000 reads, and Julia has about 6,000 with up to 100,003 bytes. The other 28 ms are in the program, where `memset` fills each new array for a read with zeros.
    So the likely cause is the size of a read. No larger size was tried.
  - [x] **A write that comes too late is rare in both systems.** When `true` gets a small text, it ended before the write in 42 of 6,000 runs in Giulia and in 9 of 4,000 runs in Julia.
  - [ ] **The two limits for programs,** 0.19 ms and 1.0 ms, need one run on a computer without other work. One of the four runs is inside both, with 0.17 and 0.79 ms. The other three are above both, and Julia is so too in the same runs.
  - [ ] **An open point, a proposal of the assistant: a read of up to 65,536 bytes in place of 32,768.** It aims at the 43 ms that Giulia needs more in the system for 400 MB, and the measure above shows whether it helps.
    Each stream keeps one array of this size from its first read until its end. So each pipe or connection that reads needs 32 kB more: 64 kB in place of 32 kB, and 3.2 MB more for 100 connections.
    It does not change the 28 ms for the zeros, because each part still gets a new array. The owner did not approve this step yet.

**What can go wrong:**

- **`SIGPIPE`.** It ends a process that writes into a pipe without a reader, and a program must get the error 32 and an `IOError` in place of it. The run process then ignores the signal, and only its own output keeps the end of today, so `./program | head` still stops.
- **A stream that another program also uses,** such as the terminal, must not change to a file that never waits. So `stdin` is read only after `:poll` said that it is ready, and only the pipes and sockets of the program itself get the flag.
- **The compile of a program that uses one command** brings the code of the library for it. Part 2 measures the size of an executable with one `run`, before and after.

## 23. Tasks between the requests: step 6 on one thread

**Status: the owner approved this design on 2026-12-25,** with its [five points](#five-points-that-the-owner-approved). Part 1 starts when part 1 of step 4 is on `main`. The base is older: the points 5 to 7 of
[section 2](#2-what-is-decided), and sections [10](#10-background-tasks-in-an-instance) and [11](#11-the-update-of-a-running-program). This section says how they work with one thread. The other points are proposals of the assistant inside of it.

```text
giulia evaluate work 'counts = Int[]'
giulia evaluate work '@async while true
    sleep(60)
    push!(counts, count_rows(table))
end'
{"outcome": "passed", …, "open_tasks": [{"task": 1, "function": "closure 1 of a request", "waits_for": "a time, in 60 s"}]}

giulia evaluate work 'counts'            five minutes later
{"outcome": "passed", "value": "[12, 12, 14, 15, 15]", …}
```

Today the second request fails with `1 task of the request did not end`. So a program that watches a folder, waits for a program or keeps a timer can not live in an instance.

### Why before the threads

**Changed on 2026-12-30:** the owner ordered the design of the threads first. The reasons below stay right: this step needs no threads, and it can be built before or after them.

The first order of this plan had step 5, the threads, before this step. But three things need only this step: the control of the tasks in [a copy](an-agent-works-on-a-copy-of-a-live-program.md), a program
that [a person starts](a-live-program-takes-a-changed-struct.md#37-a-program-that-a-person-starts), and `run(command; wait = false)` of step 4 in a request, because the library follows each such program with a task.
The two needs that step 6 names are on `main`: the instances, and the check of the values before an update. It also needs the wait for an open file, part 1 of [step 4](#13-the-steps).

One thread makes the step small. Only one task runs at each time, so each other task already waits in a list when a request makes its backup:

| In the backup, a task that | needs with one thread |
|---|---|
| computed | nothing. The request computes, and no other task can. |
| waits for a lock, a channel or a task | nothing. The list is in the memory of the copy. |
| waits for a time | nothing. The record has a time of a clock that the copy shares. |
| waits for an open file | nothing. `ppoll` gets the whole list at each wait, so the kernel holds no second state. |
| was inside a C function | nothing. A C function gives no other task a turn, so no request can start in it. |
| waits for the end of a program that the instance started | the exit code from the kernel ([below](#a-program-that-the-instance-started)) |

Step 5 adds the threads later, with the rows for a task that computes and for a task in a C function. The commands and the answers of this section stay.

### The line does not stop

**The instance is the first task of a run that does not end.** Between two requests it waits for its connection and for the server, in the same `ppoll` as each task that waits for a file. So the other tasks run on, and an instance
whose tasks all wait uses no processor time.

```text
 the line:   task 4, task 2, [the request]          the request stands at the end
             each of them runs until it waits
                                 │ the turn of the request
                                 ├─ fork: the backup, which stands still
                                 ├─ the code of the request. When it waits, the other tasks run.
                                 ├─ the print of the value, the end of the backup, the answer
             task 5, …           └─ the tasks of the request go on, and the instance waits again
```

- **A request stands at the end of the line,** as the line of a person in the REPL of Julia. So after `notify(changed)`, each task that it woke had its turn before the next request reads their result.
- **A request passes when its code ends,** also when its tasks go on. The field `open_tasks` names those that this request started, so an agent sees a timer that it forgot.
- **A request that fails takes no effect,** and this includes the tasks. The backup continues each task from the time of the copy. A task that the failed request started does not exist there. What a task did
  outside in between stays: it can write a file again, and bytes that it read from a pipe are gone.
- **The code of a request that asks the server** ([instance.md](../../documentation/package/runtime/instance.md#code-that-reads-and-changes-the-program)) holds the thread during the question, as each C function. A task that no request runs has no
  connection, so its question is an error. The tasks also stand still from the answer of a request with an edit until the word of the copy of the holder.
- **Each variable belongs to the requests.** A task keeps the list `counts`, and `push!` changes this list. But `total = total + 1` in a task changes the box that the task shares with its request, and the variable `total` of the instance
  got its value at the end of the request. This rule exists for closures today, and the answer of such a request can not show it. So the documents get an example with a list or a mutable struct.

### A task that computes

`@async` promises that a task gives way only when it waits, and the editor needs this promise. So a request waits for a task that computes, and it never stops one in the middle of a change. But an agent must be able to see and to stop
such a task:

- **While a task computes and no request runs,** a timer of processor time makes a check call the run process each 10 ms. The run process then looks at the connection.
- **These requests get their answer at the check:** the state, the list of the tasks, the end of a task, and `stop`. They read or change nothing that a function of the program can see.
- **Each other request waits for its turn,** and its limit runs. When the limit ends first, the request did nothing, and the answer names the task:

```json
{"outcome": "time_over", "reason": "task 3 computed for 10 s and gave no other task a turn: train!(Model)"}
```

- **The limit counts as today:** the processor time of the process and the time in which it waits. It starts when the request stands in the line.
- **A C function that does not come back** reaches no check. When no request runs and the instance gives no answer in 1 s, `giulia stop` ends it with `SIGKILL`.

### The list and the end of a task

```text
giulia tasks work
{"instance": "work", "tasks": [
  {"task": 1, "function": "closure 1 of a request", "started_by": "@async while true ⋯", "age": "5 min", "waits_for": "a time, in 12 s",
   "calls": [{"method": "closure 1 of a request", "expression": "sleep(60)"}]},
  {"task": 3, "function": "train!(Model)", "started_by": "start_training!(model)", "age": "2 min", "computes": true}]}

giulia tasks work --end 1
```

- **A task gets its number** when it runs for the first time or when an answer names it. No other task of the instance gets the same number again. The number is in the memory, so a backup and a copy have it too.
- **`waits_for`** is a time, a task with its number, a condition, an open file, or its turn. `calls` has the calls that wait, as the answer of a run in which each task waits for another one.
- **`--end` gives the task an `InterruptException`,** as `schedule(task, InterruptException(); error = true)`. A task that waits gets it at the end of its wait, and one that computes gets it at its check. Each `finally` runs, and `disable_sigint`
  delays it. The answer comes when the task ended, or after 1 s with the calls that still run. `all` stands for each task.
- **An agent needs this command here,** because a task that no variable holds has no other way to its end. `--hold` and `--continue` stay in step 4 of [the plan of the copy](an-agent-works-on-a-copy-of-a-live-program.md#33-the-tasks).

### What the next answer says

| Field | What it has |
|---|---|
| `open_tasks` | the tasks that this request started and that go on |
| `failed_tasks` | each task that failed since the last answer while no other task waited for it: its number, its function, the reason and the calls. The first 20, and the count of all |
| `task_output` | the text that the tasks printed since the last answer, with the bound of `output`. The text of the request itself stays in `output` |

- **The three fields are in the memory of the process,** so a backup has them as they were at the copy. An answer empties the last two.
- **A fault that is no exception,** such as a full memory or a limit of the language, ends the run today. In a task that the running request started, it still ends the request. In each other task it ends only this task, its `finally` does not run, and the
  task is in `failed_tasks`.
- **A program writes into one pipe for the whole process.** So its text is in `output` when a request runs, and in `task_output` else.
  The text stays in the pipe until the run looks at it, and the backup shares the pipe. So the instance empties the pipe right before each request, before the `fork`. Else a text from before the request comes into its `output`, and a
  text that a failed request took is gone for the backup.
- **`used_outside`** of section 10 is in the answer of a request that failed: what the tasks did outside after the copy. A note of each call that has an effect outside lies in memory that the process shares with its backup: the name of
  the call, its first text, and the task. The last 20 uses stay, with the count of all. The same list serves [the plan of the copy](an-agent-works-on-a-copy-of-a-live-program.md#34-the-outside-of-a-copy) later.

### A program that the instance started

The failed process was the parent of the program, and it is gone. So `waitid` gives the backup an error. Section 10 says that the task gets an exception. A test on 2026-12-25 with Linux 7.0 found a better way: the open file of the program
(`pidfd`) still becomes ready at its end, and `ioctl` with `PIDFD_GET_INFO` gives the exit code, 1.1 ms after the end, in three of three runs. The program had ended with 7, and the backup read 7.

- **`:waitid` asks the kernel this way** when the process is not the parent. So `wait(process)` works in the backup as if nothing occurred.
- **The kernel gives the code only after somebody took the end of the program,** which the first process of the system does. When no code comes in 1 s, or when the kernel does not know the question, the task gets the exception of section 10. An older Linux
  was not tested.

### An update beside tasks

An update takes its turn as each request, so every other task waits. It passes when three conditions hold:

1. **No value is old.** This check is on `main`, and it already follows the stacks of the tasks.
2. **No function that waits on a stack has another machine code in the newer program.** The instance gives the functions on the stack of each task, with the place of their code. The server compares each one with the code of the newer program.
3. **Each function that a task can reach has no error** in the newer program.

```json
{"update": "refused", "running_functions": [
  {"function": "watch_table(Table)", "task": 1, "changed": "count_rows(Table)"}]}
```

- **The update brings the new code of the tasks.** Today an update changes only the number of the program, and each request brings the code that it reaches. A task calls through the table and brings nothing. So this request has the code
  of each function that the tasks can reach, found as for a request: from the functions on the stacks, from the functions of the tasks, and from the types of functions that the instance can hold. The store has the code of each one that did not change.
- **Without an open task, an update is as today,** and brings no code.
- **A small function that the compiler copied into the loop** changes the code of the loop, so its edit refuses the update. `changed` names it. The agent writes `@noinline` before the small function, or ends the task and starts it again after the
  update. Part 5 counts how often this occurs with random edits.

### What stays closed

- **`copy-instance` and `exchange-instances` are refused** while one of the instances has an open task, and the answer names the tasks. A copy would do their work a second time. Step 4 of the plan of the copy opens both, with tasks that are held.
- **`giulia stop` runs no `finally`,** as the end of a program in Julia. An agent that needs it uses `--end all` first.
- **An instance with `--no-backup`** keeps what a failed request changed, as today. The tasks that this request started get an `InterruptException`, and the others go on.

### Five points that the owner approved

| | Proposal | Rejected |
|---|---|---|
| 1 | **Step 6 comes before step 5,** for tasks on one thread. It changes the order of this plan. Step 5 adds its two rows to the table of the backup. | The order of today. The copy, the program of a person and `run(…; wait = false)` in a request then wait for the threads, which none of them needs. |
| 2 | **The limit of a request counts all that the process does since the request stands in the line.** Section 10 counts only its own tasks. | The rule of section 10. Then a request beside a task that never waits has no limit, and its agent waits for ever. The cost of the proposal: a slow neighbour can end a good request, and `--time` gives it more. |
| 3 | **An instance with an open task has no pause of one hour.** It lives until `giulia stop`, as a copy does. `giulia instances` shows the number of its open tasks. | The pause also ends it. A simulation that computes overnight is then gone in the morning. The cost of the proposal: a forgotten timer keeps its instance. |
| 4 | **A crash between two requests loses the instance,** with all its variables. A C function, a fault of Giulia or a kill from outside can cause it, and an exception never does. When a signal such as `SIGSEGV` ends the instance, it first tells the server which task ran, so the next answer can name it. An agent that fears a crash makes a copy before it starts the tasks. | A backup that stays between the requests. Each page that a task writes then exists two times, and the way back would drop hours of work of the other tasks. |
| 5 | **`giulia tasks` with its list and `--end` comes in this step.** The plan of the copy has it in its step 4, and keeps `--hold` and `--continue`. | The command comes later. Until then nobody can end a task that no variable holds, but by the end of the instance. |

### The parts of step 6

The number is fixed. Each part ends with green tests, the documents up to date and one commit. A part comes to `main` alone, and each land needs the word of the owner. All parts wait for part 1 of step 4 on `main`.

- [ ] **Part 1: the line goes on.** The wait between two requests, the turn and the limit of a request, `open_tasks`, `failed_tasks`, `task_output`, the pause, and the refusal of a copy.
  *Done when* the example of this section works, each row of the table of the backup but the last one has a test, and a request beside a task that computes ends with its reason.
- [ ] **Part 2: the list and the end.** `giulia tasks`, `--end`, the look at the connection during a computation, and the `stop` that always ends.
  *Done when* an agent finds and ends a task in each state of `waits_for`, and one that computes in a loop without a call.
- [ ] **Part 3: the outside.** `used_outside`, and the end of a program in the backup. The second half needs part 2 of step 4.
  *Done when* the answer of a failed request names each use, and a backup gets the exit code of a program that ends before the failure, after it, and by a signal.
- [ ] **Part 4: the update.**
  *Done when* a task that waits in a loop calls the new code of a function right after an update, and each refusal of this section has a test.
- [ ] **Part 5: the proof.** The comparison `instances` gets tasks. The REPL of Julia runs the tasks of a line between the lines too, so the variables and the order must be equal. Its client sends the next request when all
  tasks wait. Then the fourth part of the proof of section 14, with failures and kills at random times, and these measures:

| Measure | Limit |
|---|---|
| a request to an instance without tasks, against `main` before this step, in instructions | 1 % more |
| the processor time of an instance whose 20 tasks wait for an hour | 10 ms |
| from the failure of a request to the moment when 20 tasks continue in the backup, 150 MB (measure 4 of section 14) | 20 ms |
| the answer of `giulia tasks` beside a task that computes | 50 ms |
| an update with 20 open tasks, after an edit of one function that they call, with the compile | 100 ms more than without tasks |

The limits are proposals of the assistant, and nobody measured them yet.

### What the design did not check

- **The stacks between two requests.** The first task has the stack of the run, and `call_function` sets its state at each start. The design needs a start that keeps the other tasks. Part 1 begins with this change, because each other part stands on it.
- **The interfaces of step 4.** The commands are not on `main` yet. Their list of the programs that run and their two pipes are for each process, and the backup has both. Part 3 looks at them again with the session that builds them.
- **The number of a process is not safe in a backup.** The system can give it to another program after the first process took the end of the old one. So code that ends a program in a backup sends the signal through the open file of the program
  (`pidfd_send_signal`), as `kill` of the library does.

## 24. Threads: step 5

**Status: a design in text. Nothing of it is built.** The owner ordered it on 2026-12-30, before step 6 is built. On the same day the owner decided [how many threads a program has](#how-many-threads-a-program-has) and [a task on one given thread](#a-task-on-one-given-thread),
and ordered the build of [part 1](#the-parts-of-step-5). All other points below are proposals of the assistant, except where they name the owner. The parts 2 to 8 wait for the open arenas on `main`, and each of them needs a new word of the owner.

```julia
function count_all_words(paths::Vector{String})::Int
    tasks = [Threads.@spawn count_words(path) for path in paths]     # on each free thread of the program
    total = 0
    for task in tasks
        total += fetch(task)::Int
    end
    return total
end
```

Today the reader refuses `@spawn`, because all tasks of a program share one thread. After this step, `giulia run main --threads 8` counts the words of eight files at the same time, and the result is the same with each number of threads.

- **What a thread owns** comes from [memory with threads](../../documentation/design/memory-with-threads.md). This section only says how the run process and the code do it.
- **The first user is the compiler.** [The probe of the check with many threads](the-processors-share-the-answers-of-a-check.md#43-threads-after-the-new-order-of-the-memory) needs threads that compute, and neither pools nor tasks that change
  their thread. So parts 2 and 3 are all that it needs, and its numbers can still change the parts after them.

### How many threads a program has

**The owner chose way A on 2026-12-30:** without an option, a program has the threads of Julia. Before, section 5 said that it has one. This was right for older versions of Julia. Since version 1.12, Julia without an option has two threads: thread 1 runs the first task, in the pool `:interactive`, and
thread 2 runs the tasks of `@spawn`, in the pool `:default`.

```julia
task = Threads.@spawn compute_layout(document)     # 2 s of work
while !istaskdone(task)
    draw_frame()                                   # one thread: the window stands still for 2 s
    sleep(0.016)
end
```

| | Way | Price |
|---|---|---|
| **A, chosen** | As Julia: `--threads 1,1` is the default. A thread starts when a task needs it, so a program without `@spawn` has one thread. | A program that forgot a lock can give a wrong result without any option, or break its memory and stop, as in Julia. |
| B | One thread until somebody gives `--threads`. | A program behaves in another way than in Julia. |

**With each way:**

- `--threads 8`, `--threads 8,2` and `--threads auto,2` have the meaning of Julia: the threads of `:default`, and then those of `:interactive`.
- `giulia run` and `giulia build` take the option, and `build` writes the numbers into the file. The variable `GIULIA_THREADS` is stronger. `--search-threads` and `GIULIA_SEARCH_THREADS` are the model, and they stay.
- An executable of the editor gets `--threads auto,2` at its build. Then its loop and each tool call have an interactive thread of their own, and the editor does not start itself again with more threads, as it does in Julia.

### What a thread, a task and the process own

| Owner | What it owns |
|---|---|
| a thread | its machine, with the word of the checks and the room for new values; its [marks](#how-the-code-finds-its-thread); the memory that gets the new values now, and the room of the common memory that waits while an arena gets them; a small supply of free records for blocks and arenas; the chain of the new pages during a `make_beside`; the common copies of the texts; the scoped values of now; the small tables of the last answers, such as the near rows; the last fault, and the message of the last `parse` that failed; the stack for its signals; the timer of its limit |
| a task | its stack; the handler, the active declarations and the records of the measures; the changes of its `with`s; its touched values; the state of its random numbers; the open blocks of `run_in_arena`, and the count of the bytes that it took; [its storage](#the-storage-of-a-task); its thread or its pool |
| the process | the pages and the values of the common memory; the program table and the code; the tables of the selections, the symbols and the made types; the constants; the lists of the tasks; the open files |

**A switch does what it does today,** between the machine of the thread and the record of the task. A task in an arena takes its room along. A task outside of an arena leaves the room with the thread.

- **The count of the bytes goes with the task,** because each open block compares it with the count at its start. The count of the whole run is the sum of all tasks.
- **The supply of free records** is there because each `run_in_arena` takes one record for the block and one for the arena, and the compiler opens an arena for each question. A common list would need a lock at each of them.
- **At a stop, the run process ends the room of each thread,** also the room that waits. The search reads from the entry of a page how far its values go.

### How the code finds its thread

Today the code gets the address of the program table, and the entry 0 of the table is the machine. All threads share this table.

**The register GS holds the address of the table of the thread.** Linux programs do not use this register on x86-64. The run process sets it one time for each thread, with one call of the system.

```text
 GS of thread 1  ──>  the program table          … marks of thread 1 │ machine 1 │ slot 1 │ slot 2 │ …
 GS of thread 2  ──>  a table of its own         … marks of thread 2 │ machine 2 │
```

- **The code reads the address of the machine from the entry 0 of the table of the thread,** in place of the program table. All other code stays, also the argument with the program table. So a program with one thread uses the same memory as today.
- **A task that goes on with another thread finds the new machine,** because the code reads the entry at each use. LLVM does not keep it over a call that can write memory, and each call that can switch the task writes memory. In the run process, a function
  must read the machine again after a switch. `finish_switch` of [Task.c](../../runtime/Task.c) is the first such place.
- **The marks are those of the thread.** Each function writes a 1 into the byte of its slot when it starts. With common marks, two threads that call functions take the same memory from each other at each call. At the end of a test, the run process joins the marks of all threads.
- **The server reads the marks of its own thread.** The compiler clears the marks, computes an answer and copies them, so the record of the answer names the functions of the compiler that ran. `get_marks` of [Server.c](../../runtime/Server.c) gives one address for the
  process today. An answer of thread 2 would then get the marks of thread 1, and the store would be wrong without a message. So `get_marks` gives the address of the thread that calls it, and each worker of the compiler asks for
  its own. A worker is a task that stays on its thread. It never waits for another task inside a question, so the marks of two questions do not mix. This is [a rule of the check with many threads](the-processors-share-the-answers-of-a-check.md#43-threads-after-the-new-order-of-the-memory).
- **Only for x86-64.** Giulia runs on no other processor now ([section 16](#16-not-in-this-plan)). ARM64 has one register of this kind, and the C library uses it. There, the code would keep one of the general registers free for the table, and a switch of
  tasks would write it. Nobody measured this.
- **A traced run has two programs on one thread,** so it writes GS when it goes from the one to the other. A call from the process of Julia into the code writes it too.

**What it costs.** Small programs in C measured the forms on 2026-12-30, on a computer with much other work. Each number is the median, in ns. They are not in the repository. Part 2 brings them into `probe/`.

| Work, with one thread | Today | GS leads to the table of the thread | Each word through GS |
|---|---|---|---|
| a call of a small function with a check | 0.82 | 0.83 | 1.63 |
| a new value of 24 bytes | 3.31 | 3.25 | 3.25 |

| A call that writes one of 32 marks | 1 thread | 2 threads | 4 threads |
|---|---|---|---|
| no mark | 0.83 | 1.08 | 1.18 |
| common marks, as today | 1.21 | 7.08 | **26.43** |
| common marks, written only when the byte is 0 | 0.85 | 0.83 | 0.94 |
| marks of the thread | 0.84 | 0.84 | 1.06 |

**Rejected:**

- **A program table for each thread.** The calls of a task that waits have the address of the table in their frames. When the task goes on with another thread, they use the machine of the old one.
- **The machine as an argument of each function.** It has the same fault.
- **Each word through GS.** One instruction less, but the processor then waits longer between the write of the word and its next read.
- **Common marks that a function writes only when the byte is 0.** They are as fast, but each function gets a read and a branch. This is the second choice when the marks of the thread bring a problem.

### The stop of all threads

A search of the common memory and a copy of the process need all threads at a known place. The thread that needs the stop does this:

1. It takes the lock of the stop. A thread that waits for this lock counts as stopped.
2. It sets a common sign, and writes 0 into the word of the checks of each thread, again and again until the thread stops ([section 6](#6-the-stop-of-a-thread)).
3. It waits until each thread is at a check, starts to take a page for new values, is inside a C function, or has no task that runs.
4. After the work it takes the sign away, and all threads go on.

**A thread counts as stopped only where a search can start today.** A thread that waits for a lock of the run process does not count, except at the lock of the stop. For example, the copy of a value into another memory takes a page in the middle of its work, and no
value can move until it is ready. Such a wait is short, because a thread that holds a lock never waits for a stop.

**A C call has two signs around it.** Before the call, the thread writes its stack pointer and the six registers that a C function keeps, and says "I am outside". After the call, it says "I am back" and looks at the common sign. If a stop lasts, it waits. The
compiler writes this code in the small function around each C function. Today LLVM puts this small function into each place that calls C, so part 2 also counts the size of the code. The first half has to be exact: each address that only a register holds must be in the memory that the search reads.

**The arguments need one more step.** In `write_text(make_text(5))`, nobody uses the text after the call. LLVM then has its address only in the register of the argument, and C can write over this register. Today no search runs during a C call, so this does no harm. With
threads, the search of another thread can free the text while C reads it. So the code also writes each argument that is an address into its frame, and keeps it there until the call ends. This is enough for `pointer(array)` too, because the search takes each word that
points into a value. Nobody measured this write.

| A C call | Time |
|---|---|
| without the signs, as today | 1.64 ns |
| with the signs, when the thread that stops the others calls `membarrier` of Linux | 1.85 ns |
| with the signs and a barrier of the processor in each call | 5.51 ns |

`membarrier` took 1.2 µs with three other threads that compute. A stop calls it one time, so the C calls pay nothing for the barrier. The waits inside the run process have the signs too, such as a write into a full pipe.

**The stopped threads do the work of the search.** Today a long search starts helpers. With this step, the stopped threads are the first helpers, and the search starts new ones only when fewer threads stand still than it can use. So 8 threads that compute never
become 16. The largest number of the threads of a search stays that of today.

**One search runs at a time, also a search of an arena.** The state of a search is one for the process today, so two arenas can not have their searches at the same moment. A thread whose arena needs a search waits for the other search, and it counts as stopped. The
design of the arenas promises searches at the same time. This needs a state for each search, and it is work on the search, so it belongs to [the plan of the memory](a-task-has-a-memory-of-its-own.md). No step has it yet.

**In part 3, a search of an arena also stops all threads.** It changes the limit of the common memory and the list of the pages while it runs, and a thread that takes a page reads both. [Memory with threads](../../documentation/design/memory-with-threads.md) says that
only the search of the common memory stops all threads. This is right only after each search has its own state. Part 3 measures how long the threads stand still because of it.

**The border to that plan:** the start and the stop of the threads belong to this step. The search, the arenas and the pages belong to that one, and its agent reads each change there before it lands.

### What two threads write

- **A new page** comes from one list with a lock. A page holds many values, so a thread takes this lock seldom.
- **A reference to a new value.** Another thread must never see the reference before the content of the value. So each write of a reference has the order `release`, as in the code of Julia. On x86-64 this is the same instruction.
- **The number of `objectid` and the sign that C has the address** are atomic writes into the value.
- **The entry of a page** says which memory has the page. A join must be one atomic write, which each other thread sees before it can get a value of the arena. Today it is two writes, and part 3 needs one. A read of the entry can write the same new number a second time, which does no harm.
- **The tables of the process** are the selections, the symbols and the types that a run makes. A read takes no lock: an entry is complete before its first word says that it is there. A new entry needs the lock of the table. A table that grows leaves
  the old one until the next stop of all threads. The small tables before them belong to each thread, because their rows have more than one word. The list of `fix_address!` only has a lock.
- **A constant** such as `const WHITE = compute_color()` gets its value at the first use. Two threads can compute it at the same time, and the first value counts for both. The computation has no effect and gives the same result, so nobody sees this. No thread waits for
  the other one, because two constants that need each other would then wait for ever.
- **Code that comes late** has one request for each function, and all threads that need the function wait for it.
- **The locks of the run process have one order,** and a thread that holds one never waits for a stop. Part 3 writes the order into the document of the memory.

### The line of the tasks

**One lock for all lists:** the line of each thread, the line of each pool, the tasks that sleep, the tasks that wait for a file, and the lists of the conditions.

- **A bound task** stands in the line of its thread. A task of `@async` is bound to the thread of its maker, and from then on the maker is bound to it too, as in Julia. **A free task** of `@spawn` stands in the line of its pool, and each thread of the
  pool can take it, also after a wait.
- **A thread whose task waits** takes the lock, puts the task into its list, takes the next task, and switches. The next task gives the lock back. So no other thread can take a task before its registers are on its stack.
- **A thread without a task** goes to a small stack of its own and looks for a task for 0.1 ms, as in Julia. Then it sleeps. One of the sleeping threads waits in `ppoll` for the files and the first time of a sleeper. The others wait for a word of Linux
  (`futex`).
- **Who wakes a thread:** a task that comes into a line wakes one thread that can take it. An open file of the process (`eventfd`) ends the wait of the thread in `ppoll`.
- **When all tasks wait for each other,** no thread has a task, none is in a C function, and nobody sleeps or waits for a file. The run then ends with the reason of today.

**Why one lock:** the probe of step 1 has this form, and it holds both limits of [section 14](#14-the-proof-and-the-measures): 0.48 to 0.54 µs for a task of `@spawn`, and up to 1.4 µs for a task on
a given other thread while other work ran, with a limit of 1.5 µs. **Rejected for now:** a lock for each line, as in
Julia. The start of 10,000 tasks would cost less, but a switch between two threads then needs more than one lock. Part 4 measures again, and it changes only the run process.

### Locks, conditions and channels

They stay code of the library, on atomic values and on `Base.Condition`.

- **`Base.Condition` belongs to one thread.** Another thread gets a `ConcurrencyViolationError`, as in Julia. `Threads.Condition` is for all threads, and its user holds its lock.
- **`ReentrantLock` gets an atomic word:** free, taken, or taken with a task that waits. A free lock costs one atomic step. Else the task tries again 40 times, as today, and then waits in the list.
- **No wake can be lost.** Between the look at the word and the wait, the other thread can give the lock back. So the library gets one function of the run process that puts the task into the list only while the word still has a value. Linux does the same for
  threads (`futex`).
- **`Channel`, `Event`, `Semaphore`, `Timer` and the streams** get the lock that they have in Julia. One call of `print` writes its text as one piece.

### Atomic values

```julia
mutable struct Progress
    @atomic count::Int
    @atomic state::Union{State,Nothing}
end

@atomic progress.count += 1                  # one step, also with eight threads
state = @atomic progress.state
```

- **`Threads.Atomic{T}`** with `[]`, `atomic_add!`, `atomic_sub!`, `atomic_cas!`, `atomic_xchg!` and their neighbours, for the types that Julia allows.
- **`@atomic` for a field** (the owner, 2026-12-24): the read, the write, and the forms `+=` and `@atomic max(object.field, value)`. `@atomicswap`, `@atomicreplace` and `@atomiconce` come too, because a lock needs one of them. The words for the order, such as `:acquire`,
  have the meaning of Julia.
- **The field has at most 8 bytes:** a number, a `Bool`, or a reference. The four fields of the editor are references. For a larger field, Julia uses a hidden lock. Giulia refuses it with a message until a program needs it.
- **A list that only grows at its end** needs no atomic elements. A task writes the entry, and then the atomic count. A reader reads the count first.
- **A table with a hash** gets its entries at any place, so its readers need atomic elements. Julia has them: `list = AtomicMemory{Int}(undef, 8)`, with `@atomic :monotonic list[index]` for a read and a write. On x86-64 this is the same instruction as today. They come in part 4.
  The probe of the check can use a plain read of a number of 8 bytes before that, which gives the old or the new number on this processor. This is no promise of the language.

### A task on one given thread

**The owner chose way A on 2026-12-30.** The editor runs a tool call on a thread of its own, so that the window goes on. Julia has no public function for it, so the editor calls a C function of the inside of Julia:

```julia
task = Task(work)
task.sticky = true
ccall(:jl_set_task_tid, Cint, (Any, Cint), task, thread - 1)
schedule(task)
```

| | Way | Price |
|---|---|---|
| **A, chosen** | Giulia takes these lines. `Task` gets the field `sticky`, and the library gets `Threads.threadpooltids` and `Threads._spawn_set_thrpool`. The run process has a function of its own with the name `jl_set_task_tid`. | One name of the inside of Julia. A `ccall` of each other `jl_` function stays an error. |
| B | The converter writes a call of a function of Giulia in their place. | One more replacement, and [the converter](the-converter-is-a-tool-of-giulia.md) wants to have none. |
| C | The editor changes. | Julia has no other way, so a tool call loses its thread. |

**What the functions of the editor then answer.** The code of the editor gave these answers in stock Julia 1.14 on 2026-12-30:

| Threads | `:interactive` | `:default` | The place of a tool call |
|---|---|---|---|
| `1,0`: Giulia before this step, and an instance | none | 1 | the loop itself, so the window waits for it |
| `1,1`: the default of way A above | 1 | 2 | a free thread of `:default`. The editor writes its notice that the call can wait behind long work. |
| `3,2`; the executable of the editor gets `auto,2` | 1, 2 | 3, 4, 5 | thread 2, without a notice |

### The storage of a task

**The owner chose on 2026-12-30 that the library gets `task_local_storage` with the meaning of Julia:** a new task starts with an empty storage. This replaces the sentence of [section 20](#20-the-tasks-on-one-thread-part-2-of-step-2) that its five uses in the editor become
scoped values.

```julia
task_local_storage()[:key] = 1
fetch(@async haskey(task_local_storage(), :key))     # false
```

The storage is a dictionary in the object `Task`, which the first use makes. Only the task itself reaches it, so it needs no lock, and it goes along when the task changes its thread. So it needs nothing of the threads. But `Task` is a type of the compiler, and only the
compiler can give it the field `storage`. So the storage needs a new seed, as `sticky` does.

### The warning about shared state

[Fact 8](the-summary-of-a-method-holds-its-facts.md) says that a method shares no value that can change. The compiler looks at the code of each task of `@spawn`. When the task can reach a value that another task can change, the answer has a warning with the place of the
`@spawn` and the value. The warning blocks nothing.

- **No warning** for a value that can not change, an atomic field, a value that only this task reaches, and a table that only grows.
- **A warning also for a right program with a lock,** because the compiler can not see which lock belongs to which value (the owner accepted this on 2026-12-26 with [the design of the memory](../../documentation/design/memory-with-threads.md)). The word `never_races` of that design
  will take it away. It comes with the loans, and not in this step.

### A test with `@spawn`

**A test behaves as a run with `--threads 4,1` whose threads take turns on one thread of the system.** So the result depends on no machine, and it is always one that Julia can give.

- **A turn ends** when the thread has no task that can run, or after 10,000 checks. Then the next thread with a task comes, in the order of their numbers.
- **A task of `@async` never gives way to a task of its own thread without a wait.** This is the rule of [section 21](#three-changes-of-the-approved-plan). New is that the first task gives way to the tasks of `@spawn`, so `while !istaskdone(task) end` ends.
- **A read of an atomic value counts as a check,** and so do `istaskdone`, `isready`, `isopen` and `islocked`.
- **A test without `@spawn`** has the order of today, so its kept result stays right.
- **`giulia test main --threads 4`** uses real threads and the real clock, and keeps no result (decision 11).

### The end of a run, and a stop

- **The run ends with the first task,** as in Julia. No thread waits for the others.
- **A fault that no `catch` takes** can come on each thread. The thread keeps the fault, stops the others, and thread 1 ends the run with it.
- **Ctrl-C** gives the first task its exception, on each thread where it is. An exception for another task (`schedule(task, …; error = true)`) also reaches a task that computes, at its next check.
- **The time limit** counts the processor time of each thread alone, and the first thread that reaches it ends the run. So a limit of 10 s has the same meaning with one thread and with eight.

### What keeps one thread

- **An instance,** until step 6 gives its tasks a life between the requests. A copy of the process has only one thread, and step 6 has the rows for a task that computes and for one in a C function. Until then `@spawn` works there as with `--threads 1,0`.
- **A traced run and a profile of a test,** because a test has one thread.
- **A copy of the process** starts with the thread that made it, and the others start again when a task needs them. A copy waits until no other thread has a task that computes. So the server can make its copies after the last `fetch`, also when its threads still sleep.

### The parts of step 5

The number is fixed. Each part ends with green tests, the documents up to date and one commit. Each start and each land needs the word of the owner. The parts 2 to 8 wait until the open arenas and two more branches are on `main`, which part 2 names.

- [x] **Part 1: the names, with one thread.** *Built on 2026-12-30 on the branch `task-storage`; it is not on `main` yet, and its seed is not made.* `task_local_storage`, `Threads.@spawn` as a task of the one thread, `threadid`, `nthreads`, `threadpool`, `threadpooltids`, `sticky` and the two functions of [the given thread](#a-task-on-one-given-thread), `Threads.Atomic`, and `@atomic`.
  All answers are those of Julia with `--threads=1,0`. **The owner ordered it on 2026-12-30.** It waits for no other branch, and it comes in one land with one new seed.
  *What it has of `@atomic`:* the field, the read, the write, an update such as `+=`, the words for the order, and `@atomicswap`. The test functions of Julia need the last two, so they came here on 2026-12-31 and not with part 4. With one thread, each order
  gives the same machine code. An order that does not fit its use is an error of the edit. In the check, an `@atomicswap` that gives a value is four steps: the object, the new value, the read and the write. The tree of the text keeps it as one form, so part 4 can make one step of it.
  `@atomic max(object.field, value)`, `@atomicreplace` and `@atomiconce` come with part 4, where a lock needs them.
  *An update is a form of its own in the tree.* `@atomic object.field += 1` and `@atomic object.field = @atomic(object.field) + 1` do the same with one thread, and not with two: another task can write between the read and the write of the second one. So a later part can
  make one step of the update, and no saved program must change.
  *The call for a given thread* takes `Cint` and `Int32`, because the converter writes the second name.
  *The names* stand without `Threads.` before them, as `threadid()` and `Atomic{Int}(0)`, until [the namespaces](a-name-belongs-to-a-namespace.md) come. Only `Threads.@spawn` has it.
  *What it brings:* the converter of the editor writes functions of its own today, because these names are missing. 3 of them put a task on a given thread, and 8 are there only because Giulia has no storage of a task. All 11 go away, and so do the rule that makes
  `@async` from `@spawn` (`has_one_thread`) and the converter's own form of `Threads.Atomic`.
  *Done when* each name gives the result of stock Julia, and the converter has none of these left.
- [ ] **Part 2: the code for threads, with one thread.** The table of the thread, the marks of the thread with `get_marks`, the signs around a C call, the order of the writes, and one record in the run process for all that a thread owns. No second thread starts.
  *Needs* three branches on `main` first, because they change the same files of the compiler and of the run process: the open arenas (`memory-joined`), the code that comes late (`late-code-for-each-test`), and
  [new code in a program that runs](a-program-runs-new-code-in-its-own-process.md) (`new-code-in-a-program`).
  *Done when* all tests pass. **If a measure of a program with one thread gets more than 2 % worse, the plan stops for a decision of the owner.** This is also the limit of the probe of the check.
- [ ] **Part 3: threads that compute.** The start and the end of a thread, the stop of all threads, the search with the stopped threads, the tables of the process, `fetch` and `wait` for a task of another thread, a lock with a short wait, and the numbers of the probe: how
  often and how long all threads stood still, and how long they waited for locks. Each task stays on its thread, and `Task(f, size)` of Julia sets the size of its stack.
  Each `@spawn` starts a thread until the number of `GIULIA_THREADS` is there. The server sets the number with a function of the run process. The option and the default come in part 5.
  *Done when* random programs whose tasks compute and share values under a lock give the result of stock Julia with 1, 4 and 16 threads and a search at each 100th check, and the check of the C compiler for races finds nothing. A function that runs only on thread 2 has its mark there, and not in the marks of thread 1. A C function that waits still finds the content of its arguments after a search of another thread. Then the probe of the check can run on a branch.
- [ ] **Part 4: tasks that wait.** The lists with their lock, free and bound tasks, the locks, conditions and channels, the atomic elements of `AtomicMemory`, the clock, the files, programs and sockets, Ctrl-C, and the end of a run.
  *Done when* each test of the tasks and of the streams also passes with 4 threads, and the measures 1 to 3 of section 14 hold.
- [ ] **Part 5: the number of the threads.** `--threads` for `run` and `build`, the default, and the pools.
  *Done when* the functions of the editor that choose a thread give the answers of the table above.
- [ ] **Part 6: the tests.** The turns, and `giulia test --threads`.
  *Done when* 1,000 random programs with `@spawn` give the same result and the same order in 10 runs each, half of them while other work takes all processors.
- [ ] **Part 7: the warning about shared state.** *Done when* each way in which a task gets a shared value has a test, and the count of the warnings in the editor is in this plan.
- [ ] **Part 8: the proof.** The second part of the proof of section 14, and the measures below.

### The measures of step 5

The limits are proposals of the assistant. Those with "section 14" are there already.

| Measure | Limit |
|---|---|
| a program with one thread, against `main` before part 2, in instructions and in bytes of its code | 2 % more |
| start of a task of `@spawn` and the wait for it | 1.5 µs (section 14) |
| a free lock | 12 ns (section 14) |
| the stop of all threads, 4 threads that compute | 1 ms (section 14) |
| 8 threads that each call small functions and make no value, against one thread that does it alone | 1.2 times the time |
| 8 threads that compute, and a search: the threads of the process that run | 8 |

### What the design did not check

- **The size of the code.** The write of a mark has 2 bytes more through GS, and the read of the machine 6 bytes (calculated). Part 2 counts what this gives for a whole program.
- **Which races break the memory of a program.** One task reads an array while another one makes it shorter. In Julia this can end the process. Part 3 lists which races can only give a wrong value, and which ones can break the memory.
- **A C library that calls the program on a thread of its own.** No program can do this before `@cfunction` ([section 8](#8-c-code-that-calls-giulia)).
- **`giulia run` takes an edit while the program runs.** With more threads, it needs the stop of all threads and the check of section 11. Part 5 looks at it.
- **A `with` value of an open arena that a new task takes over.** It must lie in the common memory. Nobody looked if the code of today does this.
