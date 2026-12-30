# The tasks of a run

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [memory.md](memory.md), [language.md](../compiler/language.md#tasks)

This document says how the run process runs the tasks of a program. [Task.c](../../../runtime/Task.c) has the code. The plan is
[a-program-has-tasks-files-and-processes.md](../../../plan/pending/a-program-has-tasks-files-and-processes.md).

## The task and its record

All tasks of a run share its thread. One task runs until it waits or ends. A task has two parts:

| Part | Where it lies | What it holds |
| --- | --- | --- |
| the object `Task` | in the memory of the run, as each value of the program | the function, the state, the result, the exception, the tasks that wait for it, and the place where it waits itself |
| the record `TaskRecord` | outside of this memory, at the top of the stack of the task | the place of the stack pointer, and the words of the machine that belong to the task |

A task gets its record at its first run, or at its start when a scoped value has another value than its first one. So a task that waits for its first run needs no stack. The first task of a run is the
function that the run calls. Its record is in the line of the tasks, its stack is that of the run, and it gets an object only when the program asks for it.

## The line

The tasks that can run stand in one line, which is a list of the objects. `schedule`, `yield`, `notify` and the end of a task put a task at the end of the line, and a wait continues the first task. Each condition
and each task has such a list too, with the tasks that wait for it. So a task stands in one list at most, and a stop finds this list in the object and takes the task out of it.

**The tasks that sleep** stand in a list of their own, in the order of their times. Each wait and each `yield` first looks at this list, and puts each task whose time came at the end of the line. When the line is empty
then, the thread sleeps until the first time in the list (`sleep_in_run` of [Call.c](../../../runtime/Call.c)). The signal of Ctrl-C ends this sleep. The limit of a run is a timer for processor time, which stands still in a
sleep, so `sleep_in_run` takes the time of the sleep away from it.

**The tasks that wait for an open file** stand in one more list, in the order of their calls (`wait_for_file` of [Task.c](../../../runtime/Task.c)). When the line is empty, the thread waits in `ppoll` for all files of this list and for the first time of
the tasks that sleep. The kernel gets the whole list at each wait, so no state outside of the list says who waits for what. A copy of the process needs nothing new, and an end of the run leaves nothing behind. When other tasks can run, a wait or a
`yield` looks at the files after a pause of 1 ms, because a look is a call of the system. A `:close` puts the tasks that wait for its file at the end of the line. A task that calls `:poll` for a file that is ready goes on at once, but only when
no other task can run.

**A task that waits before its first run.** `Base._wait2(task, waiter)` puts a task that did not start into the list of those that wait for `task`. Its `state` stays `:runnable`, and its first run is the end of this wait. When
`task` ended already, `waiter` goes to the end of the line at once. `Base._wait2(seconds, waiter)` puts it into the list of the tasks that sleep. So the time of a timer counts from the moment when the program makes the timer, and timers that are late
start in the order of their times.

When a task must wait, the line is empty and no task sleeps or waits for a file, no task can ever run again. The run ends with the fault `FAULT_WAIT`, whose reason is `each task waits for another one`. `list_waiting_tasks` of
[Machine.c](../../../runtime/Machine.c) then lists the calls of the first 20 tasks: the walk starts at the stack pointer that each task left at its switch.

**The clock of a test** is a number in the line of the tasks, `test_time`. It starts at 2026-01-01 00:00:00 UTC, and each read moves it by 1 µs. In place of a sleep of the thread, it jumps to the first time in the list of
the tasks that sleep. `time()`, `time_ns()`, `sleep` and `Base._wait2(seconds, waiter)` read this one clock, so a loop that waits for a time ends too. A time that the clock can not reach stays a sleep, which the limit of
the run ends. `use_test_clock` says which clock the next runs have: `run-tests`, `run-profile` and the traced run of a report give each test this clock, but not one that declares `outside_effect`. A program, an
instance and an executable have the clocks of the system.

**The random numbers of a task** are a state of five words: four for the generator, and one that gives each new task a state of its own. The state of a task is in its object, and that of the first task in the line. `make_task`
makes the state of the new task from the one of its maker (`split_random_state` of [Random.c](../../../runtime/Random.c)). `start_tasks` starts a run with the clock of a test as after `Random.seed!(0)`. Each other run gets its state
from the system at the first use, so a run without random numbers and tasks does not ask for it. An instance keeps the state for the next request.

## The switch

`switch_task` changes four things:

1. **The registers.** `switch_stack` puts the six registers that a function keeps for its caller on the stack, writes the stack pointer into the record, and takes the stack pointer and the registers of the next task.
2. **The words of the machine:** the handler of the last `try`, the active declarations, the records of the measures, and the record of the declared exceptions. The record keeps them while the task waits.
3. **The scoped values.** The machine has one list with the values of now, for a fast read. A switch takes the changes of the task that waits out of the list, and puts in those of the next task. So a switch costs more
   for a task with many `with`s that wait.
4. **The list of the touched values,** which the run must still check against the `maintains` of their structs ([machine-code.md](../compiler/machine-code.md#the-condition-of-a-struct)). Each task has a list of its own,
   because the check at the end of a method takes the newest values out. The machine holds the list of the task that runs. The numbers of the values are common to the run.

The words that only the C code reads, which are the end of the stack and the page without access, are behind one pointer, `call_stack`. The walk of the calls that waited, the search and the signal of a full stack read them
there, so they work in each task. While a switch lasts, `is_switching` says so.

## The stack

```text
| changes of scoped values 4 MB | page without access | reserve 128 KB | stack 4 MB, which grows down  <- | record |
```

The stack of a task has the form of the stack of the run ([runtime.md](runtime.md#a-full-stack)), with 4 MB in the place of 8 MB. The system gives memory only for the pages that the task uses. A full stack throws a
`StackOverflowError` in this task. The page without access needs no range of its own from Linux 6.13 on, so the number of the tasks has no limit there but the memory and the addresses.

The stack of a task that ended is used again for the next task. A search and the start of the next run give the stacks without a task back to the system.

## The start and the end of a task

The first frame of a task holds the address of `begin_task`, so the first switch to the task starts it. The function of the task has no caller, and the walk of the calls ends there.

The last handler of a task is at the base of its stack. An exception that no `try` of the task takes continues at `begin_failure`. The task then keeps the exception with the calls that waited at its throw, and its
state is `:failed`. The field `is_monitored` of the object says whether somebody called `errormonitor` for the task. Then `write_task_failure` of [Machine.c](../../../runtime/Machine.c) writes the exception to the
standard error in one call of `write`, in an executable with [the text of its `showerror`](executable.md#the-text-of-a-value-that-ends-the-run), so the lines of two processes do not mix. When a `TaskFailedException` ends the run, `write_reason` goes from task to task to the first exception, and gives its text and its calls.

Before the task fails, `check_task_values` checks the values that the calls of the task touched, as a `catch` does, because another task can still use them. A broken value gives the task a `ConditionError` in place of its
first exception.

At the end of a task, each task that waits for it goes to the end of the line. When the function of the first task returns, the run ends, and `start_tasks` of the next run drops the other tasks.

## The functions of `atexit`

`Base._wait2(nothing, waiter)` puts a task that did not start at the start of the list `ending` in the line of the tasks. The task never runs. It only holds its function, so the search for free memory finds what the function uses.
At the end of a run, the process calls `call_end_functions` of [Call.c](../../../runtime/Call.c). It takes the first task of the list, makes the stack of the first task empty, and calls the function there as a new run with the same memory, tasks and
random numbers. It does this until the list is empty, so a function that calls `atexit` gives one more. A fault or an `exit` ends only the function that runs.

| The end | The functions of `atexit` |
| --- | --- |
| the start function returns, or an error ends it | They run, after the text of the error. |
| `exit(code)` | They run. The code stays, unless one of them calls `exit` too. |
| Ctrl-C, when no `catch` takes the `InterruptException` | They run. A second Ctrl-C ends the one that runs, and the next one starts. |
| the limit of the time, which a test and a function of the server have | None of them runs, or no more of them. All of them together have the time that the run left. |
| the first `SIGTERM`, as the commands `kill` and `timeout` send it | They run, and then the process ends with the same signal, or with the code of an `exit` in one of them. |
| a second `SIGTERM` | None of them runs, or no more of them. The process ends at once. |
| `SIGHUP`, `SIGKILL`, a crash, and `exit` of C | None of them runs. |
| `SIGQUIT` | None of them runs. **Julia runs them** and then ends with the same signal. |

In a test and in a step of a program, they run at the end of the test and of the step, because all values go away then. An instance runs them when it stops, and not at the end of a request.

## The end by `SIGTERM`

`SIGTERM` ends the run of an executable and of a step of `giulia run`, and no `catch`, `finally` or `disable_sigint` of the program sees it. `handle_end_signal` of [Call.c](../../../runtime/Call.c) sets `is_end_asked` and writes 0 into the word of the checks. The
run ends at its next check or in its next sleep, in whichever task this is, and `call_function` gives the outcome `SIGNALLED`. Then [the functions of `atexit`](#the-functions-of-atexit) run, and `finish_end_signal` ends the process with the signal, so a shell knows why.

- **A timer sends the signal again** each millisecond, as at Ctrl-C, because a check can lose the 0.
- **A C function without an end** never comes to a check. After one second, the handler leaves this function and the run. This is the way of the time limit of a test. A lock that the C function held stays closed then, and a function of `atexit` that needs it waits. A second signal ends the process.
- **A write that nobody reads** is no such function. After one second, the process ends, because a function of `atexit` that prints would wait too.
- **A signal while no run is in work** ends the process at once: between two steps of `giulia run`, and after the last function of `atexit`.
- **A signal in a function of `atexit`** ends this function, and the others run.

## The stop by a person

Ctrl-C sends `SIGINT` to the process. The handler in [Call.c](../../../runtime/Call.c) sets `is_stop_asked` and writes 0 into the word of the checks, so the next check calls `arrive_at_check`, and `take_stop` runs:

| The first task | What happens |
| --- | --- |
| runs | It gets the `InterruptException` at the check. |
| waits for a condition, for a task or for a time | It leaves the list. Its wait ends with the exception, and it is the next task that runs. |
| stands in the line | It is the next task that runs, with the value of its wait. It gets the exception at its next check, so no value of a `notify` is lost. |
| is in a `finally` or in a `disable_sigint` | Nothing. The word of the checks stays 0, so each check looks again until `stop_delays` of the first task is 0. |

In the second and the third row, the task that computes goes to the end of the line. This is the one place where a task gives way without a wait.

**The signal comes again.** A check reads the word, counts it down and writes it, in three instructions. A signal between the read and the write is lost. So the handler starts a timer that sends the signal again each
millisecond until the stop arrived. The kernel marks a signal of the timer (`SI_TIMER`), so the handler can tell it from a second Ctrl-C. A second one before the stop arrived, and one while no function of the program
runs, end the process as `SIGINT` does without a handler.

**The exception needs no memory.** It is one value for the process, outside of the memory of the run, as the exception of a full stack.

`run_executable`, `run_program` and the copies of `giulia run-functions` take the signal (`take_interrupts`). A process that ignores `SIGINT`, such as one in the background of a shell, still ignores it. The other run
processes end at a `SIGINT`.

## The search for free memory

A word of a stack can keep a value alive ([memory.md](memory.md#the-search)). The stack of a task counts only when the task itself is alive:

- **Always alive** are the task that runs, the first task, the tasks in the line, the tasks that sleep, and those that wait for a file.
- **Each other task** is alive when a value that lives names it: a variable, an array, or the list of a condition that lives.

So the search first lists the values that each stack names. When it marks a task, it also marks the values of its stack. At the end, a task without a mark goes away with its stack. Nobody can wake it, so no part of the
program can see that it is gone. Its `finally` does not run, as in Julia. The pages that a word of a stack points into do not move, also for the task that goes away, until the next search.

## Limits of today

- Only the first task gets a stop by a person, and only a wait of another task takes an exception from outside (`schedule`).
- A run has one thread. Threads are step 5 of the plan.
- A traced run and the compiler in the process of Julia have no search, so each task keeps its stack until the end of the run there.
- A request of an instance fails when one of its tasks did not end ([instance.md](instance.md#the-tasks-of-a-request)).
