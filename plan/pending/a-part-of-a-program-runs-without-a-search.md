# A part of a program runs without a search

> **Status (2026-12-25):** approved by the owner on 2026-12-22, with the proposals P1 to P11. Step 1, the probe, is done. **The owner dropped step 2, the early release, on 2026-12-24.**
> A second measurement showed that its facts cost about 20 times as much as all searches of the run ([section 9.7](#97-the-probe-again-on-the-main-of-2026-12-24)). Nothing of the other steps is built. The design is in [memory without a search](../../documentation/design/memory-without-a-search.md).
>
> **The open arenas** came to this plan on 2026-12-24: P12 to P18, step 7 and [section 10](#10-the-open-arenas). The owner approved them on the same day. The owner approved the probe of
> step 7 before the JSON editor, and it is done ([section 9.9](#99-the-probe-of-the-open-arenas)): 63 % of the bytes become free at the end of a question. Nothing else of step 7 is built. **The owner,
> 2026-12-25: the build of step 7 waits** until the JSON editor and the check on all processors are done, and a new measurement comes before the decision. **The owner changed this order on 2026-12-26:** the JSON editor,
> the new measurement, the open arenas on one thread, and then the check on all processors. The build is step 2 of [the plan of the memory with threads](a-task-has-a-memory-of-its-own.md#4-the-steps).
>
> **The order with the other plans (the owner, 2026-12-27):** nobody builds step 7 from this plan. The open arenas are only in step 2 of the plan of the memory with threads. [section 7.1 of the roadmap](the-roadmap.md#71-the-plans-that-work-on-the-same-parts) has the rules.

## 1. The goal

Today a value becomes free only in a search, and a search stops the whole program. The owner gave two goals on 2026-12-22: a part of a program that never
pauses, and less memory because values become free earlier than at the next search.

This plan answers one question:

**Can a program say that a part of it never waits for a search, and can each program use less memory, while a program that wants neither stays as it is?**

| Goal | What this plan gives | Step |
|---|---|---|
| less memory | ~~values become free at the end of a call, without a word in the program~~ dropped; step 7 now has this goal | ~~1, 2~~ |
| data that no search stops | an arena: memory of its own, which one task at a time enters | 3 |
| less memory and fewer searches for a piece of work that reads the rest of the program | an open arena: the memory of one block, whose values can refer to older ones | 7 |
| values with a known end | `Owned` and `Counted`, with a loan that is visible | 4 |
| a promise that holds | the restrictions `never_searches` and `never_waits` | 5 |

## 2. What is decided

[The design document](../../documentation/design/memory-without-a-search.md#what-is-decided) has the decisions of the owner. All other choices are proposals of the
assistant. The owner approved them with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| P1 | **The words.** An *arena* is memory with values of its own, which one task at a time can enter. A variable, a field or an element that keeps a value alive is "the place that owns the value". The type is `Arena`. | `Region`, which is the memory of a run, and "holder", which is a process of the server. |
| P2 | **The probe chooses the form of the early release** (section 4), and it can stop step 2. | The most exact form from the start. It is the most work, and nobody knows its gain. |
| P3 | **A new answer of the compiler: a call leaves no value behind.** It is not among the eleven facts of [the plan of the facts](the-summary-of-a-method-holds-its-facts.md), and the owner wants a question before each new one. This is the question. | The facts 6 and 11 alone. They speak about the arguments and the result, and not about a new value that an argument holds. |
| P4 | **A loan of a `Counted` value only reads.** So a shared value holds only values that existed before it, and a cycle can not come into being. | An array that can not change. The language has none, and stock Julia has none. |
| P5 | **A block that reads a scoped value whose type can change gets an error** inside an arena. The program gives the value as an argument. | A copy at the door. Stock Julia would then need a list of all scoped values. |
| P6 | **An arena does not lie in another arena,** and a block can not reach a second one. So two tasks can not wait for each other through arenas. | A tree of arenas. No program needs it yet. |
| P7 | **A mailbox** carries values between two arenas: memory of a fixed size, into which `try_put!` copies a value and from which `try_take!` copies it out. Without it, each message goes through the ordinary memory of the run, and so through its search. | A reference from one arena to another one. |
| P8 | **An arena that nobody closes** becomes free when a search finds no reference to it. | An error at the end of the program. |
| P9 | **A full reserve takes new pages and counts them.** The program can read the count. | A fault. A program with a deadline then ends in place of one slow event. |
| P10 | **A wrapper in a place of an open type is an error.** | A box that keeps the rule of the wrapper. The compiler can not follow it. |
| P11 | **Only step 1 comes before the JSON editor.** Steps 2 to 5 change the same files as the plans that lead to it. | Step 2 beside these plans. |

**The proposals of 2026-12-24 for the open arenas.** The owner approved them on the same day. The sentence with the name of the owner in P14 is a decision of the owner, and the rest came from the assistant.
[Section 10](#10-the-open-arenas) says what each one means.

| | Proposal | Rejected |
|---|---|---|
| P12 | **A second form of an arena, for one block:** `run_in_arena() do … end`. Its values can refer to each older value, so the block reads the whole program without a copy. The arena of P1 is the *closed* one, and this is the *open* one. | A window that the program opens at one place and closes at another one. The end must then read the stack, because a variable can still hold a value of the arena. |
| P13 | **A value that stays is made outside.** An array that grows takes its new block where the array lies. `make_beside(container) do … end` makes new values where the container lies. | A copy of each value that a write brings out. The program could then have the value two times, and a change of one would not reach the other. |
| P14 | **The compiler decides where a write has a check.** A write that it can show to be safe has none, and each other write in code that a block reaches has one. `explain` names them. **The owner, 2026-12-24: only this automatic form.** No word of a program and no level of safety turns a check off. | A check at each write. A switch by hand for one function: it is a promise about memory, and the owner decided for the fresh result that such a fact is computed or proved, and never only declared. An error for each write without a proof: the compiler would refuse correct programs. |
| P15 | **A write that breaks the rule stays, and the arena gives up its early end.** Its memory becomes a part of the memory around the block and waits for a search. So memory is safe in each case. | An exception, or the end of the run. The result would then differ from stock Julia. |
| P16 | **The result of the block is copied out,** and so is an exception that leaves it. The copy takes only the values of the arena, and it keeps each older value as it is. After a write as in P15, nothing is copied. | A result without references only. The program would then write each list out by hand. |
| P17 | **Open arenas can lie in each other and in a closed one.** A block starts no task and does not wait: both are errors. | One open arena at a time. A question of the compiler asks other questions, so the inner work would have no arena. |
| P18 | **A probe comes first,** and it stops the step when less than one half of the bytes become free. The step waits for the JSON editor, as steps 2 to 6, and for the divided check of [the check on all processors](the-check-of-a-program-uses-all-processors.md). **The owner changed the order on 2026-12-26:** the step comes before the divided check. | The work without a probe. Each process of the divided check gives all its memory back at its end, so the gain after it can be small. |

**The probe proposes a change of P14** ([section 9.9](#99-the-probe-of-the-open-arenas)): a check at each write of a reference that a block reaches, and no proof. All these checks cost 0.05 % of the
instructions of the compiler, and a proof from the summaries costs much more than it saves. Nothing turns a check off, as the owner decided.
The owner approved this form on 2026-12-26, as M8 of [the plan of the memory with threads](a-task-has-a-memory-of-its-own.md#2-what-is-decided).

**With threads, three of these points get another form.** The owner decided on 2026-12-26 that a task can wait inside of its arena and later lend values to other tasks, so P17 does not hold any more. A proposal of the
assistant changes P15 and P14: the arena joins the older memory at the write, and not at its end, and each write of a reference has the check. [A task has a memory of its own](a-task-has-a-memory-of-its-own.md) has both, and it takes over parts 2 and 3 of step 7. The owner approved both forms on 2026-12-26, as M2 and M8 there.

## 3. How difficult it is

| Part | Difficulty | Why |
|---|---|---|
| the early release, whole calls | medium | The summary of each method already follows the values. The machine gets one new function. A wrong release breaks memory, but the tests for the search find it: they fill free memory with a pattern and check each value after a call. |
| the early release, single values | large | All values that a method makes are one object of the summary today. Each place needs one of its own. |
| the arenas | medium | The code of a program already takes memory from the room of the machine, so it stays the same. The doors, the search of one arena and the threads are new. |
| the wrappers | the largest | The compiler gets a new kind of check: which name can still be used after a move, and which loan is still in use. Values of equal size need a new way to take and give memory. |
| the open arenas | medium | The machine gets pages that belong to a block, and the search must keep them apart when it moves values. The compiler already knows who keeps what (facts 6 and 11), but not yet from which block a value comes. |
| the two restrictions | small | Two lines in the table of words, when the restrictions and the parts above exist. |

**The longest part is not the work, but the wait.** The arenas and the wrappers need functions as values, type parameters, tasks and threads, which are open steps of other
plans (section 5).

**A comparison from the history of this repository:** the first three parts of the search, with the pages, the marks and the moves, were committed between 11:20 and 13:25 on
2026-12-18, and the whole step was done on the next day. The commits of steps 1 to 3 of the facts lie between 20:43 on 2026-12-20 and 11:49 on 2026-12-21. The assistant expects that each of
steps 2 to 4 here is larger than one of these steps, and step 4 the most.

## 4. The early release

**Dropped by the owner on 2026-12-24** ([section 9.7](#97-the-probe-again-on-the-main-of-2026-12-24)). The section stays, because the results of the probe use its words.

Three forms are possible. Each one frees more than the one before, and needs more work:

| Form | What becomes free at the end of a call | What it needs |
|---|---|---|
| A | all memory that the call took, when it leaves no value behind | the summary of today, and P3 |
| B | the same, but the result is copied out first | A, and fact 11 for the result |
| C | each value that the call does not leave behind | an object for each place that makes a value, and two rooms |

```julia
function count_words(text::String)::Int      # form A: a number leaves, and nothing else
    return length(split(text))
end
function get_first_word(text::String)::String    # form B: one small text leaves, and the array of all words becomes free
    return split(text)[1]
end
```

**When a call leaves no value behind.** Three things must hold: the result can not be or hold a new value, no argument can hold a new value after the call, and the call lets no array of an
argument grow, because its new block is new memory. The summary has the first one and the arrays that a method changes. The second one is new. Today the solution puts all that a call reaches
into each argument that it changes, so the answer is "no" too often. The probe counts how often.

**The release in form A.** At its start, the method keeps the room of the machine, the count of the pages that the run took, and the count of the searches. At its end:

1. If a search ran during the call, nothing happens. The values were moved, and the next search finds the dead ones.
2. Else the machine frees each page that the run took since the start, and sets the room back. It clears the part of the page that the call used, because new memory must be 0.

```
at the start:   page 7 | a b c .......... |
                               ^ next
during it:      page 7 | a b c d e f g h i |   page 9 | j k l m n o p q |   page 4 | r s ...... |
at the end:     page 7 | a b c .......... |   page 9 free                  page 4 free
                               ^ next
```

- **An exception** that leaves the call jumps over the release. This is safe: the values wait for the release of a call further out, or for a search.
- **A traced run** and the compiler in the process of Julia release nothing, as they search nothing.
- **An old address in the stack** can point into the memory that is used again. The search then keeps a value too long, as it does today.
- **Which methods release:** not a small one that is copied into its callers, and not one that makes no value. The probe measures the cost and proposes the rule.

**The limit for a search goes down with it.** The pages that a release gives back no longer count. The limit of 256 MB then gets a new value from measure 2.

## 5. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and its commits. A step that starts writes its exact design here first, and the owner approves it.

- [x] **Step 1: the probe.** Done on 2026-12-22, with the results in [section 9](#9-the-results-of-the-probe). It changes no compiler and needs nothing. Three parts:
  1. *What dies early.* For each value of a run, the call after whose end nothing reaches it. This gives the most that each of the forms A, B and C can free. The programs are the compiler that
     checks itself, the programs of the group `programs` of [run-measures.jl](../../test/run-measures.jl), and the test files.
  2. *What the compiler can show.* The same for the calls that the summary of today, and one with an object for each place, can prove.
  3. *What a release costs,* in a C program: forms A and C beside a search with limits of 256, 64 and 16 MB.

  *Done when* section 9 has the numbers and a proposal of one form, or the proposal to leave step 2 out.
- ~~**Step 2: the early release**~~ **Dropped by the owner on 2026-12-24,** for the reasons in [section 9.7](#97-the-probe-again-on-the-main-of-2026-12-24). No other step needs it. It was: the early release in the chosen form. Form A needs step 1. The forms B and C also need steps 7 and 8 of [the facts](the-summary-of-a-method-holds-its-facts.md). Three parts:
  1. *The answer* "leaves no value behind", with its cause in `explain`.
  2. *The release,* in the machine and in the code, and the new limit for a search.
  3. *The old block of an array* that outgrew its room, when it has pages of its own.

  *Done when* the comparison `memory` gives no difference in 10,000 random programs with a search after each 100 values, and measures 2 to 4 hold.
- [ ] **Step 3: the arenas.** It needs part 2 of the closures and the type parameters, which are steps 3 and 4 of [the plan of the calls](a-call-selects-its-method-when-the-program-runs.md), the scoped
  values of [the plan of the memory](the-program-gets-its-memory-back.md), and the locks of [the plan of the tasks](a-program-has-tasks-files-and-processes.md). Four parts:
  1. *`Arena`, `enter`, `close`* on one thread, with the copies at the doors and the errors of P5 and P6.
  2. *The search of one arena,* and the search of the run that leaves the arenas out.
  3. *The mailbox,* and an arena that becomes ordinary memory of the run.
  4. *Many threads:* `try_enter`, another thread takes an arena over, and a thread in an arena does not stop for the search of the run. It needs step 5 of the plan of the tasks.

  *Done when* random programs with arenas give the result of stock Julia, each door has a test that tries to carry a reference through it, and measure 5 holds.
- [ ] **Step 4: the wrappers.** It needs step 1 for its numbers, the type parameters, and steps 7 and 8 of the facts. Four parts:
  1. *Places of equal size* in the machine, which a value can give back and a new one can take.
  2. *`Owned`:* the move, the release at the last use and at a new value of the place, and the hidden `finally`.
  3. *The loans:* `lend`, and the rules 2, 4 and 6 of [the design](../../documentation/design/memory-without-a-search.md#the-rules).
  4. *`Counted`* with `share`, the count, and P4.

  *Done when* each rule has a program that breaks it and gets the error at the right line, random programs give the result of stock Julia while free memory has a pattern, and measure 6 holds.
- [ ] **Step 5: the two restrictions.** It needs steps 3 and 4, and step 1 of [the restrictions](a-function-keeps-a-set-of-restrictions.md). `never_searches`, `never_waits`, the reserve with
  its count, and the release of a large structure in small parts.
  *Done when* each row of [the table of the design](../../documentation/design/memory-without-a-search.md#a-function-that-never-searches) has a test, and an edit that breaks the restriction names the value without a known end.
- [ ] **Step 6: the proof and the measures.** Section 6, with a report in this plan. The program is a small network simulation: packets with shared contents, two arenas on two threads, and one ordinary thread that
  makes garbage beside them.
- [ ] **Step 7: the open arenas.** It needs none of steps 2 to 6. Closures and the facts 6 and 11 are on `main`. Four parts:
  1. ~~*The probe* on the compiler: the questions of [section 10.6](#106-what-the-probe-must-answer), with the numbers in section 9. It changes no compiler.~~ Done on 2026-12-25, with the results in
     [section 9.9](#99-the-probe-of-the-open-arenas). Parts 2 to 4 wait for the JSON editor and for a new measurement of the check of the whole editor. They come before the check on all processors (the owner, 2026-12-26).
  2. *The machine:* pages that belong to a block, the growth of an array where it lies, the end of a block, the end that gives up, a search that keeps the pages of each block apart, and the limit for a search, which decides
     whether the gain is memory or time.
  3. *The compiler:* `run_in_arena` and `make_beside`, the proof for a write, the check of each other write, the errors of P17, and the writes with a check in `explain`.
  4. *The first use:* the questions of the compiler that make much garbage run in open arenas.

  *Done when* the proof of section 6 holds for 10,000 random programs with open arenas, and measures 9 to 12 hold.

## 6. The proof and the measures

**The proof.** Four things must hold for 10,000 random programs:

1. a program gives the same result as without the new words, also with a search after each 100 new values;
2. each program gives the result of stock Julia, in which the new words are plain structs, functions and locks;
3. free memory has a pattern, and no run reads it;
4. at the end of a run without a search, the live values and the values in use by the machine are the same.

**For the open arenas,** the first three must hold too, with blocks in each other and with writes that break the rule. The tests also have a check at the end of each block: no value outside refers to
a page that becomes free. Faults on purpose in the proof of the compiler show that this check finds them.

**The measures.** The limits are proposals of the assistant. Measures 1 to 4 were those of step 2, which is dropped.

| | Measure | Limit |
|---|---|---|
| 1 | the bytes that the chosen form can free early, of all bytes that the compiler takes when it checks itself | at least one half. With less, the plan stops for the owner before step 2. |
| 2 | the largest memory of the same run | at least 30 % less than today |
| 3 | the time of the same run | at most 2 % more |
| 4 | an edit in a program of 10,000 functions, in instructions | no more than the step of [the guard](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) |
| 5 | enter and leave a free arena without arguments | 30 ns |
| 6 | make an `Owned` value of 64 bytes, move it into an array, take it out and release it | 20 ns |
| 7 | the longest of 20 million events in the program of step 6, beside a thread that starts searches | at most two times the longest one of a loop that takes no memory, on the same processor |
| 8 | a program without the new words: its machine code after steps 3 to 5, and after step 7 | equal |
| 9 | the bytes that become free at the end of a question, of all bytes that a `set` of 9,200 functions takes | at least one half. With less, step 7 stops for the owner after its probe. |
| 10 | the largest memory of the same `set`, against the state before part 2 of step 7 | at least 30 % less, in no more time |
| 11 | an edit of one function in this program, in instructions | no more than the step of the guard |
| 12 | an open arena that makes nothing, and a write with a check | 30 ns, and 2 ns more than without the check |

## 7. Not in this plan

- **Data that many tasks read** without a lock. It needs a type of array that can not change.
- **A closed arena in another arena.** Open ones can lie in each other (P17).
- **A switch that turns the check of a write off by hand** (P14).
- **A change in place** of a value that has only one place, and a call that the compiler evaluates. Facts 4 and 11 allow both, and each one is a plan of its own.
- **A search with more than one thread,** and a quick search that looks mostly at new data.
- **A bound for the time of a function.** This is fact 7.
- **The partitions of a simulation.** They are a library on top of the arenas.

## 8. Risks

- ~~**The gain of step 2 is small.**~~ This occurred, and the step is dropped. Many functions give a new value back or change an argument, so form A frees little. This is the reason for the probe and for measure 1.
- **The compiler refuses correct programs.** Steps 4 and 5 stand on what it can show. The probe of [the restrictions](a-function-keeps-a-set-of-restrictions.md#14-the-results-of-the-probe) found that it could not
  show for 32 of 50 methods that they end. The same can occur for loans.
- **An edit reaches more functions.** Whether a method releases depends on all that it calls. Measure 4 counts it.
- **A wrong release breaks memory,** and only sometimes. The pattern in free memory and the check after each call find most of these faults. No level of safety skips a proof.
- **The library.** Functions such as `map` and `sort` must work with the wrappers, or say with an error why they do not.
- **An open arena that always gives up.** One forgotten write in a block takes its whole gain away, and the program stays correct, so nobody sees it. So the answer of `explain` names the writes with a
  check, and a report of the run counts the blocks that gave up and names their writes.
- **Open arenas give little after the divided check.** This is the reason for measure 9. Since 2026-12-26 step 7 comes before the check on all processors, so this risk stays. The probe measured a `set` in one process, so it does not answer this.
- **The memory does not get less by itself.** With the limit of today, the arenas save time and no memory. The limit for a search must change in the same step.
- **A copy of the process.** An instance and a holder copy their process. The first write to each page is then slow, also in an arena. A request of an agent must wait for the end of a block that keeps `never_waits`.

## 9. The results of the probe

**The probe ran two times.** Sections 9.1 to 9.5 are the first run, of 2026-12-22. [Section 9.7](#97-the-probe-again-on-the-main-of-2026-12-24) is the second one, of 2026-12-24, with the real facts of the compiler, and the
owner dropped step 2 after it.

**The proposal after the first run was: form C is the only form that is worth its work, but it can wait.** A small change comes first, because it gives more for less:

1. Correct the method `is_abstract_type` of the compiler. It alone makes about 40 % of all bytes when the compiler checks itself.
2. Then build the JSON editor in Giulia, run this probe on it, and decide about step 2 with form C.

~~Start a search after 128 MB, and not after 256 MB.~~ This plan does not change the limit of a search. [The plan of the measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) does,
because the owner asked there on 2026-12-22 for a limit that follows the memory in use ([9.3](#93-what-it-costs-and-what-a-lower-limit-gives-alone)).

The owner approved point 1 on 2026-12-23 ("correct is_abstract_type"). [The plan of the calls](a-call-selects-its-method-when-the-program-runs.md) makes this correction in its part 6.4, for this method
and for each other place that asks only for the kind of a tree. It is on `main` since 2026-12-23 (`ask_tree_kind`). On 2026-12-24 the owner said yes to a new measurement and the
design of step 2 before the JSON editor.

### 9.1 What was measured

The program is the compiler that compiles its own source, one time, in two versions: the one of today, and one in which `is_abstract_type` is corrected ([9.4](#94-one-method-makes-40--of-the-bytes)). The
probe picks one byte at random from each 2 MB (corrected, two runs) or 4 MB (today, one run) that the run takes, and follows the value that holds it. After each call that ends, it looks if the run still
reaches the value. The number after ± is the error of the samples, for 95 %.

| | the compiler of today | corrected |
|---|---|---|
| memory that one run takes | 1,547 MB | 935 MB |
| the most that is alive | 78 MB | 78 MB |
| picked bytes | 386 | 936 |

### 9.2 How much can become free early

| Form | Today: possible | Today: shown | Corrected: possible | Corrected: shown |
|---|---|---|---|---|
| A: the whole memory of a call | 52 ± 5 % | 0 % | 25 ± 3 % | 0.1 % |
| B: the same, and the result is copied out | 68 ± 5 % | 33 ± 5 % | 46 ± 3 % | 35 ± 3 % |
| C: each value on its own | 95 ± 2 % | 73 ± 5 % | 90 ± 2 % | 56 ± 3 % |

*Possible* is what the run shows: nothing reaches the value after the end of a call. *Shown* is what a proof can use: the compiler knows it for each run.

- **Measure 1 asks for one half. Only form C has it.**
- **Form A is out.** Nearly each large call leaves something small behind, for example one text in a table, and then form A keeps all. P3, the answer "leaves no value behind", then becomes
  another question: "where does each value end".
- **The summary of today shows nothing,** because all new values are one object in it, and because it does not follow texts. The numbers of B and C are from a solver of the probe with one object for each
  place that makes a value. It needs 0.1 s for the 1,332 methods.
- **Form C must follow the values that an argument holds.** Without them it shows 42 % (corrected), and with only the values that do not leave their method 23 %.
- **One room for all that a call leaves behind is not enough.** One value that lives longer then keeps the others: 44 % (corrected) and 42 % (today). So a call needs one room for its result and one for each
  argument that holds new values.
- **The values die soon.** 88 % of the bytes (corrected) are free before the run takes 1 MB more.
- **The end of a loop pass** gives nothing more in the compiler. It does in a small program: in `BinaryTree.gl`, 94 % of the bytes become free within 16 MB in place of 46 %, because its start function has the
  loop. Form C can use the same release there.
- **The old blocks of arrays that grew** are 14 % of the bytes (today), but those with pages of their own only 3 %. So part 3 of step 2 is not worth its own work.

### 9.3 What it costs, and what a lower limit gives alone

A C program makes values of 48 bytes in a call and releases them (median of 21 rounds, ns for one call):

| Values in the call | no release | with a release, forms A and C |
|---|---|---|
| 0 | 1 | 5 |
| 1 | 2 | 4 |
| 10 | 19 | 8 |
| 1,000 | 1,981 | 691 (A), 778 (C) |

So a release costs about 4 ns in a call that makes nothing, and it saves time from some values on, because the next call finds its memory in the cache. "No release" has the clear of the pages in it, but no search.

The real compiler with another limit for the start of a search, without any early release (processor time of one run, median of 7 runs, with the smallest and the largest one):

| Limit | Today: s | searches | largest memory | Corrected: s | searches | largest memory |
|---|---|---|---|---|---|---|
| 256 MB (now) | 0.66 (0.65 to 0.67) | 6 | 345 MB | 0.47 (0.46 to 0.49) | 4 | 324 MB |
| 128 MB | 0.73 (0.72 to 0.74) | 12 | 220 MB | 0.50 (0.49 to 0.53) | 8 | 219 MB |
| 64 MB | 0.94 (0.91 to 0.95) | 25 | 162 MB | 0.55 (0.53 to 0.61) | 15 | 164 MB |
| 32 MB | 1.27 (1.23 to 1.30) | 47 | 146 MB | 0.70 (0.65 to 0.75) | 28 | 149 MB |

A limit below 32 MB changes little, because a search starts at the earliest after as much new memory as is alive.

**The correction and the limit of 128 MB together give 37 % less memory and 24 % less time than today.** That meets measures 2 and 3 for this program without step 2.

**But the limit of 128 MB is not the choice.** The plan of the measures builds a limit of 32 times the bytes that live, from 64 MB to 256 MB. It is on `main` now (`compute_search_size` in [Machine.c](../../runtime/Machine.c)). A small program then
needs about 67 MB in place of 262 MB, by the numbers of that plan. The compiler had 78 MB alive, so it keeps the limit of 256 MB. In this probe, the correction alone gave 6 % less memory and 29 % less time. This is
not the state of `main` now, because the compiler grew: [section 9.7](#97-the-probe-again-on-the-main-of-2026-12-24) has its numbers of 2026-12-24. That plan rejects 128 MB for each program, because a build of the compiler then needs about 7 % more instructions. The table shows the same: 0.66 s becomes 0.73 s, and
0.47 s becomes 0.50 s.

**What form C could add is computed, and not measured:** with 56 % of the bytes free early, a limit of 64 MB gives about 6 searches in place of 15. About 7.5 million calls would release a value,
which takes 0.03 s at most. So the compiler would need about 164 MB in place of 219 MB, in about the same time as with 128 MB and no early release. With the limit of 256 MB, form C makes fewer searches, but the largest memory stays about the same. So for a program with
many live values, form C and a lower limit belong together, and step 2 must agree on the limit with the plan of the measures.

### 9.4 One method makes 40 % of the bytes

`is_abstract_type` in [Subtype.gl](../../compiler/Subtype.gl) asks for the tree of a definition and reads only its kind. `ask_tree` makes a new tree from the text at each call. The first byte of the text is the
kind, so the correction reads this byte:

```julia
text = ask(program, ASK_TREE, type)
return text != "" && get_byte(text, 1) == NODE_ABSTRACT_TYPE
```

The question stays the same, so an edit asks again for the same answers. The compiler then compiles its own source in 0.47 s in place of 0.66 s of processor time. Nobody ran the tests of the compiler with this
correction. An early release would hide such a method, and not repair it.

### 9.5 How far the numbers hold

- **The source has the additions of the probe,** so a run takes about 2 % more memory than with the source of today.
- **It is one real program.** A compiler makes many short values. The cells and the documents of an editor live longer, and no editor runs in Giulia yet. Four of the eight small programs of the group
  `programs` that the probe ran take at least 26 MB, and the other four take about 0.2 MB or less.
- **The test files were not measured,** although step 1 names them. Their programs end after little work, so they say little about memory.
- **The solver is no proof.** It does not follow a `try`, a closure or a call that selects its method when the program runs. It does not separate the fields of a value, so a better one can show more. It showed the
  end for 803 picked bytes in the two versions, and for 13 of them the run still reached the value. Each of the 13 is in a small method that is copied into its caller. In a small run that the assistant looked at,
  a register or a place in the frame of the caller still had the dead address. In the methods that are not copied, nothing was against the run.
- **The part "possible" can be too low,** because a word that only looks like an address counts, as in a search.

### 9.6 How to run it again

The probe needs a checkout of its own with [early-release.patch](../../probe/early-release.patch), which gives the machine and the code of each function a hook at each start and each end.
The patch fits the commit 0c4d2133 of 2026-12-24. For a later commit, its hooks must first move to their new places.

```
julia --project=. probe/early-release.jl <folder> compiler plain:compiler plain:local-facts plain:facts
sh probe/early-release.sh <folder> 8388608 <seed> compiler          # one time for each of the seeds 1, 2 and 3
julia --project=. probe/early-release-objects.jl <folder> compiler
python3 probe/early-release-report.py <folder> 8388608 1,2,3 compiler
python3 probe/early-release-times.py <folder> 3 - compiler local-facts facts
python3 probe/early-release-times.py <folder> 3 3000,256,128,64,32 compiler
```

| File | What it does |
|---|---|
| [early-release-programs.jl](../../probe/early-release-programs.jl) | the programs |
| [early-release.jl](../../probe/early-release.jl) | compiles them into a folder |
| [early-release.sh](../../probe/early-release.sh) | runs one and writes when each sample dies |
| [early-release-objects.jl](../../probe/early-release-objects.jl) | writes what the facts of the compiler show, and what three solvers of the probe show |
| [early-release-report.py](../../probe/early-release-report.py) | joins both and prints the shares |
| [early-release-times.py](../../probe/early-release-times.py) | the instructions, the time and the largest memory, also with other limits |
| [early-release-costs.c](../../probe/early-release-costs.c) | the cost of a release |

### 9.7 The probe again, on the `main` of 2026-12-24

**The owner dropped step 2 on 2026-12-24,** as the assistant proposed. The facts that form C needs cost about 20 times as much as all searches of the run. The open arenas of step 7 aim at the same memory. In this run, 83 % of the bytes die at the end of their
question, against 50 % that form C can show, and an arena needs no proof for each value.

The program is the same: the compiler compiles its own source one time. The source grew from 1,332 to 2,635 methods. The commit is 0c4d2133, with the hooks of the probe.

**What becomes free early.** Three runs picked 760 bytes, and the number after ± is the error of the samples for 95 %:

| | first run, corrected | 2026-12-24 |
|---|---|---|
| memory that one run takes | 935 MB | 2,027 MB |
| the most that is alive | 78 MB | 166 MB |
| form C, possible | 90 ± 2 % | 90 ± 2 % |
| form C, shown by the facts of the compiler: only in the method that makes the value | | 25 ± 3 % |
| the same, with results and with blocks of arrays | | 48 ± 4 % |
| the same, with all other new values that a call leaves | | 50 ± 4 % |
| form C, shown by a solver of the probe | 56 ± 3 % | 62 ± 3 % |

- **Measure 1 asks for one half, and the facts of today are at this limit.** They have one object for all other new values of a call.
- **The solver of 2026-12-24 reads the same steps, but it has two such objects:** one for the values that an argument, C or a task holds, and one for those that only the result holds. An object for each set of arguments shows nothing more.
- **What stays hidden** is mostly in the arrays of a `ModuleWriter` and an `LlvmWriter`, and in the texts that go into the tables of the program. The facts then say that the program can hold the value.
- **The facts were right.** For 11 of the 760 picked bytes, the run still reached the value at the shown end. All 11 are in small methods that LLVM copies into their callers, such as `make_number_text`, and at the next end of a call
  nothing reached them.

**What the facts cost.** The code of a method asks for no facts today: only a `keeps` does. Form C needs the summary of each method in each compile (median of 3 rounds; other work ran on the machine, so the instructions count more than the
time):

| One compile of the compiler | instructions, 10⁹ | processor time, s | largest memory, MB |
|---|---|---|---|
| today | 13.1 | 1.20 | 461 |
| and the local facts of each method | 17.2 | 1.58 | 435 |
| and the summary of each method | 48.1 | 2.95 | 469 |

**What a search costs,** in the same program without an early release:

| Limit | instructions, 10⁹ | processor time, s | largest memory, MB |
|---|---|---|---|
| no search | 11.3 | 1.11 | 1,991 |
| 256 MB (now) | 13.1 | 1.23 | 461 |
| 128 MB | 15.0 | 1.59 | 350 |
| 64 MB | 17.4 | 2.02 | 320 |
| 32 MB | 18.4 | 2.17 | 313 |

- **Measure 3 fails.** All searches together cost 1.8 · 10⁹ instructions, so no early release can save more. The summaries cost 35.0 · 10⁹, and the local facts alone cost 4.2 · 10⁹. Measure 3 allows 2 %, which is 0.3 · 10⁹.
- **A quicker solver does not change this.** At the limit of 256 MB, the facts can cost 1.2 · 10⁹ at most, about 30 times less than now, and the largest memory then stays the same.
- **Measures 2 and 3 do not hold together, also when the facts cost nothing.** This is computed, not measured: the cost of the searches goes down with the bytes that they do not find. Measure 2 asks for at most 323 MB.

| Limit | largest memory | form C with 50 % | form C with 62 % | open arenas with 83 % |
|---|---|---|---|---|
| 128 MB | 24 % less | 0 % | 3 % less | 9 % less |
| 64 MB | 31 % less | 10 % more | 4 % more | 6 % less |

The last three columns are the instructions against today, without the cost of the facts, of the releases, and of the checks and the ends of the arenas.

- **83 ± 3 % of the bytes die at the end of the innermost question that makes them** (`compute_answer!`), 4 % outlive it, and 13 % come from code outside of a question. This is the compile of the whole compiler at one time. The probe of
  step 7 must still measure a `set`, as [section 10.6](#106-what-the-probe-must-answer) says.
- **Measure 4 was not measured,** because measure 3 already decides.

**What the other choices are:**

| Choice | Why not |
|---|---|
| build form C in each compile | a compile then needs 3.7 times the instructions |
| form C only when a program is saved as a file | the quick compile stays as it is, but the saved compiler then gets 24 % less memory at the same number of instructions (computed), and measure 2 asks for 30 %. The work is that of the whole step. |
| wait for the JSON editor and measure it | the cost of the facts belongs to the compiler, so another program does not change it |

**When to look at it again:** when each compile asks for the summaries for another reason, their cost is no longer that of form C. The next section keeps the design for that case.

**What this means for step 7.** P14 uses the same facts to leave out the check of a write. So its proof can not read the summary of each method in each compile, and the probe of step 7 must count this too (question 6 of
[section 10.6](#106-what-the-probe-must-answer)).

### 9.8 The design of form C, which nobody builds

Step 2 is dropped, so nothing of this is planned. All points were proposals of the assistant.

1. **The question.** `ASK_PLACES` says for each place of a method that makes a value, and for each call, where the new value goes: to this method, to the result, to what an argument holds, or to the heap. The code changes only when this answer
   changes. The summary gets the second object for the other new values.
2. **The rooms.** Each task has the heap and a small number of stacks of pages, for example 3. A call with values of its own keeps the place `next` of one stack at its start. At its end it clears what it used, gives whole pages back,
   and sets `next` back.
3. **The words of a caller.** Before a call that can make a value, the caller names the stack for the result, the stack for what arguments hold, and the stacks in use. The called method takes a stack that is not among them. With no free stack, all
   its values go to the heap.
4. **The rule.** A value lies in memory that lives at most as long as each value that it holds. So the new block of an array lies where the array lies.
5. **A search, and an exception that a `catch` takes,** make all rooms ordinary memory and add one to a counter. An open call compares the counter at its end, and then releases nothing.
6. **The heap takes** each value that C or a task can keep. A traced run releases nothing.
7. **LLVM must see the release** as a write of all memory: a call of a function of the run process, or an empty inline assembler with the clobber `~{memory}`. This also holds for a place `next` that goes back. [The plan of the measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) wants to
   tell LLVM which writes can touch a value, and such notes are wrong without it.
8. **The end of a loop pass** is a later part. It gives nothing in the compiler, and in `BinaryTree.gl` the bytes that become free within 16 MB go from 46 % to 94 %.

### 9.9 The probe of the open arenas

The probe ran on 2026-12-24 and 2026-12-25, on the `main` of 2026-12-25 (0ab9bab0b). Each call of `compute_text`, which computes the answer of one question, was a block. At its end, the probe freed each value of the block that nobody
outside held, and wrote a pattern over it. All runs gave the same answers as without the blocks, and each table of the store had the same number of rows.

**The result: the open arenas free enough, and their checks cost almost nothing.** The gain can be memory or time, and the limit for a search decides between them.

| A `set`, with the usual limit for a search | 2,997 functions | 11,985 functions |
|---|---|---|
| bytes that the process takes | 6,114 MB | 23,945 MB |
| **of these free at the end of a question** (measure 9: one half) | **61.8 %** | **63.1 %** |
| today: searches, their time, largest memory | 24, 1.5 to 1.8 s, 0.50 GB | 65, 12.4 to 12.9 s, 1.40 GB |
| arenas and the limit of today | 8, 0.8 to 0.9 s, 0.48 GB | 20, 4.2 s, 1.45 to 1.49 GB |
| arenas and 38 % of this limit | 22, 1.4 to 1.5 s, 0.31 GB | 53, 10.6 s, 1.03 GB |
| arenas and 30 % of this limit | not measured | 66, 12.7 s, 0.97 GB |

- **The largest memory** is that of the whole process today, and only that of the values with the arenas. The process has about 0.02 GB more. The probe itself needs much more memory, because it moves no value that stays, so its own process
  says nothing about this.
- **Why the limit decides:** a search starts after 256 MB of new memory, or after as much as lives. So the largest memory of a large program is about two times what lives, and less garbage alone does not change it. A search after a part of
  this memory changes it: the largest memory is then what lives, and this part of it. With 62 % less garbage, a search after 30 to 38 % of the memory gives about the number of searches of today.
- **Measure 10** (30 % less memory in no more time): the small program needs about 33 % less memory with 22 searches in place of 24. The large one needs 29 to 31 % less with 66 searches in place of 65. So it is just at the
  limit of the measure, and nothing is left for the cost of the blocks.
- **The time of a search changes with the other work of the machine.** So the counts of the searches say more than their time.
- **The program is larger than in measure 9.** Four copies of the compiler had 9,200 functions when this plan began, and now they have 11,985.

**1. Which questions free the memory.** Five kinds have 96 % of the free bytes, in both programs. In the `set` of 11,985 functions:

| Question | Made, MB | Free at its end | Share of all free bytes |
|---|---|---|---|
| `ASK_BODY` | 7,762 | 96.7 % | 49.6 % |
| `ASK_CODE` | 5,006 | 95.9 % | 31.7 % |
| `ASK_TREE` | 1,187 | 98.2 % | 7.7 % |
| `ASK_RESULT_TYPE` | 708 | 96.3 % | 4.5 % |
| `ASK_COPY` | 399 | 99.5 % | 2.6 % |

The rest of the memory comes from code outside of a question. With five more functions as blocks (`read_definitions`, `find_marked_parts!`, `write_states!`, `store_answer!` and `write_state!`), 85 % of all bytes become free in the `set` of
2,997 functions. But some of these blocks are long, and the probe starts no search in a block. So the largest memory was 0.35 GB with 20 searches, more than with the questions alone. The questions are the better first use.

**2. Which writes break the rule.** 7 places in 7 functions, the same in both programs: `get_question!`, `load_question!`, `compute_answer!`, `compute_record!`, `get_number!` of a `TextTable`, `find_marked_parts!` and `set_answer!`. Each of
them puts a value into the tables of the program, as [section 10.1](#101-the-problem) expects. They need `make_beside`. With the five other functions, it is 12 places.

**3 and 6. Which writes need a check, and what the facts for P14 cost.** The compiler that compiles its own source has 2,701 places with a write, and 907 of them can put a reference into a value. The others write a number. While a block is
open, these 907 places write 2.3 million references:

| What shows that the owner lies in the block | Places that ran | Writes |
|---|---|---|
| the facts of the method alone | 34 | 13 % |
| and the summaries of the methods that it calls | 3 | 58 % |
| nothing | 90 | 29 % |

**A check at each of the 907 places costs 0.05 % of the instructions** (14.300 and 14.307 · 10⁹, medians of 8 runs) and 1.8 % more machine code. This check compares the address of the owner with the start of the block. The runs never took the
way of an older owner, which 4 % of the writes take, and which must also find the block of the new value. So the compiler needs no proof for a write: a check at each write of a reference is enough. The owner approved this form of
P14 on 2026-12-26, as M8 of [the plan of the memory with threads](a-task-has-a-memory-of-its-own.md#2-what-is-decided).

**4. Which questions make too little garbage.** One third of the blocks free less than 4 KB, and together 1 % of the bytes. The `set` of 11,985 functions has 261,162 blocks. At the 30 ns of measure 12, all of them cost 8 ms, so no kind needs
an exception.

**5. The divided check** is not on `main` yet, so this question stays open. Each of its processes ends soon, so its memory goes back without a search. The arenas give less there.

**What does not get better:**

- **An edit of one function.** Its questions take 1.3 MB, so no search starts today.
- **A small program,** which makes less than 256 MB of garbage in a `set`.
- **The memory that lives.** An arena frees only garbage, so the gain of the largest memory is always less than one half.

**Beside the other plans that reduce the same cost.** Their numbers come from a `set` of 9,197 functions, so they do not compare exactly with the table above:

| | Searches | Largest memory |
|---|---|---|
| the usual search | 58, 8.3 s | 0.9 GB |
| the later search of [the check of a program](the-check-of-a-program-uses-all-processors.md), when 8 GB are free | 17, 3.0 s | 1.5 GB |
| [less garbage](the-compiler-makes-less-garbage.md) (steps 2 and 3, a proposal): 28 % fewer bytes | about 42 (computed) | as today |

The later search gives about the same time as the arenas with the limit of today, but only when much memory is free. Less garbage and the arenas free partly the same bytes, so their gains do not add up.

**How to run it again.** The probe needs a worktree of 0ab9bab0b with `git apply probe/open-arenas.patch`. Nothing of the patch comes to `main` as code.

```bash
julia --project=. probe/early-release.jl <folder> compiler plain:compiler checked:compiler taken:compiler        # compile the forms
sh probe/open-arenas.sh <folder> compiler                              # run with and without the blocks, and compare
python3 probe/open-arenas-report.py <folder> compiler                  # the kinds, and the places that break the rule
julia --project=. probe/open-arenas-writes.jl <folder> compiler        # the writes that the facts show
GIULIA_SEARCH_RESERVE=1000000 GIULIA_ARENA_SEARCH=38 julia --project=. probe/open-arenas-server.jl <folder> 1 4        # a `set` on a server
```

| File | What it does |
|---|---|
| [open-arenas.patch](../../probe/open-arenas.patch) | the hooks in the compiler and in the machine, which free the values of a block |
| [open-arenas.sh](../../probe/open-arenas.sh) | runs a program with and without the blocks, and compares the answers |
| [open-arenas-report.py](../../probe/open-arenas-report.py) | the tables of a report |
| [open-arenas-writes.jl](../../probe/open-arenas-writes.jl) | what the facts of the compiler show about each write |
| [open-arenas-server.jl](../../probe/open-arenas-server.jl) | a `set` and three edits on a server, with and without the blocks |
| [early-release.jl](../../probe/early-release.jl) | compiles a program, also with a check at each write of a reference |

## 10. The open arenas

The owner asked for this section on 2026-12-24, after a comparison of the closed arenas with [the memory regions for stock Julia](https://github.com/JuliaLang/julia/pull/63038), and approved it on the same day.
The assistant wrote it. Step 7 writes the exact design here before it starts.

### 10.1 The problem

The compiler answers questions, such as "what does the body of this function give?". Each question reads the whole program and makes many trees and lists. At its end, one text and one list of numbers stay.

```julia
function compute_answer!(program::Program, number::Int)::Int
    text = compute_text(program, kind, name)          # reads `program`, makes much garbage
    keep_answer!(program, number, text)               # one text stays
end
```

In the probe of [section 9](#9-the-results-of-the-probe), the corrected compiler takes 935 MB to compile itself, and at most 78 MB are alive. 90 % of the bytes die early. In a `set` of 18,400 functions, the
searches took 46 % of the time ([the measures of the check](the-check-of-a-program-uses-all-processors.md#3-what-the-measures-showed)).

**A closed arena does not fit.** It copies each argument in, and the program has hundreds of MB. It lets no reference out, and a question adds names and numbers to the tables of the program while it runs.

### 10.2 What a program writes

```julia
function answer_question!(program::Program, number::Int)
    return run_in_arena() do
        text = compute_text(program, number)          # reads `program` outside, without a copy
        return add_answer!(program.answers, text)     # a number comes out
    end                                               # all else becomes free here
end

function add_answer!(table::TextTable, text::String)
    kept = make_beside(table) do                      # a text that lies where the table lies
        return text
    end
    push!(table.texts, kept)                          # when the array grows, its new block also lies there
    return length(table.texts)
end
```

A text that comes out of `make_beside` is copied when it lies in the arena, because nobody can tell a copy of a text from the text. Another value of the arena that comes out stays where it is, so a write of it into
the container breaks the rule of the next section.

### 10.3 The rule, and the check of a write

The rule is the one of [the design](../../documentation/design/memory-without-a-search.md#the-parts): a reference can point only to a value that lives at least as long as the value that holds it. In a block, this means:

| The value that holds | The value that it gets | Allowed |
|---|---|---|
| in the arena | older, or in the same arena | yes |
| older | older | yes |
| older | in the arena | no |

A variable that the block shares with the code around it lies in a box outside, so it follows the last two rows.

| The write | What the compiler does |
|---|---|
| it shows that the write follows the rule | no check |
| it can not show it, and a block can reach the code | a check that compares the pages of the two values |
| no block of the program can reach the code | no check, and the same code as today |
| it shows that the write always breaks the rule | a warning with the line, because the block then never frees its memory |

**What it can use:** each place that makes a value is an object of the summary, and the summary says which argument keeps which object. It must learn one thing more: whether an object comes from the block or from before it.
A method that gets both values as arguments, such as `push!`, often can not know it, so its write keeps the check.

**What a check costs:** in [the measurements of the regions of stock Julia](https://github.com/levy/julia/blob/gc-regions-master-evidence/contrib/memory-regions/MEASUREMENTS.md), a write with an active check takes 1.43 ns, and
0.38 ns when no region is in use. In the probe on the compiler of Giulia, a check at each write of a reference costs 0.05 % of the instructions ([section 9.9](#99-the-probe-of-the-open-arenas)).

**When a check finds a write that breaks the rule,** the write happens, and the block remembers it. With blocks in each other, each block between the two values remembers it too. At its end, such a block frees nothing: its pages
become pages of the memory around it. A report of the run names the write.

**In a function that keeps `never_searches`,** a write without a proof is an error, because a block that gives up leaves values without a known end.

### 10.4 The end of a block

1. The machine copies the result into the memory around the block. The copy takes only values of this arena, one time each, also when they refer to each other. It keeps each older value as it is.
2. It frees all pages of the arena, and keeps one of them for the next block. It clears the part that the block used.

**LLVM must see the end of a block as a write of all memory,** as in point 7 of [section 9.8](#98-the-design-of-form-c-which-nobody-builds): an address of the arena gets a new use there without a search.

**No step reads the stack.** The block is a function that ended, so no variable of it lives. What it could leave behind is its result, an exception, or a write, and each one has its rule. The regions of stock Julia have windows
without this form, so their end must stop all threads and read all stacks: 27 µs in the median with one thread.

**A search during a block** starts as today and marks from the same places. When it moves a value, the new place is in a page of the same arena.

**The result of a program is that of stock Julia,** where `run_in_arena` and `make_beside` only call their block. The copy of the result can not be seen: when no write broke the rule, nothing else holds the values of the arena. When
one did, nothing is copied.

### 10.5 What comes from the regions of stock Julia, and what does not

| In the regions of stock Julia | In an open arena |
|---|---|
| a value can refer to an older one | the same |
| the new block of an array that grows lies where the array lies | the same |
| `@in_region_of container` | `make_beside(container)` |
| a write that breaks the rule hands the region to the ordinary collector | the same, at the end of the block |
| regions form a chain or a tree, up to 63 | blocks in each other |
| a check at each write, in each function | a check only where the compiler can not show the rule, and only in code that a block reaches |
| a build without the checks, for a program that is trusted | no such switch (P14) |
| a window opens and closes at two places, and the end reads the stacks | one block, and no read of the stack |
| many threads can use one region | one task |

**Beside the other parts of this plan:**

- **The early release in form C** is dropped. It needs no word in the program, but a proof for each value, which reaches 50 % of the bytes in the probe. An open arena needs one word, and a value without a proof costs a check and not
  its early end.
- **A closed arena** is for data that moves between tasks and that no search stops. An open arena is for one piece of work of one task.
- **The divided check** gives each part of the check a process of its own, and the memory of a process goes back at its end. So it has the effect of an open arena for the time of the check. What remains for the open arenas is the
  memory of all processes together.

### 10.6 What the probe must answer

**The answers are in [section 9.9](#99-the-probe-of-the-open-arenas).** The probe answered questions 1 to 4 and 6. Question 5 stays open, because the divided check is not on `main`.

1. How many bytes of a `set` with 2,300 and with 9,200 functions become free at the end of their question, for each kind of question?
2. Which writes break the rule, and how many places of the compiler must use `make_beside`? By a search in the text, only `Question.gl`, `TextTable.gl` and the files of the store write into the tables of the program.
3. How many of the writes that run in a block can the summary of today show?
4. Which questions make too little garbage for a block? In the measurements of the regions, a unit with almost no garbage became slower: 64 ms in place of 28 ms for one program.
5. What is left of the gain when the divided check runs in 16 processes?
6. What do the facts for P14 cost? With the summary of each method, a compile of the compiler needs 3.7 times the instructions ([section 9.7](#97-the-probe-again-on-the-main-of-2026-12-24)). So the probe must show how many writes get no check from
   cheaper facts, such as those of one method alone.
