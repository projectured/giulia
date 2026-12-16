# Giulia

A programming language, a compiler and an environment for programs that agents write and people
only read. The syntax is a subset of Julia. A program is a set of definitions in a database, not a
set of text files. An edit adds a new version of a definition, and the system compiles, tests and
updates only what the edit reaches.

The project is at its start: the compiler makes machine code for a program in the store, and a small
process runs the tests of the program. There is no server and no command yet.

| Folder | What it holds |
| --- | --- |
| [documentation/](documentation/README.md) | why Giulia exists, what it must do, how it is built, and why not otherwise |
| [plan/pending/](plan/pending/) | the plans that are not complete; start with [the first prototype](plan/pending/the-smallest-language-runs-the-whole-cycle.md) |
| [plan/done/](plan/done/) | the plans that are complete |
| [src/](src/) | the compiler, a Julia package |
| [runtime/](runtime/) | the process that runs the code, in C; the compiler builds it with `cc` |
| [test/](test/) | the tests of both: `julia --project -e 'using Pkg; Pkg.test()'` |
| [probe/](probe/) | small scripts that checked a claim of a plan before the work on it |

## Licence

Giulia has the [MIT License](LICENSE).
