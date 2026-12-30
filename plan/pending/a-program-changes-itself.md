# A program changes itself while it runs

> **Status (2026-12-30):** approved by the owner, with the start of step 1. The owner and the assistant discussed the design on this day, and [section 2](#2-what-is-decided) has the decisions of the owner. All other
> points are proposals of the assistant, which the owner approved with the plan. The session "Giulia live program copy" has the plan. The start of each later step and each land of code need a word of the owner.

## 1. The goal

An executable takes new and changed definitions while it runs, and it keeps its data, its tasks and its window.

**The first goal of the owner:** a person writes a prompt in an application that is built on ProjecturEd: "add a gradient fill to the graphics documents, and use it in this page". An agent writes the code,
and the window shows the gradient without a restart. This needs a new struct, new functions, and new versions of the functions that draw:

```julia
struct GraphicsGradient <: GraphicsDocument … end                       # new

function _render_gradient!(renderer, gradient, ox, oy) … end             # new

function _dispatch_render_elem!(renderer, elem, ox, oy, edges, ratio)    # a new version
    if elem isa GraphicsText
        …
    elseif elem isa GraphicsGradient
        _render_gradient!(renderer, elem, ox, oy)
    …
```

**Where it stands beside the other plans:**

| Plan | What it gives | What it does not give |
|---|---|---|
| [a program runs new code in its own process](a-program-runs-new-code-in-its-own-process.md) | The compiler is in the executable. New code calls the finished functions and has functions of its own. | New code replaces no function. Its decision 10 says: "That can come later." This plan is that later step. |
| [a live program takes a changed struct](a-live-program-takes-a-changed-struct.md) | An instance of the server takes a new program, also when a struct with live values changed. | It needs the server beside the program. It is for an instance, and not for an executable. |

## 2. What is decided

The owner decided these points on 2026-12-30.

| | Decision | The words of the owner |
|---|---|---|
| 1 | The compiler works in the executable, with the store. The store keeps each new version. After a restart, the old program starts. | "The store is used by the compiler and keeps the result, after restart of the executable, it's lost." |
| 2 | **Each edit makes a complete new version of the program,** as each edit in Giulia does, and the process changes to it. The change back to an older version is the same operation. | "The updated program is a new program right, so we can always go back to the old program. Everything is immutable and versioned" |
| 3 | **The tasks go on.** The change happens when no modified function runs and no existing struct is modified. | "For this update the tasks don't even have to be stopped if no modified function runs and no existing struct is modified" |
| 4 | **An old closure keeps its old code,** and a new closure gets the new code. After the change, the program computes its picture again. | "Yes, way A" |
| 4b | **When the code of a closure changes, the old closure stays completely in its old version.** It calls the functions of that version and reads the constants of that version. All other code goes to the new version ([section 4.4](#44-closures)). | "Do you agree that an old closure stays completely in its old version?" "Yes" |
| 4c | **The replacement of a version stays simple.** A part of the design that needs a special case goes back to the owner before anybody builds it. | "I want to keep replacing the program version simple" |
| 5 | **The agent writes the text that the store has.** For ProjecturEd, this is the converted text, where a `@document struct` is already expanded. The short form with the macro comes later. | "Yes, way B later" |
| 6 | **No automatic way back.** This plan ignores new code that never ends. Later, the agent gets the change to a version as a function that it can call. | "Way A is generally hard because it can come later any time and nobody knows why. Way B, just ignore for now and the agent should be able to access that API eventually." |

## 3. What exists

The assistant read these points in the code and in the documents. Nobody tried them together.

- **A call goes through a table,** also in an executable ([decision 67](../../documentation/design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests)). A new version of a function is
  a new entry, and the old machine code stays in memory. An instance takes a new program in this way today.
- **The branch with `run_code`** puts the compiler into the executable, opens the store that built the file, and gives the types of the run and those of the store one number.
- **A function can get its machine code at its first call.** So a change does not wait for LLVM.
- **All tasks run on one thread.** So the process can change many entries in one moment, and no other code runs in between.
- **The run process walks the stacks.** `add_waiting_calls` in [WaitingCalls.c](../../runtime/WaitingCalls.c) lists the functions that wait, also those that are copied into their caller.
- **The check of an edit is fast.** In the complete editor, the check needed 0.14 s after a change of a body and 0.11 s after a new struct
  ([the measure](../done/a-build-of-the-whole-editor-is-fast.md#5-the-stored-list-of-the-methods)). This was in the server, not in an executable.

## 4. The design

```
 the agent ── an edit ──► the compiler in the process ──► the store: version 413, a child of 412
                              │  an error: the answer names it, and nothing changes
                              ▼
                          the list of the functions with new code
                              │
 between two events ──────────┤  1. look at the stack of each task
                              │  2. a function of the list waits there, or a struct changed: refuse, with its name
                              │  3. change all entries of the table
                              ▼
                          the program computes its picture again ──► the window shows version 413
```

### 4.1 An edit

An edit is that of `giulia set`: the text of new and changed definitions. The first edit makes a branch from the program of the build, and each later edit adds a version to it. So the branches of other agents do
not change, and `giulia show`, `compare` and `build` work with the new versions. A `build` of the last version makes an executable that keeps the change.

The names of the two functions are proposals:

```julia
version = edit_program(text)       # checks all callers and writes the version, or throws the errors
change_program(version)            # the process changes to this version
```

### 4.2 Which functions are modified

**A function is modified when its machine code is another one,** and not only when its text changed. Three causes make new code without a new text:

- The function calls a function whose result has another type now.
- The function holds a copy of a small function that changed ([decision 18](../../documentation/design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)).
- The function selects a method of an open call directly ([decision 161](../../documentation/design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)),
  and the edit adds a method that can fit.

The answers of the store name the code of each function, so the process compares the answers of both versions for the functions that it has. The list of these names is in the store already: `kept_builds` has the
slot and the number of the code for each function of a build.

**The walk of the stacks needs a list of all code of the process,** and not only of the code in the table. An old block can wait on a stack after its slot got another one. A function whose first call still waits
([LateCode.c](../../runtime/LateCode.c)) must keep its version: its code comes later, and it must be the code of the version that asked for it.

### 4.3 When the change is refused

- **A modified function waits on a stack,** of the running task or of another one. The answer names the function and the task. The functions between the start of the program and `change_program` always wait. So the
  main loop can not change in this plan.
- **A struct that the process has is another one now:** its fields, their types, its word `mutable`, or a type above it. This plan does not search for live values, so it refuses each such change.

- **A closure whose code changed waits on a stack.** It started with the table of now, and this table gets the new version. So the closure counts as a modified function. After the change, an old closure runs with
  the table of its own version, and then it can wait during each later change.
- **The function that makes a changed closure waits on a stack.** Its text did not change, but its code holds the number of the type of the closure, so it gets new machine code ([section 4.4](#44-closures)).

A struct is compared with all structs of the process, and not only with those of the version of now: an old closure can still use a struct that a version between the two took away.

A refused change changes nothing. The version stays in the store, and the agent can try again or write another edit.

### 4.4 Closures

A closure is a value with the variables that it uses, and its type names its function and its number there ([decision 20](../../documentation/design/architecture-decisions.md#20-a-closure-is-named-by-its-place)).

```julia
function make_label(title)
    return ReactiveCell(() -> title)                  # version 412: the closure holds title
end                                                   # version 413: () -> string(title, count), it holds title and count
```

A cell can still hold the old closure when `make_label` is on no stack. With the new code, it would read `count` from memory that is not its own. So each closure of a modified function gets a new number in the
process. The old number keeps its description and its code, and the old value stays right.

**A version is one table.** Each function gets the address of the program table as a hidden first argument, so the table says which version runs:

```text
cell of 412 ──► the jump in the table of 413 ──► the code of the closure, with the table of 412 ──► get_size of 412
cell of 413 ──────────────────────────────────► the code of the closure, with the table of 413 ──► get_size of 413
```

- **The table of now keeps its address** and gets the entries of the new version, because each function that waits holds this address. The old version gets a copy. It needs one only when a closure or a function that a
  value can name changed its code or is gone.
- **One rule joins the tables:** each table knows all types of the process, and a call of a function that its version does not have jumps to a version that has it. Only calls through the description of a value need
  this. A direct call stands in the code of one version, and a changed closure has another number there. The rule holds in both directions, because an old closure can get a new one as an argument.
- **A task that starts later** calls its closure through the description too, so it starts in the version of the closure.
- **The table of a version is used again** after the change back, so the number of the tables is at most the number of the versions.

**The price.**

- An old closure never gets a repair, and also the functions that it calls stay old for it. For a picture this is no problem, because the program makes its closures again. A timer with an old closure keeps its old
  code until something makes the closure again.
- A closure of 412 that gets a value of a struct that is new in 413 finds no method for it, and throws a `MethodError`. Version 412 does the same.
- Each version with a changed closure needs memory for its table: 8 bytes for each slot. The store of the complete editor has 181,116 slots, so this is about 1.6 MB (computed). The probe measures it.

**The values of the constants belong to the version too.** Nothing can write into the value of a constant, so a change loses nothing that the program put into one. But a constant that the change computes again has
two values as long as an old closure lives:

```julia
const COLORS = make_colors()        # 412: [1, 2]      413: ["red", "blue"]
() -> COLORS[1]                     # an old closure of 412 must read 1
```

So each table has a list with one entry for each constant. An entry is the value, or a small number before the first use. This number names the version of the constant: both tables have the same number for a constant
that did not change, and the new table gets another one for a constant that did. A first use gives the value to each table that has the same number, so an unchanged constant always is one object, also when its first
use comes after the change. The code reads this list with one load, and with three before this plan.

### 4.5 The calls that select their method in the run

- **The lists of the methods** are data, so the process takes the new lists. It also makes the table of the selections empty, because a new method can win now.
- **Methods that the build left out** come from the store when a new struct or a new function needs them
  ([the plan](an-executable-has-only-the-methods-that-its-values-can-reach.md)). Eval needs the same for its sessions with functions and types, so both plans use one mechanism.

### 4.6 The picture after a change

A cell keeps the value that old code computed, and no cell reads the version of a function. So the program gives `change_program` a function that runs after the change. The function of ProjecturEd computes all
projections of the window again.

### 4.7 The change back

The change from 413 to 412 follows the same rules. Two things are different from an undo:

- **The data of the program is not versioned.** A document that the new code changed stays changed. The undo of the editor is the way back for it.
- **A value of a new struct stays valid.** The process keeps the description of `GraphicsGradient`. In version 412, no `isa` finds it. The function that draws skips an element that it does not know.

## 5. The difficulties

| | Difficulty | Where the plan meets it |
|---|---|---|
| 1 | Old closures and waiting functions meet new code. | sections 4.3 and 4.4, step 1 |
| 2 | The executable leaves out methods, and its code selects some methods directly. | sections 4.2 and 4.5, step 1 |
| 3 | The compiler in the process only reads the store in eval. Here it writes versions, while other agents use the same store. | step 2 |
| 4 | The memory of the compiler. An edit reads more of the program than an expression does. Eval has a limit of 50 MB, and nobody measured an edit. | step 2 |
| 5 | The converted text is long. `GraphicsCircle` has about 260 lines there: one struct and about 15 functions. The change is also not in the Julia source. | decision 5; the macros make it short later |
| 6 | The store of the complete editor has about 1.6 GB, and it must be beside the program. | step 5 of the plan for eval makes a small store. An edit needs more of the store than an expression, so the small store can be larger here. |
| 7 | A crash in a C library ends the window. | as today |

## 6. The steps

Each step needs a word of the owner. Step 1 has it.

- [ ] **Step 1: a probe with a small program,** on a branch without a land. A loop runs with a second task that waits, and with cells that hold closures. The versions come from the server, and the process only
  changes between them. *Done when* 1,000 random changes forward and back give the results of a fresh executable of the same version, each case of section 4.3 is refused with the right name, and the plan has the time
  that the program stands still. *Needs* the branch with `run_code`.
- [ ] **Step 2: an edit from inside of the executable.** `edit_program` checks the edit, writes the version, and gives the list of the modified functions. *Done when* the version is equal to that of `giulia set`
  with the same text for 1,000 random edits, another agent edits the same store at the same time without a loss, and the plan has the time and the memory for an edit in the complete editor. *Needs* step 1, and steps 1
  to 3 of the plan for eval on `main`.
- [ ] **Step 3: ProjecturEd changes a function that draws.** The window computes its picture again. *Done when* a changed color in the function that draws a circle is in the picture after the change and gone after the
  change back, and a document with edits that are not saved is the same before and after. *Needs* step 2.
- [ ] **Step 4: the tools of the agent:** read a definition, find its callers, write an edit, and change to a version. *Done when* a test agent that follows a fixed script makes the edit of step 3 through the tools.
  *Needs* step 3, and the tool server of the assistant.
- [ ] **Step 5: the first goal.** One prompt of a person adds the gradient, and a page shows it. The functions that need a new version are those that draw an element, find its bounds, find the element under the
  pointer, and find what an element covers. The library SDL can draw the gradient with thin rectangles, which the program uses already. *Done when* the owner sees the gradient after one prompt, and the plan
  has the time from the edit to the picture.

**Proposed limits,** for the complete editor: 1 s from the edit to the new picture, without the time of the model, and 20 ms in which the program stands still for the change of the table. Steps 1 to 3 measure them, and the
owner decides about a limit that does not hold.

## 7. Not in this plan

- A change of a struct that the process has. [A live program takes a changed struct](a-live-program-takes-a-changed-struct.md) has the design for it.
- New code that never ends, and an automatic way back.
- A start of the executable with the new version. A `build` makes a new file.
- The way of a change from the converted text to the Julia source.
- A message that names the functions whose closures stay in an old version. Without it, nobody sees that a timer runs old code. It is an idea for the answer of `change_program`.
- The end of an old table. Nothing says when the last closure of a version is gone, so its table stays until the process ends.
- A change while more than one thread runs code. All threads must then wait for one moment.

## 8. Rejected

| Rejected | Why |
|---|---|
| A patch that lives only in the memory of the process | The compiler can not check the callers, the way back is not simple, and no build can keep the change. |
| The end of all tasks before a change | The rule of decision 3 is enough. A task that waits in functions that did not change can go on. |
| An old closure calls the new functions, and gets a version of its own only for a function that does not fit any more | The closure then runs a mixture of two versions that no version in the store has, and the process must find out for each function if it still fits. |
| An old closure reads the new value of a constant | The type of the constant can be another one, so such a change needs a refusal, and the closure is not completely in its version. |
| A changed constant gets a new number, as a closure does | Each function that reads the constant then gets other code, so a main loop that reads it can never take the change. |
| A record for each version of a constant, whose address stands in the tables | The read needs two loads, and two tables without the record need one more rule for the first use. A number in the entry does the same without a record. |
| A refusal when an old closure of a modified function lives | The editor has closures in very many cells, so it would refuse many useful edits. |
| The agent changes the Julia source, and the converter makes the program again | The executable then needs the source and the converter beside it. |
| The change waits for the macros | The converted text works without them. |
