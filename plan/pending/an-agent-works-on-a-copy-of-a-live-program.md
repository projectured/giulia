# An agent works on a copy of a live program

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with its proposals 1 to 14 (section 2). No step started. It is the plan of stage 5 of
> [the roadmap](the-roadmap.md). Step 1 is a probe and needs no other plan. Steps 2 and 3 need only step 1. Steps 4 and 5 need steps of plan E and of the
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
2. The process makes a copy of itself with `fork`, and its tasks continue.
3. The copy holds each task. It takes the rules of section 3.4 for its files and connections, and makes a socket file with its name.
4. The answer comes when the copy takes requests. When a part fails, the copy ends, and the program did not change.

**What a copy has:**

| Part of the program | In the copy |
|---|---|
| variables, values, the program table | all of it. Both processes share each page until one of them writes it. |
| the program of the branch | the same version, until an `update` |
| the safety level, the backup before a request | the same |
| a task that waited or computed | held. It continues where it was, when the agent says so. |
| a task inside of a C function | held. It gets an exception from this call when it continues, as in plan E. |
| a program that the instance started | It belongs to the program. A task that waits for its end gets an exception when it continues. |
| the code of `--restore` | the same |

**A held task keeps its own references.** `letters = String[]` in a copy gives the variable another list, and the task still has the old one. So the agent
changes the list itself, as `empty!(letters)` does.

**A copy of a copy** needs no rule, because a copy is an instance.

**The cost in memory.** A new copy costs the tables of its pages, and then each page that one of the two processes writes. So the two processes together
need at most the data one more time. A search moves no value out of a shared page
([decision 97](../../documentation/design/architecture-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)). While
a copy lives, the program therefore can not empty its older pages, and it needs more memory than without the copy. Step 1 measures how much.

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
| an ordinary file | the same file, at the same place, with a position of its own |
| a pipe, a connection, or a socket that waits for connections | an end that the other side closed: a read gives the end, and a write gives an exception |
| a list of waits, a watched file | its own list. A task that continues watches again, and does not learn what changed in between. |
| the terminal of a person | the same terminal |

- **A write into a file still changes the one file.** Decision C allows it. The agent stops the task that writes, or gives the copy another path.
- **The agent opens a new connection** when the copy needs one.
- **Memory that a C library shares with another process,** such as the pixels of a window, stays shared. Section 7 has this risk.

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
3. The program becomes a copy: all its tasks are held, and its connections close as in section 3.4. So its window goes away, also when the program does not
   work any more.
4. **The two names change.** This is the one moment: before it the old process is `mailer`, and after it the other one. Linux has one operation for it,
   `renameat2` with `RENAME_EXCHANGE`. The test of 2026-12-22 showed that it works for the socket files of two processes that run.
5. The code of `--then` runs in the new program. Without this option, the code of `--restore` runs, which opens the window again.
6. The tasks of the new program continue, but for those that the agent holds.

- **A fault in step 5** changes the names back. The old process runs its `--restore` code, and its tasks continue. The answer has the fault.
- **A process that ends in the middle:** each of the two processes finds out which name leads to it now, and acts by this name.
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
- **The code** runs in the copy first, for example `empty!(letters)`. Then the steps 4 to 6 of section 3.5 follow.
- **A copy that took the place is used up.** The new program has no automatic copy, until the agent makes one.

### 3.7 A program of a person

The plan of stage 4 lets a person start a program as an instance, with `giulia run <branch> <name> '<call>' --restore '<code>'`
([its section 3.7](a-live-program-takes-a-changed-struct.md#37-a-program-that-a-person-starts)). This plan adds:

- **The command follows the name.** After a change of places, the terminal, Ctrl-C and the exit code belong to the process that has the name now.
- **The commands work from each terminal.** A person whose window is broken can not reach an agent inside of the program. The person then types
  `giulia exchange-instances mailer before`.
- **A copy gets no signal of the terminal.** Ctrl-C ends only the program.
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
  can read.
- **A C library with threads of its own** loses them in a copy ([plan E](a-program-has-tasks-files-and-processes.md#17-risks)).
- **All copies are on one machine,** and they end when it stops. The store keeps nothing of them.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the design
stops the plan and asks the owner.

- [ ] **Step 1: the probe.** It changes no server and no compiler. It has five parts, in the folder `probe/`.
  1. *A copy that lives long.* [search-memory.c](../../probe/search-memory.c) has the pages, the search and the live values of the editor. The program works
     on while a copy stands still. Measure the memory of both processes, and the time and the result of each search, with and without the copy.
  2. *The outside.* A small C program with a file, a pipe, a connection, a watched file and shared memory, and a copy that follows section 3.4.
  3. *The window.* A program with SDL2 and a copy that change places two times. [The plan of the window](a-program-opens-a-window.md#3-what-the-measures-showed)
     found that the next draw in a copy did not end. Test the software renderer and OpenGL, a library that starts new in the copy, and a library that the
     copy loads a second time (`dlmopen`). Find also what the library does in the old process when its connection closes: a library that ends the process
     would destroy the newer data. Part 3 of step 1 of the plan of stage 4 has the same question for a backup. The plan that starts first
     does the common part.
  4. *The names.* The change of places with a kill at each point, a command that follows the name, Ctrl-C, and the pipe of `--automatic`.
  5. *The text.* Take the values in the open documents of the editor. Count those whose print has at most 10,000 bytes, and gives an equal value when it is
     read again.

  *Done when* this plan has the numbers of the measures 1 to 4 of section 5, and the owner saw what the probe found. The probe stops the plan when one of
  these measures does not hold, or when no way opens a window in a copy.
- [ ] **Step 2: the copy of an instance of an agent.** `copy-instance`, `update --branch`, `instances`, and the refusal when the memory is full.
  *Done when* an agent makes five copies of an instance with a table that took 3 s to make, gives each one the program of another branch, and each answer is
  that of a new instance of this branch with the same table. The instance did not change. A kill at each test point leaves the instance as it was. An
  instance that gets no request for an hour ends, and its copy does not.
  *Needs* step 1. The instances of today have no tasks, so it waits for no step of another plan. Only the server in the language has instances.
- [ ] **Step 3: the change of places.** Section 3.5 without tasks: the names, `--before`, `--then`, and the answers of a fault.
  *Done when* an agent updates an instance, goes back to the copy, and reads the newer values from the other process. A kill at each test point leaves two
  processes with two names, and each name leads to one of them.
  *Needs* step 2.
- [ ] **Step 4: the tasks and the outside.** Sections 3.3 and 3.4, the list of what a process did outside, and `--list`.
  *Done when* the program of section 1 goes back and Bob gets one letter, a request that waits for a held task ends and names it, and each row of the tables
  of sections 3.2, 3.3 and 3.4 has a test.
  *Needs* step 6 of [plan E](a-program-has-tasks-files-and-processes.md), the instances with tasks.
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

| | Measure | Limit |
|---|---|---|
| 1 | the program stands still for a copy, with the editor and 20 tasks | 20 ms |
| 2 | the own memory of a new copy of the editor, before its first request | 5 MB |
| 3 | the memory that a copy adds to the machine after the editor worked for one hour beside it | the live data one more time, 150 MB |
| 4 | the time of a search in the program while a copy lives, against the same search without a copy | 1.3 times |
| 5 | a change of places, from the command to the first task that continues, without the code of the application | 100 ms |
| 6 | a question on the editor: a copy, one request that reads one value, and the stop | 200 ms |
| 7 | the memory of 8 copies with 8 versions of a simulation with 500 MB, against the data and the pages that each copy writes | 1.1 times |
| 8 | lines that a held task wrote, in 10,000 random steps | 0 |
| 9 | changes of places that took effect in part | 0 |

What exists for the limits: the probe of plan E needed 2.6 ms for the `fork` of 150 MB with 8 threads and 20 tasks.

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 6. What changes in other plans and documents

- **[The roadmap](the-roadmap.md):** since 2026-12-22, stage 5 names this plan, section 5.2 has the decisions A to E, and section 7 says that only steps 4
  to 6 need other plans.
- **[Plan E](a-program-has-tasks-files-and-processes.md):** section 10 has the field `used_outside` for a request that failed. Step 4 of this plan gives the
  same list for each request.
- **[The plan of stage 4](a-live-program-takes-a-changed-struct.md):** its `--restart` stays. Its `--restore` is also the code that opens the window after a
  change of places.
- **[instance.md](../../documentation/package/runtime/instance.md):** the life of an instance, the commands, and a section about copies.
- **`collect`** needs no change. It asks each instance for its program, and a copy is an instance.

## 7. Risks

- **The window in a copy.** A thread of the graphics driver does not exist in a copy, and a draw then waits without an end. If no way of part 3 of the probe
  works, the way back serves programs without a window only, and the plan stops for the owner.
- **A C library ends the process** when its connection closes. The newer data is then lost at a change of places. Part 3 of the probe looks at this.
- **Shared memory of a C library.** Code that draws in the copy can write into the window of the program. Part 2 of the probe looks at this.
- **The program needs more memory while a copy lives,** because a search moves no value out of a shared page. An agent that forgets a copy keeps this cost.
  `giulia instances` shows it.
- **An agent forgets the tasks.** It continues all of them in a copy, and work is done two times. Decision C accepts this, and the field `outside` of the
  answer shows it.
- **An automatic copy repeats work,** because nobody looks at the list first. The agent asks for it only where this does no harm.
- **`InstanceRun.c` becomes Giulia in stage 3.** What steps 2 and 3 add there in C must be written again then.
- **Steps 4 and 5 wait for many steps of other plans.** Their design can change until then. So step 4 starts with a look at sections 3.3 to 3.7.

## 8. Not in this plan

- **A request that reads a variable of another process** (proposal 14).
- **A copy that is made alone,** each minute or before each update. The agent makes each copy.
- **A copy on another machine, or in a file.** The program saves its data with code of its own.
- **A comparison of the two processes,** which shows how their data differ.
- **A copy of an executable** ([its plan](a-program-becomes-an-executable.md)). It has no compiler and no server.
