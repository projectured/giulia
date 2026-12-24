# An edit names a function that has no code, and a blocked test without a reason

> **Status (2026-12-24):** proposed. The owner agreed on 2026-12-24 to a plan for this rule. The design is a proposal of the assistant, and nobody approved the implementation yet.
> The owner agreed to the rule for a function without code. The wider form in section 1.2 is a proposal of the session that coordinates the lands.

## 1. The goal

**The rule:** when a function can not run, the edit names an error of the program, or it says that this is a fault of Giulia and names the place.

### 1.1 A function without code

The compiler can accept a function and still make no code for a part of it. This is a fault of the compiler. Today the agent sees it only when a test runs, and then with words that do not
name the place in the text. An example, which `main` bc85fb70 has:

```julia
mutable struct Cell
    size::Int
    text::String

    function Cell(size::Int)
        count = () -> size + 1
        cell = new(count())
        cell.text = "a"
        return cell
    end
end

maintains(Cell, cell -> cell.size < 100)
```

| Command | Today | Expected |
|---|---|---|
| `giulia set main` | the edit is accepted, and the answer has no error | the edit is accepted, and `errors` has `Cell(Int)`, line 6, "the compiler makes no code for this closure; this is a fault of Giulia" |
| `giulia test main` | `blocked`, and the field `error` says "the machine code of … has no function" | `blocked`, with `error_in` `Cell(Int)`, as for each other error of the program |

Commit 939d7550 repairs the cause of this example, on the branch `fields-without-a-value`. The rule is for the next fault of this kind, which nobody knows yet. It helps in two places:

- An agent sees at the edit that its function can not run, and can write it in another way.
- Each random comparison sees such a fault at the first edit, also when no test reaches the function.

### 1.2 A blocked test without a reason

A test is blocked when it reaches a definition with an error. In two faults of the week of 2026-12-24, a test was blocked, and no command named an error:

| Fault | The program | What the agent saw |
|---|---|---|
| 53, a circle of exact codes, repaired by d90a2c49 on the branch `equal-and-hash` | `walk(value::T) where {T}` calls `walk(value)` and `step(1)`, and `step(value::Int)` calls `walk(Box(1))` | The exact code of `walk` named the method as its obstacle, the method named `step(Int)`, and `step(Int)` named the exact code. So the error "walk(Any) calls itself and has no written result type" was hidden. |
| 56, a wrong default value of a keyword, in the branch `equal-and-hash` at bead666e and not on `main` | `scale(x::T; factor::Int = x) where {T}` and the call `scale(Box(1))` | The edit has no error and `"blocked_count": 0`. `test_scale()` is blocked by `scale(Any) where {Box}`, which has no message. `main` names the error. |

The tests of both programs are in `test/TypeParameterServerTest.jl` of d90a2c49 and in `test/adversarial/WrongDefaultOfKeyword.jl` of the branch `adversarial-faults-tuples`.

## 2. What the code does today

- An edit asks for the check and for the code of each function that it changed (`update_program!` in [Question.gl](../../compiler/Question.gl)). So the code of the method `Cell(Int)` is known, with the
  list of the slots that it calls.
- Nobody asks at the edit whether these called slots have code. A slot with a definition of its own has its own answer. A slot that the compiler makes has none: a closure, a method of default
  values, a call with keywords, an exact code. Only a test or a build asks for it.
- The walk from a blocked function to its error (`find_error_slot` in [ShowAnswer.gl](../../server/ShowAnswer.gl)) goes from obstacle to obstacle. It can end at a definition without an error, or come back to a definition
  where it was. In both cases it returns this definition as if it had the error, and no answer says that the error is missing.
- The code of a slot is "" in two cases: its function has an error or an obstacle, which the edit already names, or the compiler has a fault.

## 3. The design

A function has code, or it has an error, or its obstacles lead to an error. A function for which none of the three holds is a fault of Giulia, and the edit says so. Both forms of section 1 are cases of
this rule: in 1.1 nothing has an error or an obstacle, and in 1.2 the obstacles lead to no error.

1. **One function of the compiler finds such a slot,** and both servers call it for each function that an edit changed. It goes from the code of the function over the called slots that the compiler makes, and over
   those that these call.
   The walk from a blocked function to its error uses the same function at its end, when the definition there has no error.
2. **The error stands at the method that the agent wrote,** at the line of the closure or of the call. The message says that it is a fault of Giulia, so nobody searches it in the program.
3. **The edit is accepted,** as with each other error of a program.
4. **The rule is no question of the engine.** The known fault was a circle of questions, and a question about it would be a part of the same circle.

| Rejected | Why |
|---|---|
| The edit makes the machine code of each changed function. | LLVM needs much more time than the check, and most functions of an edit are reached by a test anyway. |
| Each part of the compiler that names an obstacle checks that the obstacle has an error. | The obstacles of a circle wait for each other, so such a check has no answer at that time. Fault 53 came from the exact codes, and fault 56 from the default values of keywords, so each new part can bring the next one. |
| The edit is refused. | The agent would lose its text because of a fault of Giulia. |
| Only the random comparisons look for such slots. | They would find the fault, but an agent that meets a new one would still see it late. |

## 4. The steps

1. **A probe,** with nothing for `main`: the answers of the compiler for the closure of the example, on a commit before 939d7550, and the number of the slots that the rule asks for in an edit of
   the compiler as a program. The probe also gives the instructions of an edit with the rule.
   When a measure of an edit gets more than 2 % worse, the owner decides.
2. The rule in the compiler and in both servers. The test uses a compiler with the old faults, because no program shows one of them after their repairs. Before the design of this step, look at the check that
   the repair of fault 56 brings, on the branch `default-of-a-keyword`: there must be one rule and not two.
3. The random comparison `language` counts an error of this rule as a difference, and also a blocked test without a reason that the agent can see.
4. The documents: a decision, `program.md`, `server.md`, and the message in the debugging guide.
