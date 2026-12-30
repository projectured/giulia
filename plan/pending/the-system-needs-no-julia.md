# The system needs no Julia

> **Status (2026-12-25):** approved by the owner. Steps 1 to 4 are done ([section 9](#9-what-step-1-gave), [section 10](#10-what-step-2-gave),
> [section 12](#12-what-step-3-gave), [section 14](#14-what-step-4-gave)). Step 5 has its design ([section 15](#15-the-design-of-step-5)), and steps 5 and 6 are open. They come before step 7 of
> [the compiler that compiles itself](the-compiler-compiles-itself.md).

## 1. The goal

After step 6 of the plan of the compiler, no Julia process runs when an agent works with Giulia. But a person who clones the project still
needs Julia, in four places that no plan removes:

| Place | Why it needs Julia |
|---|---|
| the first start | Julia runs the source of the compiler one time, and this run makes the first machine code. |
| two libraries | LLVM and SQLite are the files that come with Julia and its packages. |
| the tests | All 36 files, 6,554 lines, are in Julia. They also use the package in `src/`, so the server in Julia can not go before them. |
| the check of the results | Tests compare programs with stock Julia. |

This plan answers one question:

**Can a person or an agent clone, start, change and test Giulia on a machine that has no Julia?**

Stock Julia then has one use: a check that nobody needs for this work, in a folder that nothing else uses.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | Giulia moves away from Julia completely. Its files get the ending `.gl` in place of `.jl`. | the owner, 2026-12-17 |
| 2 | Stock Julia stays as an optional check until the projectured editor runs in Giulia. | the owner, 2026-12-17, who agreed to this proposal |

All other choices are proposals of the assistant:

| | Proposal | What it replaces, and why |
|---|---|---|
| 3 | Git holds the machine code of one older compiler and server, the **seed**. It starts the system from nothing. | The seed as a text for LLVM. A person can read it, but it is 11 times larger, and the C program needs new code to compile it. |
| 4 | LLVM and SQLite are those of the system, such as the packages `libllvm22` and `libsqlite3-0` of Ubuntu. | Files of our own for a download. Nothing that we measured needs them. |
| 5 | A test holds its expected result. | A test that asks Julia each time. Then each test run needs Julia. |
| 6 | The check with Julia uses only the commands of `giulia`. | The package in `src/`, which runs the compiler inside of a Julia process. It is a second server that each change must keep correct. |

## 3. What the probes showed

All numbers are from 2026-12-17, with `main` at 600324e.

**The libraries of the system work.** In a copy, two lines named the LLVM and the SQLite 3.46.1 of Ubuntu in place of those of Julia. Then the
whole suite ran, one time with each version of LLVM. The number of checks differs a little from run to run.

| LLVM of the system | Checks that passed | Checks that failed |
|---|---|---|
| 20.1 | 67,280 | 0 |
| 21.1 | 67,274 | 0 |
| 22.1 | 67,280 | 0 |
| 23.0 | 67,304 | 0 |

**A stored compiler starts without Julia.** [start-without-julia.jl](../../probe/start-without-julia.jl) wrote the machine code of the compiler for
each processor of the kind x86-64. Then the run process in C, which needs only the C library, ran it with an empty environment. The compiler compiled its own source in
0.16 to 0.18 s, and gave the same 3,359,463 bytes as inside of Julia. The run process needed no change.

| Form of the seed, for the compiler alone | Size | Compressed with `xz` | Before it can run |
|---|---|---|---|
| machine code | 285 kB | 79 kB | nothing |
| text for LLVM | 3,235 kB | 145 kB | 5.0 s in LLVM on one core |

**The new names are a small change.** In a copy, the 25 files of the compiler, the test program of the language and the names of the groups got the
ending `.gl`. This changed 102 lines in 48 files, and all 67,258 checks of the suite passed. The examples in the documents, such as
`motion.jl`, come on top.

## 4. The design

### The files

| Folder | Today | After this plan |
|---|---|---|
| `compiler/` | Giulia, with the ending `.jl` | Giulia, `.gl` |
| `server/` | does not exist | Giulia, `.gl`, from step 6 of the plan of the compiler |
| `test/` | Julia | Giulia, `.gl` |
| `seed/` | does not exist | the seed |
| `runtime/` | C | C |
| `comparison/` | does not exist | Julia: the optional check, with its own `Project.toml` |
| `probe/` | Julia and C | as today. A probe is the record of a finished measure, and nobody runs it again. |
| `src/`, `Project.toml` | Julia | gone |

A file of Julia never gets the ending `.gl`. It goes away when Giulia code takes its place.

**The names of the groups.** A group has the name of a file, and the compiler accepts only names that end in `.jl`. The rule becomes `.gl`, also for
`main.gl`. This must be done before step 6 of [the bound database](../done/the-program-is-a-bound-database.md), because `giulia save` then writes
files with these names into git. A store of today has groups with the old ending, so the number of its form grows by one, and the server refuses it.

**The colors.** GitHub and VS Code do not know `.gl`. The file `.gitattributes` tells GitHub to show it as Julia, and
`.vscode/settings.json` does the same for VS Code.

### The libraries

- **Which LLVM:** the server takes the newest version from 20 to 23 that the system has. Only these four passed the suite. A variable can name
  another file.
- **A library that is missing** gives an error that names the package to install.
- **The key of the machine code** already holds the version of LLVM. So another version makes the code again, and no old code is used.

### The seed

The seed is three files: the machine code, the slot and the place of each function, and a line that says from which program, with which version of LLVM
and for which form of the machine it was made.

```
git clone …
cc -O2 -o giulia runtime/*.c
./giulia start store &          # the store is empty: the seed runs, and loads and compiles the program of the clone
store/giulia test main
```

The names of the commands come from step 6 of the plan of the compiler.

1. The run process maps the seed, which is a compiler with its server.
2. The seed loads the text of the compiler and the server from the clone, and compiles it for this processor.
3. The new compiler compiles itself. When both results have the same bytes, the new one becomes the server.

**The seed is old, and that is correct.** It only must compile the source of today. A new seed is necessary in two cases: the source uses a part of the
language that the seed does not know, or the machine in `runtime/Machine.c` gets another form. Then an agent makes two commits:

1. The compiler learns the new part, but does not use it. The command `giulia write-seed` writes the new seed from this program.
2. The compiler uses the new part.

A test starts an empty store with the seed. So a commit that needs a new seed fails its tests until it has one. Each new seed adds about 80 kB to
git, and more when the server is in it.

### The tests

A test is a Giulia function, and `giulia test main` runs it. So the tests get what each program has: after an edit, only the tests that the
edit reaches run again.

| Kind of test | Files of today | Lines | Where it goes |
|---|---|---|---|
| the compiler: reader, checker, printer, binder, questions, the language | 16 | 3,343 | `test/` |
| the server: store, merge, runs, many agents, `collect`, reports | 10 | 2,217 | `test/` |
| the comparison with Julia | 6 | 633 | `comparison/` |
| the tools: the suite, long comparisons, measures, documents | 4 | 361 | `test/`, or `comparison/` when they need Julia |

9 files of the first two kinds also ask Julia at some places. These places become two things:

- **A normal test with its expected result.** Julia gives this result one time, and a person can read it in the test:
  `test_split_text() = run_split_text("a,b") == "a|b"`.
- **A line in `comparison/`,** which asks Julia again.

**Random tests stay normal tests** when they compare Giulia with itself, such as a kept answer with a new one. They use a small random number generator in
Giulia, and the seed of a round is an argument. A random program whose result only Julia knows goes to `comparison/`.

**A test of the server** starts a server of its own in an empty folder, with calls of C, and sends it commands. If a test needs
a part that the language does not have, the work stops and names it.

### The optional check

`comparison/` is a Julia program that uses only the commands of `giulia`. It compares:

| What | How |
|---|---|
| the reader | random texts: the parser of Julia accepts the same ones and gives the same tree |
| the language and its library | random programs, each expected result in `test/`, and random arguments give the results of stock Julia |
| the names | the list of the names that a program can not use is that of Julia |
| the compiler | stock Julia runs the source of the compiler, and gives the same texts for LLVM as the machine code |

The last row is important. A compiler with a fault can compile itself to equal bytes and still be wrong. The seed can carry such a fault from version to version.

**Who runs it:** an agent that changes the language, its library or the machine code runs it before the change lands. All other work does not need it. A report
of such a change says when the check did not run.

**The plans that are approved already** ask for tests that compare with stock Julia: the calls, the fields, the memory, the macros and the values. These comparisons go into
`comparison/`, and each rule also gets a normal test with its result.

**The end of the check.** When the editor runs in Giulia, `comparison/` and the probes in Julia go away. Then the owner also decides whether a program
must still give the result of Julia.

## 5. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the names** (2026-12-17, section 9). The ending `.gl` for the compiler, for the test program of the language and for the groups, and the settings for the colors.
  *Done when* the whole suite passes, no file in `compiler/` ends in `.jl`, and a store with the old names is refused with a clear message.
  *Before* step 6 of the bound database.
- [x] **Step 2: the libraries of the system** (2026-12-17, section 10). LLVM and SQLite, the search for them, and the errors.
  *Done when* the whole suite passes with each of the four versions of LLVM, and a missing library gives an error that names its package.
- [x] **Step 3: the seed** (2026-12-18, design: section 11, result: section 12). The three files, `giulia write-seed`, and the start with an empty store.
  *Done when* a clone starts with the seed, and the compiler that it makes compiles itself to the same bytes. A change that needs a new seed must
  fail the test, and the two commits of section 4 must make it pass.
  The functions that select the code and write it into files are also for [the executables](a-program-becomes-an-executable.md).
- [x] **Step 4: the tests of the compiler** (2026-12-25, design: section 13, result: section 14), and `comparison/` for the reader, the language, the names and the compiler.
  *Done when* measure 4 holds for 1,000 random faults in the compiler.
- [ ] **Step 5: the tests of the server** (design: [section 15](#15-the-design-of-step-5)). Then `src/` and the package go away.
  *Done when* measure 4 holds for 1,000 random faults in the server, and git holds `.jl` files only in `comparison/` and `probe/`.
- [ ] **Step 6: the proof and the measures.** Section 6, with a report in this plan.

Steps 4 and 5 come directly after the new server, for two reasons. Until then, the server in Julia and the one in Giulia both exist, and each change must
keep both correct. And step 7 of the plan of the compiler needs tests that the server itself can run.

## 6. The proof and the measures

**The proof** runs in a container that has Linux, a C compiler, LLVM and SQLite, and no Julia:

1. clone, start, and run all normal tests;
2. an agent changes a function of the compiler and one of the server, and the server takes the update;
3. the new seed that `giulia write-seed` makes there starts an empty store.

Beside it, the optional check runs one time on a machine with Julia, with 10,000 random programs. One difference stops the plan until its cause is known.

**The measures.** The limits are proposals.

| | Measure | Today | Limit |
|---|---|---|---|
| 1 | from a fresh clone to the first answer of the new server, 8 cores | the LLVM part of the compiler alone needs 5.0 s on one core | 20 s |
| 2 | size of the seed | 285 kB, the compiler alone | 1 MB |
| 3 | all normal tests from an empty store, 8 cores | limit of the tests in many processes: 35 s | 35 s |
| 4 | random faults that the normal tests find, against the tests in Julia on the same faults | all that the tests in Julia find | no fewer |
| 5 | time of LLVM for the whole compiler, for each of the four versions | one measure with version 23 | a report |

For measure 4, the faults that only the old tests find get a look, one by one. If a limit does not hold, the report names the cause, and the owner decides.

## 7. Not in this plan

- **The server in Giulia.** It is step 6 of the plan of the compiler. Its hash function (SHA-256) also comes there, because the server uses the one of Julia
  today.
- **A language that differs from Julia.** Each program that Giulia accepts still gives the result of stock Julia.
- **The converter** of the plan of the editor. It is a Julia program in the repository of the editor, and it goes with the switch.
- **Other systems.** Giulia runs on Linux with an x86-64 processor only, and so does the seed.

## 8. Risks

- **A check that is optional gets old.** Nobody sees a difference from Julia until somebody runs it. The rule of section 4 says who must run it.
- **A test in Giulia hides a fault of Giulia.** When the code for `==` is wrong, a test can pass for the wrong reason. The check in `comparison/` looks from
  outside, and measure 4 counts such cases.
- **The expected results are those of one version of Julia,** 1.14. Another version can give another result, for example another text of an error.
- **Nobody can read the seed.** The check is that the compiler that it makes gives the same texts for LLVM as stock Julia does.
- **A system with another LLVM.** A version after 23 is refused until the suite passes with it.
- **The tests can need more than the language has.** The tests of today use dictionaries and closures. The language gets both in other plans, and
  steps 4 and 5 can become smaller if these come first.

## 9. What step 1 gave

Step 1 ran on 2026-12-17. The 25 files of the compiler and the test program of the language end in `.gl`, and so do the names of the groups. A file in
`compiler/` with the ending `.jl` does not exist.

- **The suite:** all 25 test files pass, with 67,268 checks. One check is new: `motion.jl` is no name of a group.
- **An old store:** the number of the store form is 4. The version of before made a store, and the new version refused it with this text: `the store has the form 3, and this version of
  Giulia needs the form 4; use the version that made it, or a new folder`. The second half of the text is new, because the numbers alone do not say what to do.
- **The colors:** `.gitattributes` and `.vscode/settings.json`. Nobody looked at the result on GitHub yet, because GitHub needs the commit for it.
- **The places of a fault:** Julia still runs the source of the compiler one time, when it builds the package. So the test command also shows lines such as `Parser.gl:41`.
- **The plans that are done** and the probes keep the old names, because they say what was.

## 10. What step 2 gave

Step 2 ran on 2026-12-17. `src/Library.jl` finds LLVM and SQLite when a process calls them for the first time, so the build of the package holds no path of the machine.

**The whole suite with each version of LLVM.** Each run had its own copy of the project, so the machine code of the compiler came from the same version too. All runs had 3 cores and 4 GB:

| LLVM of Ubuntu | Files that passed | Checks | Time |
|---|---|---|---|
| 20.1 | 26 of 26 | 67,279 | 58.6 s |
| 21.1 | 26 of 26 | 67,279 | 52.0 s |
| 22.1 | 26 of 26 | 67,279 | 73.1 s |
| 23.0 | 26 of 26 | 67,279 | 61.6 s |

The times depend on the other work of the machine. The first run with 21.1 had one failure in `WorkersTest.jl`, which has nothing to do with LLVM: on a full machine, a file did not fill its memory in
the 6 s that the test gave it. Now only the files that never end have a short limit.

**A missing library** was tried in a system where an empty file stood in the place of the libraries. The server does not start, and says one of these lines:

```
the server can not run: the system has no library of LLVM with a version from 20 to 23; install one, which Ubuntu has in the packages libllvm20 to libllvm23, or put the path of the library into the variable GIULIA_LLVM
the server can not run: the system has no library libsqlite3.so.0; install SQLite, such as the package libsqlite3-0 of Ubuntu
```

**What the work decided** (proposals of the assistant):

- **The compiler gets machine code for each x86-64 processor.** Before, the package compared the features of the processor of the build with those of today. This fails with another version of LLVM:
  version 20 says that this processor has no `prefetchi`, and version 23 says that it has. The compiler compiled its own source in 0.113 s with the general code, and in 0.110 s with code for this
  processor (the median of 15 runs each). The seed of step 3 needs the general code anyway.
- **The server loads LLVM at its start.** The first version loaded it at the first edit, so a server without LLVM took commands and then failed.
- **An error at the start is one line,** and no longer the calls of Julia. This also holds for a store with an old form.
- **The key of the machine code** has the version of the LLVM that the process uses, and no longer the versions of Julia and of its LLVM. `LibraryTest.jl` checks that each version gives another key.

**The cost of a second LLVM in the process of the server:** none that the measure shows. A server that ran the tests of the example has 196 to 199 MB of private memory with and without it, and it is
ready after 0.72 to 0.76 s (3 runs each). The proportional share of the pages that it has together with other processes grows from 209 to 235 MB.

**What else changed:** the package needs no package from outside of Julia now. So a clone runs without `Pkg.instantiate()`.

## 11. The design of step 3

Written on 2026-12-18, before the work. All choices are proposals of the assistant.

**What a probe showed.** The server of today accepts its own source as a program of its store. One text of its 61 files, with a line such as
`# group compiler/Parser.gl` before each file, gave a branch 1,831 definitions in 0.88 s, with no error. The seed that Julia writes today has 1,308 functions in
757 kB: the code has 668 kB, the table 21 kB, and the list of the functions of the compiler 68 kB.

### The seed

The folder `seed` of the repository has three files:

| File | What it holds |
|---|---|
| `code` | a block of general x86-64 code for each function that the server reaches |
| `table` | the header, and the slot and the place of each block, as today |
| `source` | a text: the hash of the program, the compiler and the machine that made the code, and then a line for each function of the compiler |

The files `parts` and `block-source` of today become a part of `source`.

**The slots of a seed are those of the store that wrote it.** A block holds the numbers of the slots that it calls, so the seed must keep them. The
functions of the compiler are those of the groups whose names start with `compiler/`. Their marks tell the store which functions of the compiler an
answer used, as today.

### The command

`giulia write-seed <branch> <folder>` writes the three files of the program of a branch into a folder. The program must have `make_state()` and
`advance(ServerState)`. Each function that these two reach goes into the seed, in the order of the slots.

The blocks are for the general x86-64 processor. The store keeps them beside the blocks of this processor, with another machine. The functions that
find the reached functions and put their blocks into one file take a list of start functions, so `giulia build` of [the executables](a-program-becomes-an-executable.md) can use them.

### The start

The server takes its code from the folder `server` of the store. When the store has no such folder, it takes the code from the folder `seed` beside the program `giulia`.

When the store has no branch `server`, and the folder of the program `giulia` has the file `server/groups`, the server makes this branch from the clone:

1. The seed reads each file that `server/groups` names, and gives the branch `server` their text. Each file is a group with the path of the file as its name.
2. It compiles the program of the branch, and writes the three files into the folder `server` of the store.
3. It starts again with this code. If the new compiler is equal to the one that made the code, the new server is ready. Otherwise the new compiler compiles the
   same program. If the result has the same bytes, the new server is ready. Otherwise the server writes the result and starts again one more time, and the
   third result must have the bytes of the second one. If it does not, the server stops with an error.

A third result is necessary when the seed is older than the source, because an old compiler can make other code than a new one, also when both are correct.

**A store that has the branch `server` starts with its own code,** and reads nothing from the clone. Step 7 of the plan of the compiler gives this branch its updates.

**The tests start as today.** The folder `build` has no file `server/groups`, so a store of a test gets no branch `server`, and it runs the code that Julia writes.

**`server/groups` lists the files of the server, one on each line, in their order.** `compiler/EmptyStore.gl` and `compiler/NoStore.gl` are not in it,
because only the compiler in Julia uses them. A list says this. A rule about the names of the files would guess it.

### The run process of a clone

A person compiles it with `cc -std=c11 -D_GNU_SOURCE -O2 -rdynamic -o giulia runtime/*.c`. The server calls functions of this program, so
`-rdynamic` is necessary. When the command gives no `RUNTIME_VERSION`, the version of the run process is the hash of its own file.

### What stays until step 5

`src/ServerBuild.jl` builds the server for the tests, as today, but it writes the new form of the seed. Step 5 removes it.

### The tests

- **The seed starts a clone.** A test copies the files of the commit into an empty folder, compiles the run process, and starts an empty store. The server must
  answer. If the compiler of the seed can not compile the source, this test fails. This is the test of section 4 that a change which needs a new seed fails.
- **The compiler compiles itself to the same bytes.** A second test writes the seed of the branch `server` of this store, and starts an empty store of a second
  clone with it. The code that this store makes must have the bytes of the seed.
- **The command.** A program without `make_state()` gives an error, and a second `write-seed` gives the same bytes.

### Risks

- **The same program can get other slot numbers in another store.** A request numbers the slots in the order in which it finds them. The second test shows
  whether this order is the same.
- **Git grows with each seed.** The seed of today has 757 kB, and it changes only when the language or the machine changes.

## 12. What step 3 gave

Step 3 ran on 2026-12-18. The design of section 11 holds, with one change: a line of `source` for a function of the compiler has the name as `show` writes
it and the hash of its text for LLVM ([decision 81](../../documentation/design/architecture-decisions.md#81-a-seed-is-the-code-of-a-server-with-the-slots-of-the-store-that-wrote-it)).
The first form had the name of the slot and the answer `ASK_CODE`, and both hold the long numbers of things that each store draws in another way. With
it, two clones of one commit gave other bytes.

**The seed in git** is the code of the branch `server` of a clone that started from the seed of the build. It has 1,338 functions in 782,785 bytes: `code` has
692,201 bytes, `table` 21,472 and `source` 69,112. The three files have the bytes of the code of the store that wrote them.

**The start of a clone,** from an empty store to the first answer:

| Seed | Rounds | Time |
|---|---|---|
| the seed of this commit, 2 cores | 2 | 4.2 to 4.7 s |
| the same, 1 core on a full machine | 2 | 22.9 s |
| a store that has its own server | 1 | 0.11 s |

Round 2 compiles the branch again only when the compiler that made the code has another hash than the new one.

**The two commits of section 4,** in a probe with copies of the worktree:

1. The compiler learns `%`, as `rem`, in 6 lines, and no code uses it. A clone of this state starts with the seed of git (S0), and writes the seed S1.
2. The server uses `%` in `make_code_image`. A clone of this state with S0 does not start, after 0.11 s:

   ```
   the server can not run: the server of the clone can not be made: {"errors": [{"line": 19854, "message": "`length(code) % BLOCK_ALIGNMENT`: the operators are …"}, …]}
   ```

3. With S1, the same state starts in round 2. Its seed S2 starts a clone whose code has the bytes of S2.

So a change that needs a new seed fails the test "the seed in git starts a clone of this commit", and the two commits make it pass.

**A fault of the test runner** showed in the first run of `SeedTest.jl`. The runner measured the memory of a process as `resident - shared` of `statm`. A
fork shares the pages of its parent until one of them writes a page, but `statm` counts them for each process. The copy that compiles the server has
1.27 GB and forks two processes, so the runner counted 3.8 GB, while the group of the job used 1.4 GB. The runner now reads `Pss_Anon` of `smaps_rollup`,
only for the processes of the jobs, because this read takes about 0.4 ms for each process. A new file of `WorkersTest.jl` forks three copies after it
fills 320 MB. It passes under its limit of 700 MB, and it failed with the old measure.

**The tests:** the whole suite passes with 2 cores and 4 GB: 32 files, 68,431 checks, 151 s. `SeedTest.jl` takes 26.3 s, the longest file, and its four tests
start four clones. The comparisons `servers 10` and `store 10` give no difference.

**Open points:**

- **The line of an error in the source of a clone** is the line in the text of all 61 files together, such as `19854` above. `set_server_branch!` uses
  `answer_edit`, which ends the request with its answer. To name the file and its line, the function must do the steps of the edit itself.
- **`server/groups` and `src/ServerBuild.jl`** both know the files of the server until step 5 removes the build in Julia. The build reads the list.

## 13. The design of step 4

Written on 2026-12-22, before the work. All choices are proposals of the assistant.

**What changed since section 4.** The folder `test/` has 89 files with 23,004 lines. Section 4 counted 36 files with 6,554 lines. A count of each
file by its kind:

| Kind | Files | Lines | Step |
|---|---|---|---|
| the compiler | 13 | 5,431 | 4, except `LibraryTest.jl` |
| the server | 22 | 8,188 | 5 |
| a comparison with stock Julia | 9 | 2,239 | 4 for the reader, the language, the names and the compiler, and 5 for the others |
| a helper that other files use | 31 | 4,338 | with the files that use it |
| a tool: the runner, the measures, the faults, the documents | 14 | 2,808 | 5 |

The 12 files of step 4 are `ReaderTest.jl` (409 lines), `PrinterTest.jl` (282), `NamesTest.jl` (36), `RequestTest.jl` (190), `SelfCompileTest.jl` (49),
`MutationTest.jl` (31), `CheckerTest.jl` (837), `CheckedProgramTest.jl` (117), `QuestionTest.jl` (860), `BinderTest.jl` (690), `CodeTest.jl` (186) and
`LanguageTest.jl` (1,688). `LibraryTest.jl` starts `giulia` as a process and changes the environment, so it goes with the tests of the server in step 5.

**What the tests use and the language does not have:** dictionaries (104 places in `CheckerTest.jl`, 11 in `QuestionTest.jl`), closures (28 in
`QuestionTest.jl`, 14 in `CheckerTest.jl`, 10 in `CodeTest.jl`), `@testset` and `@test`, tuples, and files and processes. The compiler is written without
them, so a test of the compiler can be written without them too: a table becomes an array of a struct, and a closure becomes a function with a name.
These tests do not wait for the plans that bring these parts.

### Where a test lives

The tests of today test the compiler in its form without a store: `compiler/*.gl` with `NoStore.gl` and `EmptyStore.gl`. The Julia files in `src/`
give them `make_program(text)`, `check_program`, `make_checked_program` and `is_valid`. The server has the other form, with the store.

- **The program of the tests** is the compiler without a store, the helpers in Giulia that take the place of these files of `src/`, and the tests. The
  file `test/groups` names its files in their order. Each test is a file `test/<Name>.gl` beside the Julia file that it replaces.
- **A test** is a function `test_…()` without arguments that gives a `Bool`, as each test of a program of Giulia. A check that differs gives `false`,
  and `giulia explain` names the cause. One test has one subject, so that its name says what failed.
- **The branch `tests`** of a store holds this program. It is not the branch `server`, for one reason: the file `source` of the seed has the hash of the
  whole program of the branch `server`, so a test in this branch would need a new seed for each change of a test.
- **A run:** until step 5, a Julia file of the suite starts a clone with an empty store, gives the branch `tests` the files of `test/groups` with the
  commands of `giulia`, runs `giulia test tests`, and checks that each test passed. Step 5 removes this file, as the other files in Julia.
- **One program for each subject.** The owner decided on 2026-12-23 that the language tests and the full stack tests are programs of their own, each in a
  branch of its own: `language-tests` and `full-stack-tests`, beside `tests`. The lists of their files are `test/language-groups` and
  `test/full-stack-groups`. The reason: the program of the compiler alone needs most of the 30 s that a command has, and the language tests do not use the
  compiler. The program of the full stack also has names that the program of the language defines in another form.
- **The places that ask Julia** become a test with its expected result, and a line in `comparison/` that asks Julia again, as section 4 says.
- **A part of a test file that starts a server** goes to step 5.

### The parts

The number of parts is fixed. Each part ends with its tests green, the documents up to date, and one commit.

1. **Done on 2026-12-22 ([section 14](#14-what-step-4-gave)). The frame:** `test/groups`, the helpers in Giulia, the Julia file that runs the branch `tests`, and `ReaderTest.gl`. `ReaderTest.jl` asks Julia
   nothing and needs only `Example.jl`.
2. **Done on 2026-12-22 ([section 14](#part-2-the-printer-the-names-and-the-requests)).** `PrinterTest`, `NamesTest`, `RequestTest`, `SelfCompileTest` and `MutationTest`.
3. **Done on 2026-12-22 ([section 14](#part-3-the-checker)).** `CheckerTest` and `CheckedProgramTest`, with the tables of types as arrays.
4. **Done on 2026-12-22 ([section 14](#part-4-the-questions-and-the-binder)).** `QuestionTest`, `BinderTest` and `CodeTest`.
5. **Done on 2026-12-23 ([section 14](#part-5-the-language)).** `LanguageTest`, with the expected results of its 24 places that ask Julia.
6. **Built on 2026-12-24 ([section 14](#part-6-the-folder-comparison-the-design)). `comparison/`** for the reader, the language, the names and the compiler: the places of parts 1 to 5 that asked Julia, and the comparisons of
   these four, with only the commands of `giulia`. If a comparison needs a command that `giulia` does not have, the part stops for a decision of the owner.
7. **Measure 4** for 1,000 random faults in the compiler, with the tests in Julia beside the tests in Giulia. If it holds, the 12 files in Julia go away,
   with each helper that only they use. This large run is a job of the evening or of GitHub, as the order of the sessions says.
   **The first half is done on 2026-12-23 ([section 14](#part-7-first-half-the-measure-and-the-test-sets-that-go)), commit 1 of the second half on 2026-12-24, and commits 2 and 3 on 2026-12-25 ([section 14](#part-7-second-half-the-test-sets-that-ask-stock-julia)).**

**The order changed on 2026-12-23, and the owner agreed.** The measure of part 7 comes before part 6, and after it each Julia test set that has a version in Giulia
goes away. The reason: each day brought large changes of these Julia files, and each change had to go into the Giulia files too. Part 6 and the rest of part 7
stay as they are ([section 14](#part-7-first-half-the-measure-and-the-test-sets-that-go)).

### The other sessions

The files in Giulia are new, and the files in Julia stay until part 7, so the parts 1 to 6 change no file that another branch changes, except
`test/TestFiles.jl` for the new Julia file. When another branch changes a test in Julia after its part, the change also goes into the file in Giulia.
The report of part 7 names each open branch that changes one of the 12 files.

### Risks

- **The tests see the compiler without a store.** A fault only in the form with the store shows only in the tests of the server of step 5.
- **A test that fails says less than `@test a == b`,** which prints both values. `giulia explain` must give enough. If it does not, part 1 says what
  it lacks.
- **The helpers in Giulia can have the name of a function of the compiler.** The checker refuses the program, and the helper gets another name.
- **The time of a run from an empty store** grows with each part. Part 1 measures it, and measure 3 of section 6 has its limit.

## 14. What step 4 gave

### Part 1: the frame and the tests of the reader

Part 1 ran on 2026-12-22. The design of section 13 holds.

- **The program of the tests** is the 43 files of the compiler in the order of `src/CompilerInJulia.jl`, then `test/Reading.gl` with 22 helpers, and
  `test/ReaderTest.gl` with 92 tests. The server takes it in the branch `tests` of an empty store without an error.
- **The tests of the reader:** `ReaderTest.jl` has 402 checks when each case of a loop counts as one. 401 of them are in the 92 tests. The one that
  stays out checks the print of a `ReadException` by `showerror`, which is a part of `src/` and goes away with it in step 5.
- **The time:** `TestProgramTest.jl` needs 14.9 s for the start of the server, the edit with the whole program and `giulia test tests`.
- **A test can fail:** with a wrong part of a message in one case, 91 tests passed, the changed one failed, and the file printed the answer of
  `giulia explain`. This answer names the call that gave `false`, with its arguments. When a test checks a list of cases with one call, such as
  `are_refused`, it does not name the case. So a test that checks a list must keep its cases short enough to read in this answer.
- **A copy:** `make_example_text` in `Reading.gl` has the text of `EXAMPLE` from `test/Example.jl`. The copy stays until `Example.jl` goes in step 5, because the tests of the server also use it.

### Part 2: the printer, the names and the requests

Part 2 ran on 2026-12-22. The design of section 13 holds. Each choice below is a proposal of the assistant.

| File in Julia | Tests in Giulia | What goes to another part |
|---|---|---|
| `PrinterTest.jl` | `PrinterTest.gl`: 22 tests, and one test for each of the 35 places | the print of the files of the compiler and of `LanguageProgram.gl`, the 60 random programs with random layouts, and the check that Julia reads the same program: part 6 |
| `NamesTest.jl` | `NamesTest.gl`: 3 tests | the comparison of the names that no function can have, and of the order of the operators, with Julia: part 6 |
| `RequestTest.jl` | `RequestTest.gl`: 11 tests | the check that LLVM compiles the code of 25 requests: step 5 |
| `SelfCompileTest.jl` | none | the machine code of the compiler against Julia, which runs the source: part 6. The faults of the machine code as errors in Julia test `src/`, so they go with `src/` in step 5. |
| `MutationTest.jl` | none | 4,000 random changes of the example, whose types only Julia knows: part 6 |

- **A program can not read a file.** The print of the files of the compiler needs their texts, so it goes to part 6, with the check that Julia
  reads the printed program. The check of the comment words `cN` only finds a fault in the random layouts, so it goes with them. The four texts
  of `PrinterTest.jl` get the other checks of the print in Giulia: the reader accepts the printed text, gives the same trees and notes, and the
  printer then gives the same bytes.
- **One test for each place.** The check of each piece in each place reads 17,850 texts, and a test has 1 s of processor time. So each of the 35
  places has its own test. In place of "more than 1,000 texts" for all places, each test checks that the reader accepts at least as many texts of
  its place as on 2026-12-22: 3,445 in all. One place accepts none.
- **The lines that are too long** come from the tokenizer of the compiler, in place of the tokenizer of JuliaSyntax. A comment is no part of a
  line, and a break sign with one space after it is a place for a new line.
- **The trees of two readings** are equal when their descriptions are equal. `describe_tree` in `Printing.gl` writes a tree as `describe_node` in
  `JuliaReader.jl` does. A float is its bits, so the digits of a number do not count, and a closure with one `return` is its value.
- **A fixed list of the fixed names.** The test in Julia found each constant `NAME_…` of the compiler, and a program can not search its
  constants. So `NamesTest.gl` names each of the 146 constants with its text, and a new constant needs a new line in this list.
- **The names that no function can have.** A copy of the list of Julia in a test only repeats the constant. The test checks that the 238 words
  are in the order of their bytes, each one time, and hold `eval` and `include`. Part 6 compares the list with Julia.
- **LLVM goes to step 5.** The program of the tests is the compiler without a store, and it has no LLVM. An instance of step 5 compiles each
  request with LLVM.
- **The checks for step 5 stay in Julia after part 7:** the print of a `ReadException`, the faults of the machine code as errors in Julia, and
  the check of LLVM. When part 7 removes the 12 files, these checks stay in their files. Step 5 moves the check of LLVM into the tests of the
  instance, and removes the other two with `src/`.
- **The expected values** came from a script that asked the compiler and stock Julia one time: the texts of the names, the ranks of 53
  operators in Julia, the types of 25 requests, and the count of texts in each place. For each request, Julia gave the types of the compiler.
- **A copy:** `LanguageText.gl` has the texts `CLOSURE_PROGRAM`, `PIECES` and `PLACES` of `LanguageText.jl`, until this file goes in step 5.
- **The check of the edit:** a test with an error can not run, and the answer of `giulia test` only names it in `blocked`. So
  `TestProgramTest.jl` now checks that the field `errors` of the answer of the edit is empty, and prints this answer when it is not.
- **The time:** `TestProgramTest.jl` needs 24.1 s for the 163 tests.
- **A test can fail:** with a wrong text of a name, a wrong answer of a request and a count of 75 for a place with 74, these three tests failed
  and 160 passed. A test that checks a list compares the text of the first wrong case with `""`, so `giulia explain` showed the wrong case:
  `"wherex is where"`, `"point gives arguments: point; value: Point; results: -"` and `PlaceCheck(74, "")`.

### Part 3: the checker

Part 3 ran on 2026-12-22. The design of section 13 holds. Each choice below is a proposal of the assistant.

| File in Julia | Tests in Giulia | What goes to another part |
|---|---|---|
| `CheckerTest.jl` | `CheckerTest.gl`: 102 tests | five comparisons of the result types with Julia: part 6. The chain of 10,000 calls: step 5. |
| `CheckedProgramTest.jl` | `CheckedProgramTest.gl`: 2 tests | the random edits with kept checks and keys, the checks again after an edit, and `find_obstacles`: they test `src/`, so they go with `src/` in step 5 |

- **The helpers:** `Checking.gl` checks each definition and each slot without a definition that the program needs, as `check_program` of
  `src/Questions.jl` does, with the answers of the compiler. Its helpers compare the result with expected errors, types, messages and called
  slots. An expected table of Julia becomes an array of a struct, such as `SlotError(slot, line, message)`, in the same order as in the Julia
  file. The comparison of errors and of types does not count the order, and the comparison of the messages of one slot does.
- **A trial first:** four tests with the helpers passed before the conversion. A Sonnet agent then converted the two files, and I checked its
  work: each message of the Julia file is in the Giulia file, the new names are free in the program, and a run with two wrong expected values
  failed in these two tests only.
- **The comparisons with Julia:** five test sets compare the result types with stock Julia. The Giulia tests keep the explicit expected table of
  each one, and part 6 asks Julia again.
- **The order of the checks:** the 200 random programs, each checked in 3 orders, are 8 tests with 25 programs each, because a test has 1 s of
  processor time. A small generator in the tests takes the place of `MersenneTwister`, as section 4 says for a random test that compares Giulia
  with itself. So the programs are others than in Julia. In place of "more than 1,000 functions without a result type" for all, each test needs
  more than 125.
- **The long chain of calls** in Giulia has 1,000 functions, because 10,000 take more than 1 s. This is weaker: a fault that only a deep chain
  shows can pass. So the chain of 10,000 stays in `CheckerTest.jl` after part 7, beside the other checks for step 5, and step 5 moves it to a test
  of the server, whose edit has no limit of 1 s.
- **A check of `src/` that tests the compiler:** "a new method changes only the calls where it wins" reads `program.computed` of the compiler
  directly. "Two functions that begin to call each other have no type" edits one program with `set_definition!` and `update_program!` in place
  of `make_checked_program` with a program before.
- **The time:** `TestProgramTest.jl` needs 28.7 s for the 267 tests.

### Part 4: the questions and the binder

Part 4 ran on 2026-12-22. The design of section 13 holds. Each choice below is a proposal of the assistant.

| File in Julia | Tests in Giulia | What goes to another part |
|---|---|---|
| `QuestionTest.jl` | `QuestionTest.gl`: 40 tests from 14 of its 18 test sets | four test sets go to step 5: "the table of section 3 of the plan" starts a server, "an edit of a body of the compiler …" needs the whole compiler as a program, "a kept answer is the one of a new computation" changes the machine code of the compiler with LLVM, and "the questions start again when they use too much memory" reads the memory regions of `src/` |
| `BinderTest.jl` | `BinderTest.gl`: 6 tests from "between two keys there is another one" | the other 20 test sets edit with `edit_program` of `src/Edit.jl`: step 5, where they test the edit commands of the server |
| `CodeTest.jl` | none | each test set runs machine code in a store. The four that compare its results with Julia go to part 6, and the other three go to step 5. |

- **The order of the work:** the table above came from a survey of each test set first. A Sonnet agent then converted the two files, and I checked its
  work. Each text of the 14 test sets is in the Giulia file, except the names of the test sets and the docstrings. The new names are free in the
  program. A run with two wrong expected values failed in these two tests only, and `giulia explain` showed the wrong calls.
- **One program for each test.** A test set in Julia makes its edits one after another on one program. Each test in Giulia starts from the first
  program and makes only the edits that its check needs. So two checks start from another program than in Julia: the two edits of `broken` in "a
  fact of a method is yes, no or unknown …" start from the first text of `add`, and "the first texts again" in "a declaration of what a method
  changes …" removes only the declarations that its test made. The expected values are the values of Julia, and the tests pass with them.
- **An edit without `src/`:** "an edit that lets a function write …" uses one program of the compiler, `set_definition!` for each definition,
  `update_program!` and `check_definition` of `Checking.gl`, in place of `use_program!` and `make_check` of `src/`.
- **The order of texts:** the six lists are three tests with `NumberSource`, which takes the place of `MersenneTwister`. In place of the
  comparison with `sort` of Julia, each test checks that no text comes before the text ahead of it, and that the result has each input text one
  time. A sorted list with the same texts is the one list that `sort` gives, so this check is equal to the check in Julia, and part 6 does not
  need it.
- **The random keys:** the 200 rounds are four tests of 50 rounds. The keys with a count must each come after the one before. Julia only needs
  them in order, so this check is stronger.
- **The groups of methods** have 600 methods, as in Julia. The agent first used 300, and a run with 600 showed that each test stays in its 1 s.
- **The answer from a circle:** `isa FunctionAnswer` has no form in Giulia. The test reads the answer with `read_function_answer`, and an answer
  that can not be read stops the test with an error.
- **The checks for step 5 stay in Julia after part 7.** `QuestionTest.jl`, `BinderTest.jl` and `CodeTest.jl` then keep only the test sets of the
  table above that go to step 5. Part 6 moves the four comparisons of `CodeTest.jl` into `comparison/`.
- **The time:** `TestProgramTest.jl` needs 29.2 s for the 313 tests.
- **The merge of `main` before part 5:** `main` changed `ReaderTest.jl` and `NamesTest.jl` after parts 1 and 2. `ReaderTest.gl` got the three new
  closures that the reader takes and a test for the 12 closures with a list after an operator, which it refuses, so it has 93 tests.
  `NamesTest.gl` names the new constant `NAME_STACK_OVERFLOW_ERROR`, so its list has 147 constants. Part 5 starts from the `LanguageTest.jl` of
  this merge, with its 287 new lines.

### The second merge of `main`, before part 5

On 2026-12-23, `main` had 575 new commits, with closures, tuples, type parameters, own methods of the operations, calls with keywords that select their method when the
program runs, restrictions and more facts about a method. The 12 Julia files of step 4 got 3,869 new lines in one day. 26 of the 314 tests in Giulia failed, all because
`main` changed what the compiler accepts or says. Two Sonnet agents brought the Giulia files up to date, and I checked the texts of each change and samples of the tests.

| File | Tests before | Tests now |
|---|---|---|
| `ReaderTest.gl` | 93 | 149 |
| `PrinterTest.gl` | 57 | 72 |
| `NamesTest.gl` | 3, with 147 constants | 3, with 165 constants |
| `RequestTest.gl` | 11, with 25 requests | 15, with 38 requests |
| `CheckerTest.gl` | 102 | 199 |
| `CheckedProgramTest.gl` | 2 | 5 |
| `QuestionTest.gl` | 40 | 78 |
| `BinderTest.gl` | 6 | 6 |

- **The list of the files:** `test/groups` needs each new file of the compiler. `TestProgramTest.jl` now compares the list with the one of `src/CompilerInJulia.jl`.
- **The kept program:** "a kept program asks about a struct that an edit took away" compares with `compare_answers` of `src/` in Julia. In Giulia, a helper compares each answer of
  the kept program with the one of a new program.
- **What stays in Julia:** the new test sets of `BinderTest.jl`, which edit with `src/Edit.jl`, and the new checks that run machine code, start a server or use the random programs. They
  go to steps 5 and 6, as the ones before them.
- **Four new test files of the compiler** came to `main`: `TupleTest.jl` (1,223 lines), `ClosureTest.jl` (1,157), `WaitingCallsTest.jl` (617) and `ScopedValueTest.jl` (545). They are not
  among the 12 files of section 13, so no part of step 4 moves them yet.

### Part 5: the language

Part 5 ran on 2026-12-23, after a second merge of `main`. The owner decided the split into three programs of tests. Each other choice below is a proposal
of the assistant.

| Program | Files | Tests | What it takes from `LanguageTest.jl` |
|---|---|---|---|
| `language-tests` | `LanguageTest.gl`, `NumberTest.gl` | 113 and 66 | "the language", "numbers", "floats", "a call of C takes and gives floats", "characters", "symbols", "the values of a function are the same after each throw" |
| `full-stack-tests` | `FullStackTest.gl` | 20 | the two test sets about a full stack that the program survives |
| `tests` | `CodeTextTest.gl` | 6 | "the code of a function says that C gets or gives a float", and the part of "the checks" that counts them in the text for LLVM |

- **The expected results** come from a script that ran each call of these test sets in stock Julia with `run_in_julia` of `LanguageRun.jl`: 3,975 calls of
  248 functions. A count of the calls in `LanguageTest.gl` and `NumberTest.gl` gives the same number. A result of more than 1,000 bytes has its length and its hash.
  No result of Giulia differed from the one of Julia.
- **A function as a value:** the closures of step 3 of plan B are on `main`, so one helper runs each function: `find_wrong_case(fail_index, [...])`. A trial without them
  had a runner for each function and needed 8,725 lines. The three files now have 1,608 lines. The 3,300 calls for numbers and floats are rows, one text for all
  values of the last byte of the argument.
- **What a test can not see:** the reason of a run that ends, the print of an exception that no `catch` takes, the output of the program, the limits of a run,
  and the settings of the memory. The test sets about them go to step 5: the prints and the messages of the faults, "a function that writes to the standard output", "the limits
  of a run", "a search on request", "C functions", the weak references, and each set about a run at level 2 that ends. Five of them also compare the code at the levels 0 and
  1. This comparison uses the program of its set, so it goes with it.
- **What goes to part 6:** the two test sets about a program without its restrictions and without its `declares`, because they ask stock Julia. The calls of "the language" ran with two settings in Julia, with copies of small functions and without. The tests in Giulia run with
  the first one. The search at each check of "the checks" is a setting too.
- **The time of the run.** The first edit of `tests` in an empty store needed 26.4 and 27.6 s before this part, and 11.8 and 14.2 s without the settings of the memory of the tests: a search
  after each 100 values, a check of the memory, and a move of each value. The tests of the compiler in Julia never had these checks. So `tests` and `full-stack-tests`
  search after each 1,000,000 values, and `language-tests` after each 100, as before. `full-stack-tests` needs this too, because a search reads the whole stack: with a
  search after each 100 values, three of its tests reach their limit of 1 s. The test in Julia has the same setting.
- **An edit for each file.** `TestProgramTest.jl` gives the files of the compiler in one edit, and then each other file as a group of its own. An edit runs the tests that it
  reaches, so each command is short: the longest one, with the compiler, needs 6.4 s of the 30 s of a command. An error also names its file. So a file of the tests uses only the
  files before it in the list, and `make_lines` and `make_line_cases` went to other files for this.
- **The three programs run at the same time,** each in a server with a store of its own. `TestProgramTest.jl` needs 28 to 30 s for the 732 tests with 4 cores on a machine with a load of 20 to 25, and
  9.5 % of the budget of all test files. One file can use 13 %.
- **The proof of the tests:** four wrong expected values in the three files of the language, and two in `CodeTextTest.gl`, failed in exactly their tests. `giulia explain` showed the
  wrong case, for example `the argument <4> gives <throws BoundsError>, not <throws DivideError>`.

### Part 7, first half: the measure and the test sets that go

This part ran on 2026-12-23, before part 6. Each choice below is a proposal of the assistant.

- **Two more merges of `main`** brought texts with values, `popfirst!`, the end of an index, the kinds of Julia, and operations with two kinds of numbers. Two Sonnet agents brought the
  Giulia files up to date. A script looked for each text of the changed Julia lines in the Giulia files, and I read the ones that it did not find. After the
  merges, `tests` has 561 tests, `language-tests` 211 and `full-stack-tests` 21. No result of Giulia differed from the one of Julia.
- **A random fault reaches the tests in Giulia as an edit.** `run-faults.jl` takes `TestProgramTest` as a file. A server without the fault holds two branches, the
  compiler with its tests and the program of the server. An edit of the first one runs the tests that the fault reaches, in 0.6 to 3 s. If they all pass, the fault
  goes into the second branch, `giulia write-seed` gives a server with the fault, and this server runs `language-tests` and `full-stack-tests`, in 10 to 17 s.
- **A limit for the memory of each process of these servers.** With one fault, four tests at the same time asked for memory without an end. A test has 4 GB and 1 s, so together they filled a job
  of 4 GB, and the system stopped the command. Now the command ends each process of a server that uses more than 1 GB, and the fault counts as found. The first limit was
  600 MB. It ended a process without a fault: such a process holds up to 642 MB, and it shares a part of it with other processes until they end.
- **What was tried and is not there:** the program `tests` in the server with the fault. It needed 32 to 40 s for a fault, and it found none of 7 faults that the two other
  ways missed.
- **The measure has two halves.** First, the tests in Giulia get 1,000 random faults. Then the Julia test sets that go away get the faults that the tests in Giulia missed, and the
  Julia files that stay get the faults that these sets found. So the measure answers one question: which fault does only a test set find that goes away?
- **The result: no fault.** The 1,000 seeds gave 963 different faults. The tests in Giulia found 627. The sets that go away found 6 of the 336 others, and a file that stays found each of
  these 6.

| Area of the compiler | Faults | Found in Giulia | Missed | Of these, found by a set that goes away | Julia files that stay |
|---|---|---|---|---|---|
| the reader | 227 | 183 | 44 | 0 | `NamesTest`, `PrinterTest`, `ReaderComparisonTest` |
| the type parameters | 19 | 18 | 1 | 0 | `BinderTest` |
| the printer | 66 | 41 | 25 | 0 | `SaveTest`, `PrinterTest`, `QueryTest` |
| the things and the edits | 93 | 39 | 54 | 0 | `StoreTest`, `WholeTextTest`, `BinderTest` |
| the merge and the load | 35 | 0 | 35 | 0 | `LoadTest`, `MergeTest` |
| the queries and the requests | 23 | 6 | 17 | 0 | `RequestTest`, `QueryTest`, `InstanceTest` |
| the checker | 180 | 134 | 46 | 0 | `CheckerTest`, `MutationTest`, `CheckedProgramTest`, `LanguageTest` |
| the closures | 21 | 17 | 4 | 0 | `ClosureTest` |
| the scoped values | 8 | 5 | 3 | 0 | `ScopedValueTest` |
| the tuples | 24 | 9 | 15 | 2 | `TupleTest` |
| the questions and the facts | 147 | 92 | 55 | 2 | `CheckedProgramTest`, `KeptAnswerTest`, `QuestionTest`, `MergeTest` |
| the machine code | 120 | 83 | 37 | 2 | `CodeTest`, `TestRunTest`, `LanguageTest` |
| all | 963 | 627 | 336 | 6 | |

| Fault | What it changes | Found by a file that stays |
|---|---|---|
| 66 | `clear_marks!` of `NoStore.gl` keeps a mark. The server has its own function. | `QuestionTest` |
| 294 | `compute_caller` reads each argument from the wrong place. Only the Julia package calls it. | `CodeTest` |
| 488, 811 | `write_open_part_address!` does not see a part of an open type before the part that it reads | `TupleTest` |
| 734 | `write_request_code` also writes the number of the statement that runs, and a request has no place for it | `RequestTest`, with the request `throw(total)` |
| 949 | `update_program!` does not ask for the layouts, which the Julia package reads | `CheckerTest` |

- **What the measure does not say:** which of the 330 other faults a Julia file finds that stays. Many of them are in areas whose tests in Julia no part of step 4 moves, such as the merge, the
  load and the queries, and some change nothing that a test can see. The numbers of the table tell where the tests in Giulia are thin when these Julia files go in part 7.
- **The set of the requests lost five programs at first.** The deleted sets also compiled five requests with LLVM, and `REQUEST_CODES` did not have them. The set that stays has them now, and one
  of them finds the fault 734.

**What stays in the Julia files**, because a program of Giulia can not have it:

| File | What stays |
|---|---|
| `ReaderTest.jl` | the print of a `ReadException` |
| `PrinterTest.jl` | the print of the files of the compiler and of the programs of the language, of each piece at each place, and of random programs, all with the parser of Julia; and that the texts of `LanguageText.gl` are those of `LanguageText.jl` |
| `NamesTest.jl` | the names that no function can have, and the order of the operators, both from Julia, and the numbers of the compiler against those of `runtime/Runtime.h` |
| `RequestTest.jl` | LLVM compiles each request, and the types of each request are those of Julia |
| `CheckerTest.jl` | the types of eight programs are those of Julia, the calls that Julia finds ambiguous, and a chain of 10,000 calls |
| `CheckedProgramTest.jl` | random edits, what an edit reaches, and what stops a function that can not run |
| `QuestionTest.jl` | the table of section 3 of the first plan, the same machine code with each restriction, the new start of the questions, and each place of the machine code that takes memory |
| `BinderTest.jl` | all test sets but the one of the keys, because they edit with `src/Edit.jl` |
| `LanguageTest.jl` | each comparison with stock Julia, each run that ends, and the settings of the memory |
| `SelfCompileTest.jl`, `MutationTest.jl`, `CodeTest.jl` | all |

- **A full stack that ends the run:** the Julia test set about a full stack also ran three functions that end their run. A test in Giulia can not see the end of its own process, so this
  part stays in Julia. It reads its program from `FullStackProgram.gl`, so there is one copy.
- **The check of the cut:** a script looked for each of the 3,369 texts of the deleted lines in the tests that stay. 74 were not there with the same bytes, and I found each of them
  in another form, such as a message that a function builds from parts.

**The merge after the measure.** The branch then took `main` a9835696 and the branch `print-values-merge` 6827aca3, which holds five other pieces of work. They brought 1,700 new lines of Julia
tests for the parts that the Giulia files have now: tuples with names, open fields, the memory of C, and the facts "makes nothing", "keeps nothing" and "a fresh result". Three Sonnet agents wrote
most of them in Giulia, and a script looked for each text of the new Julia lines in the Giulia files. `tests` has 644 tests now, `language-tests` 217 and `full-stack-tests` 24. `MadeValueTest.gl` and
`KeptObjectTest.gl` are new files. No result of Giulia differed from the one of Julia.

**The cost for the budget of the tests.** Each number is from the second run on the base 6827aca3, with 2 processes.

| Test files | Before | After |
|---|---|---|
| the ten Julia files: `ReaderTest`, `PrinterTest`, `NamesTest`, `RequestTest`, `CheckerTest`, `CheckedProgramTest`, `QuestionTest`, `BinderTest`, `LanguageTest`, `FaultsTest` | 20.3 % | 18.5 % |
| `TestProgramTest`, which `main` does not have | 0 | 11.7 % |

So the land adds 9.9 points to the budget. Most of `TestProgramTest` is one step that no test asks for: the machine code of the compiler. The program `tests` needs 51 s of processor time. The check of the
compiler takes 8 s of it. An edit that ran 112 tests again without new code of the compiler took 1.6 s, so all 644 tests need less than 10 s. About 33 s are left for the machine code of the compiler, or
about 6 points. The build of the server for the tests makes machine code of the same functions. The tests in Giulia do not use it yet.

A second measure on 2026-12-24, with 742 tests, gave the parts of `TestProgramTest` as shares of the budget: the edit of the compiler with its check 2.2 %, all tests again without new code 1.6 %, the start of
the server 0.4 %, and about 8 % for the machine code of 3,778 functions. `RequestTest.gl` alone needs 1,719 of them. Two ways to make it cheaper were tried and not taken:

- **The memory settings of an agent for the program `tests`** in place of the strict ones: 10.5 % in place of 12.4 %. With 24 random faults in the compiler (seeds 4200 to 4223), both settings found the same 15
  faults and missed the same 9. This says nothing about a fault in the search for free memory, because each random fault is in `compiler/` and this search is in `runtime/`.
- **A store that starts from the seed in git.** The start needs 10.6 %, and the tests then find no code in it: the seed has code for each x86-64 processor, and a test gets code for this one.

**The land:** the owner agreed on 2026-12-23 that this branch lands and goes to GitHub after the tests are back to at most 110 % of the budget. On 2026-12-24 the owner approved the land again, with a limit of 135 % for the branches that wait for their land at that time. Before the land it takes the newest `main`, and the tests run again. It landed on 2026-12-24 as bb4b1725.

**The merges before the land (2026-12-23).** This branch lands directly after `exact-types`, because the branches before it still change the shortened Julia files. So only this branch writes their new
checks in Giulia, one time. Each merge has its own commit:

| Merge | New checks in Giulia |
|---|---|
| `short-forms` 9aa7cf3b, which holds `main` 6bd8dff7 | operations with values of open types, operators as values, comparisons with one value, tasks and waits, the boxes of written numbers |
| `function-restrictions` 85db3838 | the line of a function with its set, a call that selects its method, default values that break a word |
| `print-parts` 510e8466 | none: its new checks compare the output of a program with stock Julia, so they stay in `PrintTest.jl` |
| `struct-conditions` 73cb804b | the form, the slot and the print of a `maintains`, the errors of a condition, what a condition can read, the steps of a method that can break a condition |
| `exact-types` 4083209c, in two merges | methods of a type in braces, the own check of a method with type parameters, two methods with the same calls, unions and types in braces, the errors of a type with type parameters, calls that wait, a call that closes a circle and that the run can not select, names for types, the pieces of text with `@async[x]` and `rand` |
| `buffer-and-native` 6c294813 | none: it changes no part of the compiler that `exact-types` does not have |
| `buffer-and-native` d838276b, with `exact-types` cfcf3a96 and `open-write-box` | the reader refuses a union with a type parameter as a limit, and a condition keeps nothing of the check before a call that never comes back |

- **The copies of the texts had a gap.** The merge before had missed the pieces of text of a tuple with names: `LanguageText.gl` had 1,037 of the 1,372 pieces, and 38 of the 39 places. Now it has all,
  and a test set of `PrinterTest.jl` compares the two files. The comparison with the parser of Julia had all pieces the whole time, so no check was lost.
- **`TestProgramTest` runs only on GitHub.** The owner decided it on 2026-12-23. The budget of a run here does not count it.
- **`TestProgramTest` is two files now.** With the second merge it needed more than 13 % of the budget, which is the most for one file. `TestProgramTest` keeps the tests of the compiler. It needed
  10.4 % after this merge, and 11.1 % with the 32 new tests of `struct-conditions`. `LanguageProgramTest` has the tests of the language and of the full stack and needs 2.9 %.
- **The budget with this branch, measured on 2026-12-24:** all local files need 122.5 % of the budget in the second of two complete runs, and 133.5 % in the first one after a build of the server. A
  complete run without `LanguageProgramTest`, `BuildTest` and `ProfileTest` needs 108.6 %. Two such runs in a row had 108.4 and 108.6 %.
- **Room in the budget. The owner decided it on 2026-12-24.** `LanguageProgramTest` (2.8 % of the budget), `BuildTest` (5.1 %) and `ProfileTest` (5.8 %) run only on GitHub. `BuildTest` and `ProfileTest`
  each test one command, and the testing guide names the files whose change needs a run by the name of the test. `SelfCompileTest` (5.4 %) stays here, because most branches change the compiler.
- **Rejected: the setting `copy limit=0` for the server of these tests.** It saves only 1.2 points, and the tests then run other code than an agent gets.
- **Where the time of `TestProgramTest` goes, measured on 2026-12-24** for 742 tests, in shares of the budget: the edit of the compiler with its check 2.2 %, all tests again without new code
  1.6 %, and the start of the server 0.4 %. The rest, about 8 %, is mostly the machine code of 3,778 functions, and `RequestTest.gl` alone needs 1,719 of them.
- **The tests of the reader, the printer and the names have a file of their own, `ReaderProgramTest`, since 2026-12-24.** `TestProgramTest` needed 12.4 %, and more with the branches after it. Now it needs 9.9
  to 10.5 % for 460 tests, and `ReaderProgramTest` 5.1 to 5.2 % for 282 tests. All files together need about 3 points more, because both files check the compiler and make code for a part of the same
  functions. The two halves of another split, with the checker beside the reader, needed 10.5 and 7.8 %. Two helpers moved from `NamesTest.gl` and `RequestTest.gl` to `Reading.gl`, so no file with tests
  uses another one. `ReaderProgramTest` runs only on GitHub too, as the tests in it did before.
- **Rejected: a store that starts from the seed in git.** The start of the clone needs 10.6 %, and the tests then find no code in it: the seed has code for each x86-64 processor, and a test gets code for
  this one.
- **A proposal that waits for the owner: the memory settings of an agent for these tests.** `TestProgramTest` with all tests then needs 10.5 % in place of 12.4 %, but its runs have no check of the memory.
  It is the commit 53b98ddb on the branch `test-program-cost`.

#### What a branch does that changes one of these Julia files

1. Keep the list of your changes: `git diff $(git merge-base origin/main HEAD) HEAD -- test/CheckerTest.jl`, and the same for each other file of the table above.
2. Merge `main`. In a conflict of one of these files, take the version of `main`. Then look at the rest of the file: a test set that `main` does not have goes away too, unless it belongs to the table above.
3. Write each new or changed check of the list into the file `test/<Name>Test.gl`, with the same input and the same expected answer. The testing guide says how, in "The tests in Giulia". A check stays in Julia
   when it asks stock Julia, compiles with LLVM, runs machine code, or uses a server or a store.
4. Give each new file of `compiler/` its line in `test/groups`, in the order of `src/CompilerInJulia.jl`.
5. Give each new function `run_…` or `fail_…` of `LanguageProgram.gl` a test in `LanguageTest.gl`, with the result of stock Julia. Since commit 2 of the second half, the kind `language` of `comparison/` asks stock
   Julia for it, and `LanguageTest.jl` does not.
6. Give each new piece of text of `LanguageText.jl` also to `LanguageText.gl`. `PrinterTest` fails without it.
7. Run `julia --project test/runtests.jl TestProgramTest ReaderProgramTest LanguageProgramTest` and the Julia files that you changed.

### Part 6: the folder `comparison/`, the design

A probe ran on 2026-12-24 with only the commands of `giulia` and stock Julia, without `src/`. Each choice below is a proposal of the assistant inside of section 4.

**How a comparison asks the compiler.** An answer of `evaluate` has at most 10,000 bytes of a value or of an output, so it can not give the trees of many texts. An executable has no such limit. So
`comparison/` makes a store with `giulia start`, which begins with the seed of the repository. It makes a branch from the branch `server`, which holds the compiler, puts a small driver in Giulia into it, and
builds the driver as an executable. The driver reads a file with many questions and prints the answers. Stock Julia writes the questions and compares the answers.

| Comparison | Commands of `giulia` | What the driver does | State |
|---|---|---|---|
| the reader and the printer | `start`, `branch`, `set`, `build` | reads each text, and prints its trees, its notes, its printed text or its errors | **built on 2026-12-24** |
| the names | the same | prints the names that no function can have, and the rank of each operator | **built on 2026-12-24** |
| the types | the same | makes a program of a text, and prints the errors of each definition and the type of each result | **built on 2026-12-24** |
| the compiler | the same | prints the text for LLVM of each function and the layout of each type | **built on 2026-12-24** |
| the language, its library and the code | `start`, `branch`, `set`, `build`, `evaluate` | answers questions about the facts of the methods; the random program itself is the program of a second branch, with a start function | **built on 2026-12-24** |

**The measures of the reader,** on 2 cores with a peak of 0.8 GB:

| Step | Time |
|---|---|
| compile the program `giulia` | 3.2 s |
| the first start from the seed | 26 s |
| the branch and the edit with the driver | 0.4 s |
| the first build, with 575 functions | 2.6 s |
| a build without an edit | 0.05 s |
| 500 random texts with 357,495 bytes in the executable | 25 ms |
| the same texts in stock Julia, after its first run | 184 ms |

So a round of 11,000 texts needs about 1 s in Giulia and 4 s in stock Julia, and the fixed costs come one time for each run.

- **The driver has names of its own.** The first driver of the probe had a function `append_tree!`, as the compiler has. The edit then changed the compiler, and the build gave an error. So the program that starts
  the comparison reads the answer of `set`, and stops when the edit changed something that was there.
- **No file moves in this part.** The files of `test/` load the package of `src/`, so `comparison/` takes only the definitions that need nothing of it, by their names (`Definition.jl`). The rest of
  part 7 moves them. So this part gives no conflict to a branch that changes `test/`, and there is one copy of each helper.
- **The comparisons of today stay in `test/`** until the rest of part 7. A comparison in `comparison/` must find each fault that the old one finds, on the same random seeds, before the old one goes away.
- **`add_condition_checks` of `src/`** gives a program in stock Julia the checks of its conditions. The comparison of the language and the one of the compiler need it. Its file `src/ConditionChecks.jl` uses nothing else of
  the package, so `comparison/` includes it from there, and there is one copy. Step 5 moves it.
- **The reader and the names, checked on 2026-12-24.** For the seeds 1000 to 1002, the new comparison gives exactly the counts of the old one: 1026, 1067 and 1073 texts that both accept, and no difference. With a fault
  in the rank of the shifts in a copy of the compiler, the comparison of the names fails. The chosen texts of `ReaderComparisonTest.jl` and the 1,500 slots pass too. The names, the reader and 3 rounds need 52 s with 2 cores and 0.9 GB.
- **The definitions of `test/` call the compiler as the module `Compiler`.** `comparison/Compiler.jl` is a module with this name, whose answers come from the executable. So the old and the new comparison have one copy of each rule.
- **What stays of `NamesTest.jl`:** the check of the numbers of `runtime/Runtime.h` against those of the compiler asks nothing of stock Julia. It needs another place in the rest of part 7.
- **The language, measured on 2026-12-24** with 10 random programs and 60 calls on 2 cores. Both ways gave a value for the same calls. Times for one program:

  | Step | `build` | `evaluate` |
  |---|---|---|
  | `set` of the program | 193 ms | 193 ms |
  | make it ready | 428 ms for the build | 39 ms for the start of the instance |
  | 6 calls | 6.5 ms, one process for each call | 332 ms, with the code of each request |

  So each way runs about 100 programs in a minute.
- **A random program runs in one of two ways, as the draw of the old comparison says:** in an executable, whose code calls the methods for a value of an open type itself, or in an instance, whose run process selects the
  method. The old comparison has the same two ways. The argument and the result of a call go through files, because an answer of `evaluate` has at most 10,000 bytes.
- **The process of the compiler stays open** and answers one question after another, because the comparison of the language has about 200 questions for each program.
- **The settings of the memory:** the server, its instances, the process of the compiler and each executable search for free memory after each 100 values, as the run processes of the tests do. This makes a run 18 % longer.
- **The tests of the language in Giulia** run in stock Julia too: 216 of 217 pass. `test_language_fail_deep_calls` is left out, because stock Julia has another rule for a full stack.
- **The compiler in stock Julia** gives the same 22.5 MB of text for LLVM as its machine code, for the 3,624 definitions of its source.
- **The new comparisons against the old ones, on the same seeds,** each with 2 cores:

  | Kind | Seeds | Counts, equal in both |
  |---|---|---|
  | the language | 1000 to 1002 | 360 calls, 12,567 checked facts, 392 selections, 0 different |
  | the printer | 1000 and 1001 | 767 texts, 0 different |
  | the library | 1000 and 1001 | 135,000 calls, 7,650 exceptions, 1,191 results `NaN` with other bits, 0 different |
  | the types, against `MutationTest.jl` | 2 | 186 accepted programs of 4,000, 0 different |

- **Faults in a copy of the compiler, one round each.** Each kind found its fault, except the first one of the types:

  | Kind | The fault | What the comparison says |
  |---|---|---|
  | the language | the `-` of floats adds them; a selection compares only the methods before it; the fact of a `push!` without its element | 2 results, an error of a round, and 5 facts are different |
  | the printer | a comparison in a comparison has no parentheses | 58 texts are different |
  | the library | `cld` of two numbers without a rest gives one more | 120 calls are different |
  | the types | the sum of a `Bool` and a number is a `Bool` | not found: none of the 196 accepted programs has such a sum, and the old test has the same programs |
  | the types | the shift of a `UInt8` is an `Int` | a chosen program has another type |
  | the code | a product with the constant 100 is a sum | 1 of 20 random programs is different |
  | the compiler | only the executable has another function `choose_instruction` | 18 of 20 random programs, and 1 chosen one, have another text for LLVM |

- **A fault of `main` that the comparison found on 2026-12-24,** with the seed 1005 of `library`: `evaluate` answers `a fault in the server: … the machine code has no function`. Three things
  together make it. A program has a value of the type `P1{S1}`. An edit then takes `S1` away and keeps `P1`. A request then reads a field of a value of an open type, as in `value.x1`. For such a request
  `list_struct_slots!` (`server/Instance.gl`) lists each struct type that the store ever had. It asks only `has_layout`, and `P1{S1}` still has a layout, with an error. But the description of the type asks `has_type`, and its
  code is empty. The old type stays in the store, so each later request with such a field fails too. The rounds of the kinds `library` and `language` met this fault one time in 60 to 100 programs. So the
  correction is a commit of this branch: `list_struct_slots!` asks `has_type` too. A test in `FieldNameServerTest.jl` repeats the fault with a program of 9 lines.
- **After the merge with the tuples of each length of `main` on 2026-12-24,** the comparison has the new checks of the old one: the depth of the calls, the bytes that a method makes, and the exact type of a thrown tuple.
  Three questions to the compiler are new for them. All kinds pass: 338 checks in 7 min with 2 cores and 2.9 GB, of which 1.5 min are the new checks of the language.
  On the seeds 1000 and 1001, the reader, the printer, the library and the language give the counts of the old comparison again: 2,076 and 807 accepted texts, 170,000 calls of the library and 270 calls of programs, 0 different.
  Only `checked` and `results` of the language are larger, by 12 and 4. These are the second calls in stock Julia that give the text of `showerror` for an executable.
- **All kinds** with their few rounds need 5 to 7 min with 2 cores and 3 GB. A job of the night runs them for 40 minutes; this job is a proposal of the assistant.
- **For the rest of part 7:** the definitions that `comparison/` takes from `CheckerTest.jl`, `CodeTest.jl`, `LanguageTest.jl` and `NamesTest.jl` move into `comparison/` when these files go away.

### Part 7, second half: the test sets that ask stock Julia

Each test set that asks stock Julia, and that `comparison/` replaces, goes away. The test sets that use a store, a server or `src/` stay for step 5. The work has three commits, because other branches change
some of the files:

1. **Done on 2026-12-24:** the files that no waiting branch changes: `MutationTest.jl`, `PrinterTest.jl`, `NamesTest.jl`, `SelfCompileTest.jl` and `CodeTest.jl`.
2. **Done on 2026-12-25:** `CheckerTest.jl` and `LanguageTest.jl`, after the waiting branches that change them came to `main`; and the types of the requests of `RequestTest.jl`, which have a version in `comparison/` now.
3. **Done on 2026-12-25:** the kinds `reader`, `printer`, `language` and `library` of `run-comparisons.jl`, which `comparison/` has too. The command of the land names these kinds, so it runs `comparison/` for them now.

`BinderTest.jl`, `ReaderTest.jl`, `CheckedProgramTest.jl` and `QuestionTest.jl` ask stock Julia nothing now, so they stay as they are until step 5.

**What the first commit took away, and where each check is now:**

| File | What went away | Where the check is now | What stays |
|---|---|---|---|
| `MutationTest.jl` | the whole file | the kind `types` | nothing |
| `PrinterTest.jl` | the print of the compiler, of the language and of random programs | the kind `printer`, and `PrinterTest.gl` | the texts of `LanguageText.gl` are those of `LanguageText.jl` |
| `NamesTest.jl` | the names and the order of the operators | the kind `names` | the numbers of `runtime/Runtime.h` |
| `SelfCompileTest.jl` | the machine code of the compiler compiles the compiler as Julia does | the kind `compiler` | the summaries after an edit, the layers of the questions, and a fault of the machine code as an error in Julia |
| `CodeTest.jl` | the results of the example, of large structs, of structs without data and of random programs | the kind `code`, and two tests of `LanguageTest.gl` | the marks of the functions that ran, the code in the store, and a block without an address |

- **A deleted test set can hold a check that asks Julia nothing.** Each one was read for this. Two such checks stay in Julia: which functions a call marks (`CodeTest.jl`), and that no question reads one of a
  later layer (`SelfCompileTest.jl`).
- **The check of the layers is stronger now.** The machine code of the whole compiler reached 47 pairs of a question and its read, and the summaries of the compiler reach all of them and 6 more. A program with the
  whole language reaches 78, of which 27 are new, and needs 0.1 s. So the test asks about this program too.
- **Two new tests of the language** have what no test in Giulia had: a call with a struct of 96 words, and structs without data as fields. Stock Julia runs them too, in the kind `language`.
- **`compile_text`,** the function that compiles a whole program, stands in `CompilerExecutable.jl` now. The measures and three probes read it there.
- **The moved checks find a fault.** `names` and `code` have definitions of their own now, so each one got a planted fault again in a copy of the compiler. With the shifts in the order of the products, `names`
  fails. With a sum in place of a product with the constant 29, `code` fails on the program with large structs and 30 choices. Its random round did not find this fault. For `printer`, `types` and `compiler`, the
  table of [part 6](#part-6-the-folder-comparison-the-design) has their planted faults.
- **The count:** the five files had 312 checks at the land of part 6, and they have 49 now. With a seed of its own, a night makes many times the random programs of the deleted sets.
- **What changed for a land with commit 1:** the deleted test sets ran at each land, and `comparison/` runs in the night and when an agent that changes the language, its library or the machine code starts it
  ([the optional check](#the-optional-check)). So a fault that only `names`, `types`, `code` or `compiler` sees can be on `main` for some hours. Before a land, the short comparisons `reader`, `printer` and
  `language` still ask stock Julia when the land names them, and `CheckerTest`, `LanguageTest` and `ReaderComparisonTest` ask it each time. Commit 3 gives the land a way to name a kind of `comparison/`.

**What the second commit took away, and where each check is now:**

| File | What went away | Where the check is now | What stays |
|---|---|---|---|
| `CheckerTest.jl` | the types of nine programs, and the 20 calls that Julia finds ambiguous | the kind `types`, and five new tests of `CheckerTest.gl` | the chain of 10,000 calls, until step 5 |
| `RequestTest.jl` | the types of 41 requests | the kind `types`, which has a new question to the compiler, and `RequestTest.gl` | LLVM compiles each request |
| `LanguageTest.jl` | the 494 calls of the language program, numbers, floats, characters, symbols, the texts of 10,000 random values, three programs that stock Julia runs without their rules, the kept objects, and the depths of the calls | the kind `language`, `LanguageTest.gl` and `NumberTest.gl` | the ends of runs, the limits, the settings of the memory and of the compiler, direct code, the memory of C, and the safety level 2 |

- **Which set stays (a proposal of the assistant):** a set stays until step 5 when it is about the end of a run, a setting, the memory of C or a random kind that `comparison/` does not have, such as `numbers`.
- **Each call of a deleted set was looked up in the tests in Giulia.** Of the 494 calls, 18 had no test there, and of the 41 requests one. They have one now. Stock Julia gave the expected results.
- **`LanguageTest.jl` still runs the 494 calls,** without copies of small functions and with direct code, and compares only how they end with the program that an agent gets.
- **A call that always throws gives no value,** so the start function that `comparison/` writes calls it as a statement. No random program had such a function.
- **An edit with an error made each later edit of the comparison wrong,** because the comparison kept the number of the program before it. It keeps the new number now.
- **The moved checks find a fault** that I put into a copy of the project. With the type of another variable for each variable that a request gives back, `types` fails. With `convert` in place of `trunc` in the
  exception of a number that does not fit, `language` names 9 of the 494 calls, in an executable and in an instance. Two faults in the C text of an `InexactError` were not found: one changes no text
  of these calls, and no call of the program prints the other one. `ShowErrorTest.jl` compares this text with stock Julia.
- **The count:** `CheckerTest.jl` has 7 lines and was 331, `RequestTest.jl` 74 and was 123, and `LanguageTest.jl` 3,241 and was 3,602. The kind `types` needs 8 s and the kind `language` 3 min 6 s for one round
  with 2 cores. Of this, the 494 calls in both ways need 92 s.

**What the third commit changed (proposals of the assistant):**

- **The kinds `reader`, `printer`, `language` and `library` are only in `comparison/`.** Their functions in `test/` stay, because `comparison/`, the kind `memory` and three test files use them.
- **A land names both sorts of kinds in one list,** such as `--compare proof,language`, because no name is in both. The workflow of the tests looks for the name in `comparison/compare.jl`. Such a kind has a
  job of its own.
- **`--processes 3`:** the comparison is one process, and a machine of GitHub has four cores. So the option starts three processes, each one with a server and seeds of its own. Only the first one runs the chosen
  programs, because the others get the option `--rounds-only`. A land gives each process 300 s, and a night 2,400 s. The time counts from the start of the kind, with the chosen programs, and at least one round runs.
- **A night has a job for each kind of `comparison/`,** in place of one job of 40 minutes for all eight. The night of 2026-12-24 made 835 rounds of `reader`, 859 of `printer`, 181 of `language` and 352 of
  `library` with `run-comparisons.jl`, in 45 minutes with four processes. The first night after the land shows the new counts, and `--processes` and `--time` can change then.
- **Each process has a clone of its own:** a folder with its own program `giulia` and links to the files of the repository. Two processes that wrote the file `giulia` of one clone failed. A file that one of them
  replaces by its name is no solution: a server starts its program again for an instance, for a run of tests and for a profile, and then the file is gone. The first entry of this commit on GitHub, 3231, was
  red for this reason, in `language` only, because `reader`, `names` and `types` start no instance.
- **A fault of the comparison came out:** `names` ended with an error when it ran after `reader`, because `reader` adds names that have no rank.
- **The first counts on GitHub,** in 300 s with three processes: 47 rounds of `reader`, 124 of `types`, and 5 of `language` in one process. The start of a process needs 160 s there, because the three start at the
  same time.
- **What changes for a land:** it can name `names`, `types`, `code` and `compiler` too. So a fault that only `comparison/` sees comes to `main` only when no land named its kind. The night then finds it.

## 15. The design of step 5

Written on 2026-12-25, before the work. All choices are proposals of the assistant, and the owner approved the design on the same day, with its rule for a new test. The code starts after the fourth shared entry of the waiting branches is on `main`.

### The problem: the tests in Julia grow faster than a port can move them

Section 13 counted 22 files with 8,188 lines for the server. Today the folder `test/` has 80,620 lines in Julia:

| Kind | Files | Lines |
|---|---|---|
| test files | 107 | 54,062 |
| random comparisons, with the helpers that only they use | 39 | 14,313 |
| helpers | 43 | 7,940 |
| tools: the runner, the faults, the measures, and others | 16 | 3,552 |
| the programs for the tasks of agents | 10 | 753 |

| End of the day | 12-17 | 12-19 | 12-22 | 12-23 | 12-24 | 12-25 |
|---|---|---|---|---|---|---|
| lines of Julia in `test/` | 7,640 | 14,486 | 32,240 | 61,865 | 71,969 | 80,620 |
| lines of Giulia in `test/` | 558 | 1,170 | 2,806 | 6,212 | 27,052 | 27,211 |

So this step has ten times the lines of the first count, and each day adds about 10,000 more. The lands of 2026-12-25 brought 8,651 lines of tests in Julia and 159 in Giulia. A test in Julia is easier to
write today: `find_differences(text, calls)` runs any program and asks stock Julia for the results. The tests in Giulia have nothing like it.

**The second server costs work too.** Since 2026-12-18, 577 commits changed the compiler or a server. 194 of them changed `src/`, and 102 of these the part of `src/` that is the server in Julia.

This gives the order of the work: first an easy form for a new test in Giulia, then the end of the server in Julia, and then the rest.

### What the tests test

The 107 files have 424 test sets with 28,025 lines. The other lines are texts of programs and functions of one file. The kinds, by what each set calls:

| Kind | Sets | Lines | Where it goes |
|---|---|---|---|
| A. The answer of a command must be the one of the server in Julia | 40 | 7,322 | `server-tests`, with the answer as a text |
| B. Only the server in Julia, or another part of `src/` | 38 | 5,585 | `server-tests`, or away when it tests only `src/` |
| C. The server in Giulia, by commands | 43 | 6,272 | `server-tests` |
| D. A program that runs, mostly against stock Julia | 222 | 7,121 | `program-tests` and `comparison/` |
| E. Others: the library in stock Julia, the tools, the documents | 81 | 1,725 | with their part |

`NewServerTest.jl` counts as one set, and it has 78 sets inside it.

### Two forms of a test of the server

A probe ran on 2026-12-25 without Julia ([server-tests.sh](../../probe/server-tests.sh), [ServerTests.gl](../../probe/ServerTests.gl)): a clone of `main`, a branch with the program of the server, and a file with
two tests. One core of a busy machine gave these times:

| | A call of the function that answers a request | A server of its own |
|---|---|---|
| until the store is ready | 17 ms | 46 ms |
| an edit without a test | 3 ms | not measured |
| an edit with a test, with LLVM and the run of the test | 19 ms | 23 ms |
| `show` | 1 ms | 2 ms |

- **The direct form is the usual one.** Each command goes through `answer_request(store, holder, arguments, input)` of [Command.gl](../../server/Command.gl), which gives an `Answer`. A test makes a store in an empty folder,
  calls this function, and compares the text of the answer. The program of the tests holds the server, so an edit of the server changes what the test calls, and `giulia explain` names the changed function.
- **A server of its own** is for what the direct form does not have: the loop of the server, the holders, the socket, the instances, the programs that run, and the end of a process. Section 4 names this form.
- **This server is a copy of the process of the test** (a proposal of the assistant of 2026-12-29). The copy calls `open_server` and then `advance` in a loop, as `runtime/Server.c` does it, and the requests come over the socket from the
  program `giulia`. So it always has the code of the branch, also after an edit, and the marks of the functions that it runs belong to the test. The other way was a seed of the branch, as in the probe: `giulia write-seed`
  needs 1.3 to 2.2 s, and the seed is old after each edit. What the copy does not have is the start itself: `runtime/Server.c`, the seed, and the first start of a clone.
- **The first run in a new store compiles the whole server** for the tests: 49 s on one core, one time. After an edit, only the changed functions compile. A second branch with the same functions uses the same code.
- **Both forms call C,** so each such test declares `outside_effect`, and the limit of 1 s for a test holds for the test itself.

### Where a test lives

| Branch | List of its files | What it holds |
|---|---|---|
| `tests`, `language-tests`, `full-stack-tests` | as today | as today |
| `server-tests` | `test/server-groups` | the files of `server/groups`, the helpers, and the tests of kinds A, B and C |
| `program-tests` | `test/program-groups` | the same files and helpers, and the tests of kind D |

Kinds C and D have many tests, and each edit of a branch runs its tests with an outside effect. So they stand in two branches.

**An easy form for a program.** A test gives the text of a program with tests of its own, and names what must not pass:

```julia
function test_closure_in_struct()
    declares(outside_effect)
    return find_wrong_test(CLOSURE_IN_STRUCT, [Ending("test_empty()", "BoundsError")]) == ""
end
```

`find_wrong_test` puts the program into a store with the direct form and reads the results in the answer of the edit. This answer already has the outcome, the type of the exception and the reason of each test
that does not pass. A new kind `tests` of `comparison/` reads the same texts out of the files of `test/`, and stock Julia runs their tests. So an agent writes the text one time, and stock Julia still checks
each expected result.

### The rule for a new test

**After part 1, a new test is a test in Giulia.** A Julia file of `test/` gets a correction, but no new test set. A check that asks stock Julia goes into `comparison/`. A branch that is open on that day can land with its tests
in Julia, and the part that moves the file takes them along. `CLAUDE.md` and the testing guide get this rule. The report of each part gives the lines of Julia in `test/`. If the number still grows after part 2, the land
refuses a branch that adds a test set in Julia.

### The parts

The number of parts is fixed. Each part ends with its tests green, the documents up to date, and at least one commit. No Julia test set goes away before measure 4 of its part (below).

- [ ] **Part 1: the frame.** The two branches, the helpers of both forms, `find_wrong_test`, the kind `tests` of `comparison/`, and one Julia file that runs the two branches until part 6. The first tests are those of
  `QueryTest.jl` and `SaveTest.jl`. Then the rule holds.
  - *In work since 2026-12-29*, on the word of the owner of that day: "Continue with the bootstrap, no switch to the store yet, but we can remove the Julia dependency". The first tests come from `ScopedValueServerTest.jl`, because
    open branches change `QueryTest.jl` and `SaveTest.jl`. These two follow when the entry of the team is on `main`.
  - The helpers of the direct form are in [Serving.gl](../../test/Serving.gl), and the list is [server-groups](../../test/server-groups).
  - **The first measure, with three tests on two cores of a busy machine, one run each:** the first edit with the tests compiles 5,783 functions in 24.8 s. An edit of a function that no test reaches runs no test and needs 52 to 67 ms,
    because an edit now runs only the tests that it reaches. An edit of `get_outcome_name`, which the three tests reach, compiles 5 functions and needs 0.48 s. So the first risk below holds only for an edit of code that many tests reach.
  - **With ten tests, on the same two cores:** all tests again need 0.56 s. A fault in `get_outcome_name`, which all ten reach, needs 0.51 s with ten runs, and the same meaning with other code needs 0.43 s. One edit back to a program
    from before needed 2.5 s without a run, and the three next ones 45 to 51 ms. Its cause is open.
  - `giulia explain` shows the last calls of a test that does not pass with their values, so a test needs no print of its own to show the wrong answer.
  - **The easy form works:** `find_wrong_test` is in [ProgramRun.gl](../../test/ProgramRun.gl), and the kind `tests` of `comparison/` ([TestsComparison.jl](../../comparison/TestsComparison.jl)) reads the same texts and runs their
    tests in stock Julia. It finds a planted wrong ending.
  - **[ServerProgramTest.jl](../../test/ServerProgramTest.jl) runs the two branches, and it is over the limit of a test file.** Instructions of the server, one run each: the check of the whole server alone 110 G, with the 14 tests of
    `server-tests` and their machine code 531 G, with both branches 1,044 G. Two branches that start empty share no code, because equal functions have other numbers. So both start with a branch that has the server: 550 G. The whole
    file is at 131 % of the limit of 429 G. Without copies of functions (`copy limit=0`), one branch needs 469 G, but one test counts the compiled functions and fails.
  - A test runs about 2,000 of the 5,783 functions that its edit compiles. [A test makes only the machine code that it calls](a-test-makes-only-the-machine-code-that-it-calls.md) would save this, and the owner stopped that plan on 2026-12-26.
    So the owner gave this file a limit of 650 G on 2026-12-29.
  - **The same edits in both forms,** on two cores of a busy machine, one run each: a `+ 1` that becomes `+ 2` in a random function of the compiler or the server, from the edit to the results, with the store open. In Giulia, 12 edits need
    0.04 to 1.06 s, and the median is 0.11 s. 7 of them reach no test, and the 5 others need 0.36 to 1.06 s. In Julia, with the same subjects without the test set that this branch does not have yet, an edit of the server needs 12.5 and 13.9 s, and an edit of the compiler 112 s,
    because Julia compiles the package again.
  - **The form with a whole server works** since 2026-12-29: `start_test_server` in [Serving.gl](../../test/Serving.gl). For it, `make_state` gives its second half to `open_server`. The first four tests are one of the requests
    themselves ([WholeServerTest.gl](../../test/WholeServerTest.gl)), and `run`, an instance and `build` with scoped values. So all of `ScopedValueServerTest.jl` and `FunctionTypeServerTest.jl` have tests in Giulia now.
  - **Its cost, on two cores of a busy machine:** the store 25 ms, the server 10 ms more, `show` 3 ms, `set` 24 to 60 ms, the start of an instance 0.08 to 0.12 s, an `evaluate` 18 to 36 ms. An edit that one such test reaches needs 0.39 to
    0.52 s, and one that all four reach 1.3 s. From this, an edit that 60 such tests reach needs about 2 s on 8 cores, which is calculated and not measured.
  - **Instructions:** `ServerProgramTest` needs 562 G with the four tests, and it needed about 561 G without them. The check and the machine code of the server are nearly all of it.
  - **Planted faults:** a wrong list of the changed functions of `run`, a wrong size of a page of an executable, and an empty answer of a holder each fail the test of their command, and no other one. Without the renewal of the
    program of a holder, all tests pass, because the holder then opens the program later: only the time changes. A fault in a request gives the agent its reason, and the server goes on.
  - **The worst case:** after an edit with which the server takes no request, each test waits for its limit of 30 s. With four tests and two cores this is 60 s. A shorter limit could end a good test on a machine with a high load.
  - **A risk that stays:** these tests run an edit of the server with the rights of the person, as soon as the edit is there. A wrong edit of the code that ends a process or deletes a file does its damage without a separate start of the tests.
  - A test that stopped left its folder of 225 KB in `/tmp`. Now each folder has a lock, and the next test deletes the folders whose lock is free.
  - **The subjects of `ListCallServerTest.jl` and of a half of `MacroServerTest.jl` have tests in Giulia too** ([ListCallServerTest.gl](../../test/ListCallServerTest.gl), [MacroServerTest.gl](../../test/MacroServerTest.gl)). The branch
    `server-tests` has 36 tests. Not there yet from the file of the macros: the sets that spoil a table of the store, and the sets with a repository of git.
  - **Each request of the direct form opens the store again,** as a real request does. With one open store for all requests, a test did not see what a request forgot to write.
  - **The new tests found a fault of `main`:** the delete or the edit of a macro call left the things that the call defines, when the program came from the store and no holder kept it (`GIULIA_HOLDERS=0`). `remove_links!` now loads
    these things first. `MacroServerTest.jl` has the same check, because open branches run it.
  - **An edit that reaches all 36 tests,** on two cores of a busy machine, nine runs with a new number in the code each time: 2.0 to 3.6 s from the edit to the results, and 3.9 to 7.0 s of processor time. So one test needs 0.11 to 0.19 s of a core, about 3 times the
    40 ms of the probe, because it has more requests and each edit in it compiles. The profile of one such edit: 47 % is in LLVM, 27 % in the kernel, 6 % in SQLite, 5 % in the load of libraries. Each test process loads LLVM
    again, which is 19 ms. If the run process loaded it once before its copies, this would save about 14 %. This is an idea, and not a part of this plan.
  - **What this means for the limit of 5 s,** calculated and not measured: with 400 tests, an edit that reaches all of them needs 45 to 75 s of processor time, thus 6 to 10 s on 8 cores. This holds only for the code that each request uses, such as
    `remove_links!`. An edit of a function that one command uses reaches the tests of this command. So part 2 measures the edits of random functions with all its tests, before a Julia test set goes away.
  - **Seven more Julia files have tests in Giulia** since 2026-12-29, and the branch `server-tests` has 139 tests: the edits by text (`WholeTextTest`, 23 tests), the run process (`TestRunTest`, 10), the reports of a wrong test
    (`ExplanationTest` with the cases of `OpenValueProgram.jl`, 45), the end of a request (`RequestEndTest`, 4), a git branch that follows a branch (`GitBranchTest`, 16), the keeper (`KeeperTest`, 2), and many agents at the same time
    (`ManyAgentsTest`, 3). They stay in Julia too until measure 4 of the part.
  - **What did not move from these files.** To the branch `tests` or part 5: four checks of the compiler in `WholeTextTest.jl`, and the random comparisons of `WholeTextTest.jl`, `GitBranchTest.jl` and `ManyAgentsTest.jl`. Not at all: the checks
    that only the server in Julia needs, such as one compile of a code for many agents. The server in Giulia can compile a code two times at the same moment and stores one block, and a test checks this. From `TestRunTest.jl`, the build of the runtime
    with two C compilers and a run process that somebody stops stay for part 6.
  - **No test stops the parent of a process.** The `git` with faults of `GitBranchUse.jl` ends its parent, which once ended the service manager of a user. In Giulia, a test writes the lock files itself, and it ends only a copy that it made.
  - **`test/give-tests.sh <store> <branch>` gives the changed files of a program of tests to a store** and shows the tests that do not pass. The first call needs 34 s on two cores, a second branch 1.7 s, and one changed test file 0.3 to 0.5 s.
  - **A trap: two files that define one name.** The last text of a definition counts, so a test file with `const FILE_LIMIT` changed the constant of the server, without an error. `give-tests.sh` and `ServerProgramTest.jl` refuse this now.
  - **A second trap:** a test process hides its folder in `/proc`, and its copies do too. So a count of the open files of the server was always 0, and its checks were empty. The server of a test opens its folder now, and a count of 0 is an error.
  - **32 planted faults in the functions that the last seven files cover:** 24 failed a test at once. For four more, a test got one check more. The other four fail no test: two need a race of two processes, one changes only the time, and one belongs to
    the names in `ShowTest.jl`, which moves later. A fault that lets a request wait costs up to 30 s for each test that meets it.
  - **Six more files have tests in Giulia,** and `server-tests` has 338 tests: what the store keeps (`StoreTest`, 6 tests), the machine code of a function (`CodeTest`, 5), the form of a store (`StoreFormTest`, 17), the merge
    (`MergeTest`, 112), `save` (`SaveTest`, 13) and `load` (`LoadTest`, 46). They use only the commands of `giulia` and the files of the store.
  - **A start of a server on a store that is there works in the direct form:** `start_on_store` in `StoreFormTest.gl` calls `run_preparation` of the server. `check_ready_tables` compares the computed tables with a slow reading of the
    programs, which is a query of SQL.
  - **What did not move from the six files.** To part 5: the random merges, the random requests, the random programs of `load`, and in `StoreTest.jl` a program that comes from any other one. To the script of part 6: the check that
    `list_row_constants` names each constant, because it reads the text of the source, as the check of double definitions does. Not at all: a merge with an empty base (no command makes it), and the check of a damaged block, which the
    server in Giulia does not have.
  - **Where these tests check less.** `LoadTest.gl` compares the files of two stores, and not each part of each thing. Two new functions at one place of a merge can come in both orders, and the test takes both.
  - **63 more planted faults:** 57 failed a test. The six others: one needs a merge whose result has no part of one side, and belongs to `CollectTest.jl`. One needs the call of a macro that a merge deletes (`remove_emptied_calls!`), and no test of
    `server-tests` finds it. One needs a history where a file `origins` names a commit beside the branch (`order_commits`). One changes only the number of the pieces of a line. For two of `save` and `load`, no input with a wrong answer was found.
  - **A gap that a planted fault showed:** a copy of a test process had no limit. A fault that lets such a copy compute without an end stopped the edit for as long as the server ran. Now each test ends after a wait of 30 s, and each copy after
    5 s of processor time. With such a limit, the system gives `clock` of C in steps, so a test may not need that it is above 0.
  - **The cost of the 338 tests,** on one core of a busy machine: 83 s of processor time together, 0.24 s for each one. `MergeTest` needs 19 s, `ExplanationTest` 14 s and `LoadTest` 10 s.
  - **An edit of a random function,** 30 functions of the compiler and the server with a new local value, on the same core: the median is 3.6 s of processor time and 16 tests, the mean 11 s, and the largest one 40 s and 327 tests.
    So on 8 cores the largest edit needs about 5 s, which is calculated and not measured. This is the limit of the risk below. The tests that still come from Julia make it larger, so part 2 must measure it again and lower the cost of a test.
  - **`ServerProgramTest` with both branches needs 861 G instructions** and 104 s on two cores, with a limit that was changed only for this measure. So it is over its limit of 650 G. The server with one test alone needs 535 G and 51 s, in two
    runs with a difference below 1 %. So the 340 tests need about 326 G, thus 1 G for each one.
  - **A split of this file does not help.** Each new file pays the 535 G again. Two files need about 700 G each, which is still over the limit, and three files about 645 G each and 1,930 G together. So a higher limit is the better way.
    The proposal of the assistant is 1,200 G, which has room for about 340 more tests and needs about 160 s on two cores (calculated). The owner agreed to it on 2026-12-29. In part 6, the script runs the tests in a store that has the
    server already, and the limit goes away with the runner.
  - **The rule for a new test is in `CLAUDE.md` and in the testing guide.** Two exceptions are proposals of the assistant: a test of the start from a seed and a test of the runtime in C stay in Julia until part 6.
  - **Which files wait for other branches,** as the coordinator said on 2026-12-29. `ShowTest` and `ServerTest` wait for the branch `wrong-answers`, and `QueryTest` and `SmallMergeTest` for `compare-forms`. `MergeTest`, `LoadTest`, `SaveTest` and
    `StoreFormTest` waited for none, and the later branch `store-identifier` brings its new tests in Giulia.
  - **More files have tests in Giulia** on the branch `server-tests-rest`, and `server-tests` has 432 tests: a program that runs (`ProgramRunTest`, 26 tests), what an edit of the language compiles (`LanguageServerTest`, 8), `collect`
    (`CollectTest`, 16) also with instances (`InstanceCollectTest`, 15), the files of the machine as inputs of a test (`TestInputTest`, 6), the files that a test makes (`TestFolderTest`, 11), and what a program prints and writes
    (`OutputServerTest`, 11, from `PrintTest.jl`, `WriteTest.jl` and `ShowErrorTest.jl`). The one set of `RandomTest.jl` with a server is in `ExplanationTest.gl`.
  - **The programs of the tests of files call the system themselves** with `call_system`, because a store of a test has no library. The numbers of the files are equal to those of the test in Julia, so the check is the same.
  - **What did not move from these files.** To part 3, the comparisons of a program with stock Julia: the struct layouts of `ProgramRunTest.jl`, and the other sets of `PrintTest.jl`, `WriteTest.jl`, `ShowErrorTest.jl` and `RandomTest.jl`. To part 5: the
    random edits of `ProgramRunTest.jl` and `LanguageServerTest.jl`, the comparison of `CollectTest.jl` with a store that keeps all, and `ProofTest.jl`. Not at all: "a new server waits for a program of the old one", because the server in Giulia never uses
    a place of a code file again, and `tempdir` against stock Julia for each variable, which is a check of the library.
  - **56 more planted faults:** 31 failed a test at once, and 10 others fail a new check: two functions with one slot in a program that runs, structs in the state of a run, the tables after a `collect`, and the code of an executable and of an
    instance. The other 15 fail no test. Ten are about values of open types that an instance holds, and belong to `InstanceCommandTest.jl`. One is about the candidate of a branch with the setting `tests`, and belongs to `BranchRuleTest.jl`. Two need a race
    of two processes. For the last two, no input with a wrong answer was found.
  - **Thirty more files have tests in Giulia,** and `server-tests` has 961 tests. The subjects:
    - what a request answers: `QueryTest` (33 tests), `EditAnswerTest` (25), `ValueAnswerTest` (13), `KeptResultTest` (28), `CommandInputTest` (3), `FaultPlaceTest` (6), `NearRowTest` (1), `ProfileTest` (13), and an error of the
      server or of a process in `CodeFaultTest` (7) and `ProcessFaultTest` (7);
    - the checks of a program: `DeclarationServerTest` (10), `FactsServerTest` (35), `SafetyTest` (3), `LevelServerTest` (53), `TypeQuestionServerTest` (10), `ComputedConstantServerTest` (12), `OwnComparisonTest` (19);
    - the branches and the store: `BranchRuleTest` (21), `SmallMergeTest` (65), `SavedOriginsTest` (16), `CollectBesideRunTest` (8), `OtherCompilerTest` (3);
    - the processes: `HolderTest` (28), `WaitingCallsTest` (7), `InstanceCommandTest` (32), `InstanceValueTest` (15);
    - what a program does: `BuildFileTest` (18), `ExecutableValueTest` (21), `ShownNameTest` (7), `OpenValueServerTest` (5).
  - **What did not move from these files.** To part 3, the comparisons with stock Julia: the most sets of `ShowTest.jl`, `SignTest.jl`, `TupleTypeTest.jl`, `OpenArrayTest.jl`, `OutsideTest.jl`, `GeneralCodeTest.jl` and `ArrayLibraryTest.jl`, `EndTest.jl`,
    the "more rows than places" of `NearRowTest.jl`, set 1 of `ProfileTest.jl`, and the picture of `WindowTest.jl`, where a stored hash can take the place of stock Julia. Part 3 has also the sets with a server that need the library, because a store of
    a test has none: seven programs of `ExecutableSlotsTest.jl` and the index with an array, `ProcessTest.jl` and `LibraryFunctionTest.jl`. To part 5: the random programs and the 300 random texts
    of `QueryTest.jl`, the random programs of `ServerTest.jl`, and the comparison that finds a wrong count of the searches for old objects in a holder. To part 6: the two sets that end a holder before each call of the system (`KillAtCall.c`), set 1 of
    `CollectBesideRunTest.jl`, the C program of `NearRowTest.jl`, and the checks of a built file with `objdump`: the version of the C library, and the bytes of the small run process.
  - **Faults of a process without a fault of the disk.** `BranchRuleTest.jl` ends a process that writes. The test in Giulia puts a trigger of SQL into the store, which gives an error at the same place. A holder keeps answers in its memory, so such a test starts the
    process of the server again after the change (`start_process_again`).
  - **A cleaner end of a test:** a test that expects an error of the server starts it with the memory file of `start_test_server_with_log`, so the log of the tests stays empty, and the client of `Serving.gl` takes a connection that the server closed as the
    end of the answer.
  - **The planted faults of these files.** Of 40 faults of the outputs and the calls, 21 of the small merge, 23 of the saved origins, 18 of `query`, 38 of `profile`, 36 of the branch rules, 25 of the facts, 15 of the levels, 43 of the holder and 51 of the
    instances, the tests find all but these: three of `profile`, three of the branch rules, ten of the holder, and five of the instances (a row of an ended instance that stays, three that change only the time or need a race with `collect`, and one that another
    check catches). Each one that a test missed at first and can find has a new check now.
  - **A part of the server that does nothing:** `show_answer_print` puts the names into the print of an instance, but the run process prints the names of now already. So `AnswerPrint.names` and its counts can go away. This is a proposal for a later change of the
    server, not for this branch.
  - **The first half of this part is on `main`** since 2026-12-29 (2c1b6192e, the branch `server-tests-frame`): the frame, 338 tests, the rule for a new test and the limit of 1,200 G. The whole run of GitHub needed 23 minutes. In it,
    `ServerProgramTest` needed 164 s and `TestProgramTest` 112 s.
  - **The rest starts from the prepared store.** The start of a new store with the server needs 535 G instructions, and each test about 1 G. The branch `cheaper-test-files` (on `main` since 2026-12-29, a5210cfc5) makes one store with the
    branch `server` before the test files, and each program of tests starts from a copy of it. The 1,170 tests of `server-tests` still are too many for one file, so seven test files run them (`SERVER_TEST_PARTS` in `test/TestPrograms.jl`).
    A file with tests can use the helpers of a file before it. So a part gives the files of the parts before it without their tests. Rejected: a move of these about 70 helpers into files of their own, because it changes 40 files for the same result.
    Only 21 helpers moved, because a file before their own file used them. They are in `ProcessUse.gl`, `StoreUse.gl`, `GitUse.gl` and `Serving.gl`.

    | Test file | The first and the last file of the part | Share of the limit |
    |---|---|---:|
    | `ServerProgramTest` | `WholeServerTest` to `KeptResultTest` | 56 % |
    | `ServerEditProgramTest` | `EditAnswerTest` to `ComputedConstantServerTest` | 48 % |
    | `ServerGitProgramTest` | `OwnComparisonTest` to `BranchRuleTest` | 68 % |
    | `ServerSaveProgramTest` | `SaveTest` to `FaultPlaceTest` | 64 % |
    | `ServerStoreProgramTest` | `NearRowTest` to `HolderTest` | 84 % |
    | `ServerInstanceProgramTest` | `InstanceCommandTest` to `OwnOperationTest` | 63 % |
    | `ServerExecutableProgramTest` | `OperationErrorTest` to `WaitingCallsTest` | 48 % |

    The six new files run only on GitHub and by their names. The owner decided it on 2026-12-30, as the assistant proposed.
    Five parts were not enough: two of them needed 129 and 135 % of the limit. A part that fails needs more than its share, because the runner asks `explain` for each test that does not pass.
  - **One part has the server of an agent.** The runner gives each server three settings that check its memory (`Setup.jl`), and with them no search is late. So `test_late_search_of_request` passed in a store that a person started, and it
    failed in the runner. A test can not change the settings, because its own server is a copy of its process. The server of the part `ServerStoreProgramTest` has none of them (`MEASURED_PART`), as the Julia tests with
    `searches_seldom`. So the 12 files of this part run without the check of the memory. The Julia tests of these files have the check, and they must not go away before a run in
    Giulia has it for them too.
  - **The next step for this part:** only `HolderTest.gl` needs a late search. A part of its own, without the settings, gives the check of the memory back to the 11 other files. It is an eighth part, which costs one more copy
    of the store and the edits of all helpers, so it comes after this land.
  - **The first try of the land was red** (2026-12-30, run 52653850626 of GitHub, part 3 of 4), and `main` did not change. Four test files had one test each that did not pass. No check was wrong. Two causes:
    - *A test has 1 s of processor time, and GitHub needs up to four times as long.* A run of all seven parts on the computer of the owner with a limit of 0.3 s in place of 1 s found the tests that come near it. These tests are now
      two or more: the forms of an own comparison in `OwnComparisonTest.gl` (a table of forms is in two halves, so each test about it is two tests), the values without a function of the language in `ExecutableValueTest.gl`, and the 200,000 calls of `TestFolderTest.gl`, which are four
      requests. Each check stays. `test_profile_that_ends_in_last_run` counts the time of the clock, so its run is five times shorter. The limit stays.
    - *All files with the prepared store are in one of the four jobs of GitHub.* This job had 4,047 s of work and the smallest one 1,862 s, and four servers ran beside each other in it. `choose_files` now gives this job
      half as many of the other files, and `put_apart` puts three other files behind each of them. The computed work of the four jobs is 2,138, 1,997, 1,584 and 2,358 s.
    - *One more test failed when four files ran at the same time.* `test_input_of_executable` reads the input with `:peekinput`, which gives -4 when a signal comes during the look. The library looks again, but the program of this test
      took it for the end of the input. 3 of 8,000 signals gave this fault with the old program, and none of 8,000 with the new one. `OutsideTest.jl` had the same program.
    - *The profile of a very short function gave fewer samples than the test wanted.* Each run is a new process, so 2,477 runs used the 10 s of the profile with 794 samples. The test with 1,000 samples now has a function that needs 6 ms, and
      a second test asks that a function shorter than the step of the samples has samples too.
    - *The runner hid the causes:* `explain` got no answer in 30 s, and the test file ended with this error. Now the outcome of each test that does not pass comes first (`explain_test`).
  - **The second try was red too** (2026-12-30, run 52667549552, part 3 of 4): 36 of the 38 files of this part passed in 11 minutes, and `main` did not change. Two tests did not pass:
    - *`test_forms_after_changed_equality` reached the 1 s.* The run with 0.3 s had named it and three others, and the assistant left them as they were. A limit says only yes or no, and it changes with the load of the computer. So a changed copy
      of the server now wrote the processor time of each test. The 883 of the 1,191 tests that need more than 0.02 s need 42 s together. 8 of them needed more than 0.2 s and none more than 0.25 s, when the computer had little other work. The tests above 0.2 s are in two or three parts
      now, and no test needs more than 0.19 s: the forms and the errors of an own comparison, the values of an executable, an index that is no number, and the agent that does not read. The write of the large log of `KeeperTest.gl` is in another process.
      The same test needs up to 1.5 times as long when the computer has much other work. So the slowest tests of `FaultPlaceTest.gl` are in two parts too, and the wait for the slow writer looks each 25 ms and not each 5 ms: each look
      uses the time of the test, and a slow computer needs more looks.
    - *`test_end_of_process_that_writes_results` looked at a wrong process.* It ends the process that writes the results of the tests, and it took the first process that holds the lock of the store. The process of the request
      also holds this lock, for the short time in which it writes the edit. On a slow computer the test saw this one. The server was right. A trigger that makes the write of the edit slow gives the same error on the computer of the owner.
      The test now takes a process that used 0.1 s of processor time while it held the lock (`wait_for_slow_writer`). A process of a small edit uses at most 0.006 s with the lock (60 edits), and the slow write of the test needs minutes.
      So neither a slow computer nor a load changes which process the test finds, because both numbers are processor time. With 0.5 s in place of 0.1 s, the part `ServerStoreProgramTest` went over its limit of instructions. With 0.1 s it needed 86 to 98 % when it ran alone.
      The rest came from the tests of the profile: five of them work for one second each, and one second of a simple loop counts up to 35 G instructions, 8 % of the limit. Their program now divides in each step, so it works as long
      with fewer instructions, and the part needs 74 % alone.
    - *A third test followed the order of two processes.* The rounds under load found it before a land: `test_program_that_runs_keeps_its_code` said that the old code file stays. The test stopped the process of the program and
      then edited it. The request of the run still worked, and it made the message for the program from the newest code file. When it did this before the `collect` wrote the new file, the new code was in the old file. So the program
      still used the old file at the end, and the server was right to keep it. The same steps in a script gave the old file 12 of 12 times when the request came first, and 6 of 6 times no old file when the request stood still too.
      The test now stops the request of the run together with the program.
    - *Three more tests did not hold in each order of the processes, or in each case of chance.* Two more rounds under load found them, one time each. The server was right each time, and each cause has a proof with a forced order:
      - `test_start_between_two_steps_of_collect` stopped the keeper of the store in place of the request. `pause_before_write` holds the lock of the one that writes, and it takes the process that sleeps then. The keeper sleeps in steps of a
        second after each change. When it started to sleep after the first look, the test took it. With the keeper held by a signal until then, this happens each time. The helper now leaves out each process that watches a file
        (`has_watched_file`), and the keeper has its watch before its first sleep. All tests that stop a request before its write use this helper.
      - `test_edits_of_one_branch_by_many_agents` wanted the two definitions of an agent beside each other. The keys of the new things of an edit start with two digits by chance, so two agents have the same digits in 1 of 1,296 cases, and then
        their definitions are between each other. 1,885 pairs of edits in a script gave this 2 times. The check now asks for each definition alone, because the test says that no edit is lost.
      - `test_row_of_dead_instance_request` ended the request of a `start`, and the process of the new instance lived a moment longer. `collect` is refused until it ends, and its answer says to try again. With this process held by a signal,
        `collect` gives this answer each time. The test now tries again after this one answer, and keeps its checks of the programs and the rows.
    - *Four more tests followed the time of the machine.* Four copies of the part with the instances ran at the same time on two processors, for 20 rounds before the repairs and 20 rounds after them. The server was right each time:
      - `test_update_and_time_of_instance` wanted that a request with `--time 1` ends in less than 5 s. The limit counts processor time, and the test read `milliseconds` of the answer, which is real time. 1 s of processor time took 5.1 to 6.0 s
        there, in 7 of 20 rounds. The code of the test now prints its own processor time, so the test sees that the limit comes after nine full tenths of a second and before the twelfth.
      - `test_ends_of_run_with_limits` ended at the alarm after 30 s. It runs a program that crashes, and the kernel gives a crash to the program that writes the reports of the system. `ulimit -c 0` does not stop this when the kernel writes to
        a pipe. One report took 1,075 ms, four crashes at the same time took 1.1, 2.1, 3.1 and 4.1 s, because each report waits for the one before, and one took 49 s beside the rounds. With the limit of 1 byte, which the kernel takes as "no
        report", the crash takes 2 ms.
      - `test_start_that_fails` wanted that `instances` is empty at once after a `start` that failed. An instance ends after its answer to `stop`, and until then it still has its socket, so a request finds it busy. The steps of the test gave
        this in 1 of 312 rounds. The test now waits for the end of the process before it looks. Six places of `InstanceCollectTest.gl` asked `collect` directly after `stop`, which has the same cause. They now use `stop_instance`, which waits.
      - `test_profile_names_function_with_most_time` did not stop yet. A measure with eight times less processor time gave its profile 903 samples in 10 s, and it wants 1,000. It now gives the profile 25 s, and a quiet machine needs 1.3 s of
        them. The profile of a short function had 9 to 20 samples in 1 s there, and the test wants 10. It now asks again with two times as long.
    - *The alarm goes from 30 s to 60 s.* The owner decided it on 2026-12-30, as the assistant proposed. The alarm ends a test that waits without an end, so a later end costs only time, and an earlier one stops a correct test on a busy machine. A measure took the real time of each of the 1,267 tests, alone and with seven parts on two processors. Alone, the longest one that needs the processor took
      5.6 s (`test_run_that_ends_in_copy_of_constant`, 19.1 s under this load). The nearest one to the alarm is `test_report_of_run_without_end`: 3.5 s alone and 26.6 s under the load, because it lets a program without an end run to its limit
      several times.
  - **Six more files have tests in Giulia:** what an update of an instance keeps and refuses (`InstanceUpdateTest`, 59 tests, from the second half of `InstanceCommandTest.jl`), the uses of a field that only the run finds (`FieldUseTest`, 70,
    from the first half of `FieldNameServerTest.jl`), own operations (`OwnOperationTest`, 13, `OperationErrorTest`, 13, and `CallMethodTest`, 13, from `OperationServerTest.jl`), and the short forms (`ShortFormServerTest`, 2). A constant that
    holds a struct is in `ComputedConstantServerTest.gl`, and a struct that becomes mutable is in `TypeQuestionServerTest.gl`. `server-tests` has 1,208 tests.
  - **The compiler and the checker, each apart.** A test can name the functions that the compiler checked again since a record of the store (`list_checked_since` in `CallMethodTest.gl`), and those whose machine code is new (`set_and_list` in
    `LanguageServerTest.gl`), as `measure_edit` of `EditCost.jl` does it.
  - **The merge with the stack of the language and of the forms of `compare` (c8574b3c6).** Four tests in Giulia had answers of the server before it: `compare` gives the names of the changes when their lines do not fit, it takes names of definitions and
    of groups that select the changes, a search takes a `SearchedPart`, and a small merge also names the method behind a call of a value of an open type. The tests now have the answers of the merged server. Three Julia files got checks that have no
    version in Giulia yet, and they go through the converter with the others: a closure in a long request (`RequestEndTest.jl`), the names that a `let` and a `local` hide (`ShortFormServerTest.jl`), and a method with a type parameter and a keyword in a
    small merge (`SmallMergeTest.jl`). `CompareTest.jl`, `TypeParameterReachTest.jl`, `CallableStructMergeTest.jl`, `ConvertEditTest.jl` and `MissingFormTest.jl` are new, and they ask the server or an executable too.
  - **What did not move from these files.** To part 3: the two sets of `OwnPrintTest.jl` that ask stock Julia, and the towers of Hanoi of `NumberTextTest.jl`.
- [ ] **Part 2: the server in Julia goes away.** Kinds A and B. A test of kind A gets its answer as a text while both servers still exist and agree on it. 16 files of `src/` with 3,501 lines go away: `Commands`, `Explanation`,
  `Store`, `Load`, `Server`, `ProgramRun`, `Query`, `Merge`, `Edit`, `LostField`, `Collect`, `Save`, `TestResults`, `Git`, `AnswerList` and `Json`. The parts of `Code` and `TestRun` that use the store go with them, and the programs of kind
  D do not need them. The tasks for agents get the server in Giulia. The random comparison `servers` goes away. The nine others that use this server (`proof`, `programs`, `agents`, `collect`, `tasks`, `store`, `forms`, `field-renames` and `exchange`) use the server in Giulia.
- [ ] **Part 3: the programs.** Kind D. The Julia files write down their own cases: `find_differences` notes each text, its calls, its settings and the results of stock Julia, and a script makes the first form of each test
  from it. The checks that read only the compiler go to the branch `tests`.
- [ ] **Part 4: the tests by commands.** Kind C.
- [ ] **Part 5: the random comparisons.** One that asks stock Julia goes to `comparison/` and uses only the commands of `giulia`. One that compares Giulia with itself or with a plain model, such as `merges` or `binder`, becomes a
  function in Giulia with the seed as its argument. A test calls it with one seed, and the night with many.
- [ ] **Part 6: the tools and the end of the package.** A shell script starts a clone, fills the branches, writes the seed and runs `giulia test`. It takes the place of the runner, and GitHub uses it. The tools that ask stock Julia go to
  `comparison/`: the tasks for agents, the tables of characters, and the measures. The faults, the test of the land and the check of the documents need no Julia. Then `src/`, `Project.toml`,
  `server/build.jl` and the last Julia file of `test/` go away.

**The value comes early.** After part 2, a change of a command has one place. After part 5, no change of the compiler needs a line of `src/`.

### The converter moves the tests that are left

**The decision of the owner (2026-12-29):** nobody writes a test again by hand, because a conversion can do it. The files of part 1 that a person or an agent wrote stay.

**Why it fits.** The programs inside of the Julia tests are Giulia code already. Only the Julia code around them must change its form, and this is what the converter of ProjecturEd does
for each Julia program. The assistant did not try it before, and said without a trial that it does not fit. The trial of the same evening shows the opposite.

**The way** (proposals of the assistant):

1. A script puts each Julia file as it is into a module. A test set becomes a function with a name from its title. It changes no check.
2. The converter writes each definition in Giulia. A second script brings back what the converter drops: the comments, the docstrings, the titles, and the lines of long texts.
3. The helpers of the server in Julia get a short form in Giulia one time, for example `with_both_servers`, which starts one server.
4. A test program starts from the branch `library`, because the converted code calls `match`, `replace`, `join` and others. The library shares 36 names with the compiler and the server, and
   only 9 of them collide: 6 constants, one struct and two functions.
5. A test that asks stock Julia gets its results from a record. The Julia file runs one last time and writes down what Julia answers, as part 3 says.
6. What the converter refuses is a gap of the converter or of the library, and it closes there.

**The trial of the text, without a check by Giulia,** over all 117 files with programs: 498 of 608 test functions convert, and 888 of 930 other definitions. The most frequent causes of the
others are the random numbers of Julia (`MersenneTwister`, `Xoshiro`, `shuffle`, `randn`), a list from a rule with two `for`, a function or a module as a value, and `enumerate` as a value.

**The trial with the server in Giulia,** with the library, the compiler, the server and the converted tests in one program: no name collides after the renames, and the program has no error.

| File | Test functions | Pass at the first try | Blocked by an error of the checker | Fail |
|---|---:|---:|---:|---:|
| `ShortFormServerTest.jl` | 1 | 1 | 0 | 0 |
| `TypeParameterServerTest.jl` | 33 | 25 | 7 | 1 |
| `FieldNameServerTest.jl`, from line 913 on | 13 | 4 | 9 | 0 |

- *The test that fails shows a fault of the server that no test in Julia found.* After a new start of the server, an edit loses the error of a method of `convert`, and each test ends with "the machine code of
  language %placed(Type, Any): the machine code has no function". The server of the Julia test never starts again, so this test passes there. The fault is on `main` too (`cf6d819`). The session "Giulia server
  faults" has the report.
- *Most errors of the checker ask for another form,* such as `values::Any = …` at the first value of a variable. The converter writes these forms itself when it asks Giulia (`ask_giulia`), so a conversion
  always asks. The start branch of its store has the library, the compiler, the server and the helpers.
- *The function that sends a command has a written type* (`do send::CommandSender`). Without it, `send(first(arguments), "main", rest...)` is the call of a value with a list whose count only the run
  knows, which the language does not have yet. The script writes the type.
- *A helper that starts a server has no `finally`.* An exception in a copy of the server, for example in the process that runs the tests, runs the `finally` of the test too. It deleted the folder of the store, and the
  message of the first error was lost.

**The compiler in the same program answers the questions of a test** (a proposal of the assistant). So a test that asks the compiler, for example for the errors of a program, needs no server, and the
converter takes the helper file `LanguageRun.jl` as it is. *Rejected:* a server in each such test, because it costs more.

**A program that runs becomes a program of the store** (a proposal of the assistant). Most tests with programs compare the results of a program with those of stock Julia. The first form of the trial let such a test
compile its program in its own process. 7 of 8 tests gave the right result, but they took 0.04 to 14.3 s, and a test has 1 s. LLVM needs 66 to 85 % of this time, and each test compiles the functions
of the library again. In a store, each function is compiled once. So the converter does not touch these checks:

1. The Julia file runs one last time and records each program, its calls and the answers of stock Julia. Some tests give another text to stock Julia than to Giulia, so the record has both.
2. A script writes each program as it is into a file of Giulia, without the definitions that the library has. Each recorded call becomes a line of a test, for example `check_answers(run_3, [gives("a", "1.5")])`.
   This is the form that the program `language-tests` has already, and the comparison `language` runs these tests in stock Julia again. A long result has only its length and its hash.
3. The checks that the recorded programs do leave the test sets, and so does each statement that only they needed. The converter takes the rest.
4. A call that Giulia refuses or answers in another way than Julia is not in the recorded program. The Julia test names each such call, and the converted test keeps this check.

**What the trial shows** (2026-12-30, the store of `main` 4c5b16871 with the library):

- 93 of the 117 files give 420 programs with about 44,700 calls. 367 of the programs pass in full at the first run. The others pass when their calls that differ are on a list. Three leave the list: `language-tests` has one
  of them already, and two need a library in C that the Julia test builds.
- *`find_differences` of the Julia tests checked the lists.* It ran the 40 programs with a list, and its answer is this:
  - The 408 functions that the checker refuses, where Julia throws a `MethodError`, are the same in both.
  - 213 calls differ in both. They are gaps that a Julia test names, or another answer on purpose, for example the name `OneTo{Int64}` for `Base.OneTo{Int64}`.
  - 43 calls stop because they break a declaration on purpose. The Julia side throws a `DeclarationError` there, so the Julia test finds no difference. In Giulia the stop ends the test, and no test can catch it. These calls need
    a test form that expects the end of a run.
  - 39 calls give the answer of Julia with the library, and a program without the library does not. 27 calls are the other way: `convert` of the library takes no part of a list such as `rest...`, and a method of the library
    has a type parameter that is the type of a `Val`. These are two gaps of the language that only a program with the library shows.
- *The record must run each program in the mode of its test.* The first record ran Julia with `infer = false` to save time, and then the type of an empty list from a rule is `Vector{Any}`. The test uses the inference of Julia.
- *The time zone is a part of a program.* The clock test runs the same calls in three zones, so it gives three programs, and each of their tests sets its zone.
- *Three programs run at the safety level 1*, with `giulia test --safety 1`, as in the Julia test.
- *A program with a name of the library for something else starts without the library.* These are 16 programs. One defines a function `step`, and in Giulia this is one more method of the `step` of the library.
- *The short form.* 28,023 of the calls are a function with one expression. Such a call is one line in a test: `check_method(() -> string(ask_495(hide(1), :light, Val(:dark))), "false")`. The 26 helpers for texts that more
  than 100 programs share are in the start branch. The text of all programs goes from 15.8 MB to 8.9 MB, and it needs about 1 MB in git. The Julia tests have 6.6 MB now.
- *The value:* on GitHub, the 117 Julia files need 5,692 of the 9,526 seconds that all test files need together. All recorded programs, one after the other, need 558 s on the computer of the owner, with other work beside them.

**Where the recorded programs live** (a proposal of the assistant, 2026-12-30)

*The problem.* The Julia tests hold these programs and ask stock Julia for the answer of each call in each run. Without the package in Julia, somebody else must hold the programs, know the right answers, and compare with stock Julia.

1. **A file for each program,** `test/programs/<subject>/<number>.gl`, where the subject is the name of the Julia file without `Test`, for example `test/programs/Log/2.gl`. It holds the definitions of the program and its tests, and
   each test names the answer of stock Julia. Its first comment has the titles of the test sets that the program comes from. The helpers of these tests are in one file, `test/RecordedCall.gl`. The 446 files have 10 MB, which
   are about 0.7 MB in git. The Julia files that they replace have 6.6 MB.
2. **The same file runs in stock Julia.** The syntax of Giulia is a part of that of Julia, so the comparison `programs` of `comparison/` loads a file as it is, with the helpers in a form for Julia, and calls each test. So no other
   text holds the answers, no program has a second form, and nobody writes the record again: a wrong answer in a test fails in stock Julia. *The trial* with the first 417: 414 programs run as they are, with 2,373 of
   2,376 tests. Of the other three, one names the place of the log in the form of Giulia, one reads the text of a log line, and one calls a C function that the helper of the test refuses. All of them together need about 200 s, one
   after the other.
   - Each file runs in a process of its own, because a program can add methods to `Base`.
   - The programs run without the inference of Julia first, which saves most of the time. A program that fails runs again with it.
   - A program adds a method to a function of the library with the plain name, for example `function size(…)`. Giulia refuses `function Base.size(…)` there. For Julia, the comparison imports each such name from `Base` when the library
     of Giulia has it (`import Base: size`). A program that starts without the library gets no such line.
   - A program has no copy of a function of the library. The record had some, and a copy grows old: 89 programs had an old `findlast`.
   - A program uses names such as `strftime` as they are. The comparison loads a name that Julia does not export from the module that has it.
   - `differs(here, julia)` holds both answers of a call where Giulia gives another one on purpose. Stock Julia checks the second one.
3. **The run in Giulia:** a test file of the runner copies the prepared store, loads the library, and gives each program to a branch of its own. A program with a name of the library for something else starts without the library.
4. **The settings of the compiler.** The Julia tests run many of the programs with the copy limits 0, 20 and 100, and 98 of them also with the direct form of a call, which only an executable has.
   - The copy limit: a second server with `GIULIA_SETTINGS="copy limit=0"` runs the programs again.
   - The direct form: `giulia build` makes one executable from the tests of a program, and each test runs in a process of its own.
5. **The calls that stop, and the functions that the checker refuses,** stay in the converted tests that ask the compiler. A Julia test names each one with its message, and the converter keeps such a check. The 43 calls that break a
   declaration are the exception: the Julia test has no line for them, because both sides stop. So the check of these five programs stays in the converted form, with the answers of the record.

*A check of the record* (2026-12-30): 26 of the 307 test sets that lose a check to a recorded program had no program in the first record, because the script that makes the record stopped at an earlier line of the test set. So those checks would
be gone without a word. The script now runs only the statements that a recorded check needs, and it shows each error. The script also records the test of the library of the tasks now. So 304 of 308 test sets have programs, and there are 446 programs in
place of 420. Of the four that are left, three compare the summary of a method with a run at level 2, and one makes random texts. They go to part 5. The script that takes the recorded checks out of a test set does it only when the list of the record has this test set.

*The cost, measured:* all programs, one after the other, need 650 s of a server on the computer of the owner, with other work beside it. The Julia files that go away need 5,692 s at GitHub.

*Rejected:*

- **One file with all answers, beside the programs,** with a section for each program and a line for each call. It is a second text for each change, and a test does not show what it expects.
- **The programs as texts in converted tests,** as the Julia tests have them. A text is not in the store, so no edit checks it, and each test compiles its program with LLVM again, which can need more than the 1 s of a test.

### Measure 4 for the server

1. The 1,000 random faults are in the files of `server/`. Parts 2 and 4 share them, by the files of the server that their tests reach. Part 3 takes random faults in the compiler and the run of its programs.
2. A fault is an edit of the branch, so the tests of both forms see it with no build. A test with a whole server runs the fault for real, so the random faults leave out the functions that end a process or delete a file.
3. Only a fault that no test in Giulia finds goes to the Julia files of the part. `GIULIA_TEST_SERVER` gives them the server with the fault, so they build nothing.
4. The part ends when the Julia files find no fault that the tests in Giulia missed, or when each one that is left has its reason here.

These runs are jobs of the evening or of GitHub, with the flag of the coordinator.

### The other sessions

- Before each part, the coordinator gets the list of the Julia files that the part takes away. An open branch that changes one of them lands first, or its session moves its checks with the steps of
  [section 14](#what-a-branch-does-that-changes-one-of-these-julia-files).
- A part takes its Julia files away in small commits, one for each subject, so a conflict stays small.
- The session that works on `check_server` in `ServerBuild.jl` hears before part 6.

### Risks

- **Each edit runs all tests with an outside effect,** also when it can not reach them. In the probe, an edit of a function that nobody calls ran both tests again, in 0.15 to 0.5 s. A test needs about 40 ms with the
  direct form and 70 ms with a server of its own. So with 400 such tests, an edit needs about 20 s of processor time. The limit is a proposal: 5 s for an edit of one function, with 8 cores. Part 1 measures it with its first tests, and part 2 with all of them. If it does not hold, the work stops, and the owner decides what a
  test of the server can keep.
- **The server in Julia is a second description of each answer.** The comparison `servers` found real faults of both servers. After part 2, the other descriptions are a new store against a kept one, the plain models of
  `queries` and `merges`, and the answers as texts. Measure 4 shows what this loses.
- **The server that runs the tests can have the fault that the tests look for.** So the script counts the tests in the files and compares the number with the answer, and one test that must fail is a part of each run.
- **An answer as a text breaks when its form changes.** A test compares only the fields that belong to its subject.
- **A probe is small.** It had two tests, one core and small programs. Part 1 gives the first numbers with real tests.
