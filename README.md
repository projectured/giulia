# Giulia

[![tests](https://github.com/projectured/giulia/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/projectured/giulia/actions/workflows/tests.yml)

A programming language, a compiler and an environment for programs that agents write and people
only read. The syntax is a subset of Julia. A program is a set of definitions in a database, not a
set of text files. An edit adds a new version of a definition, and the system compiles, tests and
updates only what the edit reaches. Each name is stored once, and each use points to the thing that it means, so
a new name compiles nothing.

The project is at its start. Many agents can already edit, compile, test and merge a program at the same time, and run one
that takes each edit while it runs. The language has structs, texts, arrays, loops, whole numbers, floats, characters, symbols, abstract types, keyword arguments and
calls of C, and [the features](#features) list the rest with their state. The compiler is written in this language, and it compiles itself:

```
sh runtime/compile.sh giulia                     # compiles the program `giulia`
./giulia start store &                           # the server; it puts its command `giulia` into the folder `store`

store/giulia branch agent-a main
store/giulia set agent-a --from 1 < program.gl   # {"program": 4, "changes": [...], "errors": [], ..., "tests": {"passed": 4, "problems": [], ...}}
store/giulia test agent-a                        # the results again, with the names of what compiled and of what ran
store/giulia rename agent-a --from 4 wrap turn   # compiles nothing and runs no test; 4 is the program that the agent read
store/giulia show agent-a turn                   # the definition with its result type, its callers and its errors
store/giulia show agent-a > all                  # the whole program as one text
store/giulia set agent-a --from 5 --whole < all  # makes the program equal to this text
store/giulia uses agent-a turn                   # each definition that uses it, with the lines
store/giulia list agent-a "return State"         # each definition that contains a text, with the lines
store/giulia compare main agent-a                # each definition that differs, with the lines that changed
store/giulia explain agent-a test_wrap           # the first call that gives another result than before
store/giulia merge agent-a main                  # brings the edits of `agent-a` into `main`, with the results of the tests
store/giulia run main                            # a line for each state, and for each edit of `main` that it takes
store/giulia save main program                   # writes the program as files into a folder of a git repository
store/giulia load program theirs MERGE_HEAD      # lets the branch `theirs` have the program of a commit
store/giulia collect                             # deletes what no branch and no program that runs needs
```

The first start of a clone compiles the server from its source, with the machine code in the folder `seed`. This takes some seconds, and each later start
0.1 s. The programs 2 and 3 of a new store are the server and the tools of an agent, so the first edit makes the program 4.

An agent can edit a program that is not the newest one. Then the server merges the edit into the newest program, and each name keeps the meaning that it had
where the agent read it.

After an edit of one function, the results of its tests come in 13 ms in a program of 8 functions, and in 77 to 91 ms in a program of 10,000 functions. They
take 305 ms when a caller of the edited function reaches all 10,000. Each time is the median of 100 edits on 6 processors, on a machine with a load of 19.
10,000 random edits gave the same results as a new compile and as stock Julia.

It needs Linux on an x86-64 processor, a C compiler with the name `cc`, SQLite 3, and LLVM with a version from 20 to 23. Ubuntu has the
two libraries in the packages `libsqlite3-0` and `libllvm22`. Only the tests of Giulia need Julia 1.14.

The server also makes a file that runs a function of a program on a Linux system without Giulia, LLVM and SQLite:

```
store/giulia build main 'count_words(Vector{String})' count-words
./count-words notes.txt
```

## Features

Each row says what a user of Giulia gets, and its state on 2026-12-22. The plans hold the steps, the measures and the reasons.
[The state of the plans](documentation/requirement/delivery-roadmap.md) says how far each plan is,
[the map of the plans](documentation/requirement/plan-map.md) shows in pictures which step needs which other one, and
[the roadmap](plan/pending/the-roadmap.md) has the stages that come next.

| Mark | State |
| --- | --- |
| ✅ | done, on `main` |
| 🔶 | in work: a part is on `main`, or the work is on a branch |
| ⬜ | planned: an approved plan holds it |
| ➖ | a plan names it as a later stage, and no plan of its own exists yet |

### The work of an agent

| | Feature | Plan |
| --- | --- | --- |
| ✅ | Many agents edit, compile, test and merge one program at the same time, each on a branch of its own | [the whole cycle](plan/done/the-smallest-language-runs-the-whole-cycle.md) |
| ✅ | An edit compiles and tests only what it reaches, and a kept result equals a new one | [the whole cycle](plan/done/the-smallest-language-runs-the-whole-cycle.md) |
| ✅ | `giulia test main --again` runs a test although it has a kept result, and names each kept result that was wrong | [the test results](plan/pending/the-test-results-go-with-a-version.md), step 2 |
| ✅ | A test result holds on each kind of processor. A test runs again on another kind only when it gives a float to a C function or takes one from it | [the test results](plan/pending/the-test-results-go-with-a-version.md), step 3 |
| ⬜ | One program gives the same errors and warnings in each store. When a function can not run for more than one reason, the answer names all of them | [the compiler names all](plan/pending/the-compiler-names-all-and-never-picks-one.md) |
| ✅ | A program is a database of definitions. Each name is stored one time, so a new name compiles nothing | [the bound database](plan/done/the-program-is-a-bound-database.md) |
| ✅ | An edit of an older program merges into the newest one, and each name keeps the meaning that the agent read | [the bound database](plan/done/the-program-is-a-bound-database.md) |
| ✅ | `save` and `load`: a program goes into git as text, and comes back as the same definitions | [the bound database](plan/done/the-program-is-a-bound-database.md) |
| ✅ | A person reads the newest program and its history in git: the store commits each move of a branch to the git branch that it declares, with the reason. `giulia branches` lists the branches | [the common program](plan/pending/a-team-has-a-common-program.md), step 2 |
| ⬜ | A branch declares what the tests must show before an edit or a merge moves it: nothing gets worse, or all tests pass | [the common program](plan/pending/a-team-has-a-common-program.md), step 3 |
| ✅ | The queries `show`, `uses`, `list` and `compare`, and edits by text with the results of the tests in the answer | [the tools of an agent](plan/done/the-tools-of-an-agent-are-functions.md), steps 2 and 3 |
| ✅ | `giulia run` and instances: a program stays open, an agent evaluates code in it, and it takes the edits of its branch. A changed struct with old values in memory still needs a new start | [the tools of an agent](plan/done/the-tools-of-an-agent-are-functions.md), steps 4 and 5 |
| ✅ | Code of an agent reads and changes the program, with the same functions as the commands | [the tools of an agent](plan/done/the-tools-of-an-agent-are-functions.md), step 6 |
| ✅ | The proof, the measures and the comparison of the tools with text files. In a large program, agents need 42 % of the time and read 21 % more | [the tools of an agent](plan/done/the-tools-of-an-agent-are-functions.md), step 7 |
| ✅ | `giulia explain` names the first call that gives another result than in the last program where the test passed | [the compiler](plan/pending/the-compiler-compiles-itself.md), step 5 |
| 🔶 | `giulia profile` says which methods need the time of a function, and through which calls. Open: the memory, an executable, the server, and the expression inside of a method | [the profile](plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md), step 2 |
| ✅ | The store keeps the version of each C library that a program uses | [the libraries](plan/done/the-store-keeps-the-version-of-each-library.md) |

### The language

| | Feature | Plan |
| --- | --- | --- |
| ✅ | The syntax is a subset of Julia, and a file of the language ends in `.gl` | [no Julia](plan/pending/the-system-needs-no-julia.md), step 1 |
| ✅ | Structs, texts, arrays, loops, `Bool`, whole numbers of 8 to 64 bits, and calls of C | [the compiler](plan/pending/the-compiler-compiles-itself.md), step 3; [the values](plan/pending/the-language-gets-the-values-of-julia.md), step 2 |
| ✅ | Floats with the bits of Julia, characters and symbols | [the values](plan/pending/the-language-gets-the-values-of-julia.md), step 2 |
| ✅ | Default values of arguments, and keyword arguments. A new default value or a new keyword compiles no caller | [the values](plan/pending/the-language-gets-the-values-of-julia.md), step 3 |
| ✅ | Tuples with a known number of parts: `(3, 4)`, `pair[1]`, `a, b = get_pair()` and `for (a, b) in pairs`. A tuple whose types the code knows makes no value in memory | [the values](plan/pending/the-language-gets-the-values-of-julia.md), step 2, part 6.1 |
| ✅ | Named tuples: `(width = 3, height = 4)`, `(; width, height)`, `size.width`, `@NamedTuple{width::Int}`, and `options.width` where only the run knows the names | [the values](plan/pending/the-language-gets-the-values-of-julia.md), step 2, part 6.3 |
| ⬜ | Tuples of each length, `f(items...)` and `f(text; options...)`. They wait for the type parameters | [the values](plan/pending/the-language-gets-the-values-of-julia.md), steps 2 and 3 |
| ✅ | Abstract types, `Any`, unions, `nothing`, `isa`, `===` and `typeof` | [the selection of a method](plan/pending/a-call-selects-its-method-when-the-program-runs.md), step 2 |
| ✅ | A call with values of open types selects its method when the program runs. A method has one machine code for all types | [the selection of a method](plan/pending/a-call-selects-its-method-when-the-program-runs.md), step 2 |
| ✅ | A call with keywords selects its method when the program runs, and `invoke` calls the method that the written types select, both as in Julia | [the operations](plan/pending/an-operation-is-a-call-of-a-function.md), step 3 |
| ✅ | Methods of a type and `new`, also inside the struct, `hasmethod`, and a warning for two methods without a winner | [the selection of a method](plan/pending/a-call-selects-its-method-when-the-program-runs.md), step 2 |
| ✅ | An instance with values of open types | [the selection of a method](plan/pending/a-call-selects-its-method-when-the-program-runs.md), step 2 |
| ✅ | The report of a fault with values of open types | [the selection of a method](plan/pending/a-call-selects-its-method-when-the-program-runs.md), step 2 |
| ✅ | Closures, variables that closures share, local functions, functions as values, the call of a value, and `value::Type` | [the selection of a method](plan/pending/a-call-selects-its-method-when-the-program-runs.md), step 3, parts 1 to 3 |
| ✅ | A closure in a request of an instance, and an update of an instance whose variables hold closures | [the selection of a method](plan/pending/a-call-selects-its-method-when-the-program-runs.md), step 3, part 4 |
| 🔶 | Type parameters. Done: `struct Box{T}`, `Box{Int}`, `where {T<:Item}` and methods of `Box{T}`, with a code for the exact types of each call. Open: one general code for each method, and the command `codes` | [the selection of a method](plan/pending/a-call-selects-its-method-when-the-program-runs.md), steps 4 and 5 |
| ✅ | A field that is found by its name when the program runs, with the `FieldError` of Julia. A new name of a field compiles nothing and repeats the tests that found the field | [fields by name](plan/pending/a-field-is-found-by-its-name.md), step 2 |
| ⬜ | The name of a field as a value: `getfield`, `hasfield`, `fieldnames` and an own `getproperty`. `rename` lists each use that can mean the field | [fields by name](plan/pending/a-field-is-found-by-its-name.md) |
| ✅ | Brackets and operations of a struct, such as `c[]` and an own `==` | [the operations](plan/pending/an-operation-is-a-call-of-a-function.md), step 2 |
| ✅ | Two kinds of numbers in one operation, such as `1.5 + 1`, and a place that changes a number into its type, such as `Float64[1, 2]`, with the bits of Julia | [the operations](plan/pending/an-operation-is-a-call-of-a-function.md), step 4 |
| ⬜ | Operations with values of open types, and questions about types, such as `nameof` and `subtypes` | [the operations](plan/pending/an-operation-is-a-call-of-a-function.md) |
| 🔶 | `"$name: $(count + 1)"`, `string`, `print`, `println`, `parse` and `tryparse` for numbers, texts, characters and symbols. A test that writes to the standard output does not break the answer | [the print of plain values](plan/pending/a-program-prints-values-and-reads-numbers.md) |
| ⬜ | Texts, lists from a rule, regular expressions, and the print of each value as in Julia | [the values](plan/pending/the-language-gets-the-values-of-julia.md), step 4 |
| ⬜ | A library of our own code, small enough for an agent to read, with a test against stock Julia for each function | [the values](plan/pending/the-language-gets-the-values-of-julia.md), step 5 |
| ✅ | `try`, `catch`, `finally`, `throw` and `rethrow()`, and `error` as a throw of an `ErrorException` | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 3, part 1 |
| ✅ | An exception for each fault of the language, such as a `BoundsError`, and a `ConditionError` for a broken `requires` or `provides` | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 3, part 2 |
| ✅ | A `StackOverflowError` for a full stack, and the program goes on at its `catch` | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 3, part 3 |
| ✅ | The list of the calls that waited at a throw, each with its method and its expression, in the answers of `test`, `explain` and `evaluate`, and `catch_backtrace()` | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 3, part 4 |
| ⬜ | The report of a fault with exceptions | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 3, parts 5 and 6 |
| ✅ | `@noinline`, for a function whose code no caller copies | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 4, part 1 |
| ✅ | Scoped values: `const DEPTH = ScopedValue(0)`, `DEPTH[]` and `with(DEPTH => 1) do` … `end` | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 4, part 2 |
| ⬜ | Dictionaries and sets | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 4, parts 3 to 5 |
| ⬜ | Macros, as a program of their own. An edit of a macro repeats only the work that used it | [the macros](plan/pending/the-macros-are-a-program-of-their-own.md) |
| 🔶 | A program opens a window with the C library SDL2 and draws, and a test shows it without a screen. It uses the forms of Julia for an address, which are `Ptr{T}` and `C_NULL`, and the names of the types of C, such as `Cint`. `unsafe_load`, `unsafe_store!` and `unsafe_string` use the memory of C. Open: `Ref` | [the window](plan/pending/a-program-opens-a-window.md) |

### Conditions and facts of a method

| | Feature | Plan |
| --- | --- | --- |
| ✅ | `requires` and `provides`. A broken condition ends the run, and names the condition and the side that broke it. A condition only reads | [the conditions](plan/done/a-method-says-what-it-requires-and-provides.md), steps 1 to 4 |
| ✅ | Three levels of checks, which the text of a condition or the option `--safety` sets | [the conditions](plan/done/a-method-says-what-it-requires-and-provides.md), step 5 |
| ✅ | The proof of the conditions in 10,000 random edits, their measures, and the conditions of the compiler in its own source | [the conditions](plan/done/a-method-says-what-it-requires-and-provides.md), step 6 |
| 🔶 | The summary of each method holds facts that the compiler computes or an agent declares: it terminates, what it writes, its faults, the same result each time, no effect outside the program, no allocation, bounds, no shared state, a fresh result, and the invariants of a struct. Three facts are done: what a method writes, that it has no effect outside of the program, and that it ends | [the facts](plan/pending/the-summary-of-a-method-holds-its-facts.md), steps 1 to 4 of 12 |
| 🔶 | Named sets of restrictions, such as `Algorithm`. A function, or one method of it, keeps a set, and each edit that leaves the set is an error. A function that comes in as an argument must keep it too. Done: a method keeps a set. Open: the set of a function, and an argument that is a function | [the restrictions](plan/pending/a-function-keeps-a-set-of-restrictions.md) |
| ➖ | Conditions that make the code faster, conditions that limit the reach of an edit, and proved conditions | [the conditions](plan/done/a-method-says-what-it-requires-and-provides.md), stages 2 to 4 |

### A program that runs

| | Feature | Plan |
| --- | --- | --- |
| ✅ | The run frees each page without a live value, moves the values of nearly empty pages, and gives pages back to the system. `GC.gc()` and `objectid` work | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 2 |
| ✅ | `WeakRef`, a reference that does not keep its value: a search for free memory empties it when nothing else holds the value | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 4, part 1 |
| ⬜ | `WeakKeyDict` | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 4, part 5 |
| ⬜ | The check of the live values before the update of a running program | [the memory](plan/pending/the-program-gets-its-memory-back.md), step 5 |
| ⬜ | Values become free at the end of a call, and a program needs less memory without a new word in it | [without a search](plan/pending/a-part-of-a-program-runs-without-a-search.md), steps 1 and 2 |
| ⬜ | A part of a program that no search stops: an arena, which one task at a time enters, `Owned` and `Counted` values with a known end, and the restrictions `never_searches` and `never_waits` | [without a search](plan/pending/a-part-of-a-program-runs-without-a-search.md), steps 3 to 6 |
| 🔶 | Tasks on one thread: `@async`, locks, channels, timers and the stop of a task. The first part, the places where a task can stop, is done | [tasks and files](plan/pending/a-program-has-tasks-files-and-processes.md), step 2 |
| ⬜ | Deterministic tests: the order of the tasks, the clock, random numbers and files as inputs | [tasks and files](plan/pending/a-program-has-tasks-files-and-processes.md), step 3 |
| ⬜ | Processes, sockets, watched files, and C code that calls Giulia | [tasks and files](plan/pending/a-program-has-tasks-files-and-processes.md), step 4 |
| ⬜ | Threads, with `@spawn` and atomic values | [tasks and files](plan/pending/a-program-has-tasks-files-and-processes.md), step 5 |
| ⬜ | An instance with background tasks takes updates, and keeps its tasks when a request fails | [tasks and files](plan/pending/a-program-has-tasks-files-and-processes.md), step 6 |

### The system

| | Feature | Plan |
| --- | --- | --- |
| ✅ | The compiler is written in the language and compiles itself. Its machine code gives the same bytes as its source in Julia | [the compiler](plan/pending/the-compiler-compiles-itself.md), steps 1 to 4 |
| ✅ | A server written in the language. A clone starts it from the seed without Julia, and each request has a process of its own | [the compiler](plan/pending/the-compiler-compiles-itself.md), step 6; [no Julia](plan/pending/the-system-needs-no-julia.md), steps 1 to 3 |
| ✅ | Agents use this server | [the compiler](plan/pending/the-compiler-compiles-itself.md), step 6 |
| ✅ | A holder keeps the newest program of a branch in memory. It answers the reads itself, and each edit is a copy of it | [the holder](plan/done/a-holder-keeps-the-program-of-a-branch.md) |
| ✅ | A process of a holder can end at each place: the agent gets one answer, and the store has the whole edit or nothing of it | [the holder](plan/done/a-holder-keeps-the-program-of-a-branch.md), step 5 |
| ⬜ | The tests of the compiler and of the server are programs of Giulia, and the Julia package goes away | [no Julia](plan/pending/the-system-needs-no-julia.md), steps 4 to 6 |
| 🔶 | A store takes a new version of Giulia with one option at the start of its server, keeps all its programs and branches, and can go back. An older version can use the same store | [a new version](plan/pending/a-store-takes-a-new-version-of-giulia.md) |
| ⬜ | An agent changes the compiler with `giulia set`, and the server takes the new compiler between two requests | [the compiler](plan/pending/the-compiler-compiles-itself.md), steps 7 and 8 |
| ✅ | `giulia build` writes one file that runs a function of a program on Linux without Giulia, LLVM and SQLite, with only the code of a run | [the executable](plan/pending/a-program-becomes-an-executable.md), steps 1 to 4 |
| ⬜ | Executables with the features of the language plans | [the executable](plan/pending/a-program-becomes-an-executable.md), step 5 |
| ✅ | The tests of Giulia run in many processes, with random comparisons against stock Julia and runs with planted faults | [the tests](plan/done/the-tests-run-in-many-processes.md) |
| 🔶 | One table of the measures, and one command that runs them: the time, the memory, the size and the use of the processor, for the compiler, the server and ten programs that stock Julia runs too | [the measures](plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md), steps 1 to 4. Step 1 is in work |
| ⬜ | A guard before each land and a guard of each day keep each gain, with a record of the measures in git and a history of each run | [the measures](plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md), steps 5 and 6 |
| ⬜ | Rounds that remove one cost each, until each program needs at most the time and the memory of stock Julia | [the measures](plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md), step 7 |
| 🔶 | A budget bounds the work of all test files: 60 s with 8 free cores, and at most 13 % of it for one file. A job of each day checks it | [the short tests](plan/done/the-tests-stay-short-and-github-does-the-heavy-work.md), steps 1 and 2. The budget works, and all files need 69 s, so the way to 60 s is open |
| ✅ | GitHub runs all test files for each land on a clean machine, with the official Julia and only what this README names, and `main` takes only a commit that passed there | [the short tests](plan/done/the-tests-stay-short-and-github-does-the-heavy-work.md), steps 3 and 4 |
| ✅ | Each night, GitHub runs each random comparison with many rounds and new seeds, and the runs with planted faults. A difference opens an issue | [the short tests](plan/done/the-tests-stay-short-and-github-does-the-heavy-work.md), steps 5 and 6 |

### Development from within

| | Feature | Plan |
| --- | --- | --- |
| ⬜ | A live program, also one that a person started, takes an update of a struct and keeps its data. The system copies what stayed, and the agent writes an expression for the rest | [a live program takes a changed struct](plan/pending/a-live-program-takes-a-changed-struct.md) |
| ⬜ | The copy of a live program: an agent tries an edit on a copy, and after a wrong result the program and its copy change places | [the copy](plan/pending/an-agent-works-on-a-copy-of-a-live-program.md) |
| ⬜ | The projectured editor runs in Giulia, and an agent develops it from within while it runs | [the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md); [the roadmap](plan/pending/the-roadmap.md), stage 6 |

### Two persons with two stores

| | Feature | Plan |
| --- | --- | --- |
| ⬜ | Two stores copy the versions of a program directly. A version has a name that is equal in each store, and a copy changes nothing that it copies | [a store copies the versions of another store](plan/pending/a-store-copies-the-versions-of-another-store.md) |
| ⬜ | A team has a common program: a member asks its store for a move, and the store makes the merge, runs the tests and moves the branch. A branch is hidden until it is shared | [the common program](plan/pending/a-team-has-a-common-program.md), steps 4 and 5 |
| 🔶 | A small merge brings one function or one library from another program, without the rest of that program. The program notes where each definition came from. Built: `giulia merge alice main --only wrap`, an answer that names what is missing, the way back into a library with `--known`, and git, so that a merge in another clone knows the origins too. Open: another store | [the small merge](plan/pending/a-merge-brings-single-definitions.md) |
| ⬜ | The results of tests go with a version, from a store that the person names, so nobody waits for a test that already ran | [the test results](plan/pending/the-test-results-go-with-a-version.md), steps 4 and 5 |

No plan covers these yet:

- Another system than Linux, and another processor than x86-64.
- The exchange of programs with the public: a place where a person finds a library, a proof of who made a version, and protection.

## The folders

| Folder | What it holds |
| --- | --- |
| [documentation/](documentation/README.md) | why Giulia exists, what it must do, how it is built, and why not otherwise; start with [the concepts](documentation/design/concepts.md) |
| [plan/pending/](plan/pending/) | the plans that are not complete; start with [the plan of the compiler](plan/pending/the-compiler-compiles-itself.md) |
| [plan/done/](plan/done/) | the plans that are complete, such as [the first prototype](plan/done/the-smallest-language-runs-the-whole-cycle.md), with its measures |
| [src/](src/) | a Julia package: it runs the compiler for the first time, and it has a second server, which serves only the tests and the comparisons |
| [compiler/](compiler/) | the compiler, written in the language itself |
| [server/](server/) | the server that is written in the language |
| [library/](library/) | the library: a program of the language with functions of Julia, which each program can take ([library.md](documentation/package/library/library.md)) |
| [seed/](seed/) | the machine code of this server, from which a clone starts |
| [runtime/](runtime/) | the command `giulia` in C, which is also the process that runs the code |
| [test/](test/) | the tests: `julia --project test/runtests.jl` |
| [probe/](probe/) | small scripts that checked a claim of a plan before the work on it |

## Licence

Giulia has the [MIT License](LICENSE).
