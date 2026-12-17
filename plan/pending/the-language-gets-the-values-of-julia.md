# The language gets the values of Julia, and a library of its own

> **Status (2026-12-17):** approved by the owner, who decided where the library comes from in a discussion on the same day. No step is done. It is the first of five language plans for the port of the
> projectured editor. Step 1 can start at any time. The other steps start after the steps that section 9 names. Symbols, tuples and keyword
> arguments come first, because the cells of the editor need them: [the order of the language plans](a-call-selects-its-method-when-the-program-runs.md#16-the-order-of-the-language-plans).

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
| 2 | A hard and stable part is a copy from Julia, with its notice: the print and the read of floats, functions such as `sin`, and the rules of dates. Regular expressions use the C library that Julia uses. | the owner, 2026-12-17 |
| 3 | Each function of the library has a test against stock Julia with many random arguments, also with arguments that give an error. | the owner, 2026-12-17 |
| 4 | Floats give the same bits as in Julia. | a proposal that the owner saw before the plan was written |
| 5 | A symbol is a number for its text in each process. | the same |
| 6 | A tuple is like a struct without a name. | the same |
| 7 | Keyword arguments: one small code for each set of keywords that callers give. It fills in the default values. | the same |
| 8 | Print works as in Julia, but a name has no module. | the same |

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
| a loop over each value that can give its parts | `for item in items`, with the function `iterate` of Julia |
| print | `print(io, x)`, `show(io, x)`, `repr`, `sprint`, and a method of `Base.show` for a struct |
| regular expressions | `r"[a-z]+"`, `match`, `eachmatch`, `replace`, `occursin` |

**The rule stays:** each accepted program gives the result of stock Julia.

**Not in the language,** because the editor does not use them: `BigInt`, `BigFloat`, `Int128` and complex numbers.

## 5. The values

**Floats.** Each operation is the one of the processor, in the order of the program. The compiler never changes the order, and it never joins two operations to one that rounds
in another way. So the result has the bits of Julia. The tests compare bits, and not the printed number.

**Characters and texts.** A character has the 32 bits of Julia. An index into a text counts bytes, as in Julia, so `text[3]` can be an error in the middle of a character.

**Symbols.** Each process has a table from a text to a number. Two symbols are equal when their numbers are equal. The machine code holds the text, and it gets the number at its first use.
A process that starts as a copy keeps the numbers. The numbers never go into the store or into a result, and `hash` and the order of symbols come from their texts.

**Tuples.** A tuple whose types are known is a struct with the fields `1`, `2` and so on. A small one lies in registers and needs no memory. A tuple whose types only the run knows is one
pointer to memory that starts with the number of its type, as each value of unknown type in plan B. A named tuple has its names in its type, so `size.width` is as fast as the field of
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

**Where it is.** The library is a branch with the name `library` in the store. A new program starts from it. A fix goes into this branch, and a program gets it with `merge`. So the
library needs no new command, and a program can change a function of it, as each other function.

**How it grows.** The converter of the editor runs once a day. Its report lists each function that is missing, with the kinds of values and the number of places:

```
split(String, Char)                 in 120 places
split(SubString, Char)              in 14 places
```

The numbers of this example are made up. The functions with the most places come first.

**Our own code.** One function does the work, for the kinds of values that programs give it:

```julia
function Base.sum(items::Vector{T}) where {T}
    total = zero(T)
    for item in items
        total += item
    end
    return total
end
```

**This code is wrong for floats.** Julia adds a long list of floats in parts, so the last digits differ. The test against Julia finds this, and the function must add in the same order. This is why
each function has such a test.

**The copies from Julia.** The licences were read in `THIRDPARTY.md` and in the files of Julia 1.14:

| Part | Files in Julia | Licence |
|---|---|---|
| print of a float | `base/ryu/` | Boost |
| `sin`, `cos`, `exp`, `log` and `^` | `base/special/`, `base/math.jl` | MIT. Parts of `trig.jl`, `cbrt.jl`, `hyperbolic.jl`, `rem_pio2.jl` and `math.jl` come from FDLIBM, which is free when its notice stays. |
| dates | `stdlib/Dates/` | MIT |

Each copy has its notice and its version of Julia in `THIRD-PARTY.md`. The read of a float uses the function `strtod` of C, as Julia does. The classes of characters, such as "is a letter", come from the C
library utf8proc, and regular expressions from PCRE2.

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

- [ ] **Step 1: the probe.** Ten functions of the library in our own code, as ordinary Julia functions with other names: `sum`, `sort!`, `map`, `filter`, `split`, `join`, `replace`, `findfirst`, `push!` and `string` for whole numbers.
  Each one runs beside that of Julia.
  *Done when* this plan has their lines and their times, and 10,000 random arguments for each function give equal results. **If a function can not be equal, or needs more than 1.5 times the time of Julia, the plan stops for a
  decision of the owner.**
- [ ] **Step 2: the values.** Floats, characters, symbols, tuples, named tuples, and the copies for floats.
  *Done when* 3,000 random programs with these values give the result of stock Julia, with equal bits for floats.
- [ ] **Step 3: the arguments.** Section 6.
  *Done when* each row of the table of section 6 comes from the real server, and each rule has a test that compares with stock Julia.
- [ ] **Step 4: texts, lists from a rule, and print.** The other rows of section 4, with regular expressions.
  *Done when* each row has a test that compares with stock Julia. *Needs* the closures and the type parameters of plan B.
- [ ] **Step 5: the library.** The branch `library` with each function that the thin chain of the port needs, so the 157 names that it uses.
  *Done when* the converter finds no missing function in the methods of the thin chain, and each function has its test. *Needs* the exceptions and the dictionaries of plan C.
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
