# An edit names a function that has no code

> **Status (2026-12-24):** proposed. The owner agreed on 2026-12-24 to a plan for this rule. The design is a proposal of the assistant, and nobody approved the implementation yet.

## 1. The goal

The compiler can accept a function and still make no code for a part of it. This is a fault of the compiler. Today the agent sees it only when a test runs, and then with words that do not
name the place in the text. One such fault was on `main` until 2026-12-24:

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

The cause of this example is repaired by commit 939d7550 on another branch. The rule is for the next fault of this kind, which nobody knows yet. It helps in two places:

- An agent sees at the edit that its function can not run, and can write it in another way.
- Each random comparison sees such a fault at the first edit, also when no test reaches the function.

## 2. What the code does today

- An edit asks for the check and for the code of each function that it changed (`update_program!` in [Question.gl](../../compiler/Question.gl)). So the code of the method `Cell(Int)` is known, with the
  list of the slots that it calls.
- Nobody asks at the edit whether these called slots have code. A slot with a definition of its own has its own answer. A slot that the compiler makes has none: a closure, a method of default
  values, a call with keywords, an exact code. Only a test or a build asks for it.
- The code of a slot is "" in two cases: its function has an error or an obstacle, which the edit already names, or the compiler has a fault.

## 3. The design

**The rule:** a function has code, or it has an error, or a definition that it needs has an error. A slot for which none of the three holds is an error at the method that calls it.

1. **One function of the compiler finds such a slot,** and both servers call it for each function that an edit changed. It goes from the code of the function over the called slots that the compiler makes, and over
   those that these call.
2. **The error stands at the method that the agent wrote,** at the line of the closure or of the call. The message says that it is a fault of Giulia, so nobody searches it in the program.
3. **The edit is accepted,** as with each other error of a program.
4. **The rule is no question of the engine.** The known fault was a circle of questions, and a question about it would be a part of the same circle.

| Rejected | Why |
|---|---|
| The edit makes the machine code of each changed function. | LLVM needs much more time than the check, and most functions of an edit are reached by a test anyway. |
| The edit is refused. | The agent would lose its text because of a fault of Giulia. |
| Only the random comparisons look for such slots. | They would find the fault, but an agent that meets a new one would still see it late. |

## 4. The steps

1. **A probe,** with nothing for `main`: the answers of the compiler for the closure of the example, on a commit before 939d7550, and the number of the slots that the rule asks for in an edit of
   the compiler as a program. The probe also gives the instructions of an edit with the rule.
   When a measure of an edit gets more than 2 % worse, the owner decides.
2. The rule in the compiler and in both servers. The test uses a compiler with the old fault, because no program shows such a fault now.
3. The random comparison `language` counts an error of this rule as a difference.
4. The documents: a decision, `program.md`, `server.md`, and the message in the debugging guide.
