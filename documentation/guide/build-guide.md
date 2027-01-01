# The builds

> **Kind:** procedure · **For:** developer · **Status:** current · **Stands on:** [setup-guide.md](setup-guide.md), [runtime.md](../package/runtime/runtime.md)

Giulia has five things that are built. This guide says how to build each one, and when a build is needed.

| What | Command | When |
| --- | --- | --- |
| the program `giulia` | `sh runtime/compile.sh <path>` | before the first start of a server, and after a change of `runtime/`, for example by a `git pull`. The server copies its own file into the store. The server in Julia makes the file itself. |
| the compiler as machine code in Julia | Julia builds the package | after a change of `compiler/` or `src/`, at the next load of the package |
| the server in the language, for the tests | `julia --project --threads auto server/build.jl` | the tests do it themselves; the build keeps the code of each function that did not change |
| the seed in git | `sh server/make-seed.sh <new folder>` | when a clone can not start with the old seed ([below](#a-new-seed)) |
| an executable | `giulia build <branch> <function> <file>` | by an agent, for a person who runs the program |

## The program `giulia`

1. Run `sh runtime/compile.sh giulia`. More arguments go to `cc`, such as `-DTEST_POINTS`.
2. The script compiles each C file of `runtime/`, links the small run process of an executable, puts its bytes into `giulia`, and links `giulia`.
3. The script writes `giulia.new` and then gives it the name. So a process that runs the old file keeps it.

`giulia runtime-version` prints the hash of the sources and of the options that made the file. Another C compiler gives the same version. [executable.md](../package/runtime/executable.md#the-small-run-process)
says why `giulia` carries a second program.

## The server in the language, for the tests

1. Run `julia --project --threads auto server/build.jl`.
2. The script writes `build/giulia` and `build/seed/`, with the code of each function of `compiler/` and `server/`. It copies the files of the
   tools of an agent into `build/tools/`, because the first start of an instance reads them from the folder of the program `giulia`. A merge from the branch `giulia-parser` or `giulia-compiler` reads the files that
   `parser/groups` and `parser/compiler-groups` name there, so the script copies them into `build/parser/`, `build/compiler/` and `build/server/`.
3. Start it with `build/giulia start <folder>`.

The folder `build/` has no `server/groups`, so a store of a test has no branch `server`, and starts with the code that Julia wrote.

## A new seed

A clone starts from the seed in the folder `seed/` of the repository. [seed.md](../package/server/seed.md) says what the seed is, and
[why a change can need a new one](../package/server/seed.md#when-git-needs-a-new-seed). The script [make-seed.sh](../../server/make-seed.sh) makes it from the source of the clone that it lies in:

```bash
sh server/make-seed.sh /var/tmp/new-seed     # a new folder
cp /var/tmp/new-seed/seed/* seed/
```

It starts a copy of the source with the folder `seed/` of this clone, writes the seed of this server with `giulia write-seed`, and starts again with the new seed, until two seeds are equal.

**LLVM 22 makes the seed in git,** and the script stops without it. A first start takes a block of machine code from the seed only with the version of LLVM that made it, and Ubuntu 26.04 and GitHub have LLVM 22. With
another version, the first start compiles the whole server. No block comes from the seed before. [CloneTest.jl](../../test/CloneTest.jl) fails when another version made the seed in git.

**A new store gives its things other slots,** for example because a function of the language uses one more type. Run the script, and put the new seed into the commit of the change.

**The server starts to use a new part of the language.** The old seed can not compile the server, so this change needs two commits:

1. Make a commit in which the compiler learns the new part, and no code of the server uses it.
2. Run the script with the source of this commit.
3. Make a second commit in which the server uses the new part. Put the new seed into this commit.

**The files of the seed, the description of a type in the machine code, or the store get a new form.** No clone of the commit can start with the old seed:

1. Build the server with Julia ([above](#the-server-in-the-language-for-the-tests)). The build writes a seed into `build/seed/`.
2. Copy the files of this folder into `seed/`.
3. Run the script, and put the new seed into the commit of the change.

**Test the seed before the land.** Run [CloneTest.jl](../../test/CloneTest.jl) by its name: a run without a name leaves it to GitHub. Its test "the seed in git starts a clone of this commit"
fails for a commit that needs a new seed and has none.

## An executable

1. Start the server ([setup-guide.md](setup-guide.md#start-the-server)). The server in Julia refuses `build`.
2. Run `store/giulia build main 'count_words(Vector{String})' count-words`.
3. Read the answer. It names the program, the count of the functions, the size, and the C libraries that the file needs. When a check fails, the
   answer names the problem, and the build writes no file.
4. Run `./count-words notes.txt` on a Linux system with the same processor.

For a file that runs on each x86-64 processor, add `--processor x86-64` to the command
([command-reference.md](command-reference.md#the-processor-of-an-executable)).

For a smaller file, add `--small` to the command ([command-reference.md](command-reference.md#a-small-executable)). Do not run `strip` on the file. It removes the program.
[executable.md](../package/runtime/executable.md) has the form of the file and each end of a run.
