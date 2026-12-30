# A `try` gives a variable its value

**State, 2026-12-30:** complete, and a part of the land `language-repairs`.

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
- [x] **Step 3:** the guide, decision 325, the seed for both branches (7c34138bd), the near files, and the exact measures of c395fbeea. Done on 2026-12-30:
  - An edit: `set` of an edit is 10,605,438 instructions, and its record is 10,617,943. The `load` of 10,000 functions is 38,118,598,782, and its record is 38,125,197,214.
  - Against `variables-of-blocks` no row is more than 0.2 % worse.
  - Two rows are worse than their record by more than the rule allows: "CompilerRounds: memory of the work" with 637,188 kB against 621,320 (+2.55 %), and the instructions from a failed test to its report
    with 44,105,566 against 43,866,418 (+0.55 %). The second value is the one of `main`. The first comes with `variables-of-blocks`: the four rounds do 49 searches for free memory, and `main` does 50, so a search starts at another
    moment. The source of the compiler is not longer.
  - The merge of 859d8ce65 (faults 385 and 386) is behind these measures. The land needs one seed and one exact run behind the merge of `main`.
- [x] **The word for the land:** "Lands: I approve" (2026-12-30, 14:09 UTC). The question named the memory of a compiler round (+2.6 %) and the memory of one of 16 programs (+20 kB, 12 %).
- [x] **The land** is a part of `language-repairs`, with `later-repairs`, `macro-prints` and `open-field-is-any`. That branch has the one seed (d2cffb8e2) and the one exact run. The memory of a compiler round and of the 16 small programs is no longer more than 2 % worse than the record.

## 6. Fault 405: a variable that gets the exception of a `catch` keeps its older type

The fault is older than this branch. The random programs of the adversarial tests found it, and those of nested scopes found it again. The commit 8e12ef870 names it 420, and it is the same fault.
The branch `caught-name-is-assigned` repaired it in the same three functions. Its test and its sentence in decision 102 are in this branch, so it needs no land of its own.

```julia
b = 5
for index in 1:2
    try
        error("a long text")
    catch b
    end
end
measure(b)              # Julia: the exception. The compiler: the address of the exception as a number
```

- **The cause:** after a loop and after each part of a `try`, the check gives each variable its type from before, and then its whole type to each variable that the block gives a value (`forget_assigned_types!`). This walk
  looked only at assignments, and not at the name of a `catch`. The same gap was in `assigns_variable` and `return_assigned_types!`, which the check of `b isa Int && (try … catch b … end)` uses.
- **The repair:** `gives_variable` and `list_given_names` in `compiler/Node.gl` say which variables a node gives a value: an assignment, a `try` with a name, and a local function. The three walks use them.
- **One form stays wrong:** a `try … catch i` in the element of a list from a rule without a written type, when `i` has the exact type `Int` before and the element reads `i` before the `try`. The second element is then the address of the exception as a number, and Julia gives the
  exception. `main` has this fault too, and more forms of it: also with `Any[…]`, and with a read behind the `catch`. The repair comes on the branch `first-value-from-a-closure` of "Giulia text and number".

  ```julia
  i = 7
  list = [(k = i; try; error("three"); catch i; end; k) for j in 1:2]      # Julia: 7 and the exception
  ```

- **The word of the owner:** two times "Yes" on 2026-12-30: at 18:33 UTC to the repair of fault 405 with its land behind `language-repairs`, and at 22:03 UTC to a repair inside `language-repairs` that lands with that branch.
- **The tests:** `BlockValueTest` runs 27 forms and 144 small functions beside stock Julia, and `CheckerTest` looks at the type behind each kind of block.
