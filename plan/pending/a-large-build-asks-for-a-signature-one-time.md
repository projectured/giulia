# A large build asks for a signature one time

*Written on 2027-01-01. The code is on the branch `faster-build`, in two commits on 62f4631ac. The approval of the plan is the order of the coordinator of that day: a faster build of the whole editor.*

## The problem

The build of the whole editor needs more than one minute on one processor before LLVM starts. A profile of this part (7,891 samples, one thread) showed two searches that do the same work again and again:

- **The signature of a method** (27 % of all samples, in `selects_by_parts`). The code that selects a method for an open call asked for the signature of each possible method again for each place of the call, and two times in one test.
- **The names for types** (20 %, in `put_type_meaning`). For each name in a type, the compiler went through the list of all names for types.

## What changed

1. `fc3f077d6`: the code of an open call asks for the signature of each method one time, and only when the method has type parameters ([TupleCheck.gl](../../compiler/TupleCheck.gl), [TypeMatch.gl](../../compiler/TypeMatch.gl)).
2. `86065a79e`: a mark for each name for a type takes the place of the search in the list ([BracesType.gl](../../compiler/BracesType.gl)).

No answer changes, so no rule and no machine code of a program changes.

## The numbers

Each row is one run. Other work ran on the computer, so the instructions count more than the times.

**Each repair alone** (the text of the editor from 11:49, the source f85d8d536 with the commits on it, 2 processors, load of the machine 8 to 10):

| Server | `load` | Instructions of the `load` | Build before LLVM |
|---|---|---|---|
| without the repairs | 136.7 s | 1,591 G | 84.2 s |
| with the first one | 125.1 s | 1,589 G | 67.2 s |
| with both | 117.3 s | 1,399 G | 63.1 s |

**Both together** (the complete new text of the editor, against 62f4631ac, 12 processors):

| Part | Before | After | Load of the machine |
|---|---|---|---|
| `load` into an empty store | 106.0 s, 1,514 G | 99.9 s, 1,334 G (-12 %) | 9 and 10 |
| build before LLVM | 82.7 s, 1,226 G | 56.8 s, 642 G (-48 %) | 14 and 13 |
| build up to the last step | 181.4 s, 7,088 G | 152.2 s, 6,518 G (-8 %) | 17 and 15 |

The last step is the write of the file. This text has the compiler of another server, so both servers refused it. For the comparison of the bytes, each program got the hash of its server in `COMPILER_HASH`.

## The proof

- [x] 23 near test files with 3,719 checks.
- [x] The comparisons `type-parameters` (8 rounds), `executable-types` (4), `questions` (8) and `reader` (4) without a difference.
- [x] The bytes of the whole editor, built by both servers: a file of 174.7 MB, and 159 bytes differ. They are the hash of the compiler (two times), which the program of each server must have, and at the end of the file the path of the store and the identity of the build. So all machine code is equal.
