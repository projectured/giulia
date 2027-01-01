# The state of the work

> **Kind:** what · **For:** developer · **Status:** current · **Stands on:** [plan-map.md](plan-map.md), [delivery-roadmap.md](delivery-roadmap.md)

This document says what the coordinator of the agents must know to go on: which branch lands next, which branches are in work, which faults are open, and which numbers are free. It has the
state of 2026-12-30, 19:28. [The plan map](plan-map.md) has the state of each plan, and
[the areas of the work](../guide/work-areas.md) say what the coordinator and each other agent do.

**How it stays right:** the coordinator changes it when something lands, starts, or gets an answer, and commits it on the branch `plan-map`. It goes to `main` together with the plan map. So the newest
one is on the branch `plan-map` of the computer of the owner. A line whose work is done goes away: the plans and the commits hold the history.

## The next lands

One branch lands after the other. Each one gets the merge with `main` when its turn comes, then one seed, its near tests, all kinds of comparisons, and one exact run alone. The coordinator checks
it and gives the sign.

The owner approved each of these lands under the same conditions: all tests pass, the random comparisons show no difference, and no measure is more than 2 % worse. Each language branch also refuses no correct program that `main` takes,
except for fault 324, where the owner chose an error. If a condition does not hold, the owner decides again.

| Place | Branch | Session | What it brings | What it waits for |
| --- | --- | --- | --- | --- |
| 22 | `definition-versions` with `merge-brings-reached-methods` | Giulia team | step 2 of [the names and versions](../../plan/pending/a-name-belongs-to-a-namespace.md): each definition has the number of its version. A merge of a part also brings the methods that the library calls. | one seed, its near tests and one exact run |
| 23 | `language-repairs` | Giulia macro | the repairs of nine faults, the variables of a `try` as in Julia, and a field of an unknown type has the type `Any` | place 22 |
| 24 | `joined-language-2`: `check-of-a-set`, `empty-names-with-a-default-value`, `context-of-open-output`, `begin-in-code` and `tests-that-run-again` | Giulia compatibility | a check of the stored text at `set`, the repairs of the faults 384, 394, 395, 406 and 407, and an answer that says why a test runs again | place 23 |
| 25 | `converted-tests` | Giulia bootstrap | about 830 programs with the recorded results of Julia take the place of the Julia tests that compare with Julia | place 24, and a word of the owner, because Julia test files go away |
| 26 | `new-code-in-a-program` | Giulia executable | steps 1 to 3 of [new code in a program](../../plan/pending/a-program-runs-new-code-in-its-own-process.md). The repair of fault 325 is a part of it. | place 22, and a merge with it |
| 27 | `open-field-names` | Giulia executable | a loop over `fieldnames(typeof(item))` gives names of the type `Union{Int,Symbol}`, as in Julia | place 26 |
| 28 | `memory-joined`: `live-values`, `holder-answers`, `open-arenas` and `copies-give-memory-back` | Giulia memory profiler | the values that stay alive, the kept answers of a test, and a block with a memory of its own | place 27, and a merge with `large-tables-behind`: the small tables of the run process lie together, so an instance has 220 kB alone in place of 240 |
| 29 | `late-code-for-each-test` | Giulia compiler parallelism | step 3 of [the tests that make only the code that they call](../../plan/pending/a-test-makes-only-the-machine-code-that-it-calls.md) | place 28, and a measure on a quiet computer |
| 30 | `compiler-says-what-it-needs` with `scoped-value-check`, and `facts-proof` | Giulia facts | step 4 of [the options decide the code](../../plan/pending/the-options-decide-the-code-and-the-facts-make-it-faster.md), more random programs for the scoped values, and the proof of the facts | place 29 |
| 31 | `struct-with-its-own-type` and `dictionary-of-open-pairs` | Giulia update struct | a `mutable struct` with a field of its own type, and a `Dict` from pairs of different types | place 30 |
| 32 | `old-value-list` | Giulia update struct | step 3 of [a changed struct in a live program](../../plan/pending/a-live-program-takes-a-changed-struct.md), and the repair of fault 118 | place 31, and a merge with six conflicts |

The places 1 to 12 landed on 2026-12-28 and 2026-12-29. After them came `cheaper-test-files` of "Giulia CI" on 2026-12-30 at 00:05, and `own-property-proof` of "Giulia macro" at 01:24. Place 13, `functions-for-runs` of "Giulia tasks", landed in the same night. On the same day, the places 16 to 20 landed: `fault-344`, `semaphore-and-flush`, `server-tests-rest` at 12:24, `val-and-limits` at 13:02 and `build-copies-parts` at 13:40, with `byte-range` at 13:07 between them. Place 21, `steady-land-tests`, landed directly after them. `choose-by-tuple-parts` landed at 15:52, and `jobs-share-one-build` with `edit-own-program` at 16:06. `test-files-go-first` landed in the afternoon. `ten-repairs`, with the repairs of twelve faults, and `own-iterators` with `end-functions-at-sigterm` landed together at 17:54. `long-names-run-again` landed at 18:21, and `adversarial-land` at 19:26. The places 14 and 15 landed together as `language-joined` of "Giulia text and number", at 10:54. Place 12 was `late-code` of "Giulia compiler parallelism", at 23:29. Place 11 was `wrong-answers` of "Giulia team", at 23:10, directly behind `programs-proof` of "Giulia tasks", at 22:09. An approved land can start at GitHub directly behind another land that still runs.

**A trap at each merge:** git can solve a conflict with an older recorded resolution (`rerere`, one store for all worktrees), and then text goes away with no sign. So merge with `git -c rerere.enabled=false merge`.

**Losses that the owner accepted for these lands,** against the record on `main`. A larger one is a new question.

| Branch | Row | Loss |
| --- | --- | --- |
| `open-arenas` | the smallest executable, the same with `--small`, the machine code of the compiler, and the compiler as a file | 6.2 %, 5.7 %, 2.6 % and 2.1 % |
| `memory-joined` | the file `giulia`, the small run process that it carries, the seed, and the load of one more commit | 7.0 %, 5.9 %, 2.3 % and 3.4 % |
| `merge-brings-reached-methods` | some merges in a program of 10,000 functions | up to 0.4 s |
| `open-field-is-any`, a part of `language-repairs` | the read of a field of an open type in a loop | 13 ns in place of 2 ns. Julia needs 35 ns. |
| `language-repairs` | the read of a field of an open type through a function with `@noinline` | 2.9 % more instructions |
| `language-repairs` | the report of a failed test with 100 reads of a field of an open type | 9.6 % more instructions |
| `open-field-names` | a loop over the names of the fields, and a small executable with such a loop | 33 % more instructions, and 1.2 % |

## The branches in work

The owner approved the work on these branches. Each land still needs its own word.

| Branch | Session | What it does | State |
| --- | --- | --- | --- |
| `open-arenas` | Giulia memory management | a block with a memory of its own. The compiler needs 8.5 % fewer instructions for its own source, and the first check of the whole editor 1.69 GB in place of 2.20 GB | built and proved. It is a part of place 28. With two small changes on top of it, the server needs at most 4.0 GB in place of 9.6 GB for the largest check of the whole ProjecturEd. One of the two changes got a correction, so this number is measured again |
| `live-values` | Giulia memory profiler | `giulia profile --live`: the values that stay alive, and what holds them | built, and its near tests pass. It is a part of place 28. |
| `compiler-says-what-it-needs` | Giulia facts | step 4 of [the options decide the code](../../plan/pending/the-options-decide-the-code-and-the-facts-make-it-faster.md): `requires`, `provides`, `maintains` and `keeps` in the source of the compiler | The words are in the source of about 114 methods. The owner accepted the price on 2026-12-29: a compile of the compiler needs 20.1 billion instructions in place of 17.0, one edit 81 ms in place of 76, and the finished compiler at most 1.7 % more. It merges `main` now, because place 5 is there. Its land needs a word of the owner. One check of today gets lost, and the owner agreed to that on 2026-12-29, with no extra option. Two lists have one array, the method shortens it through one list and reads it through the other, and the method also has a call that only the run selects. Then `main` names the fault, and the branch does not. |
| `holder-answers` | Giulia optimization | step 2 of [the kept answers of a test request](../../plan/pending/the-holder-keeps-the-answers-of-a-test-request.md): the plan of the same test needs 0.4 s in place of 9 s, and the plan of all platform tests 1.5 s in place of 18 s | built, and `HolderTest` passes. The server process grows from 738 to 1,254 MB after one test, and to 1,678 MB after all. The owner approved a limit of 2 GB on 2026-12-29. In the store with 123,000 functions, the same test again needs 1.9 to 2.4 s in place of 9.6 to 15.8 s, and the owner accepted a goal of 2.5 s. 84 rounds of 16 comparisons have no difference. It is a part of place 28 |
| `exact-codes-for-each-method` | Giulia type parameters | exact machine code for each method, without a mark in the text | a key press needs 8 to 14 % fewer instructions, but the small edits need 3 to 11 % more. It goes on after the repair of the faults 293 and 292. |
| `missing-and-empty-union` | Giulia text and number | `missing` and `Union{}` | built, and its near tests pass with the `main` of 2026-12-29. The owner chose the rule for `===` on 2026-12-30. It merges `main` next, and then its land needs a word of the owner. |
| `argument-keys` | Giulia cells test | types of an argument that select a method by its key | built; no place yet |
| `new-code-in-a-program` | Giulia executable | steps 1 to 3 of [new code in a program](../../plan/pending/a-program-runs-new-code-in-its-own-process.md) | A program runs a new expression with given values: `run_code(parse_code("principal * rate / 12"), (; principal = 1000.0, rate = 0.06))`. The types are checked before the code runs. Built. It is place 26, and the owner sees six points before its land. |
| `late-code-for-each-test` | Giulia compiler parallelism | step 3 of [the tests that make only the code that they call](../../plan/pending/a-test-makes-only-the-machine-code-that-it-calls.md): `set` and `test` use the late code | built, also with one build of a missing code for two requests that need it. It is place 29. Step 4 starts after it. |
| `definition-versions` | Giulia team | step 2 of [the names and versions](../../plan/pending/a-name-belongs-to-a-namespace.md): each definition has the number of its version | built. The owner approved its land on 2026-12-30, with the limit of 2 % for a load. It is place 22. |
| `namespaces` | Giulia team | step 3 of the same plan: namespaces in the store and in the compiler | in work since 2026-12-30 with the word of the owner. Its land needs a new one. |
| `type-as-a-function` | Giulia operation functions | step 4.5 of [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md): `type(value)` for a type that only the run knows | in work: a test of the server found four faults. A program without such a call does not grow. A call for one type adds 6 to 18 kB. Its last measures are open, and its land needs a word of the owner. |
| `open-field-names` | Giulia executable | a loop over `fieldnames(typeof(item))` gives names with the type `Union{Int,Symbol}`, as in Julia, also for a tuple | built. The owner approved the land on 2026-12-30. It is place 27. |
| `program-changes-edit` | Giulia live program copy | step 2 of [a program changes itself](../../plan/pending/a-program-changes-itself.md): a program writes an edit into its store and changes to it | in work since 2026-12-30 with the word of the owner. It stands on `program-changes-probe`, whose code does not land. Its own land needs a new word. |
| `matrix-of-the-library` | Giulia text and number | step 2 of [the matrices](../../plan/pending/a-matrix-is-a-type-of-the-library.md) | built. The owner chose the limit of 64 nodes for a read or a write that stands in its caller. Its land needs a word of the owner. |
| `order-values` | Giulia ranges and lists | the order values of Julia, such as `Base.Order.Reverse` | in work: a sort is faster now, but an executable with a sort grows by about 175 kB. |
| `short-unions` | Giulia server faults | a union with a type and a type below it means the shorter union, as in Julia. It repairs fault 342. | step 2 of 5 is built, but the load of the whole ProjecturEd needs too much memory, and the cause is not known yet. The owner approved the steps 2 to 5 on a branch. |
| `choice-in-a-default` | Giulia team | the repair of fault 399 | built. Its land needs a word of the owner. |
| `converted-tests` | Giulia bootstrap | the first land of the recorded programs | its programs are recorded again with the `main` of today. It is place 25. |
| `large-tables-behind` | Giulia restrictions | the order of the variables of the run process in the memory | built. It is a part of place 28, and that land says its numbers. |
| `less-work-for-small-requests` | Giulia optimization | a server copy keeps the object of LLVM, and a request keeps its connection | built. Its measures and its land come after place 28, with a word of the owner. |
| `name-missing-code` | Giulia server faults | the answer names a code that a call can not have | built. Its land needs a word of the owner. |
| `task-storage` | Giulia tasks | part 1 of [the threads](../../plan/pending/a-program-has-tasks-files-and-processes.md#24-threads-step-5): the names with one thread, and `task_local_storage` | built. A program still has one thread. Its land needs a word of the owner. |
| `abstract-vector-value` | Giulia memory profiler | the repairs of the faults 266 and 388: `AbstractVector` is a value | built. Its land needs a word of the owner. |
| `language-repairs` | Giulia macro | it holds `search-in-braces`, `calls-that-never-come-back`, `call-without-value`, `macro-prints`, `variables-of-blocks`, `values-of-a-try` and `open-field-is-any` | built, and its near tests run. The owner approved the land. It is place 23. |
| `tables-ask-first` | Giulia memory profiler | the compiler asks for a table of methods before it makes one: 122 MB in place of 644 MB for the library with one print | built. Its land needs a word of the owner. |
| `marks-without-copies` | Giulia memory management | step 2 of [less garbage](../../plan/pending/the-compiler-makes-less-garbage.md): one `set` of the compiler makes 6.7 GB in place of 7.6 GB. The first request on the whole editor after a new version of Giulia needs 31 s in place of 65 s. | built: the first check of the compiler needs 5.9 % fewer instructions, and a load of 10,000 functions 9.0 % fewer. It comes after place 28, and the land needs a word of the owner. |
| no name yet | Giulia compatibility | step 3 of [the tests of Julia](../../plan/pending/the-tests-of-julia-measure-the-language.md): a run of each night counts the checks of Julia that pass | in work since 2026-12-30. |
| `dictionary-of-open-pairs` | Giulia cells test | `Dict(:width => 1, :title => "x")` is a `Dict{Symbol,Any}` | built. It is a part of place 31. |
| `struct-with-its-own-type` | Giulia update struct | a `mutable struct` with a field of its own type | built, and its near tests pass. It is a part of place 31. |

## The branches at rest

Work on most of them stopped on 2026-12-25, because the editor goes first. Each one needs a merge with the `main` of today, and then its checks again.

| Branch | Session | What it holds | Land |
| --- | --- | --- | --- |
| `old-value-list` | Giulia update struct | step 3 of [a changed struct in a live program](../../plan/pending/a-live-program-takes-a-changed-struct.md): the list of old values, and the repair of fault 118 | approved on 2026-12-25. It is place 32. |
| `store-identifier` | Giulia team | step 2 of [the copy between two stores](../../plan/pending/a-store-copies-the-versions-of-another-store.md): the small number of a thing counts in its store | It rests, because [the plan of the names](../../plan/pending/a-name-belongs-to-a-namespace.md) removes the small numbers. The plan says which part stays. |
| `function-argument-sets` | Giulia restrictions | step 3 of [the restrictions of a function](../../plan/pending/a-function-keeps-a-set-of-restrictions.md); it holds two commits of `function-values` | not finished |
| `names-all-probe` | Giulia server faults | the probe of [the compiler names all reasons](../../plan/pending/the-compiler-names-all-and-never-picks-one.md) | not finished |
| `simple-code-probe` | no session | shorter code of the compiler and the server | not finished |

## The order since 2026-12-29

The owner wants a more complete executable of ProjecturEd first, with the assistant in it. The owner also said on 2026-12-29: more features of the language and a better converter make it easier to use other existing programs of Julia, and this does not have to reach all of them. The 19 processors that the agents share are the limit. So:

1. **The places 22 to 32 land one behind the other.** Their long runs go in the order of the places, one at a time for each session.
2. **The tests of ProjecturEd that can not run yet** come next: the written text of code, new code in a program, and the converter for quoted code, for the list of the loaded packages, and for a module as a value.
3. **The requests of the whole editor get faster:** the kept answers of a test, tests that make only the code that they call, and a build that copies what did not change.
4. **`exact-codes-for-each-method` and `compiler-says-what-it-needs` go on,** and their lands come after place 28.
5. **The plan of the names and versions goes on beside this.** The owner wants it before other work on the stores.
6. **All other branches wait.** They bring nothing that the executable needs now.

## Proposals that wait for the owner

- **The repairs of the other open faults** below. None starts without a word.
- **A near name for each missing name** in a message: a function, a struct or a field, such as `width` for `widht`. No message has one today, and the store has no list of all names.
- **56 test sets of ProjecturEd** ask Julia how many bytes a call takes, how large a value is, or which methods a function has. Giulia has no answer for these questions yet. The proposal starts with the count of the bytes.
- **The limits of the tests that hold the whole compiler.** With the search for free memory of today, the four files need 2,766 to 2,938 MB. So their limits of 5,000 and 4,500 MB can go back to the common 3,500 MB, when a run with the `main` of today gives the same numbers.
- **The speedup for real commits:** row 5 of [the numbers in the roadmap](../../plan/pending/the-roadmap.md#72-the-numbers-come-next). It starts when the whole program and its tests run in Giulia.
- **The exact comparison** of ProjecturEd in Giulia and in Julia. It waits until the numbers of both are close.

## The open faults

This list comes from the notes of the sessions. "Giulia adversarial" ran its 122 programs on the `main` of 2026-12-29, 20:58, so each row with a file name in it is open in that state. A row without a file name comes only from the notes.
A file name is a program in the folder `test/adversarial/` of the branch `adversarial-faults-tuples`, which is on the computer of the owner.

**The repair exists, and it is not on `main`:**

| Faults | The repair is on | It comes with |
| --- | --- | --- |
| 340 | `merge-brings-reached-methods` | place 22 |
| 265, 358 | in work by "Giulia ranges and lists" | its land |
| 399 | `choice-in-a-default` | its land |
| 401 | in work by "Giulia compatibility" | its land |
| 266, 388 | `abstract-vector-value` | its land |
| 323 | `compiler-says-what-it-needs` | its land |
| 107 | no branch | no land brings it: the repair changes only the server in Julia, so the fault stays open until that server is gone |
| 118 | `old-value-list` | place 32 |

**A wrong result without an error.** These come first.

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 342 | with `Round <: Shape`, `pick(::Union{Type{<:Shape},Type{Round}})` wins against `pick(::Type{<:Union{Round,String}})` for `pick(Circle)`, and Julia takes the other one. The cause: Julia leaves out a member of a union that is below another member. The owner chose the rule of Julia on 2026-12-30, and the repair is in work on `short-unions`. | a program from "Giulia server faults" |
| 405 | `[(k = i; try; error("three"); catch i; end; k) for j in 1:2]`, where `i` has the type `Int` before: the second element is an address of the memory as a number. The other forms of a `catch` with the name of a variable that the tests have are right. The repair comes on `first-value-from-a-closure`. | programs from "Giulia text and number" |
| 467 | `f(::Box{<:T}) where {T<:Vector}` wins against `f(::Box{<:S}) where {T, S<:Union{Nothing,Vector{T}}}` for `f(Box{Vector{Int}}([1]))`. Julia finds no winner and throws a `MethodError`. The repair of fault 460 on `limit-in-braces` covers it. | the random pairs of `make_random_method` in [TypeParameterComparison.jl](../../test/TypeParameterComparison.jl) |
| 407 | a test whose process a function of C ends has a wrong outcome: `ccall(:exit, …)` with the number 0 counts as passed | a program from "Giulia server faults" |
| 401 | `Some([1]) == Some([1])` is `false`, and Julia gives `true`: the library has no `==`, `isequal` and `hash` for `Some` | a call of one line from "Giulia compatibility" |
| 380 | `Vector{<:Any} === Vector` is true, and Julia gives false. `==` is right. | a program from "Giulia memory profiler" |
| 335 | `Own[value for value in values]` does not call an own `convert` for the elements | `ListFromRuleWithConvert.jl` |
| 325 | in a request, the default value of an argument or a keyword of a closure does not see a variable of the instance: `((x; size = count) -> x + size)(1)` takes the function `count` of the program. The repair is on `new-code-in-a-program`. | two calls from "Giulia executable" |
| 210 | a saved program that is loaded again can have an open name where the number of a field was | the random comparisons of a night |
| 131 | a field `Union{Integer,T}` that gets `2.0` throws a `MethodError`. Julia changes the number to `2`. | `NumberInUnionOfParameter.jl` |
| 181 | `Ref{Any}()` throws. Julia makes an empty reference. | |
| 103, 163, 265 | the exception has another type or another place than in Julia | `BoundsErrorOfParts.jl`, `WriteIntoFieldOfType.jl`, `OwnConvertOfValues.jl` |
| 121, 125 | a name or a text in an error message is not the one of Julia | `NameOfCharacterError.jl`, `IndexTextWithOwnShow.jl` |

**A crash, or a stop of the server or the compiler.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 124 | `IOContext(io, :compact => true)` with an `io` without a type ends in the server, and the edit is lost | `ContextOfOpenOutput.jl` |
| 341 | `f(x; ()...)` with an empty tuple ends the run. Julia takes it. | a call of one line |
| 399 | a local function whose default value has a choice, such as `add(value, step = size > 1 ? size : 2)`, ends the edit with a fault in the server | `ChoiceInDefaultOfLocalFunction.jl` |
| 402 | `giulia explain` ends with a segmentation fault when its run calls a function without code that gives a struct with more than two numbers. The owner approved a repair on a branch. | a program from "Giulia memory profiler" |
| 183 | two abstract types that are each other's supertype can use the whole stack of the compiler | |
| 186 | `explain … --facts` for one method of a large program ends in the server | |
| 201 | the loop `1:fieldcount(typeof(value))` for a value without fields ends in the server | |
| 295 | the server in Julia stops with `KeyError: key "Closure " not found` when a closure with an error goes to a method with a type parameter. The server in Giulia gives the correct answer. In a comparison of both servers, 76 of 701 random programs met this fault. | `const TABLE::Int = call_it(() -> missing_size)`, where `call_it(compute::F)::Int where {F}` calls `compute()` |
| 261 | a dictionary that gets a value of a wrong type can end the run, and no `catch` sees it. A `Vector{Int}` in a place of a `Vector{Function}` ends the run too, and Julia throws a `MethodError`. | `DictionaryValueWithOtherType.jl` |

**A program that Julia takes, and Giulia refuses.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 36 | in an instance, a later request can not call a closure of an older request that reads a field: `read = y -> y.size`, and then `read(label)` | `ClosureOfRequestWithField.jl` |
| 94 | a keyword with the type of a struct without its braces gets a value of an open type. The test is blocked, and no answer names an error. | `KeywordOfOpenType.jl` |
| 147, 148 | a method with a parameter `Ptr{T}`, and `unsafe_convert(Type{Ptr{T}}, x)` in an open call | |
| 158 | `kind(a, b)` with a type in the variable `kind`: step 4.5 of the plan of the calls | |
| 195 | an edit that brings a missing type and its method again is refused | |
| 218 | an own method such as `Base.Float64(::S)` makes `isapprox` of the library report an error | |
| 219 | Giulia and Julia do not agree about three unusual texts | the random comparison `reader` |
| 236 | `giulia build` refuses a start function that ends with `return nothing` | |
| 263 | `Box{T}(value)` with a `T` that only the run knows, when a second method with one argument exists | |
| 266 | an open value for a field `AbstractVector`, when the program has its own `convert` for such types | `ConvertOfTheEditor.jl` |
| 273 | a constructor with a default value does not take the place of the shorter one | |
| 276 | the reader refuses `program. .. , slot` | |
| 326 | a method of an operator such as `+` waits for another method of it that never fits, when that one has a type that is not in the language yet. With a plain name in place of the operator, it does not wait. | `OperatorBesideMissingType.jl` |
| 395 | in code, so in `parse_code`, in a `quote` and in the parts of a macro call, a `begin` block takes `h(y) = y` and refuses `function h(y) … end`: `f(x) = begin; function h(y) return y end; return h(x) end`. A program takes both. It holds for the `begin` of a function with `=`, also of a local one and of one in the head of a `let`, and for a `begin` that stands alone in a `quote` block. For `y = begin` in a function, the message speaks about the call of a macro. A `begin` behind an `->` is right. | 8 forms at 7 places from "Giulia executable" |
| 447, 479 | an instance and `giulia run` stop at a type that no code of the run named before, as `Pair{Symbol,Int}` in a loop over a `Dict` whose variable has no type, and as in `sum(x + 1 for x in items)` with an open `items`. A test and an executable pass. The open question is in the plan [an instance asks the server for a type](../../plan/pending/an-instance-asks-the-server-for-a-type.md). | the table in the plan |
| 404 | in code for a macro, the call of a function before a later `local` with the same name is refused | a program from "Giulia adversarial" |

**A message, a report or an order that is not right.** The program itself is right.

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 123, 247 | a message shows an internal name such as `~hjklq4avaq` or `%placed(…)`. 140 is the same as 123. | `InternalNameInExecutable.jl`, `PlacedCallInExplain.jl` |
| 156 | the server in Julia writes `NamedTuple{…}`, and the one in Giulia `@NamedTuple{…}` | a known cause of the random comparisons |
| 166 | an executable cuts a long message inside a character | `CutTextInExecutable.jl` |
| 167 | two messages do not say what to write | |
| 168 | `giulia profile --all` reports `unknown` for a function that only prints | |
| 294 | `explain` says that no changed function made the difference, when a changed function took another count of random numbers or gave `Random.seed!` another number | a program of 10 lines from "Giulia CI"; `tasks` with the seeds 290062 and 290448 |
| 469 | the print of a union has another order than in Julia: `Vector{Union{Int,Box}}` prints as `Vector{Union{Box, Int64}}`, and Julia writes `Vector{Union{Int64, Box}}` when `Box` holds an address. Giulia sorts by the text only. Julia puts the types with one value first, then those that are plain bits, then all others, and sorts by the name in each of these groups. | a program of 3 lines from "Giulia compatibility" |
| 175 | a warning that does not come | `WarningForMethodsWithTypeParameter.jl` |
| 51 | the warnings of an exact code after an edit are not those of a new branch with the same text | `WarningAfterEdit.jl` |
| 58 | one text gives two different answers in new branches. The plan [the compiler names all](../../plan/pending/the-compiler-names-all-and-never-picks-one.md) repairs it. | `SameAnswerForOneText.jl` |
| 340 | `merge --only X --with-used` leaves an own `isless` behind when a test uses `sort` | a program from "Giulia team" |
| 357, 370 | after a start by its memory limit, `uses` of the server in Julia misses a caller of a struct with an error. The two servers name other callers of a method with an error. | the random comparisons of a night |
| 371, 373 | the reader takes `[f()do end for x in c]`, and Julia refuses it. Two rare control characters in a text get one note more after a print. | the random comparison `reader` |
| 180, 196 | the lists of the open uses and of the callers are not exact after an edit | the random comparison `servers` |
| 182 | `set` shows no error for five forms that are missing, and the run stops there | |
| 202 | an exact code of a method has an error that the method does not have | |
| 211, 212 | `uses` leaves out a use of a field, and the caller of a condition | the random comparisons of a night |
| 213, 214 | a load or an edit gives two definitions in another order | the random comparisons of a night |
| 216 | the facts of methods that call each other depend on their names | a known cause of the random comparisons |
| 220 | a refused merge does not say why | |
| 253 | the reader takes `const (+) = 1` | |
| 318 | `show` and the list of the callers name an exact code that nothing calls any more | a program from "Giulia type parameters" |
| 368 | after an edit, `show` can name a caller whose last call went away, because the store keeps the code of the caller. Two forms of a repair lost right callers, so neither is on `main`. | the random comparison `callers` |
| 322 | the text of an exception shows a function as its type: `width <: Int` gives `TypeError(:<:, "", Type, typeof(width))`, and Julia gives `TypeError(:<:, "", Type, width)` | a call from "Giulia text and number" |
| 397 | the message of an ambiguous call names another pair of methods when the structs or the methods stand in another order | the random comparisons of "Giulia bootstrap" |
| 398 | the list of the waiting calls after a stop leaves out a function whose last call gives the result of the run. The owner approved a repair on a branch. | a program from "Giulia macro" |
| 406 | a macro gets another tree than in Julia for a function in parentheses behind a mark: `@n @inline (function g(x) … end)` arrives as `g(x) = begin … end` | the random forms of "Giulia compatibility" |
| 408 | `Any[part for part in parts]` calls `iterate` before `length`, and Julia calls `length` first. Only an own `length` that throws or prints shows it. | a program from "Giulia macro" |
| 409 | the refusal of the name of a function, such as `a function can not have the name IteratorSize, because Julia uses it`, names no line | the converted packages of "Giulia converter" |
| 393 | a call that fills in a default value for a method that only throws is refused | a program from "Giulia adversarial" |
| 323 | a default value with a list and a loop, such as `squares = [x * x for x in items]`, takes a hint out of a later error message of the method. The repair is on `compiler-says-what-it-needs`. | a program of 5 lines from "Giulia facts" |
| 390 | in code for a macro, some forms print in another form with the same meaning, for example `f(x::Any)` as `f(x)` and `f(a, k = 1)` as `f(a; k = 1)`. Julia gives a macro another tree for them. No macro runs in Giulia yet. [The rules of the macros](../package/compiler/language.md#macros) have the list. | 334 of 11,504 random texts with macros |
| 329 | an own function with the name and the types of a function of the library replaces the one of the library, when the library was there first. So an own `isspace` changes the result of `strip`, without a message. In the other order, both stand beside each other, as [decision 56](../design/architecture-decisions.md#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies) says. The owner decided on 2026-12-29 that the library gets no special rule. Step 3 of [the names and versions](../../plan/pending/a-name-belongs-to-a-namespace.md) closes this fault. | `OwnNameOfLibrary.jl` |

**A cost, a test or a tool.**

| Fault | What goes wrong | What shows it |
| --- | --- | --- |
| 400 | a `set` that changes nothing stores none of the answers that it computed, so the next equal request makes them again: 29 s for the whole ProjecturEd | two equal requests from "Giulia optimization" |
| 185 | the internal checks stop at a program with a type error, and the answer is right | |
| 215 | an executable from before an edit does not come again with the same bytes | the random comparisons of a night |
| 280 | the comparison `program-merges` finds a wrong version of a part with the seed 1064. The cause is not known. | the random comparisons of a night |

**Not clear.** Each one needs a small program first: 164 (a stop in a check of a condition for a closure without arguments), 179 (the memory of the
server grows with each build of a whole program), 200 (a server reached 4 GB with questions about a large program), 227 (a new store blocks 30 functions and names no error).

**Known limits.** The documents name them, and no repair is planned: 106 (a run can not make the type of an array that no text of the program names), 162 (a kept type whose struct got another
number of parameters), 169 (a method that calls itself with deeper and deeper types). A limit without a number: `Dict{Int,Function}(1 => (() -> count))` is refused with a message.

## The next free numbers

A branch can hold a number that `main` does not have yet. So ask the coordinator for a number, and do not take one from `main`. The number 290 is used: it was an operator as the name of a field, and Giulia refuses that on purpose. The number 305 is kept for a red `NewServerTest` at GitHub, if its cause is not fault 300. The number 307 is used: it was a false alarm of the comparison `own-errors` with the seed 202612290529, and no fault of the compiler. The number 389 is used: Julia takes `if found &&:!g(found)`, because it ends the condition behind the quoted operator, and Giulia refuses this text. The owner decided on 2026-12-30 that the parser stays as it is, and the comparison `reader` knows the difference.

| Kind | Next free |
| --- | --- |
| fault | 410 |
| decision | 347 |
| kind of a question | 61 |
| kind of a node | 73 |
| entry of the machine | 188 |
| helper | 151 |

Two numbers of decisions change before their land, because `main` or another branch has them: 290 of `exact-codes-for-each-method` becomes 299, and 284 of `argument-keys` becomes 298. Decision 300 belongs to `compiler-says-what-it-needs`, and 304 to `live-values`. 306 is `connections-and-watches`: all monitors of a program share one open file. 307 is `rules-without-brackets`: a rule without brackets is a call of the library. 308 is `number-in-a-type`: a number as a type parameter of a struct. 309 and 310 belong to the tests that make only the code that they call. 311 is `rules-without-brackets` too: `...` takes each value that a `for` loop takes. 312 is `dates`, 313 is `test-folders`, 314 is `equal-closures`, 315 is `build-copies-parts`, and 316 is `number-in-a-type` again: `nameof` and similar questions take a value whose type only the run knows. 317 is `missing-form-is-an-exception`, 318 is `dictionary-of-open-pairs`, 319 is `struct-with-its-own-type`, and 320 is `callers-of-a-name`. 321 is on `main`, and 322 is the plan of the names and versions, whose step 2 is in work. 323 is `choose-by-tuple-parts`, 324 is `variables-of-blocks`, 325 is the rule for the variables of a `try`, 326 is a check of the stored text at `set`, 327 is step 2 of the matrices, 328 is code for a macro, 329 is the order values of Julia, 330 and 331 are two rules for calls, and 332 and 333 are the two answers about the threads. 334 is `merge-brings-reached-methods`, 335 is `type-as-a-function`, 336 and 340 are `open-field-is-any`, 337 and 338 are `less-work-for-small-requests`, 339 is `namespaces`, and 341 is `open-field-names`. 342 is the join of two functions with one name in a merge, 343 is the limit of 64 nodes of `matrix-of-the-library`, 344 is `long-names-run-again`, 345 is the short form of a union, and 346 is the rule that an old closure stays completely in its old version. The number of a fault 403 is not used. The question kinds have owners too: 55 and 57 are on `main`, 56 is `open-arenas`, and 58 to 60 are `exact-codes-for-each-method`. The node kinds 70 and 71 are `lists-in-brackets`, and 72 is on `main`.
