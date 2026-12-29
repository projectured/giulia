# The largest test files cost less

> **Status (2026-12-29):** the owner agreed to the five changes, to the limit of 600 G instructions for the prepared store, and to the land of the branch `cheaper-test-files` when all tests at GitHub are green.
> Changes 1 to 4 are built. Change 5 waits for a measure on a quiet machine.

## The problem

`CloneTest` used 95 % of its limit and `TestProgramTest` 90 %. `ServerProgramTest` got a limit of 1,200 G, because each file with the server or the compiler as a program compiled it in an empty store. The counts of some other files also changed by up to 28
points from run to run, and nobody knew why.

## What the measures gave

All numbers are instructions in user mode, on 2026-12-29.

| Work | Before | After |
|---|---|---|
| the prepared store | none | 547 G |
| `ServerProgramTest` | 861 G | 339 to 347 G in three runs |
| `TestProgramTest` | 440 to 443 G in three runs | 197 G in three runs |
| `ReaderProgramTest` | 271 G | 163 G in three runs |
| `CloneTest` | 463 to 468 G in three runs | 442 G |
| `TupleTypeTest`, first run in a new checkout | 422 G | not measured |
| `TupleTypeTest`, first run with an empty `build/machine-code` | 373 G | the same |
| `TupleTypeTest`, each later run | 298 G | the same |

- **The changing counts have two causes.** Julia compiles the functions of a test in the first run and finds them in `build/machine-code` later. The first file also compiled the run process in C into `build/runtime`, although the build of the server had made the same
  bytes in `build/giulia`.
- **The store is at 94 % of its limit:** three states of `main` on 2026-12-29 gave 547 G, 560 G and 562 G. The owner agreed to 600 G when the measure gave 478 G. That measure had the setting `copy limit=0`, and `ServerProgramTest` can not use it. The store grows with the server, so its limit needs a new decision of the owner soon.
- **406 G of `CloneTest` are the first start of a clone,** which is the purpose of the file. So a split does not help it.

## The changes

- [x] **1. One prepared store for three files,** with a key and a limit of its own ([decision 321](../../documentation/design/architecture-decisions.md#321-the-test-files-that-hold-the-server-copy-one-prepared-store)). The limits of 490 G for `TestProgramTest`
  and of 1,200 G for `ServerProgramTest` are gone.
- [x] **2. `CloneTest` merges a name from a small file** in place of the whole parser. `ParseCodeTest` merges from the real one.
- [x] **3. The tests use the run process of the server build,** so a checkout compiles it one time.
- [x] **4. A file over its limit runs one more time,** and the second run counts.
- [ ] **5. `test/run-measures.jl` makes its folders on the disk,** with `make_process_folder()` of [ProcessFolder.jl](../../test/ProcessFolder.jl) as its `TMPDIR`. The stores are then not in the memory, so the rows of `times` can change. One run of `times` with each
  place, on one commit and a quiet machine, comes before the land.

`ServerProgramTest` can now be divided into files by the lists of its tests. This belongs to [the plan of the bootstrap](the-system-needs-no-julia.md).
