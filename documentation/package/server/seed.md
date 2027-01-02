# The seed and the start of a clone

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [server.md](server.md), [machine-code.md](../compiler/machine-code.md)

The seed is the machine code of a server that is ready to run. It lies in the folder [seed/](../../../seed/) of the repository. This document says why it exists, what a
first start does with it, what it holds, and when git needs a new one.

## Why there is a seed

The server is a program of Giulia. So a machine needs a compiler of Giulia before it can make the server, and this compiler is a part of the server. The seed breaks this
circle. A clone has it from git, so a person who starts a server needs no Julia and no older Giulia.

The seed only makes the first server of a store. This server compiles the source of the clone to a text for LLVM for each function, and the store then runs the code that belongs to these texts. So the
seed can be older than the source: it only must be able to compile it.

## The first start of a clone

```
 the seed                  the code of a server, which can be older than the source of the clone
    │  round 1: it compiles the source of the clone
    ▼
 result 1                  in the folder `server` of the store. The server starts again with it.
    │  round 2: it compiles the same source, when another compiler made result 1
    ▼
 result 2                  the bytes of result 1: the server is ready
    │  round 3: other bytes, so the server starts again with result 2 and compiles the source once more
    ▼
 result 3                  the bytes of result 2: the server is ready. Else the start ends with an error.
```

An old compiler can make other code than a new one, also when both are correct. A compiler that made its own code gives the same bytes again, so the start ends there
([decision 82](../../design/architecture-decisions.md#82-a-clone-compiles-its-server-until-the-compiler-gives-its-own-code)). The steps:

1. `runtime/Server.c` finds no folder `server` in the store, so it loads the seed beside the program `giulia`.
2. The folder of the program has `server/groups`. A copy of the server gives the branch `server` the files that this list names. It writes the code of
   this branch into the folder `server` of the store (`server/Seed.gl`). One write stores the program and gives it to the branch, so a start that ends early leaves no
   part of the branch, and the next start is a first start again.
3. The server starts again with this code, and from now on it runs the file `giulia` in the folder of the store ([below](#the-program-giulia-of-a-store)). It writes the version of `giulia` that the source of the clone makes
   into `server/runtime-version`. When the compiler that made the code has another hash than the new compiler, the new one compiles the branch again.
4. When the result has the bytes of the code before it, the server is ready. Else it starts one more time, and the third result must have the bytes of the second one.

The second round finds the blocks of the first one in the store, so it compiles only the functions whose text for LLVM changed. The key of a block holds the hash of `Llvm.gl`, `CodeBlock.gl`,
`CallTable.gl` and `FrameSizes.gl` of `server/`. After an edit of one of them, the second round compiles the whole server again until git has a new seed.

A new function of the server can give other numbers to the functions of the compiler. The compiler then has another hash, so the second round makes the code once more and compares it, until git
has a new seed. On 2026-12-27, a change with four new functions did this: a first start needed 414 G instructions in place of 354 G, and 355 G with a new seed.

- **The time:** a first start needs 57 s of processor time. It took 13.0 to 13.6 s with 32 processors, and 20 to 27 s on 4 cores, while other programs used the same computer. These are three
  starts each, on 2026-12-26 with the commit `368c0354`. A store that has its own server does not read the seed, and starts in 0.12 s.
- **An error in the source** stops the start, and the answer names the error.
- **An empty branch `server`** can be in a store, for example when the first start of an older server ended early. The server does not start with an empty program, so no command can
  delete the branch. The start then gives the branch the files of the clone, and writes a line that says so.

## The machine code that a first start takes from the seed

LLVM needs most of the time of a first start, and the seed has the result of this work. So the first round compiles each function of the source to its text for LLVM, and then looks for a block that the same
text made ([decision 391](../../design/architecture-decisions.md#391-a-first-start-takes-a-block-of-the-seed-when-the-same-text-made-it), [SeedBlocks.gl](../../../server/SeedBlocks.gl)):

```
 the source of the clone ──▶ the text for LLVM of a function ──▶ its hash, with all that makes a block
                                                                     │
                                        the file `blocks` has this hash         it does not
                                                     ▼                               ▼
                                       the block of the seed goes              LLVM compiles
                                       into the store                          the text
```

- **The hash covers everything that changes the machine code:** the text, which has the checks of the safety level and the numbers of the slots, the version of LLVM, the code of the server that makes a block
  with the order of the passes of LLVM, and the name and the features of the processor. When one of them differs, LLVM compiles the text.
- **The hash leaves out the version of a C library.** The text of a C function starts with a comment that has the hash of its library, because the result of a test can depend on the library. The machine code does
  not depend on it. The server calls 88 functions of `libc.so.6` and 21 of SQLite, and most computers have other files
  of these libraries than the one that wrote the seed.
- **A clone with changed functions takes almost all blocks.** With another body of a few functions, the seed gave 7,368 of 7,372 blocks. But a new definition moves the numbers of other slots, which stand in the texts.
  So a clone with two new constants took only 142 of 7,373 blocks, and LLVM compiled the others.
- **A damaged file gives no block.** The file `blocks` starts with a hash of itself and of the file `code`. When it does not fit, or when the file is missing, LLVM compiles each function.
- **What a first start shows:** the compiler of the seed can compile the source, and the compiler of the result gives the same texts again.
- **What it does not show:** that LLVM of this computer makes the blocks of the seed from these texts. A store of a computer with the same version of LLVM runs the blocks that the writer of the seed made. To make
  each block on this computer, delete the file `seed/blocks` before the first start.
- **LLVM 22 makes the seed in git,** because Ubuntu 26.04 and GitHub have this version. The first start takes [the version that made the seed](#the-version-of-llvm) when the system has it. On a computer without it, it compiles each function, as without the file. The number behind the first dot and
  the one behind the second dot count too, so a seed of 22.1.2 gives nothing to 22.1.3. This start compares the two versions first and computes no hash of a text, because no block can fit.
- **The blocks of a seed are for each x86-64 processor** ([decision 83](../../design/architecture-decisions.md#83-the-server-and-a-seed-have-the-code-of-each-x86-64-processor)). The code for the processor of this computer, which the tests and the runs
  use, always comes from LLVM.
- **The first start says what it did,** in one line of its error output: `The seed gave 7347 of 7347 blocks of machine code. LLVM 22.1.2 made the seed.` With another version, the line ends with the version that compiled the other blocks.

## The version of LLVM

A block of machine code holds only for the version of LLVM that made it. So a server opens the version that made its own code ([Llvm.gl](../../../server/Llvm.gl),
[decision 417](../../design/architecture-decisions.md#417-a-server-takes-the-version-of-llvm-that-made-its-code)). The file `llvm-version` beside this code says which one it is, for example `22.1.2`:

- **In the seed in git,** `write-seed` writes the file. So the first start of a clone takes LLVM 22 and gets the blocks of the seed, also on a computer that has LLVM 23 too.
- **In the folder `server` of a store,** each start that makes new code for the server writes the file. So a store keeps its version when the system gets a newer one, and it compiles nothing again.
- **The variable `GIULIA_LLVM` is stronger.** When another version makes the code of the server, the store keeps this one from then on, also without the variable.
- **When the system does not have the version any more,** the server takes the newest one from 20 to 23, and each function gets its code again when a request needs it. For a store, the start says so in one line.
- **A program that makes new code** opens the version that made its file ([executable.md](../runtime/executable.md#the-own-store-of-a-program)). The variable is stronger here too, and without this version the program takes the newest one.
- **A store without the file** takes the newest version. It is a store of a server before decision 417, and this version made its code.

## The program `giulia` of a store

The code of a server calls functions of the program `giulia`, and it reads the requests that the client in `giulia` sends. So it needs the `giulia` of its own version. A store keeps this file, and
[Server.c](../../../runtime/Server.c) uses it ([decision 278](../../design/architecture-decisions.md#278-a-store-runs-its-own-giulia)):

- **Each start of a store with a folder `server` goes on in the file `giulia` of the store,** whichever `giulia` the person started. So a person can compile the one of the clone again while the server runs.
- **When the two files differ,** the start runs the one of the store, and says so. Only a program with exactly the version in `server/runtime-version` replaces it.
- **The first start copies `tools/` from the clone into the store,** because the first instance reads the tools of an agent beside the program that runs. A start from a clone also does this for an older store without them.
- **The server writes a warning** when it runs with another version than the one in `server/runtime-version`. This happens when `giulia` is older than the source of the clone at the first start. After a new compile, the next start puts the right
  program into the store.
- **An older store has no `server/runtime-version`.** Its server can not know which version it needs, because the line `maker` in `server/source` changes when another version runs it. The start then uses the file of the store, which is the one that ran last.

## What a seed holds

The program of the server is a loop of two functions: `make_state()` prepares the server, and each call of `advance` waits for one event. A seed has the code of each function that these
two reach, in five files ([decision 81](../../design/architecture-decisions.md#81-a-seed-is-the-code-of-a-server-with-the-slots-of-the-store-that-wrote-it)):

| File | What it holds |
| --- | --- |
| `code` | a [block](../compiler/machine-code.md), which is the machine code of one function, for each of these functions, in the order of their slots |
| `table` | the header, the slot and the place of each block, and the names of the types and of the methods |
| `source` | the hash of the program, of the compiler and machine that made the code, and of the code that makes a block. Then a line for each function of the compiler: its name as `show` writes it, and the hash of its text for LLVM. |
| `blocks` | for each block of `code` the hash of what made it, which covers the hash of its text for LLVM, and what a store keeps behind a block: the sizes of its frames and the table of its calls. The folder `server` of a store and the seed of the tests do not have this file. |
| `llvm-version` | [the version of LLVM](#the-version-of-llvm) that made the code |

With `--profile`, `write-seed` also puts the table of its calls behind each block, and writes a file `slots` in place of `blocks`, with the name of each function in the store. This server can take samples of itself ([profile.md](../runtime/profile.md#the-profile-of-the-server)).

A slot is the number of a function in a store. A block holds the slots that it calls, so a seed keeps the numbers of the store that wrote it, and its server has a program table of its own.

## When git needs a new seed

`giulia write-seed <branch> <folder>` writes the seed of a branch into a folder. For the branch `server` of a clone, this is the code that the server of the clone runs. Git needs a new
seed when a clone can not start with the old one:

| The change | Why the old seed is not enough |
| --- | --- |
| the server uses a new part of the language | the compiler in the old seed refuses the source |
| a new store gives its things other slots, for example because a function of the language uses one more type | a store that the old seed makes numbers the slots in another order |
| the files of a seed, or the description of a type in the machine code, get a new form | the run process of the commit can not read the old seed |
| the store gets a new form | the new server refuses the store that the old seed makes |

[build-guide.md](../../guide/build-guide.md#a-new-seed) has the steps for each of them. The test "the seed in git starts a clone of this commit" in [CloneTest.jl](../../../test/CloneTest.jl) fails for a
commit that needs a new seed and has none.

## The seed in git

The seed in git has about 5 MB with the code of about 5,300 functions (2026-12-25). Nine tenths of it are the file `code`. The row "the seed in git" of
[record.tsv](../../../measure/record.tsv) has the size of the last record, which is at most 1 % away.

- **The cost of a new seed:** git keeps each version. On 2026-12-26, `main` had more than 100 versions of `code`, with about 20 MB in the repository.
- **Two branches with a new seed** can not merge their seeds, because the files hold machine code. Each branch makes its seed again after its merge with `main`, and they
  [land one after the other](../../guide/testing-guide.md#the-land-on-github).

## The seed of the tests

The tests start the server from the build of Julia. `julia --project --threads auto server/build.jl` writes `build/giulia` and `build/seed/`. The
folder `build/` has no `server/groups`, so a store of a test has no branch `server`, and starts with the code that Julia wrote.
[build-guide.md](../../guide/build-guide.md) has the steps.

## The files

| File | What it does |
| --- | --- |
| [Seed.gl](../../../server/Seed.gl) | writes a seed, and does the rounds of the first start |
| [SeedBlocks.gl](../../../server/SeedBlocks.gl) | the file `blocks`: writes it, checks it, and finds the block for a text |
| [Llvm.gl](../../../server/Llvm.gl) | opens the library of LLVM, and reads the file `llvm-version` |
| [make-seed.sh](../../../server/make-seed.sh) | makes a new seed for git with LLVM 22 |
| [Server.c](../../../runtime/Server.c) | loads the code from the folder `server` of the store, or from the seed beside the program |
| [ServerBuild.jl](../../../src/ServerBuild.jl), [build.jl](../../../server/build.jl) | the build of the server with the Julia package, for the tests |
| [seed/](../../../seed/) | the seed in git |

## Limits of today

- A seed has the code for x86-64 only.
- A change of the server that needs a new part of the language needs [two commits](../../guide/build-guide.md#a-new-seed).
- No test starts a clone from a seed that `write-seed` just wrote.
- Steps 5 and 6 of the plan [the-system-needs-no-julia.md](../../../plan/pending/the-system-needs-no-julia.md) are open: the tests of the server
  without Julia, the end of the Julia package, and the proof.
