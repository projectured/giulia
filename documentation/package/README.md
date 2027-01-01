# The parts

> **Kind:** reference · **For:** user, developer · **Status:** current · **Stands on:** [system-anatomy.md](../design/system-anatomy.md)

Giulia has four parts, a library and a parser for programs, and each of them has a folder of documents here. A document of a part says how the part works, how it fits with the others,
and why it is built so. Read the document of a part before you change the part.

| Part | Source | What it is |
| --- | --- | --- |
| [compiler/](compiler/compiler.md) | [compiler/](../../compiler/) | the compiler, written in its own language |
| [runtime/](runtime/runtime.md) | [runtime/](../../runtime/) | the program `giulia` in C: the client, and the process of each run |
| [server/](server/server.md) | [server/](../../server/) | the server in the language, with its store |
| [library/](library/library.md) | [library/](../../library/) | a program of the language with functions of Julia, which each program can take |
| [parser/](parser/parser.md) | [parser/](../../parser/) | the parser of the compiler as a function that a program can take |
| [julia/](julia/julia-package.md) | [src/](../../src/) | the Julia package: the first runner of the compiler, and a second server for the tests and the comparisons |

## The documents

| Document | Read it to learn |
| --- | --- |
| [compiler/compiler.md](compiler/compiler.md) | what the compiler takes and gives, its steps from a text to machine code, and what each file does |
| [compiler/language.md](compiler/language.md) | each construct that the compiler accepts today, and what the language does not have |
| [compiler/program.md](compiler/program.md) | things, names, places and small numbers; the edits; a merge |
| [compiler/questions.md](compiler/questions.md) | the questions, the records, and what the compiler computes again after an edit |
| [compiler/machine-code.md](compiler/machine-code.md) | the program table, the layout of a value, the machine of a process, and the key of a block |
| [runtime/runtime.md](runtime/runtime.md) | the forms of the program `giulia`, the run of a test, and a program that runs |
| [runtime/memory.md](runtime/memory.md) | the pages of a run, and the search for free memory |
| [runtime/tasks.md](runtime/tasks.md) | the line of the tasks, the switch, the stacks, and what keeps a task alive |
| [runtime/fault-report.md](runtime/fault-report.md) | how `explain` finds the first call that gives something else |
| [runtime/profile.md](runtime/profile.md) | how `giulia profile` finds the functions that need the time |
| [runtime/instance.md](runtime/instance.md) | a process that keeps the variables of an agent, and its backup |
| [runtime/executable.md](runtime/executable.md) | the file that `giulia build` writes, and how its run starts and ends |
| [server/server.md](server/server.md) | the processes of the server in the language, the holders, and the way of a request |
| [server/store.md](server/store.md) | the folder of a store, the tables of both forms, and what `collect` deletes |
| [server/git.md](server/git.md) | the files of a program in git, and the way back |
| [server/seed.md](server/seed.md) | the code that starts a clone, and how a new seed is made |
| [library/library.md](library/library.md) | the functions of the library, how a program takes them, and how to add one |
| [parser/parser.md](parser/parser.md) | `parse_code`, `parse_written_code`, `convert_julia_code`, the type `Code`, and how a program gets them |
| [parser/run-code.md](parser/run-code.md) | `run_code`: a program runs new code in its own process, with its values |
| [parser/program-edit.md](parser/program-edit.md) | `ask_program` and `edit_program`: a program reads its definitions and writes a new version of itself into its store |
| [parser/program-change.md](parser/program-change.md) | `change_program`: a program that runs changes to another version of itself |
| [parser/program-build.md](parser/program-build.md) | `build_program`: a program writes the executable of its next version, also into its own file |
| [julia/julia-package.md](julia/julia-package.md) | the compiler as machine code in Julia, the tasks and the locks of the server in Julia |

## What depends on what

```
 server/  ──────────────>  compiler/  <──────────────  src/ (Julia)
    │                          │                          │
    │   both servers call the compiler, and give it a store or none
    ▼                          ▼                          ▼
 runtime/   the machine code of each program, of the compiler and of the server in the language runs in this program
```

- `compiler/` uses no other part. It is a set of functions of the language.
- `server/` uses `compiler/`, and the libraries of the system through `ccall`.
- `src/` uses `compiler/` and builds `runtime/` and `server/`.
- `library/` uses only the language and C functions. No part uses it.
- `parser/` uses the files of `compiler/` that read a text. No part uses it.
- `runtime/` uses no other part. It loads machine code, and it knows the layout of a value and the machine that
  [machine-code.md](compiler/machine-code.md) describes.

[architecture-rules.md](../rule/architecture-rules.md) has the rules for these borders.
