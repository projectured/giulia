# A method takes a closure of its caller and needs no written result type

> **Status (2026-12-25):** a design question, with no decision. Nothing of it is in work. The tests of the cells do not wait for it, because the converter
> writes the result type.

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

Julia gives `true`. Giulia refuses the program: "test_a() calls itself through read_value(Any), and none of them has a written result type". Two things are wrong:

- **The program is right.** The method does not even use the closure.
- **The message is wrong.** Nothing calls itself here. When `test_a` has a written result type, the message is right: "test_a() gives a closure of its own to
  read_value(Any), which needs a written result type".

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

## 4. The proposal

This is a proposal of the session that wrote this plan. The owner did not decide anything.

1. D first, because the message sends a person to the wrong place.
2. Then A, after a probe that measures its cost on the compiler itself and on the ported code. A follows what the types really need, so the limit goes away as a
   whole.
