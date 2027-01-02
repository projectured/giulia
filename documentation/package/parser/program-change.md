# The change of a program that runs to another version

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [program-edit.md](program-edit.md), [run-code.md](run-code.md), [executable.md](../runtime/executable.md#the-own-store-of-a-program)

`change_program` gives a program that runs the code of another version, without a new start. The program keeps its data, its tasks and its open files:

```julia
old = get_program_version()                  # 412, the version that runs now
edit = edit_program("function get_color(circle::Circle)\n    return RED\nend")
change_program(edit.version)                 # the next call of get_color runs the new code
change_program(old)                          # and back to the version from before
```

The number is that of a program of the store: a version that this process made, one that another agent wrote into the branch, or an older one. This document says what changes, what stays, and when the program can not change.

## What the program does after a change

- **`get_program_version()` gives the number of the version that runs.** It is the number of the last `change_program`, or that of the file before the first one. An edit alone and a change that is refused do not change it. The first call opens the store, as the first `run_code` does, so it throws an exception in a program without its store.
- **Each call after the change runs the new code.** A function that runs at this moment goes on with its old code until its end.
- **A constant gets its value again** at its first use, when its computation can reach a definition that changed. When the program changes back, the constant has the object from before.
- **The values stay.** An object that the old version made is an object of the new version too.
- **A new struct comes with its first use.** A struct that somebody deleted and wrote again is another struct, also with the same text.
- **A name follows `giulia rename`.** `string`, `typeof` and `nameof` give the names of the version of now, also for an object that an older version made.
- **Code finds a field by the name of its own version,** in `span.to_place`, `getproperty`, `setproperty!`, `getfield`, `setfield!`, `hasproperty` and `isdefined`, and `fieldnames` gives these names. After a rename of
  `to_place` to `last_place`, an old closure still reads `span.to_place`, and new code reads `span.last_place`, each one for old and for new objects.
- **An object of a deleted struct stays.** A call of such an object, and `applicable` or `hasmethod` about it, give what the last version with the struct gives.

## Closures

**A closure whose code changed stays in its own version,** with all that it calls and with the constants of this version. A new version can keep other variables for the same closure, so the old variables and the new code do not fit.
Each other closure goes on with the version of now. The same holds for a task that did not start yet.

| Case | What a call gives |
| --- | --- |
| the closure and what it holds did not change | the code of the version of now |
| the code of the closure changed | the code of its own version |
| the closure calls a function that changed | the version of the closure decides, as in the two rows above |

- **To get the new code, make the closure again.** In ProjecturEd, this is a new computation of the cells.
- **A small function belongs to the code of its caller,** because the compiler copies it. So a closure that calls a small function changes with it.
- **An old closure gives an exception for a value of a new struct,** when its version has no method for it.
- **Two closures of one place with other code are not the same** (`===`).
- **A function as a value** goes on with the version of now, and with its last version when its last method is deleted. `applicable` and `hasmethod` say the same about such a call. A function that still has a
  method for other values gives a `MethodError`.

## When the program can not change

A `ChangeException` has the reason as its `message`. Nothing changed then. [The text for a person](run-code.md#how-a-program-gets-it) needs its name in the command of the merge.

| Reason | What the caller can do |
| --- | --- |
| a function that waits on a stack has other code in the new version. The message names the function and the task. | try again when the function returned, for example in the next frame |
| the program of the number does not have a function that waits. It belongs to another branch. | give the number of a version of this program |
| the function that the file of the program starts with reaches an error in the new version, which another agent left there. The message names the definition and its errors. | repair the definition with an edit, and change to its version |
| a struct has other fields, or other types above it. Fields in another order are other fields, and so is a field with another name, unless `giulia rename` gave it this name. A field that an edit took away and another edit wrote again is the same field. This holds for each name that the field had in a version that ran. This is also so for a struct with type parameters such as `Wrap{T}`, when only the run made its types | the message names a version with the struct as the objects have it. Write the struct as in this version again in the next edit, or give the new struct another name. Without this, each later version is refused too, because an edit comes on top of the one before. Such an edit makes no machine code, so it is not slower than another edit |
| a scoped value has another type than in a version that ran, also when a version between them did not have it | give the new constant another name, because `with` can hold a value of the old type. A definition that was deleted and written again is a new scoped value |
| the build has no list of what its code read | build the program again |
| a hook of new code or of an edit runs | wait for the end of this work |

A function in the main loop of a program always waits. So a program that changes itself keeps its loop small, and calls the functions that people change from there.

## How it works

1. **The preparation.** `edit_program` prepares its version: it finds the changed code and compiles it. For another version, the first change does this work.
   - A version has only its differences from the version that it was compared with, so a list grows with the edit and not with the program ([ProgramVersion.gl](../../../parser/ProgramVersion.gl)).
   - The search starts with the answers of the check that are other ones, and goes to their readers in the table [`build_readers`](../server/store.md) ([BuildReaders.gl](../../../server/BuildReaders.gl)).
   - The structs come first. When a struct of the file has other fields, the preparation ends there, because the readers of a struct can be much of the program.
   - The process keeps the list of the answers that its own edits wrote. For a version of another agent, it searches them in the store, which reads the states of all questions.
2. **The look at the stacks.** The program compares the functions that wait on each stack with the changed code. A function that has another code stops the change.
3. **The change.** The program writes the entries that differ into its table of functions, between two calls. No other task and no hook runs in this moment ([ProgramChange.gl](../../../parser/ProgramChange.gl)).

- **One table for the version of now.** The table keeps its address, so the change writes only its differences. A version that leaves an old closure behind gets a table of its own, and its functions call each other through it.
- **The machine code stays in the process.** Two versions with the same code of a function share it, so a change back compiles nothing. Each new version of a function takes about 50 KB. A change
  between two versions that exist already takes no memory that stays.
- **What `run_code` brought** belongs to the version of its time. A change takes it out of the table, and the next use brings it again.
- **A version does not know each slot.** New code or a first call of another version can bring a slot that nobody compared. The code of such a slot is `UNKNOWN_CODE`, and the program of the version says whether it has the slot. One function, `find_call_code!`, decides what a version has for the call of a value: the code, a refusal, or nothing. Then the call goes on in the version that had it.
- **A first call finds the version of its caller,** because the table of the caller goes to the compiler.
- **A type that the run made,** such as `Wrap{Int}`, stays in each version, and an old closure can still make one more after a change. The block `forms Wrap` of a version has the calls of its values and the
  names of its fields ([MadeType.h](../../../runtime/MadeType.h)). After a change that gives this block another content, a call of such a value looks for its method in the block of its caller, which needs more
  instructions than the list in the description of the type.
- **The process has the names of now,** in one list for the fields and one for all other names. The table of an older version keeps the names of fields in which its version differs
  ([FieldNames.h](../../../runtime/FieldNames.h)), and each search for a field asks for the names of the table of its caller. Most versions keep no name, because only a rename or a new text of a struct gives a
  field another one. When a type comes into the process after such a change, each older version gets its own names of the fields at once ([VersionNames.gl](../../../parser/VersionNames.gl)).
- **A type as a value** has the constructors of the version of the caller, because the list of them has an entry in the table.

**The cost.** In a small program, an edit needs 7 to 80 ms and a change less than 1 ms. The numbers of the complete ProjecturEd are in [the plan](../../../plan/pending/a-program-changes-itself.md#62-the-design-of-step-2).

## Limits of today

- A constant or a closure that only new code brought is another one in each version that the process prepared before this new code.
- In rare cases, two old closures of one place and one version are not the same with `===`.
- The process never loses a struct. So a struct that new code brought refuses a later version where it has other fields, also when no object of it is left.
- A function that waits on a stack can call a function as a value, such as `step(n)` with a `step` that only the run knows. When the new version deleted the last method that fits, the next call throws an
  `ErrorException` with "there is no code for", and not a `MethodError`.
- A function that waits for its first call can not get its machine code while the process makes the machine code of other code. This happens in the work on an edit itself. It also happens in a hook, but not in
  its [first call](run-code.md). The call throws an exception.
  So a program that lets new code call `edit_program` or `change_program` also calls these functions in its own code, and then its file has them ([run-code.md](run-code.md#how-a-program-gets-it)).

## The tests

| Test | What it checks |
| --- | --- |
| [ChangeChecks.gl](../../../test/ChangeChecks.gl) | each rule of this document, in a program that edits itself and changes itself. [ProgramChangeTest.jl](../../../test/ProgramChangeTest.jl) builds it and runs each check in a process of its own. |
| [MadeTypeChecks.gl](../../../test/MadeTypeChecks.gl) | the same for the types that only the run makes: an edit of their struct, of its calls and of its constructors. [MadeTypeChangeTest.jl](../../../test/MadeTypeChangeTest.jl) runs the checks. |
| [StructChangeChecks.gl](../../../test/StructChangeChecks.gl) | the same for an edit of the fields, of the calls and of the name of a struct, which the file has or which new code brought. [StructChangeTest.jl](../../../test/StructChangeTest.jl) runs the checks. |
| [FieldNameChecks.gl](../../../test/FieldNameChecks.gl) | after a rename of fields, old and new code finds each field by the name of its own version: reads, writes, questions and the lists of names, for old and new values. [FieldNameChangeTest.jl](../../../test/FieldNameChangeTest.jl) runs the checks. |
| [ClosureChangeChecks.gl](../../../test/ClosureChangeChecks.gl) | after an edit that takes a closure out of a function that stays, the closures that live keep their code, and the program can change back. [ClosureChangeTest.jl](../../../test/ClosureChangeTest.jl) runs the checks. |
| `program-changes` of [run-comparisons.jl](../../../test/run-comparisons.jl) | 300 random changes: the picture is that of stock Julia for the text of the version, each old closure gives the value of its version, and the table has the code of the compiler |
