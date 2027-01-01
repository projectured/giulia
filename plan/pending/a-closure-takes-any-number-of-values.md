# A closure takes any number of values

> **Kind:** plan · **For:** contributor · **Status:** in work · **Branch:** `open-argument-lists`, from `types-and-invoke`

Four forms of Julia have a list of arguments whose length only the run knows, or a function that gets such a list:

```julia
result = func(args...; kwargs...)                 # 1. `func` is a value
report = (first, rest...) -> (first, length(rest)) # 2. a closure, or a function in a function, with `...`
run(===, (1, 1), ())                              # 3. an operator that takes no method of a program, as a value
push!(positional, values...)                      # 4. `push!` with a list
```

The request is from the plan of the night of 2026-12-31: the library `Test` of Julia needs the first form in `eval_test_function`, and the converted editor needs all four. The counts of the converter for the second form are 69 and 130 uses.

## 1. The call of a value with lists: it works

The branch `types-and-invoke` has the call of a value with a list ([decision 335](../../documentation/design/architecture-decisions.md#335-a-type-that-only-the-run-knows-is-a-function)), and the keywords go through
[decision 287](../../documentation/design/architecture-decisions.md#287-the-call-of-a-value-with-keywords-gives-them-as-one-tuple-with-names). A comparison with stock Julia gave the same results and exceptions for `func(args...; kwargs...)`, where

- `func` is a function, a struct with a method for its call, a type or a closure with keywords;
- `args` is a tuple or an array, and `kwargs` is a tuple with names, a tuple, an array or a `Dict` of pairs, or an empty tuple. `Test` gives a tuple of pairs.

A list can have more than 12 values too. What stays refused: a function of the language with its keywords.

A variable with a function that the compiler knows, as in `draw = make_row; draw(items...)`, is the call `make_row(items...)`. So its count has no limit, and its keywords work.

## 2. A closure with `...`

**The way:** the closure gets what a method with `...` has.

- *The slot of its code* is `Closure {1, f(Int)}(Any, Vararg{Any})`, and the code gets the last values as one tuple, as the code of `f(Any, Vararg{Any})` does.
- *A call whose closure the compiler knows* gives the tuple itself: `report(1, 2, 3)` is the call of this code with `1` and `(2, 3)`. So it needs no made method for each count.
- *A call that the run selects* finds the entry `called Closure {1, f(Int)}(Vararg)` in the description of the closure, under the mark for "each other count". A function with `...` has the same entry, and the run process reads the mark, not
  the kind of the value. The entry tests the count and the types, makes the tuple and calls the code.
- *With keywords,* the entry for keywords exists, and tests the count of the values. It tests "at least" there for a closure with `...`.
- *An argument with a default value before `...`* has a code for each shorter call, as today. The tuple is empty in these codes.

**Rejected: a struct with a method for its call, which the reader makes.** A closure would then be no `Function`, its errors would name a thing that is not in the text, and the call of a known closure would lose its types.

**Rejected: a code for each count.** The compiler does not know the counts of the calls that the run selects.

**Steps**

- [x] 1. The reader takes `...` at the last argument of a closure and of a function in a function.
- [x] 2. The slots, the check of the block and the call of a known closure.
- [x] 3. The entries for the calls that the run selects, without and with keywords.
- [x] 4. Tests against stock Julia, the random programs, and the guides ([decision 355](../../documentation/design/architecture-decisions.md#355-a-closure-with--has-the-entry-of-a-function-with-)).

## 3. `===`, `!==`, `isa` and `<:` as values

**The way:** the reader takes each of them where it takes `+` as a value. Each has one method of the language, `(Any, Any)`, so the call of a value finds it as it finds the method of `+`
([decision 359](../../documentation/design/architecture-decisions.md#359---isa-and--are-values-and-take-no-method-of-a-program)).

- [x] 5. The reader, the printer, the code of the four methods, the call of a known operator.
- [x] 6. Tests against stock Julia, and the guide.

## 4. `push!` with a list

`push!` of the language takes one value and gives no value. So `push!(list, values...)` is not one call of it.

**The way:** the call with a list has a tree of its own (`make_push_tree` in [ListCall.gl](../../compiler/ListCall.gl)).

- *A method of the program that takes the whole list* gets it, as `Base.push!(book::Book, values...)` does.
- *Else a loop* gives each value to `push!(list, value)`, which can also be a method of the program for one value.
- *A method of the program for two values* could take a part of the list in Julia, because Julia gives `push!(list, a, b, c)` as `push!(push!(list, a, b), c)`. For such a list with more than two values, the run ends with a message.
- *A call without a list before the values, or with a keyword,* is an error of the edit.

**Rejected: `push!` of the language takes each count.** Its code is a part of each edit of an array, and it would need a loop there.

- [x] 7. The tree of the call.
- [x] 8. Tests against stock Julia, and the guide.
- [ ] 9. The three parts are green on the base of the land.
