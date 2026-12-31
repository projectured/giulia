# A `declares` holds a list of facts

> **Status (2026-12-31):** the owner approved the form on 2026-12-31. The decision is number 370. The work is on the branch `facts-with-not`, on
> `joined-language-4` e35a1f05a.

## 1. The goal

A method says facts about itself in a `declares`. Before this plan, each line had one fact and its values in one list, as in `declares(throws, NotFound)`, and
the four words for "this can not happen" had four forms: `no_outside_effect`, `reads_only`, `throws_nothing` and `makes_nothing`. A reader had to know the four
pairs.

This plan answers one question: **can one rule say each fact, in a form that is also a correct expression of Julia?**

```julia
declares(!outside_effect, throws(NotFound), ends(measure = count))
```

## 2. What is decided

| Decision | Source |
|---|---|
| `!` means "can not happen". `!outside_effect`, `!writes`, `!throws` and `!makes` take the place of the four old words, which go away | the owner, 2026-12-31 |
| A comma means "and". The values of a fact stand in parentheses: `writes(counter, Shape.size)`, `throws(NotFound, DivideError)`, `makes(bytes = 48)`, `ends(measure = n)`, `ends(depth = 50)` | the owner, 2026-12-31 |
| There is no "or". A `!` before a word that promises something, such as `!ends` and `!same_result`, is an error | the owner, 2026-12-31 |
| `keeps` and `restrictions` have the same words. The name of a set stays, as in `keeps(Query, ends)`. `declares(outside_effect)` does not change | the owner, 2026-12-31 |
| The meaning of the facts does not change: the same summary, the same machine code and the same check at the safety level 2 | the owner, 2026-12-31 |
| Saved files with the old words are refused | the owner, 2026-12-24: no backward compatibility yet |
| **P1.** A method can have more than one `declares`, each with its comment. The lines stay as the author wrote them. The same fact in two of them is an error | proposal |
| **P2.** The word of a fact has its `!`: the compiler knows the word `!writes`, and not the word `writes` with an operation around it | proposal |
| **P3.** `writes(Shape.size)` stays the form for a field, also when plain Julia can not run it (section 4) | proposal |

## 3. The design

- **The tree.** A `NODE_DECLARES` has one child for each fact, a `NODE_FACT`. The `name` of a fact is its word, and its children are its values: first each value
  without a name, then each value with a name. A `NODE_KEEPS` and a `NODE_RESTRICTIONS` hold words as before.
- **One function gives the facts of a body,** `list_declared_facts`. Each part of the compiler that looks for a fact asks it, so no part walks over the lines.
- **The store needs no one form.** It keeps the declarations of a method as one part, line for line, and a merge compares this part as a whole. Two texts with
  the same facts in other lines are two texts with one summary.
- **A `!` before another word is an error of the reader,** at the `!`. The message says which words take a `!`.

## 4. The program in plain Julia

The form is an expression of Julia, so a program runs there with a few definitions, such as `const outside_effect = true` and `declares(_...; _...) = nothing`.
In Julia 1.14, `!` before a function gives a function, so `!writes` needs no definition of its own.

One form does not run: `writes(Shape.size)`. Julia evaluates the values of a call, and a type has no field `size`. The other way is a pair, `writes(Shape => :size)`.
A rename of the field follows the field in `Shape.size`, because it is a use of the field as each other one.

## 5. The steps

- [x] **Step 1: the compiler.** The tree, the reader, the printer, the code values, the checker and the restrictions, with the uses in the tests and in the
  programs. A script changed the uses.
- [x] **Step 2: stock Julia.** `src/ConditionChecks.jl` and the comparisons read the new form.
- [x] **Step 3: the documents.** `language.md`, the guides, the help, and decision 370.
- [x] **Step 4: a test in plain Julia** with the definitions of section 4: `compare_facts_in_plain_julia` in `comparison/LanguageComparison.jl` takes them from `language.md`.
- [x] **Step 5: the measures and the comparisons:** `exact` against the base, and random programs with facts.

## 6. What the work found

- **A report shows the fact, not the line.** A line can have three facts of which two hold, so the expression of a report is `!writes` or `ends(measure = count)`.
- **The text for LLVM is the same, letter for letter.** 40 random programs with 338 facts ran through the compiler of the base in the old form and through this one in the new form, with one fact in each line. Their 7,195
  functions without an error have equal texts, and the same 300 functions have an error in the same line.
- **The random comparisons show no difference:** `reader` 8 rounds, `printer` 2, `language` 2, `conditions` 8, `binder` 16, `queries` 120 and `questions` 16. A round of `conditions` or `questions` can need more than the 120 s
  of the short run when the machine has other work, so these ran with `--limit 600`, as at GitHub.
- **The comparison `binder` must read a `declares` over more than one line,** because the printer breaks a long one behind a comma.
- **In a code value, the `!` is a call,** as in each other code of Julia: `:(declares(!writes))` has a call of `!`. The writer of a code value writes `!writes` without parentheses, because
  `(!writes)` is no fact.
- **A set with `ends` needs a proof.** So the program of step 4 gives its set to a method without a cycle of calls, and `declares(ends(measure = count))` stays the promise of a method that calls itself.
- **`keeps(area, !writes)` runs in plain Julia only behind a method of `area`,** because the name must exist there. `language.md` says it.
- **The pending plans of other work keep the old words.** Each one belongs to the session that does its work.
- **ParseCodeTest fails on the base e35a1f05a too:** the code of `x -> (z = x)` has a `return` that the parser of Julia does not write. This plan does not change it.
- **`exact` shows no cost:** of the 187 rows, one row of instructions is more than 0.5 % above the base e35a1f05a: the `set` of one edit of the compiler, with 11.34 M before and 11.49 M after, 1.3 %. Its five
  repeats have the ranges 11.32 to 11.44 M and 11.43 to 11.62 M. The two rows of an edit of an older program jump between 157.9 M and 163.7 M on the same code, one up and one down, so they say nothing here.
