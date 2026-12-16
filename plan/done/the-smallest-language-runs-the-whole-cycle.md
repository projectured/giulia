# The smallest language runs the whole cycle

> **Status (2026-12-16):** approved by the owner, and complete. All eight steps are done. The proof found no
> difference, and each limit of section 10 holds.

## 1. The goal

Giulia is a programming language, a compiler and an environment for programs that agents write and
people only read. The long-term goal is that it runs the projectured editor and the omnet IDE.

This plan builds the first prototype. It answers one question:

**Can many agents edit, compile, test and update one program, so that each edit costs only what it
reaches, and so that the agents share the rest?**

The prototype uses the smallest language that can show this. The language grows later, one feature
at a time, and the same measures run again after each feature.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | Agents read and write code. People only read it. | the owner, 2026-12-16 |
| 2 | The top level holds only definitions. | the owner, 2026-12-16 |
| 3 | A definition never changes. An edit adds a new version. Versions that nobody uses are deleted. | the owner, 2026-12-16 |
| 4 | Code can live in a database in place of text files. | the owner, 2026-12-16 |
| 5 | The syntax is a subset of Julia. | the owner, 2026-12-16 |
| 6 | The compiler is in Julia, LLVM makes the machine code, the store is on disk, and a process takes updates while it runs. | a proposal of the assistant; the owner approved the plan, 2026-12-16 |
| 7 | A process runs one version of each function. | the owner, 2026-12-10, in the work on CompilerServer.jl |

Two points are open. The prototype takes the first answer of each, and this does not decide them:

- **Types.** The agent writes the types of the arguments. The compiler finds the type of the result
  and stores it. The alternative is that the agent writes both.
- **Meaning.** Each program that Giulia accepts gives the same result in stock Julia. Giulia can
  reject a Julia program, but it never gives it another meaning. The alternative is that only the
  syntax is equal.

All other choices in this plan are proposals of the assistant.

## 3. The language

| Part | In the language |
|---|---|
| definitions | `struct` with typed fields; `function` with typed arguments |
| types | `Int`, `Bool`, and structs, which can not change |
| statements | `name = value`, `if` with `elseif` and `else`, `return` |
| expressions | a number, `true`, `false`, a name, a call, `value.field`, `+ - *` and `<` on `Int`, `==` on two `Int` or two `Bool` |
| a test | a function without arguments whose name starts with `test_` and whose result is `Bool` |
| a program that runs | `make_state()` gives the first state; the system calls `advance(state)` again and again |

Functions can share a name when their argument types differ. The compiler selects the method from
the exact types. No type is abstract, so each call is known before the program runs.

The compiler rejects what is outside this table. It also rejects these programs, so that the meaning
stays that of Julia:

- A path through a function that ends without `return`.
- A variable that has two types, or that a path reads before it has a value.
- A value of another type where a type is written. Julia converts `true` to `1` for a field
  `::Int`; Giulia rejects it.
- A function that calls itself, directly or through others, when none of these functions has a
  written result type.
- A struct that holds itself.
- An integer that does not fit into 64 bits.
- A function whose returns have different types, and a test whose result is not `Bool`.
- A statement that can never run, because each path before it returns.
- A name that Julia treats in a special way: `ccall`, `cglobal`, and names of underscores only. A
  function also can not have the name `eval`, `include` or a type of Julia.
- A call of a name that is a variable in the same function.

The last three rules came with step 1. A probe defined a function, a struct, a variable and an
argument with each of the 3,902 names that Base and Core know. Only the names of the rule behaved in
another way. For example, `function Int32(x::Int)` in a module changes the type `Int32` of Julia.

There are two kinds of errors:

- **An error in the text.** The text shows it alone, such as a loop or a path without `return`. The
  whole text is refused, with each error and its line, and the program does not change.
- **An error in the program.** It depends on other definitions, such as a wrong type or a missing
  function. It belongs to one definition. The functions that do not reach it still compile, and
  their tests still run. A definition that needs the types of one with an error is *blocked* by it:
  it names that definition and has no error of its own.

Two details that follow from the table: `-5` is a number, but `-x` is not in the language, so an agent
writes `0 - x`. A struct can have no fields.

### The example

Each step uses this program:

```julia
struct State
    position::Int
    speed::Int
end

function make_state()
    return State(0, 2)
end

function wrap(position::Int)
    if position < 100
        return position
    else
        return 0
    end
end

function advance(state::State)
    return State(wrap(state.position + state.speed), state.speed)
end

function test_make_state()
    return make_state().speed == 2
end

function test_wrap()
    return wrap(100) == 0
end

function test_advance()
    return advance(State(5, 2)).position == 7
end

function test_second_step()
    return advance(make_state()).speed == 2
end
```

## 4. What the store holds

| Thing | What it is | Example |
|---|---|---|
| slot | the place of one definition in a program: a struct name, or a function name with its argument types. Each slot has a number that never changes. | `wrap(Int)` is slot 1 |
| definition | the text of one version, with its comments: those above it, and the one that ends its last line. Its name is the hash of the text. | `wrap` with `100`; `wrap` with `50` |
| program | one definition for each slot, stored as the difference from its parent program | the program above with `wrap` at `50` |
| branch | a name that points to the newest program of one agent | `main`, `agent-a` |
| code | the machine code of one function, stored one time under its key | 15 bytes for `wrap` |
| result | a test, the keys of the functions that ran, and the outcome | `test_wrap`: passed, with the keys of `test_wrap` and `wrap` |

An edit adds definitions and one program, and moves one branch. It changes nothing else, so it can
not disturb another agent.

## 5. The rule of reuse

**The key of a function is a hash of:**

1. its own content, without comments and spaces;
2. the type of its result and of each expression in it;
3. the slot of each call in it;
4. the content of each struct that one of these types is or holds;
5. the compiler, which is the hash of its source files and the versions of Julia and LLVM, and the
   kind of the processor.

The compiler puts the points 1 to 4 into one object. The key is the hash of the object, and the
object is the only input of the step that makes machine code. So the key can not forget a fact that
the machine code depends on.

**Code** is compiled only when the store has no code with the key.

**A test** runs only when the store has no fitting result. A result fits when each function that ran
for it still has the same key in the program of now.

Point 4 says "content", not "name". The first form of the rule, in the discussion before this plan,
used only the name of the result type of a call. A probe showed the fault: `test_second_step` handles
a `State`, but its text does not name it. After a new field in `State`, the first rule kept the old
code of that function. The corrected rule compiles it again.

### The cost of each edit

The probe [count-edits.jl](../../probe/count-edits.jl) gave this table on 2026-12-16. It counts in
Julia and makes no machine code. Each edit starts from the example, and all rows share one store.
**The prototype must give exactly this table.**

| | Edit | Compiles | Tests that run |
|---|---|---|---|
| 1 | first time | all 7 functions | all 4 |
| 2 | a comment | nothing | none |
| 3 | agent A: `100` becomes `50` in `wrap` | `wrap` | `test_wrap`, `test_advance`, `test_second_step` |
| 4 | agent B: `State(0, 2)` becomes `State(10, 2)` in `make_state` | `make_state` | `test_make_state`, `test_second_step` |
| 5 | merge of A and B | nothing | `test_second_step`, because only it uses both edits |
| 6 | agent A undoes the edit | nothing | none |
| 7 | a fault: `100` becomes `5` | `wrap` | as row 3; `test_advance` fails |
| 8 | a new function without a caller | nothing | none |
| 9 | a new field in `State` | `make_state`, `advance`, `test_make_state`, `test_advance`, `test_second_step` | `test_make_state`, `test_advance`, `test_second_step` |

## 6. The machine code

Each running program has a **program table**: one address for each slot. Each function gets the table
as a hidden first argument, and it calls another function through its slot:

```
advance:   mark slot 2 as used
           load the address in slot 1 (wrap) and call it
```

This gives three things:

- **One copy for all.** The code holds no address, so its bytes are the same for each program. All
  code is in one file. Each process maps the file as shared memory, and the machine holds it once.
- **An update is one write.** A new `wrap` changes one entry of the table. No caller changes.
- **The record of a test is free of guesses.** Each function marks its slot when it starts. After
  the test, the marks show what ran.

LLVM can put constants and jump tables beside the code of a function. The compiler stores them with the
code as one block, in which each distance is fixed. It refuses code that needs an address or something
outside its block.

A process that is not written in Giulia calls a function through a small piece of code for its
signature. This code reads the arguments from memory and writes the result into memory. All functions
with the same types share it, so all tests use one.

The probe [code-chain.jl](../../probe/code-chain.jl) showed on 2026-12-16 that this chain works with
the LLVM library that Julia already loads. `wrap` is 15 bytes and `advance` is 18 bytes, with no
address in them. One compile took 0.8 to 0.9 ms (median of 500). After a change of one table entry,
the next call of `advance` used the new `wrap` and kept the state.

The price is one load and one mark for each call, and no copy of a small function into its caller. A
release build that removes this price is not part of the prototype. Step 8 measures the price.

## 7. The processes

| Process | Language | What it does |
|---|---|---|
| server, one for each machine | Julia | holds the compiler and is the only writer of the store |
| run process, one for each test request | C | maps the code file, holds its own program table, runs the code |
| client | C, the same executable as the run process | sends one command of an agent to the server and prints the answer. For `giulia run`, it is also the run process of the program |

The run process is in C for two reasons. A Julia process has much memory of its own, which would hide
the number that we want to measure. Also, it must start fast.

A run process runs each test in a copy of itself (`fork`) with a time limit. So a test that crashes
or never ends fails alone.

The server stores the definitions, programs, branches and results in one SQLite database, and the
code in one file beside it. SQLite gives safe writes and fast questions, such as "which functions
call this slot". The compiler calls the LLVM library of Julia directly, with no other package.

### An update of a running program

1. The server sends the changed table entries of the new program to the run process.
2. The run process writes them between two calls of `advance`, all at once.
3. Between two calls, the state is the only value in memory. So only its structs matter. If a struct in
   the state changed, the program refuses the update, continues with its old code, and reports this.

## 8. The commands of an agent

| Command | What it does |
|---|---|
| `giulia branch agent-a main` | makes a branch from another one |
| `giulia set agent-a` | reads definitions from the input and stores them as one edit |
| `giulia delete agent-a 'wrap(Int)'` | removes a definition from the branch |
| `giulia show agent-a ['wrap(Int)']` | prints the program as Julia text, or one definition with its result type and its callers |
| `giulia test agent-a` | gives the result of each test, and says what compiled and what ran |
| `giulia merge agent-a main` | brings the edits of one branch into another one; `-` after it reads definitions from the input, and a slot after it is removed |
| `giulia run agent-a [100]` | runs the program, which follows the branch from then on; the number is the pause between two steps in milliseconds |
| `giulia delete-branch agent-a` | removes a branch, when no program runs with it |
| `giulia collect` | deletes what no branch and no running program uses |

An answer is data in JSON, so that an agent reads it without a guess. For example, an edit that
changes a result type:

```json
{"program": 3,
 "changes": [{"slot": "wrap(Int)", "change": "changed", "result": {"old": "Int", "new": "Bool"},
              "callers": ["advance(State)", "test_wrap()"]}],
 "errors": [{"slot": "advance(State)", "line": 2, "message": "field position needs Int, wrap(Int) gives Bool"},
            {"slot": "test_wrap()", "line": 2, "message": "`==` needs two Int or two Bool, it gets Bool and Int"}],
 "blocked_count": 2}
```

`errors` holds each error of the branch, and `blocked_count` is the number of functions that can not run
because of them.

A merge compares both branches with the program that they share. If only one branch changed a slot,
its version wins. If both changed it, the merge stops and lists the slot with both versions. The agent
then repeats the merge and gives the definition that holds for each of these slots.

## 9. The steps

The number of steps is fixed. Each step ends with its tests green and one commit.

- [x] **Step 1: read and check.** The compiler parses the text with the parser of Julia, rejects what
  section 3 excludes, and finds each result type.
  *Done when* each rule of section 3 has a test, and the example gives the correct result types.
  *Done 2026-12-16*, see section 9.1.
- [x] **Step 2: the store.** Definitions, programs, branches, keys, merge.
  *Done when* the keys give the "compiles" column of section 5, and a merge finds a conflict.
  *Done 2026-12-16*, see section 9.2.
- [x] **Step 3: the machine code.** LLVM code for each function, the code file, the slots.
  *Done when* each function of the example gives the result of Julia, and the compiler refuses code
  that holds an address.
  *Done 2026-12-16*, see section 9.3.
- [x] **Step 4: the run process.** It runs tests in copies, with marks and a time limit.
  *Done when* a test that passes, one that fails, one that crashes and one that never ends each give
  the correct answer.
  *Done 2026-12-16*, see section 9.4.
- [x] **Step 5: the cycle of one agent.** The server, the client and the commands `branch`, `set`,
  `delete`, `show`, `test` and `merge`.
  *Done when* the commands give exactly the table of section 5.
  *Done 2026-12-16*, see section 9.5.
- [x] **Step 6: the update.** The command `run`, which follows a branch.
  *Done when* a program at position 60 takes the edit of row 3 and gives 0 at the next step, and the
  program refuses row 9 and continues.
  *Done 2026-12-16*, see section 9.6.
- [x] **Step 7: many agents.** Agents work at the same time. The command `collect`.
  *Done when* 16 clients edit 16 branches at the same time, each branch gives the results that it
  gives alone, and `collect` leaves the code of each running program in place.
  *Done 2026-12-16*, see section 9.7.
- [x] **Step 8: the proof and the measures.** Section 10, with a report in this plan.
  *Done 2026-12-16*, see section 9.8.

### 9.1 What step 1 gave

- **The code.** [Reader.jl](../../src/Reader.jl) makes definitions from a text.
  [Checker.jl](../../src/Checker.jl) finds the types. The parser is the one in `Base` of Julia
  (`Base.JuliaSyntax`), so the package needs no other package. It is an internal part of Julia, so a
  new version of Julia can change it.
- **The check of one function reads only what the key of section 5 holds:** its definition, the
  structs, the signature of each function that it calls, and their result types. So step 2 can store
  its answer.
- **The answer does not depend on the order of the checks.** After the first call without a result
  type, a function asks for no other result type. Without this rule, the functions that get the
  error of a circle of calls would depend on which function comes first. 2,000 random programs, each
  in 3 random orders, gave the expected answers.
- **The comparison with Julia.** Each accepted program must get the types that Julia finds.
  200,000 random changes of the example gave 8,904 accepted programs, with no difference. The tests
  hold 4,000 of these changes. The comparison ran on our build of Julia, 1.14.0-beta2, not on an
  official one. It compares types only; the results of the functions come with step 3.
- **The reader does not break.** 195,278 pieces of real Julia code, from Julia and from projectured,
  gave definitions or errors of the language, and no other exception.
- **The times,** in a program with 10,000 functions: the read of one function takes 25 to 33 µs and
  its check 2.2 to 2.4 µs. The read of the whole text takes 0.8 to 1.0 s, and the check of all
  functions 0.15 s when the checker itself is compiled.

### 9.2 What step 2 gave

- **The code.** [CompileInput.jl](../../src/CompileInput.jl) makes the object of section 5 and its key.
  [Store.jl](../../src/Store.jl) holds the definitions, the programs and the branches, and
  [Merge.jl](../../src/Merge.jl) merges two branches. [Database.jl](../../src/Database.jl) is a thin
  layer over the SQLite library, which comes from the package `SQLite_jll`.
- **The nine rows of section 5.** A test makes each edit through the store, with one set of known keys
  for all rows. The compiled functions are those that the tests of the branch reach and whose key is
  not known. All nine rows give the "compiles" column.
- **A slot has one number in the whole store,** so the same machine code fits each program of the
  store.
- **Two programs can share more than one last common program,** after merges in both directions. A
  side did not change a slot only when the slot is equal in all of them. With this rule a merge can
  ask for a resolution that a person would not need, but it does not drop an edit. A merge with only
  one common program dropped a resolution without a message, and a test shows this case.
- **The tests can fail.** Four faults in copies of the code each made a test fail: a key without the
  structs, a key without the types of the expressions, a merge with one common program, and a merge
  that does not record its second program.
- **The times,** in a program with 10,000 functions: one edit takes 7 to 8 ms, also after 1,000 more
  edits. A merge takes 37 ms. To open the store and read the program takes 355 ms.
- **Open for step 5:** the check of all 10,000 functions takes 97 ms and all keys take 92 ms. The limit
  of measure 2 is 100 ms for the whole cycle. So the server must keep the answers of the functions
  that an edit does not reach. One trap is known: two functions that begin to call each other can
  each keep an old result type, because each one finds the other unchanged. The check must find this
  circle.

### 9.3 What step 3 gave

- **The code.** [LlvmText.jl](../../src/LlvmText.jl) writes the LLVM text of a function.
  [Llvm.jl](../../src/Llvm.jl) compiles it with the LLVM library of Julia.
  [CodeBlock.jl](../../src/CodeBlock.jl) takes the block out of the object file, and
  [Code.jl](../../src/Code.jl) puts it into the code file, one time for each key.
- **The comparison with Julia.** A generator makes random programs with structs, nested `if`,
  methods and calls. 9,600 programs gave the types of Julia, and each function gave the result of
  Julia for five random calls. The tests hold 60 of these programs, and step 8 uses the generator.
- **Two faults that only this comparison found.** The example of section 3 did not show them.
  - The LLVM text did not state the layout of memory. The optimizer and the code generator then used
    different places for the fields of a struct with a `Bool` in it.
  - LLVM crashed for a call whose result is a struct without data. The released versions 20, 21 and
    23 crash too. Such a function now returns nothing in the machine code.
- **Damaged code.** A loss of power can lose code that the database already knows. So the store keeps
  the hash of each block. When the store opens, it removes each block whose bytes differ, and the
  compiler makes it again.
- **The times.** One changed function takes 1.0 ms, from its key to its code in the store (median of
  500). The first compile of 10,002 functions takes 18.7 s with one thread, and their code file has
  1,250 kB. The functions of the example take 12 to 35 bytes each.
- **Open for step 5:** `compile_functions!` takes 183 ms for 10,002 functions when the store has all the
  code. So the server must ask only for the functions that an edit reaches, as section 9.2 says. The
  first compile can use more threads, because each function is compiled alone.

### 9.4 What step 4 gave

The store will keep the result of a test and use it again. So the result must depend only on the code
of the functions that ran, and not on the machine or its load at that moment. Two choices follow:

- **The time limit counts processor time.** With a limit in clock time, a test could fail because
  other agents use the machine.
- **Each test gets a stack of one fixed size,** 8 MB, which the run process makes itself. The depth
  that a function can reach is then exactly the same with other settings of the machine.

A test has five outcomes: it *passed*, it *failed*, its *stack was full*, its *time was over*, or it
*crashed* with a signal. In this language, a program can not crash in another way than by a full stack.
So *crashed* tells the agent that the fault is in the compiler or in the machine, not in the program.

- **The code.** [TestRun.c](../../runtime/TestRun.c) runs the tests,
  [Program.c](../../runtime/Program.c) holds the code file and the table, and
  [TestRun.jl](../../src/TestRun.jl) sends the request and reads the answers. Both sides send plain
  numbers through pipes. The C compiler of the machine builds the run process, so a machine needs `cc`.
- **Some tests run at the same time,** so a test that never ends does not hold the others.
- **The marks of a test that did not end are known too,** because the test writes them into memory that
  it shares with the run process.
- **A function with a large frame touches each page of it.** Without this rule, a full stack can jump
  over the page that marks its end, into other memory. A copy of the code without the rule gave a
  wrong outcome for 70 of 100 tests.
- **The tests can fail.** Seven faults in copies of the code each made a test fail or never end: no rule
  for large frames, a limit in clock time, the settings of signals taken from the parent process, no
  detection of a full stack, the stack of the machine, marks that are not shared, and marks that
  stay from the test before.
- **The times** are medians, seen from the compiler, with the start of the process. The four tests of
  the example take 0.5 ms. 5,000 tests of a program with 10,000 functions take 275 ms with 8 tests at the
  same time, and 561 ms with one.
- **Open for step 5:**
  - The store must keep only the outcomes *passed*, *failed* and *stack full*. The other two also
    depend on the speed of the machine, or on a system that stops a process when memory is low.
  - A result also depends on the run process, for example on the size of the stack. So the stored
    result needs the hash of its source files.
  - The compiler must send only the functions that the tests reach. The same three tests take 0.7 ms with 6
    functions in the request, and 30 ms with 10,000. The time goes into the questions to the
    database for the slot numbers.

### 9.5 What step 5 gave

- **The table.** A test starts a real server and sends the real commands. They give each of the nine rows of
  section 5, and the row 7 fails as it must.
- **The server keeps the program of each branch in memory,** with the check and the key of each
  function and the results of its tests. The store has all of this too, so a new server gives the same
  answers. After a fault in the server, it forgets its memory and reads the store again.
- **After an edit, the server visits each function, but it checks again only what the edit can reach.** A
  function keeps its check and its key when its text is the same, no name in its text changed its
  meaning, each function that it calls has the same result type, and no struct of these types changed.
  The visit goes in the order of the last check, callees first. So two functions that begin to call each
  other can not both keep an old answer. This is another way than the one of
  [check-from-edit.jl](../../probe/check-from-edit.jl). It is shorter, but its time grows with the
  program: 6 ms for 10,000 functions.
- **200,000 random edits** of small programs kept 1.5 million checks, and all were equal to new ones. The
  tests hold 5,000 of these edits. Copies of the code without one of the seven conditions each gave a
  difference.
- **A test keeps its result** when each function that ran has the same key. The store finds the result by
  the slots that ran and a hash of their keys. It keeps only *passed* and *failed*. Section 9.4 also
  named *stack full*, but the function that could not start has no mark, so the record would miss it.
- **10,000 random edits and merges** in 20 programs with three branches each kept 222,970 test results and
  ran 10,671 tests. An empty store gave the same outcomes and the same functions that ran, each time.
  3,754 results changed after an edit. The tests hold 150 of these edits.
- **The command lies in the folder of the store,** and it finds the server through its own place. So no
  setting is necessary.
- **`show` gives a text that `set` reads to the same program.** For this, a comment below the last
  definition is an error now, because it belongs to no definition.
- **The start of the server** took 4.4 s, because Julia compiled the server in each new process. Now Julia
  compiles it with the package, and the start takes 0.3 s.
- **The tests take 10 to 14 s.** They took 47 s before the owner asked for shorter ones on 2026-12-16. The long
  comparisons now run by hand, and step 8 makes a script for them.
- **The tests of Julia do not help yet.** The owner proposed to use simple programs from them. The
  reader accepts 299 of the 8,783 functions and structs in the two test folders of Julia 1.14. Most of these
  are structs, and the functions are as small as `return 1`. The others need short functions `f(x) = …`,
  type parameters, loops, texts or arrays. The next plan adds most of these, and then this count must be
  made again.

The times are medians of 100 edits of `wrap`, through the real commands, while other work used about a
quarter of the processors:

| Program | `set` | `test` | Both | Limit of section 10 |
|---|---|---|---|---|
| the example | 0.5 ms | 2.6 ms | 3.2 ms | 50 ms |
| 10,000 functions, none calls `wrap` | 7.9 ms | 3.7 ms | 11.6 ms | 100 ms |
| 10,000 functions, all others reach `wrap` | 11.2 ms | 4.5 ms | 15.5 ms | 100 ms |

Open:

- The server uses 189 MB of memory for the example and 283 to 304 MB for 10,000 functions. Most of it is
  Julia and LLVM. The next plan replaces this server.
- The server answers one request at a time. Step 7 changes this.
- One thread makes the machine code: the first compile of 2,000 functions takes 2.1 s.

### 9.6 What step 6 gave

- **The process of the command runs the program.** The plan had a run process that the server starts. But the client
  is the same executable, so it can do this work itself. An agent then stops a program, reads its output and
  sees its crash as with each other command. [ProgramRun.c](../../runtime/ProgramRun.c) runs the steps, and
  [ProgramRun.jl](../../src/ProgramRun.jl) makes what the server sends.
- **The check of the state is stricter than the plan.** The plan compared the layout in memory. Two fields that
  change their places have the same layout, and the program would then take a speed for a position. Now the names,
  the fields and the types of each struct in the state must be the same.
- **A step that calls too deep or never ends does not end the program.** The state before the step is still correct,
  because a function changes no data. The program waits for an edit that changes its code, and does the same
  step again. This was not in the plan.
- **One rule for a test and a step.** [Call.c](../../runtime/Call.c) has the stack and the time limit for both.
- **An edit of one agent changes no program that follows another branch.** A test runs two programs at the same time.
- **The comparison with Julia.** Random programs ran while random edits came. The programs took 4,504 edits and
  refused 6,828, as they must. All 211,594 steps were equal to those of Julia. The tests hold two of these programs
  with 40 edits each.
- **The tests can fail.** Fourteen of fifteen faults in copies of the code make a test fail or never end: for example no check of
  the state, an old record of what the table holds, and a table that loses its entries when it grows. Two of
  them were not found at first, and the tests are now stricter. The last one, a timer that stays after a call, has
  no effect that a test can see.
- **The times,** with a program of three functions, while other work used the machine. They are medians of 100 edits:
  - From the start of `set` to the new code in the program: 1.3 to 1.4 ms.
  - The program has 0.15 MB of memory of its own. Measure 3 of section 10 allows 1 MB.
  - At full speed it does a million steps per second, with a line for each.
- **The tests** take 15 to 19 s. Those of step 5 took 18 s at about the same load of the machine. The test code now runs
  without the optimizer of Julia, which saves 8 s. The C program is built again only when its sources changed.
- **Open for step 7:**
  - The server makes the code for a program that runs after it answered the edit. An edit of 300 functions then holds
    the next request for 0.7 s.
  - `collect` must know the code that each program uses. The server has this in `ProgramRun`. A program stops when
    its server stops, but this takes until the end of its step, and a new server can start before.

### 9.7 What step 7 gave

- **One server process, and a task for each request.** One lock guards the store. An edit in a program of 10,000
  functions holds it for 0.15 ms. The check of a program, the machine code and the tests run without it.
- **The machine code is made on all processors.** LLVM gives the same bytes with each number of threads. Two requests
  that need the same code at the same time make it once. The probe [compile-threads.jl](../../probe/compile-threads.jl)
  made the code of 3,005 functions on a machine with 32 hardware threads, while other work used it: 4.1 s with one
  thread, 1.0 s with 4, 0.52 s with 8, and 0.19 s with 32.
- **A fault in the speed of step 5 is gone.** The answer to an edit of many functions looked at each function for each
  changed one. The first edit with 10,000 functions took 5 to 7 s, and now it takes 0.6 to 0.9 s.
- **`collect` keeps no history.** It keeps the program of each branch and the programs from which a merge can start.
  This needs a way to end a branch, so the command `delete-branch` is new. It was not in the plan.
- **The code of a process that runs is safe.** A program that runs answers each change of its table, and only then its
  old code can go. New code goes into the free places, so the code file does not grow: after 6,400 edits by 16 agents,
  with a `collect` after each 800, it had 51 kB as after the first 800, and the server had 280 MB as before.
- **A new server waits for the programs of the old one.** Each process has a shared lock of the code file.
- **The store has another form,** with the table `origins`. A server refuses a store of step 6 and says why.
- **The comparisons.** None of them found a difference:
  - 60 rounds in which 16 agents work at the same time, with `collect` all the time. The 23,040 answers are those that
    each agent gets alone.
  - 60 programs that run while another agent deletes old code and makes new code. All 64,394 steps are those of Julia.
  - 18,000 random commands, sent also to a server that never deletes. The first server deleted 7,412 programs. Merges
    had 615 conflicts, the same in both.
- **The tests can fail.** They found 28 of 29 faults in copies of the code: for example code that goes before the
  program answered, a missing lock, a merge base that `collect` deletes, and places in the code file that overlap. Two
  were not found at first and have tests now. The last one, a missing lock of the results of one branch in memory,
  needs two requests in the same microseconds.
- **The times of a cycle,** which is `set` of one function and then `test`, with other work on the machine:

  | | the example | 10,000 functions |
  |---|---|---|
  | one agent, median of 50 | 4.8 ms | 19 ms |
  | 16 agents at the same time, median of 320 | 12 ms | 30 ms |
  | one agent, while another one compiles 20,000 functions in 1.2 s, median | 21 to 28 ms | not measured |
  | `collect` after 400 edits, 18 branches | 0.05 s | 0.42 s |

  The first `test` of a program with 10,000 functions takes 0.7 s with all processors, and 9.7 s with one.

- **The tests** take 23 s, and those of step 6 took 15 to 19 s. The new ones start real servers.
- **The new compiler** of [the second plan](../pending/the-compiler-compiles-itself.md) passes all these tests too. It marks which of
  its functions run, and these marks are in one place. So it does the work of one task at a time, and only LLVM uses all
  processors. The server of step 6 of that plan must give each task its own marks.
- **Open:** two requests that test the same new program at the same time both run its tests. Nobody calls `collect` but
  an agent.

### 9.8 What step 8 gave

**The answer to the question of section 1 is yes, for this small language.** 16 agents can edit, compile, test and
update programs at the same time, each edit costs only what it reaches, and the agents share the rest.

**The proof.** After each of 10,000 random edits, the three systems gave the same outcome for each test, and the same
functions ran. [ProofTest.jl](../../test/ProofTest.jl) does this:

- Each of the 100 rounds starts with a random program and has three branches. The edits change bodies, types of
  arguments and results, fields of structs and comments. They add and delete definitions, take old texts back, and make
  errors. Merges with conflicts, `collect` and new starts of the server come between them.
- The second system is a server with an empty store for each edit. The third one is stock Julia, which also records the
  functions that ran.

| What happened in the 10,000 edits | Count |
|---|---|
| outcomes that the three systems gave | 285,403 |
| of these: passed, failed, no end | 193,525, 91,029, 849 |
| outcomes that the server kept, and tests that it ran | 234,889, 50,514 |
| outcomes that an edit changed | 10,290 |
| tests that an error blocked | 57,524 |
| functions that the server compiled | 25,849 |
| merges, and new starts of the server | 1,581, 206 |
| **differences** | **0** |

- **2,000 more edits with the new compiler** of [the second plan](../pending/the-compiler-compiles-itself.md) gave no
  difference too.
- **A test that has no end** is compared only by this fact. Where it stops depends on the stack and on the time, and
  these are not the same in Julia.
- **The proof can fail.** 17 copies of the code each had one fault, for example a key that forgets a type, a check that
  an edit does not reach, a function without its mark, and `<=` in place of `<` in the machine code. 500 edits found 14
  of them. Two of the other three change nothing, because the key has the same fact in another place. The last one needs a
  struct that gets the name of a function, and these edits do not make one. Another test finds this fault:
  [CheckedProgramTest.jl](../../test/CheckedProgramTest.jl).
- **It does not prove everything.** The edits come from a generator, so a fault in a case that it never makes stays
  hidden. The programs are small: about 12 functions and 34 tests.

**The measures.** [run-measures.jl](../../test/run-measures.jl) uses a real server and the real commands, on a machine
with 32 hardware threads, while other work used about half of them. The table of section 10 has the results.

- **Measure 2** has three programs of 10,000 functions. In each one, the edit compiles only `wrap` and runs the same
  three tests as in the example. The slowest one takes 53 ms, because two of the three tests run all 10,000 functions.
- **Measures 3 and 4** use 16 processes of `giulia run`. The code file of the program has 625 kB, and it is in memory
  one time. A process has 0.12 MB alone for the example and 0.20 MB for 10,000 functions. The table and the marks need 9
  bytes for each function.
- **Measure 5** comes from [table-call.jl](../../probe/table-call.jl). It gives the time for one call with the work of
  the function, in ns, the best of 15 runs:

  | | one function that calls itself | with three small functions | a chain of 10,000 functions |
  |---|---|---|---|
  | through the table, with marks (the prototype) | 0.93 | 0.85 | 16.0 |
  | through the table, no marks | 0.94 | 0.85 | 15.8 |
  | direct, with marks | 0.90 | 0.84 | 14.1 |
  | direct, no marks | 0.90 | 0.83 | 12.9 |
  | direct, and LLVM can join the functions | 0.57 | 0.19 | 0.0 |
  | Julia | 0.93 | 0.31 | 0.07 |

  In code that runs often, the table and the mark together cost 0.02 to 0.03 ns for a call. When each call goes to
  another function, they cost 3 ns. The large loss is another one: LLVM can not copy a small function into its callers.
  Then the second program takes 2.7 times the time of Julia. The second plan changes this.

**The tests** take 23 to 25 s, as after step 7. The long comparisons have a script now:
[run-long-comparisons.jl](../../test/run-long-comparisons.jl). It needs 2 minutes for the 10,000 edits of the proof with 6 processes.

## 10. The proof and the measures

**The proof.** A generator makes random programs and random edits. After each edit, three outcomes
must be equal:

1. the test results of the incremental system;
2. the test results of a system with an empty store;
3. the test results of stock Julia.

The run uses 10,000 edits. One difference stops the plan until its cause is known. This check is the
most important one, because kept code that is wrong is the main danger of such a system.

**The measures.** The limits are proposals of the assistant. Nobody measured them.

| | Measure | Limit | Result of step 8 |
|---|---|---|---|
| 1 | time from the edit of row 3 to its test results, with the server open, median of 100 | 50 ms | 4.1 ms |
| 2 | the same in a program with 10,000 functions | 100 ms, and the same functions compile | 12 to 53 ms, and only `wrap` compiles |
| 3 | memory that one more run process has alone, in the program with 10,000 functions | 1 MB | 0.2 MB |
| 4 | copies of the machine code in memory with 16 run processes | 1 | 1 |
| 5 | time for a call through the table with its mark, against a direct call | no limit, a report | 0.93 ns against 0.90 ns in code that runs often; 16 ns against 13 ns when each call goes to another one of 10,000 functions |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 11. What comes after the prototype

These features are not in the prototype, and the editor needs each of them. Each one puts a new
question to the rule of reuse:

| Feature | The question |
|---|---|
| abstract types, and methods that the program selects when it runs | Which callers does a new method reach? |
| type parameters | What is the key of a function that exists for many types? |
| strings and arrays, with garbage collection of memory | Can programs share data as they share code? |
| data that can change | What happens to the data in memory when its struct changes? |
| functions as values | What does the caller know about the function that it gets? |
| calls of C libraries | What does a test record about the world outside? |
| macros that a project defines, such as `@document` | Is a macro a definition with a key, or does the language replace it? |

With loops, strings, arrays and data that can change, the compiler can be written in Giulia itself.
Then the system is developed with its own cycle.

## 12. Open points

- **The public name.** `giulia` is the name of this private project. A search on 2026-12-16 found no
  programming language with this name. It found `thatsme/giulia` on GitHub, an active tool for code
  analysis by AI agents, which is a close field. Also, the name sounds like "Julia", and search
  engines answer with Julia. The name needs a decision before the project becomes public.
- **The licence.** Decided by the owner on 2026-12-16: the MIT License.
