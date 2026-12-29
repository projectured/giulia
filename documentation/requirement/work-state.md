# The state of the work

> **Kind:** what · **For:** developer · **Status:** current · **Stands on:** [plan-map.md](plan-map.md), [delivery-roadmap.md](delivery-roadmap.md)

This document says what the coordinator of the agents must know to go on: which branch lands next, which branches are in work, which faults are open, and which numbers are free. It has the
state of 2026-12-29, 20:34. [The plan map](plan-map.md) has the state of each plan, and
[the areas of the work](../guide/work-areas.md) say what the coordinator and each other agent do.

**How it stays right:** the coordinator changes it when something lands, starts, or gets an answer, and commits it on the branch `plan-map`. It goes to `main` together with the plan map. So the newest
one is on the branch `plan-map` of the computer of the owner. A line whose work is done goes away: the plans and the commits hold the history.

## The next lands

One branch lands after the other. Each one gets the merge with `main` when its turn comes, then one seed, its near tests, all kinds of comparisons, and one exact run alone. The coordinator checks
it and gives the sign.

| Place | Branch | Session | What it brings | What it waits for |
| --- | --- | --- | --- | --- |
| 10 | `server-tests-frame` | Giulia bootstrap | 338 tests of the server that are written in Giulia, with a limit of 1,200 G instructions for the file that runs them | a proof that one more search for free memory is the cause of two worse rows. The seed is made. |
| any | `documents-say-what-is` | Giulia adversarial | the documents say what is true today, and each open fault has one test file | its merge with `main`. It needs no seed. |
| 11 | `wrong-answers` | Giulia team | the repairs of the faults 91, 98, 101, 102, 117, 299, 301, 302, 315, 316, 317 and 321, and a clearer message for 106 | place 10, and then one seed. It has the word of the owner. |
| 12 | `late-code` | Giulia compiler parallelism | step 2 of [the tests that make only the code that they call](../../plan/pending/a-test-makes-only-the-machine-code-that-it-calls.md). It stays off until step 3. | place 11. The owner approved its land under conditions: all tests pass, the random comparisons show no difference, no measure is more than 2 % worse, and it refuses no correct program that `main` takes. |
| 13 | `language-joined`: `rules-without-brackets`, `unused-names`, `number-in-a-type`, `values-of-blocks`, `equal-closures` and `dates` | Giulia text and number | six language branches with one seed and one exact run | place 12. It has the same conditions as place 12. |
| 14 | `memory-joined`: `live-values`, `holder-answers`, `open-arenas` and `copies-give-memory-back` | Giulia memory profiler | the values that stay alive, the kept answers of a test, and a block with a memory of its own | place 13. It has the same conditions as place 12, and the owner accepted four larger sizes. |
| 15 | `compare-forms`, and after it `store-identifier` | Giulia team | short answers of `compare`, and then step 2 of [the copy between two stores](../../plan/pending/a-store-copies-the-versions-of-another-store.md) | place 14. Both have the word of the owner, when no row is more than 2 % worse. |

The places 1 to 9 landed on 2026-12-28 and 2026-12-29. Place 9 was the common land of "Giulia macro", at 20:33. Its first two runs at GitHub were red: the parser of the compiler counted a kept value two times, and the comparison `orders` had a gap. An approved land can start at GitHub directly behind another land that still runs.

**A trap at each merge:** git can solve a conflict with an older recorded resolution (`rerere`, one store for all worktrees), and then text goes away with no sign. So merge with `git -c rerere.enabled=false merge`.

**Losses that the owner accepted for these lands,** against the record on `main`. A larger one is a new question.

| Branch | Row | Loss |
| --- | --- | --- |
| `server-tests-frame` | the load of 10,000 functions into an empty store, and a build without an edit with 2,000 methods behind open calls | 4.8 % and 4.7 %, when the proof holds |
| `open-arenas` | the smallest executable, the same with `--small`, the machine code of the compiler, and the compiler as a file | 6.2 %, 5.7 %, 2.6 % and 2.1 % |

## The branches in work

The owner approved the work on these branches. Each land still needs its own word.

| Branch | Session | What it does | State |
| --- | --- | --- | --- |
| `open-arenas` | Giulia memory management | a block with a memory of its own. The compiler needs 8.5 % fewer instructions for its own source, and the first check of the whole editor 1.69 GB in place of 2.20 GB | built and proved. It is a part of place 14. With two small changes on top of it, the server needs at most 4.0 GB in place of 9.6 GB for the largest check of the whole ProjecturEd |
| `live-values` | Giulia memory profiler | `giulia profile --live`: the values that stay alive, and what holds them | built, and its near tests pass. It is a part of place 14. |
| `compiler-says-what-it-needs` | Giulia facts | step 4 of [the options decide the code](../../plan/pending/the-options-decide-the-code-and-the-facts-make-it-faster.md): `requires`, `provides`, `maintains` and `keeps` in the source of the compiler | The words are in the source of about 114 methods. The owner accepted the price on 2026-12-29: a compile of the compiler needs 20.1 billion instructions in place of 17.0, one edit 81 ms in place of 76, and the finished compiler at most 1.7 % more. It merges `main` now, because place 5 is there. Its land needs a word of the owner. One check of today gets lost, and the owner agreed to that on 2026-12-29, with no extra option. Two lists have one array, the method shortens it through one list and reads it through the other, and the method also has a call that only the run selects. Then `main` names the fault, and the branch does not. |
| `holder-answers` | Giulia optimization | step 2 of [the kept answers of a test request](../../plan/pending/the-holder-keeps-the-answers-of-a-test-request.md): the plan of the same test needs 0.4 s in place of 9 s, and the plan of all platform tests 1.5 s in place of 18 s | built, and `HolderTest` passes. The server process grows from 738 to 1,254 MB after one test, and to 1,678 MB after all. The owner approved a limit of 2 GB on 2026-12-29. In the store with 123,000 functions, the same test again needs 1.9 to 2.4 s in place of 9.6 to 15.8 s, and the owner accepted a goal of 2.5 s. 84 rounds of 16 comparisons have no difference. It is a part of place 14 |
| `exact-codes-for-each-method` | Giulia type parameters | exact machine code for each method, without a mark in the text | a key press needs 8 to 14 % fewer instructions, but the small edits need 3 to 11 % more. It goes on after the repair of the faults 293 and 292. |
| `missing-and-empty-union` | Giulia text and number | `missing` and `Union{}` | built, and its near tests pass with the `main` of 2026-12-29. The question for the land has three rules of the language, and one of them refuses a correct program that `main` accepts. It comes with the new measures. |
| `argument-keys` | Giulia cells test | types of an argument that select a method by its key | built; no place yet |
| `new-code-in-a-program` | Giulia executable | steps 1 to 3 of [new code in a program](../../plan/pending/a-program-runs-new-code-in-its-own-process.md) | A program runs a new expression with given values: `run_code(parse_code("principal * rate / 12"), (; principal = 1000.0, rate = 0.06))`. The types are checked before the code runs. Next come the names of the compiler apart from those of the program, functions as values, and the stop of a run. |
| `number-in-a-type` | Giulia text and number | step 1 of [the matrices](../../plan/pending/a-matrix-is-a-type-of-the-library.md): a number as a type parameter, such as `Point{2,Int}` | built, and random programs show no difference. `nameof`, `fieldnames` and eleven more questions also take a value whose type only the run knows, with the word of the owner. It is a part of place 13. |
| `rules-without-brackets`, and on top of it `unused-names` | Giulia ranges and lists | `sum(x * x for x in items)`, `Tuple(rule)`, a rule before `...`, and the repairs of the faults 308, 312 and 313. Then `_` as a name that nobody reads: in a loop, as an argument, in `_ = f(x)` and in `catch _` | the first branch is built, and 12,500 random comparisons show no difference. Both are a part of place 13. |
| `server-tests-rest` | Giulia bootstrap | the next tests of the server that are written in Giulia, for [the system needs no Julia](../../plan/pending/the-system-needs-no-julia.md) | in work, on top of place 10 |
| `late-code` | Giulia compiler parallelism | step 2, and then step 3, of [the tests that make only the code that they call](../../plan/pending/a-test-makes-only-the-machine-code-that-it-calls.md) | step 2 is place 12: the first edit of the whole ProjecturEd after a load needs 41 s of the processors in place of 455 s, 25 s on the clock in place of 165 s, and 4.0 GB in place of 7.5 GB. Each later run needs 4.0 s in place of 2.8 s, so step 3 starts with a measure of that. |
| `build-copies-parts` | Giulia optimization | step 2 of [a build copies what did not change](../../plan/pending/a-build-copies-what-did-not-change.md): a build keeps the names and the texts of its functions for the next build | built. A build with the kept texts gives the same bytes as a complete build in 635 random files and after 5 edits of the whole editor. The measure of the time comes next. |
| `equal-closures` | Giulia type parameters | the repair of the fault 109: two closures are equal when the place in the text, the used type parameters and the captured values are the same | approved on 2026-12-29 for a branch. `typeof` of a closure stops with a message where it cannot answer. It is a part of place 13. |
| `programs-proof` | Giulia tasks | the proof of step 4 of [the tasks, files and processes](../../plan/pending/a-program-has-tasks-files-and-processes.md) | in work |
| `values-of-blocks` | Giulia compatibility | steps 3 and 2 of [the simple forms](../../plan/pending/a-program-keeps-the-simple-forms-of-julia.md): `a ? b : c`, `begin` and `if` as a value, and then a function without `return` | in work. The owner decides about the machine code of step 2 with an example and numbers. Step 3 is a part of place 13. |
| `dates` | Giulia converter | dates and times in the library: `Date`, `DateTime`, periods and `format`. Then the converter gets the rule for definitions in a loop with `@eval`. | built: a small part of the library with its tests. It is a part of place 13. The rule of the converter is built too, and its land needs a word of the owner. |
| `missing-form-is-an-exception` | Giulia restrictions | a form that Giulia does not have yet becomes an exception in an executable. A `catch` can take it, and its text always goes to the error output | built, and its first tests pass. The land needs a word of the owner. |
| `callers-of-a-name` | Giulia operation functions | the repair of the fault 319 | written. The search for the callers in the whole ProjecturEd needs 0.9 s in place of 110 s, in a script that Julia runs. The land needs a word of the owner. |
| `dictionary-of-open-pairs` | Giulia cells test | `Dict(:width => 1, :title => "x")` is a `Dict{Symbol,Any}` | in work |
| `struct-with-its-own-type` | Giulia update struct | a `mutable struct` with a field of its own type | in work |

## The branches at rest

Work on them stopped on 2026-12-25, because the editor goes first. Each one needs a merge with the `main` of today, and then its checks again.

| Branch | Session | What it holds | Land |
| --- | --- | --- | --- |
| `old-value-list` | Giulia update struct | step 3 of [a changed struct in a live program](../../plan/pending/a-live-program-takes-a-changed-struct.md): the list of old values, and the repair of fault 118 | approved on 2026-12-25. Its place is after `store-identifier`. |
| `function-values` | Giulia restrictions | the repairs of the faults 97, 100 and 119 | no word yet |
| `function-argument-sets` | Giulia restrictions | step 3 of [the restrictions of a function](../../plan/pending/a-function-keeps-a-set-of-restrictions.md); it holds two commits of `function-values` | not finished |
| `names-all-probe` | Giulia server faults | the probe of [the compiler names all reasons](../../plan/pending/the-compiler-names-all-and-never-picks-one.md) | not finished |
| `simple-code-probe` | no session | shorter code of the compiler and the server | not finished |
| `scoped-value-check` | no session | more random programs for the check of the scoped values | not finished |

## The order since 2026-12-29

The owner wants a more complete executable of ProjecturEd first, with the assistant in it. The owner also said on 2026-12-29: more features of the language and a better converter make it easier to use other existing programs of Julia, and this does not have to reach all of them. The 19 processors that the agents share are the limit. So:

1. **The places 10 to 15 land one behind the other.** Their long runs go in the order of the places, one at a time for each session.
2. **The tests of ProjecturEd that can not run yet** come next: the written text of code, new code in a program, and the converter for quoted code, for the list of the loaded packages, and for a module as a value.
3. **The requests of the whole editor get faster:** the kept answers of a test, tests that make only the code that they call, and a build that copies what did not change.
4. **`exact-codes-for-each-method` and `compiler-says-what-it-needs` go on,** and their lands come after place 14.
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
| 91, 98, 101, 102, 117, 299, 301, 302, 315, 317, and a clearer message for 106 | `wrong-answers` | place 11. Fault 270 is the same as 117, and 317 is the rest of 101. |
| 316 | `fault-316` | place 11 |
| 321 | `fault-321` | place 11 |
| 308, 312, 313 | `rules-without-brackets` | place 13 |
| 109 | `equal-closures` | place 13 |
| 319 | `callers-of-a-name` | its land |
| 323 | `compiler-says-what-it-needs` | its land |
| 114 | `compare-forms` | place 15 |
| 107 | no branch | no land brings it: the repair changes only the server in Julia, so the fault stays open until that server is gone |
| 118 | `old-value-list` | its land |
| 97, 100, 119 | `function-values` | its land |

**A wrong result without an error.** These come first.

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 308 | `sum` does not widen each small type of number as Julia does. `sum(Int16[30000, 30000])` gives -5536, and Julia gives 60000. `sum((-5, UInt8(3)))` gives 18446744073709551614, and Julia gives -2. `widen_number` in `sum.gl` has no method for `Int8`, `Int16` and `UInt16`. The repair is on `rules-without-brackets`. | five calls of "Giulia converter" |
| 313 | an empty list from a rule gets the type of its test: `[x for x in optional if 3 !== nothing]` for an empty `Vector{Union{Nothing,Int}}` gives a `Vector{Bool}`. A list with elements is right. The repair is on `rules-without-brackets`. | the random lists of "Giulia ranges and lists" |
| 316 | a call that only the run selects takes a method with an argument `@NamedTuple{a::Kind{T}}` that does not fit the value. The repair is on `fault-316`. | `OpenCallWithNamedTuple.jl` |
| 320 | a value whose written type has an open part, in a call with an argument `@NamedTuple{…}`, misses the method that fits. `can_named_tuples_meet` in `NamedTuple.gl` is the place. "Giulia server faults" writes the proposal. | a program from "Giulia server faults" |
| 105 | after an `update`, `evaluate` can read a type that the instance keeps with the layout of another one | |
| 109 | a closure is not `===` to itself when two codes of its method made it. The repair is on `equal-closures`. | `ClosureOfTwoCodes.jl` |
| 210 | a saved program that is loaded again can have an open name where the number of a field was | the random comparisons of a night |
| 131 | a field `Union{Integer,T}` that gets `2.0` throws a `MethodError`. Julia changes the number to `2`. | `NumberInUnionOfParameter.jl` |
| 181 | `Ref{Any}()` throws. Julia makes an empty reference. | |
| 103, 163, 265 | the exception has another type or another place than in Julia | `BoundsErrorOfParts.jl`, `OwnConvertOfValues.jl` |
| 121, 125 | a name or a text in an error message is not the one of Julia | `IndexTextWithOwnShow.jl` |

**A crash, or a stop of the server or the compiler.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 317 | a type that does not fit, in a union with a second type parameter, gives a fault in the server. It is the rest of the fault 101. The repair is on `wrong-answers`. | a program from "Giulia adversarial" |
| 321 | a full stack in the work on a new type, which a `catch` takes, leaves the type half made. The same call then ends the program: "the run made types whose names have more than 16 MB". Julia gives a result in both calls. The repair is on `fault-321`. | a program of 25 lines from "Giulia restrictions" |
| 124 | `IOContext(io, :compact => true)` with an `io` without a type ends in the server, and the edit is lost | `ContextOfOpenOutput.jl` |
| 183 | two abstract types that are each other's supertype can use the whole stack of the compiler | |
| 186 | `explain … --facts` for one method of a large program ends in the server | |
| 189, 207 | an instance without a backup can end after a request that went over its time limit. The repair of 262 changed this part and is on `main`, so try both again. | `TimeLimitInsideSearch.jl` |
| 201 | the loop `1:fieldcount(typeof(value))` for a value without fields ends in the server | |
| 295 | the server in Julia stops with `KeyError: key "Closure " not found` when a closure with an error goes to a method with a type parameter. The server in Giulia gives the correct answer. | `const TABLE::Int = call_it(() -> missing_size)`, where `call_it(compute::F)::Int where {F}` calls `compute()` |
| 261 | a dictionary that gets a value of a wrong type can end the run, and no `catch` sees it. A `Vector{Int}` in a place of a `Vector{Function}` ends the run too, and Julia throws a `MethodError`. | `DictionaryValueWithOtherType.jl` |
| 271 | `NamedTuple{(:a, :b)}((1, 2))` whose result nobody uses stops the compiler | |

**A program that Julia takes, and Giulia refuses.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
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
| 318 | `show` and the list of the callers name an exact code that nothing calls any more | a program from "Giulia type parameters" |
| 322 | the text of an exception shows a function as its type: `width <: Int` gives `TypeError(:<:, "", Type, typeof(width))`, and Julia gives `TypeError(:<:, "", Type, width)` | a call from "Giulia text and number" |
| 323 | a default value with a list and a loop, such as `squares = [x * x for x in items]`, takes a hint out of a later error message of the method. The repair is on `compiler-says-what-it-needs`. | a program of 5 lines from "Giulia facts" |

**A cost, a test or a tool.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 171 | edits without a pause make the log file of a store larger and larger. Place 1 brings a repair for it, so try it again then. | `LogOfBusyStore.jl` |
| 185 | the internal checks stop at a program with a type error, and the answer is right | |
| 215 | an executable from before an edit does not come again with the same bytes | the random comparisons of a night |
| 280 | the comparison `program-merges` finds a wrong version of a part with the seed 1064. The cause is not known. | the random comparisons of a night |
| 319 | a `set` with many new methods walks over the same callers again for each method of a name. With the whole ProjecturEd, this is about 200 of 466 seconds (calculated). The repair is on `callers-of-a-name`. | `set --whole --all` of the whole ProjecturEd |

**Not clear.** Each one needs a small program first: 164 (a stop in a check of a condition for a closure without arguments), 165 (`explain` shows `Val(:dark)` as `Val()`), 179 (the memory of the
server grows with each build of a whole program), 200 (a server reached 4 GB with questions about a large program), 227 (a new store blocks 30 functions and names no error).

**Known limits.** The documents name them, and no repair is planned: 106 (a run can not make the type of an array that no text of the program names), 162 (a kept type whose struct got another
number of parameters), 169 (a method that calls itself with deeper and deeper types). A limit without a number: `Dict{Int,Function}(1 => (() -> count))` is refused with a message.

## The next free numbers

A branch can hold a number that `main` does not have yet. So ask the coordinator for a number, and do not take one from `main`. The number 290 is used: it was an operator as the name of a field, and Giulia refuses that on purpose. The number 305 is kept for a red `NewServerTest` at GitHub, if its cause is not fault 300. The number 307 is used: it was a false alarm of the comparison `own-errors` with the seed 202612290529, and no fault of the compiler.

| Kind | Next free |
| --- | --- |
| fault | 324 |
| decision | 321 |
| kind of a question | 61 |
| kind of a node | 73 |
| entry of the machine | 188 |
| helper | 151 |

Two numbers of decisions change before their land, because `main` or another branch has them: 290 of `exact-codes-for-each-method` becomes 299, and 284 of `argument-keys` becomes 298. Decision 300 belongs to `compiler-says-what-it-needs`, and 304 to `live-values`. 306 is `connections-and-watches`: all monitors of a program share one open file. 307 is `rules-without-brackets`: a rule without brackets is a call of the library. 308 is `number-in-a-type`: a number as a type parameter of a struct. 309 and 310 belong to the tests that make only the code that they call. 311 is `rules-without-brackets` too: `...` takes each value that a `for` loop takes. 312 is `dates`, 313 is `test-folders`, 314 is `equal-closures`, 315 is `build-copies-parts`, and 316 is `number-in-a-type` again: `nameof` and similar questions take a value whose type only the run knows. 317 is `missing-form-is-an-exception`, 318 is `dictionary-of-open-pairs`, 319 is `struct-with-its-own-type`, and 320 is `callers-of-a-name`. The question kinds have owners too: 55 and 57 are on `main`, 56 is `open-arenas`, and 58 to 60 are `exact-codes-for-each-method`. The node kinds 70 and 71 are `lists-in-brackets`, and 72 is on `main`.
