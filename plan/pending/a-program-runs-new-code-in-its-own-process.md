# A program runs new code in its own process

> **Status (2026-12-28):** approved by the owner. The owner decided the points of [section 2](#2-what-is-decided) one by one on the same day. The other points are proposals of the assistant, which the owner approved with the plan.
> Steps 1 and 2 are done since 2026-12-29 on the branch `new-code-in-a-program`. After its report, the owner said on the same day "I agree with the executable plans". This gave the points 13 and 14 and the start of step 2. Each other step
> starts only with the word of the owner.

## 1. The problem

An executable holds only finished machine code. Some programs get code while they run, and Julia has `eval` for them. ProjecturEd is such a program:

- **A formula** in a document, such as `rho * 2` or `sum(x -> x * rho, 1:3)`.
- **Code that a person writes** in a document or in the evaluator.
- **Code of the assistant** that calls the functions of the editor, for example to open a file or to change a selection.

As an executable of Giulia, the editor stops at each of these places. In the count of the test sets of its 16 formats, 120 sets stop because they read a text of Julia. 44 of them are
about formulas, and these stop again at `eval`. In the tests of the platform, 13 more sets have the cause "`eval`, code or a macro as a value".

**The goal:**

```julia
rho = 0.8
code = parse_code("sum(x -> x * rho, 1:3)")
run_code(code, (; rho))          # 4.8
```

`parse_code` is a function of the library that gives the tree of a text. `run_code` is what this plan adds. The new code runs in the process of the program, and it works with the values of
the program itself.

## 2. What is decided

The owner decided the points 1 to 12 on 2026-12-28, and the points 13 and 14 on 2026-12-29 after the report of step 1.

| | Decision |
|---|---|
| 1 | The program stays an executable, and the compiler is in it. |
| 2 | New code runs in the process of the program, not in a process beside it, because it often changes the state of the program. |
| 3 | This is a feature of Giulia for each program. The editor is only its first user. |
| 4 | New code is compiled. There is no interpreter. [Section 9](#9-rejected) has the reasons. |
| 5 | The compiler checks the types of new code before any of it runs. |
| 6 | The store is a file of its own beside the program, as the libraries are. A program needs it only when it compiles new code. |
| 7 | The compiler does not keep everything in memory. It reads from the store what it needs. |
| 8 | New code can call each function of the program. A program does not write a list of what is there already. It gives only its own values, such as `rho`. |
| 9 | A function of the program, the hook, is called again and again while new code runs. |
| 10 | New code calls the finished functions and has functions of its own. It does not replace a function of the running program. That can come later. |
| 11 | On the long run, the machine code of new code stays in the store, as all other code. |
| 12 | `module`, `using`, `import` and `export` are not part of the language. |
| 13 | A function gets its machine code at its first call. The types of all new code are still checked before any of it runs. [Section 6.1](#61-a-function-gets-its-machine-code-at-its-first-call) has the numbers. |
| 14 | The compiler forgets what it read when it holds more than 50 MB. [Section 7](#7-the-memory-of-the-compiler) has the numbers. |

**This plan does not cover:** new code that replaces a finished function or adds a method that finished code then calls, macros, new code on more than one thread, and a trial of new code in a copy of
the program. A copy with an open window stops when it draws ([a live program takes a changed struct](a-live-program-takes-a-changed-struct.md)).

## 3. How it works

```
   the program (one process)                                      beside it
   ┌──────────────────────────────────────────────┐
   │ finished code   ◄── calls ──  new code       │
   │      ▲                           ▲           │
   │      │ the table: slot -> code   │ loads     │     ┌─────────────────┐
   │      └───────────────┬───────────┘           │     │ the store       │
   │                 the compiler ── reads ───────┼────►│                 │
   │                      │                       │     └─────────────────┘
   │                      └── text for LLVM ──────┼────► the library LLVM
   └──────────────────────────────────────────────┘
```

1. **Check.** The compiler gets the tree and the types of the given values. It reads from the store only the definitions and the answers that this code uses.
2. **Compile.** LLVM makes the machine code of the new functions in memory.
3. **Load.** The run puts the new code behind a place of the table. The finished code does not change.
4. **Call.** The new code calls finished functions through the same table, as each finished function does.

**What exists today.** The assistant read each of these points in the code or in the documents:

- A call in an executable goes through the table, and the code holds no address ([decision 67](../../documentation/design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests)).
  So new code behind a new place of the table is visible at the next call.
- An executable keeps the numbers that the functions and the types have in the store.
- An instance takes new code while it runs: it gets pairs of a slot and a place in the code file. `evaluate` of a new expression took 21 ms in the median, with its compile, in the exact measures of 2026-12-28.
  This is a small program, and other work ran on the computer.
- The compiler reads a definition and a stored answer at their first use. It also runs without a store, as a file of 3.6 MB.
- The server opens LLVM only when it needs it, with `dlopen`.
- Compiled code looks at a counter at the start of functions and after each 1,024 passes of a loop
  ([machine-code.md](../../documentation/package/compiler/machine-code.md#the-checks)). Ctrl-C uses these places.

**What is missing:** the code that an executable maps never grows, the small run process exports no names for the compiler
([decision 99](../../documentation/design/architecture-decisions.md#99-an-executable-carries-only-the-code-of-a-run)), an executable does not know its store, and nothing limits the memory of
the compiler inside of a program.

## 4. The answers to the questions of the owner

### 4.1 How does new code find functions, types and global values?

By their numbers in the store, which are the numbers in the file too. The compiler finds a name in this order:

1. the values that the program gives, such as `rho`,
2. the definitions of the same session of new code ([section 5](#5-what-new-code-can-define)),
3. the program in the store.

- **A function that the file has:** the new code calls the code of the file.
- **A function that the file does not have,** such as `sin` in an editor that never calls it: the program loads its machine code from the store, or compiles it. Then it loads what this function calls.
- **A constant** has one value for each slot. The new code reads the same place, so it never makes a copy.
- **A given value** is the value itself and not a text of it. A change of a given object is visible in the program.

### 4.2 What happens to finished calls?

Nothing, because new code does not replace a function. So no finished call gets slower.

**One case needs work.** A build leaves out the methods that no value of the program can reach. When new code makes a value of such a type and gives it to a finished function, this function has no method
for it. A result that is wrong without a message is not acceptable. So the compiler knows which types the file has. Step 3 refuses such code with the message
"the type … is not in this program", and step 4 makes the selection of the method again from the store, with the methods that were left out.

### 4.3 How do the file and the store prove that they fit?

A build writes the same number into the file and into the store. The program compares both when new code comes.

- **Daily work:** the file names the store that built it. `collect` keeps the program of the last build of each file.
- **Another computer:** `build --with-store` writes a small store beside the file, only for this program.
- **No store, or another number:** the program works as before. `run_code` throws an exception that names the reason and the store.

In the steps of this plan, the program only reads the store, so the agents that work in the same store do not wait for it.

**The design (2026-12-29, choices of the assistant):**

- **The number is a hash of the file, and not a random number.** A build of the same program in the same store gives the same bytes today, and a test checks this. A random number breaks it. The hash is as safe: a copy of a store that went on
  alone has other programs behind the same numbers, and no build there gives this hash.
- **In the file,** a part of its own lies between the code and the last 16 bytes: the folder of the store, its size, the number of the build, and the mark `giulia:s`. Only a file whose program calls `open_own_store` gets it, so each
  other file has the same bytes as today. The program reads the end of `/proc/self/exe`. So the run process does not change, and it does not need to export a name for this.
  The first design put three lines into the part `source`. Then the program needs a function of the run process, or it must read all names of the file to find the place.
- **In the store,** a table `builds` has the number, the path of the file, the program and the compiler. It is one of the tables that a server with another form makes again, as the table with the numbers of the slots. So the row goes away together with the numbers
  that the file uses. The compiler is in the row and not in the file, because the program reads the row anyway.
- **`collect` keeps the program of a row** when the row is the last one of its path and the path has a file. It deletes each other row. So a program that runs can use the store after a new build at the same path, until the next `collect`.
  A file that a person moved loses its store at the next `collect`. Then `run_code` names the reason, and a build at the new place helps.
- **The program looks at the row before each new code,** inside of one read transaction that ends with this code. A transaction that stays open would let the file `store.sqlite-wal` of the store grow without an end.
- **The numbers of the process.** Another agent can add slots to the store while the program runs. The process gives numbers of its own above the largest one that the store had when the program opened it. A number from the store that is larger is not
  used: such a slot gets a number of the process. Else one number has two meanings.

**The size of the small store.** The store of the whole editor had 1,583 MB after one check and one build, and 151 MB of machine code. The texts for LLVM and the answers with such a text have 1,028 MB of it.
Without them, without the readers and without the records, about 100 MB stay, and the machine code. This is an estimate, and step 5 measures it.

### 4.4 Where does LLVM come from?

It is the library of the system, or a file beside the program, as today for the server ([decision 65](../../documentation/design/architecture-decisions.md#65-llvm-and-sqlite-are-the-libraries-of-the-system)).
Its size is 150 MB. The program opens it at the first new code, and not at the start.

### 4.5 How does a program get this feature?

It calls `run_code`. The build then finds that the program reaches the compiler, and puts it into the file. The compiler comes as a part of the library, as `parse_code` does. A program that does not
call `run_code` has a file of the same size as today. Its own code has the same size too. The run process in it is 112 bytes larger, and the numbers of the things of the store are different. This is measured on 2026-12-29, for `main` at ac85043b6 and this branch at d7e559fc4:

| Part of the file | small program, `main` | small program, branch | large program, `main` | large program, branch |
|---|---:|---:|---:|---:|
| the complete file | 383,576 | 383,576 | 3,547,672 | 3,547,672 |
| run process | 332,696 | 332,808 | 332,696 | 332,808 |
| list with its texts | 7,160 | 7,160 | 453,144 | 453,144 |
| machine code of the program | 43,592 | 43,592 | 2,761,224 | 2,761,224 |

The large program has 4,077 functions and uses the library. The empty rest of the page behind the list is 112 bytes shorter, so the size of the file does not change. The two files are compared byte by byte, and each byte in the list and in the code that is different has one of these reasons:

- the number of a thing, which is 21 higher on the branch. For two types of the library, `Regex` and `BitVector`, the difference is 22 and 20.
- a place in the table of the things, which is 21 entries of 8 bytes later.
- the long number of a thing in the text of a type, such as `~tuyupl7sm7`. 68 such numbers are different, and each old number has one new number.

No test in `test/` compares the files, because a test does not have the code of `main`. The comparison is done by hand.

**The first form of this section promised the same bytes, and the owner did not decide about the difference yet (2026-12-29).** The difference comes from step 3. The hook and the exception for a limit of the language added two tests to
`arrive_at_check` and `stop` in [Machine.c](../../runtime/Machine.c): 128 bytes of code and 64 bytes of text. They go into empty places of the run process, so they do not make it larger. The 112 bytes are the names `has_new_code`,
`call_code_hook` and `stop.cold` in its table of names, which only a debugger reads. A program without new code never takes these two ways. No loop runs them: the check of a loop only counts down a number, and `arrive_at_check` runs after a signal. Two more differences are not special to this plan. The text with the version of the run process is a hash of its sources. The numbers of the things in the code are higher,
because the store gives them in the order in which things come, and the server comes first: 6,079 things on `main`, and 6,100 on the branch.

A second compile of `Machine.c` without the two tests gives the run process of `main` again, byte for byte, when both have the same text for the version. It needs five places with `#ifndef` and 4 s of one processor at each build of Giulia. A trial outside of the
branch showed it. The coordinator decided not to do it for the land. The owner reads this before the land.

**The names of the compiler.** The compiler and the program share one space of names. The compiler and the server have 252 structs and 5,071 names of functions. The converted editor has 3,206 and 9,528. The compiler shares 39 names with
the JSON editor and its library, and 43 with the whole editor and its library, such as `Parser`, `peek`, `open_file` and `find_part`. A first count found only 6, because the text of the editor has numbers behind its names.

A shared name does harm in two ways. With the same types of the arguments, one function replaces the other. With other types, both are methods of one function, so an open call of the program also reaches the method of the compiler. In
the first trial, the `find_part` of the compiler came into a JSON editor that does not use the compiler.

In the trial, a script gave each shared name of the compiler a prefix, such as `compiler_find_part`. Then a program that does not use the compiler got the same machine code. A program can define any name, so a list of shared names is
not enough. So the part of the library with the compiler has a prefix on **each** name. The making of this part writes the prefix, and a test checks it. This is a choice of the assistant.

### 4.6 Do new code and finished code give the same result?

They have the same compiler, the same LLVM and the same safety level, so there is no second meaning of the language. The test: random programs run as a finished executable, as new code in a program,
and in stock Julia. All three must give the same output.

### 4.7 What protects the program?

| Danger | What happens |
|---|---|
| Code that does not end | The program calls the hook at a check of the code, for example each 10 ms. The editor draws one frame with its busy bar there, and looks for Escape. The stop is an `InterruptException`, as with Ctrl-C, so each `finally` runs. This also works inside of a long finished function. |
| A long call of a C library | It has no check, so the hook waits for its end. |
| An error | `run_code` throws the exception of the code. The program goes on. |
| A wrong index or a wrong type | New code compiles with the highest safety level, so it is an exception. |
| A crash in a C library | It ends the program, as today. |
| Unsaved edits | What new code changed before an error stays, as in Julia. The undo of the editor is the way back. |

The hook runs in the middle of other code. So it must only draw and look for a stop, as the held frames of the editor do today. It must not change a document.

### 4.8 What happens when new code changes a type?

New code can not change a type of the program. When a session defines its own type `Item` again, the new one is another type. Values of the old one stay as they are, as in Julia 1.12.

## 5. What new code can define

```julia
session = make_code_session((; rho = 0.8); hook = draw_frame)
run_code(parse_code("twice(x) = 2 * x"), session)
run_code(parse_code("twice(rho)"), session)       # 1.6
```

- A session keeps the variables, the functions and the types of its code. The next code of the session sees them. Another session and the finished code do not.
- `run_code(code, (; rho))` makes a session for one call. A formula uses this form.
- A closure or an own function can go to a finished function, as in `sum(x -> x * rho, 1:3)`.
- A definition with the name of a function of the program counts only in the session.
- In the steps of this plan, the machine code of a session stays only in memory. The text of the code is in the document, so the next start compiles it again. [Section 13](#13-later-the-machine-code-of-new-code-stays-in-the-store)
  has what comes later.

The names `run_code`, `make_code_session` and `hook` are proposals.

## 6. The main risk: the types that the run makes

A run can make a type that no text of the program names, such as `Box{Box{Int}}`. Only a run whose program never changes can do this
([decision 188](../../documentation/design/architecture-decisions.md#188-a-method-with-type-parameters-has-one-general-code-for-the-types-that-only-the-run-knows)). An executable
does it, and the editor needs it. With new code, the program grows. Then the run can have made `Box{Item}` with one number, and the store can have the same type with another number.
Two numbers for one type give wrong results.

**The proposal:** the numbers of the run win. Before the compiler gives a number to a type, it asks the run for a type with this name. New types of a session get their numbers from the
run too, and not from the store. So a type has one number in the process, and the finished code does not change. This is possible because new code only adds and never replaces.

**It works (step 1, 2026-12-29).** A small program with the compiler in it (4.2 MB) ran new code that names types which the run made first, and the program then met types which the new code made first.
The control uses the numbers of the store in place of those of the run.

| | The numbers of the run | The numbers of the store (the control) |
|---|---|---|
| 39 fixed checks | 0 wrong | 30 wrong |
| random types, 60 rounds with one seed | 0 wrong | 25 wrong |
| random types, 900 more rounds with three seeds | 0 wrong | not run |
| random types, 2,000 rounds with four seeds, machine code at the first call, and a compiler that forgets after each round | 0 wrong | 154 wrong in 500 rounds |

The types had up to several levels of structs with type parameters, vectors, tuples, named tuples and unions with `Nothing`.

What the trial and the code show about the way:

- **One place is enough.** The compiler does not use the numbers of the process. A number enters the text for LLVM at one place, `get_slot_number!`, where the server fills it in. Only this place asks the run.
- **The question is the content of the type and not its name.** Two types can have one shown name. The run already finds a type by its family and its parts (`write_made_key` in `runtime/MadeType.h`), so the
  compiler asks with the same words. First each part gets its number, and then the type.
- **A type that the run did not make keeps the number of the store.** A new slot of a session needs a number that no other program of the store gets later, because an agent can add slots to the same store while the
  program runs. The trial takes the numbers after the largest one of the store. Step 2 must give a session a range of its own.
- **Finished machine code of the store can hold a wrong number.** A block in the store has the numbers of the store in it. When a function of the store names a type that has another number in the run, its block does not
  fit, and the program compiles it again from its text for LLVM, which has places in place of numbers. In the fixed cases of the trial, the store had finished code for 2 of the functions that the new code called, and
  both had to compile again. In 900 random rounds, this happened once.
- **What the file has needs no look.** When the process has a function already, it has all that this function calls, except the methods that the build left out (step 4).

### 6.1 A function gets its machine code at its first call

This is point 13 of [section 2](#2-what-is-decided). The assistant proposed it with the numbers of step 1.

**The problem.** `sum` with a closure can reach 1,611 functions that the file of the small program does not have: the forms of a range, the texts of the errors, and others. The formula calls few of them. A program that compiles all of them
before the formula runs needs 3.9 s for `sum(x -> x * rho, 1:3)`.

**The way.** The program compiles the text of the formula. Each function that the file does not have gets a small entry in the table. The first call of this entry makes the machine code, puts it into the table, and goes on
with the same arguments. The types are checked before any of the code runs, as decided. Only the machine code comes later. The descriptions of the types do not wait, because the run reads them as data.

| The small program, one run, other work on the computer | All functions before the run | Each function at its first call |
|---|---:|---:|
| `rho * 2`, the first formula | 7.7 ms | 5.8 ms, after 3.3 ms for the first entry |
| `sum(x -> x * rho, 1:3)`, the first time | 3,890 ms | 40 ms |
| functions that compile for it | 1,611 | 16 |
| memory that the program has alone after it | 189 MB | 13 MB |

What the trials show:

- **The results are the same.** 600 formulas and the checks of the numbers of the types give the same results in both ways.
- **The arguments stay.** A function with 18 arguments, some in registers and some on the stack, gets all of them, also when a search for free memory runs before its first call.
- **A full stack leaves the program in work (2026-12-30).** Two cases ended the program before: a recursion whose machine code came while the program runs, and a first call in the last bytes of the stack.
  The handler of a full stack now takes the addresses of new code too, and `enter_waiting_slot` throws the `StackOverflowError` when less than the reserve of 128 kB is left, as each function of the run process
  does. `RunCodeTest` has both cases.
- **A compile that fails is an exception of the call.** A person sees the reason in the place of the result, and the program goes on. The next call tries again. The trial lets the compile fail on purpose, so the message is that of the trial.
  Code that calls a function with an error never gets so far: the check refuses it before it runs.
- **A limit: when the system has no memory left while LLVM compiles, the program ends.** LLVM is a C++ library that ends the process when it gets no memory, and no `catch` can take this. So this is the one known case where a compile of new
  code can end the program and lose what is not saved. No test shows it: the assistant read it in the way that LLVM works. Before new code, only the lack of memory in the program itself did this.

- **A stop also ends a compile that runs.** Ctrl-C sends the same signal as a hook would use. The part of the compiler in Giulia looks for a stop as each other code does. LLVM is a C library, so the stop waits until LLVM is ready with
  its function. In nine runs, 1,530 stops arrived while 600 formulas compiled or ran. After each stop, the formula ran again, and all runs gave the same 600 results.
- **The stop needs two rules,** and without them a run failed with `the store has no text 181153`. The program changes its table and its list of numbers inside of `disable_sigint`, so a stop sees all of a change or nothing.
  After a stop, the compiler closes the open queries of the store and forgets what it read. The server never needed this, because each request of the server is a process of its own.

## 7. The memory of the compiler

The compiler held 0.93 GB after the first check of the whole editor. One formula needs a small part of this program, so it must not need such an amount.

- The compiler of a program loads a definition only when a question needs it. It does not load each definition, as a holder of the server does.
- When `run_code` ends and the compiler holds more than 50 MB, it gives back what it read. The next code reads it again from the store, or from the memory of the system that holds the file. This is point 14 of
  [section 2](#2-what-is-decided). Step 1 shows that it is necessary, and what it costs when the compiler forgets after each formula:

  | The small program, functions at their first call | The compiler keeps all | The compiler forgets after each formula |
  |---|---:|---:|
  | memory that the program has alone, before the first formula | 9 MB | 9 MB |
  | after 100 formulas | 102 MB | 76 MB |
  | after 1,000 formulas | 285 MB | 79 MB |
  | values that are still in use then, after a search for free memory | 28 MB | 2 MB |
  | the median time of one formula | 8.8 ms | 9.2 ms |

  A compiler that keeps all is over the limit of 100 MB in step 1. A compiler that forgets is under it, and it does not grow from 100 to 1,000 formulas. Most of the 79 MB are free pages that the program keeps for later.
  The machine code of the 1,000 formulas has 0.5 MB.

  **Definitions of a session.** `twice(x) = 2x` in one code and `twice(21)` in a later code works, also when the compiler forgets between them. The session keeps the text of its definitions, and the compiler reads all of them
  again as one edit of the program in memory. A name that a definition makes comes from a seed, so `twice` has the same name each time, and the process still has its machine code. The next code that calls it compiles only itself.
  The price: 0.19 s to 0.25 s for 6 definitions, and 0.23 s to 0.25 s for 100. Most of it, 0.17 s, does not depend on the count. So the compiler must not forget after each code of a session with definitions, and this
  is the reason for the limit of 50 MB. A compiler that kept all held about 90 MB after 100 formulas. The trials forgot after each formula, so the limit itself is not measured yet.

  A type of a session and its values work in the same way. **A closure that the program keeps,** such as the handler of a button, needs nothing from the session: its name holds the text of its code. In the trial, the finished
  program called such a closure after the compiler forgot, and the closure called a function of the session.
- When [a task has a memory of its own](a-task-has-a-memory-of-its-own.md) is built, the compiler works in such a memory, and its end gives back everything at once.
- The machine code of a session stays until the program ends, because a value of the program can hold one of its closures.

## 8. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the measurement, on a branch without a land.** Done on 2026-12-29, on the branch `new-code-in-a-program`. No code of it is on `main`. The compiler goes into two executables: the JSON editor and the whole editor. Both run `rho * 2`, `sum(x -> x * rho, 1:3)` and 100 different formulas,
  with the store of the development. A small program tries the numbers of [section 6](#6-the-main-risk-the-types-that-the-run-makes). *Done when* the plan has these numbers for both, with and without the
  feature: the size of the file, the time of the start, the instructions of one key and one draw, the time from the text to the result for the first formula, the next one and all 100, and the memory after
  1, 100 and 1,000 formulas. Two more rows for the whole editor came on 2026-12-29: a text as an agent writes it, which opens a tab or changes a document with an operation, and the longest pause at a first call.

  - [x] The small program: the numbers of the types, machine code at the first call, a compile that fails, a stop, and the memory.
  - [x] The JSON editor.
  - [x] The whole editor.

  | Result | What it means |
  |---|---|
  | one formula after the first one needs more than 100 ms in the whole editor | The plan stops, and the owner decides again about an interpreter. |
  | the program holds more than 100 MB more after 1,000 formulas | The plan stops until the compiler can give back its memory. |
  | a program without `run_code` changes by one byte | The way into the build is wrong, and step 1 is not done. **It holds (2026-12-29):** the base commit and the branch without the option built a small program, with and without `--small`. Both files have the same bytes, 397,400 and 356,440. The text of the version of the run process was the same for this comparison, because it is a hash of all sources of the run process. |
  | the start or a key of the editor needs more than 2 % more, before any new code comes | The plan stops, and the cause comes first. |
  | the numbers of section 6 can not be the same | The plan stops, and the owner sees the other ways. |

  **The JSON editor (2026-12-29).** One run on a computer with other work. A count of instructions is the middle one of three, a time of the start is the median of 21 starts, in three rounds.

  | | without the compiler | with the compiler |
  |---|---|---|
  | functions in the file | 16,851 | 20,841 |
  | size of the file | 8.73 MB | 12.69 MB |
  | start | 131.5 million instructions, 15.9 to 17.1 ms | 133.6 million instructions, 17.7 to 18.6 ms |
  | a key | 2.99 million instructions | 2.97 million instructions |
  | a draw of the whole picture | 110.3 million instructions | 110.4 million instructions |
  | own memory before the compiler opens | 35.7 MB | 35.7 MB |

  | new code in the JSON editor | time | own memory after it |
  |---|---|---|
  | open the compiler, and prepare the first calls | 18 ms | 47 MB |
  | the first formula, `rho * 2` | 6.5 ms | 48 MB |
  | the next one, `rho * 3` | 5.3 ms | 48 MB |
  | the first `sum(x -> x * rho, 1:3)` | 32 ms | 52 MB |
  | the next one | 25 ms | 54 MB |
  | 100 different formulas | 1.2 s, the median 7.1 ms, the slowest 30 ms | 85 to 102 MB |
  | 1,000 different formulas, the compiler forgets | 12.6 s, the median 7.6 ms, the slowest 51 ms | 87 to 97 MB |
  | 1,000 different formulas, the compiler keeps all | 11.3 s, the median 6.2 ms, the slowest 39 ms | 298 MB |

  - The editor with the compiler gives the same output after 101 keys.
  - An editor that does not use the compiler, but whose program has it, has the same machine code and the same names, byte for byte. Only the name of the branch and the number of the program in the file are different.
  - **The start is slower by about 1.5 ms (9 %), and this is over the limit of 2 %.** The instructions grow only by 1.6 %. The cause is found: at the start, the run process reads the names of all functions and types with two small
    reads of the file for each name, 26,141 reads without the compiler and 34,123 with it. A trial read all names in one piece. Then the start needs 12.3 ms without the compiler and 12.8 ms with it, against 15.2 ms and 17.1 ms in the
    same run. So this change makes the start of **each** executable faster by about 20 %, and the compiler then costs 0.5 ms. The branch `names-in-one-piece` has this change for `main`, apart from this plan.

  **The whole editor (2026-12-29).** The text of the night, 476,562 lines, without a window on the screen. The computer had other work. The counts of instructions are the middle one of three, a time of the start is the median of 7 starts,
  in three rounds. The other times come from one or two runs.

  | | without the compiler | with the compiler |
  |---|---|---|
  | functions in the file | 132,267 | 136,274 |
  | size of the file | 80.8 MB | 84.8 MB |
  | start until the window shows its picture | 2,686 million instructions, 288 to 299 ms | 2,688 million instructions, 291 to 294 ms |
  | a key in an open file, with its picture | 80.6 million instructions | 80.5 million instructions |

  | new code in the whole editor | time | own memory after it |
  |---|---|---|
  | before the compiler | | 273 MB |
  | open the compiler, and prepare the first calls | 130 to 380 ms the first time, 16 ms when the store is in the memory of the system | 281 MB |
  | the first formula, `rho * 2` | 6.3 ms | 281 MB |
  | the next one, `rho * 3` | 5.2 to 5.5 ms | 282 MB |
  | the first `sum(x -> x * rho, 1:3)` | 29 ms | 284 MB |
  | the next one, with a search for free memory in it | 74 to 86 ms | 290 MB |
  | 100 different formulas | 1.2 s, the median 6.9 ms, the slowest 39 ms | 292 MB |
  | 1,000 different formulas, the compiler forgets | 12.5 s, the median 6.8 ms, the slowest 47 ms | 318 MB |

  - Each limit of the table above holds. The slowest formula after the first one needed 86 ms, and the limit is 100 ms. The program holds 46 MB more after 1,000 formulas, and the limit is 100 MB. The start and a key cost the same.
  - The editor with the compiler has the same picture after 42 keys. The editor that does not use the compiler, but whose program has it, has the same machine code and the same names, byte for byte.
  - **The longest pause at a first call was 72 ms.** The 1,000 formulas had 703 first calls, 8 ms each on average.
  - The size of the program does not matter for a formula. It costs the same as in the JSON editor, which has an eighth of the functions.
  - **The start:** 193,029 small reads of the names, against 16 when the program reads them in one piece. Then the window opens in 261 ms in place of 283 to 317 ms, with and without the compiler.

  **A small program with the code of steps 1 to 3 (2026-12-30, the trial merge e366e2055).** The program prints one line. The computer had other work, so the times vary and the instructions do not.

  | | without the compiler | with the compiler |
  |---|---|---|
  | functions in the file | 58 | 4,670 |
  | size of the file | 353,752 bytes | 5,111,698 bytes |
  | start and end of the program | 45.49 million instructions | 45.77 million instructions |
  | own memory after the start | 0.2 MB | 0.5 MB |
  | own memory after the first formula, after 100 and after 1,000 formulas | | 9 MB, 45 MB and 111 MB |
  | the first formula | | 20 to 24 ms |
  | another formula, and the same formula again | | 3.3 to 4.1 ms, and 0.13 ms |

  Beside its file, the program needs its store (477 MB, step 5 makes a small one) and the library of LLVM of the system (152 MB).

  **A text as an agent writes it.** The editor has `a.json` open. Each text ran two times. The column "picture" is the time until the window shows the result.

  | the text | first run | second run | picture |
  |---|---|---|---|
  | open a tab: `show_document!(PrimitiveString("…"); title = "Agent")` | 17 ms | 5 to 9 ms | 74 ms |
  | search a string in the document, and replace it with `post_operation!` | 67 and 245 ms | 9 to 14 ms, an exception, because the string is gone | 7 to 20 ms |
  | add three entries in a loop | 28 and 41 ms | 10 to 15 ms | 4 to 13 ms |
  | sort the entries by their key | 52 and 84 ms | 8 to 12 ms | 3 to 16 ms |
  | filter the numbers and show them in a new tab | 180 ms | 16 ms | 44 ms |

  - The pictures show each result: the new tab, the new string, the new entries and their new order. The undo is not tried.
  - An exception in the text of an agent and an error of the checker leave the editor in work. The checker needs less than 1 ms for a text with an error in its form.
  - **The language refuses forms that an agent can write.** These stopped at the commit of this branch, d2035ab2f: `a ? b : c` as a value, `[f(x) for x in list]` with and without `if`, `sum(x for x in list)`, `r"…"`, `global x`, and `using`.
    Lists from rules are on `main` since then. `a ? b : c` is a part of [the plan for the simple forms](a-program-keeps-the-simple-forms-of-julia.md), and `sum(x for x in list)` is in work. `r"…"` and `global x` have no plan yet.
    `using` stays out of the language by point 12 of [section 2](#2-what-is-decided), so the guide for an agent must say it.
  - No record of the texts of an agent exists here. The guides and the package documents of ProjecturEd have 404 examples that an agent reads as a model. Of these, 59 have `using` or `import`, 10 have an `if` or `a ? b : c` as a value, 8 have a
    list from a rule, 3 have a rule as an argument, 3 have `r"…"`, and none has `global`.

- [x] **Step 2: the program finds its store.** The build writes the number of [section 4.3](#43-how-do-the-file-and-the-store-prove-that-they-fit), and `collect` keeps the program of a build. *Done when* tests show the three
  cases: the right store, no store, and a store of another build, also after an edit and after a `collect`. *Needs* step 1.
  **Done on 2026-12-29** on the branch, not landed. [OwnStore.gl](../../server/OwnStore.gl) has the side of the program and [OwnStoreBuild.gl](../../server/OwnStoreBuild.gl) the side of the build.
  [OwnStoreTest.jl](../../test/OwnStoreTest.jl) builds a program from these files and lets a process look at its store: after the build, after an edit and a `collect`, after a new build at the same path, after a move of the file, without the store, with another
  store in the folder, and with a store that has no table `builds`. Three planted faults make the test fail: `collect` does not keep the builds, `collect` keeps each build, and the number of the last slot grows.
  The near files pass: `BuildTest` without its container part, `CollectTest`, `StoreFormTest`, `NewServerTest`, `CollectBesideRunTest`, `DocumentationTest` and `FaultPlaceTest`. All files together did not run.
  The trial programs of step 1 ran again after the merge with `main` b988fa84b: 43 fixed checks and 600 random rounds, 0 wrong. The control, which takes the numbers of the store, fails as before. The JSON editor and the whole editor did not run again.
  Not tested: a loss of power between the write of the file and the write of the row. The file then has no row, and the program says to build it again.
- [ ] **Step 3: `run_code` for an expression with given values.** Check, compile, load, call, the hook and the stop. *Done when* 1,000 random expressions give the same result as a finished executable and as stock Julia, a loop without an
  end stops in less than 100 ms with its `finally`, and an error in new code leaves the program in work. *Needs* step 2.
  **The forms that the formulas of the editor use,** read in the tests and in the examples of the editor on 2026-12-29. A script counted 46 test sets that compute a formula. The count of the editor in Giulia names 44 sets that wait for `run_code`.
  Its list has no names, so the two lists are not compared.

  | Order | Form | Example | Test sets that need nothing harder |
  | --- | --- | --- | --- |
  | 1 | numbers, texts, names of given values, operators, and functions of the library | `principal * monthly_rate / (1 - (1 + monthly_rate)^(-months))`, `sqrt(rho)` | 31 |
  | 2 | the value is a function. Another formula calls it, and finished code calls it later. | `G -> G * exp(-2 * G)`, then `S_pure(0.5)` | 6 |
  | 3 | a function as an argument, with a range | `sum(x -> x * A, 1:3)`, `count(i -> rand()^2 + rand()^2 < 1, 1:N)` | 2 |
  | 4 | a list, a keyword argument | `[1, 2, 3]`, `round(D5 * 0.2; digits = 2)` | 4 |
  | 5 | two statements, a tuple, a name with its module | `(sleep(1.0); 2)`, `(A, Base.current_task())` | 2 |
  | 6 | an operator with a point | `V .* A` | 1. The parser refuses it today. |

  What these sets also need from `run_code`:
  - A given value wins over a global name: with `pi = 3`, the code `pi * 2` gives 6. The given values have any type, and the program knows the types only in the run.
  - A name that nobody gives is an `UndefVarError`, because the test looks for this text. The compiler finds it before the code runs, so `run_code` must throw this exception and not a general one.
  - The code runs on another task than the loop of the editor.
  - The value of one new code goes into another one, also when it is a function.
  What step 2 leaves for this step: `run_code` must check that the compiler in the program is the one of the row in `builds`. A `collect` can write a new code file and delete the old one, so the program must find the number of the code file in the same read
  transaction as the places in it. The trial takes each number of a slot from the store, and the new rule of the numbers above the last slot must come into it.
  `parse_code` gives `Code(:toplevel, …)` for a text with more than one statement. The proposal of the assistant for `run_code`: it checks all statements before the first one runs, runs them in their order as one code, and gives the value of the last one.
  **The design of the first piece (2026-12-29, choices of the assistant).** The first piece runs the forms of row 1.

  ```julia
  code = parse_code("principal * rate / 12")
  run_code(code, (; principal = 1000.0, rate = 0.06))    # 5.0
  run_code(code, [:principal, :rate], Any[1000.0, 0.06])    # the same, for names that only the run knows
  ```

  - **The way of the code:** `run_code` writes the `Code` as a text with a pair of parentheses around each operation, and the compiler reads this text as a request of an instance. So there is one way into the compiler, and no second one for
    trees. The check: `parse_code` of this text gives the same tree again.
  - **The given values** stand at the start of the request as variables, such as `rate = (the second value)::Float64`. A variable of a request wins over a name of the program, so `pi = 3` holds. The type comes from the value: the
    process knows the number of its type, and the store has the name for this number. For a type that only the run made, the process gives the parts of the type.
  - **An unknown name** throws an `UndefVarError` before any part of the code runs. Julia throws it when the run comes to the name. Each other error of the checker throws a `CodeException` with the line and the message.
  - **The process keeps one open compiler.** The language has no global state, so the run process keeps it: inside of a `with`, the program calls one new function of the run process, and the scoped value then holds its value in each task until
    the process ends. This also gives the first call of a function its compiler when finished code calls new code later.
  - **The same text with the same types compiles one time.** A formula that runs again with other numbers only calls its machine code.
  - **The run process of such a program is the file `giulia` itself.** It has all names that the compiler calls. Its `main` first looks for a program behind the end of its own file, as the small run process does. So `giulia` does not get a second
    run process of about 900 KB inside it, and each other executable keeps the small one. `giulia` must not look for its own libraries in `../lib`, but an executable must. So `giulia` has a path there that no
    system has, with the same length, and the build writes the right one into the copy.
  - **The names of the compiler** get their prefix when the server makes the branch from its files. `Code`, `parse_code`, `CodeException`, `run_code` and `UndefVarError` keep their names. The numbers of the things come from their names, so the
    same file gives the same things in each store.

  The parts of the piece, each with a commit:

  - [x] `giulia` runs the program behind its own end, and the functions of `NewCode.h` belong to it. The build takes this file for a program that opens its store. `OwnStoreTest` checks the bytes. `runtime/Executable.c` needs
    no change for it.
  - [x] `Code` as a text, with the test against `parse_code`. [CodeWriter.gl](../../parser/CodeWriter.gl) has `write_code_text`. In one run, 30,076 random texts and all texts of the tests gave the same tree again. The test has 6,000 of them.
    "Giulia macro" said that no other branch builds this, and that a text is a good form for the macros too. Its branch for the simple forms brings two more heads, `:kept` and `Code(:break, Any[2])`. They need a form here
    after its land. Each tree that `parse_code` can not give throws a `CodeException`.
  - [x] `run_code` with given values, `UndefVarError`, `CodeException`, the kept compiler, and the rules for the numbers of the store. [RunCode.gl](../../parser/RunCode.gl) has the functions for a program, and
    [NewCode.gl](../../parser/NewCode.gl) the way of the machine code into the process. [RunCodeTest.jl](../../test/RunCodeTest.jl) compares 61 texts with stock Julia, checks 12 texts with an error, and runs new code after
    the compiler forgot the program and after an edit with a `collect`. What the work showed (2026-12-29, choices of the assistant):
    - *The names come in a list and not in a `Dict`,* because a program without the library has no `Dict`. The text of the request has `given_values` as the name of the list of values, or a longer name when the code has this one too.
    - *Only a given value whose name stands in the code* gets a variable. So a program can give all values that it has, and a change of the type of another value compiles nothing again.
    - *A call without a value* gives `nothing`, as in Julia, also at the end of a branch. The compiler refuses such a call as a value, so the text then has the call as a statement. `y = println(x)` stays an error.
    - *A formula needs 4 to 10 ms, and 0.1 ms when it runs again.* The first one needs 22 to 29 ms, in the small program, on a computer with other work.
    - *The limit of 50 MB is 30 MB of texts.* After 1,000 formulas in the small program, the compiler holds 13 MB, and 7.9 MB of these are texts, so it does not forget there. The program itself has 227 MB then, and 85 MB when it searches for free memory
      after each 100 formulas. So the most of it is memory that the run process keeps until its next search, which comes after 64 to 256 MB, as in each program.
    - *What it refuses:* a definition (step 4), and a type at a variable, as in `x::Int = 3`.
  - [x] The branch with the prefix on each name, and the documents. [ParserBranch.gl](../../server/ParserBranch.gl) makes the branches, and [run-code.md](../../documentation/package/parser/run-code.md) says how a program uses `run_code`.
    What the work showed (2026-12-29, choices of the assistant):
    - *There are two branches.* `giulia-parser` has the files that read a text, as before, and the new `giulia-compiler` has the whole compiler too. With one branch for both, the merge of `parse_code` alone needed 22 s in place of 5 s.
      Both take the long numbers from the same names, so a definition is the same thing in both, and a program can take both.
    - *Both branches have the prefix.* So a program with `parse_code` can also have a struct `Node` of its own now.
    - *The server compares the compilers at the build,* with the constant `COMPILER_HASH` of the branch. The program compares them again at its first new code.
    - *`--only` must name `showerror` too,* because `--with-used` takes only what a definition uses, and nothing uses the method for an `UndefVarError`. The message for a missing `run_code` has the whole command.
    - *The merge of the compiler needs 11 s,* and the build of a small program 14 s. The program has 4,316 functions and 5.2 MB. A quarter of the merge is the search for free memory, and the rest is the check of about 5,400 definitions.
- **The second piece: functions as values (2026-12-29, choices of the assistant).** With the library in the program, it runs the forms of the rows 2, 3 and 4, and a tuple of row 5.

  - [x] *A given value is a variable of the request,* as a variable of an instance is, so it has its exact type, also when this is the type of a closure. `make_boxed_request_text` is the second form of a request: each argument comes as the
    address of a value with the number of its type before it, and the code of the request takes it out of its box. So the text needs no line for a variable any more, and the open point about a closure that gives no value is solved
    for each function that the code gets by its name.
  - [x] *A missing form is an exception:* a call through a list, such as `cell.compute(3)` with a function without a value, must not end the program with the unsaved work of the person. The branch first had a rule of its own for this, which gave an `ErrorException` after the first new code. Since
    2026-12-30 `main` has [decision 317](../../documentation/design/architecture-decisions.md) of the owner for each executable, and a program with new code is one. So the rule of the branch is gone, and the exception is a `MissingFormError`.
  - [x] *A value that nothing uses* gets a variable, because the language refuses it and Julia does not.
  - [x] *The hook and the stop:* `run_code(code, names; hook)`. The program calls `hook()` at a check about each 10 ms, and an exception of the hook stops the code. The hook throws, and it does not give `true`, because a function
    that only draws then needs no `return`. The stop goes to the task that runs the code, and Ctrl-C goes to the first task. A thread asks for the checks and not a signal of a timer, because a signal ends each wait of a C library.
    The code counts the word of the check down without a lock, so it can overwrite a request, and in an empty loop it often does. So the thread asks again each millisecond. In a trial, the longest pause between two calls was 23 ms, and it was
    50 ms with one request for each 10 ms. A loop without an end stopped less than 0.1 ms after the hook threw. A loop of 0.46 s in a finished function has the same time as finished code, with and without a hook.
  - [x] *The random texts:* [probe/new-code-texts](../../probe/new-code-texts/run.sh) makes texts with types that fit: expressions, closures, loops, conditions, `try` and lists. For 1,000 of 1,000 texts, new code and finished code give the
    same, and 170 of these results are exceptions with the same text. Three more seeds gave the same in all of their 3,000 texts. Stock Julia gives the same for 3,981 of the 4,000 texts. The other 19 have an empty list from a rule, whose
    type differs from Julia by decision 288, in finished code too. A text needs 8.6 ms on average.
  - [x] *A given value wins over a name of the language,* such as `println`, `show` and `sleep`. The code tool of the editor catches in this way what new code prints, and its `sleep` ends at a stop. The compiler looks for these names before
    it looks for a variable, so the text of the request has another name for such a value, and a message of the compiler gets the first name back.
  - [x] *The short forms* of the parser: `list[f(x)] += 1`, `a < f(x) < b` and a `break` out of `for i in a, j in b`. [CodeWriter.gl](../../parser/CodeWriter.gl) writes them as short forms again, because only a short form gives a tree with a
    value that runs one time.
  - [x] *One set of rules.* The owner said on 2026-12-30: "Giulia is one language with one set of rules, there should be no magic return here and there, the compiler compiles programs with the rules. It's only the Julia back and forth conversion that has return
    insertion/removal rules". And: "The rules of return in Giulia is simple, ignore Julia for the implementation of the parser and the macro and the compiler. Make it simple and straightforward. The conversion to and from Julia is a different problem and it needs the rules for
    return handling."
    - `parse_code` gives the tree of the compiler, so `x -> x` has the block of `function (x) return x end`. The writer of the text and `run_code` know no other form. New code with `x -> (y = 2x; y + 1)` then has its value, as finished code has it.
    - The rules for the form of Julia stand in [WrittenCode.gl](../../parser/WrittenCode.gl), to it, and in [JuliaCode.gl](../../parser/JuliaCode.gl), from it. No other file has a rule for it.
    - `run_code` can not find the form of a tree by itself: `(x, y) -> f(x)` of Julia and `(x, y) -> begin f(x) end` of the language have one tree. So the program that has a tree of Julia says it: `run_code(convert_julia_code(tree), names)`. The names and the two files are
      choices of the assistant.
    - Tested in stock Julia on 2026-12-30. Of 12,406 texts, each one in the language gave its tree again through the text of the writer. Of 8,406 texts, `convert_julia_code` of the tree of `Meta.parseall` gave the tree of `parse_code` except for the `return` before
      a last value, and it refused two that are in the language: the name `÷` in `function Base.:(÷)(a, b) end`, and a long `function` in the `begin` block of a local `f(x) = begin … end`, which the parser refuses itself.
    - Tested in a program on 2026-12-30: RunCodeTest passed with 222 checks. `x -> (y = 2x; double(y))` gives 8 for 2 in the language and from a tree of Julia.
  - [x] *The trees of the parser of Julia:* a formula of the editor is such a tree, and `convert_julia_code` gives its code. In a tree of Julia, `a + b + c` is one call, a chain has the head `:comparison`, `x -> x^2` has no list of arguments, and a function gives the
    value of its last statement. `parse_written_code` gives the same form in a program, and its comments are no code. Before the conversion had a function of its own, the random texts of the probe ran in both
    forms: on 2026-12-29, 1,000 texts with the seed 5 gave the same in new code, in new code from `parse_written_code` and in finished code. 7 of them differ from stock Julia, each one with an empty list from a rule (decision 288).
  - [x] *The default value of a closure* (fault 325) did not see a given value: with `count = 3`, `((x; size = count) -> x + size)(1)` took the function `count` of the program. It is a fault of each request, so a request in an instance has it too.
    `mark_used_variables!` in [Request.gl](../../compiler/Request.gl) reads the tree directly from the parser, where an argument with a default value does not have its final form yet. So it did not see the default value of a keyword, and none of an argument either:
    `((x, y = count) -> x + y)(1)`. The repair gives each argument its final form with `read_argument` first.
    - An instance with the code of `main` showed the fault on 2026-12-29: an error for a variable with a name of its own, and a wrong value with no message for a variable with the name of a constant or a function of the program. With the repair, 18 of 18
      requests take the variable, and stock Julia gives the same values.
    - The cases stand in [RequestTest.gl](../../test/RequestTest.gl), [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl) and [RunCodeTest.jl](../../test/RunCodeTest.jl), and they pass.
    - The owner said "Yes, land together" on 2026-12-29 to the question "May the repair of fault 325 also cover the default value of an argument, and land on `main` of Giulia with a push, together with steps 1 to 3 of `new-code-in-a-program`, when all tests
      pass?"
  - [x] *The forms of `language-joined`,* written on 2026-12-30 at the merge of `main`, and tested in a program by [RunCodeTest.jl](../../test/RunCodeTest.jl): `a ? b : c`, `(a; b)`, `let`, `local`, an assignment as a value, and a list from a rule without brackets. `CodeWriter.gl` writes them, and `run_code` gives the value of a
    `let` and of a `local` in it. A function in a `let` is a local one, so `run_code` takes it.
  - [x] *A new value goes into finished code,* repaired on 2026-12-31. The build leaves out each method for a type that the program can not make. New code can make such a type, for example a range, and then `string(value)` of the finished
    program ended the process with "internal error: this file has no code for a method that the program selected". The coordinator said on 2026-12-30: "A program must not end because of the value of a formula." The repair has three parts:
    - **The first new code gives each empty place of the table an entry that waits for its first call** (`add_missing_entries` in [NewCode.h](../../runtime/NewCode.h)). The idea is from the branch `program-changes-edit`. It is the way of
      [section 6.1](#61-a-function-gets-its-machine-code-at-its-first-call), and the code comes from the store by the number of the slot.
    - **The names.** `make_added_names` gives each new slot the names of its fields and the text of its calls. The build gives them to all slots of a program with new code (`make_build_parts!`). Without them, the text of a `MethodError` ended the process.
    - **1 GB of machine code of new code** is now an exception, and before it ended the process. No test makes so much code.
    - A program without new code keeps its bytes: the small run process is the same file before and after the repair. The calls of finished code have the same time before and after the first new code: 258 to 263 ms for 60 million open calls.
    - [NewValueTest.jl](../../test/NewValueTest.jl) shows, compares and hashes such values in finished code.
  - **What Giulia itself does not have.** Finished code has the same limits, and other plans close them:

    | Example | What is missing |
    | --- | --- |
    | `V .* A` | an operator with a point |
    | `a ⊻ b` | the operator |
    | `map(f, [1, 2])` | a method of `map` for a `Vector` |
    | `Base.current_task()` | this name with its module. `current_task()` works. |
    | `(x; count = count) -> x + count` | a default value with the name of its own argument. Giulia says that the argument needs another name. |
    | `[]` | a list without a type of its elements. This is a gap: `Any[]` works. |
    | `Row((size = 2,))` with the given type `Row = @NamedTuple{size::Int}` | a call of a type of named tuples that only the run knows. It throws a `MissingFormError`, and Julia gives `(size = 2,)`. A given type works in the text of a type, as in `x::Row` (2026-12-31). |
    | `var"x y"(1)` | a name of this form as the function of a call |
    | `y = x > 3 ? x : return 0` | a `return` in the middle of a value. A `return` as a statement of the code, such as `x > 3 && return x`, ends the code and gives its value (2026-12-31). |
    | `f = ((count, x),) -> x`, then `count = "a"` | the names of an argument that is taken apart do not hide a given value, so its variable keeps its type in this text. |
    | `list[end] += 1` as the last statement, in a program without the library | the method of `lastindex` for the list. The value of the update needs the place outside of the brackets. `list[end]` works without it. |
    | `exp(1.0)`, `tan(1.0)`, `factorial(5)` | the library has none of these functions. New code calls only the functions that the program has. |
**The land of steps 1 to 3.** The owner said "Yes" on 2026-12-29 at 21:25 to the question "Do you agree that steps 1 to 3 of new code in a program land on `main` of Giulia with a push, after the six language branches and under the same
conditions as the other branches?" The conditions:

1. All tests pass, and the random comparisons show no difference that is not known.
2. No measure is more than 2 % worse than its record on `main`.
3. The branch refuses no correct program that `main` takes.
4. A program without new code does not grow: it has the same bytes, or a reason for each byte.
5. The coordinator reads the last commit before the land.

In the night of 2026-12-31, the owner said: "I approve all landings and repairs during the night." And: "Typical losses which are acceptable but a bit higher can go in." So in this night, a measure can be up to 5 % worse when the
record names the reason. The other conditions stay. The seven records of this land are the values of the exact run on 48fd36f09. The land has five more lines in `compiler/SelectionCode.gl`, which came after this run, so the next exact run on `main` checks them. The branches `types-and-invoke` and `open-field-names` stand in this branch, and the three land together.

If one of them does not hold, the land goes back to the owner with the numbers. Step 4 and the land of step 6 in the editor need a word of their own.

**Changes by hand at the next merge of `main`.** The trial merge stands on the local branch `new-code-merge-trial`, and the merge of a newer `main` goes into it.

- [x] *The numbers of the queries* in [Store.gl](../../server/Store.gl). The merge of `main` ff4b2870d (2026-12-30) has `definition-versions` with 140 to 144. So `QUERY_LAST_BUILD`, `QUERY_ADD_BUILD`, `QUERY_LAST_BUILDS`, `QUERY_SLOT_NAME` and `QUERY_COMPILER_HASH`
  have 145 to 149, and `QUERY_COUNT` is 149. The branch `program-changes-edit` has 150 and 151. Git shows no conflict for two queries with one number, and they are a fault without a message. This command must print nothing after each merge:
  `grep -o '^const QUERY_[A-Z_]* = [0-9]*' server/Store.gl | grep -v 'QUERY_COUNT ' | awk '{print $4}' | sort | uniq -d`.
- [x] *The lists of the files.* `parser/compiler-groups`, `test/server-groups` and `test/program-groups` name each file of `server/groups` in the same order. The merge of 2026-12-30 added `server/Version.gl` and `server/VersionAnswer.gl` to the first one. Compare the
  lists after each merge: git shows no conflict for a file that only `parser/compiler-groups` misses.
- [x] *The old numbers of the functions.* Delete `build/slots` and build the server again before the exact run (2026-12-31).
- [x] *A full stack in new code* costs a program without new code 32 bytes in `throw_full_stack`. They go into an empty place, so its run process has 449,240 bytes as before (2026-12-30).
- [x] *Measure again,* on 38dd7b311 against `main` at c7fc21c80 (2026-12-31). This commit has `types-and-invoke` and `open-field-names` too, so the numbers are those of the three together.
  - A program without new code keeps its size: 396,184 bytes for a small one, and 4,441,624 for one with the library. In its run process, the code is 1,216 bytes larger, the constant data 64 bytes smaller, and the table of
    names 350 bytes larger. These bytes go into empty places.
  - The small program that runs formulas has 5,583,378 bytes with the compiler, and 361,944 without. It has 956 kB of memory of its own at the start, and 45.8 MB after 100 formulas.
  - The parser is 1,703 definitions, or 1,711 with `parse_written_code`, and 759,680 or 800,512 bytes in an executable.
- [x] *Run by name* the seven `Server…ProgramTest` files with the near files. They pass (2026-12-31).
- [x] *Check* that a second build with copied parts has the same bytes as a build without copies. The program with the library has the same bytes in both builds (2026-12-31).

**The order from here (2026-12-29).** Step 6 for the formulas comes directly after the land of steps 1 to 3, and step 4 after it. The reason is a count of the test sets of the editor. 2,505 of 2,883 sets pass in Giulia, and 109 of the
others need new code in a program. The sort comes from the texts of the tests, and none of these sets ran.

| Sets | What they do | What closes them |
| ---: | --- | --- |
| 83 | one expression with given values: 44 formulas, 24 of the code tool of the assistant, 12 answers of a rule for references, 3 others | steps 3 and 6 |
| 1 | asks only whether a text has a syntax error | `parse_code` and step 6 |
| about 8 | a variable, a function or a type that a later text of the same session uses | step 4 |
| 4 | a new method of a finished function | nothing, they do not count: see the decision below |
| 4 | another use of new code that no step has | open, see below |
| 9 | a macro of the program refuses code | no step |

Two more sets belong to the first row and are not in the count:
- `test_code_execution`: about 24 of its parts test the code that the assistant runs, and its last part starts another Julia.
- `test_reference_rules_the_object_is_closed`: it wants an error for an answer with a name that the module does not have. It passes today only because the program stops at the `eval`, which is an error too.

The count does not show all of it: the description of the code tool tells the model to keep each object in a variable and to use it in a later call. So the variables of a session matter more to a person than two test sets say.

**Decided: the sets with a new method of a finished function do not count.** The owner said "I agree with option A" on 2026-12-29. So the decision of 2026-12-28 stays: new code does not replace a function of the running program, and it adds no
method to one. An example of what these sets do:

```julia
@eval GraphModule.make_preferred_layout_engine(::Val{:test_engine}; orthogonal) = GridEmbedding()
resolve_layout_engine(DeferredLayout(), 20)    # finished code now takes the new method
```

The reason: a search of the source of the editor found no feature that does this. The test imitates a package that loads later, and an executable has all its packages from the build. The four sets:

- `test_fruchterman_reingold_layout_a_preferred_engine_is_resolved_for_the_size_of_the_graph`
- `test_graph_projection_the_engine_a_caller_gets_when_it_names_none`
- `test_assistant_api_a_loaded_package_offers_names_to_the_assistant`
- `test_assistant_api_a_loaded_package_tells_the_model_about_its_names`

Six sets outside of the 109 have a test that does the same. The session of the converter keeps the list of all sets that do not count, and the coordinator has these names:

- `test_file_format_an_extension_that_two_formats_declare_is_an_error_that_names_both`
- `test_file_format_a_format_of_a_later_world_stops_no_search_of_an_older_world`
- `test_marker_language_nested_calls_evaluate_inside_out`
- `test_pred_file_one_read_lists_the_loaded_modules_once…`, which also makes a new type
- `test_declared_api_a_guide_root_that_an_application_gives_is_read`
- `test_widget_icon`, but only in one of its parts. The other parts need no new code.

**Rejected:**

- **The converter gives such a test a program that has the method from its build.** The test then checks the same result, and not the moment when the method arrives. The test also removes its method at its end, and a method from the build stays
  for all other tests: a second format for `.tly` makes `find_file_format` throw there too.
- **New code can add a method to a finished function.** Each open call in the file must then look for new methods, and a call whose method the compiler selected must stay correct.

**Four other sets are open.** The question to the owner spoke of about 8 sets with a new method. The reading of the tests shows that these four have none, so the decision does not cover them:

| Set | What it does |
| --- | --- |
| `test_method_keys_a_method_that_a_part_adds_later_adds_its_key` | New code makes a function with one method, and then a second method. Finished code reads the list of the methods. |
| `test_changed_parts_the_suite_keeps_the_parts_whose_file_is_reached` | New code has a `using` and functions, and finished code asks in which file each function stands. |
| `test_global_state_checker` | New code makes a module with constants and types, and finished code reads all names of the module. |
| `test_cell_struct_the_macro_needs_no_name_in_scope` | New code uses a macro of the program. |

- [ ] **Step 4: sessions with functions and types, and the types that the file does not have.** *Done when* 1,000 random sessions with functions, closures and types give the results of stock Julia, also with values that go into finished
  functions and come back. *Needs* step 3.
- [ ] **Step 5: the small store for another computer.** `build --with-store` writes it. *Done when* the editor runs all code of step 4 in a system that has only the folder of the program, and the plan has the size of the folder and the time of the
  build with and without the option. *Needs* step 2.
- [ ] **Step 6: the editor uses it.** The converter writes `run_code` in place of `eval`, and the source of the editor does not change. *Done when* the test sets that stop at `eval` pass, or the plan names the other cause of each one. *Needs* step 4,
  and `parse_code` on `main`.
  - [ ] **The formulas come first,** directly after the land of steps 1 to 3, and they need no step 4. The first place is `_run_formula_code`, which runs a `let` with the values of other formulas. The agreement of 2026-12-29 with the session that owns
    the converter:
    - The new text of `_run_formula_code` and the function that makes a `Code` from an `Expr` stand in a file of replacements of their own. Only the rules with the compiler name this file, because the kernel and the platform have no formula.
    - The rules with the compiler are a second value beside the rules without it. They take `run_code` and the parser from the one branch `giulia-compiler`, because two branches give a program two copies of the parser. Each test set belongs to one of the
      two programs, so the count stays right.
    - The converter works with a fixed commit of Giulia, which must have `run_code`.
    - Whether the normal executable has the compiler is a question for the owner. Before it: the size of the file, the memory and the time of the start, with and without the compiler, and the time of the first formula.
    - Only the test sets that run a formula move to the program with the compiler. Those that only read or print a formula stay with the program that has only the parser, because the program of a person has only the parser too. The report gives the count of
      the sets of both programs.
    - The test of the way from an `Expr` to a `Code`: each formula of the test texts goes through this function and through its inverse, and gives the same `Code`.
    - A formula can call only the functions that the program has. The notation of the editor names 23 functions (`_NOTATION_FUNCTIONS` in `MathToJulia.jl`). A search in the sources on 2026-12-29 found 14 of them in the language and the library:
      `log`, `log10`, `sqrt`, `cbrt`, `sin`, `cos`, `atan`, `abs`, `sign`, `floor`, `ceil`, `round`, `min` and `max`. The functions of the converter have `exp`. No place has `tan`, `asin`, `acos`, `sinh`, `cosh`, `tanh`, `log2` and `factorial`.
      The program must also keep each of the 23 functions, because no finished code calls some of them. *Done when* a formula with each of the 23 names gives the value of stock Julia.
  - [ ] **The answers of a rule for references** come after the formulas: `_evaluate_answer` in `ReferenceRules.jl` runs one expression with the values that the pattern found. In the source of the editor no rule uses it now, so only the tests need it.
  - [ ] **The filter over the columns of a data frame** is a step of its own after the formulas. It evaluates a function, and its code names a function of the editor, which must be a given value.

- [ ] **Later: the tests of new code are tests in Giulia.** `RunCodeTest.jl` and `NewValueTest.jl` are in Julia. The server of a test in Giulia has no branch `giulia-compiler` and no hash of its compiler, and a test can use 1 second of processor time,
  where the merge and the build of a program with the compiler need about 25 seconds. The way: a prepared store that has the branch and the machine code of such a program, for all tests of new code. The texts of both files can then move without a
  change. This step waits for a word.
- [ ] **Later: `compare_readers` stands one time.** The test has it in `test/LanguageComparison.jl`, and the comparison has it in `comparison/ReaderComparison.jl`. A change of the first one did not reach
  the second one, and only the comparison `reader` showed it. One of the two must use the other. A choice of the assistant: only the step that asks the compiler stays apart.
- [ ] **Later: the message about code that never runs names the text of the person.** A `try` whose two blocks end with `return`, or an `error` in place of one, never continues. A last value behind it, such as
  `"behind"`, is refused, which is right. But the message names `given_values[1] = nothing`, a statement that the program wrote. It must name `"behind"`, as the message behind a plain `return` does.

Steps 5 and 6 can go in any order.

## 9. Rejected

- **An interpreter beside the compiler.** The owner first wanted both, and then decided against it. The compiler knows 63 kinds of expressions, and an interpreter is a second version of each one, for each new feature too. Compiled code can call the
  hook as well, also inside of a finished function, which an interpreter can not do. **What we lose:** a program without LLVM and without a store can not run new code. If such a program is
  needed, this is a plan of its own.
- **A compile in a second process.** It keeps the compiler out of the memory of the program, but the owner wants the compiler in the program.
- **The store inside of the executable.** The file of the editor would have about 250 MB in place of 80 MB, and a running program can not change its own file.
- **Only the functions that a program names.** A program would repeat what the file has already.
- **A time limit for new code.** Long work that is correct would stop too.

## 10. The earlier decisions

| Decision | What this plan does with it |
|---|---|
| [37](../../documentation/design/architecture-decisions.md#37-the-code-of-a-request-runs-in-the-instance-and-a-copy-is-the-backup): the code of a request runs in the instance | fits. An executable has no copy as a backup. |
| [59](../../documentation/design/architecture-decisions.md#59-a-thread-stops-at-a-check): a thread stops at a check | fits. The hook uses the same places. |
| [67](../../documentation/design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests): the same form of code as the tests | fits. It makes new code possible. |
| [99](../../documentation/design/architecture-decisions.md#99-an-executable-carries-only-the-code-of-a-run): an executable carries only the code of a run | changes for a program that calls `run_code`: it carries the compiler and the names that the compiler calls. |
| [188](../../documentation/design/architecture-decisions.md#188-a-method-with-type-parameters-has-one-general-code-for-the-types-that-only-the-run-knows): only a run whose program never changes makes a type | changes: also a run whose program only grows. |
| [A program becomes an executable](a-program-becomes-an-executable.md): "So an executable never needs the compiler." | changes for a program that calls `run_code`. |
| 2026-12-26, about code of an assistant: the server compiles, the editor runs the code, and an interpreter comes later | changes: the compiler is in the editor, and no server is needed. |

## 11. What Julia does

| | Julia | This plan |
|---|---|---|
| The compiler | in each process, with LLVM | only in a program that calls `run_code` |
| The program that new code sees | the module, in memory | the store, read when needed |
| The types | checked while the code runs | checked before the code runs |
| A new method of a finished function | finished calls see it at the next call from the outside | not in this plan |
| A loop without an end | can not stop | stops at a check |
| A type that changes | since 1.12, a new type with the same name | the same |

## 12. What is checked, and what is not

- **Read in the code:** the table, the load of the code of an executable and of an instance, the checks and the stop, the reads of the store at the first use, and the parts of the file of an executable.
- **Measured, by a read of a finished store:** the sizes of [section 4.3](#43-how-do-the-file-and-the-store-prove-that-they-fit) and the equal names.
- **Tried with a small program (step 1):** the numbers of the types ([section 6](#6-the-main-risk-the-types-that-the-run-makes)), machine code at the first call, a compile that fails and a stop
  ([section 6.1](#61-a-function-gets-its-machine-code-at-its-first-call)), and the memory of 1,000 formulas ([section 7](#7-the-memory-of-the-compiler)).
- **Tried with the JSON editor (step 1):** the size, the start, a key, a draw, and the time and the memory of 1,000 formulas.
- **Tried with the whole editor (step 1):** the same, and five texts of an agent, without a window on the screen.
- **Only assumed:** the size of the small store, and that a function of the program can run at a check. Step 5 looks at the size.
- **Not possible yet:** only an executable of `giulia build` runs new code. `giulia test`, `giulia run` and `giulia evaluate` refuse it with an exception, because `run_code` finds the store in the file of the executable. For `giulia test`, two questions
  are open, and they are for the owner: is the program already in the store when an edit runs its tests, and how does the store keep the result of such a test?

## 13. Later: the machine code of new code stays in the store

The store keeps the machine code of a function under a key that comes from the content: the text of the function, what it uses, and the settings of the compiler. A formula of yesterday has the same key today. So the
program can find its machine code in the store, as the server does for each other function, and no second kind of file is necessary. The owner wants this on the long run.

**All code in the store is immutable,** and this makes the later work small. The code under a key never changes, so it can not get old. A change of a formula makes a new key and no edit of the old code. Two programs that write the same formula write
the same bytes under the same key, so there is nothing to merge. A write that does not arrive costs only one more compile.

It is not a step of this plan, because the program then also writes the store. These questions stay:

- **Who writes?** Only one process can write the database at one time. The editor must not wait for a large edit of an agent. A way: the program writes after the code ran, and only when the store is free.
- **What if the program can not write?** The small store of a program in a folder of the system is only for reading. The code then stays in memory, as in this plan.
- **How long does the code stay?** `collect` must know which new code somebody still uses. A way: a session is a branch of the store, and the code goes away with the branch.
- **Is it necessary?** Step 1 measures the time for 100 formulas. When all of them need less than 1 s, this work can wait.

**What this plan does for it now:** the compiler of a program computes the same keys as the server. So the later work adds only the write, and it changes no code of the steps above.
