# The setup

> **Kind:** procedure · **For:** user, developer · **Status:** current · **Stands on:** [system-anatomy.md](../design/system-anatomy.md)

This guide says what a machine needs for Giulia, how to start a server for a store, and how to give it the first commands.

## What the machine needs

| Need | For | Detail |
| --- | --- | --- |
| Linux on an x86-64 processor | all | no other system and no other processor |
| a C compiler with the name `cc` | all | it compiles the program `giulia` |
| SQLite 3 | the server | the library `libsqlite3.so.0`. Ubuntu has it in the package `libsqlite3-0`. |
| LLVM with a version from 20 to 23 | the server | Ubuntu has it in the packages `libllvm20` to `libllvm23`. The variable `GIULIA_LLVM` names another library. |
| `git` and `sh` | `load`, a git branch that follows, the build | |
| Julia 1.14 | the tests of Giulia, and the server in Julia | A person who only uses Giulia does not need it. |
| SDL2 | the test of a window | the library `libSDL2-2.0.so.0`. Ubuntu has it in the package `libsdl2-2.0-0`. Without it, the tests skip this one. |

An executable that `giulia build` wrote needs none of these. It needs the GNU C library 2.34 or newer and the C libraries that its program calls. These can also lie in the folder `lib` beside the folder of the executable.

## Start the server

The server is a program of Giulia. A clone starts it from the machine code in the folder `seed/`.

1. Compile the program in C:

   ```
   sh runtime/compile.sh giulia
   ```

2. Start the server with a folder for the store:

   ```
   ./giulia start store &
   ```

3. Wait for the line `The server is ready. Its command is …/store/giulia`.

The first start of a clone compiles the server from the source of the clone, in two or three rounds ([seed.md](../package/server/seed.md)). A store
that has its own server starts in about 0.1 s.

The server puts the command `giulia` into the folder of the store.

Do not start two servers for one store. The second one ends with the message `another server has this store open`.

## The first commands

Each store has a command of its own: the file `giulia` in its folder. A new store has the branch `main` with an empty program,
and the branch `server` with the program of the server. The first instance adds the branch `tools` with the tools of an agent. Leave `server` and `tools` as they are.

```
store/giulia branch agent-a main
store/giulia set agent-a --from 1 < program.gl   # the changes, the errors, and the results of the tests
store/giulia test agent-a                        # the results again, with the names of what compiled and of what ran
store/giulia show agent-a                        # the whole program as one text
store/giulia merge agent-a main                  # brings the edits of `agent-a` into `main`
```

The folder `library/` of the clone has functions of Julia that the language itself does not have, such as `startswith` and `clamp`. Two commands bring them into
the program of a branch ([library.md](../package/library/library.md#a-program-takes-the-library)):

```
store/giulia load library library                # into the branch `library`
store/giulia merge library main
```

The file [example/cart.gl](../../example/cart.gl) of the clone is a small program for a first try. [command-reference.md](command-reference.md) lists each command.
[agent-guide.md](agent-guide.md) is the text that an agent reads before it works with them, and [agent-tools.md](../design/agent-tools.md) says why they have their form.

## A program for the command line

[example/hanoi.gl](../../example/hanoi.gl) solves the towers of Hanoi. It reads the number of disks from the command line with `parse`, and prints each step with `println`.
The script [example/hanoi.sh](../../example/hanoi.sh) shows each command on the way to an executable: it starts a server in a new folder, puts the program into the branch `main`,
builds the file `hanoi` and runs it.

```
sh example/hanoi.sh ~/hanoi 3
```

The last lines are the steps for three disks:

```
Move disk 1 from A to C
Move disk 2 from A to B
Move disk 1 from C to B
Move disk 3 from A to C
Move disk 1 from B to A
Move disk 2 from B to C
Move disk 1 from A to C
```

- The function that `giulia build` names gets the arguments of the command line as a `Vector{String}`.
- The file needs no server and no Giulia, so `~/hanoi/hanoi 10` works after the script stopped its server.
- `~/hanoi/hanoi 3x` ends with the exit code 1 and the message of the exception: `hanoi: invalid base 10 digit 'x' in "3x"`.

## Stop a server

A server has no command that stops it. End its process with a signal. The keeper and the instances of the server end with it. A
program that runs ends its step first, and then it stops.

[operation-guide.md](operation-guide.md) explains how to run the server as a service, how to back up and restore a store, and how to limit its disk space and memory.

## The server in Julia

The Julia package has a second server. It serves only the tests and the random comparisons, and it goes away with the package
([the plan](../../plan/pending/the-system-needs-no-julia.md)). A person who works on Giulia starts it with this command:

```
julia --threads=auto --project=<giulia> -m Giulia store &
```

The two servers have two forms of a store, so each one needs a folder of its own ([store.md](../package/server/store.md)).

## A store of another version

A store that a clone made has its own server in its folder `server/`. Each start uses this server, also a start with the program `giulia` of a newer clone. So a newer
version of Giulia needs a new folder today. Save each program into a git repository with the old server, and load it with the new one
([git.md](../package/server/git.md)). A branch that you do not save stays behind.

A store without its own server, such as one of the tests, can meet a newer server. This server keeps all programs and branches, and computes the rest again
([store.md](../package/server/store.md#the-two-kinds-of-tables)). It refuses a store with a form up to 106, which is from a version before this rule.

[A plan](../../plan/pending/a-store-takes-a-new-version-of-giulia.md) gives a store the way to a new version.
