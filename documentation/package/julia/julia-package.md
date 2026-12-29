# The Julia package

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [system-anatomy.md](../../design/system-anatomy.md), [compiler.md](../compiler/compiler.md)

The folder [src/](../../../src/) holds a Julia package with the name `Giulia`. It is the first way to run the compiler, and it holds a server
that only the tests and the random comparisons use. Agents use [the server in the language](../server/server.md). This document says what the package
does and what each file is for. The package goes away when the tests run without Julia ([the plan](../../../plan/pending/the-system-needs-no-julia.md)).

## What the package does

| Work | How |
| --- | --- |
| It compiles the compiler one time. | When Julia builds the package, it runs the source of the compiler as Julia functions. This run compiles the compiler to machine code. |
| It is a server for the tests and the comparisons. | `julia --threads=auto --project=<giulia> -m Giulia <folder of the store>` |
| It builds the server in the language for the tests. | `julia --project --threads auto server/build.jl` writes `build/giulia` and `build/seed/` ([seed.md](../server/seed.md#the-seed-of-the-tests)) |
| It gives the tests the same program in stock Julia. | the helpers of the tests ([testing-guide.md](../../guide/testing-guide.md)) |

Without `--threads=auto`, the server uses one processor for the checks and the machine code. At its start it builds `giulia` with the C compiler of
the machine and puts it into the folder of the store. A command that has the hash of the same sources stays.

## The compiler as machine code

```
when Julia builds the package:   compiler/ ──> CompilerInJulia ──> CompilerCode ──> the machine code of the compiler
                                                                                             │
when the package runs:           the server ──> Reader, Questions, CheckedProgram ──> Compiler
```

Each function of the compiler marks its slot when it starts, as each function of a program. The compiler reads these marks as an array, and so
it knows which of its functions an answer used. The marks are in one place, so the compiler does the work of one task at a time.

The questions about a program have a region of memory, which grows with each edit. When the edits added a quarter of the size of the first check
and 256 MB, the questions start again in a new region. Each use of the questions holds the lock of the compiler and keeps no value of the old region
after the new start, so `restart!` gives its memory back to the system at once. The addresses of the old region stay taken, with no access, until
Julia holds no value of it: a value that a fault keeps stops the process when it reads, and it reads no value of another region. The compiler has no store here: [NoStore.gl](../../../compiler/NoStore.gl) keeps each thing and
each answer in this memory ([questions.md](../compiler/questions.md#a-program-with-a-store-and-without-one)).

The machine code of the compiler runs on each x86-64 processor. The code of a program is for the processor of this machine.

## The way of an edit

```
text ── Binder ──> contents with numbers ── Store ──> a new program, and the branch moves
                                               │
                                           Questions ──> types, or errors, and the text for LLVM
                                               │
                                        CheckedProgram ──> the key
                                               │  the store has no code with this key
                                              Code ──> Llvm ──> CodeBlock ──> the code file
                                                                                  │
                                          TestResults ── no kept result ──> TestRun ──> the result
```

The server keeps the checked program of each branch in memory. All branches share the questions of one compiler, which then have the program of
the last edit. The server gives them the things that differ, and the compiler answers again only what these can reach. It lists the questions
that got another answer, and the server visits only these slots. All other functions keep their check and their key
([decision 16](../../design/architecture-decisions.md#16-after-an-edit-the-server-visits-only-the-slots-with-another-answer)).

## Many agents

Each request has a task of its own
([decision 31](../../design/architecture-decisions.md#31-each-request-has-a-task-of-its-own-and-one-lock-guards-the-store)). The server has
three locks:

| Lock | A task holds it while it |
| --- | --- |
| the lock of the store | reads or writes the store, or the states of the branches. An edit of a program with 10,000 functions holds it for 0.3 ms. |
| the lock of the compiler | calls a function of the compiler, because the compiler does the work of one task at a time |
| the lock of the folders | writes the files of a program into a folder, for `save` |

A task does not hold the lock of the store during the three long works:

- **The check of a program** starts from the state of the branch before the edit.
- **The machine code** is made by one task for each processor. Such a task lets others work after each function, so a large compile does not
  hold a small one. When another request already makes a piece of code, a request waits for it.
- **The tests** run in processes of their own.

## What this server does not do

The server refuses `write-seed`, `build`, and the commands of the instances `start`, `evaluate`, `update`, `forget`, `stop` and `instances`. The
answer says that only the server in the language has them
([decision 84](../../design/architecture-decisions.md#84-only-the-server-in-the-language-writes-a-seed-or-an-executable)).
Its `compare` gives the lines of all changes and no other form, and its queries do not have the option `--reached-by`
([decision 225](../../design/architecture-decisions.md#225-a-comparison-of-two-branches-is-complete-in-the-form-that-fits)).

## The files

| File | What it does |
| --- | --- |
| [Giulia.jl](../../../src/Giulia.jl) | the module, and the order of its files |
| [ConditionChecks.jl](../../../src/ConditionChecks.jl) | the checks of the conditions of a method and of its declarations `no_outside_effect`, `same_result`, `reads_only`, `writes`, `ends`, `throws_nothing` and `throws`, for a text of the language that Julia runs: the source of the compiler, and a program in stock Julia. `makes_nothing` and `makes` have no check there, because stock Julia makes other values |
| [CompilerInJulia.jl](../../../src/CompilerInJulia.jl) | the source of the compiler as Julia functions, with the checks of their conditions, which run only to compile the compiler |
| [CompilerCode.jl](../../../src/CompilerCode.jl) | compiles the compiler, with Julia or with its own machine code. The result runs on each x86-64 processor. |
| [Compiler.jl](../../../src/Compiler.jl) | a Julia function for each function of the compiler, which calls the machine code |
| [CompilerMemory.jl](../../../src/CompilerMemory.jl) | the regions of memory of the compiler, and its structs, arrays and texts as Julia sees them |
| [CompilerMachine.c](../../../src/CompilerMachine.c) | calls the compiler, and gives a fault of it as an error; it includes Print.c, because the machine prints the value of a broken `provides` |
| [Runtime.jl](../../../src/Runtime.jl) | compiles the program in C of the folder `runtime/` |
| [ServerBuild.jl](../../../src/ServerBuild.jl) | builds the server in the language: the program `giulia`, and the folder `seed` with its machine code |
| [Definition.jl](../../../src/Definition.jl), [Reader.jl](../../../src/Reader.jl) | the head of a definition with its text; reads a text with the compiler, and rejects what is not in the language |
| [Program.jl](../../../src/Program.jl) | a set of things with their parts, the check of each definition, and what follows from the checks, such as the functions that can not run |
| [Edit.jl](../../../src/Edit.jl) | an edit of a checked program with the binder, and the names in what an agent reads |
| [Questions.jl](../../../src/Questions.jl) | the questions of the compiler about a program, and its answers as checks |
| [CheckedProgram.jl](../../../src/CheckedProgram.jl) | the checks and the keys of a whole program, and how an edit keeps most of them |
| [Library.jl](../../../src/Library.jl) | finds the LLVM and the SQLite library of the system |
| [Llvm.jl](../../../src/Llvm.jl) | makes an object file from a text for LLVM |
| [CodeBlock.gl](../../../server/CodeBlock.gl), [CallTable.gl](../../../server/CallTable.gl), [FrameSizes.gl](../../../server/FrameSizes.gl) | take the code and its constants out of the object file, as one block without an address, and put the sizes of its frames and the table of its calls behind it. Both servers use these three files, and `CompilerInJulia` has them. |
| [Code.jl](../../../src/Code.jl) | makes the code that the store does not have, on all processors, and puts each block into the code file, one time for each key |
| [Database.jl](../../../src/Database.jl) | a thin layer over the SQLite library |
| [Store.jl](../../../src/Store.jl) | contents, programs and branches |
| [Merge.jl](../../../src/Merge.jl) | finds the last common programs of two branches, and gives the merge the parts that differ |
| [TestRun.jl](../../../src/TestRun.jl) | starts the run process, reads its answers, and writes the reason of a fault with the names of now |
| [TestResults.jl](../../../src/TestResults.jl) | keeps the results of tests in the store |
| [ProgramRun.jl](../../../src/ProgramRun.jl) | what a program that runs gets at its start and after an edit |
| [Collect.jl](../../../src/Collect.jl) | deletes what nobody needs |
| [Save.jl](../../../src/Save.jl) | writes the files of a program into a folder of git |
| [Git.jl](../../../src/Git.jl), [Load.jl](../../../src/Load.jl) | reads commits and files with the command `git`; gives each commit its program |
| [Server.jl](../../../src/Server.jl) | the state of each branch in memory, and the socket |
| [AnswerList.jl](../../../src/AnswerList.jl) | the limit of an answer, and how its lists share the room |
| [Commands.jl](../../../src/Commands.jl), [Query.jl](../../../src/Query.jl) | the answer to each command; the answers of `uses`, `list` and `compare` |
| [Json.jl](../../../src/Json.jl) | writes an answer as JSON |
| [Explanation.jl](../../../src/Explanation.jl) | the command `giulia explain` |

## Limits of today

- A crash of the compiler ends the server, because the compiler runs in the process of the server.
- The compiler keeps each answer in memory, also those of old programs, until it starts again. An edit of one function adds 0.1 to 0.6 MB, and a
  new name 3 kB. The text of a whole program with 10,000 functions adds 100 MB the first time, and 3.5 MB each other time. `set --whole` with this
  text adds 70 MB. The first check of such a program uses 470 to 1,030 MB.
- The server copies the tables of a program after an edit, and looks at each check for errors: about 1 ms for 10,000 functions.
- `collect` holds the lock of the store until its end. With 15,000 functions in 18 branches, this takes 0.1 s, and 0.4 s after the first edit of
  a store.
