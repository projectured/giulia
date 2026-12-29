# An executable has only the methods that its values can reach

> **Status (2026-12-25):** approved by the owner on 2026-12-25 ("Yes, approve the plan and push it"). Step 1, the probe, is complete, and its numbers are in [section 5](#5-the-steps). The owner started step 2 on 2026-12-25 ("Yes"). Step 2 is complete on 2026-12-25, and lands together with the dictionaries. Step 3 is not built. The design and the proposals of section 2 are the assistant's, and the owner
> approved them with the plan. The start of each step and each land need a word of the owner.

## 1. The goal

A program prints a value of an open type:

```julia
struct Circle
    radius::Int
end

function main(arguments::Vector{String})::Int
    shapes = Any[Circle(1), 2]
    for shape in shapes
        print(shape)
    end
    return 0
end
```

**The problem.** `shape` can be any value as far as the type `Any` says. So the call `print(shape)` can reach each `show` of the program and of the library, and `giulia build` puts all of them into the file: the `show` of
a dictionary, of a set, of a pair, and each function that these call. But this program never makes a dictionary. No run can use this code.

**Each new type of the library makes each such file larger.** The numbers come from the branch of the dictionaries, on 2026-12-25. They are the bytes of the whole file, with the number of its functions in parentheses:

| The program | Without a library | With `IdSet` | With `IdSet` and the dictionaries |
|---|---|---|---|
| the towers of Hanoi, exact types only | 283,736 | 283,736 | 287,832 |
| a `print` of a value of an open type | 319,777 (84) | 329,185 (123) | 370,145 (262) |
| `push!`, `length` and `==` with values of an open type | 293,985 (38) | 302,305 (69) | 412,001 (399) |

So the last program grows by 40 %, and it uses no line of the new code. The library is at its start. The texts, the dates and the other parts of the library of Julia come later, and each of them has a `show`.

This plan answers one question:

**Can `giulia build` leave out each method that no value of the program can reach, while each executable gives the same results and the same errors as today?**

**The measure of the goal:** with the dictionaries in the library, each of the three files is at most one page (4,096 bytes) larger than without a library, with the same run process in both. The run process of the
branch has a new hash of a text, which can add one page of its own. So step 1 measures the column "Without a library" again with that run process.

## 2. The proposals

| | Proposal | Rejected |
|---|---|---|
| P1 | **Only `giulia build` leaves methods out.** `giulia run`, the tests and an instance keep all methods, because an edit or a request can make a value of each type at any time. | The same rule for a run in the server. |
| P2 | **A method of an open call goes into the file only when the program can make a value for each of its places.** The builder finds the types of these values with two lists ([section 4](#4-the-design)). | A list of the types that the author writes. A person forgets a type, and the run then fails. |
| P3 | **When the builder is not sure, it keeps the method.** So a file can have a method too many, and never one too few. | An exact analysis of the values at each call. It costs more time in each build. The probe shows what the simple rule misses. |
| P4 | **The code of an open call stays as it is.** It finds each method through a number in a table. The place of a method that the builder left out gets the address of one function of the run process, which ends the run with an error. | New code for each open call in each build. The build then compiles code that the store already has. |
| P5 | **`hasmethod` and the text of each error stay as they are.** The list of the methods of a call stays whole in the file. Only the code of the methods goes. | A smaller list. `hasmethod(show, …)` could then give `false` in the file and `true` in a test. |
| P6 | **A build refuses the same programs as today.** An error in a method that the builder leaves out still stops the build. | To accept the program. A later edit in another place, which makes one new value, would then stop the build with an old error. |
| P7 | **The rule holds for all methods,** those of the program and those of the library. | A special rule for the dictionaries. |
| P8 | **The dictionaries land after step 2.** Until then they stay on their branch. | To land them now. The third file of section 1 then grows by 36 % on `main`. |

## 3. What an executable does today

- **The builder follows the calls.** It starts with the function of the command. It adds each slot that the code of a slot names, until no new one comes (`find_executable_slots` in [Build.gl](../../server/Build.gl)).
- **An open call names all its methods.** Its code tests the type of the value and calls a method, or it asks the run process, which reads a list of all methods that can fit
  ([decision 161](../../documentation/design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)). So the builder adds all of them.
- **A call goes through a table.** The code reads the address of a method at the number of its slot. So the code of a caller does not change when a method is not there.
- **A value in an open place has the number of its type in front of it**
  ([decision 100](../../documentation/design/architecture-decisions.md#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box)). The code that makes the value writes this number, so this code names the type.

The last fact makes the plan small: **the builder can read from the code that exists which types a program makes.** It needs no new analysis of the program.

## 4. The design

### 4.1 Two lists

The builder keeps two lists: the methods that the program reaches, and the types that it can make. It repeats these rules until both lists stay:

1. The function of the command is in the first list. `String` and `Vector{String}` are in the second list when the function gets the arguments of the command. A value can end the run, and the file then writes its text.
   So the function that writes this text is in the first list too, for each type of such a value. The builder before this plan adds these functions in the same way.
   When a method of the first list can end the run with a value of an open type, one function writes the text for all types, and the functions for single types are not in the list. So the builder decides this last, when no other rule adds a method.
2. For a method of the first list, each method that its code calls directly comes into the first list, and each type that its code names comes into the second list.
3. For an open call of a method of the first list, a method that can fit the call comes into the first list when, for each open place of the call, the second list has an *exact* type that the method accepts there. A test such as
   `x isa AbstractDict` brings an abstract type into the list. No value has this type, so it accepts no method, and it brings no type below it.
4. For a type of the second list, the types of its fields, of its elements and in its braces come into the second list, and so do those in the braces of the type above it. A read of a field with an open name puts such a part into an open place, and the run process then takes the number of its type from the description of the struct.

In the example of section 1, the second list has `Circle`, `Int`, `Vector{Any}` and the types of the arguments. No rule brings `Dict`, so no method that needs a `Dict` comes into the first list.

### 4.2 Where a value can come from

The lists are right only when they know each source of a value. The sources, and the rule that covers each one:

| Source | How the builder sees it |
|---|---|
| a `new`, a constructor, an array, a number or a text in an open place | the code names the type: rule 2 |
| a part of another value | rule 4 |
| an element of `Vector{T}(undef, 1)`, or a field that `new{T}(size)` leaves without a value, where `T` stands only in the braces of another type, as in `Kind{Point}()` | the types in the braces of a made type count as made, and so do those in the braces of the type above it, of an abstract type and of a union that stand there: rule 4 |
| a tuple in an open place | it has the number of `Tuple` in front of it, and the types of its parts stand in the value. So when `Tuple` is in the second list, each type of a tuple counts as made, also with names |
| `[a, b]` with values of a type that only the run knows | the run process finds the type of the array from the values, and the code names no type. So arrays of all types count as made when the first list has the code of a method for all types of its type parameters |
| a type as a value that only the run knows, such as `fieldtype(typeof(x), name)`, and the field `expected` of a `TypeError` | the run process makes its box, with the type `DataType` or `UnionAll`, and the code names only `Type`. So a code that names `Type` counts both as made |
| a value whose type comes from a list of types, as in `f(kind::Type{T}) where {T}` with `kind` from `subtypes(Shape)` or from `list_argument_types(f, 1)` | the list names its types, and the lists of the abstract types in it. So the types of each list in the file count as made |
| an operation with open values, such as `a + b` | it makes the types of the language that its code names: the numbers, `Char`, `Symbol`, `Bool` and `String`. The types of its methods do not count, as for each open call |
| an exception that the run process makes, such as `BoundsError` | a function with a `catch` names all exception types of the language and the types of the values in them, and so does each function that makes a task or waits for one: rule 2 |
| the result of a method that an open call selects | a method can give a struct that can not change as its plain fields, and its code then names no type. The code of the open call puts the result into a box and names the type there. So when rule 3 accepts a method and the result of the call has an open type, the type of the result of the method counts as made |
| the result of a closure or of a function that is a value, such as `f(x)` with an open `f` | the code of the slot `called f(Any)` puts the result into a box and names its type. This code counts as the code of a method: rule 2. It also names the types of the arguments that it tests, and P3 accepts that |
| a type that the program makes while it runs, such as `Held{typeof(x)}` | each type of the same family counts as made |
| a call of a type that only the run knows, such as `T(3)` with `T = first(subtypes(Shape))` | the language refuses this call today, so no program shows the source. It comes with the types that select a method (step 4.5 of [a-call-selects-its-method-when-the-program-runs.md](a-call-selects-its-method-when-the-program-runs.md)). From then on, each struct that has a description in the file counts as made when the code of the first list has such a call. The branch that lands second adds the rule and its test |
| a value from the braces of a type, such as the symbol `S` of `Val{S}` | the language refuses `Val{S}` today, so no program shows the source. It comes with the types that select a method too. From then on, the type of such a value (`Symbol`, `Int` or `Bool`) counts as made. The branch that lands second adds the rule and its test |
| a value in the text of a request | a file has no requests. The arguments of the command are texts |
| an address of a library of C that the program reads as a `T` | the code that reads it names `T`: rule 2 |

**A test of a type names the type too.** `x isa Circle` brings `Circle` into the second list, although it makes none. Proposal P3 accepts that.

**An open call must not count as a maker.** Its code names the type of each method, only to compare it. If these names counted, each type would be in the second list, and the plan would gain nothing. The same holds for three other places that only
name types: the methods of an operation, such as `push!` and `==`; the list of the methods that the run process reads; and the list of a `hasmethod`.

**A trap.** The code of an open call can have a copy of a small method, and this copy can make a value. So the builder does not read the names in the code of an open call at all. It takes the methods of the call, and it reads the code of each method that
rule 3 accepts. So it also sees what a copy makes.

### 4.3 The place of a method that is not there

The run process fills the table when it loads the file. Each number without a method gets the address of one function of the run process. If a run reaches it, the run ends with this text:

```text
internal error: this file has no code for a method that the program selected. Please report it, and use `giulia run` for this program.
```

No program can reach this text when the lists are right. The text exists so that a missing method gives a clear error and never a wrong result or a jump to a wrong address.

**The text covers only code.** Some slots are data that the run process reads, such as the lists of types and the blocks `forms`. A missing one has the address of the same function, so the run process reads machine code as data, and the run can end with a signal. The branch of the open
properties showed it on 2026-12-25 with a new kind of block. So a new kind of slot needs its rule in `find_slot_needs` or `read_open_call!`, and a program in the test.

### 4.4 What this plan does not do

- **It does not make the code of an open call smaller.** The call keeps its tests for types that nobody makes. They are a few bytes for each method.
- **It does not look at the calls of closures.** `f(x)` with an `f` of an open type stays as it is.
- **It does not change `giulia` itself.** The server is an executable too, but its program has few open calls.

## 5. The steps

### Step 1: a probe counts what the lists leave out (complete, 2026-12-25)

The probe changes nothing on `main`. A changed builder on a branch computes both lists, and writes for each program what it would leave out. The file stays as it is. The programs are the three of section 1, `give_zero`, the largest program of the comparison `executables`, and the
compiler as a program. The probe runs with the library of `main` and with the dictionaries.

It answers four questions:

1. How many bytes does the rule leave out of each program?
2. Which types are in the second list although the program never makes one, and which rule brought them?
3. Is a source of a value missing in section 4.2? The probe reads each place where the run process writes the number of a type in front of a value, also in the functions of the tasks.
4. How much time do the lists add to a build?

**The end of step 1:** the numbers are in this plan. If the rule leaves out less than half of the growth by the dictionaries, in the second or in the third program, the plan goes back to the owner before step 2.

**What the probe did.** The builder of the branch `smaller-executables-probe` writes two files for each build: the file of today, and a second file with only the slots of the two lists. So the probe does more than the text above asks:
A script ran both files and compared the output, the text of the error and the exit code. Its small programs are the tests of step 2 now. A place without a method has the address 0, so a source that is missing ends the run with a signal.

**Question 1: the bytes.** The size of the whole file. All columns come from the same day and the same run process:

| The program | Without a library | Library of `main`, today | With the dictionaries, today | With the dictionaries and the rule | The part of the growth that the rule leaves out |
|---|---|---|---|---|---|
| `give_zero` | 282,715 | 282,715 | 282,715 | 282,715 | no growth |
| the towers of Hanoi | 287,832 | 287,832 | 287,832 | 287,832 | no growth |
| a `print` of a value of an open type | 319,777 | 329,185 | 370,209 | 323,297 | 93 % |
| `push!`, `length` and `==` with open values | 293,985 | 302,305 | 411,617 | 297,505 | 97 % |
| the program of section 1 | 319,905 | 329,313 | 370,337 | 323,425 | 93 % |
| 50 random programs, the mean | 424,184 | 444,281 | 515,621 | 410,543 | 96 % |
| the compiler as a program | 2,944,801 | 2,967,457 | 3,012,577 | 2,945,249 | 99 % |

- The growth in the last column is against a file with the same rule and without a library. For the random programs, this file has 406,629 bytes.
- **The measure of the goal holds.** Each of the three files of section 1 is at most 3,520 bytes larger than without a library, and the limit is 4,096.
- The rule also leaves out methods of the language. So a random program with the dictionaries and the rule is 14 kB smaller in the mean than the file of today without a library.
- The 3,520 bytes that stay are the descriptions of the types of the library, such as `Dict`, `Set` and `Pair`. The code of an open call compares with their numbers, and P4 keeps this code.

**Question 2: types that the program never makes.** No rule brought a type of the dictionaries into a program that does not use it. The other types come from two rules:

- An open operation such as `push!(values[1], 2)` brings all numbers, `Char`, `Symbol` and `Bool`, because the run can make each of them there. They are types of the language, and they bring no method of the library.
- The functions that print a value name `Tuple`, `NamedTuple` and `ErrorException`, so each tuple counts as made in a program that prints an open value.

**Question 3: the sources.** The probe read each place where the run process makes a value. It found two sources that the table of section 4.2 did not have, and they are there now: the result of a method that an open call selects, and the result of a closure or of a function
that is a value. A third one, a type that only the run knows, comes with a later step of the language, and the table names it.

- 24 small programs make a value in one way only, or end the run with one exception. Two of them need the dictionaries. All of them give the same results with both files.
- 50 random programs, the programs of the table and the compiler give the same results in 921 of 921 runs, with no library, with the library of `main` and with the dictionaries.
- The first round of the random programs had a run that ended with signal 11. The cause was no missing source: the second file named the function for the text of each value and also the functions for single types, and these were not in the file. Rule 1 of section 4.1 now says when a file has which of them.

**Question 4: the time.** The time of a build whose code the store already has, in ms. The lists run in each build, also when the program did not change:

| The program | The build of today, library of `main` | The build of today, with the dictionaries | The lists alone, with the dictionaries |
|---|---|---|---|
| the programs of section 1 | 8 to 57 | 9 to 164 | 0 to 9 |
| 20 random programs, the mean | 144 | 249 | 27 |
| the compiler as a program | 532 | 890 | 80 |

- **The dictionaries make this build slower today,** because the file has more functions: 603 in place of 381 in the mean of the 20 random programs. The rule brings this number to 319.
- The first build of a random program needs 590 ms with the library of `main` and 768 ms with the dictionaries. A method that is left out needs no compile, so the rule also makes this time smaller. The probe did not measure how much, because it writes both files.
- With the library of `main`, the lists add 14 % to the mean of the random programs, and the smaller file takes a part of this time back. Step 2 has a limit of 110 %, so it measures the whole build. The next gain would be to keep the names that a code has as an answer of the store: the lists read
  the text of each code again in each build.

### Step 2: the builder leaves the methods out

- [x] The two lists, with a function of their own for each rule. They are in a file of their own, [ExecutableSlots.gl](../../server/ExecutableSlots.gl), because `Build.gl` writes the file, and which slots go into it is another question.
- [x] The check for errors still uses all methods that the calls can reach (P6).
- [x] The run process fills the empty places of the table (section 4.3).
- [x] A test for each source of section 4.2: [ExecutableSlotsTest.jl](../../test/ExecutableSlotsTest.jl) has 43 programs. Each one makes a value in one way only, and an open call then needs a method for it. A tuple with names and the values that end a run have tests of their own.
- [x] A test for the trap of section 4.2: a small method that an open call copies, and that makes a value of a type that nothing else makes.
- [x] A test that a file has no method of a type that the program does not make. It compares the counts of the functions with and without four methods for such a type.
- [x] The run process makes the box of a type that only the run knows, such as `fieldtype(typeof(value), name)` (f3c7450fa), and the code names only `Type`. So a code that names `Type` counts `DataType` and `UnionAll` as made. Without this rule, the program
  "the type of a field that only the run knows" of the test ends with the text of section 4.3.
- [x] The types of a list count as made, those of `subtypes(T)` and of `list_argument_types(f, place)`. A method `f(kind::Type{T}) where {T}` gets its `T` from such a list, and an element of `Vector{T}(undef, 1)` then has this type, but no code names it. Without this rule, four
  programs of the test end with the text of section 4.3. A fifth program shows that `new{typeof(a),typeof(b)}(a, b)` needs no rule of its own: its code names the block `forms`.
- [x] The slot `ended T` that an open `getindex` or `setindex!` names for the text of its index (`find_index_end`). The builder dropped it at first, so the error of a wrong index had only the name of the type: `invalid index: Level of type Level`. A test compares these texts, for an
  exact and an open list, and with and without an own `show`.
- [x] No open call loses a slot. A temporary check in the builder refused a build when the code of an open call names a slot that no rule takes, and that belongs to no method of the call and not to its tree. The programs of the test and 200 builds of random programs (seed 77000, with
  and without the library) pass it. The check found the slot `ended T`; the random runs before did not, because none of them ended with a wrong index.
- [x] The comparison `executables` with new seeds: each executable gives the results of the code of the tests, and no run gives the text of section 4.3. GitHub runs it as a part of the land, because one of its processes needs up to 7 GB. So the land stops when it finds a difference.

**What the build of this step decided:**

- **An array of a type that only the run knows.** The probe looked for the code of `[a, b]` in the text of each function. That text is no promise of the compiler, so a change of the compiler could break the rule with no error. Only the code of a method with type parameters for all
  types can make such an array, and the name of its slot says that it is such code. So this name decides (`has_run_types`). **Rejected:** each program counts as one that makes arrays of all types. 13 of 22 programs then had more functions, one of them 80 more and 43 kB.
- **The order of the rules.** The functions for the text of a value that ends the run come last (section 4.1, rule 1).
- **The file is no subset of the file of today.** A program whose only `throw` of an open value is in a method that the file does not have needs the functions for single types, and today it has one function for all types.

- **The types in braces count as made.** The first version read only the fields, the elements and the parts of a tuple. The session that looks for faults found the hole (its fault 99): with `Kind{Point}()`, a method `where {T}` makes a `Point` with no constructor. The rule goes
  through each type that stands in a made type, and it keeps the open types on the way in a list of their own (`outer`), because an abstract type is no made type but can have `Point` in its braces.
- **A method whose call always ends with an exception.** The compiler gives it the result `nothing`, which is no type. The first version took it as one, and the build then stopped with a fault of the server. The random programs found it (seed 72000, program 59): an open call, and one
  of its methods needs a keyword that the call does not give.
- **A step starts again when an answer is missing.** The questions about results and calls do not call each other: the first one without an answer goes into `program.needed`, and the function that asks must find it and start again. So each step keeps its finds apart until it has all
  answers. No program of the tests reaches this case, because the check for errors before it asks the same questions.

- **A method of `getindex`, `length` and the other functions that the language computes for an array** (fault 245, found on 2026-12-27 with the whole editor of ProjecturEd: a press of Ctrl+O ended the program with the text of section 4.3).
  - *The cause:* the builder kept such a method only when the program can make a value of one of its own types that the method takes. That is right for `length(items)` with an array, because the language computes it. It is wrong when the
    language computes nothing for the values: `value[]` of a number, `items[[1, 3]]`, `copy` of a number, `iterate` of a symbol. The program of the editor calls `width[]` with an `Int32`, and the method `getindex(::Number)` of the library was not in the file.
  - *The rule now:* the builder asks `has_language_meaning`, the function that also decides in the check of a program, for the types that the values can have (`needs_method`). When the language has no meaning for one of them, the file has the method. The files of the
    programs that worked before have the same functions.
  - *A second cause:* two of the small programs of this fault ended with the signal 11 and without the text. The table of the run process had only places up to the largest slot in the file. The code can name a slot that is left out and has a larger number, and its call
    then jumped to the address 0. The build now counts these slots too (`count_table_slots!`).
  - *The tests:* eleven programs `LANGUAGE_VALUES` and one for the size of the table, in [ExecutableSlotsTest.jl](../../test/ExecutableSlotsTest.jl).

**The numbers of 2026-12-25,** the builder of `main` (5d3e31b6d) and the new one (ca2ea2919), on the same machine one after the other. The results of all 554 runs of these programs are equal, and no file is larger. This builder did not have the text of a wrong index yet:

| With the library of `main` | Bytes of the file | Functions | The first build | A repeated build |
|---|---|---|---|---|
| a function that gives 0 | 290,907 in both | 1 | 20 → 12 ms | 6 → 7 ms |
| the `print` of section 5 | 333,601 → 324,833 | 124 → 87 | 295 → 210 ms | 43 → 35 ms |
| `push!`, `length` and `==` | 306,401 → 298,785 | 69 → 40 | 87 → 48 ms | 21 → 15 ms |
| the program of section 1 | 333,729 → 324,961 | 125 → 88 | 59 → 61 ms | 42 → 36 ms |
| 5 random programs, the mean | 426,619 → 406,484 | 330 → 290 | 504 → 524 ms | 125 → 90 ms |
| 40 random programs with the seed 74000, the mean | 428,407 → 403,819 | 324 → 274 | 533 → 441 ms | not measured |
| the compiler as a program | 2,986,401 → 2,964,193 | 2,876 → 2,836 | 14.4 → 14.1 s | 561 → 555 ms |

On the `main` before (4dcc9c27e), 120 random programs with the seeds 72000 and 73000 went from 440,938 to 403,366 bytes and from 355 to 286 functions in the mean, and their 1,428 runs are equal too.

**The numbers with the last repair** (b9be9e030, which keeps the text of a wrong index), against `main` 26a20f31f, on 2026-12-25: the `print` of section 5 has 341,793 → 331,745 bytes, and 40 random programs with the seed 74000 have 433,180 → 419,345 bytes and 324 → 292 functions in the
mean. The new files hold the library with the dictionaries. The 480 runs are equal. Four of the 40 files are larger, by at most 0.8 %. Each file with an open index has the function for the text of each value now, as on `main`.

The times have a noise of about 17 %: the compiler without a library has the same functions with both builders, and its times differ by this much.

**The end of step 2:** the tests and the comparison are green, a build needs at most 110 % of the time of today, and the start of an executable needs the same time as today. Then the dictionaries can land.

### Step 3: the guard and the documents

- [ ] The three files of section 1 become rows of the measures, so a later part of the library can not make them larger without a word of the owner.
- [ ] The answer of `giulia build` says how many methods it left out.
- [ ] The decision goes into [architecture-decisions.md](../../documentation/design/architecture-decisions.md), with the rejected ways of section 2.
- [ ] The roadmap and the plan of the dictionaries, [the-program-gets-its-memory-back.md](the-program-gets-its-memory-back.md), get the new numbers.

## 6. The risks

| Risk | What the plan does |
|---|---|
| The table of section 4.2 misses a source of a value. The run then ends with an error in a program that is right. A first reader found two such sources in the draft of this plan: the tuples and `[a, b]`. | Step 1 looks for sources in the code of the run process. The random programs of `executables` make values of many types. P3 keeps a method when the builder is not sure. |
| The simple rule keeps too much. For example, one `print` of an open value can bring a function that makes a type, which brings more methods. | Step 1 counts it before anything is built, and has a limit for the way back to the owner. |
| The build gets slower, because it walks the lists more than one time. | Each rule reads answers that the store has. A left-out method needs no compile, so the first build of a program can also get faster. Step 1 measures both. |

## 7. How Julia does it

`juliac --trim` of stock Julia makes a small file too. It removes each method that no call surely reaches, and it refuses a program with a call whose method it can not find at compile time. So it does not accept the program of section 1 as it stands. This plan accepts it,
because the code of an open call keeps its choice between all methods that a value can reach.
