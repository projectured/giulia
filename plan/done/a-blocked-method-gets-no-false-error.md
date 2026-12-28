# A blocked method gets no false error

> **Done (2026-12-27).** The repair landed on `main` with seven others in the bundle e3861942d: the faults 193, 194, 199, 204, 205, 206 and 209. The user approved the land, and three records that get more than 2 % worse.

## 1. The fault

A definition that calls one with an error is blocked: nobody knows what the call gives. The checker then asks for no result type of a later call in the same function, so each later call has no known type.
But some rules of the checker still gave an answer for such a value, and the answer was wrong:

```julia
function count_rest(items::Vector{Item})
    broken()                     # `broken` has an error
    return count(items[2:end])   # "there is no count(Item); count exists as count(Vector{Item})"
end
```

`items[2:end]` calls `2:end`, whose type is not known behind `broken()`. The checker took the element of the list, as for `items[2]`. So a method without an own error got a message. In the check of
the whole editor of projectured, 25 correct methods had such a message, and an agent that reads it searches at the wrong place.

A search over the whole editor shows the size of the fault. It hides the result of each of the 67,896 calls of its 44,377 methods and tuples of types, one after the other. The old checker gives 69
different false messages. A wider search of the repaired checker also hides the calls of a value and those that the language answers itself. It gives 0 false messages for 195,951 hidden calls in the same 44,377 bodies, in 31 minutes
(2026-12-27). The false messages of the old checker come from six causes:

| Cause | Example |
| --- | --- |
| an index without a known type counts as one number | `count(items[2:end])` |
| a variable keeps only the types of its other values | `found = nothing`, and then `found = pick(items)` in a loop |
| a call that never comes back counts as one that does | `item === nothing && fail()` |
| a local function that uses such a variable is unknown in its own body | "there is no variable or constant visit" |
| an array or a closure takes the type of its known values only | `[1, scale(n)]` |
| a loop over a range counts with whole numbers when an end is not known | `for place in find_start(n):last` |

## 2. The rule

**Behind a blocked call, an error counts only when it holds for each type that the unknown values can have.**

The own check of a method with type parameters already has this rule: a value of an unknown type has the *hidden type*, and what depends on it has no known type. So a function with an obstacle and an
error gets a second check with hidden types, and only the errors that both checks find stay. The first check still decides the code, the numbers of the fields and the called definitions.

- A function without an obstacle or without an error gets no second check. So a program without an error pays nothing.
- The messages of a function stay the same in each order of the edits, because the second check reads only what the first one reads.

**Rejected:** a repair of the six causes in the first check alone. Each rule of the checker would need a case for a value without a known type, and the next new rule would bring the fault back. The
hidden type has these cases already. The search found some rules without such a case, and they are repaired for the methods with type parameters too: a choice with `&&`, the elements of an array,
an index whose type is a parameter, a loop over a range with an end of an unknown type, and a variable after a branch with a call that can stay away. So correct methods with a type parameter
lose false errors too. An example is `take_bytes([Int8(1), UInt8(7) ^ (get_part(value, :size)::Int & 7)])`, which the random comparison `memory` found with the seed 202612270100.

**A second fault, number 222: a check that does not end.** The random comparison of this plan found it, and the old checker has it too. In the own check of a method with a type parameter, a variable of
a loop got `nothing`, a known value and a value without a known type:

```julia
function f(items::Vector{Item}, count::Int, other::T) where {T}
    next = nothing
    while count < 3
        if next === nothing
            next = find_item(items, count)
        else
            next = pick(items)
        end
        count = count + broken()     # `broken` has an error
    end
    return count
end
```

A correct program can have this fault too: with `next = find_size(other, 1)` in place of the two calls, `find_size` gets a value of the type `T`, so the check of `f` does not know its result. The fault is on `main`
since 354dc923c of 2026-12-23. Its repair is a land of its own, on the branch `check-that-ends`, before this one.

The checker repeats its pass while the type of a variable grows. But `nothing` and an unknown value gave `Union{Nothing, unknown}`, and this type with an `Item` gave `unknown` alone. So the type changed
in each pass, and an edit that puts an error into `broken` never got its answer. Now the unknown type wins against each other type, so a type only grows.

**The limits:**

- Code behind a blocked call that never comes back gets its own errors. Without the blocked call, this code is dead, and the checker reads no dead code.
- An own error of a value that flows back to itself in a loop can wait until the function is no longer blocked. The same is true for some errors of closures.
- A method with an own error and no blocked call is as before: its second message can follow from its first one.

## 3. The steps

- [x] The rule in the checker, and fixed tests of each cause in `test/CheckerTest.gl`.
- [x] The search over the compiler, the library, the language program and the whole editor gives no false message. The first three ran on the merge with `commands` and `server-memory`: 26,500 hidden calls.
- [x] A random comparison, `own-errors`, puts an error into one function of a program without errors, and checks that no other function gets a message of its own.
- [x] The documents of the compiler have the rule, and decision 271 has its reason.
- [x] The 25 methods on the whole editor. "Giulia projectured" gave the answers for its program of the same day: 23 of them are accepted with their own text, and the other two belong to a projection that is not in it. With the
  own texts of all 25 in the older program with 0 errors, the checker accepts each one, and 779 hidden calls in their 41 bodies give no false message.
- [x] The measures of the bundle of eight repairs. The compiler needs 3.3 % more memory for CompilerRounds, and 3.0 % more as a file that compiles its source. The memory grows in steps of about 7 %, and the source, which is
  0.5 % longer, passes such a step: the compiler before the repairs needs 509,888 kB for the new source too. The instructions of an edit of an older program with one edit by others are 2.6 % over their record, and `main` has the same
  value. The user accepted these three records. No other row gets more than 1.2 % worse than its record.
- [x] The land, with a word of the user.
