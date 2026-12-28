# A fault in an executable names its place

**State:** in work on the branch `fault-place` (2026-12-27). **The owner** approved way A on 2026-12-27 at 16:31 local time ("Yes to question 1 and 2"), and the sizes of the frames in each file at 17:00 ("yes to both, the four new records and the exact fault message").
The land and the push need a word of their own, with the measured numbers.

**In short:** the executable writes the calls that waited, as numbers, and `giulia explain-fault <file>` gives their names from the store. Each file has the sizes of the frame of each function, about 2 bytes for each one, and no other table.

## The problem

A fault in an executable says only what went wrong, and not where:

```text
editor: the index 5 is outside, the number of elements is 4
editor: made from program 12 of main
```

A test names the calls that waited, with their expressions. The whole editor becomes an executable, so each fault there needs a search today. Stock Julia, and an app of PackageCompiler, write a `Stacktrace` with the function, the types of its arguments, the file and the line.

## What a list of the calls needs

1. **The size of each frame,** to go from one return address to the next one.
2. **The number of each call,** and the functions whose copies lie around it.
3. **The names and the expressions.**

The store has all three. [The table of the calls](../../documentation/package/compiler/machine-code.md#the-table-of-the-calls) holds the first two, about 96 bytes for each 1,000 bytes of code.

## The ways

| | A: the file writes places, and the store names them | B: `giulia build … --profile` | C: tables and names in each file |
|---|---|---|---|
| What the person sees | numbers at the end of the second line | the list, with the functions by number or by name | the list |
| Who can read it | the store that made the file, with `giulia explain-fault <file>` | without names: the same store | each person |
| `giulia`, 5.3 MB of code, 5,424 functions | see the measures | + 0.5 MB | + 0.5 MB, and about 0.2 MB of names |
| The whole editor, about 48 MB of code | see the measures | + 4.6 MB | + 4.6 MB, and about 5 MB of names |

- *Against C:* P7 of [the plan of the profile](a-profile-names-the-functions-that-cost-time-and-memory.md) already rejected tables in each executable. *Against B alone:* a fault comes when nobody expects it, and the person did not build with the option.
- **Way A has two forms.** The first proposal was a scan: the file writes each word of the stack that is a place in the code, and the store takes the true ones. A trial showed that the store can not do this with certainty, because an old word often leads to a true one.
  So the second form has the size of each frame in the file.

The design is in [executable.md](../../documentation/package/runtime/executable.md#the-calls-that-waited-at-a-fault) and in [decision 279](../../documentation/design/architecture-decisions.md#279-an-executable-writes-the-places-of-the-calls-and-the-store-names-them).

## What the work found

- **A list at each throw is too slow.** The first form made the list at each throw. A throw that a `catch` takes went from 172 to 225 cycles, which is 30 % more. So such a throw keeps only the first four words of the stack. The words are read one by one: a copy with reads of 16 bytes needed 10 to 14 % more cycles, with only 1 % more
  instructions, because the code wrote these words just before.
- **The first place alone does not help enough.** With only this place, a `finally` lost the calls between the throw and its function, and the main loop of the editor can lie in a `finally`. So the handler of a `finally` has a mark, and a throw makes the complete list when no `catch` waits.
  Only the machine code of a function with a `finally` changes.
- **The first form of the sizes was ten times too large.** It kept all rows of the table for a function with more than one size, and I expected few such functions. In the compiler, 1,943 of 3,294 functions have more than one row, mostly because LLVM puts a small function for a fault behind them.
  The form that is built now has a number for each size that a call or a full stack can meet. The table below has the numbers.
- **The push of an argument needs a size too.** Only few functions have more arguments than registers, but they push up to 70 of them for one call. When the stack gets full at such an instruction, a list needs the size there. So each push has its byte.
- **The fault of a constant makes its list before the fault is written.** A write into the value of a computed constant ends the run in the handler of a signal, where the stack pointer of the last call of the machine is old. So
  `write_fault` makes no list for this kind, as for an exception. `FaultPlaceTest` has an exception in the computation of a constant, a write by the code and a write by a function of the machine.
- **The compile makes the sizes, and a build copies them.** The first form made them at each build from the tables of the calls. For the 3,358 blocks of the compiler, this needed 69 million instructions: a build without an edit needed 5.7 % more than on `main`, and the limit is 2 %.
  Now the sizes of a block are a part of its bytes in the store, between the code and the table. The same build needs 7 million more, which is 0.6 %. The start of a block had 8 bytes for the size of the code. Now 4 of them have the size of the new part, so the store needs only the 2 to 3 bytes of the sizes.
- **The small run process has little room.** The code of the walk is a part of `Executable.c`, because each separate C function costs 50 to 70 bytes in the read-only pages, and a new page costs 4,096 bytes in each file.

## An open fault of `main`

**Fault 236: `giulia build` refuses a start function that ends with `return nothing`.** The smallest form:

```julia
function run_work()
    return nothing
end
```

```text
$ giulia build main 'run_work()' work
{"error": "run_work() gives Nothing, but an executable starts with a function that takes Vector{String} or nothing, and gives Int or nothing"}
```

- With `return` alone, or without a `return`, the build takes the function. The result type of such a function is `nothing`, and that of `return nothing` is `Nothing`. `make_executable` in `server/Build.gl` compares with the first name only.
- The message does not say what to change, because it names `nothing` as a good result.
- This work does not repair it.

## The steps

- [x] **Step 1:** the run process writes the calls. *Done when* the size of the smallest file is measured, and each fault of [the table of the ends](../../documentation/package/runtime/executable.md#the-start-and-the-end-of-a-run) has the line.
- [x] **Step 2:** `giulia explain-fault <file>` names them. *Done when* the list is equal to the list of a test with the same fault, for random programs with small functions that lie in others, and for a call with a value of an open type.
- [x] **Step 3:** the measures for the question of the land: the smallest file, `giulia`, the sizes of the frames for the whole editor, and the time of a throw that a `catch` takes. *Stop* when the whole editor needs more than 0.3 MB, when such a throw is more than 2 % slower, or when the
  smallest file grows by more than one page.
- [ ] **Step 4:** the merge with `main`, the new seed, and `CloneTest` under its limit. Then the land, with a word of the owner.

## The measures

**The time of a throw** that a `catch` takes, in the instructions and the cycles of one throw (run 2, the median of 11 rounds, load 9 to 11). The number behind the name is the depth of the calls. The cycles come from two runs at different speeds of the processor, so compare them only in one row.

| Row | Instructions, `main` | Instructions, branch | Difference | Cycles, `main` | Cycles, branch |
| --- | --- | --- | --- | --- | --- |
| `catch 1` | 615.2 | 626.2 | +1.8 % | 272 to 275 | 277 to 278 |
| `catch 10` | 687.2 | 698.2 | +1.6 % | 297 to 299 | 293 to 299 |
| `catch 100` | 1407.7 | 1418.7 | +0.8 % | 560 to 567 | 551 to 557 |
| `finally 10` | 1282.3 | 1306.3 | +1.9 % | 598 to 614 | 588 to 594 |

Each word more costs 2 instructions. Five words gave +2.1 % and +2.2 % in the first and the last row, so the number of the words is four: the limit is 2 %.

**The size of a file** (run 1 and run 3). The smallest files grow by exactly one page of 4,096 bytes, and the read-only part of the run process is now full up to the last byte of its page.

| File | `main` | Branch | Difference |
| --- | --- | --- | --- |
| a function that gives a number | 331,867 | 335,963 | +4,096 |
| the same with `--small` | 290,907 | 295,003 | +4,096 |
| 75 functions | 347,489 | 351,585 | +4,096 |
| the compiler, 3,294 functions | 3,500,257 | 3,512,545 | +12,288 (+0.35 %) |

**The sizes of the frames** in these files, and for the whole editor:

| Form | The compiler, 3,294 functions (measured) | The whole editor, 107,007 functions (computed) |
| --- | --- | --- |
| all rows for a function with more than one size | 55,568 bytes | 1.8 MB |
| the form that is built now | 5,995 bytes | 0.18 MB, and at most 0.25 MB |

- The number for the whole editor comes from the machine code of the executable of the trial of 2026-12-27. A script followed the stack pointer through its 48.7 MB of code and counted 247,353 bytes. For the compiler, the same script counts 8,130 bytes and the file has 5,995, which is 74 %.
  The script takes some instructions for a push that are none, so its number is the upper one.
- **The sizes are exact.** A script compared them for the compiler with all rows of the table: at each of 2,242,863 places that a call can have, and at the 19,750 instructions where a size changes. No place had another size.
  `compare_frame_sizes` in `test/CallTableUse.jl` makes the same comparison for each file that `FaultPlaceTest` and the random comparison `executables` build. With one wrong rule in the server, `FaultPlaceTest` fails.

**The tests** (run 4, one process): `FaultPlaceTest` 94 checks, `ExecutableSlotsTest` 368, `WaitingCallsTest` 6,031, `ExecutableTaskTest` 9, `PrintTest` 124, `DocumentationTest` 311 and `NamesTest` 23. All pass.

**Each fault of the table of the ends** has the line with the correct names. `FaultPlaceTest` and `executables` show it for all of them but two. I looked at these two one time by hand: the end of the memory, and Ctrl-C. An exit code that is not from 0 to 255 is no fault, and it has no calls.

**The random comparison** `executables` (run 6, seeds 1001 to 1003): 3 rounds with 360 calls and no difference. 160 faults had the names of a test with the same call, and each size of a frame in the 60 files was that of the tables.

**The slow files** (run 5): `BuildTest` passes with 903 checks and 64 % of its limit. All 12 checks of `CloneTest` pass, but it needs 538 G instructions, and its limit is 490 G. It was so in two runs. The seed in git holds the compiler from before this work, so the first start of a clone compiles
the server again: it needs 416 G instructions, and 354 G on `main`. **So the land needs a new seed,** also because GitHub runs this file.
