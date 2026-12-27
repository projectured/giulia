# Where a piece of code goes

> **Kind:** rule · **For:** user, developer · **Status:** current · **Stands on:** [system-anatomy.md](../design/system-anatomy.md), [architecture-invariants.md](architecture-invariants.md)

This document says into which part a new piece of code goes, and what each part can use. [architecture-invariants.md](architecture-invariants.md)
says what the code must keep after it is in its place.

## The parts and what they can use

| Part | Language | It can use | It can not use |
| --- | --- | --- | --- |
| [compiler/](../../compiler/) | Giulia | the files of `compiler/` above it in [server/groups](../../server/groups) | a C function, a file, a socket, a database, LLVM, git |
| [server/](../../server/) | Giulia | `compiler/`, the files of `server/` above it, and C functions through `ccall` | a function of Julia |
| [library/](../../library/) | Giulia | the language, and C functions through `ccall`: pure ones, and those of the outside for the environment and for programs ([decision 247](../design/architecture-decisions.md#247-a-program-that-runs-has-a-task-of-the-library-which-waits-for-its-end)) | a function of `compiler/` or `server/`, a name of a special program |
| [runtime/](../../runtime/) | C | the C library of the system | the store, LLVM, SQLite, a name of a function of a program |
| [src/](../../src/) | Julia | `compiler/` as machine code, the libraries of the system | a second implementation of a rule of the compiler |
| [test/](../../test/) | Julia | each part, and stock Julia | |

A file of the language uses only the files above it in the list `server/groups`. Put a new file at the first place where each file that it
needs stands above it.

## Find the part of a new piece of code

Ask these questions in this order. The first answer "yes" gives the part.

1. **Does it say what a program means?** A rule of the language, a check, a type, the text for LLVM, the meaning of a name, a merge, a query, the
   text that an agent sees. It goes into `compiler/`. Both servers then give the same answer, because both call the same function.
2. **Does it run while a program runs?** The memory, a limit, a fault, a call of a function, the print of a value. It goes into `runtime/`.
3. **Does it work with the outer world for a command?** The store, a file, a process, a socket, LLVM, git. It goes into `server/`, and into
   `src/` too while the server in Julia answers this command.
4. **Is it a function that Julia has, and that programs call?** It goes into `library/` ([library.md](../package/library/library.md#add-or-change-a-function)).
5. **Is it only for a test?** It goes into a helper file of `test/`.

A rule that is in the compiler one time is correct in each place. A rule that a server repeats differs between the two servers after the next
change. So when a piece of work can be a function of the compiler, it is one.

## New data starts from the store

**The owner, 2026-12-19.** The design of new data of a program starts from the database: the data is a field of a thing, with a version. The
text form of the data comes last, because a text is only one view of the things. The plan
[a-method-says-what-it-requires-and-provides.md](../../plan/done/a-method-says-what-it-requires-and-provides.md) states the rule for the
conditions of a method.

For a new kind of data, answer these questions in this order:

1. Which thing has the data, and is it a new part of the thing or a part of its content?
2. What does a merge do when two branches change it?
3. Which questions of the compiler read it?
4. How does an agent see it and change it in a text?

## A new command

A command has one function that answers it in each server. The steps:

1. Put the work that says what the program means into `compiler/`.
2. Add the answer to [Command.gl](../../server/Command.gl), and to [Commands.jl](../../src/Commands.jl) while the server in Julia has the command.
3. Write the page of the command in [Help.txt](../../runtime/Help.txt), and add its line to the page of `giulia` there ([the help](../package/runtime/runtime.md#the-help)).
4. Decide whether the command goes to the holder of a branch or to a copy of the server ([server.md](../package/server/server.md#a-holder)).
5. Add the command to [command-reference.md](../guide/command-reference.md), and to the random comparison `servers`.

A command knows no project. It names a branch, a thing or a folder, and no file of a special program.

## A new answer of the compiler

1. Give the answer a kind `ASK_…` in [Question.gl](../../compiler/Question.gl), with a comment that says what it reads.
2. Read each input through a question ([GAR-READ-THROUGH-A-QUESTION](architecture-invariants.md#gar-read-through-a-question)).
3. Add the kind to the random comparison `questions`, so that each kept answer is compared with a new one.
4. Add the row to the table of [questions.md](../package/compiler/questions.md#the-kinds-of-questions).

## A new process

A piece of work gets a process of its own when a fault in it must not stop other work, or when its memory must go back as a whole at its end
([decision 77](../design/architecture-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store)). A process that keeps
state between requests needs a decision of its own: the project has three kinds today, and
[agent-tools.md](../design/agent-tools.md#three-kinds-of-processes-that-keep-state) compares them.
