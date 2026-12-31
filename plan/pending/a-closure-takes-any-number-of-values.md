# A closure takes any number of values

> **Kind:** plan · **For:** contributor · **Status:** in work · **Branch:** `open-argument-lists`, from `types-and-invoke`

Two forms of Julia have a list of arguments whose length only the run knows:

```julia
result = func(args...; kwargs...)                 # 1. `func` is a value
report = (first, rest...) -> (first, length(rest)) # 2. a closure, or a function in a function, with `...`
```

The request is from the plan of the night of 2026-12-31: the library `Test` of Julia needs the first form in `eval_test_function`, and the converted editor needs both. The counts of the converter for the second form are 69 and 130 uses.

## 1. The call of a value with lists: it works

The branch `types-and-invoke` has the call of a value with a list ([decision 335](../../documentation/design/architecture-decisions.md#335-a-type-that-only-the-run-knows-is-a-function)), and the keywords go through
[decision 287](../../documentation/design/architecture-decisions.md#287-the-call-of-a-value-with-keywords-gives-them-as-one-tuple-with-names). A comparison with stock Julia gave the same results and exceptions for `func(args...; kwargs...)`, where

- `func` is a function, a struct with a method for its call, a type or a closure with keywords;
- `args` is a tuple or an array, and `kwargs` is a tuple with names, a tuple, an array or a `Dict` of pairs, or an empty tuple. `Test` gives a tuple of pairs.

What stays refused: more than 12 values, a function of the language with its keywords, and `===`, `isa` and `<:` as values.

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

- [ ] 1. The reader takes `...` at the last argument of a closure and of a function in a function.
- [ ] 2. The slots, the check of the block and the call of a known closure.
- [ ] 3. The entries for the calls that the run selects, without and with keywords.
- [ ] 4. Tests against stock Julia, the random programs, and the guides.
