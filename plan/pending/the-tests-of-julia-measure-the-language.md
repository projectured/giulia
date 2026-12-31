# The tests of Julia measure the language

> **Status (2026-12-24):** written after three answers of the owner, and approved by the owner on the same day, with the start of step 1. Section 2 says which decisions are the
> owner's. All others are proposals of the assistant, and the owner approved them with the plan. Step 1, the probe, is done, and its four answers stand in section 5.1.
> The owner started step 2 on 2026-12-25: "Yes, start step 2 of the Julia tests plan". It is done, and section 5.2 says what it built.
> The owner approved step 3 on 2026-12-30: build it on a branch, and ask again before its land and its push. The owner approved both on the same day. It is built, and section 5.3 says what it is. It is done when three nights gave a report.
> Step 4 is not started, and it needs a word of the owner.

## 1. The goal

The owner, 2026-12-24: "I'd like to use the stock Julia language tests in giulia. The ones which are independent of the implementation and are only for the language itself. The
goal is to see how compatible giulia to Julia is."

**The problem.** [GR-JULIA-PROGRAMS](../../documentation/requirement/accepted-requirements.md#gr-julia-programs) says that a program for stock Julia must run in Giulia with few
changes. No number says how far Giulia is. The random comparisons write only programs that Giulia accepts, so they find a wrong result and never a missing form. The report
of the converter counts what the editor needs, and it counts a text that the converter changed.

This plan answers one question: **which share of the tests of Julia passes in Giulia with the text that Julia has, and what stops the others?**

The plan adds no feature to the language. A plan of the language takes a reason from the report when the owner wants it.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The tests are those of stock Julia. Only the ones for the language count, and only those that do not depend on the implementation of Julia. | the owner, 2026-12-24 |
| 2 | There are two numbers, and nobody adds them: the language comes first, and the functions of `Base` are a later step. | the owner, 2026-12-24: "Yes two numbers" |
| 3 | Giulia gets the text of Julia as it is, and not the text that the converter writes. | the owner, 2026-12-24: "the text as it is" |
| 4 | The top level of a program of Giulia keeps only definitions. The checks that need code there stay in the number as refused, and the tool does not wrap this code into a function. | the owner, 2026-12-25: "Ok, agreed", after a proposal of the assistant |

The other decisions are proposals of the assistant. The owner approved them on 2026-12-24.

| | Proposal | Rejected |
|---|---|---|
| P1 | The unit is one check, such as one `@test`. Each check gets a test function of its own, with the statements that stand before it in its own scopes (section 4.2). | A test set as the unit. One missing form then refuses 50 checks, and the number says how Julia groups its tests. |
| P2 | Stock Julia runs each made function first. When the check does not pass there, the function also gets the checks before it, as plain values. When it still does not pass, the check is out, and the report counts it. | Trust in the cut. A check such as `@test pop!(items) == 3` changes what the next check sees. |
| P3 | Each check has a program of its own in the store: the library, the definitions of the file that the check needs, and its function. | One program for each file. The files define one name again and again, and Giulia stores nothing of a text when its reader refuses one definition. |
| P4 | A list of names finds the checks that depend on the implementation, and a second list names single checks. Each entry has its reason, and the report counts what each reason takes out (section 4.1). | A choice of files by hand. `core.jl` has both kinds of checks, sometimes in one test set. |
| P5 | The tool changes only the marks of a test, by the table of section 4.2. All other text goes to Giulia byte for byte. | Small helps, such as another form for `let`. They hide what the number must show (decision 3). |
| P6 | A check has one of three results: it passes, it is refused, or it differs (section 4.3). | Only passed and not passed. A refused text is a missing feature, and a different result is a fault. |
| P7 | A form that Giulia does not have on purpose counts as refused, for example code at the top level. | Such checks stay out. The number then looks better than it is for a program of Julia. |
| P8 | The tests come from the folder `share/julia/test` of the Julia that runs the tool. The repository holds no copy. The report names the version. | A copy in git: 130,000 lines, with a licence notice, that somebody must bring up to date. |
| P9 | The tool is a kind of the comparison with stock Julia in the new folder `comparison/`, and it uses only the commands of `giulia`. | A part of the converter in the repository of the editor. It changes the text, and Giulia must not depend on the editor. |
| P10 | The report and its record are files of a run and not files in git. A run compares with the record of the run before it. | A record in git. Each land that adds a form changes it, so two branches always have a conflict. |
| P11 | The nightly run of GitHub makes the report. It is red only for a new difference, or when a check that passed is refused now. It stops no land. | A guard before each land. The language grows each day, and the budget of the tests has no room. |

## 3. What exists

**The tests of Julia 1.14.0-beta2,** counted on 2026-12-24 with its parser. The count ran no test. A check is a written `@test`, `@test_throws` or another mark of this kind, and a check
in a loop counts one time.

| Group | Files | Checks | Count | Can not be cut | Ask the compiler | Implementation | Refused by Julia | Broken in Julia | No check |
|---|---|---|---|---|---|---|---|---|---|
| the language, measured by step 1 | 27 | 8,430 | 4,892 | 221 | 805 | 2,188 | 241 | 77 | 6 |
| the functions of `Base`, an estimate | 51 | 21,141 | 20,273 | not known | 210 | 619 | in the other columns | 39 | not known |

The row of `Base` comes from a list of about 60 names, such as `ccall`, `code_typed` and `Core`. The same list gave 5,620 checks for the language, so the real count of `Base` is probably lower too.

The files of the language, with the checks that count and the checks that can not be cut:

| File | Counts | Not cut | Of | File | Counts | Not cut | Of | File | Counts | Not cut | Of |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `core.jl` | 1,286 | 81 | 2,110 | `functional.jl` | 105 | 0 | 113 | `scopedvalues.jl` | 41 | 9 | 56 |
| `subtype.jl` | 613 | 3 | 1,030 | `typegroup.jl` | 105 | 1 | 190 | `staged.jl` | 41 | 9 | 98 |
| `syntax.jl` | 518 | 48 | 1,488 | `some.jl` | 87 | 0 | 87 | `triplequote.jl` | 29 | 0 | 29 |
| `tuple.jl` | 435 | 1 | 494 | `enums.jl` | 84 | 14 | 105 | `specificity.jl` | 14 | 0 | 139 |
| `missing.jl` | 367 | 2 | 381 | `ambiguous.jl` | 72 | 4 | 334 | `simdloop.jl` | 14 | 0 | 23 |
| `atomics.jl` | 312 | 27 | 722 | `exceptions.jl` | 64 | 0 | 69 | `euler.jl` | 12 | 0 | 12 |
| `namedtuple.jl` | 220 | 1 | 270 | `copy.jl` | 60 | 0 | 81 | `deprecation_exec.jl` | 11 | 16 | 132 |
| `operators.jl` | 161 | 2 | 184 | `goto.jl` | 42 | 0 | 62 | `vecelement.jl` | 9 | 2 | 11 |
| `keywordargs.jl` | 149 | 0 | 157 | `error.jl` | 41 | 1 | 47 | `interpreter.jl` | 0 | 0 | 6 |

The 51 files of `Base` are:

- **numbers:** `numbers`, `int`, `intfuncs`, `math`, `floatfuncs`, `float16`, `checked`, `rounding`, `ranges`, `parse`, `hashing`, `floatapprox`, `mod2pi`, `combinatorics`, `complex`, `rational`, `ryu`,
  `fastmath`, `gmp`, `mpfr`;
- **texts:** `char`, `regex`, `unicode/utf8`, and `basic`, `util`, `search`, `io`, `types`, `stringview` and `annotated` in the folder `strings`;
- **collections and the rest:** `arrayops`, `abstractarray`, `dict`, `sets`, `iterators`, `sorting`, `reduce`, `reducedim`, `broadcast`, `bitset`, `bitarray`, `subarray`, `offsetarray`, `reinterpretarray`,
  `channels`, `iobuffer`, `cartesian`, `version`, `generic_map_tests`, `asyncmap`, `ordering`.

**The files that are out** test the implementation, such as `precompile.jl`, `gc.jl`, `intrinsics.jl`, `reflection.jl` and `loading.jl`, or the system, such as `file.jl` and `spawn.jl`. `worlds.jl` and
`rebinding.jl` are out too: they define a function again in a process that runs, with `@eval`. Giulia does this with an edit of the program.

**An older count.** On the first days of Giulia, its reader accepted 299 of the 8,783 functions and structs in the test folders of Julia
([the plan of the smallest language](../done/the-smallest-language-runs-the-whole-cycle.md)). It says to count again when the language has short functions, type parameters and arrays. The
language has them now.

**What the tool can use:**

- `giulia set` names each error of a text with its definition, and it runs the tests of the program in the same answer.
- A test runs in a process of its own, with a limit of 1 s and of 4 GB ([the run of a test](../../documentation/package/runtime/runtime.md#the-run-of-a-test)). So a check that crashes stops no other one.
- The store compiles a definition one time, also when many programs have it.
- The branch `comparison-folder` has the frame of `comparison/`. It is not on `main` yet. It belongs to part 6 of step 4 of [the system without Julia](the-system-needs-no-julia.md).
- The [converter of the editor](https://github.com/projectured/projectured-julia/blob/main/documentation/guide/converter-guide.md) compares the outcomes of tests in both languages each night. Its day report is
  the model for the report here.

## 4. The design

### 4.1 Which checks count

The tool puts each check of a file into one of these classes. Only the first one is in the number, and the report shows the count of each other one with its reasons.

| Class | What it holds | Example |
|---|---|---|
| counts | all that is in no other class | `@test (1, 2) == (1, 2)` |
| implementation | The check, a statement before it or a definition that it needs names a part of the implementation. | `@test code_typed(f, (Int,))[1][2] == Int` |
| asks the compiler | The check gives a text or a tree to the compiler while it runs, with `eval`, `@eval`, `Meta.parse` or `include_string`. Or it stands in a quote or in a macro, so only the compiler can make it run. | `@test Meta.parse("1 + 1") == :(1 + 1)` |
| no check | It marks a place that the run must not reach. | `@test false` in a `try`, before its `catch` |
| refused by Julia | A text that Julia itself must refuse: `@test_parseerror` and `@test_loweringerror`, 241 checks | `@test_parseerror "a b"` |
| broken in Julia | `@test_broken` and `@test_skip` | |
| can not be cut | Stock Julia does not pass the made function (P2). | |

- **Julia itself says what belongs to the implementation.** `Base.ispublic` is `false` for a name such as `Base.uniontypes`, so no list must name it. A list by hand names only what this rule can not find: functions
  such as `ccall` and `code_typed`, and the fields of a type, such as `.body` and `.types`.
- **The texts that Julia refuses** get a row of their own: how many of them Giulia refuses too. They are not in the share, because a language that refuses each text gets all of them right.
- **A message is no part of the language.** A check that compares the text of an error or of a print of a type goes into the class "implementation" by the second list, with this reason.

### 4.2 The text of a check

The tool finds the place of each check in the file with the parser of Julia, and copies the bytes. It changes only this:

| In the file | In the function of the check |
|---|---|
| `@test value` | `return (value)`, or `if !(value) return false end` in three lines when the check stands inside a loop or a `let` |
| `@test_throws Type value` | a `try` with the value, and a `catch` that asks for the type. For `@test_throws BoundsError(a, 3) value` it also asks only for the type. |
| `@test a ≈ b atol = 1` | `≈(a, b; atol = 1)` |
| a check inside a function or a closure | `if !(value) error("this check failed") end`, because a `return` does not reach the test. The function gets its first later call too. |
| `@testset "title" begin … end` | the statements of its body. The function gives the scope that the test set has in Julia. |
| `@testset for name in values` | `for name in values` |
| `@inferred value` | `value`, because what the compiler finds about a type is no part of the language |
| another check in the same scopes | nothing, or the plain value by P2 |

A struct, a function and a `const` at the top level of the file stay definitions of the program. A type in a test set goes to the top level too, because a function can not hold it. Another statement at the top level goes into the function. So a variable of the file becomes a variable of the function, and P2
finds the check for which this is wrong.

**The function gets only what the check needs.** The tool takes a statement before the check when it gives a value to a name that the check needs, or when it can change such a value. Without this rule, Giulia refuses a check for a statement that has
nothing to do with it. When stock Julia does not pass this short function, the tool takes more, in four levels: all statements before the check in its own scopes; the checks there, as plain values; the statements at the
top level that name something needed; and the checks among them. In step 1, 4,628 of the 4,892 checks need only the first level.

**A second run shows that the check runs.** The tool also makes each function with the opposite of its check, and stock Julia must fail it. A check in a function that nobody calls passes both times, so it is out.

**Stock Julia runs a check without compilation.** Each check runs one time, so the compilation costs more than the run. The module of a check has the option `compile=min`. It is also necessary: Julia 1.14.0-beta2.37 does not end when it compiles
`invoke(getfield, Tuple{Any, Symbol}, (a = 42,), :a)` in a function.

**A call such as `GC.gc(false)` goes away** from each statement that the tool takes. It changes no value. Before this rule, 218 checks were out for this reason.

For example, [`syntax.jl`](https://github.com/JuliaLang/julia/blob/v1.14.0-beta2/test/syntax.jl) has this check in a test set:

```julia
@test let
    x = 1.0
    x
end === 1.0
```

Giulia gets this text, and the document of the language does not name `let` today:

```julia
function test_syntax_31()
    return (let
        x = 1.0
        x
    end === 1.0)
end
```

### 4.3 The result of a check

| Result | When | What it says |
|---|---|---|
| passes | The test gives `true`. | Giulia has all that the check needs. |
| refused | The reader or the checker of Giulia gives an error for the function or for a definition that it needs. | A feature is missing. |
| differs | The test gives `false`, stops, crashes, or needs more than its time. | A fault of Giulia, or a documented exception. |

**The number** is the count of the checks that pass, divided by the count of all checks that count. The report has it for the language and for `Base`, and for each file.

**A refused check has a reason,** which is the first message of Giulia without the names of the program. The tool puts each reason into a kind: a form, a type, a function of `Base`, or an exception. So the number of the language says how many
checks wait only at a function of the library. Two limits belong to it, and the report repeats them:

- The reader stops before the checker, so a check can have more reasons than the report shows. The count of a reason says how many checks wait there now. It does not say how many pass when Giulia gets the feature.
- Giulia finds some faults at the edit that Julia finds in the run. For `@test_throws MethodError f(1)`, a refused text can be the better answer. These checks are refused with a reason of their own.

**Each difference needs a cause.** A list in `comparison/` names each known one, with a link to the exception in [the document of the language](../../documentation/package/compiler/language.md#limits-of-today) or to the open fault. A difference without
an entry makes the run red.

### 4.4 The report

1. The two numbers, with the version of Julia, the commit of Giulia, and the change since the run before.
2. The faults of the server, and then the differences without a known cause. They come first, because they are faults.
3. A row for each file: the checks that count, pass, are refused, differ and stop the server.
4. The reasons for a refused text, with the largest count first, one example each, and the plan that brings the feature.
5. The checks that are not in the number, by class and reason.

The record has a row for each check. Its key is the file and the hash of the text of its function, so a line that moves in Julia changes no key.

## 5. The steps

The count of the steps is fixed. Each step ends with its measures in this file, the documents up to date, and one land with the word of the owner.

- [x] **Step 1: the probe,** whose functions are now in the folder [julia-tests](../../comparison/julia-tests/cut-tests.jl) of the tool, with `keywordargs.jl`, `some.jl` and `tuple.jl`. They have 738 checks, and 671 of them count.
  It answers four questions:
  1. How many checks can be cut out, so that stock Julia passes them alone?
  2. How much time does a check need, with 4 cores?
  3. Is the choice right? The assistant reads 50 checks that count and 50 that do not, and the plan lists each wrong one.
  4. Do the messages of Giulia group into few reasons?

  *Done when* the four answers stand in this file. *The work goes back to the owner* when more than 10 % of the checks can not be cut, or when both numbers together need more than 45 minutes on a runner of GitHub, which is the
  limit of a comparison there.
- [x] **Step 2: the number of the language,** done on 2026-12-25 ([what it built](#52-what-step-2-built)), for the 27 files: the tool, the two lists, the report and the record.
  *Done when* two runs give the same report, each check in the number passes in stock Julia, each difference has a cause, and a small test file with known answers gives them. One check of this file must differ, so that the test shows that the tool finds
  a fault.
  *Needs* step 1, and `comparison/` on `main`.
- [ ] **Step 3: the run of each night,** with the comparison to the run before and the issue for a red run. The testing guide says how to read the report, and GR-JULIA-PROGRAMS names the report as its measure.
  *Done when* three nights gave a report, and a planted difference made a run red.
- [ ] **Step 4: the number of `Base`,** for the 51 files, with the same tool.
  *Done when* the conditions of step 2 hold for these files.

### 5.1 The answers of step 1

Measured on 2026-12-24 with Giulia e78a9d29 and Julia 1.14.0-beta2.37, on the machine of the owner, with 2 cores. Other jobs used the machine at the same time. The coordinator allowed 2 cores and not the 4 of the question.

**1. The checks can be cut out.** In the three files, 1 of 672 checks can not be cut, and in all 27 files 221 of 5,113, which is 4.3 %. The limit is 10 %. The first version of the tool failed for 17 % of a sample of the 27 files, so the three files alone
were a bad measure. Frequent causes for the 221 checks:

- A function writes a variable of the file, or the check reads the variable through its module.
- The file needs a helper file of the tests, such as `OffsetArrays`.
- The check asks for something that only the top level can have, such as a `const` that is written later.

**2. A check needs about 17 ms in Giulia,** when two commands run at the same time.

| What | Checks | Time |
|---|---|---|
| the first start of the server, and the library | | 28 s |
| the three files in Giulia | 671 | 10.7 s |
| a sample of the 27 files in Giulia, each seventh check | 710 | 12.0 s |
| all 27 files in stock Julia, each check with its opposite, two processes | 8,430 | 53 s |

So the number of the language needs about 3 minutes here, and both numbers about 11 minutes. This is a calculation from the time of one check, and not a run. A check that passes needs about two times as long as a refused one, so the time grows when Giulia accepts more. When
all checks pass and a runner of GitHub is two times slower, the calculation gives about 36 minutes. The limit is 45.

**3. The choice is right for most checks.** The assistant read 50 random checks that count and 50 that do not, from all 27 files:

- 2 of the 50 that count are wrong: `core.jl:63` writes the field `name` of the type `Int`, and `functional.jl:107` reads the field `iter` of a generator. The tool can not know the type of the value. They belong into the list of single checks of step 2.
- 4 of the 50 that do not count were wrong, from two faults of the tool: it took the type variables of a `where` for variables of the file, and it did not remove the calls of `GC`. Both are corrected, and 82 more checks count now.

Before that, the assistant read 50 checks of the three files that count, and all 72 that do not. One was wrong: `tuple.jl:123` reads `Tuple.name.n_uninitialized`. A rule for the fields of a type takes such checks out now.

**4. The messages group, with many rare reasons behind the frequent ones.** The table counts the reasons of the refused checks. A check can have more than one, and the reader stops before the checker, so a check can have more reasons than the answer shows.

| | The three files | The sample of the 27 files |
|---|---|---|
| refused checks | 664 of 671 | 694 of 710 |
| checks that pass | 7 | 15 |
| checks that differ | 0 | 1 |
| different reasons | 109 | 176 |
| the share of the 10 most frequent reasons | 45 % | 51 % |
| the share of the 30 most frequent reasons | 75 % | 76 % |
| checks with no reason but these 30 | 470 | 433 |

The most frequent reasons in the sample of the 27 files:

| Checks that have it | Checks with no other reason | Reason |
|---|---|---|
| 131 | 85 | the form `let` |
| 102 | 32 | a function without `function`, `return` and `end`, such as `f(x) = x` |
| 99 | 17 | the top level holds only definitions |
| 66 | 2 | a line in a struct that is not `name` or `name::Type` |
| 59 | 13 | a macro of `Base` |
| 46 | 10 | a type with a `where` of its own |

**Which of these forms has a plan,** by a search in the plans and the documents on 2026-12-24:

| Form | State | Where |
|---|---|---|
| `let` | in a plan | [The simple forms](a-program-keeps-the-simple-forms-of-julia.md), step 3, approved on 2026-12-24 |
| a short function `f(x) = x` | in a plan, and a rule against it | [The simple forms](a-program-keeps-the-simple-forms-of-julia.md), step 1. [The guide of the agent](../../documentation/guide/agent-guide.md) says to write `function` … `end` with `return`. The owner decided on 2026-12-24 that this rule goes away. |
| code at the top level | a decision against it | The owner, 2026-12-16, in [the smallest language](../done/the-smallest-language-runs-the-whole-cycle.md): the top level holds only definitions. |
| a default value of a field | in a plan | Section 10 of [the macros](the-macros-are-a-program-of-their-own.md) names it. |
| an `@atomic` field | in a plan | Step 5 of [the tasks](a-program-has-tasks-files-and-processes.md) |
| a `const` field | in a plan | [The simple forms](a-program-keeps-the-simple-forms-of-julia.md), step 4 |
| a macro of a program | in a plan | [The macros](the-macros-are-a-program-of-their-own.md), of which step 1 is done. The others come after the JSON editor. |
| a macro of `Base` | in a plan only in part | `@lock` and `@sync` come with the macros. `@inline`, `@inbounds` and `@simd` are in step 1 of the simple forms, as marks that change nothing. No plan names `@isdefined`. |
| a type with its own `where` | no plan | The message of the parser names the `where` of the method as the other form. `Vector{<:Point}` is in the language, and it is another type. |

The owner asked for the plan of the simple forms on 2026-12-24, after a first version of this table.

**The one check that differs** is `namedtuple.jl:272`: Julia throws a `FieldError` for a name that no part of the tuple has, and Giulia ends the run. It is a documented exception
([the document of the language](../../documentation/package/compiler/language.md#tuples-with-names) says that no `catch` takes it).

**The share of the checks that pass is small today:** 1 % in the three files, and 2 % in the sample. A run of all 4,892 checks gave 89 with Giulia e78a9d29, which is 1.8 %, in 81 s, and 104 with 446afa66, the branches of the
next land. A check needs each form around it, so one missing form refuses the whole check. The number says little about a program that somebody writes for Giulia.

**The place of this work.** It serves no step to the JSON editor, so it comes behind that work: one job at a time, and the session "Giulia coordinator" says when.

### 5.2 What step 2 built

The tool is the kind `julia-tests` of the comparison with stock Julia:

```bash
julia --project=comparison comparison/compare.jl julia-tests                   # all 27 files
julia --project=comparison comparison/compare.jl julia-tests --only core:3153  # one check, with its program and the answer of Giulia
```

| File | What it does |
|---|---|
| [JuliaTestsComparison.jl](../../comparison/JuliaTestsComparison.jl) | starts the workers, gives each program to Giulia, checks the file with known answers, and writes the report and the record |
| [cut-tests.jl](../../comparison/julia-tests/cut-tests.jl) | a worker of stock Julia for one test file: it cuts each check, runs it and its opposite, and writes a row for it |
| [TestFile.jl](../../comparison/julia-tests/TestFile.jl), [TestCut.jl](../../comparison/julia-tests/TestCut.jl), [TestChoice.jl](../../comparison/julia-tests/TestChoice.jl) | the names in a test file, the cut of section 4.2, and the class of a check of section 4.1 |
| [TestLists.jl](../../comparison/julia-tests/TestLists.jl) | all that a person wrote: the files, the names and the single checks that depend on the implementation, the known differences, and the plan behind each reason |
| [TestReason.jl](../../comparison/julia-tests/TestReason.jl), [TestReport.jl](../../comparison/julia-tests/TestReport.jl), [TestRow.jl](../../comparison/julia-tests/TestRow.jl) | the reasons in the messages of Giulia, the report, and the record |
| [KnownTests.jl](../../comparison/julia-tests/KnownTests.jl) | 13 checks with known answers. Each run asks them first. One of them, the `show` of an own number below `Signed`, must differ. |

**What the work decided:**

- **The class comes from the program that Giulia gets.** Step 1 chose it from the shortest cut. A longer cut takes more statements, and these can need the implementation, such as `ccall`. So the tool chooses again for the final cut.
- **The list of single checks has 15 entries,** such as the field `iter` of a generator, the text of `showerror`, and the print of a type. Three rules are new: the last part of a name counts, so `Base.methods` is out as `methods` is; the
  fields `.super`, `.flags`, `.cache` and `.mem` are fields of a type; and `unsafe_convert` is a part of the memory.
- **The first level of the cut takes less.** It has only the first definition of a type that the file defines again: `atomics.jl` does this to test it, and 175 later checks got definitions that they do not need. And a method of
  an imported function, such as `+` behind `import Base: +`, counts only when the check needs a type of its arguments: 86 checks of `core.jl` had the method for a type `A6142`, and 8 have it now. The second level takes all of these.
- **Each test file has a process of its own in stock Julia,** because a test file can change the process that runs it.
- **The server runs without the settings that test the memory.** All other kinds use them, and with them the server needs far more time for each check. So `julia-tests` runs alone, and only by its name.
- **A check that differs gets a second try alone,** because it can pass its time limit on a busy machine.
- **A check that takes random numbers also gets the statements that choose them,** such as `Libc.srand(12345)` before `error.jl:15`. Such a statement names nothing that the check needs, and without it stock Julia
  passes this check in 92 % of the runs only. The tool chooses the random numbers before each run itself, and asks after the run for the next one: when it is not the first one of its choice, the check took some.
- **The report has no time of the run,** so two runs of one commit give the same text. The output of the command has the time of each step.
- **A reason names its plan.** The table `PLANS` finds the plan and its step from the kind and the name of a reason. A test says when a plan has no file. A reason without a plan has an empty place in the report.
- **A program can have more tests than the one of the check,** because Giulia sees a function `test_old()` of the file as a test too. When such a function gives no `Bool`, Giulia refuses the program. These 35 checks stay refused, because
  the text stays as it is (decision 3).
- **The probe of step 1 is deleted.** [simple-forms-of-julia.jl](../../probe/simple-forms-of-julia.jl) used its functions, and it reads the record of the tool now.

**The number of 2026-12-25: 107 of 4,809 checks pass, which is 2.2 %,** with Giulia a624d0979 and the changes of this step, and with Julia 1.14.0-beta2.37. 4,700 checks are refused and 2 differ. Giulia refuses all 222 texts that Julia refuses
and that the tool can take out of the files.

| Class | Step 1 | Step 2 |
|---|---|---|
| counts | 4,892 | 4,809 |
| implementation | 2,188 | 2,268 |
| asks the compiler | 805 | 809 |
| refused by Julia | 241 | 241 |
| can not be cut | 221 | 220 |
| broken in Julia | 77 | 77 |
| no check | 6 | 6 |

**The two differences are wanted.** `core.jl:6029`: a struct below `Integer` [has the print of a struct](../../documentation/package/compiler/language.md#the-print-of-a-value), and the print of stock Julia stops for it. `namedtuple.jl:272` is the one of
step 1.

**The most frequent reasons.** The report has 60 of them, and it names the plan for each one that has a plan:

| Checks that have it | Checks with no other reason | Reason | Plan |
|---|---|---|---|
| 843 | 576 | `let` | simple forms, step 3 |
| 812 | 305 | a short function `f(x) = x` | simple forms, step 1 |
| 281 | 169 | a type with its own `where` | none |
| 280 | 18 | a last value without `return` | not planned: a method gives a value only with `return` ([decision 242](../../documentation/design/architecture-decisions.md#242-one-expression-gives-its-value-and-a-block-of-lines-gives-a-value-only-with-return)) |
| 248 | 49 | an operator as a value in parentheses, such as `(<:)` | none |
| 237 | 137 | `missing` | the library, when the editor needs it |
| 213 | 0 | an `@atomic` field | the tasks, step 5 |
| 168 | 0 | a definition of a macro | the macros, step 2 |
| 109 | 42 | a module, or a name from one | none |
| 90 | 0 | `typegroup` | none |
| 75 | 51 | `@enum` | none |
| 74 | 15 | code that runs at the top level | a decision against it |

**Code that runs at the top level stops few checks.** Giulia has one message for each text at the top level that is no definition of today, and the report splits it by its code. Only 74 checks have a variable, a `let` or
another block there. The tool puts the statements of a check into its function, so only a variable that a definition reads stays outside. A tool could write such a definition as a function inside
of the check. The owner decided against it (decision 4): it helps at most 15 checks, and most of them test what `global` does.

**Two runs of one commit gave the same report and the same record,** byte for byte. A full run needed 6 min 43 s to 8 min 30 s with 2 cores, while other jobs used the machine, and 2.6 GB. The start of the server and the library need
2 minutes of it, stock Julia 3 to 4, and Giulia 2.

### 5.3 What step 3 built

The workflow of the night, [night.yml](../../.github/workflows/night.yml), has one more job, `julia-tests`. The section
[The tests of Julia in each night](../../documentation/guide/testing-guide.md#the-tests-of-julia-in-each-night) says how to read its report.

| File | What it does |
|---|---|
| [TestRecord.jl](../../comparison/julia-tests/TestRecord.jl) | what a night keeps in `night.tsv` for the next one, and the comparison of two nights |
| [find-julia-tests.sh](../../.github/find-julia-tests.sh) | gets the record of the last night run on `main` that has one |
| [LandTest.jl](../../test/LandTest.jl) | tests the choice of the jobs, the search for the record, and two small nights with a planted difference |

**What the work decided:**

- **The job stands beside the comparisons and not in their list,** because it has no seed and no rounds. A run by hand starts it with the kind `julia-tests` only.
- **Four things make it red:** a check that stops the server with a fault; a check with another result than in Julia and without a known cause; a check that passed in the night before and is refused now; and a check that passed there and has no row now, with the same version of
  Julia.
- **A lost check makes one night red, and not each one after it.** The report keeps it in a list with the first night without a pass, until it passes again. A night that is red for the same cause each day hides a new cause.
- **A check keeps its identity when its place in the file changes.** The comparison finds it by its file and its program, and then by its file and its text.
- **An entry of the two lists that no check needs any more is only printed in a night.** It makes a run by hand red, as before.
- **The record is an artifact of GitHub,** kept for 30 days. Only a night run of all jobs on `main` that did all its checks keeps one. So a branch or a run by hand can not change what the next night compares with.
- **Without a record, the report has no comparison, and the job is green.** This is so in the first night, and after 30 days without one.
- **The run ends itself after 60 minutes,** says how many checks it did not ask, and writes no report and no record. The step has 70 minutes and the job 80, so a run that hangs still gives its issue. A check that passes needs
  more time than a refused one, and more checks pass now than in step 2: on 2026-12-30, the 236 checks of `some.jl` and `keywordargs.jl` needed 130 s with 2 cores on a busy machine, and 94 of them pass.

### 5.4 The first night with a report

**The number of the night of 2026-12-31: 699 of 4,867 checks pass, which is 14.4 %,** with Giulia ff4b2870d. On 2026-12-25 it was 2.2 %. 4,138 checks have no answer of Giulia, 1 has a known difference, and 29 differ without a known cause. Two of the 4,138 stop the server with a
fault, `core.jl:8282` and `namedtuple.jl:12`. The report of that night counted them as refused, and it has a row for each such check now.

Three of these 31 faults and differences are gone on the branch `new-code-land` dfdcd8fc3, so its land closes them: `core.jl:1226`, `namedtuple.jl:12` (fault 443) and `some.jl:85` (fault 444). The other 28 stay there. The causes come from the
source of that branch, by reading.

| Fault | Checks | The smallest program | Giulia | Julia | Cause |
|---|---|---|---|---|---|
| 435 | `core` 1902 | `eltype(C_NULL)` | `Any` | `Nothing` | `library/library/type.gl` has no method of `eltype` for `Ptr{T}`, so the one for each type answers. |
| 436 | `core` 6604, 6605 | `isdefined(Int, 5)` | `true` | `false` | Giulia knows how many fields a `DataType` has in Julia, and not which of them have a value. The field 5, `instance`, has none for `Int`. `write_defined_number!` and `take_field_at` answer from the count. |
| 437 | `core` 7207 | `A = [1, 2]; popfirst!(A); resize!(A, typemax(Int))` | an exception of another type | an `OverflowError` | `resize!` in `library/library/array.gl` tests only for a count below 0. Without `popfirst!`, Julia throws an `ArgumentError`. |
| 438 | `core` 9391, 9392, 9394 | `Union{Tuple{},Tuple{Any,Vararg}}` | a union of two types | `Tuple` | `make_union_type` keeps each member. Julia joins tuple types that differ only in their count, when one of them has a `Vararg`. |
| 439 | `operators` 195, 196, 223, 224, 226 | `repr(uppercase ∘ first)`, `repr(!isnan)` | the print of a struct | `"uppercase ∘ first"`, `"!isnan"` | `ComposedFunction` and `OppositeFunction` have no `show` in `library/library/function.gl`. |
| 440 | `core` 2838, 2839; `tuple` 28, 35, 36, 37, 41 | `convert(Tuple{Int,Vararg{Int}}, (1.0, 2, 0x3))` | the run stops | `(1, 2, 3)` | `convert_value` in `runtime/OpenOperation.h` has no change into a tuple type with a `Vararg`, and the checker reads `Vararg` there as the name of a type. |
| 441 | `core` 8683 to 8686, 8689, 8690 | a `struct Holds{T}` with a field `a::Pair{Symbol,T}` and `new{T}()` | the run stops | a value without `a` | `check_empty_fields!`: a struct that can not change needs a value in each field with an address, because the address 0 there also says that an element of an array has no value. |
| 442 | `core` 8282 | `struct A{N} children::NTuple{N,A{N}} end` with `fieldtype(A{2}, 1)` | the stack of the server is full | `Tuple{A{2},A{2}}` | `holds_itself` does not see that `A{2}` holds itself, so the layout has no end. |
| none | `core` 2162 | `Free(value::T, args...) where {T} = Free{T}(value, args...)`, called with a value of an open type | the run stops | a `Free{Int}` | The type parameter of a method with `args...` in a call that the run selects. The message names its plan: step 4 of [a call selects its method when the program runs](a-call-selects-its-method-when-the-program-runs.md). |

**`functional.jl:173` is no wrong answer.** It assigns to the variable of the outer loop in a list with two loops, `[(t = (i, j); i = nothing; t) for i in 1:3 for j in 1:i]`. Giulia gave another list there without a word. The owner decided to refuse the form
(decision 350), and the branch `joined-language-3` does it. The check then counts as refused.

## 6. Risks

- **A test in Giulia hides a fault of Giulia.** When the code for `==` is wrong, a check can pass for the wrong reason. The random comparisons look from outside, and they stay.
- **A large file weighs more than an important feature.** `core.jl` has a quarter of the checks of the language, and `atomics.jl` tests one feature with 406. So the rows of the files belong to the number.
- **The number can become a goal.** A feature that only a strange test needs is no reason for work. The programs that people want to run stay the reason.
- **A new version of Julia changes the tests.** The report names the version, and a run with a new version compares with no older run.
- **The end of `comparison/`.** The plan of the system without Julia removes this folder when the editor runs in Giulia. The owner then decides whether this measure stays.
