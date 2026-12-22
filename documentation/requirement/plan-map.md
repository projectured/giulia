# The map of the plans

> **Kind:** what · **For:** user, developer · **Status:** current · **Stands on:** [delivery-roadmap.md](delivery-roadmap.md), [the-roadmap.md](../../plan/pending/the-roadmap.md)

This document shows how far each plan is, which steps are in work, which steps can start now, and which step needs which other step. It has the
state of 2026-12-22, 22:43. [The state of the plans](delivery-roadmap.md) says what each plan gave, and a plan holds its steps and its reasons.

The 26 open plans in [plan/pending/](../../plan/pending/) have 151 steps: 49 are done and on `main`, and 102 are open. The port of the editor is a
plan of another repository, with 6 more steps. The 10 plans in [plan/done/](../../plan/done/) are not in the pictures.

## The progress of each plan

![One row for each plan, with its steps from left to right](../design/diagrams/plan-map-progress.svg)

Green is done, blue is in work, yellow can start now, pink waits for the owner, and gray waits for the step before it or for another plan. The
picture does not show which other plan.

## What can start now

Nobody works on these steps, and they wait for no other step:

| Step | Plan |
| --- | --- |
| the probe that gives one program to stores with other random numbers, and finds each answer that differs | [the compiler names all](../../plan/pending/the-compiler-names-all-and-never-picks-one.md), step 1 |
| the first item of a list goes away with `popfirst!`, in the same time for each length | [a struct is a function, and a list drops its first item](../../plan/pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md), step 1 |

Each other step is in work, or it waits for another step or for a decision of the owner.

Most other steps wait for the closures and the type parameters, which are steps 3 and 4 of plan B, and for the exceptions, which are step 3 of plan C.
The scoped values, part 2 of step 4 of plan C, wait only for part 2 of the closures.

## How to read the pictures

The first picture has one row for each plan. The other pictures show what a step needs: an arrow goes from a step to a step that needs it, and a
dashed arrow is an order that the owner or a plan chose, and not a need. The colors are the same in all pictures.

| Box | The step |
| --- | --- |
| green | is done, and on `main` |
| light green with a dashed line | is done only on a branch |
| blue, "in work" | is in work on a branch |
| yellow, "can start now" | waits for nothing, and nobody works on it |
| pink, "waits for the owner" | waits for a decision of the owner |
| gray | waits for the steps that its arrows come from |
| white with gray text | is in another picture |

## All plans and stages

![The plans and the stages of the roadmap, with what each one needs](../design/diagrams/plan-map.svg)

The stages are those of [the roadmap](../../plan/pending/the-roadmap.md#6-the-stages).

## The language, up to the JSON editor

![The steps of the language plans up to the JSON editor](../design/diagrams/plan-map-language.svg)

| Name | Plan |
| --- | --- |
| B | [a call selects its method when the program runs](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) |
| C | [the program gets its memory back](../../plan/pending/the-program-gets-its-memory-back.md) |
| A | [the language gets the values of Julia](../../plan/pending/the-language-gets-the-values-of-julia.md) |
| D | [a field is found by its name](../../plan/pending/a-field-is-found-by-its-name.md) |
| Operations | [an operation is a call of a function](../../plan/pending/an-operation-is-a-call-of-a-function.md) |
| Port | [the editor moves to Giulia](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md). Its step 2 is the language plans themselves, so it has no box. |
| Window | [a program opens a window](../../plan/pending/a-program-opens-a-window.md) |
| Print | [a program prints values and reads numbers](../../plan/pending/a-program-prints-values-and-reads-numbers.md) |
| First item, Struct as a function | [a struct is a function, and a list drops its first item](../../plan/pending/a-struct-is-a-function-and-a-list-drops-its-first-item.md) |

## After the JSON editor

![The proofs, the macros, the executables and the rest of the port](../design/diagrams/plan-map-after-json.svg)

The owner put the proofs of the language plans, the exact codes of the tests and the macros after the JSON editor
([the order of the language plans](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md#16-the-order-of-the-language-plans)).

| Name | Plan |
| --- | --- |
| Macros | [the macros are a program of their own](../../plan/pending/the-macros-are-a-program-of-their-own.md) |
| Executables | [a program becomes an executable](../../plan/pending/a-program-becomes-an-executable.md) |

## A live program

![The tasks, the update and the copy of a live program, and stage 6 of the roadmap](../design/diagrams/plan-map-live-program.svg)

| Name | Plan |
| --- | --- |
| E | [a program has tasks, files and processes](../../plan/pending/a-program-has-tasks-files-and-processes.md) |
| Update | [a live program takes a changed struct](../../plan/pending/a-live-program-takes-a-changed-struct.md) |
| Live copy | [an agent works on a copy of a live program](../../plan/pending/an-agent-works-on-a-copy-of-a-live-program.md) |

## The system becomes its own program

![The compiler, the system without Julia, and the tools](../design/diagrams/plan-map-own-program.svg)

| Name | Plan |
| --- | --- |
| Compiler | [the compiler compiles itself](../../plan/pending/the-compiler-compiles-itself.md). Step 6 is done: agents use the server in the language, and its limits of time that do not hold stay goals. |
| No Julia | [the system needs no Julia](../../plan/pending/the-system-needs-no-julia.md) |
| Tools | [the tools of an agent are functions](../../plan/pending/the-tools-of-an-agent-are-functions.md). The first comparison is done on a branch: 60 runs of agents in a small program. The owner approved the design of the comparison in a large program, and it is in work. |

## Two stores

![A new version of a store, the copy between two stores, the small merge, the common program of a team, and the test results](../design/diagrams/plan-map-two-stores.svg)

| Name | Plan |
| --- | --- |
| New version | [a store takes a new version of Giulia](../../plan/pending/a-store-takes-a-new-version-of-giulia.md). It serves each store, and the copy needs its rules first. |
| Copy | [a store copies the versions of another store](../../plan/pending/a-store-copies-the-versions-of-another-store.md) |
| Small merge | [a merge brings single definitions](../../plan/pending/a-merge-brings-single-definitions.md) |
| Team | [a team has a common program](../../plan/pending/a-team-has-a-common-program.md) |
| Results | [the test results go with a version](../../plan/pending/the-test-results-go-with-a-version.md) |

## Facts, measures and tests

![The facts of a method, the restrictions, the same answers in each store, the measures, and the tests of a land on GitHub](../design/diagrams/plan-map-quality.svg)

These plans are outside of the roadmap.

| Name | Plan |
| --- | --- |
| Facts | [the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md) |
| Restrictions | [a function keeps a set of restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md) |
| Same answers | [the compiler names all, and never picks one](../../plan/pending/the-compiler-names-all-and-never-picks-one.md) |
| Measures | [the system is as good as Julia, and a guard keeps each gain](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) |
| Land on GitHub | [the tests of a land run on GitHub](../../plan/pending/the-tests-of-a-land-run-on-github.md) |

## The work on branches

Each branch has a worktree of its own on the computer of the owner, and none is on GitHub. The plan files of the branches have more than
those of `main`.

| Branch | Step | State |
| --- | --- | --- |
| `rows-of-an-edit` | B2, parts 6.3 and 6.4 | Part 6.3 is done: the edits of a program with selections in the real server. Part 6.4, the limits of the selection, needs a quiet machine and is planned for 2026-12-23. |
| `closures`, `closures-shared` | B3 | Part 1 of 5 is on `main`: the text of closures, of local functions and of functions as values. Parts 2 to 4 are done on the branches: their code, the variables that closures share with local functions, and closures in an instance, in a request and in a report. Part 5, the proof, comes after the JSON editor. |
| `type-parameters` | B4, part 1 of 6 | Part 1 is done: the text of the type parameters, such as `struct Box{T}`, `where` and `Box{Int}(3)`. It lands after the closures. Part 2, the exact types and their code, is next. |
| `plain-tuples` | A2, part 6.1 | Done: tuples with a known number of parts, such as `(a, b)` and `a, b = get_pair()`. It lands after the closures. |
| on `main`, in the folder `probe/` | A5, part 2 of 3 | The first half is done: 40 functions for arrays, for functions that take a function, and for the order. They give the same results as those of Julia, in Julia itself. The second half, the same comparison in Giulia, waits for the closures, the type parameters and the ranges. |
| `open-fields` | D2 | In work: `x.a` where only the run knows the type of `x`. |
| `small-forms` | A4, part 1 of 5 | Done: the small forms, such as `Item[a, b]`, `items[end]` and a loop with a step, and the types above the types of the language, such as `Integer` and `AbstractString`. It lands after the type parameters. |
| in the repository of the editor | Port 1, part 3 of 3 | Built: a workflow of GitHub runs the converter each night, runs the tests that can run in both languages, and compares its report with that of the run before. The part is done after seven good days in a row, on 2026-12-29 at the earliest. Parts 1 and 2 are on `main` there: 7,650 of 36,381 definitions are in the store. |
| `weak-references` | C4 | Part 1 of 5 is done: `WeakRef(x)` and `@noinline`. It lands after the closures. |
| `waiting-calls` | C3 | Parts 1 to 3 are on `main`: `try`, `catch`, `finally` and `throw`, an exception for each fault of Julia and for a broken condition, and a `StackOverflowError` for a full stack. Part 4, the list of the calls that waited, is done on the branch. |
| `own-operations` | Operations 2 | In work: a program writes methods of the functions and operators of the language for its own structs, such as `c[]` and an own `==`. |
| `keyword-calls` | Operations 3 | Done: calls with keywords that select their method when the program runs, and `invoke`. |
| `measures` | Measures 5 | Steps 1 to 4 and the guard of step 5 are on `main`. The proof of step 5 is in work: ten changes with a known cost, which the guard must find. |
| `land-command` | Land on GitHub 2 | In work: the command that brings a branch into the land queue. Step 1 is on `main`: GitHub tests each branch `queue/*` in three parts, 4 to 5 minutes from the push to the result, in place of 6 to 9. |
| `restrictions` | Restrictions 1 | Part 1 of 4, the probe, is on `main`. Parts 2 and 3 are done on the branch: the text and the store, and the rule with its errors. Part 4, the proof with random programs, is in work. |
| `allocation-facts` | Facts 7 | In work: a summary says whether a call makes a value, and whether something keeps an argument. Each step that makes a value has an object of its own. The owner approved this design. |
| `agent-tasks` | Tools 7, part 4 | Done on the branch: 60 runs of agents in a small program, and 100 runs in a program of about 45 times the size. All runs solved their task. In the large program, a run with the tools takes 42 % of the time of a run with text files, and the agent reads 21 % more text. The land needs the word of the owner. |
| `live-copy` | Live copy 3 | Done: an instance and its copy change places, with the command `exchange-instances`. The owner approved the proposals 22 to 25. The land is open. |
| `c-memory` | Window 3 | Done: `unsafe_load`, `unsafe_store!` and `unsafe_string`, and the plain structs. The last tests run before the land. |
| `output-of-a-test` | Print 1 | Done: the answer of a test process leaves the standard output, so a test that writes there does not break the results of the other tests. |
| `result-key` | Results 3 | Done: the key of a test result holds no processor, and a rule covers the C functions that take or give a float. |
| `two-kinds-of-tables` | New version 1 | Done: the tables that never change, and the tables that the system computes again. |
| `git-branch-follows` | Team 2 | In work: a git branch follows a branch of the store, so a person can read each state of the program as files. It is built on `two-kinds-of-tables` and lands after it. |
| `small-merge-answer` | Small merge 3 | Done: the answer names what is missing, and the options `--with-used`, `--replace` and `--known`. |
| `compiler-tests` | No Julia 4 | In work: the tests of the compiler become a program of Giulia in the branch `tests` of the store. Part 1 of 7 is done, the tests of the reader. |
| `stopped-request`, `answer-before-store` | no step | Built: two faults that stop a request, after which the store refuses each later edit. The converter of the editor found them. |

## How to change the map

Each picture is a file of Graphviz in [design/diagrams/](../design/diagrams/), whose name starts with `plan-map`. Each step is one line there, in
the block of its state. A step is in `plan-map-progress.dot` and in the picture that shows what it needs. When the state of a step changes:

1. Move its line into another block in both files.
2. When the step is done, change the number of the done steps in `plan-map-progress.dot` and in `plan-map.dot`.
3. Make the pictures again with `sh documentation/design/diagrams/build.sh`.
4. Change the time at the start of this document.
