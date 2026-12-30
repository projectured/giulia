# The check of a program uses all processors

> **Status (2026-12-23):** approved by the owner on 2026-12-23, with the proposals of section 2. Step 1 is done, and the owner approved its land on 2026-12-24. The owner approved the start of step 2
> on 2026-12-24, and on 2026-12-25 also while the queue of the lands has entries. **Step 2 ended at its first point on 2026-12-25: a check that is 4 times faster is not possible with copies.** Section 5.6
> has the result. The owner then approved part R1 of section 5.7 on 2026-12-25, which makes one check of two smaller. It is built, and the owner approved its land on 2026-12-25. **The measure on the program of the editor for one key press, on 2026-12-26, shows no gain,** so the land stopped before the seed and waits for the owner. Section 5.8 has the parts
> of this `set`, and two repairs of the largest ones. The four repairs of the memory (section 5.11) and the shared list of step 4 (section 5.10) are on `main` since 2026-12-26 (101245b2a), with the word of the owner. Section 2 says which decisions are the owner's, and
> which are proposals of the assistant that the owner approved with the plan.
>
> **The order with the other plans (the owner, 2026-12-27):** step 3 waits until the first change of the memory is on `main`. Step 4 is done, also its measure with 32 processors. [Section 7.1 of the roadmap](the-roadmap.md#71-the-plans-that-work-on-the-same-parts) has the rules.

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
had 4 GB at that time. Since way 1 of [section 5.11](#511-the-memory-of-the-check), it has 8 GB.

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

### 5.5 The design of the probe

Written on 2026-12-24 from the code of 73fa2588, and compared with 5d3e31b6 on 2026-12-25, before any code of the probe. No measure stands behind it yet. All choices here are proposals of the assistant for the probe, and the numbers with "calculated" come from section 3.

**Three facts of the code change the way of section 5.1.**

1. **A copy can not answer all of its share alone.** The cycles of calls (`ASK_CYCLES`) read the calls of all methods of the program. The answer about a method with a condition, a `keeps` or a `declares`, and that about a test, read facts that
   need the cycles. So does the code of a function that gives an array of a struct with a condition to a method. When the share of a copy has one of these, the copy checks the bodies of the whole program.
2. **The late search and measure 5 do not fit together.** The check of 9,200 functions takes about 18 GB, so that of 18,400 takes about 36 GB, and each of 16 copies takes more than 2 GB (calculated). With a search after 1 GB, 16 copies can hold
   16 GB, and measure 5 allows 8 GB. So the sentence "with section 4 most copies need no search" in section 5.3 is wrong for this size.
3. **A copy needs a connection of its own to the store,** because a process must not use the connection of another one (`connect_again!`). This connection can see texts that another request stored later. So a copy gives back the text of each answer whose number
   is above the last text that the process of the request saw, and not the number. When a `collect` ended between the two states of the store (`is_program_current`), the copy gives nothing back, and the process of the request checks its share itself, as in P6.

**What a copy has.** The `fork` gives it all of the memory: the names, the inputs, the questions, the known answers and the marks of the compiler. It opens its connection and a file in memory, and nothing else changes. The search for free memory writes its marks into a table of
its own, so it does not copy the pages that the processes share.

**What a copy gives back:** the new names, the new questions as kind and name, the texts of the new answers, and one record for each question that it computed: the question, its answer and its reads. An answer from a circle is not in it. The process of the request
gives each of them its own number. It puts each record into `question.records` with the number 0. `load_records!` keeps such a record, so `update_program!` compares it as each other known answer, and the compiler needs no other change.

**Where the copies start.** In `finish_edit!`, before `update_program!`: only there are the groups of the functions known. The probe does this only for `set`.

**The questions that need the cycles.** Two forms are possible, and the first measure selects one:

| | Form | When |
|---|---|---|
| E1 | One round. A copy leaves each question that needs the cycles, and the process of the request answers these questions after the join. | They take at most 5 % of the time of one process. |
| E2 | Two rounds. The first one gives `ASK_BODY` and `ASK_CALLS`. After the join, the process of the request finds the cycles. New copies, which have all joined answers from the `fork`, then answer `ASK_FUNCTION` and `ASK_CODE`. | Otherwise. |

**How the shares are made,** for the three ways of section 5.4:

- *A, in turns:* function `n` goes to copy `n` modulo the number of copies.
- *B, by group:* the group with the longest text goes first, and each group goes to the copy with the shortest text until then. In the compiler, the longest of the 74 files has 9 % of the text, so with 16 copies the program needs several parts for equal shares.
- *C, in two rounds:* first the functions that at least 8 others use, in turns, then a join, then the rest in turns.

**The memory of a copy.** A copy searches when it took `8 GB / copies`, less its part of what the process of the request holds: about 400 MB for 16 copies. Each search costs up to 0.2 s with the live values of 9,200 functions (calculated: 3.0 s for 17 searches). The best way also runs one time
with a search after 1 GB, so the plan has the price of the limit.

**The settings.** The changed server reads the number of copies and the way from its environment. With one copy, it is the server of today. It writes the time of each part into its error output.

**The order of the work, with the points where the probe ends:**

1. *The parts of the check in one process,* for 18,400 functions: the read and the bind, the bodies and the calls, the cycles, what needs the cycles, and the store. Everything that must stay on one processor, together with a sixteenth of the rest, must be at most a quarter of the whole time.
   **If it is more, the goal of P8 is not possible, and the probe ends here** with a report. This needs only a clock in the server, and no copies.
2. *One way, A, with 2 copies,* for 2,300 functions, until the store is right: `texts`, `states`, `records` and `readers` have the same rows as after a check in one process. A measure of a wrong check says nothing.
3. *The two other ways,* with the same comparison of the stores.
4. *The first block of measures:* 18,400 functions with the three ways and 2, 4, 8 and 16 copies. Before and after them runs one process, which shows how much the machine changed meanwhile. The best way runs three times.
5. *The second block:* the best way with fewer and fewer functions until copies save no time, the memory of all processes together, and two large checks at the same time.

If the join takes more than a tenth of the whole time, one change of it is allowed: a copy also gives the hash of each text, because the process of the request now computes it three times for each new answer. After that, the numbers count as they are.

**The measures of each run:** the whole time; the time of the read and the bind, of the `fork`, of the shortest and the longest copy, of the join, of the cycles, of the questions that the process answered itself, and of the store; for each kind of question, how many answers more than one copy computed;
the bytes that the copies gave back; the largest memory of all processes together. A page that they share counts one time.

**The program of the measures.** `large-check-times.jl` gets the second form of section 6: the files of the compiler from `Text.gl` to `Type.gl` exist one time, and the other files exist in each part and call them. Both forms run, because the first one shows the best case.

**What the machine gives:** the code needs small jobs with 2 processors and 4 GB. The two blocks need 16 processors and 12 GB for about 30 minutes each, with no other large job.

### 5.6 The result of the probe

Measured on 2026-12-25 at 5d3e31b6 with a changed compiler, which does not land: it has a clock for each part of the `set`, and for each question. One run for each size, on 2 processors of a machine with other work. The search for free memory was
always late (`GIULIA_SEARCH_RESERVE=0`). The program is the second form of section 6 with 6 parts: 18,153 functions. No copy was made. A script of the probe, which is not on `main`, calculates the work of each copy from the time of each question and from what it read.

**The parts of the `set` in one process:**

| Part | Time | Share | With copies |
|---|---|---|---|
| read the text and bind the names | 2.5 s | 8 % | no |
| the first check | 11.1 s | 33 % | yes |
| bind the fields | 2.0 s | 6 % | no |
| the second check | 9.7 s | 29 % | yes |
| write the store | 7.9 s | 24 % | no |
| all | 33.2 s | | |

**The goal is not possible.** The parts without copies need 12.5 s, which is 37.5 %. For a `set` that is 4 times faster, all parts together can have 8.3 s. With any number of copies, the `set` gets at most 2.7 times faster. The program with 3,198 functions
has the same share: 2.05 of 5.46 s.

**The three ways,** each with the better one of its two forms. The numbers are calculated and a lower limit for the time: the `fork`, the bytes that the copies give back, and the join are not in them.

| Copies | A, in turns | B, by group | C, in two rounds |
|---|---|---|---|
| 2 | 1.24 times faster | 1.29 | 1.20 |
| 4 | 1.44 | 1.57 | 1.46 |
| 8 | 1.63 | 1.80 | 1.75 |
| 16 | 1.82 | 1.94 | 1.92 |
| 32 | 1.97 | 2.10 | 1.99 |

- **B is the best way.** With 16 copies, all copies together do 9.6 s of work two times, and A does 21.9 s, for 20.5 s of work in one process.
- **The copies give back much:** about 0.9 GB of answers with 16 copies in way B. So the join would cost more time than the plan thought.
- **The cycles of calls cost little.** The search for them takes 0.08 s, and the answers that need them 0.2 s. So the form E1 with one round is enough.

**A `set` checks a new text two times.** This was not known in section 3. The first check finds which field each `x.name` means. Then the binder writes the numbers of these fields into the definitions. This changes the text of 13,148 of the 18,153 functions, so the compiler checks them again.

**What could make the `set` faster instead.** These are calculated limits, and nobody studied yet if they are possible:

| | Change | The whole `set` | Times faster |
|---|---|---|---|
| 1 | no second check, in one process | 23.6 s | 1.4 |
| 2 | 1, and 16 copies for the first check | 14.8 s | 2.2 |
| 3 | 2, and the write of the store in half of its time | 10.8 s | 3.1 |

The first change needs no copies and no more processors, and it also helps each edit of a function that uses a field. [Section 5.7](#57-one-check-in-place-of-two) says what it needs.

**Not measured,** because the probe ended before: the time of the `fork` and of the join, the memory of all copies together, and the smallest number of functions for which copies save time.

### 5.7 One check in place of two

A proposal of the assistant from 2026-12-25. It comes from the code of 5d3e31b6. The times of the proposal are calculated from section 5.6. The owner approved R1 on 2026-12-25, and its result is at the end of this section. R2 is not approved.

**The way of today,** in `finish_edit!` of [Binder.gl](../../compiler/Binder.gl):

```
text with x.name ─> update_program!: body, facts, code ─> bind_open_fields!: writes the numbers of the fields ─> update_program!: body, facts, code
```

The binder needs only one thing from the first check: the field that each use means. This stands in the answer about the body (`ASK_BODY`). The facts, the answer about the function and its text for LLVM do not help the binder, and the second check computes
them again, because the answer about the body changed: it does not list the open uses any more.

| | Part | Files | Gain | Risk |
|---|---|---|---|---|
| R1 | **The binder runs before the facts and the code.** The first check answers only the first layer of the questions, which has the bodies. The questions of the later layers wait, as `answer_layer!` lets them wait today. After the last bind, one complete `update_program!` answers the rest. | `Question.gl`, and in `Binder.gl` the functions `finish_edit!`, `list_changed_field_users` and `read_method_answer`, which then read `ASK_BODY`. `Merge.gl` calls `update_program!` too. | about 3 of 33.2 s | low |
| R2 | **The body is not checked again.** After the bind, the compiler gives the question about the body a known answer: the one of the first check without the open uses, with a record that names the new tree. | `Question.gl`, `Checker.gl`, `Binder.gl` | at most 5 to 6 more seconds | medium |

**The risk of R1.** The last check is the same one as today, so its answers can not differ. An error in the use of a field must come with the same message, and a merge must find the same open uses. The tests of the binder and of the merge guard both, and the comparisons `servers` and `store` find a difference in the answers or in the rows.

**The risk of R2.** Today each answer comes from a computation for its own text. With R2, an answer of one text counts for another text. This is right only if the checker does the same for `x.name` and for `x` with the number of this field, in each case.
A use of a name also reads the names of the other fields of the struct, and a use of a number does not. So the record has more reads than one from a new check. Such a record is safe, but the rows of the store differ from those of a new check, and
[GAR-KEPT-EQUALS-NEW](../../documentation/rule/architecture-invariants.md#gar-kept-equals-new) needs a new comparison that checks both forms of each body.

**What stays after R1 and R2:** about 25 s. Then the write of the store is the largest part on one processor, with 7.9 s.

**Three ways to go on:**

| | Way | What the first `set` of 18,153 functions gets |
|---|---|---|
| 1 | R1, then a measure, and then a decision about R2 | about 1.1 times faster with R1, about 1.3 times with both |
| 2 | step 3 with a smaller goal | at most 1.9 times with 16 copies and 2.1 times with 32, without the cost of the copies |
| 3 | the plan ends here, and step 4 moves to another plan | nothing |

**The assistant recommends way 1, and first only R1.** R1 is small, needs no more processors and no more memory, and also makes an edit of one function shorter when its text uses a field without a number. Way 2 gives more for a first `set` on a free machine, but it needs 16 processors, about 0.9 GB of
answers between the processes, and the same work on the store afterwards. R1 and R2 also make the check smaller that the copies would divide, so way 2 stays possible later.

**The result of R1,** built on 2026-12-25 on the local branch `binder-before-code`, which is not on `main`. `finish_edit!` calls the new function `update_bodies!` until no definition gets a number any more, and then `update_program!` one time. `update_bodies!` answers the first layer, with `ASK_BODY` for each slot that changed.
[questions.md](../../documentation/package/compiler/questions.md) describes it. `read_method_answer` stays as it was, because `ShownText.gl` uses it, and the binder has `read_body_answer`.

One run for each server on ac1e2e513, with one processor and a late search, of the second form of section 6 with 6 parts. The compiler has more functions than for section 5.6, so the program has 18,620:

| | Before | With R1 | Difference |
|---|---|---|---|
| the first `set`, instructions | 330.4 billion | 289.8 billion | -12.3 % |
| the first `set`, time, on a machine with other work | 36.3 s | 31.1 s | -14 % |
| 21 edits of one function, instructions | 187.4 billion | 175.0 billion | -6.6 % |

- **The gain is a little larger than calculated:** 12 % in place of 9 %.
- **The answers are equal.** `binder`, `merges`, `texts` and `loads` found no difference in 56 rounds, and `questions` none in 8 rounds. `questions` did not reach `update_bodies!`, so it now asks for the bodies alone, two times and with a change of definitions between, for each second edit.
- **Not done before the land:** `servers` and `store`, which compare the rows of the store. The commit of the land must name them.
- **An edit costs more than on 2026-12-24, and R1 is not the cause.** The server before R1 needs 2.3 s and about 10 billion instructions for an edit of one function in the first form of the program with 26,233 functions, which is 89 µs for each function
  of the program. The measure of step 1 on 2026-12-24 gave 22 µs, on 4 processors. The instructions were not counted then, and the cause is not known.

**On a real program R1 gives no gain.** Measured on 2026-12-26, on main 34d4f2231 and on the merge b9223467c: the first `set` of the program of the editor for one key press, which the converter makes, 5,515 definitions without an error. Two runs for each
server in turns, 8 processors, a late search, a machine with other work (load 9 to 12):

| | main | With R1 | Difference |
|---|---|---|---|
| time | 43.4 and 44.4 s | 43.6 and 44.1 s | none |
| processor time | 85.7 and 89.5 s | 86.8 and 88.2 s | none |
| instructions | 824.3 and 823.9 billion | 820.8 and 820.2 billion | -0.4 % |

The two servers give the same answer, 1.5 MB. This program needs about 150 million instructions for each definition, and the artificial one about 17 million for each function. So most of its work is not in the artificial program, and the shares of section 5.6 do not hold for it.
[Section 5.8](#58-the-parts-of-the-real-program) has the parts of this `set`.

On the branch, `julia --project probe/large-check-times.jl --shared --count 6` counts the instructions of the artificial program again.

### 5.8 The parts of the real program

Measured on 2026-12-26 on main 34d4f2231, with clocks in a server that does not land. It is the program of section 5.7 for one key press: 5,515 definitions, which give 20,707 codes. One run with 4 processors, 48.95 s, 824 billion instructions:

| Part | Time | Processors |
|---|---|---|
| read the text and give the names their numbers | 0.9 s | 1 |
| the first check | 17.9 s | 1 |
| the second check, after the binder gave the fields their numbers | 2.0 s | 1 |
| the store | 6.7 s | 1 |
| the plan of the tests, which makes 17,365 of the codes | 5.3 s | 1 |
| the texts for LLVM | 0.9 s | 1 |
| LLVM, 48.7 s of the processor | 14.2 s | 4 |
| the rest | 1.0 s | 1 |

So 35 of 49 s use one processor, and R1 gives nothing because the second check is only 2.0 s. The compiler did two things there more than one time for the same input:

- **Computations that start again,** 8.9 s. 37,600 computations stopped at a missing answer and started again later, one of them 77 times. [Decision 256](../../documentation/design/architecture-decisions.md#256-the-check-of-a-body-finds-a-missing-answer-inside-itself)
  repairs this: the check of a body finds the missing answer inside itself. The same `set` needs 707 billion instructions with it.
- **The order of two methods,** 8.4 s. Each call with values of open types compared each pair of the methods of its function again, 515,000 pairs in all, and only 12 of the pairs that the search for a call without a winner reached had a common type. The compiler now looks first at the
  names of the types, which decide almost each pair. The same `set` needs 697 billion instructions with this change alone.

Both change no answer and no rule of the language. The other parts stay: the store, the plan of the tests, and the small codes, of which 9,590 have a text of less than 1,000 bytes and need 6.8 s of the processor in LLVM.

**What shows that decision 256 is right, and what does not.** One fault was put into the compiler on purpose: a question stays open when a search inside a computation gives up. 20 tests in Giulia find it. Five rounds of the random comparison `questions` do not find it, so the
comparison alone is not enough for a change of these loops. The third one of this list is in [CheckedProgramTest.gl](../../test/CheckedProgramTest.gl) and the others are in [CheckerTest.gl](../../test/CheckerTest.gl). Each name starts with `test_`:

- `checker_gives_the_same_answers_in_each_order_for_the_programs_of_start_1` to `_8`,
- `checker_gives_the_same_answers_behind_a_chain_of_each_length_for_start_1` to `_4`,
- `checked_program_gives_no_type_to_functions_that_begin_to_call_each_other`,
- `checker_finds_the_errors_of_a_condition_that_reaches_its_method`,
- `checker_gives_no_other_error_after_a_recursion_without_a_result_type`,
- `checker_gives_only_the_errors_of_an_operation_after_a_recursion_without_a_result_type`,
- `checker_gives_the_error_of_a_cycle_through_operators_to_the_definition`,
- `checker_gives_the_error_of_a_recursion_whose_method_the_run_selects`,
- `checker_needs_a_result_type_of_a_function_that_calls_itself`,
- `checker_needs_a_result_type_of_a_recursive_method_with_keywords`.

**Not tested:** an exception inside a computation. The code says that it ends the process of the server, and that the next process reads the store, so no question can stay open. No test makes such an exception.

**The longest code** limits step 4: the constructor of a struct with many fields of open types needs 2.6 s of LLVM alone, and all others at most 0.6 s. With many processors, LLVM can not end before it.

### 5.9 The parts after the two repairs, and what LLVM does

Measured on 2026-12-26 on cf8b0b2e8, which has both repairs, with clocks in a server that does not land. The same `set` as in section 5.8, one run with 8 processors, on a machine with other work (load about 8): **28.3 s, 70.4 s of the processor, 582 billion instructions,** and at most 3.0 GB. The answer has
the same bytes as before the repairs.

| Part | Time | Processors |
|---|---|---|
| read the text and give the names their numbers | 0.9 s | 1 |
| the first check | 6.4 s | 1 |
| the second check | 0.8 s | 1 |
| the store | 6.9 s | 1 |
| the plan of the tests | 2.3 s | 1 |
| the texts for LLVM | 0.6 s | 1 |
| LLVM, 51.5 s of the processor | 9.4 s | 8 |
| the rest | 1.0 s | 1 |

**Most of the codes never run.** A trap in the first byte of each function wrote down its first call, while the 130 tests ran:

| Codes | Count | LLVM, processor |
|---|---|---|
| functions that ran | 1,119 | 4.9 s |
| functions that did not run | 12,192 | 42.5 s |
| data without a function | 6,549 | 2.8 s |
| small functions that the probe did not watch | 846 | 0.9 s |

So 83 % of the time of LLVM is for functions that no test calls. The server makes them because a call with values of open types can reach them. By calculation, LLVM needs 8.5 s of the processor without them, and the `set` about 20 s. That is the best case, because the server does not know before the run which functions
it calls. A server that compiles a function when a run needs it is another design, and this plan does not decide it.

**Inside LLVM,** measured with a program that makes the same calls on the same 20,707 texts: the machine code 60 %, the optimizer 36 %, the parser 3 %, and the start of a process about 1 ms. No pass costs an unusual part: the instruction selection needs 13.6 % and InstCombine 6.5 %. But each code has a fixed cost. LLVM
builds its list of the passes for machine code again for each one, which is 11.7 % of all, and an empty function needs about 0.66 ms.

- **The fixed shares of the processes** cost more than expected here. The processes ended after 5.1 to 9.2 s. By calculation from the times of the codes, one shared list with the largest text first ends after 6.4 s with 8 processors, and after 3.2 s with 16 in place of 6.1 s. So step 4 must also sort the list.
- **The data needs no optimizer.** With the pass `verify` alone and level 0 of the code generator, all 6,549 objects have the same bytes, and LLVM needs 0.9 s of the processor for them in place of 2.1 s. That is about 0.15 s of the `set`.
- **Rejected: level 0 for functions.** It saves about two thirds of the time for the machine code, but the programs become slower.

### 5.10 Step 4: one shared list, the largest text first

A proposal of the assistant from 2026-12-26, which the owner approved on the same day. Before, each compile process got a fixed share of the codes: with 8 processors, the first one got the codes 1, 9, 17 and so on. When a share had a few large codes, its process worked alone at the end. In the `set` of section 5.9, the
first process ended after 5.1 s and the last one after 9.2 s. With one shared list, each process takes the next code when it is ready, and the list starts with the largest text. By calculation from the measured times of the codes, LLVM then ends after 6.4 s, so this `set` needs about 2.8 of 28.3 s less, which is
10 %. The time of the processor stays the same. No machine code changes, and the blocks go into the code file in the order of today, so its bytes stay the same too. A small edit with one or two codes gains nothing. The codes without a function can come with it: level 0 of the
code generator gives them the same bytes, and saves 1.2 s of the processor.

**On `main` since 2026-12-26,** together with the four repairs of section 5.11. [Decision 258](../../documentation/design/architecture-decisions.md#258-the-compile-processes-take-their-work-from-one-list) has the design and all numbers. The first `set` of the program for one key press:

- **8 processors:** 27.8 s in place of 31.6 s. In one server that has both ways, 27.4 to 29.8 s in place of 29.5 to 32.6 s, so the gain is about 2 s.
- **4 processors:** 33.0 s in place of 35.6 s.
- **The memory:** the largest memory of all processes together is 1,780 MB in place of 1,565 MB.
- **The bytes:** the code file is the same with 1, 4 and 8 processors, and with both ways in one server.
- **With the late searches of step 1** in the same server: 24.5 and 24.6 s with a peak of 2,820 MB, against 29.8 and 28.9 s with 1,733 and 1,795 MB. The numbers above are all without them, because the jobs had less than 8 GB.

- **16 processors,** measured later on the same day: 23.5 s in place of 25.8 s, with a peak of 1,877 MB in place of 1,674 MB. The code file has the same bytes. The step from 8 to 16 processors saves only 4 to 6 s, because the check runs on one processor.
- **The shares,** calculated from the measured times of the 21,207 codes: with 16 processes, the longest share is as long as the mean. With 32, it is 1.26 times the mean, because one code alone needs 2.3 s. The limit of measure 7 is 1.3.

- **The shares, measured** on 2026-12-27 with `main` 431f12112. The share of a process is its time of the processor. The runs with 16 and 32 processors had the computer alone, and those with 1 and 4 ran beside other work:

| Program | Processors | Runs | Time | Longest share against the mean |
|---|---|---|---|---|
| `build` of the compiler | 1 | 1 | 26.8 s | 1 |
| `build` of the compiler | 4 | 3 | 5.8 to 6.4 s | 1.01 to 1.02 |
| `build` of the compiler | 16 | 2 | 1.75 and 1.82 s | 1.02 and 1.04 |
| `build` of the compiler | 32 | 3 | 1.40 to 1.58 s | 1.08 to 1.17 |
| first `set` for one key press | 1 | 1 | 77.3 s | 1 |
| first `set` for one key press | 4 | 2 | 28.7 and 30.7 s | 1.02 and 1.06 |
| first `set` for one key press | 16 | 1 | 19.5 s | 1.03 |
| first `set` for one key press | 32 | 2 | 19.5 and 20.1 s | 1.13 and 1.24 |

**So measure 7 holds:** the limit is 1.3. Each program has the same bytes with each count of processors: those of its code file, and for the `build` also those of the executable.

**32 processors give little more than 16.** The computer has 16 cores with two threads each. With 32 compile processes, two of them share one core, and all of them together need 1.4 times as much time of the processor. The machine code of the `set` then takes about 2.9 s in place of 3.1 s. The 16 s before
it are the check and the write of the store, on one processor.

The codes without a function are not in this change.

### 5.11 The memory of the check

Measured on 2026-12-26 on 21791fbb0, with a count of the live values in a server that does not land. The first `set` of the whole editor, 36,022 definitions, stopped with "the run used 4294967296 bytes of memory". 2,026 MB of the 4 GB were live. 1.55 GB were free, but an array of 129 pages found no 129 free pages in a
row. The longest row had 90. Four parts of the live memory held nothing that the check needed:

| | Part | In the whole editor |
|---|---|---|
| A | the old texts of the inputs, such as the 1,300 lists of the methods of one name, one longer than the other. These lists alone have 186 MB. | 200 MB |
| B | a table with a place for each name and each kind of question, almost empty | 268 MB |
| C | room for 8 records in each question, while most questions have one | 79 MB |
| D | room for more reads in each record that is complete | 84 MB |

The owner approved the build of these four repairs on 2026-12-26. They are on `main`, and [decision 257](../../documentation/design/architecture-decisions.md#257-the-memory-of-a-check-has-no-replaced-texts-and-no-spare-room) has the design and the numbers before and after. In short:

- **The whole editor ends,** after 509 s with 4 processors. Before, it stopped after 377 s. Its answer has 2,156 errors, which are those of the program.
- **The live memory is 32 % smaller** at the same place of the check, and 21 % smaller in the program for one key press. The answers are the same.
- **The room that remains is small.** The largest process uses 3.8 of the 4 GB, and the largest live memory is 1,581 MB. A program that is half as large again stops, and also a smaller one with fewer errors, as the end of this section shows.

**What can make it smaller again.** Nobody approved these, and nothing of them is built:

- *The reads of the questions about possible slots.* The server asks 30,007 of them for the answer to the agent, with 17.8 million reads, about 285 MB. Only this answer uses them, so a question of this kind could keep no reads. A holder then asks them again after each edit, and nobody measured that.
- *The texts for LLVM go to the store early.* They have 199 MB, and the store gets them anyway at the end.
- *Small values move when a large array finds no row of pages.* Then the free memory counts whole.

**A smaller program reaches the limit too.** Two facts of 2026-12-27, from the port of the editor. They are the memory of the process, which also has the store and the tables, and not only the pages of the values:

| Program | What happened |
|---|---|
| the platform of the editor with its tests: 28,223 definitions, 0 errors, on 80c05cd08 | Each request of three rounds used 4.2 GB. Then one request for the values of all constants stopped at the limit. |
| the whole editor: 36,022 definitions with errors, many questions to one server | The server stopped at question 27 to 29. A new start on the same store brought it from 4,178 to 2,951 MB, and it answered 13 more questions. The cause of the growth is not known. |

- **Fewer errors need more memory.** The whole editor with 2,156 errors had 3.8 GB. In a form with 51 errors, its first question alone needed 4,160 MB. The probable reason, which nobody measured: the check and the machine code reach more of a
  program without errors.
- **The first point of the list above does not help a program without errors.** The server asks the questions about possible slots only to say which functions an error stops.

**Three ways to more room.** *The owner approved the build of ways 1 and 2 on 2026-12-27, each on a branch, and each land gets its own question. Nobody approved way 3.*

| | Way | What it gives | What it costs |
|---|---|---|---|
| 1 | The processes of the server get 8 GB in place of 4 GB. Tests, instances and `giulia run` keep 4 GB, because the limit is a part of what a test gives. | about 2.2 times the live memory of today: a request needs about two times its live memory, because the next search starts after as many bytes as live | A small request needs more addresses, and no more memory. A request that runs away takes 8 GB before it stops. |
| 2 | Before a run stops, one more search moves all small values, and not only those of the pages that are less than half full. | the free pages of the stop: 1.55 GB in the one stop that was measured | Nothing for a run that does not come to the limit. Near the limit, each large array can start such a search. |
| 3 | A holder starts again from the store ([its plan](../done/a-holder-starts-again-from-the-store.md)). | room for many requests in a row, and none for one request that needs more than the limit alone | The next large `set` took 151 s in place of 81 s. |

**Way 1 is built** and on `main` since 2026-12-27. [Decision 267](../../documentation/design/architecture-decisions.md#267-a-process-of-the-server-has-8-gb-of-memory) has the design and the numbers. What the build and its proof showed:

- **The values of all constants fit into 4 GB** in a new server, so they are no proof. The stop needs many requests to one server. The proof uses rounds that change 19,189 functions of the platform, as the converter does. With 4 GB, the first round
  loses its tests at the limit and the second one stops. With 8 GB, both end, with 5,123 and 5,737 MB in the largest process.
- **The free memory of a job was too small.** The number counted the memory of files as used. A store writes files, so a request in a job would stop while the job has enough memory. The number now counts files that the system can take back as free.
- **A new version of the run process compiles all codes of a store again,** because the version is a part of their key. A measure of two versions on a copy of one store must therefore give both a version that the store does not have. Without this, the new
  server needed 401 s of processor time and the old one 153 s, and nearly all of the difference came from the codes that the old one found.

**Way 2 is built.** [Decision 277](../../documentation/design/architecture-decisions.md#277-the-last-search-before-a-run-stops-empties-a-row-of-pages) has the design and the numbers. What the build showed:

- **The search does not move all small values.** The first form did this, from the last page to the first, and it did not help in the first trial: no page before the pages in use was free. The search now chooses the one row of pages that costs the fewest
  free bytes, and it moves only the values of this row.
- **It gives a run about 10 % more room when some of its arrays are large,** measured with random runs. The request with 1.55 GB in free pages did not run again, so its gain is not known.
- **It does not help when the system has no memory left** (the stop above 4 GB of [decision 267](../../documentation/design/architecture-decisions.md#267-a-process-of-the-server-has-8-gb-of-memory)). A normal search starts before that stop, as in way 1.

### 5.12 The facts of a large cycle of calls

In the compiler as a program, 1,244 methods call each other in one cycle. A small edit of one of them solves the facts of all of them again. Of 100 edits, 61 needed 3.1 to 6.1 s, and most of this time went into this one question. On 2026-12-26 the owner approved a repair on a
branch, and a probe of an own idea.

**The repair,** built on the branch `facts-without-order` ([decision 261](../../documentation/design/architecture-decisions.md#261-the-facts-of-a-cycle-of-calls-do-not-depend-on-the-names-of-its-methods)). The objects of all methods come first, then the values and their reasons, then
the promises. Called methods come first, and a method is solved again only when a summary that it reads changed. The facts no longer depend on the names of the methods, which was fault 184. On `main` since 2026-12-26 (7e2a2de20), with the word of the owner.

- **An edit of a method of the cycle:** 1.19 s in place of 2.69 s, the mean of 11 edits, and 21.9 G in place of 63.7 G instructions.
- **The first `set` of the compiler as a program with ten tests:** 14.0 and 14.8 s in place of 15.5 and 17.1 s, 14 % less instructions, and 967 MB in place of 952 MB.
- **The program for one key press:** no gain and no loss, neither for its first `set` nor for 11 small edits. Its largest cycle has 6 methods.
- **The facts:** 5 facts of 4 of the 3,596 functions of the compiler differ. All 4 functions have more than 63 objects. In the program for one key press, no fact and no reason of its 4,826 functions differs.

**The idea of the owner:** start from the old solution, because it often still fits. The probe ran 95 edits of the compiler as a program: 10 that change nothing, 30 that add an exception or a write, 30 that take one away, 15 that remove a call, and 10 that change an operator. Each time, a changed server also
compared the old solution with the exact one:

| | Edits |
|---|---|
| the edit does not reach the large cycle | 17 |
| the edit takes a method out of the cycle | 1 |
| the old solution is right for all 1,244 methods; at most the reasons of the edited method have other places | 76 |
| the old solution is too large, for one method. A start from it came to the exact one after 4 solutions of a method in place of about 2,800 | 1 |
| the old solution is too small | 0 |

- **What it could save:** the solution of the cycle, about 0.9 s of each of these 78 edits. The read of the local facts of all methods stays.
- **What these numbers do not say.** Nearly all methods of this cycle write and can throw, so one reason more or less changes little. In a program with many small cycles, an edit can change more, but then its solution is short anyway.
- **The open proof.** An old solution that still fits every step can be too large: two methods can each have a fact only because the other one has it. An edit that only adds steps can not cause this. After an edit that takes a step away, a proof is necessary. *A proposal of the assistant, not built and not measured:*
  keep the order in which the facts came into the solution, and check for the edited method that it still gives each of its facts at its place in this order. When it does, the old solution is exact. When it does not, the cycle is solved from the start.
- **The next step.** Nothing is built. It saves time only in programs with a large cycle of calls, and today this is the compiler. The recommendation is to build it after the JSON editor.

## 6. The steps

Each step lands alone, after its own word of the owner.

- [x] **Step 1: the later search.** *Built on 2026-12-23. Measures 1 to 3 hold. The owner approved the land on 2026-12-24.* A script in `probe/` makes the artificial program of section 3 and measures `set`, so that each later step uses the same one. Then P1 and P2. The script also measures the memory of the
  check with 36,800 functions, which is more than the simulation IDE has without the library. *Done when* measures 1 to 3 hold, and the plan has the number of the memory. When the check needs more than 4 GB, the plan
  stops for a decision of the owner about the region.
- [x] **Step 2: the probe of the divided check.** *Its design is in [section 5.5](#55-the-design-of-the-probe). It ended on 2026-12-25 with the result of [section 5.6](#56-the-result-of-the-probe): the goal is not possible. The owner decided on 2026-12-25 to build R1.* A changed server in a worktree, which does not land. Its program is another form of the artificial one: the files from `Text.gl` to `Type.gl` exist one time, and each
  part calls them. The probe measures the three ways of section 5.4 with 2, 4, 8 and 16 copies: the whole time, the time of the join, how many bodies more than one copy checked, and the memory of all copies together. It also finds the smallest
  number of functions for which copies save time. *Done when* the plan has these numbers, and measure 4 holds or the owner decided.
- [ ] **R1: the binder runs before the facts and the code.** Section 5.7. *Built and measured on 2026-12-25: the first `set` of the artificial program needs 12 % less instructions, and that of the program for one key press only 0.4 % less.* The owner approved the land on 2026-12-25, before the second number.
  **It stays off `main`.** Its branch `binder-before-code` changes the order of the layers of a check, which each later change of the check must know. A real program gains 0.4 % for it. The branch is kept, because a program with many uses of fields without a type can gain more. *Done when* it is on `main`, or the owner decides against it.
- [x] **The two repairs of section 5.8.** *Built on 2026-12-26: decision 256, and the names of the types before the order of two methods.* The owner approved repairs of this kind, which change no result and no rule, for the night of 2026-12-26.
  *A repair of the second one, built on 2026-12-26:* rings of 100 to 600 functions needed 1.6 to 2.4 times as many instructions, because each inner loop gave up its open questions at a circle. Now a loop hands them to the loop
  around it ([decision 256](../../documentation/design/architecture-decisions.md#256-the-check-of-a-body-finds-a-missing-answer-inside-itself)). Each program that was slower has errors, so only the error messages came later. The
  `set` of section 5.8 needs 583.7 G instructions with it, and 581.0 G without it.
- [x] **The four repairs of the memory, section 5.11.** *On `main` since 2026-12-26 (101245b2a), with the word of the owner.*
- [x] **The limit of 8 GB for the server, way 1 of section 5.11.** *Done, on `main` since 2026-12-27 (`92d6f4d63`), with the word of the owner.*
- [x] **The last search before a stop empties a row of pages, way 2 of section 5.11.** *Done, built and measured on 2026-12-27, with the word of the owner.*
- [ ] **Step 3: the divided check.** Section 5 in the compiler and in the server, with the best way of step 2, for each request that checks many functions. *Done when* measures 4 to 6 hold, and the comparison of section 7 passes 1,000 rounds.
  **[The plan of the threads](the-processors-share-the-answers-of-a-check.md) replaces this step.** The probe of this step reached 2.7 times with copies, and its goal was 4 times. The owner decided on 2026-12-27 that the workers of the check become threads with one memory.
- [x] **Step 4: one list for the compile processes.** *Done. On `main` since 2026-12-26 (101245b2a), and measured with 32 processors on 2026-12-27: [section 5.10](#510-step-4-one-shared-list-the-largest-text-first).* P7 in [Code.gl](../../server/Code.gl). The language has no atomic values, so the list is a file in memory whose place all processes share: each process moves the place by one
  and gets the place of its next function. The blocks go into the code file in the same order as today. *Done when* measure 7 holds, and the code file has the same bytes with 1, 4 and 32 processes.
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
| 7 | the longest share of 32 compile processes against the mean, for a `build` of the compiler | 2.2, calculated; 1.08 to 1.17 with the list, measured | 1.3 |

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
