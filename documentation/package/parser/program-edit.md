# An edit of a program from inside of its process

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [run-code.md](run-code.md), [store.md](../server/store.md), [executable.md](../runtime/executable.md#the-own-store-of-a-program)

A program that has the compiler can write a new version of itself into the store that built it. `edit_program` takes the text of new and changed definitions, as `giulia set` does:

```julia
edit = edit_program("function get_color(circle::Circle)\n    return RED\nend"; branch = "gradient")
edit.version        # 413, a program of the store
edit.branch         # "gradient"
```

The compiler of the process checks the definitions and all their callers before it writes. Then `giulia show`, `compare` and `build` work with the new version as with each other one.
**The process goes on with its old code** until it calls [`change_program(edit.version)`](program-change.md). An executable of the new version comes from `giulia build gradient`.

This document says where the version goes, what happens when others edit the same branch, and when an edit is refused.

## How a program gets it

```
giulia merge giulia-compiler main --only edit_program EditException change_program ChangeException --with-used
```

The program needs the store that built it at the same place, as for [`run_code`](run-code.md#how-a-program-gets-it).

## The branch

- **The first edit makes a branch** from the program of the build. The branches of others do not change.
- **The caller can give the name** with `branch`. Without it, the name is that of the file of the program and a number: `editor-1`, and `editor-2` for the next process of this file.
- **A name that a branch already has is refused.** So a process never writes into a branch by accident.
- **The name counts for the first edit.** Each later edit goes into the same branch, and one with another name is refused with the name of the branch.
- **A refused first edit makes no branch.**

## The edits of others

Another agent can edit the branch with `giulia set` at the same time. The process then has a line of its own: `edit.version` has only the edits of this process, and the branch gets a merged program too.

| Field of `ProgramEdit` | What it has |
| --- | --- |
| `version` | the program with the edits of this process |
| `merged` | the program of the branch, when it also has edits of others, or 0 |
| `branch` | the branch, or `""` when no edit changed anything yet |
| `taken` | the definitions that others changed and that this version has for the first time |
| `modified` | the functions of the process that get other machine code when the program changes to this version |

**When both changed the same definition, the edit is refused.** The message has both texts and the number of the program of the branch, as for `giulia set`. An edit with this number as `from` starts there:

```julia
edit_program("function get_step()\n    return 7\nend")                 # EditException: {"conflicts": [...], "program": 415}
edit = edit_program("function get_step()\n    return 7\nend"; from = 415)
edit.taken                                                           # ["get_step()", "use_step()"]
```

`from` says in which program the caller read the text. The new version then has the edits of the others too, and `taken` names them. A text of one of them that the caller read before is old now. Without this list, the caller can write
an old text over a new one, and an edit goes away without a word.

## The hook and a stop

`edit_program(text; hook)` calls `hook()` about each 10 ms until the end, as [`run_code`](run-code.md) does. So a program can draw while the compiler works. The hook only draws and looks for a stop: `run_code`,
`edit_program` and `change_program` throw an exception in it. An exception of the hook stops the edit.

**A stopped edit leaves the store and the program as they were.** When the store has the edit already, the process takes it back: a branch of the first edit goes away, and another branch gets its program from before. When another
agent built on the edit in this moment, the branch keeps it, because the work of the other agent needs it. It then counts as an edit of others.

## When an edit is refused

An `EditException` has the reason as its `message`, which is the answer of `giulia set` in JSON. The store then has nothing of the edit.

| Reason | What the caller can do |
| --- | --- |
| the text has an error, or gives an error in a definition that had none before | change the text; an edit of the definition and its callers together can be good |
| a conflict with an edit of another agent | make the edit again with `from` |
| the name of the branch, as above | give another name, or none |
| the branch has the setting `tests` or `git` | delete the setting, because a program can not run the tests of a branch and can not make its commits |
| the store has the program of another build, or has the program no more | build the program again |

`giulia set` takes an edit that gives an error in another definition, because an agent repairs a program in steps. `edit_program` refuses it, because the process must be able to change to each of its versions.

## How it works

1. `edit_program` opens a second connection to the store, because it writes. The connection of [the compiler in the process](run-code.md#how-it-works) only reads.
2. It opens the program of the version, makes the edit in memory, and checks it with the functions of the server ([ProgramEdit.gl](../../../parser/ProgramEdit.gl)). It refuses an edit that
   [brings an error](#the-errors-that-an-edit-brings).
3. In one transaction, it makes the branch if there is none, writes the version, and moves the branch. When another agent was faster, it starts this step again.
4. It compiles each function that has another machine code in the new version and that the process has. So the change to the version compiles nothing. The machine code stays in the process and does not go into the store.

- **The settings of the compiler are those of the server** that built the program, and not those of the process. The table [`compilers`](../server/store.md) has them.
- **A record of such an edit names the whole compiler.** A server knows [which functions of the compiler](../compiler/questions.md) made an answer, and a program does not. So the next version of Giulia computes these answers again.

### The errors that an edit brings

An edit brings an error when the program needs the definition with the error, and when the definition had no error before or the program before did not need it. This is the rule of the
[branch setting `tests=no-worse`](../server/server.md#a-branch-whose-tests-must-pass).

A program needs each of its definitions. But the compiler also makes code that has no definition, such as the call of a constructor with a list of values. A program can keep such code from an earlier version, with an
error, although nothing calls it now. Only a walk over the whole program can say this, and in a program with 200,000 functions the walk takes seconds. An edit usually changes a few answers, so
[EditErrors.gl](../../../parser/EditErrors.gl) looks at these first:

- **Code without an error before** is new or changed. The walk stops at the first function that calls it, so it is short for most code.
- **Code with an error before** counts only when nothing needed it before. The edit can give it a need only through an answer that the edit changed. So a walk from the changed answers finds each such code. When this walk does not come
  to the code, the edit did not bring its error.
- **Two cases need the whole program**: the walk comes to the code, or the edit changed something that can bring a code to a call whose own answer stays the same. These are the first call of a type that only the run knows, and a
  change of a struct or of a method for properties.

## The tests

| Test | What it checks |
| --- | --- |
| [ProgramEditTest.jl](../../../test/ProgramEditTest.jl) | the names, the conflicts, the refused edits, the errors that an edit brings, the modified functions, and small rounds of the comparison below |
| [ChangeChecks.gl](../../../test/ChangeChecks.gl) | the hook, a stop at each moment of an edit, and a stop after another agent built on the edit |
| `edit-errors` of [run-comparisons.jl](../../../test/run-comparisons.jl) | random edits, beside other agents that write errors into the branch: the short rule finds the errors that two walks over the whole program find |
| `own-edits` of [run-comparisons.jl](../../../test/run-comparisons.jl) | 200 random edits give the definitions and the answers of the check that `giulia set` gives, and no edit goes away while other agents edit the same branch |
