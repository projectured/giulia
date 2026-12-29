# The state of the work

> **Kind:** what · **For:** developer · **Status:** current · **Stands on:** [plan-map.md](plan-map.md), [delivery-roadmap.md](delivery-roadmap.md)

This document says what the coordinator of the agents must know to go on: which branch lands next, which branches are in work, which faults are open, and which numbers are free. It has the
state of 2026-12-29, 16:43. [The plan map](plan-map.md) has the state of each plan, and
[the areas of the work](../guide/work-areas.md) say what the coordinator and each other agent do.

**How it stays right:** the coordinator changes it when something lands, starts, or gets an answer, and commits it on the branch `plan-map`. It goes to `main` together with the plan map. So the newest
one is on the branch `plan-map` of the computer of the owner. A line whose work is done goes away: the plans and the commits hold the history.

## The next lands

One branch lands after the other. Each one gets the merge with `main` when its turn comes, then one seed, its near tests, all kinds of comparisons, and one exact run alone. The coordinator checks
it and gives the sign.

| Place | Branch | Session | What it brings | What it waits for |
| --- | --- | --- | --- | --- |
| 7 | `connections-and-watches` | Giulia tasks | connections through a port or a path, watched folders, a faster pipe, the names of a program in one piece, and the repairs of the faults 303, 304 and 309 | the repair of one new test that can fail by chance: a program that ends before it reads its input. Then it lands with the word of the owner |
| 8 | `common-land-with-six-gaps` | Giulia macro | steps 1 to 3 of the written text of code, the short forms of `simple-spellings`, and the repairs of the faults 288, 289, 291, 292, 293, 296, 297, 298, 300, 306, 310, 311 and 314 | place 7, and then one seed |
| 9 | `functions-for-json` | Giulia converter | nine functions of the library for the package JSON, and a longer `resize!` | place 7, because both give numbers to functions of the library |
| 10 | `holder-answers` | Giulia optimization | the same test again needs about 2 s in place of 10 to 16 s in a program with 123,000 functions | place 8, one seed, and a word of the owner |

`functions-and-keywords` was place 1, and it landed on 2026-12-28. `macro-forms-next` was place 2, and it landed on 2026-12-29 at 10:05. `tests-after-a-change` was place 3, and it landed on 2026-12-29 at 11:08. Place 4, `lists-and-log` with five branches, landed on 2026-12-29 at 11:34. `random-programs-and-tuples`, which changes only tests, landed on 2026-12-29 at 13:52. Its first run was red by the chance of fault 300. Place 5, `time-limit-sets-a-mark` with `store-without-order`, landed on 2026-12-29 at 16:28 in one run with place 6, `six-gaps`. Before that, its list of questions held each question many times, and a first request of a new compiler needed 3.0 GB in place of 1.3 GB for the whole editor. Two repairs of the lists took this away. `four-false-alarms` landed at 15:27. Each land starts from the joined commit of the place before it, and does not wait until that one is on `main`.

**Losses that the owner accepted for these lands,** against the record on `main`. A larger one is a new question.

| Branch | Row | Loss |
| --- | --- | --- |
| `library-log` | the load of the library into a new store, and the first edit there | 4.8 % and 2.4 % |

## The branches in work

The owner approved the work on these branches. Each land still needs its own word.

| Branch | Session | What it does | State |
| --- | --- | --- | --- |
| `open-arenas` | Giulia memory management | a block with a memory of its own. The compiler needs 8.5 % fewer instructions for its own source, and the first check of the whole editor 1.69 GB in place of 2.20 GB | built and proved. It merges `main` now, and then the question for its land comes |
| `live-values` | Giulia memory profiler | `giulia profile --live`: the values that stay alive, and what holds them | at a safe point: committed, and its near tests pass. With a seed of its own, `CloneTest` needs 96 % of its limit. It merges `main` now, makes its seed and runs the kinds of comparisons. Its land needs a word of the owner. |
| `compiler-says-what-it-needs` | Giulia facts | step 4 of [the options decide the code](../../plan/pending/the-options-decide-the-code-and-the-facts-make-it-faster.md): `requires`, `provides`, `maintains` and `keeps` in the source of the compiler | The words are in the source of about 114 methods. The owner accepted the price on 2026-12-29: a compile of the compiler needs 20.1 billion instructions in place of 17.0, one edit 81 ms in place of 76, and the finished compiler at most 1.7 % more. It merges `main` now, because place 5 is there. Its land needs a word of the owner. One check of today gets lost, and the owner agreed to that on 2026-12-29, with no extra option. Two lists have one array, the method shortens it through one list and reads it through the other, and the method also has a call that only the run selects. Then `main` names the fault, and the branch does not. |
| `holder-answers` | Giulia optimization | step 2 of [the kept answers of a test request](../../plan/pending/the-holder-keeps-the-answers-of-a-test-request.md): the plan of the same test needs 0.4 s in place of 9 s, and the plan of all platform tests 1.5 s in place of 18 s | built, and `HolderTest` passes. The server process grows from 738 to 1,254 MB after one test, and to 1,678 MB after all. The owner approved a limit of 2 GB on 2026-12-29. In the store with 123,000 functions, the same test again needs 1.9 to 2.4 s in place of 9.6 to 15.8 s, and the owner accepted a goal of 2.5 s. 84 rounds of 16 comparisons have no difference. It lands after the common land, with its own seed, and the land needs a word of the owner |
| `exact-codes-for-each-method` | Giulia type parameters | exact machine code for each method, without a mark in the text | a key press needs 8 to 14 % fewer instructions, but the small edits need 3 to 11 % more. It goes on after the repair of the faults 293 and 292. |
| `simple-spellings` | Giulia compatibility | `x += 1`, `f(x) = …` and a `break` out of two loops | built. The owner accepted rows that are up to about 3 % worse, and it is a part of place 8. |
| `missing-and-empty-union` | Giulia text and number | `missing` and `Union{}` | built, and its near tests pass with the `main` of 2026-12-29. Its place is after `simple-spellings`. The question for the land has three rules of the language, and one of them refuses a correct program that `main` accepts. It comes with the new measures. |
| `argument-keys` | Giulia cells test | types of an argument that select a method by its key | built; no place yet |
| `new-code-in-a-program` | Giulia executable | steps 1 to 3 of [new code in a program](../../plan/pending/a-program-runs-new-code-in-its-own-process.md) | A program runs a new expression with given values: `run_code(parse_code("principal * rate / 12"), (; principal = 1000.0, rate = 0.06))`. The types are checked before the code runs. Next come the names of the compiler apart from those of the program, functions as values, and the stop of a run. |
| `number-in-a-type` | Giulia text and number | step 1 of [the matrices](../../plan/pending/a-matrix-is-a-type-of-the-library.md): a number as a type parameter, such as `Point{2,Int}` | in work since 2026-12-29 |
| `rules-without-brackets` | Giulia ranges and lists | `sum(x * x for x in items)`, and the repairs of the faults 308, 312 and 313 | built. Random lists are compared with Julia now. `Tuple(rule)` and a rule before `...` come next, with the word of the owner. It gets its seed after place 8, and the land needs a word of the owner. |
| `server-tests-frame` | Giulia bootstrap | tests of the server that are written in Giulia, for [the system needs no Julia](../../plan/pending/the-system-needs-no-julia.md) | A test starts a whole server in 10 ms. The repair of the fault 314 goes into place 8 alone. |
| `fault-315` | Giulia compiler parallelism | the repair of the fault 315, and then step 2 of [the tests that make only the code that they call](../../plan/pending/a-test-makes-only-the-machine-code-that-it-calls.md), behind a setting of the tests of Giulia | approved on 2026-12-29 for a branch |
| no name yet | Giulia server faults | the repairs of the faults 301, 302 and 299 | approved on 2026-12-29 for a branch |
| `values-of-blocks` | Giulia compatibility | steps 3 and 2 of [the simple forms](../../plan/pending/a-program-keeps-the-simple-forms-of-julia.md): `a ? b : c`, `begin` and `if` as a value, and then a function without `return` | in work. The owner decides about the machine code of step 2 with an example and numbers. |
| `dates` | Giulia converter | dates and times in the library: `Date`, `DateTime`, periods and `format`. Then the converter gets the rule for definitions in a loop with `@eval`. | approved on 2026-12-29 for a branch. It stands on `functions-for-json`. |
| no branch yet | Giulia compatibility | steps 2 and 3 of [the simple forms](../../plan/pending/a-program-keeps-the-simple-forms-of-julia.md): the last value of a function is its result, and `a ? b : c` | approved on 2026-12-29 |
| no branch yet | Giulia converter | a small part of the library for dates, and a rule of the converter for definitions in a loop | approved on 2026-12-29. The parts for JSON land first. |
| `connections-and-watches` | Giulia tasks | parts 3 and 4 of step 4 of [the tasks, files and processes](../../plan/pending/a-program-has-tasks-files-and-processes.md): connections, and `FolderMonitor`, which tells a program that a file in a folder changed. ProjecturEd needs the connections for the server that gives its tools to an agent, and ten of its test sets wait for the folders. | ready. All folders that a program watches share one open file. The files of the programs are 1.2 to 1.6 % larger. |
| `statements-in-a-text` and `written-tree` | Giulia macro | steps 1 to 3 of [the written text of code](../../plan/pending/parse-code-gives-the-text-as-it-was-written.md): a text with more than one statement, `print_code`, and `parse_written_code`, which keeps the comments and the layout | built. The owner approved the land with the common land of place 8. |
| `uses-in-general-codes`, `hidden-field-uses`, `own-round` | Giulia type parameters, Giulia CI | the repairs of the faults 293, 292, 306 and 311, and two comparisons that find the fault 293 again | built and approved. They are a part of place 8. |
| `callers-of-constructors` | Giulia server faults | the repair of the faults 291 and 289 | built and approved. It is a part of place 8. |
| `faults-296-300` | Giulia server faults | the repair of the faults 300, 296, 298 and 297. For 297, the default constructor takes part in the selection as in Julia, and a rule of the language changes. | built, and a trial with place 8 is green. All four are a part of place 8, with the word of the owner. |

## The branches at rest

Work on them stopped on 2026-12-25, because the editor goes first. Each one needs a merge with the `main` of today, and then its checks again.

| Branch | Session | What it holds | Land |
| --- | --- | --- | --- |
| `third-shared-entry` | Giulia team | step 2 of [the copy between two stores](../../plan/pending/a-store-copies-the-versions-of-another-store.md), short answers of `compare`, and repairs of seven faults | approved on 2026-12-25. Its place is after place 5, because the editor and its speed go first. It has conflicts with `main` in 26 files. First, the test of each fault runs on `main`, and a part that `main` does not need goes away. |
| `old-value-list` | Giulia update struct | step 3 of [a changed struct in a live program](../../plan/pending/a-live-program-takes-a-changed-struct.md): the list of old values, and the repair of fault 118 | approved on 2026-12-25. Its place is after `third-shared-entry`. |
| `function-values` | Giulia restrictions | the repairs of the faults 97, 100 and 119 | no word yet |
| `function-argument-sets` | Giulia restrictions | step 3 of [the restrictions of a function](../../plan/pending/a-function-keeps-a-set-of-restrictions.md); it holds two commits of `function-values` | not finished |
| `names-all-probe` | Giulia server faults | the probe of [the compiler names all reasons](../../plan/pending/the-compiler-names-all-and-never-picks-one.md) | not finished |
| `simple-code-probe` | no session | shorter code of the compiler and the server | not finished |
| `scoped-value-check` | no session | more random programs for the check of the scoped values | not finished |

## The order since 2026-12-29

The owner wants a more complete executable of ProjecturEd first. The 19 processors that the agents share are the limit. So:

1. **`connections-and-watches` lands first,** and then the places after it. Their long runs go in the order of the places, one at a time for each session.
2. **The tests of ProjecturEd that can not run yet** come next: the written text of code, new code in a program, and the converter for quoted code, for the list of the loaded packages, and for a module as a value.
3. **The requests of the whole editor get faster:** the kept answers of a test, tests that make only the code that they call, and a build that copies what did not change.
4. **These stop at a safe point,** because they change the code of the places 4 and 5: `exact-codes-for-each-method`, `live-values`, `compiler-says-what-it-needs`, `open-arenas`.
5. **All other branches wait.** They bring nothing that the executable needs now.

## Proposals that wait for the owner

- **A type as a function,** `type(value)` for a type that only the run knows: step 4.5 of
  [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md). 31 replacements of the converter exist only for it.
- **The repairs of the open faults** below. None starts without a word.
- **One run of the programs of the Adversary.** The branch `adversarial-faults-tuples` has 114 programs, and each one shows one fault. Nobody ran them on the `main` of today, so a fault in the
  list below can be gone. One run makes the list exact.
- **The limits of the tests that hold the whole compiler.** With the search for free memory of today, the four files need 2,766 to 2,938 MB. So their limits of 5,000 and 4,500 MB can go back to the common 3,500 MB, when the places 3 to 5 are on `main` and give the same numbers.
- **The speedup for real commits:** row 5 of [the numbers in the roadmap](../../plan/pending/the-roadmap.md#72-the-numbers-come-next). It starts when the whole program and its tests run in Giulia.
- **The exact comparison** of ProjecturEd in Giulia and in Julia. It waits until the numbers of both are close.

## The open faults

This list comes from the notes of the sessions. A commit or a test proves each repair that it names. "Open" says that no repair was found, and not that somebody tried the fault again today.
A file name is a program in the folder `test/adversarial/` of the branch `adversarial-faults-tuples`, which is on the computer of the owner.

**The repair exists, and it is not on `main`:**

| Faults | The repair is on | It comes with |
| --- | --- | --- |
| 225, 226, 228, 229, 310 | `simple-spellings` | the common land of "Giulia macro". Fault 310 is a list such as `Int[x for x in f(begin … end)]`: behind the `for`, the parser took `begin` for an index. |
| 91, 98, 101, 102, 107, 114, 117, and a clearer message for 106 | `third-shared-entry` | its land. Fault 270 is the same as 117. |
| 118 | `old-value-list` | its land |
| 97, 100, 119 | `function-values` | its land |

**A wrong result without an error.** These come first.

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 293 | `rename` or `set` of a field can miss a use, name no open use, and leave a program that stops with a `FieldError`. It happens when the use is in a method with a type parameter that a call selects while the program runs, and another call gives this method an exact code for another struct. `uses` misses the same place. A test that runs the method finds the error. The repair is on `uses-in-general-codes`. | a program of 20 lines from "Giulia CI"; `queries` with the seed 290822 |
| 308 | `sum` does not widen each small type of number as Julia does. `sum(Int16[30000, 30000])` gives -5536, and Julia gives 60000. `sum((-5, UInt8(3)))` gives 18446744073709551614, and Julia gives -2. `widen_number` in `sum.gl` has no method for `Int8`, `Int16` and `UInt16`. The repair is on `rules-without-brackets`. | five calls of "Giulia converter" |
| 313 | an empty list from a rule gets the type of its test: `[x for x in optional if 3 !== nothing]` for an empty `Vector{Union{Nothing,Int}}` gives a `Vector{Bool}`. A list with elements is right. The repair is on `rules-without-brackets`. | the random lists of "Giulia ranges and lists" |
| 303 | a program that gets its input from an `IOBuffer` gets no byte: ``read(pipeline(`cat`; stdin = IOBuffer("abc")), String)`` gives an empty text, and Julia gives "abc". The repair is on `connections-and-watches`. | the random comparison `commands` of "Giulia tasks" |
| 300 | a type with an open parameter can become a wrong type, by the chance of the numbers in a store: `fieldtype(get_part(make_open_couples(hide(Label(1))))::Type, :second)` stops with "a value of AbstractArray{Label} has no field second". The right type is `Couple{Label}`. Two of 60 seeds of the server show it, so `NewServerTest` can be red by chance. The repair is on `faults-296-300`: 0 of 60 seeds show it there. | the seed 31 of `make_seed_source`, with a script from "Giulia memory management" |
| 298 | a field `places::Dict{Int,Any}` keeps a `Dict{Int,Int}` when an own method of the struct makes the value, as in `Two() = Two(Dict{Int,Int}())`. A later `two.places[2] = "a"` then stops: "no method changes a value of String into Int64". A direct call `One(Dict{Int,Int}())` is right. The repair is on `faults-296-300`. | `test_an_empty_dictionary_from_a_constructor`, from "Giulia converter 2" |
| 297 | a struct with one field `Vector{Any}` and an own method `Compound(operations...)`: `Compound(Move[...])` selects the own method, and Julia selects the default constructor, which converts the list. The rule in `language.md` says that an own method comes first. The repair is on `faults-296-300`. | a program of 17 lines from "Giulia converter 2". Five chart sets of ProjecturEd stop because of it. |
| 105 | after an `update`, `evaluate` can read a type that the instance keeps with the layout of another one | |
| 109 | a closure is not `===` to itself when two codes of its method made it | `ClosureOfTwoCodes.jl` |
| 210 | a saved program that is loaded again can have an open name where the number of a field was | the random comparisons of a night |
| 131 | a field `Union{Integer,T}` that gets `2.0` throws a `MethodError`. Julia changes the number to `2`. | `NumberInUnionOfParameter.jl` |
| 181 | `Ref{Any}()` throws. Julia makes an empty reference. | |
| 103, 163, 265 | the exception has another type or another place than in Julia | `BoundsErrorOfParts.jl`, `OwnConvertOfValues.jl` |
| 288 | the printer leaves a line that is longer than the limit in a quote `:(const Entry = ScopedValue($c))`. 1 text of 4,200 shows it. "Giulia macro" writes the plan of its repair. | the text is in the messages of "Giulia ranges and lists" |
| 121, 125 | a name or a text in an error message is not the one of Julia | `IndexTextWithOwnShow.jl` |
| 306 | an own method of `round` with other keywords, `Base.round(value::Box; places::Int = 1)`, gets the false error "takes only the keyword `digits` or `sigdigits`". It happens when another error hides the type of the value. The keyword `digits` with another type has the same fault. The repair is on `own-round`. | `own-errors` with the seeds 202612290297, 202612280011 and 202612280722 |
| 311 | a line `precompile` gets a wrong warning when another function has an error: the search for the code of the run takes a code that only waits as a code that stops. The repair is on `own-round`. | `own-errors` with the seed 202612301106 |

**A crash, or a stop of the server or the compiler.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 309 | an executable ends with the exit code 100 when it makes the text of a `TaskFailedException`: "a text needs a method or a type that has no name in the program". A `catch` does not see it. An instance prints the right text. The repair is on `connections-and-watches`. | `println(sprint(showerror, exception))` after `wait(schedule(Task(fail_now)))` |
| 314 | `delete` of a macro call, or an edit that takes things out of the call, answers "a fault in the server: the content of a thing is not one definition". It happens only with `GIULIA_HOLDERS=0`; six cases with the usual settings do not show it. The repair is a part of place 8. | `MacroServerTest.jl` with `GIULIA_HOLDERS=0` |
| 315 | two compile processes can take the same function from their common list, and both make its machine code. No result is wrong. The whole ProjecturEd makes 858 of 154,642 codes two times, 5.8 s of 759 s of the processor. A move of the place in a common file is not one step on this Linux. | the first `set` of the whole ProjecturEd, from "Giulia compiler parallelism" |
| 124 | `IOContext(io, :compact => true)` with an `io` without a type ends in the server, and the edit is lost | `ContextOfOpenOutput.jl` |
| 183 | two abstract types that are each other's supertype can use the whole stack of the compiler | |
| 186 | `explain … --facts` for one method of a large program ends in the server | |
| 189, 207 | an instance without a backup can end after a request that went over its time limit. The repair of 262 changed this part and is on `main`, so try both again. | `TimeLimitInsideSearch.jl` |
| 201 | the loop `1:fieldcount(typeof(value))` for a value without fields ends in the server | |
| 289 | a constant whose value gives a closure to a method with a type parameter cannot leave the program, and the server stops: "the index 1 is outside, the number of elements is 0". A `giulia delete` of the constant shows it too. The repair is on `callers-of-constructors`. | a test in `ComputedConstantServerTest.jl` on the branch; the saved request of "Giulia converter 2" |
| 291 | all tests run while a method has an error, and a test reaches this method through a default constructor that the run selects: "the machine code has no function". The search for the tests that cannot run did not find the callers of such a constructor. The repair is on `callers-of-constructors`. | a test in `OperationServerTest.jl` on the branch |
| 296 | `set` ends in the server when a closure has a `deepcopy` of a struct and a call with a keyword: "the index 11 is outside, the number of elements is 10". One kernel test set of ProjecturEd has this, and the final count leaves it out. The repair is on `faults-296-300`. | a program of 18 lines from "Giulia converter 2" |
| 295 | the server in Julia stops with `KeyError: key "Closure " not found` when a closure with an error goes to a method with a type parameter. The server in Giulia gives the correct answer. | `const TABLE::Int = call_it(() -> missing_size)`, where `call_it(compute::F)::Int where {F}` calls `compute()` |
| 261 | a dictionary that gets a value of a wrong type can end the run, and no `catch` sees it | `DictionaryValueWithOtherType.jl` |
| 271 | `NamedTuple{(:a, :b)}((1, 2))` whose result nobody uses stops the compiler | |

**A program that Julia takes, and Giulia refuses.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 299 | `Pair{String,Function}["a" => (() -> 1)]`: a closure in a pair needs a written result type | a program from "Giulia converter 2" |
| 304 | `readlines(command)`, `eachline(command)` and `addenv(command, "A" => "x")` stop in an instance and in `giulia run` with the message of the limit 106. In an executable and in a test they work. The repair is on `connections-and-watches`. | ``join(readlines(`printf a`), ",")`` with `giulia evaluate`, from "Giulia tasks" |
| 147, 148 | a method with a parameter `Ptr{T}`, and `unsafe_convert(Type{Ptr{T}}, x)` in an open call | |
| 158 | `kind(a, b)` with a type in the variable `kind`: step 4.5 of the plan of the calls | |
| 195 | an edit that brings a missing type and its method again is refused | |
| 218 | an own method such as `Base.Float64(::S)` makes `isapprox` of the library report an error | |
| 219 | Giulia and Julia do not agree about three unusual texts | the random comparison `reader` |
| 236 | `giulia build` refuses a start function that ends with `return nothing` | |
| 252 | the result of a call can not be used when each method that fits always throws | |
| 263 | `Box{T}(value)` with a `T` that only the run knows, when a second method with one argument exists | |
| 266 | an open value for a field `AbstractVector`, when the program has its own `convert` for such types | `ConvertOfTheEditor.jl` |
| 273 | a constructor with a default value does not take the place of the shorter one | |
| 276 | the reader refuses `program. .. , slot` | |

**A message, a report or an order that is not right.** The program itself is right.

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 123, 247 | a message shows an internal name such as `~hjklq4avaq` or `%placed(…)`. 140 is the same as 123. | `InternalNameInExecutable.jl` |
| 156 | the server in Julia writes `NamedTuple{…}`, and the one in Giulia `@NamedTuple{…}` | a known cause of the random comparisons |
| 166 | an executable cuts a long message inside a character | `CutTextInExecutable.jl` |
| 167 | two messages do not say what to write | |
| 168 | `giulia profile --all` reports `unknown` for a function that only prints | |
| 292 | `uses` leaves out a line `precompile`. The search does not set a mark back, so an answer can depend on the question before it. It was seen only in programs with an error. The repair is on `uses-in-general-codes`. | `queries` with the seeds 290924, 291464, 291471 and 291487 |
| 301 | `uses` of one method leaves out a call with an error in a method with type parameters, when another definition calls this method. The guide says that such a call counts for every method. Only a program with an error shows it. | a program of 7 lines from "Giulia type parameters" |
| 302 | `explain <method> --facts` leaves out the general code of a method with a type parameter, when another call has an exact code. The general code can throw a `MethodError`, and the answer does not say it. | `pass(value::P) where {P}` that calls `wrap(value)`, from "Giulia type parameters" |
| 294 | `explain` says that no changed function made the difference, when a changed function took another count of random numbers or gave `Random.seed!` another number | a program of 10 lines from "Giulia CI"; `tasks` with the seeds 290062 and 290448 |
| 174, 175 | the count of the blocked functions, and a warning that does not come | `CountOfBlockedFunctions.jl`, `WarningForMethodsWithTypeParameter.jl` |
| 180, 196 | the lists of the open uses and of the callers are not exact after an edit | the random comparison `servers` |
| 182 | `set` shows no error for five forms that are missing, and the run stops there | |
| 202 | an exact code of a method has an error that the method does not have | |
| 211, 212 | `uses` leaves out a use of a field, and the caller of a condition | the random comparisons of a night |
| 213, 214 | a load or an edit gives two definitions in another order | the random comparisons of a night |
| 216 | the facts of methods that call each other depend on their names | a known cause of the random comparisons |
| 220 | a refused merge does not say why | |
| 253 | the reader takes `const (+) = 1` | |
| 312 | the reader takes `[1for x in items]`, and Julia wants a space before the `for`. The repair is on `rules-without-brackets`. | the random lists of "Giulia ranges and lists" |

**A cost, a test or a tool.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 171 | edits without a pause make the log file of a store larger and larger. Place 1 brings a repair for it, so try it again then. | `LogOfBusyStore.jl` |
| 185 | the internal checks stop at a program with a type error, and the answer is right | |
| 215 | an executable from before an edit does not come again with the same bytes | the random comparisons of a night |
| 280 | the comparison `program-merges` finds a wrong version of a part with the seed 1064. The cause is not known. | the random comparisons of a night |

**Not clear.** Each one needs a small program first: 164 (a stop in a check of a condition for a closure without arguments), 165 (`explain` shows `Val(:dark)` as `Val()`), 179 (the memory of the
server grows with each build of a whole program), 200 (a server reached 4 GB with questions about a large program), 227 (a new store blocks 30 functions and names no error).

**Known limits.** The documents name them, and no repair is planned: 106 (a run can not make the type of an array that no text of the program names), 162 (a kept type whose struct got another
number of parameters), 169 (a method that calls itself with deeper and deeper types).

## The next free numbers

A branch can hold a number that `main` does not have yet. So ask the coordinator for a number, and do not take one from `main`. The number 290 is used: it was an operator as the name of a field, and Giulia refuses that on purpose. The number 305 is kept for a red `NewServerTest` at GitHub, if its cause is not fault 300. The number 307 is used: it was a false alarm of the comparison `own-errors` with the seed 202612290529, and no fault of the compiler.

| Kind | Next free |
| --- | --- |
| fault | 316 |
| decision | 312 |
| kind of a question | 61 |
| kind of a node | 73 |
| entry of the machine | 188 |
| helper | 151 |

Two numbers of decisions change before their land, because `main` or another branch has them: 290 of `exact-codes-for-each-method` becomes 299, and 284 of `argument-keys` becomes 298. Decision 300 belongs to `compiler-says-what-it-needs`, and 304 to `live-values`. 306 is `connections-and-watches`: all monitors of a program share one open file. 307 is `rules-without-brackets`: a rule without brackets is a call of the library. 308 is `number-in-a-type`: a number as a type parameter of a struct. 309 and 310 belong to the tests that make only the code that they call. 311 is `rules-without-brackets` too: `...` takes each value that a `for` loop takes. The question kinds have owners too: 55 and 57 are on `main`, 56 is `open-arenas`, and 58 to 60 are `exact-codes-for-each-method`. The node kinds 70 and 71 are `lists-in-brackets`, and 72 is `simple-spellings`.
