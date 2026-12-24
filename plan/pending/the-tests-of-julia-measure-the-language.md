# The tests of Julia measure the language

> **Status (2026-12-24):** written after three answers of the owner, and approved by the owner on the same day, with the start of step 1. Section 2 says which decisions are the
> owner's. All others are proposals of the assistant, and the owner approved them with the plan. Step 1, the probe, is in work.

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

The other decisions are proposals of the assistant. The owner approved them on 2026-12-24.

| | Proposal | Rejected |
|---|---|---|
| P1 | The unit is one check, such as one `@test`. Each check gets a test function of its own, with the statements that stand before it in its own scopes (section 4.2). | A test set as the unit. One missing form then refuses 50 checks, and the number says how Julia groups its tests. |
| P2 | Stock Julia runs each made function first. When the check does not pass there, the function also gets the checks before it, as plain values. When it still does not pass, the check is out, and the report counts it. | Trust in the cut. A check such as `@test pop!(items) == 3` changes what the next check sees. |
| P3 | Each check has a program of its own in the store: the library, the definitions of the file that the check needs, and its function. | One program for each file. The files define one name again and again, and Giulia stores nothing of a text when its reader refuses one definition. |
| P4 | A list of names finds the checks that depend on the implementation, and a second list names single checks. Each entry has its reason, and the report counts what each reason takes out (section 4.1). | A choice of files by hand. `core.jl` has both kinds of checks, sometimes in one test set. |
| P5 | The tool changes only the marks of a test, by the table of section 4.2. All other text goes to Giulia byte for byte. | Small helps, such as another form for `let`. They hide what the number must show (decision 3). |
| P6 | A check has one of three results: it passes, it is refused, or it differs (section 4.3). | Only passed and not passed. A refused text is a missing feature, and a different result is a fault. |
| P7 | A form that Giulia does not have on purpose counts as refused, for example `@atomic`. | Such checks stay out. The number then looks better than it is for a program of Julia. |
| P8 | The tests come from the folder `share/julia/test` of the Julia that runs the tool. The repository holds no copy. The report names the version. | A copy in git: 130,000 lines, with a licence notice, that somebody must bring up to date. |
| P9 | The tool is a kind of the comparison with stock Julia in the new folder `comparison/`, and it uses only the commands of `giulia`. | A part of the converter in the repository of the editor. It changes the text, and Giulia must not depend on the editor. |
| P10 | The report and its record are files of a run and not files in git. A run compares with the record of the run before it. | A record in git. Each land that adds a form changes it, so two branches always have a conflict. |
| P11 | The nightly run of GitHub makes the report. It is red only for a new difference, or when a check that passed is refused now. It stops no land. | A guard before each land. The language grows each day, and the budget of the tests has no room. |

## 3. What exists

**The tests of Julia 1.14.0-beta2,** counted on 2026-12-24 with its parser. The count ran no test. A check is a written `@test`, `@test_throws` or another mark of this kind, and a check
in a loop counts one time.

| Group | Files | Checks | Can count | Ask the compiler in the run | Name the implementation | Broken in Julia |
|---|---|---|---|---|---|---|
| the language | 27 | 8,430 | 5,620 | 906 | 1,833 | 71 |
| the functions of `Base` | 51 | 21,141 | 20,273 | 210 | 619 | 39 |

The column "can count" is a first estimate. It comes from a list of about 60 names, such as `ccall`, `code_typed` and `Core`. The list looks at the check, at the statements before it and at the definitions that they
need. Step 1 tests it by hand.

The files of the language, with the checks that can count:

| File | Can count | Of | File | Can count | Of | File | Can count | Of |
|---|---|---|---|---|---|---|---|---|
| `core.jl` | 1,412 | 2,110 | `ambiguous.jl` | 168 | 334 | `exceptions.jl` | 61 | 69 |
| `subtype.jl` | 663 | 1,030 | `operators.jl` | 166 | 184 | `staged.jl` | 54 | 98 |
| `syntax.jl` | 615 | 1,488 | `keywordargs.jl` | 149 | 157 | `deprecation_exec.jl` | 50 | 132 |
| `tuple.jl` | 458 | 494 | `specificity.jl` | 127 | 139 | `scopedvalues.jl` | 46 | 56 |
| `atomics.jl` | 406 | 722 | `typegroup.jl` | 113 | 190 | `goto.jl` | 42 | 62 |
| `missing.jl` | 377 | 381 | `functional.jl` | 106 | 113 | `error.jl` | 41 | 47 |
| `namedtuple.jl` | 238 | 270 | `enums.jl` | 95 | 105 | `triplequote.jl` | 29 | 29 |
| `some.jl` | 87 | 87 | `copy.jl` | 73 | 81 | `simdloop.jl` | 20 | 23 |
| `euler.jl` | 12 | 12 | `vecelement.jl` | 8 | 11 | `interpreter.jl` | 4 | 6 |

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
| asks the compiler | The check gives a text or a tree to the compiler while it runs, with `eval`, `@eval`, `Meta.parse` or `include_string`. | `@test Meta.parse("1 + 1") == :(1 + 1)` |
| refused by Julia | A text that Julia itself must refuse: `@test_parseerror` and `@test_loweringerror`, 241 checks | `@test_parseerror "a b"` |
| broken in Julia | `@test_broken` and `@test_skip` | |
| can not be cut | Stock Julia does not pass the made function (P2). | |

- **The texts that Julia refuses** get a row of their own: how many of them Giulia refuses too. They are not in the share, because a language that refuses each text gets all of them right.
- **A message is no part of the language.** A check that compares the text of an error or of a print of a type goes into the class "implementation" by the second list, with this reason.

### 4.2 The text of a check

The tool finds the place of each check in the file with the parser of Julia, and copies the bytes. It changes only this:

| In the file | In the function of the check |
|---|---|
| `@test value` | `return (value)`, or `if !(value) return false end` in three lines when the check stands inside a loop or a `let` |
| `@test_throws Type value` | a `try` with the value, and a `catch` that asks for the type |
| `@testset "title" begin … end` | the statements of its body. The function gives the scope that the test set has in Julia. |
| `@testset for name in values` | `for name in values` |
| `@inferred value` | `value`, because what the compiler finds about a type is no part of the language |
| another check in the same scopes | nothing, or the plain value by P2 |

A struct, a function and a `const` at the top level of the file stay definitions of the program. Another statement at the top level goes into the function. So a variable of the file becomes a variable of the function, and P2
finds the check for which this is wrong.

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
2. The differences without a known cause. They come first, because they are faults.
3. A row for each file: the checks that count, pass, are refused and differ.
4. The reasons for a refused text, with the largest count first, one example each, and the plan that brings the feature.
5. The checks that are not in the number, by class and reason.

The record has a row for each check. Its key is the file and the hash of the text of its function, so a line that moves in Julia changes no key.

## 5. The steps

The count of the steps is fixed. Each step ends with its measures in this file, the documents up to date, and one land with the word of the owner.

- [ ] **Step 1: the probe,** in `probe/`, with `keywordargs.jl`, `some.jl` and `tuple.jl`. They have 738 checks, and 694 of them can count.
  It answers four questions:
  1. How many checks can be cut out, so that stock Julia passes them alone?
  2. How much time does a check need, with 4 cores?
  3. Is the choice right? The assistant reads 50 checks that count and 50 that do not, and the plan lists each wrong one.
  4. Do the messages of Giulia group into few reasons?

  *Done when* the four answers stand in this file. *The work goes back to the owner* when more than 10 % of the checks can not be cut, or when both numbers together need more than 45 minutes on a runner of GitHub, which is the
  limit of a comparison there.
- [ ] **Step 2: the number of the language,** for the 27 files: the tool, the two lists, the report and the record.
  *Done when* two runs give the same report, each check in the number passes in stock Julia, each difference has a cause, and a small test file with known answers gives them. One check of this file must differ, so that the test shows that the tool finds
  a fault.
  *Needs* step 1, and `comparison/` on `main`.
- [ ] **Step 3: the run of each night,** with the comparison to the run before and the issue for a red run. The testing guide says how to read the report, and GR-JULIA-PROGRAMS names the report as its measure.
  *Done when* three nights gave a report, and a planted difference made a run red.
- [ ] **Step 4: the number of `Base`,** for the 51 files, with the same tool.
  *Done when* the conditions of step 2 hold for these files.

**The place of this work.** It serves no step to the JSON editor, so it comes behind that work: one job at a time, and the session "Giulia coordinator" says when.

## 6. Risks

- **A test in Giulia hides a fault of Giulia.** When the code for `==` is wrong, a check can pass for the wrong reason. The random comparisons look from outside, and they stay.
- **A large file weighs more than an important feature.** `core.jl` has a quarter of the checks of the language, and `atomics.jl` tests one feature with 406. So the rows of the files belong to the number.
- **The number can become a goal.** A feature that only a strange test needs is no reason for work. The programs that people want to run stay the reason.
- **A new version of Julia changes the tests.** The report names the version, and a run with a new version compares with no older run.
- **The end of `comparison/`.** The plan of the system without Julia removes this folder when the editor runs in Giulia. The owner then decides whether this measure stays.
