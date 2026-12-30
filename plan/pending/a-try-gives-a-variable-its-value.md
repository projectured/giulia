# A `try` gives a variable its value

**State, 2026-12-30:** approved for the branch `values-of-a-try`. The land needs a word of its own.

## 1. The problem

Many packages of Julia make a variable before a `try` and give it a value in each part:

```julia
function find_size(items::Vector{Int})::Int
    local size
    try
        size = items[1]
    catch
        size = 0
    end
    return size             # "a path reads size before it has a value"
end
```

Stock Julia runs this. The error of Giulia is wrong, because each path gives `size` a value. The same holds without the `local`, when another statement of the function makes the variable, such as `if flag size = 1 end` before the `try`.

The way out today is `size = try items[1] catch; 0 end`. It gives one variable a value, and not two.

## 2. The answers of the owner

- 2026-12-30, 9:38 local time, about a variable with `local`: "Way A, as in Julia".
- 2026-12-30, 10:11 local time, about a variable without `local`: "Way A agreed". This changes the sentence of the first question that a program without `local` keeps its rule.

## 3. The rule

**A variable of a scope around the `try` has a value behind it when each path that goes on behind the `try` gives it one.**

- *The block and the `catch`:* both must give the value, or the part leaves the function or the loop, as with `return`, `continue` or a `throw`.
- *Without a `catch`:* an exception goes on, so the block alone gives the value.
- *The `finally`:* it runs on each path, so its value counts too.
- *Inside:* the `catch` and the `finally` still see only the values of before the `try`, because the block can stop before its first statement ends.
- *A name that only the parts of the `try` assign* is a variable of each part, as in Julia. A read of it behind the `try` stays an error.

No program that Giulia takes today gets an error or another result.

## 4. The place in the compiler

`check_try!` in `compiler/Reader.gl` gives each part a copy of the list `assigned`, and it drops the copies. It joins them now, as `check_if!` does. The later phases stay as they are: `x = try … catch … end` becomes an assignment to `x` in each part, so they know a variable that gets its value there.

The rule needs the branch `variables-of-blocks` (decision 324, fault 346). Without it, a name that only the parts of a `try` assign stands in `assigned` too, and the join would accept a program that Julia refuses.

## 5. The steps

- [x] **Step 1:** merge `variables-of-blocks`, the join in `check_try!`, and the tests: `ReaderTest` with the refused forms, `BlockValueTest` with nine forms beside stock Julia, in the run process and in an executable. Done on 2026-12-30, with 6a4a1ecae of `variables-of-blocks`.
- [x] **Step 2:** the random programs make such a `try` (`test/RandomShortForm.jl`), and `language` and `executables` have no difference. Done on 2026-12-30, with the new seed and `main` c53c246b5: `language` with 878 calls and 28,335 tests of the checker from seed 9500, `executables` with 360 calls from
  seed 9200, and `printer` with 1,219 texts from seed 9400. The 15 near files pass, with `CloneTest` at 94 % of its limit.
- [ ] **Step 3:** the guide, decision 325, the seed for both branches, the near files, and the exact measures, with the rows of an edit and of the load.
- [ ] **Before the land:** a word of the owner.
