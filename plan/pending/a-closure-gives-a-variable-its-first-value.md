# A closure gives a variable its first value, and six more faults of variables

> **Status (2026-12-31):** the repairs of the faults 421 to 426 and 430 stand on the branch `first-value-from-a-closure`. The user approved each repair on this branch: 421 on 2026-12-30 at 22:13 UTC,
> 422 at 22:17, 424 at 22:58 and 425 at 23:11. At 23:13, the user agreed with way A for fault 423, which is decision 350. On 2026-12-31 at 00:13, the user approved all lands and repairs of the night. This
> holds for 426, 430 and the land.

## 1. The faults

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

**Fault 425: a loop variable keeps the type that the items had first.** The program then reads a memory address as a number, and no message says so:

```julia
items = [1]
for turn in 1:2
    for item in items
        show(item isa Int)                    # Julia: true, false. main: true, true
    end
    items = hide(["a"])                       # `hide(value)::Any` gives its value back
end
```

The same happens with a pair `(number, name)`, with the variable of a list from a rule, with an array of a struct, and when the element of a list changes its own variable, also by `catch item`. The last form came
first as a part of fault 405.

**Fault 423: a list keeps the new value of its variable.** `[(k = i; i = 9; k) for i in 1:2 for j in 1:2]` is `1 1 2 2` in Julia and `1 9 2 9` on `main`. A test that changes a variable has the same fault.

**Fault 424: an exponent that is the first variable of a function counts as a written number.** Julia has rules of its own for `x ^ 2` with a number in the text (`literal_pow`), and the checker marks such an exponent
with the number 1. The first variable of a function has this number too:

```julia
Base.:(^)(x::Angle, y::Int) = Angle(x.size * 100 + y)
raise_angle(y) = Angle(3) ^ y                 # main refuses it: "`^` needs a value of an exact type, y gives Any"
raise_second(x, y) = Angle(3) ^ y             # main takes it, because `y` is the second variable
```

**Fault 426: the other parts of a list see a variable that a test makes.** Julia makes a function of each test:

```julia
const limit = 100
[limit for i in 1:2 if (limit = i; true)]     # Julia: 100, 100. main: 1, 2
```

**Fault 430: a closure or a list in a default value changes an argument before it.** The reader refuses `late = (early = 9; early + 1)` and did not look into closures and lists:

```julia
pick(early, late = run_it(() -> (early = 9; early + 1))) = string(early, " ", late)
pick(5)                                       # Julia: "5 10". main: "9 10"
```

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
| The items of a loop or of a list get another type later in the function. | A wrong value, or the end of the process. | The value of Julia. |
| Such a loop variable also gets a value whose type has no common type with the items. | A wrong type. | **The edit refuses it, and Julia runs it.** The error is `item is Union{Float64,Int}, the value gives Union{Int,String}; give the new value another name`, as for each variable. |

| A test of a list makes a variable, and another part of the list has a name like it. | The other part reads the variable of the test. | The value of Julia. When no such name exists outside, the edit has the error `there is no variable or constant …`. |
| A closure or a list in a default value changes an argument before it. | A wrong value. | **The edit refuses it, and Julia runs it.** The message is the one that `late = (early = 9; early + 1)` has. |

**The function `download` of HTTP stays refused.** It writes `local file`, gives `file` a value in a `do` block, and returns `file` behind the block. This is the fourth row. The installed packages have one
place of this form in 31 packages, and ProjecturEd has none. The question whether a program can read such a variable is open, and nothing waits for it.

## 3. How the repair of 421 works

- `find_closure_type!` took a variable without a type for an error that somebody else reported. Now it marks the variable with `WITHOUT_TYPE` in `whole_reads`, and gives the closure the box.
- The assignment in the closure then gives the variable its type, as it does today for a variable that has one. The type grew after the closure read it, so the check runs again, as for each type that grows.
- When a pass ends and the box still has no type, no code that can run gives it a value. `open_empty_boxes!` gives it the type `Any`, and the check runs one more time.
- A function that compiles on `main` has no variable of this kind, so it needs no more passes.

## 4. How the repair of 425 works

- The check goes through a function again when the type of a variable grew. In the next pass, `add_variable!` starts each variable with the type that the last pass found.
- For the variable of a loop, the caller also gives a type: that of the items in this pass. `add_variable!` took the old type and dropped this one. Now it joins both, as each other place of the check does.
- When the two types have no common type, the variable takes the one of this pass. The place where the variable gets its other value then has the error. Of 1,904 made functions, two pairs of types were of this kind.
- A function whose variables keep their types gets the same code as before. In the library (2,184 functions), the compiler (4,403), four test programs (696) and the converted
  editor (40,512), no variable gets a larger type. 2,474 functions of the editor had an error in this count.

## 5. How the repair of 424 works

- `is_written_exponent` asks for the kind of the node first, and then for the mark. Each of the four places that read the mark asks this function, also the writer of the machine code.
- The other marks in the `target` of a node (`STOP_…`) stand on nodes of the kind `NODE_STOP` alone, and each place that reads them tests the kind. The printer and the server read no mark there.

## 6. How the refusal of 423 works

[Decision 350](../../documentation/design/architecture-decisions.md#350-only-the-element-changes-a-variable-of-a-list-and-only-the-last-one) has the rule, its reason and its price.

- `parse_rule!` and `parse_generator!` know the element and all loops of a list. Both call `refuse_changed_items!`, which uses `refuse_assignments!`, the function of the rule for `for i in 1:2, j in 1:2`.
- A loop, a closure, a `let` or a list inside with a variable of the same name hides the outer one. The items of such a loop come before its variable, so `for i in (i = 9; 1:2)` counts as a change of the outer `i`. The rule for loops missed this place too.
- The code that a macro gives is not checked, because no macro runs yet. The step that runs them must check it.

## 7. How the repair of 426 works

- `parse_rule!` puts a test that makes a variable into a `let` without variables (`make_own_test`). The check gives such a block a scope of its own today, so the checker and the writer of the machine code do not change. A test without a
  new variable has the same tree as before.
- The name of this `let` is `if`, and that of a written `let` is 0. The printer writes only the test (`get_written_test`), and a written `let` keeps its text.
- A list without brackets has a closure for each test, so it was right before.
- In code for a macro, the test has no `let`. No macro runs yet, so the step that runs them must check this form.

## 8. How the refusal of 430 works

- `check_default_block!` asks `find_assignment` for each argument before the default value. This function finds an assignment and a `catch` below closures and lists, and it knows the variables of their own that hide the argument.
  `refuse_changed_items!` of fault 423 uses the same function.
- To give the value of Julia here, each default value needs a function of its own. This is a larger change, and nothing needs it: of the 32,272 default values in the
  installed packages and in ProjecturEd, 1,373 have a closure or a list, and none of these changes an argument.

## 9. The steps

- [x] The repair of 421 with its tests: `CheckerTest.gl` (the types and the errors), `ClosureTest.jl` (ten functions with the values of Julia, in both forms of the machine code).
- [x] The repair of 422 with its tests: `ReaderTest.gl` (the refused and the accepted forms), `SimpleFormTest.jl` (the values of Julia).
- [x] The repair of 425 with its tests: `VariableTypeTest.jl` (seven forms with eight pairs of types each, and arrays of a struct, in both forms of the machine code; the error of two types with nothing in common).
- [x] The repair of 424 with its tests: `PowerTest.jl` (the exponent as the first and as the second variable, as a field, as a given value and as a written number, with own methods, in both forms of the machine code).
- [x] The refusal of 423 (decision 350) with its tests: `ReaderTest.gl` (the refused and the accepted forms), `ListRuleTest.jl` and `GeneratorUse.jl` (the values of Julia). The comparison of the readers counts the refusal as stricter, by its message.
- [x] The repair of 426 with its tests: `ListRuleTest.jl` (the values of Julia, the print and the uses).
- [x] The refusal of 430 with its tests: `ReaderTest.gl` (the refused and the accepted forms), `ListRuleTest.jl` (the values of Julia for the accepted ones).
- [ ] The near tests, and random functions beside Julia.
- [ ] Raise the branch to `main` after the land of `language-repairs`, which changes the same part of the check. Then the seed and the exact run, at the word of the coordinator.
- [ ] The land, after a word of the user.
