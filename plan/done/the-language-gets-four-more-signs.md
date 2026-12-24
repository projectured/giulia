# The language gets four more signs

> **Status (2026-12-24):** done. A program can write `a ÷ b`, `a % b`, `f ∘ g` and `x |> f`. The owner approved the design on 2026-12-23 with the three proposals of [section 7](#7-the-answers-of-the-owner), and ordered
> step 2 on 2026-12-24. [Older files do not load](#8-the-facts-of-step-1), and the owner accepts this. The land is one entry with `names-as-values` and `own-show`
> ([section 11](#11-the-land)). The method of the library for `∘` belongs to [another plan](../pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md), because it needs the type parameters.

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

[The library is a program](../pending/the-language-gets-the-values-of-julia.md#the-library-is-a-program) says that each of the four is a call of a function with this name. This is right for `∘` and `|>`. For `÷` and `%` it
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

- **The reader gives the sign the name of the function,** where a C name such as `Cint` gets its type. The checker, the machine code, the summaries and the run process stay as they are. So the same method has the same code and the same key, with each text.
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

- **Each type is allowed** in such a method, also `Any`. The rule P1 of [the operations](../pending/an-operation-is-a-call-of-a-function.md) wants a type of the program, so that no edit changes what `1 + 2` means. The language gives `f ∘ g`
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

1. **`÷` and `%` (built, not landed):** the reader, the printer, the 17 calls in the library, the guide for agents, `language.md`, and the sentence in the plan of the library. It needs nothing else, and it has most of the use.
2. **`∘` and `|>` (built, not landed):** the reader, the checker, the call with open types, the messages, the method of `|>` in `library/function.gl`, and a decision ([section 9](#9-the-facts-of-step-2)). `ComposedFunction` stays in step 3 of
   [a struct is a function](../pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md), which waits for the type parameters.

**What shows that a step is right:**

- **Both readers agree** on each sign in each place where the language has the form. Each such test also says how many texts are accepted. In the step before this plan, a test only asked for "no difference", and both readers refused all of its
  texts, so it missed a fault.
- **`a ÷ b` and `div(a, b)` have equal trees.** So the runs of `div` and `rem` that exist hold for the signs too.
- **The random programs use all four signs** in the comparisons `reader`, `printer`, `language` and `operations`.
- **Runs against stock Julia** for step 2: an own struct, two functions, values of open types, a value that is no function, and the order in which `x |> f` computes its parts.
- **The exact measures.** The names of the language get new numbers, so the step also checks if a clone needs a new seed.

**What an edit costs:** nothing new. An edit of the method of `∘` reaches the calls that select it, as for each other method.

**Not in this plan:** the signs with a dot, such as `.÷`; `⊻` for `xor`; `a => b`, which needs a struct with type parameters; and `<|`.

## 7. The answers of the owner

The owner approved the design with the three proposals on 2026-12-23:

1. **The store shows `a ÷ b` for `div(a, b)`,** and `a % b` for `rem(a, b)`.
2. **The language takes `|>` too.** It has one use in 394,133 lines, and `f(x)` is faster, but with `∘` it costs nearly nothing more.
3. **`x % UInt8` does not belong to this plan.** In Julia it keeps the low 8 bits of `x` and never throws. It is a new operation and no sign, and the three sources have five of them. The message says to write `UInt8(x & 255)`.

On 2026-12-24 the owner answered two more questions:

4. **The new version can refuse files that an older version saved with `div(a, b)` or `rem(a, b)`.** The owner also said that backward compatibility can be ignored at this time of the development. So no part of this plan reads an
   older form of a file.
5. **Step 2 goes on the same local branch now,** without a land and without a push.

## 8. The facts of step 1

- **The sign must stay in the tree of the parser.** The first form changed the sign into the name in the parser. Then `÷(a, b) = a` made a local function `div`, and `f(; ÷)` a keyword `div`. Julia refuses both. Now the reader changes the
  sign at a value and at a call, and each place of a new name sees the sign and refuses it.
- **`rem = a % b` is a usual line,** so a variable can have the name of the function. A sign between two values stays the function. At another place, the printer has no text for the function beside such a variable, so this is an error of the
  reader. Julia takes it.
- **A line has room for one letter more** than the bytes of the sign say, as the design expected.
- **Older files do not load.** `giulia load` takes only files that are exactly what `giulia save` writes, and the design did not see this. A probe with two versions, one with this step and one without it:

  The probe had a copy of the commit `87fb65e3` for the older version and the code of this step for the new one. Each version started its server with a fresh store of its own, and both used one git folder: the older one saved and
  committed a function with `div(value, 2)`, the new one loaded it, saved its own text and committed, and the older one loaded this commit. The case of the older store used one store for both versions, one after the other.
  [SignTest.jl](../../test/SignTest.jl) has a test of the files that the new version refuses. The case of the older version has no test, because it needs the code of that version.

  | Case | Result |
  |---|---|
  | the new version opens a store of the older one | it works, and `show` and `save` write `a ÷ b` |
  | the first `set --whole` in such a store | the answer names each definition with `div` or `rem` once as changed. No test runs again. |
  | the new version loads files that the older one saved with `div(a, b)` | refused: `another program would come from main.gl` |
  | the older version loads files that the new one saved with `a ÷ b` | refused: ``a name holds only the letters `a` to `z` …``. Each new form of the language has this effect. |

  **The way around:** load the files with the older version, open the same store with the new one, and save the branch. The files of `library/` changed in this way.

  **Another way, not built:** `load` takes a file with an older form when its definitions, read and printed again, are the text that the new version writes. The answer then names the definitions with another text. This needs a change of the
  check in [LoadAnswer.gl](../../server/LoadAnswer.gl) and tests with old files. It would hold for each later change of the printer too.
- **The tests** at the commit `27ebae13`: the 61 local test files without `GitBranchTest` pass, and `ReaderComparisonTest` and `SeedTest` pass. The random comparisons `reader` (10 rounds), `printer` (4), `language` (2), `operations`,
  `numbers` and `library` (1 each) have no difference.
- **`CloneTest` is over its limit with the old seed:** it needs 18.1 % of the budget, and the limit is 13 %. The first start of the clone then has three rounds and not two. The machine code, the table and the parts of all three
  results are equal, so the new numbers of the fixed names change no code. Only the two hashes of the program text in the file `source` differ. The old seed prints `div(a, b)`, the new compiler prints `a ÷ b`, and the
  start compares these hashes too (`has_same_code` in [Seed.gl](../../server/Seed.gl)). So each change of the printer that reaches the text of the server costs one more round until a seed of the new version is in git.
  With such a seed, in a copy and not in the repository, the start has two rounds, and `CloneTest` passes with 10.3 %.

## 9. The facts of step 2

- **One rule for three forms.** `f ∘ g`, `x |> f` and `==(x)` have no meaning in the language, so only a method of the program takes them. The function `needs_program_method` of [Reader.gl](../../compiler/Reader.gl) says so, and the
  reader, the checker and the operations of open types ask it.
- **`x |> f` is a statement too.** The design did not say this. Julia code writes `x |> f` alone in a line to call `f`, so it is a statement as `f(x)` is, also behind `&&` and `||` and as the body of a closure. `f ∘ g` alone
  stays an error, because nothing uses the function that it makes.
- **`|>` takes the value of a method that gives none as `f(x)` does:** `text |> add` works when `add` gives no value, and `y = text |> add` ends the run at the place that needs a value.
- **A type as the called value stays out,** as in `3 |> Float64`. This is the limit that the call of each type as a value has today.
- **Two numbers are new in the run process:** `OPERATION_COMPOSE` and `OPERATION_PIPE`. It uses them only to name the sign when no method takes the values. No other branch uses the numbers 29 and 30 (checked on 2026-12-24 in
  `names-as-values`, `own-show`, `general-codes` and `exact-types`).
- **The library** has the group `library/function.gl` with the method of `|>`. The method of `∘` stays in [a struct is a function](../pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md).
- **A fault of the test server came to light:** it wrote `Typeof {ncodeunits}` in a message, where the real server writes `typeof(ncodeunits)`. It now writes the same text.
- **`|>` with one value is a `MethodError`,** as in Julia, for a call such as `f(text)` with `f = |>`. `∘` with one value ends the run, because Julia gives the function itself.
- **How it was tested:** [SignTest.jl](../../test/SignTest.jl) gives both readers the signs in each place, and runs a program with the methods of the library in Giulia. Stock Julia gets the same program without these methods, so it uses
  its own `∘` and `|>`. The random programs of `reader`, `printer`, `language` and `operations` have own methods of both signs.
- **The tests** on 2026-12-24: the 61 local test files without `GitBranchTest` pass, with 42,641 checks. After two small corrections, the five files that they reach pass again, and `ReaderComparisonTest` too. One random round of
  each of `reader`, `printer`, `language` and `operations` has no difference.
- **`CloneTest` and the exact measures** wait for the merge and for the seed, because each number now would be one of the old seed.

## 10. The facts of the merge

- **The branch has the commit `ab999850` of `names-as-values`,** with `compiler-tests-cut` and the sets of restrictions in it. Eight files had conflicts.
- **The numbers of the fixed names come from that commit:** `FIRST_SIGN` is 184, `|>` 224, `%` 233, `÷` 234, `∘` 235 and `LAST_SIGN` 261. The numbers 29 and 30 of the operations of open values were free.
- **The width of a sign** needs no rule in the printer for the start of a value: `measure_start!` prints the value and counts its letters.
- **The checks of the names and of the reader are Giulia tests now,** so the checks of the signs moved to [NamesTest.gl](../../test/NamesTest.gl), [ReaderTest.gl](../../test/ReaderTest.gl) and
  [LanguageText.gl](../../test/LanguageText.gl).
- **The tests of the merge** are the files that the branch changes and those that its code reaches: 24 files pass, with 3,748 checks. `SelfCompileTest`,
  `TestProgramTest` with the tests of the compiler in Giulia, `NewServerTest` and `LanguageTest` are four of them. `CloneTest`, the random comparisons and the exact measures did not run on this merge.

## 11. The land

- **Three branches land in one entry with one new seed:** `names-as-values`, this branch and `own-show`. [The plan of the values](../pending/the-language-gets-the-values-of-julia.md) has the checks of this entry.
  All local test files pass on it, and `CloneTest` passes with the new seed.
- **The exact measures hold the three branches together.** The part of the four signs alone was not measured.
- **The owner approved the land on 2026-12-24:** "Yes, I accept the worse measures that you showed. Land and push it when all checks pass after the last merge and the coordinator gives the sign." The question
  showed these worse values: a build of the compiler without an edit +17.6 %, a build after an edit of one function +16.5 %, the compiler as a file compiles its own source +10.4 %, the first build +8.0 % and the file of
  the compiler +7.7 %.
