# The state of the work

> **Kind:** what · **For:** developer · **Status:** current · **Stands on:** [plan-map.md](plan-map.md), [delivery-roadmap.md](delivery-roadmap.md)

This document says what the coordinator of the agents must know to go on: which branch lands next, which branches are in work, which faults are open, and which numbers are free. It has the
state of 2026-12-29, 10:10. [The plan map](plan-map.md) has the state of each plan, and
[the areas of the work](../guide/work-areas.md) say what the coordinator and each other agent do.

**How it stays right:** the coordinator changes it when something lands, starts, or gets an answer, and commits it on the branch `plan-map`. It goes to `main` together with the plan map. So the newest
one is on the branch `plan-map` of the computer of the owner. A line whose work is done goes away: the plans and the commits hold the history.

## The next lands

One branch lands after the other. Each one gets the merge with `main` when its turn comes, then one seed, its near tests, all kinds of comparisons, and one exact run alone. The coordinator checks
it and gives the sign.

| Place | Branch | Session | What it brings | What it waits for |
| --- | --- | --- | --- | --- |
| 5 | `time-limit-sets-a-mark` with `store-without-order` | Giulia memory management | the search for free memory on many threads, the repair of fault 262, and a store that does not depend on the order of the work | 11 of 14 kinds of comparisons here are green, and the others run again. The build row that was 2.4 % worse is repaired: it is 0.3 % better than without the branch. The last seed and the exact run come next. The owner approved executables without the tables for outside debuggers on 2026-12-29. The repair has 67 new lines, and it waits for a word of the owner |

`functions-and-keywords` was place 1, and it landed on 2026-12-28. `macro-forms-next` was place 2, and it landed on 2026-12-29 at 10:05. `tests-after-a-change` was place 3, and it landed on 2026-12-29 at 11:08. Place 4, `lists-and-log` with five branches, landed on 2026-12-29 at 11:34. Each land starts from the joined commit of the place before it, and does not wait until that one is on `main`. The owner approved on 2026-12-28 that the two branches of place 5 land as one, when all tests pass and no measure is more than 2 % worse.

**Losses that the owner accepted for these lands,** against the record on `main`. A larger one is a new question.

| Branch | Row | Loss |
| --- | --- | --- |
| `library-log` | the load of the library into a new store, and the first edit there | 4.8 % and 2.4 % |

## The branches in work

The owner approved the work on these branches. Each land still needs its own word.

| Branch | Session | What it does | State |
| --- | --- | --- | --- |
| `open-arenas` | Giulia memory management | a block with a memory of its own. The compiler needs 8.5 % fewer instructions for its own source, and the first check of the whole editor 1.69 GB in place of 2.20 GB | built and proved; the question for its land comes after place 5 |
| `live-values` | Giulia memory profiler | `giulia profile --live`: the values that stay alive, and what holds them | at a safe point: committed, and its near tests pass. With a seed of its own, `CloneTest` needs 96 % of its limit. After place 5 it merges `main`, makes its seed and runs the kinds of comparisons. Its land needs a word of the owner. |
| `compiler-says-what-it-needs` | Giulia facts | step 4 of [the options decide the code](../../plan/pending/the-options-decide-the-code-and-the-facts-make-it-faster.md): `requires`, `provides`, `maintains` and `keeps` in the source of the compiler | The words are in the source of about 114 methods. The owner accepted the price on 2026-12-29: a compile of the compiler needs 20.1 billion instructions in place of 17.0, one edit 81 ms in place of 76, and the finished compiler at most 1.7 % more. It is at a safe point until place 5 is on `main`. Its land needs a word of the owner. One check of today gets lost, and the owner agreed to that on 2026-12-29, with no extra option. Two lists have one array, the method shortens it through one list and reads it through the other, and the method also has a call that only the run selects. Then `main` names the fault, and the branch does not. |
| `six-gaps` | Giulia operation functions | six gaps that stop test sets of ProjecturEd: `atexit`, `deepcopy` of a struct of the program, `invoke` with a `Val` type, a method with `items::Doc...` against one with two arguments, `intersect` of tuples, and `supertype(UnionAll)`. It also repairs the faults 255, 283 and 284. | built. The branch holds `faults-286-287`, `keep-lines-of-warnings` and place 5 now. It brings 12 test sets of ProjecturEd. The seed comes after the last commit of place 5. The owner approved on 2026-12-29 that the three branches land as one, when all tests pass and no measure is more than 2 % worse. |
| `holder-answers` | Giulia optimization | step 2 of [the kept answers of a test request](../../plan/pending/the-holder-keeps-the-answers-of-a-test-request.md): the plan of the same test needs 0.4 s in place of 9 s, and the plan of all platform tests 1.5 s in place of 18 s | built, and `HolderTest` passes. The server process grows from 738 to 1,254 MB after one test, and to 1,678 MB after all. The owner approved a limit of 2 GB on 2026-12-29. The measure in the large store, the comparisons and the seed come next, and the land needs a word of the owner. |
| `exact-codes-for-each-method` | Giulia type parameters | exact machine code for each method, without a mark in the text | a key press needs 8 to 14 % fewer instructions, but the small edits need 3 to 11 % more. It goes on after the repair of the faults 293 and 292. |
| `simple-spellings` | Giulia compatibility | `x += 1`, `f(x) = …` and a `break` out of two loops | built; it merges `main` now. Its place is after `six-gaps`, because the written text of code needs it. Nine rows were more than 2 % worse, and each one gets a repair or a question. |
| `missing-and-empty-union` | Giulia text and number | `missing` and `Union{}` | built, and its near tests pass with the `main` of 2026-12-29. Its place is after `simple-spellings`. The question for the land has three rules of the language, and one of them refuses a correct program that `main` accepts. It comes with the new measures. |
| `argument-keys` | Giulia cells test | types of an argument that select a method by its key | built; no place yet |
| `keep-lines-of-warnings` | Giulia type parameters | a small edit does not read the lines of all warnings again. In the whole editor, five of seven small edits need 21 to 58 % fewer instructions, for example 60 million in place of 144. An edit of `isempty` needs 13 % fewer, and a new method shows no clear change. | built, and its near tests pass. It gets one seed and one land with `six-gaps` and `faults-286-287`. The owner approved that land on 2026-12-29, when all tests pass and no measure is more than 2 % worse. |
| `new-code-in-a-program` | Giulia executable | step 1 of [new code in a program](../../plan/pending/a-program-runs-new-code-in-its-own-process.md): the measurement. A probe gives the right result in 960 random rounds. In the whole editor, 1,000 formulas need 46 MB more when the compiler forgets each one, and a formula needs about 7 ms. | step 1 is measured, and the whole editor stays inside the limits of the plan. The owner agreed on 2026-12-29: a function gets its machine code at its first call, and the compiler forgets what it read over a limit of 50 MB. Next come a small branch that reads the names of the functions in one piece, and then step 2. |
| `random-programs-and-tuples` | Giulia CI | the two comparisons that reported 23 false differences in the night of 2026-12-29. The random calls use no operator that has an own method for a tuple, because Giulia does not select a method by the types in a tuple of an open type yet. | done. Of the 24 red seeds, 22 are green. `types` 290165 shows a known limit: a method has one result type for all calls. The owner approved the land on 2026-12-29, and its place is after `lists-and-log`. |
| `faults-286-287` | Giulia server faults | the repair of the faults 286 and 287: the description of a type with an error names only what has a description | done: its 25 near test files pass with `six-gaps` merged. It gets one seed and one land with `six-gaps` and `keep-lines-of-warnings`. |
| `sockets` | Giulia tasks | part 4 of step 4 of [the tasks, files and processes](../../plan/pending/a-program-has-tasks-files-and-processes.md): sockets. ProjecturEd needs them for the server that gives its tools to an agent. | built. The owner approved its land on 2026-12-29, after `six-gaps`, when the tests pass and no measure is more than 2 % worse. |
| `watched-folders` | Giulia tasks | part 3 of step 4 of the same plan: `FolderMonitor`, which tells a program that a file in a folder changed. Ten test sets of ProjecturEd wait for it. | built on top of `sockets`, and its near tests pass. Each watched folder takes one of the 128 watches of a user, and that is too much for the editor. The owner approved on 2026-12-29 that all folders of a program share one watch, through a line at the start of the program, as for the log. The proof with random programs, part 5, started on 2026-12-29. |
| `statements-in-a-text` | Giulia macro | step 1 of [the written text of code](../../plan/pending/parse-code-gives-the-text-as-it-was-written.md): `parse_code` takes a text with more than one statement, and the repair of fault 288 | built, and 10,000 random texts give the tree of Julia. It gets one seed and one land with `callers-of-constructors`, after `six-gaps` and `sockets`. The owner approved the land on 2026-12-29, together with `uses-in-general-codes`. |
| `uses-in-general-codes` | Giulia type parameters | the repair of the faults 293 and 292: `rename`, `set` and `uses` name each open use of a field | built on 2026-12-29, and its 16 near test files pass. The owner approved its land on 2026-12-29, in one land with `statements-in-a-text` and `callers-of-constructors`. |
| `four-false-alarms` | Giulia CI | the comparisons `types`, `queries`, `loads` and `library` report four false differences less | the owner approved the build on 2026-12-29. Its land needs a word of the owner. |
| `callers-of-constructors` | Giulia server faults | the repair of the faults 291 and 289 | built on 2026-12-29, and its 28 near test files pass. It gets one seed and one land with `statements-in-a-text`, after `six-gaps` and `sockets`. |
| no branch name yet | Giulia server faults | the repair of the faults 300, 296, 298 and 297. For 297, the default constructor takes part in the selection as in Julia. | the owner approved the build on 2026-12-29. Its land needs a word of the owner. |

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

1. **Place 5 and then `six-gaps` land first.** Their long runs go in the order of the places, one at a time for each session.
2. **The tests of ProjecturEd that can not run yet** come next: the six gaps, and the converter for quoted code, for the list of the loaded packages, and for a module as a value.
3. **A small edit of the whole editor gets faster:** `keep-lines-of-warnings`, and the kept answers of a test.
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
| 262 | `time-limit-sets-a-mark` | place 5 |
| 225, 226, 228, 229 | `simple-spellings` | its land |
| 91, 98, 101, 102, 107, 114, 117, and a clearer message for 106 | `third-shared-entry` | its land. Fault 270 is the same as 117. |
| 118 | `old-value-list` | its land |
| 97, 100, 119 | `function-values` | its land |

**A wrong result without an error.** These come first.

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 293 | `rename` or `set` of a field can miss a use, name no open use, and leave a program that stops with a `FieldError`. It happens when the use is in a method with a type parameter that a call selects while the program runs, and another call gives this method an exact code for another struct. `uses` misses the same place. A test that runs the method finds the error. The repair is on `uses-in-general-codes`. | a program of 20 lines from "Giulia CI"; `queries` with the seed 290822 |
| 303 | a program that gets its input from an `IOBuffer` gets no byte: ``read(pipeline(`cat`; stdin = IOBuffer("abc")), String)`` gives an empty text, and Julia gives "abc" | the random comparison `commands` of "Giulia tasks" |
| 300 | a type with an open parameter can become a wrong type, by the chance of the numbers in a store: `fieldtype(get_part(make_open_couples(hide(Label(1))))::Type, :second)` stops with "a value of AbstractArray{Label} has no field second". The right type is `Couple{Label}`. Two of 60 seeds of the server show it, so `NewServerTest` can be red by chance. The repair is on `faults-296-300`: 0 of 60 seeds show it there. | the seed 31 of `make_seed_source`, with a script from "Giulia memory management" |
| 298 | a field `places::Dict{Int,Any}` keeps a `Dict{Int,Int}` when an own method of the struct makes the value, as in `Two() = Two(Dict{Int,Int}())`. A later `two.places[2] = "a"` then stops: "no method changes a value of String into Int64". A direct call `One(Dict{Int,Int}())` is right. | `test_an_empty_dictionary_from_a_constructor`, from "Giulia converter 2" |
| 297 | a struct with one field `Vector{Any}` and an own method `Compound(operations...)`: `Compound(Move[...])` selects the own method, and Julia selects the default constructor, which converts the list. The rule in `language.md` says that an own method comes first. | a program of 17 lines from "Giulia converter 2". Five chart sets of ProjecturEd stop because of it. |
| 105 | after an `update`, `evaluate` can read a type that the instance keeps with the layout of another one | |
| 109 | a closure is not `===` to itself when two codes of its method made it | `ClosureOfTwoCodes.jl` |
| 210 | a saved program that is loaded again can have an open name where the number of a field was | the random comparisons of a night |
| 131 | a field `Union{Integer,T}` that gets `2.0` throws a `MethodError`. Julia changes the number to `2`. | `NumberInUnionOfParameter.jl` |
| 181 | `Ref{Any}()` throws. Julia makes an empty reference. | |
| 284 | a call with keywords of a function that is a value throws a `MethodError` in one large random program. The repair is on `six-gaps`. | `keyword-lists` with the seed 202612281244 |
| 103, 163, 265 | the exception has another type or another place than in Julia | `BoundsErrorOfParts.jl`, `OwnConvertOfValues.jl` |
| 283 | a line `precompile` gets a wrong warning when its own method has an error. The repair is on `six-gaps`. `test/known-differences.tsv` has a line for it until then. | `own-errors` with the seed 1005 |
| 288 | the printer leaves a line that is longer than the limit in a quote `:(const Entry = ScopedValue($c))`. 1 text of 4,200 shows it. "Giulia macro" writes the plan of its repair. | the text is in the messages of "Giulia ranges and lists" |
| 121, 125 | a name or a text in an error message is not the one of Julia | `IndexTextWithOwnShow.jl` |
| 306 | an own method of `round` with other keywords, `Base.round(value::Box; places::Int = 1)`, gets the false error "takes only the keyword `digits` or `sigdigits`". It happens when another error hides the type of the value. The branch for `round` in `find_language_method_type!` does not ask for a hidden type. | `own-errors` with the seeds 202612290297, 202612280011 and 202612280722 |

**A crash, or a stop of the server or the compiler.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 124 | `IOContext(io, :compact => true)` with an `io` without a type ends in the server, and the edit is lost | `ContextOfOpenOutput.jl` |
| 183 | two abstract types that are each other's supertype can use the whole stack of the compiler | |
| 186 | `explain … --facts` for one method of a large program ends in the server | |
| 189, 207 | an instance without a backup can end after a request that went over its time limit. The repair of 262 changes this part, so try both again after it. | `TimeLimitInsideSearch.jl` |
| 201 | the loop `1:fieldcount(typeof(value))` for a value without fields ends in the server | |
| 286 | `set … --from <version>` can end in the server in Giulia: "the index 1 is outside, the number of elements is 0". The server in Julia is right. The cause is that of 287, and the repair of both is on `faults-286-287`. | `const l = 0`, and `struct A{B<:l}` with the fields `a::Vector{B}` and `b::B`; then `const l = Val{:f}`. `servers` and `store` with the seed 290095 |
| 287 | `abstract type T{P<:B} end` without a type `B`, and a struct with a field `a::T`: a test that names the struct asks for the machine code of the type `B`, and the server stops. | six lines of "Giulia CI"; the second part of `forms` with the seed 295185. The repair is on `faults-286-287`. |
| 289 | a constant whose value gives a closure to a method with a type parameter cannot leave the program, and the server stops: "the index 1 is outside, the number of elements is 0". A `giulia delete` of the constant shows it too. The repair is on `callers-of-constructors`. | a test in `ComputedConstantServerTest.jl` on the branch; the saved request of "Giulia converter 2" |
| 291 | all tests run while a method has an error, and a test reaches this method through a default constructor that the run selects: "the machine code has no function". The search for the tests that cannot run did not find the callers of such a constructor. The repair is on `callers-of-constructors`. | a test in `OperationServerTest.jl` on the branch |
| 296 | `set` ends in the server when a closure has a `deepcopy` of a struct and a call with a keyword: "the index 11 is outside, the number of elements is 10". One kernel test set of ProjecturEd has this, and the final count leaves it out. | a program of 18 lines from "Giulia converter 2" |
| 295 | the server in Julia stops with `KeyError: key "Closure " not found` when a closure with an error goes to a method with a type parameter. The server in Giulia gives the correct answer. | `const TABLE::Int = call_it(() -> missing_size)`, where `call_it(compute::F)::Int where {F}` calls `compute()` |
| 261 | a dictionary that gets a value of a wrong type can end the run, and no `catch` sees it | `DictionaryValueWithOtherType.jl` |
| 271 | `NamedTuple{(:a, :b)}((1, 2))` whose result nobody uses stops the compiler | |

**A program that Julia takes, and Giulia refuses.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 299 | `Pair{String,Function}["a" => (() -> 1)]`: a closure in a pair needs a written result type | a program from "Giulia converter 2" |
| 304 | `readlines(command)`, `eachline(command)` and `addenv(command, "A" => "x")` stop in an instance and in `giulia run` with the message of the limit 106. In an executable and in a test they work. | ``join(readlines(`printf a`), ",")`` with `giulia evaluate`, from "Giulia tasks" |
| 147, 148 | a method with a parameter `Ptr{T}`, and `unsafe_convert(Type{Ptr{T}}, x)` in an open call | |
| 158 | `kind(a, b)` with a type in the variable `kind`: step 4.5 of the plan of the calls | |
| 195 | an edit that brings a missing type and its method again is refused | |
| 218 | an own method such as `Base.Float64(::S)` makes `isapprox` of the library report an error | |
| 219 | Giulia and Julia do not agree about three unusual texts | the random comparison `reader` |
| 236 | `giulia build` refuses a start function that ends with `return nothing` | |
| 252 | the result of a call can not be used when each method that fits always throws | |
| 255 | `deepcopy` of a tuple with names. The repair is on `six-gaps`. | `DeepcopyOfNamedTuple.jl` |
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

A branch can hold a number that `main` does not have yet. So ask the coordinator for a number, and do not take one from `main`. The number 290 is used: it was an operator as the name of a field, and Giulia refuses that on purpose. The number 305 is kept for a red `NewServerTest` at GitHub, if its cause is not fault 300. The number 307 is kept for the rest of `own-errors` with the seed 202612290529.

| Kind | Next free |
| --- | --- |
| fault | 308 |
| decision | 307 |
| kind of a question | 61 |
| kind of a node | 73 |
| entry of the machine | 188 |
| helper | 151 |

Two numbers of decisions change before their land, because `main` or another branch has them: 290 of `exact-codes-for-each-method` becomes 299, and 284 of `argument-keys` becomes 298. Decision 300 belongs to `compiler-says-what-it-needs`, 301 to the six gaps of "Giulia operation functions", 302 to the repair of "Giulia memory profiler", and 304 to its `--live`. 303 is a second number for the six gaps. 306 is `watched-folders`: all monitors of a program share one open file. The question kinds have owners too: 55 is on `main`, 56 is `open-arenas`, 57 is that repair, and 58 to 60 are `exact-codes-for-each-method`. The node kinds 70 and 71 are `lists-in-brackets`, and 72 is `simple-spellings`.
