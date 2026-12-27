# The language takes more code of Julia as it is

> **Status (2026-12-26):** approved by the owner on 2026-12-26, with its proposals P1 to P12 and the five decisions of [section 12](#12-the-questions-that-only-the-owner-can-answer). No step is started. All steps wait until the JSON editor runs in
> Giulia, and each start needs the word of the owner. A row of a table names its commit and its cores. Where it names none, the number comes from the text of a program or of the converter.

## 1. The goal

A converter translates the projectured editor from Julia to Giulia. Where Giulia refuses code that Julia accepts, the converter writes another form. Each such form is a special
case, and some of them make the program slower. This plan answers one question:

**Which changes of Giulia remove most of these cases, and how does each change keep the compile of a small edit correct and fast?**

The numbers come from one program: a key press in a JSON document. There are two texts of it:

- **The first text** (converter 9fed773f9) has 4,712 methods, 470 structs and 55,005 lines. The converter refused 209 more definitions, each with its reasons. Giulia did not see this text as a whole.
- **The second text** (converter 61c592e0b) has 5,517 definitions. Giulia 8801078c9 takes it without an error, and 128 of its 131 tests pass. 190 of its methods only stop with an error, because the converter has no body for them.

A number without a name comes from the first text. The converter has 8,944 lines (`tool/converter/source` and `support`, caa3c7382).

### The three large changes

**A constant with a computed value.** Giulia takes only a written value, so the converter writes a function. Each use then computes the value again.

```julia
const WHITE = make_color(255, 255, 255)          # Julia. Giulia: refused

function color_white()                            # what the converter writes: 73 constants, 252 uses
    return make_color(255, 255, 255)
end

const WHITE = make_color(255, 255, 255)          # what Giulia would accept: computed one time
```

**An open type,** which is a type that only the run knows. Most forms work today ([section 5](#5-open-types)). Two groups are left: a method that calls itself, and a place with values of two types.

```julia
function get_depth(x::Node)                       # Julia. Giulia: "calls itself and has no written result type"
    if x.child === nothing
        return 0
    end
    return get_depth(x.child) + 1
end

function get_depth(x::Node)::Int                  # what the converter writes: the type that Julia finds, or `Any`
```

**A local function with more than one method.**

```julia
function draw(item)                               # Julia. Giulia: "a local function has one method, and show_part has one before this one"
    show_part(x::Int) = x + 1
    show_part(x::String) = length(x)
    return show_part(item)
end

function draw(item)                               # what the converter writes
    show_part = function (value)
        if value isa String
            return length(value::String)
        elseif value isa Int
            return value::Int + 1
        end
        throw_method_error()                      # a function of the converter
    end
    return show_part(item)
end
```

Giulia would accept the text of Julia in all three cases.

### What the numbers say about the gain

| Change | What it removes in the key press program |
|---|---|
| a computed constant | 73 functions that compute a value at each use. 70 of them are in the second text too, with 499 uses. Two of them, the font tables, cost 37 % of a draw of the window: 13.9 ms, and 8.8 ms when each table is computed one time ([the numbers](#the-two-font-tables)) |
| a method that calls itself | about 267 written result types in the second text ([the count](#the-written-result-types)) |
| a place with two types | in the second text: 28 written result types of methods with results of two types, 20 methods with such a variable, and 15 calls that give a list its type when the program runs |
| a local function with more methods | 1 function; 18 methods in the whole editor (converter f9d0c0a96, Giulia cfcf3a96) |
| the simple forms of this plan | 19 of the 190 methods that only stop. In the first text it was 45 of 209 definitions. The converter and Giulia got forms for most of the others |

**So the two large gains are different.** The methods that call themselves remove the most special cases. The constants remove the most time that we know. Giulia accepts most other forms for open values today.

### The written result types

The first version of this plan said 24 written result types. That was wrong. The converter writes most of them only after Giulia asks, and the first text is from before these questions.

I counted them again on the second text (Giulia 8801078c9, 2 cores). I took all 463 result types of the converter away, gave back those that Giulia asked for, and repeated this until no error was left. I did not touch the types of the 190 methods that only stop.

| Written result types of the converter | Count | `Any` among them |
|---|---:|---:|
| all | 463 | 198 |
| Giulia needs them: a method calls itself (about 267), or its results have two types (28) | 295 | 137 |
| Giulia does not need them today | 168 | 61 |

- **With the 295 types the program has 0 errors, and the same 128 of 131 tests pass.** So the converter can drop 168 types without a change of Giulia.
- **295 is not the smallest number.** Giulia names each method of a circle, and I gave a type to each one that it named. Where a function has methods with the same count of arguments, my script sometimes gave a type to all of them.
- **The circles are small.** In 209 of 275 messages a method calls only itself, and the longest message names 6 methods. A circle can be larger than its message, so step 1 counts them in the compiler.

### The two font tables

The session "Giulia projectured" measured these times on 2026-12-26. The tables are the list of the font faces and the path of each file (`_FONT_FACES` and `_FONT_FACE_PATHS`).

| One draw of the window | Giulia | The same text in Julia 1.12.7 |
|---|---:|---:|
| each use computes the table (converter 12a9a8d41) | 13.9 ms | 10.8 ms |
| the start of the program computes each table one time (converter e32fd0f9d) | 8.8 ms | 6.9 ms |

*How:* Giulia 6c73b2d24, a local merge, as an executable at the safety level 2, on 2 cores. SDL drew into memory. Each number is the median of 101 draws, and the middle one of 9 such runs.

**The converter has a form for these two tables already,** on the branch `json-window` of the editor: a scoped value beside the function, which a `with` sets at the start. It works only for the constants that a person names in the rules, after a profile showed
them. Each start computes them, and so does each test that can reach them. Computed constants take its place.

## 2. What other plans have

This plan does not plan these again. It names them, because the converter needs them too.

| Subject | Where it is planned |
|---|---|
| calls with open values, a type as a function, a type with a part from a variable (10 definitions) | [plan B](a-call-selects-its-method-when-the-program-runs.md), its step 4.5 is open |
| a list or a set from a rule, `zip`, `pairs`, `@view`, `strip`, `replace`, `unique!` and the other functions of its table (42 definitions) | [plan A](the-language-gets-the-values-of-julia.md), parts 4.2, 4.3, 5.2 and 5.3 |
| matrices: `Array` and `undef` in the refused list are one struct with a matrix (15 definitions) | plan A, part 4.5 |
| **regular expressions** (14 definitions). They are no simple form: they need an engine in the library, a value for a pattern, one for a match, and the literal `r"…"` | plan A, part 4.5 |
| `a ? b : c`, a block as a value, a function without `return` | [the simple forms](a-program-keeps-the-simple-forms-of-julia.md), 4 steps |
| the same answer for each order of the methods | [the compiler names all](the-compiler-names-all-and-never-picks-one.md) |
| `stdout` | [the tasks, files and processes](a-program-has-tasks-files-and-processes.md) |
| the time and the memory of the editor in Giulia and in Julia | the plan "the same JSON editor is measured in Giulia and in Julia" of the editor |

**Out of scope,** as the request says: code as a value (`Expr`, 22 definitions), a module as a value (13), and questions about the methods and modules of the program (15).

## 3. The four rules, and what holds today

1. The order of the definitions, in the text and into the store, never changes the meaning, the errors, the warnings or the output.
2. A definition at the top level has no side effect when it enters the store.
3. One step or many small steps give the same result.
4. A change compiles again only what depends on it, and always all of that.

**Three things that Giulia has already carry these rules.** Each answer of the compiler has a record of what it read. An edit computes again only the answers whose record differs
([decision 5](../../documentation/design/architecture-decisions.md#5-the-compiler-records-what-it-reads)). A call with an open value finds its method in a block of its own, so a new method changes
this block and no caller. The run looks into the block at the next call ([decision 106](../../documentation/design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)). And a test keeps the list of the functions that it ran.

**What an edit costs today.** Each row is one `giulia set` in a program with 200 functions that use the thing, and 200 tests (3e5588f5c, server on 2 cores, one run each):

| Edit | Compiled | Tests | Time |
|---|---:|---:|---:|
| a new method of a library function, `lpad(::Money, ::Int)`, that no call uses | 0 | 0 | 12 and 67 ms |
| a new method of a function with open calls, the same result type | 0 | 0 | 28 and 110 ms |
| the same, but another result type, so the result of each call becomes `Any` | 1,011 | 200 | 1,832 ms |
| another value of a constant with a written value | 400 | 200 | 454 ms |
| another value in a small function, as the converter writes a constant | 201 | 200 | 398 ms |
| another first value of a scoped value | 1 | 200 | 146 ms |

**Rule 1 has a known fault.** I gave four small programs to a store, each one in 8 random orders. Four of the orders were one step, and four had one step for each definition. The two programs without an error gave one answer.
The two programs with an error gave two answers: another method in `error_in`, and another member of a circle. Both are cases of the plan [the compiler names all](the-compiler-names-all-and-never-picks-one.md). So no step
here can prove rule 1 for programs with errors before step 2 of that plan is on `main`.

## 4. Constants

### The alternatives: when is the value computed?

| | Alternative | For | Against |
|---|---|---|---|
| A | **At the first use, one time in each process** | A process pays only for what it uses. A test records what the computation ran. | Each use needs a load and a comparison, about 1 ns, as the read of the first value of a scoped value. |
| B | At the start of each process, in the order of the dependencies | A use is one load. | Each test is a process of its own, so each one pays for all constants. The packages of the editor have 1,471 constants with 6.8 MB of values. One exception stops every start. Open calls hide a part of the order. |
| C | In the server after the edit, and the value is stored | A process pays nothing. | The server runs code of the program at an edit, which breaks rule 2 when the check has a gap. It needs a new kind of stored data with addresses, and [GAR-CODE-HOLDS-NO-ADDRESS](../../documentation/rule/architecture-invariants.md) forbids addresses in the code. |
| D | At each use, as the converter does | Nothing to build. | 37 % of a draw. |
| E | A scoped value that the start sets, as the converter does for the two font tables | Nothing to build in Giulia. | A person must find and name each constant. Each start and each test pays for it. |

**The owner chose A on 2026-12-26.** It is the mechanism of the scoped values with one more use. So the record of a test, the edit of a live program and the report of a fault need few new rules.

### The proposals

- **P1. The compiler makes the method `value WHITE()` from the definition.** The list of the scoped values gets an address for this method. An address of 0 says that there is no value yet. A use reads the address. When it is 0, the use calls
  the method and keeps the result. A written value, such as `3` or `"a"`, stays in the code of its reader, as today. *Cost:* the parser, the checker, the text of the code, the run process and both servers.
- **P2. The computation has no effect outside of the program and gives the same result each time.** The compiler has both facts of each method.
  - The fact is *no*: the edit gives an error, and it names the cause, such as `print` or `time_ns`.
  - The fact is *unknown*, for example behind an open call: the constant counts as `declares(same_result)`. The run then ends at the first step that breaks it. This check exists for each `declares`, and it runs at the safety level 2, as in the tests.
  - **Unknown is the normal case.** The session "Giulia converter 2" asked for the facts of 70 constants of the program (Giulia 8801078c9, converter 517909af3). 28 have no effect and the same result, for sure. For 42 the
    compiler does not know it, because a call selects its method in the run. In 21 of them this call is the division of an open value in a color. The compiler found an effect in none. So a rule that refuses *unknown* would take only 28 of the 70 constants.
  - *Risk:* at the levels 0 and 1 an executable has no such check, as for each other `declares`. This now concerns 42 of the 70 constants, and not a few.
- **P3. The value can not change, and a write into it ends the run** with the name of the constant. No `catch` takes this end. After the computation, the run process moves the value into memory of its own and
  makes this memory read-only. Nothing else holds the value at this moment, so the move changes nothing that a program can see. `objectid` stays, because it does not come from the address. The run process
  handles the signal of such a write already, for a full stack.
  - *Gain:* a search for free memory does not look at the constants. With the constants of the editor, one search needs 6.2 to 8.1 ms, and 3.4 to 4.0 ms without them. These are numbers of a trial program with the values of the editor ([plan C](the-program-gets-its-memory-back.md)).
  - A direct write, such as `push!(NAMES, "a")`, is an error at the edit.
  - A value that must change stays a scoped value, as the converter writes a `Ref` today.
- **P4. The type is that of the result, or a written one:** `const NAMES::Vector{Any} = make_names()`, which Julia accepts too.
- **P5. A circle is an error.** When the compiler knows the calls, each constant of the circle gets an error that names all of them. When an open call hides a part, the run ends when a constant needs its own value.

**An exception in the computation** goes to the code that uses the constant, and the next use computes again. Julia stops the load of the package instead. So a wrong constant shows later than in Julia, but always with the same exception.

### What happens with a value that can change?

**The owner chose a on 2026-12-26.** 20 of the 73 constants hold a list or a table: 10 lists of gestures, 6 immutable lists or tables, and 4 palettes. The two font tables are among them.

```julia
const FONTS = String["Sans", "Mono"]
push!(FONTS, "Emoji")                             # Julia changes the constant for all code that runs later
```

| | Alternative | What it means |
|---|---|---|
| a | **P3: accept it, and a write ends the run** | All 73 constants work. The error can come late, in the run. |
| b | Refuse each type with a list, a table or a mutable struct inside | No surprise in the run, but 20 constants stay functions, with the font tables. |
| c | Accept it, and a write changes it, as in Julia | The result of a test then depends on what ran before it. This breaks rule 3 and the kept results. |

With a, a program that runs to its end gives the result of Julia.

### The questions about edits

- **Which change makes the value old?** A change of the definition, or of any function that its computation ran. The record of a test has these functions, so the test runs again. A live program keeps the same list for each
  computed constant. An `update` drops the values whose list has a changed function, and the next use computes the value again. An object of the old value that a variable holds stays as it is.
- **What compiles again?** Only `value WHITE()`, while the type stays, as for a scoped value today (1 function in the table of section 3). When the type changes, each reader compiles again.
- **Rule 1:** the first use starts the computation, and it can start others. No order of the text is a part of this. The moment can not be seen, because the computation has no effect.
- **Rule 2:** the edit compiles the method and does not run it.

## 5. Open types

### What works today, and what does not

I ran small programs in stock Julia and in Giulia (3e5588f5c). Julia accepts each one.

| Place with an open value | Giulia today |
|---|---|
| a loop, a range with an open end, `enumerate`, an index, a write to an index, an operation, a call, `a, b = value`, `f(items...)`, a condition | accepted, and the run decides |
| a method that calls itself, without a written result type | refused |
| a variable, or the results of a method, with two types | refused: "x is Int, the value gives String" |
| `x::Any = 1`, a variable with a written type | refused |
| `[Circle(1), Square(2)]` and `[1, "a"]` | refused; with open values, the run ends |
| a call of a method that always throws, as a value | refused: "gives no value" |

So this plan has no change for a loop, an index, a call and an operation. In the table `ANSWER_FORMS` of the converter, no definition of the program uses the forms for `:open_loop`, `:open_parts`, `:open_list` and `:open_zip` any more. Six definitions use the form for `:open_operation`.

### A method that calls itself

| | Alternative | Result for `get_depth` | For | Against |
|---|---|---|---|---|
| A | **The compiler solves all methods of a circle together** | `Int` | exact types, fast code, the text of Julia | An edit in a circle checks the whole circle again. |
| B | A call inside a circle gives `Any` | `Any` | one pass, very small | Each value gets a box, and callers get an open type without a word about it. |
| C | A written type, as today | the written one | nothing to build, and an edit stays local | 267 written types in one program, and each program from Julia needs them. |

**P6. The compiler does A, and a written type stays possible.** It takes its method out of the circle, so a programmer can cut a circle that makes edits slow.

1. At the start, no method of the circle has a known result.
2. In each round, the compiler checks all methods with the results of the round before. A path ends at a call without a known result.
3. A result only grows: nothing known, then a type `T`, then `Union{Nothing,T}`. Two other types give the error of today, which asks for a written type.
   When a round gives an error, no result or a narrower type, the method keeps its result of the round before.
4. The rounds end when nothing changes. Each result grows at most three times, so a circle of `n` methods needs at most `3n + 1` rounds. The errors count only then.
5. A method that has no result at the end never comes back, and counts as a method that always throws (P7).

- **Why the first method does not matter:** each round computes all methods from the same results. The first round always starts from "nothing known", and never from an old answer. The members of the circle come from the rule of
  the plan [the compiler names all](the-compiler-names-all-and-never-picks-one.md), so its step 2 comes first. One more property must hold: an argument with a wider type never gives a narrower result. A random test checks it.
- **Edits:** the circle is one answer with a record. Today an answer from a circle has no record, so the compiler computes it at each edit that can reach it. When the result types stay, no caller outside is checked.
  [The comparison by rounds](#an-edit-in-a-circle-the-comparison-by-rounds) finds out with a few checks whether they stay.
- **Risk:** the whole editor can have large circles through open calls. In the key press program, the longest message names 6 methods. The probe below counted the circles of the JSON editor: the largest one has 96 methods. The limit: an edit in a circle of 100 methods is checked in 100 ms on one core. If it does not hold, B is the reserve for circles above a written size.

#### An edit in a circle: the comparison by rounds

**The owner asked on 2026-12-26** whether the compiler can keep the solution of a circle when a new text leads to the same constraints between the types, and asked for this section and a probe. The form with the rounds is a proposal of the assistant.

**The problem.** Most edits of a method change no result type. But with P6 alone, an edit of one method of a circle checks each method of the circle again, in each round.

**Why the compiler can not compare constraints alone.** The constraints of a method are what its result needs from the results of the others. In `area(step_down(n))`, the type of `step_down` selects the method of `area`. So the compiler knows
the constraints only when it knows the types, and it finds both together.

**The rule.** The answer about a circle keeps the results of each round. After an edit of one method, the compiler checks only this method, with the results that it read in each round. When it gives its old result in each round, the
old solution stays. This is exact: each round computes from the round before only, so equal results in each round give an equal end.

```julia
function find_even(n::Int)
    if n < 0
        return nothing
    end
    if n == 0
        return 0
    end
    return find_odd(n - 1)
end
function find_odd(n::Int)
    if n == 1
        return 1
    end
    return find_even(n - 1)
end
```

| Round | `find_even(Int)` | `find_odd(Int)` |
|---|---|---|
| before the first | not known | not known |
| 1 | `Union{Nothing,Int}` | `Int` |
| 2 | `Union{Nothing,Int}` | `Union{Nothing,Int}` |

- **An edit that changes no type:** `n < 0` becomes `n < 1`. The compiler checks `find_even` one time for each result of `find_odd` that it read, and `find_odd` not at all.
- **Why the last round is not enough:** an edit takes the block with `return nothing` away. With the last results, `find_odd` gives `Union{Nothing,Int}`, so `find_even` gives `Union{Nothing,Int}` as before. The old solution fits, and it is
  wrong: each method has `nothing` only because the other one has it. In round 1, `find_even` now gives `Int`. So the comparison by rounds sees the difference, and solves the circle again to `Int` for both.
- **When a round differs,** the compiler solves the circle again from "nothing known". A method is checked only when it reads a result that it did not read in an old check, because its old checks stay.
- **What the record needs:** for each method of the circle and each different set of results that it read, the result that it gave. This is a question for each method and each round. Its record names the results of the round before, so the questions of
  the compiler find the equal answers without a new mechanism.

**Three rules that the probe found.** Without them, the rounds give wrong answers or do not end:

1. **An error in an early round says nothing yet.** `parse_expression!` has a `provides` that names the result. Before the first round it has no result, so its check gives an error. Such an error counted at first, and 92 methods of the compiler then never got a type.
2. **A result never gets smaller.** With `Nothing` as the result of round 1, code of a caller can look as if it never runs. A closure in this code then has no type, and the caller gets an error. When the caller lost its result for this error, the circle started again, and the rounds
   of the JSON editor did not end. So points 3 and 4 of P6 keep the last result, and count the errors at the end.
3. **The comparison covers each answer that others read about the edited method, and not only its result type.** When a method gives no value, its caller asks if the method has a `return` with a value (`never_comes_back` in [Selection.gl](../../compiler/Selection.gl)). An edit that takes
   this `return` away can keep the result type and change the callers. The type of a closure that the method makes is another such answer. The first form of the probe compared only the types, and gave a wrong solution for one edit of the JSON editor. In the
   compiler, each such answer is a question with a record, so this rule needs no code of its own.

**The probe** ([rounds-of-a-circle.jl](../../probe/rounds-of-a-circle.jl)) runs the checker of the compiler in Julia. It takes the written result types of the circles away, solves the circles in rounds, and changes one method at a time. It ran on 2026-12-27 on 996c70bbf:

| | The compiler | The JSON editor with its library |
|---|---|---|
| functions | 3,627 | 5,212 |
| methods in a circle of result types, and how many of them have a written type | 490, 330 | 646, 474 |
| the largest circles | 105, 72, 57 and 20 methods | 96, 19, 15 and 8 methods |
| rounds, with the one that changes nothing | 7 | 6 |
| checks of a method for the whole solution | 1,203 | 1,531 |
| written types that the rounds find again | 330 | 266 |
| written types that get another result | 0 | 85, 39 of them with a written `Any` |
| written types that must stay, because the method has an error without them | 0 | 123 |

**The edits.** For the compiler, 442 real edits come from its history, each one taken back, and 400 are random: another number, another operator, a statement that goes away, an `if` that goes away. The JSON editor has 400 random edits. An edit that gives its own method an error does not count:

| | The compiler | The JSON editor |
|---|---|---|
| edits that count | 766 | 367 |
| the method gives its old results in each round, so the old solution stays | 722 (94 %) | 334 (91 %) |
| a round differs, and the solution is the same | 37 | 5 |
| another solution | 7 | 28 |
| the old solution fits the last results and is wrong | 1 | 18 |
| checks of a method for each edit, by rounds | 2.5 | at most 14.1 |
| checks of a method for each edit, when the whole circle is solved again | 116.8 | 81.4 |

- **The proof:** for each of 742 edits, the probe also solved the circles from nothing, without any old check: the 442 real edits, 100 other random ones of the compiler and 200 other ones of the JSON editor. Each round was equal.
- **An example from the compiler where the last round is not enough:** `parse_branch!` calls `parse_if!`, and `parse_if!` calls `parse_branch!`. After an edit takes an `if` away, each one has the type `Node` only because the other one has it, and neither comes back. The last results still fit. The rounds find it with 4 checks.
- **The numbers of the JSON editor are an upper limit.** The probe compares the whole text of a method where another check reads a closure of it. So some edits have 108 to 515 checks, although the old solution stays. The middle edit of each kind needs 0 to 3 checks when the solution stays.
- **The time, calculated and not measured:** a check of a method takes about 0.6 ms, from the first check of 18,153 functions in 11.1 s. The whole circle of 105 methods needs 300 checks, about 180 ms, which is over the limit of 100 ms. The comparison by rounds needs about 1.5 ms when the solution
  stays. When a result changes in a large circle, its callers need new checks in each case: up to 285 checks in the JSON editor, about 170 ms.
- **The written types do not all go away.** 123 of the 474 written types of the JSON editor must stay with this form of P6. The most common reasons: a method that can fit has no `return` with a value, and the results have two types that are no union with `Nothing`. Some of the 85 other results are better than the
  written type, such as `Type` for `Any`, and some are worse, such as `Any` for `Bool` at `haskey(ImmutableTable, Any)`. So the converter keeps the written type where the solution is wider.

**The recommendation** *(a proposal of the assistant, not built)***:** step 6 has the comparison by rounds from its start. Without it, the largest circle of the compiler and probably that of the JSON editor break the limit of 100 ms at each edit. It needs no new mechanism beside the questions, and the three
rules belong to P6 in each case. Only the last round to compare is no choice: it gives a wrong type in 19 of 1,133 edits.

```bash
julia --startup-file=no probe/rounds-of-a-circle.jl compiler 400          # about one minute, 1.3 GB
```

**P7. A call that never comes back can stand as a value.** `x = fail("no size")` ends the path there, as `throw` does. The compiler knows today that such a method gives no value. When the method gets a `return`, its result type changes, and its callers are checked again.

### A place with values of two types: a warning or an error?

```julia
limit = 1
limit = "none"
```

| | Alternative | For | Against |
|---|---|---|---|
| A | An error, as today | A mistake shows at the edit. | Each program from Julia needs another form. |
| B | The variable gets the type `Any`, with a warning | The text of Julia works. | The mistake runs. The next error is far from its cause. The callers get slower code. |
| C | **An error, and the programmer can write `limit::Any = 1`** | The mistake still shows, and the text says what the programmer wants. Julia accepts the form. | The converter keeps one case. |

**P8. The owner chose C on 2026-12-26.** The error names the form to write. B would free up to 48 methods of the second text, which is 1 of 100: 28 with results of two types, and 20 with a variable. In 9 of these 20, the converter made the variable itself. The converter can write
the form of C without a person, so I prefer the error that shows a mistake. The rule holds for the results of a method too, where `::Any` works today.
The plan of the simple forms has the same rule for `a ? b : c`, so both stay equal.

**P9. A list of values with two types gets the type of Julia.** `[Circle(1), Square(2)]` is a `Vector{Shape}`, and `[1, "a"]` is a `Vector{Any}`. With open values, the run finds the type in the same way. There is no warning: the type of the list
stands in each message about it, and a wrong use gives an error.

- **Where warnings are stored, and when they go away:** in the answer about the function that has the place, as today ([decision 112](../../documentation/design/architecture-decisions.md#112-a-call-that-can-stop-the-run-for-two-methods-without-a-winner-gets-a-warning)). An edit computes this answer again
  when something that it read changed, so the warning goes away with its cause. This plan adds no warning.
- **How much does the program grow?** Each method that an open call can reach gets about 3 small functions more. In the program of section 3, 401 functions with open calls gave 1,004 blocks of machine code, and 400 functions with exact calls gave 414. P6 makes types more exact, so
  it removes such blocks. P8 and P9 add them only where the program has an open value. Step 1 measures the size of the editor.
- **What compiles again when a new method comes?** Nothing, while the result type of the open call stays. When it changes, all callers compile, 1,011 functions in section 3. A written result type for the new method avoids this.

## 6. Local functions with more than one method

| | Alternative | For | Against |
|---|---|---|---|
| A | The compiler joins the methods into one with a test for each type, as the converter does | small | One result type for all methods, so an `Int` and a `String` become `Any`. The rule for the best method exists two times. |
| B | **The type of the local function gets a method for each one** | It is the rule of a struct with methods of its call, which Giulia has ([decision 142](../../documentation/design/architecture-decisions.md#142-the-call-of-a-value-finds-its-code-in-the-description-of-the-type-of-the-value)). Each method has its exact result. | more work in the checker of closures |
| C | The programmer writes a struct with two methods | works today | another text than in Julia |

**P10. Giulia does B, as the last large change.** The gain is 1 function here and 18 methods in the whole editor.

- **All methods are known at the place of the definition.** They stand in one block of one function. So a new one is an edit of this function, and only this function and its tests need work. Two methods without a winner are an error at the edit.
- `options...` and a keyword in a local function come with this step, because such a call selects its code by the given keywords, as a call of a method does.

## 7. The simple forms

I checked each form at 3e5588f5c. *List* is the count of the 209 definitions of the first text that name it, and *Stops* is that of the 190 methods of the second text. These work today and leave the list: keywords such as `options...` in a method, `parse(Int, text)`, `string(n; base, pad)`, `something`, and a union as a value.

| Form | List | Stops | Where it goes |
|---|---:|---:|---|
| `isidentifier` 5, `uppercasefirst` 3, `codeunits` 3, `lstrip` 2, `isuppercase` 2, `iscntrl`, `isspace`, `parse` with a base 1, `cmp`, `chopsuffix`, `getkey`, `summary`, `ntuple`, `isinteger`, 6 functions of numbers such as `hypot`; `merge` of tuples with names | 24 | 20 | step 3, the library. No plan names them, except `lstrip` and `merge`. |
| `[a; b; c]` | 0 | 0 | step 3, the reader; it is `vcat(a, b, c)` |
| `write(io, 'a')`, `write(io, a, b)` | 0 | 0 | step 3, a method for each |
| `missing` | 10 | 2 | step 4 (P11) |
| `Union{}` as a type and as a value; `MethodError(f, args)` | 12 | 4 | step 4 |
| own methods of `convert`, and `convert(T, x)` | 8 | 1 | step 5 (P12) |
| a list from a rule 12, `strip` 12, `replace` 6, `@view` 5, `unique!` 3, `zip` of texts, `pairs`, `collect` of an own list type | 42 | 34 | plan A |
| `Array` 14, `undef` 6 | 15 | 8 | plan A, matrices |
| a computed type as a value | 10 | 9 | plan B, step 4.5 |
| `a ? b : c` | 0 | 0 | the plan of the simple forms, step 3 |
| `@something` 2, `IndexStyle` 2 | 4 | 2 | the converter. The first is a macro that it can expand. The second only tells Julia how to loop. |

**P11. `missing` is a value that a program can store, print, give to `ismissing`, and compare with `===` and `isequal`,** which give `true` or `false` as in Julia. An operation such as `missing == 1` ends the run, where Julia gives `missing`. The owner chose this on 2026-12-26.

- *What the editor needs:* its kernel and its platform use `missing` only as a mark. The source `adapter/dataframes` needs more in one place: a filter that the user types, such as `age > 30`, hides a row whose age is `missing`. That filter compiles
  Julia code when the program runs, which Giulia does not have. So P11 alone does not decide whether this part can move.

- *The other way:* all rules of Julia. Then `a == b` with open values can give a `Bool` or `missing`, so each open comparison of each program gets an open result. It can still come later, because only an end of the run changes.

**P12. An own method of `convert` works at each place where a number changes its type today:** a field, an element, a written result type. *Decided on 2026-12-27:* it follows both rules of Julia, so a written `convert(T, x)` uses it too.

- **At a place,** Julia does `x isa T ? x : convert(T, x)`. So a value that fits asks for no method, and a value that does not fit asks for one. A list then also changes its type there: with the field `values::Vector{Float64}`, `Row([1])` makes
  `[1.0]`. Giulia refuses this today.
- **A written `convert(T, x)`** selects its method as each other call does. A value that fits comes back as it is, a number changes, a list becomes a new list of the type, and for the others an own method decides. `T` can be a written type, a type
  parameter or a type that only the run knows. `with(SCOPED => x)` always asks for the method, as in Julia.
- **No method is refused because its value fits the type already,** such as `convert(::Type{Shape}, ::Circle)`. A place with a `Shape` does not ask for it, and the written call selects it. *Rejected on 2026-12-27:* the refusal, whose reason was that each such
  place must ask.
- *The other way:* only the written call `convert(T, x)`. It is smaller, but it gives two rules for one thing. *Rejected on 2026-12-27.*
- **No own method between two types of the language,** such as `convert(::Type{Int}, ::String)`, with the answer of `has_language_meaning` in `compiler/OpenOperation.gl` (branch `call-without-a-meaning`).
- *Edits:* a place whose types the compiler knows has an error today when it needs a conversion without a method. So a new method changes only places with an error, and the record of their question finds them. A value of an open type is different: its place compiles, and
  throws a `MethodError` in the run. So the run must find the new method, and the record of a test must have this question. A new method that wins a written call compiles the callers of this call again, as each method does.

**What a new method in the library compiles again:** nothing, when no call selects it (section 3). When it wins a call, each caller with these types compiles again. When it changes the type of an open call, all its callers do. So a function of the library for an open
value, such as `==(::Missing, ::Any)`, has a written result type.

## 8. What the converter no longer needs

Counted in the converter at caa3c7382, with the comments of each function. Another branch is named in its row.

| After | What goes away | Lines | Special cases |
|---|---|---:|---|
| constants | `find_computed_constants!` 12, `has_same_value_again` 19, the branch in `write_constant!` 7; `StartConstant.jl` 45, on the branch `json-window` (e32fd0f9d) | 83 | 73 functions in the text, and the list `start_constants` of the rules |
| methods that call themselves, or always throw | `write_missing_result!` 33, `find_stopping_functions!` 23, `never_returns` 17, `ends_with_throw` 6, the circles in `write_other_forms!` 7 | 86 | 3 of the 11 entries of `ANSWER_FORMS` |
| places with two types | `narrow_list` 7, `narrow_to_first` 10, `find_shared_type` 13, and 3 calls | 33 | 1 entry |
| local functions | `join_local_methods` 17, `join_methods` 30, the support for its error 9 | 56 | 1 |
| the small functions | `iscntrl` 4, `isspace` 10, `write_in_base` 26, which is not needed today | 40 | 3 |
| **This plan** | | **298** | |
| plan A, for comparison | `ElementType.jl` 161, `ListFunctions.gl` 486 without the 30 lines above | 617 | |

- **`open_name!` 6, `write_first_value!` 11 and `open_value` 4 change their form and stay,** because P8 keeps one case.
- **`StoredValue.jl` with 128 lines stays** until Giulia can run the computation of each constant, with 16 lines of `ComputedConstant.jl` and the 4 types of the list `fixed_types`. It writes a value that Julia
  computed, such as the four palettes with 256 lines in the text.
- **13 of the 34 rows of `MESSAGE_ROWS`** lead to a form of `ANSWER_FORMS`. They can go with the last form, and so can `write_other_form!` 17 and the rest of `write_other_forms!` 12.
- **These lines are only 3 % of the converter.** The gain is that each constant is fast without a rule for it, 267 result types that nobody writes, 19 methods more, and a text that is nearer to the source.

## 9. The steps

The number of the steps is fixed. The order is that of gain against cost. Each step lands alone, with its tests, its documents and the numbers of section 11 in this plan. The start of each step and each land need the word of the owner. No step starts before the JSON editor runs in Giulia.

**Step 6 removes the most special cases, but it stays at its place,** because it needs a step of another plan that is not started. When that step is on `main`, step 6 can come directly after step 1. No step between them needs step 6, and step 6 needs none of them.

- [ ] **Step 1: the comparison `orders` and the numbers before.** It changes nothing in the compiler. The facts of the computations are counted already (P2). *Done when* the comparison of section 10 runs 1,000 programs of the language of today, each difference has a known cause, the table of section 11 has its numbers, and the circles of the editor
  are counted by size.
- [ ] **Step 2: constants with a computed value** (P1 to P5). It changes the sentence "A constant has a literal value" of [GAR-NO-GLOBAL-STATE](../../documentation/rule/architecture-invariants.md#gar-no-global-state) into "The value of a constant never changes". *Done when* the 73 constants are constants in the text of the
  key press, each one is computed at most one time in a process, a draw needs no longer than with the form of the converter, and a test shows each error of P2, P3 and P5. *Needs* step 1.
- [ ] **Step 3: small functions and forms:** the first three rows of section 7. *Done when* 10,000 random calls of each function give the result of stock Julia, and the converter names none of them as missing. *Needs* nothing.
  - [x] *The first group,* in the order of what the functions free in the whole editor: `replace`, `strip`, `lstrip`, `rstrip`, `chop`, `chopprefix`, `chopsuffix`, `uppercasefirst`, `titlecase`, `isspace`, `findfirst`, `findnext`, `findlast` and `findall` for texts, `findnext`, `findlast`
    and `findall` for lists, `argmin`, `sum`, `zeros`, `fill`. 10,000 random calls of each one agree with stock Julia, with known and with open types, and `isspace` and `titlecase` agree for each character. [The library](../../documentation/package/library/library.md#the-ends-of-a-text-the-search-and-replace) has the rules.
  - *The sum of a list with 16 floats or more has two orders in stock Julia on one computer.* With Julia 1.14 and AVX-512, 2,522 of 4,000 random lists had another sum than rows of 8 floats in one process, and none in others. The cause is not known. Giulia keeps the rows of 8 floats, so
    the comparison with stock Julia has up to 15 floats, and longer lists compare with a model of the order.
  - *The result of `sum` is open,* because the value of a keyword gives a type parameter no type. A caller writes `sum(sizes)::Int`.
  - *The size of an executable:* a program that calls none of the functions has the same bytes as before. A program that calls `findfirst` with an open function and an open list grows from 390 kB to 426 kB, because the run can select the methods for texts.
  - *Not in this step:* `view`, which gets a design of its own; `codeunits` and `falses`, which need new types; `nonmissingtype`, which is a part of step 4; matrices and regular expressions.
  - [x] *The second group:* `insert!`, `deleteat!`, `popat!`, `reverse!`, `fill!`, `ones`, `vcat`, `only`, `filter`, `count`, `any` and `all` without a function, `maximum`, `ntuple`, `foldl`, `foldr`, `reduce`, `sort`, `sortperm`, `issorted`, `searchsortedfirst`,
    `searchsortedlast`, `cmp`, `unique`, `unique!`, `divrem`, `ndigits`, `isnan`, `isinf`, `isfinite`, `max` and `min` of an `Int` with a `Float64`, `isuppercase`, `islowercase`, `isascii`, `isxdigit`, `!test`, `f ∘ g` and the other comparisons with one value. 10,000 random calls of each
    one agree with stock Julia, and the four functions of a character agree for each character.
  - *`max` and `min` of an `Int` and a signaling NaN:* Giulia gives NaN, and stock Julia gives the number on a processor with AVX-512, in 1.12.7, 1.14.0-beta2.37 and 1.14.0-rc1. The cause is LLVM 20 to 23 ([max-of-a-signaling-nan.jl](../../probe/max-of-a-signaling-nan.jl)). The
    comparison `library` found it and the test files did not, because they run stock Julia with `optimize = 0`.
  - *The JSON editor with both groups* (2026-12-26, the same text before and after, 2 cores): it has 0 errors, and its 131 tests pass.

    | What | Before | After | Change |
    |---|---|---|---|
    | the executable, bytes | 7,994,712 | 8,072,984 | +0.98 % |
    | the functions in the executable | 15,979 | 16,158 | +1.1 % |
    | the compile from nothing with all tests, instructions | 522.4 G | 522.9 G | +0.1 % |
    | the functions that this compile makes | 19,766 | 19,953 | +0.9 % |
    | the load of the library into a new store, instructions | 3.98 G | 4.67 G | +17 % |
    | the same, time | 0.41 s | 0.50 s | +0.09 s |

    No exact measure has a row for the load of the library.
  - *The two groups free 273 methods of the whole editor,* 27,974 to 28,247 of 32,633: 175 with the first group and 98 with the second one. The converter counted it with this library (2026-12-26). 181 definitions get a text only because of it, and Giulia did not check
    their types yet, so the number can become smaller.
  - *Three support functions of the converter do not fit beside the library:* `vcat` of a list and a value, `findfirst` of a text, and `strip`, which gives a `String` there. The first two go away, and the third one needs a `String` around the call or a name of its own.
  - *A method for values of all types needs a written result type when it calls another function that a program can extend.* `vcat` of three and four values had none, and a `vcat` of the program with `rest...` then waited for itself. Lists of one type have a method with an exact result.
  - *The order of texts is in the library:* `comes_before` is the order of `sort` and of the others. The language has no `isless` for two texts, two symbols, two tuples and two lists, and only the compiler can add it. So `sort(names)` works now.
  - *Each function stands in the group that has its types,* such as `sort` of a range in `library/range.gl`, because many tests and programs load only some groups.
  - *What needs a change of the compiler, so it is not built:* a type as a function, as in `foldr(ConcreteReference, steps; init = rest)`, which the editor writes about 13 times; `in(items)` with one value; and the sign `∉`. The converter can write a closure for the first
    two, and `!(a in b)` for the third one.
  - *What the design of a list decides, so it is not here:* `map` of a list, whose element type follows the rule of the lists from a rule.
  - [x] *The functions for parts of texts* (2026-12-26): 31 functions for texts, 9 for the names of files and 14 for files take a `SubString{String}`, as in Julia. The converter counted that 23 more methods of the editor are free with them. Most of them have one method for both kinds of text,
    with `text::S` and `S<:AbstractString`. `startswith` and `cmp` have a method of their own for two `String`s, because one call of `memcmp` compares these. 10,000 random calls of each one agree with stock Julia, with parts that start and end at each character, also in texts that are not UTF-8.
  - *The JSON editor with the functions for parts* (2026-12-26, the same text but for one support function that the library has now, 2 cores): it has 0 errors, and its 131 tests pass.

    | What | Before | After | Change |
    |---|---|---|---|
    | the executable, bytes | 8,074,776 | 8,122,520 | +0.59 % |
    | the compile from nothing with all tests, instructions | 525.4 G | 528.4 G | +0.57 % |
    | the functions that this compile makes | 19,955 | 20,088 | +0.67 % |
    | the build of the executable, instructions | 299.3 G | 300.7 G | +0.48 % |
    | the load of the library into a new store, instructions | 4.65 G | 4.81 G | +3.4 % |

    The owner accepted the row of the load. In the exact measures, no row is more than 0.3 % over the run of `main` without this change.
    The row "from an edit of an older program to its results, 1 edits by others" is 178.1 M, and its record is 173.6 M. This is no loss of the functions for parts: `main` without them has the same value, and the same row can show 172 M or 178 M.

  - *The time of a whole text is the same:* `startswith` 9.2 ns, `endswith` 7.1 ns, `cmp` 8.7 ns, `split` 180 ns, `lowercase` 0.30 µs. `startswith(part, text)` needs 15 ns, and `startswith(String(part), text)` 234 ns. `part[3:end]` needs 35 ns, and `text[3:end]` 234 ns, because the part copies nothing.
  - *`get_string` and `take_characters` have one method for each kind of text.* The first one gives a `String` that a function of C can read, and copies only a part. The second one gives a `String` of a `String` and a part of a part, so `first(text, n)` and `text[a:b]` have one text for both kinds.
  - *`parse`, `tryparse` and `*` take no part,* because they belong to the compiler. `codeunits(part)` and `eachindex(part)` need new types.
  - [x] *The third group* (2026-12-26): the functions that free a test of the kernel come first, then those that free only methods. Each one agrees with stock Julia in 10,000 random calls, with known and with open types.

    | Function | Tests of the kernel that stop because it is missing, and those with no other cause | Methods of the editor with an error because it is missing, and those with no other error |
    |---|---|---|
    | `summary` | 13, 0 | 5, 5 |
    | `log10`, `exp10` | 11, 8 | 15, 6 |
    | `issubset` of any two lists or sets | 4, 2 | |
    | `isapprox` | 2, 1 | |
    | `lpad` and `rpad` of any value | 1, 0 | 3 errors |
    | `allunique`, `checkbounds` | 1 each | `checkbounds` 2 |
    | `Dict` with two pairs or more | | 14 errors |
    | `isidentifier` | | 9, 4 |
    | `split` with a text or a function, and `join` of any values | | 4 errors each |

    `isinteger`, `split(text)` and `join` of numbers were support functions of the converter, which it can drop with this library.
  - *`log10` and `exp10` have the bits of Julia* in 66,000,000 random results of 11 kinds of input: random bits, numbers near 1, near 0 and near each limit, whole powers of 10, whole numbers, `Inf`, `NaN` and negative values. They call `fma` of the C library, as the power of two floats does.
  - *`summary` of a function throws a clear error,* because Julia writes the count of its methods, for which the language has no question.
  - *`Dict(:a => 1, :b => "x")` stays an error,* because it is a `Dict{Symbol,Any}` in Julia, and the types of the pairs do not join here. The converter writes the types.
  - *`Dict(pairs...)` is an error of the edit now* when only the run knows the count of the pairs, because the compiler takes no method with a type parameter and a repeated argument there. The library has `Dict(pairs)` for a tuple of pairs, as Julia, and the converter writes this form in the one method of the editor that needs it.
  - *The tests of the kernel with this group* (2026-12-26, counted by the converter with one text for both): 467 of 805 test sets pass, and 464 without the group. None is lost. The library stopped 52 test sets of the goal, 17 of them alone, and now 33, 13 of them alone. `sin` (4 test sets, none alone) and
    `backtrace` (3, all alone) are the only plain functions that stop more than one test set. The others need the logger of the tests or a question about a module.
  - *The JSON editor with the third group* (2026-12-27, the same text without the six support functions that the library has now, 2 cores): it has 0 errors, and its 131 tests pass.

    | What | Before | After | Change |
    |---|---|---|---|
    | the executable, bytes | 8,122,264 | 8,138,904 | +0.20 % |
    | the compile from nothing with all tests, instructions | 527.4 G | 530.6 G | +0.59 % |
    | the functions that this compile makes | 20,088 | 20,127 | +0.19 % |
    | the build of the executable, instructions | 301.9 G | 303.2 G | +0.44 % |
    | the load of the library into a new store, instructions | 4.83 G | 5.33 G | +10.4 % |

    In the exact measures, one row is over its step: "from the start to the end of this file, instructions", with 198,549 against 193,204. `main` without this group has the same value.
  - *The time of the functions that got more methods is the same:* `join` of four texts 195 ns, `split` at a character 195 ns, `lpad` of a text 528 ns, `issubset` of two sets 21 ns, `Dict` with one pair 489 ns.
  - *What the library can not have without a change of the compiler:* `parse` with a base, because `parse` takes no keyword; `items[places]` with a list of places and `eachindex` of a tuple, because the compiler asks for no method there; and the signs `≈` and `⊆`, for which the converter writes the names.
  - [ ] *The next functions,* which free no test and few methods: `sizeof` (6 methods, 2 of them only because of it), `eachsplit` (4, 3), `foreach` of a tuple, a set or a dictionary, `pairs` of a text, `hypot`, `contains`, `reverse` and
    `titlecase` of a text, `isvalid`, `findprev`, `argmax(list)`, `isnothing`, `split` with a list of characters, and `sin`.
- [ ] **Step 4: `missing`, `Union{}` and `MethodError(f, args)`** (P11). *Done when* no method of the program stops because of one of these forms, and an open `==` has the same machine code as before. *Needs* step 2 for `const missing = Missing()`.
- [ ] **Step 5: own methods of `convert`** (P12). *Done when* each place where a number converts today also calls an own method, a written `convert(T, x)` follows the rules of Julia, a list changes its type at a place, and a new method of `convert` compiles no
  function whose places had no error, except the callers of a written call that it wins. *Needs* nothing.
- [ ] **Step 6: methods that call themselves, and calls that never come back** (P6, P7). *Done when* the converter writes no result type for a method that calls itself or always throws, 1,000 random programs with circles give the same types in each order, a circle that changes by random edits has the types of a new store after each one, and the limit for a circle of 100 methods holds. It has
  [the comparison by rounds](#an-edit-in-a-circle-the-comparison-by-rounds) from its start, as the assistant recommends. *Needs* step 2 of
  [the compiler names all](the-compiler-names-all-and-never-picks-one.md).
- [ ] **Step 7: places with two types** (P8, P9). *Done when* each row of the first table of section 5 is accepted or has its message with the form to write. *Needs* nothing.
- [ ] **Step 8: local functions with more methods, and with keywords** (P10). *Done when* random local functions with 1 to 4 methods select as stock Julia does. *Needs* step 7.
- [ ] **Step 9: the proof.** The converter drops the code of section 8, which is a land of its own in the repository of the editor. *Done when* the lines of section 8 are gone, and the table of section 11 has its numbers after the change.

## 10. The tests

**The comparison `orders`** is new. [RandomProgram.jl](../../test/RandomProgram.jl) and [RandomLanguageProgram.jl](../../test/RandomLanguageProgram.jl) make programs whose functions call only functions before them, and give them to the store in this
order. `orders` takes the definitions of such a program and fills four stores with other random numbers for the things:

| Store | How the definitions enter |
|---|---|
| 1 | all in one step, in the order of the text |
| 2 | all in one step, in a random order |
| 3 | one step for each definition, in a random order, so most steps have errors in between |
| 4 | random groups, with a wrong text of some definitions first, and some deleted and set again |

At the end, these must be equal:

- for each definition: its text, its result type, its errors and warnings with their lines, what blocks it, its uses and callers, and its facts;
- the machine code, with names in place of numbers;
- the result and the output of each test, and stock Julia gives them too.

- **Rule 4 gets a check of its own.** The comparison makes one more random edit. The functions that compile again must be exactly those whose machine code changed. The tests that run must be exactly those whose record has a changed function.
- **Known faults.** Until the plan [the compiler names all](the-compiler-names-all-and-never-picks-one.md) is done, programs with errors can differ in `error_in`, in `blocked_by` and in the members of a circle. The names in a union can have another order too, which is fault 157. The comparison counts these differences apart, with their
  number, and hides none.
- **Each step adds its form to the random programs:** constants that use other constants, lists and tables, one of them with a write; circles of 2 to 20 methods, exact and open; lists and variables with two types; local functions with 1 to 4 methods; own methods of `convert`; `missing` in fields and in open values.
- **Each step also has tests for what must fail:** a constant that prints, a circle of constants, a write into a constant from a closure and through an open call.
- **For P6,** one more random test gives a method two arguments, one type wider than the other, and checks that the result is not narrower. The random circles also have a `provides` that names the result, closures in code that depends on a result, methods without a value, and methods that never come back. Each
  one gets edits that take a `return` or an `if` away, because these edits find a solution that only fits.
- The comparisons `proof`, `questions`, `store`, `servers`, `instances` and `executables` run before each land, because they compare a kept answer with a new one, both servers, a live program and an executable.

## 11. The measures

Each step fills one more column. The command of the plan "the same JSON editor is measured in Giulia and in Julia" gives the rows of the editor. A row that gets worse than its limit goes back to the owner.

| | Measure | Before | Limit |
|---|---|---|---|
| 1 | one step with the whole key press program: time, processor time, largest process | 93.8 s and 109.7 s in a new branch, with 0 errors and all 131 tests run (8801078c9, the second text, 2 cores, one run). The session "Giulia converter 2" measured 92.7 s, 111.1 s and 1.6 GB | 2 % more |
| 2 | one small change of one method of it | step 1 | 2 % more |
| 3 | the six edits of section 3 | the table there (3e5588f5c, 2 cores) | equal counts; a computed constant as the row of the scoped value |
| 4 | the machine code of the program, and its count of functions | step 1 | not larger |
| 5 | one draw of the window | 13.9 ms, and 8.8 ms with the two font tables computed one time ([how](#the-two-font-tables)) | 8.8 ms or less, without the form of the converter |
| 6 | one key press | step 1 | not slower |
| 7 | one search for free memory with the constants of the program | step 1 | not slower |
| 8 | an edit in a circle of 100 methods, on one core | step 1, with written types. Calculated from the probe: about 180 ms for the whole circle of 105 methods, and about 1.5 ms by rounds when the types stay | 100 ms |
| 9 | the exact measures of the compiler (`run-measures.jl exact`) | the records on `main` | the bounds that the owner gave for them |

## 12. The questions that only the owner can answer

The session "Giulia converter" asked them one at a time, in this order.

1. **Can a constant hold a value of a type that can change, such as a list, when a write into it ends the run?** *Decided: yes, by the owner on 2026-12-26 (P3).* The rule "A constant has a literal value" becomes "The value of a constant never changes", in step 2.
2. **Does the first use compute the value, and not the start of the process?** Then a wrong constant shows later than in Julia. *Decided: yes, by the owner on 2026-12-26 (P1).*
3. **Does a variable with values of two types stay an error, and `x::Any = 1` is the way to write it?** *Decided: yes, by the owner on 2026-12-26 (P8).*
4. **Is `missing` only a mark,** and an operation on it ends the run? *Decided: yes, by the owner on 2026-12-26 (P11).*
5. **Which steps come before the JSON editor?** *Decided: none, by the owner on 2026-12-26.* All steps come after it. The converter computes the two font tables one time already, so the draw does not wait for step 2.

## 13. Risks

- **A constant with a large list needs time at its first use,** so one key press can be slow. Measure 6 shows the slowest one.
- **An open call to a method with an error blocks its caller.** P9 makes a few more calls open, so one error can block more functions.
- **A computation that is only "unknown" can break its promise in an executable** at the levels 0 and 1. These are 42 of 70 constants. Then two runs can have two values. The tests run at the level 2 and find it there, if they reach the constant.
- **The numbers get old fast.** Between the two texts, 45 definitions of the simple forms became 19, because the converter and Giulia got new forms. Step 1 counts all of them again.

## 14. A method that selects by a function

> **Status (2026-12-27):** the owner approved way A on 2026-12-27, with its build on a local branch and without a land, and the rule that a delete of the function leaves the method with an error (P15). The land needs a question of its own.
> P13 to P17 came with this way as proposals of the assistant. The branch is `function-types`. [Decision 269](../../documentation/design/architecture-decisions.md#269-typeoff-is-the-type-of-a-function-at-each-place-of-a-type) has the result.

### The problem

The editor gives a function to `make_change`, and this function selects the method:

```julia
make_change(::typeof(insert_elements!), collection, index::Integer, values) = ...
make_change(::typeof(delete_elements!), collection, index::Integer; count = 1) = ...

change = make_change(insert_elements!, items, 1, [item])          # the first method
```

Giulia refuses the two definitions, because a program can not write the type of a function. So each caller of `make_change` stops too.

| In the editor (projectured-julia 5de039f99) | Count |
|---|---:|
| methods with `::typeof(f)` in the head | 57: 56 of `make_change` for 44 functions, and `is_pred_constructible(::typeof(is_task_search_field))` |
| calls of `make_change` | 28, for 21 of the 44 functions. Each one writes the name of the function. |
| functions of `make_change` without a call | 23. Only a program that a person or the assistant writes at the prompt calls them. |
| calls with a function that only the run knows | the save of a document calls `is_pred_constructible(value)` |
| methods of the binary that stop only for this cause | 75: 56 with the form, and 19 that call `make_change` |

Four more methods stand in the same group of the list of causes. They use `time` as a value, as in `now::Function = time`. This is another form, and this design does not free them.

### The ways

| | Way | For | Against |
|---|---|---|---|
| A | **Giulia takes `::typeof(f)`,** as Julia does | The text of Julia stays. A rename and a delete of the function reach the method. A call with a variable works. | A change of the compiler. |
| B | The converter writes `make_change(::Val{:insert_elements!}, …)` and `make_change(Val(:insert_elements!), …)` | It works today. | A symbol is no use of the function. After a rename, the call still says the old name. After a delete, the method stays without an error. Two functions with one name in two modules are one symbol. A person at the prompt must know another form than the documents of the editor say. |
| C | The converter gives each function of `make_change` its own function, such as `make_change_insert_elements!(…)` | It works today, and each call is direct. | It works only because each call writes the name. `is_pred_constructible(value)` needs another way. A person at the prompt must know the new names. |
| D | One method with a test for each function: `if verb === insert_elements!` | It works today. | Methods from 14 files become one text, with one result type and all keywords. A new function changes the code of all others. |
| E | The editor changes in Julia, with names as in C | No difference between the two texts. | 56 methods, 28 calls, the documents and the programs of the assistant change, and a value that only the run knows still has no way. |

**I recommend A.** C is the reserve, if the binary needs these methods before A is on `main`.

### What Giulia has already

- **Each function has a type of its own as a value,** below `Function`. The compiler writes it as `Typeof {double}`, and a person sees `typeof(double)`.
- **The rule of the subtypes, the layout and the description know this type.** A type parameter can be this type today: in `f(value::T) where {T}`, the call `f(double)` has an exact code for it, and
  `T[value]` and `Box{T}(value)` work there ([TypeParameterFormTest.jl](../../test/TypeParameterFormTest.jl)).
- **The run finds this type in a value of an open type,** as that of each struct.

Only the text is missing: the reader refuses `typeof(f)` at each place of a type, also in the `Tuple{…}` of `hasmethod` and `invoke`. So this design adds no rule for the selection.

**The branch `line-codes` (3a74078c0) builds the form at one place,** the list of a `precompile`, as in `precompile(apply, (typeof(increase), Cell{Int}))`. The owner agreed to it on 2026-12-27. The branch is not on `main` yet. It has four parts that
this design needs too: the slot with `Typeof {n}`, the name `typeof(increase)` in a command, the use of the function, and the check that the name is a function that is a value. There, `typeof(increase)` stays a call in the tree of
the line. In the braces of a type, as in `Vector{typeof(double)}`, the name must stand in the text of the type. So step 10 brings both to one form, and the sentence "the form stands only in the list of a `precompile`" goes away.

### The proposals

**P13. `typeof(f)` is a type at each place where a type can stand.** `f` is the name of a function of the program, of the library, or of the language when it is a value there, such as `+` and `length`.
This is the rule of `line-codes` for the list of a `precompile`.
A function without a method, `function f end`, has a type too, as in Julia.

```julia
function pick(::typeof(double)) … end             # an argument
function use(verb::Union{typeof(double),typeof(half)}) … end
struct Held
    verb::typeof(double)                          # a field
end
verbs = Vector{typeof(double)}(undef, 1)          # in braces
value isa typeof(double)                          # behind `isa` and `::`
precompile(change, (typeof(double), Int))         # the branch `line-codes` has this place already
hasmethod(change, Tuple{typeof(double),Int})      # refused today, because `double` is no variable
```

- *Rejected:* only in the head of a method, as `Type{Label}`. A type parameter puts the type of a function at each of these places already. So the limit saves no code, and needs a message for each place.
- *What stays refused,* with a message that names the form to write:

  | Text | Stock Julia | The message of Giulia says |
  |---|---|---|
  | `::typeof(Point)`, a struct | the type `DataType` | write `::DataType`, or `::Type{Point}` for this struct |
  | `::typeof(LIMIT)`, a constant | the type of its value | write this type, such as `Int` |
  | `f(a, b::typeof(a))` | `a` is no argument there, so an `UndefVarError` | `f(a::T, b::T) where {T}` takes two values of one type |
  | `Vector{typeof(x)}` with a variable `x` | the type of its value | as today: only `new`, `hasmethod` and `invoke` take it |
  | `function (::typeof(f))(x)` | a method of `f` | write `function f(x)`. The converter does this already. |

- A closure and a local function get no type in the text. An argument with the name of the function does not hide it in the head: `named(double, ::typeof(double))` means the function, as in Julia.

**P14. The slot of the method has the function in the place of the type.**

| Where | The name |
|---|---|
| in the store | `make_change(Typeof {n}, Any, Integer, Any)`, where `n` is the long number of `insert_elements!` |
| what a person sees and writes in a command | `make_change(typeof(insert_elements!), Any, Integer, Any)` |

- The space before the brace stays the mark of a type that has another text ([decision 150](../../documentation/design/architecture-decisions.md#150-a-type-parameter-is-a-part-of-its-definition-and-a-type-with-braces-is-one-name)).
- *Rejected:* `make_change(insert_elements!, Any, Integer, Any)`. It reads as a type with this name.

**P15. The name in `typeof(f)` is a use of the function,** as `Point` in `f(point::Point)` is a use of the struct. This holds for a function of the program or of the library. A function of the language, such as `+`, has no rename
and no delete, so its name is no use. The rules for edits exist already:

| Edit | What occurs |
|---|---|
| a rename of `f` | The text of each `typeof(f)` shows the new name. Nothing compiles. A test runs again only when it asked for the name. |
| a delete of `f` | The methods with `typeof(f)` stay, with the error "`f` was deleted". `giulia bind` gives them another function. |
| a delete of all methods of `f` | Nothing: `f` is still a function. |
| a new method of `f` | No method with `typeof(f)` is checked again. |
| a new `f` after a delete | It is another thing, so the error stays until `bind`, as for a struct. |
| one branch deletes `f`, and another one adds a method with `typeof(f)` | The merge takes both, and the method has the error. |

- *Rejected:* a delete of `f` also deletes the methods that select by it. A delete then takes away code that nobody named.

**P16. A call selects by this type as by each other exact type.**

- **The call writes the function:** the compiler selects the method. `make_change(insert_elements!, items, 1, values)` looks only at the methods for `insert_elements!`, `Function` and `Any`.
- **Only the run knows the function:** the run selects, by the type in the value. In `for verb in Any[double, half]`, the call `pick(verb)` can find another method for each value.
- **The order** is that of Julia: `typeof(double)` wins against a union with it, `Function` and `Any`. Stock Julia gives for `pick`, with methods for `Any`, `Function`, `typeof(double)`, `Union{typeof(half),Int}` and `typeof(+)`:

  | The call | The method |
  |---|---|
  | `pick(double)` | `typeof(double)` |
  | `pick(half)` | the union |
  | `pick(+)` | `typeof(+)` |
  | `pick(-)`, `pick(x -> x)` | `Function` |
  | `pick("a")` | `Any` |

  *Found in the build:* Giulia finds no winner for `pick(half)` with these methods, because `Union{typeof(half),Int}` is not below `Function`. This is a limit of today for each such pair, as for `Union{Int,Nothing}` beside `Integer`. A known call
  is an error, and an open one stops the run. A union of types of functions only is below `Function` and wins. No method of the editor has such a pair.

- **Two methods without a winner,** such as `two(::typeof(double), ::Any)` and `two(::Function, ::Int)` for `two(double, 1)`, get the error or the warning of today.

**P17. In an own method of an operation, `typeof(f)` counts as `Function` does.** So `Base.:∘(::typeof(double), ::Int)` is right. The second argument of `Base.show` stays without it, as without `Function`. The editor has neither form.

### What gets simpler in other places

- **[The operations](an-operation-is-a-call-of-a-function.md), sections 8 and 9:** the function `f` of `typeof(f)` needs no variable in `hasmethod` and `invoke`. It is a written type there.
- **The files that can name a function:** the editor finds them in the methods of `is_pred_constructible`. `list_argument_types(is_pred_constructible, 1)` then gives `typeof(is_task_search_field)` among
  the types. The way from this type to its function is still missing. In Julia it is `T.instance`. This design does not add it, because one function of the editor needs it, and this function also asks for modules.
- **The library** can have a special method for a known function, such as `reduce(::typeof(+), items)`, with no rule in the compiler. No program needs one today.
- **A line `precompile`** ([decision 263](../../documentation/design/architecture-decisions.md#263-a-line-of-the-text-names-the-types-for-which-a-method-has-a-code-of-its-own)) can name the types of a call that selects by a function, as in
  `precompile(change, (typeof(double), Cell{Int}))` for `change(::typeof(double), cell::Cell{T}) where {T}`. Such a line gives an exact code only to a method with type parameters. The methods of `make_change` have none: each one is written for one
  function and has one code already, so a line for them is right and changes nothing.
  - *A line belongs to the method that wins for its types.* With `apply(::typeof(increase), …)` beside `apply(::Function, …)`, the line `precompile(apply, (typeof(increase), Cell{Int}))` is one for the first method. So the
    advice for `Function` in a list, and the same sentence in [language.md](../../documentation/package/compiler/language.md#the-line-precompile), must say that they hold for a method that declares `::Function`.
- **The converter** writes the text `::typeof(f)` already, and marks it as refused. Only the mark goes away.

### What it costs

- **The compiler:** the reader, the printer, the uses, the check of a type, the names in a command, and the messages. I estimate 100 to 200 lines from `main`, and fewer
  after `line-codes`, which has four of these parts. The run process needs no change, as far as I read. The build proves or changes both.
- **A program without the form** keeps its machine code, because the reader refuses each such text today.
- **A function as a value reaches all its methods.** So each function that a call gives to `make_change` gets a small entry for each count of its values, also when nobody calls it as a value. In the editor these are 21
  functions, and most of them call `make_change` themselves. The build measures the size. An error in such a function also reaches the caller, as for each function as a value.

### The step

- [ ] **Step 10: `typeof(f)` as a type** (P13 to P17). It needs no other step of this plan. Its branch `function-types` stands on `line-codes`, uses its four parts, and lands after it. *In work since 2026-12-27.*
  - [x] Part 1: the form at each place, its messages, the slot, and the names: `show`, `uses`, `rename`, `delete`, `bind` and a merge. *Done on 2026-12-27, on the branch.* What the build decided:
    - The type is one name `Typeof {f}` at each place, also in the list of a `precompile`. So the special path of `line-codes` for this list went away, and its messages are those of each other place.
    - Behind `isa` and `<:` in a body, `typeof(f)` stays the call of `typeof`, as before. It gives the same result and also narrows the variable.
    - `new{typeof(other)}(value)` without a variable `other` names a function now. So a wrong name there has the message "there is no function other" of the checker, and not the one of the reader about the form.
    - When an argument has the name of the function, the text of the head shows the function with its number, as `typeof(double₁₂)`. This is the rule for each name that a variable also has.
    - Two limits stay: `typeof(double)[]` reads as an index, so an array of such values is `Vector{typeof(double)}(undef, 0)`, and an argument `::Tuple{typeof(double),Int}` takes no tuple that only the run knows, as each type of a tuple.
    - `compare_function_selections` is the random comparison with stock Julia, a part of the comparison `type-parameters`. With four seeds, 1,584 calls had no difference.
  - Part 2: the converter takes its mark away, when the fixed commit of Giulia has this step.
    - [x] The count of the methods that are free. *Done on 2026-12-27:* the converter put the whole program of its last count and its support functions into a store of this branch (a07767e79), and then gave 77 methods their own text: the
      57 with the form in the head, and 20 that call them. The binary has 75 of them.

      | Text of the 77 methods | No error and not blocked | Own error | Blocked by another method |
      |---|---:|---:|---:|
      | as it is | 65 | 9 | 3 |
      | with two forms that the converter writes after an answer of Giulia | 77 | 0 | 0 |

      `typeof(f)` caused none of the 9 errors. Seven methods of `make_change` call `make_change` with a value of the type `Any`, so they need a written result type: those of `close_pane!`, `duplicate_pane!`, `focus_pane!`, `move_pane!`,
      `open_pane!`, `replace_referenced_value!` and `show_pane!`. Those of `insert_elements!` and `delete_elements!` have a keyword of the type `Editor`, whose default value has the type `Any`, so it needs a test of the type. The count shows
      that Giulia accepts the methods. It ran none of them. The program was the editor without its reader for predicates.
    - The converter takes its mark `:function_type` away.
  - *Done when* the tests below pass, no method of the editor stops because of `typeof(f)` in a head, and the measures of section 11 are in their limits.

**The tests:**

- *With stock Julia:* the random comparison of selections gets the types of functions among its types: known functions, functions that only the run knows, unions, and pairs without a winner. Each place of P13 has a program, with the same result in both languages.
- *With both kinds of edits:* each row of the table of P15 has a test in the store, with the count of the functions that compile and of the tests that run.
- *The text:* what the printer writes, the reader reads as the same definition. Each refused text has its message.
- *Operators in the text of a type:* `typeof(<)`, `typeof(<=)`, `typeof(>)`, `typeof(-)`, `typeof(!)` and `typeof(==)`, alone, in braces as in `Vector{typeof(<)}`, in a union, and behind a `<:`. The sign `<` also starts a limit, so a
  function that looks for a limit in a text must not stop at such a name.
- *The tests of `line-codes` with `typeof(…)`* stay green: "a line that names a function" in GeneralCodeTest, those in ReaderTest, PrinterTest and CheckerTest, and the functions in the lines of the random comparisons.

### What the owner decided

- **Giulia takes `::typeof(f)`** (way A), on 2026-12-27. The type stands at each place of a type (P13), as the design proposed it.
- **A delete of the function leaves the method with an error** (P15), as for a struct.
- **The build starts now, on a local branch.** It starts from `line-codes`, which has parts of this step, and from `call-without-a-meaning`. It lands after `call-without-a-meaning`, the branch of the commands, `computed-constants` and `line-codes`, with a
  question of its own.
