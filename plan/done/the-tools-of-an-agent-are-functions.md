# The tools of an agent are functions

> **Status (2026-12-23):** done. The owner approved the plan on 2026-12-17 and decided the main points in a discussion. All 7 steps are done, and sections 10.1 to 10.15 say what
> each one gave. The proof has no difference in 10,000 requests. The limits of the measures 1 and 5 do not hold. The owner kept both, and
> [the plan of the holder](a-holder-keeps-the-program-of-a-branch.md#10-what-step-4-gave) measured them again. In a large program, agents with the tools need 42 % of the time
> and read 21 % more text than agents with text files ([section 10.15](#1015-the-design-of-the-comparison-in-a-large-program)). Its last part has three proposals of the assistant, which are not
> a part of this plan.

## 1. The goal

An agent reads a program, changes it, tries it, and repeats this. The compile and the tests of one edit take 4 to 53 ms
today. This plan gives the agent the tools for all the other work.

It answers one question:

**Can an agent do all its work with few commands and with code, and is the program never left in a half-done state?**

The tools know nothing about any project. They work in the same way for each program of Giulia.

### Where the time goes now

These counts come from the records of agent sessions on this machine, made on 2026-12-17:

| Fact | Number |
|---|---|
| The two sessions that built Giulia, about 7 hours together | 54 % of the time in commands, 46 % in the thought and the text of the agent |
| The part of the agent's own time before commands that change files | about 80 % |
| Text replacements in these two sessions | 1,279, and half of the text that the agents sent for them was old text |
| The mean size of such a replacement, and of a whole function of the compiler | 353 and 499 characters |

These agents worked with files and with Julia, because the compiler does not run in its own system yet. When it does, the
time in commands becomes small, and the agent's own time stays.

An edit by whole definitions needs no old text and no file, and it is not much longer. So `giulia set` stays the normal
way to edit, and this plan adds no command that changes a part of a definition.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | There are few commands, and the agent can use the same functions in its code. | the owner, 2026-12-17 |
| 2 | Text is always a fallback, also for the whole program: print, edit, parse. | the owner, 2026-12-17 |
| 3 | An instance is like a REPL. The agent manages its state. | the owner, 2026-12-17 |
| 4 | A request takes effect completely, or not at all. | the owner, 2026-12-17 |
| 5 | An instance takes new versions when the agent asks. The system only checks that no old value of a changed struct exists and that no changed function runs. It converts nothing, and it makes no value again without a request. Changed on 2026-12-22: [an update converts the values of a changed struct](../pending/a-live-program-takes-a-changed-struct.md), when the agent asks. | the owner, 2026-12-17, in the discussion about the port of the editor; the owner, 2026-12-22 |
| 6 | Giulia is for programs of any kind, and has no knowledge of projectured. | the owner, 2026-12-17 |
| 7 | `list` with a text prints the lines that contain it, a group limits a query, `uses` takes more than one name, and `compare` prints only the changed lines. | the owner, 2026-12-17, who accepted this proposal after step 1 |
| 8 | The backup of an instance is there by default. `giulia start --no-backup` makes an instance without it, for many short requests in a large instance, or for a C library with threads of its own. The rule for the branch has no such option. | the owner, 2026-12-18, who accepted this proposal |
| 9 | The run process prints a value in C until plan A gives the print of the language. Its text is the text that `repr(value; context = :limit => true)` gives in Julia for the same value: one line, Julia code, the first ten and the last ten items of a long array. | the owner, 2026-12-18: "Yes but print should follow Julia's print", and "Yes" to the form of `repr` |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

**What decision 4 replaced.** At first, code from an agent could only return a result. This does not fit a REPL, where code
must change the state. It also asked for a special form of code for an edit in many places.

## 3. An example

The program of the branch `agent-a` reads a large file and adds up a column. The sum is wrong.

```
giulia uses agent-a sum_column                                  which functions use it
giulia start agent-a work                                       an instance with the name `work`
giulia evaluate work 'table = read_table("large.csv")'          3 s; the instance keeps `table`
giulia evaluate work 'remove_empty_rows!(table)'                `table` stays changed
giulia evaluate work 'sum_column(table, 2)'                     the wrong sum
giulia set agent-a < new-text                                   a new body, and the results of the tests
giulia update work                                              the instance takes the new body
giulia evaluate work 'sum_column(table, 2)'                     the correct sum; nobody read the file again
giulia stop work
```

The second example gives a new argument to 40 callers of `sum_column`. It is one request and one edit:

```julia
for caller in find_callers(program, "sum_column")
    text = get_text(program, caller)
    set_text!(program, replace_text(text, "sum_column(table, ", "sum_column(table, limit, "))
end
```

If the code stops at caller 25, the branch is as it was before the request.

## 4. The tools

### Query the program

The shares are from 10,492 steps in which agents read something, in 11 sessions in all our projects. Many of them read
documents and records, and not code. Section 10.1 has the count for the steps that read code.

| What the agent wants to know | Share | Command | Function |
|---|---|---|---|
| Where is this used or defined? | 31 % | `giulia uses <branch> <thing>... [--in <group>...]` | `find_uses`, `find_callers` |
| What does this code say? | 34 % | `giulia show <branch> [<thing>...]` | `get_text` |
| What changed? | 22 % | `giulia compare <branch> <branch>` | `compare_programs` |
| What is there, and where is this text? | 12 % | `giulia list <branch> [<text>] [--in <group>...]` | `get_groups`, `find_definitions` |

- **`uses`** gives each place that uses a function, a struct, a field or a constant: the definition, and the text of the
  expression. It takes more than one thing. Today `show` gives only the callers of one function.
- **`show`** takes more than one thing, and a group is a thing too. Today it takes one, or prints the whole program.
- **`compare`** gives each definition that differs, with its changed lines. A definition that only one branch has comes with
  its whole text. `show` gives the whole text of the others.
- **`list`** has three forms. Alone, it gives the groups, each one with the number of its definitions. With `--in`, it gives a
  line for each definition of these groups: its name, the types of its arguments, its result type, and the first line of its
  comment. With a text, it gives the definitions that contain this text, and below each one the lines that contain it.
- **`--in` limits a query to some groups.** A group is what a file is in git. The function has the same limit as an argument.

Section 10.2 has the rules that step 2 added. [The command reference](../../documentation/guide/command-reference.md#the-queries) has an example of each answer.

### Change the program

| Command | State | Function |
|---|---|---|
| `giulia set <branch>` | exists; its answer also has the results of the tests | `set_text!` |
| `giulia set <branch> --whole` | exists | `set_whole_text!` |
| `giulia delete <branch> <thing>`, `bind` | exist; their answers also have the results of the tests | `delete_thing!`, `bind_thing!` |
| `giulia rename`, `move` | exist | `rename_thing!`, `move_thing!` |
| `giulia branch`, `merge`, `take`, `delete-branch` | exist, and the answer of `merge` also has the results of the tests; `take` comes with [the macros](../pending/the-macros-are-a-program-of-their-own.md) | none, because they are about more than one program |

- **`set`, `delete`, `bind` and `merge` give the results of the tests.** Each one stores the program first, so nothing is lost when the agent ends the command.
  The answer counts the tests that passed, and names each other one. `giulia test` stays.
- **`set --whole` is the fallback for the whole program.** The text is the whole program, so a definition that is not in it
  is deleted. The answer lists each deleted one. Without `--whole`, a text can not delete anything, because the system can
  not know that it is complete.
- **`show --numbers`** prints the form that git holds, with the number of each thing. A definition that gets another name in
  such a text is then still the same thing.

### Control the instances

| Command | What it does |
|---|---|
| `giulia start <branch> <name>` | starts an instance with the program that the branch has now |
| `giulia evaluate <name> <code>` | runs code in the instance; with `-`, the code is the input of the command |
| `giulia update <name>` | gives the instance the newest program of its branch |
| `giulia forget <name> <variable>...` | removes variables |
| `giulia stop <name>` | ends the instance |
| `giulia instances` | lists each instance and each program of `giulia run`: its branch, its program, its age, its memory, its variables with their types, and what runs now |

`giulia run` does not change. It is for a program that runs alone and follows its branch.

## 5. A request takes effect completely, or not at all

A request can change two things: the instance in which it runs, and the branch of this instance.

- **The instance.** Before the code runs, the process makes a copy of itself (`fork`). The copy is a backup, and it only
  waits. The code runs in the instance. When it ends well, the backup is thrown away. In each other case the instance ends,
  and the backup takes its place. The other cases are an error, a full stack, a limit, a crash, and an agent that ends the
  command. The server ends an instance only after the backup said that it is there, because an agent can end a request before
  the copy exists. *Changed during the work* (part 3.2): the backup ends the instance itself when the connection of the request closes, so the server
  ends no instance when an agent leaves.
- **The branch.** The server holds the changed program in memory until the code ends. Then it stores one program and moves
  the branch. So 40 changes are one edit, with one check, one compile and one run of the tests.
- **Both together.** The instance first says that the code ended, and it runs no more code of the agent. Then the server
  stores the edit, and then the backup ends. If the instance dies after the server stored the edit, the backup does not take
  its place. The instance is then gone, as after `stop`, and the answer says so.
- **An instance without a backup** (decision 8). When its code fails, the instance stays, and the answer says that the variables can be changed in part. A
  crash ends it with all its variables. The rule for the branch holds also for such an instance.
- **Another agent changed the branch in this time.** The edit of the request is merged into the newest program, as `set` does it. It fails only on a
  conflict, and then nothing takes effect. A request that only reads goes on with the program that it started with. *Changed during the work* (the
  owner, 2026-12-19): the request failed each time another agent changed the branch.
- **An update of the instance** is a request too, and follows the same rule.
- **An instance can still be lost,** but only when something outside of its code kills it, such as the system when memory is
  low. This occurs in three cases: no request runs, the request did not make its backup yet, or the backup was killed too.
  The branch is whole in each case, and the next answer says that the instance is gone.

**Why a copy is necessary.** `error` or a wrong index already leaves the code without an end of the process. But the
code can have changed half of the data before this point. Decision 25 of
[the design decisions](../../documentation/design/architecture-decisions.md#25-a-step-that-breaks-a-limit-does-not-end-the-program)
names this limit.

**What the rule can not cover:** the world outside. A file that the code wrote and a message that it sent stay. The answer
of a request that failed names each C function that ran and has no declaration that it depends only on its arguments.

### Three ways to use the copy

The owner proposed the second way on 2026-12-17. Its main point is that the instance stays the same process, with its
threads, its windows and its open libraries. The third way keeps this point and runs the code only once. That choice is a
proposal of the assistant.

| Way | Runs of the code | The instance after a good request | After a request that failed |
|---|---|---|---|
| The code runs in the copy, and the copy becomes the instance | 1 | a new process | the same process |
| The code runs in the copy as a trial. The copy is thrown away, and the code runs again in the instance | 2 | the same process | the same process |
| **The code runs in the instance, and the copy is a backup** | 1 | the same process | a new process |

The second run of a trial costs the same time again. It also writes each file and sends each message two times. It can end
in another way than the trial, for example when the code reads a clock or a file that changed. Then the half-done state is
there again.

A small program in C compared the three ways. An instance held a region of memory, and each request changed 1 MB of it. Each
sixth request crashed. The table has the medians as the range of five runs, four of them with 200 good requests and 40
crashes and one with 50 and 10, while other work used the machine:

| Memory of the instance | The copy takes over | Trial | Backup | Backup, after a crash |
|---|---|---|---|---|
| 10 MB | 0.4 to 1.7 ms | 0.7 to 2.0 ms | 0.4 to 0.9 ms | 0.5 to 1.3 ms |
| 100 MB | 0.9 to 6.7 ms | 2.8 to 12 ms | 0.8 to 5.9 ms | 1.3 to 12 ms |
| 1,000 MB | 20 to 34 ms | 43 to 96 ms | 41 to 80 ms | 65 to 130 ms |
| 100 MB, and the code computes for 100 ms (one run) | 106 ms | 211 ms | 107 ms | 110 ms |

The state was correct at the end of each run. The program is [instance-copy.c](../../probe/instance-copy.c).

## 6. An instance

- **A request is a function.** Its arguments are the variables of the instance, and its result is the value of the last
  expression with each new variable. So the language gets no global state, and the compiler checks a request as each other
  function. An error in the types is found before the code runs.
- **The variables belong to the instance,** and not to the program. A new request can give a variable another type.
- **A request holds no definitions.** A function or a struct goes into the branch, with `set`. A function that an agent
  needs for one hour is deleted later.
- **The memory is one region,** as for each run. It stays until the instance ends. `forget` gives no memory back, because
  there is no garbage collector. `instances` shows the memory, and an agent that needs it starts a new instance. The limit
  is 4 GB, as for each run.
- **The limit of the time** is 10 s of processor time, or the seconds that the agent gives with `--time`.
- **One request at a time.** A second request for the same instance waits. Instances do not wait for each other.
- **Nothing is kept in the store.** The value of a request depends on what the agent did before, so no other program can
  use it.
- **An instance that nobody uses ends** one hour after its last request, or when its branch is deleted or the server stops.
  The next request then says why the instance is gone.

### The update

The server applies the rule of decision 5. Between two requests no function runs, so only the structs matter. The type of
each variable is known. An update is refused when the type of a variable is or holds a struct that changed. The answer
names the variable and the way to the struct, such as `table.rows[...]`. When a field can hold a value of any type,
[the program gets its memory back](../pending/the-program-gets-its-memory-back.md) replaces this check with a look at the real values. The agent then does this:

```
giulia evaluate work 'saved = get_cells(table)'       arrays of numbers and texts
giulia forget work table
giulia update work
giulia evaluate work 'table = make_table(saved)'      a value of the new struct
```

**The system says what is old, and does nothing about it.** After a `set`, each answer of `evaluate` lists the functions that
the branch has in a newer version, until the agent sends `update`. The answer of `update` lists the functions that changed.
A variable that old code computed keeps its value.

## 7. The commands are functions

- **The tools are a program of their own,** written in Giulia. The server chooses its version, as it chooses the compiler.
  So a program does not name its tools, and no tool is in the program of an agent.
- **One table** gives each command of section 4 its function. *Changed during the work:* it comes after this plan, because it needs functions as values
  (section 12). The client sends the words of the command, and the server
  calls the function with them. The help is made from this table and from the comment above each function, so nobody writes
  it twice.
- **A request binds a name** in the program of the agent and in the tools. When both have the name, the request is refused.
  The error gives both numbers, as in the rules of the bound database.
- **`program` is a variable that each instance has.** It means the newest program of the branch. `get_program("main")` gives
  the one of another branch, which a request can only read.
- **A thing is a text,** such as `"sum_column"` or `"State.speed"`, as in the commands. The language has no functions as
  values yet.
- **The process asks the server** for each question and each change, through one connection. Only the server opens the store.
- **Text first, trees later.** `get_text` and `set_text!` need nothing new in the language. Functions that change a tree,
  such as `add_argument!`, use the type `Code` of the plan of the macros, and come after it.
- **The commands for instances have no function.** Code in an instance controls only this instance.

## 8. The answers

An answer is JSON, as today. It goes into the memory of an agent, so its size has a price:

```json
{"value": 4950, "type": "Int", "changed": ["total"], "milliseconds": 1.3,
 "newer": ["sum_column(Table, Int)"]}
```

- **The entries of an answer of `uses`, `list` and `compare` have at most 10,000 characters.** The answer says how many entries it left out. `--all` gives
  everything. `show` has no limit, because an agent that changes a cut text and sends it back loses the rest.
- **A large value is cut in its middle:** the first and the last elements, and the number of all of them.
- **An error in the code** gives the reason, the text of the expression, and that nothing took effect.

## 9. What changes in the system

- **The run process** gets a new way to work: it waits for requests, keeps its region between them, and makes a
  backup before each one.
- **The server** gets a list of the instances. `collect` keeps the code and the program of each one.
- **The store** does not change.
- **The documents** get a requirement for the tools of an agent, and a decision for each of these: the backup of an
  instance, the request as a function, the tools as a program, and the edit that waits for the end of the code. The entry
  of decision 23 says why `giulia run` has no such commands, and must name this plan. These are written: GR-AGENT-TOOLS,
  decisions 37 and 86 to 88, the entry of decision 23, and [the tools of an agent](../../documentation/design/agent-tools.md),
  which says how the built and the planned parts fit together.

## 10. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. Steps 2 to 7
come before step 7 of the plan of the compiler, because the agents that change the compiler then have these tools.

**The order.** The owner agreed on 2026-12-17 that step 2 starts before the server in Giulia exists. The things of a program, with
all their uses, are in the compiler, and the compiler is in Giulia. So the queries are functions of the language now, and only the lines
of Julia that read a command and write its answer are written again with the new server. The same holds for step 3. Two parts of step 2 need
the tools as a program of their own, so they come with step 6: the one table of section 7 with its help, and the calls of the queries from the code of an agent.
The owner agreed on 2026-12-18 that they move from step 4 to step 6, because the calls from code need the variable `program`. On 2026-12-19 the owner
agreed that the table leaves this plan, because it needs functions as values (10.6).

- [x] **Step 1: the probe.** It has two parts, and no compiler.
  *The instance:* the program of section 5, with deliberate kills at random moments, also between the last steps of a
  request.
  *The queries:* 300 random steps in which agents read code, from the records of the sessions. For each one, which of the
  four queries answers it, and with how many characters.
  *Done when* no kill leaves a half-done state, and the four queries answer at least 80 % of the steps. If they answer less,
  the report names what is missing, and the owner decides.
  *Done 2026-12-17*, see section 10.1. The first condition holds. The second one did not, and the owner accepted a change of
  the queries, with which they answer 90 to 91 %.
- [x] **Step 2: the queries.** `uses`, `compare`, `list` and `show` with more things, in the forms of section 4, as functions of the
  compiler and as commands. The same answer from a command and from the code of an agent comes with step 6, and the table and the help of section 7
  come after this plan (section 12).
  *Done when* `find_uses` agrees with a search in the contents of the whole program in 1,000 random programs, and the changed lines of `compare` make one
  text from the other.
  *Done 2026-12-17*, see section 10.2. Both conditions hold.
- [x] **Step 3: the edits by text.** The results of the tests in the answer of `set`, `set --whole`, and `show --numbers`.
  *Done when* `show` and then `set --whole` change nothing in 1,000 random programs, and random changes of the whole text
  give the program of this text.
  *Done 2026-12-17*, see section 10.3. Both conditions hold.
- [x] **Step 4: the instances.** `start`, `evaluate`, `forget`, `stop` and `instances`.
  *Done when* the example of section 3 runs without its `update`, and each case of section 5 that ends a request leaves the
  variables as they were.
  *Done 2026-12-18* on the branch `instances`, see 10.4. Both conditions hold. After the merge of `main` with the fix of the empty block of an array
  (90466e2), the 37 test files pass with 69,286 checks.
- [x] **Step 5: the update of an instance.**
  *Done when* the two examples with `update` run, and a struct that changed is refused in each place where a variable can
  hold it: a field, an array, and an array in a field.
  *Done 2026-12-19* on the branch `instance-update`, see 10.5. Both conditions hold.
- [x] **Step 6: code that reads and changes the program.** The variable `program`, with the functions of section 4. *Changed during the work:* the one
  table of section 7 leaves this plan (section 12). See 10.6.
  *Done when* the second example of section 3 makes one program, an error at caller 25 makes none, and two agents on one
  branch never lose an edit.
  *Done 2026-12-19* on the branch `program-by-code`, see 10.6. The three conditions hold, and each read gives in code what its command gives.
- [x] **Step 7: the proof, the measures and the comparison.** Section 11, with a report in this plan.
  *Parts 1 to 3 done 2026-12-19* on the branch `proof-of-the-tools`, see 10.8. The proof found a fault of the rule of a variable of a loop. The
  owner chose the rule of Julia, and the fix is done, see 10.9. The answer of `evaluate` shows at most 10,000 bytes of a value, as the owner
  agreed, and the proof of 200 rounds then has no difference, see 10.10. Parts 1 to 3 landed on 2026-12-22. The limits of
  `list` in measure 1 and of measure 5 do not hold. The owner kept both on 2026-12-22, and step 4 of
  [the plan of the holder](a-holder-keeps-the-program-of-a-branch.md#10-what-step-4-gave) measured them again. The ten tasks of part 4 are written, see
  10.11, and so are the command that runs the agents and the texts for them, see 10.12. A trial with four runs of a model worked, see 10.13. The 60 runs are done, see 10.14: each one
  is solved, and in this small program the tools cost a little more than text files. The design of the comparison in a large program is in
  10.15. The owner approved it on 2026-12-22, and its six steps are done: in 100 runs, all solved, the tools need 42 % of the time and 21 % more text to read.

### 10.1 What step 1 gave

**No kill leaves a half-done state.** [instance-kill.c](../../probe/instance-kill.c) has a server, an instance with variables, and
a branch. A request changes all variables and all definitions, one after the other, so a half-done state is visible. The probe
kills each process at each of 21 points, for each way in which the code can end. Then it kills one or two processes at random
times. Three runs gave this:

| | Number |
|---|---|
| requests | 65,334 |
| processes that were killed | 66,591 |
| requests with a half-done state, a wrong answer, or a process that was left | 0 |
| time of a good request, with the messages between the processes and 1.6 MB of memory | 0.6 to 1.0 ms in the median |

- **It found one fault of the design.** The agent ended a request before the instance had made its copy. The server then ended
  the instance, and there was no backup. Section 5 now says that the server waits for the backup.
- **The probe can fail.** Eight copies of the design each had one deliberate fault, for example a backup that ends before the
  edit is stored, or an edit that is not stored in one piece. The probe found all eight.
- **It is a model.** It has no compiler and no C library, and its store is one file. Steps 4 to 6 must show the same for the real
  system.

**The four queries answered 71 to 78 % of the steps,** in the form that this plan had before step 1. The records of 14 days have 38,253 steps in which an agent read code. From
320 random ones, 20 did not read code after all. Two judges looked at the other 300: the assistant, and a smaller model that did
not see the first judgement. They agree on 260 steps:

| What answers the step | The assistant | The second judge |
|---|---|---|
| `show` | 142 | 133 |
| `uses` | 57 | 50 |
| `list` | 19 | 13 |
| `compare` | 17 | 18 |
| **the four queries together** | **235 (78 %)** | **214 (71 %)** |
| missing: the lines that contain a text, such as `error(` or a part of a comment | 26 | 48 |
| missing: what is in one file, or which files there are | 10 | 10 |
| an old commit: git has it | 10 | 11 |
| imports, includes, the size of a file: these do not exist in Giulia | 15 | 16 |
| other | 4 | 1 |

**The size of the answers.** The numbers are characters, computed with the files of today. The steps that `list` answers were
not measured.

| Query | What the agents read: median, 90 % | What the query gives: median, 90 % |
|---|---|---|
| `show`, 105 pieces of files | 1,525 and 5,329 | 2,809 and 10,508, for the whole definitions |
| `uses`, 41 steps, in the files that the agent named | 988 and 10,797 | 839 and 7,525 |
| `uses`, the same steps, in the whole program | | 2,411 and 195,364; 9 of 41 are over 10,000 |
| `compare`, 120 commits of projectured | 11,177 and 39,117, for the diff of git | 35,817 and 266,763, for both texts of each definition |
| `compare` with only the changed lines of each definition | | 8,792 and 31,279 |

**The change of the queries.** The owner accepted it on 2026-12-17, and section 4 has it. It adds no command. With its first two
points, the queries answer 90 % of the steps for the first judge and 91 % for the second one.

1. **`list <text>` also prints each line that contains the text,** below the name of its definition.
2. **A group limits a query.** `uses` and `list` take `--in <group>`. `list --in <group>` gives the definitions of this group, and
   `list` alone gives the groups and not all definitions.
3. **`uses` takes more than one name.** 24 of the 41 steps asked for more than one.
4. **`compare` prints the changed lines of each definition,** and not both texts. `show` gives the whole text.

The scripts of this count and the 300 steps are not in the repository, because the records hold private text.

### 10.2 What step 2 gave

The four queries are functions in [Query.gl](../../compiler/Query.gl). [Query.jl](../../src/Query.jl) reads the words of a command and writes the JSON, and only this part is written again
with the new server.

**The rules that step 2 added.** They are proposals of the assistant:

- **A method has its own uses.** `uses main wrap` gives the calls of each method, and `uses main 'wrap(Int)'` only those that call this one. A call with an error counts for each method,
  because the checker does not know which one it means.
- **A name with more than one meaning is no error in `uses`.** The answer has an entry for each thing with this name. Under `unbound` are the definitions where the name has no thing yet.
- **`compare` goes from the first branch to the second one.** A definition is `changed`, or `bound` when its text is equal and a name in it means another thing. The definitions that only use
  a renamed thing are not in the answer.
- **A text in `list` is a part of one line,** with large and small letters as they are. It can stand in a comment, also in the one of a group.

**The proof.** 30,000 random programs, after random edits in which many things have the same name: 638,000 uses agree with a search in all contents that the parser of Julia reads, and 189,000
definitions with a random text agree with a search in all texts. The lines of `compare` made 77,000 changed definitions from the old ones. The random programs found two faults that the examples did not show:
`compare` did not say a new comment of a function when a method of this function changed too, and it gave a removed thing a name that another thing has now.

**The measures.** The median time of a request in a program with 10,000 functions:

| Request | What it reads | Time |
|---|---|---|
| `show` of one or three definitions | these definitions | 0.3 to 0.4 ms |
| `uses` of a function with 9 callers | the definitions that use it | 0.4 ms |
| `uses` of a constant with 9,000 users, in the server alone | the first 200 of them, and the number of the others | 6 to 12 ms |
| `list` | the groups | 1.2 ms |
| `list --in` with a group of 10,000 definitions | the first 200 of them | 1.6 ms |
| `list` with a text | each text | 3.8 ms |
| `compare` with 100 changed definitions | all contents, and the texts of these | 4.7 ms |

The limit of section 11 is 10 ms. [run-measures.jl](../../test/run-measures.jl) has these requests as number 10, but not the third one. The three that read much of the program need more time when other work fills the cache of the processor:
`list` with a text then needed up to 18 ms and `compare` up to 22 ms. The first search after the start of the compiler prints each definition, and needs about 0.15 s.

### 10.3 What step 3 gave

`set` and `set --whole` are functions in [Binder.gl](../../compiler/Binder.gl) and [WholeText.gl](../../compiler/WholeText.gl). [The command reference](../../documentation/guide/command-reference.md#the-edits-by-text) has the
form of the text, an example, and a table of what each of the two commands does.

**The rules that step 3 added.** They are proposals of the assistant:

- **The text of a program has a line for each group,** such as `# group motion.gl`. Without it, the way from the text back to the program loses the groups. `set` reads these lines too, so one
  text can give many groups new definitions.
- **`set --whole` also takes one group.** The text is then this group, and the others stay.
- **The order is the one of the text.** Without `--whole`, a thing that exists keeps its place.
- **An empty text is refused,** and also a text of a whole program without the line of a group, because both can come from a shell command that failed.
- **One text gives each thing one name.** A text that gives one thing two names, or one name to two things, is refused.
- **The exit code of `set` is 0 when the edit is stored,** also when a test does not pass. `giulia test` has the exit code of the tests.
- **`delete`, `bind` and `merge` also give the results of the tests,** because they can change them. This plan named only `set` first, and the owner accepted the three others on 2026-12-17.
  `rename` and `move` change no result, so they run no test.

**The proof.** The comparison `texts` makes random edits of random programs in which many things have the same name. In 1,000 rounds:

- 179,762 whole texts that did not change changed nothing, with and without the numbers.
- 54,648 random changes of a whole text gave the program of this text. The test makes the expected text from the parts of the text, and not from the program. 14,054 of these texts also went into an empty
  program, with `--whole` and without it, and all three programs have the same text.
- 24,959 random changes of a whole group gave the program that the whole text with this group gives.

**What the random texts found.** Six faults, and all are repaired. Three of them were in the edits before this step:

- A text could give a function two names. The last one held, and no error said so.
- Nobody could name one of two groups with the same name, because `set` and `move` did not read `motion₅₀.gl`.
- The answer of an edit with a new comment of a group said `bound` in place of `changed`.

**Deliberate faults.** [WholeTextTest.jl](../../test/WholeTextTest.jl) finds 115 of 126 random faults in `WholeText.gl`. The 11 others change nothing in what the compiler does.

**The measures.** The median time of a request in a program with 10,000 functions and 617 kB of text, after a change of one function:

| Request | Time | Memory that the compiler keeps |
|---|---|---|
| `set` with this function, and its tests | 10 to 30 ms | 0.3 MB |
| `show` of the whole program | 14 ms | 3.5 MB, and 100 MB the first time |
| `set --whole` with the whole program, and its tests | 100 ms | 70 MB |

The whole text is a fallback, and no limit was set for it. [run-measures.jl](../../test/run-measures.jl) now has 250 ms as number 11, a proposal of the assistant.

### 10.4 The design of step 4

Written on 2026-12-18, before the work. All choices are proposals of the assistant, but where a line names the owner.

**The parts of the system.**

```
agent ── giulia evaluate work 'code' ──> server ── a copy of the holder of the branch of `work` ──> instance `work` (a run process)
                                                    checks the code as a function, and compiles it     makes its backup, runs the code,
                                                    with the program of `work`                         and prints the value
```

- **An instance is a run process** with a new way to work, `giulia run-instance`. It maps the code file, as a test and a program that runs, and it keeps
  its region between two requests. Today `start_run` empties the region before each call.
- **The server knows each instance in the table of the holders** of [the plan of the holder](a-holder-keeps-the-program-of-a-branch.md): the same way to
  read the command before a process exists, to give a connection to a process, and to end a process after a pause. An instance ends one hour after its
  last request, and it does not count in the N of the holders.
- **A request goes to a copy of the holder of the branch of the instance.** The copy checks and compiles the code, and sends the machine code and the
  layout of the variables to the instance. When the instance has an older program than the holder, the copy reads that program from the store, as the
  plan of the holder does for `--from`.
- **The machine code of a request** goes into the code file, as each other block. Its key is its text for LLVM, so the same code with the same types of
  variables compiles one time. `collect` keeps the code and the program of each instance.

**A request is a function.** The copy makes a function from the code of the agent. Its arguments are the variables of the instance, with their types.
The compiler checks it as each other function, and the store gets no definition. Its result is a block in memory with the value of the last expression
and each variable that the code assigns at its top level. A variable that the code first assigns in a loop belongs to the loop, as in a function of
Julia. The REPL of Julia makes such a variable a variable of the session, so the comparison with Julia runs the code of a request as a function too.

**The answer.** As section 8: the value, its type, the names of the variables that the code assigned, the time, and the functions that the branch has in
a newer version. The value is the text that `repr(value; context = :limit => true)` gives in Julia, so an array of 10,000 numbers shows the first ten and
the last ten. A change in place, such as `push!(table.rows, row)`, is not in the list of the assigned variables.

**The backup.** Before the code runs, the instance makes a copy of itself with `fork`, and the copy waits on a pipe. When the code ends well, the copy
ends. When it fails, the instance ends, and the copy tells the server that it is the instance now. An instance from `start --no-backup` makes no copy.

**The update.** The copy compares the struct key of the type of each variable in the old and in the new program, as a program that runs does for its
state. A different key refuses the update, and the answer names the variable and the way to the struct, such as `table.rows[...]`.

**New mechanisms** that step 4 adds:

1. The run process keeps its region between two calls.
2. The compiler gets a question for the code that calls a request: it reads each variable from a block, and writes the result and each assigned
   variable into another block. It is like `ASK_CALLER`, but the types of the result block come from the check of the request.
3. The run process prints a value of each type: numbers, `Bool`, texts, arrays and structs, with the form and the cut of `repr` of Julia. The
   compiler gives it a description of each type, as the text of a state for a program that runs, but with pointers, arrays and texts.
4. The backup tells the server through its socket that it took the place of the instance.

**What the language does not have yet.** The block of the result is no value of the language: the code of the agent never sees it. So it needs no tuple.
But the print of mechanism 3 is a part of [plan A](../pending/the-language-gets-the-values-of-julia.md), in its step 4, and that step needs the closures and the type
parameters of plan B. Mechanism 3 is a print in C for the language of today, and plan A then prints a struct with its own method of `show`.
The comparison with Julia checks each printed value against the text of Julia. The language has no floats yet. When plan A adds them, the print must give
the digits of Julia: the shortest text that reads back as the same float, which `printf` of C does not give directly.

**The parts of step 4,** each with its tests and a commit:

1. ~~The compiler: a request as a function, its block of variables, and the description of the types for the print. The tests run the same code as a
   function in stock Julia.~~ **Done** (072210a): [Request.gl](../../compiler/Request.gl) and `ASK_REQUEST`. `RequestTest` has 80 checks, and the 34
   test files pass with 68,561 checks. The comparisons `language` (30 rounds), `proof` (10) and `programs` (10) find no difference.
2. ~~The run process: `run-instance`, the region that stays, the backup, and the print. A test in C kills the instance at each point of a request, as the
   probe of step 1 did.~~ **Done:** [InstanceRun.c](../../runtime/InstanceRun.c), [Print.c](../../runtime/Print.c) and `InstanceTest`, with 412 checks.
   The 35 test files pass with 68,907 checks. *Changed during the work:* the test of each point is in Julia, with a build of the run process that has
   test points, and not in C. See "Part 2 in detail".
3. ~~The server: `start`, `evaluate`, `forget`, `stop` and `instances`, with the table of the holders. This part starts after the plan of the holder
   lands.~~ **Done** (7fd99fc, 09fcf59): see "The work of part 3". `InstanceCommandTest` has 39 checks.
4. ~~The done condition of step 4: the example of section 3 without `update`, and each case of section 5 that ends a request.~~ **Done:** see "The
   work of part 4".

**Part 1 in detail.** All choices are proposals of the assistant.

- **A new question, `ASK_REQUEST`.** Its name is a text: the count of the variables of the instance, a line with the name and the type of each, and then
  the code. The answer has the errors with their lines in the code, or: the variables that the code gets, the type of its value, the variables that it
  gives back, the description of the type of the value, and the code for LLVM with the slots that it needs, as `ASK_CODE`. The first slot of this code is
  the request itself, and it gets the number 0.
- **The variables that a request gets.** A variable of the instance is an argument, except when the code first gives it a value at its top level, before
  any read. Only such a variable can get another type, as `x = "a"` when `x` was an `Int`. An assignment in an `if` or a loop changes the variable of the
  instance, as the REPL of Julia does, so the type must stay the same there.
- **The variables that a request gives back** are those that the code assigns, and that do not belong to a loop. Each has a flag in the result: an
  assignment sets it. A variable that no path assigned keeps its old value, or it does not come into the instance.
- **The value of a request** is the value of its last statement when this statement is an expression or an assignment. A statement that gives no
  value in the language gives the request no value: a loop, an `if`, and a call of a function without `return`, such as `push!`. The answer then has
  no value, where the REPL of Julia can show one. A `return` ends the request with its value. If two paths give values of two types, the request is
  refused, because a value has one type. *Changed during the work:* the design said that an `if` gives the value of its branch. But an `if` is no
  expression in the language, and a function without `return` gives no value, so the request follows the language and needs no rule of its own.
- **The code of a request** has the form of a caller, `request(table, unused, result, arguments)`, so the run process calls it as each caller. It reads
  each variable at its offset in the argument block, and writes the value, the flags and the variables at their offsets in the result block. The compiler
  computes the offsets, with the rules of LLVM for the size and the alignment of each type, and the run process uses the same offsets. The code does not
  mark a slot, because the request has none.
- **The description of a type** for the print is a text: for each type that the value can reach, its kind, its size, and the name that Julia prints. A
  struct has each field with its name, its type and its offset, and an array has the type of its elements. The server gives the names of the user in the
  place of the long numbers.
- **The tests** check the answers of `ASK_REQUEST`, and that LLVM compiles each code. A comparison runs each request as a function in stock Julia, and
  compares the types of the variables and of the value. The run of the code comes with part 2.

**Part 2 in detail.** All choices are proposals of the assistant, but where a line names the owner.

- **`giulia run-instance <code file>`** reads its requests from its input and writes its answers to its output. The start gives the slots, the entries,
  the memory limit and the backup flag. Then three requests: `evaluate` (the code, the time limit, and the offsets of the arguments, of the value and of
  the variables), `forget` (names), and `state` (the process, the bytes of the region in use, and the names). The head of `InstanceRun.c` gives the bytes.
  The server of part 3 speaks this form to the instance.
- **The region stays.** `keep_region` makes `start_run` keep the region of the runs before. A variable is a copy of the bytes of its place in the
  result block. A value that a variable points to stays in the region.
- **The order of the end of a request.** The test of each point found two faults of the first form, and the order now is:
  1. When the code ends well, the instance prints the value, writes `d` into the pipe, waits until the copy ends, and only then answers. A death of the
     instance after `d` loses the instance with no answer. The first form answered first and wrote `d` after it, so a death between the two gave two
     answers: `passed` from the instance, then `crashed` from the copy with the old variables.
  2. When the code fails, the instance writes `f`, the outcome and the text of the fault into the pipe, and ends. The copy writes the answer, so the
     process of the answer is the copy, which is the instance now. A message that is not complete gives the answer `crashed`.
  3. The instance ignores `SIGPIPE`. In the first form, a copy that something killed made the write of `d` kill the instance, and section 5 allows a loss
     only when both die.
- **The variables of an instance are held words of the search for free memory.** After the merge of the search of plan C (decisions 91 and 92), a
  run keeps its values in pages, and a search frees and moves values that no word of the stack reaches. The variables of an instance lie outside of
  the stack, so before each request the instance gives the bytes of all variables to `hold_words`: the search treats them as words of the stack, so
  their values live and their pages do not move. The kept region keeps the pages, the marks of the last search and the fixed values. A test makes
  60,000 short-lived values in three requests while other variables wait, with the settings of the tests that search after each 100 values and
  move each page. Without the held words, it fails.
- **A request can bring slots.** A request can make a type that the program did not make before, such as `Vector{Vector{Int}}`, and then needs the
  slot of its description (decision 90). So `evaluate` gives the count of the slots, which can grow, and the entries of the new slots.
- **Open: a fault of the moves of `main` shows on this branch.** The test "random faults in the compiler" of `ExplanationTest` puts the fault
  `index > 0` → `index > 1` into `find_checked_variable` of the compiler. With the compiler of this branch, the run of its tests then ends with "the
  array at … does not fit its elements at 0xfffffffffffffff6". It needs `GIULIA_MOVE_ALL`, it comes with the runtime of `main` too, and with the
  compiler of `main` the same fault gives a test that fails as it must. Code without C calls can not break memory, so the fault is in the moves.
- **The print** follows `repr(value; context = :limit => true)` of Julia 1.14, as decision 9 says: the type before an array when Julia shows it, the cut
  of an array with more than 20 elements, `Bool` as `1` and `0` in an array of `Bool`, unsigned numbers in hex, the escapes of a text, the bytes of a
  character that is not valid, and `#= circular reference @-d =#`. [Printable.h](../../runtime/Printable.h) has the 739 ranges of code points that
  `isprint` of Julia accepts; [make-printable.jl](../../test/make-printable.jl) makes it.
- **A new mechanism for the tests: test points.** A build with `-DTEST_POINTS` stops the instance, as a kill does, at the points that
  `GIULIA_TEST_POINTS` names, in its second request. The normal build has no such code. There are 13 points: 8 on the way of a request that ends well,
  3 on the way of one that fails, and 2 in the copy.
- **The tests** (`InstanceTest`):
  - the variables stay between requests, and `forget` removes one;
  - a request that fails takes no effect, with and without a backup;
  - the print equals `repr` of stock Julia for 38 values of all kinds, all code points in texts of 65,536 characters, and 200 texts of random bytes;
  - each point, and the points 2 and 13 together, for a request that ends well and one that fails: the outcome, and the variables after it, are those
    of a table in the test. A run with the first order fails at the points 5 and 6, and waits at point 7 for a second answer;
  - 60 kills at random times in a request of 4,000,000 numbers. A run gave 11 `crashed` with the old variables, 41 `passed` and then no instance, and 8
    with no answer.

**Part 3 in detail.** All choices are proposals of the assistant. The commands are in the server in the language only, as `write-seed` and `build`: the
holders are there, and the server in Julia answers them with the help.

- **The commands.**
  - `giulia start <branch> <name> [--no-backup]` is a command of its branch, so the holder of the branch answers it. The copy of the holder starts
    `giulia run-instance` beside the server with `CLONE_PARENT`, so the server is its parent and it ends with the server. The answer has the name, the
    branch, the program and the process.
  - `giulia evaluate <name> <code>`, with `-` for the input as the code. The server finds the branch of the instance in its table, and gives the request
    to the holder of that branch. The copy asks the instance for its variables and their types, checks and compiles the request with the program of the
    instance, and runs it there. The answer has the value, its type, the changed variables, the outcome and the milliseconds, or the errors of the
    compiler with their lines.
  - `giulia forget <name> <variable>...` and `giulia stop <name>`: a copy of the server sends the request to the instance.
  - `giulia instances`: a copy of the server asks each instance for its state: the name, the branch, the program, the process, the age, the memory, and
    the variables with their types. An instance that runs a request does not answer within 0.2 s, and the list says that it is busy.
  - A name has 1 to 64 letters, digits, `-` and `_`, because it is the name of a file.
- **The instance listens on a socket,** `instances/<name>` in the folder of the store, and takes one connection at a time. So a second request waits until
  the first one ends, without a lock, and each copy reaches the instance without the server. *Changed during the work:* 10.4 said that the server gives
  the connection to the process. But the instance compiles nothing, so the copy of the holder must talk with it, and a file of a socket lets it.
- **The row of an instance** in the table of the holders has the state `ROW_INSTANCE`, the text `<name>`, a line end and `<branch>`, the process, the
  program, and the end of a socket pair. It does not count in the N of the holders. After one hour without a request (`GIULIA_INSTANCE_PAUSE`, in
  seconds), the server sends `END` on the pair, and the instance ends between two requests. The row stays until each process of the instance closed its
  end of the pair, and then the server deletes the file of the socket. The backup has a copy of the end of the pair, so the row stays when the backup
  takes the place of the instance. *Changed during the work:* mechanism 4 of 10.4, a message of the backup to the server, is not necessary.
- **The backup watches the connection.** When the connection closes during the code, as when the agent ends the command and the server ends the copy of
  the holder, the backup ends the instance and takes its place. So the request takes no effect, as section 5 says.
- **The instance keeps the type of each variable,** because the server keeps nothing between two requests.
- **The machine code.** The copy gets the code of each slot that the request reaches with `use_code!`, and the code of the request as a block whose key
  is its text for LLVM. The instance maps the code file that was current at its start, and holds its lock, so `collect` does not delete the file. After
  `collect` wrote a new code file, `evaluate` is refused with the reason, and the agent starts a new instance. This is a limit of step 4.
- **The tests** start the server in the language: the variables stay between requests; a second request waits for the first; `stop`, `forget` and
  `instances`; a request that fails, and a kill of the copy of the holder during the code, leave the variables as they were; an instance ends after the
  pause and with the server; two instances of two branches do not wait for each other.

**The work of part 3:**

- [x] **3.1 The run process listens on a socket.** [InstanceRun.c](../../runtime/InstanceRun.c) reads the start from its input: the counts, the memory
  limit, the backup, the file of the control socket or -1, the program, the code file, the entries, and the texts of the path of the socket, the name
  and the branch. It writes one byte when it listens, and then reads nothing more from its input. Each request and each answer has the number of its
  bytes first, so a request that is not complete closes the connection, and the instance takes the next one. An answer to a connection that closed is
  no fault. `evaluate` gives the microseconds of the code; `forget` gives the names that it forgot; `state` gives the process, the memory, the program,
  the code file, the seconds since the start, the name, the branch, and the name and the type of each variable; `stop` ends the instance after its
  answer. *Found during the work:*
  - A request that does not fit the instance, as an argument with another type than its variable, a block with a wrong size, or an entry outside the
    code file, gets the outcome -1 and the reason. Before, the instance ended. `has_code` in [Program.c](../../runtime/Program.c) tells whether an
    offset lies in the code file, so the instance checks an offset before `get_code`, which ends the process.
  - The backup watches the connection for `POLLHUP` only, which comes when the client closed the connection. A client that only ends its writes still
    waits for its answer.
  - When the backup sees the close, it kills the instance only while the instance is its parent, and it is the instance then, also when the instance
    wrote `d` just before: nobody got an answer, so the request takes no effect.
  - The test has five new parts: the state and `forget`; a request that does not fit; a second connection that waits; a connection that closes during
    the code; and the control socket, with a message and with a close. `InstanceTest` has 525 to 535 checks: the kills at random times give a varying
    count. A mutation without the kill of the backup made the test of the close wait without end, so that test now waits at most 30 s.
- [x] **3.2 The commands in the server in the language.** [Instance.gl](../../server/Instance.gl) answers `start`, `evaluate`, `forget`, `stop` and
  `instances`; [Holder.gl](../../server/Holder.gl) keeps the rows of the instances, ends them after their pause, and deletes their socket files.
  `delete-branch` stops each instance of the branch. The server in Julia refuses the five commands: only the server in the language has instances.
  *Found during the work:*
  - `ask` gives an empty text for a question that needs the questions of its chain first. `find_question_text!` in
    [TestRun.gl](../../server/TestRun.gl) asks them, and `find_reached_slots` uses it too.
  - The names in a stored program are numbers of things. So the copy binds the names of the request to the things of the program of the instance, and
    the answer shows the names in the value, in the types and in the errors.
  - The code of a request is a block whose key is its text, with `use_request_code!` in [Code.gl](../../server/Code.gl).
  - A second `start` with a name that exists fails in the bind of the socket file, and the answer says that an instance with this name exists.
  - At its start, the server deletes the socket files of the instances of an earlier server, because those instances ended with it.
  - `start` needs the holders: with `GIULIA_HOLDERS=0` it is refused.
  - When the branch moved after the start of the instance, the answer of `evaluate` has `newer`: the newest program of the branch and the functions
    that it changed. The instance still runs the program of its start until `update`.
  - `delete-branch` asks each instance for its state before it reads the first answer, and then stops the instances of the branch. An instance that runs
    a request answers after the request, so `delete-branch` can wait up to the time limit of a request.
  - *Changed during the work:* section 5 says that the server ends an instance only after the backup said that it is there. The server never ends an
    instance when an agent leaves: the backup watches the connection and ends the instance itself. When the connection closed before the backup
    existed, the backup sees the close at once, because the close stays set on the connection. So the message of the backup is not necessary.
- [x] **3.3 The tests and the documents.** [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl) starts the server in the language: the variables
  stay between requests and a request that fails changes none; `newer` after a `set`; `forget`, `stop` and `instances`; a second request waits for the
  first, and an instance of another branch does not; `delete-branch` stops the instances of its branch; an agent that leaves during the code leaves the
  variables as they were; an instance ends after its pause and with the server. [agent-tools.md](../../documentation/design/agent-tools.md) and
  [system-anatomy.md](../../documentation/design/system-anatomy.md) name the commands.
- **Limits that part 3 leaves open:**
  - A copy of a holder that is killed after the start of the instance and before its message to the server leaves an instance without a row. It ends
    with the server, and its process stays as a zombie of the server until then.
  - The answer shows the names in a value with the names of the program. A text value that holds the internal name of a thing shows that name too.
  - An instance that starts during a `delete-branch` of its branch, after the stops, lives until its pause.
  - The answer of a request that failed does not name the C functions that ran, as section 5 says.

**The work of part 4:**

- [x] **The example of section 3 without `update`.** `InstanceCommandTest` reads a file of rows with `open`, `read` and `close` of libc into the
  variable `table` of an instance, and then deletes the file. `remove_empty_rows!` changes the table in place, and `sum_column` gives the wrong sum.
  After a `set` with the fixed body, the instance still gives the wrong sum, because it keeps the program of its start, and the answer has `newer` with
  `sum_column(Table, Int)`. Nobody reads the file again.
- [x] **Each case of section 5 that ends a request.** `InstanceTest` runs each case with and without a backup: an error, a full stack, the time limit
  (0.5 s), the memory limit (64 MB), and a crash. With a backup, the variables are as they were after each case. Without a backup, the changes in place
  stay, the instance stays, and a crash ends it. `InstanceCommandTest` runs an error, a full stack, a crash and an agent that leaves through the
  commands. The commands have the fixed limits of 10 s and 4 GB, so the limits are tested in the run process with small values.
  *Found during the work:*
  - The state of an instance now has its backup flag. So the answer of a request that failed in an instance without a backup has a `note` that the
    variables can be changed in part, and `instances` shows `backup`.
  - An answer that does not come means that the instance ended and no backup took its place. The message says that its variables are gone.
  - A function that calls itself as `f(x + 1) + 1` becomes a loop in LLVM, and fills no stack. The tests use `0 - f(x - 1)`, as `TestRunTest` does.
- **Moved to step 6:** section 10 said that two parts of step 2 come with step 4: the one table of section 7 with its help, and the same answer from a
  command and from the code of an agent. The design of step 4 did not have them, and the calls from code need the variable `program` of step 6. The
  owner agreed on 2026-12-18 that both move to step 6. Until then, the help of the five commands of step 4 is written by hand in
  [Usage.gl](../../server/Usage.gl).

### 10.5 The design of step 5

Written on 2026-12-19, before the work. All choices are proposals of the assistant.

**The command.** `giulia update <name>` goes to the holder of the branch of the instance, as `evaluate` does. The copy reads the state of the instance and
the newest program of its branch.

- When the instance has the newest program, the answer says so, and nothing changes.
- Else the copy checks the type of each variable, as below. When a variable holds a struct that changed, the answer names the variable, the way to the
  struct and the struct, and nothing changes:
  `{"instance": "work", "program": 2, "newest": 3, "old_values": [{"variable": "table", "way": "table.rows[...]", "struct": "Row"}]}`.
- Else the copy runs `GC.gc()` in the instance with the old program, and then gives the instance the number of the new program. The answer has the new
  program and the functions that changed, as `newer` has them: `{"instance": "work", "program": 3, "old_program": 2, "changed": ["sum_column(Table, Int)"]}`.
  Then `evaluate` compiles with the new program, and its answers have no `newer`.

**The check of a variable.** The copy walks the type of each variable in the old and in the new program: each field of a struct, and the element of an
array. A struct changed when the new program does not have it, or when the count, the order, the names or the types of its fields differ, or the flag
`mutable`. A function puts nothing into memory, so only the structs count (decision 5). The way starts with the name of the variable, and adds `.field`
for a field and `[...]` for an element: `table.rows[...]`. The walk goes into each type one time, so a struct that holds itself ends the walk. A struct
that holds a changed struct does not change itself, but its value is refused too, because the way leads through it.

**Why a search first.** A value has the number of the slot of its type before it, and the search reads the description of the type in the table of the
instance. A page that got values after the last search has no marks, so the search goes from value to value there, with the size from the description.
Such a page can hold a value that no variable holds any more, of a struct that changed. After the update, a request can put the new description of this
struct into the table, and the search then reads a wrong size. A search before the update marks only the values that the variables reach, and after it
no page is new. So each later search reads only marked values, and the check accepted the type of each of them.

**A value whose address C keeps.** `fix_address!` keeps a value alive until `free_address!`, also when no variable holds it. The check does not know its
type, so the instance refuses the update while it has such a value, and the answer says how many it has.

**`--time`.** Section 6 says that the agent can give the seconds of a request with `--time`. Step 4 did not build it, so step 5 adds it to `evaluate`.

**Limits that stay.** After `collect` wrote a new code file, `update` is refused, as `evaluate` is, and the agent starts a new instance. No field can hold
a value of any type yet; when one can, [the program gets its memory back](../pending/the-program-gets-its-memory-back.md) replaces the check with a look at the real
values, as section 6 says.

**New mechanisms** that step 5 adds:

1. **A request `update` of the run process.** It takes the number of the new program, and it is refused while C keeps the address of a value. The
   instance keeps the number of its program only to give it in its state, so nothing else changes in it.
2. **The search before the change** is a request with the code `GC.gc()`, so it uses the request of step 4 and adds nothing to the run process.
   *Alternative:* the request `update` runs the search itself. But a search reads the stack of a run, and between two requests no run exists.
3. **The check walks the types of the variables in two programs.** The check of a run (decision 24, `compute_state_key`) knows only numbers and structs
   that can not change. So the check of an instance is a walk of its own, for arrays, texts, structs that can change, and structs that hold themselves.
   *Alternative:* `compute_state_key` for all types, and a comparison of the keys of each variable. A key says that a variable changed, but not the way
   to the struct.
4. **The refusal while C keeps an address.** *Alternative:* the instance gives the type of each such value in its state, and the copy checks it as the
   type of a variable. That needs one more list in the state, for a rare case.

**The parts of step 5,** each with its tests and a commit:

1. ~~The run process: the request `update`, with its test in `InstanceTest`.~~ **Done:** the request has the kind 5 and the number of the program.
   `get_fixed_count` of [Machine.c](../../runtime/Machine.c) gives the count of the values whose address C keeps. `InstanceTest` has 552 checks.
2. ~~The server: the command `update` with the check and the search first, `--time` for `evaluate`, and the help, with tests in
   `InstanceCommandTest`.~~ **Done:** `answer_update` and `find_old_values!` in [Instance.gl](../../server/Instance.gl). `--time` takes 1 to 3600
   seconds. `InstanceCommandTest` has 69 checks. *Found during the work:* a loop of about two seconds that the test measures first can end in less
   than one second, so the test of `--time` uses a loop that never ends.
3. ~~The done condition: the example of section 3 and the example of section 6 run with `update`, and a struct that changed is refused in each place
   where a variable can hold it: in the variable, in a field, in an array, and in an array in a field. Also: a value of a changed struct that no
   variable holds does not break a search after the update.~~ **Done:** `InstanceCommandTest` has 91 checks.
   - The example of section 3 gives the wrong sum, then the correct one after `update`, from the table that the instance read one time. The example
     of section 6 adds the field `weight` to `Row`: `update` names `table.rows[...]`, and `get_cells`, `forget`, `update` and `make_table` give a
     table of the new struct with the same sum.
   - A changed `Point` in `point`, `box.point`, `points[...]` and `shelf.points[...]` gives four refusals, and a struct that holds itself in another
     variable ends the walk. After a `forget` of the four, the update passes.
   - *Found during the work:* without the search before the change, the example of section 6 fails, and so does the test of a value of a changed struct
     that no variable holds. That test first passed without the search: the old value was the last one on its page, so a walk with the wrong size
     went past the end of the page and read nothing. The test now puts other values after the old one.

### 10.6 The design of step 6

**What the owner decided on 2026-12-19,** each with a "yes" to one question:

1. **The map.** `program` holds only the name of the branch. Each call of a tool is a question to the copy of the holder, on the connection of the
   request. The copy holds the edit of the request in memory. When the code ended well, the copy stores one program and the backup ends. Otherwise the
   copy stores nothing, and the backup takes the place of the instance.
2. **The way of a question.** The code sends it with a `ccall` to two C functions of the run process. The compiler and the language do not change.
3. **The program of the tools in an instance.** The owner asked for the more correct way, which combines better with the other features. The copy of
   the holder merges the program of the tools into the program of the instance, with the merge that exists, and stores the result as a program on no
   branch. A process runs one program, and Giulia joins programs only by a merge. The other way, a second program in which the compiler looks for a
   name, is a module system, and each part that reads a thing would then read two programs.
4. **Another agent changed the branch.** An edit by code is merged as `set` merges it, and fails only on a conflict. This changes section 5 and the
   cost of decision 88: a command and code then give the same result for the same edit.
5. **The one table of section 7.** The owner: "we need to make only one place but the language needs functions as values". The table needs
   functions as values in the form of section 8 of [plan B](../pending/a-call-selects-its-method-when-the-program-runs.md#8-closures-and-functions-as-values),
   on the open types of its step 2, and the keyword arguments and a variable number of arguments of
   [plan A](../pending/the-language-gets-the-values-of-julia.md). So step 6 is built without the table, and the table and its help leave this plan (section 12).
   Until then, the commands stay where they are now.
6. **A question is the words of a command.** `find_uses(program, ["sum_column"])` sends `uses <branch> sum_column --all`, and the tools read the JSON of
   the answer into a value. So a command and code go through the same path in the server, and give the same answer.

**Where each thing is.** These are proposals of the assistant, on the decisions above.

| Thing | Where it is |
|---|---|
| the text of the tools | the folder `tools/` of the repository, with the file `tools/groups`; the build puts it beside the executable, as the seed |
| the program of the tools | the branch `tools` of each store. A store without it gets it from these files at the start of the server, as it gets the branch `server`. An agent can change it as each branch. |
| the program of an instance | a stored merge of the program of its branch and the program of the branch `tools`: its parent is the program of the branch, and its origins are both. `start` and `update` find it, or store it. |
| `program` | a variable of each instance, of the struct `BranchProgram`, which holds the name of the branch. `start` sets it with a first request, `program = get_program("<branch>")`. |
| the newest program of the branch | the holder of the branch |
| the edit of a request | the held program in the memory of the copy of the holder, which is a copy of the process, so the holder does not see it |
| the work of each tool | the server: the code of the command |

**The program of the tools.** It has the functions of section 4 and `get_program`, each one a small function that sends the words of its command and
reads the JSON of the answer into a small struct of the tools. It also has `ask_server` and the JSON reader. It uses only the names that the language
knows, so it shares no thing with a program of an agent, and a test checks this. A name that both programs have is refused in a request that uses it,
with both numbers, because the binder already says that more than one thing has the name. A test, a program of `giulia run` and an executable have no
merge with the tools, so their code can not call a tool.

**A question.** The run process gets `giulia_send_question` and `giulia_read_answer`. The library of the `ccall` is the constant `RUN_PROCESS = ""`,
because `dlopen("")` gives the main program; a probe showed that `dlsym` then finds an exported function. *Found during the work:* this is not new. The
build links `giulia` with `-rdynamic`, so it exports each function, and the server already calls its own runtime with `const RUNTIME = ""`. A question is a message of a new kind on the connection of the
request, with the words and the input of a command. The copy answers it with `answer_request`, as for the agent. *Found during the work:* the time limit
of a request counts the processor time of the instance, so the wait for an answer does not count in it, and the signal of the limit waits until the end of
the exchange.

**The edit of a request.** The first edit question starts an edit of the held program of the branch, in the program that the branch had at the first
question of the request. Each edit question makes its edit and finishes it, so the next read sees it. An edit that the program refuses is an error of the
code, so the request fails, and nothing takes effect. An edit of another branch is refused, because a request changes only the branch of its instance. The
work checks first that one edit can be finished more than once, and that `list_changes` then gives each change since the start of the edit.

**The end of a request with an edit.** The instance keeps its backup until the copy says what took effect:

1. The code ended well. The instance prints the value and sends the answer, as today, but it does not tell the backup to end.
2. The copy stores the edit as `answer_edit` does: in the newest program, with the merge when the branch moved.
3. The copy sends `keep`, or `drop` when the merge gave a conflict.
4. With `keep`, the instance tells the backup to end, takes the new variables, and sends one byte. With `drop`, the instance gives the failure to the
   backup, which is the instance after it.
5. The answer has the fields of `evaluate` and those of `set`: the new program, the changed things and the results of the tests. With `drop`, it has the
   conflict, and the variables are as before.

A request without an edit ends as today. **When the copy dies in step 2 or 3,** for example because the agent left and the server ended the copy, the
instance can not know whether the edit is stored. Then the instance and its backup both end, so the instance is gone, as section 5 says for an instance
that dies after the store. The next request says that the instance ended at the end of a request, and that the branch can have its edit. The other way
is a message from the copy to the server, which keeps the copy alive until it sent its word.

**New mechanisms in this design.** The owner said "yes" to the five on 2026-12-19, with the end of the instance when the copy dies before its word:

1. The folder `tools/` and the branch `tools` of each store, made as the branch `server`.
2. The program of an instance as a stored merge, which `start` and `update` find or store.
3. The first request of `start`, which sets `program`.
4. The message of a question on the connection of a request, and the library `""` of the run process.
5. The words `keep` and `drop` at the end of a request with an edit, and the end of the instance when the copy dies before its word.

**The parts.** Each one ends with its tests green, the documents up to date, and one commit.

1. ~~*Found at the start of the step:* a fault of step 4. `collect` deleted the program of an instance whose branch had a newer program, although 10.4
   says that it keeps it. Then `instances` and `evaluate` answered "a fault in the server: the store has no program or check 2".~~ **Fixed:** `collect`
   asks each instance for its program before its transaction, and keeps this program and its code as those of a branch. An instance that runs a request
   does not answer, so `collect` is refused with its name until the request ends. `InstanceCommandTest` has 100 checks.
2. ~~The program of the tools and the program of an instance: the folder `tools/`, the branch `tools`, the stored merge, `program` at the start, and the
   refusal of a name that both programs have.~~ **Done:** `InstanceCommandTest` has 107 checks. `server/Tools.gl` has the branch, the merge and the first
   request, and `set_branch_from_files!` makes both the branch `server` and the branch `tools`. The answers show the parent of the merge, so `collect`
   also keeps it.
   - *Found during the work:* the branch `tools` comes at the first start of an instance, and not at the start of the server, so a store without an
     instance gets no programs of the tools. Each program after the first start of an instance has a number that is 3 larger: the empty program of the
     branch `tools`, its text, and the merge. The tests now read the number of a new program from the answer of `set`.
   - *Found during the work:* a request reads the merge from the store, because a holder keeps only the newest program of its branch. Step 4 did this
     only for an instance with an older program. Step 7 measures the cost.
   - *A limit:* two instances that start at the same time in a store without the branch `tools` can both try to make it, and one start then fails.
3. ~~The questions: the two C functions, the loop of the copy, and the tools that read: `find_uses`, `find_callers`, `get_text`, `compare_programs`,
   `get_groups` and `find_definitions`. The tests give the same answer from a command and from code for each one.~~ **Done:** `InstanceCommandTest` has
   130 checks. The copy of the holder answers each question in a copy of itself with a connection of its own to the store, so a command that is refused
   ends only that copy, and the code gets the reason as an error. The tools read the JSON of the answer with a small reader of their own.
   - *Found during the work:* the copy fixes the program of the branch at the start of the request, and not at the first question, so each read of a
     request sees the same program. A read of another branch sees its newest program.
   - *Found during the work:* the reads of a question take the holder, so `compare` now takes it too.
   - Until part 4, the copy refuses each command of a question that is not `uses`, `show`, `list` or `compare`.
4. ~~The edit of a request and its end: the tools that change the program, `keep` and `drop`, the merge as `set` does it, and a test point at each step
   of the end. The tests are the done condition of step 6.~~ **Done:** `InstanceCommandTest` has 162 checks and `InstanceTest` 608. The tools
   `set_text!`, `set_whole_text!`, `delete_thing!`, `rename_thing!`, `move_thing!` and `bind_thing!` send the words of their commands. 40 changes of
   the example are one new program, an error at caller 25 leaves the branch as it was, an edit of another agent during the code is merged, and a
   conflict changes nothing, also not the variables.
   - *Found during the work:* the edits of the compiler never end the process. They write the reason into the program. So the copy of the holder makes
     each edit itself, and a read, which a copy of it answers, sees the edits before it. An edit that the program refuses gives the code its reason, and
     the copy refuses each later edit of the request, so a code that goes on can not store a broken program.
   - *Found during the work:* the answer to each question says whether the request has an edit now. So the instance knows that its end waits for the
     word, and a request without an edit ends as before.
   - *Found during the work:* `answer_edit` and the end of a request share `store_edit!`, which gives a conflict or the errors of the merge as its
     answer and does not end the process. The copy says `keep` after the store and before the tests of the new program, so the instance waits only for
     the store. After `keep`, the copy is the next holder with the new program, as after `set`.
   - *Found during the work:* the instance writes `w` to its backup before the answer. From then on, a death of the instance, or a copy that ends before
     its word, ends the backup too. A backup that dies before `keep` loses nothing, and one that dies before `drop` ends the instance. The test points
     14 to 18 stop each step, and `InstanceTest` plays the copy of the holder, so it also ends the copy before its word.
   - The answer has the fields of `evaluate` and the field `edit` with the answer of `set`, or with the conflicts or the errors. Without a backup, `drop`
     keeps the variables of the request, and the answer says so.
5. ~~The documents: [the tools of an agent](../../documentation/design/agent-tools.md), [the anatomy](../../documentation/design/system-anatomy.md),
   decisions 87 and 88, and section 5 of this plan.~~ **Done:** decision 87 has the merge into the program of an instance and the rejected module
   system, and decision 88 has the merge as `set` does it as its cost. The random comparison `servers` gives no difference in 24 rounds.

### 10.7 The design of step 7

Step 7 adds no mechanism to the system. It adds a random comparison, a script of measures, and a report. Each choice below is a proposal of the
assistant.

**The proof is the random comparison `instances`** of `run-comparisons.jl`, in the new helper file `InstanceComparison.jl`. One round has 50 requests,
so `run-comparisons.jl instances 200` sends the 10,000 requests of section 11. A round:

1. makes a random program with the generator of the comparison `language`, with the text functions, a function `crash()` that raises `SIGABRT`, and a
   function `spin(n)` that computes for a time;
2. starts the server in the language in a new folder, puts the program into `main`, and starts the instance `work`;
3. loads the same program into a module of stock Julia, which runs each request as the REPL does (`REPL.softscope`). In this module, `crash()` throws;
4. sends 50 random requests, and checks each one.

| Kind of request | What it is |
| --- | --- |
| statements | statements of the generator over the variables of the instance: new variables, changes in place, calls, a value at the end. Some end with an error of the generator, such as an index out of the array or `error(...)`. |
| crash | statements, and then `crash()` |
| edit by code | `set_text!` of one to three functions with a new body from the generator, then statements. Some statements fail, so nothing takes effect. |
| edit by the agent | `set` of new bodies, and then `update` |
| kill | statements, `spin` and more statements. At a random time in the request, `SIGKILL` goes to the instance, to its backup, or to the copy of the holder that answers. |

An edit changes only the bodies of functions, with the same arguments and result type, so the module of Julia takes it as a new method.

**The three checks after each request**, as section 11 names them:

1. *Before or after.* The comparison reads each variable of the instance with `evaluate`, and the program of `main` with `show`. Both are those from
   before the request, or both are those from after it. The module of Julia has both states: a deep copy of its variables before the request, and the
   variables after it. An instance is gone only after a kill, and then `main` is whole. The round then starts a new instance, and the module forgets its
   variables.
2. *The values of Julia.* The outcome and the value of the request are those of the module: `passed` with the same text as
   `repr(value; context = :limit => true)`, or `failed` or `crashed` when Julia throws.
3. *An edit by code is `set`.* Before a request with an edit, the comparison points the branch `twin` at the program of `main`. When the edit took
   effect, it sends the same texts with `set twin`. `show main` and `show twin` give the same text, and the field `edit` of the answer has the test results
   of the answer of `set`.

**The measures are the part `--tools` of `test/run-measures.jl`**, with the server in the language. Since 2026-12-22 they are the groups `queries` and `instances` of
[the table of the measures](../pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md). *Changed during the work:* the design had a new
script, but `run-measures.jl` has the helpers, and its measure 10 is measure 1 here. Each one is the median of 100, after 5 that are not counted. A
time is the wall time of the command `giulia`, from its start to its end, as an agent waits for it.

| | Measure | How |
| --- | --- | --- |
| 1 | a query in a program with 10,000 functions | `uses`, `list`, `show` and `compare`, each in the program of `run-measures.jl` |
| 2 | `evaluate` of a new expression in an instance with 100 MB | a variable holds an array of 100 MB. Each request has a new text, so it compiles. |
| 3 | the same with 1,000 MB | |
| 4 | memory that a new instance has alone | `Private_Dirty` and `Private_Clean` of `smaps_rollup` after `start` |
| 5 | an edit of 100 definitions by code, against `set` with the same texts | one request with 100 `set_text!` calls, against one `set` with the same 100 definitions; each one changes a new limit, so each compiles |

**Measure 6 is a report** in this plan, as in step 1: the size of the answers against what agents read. The records of the sessions that built Giulia
have steps in which an agent read a file of `compiler/` or `server/`. For each one, the script asks the same question of a store with the branch
`server`: a read of lines becomes `show` of the definitions in these lines, and a search for a name becomes `uses` or `list`. The script is not in the
repository, because the records hold private text.

**The comparison with agents** uses a model, so it starts only on the word of the owner, after the other parts.

**The parts.** Each one ends with its tests green, the documents up to date, and one commit.

1. The comparison `instances`, and 10,000 requests without a difference. A difference stops the plan until its cause is known.
2. The script of measures 1 to 5, and their numbers in this plan.
3. The report of measure 6.
4. The comparison with agents, on the word of the owner.

### 10.8 What step 7 gave

**Part 1: the proof.** `run-comparisons.jl instances 200` ran in 6 processes, in 1,628 s. 199 of the 200 rounds have no difference. One round has a
difference, and its cause is known: a fault of the rule of a variable of a loop, below. The owner decides the fix.

| | Count |
|---|---|
| requests | 9,962: the round with the difference stops at its request 12 |
| outcome `passed`, `stopped`, `crashed` | 5,126, 2,311 and 962 |
| edits by code that took effect, each compared with `set` of the same texts in a twin branch | 1,157 |
| edits by the agent with `set`, then `update` | 1,196 |
| kills with `SIGKILL` | 1,969: 866 of the instance, 174 of its backup, 929 of another process of the request |
| instances that were gone after a kill, with `main` whole | 745 |
| variables that `forget` removed, so that an instance keeps at most 10 | 2,451 |

- **The comparison can fail.** With instances that `start --no-backup` made, 2 of 2 rounds found "the variables and the program are neither those
  from before nor those from after the request".
- **A fault of the comparison.** A backup that takes the place of the instance has a parent outside the server, because its parent ended. The first
  run looked for the instance in the tree of processes of the server. So it killed the instance in only 69 of 2,006 kills, and its backup never.
  The comparison now finds both from the process of the instance. That first run had no difference in 10,000 requests. A probe showed that such an
  instance ends with the server, also after a `kill -9` of the server.
- **Three differences with the REPL come from the rules of the language**, and the comparison counts them.
  [instance.md](../../documentation/package/runtime/instance.md) names them:
  - the last statement is a call that gives no value: 281 requests;
  - a branch that did not run sets a variable, and then a loop sets it: 5 requests. The REPL drops the variable, but a function of Julia keeps it,
    and so does the instance, because a request is a function (decision 86);
  - an error text with bytes that start no UTF-8 character gives U+FFFD in the answer.
- **A kill of the copy of the holder after its word `KEEP`** takes the answer away, but the edit took effect. The agent gets a fault of the server, and
  `show` tells whether the edit took effect. instance.md names it as a limit of today.
- **The fault: a variable that a loop sets first in the text is a variable of this loop** ([Checker.gl:363](../../compiler/Checker.gl)). In Julia, an
  assignment outside the loop makes the variable belong to the function, wherever it is in the text:

  ```julia
  if ncodeunits("ab") > 1
      for i in 1:1
          y = 5
      end
  else
      y = 7
  end
  ```

  | | The REPL of Julia | A function of Julia | A function of Giulia, with `return y` | An instance |
  |---|---|---|---|---|
  | `y` | 5 | 5 | refused: "a path reads y before it has a value" | no `y` |

  In a program, the checker refuses such code, so no value is wrong. A request reads no `y` and gives back each variable with a flag, so it passes,
  and the value of the loop is lost with no error.

**Part 2: the measures 1 to 5.** `run-measures.jl --tools` ran three times. The jobs of other sessions gave the machine a load of 7.3, 9.5 and 5.1 of
32 hardware threads. Each number is the median of 100. The limits of `list` in measure 1 and of measure 5 do not hold in any run.
The owner kept both limits on 2026-12-22. Step 4 of [the plan of the holder](a-holder-keeps-the-program-of-a-branch.md#10-what-step-4-gave) measured
them again, with each read in the holder itself and with a search for free memory in the holder. The table has the numbers before it.

| | Measure | Run 1 | Run 2 | Run 3 | Limit |
|---|---|---|---|---|---|
| 1 | `show main wrap`, 10,000 functions | 5.6 ms | 12.6 ms | 6.3 ms | 10 ms, holds in runs 1 and 3 |
| 1 | `show main wrap State work_1` | 5.2 ms | 12.7 ms | 6.3 ms | the same |
| 1 | `uses main wrap` | 12.8 ms | 12.8 ms | 6.3 ms | 10 ms, holds in run 3 |
| 1 | `compare main other` | 12.7 ms | 10.7 ms | 9.0 ms | 10 ms, holds in run 3 |
| 1 | `list main`, and `list main --in main.gl` | 21.4 and 21.8 ms | 20.4 and 21.0 ms | 17.8 and 19.0 ms | 10 ms, does not hold |
| 1 | `list main position` | 108.7 ms | 107.4 ms | 105.6 ms | 10 ms, does not hold |
| 2 | `evaluate` of a new expression in an instance with 100 MB, with its compile | not valid | 8.5 ms | 6.6 ms | 20 ms, holds |
| 3 | the same with 1,000 MB | not valid | 65.4 ms | 60.6 ms | 100 ms, holds |
| 4 | memory that a new instance has alone | 112 kB | 112 kB | 112 kB | 512 kB, holds |
| 5 | an edit of 100 definitions by code, more than `set` with the same texts | 118.9 ms | 121.8 ms | 122.4 ms | 20 ms, does not hold |

In measures 2 and 3, the field `memory` of `instances` gives 233 MB and 1,110 MB, because `push!` leaves the smaller arrays behind while a row grows.

- **A fault of the client, which the first run found.** `giulia evaluate <name> - --time <seconds>` sent no code, because the client read its input only
  when the last word is `-`. The server and the command reference take this form. So each request of measures 2 and 3 was refused with "the request
  holds no code". The client now also reads its input when the code of `evaluate` is `-` ([Client.c](../../runtime/Client.c)), and
  InstanceCommandTest checks this form.
- **Measure 1: each read runs in a copy of the holder of the branch.** The holder of 10,000 functions has 356 MB, and a copy of it costs 5 to 13 ms for
  each read. The cost changes with the load of the machine. Without holders (`GIULIA_HOLDERS=0`), the server reads the definitions from the store:

  | Query | Without holders | With holders |
  |---|---|---|
  | `show main wrap` | 1.2 ms | 6.1 to 13.4 ms |
  | `uses main wrap` | 1.4 ms | 5.9 to 13.3 ms |
  | `compare main other` | 3.9 ms | 8.0 to 15.0 ms |
  | `list main` | 90.2 ms | 18.6 to 21.5 ms |
  | `list main position` | 194.3 ms | 105.0 to 114.0 ms |

  A command that does no work (`instances` without an instance) takes 0.8 ms. `list` reads each of the 10,000 definitions, and `list <text>` also prints
  each one to search its text, because the store keeps no text. Step 4 of the plan of the holder, "the reads in the holder itself", removes the copy of
  each read.
- **The holder grows with each edit.** After each edit of 100 definitions with `update`, a read and a request take more time, and a new instance does
  not help:

  | Edits of 100 definitions | The holder | A request without an edit | `show main wrap` |
  |---|---|---|---|
  | 6 | 344 MB | 9.6 ms | 4.0 ms |
  | 18 | 580 MB | 20.7 ms | 7.0 ms |
  | 36 | 892 MB | 52.1 ms | 16.4 ms |
  | 60 | | 94.6 ms | 30.4 ms |

  The instance stays at 2 MB. The holder that makes an edit gives its place to its copy, and no search for free memory runs in the holder: step 4 of the
  plan of the holder adds it, after steps 2 and 3 of plan C. Measure 5 makes 210 edits of 100 definitions, so it measures this growth too.
- **Measure 5 with a new holder** and a load of about 1.2: an edit by code takes 155 to 208 ms, `set` 107 to 146 ms, so 37 to 68 ms more. A request that
  only computes the 100 texts takes about 24 ms. One call with all 100 definitions costs as much as 100 calls, so the count of the questions costs
  little. The rest is in the end of a request with an edit. The measures do not show the function, because `perf` can not name the functions of the
  server, which run from blocks that the runtime loads.
- **A read from code costs a copy.** Each read question makes a copy of the copy of the holder ([Tools.gl](../../server/Tools.gl)). In the program of
  measure 5, 100 calls of `get_text` take about 1,040 ms, so about 10 ms for each read.

**Part 3: the size of the answers against what agents read (measure 6).** A script outside the repository read 791 records of sessions, from
2026-09-24 to 2026-12-19. They have 202 reads of a file of Giulia and 135 searches. The script asked the same question of a store whose branch
`server` holds the 71 files of `server/groups`, with 1,038,336 characters. `set server --from 1 --whole` took them without a change.

- A read of a whole file becomes `show server <file>`.
- A read of lines becomes `show` of each definition that the lines touch, so the answer has each of these definitions whole.
- A search for a name becomes `uses` or `list`. The 110 searches with a regular expression have no query, and the table does not count them.
- A read counts its text as the agent got it, with the line numbers when the tool of the agent gave them.

12 questions failed, because the program of today has no definition with the name. The table does not count them. The numbers are characters.

| Question | Steps | What the agents read: median, 90 % | What the query gives: median, 90 % | Steps with a larger answer |
|---|---|---|---|---|
| a whole file, `show` | 32 | 12,456 and 27,885 | 11,600 and 29,145 | 12 |
| lines, `show` of their definitions | 156 | 3,956 and 10,146 | 5,888 and 14,969 | 150 |
| a search, `list` | 23 | 1,375 and 3,010 | 205 and 3,162 | 7 |
| a search, `uses` | 1 | 365 | 417 | 1 |
| **all 212 steps** | | **1,271,365 in total** | **1,659,999 in total, 31 % more** | |

- **For the same questions, the answers are not smaller.** In 150 of 156 reads of lines, the lines are a part of the definitions that they touch,
  and `show` gives these definitions whole. This agrees with the count of step 1 (10.1), which had 1,525 against 2,809 characters for `show`.
- **`list` gives less than a search** in 16 of 23 steps, because it gives the names of the definitions with the lines that have the text, and not
  each line of each file.
- **The size of one answer does not show the gain of the tools.** The count of the steps of an agent and its characters for a whole task come from the
  comparison with agents (part 4).

The scripts and the rows of this report are not in the repository, because the records hold private text.

### 10.9 The fix of the rule of a variable of a loop

**The decision.** The owner chose on 2026-12-19 that the checker follows the rule of Julia ("agreed", to the proposal against a refusal of such code
in a request). A variable that a scope assigns outside its loops belongs to this scope, wherever the loop is in the text. The scopes are the
function and each loop.

**What changes, with the code of 10.8:**

| | Before | After |
|---|---|---|
| a request | passes, and the instance has no `y` | passes, and the instance has `y = 5`, as the REPL |
| a function with `return y` | refused: "a path reads y before it has a value" | refused in the same way, because the loop can end before its first pass |

The reader keeps its rule: a read needs a value on each path, and the values of a loop do not count after it. Julia finds such a read only when the
program runs, so the language stays stricter there.

**The design.** Only [Checker.gl](../../compiler/Checker.gl) changes. The code generator gives each variable of the checker its own place, and a request
gives back each variable that the checker does not hide, so both follow.

1. For each open scope, the checker keeps the names that the scope assigns outside its loops. An `if` is no scope, so its branches count.
2. An assignment uses the visible variable of its name, as before. When none is visible, the new variable belongs to the outermost open scope that
   assigns the name outside its loops, or else to the innermost loop.
3. At the end of a loop, the checker hides only the variables that belong to this loop.
4. The variable of a `for` stays a new variable of its loop in each pass, as in Julia.

A name that holds values of two types, one in a loop and one outside it, is one variable now, so it can get the error of two types. The random programs
of the comparisons give each name one type.

**The tests.** A case in CheckerTest and in RequestTest, the comparisons `language` and `instances`, and the 38 test files.

**Done 2026-12-19, with two facts that changed the design:**

- The first form walked the names of each loop in each pass of the check. The form that stays builds the table of the names of the scopes only at
  the first new variable in a loop, with one walk of the function. A function without such a variable pays nothing.
- The table knows a loop by the number of its node. The seed makes the server of a clone, and its language has no `===`: SeedTest found this.

| Test | Result |
|---|---|
| CheckerTest, RequestTest, ReaderTest | 3 cases in CheckerTest in place of 1, and 1 more in RequestTest; the three files pass, 48,390 checks |
| comparison `language`, 20 rounds | no difference, 2,400 calls |
| comparison `instances`, seed 1025 | no difference |
| comparison `instances`, 200 rounds | 1 round with a difference, seed 1108; 9,950 requests, 1,530.3 s. The cause is older than the fix, below |
| the 38 files | 37 pass, 69,586 checks; ExplanationTest is over its limit of 3,000 MB, below |

**ExplanationTest and its limit of memory.** The owner decides.

- The test needs 2,943 to 2,971 MB without the change, in 6 runs, and 3,050 to 3,082 MB with it, in 8 runs. Its time does not change: 12 to 14 s.
- The memory is in the Julia process of the test, which runs the server with the whole compiler as a program. The live data of Julia in it is only
  22 to 58 MB, and `--heap-size-hint` in the processes of the tests changes nothing. So the peak is not garbage of Julia, and its cause is open.
- About 30 MB of the difference come from the larger compiler: 2,657 MB against 2,628 MB after the tests of main. The rest comes from other faults:
  the seed of the test takes the functions with a fault from the list of the functions that the tests use, and this list has three functions more. So
  the test now changes `is_sign` and not `is_signed`, for example.
- So the test had only about 50 MB of room before the change.

**What holds the memory,** measured on 2026-12-20 on the word of the owner ("yes, measure what holds the memory first"):

- At the peak, the process of the test has 3,097 MB of anonymous memory. Julia's live data is 38 MB, its compiled code 3 MB, and `malloc` has
  120 MB. Two mappings have 2,740 MB: the regions of [CompilerMemory.jl](../../src/CompilerMemory.jl), 16 GB each, which hold the values of the
  compiler when its machine code runs in this process. ExplanationTest uses the server in Julia, so this code runs in the process of the test.
- The steps, each measured after two collections of Julia:

  | Step | Memory of the process |
  | --- | --- |
  | start | 207 MB |
  | `main` has the compiler and its tests, and they pass | 1,310 MB |
  | 6 edits of one function, each with the tests and the text from before | 1,323 MB |
  | the branch `harmless`: 72 functions change | 2,484 MB |
  | `explain` on `harmless` | 2,707 MB |
  | `delete-branch harmless` and `delete-branch fault` | 2,707 MB |
  | the end of the server | 277 MB |

- The cause: `get_branch_state!` checks the program of a branch from the state of a known branch, and a call of the compiler puts all that it makes
  into the region of its arguments. So the values of each branch go into the region of the first program. A region becomes free only as a whole,
  so the delete of a branch frees nothing, and only the end of the server frees the memory. `runtests.jl` has one limit for all files.
- The decision of the owner on 2026-12-20 ("yes, raise the limit to 3,500 MB"): the limit of each test file is 3,500 MB. The test stays as it is.
  The server in Julia goes away when Giulia moves away from Julia, and the server in the language has its own collector.

SeedTest is near its limit of 60 s in both versions: 52.5 to 63.4 s without the change, and 56.4 to 59.6 s with
the form that stays, as the load changes.

**The count `scope_differences` is 10, against 5 before the fix.** This is the rule that the owner chose. The REPL makes the variable of a loop
local to the loop when no global of the name exists when the loop starts. An instance keeps the variable when the request also assigns it at its
top level, in a branch that did not run. Before the fix this held only when the `if` came first, and now it holds in both orders.
[instance.md](../../documentation/package/runtime/instance.md) says so.

**The difference at seed 1108.** The command `evaluate work3 v2_S01` of the comparison gets no answer in 30 s. The owner decides the fix.

- The fix of the rule of a loop does not cause it. Seed 1108 fails in 2 of 8 runs with the fix, and in 5 of 8 runs without it. The kills come at
  other times in each run, so the requests take other paths. The proof before the fix passed this seed by chance.
- The value of `v2_S01` holds the same values many times, and a cycle. The instance prints it as 207,793,397 bytes with 5,845,850 thing numbers,
  and the answer has 155,180,920 bytes after the names. Julia gives the same text: with a limit of 600 s for a command, the comparison finds no
  difference.
- The server needs about 130 s for this answer. The comparison runs it with the settings of the tests from `Setup.jl`: a search for free memory
  after each 100 values, a check after each call, and moves of all pages. Without them, an answer of 155 MB took 5 s.
- `perf` shows 73 % of the time of the copy of the holder in `search_pages`, from `allocate_in_pages`. The copy has about 500 MB.
  `write_stored_names` handles each thing number of the text alone: a new text, `get_number!`, `find_known_thing!` and `load_thing!`.

**Another fact.** `find_request_arguments` counts the name of a `for` as a use. So `for total in 1:2` gets the variable `total` of the instance as an
argument that the code does not read. The variable of the loop hides it, so no value changes.

### 10.10 The answer of `evaluate` shows at most 10,000 bytes of a value

**The decision.** The owner agreed on 2026-12-20 ("yes, I agree") that the print of a value stays exactly as in Julia, and that the answer of
`evaluate` shows at most 10,000 bytes of it, in the form `start ⋯ n bytes ⋯ end`. The proposal also had the time limit of the request cover the
print, and a lookup of each name once.

**What Julia does,** in Julia 1.14:

| Case | Julia's result |
|---|---|
| `repr(x; context = :limit => true)` of a text of 10,000 bytes | all 10,002 bytes |
| the REPL shows the same text | `"aaa…" ⋯ 9461 bytes ⋯ "…aaa"`: the start and the end |
| the REPL shows a struct that holds the same values in 3^12 places | all 11,160,265 bytes |

So `repr` has no limit, and the REPL limits only a long text on the screen. The answer is the screen of the agent, so the limit goes there, for
each value. Code keeps Julia's result.

**The design:**

- [x] 1. The print in [Print.c](../../runtime/Print.c) keeps the first 10,000 bytes and the last 4,950 bytes, and counts the bytes. A print of more
  than 10,000 bytes gives its first 5,000 bytes, ` ⋯ n bytes ⋯ ` and its last 4,950 bytes. The start ends before a byte that continues a
  character, and the end starts at the first byte of a character, so the text stays UTF-8. `n` counts the bytes between. The instance needs no
  memory for the bytes between.
- [x] 2. The print counts in the time limit of the request: it reads the processor time of the process after each 4,096 values, and stops when
  the request used its time. The request then has the outcome `time_over` and takes no effect, as a run over its time. A value whose print never
  ends stops so, as Ctrl-C stops the print in the REPL.
- [x] 3. The server puts the shown names into the description of the types, before it sends the description to the instance. The instance then
  prints the shown names, and the server does not change the printed text. This is the lookup of each name once, and the server can no longer
  change a text of the program that only looks like a thing number. **Changed at the merge with `main`, below: option D.**
- [x] 4. The comparison `instances` cuts Julia's text by the same rule. Decision 114 and
  [instance.md](../../documentation/package/runtime/instance.md) describe the limit. Decision 114 has its number because other branches have the
  decisions up to 113. **At the merges with `main` it became decision 116, then 117, and then 124.**

**The tests.** InstanceCommandTest: a text of 10,000 bytes stays whole; one of 10,001 bytes gets the cut, with 51 bytes between; a text of `é`
gets its cut at the start of a character; a value with 2^60 parts stops at `--time 1` with `time_over`, and the instance keeps its variables. Then
seed 1108 eight times, the proof of 200 rounds, and the 38 files.

**Done 2026-12-20: the facts of the build.**

- The time of the print: `run_evaluation` takes the processor time at the start of the call, and the print stops when this time plus the limit
  passed. A print that stops gives `time_over`, with the empty fault that a call over its time gives, and the backup takes the place of the instance.
- InstanceTest compared the print of each code point in 17 texts of 65,536 code points. The answer now shows only 10,000 bytes of such a text, so
  the test sends 1,341 texts of 832 code points: a code point has at most 12 bytes in the print (`\xed\xa0\x80`), so each answer is whole. The
  test takes 17.3 s, against 14.8 s.
- The speed of the print, for a value with shared parts (`make_shared_node`, 2^16 to 2^23 nodes): the instance prints 230 to 284 MB in a second,
  Julia 8.6 to 10.4 MB. Both give the same number of bytes. So in 10 s the instance prints about 2.4 GB, and Julia needs about 240 s and more than
  2.4 GB of memory for it.
- Seed 1108 with the limit: the answers are correct, but the comparison is slow. Of 7 runs, 3 end with no difference (21.9 s, 35.8 s, 309.2 s,
  757.6 s for a fourth), and 3 reach the bound of 15 minutes or the memory of 3 GB. The kills come at other times in each run, so some runs make
  a value whose print has more than 2.4 GB. Its read with `evaluate` ends with `time_over`, and `read_instance_variables` took this for a busy
  instance and asked again, up to 200 times. The model printed the same value in Julia for each variable, before and after each request.
- The comparison changes, a proposal of the assistant. The owner agreed on 2026-12-20 ("yes, I agree") that the comparison checks a print of more
  than 20 MB only by its start, and accepts `time_over` for it:
  - The model keeps the text of each value by a key of its print: the identity of the type of each part, the bytes of each number and text, and
    the place of each part that can change where the walk first saw it. The key of a value with 2^60 places in the print has 2,606 bytes. The
    model forgets the texts when it applies new texts of `main`, because a new struct changes how Julia names an older one.
  - The model prints at most 20 MB (`PRINT_BOUND`), in about 2 s. Up to this bound, the instance must give the exact cut text: it prints 20 MB in
    less than 0.1 s. Above it, the model keeps the start that the answer shows, and the instance must give `time_over` with the variables from
    before the request, or a text with the same start. The comparison counts these requests as `long_prints`.
  - A read of a variable has `--time 1`, and a read that ends with `time_over` gives the text `:time_over`, which only a `LongPrint` accepts.

**The results, 2026-12-20** (commit 052c8e5):

| Test | Result |
| --- | --- |
| InstanceCommandTest, InstanceTest, InstanceComparisonTest, RequestTest, DocumentationTest, BuildTest | pass, 2,419 checks |
| seed 1108 of the comparison `instances`, after the bound of the model | 4 of 4 runs with no difference, 43.2 to 95.2 s |
| comparison `instances`, 200 rounds, 4 processes | no difference; 10,000 requests, 2,185.9 s; `long_prints` 0, `scope_differences` 9, `unchecked_values` 4 |
| the 38 files, 6 processes | 36 pass, 70,934 checks. ExplanationTest goes over its 3,000 MB, as in 10.9. SeedTest needs 60.4 s, over its limit of 60 s |
| SeedTest alone, two times | 58.3 s and 56.9 s. Before the change it needed 52.5 to 59.5 s, so it was close to its limit already |

`long_prints` counts only the value of a request, and no request of the proof ends with a value whose print has more than 20 MB. In seed 1108,
a variable holds the long value: a run before a fix of the type of the kept texts stopped at the `LongPrint` of a variable.

**The merge with `main`, 2026-12-20.** SeedTest went over its limit of 60 s on the branch, and `main` has the split of the clone tests in three
files (d8cb361). The merge of `origin/main` at 95e583e had conflicts in 10 files:

- `main` changed the print: a type is the number of its slot, whose description lies in the table, and the names of the types lie beside the
  table, with the long numbers of things (decision 114 of `main`). The bound of the answer went into this print as `print_answer_value`, beside
  `print_value` of `main`, which prints the value of a broken `provides` whole for the fault.
- Under the loop rule of 10.9, `check_function_once` of `main` used `type` for an `Int` in a loop and for a `String` after it. As in Julia, this
  is one variable, so the compiler rejected its own function. The second one is now `result_name`.
- `check_result_conditions!` of `main` gives the checker a short list of variables for a `provides`. It now gives `variable_depths` the same
  length.
- The decision of this plan has the number 116, because `main` has the decisions up to 115.
- **The names.** Decision 114 of `main` gives the instance the names with the long numbers, and the server shows them in the names of now, so a
  rename needs no names in `update`. Item 3 above broke the test "the print of an instance names each type as the program names it now": after a
  rename and `update`, the request `shape` reaches only the slot of `Shape`, and the slot of `Round` kept the name of an earlier request. The
  assistant proposed options A to C, and then D on the question of the owner which one is the more correct and future proof one. The owner
  agreed on 2026-12-20 ("yes") to option D:
  - The instance keeps the long numbers. It keeps the first and the last 55,022 bytes of the print: a long number has 11 bytes and a name at
    least 1 byte, so these parts hold 5,001 and 4,950 bytes with names. It sends them with the bytes of the whole print, and with each name of a
    type that the print wrote and how often it wrote it. The server shows the names in the two parts, finds the size of the whole print with names
    from the counts, and cuts. Each name is looked up once.
  - Rejected: A, the names that the agent sees in the instance, which `update` sends again for each type of its walk; B, the same names for each
    type that the variables can hold, with each request; C, the whole print to the server. With A and B, a kept result keeps the names of its run,
    and each new kind of value that prints a name needs its own way into the instance.
  - Against item 3, the server again shows the names in a printed text, as for each run process of `main`. So a text of the program that looks
    like the long number of a thing changes in the start and the end of a print.
- The tests: "a long print shows the names that the program has now" renames the struct of a print of 2^8 to 2^13 nodes to `N` and to
  `NodeWithALongName`, shorter and longer than a long number. Texts of 80,000 and 200,000 bytes reach the server whole, and as their start and
  end. InstanceCommandTest and InstanceTest pass with 2,666 checks.

- [x] The merge of `origin/main` at 95e583e.
- [x] The merge of `origin/main` at 20596cc, which came during the first merge. Its decision 115 comes before 116.
- [x] The merge of `origin/main` at 2b3d62c, with step 6 of the conditions. Its decision 116 comes first, so the decision of this plan is 117.
- [x] The merge of `origin/main` at 41347e7, with the fix of the made slot by the session of the library plan.
- [x] The 40 files, with the memory limit of 3,500 MB. The run of 2026-12-20 with 6 processes: 39 pass with 71,968 checks. ExplanationTest
  stays below 3,500 MB, and SeedTest and the clone tests pass. The run after the merge of 41347e7 (01442e3): 39 pass with 72,006 checks,
  and InstanceComparisonTest has the difference of the third item below. After its fix, InstanceComparisonTest passes, and the 5 files that use
  the random generator of the language pass with 201 checks. Two faults of `main` and one fault of this branch came up:
  - The runner crashed with `EPIPE` in a run with 2 processes on 2 cores: after a file went over its time, [Workers.jl](../../test/Workers.jl)
    wrote its question for the tasks that wait to a job that had ended. The runner now takes a closed input as an answer
    (`ask_for_waiting_tasks`).
  - InstanceComparisonTest: the edit of the agent got "a fault in the server: the index 0 is outside, the number of elements is 97". The same
    two texts give the fault on `origin/main` 20596cc, in the server in Julia as `TypeError` in `find_error_slot`. The cause: `run_2` calls
    `f1(b1, b2; k3)`, and the compiler makes the slot `f1(UInt8, Symbol; k3::UInt32)` for the default values. After the edit, the default value
    `k2 = f5(...)` has an error, so the compiler names this made slot as the obstacle of `run_2`. Both servers give a made slot a check without
    errors and without an obstacle (`make_made_check` in `src/Questions.jl`), so the walk from `run_2` to the error finds none. The keywords
    are part 3 of step 3 of the plan of the library (94b1e66). The random programs meet it on this branch because its requests differ.
  - After the merge of 41347e7, InstanceComparisonTest found a difference: "the outcome is none, and Julia gives passed" after request 6, or
    "Julia gives stopped" after request 12. The times of the round decide which request shows it. The cause is on this branch:
    `make_new_text` in [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl) wrote a new text with only the plain arguments. The
    random functions of `main` have default values and keywords, so an edit removed the methods `f5(Vector{UInt8})` and
    `f5(Vector{UInt8}, Bool)`, which other functions and the request call. Stock Julia keeps the old methods of default values after a new
    definition, so the call runs there. The edit that showed the fault of the made slot above was such an edit. `make_new_text` now writes
    the arguments, the default values and the keywords with `make_arguments_text`, the same function as `make_function` (0726100), so the new
    text has the same methods. The difference stays for an edit that removes a method: Julia keeps the method, and the language removes it,
    because the program is its text. The comparison makes no such edit.
  - A first run of 20 rounds after this fix: 19 pass, and the round of seed 1002 stops in the model with `DomainError` of `sqrt`. The random
    programs of `main` call `sqrt`, and the model of an instance took only 5 kinds of exceptions as a stop. It now also takes `DomainError`,
    `StringIndexError`, `CodePointError` and `InvalidCharError`, as `LanguageRun.jl` does (5ed59c5). The comparison `language` checks the
    reasons of these stops. The round of seed 1002 then passes.
- [x] The proof of 200 rounds of the comparison `instances`, because the print of the instance changed.
  - The first run, 2026-12-20 with 4 processes: 6 of 200 rounds with a difference, 9,790 requests, 2,384.2 s. Seed 1080: "the value is
    nothing, and Julia gives "-0.0f0"". The request ends with `f5(false, [...])`, and `f5` has 3 arguments, the last 2 with a default value.
    A branch of `f5` has a `return` with no value, so the language gives no value, and Julia gives the value of the last statement. The
    comparison counts this case as `nothing_values`, but its table of value kinds had only the full count of arguments, `(f5, 3)`. So it
    checked the value of the call with 2 arguments. Alone on the commit before the fix, seeds 1106, 1120 and 1161 give the same kind of
    difference. Seed 1194 gives it in 1 of 3 runs: its request `f3(Char[], copy(v2_VectorS13), f3(); k1 = [S2()])` has 3 positional
    arguments, and the old count took the keywords as a fourth. Seed 1167 gives no difference in 9 runs on the commit before the fix. Its
    requests also depend on the answers after kills, so its round in the proof is not the round of a run alone. The runner showed the output
    only of the first round with a difference, so its cause is not known.
  - The fix (5fc3f05): the table of value kinds has each count of arguments that a call can give (`list_method_types`), and a call counts
    only its positional arguments. All 6 seeds then pass alone. The runner now writes the output of each other round with a difference
    into a file and names it (97ef3cf), so a difference that depends on the times of a round keeps its report.
  - The second run, 2026-12-20 with 4 processes: 200 rounds, no difference, 10,000 requests, 2,407.4 s. The counts: passed 5,200,
    stopped 2,180, crashed 941, kills 2,103 (instances 960, backups 198, others 945), gone 830, edits by code 1,218, edits of the agent
    1,170, updates 1,323, forgotten 2,643, nothing_values 341, unchecked_values 12, scope_differences 3, long_prints 0.
- [x] The merge of `origin/main` at 87a3c8f (4441514), with steps 1 to 3 of the plan of the facts. Its decisions 117 to 123 come first, so the
  decision of this plan is 124. Only two documents had a conflict.
- [x] The 40 files on the merge, 2026-12-22 with 4 processes: all pass, 72,366 checks, 154.4 s. Also 6 rounds of the comparison `instances` with
  the seeds 2000 to 2005: no difference, 300 requests.
- [x] The land of parts 1 to 3 on `main` and the push. The owner said yes on 2026-12-22.
- [x] The limits of the measures 1 and 5. The owner said on 2026-12-22: "yes, keep both limits and move them". They are the measures 1 and 7 of
  [the plan of the holder](a-holder-keeps-the-program-of-a-branch.md#5-the-proof-and-the-measures), after its step 4. Only part 4 is open here.

### 10.11 The ten tasks of the comparison

On 2026-12-22 the owner asked for the ten tasks, with their program and with the check that decides whether a task is solved, and without a run of the
agents. They are on the branch `agent-tasks`, in [test/agent-tasks/](../../test/agent-tasks/). Everything below is a proposal of the assistant.

**The program** is a small shop: items, customers, stock, orders, prices, invoices and reports. It has 13 files with about 1,190 lines, 45 of its functions are
tests, and it knows nothing of Giulia. It runs in Giulia and in stock Julia with the same results.

| | Task | What it asks of the agent |
|---|---|---|
| 1 | [find-callers](../../test/agent-tasks/1-find-callers/task.md) | a question: the 17 functions that reach `compute_part` directly or through others |
| 2 | [find-change](../../test/agent-tasks/2-find-change/task.md) | a question: which of 10 changed functions between two branches moves the total of an order by 0.26 EUR |
| 3 | [find-cause](../../test/agent-tasks/3-find-cause/task.md) | two tests fail, and the cause is a function far from them, whose own test passes |
| 4 | [free-shipping](../../test/agent-tasks/4-free-shipping/task.md) | a report of a customer, which no test shows; the correction needs a new test |
| 5 | [currency](../../test/agent-tasks/5-currency/task.md) | a new argument of a function, and of all functions on the way to it |
| 6 | [customer-number](../../test/agent-tasks/6-customer-number/task.md) | another name for a field and a function; three other structs have a field with the same name |
| 7 | [coupons](../../test/agent-tasks/7-coupons/task.md) | a new feature in the orders, the price, the invoice and the shop |
| 8 | [error-names](../../test/agent-tasks/8-error-names/task.md) | the same small change at 20 places in 9 files |
| 9 | [large-report](../../test/agent-tasks/9-large-report/task.md) | a fault that only much data shows: 200,000 orders, which take 2 to 3 s to make |
| 10 | [merge-taxes](../../test/agent-tasks/10-merge-taxes/task.md) | a merge with a conflict in the text, and with a new function that calls another one in its old form |

**The check** runs in stock Julia for both ways of work, so no way has a check of its own. It reads the text of `main` and the answer, defines the
program in a new module, and runs its tests, the tests of a solution, and some calls that the agent does not know. For a question, it computes the answer
from the program. In tasks 4 and 9, it puts the old functions back, and a new test must then fail.

**What is checked without an agent.** `test/check-agent-tasks.jl` found all ten tasks good. The check refuses the start of each task and 30 wrong
solutions, and accepts each solution, also in the text that Giulia prints. The merge of task 10 has a conflict in Giulia and in git.
In task 3, `explain` names the wrong call at once.

**What a reader of the result must know:**

- **The program is small.** An agent with text files can read all of it in one step. A larger program would show more of the queries, so the result is a lower limit for them.
- **Some tasks help one way.** Tasks 3 and 6 fit `explain` and `rename`. Tasks 7 and 8 have much new text, which costs the same in both ways.
- **The agent with text files has a normal project of Julia:** git, a search in files, and a command that runs the tests.

On 2026-12-22 the owner accepted the ten tasks.

### 10.12 The command that runs the agents, and the two texts

On 2026-12-22 the owner asked for the two texts and the command, without a run of an agent. They are on the branch `agent-tasks`. The choices below are proposals
of the assistant.

**The texts** are in [test/agent-tasks/ways/](../../test/agent-tasks/ways/). `tools.md` has about 4,300 characters, because an agent does not know Giulia. `files.md` has
about 700, because it knows Julia and git. `both.md` has the rules for both ways. Each command of the two texts ran once in the sandbox, and each limit of the language in
`tools.md` was tested with the server.

**The command** is [test/run-agent-tasks.jl](../../test/run-agent-tasks.jl). For each run, it makes a new folder with the program of the start, as a store with its server or
as a project of Julia in a git repository. It starts Claude Code there, counts, and checks the result in a process of its own.

- **Both ways have the same model, the same effort and the same tools of Claude Code.** Only the text and the form of the program differ.
- **An agent gets nothing of the person who starts it:** no instruction, no setting, no hook, no memory. A test with a mark in the file `CLAUDE.md` of a person showed that
  the request does not have it.
- **The sandbox.** The file tools reach only the folder of the run. Each shell command, the server of the store and the check run in a sandbox, where only the folder of the
  run can change, without a network and without the home folder. So an agent can not see the solutions.
- **The numbers.** A request is one use of a tool. *Sent* is the text of the agent and of its requests. *Read* is the first text and each result of a tool. The time is from the
  start of the agent to its end. A run that stops for a reason outside of the task, such as a limit of the account, has no result and does not count.
- **A check without a model.** With `--agent solution`, Claude Code runs, but a script answers in place of the model. All 20 runs, one for each task and way, are solved in less than a
  minute, together with the build. This run found that the shell of the agent did not find `julia`.
- **A model starts only with `--agent claude`.** Without `--agent`, the command starts nothing.

**Facts of the comparison that a reader must know,** besides those of 10.11:

- The text of the tools is longer, so each run with the tools starts with about 3,500 characters more to read.
- The versions of the program have no message in the store, so the commits of the git repository say only "A change of the shop".
- Claude Code shows only the start of an output of more than 30 KB and puts the rest into a file outside of the folder of the run. The whole program has 38 KB, so
  `tools.md` says to write it into a file first. `files.md` does not name this limit.

**The proposal for the run:** 3 runs for each task and way, so 60 runs, with `claude-opus-5-6` and the effort `high`, 4 at the same time, and at most 20 minutes for each one. The
runs then take at most about 5 hours.

### 10.13 The trial with four runs

On 2026-12-22 the owner agreed to a trial with a model: tasks 3 and 7, one time in each way, with `claude-opus-5-6` and the effort `high`, all four at the same time. Its
purpose was to check the command, the counts and the texts. One run for each way does not compare the two ways.

| Task | Way | Solved | Requests | Characters sent | Characters read | Seconds |
|---|---|---|---|---|---|---|
| 3, find-cause | tools | yes | 4 | 1,262 | 21,847 | 12 |
| 3, find-cause | files | yes | 3 | 1,204 | 15,427 | 9 |
| 7, coupons | tools | yes | 4 | 8,608 | 69,362 | 34 |
| 7, coupons | files | yes | 4 | 6,245 | 50,185 | 26 |

- **The command works with a model.** The four agents came to their end, no request had an error, and nothing was denied. A separate script counted the same
  numbers.
- **The agents understood the texts.** The agent with the tools used `explain`, `uses`, `set` with `--from`, and an instance for the errors that a test can not
  catch.
- **A run is short:** 9 to 34 s, and not minutes. At this pace, 60 runs with 4 at the same time take about 5 to 10 minutes.
- **The program is small enough to read as a whole.** In task 7, both agents read nearly all of it before their one edit. So the queries had nothing to save, and
  the agent with the tools read 38 % more in task 7 and 42 % more in task 3.
- **What cost characters with the tools:** the first text, 3,530 characters more; the answer of `test`, which names each function that a failed test
  used, 2 to 3 KB for two tests; the help of `giulia` and a search in `commands.md` and `language.md`; and whole definitions in an edit in place of the changed lines.

**The proposal of the assistant:** first the 60 runs with this program, because they are short and show how much the runs of one task differ. Then the same tasks in a
program that is too large to read as a whole, because only this shows what the queries save.

### 10.14 The 60 runs

On 2026-12-22 the owner agreed to the 60 runs: all ten tasks, three times in each way, with `claude-opus-5-6` and the effort `high`, 4 at the same time. They took about 6
minutes.

**The result: all 60 runs are solved, so only the cost differs. In this small program, the tools take the same time as text files, and need more requests and more
characters.** The table has the medians of three runs, as tools / files.

| Task | Requests | Characters sent | Characters read | Seconds |
|---|---|---|---|---|
| 1, find-callers | 5 / 4 | 1,775 / 1,434 | 42,988 / 42,360 | 14 / 12 |
| 2, find-change | 3 / 2 | 1,123 / 528 | 20,836 / 6,963 | 10 / 8 |
| 3, find-cause | 3 / 3 | 1,237 / 1,457 | 22,677 / 13,227 | 10 / 12 |
| 4, free-shipping | 4 / 3 | 2,716 / 1,909 | 35,768 / 32,001 | 16 / 14 |
| 5, currency | 5 / 4 | 7,468 / 3,811 | 64,602 / 54,156 | 29 / 21 |
| 6, customer-number | 5 / 3 | 1,888 / 2,019 | 28,390 / 28,011 | 13 / 16 |
| 7, coupons | 6 / 4 | 7,417 / 6,704 | 68,223 / 46,832 | 37 / 30 |
| 8, error-names | 3 / 4 | 1,112 / 1,782 | 21,828 / 49,378 | 10 / 15 |
| 9, large-report | 5 / 5 | 2,543 / 2,776 | 51,081 / 37,787 | 18 / 29 |
| 10, merge-taxes | 3 / 4 | 3,697 / 2,180 | 29,330 / 29,508 | 16 / 17 |
| the sum | 42 / 36 | 30,976 / 24,600 | 385,723 / 340,223 | 171 / 173 |
| tools against files | +17 % | +26 % | +13 % | −1 % |

**Three runs decide only a large difference.** The runs of one task differ much: with the tools, task 1 read 14,025, 42,988 and 56,461 characters.

**What an agent read, as the mean of a run:**

| | Tools | Files |
|---|---|---|
| the first text | 5,288 | 1,758 |
| `commands.md`, `language.md` | 2,641 | |
| the answers in JSON | 9,772 | |
| the program and all other output | 20,508 | 31,782 |

So the agents with the tools read a third less of the program and of other output. The first text, the documents and the JSON cost more than this saves.

**The commands of Giulia answer about four times faster.** The time of a run without the time of the model is 8.7 s with the tools and 37.9 s with files, as the sum of
the medians. The largest difference is task 9, with 2.4 s against 13.4 s. With files, each check of an agent starts Julia again. But the model needs most of the time of a run:
95 % with the tools and 78 % with files. So the tools save 29 s in the commands, and the model needs 27 s more.

**Where the tools cost less in total:** task 8, where one edit of the whole program replaces the edits of many files; the time of task 9; and the time of task 6, where all three
agents used `rename`.

**Where the tools cost more, and why:**

- **Task 2:** `compare` shows the changes as JSON, and git shows them in 2 requests. The agents then started an instance for each of the two branches.
- **Task 5:** the agents changed many definitions at once with a Python script over a text of the program, and sent about two times what `sed` in the files needs.
- **Task 7:** the agents read the language and the commands before they wrote new code, and they tried errors in an instance.
- **The answer of `test` and of `set`** names each function that a failed test used, 2 to 3 KB for two tests.
- **The agents did not trust the answer of an edit.** In 23 runs they ran `test` after an edit, although the answer has the results of each test that the edit
  reaches.

**How the agents used the tools.** `show` in 29 of the 30 runs, `set` in 25, `test` in 24, `list` in 23, `evaluate` with an instance in 18, `uses` in 13, `compare` in 6, and
`explain`, `rename` and `merge` in 3 each. 21 of 30 agents wrote the whole program into a file and worked with `grep` and Python on it. So this comparison shows mostly the
text of the program, and not the queries.

**Two faults of the command and the texts:**

- **`/tmp` was empty for each shell command,** so a file there was gone for the next one. It cost four runs with the tools an error or work done again. Some other runs, one of
  them with files, only wrote the file again. Without these four runs, the tools need 10 % more requests, send 23 % more, read 9 % more, and take 4 % less time. So the
  result does not change. `/tmp` is now the temporary folder of the run, and the script without a model checks it.
- **An output of more than 30 KB was lost** in four runs with files and in two with the tools. No agent opened the file with the rest. Both texts must name this limit
  before the next comparison.

**What the comparison does not show.** The program has 38 KB, and an agent reads it as a whole in two requests. The queries exist for a program where this is not possible. So the
question of this plan, if the tools make the cycle faster, is open for a large program.

**The proposal of the assistant:** the same ten tasks in a program of about 50 times this size, see 10.15.

### 10.15 The design of the comparison in a large program

On 2026-12-22 the owner asked for this design, and approved it.

**The question.** Does an agent need less time and less text with the tools than with text files, in a program that it can not read as a whole? The shop has 38 KB, so 10.14 could not
answer this.

#### What both ways can hold

A probe made a program from 50 copies of the shop with other names, and ran the commands of an agent in it, without a model. It has 1.7 MB, 49,280 lines, 6,777
definitions and 2,250 tests. An agent needs at least 57 commands to read it, because the shell shows at most 30 KB of an output.

| Giulia | Time | Stock Julia | Time |
|---|---|---|---|
| `uses` of `compute_part` | 0.02 s | `grep` | 0.0 s |
| `list` with a text | 0.3 s | load the program | 0.9 s |
| `set` of a function and its test | 0.4 s | one test | 1.1 s |
| `set` of `compute_part` | 0.6 s | print an invoice | 1.3 s |
| start an instance | 0.9 s | all tests | 36.6 s |
| `set --whole`, with a change of each error text | 5.7 s | | |

- **Both ways work at this size,** so 50 times is the size of the comparison. A program of 10 times the size has 340 KB, and an agent can still read it with 12 commands.
- **A run can start from a prepared store.** To store the whole program takes 17 s. A copy of the store and the start of its server take 0.1 s.
- **Two answers of Giulia have no limit.** After an edit that breaks 550 tests, the answers of `set` and `test` have 853 KB, because each problem names the functions that the
  test used. An agent then sees only the first 2 KB. `list`, `uses` and `compare` have a limit of 10,000 characters already.

#### Decision 1: a generator writes the program around the shop

The shop stays as it is, with its 13 groups. A generator adds about 60 other areas of the same company, such as vehicles, suppliers, repairs, contracts and staff. Each area has three
groups: its data, its rules and its reports. Together they have about 1.7 MB, 6,700 definitions and 2,000 tests.

- **A table has a row for each area:** the name of its thing, the fields with their kinds, and the areas that it uses. A kind is a text, an amount, a count, a day, a state, or
  a thing of another area. Each kind gives functions and tests, and most of them have two or three forms, as the code of a person has.
- **The areas use the shop and each other.** All of them use `text.gl`, some use `date.gl`, `money.gl` and `customer.gl`, and calls go through up to four areas.
- **The names follow the rule of the shop,** a verb and a thing, such as `find_vehicle_place`. So a search with `grep` for the name of a function is as exact as in the shop.
  Fields such as `code` and `day` are in many structs, as in the shop.
- **No random number.** The same table always gives the same text. The repository has the table and the generator, and not the 1.7 MB.

| The other way | Why not |
|---|---|
| copies of the shop with other names | each search finds 50 equal places, and no real program has that |
| a model writes the areas | 1.7 MB of text to check and to keep, and a new size needs a new text |
| a real program of Julia | Giulia does not have all of the language yet, and the model can know the program |

**What this can not show:** code of a generator is more regular than code of people. The ten tasks have their places in the shop, which a person can read, so the regular part is
mostly what an agent must search through.

#### Decision 2: the ten tasks stay, and five of them grow

The text, the solution and the check of a task stay. Five tasks get more places, because a large program has more of them:

| Task | What grows |
|---|---|
| 1, find-callers | 8 areas use `compute_part`, so the answer has about 70 names in place of 17 |
| 2, find-change | 40 definitions of other areas changed too, and none of them reaches an invoice |
| 5, currency | 6 areas show amounts, so about 40 functions more get the argument |
| 6, customer-number | 3 areas use a customer, and about 50 other structs have a field `code` |
| 8, error-names | each error of the program, about 900 places |

Tasks 3 and 10 get 40 changes in other areas in their history, so a search in it has more to read. Tasks 4, 7 and 9 only get the larger program around them. The generator knows tasks 5, 6 and
8: it can write the areas also in the form of the solution.

The check runs only the tests that reach a changed definition, because all tests take 37 s in stock Julia.

#### Decision 3: the answers of an edit and of `test` get the limit that `list` has

An answer shows at most 10,000 characters of its changes, problems and blocked definitions. `left_out` is the number of those that did not fit, and `--all` gives each one. It is the rule of
`list`, `uses` and `compare`, now also for `set`, `rename`, `delete`, `merge` and `test`. Without it, the comparison measures a fault that we know already.

**Nothing else in Giulia changes before the runs.** 10.14 names other costs, such as the long JSON and the functions that a failed test used. The runs show which of them count in a large
program, and the same command then measures each improvement.

#### Decision 4: the texts for the agents say only what the size needs

- `both.md` says that the program has about 1.7 MB and 60 areas, that it is too large to read as a whole, and that the rest of an output of more than 30 KB is lost.
- `tools.md` names the whole program in a file only for an edit of many definitions, and not as a way to read. It names `--all`.
- `files.md` stays. An agent knows `grep` and git.

#### Decision 5: 100 runs, and the rule for the result is fixed before them

- **All ten tasks, both ways, 5 runs each,** with the model, the effort and the tools of 10.14. A trial with 4 runs comes first: tasks 3 and 5, one time in each way.
- **The numbers:** solved or not, the requests, the characters sent and read, the time of the model, and the time of the commands.
- **The comparison of a number** is the mean of the ratio tools / files over the ten tasks, with each task of the same weight. It is a geometric mean, so 2 times and half give
  1. An interval comes from new samples of the runs. The 60 runs of 10.14 show what 5 runs can give: an interval of about 10 % to each side.

| The interval of a ratio | What the report says |
|---|---|
| all of it below 1 | the tools need less |
| 1 is inside | no difference is shown |
| all of it above 1 | the text files need less |

- **A way is less safe** when Fisher's exact test of the solved runs gives less than 5 %. If one way solves all 50 runs, this is 44 or fewer in the other one.
- **Two parts of the report have no rule:** which commands the agents used, and why a task cost more in one way.

#### What the comparison does not show

- **Stock Julia is what an agent finds,** a command that starts Julia each time. A session that stays open with Revise is faster. An agent has no such session here.
- **The model knows Julia, git and `grep` from its training,** and Giulia only from the text. So the result is about agents of today.

#### The steps

| | Step | Done when | Model |
|---|---|---|---|
| 1, done | the limit of the answers | the tests of these commands pass, and the edit of the probe gives an answer that the shell shows as a whole | no |
| 2, done | the generator and its table | all tests pass in stock Julia and in Giulia, and the sizes are those of decision 1 | no |
| 3, done | the ten tasks in the large program | `check-agent-tasks.jl` accepts each solution and refuses each wrong one | no |
| 4, done | the command with `--program large`, the texts and the numbers | the script without a model solves 20 of 20 runs, each one with a start of less than 2 s | no |
| 5, done | the trial with 4 runs | the four runs come to their end, and the counts are right | yes |
| 6, done | the 100 runs and the report | the table and the rule of decision 5 are in this plan | yes |

Steps 5 and 6 each wait for the word of the owner. The trial says how long the 100 runs take.

**Step 1, the limit of the answers,** is done on 2026-12-22, see [decision 133](../../documentation/design/architecture-decisions.md#133-the-lists-of-an-answer-share-its-room). The
edit of the probe that breaks 550 tests now gives an answer of 5.2 KB in place of 853 KB, and `test` gives 10 KB with 112 of the 550 problems. The work changed three things of decision 3:

- **`left_out` has a number for each list** of an edit and of `test`, and not one number. Otherwise an agent can not see if an error or only a change is missing.
- **The lists share the room,** and a list that is not complete has the number of the used functions or of the callers in place of their names. With the names, the room of an edit had space for a
  few problems only, and for none when a test uses hundreds of functions.
- **`move` and `bind` have the limit too,** because they give the same answer as the other edits, and so do the edits of the code of an instance.
- **The report of a small merge has no limit of its own,** a proposal of the assistant from the merge with `main` on 2026-12-23. On `main`, its lists, such as `missing`, had 10,000 characters
  for themselves and `left_out` was one number, so an answer could have two fields with this name. Now these lists share the first half with the changes and the faults, `left_out` names each
  list, and `--all` gives all entries. The numbers `with_used` and `still_open` come after the lists.
- **A short problem of a test has `call_count`** in place of the calls that waited, which `main` added to the answer, also a proposal of the assistant.
- **A fault that another session found after the land,** on 2026-12-23: the client read an input only when `-` was the last word, so `merge … - --all` lost its text and gave the conflict
  again without an error. The branch `input-before-all` corrects it, with a test that sends the text through the client in each order of the words.

**Step 2, the generator,** is done on 2026-12-22: [LargeProgram.jl](../../test/LargeProgram.jl), with the table [areas.txt](../../test/agent-tasks/areas.txt) and the text of the
functions in [area-parts.txt](../../test/agent-tasks/area-parts.txt). All 2,914 tests pass in stock Julia and in Giulia, and Giulia finds no error. The sizes are near those of decision 1:

| | Decision 1 | The program |
|---|---|---|
| Size | 1.7 MB | 1.65 MB |
| Definitions | 6,700 | 7,255 |
| Tests | 2,000 | 2,914 |
| Areas, groups | 60, 193 | 66, 211 |
| `list main --all` | under 30 KB | 20 KB |
| Functions that reach `compute_part` | 70 | 73 |
| Functions that get the currency | 40 | 36 |
| Places with an error | 900 | 756, and 20 in the shop |

- **The expected values of the tests are computed apart.** The generator has the sample values, and computes a sum or a count from them with its own code. So a wrong text of a function
  makes a test fail.
- **Each error has a call that ends with it,** in the text of the functions. The check of task 8 needs it.
- **A change in the history** gives a function another one of its forms, so the program does the same.

**Step 3, the ten tasks in the large program,** is done on 2026-12-22. `check-agent-tasks.jl --program large` accepts the ten solutions, and refuses the ten starts and all 35 wrong solutions. In each task, the
same tests fail at the start in Giulia and in stock Julia. The part `large` of a `Task.jl` says what is different in the large program, so the text of a task has one form for both programs.

- **In task 3, 136 tests fail at the start,** and 134 of them are tests of the areas. The function with the fault, `is_before`, is one that the areas use too. This stays, because it is what an
  agent finds in a large program: many tests that fail for one cause. The answer of `test` shows the first ones and the number of the others.
- **Each task and each wrong solution is checked in a process of its own.** Julia keeps the code of each program that it loads, so one process for all of them filled 6 GB.
- **The check needs 13 minutes** with one process, and 3 minutes for the shop.

**Step 4, the command with `--program large`,** is done on 2026-12-22. The script without a model solves 20 of 20 runs in the large program, and 40 of 40 in the shop with two
runs of each task. Each run starts in 0.2 s or less. In one run at a time, all 20 need 17 minutes, and 4 of them are for the stores.

- **A run gets a copy of a store that the command prepared.** The first store of the program takes half a minute, and a store for each task takes some seconds more. Task 2 gets a store of
  its own from the start, because in a copy the numbers of the versions would show which edits came later.
- **The comparison follows decision 5:** the geometric mean of the ratios, an interval of 95 % from 10,000 new samples of the runs, and Fisher's exact test. `check-agent-tasks.jl` checks them
  with numbers that have a known result.
- **The seconds of the model come from Claude Code,** which counts them apart. The other seconds of a run are those of the commands.

**The memory of the server in the large program.** The server keeps a process for each version that it holds, with 0.4 to 1 GB each. The process that compiles and tests a changed version needs
up to 2 GB more. With one run at a time, the script needed at most 4.3 GB. The memory is not one of the numbers of decision 5, so the report of the
runs can name it, but no rule uses it.

**Step 5, the trial with 4 runs,** is done on 2026-12-22, on the word of the owner. All four runs are solved, and no request had an error:

| Task | Way | Requests | Characters sent | Characters read | Seconds | Seconds of the model | Seconds of the commands |
|---|---|---|---|---|---|---|---|
| 3, find-cause | tools | 4 | 1,565 | 28,879 | 20 | 18 | 1 |
| 3, find-cause | files | 4 | 1,625 | 44,970 | 59 | 10 | 49 |
| 5, currency | tools | 8 | 7,893 | 86,077 | 44 | 40 | 4 |
| 5, currency | files | 9 | 6,158 | 87,366 | 91 | 33 | 58 |

- **The counts are right.** A second count, with other code, gives the same numbers for all four runs.
- **One run in each way shows no difference between the ways.** Only the seconds of the commands are far apart: with text files, both agents ran all tests two times, and
  the server runs only the tests that an edit reaches.
- **In task 5, both agents wrote a script** that finds and changes the functions. The one with the tools printed the whole program into a file for it. The rule of `tools.md` permits this for an
  edit of many definitions.
- **The time of step 6:** the four runs needed 70 s each with their checks, so 100 runs need about two hours one after the other, and about one hour with two at the same time.

**Step 6, the 100 runs,** is done on 2026-12-22, on the word of the owner: one run at a time, 92 minutes, at most 4.6 GB. No run stopped without a result. A second count, with other
code, gives the same requests, errors and characters for all 100 runs.

#### The result

**In the large program, both ways solve all 50 runs. With the tools, the commands need 8 % of the time, and the model needs the same time. The agents read 21 % more text and send
7 % more.** So the tools make a run faster, and they do not save text.

| Number | Tools / files | Interval of 95 % | What the rule of decision 5 says |
|---|---|---|---|
| requests | 1.00 | 0.93 to 1.07 | no difference is shown |
| characters sent | 1.07 | 1.01 to 1.14 | the text files need less |
| characters read | 1.21 | 1.11 to 1.32 | the text files need less |
| seconds of the model | 1.00 | 0.95 to 1.06 | no difference is shown |
| seconds of the commands | 0.08 | 0.07 to 0.09 | the tools need less |

Solved: 50 of 50 in both ways, so no way is shown to be less safe. The time of a whole run is not a number of decision 5. Its ratio is 0.42, with an interval of 0.40 to 0.43: 23 s against 54 s as the
mean of a run.

The table has the medians of five runs, as tools / files:

| Task | Requests | Characters sent | Characters read | Seconds | Seconds of the commands |
|---|---|---|---|---|---|
| 1, find-callers | 3 / 4 | 1,730 / 2,900 | 32,554 / 32,610 | 12 / 23 | 1 / 2 |
| 2, find-change | 4 / 4 | 1,821 / 1,073 | 39,644 / 17,780 | 13 / 10 | 2 / 2 |
| 3, find-cause | 4 / 4 | 1,347 / 1,245 | 29,753 / 43,819 | 11 / 52 | 1 / 40 |
| 4, free-shipping | 5 / 4 | 2,740 / 2,010 | 27,275 / 26,046 | 17 / 51 | 1 / 37 |
| 5, currency | 9 / 8 | 5,953 / 5,377 | 88,962 / 84,021 | 36 / 74 | 4 / 43 |
| 6, customer-number | 2 / 6 | 1,188 / 3,291 | 37,131 / 72,532 | 8 / 71 | 1 / 49 |
| 7, coupons | 8 / 6 | 9,303 / 7,089 | 72,777 / 44,463 | 48 / 68 | 1 / 38 |
| 8, error-names | 6 / 4 | 4,044 / 3,318 | 44,559 / 19,475 | 32 / 64 | 6 / 45 |
| 9, large-report | 6 / 5 | 3,938 / 2,931 | 40,347 / 34,658 | 24 / 64 | 4 / 47 |
| 10, merge-taxes | 7 / 5 | 5,545 / 3,128 | 62,753 / 55,695 | 28 / 59 | 2 / 44 |

What follows has no rule that was fixed before the runs. It explains the numbers, and it proves nothing alone.

#### Where the time goes

**The time that the tools save is the time of the tests.** With text files, 40 of the 50 runs ran all tests, 71 times together. The requests of a mean run need 38.8 s when their times are added, and
those with all tests need 34.5 s of it. The others need 4.3 s, and all requests with the tools need 2.8 s. In tasks 1 and 2 no agent ran all tests, and there the ways differ by about a second.

- **The server keeps the results of the tests** and runs only those that an edit reaches. Stock Julia loads the program and compiles the tests again each time.
- **An agent can run chosen tests with text files,** and `files.md` says how. Ten runs did it, each one time, and they ran all tests too.
- **A session of Julia that stays open would save a part of this time.** The comparison has none, as "What the comparison does not show" says.

#### Where the text goes

What an agent read, as the mean of a run:

| | Tools | Files |
|---|---|---|
| the first text | 5,744 | 2,186 |
| the requests that opened `commands.md` or `language.md`, without JSON | 7,288 | |
| the answers in JSON | 16,848 | |
| the program and all other output | 18,779 | 40,574 |
| together | 48,659 | 42,760 |

These are means of the characters, so a task with much text counts more here than in the ratio 1.21, where each task has the same weight.

**The text about Giulia itself costs more than the difference.** Without the first text and the two documents, the ratio of the characters read is 0.93, with an interval of 0.84 to 1.03, so no difference is shown there.
32 of the 50 agents opened a document. Most of them searched it for one command, such as `uses`, `merge` or `rename`.

**Where the tools read less:** task 6 has the largest difference. `rename` needs 2 requests and 8 s in place of 6 requests and 71 s. In task 3, all five agents used `explain`, and those with text files
read the history with git.

**Where the tools read more, and why:**

- **Task 2:** `compare` gives the lines of each changed definition, 22 KB for the whole answer. With git, all five agents asked for the list of the changed files, and then read the changes
  of 5 to 9 files. `compare` has no such short form.
- **Task 8:** one change at 776 places is a script over the text of the program in both ways, so the tools give nothing here. More than a quarter of the text
  that these agents read came from requests that opened a document.
- **Task 7:** new code needs the language. The requests that opened a document gave 17 KB in a mean run.

#### How the agents used the tools

`show` in all 50 runs, `list` and `test` in 39, `uses` in 37, `set` in 36, `start` and `evaluate` in 26, `compare` in 10, `merge`, `rename` and `explain` in 5 each. 22 of 50 agents wrote the whole program into a file. In
the small program, 21 of 30 did this, and 13 of 30 used `uses`.

**Four things that made work for the agents without a use:**

1. **`tools.md` was out of date.** It says that the language has no exceptions, and `language.md` in the same folder describes `try` and `catch`. Two agents of task 7 searched `language.md` for `catch`.
2. **The number of the program skips.** After an instance ran code, one edit moved `main` from 5 to 9. Three of the five agents in task 10 asked if something else had changed `main`, and
   used a request to look for it. They tried `compare 5 main`, but `compare` takes only branches.
3. **The agents do not trust the answer of an edit,** as in 10.14. 35 of the 41 agents that made an edit ran `test` after it, although the answer has the results.
4. **An output of more than 30 KB is lost,** in 7 runs with the tools and in 5 with text files, although `both.md` names the limit.

#### What the assistant proposes

These are proposals. The first one is done on 2026-12-23, on the word of the owner, and the 100 runs had the text from before it. The other two are not started. A new comparison needs the
word of the owner.

- **Correct `tools.md`,** and give each command of the first text its full form, so that an agent needs no search in `commands.md`. *Done:* the statements about the language were
  out of date too, such as those about tuples, closures and `string`. Each statement and each command of the new text was checked with the real server.
- **A short form of `compare`** that gives only the names of the changed definitions, and a way to ask for those that a function reaches.
- **Numbers of a branch that only its edits move,** or an answer that says what took the numbers between.

## 11. The proof and the measures

**The proof.** 10,000 random requests to instances: new variables, changes in place, edits of the branch, errors, crashes,
kills and updates. After each request, three things must hold:

1. the variables and the branch are both those from before the request, or both those from after it. An
   instance is gone only in the cases of section 5, and the branch is then still whole;
2. each value is the one that the Julia REPL gives for the same code, with the same program;
3. an edit by code gives the same program and the same test results as `set` with the same texts.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Nobody measured them, except the copy in section 5.

| | Measure, as the median of 100 | Limit |
|---|---|---|
| 1 | a query in a program with 10,000 functions | 10 ms |
| 2 | `evaluate` of a new expression in an instance with 100 MB, with its compile | 20 ms |
| 3 | the same with 1,000 MB | 100 ms |
| 4 | memory that a new instance has alone | 0.5 MB |
| 5 | an edit of 100 definitions by code, against `set` with the same texts | 20 ms more |
| 6 | the size of the answers, against what the agents read today for the same questions | a report |

**The comparison.** Agents solve ten prepared tasks in one program, once with these tools, and once with text files and
Julia. The report gives the number of requests, the characters that the agent sent and read, and the time. This step uses
a model, so it starts only on the word of the owner.

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 12. Not in this plan

- **The report of a fault.** It is step 5 of the plan of the compiler. A request that failed can use it later, because the
  instance is still in the state from before the request.
- **An instance that starts from a program of `giulia run`,** to look at its state without a stop of the program. The copy of
  section 5 makes it possible.
- **Code that controls instances,** or that runs the tests of a program that it changed and did not store.
- **Tasks and background work.** The plan [a program has tasks, files and processes](../pending/a-program-has-tasks-files-and-processes.md) says what they do during a request, and it changes the risk with the outside world below.
- **Documents.** The database holds only the program. An agent reads documents as files.
- **The one table of section 7, with its help.** It needs functions as values of plan B (step 3) and the keyword arguments and a variable number of
  arguments of plan A, so it comes after them (the owner, 2026-12-19). Each row then holds its function, as the table of the commands of the package
  manager of Julia does, and the help comes from the row and from the comment of the function.

## 13. Risks

- **The outside world.** A request that failed can leave a file behind. The answer names the C functions that ran, but it can
  not undo their work.
- **C libraries with threads.** A copy of a process keeps only one thread. So such a library works until a request fails, and
  it can stop in the backup that takes over. Step 4 tests a library that starts no thread, and the documents name the limit.
- **Memory that stays.** A request that makes many values fills the region, also when it keeps none of them. The garbage
  collector of the plan of the editor solves this.
- **A large instance.** With 1,000 MB, each request costs 41 to 80 ms for the backup. An agent feels no difference, but a loop of
  a thousand requests does. Such a loop is better as code in one request.
- **The name of a tool in a program.** An agent that changes the tools has each of their names in its own program, and must
  write the numbers.
- **The habit of agents.** They know files and shell commands well. The comparison of section 11 shows if they use these tools,
  and if the tools help.
