# A closure gives a variable its first value

> **Status (2026-12-30):** two repairs on the branch `first-value-from-a-closure`. The user approved the repair of fault 421 (22:13 UTC) and of fault 422 (22:17 UTC), both on this branch. The land needs a
> word of its own.

## 1. The two faults

**Fault 421: the compiler stops when a closure gives a variable its first value.** This function is correct in Julia:

```julia
function count_letters(text::String)
    local found
    return call_with(text) do part
        found = ncodeunits(part)
        return found * 2
    end
end
```

`main` answers with `a fault in the server: the index 0 is outside, the number of elements is 773`. The store and its history do not change, and the server goes on. But the edit is refused, and the
answer does not say which code causes it.

The same happens when the assignment before the closure stands in a branch that a test of a type takes out, such as `if text isa Int; found = 1; end` for a `text::String`.

**Fault 422: a `catch` gives the variable of an outer loop a value that stays.** In `for i in 1:2, j in 1:2`, Julia gives `i` its value again for each `j`:

```julia
for i in 1:2, j in 1:2
    show(i)                                   # Julia: 1, 1, 2, 2. main: 1, the exception, 2, the exception
    try
        error("three")
    catch i
    end
end
```

The reader refuses `i = 3` there since 2026-12-25 ([the rule](a-program-keeps-the-simple-forms-of-julia.md)). It did not refuse `catch i`, which also gives `i` a value.

## 2. What the repairs do, and what they do not

| The program | Before | After |
| --- | --- | --- |
| Only closures give a variable a value, and only closures read it. | The compiler stops. | The variable has the type of the values that the closures give it. |
| Two closures give such a variable values of two types. | The compiler stops. | The error `v is String, k gives Int; write v::Any = … at its first value`, as for each variable. |
| No code that can run gives the variable a value. | The compiler stops. | The variable is an empty box. |
| **The function reads the variable behind the closure.** | The error `a path reads file before it has a value`. | **The same error.** The check does not know whether the closure ran. |
| `catch i` in a loop where `i` is not the last variable | A wrong value. | The error that `i = 3` has there. |
| `local i` or `let i` in the block of such a loop, and then `i = 3` or `catch i` | An error with no reason. | The code runs. The block has a variable of its own. |
| `_ = value` in `for _ in items, j in 1:2` | An error with no reason. | The code runs. No program can read `_`. |

**The function `download` of HTTP stays refused.** It writes `local file`, gives `file` a value in a `do` block, and returns `file` behind the block. This is the fourth row. The installed packages have one
place of this form in 31 packages, and ProjecturEd has none. The question whether a program can read such a variable is open, and nothing waits for it.

## 3. How the repair of 421 works

- `find_closure_type!` took a variable without a type for an error that somebody else reported. Now it marks the variable with `WITHOUT_TYPE` in `whole_reads`, and gives the closure the box.
- The assignment in the closure then gives the variable its type, as it does today for a variable that has one. The type grew after the closure read it, so the check runs again, as for each type that grows.
- When a pass ends and the box still has no type, no code that can run gives it a value. `open_empty_boxes!` gives it the type `Any`, and the check runs one more time.
- A function that compiles on `main` has no variable of this kind, so it needs no more passes.

## 4. The steps

- [x] The repair of 421 with its tests: `CheckerTest.gl` (the types and the errors), `ClosureTest.jl` (ten functions with the values of Julia, in both forms of the machine code).
- [x] The repair of 422 with its tests: `ReaderTest.gl` (the refused and the accepted forms), `SimpleFormTest.jl` (the values of Julia).
- [ ] The near tests, and random functions beside Julia.
- [ ] Raise the branch to `main` after the land of `language-repairs`, which changes the same part of the check. Then the seed and the exact run, at the word of the coordinator.
- [ ] The land, after a word of the user.
