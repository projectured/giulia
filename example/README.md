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
| [shop.gl](shop.gl) | writes the receipt of a shop; the [demonstrations](#demonstrations) edit this program | `main()` |

Four more scripts demonstrate what is special about Giulia:

| Script | What it shows |
| --- | --- |
| [edit-mandelbrot.sh](edit-mandelbrot.sh) | [only the changed functions are compiled](#incremental-compilation) |
| [test-shop.sh](test-shop.sh) | [only the affected tests run, and the cause of a failure is found](#incremental-testing) |
| [merge-branches.sh](merge-branches.sh) | [two agents change the same program at once](#two-agents-at-once) |
| [update-instance.sh](update-instance.sh) | [a running process gets a new version of its program](#a-process-that-keeps-running) |

## Trying them

Install [what Giulia needs](../documentation/guide/setup-guide.md#what-the-machine-needs), then run these commands in this folder.

**1. Start a store.** The store is a folder that holds the programs and the server that compiles them. One store is enough for all examples:

```sh
sh start-store.sh ~/store
```

The first start compiles the server, which takes about half a minute. Later starts take about 0.1 seconds. The server keeps running in the background; the script prints the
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

## Demonstrations

Each of these scripts takes a store with a running server, prints every command that it runs, and deletes its branches at the end. The times and some of the counts depend on your machine
and on what the store already contains.

### Incremental compilation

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

### Incremental testing

`test-shop.sh` sends `shop.gl` to the store, makes a mistake in one function, and corrects it. The answer to each edit already contains the test results, and nobody chooses which tests to
run: Giulia knows which functions each test called.

```
$ sh test-shop.sh ~/store
…
# The tests that ran after each edit:
the whole program                  ran 8 of 8 tests in   59 ms: 8 passed, 0 failed
another comment                    ran 0 of 8 tests in   10 ms: 8 passed, 0 failed
a mistake in get_shipping          ran 4 of 8 tests in   21 ms: 7 passed, 1 failed
the correct text again             ran 0 of 8 tests in   10 ms: 8 passed, 0 failed
```

After the mistake, the script asks `giulia explain` why the test fails. The answer names the first call that returned something different than in the last program that passed: `get_shipping(5000)`
returned 0 before, and returns 500 now.

### Two agents at once

In `merge-branches.sh`, two agents work on `shop.gl` at the same time, each in its own branch. Agent A renames `get_shipping` to `get_shipping_cost`. Agent B does not know this, and adds a function
that calls `get_shipping`. After both branches are merged, the new function calls the renamed one:

```julia
function is_shipping_free(items::Vector{Item})::Bool
    return get_shipping_cost(get_total(items)) == 0
end
```

In git, the same two edits also merge without a conflict, but the result is broken, because it still calls `get_shipping`. In Giulia, a call refers to the function itself and not to its name.

The table at the end shows that the merges compile nothing and run no tests, because the results from the two branches are reused.

### A process that keeps running

`update-instance.sh` starts a process that runs `shop.gl`, and puts three things into a shopping cart. It then changes the text of the receipt, and gives the new version to the process. The
process does not restart: the cart is still there, and its receipt has the new text.

At the end, the script copies the process, together with a list of 5,000,000 numbers (40 MB). The copy shares this memory, so it needs only about 2 MB of its own. A change in the copy does not
affect the original.

## A program that changes itself

`change-itself` has a function `print_number` that prints a number. The program replaces this function while it runs, and the new version prints the next number. Then it goes back to the previous
version, changes again, and writes its own executable. The next run therefore starts with the new version:

```
$ ~/change-itself
The program starts with version 5
  The number is 0.
The program changed itself to version 6
  The number is 1.
The program went back to version 5
  The number is 0.
The program changed again to version 6
  The number is 1.
The store has version 6 in the branch change-itself-1, and the next run starts with it.
$ ~/change-itself
The program starts with version 6
  The number is 1.
...
```

All lines of a run come from one process, which never restarts. `print_number` itself writes the lines with a number, so each of them shows the code of the version that runs.

The program contains the Giulia compiler. Add the functions that it needs to the store once, then build it like the other examples:

```sh
~/store/giulia merge giulia-compiler main --only edit_program ProgramEdit EditException change_program ChangeException get_program_version build_program BuildException --with-used
sh build.sh ~/store change-itself.gl ~/change-itself
~/change-itself
```

The merge takes about 12 seconds, and the first build up to 20 seconds, because it compiles the whole compiler. Later builds of this and the other examples take less than a second. A run takes about 0.6 seconds. The executable is about 7 MB, because the compiler is in it.

A run uses four functions:

1. `get_program_version` returns the number of the version that the process runs. Each version is a program of the store, and its number never changes.
2. `edit_program` checks and compiles the new text of `print_number`, and saves it in the store as a new version. The process does not change yet.
3. `change_program` switches the running process to the version with the given number, in less than a millisecond. The next call of `print_number` runs the code of that version. The number can be that
   of an older version, so the same function also goes back.
4. `build_program` writes the executable of the new version over the old file. It compiles only `print_number`; everything else is already in the store.

`print_number` is marked `@noinline`, so its code is not copied into its callers. This matters because `main` is still running when the program changes, and a running function must keep its code.

The program does not need the server, but it does need the store that built it, in the same place. Without the store, it exits with an error. The runs save
their versions in one branch of the store, `change-itself-1`; `~/store/giulia show change-itself-1 print_number` prints the function as it is now. To start again from 0, build the example
again. It then uses a new branch, `change-itself-2`.

## Changing an example

Edit the file and run `build.sh` again with the same store. If the program has an error, the script prints it with its line and does not write the executable.
