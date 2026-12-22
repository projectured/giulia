# An instance

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [agent-tools.md](../../design/agent-tools.md)

An instance is a run process that keeps the variables of an agent between its requests, as a REPL does. An agent makes a value one time and uses
it in many requests. This document says how the process works. [agent-tools.md](../../design/agent-tools.md#the-instances) says how an agent
uses it. Only the server in the language has instances.

## The parts

```
 agent ── giulia evaluate work '…' ──> server ──> a copy of the holder of the branch
                                                      │ 1. asks the instance for the types of its variables
                                                      │ 2. compiles the request as a function
                                                      │ 3. sends the request
                                                      ▼
                                       socket file instances/work ──> the instance (giulia run-instance)
                                                                          │ fork before the code runs
                                                                          ▼
                                                                      the backup, which waits on a pipe
```

| Part | File |
| --- | --- |
| the instance: its variables, its requests, its backup | [InstanceRun.c](../../../runtime/InstanceRun.c) |
| a request as a function: its reader, its check, its blocks in memory | [Request.gl](../../../compiler/Request.gl) |
| the commands `start`, `evaluate`, `update`, `forget`, `stop` and `instances` | [Instance.gl](../../../server/Instance.gl) |
| the answers to the questions of the code, and the edits of a request | [Tools.gl](../../../server/Tools.gl) |
| the tools of an agent, which the code calls | [Program.gl](../../../tools/Program.gl) |
| the print of a value as `repr` of Julia does, from the descriptions of the types in the program table and their names beside it | [Print.c](../../../runtime/Print.c), [Printable.h](../../../runtime/Printable.h) |

## A request is a function

The compiler makes a function from the text of a request
([decision 86](../../design/architecture-decisions.md#86-a-request-of-an-instance-is-a-function)). Its arguments are the variables that the text
reads. Its result is the value of the last expression, with each variable that the text gives a value. So the compiler checks a request as it
checks each other function, before the code runs, and a request with an error changes nothing.

The answer of the compiler names the slot of the type of the value, and the code of the request reaches this slot. The instance prints the
value from the description of the type in its table, and from the name of the type beside the table. The request gives the names of the types
that its code reaches, with the long numbers of the things. The server shows the answer with the names of now, so a rename needs no new names
in the instance. A value in a place of an open type has the number of its type before it, so the print reads its description there ([decision 114](../../design/architecture-decisions.md#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)).

The instance keeps the bytes of each variable with the text of its type. The copy of the holder first asks the instance for these types, and then
sends the request, on one connection. The instance takes one connection at a time. So no other request changes a variable between the question
and the request, and a second request waits for the first one.

A request holds no definition. A new function or struct goes into the branch with `set`, and `update` gives it to the instance.

## A request takes effect completely, or not at all

Before the code runs, the instance makes a copy of itself, the *backup*, which waits on a pipe
([decision 37](../../design/architecture-decisions.md#37-the-code-of-a-request-runs-in-the-instance-and-a-copy-is-the-backup)).

| What happens | What the instance does | What the backup does |
| --- | --- | --- |
| the code ends well | writes `d` into the pipe, waits for the end of the backup, and answers | ends |
| the code fails: an error, a limit, a full stack | writes `f` with the outcome, the time and the fault into the pipe, and ends | is the instance now, with the variables from before the request, and answers that the request failed |
| the instance dies | nothing | sees that the pipe closed, is the instance now, and answers that the instance crashed |
| the agent leaves during the code | nothing | sees that the connection closed, ends the instance, and is the instance now |

So each request gets one answer. A death after `d` loses the instance with no answer.

While the code of a request runs, the instance tells the system to write no report of a crash (`prctl` with `PR_SET_DUMPABLE`). The system
closes the pipe only after it wrote the report, and on many systems this takes seconds. In this time, other processes of the user can not read
the instance in `/proc`. Between two requests they can.

A backup that takes the place of the instance has no parent in the server, because its parent ended. The system gives it another parent. It keeps
the control socket of the instance, so it ends with the server as the instance does, also after a `kill -9` of the server.

`giulia start <branch> <name> --no-backup` makes an instance without the copy. It is for many short requests in a large instance, and for a C
library with threads of its own. After a failure, its variables can be changed in part, and the answer says so in the field `note`. A crash ends
such an instance with all its variables.

`giulia start <branch> <name> --safety <level>` makes an instance whose code has the checks of the conditions of this safety level
([decision 113](../../design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)). The instance keeps the level as a number of its start
message and of its state, so each `evaluate` and `update` compiles at this level, and `instances` shows it in the field `safety`.

## Where a request differs from the REPL of Julia

The comparison `instances` runs each request also in Julia, with the rules of the REPL, and compares the variables and the value. The first
three differences come from the rules of the language, and the last two from the bounds of an answer
([decision 124](../../design/architecture-decisions.md#124-the-answer-of-a-request-shows-at-most-10000-bytes-of-the-print-of-its-value)):

| Case | The REPL of Julia | An instance |
| --- | --- | --- |
| the last statement is a call that gives no value, as `push!(a, 1)` or a call of a function without `return` | shows the value of the call | gives no value |
| the request assigns a variable in a loop, and at its top level only in a branch of an `if` that did not run, before or after the loop | makes the variable of the loop local to the loop, because no global of the name exists when the loop starts, so the variable does not stay | keeps the variable, because the request is a function and the variable belongs to it, as in a function of Julia |
| the text of an error has bytes that start no UTF-8 character | keeps the bytes | writes U+FFFD for each such byte, because the answer is JSON |
| the print of the value has more than 10,000 bytes | shows the whole print, and on its screen only the start and the end of a long text | shows the first 5,000 bytes of the print, ` ⋯ n bytes ⋯ ` and the last 4,950 bytes, with whole UTF-8 characters |
| the print of the value does not end in the time of the request | prints until Ctrl-C | stops the request with `time_over`, and the request takes no effect |

The comparison prints at most 20 MB of a value in Julia, because Julia prints about 10 MB in a second and the instance about 240 MB. A longer print
is compared by its start, and the instance can stop it with `time_over`. The comparison counts such requests as `long_prints`.

The first difference changes no program: the checker refuses each use of a value of a call that gives no value. For a vector `a` of `Int`,
`b = push!(a, 1)` gives the error "push!(Vector{Int}, Int) gives no value". The second difference gives the agent one more variable, which
`forget` removes.

## The memory

The instance keeps its region of memory between its requests ([memory.md](memory.md)). A value lives while a variable reaches it:
before each run, the instance gives the bytes of all variables to the search for free memory, which reads them as it reads the words of the
stack. `forget` removes a variable, and the next search frees the pages that no other variable reaches.

## An update

`giulia update <name>` gives the instance the newest program of its branch. It changes no value:

1. The copy of the holder asks the instance for its program and for the types of its variables. When the branch has no newer program, the
   answer has an empty list `changed`.
2. It compares the structs of both programs. When the type of a variable is or holds a struct that changed, the update is refused. A place of
   an open type holds each struct below its type: the members of a union, or each struct below an abstract type or `Any`. The list
   `old_values` of the answer names each variable, the way to the struct, such as `table.rows[...]`, and the struct. A variable that can hold a
   closure also refuses the update, because a closure has only its number in the text of its method, and an edit can move this number. A place
   can hold a closure when its type is that of a closure, `Function` or `Any`, and the program has a closure.
3. The instance runs a search, so no value of a changed struct stays that no variable holds.
4. The instance refuses the update while C keeps the address of one of its values.
5. Else the instance takes the number of the new program, and the next request uses the new code.

After a `set`, each answer of `evaluate` has the field `newer`, with the newest program of the branch and the functions that it changed.

## Code that reads and changes the program

An instance runs a merge of the program of its branch with the program of the tools, and its variable `program` names its branch
([agent-tools.md](../../design/agent-tools.md#code-that-changes-the-program)). A tool sends a *question*, the words of a command such as
`uses main sum_column --all`, on the connection of the request:

```
 code ── find_callers(program, "sum_column") ── ccall giulia_send_question ──> the copy of the holder
                                                                                   │ a read: a fork of the copy answers
                                                                                   │ an edit: the copy makes it in its memory
 code <── the JSON of the answer ── ccall giulia_read_answer <────────────────────┘
```

A question is `-2` in the place of the outcome, with the text. Its answer is `1` when the command was good or `0`, then `1` when the request has an
edit now or `0`, then the text. A command that the server refuses is an error of the code.

The edits of a request take effect only after its code ended well. So the end of a request with an edit has one more step, the *word* of the copy
of the holder:

| What happens | What the instance does | What the backup does |
| --- | --- | --- |
| the code ends well | writes `w` into the pipe, answers, and waits for the word | waits for `d` or `f` |
| the copy stored the edit, and says `KEEP` | writes `d` into the pipe, waits for the end of the backup, and answers `1` | ends |
| the edit is refused, and the copy says `DROP` | writes `f` with the reason `the edit of the request did not take effect`, and ends | is the instance now, with the variables from before the request, and answers that the request failed |
| the copy of the holder dies before its word | ends | sees that the connection closed, and ends |
| the instance dies after `w` | nothing | sees that the pipe closed, and ends |

From `w` on, the edit can be stored. Nobody knows then whether it took effect, so a death before the word ends the instance with its backup.
An instance with `--no-backup` answers `0` to `DROP`, and keeps the variables that the request changed.

## The bounds

| Bound | Value |
| --- | --- |
| the name of an instance | 1 to 64 letters, digits, `-` and `_` |
| the memory | one region with at most 4 GB |
| the processor time of a request, with the print of its value | 10 s, or 1 to 3600 s with `evaluate --time` |
| the value in an answer | the whole print up to 10,000 bytes; else its first 5,000 bytes, ` ⋯ n bytes ⋯ ` and its last 4,950 bytes. The server cuts the print after it shows the names of now |
| the print that the instance sends | its first and its last 55,022 bytes, with the long numbers of things, and how often it wrote each name of a type |
| requests that wait for one instance | 8 connections |
| the life | until `stop`, until the branch is deleted, until the server stops, or one hour after the last request (`GIULIA_INSTANCE_PAUSE`) |
| the answer of `instances` | waits 200 ms for each instance; one that runs a request shows `"busy": true` |

The store keeps nothing of an instance. Its socket file is `instances/<name>` in the folder of the store, and the server deletes these files when
it starts.

## The tests

| Test | What it checks |
| --- | --- |
| [RequestTest.jl](../../../test/RequestTest.jl) | a request as a function: the variables that it reads and gives, and its errors |
| [InstanceTest.jl](../../../test/InstanceTest.jl) | the run process alone: the variables, the backup at each of its 18 points, the searches, the update, the questions and the word |
| [InstanceCommandTest.jl](../../../test/InstanceCommandTest.jl) | the commands through the server in the language |
| [InstanceComparisonTest.jl](../../../test/InstanceComparisonTest.jl) | a small round of the comparison `instances`: random requests with edits, crashes and kills, against the REPL of Julia |

A build of `giulia` with `-DTEST_POINTS` stops the instance at the points that the variable `GIULIA_TEST_POINTS` names, as a kill from outside does.

## Limits of today

- The code of a request can send only the commands that read or change the program of a branch, and it changes only the branch of its instance.
- After `collect` wrote a new code file, an instance takes no new code. The answer says so, and the agent starts a new instance.
- An update looks at the types of the structs, and not at the real values
  ([decision 51](../../design/architecture-decisions.md#51-an-update-looks-at-the-real-values) is planned).
- An instance has one thread and no background tasks
  ([decision 60](../../design/architecture-decisions.md#60-an-instance-keeps-its-background-tasks) is planned).
- When the copy of the holder dies after its word `KEEP`, the edit is in the branch, but the answer of the request is lost. The agent gets "a
  fault in the server: the process of the request ended with …". The number of the program in `show` tells whether the edit took effect.
