# The converter of ProjecturEd gets smaller

> **Status (2026-12-28):** the owner gave the list of this plan on 2026-12-28 and asked for it "as Giulia takes more code of Julia as it is". Parts 1 to 3 have the word for the work on branches. Part 4 is a report without code. Each land and
> each push needs its own word. The order and the split between the sessions are proposals of the assistant.

## 1. The goal

Giulia takes more code of Julia as it is, so the converter of ProjecturEd needs fewer rules. Most points of the list have a plan already. This file repeats none of them: it says where each point stands, who does it, and when it is done.

Not in this plan: the logger, types and modules as plain values, macros, and ranges of `Float64`.

## 2. The rules for each point

1. The work is in a worktree of its own. Check the point on the newest `main` first, because it can be done already.
2. A test compares the feature with stock Julia, with known and with open types.
3. No build and no run gets slower. The exact measures show it, one time for each branch.
4. The plan of the point names the forms of the converter that can go away. Nobody changes the converter in this plan. The refused forms stand in the table `LanguageTable.jl` of the converter.
5. The owner answers before each land and each push.

## 3. The steps

The counts are test sets of the platform of ProjecturEd that stopped at this point on 2026-12-28.

### Part 1: syntax with the meaning of Julia

| Point | State | Where it is planned |
| --- | --- | --- |
| `x += 1` and the other forms of this kind | built on the branch `simple-spellings`, not on `main` | [step 1 of the simple forms](a-program-keeps-the-simple-forms-of-julia.md#5-the-steps) |
| `f(x) = …` at the top level | the same | the same |
| `break` in `for a in list, b in other` ends both loops | the same | the same |

- [ ] **Step 1:** `simple-spellings` gets the newest `main`, the near tests, a seed and the exact measures. *Done when* the owner has the question for the land. *Who:* "Giulia compatibility".

### Part 2: gaps in the types

| Point | Count | State | Where it is planned |
| --- | ---: | --- | --- |
| a type parameter whose value is a tuple, in the place of an open type | 227 | built on `type-of-an-open-tuple`; it lands with the fast build | [part 6.2b of the values](the-language-gets-the-values-of-julia.md) |
| `typeof` of a tuple in the place of an open type | 12 | the same | the same |
| an array of values with different types that only the run knows | 8 | on `main` since 2026-12-28 (decision 285) | P9 of [the code of Julia as it is](the-language-takes-more-code-of-julia-as-it-is.md), step 7 |
| a variable whose later value has a wider type than its first value (fault 259) | 1 method | on `main` since 2026-12-28 (decision 285) | the same step 7 |

- [ ] **Step 2:** the two forms of the tests, 227 and 12, run on the commit of the fast build. *Done when* each form has a small program in the tests and the replacement by hand is named as not needed, or the gap that stays has a number.
  *Who:* "Giulia executable".
- [x] **Step 3:** the array and the variable. `limit = 1` and then `limit = "none"` is a warning since [decision 384](../../documentation/design/architecture-decisions.md#384-values-of-two-types-have-the-type-of-typejoin-and-a-warning) of 2027-01-01. This step has the case where the type of the later value contains the type of the first one, as
  `Vector{Int}` and then `Union{Nothing,Vector{Int}}`: the variable gets the wider type, as in Julia. *Who:* "Giulia plain tuples", after the land of `own-convert`.
  *Work:* the branch `places-with-two-types`. Its parts:
  - [x] **The array:** `[a, b]` has the type of stock Julia for values with known and with open types
    ([decision 285](../../documentation/design/architecture-decisions.md#285-the-array-and-the-variable-whose-values-have-two-types)). 2,800 random groups of two and three values, 1,056 groups with a written open type and 150 arrays with the
    parts of a list are equal to Julia. Found on the way: Julia joins the types from the first value to the last one, and the order counts: `[Any[1], Shape[...], [1]]` is a `Vector{Vector{Any}}`.
  - [x] **The variable** (fault 259), and the form `limit::Any = 1`
    ([decision 285](../../documentation/design/architecture-decisions.md#the-variable)). The cause of fault 259 was a first value whose type only the run knows in part: `[first[1]]` and then a
    `Union{Nothing,Vector{Int}}`. 3,200 random programs with a written type are equal to Julia.
  - [x] **The list of the forms of the converter that can go away,** in the table below. The converter does not change in this step.
  - [x] **The measures** with the first seed (454725a00) against `main` 80511b4f9, all 20 groups. No row is more than 2 % worse by a cause of the branch.

  | What | Worse than `main` |
  | --- | ---: |
  | the instructions of a run, for each of the 14 small programs of the measures | 0.0 % |
  | the instructions of a run of the compiler, `CompilerRounds` | 0.13 % |
  | the instructions of a build after an edit of one function | 0.45 % |
  | the instructions of the first build of the compiler, which has 29 functions more | 0.77 % |
  | the size of `giulia` | 0.98 % |
  | the size of the file of a small program: one page of 4,096 bytes, for the code that joins two types in the run | 1.2 % |
  | the memory of `CompilerRounds` | 1.6 % |

  The row "Bodies: memory of the work" was 2.6 % over its record. On `main` it jumps between the same two values, 21,504 and 22,016 kB.

  **The land has the array, the variable, `range`, `Fix1` and the functions for own collections together,** on top of the fast build. Its seed is bfcd8e0a3. Against the fast build 7289091e0, two rows are more than 2 % worse:

  | Row | Fast build | Together | Cause |
  | --- | ---: | ---: | --- |
  | `CompilerRounds`: instructions of a round, in millions | 16,726 | 17,402 (+4.0 %) | The measure is the difference between 6 and 3 rounds. In this span, the compiler does 33 searches for free memory in place of 32. Over 12 rounds, the whole work is 1.1 % more. |
  | `DictionaryCopies`: the size of its file, in bytes | 539,361 | 550,689 (+2.1 %) | 4,096 bytes for the code that joins two types. The rest is the new methods of `==` for each `AbstractDict` and `AbstractSet`: this program compares values of open types, so its file has each method that can fit. |

  **Fault 279, a wrong check in a test.** Before the land, [HolderTest.jl](../../test/HolderTest.jl) failed in 1 of 6 runs with "copy, PARTNER_AFTER, call 5 (system call 33): two processes did the request".

  - **The cause:** the test kills a holder right after it made a copy for a request. On a busy machine, the copy can finish the edit, send the good answer and end before the holder gets the signal. The server does not know this copy, so the copy
    stays as an ended process, and `check_kills` in [HolderKills.jl](../../test/HolderKills.jl) takes it for a second process that did the request.
  - **The proof:** with a tracer that kills the holder only after its copy ended by itself, the message comes in 3 of 3 runs, with this branch and with the fast build. The store has the edit one time in each of these runs. Without this tracer, 40 of 40 runs of the case are good on each side.
  - **The repair**, which the owner approved on 2026-12-28: [KillAtCall.c](../../test/KillAtCall.c) counts the processes that get the request after a holder made its copy for it, and the check reads this count when the agent has its answer. The server and
    a holder make a copy only for a request, so each one counts. The way in which a copy ended says nothing: a copy can also get the signal after its good answer.
  - **The proof of the repair:** the case `copy` with three other tracers, on 2026-12-28.

    | The tracer | The old check | The new check |
    | --- | --- | --- |
    | the holder gets the signal after its copy ended by itself | 4 wrong reports in each of 6 runs | no report in 6 runs |
    | the copy gets the signal at its last system call, after its answer, and then the holder | 4 wrong reports in each of 6 runs | no report in 6 runs |
    | the byte with which a holder says that it makes the copy gets lost, so the server gives the request to a second process | 4 reports | 4 reports |

  The new forms bring 8 test sets of the kernel and 12 of the platform past their first cause, the array. No test set stops at the variable as its first cause, only one method of the editor does. This count comes from the runs of the
  converter with Giulia 046972585 and 41dedcc6d. A test set can stop at a later cause.

  I counted the uses in the text that the converter made of the whole platform with its tests, 27,018 functions, on 2026-12-28 at 02:15. The lines are those of `tool/converter` at 7819ce177, with their comments.

  | Form of the converter | Uses | Lines | What takes its place |
  | --- | ---: | ---: | --- |
  | `list_values` and `make_value_list`, for `[a, b]` with variables | 48 | 28 | `[a, b]`, as in the source |
  | `has_two_structs` and `find_made_struct`, which write `collect_shared((a, b))` | 34 | 19 | `[a, b]`. Its type is now that of Julia also for two types of one family, which `collect_shared` does not give |
  | four branches of `write_list!`, and the form `:open_list` with its two messages and its reason | | 8 | nothing |
  | `x = open_value(first)`, for a variable whose later value has another type | 670 | 0 | `x::Any = first`. The lines of the converter change their form and stay |
  | **Together** | **752** | **55** | |

  - **`open_name!`, `write_first_value!` and the set `opened_names` stay,** because P8 keeps the case: Giulia refuses the variable first, and the converter writes the type then. Only the first line gets the type, also when the first value comes
    from two branches: a second `x::Any = value` is an error in Julia and in Giulia. The function `open_value` stays too, because a part, an argument and a target of an index use it.
  - **The converter drops the type of `x::Type = value` in the source** and has the reason `:type_assertion` for it. It can write the form as it stands now. No function of the editor has such a variable today, so this frees no definition.
  - **The 607 calls of `narrow_list` and `narrow_filled_list` stay after this step.** They are lists from a comprehension, and these get the type of Julia with the branch `ranges-and-lists`. After its land, these two functions,
    `narrow_to_first`, `collect_shared` and `find_shared_type` can go, 66 lines more.

### Part 3: functions of the library with the results of Julia

| Point | Count | State |
| --- | ---: | --- |
| `String(bytes)` for a `Vector{UInt8}` | 6 | the language takes only `String(copy(bytes))`, because Julia empties the array. The new form must empty it too |
| `eachindex(text)` with one value | 3 | on `main` since f18521cf3; the count comes from an older `main` |
| `range` with `length`, for whole numbers | | on `main` since 2026-12-28. The form for `Float64` is not in this plan |
| `Base.Fix1` and `Base.Fix2` | | the library has both structs since 2026-12-28, with the names `Fix1` and `Fix2` |
| `round` with `sigdigits`, `tryparse(Bool, …)` | | not built. Both are parts of the language, so the compiler changes |
| `IOBuffer(text)`; `write` of a character, a number or several values into an `IOBuffer` | | not built. The checker refuses them, so the compiler changes |

- [ ] **Step 4:** the points without a change of the compiler, in one branch without a seed. *Who:* "Giulia ranges and lists", in [the plan of the functions that the library lacks](the-library-gets-the-functions-that-it-lacks.md).
- [ ] **Step 5:** the points with a change of the compiler, in a second branch. *Who:* the same session.

### Part 4: reports, no code

- [ ] **Step 6:** why a call of a function value takes no keyword, and why a closure can have none: the decision or the technical reason, and what support costs. Known: "keywords in a call of a value" is refused since the closures
  came, and step 8 of [the code of Julia as it is](the-language-takes-more-code-of-julia-as-it-is.md) already plans keywords for local functions. *Who:* "Giulia operation functions".
- [ ] **Step 7:** the design for lists from a rule, `[f(x) for x in items if …]`, with the element type of an empty list. It exists: [part 4.3 of the values](the-language-gets-the-values-of-julia.md#lists-from-a-rule). The form in brackets is
  built on the branch `ranges-and-lists`, which is not on `main`. The report shows the design, what is built, and the rule for the empty list beside that of Julia. *Who:* "Giulia ranges and lists".

## 4. The order

The binary of ProjecturEd and its tests go first. So step 2 comes at once, because it only checks. Steps 4 and 3 follow, because they free tests. Step 1 needs a seed and lands with the next pair after the fast build. The two reports need
little work and can come at any time.
