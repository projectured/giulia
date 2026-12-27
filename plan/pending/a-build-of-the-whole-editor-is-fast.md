# A build of the whole editor is fast

> **Status (2026-12-27):** the owner approved the search for the cause and the repair on a branch on 2026-12-27 ("I approve"), as an answer to the new order of the work. The land needs its own word of the owner. Steps 1 and 2 are built on the branch
> `editor-build-speed`. The targets of section 1 and the steps are proposals of the assistant.

## 1. The goal

The file `projectured` is the whole editor as an executable, with about 130,000 functions. The owner wants its numbers to be those of Julia for the first build and the start, and far below them after a small change.

| What a person waits for | Before this work | The target |
| --- | --- | --- |
| the first build, 8 processors | 40 minutes 44 s, with 4 processors | under 5 minutes |
| a build after a change of one function | 20 minutes for 12 functions | under 10 s |

## 2. The cause

`giulia build` follows the calls from the start function and makes the list of the methods that the file needs. A method behind an open call goes into the file only when the program can make a value for each open place
([an-executable-has-only-the-methods-that-its-values-can-reach.md](an-executable-has-only-the-methods-that-its-values-can-reach.md)). The builder compared each of these methods with each made type. Both counts grow with the program, so the work grew with
their product. LLVM needs only about 2.1 ms for each function.

The numbers are from one processor and 4 GB, with all machine code in the store, on 2026-12-27:

| The builder | The time of a build of the editor | The file |
| --- | --- | --- |
| before | more than 593 s, then stopped | |
| methods with the same types at a place share one search, and a search looks only at the types with the names of its place | 49.7 s | the same bytes as the file of the old builder |
| the lists also keep the names of a code | 42.2 s | the same bytes |
| one pass finds the entries of the methods of a block | 31.1 s | the same bytes |

A program with many methods behind open calls shows the growth. These are the instructions of a build without an edit:

| Methods | 1,000 | 2,000 | 4,000 |
| --- | --- | --- | --- |
| before | 1.34 G | 4.37 G | 15.58 G |
| now | 0.56 G | 1.20 G | 2.79 G |

[executable.md](../../documentation/package/runtime/executable.md#the-time-of-the-search) describes the search.

## 3. The steps

- [x] **Step 1: the repair of the search.** The table above has its numbers.
- [x] **Step 2: a guard.** The row "a build without an edit, 2000 methods behind open calls" of the exact measures, in the group `open-builds`.
- [ ] **Step 3: the proof that the list is the same.** A method that is missing in the file ends the program in the run. So a second server makes the list in the old way and in the new way in each build, and stops when the two differ.
  - [x] `ExecutableSlotsTest` and `BuildTest`: 764 checks.
  - [ ] Random programs, 8 rounds of the comparison `executables`.
  - [ ] The whole editor.
- [ ] **Step 4: the first build** in a new store, with 8 processors and 14 GB. It shows how much time the check, the text for LLVM, LLVM and the list need.
- [ ] **Step 5: a build after a change of one function.** The profile of step 4 decides the way. Known now: 46 % of the 31 s is the search for free memory in a job of 4 GB, and the methods of each block are found two times, for the list and for the names.
- [ ] **Step 6: the land,** with the open tuples and the repair of fault 249, with a new seed when a clone needs it.

A later table compares the whole editor in both languages, when the editor runs in both: the first build, a change of an agent, the start, the memory, a key and a draw.
