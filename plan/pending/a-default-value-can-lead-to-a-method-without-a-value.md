# A default value can lead to a method without a value

> **Status (2026-12-30):** built on the branch `call-without-value`, above [the three repairs that land before it](three-more-faults-are-repaired-in-one-land.md). The checks of section 3 are open.

## 1. The fault and the words of the user

This is fault 391. The call `pick()` fills in the default value and then selects a method again. The compiler took the end of the first method for the end of the call:

```julia
function pick(size = 5)
    return "first"
end
function pick(size::Int)
    length("ab")
end
```

The run of `value = pick()` ended with signal 11, because `pick(size::Int)` wins and gives no value. A line `pick(items...)` with an empty `Vector{String}` stopped with "no method fits the call pick()", where stock Julia goes on.

- **2026-12-30, 13:44, "Yes to all":** the repair on a branch.
- **2026-12-30, 14:25, "Yes to all":** the land on `main` with its push, when all tests pass, no measure is more than 2 % worse than the record, and Giulia refuses no correct program that `main` takes.
- **2026-12-30, 15:03, "Yes, it's way A":** the edit refuses a use of the value when a default value can lead to a method without a value, also when the run would never select this method. This is the one exception to the condition above. It is a part of
  [decision 131](../../documentation/design/architecture-decisions.md).

## 2. The repair

- [x] **The end of a call that fills in a default value** is the end of the method that it selects (`find_end_result` in `compiler/Keyword.gl`). The selected method can have a part that repeats, a keyword, or a default value itself.
- [x] **A call with a list in a line of its own needs no value.** The made tree has a `return` for the call of each count. When one of these calls comes back without a value, `drop_list_results!` in `compiler/ListCall.gl` puts each call into a line of its own, and the
  compiler checks the tree again. The writer of the code and the facts need no change for this.
- [x] **The message** of a use names the reason, also for a call with a list: "pick(Vararg{String}) gives no value; a method that can fit has no `return` with a value".

**Not in this land:** fault 393, a default value of a method that only throws, needs a word of the user.

## 3. The checks

- [x] The near files: 9 files pass. `CallWithoutEndTest` failed in line 299: Giulia gives "done" and Julia throws a `MethodError`, because Julia loses the last value of a call such as `pick(items..., "a")` when it copies a function with this call into its caller. The land `language-repairs` writes `@noinline` before this function in the test, and then the file passes. `DefaultValueOfQuietMethod.jl` of "Giulia adversarial" passes. In `ErrorMethodWithDefaultValue.jl`, 8 of the 16 forms have an error of their own, which `main` finds too: `find_message` gives an Int or a text and needs `::Any`. The other 8 pass.
- [x] 6,000 random programs with calls of lists: no program is lost, and 600 more are right. One has another result, which is fault 384 on both sides.
- [ ] The random programs of "Giulia adversarial": 3,600 with calls of lists and 2,400 with default values. Each program that `main` runs and this branch refuses is a use of a value as in section 1.
- [ ] The 11 programs that end with signal 11 on `main`.
- [ ] The large converted program loads with the errors and the warnings of `main`.
- [x] One new seed, all tests, and the exact measures against the record of `main`. Done on 2026-12-30 in `language-repairs` with the seed d2cffb8e2. The land runs all tests on GitHub.
