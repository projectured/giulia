# A program prints values and reads numbers

> **Status (2026-12-23):** done. The owner approved the plan on 2026-12-22, with its proposals P1 to P7, and added `tryparse` on the same day. All 4 steps are done. On
> 2026-12-23, the owner let step 4 start before step 3 is on `main`, and then decided that both steps go to `main` in one land. The limit of the measure 3 does not hold, and the
> owner accepted the larger sizes ([section 7](#7-the-measures)).

## 1. The goal

The simplest programs read a number from the command line and print lines. In Julia, the towers of Hanoi are 10 lines:

```julia
function print_steps(count::Int, from::String, to::String, other::String)
    count == 0 && return
    print_steps(count - 1, from, other, to)
    println("Move disk $count from $from to $to")
    print_steps(count - 1, other, to, from)
end

function solve_hanoi(arguments::Vector{String})
    print_steps(parse(Int, arguments[1]), "A", "C", "B")
end
```

Giulia refuses `println`, `parse` and `"$count"`. The same program needs functions of its own for the digits of a number, for a text from its parts, for the read of
a number and for the call of `write`. It then has 68 lines without its tests.

All four parts are standard Julia: `println`, `string` and `parse` are functions of `Base`, and Julia reads `"a$x"` as the call `string("a", x)`.
[The plan of the values](../pending/the-language-gets-the-values-of-julia.md) has the text with values, `string` and the print in its step 4. That step waits for closures and type
parameters. The parts of this plan need neither.

This plan answers one question:

**Can a program print its values and read a number as in Julia, before the type parameters exist, so that a kept test result still equals a new one?**

| Goal | What this plan gives | Step |
|---|---|---|
| a safe place for output | output in a test can not break the answer of the tests | 1 |
| a text from values | `"$name: $(count + 1)"` and `string(a, b, c)` | 2 |
| a program that prints | `println(a, b, c)` and `print(a, b, c)`. An agent sees the output of its code. | 3 |
| a number from a text | `parse(Int, text)` and `parse(Float64, text)`, with the exceptions of Julia, and `tryparse`, which gives `nothing` for a wrong text | 4 |

## 2. What is decided

The owner asked for `println`, `string`, `parse` and `"$name"`, and added `tryparse`. All other choices are proposals of the assistant, which the owner approved with the plan on
2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| P1 | **All parts belong to the language,** as `round` and `sqrt` do. The run process has their code in C. | Functions of the library in Giulia. They need `f(items...)` and an argument that is a type, and both wait for the type parameters. **Also rejected:** wait for step 4 of the plan of the values. Each program writes the same helper functions until then. |
| P2 | **Only values whose text holds no name of the program:** the numbers, `Bool`, `Char`, `String`, `Symbol` and `nothing`, each with an exact type. Another value is an error of the edit. | Structs and arrays now. Their text holds names of types, so a rename must run a test again, and a program can give them an own `Base.show`. Step 4 of the plan of the values has both. |
| P3 | **`print` comes with `println`.** It is the same code without the new line. | `println` alone. A program can then not write a part of a line. |
| P4 | **In a test, a print is no effect outside of the program. In each other method, it is one.** The run process takes the text of a test, so nothing leaves the run (section 5.2). | A print is an effect as each C function is. An agent that adds a `println` to find a fault then gets an error in each test that reaches it. **Also rejected:** a print is never an effect. A condition could then print, and its text would depend on the safety level. |
| P5 | **Each call writes its text at once, in one piece.** | A buffer. It makes fewer calls of the system, but a crash loses its text, and lines of a C library come in another order. |
| P6 | **`explain` and `evaluate` show the output.** The answers of `set` and `test` do not. | The output in each answer. The store keeps only the outcome of a test, so an answer from a kept result would have no output and a new one would. |
| P7 | **`parse` and `tryparse` take a written type:** one of the eight whole numbers, `Float64` or `Float32`. They have no `base`. | Only `Int`. The rules for the other types are the same code. |

## 3. What the measures showed

**A test that writes breaks the answer today.** On `main` e006a5e, a test with `declares(outside_effect)` wrote 18 bytes with the C function `write`. The edit was stored, and
its answer had no result of any test:

```
"tests": {"error": "a fault in the server: the index 17 is outside, the number of elements is 14"}
```

`giulia test` gave the same error from then on, also for the tests that write nothing. The process of the tests writes its answer to the standard output
([TestRun.c](../../runtime/TestRun.c)), so the bytes of the program stand in the middle of the numbers of the answer. An instance has no such fault, because it points its
standard output to `/dev/null`. But an agent never sees the text there.

**How often the editor needs it.** The report of the converter (projectured-julia c08179864) counted 727 texts with values inside in 429 methods, and 1,086 places with `string`
in 745 methods. For 52 methods, the text with values is the only reason that stays. A search of the text of `source/` at 51c97d7f6 counted these calls, without the lines that are
only a comment: 145 of `println`, 41 of `parse` and 49 of `tryparse`. Nobody counted how many of the values have an exact type of P2.

**What Julia 1.14.0-beta2 does with a value.** One run of each:

| Value | `string(x)` | `repr(x)`, which the print of Giulia gives today |
|---|---|---|
| `UInt8(5)`, `UInt32(7)` | `5`, `7` | `0x05`, `0x00000007` |
| `1.5f0`, `Inf32` | `1.5`, `Inf` | `1.5f0`, `Inf32` |
| `1e16`, `NaN`, `-0.0` | `1.0e16`, `NaN`, `-0.0` | the same |
| `'a'`, `'\xff'` | the bytes of the character | `'a'`, `'\xff'` |
| `"a\"b"` | the text itself | `"a\"b"` |
| `:size`, `Symbol("a b")` | `size`, `a b` | `:size`, `Symbol("a b")` |
| `nothing`, `true` | `nothing`, `true` | the same |

`string()` is the empty text, and `println()` writes only a new line. `print` gives the text of `string` for each of these values. `println` gives `nothing`.

**What Julia reads after `$`:**

| Text | Meaning |
|---|---|
| `"$a.b"`, `"$a[1]"` | the value of `a`, then `.b` or `[1]` as text |
| `"$a_b"`, `"$a!"` | the variable `a_b`, and the variable `a!` |
| `"$aé"` | the variable `aé` |
| `"$(a + 1)$b"`, `"$("x")"`, `"$(1)"` | one expression in each `$(…)`, also a text |
| `"$1"`, `"$"`, `"a $ b"`, `"$end"`, `"$true"` | an error |
| `"$()"`, `"$(a, b)"`, `"$(a; b)"` | an error |

**What `parse(Int, text)` gives in Julia:**

| Text | Result |
|---|---|
| `"3"`, `"+3"`, `" 3 "`, `"\t3\n"`, `"00012"` | the number |
| `"- 3"` | -3 |
| `"0x10"`, `"0b11"`, `"0o17"` | 16, 3, 15 |
| `""`, `" "`, `"-"`, `"+"` | `ArgumentError("input string is empty or only contains whitespace")` |
| `"3x"` | `ArgumentError("invalid base 10 digit 'x' in \"3x\"")` |
| `"1 2"` | `ArgumentError("extra characters after whitespace in \"1 2\"")` |
| `"0x"` | `ArgumentError("premature end of integer: \"0x\"")` |
| `"9223372036854775808"` | `OverflowError("overflow parsing \"9223372036854775808\"")` |

`parse(UInt8, "-1")` is an `ArgumentError` for the digit `-`. `parse(Float64, text)` takes `" 1e3 "`, `".5"`, `"5."`, `"inf"`, `"nan"` and `"0x1p3"`. For `""`, `"1.5x"`,
`"1.5f0"` and `"1e999"` it throws `ArgumentError("cannot parse \"1.5x\" as Float64")`. `tryparse(T, text)` gives the same numbers, and `nothing` where `parse` throws, also for a
number that does not fit.

## 4. What the language gets

| Form | Meaning | Step |
|---|---|---|
| `"$name"` | the text of the value of a variable or of a constant | 2 |
| `"$(value)"` | the text of the value of one expression | 2 |
| `string(a, b, …)` | one text from the texts of the values. `string()` is `""`. | 2 |
| `print(a, b, …)` | writes this text to the standard output | 3 |
| `println(a, b, …)` | the same, with a new line at its end | 3 |
| `parse(T, text)` | the number in a text. `T` is a written type of P7. | 4 |
| `tryparse(T, text)` | the number in a text, or `nothing`. Its type is `Union{Nothing,T}`. | 4 |
| `OverflowError` | an exception of Julia, with the field `msg` | 4 |

**The names.** `string`, `print`, `println`, `parse`, `tryparse` and `OverflowError` are then names of the language. A definition with one of these names gets the message of today, such as
"string is a function of the language". The source of Giulia has no such definition.

**Messages:**

| Form | Message |
|---|---|
| `string(shape)` of a struct, an array, a type or an address | `string` takes numbers, `Bool`, `Char`, `String`, `Symbol` and `nothing`, shape gives Shape |
| a value of an open type | the message of today: needs a value of an exact type; test it with `isa` first |
| `$` before another sign than a letter, `_` or `(` | write `\$` for the sign, or `$name` or `$(value)` for a value |
| `"$nameé"` | a name has only ASCII letters; write `$(name)é` |
| `"$(a, b)"`, `"$(a...)"`, `"$()"` | `$(…)` holds one value |
| a value inside the text of a `const` | the message of today: a constant is an integer, `true`, `false` or a text |
| `println(stdout, x)`, `parse(Int, text; base = 16)` | not in the language yet, with the name of the plan |

## 5. The design

### 5.1 A text with values

- **The tree** gets a node `NODE_JOINED_TEXT`. Its children are a text, a value, a text, and so on, with an empty text where two values meet. So the printer gives back the form that the agent wrote, and not a call of
  `string`. The checker and the writer of LLVM treat the node and the call as one thing.
- **The parser.** The lexer already finds the end of a text with `$(…)`, also with a text inside. The parser reads the parts of such a token. A name inside is a use as
  each other one, so `rename`, `uses` and a merge need nothing new.
- **One printed form.** It is `$name` when the byte after it can not belong to the name, and `$(name)` in each other case, such as `"$(count)!"`, because Julia reads `"$count!"` as
  the variable `count!`. An expression in `$(…)` stays in one line.
- **What Julia reads and Giulia refuses with a message:** `"$aé"`, `"$a→b"`, `"$a₁₂x"`, the names `$in`, `$isa`, `$where` and `$struct`, and a comment in `$(…)`.
- **The code of a request** has the number of a thing in the place of its name. In a text, `$name` then becomes `$(var"…")`, because no number can follow a `$`.
- **The code.** The caller puts the parts on its stack: for each one the kind of the value and its 8 bytes. One function of the run process computes the size, allocates the text,
  and writes the bytes. The texts of the parts lie on the stack during the allocation, so a search for free memory keeps them and does not move them
  ([memory.md](../../documentation/package/runtime/memory.md)).
- **The text of a value** is that of `string` in section 3. A float uses `write_float_text` without its type, as
  [part 3 of the plan of the values](../pending/the-language-gets-the-values-of-julia.md#part-3-the-print-of-a-float) proposed.
- **The facts.** A text from values has no effect, changes no value, and is the same for the same values.

### 5.2 The output

**One function of the run process takes the text of a print.** What it does depends on the process:

| Where the program runs | Where the text goes |
|---|---|
| an executable | the standard output, with one `write`. When the system takes only a part, the rest follows. |
| `giulia evaluate` | the field `output` of the answer |
| `giulia explain` | the field `output` of the answer: the text of the run in the program of now |
| a test for `set`, `merge` or `test` | nowhere (P6) |
| `giulia run` | a line such as `{"step": 3, "output": "…"}`, before the line of the state |

- **The limit of an answer** is the one of a value in an answer: the first 5,000 and the last 4,950 bytes
  ([decision 124](../../documentation/design/architecture-decisions.md#124-the-answer-of-a-request-shows-at-most-10000-bytes-of-the-print-of-its-value)). An executable has no limit.
- **A request that fails or crashes** also shows its output, because an agent then needs it most. So this text lies in memory that the instance shares with its backup, as the
  fault of a test does today.
- **A closed pipe,** as in `./hanoi 20 | head`, ends an executable with the signal `SIGPIPE`, as a program in C. Julia throws an `IOError`, which the language does not have before
  [the plan of the files](../pending/a-program-has-tasks-files-and-processes.md). Another error of the output, such as a full disk, ends the run with a reason, and no `catch` takes it.

**The effect (P4).** The owner decided on 2026-12-22 that a test needs no statement for what the system replaces, such as the clock
([the plan of the tasks](../pending/a-program-has-tasks-files-and-processes.md#a-test-that-needs-the-outside)). The output of a test is such a thing. So the summary of a method tells two
effects apart: only a print, or something else outside.

| The method | reaches only a print | reaches a C function without the pure declaration |
|---|---|---|
| a test without a statement | runs, and its result is kept | an error, as today |
| a method with `declares(no_outside_effect)`, or a condition | an error | an error, as today |
| each other method | its fact `no_outside_effect` is a no | the same, as today |

At the safety level 2, the run checks the same where a call selects its method when the program runs. The word of the active declaration then says if a test or a method declared it.

### 5.3 The answer of a test process

A run process that answers through its standard output first moves the answer to another file number, and points the standard output to `/dev/null`. An instance does this today.
So a `write` or a `printf` of a C library can not reach the answer. This holds for the tests ([TestRun.c](../../runtime/TestRun.c)), the functions of the compiler
([FunctionRun.c](../../runtime/FunctionRun.c)) and the report of a fault ([TracedRun.c](../../runtime/TracedRun.c)).

### 5.4 `parse` and `tryparse`

- **The rules** are those of `base/parse.jl` of Julia, in C. If the code is a copy, `THIRD-PARTY.md` gets its notice.
- **A float** comes from `strtod_l` of the C library with the locale `C`. Julia calls the same function. So a C library that sets another locale changes no number.
- **The texts of the exceptions** are those of Julia, byte by byte, because a program can read the field `msg`.
- **`tryparse`** is the same code with another end: it gives `nothing` in place of the exception. Its value has the type `Union{Nothing,T}`, so a program tests it with
  `=== nothing` before it uses the number, as each value of an open type.
- **In an executable,** an exception without a `catch` ends the run with exit code 1 and its text, such as `hanoi: invalid base 10 digit 'x' in "3x"`.

### 5.5 What comes later, and what stays

Step 4 of the plan of the values adds structs, arrays, open types, `print(io, x)`, `show` and `repr`. It needs the parts of this plan: the text with values, the way
of the output, and the text of each plain value. So this plan takes these rows out of that step, and no part of it is work for a short time only.

## 6. The steps

The number of steps is fixed. Each step ends with all tests green, the exact measures of `run-measures.jl` in their limits, the documents up to date, and one commit. Steps 2 to 4
also need a new seed.

- [x] **Step 1: the output has a safe place.** Section 5.3. The compiler does not change.
  *Done when* a test that writes 18 bytes with `write`, and one that writes with `puts`, pass beside other tests, and `explain` of a test that writes and fails gives its report.
  This repairs the fault of section 3 without the other steps. The branch `full-stack` changes two of the three files, so the later one of the two merges the other.
  *Done on 2026-12-22.* `take_answer_file` in [Process.c](../../runtime/Process.c) gives the answers a new file number and points the standard output to `/dev/null`. The three run
  processes use it, and the copy that runs a test closes the new number. The same change empties the standard input of a test, so a test that reads there finds the end of the file,
  as in an instance. The new tests write with `write` and with `puts`, read with `read`, and ask for the report of a test that writes and fails. Before the change, the same
  checks failed with the fault of section 3.
- [x] **Step 2: a text with values, and `string`.** Section 5.1.
  *Done when* the text of 10,000 random values of each type of P2 equals the text of stock Julia; `JuliaReader.jl` and Giulia read each form of section 3 in the same way, or refuse it
  with a message; and 100 rounds of the comparisons `reader`, `printer` and `language` with such texts show no new difference.
  *Done on 2026-12-23,* and built on 2026-12-22. `write_joined_text!` in [LlvmOperation.gl](../../compiler/LlvmOperation.gl)
  writes the parts, and `join_parts` in [Machine.c](../../runtime/Machine.c) joins them
  ([decision 157](../../documentation/design/architecture-decisions.md#157-the-run-process-joins-the-values-of-a-text-and-only-plain-values-have-a-text)).
  The text of 10,000 random values of each type equals that of stock Julia. About 70 forms read the same in both readers, or Giulia refuses them with a message.
  The measures 1 and 3 hold. [text-value-times.jl](../../probe/text-value-times.jl) gave these times on 2026-12-22, one run on 2 cores beside other jobs:

  | Text | Julia, ns | Giulia, ns | Giulia against Julia |
  |---|---|---|---|
  | `string(n)`, a random `Int` | 14.7 | 15.6 | 1.07 |
  | `string(n)`, from 0 to 999 | 9.3 | 7.2 | 0.78 |
  | `"$name: $count"` | 77.0 | 14.6 | 0.19 |
  | `string(x)`, a `Float64` with at most 3 digits after the point | 50.1 | 41.6 | 0.83 |

  With one digit in each step, `string(n)` of a random `Int` took 2.26 times the time of Julia. So the run process writes pairs of digits, eight digits in each step. The small run
  process has 128,896 bytes, 64 more than before the step.

  The first 100 rounds of each comparison gave no difference for `reader`, 7 rounds with one for `printer` and 2 for `language`. All came from the test tools. The check of long lines
  counted a place for a new line in the target of an assignment that fits. The random generator wrote no result type for a function whose only `return` lies in a branch that never
  runs, and the compiler then says that the function gives no value. Both tools are corrected.
  On 2026-12-23, the branch got the closures, the tuples, the calls that waited, the type parameters, the scoped values, the restrictions and `popfirst!`. The seed has 3,117 functions
  in 2,805,962 bytes, and 19 test files with 8,776 checks pass on it. The comparisons `scopes` and `queues` give no difference.

  Then 100 rounds of `printer`, `language` and `reader` ran on this code. Four rounds gave a difference, and none is a fault of this step:

  | Round | What differs | Cause |
  |---|---|---|
  | `printer` 1040 | a line has 110 letters: a default value with a tuple breaks inside the tuple, and the next argument stays in the line | `main` prints the same line |
  | `reader` 1004 | an array has a `-` at the end of a line and a text on the next line: Julia reads both as one value, Giulia refuses it | `main` gives the same |
  | `reader` 1074 | a function starts with `declares(is_side_part(part))`: Julia reads a call, Giulia refuses it | `main` gives the same |
  | `language` 1048 | the compiler says that a function gives no value | the random generator, corrected |

  In `language` 1048, the types select a branch that ends with `error`, so no `return` after it runs, and the function needs a written result type. The generator writes it now.

  Two measures got more than 2 % worse, and the owner accepted both on 2026-12-23. The smallest executable has 151,643 bytes, 4,096 more: the run process grew by 128 bytes, and the
  file goes over the end of a page by 31 bytes. The compiler as a file needs up to 378,256 kB for its own source, 5.2 % more, because the last search for free memory comes at another
  place. For the same source, it needs 380.1 MB with this step and 379.8 MB without it. Five runs of the same code gave 378,256 to 379,536 kB.

  The random programs of `PrinterTest` found a fault that is older than this step: the reader took `Base.: (+)`, and Julia refuses a space after this `:`. The reader refuses it too now.
- [x] **Step 3: `print` and `println`.** Section 5.2.
  *Done when* each row of the two tables of section 5.2 has a test with the real server; a request that crashes shows its output; and the output of an executable equals that of stock
  Julia for the same program.
  *Built on 2026-12-23,* for the values of P2. On that day the owner decided that tuples stay out of this step. The step keeps the seed of the branch `c-memory`, which goes to `main` first.
  [Decision 173](../../documentation/design/architecture-decisions.md#173-a-print-is-an-effect-of-a-method-and-not-of-a-test) has the design, and
  [PrintTest.jl](../../test/PrintTest.jl) the tests. These points were open in section 5.2, and the work on the step decided them:

  | Question | Decision |
  |---|---|
  | How does the summary of a method tell the two effects apart? | The facts `no_outside_effect` and `same_result` have one more value, `FACT_ONLY_PRINTS`. It is a no, but the check of a test accepts it. |
  | What does a method with `declares(same_result)` get for a print? | The same error as with `no_outside_effect`, because `same_result` includes that fact. |
  | How does the run at level 2 know whether a test or a method declared the word? | The word of a test is below 0. A print stops the run only at a word above 0. |
  | Are `println()` and `print()` without a value allowed? | Yes, as in Julia. Both are statements, and a use of their value is an error. |
  | Where does the field stand in an answer? | After `outcome` in `evaluate`, and last in `explain`. A program that prints nothing has no such field. |
  | What does `explain` show when the comparison of the two runs stops early? | The run of the program of now goes to its end after the report, so the text is that of the whole test. It does so only for a test that can print. |
  | Does `explain` show the output of a test that passes? | No, because it runs nothing then. `giulia evaluate <name> 'test_steps()'` shows it. |
  | What does a full output do when the pipe does not wait? | The executable waits with `poll`, and loses nothing. |
  | What does a test with `declares(outside_effect)` that only prints get? | A warning that the `declares` is not needed. |

  The random programs of the comparisons print too: `executables` compares the output of a file with that of stock Julia, `instances` the field `output`, and `conditions` the
  declarations that a print breaks.
  `questions` counts the functions that only print.

  Facts of the work:

  - A run of the other 49 test files on 2026-12-23 passed, but for `KeptAnswerTest`. It found no wrong answer. A print gives two facts a new value, so the seed 25 has too few functions with
    a declared fact, and none of the seeds 25 to 35 has enough of each kind. The work before this step on `main` changes the same random programs, so the seed comes after the last merge.
  - The word of a test is below 0 at level 2, so each check for a C function and for a write of the memory of C must ask whether the word is "not 0". A branch that asks for "at least 1"
    merges without a conflict, and then no such call stops a test. `PrintTest` has a test for this.
  - A print of stock Julia lets another task run when the output is a terminal or a pipe, and not when it is a file. Three runs of each kind on 2026-12-23 showed this. A print of Giulia never
    does it, so its order is one that stock Julia gives. The tests compare the output of tasks only with a file.
- [x] **Step 4: `parse` and `tryparse`, and the proof.** Section 5.4.
  *Done when* 10,000 random texts for each type, half of them wrong, give the number, the exception with the same `msg`, or the `nothing` of stock Julia; and the program of section 1 comes into
  the repository as [`example/hanoi.gl`](../../example/hanoi.gl). Its executable gives the output of stock Julia for 1 to 10 disks. The report of the step has the measures of section 7.
  *Built on 2026-12-23.* The step keeps the seed of the branch `c-memory`: with it, `SeedTest` passes and `CloneTest` needs 11.6 % of the budget.
  [Decision 176](../../documentation/design/architecture-decisions.md#176-the-run-process-reads-a-number-from-a-text-as-julia-does) has the design, and
  [NumberTextTest.jl](../../test/NumberTextTest.jl) the tests. It uses the fixed numbers 139 for the entry of the machine, 91 for the helper, and 36 and 37 for the faults, because other
  branches have the numbers before them.

  Facts of the work:

  - The Julia of this machine and v1.14.0-beta2 read numbers with `base/parse.jl` and `base/parsers/`, and not with `strtod`, as section 5.4 says. The results are the same, but Julia is
    faster than the C library. So the run process got a short way too.
  - The short way for floats gave the bits of `strtod` and `strtof` in each of 8.9 million random reads.
  - `isspace` of Julia accepts some characters with too many bytes, such as `"\xe0\x80\xa0"`, so `parse` accepts them too.
  - Each of the 64 test files passes. The random programs of `KeptAnswerTest` call `parse` too, so the test got the seeds 7056 and 7066. Their counts are at least two times each limit.
  - The comparisons `language`, `executables`, `conditions` and `memory` with 8 rounds each, and `questions` with 16 rounds, give no difference. Their seeds start at 5101.
  - `instances` with 8 rounds stops at the seed 5107, by a fault of its model that `main` has too: the print of Julia asks for `sizeof`, which stops for a struct below `AbstractString`.
    With the correction of the branch `instance-faults`, the seeds 5107 to 5111 give no difference.

  [number-text-times.jl](../../probe/number-text-times.jl) gave these times on 2026-12-23, one run on 2 cores beside other jobs:

  | Call | Text | Julia, ns | First code, ns | Now, ns | Now against Julia |
  |---|---|---|---|---|---|
  | `parse(Int, text)` | a random `Int` | 8.3 | 26.0 | 8.2 | 1.00 |
  | `parse(Int, text)` | from 0 to 999 | 4.7 | 8.5 | 5.9 | 1.26 |
  | `tryparse(Int, text)` | a random `Int` | 8.8 | 26.7 | 9.7 | 1.10 |
  | `tryparse(Int, text)` | a random `Int` and an `x` | 8.9 | 29.5 | 15.4 | 1.73 |
  | `parse(Float64, text)` | at most 3 digits after the point | 9.9 | 40.0 | 10.4 | 1.05 |
  | `parse(Float64, text)` | 16 or 17 digits | 15.5 | 52.8 | 16.8 | 1.08 |

  The measure 2 holds. For the measure 4, the towers of Hanoi with 20 disks print 1,048,575 lines to `/dev/null` in 0.12 s, the best of 5 runs. Julia needs 0.24 s with its start.

## 7. The measures

The limits are proposals of the assistant. Nobody measured them.

| | Measure | Limit |
|---|---|---|
| 1 | `string(n)` of a random `Int`, and `"$name: $count"`, against Julia | 1.5 times the time of Julia, as for each function of the library |
| 2 | `parse(Int, text)` and `parse(Float64, text)`, against Julia | 1.5 times the time of Julia |
| 3 | the small run process of an executable | 4,096 bytes more than before this plan |
| 4 | 1,048,575 calls of `println` to `/dev/null` | a report. The program with an own call of `write` for each line took 0.16 s, one run on 2026-12-22. |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

**The limit of measure 3 does not hold, and the owner accepted the larger sizes on 2026-12-23.** The small run process without its symbols has these sizes:

| | Bytes of the file | More than before the step | More bytes of code |
|---|---|---|---|
| Before step 3 | 141,592 | | |
| With step 3 | 149,784 | 8,192 | 1,242 |
| With step 4 | 153,880 | 4,096 | 6,581 |

The linker puts code and data on pages of their own, so a file grows in steps of 4,096 bytes. In step 4, 2,664 bytes of the code make `parse` about as fast as in Julia.

The run process is a part of each executable and of `giulia`, so these files grow too. The owner approved this on the same day, before the report had the numbers of this table:

| | Before step 3 | With step 3 | With step 4 |
|---|---|---|---|
| An ordinary executable that only gives a number | 159,835 | 168,027, 5.1 % more | 172,123, 2.4 % more |
| `giulia` | 409,656 | 422,528, 3.1 % more | 435,736, 3.1 % more |

The executables of `GrownArray` and `Shapes` grow by 8,192 bytes with each step, to 181,537 and 183,329 bytes. The compiler needs up to 415,700 kB for its own source, 2.4 % over the
record on `main`, of which 0.7 % comes from these steps. The owner accepted these three values too.

With step 3, a new instance has 184 kB of memory alone, one page of 4 kB more than before. The owner accepted this on 2026-12-23. The limit of the table is 512 kB.

## 8. Not in this plan

- **The text of a struct, an array, a type or an exception,** `show`, `repr`, `sprint` and `print(io, x)`: step 4 of the plan of the values.
- **`"""…"""`,** `"a" * "b"`, `join` and `split`: steps 4 and 5 of the plan of the values.
- **`parse` and `tryparse` with a `base` or for a `Bool`:** step 5 of the plan of the values.
- **`stdin`, `readline`, `stderr` and files:** [the plan of the files](../pending/a-program-has-tasks-files-and-processes.md).
- **The output as a part of a test,** such as a test that compares what a function printed. It needs `sprint` or `redirect_stdout`.

## 9. Risks

- **An own function with one of the new names.** A program that has a function `string` or `parse` gets an error when its store takes a Giulia with this plan. The agent then renames the function,
  which compiles nothing.
- **Three open branches change the numbers of the names of the language:** `own-operations`, `closures` and `c-memory`. Each merge gives them new numbers and needs a new seed. So steps 2 to 4 come after
  `own-operations`, and of two branches, the one that lands later merges the other.
- **An agent reads the output of `evaluate` as the result.** The fields `value` and `output` have two names, and [command-reference.md](../../documentation/guide/command-reference.md) shows both.
- **A `println` that stays in a program.** It costs time in each test and shows nowhere. `giulia list main println` finds each one.
