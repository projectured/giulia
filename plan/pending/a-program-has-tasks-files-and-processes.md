# A program has tasks, files and processes

> **Status (2026-12-17):** the owner decided its main points in a discussion on the same day and asked for this plan. It waits for the approval of the owner. No step is done. It is the last of
> five language plans for the port of the projectured editor. The steps start after the steps of other plans that section 13 names.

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
| 2 | A thread checks for a stop at the start of each function, in each loop, and when it takes memory. A short loop without calls checks after each 1,024 passes. |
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

All other choices in this plan are proposals of the assistant.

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
| tasks | `@async`, `@spawn`, `Threads.@spawn :default`, `wait`, `fetch`, `istaskdone`, `current_task`, `yield`, `errormonitor`, `@sync` |
| tasks that wait for each other | `ReentrantLock`, `lock`, `@lock`, `Threads.Condition`, `Base.Event`, `Channel` with `put!`, `take!`, `close` and `bind` |
| atomic values | `Threads.Atomic`, `@atomic` fields |
| time | `time`, `time_ns`, `now`, `sleep`, `Timer`, `timedwait` |
| a stop | `schedule(task, InterruptException(); error = true)`, `disable_sigint` |
| files | `open`, `read`, `write`, `close`, `readdir`, `mkpath`, `rm`, `cp`, `mv`, `stat`, `mktempdir`, `watch_folder`, `watch_file` |
| processes | `` `git status` ``, `run`, `open`, `pipeline`, `wait`, `kill`, `success`, `stdin`, `stdout`, `stderr`, `ENV` |
| sockets | `listen`, `accept`, `connect`, for addresses of the network and for paths |
| random numbers | `rand`, `Random.seed!`, `Xoshiro`, with the numbers of Julia |
| C code that calls Giulia | `@cfunction(f, Cint, (Ptr{Cvoid},))` |
| only in Giulia | `allow_outside!(reason)`, section 9 |

As in plan A, a function of the library comes in when a program needs it, as our own simple code. The generator of the random numbers is a hard part, so it is a copy from Julia with its notice.

**The rule stays:** each accepted program gives a result that stock Julia can give. With threads, Julia can give more than one. There are two differences in what a program can do:
`schedule` with an `InterruptException` also stops a task that computes, and `allow_outside!` does nothing in Julia.

## 5. Tasks and threads

- **A task has a stack of its own** in the memory of the process. It reserves 4 MB of addresses, and it takes memory only for the pages that it uses. The page behind the end is closed, so a full stack gives the
  exception of plan C. A new task gets the stack of one that ended.
- **The number of threads** comes from `--threads`, as in Julia, and it is 1 without it. The pools `:default` and `:interactive` work as in Julia.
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

- **A check reads one word of memory.** When it is not 0, the thread saves its registers on the stack of its task and calls the run process.
- **Four things set the word:** a search for free memory, the copy for a backup, the check before an update, and a stop of a task.
- **The compiler places the checks from the text of the function,** and not LLVM. So the code for the report of a fault has the same checks as the normal code.
- **A thread that calls C** first writes the end of its stack to a known place. From then on, it counts as stopped. The search sees all values that the call got, because they are on the stack of the caller.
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

- **The order.** All tasks of a test run on one thread, also those of `@spawn`. The tasks that can run stand in a line. The first one runs until it waits, ends or calls `yield`, or until it passed 10,000 checks. Then it goes to the
  end of the line. The number of the checks depends only on the program, and never on the machine or its load.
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
    allow_outside!("starts git")
    return occursin("On branch", read(`git status`, String))
end
```

Without the first line, the test fails:

```json
{"test": "test_git_status()", "outcome": "failed",
 "outside": {"use": "starts the program git", "function": "test_git_status()", "expression": "read(`git status`, String)"}}
```

- **After `allow_outside!`,** the test has the real clock, processes, the network, environment variables and writes to each folder. It runs each time, and the answer counts these tests. Its tasks still run in the fixed order.
- **A call of `allow_outside!` in a function that a test calls** works the same way. So the store sees from the run itself if a result can be kept.
- **A C function of the program** is the outside too, if it has no declaration that it depends only on its arguments ([decision 9](../../documentation/design/design-decisions.md#9-a-library-is-a-definition)). Today, such a
  test runs each time and nobody says so. With this plan, it needs `allow_outside!` or the declaration.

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
- **The limit of time of a request** counts only the processor time of its own task and of the tasks that it starts.
- **A background task that ends with an exception** is in the next answer, with its reason. Nobody has to wait for it to see this.

**Rejected:** the background tasks stand still during a request. A request that waits for one of them never ends. **Rejected:** no backup while tasks run. Each request that fails then ends the editor.

## 11. The update of a running program

The check of plan C finds values of old structs. This plan adds the second condition: **no task is inside a function whose machine code changes.** All tasks stop, and the system looks at the calls that wait on each stack.

```json
{"update": "refused", "running_functions": [
  {"function": "watch_files(String)", "task": 7, "started_by": "start_editor()"}]}
```

The agent then stops this task, asks for the update, and starts the task again. A function that the task only calls from time to time changes without this step.

**Rejected:** the task continues with the old function until it ends. Two versions of a function then work on the same data. A task such as a watcher never ends.

## 12. The cost of an edit

The table says what must occur. Step 7 compares it with the real server. 100 tests use tasks, 10 of them read the file `person.json`, and 5 have `allow_outside!`.

| Edit | Tests that run |
|---|---|
| a function that no test uses | the 5 |
| the file `person.json` gets other bytes | the 10 and the 5 |
| `person.json` gets a new time of its change, with the same bytes | the 5 |
| another file in the same folder | the 5, and those that listed the folder |
| the body of a task that one test starts | this test and the 5 |

## 13. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [ ] **Step 1: the probe.** A small C program without the compiler: tasks with stacks, checks, the list of waits with a timer, a pipe, a program and a watched file, the fixed order with the test clock, and a backup that continues
  tasks in each state of section 10.
  *Done when* this plan has the numbers for measures 1 to 4 of section 14. **If one of them does not hold, the plan stops for a decision of the owner.**
- [ ] **Step 2: tasks on one thread.** The checks, `@async`, locks, channels, timers and the stop of a task.
  *Done when* each part has a test that compares with stock Julia, and a loop without calls stops.
  *Needs* the closures of plan B, and the exceptions and scoped values of plan C.
- [ ] **Step 3: the deterministic tests.** Section 9, but for processes and sockets: the order, the clock, the random numbers, files as inputs, the temporary folder and `allow_outside!`.
  *Done when* the first part of the proof holds for tasks on one thread, and the rows of section 12 come from the real server.
  Reads and writes of files come in this step.
- [ ] **Step 4: processes, sockets and watched files.** Section 7, and `@cfunction` of section 8.
  *Done when* each function of section 4 has a test, and a test that starts a program fails without `allow_outside!`.
- [ ] **Step 5: threads.** `@spawn`, the pools, atomic values, the search and the table of selections with many threads, and `--threads`.
  *Done when* the second part of the proof holds.
  *Needs* step 2 of plan B, and the search of plan C.
- [ ] **Step 6: instances and updates.** Sections 10 and 11.
  *Done when* each row of the table of section 10 has a test, and each refusal of section 11 too.
  *Needs* the instances of [the tools of an agent](the-tools-of-an-agent-are-functions.md), and the check of plan C.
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

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 15. What changes in the system

- **The compiler** places the checks, and it gets tasks, atomic values and `@cfunction`.
- **The run process** gets the tasks, the threads, the list of waits and the test clock. The limits of a test and of a request count the time of their own tasks.
- **The record of a test** holds files, and the use of the outside that ended the run.
- **The server** looks at the files of a record before it uses the result. It keeps no result of a test that called `allow_outside!`.
- **The commands:** `giulia test` and `giulia run` get `--threads`. The answer of `evaluate` and of `update` gets the fields of sections 10 and 11.
- **The report of a fault** needs no special case for a test with tasks, because both runs have the same order. The limit in decision 8 then holds only for a test with `allow_outside!`.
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
- **The time of a file.** Files have the real time, and a test has its own clock. A test that compares the two gives a wrong result. It must set the time of the file itself, or use `allow_outside!`.
- **An address as a number.** A test that prints or compares the address of a value can give another result in each run. Plan C makes `objectid` a counter, so most code never sees an address.
- **`allow_outside!` in too many tests.** The store then keeps little. The answer counts these tests, so an agent sees the number grow.
- **A C library with threads of its own** loses them in the backup. [The tools of an agent](the-tools-of-an-agent-are-functions.md) already names this limit.
- **A stop in the middle of a change.** Code without `disable_sigint` can leave its data half changed. The stop undoes nothing. An agent has the backup, and a person who uses the editor does not.
- **Faults of threads in the run process** come rarely and are hard to find. The second part of the proof looks for them with many more searches than a real program has.
