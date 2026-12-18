# A program becomes an executable

> **Status (2026-12-18):** approved by the owner, who decided its main points in a discussion on 2026-12-17. Step 1 is
> done ([section 13](#13-what-step-1-gave)). Step 2 is done ([section 15](#15-what-step-2-gave)). Step 3 is next.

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
  [GR-FAST-CODE](../../documentation/requirement/requirements.md#gr-fast-code) asks for the speed of Julia.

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
- [ ] **Step 3: the ends of a run.** The table of section 6, the limits, the missing library, and the rule for `collect`.
  *Done when* each row of the table has a test, and `collect` deletes the general code of a function that no branch has, and no other.
- [ ] **Step 4: the proof and the measures** for the language of that day. Section 9, with a report in this plan.
- [ ] **Step 5: the parts of plans B to E.** Section 7, and then the proof again.
  *Done when* the proof holds for random programs with open calls, closures, exceptions, tasks and files.
  *Needs* these plans.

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
| 3 | size of an executable that only gives a number | the run process has 65 kB | 80 kB |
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
- **The documents** get the file and the command in the anatomy. Decisions 66 to 68 and the requirement [GR-EXECUTABLE](../../documentation/requirement/requirements.md#gr-executable) become "built".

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
