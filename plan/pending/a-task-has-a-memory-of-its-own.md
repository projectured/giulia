# A task has a memory of its own

> **Status (2026-12-26): the design and the plan are approved, and step 1, the probe, is done** ([its numbers](#93-the-result-of-the-measurement)). The owner ordered the design, answered its four questions and approved both with *"Yes to all"* on 2026-12-26. On the same day the
> owner said *"You can implement this plan"* (19:48 UTC). The steps go in their order, and the plan still stops where section 4 names a decision of the owner: step 2 needs the new measurement and a word of the owner with its numbers.
> **The new measurement is done (2026-12-27)** ([its results](#104-the-results)), and all three ways hold. In the evening of the same day the owner chose the order: *"Ok, do 1 and 2, but I guess 3 and 4 also makes sense"*. So the
> search first fetches ahead (F), then it runs on many threads (B), and then step 2 comes (A) ([the order](#the-proposal)).
> Nothing of the language is built. The exact design of step 2 is in [section 12](#12-step-2-in-detail-the-open-arena-on-one-thread) since 2026-12-28. The owner approved it on the same day, and its parts are in work.
> The design is in [memory with threads](../../documentation/design/memory-with-threads.md).
>
> **The order with the other plans (the owner, 2026-12-27):** one agent does all work on the search, the arenas and the garbage of the compiler, and this plan leads it. Its new measurement decides which change of the memory comes first. [section 7.1 of the roadmap](the-roadmap.md#71-the-plans-that-work-on-the-same-parts) has the rules.

## 1. The goal

With threads as planned today, all tasks share one memory, and each search for free memory stops all of them. This plan answers one question:

**Can a task keep its garbage in a memory of its own, which it searches and frees while all other tasks run, so that each accepted program still gives a result of stock Julia?**

## 2. What is decided

[The design](../../documentation/design/memory-with-threads.md#what-is-decided) has the decisions of the owner, and [their words](../../documentation/design/memory-with-threads.md#the-answers-of-the-owner). These are proposals of the assistant, approved with the plan:

| | Proposal | Rejected |
|---|---|---|
| M1 | An open arena belongs to a task, and a whole task can run in one. So the language gets no new word for the memory of a task. | A new type for the heap of a thread. |
| M2 | At a write that breaks the rule, the whole arena joins the older memory before the write. | The join at the end of the block (P15). Another task could see the value before. |
| M3 | A value that can not change is copied at such a write: a text, a number, small structs of at most 64 bytes together, the function of a new task. The task remembers the common copy of each text until the next search. The pages of a text of more than 16 KB change to the common memory without a copy. | A join for each of them. Each start of a task would then make the arena join. |
| M4 | The search of the common memory reads the live values of the open arenas, and frees their garbage too. | A list of the references that go out of each arena. |
| M5 | All arenas together get the garbage that one memory can have today, and each one at least 1 MB. | The limit of today for each arena: 8 tasks could hold 2 GB of garbage (calculated). |
| M6 | A start of a task that is no loan is allowed in an arena. When it takes a value of the arena, the arena joins. | An error, as in P17. A function of a library that starts a task would then stop the program. |
| M7 | `never_races` refuses a call that the compiler does not know. | A check in the run. It would find a race only when it occurs. |
| M8 | Each write of a reference that can run while a block is open has a check, also in code that C calls. | The proof of P14. It is wrong after a join in the middle of a block. |
| M9 | After a join, the task takes the memory that its arena joined, until it took as much as the join gave away, and at least 1 MB. A new arena opens only at a check of the code. | A new arena at once. A loop with 100,000 passes would give away 6.5 GB of pages (calculated). |
| M10 | A `@sync` with a `lend` inside always waits for each lent task, and so the loan ends at one place. | The `@sync` of Julia. It does not wait when its own body throws. |
| M11 | A function with `never_races` can change its arguments, and each caller shows that the argument is its own. | An error for each change of an argument. No function such as `sort!` could then keep the word. |

Another session looked for programs that break the design on 2026-12-26. It found programs that break each of its seven claims, and ten of them could break memory. M3 and M8 to M11 come from its answer.
A second look at the repairs found five more. So a reader alone does not find all of them, and step 1 also has a model of the rules that random programs attack.

## 3. What it changes in other plans

| Plan | What changes |
|---|---|
| [A part of a program runs without a search](a-part-of-a-program-runs-without-a-search.md) | Step 7, the open arenas, is built in the form of step 2 here. Step 3, the closed arenas, gets step 4 here in place of its part 4. P14, P15 and P17 have the new form. Steps 4 to 6 stay, and the count of a `Counted` is atomic. |
| [A program has tasks, files and processes](a-program-has-tasks-files-and-processes.md) | Step 5, the threads, stays as it is. Only the search of the common memory stops all threads. The room for new values belongs to a task that has an arena, and else to the thread. |
| [The processors share the answers of a check](the-processors-share-the-answers-of-a-check.md) | Its decision 7 said that the controlled common part is only for the compiler and the server. The rules are for all programs now. Its first probe is done. The same probe runs again after step 2 here, and then the owner chooses between copies and threads. |

**What step 5 of the plan of the tasks must prepare** (the session that builds the tasks checked this in the code on 2026-12-26):

- One machine for each thread. How the code of a program finds the machine of its thread is open there, and the room and the limit of a task depend on it.
- One table of the scoped values for each thread.
- An owner in the entry of each page, with an atomic read and write, because another thread can take a page while a search looks at it. A lock for the lists of the pages, of the fixed values and of the symbols.
- One function for each write of a reference in the C code, so that the check of this plan goes into one place.
- A state "searches its arena" beside "runs", "waits" and "is in C".

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and its commits. A step starts only after a word of the owner, and it writes its exact design here first.
No step starts before the JSON editor runs. Then a new measurement of the check of the whole editor comes, and the owner decides about step 2 with its numbers. Step 2 comes before the check on all processors.
The owner chose this order on 2026-12-26. It replaces the order of 2026-12-25, where the open arenas came after the check on all processors. The reasons of the assistant: open arenas already help with one processor, and
the check on all processors needs them with threads and with copies. The price: the check on all processors comes later, and it can make a part of the gain smaller.
The owner also agreed on 2026-12-26 to wait for the measures of [the processors](the-processors-share-the-answers-of-a-check.md) of that evening. They belong to the new measurement. If they show that the memory is not the cause of
the lost time, the order goes back to the owner. They show the opposite: the search for free memory is the largest part of the lost time, 4.4 of 11 s with 8 processes ([its section 3.8](the-processors-share-the-answers-of-a-check.md#38-what-the-probe-measures)). So the order stays.

- [x] **Step 1: the probe, done on 2026-12-26.** Two parts, both without the compiler.
  1. **Done on 2026-12-26** ([section 9.1](#91-the-model-of-the-rules)). *A model of the rules,* a small program in stock Julia. Its values, memories, tasks and loans are plain data. Random steps write, join, copy, search, lend and throw. After each step it checks that no value refers to a memory that the rule forbids, or to a value that is free.
     It must find each fault of the two reviews again when its repair is taken out, but for those that need C code.
  2. **Done on 2026-12-26** ([section 9.3](#93-the-result-of-the-measurement)): 4.66 times as fast. *The time,* in a small C program with 1, 2, 4, 8 and 16 threads. Each thread makes much garbage and puts a few results into a common table. It runs in three forms: one memory with a
  search that stops all, own memories with a search of each one, and own memories that become free at the end of a block. It measures the time of the whole run, the longest stop, the join, the end of a block of 64 KB and of 1 GB, and the check of a write.
  *Done when* the model finds no fault in 100,000 random runs, and this plan has the numbers. **When 8 threads with own memories are less than 1.5 times as fast as 8 threads with one memory, the plan stops for the owner.** The probe also gives the time of 8 processes that share nothing.
- [ ] **Step 2: the open arena on one thread.** Before it, the owner chooses with the comparison of [section 10](#10-the-choice-before-step-2). `run_in_arena` and `make_beside`, the check of a write, the join, the copy of small values, the wait inside a block, the search of one arena, and `search_after`.
  The switch of a task also exchanges its room and its limit. The search gets lists of its own for each memory and walks over the pages of this memory, where it walks over all pages today. The containers of the library make a new array with `make_beside`. It replaces parts 2 and 3 of step 7 of the older plan.
  **Its exact design is in [section 12](#12-step-2-in-detail-the-open-arena-on-one-thread) (2026-12-28).** The owner approved it and its build on the same day.
  *Done when* 10,000 random programs with arenas and tasks on one thread give the result of stock Julia, and measures 1 to 3 hold.
- [ ] **Step 3: own memories beside running threads.** It needs step 5 of the plan of the tasks. The pages and the room of a task with an arena, the search of one arena while other threads run, the search of the common memory
  through all arenas, the limits, and the copy of the process.
  *Done when* the proof of section 5 holds with 1, 2, 4 and 8 threads, and measures 4 to 7 hold.
- [ ] **Step 4: closed arenas for many threads, and `never_races`.** It needs parts 1 to 3 of step 3 of the older plan. `enter` as a lock, `try_enter`, a thread that takes an arena over, the restriction with its messages, and
  the table that only grows as a type of the library, on atomic elements of an array.
  *Done when* each row of [the table of safe values](../../documentation/design/memory-with-threads.md#when-two-tasks-can-use-the-same-value) has a program that keeps the word and one that breaks it.
- [ ] **Step 5: the loan to other tasks.** `lend` inside of `@sync`, the refusal of a helper that changes or keeps the value, and an arena without a search while the loan is open. It needs `@sync` of the plan of the macros.
  *Done when* each rule of the loan has a program that breaks it and gets the error at the right line.
- [ ] **Step 6: the proof and the measures,** with a report in this plan.
- [ ] **Step 7: the measurement for an own memory of each task by itself.** The tasks of the editor run in arenas with a setting. It counts how often they join, and what the checks cost. It builds nothing that stays.
  *Done when* this plan has the numbers and a proposal for the owner.

## 5. The proof

For 10,000 random programs with arenas, tasks, channels, scoped values, weak references and exceptions:

1. The program gives the same result with `run_in_arena` and with a plain call of its block. It gives the result of stock Julia, where `run_in_arena`, `make_beside`, `lend` and `enter` are small functions.
2. After each block and after each search, a check walks through all values. No value refers to a free page or to a memory that the rule forbids.
3. A free page has a pattern, and no run reads it.
4. The same holds with a search after each 100 values, with a join at random writes, and with each number of threads.

**Tests of their own** for the cases that random programs do not find: a function that C calls inside a block, an exception with a touched value, a result whose address C has, an exception in the body of `@sync`, and the exception of a helper that
holds a lent value. The random programs must write into a value after a join, use `make_beside` on an outer arena, and use `objectid`. They also need blocks in each other with a join of the inner one into the outer one, a join before a list such as `Any[1, items...]`, a text that dies and
gives its address to another one, and a helper whose exception the parent catches inside the block.

**Planted faults** show that the proof finds a mistake: a write without a check, a join after the write, a write of the C code without a check, a search of an arena with an open loan, and a search of the common memory that leaves one arena out.
The C code also runs with the thread sanitizer of the C compiler.

## 6. The measures

The limits are proposals of the assistant, approved with the plan. Measure 3 has a new limit after step 1 ([section 9.3](#93-the-result-of-the-measurement)), which the owner approved on 2026-12-26.

| | Measure | Limit |
|---|---|---|
| 1 | a program without the new words: its machine code | equal to that before the plan |
| 2 | an open arena that makes nothing, and a write with a check | 30 ns, and 2 ns more than without the check |
| 3 | the end of a block with 1 GB | at most 1 µs, without the return of pages to Linux |
| 4 | the time of a task that takes no memory, beside 7 tasks that search their own arenas | at most 2 % more than beside 7 tasks that only compute |
| 5 | the longest stop of all tasks beside 7 tasks that search their own arenas | at most the longest search of an arena, and 1 ms |
| 6 | 8 tasks with much garbage and few results, with arenas against the common memory | at least 1.5 times as fast, and no more memory |
| 7 | a program with one thread and no arena, after step 3 | at most 1 % more instructions |

## 7. Not in this plan

- **Threads in the compiler.** Another plan decides that. This one only gives the rules.
- **A search of the common memory on many threads.** Only the marks inside the arenas are divided between the threads. [Section 10](#10-the-choice-before-step-2) compares it with step 2. When the owner chooses it, it gets a plan of its own.
- **An own memory for each task by itself.** Step 7 only measures it.
- **A proof that tasks never wait for each other in a circle.** `never_races` says nothing about it.

## 8. Risks

- **The searches of the own memories eat the gain.** In the probe with processes, 8 processes were only 3.1 to 3.6 times faster, and the search was the largest part of the loss. A task with an own memory also searches it. The gain comes only when most
  garbage becomes free at the end of a block. This is the reason for step 1. Its result: the searches of arenas that keep 16 MB each have 37 % of the processor time of 8 threads, and the gain stays 4.66 times. How much garbage of a real program becomes free, step 2 must show.
- **The processors share the memory of the machine.** This limit is smaller: 8 processes that share nothing slow each other by a factor of 1.15, and 16 by 1.30.
- **An arena that always joins.** One forgotten write takes the gain away, and the program stays correct, so nobody sees it. The report of a run counts the joins and names their writes. A program such as the compiler needs a test that fails when this count grows.
- **A write in the C code without a check.** Then a common value refers to a page that becomes free. The walk of the proof finds it, and [the table of the ways](../../documentation/design/memory-with-threads.md#a-write-that-breaks-the-rule) lists the places.
- **Many tasks with arenas** need a page of 64 KB each.
- **An edit reaches further.** The first `run_in_arena` of a program gives new machine code to each function that the block can reach, because their writes get a check.

## 9. Step 1 in detail

### 9.1 The model of the rules

[probe/own-memory-rules.jl](../../probe/own-memory-rules.jl) runs random programs on two machines at the same time, one operation after the other:

- **The machine with the rules.** Its memory is a list of numbered places. A reference is the number of a place, and a free place is used again at once. So a rule that is wrong reads a wrong value, as in the real machine.
- **The machine of Julia.** It has one memory, and nothing becomes free.

After each operation a check walks through all values that a task can reach, in both machines together. It fails when

1. a reference leads to a free place, or to another value than in Julia,
2. a value that can change exists two times, or its `objectid` or the address that C has is another one,
3. a value refers to a memory that [the rule for references](../../documentation/design/memory-with-threads.md#one-rule-for-all-references) forbids,
4. a task holds a value in the arena of another task without a loan, or takes memory from such an arena,
5. a `WeakRef` is empty, but in Julia something still holds its value,
6. two tasks use a lent value, and one of them changes it.

| In the model | Its operations |
| --- | --- |
| values | nodes, lists of two parts, shared variables, texts of three sizes, structs that can not change, `WeakRef`, conditions, tasks |
| blocks | `run_in_arena` in each other and for a whole task, `make_beside`, `with`, an exception that a block further out catches, the end with a result |
| writes | into a field, a list and a shared variable, with the copy or the join; `objectid`, `fix_address!`, and an address for C |
| tasks | a start with values, `wait` and `notify` with a value, the result, a task that nobody can wake |
| loans | `lend` inside `@sync`, helpers that end with a result or an exception, an exception in the body |
| searches | of each open arena, in two halves with other tasks between them, and of the common memory. Both move values. |

The random choice leaves out what the compiler refuses, such as a helper that changes a lent value.

**Each rule can be taken out.** Then the random programs must find the fault. The list of the rules has each repair of the two reviews that is not only a rule of the compiler or of C code.

**Not in the model:** closed arenas, `Owned` and `Counted`, `never_races`, the copy of the process, and the order of the memory accesses of two processors. An operation of a task is one step, and the others run before or after it.

**The result (2026-12-26).** With all rules, 1.5 million random programs with 236 million operations break nothing (260 s on two processors). They have 4.6 million searches of arenas, 5.2 million of the common memory, 1.5 million joins and
0.7 million helpers. With one rule taken out, the programs find the fault for each of the 45 rules, the rarest after 22,000 programs. A first form of the programs was too weak: it missed one fault in 600,000 programs, so the programs got a mix of operations of their own
and more values that only a `WeakRef` names.

**The model found ten places where the design was wrong or silent,** after two reviews by a reader. The design has the rules now:

| | What the design missed | What happened |
| --- | --- | --- |
| 1 | The end of a block must empty the table of the copied texts, and not only a search. | A new text at an old address got the contents of a dead one. |
| 2 | The last exception of a task can lie in the arena of a block that ends. | The task named a free page. |
| 3 | The arenas around a lent value can have no search either. | A helper read from the lent value into an outer arena, whose search moved the value. |
| 4 | The words of a helper count in the search of the common memory, and not only the lent values. | A helper read a `WeakRef` of a lent value, and the search freed what the helper held. |
| 5 | A search of an outer arena must empty a `WeakRef` to a dead value of an inner arena. | The program read a value whose parts were free. |
| 6 | A `WeakRef` in the common memory must keep a text that was copied. | It became empty while the other copy lived. |
| 7 | A task that nothing can wake can hold a value with a fixed address. | The value went away with the arena, while C could still use it. |
| 8 | A long text of the parent can not leave its arena by the hand of a helper. | A helper changed the pages of another task. |
| 9 | A block that opens inside of `make_beside` lies below the innermost arena, and not below the memory of `make_beside`. | A value of the inner arena referred to a memory that it was not below of. |
| 10 | A helper that puts a value of its own into the common memory makes the arena of its parent join too. | The design did not say that a task can join the arena of another one. It can, because a join is one atomic write. |

These rules change sentences of the design that the owner approved on 2026-12-26, and number 10 the most: the arena of the parent joins at the end of the helper that failed, and not at the end of the loan. The owner approved all ten on 2026-12-26 (*"yes to all"*).

**Two differences from Julia stay,** both for a text that was copied: C gets its address after the copy, or `fix_address!` comes after the copy. The guide must say: give the address to C, or fix it, before the text goes to another place. The random programs leave both out.
A `WeakRef` to a struct that can not change is not in the model.

### 9.2 The measured program

[probe/own-memory-times.c](../../probe/own-memory-times.c) has the shape of the checks of the compiler. All threads read one tree of 268 MB, "the program". They divide a fixed number of questions. A question makes 1 MB of values, of which 256 KB live
at a time, and puts a result of 256 bytes into a common table under a lock. The memory has pages of 64 KB and a search that marks, frees the empty pages and moves the values out of the nearly empty ones, as in Giulia. Each write into a value that exists has the check.

| Form | What it is |
| --- | --- |
| `common` | One memory. Its search stops all threads and runs on one of them. |
| `own` | Each thread has one arena for all its questions and searches it alone. |
| `common+` | As `common`, and each thread keeps 16 MB of its own that live to the end, such as a cache. |
| `own+` | As `own`, with these 16 MB in the arena of the thread. |
| `blocks` | Each question has an arena that becomes free at its end. |
| `alone` | As `common`, but processes with one thread each that share nothing, also not the program. |
| `alone+` | As `blocks`, but processes with one thread each. |

**The decision, written before the first run with more than 2 threads.** `own+` against `common+` with 8 threads decides, as the median of 5 rounds, in the program where the search has the share of the whole editor: 43 % of the time of one thread, against 46 %
of the cycles there. This is the hardest pair for the own memories, because they must read what lives in them at each search. A median below 1.5 stops the plan for the owner. A second program, where the search has about 13 %, and the other pairs are only for the report.

Each run records the frequency of its processors and the processors that other programs used at the same time.

### 9.3 The result of the measurement

**The plan does not stop.** With 8 threads, `own+` is 4.66 times as fast as `common+` (4.42 to 4.76 in the five rounds), and the limit was 1.5. These are times of the C program, and not of Giulia.

The first program, which decides: 4,000 questions, the median of 5 rounds. The search has 45 % of the time of `common` with one thread.

| Form | 1 thread | 2 | 4 | 8 | 16 | highest memory with 8 | longest stop of all with 8 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `common` | 4.36 s | 3.14 s | 2.59 s | 2.32 s | 2.21 s | 0.52 GB | 140 ms |
| `common+` | 4.31 s | 3.06 s | 2.57 s | 2.30 s | 2.05 s | 0.77 GB | 203 ms |
| `own` | 2.36 s | 1.19 s | 0.60 s | 0.31 s | 0.17 s | 0.51 GB | none |
| `own+` | 2.53 s | 1.34 s | 0.77 s | 0.49 s | 0.40 s | 0.64 GB | none |
| `blocks` | 2.16 s | 1.05 s | 0.52 s | 0.27 s | 0.16 s | 0.26 GB | none |
| `alone` | 4.41 s | 2.26 s | 1.25 s | 0.65 s | 0.39 s | 4.07 GB | each process stops alone |
| `alone+` | 2.16 s | 1.18 s | 0.68 s | 0.38 s | 0.29 s | 2.01 GB | none |

The second program: 1,200 questions with more reads, the median of 3 rounds. The search has 14 % there, and `own+` with 8 threads is 2.24 times as fast as `common+` (0.44 s against 0.99 s).

| Step | Time |
| --- | --- |
| a write of a reference, without and with the check | 0.22 and 0.83 ns |
| the end of a block with 64 KB and with 1 GB | 20 and 171 ns |
| a join of an arena with 64 KB and with 1 GB | 20 and 170 ns |
| a block with one value, with the clear of its page | 280 ns |

**What the numbers say:**

- **The 4.66 has two parts.** With one thread, `own+` is already 1.70 times as fast, because its search does not read the program of 268 MB. From 1 to 8 threads, `own+` becomes 5.2 times faster and `common+` 1.9 times, because the search of `common+` stops all threads and needs 2.0 s with each count of threads.
- **What an arena keeps costs time.** With 8 threads, `own+` needs 0.18 s more than `own`. This is the time of its searches: 1.45 s of the processors, divided by 8. All arenas together get the garbage of one memory (M5), so 8 threads search 122 times and one thread 15 times. With 16 threads, the searches have 57 % of the processor time.
- **`blocks` is the best form** in time and in memory. It becomes 8 times faster with 8 threads.
- **The memory does not grow.** With 8 threads, `own+` has 0.64 GB and `common+` 0.77 GB. `common+` with one thread has 0.54 GB.
- **Processes that share nothing are not the limit,** as this plan said before the run. With one thread, `blocks` and `alone+` are equal. With 8, `blocks` is 1.42 times as fast. The probable reason is that the processes read eight copies of the program, so the caches hold less of it. This is not measured.

**What the numbers do not say:**

- **A search of the common memory on many threads** is not in the probe. If it divided its work between 8 threads with no loss, `common+` would need 0.56 s (calculated). Then `own+` would be only 1.1 times as fast, and `blocks` 2.1 times. No real search divides so well, it gives nothing on one processor, and it still stops all threads.
  So the 4.66 holds only against a search on one thread, as Giulia has and plans it. The same calculation for [the check of the whole editor](../../documentation/design/memory-with-threads.md#the-compiler-as-one-user-of-the-model) with 8 threads: 40 s without arenas, 33 s of it the search, become 11 s with a perfect search on 8 threads.
  Arenas that free 84 % give 12 s with a search on one thread, and both together 8 s.
- **A quick search that reads mostly new values** is not in the probe. It could give a part of the gain with one thread too.
- **The whole editor.** All questions have the same size, and no question waits for the answer of another one. The lock of the common table and its results are in the program. So these numbers give no time for the check of the editor.
- **How much garbage of a real program becomes free at the end of a block,** and how often an arena joins. Only step 2 can show it.

**The run.** 2026-12-26, 22:26 to 22:34, on 16 logical processors of a computer with 32, and two of the 16 share a core. Other programs used 1.1 processors in the mean, and 4.3 in the most disturbed round (`blocks` with 16 threads). The range of the rounds with 8 threads is small in each form that decides.

**Measure 3 has a new limit.** The old one was at most two times the time of a block with 64 KB. The end of a block does the same few steps for each size, but it needs 171 ns for 1 GB and 20 ns for 64 KB, so 8 times the time in place of at most two times. The probable reason is that the entries of the pages are no longer in the cache. This is not measured.
The new limit is at most 1 µs for 1 GB, a proposal of the assistant that the owner approved on 2026-12-26.

## 10. The choice before step 2

The owner asked on 2026-12-26 if the gain stays large beside a search on many threads. The calculation says that such a search is an alternative of equal rank for the time. So the owner sees all ways, with the numbers of the new measurement, before step 2 starts. This section is a proposal of the assistant.

### 10.1 The three ways

- **A: open arenas** (step 2). Garbage becomes free at the end of a block, and no search looks at it. So searches come less often.
- **B: a search of the common memory on many threads.** The run process has helper threads that never run code of the program. They only divide the work of a search. So B needs no threads in the language, and a program with one thread also gains when processors are free.
- **C: a quick search.** It looks only at the values that are newer than the last search, so each search is shorter. [An older plan](the-program-gets-its-memory-back.md) left it out until a measure shows the need.

| | A: open arenas | B: a search on many threads | C: a quick search |
| --- | --- | --- | --- |
| gain with one thread | 1.7 to 2.0 times as fast in the C program (measured) | only when processors are free. None on one processor, or beside other processes that use all of them | not measured. It is large when most live values are old |
| gain with 8 threads | 4.7 to 8.5 times as fast in the C program (measured) | 4.1 times there (calculated, with no loss) | not measured |
| the longest stop of all. A search in the check of the whole editor takes about 0.3 s today (the mean, calculated) | as today for a search of the common memory, but it comes less often | 203 ms become 25 ms in the C program (calculated, with no loss) | short, but a full search comes at times, and its stop is as today |
| memory | less, when a search also starts earlier ([its probe](a-part-of-a-program-runs-without-a-search.md#99-the-probe-of-the-open-arenas)) | as today | as today, or a little more: an old value that dies stays until the full search |
| who gains | a program that uses the new words | each program | each program with many values that live long |
| each write of a reference | a check while a block is open | nothing | a check in each program |
| work to build | the largest: the compiler, the library and the run process. The design is approved | only the run process ([10.2](#102-what-b-and-c-must-change)). There is no design | the run process, and the check of a write in the compiler and in the C code. There is no design |
| what it breaks in the approved model | nothing | nothing. [Section 7](#7-not-in-this-plan) leaves it out of this plan | measure 1: the machine code of a program without the new words becomes larger |

The ways add up. A makes the searches fewer, and B and C make each one shorter. A and C need a check at the same places, so the second one of them costs less to build.

**The check of the whole editor,** calculated from a run of 73 s with one process, of which the search has 46 %. The search of the arenas is not in the numbers, and B divides its work with no loss, so A and B are too good. For C there is no number yet: the row is an example.

| | the program on 1 thread | the program on 8 threads |
| --- | --- | --- |
| today | 73 s | 40 s |
| A, when 84 % of the garbage becomes free in arenas | 45 s | 12 s |
| B, with 8 threads for the search | 44 s | 11 s |
| B, when 8 threads make the search only 4 times faster | 48 s | 15 s |
| C, an example: three quarters of each search are for old values | 48 s | 15 s |
| A and B | 41 s | 8 s |

### 10.2 What B and C must change

The search in [Machine.c](../../runtime/Machine.c) is one chain of steps on one thread. This comes from a reading of the code, and not from a probe:

| Step of the search | What B changes |
| --- | --- |
| It follows the references from one list of work (`follow_values`). | Each helper has a list of its own and takes work from the others. The mark of a value becomes an atomic write. A long array or a chain of values does not divide well. |
| It counts the live bytes of each page and notes the pages that can not move. | Atomic writes, or one table for each helper and a sum at the end. |
| It moves the values out of the nearly empty pages (`empty_pages`). | Each helper takes whole pages and has a room of its own for the moved values. |
| It corrects the references to moved values (`correct_pointers`) and empties the `WeakRef` values. | Both walk over pages, so the helpers divide the pages. |

- **A copy of the process has no helpers,** because Linux copies only one thread. The copy starts new ones before its first long search.
- **The addresses of the moved values depend on the order of the helpers.** A result must not depend on an address. A test must run each program with 1 and with 8 helpers and compare.
- **The exact measures** count instructions, so they run with one helper.

C needs a list of the old values that got a reference to a new value, because the quick search does not read the old ones. So each write of a reference needs the check. A quick search moves no old value, or it must also correct the references in all old values. After some quick searches a full one comes.

How much work B and C are, a design of each must say.

### 10.3 The new measurement

**When:** after the folder of the JSON editor is on `main`, and after a word of the owner. Both came on 2026-12-27. **What:** the check of the whole editor with one process, as in [the probe of the processors](the-processors-share-the-answers-of-a-check.md#38-what-the-probe-measures). All hooks are on a branch and never come to `main` as code. The program is larger now, so [some points of this section changed before the first run](#what-changed-before-the-first-run).

| | The number | How | Counters in the run process |
| --- | --- | --- | --- |
| 1 | the bytes that become free at the end of a question, for each kind of question | [the patch of the open arenas](../../probe/open-arenas.patch), brought to the `main` of that day | it has them |
| 2 | how many arenas join, and which writes cause it | the same patch. It already knows each write that puts a value of a block into an older one | new: for each block, if it has such a write outside of the 12 places that will use `make_beside`, and if the value is one that the model copies |
| 3 | the time of each step of a search: the marks, the free pages, the moves, the corrections | the program of today, with the clock before and after each step | new: 6 reads of the clock for each search, and a sum for each step in the report of the searches |
| 4 | the share of the marks for old values: their count, their bytes and their time | a page knows if it is newer than the last search, and a new value never lies in an old page. So the count is exact. For the time, the search marks two times: first the old values, then the rest | new: two sums for the pages, and the clock between the two parts. From the patch: how many old values get a reference to a new one |
| 5 | how much faster the marks are with 2, 4 and 8 threads | at its largest search, the process marks the same values again, 5 times with each count of threads. Marks change no value, so this is the real memory with the real caches, and no file with values is needed | new: a second form of `follow_values` with an atomic mark and lists that helpers share. It is a trial, and not the build of B |

**Two kinds of runs:**

- **The counts** (numbers 1, 2 and the count of 4) can run beside other work. First the check for a key press, then the whole editor, each one with and without the blocks. The two answers must be equal, and else the numbers do not count.
- **The times** (numbers 3, 4 and 5) need a quiet computer with 8 free processors. Three runs of the whole editor give the times of the steps, and one more run gives number 5.

**The program and its commands** come from the probe of the processors: the local branch `processors-probe`, folder `probe/processors`, with a README. The measurement takes the converted text of the editor of its own day.

1. A server starts with a new store, takes the library and the support files, and stops. Each run copies this store.
2. A server starts on the copy and gets the program with one `set`, which does both checks. The probe of the processors measured 72 to 81 s for them, and 2.0 GB.
3. Each job has 8 cores and a limit of 10 GB. **The limit changes the result:** a request delays its searches only while more than 8 GB are free. So all runs that are compared get the same limit and no setting for the delay.

| Run | How long | Memory |
| --- | --- | --- |
| counts, a key press, with and without the blocks | about 10 s without (measured before: 6 to 8 s for the checks), and not known with them | limit 10 GB |
| counts, the whole editor, with and without the blocks | about 80 s without, and not known with them, so the job ends after 20 minutes | limit 10 GB |
| times, the whole editor, three runs | about 4 minutes together | 2 GB |
| the marks with 1, 2, 4 and 8 threads, one run | about 2 minutes | 2 GB |

So the quiet time is about 8 minutes, with the starts of the servers. These times are calculated from the earlier runs. In those, one process made 110 to 114 searches, and 0.9 GB lived at the end. So one search takes about 0.3 s in the mean (calculated from 33 s), and 20 marks of the largest one take about 6 s.

**Compare the counts and the instructions first.** The time of a run varies by 10 to 20 % with the load, and the instructions by less than 2 %.

**The limits, written before the run.** They are proposals of the assistant:

| Way | It holds when |
| --- | --- |
| A | at least 50 % of all new bytes become free at the end of a question. A block that joins counts as nothing free. |
| B | the marks are at least 4 times faster with 8 threads, and the steps that the helpers can divide have at least 80 % of the time of the searches. |
| C | at least 75 % of the time of the marks is for old values, and the old values with a reference to a new one have at most 5 % of the old bytes. |

**What the numbers decide:**

1. When no way holds, the plan stops, and the order goes back to the owner.
2. When one way holds, it is the proposal.
3. When more hold, the assistant calculates the time of the check for each one, with one thread and with 8. The shortest time with one thread is the proposal when it is at least 10 % shorter than that of A. Else A is the proposal, because it alone needs less memory, and the threads need it later.

The owner decides in each case.

#### What changed before the first run

Written on 2026-12-27, before the first count of the whole program. The three limits stay as they are.

| What | Before | Now | Why |
| --- | --- | --- | --- |
| the program | the converted text of the whole editor of 2026-12-26: 36,022 definitions, and 2,259 errors stop many of its methods | the text that the converter of ProjecturEd gives on this day. It is a program that starts and draws a picture | A method with an error asks no more questions, so the old text hides a part of the work. The largest process needed 3.7 GB for a program of 13,763 definitions that starts, and 2.0 GB for the old text (measured by other sessions). |
| the smaller program | the key press, 5,527 definitions | the first window of ProjecturEd, 13,763 definitions. It starts and draws a picture | The text of the key press is old and has methods with errors, as the old text of the whole editor. Each number of the result names its program. |
| the server | `main` | `main` with the branch `server-memory` | A process of the server on `main` stops at 4 GB, and the program comes near to it. With the branch, the limit is 8 GB. |
| the delay of the searches | no setting, so the limit of the job decides | `GIULIA_SEARCH_RESERVE` is 0 in the main runs: each search that is due waits, up to 1 GB of new bytes. One more run has no delay | A computer with more than 8 GB free does the same. The result then does not depend on the job. A late search is also the harder case for each way, because fewer searches leave less to gain. |
| the marks by age | in the three runs for the times | in a run of its own | The walk in two parts has another order, so it can change the time of the marks. |
| the trial of the marks | our form with 1, 2, 4 and 8 threads | the walk of today is a row of its own, and our form also runs with a fetch of the next values before their use | A gain must be against the walk of today, and not against our form on one thread. A fetch before the use helps on one thread too, without a new design. |
| a sixth number | not there | the largest memory of the process, and what lives at each search | The program comes near to its limit of memory. A search starts after as many new bytes as live, so the largest memory can be two times what lives. The numbers show which way changes it. |
| the old values that a quick search reads again | their bytes | also the bytes in parts of 512 bytes | One write into an array with 100,000 elements must not count as a read of the whole array, because a build of C would keep a list of parts. The limit of C uses the whole values, as before. |
| the rows of the comparison | A, B, C, and A with B | also B with C, and [a compiler that makes less garbage](the-compiler-makes-less-garbage.md) | The owner asked on 2026-12-27 why B and C can not come together. They can: the ways are an order and not a choice of one. The garbage of the compiler takes the same time, and the owner gave it to the same agent on 2026-12-27. |

A block **joins** when it puts a value that can change into an older value, at a place that does not use `make_beside`. A text, or a value with at most 64 bytes that can not change, is copied, as the model says. The free bytes of a block that joins count as nothing in the limit of A. The report also says how many of them the block around it frees.

**The row of the compiler with less garbage is calculated,** and no run measures it. Its five changes take away 28 % of the new bytes, so the row has 28 % fewer searches. The 28 % come from a `set` of 9,197 functions on 2026-12-24, which
is another program and an older compiler. The row leaves out the work that makes the garbage, so the true gain can be larger. The row does not add up with A: a block frees the same bytes at its end.

### 10.4 The results

The measurement was complete on 2026-12-27. **All three ways hold their limits.** The [comparison](#the-comparison-of-the-ways) has the times, and [the proposal](#the-proposal) says which change comes first. The owner decides.

#### The counts

Measured on 2026-12-27 on `main` 431f12112 with the library of 408321fd8, beside other work, one run for each row. Each number is for the first check of a program into a new store, with one process.

| | The first window | The whole editor |
| --- | --- | --- |
| definitions | 13,763 | about 22,050 |
| new bytes | 67.7 GB | 129.8 GB |
| what lives at the end | 0.63 GB | 0.93 GB |
| searches | 65 | 124 |
| time of the check | 44.9 s | 97.0 s |
| time of the searches | 13.3 s, 30 % | 37.8 s, 39 % |
| largest memory of the process | 1.8 GB | 2.2 GB |
| **A: new bytes that are free at the end of a question** (limit: at least 50 %) | **79.8 %** | **81.1 %** |
| blocks that join an older one | 0 of 287,707 | 0 of 423,806 |
| **C: the share of the marks for old values, in time** (limit: at least 75 %) | **93.0 %** | **96.8 %** |
| **C: old values with a reference to a new one, in bytes** (limit: at most 5 %) | **1.8 %** | **1.6 %** |
| the same, as parts of 512 bytes | 0.3 % | 0.2 % |
| B: the steps that helpers can divide, in time (limit: at least 80 %) | 89.5 % | 91.6 % |
| the time of the check when each search comes early | not repeated | 135.2 s, with 295 searches and 2.0 GB |

- **The states and the rows of the stores are equal** with and without the blocks: 296,025 states for the first window, and 448,786 for the whole editor.
- **A block joins none** because 12 places use `make_beside`: the 11 of the earlier probe, and `find_answer!`. Without the last one, 61.1 % in place of 84.0 % became free in a run of the compiler as a program.
- **The number of A is a little too low.** A search that is due in open blocks gives them up in the probe, and they free nothing. This happened to 58 blocks of the whole editor with 2.1 GB. The whole editor ran with earlier searches in this
  run, because the tables of the probe need much memory between two searches.
- **The program is the text that the converter gave at 11:57 on this day.** A newer one has more definitions.

#### The times

Measured on 2026-12-27 on a quiet computer with 8 processors, each on a core of its own. The load of the computer was 1.9 to 3.3. The base is that of the counts. The program is the first check of the whole editor into a new store, with one process.

| | |
| --- | --- |
| three runs | 88.1 s, 88.3 s, 89.1 s |
| all searches together | 33.3 s, 38 % |
| the marks | 22.1 s, 66 % of the searches |
| the corrections of references | 8.1 s, 24 % |
| the search for shared pages | 2.4 s, 7 % |
| the other steps | 0.8 s |
| the longest search | 0.40 s |
| the largest memory of the process | 2.24 GB |

**The trial of the marks,** at a search with 0.85 GB that lives. Each number is the middle of 5 rounds, and each round marked the same values as the search:

| Threads | The walk of today | The walk that helpers can share | The same, and it fetches the next values before their use |
| --- | --- | --- | --- |
| 1 | 261 ms | 249 ms, 1.05 times as fast | 152 ms, **1.72 times** |
| 2 | | 129 ms, 2.02 times | 85 ms, 3.09 times |
| 4 | | 70 ms, 3.74 times | 46 ms, 5.72 times |
| 8 | | 39 ms, **6.70 times** | 26 ms, **9.96 times** |

So B holds too: its limits were 4 times with 8 threads, and 80 % of the search time in steps that helpers can divide. It is 92 %.

**The fetch ahead is a new way with a small change.** It helps on one thread, it needs no new design, and each program gets it. The table calls it F.

#### The comparison of the ways

The program is the same. Only the first row is measured, and only for one thread. [calculate-ways.py](../../probe/calculate-ways.py) calculates all others from the measured numbers above. The memory is that of the pages before a search.

| | The compiler on 1 thread | The compiler on 8 threads | Largest memory | The work to build it |
| --- | --- | --- | --- | --- |
| today | 88 s | 42 s | 2.0 GB | |
| F, the marks fetch ahead | 79 s | 33 s | 2.0 GB | the smallest: one loop of the run process |
| [the compiler makes less garbage](the-compiler-makes-less-garbage.md), 28 % less | 79 s | 33 s | 2.0 GB | small: five places in the compiler and the server |
| B, a search on 8 threads | 62 s | 16 s | 2.0 GB | medium: only the run process. There is no design |
| A, open arenas | 63 s | 17 s | 2.0 GB | the largest: the compiler, the library and the run process. The design is approved |
| C, a quick search | 60 s | 14 s | 2.0 GB | medium to large: the run process, and a check at each write of a reference in the compiler and in the C code. There is no design |
| F and B | 61 s | 15 s | 2.0 GB | |
| F and A | 61 s | 15 s | 2.0 GB | |
| F and C | 60 s | 13 s | 2.0 GB | |
| F, A and B | 58 s | 12 s | 2.0 GB | |
| F, B and C | 58 s | 12 s | 2.0 GB | |
| A, but with as many searches as today | 90 s | 44 s | 1.1 GB | as A |

- **How F is calculated.** Only the marks become faster, as in the trial.
- **How A is calculated.** A search comes after as many bytes that are not free as today, so there are 81.1 % fewer. The end of a block reads the values that stay, 3.5 GB together, as fast as the marks read new values.
- **How B is calculated.** The marks become faster as in the trial. The other steps that helpers can divide become as much faster as the marks without a fetch ahead, and the trial did not measure this.
- **How C is calculated.** A quick search does not mark the old values, but it reads those with a reference to a new one, and it corrects only the references in these and in the new values. A full search comes when two times as much lives as
  after the last full one: 3 times in this program. The check at each write costs 0.1 % of the other work.
- **How the 8 threads are calculated.** The work outside of the searches is 6.2 times as fast as with one thread, as in the probe of the processors. The searches stop all threads. The compiler has one thread today, so this column needs the check
  on all processors first.
- **Less garbage and A** free partly the same bytes, so their gains do not add up.

**F and B with fewer free processors,** calculated for the compiler on one thread:

| Free processors | The check | The longest search |
| --- | --- | --- |
| 1 | 79 s | 0.29 s |
| 2 | 69 s | 0.16 s |
| 4 | 64 s | 0.10 s |
| 8 | 61 s | 0.07 s |

A and C do not make the longest search shorter. With A it comes less often, and C still needs a full search at times.

#### The proposal

It is a proposal of the assistant: **first F, then B, and then A as step 2 of this plan.** C comes only if a later measure shows a need.

- **The rule from before the run gives A,** and the proposal leaves it. The rule says that another way must be at least 10 % shorter than A on one thread. C is 5 % shorter, and B is 1 % shorter. The rule did not know F, and it did not look at the
  work to build.
- **F and B give the same time as A** in this program with less work, and each program gets them without a change. They break nothing in the approved model, and no write of a reference needs a check.
- **A is still necessary,** but for other reasons than the time of this check: it can lower the largest memory, and a task with a memory of its own does not stop the others.
- **The weak side of B:** without free processors it gains nothing. Then F gives 79 s, and C would give 60 s.
- **Less garbage** is as fast as F, and it can come at any time.

The order that the owner gave on 2026-12-26 has A directly after this measurement, so the proposal needed a word of the owner. **The owner agreed in the evening of 2026-12-27.** The assistant had named the ways 1 to 4: F, B, A and C. The answer:
*"Ok, do 1 and 2, but I guess 3 and 4 also makes sense, maybe not in all programs but there are certainly benefits. Are we going to do 3 and 4 too?"* So the order is:

1. [x] **F, the fetch ahead,** done on 2026-12-27 ([decision 282](../../documentation/design/architecture-decisions.md#282-a-search-fetches-the-next-values-before-it-follows-them)). The first check of the whole editor needs 13 to 17 % less time in three comparisons beside other work,
   and all searches 40 % less. Its form is not that of the trial: a value waits after its mark and not before it, 32 values wait and not 16, and the processor fetches 128 bytes of each one. The trial gave 1.72 times for the marks at the largest search, and this form 2.6 times. A run on a quiet computer is still open:
   88 s before, and about 75 s after are calculated.
2. [ ] **B, the search on many threads.** [Section 11](#11-the-search-on-many-threads) is its design. The owner approved it on 2026-12-28.
3. [ ] **A, the open arenas.** It is step 2 of this plan.
4. [ ] **C, the search of only the new values.** The owner sees a benefit in it. The assistant proposes to decide after a new measurement, because F, B and A each take a part of its gain.

#### How to run it again

The hooks are in [memory-measurement.patch](../../probe/memory-measurement.patch), for `main` 431f12112. They never come to `main` as code. A worktree with the whole patch counts, and one with only the part of `runtime/` gives the times.
Start a server with the settings below, `load` the program into a new store, and end the server.

| Setting of the server | What it does |
| --- | --- |
| `GIULIA_SEARCH_RESERVE=0` | each search that is due waits, up to 1 GB of new bytes. With 100000000, none waits |
| `GIULIA_SEARCH_STEPS=<file>` | writes the steps of each search, for [search-steps-report.py](../../probe/search-steps-report.py) |
| `GIULIA_SEARCH_BY_AGE=1` | marks the old values first, and gives them a time of their own |
| `GIULIA_MARK_TRIAL=<bytes>` | at the first search with so many live bytes, marks again with 1, 2, 4 and 8 threads |
| `GIULIA_ARENA_REPORT=<file>`, `GIULIA_ARENA_PROCESSES=1`, `GIULIA_ARENA_SEARCH=100` | runs with the open arenas, for [open-arenas-report.py](../../probe/open-arenas-report.py) |
| `GIULIA_ARENA_BESIDE=<slots>` | the functions that use `make_beside`, by their numbers in `build/slots` |
| `GIULIA_ARENA_CHECK=1` | fills the free values with a pattern, so a use of a free value shows |
| `GIULIA_WRITE_COUNTS=<file>` | counts the writes of each process |

[calculate-ways.py](../../probe/calculate-ways.py) makes the comparison from these files. [early-release.jl](../../probe/early-release.jl) compiles the programs for the price of the check: `text-sort`, `text-dictionary`, `reference-loop` and `compiler`, each one
also with `plain:` and `checked:` before its name.

The changed scripts fit to this patch. The older [open-arenas.patch](../../probe/open-arenas.patch) needs `early-release.jl` and `open-arenas-report.py` of commit 98ded2415.

#### The price of the check that C needs

Measured on 2026-12-27. Each program ran three times without and three times with a check at each place that writes a reference, and the table has the instructions of the middle run. The check is a stand-in: it compares two addresses, and it never finds an old value. A real check also notes the old value, so its price is a little higher in a program that writes into many old values.

| The program | Writes of a reference | Instructions without the check | More instructions with it | For each write |
| --- | --- | --- | --- | --- |
| the compiler as a program | 2.7 million | 15.88 billion | 0.05 % | 3.1 |
| a sort of 5,000 texts, 200 times | 17.6 million | 11.00 billion | 0.53 % | 3.3 |
| a dictionary with 5,000 texts, 200 times: each text gets a value five times | 5.0 million | 2.45 billion | 0.98 % | 4.8 |
| the worst case: a loop that only moves references in an array | 100.0 million | 1.50 billion | 13.3 % | 2.0 |

**The window of the editor** writes few references. 43 tests of the whole editor open it, and each process counted its own writes: 128,000 to 152,000 writes of a reference in 15 to 18 billion instructions. With 4.8 instructions for each check, the price is less than
0.01 % (calculated). These tests reached the time limit of a test, so the numbers are for the start of the window and not for a complete gesture with keys.

So the first three stay below the limit of 2 %, and a loop that only moves references goes over it. The table counts instructions and not seconds. Only a write that can put a reference into a value needs a check: in the compiler, these are 2.7 of 421 million writes.

## 11. The search on many threads

> **The four steps are built and measured on the branch `search-on-many-threads`.** The owner ordered it on 2026-12-27 and agreed to build it on 2026-12-28 ([the answer](#1111-the-answer-of-the-owner)). [Section 11.13](#1113-the-checks) has the checks and what is open, and [section 11.14](#1114-what-the-build-found) the facts that the build found.

A search stops the program. Today one thread does all its work. With this change, helper threads share the two long steps, and the program waits a shorter time. The program itself keeps its one thread and sees no difference.

### 11.1 Which steps the helpers share

The times are those of the first check of the whole editor ([section 10.4](#the-times)): 124 searches with 33.3 s together.

| Step | Time today | With helpers |
| --- | --- | --- |
| It reads the words of the stack | 0.2 s | one thread |
| It asks the system which pages a copy shares | 2.4 s | one thread. [Section 11.7](#117-a-smaller-change-beside-it) makes it shorter |
| It marks the values that live | 22.1 s | **shared** |
| It frees pages and moves values | 0.5 s | one thread |
| It corrects the references to the moved values | 8.1 s | **shared** |

**The moves stay on one thread, and this makes the design simple.** The new address of a value depends only on the order of the moves. [Section 10.2](#102-what-b-and-c-must-change) also divided the moves, and then the addresses depended on the
order of the helpers. The moves need 1.3 % of the search. For this price, a search gives exactly the same memory with 1 helper and with 8. A test can compare the bytes.

### 11.2 The life of a helper

A helper lives only during one shared step. The search starts the helpers, works as one of them, and waits until all of them ended. This removes four problems:

- **A copy of the process** has only the thread that made it. No helper exists when the program runs, so a copy misses none.
- **A signal** comes to any thread that does not block it. Each helper blocks all signals, so the time limit and the samples come to the thread of the program, as today. A new thread takes the blocked signals of the thread that starts it. So the search blocks all of them before it starts the helpers and
  sets them back after it, and no signal can reach a helper between its start and its first instruction. This uses `sigprocmask`, which on Linux changes only the thread that calls it, as `pthread_sigmask` does. An executable already has it, so its start looks for one function less.
- **A program that waits** has no other thread, so nothing changes in its memory and in the lists of the system.
- **An error in the helpers** can not come between two searches.

The price is the start of the threads at each long search. Step 1 measures it. When it is more than 1 % of the search, the helpers live from the marks to the corrections.

### 11.3 The marks

- **Each helper has a list of its own** for the values that it must still follow. It works at the end of this list. When the list is long, the helper puts its oldest 128 entries into a shared place, and a helper without work takes them.
- **The mark of a value** is one atomic operation. Two helpers can reach the same value, and exactly one of them sees that the mark is new. So each value is followed one time.
- **A long array** is divided: a helper follows 1,024 elements and puts the rest back into its list.
- **The live bytes of a page** go into a table of each helper, and the search adds the tables at the end. The signs of a page, such as "does not move", only change from false to true, so a plain atomic write is enough.
- **The end:** a helper without work looks at the shared places of the others. When all helpers look at the same time, no work is left. A helper takes its own shared entries back before it looks, so no entry stays behind.
- **A chain of values** has only one value to follow at each time, so helpers do not help there. The time is then that of one thread.

The trial of the measurement used this form, with an older form of the fetch ahead: 8 threads marked 5.98 million values 9.96 times as fast as one thread without a fetch. Each helper fetches its next 32 values, as [decision 282](../../documentation/design/architecture-decisions.md#282-a-search-fetches-the-next-values-before-it-follows-them) says.

### 11.4 The corrections

The helpers take groups of 16 pages from one counter. A reference lies in exactly one value, and a value belongs to exactly one page, so no two helpers write the same place. A large array has many pages, and each page corrects the elements that start in it.
The new address of a moved value lies in its old place. The moves are complete before the helpers start, so nobody writes there any more.

### 11.5 When a search uses helpers, and how many

- **Only a long search.** One thread marks the first 4 MB alone. Only when more values live, the helpers start and share the rest. So a short search never starts a thread, and no search must guess its length from the last one. The first search of a run, which can give up, gives up below this limit in most cases.
- **A stopped thread of the program can be a helper.** A shared step is one function that a thread enters with its number and the count of all threads. Today the search starts the threads for it. When programs have threads, those that stopped for the search enter it, so 8 workers never need 16 threads. Threads that run code are not part of this design. They are step 5 of [the plan of the tasks](a-program-has-tasks-files-and-processes.md).
- **At most 8 threads** when no person sets another number, and at most the processors that the process can use.
- **As many threads as processors worked for the last shared step.** A thread of a step always has work or looks for some, so it waits only for a processor. So the processor time of all threads, divided by the time of the step and rounded, is the number of the processors that the process got.
  The next step has so many threads, and one more when no thread waited. A search on one thread measures nothing, so after 8 of them, one search tries a helper. The first long search starts with the most threads.
  **Rejected, because step 3 measured it:** the count of the threads that run from `/proc/loadavg`. It is for the whole computer, and other processes can have the same processors as this one. **Rejected, because the whole editor measured it:** a number that grows only after 8 searches without a
  disturbance. On 8 processors that other programs used at some moments, it stayed far below 8, and all searches needed 12.7 s in place of 6.4 s.
- **A person can set the largest number** ([section 11.12](#1112-how-a-person-sets-the-number)). With 1, the search is that of today.
- **A helper that finds no thread** (the system refuses it) is no error. The search goes on with fewer.

### 11.6 What else changes

| Part | Today | Change |
| --- | --- | --- |
| the time limit of a run | counts the processor time of the process (`ITIMER_PROF`) | counts the time of the thread of the program. Else 8 helpers use the limit 8 times as fast. When a program has threads, step 5 of the plan of the tasks decides whose time counts |
| a stop at the time limit | leaves the search at once, also in the middle (fault 251) | done: the signal only sets a mark, and the run ends at its next check, so never in a search (section 11.15). Else helpers would write into the memory while the program goes on |
| the clock of the print | the processor time of the process | that of the thread |
| the samples of a profile | the clock of the thread | no change. The time of a search is then shorter in a profile |
| the exact measures, and the limit of a test file | count the instructions of all threads | run with `GIULIA_SEARCH_THREADS=1` |
| memory | one list, at most half of the region, without memory behind it | a list for each helper, also without memory behind it, and it goes back after the search |

### 11.7 A smaller change beside it

At each search, the process reads for all its pages if a copy still shares them. This needs 2.4 s of the 33.3 s, and with helpers it is the longest step on one thread. A page can become shared only when the process makes a copy.
So a page that was alone at one search stays alone until the next copy. The search then reads only the pages that were shared at the last one. This also helps a program with one thread. It needs a call at each place that makes a copy, and one of these places is code of the server that asks the system directly.

**Built on the branch `search-reads-only-shared-pages`.** The C library calls a function of the machine before each copy that it makes (`pthread_atfork`), so only the direct call of the server needs a line of its own (`note_copy`). A missed copy costs memory and never changes a value, because the kernel makes a second copy of a
page at a write. `MemorySearchTest` compares the pages that the search reads with a read of all pages: before a copy, beside it, in it and after it.

**Measured** with one check of the whole editor for each number of threads, on 4 processors of a computer with other work: this step needs 0.10 s and 0.12 s in place of 2.7 to 2.9 s. All searches need 16.8 s with one thread and 5.9 s with up to 4, and the 448,786 states of the store are the same. In the editor itself, which makes no copy, the
middle of the keys that wait for a search is 133 ms in place of 141 ms, with 192 keys for each side in turns, on 4 processors with other work.

### 11.8 The proof

1. **Equal memory.** Each search of a test runs in a copy of the process with 1 helper and in another one with 8. The pages, the marks and the new addresses must be equal, byte for byte. The random programs of the comparisons run with this check.
2. **The check for data races** of the C compiler (`-fsanitize=thread`) runs over the two shared steps with random values.
3. **The check of the memory** (`GIULIA_CHECK_MEMORY`) after each search, with 8 helpers, for the test files of the search.
4. **The whole editor:** all 448,786 states of the store are equal with 1 and with 8 helpers.

### 11.9 The steps

1. [x] **The marks with helpers,** the variable `GIULIA_SEARCH_THREADS`, the limit and the time limit of a run. *Done when* proofs 1 to 3 hold, and the marks of the whole editor are at least 5 times as fast with 8 free processors as with one thread. *Result:* 5.2 and 4.8 times, on 8 processors that other programs used at some moments.
2. [x] **The corrections with helpers.** *Done when* proofs 1 to 4 hold, and the longest search of the check is at most 0.12 s, against 0.40 s before the fetch ahead. *Result:* 0.08 to 0.10 s.
3. [x] **A computer without free processors.** Four checks run at the same time on 4 processors. *Done when* none of them is more than 2 % slower than with one thread. Else the rule of section 11.5 changes. *Result:* the rule changed. With the new one, the average of the four is not slower ([section 11.13](#1113-the-checks)).
4. [x] **The option `--search-threads`** of `giulia run`, `giulia start` and `giulia build`, with its text in the command reference. *Done when* a test shows for each of the three that the number arrives, and that a wrong one is an error.

For the first check of the whole editor, on a quiet computer with 8 free processors. The moves stay on one thread, so the last row is 0.5 s longer than in [section 10.4](#the-comparison-of-the-ways):

| | All searches | The longest search | The check |
| --- | --- | --- | --- |
| before the fetch ahead, measured | 33 s | 0.40 s | 88 s |
| with the fetch ahead, calculated from its gain beside other work | 20 s | 0.24 s | 75 s |
| and with 8 threads, calculated | 7 s | 0.08 s | 62 s |

### 11.10 With the check on many processors

[The check on all processors](the-processors-share-the-answers-of-a-check.md) uses the processors for the check itself. The two fit together in this way:

- **With threads,** all threads of the program stop for a search, so their processors are free, and the helpers use them. The search is then the part that limits the gain, so the helpers matter most there: with 8 threads the check needs about 29 s with only the fetch ahead, and about 15 s with the helpers. Both are calculated from 75 s for one thread, of which 20 s are searches.
- **With processes,** each process has its own memory and its own search. When all processors work, no processor is free, and each search uses one thread. The rule of section 11.5 must see this, and step 3 tests it.

### 11.11 The answer of the owner

**Each program uses helpers by default.** The question was: *"Can I build way 2, the search on many threads, as the design says, with many threads for every program by default?"* The owner answered on 2026-12-28: *"Yes to all"*, and *"Yes, number of GC threads could be an option"*.
A program with one thread then uses up to 8 processors for some milliseconds at each long search, with the limits of section 11.5. **Rejected:** only the compiler uses helpers, and a program asks for them. Julia 1.14 uses one thread for the search of a program with one thread, and 8 for a program with 8 threads.

### 11.12 How a person sets the number

The names and the places are a proposal of the assistant. The number is the largest count of threads of one search, with the thread of the program: 1 means no helper. It never changes a result, only the time, so it is not a part of a stored result.

| For | The way |
| --- | --- |
| each process of Giulia, and each executable | the variable `GIULIA_SEARCH_THREADS` of the environment |
| the server, with its requests, its tests and its instances | the variable at the start of the server. The processes that it starts get the same environment |
| one run of a program, one instance | `giulia run <branch> --search-threads <number>` and `giulia start <branch> <name> --search-threads <number>` |
| an executable | `giulia build <branch> <function> <file> --search-threads <number>` writes the number into the file. The variable is stronger, so a user of the executable can change it. The executable has no option of its own, because its function gets each argument of the command line |

Without any of them, the rules of section 11.5 choose. A value that is no number from 1 to 64 is an error at the start, and not a silent 1.

### 11.13 The checks

1. **The near test files** are green: 19 files, among them `SearchThreadsTest`, `MemorySearchTest`, `BuildTest`, `LanguageTest`, `InstanceTest`, `TaskTest`, `ProgramRunTest` and `ExecutableSlotsTest`. The comparison `memory` ran 16 rounds with 2,692 calls without a difference, with three threads as one of its settings.
2. **The whole editor,** first check into a new store with one process, in turns, on 8 processors of a computer with a load of 7 to 11, at a clock of about 5 GHz. "8 fixed" is the first form, which always used 8 threads:

   | | 1 thread | 8 fixed | 1 thread | the rule of section 11.5 |
   | --- | --- | --- | --- | --- |
   | the marks | 8.22 s and 8.27 s | 1.68 s and 1.72 s | 8.70 s and 8.36 s | 1.68 s and 1.73 s |
   | the corrections | 7.88 s and 7.86 s | 1.17 s and 1.21 s | 8.15 s and 8.02 s | 1.20 s and 1.24 s |
   | the shared pages, on one thread | 2.76 s and 2.78 s | 2.68 s and 2.67 s | 2.89 s and 2.80 s | 2.90 s and 2.73 s |
   | all 124 searches | 19.70 s and 19.76 s | 6.40 s and 6.47 s | 20.59 s and 20.03 s | 6.67 s and 6.58 s |
   | the longest search | 0.234 s | 0.077 s and 0.080 s | 0.251 s and 0.236 s | 0.095 s and 0.077 s |
   | the check | 77.1 s and 77.7 s | 65.2 s and 64.8 s | 83.1 s and 78.4 s | 64.3 s and 67.1 s |

   The 448,786 states of the store were equal in all runs. With helpers, the shared pages are the longest step (about 42 %), so the change of section 11.7 comes next. It waits until this work is on `main`.
3. **The four checks at the same time** of step 3, on 4 processors, the average of the four in two turns:

   | | 1 thread | with helpers |
   | --- | --- | --- |
   | the rule of `/proc/loadavg` | 81.5 s and 80.7 s | 91.4 s and 86.5 s |
   | the rule of section 11.5 | 102.4 s and 96.3 s | 99.7 s and 97.8 s |

   In the second row, other programs used the same processors, and the single runs differ from 78 to 116 s. So it shows that the loss of 7 to 12 % is gone, but not the limit of 2 % for each single check. One check beside three programs that always work, on 4 processors, needed 84.5 s and 83.9 s, against
   84.8 s and 86.2 s with one thread, and its searches 21.3 s and 21.0 s against 20.9 s and 21.0 s.
4. **The exact measures** with one thread: the requests need the same instructions, from 0.1 % less to 0.2 % more than before this work. Two rows go over their step with it, each 0.6 % above its record: the report of `advance` and `set --whole`. Worse by 2 % or more, so for the word of the owner: the
   smallest executable has 344,155 bytes (3.7 % more, three pages of 4 kB), with `--small` 303,195 (4.2 %), `giulia` 891,928 (2.5 %), and the small run process in it 341,248 (4.3 %). A file with `--small` can not leave the helpers out alone: both kinds of file copy the same run process out of `giulia`,
   so `giulia` would carry a second one with about 330 kB.
5. **The keys in the whole editor,** in a JSON file with 1,004 lines: letters, back and arrows, from the key to the changed picture, in a virtual screen. The executable is one from 2026-12-27, and only its run process changes. A key makes about 40 MB of values, so about each seventh key waits for a search:

   | The middle of the keys that wait | 8 processors, 48 keys each | 4 processors with other work, 141 to 144 keys each |
   | --- | --- | --- |
   | before the fetch ahead | 256 ms | 290 ms |
   | with the fetch ahead | 187 ms | 205 ms |
   | with helpers | 88 ms | 161 ms |
   | with helpers, and the variable set to 1 | 190 ms | 214 ms |

   A key without a search needs 32 to 34 ms on 8 processors and 46 to 48 ms on 4 with each run process. On 4 processors, each long search used 3 or 4 threads.
6. **Open:** the merge with `main`, a new seed, because the option changes the server, the records, and the word of the owner about the land.

### 11.14 What the build found

- **The start of the helpers** costs about as much as the marks of 4 MB on one thread. So one thread marks 4 MB first (`ALONE_SIZE`). This replaces the limit of live bytes at the last search.
- **The mark of a value needs its own fetch.** The word of a mark is often in the cache of another processor. So a thread with helpers keeps 32 values that wait for their mark, and the processor fetches the word of each one for a write meanwhile.
- **A long array is divided into halves,** and not into pieces of 1,024 elements that one thread gives away one after the other. Each half goes to another thread, so all threads get work after a few steps.
- **A later page of a large array has the number of its first page** in the field `used`. So a thread that corrects one of these pages finds the array without a walk back.
- **The check for data races found one fault:** a thread read the count of its shared place without an order to the reads of the thread that emptied it. An acquire read repairs it.
- **The time limit is a timer of the thread of the program** (`timer_create` with `SIGEV_THREAD_ID`). A copy of the process has no timer, so each process makes its own.
- **A search on one thread has no atomic operation.** The functions of the marks have two forms in the machine code.
- **The instructions of all threads count** for the limit of a test file. With 8 threads in each search and a search after each 100 values, `TaskTest` needed 216 % of its limit. So a run process with a search setting of the tests uses helpers only when `GIULIA_SEARCH_THREADS` is set, and then
  from the first value on. `SearchThreadsTest.jl` and one setting of the comparison `memory` set it.
- **Proof 1 has another form.** The process does not make two copies of itself. `SearchThreads.c` makes the same random values with 1, 2, 3 and 8 threads and prints a sum over the place of each value after each search. The sums are equal. With `GIULIA_CHECK_MEMORY`, each search with
  helpers also marks again on one thread and compares the marks and the pages.
- **The marks alone, on a computer with other work** (the median of 9 turns, 8 threads against 1): a random graph 3.9 to 4.6 times as fast, a tree 4.1 times, one array in a random order 1.1 times, and one long chain needs about two times the time. The last two are the worst cases. The whole editor decides.
- **Each function of the C library costs the start of an executable about 900 instructions,** because the start looks for all of them. The first form needed 12 more functions, so the smallest executable started with 208,448 instructions in place of 197,300. The search now asks the system
  directly for the processors, and it uses functions that the executable already has. Three more functions remain, and the start needs 202,315 instructions.
- **The processors of a step can be measured.** On 8 processors, the threads of a step got 7.9 processors in most steps, 6.9 or 5.9 when other programs used some, and beside busy programs two threads got 1.0 to 1.5.

### 11.15 The time limit ends a run at a check

Fault 262 is the reason: a request that came to its time limit in the middle of `malloc` broke an instance without a backup. The owner chose on 2026-12-28 that the signal of the limit only sets a mark, and that the run ends at its next check. The reasons are in
[decision 291](../../documentation/design/architecture-decisions.md#291-the-time-limit-of-a-run-ends-it-at-a-check).

- [x] The signal sets `is_time_over` and asks for a check. `arrive_at_check` ends the run. A sleep ends it too.
- [x] The three places that held the signal do not hold it any more, and `hold_time_limit` is gone.
- [x] A C function without an end: the signal ends its run after one more second of processor time.
- [x] A test in `InstanceTest.jl` that failed before the change.
- [x] The near test files: 24 of them passed. The new test ended the instance before the change.
- [x] The measures: the exact ones do not change. One row, "from the edit to its results, 10000 functions, all others reach `wrap`", was 10 % larger in one run. The same jump came on both sides in three more runs, so it is its variation.
- [x] The word of the owner about the land: *"yes"*, on 2026-12-28, for one land with the search on many threads and the search that reads only the shared pages.

What the build found: `CompilerMachine.c` contains `Machine.c` without `Call.c`, and a library cannot load with a variable that nothing defines. So the mark stands in `Machine.c`. An endless loop with an almost empty body loses the mark often, because the check is most of its work.

**Fault 282,** the table of selections whose room is written before its place, comes from the same signal. This change covers it, except for a run that the signal ends after one more second in a C function. The table now also stays in order when a run ends at any instruction, so this case is repaired too ([NearRowTest.jl](../../test/NearRowTest.jl)).

### 11.16 The joined land

The owner approved on 2026-12-28 that the search on many threads, the search that reads only the shared pages and the mark of the time limit land together with
[the store without an order of the work](../../documentation/design/architecture-decisions.md#290-the-store-does-not-depend-on-the-order-of-the-work): *"I approve joined land"*.

- [x] **The merge** with the macros, the kept results of the tests, the lists and the log, and one seed that stays equal in two rounds.
- [x] **No tables for a walk of the stack.** The threads need more of the C library, so each executable had 3 to 5 % more bytes. The tables of the C compiler for a debugger had about 10 % of the bytes, and no part of Giulia reads them. The owner chose on 2026-12-29 to leave them out: *"yes, leave the tables out in this
  joined land"*. [The debugging guide](../../documentation/guide/debugging-guide.md) has the option that gives them back.
- [x] **The rows of a build.** With the merge, a build without an edit needed 1.8 to 2.4 % more instructions, because it gave a place to all its answers. Now it looks for its new records and sorts only these.
- [x] **The exact measures,** one run against the records of `main`: no loss over 2 %.

  | | `main` | this land |
  | --- | --- | --- |
  | the smallest executable | 352,347 bytes | 331,867 bytes |
  | the same with `--small` | 311,387 bytes | 286,811 bytes |
  | `giulia` | 918,944 bytes | 851,528 bytes |
  | a build after an edit of one function | 1,275.5 M instructions | 1,284.3 M instructions |
  | a build without an edit | 1,178.3 M instructions | 1,186.3 M instructions |

  The row of an edit of an older program beside 20 edits gave 155.9 M instructions in this run, against the record of 163.0 M. Six more runs gave 161.6 to 162.0 M, so the low value is rare and the record of `main` stays.

- [x] **The near test files:** 14 files are green. The first run of `NewServerTest` in a new folder goes over the limit of a file also on `main` (105 %), because Julia compiles the code of the test then. The second run needs 76 % of the limit, and 70 % on `main`: the test of the option for the threads is new.
- [x] **The comparison `proof` with and without helpers.** Some rounds needed 132 to 152 s with helpers and 110 to 120 s with one thread, so the helpers looked slow. But `giulia` uses 2 % of the processor time of a round, and the slow rounds had other cores. With the cores exchanged, the mean of two rounds is
  116.6 s with helpers and 116.1 s with one thread.
- [x] **The land.** It is on `main` since 2026-12-29 (944808ff0), together with the store without an order.

**Fault 282,** the table of selections whose room is written before its place, comes from the same signal. This change covers it, except for a run that the signal ends after one more second in a C function. The branch `selection-rows` repairs this case too.

## 12. Step 2 in detail: the open arena on one thread

> **Status (2026-12-28):** approved by the owner on 2026-12-28 with *"Yes, let's go"*: the design, the differences D1 to D5, part 7, and the build of all seven parts. Each land needs a word of the owner of its own. The choices in it are proposals of the assistant.
> Parts 1 to 4 are built on the branch `open-arenas`. [Section 12.15](#1215-what-the-build-changed-in-this-design) has each place where the code differs from the text of sections 12.1 to 12.8. It is [decision 294](../../documentation/design/architecture-decisions.md#294-a-block-can-have-a-memory-of-its-own).

[The design](../../documentation/design/memory-with-threads.md) has the rules, and [the model](#91-the-model-of-the-rules) attacked them with random programs. This section says where each rule goes in the code, in which order the parts come, and what shows that each part is right.

### 12.1 What a program can write after this step

| The words | What they do | In stock Julia |
| --- | --- | --- |
| `run_in_arena() do … end` | runs the block with a memory of its own, and gives its result | calls the block |
| `run_in_arena(search_after = bytes) do … end` | the same, with an own limit for the search of this arena | calls the block |
| `make_beside(owner) do … end` | runs the block, whose new values lie in the memory of `owner` | calls the block |
| `place_beside(owner, value)` | the same as `make_beside` for one value | gives the value |
| `search_arena()` | a search of the innermost arena | nothing |
| `set_search_limit!(bytes)` | the limit of the common memory | nothing |

`run_in_arena` and `make_beside` are functions of the language that call their first value, as `with` and `disable_sigint` do (`calls_first_value` in [ScopedValue.gl](../../compiler/ScopedValue.gl)). So the type of the call is the type of the block, and a block that gives an exact type needs no box.

### 12.2 The memories in the run process

Today, [Machine.c](../../runtime/Machine.c) has one list of pages, one room for new values and one limit. After this step, each memory has a record. Record 0 is the common memory, and each open arena has another one.

| The record has | Why |
| --- | --- |
| the number of the memory around it, and its depth | a reference can go only to a memory with a smaller depth, or to the same one |
| the first and the last page of its chain | the end of a block hangs the whole chain into the chain of the ended pages |
| its room: the page, `next` and `end` | the machine has the room of the memory that takes the new values now. The others keep theirs in the record. |
| the bytes since its last search, the bytes that live, and its limit | [the limits](#125-the-search-of-one-memory-and-the-limits) |
| the memory that it joined, or none, and the bytes that it still must take there | [the join](#124-a-write-that-breaks-the-rule) |

- **Each page names its record.** The numbers lie in an array of their own with two bytes for each page, because the check of a write reads them. When 65,535 records are in use, a block opens no arena and runs as a plain call.
- **The machine code that takes memory does not change.** It reads `next` and `end` of the machine, as today. The start and the end of a block exchange them.
- **The end of a block does not visit its pages.** It hangs the chain into the chain of the ended pages. The next `take_pages` for one page takes the first page of this chain, which is probably still in the cache. Before a search, before a value with more than one page and before each other walk over all pages, one function marks the ended pages as free.
- **`@allocated` and the facts about new values count as before,** because `count_memory` adds the used part of a room when the machine leaves it.

### 12.3 The check of a write

```
value = check_reference(table, owner, value)      # the value itself, or its copy
owner.field = value
```

The check is a helper in the machine code, as `@count_down` is:

1. The machine has the address of the numbers of the pages, or 0 while no block is open. With 0, the write goes on. This is one read and one branch.
2. The number of the page of the value. A value outside of the pages or in the common memory can go everywhere, so the write goes on. Most writes end here.
3. The number of the page of the owner. When both numbers are equal, the write goes on.
4. Else the run process decides (`keep_reference`): the write is right, or it copies the value, or the arena joins.

**Where the check goes.** The compiler already has one function for each kind of write, because a traced run must know each of them (`note_write!`):

| The write | The function |
| --- | --- |
| an element | `write_place!` |
| a field | `write_field_store!`, `write_setfield!` |
| `push!` | `write_push!`, before the array grows |
| a shared variable | `write_given_value!`, and the first value of its cell |
| a field that only the run finds | `write_open_field_store!`, in the run process |

The check comes before the code computes the address of the place, because a copy takes memory and can start a search. When the value is a struct that lies in its owner, each reference in it has the check. In the C code, `write_open_value` and the functions of [Task.c](../../runtime/Task.c) that give a value to a task or to a condition write into older values. They use `keep_reference` too.

**Which code gets the check: all functions of a program that uses `run_in_arena` anywhere, and no function of another program.** The design says "all code that can run while a block is open". This form is wider and simpler:

- The list of the functions that a block can reach changes with most edits, and each change would give new machine code to many functions. Whether a program uses the word changes almost never.
- The definitions that use the word are a new input of the compiler, as the scoped values are (`ASK_SCOPED_VALUES`). A second question says only yes or no. So a second use of the word changes no code.
- A write outside of a block then costs step 1 of the check. [The probe](a-part-of-a-program-runs-without-a-search.md#99-the-probe-of-the-open-arenas) measured 0.05 % of the instructions of the compiler for a check at all writes. Its check was simpler: it compared the address of the owner with the start of the block.
- **A request of an instance** whose branch does not use the word runs its block as a plain call, because the functions of the program have no check. The result is the same.

**The first values of a new value** need no check, because it is the youngest one. Inside `make_beside` this is not true: a new value there lies in an older memory. So a word of the machine says whether a `make_beside` is open, and the code that makes a value with references reads it. The C functions that make a value with references, such as `copy` of an array, end with one function that does the same.

### 12.4 A write that breaks the rule

`keep_reference(owner, value)` compares the depths of the two memories. When that of the value is larger:

1. **A value that can not change is copied** into the memory of the owner, when all its references lead there or further out, or to such values, and C does not have its address: a text, a number in a place of an open type, structs of together at most 64 bytes, and the function of a new task. The copy keeps the number of `objectid`.
2. **A text of more than 16 KB** has pages of its own. They change their record, and nothing is copied.
3. **In each other case, the arenas join** the memory of the owner: that of the value, and each one between the two.

The table of the copied texts belongs to the task. A search and each end of a block empty it.

**A join** writes the number of the new memory into the record and hangs the chain into that of the new memory. It does not visit the pages. The next search that walks over them writes their new number, and then the record is free. This is the form that step 3 needs, where a helper joins the arena of another thread.

**After a join,** the block takes its memory from the memory that its arena joined, until it took as many bytes as the join gave away, and at least 1 MB. Then the run asks for a check (`ask_for_check`), and `arrive_at_check` opens a new arena for the same block. This place is safe, because no value is half made there.

**The report.** With `GIULIA_SEARCH_REPORT`, the line of the process also has the number of the blocks and of the joins, and the bytes that joined. So a test of a program can fail when the number grows. The report does not name the place of the write ([section 12.15](#1215-what-the-build-changed-in-this-design)).

### 12.5 The search of one memory, and the limits

**A search covers a memory and all memories inside it.** The common memory has all others inside, so its search is the one of today, and it also frees the garbage of the open arenas (M4). There is one search in the code and not two.

| Step of the search | What changes for an arena |
| --- | --- |
| the roots | only the task that runs: its stack, its registers, its open `with`, its touched values, its last exception, and the fixed values. No other task and no older value can hold an address in the arena. |
| the marks | a reference to a page outside of the search is not followed |
| a `WeakRef` | one to a value outside of the search stays |
| the free pages, the moves, the corrections | walk over the list of the pages of the search. A value moves only inside its own memory, so each memory has a page for the values that move. |
| the threads | as today, from 4 MB on |

The test "does this page belong to the search" stands in the inner loop of the marks. A search of the common memory does not need it. The build measures it, and when it costs the common search more than 1 %, the loop gets two forms.

**When a search starts,** at a take of a page:

- **The common memory** counts only its own bytes. Its limit is that of today, or the number of `set_search_limit!`.
- **An arena** is searched when all open arenas together took as many bytes since their last searches as one memory can take today, and this arena took at least 1 MB and as much as lives in it. The search starts from the arena of the task that took the most, and it covers those inside.
- **An arena with `search_after`** uses its own number, and it does not count for the others.
- **When the pages are short,** the common memory is searched, as today.

### 12.6 The end of a block

The run process has a list of the open blocks of each task: each `run_in_arena` and each `make_beside`, with the memory before it and its place in the stack. It is the same form as the list of the changes of `with`.

1. The touched values of the arena leave the list of the task. At the safety level 2, one of them can still wait for the check of its condition, above all when an exception leaves the block. Then the arena joins, and the check runs later as today.
2. The result is copied into the memory around the block. The code gives the type and the address of the result, so a struct with two references needs no box. A result without a reference needs no copy. The copy uses the list of work of the search, so a deep tree needs no deep stack.
3. The table of the copied texts becomes empty.
4. The chain of the pages goes to the ended pages, and the machine gets the room of the memory around.

- **The copy starts no search.** While it works, a value that was copied has its new address in the 8 bytes before it. When the pages are short, a search comes before the copy.
- **A large result joins and is not copied.** When the copy needs more than one half of the bytes of the arena, and more than 64 KB, the arena joins. Else a block that gives a list of 500 MB would need this memory two times.
- **A fixed value, or a value whose address C has,** can not be copied. When the result reaches one, or when one of the arena is still fixed, the arena joins.
- **An exception** ends each block that it leaves, from the inside to the outside, at the place where it also takes back each `with` (`jump_to_handler`). It is copied as a result is.
- **The end of the time and Ctrl-C.** A run ends only at a check ([section 11.15](#1115-the-time-limit-ends-a-run-at-a-check)), so no copy and no join is half done. In an instance, the start of the next run frees the arenas that stayed open.

**LLVM keeps the order of the reads.** The end of a block is a call of a function that LLVM does not know, and the machine code never says of such a call that it reads or writes no memory. So no read of the arena moves behind it.

### 12.7 The tasks of one thread

- **A switch** also exchanges the room, the innermost memory and the list of the open blocks. When both tasks use the common memory, this is one comparison.
- **A `Task`, a condition, a lock and a timer** always lie in the common memory.
- **The start of a task** in a block copies its function. When a variable of the function is a value of the arena that can change, the arena joins.
- **`notify`, `schedule`, `put!` and the result of a task** give a value to another task, so they use `keep_reference` with the common memory.
- **A task can wait inside its arena.** The search of the common memory reads the arena of a task that lives. The arena of a task that nobody can wake becomes free with the task, and it joins first when one of its values is fixed.

### 12.8 The library and the other parts

- **A dictionary and a set** make a new list of places when they grow (`index.places` in `set.gl`), and a stream makes a new list of bytes. These lists must lie beside their owner. The library writes `place_beside(owner, value)` there. In a program without arenas, it writes only the code of its two values.
- **An array that grows** takes its new block in the memory of the array. Only the C code changes.
- **A traced run and the C test of a region** have no pages, so a block is a plain call there.
- **An update of a running program,** the search for old values and the copy of the process walk over all pages. They see the arenas without a change, after the ended pages are marked as free.
- **Stock Julia** gets the five functions of section 12.1 in the module of a program (`add_language_functions!`), and the sources of the compiler get them in `src/`.

### 12.9 What is different from the approved design

| | The design | This section | Why |
| --- | --- | --- | --- |
| D1 | The check stands in all code that can run while a block is open. | It stands in all code of a program that uses the word. | An edit changes less machine code. |
| D2 | A search of an arena reads only this arena, and a value of an inner block counts. | It covers the inner arenas too, and frees their garbage. | One search for all memories, and no special rule for the inner ones. |
| D3 | The result of a block is copied out. | A large one joins. | Less memory at the end of a block. |
| D4 | The library uses `make_beside`. | It uses `place_beside`, the form for one value. | Measure 1: a program without the word keeps its machine code. |
| D5 | The check of the touched values runs before the end of the block. | When one still waits for it, the arena joins. | The run process can not run the code of a condition while an exception leaves the block. |
| D6 | The first values of a new value inside `make_beside` have a check. | The end of the block looks at each new value one time. This difference is a proposal of the build. | The code that makes a value stays the same, in the compiler and in C. |

No result of a program changes by them. The model gets D2 and D3 before part 2 starts. D1 and D4 are rules of the compiler, and D5 is a join, which the model has already.

### 12.10 The parts

The number of the parts is fixed. Each one ends with its tests green, its documents and its commits.

- [x] **Part 1: the records.** The common memory gets a record, the pages get their numbers and chains, and the walks use them. No arena exists yet. *Done when* all results are as before, and no exact measure is more than 0.5 % worse.
- [x] **Part 2: the search of one memory.** First the random programs of [the model](../../probe/own-memory-rules.jl) run with D2 and D3. Then the search, with the limits of section 12.5, in the C code only. *Done when* a test program in C, as [SearchThreads.c](../../test/SearchThreads.c), opens arenas over random values and finds each value again after each search, with 1 and 3 threads.
- [x] **Part 3: the check, the join, the copies and the end of a block,** also in C. *Done when* the random programs of the model run on the C code too, with the same result as the machine of Julia.
- [x] **Part 4: the language.** The six words, the input of the compiler, the check at each write, `make_beside`, the library, and the functions for stock Julia. The words for the sources of the compiler in `src/` come with part 7, which uses them first. *Done when* each row of the table in section 12.3 has a test with a write that is right, one that copies and one that joins.
- [x] **Part 5: the tasks and the instances.** ([ArenaInstanceTest.jl](../../test/ArenaInstanceTest.jl), and the tests of the tasks with an arena for each method.) *Done when* section 12.7 has a test for each point, and an instance keeps its variables after a request that ended in a block.
- [ ] **Part 6: the proof and the measures 1 to 3.** 10,000 random programs with arenas and tasks give the result of stock Julia. Then comes the land, with a new seed. **The proof is done** ([section 12.15](#1215-what-the-build-changed-in-this-design)). The land waits for the word of the owner.
- [x] **Part 7: the first use.** The five kinds of questions that have 96 % of the bytes that become free run in arenas, and the places that write into the tables of the program use `make_beside`. The probe found 7 of them. It needs the seed of part 6, because the compiler compiles itself. *Done when* the table of section 12.12 has its numbers. **Built,** and measured with the server that the tests build from the source. The owner chooses the limit.

**Part 7 is new in this step.** Section 4 names only parts 2 and 3 of the older plan, and the first use was its part 4. Without part 7, no program gains anything after step 2.

### 12.11 The proof

- **Two new settings of the tests:** `GIULIA_JOIN_EACH=n` joins at each n-th write into an older value, also when it could copy. `GIULIA_ARENAS=0` runs each block as a plain call. The random programs run with both, with a search after each 100 values, and with a search at each check.
- **`GIULIA_CHECK_MEMORY` also checks the rule for references:** each reference leads to the same memory or to one around it, and no reference leads to an ended page.
- **Planted faults,** each of which a test must find: a kind of write without the check, a C write without it, a join after the write, a result and an exception that are not copied, a table of the texts that keeps its entries, a root that the search of an arena forgets, and a first value in `make_beside` without the check.

### 12.12 What it costs and what it can give

**The limits of the measures** are in [section 6](#6-the-measures): the same machine code without the word, 30 ns for an empty block, 2 ns for a check, and 1 µs for the end of a block with 1 GB.

**The size and the work.** Parts 2 to 4 add code to each executable, because the run process has it also when the program has no arena. Each number compares the branch `open-arenas` with the branch `time-limit-sets-a-mark`, which it contains. Both are exact measures of 2026-12-28:

| | Before | With the arenas | |
| --- | --- | --- | --- |
| the smallest executable | 344,155 bytes | 331,867 bytes | -3.6 % |
| the smallest executable with `--small` | 303,195 bytes | 286,811 bytes | -5.4 % |
| `giulia` | 892,120 bytes | 846,808 bytes | -5.1 % |
| the start of an executable | 203,155 instructions | 204,741 instructions | +0.8 % |
| a build of the compiler after an edit of one function | 1,318 M instructions | 1,362 M instructions | +3.4 % |
| the compiler as a file compiles a fixed source (2bb1785), which needs no search now | 3,480 M instructions | 3,515 M instructions | +1.0 % |
| the compiler as a file compiles its own source, which also grew | 15,839 M instructions | 14,490 M instructions | -8.5 % |
| its largest memory | 509,640 kB, the record | 389,388 kB | -23.6 % |
| from a failed test to its report, 10000 functions, `advance` reaches all | 1,496 M instructions | 1,523 M instructions | +1.8 % |

The other rows of small requests are within about 1 % of their records. The build after an edit needs more, because the compiler has a check at each write of a reference, so its machine code is 3.3 % larger than its record.

The arenas add 24.6 kB to the smallest executable: about 13 kB of machine code, 3 kB of tables for a walk of the stack, and the rest fills pages. With these tables, it had 368,731 bytes (+7.1 %), and `giulia` 936,880 (+5.0 %).

**No executable has these tables now** ([12.14](#1214-the-answers-of-the-owner)). They need about 37 kB, and no code of Giulia reads them. So the smallest executable has exactly the size of its record on `main`, also with the search on many threads and the arenas.

**What the first use can give** for the first check of the whole editor. Two numbers are measured: 81.1 % of the new bytes become free at the end of a question, and all searches need 6.6 s with 8 processors and 20 s with one thread. The rest is calculated from them:

| The limit of the common memory | Time | Largest memory |
| --- | --- | --- |
| as today | at most 5 s less of 64 to 67 s with 8 processors, and at most 16 s less of 78 to 83 s with one thread | about as today, 2.0 GB |
| so small that there are as many searches as today | about as today | about 1.1 GB |

A limit between the two gives a part of both. **Part 7 measures the whole editor with 100, 50, 38 and 25 % of the limit of today, and then the owner chooses.** An edit of one function gains nothing, because it starts no search today.

**What the first use gives.** The first check of the whole editor on 4 processors of a computer with other work, on 2026-12-28. Each row is one run of the same server, and the first row has the setting `GIULIA_ARENAS=0`. All rows give the
same 448,787 states. The check ran 240,822 blocks, and no arena joined.

| The limit of the common memory | Time | Processor time | Searches of all memories | Searches of arenas | Largest memory of a process |
| --- | --- | --- | --- | --- | --- |
| as today, without arenas | 71.7 s | 86.8 s | 124 in 6.6 s | none | 2.20 GB |
| as today | 66.6 s | 70.8 s | 24 in 1.8 s | 374 in 0.1 s | 2.19 GB |
| 50 % | 72.7 s | 80.3 s | 48 in 3.3 s | 1,315 in 0.3 s | 1.68 GB |
| 38 % | 72.0 s | 81.2 s | 64 in 4.3 s | 1,900 in 0.4 s | 1.57 GB |
| 25 % | 75.6 s | 89.7 s | 98 in 5.7 s | 4,255 in 0.7 s | 1.43 GB |

These runs came before the first 1,000 answers of a request ran without an arena. The times have the noise of the other work. The counts of the searches and the memory do not depend on it as much. The percent holds for each limit of the common memory: the 256 MB, the bytes that live, and the 1 GB of a process that delays its
searches.

**The form that is built** has 50 % for the 1 GB of the delay and for the bytes that live. The first limits, 64 to 256 MB, stay as they are, because a request that waits does not use them. One run of this form on the same day needed 72.2 s, 79.3 s of processor time and 49 searches of all memories, and its
largest process had 1.69 GB. The run with 100 % beside it needed 65.4 s, 69.7 s, 24 searches and 2.18 GB. Both have the same states as the runs above. So 0.5 GB less costs about 10 % of the time.

The 24 searches that stay with 100 % come from the read of the program before its first question, from the write of the answers at the end, and from what the machinery of the questions makes in the common memory.

### 12.13 The risks of this step

- **Part 1 changes the code of each search.** A fault there breaks each program. So it comes alone, and before any arena exists.
- **A C function that makes a value with references inside `make_beside`** and forgets the last check. The check of the rule in `GIULIA_CHECK_MEMORY` finds it, when a random program calls this function there. So the random programs need each such function in a `make_beside`.
- **A program that always joins** pays for the blocks and gains nothing. The report shows it.
- **Other branches change the same files,** above all `runtime/Machine.c`, `compiler/LlvmText.gl` and `library/set.gl`. The coordinator decides the order of the lands. Part 6 and part 7 each need a land and a seed.

### 12.14 The answers of the owner

The assistant asked on 2026-12-28 if the design is approved with the differences D1 to D5, and if part 7 belongs to this step. The owner answered both with *"Yes, let's go"*.

**The size of an executable and the limit of the common memory.** The assistant asked on 2026-12-28 for two choices, and the owner answered *"I agree"* to both:

- Each executable has no tables for a walk of the stack, so it is about as large as before the arenas. A debugger or a profiler can lose the callers of a C function ([decision 171](../../documentation/design/architecture-decisions.md#171-a-small-build-leaves-out-the-names-for-a-debugger)).
- The common memory of a request has 50 % of its limit.

**Still open:** each land.

**No arenas for the compiler inside a Julia process.** The test files call the compiler from Julia, and there each program of the compiler has one region without pages. So `run_in_arena` is a plain call, and `SelfCompileTest`, `QuestionTest`, `KeptAnswerTest` and
`KeptBoundTest` keep the garbage of all questions until the program ends. On 2026-12-28, the owner had to give `SelfCompileTest` a higher memory limit and asked if arenas would help. The assistant proposed pages for this region. **The owner:** *"we can ignore this then
for now, when we bootstrap it's going to change anyway"*.

### 12.15 What the build changed in this design

No result of a program changes by these points. Each one is a proposal of the build.

- **The first values of a new value have no check** (D6). Inside `make_beside`, a new value can refer to a value of an inner arena, so its references are *loose*. The end of the block looks at each new value one time, and copies or joins as a write does. Until then, a search of an arena around the block waits. A search of all memories, and a switch of the task, first join the arenas that a loose reference can lead to.
- **`place_beside(owner, value)`** is a word for each program, and not two inner functions of the library.
- **Only a call of `run_in_arena` counts,** not the word in a comment or in a text. The sources of the compiler have the word in both.
- **The report has only counts.** An executable has no table of its calls and no names of the functions of the language, so it can not name the place of a write.
- **The records of the blocks lie in a pool of the run process.** Each one keeps the place of its frame, and this place decides if an exception leaves the block.
- **The check of a write and the copies start no search.** When no page is free, the arena joins.
- **The result of a block is copied into the memory that takes the new values around it.** Around the block, this can be the memory of a `make_beside`.
- **An open arena under 1 MB has no search of its own.** Many small arenas, one inside the other, can hold up to 1 MB each.
- **The number of the open arenas has a limit:** one for each 8 pages of the memory limit. Each one can hold a page of 64 KB for one small value, and a recursion with 60,000 arenas passed the limit of 1 GB. A block beyond the number runs as a plain call.
- **The time of a block does not grow with the blocks around it.** Each block knows the innermost arena and the innermost `make_beside` from it outwards. Before, 16,000 nested arenas needed 646 ms, and now 28 ms.

**The test files as a proof:** on 2026-12-28, 94 test files with 836 programs ran with 59,700 arenas around their methods. No result of a program was wrong. With the variable `GIULIA_TEST_ARENAS`, each test that compiles a program gives nearly each of its methods an arena of its own ([ArenaUse.jl](../../test/ArenaUse.jl)): `f(x)` calls `run_in_arena(() -> f_in_arena1(x))`. The results must stay the same. This found the time and the memory of a deep recursion, and the last of the rules below.

**What part 7 changed:**

- The compiler uses `place_beside` at each place where it stores a new value in its tables: a new question, the lists of the reads and of the open questions, the first record, the places of a table of texts, and the lists of a table of numbers.
  A text needs none, because the write copies it.
- **One missing `place_beside` is a large loss without a wrong answer.** The empty list of the reads of an input lay in the arena. So 23,000 of 161,000 arenas joined, and 10 GB waited for a search. A new row of the measures counts the arenas
  that join while the compiler as a file compiles a fixed source, and its limit is 0.
- After a join, a long computation gets a new arena, and its older values then refer to newer ones. So one first join often gives later ones: 5,800 here.
- The source of the compiler had no closure before. The build from Julia now gives the closures of the compiler a place in the table of the functions (`number_slots` in [CompilerCode.jl](../../src/CompilerCode.jl)).
- **The first 1,000 answers of a request run without an arena.** While a block is open, each write of a reference runs the whole check, about 25 instructions. A small request never needs a search, so it paid 2 to 4 % and gained nothing. With the
  limits 0, 500 and 1,000, the compiler as a file compiles its own source with one search and 14,518 to 14,532 M instructions. With 2,000 and 4,000 it needs two searches and 15,109 to 15,488 M.
- **`make_beside` and `place_beside` are one test while no block is open.** Before, each one called the run process two times. That cost 4 % in a request that reads 10,000 stored answers.
- **A search has its small functions in its loops again.** The arenas call the same functions, so the C compiler put them outside, and a search needed 21 % more instructions. One number, the size of the memory that a search covers as a whole, now
  decides about most references.
- **A function that each search calls has no mark `RARE`.** Two such functions had it. The C compiler takes each path to such a call as rare, so it gave the whole search small and slow code: the walk over the values needed 36 % more
  instructions. Without the two marks, a build of the compiler without an edit needs 1,195 M instructions in place of 1,227 M (`main`: 1,186 M), and after an edit 1,293 M in place of 1,325 M (`main`: 1,284 M). The compiler as a file compiles its own
  source with 16.6 G in place of 17.0 G. The check of a write is only 3 M of these numbers.

**The functions of `atexit` and the open arenas.** On `main`, these functions run after the end of the run, in the first task, and the other tasks go on when one of them waits. So the end of a run can not close all blocks. It closes the blocks of the
first task and of the task that ended the run, because their functions never go on. A case of [EndTest.jl](../../test/EndTest.jl) ends a run in the arena of a task, while two other tasks wait in their arenas.
Without this change, an open block of a frame that is gone takes the values of the action. When the action catches an exception, the run process ends this block and frees them, and the program crashes in this case. After the merge of 944808ff0,
ten near test files pass, and the C test finds all 37 planted faults.

**The proof of part 6,** on 2026-12-28:

- 10,000 random programs with arenas and tasks gave the results of stock Julia in 30,000 calls at bee7b52cc, and 2,800 more programs in 8,400 calls after the last changes.
- The C test ran 100 times with 400 random programs each, and it finds all 37 planted faults of the C code. One of them was too rare for the random programs, so it has a fixed case now.
- The near test files pass: 10 files for part 7 and the arenas, and 5 files for the search.

**The proof after the last changes,** on 2026-12-29 at c549fbc8d (the check of a write in one place of the run process, and the marks of the search):

- 480 random programs with arenas and tasks gave the results of stock Julia in 1,440 calls.
- A planted fault in the new check, which then takes each two arenas as the same one, was found in 24 of 24 rounds.
- The C test finds all 37 planted faults of the C code. Without a fault it finds nothing.
- The near test files pass: ArenaTest, ArenaReportTest, ArenaInstanceTest, OpenArenasTest, MemorySearchTest, SearchThreadsTest and DocumentationTest, 882 checks.

**The proof after the merge with the common land,** on 2026-12-29 at 2dfea8506:

- 480 random programs with arenas and tasks gave the results of stock Julia in 1,440 calls.
- The C test finds all 37 planted faults of the C code. Without a fault it finds nothing.
- 16 near test files pass. `ProfileTest` has a new case: a profile of the memory counts the bytes of the arenas and of the copies of their results. `MemorySearchTest` has one for `get_spare_memory`.
- `ParseCodeTest` found a fault of the merge: the reader calls [Arena.gl](../../compiler/Arena.gl), and the list of the files of the branch `giulia-parser` did not name it. The list has the file now.

**The memory of the largest program,** on 2026-12-29 at 741849cac: ProjecturEd with 31,372 definitions goes into an empty store with `load`, on 4 processors. One run for each row, while other programs used the computer, so the times are only rough.
All four runs stored the same 803,991 states.

| Setting | All programs of the job, at most | Time | Processor time |
| --- | --- | --- | --- |
| no arenas, the full limit (as on `main`) | 3,343 MB | 105 s | 127 s |
| arenas, the full limit | 3,314 MB | 95 s | 103 s |
| arenas, 50 % of the limit (the choice of the owner) | 2,725 MB (−18 %) | 104 s | 121 s |
| arenas, 25 % of the limit | 2,378 MB (−29 %) | 113 s | 138 s |

The converter of ProjecturEd needs more, 13.8 GB for its complete job with 33,248 definitions: 4.0 GB of Julia, about 8 GB of the server, and 1.6 GB of file pages. The largest part comes from the copies of a request that make machine code beside each
other (`start_block_maker` in [Code.gl](../../server/Code.gl)). A `load` does not have this step, so the table says nothing about it.

**The memory of a complete check of this program,** on 2026-12-29 at 22a83b99f: the request of the converter, `set --whole --all`, into a new store. It checks each definition and makes the machine code of the program. One run for each row, while other
programs used the computer. The answers of all five runs have the same bytes.

| Setting | Processes that make machine code | All programs of the job, at most | Time |
| --- | --- | --- | --- |
| no arenas (as on `main`) | 4 | 9,570 MB | 466 s |
| arenas, 50 % of the limit | 4 | 8,102 MB (−15 %) | 479 s |
| no arenas | 2 | 9,496 MB | 633 s |
| arenas, 50 % of the limit | 2 | 6,859 MB (−28 %) | 704 s |
| arenas, 50 % of the limit, with the two changes below | 4 | 3,978 MB (−58 %) | 448 s |

In the first row, the process that waits for the machine code has 4,043 MB. Each of the four copies that make it adds 704 to 834 MB, and only 50 to 100 MB of this are the memory of LLVM. The rest is garbage of the server: the process that waits does no search, and a copy
starts with the late limit of the large program. So fewer copies alone do not help. The owner approved the land of the two changes on 2026-12-29:

- A process searches one time and gives its free pages back to the system before it makes copies of itself and waits for them. It does this only when its garbage and its free pages have 256 MB or more. The number is a proposal: a small request never comes to it, so it does no search more.
  The first form counted all written pages, and the table has its numbers. But a copy gets the pages of its holder, and the holder of the whole ProjecturEd has 1,284 MB. So each repeated test would search one time more, which takes 0.4 to 0.7 s there.
  The condition of now counts what the process took since its last search, and the written pages without a value (`get_spare_memory` in [Machine.c](../../runtime/Machine.c)). The living values do not count. The complete check with this condition needs the same memory, 3,961 MB (the next table).
  **A small request costs nothing measurable more.** The exact rows of the group `cycles` on 2026-12-29, with and without the two changes:

  | An edit up to the results of its tests | Without | With | More |
  | --- | --- | --- | --- |
  | the example | 54,426,379 instructions | 54,446,068 | 0.04 % |
  | 10,000 functions, the test reaches all | 276,365,582 | 276,473,520 | 0.04 % |
  | 10,000 functions, all others reach the edited one | 56,911,256 | 56,961,950 | 0.09 % |
  | 10,000 functions, no other reaches the edited one | 66,928,107 | 67,178,037 | 0.37 % |

  The new row for the largest process of the server is equal with and without the changes in these programs, 429 to 476 MB. They are too small for the condition. So the row guards the memory of the server, but it does not show the gain of the two changes. Only the complete check of the whole ProjecturEd shows it.
- A copy that makes machine code compiles each block in an arena of its own, so the garbage of a block goes away with the block. Then each copy adds 47 to 141 MB, and the process that waits has 2,203 MB.

About 200 s of the 466 s go to the list of the callers for the answer (`list_callers!`). That is fault 319, which has its own repair.

- [x] **The same measurement with the condition of now, and with `GIULIA_LATE_CODE`,** on 2026-12-29 on a trial branch with `late-code`, one run for each row, while other programs used the computer:

  | Setting | All programs of the job, at most | Time | Functions that the server compiled |
  | --- | --- | --- | --- |
  | all machine code before the tests | 3,961 MB | 510 s | 155,613 |
  | the tests wait for the machine code (`GIULIA_LATE_CODE=0`) | 3,360 MB | 396 s | 46,901 |

  The two answers are equal but for the count of the compiled functions. The first row needed 62 s more than the run with the first condition. 59 s of them are before the copies start, where the two changes do nothing. So they come from the other work of the computer or from the newer `main`, and nobody measured which one.

  The compile processes of the late code (`run_with_late_code!` in `server/LateCode.gl`) have the same two changes: the search before the copies, and an arena for each function. `LateCodeTest`, `ServerProgramTest`, `HolderTest` and `TestRunTest` pass with them, and 8 rounds of the random comparison `late-code` found no difference.

The workers of the check become threads with one memory ([the plan](the-processors-share-the-answers-of-a-check.md#43-threads-after-the-new-order-of-the-memory)). No step there moves the machine code to threads, so the two changes keep their use. Each thread needs its own state of the arenas before two threads can run a block of `run_in_arena`.

**The size of an executable.** The owner accepted the four sizes that grow by more than 2 % on 2026-12-29. The smallest executable has 352,347 bytes in place of 331,867 (+6.2 %), and with `--small` 303,195 in place of 286,811 (+5.7 %). 16.6 KB of it are the code for the arenas: 5 KB for the start and the end of a block with the
copy of its result, 3 KB for a write that breaks the rule and for a join, 6 KB for the pages and the search of one arena, and the rest in many small functions. The names of these C functions need 3.6 KB more. The ways to leave them out:

| Way | A file without arenas | `giulia` | |
| --- | --- | --- | --- |
| 1. a second run process without arenas | 20 KB smaller | about 330 KB larger (+37 %, calculated) | decision 171 rejected a second run process for this reason |
| 2. the arenas in a part at the end of the file, which a build cuts off | at most 17 KB smaller | the same | each call into this part needs a guard |
| 3. nothing | the same | the same | the proposal: `--small` makes a file 14 % smaller |

**Rules that the random programs found.** Each one has a planted fault in the test:

- When the memory of a loose block joins, the arenas that its loose values can refer to join too.
- Only pages that the block took can hold loose values.
- A number of a memory that C keeps while it takes memory can name a record that is free again. So C reads the number again.
- A function that takes a new record joins the loose blocks before it makes the chains again.
- An array must not grow in its place when its elements end where an open `make_beside` started.
- A search that gives up clears its marks again, and no search gives up after a search of an arena. Outside of a search, a new page has no marks, and each other page has the marks of its values. With the settings of the tests, no search gives up, so a quarter of the programs has the normal limits.
- The value of a broken condition can be a plain struct, whose bytes lie in the list of the values that wait and not in a page. When its exception leaves the block, each word of these bytes can name a value of the arena, and then the arena joins.
