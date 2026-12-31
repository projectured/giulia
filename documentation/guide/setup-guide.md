# The setup

> **Kind:** procedure · **For:** user, developer · **Status:** current · **Stands on:** [system-anatomy.md](../design/system-anatomy.md)

This guide explains what Giulia needs from your machine, how to start a server for a new store, and how to run your first commands.

## What the machine needs

| Requirement | Needed for | Details |
| --- | --- | --- |
| Linux on x86-64 | everything | Other operating systems and processors are not supported. |
| a C compiler called `cc` | everything | It compiles the program `giulia`. |
| SQLite 3 | the server | The library `libsqlite3.so.0`, in the Ubuntu package `libsqlite3-0`. |
| LLVM 20 to 23 | the server | In the Ubuntu packages `libllvm20` to `libllvm23`. To use another library, set the variable `GIULIA_LLVM`. |
| `git` and `sh` | `load`, git branches that follow a branch, and building Giulia | |
| Julia 1.14 | the tests of Giulia, and the server in Julia | You do not need Julia to use Giulia. |
| SDL2 | the test that opens a window | The library `libSDL2-2.0.so.0`, in the Ubuntu package `libsdl2-2.0-0`. The test is skipped if it is missing. |

Executables written by `giulia build` need none of this. They need the GNU C library 2.34 or newer, and the C libraries that the program calls. You can also ship these C libraries
with the executable, in a folder `lib` next to the folder that contains the executable.

## Start the server

The server is itself a Giulia program. A clone starts it from the machine code in the folder `seed/`.

1. Compile the C program:

   ```
   sh runtime/compile.sh giulia
   ```

   After each `git pull`, compile it again. If `giulia` is older than the source in the clone, the server of a new store prints a warning, and commands can
   fail with `could not load symbol`. A store that you already have [keeps its own version](#a-store-of-another-version).

2. Start the server with a folder for the store. The folder is created if it does not exist:

   ```
   ./giulia start store &
   ```

3. Wait until it prints `The server is ready. Its command is …/store/giulia`.

The first start compiles the server from the source in the clone, in two or three rounds ([seed.md](../package/server/seed.md)), which takes up to half a minute. Later starts of the same store
take about 0.1 seconds.

Only one server can open a store at a time. A second one exits with the message `another server has this store open`.

## The first commands

The server puts a command called `giulia` into the folder of the store. Use this one for everything except starting the server.

A new store has two branches: `main`, with an empty program, and `server`, with the program of the server. The first instance that you start adds a third one, `tools`, with the tools
for agents. The first merge from the branch `giulia-parser` creates that branch, which holds [the parser for a program](../package/parser/parser.md). Do not change these three branches.

```
store/giulia branch agent-a main                 # create a branch
store/giulia set agent-a --from 1 < program.gl   # add code; prints the changes, the errors and the test results
store/giulia test agent-a                        # print the test results again, with what was compiled and run
store/giulia show agent-a                        # print the whole program
store/giulia merge agent-a main                  # bring the changes of agent-a into main
```

For a first try, use the small program [example/cart.gl](../../example/cart.gl) from the clone.

`store/giulia help` lists all commands, and `store/giulia help <command>` explains one of them. [command-reference.md](command-reference.md) has all the details. If agents will write your program,
let them read [agent-guide.md](agent-guide.md) first; [agent-tools.md](../design/agent-tools.md) explains why the commands work the way they do.

### Add the library

The folder `library/` of the clone contains functions of Julia that are not built into the language, such as `startswith` and `clamp`. To use them, load the library into a branch of its own
and merge it into your program ([library.md](../package/library/library.md#a-program-takes-the-library)). Here, `<giulia>` is the folder of your clone:

```
store/giulia load <giulia>/library library
store/giulia merge library main
```

`load` reads the whole git history of the clone, so it can take one to two minutes. Its answer lists many old commits under `skipped`; you can ignore them.

## A program for the command line

The folder [example/](../../example/) has small programs, and two scripts that make executables of them:

| File | What it is |
| --- | --- |
| [hello.gl](../../example/hello.gl) | prints `Hello, world!` |
| [zero.gl](../../example/zero.gl) | returns 0, which becomes the exit status |
| [hanoi.gl](../../example/hanoi.gl) | solves the Towers of Hanoi: it reads the number of disks from the command line with `parse`, and prints each step with `println` |
| [hello-window.gl](../../example/hello-window.gl) | opens a window with the text `Hello, world!` |
| [mandelbrot.gl](../../example/mandelbrot.gl) | shows the Mandelbrot set in a window: the wheel of the mouse zooms, and a drag with the left button moves the picture |
| [start-store.sh](../../example/start-store.sh) | starts the server of a store, and returns when it is ready |
| [build.sh](../../example/build.sh) | builds an executable of a program in one file |

Start a store once, and build as many programs with it as you like:

```
sh example/start-store.sh ~/store
sh example/build.sh ~/store example/hello.gl hello
./hello
```

The last command prints `Hello, world!`. The script runs the function `main()` of the program. If the program starts with another function, name it with the types of its arguments:

```
sh example/build.sh ~/store example/hanoi.gl hanoi 'solve_hanoi(Vector{String})'
./hanoi 3
```

The output is the steps for three disks:

```
Move disk 1 from A to C
Move disk 2 from A to B
Move disk 1 from C to B
Move disk 3 from A to C
Move disk 1 from B to A
Move disk 2 from B to C
Move disk 1 from A to C
```

- `build.sh` puts the program into a new branch, builds the executable, and deletes the branch. So the programs in one store do not affect each other, and each one can have its own `main()`.
  The branch starts with the program of the branch `main`, so a program can use what you merged into `main`, such as [the library](#add-the-library).
- The two programs with a window load C libraries from the system when they run. On Ubuntu, `sudo apt install libsdl2-2.0-0 libsdl2-ttf-2.0-0 fonts-dejavu-core` installs what they need.
  `mandelbrot` needs only the first package. Press Escape to end them.
- The function that you pass to `giulia build` receives the command line arguments as a `Vector{String}`.
- The executable needs neither a server nor Giulia. `./hanoi 10` still works after you stop the server.
- If the program throws an exception, the executable prints the message and exits with status 1. For example, `./hanoi 3x` prints `hanoi: invalid base 10 digit 'x' in "3x"`.

## Read the program in git

With one command, a git branch follows a branch of the store. In this example, the branch `program` of the repository in the current folder follows `main`, and the store is the folder `store`:

```sh
git init                                           # if the folder is not a repository yet
echo /store/ >> .gitignore                         # keep the store out of the repository
store/giulia branch-settings main git=.:program:
git log -p program
```

From then on, every change of `main` becomes a commit, with the text of the option `--message`. In git, every definition has a small number after its name, such as `get_total₅₄₃₅`,
so that the program can be loaded from git with the same definitions.

Giulia never pushes; run `git push origin program` when you want to. Do not check out this branch: while it is checked out, Giulia cannot commit to it, and the commits wait. For
the other forms of the setting, see [the command reference](command-reference.md#a-git-branch-that-follows).

## Stop a server

There is no stop command. Send a signal such as `SIGTERM` to the server process. Its other processes and its instances end with it, and so does a program started with `giulia run`, after it has
finished its current step.

[operation-guide.md](operation-guide.md) explains how to run the server as a service, how to back up and restore a store, and how to limit its use of disk and memory.

## A store of another version

A store that was created from a clone contains its own server, in the folder `server/`, and always uses it. It also contains the `giulia` that belongs to this server. So
the store keeps working after you update the clone. Start it as before: a newer `giulia` from the clone runs the one in the store, and prints a line that says so.

Two problems can occur in an older store, which has no file `server/runtime-version`. In both cases, your programs are not affected:

- **Commands fail with `could not load symbol`.** The `giulia` in the store is older than its server. Stop the server, copy the `giulia` of the clone into the store, and start the server
  again. The start prints the exact command.
- **Every command prints only the usage text.** A newer `giulia` has replaced the one that belongs to the server. Check out the commit that you created the store with, compile `giulia`, and copy
  it into the store.

To use a newer version of Giulia, you need a new store:

1. With the old store, save every program that you want to keep into a git repository, or let git follow its branch.
2. Compile `giulia` in the new clone, or again after a `git pull`, and start a new store with it.
3. Load the programs from git ([git.md](../package/server/git.md)).

Branches that you do not save stay behind in the old store.

A store without its own server, such as one created by the tests, can be opened by a newer server. The server keeps all programs and branches and recomputes the rest
([store.md](../package/server/store.md#the-two-kinds-of-tables)). Stores up to form 106, which are older than this rule, are refused.

[A plan](../../plan/pending/a-store-takes-a-new-version-of-giulia.md) describes how a store will be able to move to a new version.

## The server in Julia

The Julia package contains a second server, which only the tests and the random comparisons use. It will be removed together with the package
([the plan](../../plan/pending/the-system-needs-no-julia.md)). If you work on Giulia, start it like this:

```
julia --threads=auto --project=<giulia> -m Giulia store &
```

The two servers store their data in different forms, so each one needs a folder of its own ([store.md](../package/server/store.md)).
