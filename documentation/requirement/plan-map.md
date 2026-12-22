# The map of the plans

> **Kind:** what · **For:** user, developer · **Status:** current · **Stands on:** [delivery-roadmap.md](delivery-roadmap.md), [the-roadmap.md](../../plan/pending/the-roadmap.md)

This document shows how far each plan is, which steps are in work, which steps can start now, and which step needs which other step. It has the
state of 2026-12-22, 15:06. [The state of the plans](delivery-roadmap.md) says what each plan gave, and a plan holds its steps and its reasons.

The 25 open plans in [plan/pending/](../../plan/pending/) have 150 steps: 49 are done and on `main`, and 101 are open. The port of the editor is a
plan of another repository, with 6 more steps. The 8 plans in [plan/done/](../../plan/done/) are not in the pictures.

## The progress of each plan

![One row for each plan, with its steps from left to right](../design/diagrams/plan-map-progress.svg)

Green is done, blue is in work, yellow can start now, pink waits for the owner, and gray waits for the step before it or for another plan. The
picture does not show which other plan.

## What can start now

Nobody works on these steps, and they wait for no other step:

| Step | Plan |
| --- | --- |
| part 2 of the converter, which puts each definition of the editor that Giulia accepts into a store. Part 1, the report, is done: Giulia accepts 16.1 % of the methods of the editor today | [the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md), step 1 |
| the two kinds of tables of a store: those that never change, and those that the system computes again | [a store takes a new version of Giulia](../../plan/pending/a-store-takes-a-new-version-of-giulia.md), step 1 |
| the key of a test result: without the processor, with a rule for C functions that take or give a float | [the test results go with a version](../../plan/pending/the-test-results-go-with-a-version.md), step 3 |
| the probe that gives one program to stores with other random numbers, and finds each answer that differs | [the compiler names all](../../plan/pending/the-compiler-names-all-and-never-picks-one.md), step 1 |
| methods of a program for brackets and operations, such as `c[]` and an own `==` | [an operation is a call of a function](../../plan/pending/an-operation-is-a-call-of-a-function.md), step 2 |
| calls with keywords that select their method when the program runs, and `invoke` | [an operation is a call of a function](../../plan/pending/an-operation-is-a-call-of-a-function.md), step 3 |
| two kinds of numbers in one operation, such as `1.5 + 1`, and a number that converts at a place with a type | [an operation is a call of a function](../../plan/pending/an-operation-is-a-call-of-a-function.md), step 4 |

Each other step is in work, or it waits for another step or for a decision of the owner.

Most other steps wait for the closures and the type parameters, which are steps 3 and 4 of plan B, and for the exceptions, which are step 3 of plan C.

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

## After the JSON editor

![The proofs, the macros, the executables and the rest of the port](../design/diagrams/plan-map-after-json.svg)

The owner put the proofs of the language plans and the macros after the JSON editor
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

![The compiler, the holder, the system without Julia, and the tools](../design/diagrams/plan-map-own-program.svg)

| Name | Plan |
| --- | --- |
| Compiler | [the compiler compiles itself](../../plan/pending/the-compiler-compiles-itself.md). One point of its step 6 is open: the documents make the server in the language the one that agents use. The owner decided on 2026-12-22 that it does not wait for the limits that do not hold. |
| Holder | [a holder keeps the program of a branch](../../plan/pending/a-holder-keeps-the-program-of-a-branch.md) |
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

![The facts of a method, the restrictions, the same answers in each store, the measures, and the short tests](../design/diagrams/plan-map-quality.svg)

These plans are outside of the roadmap.

| Name | Plan |
| --- | --- |
| Facts | [the summary of a method holds its facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md) |
| Restrictions | [a function keeps a set of restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md) |
| Same answers | [the compiler names all, and never picks one](../../plan/pending/the-compiler-names-all-and-never-picks-one.md) |
| Measures | [the system is as good as Julia, and a guard keeps each gain](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) |
| Short tests | [the tests stay short, and GitHub does the heavy work](../../plan/pending/the-tests-stay-short-and-github-does-the-heavy-work.md) |

## The work on branches

Each branch has a worktree of its own on the computer of the owner, and none is on GitHub. The plan files of the branches have more than
those of `main`.

| Branch | Step | State |
| --- | --- | --- |
| `open-types-proof` | B2, part 6 | The random programs of the language and the programs with tests have open types. The merge with `main` is in work, and its comparisons run. The owner decided on 2026-12-22 that the branch lands without the rows of the real server and the limits, which are parts 6.3 and 6.4. They come later, on a branch of their own. |
| `closures` | B3 | Part 1 of 5 is on `main`: the text of closures, of local functions and of functions as values. Part 2, which gives them their code, starts from the branch `open-types-proof`. |
| `full-stack` | C3 | Parts 1 and 2 are on `main`: `try`, `catch`, `finally` and `throw`, and an exception for each fault of Julia and for a broken condition. Part 3, in which a full stack throws a `StackOverflowError`, is built, and its last tests wait for free processors. |
| `loop-measure`, `facts` | Facts 4 | Done: a condition calls only methods that end, and a method in a cycle of calls, or a `while`, declares a measure. The owner approved the land, and the last tests run. |
| `measures` | Measures 5 | Steps 1 to 4 and the guard of step 5 are on `main`. The proof of step 5 is open. |
| `short-comparisons` | Short tests 5 | Built: each random comparison has the count of a short run and the count of a night. The owner approved the land, and the last tests run. Of step 2, only the runs on a quiet machine are open; they run in the night of 2026-12-22. |
| `agent-tasks` | Tools 7, part 4 | 60 runs of agents in a small program are done. All runs solved their task, and the tools cost a little more than text files there. The comparison in a program of about 45 times the size is ready, and a trial with 4 runs worked. Its 100 runs wait for the owner. |
| `live-copy` | Live copy 3 | Built: an instance and its copy change places, with the command `exchange-instances`. The last tests wait for free processors. The proposals 22 to 25 and the land wait for the owner. |
| `common-program` | Team 1 | Started: the probe of git after a crash, of tests with two outcomes, and of the time of a move. |
| `c-memory` | Window 3 | In work: `unsafe_load`, `unsafe_store!` and `unsafe_string`, and the plain structs. The measures are open. |
| `small-merge` | Small merge 2 | Built: `giulia merge alice main --only wrap`, with an origin for each definition. The merge with `main` is in work. |
| `test-again` | Results 2 | Built: `giulia test main --again`. The last comparisons run before the land. |
| `server-of-the-agents` | Compiler 6 | Started: the documents make the server in the language the one that agents use. |
| `holder-proof` | Holder 5 | Started: the proof and the measures of the holder. |
| `night-run` | Short tests 6 | Started: GitHub runs the random comparisons and the faults each night. |
| `stopped-request` | no step | Started: two faults that stop a request, after which the store refuses each later edit. The converter of the editor found them. |

## How to change the map

Each picture is a file of Graphviz in [design/diagrams/](../design/diagrams/), whose name starts with `plan-map`. Each step is one line there, in
the block of its state. A step is in `plan-map-progress.dot` and in the picture that shows what it needs. When the state of a step changes:

1. Move its line into another block in both files.
2. When the step is done, change the number of the done steps in `plan-map-progress.dot` and in `plan-map.dot`.
3. Make the pictures again with `sh documentation/design/diagrams/build.sh`.
4. Change the time at the start of this document.
