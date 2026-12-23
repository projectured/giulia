# The compiler compiles itself

> **Status (2026-12-16):** approved by the owner. Changed on the same day, after the owner agreed to five
> points: holders, the report of a fault, parts from Julia, C libraries, and documents. Steps 1 to 6 are done
> (sections 8.1 to 8.6). The first two started before the prototype was complete, on the word of the owner. Step 6 comes after
> the plan of [the bound database](../done/the-program-is-a-bound-database.md).

## 1. The goal

The prototype has a compiler in Julia for a language that is too small for a compiler. After this
plan, the compiler is a Giulia program. Giulia compiles it, tests it and updates it with the same
cycle as each other program.

This plan answers one question:

**Can agents develop the compiler in its own system, so that an edit of the compiler costs only what
it reaches?**

It serves the goals of the project in this way:

| Goal | What this plan gives |
|---|---|
| short cycle | An edit of the compiler repeats only the work that used the changed function. With the key of the prototype, it repeats all work. |
| memory | No Julia process runs. Each agent that changes the compiler shares the code of the compiler with all others. |
| CPU | Many small processes compile at the same time. |
| disk | Equal machine code is stored one time, also when different texts give it. |
| the editor and the IDE | Each feature that this plan adds is one that they need. |

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The system is developed with its own cycle. | the owner, 2026-12-16 |
| 2 | The next plan after the prototype is "the compiler compiles itself". | the owner, 2026-12-16 |
| 3 | Macros are not in this plan. The owner comes back to them later: "maybe we will make it work with some limitations". | the owner, 2026-12-16 |
| 4 | The language has no global state. The owner said "probably"; this plan needs the rule, because section 3 stands on it. | the owner, 2026-12-16 |

| 5 | Processes share as much memory as possible, in the way of the holders of CompilerServer.jl but not exactly like them. Section 6 has the form. | the owner, 2026-12-16, who agreed to this form |
| 6 | No person uses a debugger. The agent finds the fault, and the system supports this. Line numbers are not necessary when there is a better way. Section 7 has the way. | the owner, 2026-12-16, who agreed to this way |
| 7 | Algorithms of Julia can be copied or used as a model. | the owner, 2026-12-16 |
| 8 | Giulia can use external C and C++ libraries, as Julia can. | the owner, 2026-12-16 |
| 9 | The design documents stay up to date, in the structure of the projectured documentation. | the owner, 2026-12-16 |
| 10 | A probe with a measure decides a hard question. If the answer is still not clear, the owner decides. | the owner, 2026-12-16 |
| 11 | The code of Giulia must be as fast as that of Julia: "bootstrapping the compiler only works if it's on par with the Julia execution speed". Section 5 has the way and section 9 the limit. | the owner, 2026-12-16; the way and the limit are proposals |
| 12 | The compiler finds the type of a call that selects its method when the program runs. A promise of one type for all methods of a function is possible, and not necessary. | the owner, 2026-12-16, who agreed to this proposal |
| 13 | The store keeps all answers of the compiler, and not only those that cost much time. Section 3 has the rule. | the owner, 2026-12-17 |

The decisions of the first plan stay, and also its two open points. All other choices in this plan are
proposals of the assistant.

## 3. The compiler records what it reads

The owner asked whether the compiler needs a reactive layer, as projectured has, so that the tracking
of dependencies is automatic. The proposal is yes, with one change: **a stored record takes the place
of a live cell.**

### The problem

The prototype makes the key of a function from one object, and this object is the only input of the step
that makes machine code. So the machine code is safe. Two problems remain before that step:

- **Which functions must the compiler look at again?** The check of all functions and all keys takes about
  190 ms in a program with 10,000 functions (section 9.2 of the first plan). So the system must know what
  an edit reaches. A written rule for this can forget a dependency, and then wrong code stays with no
  error. This fault already occurred once: the first form of the key forgot the layout of a result.
- **Each change of the compiler gives each function a new key.** So an agent that changes the compiler
  compiles everything again.

### The design

The compiler is a set of **questions**. Each question has a name and an argument, and its answer is
data. A question gets each fact through one function, `ask`:

```julia
function result_type(run::Run, slot::Int)
    written = ask(run, WRITTEN_RESULT, slot)
    if written != ""
        return written
    end
    return get_result_part(ask(run, TYPED_FUNCTION, slot))
end
```

`ask` writes down which questions this question read, and the hash of each answer. This is the
**record**. The store keeps the answer with its record.

**The rule of reuse is now one sentence:** a stored answer fits a program when each question in its
record has the same answer in that program.

| Question | What it reads | Answer |
|---|---|---|
| `definition(slot)` | the program | the tree of the text, without comments and positions |
| `methods(name)` | the program | the slots with this name, also when there is none |
| `kind(name)` | `definition` or `methods` | struct, function, constant or nothing |
| `layout(struct)` | `definition`, and `layout` of the structs inside | the fields and their types |
| `typed_function(slot)` | `definition`, `layout`, `kind`, `methods`, and `result_type` of each callee | the result type with the text for LLVM, or the errors |
| `result_type(slot)` | `typed_function`, or the written type | the type |
| `machine_code(text)` | the version of the LLVM library and the kind of the processor | the bytes |
| `test_result(slot)` | the bytes of each function that ran | passed or failed |

Four results follow:

- **The record is complete.** A function without global state can read only its arguments and what
  `ask` gives it. A C function is the one other way to the outside, and only listed questions can call
  C.
- **Work stops at an equal answer.** After a new body of `wrap`, `result_type` is still `Int`. So no
  caller is analysed again.
- **A thing that does not exist is also a fact.** If a call finds no method, the record holds this. A
  new method with this name then removes the error.
- **The compiler is an input too.** Giulia marks each function that runs. So the record of an answer
  also holds the compiler functions that made it, each with the hash of its bytes. Many answers have
  the same set of functions, so the store keeps each set one time.

### Which answers the store keeps

**All answers that have a record.** The server in Julia keeps them only in its memory. So after a restart, and each time when they fill the memory,
it checks the whole program again. From step 6 on, they are in the store:

- **After a restart,** the compiler makes no answer again that the store has. The memory of the server holds only what it needs now.
- **An answer of an input** is the program itself, so it is not stored a second time. An answer from a circle of calls has no record, so it is made again.
- **`collect` keeps** each answer that the program of a branch uses, with its record, and deletes the others. This is the rule for machine code too.

**Rejected:** only the answers that cost much time, such as the text for LLVM. The store is smaller then. But the others are made again after each restart, and
somebody must keep the list correct. Measure 6 shows how much space all answers need. Today nobody knows it.

### Why not the cells of projectured

A cell of projectured has the same two main properties: it records its reads, and it stops at an equal
value. It does not fit here for three reasons:

| | A cell | A record in the store |
|---|---|---|
| value | one value of now | an answer for each program that needs one, so 16 branches share one store |
| place | the memory of one process | the disk, so it stays after a restart, and an idle program needs no memory |
| after an edit | the writer marks the readers | nobody marks anything; an edit makes a new program and changes no old one |

The cells stay the correct tool for the editor, where one document has one state.

### What the probe showed

The probe [count-questions.jl](../../probe/count-questions.jl) holds this design in a small form, in
Julia, without machine code. Its compiler has no written rule. **The new compiler must give this
table.** Rows 1 to 9 compile and test exactly what the table of the first plan says.

| | Edit | Analysed again | LLVM runs for | Tests that run |
|---|---|---|---|---|
| 1 | first time | all 7 functions | all 7 | all 4 |
| 2 | a comment | nothing | nothing | none |
| 3 | agent A: `wrap` at 50 | `wrap` | `wrap` | `test_wrap`, `test_advance`, `test_second_step` |
| 4 | agent B: start at 10 | `make_state` | `make_state` | `test_make_state`, `test_second_step` |
| 5 | merge of A and B | nothing | nothing | `test_second_step` |
| 6 | agent A undoes the edit | nothing | nothing | none |
| 7 | a fault: `wrap` at 5 | `wrap` | `wrap` | as row 3; `test_advance` fails |
| 8 | a new function without a caller | nothing | nothing | none |
| 9 | a new field in `State` | the 5 functions that handle a `State` | the same 5 | `test_make_state`, `test_advance`, `test_second_step` |
| 10 | a new name for an argument of `wrap` | `wrap` | nothing | none |
| 11 | `wrap` is deleted | the 4 functions that reach `wrap` | nothing | none; 3 tests can not run, because `advance` and `test_wrap` have an error |
| 12 | `wrap` comes back | nothing | nothing | none |
| 13 | the compiler makes other code for `<` | `wrap` | `wrap` | as row 3 |
| 14 | the compiler changes its code for a call, with an equal result | the 6 functions with a call | nothing | none |

In row 11 the probe differs: it has no errors, so it analyses, compiles and runs the callers of `wrap`.
The table shows what the new compiler must do.

Two facts from the probe change the design:

- **A question that reads too much costs time, but is never wrong.** In the first form of the probe,
  a caller read the whole definition of `wrap` to learn that it is a function. So row 3 analysed the
  callers again. The small question `kind` corrected this. Measure 7 of section 9 finds such cases.
- **The check must start at the edit, not at the tests.** The probe checks each record of the
  program, from the top. In a program with 10,000 functions this took 45 to 128 ms for each edit, in
  three runs on a machine with other work.

### The check after an edit

The store keeps the readers of each question. After an edit, the system does two things:

1. It marks each question that reads the edit, directly or through others.
2. It computes the changed questions again and goes up. At an equal answer it stops. A question that is
   marked is checked before its old answer is used. Each answer that changes sends its readers to the
   list, also when it changes in the middle of such a check.

A question that is open and is asked again is a circle of calls. The function then needs a written result
type, as in the first plan. The answer is an error, and the store does not keep an answer from a circle.

The marks are necessary. Without them, two functions that begin to call each other can both keep an old
result type, because each one finds the other unchanged. Section 9.2 of the first plan names this trap.
The probe [check-from-edit.jl](../../probe/check-from-edit.jl) made 200,000 random edits of one to three
functions in a program with 12 functions, and compared each result with a computation of the whole
program:

| Way | Edits with a wrong answer |
|---|---|
| no marks | 12,625 |
| marks, but an answer that changes in a check does not call its readers | 18,312 |
| the way above | 0 |

In a program with 10,000 functions that all call the changed one, the way above needs 0.03 ms. The probe
holds the program in memory as numbers, so the time of the store comes on top.

## 4. The language grows

The list holds what a compiler needs, and no more. If the compiler needs a feature that is not in
this list, the work stops and the report names the feature. Step 2 found three small parts that the first list
missed, and the table marks them. The compiler in `compiler/` uses nothing else: a test compiles it with itself.

| Part | New in the language |
|---|---|
| definitions | `mutable struct`; `const` with a literal value |
| types | `String`, `Vector{T}`, `UInt8`, `Int32`, `UInt32`, `UInt64`, `Ptr{UInt8}` |
| statements | `for` over a range or an array, `while`, `break`, `continue`, `x.field = value`, `v[i] = value` |
| operators | `&&`, `\|\|`, `!`, `!=`, `<=`, `>`, `>=`, `div`, `rem`, `&`, `\|`, `<<`, `>>>`, `xor`, and `==` on texts |
| arrays | `T[]`, `[a, b]`, `v[i]`, `length`, `push!`, `pop!`, `copy` |
| texts | a literal, `codeunit`, `ncodeunits`, `String(copy(bytes))` |
| numbers | a change of the type that is written, such as `Int(x)` and `UInt8(x)` |
| errors | `error(text)` ends the run; the report of section 7 says where |
| paths (step 2) | a call as a statement, such as `push!(values, 1)`; a function that gives no value, with a plain `return` to leave it; `while true` without a `break`, after which no path continues |
| the outside | `ccall` with a literal name and a library that is a `const`; numbers, pointers, arrays and texts as arguments |

The rule "the same result as in stock Julia" holds for each part. These cases need care, and each one
gets a test:

- An index outside an array, a division by zero, and a number that does not fit end the run in both
  systems.
- Julia makes a new variable in each pass of a loop, when the first assignment is in the loop. The
  compiler rejects a read of such a variable after the loop.
- `String(bytes)` empties the array in Julia. So the language accepts only `String(copy(bytes))`.

**Parts from Julia.** Julia has the MIT License too, so its code can be copied. A part that is hard and
stable comes from Julia, such as the rules for names and operators in the reader. The inference, the
selection of methods and the memory are our own, because the incremental design differs there. The tests of
Julia for a copied part come with it, because the language promises the same results. Each copied part
names its file and its version in `THIRD-PARTY.md`, and keeps its notice. Some files of Julia have another
licence, so each file is checked first.

Not in the language: macros, global state, closures, abstract types, type parameters of the program,
`try`, tasks, and `Dict`. The order of a `Dict` is a detail of Julia. The compiler has its own table
from a text to a number, as a normal struct with functions.

## 5. The machine

- **Memory.** Texts, arrays and structs that can change are in one region for each run. The program
  table holds the next free place. The end of the run frees the region with one call, so this plan
  has no garbage collector. The state of a running program still holds only numbers, `Bool` values and
  structs of them, so nothing must live longer than one call of `advance`.
- **Constants.** A literal text and a table of jumps are in one block with the code of their
  function. The code reaches them by the distance, so the block still holds no address. The probe
  [code-block.jl](../../probe/code-block.jl) showed this: a block of 153 bytes with a text and a table
  of jumps gave correct results at two places.
- **C functions.** A C function has an entry in the program table, as each other function. The entry leads to a
  small block of code, which gives the address of the function (section 8.3).
- **C libraries.** A library is a definition: its name, and the hash of its file. A record that used the
  library holds this hash, so a new version of the library repeats only the work that used it. The files
  can be those that the packages of Julia use. A C++ library needs a small layer in C, as in Julia.
- **Tests that call C.** The store can not see what C read. So an agent can declare that a C function
  depends only on its arguments. The result of a test is kept when all C functions that ran have this
  declaration. Each other test runs each time that the agent asks, and the report names it. The
  declaration is a constant, such as `const LIBC_strlen_is_pure = true`. The proof of section 9 runs
  kept tests again, so it finds a wrong declaration.
- **Not in this plan:** structs that C takes by value, and C code that calls a function of Giulia. The
  window of the editor needs both.

### The speed of the code

The probe [call-speed.c](../../probe/call-speed.c) has a small reader and checker, with the many small
functions that a compiler has. [call-speed.jl](../../probe/call-speed.jl) runs the same program in Julia, and in
C with each way to call. All of them check each index. A text of 2.85 MB gave, for the best of 15 runs, in three
repeats:

| The code | Time | Against Julia |
|---|---|---|
| Julia 1.14.0-beta2, our build | 10.5 to 11.3 ms | 1 |
| C with direct calls | 9.8 to 10.3 ms | 0.90 to 0.93 |
| each call through the table, with marks: the prototype | 23.5 to 24.3 ms | 2.1 to 2.2 |
| the same, but small functions are copied into their callers | 12.1 to 12.3 ms | 1.1 to 1.2 |
| each call through the table, without marks | 23.8 to 24.5 ms | 2.1 to 2.3 |

So the code of the prototype would be two times slower than Julia. The marks cost nothing that this probe can
see. The reason is the calls of small functions. So the compiler copies a small function into its callers:

- **The copy is safe.** The caller asks the question `body_to_copy(slot)`. For a small function the answer is
  its body, and for each other function it is "no copy". So the record of the caller holds the body, and an edit
  of a large function still reaches no caller.
- **The copy marks the slot of the small function,** so the record of a test stays complete.
- **The price:** a new body of a small function reaches its callers. In the last 400 commits of the editor, 466 of
  2,187 new bodies were in small functions. Such a function has 7 calls in the median and 229 at 90 %, counted by
  name ([count-editor-edits.jl](../../probe/count-editor-edits.jl)). One function needs about 1 ms in LLVM, and
  the functions compile at the same time on all processors.
- **If measure 1 fails for such an edit,** the next way is two kinds of code: at once the code with all calls
  through the table, and later the fast code, which replaces it with one write into the table. It is not in this
  plan, because the proof must then cover two kinds of code.

For one edit, our own code is the smaller part of the time. In the prototype, one changed function takes 1.0 ms
from its key to its code, and LLVM takes 0.8 to 0.9 ms of a compile. LLVM has the same speed in both systems. The
speed of our own code counts for a whole program, for the tests of the compiler, and for the editor.

## 6. The server is a Giulia program

The design of step 6 (section 8.6) changes two points of this section: each request has a process of its own, which also writes the store, and the server is the only holder.

- **One loop.** The server is a running program of the prototype: `advance` waits for one request,
  answers it, and gives the next state. So the server takes an update of its own code between two
  requests, and no request is lost.
- **Many processors.** An answer depends only on its record, so each process can compute it. The
  server gives parts of the work to compile processes. Only the server writes the store.
- **A fault of the compiler** ends one compile process. The server reports the question that failed, and
  continues.
- **The run process stays in C.** It maps the code, writes the tables, starts the copies and frees the
  regions.

### The holders

A **holder** is a process that prepared something and then only waits. A task is a copy (`fork`) of a
holder, so it shares all memory that it does not write. A task that crashes ends alone.

CompilerServer.jl has a holder for each version of a program, because a loaded Julia program lives in the
memory of one process. Giulia does not need this, because the code and the program tables are in files. The
probe [start-process.c](../../probe/start-process.c) measured it with a program of 40,000 functions. Each
value is the median of 100 starts, or of 30 for a new process that loads libraries, from three runs:

| Start of a process | Time | Memory of its own |
|---|---|---|
| a new process, for any version | 0.3 ms | 0.1 MB |
| a copy of a holder that has the same version | 0.2 ms | below 0.1 MB |
| a new process that loads LLVM | 2.7 to 3.4 ms | 3.3 MB |
| a copy of a holder with LLVM | 0.2 to 0.3 ms | below 0.1 MB |
| a new process that loads SDL, Pango and Cairo, and measures a text | 14 to 17 ms | 10 MB |
| a copy of a holder with these libraries | 0.4 to 0.5 ms | 0.2 MB |

So a holder exists for what it prepared, and not for a version:

- **This plan has two holders:** one without a library, for tests and programs, and one with LLVM, for
  compile processes. Each copy maps the table of its own version.
- **The editor later needs two more kinds:** one with its libraries, and one with a prepared state, such as
  an editor with its fonts, its theme and a document. A prepared state has a record, as each answer. So
  the holder fits each version in which the functions that made the state are equal.
- **A holder has one thread,** because a copy of a process keeps only the thread that made the copy.
- **A holder has nothing that is not on disk,** so the server can make it again after a crash.

### A new compiler becomes the server

The branch `server` names the compiler that answers the agents. An agent edits the compiler in its own
branch, and its tests run there. The branch `server` moves only when three things are true:

1. each test of the compiler passes;
2. the new compiler compiles itself, and its result compiles itself to the same bytes;
3. the proof of section 9 passes with 200 random edits.

The old compiler stays in the store. The way back is to move the branch back.

### The text in git

Git holds the text of the compiler, so that a person can read each change, and so that the system can
start from nothing. `giulia show main` writes the text, and `giulia set main` reads it. No new command
is necessary.

## 7. The report of a fault

An agent needs to know where a wrong value comes from. A debugger and line numbers answer this for a person
who reads along. An agent needs the answer as data, without more edits and runs.

**The system runs the test again.** For this run, it compiles the functions with extra code that writes
down each call. The program has no global state, so the second run does the same as the first. It runs the
last program in which the test passed in the same way, and finds the first call that differs:

```json
{"test": "test_advance()", "outcome": "failed",
 "first_difference": {"call": "wrap(7)", "before": 7, "now": 0,
                      "caller": "advance(State(5, 2))", "expression": "wrap(state.position + state.speed)"}}
```

- **Normal code pays nothing.** The code with the extra work is one more question, so the system makes it
  only after a fault, and only for the functions that ran.
- **The place is an expression.** It is the text of the expression and its number in the definition. The
  machine code holds no table of lines, and the store needs none.
- **A crash** ends the second run at the same call. The report then names the last call that started.
- **A test with no program that passed** gets the calls that lead to its result, from the last one back.
- **The limit:** a test that reads a clock, or calls C without the declaration of section 5, can do
  something else in the second run. The report says this.

### What the probe showed

[compare-runs.jl](../../probe/compare-runs.jl) runs the compiler as a test of the compiler does. It takes each used function in
turn as the one that changed, and counts what a comparison of the two runs costs. The table is for one compile of the compiler, with
13.3 million calls of 298 functions and 23 million writes into memory.

| How to compare | Median | 90 % of the functions | Largest |
|---|---|---|---|
| 1. at each return, read all memory that the call can reach | 770 MB | 28 GB | 2,100 GB |
| 2. write down each place that the call changes, and read only these places | 16,000 places | 850,000 places | 22 million places |
| 3. stop both runs with copies of the process, and search for the first point where the memory differs | 67 MB | 98 MB | 140 MB |

- **Way 1 is not possible.** A function such as `peek` reads one word, but it can reach the whole program.
- **Way 3 is cheap, but it misses a difference.** A value can be only in a local variable of a function that waits, and the memory
  does not show it. Each step of the search also finds only the outer call.
- **Way 2 is exact**, and it never costs more than the run itself: there are fewer than two writes for each call.

### The design

**Only a changed function can make a difference.** A function that did not change, with the same arguments and the same memory, does
the same. So the first call with another result is a call of a changed function, and the calls of all other functions need no look.

**Both runs go side by side in one process**, each with its own stack, program table and memory. Each one stops at the start and at
the end of each call of a changed function. Then the process compares what the call gave: its result, and the places that it wrote.

- **The code for this run** is one more answer of the compiler, for each function that ran in the test. It tells the process the start and the
  end of each call, each write into a field or an array, and the number of the expression that it computes now. It holds no copy of
  a small function. The rest of the program uses the normal code.
- **The program table decides.** Each call gives the table to the next one. A changed function gives its calls a second table, with
  the code that writes down. So the functions outside of it run with the normal code at their full speed.
- **Addresses.** The memory that a changed call takes is a region of its own. So the rest of the memory has the same places in both
  runs, also when the new code makes more or fewer arrays. A value in the region of the changed calls gets a partner in the other run when
  the comparison reaches it for the first time, and then all that it holds is compared.
- **Inside of a changed call**, the comparison goes on with the changed functions that it calls, while both runs do the same. When they do not,
  each run goes on alone to the end of the call. If the call gives the same in the end, the difference has no effect and the search goes on.
- **A second pass** runs both programs again, with the code that writes down for all functions, until the call that was found. So it knows
  the functions that wait there, with their arguments and the expression of each call.
- **The place of a difference** in a large value is a path, such as `program.questions[12].answer`, with the two values there. For a
  long text it is the first byte that differs, with the bytes around it.

## 8. The steps

The number of steps is fixed. Each step ends with its tests green, the documents of `documentation/` up to
date, and one commit. A hard question gets a probe with a measure first. If the measure does not decide it,
the owner does.

- [x] **Step 1: the cost of the hard features.** The probe of section 3 gets the features that the
  editor needs and this plan does not add: a method that the program selects when it runs, type
  parameters, closures, and a struct that can change. This step makes no compiler.
  *Done when* a table as in section 3 shows, for each feature, what a new method, a new type and a new
  body reach. If one normal edit reaches all callers of a function, the plan stops for a decision of
  the owner. The compiler must not stand on a design that fails at the editor.
  *Done 2026-12-16*, see section 8.1.
- [x] **Step 2: the new compiler for the old language.** The reader, the checker, the text for LLVM and
  `ask`, in the subset of section 4. Julia runs it. It has its own reader, because the parser of Julia
  is not in the subset.
  *Done when* the tests of the prototype pass with the new compiler, it gives the 14 rows of section 3,
  and its reader agrees with the parser of Julia on 10,000 random programs.
  *Done 2026-12-16*, see section 8.2.
- [x] **Step 3: the new language.** Each part of section 4 with its machine code, the region, the
  blocks with constants, the C functions, and the copy of small functions into their callers.
  *Done when* each part gives the result of stock Julia, also in the cases that end the run, and the
  compiler accepts its own source. Done, see section 8.3.
- [x] **Step 4: the compiler compiles itself.** Julia runs the compiler, which compiles its own source
  (result 1). Result 1 compiles the same source (result 2).
  *Done when* both results have the same bytes for each function, and result 1 passes each test of the
  compiler. Done, see section 8.4.
- [x] **Step 5: the report of a fault.** The command `giulia explain agent-a 'test_advance()'`. The step
  begins with a probe, which finds how to compare arrays and long runs at a low cost.
  *Done when* 100 random faults in the compiler give a report, and the first difference is in the changed
  function or in a function that calls it. A crash and a test that never ends also give a report. Done, see section 8.5.
- [x] **Step 6: the server.** The server of section 6, with its two holders, takes the place of the server
  in Julia.
  [The bound database](../done/the-program-is-a-bound-database.md) comes before this step, because this step writes the store again.
  *Done when* the commands of the first plan give the same answers as before, no Julia process runs,
  and a fault in one compile process or in one test stops nothing else. The store has all answers (section 3): in 10,000 random edits with
  restarts and with `collect` between them, the compiler makes no answer that the store has, and each stored answer is equal to a new one.
  *Done on 2026-12-22* (section 8.6): agents use this server. The limits of time that do not hold stay goals, as the owner decided on that day.
- [ ] **Step 7: its own cycle.** An agent changes the compiler with `giulia set`, and the server takes
  the update.
  [The system needs no Julia](the-system-needs-no-julia.md), steps 3 to 6, come directly after step 6 and before this step, because
  the server can then run the tests of the compiler itself.
  [The tools of an agent](../done/the-tools-of-an-agent-are-functions.md), steps 2 to 7, come before this step, because the agents
  that change the compiler then have these tools.
  *Done when* rows 13 and 14 of section 3 hold for an edit of the real compiler, 8 agents change the
  compiler in 8 branches at the same time, and a compiler with a fault can not become the server.
- [ ] **Step 8: the proof and the measures.** Section 9, with a report in this plan.

### 8.1 What step 1 gave

The probe [count-hard-features.jl](../../probe/count-hard-features.jl) has a program with 100 callers of each
thing. An interpreter runs its tests. After each of the 18 edits, the kept outcomes are equal to those of an empty
store and to those of Julia. These are chosen edits and not random ones, so the proof of section 9 is still
necessary for each feature. The check can fail: in two copies of the probe, the record of a test missed one kind
of fact, and both stopped with a wrong outcome. The probe compares three designs:

- **wide:** the questions that come first to mind. A caller reads the list of methods, the type of a closure
  holds its text, and the use of a field reads the whole struct.
- **exact:** a caller reads only what it needs. Each function is compiled for the exact types of each call, as in
  Julia.
- **declared:** as exact, but a function is compiled one time for its declared types. Only a type parameter gives
  one code for each type.

Each cell has the functions that the compiler looks at again / that LLVM compiles / the tests that run:

| Edit | wide | exact | declared |
|---|---|---|---|
| a method gets a new body | 1 / 1 / 400 | 1 / 1 / 400 | 1 / 1 / 400 |
| a new type with its method and a test | 304 / 102 / 401 | 3 / 2 / 1 | 2 / 1 / 1 |
| a new type that goes through 100 functions, with 100 tests | 502 / 300 / 500 | 201 / 200 / 100 | 101 / 100 / 100 |
| a new type without a method | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| a second method for a function that had one | 100 / 0 / 100 | 0 / 0 / 0 | 1 / 0 / 0 |
| a method for a type that a general method served | 101 / 2 / 100 | 1 / 1 / 100 | 1 / 1 / 100 |
| **a new method gives another type than the others** | 402 / 201 / 400 | **201 / 201 / 100** | **402 / 402 / 300** |
| the same, when the function promises its type | 302 / 101 / 400 | 1 / 1 / 0 | 1 / 1 / 0 |
| a new method, when the methods already differ in their type | 100 / 0 / 100 | 0 / 0 / 0 | 1 / 1 / 0 |
| a generic function with 100 types gets a new body | 100 / 1 / 100 | 100 / 1 / 100 | 100 / 1 / 100 |
| the same, when it calls another generic function | 100 / 100 / 100 | 100 / 100 / 100 | 100 / 100 / 100 |
| a generic function gets a new type | 3 / 2 / 1 | 3 / 2 / 1 | 3 / 2 / 1 |
| a closure gets a new body | 4 / 3 / 1 | 2 / 1 / 1 | 2 / 1 / 1 |
| a new closure before two others | 7 / 5 / 1 | 7 / 2 / 1 | 7 / 2 / 1 |
| the function that takes 200 closures gets a new body | 200 / 200 / 100 | 200 / 1 / 100 | 200 / 1 / 100 |
| data that can change gets a new field at the end | 101 / 1 / 100 | 1 / 1 / 100 | 1 / 1 / 100 |
| the same field at the start | 101 / 101 / 100 | 101 / 101 / 100 | 101 / 101 / 100 |
| a struct of three words gets a new field at the end | 101 / 1 / 100 | 1 / 1 / 100 | 1 / 1 / 100 |

A test that runs a changed function must run again, so 400 in the first row is correct.

**The rules that the table shows,** all proposals for the language of the editor:

- **A slot is named by what the caller knows:** the function and the types at the call. The server decides what
  is behind the slot: one method, or the code that selects one. So a new method changes a slot and no caller.
- **The record of a test holds each selection** that the program made, as "`width` for a `Label` is this
  method". So a new method for another type repeats no test.
- **A closure is named by its place** in its function, and its value holds the slot of its code. Then the code of
  a function that takes closures is the same for all closures that give one type.
- **The use of a field reads the place and the type of this field.** Data that can change, and a struct of more
  than two words, is behind a pointer. So a new field at the end reaches only what makes the value.

**What is normal in the editor?** [count-editor-edits.jl](../../probe/count-editor-edits.jl) read the last 400
commits of projectured that change its sources, from 2026-11-11 to 2026-12-16, with 8,159 changed definitions.
[count-editor-methods.jl](../../probe/count-editor-methods.jl) read the 18,125 methods of its loaded packages.

| Edit | How often | What it reaches |
|---|---|---|
| a new body | 2,187 | one function; for a small one also its callers (section 5) |
| a new method of a function with other methods | 1,330 | one function, with the one exception below |
| a new type | 188 | nothing that exists |
| a new field at the end | 111 | what makes the value |
| a new field at another place | 24 | all functions that use a later field |

**The exception: a new method that gives another type than the others.** It reaches all callers that do not know
the exact type. This can occur about one time for each function, because after it the methods differ already. In
the editor, the methods of 571 of 1,261 functions with many methods give one type, or one type and `nothing`. The
methods of 441 functions do not agree. These 1,261 functions have 9,597 methods after their first ones, so at
most about 5 % of the new methods had this effect. This count takes the code of today, and it misses a function
that agreed again later.

**The decision.** There were two ways, and the owner chose the first one on 2026-12-16:

1. **The compiler finds the type, and a promise is possible.** An edit of this kind reaches the
   callers one time, and the answer to the agent names them. Where an agent wrote a promise, such as "each method
   of `width` gives an `Int`", the new method gets the error and no caller is reached.
2. **A promise is necessary.** Without it, the result of such a call has the type `Any`. Then no edit of this kind
   reaches a caller, but agents must write about 571 promises for the editor, or its code gets slower.

**What stays open for the plan of the editor:**

- **exact or declared types?** Both stay local. Julia has code for 65,840 lists of types for 15,214 methods of the
  editor, with a median of 1 and a largest count of 6,252. One code for each method needs less work and memory, but
  its calls are slower. A measure of the speed must decide it. The compiler of this plan has no abstract type, so
  it does not need the answer. *The owner decided it on 2026-12-17, after two measures. The plan of
  [the calls that select their method](a-call-selects-its-method-when-the-program-runs.md) has the answer.*
- **A generic function with many types** costs one compile for each type when its text names other types.

### 8.2 What step 2 gave

**The code.** [compiler/](../../compiler/) has the new compiler: 216 functions and 16 structs in 3,442 lines. The same
parts of the prototype have 1,153 lines, but the parser of Julia is not in this count. The package in
`bridge/` runs the new compiler in Julia, below the store and the server of the prototype. Step 3 of
[the bound database](../done/the-program-is-a-bound-database.md) removed the compiler of the prototype, and `bridge/` became a part of
the main package.

**The three conditions hold:**

- **The tests of the prototype pass with the new compiler,** 49,706 checks with those of step 6 of the first plan. One
  line of one test went away. It asked that a new name of a field gives a function another key, when the function does
  not name this field. The new key is the text for LLVM, which has no names, so the machine code is equal and stays.
- **The 14 rows of section 3** hold in a test with the real store, the real machine code and real runs of the tests. For
  rows 13 and 14, the test gives two functions of the compiler another text while the program is in memory.
- **The reader agrees with the parser of Julia** on 10,000 random programs: both accept each one, with equal trees.

**More comparisons of the reader.** They used 7,500,000 texts with one to three random changes, from the whole
syntax of Julia, and 2,520 texts with 120 short pieces at 21 places. They found faults that the random programs did
not show. The last two were `else if` in one line, and a body that starts with `(` in the line of the signature.
After these two were correct, 3,000,000 of the texts and all short pieces showed no text that only the new reader
accepts. In these 3,000,000 texts, both readers accepted 446,580 with equal trees. In one text the parser of Julia
itself stopped with an error, for `.:=`. The new reader is stricter than the prototype in three points, all
proposals:

- A name has only the letters of ASCII. 962 of 1,493,253 names and operators of projectured have others, nearly all of them
  operators such as `÷`. In the sources of the simulation IDE it is 2,148 of 869,019.
- `in`, `isa` and `where` are no names, because they are operators in Julia.
- A keyword after `::` is no type, and the name of a struct has no parentheses. Julia accepts both and means something
  else.

**A kept answer is the one of a new computation.** 50,000 random edits, where each fifth one changed a function of the
compiler and not the program. After each edit, each answer and the list of what it read were equal to those of an empty
start. Seven faults in copies of the compiler each made this test fail: for example no marks, a kept answer from a
circle, and a compiler function that leaves no mark. Two of them were not found at first, because the test changed the
compiler too rarely. The test is now stricter.

**What the work changed in the design:**

- **An answer is a text with a number,** and equal texts have one number. So a comparison is exact, and nothing depends
  on a hash.
- **A long chain of calls needs no deep stack.** The questions for a result type and for a function do not call each
  other. A computation that misses an answer stops, and a loop computes the missing answer first.
- **The record holds only the functions that made the answer.** At first it also held the functions that found another
  answer on the way, and only when this answer was not there yet. The record was then too large and different each time. The
  comparison of the records showed this, and no comparison of the answers could.
- **An error names a node of the tree,** and not a line. So an answer holds no place in a text, and the line comes from
  the text when an agent asks.
- **The text for LLVM has no names and no numbers of slots.** The store puts the numbers in. So a new name of an argument
  compiles nothing (row 10), and the key of the machine code is the hash of this text.

**The times,** in a program with 10,000 small functions, three runs of each compiler while other work used the machine:

| | New compiler in Julia | Prototype |
|---|---|---|
| first time: read, check, and the text for LLVM or the key | 0.83 to 0.92 s | 1.26 to 1.60 s |
| one edit of one function, only the compiler, median of 100 edits | 0.05 to 0.07 ms | 6 ms for the visit of all functions (section 9.5 of the first plan) |

The limit of measure 2 is 10 ms. All questions, answers and records of these functions take 42 MB in Julia. Measure 3
allows 40 MB for the whole server, so step 6 must keep a part of them only in the store.

**The tests** of the new compiler take 12 s, after the 22 to 40 s of those of the prototype.

### 8.3 What step 3 gave

**The code.** [compiler/](../../compiler/) has the whole language of section 4 now: 355 functions and 19 structs in 5,575
lines. The machine in C has 152 lines more. The table of section 4 did not grow in this step.

**The two conditions hold:**

- **Each part gives the result of stock Julia,** also in the cases that end the run. A test program has a function for
  each rule, and one for each end. 3,000 random programs that use all parts together gave 18,000 equal results. Four faults
  that I put into the code on purpose, such as `<=` in the place of `<`, were all found.
- **The compiler accepts its own source.** Its machine code then compiled this source too, in 70 ms, and gave the same
  2,251,862 bytes as Julia. So the first half of step 4 is also done: the result that Julia makes can run.

**The proof of the kept answers** ran again with the new language, with changes of the compiler and of its settings: 15,000
random edits with no difference. The proof with the real server ran three times, each with 10,000 edits and more than 280,000
outcomes of tests. The second run found one fault, which the prototype has too: when a test can reach two functions with
errors, the one that the report names depended on the order of a hash table. The order is fixed now, and the same edits
gave no difference in the third run.

**The speed,** with the compiler as the program, the best of 3 runs of each, three repeats, while other work used the machine.
The time of our code has the start of the run process in it:

| Work | Giulia | Julia | Giulia against Julia |
|---|---|---|---|
| compile the compiler, one time | 68 to 70 ms | 111 to 112 ms | 0.61 to 0.63 |
| the same, 10 times | 712 to 739 ms | 1,010 to 1,029 ms | 0.70 to 0.72 |
| only read the source, 40 times | 238 to 244 ms | 247 to 277 ms | 0.88 to 0.99 |

Section 5 expected 1.1 to 1.2. One reason is the region of memory, which needs no garbage collector.

**The copies of small functions.** The probe used the compiler as the program, and each row is one run. A function had at
most 10 copies, and in the last row at most 20. Without this limit, the numbers for 20 nodes are equal, so it went away:

| Limit of the copies | Code | 10 compiles | 40 reads | Functions that an edit compiles: mean, 90 %, most |
|---|---|---|---|---|
| no copies | 179 kB | 0.72 | 1.38 | 1.0, 1, 1 |
| 20 nodes | 213 kB | 0.67 | 0.99 | 2.2, 3, 68 |
| 20 nodes, also in the copies | 221 kB | 0.65 | 0.99 | 2.4, 3, 74 |
| 30 nodes | 255 kB | 0.65 | 0.98 | 2.8, 5, 68 |
| 40 nodes | 306 kB | 0.64 | 0.95 | 3.2, 6, 68 |
| 60 nodes | 404 kB | 0.62 | 0.92 | 3.7, 8, 71 |

So a function copies each function with at most 20 nodes that it calls, and the copy calls others through the table. At
first a copy also held copies. In real code this makes nearly no difference. But in the program of the measures, where
10,000 small functions lead to one, an edit of this one compiled nearly all of them, and the server needed more than
3 GB.

**The cycle with the new compiler** in the server of the prototype, the median of 100 edits, five runs while other work used
the machine:

| | With copies | Limit |
|---|---|---|
| the example, two runs | 4.1 to 4.2 ms | 50 ms |
| 10,000 functions, `advance` reaches all | 43 to 117 ms | 100 ms |
| 10,000 functions, all others reach `wrap` | 22 to 65 ms | 100 ms |
| 10,000 functions, no other reaches `wrap` | 20 to 60 ms | 100 ms |

One of the five runs broke the limit, with 117 ms. The other work makes the range wide: the median of one program was 43 ms
in one run and 117 ms in another. The first compiler had 13 to 45 ms for the same three programs, in one run. Step 8
measures this again with the server in Giulia.

**What the work decided.** All are proposals, and [architecture-decisions.md](../../documentation/design/architecture-decisions.md) has
the reasons in decisions 9, 18 and 34 to 36:

- A C function has a slot with a small block of code of its own. So the version of its library is in a key, and the server
  got no new rule.
- A run has 4 GB of memory. One compile of the compiler uses 129 MiB of it.
- A run that ends with an error has the outcome `stopped` and a reason. The store does not keep it.
- The state of a program that runs holds also the new types of numbers.
- A function calls itself directly. So LLVM can make a loop from a simple recursion, and an endless recursion can end with
  `time_over` and not with `stack_full`.

**What is open:**

- The compiler keeps each answer in memory, also those of old programs. Step 6 puts them into the store.
- A program that runs keeps each library of C that it opened. It takes another library, but not a new file with the same
  name.

**The tests** of the new compiler take 24 s after those of the prototype, which take 54 s with it.

### 8.4 What step 4 gave

**The two conditions hold:**

- **Both results have the same bytes** for each of the 355 functions, 205,970 bytes of machine code, and for the 173 blocks
  that call a function of one signature from outside.
- **Result 1 passes each test of the compiler.** The package in `bridge/` uses result 1 for all work now: 49,788 checks of the shared
  tests and 94 of the new compiler pass. The number of the shared checks changes a little from run to run, because a program that
  runs takes more or fewer edits.

**The way.** Julia runs the source of the compiler one time, when it builds the package. The build stores result 1 in the package.
When the package runs, it puts the machine code into its own process, and each function of the compiler is a Julia
function that calls it. A struct or an array of the compiler stays in the memory of the compiler, and Julia reads it there. So the tests
read the records as before, and no test needed another form but those that change the compiler.

**The marks of the compiler.** The compiler records which of its functions an answer used. With Julia, the bridge added marks to the
source. Result 1 writes its own marks before the program table, as each program does. The slots have their numbers in the
other direction, so the same bytes are the array that the compiler reads. The language needed no new feature for this.

**A change of the compiler** now takes the way of a normal edit: the compiler that runs compiles the new text, and the new block
gets its place in the table. The tests do this with 8 functions of the compiler, in 20 % of the random edits.

**The proof** with result 1, with new seeds: 10,000 edits with 299,313 outcomes of tests, 37,155 states of programs that run, 40
rounds with 16 agents, 40 rounds with `collect`, and 15,000 random edits of the questions. No difference.

**The speed.** One compile of the compiler without LLVM takes 57 to 58 ms with result 1 and 96 to 101 ms in Julia, the best of 8 runs,
three repeats. The cycle in the server, the median of 100 edits, in one run:

| | With result 1 | Step 3 | Limit |
|---|---|---|---|
| the example | 3.8 ms | 4.1 to 4.2 ms | 50 ms |
| 10,000 functions, `advance` reaches all | 37 ms | 43 to 117 ms | 100 ms |
| 10,000 functions, all others reach `wrap` | 18 ms | 22 to 65 ms | 100 ms |
| 10,000 functions, no other reaches `wrap` | 19 ms | 20 to 60 ms | 100 ms |

Step 3 measured while more other work used the machine, so the two columns are not a comparison of the compilers.

**The memory of the compiler** is a cost that step 6 must look at. The compiler has no garbage collector, so all that it makes stays
until the end of a run. The first check of 10,000 functions uses 880 MB, 88 kB for each function. Each edit then adds 540 kB in
this program, and 44 kB in one with 100 functions. The bridge starts the questions again when this is too much. In the server of step 6, a
request ends its run, so its region is free after it. But one large request still needs the memory for all its functions at the same time.

**A fault of the compiler** is an error in the server, with the text of the fault. A crash ends the server, until step 6 gives this
work to processes of their own.

**The tests** take 50 s: 29 s for those of the prototype and 21 s for those of the new compiler. Another run took 88 s, while
other work used the machine. In step 3 they took 78 s in one run.

### 8.5 What step 5 gave

**The conditions hold.** A program of the store held the whole compiler with three tests of its own, which compile programs with it. Random
faults changed one word, one number or one line of one of its functions, until 1,000 faults made a test fail. Each one gave a report, and the
first difference was in the changed function or in one that calls it. Another 387 faults changed no result of these tests.

| Outcome of the test | Faults | Reports with the right function |
|---|---|---|
| `failed` | 432 | 432 |
| `stopped`, such as an index outside of an array | 528 | 528 |
| `time_over` | 35 | 35 |
| `crashed`: the system killed the test, because the job of this run had a limit of 7 GB | 4 | 4 |
| `stack_full` | 1 | 1 |

A run with 1,000 other faults, before the change below that makes traced code for fewer functions, also gave 1,000 right reports.

A crash (`abort` of C), a full stack and a loop without an end have tests of their own in
[ExplanationTest.jl](../../test/ExplanationTest.jl).

**No false difference.** Another test puts one more array into one of four functions of the compiler, so the objects of the two runs lie at
other places. Each call of these functions is compared, and none differs. The same test with all functions of the compiler also passed (`GIULIA_HARMLESS_STEP=1`).

**The report** has about 1.5 kB. It names the call, the place, both values, and the calls that wait for it:

```json
{"call": "check_for!(FunctionChecker(Program(…), 295, …), Node(23, 134, [Node(…), Node(…)], 0, 0, 0, 9, 0, 0))",
 "place": "node.target", "before": "3", "now": "2"}
```

**Measure 9 holds.** The time of the command `explain`, with the two runs, which are short here. The median of 20 reports, on two
processors while other work used the machine, and the first report, which compiles the traced code:

| | Report | First report | Limit |
|---|---|---|---|
| the example | 5.8 ms | 147 ms | 100 ms |
| 10,000 functions, `advance` reaches all | 68 ms | 211 ms | 100 ms |
| 10,000 functions, all others reach `wrap` | 39 ms | 191 ms | 100 ms |
| 10,000 functions, no other reaches `wrap` | 35 ms | 174 ms | 100 ms |

A report of a fault in the compiler takes 35 ms, the median of 1,000, with the two runs. The slowest one took 2.2 s. This is a test that does
not end: it runs one time normally, and one time until the limit in the traced run. The first report of a test that stops compiles the traced code of
all functions that ran, about 300 in the compiler. This took 3.8 s on one processor.

**The cycle did not become slower.** The branch and `main` ran one after the other, two times, on the same two processors:

| From an edit to its results | `main` | With step 5 |
|---|---|---|
| the example | 25 ms | 24 to 26 ms |
| 10,000 functions, `advance` reaches all | 73 to 74 ms | 65 to 72 ms |
| 10,000 functions, all others reach `wrap` | 41 to 42 ms | 40 ms |
| 10,000 functions, no other reaches `wrap` | 40 to 42 ms | 39 to 42 ms |

Step 4 measured 3.8 ms for the example at another time and with other cores, so these numbers do not compare with that table.

**The proof** with new seeds: 10,000 edits with 288,610 outcomes of tests, 10,724 states of programs that run, 10 rounds with 16 agents and
10 rounds with `collect`. No difference.

**What was found on the way:**

- The first form made traced code for each function that ran. With 10,000 functions, a report took 607 ms and the first one 10 s. For a test that
  gave `false`, only the functions that can reach a changed one matter, and those that a changed one can reach.
- A fault that takes memory without end used the whole 4 GB two times, and its report took up to 30 s. Now the run of the old program shows
  how much time and memory is normal.
- LLVM removes the note of the expression from a loop that never ends, because nothing reads it there. So this write is `volatile`.

**The second run can differ** (section 11). None of the reports of the compiler said this: the compiler reads no clock and calls no C function.

**Limits:**

- The report names the first call that gives something else. When a function that did not change uses this value, the report can not know
  whether the difference matters for the test. So with two edits, it can name the one without a fault first.
- Two objects that hold the same count as different when one of them is another object, because a later write shows this.
- `collect` can delete the last program where the test passed. The report then takes an older one, or it gives the calls of the test.
- A test that did not end, or that stopped, has no kept result, so `explain` runs it one more time.

### 8.6 The design of step 6

Written on 2026-12-17, before the work. All choices are proposals of the assistant. Two of them change section 6, because two probes showed a better way.

**What the probes showed.** [count-answers.jl](../../probe/count-answers.jl) counted what a program gives to the store, and what an edit reaches:

| Program | Questions | Answers | Memory of the compiler | Questions that an edit of one definition reaches |
|---|---|---|---|---|
| the compiler, 663 functions | 11,872 | 18.0 MB, of which 10.1 MB are the versions of the functions of the compiler | 338 MB | median 12, 90 % 132, largest 1,243 |
| 10,000 functions | 120,671 | 17.2 MB | 1,039 MB | median 48, 90 % 52, largest 55 |

So a server that has the program in its memory needs about 100 kB for each function, and an edit needs almost nothing of it. [store-requests.c](../../probe/store-requests.c)
measured the other way: a request gets a process of its own, which reads from the store only what it needs. The store had the size of the second program. Each number is the median of 300 requests:

| | with another process that holds the store open | without it |
|---|---|---|
| copy of the server | 0.04 ms | 0.06 ms |
| open the store | 0.10 ms | 2.93 ms |
| read 50 questions, each with its record and its readers | 0.18 ms | 0.27 ms |
| write an edit | 0.12 ms | 2.19 ms |
| the whole request | 0.53 ms | 5.57 ms |

With 500 questions, a request needs 1.2 ms, and with 5,000 it needs 6.5 ms.

**The two changes of section 6:**

1. **Each request has a process of its own, and this process writes the store.** Section 6 says that only the server writes it. A process for each request gives the rule "completely or not at all" for free: a
   request that ends in the middle wrote nothing, and nothing in the server can be wrong after it. Many requests work at the same time, and an idle server needs almost no memory.
2. **The server is the only holder.** It has loaded LLVM and SQLite, and each request and each compile process is a copy of it. A holder for tests saves 0.1 ms of 0.3 ms, so a
   test run starts a new run process, as today.

#### The processes

```
giulia start <folder> = the server: `advance` waits for a connection, makes a copy of itself, and goes on
   ├── the keeper: holds the store open, and brings the log of SQLite into the database
   ├── a request: answers one command, and ends
   │      ├── compile processes: copies of the request, one for each processor
   │      └── the run process of the tests (C), which makes a copy for each test
   └── a request `run`: stays until its program ends, and sends it each new program of its branch
```

- **The state of the server has only numbers:** the files that it waits for. So `advance` frees its memory after each call. The server keeps the files of a request in the kernel, as the number that `epoll` gives back.
- **A request that ends with a fault** has the reason in a file in memory. The server sends the answer `{"error": "a fault in the server: …"}`, writes it into its log, and goes on.
- **When the client ends, the server ends its request.** The agent can stop a command that does not end.
- **A compile process that ends with a fault** loses only its function. The others stay, and the answer names the function.
- **Two requests that need the same code** make it one time: before the compile, a request takes a lock of the file system for the key. The lock goes away with the process.
- **The news.** A request that gives a branch another program writes into the file `news`. The requests `run` and the keeper wait for this with `inotify`.

#### The store

Everything gets a number, and equal texts have the same one. So two answers are equal when their numbers are equal, also between processes.

| Table | A row |
|---|---|
| `texts` | a number, the hash of a text, and the text: names, contents, places, and answers |
| `slots` | the number in the program table for a slot |
| `programs` | a program, its parent, and its line |
| `origins`, `branches`, `saves`, `commits` | as today |
| `changes` | a thing, one of its parts, a program, and the version of the part from this program on |
| `contents` | for a content, the things that it uses |
| `users`, `places` | which thing used which other one at any time; which thing had which key in a group |
| `checks` | what the compiler knows about a program: the program, the parent of the check, and its line |
| `states` | a question, a check, and its answer with its record from this check on |
| `records` | a question, an answer, and what it read |
| `readers` | a question, and one that read it at any time |
| `lists` | the questions that a request must find without a name: the tests, the definitions that had an error, and the libraries of C |
| `code` | the text for LLVM by its number, what made the code, and the place of the block in the code file |

- **The newest row holds.** An edit writes only the rows that change. A question of a program is the newest row of it in the **line** of the program: the program, its parent, and so on. A line is a list of programs where
  each one was made from the one before. So the line of a program is a short list of pieces, also after 10,000 edits.
- **A check is apart from its program,** because the same program gets new answers when a library of C or the compiler itself changes. A branch that gets an old program back finds the old check.
- **`users`, `readers` and `places` can have too much, and never too little.** They are never changed by an edit that takes something away. The reader of a row looks if it holds in its program. `collect` makes them small again.
- **The result of a test is an answer too.** Its record has the text for LLVM of each function that ran, and the version of the run process. So the marks of an edit find the tests that must run again, and nobody visits the others.
- **`collect` writes a new code file** with the blocks that stay, each in its old place, and deletes the old file. A process that runs keeps the old file until it ends. So no list says who uses which code, and no
  block is written over while somebody runs it.

#### The program in memory

The compiler keeps its two objects, `Program` with the questions and `BoundProgram` with the things. Each question and each thing is loaded when the compiler asks for it the first time. The algorithms stay as they are. In the
server in Julia, which the tests use until [the system needs no Julia](the-system-needs-no-julia.md) is done, nothing is loaded, because its program has no store.

A change of the store takes place at the end of a request, in one transaction: it looks if the branch still has the program that the request knows, writes the rows, and moves the branch. When another agent was faster, the request
merges its edit, as today.

#### The parts

Each part ends with its tests green and at least one commit. The server in Julia was the one that agents use until part 7 was done.

1. **The base — done on 2026-12-17:** the calls of the system, SHA-256, JSON, SQLite, the start in C, the loop of the server, and the command that builds the server with Julia.
   A request and its client need about 1 ms, and the server has 516 kB of memory alone.
2. **The things in the store — done on 2026-12-17:** programs, branches, `show`, `set`, `rename`, `delete`, `move`, `bind`.
3. **The questions in the store — done on 2026-12-17:** the checks, and the errors in the answers. What parts 2 and 3 gave is below the list.
4. **The machine code and the tests — done on 2026-12-17:** LLVM, the blocks, the compile processes, `test`. What part 4 gave is below its design.
5. **`merge`, `uses`, `list`, `compare`, `run`, `explain` — done on 2026-12-17.** What part 5 gave is below what part 4 gave.
6. **`save`, `load`, `collect` — done on 2026-12-18.** What part 6 gave is below what part 5 gave.
7. **The proof:** the same random commands to both servers give the same answers; the 10,000 random edits of step 6; faults in each kind of process; the measures of section 9 and of the first plan; the documents.

#### What parts 2 and 3 gave

All choices are proposals of the assistant, made in the work.

- **The compiler reads through a set of functions.** `load_thing!`, `find_known_thing!`, `load_members!`, `load_question!`, `load_reads!` and about 20 others. In the server in Julia, `compiler/NoStore.gl` has them, and they read
  memory. In the new server, `server/StoredThing.gl` and `server/StoredQuestion.gl` have them, and they read the store the first time that the compiler asks. The algorithms of the compiler did not change.
- **The numbers of a question.** A question in the store has the number of its name times 32, plus its kind. What a record read is a list of 32-bit numbers. A request finds a record by its question, its first read and its first
  answer, and compares at most 8 records.
- **Three kinds of questions are never stored:** the parts of the compiler, one part, and a setting. The answer for the parts of the compiler is a hash of the versions of its functions.
- **A check names its compiler,** as a hash of the parts of the compiler and of `GIULIA_SETTINGS`. When a request opens a program with another compiler, it finds each answer again, and writes a new check with a line
  of its own (decision 78).
- **The check of an edit starts at the program before the edit.** So the request can ask for an answer before the edit, which the answer needs: the old result type and the old callers.
- **One transaction for each edit.** It writes the program, its check and its states, and moves the branch. When another agent moved the branch first, the request cancels it, opens the new program, and merges its edit
  (decision 77). Before the write, the request moves its short numbers behind the newest short number of the store, because another agent can have taken the same ones.
- **The keeper** is a copy of the server. It holds the store open, waits for a change of the log of SQLite with `inotify`, and after a pause of 10 s brings the log into the database. Then the next edit makes the log
  smaller again when it is larger than 16 MB. With 10,000 functions the log grew to 152 MB without a pause, and had 16 MB after a pause and one edit.
- **`GIULIA_SEED` is a hook for the tests.** The random keys and numbers of an edit then come from this seed and the newest program, so the two servers give equal numbers.
- **Two changes of the server in Julia,** which the comparison found. When more than one thing has a name, two messages name the first of these things in the order of the names. And `show` names a method by its
  name, and not by a number.

**The proof** is [ServerComparison.jl](../../test/ServerComparison.jl), with the kind `servers` of `run-comparisons.jl`. It sends 300 random commands to both servers: branches, whole texts, random edits and late
edits. After each command, the answers, the parts of each new program, and `show` of the branch and of some random things must be equal. In 2 % of the commands the new server stops and starts again, also with
other settings of the compiler. 80 rounds from seed 2000, with 24,000 commands, 485 starts and 654 new checks after another setting: no difference. Two faults of the test came first: its connection to
the store waited for no lock, and the server in Julia kept the numbers that an edit drew when the edit stored no program.

**The measures** with 10,000 functions, where 9,999 reach `wrap`. The first column has a load of the machine below 8, the second a load of 28 to 30 on 32 processors. Part 7 compares them with the server in Julia.

| | load below 8 | load 28 to 30 |
|---|---|---|
| first `set` | 4.1 s | 5.7 s |
| edit of `wrap` | 35 ms | 75 ms |
| edit of a function without callers | 1.1 ms | 1.8 ms |
| rename of `wrap` | 0.9 ms | 1.4 ms |
| `show` of one function | 0.9 ms | 1.4 ms |
| `show` of the whole program | 184 ms | 201 ms |
| late edit after one other edit | 62 ms | 64 ms |
| store after the first `set` | | 30 MB |

#### The design of part 4

Written on 2026-12-17, before the work. All choices are proposals of the assistant.

- **LLVM.** The server opens the newest LLVM from version 20 to 23, or the file of `GIULIA_LLVM`, one time before it makes copies, with `RTLD_GLOBAL`. A `ccall` names the library of LLVM with the
  constant `LLVM = ""`, which is the program itself, and the system then finds each function in the library that the server opened. So the copies share it, and no constant names a version.
- **The block** of a function comes from its object file, as in `CodeBlock.jl`. `server/Llvm.gl` and `server/CodeBlock.gl` do the work of `Llvm.jl` and `CodeBlock.jl`.
- **The key of a block** is the number of the answer `ASK_CODE` of its slot, with the number of the machine: a text with the version of LLVM, the processor and the version of the run process. The numbers of
  the slots that the code calls never change in a store, so the answer gives all bytes of the block. The table `code` has the key, the place of the block in the file `code`, its size and its hash.
- **The compile.** A request makes the text for LLVM of each function that has no block. With one function, it compiles it itself. With more, it makes a copy of itself for each processor, and each copy compiles a
  share and writes the blocks into a file in memory. A copy that ends with a fault loses only its share, and the answer names its first function.
- **The write of a block** is in the transaction of the request. It finds a free place in the file `code`, writes the block, and adds the row. When another request added the same key first, the block is not
  written. So two requests can compile the same function at the same time, but the file gets it one time. A lock for each key can come later, when a measure shows the need.
- **The run of the tests** starts `giulia run-tests`, as the server in Julia does, with the same numbers in the pipes.
- **The results** stay in the tables `runs` and `results`, as in the server in Julia: a run is a test and the slots that ran, and a result holds for the numbers of the answers `ASK_CODE` of these slots. This
  changes a sentence of the design above: the marks of an edit do not yet find the tests that must run. Each request looks at each test, and part 7 measures what this costs.
- **A new version of a library of C.** Before it checks a program, a request finds the version of each library that a C function of the program names. When one is new, the request gives the compiler the
  new input, as an edit does.
- **The tests:** a comparison of the field `tests` and of the command `test` in [ServerComparison.jl](../../test/ServerComparison.jl). The counts of the compiled and the run functions are compared only while
  both servers have the same settings. A test in `NewServerTest.jl` shows that a second equal edit compiles nothing and runs nothing.

#### What part 4 gave

The design held, with these changes and facts. They are proposals of the assistant too.

- **Each compile is in a copy,** also for one function. So a fault of LLVM or of the block never ends the request.
- **The tests run in a copy of the request,** which opens a connection of its own. A fault in the run then ends only this copy, and the answer of the edit has `"tests": {"error": "a fault in the server: …"}`,
  as the server in Julia gives. The program is in the store before the copy starts.
- **A new block goes behind the last one** in the code file. Only `collect` of part 6 deletes a row, and it writes a new file, so a file has no free place to take. The request writes the file to the disk before it adds
  the rows, so a row never names a block that a loss of power took away, and the server needs no check of the blocks at its start.
- **The list `LIST_TESTS`** has each function without arguments, which a request adds when it writes the state of its answer `ASK_FUNCTION`. A rename does not change the slot, so a function that gets
  the name `test_…` is in the list.
- **The libraries.** The list `LIST_LIBRARIES` has the libraries that a check read, and the table `libraries` keeps the version of a file with its size and its time. So a request reads a file only when
  it changed. When a request opens a program and a version is new, it writes a new check of the same program.
- **A test of a library** in `NewServerTest.jl` builds a library of C, and builds it again with another result. A test that calls it and that the program declares as pure then runs again.
- **The comparison** got random tests: tests that pass, fail, stop, or can not run, which call a random function or read a random constant. 40 rounds of 300 commands gave no difference, with 5,130
  tests that passed, 7,267 that failed, 1,189 that stopped and 4,236 that could not run. 1,573 tests ran, and 860 functions were compiled.
- **The usage text** of `main` has a line about the results of the tests, and the new server has it too.

#### What part 5 gave

All choices are proposals of the assistant, made in the work.

- **The queries** `uses`, `list` and `compare` give the answers of the server in Julia, with the same limit of 10,000 characters. `find_open_uses` takes the number of a name with `get_number!`, so `uses` finds a
  name that the memory of the request does not have yet.
- **A change of the server in Julia,** which the comparison found: `compare` sorts the changes by their slot and then by their thing, so two changes with one slot have one order.
- **`merge`** does what the server in Julia does. A source that is an ancestor of the target gives no change. When the base is the program of the target, the branch moves. Else the request merges the
  things that changed since the bases, and writes a program with two origins. A recursive query of SQLite finds the bases. In the server in Julia, `can_move` has no effect, because `find_bases` gives
  the target as the base anyway.
- **`run`** is the request of the run, which stays with its client. It waits with `poll` for the client and for a change of the file `news`. A request that adds or moves a branch writes one byte into
  `news` after its commit, with the flag `has_news` of the store. A copy of the request makes each message, so a fault in it gives a refused line, and the program runs on. A file for each branch in
  `runs/` has a lock: a run holds it shared, and `delete-branch` takes it alone without a wait, so it refuses while a program runs with the branch. These are new mechanisms of the server in the
  language ([decision 79](../../documentation/design/architecture-decisions.md#79-a-program-that-runs-learns-of-a-new-program-from-a-file)).
- **`use_code!` takes signatures,** and gives the code that calls a function of each signature from outside: `run` needs two, one for `make_state` and one for `advance`.
- **`explain`** makes the traced code with `use_code_of_kind!`, and gives `giulia compare-test-runs` the request that the server in Julia gives. The search for a program where the test passed starts at
  the first program that got the name of the test, as in the server in Julia. The comparison found this: a second thing can define the same test later.
- **The comparison** got random queries after 30 % of the commands, merges as 5 % of the commands, and `explain` of a random test after 10 % of the commands. 28 cases of `ExplanationTest.jl`, among
  them a run over its time, a full stack, a crash and C functions, gave the same answers on both servers. 40 rounds of 300 commands from seed 8000 gave no difference in 88 s, with 1,098 `explain`,
  1,436 `uses`, 1,400 `list`, 770 `compare` and 634 `merge`, of which 307 had conflicts. No `explain` needed more than 2 s, so the limit of the search did not cut one.

#### What part 6 gave

All choices are proposals of the assistant, made in the work.

- **`save`** writes the files of the server in Julia, in the same order: first `hash` with a line that says that a save did not end, then the files, then the deletions, then `hash`. The server in
  Julia lets one save at a time write with a lock in memory. The server in the language has a lock of the file `saves` in the store, which a request takes alone before it reads the folder.
- **The folders** are read with `opendir` and `readdir` of the system (`server/System.gl`). A link and an entry of unknown kind ask `stat`. A save skips a folder whose name starts with `.` and a
  link to a folder, as the server in Julia does.
- **A fault of a write** refuses the request with the text of the system for the fault: "the folder F can not have the files: …".
- **The comparison** saves as 5 % of the commands into one folder for each server. Before a save, it changes a file in 10 % of the cases, writes conflict marks into `hash` in 5 %, and removes
  `hash` in 5 %. After the save, it compares the files of both folders. 40 rounds of 300 commands from seed 9000 gave no difference in 122 s, with 589 `save`.
- **`load`** reads git as the server in Julia does: `rev-parse` and `rev-list` run as programs, and one process of `git cat-file --batch` gives the objects. The request reads the head line of
  each object byte by byte, and then the bytes of the object. Each commit gets its program in a transaction of its own, so a load that fails at a later commit keeps the programs of the
  commits before it, as in the server in Julia. `store_program!` writes a program and its check without a move of a branch, and `write_program!` calls it.
- **A fault in an older commit** does not end the request: the functions of the load return the text of the fault, and the commit stands for the programs of its parents. A fault in the
  commit that the agent names ends the request. An error in a text of the files ends it too, as in the server in Julia.
- **The short numbers:** the server in Julia counts them on after each edit that the compiler accepted, also when the load then reads more files again. The load counts the same way in
  its request, and starts each edit after the larger number of the count and of the store.
- **Two changes of the server in Julia,** which the comparison found:
  - The places that a load takes from the second parents of a merge are in the order of the long numbers of their things. `take_places!` draws numbers by chance for each group in
    the order of the things, so the order of a `Dict` gave other keys.
  - The changes in the answer of an edit or of `merge` come in the order of their slots, and two changes with one slot in the order of the long numbers of their things. A load can give
    a program a second thing with the same name, such as a test that went away and a new one with its name.
- **The comparison** makes both save folders git repositories, which get the same commits with fixed dates and names: after half of the saves, `git commit-tree` makes a commit after the
  last one, after another one, or with both as parents. After 4 % of the commands, a branch or a new branch loads `HEAD`, `HEAD~1`, one of the commits, or a wrong name. After a refused
  save, the agent takes a folder without files. Two testsets of `NewServerTest.jl` have the cases of `LoadTest.jl`: two stores, a merge of git, the places of the second parent, files that
  are no program, a skipped commit, and a folder in the repository. 40 rounds of 300 commands from seed 10000 gave no difference in 134 s, with 440 `load`: 221 good ones, 6 skipped
  commits, and 31 commits with two parents. The whole suite of tests passes: 31 files, 68,334 checks.
- **`collect`, points 1 to 5 of its design below,** gives the answers of the server in Julia. The count of the blocks depends on the copies of functions: the first
  case of `CollectTest.jl` deletes 5 blocks without copies and 15 with them, in both servers. The comparison collects after 1 % of the commands. After a start with
  other settings, the server in the language has other blocks and other results, so the comparison then removes their counts from the answer, as it does the
  counts of compiled functions. 40 rounds of 300 commands from seed 11000 gave no difference in 72 s, with 115 `collect` that deleted 3,510 programs.
- **The numbered code files** (point 6 of the design below, [decision 80](../../documentation/design/architecture-decisions.md#80-the-code-file-has-a-number-and-collect-writes-a-new-one)):
  - The start of a run names the code file, and a message can name a new one. So `runtime/ProgramRun.c` and the server in Julia change: the server in Julia names its file
    `code` at the start, and its messages name no new file.
  - A message with a new file gives each slot of the run, and the place of the code that calls `advance`. The run compares the keys of the blocks, not their places, to name
    the functions whose code changed.
  - `explain` makes its four uses of code again when they come from two files. A new store makes `code-1` when the server starts. The store has the form 103.
  - Two deviations from the rule of section 8, which says that the blocks keep their old places and that a process that runs keeps the old file until it ends: the blocks
    get new places one after the other, so the file gets smaller; and a program that runs takes the new file with the next program of its branch, so the old file can go
    before the run ends. No block is written over while a process can call it, which is the reason of the rule.
- **`users`, `places` and `readers`** get only the rows of what stays, as section 8 says: `collect` writes them again from the contents and the places of the changes that
  stay, and from the records that stay. The server in Julia has no such tables. A test shows that a branch that went away leaves no row in them. The whole suite of tests
  passes: 31 files, 68,364 checks.
  - Tests: in the first case of `CollectTest.jl`, the code file stays smaller than twice its first size after 25 more collects, and each block has its bytes. A run keeps its
    file until it takes a new program, and the next collect deletes the file. Three agents test while one edits and collects, and no request is refused. A probe showed that
    these tests do not reach the repeat of a request whose block went away: the time between the read of the places and the lock is too short.
  - The comparison: 40 rounds of 300 commands from seed 12000 gave no difference in 185 s, with 118 `collect`. The rounds from seed 11000 gave no difference again, with
    the same commands, in 135 s. The load average of the machine was 64 at the start of this run, so the time does not compare with the 72 s before the code files.

#### The design of `collect`

The design above fixes two rules: `collect` keeps each answer that the program of a branch uses, and it writes a new code file, which a process that runs keeps
until it ends. All other choices are proposals of the assistant. The answer is that of the server in Julia: the programs, contents, blocks and results that
went away and that stay.

1. **The programs.** The kept programs are those of the server in Julia: the program of each branch and of each save, and each program from which a merge can
   start (`find_needed_programs`). A kept program gets the nearest kept programs that it was made from as its origins, and the largest of them as its parent.
   When the parent changed, its changes are computed again from the parent: one row for each part that differs. All of them are computed before a row
   changes. Then the lines are made again in the order of the numbers: a program goes on with the line of its parent when the parent is the last one there,
   as a new program does. The rows of a program whose line changed get the new line. The other programs, their origins and their changes go away.
2. **The checks.** The checks of a kept program stay. A check whose parent went away gets all states of its questions and no parent, as the first check
   of a store has. The lines of the checks are made again as those of the programs. The records that no state names go away.
3. **The contents** that no change names go away. The texts stay, because many tables name them.
4. **The code.** A block stays when it is the code of a function of a branch, or the code that calls the tests. So `collect` asks for the answer `ASK_CODE`
   of each slot of the table `slots` in the program of each branch. A slot that never had code has no block, so it needs no answer.
5. **The results** stay when they answer a test of a branch with the code that the branch has. The runs without a result go away.
6. **The code file.** The table `code_file` of the store has the number of its code file: `code-1`, `code-2`, and so on. A request reads the places of its
   blocks and the number of the file in one state of the store. It opens the file with a shared lock, and holds the lock until its end, so the processes
   that it starts, also a program that runs, can open the file by its name. When `collect` deleted a block, it writes the blocks that stay into a new file,
   one after the other, and gives the store the new number and the new places in its transaction. After its transaction, it deletes each older file whose
   lock it gets without a wait. A request whose file or block went away gets its code again in a newer state. A program that runs takes a new file only
   with a new program of its branch: the message then names the file and gives the whole table. Until then, its old file stays.

**Rejected:** one file `code`, which `collect` replaces. A request whose state of the store is older than the replacement then reads a block that
`collect` took away, at a place that is empty in the new file. Also rejected: places that a later block takes again, as the server in Julia does. A
process that runs can still use the old block, and only the server in Julia knows these processes, because it has them in its memory.
Also rejected: the blocks that stay at their old places in the new file. The file then never gets smaller, and a request must read all its places in
one state anyway.

#### The design of part 7

Written on 2026-12-18, before the work. All choices are proposals of the assistant.

1. **The proof of the store,** with the 10,000 random edits of step 6: the kind `store` of `run-comparisons.jl`. A round sends the random commands of
   `ServerComparison.jl` to the server in the language alone, with a start again after 2 % of the commands and `collect` after 1 %, until the edits of all
   rounds reach 10,000. Two checks:
   - After each command, no new row of `records` has the same question, reads and answer as an older row that the compiler looked at. Such a row is an
     answer that the compiler made although the store had it, because the search of the request did not find it. A question looks at the 8 newest records
     that start with its first read and the answer of that read (`LARGEST_RECORD_COUNT`), so an equal row with 8 or more such records between the two is
     the bound of the search and no fault.
   - At the end of each round, each branch goes through `save` and `load` into a new store. Each answer of the new store must be the answer of the same
     question in the kept store, with the same text. The kept answer is the newest one in the line of the check of the program.

   A record that fits but that the compiler refuses gives no new row. When the new answer is equal, no check sees it, and measure 7 of section 9 finds it.
2. **Faults in each kind of process:** a testset kills a request while it writes, a compile process, a process of the tests, the copy that makes the
   message of a run, and the keeper, each with `SIGKILL`. The answer of the killed request says what went wrong, the other requests answer as before, and
   the store keeps each block and each answer: the checks of 1 hold.
3. **The measures:** `run-measures.jl` gets the option `--server language`, so the eleven limits of the first plan are measured for both servers, one
   after the other, with the load of the machine. These limits have the measures of parts 2 and 3, the cost of a look at each test (the program with
   1,000 tests), the queries of the whole program, and measure 9 of section 9. Measures 2, 3 and 8 of section 9 come in the same script. Measures 1, 4,
   5, 6 and 7 need the compiler and its tests in the store, so step 8 makes them.
4. **The documents:** the server in the language becomes the one that agents use. **The owner, 2026-12-22:** this does not wait for the limits that do
   not hold. The README, the guides and `system-anatomy.md` say how to build and
   start it, and the server in Julia stays only for the comparison until the plan without Julia removes it.

#### What part 7 gave

- **The documents make this server the one that agents use** (item 4, 2026-12-22). The assistant tested the commands of the README in a new clone, with no
  Julia in them. With a load of 22 on the machine, the first start took 7.6 s, and the next one 0.1 s. The test found that the numbers in the README were those of the server in Julia:
  in a store of this server, the programs 2 and 3 are the branches `server` and `tools`, so the first edit gives the program 4. The README has these numbers now, and
  the times of this server. The run `times --only cycles` made 100 edits in each program, on 6 processors with a load of 19. The median was 13 ms in the example,
  77 ms with 10,000 functions that do not reach the edited one, 91 ms when all of them reach it, and 305 ms when its caller `advance` reaches all of them.
  Only the last one is over its limit of 100 ms.
- **The proof of the store holds.** 36 rounds of the kind `store` from seed 13000 gave no difference in 91.9 s, with a load average of 7 to 11:
  10,649 edits (5,809 `set`, 1,134 `rename`, 772 `delete`, 793 `move`, 1,259 `bind`, 537 `merge`, 345 `load`), 204 starts again, 91 `collect`, and
  19,561 answers of a new store that are equal to the kept ones. 190 questions were only in a new store: a check made again after a start with other
  settings has no parent, so it asks only some questions.
- **The search of a question has a bound, and the first run found it.** The first run of 36 rounds gave 4 rounds with an answer that the compiler made
  again. In the round of seed 13019, question 43564 had 13 records with the same start, and the compiler looked at the 8 newest
  (`LARGEST_RECORD_COUNT`). The equal record was older than these 8. The check now counts only an equal row with fewer than 8 such records between the
  two, and the 4 rounds then gave no difference. A check after `collect` can not count the records that were between the two rows, so each row gets its
  check only after the command that made it.
- **Each kind of process can get `SIGKILL`, and it stops only its own work.** The testset "a process of the server that gets SIGKILL stops only its own
  work" of `NewServerTest.jl` finds the processes in `/proc`, and stops each one with `SIGSTOP` before the kill, so that the kill hits a process that is
  still at work. A process that ended before the stop gives a new edit, at most 20 times.
  - A compile process: the edit is stored, its answer has under `tests` "the machine code of … or of a function after it: the process ended with the
    signal 9", and the next `test` compiles the function again.
  - The process `run-tests`: the answer has "the run process stopped with the signal 9" under `tests`.
  - A request that holds the lock of SQLite for a write: `/proc/locks` shows the lock of byte 120 of `store.sqlite-shm`. The test kills a `set` and a
    `collect` at depth 1, and the copy for the tests of a `set` at depth 2, until each kind has 3 kills or 40 tries. In a run of the test, 10 kills of a
    `set` came in its write of the program, and each left the old program whole. The two functions with the mark of the edit always have the same mark.
  - The copy that makes the message of a run: the run gets the refused line "a fault in the server: the process of the update ended with the signal 9",
    and takes the next program.
  - The keeper: the requests go on. `set`, `collect` and the check of the blocks give what they gave before.

  After the kills, `test main` passes, a `collect` leaves one code file, and each block has its bytes. The file passed 6 times alone and 12 times with
  three processes at the same time.
- **A change of the server, a proposal of the assistant:** the server sends the fault answer also when the process of a request ended with the signal 9.
  Before, the agent got "the server gave no answer". The server itself sends this signal only when the agent left, and then nobody reads the answer; the
  system sends it to a process with too much memory, and then the agent must know why. The server writes no line about the signal 9 to its error output.
- **The keeper, a proposal of the assistant that is not built:** the server watches the keeper with a `pidfd`, as it watches a request, and starts a new
  one when it ends. This needs a fourth kind of event. Without it, the last request that closes the store brings the log of SQLite into the database,
  which costs about 3 ms for each request, and the keeper stays as an ended process that nobody waited for until the server ends.
- **A race in a test of part 6:** "a program that runs keeps its code file until it takes a new program" failed one time with three processes of the
  tests at the same time. After the test ends the run, the request of the run can hold `code-2` for a short time, and then `collect` keeps the file. The
  test now waits until no process holds a lock of `code-2`, at most 10 s. The failure did not come again in 24 runs of this testset alone.
- **The measures of the first plan and of section 9,** with `run-measures.jl 10000 --server language` and `--server julia`, one after the other. The table has
  the second run of each server, with a load of the machine of 4.1 and 8.0 on 32 processors. The first run, with a load of 3.6 and 5.2, gave times that
  differ by at most 10 %, and the same limits that do not hold, but measure 2 with `advance` that reaches all: 95.9 ms. A time is a median in ms.

  | | Measure, 10,000 functions where it says so | Language | Julia | Limit |
  |---|---|---|---|---|
  | 1 | from the edit to its results, the example | 7.6 | 3.7 | 50 |
  | 2 | the same with 10,000 functions, `advance` reaches all | **102.4** | 34.5 | 100 |
  | 2 | the same, all others reach `wrap` | 50.7 | 14.8 | 100 |
  | 2 | the same, no other reaches `wrap`, with 999 tests that the edit does not reach | 20.7 | 12.2 | 100 |
  | | the first edit with its tests, all others reach `wrap` | 4.3 s | 1.54 s | |
  | 3 | memory that one of 16 programs has alone, 10,000 functions | 200 kB | 200 kB | 1,024 kB |
  | 4 | copies of the machine code in their memory | 1.0 | 1.0 | 1 |
  | 5 | from a failed test to its report, the example | 12.9 | 7.9 | 100 |
  | 5 | the same, `advance` reaches all | **205.8** | 55.5 | 100 |
  | 6 | a rename of a function with 1,000 callers | 1.1 | 1.1 | 10 |
  | 7 | from an edit of an older program to its results, 1 and 20 edits by others | 48.8, 52.8 | 31.4, 30.6 | 100 |
  | 8 | `save` after an edit | **286.9** | 33.8 | 50 |
  | 9 | `load` into an empty store | 1.83 s | 2.01 s | 5 s |
  | | `load` of one more commit | 594.2 | 108.7 | |
  | | `load` of 100 commits in one command | **fault** | 47.8 for each | |
  | 10 | `show main wrap`, and with 3 things | 1.2, 1.3 | 0.3, 0.4 | 10 |
  | 10 | `uses main wrap` | 1.3 | 0.3 | 10 |
  | 10 | `list main`, and `--in main.gl` | **92.8, 92.8** | 1.2, 1.5 | 10 |
  | 10 | `list main position` | **206.2** | 3.8 | 10 |
  | 10 | `compare main other` | 4.0 | 4.5 | 10 |
  | 11 | `set --whole` after a change of one function | 246.1 | 99.7 | 250 |
  | | `show` of the whole program | 204.6 | 12.4 | |
  | 12 | an edit that no test reaches: measure 2 of section 9 | 2.0 | 2.6 | 10 |
  | 13 | memory that the server has alone between two requests, without pages of files: measure 3 of section 9 | 180 kB | 198,260 kB | 40 MB |
  | 14 | memory that one more compile process has alone at the first look: measure 8 of section 9 | 44 kB | | 512 kB |
  | 15 | the same for one more process of the tests | 36 kB | | 512 kB |

  Measure 13 also found clean pages of files that no other process mapped: 46,456 kB in the server in the language, nearly all of LLVM, and 88,668 kB
  in the server in Julia. The system can drop these pages, and a second server shares them, so the limit counts only the other pages. In the first
  run the script counted them too, and gave 46,664 kB. Measures 1, 4, 5, 6 and 7 of section 9 need the compiler in the store, so step 8 makes them.
- **The causes of the limits that do not hold, from profiles.** On the owner's word "before we change the algorithm, let's figure out why it's slower",
  `perf` recorded the requests of a build of the server with frame pointers, in a folder apart. The machine code of the server is a map of the file
  `seed/code`, and `seed/table` with `slots` gives the function of each offset. Each share is the part of the samples where a function is on the stack.
  The server in Julia runs the same functions of the compiler, but it keeps their results in its memory between requests. A request of the new server
  starts with an empty program, and builds again what it needs:
  - `list main position` and `show main`: `list_definitions!` 50 %, with `load_members!` and `sort_members!`, which load each of the 10,000 things
    and keep their texts; `make_shown_definition` 33 %, which prints each definition again; `read_definitions` 19 %, which parses the stored text of
    each definition again. SQLite has 37 % of the leaf samples in these steps, the kernel about 14 %. `save` prints the whole program too.
  - An edit when the tests reach all 10,000 functions: `find_reached_slots` 60 %. For each reached function it asks the code answer, reads its text
    from the store, and enters the whole text into the name table of the request (`get_answer_text!` in `server/ProgramStore.gl`), where
    `compute_text_hash` alone has 23 %. Then `read_code` parses each text to find the functions that it calls. In the server in Julia,
    `get_answer_text!` reads an array. The use of the code keys has 22 %, most of it the compile of the changed function.
  - An edit of `wrap` when all others reach it (in the limit, but 3.4 times the time of Julia): `mark_readers!` 70 %, which loads each question that
    reads a changed answer, and each reader of these, with its record from the store.
  - The first `set` of 10,000 functions: `find_change_kinds` 59 %. `is_said` in `server/EditAnswer.gl` compares each changed thing with each other
    one, so 10,000 new functions make about 10^8 comparisons. `list_edited_things` has two more searches through lists (`has_number`, `has_text`).
    The server in Julia uses a `Set` in these places; the language has none, and the port made them searches through lists.
  - The `load` of 100 commits failed with "the run used 4294967296 bytes of memory". The runtime has no garbage collector yet (plan C), so a request
    keeps the memory of each commit: at least 40 MB for each commit of 10,000 functions on the average, because 100 commits passed 4 GB. Each commit
    has a transaction of its own. No profile was made for it.

  Not shown: whether the machine code of the language is slower than that of Julia for the same function. Julia parses the 10,000 functions in 93 to
  126 ms. The first `set` of the new server took 4.2 to 7.9 s without `perf` with a load of 31, so its share of `read_definitions` gives no exact time.
  The owner, 2026-12-18: [the plan of executables](a-program-becomes-an-executable.md) needs the server, and when it is done, it will make the server
  faster too.
- **Proposals of the assistant for these causes, for the owner to decide.** Section 9 says that the owner decides how to continue when a limit does not
  hold.
  - The searches through lists in an edit of many things: a `NumberMap` by the number of the thing, as the server already uses in other places. This
    changes no answer.
  - `get_answer_text!`: keep the text of an answer by its number in the store, without its entry in the name table, when nothing searches it by text.
  - The work that a request builds again from the store, for a whole program and for the readers of a changed answer: a holder of a program, which
    keeps the things in memory, with requests as copies of it, as "What can go wrong" proposes. It is a new kind of process.
  - Until plan C, a copy of the `load` request for each commit, which gives its memory back at its end.
  - Part 7 item 4 makes the server in the language the one that agents use. **Decided by the owner on 2026-12-22:** it does not wait for these limits.
    They stay goals, and step 4 of [the plan of the holder](../done/a-holder-keeps-the-program-of-a-branch.md) and
    [the plan of the measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) work on them. The reasons: in the first comparison with agents, in a small
    program, 95 % of the time was the model. And until the switch, many changes go into two servers: 23 of the 215 commits from 2026-12-19 to 2026-12-22.
- **The fixes of the two faults of the port.** The owner said yes to the first two proposals, and they are done:
  - `server/EditAnswer.gl`: `find_said_changes` puts the number of the thing and the kind of its change into a `NumberMap` once, and `is_said` asks
    it. `list_edited_things` uses a `NumberMap` and a `TextTable` in place of the searches through lists.
  - `server/ProgramStore.gl`: `get_answer_text!` keeps a text from the store by its number in `read_answer_texts`, without an entry in the name table.
    A text that the compiler computes gets its number in `get_answer_number!`, which asks the store when the text is not in the table.

  The checks after the fixes: the tests of the new server (166 pass), 12 rounds of the comparison of the servers from seed 14000, and 12 rounds of the
  proof of the store from seed 15000 (5,595 compared answers), each with no difference.

  The load of the machine rose from about 3 to about 30 in each of the two measure runs after the fixes, so the later measures of a run give no
  comparison. For example, `list main` took 86.3 ms in one run and 164.8 ms in the other. The first measures of both runs agree. A comparison in turns
  of a build from before the fixes and a build after them, 20 requests each, gives the effect under the same load:

  | Request, 10,000 functions | Before the fixes | After the fixes | Server in Julia |
  |---|---|---|---|
  | measure 2, an edit, `advance` reaches all | 102.4 ms | **66.7, 65.6 ms** | 34.5 ms |
  | measure 2, an edit, all others reach `wrap` | 50.7 ms | 44.4, 44.2 ms | 14.8 ms |
  | measure 2, an edit, no other reaches `wrap` | 20.7 ms | 17.0, 17.1 ms | 12.2 ms |
  | the first edit with its tests, `advance` reaches all | 8.04 s | 5.49, 5.57 s | 5.84 s |
  | the first edit with its tests, all others reach `wrap` | 4.07 s | 1.21, 1.22 s | 1.53 s |
  | the first edit with its tests, no other reaches `wrap` | 4.49 s | 1.61, 1.69 s | 1.99 s |
  | in turns: an edit, `advance` reaches all | 94.4, 91.9 ms | 68.4, 67.6 ms | |
  | in turns: `set --whole` | 220.2, 215.7 ms | 219.0, 214.9 ms | |

  The times "in turns" come from the build with frame pointers, with `perf`. A profile of `set --whole` after the fixes has under 1 % in the changed
  functions. So measure 2 holds now for each program. These limits still do not hold, with the causes above: measure 5 when `advance` reaches all
  (174.2 ms in the run with a load near 3 at its start), `save`, the three `list` requests, `set --whole` under load, and the `load` of 100 commits.
- **A copy of `load` for each commit.** The owner said yes to the fourth proposal, and the owner said that the work lands now, because the plan of
  executables needs the server. `load_commit_in_copy!` in `server/LoadAnswer.gl` gives each commit its program in a copy of the request, as the copies of
  the tests and of a run message do. The copy gives back to the request, as fields of one text: why the files are no program, the last program and its
  files, the last short number, and the hashes of the new objects of git. A copy that refuses the request, for example with the errors of a file, answers
  the agent itself and gives back no byte, so the request ends too. The testset "a copy of load that gets SIGKILL stops the load, and the store keeps each
  program whole" kills the copy while it holds the write lock of SQLite. Its first form looked for any process under the request without the command of
  git, and hit each time a process of git before its `exec`, which still has the command of the server.

  The measures of the server in the language after it, with a load of the machine from 1.5 at the start to 1.6 at the end, so the first clean run of all
  measures:

  | Measure, 10,000 functions | Value | Limit |
  |---|---|---|
  | 2, an edit: `advance` reaches all, all others reach `wrap`, no other reaches `wrap` | 65.7, 44.2, 17.0 ms | 100 ms |
  | 5, a failed test to its report, `advance` reaches all | **174.5 ms** | 100 ms |
  | 7, an edit of an older program, 1 and 20 edits by others | 39.4, 40.3 ms | 100 ms |
  | 8, `save` after an edit | **245.4 ms** | 50 ms |
  | 9, `load` into an empty store | 1.65 s | 5 s |
  | | `load` of one more commit: 501.2 ms; 100 commits in one command: 264.0 ms for each | |
  | 10, `list main`, `list main --in main.gl`, `list main position` | **78.9, 81.8, 171.6 ms** | 10 ms |
  | 11, `set --whole` after a change of one function | 211.5 ms | 250 ms |
  | | `show` of the whole program: 176.4 ms | |
  | 12, 13 | 1.9 ms, 168 kB | 10 ms, 40 MB |

  The `load` of 100 commits works now. The server in Julia takes 48 to 79 ms for each of them. The limits that do not hold have one cause: each request
  reads the program from the store again.
- **A difference that the store proof found, from before this work, and its fix.** Seed 17009 of the kinds `store` and `servers` gave a difference with
  the server in Julia: the new fields of a struct got other long numbers. The code of main without the copy of `load` gave the same difference. The cause
  was the seed of the tests, `GIULIA_SEED` plus the largest number of a program in the store:
  1. An edit of the branch `b3` made program 42 and gave a new thing the first number of its seed, `~vqmbyk5wp8`.
  2. `delete-branch` and `collect` deleted program 42. So the largest number went back to 41, and the next edit had the seed of program 42 again.
  3. The server in Julia knows only the numbers of the programs in its store, and gave `~vqmbyk5wp8` to a new field. The server in the language keeps
     each text in the table `texts` after `collect`, so `is_new_name` refused the number, and the fields got the next numbers.

  With a seed from `/dev/urandom`, two edits do not get one seed. The seed of the tests is now `GIULIA_SEED` plus the counter of `AUTOINCREMENT` of
  `programs`, in `draw_edit_seed` and in `compare_servers`. The counter has the programs that `collect` deleted, so no two edits get the same seed. After
  the fix: seed 17009 of both kinds, 12 rounds of `servers` from seed 18000, 12 rounds of `store` from seeds 17000 and 19000, 6 rounds of `exchange`
  from seed 20000, and the whole suite (68,402 checks) give no difference.

  Not changed: the server in Julia can give a new thing the number of a thing that `collect` deleted, and the server in the language can not. With
  numbers from `/dev/urandom`, a new number is the number of one given deleted thing with a chance of one in 26 × 36^9, about 2.6 × 10^15.

#### What can go wrong

- **A query that reads the whole program** loads it from the store. Today it is in memory, and `list main position` takes less than 10 ms with 10,000 functions. If the new server breaks this limit, a second holder can keep
  the things of one program in memory. The requests would be copies of it. Part 7 measures this first.
- **SQLite in a copy.** A process must not use a connection that another process opened. So the server itself never opens the store.

## 9. The proof and the measures

**The proof.** The generator of the first plan gets the new language. It makes 10,000 random edits,
and 200 random edits of the compiler itself. After each edit, the system computes all answers again
with an empty store, and each answer must be equal to the kept one. The test results must also be equal
to those of stock Julia. One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Nobody measured them.

| | Measure | Limit |
|---|---|---|
| 1 | time from an edit of one compiler function to its test results, without the time of the tests, median of 100; the same for 100 edits of small functions | 50 ms |
| 2 | time to check the records after one edit, in a program with 10,000 functions | 10 ms |
| 3 | memory that the server has alone between two requests | 40 MB |
| 4 | first compile of the whole compiler with an empty store, with 16 processes against 1 | 8 times faster |
| 5 | compile of the compiler by itself, without the time in LLVM, against the same compiler in Julia after its first run | 1.2 times the time of Julia |
| 6 | growth of the store for each edit of the compiler, mean of 200; the size of all answers with their records, for the compiler and for a program with 10,000 functions | a report |
| 7 | questions that were computed again with an equal answer, for each question | a report, which finds questions that read too much |
| 8 | memory that one more test process has alone, and one more compile process before its work | 0.5 MB |
| 9 | time from a test that failed to its report, without the time of the two runs | 100 ms |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 10. What comes after

1. **The reactive cells of the editor**, 1,820 lines of projectured. They add abstract types with a
   method that the program selects when it runs, closures, type parameters, exceptions and a garbage
   collector. Step 1 of this plan prepares their design. The window adds the rest of the C calls and the
   holders with libraries and with a prepared state.
2. **The macros.** The owner decides between no macros and macros with limits. The design of section 3
   allows a limited form: the expansion is a question, so it has a record. The count of 2026-12-16
   found about 800 uses of `@document` and about 1,150 uses of `@computation` in the editor and the
   IDE.
3. **The kernel of the editor**, then the platform with a window, then the simulation IDE.

## 11. Risks

- **The compiler is not like the editor.** It has no closures and no methods that the program selects
  when it runs. In the editor and the IDE, about 23 % of the typed struct fields have the type `Any`
  (count of 2026-12-16). Step 1 looks at this case before the compiler exists.
- **A fault that hides.** A compiler with a fault can compile itself to equal bytes and still be
  wrong. So the proof also compares with stock Julia, and the way through Julia stays in the tests.
- **The second run can differ.** The report of section 7 needs a test that does the same again. Step 5
  counts the tests of the compiler that do not.
- **The speed.** The probe of section 5 is a small program. The real compiler also makes texts and arrays, which
  the probe does not. Measure 5 shows the result for the real one.
