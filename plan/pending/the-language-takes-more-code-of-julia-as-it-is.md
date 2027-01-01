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
| `a ? b : c`, a block as a value | [the simple forms](a-program-keeps-the-simple-forms-of-julia.md), 3 steps. A function without `return` gives no value ([decision 242](../../documentation/design/architecture-decisions.md#242-one-expression-gives-its-value-and-a-block-of-lines-gives-a-value-only-with-return)). |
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

### What the comparison `orders` found about the rules

**Rule 3 has two exceptions, and both are by design.**

- *A use of a field keeps the number of its field* (decisions 21 and 200). An edit can give the use another type later, and the use is then an error until its text comes again. One step with the whole text gives a program without this error. The comparison counts it as `old_fields`.
- *A definition that goes away leaves an error in each use,* until the text of the use or of the definition comes again. The same text in a new store has the same error.

**The run of 1,000 programs** (2026-12-27, Giulia 80c05cd08, 250 rounds with the seeds 1000 to 1249, 2 processes, 88 minutes). It compared 16,471,714 texts of 90,882 definitions, 57,868 outcomes of tests and 3,964 edits. The compiler gave no wrong answer. Four rounds stopped or had a difference, and each one has a known cause:

| Seed | What | Cause |
|---|---|---|
| 1002 | a test ends in Giulia with the text of an error, and in Julia with a `MethodError` | A code for exact types has an error that the method does not have for each type. The run ends there, as the design says. The comparison counts it as `unknown` now. |
| 1112 | the code of a `show` loads two members of a union in the other order | The order of the long numbers, as fault 157. The comparison counts it as `member_order` now. |
| 1172 | stock Julia had no function `f1` | A fault of the comparison: the test calls a method with a written result type that has an error, and stock Julia gets no definition with an error. Giulia blocks this test. |
| 1180 | the reader refused `"\a"` | A fault of the comparison: stock Julia prints the character 7 in this way, and the language writes `"\x07"`. |

The comparison counts these differences apart:

| Count | How often | Cause |
|---|---:|---|
| `union_order`, `list_order` | 44,392 and 123,560 of the texts | the members of a union, and the lines of a list, come in the order of the long numbers (fault 157) |
| `circles` | 1,118 | another member of a circle has the error. Step 2 of [the compiler names all](the-compiler-names-all-and-never-picks-one.md) removes it |
| `refused_groups` | 158 | fault 195 below |
| `examples` | 97 | a message names the first type that the search finds, also by this plan |
| `old_fields` | 55 | the first exception above |
| `old_callers` | 1 | fault 196 below. The count is gone with its repair |
| `unknown` | 584 of the outcomes | a limit of the language that Julia does not have, such as no known winner between two methods |

**The small example of the round 1002:**

```julia
function make_pair(first::T)::Tuple{T,Int} where {T}
    return 9
end
function test_exact()
    return make_pair(1) === nothing
end
```

- The method has no error, because the compiler checks its result type only for a known `T`. The code for `T = Int` has one, and the answer to the edit says it as a warning of `test_exact()`: "make_pair(T) with T = Int, line 2: the result of make_pair(Any) is Tuple{Int,Int}, the value gives Int, so the run stops there".
  So an agent gets the cause and the line before it reads the result of the test.
- The test ends with this text, and no `catch` takes it. With an open argument, `make_pair(hide(1))` ends with a `MethodError`, as in stock Julia, and a `catch` takes it. So one call has two ends, and the type that the compiler knows decides which one. `main` has this too.
- With `return first.size` in place of `return 9`, the run ends with a `FieldError`, as in stock Julia. So the missing exception belongs to the change into the written result type.

**This is fault 202** (the coordinator gave the number on 2026-12-27). It has a small effect, and `main` has it too. It is not repaired.

**Fault 207: an instance without a backup can end by itself at the next request,** after a request that ended by its time limit. The test "a run that ends in the middle of a copy leaves no constant that the next run can change" of
`test/ComputedConstantServerTest.jl` found it in 1 of 8 rounds, in a program without constants. The cause is not proved, and no small example repeats it each time. I did not run these rounds on `main`. The mark of the time limit repairs it
([decision 291](../../documentation/design/architecture-decisions.md#291-the-time-limit-of-a-run-ends-it-at-a-check)): on 2026-12-29, 48 of 48 such requests went over their limit, and no instance ended. The test now also reads the values of the instance after the limit.

**The check of rule 4 holds in each program:** each edit compiled only functions with another machine code and ran only tests whose record had a change. For 2,663 tests, the comparison can not decide if the record had one.

**Two faults of `main` break rule 3.** Step 2 needs neither of them, so they stay for a repair of their own.

- **Fault 195: a step that brings a missing type and sends its method again is refused.** It is not fault 98, which is about the memory of an edit that joins circles. The first step gives only the method, so its type is a name that is missing:

  ```julia
  function f(x::S3)
      return 1
  end
  ```

  The second step gives `struct S3 end` and the same method, and the answer is "the function has another method f₁(S3) already". The method of the first step gets its type in this step, and it is then equal to the new one. `check_methods!` of [Binder.gl](../../compiler/Binder.gl) finds the two after `bind_open_names!`.
  One step with the struct alone works. The comparison counted it as `refused_groups`.
  **Repaired** on 2026-12-31, on the branch `edits-in-any-order`. The adversarial tests found it again, as fault 486. `set_definitions!` gives the waiting names their things before the text looks for its methods. A merge did this in that order
  already. The comparison `orders` sends each group in one step now, without this exception.
- **Fault 196: the callers of `show` can name a method that no longer calls the function.** With only `u1(::Vector)`, a call with a `Vector{Int}` makes a code of `u1(Vector)` for this type, and this code calls `take_field`. Then the method `u1(::Vector{<:Real})` comes and takes the call. No call needs the first code any more, but its answer
  stays, and `show take_field` still names `u1(Vector)`. `find_method_callers!` and `list_callers!` of [Query.gl](../../compiler/Query.gl) read each answer about a code that holds, and do not ask if a call needs it. The comparison counts it as `old_callers`.
  **Repaired** on 2027-01-01, on the branch `callers-of-an-old-code`. New random texts of the comparisons `servers` and `store` found it again, as fault 653. A code of a method counts as a caller only when a definition needs it. The comparison `orders` has no
  exception for it now.
- **Fault 653, second part: a code that no definition needs can hold the only call of a method.** On 2027-01-01, on the branch `callers-of-a-default`. After an error, a function names none of the codes behind it, but the check of the program still checks these
  codes. Two repairs on this branch had a rule for each form, such as keywords, default values and calls with an error, and the attack of "Giulia adversarial" found the next form each time. A search back over the stored reads also failed: it stopped the server at a
  closure, and it found no function that is only a value. The repair now goes forward from the definitions, with the steps of the check (`find_checked_slots!`, decision 320). The attack lost no caller in more than 1,000 programs.
- **Fault 672: two methods in a circle without a written result type lost a caller.** The search back over the stored reads did not find the way through the circle:

  ```julia
  function e1(x::P, n::Int) where {P}
      return e2(x, n - 1)
  end
  function e2(x::P, n::Int) where {P}
      step = y -> (e2(y, n - 1); e1(y, n - 1))
      return 1
  end
  ```

  `show "e2(Any, Int)"` must name `e1(Any, Int)` and `e2(Any, Int)`. **Repaired** by the search forward: one edit, `e1` before `e2`, and `e2` before `e1` all give these two callers.
- **Fault 680: the answer of an edit can lack a caller from before the edit.** This occurs when the same edit takes away the last way to the code of this caller, and the way is a function or a closure as a value. For the program before the edit the
  search goes back from the code (`had_calling_definition!`), and no stored list leads from the code to the value. `show` after the edit is right. The attack with random edits found no case. Not repaired.
- **Fault 685: a function that an error stops before a constant is no caller of the constant.** `const LIMIT = 1 + 1` and `use() = apply(y -> leaf(y), LIMIT)`, where `leaf` has an error: `show LIMIT` named no caller. `main` ea2179d93 has the fault too.
  **Repaired** on 2027-01-01 on the branch `callers-of-a-default`: the readers of the definition of the constant count too (`list_name_questions!`).
- **Fault 663: a call of a method with an open argument can have no caller.** `map(value -> pass(value), values)` names no caller of `pass`. Two forms near it, not checked: a closure as the value of a type parameter with the call `pass(value(1))`, and a closure
  with a keyword, `add = (item; width = pass(item)) -> width`, in a method with keywords. `show` also names no caller for a call in a closure, such as `step = y -> target(y)` in `user(x::Int)`, and none for a call that selects its method in the run.

**The circles of the editor** (the key press program, Giulia 80c05cd08): 33 circles with 64 methods. The largest ones have six methods: `firstindex` and `isempty`, each with a method for a `Vararg`.

| Methods in the circle | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---:|---:|---:|---:|---:|---:|
| Circles | 22 | 3 | 1 | 4 | 1 | 2 |

**An edit in a large circle** (one core, written result types, the middle one of 7 edits). The time does not grow with the circle, because a written result type stops the wait for the other members:

| Methods in the circle | Each method calls one | Each method calls three, and the edited one is not in the run of the test |
|---:|---:|---:|
| 10 | 20 ms | |
| 100 | 18 ms | 6 ms |
| 200 | 22 ms | |

**The random programs of step 2** have constants that use other constants, lists and tables, one with a write, and circles of constants. 400 programs (100 rounds with the seeds 3000 to 3099) gave no difference: 6,707,990 texts, 24,112 outcomes and 1,600 edits. Before that, they found one fault of the step: `show` gave the old text
of a constant after an edit of a function that it calls. The text follows the answer of the constant now.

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

### What step 2 built

Built on the branch `computed-constants` (2026-12-27), as [decision 266](../../documentation/design/architecture-decisions.md#266-a-program-computes-the-value-of-a-constant-at-its-first-use-and-nothing-can-change-it).
P1 to P5 hold as they stand above. These points were decided or found during the work:

- **An `update` drops more values than the plan said.** The plan drops the value when a function that its computation *ran* changed. The build drops it when the computation *can reach* a changed function, a
  changed constant, a method that a call can select now, or a changed name of a type. This is never wrong, and the run keeps no list of the functions. The price is a value that the next use computes again with an equal result.
- **The errors of a constant are those of its method.** So a circle of constants with written types is an error also when no function uses them. The constant with the cause has the error, and not each constant that reads it.
- **A write through another name** is found: `const TITLES = NAMES` and `push!(TITLES, "a")` give the error at the edit.
- **A closure can be the value,** and `DOUBLE(4)` calls it.
- **`explain NUMBER --facts`** gives the facts of the computation, and `set`, `show` and `list` give its result type and its users, as for a method.

### What the trial merge found

The trial is the branch `computed-constants-trial` (2026-12-27): this branch with `call-without-a-meaning` (c4b0a4b0c) and `commands` (fec822b59). It never lands. Its files and `git rerere` have the solutions for the real merge.

- **Decision 219 becomes a case of decision 266.** The branch `commands` lets a constant hold a struct, such as `const RED = Color(255, 0, 0)`, and makes the struct again at each use (`compiler/Constant.gl`). A computed constant does this too, and it also takes a struct that can change. So the trial
  has one mechanism: `Constant.gl` goes away, and `ENV`, `stdin`, `stdout`, `stderr` and `devnull` of the library are computed constants. The owner approved decision 219 on 2026-12-25, so the question about the land names this change.
  Three points of decision 219 must stay true after the merge, and the session of `commands` named them:
  1. A test that only names `stdout`, `stderr` or `devnull` needs no `declares(outside_effect)`. A read of `ENV` or of `stdin` needs it.
  2. The constants of the library hold no state: `ENV` has no fields, and a stream holds only the number of its file. So a copy of a process or an instance can compute them again.
  3. The start and the size of a small executable without these constants do not grow.
- **The text of decision 219 needs a change.** The owner approved it with the reason "no value that the program computes once". The text must say that decision 266 replaces this reason.
- **Two conflicts have a known solution.** `test/TypeParameterFormTest.jl` takes the text of `commands` (502fbf704), without `:NODE_COMMAND` in `NAMES_WITHOUT_BODY`. The sentence of GAR-NO-GLOBAL-STATE takes the text of this branch.
- **Three repairs of this branch:** a call of an own `setindex!` that names a constant was refused as a write; the server in Julia and `explain` named a constant as `value BROKEN()`; the comparison with the parser of Julia did not know a constant with a computed value.
- **A constant could change with no error** in an instance without a backup. The time limit ended a request in the middle of a copy, and the pages of this copy stayed open for the next request. The start of each run closes them now.
- **Each program under `ulimit -v 1000000` stopped at its start,** also without a constant, because the list of the constants had room for the largest possible program. The list has the size of the program now.
- **The copy of a constant uses no memory of C.** An end by the time limit in the middle of `malloc` could damage it. The copies have their places in the memory that a search uses for its open work.
- **The constants can take a quarter of the memory of a run,** 1 GB of 4 GB.

**The size of an executable,** measured on 2026-12-27 after the merge of `main` with `commands` (`main` is 9d828cfd2, this branch is d75e0e3d1). The file only gives a number, as in the measure tool:

| | `main` | This branch | The branch with `-z noseparate-code` |
|---|---:|---:|---:|
| the file with `--small`, bytes | 290,907 | 299,099 (+2.8 %) | 295,003 (+1.4 %) |
| the file without `--small`, bytes | 331,867 | 340,059 (+2.5 %) | 335,963 (+1.2 %) |
| `giulia`, bytes | 861,624 | 879,152 (+2.0 %) | 875,056 (+1.6 %) |
| from the start to the end, the middle one of 1,200 runs | 0.225 ms | 0.245 ms | 0.225 ms |
| the same, instructions | 234,900 | 235,249 (+0.15 %) | 235,068 |
| page faults of one run | 100 | 102 | 97 |

- The branch costs two pages of 4 kB in each file. The code is 1,449 bytes over a page limit, and the read-only data 528 bytes. The code of the constants became 1.5 kB smaller with the new copy and the mark `RARE`, and this did not reach the limit.
- Four rows of `measure/record.tsv` get more than their limit of 1 %: the two files, `giulia`, and the small run process in `giulia`.
- *Two options can give more back.* Both belong to no step of this plan, and the owner decides. The linker option `-z noseparate-code` puts the parts into the file without the space between them. The code and the read-only data then share a page that can run, and the start and the memory stay the same.
  The option `-fno-asynchronous-unwind-tables` leaves out the tables that only a debugger reads: 12 % less, but a fault in the C code then has no list of its calls.

**`NewServerTest` failed one time under load** (2026-12-27, `all(>(0), values(hits))` at line 4003, with 3, 0 and 3 hits). The check sends `SIGKILL` to a `collect` at random times, and each of three moments must get a hit in 40 tries. The moment without a hit was the short write into the store. The
file passed two times alone and one time in the trial. If it fails again, it gets a number and a repair.

**Limits:**

- A constant is no second name of a function: `const RUN = walk` is refused, as before.
- A written type changes a number as a written result type does, and nothing else: `const NAMES::Vector{Any} = String[]` is an error, where Julia converts the array.
- `objectid` of an object that can change is no fact with the same result. So an `IdDict` with such keys can not be a constant. No constant of the key press program has this form.
- `append!` and each other method of the library that writes is found in the run and not at the edit.
- A call of the system that writes into a constant, such as `read`, gives the error `Bad address`, and the run does not end.
- When the write is in a small function that its caller has as a copy, the report of the fault has no list `calls`.
- The memory of a value that an `update` dropped stays until the instance ends, because a variable can hold a part of it.
- A traced run can show another order of the last calls when only one of the two runs computes the constant there.

**The cost of one read,** in a loop of an executable at the safety level 1 ([constant-costs.jl](../../probe/constant-costs.jl), instructions for each pass, with the loop and one call that does nothing):

| The value that the loop reads | Instructions |
|---|---:|
| a field of an argument | 8 |
| **a field of a constant** | **14** |
| a constant that is a number | 15 |
| a scoped value with its first value | 21 |
| a field of a small struct that a function makes again | 18, and 4.2 ns in place of 1.1 ns, because it takes memory |

So a read costs 6 instructions and no call. The start of the whole ProjecturEd reads `RADIX_PALETTE` 96,082 times, which took about 1.6 s with a function. These reads are 0.6 million instructions now.

**The edits,** in the program of section 3 with 200 functions and 200 tests (2 cores, one run each): another value of a computed constant compiles 1 function in 90 ms, as another first value of a scoped value
(1 function, 95 ms). Another body of a function that the constant calls compiles 2 functions in 94 ms.

## 5. Open types

### What works today, and what does not

I ran small programs in stock Julia and in Giulia (3e5588f5c). Julia accepts each one.

| Place with an open value | Giulia today |
|---|---|
| a loop, a range with an open end, `enumerate`, an index, a write to an index, an operation, a call, `a, b = value`, `f(items...)`, a condition | accepted, and the run decides |
| a method that calls itself, without a written result type | refused |
| a variable with two types | accepted since 2027-01-01 (decision 384), with the type of `typejoin` and a warning that names the form `x::Any = …` |
| the results of a method with two types | accepted since 2027-01-01 (decision 384), with the type of `typejoin` and a warning that names the form `::Any` |
| `x::Any = 1`, a variable with a written type | accepted since 2026-12-28 (decision 285) |
| `[Circle(1), Square(2)]` and `[1, "a"]` | accepted since 2026-12-28 (decision 285), with the type of Julia; with open values, the run finds it |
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

**The user chose B with the type of `typejoin` on 2027-01-01:** "yes, accept values of two types as Julia does" ([decision 384](../../documentation/design/architecture-decisions.md#384-values-of-two-types-have-the-type-of-typejoin-and-a-warning)). It takes the place of P8:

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

#### How step 5 is built

Written on 2026-12-27, before the code. These points are proposals of the assistant, inside P12. The facts come from the code of `main` 10a525f4c, and no program ran for them.

**What happens today.** `find_placed_type` in [Subtype.gl](../../compiler/Subtype.gl) knows one conversion: a number, a `Bool` or a `Char` becomes another one. `fits_place` refuses each other value of an exact type, as an error of the edit. For a value of an
open type, `convert_value` in [OpenOperation.h](../../runtime/OpenOperation.h) does the same in the run. It throws a `MethodError`, or it ends the run when Julia has a conversion that Giulia lacks.

**The idea: a place that needs a conversion is a call.** The compiler writes `placed(Vector{Float64}, items)` for such a place. This is a method of the language with a tree, as `isless(a, b)` is the tree of `a < b`:

```julia
function placed(::Type{T}, value)::T where {T}      # a made method; no program can call it
    if value isa T
        return value
    end
    return convert(T, value)::T
end
```

- **Each analysis of the compiler sees a call:** the effects, the exceptions, the record of a test, the methods that an executable needs, and the callers. A conversion that only the code writer knows would need a special case in each of them.
- **`convert` is a function of the language** with one meaning: a value that fits comes back, and a number changes. Each other call asks for a method ([decision 264](../../documentation/design/architecture-decisions.md#264-a-call-without-a-meaning-in-the-language-asks-for-a-method)).
- **The library has the methods of Julia** for a list, a dictionary, a set, a pair, a tuple and a text, such as `convert(::Type{Vector{T}}, items::AbstractVector) where {T}`. So the compiler learns no list.
- **For a place with `nothing`,** such as `Union{Nothing,Radius}`, the call asks for `Radius`, as Julia does. A place with another union asks for the union itself: `convert(::Type{CollectionDocument}, items::AbstractVector)` of the editor is such a method.
- **A place of today keeps its code.** A value that fits, and a number, need no call. So the machine code of a program without an own conversion does not change, and the exact measures show it.

| | Alternative | For | Against |
|---|---|---|---|
| A | **A made method for the type of the place** | one rule for all places; exact and open values have the same tree | one function more for each pair of a place and a value that does not fit |
| B | The code writer adds the call at each place | no made function | about ten places write a value, and each analysis must learn the hidden call |
| C | The reader writes `convert(T, x)` at each place | the tree shows it | the reader does not know the types, so each place of each program gets a call |

**The parts.** Each one is a commit with its tests, and the step lands as a whole.

- [x] **5.1: the written call `convert(T, x)`,** and methods of `convert` in a program. `T` is a type in the text, a type parameter, or a type that only the run knows. A method between two types of the language is refused when the language computes a call that it takes.
- [x] **5.2: the places whose type the compiler knows:** a field, an element, `push!`, an assignment of both, a written result type, and `new`. For `with(SCOPED => x)`, the call is `convert` itself, because Julia always asks there.
- [x] **5.3: the places that only the run finds:** `items[1] = x`, `push!(items, x)` and `object.name = x` for an open `items` or `object`, and a struct or a list whose type the run makes. The run process writes nothing for a value that needs a
  method: it names the type of the place and returns. The code then calls the slot `language %placed(Type, Any)` with this type and the value, and asks the run process again with the result.
  - *Decided on 2026-12-27:* a call from the run process to the code of the program is rejected. The walk of the calls that wait goes from code to code ([WaitingCalls.c](../../runtime/WaitingCalls.c)), so it can not pass a function of the run process
    in the middle. A stop, an exception or a search for free memory in the method of the program would then see a wrong chain.
  - The question and the second try cost code only at a place whose type the run finds. A place whose type the compiler knows calls `%placed` directly.
  - A part of a list such as `Item[first, rest...]` that needs a method ends the run with a limit of the language. The run process puts these parts together itself.
- [x] **5.4: the methods of the library,** with random values of 12 types beside stock Julia, at places and in written calls.
- [x] **5.5: the documents and a decision** ([decision 281](../../documentation/design/architecture-decisions.md#281-a-place-calls-a-method-of-convert-for-a-value-that-does-not-fit)). The two sessions of the converter get the word with the land, so that `convert_value` of the converter goes.

**The land:** the branch lands as a pair with `computed-constants`, with one seed. **The owner** approved this rule for the waiting branches of the compiler on 2026-12-27. The coordinator put the corrections of the faults 177 and 237 (`hidden-errors`) into the same seed. The pair needs its own word for the land.

**What the code of 5.1 and 5.2 decided.** These points are decisions of the assistant, on 2026-12-27:

- **`convert(T, x)` of the language is a listed method,** `language convert(T, X)`, and no operation of the run process. So the selection of a method in the run chooses between it and the methods of the program, as for each other call.
- **A method such as `convert(::Type{Radius}, value)` takes also a `Radius`,** and so does the method of Julia for a value that has the type. None of the two accepts fewer types, so `convert(Radius, Radius(1.0))` is an error in Julia and here. A
  second listed method, `language convert(Type{#1}, #1)`, stands for that method of Julia. The selection never calls it alone.
- **`convert(Union{Nothing,Radius}, 1)` calls `convert(Radius, 1)`,** and the function `%needed_type` gives the type without `Nothing` for a type that only the run knows.
- **The check puts the call around the value.** The place `disc.radius = 1` becomes `disc.radius = %placed(Radius, 1)`. Each pass of the check takes the call away and decides again, because the type of the value can grow.
- **The code writes the value first and the call at the place.** Julia computes all values of an array and of a struct before it changes the first one. `new(a, b)`, `push!` and `return` change each value where it is.
- **A scoped value has its own function,** `%converted`, without the test whether the value fits, because `with` of Julia asks `convert` for each value.
- **A part of a tuple has no node for its value,** as in `disc.radius, count = (1, 2)`. So its code asks the run process, as a place does whose type only the run finds, and calls `%placed` when the run process names the type.

**What the code of 5.3 decided.** These points are decisions of the assistant, on 2026-12-27:

- **The question is a loop.** The code asks the run process to write the value. When the run process names a type, the code calls `%placed` with this type and the value, and asks again with the result. A struct whose type the run makes can name a type for each field, one after the other.
- **The loop is in the code only when a method of `convert` can run at a place,** and the call of `%placed` is a caller of the selection. So a new method of `convert` compiles the open places again. After 5.4 the library has such methods, so each open place has the loop.
- **The widest type of `Type{Box{T}}` is `Type{<:Box}`,** and that of `Type{Tuple{A,B}}` is `Type{<:Tuple}`. The type `Type` was too wide: `convert(Type{Float64}, Real)` then counted `convert(::Type{Box{T}}, value)` as a method that can run, although no `Box` is a `Float64`.
- **`convert(T, value)` with a type parameter `T` needs the type of the run,** so a general code of a function with this call gets the type parameter as a value, as for `T[]`.

**What 5.4 decided.** These points are decisions of the assistant, on 2026-12-27:

- **Each method has a second one for the exact type,** such as `convert(::Type{Vector{T}}, items::Vector{T})`, which gives the value back. Without it, the written call `convert(Vector{Int}, items)` makes a copy of an array that has the type.
  Julia has one method with the test `value isa T` for both.
- **The types of a place are those that the code of the editor and of the tests have:** arrays, ranges, dictionaries, sets, pairs, `Some`, tuples of two and three parts, and the two kinds of texts. A tuple with more parts waits for a method that
  takes each number of parts.
- **The method for a tuple takes `Tuple` and tests the count of the parts itself.** The run selects no method by the parts of a tuple that only the run knows. So one method of the library with the argument `Tuple{A,B}` refused each call
  `convert(T, value)` with an open value, in each program with the library.
- **`convert(Vector, 1:3)`,** with a type that has a free part, has no method. No code of the editor writes it.
- **A tuple with open parts goes to the call of its place as a value of an open type.** Five methods of the graph of the editor give a `Tuple{Any,Any}` to a `Tuple{Float64,Float64}[…]`. The selection refused such a value, because the
  method that stands for `convert(::Type{T}, ::T)` needs the types of the parts. Small versions of the five methods give the results of stock Julia. The complete methods wait for the next trial of the whole editor.
- **An abstract type of numbers changes nothing yet,** such as `convert(Integer, 2.0)`. In a comparison of 17 types and 10 values, these were the only calls with a hidden type or value that differ from stock Julia.

**What the merge of the pair decided,** on 2026-12-27:

- **A constant with a type needed no code here.** `const FIRST_RADIUS::Radius = 2` is a method with a written result type, so it calls a method of `convert` as each `return` does. `ConvertPlaceTest` has the test.
- **An error of a constant that nothing reads stays in the list of the errors.** The repair of fault 177 lists the error of a slot without a definition only when the program needs this slot. The method that gives the value of a constant is such a
  slot, so the program now needs the method of each constant that it has.
- **An error in a method of `convert` also stops each function whose place only the run finds** (fault 243). No question of such a function names the method, so the server looks for these functions in the whole program.
- **A `convert` that stops for the type of a place is no error of the edit** (fault 244). The call around the value then never comes back, and the check of the place compared this mark as if it were a type. Now the check takes the type of the
  place, and the code of the place stays behind the call. So an array and a struct still compute all their values before the first change, as in Julia.
- **A message names `convert(Type{Radius}, Int)`** and not the call `%placed`, which nobody writes. The list of the calls of a run that stopped, `explain` and `profile` still show `language %placed(Type{Radius}, Int)`, because both servers show each call there
  as the run has it.
- **A constant with a type also needs a name** (fault 250). `const ::Int = 1` stopped the reader, because the definition had the number 0 as its name. It gets the message about the form of a constant. The random texts of the comparison `reader` found it.
- **`orders` compares more codes now.** With the repair of fault 177, an edit also writes the code of slots without a definition into the store, so the four branches have more answers in common. Two of them needed a rule in the comparison: the block
  `methods f(T)` has its methods in the order of the long numbers, and `field x` with a number and with only a name are two questions. The compiler did not change.
- **A check asks for fewer codes** ([decision 174](../../documentation/design/architecture-decisions.md#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them)).
  The first repair of fault 177 asked for the code of each slot without a definition at each edit. The first check of the whole ProjecturEd then had 577,366 states in place of the 448,786 of `main`, and
  the `load` of the pair took 327 s in place of 251 s. No exact measure had a row for this. Now a check asks for the code of types, of `called f(Any)`, of `forms Box` and of constructors, and for the result type of
  `select f(T)`. The first check of a JSON editor of 3.4 MB has 93,306 states: `main` has 89,799, and the first repair had 104,556.
  - **How it was checked that no error is missing:** for some runs, a temporary check stood in `write_states!`. After the small walk of each edit, it made the complete walk of `find_needed_slots!`, and
    stopped the request when this walk gave a new answer with an error or a warning. The check is not in the source.
  - It ran in 32 small programs, each one whole and with its last method as a later edit, in 14 test files with 21,772 checks (the server tests of type parameters, instances, field names, holders, the store,
    own properties, operations, computed constants, list calls, scoped values and types, and `ConvertPlaceTest`, `NewServerTest` and `GeneralCodeTest`), and in `servers`, `store` and `histories` with
    6 rounds each and `own-errors` with 4 rounds.
  - It found one gap: `push!` and `setindex!` with values of open types can reach an own `convert`. Two other gaps were found by reading: a struct with a method of its call that comes out of a method which
    the run selects, and such a method that a later edit adds. `TypeParameterServerTest` has these forms in both servers.
  - It also ran in 36 cases with closures and in 104 other cases, and missed nothing. `TypeParameterServerTest` has the forms of the closures too.
  - The first land was red: `forms` gave "the store has no text 0" in 2 of 8 rounds. After a start with tables of another version, no program has a check. The walk then also visited questions that only
    a record of a newer program names, and it read their answers, which are not there. Now it follows only valid answers, and it starts again until no answer changes. `StoreFormTest` has the case.
    The walk of such a start needs 2 rounds for programs of 100, 1,000 and 10,000 functions, with functions that call each other and with a chain of open calls, so the number of rounds does not
    grow with the program.
  - The four programs of fault 249 give their normal errors, and no fault of the server, when this walk and the repair of fault 249 are together in one tree.
  - The row "answers that the first edit writes, a program where the run selects much" of the exact measures guards the count. The program has 2,031 answers with the walk of `main`, 2,667 with the first
    repair, and 2,452 now.
  - **What the first check of the whole ProjecturEd costs now:** 493,460 states, 10.0 % more than `main`, and 465 MB of text (`main` 410 MB, the first repair 572 MB). The user accepted the 10 %.
    34,276 of the 44,674 states above `main` have a closure in their name: the walk follows the type of each closure to its code, and each exact code of a function has closures of its own. The others are
    mostly the code of types, of `forms Box` and of constructors, and these are necessary. For example, in `value = Holder(Counter(1))` with a method `(counter::Counter)(size::T) where {T}`, only the code of
    `type Counter` names this method.
  - **The walk does not stop at a closure, although this would save most of these states.** The answer about a method already names what the bodies of its closures call, but it does not name each type that such
    a body puts into an open place. A walk that stopped at closures missed errors for this reason. Before a walk can stop there, the answer about a method must also name:
    - the type of the result of a closure, as in `() -> Counter(1)`;
    - the type of an item, as in `() -> push!(items, Counter(1))` with `items = Any[]`;
    - the type of a value for a captured variable with an open type, as in `held = Counter(1)` inside the closure;
    - the type of a default value, as in `(x, y = Counter(1)) -> y`.

    A start with only the first of the four worked for that form, and the three other forms still missed their error. It had three parts: `list_closure_answers` in `compiler/ClosureCheck.gl` wrote the type that
    the calls of a closure give into the answer about this closure (`ASK_CLOSURE`), except `Nothing`, `Any`, `String`, a plain type and a type that is not known; `list_reached_slots!` in `server/StoreWrite.gl`
    followed the slot of this type; and `find_leading_kind` gave 0 for the type of a closure, so that the walk stopped there. The types of the other three forms need a place of their own in the answer.
    They can not go into `value_slots`, because `find_obstacles` in `src/Program.jl` then blocks functions that can run.
- **`ListPartTest` is two files.** It needed 98 % of its limit before this step and 100 % after it. `FlagListTest` has the last three of its tests, and no check went away.

**What the programs with each type at each place found** (fault 258), on 2026-12-27 and 2026-12-28. Two sets of small programs, 16,240 together, have 28 types of a place, 20 kinds of a place, and values of 28 types. The pair refused 783 of them that `main` accepts.
After the repairs it refuses none, also with 15 more types that leave a part open or have others below them, 26,890 programs together. `main` refuses 3,112 programs that the pair takes.
The library has methods of `convert` for `Vector`, `Dict` and `Tuple`, so each place of these types is concerned. The four causes and their repairs:

- **Of a union, only the types that do not fit the place need a method.** `sizes.items = value` with a `Union{Nothing,Vector{Int}}` asked for a method for `Nothing` and for `Vector{Int}`. When no method takes `nothing`, the run throws the `MethodError`, as in Julia.
- **A tuple with open parts in a union goes to the call as a value of an open type,** as such a tuple alone does.
- **A part of a tuple asks the run process at each place that a method can fill.** `names[1], lists[1] = 4, items` was refused.
- **For a type that leaves a part open, the signature of a method decides.** The search for the methods that can run compares a type in braces by its name. So the method for `Type{AbstractVector{T}}` counted for `AbstractVector`, which Julia does not give to it, and
  each value of an open type at such a place was refused. 21 types without their parameters are as in stock Julia now, at a result, a field, a field that changes and `push!`.

The method of the library for a tuple tests the type of each part now (fault 264). An own method of `convert` that gives a value of another type let it call itself without an end, and Julia throws a `TypeError`.

What stays:

- A program with an own method such as `convert(::Type{V}, list::Cells) where {V<:AbstractVector}` and a value of an open type at a place of the type `AbstractVector` is refused (fault 266), because this type is no value of the language yet.
  The editor has this method for its `CellVector`, and one such field, `vector` of `DataFrameColumnEdit`. The place can ask the run process, as a part of a tuple does: `%placed(Type, Any)` takes `AbstractVector` as a value that the run makes. This
  repair changes the compiler, so it waits for a later seed.

  ```julia
  struct Cells
      items::Vector{Int}
  end
  function Base.convert(::Type{V}, list::Cells)::V where {V<:AbstractVector}
      return convert(V, list.items)
  end
  function get_list(value)::AbstractVector      # refused: `value` is `Any`
      return value
  end
  ```

- `convert(Vector, 1:3)` has no method, so a range at a place of the type `Vector` throws, as on `main`.
- One own method with the types of a tuple, such as `convert(::Type{Point}, value::Tuple{Int,Int})`, stops each place whose type or value only the run finds, also a place of the type `String`. The call that selects between all methods of `convert` has an
  error then, because a call selects no method by the types in a tuple yet (part 6.2 of [the values](the-language-gets-the-values-of-julia.md#part-6-tuples-and-named-tuples)). A place whose type and value the compiler knows takes the method. No method of the
  editor has such an argument, and `main` refuses the method. `value::Tuple` with a test of the parts in the method works.
- A variable that gets a `Vector` and then a `Union{Nothing,Vector{Int}}` is refused (fault 259). The cause is the rule for the types of variables, and `main` refuses it too.
- When two methods of a block `methods f(T)` have their codes in exchange, the comparison `orders` does not see it, because it compares the numbers of the block as one sorted list. The name of each slot in the place of its number would show it.

**The checks of the pair** (2ca692c49, 2026-12-28), which has this step, the constants with a computed value and the repairs of the faults 177 and 237:

- All test files and all kinds of comparisons, with `own-errors` and `orders`, passed at GitHub in an early run of a71b85850. The seed is equal in two rounds. `CloneTest` uses 94 % of its limit.
- The exact measures against the record of `main`, the rows with more than 2 %. The user accepted each of them on 2026-12-27 or 2026-12-28:

| Measure | More than `main` |
|---|---:|
| `DictionaryCopies`: the size of its file | 9.4 % |
| the compiler as a file compiles its source, largest memory | 8.6 % |
| `CompilerRounds`: memory of the work | 5.6 % |
| `CompilerRounds`: instructions of a round | 5.4 % |
| a new method of a function with 300 methods that have an error | 4.5 % |
| the size of the small run process that `giulia` carries | 3.0 % |
| the size of a small file | 2.4 to 2.8 % |
| `load` into an empty store | 2.5 % |
| the size of the compiler as a file, and of its machine code | 2.1 % and 2.0 % |

- **`CompilerRounds`:** 3 rounds have 32 searches for free memory in place of 31, which is about 1.3 % of the 5.4 %. The longer source is about 1.4 %. The rest is not examined.
- **`load` and `compare`:** each function had a question for the code of a constant, which it does not have, so the server read twice as many questions from the store. Now the name of the slot decides without a question, and `load` of one more commit needs 0.1 % more
  instructions than `main`.
- **An edit beside an error that stops 2,000 functions** needs 0.4 % fewer instructions than `main`. The search for the callers makes the text of the slot `language %placed(Type, Any)` only for a slot of the language.
- **The memory of the work of a small program has steps of 256 kB:** for the same code, `Bodies` needs 21,760 or 22,016 kB, and its record is 21,452 kB. `Fannkuch` needs 2,816 or 3,072 kB, and its record is 3,072 kB. Both records stay.
- **The row "from the edit to its results … all others reach `wrap`" jumps** by about 6 million instructions from edit to edit, on `main` too. The middle of five edits was 10 % more in some runs and equal in others. 60 edits on each side gave a mean of 58.7 million here and 60.1 million
  on `main`. So the row keeps the record of `main`. The cause of the jump is not examined.

**What can go wrong:**

| Risk | What shows it | What then |
|---|---|---|
| An open value at a place, such as `x::Vector{Int}` for `x::Any`, now selects a method of the library, so each such place gets more code | the size of the executable of the JSON editor, before and after 5.4 | the call of `placed` stands once for each type, outside of the usual way |
| The result of an own method does not fit the place | a test for each place | Julia throws a `TypeError`, and so does the `::T` of the tree |
| A new method of `convert` changes an old answer | the edit tests of `OperationServerTest` | the record has the question about `convert`, as each call of a method |
| The check runs more than one time over one tree, and the type of the value grows | a loop that first gives an `Int` and then a `Vector` to a place | the check decides again in each pass, from the value and not from the call of the last pass |

**What a new method in the library compiles again:** nothing, when no call selects it (section 3). When it wins a call, each caller with these types compiles again. When it changes the type of an open call, all its callers do. So a function of the library for an open
value, such as `==(::Missing, ::Any)`, has a written result type.

### Five faults that the converted editor found

- **A saved store with a method such as `find(::Val{Symbol("test-book")})` could not load** (fault 268). `read_number_line` in [Load.gl](../../compiler/Load.gl) ended the types of a line of the file `numbers` at the first `)`, and here this is the one of `Symbol(…)`. The line
  of a method ends with its long number, so the types now end at the last `)` before it. The files stay as they were, so a store that `save` wrote before loads too. `LoadTest` and `SavedOriginsTest` have the symbols `test-book`, `git+file`, `==`, `a) b` and `) abcdefghij`, in both servers.
  In the text of an edit, `Val{:(==)}` is still no form of the language. `Val{Symbol("==")}` is.
- **`kept, moved = tabs`, `for (a, b) in values` and `f(steps...)` stopped for a list of the program with its own `iterate`,** when only the run knew its type (fault 267). A `for` over the same value worked. Now these forms call `iterate` too, with the function `%list_elements` of the
  language ([decision 205](../../documentation/design/architecture-decisions.md#205-a-loop-over-a-value-of-the-program-calls-iterate-and-each-other-loop-stays-as-it-is)). `IterateTest` compares 11 forms with 37 values with stock Julia, each form also in a method with a type parameter.
  Three forms stay as they were: `a, b = shelf` with `shelf::Shelf` is an error of the edit, so is an abstract type of the program, and `NamedTuple{names}(items)` takes no own list, because Julia also needs `length` there. Julia gives `a` its value before it asks for `b`. Here, `a` keeps
  its old value when an own `iterate` throws at the second element.
  The third child of an assignment has two meanings: in `name::Type = value` it is the type, and in a checked `a, b = value` it is the call of `%list_elements`. Each place that reads the type asks `has_written_type` in [Node.gl](../../compiler/Node.gl), because the count of the children does not tell
  the two apart.
- **A failed `value::T` or `if value` crashed the run with signal 11, or its reason named "an unknown type", when a `finally` or a `catch` threw the exception again** and nobody else took it (fault 275). The same occurred for the exception of a task. The field `expected` of a `TypeError`
  has the open type `Type`, so its value lies in a box, and `stop_at_exception` in [Machine.c](../../runtime/Machine.c) read the field without the box. `ExceptionFieldTest` compares the reason of 40 expressions, each one thrown directly, after a `finally`, after a `catch` with `throw`, and after `rethrow()`.
  No other exception had the difference: the field `type` of a `FieldError` has the type `DataType` and holds the address of the description itself. An `UndefRefError` has no fields, so after a second throw its reason says "an element or a field", and not which of the two.
- **`set` refused a correct definition with "the content of a thing is not one definition", and a new store refused a program that `save` wrote** (fault 278). When a line was almost full, the printer started a new line before the first argument of a `do` block. There it is the first statement of
  the block, and not an argument. Now the first argument always stays in the line of the `do` (`print_do_arguments!` in [Printer.gl](../../compiler/Printer.gl)), and a call that does not fit with it starts a new line as a whole. The store prints a definition with its long names, so `set` and `save`
  met the fault at different lengths of a text. `PrinterTest` prints four forms of such a call with five lists of arguments at each length of the line, and `LoadTest` takes 90 lengths through `set`, `save`, `load` and `show`.
- **`push!(items, 3)` put a wrong number into the array, without an error, when a method of `convert` changes the value and a closure also gives the variable `items` a value of an open type** (fault 281). A
  tuple in place of the number stopped the edit with an error of the server. The same occurred for `item.size = 3` and `setproperty!(item, :size, 3)` in a program with an own `setproperty!`. The check runs more than one time over a method. The first one knew the type of `items` and put the call
  `%placed` around the value. A later one knew only `Any`, chose the call whose method the run selects, and left `%placed` in the tree. Now each owner of a place asks for the type of its value with `find_child_type!` in [PlacedValue.gl](../../compiler/PlacedValue.gl), which first takes the
  call of an earlier check away. `ConvertPlaceTest` compares ten forms with stock Julia, with a number and with a tuple, and with and without own methods of `push!`, `setindex!` and `setproperty!`.

### Two faults that the comparisons of a night found

**A struct with a field of a wrong type stopped the edit or its tests** (faults 286 and 287, one cause). A correct struct can have a field of a type with an error, because the field needs only the name of the type. The description of this type
named the limit of its type parameter and the types above it, and the error can be one of these names:

| The wrong type, with a field `a::T` in a correct struct | What the server in the language said |
|---|---|
| `abstract type T{P<:B} end` without a type `B` (287) | "the machine code of type B: the machine code has no function", for each test that needs the struct |
| `abstract type T{P<:Val{:f}} end` (286) | "the index 1 is outside, the number of elements is 0", and no edit went into the store: `Val{:f}` has no layout, so its text is empty |
| `abstract type T <: Parent{B} end`, and the same with `Val{:f}` | the same two messages, for the type above |

Now the description of a type with an error names only what has a description (`has_type_description` in [Description.gl](../../compiler/Description.gl)): another limit is `Any` there, and another type above is not in the list. Only a description that stopped the server before is different now. The description
of a type without an error stays the same, byte by byte, for 30 types of all forms. A store that had the description of a struct once answers this question again after each edit, also when no definition names the struct any more. So one store kept fault 286 after its definitions were
deleted, and a new store with the same text did not have it. `TypeParameterServerTest` has 15 wrong types in one program and an edit that makes a used limit wrong, in both servers.

### A constructor hid a method with an error from the search for blocked tests

**The server in the language compiled a program and stopped with "the machine code of … : the machine code has no function"** (fault 291), when a call selects the default constructor of a struct, and the struct has a method of the program beside it:

```julia
struct Entry
    shade::Shade
    size::Int
end
function Entry(value)
    return Entry(value, 1)
end
```

With an open `value`, the run selects `new Entry(Any, Any)`, which calls `convert(Shade, value)`. When an own method of `convert` has an error, each function that calls `Entry` must be blocked. The search goes from the method back to its callers, and it takes only a caller that read
the methods of the called name. For the slot `new Entry(Any, Any)` it looked for the readers of the name `new Entry`, which no function has. So no caller was blocked, the server compiled all that the tests reach, and it blocked the tests only then. In the platform program of ProjecturEd, one test of 1,444 had this path:
the other tests were blocked correctly, and the server compiled 123,876 slots for this one.

`find_called_name` in [Query.gl](../../compiler/Query.gl) now gives the name `Entry` for this slot, as it does for `default f(Int)` and `language >(Color, Int)`. The server in Julia walks over all its checks and did not have the fault. `OperationServerTest` has eight ways to such a constructor, in both servers.

The answers in the store of the platform program show that this was the only gap: a walk over them from the method back, with this name, finds each test that a walk forward over the machine code finds.

### A constant whose value comes from a closure did not leave the program

**The server in the language stopped an edit with "a fault in the server: the index 1 is outside, the number of elements is 0"** (fault 289), when the edit takes away a constant whose value gives a closure to a method with a type parameter:

```julia
function call_it(compute::F)::Int where {F}
    return compute()
end
const TABLE::Int = call_it(() -> 1)
```

`giulia delete main TABLE` had the fault too, and nothing of the edit went into the store. The method has an exact code `call_it(Any) where {Closure {1, value TABLE()}}`. The store keeps the answer about this code when `TABLE` leaves the program, and the answer names `TABLE` as the
definition that stops it. The search for the functions that can not run follows this name and asked for the errors of `TABLE`. The answer about a definition that does not exist is an empty text, and the reader of a layout can not read it. In the platform program of ProjecturEd, the converter took
away such a constant after an error in it.

`ask_errors` in [ShowAnswer.gl](../../server/ShowAnswer.gl) now gives no errors for a definition that the program does not have. A function in place of the constant had no fault, because the answer about a function that is gone can be read. The server in Julia deletes the constant correctly.
`ComputedConstantServerTest` deletes such a constant and gives it again, with different closures and with an error.

### A type with the first number of a slot was an `AbstractArray` for the run process

**A type of a program became an abstract type of the arrays by chance** (fault 300). `fieldtype(get_part(make_open_couples(hide(Label(1))))::Type, :second)` gave "a value of AbstractArray{Label} has no field second" in place of the answer about `Couple{Label}`.

A type in braces has a number for the name before the braces: the number of the slot of this name, or a number of its own for `Vector` and `AbstractArray`, which have no slot. These two were 0 and 1. But the first slot of a store has the number 1. The server in Julia gives the numbers in the order of a table by names,
and the names of the things come from the chance, so the first slot can be a type. Then `Couple{Label}` and `AbstractArray{Label}` are the same type for the run process. It also ended with "a struct gets another count of values than it has fields". In the program of `NewServerTest` for the kept answers, 2 of 60 starts
of the chance had the fault. The server in the language starts with the slot of a function, so nobody saw the fault there.

The number of `AbstractArray` is now -3, which no slot can have ([Runtime.h](../../runtime/Runtime.h), [Description.gl](../../compiler/Description.gl)). `Type` and `Val` have -1 and -2. `TypeQuestionServerTest` gives the first number to each type of a program, one after the other.

### A call behind code that never comes back had a place in an old list

**An edit stopped with "a fault in the server: the index 2 is outside, the number of elements is 1"** (fault 296), in both servers. It needs a closure with a call that never comes back, and behind it another call or closure:

```julia
function start(plan::Plan)
    return run() do
        before = copy_it(plan)
        return build(plan, 1)
    end
end
```

`copy_it(plan)` has an exact code that stops, because no `copy_inner` takes a `Plan`. The first check of `start` does not know this, and gives `build(plan, 1)` the place 2 in the list of the calls of the closure. Then the compiler puts the stop into the tree and checks again. Now `build(plan, 1)` never runs, so the new list
has only one call, but the node kept the place 2. The code that never runs leaves the tree of a method after the check, but it stays in a closure, whose code comes from another tree. The search for the line of the warning goes through all nodes of the closure and read the place 2. A closure in the code that never runs kept its
type in the same way.

`skip_code!` in [Checker.gl](../../compiler/Checker.gl) now takes the place from each call and the type from each closure that never runs, so each reader of the tree sees no call there. The library hid the fault for `deepcopy` of a struct, because this call has a method now. `TypeParameterServerTest` has 13 forms, in both servers.

### A call beside an own method put its values into the fields without a change

**A field `Vector{Any}` kept a `Vector{Int}`** (fault 298), so the machine code read numbers as addresses. It needs a struct with an own method, and a call that goes to the default constructor with a value of another type:

```julia
struct Two
    places::Vector{Any}
end
function Two()
    return Two([1, 2])
end
```

A struct without an own method has a check that places each value into its field, with a call of `convert` around it. For a struct with an own method, the selection gives the default constructor, and the check then only gave the call its type. The code changes numbers itself, so only a value that needs a method of `convert` was wrong. When
the value has an open type, the run changes it, and the result was right.

`find_called_type!` in [Checker.gl](../../compiler/Checker.gl) now calls the same check of the fields, `find_struct_type!`. `ConstructorConvertTest` compares 20 calls of five structs with stock Julia.

### The default constructor that changes its values wins against a method with a rest

**`Compound(Move[Move(1), Move(2)])` made another value than in stock Julia** (fault 297), without a message:

```julia
struct Compound
    operations::Vector{Any}
end
function Compound(operations...)
    return Compound(Any[operations...])
end
```

Julia has two default constructors here: `Compound(operations::Vector{Any})`, and `Compound(operations)`, which changes the value. The second one is a method as each other one, so it wins against `Compound(operations...)`, and the value has two operations. The language took the second one only when no own method fits, so the value had one
operation, the array.

**The owner approved the rule of Julia on 2026-12-29.** The second default constructor `new Compound(Any)` now takes part in the selection:

- **For known types,** `list_best_methods` in [Selection.gl](../../compiler/Selection.gl) adds it when only methods with a rest fit the call. Each other method accepts fewer types than it. The check then places each value into its field, as for the first default constructor.
- **For a value of an open type,** `find_general_constructor` adds it to the methods that the run selects from. It did this before only when no method takes each value.
- **It also wins when it can not change the value.** `Compound(Move(1))` is an error now, "field operations needs Vector{Any}, Move(1) gives Move". Stock Julia throws the `MethodError` of `convert`. A program that needs this call has a method `Compound(operation::Move)`.
- **An own method that takes the same values** takes its place, as `Compound(operations)`, `Compound(operations::T) where {T}` and `Compound(operations, count = 1)`.

**The order of two methods knows one more rule of Julia.** `Parts(items::Vector{T}...) where {T}` wins against the second default constructor in stock Julia, but `wins_against` in [TypeMatch.gl](../../compiler/TypeMatch.gl) found no order, because a type parameter stands in the types. Against a method with `Any` at each place, the
method with a rest wins when a type there does not take each value, or when a type parameter stands in two arguments. Else it loses, as `Pairs(values::T...) where {T}` beside a struct with two fields. This order holds for each function, so `f(items::Vector{T}...) where {T}` beside `f(item)` is no error now.

**A method with a rest does not take the place of the default constructor.** For the struct `Open` with one field of the type `Any` and the method `Open(items...)`, the call `Open(value)` with an open value was blocked, and the answer named an error that did not exist. The check of the made method `rest Open(Vararg{Any,1})` found the types of the
fields in it.

**The programs that get another result** have a struct without an inner method, a method with a rest, and a call with as many values as the struct has fields, of which one does not have the type of its field. The library, the compiler and the server have no such struct. ProjecturEd has one,
`CompoundOperation(operations...)`: a call with an array of another type than `Vector{Any}` gave one operation, and gives the operations of the array now. Its method `CompoundOperation(operation::Operation)` wins as before.

`ConstructorConvertTest` compares 25 structs with stock Julia, with seven values at each field, for known and for open types.

### The uses of a method left out a call behind an error

**`uses wrap(Int)` did not name `count_first`** (fault 301), although the guide says that a call with an error counts for each method:

```julia
function count_first(count::P) where {P}
    first = find_nothing()          # no function has this name
    return wrap(first)
end
function count_two()
    return count_first(1)
end
```

Without `count_two`, the answer had the call. `count_two` gives `count_first` an exact code for `Int`. This code stops at the error of the method and has no error of its own, and `find_definition_calls` in [Query.gl](../../compiler/Query.gl) took it as the whole truth. Now the error of the method itself counts too. A call whose
method one of the codes knows is still a use of this method only.

`compare_error_uses` in [QueryComparison.jl](../../test/QueryComparison.jl) writes a random method with an error between its calls, once with a type and twice with a type parameter. Before the repair, 106 of 240 programs had a difference, and none has one now. `GeneralAnswerServerTest` has four forms, in both servers.

### The facts of a method left out its general code

**`explain pass --facts` said that no exception leaves `pass`, and a run got a `MethodError` out of it** (fault 302):

```julia
function pass(value::P) where {P}
    return wrap(value)              # `wrap` has a method for `Int` and one for `String`
end
```

The call `pass("a")` gives `pass` an exact code for `String`, and `pass(value)` with an open value selects it in the run, which then runs its general code. The answer had only `pass(Any) where {String}`, with a yes for each fact. When only the run selected the method, each fact was "unknown", because "no call gives them types".

`list_fact_slots` in [FactsAnswer.gl](../../server/FactsAnswer.gl) now takes the general code too when a run can come to it, as the search for the open uses of a field does. Its entry is `pass(Any) where {*}`. The steps that can break the condition of a struct come from the same list, so they name the general code too. The
server in Julia has no `--facts`. `GeneralAnswerServerTest` checks the answer with both codes, with each one alone and with none.

### A closure in a pair had no place in an array of pairs

**`Pair{String,Function}["a" => (() -> 1)]` was an error** (fault 299): "use() gives a closure of its own to convert(Type{Pair{String,Function}}, Pair{String,Closure {1, use()}}), which needs a written result type". The `convert` of the library has one.

The pair has the type `Pair{String,Closure {1, use()}}`, and its place needs another type, so the check puts the call `%placed` around the value ([PlacedValue.gl](../../compiler/PlacedValue.gl)). This made method had no written result type. Its result came from the check of its body, which needs the variables of the closure, and
these come from the check of `use()`, which waited for the result. So the circle came from code that the compiler made, and no change of the program could end it.

`make_language_result` in [LanguageMethod.gl](../../compiler/LanguageMethod.gl) gives a method of the language its written result type, as `map` over the parts of a tuple has one for the same reason. It now gives `%placed`, `%converted` and `convert` the type of the place when the type of the value names a closure. Each other call keeps
the type from its body, which can have fewer values than the place.

The rule of the language stays: an own method that takes a closure of its caller needs a written result type. `Dict{String,Function}("a" => (() -> 1))` is still an error for this reason, because this method of the library has none. `ConvertPlaceTest` compares 13 calls with stock Julia: arrays, `push!`, fields, unions, local functions, and an
own `convert` that takes a function.

### The run took a method for a tuple with names whose parts have other types

**A call that selects its method in the run took a wrong method, without a message** (fault 316):

```julia
function find_kind(y::Int, x::@NamedTuple{a::Any, b::T}) where {T}
    return "own method"
end
function find_kind(y, x)
    return "other method"
end
find_kind(hide(1), (a = 1, b = 2))      # `hide(value)::Any` gives a value of an open type
```

Stock Julia gives "other method", because `(a = 1, b = 2)` is no `@NamedTuple{a::Any, b::Int}`. Giulia gave "own method". Without the second method, stock Julia throws a `MethodError`, and Giulia ran the method.

`@NamedTuple{a::Int}` is `NamedTuple{(:a,),Tuple{Int}}`, so its parts stand in braces and are equal types. The parts of a plain tuple are only below the written types. The compiler has both rules. `fit_type` in [TypeMatch.h](../../runtime/TypeMatch.h) used the second rule for a tuple with names too, and it uses the first one now. The
fault needed a type parameter in the type of the tuple, and another argument of an open type. The tuple could stand alone, in a plain tuple, in a union, in `x::T...`, or behind a `<:`, as in `Vector{<:@NamedTuple{a::Holder{T}}}`.

`NamedTupleSelectionTest` compares 26 types of an argument with stock Julia, with a known and with an open type of the other argument. `compare_tuple_selections` in [TypeParameterComparison.jl](../../test/TypeParameterComparison.jl) writes random methods with such types, and the comparison `type-parameters` uses it: 212 of 1,010
calls of the seeds 1 to 3 had a difference before the repair, and none of 4,085 calls of the seeds 1 to 12 has one now. The match runs only when a call meets new types, because the run keeps the answer of a selection.

**Fault 320 of the same calls is open.** For a value whose type has an open part, as the result of a function with the type `@NamedTuple{a::Any, b::Int}`, the call above takes "other method", and stock Julia takes "own method". `can_named_tuples_meet` in [NamedTuple.gl](../../compiler/NamedTuple.gl) says that such a value fits no
method with a type parameter in the tuple, so the method is not in the list of the run.

### An edit with a list for the constructor of a type parameter stopped the server

**An edit stopped with "a fault in the server: the index 1 is outside, the number of elements is 0"** (fault 328):

```julia
struct Crate{T}
    size::T
end
function make_it(::Type{T}, items...) where {T}
    return Crate{T}(items...)
end
```

Stock Julia takes the program, and so does the server that runs in Julia. The own server prepares the code that an answer names. The check of `make_it` alone does not know `T`, so its answer names the type `Crate{T}` with an open place for `T`. The server asked for the description of this type, then for the description of `T`, and
the layout of `T` does not exist.

No value has such a type, so `compute_description` in [Description.gl](../../compiler/Description.gl) gives an empty code for it now. The code for the exact types of a call names `Crate{Int}`, and that type has its description as before.

`GeneralAnswerServerTest` makes the edit with 7 types of the field and 8 forms of the call in both servers, and it compares the results with stock Julia. Two of the 56 pairs are not in the comparison: `Given{T}(items...)` for a function that takes the type, with a field `Tuple{T,Int}` or `@NamedTuple{size::T}`. They stop with a clear
text, "the selection of … for a value of the type Any is not in the language yet".

The package JSON has this form in `Object(pairs::Pair{K,V}...) where {K,V}`. Its error stays, because a call without arguments gives no types: "a call can leave K without a type, and this place uses it". [language.md](../../documentation/package/compiler/language.md) names the way out.

## 8. What the converter no longer needs

Counted in the converter at caa3c7382, with the comments of each function. Another branch is named in its row.

| After | What goes away | Lines | Special cases |
|---|---|---:|---|
| constants | `find_computed_constants!` 12, `has_same_value_again` 19, the branch in `write_constant!` 7; `StartConstant.jl` 45, on the branch `json-window` (e32fd0f9d) | 83 | 73 functions in the text, and the list `start_constants` of the rules |
| methods that call themselves, or always throw | `write_missing_result!` 33, `find_stopping_functions!` 23, `never_returns` 17, `ends_with_throw` 6, the circles in `write_other_forms!` 7 | 86 | 3 of the 11 entries of `ANSWER_FORMS` |
| places with two types | `list_values` 19, `make_value_list` 9, `find_made_struct` 13, `has_two_structs` 6, and 8 lines of `write_list!` and its messages, counted again at 7819ce177 in [the converter gets smaller](the-converter-of-projectured-gets-smaller.md) | 55 | 1 entry |
| lists from a comprehension, on the branch `ranges-and-lists` | `narrow_list` 18, `narrow_filled_list` 7, `narrow_to_first` 7, `collect_shared` 21, `find_shared_type` 13 | 66 | |
| local functions | `join_local_methods` 17, `join_methods` 30, the support for its error 9 | 56 | 1 |
| the small functions | `iscntrl` 4, `isspace` 10, `write_in_base` 26, which is not needed today | 40 | 3 |
| **This plan** | | **386** | |
| plan A, for comparison | `ElementType.jl` 161, `ListFunctions.gl` 486 without the 30 lines above | 617 | |

- **`open_name!` 6, `write_first_value!` 11 and `open_value` 4 change their form and stay,** because P8 keeps one case.
- **`StoredValue.jl` with 128 lines stays** until Giulia can run the computation of each constant, with 16 lines of `ComputedConstant.jl` and the 4 types of the list `fixed_types`. It writes a value that Julia
  computed, such as the four palettes with 256 lines in the text.
- **13 of the 34 rows of `MESSAGE_ROWS`** lead to a form of `ANSWER_FORMS`. They can go with the last form, and so can `write_other_form!` 17 and the rest of `write_other_forms!` 12.
- **These lines are only 3 % of the converter.** The gain is that each constant is fast without a rule for it, 267 result types that nobody writes, 19 methods more, and a text that is nearer to the source.

## 9. The steps

The number of the steps is fixed. The order is that of gain against cost. Each step lands alone, with its tests, its documents and the numbers of section 11 in this plan. The start of each step and each land need the word of the owner. No step starts before the JSON editor runs in Giulia.

**Step 6 removes the most special cases, but it stays at its place,** because it needs a step of another plan that is not started. When that step is on `main`, step 6 can come directly after step 1. No step between them needs step 6, and step 6 needs none of them.

- [x] **Step 1: the comparison `orders` and the numbers before** (2026-12-27, on the branch `computed-constants`; the results are in section 3 and section 11). It changes nothing in the compiler. The facts of the computations are counted already (P2). *Done when* the comparison of section 10 runs 1,000 programs of the language of today, each difference has a known cause, the table of section 11 has its numbers, and the circles of the editor
  are counted by size.
- [ ] **Step 2: constants with a computed value** (P1 to P5). It changes the sentence "A constant has a literal value" of [GAR-NO-GLOBAL-STATE](../../documentation/rule/architecture-invariants.md#gar-no-global-state) into "The value of a constant never changes". *Done when* the 73 constants are constants in the text of the
  key press, each one is computed at most one time in a process, a draw needs no longer than with the form of the converter, and a test shows each error of P2, P3 and P5. *Needs* step 1.
  - [x] The compiler, both servers, the instances and the executables, with decision 266, the documents and the tests of each error of P2, P3 and P5.
  - [x] The random programs of `orders` with constants, lists, tables, a write and circles of constants: 400 programs, no difference.
  - [x] The key press program with its constants as constants: 71 in the text of 2026-12-26, which had 73 in the text before. A draw needs no longer than with the form of the converter.
  - [x] A trial merge with the branches `call-without-a-meaning` and `commands` on a branch of its own, and the repair of what it found ("What the trial merge found" in section 4).
  - [x] The merge of `main` 9d828cfd2 with `commands`: 1,047 checks of the seven near test files pass.
  - [ ] The merge of the four lands that come before this branch, then the new seed and the exact measures.
  - [ ] The exact measures with this seed, at a time that the coordinator gives, and the tests on GitHub.
  - [ ] The land, with a new word of the owner. The question names the change of GAR-NO-GLOBAL-STATE and each row that is worse.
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
  - *`Dict(:a => 1, :b => "x")` is a `Dict{Symbol,Any}`,* as in Julia, since 2026-12-29 ([decision 318](../../documentation/design/architecture-decisions.md#318-a-dictionary-from-pairs-of-different-types-has-the-types-of-a-list-from-a-rule)). It was an error before, and the converter wrote the types.
    The converter can now leave them out. With them, the compiler knows the type of the dictionary.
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
    `titlecase` of a text, `isvalid`, `argmax(list)`, `isnothing`, `split` with a list of characters, and `sin`.
  - [x] *Four functions for programs that start other programs* (2026-12-30, branch `functions-for-runs`): `findprev`, `shell_escape`, `asyncmap(f, items; ntasks)` and `count_processors()`.
    - `findprev` with a `Char` does not throw at a place inside of a character, and with a function it does. Stock Julia 1.14 does the same. `findlast` calls `findprev` now.
    - `asyncmap` has the group `library/asyncmap.gl`. It starts its tasks, gives them the items and waits for them in the order of Julia, so the random comparison `tasks` can compare the order of all calls. It takes one list, as decision 56 says.
    - A function that changes the length of the list gets an `ArgumentError` in the place of the `DimensionMismatch` of Julia, which the library does not have. The random test found this case.
    - `count_processors()` is the `Sys.CPU_THREADS` of Julia, which the converter must write so. It is a function and no constant, because the number differs between two computers. It calls C, so a test needs `declares(outside_effect)` for it, and no kept result holds the number.
    - The nearest type of the results comes from the run, as for a list from a rule. So the known limit of an instance holds here too: it makes no type that no text of the program names.
  - [x] *Five functions for a server that answers through HTTP* (2026-12-30, branch `semaphore-and-flush`): `Semaphore`, `acquire`, `release`, `flush` for each `IO`, and `bytesavailable` of an `IOBuffer`. They are two of the 19 causes in the list of the HTTP package, which the owner approved as the limit of this work.
    - `Semaphore` stands on `LockedCondition`, as in Julia on `Threads.Condition`, so a waiting task gets its permit in the order of Julia. The random comparison `tasks` has it as one more kind of statement.
    - `flush` of an `IOContext` throws an exception. The library can not read the output inside, and a call that does nothing leaves a text for `stdout` in its buffer. A method in the compiler could reach it. That needs a new seed, and no program needs it yet.
    - The third cause for the library is a range of two bytes, which the next point describes.
  - [x] *A range of two bytes*, such as `UInt8('A'):UInt8('Z')` (2026-12-30, branch `byte-range`). It is one of the 19 causes in the list of the HTTP package, which the owner approved as the limit of this work.
    - `UInt8` has methods of its own beside those of `Int32`. Methods for both types with `where {T<:Union{Int32,UInt8}, R<:AbstractUnitRange{T}}` stop each call whose types only the run knows, because their bodies use `T`.
    - `item in range` compares with the two ends, for `Int32` too. Before, it went through all items.
    - Julia takes the sum of a range from its ends, so `sum(0x02:0x04)` is an `Int`. The sum for each list gave a `UInt64`. The comparison of 180 calls with stock Julia found this case, and also that of `sum(x for x in 0x02:0x04)`.
    - So `sum` of a unit range of `Int`, `Int32` or `UInt8` takes the start and the length, with the formula of Julia. `sum(1:n)` needs no loop now.
    - `sort`, `unique`, `reverse`, `view` and a part of the range give an array, as for `Int32`. The guide has this difference already.
  - [x] *`isodd` and `iseven` for each type of a whole number* (2026-12-30, branch `byte-range`, the owner said yes on the same day). Both took only an `Int`, so `any(isodd, bytes)` stopped with a `MethodError` in the run. One more method for each takes the other eight types, also `Bool`.
    Its body uses no type parameter, so it also takes a value whose type only the run knows. A float is still an error, and Julia takes it. No program needs it yet.
  - [x] *`eachline` of a connection, of the end of a pipe and of a `Pipe` in an instance* (2026-12-30, branch `byte-range`, the owner said yes on the same day). In a function that does not know the type of its stream, the loop needs a type such as `EachLine{TCPSocket}`. An instance makes no type that no text names, so the request stopped.
    Each of the three types has a method of its own now, and its result names the type. `Process` has had one since step 4 of [the plan of the tasks](a-program-has-tasks-files-and-processes.md).
  - *What the tests of the platform and the whole editor name as missing* (2026-12-27, two counts of the converter). The owner did not decide yet which of them the library gets:

    | Function | Tests of the platform that stop because of it, of 1,474 |
    |---|---:|
    | `length(text, first, last)` | 137 |
    | `eachindex(tuple)` | 118 |
    | `iszero` | 86 |
    | `sizeof(text)` | 73 |
    | `append!(list, item)` and `append!(list, a, b)` | 64 and 53 |
    | `foreach(f, tuple)` | 59 |
    | `Base.shell_split`, `Base.isidentifier` | 56, 37 |
    | `nonmissingtype(T)`, a part of step 4 | 38 |
    | `codeunits(text)`, `eachsplit(text, mark)`, `Iterators.flatten` | 32, 24, 22 |
    | `clamp(1.5, 0, 1)` and `mod(5.5, 2)` | 19 |
    | a range of floats as a value, such as `0.0:0.5:1.0`, and `range(a, b; length = n)` | 17 and 5 |
    | `first(values(dictionary))` | 15 |
    | `isvalid(text, place)` | 11 |
    | `'a' in "abc"` | 8 |
    | `parse` and `tryparse` with `base` | 6 each |
    | `map(f, a, b, c)`, `atan(y, x)` and `rad2deg` | 4 each |
    | `cbrt`, `chomp` | 3 each |
    | `Iterators.take` | 2 |

    The whole editor with the tests of the platform has 24,752 definitions, and 810 of them stop. These functions stop the most of them: `Libc.strftime(format, time)` 21, `sizeof` of a text or a list 6, `falses(count)` 4, `view(list, range)` 3, `parse` and `tryparse` with a base 3, `atan(y, x)`, `rad2deg`, `TOML.parsefile` and
    `TOML.print` 2 each. One definition each waits for `cbrt`, `log`, `abs2`, `iszero`, `isprint`, `symdiff`, `allequal`, `escape_string`, `escape_raw_string`, `deepcopy`, `Iterators.countfrom`, `Iterators.drop` and `Iterators.product`. 41 methods wait only for regular expressions.
    The support files of the converter have `codeunits`, `eachsplit`, `isidentifier`, `Base.shell_split`, `chomp`, `isvalid`, `Iterators.take`, `Iterators.flatten`, and `parse` and `tryparse` with a base. The converter drops each one when the library has it.
- [ ] **Step 4: `missing`, `Union{}` and `MethodError(f, args)`** (P11). *Done when* no method of the program stops because of one of these forms, and an open `==` has the same machine code as before. *Needs* step 2 for `const missing = Missing()`.
- [ ] **Step 5: own methods of `convert`** (P12). *Done when* each place where a number converts today also calls an own method, a written `convert(T, x)` follows the rules of Julia, a list changes its type at a place, and a new method of `convert` compiles no
  function whose places had no error, except the callers of a written call that it wins. *Needs* nothing.
- [ ] **Step 6: methods that call themselves, and calls that never come back** (P6, P7). *Done when* the converter writes no result type for a method that calls itself or always throws, 1,000 random programs with circles give the same types in each order, a circle that changes by random edits has the types of a new store after each one, and the limit for a circle of 100 methods holds. It has
  [the comparison by rounds](#an-edit-in-a-circle-the-comparison-by-rounds) from its start, as the assistant recommends. *Needs* step 2 of
  [the compiler names all](the-compiler-names-all-and-never-picks-one.md).
- [ ] **Step 7: places with two types** (P8, P9). *Done when* each row of the first table of section 5 is accepted or has its message with the form to write. *Needs* nothing.
  - [x] The variable and the array, as step 3 of [the converter gets smaller](the-converter-of-projectured-gets-smaller.md)
    ([decision 285](../../documentation/design/architecture-decisions.md#285-the-array-and-the-variable-whose-values-have-two-types)).
  - [ ] The message about the results of a method names the form `::Any` behind the arguments.
- [ ] **Step 8: local functions with more methods, and with keywords** (P10). *Done when* random local functions with 1 to 4 methods select as stock Julia does. *Needs* step 7.
- [ ] **Step 9: the proof.** The converter drops the code of section 8, which is a land of its own in the repository of the editor. *Done when* the lines of section 8 are gone, and the table of section 11 has its numbers after the change.
- [x] **Step 10: keywords in the call of a function value, and in a closure.** The number says when it was added, not its place: it needs no other step, and step 8 uses its second part. The owner approved the build on a branch on 2026-12-28 ("Yes to both"), without a land.
  - *Why:* 25 methods of the editor have such a call, and 18 of them stop only for it. An example is `apply(; text = …, regex = …)` in the widget of the filter bar. No limit of the machine forbids it: [decision 142](../../documentation/design/architecture-decisions.md#142-the-call-of-a-value-finds-its-code-in-the-description-of-the-type-of-the-value)
    left it out. The other way was a form of the converter for each such function, which changes the text of the program.
  - [x] *Part 1, the call.* When the compiler knows the function, `f(x; size = 1)` is the call by the name, with the same code and the same time. When only the run knows it, the call makes one tuple with names of its keywords. The description of the type has one more entry for a function with a keyword,
    `called f(Vararg{Any}; ...::NamedTuple)`, with the mark -2 in the place of the count. The entry makes a tuple of the values and calls `spread f(Tuple; ...::NamedTuple)`, the code of `f(values...; options...)`. So the choice of the method, the default values and the errors are those that exist.
    A function without a keyword has no such entry, and the run throws the `MethodError` of Julia. A call without keywords does not change.
  - [x] *Part 2, the closure.* A closure and a local function take keywords. The call of a known closure goes to a code with the keywords that it gives, `Closure {1, f(Int)}(Any; size::Int)`, which gives each other keyword its default value, as the shorter codes of a closure do for the values before the `;`. The entry for the run
    is `called Closure {1, f(Int)}(Vararg{Any}; ...::NamedTuple)`.
  - *What the work found:*
    - A call of a known function in a variable with `options...` first got the rules of an open call, so a needed keyword was no error of the check. The compiler now asks the question with the name of the function (`get_named_call`).
    - A call of an open function with a list and without a keyword, `draw(items...)`, where each method needs a keyword, stopped with a `MethodError`. Julia throws an `UndefKeywordError`, and Giulia now does too.
    - The `MethodError` for an unknown keyword now has the names and the types of the keywords of the call, as in Julia. This is also better for a call by the name with a list of keywords.
    - A struct that is a function takes keywords in the same way, and its methods with keywords have the same entry.
  - *Tests:* [KeywordValueTest.jl](../../test/KeywordValueTest.jl) runs each form in both languages, with a known function and with one that only the run knows. The random comparison `keyword-lists` now also calls values, structs and local functions with keywords: 5,985 calls in 16 rounds, with no difference.
  - *Times of a call,* where only the run knows the function (in both languages the function comes from a `Vector{Any}`; the machine had other work, so the numbers are not exact):

    | The call | Giulia | Julia |
    |---|---:|---:|
    | without keywords, to a function without keywords | 69 ns | 14 ns |
    | without keywords, to a function with keywords | 72 ns | 14 ns |
    | with one keyword | 612 ns | 18 ns |
    | with two keywords | 662 ns | 18 ns |
    | with one keyword, to a closure | 473 ns | 17 ns |
    | with a list of one keyword | 643 ns | 18 ns |
    | *for comparison:* a call by the name with a list of one keyword, which exists on `main` | 407 ns | 1 ns |
    | *for comparison:* a known function with one keyword | 1.6 ns | 0.5 ns |

    Only a call with keywords whose function the run alone knows needs this time. When the compiler knows the function, the call has the time of a call by the name. Most of the time is that of the code for a list of keywords, which looks for each name in the tuple. A faster way for this code helps both calls. No step does it yet.
  - *Instructions of a call,* where only the run knows the function, on `main` e62da4df0 and on the branch in turns, two rounds with the same counts:

    | The call | `main` | The branch |
    |---|---:|---:|
    | a function without keywords | 65 | 65 |
    | a function with keywords, without a keyword in the call | 86 | 86 |
    | a closure | 93 | 93 |
    | a function with two values | 74 | 74 |
    | `length` | 296 | 296 |
    | a function with `values...` | 2,946 | 2,959 |
    | a function with one keyword, and with two | refused | 3,683 and 3,990 |
    | a closure with one keyword | refused | 2,979 |

  - *The size of an executable:* on `main` 41dedcc6d, a file that only gives a number has 344,155 bytes in place of 340,059 (1.2 % more). The new code of the run process has 1.3 kB, and the file grows by one page. The compiler as a file is 1.3 % larger.
    When the code of the file has a call with keywords of a function that only the run knows, each function with keywords that is a value adds more: 47 kB for the first one, and 2.6 kB for each other one. Without such a call, the build leaves these entries out: a program with ten such functions has 348,257 bytes, and
    415,457 with one call with a keyword. In the converted text of the editor of 2026-12-28, 2 functions with keywords are values, `isempty` and `make_shell_top_placement`, and no function that only the run knows gets a keyword yet. The source has about 12 local functions with keywords, which come when the converter
    leaves them as they are. So the binary of the editor gets about 0.1 MB larger at most.
  - *The exact measures,* on `main` 41dedcc6d: no row of the branch is more than 2 % worse because of this work. The largest ones are the memory of `CompilerRounds` (1.9 % more, 565 to 576 MB), a round of `DictionaryCopies` (1.6 % more instructions) and the first build of the compiler
    (1.3 % more, because the compiler has more code). The row of the memory that one of 16 programs has alone is above its record of 160 kB, but it changes from run to run: 160, 164, 184 and 196 kB on `main`, and 164, 168, 172 and 184 kB on the branch.
  - *Why a round of `DictionaryCopies` has another number:* it depends on the programs that the same server built before it, and not on the code of the branch. The compiler of the branch gives 555,944 instructions for a round when it builds this program first. After the 12 programs of
    the measure it gives 565,944, and 556,944 or 561,944 when one of the 12 is left out. The record of `main` is 556,944. The file has other numbers for its types then. Which search in the run costs more with them is not measured. So a step of 0.5 % is too small for this row.
  - *Two texts of an exception that differ from stock Julia, also on `main`:* the tests of this work found them, and this work does not repair them. A `TypeError` names a function value by its name: `hide(half)::Int`, where `hide` gives an `Any`, says "got a value of type half", and Julia says
    "got a value of type typeof(half)". The second one is the `MethodError` for an unknown keyword of a method that the run selects, whose untyped argument has the type `Any` in the text: `pair(hide(1), 2; other = 5)` with `pair(x::Int, y; size = 1)` and `pair(x::String, y; options...)` says `pair(::Int64, ::Any; other::Int64)`,
    and Julia says `pair(::Int64, ::Int64; other::Int64)`. The type of the exception is right in both cases.
  - *What the converter of ProjecturEd does not need after a land:* the keyword half of `LocalSignature.jl` (`items...` of a local function stays, and `NoKeyword()` goes away), the reason "a keyword" in `ClosureText.jl`, and the reason `:call_of_value` in `ValueText.jl` and `LanguageTable.jl`. This work did not change the converter.
  - *Done when* a missing keyword, an unknown keyword, a default value, `f(; options...)` and a closure with keywords that keeps a variable give what stock Julia gives, with a known function and with one that only the run knows, and this plan has the time of a call that only the run knows, the time of a call without keywords, and the size of an executable.
  - *The land:* on `main` since 2026-12-28 as f2cd57246.
- [x] **Step 11: six gaps that the test sets of ProjecturEd found.** The number says when it was added, not its place: it needs no other step. The owner approved the build on a branch on 2026-12-28 ("Yes to both"), without a land. The six parts are fixed.
  - *Why:* the converter of ProjecturEd translates the test sets of the editor. 12 sets stop only for one of these gaps. Each part compares its runs with stock Julia, and the converter does not change.
  - [x] *Part 1, `atexit(action)` and `exit(code)`* (6 sets). The editor ends the programs of its terminals and removes its folder with `atexit`. Its rules are those of Julia:
    - The action of the last call runs first. The exception of an action goes to the standard error, and the others still run.
    - The actions also run after an exception that no `catch` takes, behind its text, and after `exit(code)`, which keeps its code. An action that calls `exit` changes the code.
    - `exit` runs no `catch` and no `finally`.

    | The end of the run | Do the actions run? |
    |---|---|
    | the function returns | yes |
    | an exception, a full stack, no more memory, or a limit of the language | yes, after the text of the error |
    | Ctrl-C, when no `catch` takes the `InterruptException` | yes. A second Ctrl-C ends the action that runs, and the next one starts. |
    | the limit of the time, which only a test and a function of a server have | no: the limit ends the run and its actions, which have only the time that the run left. An instance that stops gives them the time of a new request. |
    | the limit of the memory of a test | yes, because this is the end by an error |
    | `SIGHUP`, `SIGKILL`, a crash of C, or `exit` of C | no |
    | `SIGTERM` | yes, as in Julia. This came later, on 2026-12-30 ([decision 301](../../documentation/design/architecture-decisions.md#301-the-run-process-calls-the-actions-of-atexit-after-the-end-of-the-run)). |

    *The way:* the run process keeps a list of tasks that did not start, `Base._wait2(nothing, task)`, which is a third form of a function that exists. It calls their functions in the first task after the run ended. So an action can wait, and the other tasks go on then.
    A test must declare `outside_effect` before it can call `exit`, as for each other effect outside of the program.
  - [x] *Part 2, `deepcopy` of a struct of the program* (2 sets). It needs a new way to make a value of a struct without its constructor. The owner chose way B on 2026-12-28 ("Yes").
    - *Way A:* the compiler writes a copy method for each struct. The code of an executable grows with the count of its structs, because a call with an open type can reach each of them.
    - *Way B, which the owner chose:* one new function of the run process makes a struct with the same type and the same field values, without the constructor. The library then replaces each field with its deep copy, as `deepcopy_internal` of Julia does. One method serves all structs, and an own method of the program still wins.
    - *Way C:* the run process makes the whole copy. It is the fastest way, but the C code must then know the rules of `Dict`, `Set` and `IdDict`, and it can not call an own method.
    - *What it also repairs:* fault 255, `deepcopy` of a tuple with names.
  - [x] *Part 3, `invoke` with a written `Val{:type}`* (1 set): `invoke(f, Tuple{Page,Val{:type}}, page, name)`. The code compares the value with the written one, because each `Val` has the same type in a place.
  - [x] *Part 4, a union wins as in Julia* (1 set): `f(::List, ::Union{Nothing,List})` wins against `f(::Doc...)` and against `f(::Doc, ::Doc)` for two lists, because a member of the union is below `Doc`. For two unions, such as `Union{Int,Nothing}` beside `Union{Integer,String}`, Julia can also have a winner. There the run still stops and says so.
  - [x] *Part 5, `intersect` of lists and tuples* (1 set). A tuple with items of different types, an empty tuple, and two ranges with steps have no method yet, and the run says so.
  - [x] *Part 6, `supertype(UnionAll)`* (1 set). In Julia 1.14 it is `Core.AnyType`, and in Julia 1.12 it was `Type`.
  - *Also on the branch, fault 284:* `draw(; options...)` for a value and keywords that only the run knows. The compiler wrote the test for an empty list only when a callable struct of the program had a method without keywords. When all of them had keywords, a function or a closure
    without keywords got a `MethodError`. Now each value that can be a function has the test (`can_select_plain_method`). The new testset of `KeywordValueTest` fails without the repair, and the random programs with the seeds 202612281244 and 202612290055 of `keyword-lists` have no difference with it.
  - *Also on the branch, fault 283:* a line `precompile` had the warning "the code for these types has a step that stops the run" when its method has an error of its own. This error has its own message, so the line has no warning now (`is_line_code_blocked`). The user approved the repair on the branch
    on 2026-12-29. When the program has no error, and only the types of the line stop its code, the warning stays. 9 random programs of the night of 2026-12-29 that had the wrong warning have no difference now.
  - *The land is one land of three branches.* `six-gaps` also holds `faults-286-287` (the repair of the faults 286 and 287) and `keep-lines-of-warnings` (a small edit reads the lines of a warning only in a text that is new). The user approved the land and the push on 2026-12-29 ("I approve
    them"), when all tests pass and no measure is more than 2 % worse.
  - *The exact measures of 2026-12-29,* with one seed for the three branches and with the branch `tables-out` merged. Four of 120 rows with a record are more than 2 % worse than the record on `main`:

    | Row | `main` | `tables-out` alone | This branch | Cause |
    |---|---|---|---|---|
    | `CompilerRounds`: memory of the work | 583,700 kB | 581,420 kB | 614,444 kB, 5.3 % more | The program compiles the source of the compiler, which is 0.4 % longer. The compiler of `tables-out` needs the same memory for this longer source (628,176 kB against 628,356 kB), and both need 594,900 kB for the shorter one. The count of the searches for free memory is the same, 35, but they start at other moments. |
    | from the start to the end of a small file, instructions | 198,967 | 202,537 | 203,143, 2.1 % more | 1.8 % is in `tables-out` alone, and 0.3 % comes from this branch, which gave 203,143 in each of four runs. The cause of the 1.8 % is not measured here. |
    | memory that one of 16 programs has alone | 164 kB | 172 kB | 168 kB, 2.4 % more | The spread between runs: one commit gave 160 to 188 kB. |
    | `load` of one more commit, 10,000 functions, instructions | 6,678,145,097 | 6,705,922,229 | 6,847,616,850, 2.5 % more | It came with the repair of the two lists below. In a series of 12 loads, `main` needs 6.706 G and this branch 6.845 G. When the searches for free memory wait (`GIULIA_SEARCH_RESERVE=0`), they need 6.634 G and 6.637 G. So the searches cost more, and not the new code. Probably a load now starts one more search, but the searches are not counted. |

  - *A choice in the tests:* a list in an action of `EndTest` had 2,000,000 numbers. The tests search for free memory after each 100 values, so this list alone needed 321 of the 420 G instructions of the file. It has 20,000 numbers now, which give 200 searches, and the file needs 96 G.
    The user approved the land and the push with the first two rows on 2026-12-29 ("I approve the 6 points"). The third row is inside the step of its row in the table. The user accepted the fourth row on 2026-12-29 ("Yes, I accept"). The other conditions stay: all tests pass, and no other measure is more than 2 % worse.
  - *The repair of the two lists of a write* (`walk-keeps-one-path`) is also in the land. A write keeps a list of the questions that the request asked, and a list of the reads that wait. Both had a question many times, so the first check of a large program needed more memory than on `main`. Now each question is there one time:

    | Largest memory of the first check | `main` | Before the repair | With the repair |
    |---|---|---|---|
    | a program with 123,000 functions | 3,909 MB | 4,905 MB | 3,799 MB |
    | the whole ProjecturEd | 1,302 MB | 3,022 MB | 1,287 MB |

    One program with 5,500 functions needs more memory in its first `set`: 808 to 817 MB, and 690 to 696 MB on `main`. The user approved the repair ("Land: yes") and this loss ("I accept the loss in that one program, land it") on 2026-12-29.
  - *The land also holds two corrections of the reader comparison* (`reader-texts`): two texts that Giulia and Julia each read by their rules are no difference. The user approved them on 2026-12-29 ("I approve the 8 points above").
  - *The first land stopped before `main` moved.* All 55 random comparisons were green. Two test files had old expectations: `UnionValueTest` for `supertype(Union)`, and the program `CheckerTest.gl` for an `invoke` with a written `Val`. Both now expect what the parts 3 and 6 give.
  - *The land:* on `main` since 2026-12-29 as 944808ff0. All tests and the 55 random comparisons at GitHub passed.
  - *What can go away in the converter.* It does not change with this step.

    | Part | What the converter has for it today |
    |---|---|
    | 1, `atexit` and `exit` | no form. The 6 sets are on the list of the sets that stop. |
    | 2, `deepcopy` | no form. 2 sets are on the list. |
    | 3, `invoke` with a `Val` | no form. `@invoke f(a::Val{:type})` already becomes `invoke(f, Tuple{Val{:type}}, a)`, and this text now runs. |
    | 4, a union wins | no form. 1 set is on the list. |
    | 5, `intersect` | the support function `intersect(first::Vector{T}, second)` in `LibraryMethods.gl` |
    | 6, `supertype(UnionAll)` | no form. The loop of the support function `find_shared_type` over `supertype` now also ends for a list with the types of types. |
  - *Done when* each part gives what stock Julia gives, no build and no run is more than 2 % slower, and this plan names for each part the form of the converter that can go away.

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

| | Measure | Before | After step 2 | Limit |
|---|---|---|---|---|
| 1 | one step with the whole key press program: time, processor time, largest process | 42.1 s, 61.8 s, 1.51 GB; 528.1 G instructions | 43.1 s, 63.0 s, 1.56 GB; 531.3 G instructions (+0.6 %) | 2 % more |
| 2 | one small change of one method of it, until each test has a result: a method that few use, that most use, and 50 methods | 0.47 s, 0.50 s and 0.64 s; 1, 2 and 55 functions | 0.45 s, 0.48 s and 0.67 s; the same functions | 2 % more |
| 3 | the six edits of section 3 | 0/0, 0/0, 424/200, 400/200, 201/200 and 1/200 (functions that compile / tests that run) | the same; another value of a computed constant 1/200 in 90 ms | equal counts; a computed constant as the row of the scoped value |
| 4 | the machine code of the program, and its count of functions | 8,140,801 bytes; the compile from nothing makes 20,126 functions | 8,149,800 bytes (+0.1 %); 20,360 functions | not larger |
| 5 | one draw of the window | 6.51 ms, with the font tables computed one time by the form of the converter | 6.4, 6.8 and 7.0 ms in three runs, without this form | 8.8 ms or less, without the form of the converter |
| 6 | one key press, the middle one; the slowest one of 1,000; the instructions of 1,000 keys | 0.82 ms; 4.05 ms; 17.28 G | 0.81 to 0.85 ms and 4.2 to 4.8 ms in three runs; 17.27 G | not slower |
| 7 | one search for free memory with the constants of the program | 0.98 ms | 0.94 ms | not slower |
| 8 | an edit in a circle of 100 methods, on one core | 18 ms, with written types | the same | 100 ms |
| 9 | the exact measures of the compiler (`run-measures.jl exact`) | the records on `main` | not measured yet: they need a quiet computer | the bounds that the owner gave for them |

**How the rows were measured** (2026-12-27, 2 cores, one run of the measure tool, and three runs after for the rows 5 and 6). Other jobs used the computer too, so a time can differ by 10 %. The instructions do not depend on them:

- *Before* is Giulia 80c05cd08. *After* is the branch `computed-constants` with a build of the tests in place of a new seed.
- The text is the one of the evening of 2026-12-26 (`program.gl` with the hash 9bba7c92ad7fffc2), with small repairs so that it fits this library. It is faster than the text of 2026-12-26 in section 1.
- *The text after* has a constant for each of its 71 constants, and no form of the converter: 0 errors, and its 131 tests pass. The times are those of a text with 43 of them, because other jobs used the computer during the run with 71. The instructions, the sizes and the memory are those with 71.
- The first picture needs 16 to 17 ms in place of 23.6 ms, and the memory after it is 20.8 MB in place of 29.1 MB, because the start computes no table that nobody reads. The smallest program needs 19 % fewer instructions from its start to its end.

**What got larger, for the question about the land:**

- *The smallest executable of the measure tool* by 2.8 % (290,907 to 299,099 bytes, two pages), and three more rows of `measure/record.tsv` with the size of a file (section 4, "The size of an executable"). Their limit is 1 %.
- *The load of the library into a new store* by 2.1 % (5.33 G to 5.44 G instructions). `measure/record.tsv` has no row for it. Only the measure tool of the converter has one.

The exact measures with the real seed decide both numbers.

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
- *The tests of `line-codes` with `typeof(…)`* stay green: "a line that names a function" in PrecompileLineTest, those in ReaderTest, PrinterTest and CheckerTest, and the functions in the lines of the random comparisons.

### What the owner decided

- **Giulia takes `::typeof(f)`** (way A), on 2026-12-27. The type stands at each place of a type (P13), as the design proposed it.
- **A delete of the function leaves the method with an error** (P15), as for a struct.
- **The build starts now, on a local branch.** It starts from `line-codes`, which has parts of this step, and from `call-without-a-meaning`. It lands after `call-without-a-meaning`, the branch of the commands, `computed-constants` and `line-codes`, with a
  question of its own.
