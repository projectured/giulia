# A live program takes a changed struct

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with its proposals 1 to 14 (section 2). No step started. It is the plan of the
> conversion pass of stage 4 of [the roadmap](the-roadmap.md), and of the program that a person starts as an instance. Step 1 is a probe and needs
> no other plan. Steps 2 to 7 need steps of plans B, C and E, which section 4 names.

## 1. The goal

A program that runs for days, such as an editor, holds values of its structs. Today an update of an instance is refused when a variable can hold
a value of a struct that changed ([instance.md](../../documentation/package/runtime/instance.md#an-update)). The agent then moves the data by
hand, or it starts the program again.

This plan answers one question:

**Can a live program take an edit of its structs, so that it keeps its data, the agent writes only what the system can not know, and an update
that fails changes nothing?**

| What stage 4 of the roadmap asks for | What this plan gives | Step |
|---|---|---|
| a probe of the pass | the time and the memory of the pass with the live values of the editor, and 50 real changes of its structs written as expressions | 1 |
| a program that a person started, as an instance | `giulia run` with a name, a window and tasks. An agent reaches it with `evaluate` and `update`. | 2 |
| an answer that says what an update needs | a list of what the system copies, drops and can not know, while the program runs on | 3 |
| the conversion pass | The system copies each field that stayed, and corrects each reference. | 4 |
| the part of the agent | an expression for a field, a struct, a pair of types or a variable | 5 |
| the check of the stacks, and of C | A task that blocks the update ends and starts again. Ordinary code runs before and after the pass. | 6 |
| three updates without a stop | the random comparison `updates`, the program with a window, and the measures | 7 |

**How often this occurs.** A count over the git history of the projectured editor in Julia found 2,774 changes of the fields of a struct. The
count reads the text of the files, so it is rough, and it has the views, which an application can make again:

| Change | Count | Who does the work in this plan |
|---|---|---|
| fields only removed or in another order | 385 | the system |
| fields only renamed | 38 | the system, when the agent used `giulia rename` |
| new fields | 881 | an expression for each one |
| fields with another type | 1,300, from 216 pairs of types | the system when the old value fits, else one expression for a pair |
| a mix of these | 170 | both |

584 structs were deleted, and 125 got another name with the same fields.

## 2. What is decided

The owner and the assistant made the design on 2026-12-22. The owner said before it: "Whatever rules we may have, we can always change them if
that fits better."

| | Decision | Source |
|---|---|---|
| A | An update has two phases, and the code changes between them. Phase 1 gives the old data in a generic form, and phase 2 makes the new data from it. | an idea of the owner |
| B | Phase 1 writes nothing. The old bytes stay, and the system shows each old value as a record with its fields by name. Phase 2 copies each field that stayed, and the agent writes only the rest. | the owner: "The combination looks good" |
| C | A task that blocks the update ends, and starts again with its first call. The agent agrees to each one. | the owner: "yes", to three additions |
| D | The application closes what C holds before the pass, and opens it again after it. | the same |
| E | An expression reads only old data. Ordinary code computes what needs finished new values, after each reference is correct. | the owner: "yes, write the plan file with this rule" |

These decisions of [the roadmap](the-roadmap.md) also bind this plan: an update is explicit work of the agent (5), and the proof uses a small
program with a window and a background task, and not the editor (11). Decision 3 of the roadmap changes: the agent writes no function for a whole
struct, and the system copies by itself.

All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| 1 | **The expressions belong to the request of the update.** The store keeps nothing of them, as it keeps nothing of an instance. | A function in the new program, or a part of the struct in the store. An update can go over many versions at once, and each instance can start from another one. Such a function then stays in the program with nothing that calls it. |
| 2 | **A field stayed when it is the same thing** ([program.md](../../documentation/package/compiler/program.md)). So `giulia rename` keeps its data. A new name in an edited text makes a new field. | A guess from the type and the place of a field. A wrong guess copies wrong data with no error. |
| 3 | **An update with values to convert first gives only the list.** The second request names the program of the list and holds the expressions. An update without such values takes effect at once, as today. | An update at once when no expression is missing. A field that goes away then loses its data without a word of the agent. |
| 4 | **A copy of the process makes the list.** The program stands still only for the copy. | A search in the program itself. The program then stands still for each question of the agent. |
| 5 | **An old value has a type of its own in an expression,** `Old{Label}`. It fits no argument of a function of the program, and not `Any`. So the compiler finds each use that breaks decision E. | A dictionary for each old value. A field `labels::Vector{Label}` can not hold one, so each holder up to the variables must change too, shared values become two, and all data exists two times. |
| 6 | **An expression can store an old value.** The system puts the new value there when it corrects the references. | Only copies of numbers and texts. A struct that becomes two kinds could then not keep its document. |
| 7 | **An expression has four forms:** for a field, for a struct, for a pair of types, and for a variable (section 3.3). | Only the form for a field. The editor changed 1,300 types of fields from 216 pairs, and one pair often reaches hundreds of structs. |
| 8 | **The new values go into free pages,** and the process has the old table of the program beside the new one until the end of the pass. The page of a value says which table describes it. | A new number for the type of a changed struct. The number of a type is the same in each program of a store, and the machine code holds it. |
| 9 | **A new value keeps the number of `objectid`** of the old one. So a dictionary whose keys can change needs no work. | New numbers. Each dictionary with such a key must then be built again. |
| 10 | **A function of the library, `rebuild_after_update!`, puts a dictionary in order again.** The update calls it for each live value that has a method of it, when a key changed or the code of `hash` or `isequal` for the keys changed. An application can add a method for a table of its own. | Knowledge of `Dict` in the run process. A dictionary is ordinary code of the library. |
| 11 | **The code around the pass is ordinary code of the request:** `--before` runs with the old program, and `--then` with the new one. | Two fixed names of functions that each application must have. |
| 12 | **`giulia run <branch> <name> '<call>'` makes an instance.** The process of the command stays as the parent, with the terminal and the environment of the person. The instance is its child, so a backup can take the place of the instance and the command does not end. | A program that the server starts, as with `giulia start`. It has the environment of the server, so it can have no window and no terminal. |
| 13 | **An instance can name the code that makes its outside again,** with `--restore`. A backup that takes the place of the instance runs it first. | The agent does it after each failure. The window then stands still until the agent sees the answer. |
| 14 | **An instance of a person lives without the server and without a pause.** It ends when its first call ends, or with `giulia stop`. It takes new code also after `collect` wrote a new code file: it keeps the old file in its memory and adds the new one. | The rules of today: an hour without a request, the end of the server, and no new code after `collect`. An editor with open documents then ends, or takes no update any more. |

## 3. The design

### 3.1 The things and their flow

The store gets no new part. The things of this plan live in the process of the instance and in the request.

```
 the agent ── giulia set ──> the branch has the program 418                       the live program runs 412

 the agent ── giulia update editor ──> a copy of the process looks at each value  the live program runs on
           <── the list: copied, dropped, needed, tasks, values that C keeps

 the agent ── giulia update editor --convert 418 '…' ──> the compiler checks the expressions with 412 and 418
                                                         │
     the backup is made ─────────────────────────────────┤   a failure from here on: the backup continues with 412
     1. the code of --before runs, and the tasks end     │   the old program
     2. all threads stop, and the check looks again      │
     3. the new table stands beside the old one          │   ── the code changes ──
     4. each old value gets its new value                │   the system copies, and the expressions run
     5. each reference leads to the new value            │   the old pages become free
     6. dictionaries are put in order                    │
     7. the code of --then runs, and the tasks start     │   the new program
     the backup ends ────────────────────────────────────┘
```

An example that the next sections use:

```julia
# the program 412                       # the program 418
mutable struct Label                    mutable struct Label
    text::String                            text::String
    size::Int                               font::Font
    document::Document                      document::Document
end                                     end
```

**New mechanisms** that this plan adds:

1. A process has two descriptions of one type during the pass.
2. A type for old values, which only an expression of an update can have.
3. The function `rebuild_after_update!`, which the system calls.
4. The system ends a task and starts it again.
5. A command of a person is the parent of an instance, and an instance has the code that makes its outside again.

### 3.2 Which values are old

[Section 10 of plan C](the-program-gets-its-memory-back.md#10-the-check-before-an-update) and
[plan B](a-call-selects-its-method-when-the-program-runs.md) define most old types. The full list is:

- a struct whose fields changed, their types, their order, or its word `mutable`;
- a struct that is gone;
- a type that holds such a struct in its own memory, such as a `Vector` of a struct that can not change;
- a closure that uses other variables, that has another number in its function now, or that is gone;
- a value in a place that does not accept it any more, because its struct has another supertype now. Here the holder is old.

A value of all other types stays where it is. Only its references change.

### 3.3 What a new value gets

For each field of the new struct, the first rule that fits decides:

| | The field | It gets |
|---|---|---|
| 1 | has an expression | the value of the expression |
| 2 | stayed, and the new value of its old value fits its type | this value |
| 3 | stayed, and a live value does not fit | nothing: the list names it, and the agent must write an expression |
| 4 | is new | the same |

- **A field that only the old struct has** is dropped, and the list names it.
- **Fit** means: the same type, or a type below an open type. An array fits when each of its elements fits, and then it gets a new block of
  elements. A dictionary and each other struct with type parameters fits field by field.
- **One old value has one new value.** So two documents that share a label share it after the update too.
- **An array that must have two types,** because two fields that shared it now name two types, does not fit. The agent writes an expression that
  copies it for one of the two.

The four forms of an expression. `old` is the old value of the struct, of the field, or of the variable:

```julia
Label.font         = Font("Sans", old.size)                      # a field of a struct
Label              = old.icon === nothing ? TextLabel(old.text) : IconLabel(old.text, old.icon)      # a struct
(Int => Float64)   = Float64(old)                                # each field that changed from Int to Float64
labels             = String[label.text for label in old]         # a variable of the instance
```

The most exact form counts: a field before a pair of types. A struct that has an expression of its own needs no expression for its fields. This
text is only the form of this plan. Step 5 can choose another one.

### 3.4 What an expression can do

**Decision E as a rule of types.** Each type that is old, and each type that can hold an old value at any depth, has the form `Old{...}` in an
expression. All other values are ordinary values.

| An expression can | Example |
|---|---|
| read a field of an old value | `old.document.title` |
| test it | `old.icon === nothing`, `old.content isa Label` |
| read an old array or an old dictionary, with the functions of the library that have type parameters | `[label.text for label in old.labels]` |
| give an ordinary value to a function of the new program | `Font("Sans", old.size)` |
| store an old value: in a field through the default constructor, or in an array | `IconLabel(old.text, old.icon)` |

| The compiler refuses | Why |
|---|---|
| an old value as an argument of a function of the program: `measure(old)` | The machine code of `measure` reads the new fields, and the bytes have the old ones. |
| an old value in an argument of the type `Any`, or in a constructor that is a method of the program | the same |
| a closure that uses `old` | It runs after the pass, when no old value exists. |

**Two values that need each other.** The new `Document.width` needs the new `Label.scale`, and the scale needs the width. An expression can not
read a new value, so it can not write this circle. It gives a start value, and ordinary code computes both in the order that the agent chooses:

```
giulia update editor --convert 418 'Document.width = 0.0
Label.scale = 1.0' --then 'compute_widths!(editor)'
```

`compute_widths!` runs when all values are new and before the backup ends. So a fault in it still changes nothing.

### 3.5 The pass

The pass uses what a search does today ([memory.md](../../documentation/package/runtime/memory.md#the-search)): the marks, the address of the
new value in the 8 bytes before the old one, and the correction of the pointers.

1. **Mark.** A full search marks each live value. It frees and moves nothing.
2. **Make a place.** Each live old value gets a new value of its new size in a free page, and the bytes of the fields that stayed. The new
   value keeps the number of `objectid`.
3. **Compute.** The expressions run, for each old value one time. Of an old value, the pass changes only the 8 bytes before it, and it keeps the
   number of the type that stood there. So each expression reads the state from before the update, and the order of the values does not matter.
4. **Correct.** Each pointer of each live value, of each new value, of each variable, of each scoped value and of each weak reference that names
   an old value gets the new address. A value of `DataType` gets the new description.
5. **Put in order.** `rebuild_after_update!` runs. Two keys that are equal now end the update, and the answer names the dictionary.
6. **Free.** The pages without a live value become free, and the old table goes away.

- **An expression that ends with an exception** ends the update. The answer has the expression, the way to the value, and the fields of the
  value.
- **All tasks stand still** from the check to the end of step 6. The pass uses one thread.
- **The pass needs free pages** for the new values. When the region has none, the update fails, and the backup continues.
- **A value that needs no new bytes** keeps its place: when only the order of two fields of one size changed, the pass still makes a new value.
  This plan has no short way for such cases.

### 3.6 The tasks and C

**A task blocks an update** when it is inside a function whose machine code changes, or when a word of its stack points to an old value
([section 11 of plan E](a-program-has-tasks-files-and-processes.md#11-the-update-of-a-running-program)). The list names it. The agent has two ways:

- **`--restart 7`.** The task ends as with a stop of plan E: its wait ends with an exception, and each `finally` runs. After the pass, the system
  starts a new task with the closure that made the old one. `--restart 7 'watch_files(folder)'` gives it another call. It needs this form when
  the closure of the task is old.
- **`--before` and `--then`.** The application ends its task and starts a new one with its own functions.

The other tasks run until each task that must end has ended, because one of them can hold a lock that the end needs. A task that does not end in
1 s fails the update. Then all threads stop, and the check looks again.

**C blocks an update** in two cases:

- **C keeps the address of an old value.** Today each address that C keeps refuses the update, because nobody checked the types of the values. The
  search of plan C knows them, so only an old value counts.
- **C has the address of a function** from `@cfunction`, and the function is gone or has other types.

The code of `--before` closes the object of C, and the code of `--then` opens it again. The state inside C is lost.

### 3.7 A program that a person starts

```
giulia run main editor 'start_editor()' --restore 'open_window!(editor)'

  the terminal ── giulia run (the parent: the terminal, Ctrl-C, the exit code)
                      └── the instance `editor` ── its backup, during a request or an update
                              │
                       instances/editor <── giulia evaluate, giulia update, giulia stop
```

- **The first call runs as a task of the instance** ([section 10 of plan E](a-program-has-tasks-files-and-processes.md#10-background-tasks-in-an-instance)),
  so requests and updates come beside it. The program ends with this task.
- **A variable of the instance** holds what the program must reach after an update, such as `editor`. The code of the first call can make
  variables, as a request does.
- **Ctrl-C** goes from the parent to the first task as an `InterruptException`.
- **`giulia run <branch>` without a name** stays as it is, with `make_state` and `advance`.
- **`giulia instances`** also shows an instance of a person, with its terminal. `giulia stop` ends it.
- **When the server stops,** the program runs on. The next server finds it by its socket file.

The duties of an application are those of [section 5.3 of the roadmap](the-roadmap.md#53-what-a-live-application-gives). A loop that waits for
events reads its data from a variable at each pass, and keeps no old value on its stack between two events.

### 3.8 The commands

| Command | What it does |
|---|---|
| `giulia update <name>` | applies the newest program when no live value is old and no task or C blocks it; else it gives the list and changes nothing |
| `giulia update <name> --convert <program> [<expressions>]` | applies the program of the list, with one expression in each line, or `-` for the input |
| … `--restart <task> [<call>]` | ends this task and starts it again |
| … `--before <code>`, `--then <code>` | ordinary code with the old program and with the new one |
| … `--time <seconds>` | the processor time of the whole update, 10 s without it, as for `evaluate` |
| `giulia run <branch> <name> <call> [--restore <code>]` | starts a program as an instance of a person |

The list:

```json
{"update": "needs an answer", "program": 412, "newest": 418,
 "structs": [{"struct": "Label", "count": 214, "copied": ["text", "document"], "dropped": ["size"], "needed": ["font"],
              "places": ["editor.tabs[3].document.labels[1]", "editor.clipboard"]}],
 "tasks": [{"task": 7, "function": "watch_files(String)", "started_by": "start_editor()"}],
 "kept_by_c": []}
```

When the branch has a newer program than the one that `--convert` names, or when the state needs an answer that the request does not have, the
update is refused with a new list.

### 3.9 What it covers, and its limits

| Change | What the agent writes |
|---|---|
| a function | nothing |
| a field removed, in another place, or renamed with `giulia rename` | nothing |
| a field with a type that takes the old value | nothing |
| a new field, or a field whose type does not take the old value | an expression |
| one struct becomes two kinds, or two become one | an expression for the struct |
| a struct deleted | an expression for each field that still holds its values |
| a closure with other variables | an expression for the field that holds it; when the closure needs an old value, a start value and ordinary code |
| two keys of a dictionary become equal | an expression for the field that holds it |
| two new values that need each other | start values and ordinary code |

These limits stay:

- **The system does not know what data means.** When `size` was in points and is in pixels now, the system copies the number and gives no error.
  The list shows only structs that changed.
- **A copied value runs no constructor.** When a constructor gets a new check, no old value passes through it. The agent can write an expression
  for the struct, or test the values in `--then`.
- **A calculation loses its position.** No rule says where a half-finished calculation continues in a new function, so its task starts again.
- **A task that ends can leave a change half done.** So the agent agrees to each one.
- **The backup does not undo work outside of the process,** such as a file that `--before` wrote.
- **A library of C that can not close and open again** needs a new process.
- **A computed value can come from old code.** The application makes it again in `--then` (decision 5 of the roadmap).

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the
design stops the plan and asks the owner.

- [ ] **Step 1: the probe.** It changes no server and no compiler. It has four parts, in the folder `probe/`.
  1. *The pass.* [search-memory.c](../../probe/search-memory.c) has the pages, the marks and the moves, and it reads the live values of the
     editor. It gets the pass of section 3.5: a struct with many values gets a larger layout, one inside of an array and one inside of another
     struct too. Measure the time of each step, and the memory that a process and its backup use together.
  2. *The expressions.* Take 50 changes of structs by chance from the git history of the editor, without the structs of views. Write for each one
     what the agent must write under section 3.4. Count the changes that need nothing, only expressions, ordinary code too, or two updates.
  3. *The parent.* A small C program with a window: the parent, the instance and a backup that takes its place. Test Ctrl-C, a closed terminal,
     and `--restore` with the window.
  4. *The dictionary.* A key that is a struct with a dropped field, and a changed `hash` function. Find for each one which question of the
     compiler says that the dictionary must be put in order.

  *Done when* this plan has the numbers of the measures 1 to 4 of section 5, and the owner saw what the probe found. The probe stops the plan when
  one of these measures does not hold, or when an old value in one of the 50 changes gives wrong data with no error.
- [ ] **Step 2: a program that a person starts.** Section 3.7, with `--restore`, and new code after `collect`.
  *Done when* a program with a window and a background task runs from a terminal, an agent calls its functions with `evaluate`, and a request that
  fails gives the window back through the backup, while the command does not end. The program runs on when the server stops, and the next server
  reaches it. It takes a new function after a `collect`.
  *Needs* steps 2, 4 and 6 of [plan E](a-program-has-tasks-files-and-processes.md), and the server in the language as the server of the agents.
- [ ] **Step 3: the list.** Sections 3.2 and 3.8: a copy of the process makes it, and `--convert` compares the program.
  *Done when* each old value of the tests of plan C is in the list with the right count, field and place, also a value whose struct has another
  supertype, a task that holds an old value only on its stack, and a value that C keeps. The program runs on while the copy looks.
  *Needs* step 5 of [plan C](the-program-gets-its-memory-back.md), and the closures of step 3 of
  [plan B](a-call-selects-its-method-when-the-program-runs.md).
- [ ] **Step 4: the pass without expressions.** Section 3.5 but for part 3 of the pass, and the rules 2 to 4 of section 3.3.
  *Done when* each change of section 3.9 for which the agent writes nothing keeps its data: with shared values, with values that lead to
  themselves, inside of arrays, of dictionaries, of other structs and of closures, and in weak references and scoped values. A kill at each test
  point of the pass leaves the old state or the new one. The tests also run with the settings that move each page.
  *Needs* step 3, the type parameters of step 4 of plan B, and the dictionaries of step 4 of plan C.
- [ ] **Step 5: the expressions.** The four forms, `Old{...}`, and the refusals of section 3.4.
  *Done when* each row of the two tables of section 3.4 has a test, each refusal comes before anything stops, an exception in an expression changes
  nothing and names the value, and one expression for a pair of types serves each field of the pair.
- [ ] **Step 6: the tasks, C, and the code around the pass.** Section 3.6.
  *Done when* a task inside a changed function starts again with its first call and with another call, a task that catches its exception fails the
  update after 1 s, a C library that keeps the address of an old value gets a new one through `--before` and `--then`, and a fault in each of these
  codes changes nothing.
- [ ] **Step 7: the proof and the measures.** The random comparison `updates` in the list of the random comparisons
  ([testing-guide.md](../../documentation/guide/testing-guide.md#the-random-comparisons)), the measures of section 5, and the documents.
  *Done when* 10,000 random updates have no difference, and the sentence of stage 4 of the roadmap holds: a small program with a window and a
  background task takes three updates without a stop: a new function, a closure with other variables, and a changed struct with a conversion. A
  conversion that fails changes nothing.

## 5. The proof and the measures

**The proof.** The comparison `updates` makes a random program, and random data in an instance: shared values, values that lead to themselves,
arrays, dictionaries, closures and tasks. It keeps the same data as a model of its own. It then edits the structs, writes the expressions, and
makes the same change in the model. After each update, each value of the instance must be equal to the model, with the same shared values. A part of
the updates has a fault in an expression, in `--then`, or a kill. Then the instance must have the state from before.

**The measures.** The limits are proposals of the assistant. Each time is the median of 20 runs on a machine with a load below 2. "The editor"
means the live values of the editor with 150 MB, as in plan E.

| | Measure | Limit |
|---|---|---|
| 1 | the program stands still for an update that converts 10,000 values of the editor, with the copy for the backup | 200 ms |
| 2 | the pass over one million values with three fields, where the system copies two fields and an expression gives one | 1 s |
| 3 | the memory that the process and its backup add during measure 1 | the live data one more time, 150 MB |
| 4 | the 50 changes of step 1 that need no ordinary code and no second update | 40 |
| 5 | the program stands still for a list, with the editor | 20 ms |
| 6 | the program stands still for an update without old values, with the editor | 50 ms |
| 7 | the memory after an update and the next search, against a new instance with the same data | 1.1 times |
| 8 | references to an old value after an update, in 10,000 random updates | 0 |
| 9 | updates that took effect in part | 0 |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 6. What changes in other plans and documents

- **[The roadmap](the-roadmap.md):** decision 3 and section 5.1 have decisions A to E of this plan since 2026-12-22, and stage 4 names this plan.
- **[Plan C](the-program-gets-its-memory-back.md):** section 10 and step 5 stay: they find the old values and refuse the update. Steps 3 and 4 of
  this plan put the list and the pass in the place of the refusal.
- **[Plan E](a-program-has-tasks-files-and-processes.md):** section 11 stays, and step 6 of this plan does the stop and the start of a task inside
  the update. The rejected way, a task that continues in the old function, stays rejected.
- **[Decision 51](../../documentation/design/architecture-decisions.md#51-an-update-looks-at-the-real-values):** the rejected way "a conversion by
  the system" was rejected because "no general rule says what the new data must be". This plan keeps the reason: the system copies what stayed, and
  the agent writes the rest. The decision names this plan since 2026-12-22.
- **[The plan of the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md):** section 6, where
  the agent saves the data in a generic form by hand, gets this plan in its place.

## 7. Not in this plan

- **A try on a copy of the live program, and the way back after an update that gave a wrong result.** They are stage 5 of the roadmap, with
  [a plan of its own](an-agent-works-on-a-copy-of-a-live-program.md).
- **An expression that calls a function of the old program with an old value.** The old code fits the old bytes, and the process has both tables
  during the pass, so it is possible later. The probe says how many of the 50 changes need it.
- **A default value for a field.** The language has none. When it gets one, the default value can take the place of an expression.
- **A saved file with old data.** The application reads it with code of its own.
- **An update of an executable** ([its plan](a-program-becomes-an-executable.md)). It has no compiler and no server.
- **An update of many instances with one request.**

## 8. Risks

- **The pass writes many pages.** Each page with a reference to an old value changes, and the backup then needs a copy of it. Part 1 of the probe
  measures this.
- **A word on a stack that is only a number** can look like the address of an old value. The list then names a task that holds none, and the agent
  must end it.
- **The editor holds most values in places of the type `Any`.** Nearly each struct can then hold an old value, so an expression can give only
  numbers, texts and arrays of them to a function. Measure 4 shows if this is enough.
- **An agent agrees too fast.** The list says what is dropped, and an agent can send the update without a look. The way back of stage 5 helps here.
- **An error in the pass breaks the memory of a program that holds the work of a person.** The settings of the tests that check each value after a
  search ([memory.md](../../documentation/package/runtime/memory.md#the-settings-of-the-tests)) also run after each pass.
- **The backup of a program with a window** shares the connection to the display with it. Part 3 of the probe looks at this first.
- **This plan waits for many steps of other plans.** Their design can change until then. So step 3 starts with a look at sections 3.2 to 3.6.
