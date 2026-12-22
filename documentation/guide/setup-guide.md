# The setup

> **Kind:** procedure · **For:** user, developer · **Status:** current · **Stands on:** [system-anatomy.md](../design/system-anatomy.md)

This guide says what a machine needs for Giulia, how to start a server for a store, and how to give it the first commands.

## What the machine needs

| Need | For | Detail |
| --- | --- | --- |
| Linux on an x86-64 processor | all | no other system and no other processor |
| a C compiler with the name `cc` | all | it compiles the program `giulia` |
| SQLite 3 | both servers | the library `libsqlite3.so.0`. Ubuntu has it in the package `libsqlite3-0`. |
| LLVM with a version from 20 to 23 | both servers | Ubuntu has it in the packages `libllvm20` to `libllvm23`. The variable `GIULIA_LLVM` names another library. |
| `git` and `sh` | `load`, the build | |
| Julia 1.14 | the server in Julia, and the tests | not for the server in the language |
| SDL2 | the test of a window | the library `libSDL2-2.0.so.0`. Ubuntu has it in the package `libsdl2-2.0-0`. Without it, the tests skip this one. |

An executable that `giulia build` wrote needs none of these. It needs the GNU C library 2.34 or newer and the C libraries that its program calls.

## Start the server in Julia

This server is the one that agents use today.

1. Start the server with a folder for the store:

   ```
   julia --threads=auto --project=<giulia> -m Giulia store &
   ```

2. Wait for the line `The server is ready. Its command is …/store/giulia`.

The first start builds the Julia package, which compiles the compiler one time. The server puts the command `giulia` into the folder of the store.

## Start the server in the language

This server needs no Julia. A clone starts it from the machine code in the folder `seed/`.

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
that has its own server starts in 0.11 s.

Do not start two servers for one store. The second one ends with the message `another server has this store open`.

## The first commands

Each store has a command of its own: the file `giulia` in its folder. A new store has the branch `main` with an empty program.

```
store/giulia branch agent-a main
store/giulia set agent-a --from 1 < program.gl   # the changes, the errors, and the results of the tests
store/giulia test agent-a                        # the results again, with the names of what compiled and of what ran
store/giulia show agent-a                        # the whole program as one text
store/giulia merge agent-a main                  # brings the edits of `agent-a` into `main`
```

[command-reference.md](command-reference.md) lists each command. [agent-tools.md](../design/agent-tools.md) says how an agent works with them.

## Stop a server

A server has no command that stops it. End its process with a signal. The keeper and the instances of the server in the language end with it. A
program that runs ends its step first, and then it stops.

## A store of another version

A store that a clone made has its own server in its folder `server/`. Each start uses this server, also a start with the program `giulia` of a newer clone. So a newer
version of Giulia needs a new folder today. Save each program into a git repository with the old server, and load it with the new one
([git.md](../package/server/git.md)). A branch that you do not save stays behind.

A store has a number for its form ([store.md](../package/server/store.md)). A store without its own server, such as one of the tests, can meet a server that needs another number. The
server then refuses it, and the message names both numbers.

[A plan](../../plan/pending/a-store-takes-a-new-version-of-giulia.md) gives a store the way to a new version.
