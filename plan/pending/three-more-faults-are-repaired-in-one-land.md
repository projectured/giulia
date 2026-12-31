# Three more faults are repaired in one land

> **Status (2026-12-30):** the repairs of the faults 271, 354 and 252 are built and joined on the branch `later-repairs` above [the land of the faults of one night](../done/the-faults-of-one-night-are-repaired-in-one-land.md), which goes first. The user
> approved the land and the push, with the conditions of section 1.

## 1. The words of the user

- **2026-12-30, 12:52, "yes, way A":** the design of the repair of fault 252, which is [decision 330](../../documentation/design/architecture-decisions.md).
- **2026-12-30, 13:44, "Yes to all":** the repair of fault 391 on a branch.
- **2026-12-30, 14:25, "Yes to all":** these repairs can land on `main`, each with its push, when all tests pass, no measure is more than 2 % worse than the record, and Giulia refuses no correct program that `main` takes. The large converted
  program must load with no new error. Fault 391 lands only in a form that refuses no such program, and the other three do not wait for it.
- **The user knows one exception:** the repair of 354 refuses calls that `main` takes and stock Julia refuses. They were 329 of 882 random calls of this one form.

## 2. The faults

| Fault | What went wrong | The repair |
|---|---|---|
| 271 | `NamedTuple{(:a, :b)}((1, 2))` whose result nobody uses stopped the compiler | the reader makes `_ = Tuple(items)` of a statement such as `Tuple(items)` or `NamedTuple{names}(values)` whose value nobody uses |
| 354 | `f(value::Vector{<:Vector{<:Item}})` took a value that stock Julia refuses, and the other way: 412 of 882 random calls | a limit in two braces fits only the same limit |
| 252 | the result of a call could not be used when each method that fits always throws | such a call has the result type "never" and can stand in the place of a value |
| 429 | the server in Julia, which is the model of the tests, named another error for a blocked test than the server in Giulia, when a call with an open type can reach two methods with an error. The answer of the server in Giulia was right. `main` had the fault too. | the server in Julia asks the compiler for the possible methods of such a call. `CheckedProgramTest.jl` has the test, in 8 forms. |

**The repair of 271 changes a text.** `show` and `save` write the statement as the tree has it, and the meaning is the same in Julia:

```julia
Tuple(items)          # what the person wrote
_ = Tuple(items)      # what `show` and `save` write
```

`test_printer_writes_a_tuple_that_nobody_uses_in_one_form` of [PrinterTest.gl](../../test/PrinterTest.gl) reads the saved text again and gets the same text.

**Fault 391 has a branch of its own above this one.** It is the call `pick(1)` that fills in a default value and then selects a method that gives no value: a use of its result ends the run with signal 11. The first form of its repair refused
`pick(items...)` in a line of its own for a list of the type `Vector{String}`, which `main` runs. So the condition of the user does not hold for it.

**One part of it stands here.** With the repair of 252, the method of default values of a function that only throws can be used as a value too. The call can still select another method, which comes back without a value. So the compiler reads the end of such a method from the
method that its call selects (`find_end_result` in `compiler/Keyword.gl`). Without this part, the repair of 252 would let more programs end with signal 11.

**A print can call a method that never comes back.** The program tests with a new seed found this on 2026-12-30. An own `show` that only throws, and then `string(Label(1))`, ended the compiler with "the index -2 is outside". The checks
of `show`, `print` and `showerror`, of a `return` with a print and of an `@invoke` with an open value did not know the answer "never". They give the node its type with `keep_call_type!` now, as each other call does.

**An `end` can call a `lastindex` that never comes back.** The search for the same gap in the other places found this. `item[end]` with such an own method made the compiler use memory without an end: the call became a stop, and the `end` around it did not, so
each new check of the function added one more stop. `list_strict_parts` names the stop as a part of the `end` now. `CallWithoutEndTest.jl` has 116 places where the language calls a method of the program, each one with a method that only throws: `hash`, `iterate`,
`convert`, `getproperty`, the operators, closures, default values, `requires`, `provides` and others. 60 forms with the functions of the library, such as `sort`, `filter`, `get!` and a dictionary, gave the result of Julia too.

**These forms stay refused, as before:** `first != second` and `first >= second` of a known struct whose own `==` or `isless` only throws, `==` of two tuples with such a struct, and `value = push!(item, 1)` for an `item` of an open type. The language makes a
method of its own for these calls, and the compiler does not see yet that this method never comes back.

## 3. The checks

- [x] 354: 1,800 random calls without a difference from stock Julia. Before the repair, 412 of 882 had one.
- [x] 271 and 354: 5 near files, 1,382 checks pass.
- [x] 252: 12 near files, 1,547 checks pass, and 21 forms of calls with a default value: this branch refuses none that `main` runs.
- [x] 6,000 random programs with calls of lists: no program is refused that ran before the repair of 252, and 558 more run. One gives another result than stock Julia, before the repair too (fault 384).
- [ ] The 2,400 programs with default values: no program is refused that `main` runs.
- [x] The large converted program loads with the errors and the warnings of `main`: 0 errors, 0 blocked calls, and 5,469 warnings that are equal line for line.
- [x] One new seed, all tests, and the exact measures against the record of `main`. Done on 2026-12-30 in `language-repairs` with the seed d2cffb8e2. The land runs all tests on GitHub.
