# Examples

Small programs in Giulia, and two scripts that turn a program into an executable.

| Program | What it does | Start function |
| --- | --- | --- |
| [hello.gl](hello.gl) | prints `Hello, world!` | `main()` |
| [zero.gl](zero.gl) | returns 0, which becomes the exit status | `main()` |
| [cart.gl](cart.gl) | adds up the prices in a shopping cart; it also shows how to write tests | `print_sample_total()` |
| [hanoi.gl](hanoi.gl) | solves the Towers of Hanoi for the number of disks given on the command line | `solve_hanoi(Vector{String})` |
| [hello-window.gl](hello-window.gl) | opens a window that says `Hello, world!` | `main()` |
| [mandelbrot.gl](mandelbrot.gl) | shows the Mandelbrot set in a window, with zoom and pan | `main()` |
| [change-itself.gl](change-itself.gl) | changes itself while it runs, goes back, and writes its own file, so that the next run prints the next number | `main()` |

## Trying them

Install [what Giulia needs](../documentation/guide/setup-guide.md#what-the-machine-needs), then run these commands in this folder.

**1. Start a store.** The store is a folder that holds the programs and the server that compiles them. One store is enough for all examples:

```sh
sh start-store.sh ~/store
```

The first start compiles the server, which takes up to half a minute. Later starts take about 0.1 seconds. The server keeps running in the background; the script prints the
command that stops it.

**2. Build an example and run it:**

```sh
sh build.sh ~/store hello.gl ~/hello
~/hello
```

Both scripts print each command that they run and what it is for, so you can see how Giulia works and run the same commands yourself. In a terminal, the output has colors, unless you set
`NO_COLOR`:

```
# Make a branch for this program, so that the store can hold many programs. It starts with the program of the branch main:
$ ~/store/giulia branch build-4711 main

# Send the file to the branch. The number 1 names the program that the branch has now:
$ ~/store/giulia set build-4711 --from 1 < hello.gl

# Compile the function main() and all that it calls, and write the executable:
$ ~/store/giulia build build-4711 'main()' ~/hello
{"program": 3, "file": "/home/…/hello", "functions": 3, "compiled": 3, "size": 344466, "libraries": [], "safety": 2, "processor": "znver5"}

# Delete the branch, because only this build needs it:
$ ~/store/giulia delete-branch build-4711
```

[The commands](../documentation/guide/command-reference.md) describes all commands of `giulia`.

`build.sh` takes the store, the program and the name of the executable. It uses the function `main()` as the start function. For a program with another start function, name it as the
last argument:

```sh
sh build.sh ~/store cart.gl ~/cart 'print_sample_total()'
~/cart

sh build.sh ~/store hanoi.gl ~/hanoi 'solve_hanoi(Vector{String})'
~/hanoi 3
```

The executable needs neither the store nor Giulia, so you can stop the server and still run it. The exception is [`change-itself`](#a-program-that-changes-itself), which needs its store.

## The examples with a window

These two load SDL2 from the system when they run. On Ubuntu:

```sh
sudo apt install libsdl2-2.0-0 libsdl2-ttf-2.0-0 fonts-dejavu-core
sh build.sh ~/store hello-window.gl ~/hello-window
sh build.sh ~/store mandelbrot.gl ~/mandelbrot
~/mandelbrot
```

`mandelbrot` needs only `libsdl2-2.0-0`. In its window, turn the mouse wheel to zoom at the mouse pointer, and drag with the left button to move the picture. Press Escape to quit either
program.

If a library is missing, the program names it and exits, for example with `could not load library "libSDL2_ttf-2.0.so.0"`. Install the library and run the program again; there is no need to
rebuild it.

## Incremental compilation

The server compiles only what an edit changed. `edit-mandelbrot.sh` demonstrates this: it edits a copy of `mandelbrot.gl` several times, and builds the executable after each edit. It prints its commands, and a table
at the end:

```
$ sh edit-mandelbrot.sh ~/store ~/mandelbrot-edited
…
# What the server compiled for each build:
the whole program                  compiled 26 of 43 functions in   87 ms
a longer comment                   compiled  0 of 43 functions in   23 ms
a picture with 1200 x 800 pixels   compiled  3 of 43 functions in   44 ms
back to 900 x 600 pixels           compiled  0 of 43 functions in   25 ms
other colors                       compiled  1 of 43 functions in   34 ms
```

The 43 functions include those of the language that the program uses, such as the ones that print a number. Returning to an earlier text compiles nothing, because the store still has the
code. Each time covers both the edit and the build of the complete executable.

Your numbers can differ. The times depend on the machine, and the first count depends on the store: functions that the store has already compiled for another program are not compiled again.

The script needs no SDL2, but the executable does. `~/mandelbrot-edited` shows the set with the colors of the last edit.

## A program that changes itself

`change-itself` replaces its own function `get_number` while it runs, goes back to the previous version, changes again, and then writes its own executable. The next run therefore starts with the next number:

```
$ ~/change-itself
get_number() gives 0.
The program changed itself: get_number() gives 1. The change took 224 microseconds.
It went back: get_number() gives 0. The change took 108 microseconds.
It changed again: get_number() gives 1. The change took 28 microseconds.
The program wrote its own file. The next run starts with 1.
$ ~/change-itself
get_number() gives 1.
The program changed itself: get_number() gives 2. The change took 184 microseconds.
It went back: get_number() gives 1. The change took 36 microseconds.
It changed again: get_number() gives 2. The change took 25 microseconds.
The program wrote its own file. The next run starts with 2.
```

All lines of a run come from one process, which never restarts.

The program contains the Giulia compiler. Add the functions that it needs to the store once, then build it like the other examples:

```sh
~/store/giulia merge giulia-compiler main --only edit_program ProgramEdit EditException change_program ChangeException build_program BuildException --with-used
sh build.sh ~/store change-itself.gl ~/change-itself
~/change-itself
```

The merge takes about 12 seconds, and the first build 4 to 8 seconds. The other examples still build in less than a second afterwards. A run takes about 0.6 seconds. The executable is about 7 MB, because the compiler is in it.

A run makes three kinds of calls:

1. `edit_program` checks and compiles the new text of `get_number`, and saves it in the store as a new version of the program. The running process does not change yet.
2. `change_program` switches the running process to the version with the given number. The next call of `get_number` runs the code of that version. The number can be that of a new version or of an
   older one, so the same function also goes back. It compiles nothing, because the machine code of both versions is already in the process.
3. `build_program` writes the executable of the new version over the old file. It compiles only `get_number`; everything else is already in the store.

To go back, the program needs the number of the version that it started with. An edit that changes nothing returns this number.

`get_number` is marked `@noinline`, so its code is not copied into `main`. This matters because `main` is still running when the program changes, and a running function must keep its code.

The program does not need the server, but it does need the store that built it, in the same place. Without the store, it prints the number and exits with an error. The runs save
their versions in one branch of the store, `change-itself-1`; `~/store/giulia show change-itself-1 get_number` prints the function as it is now. To start again from 0, build the example
again. It then uses a new branch, `change-itself-2`.

## Changing an example

Edit the file and run `build.sh` again with the same store. If the program has an error, the script prints it with its line and does not write the executable.
