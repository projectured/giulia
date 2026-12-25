# Five forms for the JSON editor

> **Status (2026-12-25):** the owner said yes to the work on a branch ("Yes to all repairs and lands"), and then "Yes" to the land and the push when all checks at GitHub pass, with
> 4.9 % more instructions for "the compiler as a file compiles its source". The branch is `json-editor-forms`. The five parts are built, and also the test `value isa T` with a type of the
> run (2.6), which the coordinator of the sessions asked for first, after the owner said to do the way to the JSON editor first. The land is left. It comes behind the branch `open-property`.

## 1. The problem

The JSON editor of ProjecturEd has 14 methods that Giulia refuses because of a form that the language does not have. Five forms are behind ten of these methods:

| Part | The form | Methods of the JSON editor | An example |
| --- | --- | --- | --- |
| 1 | a closure with a default value | 3 | `(text, place = Any) -> place` |
| 2 | the length of a text | 2 | `length(document)` with `document::AbstractString` |
| 3 | a field name or a type that only the run knows | 2 | `getfield(out, name)`, and `type <: T` with `type::Any` |
| 4 | a list with a value of a type that only the run knows | 1 | `[wrapper.content]` |
| 5 | a wrong message | 3 | `b[o + 1]`, when only `o + 1` has an error |

Part 5 makes no method work. It names the real error, which the method then can repair. So at most 8 of the 14 methods work after the five parts. The other four methods
need two forms that this plan does not have: `f(items...)`, which another branch builds, and a local function with two methods, which the editor can write in another way.

## 2. The parts

### 2.1 A closure with a default value

**What Julia does.** `(a, b = 1) -> body` makes a value with two methods. The method for one value computes `b` and calls the method for two values. The default value
is computed at each call, it sees the arguments before it, and it sees the variables around the closure. A local function `add(a, b = 1) = a + b` is the same.

**The design.** A closure has exactly one method with a body, so a call with fewer values selects nothing. The type of the closure gets one code for each count of
values that a call can give: `Closure {1, f(Int)}(Any, Any)` and `Closure {1, f(Int)}(Any)`. The tree of a shorter code has the default values first, each as an assignment
of its argument, and then the same block. So no new kind of slot comes, and each place that finds a line of the method for the code of a closure stays right.

- In the shorter code, the variable of the argument has the written type of the argument, as in the whole code. So both codes have the same types and the same result type.
- The check of the method checks each default value one time, with the arguments before it. A default value must fit the type of its argument, as for a function
  with a name. So a shorter code has no error of its own.
- The answer about a closure says how many values a call must give. The description of the type lists one entry `called …` for each count, as for a function with a name.
- A closure stays without keywords, and the message says so.
- Two forms are refused, each with a message: a default value that names its own argument or a later one, such as `(a, b = b) -> b`, because Julia then means the variable
  around the closure; and a closure in a default value.

### 2.2 The length of a text

`length(text)` counts the characters, as in Julia: one for each step of a loop over the text, also when it has wrong bytes. The call of a value of an open type, such as
`document::AbstractString`, selects this method in the run.

### 2.3 A name or a type that only the run knows

`getfield(value, name)` with an open `name` tests the name in the run: a `Symbol` takes the way of `getfield(value, name::Symbol)`, an `Int` the way of a field by its number,
and each other value throws, as in Julia. The branch `open-property` of another session changes the same function, so this part comes last.

`type <: T` with a value of an open type tests in the run that the value is a type. Julia throws a `TypeError` for each other value.

### 2.4 A list with a value of a type that only the run knows

`[value]` with `value::Any` makes a list whose element type is the type of the value, as in Julia. The code of a method with type parameters already makes such a list in the
run. The two limits of this way stay: values of two types that are not both numbers end the run, and so does a type that no text of a program names, when the program can change.

A list is a `Vector` for the compiler, also with a value of a union. Only the run knows its element type.

### 2.5 The message about a value with an error

`b[o + 1]` with `b::Any`, where `o + 1` has an error, gave two errors: the one of `o + 1`, and "an index needs a value of an exact type, b gives Any". The second one is wrong,
because the call of an open value selects its method in the run. A call with an open value and a value with an error gives no error of its own.

### 2.6 `value isa T` with a type that only the run knows

Each constructor of a document of the editor calls `_check_constructed_value`, which asks `value isa declared_type` with an argument `declared_type::Type`. 14 of the 63 waiting
tests of the key press stop there. The right side of `isa` can be a variable, a field, an index or a call: then it is an expression with a value, and each other form
stays a type of the text. The run process has the test already, because the general code of a method uses it: whether a type can hold a value. A right side that is no type throws
the `TypeError` of Julia. Such a test tells the checker nothing about the variable on the left side.

### 2.7 What the work showed

- The order of the work was: 2.5, 2.1, 2.2, 2.4, `<:`, `getfield`, `isa`. All seven share the test copy of one branch, and each has a commit of its own.
- `S <: T` with an open side needs a test of each open side before the question, and Julia tests the left side first.
- `length` of a text needs a helper of its own, because a text can have wrong bytes. Its count is the one of a loop over the characters.
- `(a, b = b) -> b` and a closure in a default value are refused. No method of the editor has one.
- An executable did not have a method that takes the array of `[value]`: the code of a method without type parameters names no type of such an array. Now the code names the open type of
  the array, such as `Vector`, and the builder counts each array type below it as made. The random comparison `executables` did not find this, because its programs have no
  method that only such an array selects. `ExecutableSlotsTest` has a program for it, and one for each other new source of a value.
- The reader of Julia code in the tests needs each new form too: `test/JuliaReader.jl` takes a default value of a closure, and a value behind `isa`.

## 3. The checks

For each part: a test that compares the results with stock Julia, a test of the messages, and the near test files. For the branch: a new seed, an exact comparison of the
compiler that compiles itself, the measures of the record, and one round of random comparisons for each kind that has the form.

**The results of 2026-12-25,** with the fourth shared entry (c50bcbac4) below the branch:

- The near test files pass, also the ones that compile the compiler with itself. One round each of `memory`, `scopes` and `executables` shows no difference. Their random programs
  have the new forms now.
- The nine methods of the key press with an operation on a value of an open type give the results of Julia as small programs, and so does the check of the constructors with
  `value isa T` and the write into the cell behind it.
- The new seed has 22 functions more, and the second clone of a chain writes the same seed.
- **The cost:** against the fourth entry, no exact row is more than 1.2 % worse but one. "The compiler as a file compiles its source, instructions" is 4.9 % worse: the source grew by
  0.6 %, and the run passes the limit of one more search for free memory, 10 in place of 9. One search needs about 640 million instructions, which is 4.1 %. The same row for a fixed older source did not change.

**After the merge with `open-property`** (2a9354ba5), which has the own properties, the dictionaries, a union as a value and the smaller executables:

- The test of `value isa T` has 7 types more that contain `Union`, and a union as a value. The answers are those of Julia.
- "Giulia converter 2" counted the 127 tests of the key press on 0755d0ffb, the first state of this merge: no test gives another result than Julia, and none of the forms of this plan is the cause of a refusal that it knows.
- The check of the whole text of the key press needed 0.5 % more instructions with this branch than without it (11002fbe3 against 91204d6eb), and 33 definitions more pass.
- **The cost of 3e74b6782 against the joined entry:** "the compiler as a file compiles its source, instructions" is 0.1 % better, because both runs have 10 searches for free memory now. One of the
  97 exact rows is more than 2 % worse: the largest memory of the same run, 493,572 kB before and 505,624 kB now, which is 2.4 % more. The compiler of this branch needs 493,592 kB for the source
  of the joined entry, so the cause is only the source of the compiler, which grew by 0.6 %. `load` of 10,000 functions into an empty store needs 1.8 % more instructions, and each other row is
  less than 1 % worse.

## 4. The steps

1. [x] The message about a value with an error (2.5).
2. [x] A closure with a default value (2.1).
3. [x] The length of a text (2.2).
4. [x] A list with an open value (2.4).
5. [x] `type <: T` with an open value (2.3), and `value isa T` with a type of the run (2.6).
6. [x] `getfield` with an open name (2.3).
7. [x] The checks of section 3 on this machine, the documents of the language, and the report to the owner.
8. [ ] The land, after the word of the owner: all test files and all random comparisons at GitHub, and the new records.
