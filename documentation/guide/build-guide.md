# The builds

> **Kind:** procedure · **For:** developer · **Status:** current · **Stands on:** [setup-guide.md](setup-guide.md), [runtime.md](../package/runtime/runtime.md)

Giulia has five things that are built. This guide says how to build each one, and when a build is needed.

| What | Command | When |
| --- | --- | --- |
| the program `giulia` | `sh runtime/compile.sh <path>` | before the first start of a server, and after a change of `runtime/`. The server copies its own file into the store. The server in Julia makes the file itself. |
| the compiler as machine code in Julia | Julia builds the package | after a change of `compiler/` or `src/`, at the next load of the package |
| the server in the language, for the tests | `julia --project --threads auto server/build.jl` | the tests do it themselves; the build keeps the code of each function that did not change |
| the seed in git | `giulia write-seed server seed` | when the server starts to use a new part of the language |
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
   tools of an agent into `build/tools/`, because the first start of an instance reads them from the folder of the program `giulia`.
3. Start it with `build/giulia start <folder>`.

The folder `build/` has no `server/groups`, so a store of a test has no branch `server`, and starts with the code that Julia wrote.

## A new seed

A clone starts from the seed in the folder `seed/` of the repository. When the server starts to use a new part of the language, the old seed can
not compile the server. Such a change needs two commits:

1. Make a commit in which the compiler learns the new part, and no code of the server uses it.
2. Start a clone of this commit with the old seed. Run `giulia write-seed server seed` with its command.
3. Make a second commit in which the server uses the new part. Put the new seed into this commit.

When a change gives a new store other slot numbers, such as a type that a function of the language uses, a clone with the old seed numbers the
slots in another order. Start a clone with the old seed, and run `giulia write-seed server <folder>`. Start a second clone with this seed, run
`giulia write-seed server seed` with its command, and put this seed into the commit of the change.

When a change gives the files of the seed a new form, or the description of a type in the machine code, the run process of the commit can not read
the old seed. When a change gives the store a new form, the new server refuses the store that the old seed makes. In both cases, start a clone with
the seed of the build, in `build/seed/`, and run
`giulia write-seed server seed` with its command. Put the new seed into the commit of the change.

The test "the seed in git starts a clone of this commit" in [CloneTest.jl](../../test/CloneTest.jl) fails for a commit that needs a new seed and has
none. Run it by its name before the land: a run without a name leaves it to GitHub. [seed.md](../package/server/seed.md) describes the seed and the rounds of a first start.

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
