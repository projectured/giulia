# A method takes a closure of its caller and needs no written result type

> **Status (2026-12-25):** the owner said yes to the two steps of section 4: first the message, then a trial of way A that measures its cost. The owner then decides
> about the way. The message is done. The tests of the cells do not wait for this, because the converter writes the result type.

## 1. The problem

A function makes a closure and gives it to a method with type parameters. The method has no written result type:

```julia
function read_value(value::T) where {T}
    return 1
end

function test_a()
    get_answer = () -> 42
    return read_value(get_answer) == 1
end
```

Julia gives `true`. Giulia refuses the program. It said: "test_a() calls itself through read_value(Any), and none of them has a written result type". Two things are wrong:

- **The program is right.** The method does not even use the closure.
- **The message was wrong.** Nothing calls itself here. Now it says "test_a() gives a closure of its own to read_value(Any), which needs a written result type", as it
  did before for a `test_a` with a written result type.

With `read_value(value::T)::Int where {T}`, Giulia accepts the program. The commit 4b20b1d85, which is on `main`, gives the same answers.

These forms have the same error: the method gives the closure back, calls it, or gets a struct that holds it, such as `read_value(Holder(get_answer))`.

## 2. The cause

Four questions wait for each other:

| Question | It needs |
| --- | --- |
| the body of `test_a()` | the result type of `read_value` for this closure |
| the result type of `read_value` for this closure | the body of `read_value` for this closure |
| the body of `read_value` for this closure | the variables of the closure |
| the variables of the closure | the body of `test_a()`, because the answer about the closure is a part of it |

A written result type ends the circle at the second question.

An experiment took away one use of the third question: `find_type!` asks for the variables only to know that the type is valid. Then the check finds the result
types `Closure {1, test_a()}` and `Int`. But the circle stays, because the answer about a body also holds its machine code, and this code needs the variables of
the closure. So no small change of a question is enough.

The variables of a closure can need more than the text before it. A variable that gets a value after the closure was made is shared, and its type comes from all its
values. So the check of a method goes through the text again until no type changes.

## 3. The possible ways

Nobody tried these ways yet. What each one covers comes from the table in section 2.

**A. The variables of a closure get a question of their own.** Its answer comes from a check of the method that stops when the types of these variables are known. The
question about the body of `read_value` then does not wait for the call in `test_a`. A circle stays only when a type of the closure really comes from the call, as
in `x = read_value(() -> x)`.

- It covers each form in section 1, also a method that calls the closure.
- The check of such a method runs a second time in part. The cost is not measured.
- Open: how this check treats a shared variable whose later value comes from the call.

**B. The check and the machine code of a body get two answers.** The result type then needs only the check.

- It covers a method that gives the closure back, or does not use it.
- It does not cover a method that calls the closure, because the result type then needs the variables.
- It changes the most used question of the compiler, so each program and each record can change.

**C. A closure that uses no variable has its answer from the text alone.**

- It is small, and it covers the example in section 1.
- It is a special case: the same program with a used variable is still refused.

**D. Only the message changes.** It names the closure also when the caller has no written result type. The program is still refused.

- Done. `add_circle_error!` names each method of the circle that takes a closure of this method. The type of the closure is in the slot of an exact code behind its arguments, as
  in `read_value(Any) where {Closure {1, test_a()}}`.
- A circle that comes from calls alone keeps its message, also in a method that has a closure.
- The method that takes the closure shows no error of its own, because no valid function calls its code.

## 4. The steps

The owner said yes to this order on 2026-12-25. The decision about the way comes after step 2.

1. ~~D first, because the message sends a person to the wrong place.~~ Done.
2. A trial of A that measures its cost on the compiler itself and on the ported code. A follows what the types really need, so the limit goes away as a whole.
