# An executable

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [server.md](../server/server.md)

An executable is one file that runs a program without Giulia. Only the server in the language writes one
([decision 84](../../design/architecture-decisions.md#84-only-the-server-in-the-language-writes-a-seed-or-an-executable)). The plan is
[a-program-becomes-an-executable.md](../../../plan/pending/a-program-becomes-an-executable.md): its steps 1 to 4 are built.

`giulia build main 'count_words(Vector{String})' count-words` writes the file `count-words`. A person runs it with `./count-words notes.txt` on a Linux
system with the processor of the build and the C libraries that the program uses. The system needs no Giulia, no LLVM and no SQLite
([decision 68](../../design/architecture-decisions.md#68-an-executable-is-the-run-process-with-a-program-behind-its-end)).

## The file

The file is the small run process with a program behind its end:

| Part | What it holds |
| --- | --- |
| the run process | the bytes of the small run process that `giulia` carries: only the code of a run. A build with `--small` leaves out the names of its functions. |
| the list | twelve 64-bit numbers: the highest slot, the number of blocks, the start slot, the place of the code that calls the start function, the form, the place and the size of the code, the size of the source, the size of the conditions, the numbers of the types `String` and `Vector{String}` for the arguments, or 0, and the instruction sets that the code can use. Then a slot and a place for each block. |
| the names | the count of the names, and for each its slot, its size and its bytes, as the program shows the name: the name of each type, and the names of the call and of its methods of each block `methods f(T)`, which a selection that stops writes ([decision 130](../../design/architecture-decisions.md#130-a-run-process-that-prints-for-the-person-itself-keeps-the-names-of-each-block-of-methods-beside-its-table)) |
| the source | the lines `branch main`, `program 12` and `function count_words(Vector{String})`, the line `llvm` with the version of LLVM, the line `safety` with the safety level, and the line `processor` with the name of the processor in LLVM |
| the conditions | each condition and each declaration that the code checks: the kind of its fault, its first number, the sizes of its reason and of the name of the result, and the two texts. The reason has the names of the program of the build, as the server writes it. The reason of a declaration that a call of a function breaks ends before the name of this function, which the run adds. A method that declares `reads_only` or `writes` has one reason more for each argument, for a run that changed this argument. |
| the code | from the next full page: the blocks in the order of their slots, and then the code that calls the start function |
| the end | the place of the list, and the 8 bytes `giulia:1` |

## The build

The build is in [Build.gl](../../../server/Build.gl). It checks the command in this order. When a check fails, the answer names the problem, and the build writes no file:

1. The branch has exactly one function with this text.
2. No function that it reaches has an error. The answer names each one.
3. The function takes `Vector{String}` or nothing, and gives `Int` or `nothing`.

The errors come before the form, because the result type of a function with an error is not sure.

`--safety <level>` gives the safety level of the code ([decision 113](../../design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)).
A build below level 2 runs the tests at its level first, and its answer has their results under `tests`, in the form of the answer of `test`. It writes
the file also when a test does not pass, as an edit is stored then. The tests then check the form of code that people run.

`--small` makes the file smaller ([decision 171](../../design/architecture-decisions.md#171-a-small-build-leaves-out-the-names-for-a-debugger)).
`remove_debugger_names` ends the copy of the run process with its last loaded section, and leaves out the names of the C functions behind it. It keeps the headers of the
loaded sections, because `gdb` can not open a file without them. The loaded bytes stay the same, also the machine code of the program. On 2026-12-23, the file of a function that only gives a number had 135,259 bytes with the option, and
151,643 without it. The code starts at a full page, so the size changes in steps of 4,096 bytes.

The calls go through the program table, as in a test
([decision 67](../../design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests)). One kind of code differs from that of a test: a call with a
value of an open type finds its method without the run process
([decision 161](../../design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)). The store keeps this code, also after `collect`, so a second build compiles
only the functions that changed. The blocks keep the numbers of their slots, and the table has empty places for the other slots. After the entries of the
table, the file holds the name of each type that the code reaches, for the print of a value. The file holds no time and no
path, so one program gives the same bytes on each machine with the same processor. The answer gives the program, the count of the functions and of those that the
build compiled, the size, the C libraries, the safety level and the processor:

```
{"program": 2, "file": "/home/…/count-words", "functions": 17, "compiled": 17, "size": 229025, "libraries": ["libc.so.6"], "safety": 2, "processor": "znver5"}
```

## The processor

The code of a file is for the processor of the machine that builds it
([decision 183](../../design/architecture-decisions.md#183-a-build-makes-code-for-the-processor-of-the-machine)). It is the code that the tests run, so a build takes the blocks of the
tests from the store. `--processor x86-64` makes code for each x86-64 processor.

| `--processor` | The code | The file runs on |
| --- | --- | --- |
| `native`, and without the option | for the processor of this machine | each processor with the same instruction sets, or with more |
| `x86-64` | with the instructions that each x86-64 processor has | each x86-64 processor |

The list of the file has a word with a bit for each instruction set that LLVM can use in this code. [Processor.c](../../../runtime/Processor.c) has the table of these sets, and asks the
processor with `cpuid`. The run process compares the word with its own processor before it runs the code. When a set is missing, the run ends with the exit code 1 and names it:

```
count-words: this processor does not have avx512f, avx512dq, and the code of this file is for the processor of the machine that built it; `giulia build` with `--processor x86-64` makes a file for each x86-64 processor
```

The check asks for each set of the building processor, also when the code of this program does not use it.

## The small run process

The small run process comes from [compile.sh](../../../runtime/compile.sh), with the same object files as `giulia`
([decision 99](../../design/architecture-decisions.md#99-an-executable-carries-only-the-code-of-a-run)):

1. It compiles each C file of `runtime/` with `-ffunction-sections -fdata-sections`.
2. It links the small run process from `ExecutableMain.c` and each other file but `Main.c`, `Samples.c` and `ProfileRun.c`, with `-Wl,--gc-sections` and without `-rdynamic`. The linker
   keeps only the code that `run_executable` reaches: 114,472 bytes on 2026-12-22. The tables of `show` of a `Symbol` in `SymbolText.h` take 26,896
   bytes of them, and they have no pointers, because each pointer needs 24 more bytes for its correction at the start. The row "the small run process that `giulia` carries" of [run-measures.jl](../../../test/run-measures.jl) has
   the size.
3. `ExecutableBytes.S` puts these bytes into `giulia` with `.incbin`, between the names `executable_run_process` and `executable_run_process_end`.
4. It links `giulia` from `Main.c` and each other file but `ExecutableMain.c`, with `-rdynamic`, because the server calls functions of `giulia` by name.

`read_run_process` of the build gets the bytes with `get_executable_run_process` of `runtime/Server.c`.

## The start and the end of a run

The start is in [Executable.c](../../../runtime/Executable.c). The function `main` of the small run process, in `runtime/ExecutableMain.c`, looks at the end of its own file.
Without the mark, it writes `this file has no program` and ends with exit code 1. With the mark, it maps the code, fills the program table, and calls the start function with the arguments of the command line, without the name
of the file. The array and the texts of the arguments lie outside of the region of memory. They have the numbers of their types before them, as each value of the program, so `isa`, the print and a call with values of open types know them. The region has the size of the memory of the machine, the stack has 8 MB,
and there is no time limit. When the system gives fewer addresses, because of `ulimit -v` or of `vm.overcommit_memory = 2`, the region gets the half of
the largest size that the system gives. The other half is for the stack, the C libraries and the memory of C.

| How the run ends | Exit code and lines |
| --- | --- |
| the function gives a number from 0 to 255 | this number |
| the function gives `nothing` | 0 |
| the function gives another number | 1, `count-words: the exit code 256 is not from 0 to 255` |
| a fault, such as `error` or an index outside of an array | 1, `count-words: the index 5 is outside, the number of elements is 1` |
| an exception of `parse` | 1, `hanoi: invalid base 10 digit 'x' in "3x"`, which is the message of the exception |
| a broken condition | 1, ``share: the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)` ``, with the names of the program of the build, and for a `provides` with a value, ``share: `get_share(Int, Int)` broke its `0 <= share && share <= 100`, with share = 500`` |
| a broken declaration, at the safety level 2 | 1, ``sum: `sum_sources(Vector{Source})` declares `no_outside_effect`, and its run called the function `getppid` ``, with the names of the program of the build. A method that declares `same_result` gives ``… declares `same_result`, and its run called the function `objectid` ``, or `` `getproperty(WeakRef, :value)` `` for a read of the value of a `WeakRef`. A method that declares what it changes gives ``… declares `reads_only`, and its run changed the argument `sources` ``, or ``… changed the memory of the run with `GC.gc` ``. A method that declares `makes_nothing` gives ``… declares `makes_nothing`, and its run made a value``. A method with a measure gives ``… declares `ends`, and its measure is less than 0``, or ``… is not smaller than the measure of the call of `count_down(Int, Int)` that it runs in``. A method with a depth gives ``… declares `ends`, and more calls of it than its depth `50` wait inside each other``. A `while` with a measure gives ``… declares `ends` for a `while`, and its measure `high - low` is less than 0``, or ``… is not smaller than at the pass before``. A method that declares its exceptions gives ``… declares `throws, DivideError`, and its run threw `Refused` `` |
| a full stack that no `catch` takes, or the end of the region | 1, `count-words: the stack is full`, or `count-words: the run used 268435456 bytes of memory` |
| Ctrl-C, when no `catch` takes the exception | 1, `count-words: InterruptException()` ([language.md](../compiler/language.md#the-stop-by-a-person)) |
| a second Ctrl-C before the first one arrived | the signal `SIGINT` |
| a missing C library, at the first call that needs it | 1, `count-words: libSDL2-2.0.so.0: cannot open shared object file: No such file or directory` |
| a crash in a C library | the signal, such as `SIGSEGV`; the process has no control after it |
| a fault of the run process itself, such as a file that it can not read | 100, with one line such as `cannot read the program of this executable` |

With the variable `GIULIA_SEARCH_REPORT`, each end but a crash also adds a line about the searches for free memory to a file
([memory.md](memory.md#the-report-about-the-searches)).

Each end with the exit code 1 has a second line that names the program, such as `count-words: made from program 12 of main`. So the output that a person
sends names the source. An agent can write a test that calls the start function with the same arguments, and then use `giulia explain`.

## The output

A terminal gets the text of each `print` and `println` at once. A file or a pipe gets it from a buffer of 64 kB (`write_output` in
[Executable.c](../../../runtime/Executable.c)). So a program with a million short lines needs 700 calls of the system and not a million.

The buffer is the one of `stdout` of the C library. The run process gives the C library the memory of this buffer. So the lines of the program and of a C function such as `puts` come in the order of
their calls. `fflush` of the C library also writes the text of the program.

| When | What the process does |
| --- | --- |
| the buffer has no room for the next text | writes the buffer. A text of 64 kB or more goes out alone. |
| the program sleeps, or all its tasks wait for a time | writes the buffer first, so a reader sees all lines |
| the program ends, also with an error or with `exit` of C | writes the buffer, and then the reason of the error |
| a signal ends the process: `SIGTERM`, as the command `timeout` sends it, `SIGHUP`, a second Ctrl-C, `abort` or a crash | writes what the reader takes without a wait. When the signal comes during a write, the rest of this text is lost. |
| `SIGKILL` | the text in the buffer is lost |
| the system takes only a part of the text | writes the rest |
| the output is a pipe that does not wait, and it is full | waits with `poll` until there is room |
| nobody reads the pipe any more, as in `./hanoi 20 \| head` | ends with the signal `SIGPIPE`, as a program in C. Julia throws an `IOError`. |
| another error, such as a full disk | ends with exit code 1 and the line `hanoi: cannot write the output: No space left on device`; no `catch` of the program takes it |

A C function that calls `write` for the standard output itself does not use this buffer, so its text can come before an older one of the program. This is as in C.

## What was measured

The file of `count_words` has 51,105 bytes, and the file of a function that only gives a number has 49,243 bytes: one build of each, on
2026-12-19. The file of `count_words` loads only the C library. It runs in a container of `bwrap` that has only the file, the C library and its
loader, and in a container of Ubuntu 22.04 that has no LLVM and no SQLite. The files of 1,000 random programs give the same 6,000 results in Ubuntu
22.04 and in Debian 12 as on the machine that built them. The text of a fault goes to the error output with each of its bytes, also a 0 byte.

## Limits of today

- `strip` removes the program from an executable, because the program lies behind the end of the file that the linker wrote. `giulia build --small` gives a
  small file that runs.
- An executable needs the GNU C library 2.34 or newer and its loader. It does not start on a system with musl, such as Alpine.
- The start function takes `Vector{String}` or nothing. It reads no input and no file by itself: the program does that through C functions.
- The region of memory, the stack of 8 MB with its reserve and the search for free memory are those of each run ([memory.md](memory.md)).
- Step 5 of the plan is open: the editor as an executable. It waits for the parts of the language that the editor needs.
