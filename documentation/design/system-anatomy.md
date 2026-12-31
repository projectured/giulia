# System anatomy

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [concepts.md](concepts.md), [architecture-decisions.md](architecture-decisions.md)

This document says what Giulia is made of today: its parts, its two servers, its processes, and the way of an edit through them. It describes
only what is on the branch `main`. Each part has documents of its own in [package/](../package/README.md), and this document links to them.

## The parts

![The four parts of Giulia, the store, and what each part uses](diagrams/parts.svg)

| Part | Folder | Language | What it is | Document |
| --- | --- | --- | --- | --- |
| the compiler | [compiler/](../../compiler/) | Giulia | a set of functions: a text to things, to answers, to the text for LLVM. It does no work with the outer world. | [compiler.md](../package/compiler/compiler.md) |
| the server in the language | [server/](../../server/) | Giulia | one program with the compiler: the store, the processes, the commands | [server.md](../package/server/server.md) |
| the program `giulia` | [runtime/](../../runtime/) | C | the client of an agent, the process of each run, and the process that loads the server in the language | [runtime.md](../package/runtime/runtime.md) |
| the Julia package | [src/](../../src/) | Julia | the first runner of the compiler, and a second server for the tests and the comparisons | [julia-package.md](../package/julia/julia-package.md) |

Eight more folders belong to the system:

| Folder | What it holds |
| --- | --- |
| [seed/](../../seed/) | the machine code of the server in the language, from which a clone starts without Julia ([seed.md](../package/server/seed.md)) |
| [library/](../../library/) | the library: a program of Giulia with functions of Julia, such as `startswith` and `clamp`, which each program can take ([library.md](../package/library/library.md)) |
| [parser/](../../parser/) | the parser of the compiler as a function that a program can take ([parser.md](../package/parser/parser.md)) |
| [tools/](../../tools/) | the tools of an agent: a program of Giulia that each instance runs with the program of its branch, so code can read and change the program ([agent-tools.md](agent-tools.md#code-that-changes-the-program)) |
| [test/](../../test/) | the tests, the random comparisons, the faults and the measures ([testing-guide.md](../guide/testing-guide.md)) |
| [comparison/](../../comparison/compare.jl) | the comparisons with stock Julia that use only the commands of `giulia` ([testing-guide.md](../guide/testing-guide.md#the-comparison-with-stock-julia-by-commands)) |
| [example/](../../example/) | the program of the quick start on [the front page](../../README.md#quick-start), [programs for the command line](../guide/setup-guide.md#a-program-for-the-command-line), and the two scripts that start a store and build an executable |
| [probe/](../../probe/) | small scripts that measured a claim of a plan before the work on it |
| [measure/](../../measure/) | the programs of the measure, which Giulia and stock Julia run from the same text ([the plan of the measures](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md#6-the-programs-of-the-measure)) |

The system uses four things from outside: LLVM makes the machine code, SQLite holds the database, git holds the history, and the C compiler of
the machine compiles `giulia`.

## The two servers

The project has two servers. Both call the same compiler, answer the same commands, and give the same answers
([GAR-SERVERS-AGREE](../rule/architecture-invariants.md#gar-servers-agree)). They differ in how they are built:

| | Server in Julia | Server in the language |
| --- | --- | --- |
| who uses it | the tests and the random comparisons | the agents, and the tests |
| start | `julia --threads=auto --project -m Giulia <folder>` | `giulia start <folder>` |
| a request | a task in the process of the server, with locks | a read in the holder of its branch; each other one in a process of its own, which is a copy of the server or of a holder |
| the compiler | machine code in the process of Julia | a part of the program of the server |
| the program of a branch between two requests | in the memory of the server | in the store, and in the memory of the holder of the branch |
| the answers of the compiler | in the memory of the server | in the store |
| the store | form 5, with 11 tables | 14 tables that somebody made, which only grow, and 16 that the system computed |
| a fault of the compiler in a request | ends the server | ends the process of the request. The agent gets the fault, and the store has the whole edit or nothing of it. |
| instances, `write-seed`, `build` | no | yes |

The server in the language is the one that agents use, and the one that stays. The server in Julia goes away when the tests run without Julia
([the plan](../../plan/pending/the-system-needs-no-julia.md)).

## The processes

![The processes of the server in the language and how they talk](diagrams/processes.svg)

| Process | What it does |
| --- | --- |
| server | One for each store. It is the only process that takes requests for the store, and it answers many at the same time. |
| client | `giulia <command>`. It finds the socket beside its own file, so each store has its own command. |
| request, holder, keeper | the processes of the server in the language ([server.md](../package/server/server.md#the-processes)) |
| run process | `giulia run-tests`, which a server starts for each request that must run a test. It maps the code file and fills a program table. |
| copy | one for each test, made with `fork` |
| program that runs | `giulia run <branch>`. The process of the command runs the program itself. The server sends it each change of the branch. |
| instance | `giulia run-instance`, with the variables of an agent, and its backup |
| executable | a file that `giulia build` writes: the small run process with one program behind its end. It runs without a server, a store, LLVM and SQLite. |

[communication-anatomy.md](communication-anatomy.md) says how each pair of processes talks: the sockets, the pipes, the files and the locks.

## The way of an edit

![The steps from the text of an edit to its answer](diagrams/edit-to-result.svg)

An agent sends `giulia set agent-a --from 7 < text`. These steps follow:

1. **The reader** makes a tree of each definition, or an error ([language.md](../package/compiler/language.md)).
2. **The binder** finds the thing that each name means, and writes its number. The result is an edit of program 7: new things, and new
   versions of parts ([program.md](../package/compiler/program.md)).
3. **When the branch has a newer program,** the compiler merges the edit into it. A conflict refuses the edit, and nothing changes. The store then
   gets program 7 with the edit too, and the answer gives its number for the next edit.
4. **The questions.** The compiler marks each answer that read something that the edit changed. It answers these questions again, from the
   edit upwards, and it stops at an answer that is equal to the old one ([questions.md](../package/compiler/questions.md#after-an-edit)).
5. **The store** gets the new program, and the branch moves to it. From here on, the edit is safe: a test without an end loses no edit.
6. **The keys.** Each function with another answer has another text for LLVM, and so another key
   ([machine-code.md](../package/compiler/machine-code.md)).
7. **The machine code.** LLVM makes a block for each key that the store does not have. The block goes into the code file.
8. **The tests.** A test has a kept result when the functions that ran for it have the same code as before. The other tests that the edit
   reaches run, each in a copy of a run process ([runtime.md](../package/runtime/runtime.md#the-run-of-a-test)).
9. **The answer** has the changes, the errors, and the results of the tests
   ([command-reference.md](../guide/command-reference.md#the-edits-by-text)).

A program that runs with this branch learns of the new program after step 5. The server compiles what its function `advance` reaches and sends
the new entries of its program table. The program takes them between two of its steps, so the agent that edits does not wait for it. An instance
takes the new program when the agent sends `update`.

The code of a request of an instance can make an edit too, with the tools of an agent. The server holds it in memory until the code ended well, and
then stores it from step 3 on, as one edit ([agent-tools.md](agent-tools.md#code-that-changes-the-program)).

## What is not in the system

Some things that a reader expects do not exist, by decision:

| Not there | In its place | Decision |
| --- | --- | --- |
| source files of a program | things in the store, and a text as a view of them | [2](architecture-decisions.md#2-the-program-is-in-a-database) |
| a build of a whole program, and a link step | a block for each function, and a table of calls | [3](architecture-decisions.md#3-a-call-goes-through-a-table) |
| global variables | the arguments of a function | [11](architecture-decisions.md#11-no-global-state-and-no-macros-for-now) |
| a history in the store | git | [33](architecture-decisions.md#33-the-store-keeps-no-history) |
| a debugger | the report of a fault | [8](architecture-decisions.md#8-the-fault-report-runs-the-test-again) |
| a formatter | the printer, which decides each space | [40](architecture-decisions.md#40-the-tree-alone-decides-how-the-code-looks) |

## Limits of today

- Giulia runs on Linux with an x86-64 processor only.
- The language is small ([language.md](../package/compiler/language.md#what-the-language-does-not-have)).
- The tests of Giulia need Julia. A machine that only runs the server and its programs does not.
- The server does not hold each limit of the measures, such as 100 ms for an edit when a caller of the edited function reaches all 10,000
  functions of the program. The last column of [record.tsv](../../measure/record.tsv) names each open row.
- Each part lists its own limits at the end of its document.
