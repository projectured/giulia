# An executable carries only the code of a run

> **Status (2026-12-19):** complete, and each limit of section 5 holds ([section 8](#8-what-step-1-gave), [section 9](#9-what-step-2-gave)).
> `give_zero` has 49,243 bytes, against 114,779 bytes before. Written on the owner's request, after the instances made each executable 26 kB larger
> ([section 22 of the executables](../pending/a-program-becomes-an-executable.md#22-the-limit-of-measure-3)). Approved by the owner for implementation on
> 2026-12-19. The owner decided that the small run process is inside `giulia` (section 3.1). Each other decision in section 3 is proposed by the
> assistant and approved with the plan.

## 1. The goal

An executable must carry only the code of the run process that the run of a program needs. A new feature of the server must not make each executable
larger. `giulia` stays one file, so each place that copies or starts it stays as it is.

## 2. What is known

**`giulia` does many jobs.** It is the command of an agent, the server, the run of tests, the instances, the comparison of test runs, and the run of an
executable. `giulia build` copies the whole file, and puts the program behind its end
([decision 68](../../documentation/design/architecture-decisions.md#68-an-executable-is-the-run-process-with-a-program-behind-its-end)). So each executable
carries the code of all jobs, and it uses one:

| `main` at | Run process | `give_zero` | What made it larger |
|---|---|---|---|
| before the memory plan (section 20 of the executables) | 74,160 | 77,915 | |
| 97587f7, the study of the size | 83,240 | 86,107 | the pages, the search and the moves of the memory plan |
| da09ced | 87,712 | 90,203 | the empty block and part 4 of the memory plan |
| aa0dbf4 | 114,256 | 114,779 | the instances: `InstanceRun.c` and `Print.c` |

**The linker can remove the other jobs.** On 2026-12-19 the assistant linked the object files of aa0dbf4 with a `main` that only calls
`run_executable`, with `-ffunction-sections -fdata-sections` and `-Wl,--gc-sections`, and without `-rdynamic`. The result has 45,224 bytes. So
`give_zero` would have about 49,243 bytes. The kept code comes from `Call.c`, `Executable.c`, 2 of the 8 functions of `Program.c`, 33 of the 41
functions of `Machine.c`, and the helpers of `Main.c`. No code of `Client.c`, `Comparison.c`, `FunctionRun.c`, `InstanceRun.c`, `Print.c`,
`ProgramRun.c`, `Server.c`, `TestRun.c` and `TracedRun.c` stays. No program ran with this file yet.

**An executable needs no exported names.** `-rdynamic` exports each function of the run process, because the server calls three of them by name:
`get_marks`, `get_code_folder` and `get_runtime_version` (`ccall` with the library `RUNTIME`). A compiled program reaches the run process through its
table, and it calls C functions in the libraries that it names. With `-rdynamic`, the linker keeps all code: 114,328 bytes.

**Seven places compile `giulia`,** each with its own `cc` line: [README.md](../../README.md),
[hello-world.sh](../../probe/hello-world.sh), [SeedTest.jl](../../test/SeedTest.jl), `build_runtime` of [Runtime.jl](../../src/Runtime.jl),
[InstanceTest.jl](../../test/InstanceTest.jl) with `-DTEST_POINTS`, [system-anatomy.md](../../documentation/design/system-anatomy.md), and the plans.
`build_runtime` serves the server in Julia, the tests and `run-faults.jl`.

## 3. The design

### 3.1 The small run process is inside `giulia`

**The owner.** `giulia` carries the bytes of a second, small run process. `giulia build` copies these bytes in place of the whole file.

- **Why:** nothing beside `giulia` can go missing, and the places that copy or start `giulia` do not change.
- **Rejected:** a second file beside `giulia`. Each place that copies `giulia` must copy it too, and a build without it fails.
- **Cost:** the file `giulia` grows by the size of the small run process, about 45 kB.

### 3.2 A script compiles both from one set of object files

**Proposed by the assistant, approved with the plan.** `runtime/compile.sh <path> [<options of cc>]` replaces each `cc` line of section 2. It needs only `sh` and `cc`:

1. Compile each `.c` file of `runtime/` to an object file in a temporary folder, with `-ffunction-sections -fdata-sections`.
2. Link the small run process: `ExecutableMain.o` and each object file but `Main.o`, with `-Wl,--gc-sections` and without `-rdynamic`.
3. Assemble `ExecutableBytes.S`, which takes the small run process with `.incbin`.
4. Link `giulia`: `Main.o`, each object file but `ExecutableMain.o`, and `ExecutableBytes.o`, with `-rdynamic` as now.

A person compiles a clone with `sh runtime/compile.sh giulia`.

- **Why:** one list of steps for all seven places, and both run processes come from the same object files.
- **Rejected:** a `Makefile`. A person then needs `make` too. **Rejected:** the build compiles the small run process when it runs. Then a build needs a
  C compiler, which decision 68 excludes.
- **A check for free:** the old line `cc ... runtime/*.c` does not link any more, because `Main.c` and `ExecutableMain.c` both have a `main`. So a place
  that still has the old line stops with an error. It does not make a `giulia` without the small run process.

### 3.3 The files of the run process

**Proposed by the assistant, approved with the plan.**

- **`Process.c`** gets the helpers of `Main.c`: `read_bytes`, `read_request`, `read_number`, `write_bytes`, `allocate`, `reallocate`, `map_memory` and
  `fail`. `Main.c` keeps only the `main` of `giulia`.
- **`ExecutableMain.c`** has the `main` of the small run process. It calls `run_executable`. When the file has no program, it writes
  `this file has no program` and ends with exit code 1.
- **`ExecutableBytes.S`** puts the small run process between the names `executable_run_process` and `executable_run_process_end`. The script gives its
  path to `.incbin`.
- **`get_executable_run_process`** in `Server.c` gives the address of these bytes, and their size through a pointer. `read_run_process` of
  [Build.gl](../../server/Build.gl) copies them, in place of a read of `/proc/self/exe`.
- **The `main` of `giulia` does not call `run_executable`.** A file that a build makes holds the small run process, so `giulia` never has a program
  behind its end. Each executable that a build made before this plan carries its own run process, so it still runs.

### 3.4 The options

**Proposed by the assistant, approved with the plan.** Both run processes have the options of today, `-std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra`, with the options of the
script in section 3.2. The symbols and the unwind tables stay. After the study of the size, the owner kept them (section 21 of the executables).

- **A program that calls a function of the run process by name** stops in an executable with the fault of a missing C function, as for a missing
  library. In `giulia run` and in a test, it still finds the function.

### 3.5 The version of the run process

**Proposed by the assistant, approved with the plan.** `build_runtime` calls the script. `compute_runtime_version` reads each file of `runtime/`, so the version covers the
script, `ExecutableMain.c` and `ExecutableBytes.S` too.

### 3.6 The limit of measure 3

**Proposed by the assistant, approved with the plan.** When step 2 holds, the limit of measure 3 goes back to 80,000 bytes.

- **Why:** the small run process grows only with the run of a program. A limit of 200,000 bytes lets it grow to four times its size without a sign.
- **Rejected:** a limit of 200,000 bytes, as now.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents current, and a commit.

- [x] **Step 1: the small run process inside `giulia`** (2026-12-19, section 8). Sections 3.1 to 3.5 in `runtime/`, `server/Build.gl` and `src/Runtime.jl`, and the script in the
  seven places of section 2. The tests:
  - `BuildTest.jl`: the run process of a built file is equal to the bytes that `giulia` carries; the file has no symbol `start_server` and no symbol
    `run_instance`; the file and the container test run as now.
  - `SeedTest.jl`: a clone compiles with the script, starts from the seed, and builds a file that runs.
  - `InstanceTest.jl` with `-DTEST_POINTS`, and `TestRunTest.jl` with `build_runtime`, through the script.
  - The documents: decision 68 says that the run process of an executable is a part of `giulia`, the anatomy names the script and the new files, and the
    README gives the new command.

  *Done when* the whole suite passes, and a built file holds no code of the server.
- [x] **Step 2: the proof and the measures** (2026-12-19, section 9). Parts 1 to 4 of
  [section 19 of the executables](../pending/a-program-becomes-an-executable.md#19-the-design-of-step-4), at the scale of step 4: 1,000 programs with 6,000 calls,
  120 rounds of kept builds, the calls in `ubuntu:22.04` and `debian:12`, and the compiler as a file. Then the six measures with
  [executable-measures.jl](../../probe/executable-measures.jl), with the limit of section 3.6.

  *Done when* the proof gives no difference, and each limit of section 5 holds.

## 5. The proof and the limits

| | What | Limit |
|---|---|---|
| 1 | the proof, parts 1 to 4 | no difference |
| 2 | size of `give_zero`, measure 3 | 80,000 bytes |
| 3 | measures 1, 2, 4, 5 and 6 of the executables | their limits |
| 4 | the time of `sh runtime/compile.sh giulia`, on 8 cores | 2 s |
| 5 | the size of `giulia` | its size of today and the size of the small run process together, with 8,192 bytes more at most |

## 6. Not in this plan

- A form for a release, without symbols or unwind tables (section 21 of the executables).
- `-Os`, `-z noseparate-code`, and a file without the padding before the code.
- A C library other than the GNU C library, such as musl.

## 7. Risks

- **The linker removes a function that the run of a program reaches by name only.** Today no such call exists (section 2). The proof finds one.
- **`.incbin` needs an assembler of GNU or of clang.** Both have it. The C compiler of the system calls one of them.
- **`-ffunction-sections` changes the place of each function in `giulia`.** Measures 1, 2 and 5 show a change of speed.
- **Another session changes `Main.c`.** The move of the helpers to `Process.c` then needs a merge. The move is a part of step 1, so it lands with it.

## 8. What step 1 gave

Sections 3.1 to 3.5 are built as written. The whole suite passes with 4 processes: 37 files, 69,324 checks, 77.0 s.

| | Found |
|---|---|
| the small run process | 45,232 bytes |
| `giulia` | 159,424 bytes: 64 bytes less than the old 114,256 bytes and the small run process together |
| `sh runtime/compile.sh giulia` | 0.31 s, in a shell with 8 processors; step 2 measures it in a job |

**What the implementation decided:**

- **`read_text`** moved to `Process.c` with the eight helpers of section 3.3, because it is one of them.
- **`compute_runtime_version`** hashes only the files of `runtime/`. The options of the run process are in the script, which is one of these files.
  `C_COMPILER` stays, because the compiler in Julia compiles its machine code with it.
- **The compile of the tests** with `-DTEST_POINTS` in `InstanceTest.jl` gives the option to the script.
- **The test of the C library 2.35** reads the symbols of a built file, not of `giulia`, because only the small run process starts an executable.
- **The constant `END_SIZE`** of `Build.gl` had no use after the change, so it is deleted.
- **The other plans keep the old `cc` line** in their records of what they did: section 16 of the executables, and the seed plan. The README, the anatomy
  and decision 82 give the script.
- **Decision 99** records this plan. Decision 68 says that the small run process starts an executable.

**The tests:** `BuildTest.jl` has the new testset "an executable starts with the small run process that giulia carries, which has no code of the server".
A built file starts with bytes that `giulia` holds, has the names `run_executable` and `call_function` but not `start_server`, `run_instance` and
`run_tests`, and needs the C library 2.35 at most. Its run process alone ends with exit code 1 and `this file has no program`. `SeedTest.jl` compiles a
clone with the script.

## 9. What step 2 gave

The proof gives no difference, and each limit of section 5 holds. All runs were jobs of `bounded-run` with 8 cores, on `main` at efb64c4 with step 1.

| Part of the proof | Result |
|---|---|
| 1. the same result | 50 rounds, 1,000 programs, 6,000 calls: no difference, 0 stops at the memory. 61.3 s with 6 processes |
| 2. kept code | 120 rounds: 1,062 builds wrote a file and 4,938 refused, all equal to a build after the delete of all code. 64.2 s |
| 3. without Giulia | the 6,000 calls in `ubuntu:22.04` (GNU C library 2.35) and in `debian:12` (2.36): no difference. No file of LLVM or SQLite, and no `giulia` |
| 4. a large program | the compiler as a file of 366,945 bytes gives the 5,180,937 bytes of the code of the tests |

| | Limit of section 5 | Found | Limit | |
|---|---|---|---|---|
| 1 | the proof | no difference | no difference | holds |
| 2 | size of `give_zero` | 49,243 bytes | 80,000 bytes | holds |
| 3 | measure 1: first build of the compiler | `set` 677 to 720 ms and `build` 399 to 413 ms, 504 functions compiled | 2 s | holds |
| 3 | measure 2: build after an edit of one function | 27.5 to 28.0 ms, 1 function compiled; a build without an edit 14.1 ms | 50 ms | holds |
| 3 | measure 4: from start to end of `give_zero` | 0.191 to 0.194 ms, the median of 1,000 runs; `/bin/true` 0.164 to 0.167 ms | 1 ms | holds |
| 3 | measure 5: the compiler as a file, against the code of the tests | 188 ms against 187 ms, and 181 ms against 182 ms: 0.4 % slower and 0.7 % faster | 5 % slower | holds |
| 3 | measure 6: the oldest C library | `GLIBC_2.34` | 2.35 | holds |
| 4 | `sh runtime/compile.sh giulia` | 333 to 348 ms, 5 runs | 2 s | holds |
| 5 | the size of `giulia` | 159,424 bytes: 64 bytes less than 114,256 and 45,232 together | 8,192 bytes more | holds |

The measures ran two times. The server started in a new store in 0.56 s.

**Measure 5 in time.** On aa0dbf4 both sides needed 170 ms. Here they needed 181 to 188 ms, also the code of the tests, which runs in `giulia`. Both sides
moved together, so the ratio holds. The machine had a load average of 3.8 to 6.5 from other sessions. This plan did not look further for the cause.

**The limit of measure 3** is 80,000 bytes again, in [executable-measures.jl](../../probe/executable-measures.jl) and in section 9 of
[the executables](../pending/a-program-becomes-an-executable.md).
