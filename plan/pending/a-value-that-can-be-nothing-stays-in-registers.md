# A value that can be nothing stays in registers

> **Status (2026-12-25):** approved, and nothing of it is built. **The owner** decided the direction ("Yes") and approved the plan on 2026-12-25 ("Yes, I approve the plan, with the measurement first"). It is
> [decision 235](the-language-gets-the-values-of-julia.md#the-design-of-parts-42-and-43). It starts after the ranges and the lists from a rule are on `main`, with step 1. The steps 2 to 5 need a word of the owner about the numbers of
> step 1. [Section 5](#5-the-answers-of-the-owner) has the answers of the owner, and all other points here are proposals of the assistant. The land needs a word of the owner.

## 1. The goal

A loop over a value of the program calls `iterate`, as in Julia. `iterate` gives `nothing` at the end, and a tuple with the item and the state before it:

```julia
function Base.iterate(steps::Steps, state::Int)
    if state > steps.last
        return nothing
    end
    return (state, state + 1)
end
function add_steps(steps::Steps)::Int
    sum = 0
    for step in steps
        sum = sum + step
    end
    return sum
end
```

**The problem.** The result of `iterate` has the type `Union{Nothing,Tuple{Int,Int}}`. This is an open type, so each value of it lies in memory. Each pass of the loop makes a tuple there, and the next pass does not need it any more.
Julia keeps the two numbers and a flag in registers, and makes nothing.

| Loop, 3,000,000 passes, a method with exact types | Time for each pass |
|---|---|
| over an own list, with the `iterate` of the library | 8 ns |
| over an own list, `for place in 1:length(items)` | not measured |
| over a `Vector{Int}` | not measured in the same run |

The number comes from `probe/library-of-arrays/OpenLoopTest.jl`, 2026-12-25. Step 1 measures the other two loops, and all three in stock Julia. A range, a part of a text, a `zip` and a list from a rule without brackets all have
such a loop, so each of them has this cost.

**The same cost stands in each function that can give `nothing`.** `findfirst(test, items)` gives a `Union{Nothing,Int}`, and the `Int` gets a box. The source of the editor writes 22 `Union{Nothing,Float64}`, 19 `Union{Nothing,Int}`
and 9 `Union{Nothing,Bool}`.

**The goal:** a value that is `nothing` or a value of one exact type needs no memory while it is a variable, an argument or a result. No program sees a difference, but for its time and its memory.

## 2. What there is now

- **A place with an open type holds an address** ([decision 100](../../documentation/design/architecture-decisions.md#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box)). A number, a `Bool`, a tuple and a struct
  that can not change get a box there. The first word of the box is the type.
- **A union with an address needs no box.** `Union{Nothing,String}` holds the address of the text, or that of the one box of `nothing`. So this plan is only for a type whose values lie in registers: a number, a `Bool`, a character, a
  symbol, a tuple and a struct that can not change.
- **The compiler asks one question, `is_open_type`, for two things:** "does only the run know the type?" and "does the value lie at an address?" The question stands at 157 places in 30 files of `compiler/`. For
  `Union{Nothing,Int}`, the first answer stays yes, and the second one becomes no.
- **A loop makes a box in each pass,** so a method with such a loop can not keep `makes_nothing` or `exact_types`.

## 3. The design

**A value of `Union{Nothing,T}`, with an exact `T` whose values lie in registers, is a flag and a `T`.** In LLVM it is `{ i1, T }`. The flag says whether the value is there. Without the value, the `T` is 0.

| Place | Now | Then |
|---|---|---|
| a variable, an argument, a result, the value of an expression | the address of a box | the flag and the value |
| `value === nothing`, `value isa Int`, `value isa Nothing` | reads the type in the box | reads the flag |
| behind such a test | reads the value from the box | takes the value |
| a place of a wider type, such as `Any` | the same address | makes the box there |
| a value from a wider type | the same address | reads the type and the value |
| a field and an element of an array | the address of a box | as now ([question 1](#5-the-answers-of-the-owner)) |

- **One new question, `holds_flag(program, type)`,** says whether a type has this form. `is_open_type` stays the question about the type.
- **The type system does not change.** The checker, the selection of a method, the names of the types and each message stay as they are. Only the layout, the facts and the code change.
- **A call with a value of an open type,** which selects its method in the run, passes each value at an address. The entry `boxed f(…)` of a method changes the address into the flag and the value, and the result back.
- **The collector** sees the addresses inside of a `T`, such as the text in `Union{Nothing,Tuple{String,Int}}`, as it sees those of a tuple in registers.
- **The facts:** a value gets no box, so `makes_nothing` and `exact_types` can hold for a method with a loop over an own list.

## 4. The steps

The number is fixed. Each step ends with its tests green, the comparison with stock Julia, the documents up to date and one commit.

- [ ] **Step 1: the measure.** The three loops of section 1, `findfirst` and `tryparse`, in Giulia and in stock Julia, each as the time of one pass and as the bytes that it makes. The owner decides with these numbers about the other steps.
- [ ] **Step 2: the two questions.** Each of the 157 places asks either about the type or about the address. No code changes, which the comparison of the machine code of the compiler shows.
- [ ] **Step 3: the form.** The layout, the code of a variable, of a test and of a conversion, and the entries of a method.
- [ ] **Step 4: the facts.** `makes_nothing` and `exact_types`, and the sizes of the made values.
- [ ] **Step 5: the check.** The random programs of the comparison `language` have variables, arguments and results of these types. The measure of step 1 again. The size and the time of the compiler itself.

## 5. The answers of the owner

1. **Do a field and an element of an array have this form too?** Julia keeps `Union{Nothing,Int}` in a field in place, with one byte for the type. It saves the box of each such field, but it changes the layout of each struct, the
   collector and the answer to an agent. **The owner, 2026-12-25: "I agree, not in this plan".** Step 5 measures how many boxes stay.
2. **Does a union of two numbers, such as `Union{Int,Float64}`, get such a form?** Decision 235 names only `nothing` and one exact type. **The owner, 2026-12-25: "I agree, only nothing with one exact type".** The flag is
   the simplest case of a number that names the type, so such a form can come later.
3. **When does it start?** After the ranges and the lists from a rule are on `main`. **The owner, 2026-12-25: "Yes, I approve the plan, with the measurement first".** The owner sees the numbers of step 1 and then decides about the
   other four steps.
