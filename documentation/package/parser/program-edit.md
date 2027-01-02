# An edit of a program from inside of its process

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [run-code.md](run-code.md), [store.md](../server/store.md), [executable.md](../runtime/executable.md#the-own-store-of-a-program)

A program that has the compiler can write a new version of itself into the store that built it. `edit_program` takes the text of new and changed definitions, as `giulia set` does:

```julia
edit = edit_program("function get_color(circle::Circle)\n    return RED\nend"; branch = "gradient")
edit.version        # 413, a program of the store
edit.branch         # "gradient"
```

The compiler of the process checks the definitions and all their callers before it writes. Then `giulia show`, `compare` and `build` work with the new version as with each other one.
**The process goes on with its old code** until it calls [`change_program(edit.version)`](program-change.md). An executable of the new version comes from `giulia build gradient`, or from [`build_program`](program-build.md) in the program itself.

This document says how a program reads its own definitions, where the version goes, what happens when others edit the same branch, and when an edit is refused.

## How a program gets it

```
giulia merge giulia-compiler main --only ask_program edit_program EditException change_program ChangeException --with-used
```

The texts of the two exceptions for a person [need their names in the command](run-code.md#how-a-program-gets-it) too. The program needs the store that built it at the same place, as for [`run_code`](run-code.md#how-a-program-gets-it).

## Read the program before an edit

`ask_program` answers a question about the program. The words are those of a [command of `giulia`](../../guide/command-reference.md) without the branch, and the answer is that of the command:

```julia
ask_program(["show", "get_color(Circle)"])     # {"program": 412, "slot": "get_color(Circle)", ..., "text": "function get_color(circle::Circle)\n    ..."}
ask_program(["uses", "get_color(Circle)"])     # the callers
ask_program(["list", "color"])                 # the definitions with this text
```

- **The commands** are `show`, `uses`, `list`, `compare` and `versions`, with all their options.
- **The answer is about the version from which the next edit starts:** that of the last edit of this process, or that of the build. The program can still run an older one.
- **`version` asks about another program:** `ask_program(["show", "get_color(Circle)"]; version = 415)` reads the text that an edit with `from = 415` changes.
- **`compare` names a branch.** After some edits, `ask_program(["compare", edit.branch]; version = 412)` gives all that changed since the program 412.
- **A question that the command refuses throws an exception** with the reason. A hook can not ask while the compiler works.
- **A question writes nothing.** It takes only the commands that read, and its connection to the store can not write.
- **An answer is right, or it is an exception.** A question makes no check. When the store has none of the compiler in this process, or when a library of C changed after the last one, the exception says so. The next `edit_program`
  makes the check for the program that it changes.
- **A question sees each edit of this process at once,** and nothing of a refused one.

## The branch

**The first edit goes on in the branch that the file of the program came from.** So a program that edits itself and [builds itself again](program-build.md) leaves one branch with all its versions. The caller can give another name with `branch`.

| The first edit | Its branch |
| --- | --- |
| without a name | the branch of the file, also `main` |
| without a name, and the branch of the file is gone, or has another program than the file, or has the setting `tests` or `git` | a new branch, whose name is that of the file and a number: `editor-1`, or `editor-2` when there is an `editor-1` |
| with a name that no branch has | a new branch with this name |
| with the name of the branch of the file | this branch. It is refused when the branch has another program than the file. |
| with the name of another branch | none, because the edit is refused |

- **A new branch starts from the program of the file.** The edits of others stay in their branches.
- **Two processes of one file** do not meet: after the first edit of one of them, the branch has another program than the file, so the other process makes a new branch.
- **The name counts for the first edit.** Each later edit goes into the same branch, and one with another name is refused with the name of the branch.
- **A refused first edit makes no branch.**

## The edits of others

Another agent can edit the branch with `giulia set` at the same time. The process then has a line of its own: `edit.version` has only the edits of this process, and the branch gets a merged program too.

| Field of `ProgramEdit` | What it has |
| --- | --- |
| `version` | the program with the edits of this process. An edit comes on top of the one before, also when `change_program` refused that one; [its message](program-change.md#when-the-program-can-not-change) says what the next edit must do |
| `merged` | the program of the branch, when it also has edits of others, or 0 |
| `branch` | the branch, or `""` when no edit changed anything yet |
| `taken` | the definitions that others changed and that this version has for the first time |
| `modified` | the functions of the process that get other machine code when the program changes to this version. The list is empty when a struct has other fields, because the program [can not change](program-change.md#when-the-program-can-not-change) to such a version |

**When both changed the same definition, the edit is refused.** The message has both texts and the number of the program of the branch, as for `giulia set`. An edit with this number as `from` starts there:

```julia
edit_program("function get_step()\n    return 7\nend")                 # EditException: {"conflicts": [...], "program": 415}
edit = edit_program("function get_step()\n    return 7\nend"; from = 415)
edit.taken                                                           # ["get_step()", "use_step()"]
```

`from` says in which program the caller read the text. The new version then has the edits of the others too, and `taken` names them. A text of one of them that the caller read before is old now. Without this list, the caller can write
an old text over a new one, and an edit goes away without a word.

## The hook and a stop

`edit_program(text; hook)` calls `hook()` before the edit starts, and then about each 10 ms until the end, as [`run_code`](run-code.md) does. So a program can draw while the compiler works. The hook only draws and looks for a stop: `run_code`,
`edit_program` and `change_program` throw an exception in it. An exception of the hook stops the edit.

The call before the edit makes the hook ready for this edit. So each edit of a row calls the hook during its work, also just after the program changed. A hook
that throws an exception in this call stops the edit before it starts.

**A stopped edit leaves the store and the program as they were.** When the store has the edit already, the process takes it back: a branch that the edit made goes away, and another branch gets its program from before. When another
agent built on the edit in this moment, the branch keeps it, because the work of the other agent needs it. It then counts as an edit of others.

## When an edit is refused

An `EditException` has the reason as its `message`, which is the answer of `giulia set` in JSON. The store then has nothing of the edit.

| Reason | What the caller can do |
| --- | --- |
| the text has an error, or gives an error in a definition that had none before | change the text; an edit of the definition and its callers together can be good |
| the function that the file of the program starts with reaches a definition that had an error before: another agent left it, or only this edit calls the definition | repair the definition in the same edit |
| a conflict with an edit of another agent | make the edit again with `from` |
| the name of the branch, as above | give another name, or none |
| the branch has the setting `tests` or `git` | delete the setting, because a program can not run the tests of a branch and can not make its commits |
| the store has the program of another build, or has the program no more | build the program again |

`giulia set` takes an edit that gives an error in another definition, because an agent repairs a program in steps. `edit_program` refuses it, because the process must be able to change to each of its versions.

**An error of another agent** refuses an edit only when it comes into the version of this process, which needs `from`, and when the program reaches it. The message names the definition with its errors:

```julia
edit_program("function get_step()\n    return 7\nend"; from = 415)
# EditException: {"error": "main() reaches length(Pebble), which has an error; an edit that also repairs it is good",
#                 "errors": [{"slot": "length(Pebble)", "line": 1, "message": "there is no function or struct missing_name"}]}
```

- **An edit without `from` is good,** because the version of this process then has only its own edits.
- **An edit with `from` that also has a good text of the definition is good.** `edit_program` can not delete a definition, so only the other agent can take it away.
- **An error that the program does not reach refuses nothing,** as in `giulia build`. When an old value or a new code calls such a function, the call throws an exception with the error. The same is true for an object that is called, for a constructor and for a closure.
- **A method of a function of the language is almost always reached.** A call with an open value can select each method, so an error in a `length(::Pebble)` stops each function that asks for the length of an open value.

## How it works

`ask_program` opens a connection for each question, and calls the function that answers the command in the server ([ProgramQuestion.gl](../../../parser/ProgramQuestion.gl)). An edit has these steps:

1. `edit_program` opens a second connection to the store, because it writes. The connection of [the compiler in the process](run-code.md#how-it-works) only reads.
2. It opens the program of the version, makes the edit in memory, and checks it with the functions of the server ([ProgramEdit.gl](../../../parser/ProgramEdit.gl)).
3. In one transaction, it makes the branch if there is none, writes the version, and moves the branch. When another agent was faster, it starts this step again.
4. It compiles each function that has another machine code in the new version and that the process has. So the change to the version compiles nothing. The machine code stays in the process and does not go into the store.

- **The settings of the compiler are those of the server** that built the program, and not those of the process. The table [`compilers`](../server/store.md) has them.
- **A record of such an edit names the whole compiler.** A server knows [which functions of the compiler](../compiler/questions.md) made an answer, and a program does not. So the next version of Giulia computes these answers again.
- **The answers of the server hold in the program,** because both have the same compiler. So an edit computes what `giulia set` computes, and no answer only because the server made it. When a server of another
  version made the check of a program, the edit compares each answer again.
- **The process keeps the questions with a fault of its last edit.** An edit compares the errors of the new version with those of the program before. The store has one list of all questions whose answer had a fault
  at some time, and a large program can have tens of thousands of them. Most edits start from the version that the last edit made. So an edit asks only the questions that the process kept, and after its write also the
  questions that it wrote, because each other question has the answer of the program before. What the process keeps holds for one check of the store, which no write changes, and only until a `collect`. An edit that
  starts from another program, such as one with the work of another agent, reads the list of the store.

## The tests

| Test | What it checks |
| --- | --- |
| [ProgramEditTest.jl](../../../test/ProgramEditTest.jl) | the names, the conflicts, the refused edits, and the modified functions |
| [ProgramEditComparisonTest.jl](../../../test/ProgramEditComparisonTest.jl), [ProgramEditAgentsTest.jl](../../../test/ProgramEditAgentsTest.jl) | small rounds of the two parts of the comparison below |
| [QuestionChecks.gl](../../../test/QuestionChecks.gl) | the questions: each command that is refused, a question after an edit, no write into the store, a version with an error of another agent, and the two cases without a right check. [ProgramQuestionTest.jl](../../../test/ProgramQuestionTest.jl) runs them |
| [ReachedErrorChecks.gl](../../../test/ReachedErrorChecks.gl) | an error of another agent in the branch: the refused edit and the refused change, the repair from inside, and an error that the program does not reach. [ReachedErrorTest.jl](../../../test/ReachedErrorTest.jl) runs them |
| [ChangeChecks.gl](../../../test/ChangeChecks.gl) | the hook, a stop at each moment of an edit, and a stop after another agent built on the edit |
| `own-edits` of [run-comparisons.jl](../../../test/run-comparisons.jl) | 200 random edits give the definitions and the answers of the check that `giulia set` gives, and no edit goes away while other agents edit the same branch. After each edit, and after each refused one, the kept questions with a fault are those that the store gives for the program. Some edits come after a `collect`, and another agent makes and repairs errors |
