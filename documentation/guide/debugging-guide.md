# Find a fault

> **Kind:** procedure · **For:** user, developer · **Status:** current · **Stands on:** [testing-guide.md](testing-guide.md), [system-anatomy.md](../design/system-anatomy.md)

This guide says where to look when something does not work. Each section starts with what you see.

## A test of a program does not pass

1. Run `giulia test <branch>`. The answer has the outcome of each test, and the functions that ran.
2. Read the outcome ([runtime.md](../package/runtime/runtime.md#the-run-of-a-test)):

   | Outcome | Where the fault is |
   | --- | --- |
   | `failed`, `stopped`, `stack_full`, `time_over` | in the program |
   | `crashed` | in the compiler, in the machine, or in a C function |

3. For a fault in the program, run `giulia explain <branch> <test>`. The report names the first call that gives another value than in the last
   program where the test passed ([fault-report.md](../package/runtime/fault-report.md)).
4. If you do not believe a result, run `giulia test <branch> --again <test>`. A test under `changed` gave two outcomes with the same code: look for a C function
   with a wrong pure declaration, or for a fault of the store ([command-reference.md](command-reference.md#a-test-runs-again)).
5. Run a function with other arguments in an instance: `giulia start`, and then `giulia evaluate`
   ([instance.md](../package/runtime/instance.md)).

## A program is slow

1. Run `giulia profile <branch> <function>` with a test, or with another function without arguments that does the slow work.
2. Read `where`. A large share of `search` is work for free memory, so look for the method that makes many values. A large share of `c_functions` is time in a C library.
3. Read the first rows of `methods` and `calls` ([command-reference.md](command-reference.md#the-profile-of-a-function)).
4. Change the method, or call it less, and run the command again.

An executable and the server have no profile yet ([profile.md](../package/runtime/profile.md#limits-of-today)).

## A command gives no answer, or a fault

| You see | Cause | Do |
| --- | --- | --- |
| `no server has this store open`, exit code 100 | no server runs for this store, or another user started it (`Permission denied`) | start the server ([setup-guide.md](setup-guide.md)) |
| `the server gave no answer`, exit code 100 | the server ended before it answered | start the server again ([operation-guide.md](operation-guide.md#after-a-crash-or-a-power-failure)) |
| `database or disk is full`, or `No space left on device` | the disk is full | free some space, and start the server again ([operation-guide.md](operation-guide.md#when-the-disk-is-full)) |
| `an offset is outside the code file` | the code file of the store is missing or is not the one of the database, as in an incomplete copy | restore the store from a complete copy or from git ([operation-guide.md](operation-guide.md#restoring)) |
| an answer that names a signal, such as `a fault in the server: the process of the request ended with the signal 9` | the process of this request ended. The server in the language goes on, and the store has the state before the request or after it. | look with `show` whether the store has the edit, and else send the request again. For the signal 9, look at the memory of the machine. |
| `the server gave only a part of the answer`, with the exit code 100 | the process of this request, or the server, ended while it sent the answer | the same as for a signal. |
| `another server has this store open` | a second server for one store | use the first one |
| `the store has the form …` | the store is of another version | [setup-guide.md](setup-guide.md#a-store-of-another-version) |
| `the system has no library of LLVM …` | no LLVM from 20 to 23 | install one, or set `GIULIA_LLVM` |
| a field without a name in a struct, such as `₀::Int` | the program in the store has no name for the field | find each one with `giulia list <branch> "₀"`. Write the whole struct again with `set` from the newest program. Each field gets its name and a new number. |

In the server in Julia, which only the tests and the comparisons use, a crash of the compiler ends the server. Start it again: the store keeps each
program, and the first request of a branch checks its program again.

## A test file of the project does not pass

1. Run the file alone: `julia --project test/runtests.jl <Name>Test`.
2. Read the lines below the name of the file. They have the test, the expression and the values. For a file over its limit, they have the test
   that ran and its lines.
3. If the file passes alone and fails in a full run, look at the load of the machine. The limits are 429 G instructions, 180 s and 3,500 MB for each file, 5,000 MB for `KeptAnswerTest` and `KeptBoundTest`, and 4,500 MB for `QuestionTest` and `SelfCompileTest`.

## A random comparison finds a difference

1. Run the round alone, with its seed: `julia --project test/run-comparisons.jl <kind> 1 --seed <seed>`.
2. Read what the round printed. The first round with a difference shows it, and each other one names the file that holds it. A
   round with kills or times can give its difference only in the run with many processes, so read this file.
3. Make the round smaller in a file of your own, and run this file with all helpers: `julia --project test/runtests.jl /tmp/try.jl`.

When a kept answer differs from a new one, look at the record of the answer first: an answer must read each input through a question, so that
its record names the input ([questions.md](../package/compiler/questions.md)).

When the compiler stops with a reason such as `the index 1 is outside, the number of elements is 0`, or with the signal 11, the reason has no
place, because the compiler runs as machine code. Give the same definitions to `Giulia.CompilerInJulia`: it is the same source in Julia, so it
throws a `BoundsError` with the lines of the compiler. A fault that only a kept program has needs the two programs of the edit: set the first
one, ask its answers, then set the second one and call `update_program!`.

## A fault of the memory of a run

The tests run each run process with three settings that find such a fault early ([memory.md](../package/runtime/memory.md#the-settings-of-the-tests)):

| Setting | What it shows |
| --- | --- |
| `GIULIA_SEARCH_EACH=100` | a value that the search does not find alive, because a search then runs after each 100 values |
| `GIULIA_MOVE_ALL=1` | a pointer that a move did not correct, because each page that can move then moves |
| `GIULIA_CHECK_MEMORY=1` | a read of a free page, which then holds the byte `0xdb`, and a value whose description does not fit it |

The random comparison `memory` runs each call with no search, with these settings, with a search after each value, with a search at each check
of the code (`GIULIA_SEARCH_EACH_CHECKS=1`), and with the normal start.

## The first start of a clone stops

An error in the source of the server stops the start, and the answer names the error. The line of the error is the line in the text of all files
of the server together, in the order of [server/groups](../../server/groups). When the old seed can not compile the new source, the change needs a
new seed ([build-guide.md](build-guide.md#a-new-seed)).

- **A start that ended early,** for example with Ctrl-C, leaves nothing that stops the next one.
- **An error that refuses the edit,** such as a wrong syntax, leaves no branch `server`. After the repair of the file, the next start reads the files again.
- **An error in a function,** such as an unknown name, is in the store with the whole program. The store reads nothing from the clone after that, so start with a new store after the
  repair.
