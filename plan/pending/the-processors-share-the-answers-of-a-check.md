# The processors share the answers of a check

> **Status (2026-12-26): a proposal of the assistant.** The owner ordered the plan on 2026-12-26 and approved nothing of it yet. Nothing is built. Each number says if it is measured or calculated.
> A place with "open" waits for a run. Section 11 has the questions for the owner.

## 1. The answer in short

**The question of the owner:** can the first `set` of a large program use all processors, with threads that have common memory in one form or another?

**The check does not need threads.** It needs only one thing from them: a processor must see the answers of the others at once. A small common part of the memory gives this to copies of the process, and the rest of the memory stays
separate. This is the idea of the owner from 2026-12-26: *"Consider maybe not sharing the whole heap but only a controlled part of it"*.

**The numbers against threads with a common heap,** for the program of the editor for one key press (5,515 definitions, main 21791fbb0, 8 processors, about 26 s):

1. **The check is 7.5 s of 26 s** (measured). With any number of threads, the whole `set` gets at most 1.4 times faster by the check, and at most 1.6 times with the plan of the tests (calculated).
2. **Threads win at most 0.7 s more than copies with a common part.** With 8 processors, the questions of the check need 0.9 s with perfect threads, without one lock and without one search for free memory. The copies need 1.4 to 1.6 s
   (both calculated from measured times). The change of the language for these 0.7 s of 26 s is the largest step that is open: step 5 of [the plan of the tasks](a-program-has-tasks-files-and-processes.md).
3. **A common heap has one search for free memory, which stops all threads.** Copies search each alone and at the same time. The share of the search in the check is open (run R2).

**The recommendation:** design A of section 4. The process of the request checks the program as today. Helper processes check the same program in another order and put each finished answer into the common part. When the request needs an
answer that is there, it takes it in place of a computation. The request never waits, and a helper that dies costs only time.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The first `set` of a large program must use all processors. The plan finds the best form of common memory, and says at the start what speaks against threads. | the owner, 2026-12-26 |
| 2 | The plan must consider a design that shares only a controlled part of the memory. | the owner, 2026-12-26 |
| 3 | A program of a user has tasks as in Julia: many tasks on a few threads, with shared memory. | the owner, 2026-12-17, [section 2 of the plan of the tasks](a-program-has-tasks-files-and-processes.md#2-what-is-decided) |
| 4 | The compile processes take their work from one shared list, the longest text first. | the owner, 2026-12-26, [section 5.10 of the plan of the check](the-check-of-a-program-uses-all-processors.md#510-the-proposal-for-step-4-one-shared-list-the-largest-text-first) |
| 5 | A check in copies of the process with the goal of 4 times faster is not possible. It needs a new reason before it comes back. | the owner, 2026-12-26, after [the probe](the-check-of-a-program-uses-all-processors.md#56-the-result-of-the-probe) |

All other decisions of this plan are proposals of the assistant:

| | Proposal | Rejected |
|---|---|---|
| P1 | Helpers are copies of the process of the request, made with `fork`. | Threads (designs B and C in section 4). |
| P2 | One mapping is common to the request and its helpers. It holds finished answers with what they read. It only grows, and nothing in it changes. | A common table of all questions with their states. Then each question needs a lock, and a worker must wait for another one. |
| P3 | The request answers all questions itself, in the order of today. It takes an answer from the common part as it takes a kept answer from the store today: it answers each question that the record read, and compares. | The request takes an answer without a comparison. A fault in a helper would then go into the store. |
| P4 | Nobody waits for an answer. When an answer is not there, a process computes it, also when another one computes it now. | A process waits for the other one. Two processes in the same circle of functions would then wait for each other. |
| P5 | The common part holds no answer of a circle of functions. Each process finds the circles that it meets itself. | One list of open questions for all processes. |
| P6 | The store gets its rows in the order of a walk over the records, and only the questions that a kept answer reads. | The order of the work, as today. It differs when an answer is taken. |

**The new reason for copies.** The old probe had two losses that this design does not have:

- *The copies did not see each other's answers.* With 16 copies they did 9.6 s of 20.5 s of work two times or more. Now a copy sees each answer about 1 µs after its end.
- *The copies gave all answers back at the end,* about 0.9 GB with 16 copies. Now the answers are already in the common part, and the request reads only their address.

The goal is also another one: this plan does not promise 4 times for the whole `set`. Section 3.4 says what is possible.

## 3. What the measures show

The programs and the runs:

| Name | Program | Run |
|---|---|---|
| **key press** | the program of the editor for one key press: 5,515 definitions, 3.4 MB, 130 tests | main 21791fbb0 with clocks and with a probe of the run of the tests, 8 processors, a machine with other work, one run on 2026-12-26 |
| **whole editor** | the converted text of the whole editor: 36,022 definitions, 20.6 MB, 2,156 errors | open (run R1): the commit 9eb952ad5 of the branch `less-live-memory`, because the memory of `main` is full after 4 GB; 1 processor |

### 3.1 The parts of the `set`

Measured, key press. The parts of the probe itself are not in the table.

| Part | Time | Processors |
|---|---|---|
| read the text and give the names their numbers | 1.0 s | 1 |
| the first check | 6.6 s | 1 |
| the second check, after the binder gave the fields their numbers | 0.9 s | 1 |
| the store | 3.1 s | 1 |
| the plan of the tests | 2.4 s | 1 |
| the texts for LLVM | 0.7 s | 1 |
| LLVM, 52 to 58 s of the processor | 10.2 s | 8 |
| the rest: run the tests, make the answer | about 1 s | 8 and 1 |

The table of [section 5.9 of the plan of the check](the-check-of-a-program-uses-all-processors.md#59-the-parts-after-the-two-repairs-and-what-llvm-does) has 6.9 s for the store on an older commit. Each table is one run, so run R2 measures it again.

**The whole editor:** open (run R1).

### 3.2 The longest chain of functions that wait for each other

The check asks questions, such as "which type does this function give?", and an answer reads other answers. With processors without end, the time of the check is the longest chain of answers that wait for each other. The table is calculated from the
reads in the store and from the measured time of each question.

| | key press | whole editor |
|---|---|---|
| questions | 113,182 | 515,498 |
| time of all questions on one processor | 7.3 s | 41 s, calculated with the costs of the key press; open (R1) |
| the longest chain | 0.30 s, 55 questions | 0.10 s with these costs; open (R1) |
| at most faster | 24 times | open (R1) |
| circles of functions | 0 | 259, the largest with 9 questions |

So the functions do not wait much for each other. The chain does not limit the check up to about 24 processors.

### 3.3 What helpers can gain

Calculated by a simulation with the 113,182 questions of the key press, their reads and their measured times. The model: 2 ms for each `fork`, 1 µs to publish an answer and 1 µs to find one, 0.2 ns for each byte, and 2 µs and 40 ns for each read when the request takes
an answer. Nobody waits. Each helper has its own random order of the functions.

| Processes | The questions of the check | Faster | Work done two times |
|---|---|---|---|
| 1 | 7.4 s | 1 | 0 |
| 2 | 4.2 s | 1.7 | 0.9 s |
| 4 | 2.3 s | 3.1 | 1.5 s |
| 8 | 1.4 to 1.6 s | 4.5 to 5.3 | 1.9 to 3.5 s |
| 16 | 1.1 s | 6.7 | 6.6 s |
| 8 threads, each answer computed one time, no lock, no search | 0.9 s | 8 | 0 |

- **The order matters.** When all helpers start at the same function, they do the same work. A random order for each one gives the numbers of the table.
- **The cost of one taken answer matters less.** With 5 µs in place of 2 µs the time with 8 processes is 1.6 s, and with 10 µs it is 1.8 s.
- **The common caches of the processors** can make each process slower. With all work 1.3 times slower, 8 processes need 2.0 s, which is still 3.6 times faster than one process alone. Run R3 measures the real factor. It is open.

### 3.4 What the whole `set` can gain

Calculated for the key press with 8 processors. The second column is for the case that a test makes only the machine code that it calls. This is a proposal on
the branch `code-at-the-first-call`.

| | All code | Only the code that a test calls |
|---|---|---|
| today, main 21791fbb0 | 26 s | |
| with the shared list for LLVM, which is approved | 22.3 s | 19 to 20 s |
| and helpers for the check | 16.4 s | 13 to 14 s |
| and helpers for the plan of the tests | 14.6 s | 11 to 12 s |
| and the store beside LLVM (step 4) | 11.9 s | 8.5 to 9.2 s |

## 4. Three designs

```julia
# The compiler asks a question about each function, such as the type that it gives:
type = ask(program, ASK_RESULT_TYPE, name)
```

Today one process has one table with all answers. `ask` looks into the table, computes a missing answer, and writes it into the table. The three designs differ in what the processors have in common.

| | A: copies with a common part | B: threads, each with its own heap, and a common part | C: threads with one heap |
|---|---|---|---|
| in common | finished answers | finished answers | everything |
| a worker is | a copy of the process | a thread of the process | a thread of the process |
| start of 8 workers | about 3 ms each at 200 MB, 40 to 59 ms each at 1.3 GB (measured on other programs) | a copy of the program into each heap, because each worker changes it | less than 0.1 ms each |
| the questions of the check with 8 processors, calculated | 1.4 to 1.6 s | as A at best | 0.9 s, and the search for free memory on top |
| search for free memory | each process alone, as today | each thread alone, but the run process must know many heaps | stops all threads |
| the language | no change | no change | `@spawn`, locks and atomic values: step 5 of the plan of the tasks |
| the run process | three small functions of C | about 60 variables of the process become variables of a thread, many heaps | the same variables, the stop of all threads, a search with many stacks |
| the compiler | almost no change | almost no change | each change of the table needs a lock or an atomic step; circles over two threads |
| a program with one thread | costs nothing | up to 2 % | up to 2 % |
| a fault in a worker | the request goes on | ends the request | ends the request |
| `fork` beside the workers | no problem: no process has two threads | a copy has only one thread | a copy has only one thread |
| risk | small | medium | large: races in the compiler |

**Design A is the smallest design that helps the check, and the recommendation.**

**Design B is not better than A in any row.** Each worker changes its table of questions, so each one needs a table of its own. `fork` gives it without a copy of the bytes, and a thread must make one.

**Design C is right for programs of users, and it stays there.** Decision 3 of section 2 stays as it is, and this plan does not use step 5 and does not wait for it. When step 5 is done, the compiler can get design C with one more plan. That plan then has the numbers of this one to compare with.

**What the sentence of the owner changes for a program of a user: nothing in this plan.** A rule "only a controlled part is common" for programs would make a race between two tasks impossible. But the editor has 257 lines with locks and 51 with atomic values, on objects that
all tasks see. They would need another form in Giulia than in Julia. So the assistant recommends the controlled part only for the compiler and the server (question 1 in section 11).

## 5. Design A in detail

```
   the process of the request                               helpers: copies of it, made with `fork`
   ┌──────────────────────────────────┐                     ┌──────────────────────────────────┐
   │ its own memory, as today         │                     │ its own memory: a copy that      │
   │ answers all questions,           │                     │ shares each page until a write   │
   │ in the order of today            │                     │ answers the questions in a       │
   │                                  │                     │ random order                     │
   └───────────────┬──────────────────┘                     └───────────────┬──────────────────┘
                   │ takes finished answers                                 │ puts and takes finished answers
          ┌────────┴────────────────────────────────────────────────────────┴────────┐
          │ the common part: answers with what they read, texts, and a table to find │
          │ them. It only grows. Nothing in it changes, and it has no address of a   │
          │ value outside of it.                                                     │
          └──────────────────────────────────────────────────────────────────────────┘
```

An example with two functions:

```julia
get_size(shape) = 2 * get_radius(shape)
get_radius(shape::Circle) = shape.radius
```

1. A helper asks for the type of `get_radius(Circle)`, computes `Int`, and puts the record into the common part: *the question, the answer `Int`, and what the answer read: the text of the function and the type of the field `radius`*.
2. The request comes to `get_size(Circle)`. It needs the type of `get_radius(Circle)` and finds the record.
3. The request answers the questions of the record: the text of the function and the type of the field. Both have the same answers as in the record. So the answer `Int` is right for this program.

Step 3 is what the compiler does today with a kept answer from the store (`compare_reads!` in [Question.gl](../../compiler/Question.gl)). It is the rule
[GAR-KEPT-EQUALS-NEW](../../documentation/rule/architecture-invariants.md#gar-kept-equals-new). So a taken answer needs no new rule.

### 5.1 The common part

- **One mapping with `MAP_SHARED`,** made before the first `fork`. So it has the same address in each process. It reserves addresses and takes memory only for what is written.
- **Two words are written by more than one process:** the end of the used room, and a place of the table. Each process takes room in blocks of 1 MB with one atomic addition. It writes a record completely, and then puts its address into the table with one
  atomic exchange. When another process was faster, its own record stays unused.
- **The run process gets three functions of C:** take room, put an address into an empty place of the table, and read a place of the table. The rest is code in Giulia in the server. The language gets no atomic values from this plan.
- **A text of the common part is a value** with the form of each other text. The search for free memory follows no address outside of the pages of its process ([memory.md](../../documentation/package/runtime/memory.md)). So a process uses the text without a copy.
- **It ends with the request.** A process that reads it does not outlive the request.

### 5.2 The questions of the owner, one by one

1. **Who gets threads?** Nobody in this plan. Only the server gets helpers and the common part. A program of a user gets `Threads.@spawn`, locks and atomic values in step 5 of the plan of the tasks, with the meaning of Julia.
2. **Memory.** Each process takes memory and searches as today, and it can move its own small values. The common part has no search. A program with one thread has no new step anywhere, so it costs nothing. The price is memory: each answer is one time in the common part, and each helper has its own
   tables. The bytes of all answers of the key press are 0.15 GB (measured). The memory of a helper is open; step 1 measures it.
3. **The table of answers.** `Program` stays private in each process: the numbers of the questions, their states, the records, and all words of the running computation. Common are only finished answers. No part needs a lock. The two words of section 5.1 need an atomic step.
4. **Waiting.** Nobody waits. When two processes need the same answer at the same moment, both compute it, and the first one is kept. In the simulation this is 1.9 to 3.5 s of processor time with 8 processes. A circle of functions stays inside one process, because no process gives a part of a circle to another
   one. So `answer_circle!` gets all questions of the circle as today, and two processes that meet the same circle from two sides both compute all of it. The whole editor has 259 circles with at most 9 questions.
5. **The same result.** The answer to a question does not depend on the process, because it has the same reads (rule GAR-KEPT-EQUALS-NEW). The names of new things come from the request alone, before the helpers start. The slots get their numbers after the check, in the request alone. Two things depend on
   the order today, and step 2 changes them:
   - *The numbers in the store.* The rows go into the store in the order in which the answers came. A computation that stops and starts again has another order than a taken record. So the request makes one walk at the end: from each changed function through the reads of its record. This order depends only on the records.
   - *Questions that nobody reads.* A computation that stops can ask a question that its last run does not ask. The store of the key press has 215 such questions (measured). The walk does not reach them, so they do not go into the store.
6. **`fork`.** No process has two threads, so each `fork` of today works as before. A helper is the child of the request, and it ends when the request ends or when the last question has an answer. It makes no copy itself. It opens the store again for reading, as a copy that runs the tests does today.
7. **Faults.** A helper with an error, a full stack or no memory ends, and gives nothing more. A record goes into the table only when it is complete, so a dead helper leaves no half record. The request finds no answer there and computes it. When the program has a fault that hits the compiler, the request meets
   it itself, with the same message as today. Under a lack of memory, Linux must end a helper and not the request, so the server gives the helpers the largest `oom_score_adj`. With less than 8 GB of free memory no helper starts, as for the late search.
8. **The other parts.**
   - *The plan of the tests* asks questions too, 2.4 of its 2.4 s. The same helpers go on with them, in step 3.
   - *LLVM* has its own processes and the shared list. They can not start before the check ends, because the text for LLVM has the numbers of the slots, and these come from the order of the whole check. With helpers, the check and the plan of the tests end after about 3 s.
   - *The store* has one writer. It gets no helpers. But the request can write it while LLVM works, which hides 3.1 s (step 4).
9. **The limit.** 0.30 s for the key press, which is 24 times faster than one processor (section 3.2). The whole editor is open (R1).

### 5.3 When helpers start

Helpers can not change a result, so the rule for their start can use the clock and the load. The request starts them between two questions of its outer loop, when the check needed more than 0.2 s. So an edit of one function starts none. The count is the count of the free processors, and at most 16, because more give little
(section 3.3).

## 6. Other work on the same files

| Work | State | What it means here |
|---|---|---|
| branch `less-live-memory`: 32 % less memory in the check | built, no land approved | It changes [Question.gl](../../compiler/Question.gl) and [ProgramStore.gl](../../server/ProgramStore.gl), and keeps the form of a question and of a record. Step 1 starts from it. |
| branch `one-compile-list`: the shared list for LLVM | built, no land approved | It changes only [Code.gl](../../server/Code.gl). Step 4 starts from it. |
| branch `code-at-the-first-call`: a test makes only the machine code that it calls | a proposal | It takes most of LLVM away. Then about 15 of 24 s of the `set` use one processor, and this plan is worth more. |
| step 5 of [the plan of the tasks](a-program-has-tasks-files-and-processes.md): threads for programs | open | This plan does not need it, does not replace it, and takes no part of it. |
| the JSON editor goes first | the order of the owner | No step of this plan is on the way to the JSON editor. |

## 7. The steps

Four steps. Each one lands alone, after its own word of the owner. Step 1 does not land.

- [ ] **Step 1: the probe.** A changed server that never lands: the common part, helpers for the two checks, and the request that takes answers. Its store can have other numbers than today. It measures the time of the check with 1, 2, 4, 8 and 16 processes for both programs, the work done two times, and the memory of all processes together.
  *Done when* this plan has the numbers. **The plan stops and goes back to the owner when the two checks of the key press are less than 3 times faster with 8 processes,** or when all processes together need more than 2 times the memory of today. The calculation says 4.5 to 5.3 times, or 3.6 with slow common caches.
- [ ] **Step 2: the store does not depend on the order of the work.** The walk of section 5.2, point 5. It lands without helpers and is useful alone: a store then has no question that nobody reads. *Done when* a check that answers its questions in random orders gives a store and a code file with the same bytes, in 200 random programs, and the walk costs at most 0.1 s in the
  first `set` of the key press.
- [ ] **Step 3: helpers for the check and for the plan of the tests.** *Done when* these parts of the key press need at most 3.3 s with 8 processors in place of 9.9 s, the bytes of the store and of the code file are the same with 1, 2, 4, 8 and 16 processes, and no exact measure of a small edit gets worse by more than 0.5 %.
- [ ] **Step 4: the request writes the store while LLVM works.** Today it stores the program, then gives the slots their numbers, and then LLVM starts. With this step the numbers come first, in a transaction of their
  own, and the compile processes start before the request writes the program. The program is in the store before the tests run, as today. *Done when* the first `set` of the key press needs at most 13 s with 8 processors, and a server that ends with signal 9 at random moments always leaves a store that is right.

## 8. The proof

- **A random comparison `helpers`.** Each round makes a random program with random edits, and runs each request with 1, 2, 4 and 16 processes. It compares the answers of the server, each row of the store and the bytes of the code file. It joins the comparisons that GitHub runs each night.
- **Helpers in trouble.** In the same comparison, a setting stops a helper with signal 9 at a random record, lets a helper sleep before a random record, and gives a helper no memory. The result must stay the same.
- **A check of each taken answer.** With a setting of the tests, the request also computes each answer that it takes, and compares the text and the reads. This finds a helper that saw another program than the request.
- **Data races.** The common part has only two words that more than one process writes, in three functions of C. A test of these functions alone runs with 16 processes, and a second build of it with the thread sanitizer of the C compiler, with threads in place of processes. The code in Giulia has no common memory that changes, so it needs no tool.
- **Planted faults.** A record that goes into the table before it is complete, a record with a missing read, and an answer of a circle in the common part. The comparisons must find each one.

## 9. What it costs

| Who | Cost | Limit |
|---|---|---|
| a program with one thread | nothing: no code of a program changes | 0 |
| an edit of one function | one read of the clock between two questions of the outer loop | 0.5 % of the instructions of the measures of an edit |
| the first `set` with 1 processor | the walk over the records | 0.1 s for the key press |
| the first `set` with 8 processors | 1.9 to 3.5 s more processor time for work that is done two times (calculated) | 50 % of the time of the check |
| memory during the check | the common part, and the tables of each helper | 2 times the memory of today |

Design C would cost each program with one thread the entry into the run process through a word of the thread. The limit for it was to be 2 %, and nobody measured it.

## 10. The risks

- **The processes slow each other down** through the common caches and the memory. Run R3 shows it before anybody writes code.
- **The memory of the helpers.** The check of the whole editor needs 3.8 GB in one process (measured on `less-live-memory`). A helper that reads many answers makes many small values. So the first number to look at in step 1 is the memory, and the count of helpers can depend on the free memory.
- **An answer that depends on more than its reads.** Today such a fault shows only after an edit. With helpers it can show in each `set`. The check of each taken answer finds it. This is a risk and also a gain.
- **Two agents at the same time.** Helpers use processors that a second request could use. The helpers run with a lower priority (`nice`), so the process of a request goes first.

## 11. The questions for the owner

1. **Does the controlled common part concern only the compiler and the server?** The assistant recommends yes. Programs of users then keep the decision of 2026-12-17: tasks as in Julia, with shared memory, in step 5 of the plan of the tasks.
2. **Can step 1 start, and when?** It is a probe that never lands. The assistant recommends to start it after the JSON editor runs, because no step on the way to the editor needs it.

## 12. Not in this plan

- **Threads for programs of users.** They stay in the plan of the tasks.
- **The read of the text,** 1.0 s of the key press. It could be divided by definitions, with another plan.
- **More than one writer of the store.** SQLite has one.
- **A second machine.**
