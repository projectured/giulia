# The processors share the answers of a check

> **Status (2026-12-27): the workers of the check become threads with one memory** (decision 12, the owner). The check does not wait for the open arenas (decision 13). The steps are in [section 4.3](#43-threads-after-the-new-order-of-the-memory). Its steps 1 and 2 need no thread. **They are built on the branch `store-without-order` (2026-12-28)** and wait for the word of the owner for the land. Steps 3 and 4 wait for threads in the run process, and each needs its own word of the owner. **The sorted rows and the first probe are done** ([section 3.8](#38-what-the-probe-measures)), and nothing else is built. Each number says if it is measured or calculated. The numbers of section 1 are calculations from the time before the probe.
>
> **Sections 5 and 8 describe the copies of design A,** which the owner did not choose. They stay for the reasons, and for the questions that threads must answer too.
>
> **The order with the other plans (the owner, 2026-12-27):** this plan goes on when the first change of the memory is on `main`, and uses the program and the table of times of the plan of the memory. [Section 7.1 of the roadmap](the-roadmap.md#71-the-plans-that-work-on-the-same-parts) has the rules.

## 1. The answer in short

**The question of the owner:** can the first `set` of a large program use all processors, with threads that have common memory in one form or another?

**The check does not need threads.** It needs only one thing from them: a processor must see the answers of the others at once. A small common part of the memory gives this to copies of the process, and the rest of the memory stays
separate. This is the idea of the owner from 2026-12-26: *"Consider maybe not sharing the whole heap but only a controlled part of it"*.

**What the two programs need today, and what is possible.** The *questions* are the work of the two checks. Section 3 says how each number came.

| The questions of the checks | key press, 5,527 definitions | whole editor, 36,022 definitions |
|---|---|---|
| today, one processor (measured) | 10.7 s of 32 s | 159 s of 366 s |
| after the repair that needs no thread, one processor (calculated) | 9.2 s | 85 s |
| **design A: 8 copies with a common part (calculated)** | **1.8 s** | **12.7 s** |
| 8 threads with one heap and the search for free memory of today (calculated) | 4.7 s | 42 s |
| 8 threads, no lock, no search, nothing done two times (calculated) | 1.2 s | 10.7 s |
| **so the copies save** | **about 7 s of about 31 s** | **about 73 s of about 293 s** |

The run of the key press is on the `main` of 2026-12-26 (f1feb2a61). The time of the whole editor has 158 s for a list that only a program with errors needs ([section 3.1](#31-the-parts-of-the-set)).

**What speaks against threads with a common heap:**

1. **Almost half of the time of the large program needs no thread, but a repair.** One change in the compiler takes 73 of the 159 s away ([section 3.5](#35-what-the-large-program-needs-before-any-helper)). So the limits of this plan count from the time after it.
2. **The search for free memory stops all threads.** It has 44 % of the time of the checks of the key press, and 41 % in the whole editor (measured). With 8 threads and a search on one thread, the checks get only 2 times faster. A search on many threads, as Julia has, is one more part to build. Copies search each alone and at the same time.
3. **Perfect threads win at most 0.6 s more than copies** in the key press, and 2.0 s in the whole editor. For this, the language, the run process and the compiler must change: step 5 of [the plan of the tasks](a-program-has-tasks-files-and-processes.md).
4. **The check is only a part.** In the key press it is 11.1 s of 32 s, so with any number of threads the whole `set` gets at most 1.5 times faster by the check, and at most 1.8 times with the plan of the tests (calculated).

**The recommendation:** design A of section 4. The process of the request checks the program as today. Helper processes check the same program in another order and put each finished answer into the common part. When the request needs an
answer that is there, it takes it in place of a computation. The request never waits, and a helper that dies costs only time.

**The open arenas help each design, and copies the most.** They are step 7 of [the plan of the memory without a search](a-part-of-a-program-runs-without-a-search.md): the garbage of a question becomes free at the end of the question, which is 63 % of all bytes. The price of
design A is memory, and the open arenas make this price smaller. [Section 4.1](#41-what-the-open-arenas-change) has the numbers.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The first `set` of a large program must use all processors. The plan finds the best form of common memory, and says at the start what speaks against threads. | the owner, 2026-12-26 |
| 2 | The plan must consider a design that shares only a controlled part of the memory. | the owner, 2026-12-26 |
| 3 | A program of a user has tasks as in Julia: many tasks on a few threads, with shared memory. | the owner, 2026-12-17, [section 2 of the plan of the tasks](a-program-has-tasks-files-and-processes.md#2-what-is-decided) |
| 4 | The compile processes take their work from one shared list, the longest text first. | the owner, 2026-12-26, section 5.10 of [the plan of the check](the-check-of-a-program-uses-all-processors.md) |
| 5 | The order is: the JSON editor, a new measurement with the whole editor, the open arenas on one thread, and then the check on all processors. This replaces the order of 2026-12-25, in which the check on all processors came before the arenas. | the owner, 2026-12-26: *"Yes to all"*, to a question that named both orders and recommended this one |
| 6 | A check in copies of the process with the goal of 4 times faster is not possible. It needs a new reason before it comes back. | the owner, 2026-12-26, after [the probe](the-check-of-a-program-uses-all-processors.md#56-the-result-of-the-probe) |

| 7 | The controlled common memory is only for the compiler and the server. Decision 3 stays for programs of users. | the owner, 2026-12-26, the answer to question 1 of section 11 |
| 8 | The probe of step 1 is built and runs after the JSON editor runs, on a local branch that never lands. | the owner, 2026-12-26, the answer to question 2 of section 11 |
| 9 | The probe must measure the physical memory of all processes together, because copies can need much more of it than threads. | the owner, 2026-12-26 |
| 10 | Step 5, the sorted rows of `readers`, is built after the JSON editor runs. | the owner, 2026-12-26, the answer to question 3 of section 11 |
| 11 | The copies in the form of the probe are dropped. The owner chooses the final form, copies or threads, only after the same probe ran with the open arenas. | the owner, 2026-12-26, the answer to question 4 of section 11 |
| 12 | The workers of the check become threads with one memory, and not copies. A probe with limits comes first and can still stop them. This replaces decision 11. | the owner, 2026-12-27: *"Yes"*, to a question that named the times and the memory of both forms and recommended threads |
| 13 | The check does not wait for the open arenas. It comes after the search on many threads, and the threads of step 5 of the plan of the tasks come before other new parts of the language. This replaces the end of the order in decision 5. | the owner, 2026-12-27, the same answer |
| 14 | Steps 1 and 2 of section 4.3 start on a branch when the search that fetches ahead is on `main`. Each land needs its own word of the owner. | the owner, 2026-12-27, the same answer |

All other decisions of this plan are proposals of the assistant. P1 to P3 are for the copies, and decision 12 replaces P1:

| | Proposal | Rejected |
|---|---|---|
| P1 | Helpers are copies of the process of the request, made with `fork`. | Threads (designs B and C in section 4). |
| P2 | One mapping is common to the request and its helpers. It holds finished answers with what they read. It only grows, and nothing in it changes. | A common table of all questions with their states. Then each question needs a lock, and a worker must wait for another one. |
| P3 | The request answers all questions itself, in the order of today. It takes an answer from the common part as it takes a kept answer from the store today: it answers each question that the record read, and compares. | The request takes an answer without a comparison. A fault in a helper would then go into the store. |
| P4 | Nobody waits for an answer. When an answer is not there, a process computes it, also when another one computes it now. | A process waits for the other one. Two processes in the same circle of functions would then wait for each other. |
| P5 | The common part holds no answer of a circle of functions. Each process finds the circles that it meets itself. | One list of open questions for all processes. |
| P6 | The store gets its rows in the order of a walk over the records, and only the questions that a kept answer reads. | The order of the work, as today. It differs when an answer is taken. |
| P7 | ~~This plan does not wait for the open arenas.~~ Decision 5 replaces it: the open arenas come first. Step 1 still measures the memory of the helpers and how much of it is garbage, for the choice between copies and threads. |
| P8 | ~~After the probe, the owner chooses between copies and threads.~~ Decision 11 replaces it: the owner chooses after the probe with the open arenas, with the time and the physical memory side by side ([section 4.2](#42-the-physical-memory-of-copies-and-of-threads)). | The plan decides it alone from the time. |

**The new reason for copies.** The old probe had two losses that this design does not have:

- *The copies did not see each other's answers.* With 16 copies they did 9.6 s of 20.5 s of work two times or more. Now a copy sees each answer about 1 µs after its end.
- *The copies gave all answers back at the end,* about 0.9 GB with 16 copies. Now the answers are already in the common part, and the request reads only their address.

The goal is also another one: this plan does not promise 4 times for the whole `set`. Section 3.4 says what is possible.

## 3. What the measures show

The programs and the runs:

| Name | Program | Run |
|---|---|---|
| **key press** | the program of the editor for one key press, its text of 2026-12-26: 5,527 definitions, 3.4 MB, 131 tests | *run 2*, the base of this plan: the `main` of 2026-12-26 (f1feb2a61) with clocks and a profile, 8 processors, at most 6 GB of memory, so with the usual search, a load of 7 to 8, one run. *Run 1*: main 21791fbb0 with clocks and with a probe of the run of the tests, 8 processors, one run |
| **whole editor** | the converted text of the whole editor: 36,022 definitions, 20.6 MB, 2,259 errors | the commit 9eb952ad5 of the branch `less-live-memory`, because on `main` the run stops at its limit of 4 GB; with clocks and a profile, 1 processor, a machine with a load of 7 to 10. Three runs on 2026-12-26: *usual*; *late*, with the late search always on (`GIULIA_SEARCH_RESERVE=0`); *today*, late and with `shared-property-methods` (5a20816dc), which is on `main` since that day |

### 3.1 The parts of the `set`

Measured, key press. The parts of the probe itself are not in the table.

| Part | Run 2, the base | The search for free memory, run 2 | Run 1 | Processors |
|---|---|---|---|---|
| read the text and give the names their numbers | 1.1 s | 22 % | 1.0 s | 1 |
| the first check | 9.7 s | 43 % | 6.6 s | 1 |
| the second check, after the binder gave the fields their numbers | 1.4 s | 52 % | 0.9 s | 1 |
| the store | 3.4 s | 9 % | 3.1 s | 1 |
| the plan of the tests | 3.5 s | 51 % | 2.4 s | 1 |
| the texts for LLVM | 0.8 s | | 0.7 s | 1 |
| LLVM | 10.3 s | | 10.2 s | 8 |
| the rest: run the tests, make the answer | about 2 s | | about 1 s | 8 and 1 |
| **together** | **32.2 s** | | **about 26 s** | |

The two runs differ most in the parts with many searches. Another session measured the same `set` two times in one server: 27.4 s with the usual search and 24.5 s with the late one. So one part of the difference is the search, and the rest can come from the other work of the machine. The largest process of run 2 had 1.0 GB.

The table of [section 5.9 of the plan of the check](the-check-of-a-program-uses-all-processors.md#59-the-parts-after-the-two-repairs-and-what-llvm-does) has an older text, with 5,515 definitions and 130 tests, on an older commit. There the store needed 6.9 s, in both runs here 3.1 and 3.4 s.

Measured, whole editor, on one processor:

| Part | Usual | Late | Today | The search for free memory, today |
|---|---|---|---|---|
| read the text and give the names their numbers | 14.5 s | 10.2 s | 10.1 s | 25 % |
| the first check | 206.9 s | 156.4 s | 145.9 s | 41 % |
| the second check | 17.3 s | 15.7 s | 15.3 s | 49 % |
| the store | 31.2 s | 31.1 s | 29.9 s | 15 % |
| the list of the functions that can not run | 280.1 s | 290.4 s | 157.8 s | 37 % |
| the plan of the tests and the rest | 6.6 s | 7.8 s | 7.1 s | |
| **together** | **556.6 s** | **511.6 s** | **366.1 s** | **37 %** |
| the largest process | 3.9 GB | 3.9 GB | 3.4 GB | |

- **The list of the functions that can not run is no part of a gain in this plan.** A program without an error has no such search. The text has 2,259 errors, so this part comes only from them. For the same reason the run has no LLVM.
- **The late search helps a large program little.** A search starts when the new values have as many bytes as the values that live. The late search waits at most until 1 GB, and after about 100 s more than 1 GB lives. From then on both are the same. The time of all searches grows with the
  bytes that the compiler takes, so only fewer bytes make it smaller.

### 3.2 The longest chain of functions that wait for each other

The check asks questions, such as "which type does this function give?", and an answer reads other answers. With processors without end, the time of the check is the longest chain of answers that wait for each other. The table is calculated from the
reads in the store and from the measured time of each question.

| | key press | key press, after the repair | whole editor | whole editor, after the repair |
|---|---|---|---|---|
| questions | 113,147 | 113,147 | 515,530 | 515,530 |
| time of all questions on one processor | 10.7 s | 9.2 s | 158.8 s | 85.5 s |
| the longest chain | 0.62 s, 84 steps | 0.62 s | 1.10 s, 7 steps | 1.10 s |
| at most faster | 17 times | 15 times | 144 times | 78 times |
| circles of functions | 0 | 0 | 250, the largest with 9 questions | the same |

*The repair* is that of section 3.5. The four longest steps of the key press have 0.55 s of its 0.62 s. Each one needs about the time of one search for free memory, so it probably has one in it. In run 1 the chain was 0.30 s of 7.3 s, so 24 times.
The two longest steps of the chain of the whole editor, 0.66 s and 0.44 s, probably have a search in them too.

So the functions do not wait much for each other. The chain does not limit the check up to about 15 processors in the key press, and up to about 80 in the whole editor.

### 3.3 What helpers can gain

Calculated by a simulation with the questions of the key press, their reads and their measured times of run 2. The model: 2 ms for each `fork`, 1 µs to publish an answer and 1 µs to find one, 0.2 ns for each byte, and 2 µs and 40 ns for each read when the request takes
an answer. Nobody waits. Each helper has its own random order of the functions.

| Processes | The questions of the check | Faster | Work done two times | After the repair of section 3.5 |
|---|---|---|---|---|
| 1 | 10.7 s | 1 | 0 | 9.2 s |
| 2 | 5.7 s | 1.9 | 0.4 s | 5.1 s |
| 4 | 3.3 s | 3.2 | 2.0 s | 3.0 s |
| 8 | 2.0 s | 5.4 | 3.4 s | 1.8 s |
| 16 | 1.3 s | 8.1 | 6.4 s | 1.2 s |
| 8 threads with one heap, and a search on one thread that stops all | 5.4 s | 2.0 | 0 | 4.7 s |
| 8 threads, each answer computed one time, no lock, no search | 1.3 s | 8 | 0 | 1.2 s |

The same for the whole editor, with its own 515,530 questions and their times:

| Processes | Today | Faster | After the repair of section 3.5 | Faster |
|---|---|---|---|---|
| 1 | 158.8 s | 1 | 85.5 s | 1 |
| 4 | 42.6 s | 3.7 | 23.9 s | 3.6 |
| 8 | 23.1 s | 6.9 | 12.7 s | 6.7 |
| 8 threads with one heap, and a search on one thread that stops all | 77 s | 2.0 | 42 s | 2.0 |

The rows about one heap are the work without the search, divided by 8, and the search on one thread. The search has 44 % of the checks of the key press and 41 % in the whole editor. For the copies, the calculation assumes that the search keeps its share in each process. Step 1 measures it.

- **The order matters.** When all helpers start at the same function, they do the same work. A random order for each one gives the numbers of the table.
- **The cost of one taken answer matters less.** With the times of run 1, 8 processes need 1.4 s. With 5 µs in place of 2 µs they need 1.6 s, and with 10 µs 1.8 s.
- **The common caches of the processors** can make each process slower. With all work 1.3 times slower, 8 processes need 2.0 s with the times of run 1, which is still 3.6 times faster than one process alone. Run R3 measured the real factor for processes that share nothing: 1.15 with 8 processes and 1.30 with 16 ([section 3.8](#38-what-the-probe-measures)).

### 3.4 What the whole `set` can gain

Calculated for the key press with 8 processors:

| | The whole `set` |
|---|---|
| main f1feb2a61 (run 2, measured) | 32 s |
| with the shared list for LLVM, on `main` since 2026-12-26 (101245b2a) | 30 s |
| and helpers for the check | 21.5 s |
| and helpers for the plan of the tests | 18.5 s |
| and the store beside LLVM (step 4) | 15 s |

The gain of the shared list is about 2 s, measured on its branch with 8 processors: 29.5 and 30.0 s with the fixed shares, 27.4 and 28.2 s with the list, in one server that has both ways. The calculation said 3.7 s.

### 3.5 What the large program needs before any helper

**One part grows with structs times methods.** The converted editor gives each struct with cells its own methods for `x.name` and `x.name = value`:

```julia
struct Clock
    time::Any
end

function Base.getproperty(object::Clock, name::Symbol)
    return getfield(object, name)[]
end

struct Label
    text::Any
end

function Base.getproperty(object::Label, name::Symbol)
    return getfield(object, name)[]
end
```

For the layout of `Clock`, the compiler must know if an own method takes a `Clock`. `has_property_method` in [OwnProperty.gl](../../compiler/OwnProperty.gl) compares `Clock` with the first type of each method of `getproperty`, and then of `setproperty!`, until one fits. With 1,000 such structs, these are up to
1,000 times 2,000 comparisons, and each one makes a new list of the types of the method. `compute_takes_property` and the selection of a method for `getproperty(Label, Symbol)` do the same.

Measured, without the questions of more than 0.05 s, which have a search for free memory in them (whole editor: the run *usual*):

| | key press, first check of 6.5 s | whole editor, first check of 206 s |
|---|---|---|
| methods of `getproperty` and of `setproperty!` | 129 and 122 | 1,311 and 1,261 |
| layouts | 3,457 questions, 0.50 s | 19,272 questions, 29.4 s |
| "does an own method take a value of this type" | 152 questions, 0.12 s | 706 questions, 5.4 s |
| selections for `getproperty` and `setproperty!` | 115 questions, 0.16 s | 542 questions, 8.5 s |
| together | 0.78 s | 43.3 s |

**With the searches that their garbage starts, these questions need 81.5 s of the 158.8 s** of the run *today*. When they cost one tenth, which is an assumption, 85.5 s stay. The branch `shared-property-methods` does not change this place. It shares the list of the possible slots of a call for all names of
properties, and so the list of the functions that can not run needs 133 s less.

**A search by the name of the struct first** takes this part away. The compiler keeps, for each function and each name of a type, the list of the methods whose first type has this name, as it keeps the list of the subtypes of a type today (`set_listed_slot!` in [Question.gl](../../compiler/Question.gl)). The layout of `Clock` then
asks only for the methods of `getproperty` with `Clock`, and `is_subtype` still decides about each of them. This also helps an edit: today each layout reads the list of all methods of `getproperty`, so a new method for one struct lets the compiler ask about each struct again.

All 2,572 methods of the whole editor have the plain name of a struct in the first place. But the name is not enough in these cases, and the answers must stay those of today:

| The method or the question | What must happen |
|---|---|
| `getproperty(x::Shape, name::Symbol)` with an abstract `Shape` | the layout of `Circle <: Shape` also asks for the names of its supertypes, up to `Any` |
| `getproperty(x::Box{Int}, ...)` or `getproperty(x::Box, ...)` with `struct Box{T}` | both stand under the name `Box`; `is_subtype` decides for `Box{Bool}` |
| `getproperty(x::Union{Circle,Square}, ...)` | the method stands under both names |
| `getproperty(x::T, ...) where {T<:Shape}` | it stands under the limit `Shape`; without a limit under `Any` |
| `getproperty(x::Type{T}, ...)`, a tuple, a function type, a method without a type | one list for the methods without a name, which each search reads |
| the question about an open type: "can a value of `Shape` have an own method?" | methods of each struct below `Shape` count too, so the search goes down through the known subtypes, or compares all methods as today; 706 questions in the whole editor |
| the question about a `Union` | each member alone |
| the order of the methods | it stays the order of `ASK_METHODS`, because `find_possible_methods` promises it |

This repair is no part of this plan. It is here because the numbers of the plan must count from the time after it.

### 3.6 The store

**The key press needs 3.4 s for the store, and SQLite itself only about 1.0 s of them** (measured, run 2):

| Part of the store | Time | What it is |
|---|---|---|
| the things and their changes | 0.15 s | |
| answers about functions that the compiler makes, such as those for default values | 0.52 s | questions as in the check, so helpers can answer them too |
| the states and the records | 1.37 s | 57 % in SQLite and Linux, 15 % in the hash of the texts |
| the answer to the agent | 1.30 s | not the store: the list of the 5,495 changes with the callers of each one. 65 % of it looks at the bytes of the names of slots again and again. The run asked for all entries with `--all`. |
| the end of the transaction | 0.04 s | |

A small program wrote exactly the rows of the check again, in the same order and with the same statements, on one processor:

| SQLite alone | key press | whole editor |
|---|---|---|
| rows: texts, records, states, readers | 84,921, 83,064, 113,182, 676,595 | 416,580, 350,588, 515,498, 6,957,528 |
| as today | 0.95 s | 14.1 s |
| the rows of `readers` sorted, at the end | 0.69 s | 4.9 s |
| the same, and 256 MB in place of 2 MB for the pages that SQLite keeps in memory | 0.67 s | 4.6 s |
| the end of the transaction, a part of each row above | 0.04 s | 0.14 s |

**So the order of the rows saves 9 s for the whole editor, and it needs no thread.** The table `readers` says which question reads which other one. Its rows are 84 % of all rows of the whole editor, and they go into a sorted table in the order of the work. So SQLite writes and reads the same pages many times.

**What can go beside other work, and what must stay together:**

| Part | Where it can go | Why |
|---|---|---|
| the program, its changes, its check, the states, the records and the step of the branch | one transaction, as today | another request must never see a program without its check |
| the texts, the numbers of the slots, the machine code | a transaction of their own, before or after | they belong to no program. A text that nobody uses does no harm, and `collect` deletes it. |
| the whole transaction of the program | beside LLVM (step 4) | LLVM needs only the texts and the numbers of the slots |
| the answer to the agent | beside LLVM, as the transaction (step 4) | it is made inside the transaction today, so that a fault in it changes nothing |
| the hash of each text | in the helper that made the text | the common part needs the same hash to find a text. Today the request computes it when the text comes into its table, when it looks for the text in the store, and when it writes the text. |

Step 5 sorts the rows of `readers`. It is a small change of its own, because it needs no helper and no walk.

### 3.7 The same programs after the repair of the property methods

The repair of section 3.5 is on `main` since 2026-12-26 (d287effae). The tables above come from the time before it. These numbers come from `main` 122120b7a, with 1 processor and a limit of 8 GB, while other work used 8 to 13 of the 32 hardware threads:

| | key press | whole editor |
|---|---|---|
| the first check | 8.0 and 8.1 s | 90.8 and 94.5 s |
| the second check | 1.3 s | 15.9 and 16.4 s, and 15.2 and 15.7 s of them are for the bodies |
| the answers about functions that the compiler makes | 0.51 and 0.53 s | 7.3 and 7.9 s |
| the write of the states | 1.39 and 1.43 s | 10.7 and 11.9 s |
| rows of `readers` in this write | not counted | 4,397,160, in place of 6,957,528 |
| the largest memory in the check | 0.56 GB | 1.83 GB |

### 3.8 What the probe measures

The probe of step 1 is a changed server on the branch `processors-probe`, from `main` 122120b7a with the repair of the property methods and without the sorted rows. Its helpers search for free memory as every process does today. All runs had 8 cores and a limit of 10 GB for the job, and the load of the machine was 7 to 12 with the probe itself, on 32 hardware threads. The time is that of the two checks together. The memory is the largest physical memory of all processes together, and it counts each common page one time.

| Processes | key press: time | times faster | memory | whole editor: time | times faster | memory |
|---|---|---|---|---|---|---|
| 1 | 5.9 to 7.6 s (5 runs) | 1 | 1.3 GB | 76.8 s (1 run) | 1 | 1.95 GB |
| 2 | 4.6 to 5.6 s (3 runs) | 1.3 | 1.8 GB | 49.9 s (1 run) | 1.5 | 3.1 GB |
| 4 | 3.8 to 4.5 s (5 runs) | 1.6 | 2.3 GB | 31.3 s (1 run) | 2.5 | 4.7 GB |
| 8 | 3.4 to 4.1 s (8 runs) | 1.8 | 3.5 GB | 20.8 and 21.6 s | 3.6 | 8.0 GB |
| 16 | not measured | | | not measured | | |
| the limit of step 1 for 8 | | 3 | 2.5 × 1.3 = 3.3 GB | | 4 | 2.5 × 1.95 = 4.9 GB |

**This form of the helpers misses each limit of step 1.** The answers are right: the store of 8 processes has the same answers as that of one process, except 17 questions that nobody reads, which are the subject of step 2.

**The other forms of the helpers, for the key press with 8 processes.** Each row after the first is one run. No form reaches both limits:

| A helper | time | memory |
|---|---|---|
| searches as today | 3.4 to 4.1 s (8 runs) | 3.5 GB |
| searches after 256 MB of new memory | 3.7 s | 3.4 GB |
| ends after 256 MB, and the request starts a new one | 4.5 s | 2.8 GB |
| ends after 512 MB | 4.5 s | 4.1 GB |
| ends after 1 GB | 4.2 s | 6.9 GB |

**The runs with the counters of the processor.** They are runs of the whole editor, both checks. "Early" is the control: one process that starts its searches as early as a helper does. A process of today waits longer, because the job has more free memory for it.

| Run | time | processor time of the parallel parts | instructions | memory |
|---|---|---|---|---|
| 1 process, as today (3 runs) | 72.4, 72.8 and 81.2 s | 70.0, 71.3 and 79.7 s | 687 to 698 G | 2.0 GB |
| 1 process, early (2 runs) | 97.7 s, and 131.8 s beside the jobs of others | 95.9 and 129.4 s | 791 and 789 G | 2.1 GB |
| 2 processes (1 run) | 54.0 s | 103.3 s | 811 G | 3.6 GB |
| 8 processes (2 runs) | 21.4 and 25.8 s | 137.1 and 161.8 s | 977 and 975 G | 8.0 GB |

**The time of one run varies by 10 to 20 % with the load of the machine.** The count of the instructions varies by less than 2 %. So 8 processes are 3.1 to 3.6 times faster than one process of today. A run in which every process delays its searches needs 21.2 s and 8.6 GB with 8 processes, so a delay shows no gain.

**The search for free memory is the largest part of the loss.** The table compares the processor cycles of the parallel parts in two runs with a similar load, 72.8 and 21.4 s:

| Part | 1 process | 8 processes | more |
|---|---|---|---|
| search for free memory | 156 G | 326 G | 170 G (61 %) |
| wait for an answer that another process computes | 0 | 37 G | 37 G (13 %) |
| all other work | 183 G | 253 G | 70 G (25 %) |

In cycles, the search has 46 % with one process and 53 % with 8. In instructions its share is smaller, because each of its instructions is slow. **A calculation of time needs the share of the cycles.** The 44 % and 41 % of sections 3.3 and 4.1 are such shares, from samples of the cycles in an older state of the programs. With 46 %, 8 threads with one heap and a search on one thread are 1.9 times faster in place of 2.0.

The instructions do not depend on the load, so the control can stand beside them:

| Instructions of the parallel parts | 1 process | 1 process, early | 8 processes |
|---|---|---|---|
| search for free memory | 133 G (19 %) | 229 G (29 %) | 298 G (31 %) |
| all other work | 559 G | 560 G | 679 G |

So a helper searches more for two reasons: it starts its searches earlier than one process of today, and each helper has a memory of its own to search. The other work grows by 120 G. Its largest known part is in the second check, where it almost doubles. The cause is open.

The same two runs, as time. The split of the processor time is calculated from the cycles:

| | Time |
|---|---|
| 8 processes with no loss: 1.4 s that do not run in parallel, and 71.3 s divided by 8 | 10.4 s |
| the search for free memory in each process | + 4.4 s |
| processes without work inside a parallel part | + 2.2 s |
| all other work: more of it, and slower | + 1.8 s |
| the lower clock of 8 processors | + 1.1 s |
| waits for an answer that another process computes | + 0.9 s |
| start and end of the helpers, and the parts that do not run in parallel | + 0.6 s |
| **measured** | **21.4 s** |

Work done two times is almost nothing: 195 of 323,987 answers in the first check.

**Run R3: processes that share nothing.** Each process does the first check of the same program alone, and all start at the same time. They have the same search rule.

| Processes at the same time | key press: time of each one (2 rounds) | against 1 | memory of all | whole editor: time of each one (1 round) | against 1 | memory of all |
|---|---|---|---|---|---|---|
| 1 | 7.28 s | 1 | 0.6 GB | 83.4 s | 1 | 1.8 GB |
| 2 | 7.6 s | 1.05 | 1.1 GB | | | |
| 4 | 8.0 to 8.1 s | 1.11 | 2.2 GB | 90.7 s | 1.09 | 7.3 GB |
| 8 | 8.4 s | 1.15 | 4.4 GB | 95.3 s | 1.14 | 14.5 GB |
| 16 | 9.4 to 9.5 s | 1.30 | 9.3 GB | | | |

**The computer is not the main limit.** 8 processes slow each other by a factor of 1.15, and 16 by a factor of 1.30. If only this factor stays, 8 workers need about 11 to 13 s for both checks of the whole editor (calculated). This is a limit and not a forecast: it assumes that the work divides evenly, and that the workers together do no more work than one process.

**What these numbers do not show:**

- They do not show the time or the memory of threads. Nobody built them. Threads with a memory of their own also search each memory, so the largest part of the loss does not go away by itself.
- They do not show what the open arenas save. The calculation of [section 4.1](#41-what-the-open-arenas-change) stays a calculation until the arenas run.
- They do not show the helpers with 16 processes, or the other forms of the helpers for the whole editor. These runs can wait, because the arenas change them.

The limit of the job changes one process too. With 10 GB a process waits longer before it searches than with 8 GB, so it is faster and larger. For example, the key press has 1.3 GB in place of 0.56 GB. So only runs with the same limit compare.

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
| the questions of the check of the key press with 8 processors, calculated | 2.0 s | as A at best | 1.3 s, and with the search for free memory on one thread 5.4 s |
| physical memory of the check, estimated ([section 4.2](#42-the-physical-memory-of-copies-and-of-threads)) | 1.4 to 4 times that of today | as A | as today |
| search for free memory | each process alone, as today | each thread alone, but the run process must know many heaps | stops all threads |
| the language | no change | no change | `@spawn`, locks and atomic values: step 5 of the plan of the tasks |
| the run process | three small functions of C | about 60 variables of the process become variables of a thread, many heaps | the same variables, the stop of all threads, a search with many stacks |
| the compiler | almost no change | almost no change | each change of the table needs a lock or an atomic step; circles over two threads |
| a program with one thread | costs nothing | up to 2 % | up to 2 % |
| a fault in a worker | the request goes on | ends the request | ends the request |
| `fork` beside the workers | no problem: no process has two threads | a copy has only one thread | a copy has only one thread |
| risk | small | medium | large: races in the compiler |
| with the open arenas ([section 4.1](#41-what-the-open-arenas-change)) | less memory for each helper, no other change | the same | the threads stop for a search 63 % less often |

**Design A is the smallest design that helps the check, and the recommendation.**

**Design B is not better than A in any row.** Each worker changes its table of questions, so each one needs a table of its own. `fork` gives it without a copy of the bytes, and a thread must make one.

**Design C is right for programs of users, and it stays there.** Decision 3 of section 2 stays as it is, and this plan does not use step 5 and does not wait for it. When step 5 is done, the compiler can get design C with one more plan. That plan then has the numbers of this one to compare with.

**The forms side by side:**

| Julia | A program of a user, step 5 of the plan of the tasks (decided) | The compiler in design A |
|---|---|---|
| `Threads.@spawn f(x)`: a task on any free thread, which sees all values | the same | a copy of the process, which sees no later change |
| `ReentrantLock`, `Threads.Condition` | the same | none |
| `Threads.Atomic{Int}(0)`, `@atomic state.count += 1` | the same | two words that only three functions of C change |
| the search for free memory stops all threads | the same | each process searches alone |
| a race between two threads is a fault of the program | the same | no race is possible in the code in Giulia, because nothing common changes |

**What the sentence of the owner changes for a program of a user: nothing in this plan.** A program can already ask for a controlled part, when [the closed arenas](a-part-of-a-program-runs-without-a-search.md) are built: data that one task at a time enters. A rule "only a controlled part is common" for each program would make a race between two tasks impossible. But the editor has 257 lines with locks and 51 with atomic values, on objects that
all tasks see. They would need another form in Giulia than in Julia. So the controlled part is only for the compiler and the server (decision 7 of section 2).

### 4.1 What the open arenas change

[The plan of the memory without a search](a-part-of-a-program-runs-without-a-search.md) has two ideas that fit here. The owner approved their design, and nothing of them is built.

**An open arena is the memory of one block.** Its values can refer to older values outside. What stays is made outside, and all else becomes free at the end of the block:

```julia
function answer_question!(program::Program, number::Int)
    return run_in_arena() do
        text = compute_text(program, number)          # reads the whole program, makes much garbage
        return add_answer!(program.answers, text)     # only the answer goes outside, with `make_beside`
    end                                               # the garbage is free here, without a search
end
```

Measured in [its probe](a-part-of-a-program-runs-without-a-search.md#99-the-probe-of-the-open-arenas), for a `set` of 11,985 functions on main 0ab9bab0b: **63 % of all bytes become free at the end of a question.** The gain is time or memory, and the limit for a search decides which: a third of
the searches with the memory of today, or about 30 % less memory in the time of today.

Calculated from this share, for the questions of the checks after the repair of section 3.5. The search has 44 % of the time in the key press and 41 % in the whole editor:

| | key press | with open arenas | whole editor | with open arenas |
|---|---|---|---|---|
| one process | 9.2 s | 6.6 s | 85 s | 63 s |
| one process that never searches, the most that less garbage can give | 5.2 s | | 50 s | |
| 8 copies with a common part (design A) | 1.8 s | 1.3 s | 12.7 s | 9.4 s |
| 8 threads with one heap, and a search on one thread (design C) | 4.7 s | 2.1 s | 42 s | 19 s |

**So eight processors give more than less garbage.** One process without a single search still needs 3 to 4 times as long as 8 copies that search as today. The order is still the arenas first, by decision 5: they help with one processor too, and each design for many processors needs them. The plan of the tests has 51 % of its time in the search, and the same holds for it.

What this means for the three designs:

- **For design A, the arenas pay a part of its price.** A process starts a search when its new values have as many bytes as its values that live. At the end of the check of the whole editor the process has about 2.3 GB, so 8 processes can hold many GB of garbage at the same time. With an open arena for each question, a helper uses the same
  few pages again for each question. A page that it does not write also stays common with the request.
- **For design C, the arenas are almost a condition.** Without them, 8 threads fill the common heap 8 times as fast and stop for the search 8 times as often. With them, only what stays goes into the common heap. This is again the sentence of the owner: a thread works in memory of its own, and `make_beside` is the only door
  to the controlled part. If the compiler gets threads one day, this form is the right one, and not one heap for everything. It needs step 5 of the plan of the tasks, step 7 of the plan of the memory, and a lock at each door.

**The other idea is the closed arena:** memory that one task at a time enters, and into which each argument is copied. It does not fit the compiler, because a question reads a program of hundreds of MB. But a *mailbox* of that plan (P7), memory of a fixed size that carries copies between two arenas, is a near relative of the
common part of design A. The common part differs in one thing: an answer stays there for all, and nobody takes it out.

### 4.2 The physical memory of copies and of threads

The owner, 2026-12-26: *"I'm worried that it will unnecessarily increase the amount of total physical memory consumption of the multiple processes whereas with threads this could be different."*

**The worry is right.** Threads have one table of questions, and one search frees the garbage of all. So threads need about the memory of one process, which the probe measures in the run with one process. Copies need more, for three reasons:

| What a helper has alone | Whole editor, each of 7 helpers (estimated) | What makes it smaller |
|---|---|---|
| its table of the questions that it met, 22 to 31 % of all in the simulation | about 0.1 GB | fewer helpers |
| **its garbage until its first search** | **up to about 1 GB**, because a search starts after as many new bytes as live | a smaller limit, a helper that ends early, or the open arenas |
| each page that it writes and that was common before | not known | the probe measures it |

The answers themselves, about 0.3 GB, are one time in the common part. So the largest part is garbage, and not the answers or the tables. For all processes together at the end of the check of the whole editor:

| Form | Physical memory (estimated) |
|---|---|
| one process today, and threads with one heap | 2.3 GB (measured for one process) |
| 8 copies, each one searches as today | up to about 10 GB. The probe measured 8.0 GB, against 2.0 GB for one process in the same job |
| 8 copies, a helper ends after 256 MB of new memory and the request makes a new one | about 5 GB |
| 8 copies with the open arenas | about 3.2 GB |

**A helper that ends early** needs no search at all, because Linux takes its whole memory back. Its answers stay in the common part, and the new helper starts with the table of the request. The price is one `fork` for each new helper: about 3 ms for a process of 200 MB, but 40 to 59 ms for one of 1.3 GB. So the best limit is different for the two programs, and the probe tries three of them.

**How the probe counts.** The sum of the memory that each process shows counts a common page many times, so it is wrong here. The probe uses `memory.peak` of the control group, which counts each page one time, and `Pss` and `Private_Dirty` of each process, which say what belongs to it alone. Each helper also reports its live values, so the rest is garbage.

### 4.3 Threads, after the new order of the memory

**The owner chose threads on 2026-12-27** (decisions 12 to 14). The three rules, the limits and the borders below are proposals of the assistant. On the same day the owner chose the order of the memory work: first the search fetches ahead, then it runs on many threads, and then the open arenas come ([the choice](a-task-has-a-memory-of-its-own.md#the-proposal)). This changes the comparison of section 4.

**The form: threads with one memory, and three rules of the copies.** The memory decides, and not the time. The search on many threads takes away the largest reason against threads, and it gives nothing to copies, because their processors all have work already.

**The check of the whole editor,** about 22,050 definitions. Only the first row is measured. The gain of the fetch ahead comes from runs beside other work, where all searches needed 40 % less time. On a quiet computer this gives 20 s of searches in place of 33 s (calculated). All times are from before [the methods that can fit a call](../../documentation/package/compiler/questions.md) become an answer of the store, which makes the check much shorter. So the limits of the probe in step 3 are ratios to one thread:

| | Time | Largest memory |
|---|---|---|
| one process before the fetch ahead | 88 s | 2.2 GB |
| one process, and the search fetches ahead | 75 s | 2.2 GB |
| 8 copies, the form of the probe | 25 to 28 s | about 9 GB |
| 8 copies, and the search fetches ahead | 20 to 24 s | about 9 GB |
| 8 threads with the search before the fetch ahead | 42 s | about 2.2 GB |
| 8 threads, and the search fetches ahead | 29 s | about 2.2 GB |
| **8 threads, and the search fetches ahead and runs on 8 threads** | **15 s, and 24 s with more losses** | **about 2.2 GB** |

- **The copies** come from section 3.8: 3.1 to 3.6 times as fast as one process, with 4.1 times its memory. Nobody measured the fetch ahead with 8 processes, which share one path to the memory.
- **The threads** come from [the comparison of the ways](a-task-has-a-memory-of-its-own.md#the-comparison-of-the-ways), without a cost for locks and for the stop of all threads. 3.1 s of the searches stay on one thread. In the 24 s, everything else is only 4 times as fast on 8 threads.
- **All numbers are for the check alone.** The first `set` also writes the store, plans the tests and makes the machine code.

**Why threads:**

1. **The memory.** Copies miss the limit of 2.5 times by far. This was the worry of the owner (decision 9).
2. **The work is needed anyway.** Programs of users get threads (decision 3), and the owner decided on 2026-12-26 that [the compiler and the programs go the way of threads](../../documentation/design/memory-with-threads.md#what-is-decided), with an open form.
3. **The time can still improve.** Threads gain from each change of the search. Copies stay at the limit of the common caches.

**What speaks against threads:** nobody measured them, the run process must get threads first, and a race in the compiler is possible. Copies are quicker to build. Three rules keep the common part small:

| The rule | What it avoids |
|---|---|
| Only finished answers are common, and they never change. The state of a running computation belongs to its worker. | locks at each read, and most races |
| Each worker computes a circle of questions alone. | circles over two threads, the hardest part of section 5.3 |
| No worker waits for an answer. It computes the answer itself, and the first one counts. | workers that wait for each other. In the probe, only 195 of 323,987 answers came two times. |

```julia
answer = find_finished(program.answers, question)          # common: complete or not there, without a lock
if answer === nothing
    answer = compute_answer(worker, program, question)     # the state and the open circles are in `worker`
    answer = add_finished!(program.answers, question, answer)     # a lock; gives the first answer when another worker was faster
end
```

**Who builds what.** The sessions of both plans agree on these borders. They are not a decision of the owner. The owner ordered the search on many threads on 2026-12-27, but did not see its design yet:

- **The search on many threads** lets a stopped worker help, so 8 workers never need 16 threads. Its helpers end before the search returns, so a copy of the process never loses one. It does not build threads that run code.
- **Step 5 of [the plan of the tasks](a-program-has-tasks-files-and-processes.md)** gives each thread its stack and its room for new values, and also the stop of all threads, `@spawn`, locks and atomic values.
- **This plan** changes the compiler. Its tables of names, questions and answers become [tables that only grow](../../documentation/design/memory-with-threads.md#a-table-that-only-grows).

**The steps with this form.** They replace the second probe of step 1, and steps 2 and 3 of section 7. Each land needs its own word of the owner, and so does the start of steps 3 and 4:

1. [x] **The store does not depend on the order of the work.** This is step 2 of section 7 without a change. It runs on one thread. Built on 2026-12-28 as [decision 290](../../documentation/design/architecture-decisions.md#290-the-store-does-not-depend-on-the-order-of-the-work). What it needed, against the plan:
   - The walk starts at the questions that the store must have, in the order of the numbers of their names in the store, and then of the hashes of the new names. The order in which the request asks can not give the order: after an edit, the server asks for the callers in the order of a list of readers, and this list comes from the order of the work.
   - The memory of a holder keeps an answer that got no state, and its question keeps a mark for the next writes. Without this, a record can read a question without a state, and a new process does not see a change through it. A first form had this fault in 2 of 200 random programs.
   - In a circle, `ask` gives no answer of a chain after the first missing one. Before, the record of the circle also named the later ones that were known, and the order of the work decided which ones these were. No answer changes.
   - The results of the tests come in the order of the tests. Before, they came in the order in which the test processes ended.
   - An edit whose test reaches 10,000 functions asks 40,000 questions, and 14 of them get a new answer. So a question gets a mark with a new answer, and only a question with a mark counts as asked.
   - `update_program!` starts each question only when it asks it. A form that first made the questions of all functions cost 6 % in the same edit: the search for a question about a name starts at the newest one, and the questions about the codes were then the oldest.
   - The records of a build come in the order of the names, and only the new ones are sorted and written. A first form walked over all answers of a build, also those from a record of the store. It cost 2.6 % in a build without an edit: 315.5 M instructions in place of 307.7 M.
   - **The proof:** the random comparison `work-orders` found no difference in 200 random programs with 30 commands each. Two planted faults were found. In a program of about 5,500 functions, two mixed orders gave the same rows and the same code file.
   - **The cost:** the first `set` of the key press needs 0.03 % more instructions (156.63 G and 156.67 G), which is less than 0.01 s.
2. [x] **The state of a computation gets an object of its own,** `Worker`, apart from `Program`. It runs on one thread and changes no answer of a store. The limit was: no exact measure of an edit gets worse by more than 0.5 %.
   - **The proof:** two servers, with and without this change, gave the same 118,636 states, answers and records in the program of about 5,500 functions.
   - **The cost of steps 1 and 2 together,** in a program with 10,000 functions and with one processor for the server, where the count does not vary: 267.64 M instructions in place of 268.30 M when a test reaches all functions, 46.31 M in place of 46.35 M when all functions reach the edited one, and 55.56 M in place of 55.68 M when none does. A question with an answer no longer starts the loop of the search, and this saves more than the two steps add.
   - **Two rows are over the limit:** the rename of a field with 1,000 open uses (0.7 %, 0.5 M instructions) and the `set` of one function in the source of the compiler (0.7 %, 0.07 M). Their causes are not known. Each is about 0.1 ms or less.
3. [ ] **A probe with threads,** on a branch that never lands, when the run process has threads. It checks the whole editor with 1, 2, 4 and 8 threads. **It stops and goes back to the owner** when 8 threads are less than 4 times as fast as one thread of the same program, when they need more than 1.5 times its memory, or when
   a program with one thread gets more than 2 % slower.
   - The state of the open arenas (`memory.current`, its blocks and its room) is one for the process. Each thread needs its own state before two threads can run a `run_in_arena`.
   - The probe runs with the arenas and with `GIULIA_ARENAS=0`, because the arenas decide how often all threads stop for a search.
   - The machine code stays with copies of the process.
4. [ ] **The check and the plan of the tests on many threads,** with the proof of section 8 for threads.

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
2. **Memory.** Each process takes memory and searches as today, and it can move its own small values. The common part has no search. A program with one thread has no new step anywhere, so it costs nothing. **The price of design A is memory.** The text of each answer is one time
   in the common part, 0.15 GB for the key press (measured). But each process has its own tables of questions and reads. In the simulation with 8 processes, a helper ends with 22 to 33 % of the questions of the request, so all tables together are about 3 times those of today. And each process
   has garbage until its first search. Today a request searches after 1 GB of new values. With helpers, this 1 GB is for all processes together.
3. **The table of answers.** `Program` stays private in each process: the numbers of the questions, their states, the records, and all words of the running computation. Common are only finished answers. No part needs a lock. The two words of section 5.1 need an atomic step.
4. **Waiting.** Nobody waits. When two processes need the same answer at the same moment, both compute it, and the first one is kept. In the simulation this is 3.4 s of processor time with 8 processes. A circle of functions stays inside one process, because no process gives a part of a circle to another
   one. So `answer_circle!` gets all questions of the circle as today, and two processes that meet the same circle from two sides both compute all of it. The whole editor has 259 circles with at most 9 questions.
5. **The same result.** The answer to a question does not depend on the process, because it has the same reads (rule GAR-KEPT-EQUALS-NEW). The names of new things come from the request alone, before the helpers start. The slots get their numbers after the check, in the request alone. Two things depend on
   the order today, and step 2 changes them:
   - *The numbers in the store.* The rows go into the store in the order in which the answers came. A computation that stops and starts again has another order than a taken record. So the request makes one walk at the end: from each changed function through the reads of its record. This order depends only on the records.
   - *Questions that nobody reads.* A computation that stops can ask a question that its last run does not ask. The store of the key press has 215 such questions (measured). The walk does not reach them, so they do not go into the store.
6. **`fork`.** No process has two threads, so each `fork` of today works as before. A helper is the child of the request, and it ends when the request ends or when the last question has an answer. It makes no copy itself. It opens the store again for reading, as a copy that runs the tests does today.
7. **Faults.** A helper with an error, a full stack or no memory ends, and gives nothing more. A record goes into the table only when it is complete, so a dead helper leaves no half record. The request finds no answer there and computes it. When the program has a fault that hits the compiler, the request meets
   it itself, with the same message as today. Under a lack of memory, Linux must end a helper and not the request, so the server gives the helpers the largest `oom_score_adj`. With less than 8 GB of free memory no helper starts, as for the late search.
8. **The other parts.**
   - *The plan of the tests* asks questions too, for almost all of its 3.5 s. The same helpers go on with them, in step 3.
   - *LLVM* has its own processes and the shared list. They can not start before the check ends, because the text for LLVM has the numbers of the slots, and these come from the order of the whole check. With helpers, the check and the plan of the tests end after about 4 s.
   - *The store* has one writer. It gets no helpers. But the request can write it while LLVM works, which hides 3.4 s (step 4).
9. **The limit.** 0.62 s for the key press, which is 17 times faster than one processor (section 3.2). For the whole editor it is 1.10 s, which is 144 times faster, and 78 times after the repair of section 3.5.

### 5.3 The same questions for design C

These are the reasons for the words "large" in the table of section 4.

- **Memory.** Each thread fills pages of its own, so a new value needs no lock. The search writes 0 into the word that each check counts down, waits for all threads, and then runs on one thread. In the whole editor this makes the checks at most 2.0 times faster (section 3.3). Eight threads need the search eight times as often in the same time.
- **The table of answers.** Each thread can keep for itself what belongs to its running computation. The object `Worker` has it: `open_reads`, `open_marks`, `needed`, `also_needed`, `inside_count`, `outer_circle`, `handed` and `part_marks`, and for each question the mark of the last computation that
  read it. Atomic steps are enough for the state of a question and its answer, because an answer never changes in a check. Locks are needed for what grows: the texts of the names and of the answers, the list of the questions, and the list of the readers of each question.
- **Waiting.** A question that somebody computes has the number of the thread. Another thread does other work or waits. Before thread 1 waits for thread 2, it follows the chain of the waits under one lock. If the chain comes back to it, the circle goes over two threads, and one of them must take the open questions of both. This is new code in
  `find_answer!`, where a planted fault escaped five rounds of the random comparison in [the plan of the check](the-check-of-a-program-uses-all-processors.md#58-the-parts-of-the-real-program).
- **The same result.** It needs the walk of step 2 too.
- **`fork`.** The workers must end before each `fork` of the request, because the copy would have only one of them.
- **Faults.** An error of one thread ends the request, because it can hold a lock or leave a table half changed.

### 5.4 When helpers start

Helpers can not change a result, so the rule for their start can use the clock and the load. The request starts them between two questions of its outer loop, when the check needed more than 0.2 s. So an edit of one function starts none. The count is the count of the free processors, and at most 16, because more give little
(section 3.3).

## 6. Other work on the same files

| Work | State | What it means here |
|---|---|---|
| step 7 of [the plan of the memory without a search](a-part-of-a-program-runs-without-a-search.md): the open arenas | the design is approved, and the build comes before this plan (decision 5) | Section 4.1. Both plans change [Question.gl](../../compiler/Question.gl) at the start and at the end of a computation, so they are not built at the same time. |
| branch `less-live-memory`: 32 % less memory in the check | on `main` since 2026-12-26 (101245b2a) | It changes [Question.gl](../../compiler/Question.gl) and [ProgramStore.gl](../../server/ProgramStore.gl), and keeps the form of a question and of a record. It can drop the text of an old answer, so a record in the common part holds the address of a text there, and never a number of a process. Step 1 starts from it. |
| branch `one-compile-list`: the shared list for LLVM | on `main` with the same land | In the program it changes only [Code.gl](../../server/Code.gl). Step 4 starts from it. A compile process that ends with a fault gets a new one only while the request waits. While the request writes the store, the others do the rest of the list. |
| the plan "a test makes only the machine code that it calls" | stopped by the owner on 2026-12-26, after its probe | LLVM makes the code of all functions as today, so this plan counts with the whole time of LLVM. |
| step 5 of [the plan of the tasks](a-program-has-tasks-files-and-processes.md): threads for programs | open | This plan does not need it, does not replace it, and takes no part of it. |
| the JSON editor goes first | the order of the owner | No step of this plan is on the way to the JSON editor. |

## 7. The steps

**Since 2026-12-27 the steps for the workers are in [section 4.3](#43-threads-after-the-new-order-of-the-memory).** They replace the second run of step 1, and step 3. Step 2 is step 1 there. Step 4 stays, and its goal gets a new number after the probe with threads.

Each step lands alone, after its own word of the owner. Step 1 does not land. Step 5 needs no other step and no thread, so it can come at any time, also first.

- [x] **Step 1: the probe.** Approved by the owner on 2026-12-26, for the time after the JSON editor runs. **It ran on 2026-12-26, and this form of the helpers misses each limit below** ([section 3.8](#38-what-the-probe-measures)): 1.8 times faster in the key press, 3.1 to 3.6 times in the whole editor, and 2.7 and 4.1 times the memory of one process. The owner dropped this form (decision 11). A changed server that never lands: the common part, helpers for the two checks, and the request that takes answers. Its store can have other numbers than today. It measures the time of the check with 1, 2, 4, 8 and 16 processes for both programs, the work done two times, and the memory of all processes together. The memory is as important as the time (decision 9): the probe counts it as section 4.2 says, for helpers that search as today, for helpers that search after 256 MB, and for helpers that end after 256 MB, 512 MB and 1 GB. Beside each number stands that of one process, which is about what threads would need.
  *Done when* this plan has the numbers. **The plan stops and goes back to the owner when the two checks of the key press are less than 3 times faster with 8 processes,** or those of the whole editor less than 4 times. The calculation says 5.4 times and 6.9 times, or 3.6 times for the key press with slow common caches. **The same holds when no form of the helpers keeps all processes together below 2.5 times the memory of one process** and also reaches these times. In each case the owner chooses after the probe between copies, copies after the open arenas, and threads (P8).
- **Step 1 again, with the open arenas: dropped by decisions 12 and 13.** The text of the step was: It starts when the arenas run on one thread, on the branch of the probe merged with them. It runs the same two programs with 1, 2, 4, 8 and 16 processes and has the same limits as step 1. It compares instructions and cycles beside the time, because the time of one run varies by 10 to 20 % with the load. *Done when* section 3.8 has both probes side by side, and the owner chooses the final form. Steps 2 to 4 wait for this choice, and steps 3 and 4 get a new text when the choice is threads.
- [x] **Step 2: the store does not depend on the order of the work.** Built as step 1 of [section 4.3](#43-threads-after-the-new-order-of-the-memory). The walk of section 5.2, point 5. It lands without helpers and is useful alone: a store then has no question that nobody reads. *Done when* a check that answers its questions in random orders gives a store and a code file with the same bytes, in 200 random programs, and the walk costs at most 0.1 s in the
  first `set` of the key press.
- **Step 3, helpers for the check and for the plan of the tests: replaced by steps 3 and 4 of section 4.3.** The limits for the copies were: *Done when* these parts of the key press need at most 4.5 s with 8 processors in place of 14.6 s, the bytes of the store and of the code file are the same with 1, 2, 4, 8 and 16 processes, and no exact measure of a small edit gets worse by more than 0.5 %.
- [ ] **Step 4: the request writes the store while LLVM works.** Today it stores the program, then gives the slots their numbers, and then LLVM starts. With this step the numbers come first, in a transaction of their
  own, and the compile processes start before the request writes the program. The program is in the store before the tests run, as today. *Done when* the first `set` of the key press needs at most 16.5 s with 8 processors in place of 32 s, and a server that ends with signal 9 at random moments always leaves a store that is right.
- [x] **Step 5: the rows of `readers` go in sorted.** Approved by the owner on 2026-12-26, for the time after the JSON editor runs. The request keeps the pairs of a check in a list, and writes them in the order of the table before the end of the transaction (section 3.6). It changes only `write_states!` and `store_record!` in [StoreWrite.gl](../../server/StoreWrite.gl). *Done when* the states of the
  whole editor need at least 7 s less on one processor (calculated: 9.2 s), the store has the same rows as before in the comparison of the stores, and no exact measure of an edit gets worse by more than 0.5 %.
  **Done on 2026-12-26 with the branch `sorted-readers`. The first goal is not reached: the gain is 4.5 s, and not 7 s. The owner approved the land with this number.** Two runs of each side, with 1 processor:

  | The write of the states | as before | sorted | less |
  |---|---|---|---|
  | key press | 1.39 and 1.43 s | 1.16 and 1.19 s | 0.24 s |
  | whole editor | 10.7 and 11.9 s | 6.9 and 6.7 s | 4.5 s |

  The goal came from the time before the repair of the property methods. The whole editor now has 4.4 million of these rows in place of 7.0 million. All of them together need 2.0 s when they are sorted, so another form of this step can save at most 2 s more. The other 5 s are for the texts, the records and the states.
  - The list has at most 1,048,576 pairs, which need 32 MB with the second list for the sort. A full list is sorted and written, and starts again. One list for all pairs is not faster (7.5 s) and needs 0.3 GB more.
  - The exact measures of 06754b084 against `main` 97da649ec: no measure of an edit has more than 0.2 % more instructions. At first the write sorted each list, and three edits had 2.4 to 3.4 % more, because a sort of a short list costs more than it saves. So a write with fewer than 50,000 pairs writes them as they come. The first `load` of 10,000 functions has 0.45 % more instructions than on `main`, and 0.54 % more than its record. The write of the states of such a program needs 0.62 to 0.65 s in place of 0.68 to 0.73 s (three runs each).
  - The comparisons `store`, `forms` and `collect` found no difference. The near test files pass on the merge with `main` 1005c9cdd. `CloneTest` needs the new seed: with the seed of `main`, each clone compiles the changed functions of the server first, and the test needs 529 G instructions, over its limit of 490 G. With the new seed it needs about 446 G.
  - `CollectTest` compares the rows of `readers` after a check with those that `collect` makes again from the records, also for a check with more than 50,000 new rows. For the whole editor, a script did the same one time: the table has 4,636,221 rows, and the records of the same store give exactly these rows.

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
| the first `set` with 8 processors | about 3.4 s more processor time for work that is done two times (calculated) | 50 % of the time of the check |
| memory during the check, with 8 processes | the common part, and the tables of each helper | 2.5 times the memory of today |

Design C would cost each program with one thread the entry into the run process through a word of the thread. The limit for it was to be 2 %, and nobody measured it.

## 10. The risks

- **The processes slow each other down** through the common caches and the memory. Run R3 measured it: a factor of 1.15 with 8 processes, and 1.30 with 16. This is a small part of the loss.
- **Large arrays.** An array of many pages needs free pages in a row, and a large value never moves. On `main`, the check of the whole editor stopped at the limit of 4 GB with 1.55 GB free, because an array found no 129 free pages in a row (measured in another session). A helper can stop in the same way. Then
  it only ends, and the request goes on.
- **The memory of the helpers.** The check of the whole editor ends with about 2.3 GB in one process, and the whole `set` with 3.4 GB (measured, run *today*). A helper that reads many answers makes many small values, and it holds garbage until its first search. So the first number to look at in step 1 is the memory. The count of helpers can depend on the free memory, and the
  open arenas take a large part of the garbage away.
- **An answer that depends on more than its reads.** Today such a fault shows only after an edit. With helpers it can show in each `set`. The check of each taken answer finds it. This is a risk and also a gain.
- **Two agents at the same time.** Helpers use processors that a second request could use. The helpers run with a lower priority (`nice`), so the process of a request goes first.

## 11. The questions for the owner

1. ~~**Does the controlled common part concern only the compiler and the server?**~~ Yes, the owner, 2026-12-26. Programs of users keep the decision of 2026-12-17: tasks as in Julia, with shared memory, in step 5 of the plan of the tasks.
2. ~~**Can step 1 start, and when?**~~ After the JSON editor runs, the owner, 2026-12-26.
3. ~~**Can step 5, the sorted rows of `readers`, be built after the JSON editor too?**~~ Yes, the owner, 2026-12-26.

4. ~~**Copies, copies after the open arenas, or threads?**~~ The copies in the form of the probe are dropped, and the choice comes after the same probe with the open arenas, the owner, 2026-12-26.

**The owner answered questions 5 to 7 on 2026-12-27** with *"Yes"* to the recommendations of the assistant. [Section 4.3](#43-threads-after-the-new-order-of-the-memory) has the numbers. No question is open now.

An example for all three: eight workers check the editor, and worker 1 finds the result type of `draw_button`. Worker 2 needs the same type for `draw_window`.

- **With copies,** each worker is a process with a memory of its own. Worker 1 puts the type into a common part, and worker 2 reads it there. All other values of worker 1 are garbage in its own memory, and only worker 1 can free them.
- **With threads,** all workers are in one process. Worker 2 reads the type directly, and one search frees the garbage of all.

5. ~~**Do the workers of the check become threads or copies?**~~ Threads, with a probe that can still stop them (decision 12). By calculation, threads need 15 to 24 s and 2.2 GB, and copies 20 to 23 s and 9 GB. Copies would be quicker to build, because a probe of them exists.
6. ~~**Does the check still wait for the open arenas?**~~ No (decision 13). The search on many threads takes the place that the arenas had, and the arenas would then save only about 3 of 15 s (calculated).
7. ~~**Can the two parts that need no thread start now?**~~ Yes, on a branch, when the search that fetches ahead is on `main` (decision 14). For example, two workers can finish `draw_button` and `draw_window` in another order each time. With step 1, the store gets the same bytes in both cases.

## 12. Not in this plan

- **Threads for programs of users.** They stay in the plan of the tasks.
- **The build of the open arenas.** It stays in the plan of the memory without a search.
- **The read of the text,** 1.0 s of the key press. It could be divided by definitions, with another plan.
- **More than one writer of the store.** SQLite has one.
- **A second machine.**
