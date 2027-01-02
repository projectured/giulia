# A program changes itself while it runs

> **Status (2026-12-30):** approved by the owner, with the start of step 1. The owner and the assistant discussed the design on this day, and [section 2](#2-what-is-decided) has the decisions of the owner. All other
> points are proposals of the assistant, which the owner approved with the plan. The session "Giulia live program copy" has the plan. The start of each later step and each land of code need a word of the owner.
> **Step 1 has its results** ([section 6.1](#61-the-results-of-step-1)). Its code is a probe on the local branch `program-changes-probe`, and nothing of it is on `main`.
> **Step 2 has its results too** ([section 6.3](#63-the-results-of-step-2)). It started on 2026-12-30 with a word of the owner, and it lands after the branch with `run_code`.
> **The steps 3 and 4 started on 2026-12-31** with the word of the owner for that night, on a branch. Step 3 has its results, and step 4 has all but the code tool of the editor ([section 6.5](#65-the-results-of-the-steps-3-and-4)).
> The repair of the slow edit in the complete editor (fault 481) is on the branch `errors-of-an-edit`.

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

The names of the two functions are proposals. The agent can give the name of the branch
([decision 349](../../documentation/design/architecture-decisions.md#349-an-edit-from-inside-of-a-program-goes-into-a-branch-that-its-agent-can-name)):

```julia
edit = edit_program(text; branch = "gradient")       # checks all callers and writes the version, or throws the errors
change_program(edit.version)                         # the process changes to this version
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
- **A function that waits holds a copy of a small function that changed.** The compiler copies a function of at most 20 nodes into each caller. So a small function that the main loop calls directly is a part of the
  main loop:

```julia
function get_step()                                   # version 413 returns 2
    return 1
end

function run_loop(state)                              # waits in each version, and holds a copy of get_step
    while true
        wait_for_event(state)
        state.count = state.count + get_step()
    end
end
```

  The answer is then `the function run_loop(State) waits in the task 1`. It names the function that waits, because `get_step` does not wait anywhere. The word `@noinline` before `get_step` prevents the copy, and then
  the change is possible. A function with a `try` is never copied.

A struct is compared with all structs of the process, and not only with those of the version of now: an old closure can still use a struct that a version between the two took away.

**A struct that somebody deleted and wrote again is another struct,** also with the same text, because the store gives it another number. The change is possible, but a value of the old one fits no function of the new
version, and a call with it throws a `MethodError`. The change back to an older version is not such a case: it takes the struct of that version.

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
- **A call stays in the version of its caller when this version has the code.** So an old closure calls also a closure that did not change in its own old version:

```julia
outer = Cell(() -> string("(", inner.compute(), ")"))   # changed in 413, so it stays in 412
inner = Cell(() -> describe(shape))                     # the same in both versions
```

  `inner.compute()` runs with `describe` of 413 when the program calls it, and with `describe` of 412 when `outer` calls it. This follows from decision 4b. For a cell that keeps its value, it means that the first
  caller decides which version made the value. The new picture after a change ([section 4.6](#46-the-picture-after-a-change)) computes these values again.
- **A task that starts later** calls its closure through the description too, so it starts in the version of the closure.
- **The table of a version is used again** after the change back, so the number of the tables is at most the number of the versions.

**The price.**

- An old closure never gets a repair, and also the functions that it calls stay old for it. For a picture this is no problem, because the program makes its closures again. A timer with an old closure keeps its old
  code until something makes the closure again.
- A closure of 412 that gets a value of a struct that is new in 413 finds no method for it, and throws a `MethodError`. Version 412 does the same.
- Each version with a changed closure needs memory for its table: 8 bytes for each slot, and at most as much for the list of the constants. The store of the complete editor has 181,116 slots, so this is 1.5 to 2.9 MB
  (computed), and 100 versions need 150 to 290 MB. In the small program of the probe, a table needs 0.1 MB (measured).

**The values of the constants belong to the version too.** Nothing can write into the value of a constant, so a change loses nothing that the program put into one. But a constant that the change computes again has
two values as long as an old closure lives:

```julia
const COLORS = make_colors()        # 412: [1, 2]      413: ["red", "blue"]
() -> COLORS[1]                     # an old closure of 412 must read 1
```

So each table has a list with one entry for each constant. An entry is the value, or a small number before the first use. This number names the version of the constant: both tables have the same number for a constant
that did not change, and the new table gets another one for a constant that did. A first use gives the value to each table that has the same number, so an unchanged constant always is one object, also when its first
use comes after the change. The code reads this list with one load, and with three before this plan. One function writes the first value into the tables: `change_constant_entries` in
`runtime/ConstantValue.h` of the probe, which `keep_constant` calls at the end of the computation. An exception in the computation writes nothing.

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

Each step needs a word of the owner. The steps 1 to 4 have it.

- [x] **Step 1: a probe with a small program,** on a branch without a land (2026-12-30, [the results](#61-the-results-of-step-1)). A loop runs with a second task that waits, and with cells that hold closures. The versions come from the server, and the process only
  changes between them. *Done when* 1,000 random changes forward and back give the results of a fresh executable of the same version, each case of section 4.3 is refused with the right name, and the plan has the time
  that the program stands still. *Needs* the branch with `run_code`.
- [x] **Step 2: an edit from inside of the executable** (2026-12-31, [the results](#63-the-results-of-step-2)). `edit_program` checks the edit, writes the version, and gives the list of the modified functions. *Done when* the version is equal to that of `giulia set`
  with the same text for 1,000 random edits, another agent edits the same store at the same time without a loss, and the plan has the time and the memory for an edit in the complete editor. *Needs* step 1, and steps 1
  to 3 of the plan for eval on `main`. The probe of step 1 showed what this step must also do:
  - **The edit compiles all code that the change needs,** also each function that holds the number of a changed closure. The change itself compiles nothing. In the probe, the first change compiled them, and 1,000
    changed closures held the program for 6.5 s.
  - **The lists of a version do not stay in memory.** The process reads them from the store when a change needs them. In the complete editor, they would need up to 54 MB for each version (computed).
  - **A list of the users of each slot** gives the functions that hold the number of a changed closure. The probe reads the text of each function of the version for it, which is too slow for the complete editor.
  - **The new number of a changed closure holds for `run_code` too,** so an expression that comes after a change finds the closure of the version of now.
  - **An old closure reads the first value of a scoped value of its own version,** as it does with a constant.
  - **A function as a value has one type after a change,** so `typeof(f) === typeof(f)` holds between two versions.
  - **Two closures of one place with other code are not equal with `===`,** also when the function that makes them has more than one code.
- [x] **Step 3: ProjecturEd changes a function that draws** (2026-12-31, [the results](#65-the-results-of-the-steps-3-and-4)). The window computes its picture again. *Done when* a changed color in the function that draws a circle is in the picture after the change and gone after the
  change back, and a document with edits that are not saved is the same before and after. *Needs* step 2.
- [x] **A hook of a change,** for the window that draws its frames in the hook of `run_code` (2027-01-01, [what it costs](#68-the-first-call-of-a-hook)). A function of a change waits for its first call, and it can not
  get its machine code while the compiler reads the store. So `run_code(code; hook)` with a hook that a change brought threw an exception, when the first call of the hook came in this phase. Now this call comes before
  the compiler starts. *Done when* a hook draws with a function that only the last change brought, while new code compiles, for two changes one after the other (`check_new_function_in_hook` of `FirstCallTest`). Fault 687:
  `run_code` started the hook before it prepared the code, so on a slow machine a check called the hook earlier. Now the checks start after the first call (`check_first_call_behind_long_work`).
  New code without a hook that runs in known code with a hook makes the first call with the hook of the code around it (`check_outer_hook_of_new_code`).
  A known code can also call a function that waits for its machine code, and there is no first call of the hook before it. So each call of a hook by a check goes through one rule
  ([section 6.8](#68-the-first-call-of-a-hook), `check_hook_around_first_call`, `check_hook_around_change`, `check_hook_around_edits`, `check_hook_around_other_change`, `check_stop_around_first_call`, `check_hook_behind_stopped_edit`, `check_first_call_in_finally`).
- [ ] **Step 4: the tools of the agent:** read a definition, find its callers, write an edit, and change to a version. *Done when* a test agent that follows a fixed script makes the edit of step 3 through the tools.
  *Needs* step 3, and the tool server of the assistant. The functions for the agent work, and a script used them in the complete editor. The code tool of the editor, which lets a real agent call them, is a part of the plan of
  the assistant and is not built yet.
- [ ] **Step 5: the first goal.** One prompt of a person adds the gradient, and a page shows it. The functions that need a new version are those that draw an element, find its bounds, find the element under the
  pointer, and find what an element covers. The library SDL can draw the gradient with thin rectangles, which the program uses already. *Done when* the owner sees the gradient after one prompt, and the plan
  has the time from the edit to the picture.

**Proposed limits,** for the complete editor: 1 s from the edit to the new picture, without the time of the model, and 20 ms in which the program stands still for the change of the table. Steps 1 to 3 measure them, and the
owner decides about a limit that does not hold.

### 6.1 The results of step 1

The probe lies in `probe/program-changes/` of the local branch `program-changes-probe`, and the change of a version in `parser/ProgramChange.gl` and `runtime/NewCode.h` there. The small program has about 4,800 functions, because it holds the
compiler. All times are from 2026-12-30, on a computer with other work.

| *Done when* | Result |
|---|---|
| 1,000 random changes give the results of a fresh executable of the same version | **Yes.** 24 versions. After each change, the picture, old and new closures, closures that call others, constants, values of a struct that a version does not have, and tasks that start later were compared. No fault in 1,000 changes, in 24,000 more with eight seeds, in one run of 30,000, and in 2,000 with a search of the memory that moves all values. |
| each case of section 4.3 is refused with the right name | **Yes.** 9 cases: the function that calls `change_program`, a second task, a copy of a small function, a closure that waits, a function that waits and makes a changed closure, and a struct with another field, another type of a field, the word `mutable` or another type above it. The change is possible when the task ended. The program goes on after each one. |
| the time that the program stands still | **0.01 to 0.02 ms** in the median, and 5.5 ms at most in 57,000 changes. |

**The time for the count of the changed functions.** A program with 4,000 more functions and 1,000 more closures, 20 changes each:

| What changed | Changed entries of the table | Preparation, first time | Preparation, later | Stands still, first time | Stands still, median |
|---|---|---|---|---|---|
| 10 functions | 10 | 14 ms | 1.9 ms | 0.03 ms | 0.02 ms |
| 1,000 functions | 1,000 | 13 ms | 1.8 ms | 0.06 ms | 0.02 ms |
| 4,000 functions | 4,000 | 15 ms | 4.4 ms | 0.18 ms | 0.09 ms |
| 10 closures | 50 | 197 ms | 1.1 ms | 0.03 ms | 0.01 ms |
| 100 closures | 500 | 658 ms | 1.9 ms | 0.10 ms | 0.03 ms |
| 1,000 closures | 5,000 | 6,475 ms | 6.0 ms | 0.70 ms | 0.21 ms |

- **The preparation also holds the program,** because all tasks run on one thread. It reads the lists of the version, compares the structs, and loads the code. It is not in the time of "stands still". It is short
  except for the first change to a version with changed closures: the process then compiles each function that holds the number of such a closure, in 1.3 ms for each one. Step 2 must move this work to the
  edit, or do it in small parts.
- **Memory grows with the versions, and not with the changes.** From 3,000 to 30,000 changes, the process had 391 MB, 24 tables and 5,192 pieces of code. With a search that runs often, it had 130 MB, and a
  version needed about 1.6 MB: 0.1 MB for the table, and the rest for the lists that the probe keeps for each version. In the complete editor, these lists would need up to 54 MB for each version (computed). So step 2
  must read them from the store again, or keep a smaller form.
- **The read of a constant is not slower.** 1,000,000,000 reads in a function of their own: 25.0 instructions for each one in place of 26.0, and 1.40 s in place of 1.41 s (median of 7 runs each).
- **The near tests pass** with the list of the constants in each table: `ComputedConstantTest`, `StructConstantTest`, `ComputedConstantServerTest` and `RunCodeTest`, 574 checks. No complete test ran.

**What the main loop of ProjecturEd holds** (read in its Julia source, and not measured in a build):

- When the change runs between two frames, only `run_editor!`, `_run_editor_loop!` and the functions around them wait. The small functions that they call directly are `invalidate_projection!`,
  `run_with_evaluation_editor` and `run_with_evaluation_starter`. None of them draws. The frame, `run_measured_frame!`, has a `try`, so the loop has no copy of it. So a new function that draws, prints or reads an input
  meets no function that waits.
- **So the change must start in the loop, between two frames.** When it starts in an operation, such as a call of a tool that runs in the frame, all functions of the frame wait, with their copies.
- **A task that waits long keeps its functions.** The turn of the assistant is one: an agent in the window can not change the functions of its own turn before the turn ends.

**What the probe does not solve.** Step 2 has a point for each of them:

- The search for the functions that hold the number of a closure reads the text of each function of the version. The complete editor needs a list of the users of a slot for it.
- A closure of `run_code` that comes after a change does not know the new number of a changed closure.
- The first value of a scoped value that changed is that of the version of now, also for an old closure.
- The type of a function as a value (`typeof(f)`) can have two descriptions after a change, so a comparison of two such types with `===` can give `false`.
- Two closures of one place with other code can be equal with `===`, when the function that makes them has more than one code.

### 6.2 The design of step 2

**Status:** built on the branch `program-changes-edit`, 2026-12-30 and 2026-12-31. Each point below says whether it is decided.

**The lists of the process.** The process keeps the lists of the version of now, and of no other one. A change back is a normal change: the process reads the older version from the store and puts its entries into the
same table. A second table exists only for a version that left an old closure behind (section 4.4), because this closure can run at each moment. The store has the code of a version, and not its data, so the
process also keeps the values of the constants that changed. *Origin:* the owner asked on 2026-12-30 whether one version in memory is enough, because the store can always bring back the others.

**How an edit finds the functions of the file that it changes.** *Status:* decided by the owner on 2026-12-30, "I agree, it's way A"
([decision 347](../../documentation/design/architecture-decisions.md#347-a-program-with-the-compiler-has-a-list-of-what-its-code-read)). The build, `collect` and the walk are built, and `edit_program` uses them.

- **The problem.** The file has code that no check asks for: the code that selects a method in the run (`ASK_DIRECT_CODE`), and the code of slots that only the compiler makes. The store keeps these answers as records
  without a state ([decision 292](../../documentation/design/architecture-decisions.md#292-a-build-keeps-its-answers-as-records)), and `readers` has no row for them. So nothing leads from a changed method to them.
- **Example.** `draw(shape::Shape)` calls `get_size(shape)`. The code of this call in the file holds a copy of the small method `get_size(circle::Circle)`. An edit of this method must also change that code.
- **Way A, the decision:** a build writes a second list, `build_readers`, with the rows that `readers` leaves out. An edit in a program follows both lists. An edit in the server follows only `readers`, so it does the
  same work as before. Three rules belong to it:
  - Only the build of a program with the compiler writes the list. A build of another program pays nothing.
  - Such a build writes the rows of all its answers, and not only of the new ones, because another build can have made a record first. This costs 1.3 s more for each such build of the complete editor (1,656,079 rows
    that are there already, with Python).
  - `collect` keeps these answers and their rows for the last build of each file with the compiler. Now it deletes each record without a state, so a program that runs would lose its list. The price for the editor is
    36 MB of records and 26 MB of rows that stay.
- **Way B:** each process makes this list in its memory at its first edit, from all records of the build. This needs at least 13 MB in each process, because the reads alone have this size, and a read of 163,000 records.
- **Way C:** compare the code of all functions, as a build does. A build of the complete editor after a small change needs 8.0 s.

Measured on 2026-12-30 in three stores of the converted editor and of a larger program that other work left, only with reads of the database:

| | the editor | the larger program |
|---|---|---|
| answers of the build without a state | 163,066 | 186,552 |
| what they read | 1,656,079 | 1,972,792 |
| the list on the disk | 26.1 MB, 1.7 % of the store | 31.2 MB, 1.8 % |
| the time to write it, with Python | 1.4 s | 1.8 s |

- **What an edit finds:** the edits of these stores that changed 1 to 3 codes led to 0 to 10 answers of the build, in less than 0.5 ms. This is the first step of the walk only. An answer that changed can lead to more.
- **What an edit can never change:** the other questions that these answers read and that have no state are versions of the compiler and of libraries, settings, and definitions of slots that no program can define. The
  exception is the constant that declares a C function as pure. The edit knows this one from its own changes.

**How an edit finds the functions that hold the number of a changed closure.** *Status:* built for the build and `collect`, as a point of decision 347. The table `build_readers` gets one more kind of row: a code
holds a closure. In the same store of the editor, 162,541 codes name 1,139,578 slots, but only 24,959 pairs of a code and a closure are among them, for 7,864 closures in 20,107 codes. A closure has 3 codes that name
it (median), 8 at 99 % and 40 at most. The rows of the reads do not give these codes: of 8,933 codes that hold a closure of another function, 393 read a question about it. A build reads the slots of all codes for these
rows, which needs 0.5 s for 161,179 codes with 551 MB of text (measured in Giulia, one processor). With the other rows, this is about 1.8 s for each build of the editor with the compiler, which is still computed.

**The walk of an edit.** *Status:* built (`list_changed_codes!` in [BuildReaders.gl](../../server/BuildReaders.gl)). The walk starts with the questions whose state is another one in the new version. For each question
with another answer it looks at the readers in `build_readers`, and it stops at each answer that is the same. A question with a state in both versions has the number of its answer in the store. For another one, the
walk compares the two texts, which come from the records or from the compiler.

*Shown by* the probe of step 1 on 2026-12-30: 1,000 random changes between 24 versions of the small program. At each change, the codes of the walk are those that a comparison of all functions of both versions finds.
A control of the probe shows that the comparison finds a fault: when the table has no rows, the walk misses 8 codes at the change 23 (three slots of the calls that
select their method in the run, and 5 closures). The walk needs
4.6 ms (median) and 15.4 ms at most, with two programs that the process opened new for each change.

**The edit writes its version.** *Status:* built ([ProgramEdit.gl](../../parser/ProgramEdit.gl), [program-edit.md](../../documentation/package/parser/program-edit.md)).

- **The name of the branch.** *Status:* decided by the owner on 2026-12-30, "The agent can give a name, if not than option A is fine". The two refusals of a name are proposals of the assistant.
- **`from` and `taken`** are proposals of the assistant. Step 2 asks that no edit goes away when another agent edits the same store. The process has a line of its own, so after a conflict it needs a way to take the edits of the other
  agent. `from` says in which program the caller read the text, and `taken` names the definitions whose old text the caller must not use any more.
- **An edit that gives an error in any definition is refused** (section 4). `giulia set` writes such a version.
- **A branch with the setting `tests` or `git` is refused** (a proposal of the assistant). A program can not run the tests of a branch and can not make its commits.
- **The settings of the compiler** come from the store. The table `compilers` has them in a new column, and `run_code` uses them too. Before, both took them from the environment of the process, so the code could be other code than that of the server.
- **The record of an answer** names the whole compiler as the part that made it, because a program does not count which functions of the compiler ran. The next version of the compiler computes these answers again.

*Shown by* two random comparisons on 2026-12-30, with the small program of the tests:

| Comparison | Result |
|---|---|
| 1,500 random edits against `giulia set` with the same texts | 1,042 new versions, all with the same definitions and the same answers of the check; 43 edits without a change; 415 refused edits, and each one gives an error in another store too |
| 795 edits of the program and of two agents on one branch, while a third one edits another branch | 73 conflicts, 48 edits that took those of others, 0 lost edits. When the program does not look at `taken`, 28 edits are lost, so the comparison finds a loss. |

An edit needs 10.7 ms (median) and 278 ms at most in this program. The comparisons are the kind `own-edits` of [run-comparisons.jl](../../test/run-comparisons.jl), with 200 edits for each round.

**The edit compiles, and the change only uses what is new.** *Status:* built. All points here are proposals of the assistant that follow from the decisions above.

- **A version of the process has only its differences.** For each version, the process keeps the numbers of the slots whose code is another one than in the version from which it was prepared, and the place of this code in
  the process. The way between two versions goes over these lists. So no list has the size of the program, and a change back needs no search.
- **The edit prepares its version:** it opens the version of now and the new one, finds the changed codes with the walk, and compiles each one that the process has. A function that is new in the edit gets its code
  now too. Each other function that a new code calls gets it at its first call, as a function of `run_code` does.
- **The codes of an edit stay in the process.** The store has the text of each version, and a build of a version makes the codes again, 1.3 ms for each one. So an edit writes no code and no row of `build_readers`: the
  process keeps the rows of its own codes in its memory. A `collect` can not take them away.
- **A changed closure** gets a new number in each version that changes it. The rows of `build_readers` give the codes that hold it, and these codes get the new number.
- **A constant** is another one in the new version when its computation can reach a changed code. The computations of 301 of the 567 constants of the complete editor reach at most 100 slots, and those of the other 266
  reach more than 140,000 of its 174,830 slots, most of them through an open call. No constant lies between (counted on 2026-12-30). So the build writes rows for the constants that reach at most 1,000 slots, which are 2,974 rows in the editor,
  and one row that says that a constant depends on each change for the others. Their price is a new computation at the first use after each change ([section 6.3](#63-the-results-of-step-2)).
- **What `run_code` brought into the process** belongs to the version of its time. A change forgets it, and the next use brings it again. A closure of `run_code` belongs to its version too, so it goes on with the
  table of this version. A `run_code` that waits, such as the one that calls the change, can go on when its own code is the same in the new version. Otherwise the change is refused.
- **A first call finds the version of its caller,** because the entry that waits gives the table of the caller to the compiler. So an old closure gets the code of its own version also when it calls a function for the
  first time.
- **A method that the build left out** ([section 4.5](#45-the-calls-that-select-their-method-in-the-run)) has such an entry too. The process makes these entries when it opens the compiler, 16 bytes for each one.

- **A program of another branch** is refused at once, with the function that waits and that this program does not have. Before, the process compared the two programs for 12 s and ended with an error.
- **The hook of an edit** follows decision 9 of [the plan for new code](a-program-runs-new-code-in-its-own-process.md): the hook only draws and looks for a stop. A stop takes the edit back, also from the store. The change of the version has no hook, because it is one moment.

### 6.3 The results of step 2

**The edits are right.** 1,500 random edits gave the version of `giulia set` with the same text, and 795 edits beside two other agents lost nothing (the table in section 6.2).

**The changes are right.** The comparison `program-changes` makes random changes between random versions, forward and back, and stock Julia gives the expected values. The checks of [ChangeChecks.gl](../../test/ChangeChecks.gl) have one check for each
rule of [program-change.md](../../documentation/package/parser/program-change.md), and for a stop at each moment of an edit.

**The complete editor,** measured on 2026-12-31 with 142,734 functions in a file of 89 MB, a window of SDL without a screen, and two processors. A key without an edit needs 25 to 50 ms until its picture.

| Edit | `edit_program` | `change_program` | the next key |
|---|---|---|---|
| one function that draws, 50 different edits | 45 to 103 ms, median 63 ms | 0.3 to 2.8 ms, median 0.27 ms | 38 to 63 ms |
| the gradient of step 5: a new struct, a new function, 3 changed functions | 642 and 749 ms | 0.5 ms | 81 ms |
| a small function with copies in 39 functions | 1.5 to 1.7 s | 1.9 ms | 50 ms |
| `peek(ReactiveCell)`, 19 functions | 1.9 to 2.1 s | 1.3 ms | 62 ms |
| `all(Any, AbstractVector)`, 580 functions | 4.9 to 7.3 s | 1.6 to 4.8 ms | 80 ms |
| `isempty(AbstractVector)`, 432 functions | 8.2 to 9.9 s | 16 ms | 62 ms |

- **The limit of 1 s holds** for an edit of a function that draws and for the gradient. **It does not hold** for an edit with hundreds of callers, which needs 2 to 10 s. LLVM needs 70 to 90 % of this time, 6 to 15 ms for each function. The owner decides whether a
  later step makes this faster.
- **The limit of 20 ms holds** for each single edit. **It does not hold** for a change back over 8 versions with 1,229 entries, which needs 24 ms.
- **One time, the edit of `isempty(AbstractVector)` needed 23.3 s.** This is not explained. Six other runs needed 8.2 to 9.9 s. A cold store, the count of the versions and the first edit of a function are not the reason.
- **The first edit of a process** needs 0.45 to 0.63 s, because it opens the compiler.
- **The picture is right.** The gradient has 720,338 pixels in the picture after the change, and after the change back the picture is equal byte for byte.
- **The memory:** 50 edits of a function that draws need about 9 MB more than 50 keys. An edit with 580 functions keeps about 2 MB, and it needs 150 to 220 MB while it works.
- **The constants:** 361 of 514 constants get their value again after a change of a function that they can reach. This needs 31 to 35 ms together, and the slowest one 2.5 ms.
- **A type that only the run made has a slower call after a change of its block** `forms Wrap`: about 105 ns against 63 to 73 ns (2026-12-31, one run each on a machine with other work). The call then looks for its method in
  the block of the caller. The list `add_type_calls` for a made type can take this away, in about 40 lines (a guess).
- **Fault 660, repaired 2027-01-01:** after an edit took away the last method of a function, a call of its value still went on with the last version, but `applicable` and `hasmethod` said `false` or threw an
  `ErrorException`. Each question now goes to the version that its call goes to.
- **Fault 671, repaired 2027-01-01:** after a rename of a field, old code that did not know the struct threw a `FieldError`, because the process had one list of the names of fields for all versions. The repair of
  fault 644 had put the new names there. Now the table of an older version keeps the names in which it differs. So a read by name, `fieldnames` and `hasproperty` agree in each version, as they do in code that knows the
  type. `string`, `typeof` and `nameof` give the names of now in old code too, because a person reads them.
- **The limits that stay** are in [program-change.md](../../documentation/package/parser/program-change.md#limits-of-today).

### 6.4 Open work after the land of step 2

- **The number of the version for the library.** `Base.get_world_counter()` and `Base.tls_world_age()` of Julia give a number that grows with each change, also with a change back. ProjecturEd compares the two to find code
  that is older than the program. The library gives 1 for both until a program can change itself with them. The number that grows belongs into the run process, and only `write_change!` raises it. The answer of
  `tls_world_age` depends on the table of the code that asks: it is the number of the last change after which the version of this table was the version of now.

These points came up while step 2 was built. None of them is decided, and none of them stops the land:

- **A new constructor of a type that the run made.** `box = Box(value)` with a value of an open type can give a type that no code names, such as `Box{Vector{Any}}`. The run copies the list of the constructors into the
  description of this type, and the description keeps this copy. When a later version adds a constructor with another count of values, `Box{T}(first, second)`, then `typeof(box)(first, second)` throws a
  `MethodError`. The call `Box{Vector{Any}}(first, second)` by the name is right. A type of the file gets the added calls from `add_type_calls`. The list of a made type is not in the memory for new code, so its
  distance does not always fit into the description.
- **A first call while the compiler works.** A function that is only in the store gets its machine code at its first call. This is not possible while the process makes the machine code of other code, so the call throws an
  exception. It happens in a hook, but not in its first call (section 6.8). It also happens when only new code names `edit_program`, because the functions of the edit itself then wait. A program avoids it when its own code names these functions. The exception does
  not name the function, because the process has only the short name of the store in its memory. A better rule can be that the first call of a function of the compiler makes the machine code of all that it calls.
- **An edit with hundreds of callers** needs 2 to 10 s.
- **An edit can not delete a definition.** `edit_program` takes only the text of definitions, as `giulia set` does.
- **A comparison takes the name of a branch.** `ask_program(["compare", …])` can not take the number of a program, but an agent knows its versions by these numbers.
- **A text with a definition in it needs marks.** The language has no `raw"…"`, so an agent must write `\"` and `\$` in a definition that it sends as a text. A file avoids this.

### 6.5 The results of the steps 3 and 4

**The complete editor,** measured on 2026-12-31 with 184,361 functions in a file of 104 MB, a window of SDL on a screen that nobody sees, and two processors. A script is the agent. It sends new code to the window, as the code tool will do.

| Step of the script | Code | Result |
|---|---|---|
| read a definition | `ask_program(["show", "_render_circle!"])` | the text, in 15 ms |
| find its callers | `ask_program(["uses", "_render_circle!"])` | `_dispatch_render_elem!`, in 26 ms |
| write an edit | `edit_program(text)` | version 9 with one changed function, in 5.7 s |
| change to it | `change_editor_program!(editor, version)` | 33,844 blue pixels are red, and no other pixel is different |
| change back | the same with the first version | the picture is equal byte for byte, 0.17 s with the picture |

- **A document with edits that are not saved** is the same before the change, after it, and after the change back.
- **One function belongs to the editor:** `change_editor_program!` calls `change_program`, and then the editor draws all again, because a part of the window keeps what the version before made.
- **The program must name the functions for the agent in its own code,** so that its file has them. A function that waits for its first call can not get its machine code during an edit.
- **A new function whose argument has no written type** works for values of different types, also when only the run knows them.
- **Each refused edit or change** gives a message, and the window goes on: a call with the wrong count of values, a text with an error, an unknown name, a function that waits, and a version that does not exist.
- **The first call of a function with a large result crashed.** The entry of a function that waits took the address of the result as its table. The repair and its check are with step 2.

**An edit was too slow (fault 481).** It needed 4.5 to 8.5 s in this program. The window stands still in this time.
The repair is on the branch `errors-of-an-edit`, commits b9a2f6b1a to 758dfe357. It waits for its land.

- **The cause:** the program has 10 errors in code that the compiler made for types that are values. Such an error counts only when the program needs the code. To find that out, the server searched the whole program, before the
  edit and after it. An edit with an error started the same search for each function with keywords that waited for the function with the error.
- **The repair:** three short questions answer these cases without the search. Is there a caller that still names the code, also through a call that selects its method in the run? Does each call of the code have the error itself?
  And the list of the errors asks nothing about code that only waits for a function with an error.
- **Another fault stood in the old short question (fault 497):** its answer depended on the order of the questions. An older version of a program could leave a wrong error, also in the answer of `giulia set`. Now each short answer is also the
  answer of the search.
- **Rejected: a rule of its own for an edit from inside,** which walks only from the changed answers (0f693367f, 180 lines). For `_render_circle!` it went to 98,394 slots and needed more than 5 s.

The times in the window of the complete editor, on 2026-12-31. The time of an edit is that of `edit_program`, with its machine code. For a refused edit, it is the time until the answer.

| Edit | Before | After |
|---|---|---|
| a new color in `_render_circle!` | 4.5 to 8.5 s | 0.45 s for the first one, then 0.17 s |
| a new function | not measured | 0.30 to 0.35 s |
| a wrong call in `_render_circle!` | 40 to 46 s, measured with the first part of the repair | 0.20 to 0.28 s |
| a wrong call in `_dispatch_render_elem!`, which has keywords | not measured | 0.23 s |
| a wrong call in a closure of `open_pane!` | not measured | 0.22 s |
| a name that nothing has, or a text with an error | not measured | 0.06 to 0.10 s |
| an unknown field in `getindex` of `ImmutableList` | not measured | 4.2 s |

- **The proof:** the file `test/EditErrorsTest.gl` on that branch compares random edits with a search of the whole program for each question, and it checks that an edit behind keywords starts no search. 2,608 random
  edits on the code of 758dfe357 had no difference, and 402 of the last 2,237 brought an error. The test agent of step 4 gets the same picture as before.
- **What is still slow:** an edit of a function that very many functions use, because the check looks at its callers again. `getindex` of `ImmutableList` needs 4.2 s, and a new field of `GraphicsCircle` needs 27 s in the
  store of the editor. This is fault 499, and it has no repair yet. The search for the errors itself takes 5 to 13 ms there. The time is in the check of the callers and in the store of their answers.
  Also, code with an error that no definition needs any more starts the search at each edit after it. The complete editor has no such code now.

**An instance ended without a reason (fault 498).** An answer said only `crashed`. Two causes gave this in the work on fault 481: the system ended the process because the memory of the job was full, and a probe set a limit of
the processor time for its own process. The variables stayed as before the request.

- **The repair (cd97059a6 on `errors-of-an-edit`):** the field `reason` says that the memory was full when the system counted such an end in the control group during the request. Else it names no cause. A job with 1 GB showed
  both texts.
- **Open, for the user:** a full memory in the complete editor. An executable has no copy of itself, so such an end loses the edits that are not saved, and no message tells why. This is from a read of the code, not from a test.

### 6.6 What a question can do

`ask_program` takes the five commands that only read: `show`, `uses`, `list`, `compare` and `versions`. It refuses each other word before it opens the store, with this message:

    a question about the program has the words of the command show, uses, list, compare or versions, and not set

| Refused | Commands |
|---|---|
| they change a program | `set`, `rename`, `move`, `delete`, `bind`, `merge`, `load` |
| they run or build code | `test`, `explain`, `profile`, `run`, `build`, `explain-fault` |
| they work with instances | `start`, `evaluate`, `update`, `forget`, `copy-instance`, `exchange-instances`, `stop`, `instances` |
| they work with branches | `branch`, `branches`, `branch-settings`, `delete-branch` |
| they write files, or clean the store | `save`, `write-seed`, `collect` |

`branches`, `instances` and `explain-fault` also change nothing. They stay refused, because an edit already gives the name of its branch, and a program has no instances.

**A question changes no definition, no branch and no file of a person. But today it can write a check into the store.** A check is what the compiler found out about a program. This came up on 2026-12-31 from a read of the code, and a
test showed it on 2027-01-01.

- **The cause:** a question opens the store with a connection that can write (`open_store` in [ProgramQuestion.gl](../../parser/ProgramQuestion.gl)). The five commands open the program with `open_program`, and this function writes in
  two cases:
  1. The program has no check of this compiler, for example after a `giulia set` of another version of Giulia. Then `check_again!` checks the whole program and stores the result.
  2. A library of C, such as SDL, has another version than at the last check. Then `update_libraries!` stores a new check.
- **What a person sees:** the window stands still during the check, because a question has no hook. In the first case, this is a check of the complete editor. Nobody measured this time.
- **The repair,** which "Giulia coordinator" accepted on 2026-12-31: a question reads with a connection that can not write, as the compiler in the process does already (`open_database_for_reading` in
  [OwnStore.gl](../../server/OwnStore.gl)). SQLite then refuses each write, so no later change of a command can bring one back.
- **The answer is right, or it is a message.** In the two cases, the question makes no check and gives no old answer. It throws an exception with one of these texts:

      the program 412 has no check of the compiler in this process, and a question makes none; `edit_program` makes one for the program that it changes
      the library libSDL2-2.0.so.0 changed after the last check of the program 412, and a question makes no new check; `edit_program` makes one for the program that it changes

- **The next edit makes the check,** also an edit that is refused after it, because `edit_program` opens the program with a connection that writes. It makes the check only for the program that it changes. So a comparison with a
  branch of another compiler stays refused.
- **A new file of a library with the same content is no such case.** The compiler compares the content, so the answer is right. Only the note about the new file stays out of the store.
- **Rejected: the answers of the check that the store has,** in the two cases. They can be wrong for this compiler or this library, and nobody sees it.

**A question sees each edit of its own program at once.** `edit_program` ends its transaction before it returns. The new version can then still be in the log of SQLite and not in the file of the store, and a connection that only reads
finds it there too. A refused edit leaves nothing, so a question after it reads the version from before.

**The tests** are in [QuestionChecks.gl](../../test/QuestionChecks.gl), and `ProgramQuestionTest` runs them. They have a file of their own, because the two complete checks of the program need too many instructions beside the other checks
of `ProgramChangeTest`. The source of before failed in four of the six checks.

- [x] One test for each of the 28 refused commands: the message names the command. The test takes the names from the text of `giulia help`, so a new command can not stay without a test.
- [x] Each of the five commands, with each option, writes nothing. A second connection reads `PRAGMA data_version` before and after the question, and this number changes with each write of another connection. The files of the folder
  stay the same too.
- [x] A program without a check of this compiler: each of the five commands gives the first text and writes nothing. After an edit, the same question gives its answer. This test fails before the repair.
- [x] The same for a library with another content, with the second text. This test fails before the repair. A library with a new date and the same content gives the answer. Before the repair, this question wrote too.
- [x] An edit, then `show` and `uses` in the same run: both have the new text and the new callers, while the log of the store is not in its file yet. After a refused edit, both give the same as before it.

**One text was also wrong.** `ask_program(["show", "get_color(Circle)", "--version", "9"])` without such a version answered with a command that nobody can type: `giulia versions the program get_color(Circle)`. Now it names the call `ask_program(["versions", "get_color(Circle)"])`.

### 6.7 The complete way of the goal

A person writes a prompt in the window, and the agent changes the window. This table has each step of the way, with its state on 2026-12-31. No join is on `main` yet.

| | Step | With what | Which join of Giulia has it | What is missing |
|---|---|---|---|---|
| 1 | The person writes to the agent in the Assistant tab. | the chat of the editor | needs none | Nothing. It is on `main` of ProjecturEd. |
| 2 | The agent sends code into the window. | the tool server and the code tool `execute_julia_code` | third for `run_code`; fourth for a given function that the code calls by its name (56c87b24c) | **Both parts, in ProjecturEd.** See below. |
| 3 | It reads a definition and finds its callers. | `ask_program` | **the join after the fifth** | A seed. The merge with the fifth join and the tests of section 6.6 are done (2027-01-01). |
| 4 | It writes a change. | `edit_program` | third; fourth and fifth make it fast | The time of an edit that very many functions use (fault 499, way C). The user decides. |
| 5 | It sees the errors, and nothing changed. | `EditException`, with the answer of `giulia set` | third; the fourth repairs a wrong error (fault 497) | Nothing. |
| 6 | The window runs the new version. | `change_program`, and a function of the editor that draws all again | third | The function of the editor. It has three lines and is only in my test script. |
| 7 | It takes the change back. | `change_program` with the version before | third | Nothing. A document that the new code changed stays changed, and `Ctrl+Z` takes that back. |
| 8 | The change is there after a restart. | `build_program` makes a new executable from inside | fourth | The editor does not call it yet. Without it, the old program starts again (decision 1). |
| 9 | The change goes into files for git. | `giulia save <branch> <folder>` | on `main` already; since the fourth, it writes only into its own folder | It is a command and no function, so it needs a server for this store. It writes **the text of Giulia**. |

**What is missing in ProjecturEd, in the order of the work:**

1. **The tool server** (step 2 of [the plan of the assistant](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-assistant-works-in-the-executable-of-giulia.md)). The rules for HTTP and MCP are on the branch
   `converter-connections-next`, whose last commit is of 2026-12-30. The server starts there, but it takes no connection yet. The plan of the assistant names three causes for this as row 20, and says that row 20 waits for a decision
   of the user.
2. **The code tool** (step 4 of that plan) is in work on `converter-run-code`. 41ddb9c10 brought its first part, code that runs in a module of the program. Open are the tool itself, the stop button, its test sets, and the recorded
   requests. One option waits for the user: code that sees only the given names and the library. The land of the tool also waits for a word of the user.
3. **The four functions in the program.** The converter must take `ask_program`, `edit_program`, `change_program` and `build_program` into the editor, with the function of step 6. No branch of ProjecturEd names them yet.
4. **The store beside the executable.** The program needs the store that built it, and the folder for a person does not have it. In the trial, the folder with the store has 2.4 GB.

**What no plan has yet: the way back into the Julia source.** The agent changes the text of Giulia that the converter made (decision 5). The next conversion of ProjecturEd starts from the Julia source and does not have this change.
Until ProjecturEd is a program
of Giulia, a person must make a change that stays in the Julia source too.

**What works today without the steps 1 and 2:** a script did the steps 3 to 7 in the complete editor ([section 6.5](#65-the-results-of-the-steps-3-and-4)). In the trial folder for the user, an agent in a terminal can do the same. It
sends its code to the window through a file, with the slow edits of 4 to 9 s.

### 6.8 The first call of a hook

`run_code` and `edit_program` call the hook one time before the compiler starts. What the hook calls for the first time gets its machine code there.

- **The price:** one call of the hook for each edit and for each code that the process does not know. Without the call, a new text such as `xor(5, 1)` needs 20.07 million instructions, and with the call of a hook that only
  counts 20.08 million. A known text needs 0.709 million both times, because its run does not call the hook before.
- **While the compiler works, a check calls a hook only when this work started with a first call of it.** `call_hook` asks this, and each check calls the hook through it. So the rule holds for each way into the compiler:

  | Work of the compiler | First call of the hook, and calls during the work |
  | --- | --- |
  | new code, an edit, a build | yes |
  | a change to a version that this process did not prepare | yes |
  | a change to a prepared version | no, because it is short |
  | the types among the given values of new code | no, because this work comes before the first call |
  | a function that waits for its machine code | no |

  A function that waits gets no first call of the hook. Such a function can wait in the hook itself, and a large code has hundreds of them, so a picture before each one is too slow. The hook misses only the time of this one function.
- **Rejected: a hook is ready after each complete call outside of the compiler, until the program changes.** It gives a picture also during the work for a function that waits. But a hook can take another way in that call, for example when it
  draws only from time to time. Then its next call needs a function without machine code and throws. `check_outer_hook_of_types` showed this with a hook that draws only while the compiler works, and a call at each check.
- **Rejected: the machine code of each function that waits, before the compiler starts.** It must be each one, because the hook can get a function as a value. It makes each hook right, but in a small program with the
  library 27 functions waited after `string(sort([3, 1, 2]), Dict("a" => 1))`. With all that they call, these were 2,500 functions, and their code took 5.8 s (one run on a machine with other work).
- **Open: a hook that takes a new way while the compiler works,** for example after a click on something that only the last change brought. The call throws, and the code or the edit stops. The next try works
  (`check_new_way_of_hook`).

A way that closes this, not built: **the hook runs in a task of its own.** A check of the code changes to this task, and the task changes back at the end of the hook. When the hook needs machine code while
`is_reading` holds, its task waits, and the compiler goes on. After `end_reading_program!`, the function gets its code and the hook goes on. What this needs:

- a change to one task and back. `yield()` is not enough, because each other task of the program would then run in the middle of the compiler, and its first call would throw.
- an exception of the hook must come to the code that it interrupted, also when the task waited in between. `run_code` must wait for the end of a hook that is not complete before it returns.
- the scoped values of the code do not go to the hook, as today with `CODE_HOOK`.
- a window stands still for the rest of the compilation in this case. In the complete editor, an edit takes 4 to 9 s.

It is about 60 lines (a guess). A trial of the live editor can show whether a person meets this case.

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
