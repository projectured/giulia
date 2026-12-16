# Giulia

A programming language, a compiler and an environment for programs that agents write and people
only read. The syntax is a subset of Julia. A program is a set of definitions in a database, not a
set of text files. An edit adds a new version of a definition, and the system compiles, tests and
updates only what the edit reaches.

The project is at its start. The language has structs, functions, `if`, `Int` and `Bool`, and nothing more. Many agents
can already edit, compile, test and merge a program at the same time, and run one that takes each edit while it runs:

```
julia --threads=auto --project -m Giulia store &   # the server; it puts the command `giulia` into the folder `store`

store/giulia branch agent-a main
store/giulia set agent-a < program.jl        # {"program": 2, "changes": [...], "errors": [], "blocked_count": 0}
store/giulia test agent-a                    # {"passed": 4, "problems": [], "blocked": [], "compiled": [...], "ran": [...]}
store/giulia merge agent-a main
store/giulia run main                        # a line for each state, and for each edit of `main` that it takes
store/giulia collect                         # deletes what no branch and no program that runs needs
```

It needs Linux on an x86-64 processor, Julia 1.14 and a C compiler with the name `cc`.

| Folder | What it holds |
| --- | --- |
| [documentation/](documentation/README.md) | why Giulia exists, what it must do, how it is built, and why not otherwise |
| [plan/pending/](plan/pending/) | the plans that are not complete; start with [the first prototype](plan/pending/the-smallest-language-runs-the-whole-cycle.md) |
| [plan/done/](plan/done/) | the plans that are complete |
| [src/](src/) | the compiler of today with the store and the server, a Julia package |
| [compiler/](compiler/) | the new compiler, written in the language itself |
| [bridge/](bridge/) | a Julia package that runs the new compiler with the store, the server and the tests |
| [runtime/](runtime/) | the command `giulia` in C, which is also the process that runs the code |
| [test/](test/) | the tests: `julia --project -e 'using Pkg; Pkg.test()'`, and with the new compiler `julia --project=bridge -e 'using Pkg; Pkg.test()'` |
| [probe/](probe/) | small scripts that checked a claim of a plan before the work on it |

## Licence

Giulia has the [MIT License](LICENSE).
