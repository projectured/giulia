# The questions give back their memory when they start again

> **Status (2026-12-19):** complete on the branch `free-compiler-memory`, not landed. `ExplanationTest` needs 1,992 to 2,003 MB, against 2,964 to
> 2,975 MB on `main` ([section 5](#5-the-results)). Approved by the owner on 2026-12-19. The owner answered "yes" to the question "Do you want me to make that branch from
> `main` and fix the memory of the compiler regions, before the conditions are landed?". The recommendation before it was: "The fix frees the
> compiler memory when its use ends, not through a finalizer." The other decisions in section 3 are proposed by the assistant and approved with the
> plan.

## 1. The problem

`ExplanationTest` needs 2,964 to 2,975 MB on `main`, and its limit is 3,000 MB. The branch `conditions` adds a little, and goes over the limit
with 3,183 to 3,196 MB. The memory that grows is not the memory of Julia: the heap of Julia has 20 to 100 MB. It is the memory of the compiler,
in the regions of `src/CompilerMemory.jl`.

The questions about a program have one region. When it grows past its limit, `restart!` makes new questions in a new region. The old region is
free only when its finalizer runs, and this is late:

1. `Region()` of the new questions runs the garbage collector when the regions used 512 MB since the last one.
2. At that time `questions.program` still holds the old region, because the new program is not made yet. So the old region stays.
3. The next collection comes only after 512 MB more.

The setup of `with_tested_compiler` shows it. At `set Merge.gl`, region 6 of the old questions (1,059 MB used, 1,049 MB in memory) is still
there, beside region 8 of the new questions (1,033 MB). Region 6 is free only at `tests.gl`. The setup has its highest memory there: 2,550 to
2,610 MB.

The measure of step 1 found a second cause, which gives the peak of the whole test: the test checks the whole compiler a second time, and a
collection never finds these questions free before the end ([section 6](#6-where-the-peak-of-explanationtest-is)).

## 2. The goal

The memory of the old questions goes back to the system when `restart!` ends its use, not at a later collection. `ExplanationTest` stays under
its limit with room for the branch `conditions`.

## 3. The design

1. **`restart!` is the end of the use.** The questions of a `CheckedProgram` are shared, and `restart!` changes all of them at once. Each read of
   their memory is inside `COMPILER_LOCK`, and no caller keeps a value of the old region after `restart!`: `limit_size!` comes before each use,
   and the two `restart!` in a `catch` throw again at once.
2. **`free_memory!(region)` gives the pages back, and keeps the addresses.** It puts a mapping with no access in place of the region
   (`mmap` with `MAP_FIXED` and `PROT_NONE`). The system takes the pages at once. A value that the code still holds by a fault can not read
   the memory of another region: a read stops the process with a segmentation fault, not with a wrong value.
3. **The finalizer stays, for the addresses.** When Julia holds no value of the region, `free_region!` gives back the addresses with
   `munmap`, as now. A region that no `restart!` ends, such as one call result, has only this way, as now.
4. **A shared region can not be freed.** Other regions can hold its values, so `free_memory!` refuses it.

## 4. The steps

- [x] **Step 1.** `free_memory!` in `src/CompilerMemory.jl`, its call at the end of `restart!`, and a check in `QuestionTest`: after the new
  start, the old region uses 0 bytes, and the system gives no access to its first page. The document `julia-package.md` says it.
- [x] **Step 2.** `ExplanationTest` reads the program of `main` from the server, which has it checked, and not from a new check. The measure of
  step 1 found this second check of the whole compiler at the peak ([section 6](#6-where-the-peak-of-explanationtest-is)). This step is proposed by
  the assistant after that measure: without it, the change does not bring the test under its limit, which is the goal of the branch.
- [x] **Step 3.** The checks:
  1. `QuestionTest`, and a test file of my own that starts the questions again at each use in rounds of the `proof` comparison. A value of
     the old region that a caller still holds stops this run.
  2. The memory of `ExplanationTest`, three times, against 2,964 to 2,975 MB on `main`.
  3. All test files, and the random comparisons `questions` and `proof`.

## 5. The results

### Step 1

- `QuestionTest` passes with 25 checks.
- A test file of my own replaces `limit_size!` with a new start at each use, and runs 3 rounds of 25 edits of the `proof` comparison. The questions
  start again more than 100 times, and the rounds give no difference.
- A value of the old questions that a script reads after `restart!` stops the process with a segmentation fault in `read_address`.
- **The peak of `ExplanationTest` does not fall:** 2,947 to 2,968 MB, against 2,964 to 2,975 MB on `main`. The peak is not in the setup, where the
  old questions stayed: it is in the last second of the run, at 12 s. Then the regions hold 2,613 MB: one region has 1,616 MB, and two regions side
  by side have 995 MB. The heap of Julia has 59 MB. [Section 6](#6-where-the-peak-of-explanationtest-is) finds which regions these are.

### Step 2

| `ExplanationTest` | Peak | Where the peak is |
|---|---|---|
| `main` | 2,964 to 2,975 MB | at the end: the second check of the compiler |
| step 1 alone | 2,947 to 2,968 MB | at the end: the second check of the compiler |
| step 2 alone | 2,358 MB | in the setup: the old and the new questions side by side |
| steps 1 and 2 | 1,992 to 2,003 MB, three runs | at the end: the questions of the server, 1,632 MB |

Each step takes off a part of its own. Step 1 takes off about 360 MB in the setup, and step 2 about 960 MB at the end.

### Step 3

- `QuestionTest` and the test file with a new start at each use pass (step 1).
- All 37 test files: 36 pass with 69,607 checks. `SeedTest` goes over its limit of 60 s with 60.4 s, under the load of the whole run. Alone it
  takes 50.1 and 50.4 s on the branch. On `main` it took 58.3 to 61.6 s alone earlier on the same day, so the limit is a fault of `main`, which
  this branch does not change.
- `questions`: 30 rounds, no difference, 10,004,302 answers.
- `proof`: 30 rounds, no difference, 3,000 edits, 56 new starts of the server.
- A copy of the branch `conditions` with this branch merged: `ExplanationTest` needs 2,165 to 2,176 MB, and passes with 49 checks. Without this
  branch it needed 3,183 to 3,196 MB.

## 6. Where the peak of `ExplanationTest` is

The runner counts the memory without files (`Pss_Anon`) of all processes of the job, each 0.5 s. At the peak the job has one process: the test
worker. A log of each new region, each new start and each finalizer, with the time in ms, shows the two large regions at the peak:

1. Region 193 holds the questions of the server, after the last new start of the setup. It grows to 1,645 MB.
2. Region 196 holds new questions, which `make_checked_program` made with no program before. It grows to 973 MB. The test made it at
   `ExplanationTest.jl:285`: `get_named_program(server.store, "main")` checks the whole compiler again to read the text of `test_example()`.

The check of region 196 itself starts the two collections that come after it, because it uses 512 MB twice. The test then drops the region, but the
regions grow less than 512 MB more before the end. So no collection runs, and its 973 MB stay at the peak. Its finalizer runs only at the end of the test.

A `ReentrantLock` stops the finalizers while a task holds it, and the collection in `Region()` runs under the lock of the compiler. A finalizer
that waits runs when the task gives back its last lock. This does not change the peak here, because no collection finds region 196 free.
