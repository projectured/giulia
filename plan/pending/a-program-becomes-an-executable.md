# A program becomes an executable

> **Status (2026-12-19):** approved by the owner, who decided its main points in a discussion on 2026-12-17. Step 1 is
> done ([section 13](#13-what-step-1-gave)). Step 2 is done ([section 15](#15-what-step-2-gave)).
> [Section 16](#16-a-hello-world-from-a-clone-to-its-run) measures a hello world from a new clone to its run, as the base of a later work on
> the speed and the size. Step 3 is done ([section 18](#18-what-step-3-gave)). Step 4 is done ([section 20](#20-what-step-4-gave)): the four parts of the proof hold, and the
> six measures. Measure 2 holds since [the store keeps the version of each library](../done/the-store-keeps-the-version-of-each-library.md). Measure 3
> holds: `give_zero` has 49,243 bytes since [an executable carries only the code of a run](../done/an-executable-carries-only-the-code-of-a-run.md),
> under the limit of 60,000 bytes ([section 22](#22-the-limit-of-measure-3)).
> [Section 21](#21-a-study-of-the-size-of-an-executable) studies the size. Step 5 started on 2026-12-25: tasks and files have their proof, and the rest waits for plans B to E.

## 1. The goal

Today only the server can start a program. `giulia run` gets the code from it, and the program stops when the server stops. So a program runs only
where Giulia is: with its store, its compiler and LLVM.

This plan answers one question:

**Can an agent make one file from a program, which a person starts on a Linux system that has no Giulia?**

```julia
function count_words(arguments::Vector{String})::Int
    # reads the file arguments[1] and prints the number of its words
    return 0                                                    # the exit code
end
```

```
$ giulia build main 'count_words(Vector{String})' count-words
$ ./count-words notes.txt
1204
```

| Goal | What this plan gives |
|---|---|
| people use what agents write | a file that starts like each other program of Linux |
| short cycle | a second build compiles only the functions that changed |
| what runs is what the tests checked | the executable has the same form of code as the tests |
| a small system | the executable is the run process of today with a program behind it. There is no linker and no second runtime. |

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The command names the function that starts the executable. No name is special, and one program can give many executables. | the owner, 2026-12-17 |
| 2 | The executable has the same form of code as the tests: calls through the program table. | the owner, 2026-12-17 |
| 3 | A probe measures what direct calls would save in the compiler. | the owner, 2026-12-17, with decision 2 |
| 4 | An executable uses the C libraries of the system where it runs. | the owner, 2026-12-17 |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

**The ways that the owner did not choose:**

- **A function with the fixed name `main`,** or the pair `make_state` and `advance` of `giulia run`. The first one gives one executable for each
  program. The second one exists for the update of a running program, which an executable does not take.
- **A second form of code with direct calls.** Each proof must then cover two forms, and the normal tests do not see a fault in the second one.
- **A folder with the executable and its C libraries.** It can come later, and the form of the executable does not change then.

## 3. What the probes showed

**A program can lie behind the end of an executable.** [program-in-own-file.c](../../probe/program-in-own-file.c) writes a copy of itself with
machine code after its end. The copy finds the code in its own file, maps it and calls it. From start to end, it needs 0.2 ms, the median of 500
starts. The command `strip` removes the code.

**The run process is small, and it runs on older systems.** With `cc -O2` on this machine, all files of `runtime/` give 65 kB. It needs only the C
library, in version 2.34 or later. Version 2.34 is from August 2021.

**The machine code of a whole program runs without a server.** The probe of [the system that needs no Julia](the-system-needs-no-julia.md#3-what-the-probes-showed)
ran the compiler in this way. Its 285 kB of code for each x86-64 processor took 5.0 s on one core, and this time also holds the check of the source in Julia. This code compiled the compiler in
0.113 s, and the code for the processor of this machine did it in 0.110 s.

**Direct calls save little in a real program.** In the small C program of [call-speed.c](../../probe/call-speed.c), they took 9.8 to
10.3 ms, against 12.1 to 12.3 ms through the table with copies of small functions. In the compiler, they save 5 to 6 % of the cycles of the processor
([section 13](#13-what-step-1-gave)).

## 4. The command

```
giulia build <branch> <function> <file>
{"program": 12, "file": "/home/…/count-words", "functions": 7, "compiled": 2, "size": 69120, "libraries": ["libc.so.6"]}
```

- **The function** has its types, as in `giulia explain`. It takes a `Vector{String}` or nothing, and gives an `Int` or `nothing`. For each other
  function, the error names these forms.
- **`functions` and `compiled`** count all functions in the file, and those that LLVM compiled for this build.
- **`libraries`** names each C library that the code can open. The agent tells the people which packages they need.
- **An error in the program** stops the build only when the start function can reach it. The answer then names each such definition.
- **The build runs no test.** The agent sends `giulia test` first.
- **The new file replaces the old one in one step.** A process that runs the old file does not see the change.

## 5. The file

| Part | What it holds |
|---|---|
| the run process | a copy of `store/giulia`, the C program |
| the code | one block for each function that the start function can reach. It starts at a full page. |
| the list of functions | the slot and the place of each block, and the highest slot |
| the start | the slot of the start function, its form, and the place of the code that calls it from C |
| the source | the branch, the number of the program, the name of the start function, and the version of LLVM |
| the end | the place of the code and a mark, 16 bytes |

**The same C program is the command `giulia` and the start of each executable.** It first looks at the end of its own file. Without the mark, it is
the command. With the mark, it starts the program, and it gives all arguments to it. So `./count-words run-tests x` calls `count_words` with two
texts.

**Which functions go into the file?** All that the start function can reach through the calls that the compiler wrote down. `giulia run` and the
tests use the same list. A call that selects its method when the program runs can reach each method of its function, so all of them go in.

**The machine code is made again, for each x86-64 processor.** The text for LLVM is the same as for the tests, and only the kind of the processor
differs. The key of the code holds this kind already. So the store keeps both codes, and the second build finds what it needs. `collect` keeps such a
code as long as its function is in the program of a branch.

**The slots keep their numbers.** A block holds the numbers of the slots that it calls. New numbers for each executable would change each block, and then no block could stay
in the store. The table has empty places instead, and an empty page of it uses no memory.

**The same command gives the same bytes** as long as the program of the branch is the same. The blocks have the order of their slots, and the file holds no time and no path.

**Shared with the seed.** `giulia write-seed` also selects the functions of a program and writes their blocks with a list. Both commands use the same
functions for this.

**Rejected:**

- **A linker.** It would be one more program or library that the server needs, and the result would do the same.
- **A C compiler at the build,** which puts the code into the run process. A build then takes the time of `cc`, and the machine needs it.
- **The code for the tests is general too,** so that LLVM compiles each function one time. A loop over many numbers can lose much more than the compiler did, and
  [GR-FAST-CODE](../../documentation/requirement/accepted-requirements.md#gr-fast-code) asks for the speed of Julia.

## 6. The run

1. The run process maps the code of its own file, and fills the program table.
2. It makes the stack and the region of memory.
3. It makes the `Vector{String}` from the arguments, without the name of the executable.
4. It calls the start function.

| How the run ends | Exit code | What the person sees |
|---|---|---|
| the function gives a number from 0 to 255 | this number | only what the program prints |
| the function gives `nothing` | 0 | the same |
| the function gives another number | 1 | `count-words: the exit code 256 is not from 0 to 255` |
| a fault, such as `error` or an index outside of an array | 1 | `count-words: the index 5 is outside, the number of elements is 4` |
| a full stack, or no more memory | 1 | the reason, in the same form |
| a crash in a C library | the signal | what Linux says |

Linux keeps only the lowest 8 bits of an exit code, so 256 would be a success. This is why another number is a fault.

**The limits.** A test has limits so that its result does not depend on the machine. An executable has no time limit, and its region can use all
memory of the machine. The stack has 8 MB, as in a test. Until [the program gets its memory back](the-program-gets-its-memory-back.md), a program keeps all memory
until its end. So an executable is for short work until then.

**A missing C library** is a fault at the first call that needs it. The message has the name of the file:
`count-words: libSDL2-2.0.so.0: cannot open shared object file: No such file or directory`. A check at the start is rejected, because a program can have a library for a part
that a person never uses, such as the one for videos. With plan C, the fault is an exception, and the program can go on without this part.

**How an agent finds a fault.** Each message of a fault has a second line, `count-words: made from program 12 of main`. So the output that a person sends names the program. The agent writes a test that calls the
start function with the same arguments, and then `giulia explain` works. `collect` deletes old programs, so the agent keeps a branch at the program of each executable that people get.

## 7. What the other plans add

The parts of the file grow with the language. Each part is data that the store already has for `giulia run`:

| Plan | What an executable then needs |
|---|---|
| A. [values](the-language-gets-the-values-of-julia.md) | the code of the library functions that the program uses, as each other function |
| B. [types and functions](a-call-selects-its-method-when-the-program-runs.md) | the descriptions of the types, the methods of each open call, the general codes, and the exact codes that the store has for this program |
| C. [memory and faults](the-program-gets-its-memory-back.md) | the search for free memory, and the text of an exception that nobody catches |
| D. [fields by name](a-field-is-found-by-its-name.md) | the names of the fields in the descriptions of the types |
| E. [tasks, files and processes](a-program-has-tasks-files-and-processes.md) | threads, the real clock, and a new start of the random numbers in each run |

The general codes work for all types. So an executable never needs the compiler.

## 8. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the probe of the direct calls** (2026-12-17, section 13). The compiler, with all its calls direct and all its functions in one module of LLVM, against the normal form. Both compile the source of the compiler.
  *Done when* this plan has the time, the size of the code and the time of LLVM for both. The result changes no other step. If direct calls save a lot, the owner decides about a plan of their own.
- [x] **Step 2: the build and the start** (2026-12-18, design: section 14, result: section 15). The command, the file of section 5, and steps 1 to 4 of section 6, with the exit code of a good run.
  *Done when* `count_words` runs in a container that has no Giulia, no LLVM and no SQLite, a second build compiles only what an edit changed, and two builds give the same bytes.
  *Needs* step 3 of [the system that needs no Julia](the-system-needs-no-julia.md).
- [x] **Step 3: the ends of a run** (2026-12-18, design: section 17, result: section 18). The table of section 6, the limits, the missing library, and the rule for `collect`.
  *Done when* each row of the table has a test, and `collect` deletes the general code of a function that no branch has, and no other.
- [x] **Step 4: the proof and the measures** for the language of that day (2026-12-19, design: section 19, result: sections 20 and 22; study of the size: section 21). Section 9, with a report in this plan.
- [ ] **Step 5: the parts of plans B to E.** Section 7, and then the proof again.
  *Done when* the proof holds for random programs with open calls, closures, exceptions, tasks and files.
  *Needs* these plans.
  - [x] **Open calls, closures and exceptions.** The plans B and C built them for an executable with their own steps. `BuildTest.jl` has their tests, and the comparison `executables`
    takes the random programs of `language`, which have all three.
  - [x] **Tasks on one thread, and files** (2026-12-25). The build and the run process needed no change. The comparisons `tasks` and `files` ran only tests until then. The new comparison
    `executable-tasks` ([ExecutableTaskComparison.jl](../../test/ExecutableTaskComparison.jl)) makes an executable of the same random programs and calls, and compares its output with stock
    Julia. Its eight short rounds had no difference: 64 programs with 512 calls, and 12,000 calls for files. `ExecutableTaskTest.jl` has the parts that a test can not have: the clock and the random numbers of the system,
    the end of `main` before its tasks, and the line of a run whose tasks wait for each other.
  - [ ] **What plans B to E still build:** general codes for each form (B), `Pair` and `Dict` (C), the own `getproperty` (D), and processes, sockets, watched files and threads (E).
    Each one needs a look at the file and a test here when it is on `main`.
  - [ ] **The notices of the code from Julia** (section 12). The owner deferred this part on 2026-12-24.
  - [ ] **The proof again,** with its four parts and the six measures of section 9, and the size of a program with many open calls. It comes last, so it runs one time.

After step 4, agents can make small tools. The editor needs step 5.

## 9. The proof and the measures

**The proof has four parts.** One difference stops the plan until its cause is known.

1. **The same result.** 1,000 random programs, each with a start function. The executable gives the same output and the same end as a run of the same function with the code of the tests.
2. **Kept code.** 1,000 random edits with a build after each one. The file has the same bytes as one from a store whose general code was deleted.
3. **Without Giulia.** All programs of part 1 also run in a container with Ubuntu 22.04, which has no Giulia, no LLVM and no SQLite.
4. **A large program.** The compiler as an executable compiles its own source to the same bytes as in the server.

**The measures.** The limits are proposals. Nobody measured them.

| | Measure | Known today | Limit |
|---|---|---|---|
| 1 | first build of the compiler, 8 cores | LLVM alone needs 2.0 to 2.2 s on one core, for the 392 functions of step 1 | 2 s |
| 2 | build of the compiler after an edit of one function | one function needs about 1 ms in LLVM | 50 ms |
| 3 | size of an executable that only gives a number | the run process has 65 kB | 60,000 bytes, from the owner's decision of 2026-12-19 after [the small run process](../done/an-executable-carries-only-the-code-of-a-run.md) ([section 22](#22-the-limit-of-measure-3)); 80,000 bytes before, and 200,000 bytes between the instances and the small run process |
| 4 | from start to end of this executable | 0.2 ms in the probe | 1 ms |
| 5 | the compiler as an executable, against the code of the tests | 3 % slower in the run process | 5 % slower |
| 6 | the oldest C library on which an executable runs | version 2.34 | 2.35, the one of Ubuntu 22.04 |

If a limit does not hold, the report names the cause, and the owner decides.

## 10. What changes in the system

- **The server** gets the command `build`, and makes general code for a program.
- **The run process** looks at the end of its file first. It gets the start of an executable, beside the one for tests and the one for `giulia run`.
- **`collect`** gets the rule for general code.
- **The compiler** gets no new question. `ASK_CALLER` already gives the code that calls a function from C.
- **The store** does not change its form.
- **The documents** get the file and the command in the anatomy. Decisions 66 to 68 and the requirement [GR-EXECUTABLE](../../documentation/requirement/accepted-requirements.md#gr-executable) become "built".

## 11. Not in this plan

- **An update of an executable that runs.** `giulia run` does this, with a server.
- **Direct calls.** Only step 1 measures them.
- **The C libraries in a folder beside the executable,** and packages for a system, such as those of Ubuntu.
- **A library that a C program can load.**
- **Windows, macOS and other processors.** Giulia runs on Linux with an x86-64 processor only.
- **The editor as an executable.** The plan of its port decides when people get it in this form.

## 12. Risks

- **`strip` removes the program.** The executable is then the command `giulia`. Some tools that make packages call `strip` on each file.
- **A newer C library on the machine of the build** can raise the oldest version that works, because `cc` takes the newest form of each function. Measure 6 shows this, and each version of Giulia must repeat it.
- **The C libraries of a system can differ from those of the tests.** The owner accepted this with decision 4.
- **A fault of LLVM for the general processor** does not show in the normal tests, because they run the code for this machine. Part 1 of the proof is the check.
- **`collect` can delete the program of an executable.** An agent must keep a branch at it.
- **Code from other projects.** When the library of plan A has copies from Julia, people who get an executable must also get the notices of these parts. Step 5 decides how.
- **An open call brings in many methods.** The editor can then have nearly all its methods in one file. Step 5 reports the size.

## 13. What step 1 gave

[direct-calls.jl](../../probe/direct-calls.jl) made three forms of one program, the compiler with a function that compiles a text. The program has 392 functions. Each form
compiled the source of the compiler, and all results had the same 3,366,075 bytes.

| Form | What it is |
|---|---|
| table | the code of the tests: copies of small functions, and each other call through the table |
| direct | the same, but each other call goes directly to its function. LLVM still optimizes each function alone. |
| module | all functions in one module of LLVM, with direct calls. LLVM decides which functions it copies. |

Each number is the range of three runs of the probe, with LLVM 23 and while other work used the machine. The cycles and the time are the medians of 30 rounds. The time holds the start of the process:

| Form | Code | LLVM, one core | Instructions, million | Cycles, million | Time of a run | Cycles against the table |
|---|---|---|---|---|---|---|
| table | 224 kB | 2.0 to 2.2 s | 1,040 | 333 to 336 | 102 to 105 ms | 1 |
| direct | 212 kB | 1.6 to 1.8 s | 1,038 | 313 to 316 | 97 to 100 ms | 0.94 to 0.95 |
| module | 202 kB | 1.7 s | 973 | 304 to 307 | 95 to 99 ms | 0.91 to 0.92 |
| table, no marks | 217 kB | 1.9 to 2.0 s | 1,016 | 329 to 334 | 102 to 104 ms | 0.99 to 1.00 |
| direct, no marks | 206 kB | 1.6 s | 1,001 | 311 to 313 | 98 to 99 ms | 0.93 to 0.94 |
| module, no marks | 194 kB | 1.6 to 1.8 s | 946 | 300 to 303 | 96 to 98 ms | 0.90 to 0.91 |

- **The whole gain is 9 to 10 % of the cycles, and 6 to 7 % of the time.** More than a third of the time goes into the system, and no form changes this. A run touches 47,360 new pages
  of memory, each one with 4 kB.
- **5 to 6 % comes from the direct calls alone.** A call through the table is one instruction too, so the number of instructions stays nearly the same. This form could keep the code of each function in the
  store, but a build must then write the distance to each called function into the code.
- **One module adds 2 to 3 %.** Each build then compiles the whole program again.
- **The marks cost about 1 %.**

**What this says about decision 2:** the form of the tests loses little in this program, so nothing in this plan changes. The assistant proposes no plan for direct calls now.

**What it does not say:**

- It is one program, which works with texts and memory. A program that spends its time in calls can gain more, as the 18 % of the small C program show.
- The plans B to E change how a program calls and how it gets memory. The editor must be measured again after them.

## 14. The design of step 2

Written on 2026-12-18, before the work. All choices are proposals of the assistant.

**Only the server in the language builds.** `giulia build` is a command of `server/Build.gl`, beside `giulia write-seed`, and both use
`make_code_image` of `server/Seed.gl`. The server in Julia refuses the command, as it refuses `write-seed`.

**The order of the parts in the file.** The list comes before the code, because the end has room only for one place:

| Part | What it holds |
|---|---|
| the run process | the bytes of `/proc/self/exe` of the server, without a program behind its end |
| the list | 64-bit numbers: the highest slot, the number of blocks, the start slot, the place of the code that calls the start function, the form, the place and the size of the code in the file, and the size of the source. Then a slot and a place for each block. |
| the source | the lines `branch main`, `program 12` and `function count_words(Vector{String})`, and the line `llvm` with the version of LLVM |
| the code | from the next full page: the blocks in the order of their slots, and then the code that calls the start function |
| the end | the place of the list in the file, and the 8 bytes `giulia:1` |

The form says whether the start function takes the arguments and whether it gives a number. A run process without these 8 bytes at its end is the
command `giulia`.

**The checks of the command,** in this order. Each one stops the build with an answer that names the problem:

1. The branch has exactly one function with this text, as for `make_state()` of `giulia run`.
2. No function that it reaches has an error. The answer names each such function.
3. It takes `Vector{String}` or nothing, and gives `Int` or `nothing`.

The work changed the order of checks 2 and 3: the result type of a function with an error is not sure, so the errors come first.

**The start in C,** in `runtime/Executable.c`: the steps 1 to 4 of section 6. The region has the size of the memory of the machine, the stack has
8 MB, and there is no time limit. The text of each argument is outside of the region, because each call begins with an empty region.

**The ends of a run in this step:** a number from 0 to 255, or `nothing`, gives the exit code. Each other end gives one line on the error output and the exit
code 1. Step 3 gives each row of the table of section 6 its text and its test.

**The tests** are in `test/BuildTest.jl`:

- A program with `count_words` gives an executable, which prints the number of the words of a file, and ends with the exit code that the function gives.
- The executable runs in a container of `bwrap` that has only the file, the C library and its loader. A machine without `bwrap` skips this test.
- A second build after an edit of one function compiles one function, and two builds of one program give the same bytes.
- A function with another form, a function that is not there, and a function that reaches an error each give their answer, and no file.

## 15. What step 2 gave

Step 2 ran on 2026-12-18. The design of section 14 holds, with the order of the checks that it gives now.

**The files of the work:**

- `server/Build.gl`: the command `build`, its three checks, the list of the C libraries, and the file. `make_code_image` of `server/Seed.gl` now also
  says which blocks it compiled, and `describe_faults` takes the first line of its answer.
- `runtime/Executable.c`: the start, as section 14 says. `main` calls it first. `runtime/Program.c` maps a part of a file with `open_program_part`.
- `runtime/Client.c` gives the server the whole path of the file. `server/System.gl` makes the file a program that can run (`chmod 755`) before it
  gets its name.
- `test/BuildTest.jl`, and the decisions 66 to 68, 84 and 85 and two sections of [system-anatomy.md](../../documentation/design/system-anatomy.md).

**The program of the test** has `count_words`, which counts the words of a file with `open`, `read` and `close` of the C library. Its executable:

```
{"program": 2, "file": "…/count-words", "functions": 8, "compiled": 8, "size": 79393, "libraries": ["libc.so.6"]}
```

| Check | Result |
|---|---|
| the file prints the count of the words of a file with 12 words | `12`, exit code 0 |
| the file without an argument | `give one file`, exit code 2, the number that the function gives |
| the libraries that the file loads (`LD_DEBUG=files`) | only `libc.so.6` |
| a container of `bwrap` with only the file, a file of words, the C library and its loader | `12` |
| a container of `podman` with `ubuntu:22.04`, glibc 2.35, no network, no file of LLVM or SQLite, no Giulia | `12` |
| a second build of the same program | compiles 0 functions, and gives the same bytes |
| a build after an edit of `is_space` | compiles 1 function, and gives other bytes; the new file counts other words |
| a function that the branch does not have | `the program has no count_chapters(Vector{String})`, and no file |
| a function that takes `String` | the form of section 14, and no file |
| a function that reaches an error | the answer names the function with the error, and no file |
| the server in Julia | `only the server in the language builds an executable` |

**The container in the test.** `julia-worktree run` runs the tests in a sandbox of `bwrap`, and a `bwrap` in it can not make a namespace. So the test of
the container skips there, with `@test_skip`. A probe outside of the sandbox ran both containers of the table. The check of the libraries runs in each place.

**The tests:** `BuildTest.jl` passes 24 checks in 2.9 s. The whole suite of the branch passed 32 of 33 files, with 68,454 checks in 147.9 s. The file that
failed was `WorkersTest.jl`: its check of a wrong name of a test file expected `ExplanationTest` as the first file of the list, and step 3 of
[the system that needs no Julia](the-system-needs-no-julia.md) put `SeedTest` there. So `main` had this fault since 9951d15. The check now does not depend
on the order, and it passes.

**Open points for step 3:** the message of a fault does not name the program yet, and the text of each end of section 6 has no test.

## 16. A hello world, from a clone to its run

Measured on 2026-12-18 at commit f760a00, on the machine of the owner: 32 processors, 61 GB. The owner asked to keep it, because a later work makes
these numbers better. [hello-world.sh](../../probe/hello-world.sh) does each step again without Julia, and prints the same measures.

**The program.** The language has no `print` yet, so a program writes with the C library. A function gives a value only with `return`. `nothing` is
no name of the language, and a function without `return` gives nothing. A test is a function whose name starts with `test_` and that gives `true`.

```julia
const LIBC = "libc.so.6"

# Writes a text to the standard output.
function write_text(text::String)
    return ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), text, ncodeunits(text))
end

# Prints a greeting. An executable starts here.
function hello()
    write_text("Hello, world!\n")
end

# The write of an empty text writes 0 bytes.
function test_write_text()
    return write_text("") == 0
end
```

**The steps:**

```
cc -std=c11 -D_GNU_SOURCE -O2 -rdynamic -o giulia runtime/*.c
./giulia start ../store &
../store/giulia set main --from 1 < hello.gl
../store/giulia build main 'hello()' hello
./hello
```

| Step | Time | Space |
|---|---|---|
| compile of the command `giulia`: 12 files, 2,330 lines of C | 0.71 s | 74,000 bytes |
| first start of the server: the seed compiles the server of the clone, 4 cores | 4.2 s to the first answer, 9 s of processor time | peak 1.5 GB; then 3 MB of its own memory, 63 MB resident with the shared pages of files |
| `set`: 3 functions compiled, 1 test run | 62 ms | |
| `build`, the first time: 3 functions compiled | 64 ms | 78,098 bytes |
| `build` again: 0 compiled, the same bytes | 46 to 57 ms | |
| `test main`, with kept results | 52 ms | |
| `list main` | 4 ms | |
| the store after these steps | | 40 MB: the database 22.9 MB, its log 16.8 MB, the code file 702 KB, the code of the server 784 KB |

Almost all of the store is the branch `server`, with 1,338 functions. The code file has 537 bytes more than the code of the server.

**The parts of the file:**

| Part | Bytes |
|---|---|
| the run process | 74,000, the bytes of the command `giulia` |
| the list | 112: 3 blocks, the highest slot 1,353 |
| the source | 51: `branch main`, `program 5`, `function hello()`, `llvm 23.0.0` |
| the padding to the next page | 3,661 |
| the code | 258 |
| the end | 16 |

**The run,** the mean of 1,000 runs with `perf stat`, beside the same program in C and in Julia:

| | Size | Time of a run | Processor time | Peak memory | System calls |
|---|---|---|---|---|---|
| `hello` of Giulia | 78,098 bytes | 0.48 ms | 0.18 ms | 1.6 MB | 55 |
| C, `cc -O2` | 15,952 bytes | 0.43 ms | 0.14 ms | 1.4 MB | 36 |
| `julia -e`, 1.14.0-beta2, 10 runs | | 72 ms | 67 ms | 159 MB | |

The file runs in a container of `bwrap` with only the file, the C library and its loader, and in Ubuntu 22.04 with glibc 2.35 and no LLVM and no SQLite.

**The probe** gave at the same commit, in a job with 4 cores: the compile of `giulia` 0.60 s, the first start 3.6 s, `set` 65 ms, `build` 49 ms and then
45 ms, `test` 46 to 48 ms, `list` 2 to 4 ms, and a run of 0.28 ms against 0.25 ms for C. The store had 26 MB, because the keeper had not brought the log
into the database yet. The sizes of the store depend on this moment. Under `ulimit -v 1000000`, the file of this commit prints
`cannot get memory: Cannot allocate memory`.

**What a later work can make better:**

- **A build with kept code** needs 46 ms, and `test` with kept results 52 ms, but `list` only 4 ms. Nobody looked for the cause yet.
- **The run process is 95 % of the file.** It holds all of the command `giulia`: the client, the run of the tests and of the comparisons, the server.
  The program is 258 bytes.
- **The program table** has room for 1,354 slots, 14,928 bytes, because the slots keep the numbers of the store, and the branch `server` has the low
  numbers. Three of them have code.
- **The start** needs 19 more system calls than C: the reads of the list, the maps of the code, the table, the region and the stack, and the signals.
- **The region** reserves the addresses of all memory of the machine, 61 GB with `MAP_NORESERVE`. Under `ulimit -v`, the map fails. Step 3 changes this.
- **The first start of a clone** compiles the whole server: 9 s of processor time and 1.5 GB.

## 17. The design of step 3

Written on 2026-12-18, before the work. All choices are proposals of the assistant.

**What step 2 gives already.** A fault, a full stack and no more memory print `<file>: <reason>` and end with 1. A number outside of 0 to 255 prints its line and
ends with 1. A crash in a C library ends the process with its signal, because the handler of `SIGSEGV` gives each other address back to the system. A
missing C library is a fault with the text of `dlerror`. No row has a test.

**The second line.** Each end with the exit code 1 also prints `<file>: made from program 5 of main`. The start reads the source of the file only then.
A crash in a C library prints nothing more, because the process has no control after the signal.

**The region under a limit.** The region has the size of the memory of the machine. When the system gives fewer addresses, because of `ulimit -v` or
of the strict count of `vm.overcommit_memory = 2`, the start halves the size until a map works, and then takes the half of this size. The other half stays
for the stack, the C libraries and the memory of C.

- **Rejected:** a region with a fixed size, as the 4 GB of a test. A large program then stops on a large machine.
- **Rejected:** a size from `RLIMIT_AS` alone. It does not see the strict count of the system.

**The rule of `collect`.** `collect` keeps a block by its answer, and not by its machine. So it keeps the general code of each function that a branch has,
and it deletes the general code of each other function. This holds already. But it keeps only the code that calls the tests, and not the code that calls
the start function of an executable. A build after `collect` then compiles this code again, and the answer does not count it. `collect` now keeps the
code that calls a function of each of the four forms of section 6, as it keeps the one of the tests. When a store has none of them, nothing changes.

**The tests,** in `test/BuildTest.jl`, with one program of eight start functions:

| Row of section 6 | Start function | What the test asserts |
|---|---|---|
| a number from 0 to 255 | `count_words`, as now | the exit code |
| `nothing` | `say_hello()` | exit code 0 |
| another number | `give_large_number()`, `give_negative_number()` | exit code 1, `the exit code 256 is not from 0 to 255`, the second line |
| a fault | `stop_with_error()`, `read_outside(Vector{String})` | exit code 1, the text of `error`, and `the index 5 is outside, the number of elements is 1`, the second line |
| a full stack | `fill_stack()` | exit code 1, `the stack is full`, the second line |
| no more memory | `fill_memory()` under `ulimit -v 1000000` | exit code 1, `the run used … bytes of memory`, the second line |
| a crash in a C library | `crash_in_c()`, `strlen` of the address 0 | the signal `SIGSEGV` |
| a missing C library | `call_greeting()`, with a library that the test compiles and removes after the build | exit code 7 with the library; without it, exit code 1, the text of `dlerror`, the second line |

`say_hello()` also runs under `ulimit -v 1000000`. `collect` gets a test of its own: a program without tests, a build, an edit of one function, a build,
and `collect` deletes one block and keeps the others with the caller.

**Found in the work:**

- **`collect` deleted the code of the C functions.** A C function is a slot without a thing, and `collect` kept only the code of the things. So a build
  after `collect` compiled the C functions again: 4 for `count_words`. It also did so for the code of the tests. `collect` now reads the head of the code
  text of each function that it keeps, and keeps the code of each C function that the head names. The server in Julia has the same fault, and it stays
  there: this server goes away in step 5 of [the system that needs no Julia](the-system-needs-no-julia.md), and the random programs of the comparison of
  the two servers have no C calls, so both still give the same answers.
- **LLVM made a loop of a recursion without end.** `go_deep(depth + 1) + 1` ran without end in place of a full stack, because LLVM can change a recursion
  whose result goes into an addition into a loop. Stock Julia gives `StackOverflowError` for the same function. The test uses `depth - go_deep(depth + 1)`.
  The difference from Julia is an open point for [the plan of the compiler](the-compiler-compiles-itself.md).

## 18. What step 3 gave

Step 3 ran on 2026-12-18. The design of section 17 holds, with the two facts that its end names.

**Each row of section 6 has a test** in `test/BuildTest.jl`, with one program of ten start functions:

| Row | The lines on the error output, and the exit code |
|---|---|
| a number from 0 to 255 | none; the number |
| `nothing` | none; 0, also under `ulimit -v 1000000` |
| another number | `give_large_number: the exit code 256 is not from 0 to 255`, and the same for -1; 1 |
| `error` | `stop_with_error: the notes are missing`; 1 |
| an index outside of an array | `read_outside: the index 5 is outside, the number of elements is 1`; 1 |
| a full stack | `fill_stack: the stack is full`; 1 |
| no more memory, under `ulimit -v 1000000` | `fill_memory: the run used 256196608 bytes of memory` on this machine; 1 |
| a crash in a C library | none; the signal `SIGSEGV` |
| a missing C library | `call_greeting: …/libgreeting.so: cannot open shared object file: No such file or directory`; 1. With the library: 7 |

Each line with the exit code 1 is followed by a line such as `fill_stack: made from program 2 of main`.

**`collect`.** In a program without tests, a build, an edit of `is_space` and a second build give 10 blocks. `collect` deletes 1, the old general code of
`is_space`, and keeps 9: 4 functions, 4 C functions and the code that calls `count_words`. A build after it compiles 0 functions and gives the same bytes,
and a second `collect` deletes nothing.

**The tests:** `BuildTest.jl` passes 54 checks in 3.8 s. Its test of the container skips inside of `julia-worktree run`. The whole suite passes with 2 cores:
33 files, 68,484 checks, 153.4 s. The comparisons `servers`, `store` and `collect` give no difference in 10 rounds each.

**Open points:**

- **The recursion that LLVM makes a loop** of section 17, for the plan of the compiler.
- **A `SIGSEGV` that does not come from a fault,** such as one that `kill` sends, goes back to the program once, because the handler gives the address back
  to the system and returns. A real fault comes again and ends the process.
- **A file that is not complete,** such as a list with a slot outside of the table, ends with `fail`: a line without the name of the file, and the exit
  code 100.

## 19. The design of step 4

Written on 2026-12-18, before the work. All choices are proposals of the assistant.

**The programs.** Parts 1 to 3 use the random programs of the comparison `language`: up to 4 structs, 4 constants, 2 to 8 functions, and the functions
`run_1`, `run_2` and `run_3`, which take a text and give a text that describes a result. Each program also gets a start function:

```julia
function start_run(arguments::Vector{String})::Int
    text = ""
    if arguments[1] == "1"
        text = run_1(arguments[2])
    elseif arguments[1] == "2"
        text = run_2(arguments[2])
    else
        text = run_3(arguments[2])
    end
    write_output(text)
    return 0
end
```

**Part 1, the same result,** is a new kind of `run-comparisons.jl`, `executables`. A round makes 20 programs. For each one, the server in the language
builds a file, and the file runs with the arguments `k ""` and `k héllo` for each `run_k`. `run_calls` of `LanguageRun.jl` runs the same calls with the
code of the tests. A call that ends well must print the text of `run_calls`, with the exit code 0. A call that stops must print `start_run: ` and the text
of the fault, with the exit code 1. 50 rounds give the 1,000 programs.

- A fault of the memory counts apart, because the region of a test has 1 GB and that of a file has the memory of the machine. Its text has the size of the
  region.
- When the variable `GIULIA_EXECUTABLES` names a folder, each round writes each file there, with a line for each call and what the file gave on this
  machine. Part 3 needs this.

**Part 2, kept code,** is the kind `builds`. A round makes 8 random programs, where the same name has another type, as in the comparison `questions`, and
gives the first one to the branch. Each of its 50 edits takes one or two definitions of another of the 8 programs, and the file is built again. Then the
test deletes each row of the table `code` of the store with SQLite, and the file is built a second time. The server keeps running, because it reads the
table for each block (changed in the work: the design stopped and started the server). The second build must give the same answer, and when it wrote a
file, the same bytes, and it must compile again. 20 rounds give the 1,000 edits.

- **Rejected:** a second store with the same edits. A slot gets its number at its first code, so the numbers of a second store differ, and with them each
  block.

**Part 3, without Giulia,** is [executables-in-container.sh](../../probe/executables-in-container.sh). It runs each call of the folder of part 1 in one
container of `podman` with `ubuntu:22.04` and no network, and compares the output, the error output and the exit code with what the file gave on this
machine. It runs outside of `julia-worktree run`, because a container can not start in its sandbox.

**Part 4 and the measures** are [executable-measures.jl](../../probe/executable-measures.jl). The program is the compiler with `compile_text` of
`SelfCompileTest.jl`, as in step 1, and the start function `compile_file(Vector{String})`, which reads a file with the C library, and writes what
`compile_text` gives:

| Measure of section 9 | How the probe measures it |
|---|---|
| part 4 | the file compiles the source of the compiler; the bytes must be those of `run_calls` with `compile_text` |
| 1. the first build of the compiler | the time of `build` in a new store, in a job with 8 cores |
| 2. a build after an edit of one function | the time of `build` after `set` of one changed function that `compile_file` reaches |
| 3. the size of a file that only gives a number | the size of the file of `give_zero()::Int` |
| 4. the time of this file | the median of 1,000 runs, from the start to the end of the process |
| 5. the compiler as a file | the median of 30 runs of the file against 30 runs of `giulia run-functions` with the code of the tests |
| 6. the oldest C library | the highest version `GLIBC_` that `objdump -T` finds in the run process |

When a limit does not hold, the report names the cause. Measure 2 is the one at risk: [section 16](#16-a-hello-world-from-a-clone-to-its-run) found that
a build that compiles nothing needs 45 ms.

**The tests:** `BuildTest.jl` runs one small round of each new kind.

## 20. What step 4 gave

Step 4 ran on 2026-12-18. The design of section 19 holds, with one change in part 2: the server keeps running when the test deletes the code. The
numbers are those of the branch after the merge of `main` with the search for free memory (step 2 of the memory plan) and the holder.

**The proof:**

| Part | Result |
|---|---|
| 1. the same result | 50 rounds, 1,000 programs, 6,000 calls: no difference, 0 faults of the memory, 92.6 s with 6 processes |
| 2. kept code | 120 rounds, 6,000 edits: 1,062 builds wrote a file and 4,938 refused, all equal to a build after the delete of all code, which compiled again. 140.2 s |
| 3. without Giulia | the 6,000 calls in `ubuntu:22.04` (GNU C library 2.35): no difference. The container has no file of LLVM or SQLite, and no `giulia`. `debian:12` (2.36) gives no difference either |
| 4. a large program | the compiler as a file of 358,625 bytes compiles its source to 4,809,381 bytes, the same as `run_calls` with `compile_text` |

Most random edits of part 2 refuse, because they mix definitions from programs where one name has another type. So part 2 ran 120 rounds in place of
20, to compare more than 1,000 files. Parts 1 and 2 run with the settings of the tests: a search for free memory after each 100 values, the move of all
values, and a check of the memory after each call.

**Three faults that the proof found, all fixed:**

- **A 0 byte in the text of a fault.** The first run of part 1 gave 4 different calls in the rounds 1023 and 1045. `error` got a text such as
  `"a\x7f\0\xc8"`, and the file printed only `a\x7f`, because `fprintf` with `%.*s` stops at a 0 byte. `stop_run` now writes the reason with `fwrite`.
  `stop_with_error` of `BuildTest.jl` now has a 0 byte in its text.
- **The C library 2.38.** The memory work on `main` reads `GIULIA_SEARCH_EACH` with `atoll`. With `_GNU_SOURCE`, the headers of the C library 2.38
  make it `__isoc23_strtoll`, so no executable of `main` started in Ubuntu 22.04: `version 'GLIBC_2.38' not found`. The suite did not see it, because
  its container test skips inside of `julia-worktree run`. The run process now reads the number itself, and `BuildTest.jl` checks with `objdump -T`
  that the run process needs the version 2.35 at most. This test runs in the sandbox too.
- **Lost lines in the list of the calls.** Julia opens a file with `"a"` and goes to its end once, without `O_APPEND`. So the 4 processes of part 1
  lost 2 of 6,000 lines. Each round now writes its own list, and the container script checks that each output has a line.

**The measures,** from [executable-measures.jl](../../probe/executable-measures.jl) in a job with 8 cores, in a normal run without the memory settings
of the tests:

| | Measure | Found | Limit | |
|---|---|---|---|---|
| 1 | first build of the compiler | `set` 553 ms and `build` 434 ms, 463 functions compiled | 2 s | holds |
| 2 | build after an edit of one function | 72.1 ms, 1 function compiled; a build without an edit 57.6 ms | 50 ms | **did not hold**; 25.3 ms since the fix below |
| 3 | size of a file that only gives a number | 86,107 bytes | 80 kB | **did not hold**; holds with the limit of section 22 |
| 4 | from start to end of this file | 0.195 ms, the median of 1,000 runs; `/bin/true` 0.166 ms | 1 ms | holds |
| 5 | the compiler as a file, against the code of the tests | 173 ms against 176 ms, the median of 30 runs: 1.4 % faster | 5 % slower | holds |
| 6 | the oldest C library | `GLIBC_2.34` | 2.35 | holds |

A time of measures 1 and 2 is that of the client `giulia`, from its start to its end. The server started in the new store in 0.5 s, and the store had
12.4 MB. Measure 4 starts the file with `posix_spawn` and waits for its end. In measure 5, both runs start a process and read the output through a pipe.
Before the merge of `main`, on the same machine: measure 2 was 65.5 ms, measure 3 77,915 bytes, and measure 5 141 ms against 145 ms.

**The cause of measure 2.** A build without an edit needs 4 ms for `give_zero`, but 45 to 55 ms for the hello world. The difference is the C function. A
trace of the server shows that each such request reads all of `libc.so.6` (2,190,608 bytes) and then computes for 37.5 ms: the hash of the library,
which is its version. The table `libraries` must keep this hash with the size and the time of the file, but it stays empty. Only the code of a C
function asks for the version, and a build or a run of tests does not write what it asked into the store, so `LIST_LIBRARIES` stays empty too. With a
library of 15 kB, the same build needs 6 ms. Each `test` of a program that calls `libc.so.6` has the same 37 ms. Without them, a build after an edit
of one function would need about 35 ms. This number is an estimate, not a measure.

**Measure 2 holds since 2026-12-18.** The plan [the store keeps the version of each library](../done/the-store-keeps-the-version-of-each-library.md)
makes the table `libraries` keep each version that a request computes. A build of the compiler after an edit of one function now needs 25.3 ms, and
one without an edit 12.2 ms.

**The cause of measure 3.** The run process grew from 74,160 to 83,240 bytes with the pages, the search and the moves of the memory plan. The code of a
file starts at a full page, so `give_zero` has 86,016 bytes before its code.

**Proposals for the owner** (the assistant's):

- **Measure 2:** a request that computes the version of a library that the table does not have writes it into the table when it writes into the store,
  as a build that compiles does. A request that only reads computes it as today. The check of the size and the time of the file stays, so a library
  that changed gets its new hash. The other ways are a new limit, or the version from the size and the time of the file without a hash, which does
  not see a library with the same size and time.
- **Measure 3:** a new limit of 90 kB, because the search for free memory is a part of each executable. A smaller run process, such as one compiled
  with `-Os`, is another way.

**The tests:** `BuildTest.jl` passes 57 checks in 11.1 s, with a small round of `executables` and of `builds`. The whole suite passes with 4 processes: 34 files,
68,575 checks, 68.7 s.

**Open points:**

- **musl.** A file does not start in `alpine:3`: the shell says `not found`, because the system has no loader of the GNU C library.
- **The memory settings of the tests.** An executable also reads `GIULIA_CHECK_MEMORY`, `GIULIA_SEARCH_EACH` and `GIULIA_MOVE_ALL`. With them, the
  compiler as a file needs 446 ms in place of 173 ms.

## 21. A study of the size of an executable

On 2026-12-18 the owner asked for the compile time, the size and the run time of the file of measure 3, and for ways to make them better. The owner
decided to keep the result as study evidence and to change nothing now. Section 22 gives the limit that the owner set after the study.

**How it was measured.** A server of `main` at 97587f7 built `give_zero` and the compiler (`compile_file(Vector{String})`). A script put the program
of each file behind other forms of the run process, with new places in its list. A second script cut a run process after the last part that the loader
loads, and removed the section headers. A start time is the median of 3,000 starts with `posix_spawn`, with the output to `/dev/null`. A time of the
compiler is the median of 30 runs on the input of part 4. All times come from jobs of `bounded-run`. Each form of the run process gave the same 4,809,381
bytes of output of the compiler. The scripts were in a scratch folder, and they are not kept.

**The compile time.** `set` of `give_zero` needs 4 ms, its first `build` 7 ms, and a build of kept code 2 to 3 ms. `cc` compiles the run process in
0.75 s, once for each version of `giulia`.

**The parts of the file.** The run process is 96.7 % of the file:

| Part | Bytes |
|---|---|
| the run process | 83,240 |
| the list: 8 numbers and 1 entry | 80 |
| the source | 55 |
| the padding, so that the code starts at a page | 2,641 |
| the code | 75 |
| the end | 16 |
| the file | 86,107 |

**The forms of the run process.** Each form adds options to `cc -std=c11 -D_GNU_SOURCE -O2 -Wall -Wextra -rdynamic`:

| Form | What it removes | Run process | `give_zero` |
|---|---|---|---|
| now | | 83,240 | 86,107 |
| `-s` | the symbol table: 11,352 bytes | 71,888 | 73,819 |
| `-s -z noseparate-code` | the page between the segments: 4,096 bytes | 67,792 | 69,723 |
| the same, and `-fno-asynchronous-unwind-tables` | the unwind tables: 8,192 bytes | 59,600 | 61,531 |
| the same, with `-Os` in place of `-O2` | 12,368 bytes: a smaller code | 47,232 | 49,243 |
| only the files of a run, with `-O2 -s -z noseparate-code` and no unwind tables | the server, the client and the tests | 30,928 | 32,859 |
| `-O2`, cut by the build | the symbol table and the section headers | 69,648 | 73,819 |
| `-O2 -z noseparate-code`, cut by the build | the same | 65,552 | 69,723 |

The files of a run are `Executable.c`, `Machine.c`, `Call.c`, `Program.c` and the helpers of `Main.c`. A cut run process makes the same `give_zero`
as `-s`, because the code starts at the next page.

Without the padding, the code follows the source. Then `give_zero` has 83,466 bytes with the run process of now, and 65,778 bytes with the last row.
These sizes are computed, not measured. `open_program_part` maps the code from a place at the start of a page, so this needs a change of the run process.

**The times.** No form changes the start by more than 0.01 ms:

| Job | C program that gives 0 | now | `-s -z noseparate-code`, no unwind tables | other forms | compiler |
|---|---|---|---|---|---|
| 1 | 0.137 ms | 0.177 ms | 0.175 ms | with `-z lazy` 0.173 ms; only the files of a run 0.169 ms | 165 to 166 ms; with `-Os` 199 ms |
| 2 | 0.136 ms | 0.171 ms | 0.168 ms | cut 0.170 ms; `-z noseparate-code`, cut 0.168 ms | 163.8 to 164.6 ms |

`-Os` makes the compiler 21 % slower. `-z lazy` gives no gain. In an earlier job, `/bin/true` needed 0.145 ms.

**Where the start goes.** The `giulia` binary, started without a program to run, needs almost all of the time that a file needs more than a C
program: 455,000 cycles in the kernel and 222,000 in the process, against 357,000 and 175,000. The steps of the file add about 7 µs: the read of the
list, the map of the code and the regions of memory. The maps of the regions are cheap. The loader needs about 38,000 cycles and does 178 relocations,
against 96 for the C program.

**What is debug information.** The symbol table and the unwind tables are debug information. The page between the segments and the padding are only
layout. The C symbols name the C functions of the runtime, never a Giulia function. A file that stops with an error names its program and its branch,
and `giulia explain` finds the Giulia source with them. So the symbols help only a person who debugs the runtime in C. A debugger needs the unwind
tables for a stack of the C functions, also from a core file. They are in a part that the loader loads, so only a compile can remove them.

**Ways that the study found** (the assistant's, not decided):

- The build cuts its copy of the run process. The `giulia` binary keeps its symbols. The `giulia` binary of the same build probably gives a debugger
  the symbols of a file, because the loaded bytes are the same. This is not tested.
- `-z noseparate-code` and no padding help in each form.
- With the three, `give_zero` has 65,778 bytes, under the limit of 80 kB of that day.
- A second run process with only the files of a run gives 32,859 bytes. It changes decision 68, which makes a file from the run process of the
  server. This is the time to decide about a form for a release.

**The option for a release** (the owner, 2026-12-23): "Yes, we can have a compiler option to reduce binary size while losing debugging help, this is
useful for release versions". So a build without the option keeps the names of the C functions of the run process in each file, and a build with the
option leaves them out. A probe with `--strip-all` in the link of the small run process made each executable 12 to 16 KB smaller, about 10 % of the
smallest one. The option is `giulia build --small`. The owner said on 2026-12-23: "start the --small option when step 2 is on main". This is step 2 of
[the plan of the texts with values](../done/a-program-prints-values-and-reads-numbers.md).

**Done on 2026-12-23** ([decision 171](../../documentation/design/architecture-decisions.md#171-a-small-build-leaves-out-the-names-for-a-debugger)). The build cuts its own copy of
the run process, as the first way above, but it keeps the headers of the loaded sections: `gdb` stops with an internal error on a file without them. `give_zero` has 135,259 bytes with the option, and 151,643 without it: 16,384 bytes less. The normal file
has the same bytes as before. The option needs no new seed, because the run process and the compiler stay the same. Only the client changed in C: it finds
the path of the file among the words of the command.

## 22. The limit of measure 3

On 2026-12-19 the owner set the limit of measure 3 to 200,000 bytes, and asked for a plan for a run process only for executables. The owner
decided in three steps:

1. The owner chose 90 kB first. A measure on `main` at da09ced gave 90,203 bytes. The memory work after the study made the run process larger: the
   empty block (90466e2) and part 4 of the memory plan (da09ced). The run process grew from 83,240 to 87,712 bytes, and the code of a file starts at
   the next page, so the file grew by one page.
2. The owner then chose 100,000 bytes from three limits: 90,000 bytes, 92,160 bytes (90 KiB) and 100,000 bytes.
3. Before the land, the instances of the plan of the tools of an agent landed on `main` (aa0dbf4). They add `InstanceRun.c` and `Print.c` to
   `runtime/`, and an executable does not start instances. The run process grew to 114,256 bytes, and the file to 114,779 bytes. The owner then set
   200,000 bytes.

**The measures on `main` at aa0dbf4,** from [executable-measures.jl](../../probe/executable-measures.jl) in a job with 8 cores:

| | Measure | Found | Limit | |
|---|---|---|---|---|
| part 4 | the compiler as a file gives the same bytes as the code of the tests | equal: 5,180,937 bytes from a file of 432,481 bytes | equal | holds |
| 1 | first build of the compiler | `set` 634 ms and `build` 405 ms, 504 functions compiled | 2 s | holds |
| 2 | build after an edit of one function | 27.3 ms, 1 function compiled; a build without an edit 12.8 ms | 50 ms | holds |
| 3 | size of a file that only gives a number | 114,779 bytes | 200,000 bytes | holds |
| 4 | from start to end of this file | 0.192 ms, the median of 1,000 runs; `/bin/true` 0.160 ms | 1 ms | holds |
| 5 | the compiler as a file, against the code of the tests | 170 ms against 170 ms, the median of 30 runs: 0.3 % faster | 5 % slower | holds |
| 6 | the oldest C library | `GLIBC_2.34` | 2.35 | holds |

The server started in a new store in 2.71 s at aa0dbf4 and in 7.29 s at da09ced, against 0.5 s in section 20. This plan did not look for the cause.
`executable-measures.jl` checks the limit of 200,000 bytes.

**Since 2026-12-19, the small run process.** The plan [an executable carries only the code of a run](../done/an-executable-carries-only-the-code-of-a-run.md)
makes `giulia` carry a run process with only the code of a run. `give_zero` has 49,243 bytes, and the limit of measure 3 is 80,000 bytes again.

**The limit of 60,000 bytes.** The owner set it on 2026-12-19, after the land of the small run process (ed11d8b). The file grows in steps of 4,096
bytes, because its code starts on a new page. Of the 45,280 bytes of the small run process, the link keeps about 20 kB of code and data. The rest is
the headers, the tables of the symbols and the alignment of the pages.

| Source file | Kept code and data |
|---|---|
| `Machine.c`, the memory | 13,919 bytes |
| `Executable.c` | 2,502 bytes |
| `Call.c` | 2,404 bytes |
| all others | 1,264 bytes |

`Machine.c` is the part that can grow, with steps 3 to 6 of the plan of the memory. The server and the instances do not change the size of an
executable. A file of 15 pages has 61,531 bytes, so the run process can grow by 11,929 bytes before measure 3 fails: more than 80 % of the code of
the memory today. The owner chose this limit from 50,000, 55,000 and 60,000 bytes, which give 3,737, 7,833 and 11,929 bytes of room.
