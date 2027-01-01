# An instance asks the server for a type that only the run knows

> **Status (2026-12-31):** proposed, and it waits. The owner agreed on 2026-12-31 that nobody builds something for it now, because the problem touches only an instance and `giulia run`. Nothing is built, and the design has no approval. It changes [decision 188](../../documentation/design/architecture-decisions.md#188-a-method-with-type-parameters-has-one-general-code-for-the-types-that-only-the-run-knows).

## 1. The problem

An instance and `giulia run` stop at a type that no code of the run named before. The same program passes as a test, as a call and as an executable, and in Julia. These are the faults 447 and 479.

```julia
function count_values(values)
    total = 0
    for value in values
        total = total + 1
    end
    return total
end

function hide(value)::Any
    return value
end

count_open()::Int = count_values(hide(Dict(:a => 1)))
```

| Where | `count_open()` gives |
| --- | --- |
| Julia, a test, a call, an executable | 1 |
| an instance | "a type that no code of this run names, in a run whose program can change, is not in the language yet" |

The variable `values` has no written type, so the general code of `iterate` for a `Dict` runs. It makes a `Pair{Symbol,Int}`, and no code before it named this type.

**The limit of the problem.** Only an instance and `giulia run` stop. An executable makes such a type itself, and so does the live editor, which is an executable that takes new code. A test, a call and a profile do it too.

**The result depends on what ran before.** When another function with `Pair{Symbol,Int}` in its text ran first, the same call gives 1. So a request can pass today and stop tomorrow.

## 2. The facts

Measured on 2026-12-31 in new instances of the third join, one for each row. The values have a type that only the run knows.

| The use | In an instance | The type without a name |
| --- | --- | --- |
| a loop over a `Dict{Symbol,Int}` | stops | `Pair{Symbol,Int}` |
| a loop over a `Set{Int}` | stops | `Tuple{Int,Tuple{Int,Int}}` |
| a loop over a range of `Int`, `matrix[1:2, 1]` and `matrix[1:2, 2:3]` | passes with the own methods for `Int` in `library/range.gl`, and stopped before | `Union{Nothing,Tuple{Int,Int}}` |
| a loop over a matrix of `Int` | stops, and a read of each place passes | `Union{Nothing,Tuple{Int,Int}}` |
| a loop over a list, a view or a list from a rule | passes | |
| the print of `[matrix[1, :]]`, a list in a list, and of a whole matrix | stops | `Vector{Vector{Int}}` |
| the same uses with a type that the compiler knows | pass | |

- An instance makes no type of its own, because the number of such a type means nothing after an update of the program.
- An instance asks the server already for the machine code of a function at its first call.

## 3. The proposal

The instance asks the server for the type, as it asks for the code of a function. The server gives the type a slot with a description in the program of the instance. So the type is one of the program, an update
keeps it or changes it as each other type, and each later use finds it.

**What this changes in decision 188:** its point "Only a run whose program never changes makes a type" stays. A new point says that a run whose program can change gets the type from the server.

**Rejected so far:**

- The instance makes the type itself. After an update that adds the same type to the program, the type has two numbers, and `===` of the two gives `false`.
- The library names more types. It helps only for the types that somebody thought of.

## 4. The open question

Does the instance ask the server for a type that only the run knows? The recommendation is yes: a program must not stop because of what ran before it. The costs of a question are not measured. They come one time for
each type.

## 5. The steps, after a yes

1. A test in Giulia with each row of section 2 in a new instance.
2. The question of the run process and the answer of the server, with the slot and the description of the type.
3. The update of an instance keeps such a type, and a removed type is an error as for each other type.
4. `giulia run` gets the same.
5. The documents: decision 188, `runtime.md` and `language.md`.
