# A method says what it requires and what it provides

> **Status (2026-12-19):** written after a discussion with the owner, who decided its main points and approved it on the same day ("yes, commit it
> and start step 1"). It is stage 1 of four stages. The other three stages have no plan. Step 1 is done ([section 15](#15-the-results-of-step-1)).
> No rule passed 90 % of the functions with `is_` or `has_`, so the plan stopped, and the owner chose rule 2 with a summary for each method
> (decision 6 of [section 2](#2-what-is-decided)). Step 2 is done ([section 17](#17-the-results-of-step-2)). Step 3 is done ([section 19](#19-the-results-of-step-3)), with the owner's decision
> that a broken condition is data until something shows it ([section 18](#18-step-3-the-design-in-the-work)). Steps 1 to 3 are landed on `main` and pushed
> on 2026-12-19 (bee758b), with the owner's approval. Step 4 is done ([section 21](#21-the-results-of-step-4)), and is landed on `main` and
> pushed on 2026-12-20 (3c1515b), with the owner's approval. Step 5 is next, on the same branch.

## 1. The goal

Today a method does not say what it needs from its caller, and what its caller gets from it. So a wrong argument causes a fault far from its
cause, or a wrong value with no fault. An agent then reads the body of each function on the way to find who is wrong.

The owner wants methods with `requires` and `provides`, and later types that hold a condition, and proofs. All of this is optional, and the compiler
can use it for different purposes. Each purpose is a stage:

| Stage | Purpose | What a condition is for |
|---|---|---|
| 1, this plan | faults | A broken condition ends the run, and the reason names the condition and the side that broke it. |
| 2 | speed | The compiler removes checks that a condition makes unnecessary. |
| 3 | the reach of an edit | A caller depends on the conditions of a method, and not on its body. |
| 4 | proved programs | A condition holds for all inputs, and not only for the inputs of the tests. |

This plan answers one question:

**Can a method hold its conditions as data of the store, so that a broken condition names itself and the side that broke it, and so that a run pays
only for the checks that its level asks for?**

| Goal | What this plan gives |
|---|---|
| the agent knows what is wrong | A run ends at the first broken condition. The reason names the condition, and says who broke it: the caller, or the method. |
| the agent knows what a method expects | `list` and `show` give the conditions of a method, so an agent does not read the body to learn them. |
| short cycle | A condition is a part of its method with versions of its own. An edit of the body gives the conditions no new version. |
| speed | A safety level says which checks a run has. A run at level 0 has the code of a program without conditions. |
| the later stages | The parts in the store, the rule that a condition only reads, and the check that runs are the base of stages 2 to 4. |

The plan serves [GR-FAULT-REPORT](../../documentation/requirement/accepted-requirements.md#gr-fault-report),
[GR-AGENTS-WRITE](../../documentation/requirement/accepted-requirements.md#gr-agents-write) and
[GR-EDIT-COSTS-ITS-REACH](../../documentation/requirement/accepted-requirements.md#gr-edit-costs-its-reach).

## 2. What is decided

The owner decided these points on 2026-12-19.

| | Decision |
|---|---|
| 1 | `requires`, `provides`, types that hold a condition, and proofs are optional. The compiler can use them for different purposes. |
| 2 | Each purpose is a stage of its own: faults, speed, the reach of an edit, proved programs. The first plan has stage 1 only. |
| 3 | A condition is data of the database: a field of a thing. The design does not start with the text of a program. |
| 4 | In stage 1, a method has the conditions, and not a function. |
| 5 | A safety level says which checks run. It is a setting of a run, with the levels 0 to 2, and each condition has a level of its own. |
| 6 | A condition only reads by rule 2 of [section 7](#7-a-condition-only-reads): it changes no value that existed before the check, and has no effect outside of the program. The compiler gives each method a summary of its writes. The owner chose this after step 1 ("yes"). |

All other choices in this plan are proposals of the assistant.

## 3. An example

The method `get_share(Int, Int)` has three parts in the store that hold code:

| Part | What it holds |
|---|---|
| content | the text of the method without its conditions |
| requires | `0 <= part && part <= whole`, with the level 1. The part holds `part` and `whole` as the arguments 1 and 2. |
| provides | `0 <= share && share <= 100`, with the level 2. `share` is the name that this condition gives to the result. |

`show` prints the three parts as one definition ([section 8](#8-the-text)):

```julia
function get_share(part::Int, whole::Int)
    requires(0 <= part && part <= whole)
    provides(share -> 0 <= share && share <= 100)
    return div(part * 100, whole)
end
```

What a run gives, for each level of the run:

| Case | Today | Level 2 | Level 1 | Level 0 |
|---|---|---|---|---|
| `get_share(500, 100)` | gives `500` | stops: the caller broke the `requires` | the same | gives `500` |
| a wrong body gives `500` for `get_share(50, 100)` | gives `500` | stops: the method broke its `provides` | gives `500` | gives `500` |
| `get_share(5, 0)` | stops: a division by zero | stops: the caller broke the `requires` | the same | stops: a division by zero |

`giulia explain` has the reason in the form that it has today for each run that ended. For the first row at level 2:

```json
{"test": "test_report()", "outcome": "stopped", "passed_in": null,
 "ended": {"reason": "the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)`",
           "call": "get_share(500, 100)", "expression": "requires(0 <= part && part <= whole)",
           "callers": [{"call": "test_report()", "expression": "get_share(500, 100)"}]}}
```

The first entry of `callers` is the side that broke a `requires`. For a `provides`, the reason is
``` `get_share(Int, Int)` broke its `0 <= share && share <= 100`, with share = 500 ```, and the side is the call itself.

## 4. A condition in the store

A thing has up to four parts today: name, place, content and number. Each part has versions of its own
([decision 2](../../documentation/design/architecture-decisions.md#2-the-program-is-in-a-database)). A method gets two more parts, `requires` and `provides`.

- **A part holds all conditions of its kind,** in their order, as one text. A method without a `requires` has no such part. So a method without conditions
  is in the store as it is today.
- **A condition is an expression that gives a `Bool`.** It reads the arguments of the method and the things of the program: functions, constants and
  fields. A `provides` also reads the result. A condition does not read a local variable of the body.
- **The text of a condition has numbers in the place of names,** as a content has
  ([decision 43](../../documentation/design/architecture-decisions.md#43-a-content-is-a-text-with-numbers-in-the-place-of-names)): the long number of each thing,
  and the position of each argument. So a new name of a thing or of an argument gives no condition a new version.
- **A condition has a level,** 1 or 2 ([section 6](#6-the-safety-level)). A `provides` that reads the result also has the name that it gives to the result.
- **The table `changes` needs no new column,** because a part is a number there. The store gets a new number for its form, so an older server refuses it.
- **A use in a condition is a use of the method.** `uses` finds it, `rename` changes no text of the store, and a deleted thing gives the method an error.
- **An error in a condition is an error of its method.** The method can not run, and each definition that needs it is blocked, as today for an error
  in a body.
- **A merge works on each part alone,** as it does today. When one branch changes the body and another one changes a condition, the merge takes both. When
  both change the conditions of one kind of one method, the answer has a conflict with `"part": "requires"` or `"part": "provides"`.

Only a method has these parts. A struct, a constant, a C function, a closure and the code of a request have none.

## 5. A check

A check is the code that computes a condition when the program runs.

- **The check is in the code of the method.** Each `requires` runs at the start of the method, in the order of the part. Each `provides` runs before each
  `return`, and at the end of a function that gives no value. A small function that its callers copy
  ([decision 18](../../documentation/design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)) brings its checks with it. A call that selects
  its method when the program runs gets the checks of the method that it selects.
- **A broken condition is a fault** of the kind that the language has today
  ([decision 36](../../documentation/design/architecture-decisions.md#36-a-program-that-ends-its-run-says-why)): the run ends, the outcome is `stopped`, and the
  store does not keep it. The machine in [Machine.c](../../runtime/Machine.c) gets one more kind of fault. When each fault becomes an exception
  ([decision 50](../../documentation/design/architecture-decisions.md#50-a-fault-is-an-exception)), a broken condition becomes one too.
- **The code holds the slot and the number of the condition, and not its text.** So a new name compiles nothing. The server writes the text of the
  condition into the reason, with the names of now, as it does for the errors of the compiler. An executable has no server. So a build writes the texts
  of the conditions that its code checks into the executable, with the names of the program of the build.
- **The reason names the side.** For a `requires`, the caller broke it. For a `provides`, the method broke it, and the reason has the result. `giulia explain`
  gives the call with its arguments and the calls that waited, as it does today.
- **A fault in a condition,** such as an index outside of an array, ends the run with a reason that names the condition and this fault.
- **A `provides` reads the arguments as they are at the `return`.** The value that an argument had before the call is not in this plan.
- **Traced code has the same checks.** So the two runs of a fault report end at the same condition.

## 6. The safety level

| Level of a run | The conditions that run | Use |
|---|---|---|
| 2 | each condition | the default of each run |
| 1 | each condition with the level 1 | a program for a user |
| 0 | none | a measure of speed |

- **The level of a condition** is 1 for a `requires` and 2 for a `provides`, unless the agent writes another one. An agent gives the level 2 to a
  `requires` that costs much, such as `is_sorted(values)` for a search in halves. A check runs when the level of the run is its level or higher.
- **The checks of the language run at each level:** an index outside of an array, a division by zero, a number that does not fit. They keep the memory
  safe. No level of this plan stops them.
- **A run gets its level from its command:** `giulia test`, `giulia run`, the start of an instance and `giulia build` get the option `--safety <level>`.
  Without it, the level is 2. An edit runs its tests at level 2.
- **The compiler reads the level as a setting,** with `ASK_SETTING` of [Question.gl](../../compiler/Question.gl), and only where a method has a condition.
  The text for LLVM has only the checks that run, and this text is the key of the machine code
  ([decision 29](../../documentation/design/architecture-decisions.md#29-the-text-for-llvm-is-the-key-of-the-machine-code)). So a method has one code for all levels
  when it has no condition, and when the same conditions run at these levels.
- **The store keeps a test result under the keys of the code that ran**
  ([decision 14](../../documentation/design/architecture-decisions.md#14-a-test-result-depends-only-on-the-code)). So the results of two levels are apart, and each
  is kept.
- **A build below level 2 runs the tests at its level first,** and its answer has their results. The tests then check the form of code that people run,
  as [decision 67](../../documentation/design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests) says. The build writes its file
  also when a test does not pass, as an edit is stored then.

One rule is recorded here for stage 2, and this plan builds nothing for it: the compiler uses a condition as a fact only when the condition runs at this
level, or when it is proved.

## 7. A condition only reads

With levels, a condition that changes a value gives a program two results: one at the level where the check runs, and one at the level where it does
not. So the compiler refuses a condition that can change a value that existed before the check, or that can have an effect outside of the program.

- **The rule is a question of the compiler:** does this method only read? The answer has a record of what it read, as each answer. So an edit that lets
  a function write gives an error to each method whose condition calls it, and to no other one.
- **Rule 2:** a function only reads when it changes no value that existed before its call, and has no effect outside of the program. It can change a
  value that it made itself, such as an array that it fills and gives back, and a value that a function that it called made. A call of `push!` or an
  assignment to a field or to an element is a write of the value that it changes. A call of a C function without the declaration of
  [decision 9](../../documentation/design/architecture-decisions.md#9-a-library-is-a-definition) is an effect outside of the program.
- **The summary of a method** is the answer of the question. It says three things: which arguments the method can change, whether it has an effect
  outside of the program, and whether its result can hold a value of an argument. A call reads the summary of the method that it calls, and not its
  body. The later stages, the memory plan and the tasks can use the same summary.
- **Rejected: rule 1,** which refuses each assignment to a field or to an element and each call of `push!`, also for a value that the function made.
  It refuses each function that builds a text or an array, such as `get_text_part`, and it gives no summary.
- **Rejected: writes that only keep what a read gave,** such as the table of names and the answers of the compiler, as reads. Such a write can change
  what a later read sees: at level 2 a check gives a new name the number 812, and at level 0 the next new name gets 812. The compiler can not check a
  declaration that a write only keeps a value.
- **`objectid` of a value that can change** takes a number from the run at the first ask. So a condition can not call it for such a value.
- **The rule does not cover time and memory.** A check uses both. A condition that never ends is a fault of the program, which the time limit of a test finds.

## 8. The text

`show`, `set` and the files in git have the program as text. So the printer and the reader need a form for the two parts. An agent sends whole
definitions, so one text has the content and the conditions of a method.

- **The conditions are the first lines of the body:** each `requires`, then each `provides`. The reader takes these lines out of the body and makes
  the parts. The printer puts them back. The content of a method has no such line.
- **The forms** are `requires(condition)` and `provides(condition)`. A `provides` that reads the result is `provides(name -> condition)`. A level
  that is not the default is a second argument, as in `requires(is_sorted(values), 2)`.
- **`requires` and `provides` are names of the language,** in [FixedNames.gl](../../compiler/FixedNames.gl). At another place of a body, each one is an
  error, and the message says where a condition stands.
- **`name -> condition` is accepted only as the argument of a `provides`.** The language has no closures today, and the compiler makes none here.
- **A comment above a condition** belongs to its part.
- **Stock Julia** gets the two functions from [StockJulia.jl](../../test/StockJulia.jl), as it gets `fix_address!`. A helper there changes the tree of a
  function with a `provides`, so that the check runs at each `return`. Stock Julia has no levels, so it runs each condition.
- **Rejected:** a definition of its own for each condition. It repeats the arguments, and an agent then sends two definitions for one method.
- **Rejected:** a macro before the function. The language has no macros yet, and stock Julia needs one macro around the whole function.

## 9. The cost of an edit

The table says what must occur. Step 6 compares it with the real server. `get_share` has both conditions, 100 functions call it, and 100 tests run them.

| Edit | Parts with a new version | Functions that compile | Tests that run |
|---|---|---|---|
| the body changes | content | the method, and each caller that holds a copy of it | those that ran the method |
| a condition changes | `requires` or `provides` | the same | the same |
| a thing that a condition names gets another name | the name of this thing | 0 | 0 |
| an argument gets another name | content | 0 | 0 |
| one agent changes the body, a second one a condition, and a merge brings both together | content and one condition | as for a change of the body | those that ran the method |
| the `provides` gets the level 1 | `provides` | 0 at level 2; the method at level 1 | none at level 2; at level 1, those that ran the method |
| a function that a condition calls gets an assignment to a field | the content of this function | this function | its tests; the method with the condition has an error |

## 10. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. No step needs closures, macros or
exceptions. The program is useful after step 3.

- [x] **Step 1: the probe.** Done 2026-12-19, with the results in [section 15](#15-the-results-of-step-1): rule 1 passes 78 % and rule 2 passes 81 % of
  the functions with `is_` or `has_`, rule 2 passes 84 % of the conditions, and the checks cost at most 1.7 %. The first limit does not hold, so the
  plan stopped for a decision of the owner, who chose rule 2. No change of the compiler. Three counts, with files in [probe/](../../probe/):
  1. how many functions in `compiler/` and `server/` only read, by rule 1 and by rule 2 of [section 7](#7-a-condition-only-reads), and how many of
     those whose name starts with `is_` or `has_`;
  2. the conditions that the assistant writes for 50 functions of the compiler: how many are a `requires`, how many are a `provides`, and how many
     need something that this plan does not have, such as the value before the call;
  3. the time of one compile of the compiler by itself, with these conditions written by hand as `if` and `error` in a copy of its source, against
     the time without them.

  *Done when* this plan has the three results, and names rule 1 or rule 2. **The plan stops for a decision of the owner** when the selected rule passes
  fewer than 90 % of the functions with `is_` or `has_`, when the plan can say fewer than 80 % of the 50 conditions, or when the checks cost more than 3 %.
- [x] **Step 2: the parts.** Done 2026-12-19, with the results in [section 17](#17-the-results-of-step-2). Sections 4 and 8: the two parts in the store, the reader and the printer, the binder with the numbers of things and the
  positions of arguments, the errors of the checker, `merge`, `compare`, `list`, `uses`, `save` and `load`. No check runs yet.
  *Done when* the text that `show` gives comes back with the same versions of each part after 1,000 random edits, and each row of
  [section 9](#9-the-cost-of-an-edit) has the right parts with a new version.
- [x] **Step 3: the checks.** Done 2026-12-19, with the results in [section 19](#19-the-results-of-step-3). Section 5, at level 2 only: the checks in the text for LLVM, the fault in the machine, the reason with the text of the
  condition, `explain`, traced code, and the two functions for stock Julia.
  *Done when* each rule of section 5 has a test that compares with stock Julia, and the rows of the example of [section 3](#3-an-example) for level 2
  come from the real server.
- [x] **Step 4: the rule.** Done 2026-12-19, with the design in [section 20](#20-step-4-the-design-in-the-work) and the results in
  [section 21](#21-the-results-of-step-4). Section 7: rule 2, with the summary of each method.
  *Done when* each form of a write in the language has a test with a condition that the compiler refuses, and an edit that lets a function write gives
  an error only to the methods whose condition can reach it.
- [x] **Step 5: the levels.** Done 2026-12-20, with the design in [section 22](#22-step-5-the-design-in-the-work) and the results in
  [section 23](#23-the-results-of-step-5). Section 6: the level of a condition in its part and in the text, the option `--safety`, the setting of the
  compiler, and the build that runs the tests at its level.
  *Done when* the rows of the example for the levels 1 and 0 come from the real server, a method without conditions has one key for the three levels,
  and an executable at level 1 has the texts of its conditions.
- [x] **Step 6: the proof and the measures.** Done 2026-12-20, with the design in [section 24](#24-step-6-the-design-in-the-work) and the results in
  [section 25](#25-the-results-of-step-6). Section 11, with a report in this plan. The conditions of step 1 that this plan can say go into the
  source of the compiler, for measure 6 and for the count of the faults.

## 11. The proof and the measures

**The proof.** 10,000 random edits of random programs with conditions: edits of bodies and of conditions, new names, new levels, and merges. Five things
must hold:

1. each kept result is equal to one of an empty store, at each of the three levels;
2. at level 2, each test gives the result of stock Julia, and a run that a condition ends stops at the same condition there;
3. a run that no condition ends at level 2 gives the same result at the levels 1 and 0;
4. the text that `show` gives comes back with the same version of each part;
5. a merge of a branch that changed a body with a branch that changed a condition of the same method has no conflict, and has both.

One difference stops the plan until its cause is known.

**The faults.** [run-faults.jl](../../test/run-faults.jl) puts 2,000 random faults into the compiler with its conditions. The report says how many of them
end at a condition, and for how many of these the reason names the function with the fault, a function that calls it, or one that it calls. This
number shows what stage 1 gives. It has no limit.

**The measures.** The limits are proposals of the assistant.

| | Measure | Limit |
|---|---|---|
| 1 | the compile of the compiler by itself, before its source has a condition | 2 % slower than before this plan |
| 2 | a call of a method with one `requires` of two comparisons, at level 2 | the time of the same method with the comparisons as `if` and `error` in its body |
| 3 | the same call at level 0 | the same machine code as the method without the condition |
| 4 | `giulia test` at level 1 after one at level 2, when the code of both levels exists, with 10,000 functions of which 1,000 have a condition | 0.2 ms for each method with a condition: 200 ms. The owner changed the limit from 50 ms on 2026-12-20, see section 25 |
| 5 | the executable of a program without conditions | 12,300 bytes larger than before this plan, fixed. The owner changed the limit from 300 bytes on 2026-12-20, see section 25 |
| 6 | the compile of the compiler by itself, with the conditions in its source, at level 2 against level 0 | 3 % slower |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 12. What changes in the system

- **The compiler** reads and prints the conditions, binds their names, and keeps them as two parts of a method. It gets a question for the conditions of a
  slot and a question for a method that only reads. The text for LLVM of a method gets its checks.
- **The run process** gets one kind of fault, and an executable gets the texts of its conditions.
- **The database** gets two parts of a thing, and a new number for its form. The server in Julia gets the same changes while it exists.
- **The commands** `test`, `run`, `build` and the start of an instance get `--safety`. The answers of `list`, `compare`, `explain`, `merge` and of a build
  get the new fields.
- **The tests** get the two functions for stock Julia, random programs with conditions, and the comparison of the three levels.
- **The documents** get a requirement for the conditions with the owner as its source, a decision for each row of [section 2](#2-what-is-decided) and for
  each proposal that a step builds, and the new parts in the anatomy.

## 13. Not in this plan

- **The stages 2 to 4.** Each one gets a plan of its own.
- **A condition for all methods of a function.** A caller that does not know the method needs it. It comes with stage 2.
- **A condition of a struct, of a field or of a type,** and a type that holds a condition.
- **The value before the call in a `provides`,** such as the length that an array had.
- **A condition in the middle of a body or in a loop.** `error` does this today.
- **Conditions of a C function, of a closure, of the constructor of a struct, and of the code of a request.**
- **Random inputs that the system makes from a `requires`,** to test a method without a written test.
- **A command that sets one condition alone.** `set` with the definition does it.
- **The promise of a result type and the declaration of a pure C function.** They are data of the same kind
  ([decision 22](../../documentation/design/architecture-decisions.md#22-the-compiler-finds-the-type-of-an-open-call-and-a-promise-is-possible),
  [decision 9](../../documentation/design/architecture-decisions.md#9-a-library-is-a-definition)). Their plans decide if they become parts of this form.

## 14. Risks

- **The rule refuses too much.** A function that builds a text in an array does not pass rule 1. Step 1 counts this before a line of the compiler changes.
- **Agents write few conditions, or conditions that say what the body says.** The count of the faults shows the gain for the compiler. For another
  program, only its use shows it.
- **A wrong condition stops a correct program.** The reason names the condition, so the agent sees the cause at the first test.
- **A program for a user at level 1 doubles the test runs** of the methods whose code differs between the levels. The store keeps both results, so
  only the first run after an edit costs.
- **A check uses time and memory.** A test near its limit can pass at one level and fail at another.
- **The text shows two parts as lines of one body.** An agent can take a condition for a statement, and write one in the middle of a body. The reader
  refuses this, and its message says the rule.
- **Closures come later** with the plan of the calls. `provides(name -> condition)` must then stay a condition, and not become a closure.
- **Other plans change the same files** of the compiler, such as the checker and the text for LLVM. The branch of a step takes `main` often.
- **The size of an executable** has a limit in the plan of the executables. Measure 5 guards the program without conditions. A program with
  conditions carries their texts.

## 15. The results of step 1

Step 1 ran on 2026-12-19 on the source of `main` at `a180eb9`, with three probes:
[count-reading-functions.jl](../../probe/count-reading-functions.jl) for count 1,
[conditions-of-50-methods.jl](../../probe/conditions-of-50-methods.jl) for count 2 and for the copy of count 3, and
[condition-costs.jl](../../probe/condition-costs.jl) for count 3.

**The plan stops for a decision of the owner.** No rule passes 90 % of the functions with `is_` or `has_`. The two other limits hold.

| Limit of step 1 | Result | Holds |
|---|---|---|
| the selected rule passes 90 % of the functions with `is_` or `has_` | rule 1 78 %, rule 2 81 %, in the compiler program | no |
| the plan can say 80 % of the conditions | rule 1 82 %, rule 2 84 %, in both programs | yes |
| the checks cost at most 3 % | 0.2 % to 1.7 % | yes |

### Count 1: the functions that only read

The files of `compiler/` belong to two programs. The compiler program has the files that [CompilerInJulia.jl](../../src/CompilerInJulia.jl) names, with
`NoStore.gl`. The server program has the files that [groups](../../server/groups) names, with `server/StoredThing.gl` in the place of `NoStore.gl`. A call
goes to a method of its own program, so the probe counts each program alone. A function passes when each of its methods passes.

| Program | Functions | Rule 1 | Rule 2 | Rule 2, ask | Rule 2, kept |
|---|---|---|---|---|---|
| compiler, `compiler/`, with `is_` or `has_` | 103 | 80 (78 %) | 83 (81 %) | 85 (83 %) | 90 (87 %) |
| server, `compiler/`, with `is_` or `has_` | 101 | 69 (68 %) | 72 (71 %) | 74 (73 %) | 88 (87 %) |
| server, `server/`, with `is_` or `has_` | 38 | 20 (53 %) | 20 (53 %) | 20 (53 %) | 30 (79 %) |
| compiler, `compiler/`, all | 772 | 180 (23 %) | 232 (30 %) | 238 (31 %) | 277 (36 %) |
| server, `compiler/`, all | 744 | 149 (20 %) | 196 (26 %) | 201 (27 %) | 254 (34 %) |
| server, `server/`, all | 656 | 73 (11 %) | 122 (19 %) | 122 (19 %) | 208 (32 %) |

In the variant *ask*, a call of `ask` is a read. In the variant *kept*, a call of a method that keeps what it read is a read: `ask`, `get_number!`,
`get_thing!`, `get_named_things!`, and the methods that read the store, which the list `KEPT` of the probe names. Each of these methods also changes a
value that a later read can see, such as the number of a new name. So neither variant is a rule of this plan.

The writes that the functions with `is_` or `has_` reach, by rule 2:

- **The table of names.** `get_number!` gives a new text a number. 16 functions of the compiler program and 37 of the server program reach it. Its read
  form `find_number` gives 0 for a new text.
- **The store.** The server reads the store with SQLite, and keeps what it read: `load_thing!`, `prepare_query!`, `next_row!` and others. 31 functions
  of the server program reach it.
- **The entries of things.** `get_thing!` and `get_named_things!` make the entry of a thing at the first read. 8 functions reach them.
- **A reader that moves on.** `get_token` moves `parser.place` past new lines. 2 functions reach it, and 6 more read a text again with
  `read_definitions`, which also gives names numbers.
- **The system.** `has_file` and `is_folder` call `access` and `stat`.

Rule 2 passes more of the other functions than rule 1, because these functions fill an array or a text that they made: 54 % against 38 % of the
functions with `get_` in the compiler program, and 50 % against 26 % of the functions with no prefix.

The probe reads the syntax with the parser of Julia, and not the types. A call goes to each method with its name and its count of arguments. So the
probe can refuse a method that the compiler would pass, and it passes no method that the compiler would refuse.

### Count 2: the conditions of 50 methods

The sample is 50 of the 772 methods of the compiler program, at random with a fixed seed. The probe names the 50 methods, and has each condition.

| | Count |
|---|---|
| methods with a condition | 46 of 50 |
| conditions | 94: 47 `requires`, 47 `provides` |
| conditions that the plan can say | 85 (90 %): 47 `requires`, 38 `provides` |
| conditions that need the value before the call | 9 (10 %), each one a `provides` |
| rule 1 passes them in both programs | 77 (82 %) |
| rule 2 passes them in both programs | 79 (84 %) |
| rule 2 with the variant *kept* passes them in both programs | 80 (85 %) |

- **No `requires` needs more than the plan has.** Each condition that the plan can not say is a `provides` that compares with the value before the call,
  such as "the printer has one byte more than before".
- **Rule 2 refuses 6 of the 85 conditions.** Two call `ask_tree`, which asks a question. Two call `load_thing!`, and one calls `is_placed_before`, which
  read the store in the server program. One reads the content of a thing again, which gives names numbers. Rule 1 also refuses the two conditions that
  compare a part of a text, because `get_text_part` fills an array that it made.
- **A condition in a file of `compiler/` belongs to both programs.** Three conditions pass a rule in the compiler program and not in the server program,
  because `load_thing!` only reads in the first one and reads the store in the second one.
- **3 of the 94 conditions were wrong when the assistant first wrote them.** Each one stopped a run at once, with the name of its method: one in the
  precompile, which runs the compiler in Julia over its own source, and two in the tests of the copy. The probe lists them with their reasons. One was a
  condition of `set_text!` on an input that the method refuses with a message, so the condition turned the message into a stop.

### Count 3: the cost of the checks

The 82 conditions that rule 2 passes in the compiler program are `if` and `error` in a copy of the checkout, with 6 helpers. Both builds compile the same
source, the one without checks, in turns: 7 runs each, two rounds, on two fixed cores. Each cell has the median of 7 runs, for each round.

| Part of one compile | Without checks | With checks |
|---|---|---|
| the machine code of the compiler: the reader, the binder and the questions | 0.2397 s, 0.2397 s | 0.2437 s, 0.2402 s |
| the whole compile, with LLVM | 4.051 s, 4.044 s | 4.077 s, 4.106 s |

- The checks cost 0.2 % to 1.7 % of the part that runs in the machine code of the compiler, and the ranges of the runs overlap. LLVM takes 3.2 s of the
  whole compile, and no check runs there. A first measure with 83 checks gave 0.6 % and 0.0 %.
- 23 of the 46 methods with checks ran in the compile, among them `make_text`, `is_byte_in`, `take_comments!`, `skip_quoted!` and `parse_expression!`.
  The others belong to the binder, the edits and the merge.
- The tests of the copy pass with the 82 checks: 37 files, 69,334 checks.

### The decision of the owner

**The owner chose proposal 1 (2026-12-19, "yes"):** rule 2, with the summary of each method of [section 7](#7-a-condition-only-reads). Step 2 starts.

The limit of 90 % does not hold for either rule. The direct measure, count 2, holds for both. These are the proposals of the assistant:

1. **Rule 2, and step 2 starts (recommended).** It is the rule of [section 7](#7-a-condition-only-reads) in its meaning: a condition changes no value that
   existed before the check. It passes each function that builds a text or an array of its own, which a condition often calls. The cost is a question
   more in step 4, with the sources of a result. The 19 % of the functions with `is_` or `has_` that it refuses stay callable in a body, and a condition
   that needs one of them stays an `error` in the body.
2. **Rule 1.** It is the simplest question. It refuses each function that builds a text, such as `get_text_part`, so an agent can not compare a part of
   a text in a condition. It passes 2 conditions fewer of the 94.
3. **A rule with kept values.** A declaration says that a write only keeps what a read gave, as the table of names and the store do. It is a new
   mechanism, and it passes 1 condition more of the 94 than rule 2.
4. **Read forms in the source.** The functions that a condition can call use `find_number` in the place of `get_number!` where they only look up a name.
   This is a change of the compiler, apart from the rule, and it raises the count of each rule.

## 16. Step 2: the design in the work

These are proposals of the assistant, made when step 2 started. They follow sections 4 and 8.

- **A thing has two more fields,** `requires` and `provides`, beside `content`. Each one is a text, and `""` when the method has no condition of its
  kind. A part holds its conditions as the printer writes them at the start of the body, with the indent of the body and their comments. So the
  join of the parts puts the lines into the definition without a change.
- **An argument in a part is `var"#2"`** for the second argument. Only the printer writes this form, into a part, and only the join of the parts reads
  it. The lexer refuses it in each text that it reads, so an agent can not write it, and a definition that the compiler gets has the names of the
  arguments.
- **The binder splits a definition.** After it binds the names, it takes the conditions out of the tree, prints the content without them, and prints
  each part with the positions of the arguments. Each place that sets a definition from a tree uses this split.
- **The join gives one text.** `read_content` and the text that the compiler gets join the three parts before they read them. So the checker, the
  uses, the notes and the numbers of the nodes see one definition, and a method without a condition costs nothing more. The conditions go behind the
  line that ends the signature.
- **The tree has two more kinds of node:** `NODE_REQUIRES` and `NODE_PROVIDES`, each with the condition as its child. A `provides` has the name of the
  result as its name, or 0. `requires` and `provides` are fixed names in the group of the names with a role in one place.
- **Each `requires` stands before each `provides`.** The reader refuses another order, because the printer writes the parts in this order.
- **In step 2, a condition has one argument.** The level as a second argument comes with step 5.
- **In step 2, a condition gives no code.** The text for LLVM skips it, and stock Julia gets two functions that do nothing. Step 3 makes both check.
- **A field can have the name `requires` or `provides`.** The compiler has such fields, and a field name stands only behind a `.`. A variable, an
  argument and a function can not have these names.
- **The name of the result is new in the method.** No argument and no variable of the body can have it. So a mark of an argument never becomes the
  name of the result, and the condition reads its result also when this rule gives an error, so that the error comes once.

The merge needed three rules that sections 4 and 8 do not say. They are proposals of the assistant, found by the random merges:

- **A delete on one side and a new condition on the other side give a conflict of the content,** as a delete and a new body do. Without this rule the
  merge deleted the method, and the new condition was lost.
- **A condition where only open names got their things is no edit,** as for a content. The merge reads each condition in the content that it came with,
  and compares only the uses in the conditions.
- **Merged parts that do not make one definition are a conflict of the content.** The name of the result of a `provides` of one side can be a variable
  of the body of the other side. The merged program then keeps the definition of the target, and the conflict shows the whole definition of each side.
  The same check covers the text that a conflict of a condition shows as its source: the merged parts with the source version of each part in conflict.
- **Rejected:** that the conditions go with a content of other types. `bind` changes the types of a method, and the new condition of the other side was
  then lost. Each part is merged alone, as section 4 says.

## 17. The results of step 2

- **The tests:** 37 files pass with 69,418 checks. New tests: the reader, the printer and the checker of a condition, a run of a method with
  conditions against stock Julia, the parts of each edit of [section 9](#9-the-cost-of-an-edit), and five merges.
- **The rows of section 9:** a new body gives a new version to the content only, a new condition to its part only, a new name of a thing that a
  condition names to the name of this thing only, and a new name of an argument to the content only. A merge of a new body from one branch and a new
  condition from the other one has both, without a conflict. Rows 6 and 7 need steps 5 and 4.
- **The random comparisons:** 20 kinds, 8 to 64 rounds each, give no difference. The random texts of the binder have a `requires` in 30 % and a
  `provides` in 30 % of the methods, sometimes with a comment, and a `provides` names the result with the name of a constant in 20 % of them. These
  texts feed the comparisons of the binder, the merges, the files in git, the queries, the whole texts, the two servers, the store and the exchanges.
  The binder made 5,527 edits in 8 rounds, and 1,091 times each text that `show` gave came back with no new version.
- **The store** has the form 104, and the seed is made again for it: its code has 936,443 bytes, against 786,537 before.
- **Facts found:**
  - The language has no chained comparison, so the example of [section 3](#3-an-example) writes `0 <= part && part <= whole`.
  - The comparisons that read a content had to read the definition with its conditions: the uses, the kept uses, the compare of two programs, and the
    files in git.
  - An agent decides about the conflicts of one method with one text. The merge comparison now chooses one side for each method, and not for each
    conflict.
  - `collect` counts the contents, as the server in Julia does, because the table `contents` of the server in the language has a row for each set of
    conditions of a content.
  - The test of the exchanges in [LoadTest.jl](../../test/LoadTest.jl) makes 20 steps, not 10: the random texts take more random numbers, and with 10 steps
    about 17 % of the seeds give 2 exchanges or fewer.

## 18. Step 3: the design in the work

Built, proposals of the assistant:

- **The checks in the code:** `write_conditions!` of [LlvmText.gl](../../compiler/LlvmText.gl) computes each `requires` after the stores of the
  arguments, and `write_end!` computes each `provides` before the `ret`, also before the end of the call in traced code. The name of the result reads
  the value of the `return` directly. A copy of a small function is the code of the function itself, so it brings its checks, and its `$0` is the slot
  of the copied function.
- **Two new kinds of fault,** `FAULT_REQUIRES = 6` and `FAULT_PROVIDES = 7`, in [LlvmHelper.gl](../../compiler/LlvmHelper.gl) and
  [Runtime.h](../../runtime/Runtime.h). Their first number is the slot of the method plus the place of the condition in its part times 2³², and
  the second number is 0, or for a `provides` with a name of the result, the address of a record in the stack: the description of the type of the
  result, then the value. The machine prints the value from this record, and sets the second number to 0. A broken check goes to a block of its own
  that calls the stop of the machine, so a check that holds costs one branch.
- **Traced code notes the node of the condition** before its check, so `explain` gives `"expression": "requires(0 <= part && part <= whole)"`
  and the call of the method, with the caller as the first entry of `callers`.
- **Stock Julia:** `add_condition_checks` of [StockJulia.jl](../../test/StockJulia.jl) rewrites each method with conditions. Each `requires`
  becomes `condition || error(reason)`, and the rest of the body runs as a function of its own, so that each `return` gives its value to the
  checks of the `provides`. The function sees the arguments, so a `provides` reads them as they are at the `return`. `define_in_julia` and
  `load_in_julia` use it.
- **A fault in a condition:** the answer of `test` gives the reason of the fault, as stock Julia does, because a test run notes no nodes. `explain` has
  the node of the end, so the reason in `"ended"` also names the condition: ``the index 2 is outside, the number of elements is 1, in the `requires`
  `values[place] > 0` of `get_second(Vector{Int}, Int)` ``. `describe_fault_at_node` of [Condition.gl](../../compiler/Condition.gl) finds the
  condition around the node, and both servers use it.
- **A call that selects its method when the program runs** has no test yet, because the language has no such call before
  [the plan of the calls that select their method](../pending/a-call-selects-its-method-when-the-program-runs.md). The check is in the code of the method, so the
  method that a call selects brings its checks. That plan adds the test.
- **The server in the language:** the test of `explain` uses the server in Julia. So "a broken condition gives the reason of the server in Julia" in [NewServerTest.jl](../../test/NewServerTest.jl) sends one program with the three kinds of end to both servers, and compares the answers of
  `test` and `explain`.
- **A fact:** the conditions are nodes of the tree, so they count for the limit of 20 nodes of a copy
  ([decision 18](../../documentation/design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)). So a method with conditions is
  copied less often. Step 6 measures what this costs.

**Decided by the owner, 2026-12-19: a broken condition is data until something shows it.** The machine keeps a fault as data: its kind, two
numbers, and a text. Each run process sends this data in its answer, in one form. Whoever shows the reason puts in the names that it has: the server
the names of now, an executable a table of names from its build (step 5).

- **Why:** the system keeps data with long numbers, and puts in the names only when it shows something, as `explain` does today. A rename while an
  instance runs compiles nothing, and the next broken condition of the instance then has the new name.
- **Rejected:** a table of the texts of the conditions in each run, written by the server with the names of the start of the run. Its names go stale
  when the program changes under a running instance, and it costs work for each version of a program, also when no condition breaks.
- **For decision 50:** an exception holds this data, and its text is made when the program shows it, as `showerror` makes the text of a
  `BoundsError` in Julia.
- **The value of a `provides`:** the run prints it before it ends, because its memory goes. This text is the text of the fault. The description of the
  type has no names of fields, because the print of Julia shows none, so a new name of a field changes no code.
- **The shared form:** the test run, the function run, the traced run and the instance send the kind, the two numbers and the text. `giulia run`, a
  server of its own and an executable write the slot and the place of a broken condition until step 5 gives them a table of names.
- **In the documents:** [decision 104](../../documentation/design/architecture-decisions.md#104-a-broken-condition-is-data-until-something-shows-it).

## 19. The results of step 3

- **The tests:** 37 files pass with 69,442 checks. New tests: "a broken condition ends the run, as in stock Julia" in
  [LanguageTest.jl](../../test/LanguageTest.jl), with 13 calls, each with and without copies of small functions; "a broken condition, with the names
  of now" in [ExplanationTest.jl](../../test/ExplanationTest.jl); and "a broken condition gives the reason of the server in Julia" in
  [NewServerTest.jl](../../test/NewServerTest.jl).
- **The rules of section 5:** each has a test that compares with stock Julia: the order of two `requires`, a `provides` at each of two `return`, a
  `provides` at the end of a function that gives no value, a `provides` that reads a changed argument, a fault in a `requires`, and a result that is a
  text. Traced code gives the same end. Only the call that selects its method when the program runs waits for its plan
  ([section 18](#18-step-3-the-design-in-the-work)).
- **The rows of [section 3](#3-an-example) for level 2** come from the real server: the reason, the call, the expression and the callers of the
  broken `requires`, and the reason with `share = 500` of the broken `provides`. A rename of `get_share` gives the new name at the next `test`, and
  compiles nothing.
- **The random comparisons:** 20 kinds, 8 rounds each, give no difference.
- **The seed** is made again: its code has 946,491 bytes, against 936,443 before. A clone from it compiles the server in 2 rounds, as before.
- **Facts found:**
  - The description of a type had the names of its fields. A new name of a field then changed the code of each method that prints a value of the type,
    and the print of Julia shows no name of a field. Now the description has none.
  - A recursive function of the compiler needs a declared result type, as `has_node(tree::Node, number::Int)::Bool`.
  - SeedTest is near its limit of 60 s when the machine has other work: in the same minute, it took 61.6 s on `main` and 45.2 s on this branch. So
    one run of the whole suite went over the limit on this branch.

### The merge of `main` after step 3

`main` got abstract types, the calls that select their method, and documents with the structure of projectured. The merge needed these changes:

- `requires` and `provides` are the fixed names 66 and 67, after the new names of `main`, and each sign has a number two higher.
- The node kinds of the conditions are 32 and 33, because `main` keeps the numbers of the node kinds apart from `KIND_GROUP = 29`.
- The check of a `provides` gives the arguments and the name of the result the four lists of the checker for each variable, because `main` added
  the type of now, the known types and the reads of the whole type ([decision 102](../../documentation/design/architecture-decisions.md#102-the-checker-knows-the-type-of-a-variable-behind-a-test)).
- The name of the result reads its value in `write_name!` of `main`, with the conversion from the result type of the method.
- The failure of an instance whose edit did not take effect is a fault with the kind 0 and a text.
- The decisions of the branch are 103 and 104, after the decisions 100 to 102 of `main`. The rows of the branch went into the package documents.
- The seed is made again: its code has 1,011,131 bytes.

**Two files go over a limit of the test runner, and the cause is in `main`.** 35 of 37 files pass. The other two:

- **ExplanationTest needs 3183 to 3196 MB, and the limit is 3000 MB.** The runner counts the memory of all the processes of a file. On `main` the file
  needs 2964 to 2975 MB, and at the common base (877a0ba) about 1920 MB. Most of it is garbage: the setup that puts the compiler into a server has a
  peak of 2608 MB on `main` and 2750 MB on the merge, and after `GC.gc()` the process holds 511 and 504 MB. The regions of the compiler in the server
  come from `mmap`, and a finalizer frees them ([CompilerMemory.jl](../../src/CompilerMemory.jl)), so the GC of Julia does not know their size and
  collects late. `--heap-size-hint` changed nothing. The new tests of the conditions do not cause it: without them, the file needs 3195 to 3204 MB.
- **SeedTest takes 60.5 to 61.3 s, and the limit is 60 s.** Alone, it takes 58.3 and 61.6 s on `main` when the machine has other work.
- **The comparison of the readers** gives one difference in 8 rounds, on `main` and on the merge, with the seed 1007: the parser of Julia reads the
  field line ` .. end` of a struct as a field `..` of the type `Any`, and the new reader refuses it with "a value is missing before `..`". The other
  19 kinds give no difference.

### The second merge of `main` after step 3

`main` got the fix of the memory of the questions ([the plan](../done/the-questions-give-back-their-memory-when-they-start-again.md)), which the
owner approved on 2026-12-19 for this reason. The merge has no conflict. All 37 files pass with 69,684 checks: `ExplanationTest` needs 2,165 to
2,176 MB, and `SeedTest` took 57.9 s in the run of all files. The difference of the readers with the seed 1007 stays, because it is in `main`.

## 20. Step 4: the design in the work

**Decided by the owner, 2026-12-19: the summary of a method comes from the local facts of each method that it reaches, and never from another
summary.** The question asked: "Do you agree that the summary is computed from the local facts of each reached method, and never from another
summary?", and the owner answered "yes".

- **The problem:** the summary of a method depends on the methods that it calls, and calls can make a cycle. When a summary reads the summaries of
  its callees, a cycle is answered with the part of its group that `answer_circle!` found, which is the fault "the stop misses a new cycle".
- **Two questions,** both of the chain, so that they never call each other:
  1. `ASK_LOCAL_FACTS = 20`: what the body of a method does with the values that can hold an object, without the methods that it calls. It runs
     the checker on the body again, so that each value has its type and each call its method. It reads no fact of another method.
  2. `ASK_SUMMARY = 21`: the summary of a method. It asks the local facts of the method and of each method that they call, until it has all
     methods that the method reaches. Then it solves all of them together, until no summary changes.
- **The reach of an edit:** the record of a summary holds the local facts of each method that it reached. An edit that changes the local facts of
  one method makes each summary that reached it compute again, and this computation follows the new calls, so it finds a new cycle. An edit that
  changes a body but not its local facts changes no summary.

Built, proposals of the assistant:

- **The local facts are steps over values.** A value is an argument, a variable, or a part of an expression. A value of a type that can hold no
  object has no steps: a number, a `Bool`, a text, an address of C, `nothing` and a type. The steps are:

  | Step | What it says |
  |---|---|
  | copy | a value can be each object that another value can be: an assignment, an argument |
  | load | a value can be each object that the objects of another value hold: a field, an element, the variable of a `for` |
  | store | the objects of a value change, and they can hold the objects of another value: an assignment to a field or to an element, `push!`, `pop!` |
  | new | a value is an object that the method made: a struct, an array, `copy` |
  | hold | the objects that the method made hold the objects of a value: the values of a new struct or array |
  | call | a value is the result of a call of a method with some values |
  | return | the result can be the objects of a value |
  | effect | an effect outside of the program: `ccall` of a C function that the program does not declare pure, `fix_address!`, `free_address!`, `GC.gc`, and `objectid` of an array or of a struct that can change |

  A step does not know the order of the statements: a variable can be each object that one of its assignments gives it. All objects that a method
  made are one object for the solution. This is less exact, and never wrong.
- **An argument and its parts are two objects.** The object of an argument holds the object of its parts, and the parts hold their own object. An
  object is a bit of a number: the argument `n` is the bit `n - 1`, its parts are the bit `n + 30`, and the objects that the method made are the bit
  62. So a summary knows 31 arguments. The object of the 31st argument is also the object of each argument after it, which is less exact, and never
  wrong.
- **The summary of a method** has four parts: the objects of the arguments that the method can change, those that its result can be, those that a new
  result can hold, and whether the method can have an effect outside of the program. The second and the third part are the "result can hold a value
  of an argument" of section 7 in two parts, so that a method that makes a new value from an argument, such as `copy`, does not make each change of
  its result a change of the argument.
- **A call** reads the summary of the method that it calls, and gives each object of the summary the objects of the caller: the argument `k` is the
  objects of the value of `k` in the call, and the parts of `k` are each object that these objects reach. The call changes the objects of its
  changed part, and these can then hold each object that the arguments reach, and new objects. The result is a new object, or one of the objects of
  the second part.
- **Why the parts are an object of their own.** With one object for an argument and its parts, the first version gave two errors to conditions that
  only read. `add_zero!(copy(values))` changes a new array, but the copy holds the parts of `values`, which were `values` itself. And
  `add_list!(wrap(values))` adds an element to a new array that holds `values`, but a change of an argument changed each object that the argument
  reaches. With two objects, a method that changes only its argument changes only the objects of the value in the call. And `copy` of an array of
  numbers holds nothing, because its elements can hold no object.
- **A summary that the compiler does not know:** a method that has an error, or a cycle of questions without an answer, has an unknown summary, and
  so has each method that calls it. A condition that calls a method with an unknown summary gets no error from this rule, because the error of that
  method blocks it already.
- **The rule for a condition:** after the check of the types, the compiler makes the local facts of each condition, with the arguments of the method
  and the name of the result, and solves them with the summaries of the methods that the condition calls. A condition with an error of its own is not
  checked. Each step that can change an argument or the result, or that has an effect, gives an error at its node:

  ```
  a `requires` only reads, `push!` changes values
  a `requires` only reads, add_zero!(Vector{Int}) can change values
  a `provides` only reads, write_line(String) can have an effect outside of the program
  ```
- **A condition that reaches its own method.** The local facts of a method need the result types of the methods that it calls. When the condition of
  `b` calls `a`, `a` calls `b`, and `b` has no written result type, the questions of `b` wait for each other. `b` then gets the error
  "b(Vector{Int}) calls itself and has no written result type". The error is true: at level 2, `b` calls itself through its condition. A written
  result type ends the cycle. Before this step, the checker gave no error here, because the written type of `a` ended the cycle of the types.
- **No global values:** a constant of the language is a number, a `Bool` or a text. So a method can change only its arguments, the objects that it
  made, and the world outside of the program through C.
- **The checks of a body are not in the local facts.** The conditions only read, which this rule checks, so they add no step. And without them the
  local facts of a method never ask a summary, so they make no cycle through a condition.
- **The solver of a summary** keeps one solution for each reached method. A summary only grows, so each round continues the solutions of the round
  before. A round goes from the last reached method to the first one, because a method that the search reached later is often one that an earlier
  one calls. The arguments of all calls of a method are one array of its local facts.
- **The files:** [Summary.gl](../../compiler/Summary.gl) holds the two questions and the rule, in both programs. `read_number_field!` in
  [Field.gl](../../compiler/Field.gl) reads a number in the text of its reader, and makes no text of its own.

## 21. The results of step 4

- **The tests:** 37 files pass with 69,757 checks. New tests:
  - "a condition only reads" in [CheckerTest.jl](../../test/CheckerTest.jl), with 23 conditions. Each form of a write and of an effect in the language
    gives an error: `pop!`, `ccall` and `objectid` in the condition; `push!`, an assignment to an element, an assignment to a field, `GC.gc`,
    `fix_address!`, `free_address!`, `ccall` and `objectid` in a method that the condition calls; a write through the variable of a `for`, through a
    part that a result gives, and through a new array that holds an argument; a cycle of calls; and an argument after the 31st. Seven conditions get
    no error: five only write values that they or their methods made, one calls a cycle that only reads, and one calls a C function that the program
    declares pure. More checks: a `provides` that changes the result, a condition with an error of
    its own, a method with an error that blocks the condition, and a condition that reaches its own method.
  - "an edit that lets a function write reaches only the conditions that can call it" in [QuestionTest.jl](../../test/QuestionTest.jl). A new body
    of `get_count` that writes gives an error to `f` and to `k`, whose conditions reach it, and the compiler analyses only these three functions again.
    `g` and `h` call it outside of a condition, and keep their answers. A new body that writes no more makes the compiler analyse only `get_count`.
  - The random comparison of the questions compares the summary of each function too, after each random edit: 500 edits in QuestionTest.jl, and
    3,227,378 answers in the comparison `questions`, against 2,700,424 before. So the reach of an edit on the summaries, also with new cycles, has a
    random test. No random program has a condition that calls a method yet; the proof of step 6 has such programs.
- **The random comparisons:** 20 kinds, 8 rounds each, give no difference, except the difference of the readers with the seed 1007, which is in
  `main` (section 19).
- **The cost**, measured on the compiler as a program, in the compiler that runs in this process. The machine had other work, so a time varies by
  about 20 %.

  | | Time | Memory of the compiler |
  |---|---|---|
  | one check of all 1,339 definitions | 0.43 to 0.58 s | 1.0 GB |
  | the summary of each of the 942 functions, as if a condition called each one | 2.5 to 2.9 s | 1.6 GB |

  The first summary computes the local facts of each method that it reaches. `accepts_fewer_types` reaches the whole question system, so its
  summary takes 0.44 s. Each other summary takes 2 to 3 ms on average and 20 ms at most, and the largest one makes 1.8 MB. The local facts of all
  functions make 256 MB, because they run the checker of each function again. Only a method that a condition calls gets a summary, so a program
  without conditions has no cost. Step 6 measures the cost with the conditions of step 1 in the source of the compiler.
- **Four changes made the summaries cheaper,** from 4.65 s and 4.0 GB for the summaries of all functions to the numbers above: each round of the
  solver continues the solutions of the round before; a round goes from the last reached method to the first one; the arguments of all calls of a
  method are one array; and `read_number_field!` reads a number in the text of its reader. The compiler keeps all that a computation makes until its
  questions start again, and a number field made a text of its own before. This last change makes each read of an answer cheaper.
- **The seed** is made again: its code has 1,033,083 bytes, against 1,011,131 before.
- **Facts found:**
  - One object for an argument and its parts gave errors to two conditions that only read. An argument and its parts are now two objects
    ([section 20](#20-step-4-the-design-in-the-work)).
  - A condition that reaches its own method makes a cycle of questions when the method has no written result type, and the method gets the error
    that it calls itself ([section 20](#20-step-4-the-design-in-the-work)).
  - A test of [ExplanationTest.jl](../../test/ExplanationTest.jl) put a line after the first line of functions of the compiler. This breaks a signature
    of two lines, and the new functions moved such a function into its sample. The line now comes after the signature.

## 22. Step 5: the design in the work

These are proposals of the assistant, made when step 5 started. They follow sections 5, 6 and 8.

**The level in the text and in the tree.**

- **The form** is `requires(condition, level)` and `provides(condition, level)`, with the level 1 or 2 as a number. Another value is an error:
  "the level of a condition is 1 or 2".
- **The reader drops a level that is the default,** 1 for a `requires` and 2 for a `provides`. So `requires(x, 1)` is `requires(x)`, the printer never
  writes a default, and a part keeps one text for one meaning.
- **The level is a second child of the node,** a `NODE_INTEGER`, only when it is not the default. Each place that reads a condition reads the first
  child, so the binder, the checker, the uses, the summary and the reasons stay as they are. The part has the level in its text, so the store needs no
  new column and no new form.

**The level in the code.**

- **The compiler reads the level with `get_safety_level`:** the setting `safety level` through `ASK_SETTING`, with "0" for 0, "1" for 1, and each
  other text for 2. Only two places read it, and only for a method with a condition: `write_conditions!`, which writes only the checks that run, and
  `compute_copy`, which does not count the nodes of a condition that does not run. So a method at level 0 has the code and the copies of the same
  method without its conditions.
- **A check keeps the place of its condition in the part,** also when a condition before it does not run. So the reason names the right condition.

**The level of a request.**

- **The server in the language:** `test`, `run`, `start`, `build` and `explain` take `--safety <level>`. The request runs in a copy of its holder, and
  a level other than that of the process sets the input of the setting in the program of the copy, and updates the program. The copy writes no answer
  of the check, so the check of the branch stays at the level of the server.
- **The store keeps the readers of a setting.** Today it keeps the readers of each stored question, and a setting is not stored, because the
  settings of the process are a part of the hash of the compiler. Without its readers, an input of a setting in one request marks no stored answer. The
  setting itself stays out of the store.
- **`explain` takes the level too,** because traced code has the checks of its level, and a test that ended at level 1 must end at the same place when
  `explain` runs it again. Section 6 does not name `explain`.
- **The option can stand at each place after the command.** The server takes it out before it reads the other words. The client makes the path of
  the file of `build` whole as the third word that is not a part of the option.
- **An instance keeps its level:** one more word in the message that starts it and in its state. Each `evaluate` and `update` compiles at the level of
  the instance, and `instances` shows it.
- **The server in Julia refuses `--safety`,** as it refuses `build` and `start`: "only the server in the language takes `--safety`". It runs at the
  level of `GIULIA_SETTINGS`, so the comparisons of the two servers can compare the levels through the environment.

**The build.**

- **A build below level 2 runs the tests at its level first,** in a copy of the request, and its answer has their results in the field `tests`, in the
  form of the answer of `test`. The build writes its file also when a test does not pass.
- **An executable has a table of the conditions that its code checks,** at each level: for each one, the kind of its fault, its first number (the
  number of the slot in the table of the executable, with the place in the part), the reason with the names of the program of the build, and the name of
  the result. The list gets one more word, the size of the table, which stands after the source. A broken condition prints the reason, and for a
  `provides` with a value ", with share = 500", as the server does.
- **`giulia run` and a server of its own keep the numbers** in the reason of a broken condition. The run prints the fault in the client, which has no
  names, and section 6 does not ask for it. A later plan can let the request of the run put the names in.

**Stock Julia** takes the level as a second argument, and runs each condition, as section 8 says.

## 23. The results of step 5

- **The tests:** 37 files pass with 69,759 checks. New tests: "a request runs at its safety level" in [NewServerTest.jl](../../test/NewServerTest.jl),
  "an executable checks the conditions of its safety level, with their texts from the build" in [BuildTest.jl](../../test/BuildTest.jl), and rows for
  the level in [ReaderTest.jl](../../test/ReaderTest.jl) and [PrinterTest.jl](../../test/PrinterTest.jl).
- **The rows of [section 3](#3-an-example) for the levels 1 and 0** come from the real server. At level 1, `get_share(500, 100)` stops at the
  `requires`, and the wrong body gives 500, so the test fails. At level 0, `get_share(500, 100)` gives 500, and `get_share(5, 0)` stops with the
  division by zero. `explain` at level 0 ends at `div(part * 100, whole)`, and at level 2 at the `requires`.
- **A method without conditions has one key for the three levels.** `test --safety 1` after `test` compiles only `get_share`, `get_checked`, and the
  test that holds a copy of `get_checked`. `count_up` and its test compile at no level. In the compiler in Julia, a method at level 0 has the code of
  the same method without its conditions, also a caller that holds a copy of it.
- **An executable at level 1 has the texts of its conditions:** ``share-1: the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)` ``,
  also after a rename of `get_share`. The `provides` of level 2 does not run, so the run ends with "the exit code 500 is not from 0 to 255". The
  executable of the example has 66,017 bytes at level 2, 65,825 at level 1 and 65,761 at level 0.
- **The random comparisons:** 20 kinds, 8 rounds each, give no difference, except the known difference of the readers with the seed 1007, which
  `main` has too ([section 19](#19-the-results-of-step-3)). The random texts of the binder give a level to 30 % of their conditions, also the
  default one. The comparison of the questions has 3,231,287 answers.
- **The seed** is made again: its code has 1,041,403 bytes, against 1,033,083 before.
- **Facts found:**
  - The store kept the readers only of stored questions. A request that gave a setting another value then marked no stored answer, so it used the
    answers of level 2. The store now keeps the readers of a setting too, and a program at the level of a request refuses to write a check.
  - A stopped result is not kept ([section 5](#5-a-check)), so a second `test --safety 1` runs the stopped tests again, as at level 2.
  - A build at level 2 has one more function than at the levels 1 and 0: the description of the type of the result, which a broken `provides`
    with a name prints.
  - [InstanceTest.jl](../../test/InstanceTest.jl) starts the run process of an instance without the server, so its start message and its state
    got the word of the level.
  - The level of a random condition changed the random texts of [WholeTextTest.jl](../../test/WholeTextTest.jl). With 80 rounds of the seed 60,
    21 edits moved a definition to another group, and the test needs more than 25. The test now makes 120 rounds, which give 31, in 1.7 s.

### The merge of `main` after step 5

On 2026-12-20 the branch took `main` twice, up to `77e07f2`: the calls that select their method when the program runs, the values of step 2, and
the checks of the threads. The owner then said yes to the land and the push of step 5.

- **Decision 106 of the branch is now decision 113,** after the decisions 106 to 112 of `main`. The links in the documents name 113.
- **The writer of [SelectionCode.gl](../../compiler/SelectionCode.gl)** got the field of the places of the result conditions.
- **The tests:** 36 of 37 files pass, with 70,502 checks. `SeedTest` passes, but it ends after its limit of 60 s, as on `main`: alone it takes
  67.3 s on the branch and 68.2 s on `main`, because the seed of `main` grew. The seed of the branch has 1,511,291 bytes of code.
- **The random comparisons:** 17 of 20 kinds give no difference. The three others give the faults that `main` at `77e07f2` gives too:
  - `reader`: the known gap of seed 1007, and the same gap with seed 1004, because the random texts come from the source files: an operator that
    stands alone as a field of a struct.
  - `servers` and `store`: one round each. A new method `g(A)` calls the struct `f`, which also has the methods `f(Int)` and `f(C)`, and the
    server in the language checks it as if `f` had no method. Without the readers of a setting, the round gives the same difference. `main`
    gives a fault of the same part, a struct with its methods, in 32 rounds of `servers` and 2 differences in 32 rounds of `store`.
- **Facts found:** `load_question!` now searches the name of a question in the store only for a kind with readers in the store, and not for each
  part of the compiler.

## 24. Step 6: the design in the work

The design below is **a proposal** of the assistant, inside the approved step 6. Step 6 has four parts, each with a commit of its own.

**Part 1: the conditions in the source of the compiler.** Done: see [section 25](#25-the-results-of-step-6).

- [probe/conditions-of-50-methods.jl](../../probe/conditions-of-50-methods.jl) gets a third form, `--source <checkout>`. It writes each
  condition of the class `said` into the source of the checkout, as the first lines of the body of its method: `requires(text)`, or
  `provides(result -> text)`, with the level when it is not the default. It finds a method by the text of its first line at `a180eb9`, the
  source of step 1, and it puts the helpers of the probe at the end of their files.
- The compiler checks each condition by rule 2, in the compiler program and in the server program, because a file of `compiler/` belongs to
  both. A condition that it refuses in one of them goes out of the source. This plan names it, with the message.
- The compiler in Julia runs its source with the checks of the conditions. `CompilerInJulia` includes each file through
  `add_condition_checks`, which moves from [StockJulia.jl](../../test/StockJulia.jl) into the package. So at level 2 a broken condition stops
  the compiler in Julia, its machine code, the server in Julia, and the server in the language, which compiles the files of `compiler/` too.
- The machine code of the compiler keeps the reason of the machine, with the number of the slot. The fault run of part 3 finds the function of
  the slot. A reason with names in the server in Julia is not a part of this plan.

**Part 2: the proof.** Done: see [section 25](#25-the-results-of-step-6). A new kind `conditions` of [run-comparisons.jl](../../test/run-comparisons.jl) makes 100 edits in a round, so 100
rounds make the 10,000 edits of [section 11](#11-the-proof-and-the-measures). A round runs the server in the language, because only this
server takes `--safety`.

- `make_random_program` of [RandomProgram.jl](../../test/RandomProgram.jl) gets the keyword `condition_chance`, 0 by default, so the other
  comparisons draw the programs that they draw now. With it, a function gets a random `requires` and `provides`, which read its arguments and its
  result and call only the functions before it, sometimes with a level, also the default one.
- The edits: a new body that keeps the conditions, a new condition, a condition less, a new level, a new function as in the kind `proof`, a new
  name, a deletion and a merge.
- After each edit, the round asks `test --safety 2`, `--safety 1` and `--safety 0`, and checks the five things of section 11:
  1. At each level, the outcomes are those of a second server in the language with an empty store, at this level. **In the work:** the server in
     Julia takes no `--safety`, and it reads `GIULIA_SETTINGS` only when it makes its questions, so the empty store is a server in the language.
  2. At level 2, stock Julia gives each outcome, through `add_condition_checks`, and a run that a condition ends ends there at the same condition.
  3. A test that no condition ends at level 2 has the same outcome at the levels 1 and 0.
  4. The text that `show` gives, sent back with `set --whole`, changes no part.
  5. One edit in ten is a pair: one branch changes the body of a method with a condition, another branch changes a condition of the same method,
     and the merge of the two has no conflict and has both changes.

**Part 3: the faults.** Done: see [section 25](#25-the-results-of-step-6). `run-faults.jl random 2000` puts the faults into the compiler with its conditions. For each fault that a test finds, the
run reads the output of the test process: a broken condition there names a slot of the compiler. The report counts the faults that end at a
condition, and how many of these name the function with the fault, a function that calls it, or one that it calls, by the calls of the compiler
program. The count has no limit.

**Part 4: the measures** of section 11, in a new probe, `probe/condition-measures.jl`. **Done:** see section 25. Two limits did not hold. The owner
chose way 1 for measures 4 and 5, so their new limits hold.

1. **Measure 1:** the other plans also changed the compiler since step 1, so the measure takes each land of this plan alone: `bee758b` for
   steps 1 to 3, `3c1515b` for step 4 and `932e76e` for step 5. The machine code of the compiler before and after each land compiles the same
   source, 7 times each in turns, as count 3 of step 1 did. The sum of the three differences is the cost of this plan.
2. **Measures 2 and 3:** a method with `requires(0 <= a && a <= b)`, called in a loop by an executable, at level 2, against the same method with
   the comparisons as `if` and `error`; and the machine code of the method at level 0 against the method without the condition.
3. **Measure 4:** a program with 10,000 functions, of which 1,000 have a condition: `test`, then `test --safety 1`, so the code of both levels
   exists, and then the time of `test --safety 1` after one more `test`.
4. **Measure 5:** the executable of a program without conditions, before and after each land of this plan, as in measure 1.
5. **Measure 6:** the compile of the same source by the machine code of the compiler with its conditions, built at level 2 and at level 0.

## 25. The results of step 6

### Part 1: the conditions in the source of the compiler

- The form `--source` of the probe wrote 79 conditions into 45 methods in 21 files of `compiler/`, and 4 helpers. The compiler refused 6 conditions,
  which the list `LEFT_OUT` of the probe names:

  | Method | Condition | Why the compiler refuses it |
  |---|---|---|
  | `ask_layout` | `ask_tree(program, name).kind == NODE_STRUCT \|\| ...` | `ask_tree` can ask the method again, and the compiler then needs a written result type |
  | `compute_function` | `result != "" \|\| program.needed != 0 \|\| ask_tree(program, slot).kind != NODE_FUNCTION` | the same |
  | `change_uses!` | `!has_use_of(bound, index, from, is_field)` | `has_use_of` can change `bound` in both programs |
  | `sort_things` | `is_sorted_things(bound, result)` | `load_thing!` reads the store in the server program, so it can change `bound` there |
  | `remove_links!` | `length(load_thing!(bound, index).uses) == 0 && ...` | the same |
  | `add_links!` | `definition.tree.kind == NODE_FUNCTION_NAME \|\| load_thing!(bound, index).slot != 0` | the same |

- **Faults that part 1 found:**
  1. **The code of a `provides` held the long number of a struct.** The check of a `provides` puts the description of the type of the result into
     the code, and the description named a struct by the long number of its thing. Each store gives other long numbers, so two clones made other
     code for `parse_expression!` and `merge_things!`, and the seed had no fixed point: the seed test failed. An executable also showed the long
     number: `with share = ~iercpfqb38(500)`. Part 5.3 of the plan
     [a call selects its method when the program runs](../pending/a-call-selects-its-method-when-the-program-runs.md) solved the same fault on `main`
     ([decision 114](../../documentation/design/architecture-decisions.md#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)):
     the record holds the type number of the value, and each run process reads the name of the type beside its table. So the code holds no name,
     and a new name of a struct compiles nothing. The merge of `main` takes this design, in place of a fix of this branch that put the name that a
     person sees into the description, and which compiled again each method whose `provides` gives a value of a struct after a rename of it.
  2. **A `provides` with a result of a struct without fields gave no value.** The check made a record only for a type with data, so the reason had
     no `, with r = S2()`, which stock Julia gives. Now the record of such a type has only the type number. The proof of part 2 found this.
  3. **A `provides` of a method that gives `nothing` gave no value.** Stock Julia gives `, with result = nothing`. Now the record of such a method
     has the type number of `Nothing`. The test "a broken `provides` prints `nothing` and a struct without fields as stock Julia prints them" of
     [LanguageTest.jl](../../test/LanguageTest.jl) shows both. The merge of `main` found this, because the random programs of the proof give no
     `nothing` to a `provides` with a name.
  4. The test helper [JuliaReader.jl](../../test/JuliaReader.jl) had no node kinds for `requires` and `provides`, so the printer and the reader
     comparisons stopped at each text of the compiler with a condition.
  5. The test "a change without an effect in many functions of the compiler" put an array before the conditions of a method, where the compiler
     refuses a statement.
  6. The local Julia 1.14 warns at the precompile when one statement makes two `include` calls with a `mapexpr`: `_record_include_mapexpr!` of
     `base/loading.jl` reads its table in the world of the statement. `CompilerInJulia` runs each `include` in the newest world. The fault is in
     Julia, and is not a part of this plan.
- Reader seed 1005 has a difference of the kind of the known seeds 1004 and 1007: the reader refuses `function get_last_number(node::Node)::` with
  a type on the next line, which Julia reads. The random text comes from the source of the compiler, which has other bytes now.
- **The checks of part 1**, with the new seed: the 38 test files pass, with 70,498 checks. 8 rounds of each of the 20 other comparisons give no
  difference, except `reader` at the seeds 1004, 1005 and 1007, and `servers` and `store` at the seed 1003. The code of `main` at `d8cb361` gives
  the same difference at the seed 1003: the server in the language checks `f₂₃(k₂₇)` in a `provides` as the call of a struct with 3 fields, and
  the server in Julia as the call of a method. It is the known fault of `main` of a struct with methods.

### Part 2: the proof

- **In the work:**
  - A random condition has two to four parts joined by `||`. With one or two parts, all tests of a program stopped at a condition after about 50
    edits, so the proof tested little.
  - Property 2 compares the text of a condition after Julia parses it: stock Julia prints `100 * a2` as `100a2`, and the language prints
    `100 * a2`.
  - `add_condition_checks` prints the value of a broken `provides` in the module of its method, so stock Julia shows `S1(-102, false)` as the
    language does, and not `Main.Program.S1(-102, false)`.
  - The pair of property 5 starts from the branch whose program the round read, because the two branches can have other conditions.
  - The checker adds the type `String` of the reason of a condition to its checks. The helpers that take the functions of a program skip it.
  - An edit makes no new test of a function that calls a deleted or renamed one, because stock Julia can not give its result.
- **The result:** `run-comparisons.jl conditions 100 --processes 3 --limit 600 --memory 7000` gave no difference in 100 rounds, 1,112 s:

  | Count | Value |
  |---|---|
  | edits | 10,000, of which the server refused 430 |
  | outcomes of tests, each at the three levels | 221,189 |
  | at level 2: passed, failed, stopped at a condition, no end | 69,940, 32,251, 118,998, 0 |
  | outcomes at level 0 that differ from level 2 | 118,998: exactly the tests that a condition stopped at level 2 |
  | pairs of a new body and a new condition, merged without a conflict | 778 |

  So the five things of section 11 hold in each of the 10,000 edits.

### The merge of `main`

`main` at `638df2b` merged into the branch as `a438772`, with the design of decision 114 and the faults 2 and 3 of part 1 in its form, and a
new seed. The checks of the merged code:

- the 39 test files pass, with 70,579 checks;
- the proof of part 2 again: 100 rounds, no difference, 1,355 s, with the same counts as before the merge;
- 8 rounds of each of the 20 other comparisons: no difference, except `reader` at the seeds 1004 and 1007, and `servers` and `store` at the seed
  1003. `main` at `638df2b` gives the same difference at the seed 1003 in both.

### The second merge of `main`

`main` at `20596cc` merged into the branch as `df939f7`, with part 5.4 of the plan
[a call selects its method when the program runs](../pending/a-call-selects-its-method-when-the-program-runs.md) and step 3 of the plan of the
values: default values and keywords. `main` took decision 115, so the decision of this plan is 116. The checks of the merged code found one
fault:

- **The lexer went past the end of the text.** A text or a letter in quotes that ends with `\` as the last byte moved the place of the lexer two
  bytes past the end. The `provides` of `skip_quoted!` stopped the reader there, in `reader` at the seed 1006: the random texts come from the
  source of the compiler, which the merge changed. `main` has the same fault without a stop. Now the lexer steps over the byte after a `\` only
  when it exists, and the test "a `\` as the last byte of the text leaves a text or a letter in quotes without an end" of
  [ReaderTest.jl](../../test/ReaderTest.jl) shows it.

The checks after the fix, with a new seed:

- the 39 test files pass, with 70,618 checks. The count changes from one run to the next: a second run gave 70,625, with other counts in
  `InstanceTest` and `NewServerTest`;
- the proof of part 2: 100 rounds, no difference, 1,182 s, with the same counts as before;
- 8 rounds of each of the 20 other comparisons: no difference, except `reader` at the seed 1007, and `servers` and `store` at the seed 1003.
  `main` at `20596cc` gives the same difference at the seed 1003 in both.

### Part 3: the faults

`run-faults.jl random 2000 --processes 8 -- LanguageTest CheckerTest CodeTest ReaderTest PrinterTest BinderTest MergeTest` ran on the merged code
`a438772`, in 12,694 s. The check of the free memory let 6 processes run at the same time. The exit code is 1, because the run missed faults.

- 1,734 different faults: 1,186 found, 548 missed. With each of the 548 missed faults, the seven test files pass. These faults are not a part of this plan.

  | Test file | Found | Failed | Over the memory limit | Over the time limit | Signal 11 |
  |---|---|---|---|---|---|
  | `LanguageTest` | 623 | 597 | 11 | 15 | 0 |
  | `CheckerTest` | 89 | 79 | 3 | 7 | 0 |
  | `CodeTest` | 97 | 91 | 3 | 2 | 1 |
  | `ReaderTest` | 93 | 90 | 0 | 3 | 0 |
  | `PrinterTest` | 65 | 64 | 1 | 0 | 0 |
  | `BinderTest` | 165 | 160 | 4 | 1 | 0 |
  | `MergeTest` | 54 | 54 | 0 | 0 | 0 |

- **39 of the 1,186 found faults end at a condition of the compiler: 3.3 %.** Where the broken condition is, by the calls of the compiler program:

  | Where the broken condition is | Faults |
  |---|---|
  | in the function with the fault | 25 |
  | in a function that calls it | 6 |
  | in a function that it calls | 1 |
  | in another function: not the function with the fault, and no direct call between the two | 7 |

  So in 32 of the 39 faults, the reason names the function with the fault or a function next to it. Only 45 methods of the compiler have a
  condition, so this count shows what a few conditions give, and not what a source with many conditions gives. The run does not show whether
  a test also finds a fault without its condition: the gain is the place that the reason names, not a fault that only a condition finds.

### Part 4: the measures

The probe [condition-measures.jl](../../probe/condition-measures.jl) runs the measures whose numbers it gets, or all six. Measures 1 and 6 run each
process on two fixed cores, in turns, two rounds of 7 compiles each, and give the median of each round. Measure 2 runs each executable 7 times in
turns.

| | Measure | Limit | Result | Holds |
|---|---|---|---|---|
| 1 | the compile of the compiler, before and after each land | 2 % slower | -1.1 % for the part in the machine code of the compiler, -1.2 % for the whole compile with LLVM: the sum of the three lands | yes |
| 2 | 200,000,000 calls of a method with `requires(0 <= part && part <= whole)` at level 2 | the time with `if` and `error` | 0.285 s against 0.2857 s: -0.2 %. Without a check: 0.2515 s | yes |
| 3 | the same executable at level 0 | the bytes of the method without the condition | the same 152,225 bytes | yes |
| 4 | `test --safety 1` after `test`, 10,000 functions of which 1,000 have a condition | 0.2 ms for each method with a condition: 200 ms. It was 50 ms | 149 ms | yes, with the limit that the owner chose |
| 5 | the executable of a program without conditions | 12,300 bytes more than before this plan, fixed. It was 300 bytes | 12,288 bytes more, all from steps 1 to 3 | yes, with the limit that the owner chose |
| 6 | the compile of the compiler with its 79 conditions, at level 2 against level 0 | 3 % slower | 0.3 % for the part in the machine code of the compiler, 0.6 % for the whole compile | yes |

- **Measure 1** for each land, the medians of the two rounds before against after:

  | Land | Part in the machine code of the compiler | Whole compile |
  |---|---|---|
  | steps 1 to 3, `83e1033` against `bee758b` | 0.418 s, 0.4159 s against 0.4163 s, 0.4156 s: -0.2 % | 4.5684 s, 4.5512 s against 4.5623 s, 4.5703 s: 0.1 % |
  | step 4, `9a8d438` against `3c1515b` | 0.4591 s, 0.4484 s against 0.4555 s, 0.442 s: -1.1 % | 5.1273 s, 4.8526 s against 5.0258 s, 4.8252 s: -1.3 % |
  | step 5, `bc860a5` against `932e76e` | 0.58 s, 0.5788 s against 0.5795 s, 0.5821 s: 0.2 % | 7.0579 s, 7.0484 s against 7.0459 s, 7.0606 s: 0.0 % |

  The two rounds of one machine code differ by up to 2.4 % in the part of the compiler and by up to 5.7 % in the whole compile, so no land has a
  cost that the measure can show.
- **Measure 2:** the loop takes the bounds from the count of its arguments, so LLVM can not prove `part <= whole` and keeps the check. With the
  bounds as constants, LLVM removed the check in both executables, and the measure showed nothing. The check costs 13 % of this small loop, and
  `requires` costs the same as `if` and `error`.
- **Measure 4: the cause.** A request at another level runs in a copy of its holder, which sets the level, updates the program and keeps no answer,
  as section 22 says. So each `test --safety 1` answers again each question that reads the level: the code of each method with a condition. The
  machine code exists, so no compile of LLVM runs. The same program without conditions shows it:

  | Program | `test --safety 1` after `test` | `test` after `test` |
  |---|---|---|
  | 10,000 functions, 1,000 with a condition | 149 ms, 140 ms to 150 ms | 34 ms, 32 ms to 38 ms |
  | 10,000 functions, no condition | 37 ms, 33 ms to 38 ms | 35 ms, 32 ms to 38 ms |

  The change of level costs about 112 µs for each method with a condition, in each request at a level other than that of the server. The ways:
  1. Keep this cost, and give the limit as 0.2 ms for each method with a condition. A request at another level is rare: a build for a user, or a
     measure of speed.
  2. The copy writes its answers into the store, under the value of the level that they read. Then only the first request at a level pays. This is
     a new mechanism: step 5 keeps the setting out of the store, because the settings of the process are a part of the hash of the compiler.

  **Decision of the owner, 2026-12-20: way 1.** The limit of measure 4 in section 11 is now 0.2 ms for each method with a condition, and 149 ms
  holds.
- **Measure 5: the cause.** Steps 1 to 3 put the value of a broken `provides` into the reason of the fault. In an executable, `get_fault_reason`
  calls `print_value` of [Print.c](../../runtime/Print.c). The small run process of an executable is linked one time, when `giulia` is built, and the
  linker keeps the code that `run_executable` reaches. So each executable has the printer of values, also when its program has no condition. The
  sections grew by 13,266 bytes: `.text` by 5,280 and `.rodata` by 6,426, of which the table `printable_ranges` has 5,912. The file grew by three
  pages of 4,096 bytes. Steps 4 and 5 added 0 bytes. The cost is fixed: it does not grow with the program. The ways:
  1. Keep this cost, and give the limit as 12,300 bytes, fixed. The value in the reason is a part of the design of step 3.
  2. An executable gives the reason without the value. The server and `giulia run` keep the value. The executable then shows less than the run of
     the same program in the server, and the test "the reason has the name of the struct" of [BuildTest.jl](../../test/BuildTest.jl) changes.
  3. `giulia` holds two small run processes, with and without the printer, and a build takes the one without when no check of its level gives a
     value. This is a new mechanism.

  **Decision of the owner, 2026-12-20: way 1.** The limit of measure 5 in section 11 is now a fixed 12,300 bytes, and 12,288 bytes holds.
