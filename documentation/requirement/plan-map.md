# The map of the plans

> **Kind:** what · **For:** user, developer · **Status:** current · **Stands on:** [delivery-roadmap.md](delivery-roadmap.md), [the-roadmap.md](../../plan/pending/the-roadmap.md)

This document shows how far each plan is, which steps are in work, which steps can start now, and which step needs which other step. It has the
state of 2026-12-30, 19:28. [The state of the plans](delivery-roadmap.md) says what each plan gave, and a plan holds its steps and its reasons.

The 47 open plans in the pictures have 261 steps: 114 are done and on `main`, and 147 are open. The port of the editor is a
plan of another repository, with 6 more steps. The 32 plans in [plan/done/](../../plan/done/) are not in the pictures, except for the window: the port of the editor needs it.

## The progress of each plan

![One row for each plan, with its steps from left to right](../design/diagrams/plan-map-progress.svg)

Green is done, blue is in work, yellow can start now, pink waits for the owner, and gray waits for the step before it or for another plan. The
picture does not show which other plan.

## What can start now

The JSON editor is done since 2026-12-27: each of 4,052 keys and clicks gives the same document, caret and picture as in Julia, and a person tested it in a real window. The owner decided that it gets no new
feature. The goal is now the whole ProjecturEd as one executable of Giulia, and its test suite in Giulia. On 2026-12-29, 2,520 of 2,883 test sets pass. The owner decided that the 38 sets that test Julia itself do not count, such as its source text, its modules and its environment. Five more sets test only that a macro refuses wrong code, and they do not count either. So the goal is 2,840 sets. With the converter of 2026-12-30, 674 of the 806 sets of the kernel pass, and the other two parts have no new count. The next count uses one version of Giulia for all three parts. No known action in the window ends the executable. These steps wait for no other step, and nobody works on them:

| Step | Plan |
| --- | --- |
| the measurement of the options for the machine code: what direct calls, the facts and the missing checks give, in the compiler and in the server | [the options decide the code](../../plan/pending/the-options-decide-the-code-and-the-facts-make-it-faster.md), steps 1, 2 and 5 |
| the size of three executables becomes a measure, and the answer of `giulia build` says how many methods it left out | [an executable has only the methods that its values can reach](../../plan/pending/an-executable-has-only-the-methods-that-its-values-can-reach.md), step 3 |

Each other step is in work, or it waits for another step or for a decision of the owner.


## How to read the pictures

The first picture has one row for each plan. The other pictures show what a step needs: an arrow goes from a step to a step that needs it, and a
dashed arrow is an order that the owner or a plan chose, and not a need. The colors are the same in all pictures.

| Box | The step |
| --- | --- |
| green | is done, and on `main` |
| light green with a dashed line | is done only on a branch |
| blue, "in work" | is in work on a branch |
| yellow, "can start now" | waits for nothing, and nobody works on it |
| pink, "waits for the owner" | waits for a decision of the owner |
| gray | waits for the steps that its arrows come from |
| white with gray text | is in another picture |

## All plans and stages

![The plans and the stages of the roadmap, with what each one needs](../design/diagrams/plan-map.svg)

The stages are those of [the roadmap](../../plan/pending/the-roadmap.md#6-the-stages).

## The language, up to the JSON editor

The box "Port 3 · the cells" is done since 2026-12-25. The box "Port 4 · the JSON editor" is done since 2026-12-27. One command makes a folder with the editor and its libraries, which a person can start on another computer.

![The steps of the language plans up to the JSON editor](../design/diagrams/plan-map-language.svg)

| Name | Plan |
| --- | --- |
| B | [a call selects its method when the program runs](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) |
| C | [the program gets its memory back](../../plan/pending/the-program-gets-its-memory-back.md) |
| A | [the language gets the values of Julia](../../plan/pending/the-language-gets-the-values-of-julia.md) |
| D | [a field is found by its name](../../plan/pending/a-field-is-found-by-its-name.md) |
| Operations | [an operation is a call of a function](../../plan/pending/an-operation-is-a-call-of-a-function.md) |
| Port | [the editor moves to Giulia](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md). Its step 2 is the language plans themselves, so it has no box. |
| Window | [a program opens a window](../../plan/done/a-program-opens-a-window.md) |
| First item, Struct as a function | [a struct is a function, and a list drops its first item](../../plan/pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md) |

## After the JSON editor

![The proofs, the macros, the executables and the rest of the port](../design/diagrams/plan-map-after-json.svg)

The owner put the proofs of the language plans, the exact codes of the tests and the macros after the JSON editor
([the order of the language plans](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#16-the-order-of-the-language-plans)).

| Name | Plan |
| --- | --- |
| Macros | [the macros are a program of their own](../../plan/pending/the-macros-are-a-program-of-their-own.md) |
| Written text of code | [`parse_code` gives the text as it was written](../../plan/pending/parse-code-gives-the-text-as-it-was-written.md): a second function gives an editor the text of a person with its comments, and a statement that Giulia does not know stays as its text. Its steps 1 to 3 are on `main`, and the editor uses them next. |
| Executables | [a program becomes an executable](../../plan/pending/a-program-becomes-an-executable.md), [a fault in an executable names its place](../../plan/done/a-fault-in-an-executable-names-its-place.md) |
| New code in a program | [a program runs new code in its own process](../../plan/pending/a-program-runs-new-code-in-its-own-process.md), as `eval` does in Julia: a formula in a document, the code of a person, and the code of the assistant in the editor. The executable holds the compiler, and the store is a file beside it. The owner approved the plan on 2026-12-28. Its step 6 needs `parse_code` of the macros. It is only in the first two pictures. |
| A program changes itself | [a program changes itself while it runs](../../plan/pending/a-program-changes-itself.md): an executable takes new and changed definitions, and keeps its data, its tasks and its window. Each edit makes a complete new version of the program in the store, and the process changes to it when no changed function runs. The first goal: one prompt adds a gradient to the graphics documents of ProjecturEd, and a page shows it. The owner approved the plan on 2026-12-30. Its steps 1 and 2 are done: `edit_program` writes a new version into the store, and `change_program` changes the process to it. It is only in the first two pictures. |
| Options for the machine code | [the options decide the code, and the facts make it faster](../../plan/pending/the-options-decide-the-code-and-the-facts-make-it-faster.md): ten options, such as direct calls and no check for Ctrl-C, more conditions in the source of the compiler and the server, and proofs that leave out a check which can not fail. The owner approved the plan on 2026-12-28, and each step starts with the word of the owner. Step 4 is in work. Its steps 6 to 8 wait until `exact-codes-for-each-method` and `open-arenas` are on `main`. It is only in the first two pictures. |

## A live program

![The tasks, the update and the copy of a live program, and stage 6 of the roadmap](../design/diagrams/plan-map-live-program.svg)

| Name | Plan |
| --- | --- |
| E | [a program has tasks, files and processes](../../plan/pending/a-program-has-tasks-files-and-processes.md). The design of the threads is there since 2026-12-30, with eight parts. The first one is in work: the names that Julia has with one thread, and `task_local_storage`. The others wait for the open arenas and a word of the owner. |
| Converter | [the converter is a tool of Giulia](../../plan/pending/the-converter-is-a-tool-of-giulia.md): the general part of the converter from Julia moves from ProjecturEd to this repository, with the MIT License. The probe is done. The move waits until no open branch changes the converter. It is only in the first two pictures. |
| Update | [a live program takes a changed struct](../../plan/pending/a-live-program-takes-a-changed-struct.md) |
| Live copy | [an agent works on a copy of a live program](../../plan/pending/an-agent-works-on-a-copy-of-a-live-program.md) |

## The system becomes its own program

![The compiler and the system without Julia](../design/diagrams/plan-map-own-program.svg)

| Name | Plan |
| --- | --- |
| Compiler | [the compiler compiles itself](../../plan/pending/the-compiler-compiles-itself.md). Step 6 is done: agents use the server in the language, and its limits of time that do not hold stay goals. |
| No Julia | [the system needs no Julia](../../plan/pending/the-system-needs-no-julia.md) |

## Two stores

![A new version of a store, the copy between two stores, the collect, the small merge, the common program of a team, and the test results](../design/diagrams/plan-map-two-stores.svg)

| Name | Plan |
| --- | --- |
| New version | [a store takes a new version of Giulia](../../plan/pending/a-store-takes-a-new-version-of-giulia.md). It serves each store. The owner put its step 2 off, and the copy does not wait for it. |
| Copy | [a store copies the versions of another store](../../plan/pending/a-store-copies-the-versions-of-another-store.md) |
| Collect | [a `collect` changes no program that stays](../../plan/pending/a-collect-changes-no-program-that-stays.md). The owner wants it before the step of the copy that gives a version its name. |
| Names and versions | [a name belongs to a namespace, and each definition has versions](../../plan/pending/a-name-belongs-to-a-namespace.md). The owner made the model on 2026-12-29 and 2026-12-30. It takes the place of the small numbers such as `wrap₄₁₂`. It is only in the first two pictures. |
| An edit loses no edit | [an edit loses no edit of another agent](../../plan/pending/an-edit-loses-no-edit-of-another-agent.md). Steps 1 to 3 are done: when two agents change the same definition, the second edit gets a conflict and takes nothing away. Step 4, a number in place of a branch for `show` and `compare`, waits, because no fault depends on it. It is only in the first two pictures. |
| Small merge | [a merge brings single definitions](../../plan/pending/a-merge-brings-single-definitions.md) |
| Team | [a team has a common program](../../plan/pending/a-team-has-a-common-program.md) |
| Results | [the test results go with a version](../../plan/pending/the-test-results-go-with-a-version.md) |

## Facts, measures and tests

![The facts of a method, the restrictions, the memory without a search, the same answers in each store, the measures, the profile of a program, the check on all processors, the garbage of the compiler, the tests of a land on GitHub, the limits of the tests, the kept answers of a test request, the tests of Julia, the simple forms of Julia, the loop over an array, and the smaller executables](../design/diagrams/plan-map-quality.svg)

These plans are outside of the roadmap.

| Name | Plan |
| --- | --- |
| Facts | [the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md) |
| Restrictions | [a function keeps a set of restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md) |
| Without a search | [a part of a program runs without a search](../../plan/pending/a-part-of-a-program-runs-without-a-search.md) |
| Same answers | [the compiler names all, and never picks one](../../plan/pending/the-compiler-names-all-and-never-picks-one.md) |
| Measures | [the system is as good as Julia, and a guard keeps each gain](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) |
| Profile | [a profile names the functions that cost time and memory](../../plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md) |
| Check on all processors | [the check of a program uses all processors](../../plan/pending/the-check-of-a-program-uses-all-processors.md) |
| Less garbage | [the compiler makes less garbage](../../plan/pending/the-compiler-makes-less-garbage.md) |
| Land on GitHub | [the tests of a land run on GitHub](../../plan/done/the-tests-of-a-land-run-on-github.md) |
| Limits of the tests | [the tests have a limit for one file and for one job](../../plan/pending/the-tests-have-a-limit-for-one-file-and-for-one-job.md) |
| Kept answers of a test request | [the holder keeps the answers of a test request](../../plan/pending/the-holder-keeps-the-answers-of-a-test-request.md): the second request for the same test needs about 2 s in place of 10 to 16 s |
| A test makes only the code that it calls | [a test makes only the machine code that it calls](../../plan/pending/a-test-makes-only-the-machine-code-that-it-calls.md). The owner opened it again on 2026-12-29: the first edit of the whole editor after a load needed 163 s, and its two tests used 445 of 154,642 codes. Step 2 is on `main`, and only a setting of the tests turns it on. With it, this edit needs 41 s of the processors in place of 455 s. |
| Faster build | [a build copies what did not change](../../plan/pending/a-build-copies-what-did-not-change.md). Steps 1 to 3 are done: a build after a small change needs 52 to 80 % fewer instructions, and it gives the same bytes as a complete build. Step 4, the known places of the code, needs a word of the owner. |
| Tests of Julia | [the tests of Julia measure the language](../../plan/pending/the-tests-of-julia-measure-the-language.md) |
| Simple forms | [a program keeps the simple forms of Julia](../../plan/pending/a-program-keeps-the-simple-forms-of-julia.md) |
| Loop over an array | [a loop over an array is as fast as in Julia](../../plan/pending/a-loop-over-an-array-is-as-fast-as-in-julia.md) |
| Keywords | [the value of a keyword has an exact type](../../plan/pending/the-value-of-a-keyword-has-an-exact-type.md): a design that waits for the exact codes of each method. It is in no picture. |
| Smaller executables | [an executable has only the methods that its values can reach](../../plan/pending/an-executable-has-only-the-methods-that-its-values-can-reach.md) |
| Matrices | [a matrix is a type of the library](../../plan/pending/a-matrix-is-a-type-of-the-library.md), and it works as in Julia. The owner decided the design, and each step starts with the word of the owner. It is only in the first two pictures. |
| Power | [a power uses the instruction of the processor](../../plan/pending/a-power-uses-the-instruction-of-the-processor.md): a design that waits, because the start of the editor needs only about 10 ms for its powers. It is in no picture. |
| More code of Julia | [the language takes more code of Julia as it is](../../plan/pending/the-language-takes-more-code-of-julia-as-it-is.md). The converter then needs fewer special forms. It is only in the first picture. |
| Shared answers | [the processors share the answers of a check](../../plan/pending/the-processors-share-the-answers-of-a-check.md). It is only in the first picture. |
| Own memory | [a task has a memory of its own](../../plan/pending/a-task-has-a-memory-of-its-own.md). The order of the owner is: the JSON editor, a new measurement with the whole editor, this plan on one thread, and then the check on all processors. It is only in the first picture. |

## The work on branches

Each branch has a worktree of its own on the computer of the owner, and none is on GitHub. The plan files of the branches have more than
those of `main`.

| Branch | Step | State |
| --- | --- | --- |
| on `main` | B2, part 6.4 | Part 6.3 is done: the edits of a program with selections in the real server. The report of part 6.4 is done too. The limit of a call against Julia holds: 7 to 19 ns in place of 17 to 90 ns. The limit of the memory of a program holds since the table is smaller: 952 kB of 1,024 kB. The compiler has no limit of its own here, because another measure guards it. The time of an edit holds since 2026-12-25: 34 ms, with a limit of 100 ms. |
| on `main` | B4, part 3 of 6 | Parts 1 to 3 are done: the text of the type parameters, such as `struct Box{T}`, `where` and `Box{Int}(3)`; the exact types and their code: `Box{Int}` has a layout and code of its own; and the code for types that only the run knows, so a call of a method with type parameters works for a value of an open type. |
| on `main` | B3, part 5 of 5 | Parts 1 to 4 are done: the text and the code of closures, the variables that they share with local functions, and closures in an instance, in a request and in a report. Part 5, the proof, comes after the JSON editor. |
| on `main` | A3 | Done, all six parts. The last two gave a method with a variable number of arguments, a call with a list, such as `f(items...)`, and keywords from a value, such as `draw(text; options...)`. |
| on `main` | A2, part 6.2 | Parts 6.1, 6.3 and 6.4 are done: tuples with a known number of parts, such as `(a, b)` and `a, b = get_pair()`, the named tuples such as `(name = "a", count = 1)`, and `map`, `haskey` and an index with a symbol for them. The design of part 6.2, the tuples of each length, is approved in two halves. The first half is done: the types `Tuple` and `Tuple{Vararg{Int}}`, `(steps..., step)`, and the values in an exception. The second half is done since 2026-12-30: a call selects its method by the types in a tuple, also when only the run knows them. DataFrames.jl needs it. |
| on `main` | Struct as a function 3 | Steps 1 and 2 are done: `popfirst!`, and a call of a value of a struct as a function. The first half of step 3 is done: a program writes the methods for the short forms such as `==(x)` and `!test`. The second half, the file of the library with `Fix2` and `ComposedFunction`, waits for part 3 of the type parameters. |
| on `main`, in the folder `probe/` | A5, part 2 of 3 | The first half is done: 40 functions for arrays, for functions that take a function, and for the order. They give the same results as those of Julia, in Julia itself. The second half, the same comparison in Giulia, waits for the closures, the type parameters and the ranges. |
| on `main` | A4, parts 1 and 4 of 5 | Done: the small forms, such as `Item[a, b]`, `items[end]` and a loop with a step, the types above the types of the language, such as `Integer` and `AbstractString`, and the print. A program writes how its values print, such as `Base.show(io::IO, label::Label)`. The print of an executable consists of functions in Giulia, so a program holds only what it prints. Of part 2, the ranges as values, such as `items[2:end]`, and the structs that are a list, below `AbstractVector{T}`, are done. The `view` and part 3, the lists from a rule, are open. |
| on `main` | B4, part 2 of 6 | Done: a method with a type that does not exist blocks only the calls that can select it, and each error of an operation is that of Julia. |
| on `main` | A5, part 2 of 3; Operations 6 | Done: the functions of arrays that the cells use, such as `any`, `foreach`, `findfirst`, `resize!` and `sort!`, the questions `ismutable(value)` and `isbits(value)`, and the functions that the window calls, such as `append!`, `first`, `last` and `reverse`. |
| on `main` | C4, part 5 of 5 | Parts 1 to 4 are done: the weak references, the scoped values, own methods of `==`, `isequal`, `hash` and `iterate`, and `Dict`, `Set`, `IdDict`, `IdSet` and `Pair` with the order of Julia. Part 5 comes after the JSON editor. |
| on `main` | Operations 6 | Done: a program asks about a type, such as `supertype(T)`, `S <: T`, `isabstracttype(T)`, `subtypes(T)` and `nameof(T)`, and `list_argument_types(f, 1)` gives the types with a method of a function. Step 7, the proof, comes after the JSON editor. |
| on `main` | B4, part 4 of 6 | A field holds a type as a value, such as `cell_type::Type`. Methods with `Type{T}` come later. |
| on `main` | B4, part 4 of 6 | Done: `isbitstype(T)`, the text of a type without its parameters, types and symbols that select a method, a type without its parameters as a value, a union as a value, `Val`, and a type parameter that stands for a struct. Types can stand inside each other up to 8 levels, in place of 5. A dictionary takes a tuple as a key, also when only the run knows its type. A type that a variable holds and that is called as a function is open. |
| on `main` | C5 | Done: an update of a running program searches for the values of each struct whose fields changed. When there is one, the update is refused, and the answer says how many there are and where the first ones are. |
| on `main` | Collect 1 | Done: a table names the lines of the programs, so a branch stays fast to read when many agents work and no `collect` ran. The copy of a whole program makes the store larger until the next `collect`. |
| on `main` | Loop over an array 1 | Done: ten loops, compared with stock Julia. The notes about the kinds of memory are on `main` too. |
| on `main` | B5 | The first two parts of four are done: a line such as `precompile(peek, (Cell{Any},))` in the text names the types for which a method gets a code of its own, the compiler checks the line, and it makes this code. A key press of the JSON editor needs 18 % fewer instructions, and a draw 11 % fewer. |
| on `main` | More code of Julia 3 | Three groups of small functions for texts, lists and numbers are done. The functions that remain free no test and few methods. |
| on `main` | More code of Julia 1, 2, 5 | A constant can have a value that the program computes at its first use, such as `const NAMES = make_names()`, and nothing can change this value. A type can have its own `convert`, as in Julia. The third branch of this land repairs an error that stayed hidden after an edit. |
| on `main` | More code of Julia 7 | The main part is done: a list and a variable take values of two types, as in Julia, and `limit::Any = 1` is a form for an open variable. One message of this step is open. The land also holds `range`, `Fix1` and `Fix2`. |
| on `main` | A5, B5 | Done: `a, b = items`, `for (a, b) in values` and `f(items...)` use the own `iterate` of a type, `append!` takes each collection, and a range of floats has the values of Julia. The fields of a tuple and of a closure have names, as in Julia. Four repairs of faults are in the same land, such as a saved store that did not load. |
| on `main` | B5, More code of Julia | Done: `typeof(f)` is the type of a function at each place of a type, a call of a function that is a value takes keywords, and a closure can have them. Three repairs of the server and a repair of a wrong result of `push!` in a closure are in the same land. |
| on `main` | outside of the pictures | Done: the check that ends the processes of a server counts right. Before, it failed at some times without a fault. |
| on `main` | the numbers | Done: with 8 processors, the first build of the whole ProjecturEd from an empty store needs 270 s. After the edit of one function, a build needs 8 s with 4 processors, because a build keeps its answers in the store. A `set` of the whole text without a change needs 7.5 s in place of 35 s. The store keeps the list of the methods that a call can select. |
| on `main` | outside of the pictures | Done: an executable that stops with an error writes the calls that waited, as numbers, and `giulia explain-fault <file>` names them. The smallest file is 4 kB larger. |
| on `main` | More code of Julia 6 | The probe is done: after an edit in a circle of functions, the compiler can compare its old solution round by round. The old solution stays for 94 % of the edits of the compiler, and an edit then needs 2.5 checks in place of 117. |
| on `main` | A2 | Done: a tuple whose names only the run knows, and `merge` of two tuples with names. |
| on `main` | outside of the pictures | Done: a call that means nothing in the language, such as `values[[1, 3, 3]]` or `isless` of two tuples, asks the library for a method, as in Julia. |
| on `main` | outside of the pictures | Done: a process of the server can use 8 GB in place of 4 GB, because the largest question about the whole editor needs 3.7 GB. Above 4 GB it stops with a reason when the computer has less than 512 MB left. |
| on `main` | outside of the pictures | Done: a comparison with random programs tells a difference with a known cause from a new one, so a red night means a new fault. A list names each known cause with its fault. |
| on `main` | E4 | Done: a program starts another process, reads what it prints, and has the commands of Julia such as `` run(`ls`) ``, `ENV`, `homedir()` and `getpid()`. It also makes connections through a port or a path, and a `FolderMonitor` tells it that a file in a folder changed. The proof of the step comes next. |
| on `main` | A5 | Done: `match`, `eachmatch` and `occursin` with a regular expression, by an engine that is written in the language. 108,000 random patterns give the result of Julia. |
| on `main` | A5 | Done: about 70 functions of the library that the whole editor needs first, such as `eachsplit`, `view`, `deepcopy`, `sin`, `strftime` and `base64encode`. 2,340,000 random calls give the result of Julia. |
| on `main` | outside of the pictures | Done: before a run stops because its memory is full, a last search makes room, so a run with large arrays needs about 10 % less memory. |
| on `main` | outside of the pictures | Done: eight repairs of faults with one new seed. One of them lets an abstract type have methods, as in Julia. |
| on `main` | Shared answers 2 | Done: two preparations for a check with threads. The store has the same rows in each order of the work, and a check has an object of its own for what a thread needs. |
| on `main` | outside of the pictures | Done: `atexit`, `deepcopy` of a struct of the program, `invoke` with a `Val` type, `intersect` of tuples and `supertype` of an open type, which 12 test sets of ProjecturEd need. Five repairs of faults came with it. Executables are 4 to 8 % smaller. A small edit does not read the lines of all warnings again: five of seven small edits of the whole editor need 21 to 58 % fewer instructions. |
| on `main` | outside of the pictures | Done: nine functions of the library that the package JSON of Julia needs, and `resize!` to a larger length. The converter takes this package now as far as ProjecturEd uses it. |
| on `main` | Own memory 2 | Done: the search for free memory works on many threads, and `--search-threads` or the program sets their number. A run that reaches its time limit ends at a check of the program, so it leaves no broken value behind. An executable is 4 to 8 % smaller, because it has no tables for a debugger. The open arenas come next. |
| on `main` | A5, E4 | Done: `replace`, `split` and `findall` with a regular expression, and `withenv`, `addenv`, `setenv` and `which`. |
| on `main` | outside of the pictures | Done: a call with values that only the run knows needs less time, so an executable starts faster. The type of a tuple from such values is right too. |
| on `main` | A5 | Done: `Sys.username()`, as in Julia. |
| on `main` | All processors 4 | Done: with 32 processors, the longest share of the work is at most 1.24 times the mean. The first `set` of the program for one key press needs the same time as with 16 processors, about 20 s. |
| on `main` | Own memory 2 | The measurement before the step is done, and the plan compares the ways to spend less time in the search for free memory. The owner decided the order. The first change is on `main`: the search fetches the next values before their use. The second one, a search on many threads, is built on `search-on-many-threads`: the first check of the whole ProjecturEd takes 66 s in place of 81 s with 8 processors. The open arenas come after it. |
| on `main` | A test makes only the code that it calls | Done: step 2. A test can wait for the machine code of a function at its first call, so a function that no test calls needs none. It stays off until step 3. |
| on `main` | outside of the pictures | Done: the repairs of thirteen faults with one new seed. Most of them were calls that took a wrong method, or a method that nobody could call, without a clear message. |
| on `main` | E | Done: random programs that start other programs, connect them and send bytes between tasks give the same results as in Julia. Step 4 is complete except for two limits in milliseconds, which need a quiet computer. |
| on `main` | outside of the pictures | Done: ten more repairs of faults with one new seed, such as a wrong `x ^ 2` near zero, a print of a union, and a store that a new `giulia` makes ready again. |
| `exact-codes-for-each-method` | B5 | The owner decided on 2026-12-28 that each method gets exact machine code without a mark in the text, as in Julia. A trial with the JSON editor: a draw needs 11 % fewer instructions and a key 8 % fewer, and the file is not larger. With the whole ProjecturEd, a key needs 8 % and a draw 11 % fewer instructions, and the first check needs 10 % more time. The branch is in work. |
| on `main` | Macros 2, A5 | Done: the parser, the reader and the printer know a macro, its call and a quote. A program gets the same parser as a function, `parse_code("limit + 1")`. No macro runs yet. It also brings a faster search for the row of a call (`selection-rows`): 16 % fewer cycles in three slow test sets of the editor. It also holds `String(bytes)`, `IOBuffer(text)` and the other functions for bytes. |
| on `main` | A4 | Done: `[f(x) for x in items if …]` makes a list as in Julia. `nameof(typeof(f))` and the log of Julia are on `main` too. |
| on `main` | A5 | Done: the log of Julia with its levels, `ConsoleLogger`, `global_logger` and `with_logger`. The macros `@info` and `@warn` come after the macros of the language. |
| on `main` | outside of the pictures | Done: a `set` runs only the tests that a change reaches. A `set` that no test reaches needs 1.4 s in the store with all platform tests of the editor. It needed 60 to 71 s before. |
| `memory-joined` | Own memory 2, Kept answers of a test 2, Profile 4 | Built, with the repair of a fault of the memory that a test found: a block with a memory of its own that goes away in one step at its end, the kept answers of a test, and the list of the values that stay alive. The compiler needs 454 MB in place of 589 MB for its own source. |
| on `main` | Profile 3 and 4 | Done: `giulia profile --memory` names the functions that take the memory, and a server writes a profile of its own. In the first check of the whole editor, 42 % of all bytes are short parts of texts. The list of the values that stay alive is a proposal. |
| `missing-and-empty-union` | More code of Julia 4 | Built on the branch: `missing`, and `Union{}` as a type and as a value. The owner decided on 2026-12-30 that a test with `===` and the only value of a type tells the type of the variable. |
| `task-storage` | E5, part 1 | Built: the names that Julia has with one thread, and `task_local_storage`. A program still has one thread. |
| on `main` | Shared answers 5 and 1 | Done: the sorted rows of the table that names the readers, and the probe. Copies of the process check the whole editor at most 3.6 times faster with 8 processors, and the limit was 4. The owner decided on 2026-12-27 that threads with one memory do this work, and not copies. A probe with limits comes first, and it does not wait for the open arenas. |
| on `main` | Own memory 1 | Done: a model of the rules, which 1.5 million random programs did not break, and a small C program for the times. There, 8 threads with own memories are 4.7 times as fast as 8 threads with one memory and one search. A search on many threads would take most of this gain away, so the owner decides after the new measurement. |
| on `main` | D5 | Done: `rename`, `set`, `merge` and `uses` find each use of a field, also on a value of an open type. |
| on `main` | D7 | Done: a `new` can leave a field without a value, as in Julia, and `isdefined(cell, :value)` asks for it. |
| on `main` | D4, part 5 of 5 | Parts 1 to 4 are done: a struct can have an own `getproperty`, `setproperty!`, `hasproperty` and `propertynames`, also when only the run knows the struct. `uses` and `rename` follow a name through such a method. The random programs of part 5, with documents as in the editor, are on `main` too. Its largest run and its measures are open. |
| on `main` | Port 4 | Five forms for the JSON editor are done: a closure with a default value, the length of a text, a field name or a type that only the run knows, a list with an open value, and `value isa T` with a type of the run. |
| in the repository of the editor | Port 1, part 3 of 3 | Built: a workflow of GitHub runs the converter each night, runs the tests that can run in both languages, and compares its report with that of the run before. The part is done after seven good days in a row, on 2026-12-31 at the earliest. Parts 1 and 2 are on `main` there: Giulia accepts 8,925 of the 15,813 methods of the editor, which is 56.4 %. |
| on `main` there | Port 3 | Done: 87 of the 88 tests of the cells run in Giulia with the converted editor, and 444 of their 453 checks give the result of Julia. 10,000 random graphs of cells give equal values and equal counts in both languages. The last test waits for an own `getproperty` and for a type without its parameters as a value. |
| on `main` there | Port 4 | In Julia, 556 methods run from a key press in a JSON document to the new picture, and Giulia accepts 550 of them. All 131 tests pass. The window with SDL works too, with a driver that draws into memory: 4,052 keys and clicks and 1,000 random inputs give the document, the caret and the picture of Julia. `giulia build` makes one executable of the editor, and one command makes a folder with its libraries. A person tested it in a real window. |
| on `main` there | the same JSON editor in both languages | [The numbers of Giulia and Julia](https://github.com/projectured/projectured-julia/blob/main/documentation/evidence/json-editor-in-giulia-and-julia.md) are rough: Giulia is much better in the size of the executable, the memory and the time of an edit, and slower in the draw of the window. The owner decided that the exact run waits until the two are close. |
| on branches there | Port 5 | The whole ProjecturEd starts as an executable of Giulia from a folder, and the owner tested its window on a real screen on 2026-12-27. Files with JSON, YAML, XML and plain text open, and an edit, the undo and the save work. A click into most tool tabs still ends that executable, and so does a file with Markdown, RST, SQL, Math or Mermaid. The next one has the repair of the click and all methods of the 15 formats. Of the 26,772 methods that its start or a test can reach, Giulia can run 26,510, which is 99 %. 21 of the 28 gestures of the test give the document, the caret and the picture of Julia. For all 31,803 methods of the program, the last count was 93 %. 479 of the 656 tests of the kernel pass in Giulia, and at least 387 of the 1,474 test sets of the platform. |
| on `main` | C3, parts 5 and 6 of 6 | Parts 1 to 4 are done: `try`, `catch`, `finally` and `throw`, an exception for each fault of Julia and for a broken condition, a `StackOverflowError` for a full stack, and the list of the calls that waited. Parts 5 and 6, the report of a fault with exceptions and the proof, come after the JSON editor. |
| on `main` | a small edit and the first `set` of a large program | Done, outside of a step: with the program of a key press, 3 MB, an edit of one method needs 0.24 s in place of 10.3 s, also when the program has functions that can not run. The first `set` of the program needs about 23 s in place of 48 s with 8 processors. A power of two floats, `x ^ y`, has the bits of Julia. |
| on `main` | the speed of a running program | Done, outside of a step: a field has a fixed place also behind an own `getproperty`, a struct finds its own property methods by the name of its type, and the copy of a dictionary compares no key. With a repair in the editor, the draw of the window needs about 5.8 ms in place of 8.3 ms this morning. |
| on `main` | Measures 5 | Steps 1 to 4 and the guard of step 5 are on `main`, and the two gains of speed that this work found. The proof of step 5 is in work: ten changes with a known cost, which the guard must find. |
| on `main` | Tests of Julia 1 | The probe is done: it cuts 4,892 checks out of 27 test files of Julia, and it gives a sample of 710 to Giulia with the text as it is. 15 pass, and the reader or the compiler refuses 694. The most frequent reasons are `let`, the short function `f(x) = x`, and code at the top level. The folder `comparison/`, which step 2 needs, is on `main` now. The owner decides about the start of step 2. |
| on `main` | Tests of Julia 2 | Done: a tool counts the checks of 27 test files of Julia that pass with the text that Julia has. The first number: 107 of 4,809 checks pass, which is 2.2 %. 4,700 are refused, and 2 give another result, both wanted. The owner decided that the top level of a program keeps only definitions, so the checks with code there stay refused. |
| on `main` | Facts 12 | The proof is on `main`, with the repair of a fault that it found: the summary of a method did not name a scoped value that a task keeps. The last measures and the report are open. |
| `function-argument-sets` | Restrictions 3 | Built on the branch: a function that comes in as an argument must keep the set too. Its last checks run. |
| `names-all-probe` | Same answers 1 | Done on the branch: the probe makes one program in 20 new stores with other random numbers, and lists each answer that differs. The owner decided the five open points. |
| on `main` | Less garbage 1 | Done: two functions of the compiler make less garbage, so the check of a program searches less often for free memory. The probe of five more changes waits for the owner. |
| on `main` | Smaller executables 3 | Steps 1 and 2 are done: the build leaves out each method that no value of the program can reach. Step 3, the guard, comes after the JSON editor. |
| on `main` | Limits of the tests 1 | Done: one test file has a limit, and one job at GitHub has a limit of 10 minutes. The limit for the sum of all test files is gone, because each new part of the language broke it. |
| on `main` | Limits of the tests | Done: the test files that start a server share one prepared store. The largest one needs 51 % of its limit in place of 94 %. |
| on `main` | Matrices 1; A5; outside of the pictures | Done: ten branches of the language in one land. A struct takes a number as a type parameter, such as `Point{2,Int}`. A rule works without brackets, as in `sum(x * x for x in items)`. `_` is a name that nobody reads. The library has the dates and times of Julia. Two closures of one place are equal. A form that is missing is an exception that a `catch` can take. A `set` that checks the whole ProjecturEd again needs 247 s in place of 478 s, and `compare` gives short answers. It also has the repairs of 29 faults. |
| on `main` | Simple forms 3 | `a ? b : c`, `if`, `try`, `begin` and `let` can be a value, as in Julia. One expression behind `=` or `->` is the value of a function, and a block of lines gives a value only with `return`. Step 2, a function without `return`, is out of the plan. |
| on `main` | A5, E4 | Done: `asyncmap`, `shell_escape` and `count_processors`, which is `Sys.CPU_THREADS` of Julia. |
| on `main` | Faster build 2 and 3 | Done: a build takes over the texts, the names and the list of the functions that did not change. Three kinds of builds need 75, 80 and 52 % fewer instructions. |
| on `main` | A5, E4 | Done: `Semaphore`, `flush` for each stream, a loop over `ENV`, a `Ref` of a function, a range of bytes such as `UInt8('A'):UInt8('Z')`, and `eachline` of a connection in an instance. |
| on `main` | No Julia 5 | Done: 830 more tests of the server are programs of Giulia. A conversion makes the others, and nobody writes them again by hand. |
| on `main` | E3 | Done: a test with tasks has a clock of its own, `rand` gives the numbers of Julia from a seed that the test knows, each test has a temporary folder, and a test runs again only when a file that it read changed. A file can stay open, with `open`, `read`, `peek`, `write` and `seek` of Julia. Step 4, the processes, comes next. |
| `old-value-list` | Update of a live program 3 | Built on the branch: the list of the old values. An instance with 5 million values stops for 7 ms in place of 255 ms. It waits for its place in the queue. |
| `store-identifier` | Copy 2 | At rest: it gives the small number of a thing a store of its own, and the plan of the names removes the small numbers. The plan says which part of it stays. |
| `definition-versions` | Names and versions 1 and 2 | The probe is done: in 18.5 % of the commits of ProjecturEd with code, somebody uses a word that is new in another module, so the owner decided that an edit moves the link itself. Step 2 is in work: each definition has the number of its version, `giulia versions` lists them, and `show --version` prints an older one. |
| `namespaces` | Names and versions 3 | In work since 2026-12-30: the store and the compiler know namespaces. A namespace and a definition can not have the same word. |
| `type-as-a-function` | B4, step 4.5 of the plan of the calls | In work: `type(value)` for a type that only the run knows. Of 100 calls, 93 give the result of Julia, and seven are refused with a message. |
| `new-code-in-a-program` | New code in a program 1 to 3 | Built, and it waits for its place: a program runs a new expression with given values. |
| `late-code-for-each-test` | A test makes only the code that it calls 3 | Built. Its last measures are open. |
| `marks-without-copies` | Less garbage 2 | Built: the first check of the compiler needs 5.9 % fewer instructions, and the load of 10,000 functions 9.0 % fewer. It lands after `memory-joined`, with a word of the owner. |
| on `main` | Limits of the tests 2 | Done since 2026-12-30: the jobs of a land share one build, and the test files run first. A red run goes to its end, and the next one does only the red and the changed works. A land with all kinds of comparisons needs 299 machine minutes in place of 363. The count of the machines at GitHub is the limit now. |
| on `main` | outside of the pictures | Done: the repairs of twelve faults with one new seed, such as an own function with the name of one of the library, and the text of errors. |
| on `main` | A5 | Done: `sum`, `reduce` and the other folds take each value that a loop takes, 74 functions that the packages for tables need, and a program runs its `atexit` functions after SIGTERM, as in Julia. |
| on `main` | A program changes itself 1 | Done: the probe. A small program changed 57,000 times between 24 versions, and each result was that of a new executable. It stands still for 0.02 ms, and 5.5 ms at most. The first change to a version with changed closures needs a longer preparation, and step 2 must move this work to the edit. |
| on `main` | A program changes itself 2 | Done: `edit_program` and `change_program`. 1,500 random edits gave the version of `giulia set`, and random changes gave the picture of stock Julia for the text of each version. In the complete ProjecturEd, an edit of a function that draws needs 45 to 103 ms, and the change 0.3 to 2.8 ms. |
| `program-changes-tools` | A program changes itself 3 and 4 | In work since 2026-12-31: ProjecturEd changes a function that draws, and an agent with a fixed script makes the edit from inside. |
| on `main` | outside of the pictures | Done: 13 test files with 1,834 checks of programs that look for faults, which run at each land. A test whose types have very long names does not run again at each request. |
| `converted-tests` | No Julia 5 | In work: about 830 programs with the recorded results of Julia take the place of the Julia tests that compare with Julia. |
| `short-unions` | More code of Julia | In work: a union with a type and a type below it means the shorter union, as in Julia. |
| `open-field-names` | More code of Julia | Built: a loop over `fieldnames(typeof(item))` gives names of the type `Union{Int,Symbol}`, as in Julia. |
| `matrix-of-the-library` | Matrices 2 | Built: the matrix is a type of the library. A read or a write of one item of an own array stands in the caller when its body has at most 64 nodes. |
| on `main` | E6 | The design is approved: an instance keeps its tasks between two requests, all on one thread. It comes before the threads of E5, and the commands that its first part needs are on `main` now. |
| on `main` | All processors 2 | Done: the probe. Copies of the process make the check of a large program at most 2.7 times faster, and the goal was 4 times. One processor must do 37.5 % of the work. The probe also found that a `set` checks a new text two times. Threads do step 3 now, by the plan "Shared answers". |
| `simple-code-probe` | outside of the pictures | Built on the branch: step 1 of a new plan, "the code gets shorter and loses nothing". 2,245 short tests have a shorter form, and the machine code of the server is equal. |
| on `main` | No Julia 4 | Done: the tests of the reader, the printer, the names, the checker, the questions and the language are a program of Giulia. The folder `comparison/` compares Giulia with stock Julia only by the commands of Giulia, also each night. |
| on `main` | No Julia 5 | The design is done: the tests of the server become programs of Giulia, in parts. The first part starts after the own `getproperty` is on `main`. After it, each new test is written in Giulia. |
| on `main` | Executables 5 | The part for plan E is done: an executable can have tasks and files. The parts for the other plans wait for them. |
| on `main` | Without a search 7 | The probe of the open arenas is done. The build is step 2 of "Own memory" now. |

## How to change the map

Each picture is a file of Graphviz in [design/diagrams/](../design/diagrams/), whose name starts with `plan-map`. Each step is one line there, in
the block of its state. A step is in `plan-map-progress.dot` and in the picture that shows what it needs. When the state of a step changes:

1. Move its line into another block in both files.
2. When the step is done, change the number of the done steps in `plan-map-progress.dot` and in `plan-map.dot`.
3. Make the pictures again with `sh documentation/design/diagrams/build.sh`.
4. Change the time at the start of this document.
