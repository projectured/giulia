# An edit refuses the errors that the program reaches

> State 2027-01-01: the repair of fault 578 is built. Section 4 has a question for the owner.

## 1. The problem

`giulia set` takes an edit with an error, because an agent repairs a program in steps. A program that edits itself can take such an edit of another agent into its own version, with `from`. Two things went wrong:

- **The edit threw an exception without a reason for the caller:** `there is no code for language %count_items(Any)`. A function with a written result type keeps its callers valid when it has an error. So the new code of a caller named
  a function without code.
- **The edit was good when no new code named the function,** and the program changed to the version. A call of the function then ended the process, and no `catch` took this end.

No other agent is necessary: a program can have a wrong function that nothing calls, and an edit can call it.

## 2. What is decided

1. **The edit is refused** when the function that the file of the program starts with reaches an error. The `EditException` names the definition and its errors, and the store has nothing of the edit. This is the rule of `giulia build`.
2. **`change_program` refuses such a version** with a `ChangeException`.
3. **An error that the program does not reach refuses nothing.** An old value or a new code can still call such a function. It then waits for its first call, as each function without machine code, and this call throws an exception.
4. **The look costs nothing in a program without an error.** The list of the errors is in the store.

## 3. How it works

- `find_stop_of_process` ([ProgramVersion.gl](../../parser/ProgramVersion.gl)) reads the number of the start function in the file that runs, and finds the function in the new program.
- `find_stop_of_function` ([Build.gl](../../server/Build.gl)) asks `find_obstacles`, which looks at all wrong functions in one walk. Then it lists each definition with an error that the start reaches.
- The edit asks in its transaction, after the check of the new errors. So a refused edit ends with the transaction.

## 4. A question for the owner: the way of Julia

In Julia, the edit is good, and only a call of the broken method throws an exception. The price of each way for the live editor:

| | The edit is refused (now) | Only the call throws |
| --- | --- | --- |
| one broken method of another agent | each edit with the `from` of this branch is refused, until an edit repairs the method | the edit is good |
| the way out | the same edit with a good text of the method. An edit without `from` goes on without the other agent. | none is necessary |
| what the program can lose | nothing | an error in `length(::Pebble)` stops each function that asks for the length of an open value, also for a text. So the program can perhaps not draw and not edit itself any more. |
| the work | done | the compiler must give a function with a call of a broken method its code, and only this one call must throw |

**Recommended:** the refusal now. The way of Julia is right only together with the last row, and this is a change of the check. It belongs to the question about way C of
[the marks of an edit](the-marks-of-an-edit-stay-in-the-store.md), which also lets new code run before the program has no error.

## 5. The proof

- **The checks** ([ReachedErrorChecks.gl](../../test/ReachedErrorChecks.gl)) pass. The first five fail with the source of before. Another agent breaks a definition of the branch; the edit and `change_program` are refused with the error; the
  program still draws, repairs the definition with its own edit, and changes to the new version.
- **Own methods of 13 functions of the language** have an error, one after the other. In this program, 8 of them are refused, because its start reaches a call with an open value: `length`, `==`, `show`, `print`, `iterate`, `getindex`,
  `hash` and `getproperty`. The other 5 are accepted, and the program works with the version: `isequal`, `ncodeunits`, `push!`, `+` and `isless`.
- **An edit that changes nothing** and has a `from` also brings the edits of the others into the version, so it has the same look at the errors.
- **`build_program`** takes the program of the branch with the error. It is refused with the same error and writes no file, and a function that does not reach the error gets its file.
- **The near files:** 18 files with 2,257 checks.
- **Random edits:** 4 rounds of `own-edits` with 800 edits, and 4 rounds of `program-changes` with 1,200 changes, have no difference.

What is left: the seed of the join that takes this, and the two scripts of the session that found the fault.
