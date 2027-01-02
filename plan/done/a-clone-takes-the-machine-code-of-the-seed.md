# A clone takes the machine code of the seed

> **Status (2027-01-01):** the user agreed to the way and to its price on 2027-01-01 with the word "ok" ([decision 391](../../documentation/design/architecture-decisions.md)). The conditions in section 3 come from the coordinator of the work. All
> other choices were proposals. It is on `main` since 2027-01-02, in 0b9c4b060 (group 1 of the joins after the sixth one).

## 1. The problem

The first start of a clone compiles the whole server, although the seed already has the machine code of each function of it. `CloneTest` starts one clone, and it uses 99 % of its limit of 490 G instructions. The source of the compiler and of the
server grows by about 5 % each day.

All numbers are instructions in user mode, measured on 2027-01-01 at f810217c6 with a seed that fits. The first start needs 454.8 G for 7,347 codes:

| Part | G | Share |
| --- | --- | --- |
| LLVM | 321 | 71 % |
| the compiler and the server in Giulia | 73 | 16 % |
| `memcpy` and `malloc`, most of it for LLVM | 39 | 9 % |
| the run process, SQLite and the rest | 21 | 4 % |

LLVM with its memory needs 362 G. This comes from the same calls on every tenth text, times ten. The second round of the start compiles nothing, because the compiler of the seed made the code already.

**What does not help:**

| Way | What it saves of the first start |
| --- | --- |
| another order of the passes of LLVM, four orders measured | less than 1 % |
| no pass `verify` | 0.6 % |
| the fixed cost of each code, 4.2 M for an empty function | at most 7 %, and only with many functions in one call of LLVM |
| `default<O1>` | 7 %, and the code of the server becomes slower |
| a second test file | nothing: the first start is the purpose of the file |

## 2. The way

**The seed gives a block to the start when the text for LLVM is the same.** The compiler still makes the text of each function. Then the start looks for the hash of this text in the seed. When the seed has it, the start takes the block of the seed.
Otherwise LLVM compiles the text, as today.

```
 the source of the clone
    │  the compiler of the seed checks it and makes the text for LLVM of each function: as today
    ▼
 a text for LLVM ──► its hash is in the seed ──► the block of the seed, no LLVM
    └──────────────► its hash is not there  ──► LLVM makes the block
```

Example: an edit changes `find_field_place`. The start takes 7,346 blocks from the seed, and LLVM compiles one function.

**A new file `blocks` in the seed.** The code file of a store has more for each function than the seed: the sizes of the frames and the table of the calls. The server needs both to name the calls that wait and to build an executable. So the seed gets
a fourth file:

| Part of the file | Bytes today |
| --- | --- |
| the check: the hash of the file `code` and of the rest of this file | 32 |
| one hash of all texts for LLVM, without the version of LLVM. Only `CloneTest` reads it. | 32 |
| for each code: the hash of what made it, 32 bytes | 235,104 |
| for each code: the sizes, and the bytes behind its block in the code file | 691,476, and the sizes |

The seed in git grows from 7.28 to about 8.2 MB, which is 13 % more.

**The hash of what made a block** covers these texts, one behind the other:

1. the version of LLVM
2. the hash of `Llvm.gl`, `CodeBlock.gl`, `CallTable.gl` and `FrameSizes.gl`, which hold the order of the passes and the options of LLVM (the line `blocks` of the seed)
3. the name of the processor and its features
4. the text for LLVM. It holds the numbers of the slots that it calls, and the conditions of the safety level. The comment with the version of a C library is left out.

**The version of a C library is not a part of the hash (found in the first run at GitHub, 2027-01-02).** The text of each C function starts with a comment that has the hash of the library file, for the results of tests. The computers of GitHub have
another `libc.so.6` than the one that wrote the seed, so the 88 functions of this library got no block there, and `CloneTest` failed. A start here with another `libc.so.6` showed it:
7,283 of 7,371 blocks came from the seed, and all 7,372 with the repair. A comment makes no byte of the machine code.

The version of the run process is not a part of it. No C function of the run process works on a block, so a change in `runtime/` leaves each block right.

**LLVM 22 makes the seed in git (found in step 2, a proposal).** This computer has the versions 20 to 23 and the server takes 23. GitHub and Ubuntu 26.04 have 22.1.2. With a seed of LLVM 23, the start at GitHub and that of most persons would compile
each function. So the clone that writes the seed gets `GIULIA_LLVM` with the library 22, and `CloneTest` on a computer with more versions does this too.

**Each text gets one hash (found in step 5).** SHA-256 in Giulia needs about 150 instructions for a byte, and the texts for LLVM of the server have 63 MB, so one pass over them costs about 9 G instructions. The first version made three
passes: one in the start and two in `write-seed`. With a seed of another version of LLVM, this cost moved `CloneTest` from 99 to 105 % of its limit. Two rules keep one pass in `write-seed`, and none in a start that can get no block:

- The hash of what made a block takes the SHA-256 of the text in place of the text.
- A start with another version of LLVM than the seed computes no hash of a text.
**Only a first start reads the file.** The folder `server` of a store gets no file `blocks`, because its store has the blocks. So nothing changes after the first start.

**Only `write-seed` writes the file.** A new seed for git must come from LLVM and not from the seed before it. So the clone that writes it starts without the file `blocks`. [build-guide.md](../../documentation/guide/build-guide.md#a-new-seed) gets this step.

## 3. The conditions

- [x] **C1.** When the text, the version of LLVM, the order of the passes, the processor, its features or the safety level differs, LLVM compiles. A test shows it for each of them.
- [x] **C2.** A damaged block, or a hash that does not fit its text, never runs: the start compiles. A test shows it.
- [x] **C3.** The test still proves that the compiler of the seed gives the same text for each function. The guide says what a clone proves, and what it does not prove any more.
- [x] **C4.** Decisions 81 and 82 describe the new start.
- [x] **C5.** The first start is measured before and after, with 4 and with 12 processors, and `CloneTest` in percent of its limit.

**What a clone does not prove any more:** that LLVM gives the same bytes on this computer. It gives them again when the seed does not have the text, and when the version of LLVM is another one. So a computer with another LLVM gains nothing.

## 4. The steps

- [x] **Step 1: the file.** `write-seed` writes `blocks`, and a second `write-seed` gives the same bytes. *Done when* the file of a small server has each block of its store.
  **Done on 2027-01-01:** [SeedBlocks.gl](../../server/SeedBlocks.gl). The file also has the version of LLVM and one hash of all texts.
- [x] **Step 2: the start.** `make_blocks` takes the blocks of the seed for the general processor. **Built:** the store of the process has the blocks (`seed_blocks`), and only the first round fills this field. The start writes a line with the count of the
  blocks and the versions of LLVM, and [make-seed.sh](../../server/make-seed.sh) makes the seed with LLVM 22 (two conditions of the coordinator). **Done on 2027-01-02:** with a seed of this source, the first start takes all 7,365 blocks from it. The seed in git comes at the end of the join. *Done when* a clone with a seed that fits calls LLVM for no function, and its store has the bytes of a store that LLVM filled.
- [x] **Step 3: the tests** for C1, C2 and C3, each one red without its rule. **Built:** [SeedBlocksTest.gl](../../test/SeedBlocksTest.gl) and [SeedBlocksTest.jl](../../test/SeedBlocksTest.jl), both green, 8 % of the limit. The first one checks the processor and its features,
  because no setting changes the general processor.
  **Done on 2027-01-02:** without a change the five tests of `SeedBlocksTest.gl` pass. Each of six changes takes one rule away, and at least one test is then red: the version of LLVM, the code that makes a block, the name of the processor, its
  features, the text, and the check of the file.
- [x] **Step 4: the documents:** decisions 81, 82 and 391, [seed.md](../../documentation/package/server/seed.md), build-guide.md and testing-guide.md.
- [x] **Step 5: the measures** of C5, and one `exact`. The row "the seed in git" passes its step of 5 % with the agreement of the user. `exact` of the join, 133 rows: "the seed in git" has 8,338,469 bytes, 14.5 % more than the seed on `main` before it and 17.0 % more than the older record. No other row is more than 3.9 % worse.
  The first start on 2027-01-02, c58869ede against a30ae0fc0 with a seed of its source, LLVM 22, the middle of three starts each, at a load of 17 on 32 processors:

  | | Before | With the blocks of the seed |
  | --- | --- | --- |
  | 4 processors, until the server is ready | 20.9 s | 8.3 s |
  | 4 processors, the time of all processors together | 61.3 s | 9.3 s |
  | 12 processors, until the server is ready | 12.8 s | 7.8 s |
  | 12 processors, the time of all processors together | 67.2 s | 8.7 s |
  | `CloneTest`, in percent of its limit of 490 G instructions | 99 % | 30 % |
  | the same with another version of LLVM, so no block fits | 99 % | 102 % |

  The last row is over the limit. `CloneTest` takes LLVM 22, so this occurs only on a computer that does not have this version. 32 processors were not measured: the other work of the computer needed them.

## 5. What can go wrong

| Risk | What the plan does |
| --- | --- |
| A wrong block goes from seed to seed. | A new seed for git always comes from LLVM. |
| The start is slower, because it computes a hash of 63 MB of text. | Each copy of the process computes the hashes of its own works. The measure of step 5 shows the price. |
| A new function moves the numbers of the slots, so many texts differ. | Then LLVM compiles these functions, and the start costs at most what it costs today. |
