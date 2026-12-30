# A method takes a closure of its caller and needs no written result type

> **Status (2026-12-30):** the message is on `main`, and the trial of way A ended. Section 5 has its result and its cost. The program of section 1 is still refused, and the message names the way out: a written result type. The converter writes
> this type, so the editor does not need way A. On 2026-12-30 the owner said "yes to all" to a list of old branches to delete, with the branch of the trial. No work is open here.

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

Way A had a trial ([section 5](#5-the-trial-of-way-a)), and way D is done. Nobody tried B and C. What each one covers comes from the table in section 2.

**A. The variables of a closure get a question of their own.** Its answer comes from a check of the method that stops when the types of these variables are known. The
question about the body of `read_value` then does not wait for the call in `test_a`. A circle stays only when a type of the closure really comes from the call, as
in `x = read_value(() -> x)`.

- It covers each form in section 1, also a method that calls the closure.
- The check of such a method runs a second time in part. Section 5 has the cost.
- A shared variable whose later value comes from the call can get another type. Section 5 has the rule for it.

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

The owner said yes to this order on 2026-12-25.

1. ~~D first, because the message sends a person to the wrong place.~~ Done.
2. ~~A trial of A that measures its cost on the compiler itself and on the ported code.~~ Done. A follows what the types really need, so the limit goes away as a whole.

## 5. The trial of way A

The trial ran on 2026-12-25 on a branch from f9832fbb0. Its code is not on `main`, and the branch is deleted.

**How it works.** The compiler first finds whether a method has a call that can wait for one of its closures. A look at the names in the method is enough for most methods: a
called function must have a method with type parameters and a result without a written type. Only then a check of the method looks for such a call. A method without one keeps
the answer from its body.

In a method with such a call, the answer about each closure comes from a check of the method that wants only the variables of this closure. This check leaves out each call
that can wait for the closure: the called method has a result without a written type, and it takes the wanted closure, a later one, or one that reaches such a closure. A closure reaches the
closures in its block and those that the types of its variables name. All other calls need only closures before the wanted one, so the questions about the closures of a
method never wait for each other in a circle.

**Four facts that the trial showed:**

- The order of the closures in the text is not enough. In `apply(() -> apply(() -> base + 1) + 1)`, the first closure holds the second one, so a call that takes the first
  one can wait for the second one.
- "No call of this closure comes back" was a part of the answer about the closure. The check that leaves calls out can not know it. So this fact comes now from the check of
  the own code of the closure.
- A call that was left out can give a variable of the closure another type. Then the method and the code of the closure would read the same memory in two ways. So the check
  of the method compares its variables of each closure with the answer about the closure. If they differ, it says: "a call that takes this closure gives one of its
  variables another type; write the result type of the called method". A program that the compiler takes without the trial leaves no call out, so it can not get this error.
- A check for each closure of each method is too much. In this first form, the first load of the converted cells cost 103 % more. The look at the names takes this away.

**What it covers.** Of 45 programs with closures, 36 give the result of Julia. Eight of the other nine have another reason, such as a name that does not exist or a recursion
without a written result type. One has the new error: `value = nothing`, and then `value = get_next(() -> value)` in a loop, where `get_next` gives an `Int`. In Julia it runs.

**What still has the old answer.** The closures of a request and of a method with type parameters before the selection come from the answer about the body, as before. The exact
codes of these methods use the new way.

**The cost,** in instructions of the server, against the same compiler without the trial (f9832fbb0):

| Program | First load | One edit of a method with closures |
| --- | ---: | ---: |
| the compiler, 3,157 functions | +0.01 % | not measured |
| 4,800 lines without a closure | +0.1 % | 0 % |
| the converted cells with their tests | +3.7 % | not measured |
| 300 short methods with 2 closures each | +5.3 % | 0 to 2 % |
| 30 methods with 20 closures each | +1.8 % | +1 % |
| 60 methods of 80 lines with 1 closure each | +7.6 % | +10 % |

These programs have written result types, so the compiler takes them without the trial too. Without the written types only the trial takes them. Then the load costs 3 % more than
with the types for the short methods, and 38 % more for the methods with 20 closures. An edit of a method with 20 closures costs 317 million instructions in place of 29 million,
because each of its closures gets a check of the whole method.

**The tests.** ClosureTest, StructFunctionTest, TaskTest and CheckerTest pass. Seven checks of TypeParameterServerTest and TypeParameterFormTest fail, because they want the
refusal that the trial takes away. The random comparisons and the other test files did not run on the trial.

**What a land of way A needs:** the seven checks get programs that are still refused, the documents of the questions and of the language change, the random comparisons run, and somebody
else looks for programs that break the new rule.
