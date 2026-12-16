# The compiler compiles itself

> **Status (2026-12-16):** written, not approved. No step started. It starts after
> [the first prototype](the-smallest-language-runs-the-whole-cycle.md) is complete.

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

The decisions of the first plan stay, and also its two open points. All other choices in this plan are
proposals of the assistant.

## 3. The compiler records what it reads

The owner asked whether the compiler needs a reactive layer, as projectured has, so that the tracking
of dependencies is automatic. The proposal is yes, with one change: **a stored record takes the place
of a live cell.**

### The problem

The prototype has a written rule for the key of a function. A person or an agent must keep the rule
equal to what the compiler reads. If the rule forgets one thing, the system keeps wrong code and gives
no error. This fault already occurred once: the first form of the rule forgot the layout of a result.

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
  callers again. The small question `kind` corrected this. The measure of section 8 finds such cases.
- **The check must start at the edit, not at the tests.** The probe checks each record of the
  program, from the top. In a program with 10,000 functions this took 45 to 128 ms for each edit, in
  three runs on a machine with other work. So the store keeps the readers of each question, and the check goes from the changed definition up. It
  stops at each equal answer.

### A function that calls itself

A question that is open and is asked again has no answer. The function then needs a written result
type, as in the first plan. The answer is an error, and the store does not keep an answer from such a
circle.

## 4. The language grows

The list holds what a compiler needs, and no more. If the compiler needs a feature that is not in
this list, the work stops and the report names the feature.

| Part | New in the language |
|---|---|
| definitions | `mutable struct`; `const` with a literal value |
| types | `String`, `Vector{T}`, `UInt8`, `Int32`, `UInt32`, `UInt64`, `Ptr{UInt8}` |
| statements | `for` over a range or an array, `while`, `break`, `continue`, `x.field = value`, `v[i] = value` |
| operators | `&&`, `\|\|`, `!`, `!=`, `<=`, `>`, `>=`, `div`, `rem`, `&`, `\|`, `<<`, `>>>`, `xor`, and `==` on texts |
| arrays | `T[]`, `[a, b]`, `v[i]`, `length`, `push!`, `pop!`, `copy` |
| texts | a literal, `codeunit`, `ncodeunits`, `String(copy(bytes))` |
| numbers | a change of the type that is written, such as `Int(x)` and `UInt8(x)` |
| errors | `error(text)` ends the run |
| the outside | `ccall` with a literal name |

The rule "the same result as in stock Julia" holds for each part. These cases need care, and each one
gets a test:

- An index outside an array, a division by zero, and a number that does not fit end the run in both
  systems.
- Julia makes a new variable in each pass of a loop, when the first assignment is in the loop. The
  compiler rejects a read of such a variable after the loop.
- `String(bytes)` empties the array in Julia. So the language accepts only `String(copy(bytes))`.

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
- **C functions.** A C function has an entry in the program table, as each other function. The run
  process writes its address there at the start.
- **Tests that call C.** The store does not keep their results, because it can not see what C read.
  They run each time that the agent asks. The report counts them.

## 6. The server is a Giulia program

- **One loop.** The server is a running program of the prototype: `advance` waits for one request,
  answers it, and gives the next state. So the server takes an update of its own code between two
  requests, and no request is lost.
- **Many processors.** An answer depends only on its record, so each process can compute it. The
  server starts copies of itself (`fork`) and gives each one a part of the questions. The copies share
  the memory of the server and the LLVM library. Only the server writes the store.
- **A fault of the compiler** ends one copy. The server reports the question that failed, and
  continues.
- **The run process stays in C.** It maps the code, writes the tables, starts the copies and frees the
  regions.

### A new compiler becomes the server

The branch `server` names the compiler that answers the agents. An agent edits the compiler in its own
branch, and its tests run there. The branch `server` moves only when three things are true:

1. each test of the compiler passes;
2. the new compiler compiles itself, and its result compiles itself to the same bytes;
3. the proof of section 8 passes with 200 random edits.

The old compiler stays in the store. The way back is to move the branch back.

### The text in git

Git holds the text of the compiler, so that a person can read each change, and so that the system can
start from nothing. `giulia show main` writes the text, and `giulia set main` reads it. No new command
is necessary.

## 7. The steps

The number of steps is fixed. Each step ends with its tests green and one commit.

- [ ] **Step 1: the cost of the hard features.** The probe of section 3 gets the features that the
  editor needs and this plan does not add: a method that the program selects when it runs, type
  parameters, closures, and a struct that can change. This step makes no compiler.
  *Done when* a table as in section 3 shows, for each feature, what a new method, a new type and a new
  body reach. If one normal edit reaches all callers of a function, the plan stops for a decision of
  the owner. The compiler must not stand on a design that fails at the editor.
- [ ] **Step 2: the new compiler for the old language.** The reader, the checker, the text for LLVM and
  `ask`, in the subset of section 4. Julia runs it. It has its own reader, because the parser of Julia
  is not in the subset.
  *Done when* the tests of the prototype pass with the new compiler, it gives the 14 rows of section 3,
  and its reader agrees with the parser of Julia on 10,000 random programs.
- [ ] **Step 3: the new language.** Each part of section 4 with its machine code, the region, the
  blocks with constants, and the C functions.
  *Done when* each part gives the result of stock Julia, also in the cases that end the run, and the
  compiler accepts its own source.
- [ ] **Step 4: the compiler compiles itself.** Julia runs the compiler, which compiles its own source
  (result 1). Result 1 compiles the same source (result 2).
  *Done when* both results have the same bytes for each function, and result 1 passes each test of the
  compiler.
- [ ] **Step 5: the server.** The server of section 6 takes the place of the server in Julia.
  *Done when* the commands of the first plan give the same answers as before, no Julia process runs,
  and a fault in one copy stops nothing else.
- [ ] **Step 6: its own cycle.** An agent changes the compiler with `giulia set`, and the server takes
  the update.
  *Done when* rows 13 and 14 of section 3 hold for an edit of the real compiler, 8 agents change the
  compiler in 8 branches at the same time, and a compiler with a fault can not become the server.
- [ ] **Step 7: the proof and the measures.** Section 8, with a report in this plan.

## 8. The proof and the measures

**The proof.** The generator of the first plan gets the new language. It makes 10,000 random edits,
and 200 random edits of the compiler itself. After each edit, the system computes all answers again
with an empty store, and each answer must be equal to the kept one. The test results must also be equal
to those of stock Julia. One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Nobody measured them.

| | Measure | Limit |
|---|---|---|
| 1 | time from an edit of one compiler function to its test results, without the time of the tests, median of 100 | 50 ms |
| 2 | time to check the records after one edit, in a program with 10,000 functions | 10 ms |
| 3 | memory that the server has alone between two requests | 40 MB |
| 4 | first compile of the whole compiler with an empty store, with 16 processes against 1 | 8 times faster |
| 5 | compile of the compiler by itself, against the same compiler in Julia after its first run | a report |
| 6 | growth of the store for each edit of the compiler, mean of 200 | a report |
| 7 | questions that were computed again with an equal answer, for each question | a report, which finds questions that read too much |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 9. What comes after

1. **The reactive cells of the editor**, 1,820 lines of projectured. They add abstract types with a
   method that the program selects when it runs, closures, type parameters, exceptions and a garbage
   collector. Step 1 of this plan prepares their design.
2. **The macros.** The owner decides between no macros and macros with limits. The design of section 3
   allows a limited form: the expansion is a question, so it has a record. The count of 2026-12-16
   found about 800 uses of `@document` and about 1,150 uses of `@computation` in the editor and the
   IDE.
3. **The kernel of the editor**, then the platform with a window, then the omnet IDE.

## 10. Risks

- **The compiler is not like the editor.** It has no closures and no methods that the program selects
  when it runs. In the editor and the IDE, about 23 % of the typed struct fields have the type `Any`
  (count of 2026-12-16). Step 1 looks at this case before the compiler exists.
- **A fault that hides.** A compiler with a fault can compile itself to equal bytes and still be
  wrong. So the proof also compares with stock Julia, and the way through Julia stays in the tests.
- **Calls through the table.** The compiler makes many small calls. Measure 5 shows the price. A copy
  of a small function into its caller is not in this plan. With section 3 it is safe to add, because
  the caller then reads the body of the callee, and the record shows it.
