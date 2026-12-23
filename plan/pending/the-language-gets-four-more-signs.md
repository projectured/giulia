# The language gets four more signs

> **Status (2026-12-23):** a design for the owner. Nothing is approved, and nothing is built. The owner asked for a short design of the signs
> `÷`, `%`, `∘` and `|>`, which no step of a plan has. The open questions are in [section 7](#7-questions-to-the-owner).

## 1. The goal

A program can write `a ÷ b`, `a % b`, `f ∘ g` and `x |> f`, and each one means what it means in Julia. Today the reader refuses all four.

The own sources of the editor, the simulator and the network models have 394,133 lines. They use the signs so often:

| Form | Count | The same with a name | Count |
|---|---|---|---|
| `a ÷ b` | 292 | `div(a, b)` | 31 |
| `a % b` | 47 | `rem(a, b)` | 0 |
| `a % T`, where `T` is a type, such as `x % UInt8` | 5 | `rem(a, T)` | 0 |
| `a ∘ b` | 6 | | |
| `x \|> f` | 1 | | |

So `÷` and `%` have a use in many places, and the other two are rare. Four of the six `∘` join two values of a struct of the editor, `AffineTransform`, which has a method `Base.:∘(A::AffineTransform, B::AffineTransform)`.
The other two join functions: `textwidth ∘ first` and `==(argument) ∘ first`.

**What stock Julia says** (1.14, checked for this design):

- **`÷` is the function `div`, and `%` is the function `rem`.** `(÷) === div` and `(%) === rem` are `true`. They are no functions of their own.
- **`∘` and `|>` are functions of `Base`.** `∘` has three methods, and `|>` has one: `|>(x, f) = f(x)`.
- **The ranks:** `÷`, `%` and `∘` bind as `*`. `|>` binds less than `:` and more than `==`. All four join from the left: `a ÷ b ÷ c` is `(a ÷ b) ÷ c`.

[The library is a program](the-language-gets-the-values-of-julia.md#the-library-is-a-program) says that each of the four is a call of a function with this name. This is right for `∘` and `|>`. For `÷` and `%` it
is wrong, because a method of `div` then does not hold for `a ÷ b`. This plan changes the sentence.

## 2. The proposals

All of them are proposals of the assistant.

| | Proposal | Rejected |
|---|---|---|
| P1 | **`a ÷ b` is the call `div(a, b)`, and `a % b` is `rem(a, b)`** ([section 3](#3-the-two-signs-of-div-and-rem)). The tree has one form for both texts. | Functions of their own in the library. A method `Base.div(a::Money, b::Int)` then does not hold for `a ÷ b`, as it does in Julia. |
| P2 | **The printer writes the sign** for a call with two values. So `div(a + b, 2)` is shown as `(a + b) ÷ 2`. | Two rejected ways are in [section 3](#3-the-two-signs-of-div-and-rem): the printer always writes the name, or the tree keeps what the agent wrote. |
| P3 | **`∘` and `\|>` are operators without a meaning in the language.** Each call is a call of a method of the program or its library ([section 4](#4-the-two-signs-without-a-meaning)). `==(x)` has this rule since [decision 177](../../documentation/design/architecture-decisions.md#177-a-comparison-with-one-value-and-the-opposite-of-a-function-are-calls-of-methods-of-the-program). | A thing of the program with the name `∘`. It needs a second kind of name for a sign, and a program that writes `Base.:∘` as in Julia needs one more rule. |
| P4 | **The library gets the method of `\|>` now,** and `f ∘ g` with its struct `ComposedFunction` when the type parameters are there, as its plan says. | The reader makes `f(x)` of `x \|> f`. Julia computes `x` first and then `f`, and the call `f(x)` computes `f` first. A program can then write no method either. |

## 3. The two signs of `div` and `rem`

| The agent writes | The store shows |
|---|---|
| `div(a + b, 2)` or `(a + b) ÷ 2` | `(a + b) ÷ 2` |
| `rem(x, 10) == 3` or `x % 10 == 3` | `x % 10 == 3` |
| `reduce(÷, items)` or `reduce(div, items)` | `reduce(div, items)` |
| `function Base.:÷(a::Money, b::Int)` or `function Base.div(a::Money, b::Int)` | `function Base.div(a::Money, b::Int)` |

- **The parser gives the sign the name of the function.** The checker, the machine code, the summaries and the run process stay as they are. So the same method has the same code and the same key, with each text.
- **A message names the function,** `div` or `rem`, as Julia does in its `MethodError`.
- **The other ways for P2:**

  | Way | What is good | What is bad |
  |---|---|---|
  | the printer writes the sign (proposed) | one text for one meaning, as `Vector` for `Vector{<:Any}`. It is the text that the three sources use most: 339 times against 31. | An agent that writes `div(a, b)` reads another text later. |
  | the printer writes `div(a, b)` | no change of the printer | 339 places of the three sources get longer: `div(x + width, 2)` in place of `(x + width) ÷ 2`. |
  | the tree keeps the form | the agent reads its own text | Two trees for one meaning. Each part that asks for `div` must know both. |

- **Our own sources** have 130 calls of `div` and `rem`: 34 in the compiler, 79 in the server and 17 in the library. The 17 of the library change in the same commit, because a test compares the files with what `giulia save` writes.
  The others can stay. The reader takes both texts, and the seed in git can not read a sign yet.

## 4. The two signs without a meaning

```julia
function Base.:(∘)(a::Turn, b::Turn)              # a method for a struct of the program, as the editor has one
    return Turn(a.angle + b.angle)
end
function Base.:(|>)(value, f)                     # the method of the library
    return f(value)
end
```

- **Each type is allowed** in such a method, also `Any`. The rule P1 of [the operations](an-operation-is-a-call-of-a-function.md) wants a type of the program, so that no edit changes what `1 + 2` means. The language gives `f ∘ g`
  no meaning, so there is nothing to protect.
- **`a ∘ b` with exact types is a direct call,** as `a * b` with an own method is. The type of the result is known.
- **`x |> f` gives a value of the type `Any`,** because the argument `f` has no exact type. The run finds the code of `f`. So `f(x)` is faster, and the compiler knows its type. The guide for agents says so.
- **Without a method, the message names both ways out,** as for `==(x)`:

  | Call | The message ends with |
  |---|---|
  | `f ∘ g` | needs a method of the program, such as `function Base.:(∘)(f, g)`, or a closure `x -> f(g(x))` |
  | `x \|> f` | needs a method of the program, such as `function Base.:(\|>)(value, f)`, or the call `f(x)` |

- **As a value,** `∘` works as `+` does, for example in `reduce(∘, transforms)`.
- **`∘(f)` and `∘(f, g, h)` stay out.** The three sources do not have them.

## 5. The text

- **Two signs are no letters of ASCII.** The reader learns exactly `÷` and `∘`. A name still has only the letters of ASCII.
- **Each place follows Julia,** and the probe for this design checked these:

  | Text | Julia |
  |---|---|
  | `-7 % 3`, `a ÷ b ^ 2` | `(-7) % 3`, `a ÷ (b ^ 2)` |
  | `a:b \|> f`, `a == b \|> f` | `(a:b) \|> f`, `a == (b \|> f)` |
  | `x \|> y -> y + 1 \|> f` | the closure takes the whole rest |
  | `[a %b]` | one element, as `[a *b]` |
  | `a%==(b)`, `f∘==(b)` | `a % (==(b))`, `f ∘ (==(b))` |
  | a line that starts with one of the signs, outside of parentheses | an error |

- **`a ÷= b` and `a %= b`** get the message of `a += b`: write the whole assignment. The three sources have five of them.
- **The width of a line** counts a sign as one letter. The printer counts the bytes of an operator in some places today, and `÷` has two bytes and `∘` three.

## 6. The steps

1. **`÷` and `%`:** the reader, the printer, the 17 calls in the library, the guide for agents, `language.md`, and the sentence in the plan of the library. It needs nothing else, and it has most of the use.
2. **`∘` and `|>`:** the reader, the checker, the call with open types, the messages, the method of `|>` in `library/function.gl`, and a decision. `ComposedFunction` stays in step 3 of
   [a struct is a function](a-struct-is-a-function-and-a-list-drops-its-first-item.md), which waits for the type parameters.

**What shows that a step is right:**

- **Both readers agree** on each sign in each place where the language has the form. Each such test also says how many texts are accepted. In the step before this plan, a test only asked for "no difference", and both readers refused all of its
  texts, so it missed a fault.
- **`a ÷ b` and `div(a, b)` have equal trees.** So the runs of `div` and `rem` that exist hold for the signs too.
- **The random programs use all four signs** in the comparisons `reader`, `printer`, `language` and `operations`.
- **Runs against stock Julia** for step 2: an own struct, two functions, values of open types, a value that is no function, and the order in which `x |> f` computes its parts.
- **The exact measures.** The names of the language get new numbers, so the step also checks if a clone needs a new seed.

**What an edit costs:** nothing new. An edit of the method of `∘` reaches the calls that select it, as for each other method.

**Not in this plan:** the signs with a dot, such as `.÷`; `⊻` for `xor`; `a => b`, which needs a struct with type parameters; and `<|`.

## 7. Questions to the owner

1. **Which text does the store show for `div(a, b)`?** The assistant proposes `a ÷ b`, and `a % b` for `rem(a, b)`.
2. **Does the language take `|>` too?** It has one use in 394,133 lines, and `f(x)` is faster. The assistant proposes yes, because with `∘` it costs nearly nothing more. Without it, the reader says: write `f(x)`.
3. **Does `x % UInt8` belong to this plan?** In Julia it keeps the low 8 bits of `x` and never throws. The assistant proposes no: it is a new operation and no sign, and the three sources have five of them. Until then the message
   says to write `UInt8(x & 255)`.
