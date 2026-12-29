# A missing form is an exception in an executable

> **Status (2026-12-29):** done. The owner decided the points of section 2 ("way B") and the function for the bodies of the converter on 2026-12-29, and approved the land and the push on the same day. The branch lands as a part of `language-joined`, which has the seed and
> the exact measures. The points of section 3 are proposals that the owner approved with the land. The decision has the number 317. The converter of projectured-julia uses the new function in a branch of its own after the land.

## 1. The problem

A running program can reach a form that Julia has and that Giulia does not have yet. Then the whole program ends, and no `catch` takes this end
([decision 174](../../documentation/design/architecture-decisions.md#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them)). A test needs this rule. Without
it, a program could take another way than in Julia, and nobody would see it.

In an executable, the same rule loses the work of a person. The editor has a `try` around each operation, because it must go on when one part of it has a fault
([decision 50](../../documentation/design/architecture-decisions.md#50-a-fault-is-an-exception)). But one missing form in one operation closes the window, and the document is lost.

```julia
function run_operation(operation)
    try
        apply(operation)                       # comes to an operation of two types that only Julia has
    catch exception
        show_fault(exception)                  # today: never runs, the process ends with the exit code 1
    end
end
```

## 2. What the owner decided

1. In an executable that `giulia build` makes, such a stop throws an exception of its own type. A `catch` takes it, `finally` runs, and `showerror` writes the text of today.
2. The text also goes to the error output of the program, also when a `catch` takes the exception. So no missing form stays hidden. A place that throws again and again writes it one time.
3. Without a `catch`, the program ends as today, with the same text and the same exit code.
4. Tests, `evaluate`, `explain`, `run_code` in a test and all random comparisons stay as they are: the stop ends the run there.

## 3. The form, as a proposal

**The type is `MissingFormError`, with the field `msg::String`.** It is a type of the language below `Exception`, as `ConditionError` is, which stock Julia does not have either. `showerror` writes `msg`
alone, which is the text of today. A program can name the type and read `msg`. It can not make a value of it, so the text of each such exception is in the error output.

**The error output of a caught one** has the two lines of an end, with other words at the start:

```
editor: a missing form: Giulia has no `length` of `Sheet` yet, and Julia has one
editor: made from program 12 of main; calls 512:1a 77:3f 80:2c
```

The second line has all calls that waited, and `giulia explain-fault` gives the function and the expression of each one from it, as for an end. The command takes the last fault of its input. The file itself has no text of an
expression today, and it gets none.

**The text comes at each throw that a handler takes:** a `catch`, a `finally` or a task. The first design wrote it only for a `catch`. But a `finally` with a `return` and a task that nobody waits for lose an exception too, and
then the form stays hidden.

**A place is the call that stopped, together with the text of the reason.** The call alone is not enough: a call in a function of the library can stop for many types, and only the first one would be
shown. The process keeps a number for each place that it wrote. After 1,000 places it writes one last line, which says that it shows no more of them.

**Why a limit, and why 1,000:** a text can hold a value of the program, such as `the exponent 30000 of a float`, so one call can give new texts without an end. Without a limit, a loop would fill the error output and the memory. The limit is far
above the real count: all kinds of section 4 have about 100 places in the run process, and a person reads some of them. The table for 1,000 numbers has 8 kB, which the process gets only when a missing form comes, and a throw at a known place
compares at most 1,000 numbers.

**An end after a `finally` or a `rethrow()`** has the reason of the first throw, as each other exception. The error output then has both texts: that of the throw, and that of the end.

**A declaration says nothing about this exception,** as it says nothing about a full stack. `declares(throws_nothing)` is about the exceptions of Julia, and Julia throws none here. So the facts of a method
do not name the type either.

**The comparisons keep the old stop with a variable of the environment:** `GIULIA_MISSING_FORM=stop`. An executable reads it at its start. This is the smallest way: one test in the process, and the same file
serves both. **Rejected: an option of `giulia build`.** It needs a word in the command, in the help and in the header of the file, and a comparison would test another file than the one that a person
gets.

**The switch is one place of the run process.** The code of a program does not change: it calls `stop` of [Machine.c](../../runtime/Machine.c) with the kind of the fault, in a test and in an executable.
Only [Executable.c](../../runtime/Executable.c) tells the machine to throw. So a kept result of a test stays right, and a program without a missing form runs the same instructions as today.

## 4. Each kind of stop

| Kind of stop | Example of its text | Today | In an executable after the change |
| --- | --- | --- | --- |
| a place in the code where the check found a missing form (`STOP_NOT_YET`), also a call above 8 types inside each other | `the type T in a call that selects its method in the run is not in the language yet` | ends | exception |
| an operation or a call that Julia has for these types | ``Giulia has no `length` of `Sheet` yet, and Julia has one`` | ends | exception |
| an array without a written type, whose type no text names | ``an array without a written type, such as `Any[...]`, for values of the types … is not in the language yet`` | ends | exception |
| a field, or a question about a type, that only Julia answers | `the language does not have the field size of Vector{Int}` | ends | exception |
| a selection that the run refuses: by the types in a tuple, or with two methods of which Julia can prefer one | `…; Julia can prefer one of them, and the language does not know which one` | ends | exception |
| a limit of the run process for types: 16 unions, 8 type parameters, the count and the names of the made types | `a type with more than 8 types in its braces is not in the language yet` | ends | exception |
| the power of a float with an exponent outside of -4096 to 24576 | `the exponent 30000 of a float is outside of …` | ends | exception |
| a use of the value of a call that gives none | `the called function gives no value, and the place of its call needs one` | ends | exception |
| a fault of Julia, a broken `requires`, `provides` or `maintains`, a full stack | `the index 4 is outside, …` | exception | the same |
| a broken declaration, full memory, tasks that all wait, an `exit`, a constant that needs itself, `free_address!` of a value that is not fixed | `each task waits for another one` | ends | the same |
| a method that the build left out by mistake | `internal error: this file has no code for …` | ends | the same: it is a fault of the build and no missing form |
| `giulia run`, a test, `evaluate`, `explain` | all of them | ends the run | the same |
| a body that the converter writes for a method that can only stop: it calls `error(text)` | `the program has no text for StructUtils.fieldnamestrings(::Type{T})` | `ErrorException`, which a `catch` takes; the text is in the error output only at an end | exception, after the converter calls `stop_at_missing_form(text)` (step 8) |

The last program with the chat has 83 of these bodies. **The owner decided on 2026-12-29** that they must always write their message to the error output too, as a later step on a branch without a land. A program can not make a `MissingFormError`, so
the language gets a function for the converter: `stop_at_missing_form(text)`.

## 5. What can go wrong

- **A function of the machine can stop in the middle of its work.** Until now the process ended there. Now it goes on, so no list and no table can stay half changed. About 100 places call `stop` for a missing
  form. Step 3 reads each one.
- **The text lies in one buffer of the process,** and the `catch` makes the exception from it. The report must not change it between the two.
- **A report must need no memory of the program,** because it runs before the jump to the `catch`.

## 6. The steps

1. [x] **The type.** `MissingFormError` in the names, the fields, the print and `showerror` of the compiler, and in the list of the types that a `catch` gives to the machine.
2. [x] **The throw.** `stop` throws for the kinds of a missing form when the process asks for it. The report with its places, the end after a `finally` and a `rethrow()`, the declarations, and
   `GIULIA_MISSING_FORM`.
3. [x] **Each place that stops** gets a look: what it changed before the stop. A place that leaves something half changed gets a repair, and the plan names it.
   - **One find: the types that the run makes.** A type goes into the table before its parts are known, so an end in the middle of this work left it half made. The next use then found it there and went on with it. Now a missing form
     and a full stack take away the types that are not complete (`forget_unfinished_types`). A full stack that a `catch` takes had this fault already, in each kind of run (fault 321, in a commit of its own before the others): with `struct Link{T} value::T; next::Union{Nothing,Link{Pack{T}}} end`, the
     first use of a `Link{Char}` that only the run knows gave a `StackOverflowError`, and the second one ended the run with "the run made types whose names have more than 16 MB".
   - **An open limit beside fault 321:** stock Julia gives the length 0 for both uses, with a warning about a full stack inside of Julia. Giulia gives a `StackOverflowError` for both. The repair makes the two answers equal, and it does not give the
     answer of Julia: for this, the run process must find the type of a field only when something needs it.
   - **No other place** leaves something half changed: the selection writes a row only after its last stop, the operations write only after their last stop, and the static buffers get new texts at each use. The rows of the selection
     table hold only complete types.
   - **A small leak stays:** a stop inside of the work on a form can leave some lists of C memory, some hundred bytes at each throw.
4. [x] **The tests:** a new file `MissingFormTest.jl` with one executable. For each kind in section 4: a `catch` takes it and the program goes on, `finally` runs, the text is written one time for each
   place, an end without a `catch` has the text and the exit code of today, a task that fails gives it to its `wait`, and the variable brings the old stop back. A test and `evaluate` still stop.
5. [x] **The comparisons** that run executables set the variable.
6. [x] **The documents:** decision 317, a note at decision 174 and decision 50, [language.md](../../documentation/package/compiler/language.md),
   [runtime.md](../../documentation/package/runtime/runtime.md), [executable.md](../../documentation/package/runtime/executable.md).
7. [x] **The checks:** the near test files, a few rounds of the comparisons `executables`, `executable-tasks` and `language`, and the size of a small executable before and after. The seed, the exact measures
   and all test files come with the land.
   - **The size:** the run process of an executable has 333,032 bytes, and 332,696 before.
   - **The near files:** 20 files passed at a9d952d6e (6,377 checks). `ComputedTypeTest`, `GeneralCodeTest` and `NamesTest` passed at 611bff3f4, and `TypeParameterFormTest` and `TypeQuestionTest` at 21653b1ec.
   - **The testset of fault 321** is in `ComputedTypeTest`, where it costs less than 1 % of the limit. It moved there because one run of `GeneralCodeTest` used 93 % of its limit. The testset was not the cause: this file uses 73 to 93 % in different runs, on
     each branch.
   - **The comparisons** at 611bff3f4 show no difference: 8 rounds of `executables`, 8 rounds of `executable-tasks` and 3 rounds of `language`.
   - **One find in the tests:** `TypeParameterFormTest` took the constant `NAME_VALUES_PLACE` as the number of a name. With the two new names, this number has no call in the test, and the test failed. It now leaves out each constant that ends in `_PLACE`.
8. [x] **The bodies of the converter.**
   - [x] The function `stop_at_missing_form(text)` of the language, with its test and its documents. It takes one `String`, gives no value, and writes the same call of the run process as a missing form (`FAULT_NOT_YET`). So it needs no change of the run process.
   - What follows in projectured-julia: the converter calls it in place of `error(text)` in `StoppingMethod.jl` and in the support function `stop_call`. The session "Giulia converter 2" does this after the land.
   - **A difference for the converter:** in a test, `error(text)` gives an `ErrorException`, which a `catch` takes. `stop_at_missing_form(text)` ends the test, as each missing form does.
   - **The effect on ProjecturEd:** a test set of ProjecturEd that catches the error of one of the 83 methods passes today and ends then. The session "Giulia converter 2" counted them on 2026-12-29 in the kept results of the
     kernel, the platform and the formats: exactly 1 of the sets that pass today, `test_reference_rules_the_object_is_closed` of the kernel. It asks only for some exception, and Julia gives another one there. So it passes for a wrong reason today.
