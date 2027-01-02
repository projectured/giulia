# The state of the plans

> **Kind:** what · **For:** user, developer · **Status:** current · **Stands on:** [accepted-requirements.md](accepted-requirements.md)

This document says what Giulia does today, what is in work, and what comes next. It is written from the plans in
[plan/done/](../../plan/done/) and [plan/pending/](../../plan/pending/). A plan holds the steps, the measures and the reasons, and each line here
names its plan. [The map of the plans](plan-map.md) shows in pictures which step needs which other one.

## Built

**The cycle of an agent.** Many agents edit, compile, test and merge one program at the same time. An edit costs what it reaches, and a kept
result is equal to a new one ([the-smallest-language-runs-the-whole-cycle.md](../../plan/done/the-smallest-language-runs-the-whole-cycle.md)).

**The program as a database of things.** Each name is stored one time, each use holds the number of its thing, and a merge works part by part.
A program goes into git as text with its numbers, and comes back as the same things
([the-program-is-a-bound-database.md](../../plan/done/the-program-is-a-bound-database.md)).

**The compiler in its own language.** It compiles itself, and its machine code gives the same bytes as the run of its source in Julia. The
language has structs, texts, arrays, eight types of whole numbers, loops and calls of C
([the-compiler-compiles-itself.md](../../plan/pending/the-compiler-compiles-itself.md), steps 1 to 4).

**The values of Julia.** The language has whole numbers of 8 and 16 bits, floats with the bits of Julia, characters and symbols. A function has
default values of its positional arguments and keyword arguments, and a new default value or a new keyword compiles no caller
([the-language-gets-the-values-of-julia.md](../../plan/pending/the-language-gets-the-values-of-julia.md), parts 1 to 5 of step 2, parts 1 to 4
of step 3 and part 1 of step 4).

**Abstract types.** The language has abstract types, `Any`, unions and `nothing`. A call with values of exact types gets the method that
accepts the fewest types, and the compiler selects it. A call with values of open types selects its method when the program runs, and the
record of a test names each such selection. `===` compares two values of open types. A struct has methods beside its default constructor,
and a call selects from both. A method that calls `new` stands inside its struct, as in Julia. `hasmethod` works, an edit that leaves two
methods without a winner gets a warning, and an instance holds values of open types
([a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md), parts 1 to 4 and
5.1 to 5.3 of step 2).

**The operations of a struct.** `a + b`, `grid[1, 2]`, `a == b` and `length(grid)` are calls of functions, and a program writes methods of them for its own structs, as in
Julia. An operation without an own method has the fallback of Julia, and two arrays compare their elements
([an-operation-is-a-call-of-a-function.md](../../plan/pending/an-operation-is-a-call-of-a-function.md), steps 1 and 2).

**Keywords and `invoke`.** A call with keywords selects its method when the program runs, by the types of its positional arguments, and
`invoke(f, Tuple{T}, x)` calls the method that the written types select, both as in Julia
([an-operation-is-a-call-of-a-function.md](../../plan/pending/an-operation-is-a-call-of-a-function.md), step 3).

**Two kinds of numbers.** `1.5 + 1` gives 2.5 and `1 == 1.0` is `true`. A field, an element of an array and a written result change a number into their type, with the bits of
Julia ([an-operation-is-a-call-of-a-function.md](../../plan/pending/an-operation-is-a-call-of-a-function.md), step 4).

**Type parameters.** `struct Box{T}`, `Box{Int}`, `function get_largest(items::Vector{T}) where {T}` and `function Box{T}(size::Int) where {T}` give the results of Julia. For a value of the
type `Any`, the run finds the types, selects the method and makes a type such as `Box{T}`. A call whose types do not fit in the method gives a warning at the edit
([a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md), parts 1 to 3 of step 4).

**Operations with open types.** `a + b`, `a < b`, `length(x)` and `items[1]` take values of the type `Any`, and the run selects the own method or the operation of
the language. A place with a type changes such a number too, and a function of the language is a value, as in `reduce(+, items)`. For a pair that Julia has and Giulia does not
have, the run stops and names the pair ([an-operation-is-a-call-of-a-function.md](../../plan/pending/an-operation-is-a-call-of-a-function.md), step 5).

**A print, and a number from a text.** `"$name: $(count + 1)"` and `string` give a text from plain values, `print` and `println` write it, and `parse` and `tryparse` read a number,
all as in Julia. A print of a test does not break the answer of the server, and the answers of `evaluate`, `explain` and `run` show it
([a-program-prints-values-and-reads-numbers.md](../../plan/done/a-program-prints-values-and-reads-numbers.md)).

**The report of a fault.** `giulia explain` names the first call that gives another value than in the last program where a test passed
([the-compiler-compiles-itself.md](../../plan/pending/the-compiler-compiles-itself.md), step 5).

**The tools of an agent.** The queries `uses`, `list`, `compare` and `show`, for a program or for what a definition reaches, the edits by text, the results of the tests in the answer of an
edit, the instances with their update, and code of an agent that reads and changes the program through the variable `program`
([the-tools-of-an-agent-are-functions.md](../../plan/done/the-tools-of-an-agent-are-functions.md)). In 100 runs of ten tasks in a program of 1.65 MB, agents solve each task with the
tools and with text files. With the tools, they need 42 % of the time and read 21 % more text.

**The conditions of a method.** A method says what it requires and what it provides. A broken condition ends the run, or a `catch` takes
it as a `ConditionError`. The reason of the run names the condition, the side that broke it and its values. A condition only reads, and the text of a condition or the option `--safety` sets one of three levels of
checks. An executable keeps the checks of its level, and the compiler checks the conditions of its own source
([a-method-says-what-it-requires-and-provides.md](../../plan/done/a-method-says-what-it-requires-and-provides.md)).

**A server without Julia.** The server that agents use is a program of the language. A clone starts it from a seed, and each request has a process
of its own ([the-compiler-compiles-itself.md](../../plan/pending/the-compiler-compiles-itself.md), step 6;
[the-system-needs-no-julia.md](../../plan/pending/the-system-needs-no-julia.md), steps 1 to 4).

**The holders.** A process keeps the newest program of a branch in memory. It answers the reads of the branch itself, and each edit is a copy of it.
A process of a holder can end at each place: the agent gets one answer, and the store has the whole edit or nothing of it
([a-holder-keeps-the-program-of-a-branch.md](../../plan/done/a-holder-keeps-the-program-of-a-branch.md)).

**The memory of a run.** A run frees each page without a live value, moves the values of nearly empty pages, and gives pages back to the system.
`WeakRef(x)` names a value and does not keep it, as in Julia, and no caller copies the code of a function with `@noinline`
([the-program-gets-its-memory-back.md](../../plan/pending/the-program-gets-its-memory-back.md), steps 1 and 2, and part 1 of step 4).

**Exceptions.** `try`, `catch`, `finally`, `throw` and `rethrow()` work as in Julia, and `error` throws an `ErrorException`. Each fault of Julia throws the
exception of Julia, also a full stack, and a broken condition throws a `ConditionError`. An answer about a run that ended names each call that
waited, with its method and its expression
([the-program-gets-its-memory-back.md](../../plan/pending/the-program-gets-its-memory-back.md), parts 1 to 4 of step 3).

**An executable.** `giulia build` writes one file that runs a function of a program on a machine without Giulia, with only the code of a run
([a-program-becomes-an-executable.md](../../plan/pending/a-program-becomes-an-executable.md), steps 1 to 4;
[an-executable-carries-only-the-code-of-a-run.md](../../plan/done/an-executable-carries-only-the-code-of-a-run.md)).

**A program with a window.** A program has the forms of Julia for a C library such as SDL2: addresses, the names of the types of C, reads and writes of the memory of C, and `Ref`. A test
opens a window without a screen, and its pixels and its events are those of stock Julia ([a-program-opens-a-window.md](../../plan/done/a-program-opens-a-window.md)).

**Five forms for the JSON editor.** A closure can have default values, `length` counts the characters of a text, and `getfield`, `value isa T` and `S <: T` take a name or a type that
only the run knows. A list `[value]` takes a value of an open type, and a message about a call names the value that has the error
([five-forms-for-the-json-editor.md](../../plan/done/five-forms-for-the-json-editor.md)).

**The tests in many processes,** and the version of each C library in the store
([the-tests-run-in-many-processes.md](../../plan/done/the-tests-run-in-many-processes.md),
[the-store-keeps-the-version-of-each-library.md](../../plan/done/the-store-keeps-the-version-of-each-library.md)).

**Short tests before a land.** Each test file has a limit of 429 G instructions, and each random comparison has a short count for a land. GitHub runs all
test files for each land, and `main` takes only a commit that passed there. A job of each day checks the limits of the files. Each night, GitHub runs the random comparisons with many
rounds and the runs with faults, and a difference opens an issue. The limits of the jobs on GitHub are open
([the-tests-stay-short-and-github-does-the-heavy-work.md](../../plan/done/the-tests-stay-short-and-github-does-the-heavy-work.md),
[the-tests-have-a-limit-for-one-file-and-for-one-job.md](../../plan/pending/the-tests-have-a-limit-for-one-file-and-for-one-job.md)).

## The next goal

**The tests of the cells of the projectured editor run in Giulia.** A cell holds a value or a computation. When a value changes, each cell that read it computes again, and the
whole editor stands on this. This goal is reached since 2026-12-25: 87 of the 88 tests of the cells run in Giulia with the converted editor ([the plan of the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md)).
The last one waits for an own `getproperty` and for a type without its parameters as a value. The seven forms of Julia that the tests needed first are all on `main`:

| Form | Plan | State on 2026-12-25 |
| --- | --- | --- |
| `isdefined(cell, :value)` | [a-field-is-found-by-its-name.md](../../plan/pending/a-field-is-found-by-its-name.md), step 3 | on `main` |
| A `new` that leaves a field without a value | [a-field-is-found-by-its-name.md](../../plan/pending/a-field-is-found-by-its-name.md), step 7 | on `main` |
| `ismutable(value)` | [an-operation-is-a-call-of-a-function.md](../../plan/pending/an-operation-is-a-call-of-a-function.md), step 6 | on `main` |
| `isbits(value)` | [an-operation-is-a-call-of-a-function.md](../../plan/pending/an-operation-is-a-call-of-a-function.md), step 6 | on `main` |
| The functions of arrays: `isempty`, `eachindex`, `in`, `any`, `foreach`, `findfirst`, `empty!`, `resize!` and `sort!` | [the-language-gets-the-values-of-julia.md](../../plan/pending/the-language-gets-the-values-of-julia.md), part 2 of step 5 | on `main` |
| `IdSet` | [the-program-gets-its-memory-back.md](../../plan/pending/the-program-gets-its-memory-back.md), part 4 of step 4 | on `main` |
| A field that holds a type as a value, such as `cell_type::Type` | [a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md), part 4 of step 4 | on `main` |

For `convert(T, value)` and for a field with `@atomic`, the converter of the editor writes a form that Giulia has. This part of the converter is built. `@atomic` itself comes to the language with the threads.

A step of a plan that brings one of these forms goes before the other steps. After this goal comes the JSON editor.

## In work

Each line names the plan that carries it, and how far the plan is.

| What | Plan | How far |
| --- | --- | --- |
| An agent changes the compiler with `giulia set`, and the server takes it | [the-compiler-compiles-itself.md](../../plan/pending/the-compiler-compiles-itself.md) | 6 steps of 8. Step 7, the cycle of the compiler, waits for the plan without Julia. Step 8 is the proof. |
| The tests and the server without Julia | [the-system-needs-no-julia.md](../../plan/pending/the-system-needs-no-julia.md) | 4 steps of 6: the tests of the compiler run without Julia. Step 5, the tests of the server, has its design. |
| Exceptions, scoped values, dictionaries, the check before an update | [the-program-gets-its-memory-back.md](../../plan/pending/the-program-gets-its-memory-back.md) | 3 steps of 6: the probe, the search, and the check before an update; parts 1 to 4 of the 6 parts of step 3: `try`, `catch`, `finally`, `throw` and `rethrow()`, an exception for each fault of Julia, one for a full stack, and the list of the calls that waited; parts 1 to 4 of the 5 parts of step 4: `WeakRef`, `@noinline`, scoped values, own `hash` and `iterate`, pairs, `Dict`, `IdDict`, `Set` and `IdSet` |
| A call that selects its method in the run, closures, type parameters | [a-call-selects-its-method-when-the-program-runs.md](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) | step 1 of 6, the probe, and parts 1 to 5 of the six parts of step 2: abstract types, unions, `nothing`, the boxes, the selection of a method in the compiler, the calls that select when the program runs, the methods of a type, also inside their struct, `hasmethod`, the warning for two methods without a winner, an instance with open values, and the report of a fault with open values. Part 6, the random programs and the comparisons with stock Julia, is next. Parts 1 to 4 of the five parts of step 3: closures, functions as values, the call of a value, `value::Type`, the variables that a closure changes, and local functions. Part 5, the proof and the measures, is next. Part 1 of the six parts of step 4 gives the text of type parameters, of types in braces and of names for types, and part 2 gives the exact types, the exact codes of a method and the methods of a type in braces. Part 3 gives the general code of a method: a call selects a method with type parameters when the program runs, and the run makes types that no text of the program names; one point of it, the exact code in place of the general code, is open. Part 4, types and symbols that select a method: steps 4.1 to 4.3 and 4.7 to 4.10 are built, the last one with a fixed place for each field whose size does not depend on a type parameter. Steps 4.4 and 4.5 and the proof 4.6 are open. The exact codes for the types that the program names are step 1 of 4 in section 22: the language has the line `precompile(peek, (Cell{Any},))`, and it does not change the run yet. |
| Floats, characters, symbols, tuples, keywords, and a library in our own code | [the-language-gets-the-values-of-julia.md](../../plan/pending/the-language-gets-the-values-of-julia.md) | step 1 of 6, the probe; parts 1 to 5 of the 7 parts of step 2: whole numbers of 8 and 16 bits, floats, characters and symbols; parts 1 to 4 of step 3: default values and keywords. Tuples with a known number of parts and named tuples, which are the parts 6.1 and 6.3 of step 2, are done. The first half of part 6.2 is done: the tuples of each length and `(steps..., step)`. Its second half, a call that selects by the types in a tuple, waits for the type parameters, which are step 4 of the plan of the calls. The two rows of step 3 that need tuples of each length have a design. Steps 4 and 5, texts, lists from a rule, print and the library, have a design. Parts 1 and 4 of the 5 parts of step 4 are done. Part 4 is the print with own methods of `show`. Part 1 is `T[a, b]`, `end` in an index, a loop with a step, `Vector{T}(undef, count)`, `"""…"""`, and the abstract types above the numbers, the texts and the characters. Part 1 of the 3 parts of step 5 is done: the library as a program of its own, with 29 functions for texts and numbers ([library.md](../package/library/library.md)). 40 functions of part 2, for arrays and for the order, are written and compared in stock Julia, and wait for the language. |
| An operation is a call of a function: brackets and operations of a struct, operations with values of open types, the conversion of numbers, calls with keywords that select their method when the program runs, `invoke`, and questions about types | [an-operation-is-a-call-of-a-function.md](../../plan/pending/an-operation-is-a-call-of-a-function.md) | 6 steps of 7: the probe; the brackets and operations of a struct with values of exact types, such as `grid[1, 2]` and an own `==`; the calls with keywords that select their method when the program runs, with `invoke`; two kinds of numbers in one operation or place; and the operations with values of open types, also a function of the language as a value, such as `reduce(+, items)`; and the questions about types, such as `supertype(T)`, `S <: T` and `subtypes(T)`. Open is the last proof with the measures. |
| Tasks, files, processes and threads, with deterministic tests | [a-program-has-tasks-files-and-processes.md](../../plan/pending/a-program-has-tasks-files-and-processes.md) | steps 1 to 3 of 7: the probe, tests that give the same result each time, files that stay open, and the tasks on one thread with `@async`, locks, conditions, events, timers and channels for each value. Ctrl-C stops a program at a check. |
| The editor as an executable | [a-program-becomes-an-executable.md](../../plan/pending/a-program-becomes-an-executable.md) | 4 steps of 5. The last one waits for the plans of the language. |

## Next

These plans have the approval of the owner, and only their probe or no step is done:

| What | Plan | How far |
| --- | --- | --- |
| A field that is found by its name on a value of an open type | [a-field-is-found-by-its-name.md](../../plan/pending/a-field-is-found-by-its-name.md) | 2 steps of 6: the probe, and the open uses with the `FieldError` and the record of the tests |
| Macros, as a program of their own | [the-macros-are-a-program-of-their-own.md](../../plan/pending/the-macros-are-a-program-of-their-own.md) | 2 steps of 6: the probe, and the forms of a macro, its calls and a `quote`, with the parser as a function for a program |
| The summary of a method holds its facts: termination, writes, faults, the same result, effects, allocation, bounds, shared state, invariants and a fresh result | [the-summary-of-a-method-holds-its-facts.md](../../plan/pending/the-summary-of-a-method-holds-its-facts.md) | 9 steps of 12: what a method writes, no effect outside of the program, the declared writes, the end of a method, the same result each time, the exceptions that can leave a method, whether a method makes or keeps a value, a fresh result, and the condition of a struct |
| Named sets of restrictions, which a function or one method of it keeps: an edit that leaves the set is an error, and a function that comes in as an argument must keep the set too | [a-function-keeps-a-set-of-restrictions.md](../../plan/pending/a-function-keeps-a-set-of-restrictions.md) | 3 steps of 4: a method, a function, a condition and a test keep a set, and each edit that leaves the set is an error. An argument that is a function comes next. |
| A part of a program can run without a search: an arena has memory of its own, which one task at a time enters, and `Owned` and `Counted` values have a known end. | [a-part-of-a-program-runs-without-a-search.md](../../plan/pending/a-part-of-a-program-runs-without-a-search.md) | 1 step of 6, the probe. The owner dropped the early release of values, because its facts cost more than the searches. The other steps wait for the JSON editor. Step 7, the open arenas for a piece of work that reads the rest of the program, also waits for the divided check of the check on all processors. |
| One program gives the same answers in each store, whatever random numbers its things have: the compiler names all methods that a call waits for, and each method of a group that calls itself gets the error | [the-compiler-names-all-and-never-picks-one.md](../../plan/pending/the-compiler-names-all-and-never-picks-one.md) | no step of 3. Step 1, the probe, waits for nothing. Step 2 waits for part 6 of step 2 of the plan of the calls. |
| A struct is a function, `(limit::AtLeast)(value)`; the short forms `==(x)`, `!test` and `f ∘ g` as code of the library; and `popfirst!` in the same time for each length | [a-struct-is-a-function-and-a-list-drops-its-first-item.md](../../plan/pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md) | 2 steps of 3: `popfirst!` is a function of the language, and the other items stay at their places; and a struct with a method `(limit::AtLeast)(value)` is a function, as in Julia. Step 3 waits for the type parameters, step 4 of the plan of the calls. |
| A store takes a new version of Giulia: the tables with the data that somebody made only grow, a server skips and keeps what it does not know, and a new server comes only by a word and has a way back | [a-store-takes-a-new-version-of-giulia.md](../../plan/pending/a-store-takes-a-new-version-of-giulia.md) | 1 step of 3, the two kinds of tables. The owner put step 2 off on 2026-12-24. |
| Two stores copy the versions of a program directly: a name of a version that is equal in each store, an identifier of a store in the small number of a thing, and a copy that only adds | [a-store-copies-the-versions-of-another-store.md](../../plan/pending/a-store-copies-the-versions-of-another-store.md) | 1 step of 6, the probe. It found that a merge could start from a wrong version, and the design has nine corrections. Step 2, the identifier of a store, is in work: the owner decided on 2026-12-25 that it does not wait for the plan of a new version. |
| A merge brings single definitions from another branch, and notes the origin of each one, so a fix can go back into a library without the rest of a program | [a-merge-brings-single-definitions.md](../../plan/pending/a-merge-brings-single-definitions.md) | 5 steps of 6. The probe found that a merge can start from a wrong version after a `collect`, and the design has six corrections. `giulia merge alice main --only wrap` brings one function, notes its origin, and the next merge of this function asks nothing. The answer names what is missing, `--with-used` brings it, and `--known` brings a fix back into a library. The file `origins` in git tells another clone where each definition came from. Step 5, the proof and the measures, is done. Step 6 waits for step 4 of the plan of the copy between two stores. |
| A team has a common program: the store commits each move to a git branch, a branch declares what its tests must show, and a member asks the store of the team for a merge | [a-team-has-a-common-program.md](../../plan/pending/a-team-has-a-common-program.md) | 3 steps of 6: the probe, the git branch that follows, and the setting `tests`. After `giulia branch-settings main git=/srv/shop.git:main:program`, each move of `main` gives one commit with the text of `--message`, also when git or the server stops at a random time. After `giulia branch-settings main tests=no-worse`, `main` gets no program in which a test or a definition is broken that was good before. The probe found that none of 2,974 tests has two outcomes, and that the last one of ten members waits 0.2 s for a small edit and 5 s for one that compiles 1,000 functions. Steps 4 and 5 wait for steps 4 and 5 of the plan of the copy between two stores. |
| The test results go with a version: a store uses the results of a store that a person names, so `giulia test` of a copied version needs no compile and no run, and an agent can run a test again | [the-test-results-go-with-a-version.md](../../plan/pending/the-test-results-go-with-a-version.md) | 3 steps of 5: the probe; `giulia test main --again`, which runs a test although its result is there and names each result that was wrong; and the key of a result, which holds on each kind of processor, but not when a C function gets or gives a float. 5,994 calls gave the same results on four kinds of processors, and the first `giulia test` of 2,000 tests needs 0.8 s in place of 70 s. The design has six corrections. Steps 4 and 5 wait for steps 4 and 5 of the plan of the copy between two stores. |
| A live program keeps its data when its structs change: the system copies each field that stayed, the agent writes an expression for the rest, and a program that a person starts is an instance | [a-live-program-takes-a-changed-struct.md](../../plan/pending/a-live-program-takes-a-changed-struct.md) | 1 step of 7, the probe. The program stands still for 121 ms while 10,160 values of the editor get their new fields, and 46 of 50 real changes need no ordinary code. The program closes its window before the system copies it, and opens it again after it. Steps 2 to 7 wait for steps of the plans of the calls, the memory and the tasks. |
| An agent works on a copy of a live program: a try, a question, many versions, and the way back, in which the two processes change places | [an-agent-works-on-a-copy-of-a-live-program.md](../../plan/pending/an-agent-works-on-a-copy-of-a-live-program.md) | 3 steps of 6. An agent copies an instance in about 10 ms, with `copy-instance`, gives the copy the program of another branch, and lets the two change places in about 1 ms, with `exchange-instances`. The probe: a copy with the values of the editor adds 9 to 59 MB when a part of the documents changes, and up to 356 MB when all of them change. A window opens in a copy when the program closed its own before the copy. Steps 4 and 5 wait for the instances with tasks and for steps of the plan of the changed structs. |
| A table of the measures, programs that stock Julia runs too, a guard before each land and a guard of each day, and rounds until the system is as good as Julia | [the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) | 4 steps of 7. Step 5 is in work: the guard before a land works, and its proof is open. |
| A loop over an array is as fast as in Julia: the check of the index and the read of the array happen one time for each block of 1,024 passes, with the same results and the same errors | [a-loop-over-an-array-is-as-fast-as-in-julia.md](../../plan/pending/a-loop-over-an-array-is-as-fast-as-in-julia.md) | no step of 4. Approved on 2026-12-25. Step 1, the probe, can start, because the general codes are on `main`. The build waits for the shared entry of repairs. |
| The value of a keyword has an exact type, as in Julia, so a sort with `by` or `lt` needs a third of its instructions when the function names its types | [the-value-of-a-keyword-has-an-exact-type.md](../../plan/pending/the-value-of-a-keyword-has-an-exact-type.md) | no step of 3, and not approved. The cause and the numbers are there. It waits for the exact codes of each method. |
| An executable has only the methods that its values can reach: `giulia build` leaves out a method when the program makes no value of a type that the method takes | [an-executable-has-only-the-methods-that-its-values-can-reach.md](../../plan/pending/an-executable-has-only-the-methods-that-its-values-can-reach.md) | 2 steps of 3: the probe, and the build that leaves the methods out. Step 3, the guard of the sizes, is open. |
| A profile names the methods that need the time and the memory of a program, and the calls that lead to them | [a-profile-names-the-functions-that-cost-time-and-memory.md](../../plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md) | 2 steps of 6: the probe, and `giulia profile` for the time of a function. The memory, an executable, the server, and the expression inside of a method are open. |
| A program runs new code in its own process, as `eval` does in Julia: the compiler is in the executable, it reads the store beside it, and a hook of the program is called while the code runs | [a-program-runs-new-code-in-its-own-process.md](../../plan/pending/a-program-runs-new-code-in-its-own-process.md) | no step of 6 on `main`. Approved on 2026-12-28. Steps 1 to 3 are built on a branch. |
| A program changes itself while it runs: an executable takes new and changed definitions, and keeps its data, its tasks and its window | [a-program-changes-itself.md](../../plan/pending/a-program-changes-itself.md) | 2 steps of 5. Approved on 2026-12-30. Steps 3 and 4, a change in ProjecturEd and the functions for an agent, are in work. |
| A program gets the text of code as a person wrote it: `x += 1`, the short form of a function, and the comments; a statement that Giulia does not know stays as its text | [parse-code-gives-the-text-as-it-was-written.md](../../plan/pending/parse-code-gives-the-text-as-it-was-written.md) | no step of 4. Approved on 2026-12-29. Step 1 is in work. |
| The second request for the same test of a program with 123,000 functions needs about 2 s in place of 10 to 16 s: the process that made the plan of the test stays as the holder of the program, with a limit for its memory | [the-holder-keeps-the-answers-of-a-test-request.md](../../plan/pending/the-holder-keeps-the-answers-of-a-test-request.md) | no step of 3 on `main`. The owner approved the build on 2026-12-29, with a limit of 2 GB. Step 2 is in work. |

## The order

The five plans of the language serve one goal: the port of the projectured editor to Giulia
([the plan of the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md)). Each plan names the steps of the other plans that
its steps need. The plan of the compiler and the plan of the system without Julia serve the second goal: the system is developed in itself.

[The roadmap](../../plan/pending/the-roadmap.md) puts the work into nine stages, which stand in three lines. The owner approved them on 2026-12-19
and 2026-12-20, and took stage 3 out on 2026-12-22: the run process stays in C. A plain part of it, such as the print, moves into Giulia when a step of a plan changes this part
([the rule](../../plan/pending/the-roadmap.md#54-the-run-process)).

| Stages | At their end |
| --- | --- |
| 1 and 2 | Agents develop the compiler and the server through the server. |
| 4 to 6 | A live program takes an update and keeps its state, and the editor is developed from within. |
| 7 to 10 | Two stores share their programs, and no copy changes what it copies. |

Each stage has its plans.

Five plans about the memory and the processors want to remove the same time, and other plans change the same files.
[Section 7.1 of the roadmap](../../plan/pending/the-roadmap.md#71-the-plans-that-work-on-the-same-parts) has the rules that the owner approved for them on 2026-12-27.

Git stays the text form of a program, and a second way between two stores.

## What no plan covers yet

- Another system than Linux, and another processor than x86-64.
- The exchange of programs with the public: a place where a person finds a library, a proof of who made a version, and protection.
- The disk space of a store, which nobody measured.
- The simulation IDE, which stage 6 of the roadmap names after the editor.
- The parts of the run process that stay in C: the memory with its search, the tasks, the exceptions and the start ([the reasons](../../plan/pending/the-roadmap.md#54-the-run-process)).
