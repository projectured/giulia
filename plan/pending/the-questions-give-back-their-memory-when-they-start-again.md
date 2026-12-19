# The questions give back their memory when they start again

> **Status (2026-12-19):** approved by the owner on 2026-12-19. The owner answered "yes" to the question "Do you want me to make that branch from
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

## 2. The goal

The memory of the old questions goes back to the system when `restart!` ends its use, not at a later collection.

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
- [ ] **Step 2.** The checks:
  1. `QuestionTest`, and a test file of my own that starts the questions again before each check of the `questions` comparison. A value of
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
  by side have 995 MB. The heap of Julia has 59 MB. Section 6 finds which regions these are.
