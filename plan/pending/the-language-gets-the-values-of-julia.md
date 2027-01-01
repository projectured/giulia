# The language gets the values of Julia, and a library of its own

> **Status (2026-12-19):** approved by the owner, who decided where the library comes from in a discussion on 2026-12-17. Step 1, the probe, is done: ten functions in our own code give
> the results of Julia for 220,000 random arguments, in at most 1.22 times its time. The probe found two limits, and the owner decided both on 2026-12-20: two `NaN`s are equal in the comparisons, and `sum`
> of floats has one order on each processor. [Section 3](#what-the-probe-of-step-1-showed) has both. Step 2 started on 2026-12-20, and [section 13](#13-the-design-of-step-2) has its design. It is the first of five language plans for the port of the projectured editor. Symbols, tuples and keyword
> arguments come after steps 2 to 4 of plan B and step 3 of plan C, because the cells of the editor need them in this order: [the order of the language plans](a-call-selects-its-method-when-the-program-runs.md#16-the-order-of-the-language-plans).
> The plain tuples ([part 6.1](#part-6-tuples-and-named-tuples)) are done on 2026-12-22, with [how they are built](#how-part-61-is-built).
> The named tuples (part 6.3) are done on 2026-12-23, with [how they are built](#how-part-63-is-built).
> Steps 4 and 5 have a design since the same day, which the owner approved, in [section 15](#15-the-design-of-steps-4-and-5).
> Part 4.1, the small forms and the types above the types of the language, is done, with [how it is built](#how-part-41-is-built).
> Part 5.1, the library with the functions for texts and numbers, is done, with [what it found](#what-part-51-found).
> The first half of part 5.2 is done too: 40 functions for arrays, for functions that take a function, and for the order, compared in stock Julia ([what it found](#what-the-first-half-of-part-52-found)).
> Part 4.2 is on `main`, except a real `view`. Part 4.3 is not on `main`: the form with brackets is in work on the branch `lists-in-brackets` ([its steps](#the-form-with-brackets-alone)), and the form without
> brackets waits ([the design](#the-design-of-parts-42-and-43)).
> **The reason for the form with brackets:** in the converted program of the whole editor, 601 of the 607 calls of `narrow_list` and `narrow_filled_list` are a list from a rule that the converter wrote as a loop. Up to 1,461 more loops of
> the converter can become a list from a rule too.
> The regular expressions of part 4.5 have a design since 2026-12-27. The owner decided on this day: an own engine, with machine code for the literals. The owner also answered [the three questions](#the-answers-of-the-owner) of the design on this day, so nothing is open.

## 1. The goal

Today the language has whole numbers, `Bool`, texts, arrays and structs. The editor also needs floats, characters, symbols, tuples, keyword arguments
and a print of each value. And it calls functions that belong to the library of Julia, such as `sort!`, `split` and `join`.

This plan answers one question:

**Can Giulia give the results of Julia for these values and functions, with a library that is small enough for an agent to read and to change?**

| Goal | What this plan gives |
|---|---|
| the same results | Each value and each function of the library is compared with stock Julia, also the last digit of a float. |
| short cycle | A new default value or a new keyword of a function compiles no caller. |
| a small system | The library has only what programs need. Our own code is one function where Julia often has many layers. |
| the port of the editor | With the plans A and B, the language has the features of about 79 % of the methods of the editor. |

**The five language plans for the port:** A. this plan; B. [types and functions](a-call-selects-its-method-when-the-program-runs.md);
C. [memory and faults](the-program-gets-its-memory-back.md); D. [fields by name](a-field-is-found-by-its-name.md); E. [the outside](a-program-has-tasks-files-and-processes.md), such as files, tasks and
threads.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | Our own simple code is the normal case for the library. A function comes in when the code of a program needs it, and only for the kinds of values that the program gives it. A kind that is missing is an error, and not a wrong result. | the owner, 2026-12-17 |
| 2 | A hard and stable part is a copy from Julia, with its notice: the print and the read of floats, functions such as `sin`, and the rules of dates. Regular expressions have an own engine in the library, and a literal such as `r"[a-z]+"` has machine code of its own. | the owner, 2026-12-17; the regular expressions 2026-12-27 |
| 3 | Each function of the library has a test against stock Julia with many random arguments, also with arguments that give an error. | the owner, 2026-12-17 |
| 4 | Floats give the same bits as in Julia. | a proposal that the owner saw before the plan was written |
| 5 | A symbol is a number for its text in each process. | the same |
| 6 | A tuple is like a struct without a name. | the same |
| 7 | Keyword arguments: one small code for each set of keywords that callers give. It fills in the default values. | the same |
| 8 | Print works as in Julia, but a name has no module. | the same |
| 9 | Two `NaN`s are equal in a comparison with Julia, and a `NaN` with other bits shows in a count of its own. Each other float has the bits of Julia. | the owner, 2026-12-20, "yes" to the proposal of step 1 |
| 10 | `sum` of floats has one order on each processor: the order of Julia with rows of 8 floats, as on a processor with AVX-512. So a kept result equals a new one on each machine. On a processor with AVX2, the result differs from Julia in the last bits. | the owner, 2026-12-20, "I agree" to the proposal of step 1 |
| 11 | A tuple whose types only the run knows carries the types of its parts, and makes no new type. So a program that runs for days does not collect types. | the owner, 2026-12-22, "yes" |
| 12 | The library contains definitions as each other program. A use holds the number of its thing, so a function of the library and an own function can have the same name, and the library needs no rule for names. | the owner, 2026-12-22: "the base library contains [definitions] just like any program or library" |
| 13 | `sum(f, items)` of floats adds one item after the other, in halves of at most 1,024 items, for each function `f`. Julia has no rule: LLVM decides for each `f`. For an `f` that LLVM puts into rows, such as `abs`, the result can differ from Julia in the last bits. | the owner, 2026-12-22, "yes, keep the order of sum that the code has now" |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

## 3. What the measures showed

**The library.** [count-library.jl](../../probe/count-library.jl) started the type analysis of Julia at each of the 50,687 methods of the editor:

| | Methods of the library |
|---|---|
| the editor calls them itself | 1,394 |
| they call these and more, all together | 7,137, with about 35,000 lines |
| of these, in `Base` | 6,239 |
| of these, the ones that call the C code inside Julia | 206, with 193 C functions |

This is an estimate. It has calls that only an error reaches, and it misses calls whose types the analysis does not find. [count-library-calls.jl](../../probe/count-library-calls.jl)
shows the layers behind one simple call:

| Call | Methods |
|---|---|
| `map(abs, items)` | 81 |
| `sum(items)` of a `Vector{Int}` | 120 |
| `split(text, ',')` | 418 |
| `sort!(items)` of a `Vector{Int}` | 515 |

**The forms.** [count-keywords.jl](../../probe/count-keywords.jl) read the sources of the editor with the parser of Julia:

| Form | In the editor |
|---|---|
| functions with keywords | 1,341, in 1,818 methods |
| calls that give keywords to them | 4,950 calls of 1,016 functions |
| different sets of keywords in these calls | 1,620 all together; for one function 1 in the median, 10 in 99 %, and 27 at most |
| calls with a list of keywords that only the run knows, `draw(text; options...)` | 327 |
| tuples, named tuples | 8,557 and 629 |
| calls that spread a list into the arguments, `f(items...)` | 825 |
| texts with values in them, `"$name: $count"` | 777 |

Two functions with one name count as one. The count reads a macro call as it is written.

### What the probe of step 1 showed

**Can our own simple code give the results of Julia? Yes, for the ten functions and 22 kinds of arguments, except the bits of a `NaN` that an addition makes. And it is as fast as Julia.**
[library-in-own-code.jl](../../probe/library-in-own-code.jl) has the ten functions with other names, for the kinds of values that the editor gives them. [library-against-julia.jl](../../probe/library-against-julia.jl)
gave each kind 10,000 random arguments with the seed 1: empty lists, the smallest and the largest integers, `NaN`s with many bits, `-0.0`, texts with characters of more than one byte and with
bytes that are no character, and functions that throw or give no `Bool`. 7,932 of the 220,000 calls ended with an error in Julia. Julia v1.14.0-beta2, on an AMD Ryzen AI Max+ 395 (`znver5`), while
other sessions gave the machine a load of about 12.

| | Result |
|---|---|
| calls whose result or exception differs from Julia | 0 of 220,000 |
| sums of floats whose result is a `NaN` with other bits | 661 of 10,000 |

**The bits of a `NaN`.** On x86, an addition of two `NaN`s keeps the bits of its first operand. LLVM can swap the two operands, so Julia itself gives other bits for the same addition in another form of
code:

```julia
a = reinterpret(Float64, 0x7ff8000000000001)
b = reinterpret(Float64, 0x7ff8000000000002)
a + b                  # 7ff8000000000001: the bits of a
items[1] + b           # 7ff8000000000002: the bits of b, when items[1] is a
```

So no compiler can promise the bits of a `NaN` that an operation makes. The probe counts two `NaN`s as equal, and shows the other bits in a count of their own. A second sample of 20,000 random
lists had 5,783 sums with other bits, and each of them has two or more `NaN`s among its elements, or an `Inf` and a `-Inf`. **The owner, 2026-12-20,** agreed to this proposal: two `NaN`s are equal in a comparison with Julia (decision 9).
Each other float must still have the bits of Julia (decision 4).

**The order of `sum`.** Julia adds a list of fewer than 16 floats in its order. It cuts a longer list in halves, down to parts of at most 1,024 floats, and it adds each part in a loop with `@simd`. On this
processor, LLVM makes this loop into four rows of 8 floats, then one row of 4 floats, then one float after the other. A row ends as two halves that are added, until one float is left. The own code
copies this order, with the 8 as a constant. Without a `NaN`, it gives the bits of Julia for each length from 1 to 5,000 and for 300 lengths up to 200,000. On a processor with AVX2, a row has 4 floats, so Julia gives other bits there. **The owner, 2026-12-20,**
chose one width on each processor (decision 10): rows of 8. The other way was the width of the processor that runs the program. It gives the bits of Julia on each machine, but a result that
Giulia keeps on one machine could then differ from a new result on another machine.

**The times.** Each time is the least of the rounds in 0.5 s, in ns for one call. Julia and the own code ran in turns.

| Kind | Julia, 10 elements | Own, 10 | Own / Julia | Julia, 10,000 elements | Own, 10,000 | Own / Julia |
|---|---|---|---|---|---|---|
| `sum(::Vector{Int})` | 2.94 | 2.94 | 1.00 | 447 | 298 | 0.67 |
| `sum(::Vector{Float64})` | 3.75 | 3.75 | 1.00 | 441 | 450 | 1.02 |
| `sort!(::Vector{Int})` | 11.8 | 11.8 | 1.00 | 50,300 | 46,400 | 0.92 |
| `sort!(::Vector{Float64})` | 21.7 | 23.3 | 1.08 | 64,000 | 75,600 | 1.18 |
| `sort!(::Vector{String})` | 62.9 | 65.7 | 1.05 | 983,000 | 1,010,000 | 1.03 |
| `map(abs, ::Vector{Int})` | 9.1 | 9.0 | 0.99 | 1,140 | 1,100 | 0.96 |
| `map(ncodeunits, ::Vector{String})` | 10.0 | 10.0 | 1.00 | 3,780 | 3,690 | 0.98 |
| `filter(iseven, ::Vector{Int})` | 19.3 | 8.57 | 0.44 | 2,870 | 2,920 | 1.02 |
| `filter(f, ::Vector{String})` | 26.7 | 13.3 | 0.50 | 11,500 | 8,620 | 0.75 |
| `findfirst(==(x), ::Vector{Int})` | 2.86 | 2.14 | 0.75 | 2,100 | 2,080 | 0.99 |
| `findfirst(==(x), ::Vector{String})` | 24.3 | 17.1 | 0.71 | 16,500 | 16,800 | 1.02 |
| `findfirst(::String, ::String)` | 12.2 | 6.84 | 0.56 | 22.7 | 23.6 | 1.04 |
| `split(::String, ::Char)` | 79.5 | 38.7 | 0.49 | 29,000 | 20,300 | 0.70 |
| `split(::String, ::String)` | 32.6 | 21.9 | 0.67 | 14,400 | 12,200 | 0.85 |
| `join(::Vector{String}, ::String)` | 108 | 32.5 | 0.30 | 79,900 | 32,300 | 0.40 |
| `join(::Vector{SubString{String}}, ::String)` | 136 | 40.0 | 0.29 | 177,000 | 96,400 | 0.54 |
| `join(::Vector{Int}, ::String)` | 213 | 118 | 0.55 | 226,000 | 159,000 | 0.70 |
| `replace(::String, ::Pair{String,String})` | 14.2 | 10.0 | 0.71 | 11,400 | 11,200 | 0.98 |
| `replace(::String, ::Pair{Char,Char})` | 8.46 | 5.38 | 0.64 | 21,800 | 20,700 | 0.95 |
| `push!(::Vector{Int}, ::Int)`, 10 or 10,000 times | 37.5 | 23.8 | 0.63 | 8,880 | 10,700 | 1.20 |
| `push!(::Vector{String}, ::String)`, 10 or 10,000 times | 48.0 | 32.0 | 0.67 | 18,200 | 22,300 | 1.22 |
| `string(::Int)`, one random number | 12.6 | 12.3 | 0.98 | | | |

`findfirst(::String, ::String)` with 10,000 elements finds its pattern near the start, so it measures the start of the search. The own `join` is faster because it counts the bytes first and makes
the text in one piece. Julia writes into a buffer that grows.

**What the own code needed to be fast.** Three first forms were too slow. Each one got fast with a part that the plan gives the language in any case:

| Function | First form | Change | Own / Julia, 10,000 elements |
|---|---|---|---|
| `sum` of floats | 4.21: the 32 sums in an array | the four rows are tuples, so they stay in the registers | 1.02 |
| `string(::Int)` | 2.78 for one number: an array, then a text from it | a new text that the code fills, two digits in each step, and the number of digits from the bits | 0.98 |
| `replace` of texts | 1.72: one byte after the other into an array | a copy of each block of bytes | 0.98 |

So the machine of Giulia must give a new text that the code fills before another code reads it. The compiler must leave out the check of an index where the loop itself proves the index, and keep
a tuple of floats in the registers.

**The lines.** The lines of Julia count each method that the type analysis of Julia reaches from the call, also the ones that only an error reaches, such as the print of a message.
[count-library-calls.jl](../../probe/count-library-calls.jl) counts them. Each line of the own code counts, except empty lines and comments.

| Function | Own code, lines | Julia, methods and lines |
|---|---|---|
| `sum` | 65: 5 for integers, 60 for the order of floats | `Vector{Int}`: 120 and 233. `Vector{Float64}`: 123 and 236 |
| `sort!` | 158 | `Vector{Int}`: 515 and 2,004. `Vector{Float64}`: 758 and 3,072. `Vector{String}`: 227 and 709 |
| `map` | 9 | 81 and 176 |
| `filter` | 11 | 166 and 525 |
| `findfirst` | 11, and the texts | `==(x)` of a `Vector{Int}`: 47 and 81. `(::String, ::String)`: 192 and 539 |
| `split` | 16, and the texts | `Char`: 418 and 1,513. `String`: 426 and 1,635 |
| `join` | 22 | `Vector{String}`: 263 and 903. `Vector{Int}`: 348 and 1,234 |
| `replace` | 52, and the texts | `Pair{String,String}`: 459 and 1,561. `Pair{Char,Char}`: 451 and 1,462 |
| `push!` | 9 | 122 and 317 |
| `string(::Int)` | 29 | 217 and 673 |
| the texts, which `findfirst`, `split` and `replace` share | 129 | |
| all ten | 511 | |
| the machine: the room of an array, `memchr`, `memcmp` and a copy of bytes, which are C in Giulia | 50 | |

**Rules of Julia that the own code copies.** The code of Julia has these rules, and a simple function does not:

- A pattern of one character is found as a character, so it must start a character of the text. A longer pattern is found as bytes, also in the middle of a character, in a text with bytes that are
  no character.
- `findfirst` of a text gives a range whose end is the first byte of the last character of the pattern.
- An empty part of `split` has the place 0 in its text, and not the place where it is.
- `sort!` puts each `NaN` at the end, in the order of the list, and `-0.0` before `0.0`.
- `sum` of floats has the order above.

## 4. What the language gets

| Part | Syntax |
|---|---|
| numbers | `Float64`, `Float32`, all whole numbers from 8 to 64 bits, `1.5e3`, `/`, `^`, `sqrt`, `round`, `Int(x)` and `Float64(x)` |
| characters | `'a'`, `text[index]`, `for character in text` |
| symbols | `:size`, `Symbol("size")` |
| tuples and named tuples | `(a, b)`, `(width = 3, height = 4)`, `pair[1]`, `size.width`, `a, b = get_pair()`, `for (name, value) in pairs` |
| arguments | a default value `f(a, b = 2)`, keywords `f(a; b = 2)`, a variable number `f(items...)`, also in the call |
| texts | `"$name: $count"`, `"""..."""`, `string(...)`, a part of a text without a copy |
| lists from a rule | `[width(item) for item in items if is_shown(item)]`, the same without brackets in a call, and `f.(items)` |
| a loop over each value that can give its parts | `for item in items`, with the function `iterate` of Julia. Part 3 of [step 4 of plan C](the-program-gets-its-memory-back.md#18-the-design-of-step-4) brings it (built on 2026-12-24), and `enumerate`, `zip` and `pairs` come in part 4.3 of this plan. |
| print | `print(io, x)`, `show(io, x)`, `repr`, `sprint`, and a method of `Base.show` for a struct |
| regular expressions | `r"[a-z]+"`, `match`, `eachmatch`, `replace`, `occursin` |

**The rule stays:** each accepted program gives the result of stock Julia.

**Not in the language,** because the editor does not use them: `BigInt`, `BigFloat`, `Int128` and complex numbers.

## 5. The values

**Floats.** Each operation is the one of the processor, in the order of the program. The compiler never changes the order, and it never joins two operations to one that rounds
in another way. So the result has the bits of Julia. The tests compare bits, and not the printed number. Two `NaN`s are equal, because LLVM
gives no rule for the bits of a `NaN` that an operation makes (decision 9).

**Characters and texts.** A character has the 32 bits of Julia. An index into a text counts bytes, as in Julia, so `text[3]` can be an error in the middle of a character.

**Symbols.** Each process has a table from a text to a number. Two symbols are equal when their numbers are equal. The machine code holds the text, and it gets the number at its first use.
A process that starts as a copy keeps the numbers. The numbers never go into the store or into a result, and `hash` and the order of symbols come from their texts.

**Tuples.** A tuple whose types are known is a struct with the fields `1`, `2` and so on. A small one lies in registers and needs no memory. A tuple whose types only the run knows is one
pointer to memory that holds the count, the types of its parts, and the values (decision 11). [Part 6 of step 2](#part-6-tuples-and-named-tuples) has the form. A named tuple has its names in its type, so `size.width` is as fast as the field of
a struct. Its names are no fields of the database, so a new name of a field does not change them.

**Print.** A struct prints as `Label(2)`, with its name and its values. Julia writes the module before the name, and Giulia has no modules. The comparison with Julia removes the modules.
The result of `print` goes into a text in memory. Files and the terminal come with [plan E](a-program-has-tasks-files-and-processes.md).

## 6. Keyword arguments

```julia
function draw(text::String; color::Int = 0, size::Int = 12)
    ...
end

draw("a")                  # no keyword
draw("b"; size = 14)       # only `size`
```

A caller calls the slot "`draw` for a `String`, with the keywords `size`". Behind it is a small code. It fills in the other values and then calls the body:

```
draw("a")             →  small code for {}      →  body of `draw` with color = 0,  size = 12
draw("b"; size = 14)  →  small code for {size}  →  body of `draw` with color = 0,  size = 14
```

| Edit | What compiles |
|---|---|
| `color` gets another default value | the small codes that fill it in, and no caller |
| `draw` gets a new keyword with a default value | the body and the small codes, and no caller |
| the body changes | the body |
| `draw` loses a keyword | the same as for a new one. Each caller that gives it gets an error in the answer to the edit. |

- **The order of the keywords in a call** changes nothing.
- **A default value** can use the arguments before it, as in Julia. The small code computes it at each call.
- **The keywords do not select the method,** as in Julia.
- **`draw(text; options...)`** calls one general code. It looks for each name while it runs, and it is slower.
- **A default value without a keyword,** as in `f(a, b = 2)`, works in the same way: the call `f(1)` goes to a small code.
- **A variable number of arguments** comes to the method as one tuple. So the method has one machine code for all calls. With a type parameter, it has one for each
  list of types, as plan B says.

**Rejected:** the caller fills in the default values. A new default value then compiles each caller. **Rejected:** one code that gets a list of names and values, as the general code here.
Each call then makes a list and looks for names.

## 7. The library

**Where it is.** The library is a branch with the name `library` in the store. A new program starts from it, or takes only the functions
that it needs. A fix goes into this branch, and a program gets it with `merge`. So the library needs no new command, and a program can change a function of it, as each other function.
[Section 15](#the-library-is-a-program) says how the names work.

**How it grows.** The converter of the editor runs once a day. Its report lists each function that is missing, with the kinds of values and the number of places:

```
split(String, Char)                 in 120 places
split(SubString, Char)              in 14 places
```

The numbers of this example are made up. The functions with the most places come first.

**Our own code.** One function does the work, for the kinds of values that programs give it:

```julia
function sum(items::Vector{T}) where {T}
    total = zero(T)
    for item in items
        total += item
    end
    return total
end
```

**This code is wrong for floats.** Julia adds a long list of floats in parts, so the last digits differ. The test against Julia finds this, and the function must add in the same order. The
order has rows of 8 floats on each processor (decision 10). This is why
each function has such a test.

**The copies from Julia.** The licences were read in `THIRDPARTY.md` and in the files of Julia 1.14:

| Part | Files in Julia | Licence |
|---|---|---|
| print of a float | `base/ryu/` | Boost |
| `sin`, `cos`, `exp`, `log` and `^` | `base/special/`, `base/math.jl` | MIT. Parts of `trig.jl`, `cbrt.jl`, `hyperbolic.jl`, `rem_pio2.jl` and `math.jl` come from FDLIBM, which is free when its notice stays. |
| dates | `stdlib/Dates/` | MIT |

Each copy has its notice and its version of Julia in `THIRD-PARTY.md`. The read of a float uses the function `strtod` of C, as Julia does. Regular expressions have
an own engine ([decision 270](../../documentation/design/architecture-decisions.md#270-regular-expressions-have-an-own-engine-and-a-literal-has-machine-code-of-its-own)). The classes of characters, such as "is a letter", are
tables of our own, because the C library utf8proc of a system can not give the results of Julia ([what part 5.1 found](#what-part-51-found)).

**The test of a function** runs it with 10,000 random arguments in Giulia and in stock Julia. The random arguments include empty lists, the smallest and the largest numbers, `NaN`, texts with characters of more
than one byte, and an index that is outside. The two results must be equal, also the type of an exception. The seed of the random numbers is in the report, so each fault can come again.

## 8. What changes in the system

- **The compiler** gets the forms of section 4 in its reader and its printer, the new types, and a question for the small code of a set of keywords.
- **The run process** gets the table of the symbols.
- **The store** gets the branch `library`. It needs nothing new.
- **The comparison with stock Julia** gets random arguments for a function of the library.
- **The documents** get the new parts in the anatomy. Decisions 56 to 58 become "built".

The compiler itself uses the old language until the end of this plan. Its own table from a text to a number stays.

## 9. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the probe.** Done on 2026-12-19. [Section 3](#what-the-probe-of-step-1-showed) has the results. The plan stopped here for two decisions of the owner. The owner decided both on
  2026-12-20: two `NaN`s are equal (decision 9), and `sum` of floats has rows of 8 on each processor (decision 10). Ten functions of the library in our own code, as ordinary Julia functions with other names: `sum`, `sort!`, `map`, `filter`, `split`, `join`, `replace`, `findfirst`, `push!` and `string` for whole numbers.
  Each one runs beside that of Julia.
  *Done when* this plan has their lines and their times, and 10,000 random arguments for each function give equal results. **If a function can not be equal, or needs more than 1.5 times the time of Julia, the plan stops for a
  decision of the owner.**
- [ ] **Step 2: the values.** Floats, characters, symbols, tuples, named tuples, and the copies for floats. Started on 2026-12-20 on the branch
  `values-step-2`. [Section 13](#13-the-design-of-step-2) has its design and its parts. Parts 1 to 5 are on `main` since 2026-12-20: the
  owner chose to land them and to let parts 6 and 7 wait for step 4 of plan B. Part 6.1, the plain tuples, is done on 2026-12-22. Part 6.3 needs nothing that is open.
  *Done when* 3,000 random programs with these values give the result of stock Julia, with equal bits for floats.
- [x] **Step 3: the arguments.** Section 6. [Section 14](#14-the-design-of-step-3) has its design and its six parts. Parts 1 to 4 are done on 2026-12-20. Parts 5 and 6, `f(items...)` and `draw(text; options...)`, are on `main` since 13ce45afa,
  2026-12-26.
  *Done when* each row of the table of section 6 comes from the real server, and each rule has a test that compares with stock Julia. The test "an edit of a keyword compiles the body and the small codes, and no caller" of
  [LanguageServerTest.jl](../../test/LanguageServerTest.jl) has the four rows. `run_default_values`, `run_keywords`, `run_keyword_order` and `run_keyword_selection` of [LanguageProgram.gl](../../test/LanguageProgram.gl) have the rules of the
  default values and of the keywords, with the results of stock Julia. [ListArgumentTest.jl](../../test/ListArgumentTest.jl) and [ListKeywordTest.jl](../../test/ListKeywordTest.jl) have the rules of the two lists.
- [ ] **Step 4: texts, lists from a rule, and print.** The other rows of section 4. [Section 15](#15-the-design-of-steps-4-and-5) has its design and its five parts. Part 4.1 needs nothing that is open.
  [Another plan](../done/a-program-prints-values-and-reads-numbers.md) brings a part of these rows earlier: `"$name"`, `string`, `print` and `println` for plain values, and `parse`.
  *Done when* each row has a test that compares with stock Julia. The regular expressions, `f.(items)` and the matrices are part 4.5, after the JSON editor.
- [ ] **Step 5: the library.** The branch `library` with each function that the thin chain of the port needs, so the 157 names that it uses. [Section 15](#15-the-design-of-steps-4-and-5) has its design and its three
  parts. Part 5.1 is done on 2026-12-22 ([what it found](#what-part-51-found)).
  *Done when* the converter finds no missing function in the methods of the cells and of the thin chain, and each function has its two comparisons.
- [ ] **Step 6: the proof and the measures.** Section 10, with a report in this plan.

The other functions of the library come with step 5 of the port, with the same rules.

## 10. The proof and the measures

**The proof.** 10,000 random edits of random programs with all parts of section 4. Four things must hold:

1. each kept result is equal to one of an empty store;
2. each test gives the result of stock Julia, with equal bits for floats;
3. a new default value and a new keyword compile no caller;
4. a test gives the same result when each call with keywords goes through the general code.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Nobody measured them.

| | Measure | Limit |
|---|---|---|
| 1 | a program with floats and tuples, against Julia | 1.2 times the time of Julia |
| 2 | a call with two of five keywords, against a call without keywords of the same body | 2 ns more |
| 3 | the same through the general code | a report |
| 4 | each function of the library with 10 and with 10,000 elements, against Julia | 1.5 times the time of Julia |
| 5 | the lines of the library for the thin chain, against those of Julia for the same calls | a report |
| 6 | a new default value of a function with 1,000 callers, to the results of its tests | 50 ms |
| 7 | the compile of the compiler by itself | 2 % slower than before this plan |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 11. Not in this plan

- **Dictionaries and sets.** Plan C.
- **Files, the terminal, processes, and the clock.** [Plan E](a-program-has-tasks-files-and-processes.md). A date from a text is here, and the date of now is there.
- **A struct that is called as a function.** Plan B has this point.
- **The packages of Julia that the editor uses,** such as HTTP and JSON3. Step 5 of the port decides each one.

## 12. Risks

- **Special cases of Julia.** A function of Julia can give a result that nobody expects, for example for an empty list or for `-0.0`. A random test finds only what its arguments reach. So the report of a test says which lines of our
  function ran.
- **The last bits of `sin`.** The code of Julia permits the processor to join a multiplication and an addition. The result can then depend on the processor and on the compiler. The copy must join them at the same places, and the test compares the bits.
- **The library grows without an end.** The editor calls 1,394 methods. If our own functions need much more code than expected, a copy of the Julia function can be better. The report of step 5 has the lines of both.
- **A new version of Julia** can change a result, for example the print of a type. The tests name the version that they compare with.
- **Two programs with different versions of one function of the library.** Each one is correct for itself. A `merge` brings the fix, and `compare` shows the difference.

## 13. The design of step 2

These points are proposals of the assistant, written on 2026-12-20 before the code. The sections above do not decide them.

**The base.** Step 2 starts from `main` at 3d3619c, the merge of the branch `runtime-selection` of plan B on 2026-12-20. So floats, characters and
symbols in a place of an open type have the boxes of plan B.

**The order of the parts.** The parts that need no later step of plan B come first. Tuples and named tuples come last, because their types have
parameters, such as `Tuple{Int,String}`, and step 4 of plan B gives the parameters of a type. The design of 2026-12-22 changes this order: the plain tuples, part 6.1, need no type
parameters, and only the parts after it do.

**The parts.** Each one ends with its tests green, the documents up to date, and one commit.

- [x] **Part 1:** whole numbers of 8 and 16 bits, and `-x`. Done on 2026-12-20.
- [x] **Part 2:** floats in the compiler and in the run process. Done on 2026-12-20, in one commit with part 3.
- [x] **Part 3:** the print of a float, which is the copy from Julia. Done on 2026-12-20.
- [x] **Part 4:** characters. Done on 2026-12-20.
- [x] **Part 5:** symbols. Done on 2026-12-20.
- [ ] **Part 6:** tuples and named tuples, in three parts: 6.1 plain tuples, 6.2 tuples of each length, 6.3 named tuples.
- [ ] **Part 7:** 3,000 random programs with all these values, and the decisions.

### Part 1: whole numbers of 8 and 16 bits, and `-x`

| What | Rule |
|---|---|
| types | `Int8`, `Int16` and `UInt16` are new types of numbers, as the five of today. The names `Int64` and `UInt` stay outside the language, because a type has one name. |
| `-x` | The minus before a value is in the language for each number. It is `0 - x` for a whole number, and the instruction `fneg` for a float of part 2. So `-0.0` keeps its sign, as in Julia. |
| print | `Print.c` writes `Int8` and `Int16` as numbers, and `UInt16` as `0x0005`, as `repr` of Julia. |

The new fixed names change the numbers of the names after them. The store does not change, as with `hasmethod` of plan B.

What the implementation found:

- The kinds of a value in the description of a type had a constant for each plain type in `Request.gl`. Now the place of a type in the list of
  `get_value_kind` gives its kind, and only the kinds of an array and of a struct have a constant. So a new plain type adds one entry to that
  list, to `enum Kind` of `Print.c`, to `TypeKind` of `TracedRun.h` and to `StateType` of `ProgramRun.c`, with the lists of the server and of
  the Julia package that read them.
- A change of type with two signed types adds 2^(bits − 1) to the value and compares it with 2^bits, so one test finds a value that does not
  fit at both ends.
- In C, `Bool`, `UInt8` and `UInt16` go with `zeroext`, and `Int8` and `Int16` with `signext`, as the calling convention of C needs.
- The comparison with Julia found a program where `-x` stands after a text: `-"a"f(1)`. Julia reads it as a product. Before, the message
  of `-` made the language stricter there. Now the parser gives the message ``write `*` between a number or a text and the value after it``,
  and the comparison knows it as a form of Julia that the language does not have.
- `SeedTest` needs 47 to 56 s of its limit of 60 s when all 37 files run together. The part did not measure whether that is new.

### Part 2: floats in the compiler and in the run process

| What | Rule | Why |
|---|---|---|
| types | `Float64` and `Float32`. A float has no pointer, so the search for free memory does not read it. | |
| values | `Inf`, `NaN`, `Inf32` and `NaN32` are names of the language. | the editor uses `Inf` |
| a literal | `1.5`, `.5`, `1.`, `1e3`, `1_000.5`, `1.5f0`, also with a sign before it. Hexadecimal floats are not in the language. | |
| the tree | The node `NODE_FLOAT` holds the number of its written text in the table of names. The printer writes this text back. | the tree holds the file exactly |
| the bits of a literal | The compiler computes the exact value of the decimal text with whole numbers of any size, and rounds it to the nearest float, ties to even. A literal that is too large is an error, as in Julia. A literal that is too small is zero, as in Julia. | The compiler uses the old language until the end of this plan, so it has no floats and can not call `strtod`. Each correct read gives the same bits. Before the code, 1,050,105 texts with three seeds gave the bits of the parser of Julia, also at the exact middle between two floats. |
| operations | `+`, `-`, `*`, `/`, `-x`, `<`, `<=`, `>`, `>=`, `==`, `!=`, `===` for two floats of one type. `/` of two whole numbers of one type gives a `Float64`, as in Julia. | The owner decided on 2026-12-22 that Giulia converts as Julia does, so `1.5 + 1` is 2.5. Step 4 of [an operation is a call of a function](an-operation-is-a-call-of-a-function.md#5-two-kinds-of-numbers) built it on 2026-12-23. |
| `===` and `objectid` | by the bits | as in Julia |
| the order | The LLVM text has no flag of fast math, so LLVM never joins two operations and never changes their order. | section 5 |
| conversions | `Float64(x)` and `Float32(x)` of each number. `Int(x)` and each other whole type of a float: the run ends when the float is not whole or does not fit, with a message that starts as the one of today. | as `InexactError` of Julia |
| `reinterpret` | `reinterpret(UInt64, x)` and back, for two types of one size. | the tests compare bits with it |
| `sqrt` | the instruction of the processor. A negative number ends the run, as `DomainError` of Julia. | |
| `round` | `round(x)` to the nearest whole float, ties to even, and `round(Int, x)` with the check of `Int(x)` | the editor uses both |
| `^` with a whole exponent | The rules of `literal_pow` of Julia for a literal exponent, then the compensated squaring of `pow_body`, as a function of the run process in C. An exponent outside of -4,096 to 24,576 ends the run, because Julia uses its `log` and `exp` there, which are not in this plan. `Int ^ Int` is the squaring of Julia, and a negative exponent ends the run, as `DomainError`. | A literal `2` or `3` is the most frequent exponent in the editor. |
| `muladd` in a copy | a multiplication and then an addition. `fma` is an exact `fma` of the run process. In the power of two floats, each `muladd` is an `fma`, because Julia joins them there. | Stock Julia does not join them in the power with a whole exponent: 6,000,000 random powers in C give its bits with this rule, and 11 % of them differ with `fma`. The C code joins nothing, so its result is one on each processor. |
| `^` of two floats | a method of the library since 2026-12-26 ([decision 255](../../documentation/design/architecture-decisions.md#255-a-power-with-a-float-as-the-exponent-is-a-method-of-the-library)). Without the library, the compiler says so. | The window of the JSON editor needs it. The logarithm and the exponential function in it take parts of the logarithm, so `log` and `exp` are not functions of the library yet. |
| a call of C | takes and gives floats | `strtod` for the library later |
| the C code | `runtime/compile.sh` gives `-ffp-contract=off`, so the C compiler joins no two operations either. | |

The random programs of the language get floats in variables, fields and arrays. A run gives a float as the text of its bits through
`reinterpret`, and a `NaN` as the text `NaN`, because two `NaN`s are equal (decision 9). `run_in_julia` maps a `DomainError` to the message of
the run process.

What the implementation found, and the choices of the assistant in it:

- **Parts 2 and 3 are one commit.** The print of a result needs the print of a float, so the tests of part 2 need part 3.
- **The run process loads no `libm`.** `BuildTest` needs an executable that loads only `libc.so.6`, with no symbol after `GLIBC_2.35`. The C
  library gives `fma`, `fmod` and `pow` only in `libm`, and `fmod` there needs `GLIBC_2.38`. So
  [FloatArithmetic.c](../../runtime/FloatArithmetic.c) has an exact `fma` and an exact remainder of its own, and the print computes `10^k` by
  multiplication. An exact result has one value, so it is the result of the processor: [float-arithmetic.c](../../probe/float-arithmetic.c)
  gives the bits of the `fma` of the processor for 60,000,000 random sums, 4,832,301 of them where two roundings give another result, and the
  bits of `fmod` for 30,000,000 random remainders.
- **The C copies against Julia.** [float-copies-against-julia.jl](../../probe/float-copies-against-julia.jl) gives the bits of `^` of Julia for
  6,000,000 random powers, and the texts of `repr`, `string` and an element of an array for 6,000,000 random floats and each 997th bit pattern
  of `Float32`.
- **The size of the small run process.** The floats add 13,176 bytes of code to it: 75,904 bytes in place of 62,728. The limit of 60,000
  bytes of the probe `executable-measures.jl` is passed on `main` already.
- **`round` needs no call.** `round(x)` adds and subtracts 2^52 (2^23 for `Float32`) with the sign of `x`, for a value below that size.
  `round(T, x)` then has the check of `T(x)`.
- **`sqrt` is `llvm.sqrt`**, through a helper text that is a `declare` line. A negative number ends the run first.
- **`sqrt` and `round` take only a float**, and the exponent of `^` is an `Int`. Julia takes more. The compiler says
  ``write `Float64(x)` first``.
- **LLVM computes `0.0 / 0.0` as a positive `NaN`**, and the processor and Julia make a negative one. So `===` of two `NaN`s can differ from
  Julia. Decision 9 covers this: the tests take two `NaN`s as equal.
- **The precedence of `^`.** The comparison with Julia found `-(x) ^ 2`, which Julia reads as `-(x ^ 2)`. A minus, a plus or a `!` before a
  value now takes the whole power, also after a line end in parentheses, and the printer writes `(-2) ^ 2` and `(x ^ y) ^ z` with
  parentheses.
- **A point after a number.** The comparison with the parser of Julia found `1.+x`, `1.5.x` and `1e5.a`, which Julia rejects. The tokenizer
  now gives the message ``write a digit after the point of a number, such as `1.0`, and no point right after a number``.
- **New faults** come after the faults of today, as 12 to 14: a float that does not fit, `sqrt` of a negative number, and an exponent that the
  language does not compute.
- **The state of a program that runs** writes a float as `string` of Julia, a number of JSON, and `NaN`, `Inf` and `-Inf` as texts.
- **The random programs** get floats in variables, fields, arrays, constants, operations, conversions, `sqrt`, `round`, `^` and `reinterpret`.
  The exponent of a float is from -63 to 63 there. 400 rounds of the comparison `language`, with 48,000 calls, gave no difference, and so did
  `memory`, `printer`, `executables` and `questions`.
- **The comparison `reader`** found 11 other differences in 200 rounds, in texts with no float, no `^` and no point after a number: `\`, `~`
  and `:` as the name of a field, `&&=` and `&&==`, a text right after a field, `48true`, `:>` and an `end` that is missing. They are not
  in this part.
- **`SeedTest` is near its limit of 60 s.** It needs 51.1 s alone. When all 37 files run together, it needed 60.4 and 55.9 s in part 1, and
  61.3 and 62.3 s now, because the old seed in git compiles a larger compiler. The other 36 files pass. A new limit for this file, or a faster
  seed, is a decision of the owner.

### Part 3: the print of a float

The print of a value in `Print.c` is a copy of the rules of `show` in Julia. A float gets the same: the shortest digits of Ryū and the form of
`writeshortest` from `base/ryu/` of Julia, written in C, with their notice in `THIRD-PARTY.md`. So a test that gives a float shows `1.0e16`,
`0.0001`, `1.5f0` and `[1.5f0, 2.0f0]`, as `repr` of Julia. The language has no `Float32[...]`, so `InstanceTest` writes an array of `Float32`
with `[1.5f0, 2.0f0]`. The tables of the powers of five come from exact whole numbers at the first use, so
the repository holds no generated table and no script that makes one. Before the code, the C copy gave the texts of `repr`, `string` and an element
of an array for 12,307,891 floats, with 0 differences: 4,000,000 random ones of each type with two seeds, and each 997th bit pattern of `Float32`.
`string(x)` in a program uses the same C code in step 4.

**Rejected:** the print of a float in the language itself, as a function of the library. A program can not define `string` before step 5 gives
the library its branch, and the print of a test result is in C already.

### Part 4: characters

| What | Rule |
|---|---|
| the type | `Char` has the 32 bits of Julia: the bytes of the character in UTF-8, from the highest byte. So a character can hold bytes that are not UTF-8, as in Julia. |
| values | `'a'`, `'\n'`, `'é'`, and the other forms of `\` that a text has |
| operations | `==`, `!=`, `<`, `<=`, `>`, `>=`, `===`, `Char(n)`, `UInt32(c)` and `Int(c)` |
| a text | `text[index]` gives the character that starts at the byte `index`. An index in the middle of a character ends the run, as `StringIndexError` of Julia, and an index outside, as `BoundsError`. `for character in text` goes over the characters. |
| print | `'a'` and its escapes, as `repr` of Julia. `Print.c` has the rules of the escapes of a text already. |

What the implementation found, and the choices of the assistant in it:

- **The rules come from Julia 1.14.** `Base/char.jl` and `Base/strings/string.jl` give `Char(::UInt32)`, `UInt32(::Char)`, `show` of a
  character, `getindex`, `iterate` and `thisind` of a text. `UInt32(c)` of Julia 1.14 checks only that the bytes are a form of UTF-8, and
  not that the form is the shortest one. So `Int('\xc0\x80')` is 0 there, and in the run process too. Only a character whose bytes are no
  form of UTF-8 ends the run.
- **The node.** `NODE_CHARACTER` holds the 32 bits in `name`, as a number. The printer writes the character from them, with the escapes of
  a text, as it writes a text. So `'''` prints as `'\''`, and `'\"'` as `'"'`.
- **The forms of a character are the forms of a text**, and `\'`. `'\x41'`, `'\u41'`, `'\0'` and `'\e'` are errors with the message
  ``a character has the form `'a'` ...``, as are a control byte other than a tab, the byte 127, and the letters that change the direction
  of a text. A text of the language has the same rules.
- **The work of a character is in functions of LLVM, not in the machine.** Six helpers of `LlvmHelper.gl` are copies of the code of
  Julia, with `llvm.ctlz.i32` and `llvm.cttz.i32` for `leading_ones` and `trailing_zeros`. The machine keeps its 23 addresses, and the run
  process gets no new function for the code.
- **New faults** come after the faults of part 2, as 15 to 17: a code point from 0x200000 on (`CodePointError`), a character with no code
  point (`InvalidCharError`), and an index in the middle of a character (`StringIndexError`). An index outside of the text is the fault of
  an index of an array. `run_in_julia` maps the three errors of Julia to the messages of the run process.
- **The type of LLVM comes from the count of bits.** With `Char` in the chain of `get_plain_llvm_type`, LLVM made a table of the
  addresses of the texts, and the build of the compiler stopped with ``CodeBlockException: the code needs the section .data.rel.ro``. A
  block has only sections that the code can not write. Now a whole number and a character get their type from `get_whole_llvm_type` with
  their bits.
- **`<` of two characters** compares the bits without a sign, as Julia does. `Char` is no number, so `'a' + 1` and `'a' < 1` stay errors.
- **`text[index] = character` is an error** with its own message, because a `String` of Julia can not change.
- **The state of a program that runs** writes a character as a text of JSON with its `repr` of Julia, such as `"'a'"`.
- **The random programs** get characters in variables, fields of structs that can not change, arrays and constants, from literals,
  `Char(UInt8)`, `Char(n)`, a text index and a loop over a text, with `Int(c)` and the comparisons. 400 rounds of the comparison `language`,
  with 48,000 calls, `memory` 40, `executables` 10, `questions` 10 and `printer` 100 gave no difference.
- **The comparison `reader`** found 15 differences in 100 rounds, none with a character. They are the gaps of part 2: a text right after a
  field, `::` before a line end, `1false`, and a sign as the name of a field, now also `$` and `..`.
- **`ReaderComparisonTest`** counts the message ``a character has the form `'a'` ...`` as a form that the language rejects on purpose,
  as it counts the message of a text.
- **The tests.** All 37 files pass, with 70,115 checks. `SeedTest` needed 59.1 s in the full run and 51.9 s alone, against its limit of
  60 s. With a comparison beside it, it needed 60.4 s.

### Part 5: symbols

| What | Rule |
|---|---|
| the type | `Symbol`. A value is a number for its text in each process (decision 5). |
| values | `:size`, and `Symbol(text)` |
| the table | The run process keeps a table from a text to its number. The machine code holds the text of a `:size`, and it gets its number at its first use. A process that starts as a copy keeps the table. |
| operations | `===`, `==`, `!=`, and `string(symbol)` in step 4 |
| print | `:size`, and `Symbol("a b")` for a text that is no name, as `repr` of Julia |

No symbol number goes into the store or into a result. `objectid` of a symbol comes from its text.

What the implementation found, and the choices of the assistant in it:

- **A symbol is the address of its record**, as an `i64`, as `jl_sym_t*` is in Julia. The record is in the memory of C: 8 zero bytes, the
  text with its count, and 8 zero bytes. It is never freed. So a copy of the process keeps each symbol, and a traced run, which holds both
  programs in one process, shares the table. `===`, `==` and `!=` compare the two numbers.
- **The code keeps no symbol.** The table above says that the code gets the number of `:size` at its first use. A block has no section that
  the code can write, so the code has no place to keep the number. Each evaluation of `:size` gives its constant text to the new entry 24 of
  the machine, `find_symbol`, which finds the record by the hash of the text. The machine has 24 addresses now.
- **`objectid` of a symbol** is the hash of its text, mixed with its type. So it is the same in each process, and it is not the number of
  the text.
- **A text with the byte 0** ends the run with the new fault 18, `FAULT_SYMBOL`, and the message gives the place of the byte. Julia gives
  `ArgumentError`. Only the machine knows this fault, so `LlvmHelper.gl` has no number for it.
- **The print copies `show` of Julia 1.14.** `show_quoted_sym` writes `:(==)` for 7 symbols, `:name` for a name and for an operator, and
  `Symbol("…")` for each other text. A name follows `isidentifier`, and an operator follows `operator?` of the parser of Julia: a text cut
  at its first suffix character, such as `′`, is an operator when the rest is one that takes a suffix. `Print.c` copies `u8_nextchar` of
  the parser, so a byte that is no UTF-8 gives the same result. The 8 zero bytes after the text let `u8_nextchar` read past its end, as it
  does in Julia.
- **The tables come from the parser of Julia.** `test/make-symbol-text.jl` asks `jl_id_start_char`, `jl_id_char` and
  `jl_op_suffix_char` for each code point, and `jl_is_operator` for many candidates, which gives 1,318 operators, 1,240 of them with a
  suffix. It checks its list against 2 million random texts. The symbols of the parser are a tree that is not balanced, so the script asks
  in a random order: in the order of the code points, it ran for more than 10 minutes. A probe compared the print of 2.3 million random texts
  with `repr` of Julia, and found no difference.
- **The reader takes `:name`** where the name is no keyword. Julia also reads a keyword, an operator, a number and a value in brackets after
  `:`, such as `:end`, `:+`, `:1` and `:(a)`. The reader rejects them with the message ``a symbol has the form `:name` ...``, and
  `ReaderComparisonTest` counts it as a form that the language rejects on purpose. `Symbol(text)` takes a `String`.
- **Not in this part:** `<` of two symbols, `string(symbol)` and `hash`. Julia orders two symbols by their texts. `string` comes with step 4.
- **The state of a program that runs** writes a symbol as a text of JSON with its `repr`, such as `":size"`.
- **The random programs** get symbols in variables, fields of structs that can not change, arrays and constants, from literals and from
  `Symbol(String)`, with `==`, `!=`, `===` and `!==`. Their description is the place of the symbol in a list of known symbols.
- **The comparison `reader`** found 16 differences in 100 rounds, none with a symbol. They are the gaps of part 2, now also `/` as the name
  of a field. A first version of the reader took no sign after `:`, and the seed 1075 found `!:.is_known`, which Julia reads as the
  symbol `.`.
- **The tests.** All 37 files pass, with 70,464 checks. `SeedTest` needed 59.2 s, against its limit of 60 s. The comparisons `memory` 40,
  `executables` 10, `questions` 10 and `printer` 100 gave no difference.
- **The comparison `language` found a fault of LLVM 23**, and not of this part. 400 rounds with 48,000 calls gave one difference, the seed
  1333: `sqrt((Int16(0) / f2(Int32(7))) * (Int16(0) / f2(Int32(7))))`, where `f2` gives 0, is `+0.0` in Giulia, and `NaN` in Julia. The
  new types of this part change the random programs of each seed, so the 400 rounds of part 4 did not have this program. InstCombine of
  LLVM 23 changes `fdiv double 0.0, (sitofp i16 %a)` into `copysign(0.0, ...)` when an `fmul` takes two such results, and then gives the
  `fmul` the flags `nnan ninf`. For `%a` = 0 the result is `0.0` in place of `NaN`. This text for LLVM shows it with `opt -passes=instcombine`:

  ```llvm
  define double @h(i16 %a, i16 %b) {
    %x = sitofp i16 %a to double
    %d = fdiv double 0.0, %x
    %y = sitofp i16 %b to double
    %e = fdiv double 0.0, %y
    %p = fmul double %d, %e
    ret double %p
  }
  ```

  `opt` of LLVM 20 and 21 keeps the `fdiv`, and `opt` of LLVM 23.0 changes it. Stock Julia has the same fault:
  `h(a::Int16, b::Int16) = (Int16(0) / a) * (Int16(0) / b)` gives `h(Int16(0), Int16(0))` = `0.0` on 1.14.0-beta2 with LLVM 23.1.4, and
  `NaN` on 1.12.7 with LLVM 18. The program of the seed gives `NaN` in Julia only because Julia calls `f2` and does not copy it into the
  caller. LLVM knows the fault as llvm/llvm-project#246503, with a `sitofp` divisor in a comment. LLVM fixed it on `main` with bcb4e7d061
  (#202482), and LLVM 23.1.8 has it. The LLVM of Julia, `julia-23.1.4-4`, does not have it. The owner chose on 2026-12-20 to land parts 1
  to 5 with this fault open.

### Part 6: tuples and named tuples

Written on 2026-12-22, before the code. **The owner decided one point on this day** (decision 11): a tuple whose types only the run knows carries the types of its parts, and makes no new type. All
other points are proposals of the assistant, which the owner approved with the design on the same day.

**What the editor uses.** A count in the text of its 934 source files on 2026-12-22, without comments and docstrings. It searches for patterns in the text, so the numbers are not exact.

| Form | Count |
|---|---|
| more than one variable in one assignment, `a, b = get_pair()` / of these, with the values written on the right side | 2,064 / 202 |
| `for (a, b) in pairs` / of these, over `enumerate`, `zip` or `pairs` | 886 / 394 |
| a value in the list of a call, `f(items...)` / in an array / in a tuple | 561 / 113 / 76 |
| keywords from a value, `f(text; options...)` | 357 |
| a method with a variable number of arguments or keywords | 292 |
| `Tuple{…}` / `NTuple{…}` / `::Tuple` without braces | 575 / 229 / 83 |
| `NamedTuple` | 137 |
| names in names, `a, (b, c) = …` / `(; a, b) = …` / `a, rest... = …` | 1 / 1 / 0 |

**The cells need only the simplest form.** The 10 files of `source/kernel/cell` have one tuple and one `Tuple{…}`. Their 5 test files have about 20 tuples, 18 assignments with more than one variable, and one loop over a
tuple. None of them has `f(items...)`, a named tuple or a variable number of arguments. So part 6.1 is enough for the cells.

**Part 6.1 does not need the type parameters.** `Tuple{Int,String}` is a type of the language with rules of its own, as `Vector{T}`, `Ptr{T}` and `Union{…}` are. The type parameters could not give these rules later: a
tuple type has any number of parts, and `Tuple{Int}` is below `Tuple{Any}`, but `Box{Int}` is not below `Box{Any}`. So no work occurs two times.

**The types.**

| Type | What it accepts | In memory |
|---|---|---|
| `Tuple{Int,String}` | a tuple with these two types | its parts, as the fields of a struct that can not change |
| `Tuple{Int,Any}` | each tuple with two parts, whose first one is an `Int` | its parts: the `Int`, and one pointer for the open part |
| `NTuple{4,Int}` | the same as `Tuple{Int,Int,Int,Int}` | its parts |
| `Tuple{}` | only `()` | nothing |
| `Tuple`, `Tuple{Vararg{Item}}` | tuples of each length | one pointer |

- **A tuple with a known number of parts needs no memory of its own,** also when a part has an open type. So `return (count, item)` with `item::Any` makes no value.
- **In a place of an open type,** such as a field `Any`, a tuple is one pointer to this form. It is the same for each tuple, also for one with known types:

  ```
  "tuple" and the bytes of the search | count: 2 | Int, String | 3 | the pointer to "a"
  ```

  The first word is that of each value behind a pointer. Then come the count, the number of the type of each part in 4 bytes, and the values, each at the place that a struct gives it. A part that is
  a tuple too is a pointer to its own form.
- **The run process reads this form** in the search for free memory, in `===`, `objectid`, `isa` and the print. `x isa Tuple{Int,Any}` compares the count and then each part.
- **`typeof(pair)` and `Box(pair)`** need the type itself. When the compiler knows it, it is a constant. When only the run knows it, the run process makes it as each other type that only the run
  makes ([section 19 of plan B](a-call-selects-its-method-when-the-program-runs.md#the-general-code)), and it stays until the process ends.

**Rejected, by the owner:** the number of the tuple type before the values, as this plan said first. Each new list of types then makes a description that stays until the process ends, and an editor
that runs for days collects them without an end. **Rejected:** a box for each part. A tuple of four `Int` then has five values in memory.

**The forms.**

- **`pair[2]`** with a written number reads this part. A number outside of the tuple is an error of the edit, because Julia throws a `BoundsError` in each run. `pair[place]` has the type that all parts have, or `Any`.
- **`a, b = value`** takes a tuple or an array. The left side can have variables, fields and elements, as `x[1], point.y = 1, 2`, and `_` for a value that nobody uses. With too few parts, it is
  an error of the edit when the count is known, and a `BoundsError` in the run when it is not. The parts that are too many are lost, as in Julia.
- **`a, b = b, a`** makes no tuple. The code computes both values and then writes them.
- **`for (a, b) in pairs`** takes each element apart in the same way. `for part in (1, "a")` runs over the parts. The loop over `enumerate`, `zip` and `pairs` comes with `iterate` in step 4.
- **`(a, b) == (c, d)`, `length(pair)`, `isless` and `hash`** have methods of the language, by
  [the plan of the operations](an-operation-is-a-call-of-a-function.md#4-the-rule).
- **The text.** The printer writes `return (a, b)` with parentheses, `a, b = f()` without them, and `(1,)` for one part.
- **Refused, with a message:** `a, rest... = items`, and `(; width, height) = size`. The editor has one of them.

**Named tuples.**

- **`(width = 3, height = 4)`** is a tuple with a list of names in its type. `size.width` reads the part as a field of a struct, `size[1]` reads it by its number, and `(; width, height)` takes
  the names of the variables.
- **In a place of an open type** it has the form above with one more word, the list of the names. A process keeps each list of names one time. The text of the program names almost all of them, so they do not grow with the
  data.
- **The type in the text** is `@NamedTuple{width::Int, height::Int}`, or `NamedTuple` for each named tuple. The printer writes these forms.
- **`merge(size, options)`, `keys`, `values`, `haskey` and `get`** are functions of the library in step 5. The language gives them the read by a name that is a value, as `getfield(size, name)`.
- **The names are no fields of the store,** as section 5 says. A new name of a field changes no named tuple.

**The parts.** Each one ends with its tests green, the documents up to date, and one commit or more.

- [x] **Part 6.1: plain tuples.** Done on 2026-12-22 ([how it is built](#how-part-61-is-built)). The text, `Tuple{…}` and `NTuple{4,Int}` with a known number of parts, the form in a place of an open type, the search, `===`, `==`, `length`, the print, the
  index, the assignment, the loop, and the names in an argument of a closure. *Done when* each rule above for these forms has a test that compares with stock Julia, a tuple with a known number of parts makes no value in memory, and a process that made
  10,000 tuples with different lists of types has the memory of one that made 100. *Needs* `open-types-proof` on `main`, and no other step.
- [ ] **Part 6.2: tuples of each length.** `Tuple`, `Tuple{Vararg{Item}}`, `NTuple{N,Int} where {N}`, `(steps..., step)`, a tuple type that selects a method, `typeof` of a tuple whose types only the run knows, and the
  fields of `BoundsError`, `InexactError` and `MethodError` that hold a tuple. *Done when* each rule has a test that compares with stock Julia. *Needs* part 6.1, and part 3 of the type parameters, which
  selects a method by the form of a type.
  [The design](#the-design-of-part-62) of 2026-12-23 has two halves, 6.2a and 6.2b, and only the second one needs part 3 of the type parameters. The owner approved it on the same day.
- [x] **Part 6.3: named tuples.** Done on 2026-12-23 ([how it is built](#how-part-63-is-built)). *Done when* each rule above has a test that compares with
  stock Julia. *Needs* part 6.1.
- [x] **Part 6.4: `map`, `haskey` and an index with a symbol for a tuple with names** ([the design](#the-design-of-part-64)). *Done when* each form has a test that compares with stock Julia, also in an executable.

#### How part 6.1 is built

Written on 2026-12-22 by the assistant, inside the approved design. Each point is a decision of the assistant.

- **The rules of the types** are in [Tuple.gl](../../compiler/Tuple.gl). A tuple type is its text, as each other type, so no store and no question holds a new kind of data. Its layout comes from the text, without a
  question, as that of a closure. 20,000 random tuple types gave the parts, the name, the subtype rule and the size of stock Julia.
- **A tuple type with an open part is neither open nor exact.** `Tuple{Int,Any}` has a layout, but its value `(1, "a")` has the type `Tuple{Int,String}`. So a function for a constant `typeof` asks whether the type is exact, and
  not whether it is open.
- **One slot, `type Tuple`, is the type number before each form in a place of an open type.** The description of this slot has a kind of its own, because the size and the pointers are in the value and not in the
  description. No type of a program has this name, so a process has one such description for all lists of types.
- **The code makes the form when it knows the type of each part, and else the run process makes it.** With known types, the code stores the count, the types and the values at places that LLVM computes. With an
  open part, it gives the run process each part as a value of an open type, where a number lies on the stack. The run process reads the type before each value. So `(1, x)` with an `x::Any` that holds 5 has the
  same form as `(1, 5)`.
- **The code reads a part at a constant place while the types before it are exact.** After an open part, it asks the run process for the place. A part that is a number in the form and a pointer in the type gets a box.
- **One walk over the parts in the run process.** `find_next_part` in `Machine.c` gives each part with its type and its place. The search, the move, `===`, `objectid`, the number of the content, the print and the reason of a
  fault use it. The alignment of a part comes from the sizes in the description of its type, so no description got a new field.
- **An argument of a closure that is taken apart needs its type,** as in `((a, b)::Tuple{Int,Int},) -> a + b`. Without a type, its value is open, and `a, b = value` takes no value of an open type. The same is true for
  `for (a, b) in values` with a `Vector{Any}`.
- **The call of a function as a value** tests the types in a tuple when the function has one method for the count of the values. A function with two such methods that differ in a tuple type is refused as a value.
- **A loop over `()` is refused,** because its variable has no type and the loop never runs. The steps of the short tuples before 6.2b replaced this point.
- **The loops convert each element.** A loop whose body gives its variable `nothing` keeps a variable of the type `Union{Nothing,Int}`. Before this part, the code stored the number of the element in the place of
  this pointer, and the run crashed. The new code of the loops repairs this fault of `main`, and `run_changed_variables` of `TupleTest.jl` tests it.
- **Two tuple types join and meet part by part.** `Tuple{Int,Nothing}` and `Tuple{Int,String}` join to `Tuple{Int,Union{Nothing,String}}`. Two counts do not join.
- **Refused until part 6.2, with a message:** a call with a value of an open type when a method that can fit has a tuple type at this place. `typeof` of a value of an open type stops the run when the value is a
  tuple.
- **`a, b = "xy"`** is refused with a message, because the design takes a tuple or an array. Julia gives the two characters.
- **`NTuple{n,T}` takes a written number from 0 to 100,** and the printer writes it for more than three equal parts. The limit keeps an edit from a type with a million parts.
- **Two names of one argument of a closure are different.** Julia takes `((x, x),) -> x`, and the reader refuses it, as it refuses two arguments with one name. In an assignment, a name can stand two times, and the last part counts, as
  in Julia.
- **One limit against Julia:** `Tuple{Union{Int,Nothing}}` is below `Union{Tuple{Int},Tuple{Nothing}}` in Julia, and here it is not.

- **A request gives the whole right side as its value,** as the REPL of Julia does: `a, b = 1, 2` shows `(1, 2)`. The variables of the instance that it uses follow the order of the places: in `x[i], i = 2, 9`, the request
  uses `i` before it gives `i` a value.
- **For the facts of a method, a tuple is a new object that holds its parts,** as a struct is. So a method that takes an array out of a tuple and changes it changes the argument that the array came from. A tuple of numbers
  holds no object.
- **The comparison of two runs has two kinds more.** A tuple whose type the code knows is a struct whose fields have the names 1, 2 and so on. A tuple in a place of an open type is compared with the types in it. The report writes a
  part as `result[2]`.
- **An update of an instance looks into tuples.** A struct that changed is found in `pair[2][1]` as in `box.point`.
- **The state of `giulia run` holds no tuple yet.** The run process refuses it with the message for each other type that a state can not hold.
- **The check of a call looks at the kind of a type first.** The first form asked for each value of each call whether its type is exact, which read the tree of the struct again. The compiler then needed 15 % more memory
  for its own source. Now it needs 1.3 % more: 1,578 MB against 1,557 MB.
- **`==` of two tuples is a tree that the compiler makes,** as `==` of two arrays, since the own methods of the operations are there. The first form was code of its own, which could not call an own `==` of a
  part. The tree of two pairs is `return a[1] == b[1] && a[2] == b[2]`, and that of two tuples with different counts is `return false`. So the message about two parts that have no `==` is the one that these two parts
  have alone.
- **Each place on the left side takes each form that it has alone.** In `grid[1, 2], cell[], total = f()`, an own `setindex!` gets its part, and a variable that a closure shares gets it in its box.
- **What the facts say about tuples:** `pair[2]` throws nothing, and `pair[place]` can throw a `BoundsError`. `a, b = values` can throw it for an array, and not for a tuple. `typeof` of a value of an open type can throw an
  `ErrorException`, because the value can be a tuple. A loop over a tuple always ends, because no tuple grows.

What stock Julia does, from a run on 2026-12-22, and what the tests compare:

- `x[i], y[j] = v, w` computes `v` and `w` first, and then each place from left to right. So `i, x[i] = 2, 9` writes `x[2]`.
- With another value on the right side, as in `x[i], i = f()`, each variable gets its part when the part is read, and the fields and the elements get theirs after the last part, from left to right. A `catch` sees the difference:
  with `a, b = [7]`, `a` is 7 when the `BoundsError` comes.
- An array of tuples gives its type to the print of each part: `[(true, 1)]` prints `Tuple{Bool, Int64}[(1, 1)]`, and `[(1, "a")]` prints without a type.
- More than three equal types at the end of a tuple type print as one: `NTuple{4, Int64}` and `Tuple{String, Vararg{Int64, 4}}`.

The steps of part 6.1:

- [x] The rules of the types, compared with stock Julia. The list of the files of the compiler gets the file with the next step.
- [x] The text: the parser, the reader, the printer, and the uses of a type. The reader agrees with the parser of Julia on a program with each form, and on 80 new pieces of text in each place of a program.
- [x] The checker: 21 bodies with the type that it finds, and 27 with their messages.
- [x] The code for a tuple with a known number of parts, compared with stock Julia.
- [x] The form in a place of an open type: the search, `===`, `objectid`, `isa`, the print and the calls of values, compared with stock Julia. The results stay the same when a search starts after each value and at each
  check of the code.
- [x] The requests of an instance and the facts of a method. The types of 13 requests with tuples are those of stock Julia, and 28 requests show the text that it prints.
- [x] The comparison of two runs and the values of an instance after an edit of a struct, in both servers.
- [x] The random programs, and the measure of the memory with 100 and with 10,000 lists of types.

What the last step showed:

- **500 random programs with 3,000 calls give the results of stock Julia.** 60 % of the programs have tuple types. They make tuples, take them apart, run loops over them, and ask `isa`, `==`, `===` and `typeof`. About 1,800 programs
  of the earlier versions of the generator also gave no difference.
- **The random texts found one fault of the parser,** which is corrected. With a new line or a comment between the last comma and the `)`, as in `((left, right), # c` and `) -> left + right` in the next line, the parser did
  not see the comma. The closure then had two arguments in place of one. `ReaderComparisonTest.jl` compares 16 such lists with seven texts after the comma. After the correction, 3,018 random layouts and 39,000 random texts gave
  no difference.
- **A tuple whose types the code knows makes no value in memory.** The code of three functions that make, return and take apart such tuples calls no function that gets memory.
- **The memory does not grow with the lists of types.** After a search, the memory of an instance has 128 KB with 100 different lists, and 192 KB with 1,000, 3,000, 10,000 and 32,000 lists. The numbers are the same when all tuples
  have one list of types, so the second page of 64 KB comes from the way of the search. The test allows this one page.
- **Each command knows tuples.** Three programs with tuples went through all commands of both servers: edits, `uses`, `compare`, `rename`, `bind`, `delete`, `merge` with a conflict and with `--only`, `explain` and its facts,
  `test` at each level, `save`, `load`, `collect`, `build`, a new start, and an instance with `update` and a copy. Each answer that both servers give is equal. The merge with the closures needed one more rule: an instance also
  looks for a function in a tuple, so a request gets the code of now for it.
- **The random edits of `QuestionTest.jl` have a new seed.** With the new generator, the old seed no longer reached each kind of fact.
- **A program without tuples costs about 1 % more, and not 3 %.** The first form of this part had two avoidable costs. The writer of LLVM copied the body of each function one more time, to put the memory of a tuple at its start. Now it makes
  this copy only for a function with such memory. And the code for a tuple stood inside the loops of the search for free memory, so the C compiler no longer put the small functions of the loop into it. Now this code has functions of its
  own, with the mark `RARE`. The compiler on the source of `2bb1785`: 5.279 G instructions with the closures, 5.336 G now, before 5.402 G. A `load` of 10,000 functions: 29.63 G with the closures, 29.76 G now, before 30.04 G. The written code
  of `2bb1785` is equal byte for byte.
- **The new seed has 98 functions more,** 2,786 in 2,471,114 bytes, which is 5.1 % more. A clone with the old seed wrote it, and two more clones, each with the seed of the one before, wrote the same bytes.
- **`FaultsTest.jl` has a limit for an endless loop.** The random faults come from the text of the reader, and with the tuples one of the six faults made a loop without an end. The test process ran until its limit of 14 s and used 350 G
  instructions, which is 11 % of the budget of all test files. The test now stops each fault after 8 s and uses the faults 7 to 12, which have no such loop. `WorkersTest.jl` tests the stop of an endless loop.
- **The random texts found a second fault of the parser,** which is corrected. In `total,` with `= 0, "none"` in the next line, the parser accepted the `=`, and Julia refuses it. A value after a comma can be in a later line, and the `=` after the last comma can
  not. `ReaderTest.jl` and `ReaderComparisonTest.jl` test both.
- **The tests made room for the new ones.** All test files together used 101.2 % of their budget. `run-faults.jl` now checks its command before it loads the compiler, so a wrong command costs 2 G instructions in place of 19 G. And the random
  rounds of `PrinterTest.jl` and `ReaderComparisonTest.jl` are smaller, because the comparisons `printer` and `reader` do the same with more rounds.
- **The exact measures of the land.** 29 rows are worse than on `main`, and the owner accepted each group. The compiler itself: up to 9.9 %, because it has 96 functions more. The small run process, `giulia` and each executable: 5 to 7 %, because the
  run process has the code for a tuple in a place of an open type. The seed: 5.1 %. All other rows: up to 3.0 %. The same source, that of `2bb1785`, costs the compiler 0.3 % more.

#### How part 6.3 is built

Written on 2026-12-23 by the assistant, inside the approved design. Each point is a decision of the assistant, and [decision 164](../../documentation/design/architecture-decisions.md) has the main ones.

**What stock Julia showed first.** A named tuple type does not grow with its parts, as a tuple type does: `@NamedTuple{a::Int}` is not below `@NamedTuple{a::Any}`, although `Tuple{Int}` is below `Tuple{Any}`. And
`convert(@NamedTuple{a::Any}, (a = 1,))` gives a value that keeps the written type: it prints as `@NamedTuple{a}((1,))`, and it is not `===` to `(a = 1,)`. The approved design does not name this. So these points follow Julia:

- **The type has the form of Julia,** `NamedTuple{:width,:height,Tuple{Int,Int}}`: the names as symbols, and one tuple type. The rules for what stands in braces already read such a text, so an edit of a struct
  that a part names, a type parameter and a use need no rule of their own.
- **A literal whose types only the run knows has a limit,** `NamedTuple{:a,<:Tuple{Any}}` for `(a = item,)` with `item::Any`. A written `@NamedTuple{a::Any}` has no limit, so it is exact, and `typeof` of its value is a constant. No
  text of a program can write the form with the limit.
- **A place that converts in Julia converts here:** a field, an element, a result with a written type. A value goes there when its names are the same, in the same order, and each part fits. An argument of a method converts
  nothing, as in Julia.
- **In a place of an open type** the first word is the number of a second slot, `type NamedTuple`. The first part of the form is the list of the names, as one symbol such as `width,height`. So the table of the symbols keeps each list one time, and
  the search, the move, `===` and the number of the content need no code of their own. A part whose written type is open has the number of this open type, and its value is a pointer.
- **`NamedTuple` without braces is an open type.** All its values have the type number of `type NamedTuple`, so `isa`, a method `f(options::NamedTuple)` and a `Union` with it work as for a struct. `options.width` and
  `getfield(options, name)` find the name in the run.
- **Two named tuples with different names join to `NamedTuple`,** as two functions join to `Function`.
- **A name that is not there** is an error of the edit when the compiler knows the names, and else it ends the run without a `catch`. Julia throws a `FieldError`, whose field `type` is a type that only the run
  knows. Part 6.2 brings such types, and then the `FieldError` too.

**Refused, with a message:** `(; options...)` and `(; name => value)`, which need the keywords from a value (part 6 of step 3); `(; width, height) = size`, as the design says; `size[:width]`, because `getfield` does it; and a method that would be
selected by the types in a named tuple which only the run knows, until part 6.2.

The steps of part 6.3:

- [x] The rules of the types and the text: the parser, the reader, the printer, and the uses of a type, compared with the parser of Julia. Done on 2026-12-23. `NamedTuple` is a type that the compiler defines, beside `Function`,
  so the checker treats it as an abstract type. A call of the type of a named tuple is refused with a message.
- [x] The checker and the code for a named tuple whose types the code knows, compared with stock Julia. Done on 2026-12-23. `can_take` says where a value converts into the type of its place. Two tuples can be the same for `===` only with
  the same names, and with the same written types when a part has an open type. An index with a symbol, such as `size[:width]`, has a message that names `size.width` and `getfield`.
- [x] The form in a place of an open type, the type `NamedTuple`, and the print. Done on 2026-12-23. The names stand as one symbol before the parts, so `find_next_part` reads them for the search, `===`, `objectid` and
  the content of a value. The description of a type such as `@NamedTuple{a::Int}` has the names as a text, for a tuple in a field or in an array. Julia prints a tuple with a part of an open type with its type, as
  `@NamedTuple{a}((1,))`, and the print follows it.
- [x] `options.width` with `options::NamedTuple`, and `getfield` with a name that is a value. Done on 2026-12-23. One function of the machine, `take_named_part`, finds the part by its name.
  - **The step does not wait for the branch `open-fields`,** as this plan said first. A `FieldError` with the type `NamedTuple` in its field `type` would differ from Julia, so a program could get a wrong result.
    So a name that is not there ends the run with a reason and without a `catch`, as `open-fields` does it for a struct with a field that the language does not have. Both use the fault `FAULT_FIELD_LIMIT`.
  - `getfield` of a struct and of a tuple without names is refused with a message.
- [x] The merge with the branches `small-forms` and `two-kinds-of-numbers`. Done on 2026-12-23.
  - **A place with a type converts a number or a tuple with names, and not a number in such a tuple.** `(a = 1,)` in a field of the type `@NamedTuple{a::Float64}` is refused with a message. Julia converts each part there.
  - **The index of a tuple with names is an `Int`.** `two-kinds-of-numbers` lets each type of whole numbers be an index. Julia has `getindex(::NamedTuple, ::Int)` only, so `size[UInt8(2)]` is a `MethodError` there, and here a message.
  - An array can have elements of a type of tuples with names that have no value yet, `size[end]` is the last part, and `"$(size.width)"` shows a part.
- [x] The merge with the branch `open-fields` (c5b3d14c). Done on 2026-12-23.
  - **`item.width` with `item::Any` ends the run** when the value is a tuple with names, and the reason names `isa NamedTuple`. The compiler gives such a read the type of the fields with this name in the
    structs of the program, and a part of a tuple can have each type. After the test, `options.width` gives `Any`. Rejected: `Any` for each open read, because a tuple is rare there and a field of a struct is not.
  - **A field that the run finds can hold a tuple with names.** `make_open_value` gives it the written types of the field, and `can_hold_value` compares the names and the written types. The run process converts no
    tuple, so it ends the run where Julia converts one. When all fields with the name have one type, the code converts the tuple before the write.
  - **A union with a type of tuples with names is no union with one struct.** `has_no_fields` says that such a tuple has fields, so `x.size` finds the field in the run.
  - **The facts of `options.width` and of `getfield` with a value as the name** say that they can throw a `FieldError`, and that they work with a type that only the run knows. So a method with the restriction `exact_types`
    has none of them.
- [x] The requests of an instance, the facts of a method, the comparison of two runs, and the values of an instance after an edit of a struct, in both servers. Done on 2026-12-23, before the read by a name.
  - **The report about two runs** names a part with its name, as `result.size.height`, and describes the tuple as `(width = 3, height = 6)`. Two values can now show the same and have two types, as the part `value` of
    `@NamedTuple{value}` and of `(value = 1,)`. The report then says `1 of another type`. Before, it said `in another object` for each two values that show the same.
  - **A variable of the type `NamedTuple` can hold each struct and each function,** so an update of the instance walks from it as from `Any`.
  - **A request did not find the variable of a short keyword,** as in `draw(text; scale)`, and so not that of `(; scale)`. One line repaired both.
  - **The description of a tuple with names says whether only the run knows the type of a part.** The instance prints a variable from the description of its type, and `(a = item,)` prints without a type in Julia.
  - **A field of two structs can have tuple types of two layouts,** such as `Tuple{@NamedTuple{a::Int},Int}` and `Tuple{NamedTuple,Int}`. A use gives the second type, which is no open type, and the code read each value in its
    layout, so the run ended with signal 11. The repair of `open-fields` (870e9253) reads such a value through the run process, because `is_exact_type` asks each part. Two types of tuples with names never contain one another, so
    a field with two of them gives `Any`, which had no fault.
- [x] The random programs, the documents, the seed and the exact measures. Done on 2026-12-23. 40 % of the programs have types of tuples with names, half of them with a part of an open type, and the
  type `NamedTuple`. The random numbers for them come from a generator of their own, so each other program of a seed stays the same.
  - They found one fault: `invoke(f, Tuple{typeof(options)}, options)` with `options::NamedTuple` was refused, although it works with `options::Any`.
  - The seed of `KeptAnswerTest.jl` no longer reaches each kind of question, and all answers are right. It has the seed 3027, and about one of 40 seeds covers each case. A merge that changes the programs of a seed can need another one.
  - The short comparisons with other programs found two faults in the test tools, which each program can meet: the check of a set of restrictions wrote `same_result` beside a declared `outside_effect`, which the checker
    refuses, and a name that is not clear can stand in a condition of a method.
  - **The size of the run process goes in pages of 4 KB.** Its code ended 481 bytes above a page boundary, so the named tuples added 8 KB to each executable. The functions that print or find such a tuple run seldom, so they have
    the mark `RARE`, and `make_tuple` makes no copy of the types. Now an executable has 4 KB more than on `open-fields` (2.6 %), and the small run process 3.2 % more. 1.3 KB of the page are free.
  - **The seed** has 3,308 functions in 3,049,581 bytes.
  - **The cost against `open-fields` 0e5bd68b.** The compiler has 2.6 % more functions, its file is 2.0 % larger, and it needs 2.9 % more instructions for its own source, which is larger too, and 0.5 % more for the source of 2bb1785.
    The first build of the compiler needs 2.5 % more, and a build without an edit 2.1 % more. The owner accepted these losses, and those of the executables, before the land. `set --whole`
    needs 0.8 % more, and the other cycles of an edit are inside their steps.
  - **A `load` into an empty store needs 1.95 % more, and the code of the server is not the cause.** A profile of both versions gives the server code 0.1 % more. The search of the memory does 0.6 of the 0.7 thousand million more
    instructions.
  - **A process of the comparison `questions` needs up to 4.9 GB** after five rounds, so a runner of GitHub has two of them.

#### The design of part 6.2

Written on 2026-12-23 by the assistant, before the code. The owner approved the design in two halves on the same day. The points are proposals of the assistant that the owner approved with it. The rules follow stock Julia, from a run of 120 forms on this day.

**What the editor uses.** A count with the parser of Julia in its 934 source files:

| Form | Count |
|---|---|
| a method with `Tuple` without braces at an argument, as `steps::Tuple` | 66 |
| a list in a tuple, as `(steps..., step)` | 93 |
| `Tuple{Vararg{T}}`, each one the type of a field | 3 |
| functions whose methods differ in a tuple type, so the types in a tuple can select | 3 |
| `NTuple{N,T} where {N}` | 0 |

**So the part has two halves, and only the second one waits for part 3 of the type parameters.**

| | What it gives | What it needs on `main` |
|---|---|---|
| 6.2a | the types, their reads, `(steps..., step)`, and the exceptions | part 2 of the type parameters, because both change the same files |
| 6.2b | a tuple type that selects a method, and `typeof` | part 3 of the type parameters, which brings the forms of the types and the types that only the run makes |

Part 5 of step 3, a method with a variable number of arguments and the call `f(items...)`, then needs only 6.2a. Its arguments come as one `Tuple{Vararg{Cell}}`, and its call compares the values without a row in the table. Only `cells::T...`
with `where {T}` needs the type parameters.

**The types of 6.2a.**

- **`Tuple`, `Tuple{Vararg{Item}}` and `Tuple{Int,Vararg{String}}` are open types.** A value is one pointer to the form that a tuple already has in the place of an open type. So the search, `===`, `objectid` and the print
  of a tuple need no new code.
- **One type has one text.** `Tuple{Vararg{Any}}` is `Tuple`, `Tuple{Vararg{Int,2}}` is `Tuple{Int,Int}`, and `NTuple{N,Int} where {N}` is `Tuple{Vararg{Int}}` when nothing else uses `N`.
- **A tuple with names is not below `Tuple`,** as in Julia.
- **The test of a value** walks over its parts. `value isa Tuple` compares only the type number. A place that converts in Julia, such as a field, tests the parts and converts nothing: a tuple that does not fit is refused, as for the other types.
- **Two counts join.** `()` and `Tuple{Int}` join to `Tuple{Vararg{Int}}`, because all parts have one type. In each other case they join to `Tuple`. So a loop with `steps = (steps..., i)` has a type, and a loop with `a = (a,)`
  ends with `Tuple` in place of a type that grows without an end. An array of two counts, `[(1,), (1, 2)]`, stays refused, because its type is visible: Julia gives `Tuple{Int64, Vararg{Int64}}`.

**The forms of 6.2a.**

- **`steps[2]` and `steps[place]`** have the type of the part when each value has one there, else the type that all parts have, or `Any`. An index outside of the tuple throws a `BoundsError`. `length`, a loop, and `a, b = steps` work as for an array.
- **`(steps..., step)`** computes all parts from left to right, and then reads the lists. So `(items..., push!(items, 2))` sees the new element, as in Julia. When the compiler knows each count, it is a tuple with known parts and
  calls nothing. Else the run process makes the form in one call.
- **A list can be a tuple, a tuple with names, or an array.** For another type, the checker gives a message. A value of the type `Any` that is none of them ends the run without a `catch`, until `iterate` is in the language.
  Julia also takes a text and a number: `(5..., 3)` is `(5, 3)`.
- **`(steps..., step)` has a function of its own in the run process,** `collect_tuple` in `runtime/OpenOperation.h`, with the entry 179 of the machine. This is a decision of the assistant from 2026-12-24. The function walks
  over the values and copies each part directly into the new tuple. The plan before this decision was to use `iterate_value` of step 3.4 of
  [the type parameters](a-call-selects-its-method-when-the-program-runs.md). That function gives one element as a value of its own, and it finds each part of a tuple from the start. So a tuple with 1,000 parts would need about
  500,000 steps for each new part. The loop over a tuple and `a, b = steps` use `take_part`, which the run process has already, so 6.2a needs nothing of `iterate_value`.
- **`holds_value` comes from the type parameters,** with its entry 169 and its text. The test for a type such as `Tuple{Int,Vararg{String}}` uses it. The part that comes to `main` first brings it.
- **The description of a type such as `Tuple{Int,Vararg{String}}`** has the kind 10. It lists the types of the parts in the place of the supertypes, and the last one is that of the part that repeats.
- **The tree has two new nodes:** `NODE_SPLAT_TUPLE` (59) is a tuple with a list in it, and `NODE_SPLAT` (60) is the list with its `...`. A kind of its own keeps `NODE_TUPLE` a tuple whose parts the text gives.
- **A method `f(steps::Tuple)` selects by the type number,** as `f(options::NamedTuple)` does. A call whose value can fit two tuple types stays refused until 6.2b.
- **`==` of two such tuples** needs the operations with values of open types, step 5 of [the operations](an-operation-is-a-call-of-a-function.md). Until then it works when all parts have one exact type.
- **The exceptions** get the fields of Julia: `i` of a `BoundsError` is `(5,)` for an array, and `5` for a tuple or a text. `args` of an `InexactError` is `(Int8, 300)`, and `args` of a `MethodError` has the values of the call.
- **`args` of a `MethodError` has the values of the call,** in the order of Julia: `a > b` gives `(b, a)`, because Julia calls `isless(b, a)`, and a value that does not change into the type of its place gives
  `(Int64, "a")`, because Julia calls `convert(Int64, "a")`. Julia adds values of its own in two cases, and the language gives only those of the program: a call with keywords, which is `Core.kwcall((size = 2,), draw, 1)`
  in Julia; and `round`, `div`, `fld` and `cld`, which get a `RoundingMode`. The field `f` of a `MethodError` stays refused.
- **The call itself gives these values to the run process.** `select_method` gives the entry of the method that the code calls. When no method fits, it gives a function of the run process in place of a method. The code
  calls it with the values, and the function throws the exception. So a call that finds its method runs no new instruction, and the code of a selection gets no new text. The function `refuse_call`, with the entry 180
  of the machine, gives the same function for the call of a value that is no function, for a stop in an exact code, and for a keyword that a method does not have. This is a decision of the assistant from 2026-12-24.
- **`BoundsError(items, (5,))`** is a value that a program can make now, because the language has all of its fields. `InexactError(…)` stays refused, because its method takes each number of values.
- **A thrown tuple that nothing catches** gets the name of Julia in the answer, such as `Tuple{Int64, String}`, and not `Tuple`. The run process writes the name before the print in the text of the fault, and the
  size of the name stands beside the number of the type. So the numbers between the processes stay the same.

**The rules of 6.2b.**

- **A tuple leaves no row in the table of selections.** This is decision 11. The row of a call holds the methods that are left, and the run process compares the parts with the forms of these methods at each call.
  So 10,000 lists of types leave nothing.
- **The form of a tuple type comes from part 3,** with a known count: `TYPE_FORM_TUPLE` for the selection and `TYPE_FORM_MADE_TUPLE` for a type that the run makes. This part adds one thing to them: a last part that repeats.
- **Two methods without a winner,** as `g(::Tuple{Int,Any})` and `g(::Tuple{Any,Int})` for `(1, 2)`, throw the `MethodError` of Julia.
- **`typeof(steps)`** gives a type that the run process makes and keeps until the process ends, as each other type that only the run makes. With it, a name that no part of a `NamedTuple` has throws a `FieldError`.
- **A type parameter whose value is such a tuple** gets the same type when the code uses it as a type, such as `T[]` for `value::T`. Part 3 stops the run there with "not in the language yet". A call that only passes the
  tuple makes no type, so decision 11 holds. This rule was not in the text that the owner approved on 2026-12-23. A session added it on 2026-12-24 (5d35cd54d) without a question. The owner approved it on 2026-12-27, with the
  build of [step 2](#how-step-2-of-part-62b-is-built).

**Not in this part:** `N` as a value in the body, or at two places of a method. The editor has no method with `NTuple{N,T}`. A type parameter that is a number comes with `Val{K}`, in part 4 of the type parameters.

**The functions that take a known count today,** and that 6.2a must change: `is_tuple_type` and the rules of [Tuple.gl](../../compiler/Tuple.gl) on `main`; and `fit_tuple!`, `widen_type`, `open_filled_type`, `grows_with_parts` and `needs_type_form` on
the branch of the type parameters, as its session says.

**The steps.** Their number is fixed.

- [x] **6.2a, step 1:** the text and the rules of the types. *Done when* the subtype rule and the texts agree with stock Julia for 20,000 random types. Two runs with 20,000 pairs of random types each gave no
  fault of the compiler. The test `TypeParameterTest` compares 4,000 pairs.
- [x] **6.2a, step 2:** the checker, the code and the run process. *Done when* each rule above has a test that compares with stock Julia, also with a search for free memory at each check of the code. The test is
  `OpenTupleTest`, which uses 0.6 % of the budget. In `typeof` and in a print, `Tuple{Int,Vararg}` has the name of Julia, `Tuple{Int64, Vararg}`. A place such as a field of the type `Tuple{Vararg{Int}}` converts
  nothing: for `(1, 2.0)`, which Julia changes into `(1, 2)`, the run ends and no `catch` takes this end.
- [x] **6.2a, step 3:** the exceptions, and both servers: a request, an instance with its update, a copy, and the comparison of two runs. *Done when* both servers give equal answers. The test of the exceptions is
  `ExceptionFieldTest`, which compares 24 calls with stock Julia and uses 1.0 % of the budget. The comparison of two runs gives each type of a tuple of each length the kind of `Tuple`, because a value of it has the same
  form. The update of an instance walks over the types in the braces of such a type, and `Tuple` can hold each struct, as `NamedTuple` can.
- [x] **6.2a, step 4:** the random programs, the seed, the measures and the documents. *Done when* 500 random programs give no difference, and 10,000 lists of types leave no more memory than 100. Work of 2026-12-24:
  - [x] **The documents:** the section "Tuples of each length" of [language.md](../../documentation/package/compiler/language.md), and the decisions 194, 195 and 196.
  - [x] **The generator of random programs** has these types in 35 % of the programs, with random numbers of its own. So a program without them stays as it was. It found two faults of the steps 2 and 3:
    `steps[2]` with a written index had the fact "makes nothing", although its code can make a value; and `(steps..., walk)` with a `Walk <: Step` had the type `Tuple` in place of `Tuple{Vararg{Step}}`.
  - [x] **The comparison of 500 random programs** with stock Julia: 620 programs with these types and 3,714 calls gave no difference. 24 calls used an operation of Julia that the language does not have.
    194 programs without these types have the same text as before. Two rounds of each of the comparisons `printer`, `memory` and `library` gave no difference.
  - [x] **The comparisons `instances`, `questions` and `executables`,** which need about 4.3 GB: one round of each with the seed 4100 gave no difference.
  - [x] **The lists of types:** after 100 lists, 10,000 others let the memory of the process grow by 60 kB. The test is in `OpenTupleTest`, with a limit of 200 kB. Its new calls found a third fault:
    `way.steps[end]`, an `end` in the index of a field, read a wrong number.
  - [x] **The trial of the last merge,** 2026-12-24, on the branch `tuples-of-each-length-trial`, with the texts of `showerror`, the depth of the calls, `Ref`, and the files of a test. Its decisions:
    - A `MethodError` keeps its values first and its function second, because a print and the search of a field by its name read the first fields.
    - The text of `showerror` for a refused call comes from the values of the call. So the code gives the types of the values no more.
    - The `showerror` of a `MethodError` that an exact code throws was empty, or it had the text of an earlier exception. Its code now gives the slot of the block `methods f(T)` of the call, for the name of
      the function, and the types come from the values. The test `ShowErrorTest` has 18 such calls.
    - A print of an array with elements such as `Tuple{Vararg{Bool}}` gives each part its known type, so `true` is a `1` there, as in Julia.
    - A stop inside `Any[a, b]` takes the place of the whole array, as a stop inside each other form does.
  - [x] **The faults that the checks of the common land found,** 2026-12-24. Each repair has a test that is red without it:
    - The comparison `reader`: a wrong part in the braces of a tuple type, such as `Tuple{false}`, stopped the compiler, and `NTuple{1,Vararg{Int}}` had no error. The test is in `ReaderComparisonTest`.
    - A call with a value of an open type beside a tuple whose parts the compiler knows found no method, because the block of the selection compared the type of the known tuple with the slot
      `type Tuple`. The block now makes no test for an argument whose type fits already. The random programs have a family of such calls. Without the repair, 136 of 200 such families differ from Julia.
    - Two methods with a type parameter, one with an argument of the type `Tuple`, ended the edit with a fault of the server. The comparison of two methods read the braces of `Tuple`, which has none.
      A table in `OpenTupleTest` puts `Tuple` beside ten other types in each form where the compiler compares two types: the order of the methods, a union, the braces, the limit, the result and `isa`.
    - The answer of `evaluate` showed `Tuple[(true, false)]` as `(1, 0)`. A part of a tuple is now known by the type of its place, as in `show` of Julia.
    - A kept result of a test did not see a new method for the type of a tuple: the name of the selection had only `Tuple`, which is all that the run knows. It now has the tuple types of the call.
      The fault exists on `main` too for a union such as `Union{Nothing,Tuple{Int,Int}}`.
  - The same table found two rules that differ from Julia, and that differ without the types of this part too. They are not repaired here:
    - A type parameter that stands two times in the limit of another one takes one exact type in Julia: `pick(x::T) where {S, T<:Tuple{S,S}}` does not take `(1, "a")`. Giulia takes it. The rule is in
      `put_limit!` of `TypeParameter.gl`, and in `fit_tuple!` and `make_general_call` of `TypeMatch.gl`.
    - With `struct Box{T<:Union{Int,String}}`, `take(::Box{<:Union{Int,Float64}})` is not narrower than `take(::Box)` in Julia, because Julia does not use the limit of the struct there. Giulia uses it.
  - [x] **The seed and the checks of the common land,** 2026-12-24, at 64e8056f, with the bounds of the calls, `Ref`, the two owners, the caught broken values, the files of a test and the own `show` methods. The seed has
    4,461 functions in 4,258,239 bytes. All 90 test files pass, with about 36,600 checks. The comparisons `again`, `language`, `operations`, `servers`, `type-parameters` and `conditions` have no difference from
    the seed 1000, in 72 rounds. The last of three runs with 3 processes used 136.1 % of the budget. The owner allowed up to 150 % for this entry on 2026-12-24, in the session of the coordinator. In this run, `FaultsTest` failed one
    time: the job was at its limit of 8 GB, and the system ended processes of it. The file passes alone.
  - [x] **The exact measures of 64e8056f,** beside own-show 1dfbeea0 and beside 6bd9a4b8, which has own-show and the files and the inputs of a test. The entry has these parts more: the tuples of each length,
    the bounds of the calls, `Ref`, the two owners and the caught broken values:

    | measure | own-show | 6bd9a4b8 | entry | beside 6bd9a4b8 |
    | --- | --- | --- | --- | --- |
    | `CompilerRounds`, instructions of a round | 12,682 M | 12,741 M | 13,525 M | +6.2 % |
    | the compiler as a file compiles its source, instructions | 12,547 M | 12,543 M | 13,257 M | +5.7 % |
    | the first build of the compiler, instructions | 169,170 M | 169,244 M | 176,250 M | +4.1 % |
    | a build without an edit, instructions | 874 M | 874 M | 910 M | +4.1 % |
    | a build after an edit, instructions | 970 M | 971 M | 1,007 M | +3.7 % |
    | functions that the first build compiles | 2,479 | 2,480 | 2,573 | +3.8 % |
    | the compiler as a file, bytes | 2,547,745 | 2,558,945 | 2,645,281 | +3.4 % |
    | the machine code of the compiler as a file, bytes | 2,269,201 | 2,272,209 | 2,350,353 | +3.4 % |
    | the seed, bytes | 4,114,919 | 4,124,321 | 4,258,239 | +3.2 % |
    | `giulia`, bytes | 590,680 | 636,040 | 657,528 | +3.4 % |
    | the small run process, bytes | 221,856 | 227,504 | 236,624 | +4.0 % |
    | the `set` of one edit, instructions | 12.86 M | 12.88 M | 13.13 M | +2.0 % |

    The files of small programs are two or three pages of 4,096 bytes larger, 3.5 % to 5.2 %. The instructions of the compiled programs changed by at most 1.9 %, in `TextWork`.
    `CompilerRounds` as a file has 1,152 bytes more than the compiler as a file, so it grew by the same share, and the memory of its work grew by 0.4 %, or 2.2 % beside own-show.
    **The owner, 2026-12-24:** "Yes", to the question about these rows and the files of small programs, for the common land and push, and "Yes" to a second question about the two rows of `CompilerRounds`.
- [x] **Short tuples, fault 46:** `typeof` of a tuple that only the run knows ends the run, and no `catch` takes this end. Before this step, it threw an `ErrorException`, so a program with a `catch` went on with a wrong
  value. The adversarial test `TypeOfTupleStopsTheRun` passes.
- [x] **Short tuples, fault 41:** a loop over `()` runs zero times. The check goes over it as over each other code that never runs, and takes it out of the tree. The adversarial test `LoopOverEmptyTuple` passes.
- [x] **Short tuples, fault 42:** in an exact code, `value[3]`, `a, b = value` and `for (a, b) in values` throw the `BoundsError` of Julia for a tuple with too few parts. The stop holds the assignment without the missing
  parts, so the variables before them have their values in a `catch`. The first pass of a loop stops, and a loop without a pass runs zero times.
- [x] **Short tuples, fault 43:** in an exact code, an operator such as `value + 1`, `value < 1`, `-value` or `value ÷ 2` throws the `MethodError` of Julia for a tuple. `value < other` with two tuples, or with an `other`
  that only the run knows, still ends the run as "not in the language yet", because Julia compares two tuples.
- [x] **Short tuples, fault 30:** `(value..., 1)` takes a number, a character and a text, also when only the run knows the value.
  - **The owner, 2026-12-24:** "Yes", to the question about these five repairs on one branch before 6.2b.
  - **The owner, 2026-12-25:** "yes, land and push short-tuples under those conditions". The conditions: all test files pass, the random comparisons show no difference, no measure is more than 2 % worse than its record on
    `main`, and the coordinator gives the sign. The branch lands with the second shared entry of this day.
  - **A fault of Julia in the comparison `type-parameters`:** the round 225012 ends with a `StackOverflowError`. Julia 1.14.0-beta2.37 fills its stack when it defines `Made{Vector{<:T},T}(::Union{Nothing,Vector{T}}) where {T} = 1`
    and then `Made{T,Vector{<:S}}(::Vector{<:T}) where {S<:Item,T} = 2` for `struct Made{P,Q<:Vector{P}}` with one field of the type `Q`. This text alone shows it, and Julia 1.12.7 takes both methods. **The owner, 2026-12-25:** "yes, the
    fault of Julia does not count, land short-tuples".
  - **Shown by** `ShortTupleTest`: 37 methods with six tuples each, and 14 lists behind `...`, beside stock Julia, also with a search for free memory at each new value.
  - **What stays:** a tuple in a place of another type, such as a field of the type `String`, still ends the run in an exact code, where Julia throws the `MethodError` of `convert`.
- [x] **6.2b, step 1:** the selection. *Done when* random methods with tuple types select as stock Julia does, and 10,000 lists of types leave no more memory than 100. It is built on the branch `choose-by-tuple-parts`, and it is not on `main` yet.
  [How it is built](#how-step-1-of-part-62b-is-built) names what still stops.
- [x] **6.2b, step 2:** `typeof`, a type parameter whose value is a tuple, the `FieldError`, the seed, the measures and the documents. *Done when* each rule above has a test that compares with stock Julia. It is on `main` since 2026-12-28,
  with the land 32ba3d406. The rules about the selection between methods belong to step 1. [What the build decided](#how-step-2-of-part-62b-is-built) names what still stops.

#### How step 1 of part 6.2b is built

**The owner, 2026-12-30, 01:01:** "Yes to all 7", to a list whose point 6 was "Build, on a branch only, the choice of a method by the types in a tuple? Without it, 485 methods of the IDE do not compile." **The owner, 2026-12-30, about 01:10:** "Yes, you can build that", to the
question of the session "Giulia operation functions" whether it can build this on a branch and test it there, with no land and no push. The points below are decisions of the assistant inside this answer.

[Decision 323](../../documentation/design/architecture-decisions.md#323-a-call-selects-by-the-types-in-a-tuple-that-only-the-run-knows) has the design and what still stops. The work had two parts:

- [x] **The edit takes the call** (7749d9fa8). The run ended there only when the types in the tuple could change the winner. With this part, the program of the whole editor with 25,539 definitions has 0 errors in place of 483, and 0 blocked definitions in place of 13,175.
- [x] **The run compares the types in the tuple.**

**What the build decided:**

- **A type parameter that stands at two places needs the values too,** as in `same(first::T, second::T)`. Two tuples are of one type only when all their parts are.
- **The question `ASK_TUPLE_OBSTACLE` is gone** ([decision 302](../../documentation/design/architecture-decisions.md#302-the-check-for-a-tuple-behind-an-open-call-is-an-answer-of-the-store)), because the compiler refuses no such call.
- **A body with a function as a value reads the list of the methods of its name.** The question that went away was the only thing that this body read about them, so the search for the callers did not find the body.
- **A type parameter for a tuple in a tuple** still ends the run when the body uses it as a type. The types of a general code come from the values of open types, and a part of a tuple is no such value. This is open, for a later question to the owner.
- **One open value can open another one.** For `find_both((value, 1), (value, 1))`, a method can be possible only when the run knows the types of the second value, and then the first value needs them too. So `open_tuple_types` looks again until nothing changes.
- **An index opens the tuple too.** The first build refused `grid[(value, 1)]` and `grid[1] = (value, 1)` with the advice `value::Any = …`. This advice was wrong: a local variable with a written type keeps the narrower type of its value. The code of an index already gives
  each value the type of the slot, so only the check of the edit had to change.
- **A type parameter can tie a tuple to another value** (`is_tied_parameter`): it stands at two places, or its limit names another type parameter, as in `f(pair::T, list::Vector{S}) where {S, T<:S}`. The first rule counted each place of a type parameter, also `Vector{T}`, which
  takes no tuple. So a test ran again after a new method that it could not call, and `NewServerTest` found this. The run process looks at the limit of a type parameter first, so a
  limit such as `T<:Real` needs no parts.
- **A union with the type of a tuple in a tuple** stops the run as this type alone does. The random comparison found that `S` was `Union{Int64, Tuple}` in place of `Union{Int64, Tuple{Int64, String}}`.
- **An `invoke` takes the type of a type parameter from an exact written type** (6e2c2b761). Each value that passes the test of the code has this type. For another written type only the run knows the type, and an `invoke` selects no general code yet. So the edit
  refuses it when the method needs the type, and the text names a way out: `(value::Int, 2)`. The build with the library has no `invoke`. The converted editor has 188, and the edit refuses none of them.
  `main` gave such a method a wrong type. When the result does not show the type, as with `return T <: Tuple`, the result was right there, and this correct program is refused now.
- **An `isequal` asks which `==` it can select** (a56848a28). The question that is gone also blocked a test whose `isequal` can run an own `==` with an error. The first repair read the list of the methods of `==`, and then a new method checked
  bodies again that it can not change. `QuestionTest` found this. The code now asks for the selection, whose answer changes less often.
- **Ten faults that were on `main` before,** each with a test. The repair of 344 has a commit of its own (45eb6dfd5), which also fits `main` alone:
  - **344:** a value that is a type ended the process with signal 11, when a method had a tuple type with a type parameter. `reader(Int)` for an open value `reader` did this, with the methods `(::Reader)(::Type{Int})` and `(::Reader)(::Tuple{T,T}) where {T}`. The match read the
    word of such a value as the number of a type (`find_tuple_types`). The random comparison did not find it, because it left out the tuple types.
  - **347:** `shape.size = (value, 1)` ran the general `setproperty!` in place of the one for `Tuple{Int,Int}`.
  - **348:** `Crate{Int}((value, 1))` ran the default constructor in place of the own one for a tuple type.
  - **349:** `pick(list...)` with a list of such tuples threw a `MethodError`, when the only method had a tuple type.
  - **350:** `grid::Grid = (value, 1)` with own methods of `convert` for tuple types ended the check with an internal error.
  - **361:** `find_place((value, 1), hide([(1, 1)]))` ran the wrong method for `find_place(pair::T, list::Vector{S}) where {S, T<:S}`, and `S[first]` in such a method made an array of the type `Union{Int64, Tuple{Any, Int64}}`.
  - **375:** a tuple in a place of the type `Tuple{Vararg{Int}}` of an `invoke` ended the check with an internal error.
  - **376:** `invoke(f, Tuple{Any}, (value, 2))` ran `f(x::T) where {T}` with `T = Tuple{Any,Int}`. Stock Julia gives `Tuple{Int64, Int64}`.
  - **378:** a test did not get blocked when its `isequal(a, b)` can run an own `==` with an error, for `a::Union{Int,Label}`. The test process then asked for the code of this method, and the answer was "a fault in the server".
  - **No number:** `f(::T, ::Int...) where {T}` won against `f(::T, ::Union{Int,String}...) where {T<:Real}` (40ee4a449). The rule for a method that surely loses took two type parameters with one name for the same type. The random comparison found it with the seed 57000.
  - **The common cause of 347, 348, 349 and 361:** a place selected its method in the edit with the type `Tuple{Any,Int}`, and did not see that the value can have a narrower type. A comparison of 50 places with stock Julia found them. Each place now opens the tuple with one function (`open_tuple_types`), or refuses it.

**The checks of 224027fa2,** on 2026-12-30, beside `main` at 4c5b16871:

- **Near tests:** 37 files with 4,949 checks pass. The repair of 344 alone on `main` passes `TypeSelectionTest` and `StructFunctionTest`, and without it the new test ends with signal 11.
- **Machine code:** 58,812 codes of 118 forms of programs. The compiler, with 4,335 codes, has no difference, and so has a program with an own `getindex` and `setindex!` for `Tuple{Int,Int}`. 18 codes differ, each in the traced and in the `direct` form: 13 selections of the library
  and 5 of random programs. Each of them can meet a tuple, or a type parameter that ties one.
- **The source of the compiler:** 75,702 → 75,870 lines, and 3,579,754 → 3,588,046 bytes as one text (+0.23 %).
- **The compiler compiles its own source,** with one search thread and fixed addresses. For the source of `main`, both compilers search 11 times for free memory, and the instructions go from 18,196 to 18,203 million (+0.04 %). The source of the branch needs 12 searches with both
  compilers, and 19,094 and 19,100 million instructions. So the row of the record gets about 5.0 % more, from one more search for a source that is 0.23 % longer. For the source of 2bb1785, both compilers search 2 times, and the instructions grow by 0.04 %.
- **Random comparisons:** `type-parameters` with the seeds 53002, 53003, 54000, 54002 and 55000 to 55004, and `list-arguments`, `keyword-lists`, `properties`, `programs` and `numbers` with 4 rounds each from the seed 56000, have no difference. Two more seeds do not pass:
  - **54001,** and 52003 before the last change, find only fault 324, which is on `main` too. Its smallest program has the methods `pick(value::Union{Nothing,Type{<:Item}})` and `pick(value::Type{<:Union{Item,String}})`, with `struct Label <: Item end`. `pick(Label)` has no winner in Julia,
    and Giulia runs the first method. The branch `fault-328` refuses it.
  - **55005** ends with a fault of the generator of `compare_tuple_selections`: it writes the limit `<:Union{Nothing,S}`, which the language refuses on purpose. The branch `compare-forms` repairs the generator.

**The checks of 40ee4a449,** the last code of the branch, on 2026-12-30:

- **Near tests:** 47 files with 15,174 checks pass.
- **Random comparisons:** `type-parameters` with the seeds 57000 and 58000 to 58004, and from the seed 58000 `list-arguments`, `keyword-lists`, `properties`, `programs` and `numbers` with 4 rounds each and `questions` with 1 round, have no difference.
- **Another session looked for faults** with its own 139 test files and random programs beside stock Julia: 28,504 calls that select by a tuple, 9,551 of `invoke` and 21,448 of `hasmethod` give the right result, and no program gives a wrong value. 38 of its files fail, and each of them also fails
  on `main` at 4c5b16871 or at 216c65c21. After random edits of own methods, 2,571 states are the same as in a new store. Five programs or edits ended with "the index 0 is outside". Three of them work with the repair of fault 334, which is not in this branch, and the two others have the form of this fault.
- **The converted editor,** with 188 calls of `invoke` in 611,648 lines, loads with 0 errors and 0 blocked definitions.
- **Machine code:** as at 224027fa2. 58,812 codes of 118 forms of programs, and the same 18 codes differ in each of the two forms, 13 of the library and 5 of random programs. The compiler has no difference.
- **The source of the compiler:** 75,702 → 75,884 lines, and 3,579,754 → 3,589,375 bytes as one text (+0.27 %).
- **The compiler compiles its own source,** with one search thread and fixed addresses. For the source of `main`, both compilers search 11 times, and the instructions go from 18,196 to 18,203 million (+0.04 %). The source of the branch needs 12 searches with both compilers, and 19,098 and 19,104 million
  instructions. So the row of the record gets about 5.0 % more. For the source of 2bb1785, both search 2 times, and the instructions go from 3,478.5 to 3,480.0 million (+0.04 %).

#### How step 2 of part 6.2b is built

**The owner, 2026-12-27, 20:39:** "Yes", to the question "Can "Giulia executable" build the exact type of a tuple now, both halves, on a branch of Giulia with one new seed?" The two halves are `typeof` of a tuple that only the run
knows, and a type parameter whose value is such a tuple. This is a word for a branch and for one seed, and not for a land or a push. The points below are decisions of the assistant inside this answer.

**The owner, 2026-12-27, 23:01:** "Land: yes", in the session "Giulia executable", to the report of this step at 00a4f568a. The report named what comes before the land: the branches that land first, the new seed, and the exact measures on the
joined commit.

- **The way is that of [the next section](#what-is-known-before-step-2-of-part-62b),** with [decision 283](../../documentation/design/architecture-decisions.md#283-the-run-process-gives-the-exact-type-of-a-tuple-when-the-code-asks-for-it).
- **The compiler can know a part of the type.** In `pair = (1, value)` with `value::Any`, it knows only `Tuple{Int,Any}`. `typeof(pair)` and `make_box(pair)` were errors of the edit. Both give the exact type now, such as
  `Tuple{Int64, String}` and `Box{Tuple{Int64, String}}`. The assistant reads this as a part of the answer, because it is the same question.
- **The test of the bit is a function of its own,** `y$0_types`, which LLVM copies into the code. It stands behind the code in the text, because the count of the calls takes the first function of a text as the code itself. Its call stands
  behind all memory of the code on the stack, because it has branches, and memory that comes after a branch needs a frame pointer.
- **A made type has the names of its fields,** so `fieldnames(typeof(value))` finds the names of a tuple type that only the run knows.
- **A `FieldError` for a tuple** comes only when the program of the run can not change. `giulia run` and an instance end the run as before, because they make no new type.
- **The facts of a `typeof`.** `typeof(value)` of a value that can be such a tuple asks the run process, so it breaks `exact_types`. `typeof((1, value))` puts the tuple into a box, so it breaks `makes_nothing` too.
- **`get_type_without_braces` of a tuple type** gives `Tuple` or `NamedTuple`, as `Base.typename(T).wrapper` in Julia. It was refused before.
- **`hasmethod` and `invoke` with `typeof(pair)`** stay errors of the edit when a part has an open type, because a call selects no method by the types in a tuple. Their text says this now.
- **The text of a `FieldError` for a tuple with names** starts with "type NamedTuple", as in Julia (fault 254, found by the session "Giulia adversarial" on 2026-12-27). `string` of the type starts with `@NamedTuple{`, and the text took all
  before the `{`.
- **An operator takes such a tuple too,** as in `(x, 1) => y` and `own + (x, 1)` (fault 256, found by the same session). The check of an operator refused it at the edit, because it did not make a value of the type `Any` of the tuple, as the
  check of a call with a name does. The owner said "Land: yes" before this repair.

**What still stops:**

- **A selection by the parts of a tuple,** such as `same(first::T, second::T)` with two tuples. This is [step 1 of part 6.2b](#how-step-1-of-part-62b-is-built).
- **A tuple type that no text of the program names, in `giulia run` and in an instance**
  ([decision 188](../../documentation/design/architecture-decisions.md#188-a-method-with-type-parameters-has-one-general-code-for-the-types-that-only-the-run-knows)).
- **A tuple with a `Val` whose value only the run knows** (fault 246). `make_list(hide((Val(:a), 1)))` gave `Vector{Tuple{Val, Int64}}`, which is wrong. Now the run ends with "the type of a tuple with a `Val` whose value only the run knows is not
  in the language yet". Stock Julia gives `Vector{Tuple{Val{:a}, Int64}}`. The language has no `typeof` of a `Val` at all, so **this form is open, for a later question to the owner.**

**What is checked,** on 2026-12-27 at 211f8ff4d:

- [x] `TupleTypeTest`: each form with 17 values, 120 random tuples, a loop that finds each type again, and the uses of the editor, beside stock Julia. An executable gives the same types (`ExecutableSlotsTest`).
- [x] 30 near test files pass. They found one crash of the first version: a selection asked a new union for its description before it had one.
- [x] Two rounds each of the random comparisons `prints`, `type-parameters`, `list-arguments`, `keyword-lists`, `executables`, `memory`, `properties` and `questions`: no difference.
- [x] `CloneTest` with a seed of its own commit needs 460 G instructions, and 459 G before this step. With the old seed both need about 550 G, which is over the limit of 490 G, because the second round compiles again what the new
  compiler writes in another way.
- [x] The exact measures. They ran one time on the joined commit of the land, after its new seed (records in f66d72e43). The coordinator decided this on 2026-12-27.
- [x] The new seed, with that of the other branches of the same land (54ca702b8 and 5c7a4ce0f).

#### What is known before step 2 of part 6.2b

Written on 2026-12-27 on `main` 1d0a18d77, after a trial of the whole editor as an executable, before the build of step 2. The rules are those of [part 6.2b](#the-design-of-part-62). How the run finds the type is a proposal of the assistant.

**The smallest programs,** with `hide(value::Any)::Any`, which gives its value back:

| Call | Stock Julia | Giulia |
|---|---|---|
| `typeof(hide((1, 2)))` | `Tuple{Int64, Int64}` | the run ends, `TUPLE_TYPE_LIMIT` of `compiler/LlvmTuple.gl` |
| `make_box(hide((1, 2)))` with `make_box(value::T) where {T} = Box{T}(value)` | `Box{Tuple{Int64, Int64}}` | the run ends, `read_form` of `runtime/MadeType.h` |
| `make_list(hide((left = 1,)))` with `make_list(value::T) where {T} = [value]` | `Vector{@NamedTuple{left::Int64}}` | the run ends, `find_names_part` of `runtime/MadeType.h` |
| `make_list(hide((Val(:a), 1)))` | `Vector{Tuple{Val{:a}, Int64}}` | `Vector{Tuple{Val, Int64}}`, a wrong result (fault 246) |

**Where the editor needs it,** found by the session of the trial: `group => rectangle` makes a `Pair{A,B}` with a tuple with names, `(x = 0.0, y = 0.0, w = 1.0, h = 1.0)`, at each click that no inner part takes. `collect(bounds)` of the library asks
`typeof(item)`, where an item is a tuple of two numbers or `nothing`. Nobody checked if the editor comes to another stop behind these two.

**The way:**

- **`typeof` calls `find_value_type`** in the branch where the run stops today. `[value]` uses this function already. For 24 kinds of tuples, `[value]` gives the type of stock Julia, except for the third and the fourth row of the table and for the name
  of a closure.
- **A general code that uses `T` as a type tests one bit of its list of types at its start.** The selection sets the bit when `T` stands for a tuple in the place of an open type. The code then gives the values of its arguments to the run process, which makes the type
  and a list with it. So a closure, a method with keywords and `new{T}` need no change, because they read this list. A code that does not use `T` as a type has no test and makes no type.
- **A use of `T` compares the address of the list.** The run process compares its 8 types today, and equal lists have one address already.
- **The type of a tuple with names** takes the names from the value. Today it takes them from a type of the program with the same names.

**What it costs:**

| | Instructions or bytes |
|---|---|
| a call of a method without type parameters, or of one that does not use `T` as a type, and `typeof` of another value | nothing |
| a call of a general code that uses `T` as a type | 2 instructions more at the start |
| each use of `T` there | 22 in place of 138 instructions, in a small C program with both forms of the comparison. `Box{T}(value)` needs about 390 today. |
| the type of a tuple | at most about 1,350 instructions for 2 parts and 4,350 for 8 parts, measured with `[value]`, which also does other work |
| a new type | it stays until the process ends, as in Julia: about 2.4 kB for a tuple type with 15 parts together with the type of its list |

A run can make 65,536 types. Then it ends, and no `catch` takes this end. The size of the step is an estimate: about 100 lines in `compiler/`, 130 in `runtime/`, 200 for tests and documents, and one new seed.

**What stays a stop:** a selection by the parts of a tuple, such as `same(first::T, second::T)` with two tuples, which is step 1; and in `giulia run` and in an instance a tuple type that no text of the program names
([decision 188](../../documentation/design/architecture-decisions.md#188-a-method-with-type-parameters-has-one-general-code-for-the-types-that-only-the-run-knows)).

**Rejected:**

- **The type in the list of each selection.** The selection knows only the number of `Tuple`, and one list for each tuple type would break decision 11 for a call that only passes the tuple.
- **A second small code for each method, which only a call with a tuple enters.** It needs no test in the other calls. But each general code gets one more function, and the test costs 2 instructions beside the 190 of the selection.
- **The number of the exact type in front of each tuple.** Each tuple that goes to an open place would pay for the search, also when nobody asks for its type ([decision 151](../../documentation/design/architecture-decisions.md#151-a-tuple-in-the-place-of-an-open-type-carries-the-types-of-its-parts)).

#### The design of part 6.4

**The owner, 2026-12-25:** "yes, build both forms on a local branch", to the question about `map` over a tuple with names, and `haskey(cells, name)` with `cells[name]`. The land needs its own answer. Two functions of the thin chain of the
JSON editor need these forms: `make_output_path_cells` and `_with_path_cells`. The points below are decisions of the assistant inside this answer.

- **`map(f, size)` is a method of the language,** in a made slot such as `language map(Closure {1, f(Int)}, @NamedTuple{a::Int})`. Its body is `return (; a = f(size.a))`, so the types of the parts, the exceptions and the facts come from
  this text. The library can not have this method, because no text of the language makes a tuple with the names of another one.
- **`map` gets no fixed name of the language.** The library has `map` for a tuple without names, as a function of its own. The compiler finds the function by its shown name, as it finds `Pair`, and only for a call with a tuple whose names it
  knows. A fixed name would change the numbers of all names behind it, and the way in which the library stores its methods.
- **A method of the program goes first.** The rule starts only when no method can take the call, as in Julia, where the method of the program is more exact than the one of `Base`.
- **When only the run knows the names, the run ends** and no `catch` takes this end. The block of the methods of a call has a bit for a call of `map` that can get such a tuple, and the run process reads this bit when no method fits. A
  server has the long number of the function in the block, so the run process can not find the name there. The compiler asks for the name of now only for a call with two values, whose second one can be a tuple with names. The
  code of a call with a list, whose block does not have the count, asks for the name itself. So another name of a function compiles only the code of a function that is, or was, `map`. The names of a call that no method takes go into the record of a test when the second value is such a tuple. So the test runs
  again after another name.
- **With a closure, the method has a written result type:** the names, and `Any` for each part. The types of the variables of a closure come from the check of the whole method around it. So `map(x -> x + 1, size)` without a written
  type waits for the method that calls it, and each such call was an error of the edit. A struct that can be called and a function with a name do not have this circle, so they keep the exact types of the parts.
- **An error in the made method is an error of the call of `map`.** A method with a written result type hides the error of its body from its callers. So `find_language_errors` looks behind each such call, as it does for `print` and `string`.
- **An argument without a type stays a limit:** `function f(size) map(x -> x, size) end` ends the run, because the function has a closure and so only a general code. The two functions of the editor do not need it: their tuple comes
  from the result of a function.
- **`size[name]` becomes `getfield(size, name)` in the tree,** which is the definition of Julia. With a symbol in the text it becomes `size.width`, with the exact type of the part.
- **`haskey(size, key)` is a method of the library** with the text of Julia, `isdefined(size, key)`. It has two methods, one for a `Symbol` and one for an `Int`, because `isdefined` needs an exact type for the name. So `isdefined` with a symbol answers for a tuple with names in the place of an open type. `hasproperty`, `propertynames` and `value.name` of such a
  value belong to section 20 of [a-field-is-found-by-its-name.md](a-field-is-found-by-its-name.md).

- [x] **6.4, step 1:** the three forms with their tests beside stock Julia, the programs in an executable, and the documents. 20 near test files pass.
- [x] **Four faults of these parts that only a server shows** (found by the adversarial session on 2026-12-25). The tests of the compiler take a program from a text without a store, so they did not reach this code.
  `ListCallServerTest` has a test for each one, in both servers.
  - **Fault 135:** the call of a value with a list has no name, and the code that lists the uses of a definition asked for the braces of this name.
  - **Fault 136:** the slot `spread draw(Tuple{String}; size::Int)` has keywords, so the server took it as the code of one method. It belongs to no method.
  - **Fault 137:** `no_such(items...)` had no error when only the run knows the count. The checker now asks for a method of the function before it makes the code of the call.
  - **Fault 138:** `map(f, size)` of a tuple with names that only the run knows threw a `MethodError` in a server, and ended the run in an executable. The run process looked for the name `map` in the block, which has the long number of the
    function in a server. Now a bit of the block says it, and `map(items...)` has the same rule in its code. A kept result of a test goes away when the function gets another name.
  - The merge showed two more points: `for item in zip(lists...)` had no error, and the test of the stops did not have each form with a list. `FaultsTest` has another seed, because the old one found no fault in the reader of now.
  - The `MethodError` of a call with a list now has the values in `args`, and a small merge with `--with-used` brings only the methods that a call with a list can select.
- [x] **Two faults that the converter of the JSON editor found on 2026-12-25,** repaired before the seed.
  - **Fault 141:** `set` ended with "a fault in the server: the index 1 is outside". An exact code with more than 5 types inside each other has no tree, so the answer about it is empty. A call of it has a message, and the
    function then does not name the code. Behind a call of a function with an error there is no message, and the function names the code all the same. Each walk from a function to those that it calls then read the empty text.
    Three walks did so: the callers of a method of a struct, the definitions that `merge --only` needs, and `collect`. Now `read_function_answer` and `read_reached_slots` give an answer without calls for an empty text, so no
    walk needs a check of its own. The fault is older than the calls with a list. `OperationServerTest` has the three ways, and each one shows the fault without the repair.
  - **Fault 143:** no call reached a constructor with types in braces that takes each number of values, such as `function Box{Int,String}(items...)`. The name of a function was the text before the first `(`, so the made method
    `rest Box{Int,String}(Vararg{Any,1})` had a name with `rest` in it, and its type in braces fitted no call. The same held for a method of default values. Now a made method has the name of its method. `ListConstructorTest`
    compares these calls with stock Julia.
  - **Fault 149:** `Crate{T}(items...)` in a method with the type parameter `T` gave a wrong error. The places that find and replace the type of a call knew only the call without a list, so the name `T` stayed in each exact code. Now one
    function, `is_named_call`, says for both forms of a call that the name can be a type.
  - **Fault 150:** `Crate{String}(items...)` called the constructor `Crate{Int}(items...)`, which gave a value of a wrong type. The search of the methods for a count took the constructors of all types in braces. Now `list_named_methods`
    gives each search only the constructors of the called type.
  - **A call `C(items...)` with `::Type{C}` ended the run process with a signal,** because the compiler asked whether `C` is a type before it knew the type of the value. Now it asks for the type first.
  - **Faults 151 and 152:** the server gave "the machine code of draw(String; size::Int): the machine code has no function" for `draw([1, 2]...; size = 7)`, where another method of `draw` has no keyword `size`, and a similar
    fault for a constructor `Crate{T}(items...; more::T = 1)`. Each such call has a way that throws a `MethodError`, and the block of this error listed the methods that fit the call. The compiler made no code for these
    methods, because no run selects from this block. Two places made the list with different rules. Now `list_block_methods` is the one list of the methods of a block. The block of a call that only throws is
    `methods refused f(T)`, and its list is empty. The alternative, a result type for each listed method, was rejected: it compiles code that no run can reach.
  - **Fault 154:** the list `callers` of a changed method was different in the two servers, in three cases. The search reads the program after the edit, but a caller before the edit needs the trees from before it.
    - An edit removed a method of default values, and a caller `f(items...; size = 7)` stayed, where this method does not have the keyword. The server in Giulia gave no caller. The code of the slot `default f(; size::Int)` only
      throws, so it does not call the method. Now the search also takes the made slots from the answers before the edit.
    - An edit changed the keywords of a method. The server in Giulia gave the method as its own caller, because its slot had the code before the body before the edit, and has the code of the body after it.
    - A new method `f(x, y = 3; size = 4)` stood beside `f(text = "a")`. The server in Giulia gave `f(String)` as a caller, from a slot `default f(; size::Int)` that no function calls any more. Now both servers have one rule:
      the last call in the code of default values selects a method, and the text of no definition has this call. So the callers of the slot are the callers of the selected method.
  - **Five limits stay, each one with its message.**
    1. The language does not know that Julia prefers `Frame{Int,String}(items...)` to the constructor that the struct `Frame{A,B}` makes for two values.
    2. A constructor with a type parameter takes no list whose count only the run knows, as each other method with one.
    3. `hasmethod(Box{Int}, Tuple{Int})` is refused by the reader, because `hasmethod` takes only the name of a function.
    4. `Crate{T}(items...)` and `C(items...)` end the run in a code whose types only the run knows. The JSON editor has no such call for a type of its own.
    5. `T(items...)` with a type of the language, such as `Int`, takes no list whose count only the run knows.
- [x] **The check of a declaration in stock Julia did not know an argument `lists::Vector{Int}...`.** `declares`, `requires` and the check of the kept objects in the comparison `language` need the name and the type of each argument. Now
  `ConditionChecks.jl` gives them, and `ListArgumentTest` breaks a declaration of such a method in the language and in stock Julia.
- [x] **The comparisons `compiler`, `language`, `library`, `printer` and `reader` stopped at their start on GitHub,** because each one loads a part of the helpers, and the new forms of a call with a list were not in this part.
- [x] **`SelfCompileTest` went over its limit of 4,500 MB.** Its first test kept the program of the whole language, about 300 MB, during the second one. Now it frees this program.
- [x] **6.4, step 2:** the near test files, the seed and the measures. The seed has 5,241 functions in 5,097,499 bytes. The exact run at 796bf6853 has 29 rows outside of their step. Two are better, and 27 are worse. Ten of these
  are 2 to 5 % worse, because the source of the compiler is 3.5 % longer with 105 functions more. The largest one is the first build of the compiler, with 4.7 %. Each executable has one page of 4,096 bytes more, 1.3 %. For the
  same old source, the compiler needs 0.4 % more instructions. The owner chose on 2026-12-25 that this entry can land with rows up to 5 % worse.
  A server saved the library with the two methods `haskey`, so `giulia load` takes the commit. The merge with the branch `own-lists-ranges` got a new save, because both branches gave new numbers. This branch also brought the function `map`
  of the library for a tuple without names, so the tests of `map` use it in place of a definition of their own.

### Part 7: the proof of the step

3,000 random programs with all values of this step give the result of stock Julia, with equal bits for floats. The decisions of the parts go into
`architecture-decisions.md`, and the language document and the anatomy get the new values.

## 14. The design of step 3

These points are proposals of the assistant, written on 2026-12-20 before the code. The owner chose on 2026-12-20 to start step 3 before step 2
ends, without the two rows that need tuples: `f(items...)` and `draw(text; options...)`. They come after part 6 of step 2.

**The model is the default constructor.** Its slot `new Row(String, Int)` has no definition, and `ASK_TREE` makes its tree from the struct.
The small codes of this step are such made slots. The checker and the writer of LLVM then treat them as each other function.

**The text.** Julia reads all these forms, and the printer writes the first form of each:

| Form | Example |
|---|---|
| a default value | `function f(a::Int, b::Int = 2)` |
| a keyword with a default value | `function draw(text::String; color::Int = 0, size::Int = 12)` |
| a keyword without a default value | `function draw(text::String; size::Int)`. A call must give it. |
| a call with keywords | `draw("b"; size = 14)`, also `draw("b", size = 14)` and `draw("b"; size)` |

**The slots.** A method keeps its slot from the types of all its positional arguments, such as `draw(String)`. The store and the definition
do not change.

| Slot | What its code does |
|---|---|
| `f(Int, Int)`, the slot of `f(a::Int, b::Int = 2)` | the body, as today |
| `default f(Int)` | a made method: it computes `b = 2` and calls `f(a, b)`. `list_methods` adds it, as it adds a default constructor, so the selection and `hasmethod` see it. A person sees it as `f(Int)`. |
| `draw(String)`, the slot of the definition with keywords | the small code for a call without keywords: it computes each default value and calls the body |
| `draw(String; color::Int, size::Int)` | the body: the positional arguments, then the keywords in the order of their names |
| `draw(String; size::Int)` | the small code for a call that gives `size`: it computes `color` and calls the body |

- **A call with keywords** first finds its method by the positional values, as a call without them. Then it calls the slot of that method
  with the names of the keywords that it gives, in the order of the names, and with the types that the method declares. So the order of
  the keywords in a call changes nothing, and the keywords do not select the method, as in Julia.
- **The caller checks the keywords**, and an error has its place at the call: a keyword that the method does not have, a value of another
  type, and a keyword without a default value that the call does not give.
- **A small code computes the default values in the order of the definition,** so a default value can use each argument before it.
- **A small code is never copied into its caller.** A copy makes the caller compile again when a default value changes.
- **The definition is checked as the body.** So an error in the body or in a default value has its place in the definition, as today. The
  small codes have no errors of their own.

So a new default value changes only the small codes that compute it, and a new keyword changes the body and the small codes. A caller reads
only the result type of the slot that it calls, so it compiles again only when that type changes.

**Limits of this step.** A call with keywords or with fewer positional values, whose method only the run can select, is an error. For keywords,
step 3 of [an operation is a call of a function](an-operation-is-a-call-of-a-function.md#7-a-call-with-keywords) removes this limit. A method
with keywords or default values is no test, also when it has no positional argument. A method with keywords has no conditions yet.

**The parts.** Each one ends with its tests green, the documents up to date, and one commit.

- [x] **Part 1:** the text. The parser, the reader and the printer take the forms above, and `JuliaReader.jl` compares them with Julia. The
  checker rejects them with the message that part 2 and part 3 remove. Done on 2026-12-20:
  - **The tree.** A keyword is the new node `NODE_KEYWORD`. In a call, its name is the name of the keyword, and its child is the value. In a
    definition, its name is 0, and its child is the typed name, with the default value as a second child or without one. A positional
    argument with a default value is a typed name with the default value as its second child. `get_argument` gives the typed name of both.
  - **The parser** takes the first `;` of a call or of a definition, and makes a keyword of each argument after it. A second `;`, and a `;`
    with no keyword after it, are not in the language. Julia reads `f(a;)` as `f(a)`, but the printer can give only one text for a tree, so
    the language takes one form.
  - **The reader** makes a keyword of each `name = value` in a call, and gives `; size` the value of the variable `size`. It checks the order
    of the arguments, the default values with the names of the arguments before them, the names of the keywords of a call, and a keyword of
    a function of the language. A call with such an error gives one message and no message about its other parts.
  - **The printer** writes each keyword after the `;`, so `f(a, b = 1)` prints as `f(a; b = 1)`, and `f(a; b = b)` prints as `f(a; b)`.
  - **`JuliaReader.jl`** describes a keyword as `(kw name value)`. It rejects what Julia rejects later than its parser: a keyword without a
    name, such as `; ::Int`, and an argument without a default value after one with a default value.
  - **The tests.** All 39 files pass on the `main` of 2026-12-20 (d8cb361), with 70,518 checks. `LanguageText.jl` has 21 new pieces with
    `;`, `=` and keywords. The comparison `reader` found 7 differences in 100 rounds, none with a keyword: they are the gaps of part 2 of
    step 2, a text right after a field, and `..`, `%` and `~` as the name of a field. A first round found `; ::LlvmWriter`, which Julia
    reads and then rejects, and `JuliaReader.jl` now rejects it too. The comparison `printer` gave no difference in 20 rounds.
  - **SeedTest** needed 61 s before the rebase onto d8cb361, which splits the tests of a clone into three files. A measure of each step
    gave the same 47 s for the first test set on `main` and on the branch, so part 1 adds no time to the start of a clone.
- [x] **Part 2:** default values of positional arguments, with the made methods `default f(…)`. Done on 2026-12-20:
  - **The methods of a call.** `list_call_methods(program, name, count)` gives the methods that a call with `count` values can call: the
    methods with as many arguments, the made slot `default f(…)` of each method with more arguments whose other arguments all have a default
    value, and the default constructor. It reads the trees only of the methods with more arguments, so an edit of another method changes no
    selection. `compute_selection` and `find_possible_methods` use it. `list_methods` stays for the other questions: whether a function has a
    method, and the methods that an error names.
  - **The made tree.** `make_default_tree` finds the method in `ASK_METHODS`: the first one with more arguments whose first types are those of
    the slot. Its tree has the first arguments, an assignment of each default value in the order of the definition, and the call with all
    values: `return f(a, b)`, or `f(a, b)` alone when the method gives no value. An argument without a name gets the name `argument 1`, with
    its place, which no text can have.
  - **The checks.** The checker of the definition checks each default value with the arguments before it, and its type must fit the type of
    its argument. A made method can not have the types of another method of the function, because Julia keeps only the later one of the two:
    the message is ``the default value makes a second method f(Int)``. A made method with no argument is no test.
  - **Two kinds of made slots.** `is_made_slot` says that a slot has no definition, and now includes `default f(…)`. The new `has_made_code`
    says that the compiler makes the code from the slot itself, without a checked tree: a C function, a type, a slot of the selection and the
    default constructor. The code for a traced run and the called slots of an explanation use it, so a method of default values has the code
    and the calls of each other function there.
  - **A change of the design.** A call with values of open types and fewer values works: the run selects the made method as each other
    method, with the entries `open default f(…)` and `boxed default f(…)`. So the limit of this step holds only for keywords.
  - **The tests.** All 39 files pass, with 70,514 checks. `CheckerTest` has the test "a default value gives a method of default values".
    `LanguageProgram.gl` has `run_default_values`, which gives the result of stock Julia with and without copies, also for a call with a value
    of an open type. The comparisons `language` 100, `questions` 20 and `memory` 10 gave no difference. `servers` 10 found 2 differences,
    with the seeds 1003 and 1009, and `main` d8cb361 has the same two: an error about a `provides` that only the server in Julia gives.
- [x] **Part 3:** keywords: the body, the small codes and the checks of the caller. Done on 2026-12-20.
  - **Open question to the owner, 2026-12-20:** how a caller gets a keyword error at its call. The two sentences "a caller reads only the
    result type of the slot that it calls" and "the caller checks the keywords" above can not both hold, because the caller then does not
    know the keywords of the method. The proposal of the assistant: the slot of a call is named by the types of its values, also for the
    keywords, as `draw(String; size::Int)` (decision 19). The result type of this slot is a type, or the text of the error for the call, such
    as "draw(String) has no keyword weight". The four readers of `ASK_RESULT_TYPE` handle this text. Other ways: a new question with the
    keywords of a method, which each call must read, or a stop of the run, as in Julia.
  - **The answer of the owner, 2026-12-20:** "yes, the error in the result type of the slot".
  - **The design of part 3.** These points are proposals of the assistant, written on 2026-12-20 after a read of the code and before the code:
    - **The slot of a call** with keywords is `draw(String; size::Int)`: the types of the values before the `;`, then each keyword with the
      type of its value, in the order of the call. A change of the design above: not in the order of the names. A small code calls the body
      with a call of the same form, and with the order of the names, the small code of all keywords in another order than the definition
      would call itself. Two calls that give the same keywords in two orders now have two small codes.
    - **The three kinds of slots of a method with keywords.** The definition stays in `draw(String)`, and `ASK_TREE` and `ASK_FUNCTION` of
      this slot are those of the whole definition, so its errors stay where the server and the tests read them. The code of `draw(String)` is
      the small code for a call without keywords. The body is the slot with all keywords in the order of the definition and with their
      declared types, `draw(String; color::Int, size::Int)`: its tree is that of the definition, and its `ASK_FUNCTION` is the answer of
      `draw(String)`, so the body is checked once. Each other slot with the declared types of some keywords is a small code.
    - **The result type of a slot with keywords** is the result type of the body, or `error: ` and the message, or `NO_FUNCTION` when the
      call gives a value of another type that fits. Then the caller selects as for a call without keywords: `ASK_SELECTION` gives the slot
      with the declared types, and the code makes a box where a keyword has an open type, as each other call does. So a caller reads two
      answers, the result type of its slot and the selection, and none of them changes after an edit that keeps the result type and the
      declared types.
    - **The messages at the call:** "draw(String) has no keyword weight", "the keyword size of draw(String) needs Int, the call gives
      Float64", and "draw(String) needs the keyword size". The last one is also the result type of `draw(String)` itself, so a call without
      keywords gets it too.
    - **A small code** has the arguments before the `;` and the keywords that the call gives as arguments, computes each other default value in
      the order of the definition, and calls the body. No slot of a small code or of a body is copied into a caller.
    - **Default values and keywords in one method,** such as `f(a, b = 1; k = 2)`: the slot `default f(Int; k::Int)` gives the keywords of the
      call to `f(a, b; k = k)`, as in Julia, so the small code of `f(Int, Int)` computes the default values of the other keywords.
    - **The limits of part 3:** a call with keywords takes values of exact types before the `;`, and a method with keywords has no conditions.
      Each one is an error with a message. A method with keywords is no test, also when it has no argument before the `;`.
  - **What the build found.** Built in the new file `Keyword.gl` of the compiler, with changes in `Reader.gl`, `Selection.gl`, `Checker.gl`,
    `Question.gl`, `CodeText.gl` and `Summary.gl`, in `Explanation.gl` and `TestRun.gl` of the server, and in `Definition.jl`, `Reader.jl`
    and `Questions.jl` of the package.
    - **A change of the design: the answer of the definition.** The first build gave the body the answer of the definition. Then `ASK_CODE`
      read the tree of each slot, to find the definition of a method with keywords and to check its small code. The test "a long chain of
      calls" of `CheckerTest`, with 10,000 functions, then went over its limit of 3000 MB. `ASK_CODE` had 80,006 reads against 60,004 on
      main, and the region of the program had 1373 MB against 1267 MB, because the compiler frees no parsed tree during a check. Now
      `ASK_FUNCTION` of the definition `draw(String)` asks the answer of the body, which is checked in its own slot and finds the errors of
      the definition. When the body is valid, the answer of the definition has the code of the small code for a call without keywords, and
      the warnings and the uses of fields of the body, whose nodes are those of the definition. `ASK_CODE` reads only `ASK_FUNCTION`, as
      before. The region now has 1295 MB, and `ASK_CODE` has 60,004 reads.
    - **The result type of a slot with keywords** comes from the answer of the body. From the answer of the definition, the small code of a
      method without a written result type waited for itself, and the check gave "shift_value(Int) calls itself and has no written result
      type".
    - **The errors of a check name the definition,** such as "down(Int) calls itself and has no written result type", and not the slot of
      the body. In a circle the body has no answer yet, so the definition is checked in its own slot to give the error of the circle.
    - **A keyword without a default value.** The small code of `frame_text(String)` calls `error("frame_text needs the keyword right")`,
      because each definition must have a code. The first probe gave "there is no function" in the run. The checker gives the error at each
      call that reaches this code.
    - **A test.** The small code of `test_size(; size::Int = 1)` has no argument, and it gets no rule of a test.
    - **The tests.** All 39 files pass, with 70,524 checks. `CheckerTest` has the test "a call with keywords calls the slot of the keywords
      that it gives". `run_keywords` of `LanguageProgram.gl` gives `[5 7 2 6 6 3 13 5 1 10 16 1 20] / 0,6,3,4,<t>,[t],*t,7t,-t`, the result
      of stock Julia, with copies and without them, and `run_default_values` too. The comparisons `language` 100, `questions` 20, `memory`
      10, `reader` 4 and `printer` 4 gave no difference.
- [x] **Part 4:** the proof. A test of the server shows each row of the table of section 6: what compiles after each edit. The random programs
  get default values and keywords, and the comparisons `language`, `printer` and `reader` run. Decision 57 becomes "built". Done on
  2026-12-20:
  - **The test of the server** "an edit of a keyword compiles the body and the small codes, and no caller" of `LanguageServerTest` shows the
    four rows. Another default value of `color` compiles `draw(String)` and `draw(String; size::Int)`, the two small codes that fill it in.
    A new keyword compiles the new body and the three small codes. A change of the body compiles the body. A keyword less compiles the new
    body and the small codes that remain, and the caller that gives the keyword gets "draw(String) has no keyword color". No edit compiles
    a caller.
  - **The random programs** of `RandomLanguageProgram.jl` give a quarter of the functions default values of their last arguments, and a
    quarter of them one to three keywords, of which 30 % have no default value. A default value uses the arguments and the keywords before
    it. A call gives some of the values with a default value, and the keywords in a random order, after a `;` or after a `,`. A run gives
    its keywords in the short form `; k1`. A function whose methods have the types of another function gets another name.
  - **The tests.** All 39 files pass, with 70,528 checks. The comparisons `language` 100, `memory` 10, `printer` 4, `reader` 4 and
    `executables` 2 gave no difference. The reader pieces had default values and keywords since part 1.
  - Decision 57 says "Built" since part 3, and now names these tests.
- [x] **A fault after the land: a made slot ended the walk to an error.** The session of the branch `proof-of-the-tools` found it on
  2026-12-20 with `InstanceComparisonTest`, after an edit that gave a default value of a keyword a call that does not exist. Fixed on
  2026-12-20 on the branch `made-slot-obstacle`.
  - **The fault.** A function that calls a slot with keywords, the body, or `default f(Int)` named that slot as its obstacle when the slot
    had no result type. Both servers walk from a function to the definition with the error, and the walk ended at the made slot: the server
    in Julia with "TypeError: in typeassert, expected String, got a value of type Nothing" in `find_error_slot`, the server in the language
    with "the index 0 is outside". The positional default values of part 2 had the fault too.
  - **Three more faults of the same cause.** With a written result type, a caller has a type, so it looked as if it could run, but the slot
    that it calls had no code: the server in the language stopped at the build with "the machine code has no function". The server in Julia
    asked `is_test` of a made slot among the obstacles, and a made slot has no definition. The server in the language showed the errors of
    a made slot, which has no text.
  - **The model.** A slot with keywords or a method of default values has no error of its own. When it is not valid, it is blocked by the
    definition of its method, which `find_made_method` gives. The check of the definition covers each default value and the body, so the
    definition is not valid then. The compiler names the definition as the obstacle, as the field `obstacle` says: "the first definition".
    The made check of the server in Julia is blocked by it. The server in the language goes to it in `find_error_slot`, and shows no error of
    a made slot. Before it writes a check, it answers the function of each such slot whose result type a function asked
    (`answer_made_slots!`), as the server in Julia does in `add_made_checks!`, so its walk sees the slots that a caller with a written
    result type calls. Both servers count only definitions as blocked functions.
  - **Only in a check whose answer stays.** While a function waits for an answer, the compiler checks it again later, so `set_obstacle!`
    keeps the slot then, as `find_select_obstacle` does. With the mapping in each check, the peak of `CheckerTest` alone was 3,424 to
    3,436 MB against 3,387 to 3,395 MB of main; now it is 3,408 to 3,417 MB. The long chain of calls alone is the same in both.
  - **The tests.** `CheckedProgramTest` has the test "a slot with keywords or of default values that is not valid is blocked by the
    definition of its method" with eight programs, and `NewServerTest` the test "a test that calls a slot with keywords or of default values
    is blocked by the definition of its method". The two servers give the same answer for the eight programs and for the edit of the fault.
    All 39 files pass, with 70,641 checks. `WorkersTest` once failed with "opening file /proc/…/oom_score_adj: Permission denied", the
    known race of `Workers.jl`, and passed three times alone. With a cap of 24 GB for 8 processes, `CheckerTest` once went over its limit
    of 3,000 MB; alone it passes with this cap in the branch and in main. The comparisons `proof` 10, `language` 100, `questions` 20,
    `memory` 10, `printer` 4, `reader` 4 and `executables` 2 gave no difference. `servers` 20 differs in the seeds 1003, 1009, 1015 and
    1016, and `store` 10 in 1003 and 1009, with the same texts in main 2b3d62c: faults of main, not of this branch.

### The two rows that need tuples

Written on 2026-12-22, before the code. These points are proposals of the assistant, which the owner approved on the same day.

**A method with a variable number of arguments,** as `function count_cells(title::String, cells::Cell...)`, gets the values after `title` as one tuple of the type `Tuple{Vararg{Cell}}`. So it has one code for all
calls. With `cells::T...` and `where {T}`, it also has an exact code for each `T` that the text names.

**A call with a list,** as `count_cells(title, row...)`:

| The compiler knows | What the call is |
|---|---|
| the number of the parts, because `row` is a tuple with a known count | the call `count_cells(title, row[1], row[2])` |
| not the number, as for an array or a `Tuple` | a call that selects its method when the program runs. The run process counts the values, and looks at the type of each one. |

- **Such a call never fills the table of selections with lists of types.** When only one method can take this number of values, the run process compares each value with the types of this method, and writes no row. When there are more
  methods, a row holds the types only for the places where these methods differ. This is decision 11 for the table: 10,000 lists with different types leave nothing behind.
- **The record of a test** gets one row for the function, with the list of its methods. So a new method of `count_cells` runs each test again that made such a call. This is more than necessary, but
  it is simple, and no test keeps a wrong result.
- **A list in an array or in a tuple,** as `[header, rows...]` and `(steps..., step)`, uses the same loop over the values, and selects nothing.
- **More than one list in a call** is one list of all values, as in Julia.

**Keywords from a value,** as `draw(text; options...)`:

- **With a named tuple whose names the compiler knows,** it is the call with these keywords. A keyword that stands behind it wins, as `size` in `draw(text; options..., size = 3)`.
- **With other names,** the call gives the list of the names and the values to a small general code of the method. It finds each name in the list, computes the default value for each other one, and calls the body. A
  name that the method does not have throws the `MethodError` of Julia.
- **`function draw(text; options...)`** gets the keywords without an own name as one named tuple. In Julia, `typeof(options)` is `Base.Pairs`, and here it is a named tuple. This is a limit.

- [x] **Part 5:** a variable number of arguments, and a call with a list. *Done when* each rule has a test that compares with stock Julia, and 10,000 calls with lists of different types leave the memory of the process
  as it was after 100 calls. *Needs* part 6.2a of step 2. On 2026-12-25 the owner said "Yes to both" to the proposal to do parts 5 and 6 before part 6.2b ([how part 5 is built](#how-part-5-is-built)).
- [x] **Part 6:** keywords from a value ([how part 6 is built](#how-part-6-is-built)). *Done when* each rule has a test that compares with stock Julia, and a new keyword compiles no caller. *Needs* part 6.3 of step 2, and step 3 of
  [the operations](an-operation-is-a-call-of-a-function.md#7-a-call-with-keywords).

#### How part 5 is built

Written on 2026-12-25, before the code. These points are proposals of the assistant, inside the approved design above. The decision has the number 233.

**What the editor needs.** The parser of Julia finds 92 definitions with `x...` in the source of the editor, 23 of them with keywords and none of them a closure, and 541 calls with a list without those of `=>` and `Expr`, which stand in macros. Nearly all of these
calls go to a method or to a constructor of the program. Fewer than 30 go to a function of the language or to a value.

- **The text.** `cells::Cell...` is the argument `cells` with the type `Vararg{Cell}`, as Julia lowers it, and `cells...` has the type `Vararg{Any}`. The printer writes the form with `...`. A call with a list is a node of its own,
  so no rule for a call with values sees a list.
- **The slot of the method** is `count_cells(String, Vararg{Cell})`, and its code is the body. The body gets the values as one tuple of the type `Tuple{Vararg{Cell}}`.
- **A call with a known number of values** goes to a made slot, as a call that leaves out a default value does. `rest count_cells(String, Vararg{Cell,2})` takes a `String` and two cells, makes the tuple and calls the body by its slot. So
  the selection, `hasmethod`, the entries for values of open types and the keywords take it as they take each other method. The slot names its method and the number of values, in the notation of Julia. The first draft had the name
  `rest count_cells(String, Cell, Cell)`, and this one name would stand for `count_cells(String, Cell...)` and for `count_cells(String, Cell, Cell...)`.
- **The order of two methods** compares their whole signatures, and not only the places that this call has, because Julia does so. A method covers another one when it does so for each number of values, and the comparison needs only
  the numbers until two values stand at the part that repeats. So the exact comparison of two methods with a fixed number of arguments does all the work. When none covers the other one, Julia can still prefer one, as `f(::Box...)`
  before `f(::Any)`. The compiler has the rule of Julia for this (`tuple_morespecific`) where no union and no type parameter decides. Without a winner, the call ends with the message for two methods, and not with a wrong method.
- **A call with a list whose number of parts the compiler knows** is the call with these parts. It goes to a made slot such as `spread count_cells(Tuple{String,Cell,Cell}; width::Int)`. The tree of this slot gets the tuple of all values, and has
  the call with each part. So the call follows each rule of a call with values, and an error in the tree is an error of the call. For a function of the language, the compiler reads the tree from a text, so the reader counts the values.
- **A call with a list whose number of parts only the run knows** goes to the same kind of slot, `spread count_cells(Tuple{String,Vararg{Cell}})`. Its tree tests the number: for each number up to the largest number of fixed arguments of a method, it
  has the call with these parts, which selects its method as each other call with open values does. For a larger number, only a method with a part that repeats can fit. The tree tests the tuple with `isa`, in the order of these methods, and calls the body with the
  rest of the tuple. The first draft had a block and a selection of its own in the run process. This form needs no new selection there, and the trees show each rule.
- **A list without a winner** ends the run, and it is no error of the call. `draw(items::Shape...)` and `draw(items::String...)` share only the empty list, so Julia takes `draw(list...)` for each other list. The tree therefore
  tests the other methods that can share a list with the method that it is about to call. When the list fits one of them too and none of the two wins, the run ends with a message that names both. No `catch` takes this end, because
  Julia can have a winner by a rule that the language does not have.
- **The rows.** The calls with a small number of values write the rows of an open call with this number. A larger number writes no row, because `isa` keeps nothing. So lists of many lengths leave no memory.
- **The record of a test** needs no new row. The tree has the methods of the function, so a new method changes the code of the slot, and the test runs again.

**Refused with a message:** a closure with a variable number of arguments, a list whose number only the run knows for a call of a value, of a function of the language other than `iterate`, and of a function that has a method with a type parameter or with an argument such as `::Type{Int}`, `new(items...)`, `cells::Cell... = ()`, `Vararg{Cell,3}`, and `f(a::T, b::T, items::Vector{T}...)`, where `T` stands in braces only in the part that repeats. The converter counts
them, and a later part can bring them.

The steps of part 5:

- [x] **5, step 1:** the text of both forms in the parser, the reader and the printer, beside the parser of Julia. The checker refuses them with a message. Done on 2026-12-25. In Julia, `a == b...` is
  `a == (b...)`, because `...` binds as a range does. The parser refuses this form, `a...` behind an operator as in `+(a...)`, and `x -> x...` with a message, also in a tuple.
- [x] **5, step 2:** the definition and the call with a known number of values: the body, the made slot, the order, default values, keywords, type parameters, constructors, and values of open types. Done on 2026-12-25.
  3,900 calls of random functions with two to four methods give what stock Julia gives. Where Julia needs a union or a type parameter to find its winner, the call ends with the message for two methods.
- [x] **5, step 3:** a call with a list whose number of parts the compiler knows, also for a function of the language and for a value. Done on 2026-12-25. The random programs give 247 such calls with no difference.
  A tree for a function that ends the call, such as `error(parts...)`, has the call as a statement, because the code has no value for it. An error message shows the call with the types of its values, and not the text of the made tree.
- [x] **5, step 4:** a call with each other list, the entry of a function with `...` as a value for each other number of values, and the test of the memory with 10,000 lists. Done on 2026-12-25. 730 calls of random functions
  give what stock Julia gives. The entry has the name `called f(Vararg{Any})`. The run process gives it the address of the values, and it calls `spread f(Tuple)`.
- [x] **5, step 4b:** a list in an array, `[header, rows...]` and `T[a, xs...]`. Done on 2026-12-25. The run process has one more function, `collect_list`, which uses the walk of `collect_tuple`. 107 arrays give what stock Julia gives, with one
  limit: a `Vector{Float64}` in a `Vector{Int}[rows...]` ends the run, because an array does not convert yet. An array whose elements have two types that are no numbers ends the run too, because the language does not have the common type of Julia.
- [x] **5, step 5:** the random programs of the comparisons get both forms. The measure with 2, 10 and 50 methods, the documents, and decision 233. Done on 2026-12-25. The new comparison `list-arguments` made 2,905 calls in 10 rounds, and each
  one gives what stock Julia gives. In 52 more calls the compiler does not know the winner and says so, and 793 more use a call that the language does not have yet. A call with a list whose number of parts only the run knows needs these times, as
  the best of many calls with three values:

  | The call | Giulia | Julia |
  | --- | ---: | ---: |
  | with written values | 41 ns | |
  | with a list, 2 methods | 490 ns | 34 ns |
  | with a list, 10 methods | 641 ns | 110 ns |
  | with a list, 50 methods | 527 ns | 116 ns |
  | only the tuple `(items...,)` | 129 ns | 82 ns |

  Julia compiles a code for the types of each list, and Giulia has one code for all lists. The first form walked over the list four times and needed 170 ns for the tuple, and two walks are enough. A code for the types that a call often gets can be a later
  step, when the editor shows that these calls cost much time.

#### The faults of part 5 that the night runs found

The night runs of the random comparison `list-arguments` on 2026-12-26 (92c03b2a8) and 2026-12-27 (99f4183c4) made 22 differences from stock Julia. The programs stand in
[issue 38](https://github.com/projectured/giulia/issues/38). The user approved the repairs on 2026-12-27. They are on the branch `list-order`, with tests in `ListArgumentTest` beside stock Julia. The lines are those of 99f4183c4. One round comes again with
`julia --project test/run-comparisons.jl list-arguments 1 --seed <seed>`. The text of fault 205 leaves out `f47()`, which does not fit the call.

- [x] **Fault 204: the order of two methods when the part that repeats has a union.** 20 of the 22 differences. It is a wrong result: the call throws a `MethodError`, which a `catch` can take, and Julia has a winner.

  ```julia
  function f56(a1::Any, a2::String...) return "1" end
  function f56(a1::Union{Int,String}...) return "2" end
  f56(pass_all(1)...)             # seed 202612270115: Julia gives 2, and Giulia throws a MethodError
  ```

  - *The rule of Julia* (`tuple_morespecific` and `type_morespecific_` in `src/subtype.c`): the first place decides for the second method, because `Union{Int,String}` is below `Any`. When both methods have a part that repeats, the
    last place changes this only when the type of the other method is more specific there. `String` is not more specific than `Union{Int,String}`, because it is a member of the union itself. A type below a member is more specific,
    such as `Box` beside `Union{Shape,Nothing}`.
  - *The place:* `loses_surely` in [TypeMatch.gl](../../compiler/TypeMatch.gl), line 1349. It says that the second method surely loses, because `String` is below the union at the last place. So the block of the methods has no mark for a
    winner that the language does not know, and the run throws in place of the end with "the language does not know which method Julia takes". `is_preferred`, line 1312, gives no answer for a union.
  - *The repair:* `is_never_preferred` holds the rule of Julia for two types without a type parameter. `is_preferred` uses it in the last place, so Giulia selects the same method. For each union where the rule is not sure, `loses_surely` gives no
    answer, and the run ends with the message. Two types with other names in their chains count by these names alone, so `Score <: AbstractVector{Int}` can be preferred to `AbstractVector{String}`, and the rule gives no answer there.
  - *The seeds:* 202612260066, 202612260101, 202612260114, 202612260149, 202612260160, 202612260224, 202612260259, 202612260469 (two calls), 202612260524, 202612260552, 202612270099, 202612270115, 202612270178, 202612270416,
    202612270452, 202612270567, 202612270568, 202612270570 and 202612270571.
- [x] **Fault 205: an order of three methods that is not transitive.** Seed 202612260330. Giulia selects the third method, and Julia throws a `MethodError`.

  ```julia
  function f47(a1::Any) return "2" end
  function f47(a1::Union{Int,Nothing}, a2::T...) where {T} return "3" end
  function f47(a1::Any, a2::Vector...) return "4" end
  f47(nothing, ()...)             # Julia throws a MethodError, and Giulia gives 3
  ```

  - *The cause:* "3" wins against "2", and "2" wins against "4". "3" and "4" have no order, because `Vector` is more specific than `T` at the last place. So no method wins against each other one.
  - *The place:* `list_best_methods` in [Selection.gl](../../compiler/Selection.gl), line 91. It keeps each method that no other one beats, so "3" stays alone. `find_winner` in [Machine.c](../../runtime/Machine.c) asks that the winner
    beats each other method that fits.
  - *The repair:* `list_best_methods` asks the same as `find_winner`: a method that no other one beats must also win against each other method that fits. `find_winner` names a second method in its text also when the first one loses against none.
- [x] **Fault 206: a call with an empty list that Giulia refuses.** Seed 202612260455. The edit has the error "there is no f46(Box, Int)", and Julia gives 3, because the list is empty in the run.

  ```julia
  function f46(a1::Union{T,Nothing}, a2::T, a3::Tuple{Int,Int}...) where {T} return "1" end
  function f46(a1::Vector, a2::Union{Int,String}) return "2" end
  function f46(a1::Shape) return "3" end
  function f46() return "4" end
  f46(Box(1), Int[]..., ()...)    # `Box <: Shape`
  ```

  - *The place:* `make_open_spread_tree` in [ListCall.gl](../../compiler/ListCall.gl) makes a call for each count of values. For one value from `Int[]` it asked if a method is *possible* for `(Box, Int)`. The first method is possible, because its type
    parameter is open in this question, but it does not fit: `T` can not be `Int` for a `Box`. So the tree had a call that no method takes, and this call is an error of the edit.
  - *The repair:* when the types are exact, the selection itself says if a method takes the call. A count without a method throws a `MethodError` in the run, as before for the other counts.

#### How part 6 is built

Written on 2026-12-25, before the code. These points are proposals of the assistant, inside the approved design above.

**What the editor needs.** The source of the editor has 125 definitions with `options...` behind the `;`, and 335 calls with such a list. In about 110 of the calls the list is the `options...` of the method around the call. In most of the
other ones it is a variable with a written tuple with names, such as `styles = (color = blue, size = 3)`.

- **The keywords of a call are one tuple with names,** `(; size = 1, options..., color = 2)`, as Julia merges them: a name keeps its first place, and the last value with this name wins. So the step for this tuple comes first, and it gives the
  form `(; options...)` too. In the tree after the reader, such a call has one keyword with the name `...`, and this tuple is its value. The printer opens it again.
- **The call goes to the slot of a call with a list,** `spread draw(Tuple{String}; ...::NamedTuple)` from part 5. So no new kind of slot is necessary, and a list of values and a list of keywords can stand in one call.
- **With names that the compiler knows,** the type of this tuple is known, and the tree of the slot has the call with these keywords: `draw(t[1]; size = k.size, color = k.color)`. Each rule of a call with keywords holds without a change.
- **With other names,** the run process makes the tuple (entry 182, `collect_names`). The tree of the slot has the call `draw(t[1]; ... = k)`, whose slot is `draw(String; ...::NamedTuple)`. It selects its method by the values before the `;` as each call with
  keywords does. When the tuple is empty, Julia calls `draw(text)`, which can select a method without keywords. So the tree tests the length first, but only when such a method can fit. Without this rule, a method with a keyword that has no
  default value would be an error of the call for the empty tuple.
- **The small code of the method for the keyword `...`** makes the tuple `known = (; color = mark, size = mark, k...)`, where `mark` is a new object. Because a name keeps its first place, each keyword of the method has a known place there, and the other names stand behind them. For each
  keyword in the order of the definition, the code takes the value and tests its type, or it computes the default value when the mark is still there. Then a longer tuple has a name that the method does not have, and the code throws the `MethodError`. So this code
  belongs to the method, and a new keyword compiles no caller. A method without keywords throws the `MethodError` for each list.
- **`function draw(text; color = 1, options...)`** has one body, `draw(String; color::Any, ...::NamedTuple)`, and `options` has the type `NamedTuple` there. The small code gives it the names that the method does not have.
- **`options` in the body is stricter than the approved design.** In Julia, `options` is a `Base.Pairs`, and a loop over it gives `name => value`. The design accepted that it is a tuple with names here. Then `options[1]`, `string(options)` and a loop would give another result
  than Julia without a message. So the reader allows only `options...` behind a `;` and `length(options)`, and each other use is an error. The editor has few other uses: `keys`, `haskey` and `get` in about ten methods.

The steps of part 6:

- [x] **6, step 1:** the text of the three forms, `(; options...)`, `draw(text; options...)` and `function draw(text; options...)`, in the parser, the reader and the printer. Done on 2026-12-25. All steps were written before the first test, so
  the checker never refused these forms.
- [x] **6, step 2:** a tuple with names from lists, with known and with other names. Done on 2026-12-25.
- [x] **6, step 3:** the call with keywords from a value. Done on 2026-12-25. Two points came out in the tests. A method without keywords never comes back for a list of keywords that is not empty, so its result type says this. And in
  `draw(items...; size = 3)`, where only the run knows the count of `items`, the method for one count can have other keywords than the method for another count. The call is an error only when each method throws, and else the one method gets
  its keywords as a list and throws when it runs.
- [x] **6, step 4:** the definition with `options...`. Done on 2026-12-25. The constructors of `SyntaxLeaf` in the editor have this form, and a struct `Leaf` with the same three constructors gives what stock Julia gives.
- [x] **6, step 5:** the random programs, the measure, the documents, and decision 249. Done on 2026-12-25. The new comparison `keyword-lists` made 6,900 calls in 24 rounds, and each one gives what stock Julia gives. The random programs of the
  language have lists of keywords too. A call needs these times, as the best of three runs with a million calls:

  | The call | Giulia |
  | --- | ---: |
  | with two written keywords | 1.2 ns |
  | with a list whose two names the compiler knows | 27 ns |
  | with a list of 2 names that only the run knows, for a method with 2 keywords | 0.9 to 1.4 us |
  | the same list for a method with 10 keywords | 2.6 us |
  | a method that gives its `options...` to another method, with 2 names | 1.3 us |
  | through two such methods | 1.6 us |
  | a method that only keeps the names in `options...` | 0.06 us |

  With 2 keywords, the tuple with the marks needs 0.17 us, each read of a part 0.08 us and the mark 0.07 us. Julia compiles a code for each list of names, so the same loops need under 1 ns there. The call becomes faster only when
  the key press of the editor shows that this time matters. Then the first step is to give the values of the keywords to the small code without a tuple.

#### Names that only the run knows

The converter of the editor found 8 places with a form such as `NamedTuple{(name,)}((value,))`, and methods that wait for them. The owner answered on 2026-12-26 that the language gets the form as Julia has it.

- [x] **The form:** `NamedTuple{names}(values)` and `NamedTuple()`, with [decision 262](../../documentation/design/architecture-decisions.md#262-a-tuple-whose-names-only-the-run-knows-has-the-open-type-namedtuple). Done on 2026-12-26. It needs no new rule
  and no new type in the run: it is `(names, values...)` with a mark, and the run process has one more function, `name_values`.
- [x] **`merge` of tuples with names** in the library, for one tuple and more. Done on 2026-12-26. The first form had the result type `::A` for one tuple, and a run with an open tuple ended there, because the type of such a tuple can be no value
  of a type parameter yet.
- [x] **The random comparison** `keyword-lists` has computed names in one of five lists. Done on 2026-12-26.
- [x] **A name that is no word:** a print writes `(var"a b" = 1,)` and `(+ = 1,)`, and the type of the tuple has `var"+"`, as in Julia. Done on 2026-12-26. The rule of Julia for such names stands in one place, `is_plain_name` of `runtime/Print.c`.
- [x] **The print of a definition** keeps both forms as the text has them. Done on 2026-12-26. The first form printed `NamedTuple{names}(values)` as `(names, values...)`, which is another value, and `ReaderProgramTest` found it. The tree of
  `NamedTuple()` has the name `NamedTuple`, because `(;)` can not be a statement or stand behind a minus.
- [x] **The land.** On 2026-12-26, the owner wrote: "You can land if tests pass". Nine small executables need one page of 4 kB more, because the run process has 960 bytes more of read-only data. The compiler as a file needs 0.19 % more
  instructions for its own source, which has five functions more, and the same for the source of an older commit. The size, the functions and the compile of the JSON editor did not change beyond the spread of two runs.

**What it does not give:** 4 of the 8 places have a rule for a list in the values, such as `Tuple(f(name) for name in names)`, which is [part 4.3](#the-parts-of-steps-4-and-5). The converter writes a loop there. `map(f, options)` with a tuple that only
the run knows can now be a method of the library, but it is not built.

**Two calls end the run, and no `catch` takes the end.** Both are choices that the owner can change:

- **A read of a name that no part has.** Julia throws a `FieldError`, whose field `type` is the exact type of the tuple. The run has no such type as a value, so the rule for each open tuple with names, older than these forms, ends the run. A throw would
  cost no time in a program that reads only names that exist. Its price is one difference to Julia: the field `type` would have to be `NamedTuple`, and the exception of Julia can hold only an exact type there.
- **A name with a comma, such as `Symbol("a,b")`.** Julia throws nothing and makes the tuple. Here one symbol has all names with a comma between them, so the run can not tell this name from two names, and a throw would be no closer to Julia. The
  repair is another form of the names in each open tuple, for example a list of symbols. It changes the compiler, the run process and the seed. No use in the editor has such a name.

## 15. The design of steps 4 and 5

Written on 2026-12-22, before the code. It follows sections 4, 5 and 7. **The owner decided one point on this day** (decision 12): the library contains definitions as each other program, so it
needs no rule of its own. All other points are proposals of the assistant, which the owner approved with the design on the same day.

### What the editor needs

From the [report of the converter](https://github.com/projectured/projectured-julia/blob/main/tool/converter/editor-report.md) of 2026-12-22, which read 15,812 methods. A method can need more than one row.

| Row | Methods that need it |
|---|---|
| a function of the library / a type of the library | 6,109 / 3,968 |
| of the types: `AbstractString` / `Integer` / `Real` / `AbstractArray` | 1,328 / 656 / 362 / 267 |
| a list from a rule | 1,309 |
| a list with a written type, `Item[a, b]` | 1,060 |
| a range as a value / `end` in an index / a loop with a step | 537 / 374 / 68 |
| a regular expression | 130 |
| `f.(items)` / a matrix, or an index with more parts | 107 / 75 |

**The functions with the most methods:** `isempty` (1,287), `string` (745), `in` (482), `get` (436), `max` (435), `collect` (433), `first` (411), `something` (343), `enumerate` (312), `join` (255), `findfirst` (233),
`min` (232), `any` (231). 529 names are missing for the whole editor.

**The cells need about 15 of them,** by a search in their text: `isempty`, `eachindex`, `any`, `foreach`, `findfirst`, `get`, `get!`, `empty!`, `popfirst!`, `resize!`, `sort!`, `print`, `show`, `repr` and `showerror`.

**Two results change the order of the work:**

- **Some rows wait for nothing.** `Item[a, b]`, `items[end]`, a loop with a step and the types above the types of the language need no closure and no type parameter.
- **A function of the library is Julia code.** So it can be written and compared with stock Julia before Giulia accepts it, as the ten functions of step 1 were. The functions do not depend on each other much, so more
  sessions can write them at the same time.

### The library is a program

- **A use holds the number of its thing and not the name.** So `split` finds the `count` of the library, also when the program has its own `count`. The text of the program then shows the numbers, as `count₄₁₂`, as for each
  other two things with one name.
- **A program takes all of the library or a part of it,** with the commands that exist or that [the small merge](a-merge-brings-single-definitions.md#35-a-library) brings:

  ```
  giulia branch hanoi library                  # a new program that starts with the whole library
  giulia merge library hanoi                   # the newer versions, for a program that has all of it
  giulia merge library main --only split       # one function, with what it calls
  ```

- **A program changes a function of the library** as each other function, and it adds a method to it, such as `first(table::Table)`. The rule P1 of the operations holds only for the functions of the language.
- **`Base.first(table::Table)`** in a text means the thing with the name `first`, because Giulia has no modules. The printer writes `first`. For a function of the language, `Base.` stays, as
  [the operations](an-operation-is-a-call-of-a-function.md#4-the-rule) say.
- **Its groups** have names such as `library/text.gl`. So its definitions stay apart from the groups of a program that takes them.
- **In git,** one folder of the repository of Giulia holds the program, as `giulia save` writes it. `giulia load` brings it into a store. Later, a copy from another store can bring it
  ([stage 7](a-store-copies-the-versions-of-another-store.md)).
- **An operator that the language does not have is a function with this name.** `a => b`, `first:last` as a value, `f ∘ g` and `x |> f` are calls. The language has only the syntax, and the library has the
  functions. `a ÷ b` and `a % b` are none of them, because they are calls of `div` and `rem`, which the language has ([the four signs](../done/the-language-gets-four-more-signs.md)). A program without a method of `∘` or `|>` gets a message that names the method and the text without the sign.

### The small forms

| Form | What it gives |
|---|---|
| `Item[a, b]` | an array with this type of elements. A number converts to it, as in Julia. Built with [the two kinds of numbers](an-operation-is-a-call-of-a-function.md#5-two-kinds-of-numbers) (2026-12-23). |
| `items[end]`, `items[end - 1]` | `end` is `lastindex(items)`. For a text, this is the first byte of the last character. |
| `for i in first:step:last` | a loop with a step. A step of 0 throws an `ArgumentError`. |
| `Vector{Int}(undef, count)` | an array with `count` elements. A number is 0 before the first write, where Julia gives any bits. Another element throws an `UndefRefError` until the program writes it, as in Julia. |
| `"""…"""`, `"\u00e9"`, `"\x41"` | a text with more than one line, without the common spaces at the start of its lines, and characters by their numbers. The store notes the form, so `show` gives back what the agent wrote. |

### The types above the types of the language

- **`Number`, `Real`, `Integer`, `Signed`, `Unsigned`, `AbstractFloat`, `AbstractString` and `AbstractChar`** are abstract types that the compiler knows, as it knows `Exception`. `Int <: Signed <: Integer <: Real <: Number`, as in Julia.
- **A program puts its own struct below them,** as `struct SubString{T} <: AbstractString`.
- **They are open types,** so `f(text::AbstractString)` has one code, which selects each call when the program runs. A call with a `String` still compiles nothing new.
- **`AbstractArray{T,N}`, `AbstractVector{T}` and `AbstractMatrix{T}`** come with the ranges, because they have parameters.

### Ranges and parts of a text

- **`first:last` as a value** is a `UnitRange{Int}`, and `first:step:last` a `StepRange{Int,Int}`. They are structs of the library, below `AbstractVector{Int}`. In a `for`, the form of today stays, and it makes no value.
- **`items[2:end]` and `text[1:3]`** are methods of `getindex` for a range, and they make a copy. `@view items[2:end]` comes when a program needs it.
- **`SubString{String}`** is a struct of the library with the text, the place and the size, as in Julia. `split`, `strip` and `chop` give it. A function for texts takes an `AbstractString` where the one of Julia does.
- **An own list of a program,** such as `ImmutableList{T} <: AbstractVector{T}`, gets `first`, `in`, `==` and the others from the library when it has `size` and `getindex`.

### Lists from a rule

```julia
sizes = [item.size for item in items if item.is_shown]
total = sum(item.size for item in items)
```

- **With brackets,** the list is a loop in the method, and no closure. The rule can have more than one `for`, one after the other. `[a * b for a in x, b in y]` makes a matrix, and it comes with the matrices.
- **The type of the elements** is the one that the compiler knows when it is exact. When it is open, the list gets the type of the first value, and a wider one when a value does not fit, as in Julia. Such a list has a type
  that only the run knows. `Item[… for …]` has the written type.
- **An empty list of an open type** has the type that the compiler of Giulia knows for the element. Julia takes the type that its own type analysis finds, and the two can differ: `[x + 0.5 for x in Any[]]` is a `Vector{Float64}` in Giulia
  and a `Vector{Any}` in Julia. The user decided this on 2026-12-28 ([the decision and its cases](#the-form-with-brackets-alone)).
- **Without brackets,** as in `sum(… for …)`, the call gets a value of the type `Generator`: a closure and the items. It is a struct of the library with `iterate`. So `any`, `join`, `Dict` and an own function take it without
  a rule of their own.

### Print

- **`show(io, x)`, `print(io, x)` and `showerror(io, x)`** are functions of the language. A program adds `Base.show(io::IO, label::Label)`, as in Julia. `string(x)`, `"$x"` and `repr(x)` use it.
- **The default print of a struct** is `Label(2)`, from the machine, as today. When a part of the value has an own `show`, the machine calls it.
- **`IO` and `IOBuffer` are types that the compiler knows,** as it knows `Exception`. `"$x"` needs a buffer for an own `show`, also in a program without the library. `sprint(f, x)` and `take!(io)` are functions of
  the library. Files and the terminal come with [plan E](a-program-has-tasks-files-and-processes.md).
- **What an agent sees is the plain print.** The value in the answer of `evaluate`, of `explain` and of a broken condition never goes through an own `show`. An own `show` can hide a field, and it can fail.
  `giulia evaluate main 'repr(label)'` gives the own form.
- **A name in a text is a read.** Now a new name repeats no test, because no result depends on a name. With `string(Label(2)) == "Label(2)"`, a result does. So the run notes each name that a print, `nameof`, `showerror` or
  `fieldnames` gave to the program, and the record of the test holds these names. A new name for `Label` then repeats the tests that printed a `Label`, and no other test.
  [Plan D](a-field-is-found-by-its-name.md#6-a-name-as-a-value) has the same rule for `fieldnames`. This answers the open point at the end of
  [section 17 of plan C](the-program-gets-its-memory-back.md#17-the-design-of-step-3).

**Rejected:** a print without names in the results of tests. It is not the result of Julia. **Rejected:** a new name repeats each test that reaches a print. The print of a number then costs as much as that of a struct.

### The functions of the library

| Group | Functions, those with the most uses first |
|---|---|
| `library/text.gl` | `isempty`, `strip`, `split`, `startswith`, `join`, `lowercase`, `occursin`, `replace`, `endswith`, `nextind`, `rstrip`, `lpad`, `rpad`, `uppercase`, `isdigit`, `isletter`, `repeat` |
| `library/number.gl` | `max`, `min`, `clamp`, `abs`, `ceil`, `floor`, `mod`, `mod1`, `divrem`, `fld`, `cld`, `isodd`, `iseven`, `sign` |
| `library/array.gl` | `first`, `last`, `collect`, `in`, `vcat`, `append!`, `eachindex`, `deleteat!`, `insert!`, `reverse`, `fill`, `zeros`, `pushfirst!`, `only`, `resize!`, `empty!` |
| `library/function.gl` | `any`, `all`, `foreach`, `sum`, `filter`, `map`, `findfirst`, `count`, `maximum`, `minimum`, `findlast`, `reduce`, `foldr`, `something` |
| `library/order.gl` | `sort!`, `sort`, `sortperm`, `unique`, `unique!`, `searchsortedlast`, `argmin`, `issorted` |
| `library/dictionary.gl` | `get`, `get!`, `haskey` and the others of [part 4 of step 4 of plan C](the-program-gets-its-memory-back.md#18-the-design-of-step-4) |

**Two comparisons show that a function is right:**

1. **Stock Julia runs our code beside its own function,** with 10,000 random arguments for each kind of value, as the probe of step 1 did. This is quick, and it needs no Giulia.
2. **Giulia runs our code beside stock Julia with the same code.** This is the comparison of the language of today, with the functions of the library in the random programs.

So a session can write a function before Giulia accepts it. The function comes into the branch `library` when Giulia accepts it. **Until the type parameters come,** a function for numbers has one method for `Int`
and one for `Float64`. Then one method with `where {T}` takes their place.

**Which functions come first:** those of the cells, then those of the thin chain, by the report of the converter for these parts. The others come with step 5 of the port, as decision 1 says.

### The parts of steps 4 and 5

The number of the parts is fixed. Each one ends with its tests green, the documents up to date, and one commit or more.

**Step 4: the language**

- [x] **Part 4.1: the small forms, and the types above the types of the language.** *Done when* each form and each type has a test that compares with stock Julia, and both readers read each form in the same way. *Needs* nothing
  that is open. Done on 2026-12-22 ([how it is built](#how-part-41-is-built)).
- [x] **Part 4.2: ranges, parts of a text, and `AbstractVector{T}`.** *Done when* each rule has a test that compares with stock Julia. *Needs* part 3 of
  [the type parameters](a-call-selects-its-method-when-the-program-runs.md#the-parts-of-step-4), and step 2 of [the operations](an-operation-is-a-call-of-a-function.md).
  Done: the steps 4.2.1 to 4.2.4 are on `main`, with [their design](#the-design-of-parts-42-and-43).
- [ ] **Part 4.3: lists from a rule, `enumerate`, `zip` and `pairs`.** *Done when* 1,000 random lists give the elements and the type of stock Julia, but for the limit above. *Needs* part 3 of the type parameters, part 2 of
  [the closures](a-call-selects-its-method-when-the-program-runs.md#the-parts), and part 3 of [step 4 of plan C](the-program-gets-its-memory-back.md#18-the-design-of-step-4).
  The form with brackets is on `main` since 2026-12-29 (aa74b6ff). The other steps of [its design](#the-design-of-parts-42-and-43) are open.
- [x] **Part 4.4: print.** *(done, on `main` since 37738e65, 2026-12-24)* *Done when* the print of 10,000 random values with own `show` methods equals that of stock Julia, and a new name repeats exactly the tests that printed it. *Needs* step 3 of
  [the print of plain values](../done/a-program-prints-values-and-reads-numbers.md), step 2 of the operations, and part 2 of the closures. [Its design](#the-design-of-part-44) is of
  2026-12-23, and the owner approved it on this day.
- [ ] **Part 4.5: the rest,** after the JSON editor: regular expressions, `f.(items)`, and matrices. If the report of the converter for the thin chain names one of them, it comes before.
  The regular expressions have [a design](#the-design-of-the-regular-expressions-part-45) since 2026-12-27.
- [ ] **Part 4.6: the small forms that the conversion of ProjecturEd meets.** *Done when* each form reads, prints and runs as in stock Julia, and the converter no longer writes another text for it. The numbers of the functions in ProjecturEd are from the converter.
  - [x] A closure that stands before the first value of its variable (45 functions), [decision 365](../../documentation/design/architecture-decisions.md#365-a-closure-can-stand-before-the-first-value-of-its-variable). **Open for the next seed:** the exception is an
    `UndefRefError`, and Julia throws an `UndefVarError`.
  - [x] A function of the language as a value, as in `map(string, items)`, for the functions whose calls take a value of an open type (18 places), and `string(parts...)` with a list whose count only the run knows,
    [decision 366](../../documentation/design/architecture-decisions.md#366-a-function-that-takes-no-own-method-is-a-value-such-as-string).
  - [x] `Vector{T}(items)`, `Vector{T}()`, `Vector(items)` and `Vector{T}(nothing, count)`, also with the type as a value,
    [decision 367](../../documentation/design/architecture-decisions.md#367-vectortitems-selects-a-method-of-the-library-and-vectortundef-count-stays-a-form-of-the-language).
  - [x] `invokelatest(f, values...; options...)` in the library, which is the call `f(values...; options...)` (105 calls in ProjecturEd, 13 of them with keywords). **The owner** agreed to it on 2026-12-31.
  - [ ] The functions that need a value of an exact type, such as `wait` in `foreach(wait, tasks)` (1 place). Each one first needs a call with a value of the type `Any`.

**Step 5: the library**

- [x] **Part 5.1: the folder, the branch and the two comparisons, with the texts and the numbers.** *Done when* `giulia load` brings the library into a new store, and each function of `text.gl` and `number.gl` that Giulia accepts now is
  in it, with both comparisons. *Needs* nothing that is open. Done on 2026-12-22 ([what it found](#what-part-51-found)).
- [ ] **Part 5.2: arrays, functions that take a function, and the order.** *Done when* the functions of these groups that the cells and the thin chain call have both comparisons. *Needs* parts 4.2 and 4.3 for the second comparison, and
  nothing for the first one. The first comparison is done on 2026-12-22 ([what it found](#what-the-first-half-of-part-52-found)). The functions of the cells for arrays came into the library on 2026-12-24, with the second comparison: `isempty`, `in`, `any`, `foreach`, `findfirst`,
  `resize!`, `empty!`, `sort!`, and `eachindex` as the list of a `for` ([decision 204](../../documentation/design/architecture-decisions.md#204-the-functions-for-arrays-are-code-of-the-library-and-two-forms-of-the-language)). The other functions wait for the ranges and `AbstractVector{T}`.
  On 2026-12-25 the functions that the JSON window calls came next: `append!`, `first`, `last`, `reverse`, `pushfirst!`, `isassigned`, `filter!`, `argmax`, `==(x)`, `something` with `Some`, `prevpow` and `codepoint`
  ([what they need](#what-the-functions-for-the-json-window-found)).
- [ ] **Part 5.3: the list is complete.** *Done when* the converter finds no missing function in the methods of the cells and of the thin chain. *Needs* part 2 of the converter, and the parts above.

**What the cells need** of their 15 functions: nine come with parts 5.1 and 5.2, `get` and `get!` with the dictionaries, and `print`, `show`, `repr` and `showerror` with part 4.4. The 47 checks of the cells with a print
need part 4.4 too.

### The design of part 4.4

Written on 2026-12-23, before the code. It follows [Print](#print) above, which the owner approved, and the rule that **the owner decided on this day** for [the roadmap](the-roadmap.md): a plain part of the C code moves into
Giulia when a step changes this part, and the print is first. So the default print of a value comes from functions in Giulia, and not from the machine. All other points are proposals of the assistant, which
**the owner approved with the design on the same day.** The question named three points: the print belongs to [the language and not to the library](#where-the-print-is), an executable shows
[the text of its own `showerror`](#who-sees-which-print), and [the C code stays in `giulia`](#what-goes-away-in-c-and-what-stays) for the answers to an agent, against the rule of the roadmap.

#### What a program writes

```julia
struct Label
    number::Int
    name::String
end

function Base.show(io::IO, label::Label)
    print(io, "label ", label.number)
end

struct NoLabel <: Exception
    name::String
end

function Base.showerror(io::IO, exception::NoLabel)
    print(io, "there is no label ", exception.name)
end

"$(Label(2, "a"))"                              # "label 2", as string(Label(2, "a"))
repr([Label(2, "a")])                           # "Label[label 2]"
sprint(showerror, NoLabel("b"))                 # "there is no label b"
```

| Function | What it does | Own methods |
|---|---|---|
| `show(io, x)` | writes the form for a programmer: `"a"`, `:size`, `Label(2, "a")` | yes |
| `print(io, a, b, …)`, `println(io, a, b, …)` | writes a text, a character and a symbol as they are, and each other value with `show` | `print` of one value |
| `string(…)`, `"$x"`, `print(…)`, `println(…)` | as today for plain values. Another value goes through `print(io, x)` into a buffer | no |
| `repr(x)` | the text of `show` | no |
| `showerror(io, x)` | the text of an exception, which is `show` for one without an own method | yes |
| `write(io, text)` | the bytes of a text. Each function above ends here | yes, for an own type of `IO` |
| `sprint(f, x)`, `take!(io)` | functions of the library, as [Print](#print) says | |

- **Rule P1 of [the operations](an-operation-is-a-call-of-a-function.md#2-what-is-decided) holds:** an own method takes a struct or an abstract type of the program at one place or more. So no edit changes the print of an `Int`.
- **`return print(io, …)` is allowed** in a function that gives no value. Today it is an error, and 30 of the 63 own `show` methods of the editor have this form: `Base.show(io::IO, x::T) = print(io, …)`.

#### The types, and the one function for bytes

- **`IO` is an abstract type without fields that the compiler knows,** as `Exception`. So `mutable struct IOStream <: IO` of [plan E](a-program-has-tasks-files-and-processes.md) and an own type need nothing more.
- **`write(io::IO, text::String)` is the one function that writes,** and it gives the count of the bytes. There is one method for each kind of `IO`: one of the language for `IOBuffer`, one of plan E for a file, and own ones. In
  Julia, `print(io, text)` calls the same method, so an own type of `IO` works in both.
- **`write` is open for other values.** Its second argument can be a byte or a `Vector{UInt8}`, and an own type of `IO` can have such methods. `print` and `show` end only at the method with a text. Plan E adds
  `write(path::String, text::String)` to the language, which writes a whole file. So the checker does not assume that the first argument is an `IO`.
- **`IOBuffer()`** is a struct of the language that holds a `Vector{UInt8}`. The machine gets one function that adds the bytes of a text to such an array, because a loop in Giulia needs a step for each byte.
- **`print(io, a, b)` writes the plain values that stand side by side with one `write`.** Julia calls `write` for each value. The bytes are the same, and only an own type of `IO` sees the difference.
- **`IOContext(io, :limit => true)` and `get(io, :limit, false)`** are as in Julia. The default print needs them itself: `Float32[1.5]` prints its number without `f0`, and a value that holds itself gets the mark of Julia. The editor
  makes a context at 4 places and reads one at 6, mostly with keys of its own such as `:document_depth`.

**Rejected:** `unsafe_write(io, address, count)` as the one function, as in Julia. An address comes only from C ([decision 128](../../documentation/design/architecture-decisions.md#128-ptrt-is-a-type-as-vectort-is-and-a-program-makes-no-address-from-a-number)),
so a program can not give the address of a text.

#### Where the print is

**The print is a set of functions of the language, in Giulia.** They are trees of the language, as `==` of two arrays is today ([decision 143](../../documentation/design/architecture-decisions.md#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)). A build, a run and a test
get only those that they reach.

- **For a value with an exact type,** the compiler writes the function from the type: `show(IO, Label)` writes the name, then `show` of each field. So a `Label` with a number does not reach the print of a symbol.
- **For a value with an open type,** one function takes all values, as `==(Any, Any)` does: `select show(IO, Any)` first looks for an own method. When none fits, this function asks the machine for the kind of the value and for its
  parts. So the count of the functions does not grow with the count of the structs.
- **Their text is a file of ordinary Giulia code,** and the compiler carries it as a constant.

**Rejected: the functions stand in the library.** Three points speak against it. A program without the library could not print a struct, and [Print](#print) says that it can. The library would need methods such as `show(io::IO, x::Int)`, which
rule P1 refuses. And each program would keep its own copy of a print that must be the same everywhere. The size of an executable is the same in both places.

**Rejected: one function for each struct also behind an open type.** The editor has 2,980 structs, and one `"$x"` with an open `x` would reach the function of each one.

#### An exception in an own `show`

- **It goes to the caller of `string`, `show` or `print`,** as in Julia, because a call of an own `show` is an ordinary call. So a `try`, a task and the facts of a method need no rule for it.
- **`println(a, b)` writes nothing when the print of `b` throws.** The text goes out in one piece ([decision 173](../../documentation/design/architecture-decisions.md#173-a-print-is-an-effect-of-a-method-and-not-of-a-test)). Julia has written `a` then. `print(io, a, b)` into a buffer keeps `a`, as in Julia.
- **An own `show` that prints itself again** fills the stack, and gives the `StackOverflowError` of Julia.
- **The facts of a print** are those of the methods that it can reach. So `"$x"` with an open `x` has an effect outside of the program when one own `show` calls a C function, as each other call with an open type.

#### A name in a text

The run already keeps the names that the machine reads: `type Box` and `selected width(Label)` stand in the record of a test ([decision 107](../../documentation/design/architecture-decisions.md#107-the-record-of-a-test-names-each-method-that-a-call-with-values-of-open-types-selected)). The name in a text gets the same form:

- **The code asks the machine for the name of a type,** and the machine marks the slot of the type. No block of code holds a name, so a new name still compiles nothing.
- **The record gets a row `name Label`,** and its key is the name of now. After `rename`, only the tests with this row run again. A test that printed a `Vector{Label}` has the row `name Vector{Label}`, whose key has the name of `Label` too.
- **An own `show` that writes no name gives no row.** So `"label 2"` above does not depend on the name `Label`.
- **`fieldnames` and `nameof`** take the same row when plan D brings them. The print of a struct has no names of fields.

#### Who sees which print

| Where | Which print |
|---|---|
| the value in an answer of `evaluate`, `explain`, a broken condition or an exception in a test | the plain print of the machine, in C, without an own `show`, as [Print](#print) says |
| `string(x)`, `repr(x)`, `print(x)` in a program, a test or an `evaluate` | the print in Giulia, with own methods |
| an executable that ends with an exception | **new:** `showerror`, with own methods, as in Julia |
| an executable that breaks a condition with a value, such as ``… broke its `share <= 100`, with share = 500`` | **new:** the print in Giulia, with own methods |

- **Why the last two change:** a person reads the text of an executable, and `throw(NoLabel("b"))` then says `labels: there is no label b`. Today it says `labels: NoLabel("b")`. Without this change, each executable must keep the print in C.
- **When `showerror` throws itself,** the text has the name of the type of the exception, and says that its print failed.
- **An executable that can throw a value of its own, or break a condition with a value that is not plain, holds the print of any value.** The other ones hold only what they print.

#### What goes away in C, and what stays

| Part | In an executable | In `giulia` |
|---|---|---|
| `Print.c`, 862 lines, but for the read and the print of one character | goes away | stays for the answers to an agent |
| `SymbolText.h`, 513 lines of tables | goes away | stays |
| `FloatText.c`, `NumberText.c`, the print of one character with `Printable.h` | stay. A float needs numbers with 128 bits, which Giulia does not have | stay |

**So no C file goes away with this part,** and the plain values of Giulia have two prints: one in C for an agent, and one in Giulia for a program. The rule of the roadmap wants the C code to go away. This is possible in a step of its own, when
`evaluate` and `explain` call the print in Giulia without own methods. It is not in this part, for three reasons: the print of a fault must work when the memory of the run is full, `explain` prints the values of two programs in one process, and
the first `evaluate` of a store would compile about 80 functions more. Until then, one comparison holds the two prints equal: for each random value without an own `show`, the answer of `evaluate` is `repr` with `:limit`.

#### The two ways, measured

[print-in-giulia.sh](../../probe/print-in-giulia.sh) has a print in Giulia for the kinds of values that need the most code. Its symbols and texts are those of stock Julia for 8,448 random and hard ones. Way A is a print in C that calls
an own `show`. Way B is this design.

| An executable that prints | Bytes today and with way A. The numbers with "about" are an estimate | Bytes with way B | Functions that the program compiles, with A / with B |
|---|---|---|---|
| nothing | 225,371 | 187,643 | 1 / 1 |
| a text | 225,691 | 187,963 | 3 / 3 |
| a struct with a number | about 226,000 | 191,489 | 3 / 18 |
| a struct with a number and a text | about 226,000 | 207,617 | 3 / 39 |
| any value | about 226,000 | 221,121 | 3 / 78 |

| Time for one value in a list | Way A, in C | Way B, in Giulia | Stock Julia |
|---|---|---|---|
| a number | 74 ns | 89 ns | 143 ns |
| a text with 24 characters | 193 ns | 107 ns | 253 ns |
| a symbol | 93 ns | 49 ns | 92 ns |
| a struct with a number and a text | 143 ns | 119 ns | 542 ns |
| a struct with two open fields | 110 ns | 133 ns | 499 ns |

- **The print in C has 37.7 kB, and 33.0 kB of it are the tables for the names of symbols.** The estimate before this measure was 50 kB.
- **The tables get smaller in Giulia:** 10.3 kB in place of 33.0 kB, and they also hold the characters that a print shows. One table has the classes of all characters, and `.+` is a dot before the operator `+`.
- **The bytes of way B are a difference:** the file of the probe minus the print in C. The probe has no tuples, no names of types, no numbers such as `0x05` and no context. An estimate for them is 5 to 10 kB more for "any value", so this row can become as large as today.
- **The machine had other work,** and a time changes by about a fifth from run to run. So the two ways are equally fast, but for a text and a symbol, where way B is faster.
- **The time to compile:** a build with 58 new functions of the print needed 0.10 s in all. A store keeps the code of a function, so this is one time for each store.

**Way A is less work:** an estimate is 550 lines of new code against 850. But the C code then calls Giulia in the middle of its work, so an exception, a search for free memory and a switch of the task can occur there, and each one needs a rule. In way B, all of this is an
ordinary call.

#### The steps

1. **The types and the bytes:** `IO`, `IOBuffer()`, `write(io, text)`, `print(io, …)` and `println(io, …)` with plain values, own types of `IO`, and `return print(io, …)`. *Done when* each form has a test that compares with stock Julia. **Done** on 2026-12-23
   ([decision 181](../../documentation/design/architecture-decisions.md#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language)). Facts of the work:
   - **The code of the language is a constant** in the file `LanguageText.gl`, between `"""`. So the design needs no generated file and no step of the build.
   - **`Base.take!(io)` came with this step,** because a test needs the bytes. It is a function of the language with its `Base.`, so step 3 can still bring `take!` in the library.
   - **`print(io, …)` becomes a call of `write` in the checker.** A name that only the compiler has, `%drop`, stands before this call, because a print gives no value.
   - **The machine has the entry `append_text`** in the place 153, and its helper has the number 101. The coordinator of the sessions reserved the entries 153 to 158 and the helpers 101 to 104 for this part.
   - **Open for step 2:** a write of a byte without a method for it throws a `MethodError`. Julia throws an `ErrorException` with the name of the type, such as `Closed does not support byte I/O`. This needs the name of a type in a text.
   - **A known difference:** an own type of `IO` with a method for a `String` and none for a byte takes `print(io, 'a')`. Julia writes a character byte for byte and throws.
2. **`show` and the names:** own methods of `show` and `print`, the print of each kind of value for exact and for open types, `repr`, and `string`, `"$x"` and `print` with each value. *Done when* 10,000 random values with own `show` methods print as in stock
   Julia, and a new name repeats exactly the tests that printed it. **Done** on 2026-12-23. The comparison `prints` with 50 rounds of 200 values shows no difference, and [ShowTest.jl](../../test/ShowTest.jl) has the rule for the
   names. [What the work found](#what-step-2-found).
3. **`showerror` and the context:** `showerror` for the exceptions of the language and for own ones, also with the calls of `catch_backtrace()`; `IOContext` and `get`; `sprint` and `take!` in the library. *Done when* the 47 checks of the cells that need the print run.
   **Done** on 2026-12-23, with one limit: the cells have type parameters, which this branch does not have. So [ShowErrorTest.jl](../../test/ShowErrorTest.jl) has the own `show` and `showerror` of the seven types of the cells in a form without
   type parameters, with the type of the value in a field, and their 14 texts are right. The 47 checks themselves run when [the type parameters](a-call-selects-its-method-when-the-program-runs.md#the-parts-of-step-4) are on `main`.
   [What the work found](#what-step-3-found).
4. **The executables and the proof:** an executable without the print in C, with `showerror` at its end; the comparison of the two prints; own `show` methods in the random programs; the measures of the table above again, with the real functions. If a row is slower or larger than
   today, the owner decides before the land, as the rule of the roadmap says.
   - **The buffer for the output of an executable** (branch `buffer-and-native`, which lands on its own) sets these rules for this step. A print gives its text to `take_output`, and never writes to the file 1 itself, so the order of
     the texts stays. `showerror` prints into a buffer in memory.
     The C code calls `finish_output(false)` before `showerror`, and again before it writes the text to the standard error output, because `showerror` itself can print. A second call at the same end is safe. In a handler of a signal, only
     `finish_output(true)` is right, and only when the process ends there.

#### How step 2 is built

All points are decisions of the assistant, made before the code on 2026-12-23. The work corrects them here when a fact is against one.

- **Names that only the compiler has** start with `%`, as `%drop`. `%shown(x)` is the text of a plain value as `show` writes it, and it stands only in a joined text. `%text(x)` is `print(io, x)` into a buffer. `%type_name(x)` gives the name of
  the type of a value, and `%part_name(x, i)` that of a part of a tuple with names. `%ask(question, x, i)`, `%part(x, i)` and `%part_type(t, i)` ask the machine about a value of an open type. Each other `%name` is a function of the language with
  one definition in its text, such as `%is_identifier(String)`, and a call of it needs no selection.
- **A call in a program becomes one of the language:** `show(io, x)` is `%drop(show(io, x))`, or `%drop(write(io, %shown(x)))` for a plain value. A value that is not plain becomes `%text(x)` in `string(…)`, in `"$x"` and in a print to the output.
  `print(io, x)` with one such value is a call of `print`. With more values, `print(io, a, b)` is one call after the other.
- **The selection** of `show(IO, T)` gives the own method that wins. Without one, it gives `language show(IO, T)` for an exact type `T`. For an open type, `language show(IO, Any)` is one more method of the call, which loses against each own method.
  `print(IO, T)` without an own `print` gives the selection of `show(IO, T)`.
- **An own method of `show` or `print` has exactly two arguments, and the type of the second one is a type of the program.** So the print of a value of the language is the same in each `IO`.
- **The body of `language show(IO, T)`** comes from the type: a struct writes its name and its plain fields with one `write`. The rules are those of `base/show.jl`, as [Print.c](../../runtime/Print.c) has them.
- **`IOContext`** is a type that the compiler knows, from this step on: the output, the context before it, one key with its value, and the known type of the elements. Only a value that can hold itself, or whose print depends on the known type, makes one.
- **The machine records the name of a type apart from its description.** The record of the selections of a test gets the slot of the type, one time, and the server makes the row `name Label` from it. The first idea was a second bit in the mark byte of the
  slot, but the answer of a run lists the marked slots and has no place for the bit.
- **The print of a text and of a symbol** is the code of [print-in-giulia.gl](../../probe/print-in-giulia.gl), in the file `LanguagePrint.gl`.

#### What step 2 found

- **The type of the elements of an array is no value that the language can write,** when it is a union or the type of a function. So the code asks for it with `%part_type(T, 0)`.
- **The known type of a place counts without `Nothing`:** `Union{Nothing,Bool}[true]` prints as `Union{Nothing, Bool}[1]` in Julia, and `Union{Nothing,Float32}[1.5f0]` has no `f0`. The print of answers in C did not do it either, and now both do.
- **A struct whose fields are all `nothing` has only one value,** so an array of it shows no type, as `[Empty()]`. The print in C had only the case without a field.
- **`print` differs from `show`** for a text, a symbol, a character, an unsigned number and a `Float32`. A union with one of them needs the `print` of the language and not its `show`.
- **An `IOContext` gives a text to an own type of `IO` byte for byte,** as in Julia.
- **A run process gets the names of now,** because a program can read a text with a name in it. So an `update` gives an instance the names that changed.
- **`Base.show(io::IO, money::Money)` is right for a `Money <: Signed`,** because the methods of Julia that write a value take each `IO`. The rule for the operations refused it.
- **The print of stock Julia stops for a struct below `Integer`, `AbstractString` and `AbstractChar`.** The language shows the struct. Where Julia gives a text for a struct below one of its types, it follows the rule of the
  language: an own `show` is also the `print`. A run of Julia with 24 structs showed it, and [ShowTest.jl](../../test/ShowTest.jl) compares six of them.

#### What step 3 found

All points are decisions of the assistant. [The document of the language](../../documentation/package/compiler/language.md#the-text-of-an-exception) has the rules and the differences from Julia, and
[decision 181](../../documentation/design/architecture-decisions.md#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language) the reasons.

- **The language has `Base.get`, and the library has `get`,** as with `take!`. The library needs methods of `get` for dictionaries, and rule P1 lets a name have only one owner.
- **A third value of `showerror` can be each value,** because `catch_backtrace()` has a type that a program can not name. The code tests it in the run, and Julia throws a `MethodError` for a wrong one too.
- **The code can not write the types of a `MethodError`:** the call that failed is code of the machine. The run process makes the text at the throw. It keeps marks in the place of the names, and `showerror` puts the names in. With the names at the throw,
  the record of a test had the names that another test of the same run needed.
- **An `InexactError` needs both types and the kind of the change.** The second number of the fault had only the type of the result, and now it has all three.
- **The names of the methods go only to a run that can write one.** A slot `names of calls` in the record of a test says it. An instance gets them earlier, because a later request can write what an earlier one kept.
- **The print of a `MethodError` in an answer is `MethodError()`.** It had the long numbers of the store before, which no person can read.
- **A run for `explain` has no table of its calls,** so a test that compares the text of a list can give another result there. The note of `explain` says it.
- **`atoi` and `strtoll` of a new C library need its version 2.38.** The build refuses this, so the run process reads a number with a function of its own.
- **`context = :limit => true` waits for pairs as values.** Until then a program writes `context = IOContext(IOBuffer(), :limit => true)`.

#### How step 4 is built

All points are decisions of the assistant. The first form stood here before the code, and the work corrected it on 2026-12-23.

- **At the end of a run, the machine calls a function of the program for the text of a value.** This is `language %end_text(NoLabel)`, code of the language for each type `T`, which calls `showerror` into a buffer. The machine calls it before the run leaves its
  stack, so the value is still in memory. When `showerror` throws itself, a `catch` in this function gives the name of the type and that of the second exception. The first idea was one function for each value, `%describe_end(Any)`. Then
  each executable with a `throw` would hold the print of every value.
- **`giulia` keeps the print in C at this place,** for a test, an `evaluate` and an `explain`. So the machine gets the print from the process that uses it, as it gets the function for the output, and the linker leaves the print of `Print.c` and `SymbolText.h` out
  of an executable.
- **Only the code that can need the text names it.** A `throw` of a value that is no `ErrorException`, a `provides` with a value, an index of an open type and an `errormonitor` add the slot `ended NoLabel` to the list of the slots that their code needs. The code of
  this slot is always empty. The build takes these slots and adds the functions. So a test compiles nothing more, and no run does more work.
- **The text of a fault that the machine finds stays:** `count-words: the index 5 is outside, the number of elements is 1`. An executable that can end only in this way holds no print of a value. A value that the program throws has the text of `showerror`, so
  `throw(ArgumentError("x"))` gives `ArgumentError: x`.
- **Rejected: a `try` around the start function.** It would take each fault too, and an executable without a `throw` would then hold the print of every value.
- **The comparison of the two prints** is a part of `prints`. Each second program has no own methods. A function gives `repr` of a value with `:limit`, and another one throws the value, so that the print in C is the reason of the end of the run.

#### What step 4 found

- **An executable with a print into an own `IO` did not build.** `write_slot_callers` made the code of the choice between methods of the language as for a comparison, whose values are all addresses, and `write(IO, UInt8)` has a byte. The gap was there since step 1, and
  no test built such a file. `BuildTest` has one now.
- **`collect` must know the functions for the texts too,** because only a build adds them. Without this, a build after a `collect` compiled them again.
- **The table of the characters is smaller:** 3,331 bytes in place of 9,520. Most borders have one byte, the distance from the border before. The result is the same for all 1,114,112 characters. A wide character in a symbol needs 270 ns in place of 191 ns, measured in stock
  Julia, and no other print reads the table.
- **The tests set `GIULIA_SEARCH_EACH=100`,** and with it a print of a text needed 50 times its time. So a measure of a time needs an environment without these variables.

- **The random programs have own `show` methods** and functions that read the text of a value, for the comparisons of the whole system. `proof`, `programs`, `collect` and `agents` with two to six rounds showed no difference, also after a new name of a struct. The
  comparison `executables` expects the text of `showerror` of stock Julia now: 600 calls with no difference.
- **The comparison `builds` proves little:** a random edit breaks the start function early, and then each later build is refused. In two rounds, it built 1 file of 100. It was so before this step. So `BuildTest` itself compares the bytes of a build after a `collect`.

**The table of the design with the real functions,** on 2026-12-23. The times are the shortest of five rounds with 100,000 values in one list, on a machine with other work:

| An executable that | Bytes with `main` | Bytes now | Functions now |
|---|---|---|---|
| prints nothing | 229,857 | 197,089 | 4 |
| prints a text | 229,921 | 197,153 | 4 |
| ends with an `error` | 230,232 | 197,464 | 6 |
| throws an exception of its own with a text | 230,168 | 207,122 | 60 |
| prints a struct with a number | not possible | 202,785 | 32 |
| prints a struct with a number and a text | not possible | 207,009 | 42 |
| prints any value | not possible | 226,913 | 83 |
| throws any value | 229,976 | **254,808** | 140 |

The numbers of `main` are those of 1bd54ab4. The branch does not have 114 commits of it, with which a file of `main` grew by about 4,500 bytes. So after the merge, each number of the column "now" grows by about as much.

| Time for one value in a list | In C | Now |
|---|---|---|
| a number | 74 ns | 32 ns |
| a text with 24 characters | 193 ns | 71 ns |
| a symbol | 93 ns | 46 ns |
| a struct with a number and a text | 143 ns | 111 ns |
| a struct with two open fields | 110 ns | 131 ns |

**Two rows are not better than today. The owner accepted both** on 2026-12-24 ("yes, accept the larger file and the slower print"). Each other row of the exact measures that is more than 2 % worse needs a question of its own:

- **A file that throws a value whose type only the run knows has 25 kB more, and about 29 kB after the merge.** It holds the texts of all exceptions of the language, also of those that the program can not make. A build that finds out which types a program makes could leave the
  others out, for each call with a value of an open type. This is no part of this step.
- **A struct with two open fields needs about a fifth more time.**

**The random comparisons with the rounds of GitHub,** in the night to 2026-12-24 on 261cd9c1: `executables` 8 rounds, `prints` 24 (4,800 values, 1,920 of them in both prints), `programs` 24, `language` 16, `agents` 16, `proof` 8, `collect` 24, `store` 8 and
`builds` 24 (259 files) have no difference. `servers` had one, and it is no fault of this step:

- **The two servers delete other code at a `collect`.** A function with an error has no code. The server in Julia keeps the blocks for the calls in it, such as those of `value < limit` with a value of an open type, and the server in the language deletes them. The
  fault is on `main` too, since the operations have values of open types. 31f1cc28 of `exact-types` repairs it: the server in the language keeps this code too, so an edit that repairs the function compiles 2 functions and not 32. This branch had a repair in the
  other way for some hours, with which 24 rounds of `servers` had no difference. It is out again, because both together make a new difference. Until the merge with `exact-types`, `servers` can find this difference on this branch.
- **`CloneTest` passes, but it uses 15.7 % of the budget** with the old seed in git, and one file can use 13 %. GitHub does not count this. A new seed comes with the merge.

**For the merge with the type parameters** ([the plan](a-call-selects-its-method-when-the-program-runs.md)): a method that a slot of its own calls, as `f(M)`, gets its code with `find_run_code(program, method)`. A type that only the run makes has a number above
`SLOT_LIMIT` and its name in `names[type]`, so `record_slot_name` of `Machine.c`, which writes the number of a type as a slot, needs a form for such a type. The one that merges second does this.

**For the merge too: the name of a thrown tuple.** The night run found it with `instances`, seed 202612400200. A run that `throw((nothing, "a"))` ends has the exception `Tuple` in the answer, and Julia names the type `Tuple{Nothing, String}`. This step does
not change it: `get_exception_name` of `compiler/Condition.gl` reads the name from the slot of the type, and the slot of a tuple in the place of an open type is only `Tuple`. The document of the language names this limit, but `is_same_exception` of
`test/InstanceComparison.jl` does not know it. There are two ways, and the assistant selected the first one:

- [x] `is_same_exception` accepts `Tuple` for a type below `Tuple`, and `NamedTuple` for a type below `NamedTuple`, and for nothing else. The comparison `language` has the same rule in `test/LanguageRun.jl`.
- The other way is not small, so it stays out: the run gives the exact name, as `make_type_mark` of `runtime/Print.c` makes it for the text of a `MethodError`. It needs one more text in each fault, from the run process to both servers, and in the records of
  the tests and of the instances.

**The trial merges, in the night to 2026-12-24.** The local branch `own-show-merge-buffer` holds this step, `exact-types` and `buffer-and-native`. The decisions are of the assistant, and the real merge takes them over:

- **The selection of a print knows the type parameters.** `list_own_prints` gives the own methods for a slot, and `is_print_decided` says if the compiler can select one. An own `show` can have type parameters, and it takes the values that it takes in Julia.
- **The code of the language checks no condition of a struct.** With the word `maintains`, each touched value has a check at the end of a method, so a program could not print a value whose condition is broken. The text of the exception that ends an executable needs this print.
- **The check of a condition names the type of its value** for the end of an executable, as a `throw` does.
- **The header of an executable has two new numbers,** one of each branch: first the count of the end texts, then the instruction sets.
- **The buffer of the output is empty before a text goes to the standard error,** so the lines stay in the order of the program.
- **Two more tests had a helper with the name `show`,** which is now `tell`.
- **The comparison `executables` found a fault of this step** (seed 9906): an executable that ends at an `invoke` with a value of a wrong type wrote only `TypeError`. The code of the `invoke` throws this value itself, and it did not name the type of the
  value for the end of the run. It does now. A script checked 19 other ends of a run, each in a file of its own, and each one writes its whole text.
- **The comparison `executables` allows another order of the types in a union** (seed 9901), as the comparison `language` does. A store orders them by the numbers of the things, and the document of the language names this limit.
- **`SelfCompileTest` needs less memory.** It went over its limit of 3,500 MB, because each branch adds methods to the compiler, and the summaries need about 250 kB for each method. `own-show` alone needs up to 3,196 MB, `exact-types` up to 3,461 MB,
  and all three together 3,617 MB. The second test now makes a program of its own without machine code. Then the file needs up to 3,390 MB, for 0.3 % more of the budget.

**The checks of the trial merge** 08834f5c, with `exact-types` 53ad2688 and `buffer-and-native` 6c294813: twelve kinds of random comparisons have no difference (`prints` 24 rounds, `structs` 16, `executables` 8, `language` 16, `type-parameters` 8, `programs` 24, `memory` 8, `proof` 8,
`agents` 16, `servers` 8, `store` 8, `collect` 24). `builds` and the exact measures did not run. All test files pass but three, and none of the three is a fault of this step:

- `HolderTest` fails by chance on a busy machine, at a check of `exact-types` and at an older one.
- `ReaderComparisonTest` needs the repair f5c5f238 of `exact-types`.
- `CloneTest` uses 17.5 % of the budget, and one file can use 13 %. The new seed comes with the real merge.

**The trial merges with 3eac233d and with `names-as-values`, in the morning of 2026-12-24.** 3eac233d holds `exact-types`, `buffer-and-native`, the sets `condition` and `test`, and the shorter tests of the compiler. All 70 local test files pass on this merge with
35,177 checks, and so do 9 of the 10 files that only GitHub runs. `CloneTest` waits for the new seed. The real merge takes over these decisions of the assistant:

- **The checks of the checker, of the names and of the reader are Giulia tests now,** in `test/CheckerTest.gl`, `test/NamesTest.gl` and `test/ReaderTest.gl`. `test/groups` has the three new files of the compiler, and the helper `show` in `test/LanguageText.gl` is `tell`.
- **A field that only the language has gets a mark of its own.** A `MethodError` and an `InexactError` keep a part of the text of `showerror` in the field `text`. With the functions of `names-as-values`, `hasfield(MethodError, :text)` was `true`, and Julia says
  `false`. Now no name finds the field, and `fieldcount` does not count it.
- **`getfield`, `hasfield` and the other functions refuse an `IOBuffer` and an `IOContext`,** as a `Task`, because Julia has other fields there.
- **The entries 159 to 162 of the machine and the helpers 93 to 99 are those of `names-as-values`,** and the helpers 101 to 104 those of this step. The entry 158 is empty.
- **Two branches gave the number 5791 to a new group of the library.** The numbers of `library/output.gl` move behind those of `four-signs`, because this step lands last.

**The last merge, with `four-signs` 67f38827 and `test-program-parts` 89ade29d, in the morning of 2026-12-24.** All 73 local test files pass with 35,408 checks. The new seed has the code of 4,290 functions in
4,093,363 bytes, and `CloneTest` passes with it. What the merge needed:

- **The functions of `library/output.gl` have the numbers 5792 to 5795.** The small numbers behind the names in the file follow them, and the server writes the same bytes.
- **`ProofTest` has a new seed.** The random programs of the three branches are other programs, and the seed 3124 gave no restart. One of twelve seeds, 3128, covers each case.
- **`KeptAnswerTest` can use 4,500 MB,** and each other file 3,500 MB as before. The test edits the compiler, so it holds the program of the compiler: 1,913 MB with 2,748 functions, against 1,639 MB with
  2,383 functions on `main` aa2bcbf3. The two programs of a round need up to 1,104 MB, and Julia keeps about 415 MB after the compile of the random generator. The peak is about 4,000 MB, and nothing stays after
  a round. A limit of 600 MB for the heap of Julia saves 355 MB, which is not enough, and costs 11 % more instructions.
- **The tests of the compiler in Giulia run in two files,** `TestProgramTest` with 10.7 % of the budget and `ReaderProgramTest` with 5.5 %. In one file they reached the limit of 13 %.
- **The budget:** the local files use 133.8 %, the same in two runs, and 122.5 % at 8be8b711. Six of the files are new and need about 8 points. `BuildTest`, `ProfileTest` and `LanguageProgramTest`, which need 14.5 % here,
  run only on GitHub after the entries that land before, so about 119 % stay.
- **A build walks one time through the functions that a run reaches.** `list_ended_slots` walked again for each round, so a build of the compiler without an edit needed 2,110 M instructions, against 1,294 M at 11bf8fdd. Now
  `find_executable_slots` adds the functions for the texts at the end of a run when it finds them, and the build needs 1,522 M.
- **The report of a failed test numbers the functions that ran only for a list of calls.** With 10,000 functions it needed 3.7 % more instructions, and now as many as before.

**The exact measures of 6e7da2ef against 11bf8fdd,** which has the code of 3eac233d, in the rows that differ by more than 2 %:

| Row | Before | After | Change | Cause |
|---|---|---|---|---|
| the file of a small program, eleven rows | 237,659 bytes | 221,275 bytes | -6.7 to -8.2 % | an executable has no print of a value in C |
| a small file with `--small` | 213,083 bytes | 192,603 bytes | -9.6 % | the same |
| a build of the compiler without an edit | 1,294 M instructions | 1,522 M | +17.6 % | about 8 points from the larger compiler, and the rest from the 30 functions for the texts at the end of its run. A build keeps their machine code and not their answers, so each build checks them again. |
| a build of the compiler after an edit of one function | 1,389 M instructions | 1,618 M | +16.5 % | the same |
| the first build of the compiler | 157.5 G instructions | 170.2 G | +8.0 % | the compiler has 2,466 functions in place of 2,274 |
| the file of the compiler, two rows | 2,348,321 bytes | 2,529,185 bytes | +7.7 % | the same |
| the machine code of the compiler | 2,057,489 bytes | 2,254,737 bytes | +9.6 % | the same |
| the compiler as a file compiles its own source | 11.29 G instructions | 12.46 G | +10.4 % | its source is larger. With the source of 2bb1785, the change is less than 1.5 %. |
| the memory of this run, two rows | 435,664 kB | 455,932 kB | +4.7 % | the same |
| the memory that a small program has alone | 144 kB | 148 kB | +2.8 % | one page |
| the memory that a new instance has alone | 204 kB | 212 kB | +3.9 % | two pages |

These rows hold the three branches together: `names-as-values`, `four-signs` and this step.

**Approved by the owner, 2026-12-24:** "Yes, I accept the worse measures that you showed. Land and push it when all checks pass after the last merge and the coordinator gives the sign." The question named the rows of
this table that are worse, `ReaderProgramTest` as a new file that runs only on GitHub, the limit of 4,500 MB for `KeptAnswerTest` and `SelfCompileTest`, and the land of `own-show` with `names-as-values` and
`four-signs` in it. When a value after the last merge is more than 2 % worse than the one in the table, the owner gets a new question before the land.

**The random comparisons,** each from the seed 1000, with no difference: `prints` 24 rounds, `instances` 8, `language` 16, `executables` 8, `builds` 24, `structs` 16, `type-parameters` 8, `numbers` 24, `operations` 16, `library` 16,
`programs` 24, `printer` 40, `reader` 32, `servers` 8, `store` 8, `agents` 16, `questions` 8, `binder` 8, `collect` 24, `merges` 16, `small-merges` 40, `tasks` 24, `scopes` 24, `loads` 200, `memory` 16, and the round
`instances` 202612400200. A process of `executables` or `builds` needs up to 4,025 MB, because it holds the program of the compiler.

**`proof` had a difference with the seed 1007, and it was a gap of the comparison.** A random edit made `0:ncodeunits(text)` out of `1:ncodeunits(text)` in the helper `read_text` of the random programs. Giulia and Julia
stop at the index 0 of the same text, and the comparison did not count a `BoundsError` of Julia as a stop. Now it does, and 8 rounds from 1000 and 24 rounds from 2000 have no difference.

**`SelfCompileTest` can use 4,500 MB too.** Its peak is 3,483 MB: the program of the compiler with 1,831 MB, its summaries with 848 MB, the answers of two edits with 351 MB, and Julia. All of it is free after the test.

**The merge with the entries that land before, prepared on 2026-12-24.** `own-show` has `small-entry-compiler` f0e3f6fa, `builds-comparison` 43d1b8ad, `names-as-values` 5af7609c, `four-signs` 6722322b and
`later-search` ebc2b78d now. The new
seed has the code of 4,305 functions in 4,101,614 bytes. What the merges needed:

- **`OPERATION_LAST_INDEX` has the number 39,** behind the comparisons, which end with `OPERATION_IS_LESS` = 38. No number is empty between them.
- **The run process has one `read_count`.** Both sides brought the same function, one for the texts of an error and one for the free memory of the machine.
- **The two memory limits are one list.** `KeptAnswerTest` and `SelfCompileTest` can use 4,500 MB.
- **Fourteen test files run only on GitHub:** `ReaderProgramTest` and the 13 of `main`, now with `BuildTest`, `ProfileTest` and `LanguageProgramTest`.
- **The near test files:** 21 files pass with 2,940 checks, with the tests of the compiler in Giulia among them. They ran at 02c1f27a. The later commits changed only documents.
- **The one walk of a build reads only the heads of the code texts.** `later-search` has `read_code_slots`, which reads the slots of a code and not its machine code, and `add_reached_slots!` uses it. On its base, a build of
  the compiler without an edit needs 691 M instructions in place of 1,296 M. So the rows of the builds in the table above get new values, and the exact run after the last merge gives them.
- **The near test files with `later-search`:** 13 files pass at ef540879 with 2,319 checks, with `BuildTest`, `HolderTest`, `CollectTest`, `QuestionTest`, `SmallFormTest` and `TestProgramTest` among them. The later commits changed only documents.
- **Three small repairs land inside this branch,** each with the word of the owner in the session that made it: `load` accepts each file that `save` wrote (5ee773ec), `items[own, end]` works as in Julia (3dcd7f58),
  and the answer about a function with a comparison as a value names the own comparison that has the error (1d4354ae). Their near test files pass, and so do 40 rounds of `texts`, 40 of `loads` and 2 of `binder` from the
  seed 1000.
- **`small-entry-compiler` 5fe00d89 brings only records, plans and the plan map.** The code of the program is the same with it and without it. 20 near test files pass at 1024f325 with 25,730 checks.

**The checks after the last merge, at 83ff6dfb:** all 70 local test files pass with 35,262 checks and use 125.1 % of the budget. The 14 files that run only on GitHub pass too, `CloneTest` with 12.0 % and `KeptAnswerTest` with
10.1 %. 21 kinds of random comparisons have no difference, each from the seed 1000: `language` 16 rounds, `prints` 24, `operations` 16, `structs` 16, `conditions` 8, `texts` 200, `loads` 200, `binder` 8, `servers` 8, `store` 8,
`numbers` 24, `library` 16, `programs` 24, `proof` 8, `memory` 16, `merges` 16, `collect` 24, `type-parameters` 16, `builds` 20, `executables` 8 and `questions` 16. GitHub runs all 39 kinds with the land.

**The exact measures of 83ff6dfb against `small-entry-compiler` 006da017,** which has `later-search`. Only the rows that the table above does not show in this form:

| Row | Before | After | Change | Cause |
|---|---|---|---|---|
| a build of the compiler without an edit | 692 M instructions | 871 M | +25.9 % | 124 M from the 30 functions for the texts at the end of a run, which each build checks again, and 55 M from the larger compiler. The base got faster, and this part did not. |
| a build of the compiler after an edit of one function | 788 M | 968 M | +22.7 % | the same |
| the seed in git | 3,893,747 bytes | 4,101,614 | +5.3 % | the compiler has 2,467 functions in place of 2,275. The table above lacks this row, because the script that compared the versions left it out by its name. |
| the compiler as a program, one round | 11.73 G instructions | 12.70 G | +8.3 % | its source is larger. The table above lacks this row for the same reason. |
| from the edit to its results, 10,000 functions, `advance` reaches all | 280.3 M | 286.5 M | +2.2 % | the compiler has more functions |
| from an edit of an older program to its results, two rows | 250.8 M and 251.2 M | 256.5 M and 256.9 M | +2.2 and +2.3 % | the same |

The file of a small program with `--small` has 196,699 bytes, one page more than in the table above, and 7.7 % less than before this branch. Each other row of the table above changed by less than 2 %.

**Three faults that the session "Giulia adversarial" found on 2026-12-24, repaired after 83ff6dfb.** Each one is a fault of this branch and not of `main`:

- **Fault 17: an own `show` with type parameters stopped each test** when the program also printed a value of an open type. The run can not select such a method, so the method `show(IO, Any)` of the language has an error. A written
  result type gives its type to its callers without its error, so no caller showed it, and the server then asked for machine code that does not exist. Now `ASK_FUNCTION` and a request look for these errors behind each
  call and each function that is a value ([LanguageError.gl](../../compiler/LanguageError.gl)). The error stands at the call, and all other tests run.
- **Fault 18: an own `show` with an error and `print` as a value** gave a blocked function without a reason. The list of the callers that an error reaches looked for the value `language print` in place of `print` ([ShowAnswer.gl](../../server/ShowAnswer.gl)).
- **Fault 19: a kept result stayed after a new method of a function that is a value.** It is the most serious one, because `giulia test` said "passed" for a test that fails. The row `called f(Any)` in the record of a test counted
  as a name in a text, and not as the selection of a method. Names in a text came to this branch with step 2. It held for each function with two or more methods, and not only for a print. One line of `is_shown_slot` repairs it.
- **One more fault, found with the repair:** `giulia build` stopped with "the machine code has no function" when a run can end with an open value beside such an own `show`. Now the file has no function for this text, and it writes the
  name of the type ([Build.gl](../../server/Build.gl)).
- **Why no test found them:** `ShowTest` has a program without an edit for each form, and the comparison `again` had no function as a value. [OwnPrintTest.jl](../../test/OwnPrintTest.jl) now has 18 forms of a print, each with an added, a changed, a
  broken and a deleted own method, against stock Julia and against `test --again`. The comparison `again` makes such edits at random. Without the repair of fault 19, 9 checks of `OwnPrintTest` fail, and `again` finds a difference with the
  seeds 1000 and 1001.
- **Rejected:** the error in `ASK_BODY` of each caller. An own `show` that prints a value of an open type would wait for itself.

**The checks of the repairs, at 0893b60d and with the new seed at 1dfbeea0:** 28 near test files pass with 8,206 checks, and so do `SelfCompileTest`, `KeptAnswerTest`, `BuildTest`, `CollectTest`, `TestProgramTest`, `SeedTest` and `CloneTest`, the last
one with 12.0 % of the budget. The old seed needed 14.3 %, more than its limit, so the branch has a new one with 4,318 functions in 4,114,919 bytes. The random comparisons have no difference from the seed 3000: `prints` 8 rounds,
`printer` 16, `programs` 8, `language` 6, `servers` 3, `type-parameters` 4, `operations` 4, `structs` 4 and `questions` 2, and `again` 3 rounds from the seed 1000.

**The exact measures of 1dfbeea0 against 83ff6dfb:** no row of instructions and no size changed by more than 0.6 %. The largest memory of the compiler that compiles its source grew by 0.9 %. The memory that one of 16 programs has
alone went from 148 to 152 kB. That is the spread of the runs, because one commit gave 156 to 200 kB. So the two tables above hold for the last code, with these last digits: a build without an edit has 874 M instructions, +26.3 %, and
one after an edit 970 M, +23.1 %.

**The first entry at GitHub, 2026-12-24, was red only for the time of `collect`:** 17 of 18 jobs passed, and `collect` reached the limit of 15 minutes. It had no difference. A round read the definitions of a branch about 450 times, and each read checked the whole
program from nothing, 60 to 70 % of the round. A random program with a print also checks the print of the language, so each read got slower. Now the comparison takes the definitions from the command `show`, because the server keeps the checked program.
A round needs about a quarter of the time, with the same counts for each seed. Two checks are new, so the comparison does not get weaker: the texts of each branch in the store before and after a delete, and a cold check of each branch at the end. Three planted
faults in [Collect.jl](../../src/Collect.jl) are found by the old and by the new form.

**The comparison `collect` now looks at what a delete leaves for each branch,** on the branch `collect-reads-the-store`. The owner approved its land with the next small entry on 2026-12-24, and also that of the repair of fault 25, both after `own-show` is on `main`. It compares the texts, the machine code and the results of its tests. Before, it only counted `kept_work` and compared it with nothing. So a delete
that took the machine code of one branch, `checked_programs[2:end]` in `collect_code!`, gave no difference, because the next command compiles the code again.
The check reads the rows of the store itself. The command `test` does not show a lost result, because the server has the results of each branch in its memory too.
Five planted faults in `Collect.jl` are found, two of them only by this check: the machine code of one branch, and the results of one branch. The 24 rounds have no difference and the same counts as before, in 236 s in place of 229 s.

**The second entry at GitHub, 2026-12-24, was red for two limits of time, and no program of Giulia was at fault.** 16 of 18 jobs passed.
- `programs` had a difference for the seeds 1007 and 1014. The comparison gave the program that runs 30 s for all 50 edits together. The program runs 12.6 s here, but a round at GitHub needed about 27 s on average, so the limit ended the two slowest programs.
  With a limit of 4 s, both seeds give the same picture here. Now each line of the program has the limit of 30 s, and a program with 150 edits runs 38 s and passes. A program that hangs and a program that crashes are faults with a text of their own, and both
  stay red: a stop signal gives "the program gave no line in 30 s", and the signal 6 gives "the program ended, with the exit code 0 and the signal 6". The 24 rounds have no difference.
- The job `builds store prints` had no difference and reached its 15 minutes in the second in which it ended. The table of the seconds in `tests.yml` had no number for `prints`, which needs 258 s, and 220 s for `builds`, which needed 407 s.

**The same commands need 2.0 and 2.6 % more instructions than on `main`,** for two recorded rounds of `collect` without a print. That is the size of the rows "from the edit to its results" above. The answers are the same, apart from the line breaks of the printer.

**Fault 25, which lands with the next small entry:** `print` as a value of an open type threw a `MethodError` for 0, 1, 3 or more values, and for two values without an `IO`. So did `show` for one value. A `catch` took it, and the
program went on, where Julia prints. Now the run ends with "Giulia has no call of typeof(print) with 3 values yet, and Julia has one", as for `+`, and no `catch` takes this end ([Machine.c](../../runtime/Machine.c)). `OwnPrintTest` compares 27 calls
with stock Julia. **Rejected for now:** the call itself. The entry of a value has a fixed count of values, so each count needs an entry of its own. It changes only the run process in C, so the seed stays.
On the base of `tuples-of-each-length`, the condition for two values without an `IO` is `!fits_count` in place of a `count` below 0, because the types of the refused values are in `refused_call` there.

**Open before the land:**

- [x] One more run of all local files for the budget: all 73 pass at 426d2cb6, and the 11 files that run only on GitHub pass too.
- [x] The merge with `small-entry-compiler` f0e3f6fa, `builds-comparison` 43d1b8ad, `names-as-values` 5af7609c, `four-signs` 6722322b and `later-search` ebc2b78d.
- [x] The merge with the small entry (c), 5ee773ec and 3dcd7f58, with `operation-value-errors` 1d4354ae, and with `small-entry-compiler` 5fe00d89.
- [x] The merge with the last commit of `later-search`, 5bc118e4, about the answer of `profile`. It changes only the run process in C, and not the seed. `own-show` enters the queue only when `later-search` is on `main`.
- [x] The new seed: `CloneTest`, with 12.0 % of the budget, and `SeedTest` pass at 03662e0b.
- [x] After the last merge: all test files, 21 kinds of random comparisons, and the exact measures against the table above.
- [x] The repair of the three faults, with a new seed, the near test files, the comparisons and the exact measures.
- [x] The word of the owner for the new values, and then their records. **The owner, 2026-12-24:** "Yes", to the question about the values of 1dfbeea0 against `main`, their records, the land of `own-show` and the push. The question
  named each worse row that the tables above have, with a build without an edit at +26.3 % and one after an edit at +23.1 %.

**The third entry at GitHub landed on 2026-12-24 at 16:57** as 37738e65: 25 jobs with all 39 kinds of random comparisons, each one green, in 19 minutes. The owner approved the new seconds of `tests.yml` that it needed: "Yes, land and push the new table of times together with own-show."

**For stores of trials:** a store that a build of this branch before 0893b60d used can hold wrong kept results. `giulia test --again` corrects them. `main` never had such a build.

**Cost:** `show`, `repr`, `showerror` and `write` become names of the language. A program with an own function of such a name gets an error, and a `rename` repairs it. Six
test programs had a helper with the name `show`, which is now `tell`.

**Not in this part:** `show(io, MIME"text/plain"(), x)`, which 6 methods of the editor have and which needs the type parameters; `println(stderr, …)` and files, which plan E brings; `IOBuffer(text)` to read from; the methods that Julia proposes in the text of a
`MethodError`, where Giulia writes only the first line; and the places in files in the text of `catch_backtrace()`, because a function of Giulia has no file and no line.

### The design of parts 4.2 and 4.3

Written on 2026-12-25, before the code. It follows [Ranges and parts of a text](#ranges-and-parts-of-a-text) and [Lists from a rule](#lists-from-a-rule) above. **The owner answered four questions on this day:**
decisions 234, 235, 236 and 238. Decision 237 and all other points are proposals of the assistant, which the owner approved with the eight steps on the same day.

**What the thin chain needs.** In [the list of the converter](https://github.com/projectured/projectured-julia/blob/main/tool/converter/editor-thin-chain.md) of 2026-12-25, 28 refused methods have a reason of
these parts: 10 "a range as a value", 8 "a list from a rule", 8 `AbstractArray`, 2 `pairs`, 1 `zip` and 1 `view`. A method can have more than one. 10 of them need nothing more than part 4.2. About 12 also need
`Dict`, `Set`, `Pair`, `f(items...)` or `String(…)`, which other plans bring.

| | Decision | Rejected | Source |
|---|---|---|---|
| 234 | An own list type gets `length`, `iterate`, `==`, `in`, `isempty`, `first`, `last`, `collect` and the print `[1, 2]` from methods of the library for `AbstractVector{T}`, when it has `size` and `getindex`, as in Julia. Rule P1 of [the operations](an-operation-is-a-call-of-a-function.md#2-what-is-decided) gets one addition: a method can take an abstract type of the language, such as `AbstractVector{T}` or `AbstractString`, when the method of the language wins for each type of the language below it. So `length([1, 2])` keeps the method of the language, and only an own list reaches the library. | A rule of the compiler for each of these functions. Each one then needs code in the compiler, and an agent can not change it as a function of the library. | the owner, 2026-12-25: "Agreed, it's A" |
| 235 | A loop over a value calls `iterate`, and each pass keeps its tuple `(element, state)` in memory, because `Union{Nothing,Tuple{Int,Int}}` is an open type. A value that is `nothing` or one exact type is to stay in registers with a flag, in all places of the language. This is a plan of its own after parts 4.2 and 4.3, which do not wait for it. Their results stay the same when it lands. | A counted loop for an exact type below `AbstractVector` without an own `iterate`. It helps no part of a text and no generator, and no range either: `iterate(1:3)` gives `(1, 1)` in Julia, so a range needs an own `iterate`. Also rejected: the cost as it is, without a plan. | the owner, 2026-12-25: "Yes" to the general rule and to its order. The session "Giulia text and number" measured 325 ns for each pass of an `enumerate` of the library with `iterate`, against about 3 ns in stock Julia. |
| 236 | A whole number or a `Bool` is a type parameter, as in Julia. `AbstractVector{T}` is a name for `AbstractArray{T,1}`, and `AbstractMatrix{T}` for `AbstractArray{T,2}`. Part 4.2 builds it for these array types of the language. The general form for an own struct, such as `struct Grid{T,N}`, belongs to [the type parameters](a-call-selects-its-method-when-the-program-runs.md#the-parts-of-step-4), with `Val`. | Only `AbstractVector{T}` with one parameter. The matrices and a real `view` would then change the model of a type later. | the owner, 2026-12-25: "I agree", and on the same day "yes, keep the number in the braces", against the version without the number until the matrices: it is the form of Julia, and the matrices, a real `view` and own structs use the same form; the border: the coordinator, the same day |
| 237 | The range types of Julia are structs and abstract types of the library: `UnitRange{T} <: AbstractUnitRange{T} <: OrdinalRange{T,T} <: AbstractRange{T} <: AbstractVector{T}`, `StepRange{T,S} <: OrdinalRange{T,S}`, and `OneTo{T} <: AbstractUnitRange{T}`. `eachindex(items)` as a value gives a `OneTo`. | `UnitRange` and `StepRange` directly below `AbstractVector{Int}`, and `eachindex` as a `UnitRange`. `string(eachindex(items))` then gives `1:3` where Julia gives `Base.OneTo(3)`, and `supertype` differs. | a proposal of the assistant: the rule that each accepted program gives the result of stock Julia decides it |
| 238 | A real `view`, as in Julia: a struct `SubArray` of the library, which holds the array and the places. Its type has `1` and `true` in its braces, so it comes after the general form of decision 236. Until then, `view` and `@view` are refused with a message. The JSON editor reads a `view` only inside one call, as in `any(==('\n'), view(chars, a:b))`, so the converter writes `chars[a:b]` there. | `view` as a copy. A write through it then does not change the array, and `typeof` is wrong. | the owner, 2026-12-25: "I agree, it's A"; the uses in the JSON editor: the session "Giulia converter 2" |

**The form of a number in braces,** agreed with the session "Giulia type parameters" on 2026-12-25. In the text, it is a name whose text is the literal, as for `Val{3}` on `main`. In the list of the parts of a description, it is
one word: bit 62 is set, bits 60 and 61 hold the kind, and bits 0 to 58 hold the value. `PART_VALUE_NUMBER_START` is `6 << 60` and takes an `Int` from -2^58 to 2^58 - 1, whose sign a read gives back from bit 58.
`PART_VALUE_BOOL_START` is `7 << 60`, `PART_VALUE_SYMBOL_START` is `5 << 60`, `PART_VALUE_NUMBER_LIMIT` is 2^58, and `is_part_value(word)` tests that the word is not below `PART_VALUE_SYMBOL_START`. A type as a value has `TYPE_VALUE_MARK`, which is bit 62 alone. They stand in `compiler/Type.gl` and in `runtime/Runtime.h`,
and the session that lands first defines them. A type number is smaller than 2^32, so the hash and the comparison of a type take the word as they take a type number. `AbstractArray{Int,0x01}` is refused,
because Julia makes another type with a `UInt8`.

**The borders with other sessions,** from the coordinator and the sessions, 2026-12-25:

- **"Giulia text and number"** (branch `window-functions`) builds `enumerate` and `zip` as forms of a `for`, `first`, `last`, `append!` and `reverse` for a `Vector{T}` and a tuple, and `String(value)` as a call of
  methods of the library. These parts add the methods for `AbstractVector{T}` and for the ranges beside them, `first(items, count)` of an array, and `enumerate` and `zip` as values and in a list from a rule.
- **"Giulia values"** (branch `dictionaries`) builds `pairs` of a dictionary. These parts build `pairs` of a named tuple.
- **"Giulia plain tuples"** builds `f(items...)`.
- **"Giulia compatibility"** reads `for i = 1:3` and `for i in a, j in b`. One function reads one head of a loop, `x in items`, `x = items` or `(a, b) in pairs`, and stops before a `,` or a second `for`. Its caller
  decides what follows: in a `for` statement, a `,` is a loop in a loop, and in a list from a rule it makes a matrix, which part 4.5 brings. The session that lands second takes the function of the other one.
  This function is `parse_loop_head!` of `compiler/Parser.gl` on the branch `simple-spellings` (8f320dfe2, 2026-12-25). It gives a `NODE_FOR` with a `NODE_NONE` in the place of the block.
- **"Giulia operation functions"** (branch `json-editor-forms`) builds `[x]` where only the run knows the type of `x`. Step 4.3.1 calls its function that makes a list with the type of a value.

**The steps.** The number is fixed. Each one ends with its tests green, the documents up to date, and one commit or more.

**The order from 2026-12-25 on.** The user wants the JSON editor first, so the coordinator asked for the forms of its 27 methods first. The order is 4.2.3, 4.3.1, 4.3.2 for one `for` with an `if`, 4.3.4 for these forms, 4.2.4,
and then the rest. Own lists and ranges can land as one entry before the lists from a rule. The methods need these forms: a `UnitRange{Int}` as a field, as an argument and as the element type of an array; `first:last` as a value;
`steps[2:end]`; `for taken in (step.lazy ? (0:depth) : (depth:-1:0))`; `Int[… for … if …]` and `Cell[… for …]`; and a rule without brackets as the argument of `minimum`, `Dict` and `Set`. Only `make_text_block` needs a part of a
text, for its `split`. No method needs `zip`, `enumerate` or `pairs` as a value.

- [x] **4.2.1: the array types of the language.** `AbstractArray{T,N}`, `AbstractVector{T}` and `AbstractMatrix{T}`, `Vector{T} <: AbstractVector{T}`, the number in braces for them, the addition to rule P1, and an own
  struct below `AbstractVector{T}`. Built on 2026-12-25. What came out:
  - *The type above an array is implicit.* No description of a `Vector{T}` lists `AbstractVector{T}`, so a program without these types has the same descriptions as before.
  - *The addition to rule P1 holds for seven functions:* `length`, `getindex`, `copy`, `iterate`, `==`, `isequal` and `hash`. `push!` and `setindex!` take an element of the program, so the method would win there.
  - *An operation that Julia computes from `size` and `getindex` ends the run* when the program has no method, and no `catch` takes this end. Step 4.2.2 brings the methods.
  - *One fault of `main` came out:* `loses_surely` said that `f(::Score)` can not win against `f(::AbstractVector{T}) where {T}` with `struct Score <: AbstractVector{Int}`. The same holds for each struct without type parameters below a
    type with braces. It compares only the names now.
  - *The comparison:* 4 rounds of `type-parameters`, with 6,000 random types, 90,000 tests of the run and 957 selections in the run, have no difference from stock Julia.
  - *`AbstractArray{T,N}` with a type parameter `N`* is refused. It comes with the general form of decision 236.
- [x] **4.2.2: the library for own lists.** `length`, `iterate`, `==`, `in`, `isempty`, `first`, `last`, `collect`, `end` in an index, and the print `[1, 2]`.
  - *A loop over a value whose type only the run knows.* `iterate(value)` and `iterate(value, state)` take such a value, as an operation of the run (`OPERATION_ITERATE`, `compute_iterate`). The loop looks one
    time at the value: it walks through a value of the language, and it calls `iterate` for each other value (`write_mixed_iteration!`). `nothing`, a symbol and a type throw the `MethodError` of Julia. `IterateTest`
    compares 37 values, and 37 values with 12 states each, with stock Julia.
  - *Measured, 3,000,000 passes over a `Vector{Int}` in a method with `items::AbstractVector{Int}`:* 15 ns for each pass with no own `iterate`, 17 to 19 ns with one, and 84 ns when each pass calls `iterate`. An own list needs 116 to
    138 ns there, and 8 ns in a method with `items::A` and `A<:AbstractVector{Int}`. `probe/library-of-arrays/OpenLoopTest.jl` measures it: give its path to `test/runtests.jl`.
  - *The print `[4, 5]` of an own list* is a part of the language (`show_array`, `count_items`, `read_item` and `show_item` in `LanguagePrint.gl`), because rule P1 refuses `Base.show(io, items::AbstractVector)`. The
    type before the `[` follows the rules of Julia: `Track(Int32[1])` prints `Int32[1]`, and a list in an `AbstractVector{Int32}[…]` omits it. `AbstractArrayTest` compares 28 values, each one with its exact type and as an `Any`, with stock
    Julia. The answer to an agent (`Print.c`) still shows the struct, because it runs no code of the program.
  - *`end` in an index* is a call of `lastindex` for a value of the program and for each open value that a method of `lastindex` can take. `grid[end, 1]` calls `lastindex(grid, 1)`. The language keeps the last index of
    an array, a text and a tuple itself, also when only the run knows the type. `lastindex` is a fixed name whose methods come only from a program or the library, as `in`, so a program without the library can write `Base.lastindex`.
    The first form was a function of the library that the compiler found by its text. `giulia load` gives each function of the library a number in its name, such as `lastindex₇₁₀₂`, so `items[end]` of an own list
    was refused there. The session "Giulia adversarial" found this, and `LibraryFunctionTest` tests it now. This is a decision of the assistant.
  - *The library group [list.gl](../../library/library/list.gl)* has `size`, `length`, `firstindex`, `lastindex`, `iterate`, `collect`, `copy`, `==`, `isequal` and `hash` for each list. `isempty`, `in`, `first`, `last`,
    `reverse`, `any`, `foreach`, `findfirst`, `argmax` and the second list of `append!` took a `Vector{T}`, and they take each list now. Each method has the form `items::A` with `A<:AbstractVector`, because
    `items::AbstractVector{T}` gives no exact code. A `hash` of an own list is the hash of the array with its elements, so two equal lists have one hash.
  - *The comparison:* [ListLibraryTest.jl](../../test/ListLibraryTest.jl) runs 12 kinds of lists with 15 texts of numbers, with exact and with open types, and compares each result with stock Julia.
  - *Limits that stay.* `first, second = items` does not call an own `iterate`. A loop over `Union{Nothing,Stack}` needs a test with `isa` when `iterate` has a state.
- [x] **4.2.3: the ranges as values.** `UnitRange`, `StepRange`, `OneTo` and their abstract types, `first:last` and `first:step:last` as calls of the library, `eachindex` as a value, and `items[a:b]`, `items[2:end]` and
  `text[a:b]`, which make a copy. Done on 2026-12-25 with [decision 237](../../documentation/design/architecture-decisions.md#237-a-range-is-a-struct-of-the-library-and-a-loop-that-only-counts-makes-none).
  - *The comparison:* [RangeLibraryTest.jl](../../test/RangeLibraryTest.jl) runs seven functions with random numbers and nine texts, with exact and with open types, and compares each result with stock Julia.
  - *The code for an open call knows no `T`,* so `T(1)` stops there. The constructors call small functions (`find_unit_end`, `find_place_end`, `find_last_item`) that have a method for `Int`. Each later group of the library with a
    type parameter needs the same care.
  - *The run process decides the refusal of `first:last`* when it has each value (`refuse_range` in [OpenOperation.h](../../runtime/OpenOperation.h)). Julia has methods for two real numbers and for two values of one type, and there the run ends
    with a text that says so. `1:nothing` and `"a":"b"` throw the `MethodError` of Julia.
  - *Two texts of Julia:* `items[3:-2:1]` of an array names the first place outside and not the range, and the text of a `BoundsError` writes the places of a list as `1:3`.
  - *A difference that stays:* the type of `eachindex(items)` has the name `OneTo{Int64}` in a print, and `Base.OneTo{Int64}` in Julia, which does not export the name.
  - *The entry on `main` is one for 4.2.1 to 4.2.3* and for the library group 2 of the session "Giulia text and number", with one seed and one measurement. The merge gave the numbers of the ranges in the library new values, because both
    branches took the same ones. `zip` and `enumerate` take each range since then, with `iterate` of the library.
  - *Fault 129, found by the comparison of the executables with the seed 1001 and older than this work:* an executable that ends with a thrown tuple wrote `Tuple{Int64, Float64}(1, 2.5)` in place of `(1, 2.5)`. The run process puts the
    name of the type in front of the text of a tuple, because all tuples have one number of their type. The server took this name off, and the executable did not. [BuildTest.jl](../../test/BuildTest.jl) has the case.
  - *Fault 134, found by the session "Giulia adversarial":* `value[range]` with two open values threw a `MethodError` for a tuple, and for a text and a range with a step. Julia gives the parts. The library has both methods now. For an
    array or an own list as such an index, and for the index of a pair, the run ends with "Giulia has no `getindex` of … yet, and Julia has one", which no `catch` takes. `RangeLibraryTest.jl` has these values.
- [x] **4.2.4: a part of a text.** `SubString{String}`, with `split`, `strip`, `lstrip`, `rstrip` and `chop`. The struct and `split` with a character are built ([group 4](#what-the-functions-for-the-json-window-found)). A function of the library for texts takes an `AbstractString` where the one of Julia does.
  - `strip`, `lstrip`, `rstrip` and `chop` are built in [the step of the small functions](the-language-takes-more-code-of-julia-as-it-is.md#9-the-steps).
- [x] **4.3.1: lists from a rule with brackets.** `[f(x) for x in items if test]`, `Item[… for …]`, and more than one `for`, one after the other. On `main` since 2026-12-29 (aa74b6ff), with
  [the form with brackets alone](#the-form-with-brackets-alone).
- [x] **4.3.2: lists from a rule without brackets.** `Generator`, `Filter` for an `if` and `Flatten` for a second `for`, as in Julia, with `iterate`
  ([decision 307](../../documentation/design/architecture-decisions.md#307-a-list-from-a-rule-without-brackets-is-a-call-of-the-library)). It lands with the branch `language-joined`.
  - *Three faults of `main` came out:* 308, the type and the value of a sum, of `max` and of `min` for two types of numbers; 312, a `for` directly behind the element, which Julia refuses; and 313, the type of an empty list
    from a rule, which was `Vector{Bool}` when the types decide the `if`.
    `eltype` and `isempty` had gaps, which are closed.
  - *`...` takes each value that a `for` loop takes,* and `Tuple(items)` is `(items...,)`
    ([decision 311](../../documentation/design/architecture-decisions.md#311--takes-each-value-that-a-for-loop-takes)). The user agreed on 2026-12-29. `f(; items...)` takes a list of pairs.
  - *A rule whose text starts with a digit,* such as `(1 for x in items)`, looked like a number such as `0x1f`. The parser for a program showed this at the merge of the common land, because its random texts have such elements.
  - *What stays refused:* `string(rule...)` and `Dict(rule...)`, `max(rule...)` with more than three numbers, `Tuple()` and `Tuple(a, b)`, and a `for` directly over a rule. `extrema`, `allequal`, `prod` and `IdDict` take no rule yet.
- [ ] **4.3.3: `zip` and `enumerate` as values, and `pairs` of a named tuple.**
  - [x] *`enumerate(items)` as a value* is an `Enumerate` of the library, with its count, its last item, its type and its list. A `for` over it never makes this value. The random bodies of the comparison `library` have it.
  - [x] *`zip(items, others)` as a value* is a `Zip` of the library for two and three collections, in the same way.
  - [ ] `pairs` of a named tuple.
- [x] **4.3.4: the comparison.** 1,000 random lists from a rule give the elements and the type of stock Julia, but for an empty list of an open type, where the comparison takes the type that the compiler of Giulia knows. The
  form with brackets has its comparison in step B4 below. The comparison is `list-rules`,
  with 50 lists in each round, with and without brackets, before `...` and in `Tuple(…)`. It lands with step 4.3.2.
  - *The cases that the random lists must reach,* because Julia widens the type of a list with `promote_typejoin` and not with `typejoin` alone: `Nothing` with `Int` gives `Union{Nothing,Int}`, `Int` with `Float64` gives
    `Real`, two structs give their nearest common abstract type, `Box{Int}` with `Box{String}` gives `Box`, and `Tuple{Int}` with `Tuple{String}` gives `Tuple{Any}`.

**A name such as `_`.** The user approved it on 2026-12-29: the variable of a loop and of a rule, an argument, `_ = value` and `catch _`. It takes a value that nobody reads, and each read is an error, as in Julia
([language.md](../../documentation/package/compiler/language.md#a-name-for-a-value-that-nobody-reads)). It lands with step 4.3.2. A field and a keyword with this name, `_::Int = value`, and `[_ for _ in items]` stay refused.

**The forms of the converter that can go away after the land.** The converter is not changed in this plan. Its folder is `tool/converter/source` of ProjecturEd, and the table has its state of 2026-12-29:

| The form today | Where | After the land |
| --- | --- | --- |
| a loop that fills a dictionary for `Dict(k => v for …)` and `Dict{K,V}(…)` | `write_dictionary`, `write_open_dictionary` in `ValueText.jl`, `make_open_dictionary`, `make_filled_dictionary` | the call itself |
| a list for `Set(rule)`, `Set{T}(rule)` and `IdSet{T}(rule)` | `make_set_items` | the call itself |
| a loop for `first(rule)` | `write_first_of_rule!` in `ListCallText.jl` | the call itself |
| a hidden list for `append!`, `prepend!`, `unique`, `only`, `minimum` and `maximum` of a rule | `write_list_call!` | the call itself |
| a loop for `sum`, `maximum`, `minimum`, `reduce` and `foldl` of a rule with `init` | `find_fold`, `write_fold` | the call itself; `foldr` keeps its loop |
| a closure and a list for `any`, `all`, `minimum` and `maximum` of a rule, and `collect(rule)` as brackets | `write_library_call!` | the call itself |
| a list of texts for `join(rule, ", ")` | `write_joined_texts` | the call itself |
| a list for `Tuple(rule)`, and for `f(rule...)` with one method | `make_tuple_code`, `make_counted_call` | the call itself, where the called method takes a list whose count only the run knows |
| a made name for `for _ in items`, for `_ = value` and for `catch _` | `StatementText.jl` 325, 454 and 476 | the name `_` |
| the name `unused` for `_ = 2`, a made name for the last keyword `_...`, and `::Any` for `_` | `DefinitionText.jl` 379, 722 and 740 | the name `_` |

- *Two points before a form goes away:* a loop in the text is faster than a call with a closure, so measure a form in hot code first. And an empty `Dict(rule)` in code that a call selects in the run is a `Dict{Any,Any}`, where
  `make_open_dictionary` takes the types of Julia.
- *What stays:* `zip` and `enumerate` as arguments (`make_joined_list`, step 4.3.3), and `a, b = (f() for _ in 1:2)` (`write_out_rule`).

**Later points, outside of these parts:** a real `view` (decision 238); the number in braces of an own struct (decision 236); [the plan of decision 235](a-value-that-can-be-nothing-stays-in-registers.md); `Type{T}` as an argument, for
`IndexStyle(::Type{<:ImmutableList})` and `collect(T, items)`, with part 4 of the type parameters; the matrices and `[… for x in a, y in b]` with part 4.5.

### The form with brackets alone

**The reason, in two numbers:** 601 of the 607 calls of `narrow_list` and `narrow_filled_list` in the converted editor can go away, and up to 1,461 more loops of the converter can become one list from a rule each
([the counts](#what-the-converter-can-drop)).

Written on 2026-12-28, before the merge. The user asked for more code of Julia in Giulia as it is, so that the converter of ProjecturEd gets smaller. A list from a rule is the form that the converter rewrites most often. The user approved
this work on a branch. **A land needs its own word of the user.**

**The decision about an empty list, number 288.** The user said "Yes to all" on 2026-12-28 to a list of points, and one of them was the difference `[x + 0.5 for x in Any[]]`. So an empty list from a rule takes the type that the compiler of Giulia
knows for the element. Decision 288 comes into the architecture decisions together with the code.

- *When it applies:* only when the list has no element and the compiler of Giulia does not know one exact type. A list with an element has the type of stock Julia.
- *The reason, from the assistant:* the type of stock Julia comes from its type analysis, and Julia itself does not promise it. A copy of that analysis needs all methods of `+` and of each other function, with the rules of Julia for their results.
- *Rejected:* `Vector{Any}` for each empty list of an open type. It is the type of Julia for `[string(x) for x in Any[]]`, and it is wrong for `[(x, 1) for x in Any[]]`.
- *What stock Julia gives,* with `items = Any[]`, and what Giulia gives, measured on 2026-12-28. `ListRuleTest.jl` has these lists.

| The list | Stock Julia | Giulia |
| --- | --- | --- |
| `[x for x in items]` | `Vector{Any}` | the same |
| `[x + 0.5 for x in items]` | `Vector{Any}` | `Vector{Float64}` |
| `[string(x) for x in items]` | `Vector{Any}` | `Vector{String}` |
| `[(x, 1) for x in items]` | `Vector{Tuple{Any, Int64}}` | the same |
| `[(i, x) for (i, x) in enumerate(items)]` | `Vector{Tuple{Int64, Any}}` | the same |
| `[x::Int for x in items]`, `[x for x in items if x isa Int]` | `Vector{Int64}` | the same |
| `[x for x in items for y in 1:2 if x isa Int]` | `Vector{Any}` | `Vector{Int64}` |
| `[Label(string(x)) for x in items]` | `Vector{Label}` | the same |
| `[keep_large(x) for x in Int[]]`, where `keep_large` gives an `Int` or `nothing` | `Vector{Union{Nothing, Int64}}` | the same |

#### What the converter can drop

These are counts in the converted program of the whole editor of 2026-12-28, 02:55. The converter does not change in this plan.

| What | Count | After the form with brackets |
| --- | --- | --- |
| calls of `narrow_list` and `narrow_filled_list` in the program | 607, in 370 functions | |
| of these, a list from a rule that the converter wrote as a loop | 601 | go away |
| of these, in the support file `ListFunctions.gl` | 6 | see below |
| loops for a list from a rule, all together | 2,052, with 10,281 lines | each one can be one list from a rule |
| of these, with an exact type, without `narrow_list` | 1,461 | can go away too |

- *The 601 loops need these forms:* one `for` (424), one `for` with an `if` (140), two `for` (25), two `for` with an `if` (10); for 2 the count found no loop. The variable of the first loop is a name (555) or parts such as `(i, x)` (44). 9 have a
  closure in the element. No loop has a `try`, a `return` or a `break`.
- *9 of the 601 loops make a list of pairs* (an earlier count said 7). When the pairs have one equal type in their braces and one different type, such as `Pair{String,Int}` and `Pair{String,Bool}`, stock Julia gives the list the type
  `Pair{String}`. The language has this type as a value, but the run process does not make it from two pairs (`join_braces` of `runtime/JoinedType.h`), and the run ends with a message. This plan does not change that. The converter keeps a
  loop at a place where the pairs can differ:

  | The place in ProjecturEd | The pairs |
  | --- | --- |
  | `source/platform/reflection/DocumentReflection.jl:119`, `:138`, `:139` and `:140` (`reflect_child_pairs`) | a `String` and the value of a field, of a place or of a key |
  | `source/kernel/editor/EditorLoop.jl:348` (`_make_mcp_server`) | a `Symbol` and an option |
  | `source/platform/roster/RosterSource.jl:94` (`pred_arguments`) | a `Symbol` and a function or a value |
  | `source/platform/style/Palette.jl:56` (`TablePalette`) | a `Symbol` and a tuple of 12 colors |
  | `source/platform/widget/WidgetValueSlot.jl:118` (`make_object_field_widget_dispatch`) | a type and a projection |
  | `test/platform/task/ProgramTaskTest.jl:87` | a label and a value |

- *A new count, in the converted program of 2026-12-28, 10:59.* A script of the assistant wrote each loop as a list from a rule. It changed 658 of the 703 calls of `narrow_list` and `narrow_filled_list`. 45 calls stay:

  | Count | Why the call stays | One example |
  | --- | --- | --- |
  | 28 | the converter wrote one more statement into the loop, for a conditional value or for the parts of a value | `if crumb.arrow === nothing … temporary_2 = 0 … push!(temporary_1, temporary_2 + …)` |
  | 11 | the converter wrote a statement between the empty array and the loop, so the script did not see the form; the converter can write a list with brackets there | `_ww_help_labels`: `for item in only(temporary_2).submenu.elements` |
  | 6 | the support functions | `make_open_dictionary` |

  1,419 more loops have no `narrow_list` and can be a list from a rule. The program then has 414,862 lines in place of 422,388.

  **The check of this program** in one server of this branch, with 7 GB: the program of the converter has 0 errors in 31,004 definitions. With the 658 lists, 362 definitions change, and one has an error: `_make_mcp_server`, a place
  with pairs of the table above. It passes its list on as `make_agent_server(:mcp, editor; list...)`. Julia takes an array of pairs behind the `;`. Giulia takes only a tuple with names there, and with `narrow_list` the run ends at this
  place in place of the check. The branch `converter-constants` of the converter makes a tuple with names from such pairs. The process of the tests and the check of the 1,419 more loops reached the limit of the memory, so they gave no answer. No program of the editor ran with these lists.

- *A rule without brackets as an argument,* as in `sum(x for x in items)`, is a loop in the converted program too. The converter can write it with brackets, so it does not need step 4.3.2.
- *The 6 calls in `ListFunctions.gl`:* `narrow_filled_list` (1) goes away with its 6 callers. `make_value_list` (1) is `[a, b]` with open values, which the branch `places-with-two-types` brings. `make_open_dictionary` (2) and
  `make_filled_dictionary` (2) are `Dict(k => v for …)`. They stay until step 4.3.2.
- *A difference for the editor:* `narrow_list` gives an empty list the type that stock Julia found, and `narrow_filled_list` ends the run for an empty list. The form with brackets gives the type of Giulia in both cases.

#### The steps of the form with brackets

The number is fixed.

- [x] **B1: this text,** and the test with the cases of the table and of the 601 loops. Before the land of `places-with-two-types`, no code changes.
- [x] **B2: the merge.** Done on 2026-12-28, after `two-types-and-ranges` (93fbf6ff8). After that land, `main` comes into this branch, and then the difference `c8d6fd4a5..191d086b3`: the parser, the checker, the printer, the reader and the run process. It has no file of the library. The form without
  brackets (ea71c391e) stays outside, because four of its checks fail. A trial merge on 2026-12-28 had conflicts in 13 files.
  - *A rule of the old code goes away.* The checker did not use the test of an `if` for the type of the element (`WHOLE_TYPES_TEST`), because a comment said that Julia does not use it. Stock Julia uses it for one loop. So the compiler takes
    the type behind the test, as for each other `if`. Such a list then has an exact type, and it needs no `Any[]` and no search for its type. The program, with equal results in stock Julia 1.12.7 and 1.14.0-beta2:

    ```julia
    struct Label
        text::String
    end
    list_numbers(items) = [x for x in items if x isa Int]
    list_texts(items) = [x.text for x in items if x isa Label]
    list_values(items) = [x for x in items if x !== nothing]
    list_twice(items) = [x for x in items for y in 1:2 if x isa Int]
    typeof(list_numbers(Any[]))                 # Vector{Int64}
    typeof(list_texts(Any[]))                   # Vector{String}
    typeof(list_values(Union{Nothing,Int}[]))   # Vector{Int64}
    typeof(list_twice(Any[]))                   # Vector{Any}: with a second loop, Julia does not use the test, and Giulia does
    ```
  - *Found by the merge:* `enumerate(items)` and `zip(items, others)` were errors in a list from a rule, because the reader took them only in a `for`. Both now use one function (`check_loop_values!`). `[x... for x in a]` is an error, as in Julia. The
    message "no pass of this list gives an element" stood also at a list whose loop calls a function with an error; now it stands only at a list without a pass.
- [x] **B3: one function for the type of a list.** Done on 2026-12-28: `widen_element_type` stands beside `promote_types` in `runtime/PromotedType.h`, and both use the same functions for `Nothing`. The code gives both the same list of types.
  The compiler gives the list a type above each type of the run: `Vector{<:Item}` for elements below `Item` (`find_joined_limit`).
- [x] **B4: the comparison.** `ListRuleTest.jl` with stock Julia, with exact and with open types; the empty lists with the type of Giulia written in the test; and random lists from a rule in `RandomLanguageProgram.jl`.
  Done on 2026-12-28: `ListRuleTest` has 17 checks. 8 rounds of the random comparison `memory` and 6 rounds of `executables`, with random lists from a rule, show no difference in 2,192 calls. A process of these rounds needs up to
  2.6 GB, so a job with 4 GB needs `--processes 1`.
- [x] **B5: the seed, the exact measures and the comparison of the library.** No row can be more than 2 % worse than `main` without a word of the user. A program without a list from a rule keeps its code.
  Done on 2026-12-28, with the seed bed333d8d above `main` 93fbf6ff8. 6 rounds of the library show no difference. No row of instructions is more than 1.3 % worse than its record: the first build of the compiler +0.8 %, with 18 functions
  more; a build after an edit +0.8 %; a build without an edit +0.8 %; the compiler as a file compiles its source +0.7 %. `CompilerRounds` is 1.8 % better. The memory that one of 16 programs has alone was 164 kB and 168 kB in two runs,
  and its record is 160 kB. The records stay as they are until the land, because `main` has other records since 768e5dd6e.
- [x] **B6: the report,** and the question for the land. The user approved the land on 2026-12-28, and the form is on `main` since 2026-12-29 (aa74b6ff), in one land with four other branches.

### The design of the regular expressions (part 4.5)

Written on 2026-12-27, before the code, because the goal is now the program `projectured` as an executable. The branch has only this text and four probes, and no part of the language or of the library.

**The owner decided on 2026-12-27: an own engine, with machine code for the literals.** This changed decision 2 of [section 2](#2-what-is-decided), and
[decision 270](../../documentation/design/architecture-decisions.md#270-regular-expressions-have-an-own-engine-and-a-literal-has-machine-code-of-its-own) has the reasons. Each other point is a proposal of the assistant.

#### What the editor uses

[count-regular-expressions.jl](../../probe/count-regular-expressions.jl) read the sources of the editor on 2026-12-27. The report of the converter has 132 methods of the binary that stop at a regular expression, and 119 of
them have only this cause.

| What | Count, in the packages of the binary |
| --- | --- |
| literals `r"…"` | 126, with 105 different patterns |
| of these in a call of `match` | 50 |
| in a pair of `replace`; three pairs have a text such as `s"\1 \2"` | 31 |
| in a call of `occursin`; `split`, one time with `limit`; `eachmatch` | 11; 7; 4 |
| in a constant, a variable or another call | 23 |
| `Regex(text)` or `Regex(text, "i")` for a text that only the run knows | 9 places |
| of these, the places where a person or the assistant writes the pattern | 4: the find bar, the filter of a table, the search projection, and the search in the guides, which also calls `findall` |

The editor reads these parts of a match: `found.match`, `found.captures` with `nothing` for a group without a match, `found.offset`, `found[1]`, and `token[:comment]` for a pattern with seven names. One place reads the text of a pattern, `pattern.pattern`.

| Form in the 105 patterns | Patterns |
| --- | --- |
| a set, such as `[a-z]`, `[^"]`, `\s`, `\d`, `\w` | 91 |
| `*`, `+`, `?`, `{2}`, `{1,6}` | 83 |
| groups, at most 8 in one pattern | 55 |
| `^` and `$` | 55 and 46 |
| <code>a&#124;b</code>; the short repeats `*?` and `+?` | 13; 8 |
| what stands after or before a place: `(?=…)`; `(?!…)`; `(?<=…)` | 4; 1; 3 |
| `(?m)` inside; the flag `i`; the flag `s` | 4; 2; 1 |
| `\b`; `\R`; a character that is not ASCII | 3; 2; 3 |

The texts for `Regex(text)` add `(?<!…)` and `\Q…\E`. No pattern has a reference such as `\1`, a recursion, `\p{…}`, or one of the flags `m`, `x` and `a` behind the literal.

#### What a program writes

```julia
function read_heading(line::String)::Union{Nothing,Pair{Int,String}}
    found = match(r"^(#{1,6})[ \t]+(.*?)[ \t]*#*[ \t]*$", line)
    found === nothing && return nothing
    return length(found.captures[1]) => String(found.captures[2])
end

replace("innerHTML", r"([a-z0-9])([A-Z])" => s"\1 \2")      # "inner HTML"
split("a. b. c", r"(?<=\.)\s"; limit = 2)                   # ["a.", "b. c"]
match(r"(?<year>\d+)-(\d+)?", "in 2026-")                   # RegexMatch("2026-", year="2026", 2=nothing)
```

#### The two ways

**The measures.** [regular-expressions-against-julia.jl](../../probe/regular-expressions-against-julia.jl) runs the engine of [regular-expression-in-own-code.jl](../../probe/regular-expression-in-own-code.jl) in stock Julia, with the checks of the indexes. Julia
v1.14.0-beta2 with PCRE2 10.49, an AMD Ryzen AI Max+ 395, and other sessions beside it. Each time is the least of the rounds in 0.4 s.

| Case | PCRE2, µs | The engine, µs | Machine code, µs | Machine code / PCRE2 |
| --- | --- | --- | --- | --- |
| `occursin(r"^[A-Za-z_][A-Za-z0-9_]*$", "customer_name")` | 0.025 | 0.038 | 0.018 | 0.7 |
| `match` of a heading of Markdown | 0.13 | 0.73 | 0.20 | 1.6 |
| `match` of a date and a time, with 8 groups | 0.14 | 0.32 | 0.19 | 1.4 |
| `match` of an address, with 5 groups | 0.12 | 0.29 | 0.17 | 1.5 |
| the words of a line of Julia code with 74 bytes | 0.91 | 2.3 | 1.2 | 1.3 |
| the escape sequences in 100 kB of a terminal, 5,400 matches | 202 | 287 | 203 | 1.0 |
| `r"sleeps"i` in 100 kB, 1,500 matches | 94 | 115 | 86 | 0.9 |
| `\s+` in 100 kB, 21,000 matches | 1,000 | 1,050 | 791 | 0.8 |
| `zebra`, which is not in the 100 kB | 1.5 | 6.8 | 6.8 | 4.4 |
| `the.*zebra`, which is not in the 100 kB | 37 | 6.8 | 6.8 | 0.2 |
| the first use of a pattern: `\s+`; the pattern with seven groups | 2.6; 16 | 0.24; 5.0 | none | |

The column of the machine code comes from [regular-expressions-as-machine-code.jl](../../probe/regular-expressions-as-machine-code.jl): each pattern becomes functions of Julia. It gave the result of Julia for 69,000 texts with 115 patterns of the editor, and for `eachmatch` in
20,877 texts. **The price is the machine code of each literal:** 268 kB for the 115 patterns, 1.7 kB for the middle one, and 12 kB for the largest, a date with 8 groups. Both columns first ask `memmem` whether a long text contains the fixed text that each match has. Before this,
`zebra` needed 14.3 µs.

PCRE2 makes machine code for each pattern (its JIT), and Julia uses it. **PCRE2 without this machine code is no way as Julia calls it:** each call of `match` tests all bytes behind its place. So `eachmatch` over the 100 kB of a terminal took 69 ms, and 0.20 ms with
the machine code.

| | The own engine | PCRE2 inside of `giulia` |
| --- | --- | --- |
| the results for the editor | equal to Julia for each of the 105 patterns | those of Julia |
| the forms that a person types in the find bar | all of the lists above, and `\1`, `(?>…)`, `*+`, `(?i:…)`, `[[:alpha:]]`. Another form is an error with a clear text. | all |
| the size of an executable | an estimate: 60 kB of code and 10 kB of tables, and nothing for a program without a pattern. Julia made 25 kB for the search and 35 kB for the read of a pattern. | 656 kB more with the machine code of PCRE2, 390 kB without it. The run process of today has 318 kB. |
| the source | code of Giulia | a download of PCRE2 10.49 by the word of the owner, about 30 files of C, with its BSD notice |
| the memory | arrays of the program | `malloc` for each pattern, a table in each process that finds it again, and a rule when to free it |
| the end of a run by its time limit | as for each other code | can come in the middle of a `malloc`, so the run process must close this moment |
| `explain`, a profile, the facts `no_outside_effect` and `ends` | work, because the engine is a program. The limit of its steps is a measure for `ends`. | stop at the C function |
| the work | about 2,000 lines of the library for the engine, where the probe has 900, and the table from a script | the calls in C, the build of the 30 files, and a second small run process, or each executable grows |
| the work for both ways | the literal in the compiler, and the functions `match`, `eachmatch`, `replace` and the others: about 300 lines, an estimate | the same |

**Two other ways, rejected:**

- **The file `libpcre2-8.so` of the system.** Ubuntu 26.04 has the version 10.46, and Julia has 10.49. So a result depends on the machine. The owner rejected utf8proc for this reason
  ([decision 56](../../documentation/design/architecture-decisions.md#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies)).
- **The file `libpcre2-8.a` of Julia,** which is on this computer. The linker refuses it: `relocation R_X86_64_32S against .rodata can not be used when making a PIE object`. `giulia` is such an object.

#### The answers

**1. A literal is a constant without a name.** The program computes `r"[a-z]+"i` at its first use, one time in each process, as
[the computed constants](the-language-takes-more-code-of-julia-as-it-is.md#4-constants) (decision 266, on the branch `computed-constants`). Its method is `Regex("[a-z]+", "i")`. The value has only texts, numbers and arrays, so it can lie in read-only memory. A
search makes its own arrays and writes nothing into the pattern. Two literals with the same text and flags are one constant. So `===` between them gives `true`, and in Julia `false`. `==` is equal.

**2. The edit reports a wrong pattern.** Julia refuses `r"[a-z"` when it reads the file. So the answer of the edit names it:

```
read_name(String): the pattern r"[a-z" is wrong: missing terminating ] for character class at offset 4
```

| When | How | |
| --- | --- | --- |
| in the edit | The edit computes each new literal one time in the process of the tests, with the limits of a test. It keeps the outcome as the result of a test. `giulia build` refuses a program with a wrong literal. | **proposed**; the machine code of point 3 needs this computation in any case |
| in the edit | A function of the compiler reads the pattern. `compiler/` can not use `library/`, so the system then has two readers of patterns. | rejected |
| in the run | The first use throws. An agent then finds the fault only with a test that reaches it. | rejected |

The computation in the edit reads only the literal, so it runs no other code of the program. `Regex(text)` throws in the run, as in Julia.

**3. The library writes a function from the pattern of a literal, and the compiler compiles it as each other function.** The computation of point 2 reads the pattern into its tree. For a right pattern it also gives the text of a method:

```julia
# written from r"^[a-z]+$", by a function of the library
function search_text(text::String, place::Int, state::SearchState)::Int
    place == 1 || return 0
    after = place
    while after <= ncodeunits(text) && 0x61 <= codeunit(text, after) <= 0x7a
        after += 1
    end
    after == place && return 0
    return is_text_end(text, after) ? after : 0
end
```

- **One reader of patterns.** The same function of the library reads a literal at the edit and a `Regex(text)` in the run. `compiler/` knows only that a literal has a method that the program itself writes.
- **One path for the functions.** A `Regex` holds its search as a function. For a literal this is the written method, and for `Regex(text)` it is the engine, which goes through the steps. So `match`, `replace`, `split` and the
  others ask nothing about the origin of a pattern.
- **The interpreter decides at each limit.** A written method counts its steps, and the depth of its calls in a repeat of a group such as `(a|b)+`. At a limit it gives up, and the engine repeats the search from its start. So a long text
  needs no deep stack, and the error text of the step limit has one source. A pattern whose method is too large, such as `(ab|c){1000}`, has no written method.
- **The key of a written method** is the text of the pattern, its flags, and the versions of the library functions that wrote it. So a change of these functions writes and compiles the methods again, and no other edit does.
- **What each literal costs:** 1.7 kB of machine code for the middle pattern of the editor, and 268 kB for all 115. An executable has only the literals of its own methods.
- **Both ways must give one result, and a test checks it.** The comparisons run each random pattern and text with the engine and with the written method. Each difference between the two is a fault, also when one of them is equal to Julia.
- **The functions that read a pattern and write a method use no literal themselves,** because its method needs them. The edit reports such a circle.
- **It fits to [decision 11](../../documentation/design/architecture-decisions.md#11-no-global-state-and-no-macros-for-now).** That decision has no macros in the program that uses them, because a macro that calls a function must wait for each macro that can add a method to it. Here
  the order is known: only the functions of the library that read a pattern run at the edit, and they use no literal.
- **Rejected: wait for the macros.** In Julia, `r"…"` is a macro. The plan [the macros are a program of their own](the-macros-are-a-program-of-their-own.md) has only its probe. When the macros exist, `r"…"` can be one of them, and the function that writes the method stays.
- **Rejected: a reader of patterns in the compiler.** `compiler/` can not use `library/`, so the system then has two readers.

**4. All is code of the library.** Only `memchr` and `memmem` are calls of C, as in `occursin` of today. They say whether a text contains the characters that each match needs. They can not give the place, because a program can not
give C the address of a place in a text. So the engine finds a place with a loop over the bytes.

| Part | What it has |
| --- | --- |
| the compiler | the literals `r"…"` with their flags and `s"…"` in the reader and in the printer, and the constant |
| `library/pattern.gl` | `Regex(text, flags)`, which reads the text into a tree and writes the steps of the search into an array of numbers |
| `library/match.gl` | the search, which keeps the ways that are left in an array, so a long text needs no deep stack; `match`, `eachmatch`, `occursin`, `RegexMatch` with `m[1]`, `m["name"]` and `keys`, and the print of both types |
| `library/search.gl` | the function that writes the method of a literal from the tree of its pattern |
| the groups of today | the pattern as one more kind of argument of `replace`, `split`, `findfirst`, `findnext`, `findall`, `count`, `startswith` and `endswith` |
| the run process | nothing |

A search in a `SubString` reads the bytes in their place, and the match gives parts of the first text, as in Julia. `replace` makes no `RegexMatch` for a pair without `\1`.

**5. An executable has the engine only when its program uses it,** as each other function of the library. It needs no file beside it.

**6. What is equal to stock Julia.**

- **Equal:** the match, the groups, the places, the text of a wrong pattern with its offset, the type `ErrorException`, the print, and the flags `i`, `m`, `s` and `x`. Two places of the editor show the text of the error to a person.
- **The classes of characters come from the answers of the regular expressions of stock Julia.** A script writes a table of the classes with 12 kB, and one of the cases with 2 kB. The second one has the 27 groups of three or four letters that are equal
  without the case, such as `Σ`, `σ` and `ς`. *Found:* `isletter` of Julia knows 12,500 letters more than `\w`, because PCRE2 10.49 has an older
  Unicode. So the engine can not use the table of `isletter`.
- **An error, and never a wrong result,** for a form that the engine does not have: a recursion `(?R)`, `(?(1)…)`, `(*SKIP)`, `\K`, `\X`, `\G`, `\p{…}`, `(?|…)`, a reference inside of its own group, such as `(a\1|b)+`,
  and `(?<=a+)` with a length that is not fixed. The text says ``Giulia has no `\K` in a pattern``.
- **The limit of the steps.** PCRE2 stops a search after 10,000,000 steps with `PCRE.exec error: match limit exceeded`. The engine has the same limit and text, but it counts other steps. So a pattern with very many ways can stop in one of the two only.
- **Where the engine gives another result than Julia.** *Changed in part 4.5.1:* the first design copied the fault with `\R`. The library gives the match in each of these cases, because a lost match helps nobody:

  | Case | Julia | Giulia |
  | --- | --- | --- |
  | `.+\R` in `"ab\r"` | `nothing`. PCRE2 takes `.` and `\R` as two sets without a common character, so a repeat of one directly before the other gives no character back. Its option `NO_AUTO_POSSESS` stops this. | the match |
  | `(ab\|b)\w{2}` in `xbcd`, also with `\S{2}`, `\D{2}` and `\W{2}` | `nothing`. This is a fault in the machine code that PCRE2 10.49 makes. PCRE2 without its machine code gives `bcd`. | `bcd` |
  | `(a\|b)+c` in a very long text | the error `JIT stack limit reached` | the match |
  | `eachmatch` in a text with wrong bytes, after an empty match | goes on behind the next wrong byte and loses the matches before it | gives these matches |
  | a pattern with two faults, such as `[\w-\y]` | names one of them | can name the other one |

- **Texts with bytes that are no character:** `match`, also in a part of a text and from a place, gives the result of Julia. A match starts at no byte from the middle of a character at the start of the text, and after a wrong byte at no place before the next character.

**7. A test needs nothing new.** The engine reads only its arguments and its tables, and it has no clock, no address and no file. So the store keeps the result of a test, and it holds on each machine. The step limit counts steps and no time,
so a test that reaches it always ends in the same way.

#### What the probe showed, and what it did not show

| The comparison with stock Julia on 2026-12-27, seed 11 | Texts | Other results |
| --- | --- | --- |
| the patterns of the editor and of its builder, and four that the run makes: 119 | 238,000, of which 112,888 have a match | 0 |
| 95,967 random patterns, 10 texts for each | 959,670 | 73 |

- **The 73 other results** have four causes: 26 come from the fault of PCRE2 with `\R`, 25 have bytes that are no character, 13 come from the limit of the steps, and 9 from one pattern form with a reference inside of its own group.
- **Of the 4,032 wrong patterns that both refuse,** 3,978 have the same text and the same offset in both. The others are forms that the engine does not have, such as `(?[a-z])`.
- **A fault of the probe in `eachmatch`,** found on 2026-12-27 after this table: PCRE2 looks for another way when an empty match is not allowed, and the probe gave up. So `eachmatch(r"a*?", "aaa")` lost the matches `"a"`. The comparison above has only `match`.
  In 20,877 texts for the patterns of the editor, `eachmatch` gave the result of Julia. The library asks at the end of the pattern whether the match can be empty.
- **A second run with the option `NO_AUTO_POSSESS`** of PCRE2 has no other result with `\R`, but for texts with wrong bytes. This shows the cause of the first group.

- **Not shown:** the times and the size in Giulia. The probe is code of Julia, and it uses a `Dict`, `parse` and three small regular expressions of Julia to read a pattern. The library needs own loops for them.
- **Not shown:** `\p{…}`, the flag `a`, and patterns with more than 1,000 groups.

#### The parts

The number of the parts is fixed. Each one ends with its tests green, the documents up to date, and one commit or more.

- [x] **Part 4.5.1: the engine and `Regex(text)`.** `library/pattern.gl`, `library/match.gl` and the tables. *Done when* both comparisons of the library give no difference for the 105 patterns with 1,000 texts each, and for 100,000 random patterns only the
  differences that this design names. *Needs* nothing that is open. **Built on 2026-12-27 on the branch `regular-expressions-design`** ([what it gave](#what-part-451-gave)).
- [ ] **Part 4.5.2: the literals.** `r"…"` and `s"…"` in both readers and the printer, the constant, and the report of the edit. *Done when* the comparison `reader` has random literals, and an edit with each wrong pattern of the test gives the text of Julia. *Needs* `computed-constants` on `main`.
- [ ] **Part 4.5.3: the functions for texts, and the measures.** `replace`, `split`, `findall` and the others with a pattern. *Done when* the converter writes the 119 methods that have only this cause, and this plan has the times and the size in Giulia. The limits are 10 times the
  time of PCRE2 for each case of the table above, and 150 kB for the engine in an executable. Part 4.5.1 passed both, and [the owner accepted its two values](#the-answers-of-the-owner). **If a value gets larger than these two, the plan stops for a decision of the owner.**
  **The library is built on 2026-12-27 on the branch `regular-expressions-texts`** ([what it gave](#what-part-453-gave)). The converter is still open, and the land needs the word of the owner.

- [ ] **Part 4.5.4: the machine code of the literals.** `library/search.gl`, the written method of a literal, and its limits. *Done when* the comparisons of part 4.5.1 run each pattern a second time with its written method and give the same
  results, an edit of a method without a new literal writes nothing, and this plan has the times of the table and the bytes for each literal in Giulia. *Needs* part 4.5.3, because the editor needs the results before the speed.

##### What part 4.5.1 gave

| The comparison in Giulia, on 2026-12-27 | Patterns | Compared answers | Other results |
| --- | --- | --- | --- |
| random patterns, 36 rounds from the seed 1000 | 108,000, of which 5,828 are wrong in both and 1,495 have a form that Giulia does not have | 1,711,509, of which 1,175,627 have a match | 0 |
| patterns of the editor, against `Regex` of Julia as it is | 100 | 1,002 texts for each pattern | 0 |

9 answers stopped at the limit of the steps, and one wrong pattern named the other one of its two faults. The comparison `library` had no difference in 232,500 calls.

- **The library in Giulia needs 1.0 to 1.6 times the time of the same code in stock Julia,** and 0.2 to 11 times that of PCRE2. The heading passes the limit of 10 of part 4.5.3, and the owner accepted it. The machine code of the literals gave 0.20 µs for it in the probe. Each number is the
  least one of many runs, because another job on the same core makes all times 1.6 times as large.

  | Case | PCRE2 with its machine code in Julia, µs | the library in stock Julia, µs | the library in Giulia, µs | Giulia / PCRE2 |
  | --- | --- | --- | --- | --- |
  | `occursin(r"^[A-Za-z_][A-Za-z0-9_]*$", "customer_name")` | 0.026 | 0.042 | 0.067 | 2.6 |
  | `match` of a heading of Markdown | 0.13 | 1.19 | 1.45 | 11 |
  | `match` of a date and a time with 8 groups | 0.13 | 0.45 | 0.48 | 3.6 |
  | `match` of an address with 5 groups | 0.12 | 0.36 | 0.37 | 3.1 |
  | the words of a line of Julia code | 0.90 | 2.6 | 2.7 | 3.0 |
  | the escape sequences in 100 kB, 5,400 matches | 204 | 420 | 588 | 2.9 |
  | `sleeps` in any case in 100 kB, 1,500 matches | 97 | 169 | 232 | 2.4 |
  | `\s+` in 100 kB, 21,000 matches | 1,020 | 1,370 | 1,960 | 1.9 |
  | `zebra`, which is not there, in 100 kB | 1.6 | 7.0 | 6.8 | 4.3 |
  | `the.*zebra`, which is not there, in 100 kB | 33 | 7.0 | 6.8 | 0.2 |
  | make `\s+` | | 0.44 | 0.53 | |

- **The engine adds 162 kB to an executable.** A program that prints `occursin(Regex(arguments[2]), arguments[1])` has 486 kB and 281 functions, and a program that prints its argument has 324 kB and 4 functions. The difference is the same with `--small` and at the safety
  level 0. The two tables are 14 kB of it. This is 12 kB more than the limit of part 4.5.3, and the owner accepted it.
  With `names-in-evaluate`, the same program has 503 kB, and the engine is 160 kB of it. The other 11 kB come from the new methods of `show` and `write` for commands, pipes and processes.

- **The comparison is the kind `patterns`** of `run-comparisons.jl`, and [PatternTest.jl](../../test/PatternTest.jl) is its short form. A random pattern draws the texts that it can find, so two of three searches have a match.
- **The oracle is PCRE2 without three of its parts:** its machine code, `NO_AUTO_POSSESS` and `NO_DOTSTAR_ANCHOR`. Each of them changes a result. The patterns of the editor and the wrong patterns run against `Regex` of Julia as it is.
- *Found:* **the compiler refuses seven usual forms, because a group can be `nothing`.** Stock Julia takes them. For a group without a match, it throws a `MethodError` in four of them: `parse(Int, found[2])`, `tryparse(Int, found[2])`, `found[2] * "x"` and `String[found[2]]`.
  In the other three, it writes the text `nothing`: `"a $(found[2])"`, `string(found[2])` and `join(found.captures, ",")`. [Part 4.5.3](#what-part-453-gave) has the answer for both kinds.
- *Found:* **an early end inside of a part that keeps its ways** gave a match without its last letter for `(\S{0,2}){1,3}(\.|.)*+b`. Such an end now stops the whole search, and the test has this pattern.
- *Found:* **a tuple as the state of `iterate` made each loop over a value of an open type an error,** because the selection of a method by the types in a tuple is not in the language yet. The session of the branch `editor-functions` found it. The state is the struct `MatchState`,
  and `LibraryFunctionTest` has a loop over such a value with the whole library.

##### What part 4.5.3 gave

`findfirst`, `findnext`, `findall`, `count`, `startswith`, `endswith`, `chopprefix`, `chopsuffix`, `split` and `eachsplit` with a pattern stand in `library/match.gl`. `replace` with a pattern, `SubstitutionString` and `unescape_string` stand in the new group `library/replacement.gl`.

- **One search object goes through the whole text.** `PatternSearch` holds the pattern, the text, and the limits of a search: only at this place, no empty match here, the end of the match there. So `replace` makes no `RegexMatch`, and it reads the groups from the places
  of the last match.
- **`library/search.gl` does not know the type `Regex`.** `replace` asks `make_finder` what finds a pattern, and `library/replacement.gl` has the method for a `Regex`. So a program with `replace("a", "b" => "c")` has nothing of the engine.
- **The comparison `patterns` has a second part** for these functions: 1,500 random patterns gave 26,415 answers in Giulia, each one of up to nine results, and 0 differences. The same code in stock Julia gave 0 differences in 421,588 results of 3,963 patterns.
- *Found:* **PCRE2 can reach the limit of the steps where the library gives the right answer.** The first try to land was red for this reason: seed 1005 of the comparison had `(?:(?:\w)+)*\R\s\Qa.b\E` and a text of 75 letters. The text has no line end, so `nothing` is right,
  and PCRE2 stops with `match limit exceeded` from 24 letters on. The comparison took such a stop only from the library. It now looks at each result of an answer alone: a result can differ only when it is this error in one of the two.
  With this rule, the seeds 1000 to 1031 gave 0 differences in 2,083,756 answers, and 44 answers have the error in only one of the two.
- **The times,** the least one of three runs by turns on one core:

  | Case | stock Julia with PCRE2, µs | Giulia, µs | Giulia / Julia |
  | --- | --- | --- | --- |
  | `replace(text, r"\s*\R\s*" => " ")`, three lines | 0.24 | 0.46 | 1.9 |
  | `replace("camelCaseNameOfTheType", r"(?<=[a-z0-9])(?=[A-Z])" => " ")` | 0.23 | 0.98 | 4.4 |
  | `replace("HTTPServerName and XMLReader", r"([A-Z]+)([A-Z][a-z])" => s"\1 \2")` | 0.28 | 0.72 | 2.5 |
  | `replace` of `\s+` in 100 kB, 21,000 matches | 886 | 1,082 | 1.2 |
  | `replace` of two words by `\2 \1` in 100 kB | 1,127 | 2,794 | 2.5 |
  | `split("one, two; three,four;five", r"[,;]\s*")` | 0.21 | 0.28 | 1.4 |
  | `split` at `\s+` in 100 kB | 1,032 | 1,148 | 1.1 |
  | `findall` of `\w+` in 100 kB | 757 | 716 | 0.9 |
  | `startswith("name = 12", r"\w+ =")` | 0.075 | 0.059 | 0.8 |

- **The size:** the program of part 4.5.1 with `occursin` gets 2.9 kB more. A program with `replace` and a pattern has 96 kB more than one with `replace` and a text, and `SubstitutionString` adds 12 kB.
- **`parse` takes no part of a text,** and a constant can not hold a tuple. Both are limits of the language that this part met. The library copies the digits of a group, and the tuple stands in its function.
- **The four forms that can throw** need `String(found[2])`: `parse(Int, String(found[2]))`, `tryparse(Int, String(found[2]))` and `String[String(found[2])]`. A run of each one gave the value of Julia, and a `MethodError` for a group without a match, as in Julia. So the converter can write it
  without a visible difference. `found[2]::SubString{String}` is not enough, because `parse` needs a `String`. Giulia has no `*` for two texts, so the fourth form becomes `string(String(found[2]), "x")`. The compiler keeps its rule that a call needs a method for each possible value,
  because this rule finds real faults. *Rejected:* a call that throws in the run when the group is `nothing`.
- *Found:* **the three forms that write `nothing` are a fault of the compiler, fault 234,** and they need no change of a program. The compiler makes a method of `print` or `show` for a union. The checker then uses a rule on it that is only for the methods of a program: an argument has an exact
  type when a type of the union is below `Number`, `Real`, `AbstractString` or `AbstractChar`. No pattern is necessary: `string(money)` with a `Union{Nothing,Money}` is refused when `Money <: Number`, and it works without this type above `Money`. The rule must hold only for a method that a
  program writes. The repair is on `main` since 2026-12-27 (e0415afe6, with the second bundle): the rule holds only for a method that a program writes. It reached these methods of the compiler, and `SmallFormTest` has each kind:
  - `show`, `print` and `showerror` of a value of a union;
  - `print` of more than one value, when one is a `Money` and another one has an open type, and `print(target, money)`, when only the run knows whether `target` is an `IO`;
  - `hash(value)` with one value of a union.

  `==`, `isequal`, `isless` and the operators have no such method, because the compiler makes it either for exact types or for `(Any, Any)`.
- **`eachsplit` with a pattern** gives the `SplitIterator` of `library/eachsplit.gl`, which finds each separator with `findnext`. The comparison has it beside `split`.

**The patterns that come first** are the 17 that the start of the whole editor, YAML, JSON, RST and Mermaid need. The session that builds the whole editor named them on 2026-12-27, and the comparison above has each of them. Until the engine exists, the converter puts a small function in the
place of each one (`tool/converter/rule/LinePatterns.jl` and `FormatReplacements.gl` on the branch `whole-executable` of projectured-julia). Part 4.5.3 takes away these functions.

**The start of a program builds no table.** The tables of the classes are texts in the program, as `LETTER_BORDERS` of today. The program makes a pattern at its first use, which took 0.2 to 5 µs in the probe.

`f.(items)` and the matrices stay in part 4.5, and they get designs of their own.

#### The answers of the owner

**The owner, 2026-12-27:** "yes to all three, land and push it when all tests pass". The three questions were:

1. **Is an executable with 162 kB for the engine good enough, and 11 times the time of PCRE2 for the slowest case?** The limits of this plan were 150 kB and 10 times. *Yes.*
2. **Is an error with a clear text enough for the rare forms that a person can type,** such as a recursion or `\p{Greek}`? *Yes.* A form comes in when a program needs it.
3. **Does the edit compute each new literal one time?** *Yes.* It reports a wrong pattern, and it writes the method for the machine code.

The land and the push are those of part 4.5.1, on the branch `regular-expressions-design`.

### How part 4.1 is built

[SmallFormTest.jl](../../test/SmallFormTest.jl) runs a program of 667 lines, 152 calls, and compares each result with stock Julia, with and without the copies of small functions. The random programs of the comparison
`language` have the new forms too: 160 of them, with 960 calls, gave no difference. 21,500 random texts in one or in three quotes gave the same tree in both readers, and the same tree again after a print.

**The points that the design left open. All of them are decisions of the assistant:**

- **A character takes a number as a text does:** `'\x41'`, `'\u00e9'` and `'\U1F600'`. The editor has two lines with it. `\e` (11 lines) and `\0` (14 lines) stay out, because the design does not name them. The converter
  can write `\x1b` for `\e`. A text with the character 0 needs a table of names that can hold this byte.
- **A line with only spaces counts for the common spaces** of `"""…"""`. The text of the manual of Julia says that it does not, and the parser of Julia 1.14 counts it. A random text found this. Giulia does what the parser does.
- **The note of a text holds it without its common spaces.** So a text that moves to another place gets the spaces of this place, and its bytes stay the same
  ([decision 39](../../documentation/design/architecture-decisions.md#39-a-comment-stands-beside-the-tree)).
- **`Item[a, b]` and `values[index]` are one node of the parser,** because only the program knows whether a name is a type. The checker makes the array from it.
- **`end` is a node of its own** that reads the array again. An array that is no variable gets a variable without a name, so `make_values()[end]` calls the function one time. An `end` in a closure that stands
  in the index itself is not in the language. A closure can use `end` in an index of its own.
- **An element without a value is the address 0,** and each read of an address from an array checks it ([decision 153](../../documentation/design/architecture-decisions.md#153-an-element-without-a-value-is-the-address-0-and-each-read-of-an-address-checks-it)).
  This costs 2.1 % more bytes of machine code for the compiler. A method that reads a text or an array from an array is not known to throw nothing any more.
- **The compiler knows the eight types above the types of the language by their numbers,** so `is_abstract_type`, `has_type` and `find_supertypes` ask no question about them. An `evaluate` computes its questions in a
  copy of the holder, so each one computed the trees of `Signed`, `Integer`, `Real` and `Number` again, and needed 5.7 % more instructions. Now it needs 3.3 % more, for the descriptions of the four types.
- **A program has the descriptions of the types above its types.** An executable that uses `String` and `UInt8` has five more of them: `AbstractString`, `Unsigned`, `Integer`, `Real` and `Number`.
- **`pop!` checks the element before it takes it away,** so the array keeps its length after an `UndefRefError`, as in Julia.

**What the tests found in the first text of the change:** the rule of the common spaces, `pop!`, a new array with a struct in its type that a new name of the struct did not reach, and `y[1, 2] = x`, which the reader took.

**The merge with the closures and the operations of a struct, 2026-12-22.** An index of a struct calls its method of `Base.getindex`, so the number of the variable that `end` needs is now the name of the index node, because
the node already has the called method as its target. `end` in an index of a struct is an error with a text of its own. The reader takes an index with more than one part, and the checker says that an array has one. The
small forms work in closures: `Function[f, g]`, `Vector{Function}(undef, 2)`, `end` in a closure, and a closure that keeps the number of a loop with a step.
`SmallFormTest` compares them with Julia.

**What the random programs found after this merge, 2026-12-23.** The programs of the operations compare structs, and those of this part put structs below `Number` and the other types. The two together
showed a fault: `S3(1) == 1` with `S3 <: AbstractFloat` was `false` in Giulia, and it stops in Julia. Julia has methods of its own for the types below `Number`, `Real`, `AbstractString` and `AbstractChar`. Two rules of
the checker follow, both decisions of the assistant:

- **A comparison without an own method is an error where the method of Julia stops,** or where it changes a value: `S1(1) == true` is `true` in Julia, because Julia makes an `S1` from the `Bool`.
- **An own method for such a struct has an exact type or an abstract type of the program for each argument.** `Base.:(-)(a::Money, b)` has no winner in Julia for `Money(1) - 1`, because Julia has
  `-(::Number, ::Number)`. A run of Julia with 10 own methods showed which ones win. A union can win there, but its rule has exceptions, so the checker refuses each union.

[language.md](../../documentation/package/compiler/language.md#the-own-methods-of-an-operation) has both rules. The random programs follow them, and 48 rounds of the comparison `language` show no difference.

**The merge with the tuples, the weak references and the calls with keywords, 2026-12-23.** The small forms and the tuples meet in five places. The decisions are of the assistant:

- **`end` in the index of a tuple is the written count of its parts.** The checker knows the count, so `pair[end]` has the exact type of the last part, as `pair[2]` has.
- **`T[a, b]` takes a tuple type as `T`,** such as `Tuple{Int,Any}[(1, "a"), (2, 3)]`. It converts no parts, because no place of the language converts the parts of a tuple. So `Tuple{UInt8,Int}[(1, 2)]` is an error
  of the edit.
- **An element of `Vector{Tuple{String,Int}}(undef, 2)` has no value** when its first address is 0. The same rule holds for a struct. A part or a field of a union, such as `Union{Nothing,Int}`, counts as an
  address too, so such an element throws an `UndefRefError` as in Julia.
- **`a, b = values` checks each element that it reads,** and a part of a tuple that is no element of an array needs no check. So the fact "throws nothing" holds for more functions.
- **`pop!` reads the element before it makes the array shorter.** An `UndefRefError` then leaves the array as it was.

`run_tuples` and four more functions of [SmallFormProgram.gl](../../test/SmallFormProgram.gl) compare these rules with Julia.

**What the random programs found after this merge.** Three faults were in this part, and one comes from the branch `waiting-calls`:

- **A keyword counted as an argument** in the check of an own method for a struct below `Number`. So `Base.round(a::Money; digits)` got an error for `digits`, although a keyword selects no method.
- **The reader did not end** for a `"""…"""` before a new line in parentheses, as in `f("""a"""` with `, x)` in the next line. The node of the text had the new line too.
- **The printer had no place for a new line** after `undef,` in a long line.
- **The table of the calls that waited did not know the frame of some functions,** or the server refused their code. LLVM gives a frame an alignment of its own when it keeps a register of 32 or 64 bytes over a call,
  and the function then has a frame pointer. The attribute `"no-realign-stack"` forbids it ([machine-code.md](../../documentation/package/compiler/machine-code.md)). Decision of the assistant.

The comparisons themselves got seven corrections, for forms that they judged wrongly. 65 rounds of `language`, 120 of `printer` and 192 of `reader` ran, and each round with a difference passes after its correction.
One difference stayed: the reader took `x,` with `= value` in the next line, which Julia refuses. The correction of `plain-tuples` (4e4de0e0) came with the next merge.

**The merge with the type parameters and the scoped values, 2026-12-23.** The checker does not know type parameters yet, so the two parts meet in the reader and in the messages. The decisions are of the assistant:

- **`Vector{T}(undef, count)` goes through the same check as `Box{Int}(3)`,** so `Vector{<:Item}(undef, 3)` gets the error about a limit in the braces of a call. `T` can be a type parameter there and in `T[a, b]`.
- **A type that the checker refuses is a type before `[…]` too.** So `Box{Int}[a, b]` gets one error, about `Box{Int}`, and not one about an index.
- **The conditions of a method with type parameters have no check,** because their nodes have no types.
- **A call of a method with an error has the type 0,** also in a condition. The compiler stopped at `requires(broken(x)[1] == 1)`, because the new check of an element read this type. It also stopped at
  `requires(Int(broken(x)) == 1)`, and this fault is older than this part. Now each step of the summary accepts the type 0. `CheckerTest` has 15 such conditions.

`run_small_forms` of [ScopedValueTest.jl](../../test/ScopedValueTest.jl) compares a scoped value in an index, in a step, in the count of a new array and with the type `Integer` with Julia.

**The merge with the text from values and `popfirst!`, 2026-12-23.** The decisions are of the assistant:

- **One function reads each text in quotes.** It knows the letters by their numbers and stops at a `$`. So `"\x41$name\u00e9"` has both forms, and `show` gives back each part with such a letter as it is written.
- **A `"""…"""` holds values too** (built on 2026-12-31). A new line in the code of a value starts no line of the text, so its spaces do not count for the common spaces. The printer has a note for the quotes and one for each
  part, and it writes a value in one line. 1,355 random texts have the tree that the parser of Julia gives.
- **`end` in a `$(…)` in an index is the last index,** as in Julia: `values[ncodeunits("$(end)")]`.
- **`popfirst!` checks its element as `pop!` does.** An element without a value throws an `UndefRefError`, and the array keeps it.

`SmallFormProgram.gl` has a function for each of these pairs, and the random texts of `SmallFormTest` have values in them.

**The merge with the restrictions, 2026-12-23.** A value in `T[a, b]` with an open type `T` gets a box, so it breaks the word `exact_types`: `Any[text, count]` does, and `Int[count, true]` does not. The last part of a
tuple, `pair[end]`, and an array with elements without a value keep the word. `QuestionTest` compares these cases with the machine code. The printer put `f(1, 2)["$name"]` into one line that was longer than the limit. It
now breaks the line in the call before the bracket.

**The exact measures, 2026-12-23.** The run of f7ff06e1 has 23 rows that are worse than the records of `text-with-values` by more than their step. Each one is inside its bound and has a new record. The largest are the round of
the compiler in `CompilerRounds` and the program `Bodies` with 6.6 %, the machine code and the first build of the compiler with 6.3 %, its size with 5.6 % and the seed with 5.1 %. The compiler on its own source costs 4.1 %
more, and on the same source as before, that of `2bb1785`, 2.0 % more. `evaluate` costs 2.9 % and 3.0 % more, and each other row at most 3.6 %. The compiler has 49 functions more, and a read of an element of an array checks
that the element has a value.
**The bounds that the owner approved on 2026-12-22:** up to 7 % for `Bodies` and for the size, the builds and the speed of the compiler, up to 4 % for `evaluate`, and up to 3 % for each other row. A row
that is worse than its bound after the last merge needs the word of the owner again.

**A new seed is necessary with the land.** The new check changes the code of most functions of the compiler, so a clone compiles itself one time more with the old seed. `CloneTest` then needs 13.2 % of the budget, against 7.2 %
before, and a file has at most 13 %. The clone itself becomes stable.

### What part 5.1 found

The library is in the folder [library/](../../library/), with 29 functions of Julia in 54 methods. [library.md](../../documentation/package/library/library.md) describes it. `giulia load` brings it from a clone
with 784 commits into a new store in 0.95 s. The comparison `library` made
50,000 random calls of each method, 2,700,000 in total, and no result differs from Julia. 23,046 results were a `NaN` with other bits than in Julia, which decision 9 allows. The arguments reach each line of the library but one:
the error for a character whose bytes are not the UTF-8 of its code point, which has a test of its own.

**Three functions more than the table:** `prevind`, which the editor calls in 34 places, `thisind`, which `nextind` and `prevind` need, and `textwidth`, which `lpad` and `rpad` need.

**The functions of the table that are not in it:**

| Function | Places in the editor | It waits for |
|---|---|---|
| `strip`, `rstrip`, `split` | 202, 47, 144 | a part of a text, `SubString`: part 4.2 |
| `replace` | 78 | `a => b`, a pair, which needs the type parameters |
| `divrem` | 10 | the plain tuples: part 6.1 of step 2 |

**Kinds of values that are missing:** `floor(Int, number)` and `ceil(Int, number)` (27 and 33 places, they need a type as an argument), `max` and `min` of four values (3 places), an `Int` together with a `Float64`,
`join` of a list that has other values than texts, and `lpad` and `rpad` of a number, such as `lpad(minutes, 2, '0')`. The last one waits for `string` of a number. The compiler names the methods that exist, so none of them gives a wrong result.

**The classes, the cases and the widths of characters are tables of our own. The owner decided this on 2026-12-22.** Julia has them from its own copy of the C library utf8proc, with the version 18 of Unicode. The plan said
before that Giulia calls this library too. That does not work: this machine does not have it, and the package of its system has the version 2.10 of utf8proc with an older Unicode. So the result of a program would depend on the
machine, and each executable would need the library.

- **The tables** are five texts of 18 KB together, in the group `library/character.gl` of their own, so an agent that reads the functions for texts does not get them. `test/make-character-tables.jl` writes them from the
  functions of Julia.
- **The proof:** the test compares each number up to 2,097,151 with Julia, also those above the last code point. All of them were equal at the first run.
- **A new version of Julia** that knows more characters makes the test fail, and the script writes the tables again.

**What the comparison found in the first text of the library:** `nextind` with a very large count must stop at the largest `Int`, and `ceil(-0.5)` is `-0.0`.

**The random programs found a fault of the compiler,** in 1 of 960 calls. A default value calls a function `large`, and the body calls a small function that also calls `large`. The check of the method notes the slot of
`large`, but the code of the body has no caller for it. The copy of the small function then calls a function that the module does not have, and LLVM refuses the text. No function of the library is needed for this:

```julia
function small(x::Int)
    return large(x) + 1          # `large` has more than 20 nodes, so it is not copied
end

function draw(size::Int = large(1))
    return small(size)
end
```

The branch `open-types-proof` brought the correction to `main` on 2026-12-22, in `finish_module!` and `add_function!`. With it, the same rounds have no difference. This part changes nothing in the compiler.

**The random programs that call the library have open types too.** A call in them can stop because two methods fit and neither wins, where Julia finds a winner. The comparison `library` counts such a call as a
`no_winner`, as the comparison `language` does, and not as a difference.

**The checks before the land, 2026-12-22, on the merge with `main` 81749ef.** Three runs of all 45 test files passed each check. They needed 110.1 %, 100.2 % and 99.8 % of the budget. The first run also built
machine code again, and other test jobs ran beside the second and the third one. `LibraryFunctionTest` needs 1.9 %. The short comparisons `library` (1,080,000 calls), `language`, `memory`, `printer`, `executables`
and `instances` gave no difference, and each rule of the exact measures holds.

**A small merge brings a function without what it calls today.** `giulia merge library main --only startswith` brings `startswith` alone, and the errors name what is missing. This section showed the command as if it brought all.
[Step 3 of the small merge](a-merge-brings-single-definitions.md#4-the-steps) gives the option for it.

**The time** of a call beside Julia ([library-times.jl](../../probe/library-times.jl)), on a machine with other work, with the best of about 60 ms for each number:

| Call | Time of Julia | Giulia against Julia |
|---|---|---|
| the numbers, `isempty`, `isdigit`, `thisind`, `nextind`, `prevind` | 1 to 29 ns | 0.3 to 1.3; `ceil` 1.6 |
| `startswith` with a text of 10 / 10,000 bytes | 4.9 / 107 to 115 ns | 1.9 / 1.0 to 1.1 |
| `endswith` with a text of 10 / 10,000 bytes | 4.0 / 112 to 123 ns | 2.6 / 40 to 43 |
| `occursin` with a text of 10 / 10,000 bytes | 9.5 / 6,818 ns | 2.2 / 0.4 |
| `join` of 10 / 10,000 texts | 0.12 to 0.19 / 75 to 130 us | 1.0 to 1.5 / 1.7 to 2.3 |
| `repeat` of a text, 10 / 10,000 times | 17 ns / 10 us | 2.5 to 2.8 / 1.9 to 2.2 |
| `repeat` of a character, 10 / 10,000 times | 9 ns / 0.13 us | 6.4 / 112 to 123 |
| `isletter`, `lowercase`, `uppercase` of a character, ASCII / other | 1.7 to 4.5 / 7.8 to 9.7 ns | 0.4 to 1.0 / 3.0 to 4.0 |
| `textwidth` of a character, ASCII / other | 1.9 / 6.4 ns | 0.9 / 8.6 |
| `lowercase` and `uppercase` of a text with 10 / 10,000 characters | 75 to 115 ns / 33 to 59 us | 1.0 to 1.5 / 2.1 to 3.2 |
| `textwidth` of a text with 10 / 10,000 characters | 15 ns / 15 us | 8.7 / 9.7 |
| `lpad` and `rpad` to 10 / 10,000 columns | 16 to 29 ns / 0.3 to 12 us | 4.8 to 12 / 1.8 to 86 |

- **A character that is not of ASCII** needs a search in a table with up to 11 steps, and `textwidth` needs two. Julia reads its place in a table directly.
- **`join`, `repeat`, `lpad`, `rpad` and the case of a text** write one byte after the other into a list that grows, and `String` needs a copy of it. `Vector{UInt8}(undef, n)` of part 4.1 removes both.
- **`endswith`** compares one byte after the other, because the language can not give C an address inside of a text. `startswith` uses `memcmp`. The limit of 1.5 belongs to measure 4 of step 6.

### What the first half of part 5.2 found

**40 functions of the three groups give the results of Julia.** They are the 39 of the table above, and `isempty` for each collection. Their text is in [probe/library-of-arrays/](../../probe/library-of-arrays/), in the
form of the language that the plans give: type parameters, closures and ranges. `library/` can hold only definitions that Giulia accepts, so they move there when it does.
[library-of-arrays.jl](../../probe/library-of-arrays.jl) runs them in stock Julia beside the functions of Julia, with 111 kinds of calls:

| | Result |
|---|---|
| calls that differ from Julia | 0 of 3,330,000, with the seeds 1, 2 and 3 |
| calls that throw in Julia | 267,819 |
| lines that no argument reached | 2, the errors for two kinds that are missing |
| faults that the comparison found, of 12 that we put into the text | 12. The first form of the comparison missed 2, because a list with exactly 16 or 1,024 items almost never came up. |

Equal means the type and the bits of the result, the exception, the changes of the arguments, the list that is also the result, and the calls of a given function in their order.

**A form for each need of the editor.** A count of its calls with the parser of Julia chose the kinds of values. `resize!` only makes a list shorter, as in all 6 places. `something` takes one to four values, and a `Some`.

**The order of the additions of `sum(f, items)` with 16 floats or more** (decision 13). Julia has no rule for it: LLVM decides for each function `f`. Of 100 lists for each `f`, so many had the sum of
only one order ([library-of-arrays-times.jl](../../probe/library-of-arrays-times.jl)):

| `f` | One after the other | Rows of 8 | Another order |
|---|---|---|---|
| a field of a mutable struct, or of a value in a list of `Any`; a value from a dictionary; `sin` | 75 to 82 | 0 | 0 |
| `abs`, `x / 7`, a condition | 0 | 63 to 90 | 0 |
| a field of an immutable struct | 13 | 55 | 16 |
| `2.1x`, a product of two fields | 7 to 9 | 39 | 45 to 48 |

In the other lists, both orders gave the same bits. So no fixed rule gives the bits of Julia for each `f`. **The owner decided on 2026-12-22:** one after the other, in halves of at most 1,024 items. This is the order of Julia for the documents of the editor, which are
mutable structs. Below 16 floats and for whole numbers, no order makes a difference. `sum(items)` without a function keeps the rows of decision 10.

**What the functions wait for.** The reader of the branch `type-parameters` (f6aaeab) accepts the form of 101 of the 112 definitions.

| It waits for | Which functions |
|---|---|
| part 3 of the type parameters, and part 4.2 for `AbstractVector{T}` | all |
| part 4.2: a range as a value, and a part of a list or of a text | `eachindex` as a value, and own methods of it; `first` and `last` with a count, `reverse` of a range |
| part 4.3: a list from a rule | `map`, `collect` of a collection that is no array |
| part 2 of the closures | the groups `function.gl` and `order.gl`, `in(items)` |
| part 4 of the type parameters: a type as an argument | `collect(Any, items)`, `zeros(Int, count)`, `vcat` |
| the operations: `isless`, and the question `A <: B` in `vcat` | `order.gl`, `maximum` and `minimum`, `vcat` |
| the dictionaries of plan C | `unique` and `unique!`, which use a `Set` |

**What no plan had.** [A plan of its own](a-struct-is-a-function-and-a-list-drops-its-first-item.md) has both since 2026-12-22:

- **A function that waits for one more value,** such as `==(x)`, `!=(x)`, `isequal(x)`, `<(x)` and `!test`. The editor has 124 comparisons and 25 times `!test`, most often in `findfirst(==(x), items)`. They are functions of the language, and rule P1 of
  [the operations](an-operation-is-a-call-of-a-function.md#2-what-is-decided) does not let a program add such a method. The plan has two additions to this rule. `in(items)` is in the library.
- **A way to drop the first items of a list without a move of the others.** `popfirst!` and `deleteat!(items, 1)` move each item, because the language has only `pop!`. With 10,000 items, they need 2.9 us, where Julia needs 3 ns. The cells call
  `popfirst!`. The library can not change this alone. `popfirst!` is a function of the language now, by step 1 of the plan, and the probe of the library uses it.

**Kinds of values that are missing,** each one an error: `vcat` of two lists where no type of items is a part of the other one, such as `Int` and `Float64`; `map` and `reverse` of a tuple or of a text; `reduce` of an empty list
without `init`; `append!` of more than two lists; the keyword `alg` of a sort. `collect` of a set or of a dictionary needs a method in the group for dictionaries, because
the set has the type of the items, and a list from a rule finds a smaller one. `sortperm` of a range without a keyword gives a list, and Julia a range with the same items. `eachindex` gives a `UnitRange`, and Julia a `OneTo`.

**Functions beside the table that the editor calls:** `filter!` (28 places), `findall` (13), `findnext` (12), `searchsortedfirst` (7), `argmax` and `∉` (5 each), `mapreduce` (3) and `foldl` (2). They belong to part 5.3.

**The time** of a call beside Julia, both in stock Julia, on a machine with other work:

| Call | 10 items | 10,000 items |
|---|---|---|
| `in`, `any`, `findfirst`, `map`, `empty!`, `unique`, `searchsortedlast` | 0.7 to 1.2 | 0.9 to 1.7 |
| `sum` and `maximum` of `Int`, `sum` with a function, `argmin` | 1.3 to 2.6 | 0.5 to 1.1 |
| `sum` and `maximum` of `Float64` | 1.0 to 3.7 | 3.9 to 5.0 |
| `vcat`, `append!`, `reverse`, `filter`, `fill`, `collect` of a range | 1.3 to 4.1 | 2.8 to 13.8 |
| `sort!` of texts, or with `by` | 1.1 to 1.4 | 1.2 to 2.4 |
| `sort!` of `Float64` / of `Int`, `sortperm` | 1.2 to 2.4 | 7.0 / 35 to 75 |
| `popfirst!`, `deleteat!(items, 1)`, before `popfirst!` was a function of the language | 2 to 4 | 990 to 1,520 |

- **The lists that grow** by one `push!` for each item get faster with `Vector{T}(undef, count)` of part 4.1.
- **One sort does all kinds.** [The probe of step 1](../../probe/library-in-own-code.jl) has a faster one for numbers, at 0.9 to 1.2 times the time of Julia, and a faster `sum` of floats with tuples. Step 6 decides whether they come in.

### What the functions for the JSON window found

564 methods of the editor run from a key press in a JSON document to the new picture, and Giulia refuses 212 of them. The report of the converter for the thin chain names them. This part has four groups, in this order:

- [x] **Group 1, only code of the library:** `append!`, `first`, `last`, `reverse`, `pushfirst!`, `isassigned`, `filter!`, `argmax`, `==(x)`, `something` with `Some`, `prevpow` and `codepoint`. It opens about 15 of the 212 methods.
- [x] **Group 2, a change of the compiler for each one:**
  - [x] `String(value)` as a call of methods ([decision 231](../../documentation/design/architecture-decisions.md#231-stringvalue-calls-a-method-for-each-value-that-is-no-text-and-no-bytes)). `String(text)` is a part of the
    language, because the run already gave the text for a value of an open type.
  - [x] `enumerate(items)` and `zip(a, b)` behind the `in` of a `for` ([decision 232](../../documentation/design/architecture-decisions.md#232-enumerateitems-and-zipitems-others-are-forms-of-the-for-loop)).
    `enumerate` takes each value that a `for` takes. `zip` takes arrays and tuples behind its first list.
  - [x] `>>`, `string(number; base = 16)` and `round(x; digits = 6)`. The two calls with keywords become calls of functions that the language has
    as text, so a value of an open type works too ([decision 240](../../documentation/design/architecture-decisions.md#240-stringx-base-pad-and-roundx-digits-call-functions-that-the-language-has-as-text)).
- [x] **Group 3, only code of the library:** `item in items` and `any(test, items)` for a tuple with or without names, and `all(test, items)` for a list or such a tuple. About 240 lines in the folder `source` of the editor have a form such as `name in (:left, :right)`.
- [x] **Group 4, only code of the library:** `split` with `SubString{String}` (a part of [part 4.2.4](#the-parts-of-steps-4-and-5)), `eltype`, `zero`, `typemax`, `typemin`, `ceil(Int, x)`, `floor(Int, x)`, `minimum`, and `map` of a tuple. The key press uses each one
  but `typemin` and `floor(Int, x)`, which stand beside the others.

**What the first drafts found,** with stock Julia beside them:

- **`enumerate` and `zip` as code of the library are too slow, and too weak.** A pass of the loop costs 325 ns, and about 3 ns in stock Julia. A loop over a list with an open type is refused, because `iterate` gives `Any` for it. As forms
  of the loop, as `eachindex(items)` is one, they need no tuple for each pass.
- **As a form of the loop, `enumerate` costs nothing:** a pass over 10,000 numbers takes 0.04 ns, as with a count in the text. A pass of `zip` takes 0.4 ns, because LLVM does not join the passes of a loop with two ends.
- **`>>` costs nothing, and the calls with keywords cost some nanoseconds more than in Julia:** `string(x; base = 16)` needs 36 ns and 10 ns in Julia, `round(x; digits = 2)` 12 ns and 7 ns, and `round(x; digits = 6)` 23 ns and 8 ns.
  The editor uses them for short labels.
- **Names inside each other,** as in `for (i, (a, b)) in enumerate(pairs)`, are not in the language. About 35 of the 422 loops of the editor use them. They are no part of this group.
- **A method for `Tuple{}` beside one for each tuple** makes a call with an open type an error. So `first`, `last` and `argmax` of a tuple have one method, which asks for the length.
- **`something` has no written type of the result.** With `::T`, a tuple at a place with an open type stopped the run. So the result of a call with an open type is `Any`, and the call needs 30 to 60 ns.
- **A struct for `==(x)` alone is faster** than one struct that holds the operator, because a call of a function in a field is a call that the run selects. So the library had `EqualTo` and no `Fix2` until 2026-12-26. The compiler knows the call since the function of the field is a type
  parameter, and [the library has `Fix2`](a-struct-is-a-function-and-a-list-drops-its-first-item.md#what-step-3-found) for each comparison.
- **`in` with type parameters is the fastest form for a tuple.** `name in (:left, :right, :top)` needs 16 ns with `items::I` and `I<:Union{NamedTuple,Tuple}`, and 78 ns with `items::Tuple`, because the
  tuple then needs memory. 15 of the 16 ns are the search of the three symbols in the table of the process. `name === :left || …` needs the same time, and stock Julia needs 2 to 5 ns.
- **`map` of a tuple with names is not built.** The language has no form for a tuple whose names only the run knows, so it needs a change of the compiler. `get_stored_value` of the editor has the only
  such call in the methods of the key press. A count in stock Julia, made by the session of the converter on 2026-12-25, showed 6,031 calls of `get_stored_value` for one key press, and none with a named tuple.
- **A function that takes a type has one method for each type.** `zero(::Type{T}) where {T<:Number}` with the body `T(0)` is right when the compiler knows `T`. When only the run knows it, `T(0)` is not in the language yet
  ([step 4 of the calls](a-call-selects-its-method-when-the-program-runs.md)). With `zero(::Type{Int})` and `zero(::Type{Float64})`, the run selects the method.
- **`eltype(value)` does not call `eltype(typeof(value))`** as in Julia, because a call with an open type then calls itself and has no known result. Each kind of value has a method of its own.
- **`eltype` of a pair is an error,** because Julia gives a union for it, and a union is no value yet. A set, a dictionary, its `keys` and `values`, and a `Ref` give the type of Julia.
- **Two uses of the key press need more than the library:** `map` of a tuple with names, and `eltype(colors) <: ThemeColor` with a type that a call gives.
- **`all` asks with `test(item) || return false`.** With `!test(item)`, a test that gives no `Bool` threw the `MethodError` of `!`, and Julia throws a `TypeError`.
- **`findfirst` counts with `1:length(items)`,** because `eachindex(items)` needs an array of an exact type, also in the code that runs for each type.

### The functions for the whole ProjecturEd

The converter counted the 29,061 methods of the whole editor that can run. A large part of the others waits only for functions of the library. The owner approved this work on 2026-12-27, on the branch `editor-functions`, and `strftime`
on the same day. Its land needs a question of its own. [The document of the library](../../documentation/package/library/library.md) says what each function takes.

- [x] **Group 1, what the start and the first formats need:** `codeunits`, `chomp`, `isvalid`, `eachsplit`, `pairs(text)`, `clamp`, `eps`, `foreach` with each collection, `append!` with more collections, `empty`, `copyto!`, `splice!`, `view`,
  `deepcopy`, `sin`, `cos`, `hypot`, `CapturedException` and `number[]`.
- [x] **Group 2, what the other methods need:** `atan`, `sind`, `cosd`, `rad2deg`, `deg2rad`, `cbrt`, `log`, `signbit`, `copysign`, `take`, `drop`, `flatten`, `countfrom`, `partition`, `falses`, `trues`, `invperm`, `sizeof(text)`,
  `first(items, count)`, `last(items, count)` and `get!(Type, dictionary, key)`.
- [x] **`strftime` and `TmStruct`** with the C library.
- [x] **Nine small functions,** which each block one to four methods of the executable: `bytes2hex`, `base64encode`, `escape_raw_string`, `shell_split`, `rsplit`, `symdiff`, `tand`, `abs2` and `mul_with_overflow`. `only` also takes a text. `max` and `min` for more types belong to the session "Giulia text and number".

**Decisions of the assistant,** each one with its reason:

- **`deepcopy` of a struct of the program called only a method that the program writes.** Step 11 of [the plan for more code of Julia](the-language-takes-more-code-of-julia-as-it-is.md) replaced this: `deepcopy` now copies the fields of each struct.
- **`pi` is not in the library.** Its own type needs two changes of the compiler: a constant with the value of a struct, and a symbol in the braces of an own type. The editor uses `pi` in 11 lines, on 2026-12-27, each time in an operation with an
  `Int` or a `Float64`. There, `3.141592653589793` gives the same bits, so the converter can write this number.
- **`view` keeps the list and the places,** with the parameters `T`, `P` and `I`. The two other parameters of Julia are for matrices and for a fast index.
- **`BitVector` holds one byte for each item.** The language has no list of bits, and the editor has short lists.
- **`take`, `strftime` and the others of a module stand without its name,** because the language has no modules. The converter drops `Iterators.` and `Libc.`.
- **`log` and `log10` are one function with two factors,** as in Julia. So `library/power.gl` has one table and one code for both.

**The uses of `deepcopy` in the editor,** counted on 2026-12-27: `AcpConnection.jl:444` copies a `Dict{String,Any}` of values from JSON, `LayeredLayout.jl:546` and `567` copy lists of whole numbers, and the macro of `Theme.jl:403` copies a value
of the text. `ObjectConversion.jl:124` can copy a struct, but no source file of the editor calls this conversion: only `ObjectFieldDocumentExample.jl` and `ObjectConversionTest.jl` do. So the converter has no method of `deepcopy_internal` to write for the
executable.

**The differences from Julia,** which the user must see before the land:

| Call | Julia | The library |
| --- | --- | --- |
| `typeof(view([1, 2], 1:1))` | `SubArray{Int64, 1, Vector{Int64}, Tuple{UnitRange{Int64}}, true}` | `SubArray{Int64, Vector{Int64}, UnitRange{Int64}}` |
| `view([1, 2, 3], 2:3)[5]` | the `BoundsError` names `2-element view(::Vector{Int64}, 2:3) with eltype Int64` | it names `2-element SubArray{Int64, Vector{Int64}, UnitRange{Int64}}` |
| `typeof(codeunits("a"))` | prints `Base.CodeUnits{UInt8, String}` | prints `CodeUnits{UInt8, String}` |
| `maximum(codeunits("a"))` | a `UInt8` | a missing method of `max` |
| `cosd` and the others of its kind | two results for about 30 of a million angles, because the compiler of Julia can round a `muladd` one time or two times | always the result with one rounding |
| the state of a loop over `eachsplit(text, ",")` | a tuple | an own struct, because an open call can not choose a method by the types in a tuple |
| a read of a view whose list became shorter | reads the old memory | throws a `BoundsError` |
| `collect(take(items, 2))` and `length` of it | a list, and a number | a missing method |

### A type as a number of bits: `primitive type`

The missing `primitive type` stopped 184 of the 567 definitions of the package JuliaSyntax 1.0.2, whose `Kind` is one, and for 164 of them it was the only cause. The package JSON has such a type too. The coordinator of the sessions gave this step on 2026-12-31, after the order of the owner that the
conversion of ProjecturEd comes first. The branch is `primitive-type`, and its land needs a question of its own. The design below is one of the assistant
([decision 357](../../documentation/design/architecture-decisions.md#357-a-primitive-type-is-a-struct-with-hidden-bits)).

```julia
primitive type Kind 16 end

function Kind(number::Integer)
    return reinterpret(Kind, convert(UInt16, number))
end
```

**What a program writes:** `primitive type Name N end` and `primitive type Name <: Supertype N end`, with 8, 16, 32 or 64 bits, also with type parameters. `reinterpret` changes a number into such a value, such a value into a number, and one such value
into another one, when both have the same size. As in Julia, the type has no constructor of its own, no `new` and no field, and `==`, `===`, `hash`, a field, an array, a union, a type parameter and the print `Kind(0x0005)` need no code of the program.

**The way:** a value of the type is a struct that can not change and has one hidden field, the number with its bits. LLVM sees `{ i16 }`, which has the size and the place of an `i16`. So each part of the compiler that takes a struct takes the
new type too, without a rule of its own. Only these parts know the difference:

- **The tree** is that of a struct, with the number of the bits in the place of the fields. So there is no new kind of node.
- **The layout** makes the hidden field. Its name has blanks, so no program can name it. The names of the fields that a run gets have a mark for it, as for the hidden text of an `InexactError`.
- **A default constructor** does not exist.
- **`reinterpret`** takes the number out of the struct or puts it in.
- **The run process** has a kind of value of its own, `VALUE_PRIMITIVE`, because `isstructtype` of a type that only the run knows must give `false`.

**Rejected:** a type like `UInt16` inside the compiler. 73 calls ask whether a type is a plain one. Each of them means a type of the language with a fixed number, and an own type of a program has none.

**Left out:** other sizes, such as 24 and 128 bits. The language has no number with them, so `reinterpret` could make no value. The error names the four sizes.

- [x] The parser, the printer and the code values.
- [x] The compiler and the run process. The refusals have a test in [CheckerTest.gl](../../test/CheckerTest.gl).
- [x] The library and the server. `sort`, `minimum`, `Dict`, `Set`, `unique`, `in`, `Ref`, `fill`, `copy` and `isprimitivetype` take the new types and give the results of stock Julia without a change.
- [x] The two functions that the constructor of `Kind` in JuliaSyntax calls: `typemax` and `typemin` of each type of a number, `Bool` and `Char`, and `bitcast` in the library. `reinterpret` takes a `Char` for them, and a type parameter as its type.
  `typemax(Char)` has each bit set, as in Julia. JuliaSyntax uses it as the mark of the end of a text.
- [ ] The documents, and the comparison with stock Julia.

**What the work showed:**

- **The count of JuliaSyntax 1.0.2:** the converter gives 502 of its 568 definitions a text with the first commits of this step, and 328 of 567 before it. The session with the conversion of the editor made both counts.
- **A `maintains` of a primitive type is refused.** A constructor checks the condition of a struct, and `reinterpret` is no constructor. An open struct with type parameters gets its parameters before this check, so a primitive type stays out of that step too.
- **`reinterpret(Place{T}, number)` is an error in a call that selects its method in the run,** as each other use of `T` there that makes a value.
- **JuliaSyntax also writes forms that are not part of this step.** `Base.string(x::Kind)` is refused, because `string` takes
  no method of a program. `reinterpret.(Kind, range)` stands in its tokenizer. `sizeof` knows no type of a program, neither a struct nor a primitive type.

### A label and a jump: `@label again` and `@goto again`

**Status on 2027-01-01:** built on the branch `jump-to-a-label-next`, on top of `joined-language-6-next` 81dc196ba, and in no join yet. The function `parse_atom` of JuliaSyntax has one label and jumps back to it, and the whole parser needs this function.

- [x] The kinds `NODE_LABEL` (78) and `NODE_GOTO` (79), the parser, the printer and the rules of the paths ([Jump.gl](../../compiler/Jump.gl)).
- [x] The types behind a label, the facts of a method, and the machine code.
- [x] [JumpTest.jl](../../test/JumpTest.jl) with random functions beside stock Julia.
- [ ] The other near tests.

**The choices of this step, each one a proposal:**

- **The general form, and not only a jump to the start of a loop.** The rule is that of Julia: a jump stays in its function, and it goes into no loop, no `let` and no part of a `try`. It can go into the branch of an `if`.
- **The rules for a `finally` are those of stock Julia.** No jump leaves a `try` or a `catch` with a `finally`, and no `@label` stands in a `finally`: stock Julia gives an error for both.
- **No jump goes into a loop or a `let`.** Stock Julia permits it, and refuses only the jump into a `try`. Since [decision 371](../../documentation/design/architecture-decisions.md#371-a-read-of-a-variable-without-a-value-is-an-undefvarerror-of-the-run),
  the variables of such a scope could be without a value, but the code makes their boxes at the start of the scope. No code that we convert has such a jump, so it stays refused.
- **A label stands in no block that gives a value.** Julia takes such a label. No code that we convert has one.
- **A jump back has no measure.** A method with one does not end for certain, its depth and its bytes have no limit, and each jump back can stop the run as a pass of a `while` does.
- **A path without the first value of a variable is permitted,** as in Julia and as decision 371 has it for an `if`. A read behind the label then throws an `UndefVarError`. The reader sees a jump from behind a label after the reads behind
  the label. So it checks the function again when such a jump comes without a value, with the tree from before the first check. Each new check knows one missing value more, and a function without labels is checked one time.
- **New code can hold labels:** the text of `parse_code`, `run_code` and `edit_program`, a `quote`, and the code of a request. Their `Code` is that of a macro call, as in Julia: `Code(:macrocall, Any[Symbol("@goto"), :again])`.
  A request with a jump gets each variable of the instance that it assigns, because the jump can go over the assignment.
- **For the step that lets a macro run:** Julia gives a label in the code of a macro a new name in each call of the macro, but not in the parts that `esc` marks. No macro runs yet, so nothing renames a label now.
- **The price for a program without a jump** is near zero, counted in instructions of the server against 81dc196ba. The first check of a program with 10,000 functions changes by -0.02 %, the one of the compiler by 0.00 %, and the one of the small
  example by 0.7 %, where two runs of one version differ by 1.3 %. An edit of one function changes by -0.4 % to 0.1 % in the example and in the three programs with 10,000 functions. The largest process of the server has up to 12 MB more of 431 MB in one of
  these three programs, and two runs of one version differ by up to 5.5 MB there.

**The fourth join, `joined-language-4`.** It stands on `joined-language-3` and lands after it, with one save of the library and one seed. On 2026-12-31 at 08:00 the join takes what is green, and after that only repairs. The other parts wait for the next join.

**The memory of IteratorSizeTest (2026-12-31).** The test compiles one program with 93 calls and the library, two times. One run of a probe on 1d739fb70 gave these numbers for the first time: the process has
430 MB at its start, the region of the program has 1,222 MB after the check and 3,157 MB after the code of the functions, and the process then has 3,679 MB. Only 16 MB are alive after the check, and 31 MB after the code.
The join is not the cause: on its own branch 0440906b4 the region has 3,041 MB, and the join has 4 % more. With the move after the check, the largest memory of the process goes from 3,810 to 2,509 MB. The move takes
0.2 s, and the share of the limit of instructions stays the same in the near files. The other way, two test files, was not taken: each program of a test with the library has this garbage, and the limit of the memory stays. MatrixPlaceTest was over the
memory limit on this join too. With the move it passed with 100 % of its limit of instructions, because the library that it compiles has 9 % more text than on the third join. It had two programs for one way only because of the memory. With one
program for each way it needs 79 %.

| part | commit | session | state on 2026-12-31, 08:00 |
| --- | --- | --- | --- |
| the third join | 8c1c1d833 (`joined-language-3-next`) | Giulia compatibility | merged with its library and its seed; the save and the seed of this join replace them |
| `joined-lists-in-a-store`: a store keeps `[a; b]`, because `vcat` has the name `Base.vcat` without a number | 2f83d7510 | Giulia text and number | merged; JoinedListTest is green here, and the places of a list have a test file of their own because of the memory |
| `primitive-type` | 9a8d4d742 | Giulia values | merged |
| `types-as-values-and-questions` | 85ec08cf0 | Giulia operation functions | merged, without the refusal of `Vector{typeof(a)}(undef, count)`, which the third join takes |
| `versions-name-a-program-that-has-them` (fault 455) | d620c97fe | Giulia CI | merged |
| `julia-forms` (fault 456, and the elements of `String[part for part in parts]`) | 62ebece8b | Giulia bootstrap | merged; fault 456 was repaired here already with fault 424 |
| `version-number` | 9fd593912 | Giulia compatibility | merged and saved in the library here; green |
| `zip-values`: `zip` as a value, `Iterators.product`, the literals `r"…"` and `s"…"`, `Dict` with pairs of different types | dafd251ab | Giulia bootstrap | merged; its near files and the comparisons `reader` and `printer` are green on its branch, and the random collections of `library` too; SetLibraryTest stands in two files (d06ce4696) |
| `iterators-for-the-parser`: ranges of each type of whole numbers, `reverse_iterator`, `truncate` of a buffer, the type of an item of `1:count` | d65910049, 5470f88cb and 37d41eb05 | Giulia update struct | merged and saved in the library here; green, with LibraryFunctionTest |
| `questions-green-2`: `applicable`, `hasmethod` and `which` in the language, `which(f, Tuple{T...})`, faults 460, 462, 467 and 485 | 7a483ac20 | Giulia operation functions | merged and saved in the library here; its near files are green on its branch |
| `iterator-size`: `IteratorSize` and `IteratorEltype`, and the right answer for each collection of the library | 0440906b4 and 6064370f3 | Giulia update struct | merged; the near files are green here and on its branch |
| the memory of IteratorSizeTest, which was over 3,500 MB | on this branch | Giulia compatibility | green; `compile_program` of the tests moves a large program into a region of its own before its functions get their code |
| the message about the top level with `primitive type` in four test files and two documents, and `server/PatternCheck.gl` in the list `program-groups` | ce9eabdb5 | Giulia server | merged; ServerProgramTest is green |
| `read-a-character`: `read(io, Char)`, `peek(io, Char)` | f30a4d960 | Giulia text and number | merged and saved in the library here; green |
| `random-number-of-a-type`: `rand(T)` | eb72f7bde | Giulia text and number | merged; `rand(random, T)`, `rand(T, n)` and the matrix forms go into the next join |
| `comparisons-of-the-night`: the comparisons `patterns` and `orders` (fault 457) | db435dd8e | Giulia CI | merged; only tests and one document |
| `a-question-needs-its-methods`: fault 465 | 1d933aa6c | Giulia CI | merged; green on its branch |
| `open-orders-call-other-functions`: fault 459 | f5c2dfdea | Giulia CI | merged; green on its branch |
| `errors-behind-a-broken-method`: fault 470 | 3837c5400 | Giulia CI | merged; green on its branch |
| `comparisons-of-the-night-2`: faults 476 and 480 | 1d1070ea2 | Giulia CI | merged; green on its branch |
| `closures-from-arrays`: fault 477 | f7a8d40a5 | Giulia tasks | merged; green on its branch |
| two corrected tests of the third join | 61256a017 | Giulia compatibility | merged |
| `Vector{typeof(a)}(undef, count)` is an error at the edit again | on this branch | Giulia values | its test runs; the third join lets the form pass, and the run then stops |
| `<:` as a value in the writer of a code, and the written code of `(<:)(a, b)` | 9f2ae6d95 | Giulia values | green, and the third join has it as bbb08e9b8; only the form `(<:)(a, b...)` waits for its tests |
| `decided-text-reaches`: fault 419 | 1c8f56a59 | Giulia team | not in this join: the worst case of a decided small merge goes from 545–638 ms to 1,085–1,445 ms, and the user decides about this price |
