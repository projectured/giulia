# The seed and the start of a clone

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [server.md](server.md), [machine-code.md](../compiler/machine-code.md)

The server in the language is a program of the language. So a machine needs its machine code before it can compile anything. The folder
[seed/](../../../seed/) of the repository holds this code. A seed is three files
([decision 81](../../design/architecture-decisions.md#81-a-seed-is-the-code-of-a-server-with-the-slots-of-the-store-that-wrote-it)):

| File | What it holds |
| --- | --- |
| `code` | a block for each function that `make_state()` and `advance` reach, in the order of their slots |
| `table` | the header, and the slot and the place of each block |
| `source` | the hash of the program, of the compiler and machine that made the code, and of the code that makes a block. Then a line for each function of the compiler: its name as `show` writes it, and the hash of its text for LLVM. |

A block holds the numbers of the slots that it calls. So a seed keeps the numbers of the store that wrote it, and its server has a program table of its own.

## The first start of a clone

The first start of a clone goes in rounds ([decision 82](../../design/architecture-decisions.md#82-a-clone-compiles-its-server-until-the-compiler-gives-its-own-code)):

1. `runtime/Server.c` finds no folder `server` in the store, so it loads the seed beside the program `giulia`.
2. The folder of the program has `server/groups`. A copy of the server gives the branch `server` the files that this list names. It writes the code of
   this branch into the folder `server` of the store (`server/Seed.gl`). One write stores the program and gives it to the branch, so a start that ends early leaves no
   part of the branch, and the next start is a first start again.
3. The server starts again with this code. When the compiler that made the code has another hash than the new compiler, the new one compiles the branch again.
4. When the result has the bytes of the code before it, the server is ready. Else it starts one more time, and the third result must have the bytes of the second one.

The second round finds the blocks of the first one in the store, so it compiles only the functions whose text for LLVM changed. The key of a block holds the hash of `Llvm.gl`, `CodeBlock.gl` and
`CallTable.gl` of `server/`. After an edit of one of them, the second round compiles the whole server again until git has a new seed.

A store that has its own server starts in 0.11 s. A clone of this commit is ready after two rounds: in 4.2 to 4.7 s on 2 cores, and in 22.9 s on 1 core of
a full machine. An error in the source stops the start, and the answer names the error.

A store can have an empty branch `server`, for example one that an older server left when its first start ended early. The server does not start with an empty program, so no command can
delete the branch. The start then gives the branch the files of the clone, and writes a line that says so.

## A new seed

`giulia write-seed server seed` writes the seed of the branch `server` into a folder. When the server starts to use a new part of the
language, the old seed can not compile the server. Such a change needs two commits:

1. The compiler learns the new part, and no code uses it. A clone of this commit starts with the old seed, and its `write-seed` gives the new seed.
2. The server uses the new part, and the commit has the new seed.

The test "the seed in git starts a clone of this commit" in [CloneTest.jl](../../../test/CloneTest.jl) fails for a commit that needs a new seed and has none.
A run of the tests without a name leaves this file to GitHub, so run it by its name before the land. A probe showed both commits with the operator `%`.

A change that gives a new store other slot numbers needs a new seed too, such as a type that the code of a function of the language uses: then
a store that the old seed makes numbers the slots in another order. The new seed is the second seed of a chain: a clone starts with the old seed
and writes a seed, and a second clone starts with this seed and writes the new one.

When a change gives the files of the seed a new form, such as the names of the types after the entries of the table, the run process of the commit can
not read the old seed. Then a clone starts from the seed of the build of Julia, in `build/seed/`, and its `write-seed` gives the new seed. One commit
has the change and the new seed.

## The seed in git

The seed in git has the code of 4,820 functions in 4,635,486 bytes: `code` has 4,226,875 bytes, `table` 84,839 with the names of the types and of the methods, and `source`
323,772. The numbers are those of the seed of 2026-12-25, and they change with each new seed.

## The seed of the tests

The tests start the server from the build of Julia. `julia --project --threads auto server/build.jl` writes `build/giulia` and `build/seed/`. The
folder `build/` has no `server/groups`, so a store of a test has no branch `server`, and starts with the code that Julia wrote.
[build-guide.md](../../guide/build-guide.md) has the steps.

## The files

| File | What it does |
| --- | --- |
| [Seed.gl](../../../server/Seed.gl) | writes a seed, and does the rounds of the first start |
| [Server.c](../../../runtime/Server.c) | loads the code from the folder `server` of the store, or from the seed beside the program |
| [ServerBuild.jl](../../../src/ServerBuild.jl), [build.jl](../../../server/build.jl) | the build of the server with the Julia package, for the tests |
| [seed/](../../../seed/) | the seed in git |

## Limits of today

- A seed has the code for x86-64 only.
- A change of the server that needs a new part of the language needs two commits, as this document says.
- Steps 4 to 6 of the plan [the-system-needs-no-julia.md](../../../plan/pending/the-system-needs-no-julia.md) are open: the tests of the compiler
  and of the server without Julia, the end of the Julia package, and the proof.
