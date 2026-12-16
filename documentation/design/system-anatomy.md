# System anatomy

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [design-decisions.md](design-decisions.md)

This document says what Giulia is made of today and how an edit goes through it. It describes only what is on
the branch `main`.

The system has two parts. A Julia package holds the compiler, the store and the server. A small program in C,
`giulia`, sends the commands of an agent to the server, and it also runs the tests and the programs. An agent can
edit a program, test it, merge branches, and run a program that takes each edit.

## The processes

```
agent ── giulia set, test, … ──> socket ──> server (Julia) ── request ──> run process (C) ── fork ──> one test
                                              │     <── answers and marks ──┘
                                            store: store.sqlite and the code file

agent ── giulia run ──> a program that runs  <── each change of its branch ── server
```

| Process | What it does |
| --- | --- |
| server | One for each store. It holds the compiler, and it is the only process that opens the store. It answers one request at a time. |
| client | `giulia <command>`. It finds the socket beside its own file, so each store has its own command. |
| run process | `giulia run-tests`, which the server starts for each request that must run a test. It maps the code file and fills a program table. |
| copy | One for each test, made with `fork`. |
| program that runs | `giulia run <branch>`. The process of the command runs the program itself. The server sends it each change of the branch. |

The server starts with `julia --project=<giulia> -m Giulia <folder of the store>`. It builds `giulia` with the C
compiler of the machine and puts it into the folder of the store. A command that has the hash of the same sources
stays.

## The commands

| Command | What it does |
| --- | --- |
| `giulia branch <new branch> <branch>` | makes a branch from another one |
| `giulia set <branch>` | puts the definitions of the input into a branch |
| `giulia delete <branch> <slot>` | removes a definition |
| `giulia show <branch> [<slot>]` | prints the program as a text, or one definition with its result type and its callers |
| `giulia test <branch>` | gives the result of each test, and says what compiled and what ran |
| `giulia run <branch> [<milliseconds>]` | runs the program until the command ends, and prints each state and each edit that it takes |
| `giulia merge <from> <into> [<slot>...] [-]` | brings the edits of one branch into another one |

An answer is JSON, but a whole program and the help are text. The exit code is 0 when the request is good and each
test passes, 1 when something is wrong in the request or in the program, and 100 when there is no answer.

## The way of an edit

```
text ── Reader ──> definitions ── Store ──> a new program, and the branch moves
                                               │
                                            Checker ──> types, or errors
                                               │
                                          CompileInput ──> the key
                                               │  the store has no code with this key
                                            LlvmText ──> Llvm ──> CodeBlock ──> the code file
                                                                                    │
                                          TestResults ── no kept result ──> TestRun ──> the result
```

| File | What it does |
| --- | --- |
| [Definition.jl](../../src/Definition.jl) | the parts of a program: definitions, statements, expressions |
| [Reader.jl](../../src/Reader.jl) | makes definitions from a text, with the parser in `Base` of Julia, and rejects what is not in the language |
| [Checker.jl](../../src/Checker.jl) | finds the type of each expression and the result type of each function |
| [CompileInput.jl](../../src/CompileInput.jl) | the only input of the step that makes machine code, and its hash, the key |
| [LlvmText.jl](../../src/LlvmText.jl) | writes the LLVM text of a function |
| [Llvm.jl](../../src/Llvm.jl) | makes an object file from the text, with the LLVM library of Julia |
| [CodeBlock.jl](../../src/CodeBlock.jl) | takes the code and its constants out of the object file, as one block without an address |
| [Code.jl](../../src/Code.jl) | puts each block into the code file, one time for each key |
| [Database.jl](../../src/Database.jl) | a thin layer over the SQLite library |
| [Store.jl](../../src/Store.jl) | definitions, programs and branches |
| [Merge.jl](../../src/Merge.jl) | brings the edits of one branch into another one |
| [CheckedProgram.jl](../../src/CheckedProgram.jl) | the checks and the keys of a whole program, and how an edit keeps most of them |
| [TestRun.jl](../../src/TestRun.jl) | starts the run process and reads its answers |
| [TestResults.jl](../../src/TestResults.jl) | keeps the results of tests in the store |
| [ProgramRun.jl](../../src/ProgramRun.jl) | what a program that runs gets at its start and after an edit |
| [Server.jl](../../src/Server.jl) | the state of each branch in memory, and the socket |
| [Commands.jl](../../src/Commands.jl) | the answer to each command |
| [Json.jl](../../src/Json.jl) | writes an answer as JSON |
| [Main.c](../../runtime/Main.c) | the start of `giulia`, and small helpers |
| [Client.c](../../runtime/Client.c) | sends a command and prints the answer |
| [Program.c](../../runtime/Program.c) | maps the code file and holds the program table |
| [Call.c](../../runtime/Call.c) | calls a function on a stack of one size and with a time limit, and continues when the function breaks a limit |
| [TestRun.c](../../runtime/TestRun.c) | runs each test in a copy of the process |
| [ProgramRun.c](../../runtime/ProgramRun.c) | runs a program, and takes its edits between two steps |

## The new compiler

The folder [compiler/](../../compiler/) holds a second compiler for the same language. It is written in the language that
it will compile, so it uses only the parts of Julia that section 4 of
[its plan](../../plan/pending/the-compiler-compiles-itself.md) lists. The server does not use it yet.

It answers questions about one program. A question has a kind and a name, and its answer is a text:

```
ASK_SOURCE ──> ASK_TREE ──> ASK_LAYOUT ──┐
                   │                     ├──> ASK_FUNCTION <──> ASK_RESULT_TYPE
                   └─────────────────────┘         │
ASK_METHODS ───────────────────────────────────────┘
```

| Kind | Answer |
| --- | --- |
| `ASK_SOURCE`, `ASK_METHODS` | the text in a slot; the slots with a name. Both are inputs. |
| `ASK_TREE` | the definition in a slot, without comments and places |
| `ASK_LAYOUT` | the fields of a struct and its type in LLVM, or its errors |
| `ASK_FUNCTION` | the result type, the called slots and the text for LLVM of a function, or its errors |
| `ASK_RESULT_TYPE` | only the type that a function gives |
| `ASK_CALLER` | the text for LLVM of the code that calls a function of a signature from outside |
| `ASK_COMPILER_PART`, `ASK_COMPILER_PARTS` | the version of one function of the compiler, which is an input; the versions of a set of them |

Each answer has a record: the questions that it read, with their answers. `ask` writes it. After an edit,
`update_program!` marks what the edit can reach, and computes again only an answer whose record does not fit.

| File | What it does |
| --- | --- |
| [Text.jl](../../compiler/Text.jl), [TextTable.jl](../../compiler/TextTable.jl) | texts as bytes; a table that gives each text a number |
| [FixedNames.jl](../../compiler/FixedNames.jl), [JuliaNames.jl](../../compiler/JuliaNames.jl) | the names that the compiler knows; the names that Julia has already |
| [Token.jl](../../compiler/Token.jl), [Node.jl](../../compiler/Node.jl), [Parser.jl](../../compiler/Parser.jl) | a text to tokens; a tree and its text; tokens to trees |
| [Reader.jl](../../compiler/Reader.jl) | the rules of one definition alone, and the place of each comment |
| [Question.jl](../../compiler/Question.jl), [Field.jl](../../compiler/Field.jl) | the questions, the records, and the way of an edit; the parts of an answer |
| [Layout.jl](../../compiler/Layout.jl), [Checker.jl](../../compiler/Checker.jl), [LlvmText.jl](../../compiler/LlvmText.jl) | the answers about structs, types and code |

The folder [bridge/](../../bridge/) is a Julia package with the same name as the prototype. It puts the new compiler
below the store and the server of the prototype, so the same tests run with both compilers. In the language, each
function will mark its slot. Julia does not do this, so the package adds the marks when it loads the files.

## The language

A program has `struct` and `function` definitions. The types are `Int`, `Bool` and structs that can not
change. Section 3 of [the first plan](../../plan/pending/the-smallest-language-runs-the-whole-cycle.md) has the
full table.

An error belongs to one definition. A definition that needs one with an error is *blocked*: it has no error
of its own, and it can not run.

## The check after an edit

The server keeps the checked program of each branch. After an edit it visits each function of the new program, in
the order of the last check, callees first. A function keeps its check and its key when four things are true:

- its check is valid, and its text is the same;
- each name in its text means the same as before;
- each function that it calls has the same result type as before;
- no struct of these types changed.

Each other function is checked as in a new program.

## The store

The store is a folder with a SQLite database, the code file, the command `giulia` and the socket of the server. One
process at a time can open it.

| Table | What a row is |
| --- | --- |
| `slots` | the number of a slot, such as `wrap(Int)`. It is the same in each program and never changes. |
| `definitions` | the text of one version, under the hash of the text |
| `programs` | a program, with its parent, and with the second program of a merge |
| `changes` | what a program changes against its parent: a slot and its new definition, or none |
| `branches` | a name, and the program that it points to |
| `code` | a key, and the place, the size and the hash of its block in the code file |
| `test_runs` | the key of a test, and one set of slots that ran for it |
| `results` | one such set, a hash of the keys in these slots and of the run process, and the outcome |

When the store opens, it removes each block whose bytes do not have their hash. The compiler makes such a
block again.

## The machine code

Each function gets the address of the **program table** as a hidden first argument:

- The entry of slot `n` is the address of its function, at `table + 8n`.
- The mark of slot `n` is the byte at `table - n`. A function writes 1 there when it starts.
- A call loads the address from the entry of the slot.

A block starts at a multiple of 64 bytes in the code file. Other programs reach a function through a small
piece of code for its signature, which reads the arguments from memory and writes the result there.

## The run of a test

The run process makes a copy of itself for each test, and some copies run at the same time. A test has five
outcomes:

| Outcome | What happened |
| --- | --- |
| `passed`, `failed` | The test gave `true` or `false`. |
| `stack_full` | The program calls too deep. Each test has a stack of 8 MB. |
| `time_over` | The test used more than 1 s of processor time. |
| `crashed` | The test ended with a signal. A program of the language has no way to do this, so the fault is in the compiler or in the machine. |

The marks lie in memory that the copy shares with the run process, so they are known after each outcome.

The store keeps the outcomes `passed` and `failed`. A kept result holds in each program in which the slots that ran
have the same keys. The other outcomes can come from the machine, so these tests run each time.

## A program that runs

`make_state()` gives the first state, and each step gives the state to `advance` and gets the next one. A step starts
100 ms after the one before it, or after the pause that the agent gives; 0 is full speed. The process prints one line
of JSON for each of these events:

```
{"program": 2, "changed": ["advance(State)", "make_state()", "wrap(Int)"]}
{"step": 0, "state": {"position": 0, "speed": 2}}
{"step": 1, "state": {"position": 2, "speed": 2}}
{"program": 3, "changed": ["wrap(Int)"]}                     it took an edit; an empty list is an edit that it does not use
{"program": 4, "refused": "State, or a struct in it, changed; the program runs with the old one"}
{"step": 2, "fault": "stack_full"}                           it waits for an edit, and then it does step 2 again
```

After each request, the server compares the newest program of the branch with the one that each program that runs
has. When they differ, it compiles what `advance` reaches and sends the entries of the table that changed, with the
line to print. So the agent that edits does not wait for the programs. A program takes also an edit whose tests fail.
To give it only good code, let it follow a branch of its own, and merge into this branch after the tests pass.

A program refuses an edit when `advance` has an error, when it is missing or gives another type, or when a struct in
the state changed. It stops when the command ends, when the server stops, or with exit code 1 when `make_state`
breaks a limit.

The process maps a range of 64 GB of addresses for the code file, so it sees code that comes later. One program has
0.15 MB of memory of its own.

## The tests

`julia --project -e 'using Pkg; Pkg.test()'` runs them and prints the time of each file. Some kinds are special:

- **Comparison with Julia:** random programs and random changes must get the types and the results of stock
  Julia.
- **Comparison without kept answers:** after random edits and merges, the kept checks, keys and test results must be
  equal to new ones.
- **Programs that run:** after random edits, each state is the one that Julia computes from the state before it.
- **The table of costs:** the real commands give each row of section 5 of the first plan.
- **The new compiler:** `bridge/` runs all tests again with it, and then its own: the files use only the language, the
  reader agrees with the parser of Julia, and after random edits each answer and each record is equal to a new one.
- **The documents:** [DocumentationTest.jl](../../test/DocumentationTest.jl) checks the header and the links.

## Limits of today

- It runs on Linux with an x86-64 processor only.
- The server visits each function of a program after an edit: 6 ms for 10,000 functions.
- The server answers one request at a time, so a test that never ends holds each other agent for 1 s.
- One thread makes all machine code, and each request waits for it, also when it is for a program that runs.
- A program that runs shows its state only as text, and it has no input.
- Nothing is deleted from the store.
- The parser is an internal part of Julia, so a new version of Julia can change it.
