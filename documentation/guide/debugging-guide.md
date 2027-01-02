# Find a fault

> **Kind:** procedure · **For:** user, developer · **Status:** current · **Stands on:** [testing-guide.md](testing-guide.md), [system-anatomy.md](../design/system-anatomy.md)

This guide helps you find out why something does not work. Every section starts with what you see. The first three are for everyone who uses Giulia; the others are for people who develop it.

## A test of a program does not pass

1. Run `giulia test <branch>`. The answer has the outcome of every test, and the functions that ran.
2. Look at the outcome ([runtime.md](../package/runtime/runtime.md#the-run-of-a-test)):

   | Outcome | The fault is in |
   | --- | --- |
   | `failed`, `stopped`, `stack_full`, `time_over` | your program |
   | `crashed` | the compiler, the machine, or a C function |

3. If the fault is in your program, run `giulia explain <branch> <test>`. The report shows the first call that returned something different than in the last program in which the test passed
   ([fault-report.md](../package/runtime/fault-report.md)).
4. If you do not trust a result, run `giulia test <branch> --again <test>`. A test listed under `changed` gave two different outcomes with the same code. Look for a C function that is wrongly declared as pure, or for a
   fault in the store ([command-reference.md](command-reference.md#a-test-runs-again)).
5. To try a function with other arguments, start an instance with `giulia start` and use `giulia evaluate` ([instance.md](../package/runtime/instance.md)).

## A program is slow

1. Run `giulia profile <branch> <function>` with a test, or with another function without arguments that does the slow work.
2. Look at `where`. If `search` has a large share, much of the time goes into freeing memory: find the method that creates many values. If `c_functions` has a large share, the time is spent in a C library.
3. Look at the first rows of `methods` and `calls` ([command-reference.md](command-reference.md#the-profile-of-a-function)).
4. Change the method, or call it less often, and run the profile again.

Executables cannot be profiled yet ([profile.md](../package/runtime/profile.md#limits-of-today)).

## A program needs too much memory

1. Run `giulia profile <branch> <function> --live` with a test, or with another function without arguments that needs the memory. For an instance, run `giulia profile <instance> --live`.
2. Compare `living_bytes` with `taken_bytes`. If `living_bytes` is small, the program creates many values that it soon drops. Then `--memory` names the methods that create them.
3. If `living_bytes` is large, look at the first rows of `holders`. `way` is the path from the holder to the values, such as `Table.rows[…].text`, and `start` names the call, the constant or the variable that holds the first value.
4. Drop the holder earlier, or store less in it, and run the profile again.

## A command gives no answer, or a fault

| Message | Cause | What to do |
| --- | --- | --- |
| `no server has this store open`, exit status 100 | No server is running for this store, or another user started it (`Permission denied`). | Start the server ([setup-guide.md](setup-guide.md)). |
| `the server gave no answer`, exit status 100 | The server ended before it answered. | Start the server again ([operation-guide.md](operation-guide.md#after-a-crash-or-a-power-failure)). |
| `the server gave only a part of the answer`, exit status 100 | The process that handled the request, or the server, ended while it was sending the answer. | The same as for a signal, in the next row. |
| an answer that names a signal, such as `a fault in the server: the process of the request ended with the signal 9` | The process that handled the request ended. The server keeps running, and the store is either as it was before the request or as it should be after it. | Use `show` to see whether the store has the edit. If not, send the request again. For signal 9, check whether the machine ran out of memory. |
| `database or disk is full`, or `No space left on device` | The disk is full. | Free some space and restart the server ([operation-guide.md](operation-guide.md#when-the-disk-is-full)). |
| `an offset is outside the code file` | The code file of the store is missing, or does not belong to the database. This happens with an incomplete copy. | Restore the store from a complete copy or from git ([operation-guide.md](operation-guide.md#restoring)). |
| `the path of the store is too long: …`, exit status 100 | The path of the file `socket` in the store has more than 107 bytes, which is the limit of the system. | Start the store in a folder with a shorter path. |
| `another server has this store open` | You started a second server for the same store. | Use the one that is running. |
| `the store has the form …` | The store belongs to another version of Giulia. | See [setup-guide.md](setup-guide.md#a-store-of-another-version). |
| `this version of Giulia can not read the definition …` | Another version of Giulia stored this program, and the current one rejects the definition. The message gives the line and the reason. | Open the store with the server it came with, or load the program into a new store. See [setup-guide.md](setup-guide.md#a-store-of-another-version). |
| `the system has no library of LLVM …` | LLVM 20 to 23 is not installed. | Install it, or set `GIULIA_LLVM`. |
| `LLVM … made the code of this store, and the system does not have this version any more. …` | The version of LLVM that the store uses was removed from the system. The server uses the newest version instead. | Nothing. The first requests take longer, because every function that they need is compiled again. |
| a field without a name in a struct, such as `₀::Int` | The program in the store has no name for the field. | Find all such fields with `giulia list <branch> "₀"`. Send the whole struct again with `set`, starting from the newest program. Each field then gets its name and a new number. |

A command that is not used correctly prints its page of the help. `giulia help <command>` prints the same page.

In the server in Julia, which only the tests and comparisons use, a crash of the compiler ends the server. Start it again. The store keeps every program, and the first request for a branch checks its program again.

## A test file of the project does not pass

1. Run the file on its own: `julia --project test/runtests.jl <Name>Test`.
2. Read the lines below the name of the file. They show the test, the expression and the values. If the file exceeded its limit, they show the test that was running and its lines.
3. If the file passes on its own but fails in a full run, check the load of the machine. Each file is limited to 429 G instructions, 180 seconds and 3,500 MB of memory. The memory limit is 5,000 MB for `KeptAnswerTest`,
   `KeptBoundTest` and `SelfCompileTest`, and 4,500 MB for `QuestionTest`.

## A random comparison finds a difference

1. Run the round on its own, with its seed: `julia --project test/run-comparisons.jl <kind> 1 --seed <seed>`.
2. Read what the round printed. The first round with a difference shows it; for the others, the output names a file that contains it. A round with kills or times may show its difference only in the run with many processes, so
   read this file.
3. Make the round smaller in a file of your own, and run this file with all helpers: `julia --project test/runtests.jl /tmp/try.jl`.

If a kept answer differs from a new one, look at the record of the answer first. An answer must read every input through a question, so that its record names the input ([questions.md](../package/compiler/questions.md)).

If the compiler stops with a reason such as `the index 1 is outside, the number of elements is 0`, or with signal 11, the message does not say where, because the compiler runs as machine code. Give the same definitions to
`Giulia.CompilerInJulia`: this is the same source in Julia, so it throws a `BoundsError` that shows the lines of the compiler. If only a kept program has the fault, you need the two programs of the edit: set the first
one and ask for its answers, then set the second one and call `update_program!`.

## A fault of the memory of a run

The tests start every run process with three settings that reveal such faults early ([memory.md](../package/runtime/memory.md#the-settings-of-the-tests)):

| Setting | What it reveals |
| --- | --- |
| `GIULIA_SEARCH_EACH=100` | a value that the search does not recognize as alive, because a search runs after every 100 values |
| `GIULIA_MOVE_ALL=1` | a pointer that was not corrected after a move, because every page that can move is moved |
| `GIULIA_CHECK_MEMORY=1` | a read from a free page, which is filled with the byte `0xdb`, and a value that does not match its description |

The random comparison `memory` runs every call without a search, with these settings, with a search after every value, with a search at every check in the code (`GIULIA_SEARCH_EACH_CHECKS=1`), and with the normal settings.

## A debugger shows no callers of a C function

`giulia` and the executables that it builds have no unwind tables, so `gdb` and `perf record --call-graph dwarf` can lose the callers of a C function of the run process. `giulia profile` does not need the tables.

1. Compile the program again with the tables: `sh runtime/compile.sh giulia -fasynchronous-unwind-tables`.
2. Start the server of a new store with it. The server warns that this `giulia` is not compiled from its source, because the options of `cc` are a part of the version. The commands work.
3. To look into an executable, build it again with this server. It then has the tables too.

## The first start of a clone stops

If the source of the server has an error, the start stops and reports it. The line number refers to the text of all server files joined together, in the order of [server/groups](../../server/groups). If the old seed cannot
compile the new source, the change needs a new seed ([build-guide.md](build-guide.md#a-new-seed)).

- **A start that was interrupted,** for example with Ctrl-C, leaves nothing behind that would block the next one.
- **If the edit is refused,** for example because of wrong syntax, there is no branch `server`. After you fix the file, the next start reads the files again.
- **If a function has an error,** such as an unknown name, the store contains the whole program, including the error. From then on, the store no longer reads the files of the clone, so fix the file and start with a new
  store.
