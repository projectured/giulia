# A part of a program runs without a search

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with the proposals P1 to P11. Step 1, the probe, is in work. The design is in
> [memory without a search](../../documentation/design/memory-without-a-search.md).

## 1. The goal

Today a value becomes free only in a search, and a search stops the whole program. The owner gave two goals on 2026-12-22: a part of a program that never
pauses, and less memory because values become free earlier than at the next search.

This plan answers one question:

**Can a program say that a part of it never waits for a search, and can each program use less memory, while a program that wants neither stays as it is?**

| Goal | What this plan gives | Step |
|---|---|---|
| less memory | values become free at the end of a call, without a word in the program | 1, 2 |
| data that no search stops | an arena: memory of its own, which one task at a time enters | 3 |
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

## 3. How difficult it is

| Part | Difficulty | Why |
|---|---|---|
| the early release, whole calls | medium | The summary of each method already follows the values. The machine gets one new function. A wrong release breaks memory, but the tests for the search find it: they fill free memory with a pattern and check each value after a call. |
| the early release, single values | large | All values that a method makes are one object of the summary today. Each place needs one of its own. |
| the arenas | medium | The code of a program already takes memory from the room of the machine, so it stays the same. The doors, the search of one arena and the threads are new. |
| the wrappers | the largest | The compiler gets a new kind of check: which name can still be used after a move, and which loan is still in use. Values of equal size need a new way to take and give memory. |
| the two restrictions | small | Two lines in the table of words, when the restrictions and the parts above exist. |

**The longest part is not the work, but the wait.** The arenas and the wrappers need functions as values, type parameters, tasks and threads, which are open steps of other
plans (section 5).

**A comparison from the history of this repository:** the first three parts of the search, with the pages, the marks and the moves, were committed between 11:20 and 13:25 on
2026-12-18, and the whole step was done on the next day. The commits of steps 1 to 3 of the facts lie between 20:43 on 2026-12-20 and 11:49 on 2026-12-21. The assistant expects that each of
steps 2 to 4 here is larger than one of these steps, and step 4 the most.

## 4. The early release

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

- [ ] **Step 1: the probe.** It changes no compiler and needs nothing. Three parts:
  1. *What dies early.* For each value of a run, the call after whose end nothing reaches it. This gives the most that each of the forms A, B and C can free. The programs are the compiler that
     checks itself, the programs of the group `programs` of [run-measures.jl](../../test/run-measures.jl), and the test files.
  2. *What the compiler can show.* The same for the calls that the summary of today, and one with an object for each place, can prove.
  3. *What a release costs,* in a C program: forms A and C beside a search with limits of 256, 64 and 16 MB.

  *Done when* section 9 has the numbers and a proposal of one form, or the proposal to leave step 2 out.
- [ ] **Step 2: the early release** in the chosen form. Form A needs step 1. The forms B and C also need steps 7 and 8 of [the facts](the-summary-of-a-method-holds-its-facts.md). Three parts:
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

## 6. The proof and the measures

**The proof.** Four things must hold for 10,000 random programs:

1. a program gives the same result with and without the early release, and with a search after each 100 new values;
2. each program gives the result of stock Julia, in which the new words are plain structs, functions and locks;
3. free memory has a pattern, and no run reads it;
4. at the end of a run without a search, the live values and the values in use by the machine are the same.

**The measures.** The limits are proposals of the assistant.

| | Measure | Limit |
|---|---|---|
| 1 | the bytes that the chosen form can free early, of all bytes that the compiler takes when it checks itself | at least one half. With less, the plan stops for the owner before step 2. |
| 2 | the largest memory of the same run | at least 30 % less than today |
| 3 | the time of the same run | at most 2 % more |
| 4 | an edit in a program of 10,000 functions, in instructions | no more than the step of [the guard](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) |
| 5 | enter and leave a free arena without arguments | 30 ns |
| 6 | make an `Owned` value of 64 bytes, move it into an array, take it out and release it | 20 ns |
| 7 | the longest of 20 million events in the program of step 6, beside a thread that starts searches | at most two times the longest one of a loop that takes no memory, on the same processor |
| 8 | a program without the new words: its machine code after steps 3 to 5 | equal |

## 7. Not in this plan

- **Data that many tasks read** without a lock. It needs a type of array that can not change.
- **An arena in another arena.**
- **A change in place** of a value that has only one place, and a call that the compiler evaluates. Facts 4 and 11 allow both, and each one is a plan of its own.
- **A search with more than one thread,** and a quick search that looks mostly at new data.
- **A bound for the time of a function.** This is fact 7.
- **The partitions of a simulation.** They are a library on top of the arenas.

## 8. Risks

- **The gain of step 2 is small.** Many functions give a new value back or change an argument, so form A frees little. This is the reason for the probe and for measure 1.
- **The compiler refuses correct programs.** Steps 4 and 5 stand on what it can show. The probe of [the restrictions](a-function-keeps-a-set-of-restrictions.md#14-the-results-of-the-probe) found that it could not
  show for 32 of 50 methods that they end. The same can occur for loans.
- **An edit reaches more functions.** Whether a method releases depends on all that it calls. Measure 4 counts it.
- **A wrong release breaks memory,** and only sometimes. The pattern in free memory and the check after each call find most of these faults. No level of safety skips a proof.
- **The library.** Functions such as `map` and `sort` must work with the wrappers, or say with an error why they do not.
- **A copy of the process.** An instance and a holder copy their process. The first write to each page is then slow, also in an arena. A request of an agent must wait for the end of a block that keeps `never_waits`.

## 9. The results of the probe

Step 1 writes this section.
