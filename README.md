# Giulia

A programming language, a compiler and an environment for programs that agents write and people
only read. The syntax is a subset of Julia. A program is a set of definitions in a database, not a
set of text files. An edit adds a new version of a definition, and the system compiles, tests and
updates only what the edit reaches. Each name is stored once, and each use points to the thing that it means, so
a new name compiles nothing.

The project is at its start. Many agents can already edit, compile, test and merge a program at the same time, and run one
that takes each edit while it runs. The language has structs, texts, arrays, loops, five types of numbers, and calls of C.
The compiler is written in this language, and it compiles itself:

```
julia --threads=auto --project -m Giulia store &   # the server; it puts the command `giulia` into the folder `store`

store/giulia branch agent-a main
store/giulia set agent-a --from 1 < program.gl   # {"program": 2, "changes": [...], "errors": [], ..., "tests": {"passed": 4, "problems": [], ...}}
store/giulia test agent-a                        # the results again, with the names of what compiled and of what ran
store/giulia rename agent-a --from 2 wrap turn   # compiles nothing and runs no test; 2 is the program that the agent read
store/giulia show agent-a turn                   # the definition with its result type, its callers and its errors
store/giulia show agent-a > all                  # the whole program as one text
store/giulia set agent-a --from 3 --whole < all  # makes the program equal to this text
store/giulia uses agent-a turn                   # each definition that uses it, with the lines
store/giulia list agent-a "a screen"             # each definition that contains a text, with the lines
store/giulia compare main agent-a                # each definition that differs, with the lines that changed
store/giulia explain agent-a test_wrap           # the first call that gives another result than before
store/giulia merge agent-a main                  # brings the edits of `agent-a` into `main`, with the results of the tests
store/giulia run main                            # a line for each state, and for each edit of `main` that it takes
store/giulia save main program                   # writes the program as files into a folder of a git repository
store/giulia load program theirs MERGE_HEAD      # lets the branch `theirs` have the program of a commit
store/giulia collect                             # deletes what no branch and no program that runs needs
```

An agent can edit a program that is not the newest one. Then the server merges the edit into the newest program, and each name keeps the meaning that it had
where the agent read it.

After an edit of one function, the results of its tests come in 4 ms, and in 8 to 30 ms in a program of 10,000 functions.
10,000 random edits gave the same results as a new compile and as stock Julia.

It needs Linux on an x86-64 processor, Julia 1.14, a C compiler with the name `cc`, SQLite 3, and LLVM with a version from 20 to 23. Ubuntu has the
two libraries in the packages `libsqlite3-0` and `libllvm22`.

The server that is written in the language does not need Julia. The agents do not use it yet. A clone starts it from the machine code in the folder `seed`:

```
sh runtime/compile.sh giulia
./giulia start store &   # the first start compiles the server of the clone, and then runs it; store/giulia is its command
```

This server also makes a file that runs a function of a program on a Linux system without Giulia, LLVM and SQLite:

```
store/giulia build main 'count_words(Vector{String})' count-words
./count-words notes.txt
```

| Folder | What it holds |
| --- | --- |
| [documentation/](documentation/README.md) | why Giulia exists, what it must do, how it is built, and why not otherwise; start with [the concepts](documentation/design/concepts.md) |
| [plan/pending/](plan/pending/) | the plans that are not complete; start with [the plan of the compiler](plan/pending/the-compiler-compiles-itself.md) |
| [plan/done/](plan/done/) | the plans that are complete, such as [the first prototype](plan/done/the-smallest-language-runs-the-whole-cycle.md), with its measures |
| [src/](src/) | the store and the server, a Julia package that compiles the compiler and calls it |
| [compiler/](compiler/) | the compiler, written in the language itself |
| [server/](server/) | the server that is written in the language |
| [seed/](seed/) | the machine code of this server, from which a clone starts |
| [runtime/](runtime/) | the command `giulia` in C, which is also the process that runs the code |
| [test/](test/) | the tests: `julia --project test/runtests.jl` |
| [probe/](probe/) | small scripts that checked a claim of a plan before the work on it |

## Licence

Giulia has the [MIT License](LICENSE).
