# The report of a fault

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [architecture-decisions.md](../../design/architecture-decisions.md)

A test that fails says only that it fails. The report says which call gives another value than before, so an agent does not search
([decision 8](../../design/architecture-decisions.md#8-the-fault-report-runs-the-test-again),
[decision 38](../../design/architecture-decisions.md#38-two-runs-go-side-by-side-and-only-the-calls-of-changed-functions-are-compared)).

## What the report holds

`giulia explain <branch> <test>` says why a test does not pass:

```json
{"test": "test_advance()", "outcome": "failed", "passed_in": 2,
 "first_difference": {"call": "wrap(7)", "place": "result", "before": "7", "now": "0",
                      "callers": [{"call": "advance(State(5, 2))", "expression": "wrap(state.position + state.speed)"},
                                  {"call": "test_advance()", "expression": "advance(State(5, 2))"}]}}
```

| Field | What it says |
| --- | --- |
| `passed_in` | the number of the last program of the branch where the test passed, or `null` |
| `first_difference` | the first call that gives something else than in that program. `place` is `result`, or a way such as `table.counts[2]` from an argument. |
| `callers` | the calls that wait for it, the innermost one first, with the expression that each one computes. The list ends after some calls, and `more_callers` is the number of the others. |
| `ended` | where the run ended, when it gave no result, with the reason. A fault in a condition names this condition. |
| `last_calls` | the calls of the test itself with their results, when no call in the test differs or the test never passed |
| `note` | why there is no difference, such as a C function that can give something else each time |

## How the report is made

The server finds the last program where the test passed in the history of the branch. It uses the kept results, and it runs the test where
there is none. Then the process `giulia compare-test-runs` runs the test in both programs side by side. Each run has a stack, a program
table and memory of its own.

```
     the last program where the test passed          the program of now
     ───────────────────────────────────────         ──────────────────
     normal code                                     normal code
     a call of a changed function starts     <──>    the same call starts: are the arguments equal?
       traced code                                     traced code
     the call ends                           <──>    the call ends: are the result and the written places equal?
```

- **Traced code** is code that tells the process the start and the end of each call, each place that it writes, and the number of the
  expression that it computes. It holds no copy of a small function. The compiler makes it only for a report. When the test gave `false`,
  only the changed functions, those that call them and those that they call need it. A run that gives no result can end in each
  function, so then each function that ran needs it.
- **Two tables.** The functions outside of the changed calls use normal code. A changed call and all calls in it use traced code.
  Their memory comes from a region of its own, so all other objects have the same place in both runs.
- **Partners.** An object of a changed call gets a partner in the other run when the comparison reaches it for the first time.
- **When two runs do not do the same**, each one goes on to the end of the innermost common call. If this call gives the same, the
  difference has no effect.
- **The second pass** uses all traced code, stops at the call that the first pass found, and writes down the calls that wait there.
- **A run without an end** stops when it uses much more time or memory than the old run until the same call.

## The bounds of a traced run

| Bound | Value |
| --- | --- |
| the stack of each of the two runs | 64 MB, because traced code has larger frames |
| the time of a run | 20 times the time of the old run until the same call, and 120 s for the whole process |
| the search of the server for the last program where the test passed | at most 2 s in the server in the language |
| the callers in the report | the 10 innermost ones; `more_callers` counts the others |
| the calls of the test itself in `last_calls` | the last 10 |

[TracedRun.c](../../../runtime/TracedRun.c) has the constants.

## The files

| File | What it does |
| --- | --- |
| [TracedRun.c](../../../runtime/TracedRun.c), [TracedRun.h](../../../runtime/TracedRun.h) | the two runs, each with a stack, a program table and memory of its own, the switch between them at the start and at the end of a changed call, and the fault of a stopped run as data |
| [Comparison.c](../../../runtime/Comparison.c) | compares the arguments, the result and the written places of a call in both runs, and writes the way to the first place that differs |
| [LlvmText.gl](../../../compiler/LlvmText.gl) | the traced code |
| [Explanation.gl](../../../server/Explanation.gl), [Explanation.jl](../../../src/Explanation.jl) | the command `explain` in each server: the search for the last program where the test passed, the request of the comparison, and the JSON |

## Limits of today

- The report names the first call that gives something else. When more than one edit gives something else, the others come after the first one is
  right. An object counts as another one when only its identity differs.
- `collect` deletes programs, so the report can find only an older program where the test passed, or none.
- A traced run has no search for free memory, so a test that needs the search to stay below 4 GB ends as `stopped` in the report.
