# The check of a program uses all processors

> **Status (2026-12-23):** approved by the owner on 2026-12-23, with the proposals of section 2. Step 1 is done, and the owner approved its land on 2026-12-24. Section 2 says which decisions are the owner's, and which
> are proposals of the assistant that the owner approved with the plan.

## 1. The goal

On 2026-12-23 the owner asked how the compiler can do more work in parallel than today. The owner then named the target: the compile of projectured and of a large simulation IDE, which have many more
functions than the programs of today. Stock Julia is slow there in the inference of types.

**The problem.** The machine code of a program is made on all processors, and its tests run on all processors. The check of one program uses one:

```
text ─> read, bind ─> check: types, errors, facts, text for LLVM ─> store ─> LLVM ─> code file ─> tests
        └──────────────────── one processor ─────────────────────────┘     many     one          many
```

In a small program this is a small part. In a program of the size of the editor it is almost all of the time: 39 s for 18,400 functions, while LLVM would need about 3 s on 32 processors (section 3).
[GR-ALL-PROCESSORS](../../documentation/requirement/accepted-requirements.md#gr-all-processors) asks for work on each free processor, and says that the check of one program does not do it yet.

This plan answers one question: **how does the first check of a program with the size of the editor get at least 4 times faster, with the same answers?**

It also serves each request that checks a whole program: `load`, `set --whole`, a large `merge`, an edit that reaches many functions, and the first request after a new version of the compiler, which checks
each program again.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The target is a program of the size of projectured and of a large simulation IDE, and not a small one. | the owner, 2026-12-23 |
| 2 | The measures use an artificial program until Giulia can take the real ones. Then the same measures run on projectured and on the simulation IDE. | the owner, 2026-12-23 |
| 3 | The plan starts with the later search for free memory, and then has a probe of the divided check. | the owner, 2026-12-23 |

The other decisions are proposals of the assistant. The owner approved them with the plan.

| | Proposal | Rejected |
|---|---|---|
| P1 | The process of a request of the server searches for free memory the first time after 1 GB, and later after 1 GB or as many bytes as live. This changes [decision 162](../../documentation/design/architecture-decisions.md#162-the-next-search-starts-after-32-times-the-bytes-that-live-from-64-mb-to-256-mb) only for these processes. | The same limit for each run: a program of a person would then need up to 1 GB in place of 67 MB. |
| P2 | When the machine has less than 8 GB of free memory, the process keeps the limits of decision 162. The answers do not depend on the limit. | A fixed limit: many large requests at the same time could fill the machine. |
| P3 | Copies of the process divide the check, made with `fork`, as for the machine code. | Threads. They are step 5 of [the plan of the tasks](a-program-has-tasks-files-and-processes.md), after two open steps. The program of the compiler is also one table that each question changes, so threads need a lock for each question. |
| P4 | A copy gives back its answers with their records, and the process of the request uses each one as a known answer from another program. So it compares each record before it uses the answer. | The process takes the answers without a comparison. This is faster, but a wrong answer of one copy would then go into the store. |
| P5 | The compiler has a function that says "these functions need a check", and the server makes the copies in it. A program without a store has an empty form of this function in [NoStore.gl](../../compiler/NoStore.gl). | A `fork` in `compiler/`. It breaks [GAR-COMPILER-IN-ITS-LANGUAGE](../../documentation/rule/architecture-invariants.md#gar-compiler-in-its-language). |
| P6 | A copy that ends with a fault gives nothing back, and the process of the request checks its share itself. So a fault gives the same message as today. | A special message for a fault in a copy. |
| P7 | The compile processes take the next function from one shared list, with the longest text for LLVM first. | The fixed shares of today. At 32 processes, the longest share is 2.2 times the mean. |
| P8 | The plan goes on after step 2 only when 16 copies make the whole check of 18,400 functions at least 4 times faster than one process after step 1. Otherwise it stops for a decision of the owner. | Build the divided check without this number. |

## 3. What the measures showed

All numbers are from 2026-12-23, on a machine with 32 hardware threads and other work.

**The artificial program.** It is the source of the compiler, taken 1 to 16 times. Each time gets other names for its functions, structs and constants. One more function calls all of them. One copy has
2,300 functions, and an executable of it has the code of 1,949. The program has no tests, so `set` makes no machine code. [large-check-times.jl](../../probe/large-check-times.jl) makes it and measures it.

**`set` of the whole program: the check and the store, on one processor.** Both forms ran at the same time, each on two processors. The usual search has the limits of decision 162, and the late search is that of step 1.
The rows with 2,300 and 9,200 functions are the mean of 3 and 2 runs, and the others are one run.

| Functions | Usual search | Late search | Late, for each function | An edit of one function after it |
|---|---|---|---|---|
| 2,300 | 3.1 s | 2.8 s | 1.2 ms | 50 ms |
| 4,600 | 7.5 s | 5.7 s | 1.2 ms | 113 ms |
| 9,200 | 17.2 s | 12.4 s | 1.3 ms | 211 ms |
| 18,400 | 39.3 s | 31.0 s | 1.7 ms | 404 ms |
| 36,800, with the reader of the memory | not measured | 76.0 s | 2.1 ms | 859 ms |

**The memory of the server and all its processes** during this `set` is at most 1.5 GB for 9,200 functions with the late search, and 0.9 GB with the usual one. For 36,800 functions it is 3.7 GB. This is near the region of a process, which
has 4 GB (`MEMORY_LIMIT`).

**What fills the time,** from the first profile of the program with 18,400 functions, with the usual search. This run needed 47.1 s with the profiler and more other work:

| Part | Time | Share |
|---|---|---|
| the search for free memory in `Machine.c` | 21.6 s | 46 % |
| the code of the compiler and the server; the hash of texts `compute_text_hash` is 3.4 s of it | 16.9 s | 36 % |
| the kernel | 3.3 s | 7 % |
| SQLite | 2.5 s | 5 % |
| the C library and the rest of the run process | 2.4 s | 5 % |

**A correction.** The first measure of the late search gave 13.4 s in place of 23.3 s for 9,200 functions. Its two runs were not at the same time, and the usual one ran with the profiler. With both forms at the same time, the gain is 28 % and not 42 %.

**LLVM.** The `build` of 9,200 functions took 15.0 s on 4 processors. The four compile processes used 50 s of processor time together, which is 6.4 ms for each of the 7,800 functions that it compiled. So the program of 18,400 functions needs about 100 s,
which is 3 s on 32 processors with equal shares. This last number is calculated.

**The shares of LLVM** are fixed: process 3 of 32 gets the functions 3, 35, 67 and so on. The calculation takes the size of a block as its cost, for the 1,948 functions of one `build` of the compiler:

| Processes | Longest share against the mean: today | With one list | With the longest first |
|---|---|---|---|
| 4 | 1.13 | 1.00 | 1.00 |
| 8 | 1.21 | 1.01 | 1.00 |
| 16 | 1.56 | 1.17 | 1.00 |
| 32 | 2.21 | 1.77 | 1.21 |

**The size of the real programs.** A count by text finds about 15,700 written methods in projectured, without the library of Julia. The simulation IDE needs them and about 10,500 more.

**Stock Julia,** for comparison, from a measure of the build of projectured on 2026-10-30 with Julia 1.13.1: the recorded calls of the image of the platform needed 80.5 s, with 39 s of inference and about 12 s of LLVM on 16 threads. Julia has 65,840 codes for 15,214 methods of
the editor. Giulia normally checks a method one time, so it has fewer pieces to check.

**What these numbers do not say:**

- The bodies of the editor are not those of the compiler. The editor has more open types, closures and keywords.
- The 8 parts of the program do not call each other. A divided check of it could look too good, so the probe of step 2 uses another form.
- A function of the editor can need more memory than one of the compiler. Then a program of the size of the simulation IDE can need more than the region of 4 GB.

## 4. The later search

Each search goes through all values that live, and they grow with the program. In the `set` of 9,200 functions, 429 MB lived at the end. The process took 17.7 GB, so almost all of it dies early. With the
usual limits, a search comes after 256 MB, and later after as many bytes as live: 58 searches, which took 8.5 s. With a search after each 1 GB, 17 searches took 3.0 s and found the same values.

The process of a request ends after its answer, and its memory goes back to the system. So it can wait longer than a program that runs for days. The server says this to the run process at the start of the
request, with a function of the run process beside `give_back_free_memory`. The limit of 1 GB is a quarter of the region, which is the largest limit that `compute_search_size` gives.

A holder, an instance, a test, a program and an executable keep the limits of decision 162. Measure 3 shows that the small edits do not change.

**What step 1 built** ([decision 187](../../documentation/design/architecture-decisions.md#187-a-request-of-the-server-searches-for-free-memory-late)):

- The server calls `delay_searches` at the start of the process of a request, and `end_search_delay` in a process that lives long: the next holder, and the request of `giulia run`.
- The run process reads the free memory at the moment when a search is due, and not at the start of the request. So a small request pays nothing.
- The limits of the control groups count too, such as that of a job or of a container. In a job of 4 GB, a request had the usual limits, and the 527 checks of three test files passed.
- A search waits in steps of 256 MB, and each step reads the free memory again. So ten requests that all see 8 GB take at most 2.5 GB before they look again.
- The pages that a late search frees stay for the run. Without this, the kernel needed 21 % of the time in place of 8 %, and the gain was 17 % in place of 28 %.
- A new setting, `GIULIA_SEARCH_RESERVE`, has the 8 GB of P2 in megabytes. The test and the measures need it: 0 is always late, and a very large number is never late. The exact rows run with the usual limits, so measure 3 guards the small edits, and the probe measures the late search.
- Large pages of the system (`MADV_HUGEPAGE`) gave no gain in a probe, so they are not built.
- The read of the free memory keeps the error number of the last call of C. Without this, one of 69 test files failed: a search came between `mkdir` and the read of its error number.
- With 9,200 functions, both forms gave the same answers to 7 requests, and stores with the same 990,789 rows.
- The checks of the merge with 3eac233d on 2026-12-24: 75 of 77 test files passed at once. `HolderTest` passes after the correction of one expected answer, and `CloneTest` uses 11.5 % of the budget with a new seed, in place of
  13.8 %. The seven comparisons `servers`, `store`, `collect`, `queries`, `loads`, `builds` and `instances` found no difference. No exact row differs from the run on the base by more than the spread between two runs.

## 5. The divided check

### 5.1 The way

1. The process of the request reads the text, binds the names and gives the compiler its inputs, as today.
2. When enough functions need a check, it makes copies of itself. Each copy gets a share of the functions.
3. Each copy asks for the answer about each function of its share and for its code (`ASK_FUNCTION` and `ASK_CODE`). This also answers all questions below them.
4. Each copy writes its new answers into a file in memory, each with its record.
5. The process of the request reads these files. It changes the numbers of texts and names of the copy into its own numbers.
6. It then finds all answers with `update_program!`, as today. `load_records!` gives it the records of the copies beside those of the store. A record that fits gives its answer, and the process computes nothing.
7. It writes the store in one transaction, as today.

Two things exist already and carry this way. The compiler takes a known answer when each question of its record has the same answer now
([the third way to an answer](../../documentation/package/compiler/questions.md#how-the-compiler-finds-an-answer)). And the server gives the compiler such records at one place, `load_records!`.

### 5.2 Why the answers stay the same

- The process of the request compares each record before it uses the answer. So an answer of a copy has the same rule as an answer of the store
  ([GAR-KEPT-EQUALS-NEW](../../documentation/rule/architecture-invariants.md#gar-kept-equals-new)).
- When a copy gives too little, or nothing, the process computes the rest itself.
- An answer from a circle of functions has no record. A copy does not send it, and the process computes it again.
- The process asks in the same order as today, so it also writes the rows of the store in the same order.

### 5.3 What costs time

- **Work that is done two times.** 301 of the 2,295 functions in `compiler/` have a written result type. For each other called function, a copy must check the body of that function to know its result. When two
  copies call the same function, both check it. The choice of the shares decides how often this occurs.
- **The join.** The process changes the numbers of each record and compares it. Each new text needs its hash, so a copy sends the hash with the text.
- **What stays on one processor:** the read and the bind, the cycles of calls of the program, the join, and the store.
- **Memory.** Each copy has its own new values. It makes only a part of the values of the whole check, so with section 4 most copies need no search.

### 5.4 The three ways to choose the shares

| | Share | Good | Bad |
|---|---|---|---|
| A | in turns: function 1 to copy 1, function 2 to copy 2 | equal shares | much work is done two times |
| B | by group, which is a file of the program | functions of one file often call each other | a large group makes a long share |
| C | in two rounds: first the functions that many others call, then the rest | the second round finds the answers of the first one | two joins |

The probe measures all three, and step 3 builds the best one.

## 6. The steps

Each step lands alone, after its own word of the owner.

- [x] **Step 1: the later search.** *Built on 2026-12-23. Measures 1 to 3 hold. The owner approved the land on 2026-12-24.* A script in `probe/` makes the artificial program of section 3 and measures `set`, so that each later step uses the same one. Then P1 and P2. The script also measures the memory of the
  check with 36,800 functions, which is more than the simulation IDE has without the library. *Done when* measures 1 to 3 hold, and the plan has the number of the memory. When the check needs more than 4 GB, the plan
  stops for a decision of the owner about the region.
- [ ] **Step 2: the probe of the divided check.** A changed server in a worktree, which does not land. Its program is another form of the artificial one: the files from `Text.gl` to `Type.gl` exist one time, and each
  part calls them. The probe measures the three ways of section 5.4 with 2, 4, 8 and 16 copies: the whole time, the time of the join, how many bodies more than one copy checked, and the memory of all copies together. It also finds the smallest
  number of functions for which copies save time. *Done when* the plan has these numbers, and measure 4 holds or the owner decided.
- [ ] **Step 3: the divided check.** Section 5 in the compiler and in the server, with the best way of step 2, for each request that checks many functions. *Done when* measures 4 to 6 hold, and the comparison of section 7 passes 1,000 rounds.
- [ ] **Step 4: one list for the compile processes.** P7 in [Code.gl](../../server/Code.gl). The language has no atomic values, so the list is a file in memory whose place all processes share: each `read` of 8 bytes gives the next number
  to one process. The blocks go into the code file in the same order as today. *Done when* measure 7 holds, and the code file has the same bytes with 1, 4 and 32 processes.
- [ ] **Step 5: projectured and the simulation IDE.** The program comes from the converter of
  [the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md).
  1. *A first sample,* when step 3 is done: the methods of projectured that Giulia accepts at that time. The plan map of 2026-12-23 has 3,657 of 15,812. It shows if the time for each function is near that of the artificial program.
  2. *The whole programs,* when Giulia takes them: first projectured, then the simulation IDE. The same measures, beside the time of stock Julia for the same source.

  *Done when* this plan has both reports. When a real program needs more than 1.5 times the time of the artificial one for each function, the report names the cause.

Step 4 needs no other step. Step 2 needs step 1, because its limit counts from there.

## 7. The proof and the measures

**The proof.** A divided check gives the same store as a check in one process. A random comparison makes programs, edits and merges, and runs each one with 1, 2 and 5 copies. The answers of the server and the rows of the store must be equal.
In some rounds a copy ends with a signal in the middle of its work. The rounds have circles of functions, errors, closures and methods without a written result type.

| | Measure | Today | Limit |
|---|---|---|---|
| 1 | `set` of 9,200 functions into an empty program | 17.2 s; 12.4 s after step 1 | 15 s after step 1 |
| 2 | the largest memory of the server and its processes during measure 1 | 0.9 GB; 1.5 GB after step 1 | 2.5 GB |
| 3 | the exact rows of the small edits in `measure/record.tsv` | the records | no row is worse than its step |
| 4 | `set` of 18,400 functions with 16 copies, against one process after step 1 | 1.0, which is 31.0 s | at least 4 times faster |
| 5 | the largest memory of all copies together during measure 4 | – | 8 GB |
| 6 | an edit of one function in the program of 18,400 functions | 404 ms | no slower than before step 3 |
| 7 | the longest share of 32 compile processes against the mean, for a `build` of the compiler | 2.2, calculated | 1.3 |

Measures 4 and 5 need 16 free processors and 8 GB for some minutes. They run in the evening, in the place that the coordinator of the lands gives.

## 8. The risks

- **The join can cost more than the copies save.** Then step 2 ends the plan, and step 1 and step 4 still give their gain.
- **Other branches change the same files.** On 2026-12-23, eleven branches change `runtime/Machine.c`, and ten of them also `compiler/Question.gl`. The change of step 1 is a few lines. Step 3 puts its code into new files.
- **Many agents at the same time.** Each large request makes one copy for each processor, as for the machine code today. The probe of step 2 also runs two large checks at the same time.
- **The artificial program can mislead.** Step 5 is the answer, and its first part does not wait for the whole editor.

## 9. Not in this plan

- **The edit of one function takes time for each function of the program:** 22 µs for each one, so 50 ms with 2,300 functions and 859 ms with 36,800. The cause is not known.
- **LLVM starts while the check still runs.** On 4 processors this could take the first `set` of 10,000 small functions from 8.5 s to 4.6 s at best. On 32 processors LLVM is short, so it gives little.
- **A small edit is slower with more processors.** In a program of 10,000 functions, the edit of one function took 117 and 135 ms on 1 processor, and 179 and 184 ms on 4. Each number is the median of 20 edits. The cause is not known. It is a candidate for a round of
  [the plan of the measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md#9-the-rounds).
- **A faster hash of texts,** which is 7 % of the large check. It is a candidate for a round too.
- **The server in Julia.** It keeps the check on one processor, and it goes away.
