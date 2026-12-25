# An agent works on a copy of a live program

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with its proposals 1 to 14 (section 2). Step 1, the probe, is done, and
> [section 9](#9-the-results-of-the-probe) has its results. The owner approved [the proposals 15 to 21](#96-the-proposals-15-to-21) that came from it, on
> the same day. Step 2, the copy of an instance of an agent, is done and on `main`, and [section 10](#10-the-results-of-step-2) has its results. Step 3, the
> change of places, is done and on `main`, and [section 11](#11-the-results-of-step-3) has its results. The owner approved its proposals 22 to 25 on the same day,
> and section 3.5 has the order of proposal 22. It is the plan of stage 5 of [the roadmap](the-roadmap.md). Steps 4 and 5 need steps of plan E and of the
> plan of stage 4, which section 4 names.

## 1. The goal

A live program holds data that no file has. An agent that changes such a program can make two mistakes that no check finds: the new code does the wrong
thing, or an expression of an update gives a wrong value ([the plan of stage 4](a-live-program-takes-a-changed-struct.md), section 8). The branch can go
back to the old code. The data can not, because the backup of an update ends with the update.

This plan answers one question:

**Can an agent work on a copy of a live program, with its data of now, so that a mistake in the data has a way back, and no command destroys the work of a
person?**

| Use | What the agent does | Step |
|---|---|---|
| a try | It makes a copy, updates the copy, looks at the result, and ends the copy. Then it updates the program. | 2 |
| a question | It makes a copy, runs code in it, and ends it. The program did not change. | 2 |
| many versions | It makes N copies, and each one gets the version of another branch. | 2 |
| the way back | It makes a copy before an update. When the result is wrong, the two processes change places. | 3 |
| the same for a program with tasks, a window and a person | | 4, 5 |

**The example of this plan** is a program that sends letters, one each minute:

```julia
letters = ["Ann", "Bob", "Cleo"]

function send_letters!(letters)
    while !isempty(letters)
        sleep(60)
        send(popfirst!(letters))
    end
end
```

A copy after the first letter has the list `["Bob", "Cleo"]`, as the program has. When both run on, Bob and Cleo get two letters each. So **a copy also
copies the work that is still to do.** This is the main problem of the design, and not the copy of the memory.

## 2. What is decided

The owner and the assistant made the design on 2026-12-22, one question at a time.

| | Decision | Source |
|---|---|---|
| A | **A copy of an instance is an instance.** It has a name, and `evaluate`, `update`, `forget` and `stop` work on it as on each other instance. | the owner: "a copy is an instance" |
| B | **The way back is a change of places.** The older process is the program again. The newer one stays as a copy, so its work is not lost. | the owner: "yes, the two processes change places" |
| C | **All tasks stand still in the copy, and the agent controls all of it.** It changes parameters and state, it starts tasks and stops them, and it calls each function. No check forbids an effect outside of the process. | the owner: "all tasks stop in the copy and the agent is free to change parameters, state, start tasks, stop them, call functions in the copy" |
| D | **Only a command starts the way back.** It is automatic when the agent asked for this at the copy. | the owner: "yes, only by command, automatic if the agent asks" |
| E | **The agent carries data from one process to the other as text.** | the owner: "yes, the agent carries it as text" |
| F | The uses are the try, the way back and the question. A second version inside one process is rejected. | proposal 9 of the roadmap, approved on 2026-12-19 |

The decisions B, C and D give one rule: **the system does nothing alone, and the agent decides.** The proposals follow it.

All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| 1 | **The commands are `copy-instance` and `exchange-instances`.** `giulia copy` is the command of [stage 7](a-store-copies-the-versions-of-another-store.md#36-the-commands), which copies versions between two stores. | One command `copy` with two meanings. |
| 2 | **A try and a question have no command of their own.** They are `copy-instance`, `evaluate` or `update`, and `stop`. | `giulia try` and `giulia ask`. Each one repeats three commands with all their options. |
| 3 | **`update <name> --branch <branch>`** gives an instance the newest program of another branch, and the instance belongs to this branch from then on. So a try runs an edit that is not in the branch of the program, and N copies run N branches. | A branch as an option of the copy. The program of an instance then changes in two ways. |
| 4 | **The control of single tasks works in each instance,** and not only in a copy. The agent lists the tasks, and holds, continues or ends each one. A copy differs only in its start: all its tasks are held. | A control only for copies. The agent then can not stop the tasks of the program before a change of places. |
| 5 | **A hold has a cause:** the copy, the change of places, or the agent. A change of places continues the tasks that the first two causes hold. A task that the agent holds stays held until the agent continues it. | One kind of hold. The change of places then starts a task that the agent stopped for a reason. |
| 6 | **A request that waits for a held task ends,** with the outcome `stopped`, and the answer names the task. | A wait until the time limit of the request. The agent then does not learn the cause. |
| 7 | **The answer of a request lists what it did outside of the process,** and `exchange-instances --list` gives what the program did there since the copy. It is only information. | No list. The agent then has to find from the code that Bob has his letter. |
| 8 | **An ordinary file has a position of its own in the copy. A pipe or a socket looks as if the other side closed it.** | All stays shared, as Linux does it. A read in the copy then moves the position in the program, and a connection that the program closes stays open as long as the copy lives (section 3.4). |
| 9 | **The names of the two instances change with the places.** One operation of Linux exchanges the two socket files. The command of a person follows the name and not the process. | A new name for the program after the change. Each terminal, agent and script that knows the name `mailer` then speaks to the wrong process. |
| 10 | **A copy lives until `giulia stop`.** A copy of an instance of an agent also ends with the server, as the instance does. `giulia instances` shows the origin, the age and the own memory of each copy. | The pause of one hour, which ends other instances. The way back can then be gone after lunch. |
| 11 | **A new copy is refused when the machine has less free memory than the program uses.** The system never ends a copy to make place. | A fixed number of copies. A copy of 10 MB and one of 1,000 MB then count the same. |
| 12 | **The end of a program does not end its copies.** When a program of a person ends, its command prints the names of the copies that still live. | The copies end with it. The five copies that compute five versions of a simulation then end with the program that they came from. |
| 13 | **At most one copy of a program is automatic,** and its code is compiled when the copy is made. So it takes the place also when no server runs. | A compile after the fault. |
| 14 | **The text that the agent carries is the print of `evaluate`,** with its limit of 10,000 bytes. For more data, the program writes a file and reads it with code of its own. | A request that reads a variable of another process. The two processes can have two versions of a struct, so the system must convert the values. It can come later, and changes nothing here. |

The proposals 15 to 21 came from the probe. [Section 9.6](#96-the-proposals-15-to-21) has them, with what each one rejects.

## 3. The design

### 3.1 The things and their flow

The store gets no new part. A copy is a process with a name, and all of this plan lives in the processes and in the requests.

```
 giulia copy-instance mailer before          mailer ── fork ──> before
                                             program 412        program 412, all tasks held

 giulia update mailer --convert 418 '…'      mailer             before
                                             program 418        program 412, the data of before

 giulia evaluate before 'popfirst!(letters)' the agent looks at the copy and corrects it

 giulia exchange-instances mailer before     mailer             before
                                             program 412        program 418, all tasks held
                                             its tasks continue the newer data

 giulia evaluate before 'letters'            the agent reads the newer data, and writes it into `mailer`
 giulia stop before                          the person accepted
```

**New mechanisms** that this plan adds:

1. An instance makes a copy that lives on with a name of its own.
2. A task is held and continued, one by one.
3. Two instances exchange their names in one operation.
4. A copy has its own positions in files, and no connection of the program.
5. A copy notices that its program ended with a fault, when the agent asked for this.
6. An instance keeps a list of what it did outside of the process.

### 3.2 The copy

`copy-instance` is a request of the instance, so it waits for the request that runs now.

1. All tasks of the program stop at their checks, as before each request
   ([section 10 of plan E](a-program-has-tasks-files-and-processes.md#10-background-tasks-in-an-instance)).
2. The code of `--close` runs, when the instance has one. It closes the window and ends its library, because a copy can not use a library whose threads it
   does not have.
3. The process makes a copy of itself with `fork`. The program runs the code of `--open`, which opens the window again, and its tasks continue.
4. The copy holds each task. It takes the rules of section 3.4 for its files and connections, and makes a socket file with its name.
5. The copy searches its own memory, and gives back each page without a live value. The program does not wait for this.
6. The answer comes when the copy takes requests. When a part fails, the copy ends, and the program did not change.

The copy ends with `_exit`, after it ran its own ends, as each instance does. `exit` also runs the ends of the C libraries, and one of them can wait for a
thread that the copy does not have.

**What a copy has:**

| Part of the program | In the copy |
|---|---|
| variables, values, the program table | all of it. Both processes share each page until one of them writes it. |
| the program of the branch | the same version, until an `update` |
| the safety level, the backup before a request | the same |
| a task that waited or computed | held. It continues where it was, when the agent says so. |
| a task inside of a C function | held. It gets an exception from this call when it continues, as in plan E. |
| a program that the instance started | It belongs to the program. A task that waits for its end gets an exception when it continues. |
| the codes of `--close` and `--open` | the same |

**A held task keeps its own references.** `letters = String[]` in a copy gives the variable another list, and the task still has the old one. So the agent
changes the list itself, as `empty!(letters)` does.

**A copy of a copy** needs no rule, because a copy is an instance.

**The cost in memory.** A new copy costs the tables of its pages, and then each page that one of the two processes writes. A page belongs to a process as
long as one live value is in it, so in the worst case a copy costs more than the data one more time. A search moves no value out of a shared page
([decision 97](../../documentation/design/architecture-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)). While
a copy lives, the program therefore can not empty its older pages, and it needs more memory than without the copy. [Section 9.1](#91-the-memory-and-the-time) has the numbers.

### 3.3 The tasks

```
giulia tasks before
{"instance": "before", "tasks": [
  {"task": 3, "function": "send_letters!(Vector{String})", "state": "held", "held_by": "the copy", "waits_for": "a timer, 14 s over its time"}]}

giulia tasks before --end 3
giulia evaluate before '@async send_letters!(["my own test address"])'
```

| In a command | In code | What occurs |
|---|---|---|
| `giulia tasks <name>` | `list_tasks()` | gives each task, its function, its state, and what it waits for |
| … `--hold <task>...` | `hold_task!(task)` | The task stops at its next check, and no thread runs it. |
| … `--continue <task>...` | `continue_task!(task)` | It runs again from the same place. |
| … `--end <task>...` | `schedule(task, InterruptException(); error = true)` | It ends with an exception, and each `finally` runs, as in plan E. |
| | `@async`, `@spawn` | A new task runs at once, also in a copy. |

- **`all`** stands for each task in a command.
- **The number of a task** is the same in the copy, because it is in the memory.
- **A held task keeps its locks.** A request that needs such a lock ends with
  `{"outcome": "stopped", "reason": "waits for task 3, which is held: send_letters!(Vector{String})"}`. The rule is that of plan E for a test whose
  tasks all wait for each other: no task that can run is able to end the wait, and no timer and nothing from outside can.
- **A timer runs on while its task is held.** When the task continues after 20 minutes, a wait of 60 seconds is over at once. The list shows this, so
  the agent can end the task and start another one.

### 3.4 The outside of a copy

A test on 2026-12-22 with Linux 7.0 showed what occurs when both processes keep everything open:

| Test | Result |
|---|---|
| The program read 2 bytes of a file. The copy then read 3 bytes. | The next read of the program gave bytes 6 and 7, and not 3 and 4. |
| The same, after the copy opened the file again at the same position. | The next read of the program was right. |
| The program closed its connection while the copy lived. | The other side saw the end only when the copy ended. |

A backup lives for a moment, so this seldom matters there. A copy can live for hours. So it does this before its first request:

| The program has | The copy gets |
|---|---|
| an ordinary file, also one that was deleted | the same file, at the same place, with a position of its own |
| a file that this user can not open again | an end that gives an error |
| a pipe, a connection, or a socket that waits for connections | an end that the other side closed: a read gives the end, and a write gives an exception |
| a pipe with both ends in the program | a new pipe between the same two places |
| a counter or a timer of Linux (`eventfd`, `timerfd`) | a new one with the same state |
| a list of waits (`epoll`) | its own list, with the same entries |
| a watched file (`inotify`) | an empty list of its own. A task that continues watches again, and does not learn what changed in between. |
| the terminal of a person, and devices such as `/dev/zero` | the same |
| another device, such as the graphics card | `/dev/null`, and empty memory in place of the memory of the device |
| other memory that it shares with another process and can write | memory of its own, with the same contents |

- **A write into a file still changes the one file.** Decision C allows it. The agent stops the task that writes, or gives the copy another path.
- **The agent opens a new connection** when the copy needs one.

**The list of what a process did outside.** The functions of the library note each write of a file, each start of a program and each connection. A call of a
C function without the pure declaration notes its name
([decision 122](../../documentation/design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)).
The answer of a request has them in the field `outside`. For the way back, the program counts them from the moment of each copy that lives. The list has
the last 100 uses, and a number for each function.

### 3.5 The change of places

```
giulia exchange-instances mailer before [--before <code>] [--then <code>]
```

1. The request takes both instances, so other requests wait. The answer is an error when one of the two is not a copy of the other one, directly or
   through other copies.
2. The code of `--before` runs in the program, for example to save a file. A fault here ends the command, and nothing changed.
3. The program becomes a copy: all its tasks are held, the code of `--close` closes its window, and its connections close as in section 3.4. So its window
   goes away, also when the program does not work any more and can not run the code.
4. The code of `--then` runs in the copy, which is the new program, and then the code of `--open`, which opens the window.
5. **The two names change.** This is the one moment: before it the old process is `mailer`, and after it the other one. Linux has one operation for it,
   `renameat2` with `RENAME_EXCHANGE`, and the server does it. A kill at each point of the command makes no wrong state
   ([section 11](#11-the-results-of-step-3)).
6. The tasks of the new program continue, but for those that the agent holds.

The names change after the code of `--then`, and the server changes them: these are the [proposals 22 and 23](#11-the-results-of-step-3), which the owner approved.

- **A fault in step 4** changes no name. The old process runs its `--open` code, and its tasks continue. The answer has the fault. When the
  old process does not live any more, the names still change, and the new program keeps all its tasks held. A request can then look at its data and
  correct it.
- **A process that ends in the middle:** the server tells each process its name, and a copy can take the place of a process that ended.
- **The list.** `exchange-instances mailer before --list` changes nothing. It shows what the agent must look at first:

```json
{"program": "mailer", "copy": "before", "age": "20 min", "versions": [418, 412],
 "outside": [{"use": "send(String)", "count": 1, "last": "send(\"Bob\")"}],
 "tasks_that_continue": [{"task": 3, "function": "send_letters!(Vector{String})", "waits_for": "a timer, 19 min over its time"}]}
```

- **The way back for the letters:** the agent reads this list, removes Bob with `evaluate before 'popfirst!(letters)'`, and gives the command. To make sure
  that no more letter leaves in between, it holds the task of the program first.
- **The branch does not change.** The program runs version 412 now, and the branch has 418. The next answer says so in the field `newer`, as today.
- **The other way back** needs no copy: an update of stage 4 to the old code. It keeps the newer data, but a dropped field does not come back by itself.
  With a copy, the agent can read the dropped values there.

### 3.6 The automatic way back

`copy-instance mailer before --automatic '<code>'` makes a copy that takes the place by itself when the program ends with a fault.

- **How it notices.** A pipe goes from the program to the copy. A program that ends well writes one letter into it, as an instance does for its backup
  ([instance.md](../../documentation/package/runtime/instance.md#a-request-takes-effect-completely-or-not-at-all)). A pipe that closes without it means a fault.
- **`giulia stop` and a normal end** are no fault.
- **The code** runs in the copy first, for example `empty!(letters)`. Then the steps 4 to 6 of section 3.5 follow. When a code fails, the copy has the name
  and holds its tasks, and the command of the person prints the fault.
- **A copy that took the place is used up.** The new program has no automatic copy, until the agent makes one.

### 3.7 A program of a person

The plan of stage 4 lets a person start a program as an instance, with `giulia run <branch> <name> '<call>' --close '<code>' --open '<code>'`
([its section 3.7](a-live-program-takes-a-changed-struct.md#37-a-program-that-a-person-starts)). This plan adds:

- **The command follows the name.** After a change of places, the terminal, Ctrl-C and the exit code belong to the process that has the name now.
- **The commands work from each terminal.** A person whose window is broken can not reach an agent inside of the program. The person then types
  `giulia exchange-instances mailer before`.
- **A copy gets no signal of the terminal.** Ctrl-C ends only the program. For this, each instance has a process group of its own, and the command gives the
  terminal to the group that has the name.
- **When the program ends,** the command prints the copies that live, with the command that ends them.

### 3.8 The commands

| Command | What it does |
|---|---|
| `giulia copy-instance <name> <new name> [--automatic [<code>]]` | makes a copy of an instance, with all its tasks held |
| `giulia exchange-instances <name> <copy> [--before <code>] [--then <code>]` | lets the two instances change places |
| `giulia exchange-instances <name> <copy> --list` | gives what the program did outside since the copy, and the tasks that continue; changes nothing |
| `giulia tasks <name> [--hold \| --continue \| --end <task>...]` | lists the tasks of an instance, or controls them |
| `giulia update <name> --branch <branch>` | gives an instance the newest program of another branch |
| `giulia instances` | also shows the origin, the age, the own memory and the held tasks of each copy |

### 3.9 What it covers, and its limits

| Case | How |
|---|---|
| a wrong result right after an update | the change of places |
| a wrong result after 20 minutes of work | the change of places. The agent then carries the newer work as text, or by a file. |
| the newer work is worth more than the old data | an update back to the old code. The agent reads dropped values from the copy. |
| the new code ends the program | the command, or `--automatic` |
| the window does not answer any more | the command from another terminal |
| an edit with a risk | a try on a copy, with the data of now |
| N versions of a simulation | N copies with N branches |

These limits stay:

- **Nothing outside goes back:** a letter, a file, a row in a database. The list only shows it.
- **A copy does not know what is right.** Two processes can write one file, and no check stops this (decision C).
- **The text has limits:** 10,000 bytes. Two values that share a third one no longer share it, and a value that leads to itself has no text that a request
  can read. The print shows each field, so an application with cells has a function that gives its data without them, and the agent calls it, as in
  `evaluate before 'get_content(document)'`.
- **The window goes away for a moment at each copy,** also for a try or a question.
- **A C library with threads of its own** loses them in a copy ([plan E](a-program-has-tasks-files-and-processes.md#17-risks)).
- **All copies are on one machine,** and they end when it stops. The store keeps nothing of them.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the design
stops the plan and asks the owner.

- [x] **Step 1: the probe.** It changes no server and no compiler. It has five parts, in the folder `probe/`.
  1. *A copy that lives long.* [search-memory.c](../../probe/search-memory.c) has the pages, the search and the live values of the editor. The program works
     on while a copy stands still. Measure the memory of both processes, and the time and the result of each search, with and without the copy.
  2. *The outside.* A small C program with a file, a pipe, a connection, a watched file and shared memory, and a copy that follows section 3.4.
  3. *The window.* A program with SDL2 and a copy that change places two times. [The plan of the window](../done/a-program-opens-a-window.md#3-what-the-measures-showed)
     found that the next draw in a copy did not end. Test the software renderer and OpenGL, a library that starts new in the copy, and a library that the
     copy loads a second time (`dlmopen`). Find also what the library does in the old process when its connection closes: a library that ends the process
     would destroy the newer data. Part 3 of step 1 of the plan of stage 4 has the same question for a backup. The plan that starts first
     does the common part.
  4. *The names.* The change of places with a kill at each point, a command that follows the name, Ctrl-C, and the pipe of `--automatic`.
  5. *The text.* Take the values in the open documents of the editor. Count those whose print has at most 10,000 bytes, and gives an equal value when it is
     read again.

  *Done when* this plan has the numbers of the measures 1 to 4 of section 5, and the owner saw what the probe found. The probe stops the plan when one of
  these measures does not hold, or when no way opens a window in a copy.

  *Done on 2026-12-22.* [Section 9](#9-the-results-of-the-probe) has the numbers. Measure 3 held when a part of the data changes, and not when all of it
  changes. The owner approved the proposals of section 9.6, which give this measure two limits.
- [x] **Step 2: the copy of an instance of an agent.** `copy-instance`, `update --branch`, `instances`, and the refusal when the memory is full.
  *Done when* an agent makes five copies of an instance with a table that took 3 s to make, gives each one the program of another branch, and each answer is
  that of a new instance of this branch with the same table. The instance did not change. A kill at each test point leaves the instance as it was. An
  instance that gets no request for an hour ends, and its copy does not.
  *Needs* step 1. The instances of today have no tasks, so it waits for no step of another plan. Only the server in the language has instances.

  *Done on 2026-12-22,* on the branch `live-copy`. [Section 10](#10-the-results-of-step-2) has the numbers and what the work found. One sentence of the
  *Done when* holds only for a kill of the copy: a kill of the instance itself ends the instance, as at each other time, and leaves a whole copy or none.
- [x] **Step 3: the change of places.** Section 3.5 without tasks: the names, `--before`, `--then`, and the answers of a fault.
  *Done when* an agent updates an instance, goes back to the copy, and reads the newer values from the other process. A kill at each test point leaves two
  processes with two names, and each name leads to one of them.
  *Needs* step 2.

  *Done on 2026-12-22,* on the branch `live-copy`. [Section 11](#11-the-results-of-step-3) has the numbers, and the four proposals that came from the work. The
  server changes the names in one step, so there is no test point between the names. Kills at random times took the place of the test points.
- [ ] **Step 4: the tasks and the outside.** Sections 3.3 and 3.4, the list of what a process did outside, and `--list`.
  *Done when* the program of section 1 goes back and Bob gets one letter, a request that waits for a held task ends and names it, and each row of the tables
  of sections 3.2, 3.3 and 3.4 has a test.
  *Needs* step 6 of [plan E](a-program-has-tasks-files-and-processes.md), the instances with tasks. The owner approved its design for one thread on 2026-12-25
  ([its section 23](a-program-has-tasks-files-and-processes.md#23-tasks-between-the-requests-step-6-on-one-thread)). It brings `giulia tasks` with the list and `--end`, so
  this step adds `--hold`, `--continue` and the tasks that a copy holds. Until then, a copy of an instance with an open task is refused.
- [ ] **Step 5: the program of a person.** Sections 3.6 and 3.7.
  *Done when* a program with a window and a background task takes a wrong update, and a command from another terminal brings the state and the window back
  while the first terminal keeps its command. The same occurs without a command when the program ends with a fault and has an automatic copy, also when
  no server runs.
  *Needs* step 4, and steps 2 and 5 of [the plan of stage 4](a-live-program-takes-a-changed-struct.md).
- [ ] **Step 6: the proof and the measures.** The random comparison `instance-copies` in the list of the random comparisons
  ([testing-guide.md](../../documentation/guide/testing-guide.md#the-random-comparisons)), the measures of section 5, and the documents.
  *Done when* 10,000 random steps have no difference, and the sentence of stage 5 of the roadmap holds: an agent tries an edit on a copy of the program of
  stage 4, goes back to the copy after an update that gave a wrong result, and N copies of one program run N versions with only the memory of the
  pages that they write.

## 5. The proof and the measures

**The proof.** The comparison `instance-copies` makes a random program with data and tasks, and each task writes lines into a file. It keeps a model of each process
and of the file. Then it does random steps: a copy, a copy of a copy, a request, an update, a hold, a change of places, a stop, and a kill. After each step,
each instance must have the values of its model, and the file must have the lines of the model. So a task that ran while it was held shows as a line too
many.

**The measures.** The limits are proposals of the assistant. Each time is the median of 20 runs on a machine with a load below 2. "The editor" means the live
values of the editor with 150 MB, as in plan E.

| | Measure | Limit | Step 1 |
|---|---|---|---|
| 1 | the program stands still for a copy, with the editor and 20 tasks | 20 ms | 10.9 ms, with 8 threads and no task |
| 2 | the own memory of a new copy of the editor, before its first request | 5 MB | 3.5 to 4.8 MB, and 1.3 to 1.5 MB for the tables of the pages |
| 3 | the memory that a copy adds to the machine after the editor worked for one hour beside it | 75 MB when 10 of 79 documents change, and 2.5 times the live data, 375 MB, when all change | 33 to 59 MB with 10, and 198 to 356 MB with all |
| 4 | the time of a search in the program while a copy lives, against the same search without a copy | 1.3 times | 1.09 times |
| 5 | a change of places, from the command to the first task that continues, without the code of the application | 100 ms | 0.04 ms for the names alone. Step 3: 0.8 ms for the command, without tasks |
| 6 | a question on the editor: a copy, one request that reads one value, and the stop | 200 ms | |
| 7 | the memory of 8 copies with 8 versions of a simulation with 500 MB, against the data and the pages that each copy writes | 1.1 times | |
| 8 | lines that a held task wrote, in 10,000 random steps | 0 | |
| 9 | changes of places that took effect in part | 0 | 0 of 6,094 kills, for the names alone. Step 3: 0 of 4,404 rounds with a kill or without one |

What exists for the limits: the probe of plan E needed 2.6 ms for the `fork` of 150 MB with 8 threads and 20 tasks.

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 6. What changes in other plans and documents

- **[The roadmap](the-roadmap.md):** since 2026-12-22, stage 5 names this plan, section 5.2 has the decisions A to E, and section 7 says that only steps 4
  to 6 need other plans.
- **[Plan E](a-program-has-tasks-files-and-processes.md):** section 10 has the field `used_outside` for a request that failed. Step 4 of this plan gives the
  same list for each request.
- **[The plan of stage 4](a-live-program-takes-a-changed-struct.md):** its `--restart` stays. Its codes `--close` and `--open` also serve
  each copy and each change of places.
- **[instance.md](../../documentation/package/runtime/instance.md):** the life of an instance, the commands, and a section about copies.
- **`collect`** needs no change. It asks each instance for its program, and a copy is an instance.

## 7. Risks

- **The window in a copy.** A thread of the graphics driver does not exist in a copy, and a draw then waits without an end. With
  proposal 18, the program closes its window before the copy ([section 9.3](#93-the-window)). An application that leaves a part of the library open still has
  this risk. Proposal 23 of the plan of stage 4 looks for the threads that stay, and refuses the copy.
- **A C library ends the process** when its connection closes. The probe saw this with SDL2: the next request for events ends the old process, and the newer
  data is lost. With proposal 18, the program closes its window first. A program that does not work any more can not do this. Its data then
  stays as long as no task and no request in it uses the library.
- **A test can end the desktop of a person.** A process that gives the graphics card a wrong state reaches each program of the computer. So each test of a
  window in a copy runs without the card ([section 9.3](#93-the-window)).
- **The program needs more memory while a copy lives,** because a search moves no value out of a shared page. In the worst case of the probe, the two
  processes need 2.4 times the live data more than the program alone. An agent that forgets a copy keeps this cost. `giulia instances` shows it.
- **An agent forgets the tasks.** It continues all of them in a copy, and work is done two times. Decision C accepts this, and the field `outside` of the
  answer shows it.
- **An automatic copy repeats work,** because nobody looks at the list first. The agent asks for it only where this does no harm.
- **Steps 4 and 5 wait for many steps of other plans.** Their design can change until then. So step 4 starts with a look at sections 3.3 to 3.7.

## 8. Not in this plan

- **A request that reads a variable of another process** (proposal 14).
- **A copy that is made alone,** each minute or before each update. The agent makes each copy.
- **A copy on another machine, or in a file.** The program saves its data with code of its own.
- **A comparison of the two processes,** which shows how their data differ.
- **A copy of an executable** ([its plan](a-program-becomes-an-executable.md)). It has no compiler and no server.

## 9. The results of the probe

The five parts of step 1 ran on 2026-12-22, with the design of that day. **The plan then stopped by its own rule,** because measure 3 did not hold when all
data of the program changes while the copy lives. The other measures held, and a window opens in a copy. It goes on with the proposals of section 9.6.

| | Part | Program |
|---|---|---|
| 1 | the copy that lives long | [long-copy.c](../../probe/long-copy.c), with the search of [search-memory.c](../../probe/search-memory.c) |
| 2 | the outside | [copy-outside.c](../../probe/copy-outside.c), with the rules in [give-up-outside.h](../../probe/give-up-outside.h) |
| 3 | the window | [window-copy.c](../../probe/window-copy.c) |
| 4 | the names | [change-places.c](../../probe/change-places.c) |
| 5 | the text | [text-of-values.jl](../../probe/text-of-values.jl) |

The machine had a load of 15 to 20, and not below 2 as section 5 asks. So the times are too high and not too low.

### 9.1 The memory and the time

The values are those of the editor with 79 open documents: 2,325,747 values with 149.7 MB. The program works on for 1,080 keys and 20 searches, and
each key replaces a part of the values of one document. The table has the memory of both processes together at the end, in MB. A run with 3,600 keys gave
the same values.

| What the program changes after the copy | No copy | Copy right after a search | Copy between two searches | Copy just before a search | The program searches first, and then copies |
|---|---|---|---|---|---|
| 1 of 79 documents | 424 | 432 | 433 | 433 | 427 |
| 10 of 79 documents | 431 | 465 | 490 | 490 | 461 |
| all 79 documents | 437 | 635 | 715 | 792 | 629 |

- **The copy must search its own memory at its start,** and give back each page without a live value. The table has this search. Without it, the copy
  keeps the dead values of the program too, and adds 262 MB with 1 document and 453 MB with 79. The search needs 90 to 120 ms in the copy, and the
  program runs on meanwhile.
- **Measure 3 depends on what changes.** The copy adds 9 MB with 1 document, 33 to 59 MB with 10, and 198 to 356 MB with all 79. The last case is over the
  limit of that day, 150 MB. The cause is very probably this: live values lie between dead ones, and a page stays as long as one live value is in it. So the
  design of that day, "at most the data one more time", was wrong.
- **A search in the program before the copy** makes this case only a little better, 193 MB. The program then stands still for 109 ms.
- **The memory comes back.** One search after the end of the copy brings the program to the memory that it has without a copy.
- **Measure 1:** the `fork` needs 10.9 ms as the median of 100, and between 3.9 and 13.5 ms, with 8 threads. The process has 424 MB in memory at this
  moment, because the program keeps room for new values until its next search.
- **Measure 2:** a new copy has 3.5 to 4.8 MB of its own after its search. The tables of its pages need 1.3 to 1.5 MB more.
- **Measure 4:** a search needs at most 1.09 times as long while a copy lives, in three runs with 1 document and three with 79.
- **A key costs 1.2 ms in place of 0.7 ms** for the first 54 keys after the copy, because the program then gets its own pages.

### 9.2 The outside

18 tests use a part of the outside in the program and in the copy. When both keep all of it, 14 tests are wrong for the program. When the copy follows
section 3.4, all 18 are right, in three equal runs. The table of
that day had only files, pipes, connections, lists of waits, watched files and the terminal. The other rows of section 3.4 came from the probe. The copy
opens a file again through `/proc/self/fd`, so this works for a deleted file too.

For a program with a window, this needs 1 to 3 ms. The copy then can not write into the window of the program.

### 9.3 The window

**A copy can open a window in two ways.** In the first one, the program closes its window and ends the library before the copy. The program and the copy then
use the same library again, and each one opens a window. In the second one, the window of the program stays open. The copy gives up the outside, loads the
library one more time into a namespace of its own (`dlmopen`), and opens its window there.

| Way | Result |
|---|---|
| **end the library before the copy, and start it again after it** | **works each time:** in a line of ten copies, for four changes of places, and after a kill of the program |
| draw with the library as it is | no end in 8 s |
| end the library in the copy and start it again, or only start it again | no end in 8 s |
| close the library with `dlclose` and load it again | works one time in one of the settings, and then fails |
| **load it one more time with `dlmopen`** | **works 6 times in a row,** with the software renderer and with OpenGL, for two changes of places, for a copy of a copy, and after the program ended with a crash or a kill |

- **The first way has no limit and needs no second load.** To open the window again needs 24 to 31 ms without a graphics card. The application must
  close all of the library. The probe of the plan of stage 4 did it 400 times.
- **With `dlmopen`, the window opens in 72 to 85 ms,** as the first window does. The program does not notice it, and draws on.
- **`dlmopen` alone crashes.** glibc ends the process when a library in the namespace calls `dlopen` with `RTLD_GLOBAL`, as SDL2 does, and it refuses the
  call of LLVM that asks for the program itself. The probe replaces `dlopen` in each library of the namespace.
- **`dlmopen` works 6 times in a row,** and 15 times with `glibc.rtld.nns=16`. The probe of the plan of stage 4 found the same limit for the backup. A copy that
  closes the library of its program with `dlclose` before it loads its own has the same limit.
- **The old process can lose the newer data.** When the connection of its window closes, the next request for events calls `exit(1)`, and a draw crashes.
- **`exit` does not end a copy.** The graphics driver waits there for threads that the copy does not have. An instance of today ends through `exit`, in
  `run_instance` of [InstanceRun.c](../../runtime/InstanceRun.c), so an instance that is a backup and has a window stays after `giulia stop`.
- **A test of a window in a copy must not reach the graphics card of a desktop.** A trial of the plan of stage 4 with old driver data very probably
  ended the desktop of the owner. With an empty `/dev/dri`, Mesa draws with the processor, and all of the above works in the same way. A machine without a
  graphics card, such as that of GitHub, is this case.
- *Not tested:* a window that a person sees. All windows of the probe are hidden.

### 9.4 The names

- **The exchange of the names needs 0.04 ms** as the median of 200, and at most 0.14 ms. This is measure 5 without the tasks and the requests.
- **No kill makes a wrong state.** 94 kills hit the program, the copy and the command at each point, and 6,000 kills came at random times, with 4 seeds.
  Each name led to a process that lives and that acts by this name. The same check found each of three wrong designs that the probe can run.
- **How it works:** the command exchanges the names. A process that loses the command looks at which socket file has the name now. When it is its own file,
  the process is the program, else it is the copy.
- **The automatic copy** takes the place 0.1 to 0.2 ms after a crash or a kill of the program. After a good end, it stays a copy.
- **The terminal:** the command follows the name, Ctrl-C reaches only the process with the name, and the exit code is that of this process. For this, each
  instance has a process group of its own, and the command gives the terminal to the group that has the name.
- **One case is open:** the code of `--then` fails in an automatic copy, and the program does not live any more. In the probe, the names go back, and the
  name of the program leads to nobody.

### 9.5 The text

The probe took 85 documents of the examples of the editor, with 8,355 values.

| Print | At most 10,000 bytes | Longer | Leads to itself | A function, or no text |
|---|---|---|---|---|
| each field, also the fields of a `Cell` that lead to other cells | 7,358 | 452 | 148 | 397 |
| only the value of each `Cell` | 8,117 | 88 | 150 | 0 |
| the same, for the 85 whole documents | 62 | 16 | 7 | 0 |

- **A document that was on the screen needs the second print.** After 100 keys, 1 of the 56 values of a JSON document has a text with each field, and all 56
  have one with only the values. The print of `evaluate` shows each field, so it is the first row of the table for each application with cells.
- **No text gave another value.** The probe read 5,508 texts again: 5,007 gave an equal value, and 501 gave none, because the simple reader of the
  probe does not know how to make each struct. Of 59 whole documents, 44 came back.

### 9.6 The proposals 15 to 21

These were proposals of the assistant. **The owner approved them on 2026-12-22:** "yes, approve the proposals, merge, push and start step 2". The sections 3
to 7 have them.

| | Proposal | Rejected |
|---|---|---|
| 15 | **The copy searches its own memory at its start** and gives back the free pages. `copy-instance` answers after this, about 0.1 s later. The program does not wait for it. | No search: the copy then costs 262 to 453 MB in place of 9 to 356. A search in the program before the copy: the program stands still for 109 ms. |
| 16 | **Measure 3 gets two limits:** 75 MB when 10 of the 79 documents change, and 2.5 times the live data, 375 MB, when all change. Proposal 11 refuses a copy when the memory is not there, and `giulia instances` shows the cost of each copy. | One limit of 150 MB. It needs a search that moves the values out of the shared pages, and the copy then costs these pages at once. |
| 17 | **The rules of section 9.2 go into section 3.4.** Shared memory of a C library becomes memory of the copy, so it is no limit any more. | Only the rows of today: 14 of the 18 tests are right only with rules for all of them. |
| 18 | **The application says how to close and how to open its window,** with the two codes `--close` and `--open` of an instance, as in decision F of the plan of stage 4. `copy-instance` runs `--close`, makes the copy, and runs `--open` in the program again. So the window goes away for a moment. `exchange-instances` runs `--close` in the program and `--open` in the copy. `--open` takes the place of `--restore` in the sections 3.2, 3.5 and 3.7, and `--then` runs before it. An application without a window needs no code. | The window library one more time in each copy (`dlmopen`): it works 6 to 15 times in a row. A window in a process of its own: the owner said on 2026-12-22 for the plan of stage 4 that this "is fine but not in the editor". |
| 19 | **An instance ends with `_exit`,** after it ran its own ends. | `exit`, as today. A copy with a graphics driver then stays for ever. |
| 20 | **When `--then` fails and the program does not live any more, the copy keeps the name,** with all its tasks held. The command prints the fault. A request can then look at the data and correct it. | The names go back. The name then leads to nobody. |
| 21 | **An application with cells has a function that gives its data without them,** and the agent calls it, as in `evaluate before 'get_content(document)'`. The system gets nothing new, and proposal 14 stays. | A print of the system that knows `Cell`. Or a print that calls a function of the application: this is a new mechanism, and the call in the request does the same. |

## 10. The results of step 2

An agent can copy an instance, give the copy the program of another branch, and ask it, while the instance does not change.
[instance.md](../../documentation/package/runtime/instance.md#a-copy) says how it works, and
[decision 125](../../documentation/design/architecture-decisions.md#125-a-copy-of-an-instance-is-an-instance) says why.

**The *Done when*,** measured through the server, with the commands of an agent. The table has 200,000 rows, and its code needs 3.4 s:

| | Time or memory |
|---|---|
| make the table one time | 3,445 ms |
| each of five copies, from the command to its answer | 9 to 11 ms |
| `update --branch` of each copy | 22 to 31 ms |
| the question in each copy, with its compile | 14 to 30 ms |
| the own memory of each copy after its question, beside a table of 15 MB | 2.0 MB |

The five answers are those of five new instances of the same branches, each of which made its table again. The table of the instance did not change.

With 8,000,000 rows and 308 MB, a copy takes requests after 140 to 150 ms, because it searches its memory first. The instance does not wait: a request that
came 30 ms after the start of the copy got its answer in 17 to 25 ms. The copy then has 5 MB of its own.

**The kills.** A build for the tests kills the instance or the copy at each of 6 new points. Through the server, 625 of 898 copies had a kill at a random
time, of the command, of the process of the request, of the instance or of the copy. After each one, each socket file led to an instance with all its values.

**What the work found:**

- **The server makes the socket file of a copy, and not the request.** In the first design, the request made the file and then told the server. The kills
  found the moment between these two steps: the file stayed, and its name was taken until the next start of the server. Now the server gives the socket its path,
  and writes its row at the same time.
- **`start` has the same fault, and had it before this plan.** There, the instance makes its file, and the server learns of it later. With a kill of the
  request in each of 528 starts, 24 files stayed without an instance. The correction is the same: the server makes the file. The first part of step 3 has it.
- **The server knows a copy only by its pair of sockets.** The parent of a copy is the instance and not the server. The end of the pair says when the last
  process of the copy ended, so the server needs no number of a process.
- **The copy answers the request, and not the instance.** So the answer says that the copy takes requests, and the instance does not wait for the search of
  the copy.
- **The search kept the list of its work.** This list has 8 bytes for each value that waits, so it was 61 MB long for the 8,000,000 rows. A copy had these
  pages as its own memory. Now it gives them back.
- **An instance waits only for its own backup.** It waited for the end of any child before. A copy that lives on is a child too.
- **`update --branch` also changes the variable `program`,** so that the code of the next requests reads and changes the new branch. This request runs on the
  connection of the update, so no other request comes between them.
- **A request that comes right after `update --branch`** can still go to the holder of the old branch for a moment. Its answer is right, because the instance
  says its branch. Only an edit by code is refused then, and the agent sends the request again.

**A choice of the assistant** that the plan did not have: the variable `GIULIA_COPY_RESERVE` of the server. It names megabytes that must stay free after a
copy, and it is 0 without it. The test of the refusal also uses it.

## 11. The results of step 3

An agent goes back to the copy from before an update with `giulia exchange-instances work before`, and reads the newer values from `before`.
[instance.md](../../documentation/package/runtime/instance.md#a-change-of-places) says how it works, and
[decision 132](../../documentation/design/architecture-decisions.md#132-the-server-changes-the-places-of-two-instances-in-one-step) says why.

**The first part: the server makes the socket file of `start` too.** 1,000 starts, of which 562 had a kill of the command, left no file without an instance.
Before it, 24 of 528 left one.

| | Time |
|---|---|
| the change of places, from the command to its answer | 0.8 ms, and at most 3.0 ms in 100 |
| with a short code in `--then` | 1.4 ms |
| with a code in both options | 1.7 ms |

**The kills.** In 4,404 rounds, a kill hit the command, the process of the request, the program or the copy at a random time, or nothing. After each round, each name
led to an instance that has this name, the values of each process that lived were there, and a copy that had the place had run the code of `--then`. When the
program was gone, the copy took its place with the next command.

**Many agents.** Three servers got 71,000 commands of six agents each in 80 s: changes of places in a chain of three instances, requests, copies and updates to another
branch. A fourth server, after the merge with the reads in the holder, got 10,308 commands that also read and edit the branch. No command failed, no command waited for ever, and
each value stayed.

**Faults and random requests.** 12 faults went into the code of the server and of the instance, one after the other, and the tests found each of them. The random comparison of the instances with
stock Julia ran 12 rounds with 600 requests, 82 updates and 139 kills, and found no difference.

**What the work found:**

- **The command can not change the names, as the probe did it.** Since step 2, the server deletes a socket file by the name in its row. When a command changes the
  files and leaves before the server knows it, the server deletes the file of the wrong process later. So the server changes the files and the rows.
- **A request that waited reaches the wrong process.** It connected to the process that had the name before the change. The process says its name in its state, so
  the request finds it and connects again. `evaluate`, `update`, `copy-instance`, `forget` and `stop` do this.
- **The message about a new branch went by the name of the instance.** Another request could change this name before the server read the message. Now the instance sends the
  message on its own control socket.
- **`collect` asks one instance after the other for its program.** A change of places in between could hide an instance from it. It is now refused then.

**The proposals of the assistant,** which the owner approved on 2026-12-22:

| | Proposal | Rejected |
|---|---|---|
| 22 | **The names change last,** after the code of `--then`. A fault or an agent that leaves then changes no name, and no name has to go back. The result of each case of section 3.5 and of proposal 20 is the same. | The first order of section 3.5: the names change, and then the code of `--then` runs in the new program. An agent that leaves in between, for example by a time limit of its command, leaves a program that runs without this code. From step 4 on, its tasks then continue, and Bob gets his letter two times. |
| 23 | **The server changes the names,** and tells each process its new name on the control socket. | Each process looks which socket file has its name, as in section 9.4. The server can change the names after the process looked. |
| 24 | **A copy can take the place of an instance that ended,** with the same command. Section 3.9 needs it: "the new code ends the program: the command". The row of an instance that ended stays in the server while a copy of it lives. | A command that gives an instance another name. |
| 25 | **The code of `--before` and of `--then` can not change the program of a branch.** The request can store one edit, and it belongs to one instance. | An edit for each code, which two instances then take or drop together. |
