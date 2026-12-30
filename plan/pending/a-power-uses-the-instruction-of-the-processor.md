# A power uses the instruction of the processor

> **Status (2026-12-30):** a design that waits. No code is written, and no session works on it. The owner approved the build on a local branch on 2026-12-27, with two versions of the few functions in an executable for each x86-64 processor (section 3, point 4).
> On 2026-12-28, the measure of the start of `projectured` in section 2 showed that the power needs only about 10 ms, so the work stopped. On 2026-12-30, the owner agreed that only these documents come to `main`. All other choices here are proposals of the
> assistant. A new start needs a word of the owner, and so does the smaller way of section 4.

## 1. The goal

`x ^ 2.4` calls the function `fma` of the library 21 times. `fma(x, y, z)` is `x * y + z` with one rounding, and most processors do it with one instruction. In Giulia, each call goes from the block of the power to the block of `fma`, then to the
code that calls C, and then to `libm`:

```julia
p = fma(r, 0.25001038159188854, -0.28572740711487526)
```

| | instructions | |
|---|---|---|
| one call of `fma` | about 50 | measured, 2026-12-27 |
| `x ^ 2.4` | about 1,700, of which 21 calls of `fma` have 1,050 | measured, 2026-12-27 |
| `x ^ 2.4` with the instruction | about 670, so 60 % less | calculated: 1,700 - 21 × 50 + 21 |
| `x ^ 2.4` in the smaller way of section 4 | about 860, so 50 % less | calculated, with 10 instructions for each `fma` |

The measured numbers are the same for the code of this processor and for the code of each x86-64 processor, to 2 %. The library uses `fma` also in `log`, `log10`, `exp10`, `sin`, `cos` and the functions beside them in
[power.gl](../../library/library/power.gl) and [trigonometry.gl](../../library/library/trigonometry.gl). Each of them gets faster too, by an amount that nobody measured.

## 2. Why it waits

The idea came from a profile of the start of `projectured`, the whole editor as an executable, on 2026-12-27. The first picture came after 1.75 s:

| Part of the start | Time |
|---|---|
| the power, inside the default values of the themes | about 405 ms |
| the power, in all other code | about 15 ms |

A change in the editor makes most of these default values unnecessary: `make_style_field` then asks only for the type of a default value, and not for the value. In Julia, the calls of this function in one renderer need 14.7 million
instructions in place of 172.6 million. So this plan probably saves about 15 ms of the start, and not 400 ms. The next build of the whole editor shows the real number. After it, the owner decides if the work goes on.

**The result, on 2026-12-28: the power needs about 10 ms of the start, so the work stops here.** The fourth build of the whole editor has the change of the editor. Its first picture comes after 719 ms, the middle of 10 starts in a hidden
window, and the picture of the second build after 1,945 ms in the same measure. A profile of one start of 732 ms gives about 10 ms to the power. To stop is a proposal of the assistant, and the coordinator of Giulia agreed. The design stays
here for a program that computes many powers, logarithms or sines.

## 3. The design

1. **`fma(x, y, z)` with three values of the type `Float64` is an operation of the language,** as `sqrt` is one. The compiler copies no function into its caller, so a function of the library can not become one instruction in the code of a
   power. The library loses its own `fma`. A program with a function `fma` of its own needs a rule, as for `sqrt`.
2. **For a processor with the instruction,** the text for LLVM has `llvm.fma.f64`. The tests, the runs and each normal build on such a machine get this code.
3. **For another processor,** the code calls the exact `fma` that the run process has already (`compute_fused_sum` in [FloatArithmetic.c](../../runtime/FloatArithmetic.c)). Then a program needs `libm.so.6` only for `mod` of floats. This way is
   slow. It is for processors from before about 2013 and for some cheaper ones after that.
4. **`--processor x86-64` compiles a block that uses the operation two times,** with and without the instruction. All other blocks stay single. The file gets a second list with a slot and a place for each fast block. The start puts these
   places into the table of the program when the processor has `fma` and the system saves the AVX registers. `read_instruction_sets` of [Processor.c](../../runtime/Processor.c) knows both.
5. **The seed and the server keep the general code only,** because they do not use the operation.

Both versions give the same bits, because an exact `fma` has one result. The text for LLVM has no flag that lets LLVM join or move other operations.

**Tests:** the general file runs one time as it is, and one time as a copy whose second list is empty. Both print the bits of random powers, logarithms and sines. Both must be equal to stock Julia.

**What changes:** the checker and the code of the compiler, the two files of the library, [Build.gl](../../server/Build.gl), the part of the server that keeps the code for a kind of processor, and
[Executable.c](../../runtime/Executable.c). The work needs a new seed, and new records for the seed and for the compiler, because the compiler gets longer.

## 4. A smaller way

Points 1 to 3 stay. In the code for each x86-64 processor, each `fma` tests a flag of the run process and calls a small function with the instruction in the same block.

- **For it:** the form of an executable, `Build.gl` and `Executable.c` do not change, and each block stays single.
- **Against it:** a power needs about 860 instructions in place of 670, only in a file for each x86-64 processor. The code for the processor of the machine is the same in both ways.
- **Not tried:** that LLVM keeps the small function with the instruction inside the block of a caller without it.

## 5. The steps

1. The measure of the start in section 2, and the word of the owner about the two ways.
2. The operation in the checker and in the code, with the tests for its types and its bits.
3. The library without its own `fma`, and the comparison of the powers, the logarithms and the sines with stock Julia.
4. The code for each x86-64 processor, in the way that the owner chose, with the test of both versions.
5. The new seed, the exact measures, and a new decision in [architecture-decisions.md](../../documentation/design/architecture-decisions.md).

## 6. A row of the exact measures that jumps

The row "an edit of 100 definitions by code, instructions" is the middle value of five edits, and it can be above its record by chance. On 2026-12-27, six runs on the commit `5eb4d123d` gave 1,360,797,160,
then 1,346,205,766, 1,346,127,547, 1,346,198,949, 1,346,174,048 and 1,349,556,147. The record is 1,345,962,035, and its rule allows 0.5 % more, which is 1,352,691,845. So one run of six did not hold the rule.

- **What moves:** a single edit cost between 1,344 and 1,372 million in these runs, and also in five runs on `main` at `046972585`. When more of the five edits are expensive, the middle value is larger.
- **Not found:** why a single edit can cost 2 % more.
- **For step 5:** if this row is above its rule, run the group `instances` five times before you search for a cause in the change.
