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
| an array of values with different types that only the run knows | 8 | planned, not built | P9 of [the code of Julia as it is](the-language-takes-more-code-of-julia-as-it-is.md), step 7 |
| a variable whose later value has a wider type than its first value (fault 259) | 1 method | planned in part | the same step 7 |

- [ ] **Step 2:** the two forms of the tests, 227 and 12, run on the commit of the fast build. *Done when* each form has a small program in the tests and the replacement by hand is named as not needed, or the gap that stays has a number.
  *Who:* "Giulia executable".
- [ ] **Step 3:** the array and the variable. P8 stays: `limit = 1` and then `limit = "none"` is an error that names the form `limit::Any = 1`. New is only the case where the type of the later value contains the type of the first one, as
  `Vector{Int}` and then `Union{Nothing,Vector{Int}}`: the variable gets the wider type, as in Julia. *Who:* "Giulia plain tuples", after the land of `own-convert`.
  *Work:* the branch `places-with-two-types`. Its parts:
  - [x] **The array:** `[a, b]` has the type of stock Julia for values with known and with open types
    ([decision 285](../../documentation/design/architecture-decisions.md#285-the-array-and-the-variable-whose-values-have-two-types)). 2,800 random groups of two and three values, 1,056 groups with a written open type and 150 arrays with the
    parts of a list are equal to Julia. Found on the way: Julia joins the types from the first value to the last one, and the order counts: `[Any[1], Shape[...], [1]]` is a `Vector{Vector{Any}}`.
  - [x] **The variable** (fault 259), and the form `limit::Any = 1`
    ([decision 285](../../documentation/design/architecture-decisions.md#the-variable)). The cause of fault 259 was a first value whose type only the run knows in part: `[first[1]]` and then a
    `Union{Nothing,Vector{Int}}`. 3,200 random programs with a written type are equal to Julia.
  - [ ] **The measures,** and the list of the forms of the converter that can go away.

### Part 3: functions of the library with the results of Julia

| Point | Count | State |
| --- | ---: | --- |
| `String(bytes)` for a `Vector{UInt8}` | 6 | the language takes only `String(copy(bytes))`, because Julia empties the array. The new form must empty it too |
| `eachindex(text)` with one value | 3 | on `main` since f18521cf3; the count comes from an older `main` |
| `range` with `length`, for whole numbers | | not built. The form for `Float64` is not in this plan |
| `Base.Fix1` and `Base.Fix2` | | the library has the struct `Fix2`; a program cannot name it yet |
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
