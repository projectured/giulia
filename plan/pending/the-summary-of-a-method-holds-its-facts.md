# The summary of a method holds its facts

> **Status (2026-12-20):** written on the owner's direction of 2026-12-19, after step 4 of
> [a method says what it requires and provides](../done/a-method-says-what-it-requires-and-provides.md). Approved by the owner on 2026-12-20
> ("approve the facts plan"). Steps 1 to 6 are on `main` since 2026-12-22 (25f4db7b), steps 7 to 9 since
> 2026-12-23, and step 10 since 2026-12-24 (333bbd99), with the word of the owner for the land and for each worse record of more than 2 %. Step 11 moved to another plan, so only step 12 is open. The plan adds no fact to the list of the owner. The decisions that section 2 marks as proposals are the
> assistant's, and the owner approved them with the plan.

## 1. The goal

The owner, 2026-12-19: "New: facts about a method, beyond conditions. [...] After step 4, write a new plan in plan/pending/. It adds the facts below
to the summary of each method that step 4 makes for the writes. For each fact: The compiler computes it where it can, and gives "unknown" where it
can not. An agent can declare it. Level 2 checks the declaration when the program runs, and stage 4 proves it. It is data in the store, and the
text form comes last."

The facts, and what each one gives, in the words of the owner:

| | Fact | What it gives |
|---|---|---|
| 1 | Terminates, or can run without end. A declared measure gets smaller at each call, like `decreases` in Dafny. | A condition can only call a method that terminates. |
| 2 | Reads only, or which arguments and fields it writes. | Step 4 makes this for conditions. Here it becomes a general fact, for safe edits and speed. |
| 3 | Which faults it can give, or none. | A caller then knows that it can not stop, and later that it gives no exception. |
| 4 | The same result each time: no time, no random number, and no C function with state. | Safe reuse of results and compile-time evaluation. |
| 5 | No effect outside the program: no files, processes, sockets or output. | Tests that are deterministic and replay. |
| 6 | Does not allocate, or keeps no reference to an argument. | Values can then stay in the stack, and the garbage collector does less work. |
| 7 | Bounds: a bound for the stack depth, the time or the memory. | A limit for a key press, and for an executable. |
| 8 | No shared state. | It is safe in a background task. |
| 9 | An invariant of a struct: a fact that each value of the type keeps, for example `count <= length(items)`. | The first step toward dependent types. |
| 10 | The reach of an edit: a new body can change the facts of each caller. | The plan must show how the store finds this, and must not repeat the fault "the stop misses a new cycle". |
| 11 | A fresh result: the method gives a new object, with no other reference to it. | With fact 6 for each callee, the caller can free the object at the end of its scope, put it in the stack, reuse its memory, or change it in place. |

"A wrong fact here corrupts memory. So this fact is computed or proved, never only declared, and level 0 does not skip it. Give each fact its own
step, with the order by value and cost. Ask me before you add a fact that is not in this list."

## 2. What is decided

| Decision | Source |
|---|---|
| The eleven facts, what each one gives, and no fact more without a question | the owner, 2026-12-19 |
| The compiler computes a fact where it can, and gives "unknown" where it can not | the owner |
| An agent can declare a fact; level 2 checks the declaration when the program runs; stage 4 proves it | the owner |
| A fact is data in the store, and the text form comes last | the owner, also for the conditions |
| A fresh result is computed or proved, never only declared, and level 0 does not skip it | the owner |
| Each fact has its own step, in the order of value and cost | the owner |
| Fact 7 gives a bound for the depth of the calls and for the memory, and no bound for the time ([section 24](#24-step-10-the-design)) | the owner, 2026-12-24 |
| The cycles of calls are data of their own, and the facts of a cycle come from the local facts of its methods and from the facts of the cycles that it calls ([section 14](#14-the-results-of-step-1)). This replaces the rule "a summary never comes from another summary" of [decision 105](../../documentation/design/architecture-decisions.md#105-a-condition-only-reads-and-the-summary-of-a-method-says-what-the-method-can-change), which the owner gave on 2026-12-19 for step 4 | the owner, 2026-12-20, after the measure of step 1 |
| **P1.** One solution gives all facts of a method, and one small question for each fact gives its part (section 4) | proposal |
| **P2.** A fact is yes, no or unknown. A no and an unknown name their cause: the method and its step (section 4) | proposal |
| **P3.** A declaration is a part `declares` of the thing of a method, as `requires` and `provides` are (section 5) | proposal |
| **P4.** The local facts of a method hold its declarations, so a summary reads them as any other local fact (section 5) | proposal |
| **P5.** A declaration counts only where the compiler gives "unknown". A computed "no" against a declared "yes" is an error of the method (section 5) | proposal |
| **P6.** Fact 6 feeds the memory uses of fact 11, so a wrong fact 6 corrupts memory too. For these uses, fact 6 is computed or proved, never only declared, as fact 11 (section 8) | proposal, which is a question for the owner |
| **P7.** This plan builds each fact with its declaration, its check and its text, and the use of the owner when the use is a rule of the compiler or a report. A use that changes the machine code, such as a value in the stack or a call evaluated by the compiler, gets a plan of its own (section 9) | proposal |

## 3. An example

```julia
function count_items(list::List)                     # the summary of count_items(List):
    total = 0                                         #   1 terminates: yes, a `for` over an array that no step changes
    for item in list.items                            #   2 writes: nothing
        total = total + 1                             #   3 faults: none
    end                                               #   4 same result each time: yes
    return total                                      #   5 effect outside of the program: none
end                                                   #   6 allocates: no; keeps a reference to `list`: no
                                                      #   7 bounds: 1 call deep; time and memory unknown, because the length is unknown
                                                      #   8 shared state: none
                                                      #  11 fresh result: no result that can hold an object
function walk(node::Node, depth::Int)::Int
    declares(terminates, decreases = depth)           # a declaration, which step 2 gives to fact 1
    if depth == 0
        return 0
    end
    return walk(node.children[1], depth - 1) + 1      # 1 terminates: unknown by the compiler, yes by the declaration;
end                                                   #   level 2 checks that `depth` gets smaller at each call and stays >= 0
```

`walk` calls itself, so the compiler can not see an end. Its declaration gives the measure `depth`. A condition can call `walk`, because the fact
is yes by the declaration. At level 2 a run that breaks the measure ends with a fault that names `walk` and its declaration.

## 4. A fact in the store

- **The summary of step 4 holds the facts.** The answer of `ASK_SUMMARY` gets one field for each fact. The summary of a method in no cycle of calls
  comes from its local facts and from the summary of each method that it calls. The summaries of the methods of a cycle of calls come from one
  solution of the cycle. One solution gives all facts, so the local facts of a method are read one time for all facts.
- **One question for each fact.** A small question for each fact reads the summary and gives its part, such as `ASK_TERMINATES` for fact 1. A
  reader of a fact reads this question. So a new summary in which only fact 6 changed reaches only the readers of fact 6.
- **Three values.** A fact is `yes`, `no` or `unknown`. A `no` names a cause: the method and the step, such as "`write_line(String)` calls
  `ccall((:write, LIBC))`". An `unknown` names its cause too, such as "a `while` without a measure" or "a call that selects its method when the program
  runs". A fact with data has it: the arguments and the fields of fact 2, the kinds of faults of fact 3, the bounds of fact 7.
- **The objects of step 4 stay.** An argument and its parts are two objects, and the objects that a method made are one object. Step 8 decides if
  fact 11 needs an object for each place that makes a value.
- **The facts are in the store** as answers, as the summary of step 4 is. `explain <branch> <method> --facts` shows the facts of a method, with
  the cause of each `no` and `unknown`. The summary names the step of the method itself, and `explain` follows the calls from there.

## 5. A declaration

- **The part `declares`.** A method has a part `declares` beside `requires` and `provides` ([decision 103](../../documentation/design/architecture-decisions.md#103-the-conditions-of-a-method-are-two-parts-of-its-thing)).
  It holds the declared facts, each with its data: the measure of fact 1, the arguments of fact 2, the bounds of fact 7. It names an argument by its
  place, as a condition does. So a new name of an argument changes only the content. The store gets a new form, and the seed is made again.
- **The local facts hold the declarations.** A summary reads a declaration as any other local fact of a method. So a new declaration reaches the
  same summaries as a new body, and a declared fact needs no way of its own. Step 1 builds the way: a declaration is in the tree that the local
  facts read. The field of a declared fact comes with the first fact that takes a declaration ([section 15](#15-step-1-the-design-in-the-work),
  part 5).
- **A declaration counts only where the compiler gives `unknown`.** A computed `yes` makes the declaration redundant, and the compiler says so. A
  computed `no` against a declared `yes` is an error of the method, with the cause of the `no`.
- **Fact 11 has no declaration**, as the owner decided. Section 8 proposes the same for the memory uses of fact 6.
- **The text form** is a statement at the start of the body, after the conditions, such as `declares(terminates, decreases = depth)`. Step 1
  builds the statement, and no fact takes a declaration then ([decision 121](../../documentation/design/architecture-decisions.md#121-a-method-declares-a-fact-with-a-statement-and-its-declarations-are-a-third-side-part-of-its-thing)).
  Each later step gives its fact a declaration. Stock Julia runs a method without its `declares`. A step that checks a declaration at level 2
  gives stock Julia the same check, so the comparison with stock Julia stays.

## 6. The checks at level 2, and the proofs of stage 4

- **Level 2** checks each declaration that counts when the program runs. Each step says how. A broken declaration ends the run with a fault, as a
  broken condition does ([decision 104](../../documentation/design/architecture-decisions.md#104-a-broken-condition-is-data-until-something-shows-it)):
  the fault is data, and the server writes the reason with the names of now.
- **Level 1 and level 0** do not check a declaration. They trust it, as they trust a condition. Fact 11 is never declared, so no level trusts a
  declaration of it.
- **The levels** come from step 5 of the conditions plan. So a step of this plan that checks at level 2 starts after that step.
- **Stage 4** proves a fact. This plan has no proof. Each step names what a proof must show, so that stage 4 can start from the facts.

## 7. The reach of an edit (fact 10)

The store finds the facts that an edit changes with the questions of step 4 and the cycles of calls as data
([section 15](#15-step-1-the-design-in-the-work), part 3):

```
the body of m ──> ASK_BODY(m) ──> ASK_CALLS(m) ──> ASK_CYCLES ──> ASK_CYCLE(each method) ──┐
the body of m ──> ASK_LOCAL_FACTS(m) ──────────────────────────────────────────────────────┼──> ASK_SUMMARY(m) ──> ASK_SUMMARY(each caller of m)
the part declares of m ──────┘                                                             │         └──> ASK_TERMINATES, ASK_WRITES, ... ──> their readers
                                              ASK_CYCLE_FACTS(the cycle of m) <────────────┘
```

1. A new body or a new declaration gives `m` new local facts. An equal answer stops the way.
2. The summary of `m` solves again. When `m` is in a cycle of calls, the facts of the cycle solve again, and each member reads its part. An equal
   summary stops the way.
3. Each summary that read a changed summary solves again: that of each caller of `m`, then of the callers of a caller whose summary changed.
4. A new call gives `m` a new answer `ASK_CALLS`, and the cycles of the program are found again. The answer `ASK_CYCLE` changes only for a method
   whose cycle changed, so only the summaries of these methods solve again.
5. Each question of a fact that read a changed summary gives its part again. An equal part stops the way, so a reader of fact 1 does not see a
   change of fact 6.
6. The readers of a changed fact get their answer again: the check of a condition, and later the code that uses the fact.

**Why no cycle is missed.** A summary reads only the summaries of methods outside of its cycle. These questions can form no cycle, because a cycle
of them is a cycle of calls, and its methods are then one cycle in the data. The calls and the local facts read no fact. An edit that makes a new
cycle of calls changes the data of the cycles first, and each method of the new cycle reads this data, so its facts solve again. When the data of
the cycles is wrong, the question system finds the circle of summaries, and each summary of the circle is `unknown`. Fact 1 and fact 7 read the
cycles as data. The fault "the stop misses a new cycle" came from a stop that found the cycles while it computed.

**The test.** Step 1 adds each fact to the random comparison of the questions, as step 4 added the summary, with random edits that make and break
cycles of calls. Each step adds its fact to this comparison.

## 8. The facts

Each fact below says how the compiler computes it, when it gives `unknown`, the declaration, the check at level 2, what a proof of stage 4 must
show, and the use that this plan builds.

**Fact 1: terminates.** A method terminates when each loop ends and each call ends. A `for` over a range ends. A `for` over an array ends when no step
in the reach of the body changes this array, which fact 2 says. A `while` and a cycle of calls are `unknown`, unless each method of the cycle declares
a measure. A callee that is `no` or `unknown` makes its caller the same.
*Declaration:* a measure, an expression of the arguments that gives an `Int`, for a method in a cycle or for a `while`. *Level 2:* at each call in the
cycle, and at each pass of the `while`, the measure is at least 0 and smaller than before. *Proof:* the measure gets smaller on each path.
*Use:* the rule that a condition can only call a method that terminates. This rule refuses conditions that the compiler accepts today: a condition
that calls a method with a `while` needs a declaration.

**Fact 2: writes.** The arguments and their parts that the method can change, from step 4, and the fields that it can change, as pairs of a struct and
a field. A field comes from the steps of an assignment to a field. `unknown` comes from a call that selects its method when the program runs.
*Declaration:* the arguments and the fields that the method can change. *Level 2:* a hash of the values that the declaration keeps, before and after
the call. *Proof:* no path changes another value. *Use:* `explain` shows the writes, and fact 1, fact 8 and fact 9 read them.

**Fact 3: faults.** The kinds of faults that the reach can give: an index outside of an array, `pop!` of an empty array, a division by 0, `error`, a
broken condition of a callee, a full stack, full memory, and a C function. Most methods with an index can give a fault until stage 4 proves the index.
*Declaration:* "no fault", or the kinds that remain. *Level 2:* a fault inside the call of a method that declares no fault of its kind gets a reason
that names the declaration. *Proof:* each fault site of the reach can not occur. *Use:* `explain` shows the faults. The use "no exception" comes with
the exceptions of [the program gets its memory back](the-program-gets-its-memory-back.md).

**Fact 4: the same result each time.** The result and the changes depend only on the values of the arguments. A C function without the pure
declaration of [decision 9](../../documentation/design/architecture-decisions.md#9-a-library-is-a-definition), and `objectid` of a value that can change,
make it `no`. *Declaration:* yes, for a call that selects its method when the program runs. *Level 2:* the run ends at the first step of the call that can give another
result (the owner, 2026-12-22, [section 19](#19-step-5-the-design-in-the-work)). *Proof:* no path reaches a source of another result. *Use:* a call that the
compiler evaluates, which gets a plan of its own. The store does not use this fact for a kept result: the record of the run decides that, as today. The fact is `unknown`
behind each call that selects its method, and it is a `no` for a test that reads a file, but the results of both can be kept
([decision 62](../../documentation/design/architecture-decisions.md#62-a-file-that-a-test-reads-is-an-input-of-its-result)).

**Fact 5: no effect outside of the program.** A C function without the pure declaration is an effect: files, processes, sockets and output all go
through C. `GC.gc`, `fix_address!` and `free_address!` change the memory of the run, not the world outside, so they are no effect of fact 5. The rule
of a condition still refuses them. *Declaration:* none, for a call that selects its method when the program runs. *Level 2:* during the call, a call of
a C function without the pure declaration ends the run with a reason that names the declaration. *Proof:* no path reaches such a C function.
*Use:* the test rule of [decision 61](../../documentation/design/architecture-decisions.md#61-each-test-is-deterministic): a test with an effect fails
before it runs, unless it declares the outside.

**Fact 6: allocation and references.** A method allocates when a step in its reach makes a value: an array, a struct that can change, `copy`, or a
`push!` that grows an array. It keeps a reference to an argument when an object of the argument can be held after the call by another argument or by
the result, which the summary of step 4 says. *Declaration:* see P6. *Level 2:* the region of the call makes no value for "does not allocate". *Proof:*
no path makes a value, or keeps an object. *Use:* fact 11 reads it. **P6:** the memory uses of fact 11 need fact 6 of each callee, and a wrong fact 6
then corrupts memory as a wrong fact 11 does. So for these uses, fact 6 is computed or proved, never only declared. A declared fact 6 counts only for
`explain` and for fact 7.

**Fact 7: bounds.** The depth of the calls, when the reach has no cycle, is the longest way through the calls. The bytes of the stack come later from
the machine code. A bound of time or memory needs a bound for each loop, so most methods are `unknown`. *Declaration:* bounds of time, memory and depth.
*Level 2:* a clock, the memory of the region and a count of calls, checked at the end of the call. *Proof:* a bound for each loop and each cycle.
*Use:* `explain` shows the bounds; a limit for a request of an instance and for the stack of an executable get plans of their own.
**Changed on 2026-12-24:** there is no bound of time ([section 24](#24-step-10-the-design)).

**Fact 8: no shared state.** Giulia has no global value that can change, so a method shares state only through its arguments and through C. A method
has no shared state when fact 2 says that it changes no argument, and no C function with state is in its reach. The tasks of
[a program has tasks, files and processes](a-program-has-tasks-files-and-processes.md) add the values that two tasks hold. *Declaration:* yes.
*Level 2:* the check of fact 2, and the check of fact 5 for C. *Proof:* no path changes a value that another task holds. *Use:* the start of a
background task warns about a method with shared state. **Moved on 2026-12-24:** this fact is a part of step 5 of the plan for tasks (step 11 of section 9).

**Fact 9: an invariant of a struct.** A struct declares an invariant, such as `count <= length(items)`. It is a part of the thing of the struct, as
the conditions are parts of a method. The compiler finds each method that can break it: each method that makes a value of the struct, and each method
whose fact 2 changes a field of it. *Level 2:* the invariant holds after each such method, for its result and for each argument of the struct.
*Proof:* each such method keeps it. *Use:* a condition can use the invariant of an argument.

**Fact 11: a fresh result.** The result of a method is fresh when it is only an object that the method made, and no other object holds it after the
call: no argument, and no other object that the method made and that an argument or the result holds. Fact 6 of each callee says that the callee keeps
no reference to it. With one object for all values that a method made, a method that makes two arrays and puts one into the other is `unknown`. Step 8
measures how often, and decides if a value needs an object for each place that makes it. *Declaration:* none. *Level 0* computes it too. *Proof:* no
path keeps another reference. *Use:* `explain` shows it. The stack, the free at the end of a scope, the reuse of memory and the change in place get a
plan of their own, with the garbage collector of [the program gets its memory back](the-program-gets-its-memory-back.md).

## 9. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. Each step after step 1 has the same
parts: the field of the fact in the summary, its question, the computation with `unknown`, the declaration of the fact in the statement
`declares`, the check at level 2, and the use. The order follows value and cost: a fact that step 4 almost has comes first, and a fact that needs another
plan comes last.

- [x] **Step 1: the frame, and fact 10.** *Done 2026-12-20, and on `main` since 2026-12-21 (8ff44b4), with the six parts of
  [section 15](#15-step-1-the-design-in-the-work).* The summary holds facts with three values and causes; the questions of the facts; the part `declares` in the
  store, with its merge and the new form of the store; the local facts hold the declarations; `explain` shows the facts; the random comparison of the
  questions compares each fact. No fact yet but the writes of step 4. **Started 2026-12-20:** the measure of section 10 came first, with the results
  in [section 14](#14-the-results-of-step-1). Measure 1 did not hold, and the owner decided that the facts of a cycle of calls come from the facts
  of the cycles that it calls.
  *Done when* the random comparison gives no difference after 500 edits that make and break cycles, and an edit of a body reaches only the facts of
  the methods that reach it, in a test such as the one of step 4.
- [x] **Step 2: fact 5, no effect outside of the program.** *Done 2026-12-21 on the branch `facts`, with the four parts of
  [section 16](#16-step-2-the-design-in-the-work).* Step 4 almost has it. Value: deterministic tests.
  *Done when* a test with an effect fails before it runs, unless it declares the outside, and level 2 ends a call of a declared method that reaches C.
- [x] **Step 3: fact 2, writes.** *Done 2026-12-21 on the branch `facts`, with the four parts of
  [section 17](#17-step-3-the-design-in-the-work).* Step 4 has the arguments; the fields are new. Value: safe edits, and facts 1, 8 and 9 need
  it. Measure 3 does not hold for this fact, and part 4 has a proposal of another limit.
  *Done when* each form of a write gives its argument or its field, and level 2 finds a write that the declaration does not have.
- [x] **Step 4: fact 1, terminates.** *Done 2026-12-22 on the branch `facts`, with the four parts of
  [section 18](#18-step-4-the-design-in-the-work).* The measure of a `while` is a part of its own, and it is done too. Measure 3 does not hold for this
  fact, and part 4 has a proposal of another limit. Value: a condition can not run without end. Cost: the cycles and the loops, and the check of a measure.
  *Done when* a condition that calls a method with a `while` or a cycle without a measure gets an error, and level 2 ends a run whose measure does not
  get smaller.
- [x] **Step 5: fact 4, the same result each time.** *Done 2026-12-22 on the branch `facts`, with the four parts of
  [section 19](#19-step-5-the-design-in-the-work).* Value: a call that the compiler evaluates. Cost: small, after facts 2 and 5.
  *Done when* `explain` shows the fact, the rule for a kept result did not change, and level 2 ends the call of a declared method that reaches another result.
- [x] **Step 6: fact 3, faults.** *Done 2026-12-22 on the branch `facts`, with the four parts of
  [section 20](#20-step-6-the-design-in-the-work).* The kinds of faults are types of exceptions. Measure 3 does not hold for the smallest method. Value: grows with stage 4. Cost: each fault site.
  *Done when* each kind of fault has a test, and level 2 names the declaration of a method that gave a fault that it declared away.
- [x] **Step 7: fact 6, allocation and references.** *Done 2026-12-23, on `main`, with the four parts of
  [section 21](#21-step-7-the-design-in-the-work).* Value: fact 11 needs it. Cost: small, from the summary of step 4.
  *Done when* each form that makes a value gives "allocates", and each way to keep an object gives "keeps a reference".
- [x] **Step 8: fact 11, a fresh result.** *Done 2026-12-23, on `main`, in [section 22](#22-step-8-the-design-in-the-work).* Value: the memory plans need it. Cost: the objects of made values.
  *Done when* the fact is exact for the methods of the compiler that make and give back an array or a struct, as `copy` does, and a count says how
  many methods are `unknown` because their made values are one object.
- [x] **Step 9: fact 9, an invariant of a struct.** *Done 2026-12-23, on `main`, in [section 23](#23-step-9-the-design-in-the-work).* Value: the first step toward dependent types. Cost: a new part of a struct, and its checks.
  *Done when* level 2 ends the first method that breaks an invariant, and the compiler names each method that can break it.
- [x] **Step 10: fact 7, bounds.** *Done 2026-12-24, on `main`, in [section 24](#24-step-10-the-design).* Value: limits for a request and for an executable. Cost: bounds of loops are mostly unknown.
  *Done when* the depth of the calls is exact for each method without a cycle, and level 2 ends a call that passes a declared bound.
- **Step 11: fact 8, no shared state: moved on 2026-12-24** into step 5 of [a program has tasks, files and processes](a-program-has-tasks-files-and-processes.md), with the word of the owner. All tasks run on one thread until
  that step, and `@spawn` and the atomic values come there. So the fact has little use before, and its rules need the atomic values.
- [ ] **Step 12: the proof and the measures.** Section 10, with a report in this plan.

## 10. The proof and the measures

**The proof.** The random comparison of the questions with all facts; random programs with declarations, run at level 2 and compared with stock
Julia, whose `declares` checks the same; and for fact 11, the comparison `memory` with each fresh result in a test that changes it after the call.

**The measures.** The limits are proposals of the assistant. Step 4 of the conditions plan measured the summary of each of the 942 functions of the
compiler: 2.5 to 2.9 s and 1.6 GB of the memory of the compiler, against 0.43 to 0.58 s and 1.0 GB for one check of the program.

| | Measure | Limit |
|---|---|---|
| 1 | the facts of each method of the compiler, against one check of the program | 3 times the time and 2 times the memory |
| 2 | an edit of one body of the compiler: the summaries that solve again | only those of the methods that reach it |
| 3 | a call of a method with a declaration at level 2, against level 0 | 2 times |
| 4 | the machine code of a program without declarations | equal to the code before this plan, but at level 2 the code of a test and of a C function without the pure declaration, which has the check of step 2 |

Measure 1 did not hold before step 1: the facts took 7 times the time of one check, because each summary solved each method that it reaches. With
the cycles of calls as data it holds: 0.35 times the time and 0.28 times the memory ([section 14](#the-measure-with-the-cycles-as-data)).

## 11. What changes in the system

- **The compiler** gets the facts in the summary, a question for each fact, the part `declares`, the checks at level 2, and the rule of fact 1 for a
  condition.
- **The store** gets the part `declares` and a new form. The seed is made again.
- **The run process** gets the faults of a broken declaration, and the checks of facts 1, 2, 4, 5, 6 and 7 at level 2.
- **The commands:** `explain <branch> <method> --facts` shows the facts. `list` and `compare` show the part `declares`.
- **The documents** get a decision for each proposal of section 2 and for each fact, and the questions of the facts in
  [questions.md](../../documentation/package/compiler/questions.md).

## 12. Not in this plan

- The proofs of stage 4.
- A value in the stack, the free at the end of a scope, the reuse of memory and the change in place (fact 11), and the call evaluated by the
  compiler (fact 4). Each gets a plan of its own when its fact exists.
- A fact that is not in the list of the owner.
- Facts for a call that selects its method when the program runs: such a call gives `unknown` until
  [a call selects its method when the program runs](a-call-selects-its-method-when-the-program-runs.md) says which methods it can reach.

## 13. Risks

- **The cost of all summaries** (measure 1). Today only a condition asks a summary. A use in the machine code asks the summary of each callee. Step 1
  measured this first, and made the summaries of all methods of the compiler cost 0.35 times one check. Each fact adds work to each solution, so
  step 12 measures again.
- **A wrong fact 11 or fact 6 corrupts memory.** So both are computed for their memory uses, and their uses get plans of their own with the comparison
  `memory`.
- **The rule of fact 1 refuses conditions that pass today.** A condition that calls a method with a `while` needs a declaration. Step 4 counts these
  conditions in the programs of the tests before it lands.
- **A fact with many `unknown` gives little.** Fact 3 and fact 7 are mostly `unknown` until stage 4. Their steps come late for this reason.

## 14. The results of step 1

### The measure before the frame

The probe [fact-costs.jl](../../probe/fact-costs.jl) measures the summaries of all functions of the compiler, with the machine code of the compiler on
its own source: 1,597 definitions, of which 1,120 are functions. Each run has 3 rounds, each with a new program. The run with less work on the
machine gave these medians; a second run with other jobs on the machine gave 0.585 s, 0.153 s and 4.614 s.

| Part | Time, median and range | Memory of the compiler |
|---|---|---|
| one check of each definition, which `update_program!` does | 0.383 s, 0.373 to 0.394 s | 1.03 GB |
| the local facts of each function | 0.099 s, 0.096 to 0.100 s | 0.27 GB |
| the summary of each function, after its local facts | 2.569 s, 2.457 to 2.575 s | 1.22 GB |

**Measure 1 does not hold.** The facts of each method take 7.0 times the time of one check, and 8.1 times in the second run, against the limit of 3
times. The memory is 1.45 times that of one check, against the limit of 2 times, so it holds. The facts of the other steps add work to each solution,
so the time grows from here.

**What makes the cost.** The compiler in Julia counted the work of the same summaries:

| Count | Value |
|---|---|
| methods; cycles of calls, of which the largest has 233 methods | 1,120; 45 |
| methods that a summary reaches: median, largest, sum over all summaries | 12; 991; 233,552 |
| rounds of a summary: median, largest | 2; 6 |
| solutions of a method, for all summaries | 1,157,526 |
| the same, when each summary solves the cycles in its reach one after the other, the called ones first | 532,353 |
| the same, when the cycles of the whole program are solved one time, the called ones first | 2,245 |
| for an edit of the local facts of one method: the solutions of the summaries that read them, median and largest | 1,030,000; 1,155,704 |

Each summary solves each method that it reaches, so the cycle of 233 methods is solved again in the summary of each method above it: 233,552
methods read and 1,157,526 solutions for 1,120 summaries. Each of the three orders gives the same summary for each method, which the probe checks.

**No change inside the summary of each reach makes measure 1 hold.** The order by cycles halves the solutions, but each summary still reads the local
facts of its whole reach, 233,552 reads in all, and the reads alone are a large part of the 2.6 s. Only a solution that serves many summaries makes
the work small, and that needs one of two new things:

1. **One solution of the whole program.** A new input lists the methods of the program. One question reads it and the local facts of each method,
   and solves the cycles of calls one time, the called ones first. The facts of a method are its part of this answer, which a small question for
   each method gives. No summary reads another summary, so decision 105 holds. The work: 1,120 reads and 2,245 solutions, against 233,552 and
   1,157,526 now. An edit that changes the local facts of a method solves the whole program again: 2,245 solutions, against a median of 1,030,000
   now. Measure 2 then reads "only the facts of the methods that reach it change", because each edit solves the whole program. The new things are a
   question about the whole program and the input with the list of the methods.
2. **A summary for each cycle of calls, from the summaries of the cycles that it calls.** An edit solves only the cycles that reach it. This breaks
   "never from another summary" of decision 105, which is a decision of the owner, and the cycle of a method needs either a walk of its whole reach or
   a question about the whole program, as in way 1.

**The decision of the owner, 2026-12-20.** The assistant first proposed way 1, because it keeps decision 105. The owner then asked: "ignore my
previous decisions for a moment, what is the more correct and more future proof and more efficient way, which combines best with other features?"
The answer of the assistant was way 2 made complete, and the owner approved it ("yes"):

- **The cycles of calls are data.** One question reads only the call lists of the methods, and gives the cycles. It runs again only when a call list
  changes, and its answer changes only when a cycle changes.
- **The facts of a cycle** come from the local facts of its members and from the facts of the methods that it calls outside of the cycle. A cycle is
  solved inside one question, the called cycles first. This is the order "one time" of the probe: 2,245 solutions for all summaries, with the same
  summary as now for each of the 1,120 methods.
- **Why no cycle is missed:** the questions between cycles can form no cycle, because a cycle of them would be one cycle of calls. An edit that
  makes a new cycle changes the data of the cycles first, and each method of the new cycle reads this data, so its facts are solved again.
- **Why this way:** an edit solves only its own cycle again, and a caller computes again only when the facts of a method that it calls change. This
  is the principle of stage 3 of the conditions: a caller depends on the facts of a method, and not on its body. Facts 1 and 7 need the cycles as
  data. Measure 2 holds as section 10 has it. LLVM finds the same kinds of facts in the same order, one cycle of calls at a time.
- **Rejected:** way 1, one solution of the whole program, which solves the whole program after each edit of local facts and keeps a new answer for
  the whole program each time, so two branches share none of it. **Rejected:** a question system that finds the cycles while it computes, which is
  the design of the fault "the stop misses a new cycle" and does not give the cycles as data.
- **The cost:** the question of the cycles is about the whole program, so it needs a new input that lists the methods. Decision 105 gets a new
  decision in its place, and sections 4 and 7 of this plan change with the design of step 1.

### The circle of the questions, and the decision of the owner

The cycles of the whole program need the checked body of each method. A checked body needs the result type of each method that it calls, and for a
method without a written result type this is the answer `ASK_FUNCTION` of that method. This answer also holds the errors of the rule "a condition
only reads", which needs facts, and the facts need the cycles. So the questions waited for each other for each program in which a method without a
written result type has a condition that calls a method. Before, this circle needed a real cycle of calls through a condition.

**The decision of the owner, 2026-12-20 ("yes" to way A):** two layers. A new answer for the body of a method holds its types, its calls, the errors
of its body and its code, with no rule that needs facts. A result type comes from this answer. The answer about a method stays the one place for all
its errors: it takes the answer of the body and adds the errors of the rules that need facts. **Rejected:** a rule of the language that a method with
a condition or a declaration needs a written result type, which limits programs, and which each later rule that needs facts must keep.

### The measure with the cycles as data

The same probe ran on `main` (`2bb1785`) and on the branch with part 3, two times each, one after the other, with other jobs on the machine. Each
run has 3 rounds, each with a new program. The source of the compiler on the branch has 1,143 functions, 22 more than on `main`.

| Part | `main`: time, the medians of the two runs | The branch: time | `main`: memory | The branch: memory |
|---|---|---|---|---|
| one check of each definition | 0.408 s, 0.398 s | 0.431 s, 0.446 s | 1.03 GB | 1.08 GB |
| the local facts of each function | 0.110 s, 0.103 s | 0.121 s, 0.128 s | 0.27 GB | 0.28 GB |
| the summary of each function, after its local facts | 2.677 s, 2.765 s | 0.026 s, 0.027 s | 1.23 GB | 0.024 GB |

**Measure 1 holds.** The facts of each method take 0.34 to 0.35 times the time of one check, against the limit of 3 times, and 0.28 times its
memory, against the limit of 2 times. The summaries take 0.026 s, about 100 times less than before. The compiler solves 2,305 methods for the
1,143 summaries, which is the count "one time" of the probe.

**The answers are the same.** The probe compares each summary and the cycles of the compiler with its own solution, which solves the whole reach of
each method as the summary before did. No summary and no cycle differs: 1,143 summaries, 46 cycles, of which the largest has 242 methods.

**The cost for a check.** One check of each definition takes 6 to 12 % more time on the branch in these two pairs of runs, and 5 % more memory. The
load of the machine moves a run by about 3 %. Three things make the cost:

- The source of the compiler is 2 % larger.
- A method with a condition checks its body one more time in `ASK_FUNCTION`, and each function has one question more (part 2). A run of the commit
  of part 2 in the same load gave a check of 0.425 to 0.427 s, about 5 % above `main`.
- The cycles: `ASK_ALL_METHODS`, and one more record of the changed methods in `update_program!`. A check asks no `ASK_CALLS` and no `ASK_CYCLES`:
  these are computed only when a question asks for a fact.

**One slow function in the local facts is no fault.** The local facts of one function took 16 ms in one measure. A profile showed the cause: the
table of the answers grew at that moment, and it puts each text into the new table.

### The measures with the facts and their causes

The probe ran two times on the branch with part 4, where the source of the compiler has 1,155 functions.

**Measure 1 holds as before.** One check of each definition takes 0.414 s and 0.419 s, the local facts of each function 0.121 s and 0.119 s, and
the summary of each function 0.027 s in both runs. So the facts take 0.35 times the time of one check. Their memory is 0.28 GB and 0.026 GB
against 1.09 GB for the check, which is 0.29 times. A value and a cause for each fact add no time that the probe can see.

**Measure 2 holds.** The test "an edit of a body of the compiler computes only the summaries of the methods that reach it" gives one method of
the compiler an effect outside of the program, and asks the summary of each method again. Each summary with a new computation belongs to a method
that reaches the edited one. A trial with six methods gave these counts:

| The method with the edit | Methods that reach it | Summaries with a new computation | Of them, from methods that do not reach it | Cycles solved again | Time |
|---|---|---|---|---|---|
| `has_object(Int, Int)` | 290 | 290 | 0 | 3 | 0.048 s |
| `get_object_bit(Int)` | 286 | 250 | 0 | 1 | 0.014 s |
| `append_byte!(Vector{UInt8}, Int)` | 596 | 581 | 0 | 17 | 0.019 s |
| `get_text(TextTable, Int)` | 602 | 542 | 0 | 20 | 0.029 s |
| `is_same_summary(Summary, Summary)` | 281 | 245 | 0 | 1 | 0.012 s |
| `compute_summary(Program, Int)` | 280 | 244 | 0 | 1 | 0.014 s |

A summary of a method that reaches the edit has no new computation when each summary that it reads stayed, as for a method that had an effect
before. The first text again gives no new computation: each answer of the first program is known. The times are those of the compiler in Julia.

### The cost of an edit, and its correction

**The fault.** The measures of steps 1 to 3 counted one check of the compiler, and no edit of a large program in a server. The exact measures of
[the plan of the measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) found the cost on 2026-12-22, after the land of step 3:
with 10,000 functions, some edits cost up to 52 times as many instructions as before. The owner, 2026-12-22: "yes, fix the cost first, then finish
part 4". The correction is on a branch of its own from `main`, so that it can land without step 4.

Instructions, with 10,000 functions. The first column has the records of the measures, and the second one the second merge in their plan. The
last one is an exact run on 2026-12-22 of the branch with `main` at c075e9b and with the branch of the measures, so it contains part 1 of the
exceptions too:

| Measure | Before the facts | `main` at 87a3c8f | With the correction |
|---|---|---|---|
| an edit that no test reaches | 32.2 million | 1,666 million | 35.2 million |
| from the edit to its results, all others reach `wrap` | 89.3 million | 1,744 million | 63.8 million |
| from a failed test to its report, all others reach `wrap` | 44.9 million | 226 million | 44.8 million |
| from a failed test to its report, no other reaches `wrap` | 48.2 million | 226 million | 48.1 million |
| from an edit of an older program to its results, 1 edit by others | 761 million | 2,102 million | 436 million |
| `set --whole` after a change of one function | 1,214 million | 2,897 million | 1,220 million |
| `load` into an empty store | 28,102 million | 40,242 million | 34,666 million |
| the compiler as a file compiles its source | 5,221 million | 6,285 million | 6,981 million |
| a store after an edit of 10,000 functions and 20 edits, in bytes | 47,570,837 | 55,477,525 | 56,129,119 |

The compiler as a file needs 6,771 million with `main` at c075e9b, so the exceptions gave 486 million of the last column, and the correction 210
million: its source has more functions.

**The causes and the corrections.** All of them are proposals of the assistant.

| Cause | Correction |
|---|---|
| Since step 2, each test asks the summary of each method that it reaches. So each edit that changes a call computes the cycles, which read one answer for each method. `ask` and `set_answer!` looked through all reads for each read: the square of the count of the methods. | A question has a mark, a number that a computation or a walk gives to it. `add_read!` and `set_answer!` ask the mark and look through no list. |
| The comparison of a record started again at its first read after each missing answer. | An open question keeps the place in the record (`OpenQuestion`), and the comparison continues there. |
| An edit of a method takes the method away and puts it back, so each edit made and sorted the list of all methods again. | A method that went and came back in one edit does not count. |
| `ASK_CYCLES` had a record with one read for each method, which each such edit wrote into the store and read again. | The methods are in 256 groups. `ASK_CYCLES` reads the calls of each group ([decision 118](../../documentation/design/architecture-decisions.md#118-the-cycles-of-calls-are-data-and-a-summary-reads-the-summaries-of-the-methods-that-its-method-calls)). |
| Each method reads the cycles, so the marks of an edit reached each method of the program. An edit of an older program read all of these questions from the store. | An update answers one layer of questions after the other, and the marks of a layer start at the changed answers ([decision 6](../../documentation/design/architecture-decisions.md#6-after-an-edit-mark-first-and-then-go-up)). |
| The code of each method reads the setting `safety level` since step 2. The first answer to a setting in a process loaded all its readers from the store. | The first answer to a setting is no change, so it loads no reader. |
| After each edit, the holder looked at each question of the program to give new texts their numbers. This cost is older than the facts. | The holder looks only at the questions that got an answer since the last time (`unnumbered`). |
| Each computed answer copied and named the marks of 2,200 functions of the compiler, byte by byte. The facts add four answers for each method. | A copy of an array gives the room for the marks, and the name of the last set of functions of each kind of question stays. |
| A build read the tree of each function three times to find its conditions and its declarations. | It reads the tree one time. |

**What stays:**

- **The first `load` or `set` of a program** computes the facts of each method that a test reaches: four more answers for each method with their
  records. This is the design of [section 15](#15-step-1-the-design-in-the-work), and it makes the store larger too.
- **The build of the compiler and its files** grew with its source, which has more functions and more checks than before step 1.
- **An edit that changes a call takes 8.4 MB of new values,** against 0.33 MB before the facts, because it computes the cycles again. An edit that
  keeps the calls takes as much as before. The count of the instructions of a request does not show this. A search for free memory starts after
  256 MB of new values, and the count of the bytes goes on in each copy of a holder. So a search comes after about 32 such edits, and before the
  facts after about 800.
- **A read pays for a search in some states of the holder.** `list main position` takes 141 MB. In 200 states, one after each edit, it cost 1,937
  million instructions in 95 and about 400 million more in the other 105. The version before the facts has the same two costs, but its holder
  needs 340 edits to come to the first state that pays. So the share of these states did not change, and the time between them did. A holder that
  searches after its answer to an edit would take this cost from the reads. This is an idea, and not in this plan.

**Checked:** all 41 test files pass with 28,706 checks and 97.6 % of the budget. Each of the six comparisons ran 8 rounds without a difference, and
4 more after the merge with part 1 of the closures: `questions` with 5,815,770 answers in the 8 rounds, `servers`, `store`, `conditions`,
`executables` and `builds`. A copy of the server with one more check found no question that keeps an old number, and found the fault that was put
into it. The second clone of the compiler gives the same seed. New tests in `QuestionTest.jl` count how many times a computation looks at a read,
and which groups and cycles an edit computes.

**The memory of two test files.** `QuestionTest` and `ExplanationTest` went over the limit of 3,500 MB after the merge, by at most 50 MB, and on
`main` they were 12 and 100 MB below it. The memory of the questions had room for two times the first check, and the first check of the compiler
grows with its source. So the questions start again after fewer edits now ([julia-package.md](../../documentation/package/julia/julia-package.md)),
and `QuestionTest` makes one program with the whole compiler and not two. The two files need 2,574 and 3,052 MB.

## 15. Step 1: the design in the work

The design below is **a proposal** of the assistant, inside the decisions of section 14. Step 1 has six parts, each with a commit of its own.

**Part 1: the measure.** Done: see [section 14](#14-the-results-of-step-1).

**Part 2: the layer of the body.** Done 2026-12-20, with [decision 117](../../documentation/design/architecture-decisions.md#117-the-answer-about-a-method-has-two-layers-the-check-of-its-body-and-the-rules-that-need-facts).

- `ASK_BODY` is a new question: the answer that `ASK_FUNCTION` gave before the rule of the conditions, from the check of the body and the code.
- `ASK_FUNCTION` of a method without a condition is the text of `ASK_BODY`. For a method with a condition, it checks the body again with the
  checker, runs the rules that need facts, and gives the answer of the body, or an answer with the errors of these rules and without code.
- The result type of a method without a written result type reads `ASK_BODY`. So do the questions that wait for each other when functions call
  each other without a result type: their circle is one of `ASK_BODY` and `ASK_RESULT_TYPE`.
- **What changes for a program:** a method whose only error comes from a rule that needs facts has a known result type. So its callers get their
  whole check, and are no more only blocked.
- **What the work found:**
  - A condition that reaches its own method through a method with a written result type gets the error of the rule. Before, the questions saw a
    circle there, and the method got the error "calls itself and has no written result type". A circle of types without a written result type
    stays that error. The test "a condition only reads" in `CheckerTest.jl` has the three cases.
  - The definition of a method with keywords has two answers too: its `ASK_BODY` asks `ASK_BODY` of the slot of its body, and its `ASK_FUNCTION`
    has the answer of `ASK_FUNCTION` of that slot when a rule finds an error there.
  - The questions that wait for each other in a circle of types are of the kind `ASK_BODY`, so `answer_circle!` takes the slots of these.
  - The callers of a method are the readers of the kind `ASK_BODY` (`list_callers` in `server/ShowAnswer.gl`).
  - The tests that count the functions that the compiler checked again count `ASK_BODY`. A change of a function of the compiler that gives each
    body the same answer computes no `ASK_FUNCTION` again.
  - `ASK_FUNCTION` of a method with a condition checks the body one more time, because the rule needs the types of the nodes of a condition. The
    source of the compiler has 46 such methods of 1,123. The local facts of all functions, which check each body one time, take 0.10 s, so the
    cost is small. The time of a check of the compiler is measured again with measure 1 in part 3.
  - `main` moved to `84cadab` in the work, with the fix of the made slots, and is merged into the branch.
- **Checked:** the 39 test files pass (70,657 checks). 8 rounds of each of 19 random comparisons give no difference, except `servers` and `store` at
  the seed 1003, which is the known difference of `main`. `reader` and `printer` did not run, because they read no answer of the compiler.

**Part 3: the cycles of calls, and the facts of a cycle.** Done 2026-12-20, with the decisions
[118](../../documentation/design/architecture-decisions.md#118-the-cycles-of-calls-are-data-and-a-summary-reads-the-summaries-of-the-methods-that-its-method-calls)
and [119](../../documentation/design/architecture-decisions.md#119-a-computation-names-each-answer-that-it-needs-when-the-names-do-not-come-from-the-answers).
[Section 14](#the-measure-with-the-cycles-as-data) has the measure.

- **The input `ASK_ALL_METHODS`** has the slots of the methods of the program, one in each line, in the order of their texts. Its name is the fixed
  name `module`, as that of each question about the whole program. `set_definition!` writes down a slot where a method came or went, and
  `update_program!` gives the input its new text one time, so the load of a program does not write the list again for each method.
- **`ASK_CALLS`** gives the calls of a function from its `ASK_BODY`: the called slots that have a body of their own. Its answer changes only when
  a call comes or goes. The calls come from the check of the body and not from the local facts, so a program pays the local facts only for the
  methods whose facts something asks. They hold the calls in a condition too, which are calls of a run at level 1 or 2.
- **`ASK_CYCLES`** reads `ASK_ALL_METHODS` and the calls of each method, and gives the cycles of calls: each set of methods that reach each other,
  and each method that calls itself. A search without recursion finds them, so a long chain of calls needs no deep stack. A method that is in no
  cycle is not in the answer, so the answer changes only when a cycle comes, grows, gets smaller or goes.
- **`ASK_CYCLE`** gives the cycle of one method from `ASK_CYCLES`: its members, or nothing. An equal answer stops the way, so a new cycle reaches
  only its own methods.
- **`ASK_CYCLE_FACTS`** has the name of the first member of a cycle. It reads the local facts of each member and the summary of each method that a
  member calls outside of the cycle, solves the members in rounds until no summary changes, and gives the summary of each member.
- **`ASK_SUMMARY`** of a method in no cycle reads its local facts and the summary of each method that it calls, and solves one time. For a method
  in a cycle, it is its part of `ASK_CYCLE_FACTS`.
- **No question waits for itself:** a summary reads only summaries of methods outside of its cycle, and these can not reach it. The local facts and
  the calls read no fact. When the data of the cycles is wrong, the question system finds the circle, and the summary is `unknown`.
- **What the work changed in this design:**
  - **A slot without a definition is a method of the cycles.** A method of default values and a slot with keywords have a body that the compiler
    makes, and such a slot can stand in a cycle: `repeat_walk(values)` calls `default repeat_walk(Vector{Int})`, which calls the method. The first
    design put the calls of such a slot into the calls of the method that reaches it. But the summary of the slot then reads the summary of the
    method, which waits for the slot. So `ASK_CYCLES` walks these slots too, and they are members of a cycle as each other method.
  - **`ask_each`, and no forced order.** The first design let `update_program!` find `ASK_CALLS` of each changed slot before a question asks for
    the cycles, because a computation started again one time for each missing answer: 1,141 starts with up to 650,000 small steps each for the
    cycles of the compiler. The facts of a cycle have the same problem, with the local facts of each member and the summary of each method
    outside. Now a computation gives the loop each question that it needs in one start (decision 119). So no place needs an order of its own, and
    `ASK_CALLS` is computed only when a question asks for the cycles.
  - **The order of a long list of texts.** `sort_texts!` moved each text past each text before it. The list of all methods of the compiler made
    630,000 comparisons at its first load. A list of more than 16 texts is now sorted by merges of its sorted parts.
  - **The facts of a cycle that went away** get an empty answer, because the questions compute each reader of a changed answer again. No summary
    reads it.
  - **A fault that the random comparison `store` found:** 7 of 8 rounds had a list of all methods with only a part of the methods. A server with
    other settings is another compiler. It checks a stored program again, and writes a new set of answers from the things of the program. The
    list of all methods is about the whole program, so no thing holds it, and the new set had no list. The next edit then made a list of only
    the methods that it changed. Now such a check gives the list from the things of the program, so a store from a compiler without the list
    gets it too. `collect` keeps the newest answer of each question, so it keeps the list. The test "a check by another compiler keeps the list
    of all methods of the program" in `NewServerTest.jl` fails without the fix.
  - **A fault that the start of a clone found**, after the fix above gave a clone the whole list: "the index 1 is outside, the number of
    elements is 0". The seed in git is a compiler before the two layers, and in its records a result type read the answer about a method. The
    comparison of a record asked its questions in their order, and the versions of the functions of the compiler were the last one. So the new
    server asked the answer about a method for a result type. That answer asked the facts, the facts asked the cycles, and the cycles asked
    the result type: a circle that the program does not have. The answer about a method and the summary gave an empty text in a circle, and a
    reader of that text failed. Two fixes: the comparison of a record looks at the versions of the functions of the compiler first, so a record
    of other functions asks none of its questions; and each answer from a circle is a text that its readers can read. The store of the clone
    then has no answer from a circle. Two tests in `QuestionTest.jl` fail without the fixes.
- **Not tested:** the circle of summaries when the data of the cycles is wrong. No program makes it while the calls of `ASK_CALLS` hold each call
  of the local facts, and the probe shows that they do for the compiler.
- **A limit:** `ASK_CYCLES` read one answer for each method, and the question system looked through the reads of a computation for each new read.
  So one computation of the cycles cost the square of the number of methods in small steps: 650,000 for the compiler. A server with 10,000
  functions paid for this at each edit, and [the correction of the cost](#the-cost-of-an-edit-and-its-correction) put the methods into groups. A
  program of 100,000 methods needs the cycles inside each group too, and a question for the cycles between the groups. The answers `ASK_CYCLE`
  and all above them stay as they are then.
- **Checked:** the 39 test files pass (70,666 checks). 8 rounds of each of 19 random comparisons give no difference, except `servers` and `store`
  at the seed 1003, which is the known difference of `main`. The probe on the last code of the part, with 1,144 functions: no summary and no
  cycle differs from its own solution.

**Part 4: the facts in the summary.** Done 2026-12-20, with
[decision 120](../../documentation/design/architecture-decisions.md#120-a-fact-of-a-method-is-yes-no-or-unknown-and-its-summary-names-the-step-of-the-method-that-is-the-cause),
which is a proposal. A fact has the values yes, no and unknown, with the cause of a no and of an unknown; one question for each fact gives its
part of the summary; `explain` shows the facts of a method. The only facts are those of step 4 of the conditions: the writes and the effect
outside.

- **Two facts:** "reads only", which is no when the method can change an object of an argument, and "no effect outside of the program". The
  summary keeps the objects that step 4 of the conditions gave it, because a caller needs them for its own solution.
- **The cause is a step of the method itself.** The summary of a method names the first of its own steps that made a fact no or unknown: a
  write, an effect, or a call of a method whose summary has this value. `explain` follows the calls to the method whose own step is the cause,
  and shows the whole way with the line of each step. *Why not the last method of the way in each summary:* each summary above then changes when
  the cause moves in a method far below, and the way between is lost.
- **An unknown without a step** is about the method itself: it has an error, or the compiler can not check it because another definition has an
  error. `explain` finds which one, and names the definition with the error.
- **One question for each fact** gives the value and the data of the fact, without the cause: `ASK_READS_ONLY` with the objects that change,
  and `ASK_NO_OUTSIDE_EFFECT`. So a reader of a fact computes again only when the value or the data changes, and not when a step moves.
- **The command is `explain <branch> <method> --facts`.** The name of a test is the name of a method, and `explain <branch> <test>` says why the
  test does not pass. So the facts have an option of their own, and the two answers do not mix. The name can be a method, a function, which gives
  each of its methods, or a struct, which gives the methods that make it. Only the server in the language has the command.
- **The line of a step** is the line in the text that an agent reads, as the line of an error is. The compiler gives the node of the step and the
  definition whose text has the node (`find_code_definition`), and the server finds the line.
- **The room of the kinds:** the store has room for 31 kinds of questions, and these two are the kinds 28 and 29. Part 5 makes the room larger
  with the new form of the store, because the eleven facts need more.
- **What the work changed:** `Summary` has the lists `values` and `causes` in place of the flag of the effect. A solution keeps the first step
  that changes an object of an argument, the first step with an effect, and the first call of a method about which nothing is known.
  `make_body_facts` gives the local facts with the node of each step, and `find_cause_step` reads one step of them for a person.
  [FactsAnswer.gl](../../server/FactsAnswer.gl) is the command. The probe compares the values of the summaries between its orders, and counts
  the causes that differ.
- **A limit:** a step in code that the compiler makes has no line: the code of a method with keywords for a call without them, and a method of
  default values. The entry names the method and what the step does.
- **Not tested:** the text of an unknown from a circle of questions, "the questions about it wait for each other". No program that I tried gives
  such a circle for a summary, because the cycles of calls are data.
- **The cost:** the summaries of the 1,155 methods of the compiler need 0.027 s with the causes, as in part 3, and 25.8 MB in place of 24 MB. The
  probe gets another step as the cause for 81 methods, each of them in a cycle of calls, and the same values for each method.
- **Checked:** the 39 test files pass (70,711 checks). 8 rounds of each of 19 random comparisons give no difference, except `servers` and `store`
  at the seed 1003, which is the known difference of `main`. The probe on the code of the part, with 1,155 functions: no value of a summary and
  no cycle differs from its own solution.

**Part 5: the part `declares`.** Done 2026-12-20, with [decision 121](../../documentation/design/architecture-decisions.md#121-a-method-declares-a-fact-with-a-statement-and-its-declarations-are-a-third-side-part-of-its-thing),
which is my proposal.

- **The statement** `declares(<fact>)` or `declares(<fact>, <name> = <value>, ...)` stands at the start of the body, after each condition. The
  reader checks its place and its values. `declares` is a fixed name, as `requires` and `provides` are.
- **No fact takes a declaration.** The checker gives each declaration an error, and it checks each value as an expression. So a deleted thing
  in a value is an error of the method.
- **The part.** `requires`, `provides` and `declares` are the side parts of a method. The binder takes the `declares` statements out of the tree,
  and the join puts them back after the conditions. A use in a declaration is a use of the method. The name of a fact and the name of a value
  are no things.
- **The merge** treats the part as it treats a condition part: a new body and a new declaration come together, two new declarations conflict,
  and a delete against a new declaration is a conflict of the content.
- **The store** has the form 105. The key of `contents` has the column `declares`, and the number of a stored question has room for 63 kinds in
  place of 31. The seed is made again from the build of Julia, because the code of the old seed makes a store of the form 104.
- **The local facts** have no field for a declaration. A method with a declaration has an error, and nothing is known about a method with an
  error. The way exists: an edit of a declaration computes the body and the local facts of its method again, and no summary. The field comes
  with the declaration of fact 5 in step 2.
- **Stock Julia** runs a method without its `declares`.
- **Why the statement is in step 1,** against the first text of this part: without it only a test can fill the part, and the text that `show`
  gives has no place for it, so the next `set` of this text takes the part away. With it, each layer has tests with texts, and the random
  programs of eight comparisons have declarations.
- **A changed check:** the random merge test has the seed 51 in place of 50. The random programs changed with the declarations, and the run of
  the seed 50 has 19 stopped requests, where the test needs more than 20.
- **Checked:** the 39 test files pass (70,769 checks), and the clone test starts a clone with the new seed. 8 rounds of each of 21 random
  comparisons give no difference, except `reader` in 1 round, and `servers` and `store` in 2 rounds each.
- **The three differences are those of `main`** (2bb1785), which a run on a checkout of `main` shows. `reader` differs there at the same seed
  1007 with the same text, a struct with a line ` .. end`. `servers` differs there in 4 of 24 rounds, at the seeds 1003, 1009, 1015 and 1016,
  and this branch without the random declarations differs at the same four seeds. With the declarations the random programs are others, and 2
  of 24 rounds differ. Each difference of `servers` comes after a request with `--from` an older program: one server reads a name with a number
  as a struct, and the other one as a function.

**Part 6: the proof of step 1.** The random comparison of the questions compares each new question, with 500 edits that make and break cycles; the
test of the reach of an edit; and measure 1 and measure 2 again. Done 2026-12-20. The proof ran for the questions of parts 2 to 4, and again
after part 5.

- **The comparison `questions`** asks the summary and the two facts of each function, and compares each answer and each answer that it read with
  those of an empty program. One edit in five gives a function of a ring `r1` to `r5` a random body: it calls up to two functions of the ring,
  and it can change its argument and have an effect outside. So the edits make, change and break cycles of calls of functions without an
  error. The comparison counts the edits that changed the cycles, the functions in a cycle, and the facts with a no and with an unknown.
- **The reach of an edit** has two tests in [QuestionTest.jl](../../test/QuestionTest.jl): on a small program, where an edit that moves a step
  computes the facts of no caller again, and on the compiler, which is measure 2.
- **The measures** are in [section 14](#the-measures-with-the-facts-and-their-causes).
- **Checked:** 40 rounds of the comparison `questions`, which are 20,000 edits, give no difference in 25,268,351 answers. 2,610 edits changed
  the cycles of calls. Summed over the edits, the programs had 816,344 functions, of which 30,767 in a cycle, 11,202 that can change an
  argument, 43,535 with an effect outside, and 646,879 about which nothing is known. `QuestionTest` passes with 76 checks.
- **After part 5:** 8 rounds of the comparison `questions`, which are 4,000 edits, give no difference in 4,993,762 answers, and 543 edits changed
  the cycles of calls. Measure 1 holds on the 1,165 functions of the compiler: one check takes 0.432 s, the local facts 0.121 s and the
  summaries 0.026 s, which is 0.34 times, and the memory is 0.29 times. Measure 2 holds: its test passes, and `QuestionTest` has 80 checks.

## 16. Step 2: the design in the work

The design below is **a proposal** of the assistant, inside section 8. Step 2 has four parts, each with a commit of its own. Step 1 landed on
`main` as 8ff44b4 on 2026-12-21, and step 2 continues on the branch `facts`.

```julia
const LIBC = "libc.so.6"

function write_line(text::String)                    # fact 5: no, because `ccall` has an effect outside of the program
    ccall((:puts, LIBC), Int32, (Ptr{UInt8},), text)
    return nothing
end

function show_shape(shape::Shape)                    # fact 5: unknown by the compiler, because the call selects its method when
    declares(no_outside_effect)                      # the program runs; yes by the declaration
    return describe(shape)                           # at level 2, a method of `describe` that calls `write_line` ends the run
end

function test_shape()                                # a test declares `no_outside_effect` without a statement
    return show_shape(Circle(1)) == "a circle"
end

function test_output()                               # fact 5: no; without the `declares`, the test has an error and does not run
    declares(outside_effect)
    write_line("a line")
    return true
end
```

**Part 1: fact 5 is the C functions only.**

- **The problem:** the summary of step 4 has one answer "an effect outside" for five things: a C function without the pure declaration, `GC.gc`,
  `fix_address!`, `free_address!`, and `objectid` of a value that can change. Section 8 gives fact 5 only the first one. A test that calls
  `GC.gc` must run, and the rule of a condition must refuse all five as before.
- **The memory of the run is a thing that a method can change,** beside the objects of its arguments. `GC.gc`, `fix_address!`, `free_address!` and
  `objectid` of a value that can change are writes of it, so they make "reads only" a no. The summary has one flag for it. The rule of a condition stays "reads only, and no effect outside", and its
  message says "changes the memory of the run". A call that reads only can be taken away when nothing reads its result. This does not hold for
  these four functions: `objectid` gives the next number of the run at the first ask, so a later number changes without the call.
- **Rejected:** a value of its own in the summary for the four functions, which only the rule of a condition reads. It is a twelfth fact in all
  but the name, and step 3 and step 11 need the same information as a write.
- **A no is stronger than an unknown.** A method with a `ccall` and with a call about which nothing is known has the fact "no effect outside" as a
  no, because a step shows it. Before, one unknown call made each fact of the method unknown.
- **Each fact has its own unknown.** The objects of a summary (changed, given, held) stay unknown as a whole, and "reads only" is unknown with
  them, because the objects are its data. "No effect outside" is unknown only when no step makes it a no and a call of its method is unknown for
  this fact.
- **Done 2026-12-21.** The step of a C function has the slot of the function, so `explain --facts` names it: `` `ccall((:getppid, LIBC))` has an
  effect outside of the program ``. The answer `ASK_READS_ONLY` says whether the method can change the memory of the run.
- **Found, a fault of `main`:** the rule of a condition gives no error for a call about which nothing is known. A trial shows it: `f(shape::Shape)`
  with `requires(touch!(shape))` has no error, where `touch!(Shape)` calls `grow!(shape)`, which selects its method when the program runs, and
  `grow!(Box)` adds an element to a field of its argument. Step 3 decides this with fact 2.
- **Checked:** `CheckerTest`, `QuestionTest` and `NewServerTest` pass.

**Part 2: the declaration, and the rule of a test.**

- **Two words.** `declares(no_outside_effect)` says that the fact is yes, and `declares(outside_effect)` says that it is no. A method can have one
  of the two. No value follows the word.
- **The local facts hold the declaration** of each fact: none, yes or no. A method with an error has no local facts, as before.
- **A declaration counts only where the compiler gives unknown.** The summary then has the declared value, and says that it comes from the
  declaration. `explain --facts` shows "yes, by the declaration", with the cause of the unknown.
- **The rule, in `ASK_FUNCTION`:** a computed no against a declared yes is an error at the step that is the cause. A declaration that the
  compiler does not need gets a warning: a declared yes with a computed yes, and a declared no with a computed no or yes in a method that is
  no test.
- **A test declares `no_outside_effect` without a statement,** unless it has `declares(outside_effect)`. So a test with an effect has an error
  and does not run, and the edit that gives it the effect shows the error. This is the form of "fails before it runs", and
  `declares(outside_effect)` is the form of "declares the outside". It takes the place of the call `allow_outside!` that
  [decision 61](../../documentation/design/architecture-decisions.md#61-each-test-is-deterministic) proposed. The reason stands in a comment.
- **Rejected:** a test with an effect that the test run gives the outcome "failed", without an error. The test run of both servers then needs a
  second way to refuse a test, and the agent sees the fault only at the next test run.
- **Cost:** each check of a program with tests asks the summary of each method that a test reaches. Measure 1 gives the limit.
- **Done 2026-12-21,** with [decision 122](../../documentation/design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement).
  The summary has two more values for a fact, "yes by the declaration" and "no by the declaration". A value after a word, and a second `declares`
  of the fact, are errors. One rule says what a test is, for the check of the body, the local facts and the rule of a declaration.
- **Found, a limit:** a call with a value of an open type selects its method when the program runs, also when one method fits. So each method
  that makes such a call is unknown, and a declaration of the called method does not help its caller: `user(shape::Shape)` that calls
  `leaf(shape)` is unknown, also when `leaf(Shape)` declares. Each method of such a chain needs its own `declares`, until the plan of the calls
  that select says which methods a call can reach.
- **What the tests of the repository showed:** six tests in the programs of four test files have or get an effect. Each one got
  `declares(outside_effect)`. A new name that makes a method without an argument a test computes two answers again, the body and the function.
- **Checked:** `CheckerTest`, `QuestionTest`, `NewServerTest`, `ExplanationTest`, `BinderTest` and `LanguageServerTest` pass.

**Part 3: the check at level 2.** Done 2026-12-21, with
[decision 122](../../documentation/design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement).

- **A word of the machine,** `active_declaration`, holds the slot of the method whose declaration `no_outside_effect` is active, with the number
  of the fact, or 0. The code of a method that declares it, and of a test that does not declare `outside_effect`, keeps the old value at its
  start, writes its own slot, and writes the old value back at each end. The code does this when the method declares, also when the compiler
  computes a yes, because the code of a method can not read its own facts: the facts read the calls of the code.
- **The code of a C function without the pure declaration** reads the word at level 2. Each call of the function runs this code first. When the
  word is not 0, the run ends with the new fault `FAULT_DECLARES`: the slot of the method that declares, the number of the fact, and the name of
  the C function as the text. Each server writes the reason with the names of now, as for a broken condition, and an executable has it from its
  build.
- **Level 1 and level 0** have none of this code.
- **Stock Julia** has the same check from `add_condition_checks`: a scoped value holds the declaration that is active while a method that
  declares or a test runs, and each `ccall` of a function without the pure constant reads it.
- **Measure 4 changes:** at level 2, the code of a test and of a C function without the pure declaration has the check, also in a program
  without a `declares`, because each test declares. All other code, and all code at level 1 and level 0, is equal to the code before this plan.
- **Open for the exceptions:** a method that an exception leaves must write the old value back. Step 3 of
  [the program gets its memory back](the-program-gets-its-memory-back.md) gives the language `finally` and scoped values, and another session
  has this plan in work on the branch `exceptions`. So the note stands here and in decision 122, and the report of this step names it.
- **What the work changed in this design:**
  - **A traced run has two machines for each side,** one for the code that changed and one for the rest. The start of a traced call now gives
    the inner machine the word of the outer one. Without this, a test that did not change did not stop at a C function that a changed method
    calls.
  - **Each run starts with the word 0.** A run that a fault ended did not write the old value back, and an instance uses one machine for all its
    requests.
  - **The nodes of a `declares` without code do not count for the copy limit,** as those of a condition without a check. Before this, a
    `declares` changed which callers hold a copy of the method, also at the levels 1 and 0. Now a method at these levels, and each caller of it,
    has the code of the program without the `declares`.
  - **The reason ends with the name of the C function,** so an executable keeps the start of the reason from its build and adds the name that
    the run gives.
- **What the tests of the repository showed:** a test has other code at level 2 than at the levels 1 and 0. So the first test run at another
  level compiles each test again: the test "a request runs at its safety level" now names five tests more in the list `compiled` of level 1.
- **Found, a fault of `main`:** a `set` of a method with keywords and a `requires` stopped both servers with "the index 0 is outside". The join
  of a definition with its side parts read the name of each argument, and a keyword has its name in its typed name. The language has the error
  "a condition of a method with keywords is not in the language yet" for this method, but only a test without a store checked it. Now
  `split_definition` and `join_definition` read the name through `get_argument`, and an argument without a name gets no mark.
- **A limit:** a `declares` of a method with keywords has the error "a `declares` of a method with keywords is not in the language yet", as a
  condition there. The code of such a method stands in a slot of its own, and no fault of a run names this slot yet. The work that gives a
  method with keywords its conditions gives it the declaration too.
- **Checked:** all 39 test files pass, with 70,861 checks. The new tests are "a run at level 2 ends when a method that declares
  `no_outside_effect` reaches a C function" in `LanguageTest`, "a run at level 2 ends when a test or a method that declares `no_outside_effect`
  reaches a C function" and "the store keeps a side statement of a method with keywords and of a method with an argument without a name" in
  `NewServerTest`, and "an executable checks a declaration `no_outside_effect` at the safety level 2, with the names of its build" in
  `BuildTest`.

**Part 4: the proof of step 2.** The random programs of the comparisons declare the two words; the comparison `questions` compares the fact with
declarations; a test of the language runs a declared method that reaches C, in Giulia and in stock Julia; measure 3 for a call of a declared
method; a new seed; and the documents with one decision for the step. Done 2026-12-21.

- **The comparison `conditions` has declarations.** Each of its programs has a part that no edit changes: `read_parent`, which calls a C function
  without the pure declaration, and `read_first`, whose call selects its method when the program runs. About one edit in seven gives a method or
  a test another declaration, or one call more of this part at the start of its body. So a method that declares, and a test, reach the C
  function in two ways: where the compiler can not say, which the run of level 2 must end, and where the compiler finds the effect, which is an
  error. The comparison checks each test at the three levels against an empty store, at level 2 against stock Julia, and at the levels 1 and 0
  against level 2 when no condition and no declaration ends the run. Its pair of edits now also merges a new body with a changed declaration.
- **The comparison `questions` has declarations.** One body in four of a function of the ring declares `no_outside_effect`, and one in ten
  `outside_effect`. One body in four has a call that selects its method, which makes the fact unknown without an error, so the declaration
  counts. The comparison counts the methods whose declaration gives the fact its value, and
  [QuestionTest.jl](../../test/QuestionTest.jl) checks that both values come.
- **The random declarations of `BinderComparison.jl`,** which eight comparisons use, draw their word from `ends`, `no_outside_effect` and
  `outside_effect`. One of the two words in four gets a value, which is an error.
- **The test of the language** is "a run at level 2 ends when a method that declares `no_outside_effect` reaches a C function" of part 3.
- **Checked:** 8 rounds of each of the 21 random comparisons. `conditions` gives no difference in 800 edits and 16,574 outcomes of level 2: the
  run ends 1,180 times at the declaration of a method, 3,866 times at the declaration of a test, and 4,688 times at a condition. `questions`
  gives no difference in 5,280,026 answers, and a declaration gives the fact a yes 306 times and a no 56 times. 16 other kinds give no
  difference.
- **Three kinds differ, with the differences of `main`** that part 5 of step 1 names. `servers` and `store` differ in 1 round each, after a
  request with `--from` an older program: one server reads a name with a number as a struct, and the other one as a function. `reader` differs
  in 2 rounds, at the seeds 1005 and 1007, with a struct that has a line `..`. The seed 1005 is new, because the text that the comparison
  changes has one line more, the `declares(outside_effect)` of a test.
- **Measure 1 holds.** On the 1,183 functions of the compiler, one check takes 0.457 s, the local facts 0.133 s and the summaries 0.028 s,
  which is 0.35 times, and the memory is 0.29 times.
- **Measure 2 holds:** its test in `QuestionTest` passes.
- **Measure 3 holds.** [declaration-costs.jl](../../probe/declaration-costs.jl) builds a loop of calls of a method that declares
  `no_outside_effect` into executables. With a method whose call selects its method, 100,000,000 calls take 1.507 s at level 2 and 1.483 s at
  level 0, which is 1.02 times, against the limit of 2 times. The same program without the `declares` takes 1.486 s at level 2. With a method
  that only computes a number, 200,000,000 calls take 0.252 s at level 2 and 0.253 s at level 0, because LLVM takes the writes of the word
  away when the method calls nothing.
- **Measure 4 holds as part 3 changed it:** the test of the language compares the code of the levels 1 and 0 with the code of the program
  without the `declares`.
- **A new seed:** 2,131 functions and 1,672,699 bytes of code. A clone that starts from it has the same files after its second round.
- **Checked:** all 39 test files pass with the new seed, with 70,852 checks.

## 17. Step 3: the design in the work

The design below is **a proposal** of the assistant, inside section 8. Step 3 has four parts, each with a commit of its own. It continues on the
branch `facts` after step 2.

```julia
mutable struct Counter
    total::Int
    items::Vector{Int}
end

function add_item!(counter::Counter, item::Int)      # fact 2: changes `counter` by the field `Counter.total`, and the parts of `counter`
    push!(counter.items, item)
    counter.total = counter.total + item
    return nothing
end

function sum_shapes(shapes::Vector{Shape}, counter::Counter)   # unknown by the compiler, because `measure(shape)` selects its method
    declares(writes, counter)                                   # by the declaration: it can change `counter`, and it keeps `shapes`
    for shape in shapes
        add_item!(counter, measure(shape))
    end
    return counter.total
end

function get_total(counter::Counter)                 # a declaration that the compiler does not need gets a warning
    declares(reads_only)
    return counter.total
end
```

At level 2, a method of `measure` that changes its shape ends the run of `sum_shapes`, with the reason "`sum_shapes(Vector{Shape}, Counter)`
declares that it changes only `counter`, and its run changed the argument `shapes`".

**What exists.** The summary of step 4 has the objects of the arguments that a method can change: each argument, and the parts of each argument
as one object. It has the flag "changes the memory of the run", and the fact "reads only" with its cause. A write is a step `STEP_STORE`: an
assignment to a field, an assignment to an element, `push!` and `pop!`.

**Part 1: the data of fact 2.**

- **Fact 2 is the fact "reads only" with more data.** It gets no second number. A yes says that the method changes nothing. A no has the
  objects, and now the fields. Its question stays `ASK_READS_ONLY`.
- **The fields.** A step of an assignment to a field holds the struct and the field. The summary gets the list of the fields that the method can
  change in an object of an argument: from its own steps, and from each call that changes an object of an argument. A field of an object that
  the method made is no field of the summary, because no caller sees this change.
- **Two kinds of change.** An object changes by an assignment to a field, or by a write of an array: an assignment to an element, `push!`, `pop!`,
  and a C function. The summary keeps the objects of each kind. The declaration of part 2 needs this: a declared field covers only the changes
  by a field.
- **An array write gives no field.** `push!(counter.items, item)` changes the parts of `counter`, and it does not name `Counter.items`. Step 9
  decides what an invariant over an array needs.
- **A C function without the pure declaration can change each array that it gets.** Today the summary says that `read(file, buffer, count)`
  keeps `buffer`. A C function with the pure declaration changes nothing, as now.
- **`explain --facts` shows the writes:** the arguments by their names, the parts of an argument, and the fields as `Counter.total`.
- **The test of the done condition:** each form of a write gives its argument or its field.
- **Done 2026-12-21.** A step of an assignment to a field holds the text of the struct and the field, so the summary needs no table of names. The
  fields of a summary are in the order of their texts, so that two ways to the same program give the same answer. `explain --facts` shows
  `"changes": ["counter", "the parts of counter"]` and `"fields": ["Counter.total"]`, with the names of now.
- **Found:** a call that changes the parts of an argument makes the caller change the object of the argument too. The changed parts can hold
  each object that the call reaches, and the argument is one of them. This is the model of step 4: it is less exact, and never wrong.
- **Checked:** `QuestionTest` with the new test "each form of a write gives its argument or its field", `NewServerTest`, `ExplanationTest` and
  `CheckerTest` pass.

**Part 2: the declaration, and the two rules.**

- **Two words.** `declares(reads_only)` says that the method changes no argument and not the memory of the run. `declares(writes, counter,
  Shape.size)` names all that the method can change: an argument, which is its object with each part, and a field of a struct, which is this
  field in each object that the method reaches from its arguments. A method has one of the two words.
- **A `declares` takes values without a name,** after the word and before the values with a name. The form of step 1 has only values with a
  name, such as `decreases = depth`. A list of arguments has no name to give, and the faults of fact 3 are a list too.
- **Rejected:** a name for each value, such as `declares(writes, argument = counter)`, which says nothing more. **Rejected:** a path of an
  argument, such as `counter.total`. The computed fields are pairs of a struct and a field, and a path needs an object for each field of each
  argument.
- **A declaration counts where the compiler can not say.** The first design said: only where the objects are unknown. The summary then has
  the declared objects and fields as its changes. It has each argument as what the result can be or hold, which is never wrong. So the
  objects of a caller of a method that declares are known again. The work added a second case, which a line below gives.
- **The rule of a declaration.** A step that changes an object or a field that the declaration does not have is an error at this step. This
  holds for the steps that the compiler knows, also when a call of the method is unknown. A `declares` that the compiler does not need gets a
  warning.
- **The rule of a condition gets its unknown.** Before, a condition can call a method about which nothing is known, which is a fault of
  `main`. Now this call is an error, unless the method declares `reads_only` and `no_outside_effect`.
- **A limit:** a method that changes the memory of the run can declare neither word. `GC.gc`, `fix_address!`, `free_address!` and `objectid`
  behind a call that selects its method stay unknown.
- **Done 2026-12-21,** with
  [decision 123](../../documentation/design/architecture-decisions.md#123-a-method-declares-what-it-changes-and-the-declaration-counts-where-the-compiler-can-not-say).
  The local facts hold the declared objects and the declared fields. The store keeps a value without a name as each other use: an argument by
  its place, and a struct and a field by their numbers.
- **Found, and the design changed: a declaration also counts where the compiler finds more than it.** The summary of a method that declares
  lets each changed object hold each object that the call reaches, because the compiler does not know what the method puts where. The
  solution has no order of the steps, so the call then changes these objects too: a method that calls `sum_shapes(shapes, counter)`, which
  declares `writes(counter)`, gets `shapes` as a change. So the caller is known, and its changes are more than it has. The first design, "a
  declaration counts only where the objects are unknown", gave the caller no way to say less. Now the summary has the declared changes also
  where the compiler finds more changes than the declared ones, and the `declares` gets its warning only where the compiler finds no more.
- **Found, and the design changed: the rule of a declaration reads only what the steps of the method show.** With the summaries as they
  are, a method with the same `writes` as the method that it calls got an error. For the rule, a call of a method that declares changes
  what that method declares, its result is a new value, and it puts no object into another one. A call about which nothing is known changes
  nothing. The run at level 2 checks what the rule can not see. **Rejected:** to take away from the changes of a call each object that an
  argument reaches which the called method keeps. The objects that an argument reaches are those that it can reach, and not those that it
  does reach, so this takes away real changes.
- **Found, a limit of the rule of a condition:** a call with a value of an open type selects its method when the program runs, so the call
  itself is the unknown, and no declaration of a method helps. Such a condition now has an error with its own message, and the way out is a
  test with `isa` before the call. **My decision, with its blast radius:** each condition that makes such a call, or that calls a method
  which reaches one and does not declare the two facts, was accepted before and has an error now. **Rejected:** to leave the fault of
  `main`, which accepts a condition that can write. **Rejected for this step:** a check of such a condition by the run of level 2, which
  needs the code of part 3 around each condition. **For a later step:** the block `methods f(T)` has the methods that such a call can
  reach, so the call can get the facts of these methods. Section 12 puts this outside of this plan.
- **Found, a limit of the model:** the objects of a summary have no types. So a changed object can hold an object that its type can not
  hold, and a field `Counter.total` can be in an argument that reaches no `Counter`. The changes of a caller of a method that declares are
  then more than they are, and its own `declares` says less. Fact 6 says later what a call puts into its arguments.
- **A condition that calls a method which declares `writes`** has the error "a `requires` only reads, and … declares `writes`", without
  the names of the objects, because the changed objects of such a method hold each other.
- **Checked:** `CheckerTest` with the new test "a method declares what it changes", `QuestionTest` with "a declaration of what a method
  changes counts where the compiler can not say", `NewServerTest`, `BinderTest`, `PrinterTest`, `ReaderTest`, `ExplanationTest` and
  `LanguageServerTest` pass.

**Part 3: the check at level 2.** Done 2026-12-21.

- **A hash of the content.** The code of a method that declares computes a hash of each argument that the declaration keeps, at its start and
  at each end. Two different hashes end the run with the fault `FAULT_DECLARES`, the number of the fact and the place of the argument. The hash
  reads the content of each object that the argument reaches, without a field that the declaration names. It walks the objects in the order in
  which it finds them, and an object that it finds again gives its number in this order. So it needs no recursion, and a cycle of objects ends.
- **The memory of the run.** The machine gets one word `active_declaration` for each fact that has one. `GC.gc`, `fix_address!`,
  `free_address!` and `objectid` of a value that can change end the run when the word of fact 2 is not 0. Today the machine has one word, so a
  method that declares fact 2 inside a method that declares fact 5 would hide the outer declaration.
- **The code comes from the text,** as in step 2: each method that declares has it at level 2, and the levels 1 and 0 have none of it.
- **Stock Julia** has the same check from `add_condition_checks`: a hash of the content before and after, and the four functions.
- **Rejected:** a check at each write. Each assignment of the whole program then has more code at level 2, which measure 4 does not allow, and
  the check must know which objects existed before the call.
- **Cost:** the hash reads each kept value two times for each call. So the time of a call grows with the size of its arguments, and the limit
  of measure 3, 2 times, can not hold for a small method with a large argument. Part 4 measures a small and a large argument, and the report
  of the step asks the owner about the limit.
- **Built:** the entries 29 and 30 of the machine, `active_writes_declaration` and `compute_content`; `write_writes_start!` and
  `write_writes_end!` of `LlvmText.gl`; the reasons in `describe_broken_declaration`; one reason for each argument in the table of an
  executable; and the same check in `ConditionChecks.jl`.
- **The data of the fault needs no new field.** The place of a broken declaration is the number of the fact, and 256 times the place of the
  argument that the run changed. Such a fault has no text. A fault of the memory of the run has the name of the function as its text.
  ```
  `sum_shapes(Vector{Shape})` declares `reads_only`, and its run changed the argument `shapes`
  `count_all!(Action, Vector{Int}, Counter)` declares `writes`, and its run changed the argument `numbers` at a place that the declaration does not name
  `sum_shapes(Vector{Shape})` declares `reads_only`, and its run changed the memory of the run with `GC.gc`
  ```
- **Found: a declared argument and a kept argument can share an object.** The declaration lets the method change this object, so the first
  form of the hash gave a fault that was wrong. Now the machine also gets the declared arguments, and a kept argument that reaches one of
  their objects at the start has no check. **Rejected:** leave out, at the end, what the declared arguments reach then. A method that puts a
  kept object into a declared one changes this set, and gets a wrong fault. **Rejected:** keep the set of the start until the end. A search
  of the memory moves the objects, so the search must then keep the set right.
- **Found: a struct that can not change is content, and no object.** A field of an open type holds it in a box, and a method can write the same
  content in a new box. So the hash reads its fields, and not its address. The cost: the hash reads such a struct one time for each place that
  holds it.
- **Found: three limits.** The check compares the start with the end, so a `push!` and a `pop!` after it are no fault. The hash does not walk
  through a declared field, so it does not see an object that only this field reaches. And a kept argument that shares an object with a
  declared one has no check.
- **Found: the report of `explain` names the write.** The traced run already notes each write, so the first difference of the report is the
  call and the place of the write that the declaration does not have, and the end of the run is the statement `declares`.
- **Found: stock Julia wrote a union in the name of a method with a space,** as `Union{Nothing, Counter}`, and the language writes none. So
  the reason of a condition of such a method was different too. `describe_method` now writes the name as the language does.
- **Changed:** the plain reason of the run process says "called the function" for each function, because a broken declaration now also
  comes from a function of the language.
- **Checked:** "a run at level 2 ends when a method that declares what it changes writes more" in `LanguageTest`, with 24 calls against stock
  Julia, two limits of a copy, and the code of the three levels; "the number of a content reads each kind of value, and it does not depend
  on an address", with 10 calls in each of the 5 settings of the memory; the same in `NewServerTest`, with both servers, a report, an
  instance, a new name and a declared field; and an executable in `BuildTest`.

**Part 4: the proof of step 3.** The comparison `questions` compares the fields and the declarations of fact 2; the comparison `conditions`
edits declarations of fact 2 and calls that change an argument behind a call that selects its method; the random declarations draw the two
words; measure 1 and measure 3; a new seed; and the documents with one decision for the step. Done 2026-12-21.

- **The comparison `questions` has fields and declarations of fact 2.** Each function of the ring gets an array, a struct `Tally` that can
  change, and a number. A random body can assign to a field of the tally. 15 of 100 bodies declare `reads_only` and 25 declare `writes`
  with random places. 70 of 100 declarations name what the function itself changes, so the calls of the ring decide if the declaration
  counts. The comparison counts the summaries with a changed field and the declarations of each word, and
  [QuestionTest.jl](../../test/QuestionTest.jl) checks that each count comes.
- **The comparison `conditions` has declarations of fact 2.** The part of its programs that no edit changes got a struct `Tally` and a method
  `use_tally`, whose call selects its method when the program runs. The call changes the field `total` or the field `calls`, or the memory
  of the run with `objectid`, or it only reads. One edit of a declaration in five gives `use_tally` no declaration or one of four
  declarations of what it changes, 30 of 100 edits of the declarations of another method add `reads_only`, and 40 of 100 new calls at the
  start of a body are calls of `use_tally`. So the run of level 2 ends at each kind of place: a kept argument, a field that the declaration does not name, and the
  memory of the run.
- **The random declarations of `BinderComparison.jl`** draw their word from `ends`, `no_outside_effect`, `outside_effect`, `reads_only` and
  `writes`, and a `writes` gets random places: an argument, a field of a struct, and a name that is no place.
- **Found by the comparison `binder`: the shown text of a `declares` lost the number of a field.** The check of a place of part 2 kept no
  use of a field when the struct of the place has an error or went away. The text of `show` then had the plain name, and did not lead back to
  the program. `check_written_place!` now keeps the use of a field with a number that names no field here, as a field use in a body does.
  The test is in "the `declares` of a method is a part of its own" of [BinderTest.jl](../../test/BinderTest.jl).
- **Found by the comparison `queries`:** its plain walk over the texts did not know a value of a `declares` without a name. The fault was in
  the helper of the test.
- **Found by the comparison `servers`: a fault that `main` has.** A request that opens a program with another compiler, as after a start with
  other settings, writes a new check with the answers that it brings into the memory. The list of the methods of a struct was not among them,
  because a method of a struct has no thing of a function name, and no caller of the struct had read the list. A later call of a method of
  the struct then read an empty list:
  ```
  struct Couple
      first::Int
  end
  function Couple(first::Int, second::Int)
      return new(first + second)
  end
  # a start of the server with `copy limit=0`, and then an edit with a new function:
  function make_couple()
      return Couple(1, 2)        # main: "Couple has 1 fields, it gets 2 values"; now: no error
  end
  ```
  This is the difference of `servers` and `store` that the proofs of the steps 1 and 2 name as one of `main`. `find_thing_answers!` of
  [OpenProgram.gl](../../server/OpenProgram.gl) now brings the list of the methods of the name of each method. The fix has a commit of its
  own, with the test "a check by another compiler keeps the methods of a struct" in [NewServerTest.jl](../../test/NewServerTest.jl).
- **The number of a content got a fast way.** The walk reads an array whose elements are numbers, characters or pointers as one row of
  bytes, and the mix of a word is one multiplication.
- **Checked:** 8 rounds of each of the 21 random comparisons. `questions` gives no difference in 5,409,253 answers: 1,332 summaries have a
  changed field, 375 declarations `reads_only` and 432 declarations `writes` are in the bodies, and a declaration gives a fact a yes 271
  times and a no 45 times. `conditions` gives no difference in 800 edits and 13,711 outcomes of level 2: the run ends 542 times at a
  declaration of what a method changes, 288 times at the other declaration of a method, 1,459 times at the declaration of a test, and
  4,941 times at a condition. `servers` and `store` give no difference with the fix, with 45 starts of the server. 16 other kinds give
  no difference.
- **One kind differs, with a difference of `main`.** `reader` differs in 1 round: Julia reads a line `$` of a struct as a field, and the
  reader of the language refuses it with "a value is missing before `$`", as it refuses a line `..`. The server of `main` gives the same
  answer for both texts.
- **Measure 1 holds.** On the 1,208 functions of the compiler, one check takes 0.471 s, the local facts 0.140 s and the summaries 0.112 s,
  which is 0.53 times, against the limit of 3 times. The memory is 0.30 times. The summaries took 0.028 s in step 2: a summary now has its
  fields as texts, and each summary of a caller joins the fields of the methods that it calls.
- **Measure 2 holds:** its test in `QuestionTest` passes.
- **Measure 3 holds for fact 5, and does not hold for fact 2.** [declaration-costs.jl](../../probe/declaration-costs.jl) got three programs
  with a method that declares `reads_only`. The number of a content reads each kept argument two times for each call, so the cost grows
  with the size of the arguments:

  | Program | Level 2 | Level 0 | Level 2 against level 0 |
  | --- | --- | --- | --- |
  | `selects`: declares `no_outside_effect`, 100,000,000 calls | 1.507 s | 1.489 s | 1.01 times |
  | `leaf`: declares `no_outside_effect`, calls nothing, 200,000,000 calls | 0.253 s | 0.253 s | 1.0 times |
  | `reads-small`: a value of an open type and a struct with two numbers, 20,000,000 calls | 1.435 s | 0.305 s | 4.71 times |
  | `reads-first`: an array of 1,000 numbers, reads one of them, 2,000,000 calls | 4.943 s | 0.032 s | 156 times |
  | `reads-sum`: an array of 1,000 numbers, adds them all, 2,000,000 calls | 5.124 s | 0.224 s | 22.8 times |

  The check costs about 56 ns for each call with small arguments, and about 1.2 ns for each number of an array, for the two reads. **A
  proposal, not a decision of the owner:** measure 3 keeps the limit of 2 times for a fact whose check reads no argument. For fact 2 the limit
  is a cost: at most 100 ns for each call, and at most 2 ns for each 8 bytes that the kept arguments reach. The numbers above hold this
  limit. The reason: the owner decided the check as a comparison of the content, and each such check must read the content. **The other
  way,** which the proposal does not take: a mark at each write. It costs nothing for a method that only reads, and it puts code at each
  assignment of the whole program at level 2, which part 3 rejected.
- **Measure 4 holds:** the test of the language compares the code of the levels 1 and 0 with the code of the program without the
  `declares`.
- **A new seed:** 2,156 functions and 1,712,187 bytes of code. A clone that starts from it has the same files after its second round.
- **Checked:** all 39 test files pass, with 70,998 checks, and the four test files of the seed pass with the new seed.

## 18. Step 4: the design in the work

Fact 1 says that each call of a method ends. Step 4 has four parts, as the steps before it. Each point below is a proposal of the assistant,
unless it names the owner.

```julia
function count_nodes(node::Node)           # in a cycle of calls: it calls itself
    declares(ends, measure = node.depth)   # the measure is at least 0, and smaller at each call inside of a call
    count = 1
    for child in node.children             # a `for` over an array that its body does not change: it ends
        count = count + count_nodes(child)
    end
    return count
end

function find_root(numbers::Vector{Int}, place::Int)
    while numbers[place] != place          # a `while`: the compiler can not say that it ends
        place = numbers[place]
    end
    return place
end
```

- **The words** are `declares(ends, measure = <expression>)`. The example of section 5 has `terminates` and `decreases`. `ends` and `measure`
  are the plain words of this plan, and `bound` stays free for fact 7.
- **The fact has a yes and an unknown.** The compiler finds no method that never ends: it can not say that a loop has no last pass. A no can
  come later from a declaration, when a use needs it.

**Part 1: the data of fact 1.** Done 2026-12-21.

- **Two new steps of the local facts.** `STEP_FOR` is a `for` over an array: it has the value of the array, and the last step of its body.
  `STEP_WHILE` is a `while`. A `for` over a range has no step, because it ends.
- **A `for` over an array ends when no step of its body changes the array.** The steps of the body are those after the step of the loop, to
  its last step. A write of an array among them counts when it can change an object that the array can be, and so does a call whose summary
  has such a write. This reads `array_changed` of step 3. **Less exact, and never wrong:** an assignment to an element counts as a write of
  the array, and all objects that the method made are one object. So a loop over an array that the method made is unknown when its body
  puts an element into another array that the method made. Fact 11 can make this exact later. Part 1 counts these loops in the compiler.
- **Two arrays from outside of the method can be one array.** Found in the work: the first form of the rule compared only the objects, and
  each argument has an object of its own. So it said that `add_all!` ends, which is wrong for the call `add_all!(items, items)`:

  ```julia
  function add_all!(target::Vector{Int}, items::Vector{Int})
      for item in items
          push!(target, item)            # a new element of `items` at each pass, when the caller gives one array two times
      end
  end
  ```

  The rule as built (`can_change_array`): the body can change the array of the loop when both the array and a written array can be an
  object that the method made, or when both can be an object from outside of the method, which is an argument or a part of an argument. An
  array that the method made is never an object from outside, so `copy_items`, which reads an argument and fills a new array, ends. The
  facts 2 and 5 do not have this fault: a caller reads the changes of an argument of the called method as changes of the value that it
  gives, so one array for two arguments changes nothing for them.
- **A `while` is unknown,** with the `while` as the cause.
- **A call** of a method whose fact is not a yes makes the fact unknown, with the call as the cause.
- **A C function with the pure declaration ends.** A C function without it is unknown, because it can wait for the outside. **Rejected:** each
  C function is unknown. A condition could then call no method that reaches a pure C function. **Rejected:** each C function ends. A read
  of a pipe can wait without end.
- **A fault ends the run.** So a method that stops with a fault ends.
- **A method in a cycle of calls is unknown,** and the cause is its first call of a method of the cycle. As built: the summary at the start
  of the solution of a cycle says "not known to end" (`make_first_summary`), so each method of the cycle stays unknown through its call of
  another one. The solver needs no knowledge of the cycle. In `explain --facts` the way of the causes ends at this call: "calls
  step(Vector{Int}, Int), which is in the same cycle of calls".
- **The question `ASK_ENDS`** gives the value. `explain --facts` shows the fact with its cause, and the comparison `questions` compares it.
- **A limit for the tasks of the language.** The rule of a `for` reads only the steps of the body. When a body can stop and another task
  runs, that task can change the array. The plan of the tasks must then count a step that can stop as a write of each array from outside.

**The results of part 1.**

- **The compiler on its own source** ([fact-costs.jl](../../probe/fact-costs.jl), part 2): 354 of its 1,212 methods end, and 858 are not
  known to end. The first step of its own code that is the cause: a call of a method that is not known to end in 482 methods, a call in the
  same cycle of calls in 236, a `while` in 89, and a `for` in 51. The step at the end of the calls from the method: a `while` for 515
  methods, a call in a cycle for 270, and a `for` for 73. So the measure of a `while` and the measure of a cycle decide what the fact is
  worth for the compiler.
- **The loops of the compiler:** 171 `while` loops and 323 `for` loops over an array. The body can change the array in 249 of the 323: in
  129 both arrays are objects that the method made, in 93 the written array can be the same object from outside, such as another array of
  the same argument, and in 27 the two arrays are two objects from outside. So 74 loops over an array are known to end. **This is the cost
  of the objects of step 4 of the conditions plan:** an argument, its parts and the made objects are three kinds of objects, and two arrays
  of one kind are not apart. Step 8 decides if fact 11 needs an object for each place that makes a value.
- **Measure 1:** the check of each definition of the compiler takes 0.459 s, the local facts 0.137 s and the summaries 0.109 s, the median
  of 3 rounds. The facts take 0.54 times the check, as before the step. The limit is 3 times.
- **The checks:** all 39 test files pass with 71,042 checks. 8 rounds of each of the comparisons `questions`, `servers`, `store` and
  `conditions` show no difference. `questions` compared 5,592,878 answers: 29,595 summaries of a method that ends, and 139,760 of a method
  that is not known to end. A ring function of its random programs can have a `for` that reads, a `for` that fills an array, or a `while`.
  The answer of the compiler for each method of its own source is equal to the solution of the probe in three orders (`answers_differ 0`).
- **The seed** is new: 2,161 functions and 1,714,107 bytes of code. A second clone gives the same seed.

**Part 2: the measure, and the rule of a condition.** Done 2026-12-21.

- **The measure** is an expression of the arguments that gives an `Int`. It follows the rule of a condition: it only reads, it has no effect
  outside, and it ends. `ends` takes this one value, with the name `measure`.
- **The measure calls no method of the cycle of calls of its method.** The run computes the measure before it compares it. So a measure that
  calls a method of the cycle starts the same call again, and no check stops it. The error: "a measure can not call count_nodes(Int), which
  is in the cycle of calls of the method".
- **The measures count when they cut each cycle of calls.** A cycle of calls of the compiler is a set of methods that reach each other, and
  it can hold many cycles. When each cycle among the methods has a method that declares a measure, each method of the set starts as one that
  ends. A yes at the end of the solution is then a "yes by the declaration", with the first call of a method of the set as its cause. A
  method with a step of its own that is unknown stays unknown, and each method of the set with it, because each one reaches it. So a measure
  does not count for an unknown that comes from a `while`, from a `for`, or from a call of a method outside of the set: the run can not
  check these. **Changed in the work, rejected:** "each method of the set declares a measure". The largest set of the compiler has 259
  methods. With the new rule, one measure is enough for `is_even` and `is_odd`:

  ```julia
  function is_even(number::Int)::Bool
      declares(ends, measure = number)       # each cycle through `is_odd` comes back to this method
      if number == 0
          return true
      end
      return is_odd(number - 1)
  end
  ```

  `find_method_without_measure` finds a cycle without a measure: a method without a measure goes away when it calls no method that is
  left, and a walk through the methods that are left comes to one of them two times.
- **A call of a condition is a call of the method.** Found in the work: a condition added no step to the local facts, because it only
  reads. A cycle of calls through a `requires` then looked like no cycle, and both methods got a yes:

  ```julia
  function check(number::Int)::Bool
      requires(is_valid(number))             # `is_valid` calls `check`: at level 1 and 2 this is a cycle of calls
      return true
  end
  ```

  Each call of a method in a condition and in a measure is now a step of the local facts, `STEP_SIDE_CALL`, after the steps of the body. It
  changes nothing, and only the fact that the method ends reads it. A measure of `check` or of `is_valid` cuts the cycle.
- **The rule of a declaration reads only what the compiler finds.** The compiler does not show that the measure gets smaller: this is the
  proof of stage 4. A measure of a method in no cycle gets the warning "the method is in no cycle of calls, so this `declares` is not
  needed". A measure in a set whose measures do not cut each cycle gets the warning "the measure does not show that the method ends:
  first(Int) is in a cycle of calls without a measure".
- **The rule of a condition:** a condition that calls a method whose fact is not a yes has the error "a `requires` ends, and the compiler
  can not say that walk!(Vector{Int}, Int) ends". The error names the method, and `explain --facts` gives the cause. This is the use of the
  owner.

**The results of part 2.**

- **What the rule of a condition refuses.** None of the 91 conditions of the source of the compiler and of the server: each of the 15
  methods that they call ends. In the programs of the 39 test files it refuses two conditions. One calls a method of a cycle of calls that
  only reads; a measure makes it valid. The other one is the case of the open question below. In the random programs of the comparison
  `conditions` the rule takes outcomes away: 12,043 in 8 rounds, against 13,711 before. Part 4 gives these programs measures.
- **The checks:** all 39 test files pass with 71,072 checks, with a new seed of 2,172 functions and 1,723,899 bytes of code. 8 rounds of
  each of the comparisons `questions`, `servers`, `store` and `conditions` show no difference. The probe gives `answers_differ 0`, and
  measure 1 is 0.53 times the check.

**A call that selects its method when the program runs stays unknown for now: way A. The owner, 2026-12-22:** "leave run-time calls for now". The
plan of [the restrictions](a-function-keeps-a-set-of-restrictions.md) gives such a call facts in its step 2, from the declaration of the function.
The question was this. Such a call is unknown for each fact. For the
facts 2 and 5, the method with the call declares the fact, and level 2 checks it. Step 3 gave a condition this way:

```julia
function get_total(shapes::Vector{Shape}, counter::Counter)
    declares(reads_only)
    declares(no_outside_effect)
    return count_shape!(shapes[1], counter)    # the type of `shapes[1]` is open: the run selects the method
end
function use(shapes::Vector{Shape}, counter::Counter)
    requires(get_total(shapes, counter) > 0)   # valid after step 3; an error after this part: `get_total` is not known to end
    ...
end
```

No declaration of step 4 covers this: a measure counts only for a cycle, and the run can not check that the selected method ends. The ways:

- *Way A, as built:* no way out. A condition calls no method that reaches such a call. This is never wrong, and it takes the use of the two
  declarations of the steps 2 and 3 for a condition away.
- *Way B: the facts of such a call come from the methods that it can select.* The compiler makes the code of the call from this list
  already, and computes it again when a method comes or goes. The facts get exact, and the declarations of the steps 2 and 3 lose their
  main use. A new method can then give an error to a condition far from it.
- *Way C: the declarations of a method bind each more exact method.* A call with the type `Shape` reads the facts of the method that fits
  `Shape`, such as `count_shape!(shape::Shape, counter::Counter)`. Each method for a subtype must keep what this method declares, and the
  compiler checks this at the definition of the new method. So the error stands at the new method, and the run needs no check for it.

The assistant recommended way C. It stays possible later.

**Part 3: the check at level 2.** Done 2026-12-21.

- **What the run checks:** at the start of a method that declares a measure, the measure is at least 0, and it is smaller than the measure
  of the nearest call of the same method that did not end yet. So the calls of one method inside each other have a limit. Each cycle of
  calls with a declared yes has a method with this limit, and each call makes a finite number of calls, so the run ends.
- **Why the same method, and not the calling method:** the code of a method then comes from its text alone, as in the steps 2 and 3. It
  needs no knowledge of the cycle. Stock Julia makes the same check from the text. And the check also holds when a call selects its method
  when the program runs. **Rejected:** "smaller than the measure of the method that calls". The code of a call then depends on the cycle of
  its target, and two methods of a cycle with the same measure have a fault at their first call.
- **The mechanism, as built:** a record in the frame of each call of a method that declares: the slot of the method, the measure, and the
  address of the record before it. One new word of the machine has the address of the newest record. Part 4 made 64 words of it. The
  code walks from there to the nearest record of the same method (`write_measure_start!`), and each end of the method writes the old address
  back. The walk takes one step for a method that calls itself. **Rejected:** a word for each method. The code of a method has no memory of
  its own in the process. **Rejected:** a list in the machine, which needs memory that grows and a function of the machine for each call.
- **The measure runs before the conditions,** so a condition that calls a method of the cycle makes its call inside of a call with a
  measure. This is what part 2 needs for a cycle through a `requires`.
- **The fault** is `FAULT_DECLARES` with the number of the fact and one of two kinds. The reasons, the same in the run process, in an
  executable and in stock Julia:

  ```
  `count_up(Int, Int)` declares `ends`, and its measure is not smaller than the measure of the call of `count_up(Int, Int)` that it runs in
  `count_up(Int, Int)` declares `ends`, and its measure is less than 0
  ```

- **Stock Julia** keeps the measure of the nearest call of each method in a scoped value (`ACTIVE_MEASURES`, `check_measure` in
  [ConditionChecks.jl](../../src/ConditionChecks.jl)).
- **A traced run** gives the inner machine the word of the outer one, as for the two other words. `start_run` gives each run the word 0, so
  a run that a fault ended leaves no record for the next request of an instance.
- **A limit for the exceptions of the language:** a method that an exception leaves must write the old address back, as for the two other
  words. Part 4 does this.

**The results of part 3.** All 39 test files pass with 71,094 checks, with a new seed of 2,176 functions and 1,734,267 bytes of code. The
new tests: "a run at level 2 ends when the measure of a method is not smaller in a call inside of a call" in
[NewServerTest.jl](../../test/NewServerTest.jl), with both servers, a report, an instance, the levels 1 and 0, and a new name; and "an
executable checks the measure of a method at the safety level 2, with the names of its build" in [BuildTest.jl](../../test/BuildTest.jl).
8 rounds of each of the comparisons `questions`, `servers`, `store`, `conditions`, `executables` and `builds` show no difference.

**Part 4: the proof of step 4.** Done 2026-12-22, with
[decision 138](../../documentation/design/architecture-decisions.md#138-a-method-declares-that-it-ends-with-a-measure-and-a-condition-calls-only-methods-that-end).
The comparisons `questions` and `conditions` have cycles of calls with measures and loops.

- **64 words in place of one.** Measure 3 found the fault: with one word for all methods, the walk to the nearest record of the same method
  passes each call of another method with a measure. The program `ends-far` runs a method with a measure inside of 1 to 1,000 calls of another
  one, and it was 120 times slower at level 2 than at level 0. Now the methods are in 64 groups by their slots, and the machine has a word for
  each group: 1.41 times. The entries 35 to 98 of the machine are these words. **A limit:** two methods of one group still pass each other.
  **Rejected:** a word for each method, because the code of a method has no memory of its own in the process.
- **The exceptions came to `main` during the work.** A throw jumps over the ends of the methods that it leaves, and each of them would write the
  old address of its group back. So the throw takes these records away (`leave_measures` in [Machine.c](../../runtime/Machine.c)): each record that
  lies below the stack pointer of the handler is in the frame of a call that the throw leaves. A fault that a `catch` takes does the same, because
  both continue at the handler through one function. A `try` has no work for this. **Rejected:** each
  handler keeps the words of the groups, as it keeps the two words of the facts 2 and 5. Each `try` at level 2 then copies 64 words two times.
  **A limit for the tasks of the language:** the rule compares addresses of one stack, so each task needs words of its own.
- **The steps of a `catch`.** The exceptions gave the local facts the step `STEP_CATCH`. The fact `ends` does not read it: a `catch` runs one time.

**The results of part 4.**

- **The compiler on its own source,** which has more functions now: 389 of its 1,334 methods end, and 945 are not known to end. The step at the
  end of the calls from the method: a `while` for 545 methods, a call in a cycle for 316, and a `for` for 84. It has 184 `while` loops, and 355 `for`
  loops over an array, of which 82 are known to end. `answers_differ 0` in three orders.
- **Measure 1 holds:** the check of each definition of the compiler takes 0.589 s, the local facts 0.151 s and the summaries 0.157 s, the median of
  3 rounds. The facts take 0.52 times the check, against the limit of 3 times, and 0.31 times its memory, against 2.
- **Measure 3 does not hold for a small method in a cycle:**

  | Program | Level 2 | Level 0 | Level 2 against level 0 | Each call with a measure |
  | --- | --- | --- | --- | --- |
  | `ends-self`: a method that calls itself two times, 57,000,000 calls | 0.093 s | 0.039 s | 2.38 times | 0.9 ns more |
  | `ends-pair`: two methods that call each other, one with a measure, 90,000,000 calls of it | 0.162 s | 0.062 s | 2.61 times | 1.1 ns more |
  | `ends-far`: a method inside of 1 to 1,000 calls of another one, 200,000,000 calls | 0.452 s | 0.321 s | 1.41 times | 0.7 ns more |

  **A proposal, not a decision of the owner:** the limit for fact 1 is a cost, as part 4 of step 3 proposes for fact 2: at most 2 ns for each call
  of a method with a measure whose nearest call is the newest record of its group. The reason: these methods do almost no work, so each check
  is a large part of their time. The code of the levels 1 and 0 has no check.
- **The checks:** all 41 test files pass, with 28,825 checks and 97.9 % of their budget, on the merge with `main` b1cddcc, where each fault is an
  exception. 8 rounds of each of the comparisons `questions`, `conditions`, `servers`, `store`, `executables`, `builds` and `language` show no
  difference. `questions` compared 6,468,806 answers: 33,494 summaries of a method that ends, 1,961 of a method that ends by a measure, and 148,550 of a
  method that is not known to end. `conditions` compared 11,154 runs of a test, and 1,416 of them ended at a measure.
- **A changed check:** the small round of `QuestionTest` has the start number 77, and it needs 5 answers with a declared `writes` in place of 15. The random
  programs have more kinds of functions now, and no start number from 1 to 130 gave each of the 13 counts its old limit.
- **The seed** is new: 2,296 functions and 1,812,347 bytes of code. A second clone gives the same seed.

**A `while` gets a measure of its own: way B. The owner, 2026-12-22:** "yes, allow the loop measure". It is a small part of its own, and it
comes to `main` together with step 4. The question was this. Section 8 gives a `while` the measure of its method, checked at each pass. This measure
is an expression of the arguments, so it can get smaller only when the loop changes an object of an argument, such as a `pop!`. A loop that moves
a variable has no such measure. With way B, a statement at the start of the body of the `while` can read the variables:

```julia
while low < high
    declares(ends, measure = high - low)   # checked at each pass at level 2. The text is a proposal, and its design comes with the part
    middle = div(low + high, 2)
    ...
end
```

Without a measure, a `while` is unknown. A `for` over a range with a `break` ends without a measure. The "done when" of step 4 holds without this part.

**The design of the measure of a `while`.** Each point is a proposal of the assistant.

- **The text** is `declares(ends, measure = <expression>)` as the first statement of the body of a `while`. It names only `ends`, and a `while` takes one.
  A `for` takes none: one over a range has a last pass, and one over an array has the elements as its measure.
- **It is part of the content of the method,** because the loop has no thing of its own in the store. So the part `declares` of the method stays as it is,
  and a merge of the content merges the loop with its measure. **Rejected:** a statement `declares` of the method that names the loop. A loop has no
  name, and a place would change with each edit of the body.
- **The meaning:** at the start of each pass, after the condition of the `while` is true, the measure is at least 0, and it is smaller than at the start of the
  pass before. The number of the passes is then at most the first measure plus 1.
- **The rule of the measure** is that of a condition: it only reads, it has no effect outside, and it ends. It can read each variable that has a value
  at the start of the body. **It can call a method of the cycle of calls of its method,** other than the measure of a method: the run computes it inside of
  a call whose own measure is compared already. Its calls are steps of the local facts, `STEP_SIDE_CALL`.
- **The fact:** a `while` with a measure does not make the fact unknown. The method then ends "by the declaration", with this `while` as the cause.
  `explain --facts` gives `"from": "the measure of a loop"`.
- **The check at level 2 needs no word of the machine.** One loop has one frame. The frame holds the largest value that the next measure can have: at first the
  largest `Int`, and after each check the measure minus 1. So a loop inside a call of the same method has a limit of its own, and an exception
  that leaves the loop leaves nothing behind. **Rejected:** the records of the methods, because each start of a loop would write one.
- **The fault** is `FAULT_DECLARES` with the number of the fact. Its number for the kind now also names the loop: 2 times the place of the loop among those
  with a measure in the text of the method, plus the kind, and the place 0 is the measure of the method. The reasons:

  ```
  `search(Vector{Int}, Int)` declares `ends` for a `while`, and its measure `high - low` is less than 0
  `search(Vector{Int}, Int)` declares `ends` for a `while`, and its measure `high - low` is not smaller than at the pass before
  ```

- **The copy limit** does not count the nodes of the statement where it has no code, as for the statements at the start of a method. So a measure changes no
  code at the levels 0 and 1.
- **Stock Julia** makes the same check from the text ([ConditionChecks.jl](../../src/ConditionChecks.jl)).
- **Done when:** the comparisons `questions` and `conditions` have loops with a right and with a wrong measure, and 8 rounds show no difference; measure 3 has
  a program with a loop; and a condition can call a method with such a loop.

**The results of the measure of a `while`.** Built 2026-12-22 on the branch `loop-measure`, with
[decision 139](../../documentation/design/architecture-decisions.md#139-a-while-has-a-measure-of-its-own-at-the-start-of-its-body).

- **Measure 1 holds:** the check of each definition of the compiler takes 0.600 s, the local facts 0.153 s and the summaries 0.166 s, the median of 3
  rounds. The facts take 0.53 times the check, against the limit of 3 times, and 0.31 times its memory, against 2. `answers_differ 0` in three orders.
- **Measure 3:** the check at level 2 costs less than the walk of a method, because it reads only the frame.

  | Program | Level 2 | Level 0 | Level 2 against level 0 | Each pass |
  | --- | --- | --- | --- | --- |
  | `loop-search`: a binary search in 1,024 numbers, 4,000,000 calls with about 10 passes | 0.072 s | 0.043 s | 1.66 times | 0.7 ns more |
  | `loop-sum`: the sum of 1,000 numbers, 300,000 calls | 0.143 s | 0.134 s | 1.07 times | 0.03 ns more |

- **The checks:** all 43 test files pass on the merge with `main` 82d7cc2, with 29,280 checks and about 98 % of their budget. Two tests give room for the new ones.
  `LanguageTest` searched for free memory at each check of a call that fills the stack: the call reached its time limit of 10 s, and a call that
  reaches a limit is not compared, so it cost 3 % of the budget and checked nothing. `ExplanationTest` changes one of 8 functions of the compiler in place of
  one of 4.
- **The comparisons:** 8 rounds of each of `questions`, `conditions`, `servers`, `store`, `executables`, `builds`, `language` and `binder` show no difference.
  `questions` compared 6,497,936 answers, with 2,833 summaries of a method that ends by a measure, and 689 of them by the measure of a loop. `conditions` compared
  12,443 runs of a test, and 271 of them ended at the measure of a loop.
- **A limit of the check:** the run of a request does not check the loops of its own text, because a request has no slot that a fault can name.
- **Found in the work: `explain` failed for a run that ends in a method with keywords,** with "a fault in the server: the index 0 is outside". The body of such a
  method has a slot of its own, `count_named(Int; step::Int)`, and no thing of the store has this slot. Now the reader of a slot goes to the method whose text has the
  code (`find_code_thing` in [ShownText.gl](../../compiler/ShownText.gl)), and a reason names the method. An executable had no reason for such a fault, and has one
  now. **A limit:** the call shows all arguments in the order of the body, `count_named(3, 0)`, and the server in Julia shows none of them.
- **A changed check:** a function of the random programs with a declaration of an effect or of the writes has a call that selects its method in the run
  more often, 60 % in place of 25 %. Such a declaration counts only behind such a call, so the small round of `QuestionTest` reaches its limits with
  more start numbers. The round now has the start number 1. The random texts of `BinderTest` and `WholeTextTest` can have a loop with a measure, so these rounds
  have other start numbers too, and keep their limits. The round of `BinderTest` has 1,300 edits in place of 1,800, because it reaches each limit with them.
- **The seed** is new: 2,387 functions and 1,876,987 bytes of code, on the merge with `main` 82d7cc2. A second round of its build gives the same bytes.

## 19. Step 5: the design in the work

Fact 4 says that the result of a method, and what it changes in its arguments, depend only on the values of the arguments. The design below is **a proposal** of
the assistant, inside section 8. The check at level 2 in part 3 is a decision of the owner. Step 5 has four parts.

```julia
function get_key(shape::Shape)                       # fact 4: unknown by the compiler, because the call selects its method when the program runs
    declares(same_result)                            # yes by the declaration
    return compute_key(shape)
end

function compute_key(box::Box)                       # fact 4: no, because `objectid` of a value that can change gives a number of the run
    return objectid(box)                             # at level 2, `get_key(Box())` ends the run here
end
```

**Part 1: the data of fact 4.** Done 2026-12-22.

- **Two steps make the fact a no:** a C function without the pure declaration, and `objectid` of a value that can change, because its number comes from the run
  at the first ask. The other functions of the memory of the run make no other result: `GC.gc()`, `fix_address!` and `free_address!` give no value.
- **The fact is `FACT_SAME_RESULT`, with a question `ASK_SAME_RESULT` and an unknown of its own,** as fact 5 has. A step that shows a no is stronger than a call
  about which nothing is known. `explain --facts` shows the step.
- **Fact 4 is stronger than fact 5:** each method with the same result each time has no effect outside of the program, and `objectid` shows that the other
  way does not hold. When step 3 of [plan E](a-program-has-tasks-files-and-processes.md) gives the language files and a clock whose values the system records, they
  make fact 4 a no and not fact 5, and the rule above stays.

**Part 2: the declaration.** Done 2026-12-22.

- **One word,** `declares(same_result)`, without a value. It says a yes. No use needs a declared no.
- **The word gives fact 5 a yes too,** because fact 4 is stronger. So a method does not write both words. For the same reason `outside_effect` gives fact 4 a no.
  `same_result` beside `outside_effect` is an error.
- **The rule of a declaration is that of fact 5:** a computed no against the word is an error at the step that is the cause, and a computed yes gives the warning
  that the compiler does not need the word.
- **A test declares nothing about fact 4 without a statement.** Each run of a test starts with the same memory, so `objectid` gives a test the same numbers.

**Part 3: the check at level 2.** Done 2026-12-22, with
[decision 140](../../documentation/design/architecture-decisions.md#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one).

- **Rejected: a second call.** In a test, level 2 calls the method again with copies of the arguments, and compares both results and both changes. This check
  has three faults:
  - It misses a source that gives the same value two times in one run, such as the C function `getppid`, or a clock with seconds.
  - Declared methods that call each other double the time at each level: 10 of them in one chain make 1,024 calls of the last one.
  - It needs a copy and a comparison of each value with all that it holds, which the language does not have.
- **The owner, 2026-12-22: a stop at the first use.** The word `active_declaration` of the machine holds the declaration, as for fact 5. While a method that declares `same_result` runs, each step that makes the fact
  a no ends the run: a C function without the pure declaration, and `objectid` of a value that can change. The reason names the declaration and the step. So the
  check finds each source at its first use, and not only a value that differed.
- **One word is enough for both facts.** A method that declares `no_outside_effect` keeps the word of an active `same_result`, because this one is stronger. A
  method that declares `same_result` always writes its own. `objectid` reads the number of the fact in the word.
- **The cost** is that of fact 5, 1.02 times for a call of a declared method, and one load for an `objectid` of a value that can change. The code of the levels
  1 and 0 has no check. `objectid` runs in the machine, which reads the word at each level, as it does for `reads_only`.
- **What this check gives up:** the run also ends when a method uses a source and its result does not depend on it. The compiler gives such a method a no in the
  same way, so the check and the compiler have one rule.

- **What the work changed in this design:** the comparison `questions` counted functions with a no of fact 5 and an unknown of fact 4, behind a call of a method
  that declares `outside_effect`. So this word now says a no about both facts, and the comparison checks the order of the two facts for each function.
- **The solution of the facts is more general:** one way keeps the step that makes a fact a no and the call that makes it unknown, for the facts 4 and 5.

**Part 4: the proof of step 5.** The comparison `questions` compares the fact and its declaration; `conditions` has a method that declares `same_result` and
reaches `getppid` and `objectid` through a call that selects its method, against stock Julia at level 2; measure 1 and measure 3; a new seed; the documents with
one decision; and a test that the rule for a kept result did not change.

**The results of step 5.** Built 2026-12-22 on the branch `facts`, on top of `loop-measure`.

- **The comparisons:** `questions` shows no difference in 4 rounds with 3,532,710 answers: 4,510 summaries have another result, 41 have the yes from `same_result`,
  and the order of the two facts holds for each function. `conditions` shows no difference in 8 rounds with 14,663 outcomes, in Giulia at three levels and in
  stock Julia: 203 runs ended at a `same_result`.
- **A gap that is closed:** in the first 8 rounds of `conditions`, no run ended at the `no_outside_effect` of a method. This needed two random edits of one method,
  and a round has only 7 edits now. So each round starts with a declaration and a test of each method that an edit gives another declaration. In 12 rounds, 89
  runs ended at `no_outside_effect`, 35 at `same_result`, 177 at the writes, 39 at the measure of a method and 35 at that of a loop, with no difference in
  3,646 outcomes.
- **Measure 1 holds:** the check of each definition of the compiler takes 0.644 s, the local facts 0.171 s and the summaries 0.173 s, which is 0.53 times, and the
  memory is 0.31 times. `answers_differ 0` in three orders.
- **Measure 3 holds:**

  | Program | Level 2 | Level 0 | Level 2 against level 0 |
  | --- | --- | --- | --- |
  | `selects`: 100,000,000 calls of a method with `no_outside_effect`, which now looks at the word of its caller too | 1.644 s | 1.596 s | 1.03 times |
  | `same-nested`: the same calls inside of a method with `same_result` | 2.446 s | 2.314 s | 1.06 times |
  | `number`: 200,000,000 calls of `objectid` with a struct that can change, no declaration | 0.301 s | 0.303 s | 0.99 times |

- **The kept results have the same rule:** no code that decides about a kept result reads this fact.
- **Checked:** `CheckerTest`, `QuestionTest`, `LanguageTest`, `NewServerTest`, `BuildTest` and `DocumentationTest` pass, with 6,223 checks.
- **The merge with the full stack as an exception,** which came to `main` on 2026-12-22: a full stack jumps to its handler from the handler of a signal, and not
  by `jump_to_handler`, so it left the records of the measures. The next call of the method then ended the run with a wrong fault. `take_full_stack_handler` now
  takes the records away too, and a test in `LanguageTest` has this case. **A limit of the fact:** it says nothing about a full stack, as decision 140 says.
- **The budget of the test files:** with the facts, the test files needed 3.5 points of the budget more, and with the open types too they were at 107 %. So the
  tests of a measure of a method and of a loop share one server and one executable, and the test with 70 methods needs no server. The random round of
  `QuestionTest` has 50 edits in place of 100. For this, each random program of `questions` has the functions of the ring from its start, so also a short round
  has declarations of each kind.
- **The exact measures** compare the branch with the records of `main`. The compiler has 4 % more source with the steps 4 and 5 and the measure of a `while`, so
  each row about the compiler as a program is 4 to 7 % worse: its first build, its file, and the compile of its own source. The row with the fixed source of
  2bb1785 shows no change, so the compiler does not work more for the same program. One row had another cause: a build without an edit needed 14.5 % more,
  because the table of the conditions parsed the text of each method two times. It parses it one time now.
- **Found in the work of step 6, two faults of the facts since step 1:** a call of a struct that selects a method of the struct, such as `Holder(number)`, counted as a new value
  from its fields, so the facts missed all that this method does. And the value of `new(...)` counted as one that holds no object, so a write into an array that
  it holds was no write of the argument. Now the first one is a call, and the second one a new value that holds its fields.
- **Found in the work of step 6, a fault of the measures:** a caller holds a copy of a small method, and then the record of the measure lies in the frame of the caller. An
  exception that a `catch` of this caller takes did not take the record away, so the next call ended the run with a wrong fault. A method with a
  record has no copies now, which changes only the code of level 2. `LanguageTest` has this case.
- **The checks before the land** are those of step 6, because the steps 4, 5 and 6 land together.

## 20. Step 6: the design in the work

Fact 3 says which exceptions can leave a call of a method. Since 2026-12-22 each fault of a program is an exception with a type, and a `catch` takes it
([the exceptions](the-program-gets-its-memory-back.md#17-the-design-of-step-3)). So the kinds of faults of section 8 are types of exceptions. The design below is
**a proposal** of the assistant, inside section 8. It changes section 8 in one place: a full stack and full memory are no part of the fact (part 1). Step 6 has four parts.
*The four parts are done (2026-12-22), on the branch `fault-facts`.* In the language tests, each exception that ends a run must be in the list that the compiler
finds. This check found two faults of the facts since step 1, and the branch of step 4 has their correction: a call that selects a method of a struct counted as a
plain new value, and the value of `new(...)` counted as a value that holds nothing.

```julia
function get_part(values::Vector{Int}, index::Int, count::Int)     # fact 3, by the compiler: can throw `BoundsError` and `DivideError`
    return div(values[index], count)
end

function find_part(values::Vector{Int}, index::Int, count::Int)    # can throw nothing: the `catch` takes each exception of its `try`
    try
        return get_part(values, index, count)
    catch
        return 0
    end
end

function get_half(values::Vector{Int}, index::Int)
    requires(index >= 1 && index <= length(values))
    declares(throws_nothing)                                       # a yes by the declaration; the caller gets only the `ConditionError` of the `requires`
    return get_part(values, index, 2)                              # at level 2, an exception that leaves `get_half` ends the run with the declaration as the reason
end
```

**Part 1: the data of fact 3.**

- **The data are the types of the exceptions, by their names and in order.** The fact is a yes when the list is empty. Else it is unknown and has the list. The
  compiler gives no "no", because it can not say that the run comes to a step, as for the fact "ends". A `throw` of a value with an abstract type gives this
  type. A `throw` of an `Any` gives `Any`, and so does a call about which nothing is known, so `Any` is the largest list and needs no rule of its own.
- **A new step, `STEP_THROW`,** has the type of the exception. Each operation that can throw makes one: an index, `pop!`, a division, a conversion of a number, `sqrt`, `^`,
  `Char`, `Symbol`, the code point of a character, `throw`, `error`, and a call of a C function, which can be missing. A type has one step in a method, at the
  first place that throws it, so a method with 100 indexes has one step more and not 100.
- **A `try` with a `catch` is a step, `STEP_TRY`,** with the last step of its body, as a `for` has. The exceptions of these steps do not leave the method. `rethrow()`
  is a step, `STEP_RETHROW`, with the step of its `try`, and it throws the exceptions of this body again. A `finally` takes no exception.
- **The start of a call has a list of its own.** A caller that breaks a `requires` gets a `ConditionError`, and this is the fault of the caller, not of the method. So
  the exceptions of the conditions `requires` and of the measure, which run before the body, are a second list of the summary. The fact of the method does not have them. The fact
  of a caller has both lists. So a proof of stage 4 that a caller keeps the `requires` takes only the second list away. A broken `provides` is a fault of the method, in the
  first list. **Rejected:** one list with both. Then no method with a `requires` can declare that it throws nothing.
- **The list does not depend on the safety level.** It has the `ConditionError` of a condition at each level, because a fact is data of the program, and the level is a setting of a run.
- **A full stack and full memory are no part of the fact.** They depend on the calls before this one and on the machine: each method, also one with no call, can meet a
  full stack. So with them no method has a yes. Fact 7 has the depth of the calls and the memory. Decision 140 says the same for fact 4. The two limits of the
  language that end the run and that no `catch` takes, an exponent of a float outside of its range and `free_address!` of a value without a fix, are no
  exceptions, so the fact does not have them either.

**Part 2: the declaration.**

- **Two words:** `declares(throws_nothing)` says a yes. `declares(throws, BoundsError, NotFound)` says a no with the types that remain. A type stands for each type under it, so
  `throws, Exception` is right for each exception of the language. The two words are to each other as `reads_only` and `writes`.
- **The declaration takes types away.** Where the compiler finds a type that the declaration does not have, the callers get the list of the declaration. Where each type that the compiler
  finds is under a declared one, the callers get the list of the compiler, and the word gives the warning that the compiler does not need it.
- **No step is an error.** `declares(throws_nothing)` beside an `error("...")` says that the run never comes there, which the compiler can not say. Level 2 checks it.
- **A type in a declaration is a use of the type,** so a new name of the type changes only the text that an agent sees.

**Part 3: the check at level 2.**

- **A record in the frame of the call,** as the check of a measure has: the slot of the method, the address of a constant with the declared types, and the record before it. The machine has
  one word more, the newest record. The code writes its record after the conditions and before the body, and takes it away at each end of the method.
- **The machine reads the records only when something throws.** The exception leaves each call whose frame is below its handler, or each call when no `try` waits. When one of these calls
  declares and its types do not have the exception, the run ends there with `FAULT_DECLARES`, the slot of the method, the number of the fact and the name of the type. So the run
  ends at the place of the throw, and the calls that wait are still there for the reason. A `try` in a declared method that takes the exception is no fault.
- **Rejected: a hidden `try` around the body,** which tests the type and throws the exception again. It needs no new word of the machine, but each call pays for a handler, and the run ends after the throw,
  where the place of the exception is lost.
- **A full stack** goes by each record without a check, as part 1 says.
- **As built:** the constant of the code has the slot, a bit for each kind of fault of the language, and the numbers of the declared types. A fault has no value at its throw, so its
  kind is enough. The record has only the address of this constant and the address of the record before it. A method with a record has no copies in its callers, as a
  method with a measure. `declares(throws, Any)` has no check.
- **Stock Julia has the same check:** a `try` around the body and each `provides`. A broken declaration has an exception type of its own there, `DeclarationError`, and each `catch` of the program
  throws it again, because no `catch` of the language takes a broken declaration.

**Part 4: the proof of step 6.** The comparison `questions` compares the fact and its declaration. The comparison `conditions` gets the proof that the list is complete: each exception that ends a test
must be under a type of the list of this test. It also gets methods that declare `throws` and `throws_nothing`, against stock Julia at level 2. Then measures 1, 3 and 4, a new seed, and the documents with one decision.

**The results of step 6.** Built 2026-12-22 on the branch `fault-facts`, on top of `facts`.

- **The comparisons show no difference:** `questions` in 2 rounds with 698,509 answers; `conditions` in 14 rounds, of which the last 10 have 2,626 outcomes, in
  Giulia at three levels and in stock Julia, with 49 runs that ended at a `throws` or a `throws_nothing`; and `language` in 9 rounds. In `language` and in `conditions`, each exception that ends
  a run is in the list of its method. A compiler without the rule about copies makes `LanguageTest` and the first round of `conditions` fail, so the proof can fail.
- **Measure 1 holds:** the check of each definition of the compiler takes 0.607 s, the local facts 0.159 s and the summaries 0.206 s, the median of 3 rounds. This is 0.60 times the time of
  the check, against 0.53 times after step 5, and 0.33 times its memory. `answers_differ 0` in three orders. On the 1,415 functions of the compiler, 180 throw
  nothing. A `BoundsError` can leave 1,212, a `ConditionError` 892, an `InexactError` 838, an `ArgumentError` 700, an `ErrorException` 434 and a `DivideError` 377.
- **Measure 3 holds for a method with work of its own, and does not hold for the smallest method:**

  | Program | Level 2 | Level 0 | Level 2 against level 0 |
  | --- | --- | --- | --- |
  | `throws-small`: 200,000,000 calls of a method with `throws_nothing` that reads one number of an array | 0.322 s | 0.123 s | 2.63 times, 1.0 ns more for each call |
  | `throws-open`: 100,000,000 calls of a method with `throws_nothing` whose call selects its method | 1.722 s | 1.493 s | 1.15 times, 2.3 ns more for each call |
  | `throws-catch`: 4,000,000 calls of a method with `throws, BoundsError`, of which each second one throws, and its caller catches | 0.091 s | 0.083 s | 1.10 times |

  At level 0 the loop holds a copy of the smallest method. **A proposal, not a decision of the owner:** the limit for this fact is a cost, as for the facts 1 and 2: at most 3 ns for
  each call, because a ratio against a call of 0.6 ns says little.
- **Measure 4 holds:** the machine code of the 210 functions of the language tests, which declare nothing, is the same text on `facts` and on this branch at each
  level. `LanguageTest` compares the code of a program with these declarations at the levels 1 and 0 with that of the program without them.
- **The documents** have the fact, its two words and the check: [decision 152](../../documentation/design/architecture-decisions.md#152-a-method-declares-which-exceptions-can-leave-it-and-the-run-ends-where-another-one-is-thrown).
- **The checks before the land,** with the merge of `main` 439408b and a new seed of 2,475 functions in 2,135,037 bytes, which makes itself again: all
  45 test files pass, in two runs with 100.9 % and 97.6 % of the budget. The ten short comparisons `questions`, `conditions`, `servers`, `store`, `builds`,
  `executables`, `language`, `again`, `small-merges` and `proof` give no difference.
- **The exact measures:** the compiler as a file needs the same work as that of `main` for the same source: 0.1 % more for the source of `main`, 0.2 % less
  for the source of 2bb1785. Its own source has 5.7 % more text, and it needs 10.9 % more instructions for it. The larger source passes a step
  of 256 MB of made values, so a run does 6 searches for free memory in place of 5, and one search is 4.3 % of the work. The other 6.6 % is the source. The
  `load` of 10,000 functions needs 0.8 % more than on `main`, an edit of 100 definitions 0.2 %, and `giulia` has one more page of 4,096 bytes for the checks
  of level 2. **New records with these limits: the owner, 2026-12-22:** 13 % for the compiler as a file on its own source, 2 % for each of the last three rows,
  and 10 % for each other row, whose reason is the larger source of the compiler. The largest of these other rows is 9.2 % worse.

## 21. Step 7: the design in the work

Fact 6 says whether a call of a method makes a value, and which arguments something still holds after the call. The design below is **a proposal** of the assistant, inside
section 8. Step 7 has four parts. **That each place that makes a value gets an object of its own in this step, and not in step 8: the owner, 2026-12-22.** The rejected
way keeps one object for all made values, and step 8 must then build "keeps a reference" again.

```julia
function add_total!(totals::Vector{Int}, items::Vector{Int})   # fact 6: makes a value, because `push!` can grow the array; keeps nothing
    sum = 0
    for item in items
        sum = sum + item
    end
    push!(totals, sum)
end

function add_group!(groups::Vector{Vector{Int}}, group::Vector{Int})   # fact 6: `groups` keeps `group`
    push!(groups, group)
end

function count_long(texts::Vector{String})                     # fact 6: makes no value, keeps nothing
    ...
end
```

**Part 1: an object for each place that makes a value.**

- **The problem:** the summary has one object for all values that a method makes, and it does not follow texts. So two arrays that a method made are one array for the compiler. Of the
  301 loops of the compiler whose array the body can change, 148 are there only for this reason, and their methods are not known to end. The probe of
  the plan of the memory without a search (branch `memory-without-a-search`, 2026-12-22) found the same limit from another side: the summary of today shows the end of no value, and with an
  object for each place it shows the end of 56 to 73 % of the bytes.
- **The change:** each array, each new struct, each `copy`, and each call with a new result has an object of its own. An object is a bit of one number, as now. The
  arguments of the method come first, then their parts, and then the places in the order of the steps. The last bit stands for each place that has no bit of its own, which is less
  exact and never wrong. A count on 2026-12-22 says that this is enough: of the 1,415 functions of the compiler, the largest needs 40 of the 63 bits, and the median 6.
- **An object of a place stands for each value that the place makes.** Two passes of a loop make two arrays at one place. So a write of an array and a loop over an array of the
  same place can still be one array, and a place inside of a loop is not exact.
- **A text is an object too,** because a text needs memory and something can keep it. No write changes it, so the facts 1 and 2 do not read it.
- **Section 8 leaves this decision to step 8.** The probe gave the measure that step 8 waited for. With the old object, step 7 builds "keeps a reference" one time, and step 8 builds it again.
- [x] **The objects of the values that a write can change: done 2026-12-22.** `list_made_objects` gives each step that makes values its object, and the summary needs no
  change, because the arguments keep their bits. **The result:** of the 301 loops of the compiler whose array the body can change, 232 are left, and 81 of them
  are over one made object, in place of 148. But only 6 more methods are known to end, 416 of 1,419 in place of 410. The other methods have a second cause: a call whose
  method the program selects when it runs (540), a cycle of calls (301), or a `while` without a measure (103). The program needs 63 objects or fewer in each method except one,
  `write_measure_start!` with 71.
- **Two faults of the facts, found with this work, and corrected in it.** Each of them gave "the method ends: yes" for a method that does not end, and
  they are on `main` since step 4:
  - A value inside of the new result of a call was no object. So for `lists = make_lists()` and `inner = lists[1]`, a loop over `inner` that adds to `inner` had
    no array that its body changes. The new values of a call are now one object, which can hold itself.
  - Two arguments can be one object. After `first.items = items`, a read of `second.items` can give `items`, and the solution did not know it. So the changes of a method also
    missed an argument. A write into one argument now counts for each argument that can hold another object.
- [x] **Texts are objects too: done 2026-12-22.** The local facts say from the types of the arguments which objects can hold another one, and which ones a write can change. So a
  text of an argument is never a changed object, also beside a page in a `Vector{Any}`. The local facts of the compiler have 22,195 steps in place of 19,091, and the time of the
  summaries stays the same, 0.29 s. Four methods need more than the 63 objects.

**Part 2: the data of fact 6.** Two facts, because one can be a yes and the other a no, and they have different uses:

- **"Makes no value"** is a no when a step can make one: an array, a struct that can change, a `copy`, a `push!`, a text that is made, a value in a box for a place of an open type, and
  each function of the machine that takes memory. A call of a method with a no makes it a no. The cause is the first such step.
- **"Keeps no reference"** is a no with its data: for each argument, whether the result, another argument, or a C function can hold an object of it after the call. `explain` shows them, as
  "`groups` keeps `group`". The summary has the part about the result (`given` and `held`). The part about the other arguments is new.
- [x] **Done 2026-12-22.** `explain --facts` shows `makes_nothing` and `keeps_nothing`, and `ASK_MAKES_NOTHING` and `ASK_KEEPS_NOTHING` are their questions. Of the 1,438 methods of
  the compiler, 365 make nothing and 748 keep nothing, and neither fact is unknown for one of them. The time of the summaries goes from 0.29 s to 0.33 s.
- **Both facts speak about a call that comes back: a proposal of the work.** A `BoundsError` holds the array, so with the exception as a keeper almost no method with an array keeps
  nothing. An exception that leaves a call can hold each object that the call reaches, which is the rule of a `catch` already.
- **What a call puts into its arguments is now exact.** The summary has a list of keepers, and the caller reads it. Before, each changed object could hold everything that the call reaches. So
  `reset_both!(holder, items)` of the tests changes one object less.

**Part 3: the declaration and the check at level 2.** `declares(makes_nothing)`, for a call that selects its method when the program runs. The machine compares the memory that the run took before and after the
call. As P6 says, a declared yes counts for `explain` and for fact 7, and never for a use of the memory: the summary keeps "yes by the declaration" apart from a yes of the compiler.
"Keeps no reference" has no declaration, because a check needs a search of the memory at each end of a call.

- [x] **Done 2026-12-22.** The compiler gives a declared method an error at the first step that can make a value, and a warning when it finds the yes itself. The run of level 2 ends at
  the end of a method that made a value, in a normal run, a traced run, an instance and an executable. [Decision 160](../../documentation/design/architecture-decisions.md#160-a-summary-says-whether-a-call-makes-a-value-and-what-keeps-an-object-of-an-argument)
  has the design.
- **The machine counts the bytes that the run took, and not a place in its room: a decision of the work.** `GC.gc()` in the method moves the room without a new value, so a comparison of the
  place ends the run of a correct method. The new number only grows.
- **A value that only an exception needs does not count: a decision of the work.** Part 2 counted it, and a declaration made this limit an error in a correct method. No count of the
  compiler source changes by this rule: its methods with such a value also make another one.
- **A caller of a method that declares gets a yes that rests on a promise: a decision of the work, from P6.** With a plain yes in the caller, fact 11 would trust the
  declaration one call later. The part "promises" of a summary comes from the restrictions, and all facts share it.
- **What the check found at once:** a call that selects its method gives its result in a box when the methods that can fit give different result types. A method that only throws is
  such a method, unless it has a written result type.

**Part 4: the proof and the measures.** `questions` compares both facts. In `conditions` and `language`, a method with "makes no value" must leave the count of the memory as it was, and an object of
an argument that nothing keeps must have no other holder at the end of the call, which a search of the memory shows. Then measures 1 to 4. Part 1 gives its own number: how many of the 1,005
functions of the compiler that are not known to end now get a yes.

- [x] **Done 2026-12-23.** Each of the three comparisons has the two facts, and no round of them has a difference.
- **`questions` compares both facts.** A random function can declare `makes_nothing`, select its method without a box, and let a field keep an array. The counts have
  each value: yes, no, and a yes that comes from a declaration.
- **`language` proves "makes no value".** Each method for which the compiler finds a yes gets the declaration, about 150 in a round of 20 programs. A run then ends
  when the method made a value, and its outcome differs from stock Julia.
- **`conditions` has a declaration that is right for one test and wrong for another one,** at the three levels. Stock Julia does not check it, so the comparison knows itself
  which method makes a value.
- **Stock Julia proves "keeps nothing", and not a search of the memory: a decision of the work.** Before a call, the check writes down which objects each argument reaches. After it, the result
  and each old object can hold only what the summary says. So the check compares the whole answer, who keeps what, and not only the yes. A search in the run process sees only that
  a value has some holder. It would also need the machine code of each program, and this check needs none.
  [KeptObjects.jl](../../test/KeptObjects.jl) has it.
- **The programs of `language` put almost no object of one argument into another one:** 7 of 171 functions, and no call of 3 rounds. So the check has programs of its own: functions that put objects
  into each other, call each other in cycles, and get one object for two arguments. In a round of 20 of them, about 130 objects of an argument are held by another
  argument after a call and not before it.
- **Faults on purpose show that the proof works.** 12 faults in the rules of "who keeps what" are all found by 40 programs. Of 16 faults in "makes a value", the random programs find 7, in 5 to
  30 programs each. They did not find the other 9 in 60 to 150 programs, because a random method with such a step, for example `Symbol(text)` or a box in a field, most often makes another value
  too. The test "a method makes no value
  when no step of it takes memory for one" has a method for each way.
- **Measure 1 holds:** the check of each definition of the compiler takes 0.688 s, the local facts 0.233 s and the summaries 0.279 s, the median of 3 rounds. This is 0.74 times the time of
  the check, against 0.60 times after step 6, and 0.42 times its memory, against 0.33 times. `answers_differ 0` in three orders.
- **Measure 2 holds:** its test in `QuestionTest` passes.
- **Measure 3 holds for a method with work of its own, and does not hold for the smallest method:**

  | Program | Level 2 | Level 0 | Ratio, and the cost of a call |
  |---|---|---|---|
  | `makes-small`: 200,000,000 calls of a method with `makes_nothing` that reads one number of an array | 0.554 s | 0.120 s | 4.61 times, 2.2 ns more for each call |
  | `makes-open`: 100,000,000 calls of a method with `makes_nothing` whose call selects its method | 1.697 s | 1.495 s | 1.14 times, 2.0 ns more for each call |

  The two calls of `count_memory` are the cost. Only the second program needs the declaration, because the compiler finds the yes of the first one itself. **A proposal, not a decision of
  the owner:** the limit for this fact is a cost, as for the facts 1 to 3: at most 3 ns for each call.
- **Measure 4 holds:** the machine code of the 210 functions of the language tests, which declare nothing, is the same text as before step 7 at each of the three levels.
- **The number of part 1:** 424 of the 1,450 functions of the compiler are known to end, against 410 of 1,419 before. The objects of the made values do not help the others: each of them has a call that
  selects its method when the program runs (556), a cycle of calls (311), a `while` without a measure (103), or a `for` whose array the body can change (56) as its first cause.
- **The comparison `language` takes 22 % more time,** 47.7 s in place of 39.1 s for 6 rounds, so a night has 500 rounds in place of 600.

**The closures, which came to `main` in the meantime.** A closure is a new way to make a value and to keep one, so the merge of 2026-12-23 gave the two facts rules for it:

- A variable that a closure shares with its method lies in a box, and the method makes the box: "makes nothing" is a no. The closure itself needs no memory, until a place of
  the type `Function` gives it a box.
- A closure that writes a shared variable has the box as a keeper in its summary. So the caller knows what the box holds, and not only that it can hold everything that the call reaches.
- **An object that can hold no other one is no keeper.** Without this rule, a method that put two arrays into one shared variable had a no for "keeps nothing", but no keeper.
- The random programs of objects have four functions with closures, and 6 more faults on purpose, one for each new rule, are all found by 40 programs. `ClosureTest` runs its programs with both proofs too.

**The tuples, which came to `main` after them.** A tuple is a part of its place and needs no memory. The merge gave the fact "makes nothing" the places where it does:

- A tuple in a place of an open type lies in memory. A part of an exact type gets a box in a place such as `Tuple{Int,Any}`, also when the tuple comes out of an open place.
- `pair[index]` with an index that only the run knows, and a loop over a tuple, put a tuple whose parts have more than one type into memory.
- **Two wrong answers "yes" came out:** a loop variable with an open type, because the body gives it values of other types, and a tuple behind a test such as `value isa Tuple{Int,Any}`.
  The run of level 2 found the second one, but only in a program written for it.
- **So the fact has a second proof, a proposal:** the machine code of a method shows each step that takes memory. `find_memory_differences` compares it with the fact, in both directions. It
  needs no run, so it covers each method of a program: the 1,724 methods of the compiler in 1.3 s, and 1,500 random programs. No difference stays. `TupleTest`, `ClosureTest`,
  `QuestionTest` and the comparison `language` use it. **The rejected way:** more programs for the run of level 2, which finds a fault only when a call reaches it.
- The check showed one place where the fact was less exact than it can be: an `error("no field " * name)` after a loop with a `return`. The rule for a value that only an exception needs now starts after the
  last statement that can jump, and not only in a block without a jump.
- 40 faults on purpose, one for each place of a rule, are all found: 37 by the machine code, and 3 by the assertions of `QuestionTest`. Two rules said nothing new, and went away.

## 22. Step 8: the design in the work

Fact 11 says whether the result of a call is new, and whether the caller has the only reference to it. The design below is **a proposal** of the assistant, inside section 8. This fact
has no declaration, so step 8 has three parts.

```julia
function copy_items(items::Vector{Int})::Vector{Int}          # fresh: a new array, and nothing else holds it
    return copy(items)
end
function add_item!(list::List, name::String)::Item            # not fresh: `list` holds the item too
    item = Item(name)
    push!(list.items, item)
    return item
end
function get_name(kind::Int)::String                          # not fresh: a written text is a part of the program, and each call gives the same one
    return "item"
end
function make_chain(count::Int)::Node                         # unknown: a node holds the node of the pass before, and all of them come from one place
    node = Node(0, nothing)
    for number in 1:count
        node = Node(number, node)
    end
    return node
end
```

**What "fresh" says.** After a call that comes back, each object to which the place of the result refers is new, and there is no other reference to it. So the caller can free these objects.

- **The object itself, and not what it holds.** The items of `copy_items(lists)` can be old ones. The fact "keeps nothing" says which ones.
- **A tuple and a struct that can not change need no memory of their own.** So `return (copy(items), count)` is fresh when the copy is, and `return (items, items)` is not. In a place of an open
  type, such a value lies in a box, and the box is then the object. **The rejected way** asks only about the tuple itself. The answer is then always yes, and it says nothing about the arrays.
- **A result without an object is a yes,** such as an `Int` or `nothing`: the caller has nothing to free. So `Union{Item,Nothing}` can be fresh.
- **An address that C can keep is another reference,** as for fact 6.

**The three values.** A no has the step that shows it: the result can be an object of an argument or a part of the program, or something else can hold it. The fact is unknown when one object of the
summary stands for more than one value of the run, and the compiler can not tell them apart, as in `make_chain`. It is unknown too when nothing is known about a called method.

**Part 1: the objects that the summary does not have yet.** Done 2026-12-23.

- **A written text** and the name of a constant with a text are no objects today, because no fact needed them. The method now has one object for all of them.
- **A box.** `cell::Any = 5` makes a box, and two places of an open type can then hold this one box. Today the value of an `Int` has no object. Each place that makes a box now has one.
- **The result of a call.** All new values of a call are one object today, which can hold itself. So `return make_items(3)` could never be fresh. The result now has an object, its parts have one when
  it is a tuple or a struct that can not change, and all other new values of the call have a third one. When the result of the called method is not fresh, the three can hold each other, as today.

**Part 2: the fact.** Done 2026-12-23. The summary says for the result: whether it can be a new object, and whether this object is fresh. The caller reads both. `ASK_FRESH_RESULT` is the question, and `explain --facts`
shows `fresh_result` with its cause. The statement `declares(fresh_result)` is an error with the reason, because the owner decided that this fact is computed or proved, and never only declared.

**Part 3: the proof and the measures.** Done 2026-12-23.

- **Stock Julia proves a yes,** with the check of step 7: after each call, the objects of the result are no old ones and no written texts, and the only reference to each of them is the result.
- `questions` compares the fact, and faults on purpose show that the proof works.
- Then measures 1, 2 and 4, and the count of the step: how many methods of the compiler are unknown only because their made values are one object.

**What the work changed in the design. Each point is a proposal.**

- **The objects of a call are made only when its summary needs them.** Three objects for each call gave 19 methods of the compiler more than 63 objects, which is the limit of a summary. Now 6 methods
  have more, and the median is 8. All values after the limit share one object, and the answer stays careful: with one object for all values of each method, 82 rounds of random programs found no wrong yes.
- **Which values share the last object depends on the order of the solution.** So in a cycle of calls, the answer for one of these methods can be less exact in one order than in another one, and never wrong. The
  compiler solves a cycle in the order of the texts of its methods, so a kept answer and a new one are the same. The probe `fact-costs.jl` compares three orders for each method of the compiler: 1 of 2,108
  methods differs, `compute_description(Program, Int)`, for this reason. The probe checks the reason, and it stops at each other difference.
- **Each possible result is checked alone.** A call gives one of them, so one possible result does not hold another one: `return inner` on one path and `return outer[1]` on the other path is fresh.
- **A circle of objects gives an unknown, and not a no,** because the object stands for more than one value there.
- **A called method whose objects come from its declaration makes each new value that the call reaches unknown.** Without this rule a wrong `declares(reads_only)` in a called method led to a wrong yes.
- **A value that a `catch` gets is a no.** The steps do not follow a thrown value, so it can be each object of the method.
- **`WeakRef` counts as a reference.** A caller that frees the value would leave an address without a value in it.
- **The proof counts references in stock Julia,** and does not change the result after the call, as section 8 had it. A change shows a second reference only when the program reads it later. The count shows
  each one at once, and it also works for a text, which can not change.

**The results.**

- **Of the 1,751 methods of the compiler, 625 give an object:** 378 results are fresh, 242 are not, and 5 are unknown, 3 of them by their own steps. So the made values that share one object cost almost nothing.
- **A limit that stays:** about ten methods of the parser get a no that is too careful. A call such as `parse_value!(parser)` puts new values into its argument and gives a new value that holds other ones,
  and the two groups share one object in the caller. One more object needs new data in each summary, so it waits for a use that needs it.
- **The proof:** stock Julia checked 24,000 fresh results in 12 rounds of `language`, and found no difference. `questions` and `conditions` found none.
- **32 faults on purpose,** one for each rule. The first tests and random programs found 23. Five of the others showed a gap in the tests, and each has a method in the tests now. Three rules said nothing new
  and went away; one of them gave a wrong no for `(nothing, true)` in a place `Tuple{Any,Bool}`. The last fault, that a call with unknown keepers makes no new values, changes no answer, because such a call
  makes each value that it reaches unknown already. So an assertion finds 28 of the 29 rules that stay.
- **Measure 1 holds:** the check of each definition of the compiler takes 0.911 s, the local facts 0.357 s and the summaries 0.531 s, the median of 3 rounds on a machine with other work. This is 0.97 times the
  time of the check, against 0.88 times before step 8 in the same run, and 0.47 times its memory, against 0.44 times. `answers_differ 0` in three orders.
- **Measure 2 holds:** its test in `QuestionTest` passes.
- **Measure 4 holds:** the machine code of the 293 functions of the language tests is the same text as before step 8 at each of the three levels.
- **The comparison `language` takes the same time:** 58 s and 60 s for 3 rounds, against 60 s and 54 s before step 8.

**The merge with the restrictions, the exact types, the closures and the scoped values.** Each point is a decision of the work.

- **One function says where a value goes to its place.** The fact "exact types" and the fact "makes nothing" both ask whether a value gets a box there, so `place_value!` answers both. Before the merge each
  fact had its own search for these places, and the searches could differ.
- **The three facts are words of a `keeps`:** `makes_nothing`, `keeps_nothing` and `fresh_result`. The plan of the restrictions says that each fact of a method is such a word. No new check of a run is
  needed, because the compiler shows the fact without a promise.
- **The first value of a scoped value is a call for both facts.** The method of the first value makes the value, so a read that needs a box for it calls this method. Before, "exact types" said yes there.
- **A method with an error in its arguments gets no check of its conditions.** The names of the conditions have no types then.
- **The three questions are in a chain,** as the other facts, so the check of a `keeps` can wait for them.
- **A type without a layout counts as one that can hold an object.** The slot of `h(i::Vector{P}) where {P}` has the type `Vector`, which has no layout, and a condition can call this method. The random
  merges found that the compiler stopped there with an index error.

**The merge with `measures` (84fc481f), for the land of steps 7 and 8 together.** Each point is a decision of the work.

- **The new forms of the language have the memory facts too.** `"$name: $count"`, `string(count)`, `Vector{T}(undef, count)` and `Float64[1, 2]` make a value, and their result is fresh. A tuple with
  names is a part of its place, as each other tuple. The text of one text is this text, so `"$name"` makes nothing.
- **An open use of a field makes a value only when the run needs a box for it.** `item.size` gives a number of its own type when each struct with this field has an `Int` there. When the fields have different
  types, the run process gives the value as one of an open type, and the fact is a no only when one of these fields needs a box. **Rejected: a no for each open use,** because `item.next` of a tree with
  an open type of its nodes makes nothing.
- **A part of a tuple with names that the run finds by its name always counts,** because the tuple goes to the run process as a value of an open type.
- **`exact types` and the memory facts still share `place_value!`,** so the checks of `measures` for a value that changes its type of number stand beside it.
- **The merge with 0f0b83c8 changed one rule:** the code now reads a field with a tuple type such as `Tuple{Any,Int}`, which the run finds by its name, as a value of an open type. So this read always makes
  a box, and the fact says so. Before the correction, `makes_nothing` was a wrong yes there. `QuestionTest` has a method for it.
- **A fault of this merge, corrected:** the compiler had a new number for `makes_nothing`, and `runtime/Runtime.h` kept the old one, so `giulia run` gave the wrong reason for a broken `makes_nothing`.
  `NamesTest` now compares each constant that `Runtime.h` and the compiler share, and `ProgramRunTest` runs such a program.

## 23. Step 9: the design in the work

Fact 9 says what each value of a struct keeps, such as `count <= length(items)`. **The form and the word are the decision of the owner (2026-12-23).** Everything else below is **a proposal** of the
assistant, inside section 8.

```julia
mutable struct List
    items::Vector{Int}
    count::Int
end
maintains(List, list -> list.count <= length(list.items))

function add!(list::List, item::Int)
    list.count = list.count + 1          # broken here, which only this method can see
    push!(list.items, item)              # true again
end

function drop_all!(list::List)
    list.items = Int[]                   # a run at level 2 ends at the end of this method: `drop_all!(List)` leaves a `List` that breaks
end                                      # `list.count <= length(list.items)`
```

**What the condition means: each value of the struct that a method gets or gives keeps it.** So it is one more `requires` and one more `provides` of each method with such a value.

- A method can break the condition only between its own steps. Before it calls a method that can get a value of the struct, and at its end, the condition is true again.
- A constructor call gives a value that keeps the condition, or the run ends there.
- So each method can rely on the condition of each value that it gets, and a proof of stage 4 can use it. The method that breaks it is always the one that the run names.
- **Rejected: the condition counts only at the end of a method.** Then a helper can get a broken value, and no method can rely on the condition. **The owner decided this on 2026-12-23: "stop the run when a broken list is given".**

**The condition is a definition of its own, as a method of a function of the language.** `maintains(List, list -> ...)` is the method `maintains(List)`, as `Base.length(stack::Stack)` is the method
`length(Stack)` ([decision 143](../../documentation/design/architecture-decisions.md#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)). Its argument is the
name before the `->`, and its result is the condition.

- So the store, the merge, `uses`, `rename`, `move` and the files of git need no new form, and the condition has its own check, its own facts and its own code.
- An edit of the condition does not change the struct, so no reader of the fields starts again. Two branches that change a field and the condition have no conflict.
- **Rejected: a part of the thing of the struct,** as section 8 had it. The store needs a new form for it, and each reader of a struct reads again after an edit of the condition.
- A struct has one condition, and `&&` joins more of them. A second `maintains` for one struct is an error of the text, as a second method with the same types is.

**The rule of the condition.** It gives a `Bool`, it only reads, it has no effect outside, and it ends, as each condition. It also reads only what the struct holds itself: its fields, and the
arrays in them. A condition about another object, as `list.owner.is_open`, is an error, because a method can change this object without the list.

**Which methods can break it.** A method that calls the constructor, that assigns a field that the condition reads, or that changes an array that a value of the struct can hold. `explain` of the struct
names each of them.

**The work has four parts.**

- [x] **Part 1: the text.** The word, the reader, the printer, the binder, the shown and the saved text, and the check that it gives a `Bool`.
- [x] **Part 2: the rule of the condition.** It only reads, it ends, and it reads only what the struct holds.
- [x] **Part 3: the methods that can break it,** in the summary and in `explain`.
- [x] **Part 4: the check at level 2,** in a normal run, a traced run, an instance and an executable. Then the check in stock Julia, the random programs, the measures 1, 3 and 4, the documents and the decision.

**What part 1 found.** The store, the merge, the queries and the files of git needed one change: the load of a file must know that a line `maintains(` starts a method. The random edits, merges, queries and
whole texts write such definitions now, and they found no fault in them. They found one fault of step 7, which stopped the compiler (the last point of section 22).

- **A `maintains` can stand before its struct,** as each definition. The reader checks the name only for a type of the language, and the checker says that an abstract type is no struct.
- **A condition holds no closure,** as a `requires`. **Rejected:** a closure that reads only the value. A function of its own says the same, and the rule stays one rule for all conditions.
- **The name of the value is a part of the condition.** When one branch changes the name and the other one the condition, the two conflict, as two bodies of a method do.

**The rule of the condition in detail (part 2).** All points are proposals of the assistant.

- **The condition does not give the value itself to a method.** `is_good(list)` is an error, and `is_good(list.items, list.count)` is right. The method would get a value whose condition is not checked yet, and at
  level 2 its own check of this value would call the condition again, without an end.
- **The value holds its fields and its arrays, with the arrays and the structs that can not change in them, at each depth.** So the rows of a table, as `table.rows[1][2]`, belong to it. **A struct that can change is
  another object,** and a value of an open type can be one. The condition can compare such an object with `===` and test it with `isa`, because this does not read it. An array of such objects can give its length and
  its items, but no method gets it. **Rejected:** only the arrays in the fields. Then a table can not say that its rows have one length.
- **The condition gives the same result each time,** so it reads no scoped value, and each method that it calls gives the same result each time, by the fact or by a `declares(same_result)`. Else a condition that
  was true can be false later, without a step that changes the value.

**The steps that can break the condition (parts 3 and 4).** All points are proposals of the assistant. A method breaks the condition of a struct only with a step of its own. The three kinds of steps are:

```julia
function add!(list::List, item::Int)
    push!(list.items, item)                       # it changes an array that the condition reads, and that the method read out of the list
    list.count = list.count + 1                   # it assigns a field that the condition reads
end

make_list() = List(Int[], 0)                      # it makes a value
```

- **An array belongs to the value that the method read it from,** directly as `list.items`, or through a variable as `items = list.items`. The third kind of step changes such an array itself, or gives it to a method
  that can change it. The method that gets only the array has no such step, because it does not know the list. So the fault names the method that has the list.
- **What the compiler does not follow:** an array that two values share, one that a method gives as its result, and one that a tuple, a closure or another struct holds. A check at level 2 is a test and no proof, so
  this is a limit of the check. A proof of stage 4 needs more, and must say "unknown" for a struct with such an array.
- **The layout of a struct says that the struct has a condition.** Each reader of the struct already reads the layout, so a program without a `maintains` asks nothing more. A new condition starts the readers of the
  struct again, and an edit of the condition does not. **Rejected:** a question of its own for each struct that a method uses.
- **The facts of a method count the check.** A step that can break the condition calls the condition, and it can throw a `ConditionError`, as a `provides` does. So a condition that calls a method that makes a value of
  the struct is in a circle, and the compiler says that it can not say that the condition ends.

**What part 3 found.** `explain main List --facts` gives the condition with each step that can break it, and `explain main add! --facts` gives the steps of one method
([server.md](../../documentation/package/server/server.md#the-steps-that-can-break-the-condition-of-a-struct)). All points are proposals of the assistant.

- **A call that gets an array of the struct is a step only when the called method can change the array.** The local facts name the call and the array, and the summary decides it (`runs_step`), because only the summary
  knows the called methods. So a call of a method that only reads costs no check.
- **The condition always gives a `Bool`, so the question about its result type does not check its body.** Else a condition that calls a method that makes a value of the struct waits for itself, and the message is about
  result types and not about the condition. **The result for the user:** a condition with an error blocks no other method. The methods that can break it have their own check, as the callers of a method with a written
  result type.
- **The condition itself has no step for an array of its value,** because it only reads.
- **The check of a function asks no question about the type of its own closure.** The answer waits for this check. So the search finds the struct of an array first, and looks at the type of the expression after that.
- **The list of the callers of a condition is larger than the list of the steps.** `delete main maintains(List)` also names a method that gives an array of the list to a method that only reads, because the called slots
  come from the check of the body, before the facts.

**The check at level 2 (part 4).** All points are proposals of the assistant, but the check before a call is a decision of the owner (2026-12-23).

- **The end of a method checks each value that the method touched,** before the `provides`. Before a call of a method whose arguments can hold a value of the struct, the run checks them too. A call that gets only a part, as
  `list.items`, does not. A call that makes a value of the struct checks it at once.
- **The run stops only when the method gives the value that it broke** (built on 2026-12-23). The value can lie inside an argument, as the list in `show(program)`. So the check has two parts: the condition of each touched
  value, and for a broken one a walk through the arguments. **Rejected:** a stop at each call while a value is broken. Then a method could not call `length_of(other)` between two steps. **Rejected:** only an argument that is
  the value itself. The called method can reach a broken value through another one. **Rejected:** the walk first. It costs a walk at each call, and a program holds much.
- **The condition of a value that the method does not give can throw,** as `queue.items[queue.first] > 0` does. So this check has a handler of its own, and the exception goes no further. For a given value the condition runs a second
  time without the handler. The bytes of an exception that the handler took do not count for `makes_nothing`, because the method did not throw it.
- **Each value has one check after each touch, not one at each call.** The mark of a method has a second number, and only entries after it need a check. **Rejected:** a check of each touched value at each call. A loop over 100,000 lists would
  then need 5,000,000,000 checks. An array can change after the read that touched the value, as `items = list.items; show(list); pop!(items)`. So the frame keeps the number of the entry for each read of an array. When two
  variables can hold arrays of one read, it keeps the smallest number.
- **An entry has a number of its own for the whole run.** Before this part, a new entry got the number of the newest entry plus 1. After the run took equal entries out, a called method could then give its value a number that its
  own check did not read.
- **A `ConditionError` can hold a broken value,** and the walk does not look into it. The random programs showed the need: `describe(exception)` in a `catch` got the same fault again.
- **After a `catch` in the method itself, the value waits for its check again.** The method can go on, so its end checks the value a second time. This changed on 2026-12-24. When a called method broke the value and
  the `catch` took its error, the end of the calling method named the value again and gave itself the fault. The owner decided that a `catch` ends the error about its value, for each method that waits ([decision
  175](../../documentation/design/architecture-decisions.md#175-a-run-at-level-2-checks-the-condition-of-a-struct-where-a-method-ends-or-calls)). The model of the comparison `structs` has the same rule: 16 rounds
  give no difference, and the model from before finds the change in 200 programs.
- **The run writes each touched value into a list of the machine,** before the step. An entry has the value, the slot of its condition, the method, and an address in the frame of the method. The frames of the methods that
  a method called lie below this address, so the end of a method takes its own entries and those that such a call left. **Rejected:** one hidden variable for each step in the text. A loop can touch many lists, one after another, and all of
  them must keep the condition only at the end. **Rejected:** a check directly after each step, because `push!` and the new count are two steps.
- **An entry names its condition by the slot `open maintains(List)`,** which takes the value as a pointer. The compiler has this kind of slot for a call that selects its method. **Rejected:** one call that selects the
  condition for each value. Then an error in one condition blocks each test that touches a value with another condition.
- **A value that the method touches again is not a second time in the list** when it is one of the last entries. When the list is full, the run first takes out the values that are there two times, and only then makes the
  list longer. A struct that can not change has its bytes in the list, so the check makes no value in the memory of the program.
- **A call that gets an array and only reads it has no check.** The code comes from the check of the body, and the facts come from the code. So the code reads the answer from a constant with a flag for each such read of an array, and
  the constant comes from a new question after the facts, `ASK_CHANGED_READS`. **Rejected:** a check after each such call. It costs a run of the condition for a method that only reads, and a value that was broken before
  gives this method the fault.
- **A `catch` checks what the methods that the exception left touched,** because the values can still be in use. Their entries have an address in a frame that the exception left, as a record of a measure has. The fault
  names the method that the exception left. An exception that leaves the program needs no check. So a `catch` around a call that can break a condition can throw a `ConditionError`, and the facts say so.
- **The method writes the entry when it reads the array from the value,** and only when this read reaches a step that changes the array. So `items = list.items` writes the entry for `push!(items, 1)`, also through a tuple or
  a `for`. **Rejected:** a hidden variable beside each variable that keeps the value of the array, with an entry just before the step. It needs a copy in each assignment, tuple and `for`, and it saves only a check of a value
  whose step did not run.
- **The summary has the exceptions of such a late check:** the types that the check of a value can throw which a call left. Each `try` with a `catch` around the call can throw them.
- **The fault is a `ConditionError` with the kind `:maintains`.** Its first number is the slot of the method and the slot of the condition, so it needs no order of the conditions. Its reason is: `add!(List, Int)` broke `list.count <= length(list.items)` of `List`, with list = `List([1], 2)`.
- **At level 1 and 0 there is no check,** and the code of a program without a `maintains` stays the same at each level. At level 2, a method that can break a condition has no copies in its callers, as a method with a
  record in its frame.

- **A method and a `catch` check only the values that are newer than their own start.** Each entry has a number, and a method keeps the number of the newest entry at its start, as a `try` does in its handler. An
  exception that goes through a `finally` leaves its values in the list while the `finally` runs. **Rejected:** only the addresses of the frames. Then it depends on the size of the frames whether a method that the
  `finally` calls checks these values too. **Rejected:** a check at the start of the `finally`. It hides the first error of a run behind a `ConditionError`, also when nobody takes the exception.
- **The run names a broken value one time.** The tests found that a loop can leave many equal entries of one value, and each outer `catch` got the same fault again. Now a throw takes note of the check that it ends, and
  the equal entries that it leaves need no check.
- **No second check in stock Julia.** The random programs have a model in stock Julia, which the generator makes together with the text. **Rejected:** a check that `add_condition_checks` writes into each program for
  stock Julia. It needs the search for the steps a second time, and the source of the compiler has no `maintains` that would use it.

**The tests of part 4.** [StructCheckTest.jl](../../test/StructCheckTest.jl) has 55 steps in one program, with and without copies, and with a search for free memory at each value and at each check of the code. It
compares the runs below level 2 with stock Julia. `ExplanationTest`, `InstanceCommandTest` and `BuildTest` have the reason in a test run, in a traced run, in a request and in an executable. The comparison `structs` runs random
programs against the model.

**The merge with `fresh-result` (2026-12-23).** The fields that the run finds came to this branch with it, so a step can now go through a use as `value.count = 5` with `value::Any`. All points are proposals of the assistant.

- **Such a step counts for each struct whose condition reads a field with this name,** and that a value of the type can be. The code asks the value for its type, and only a value of such a struct goes into the list.
  **Rejected:** no check for these uses. Then a method with `Any` breaks a condition and no run says so.
- **The answer of `ASK_FIELD` about an open type names these structs,** so a new condition starts the uses of its fields again, and no other method.
- **A type with one struct, as `Union{Nothing, List}`, is no open use.** The code tests the value for this struct before it touches it.
- **The tests:** 13 more steps in `StructCheckTest`, 7 in `QuestionTest`, a method with open uses in the random edits, and in the comparison `structs` a list that has the type `Any` in half of the functions.

**What the random programs of part 4 found.** The comparison `structs` had differences, and all of them came from its model. The run was right each time.

- **The run makes the text of a fault at its end,** after each `finally`, as stock Julia does for an exception that nobody takes. So the text shows the broken value as the `finally` left it.
- **A call whose method the run selects makes the facts of its method unknown.** Then each array of a value that the method gives to another method counts as changed, and the value goes into the list also for a method
  that only reads. This is one more check and never a wrong one, but the run can name another broken value first. A `catch` that calls `describe(exception)` is such a method.

**The measures of part 4.** Each limit is a proposal of the assistant.

- **Measure 1 holds:** the check of each definition of the compiler takes 0.66 s, the local facts 0.21 s and the summaries 0.85 s, the median of 3 rounds. This is 1.6 times the time of the check, and the limit is 3 times.
- **Measure 4 holds:** the machine code of the 386 functions that the language tests of both branches have is the same text at each of the three levels, also after the merge with the tasks.
- **Measure 3 holds for a method that only reads or that makes a value, and does not hold for the smallest method that touches a value:**

  | Program | Level 2 | Level 0 | Difference |
  | --- | --- | --- | --- |
  | `keeps-read`: 100,000,000 calls of a method that gives the array to a method that only reads | 0.173 s | 0.175 s | none |
  | `keeps-made`: 200,000,000 calls of a method that makes a struct that can not change | 0.116 s | 0.116 s | none |
  | `keeps-field`: 100,000,000 calls of a method that assigns a field | 0.674 s | 0.066 s | 6.1 ns more for each call |
  | `keeps-array`: 100,000,000 calls of a method that changes an element of the array | 0.679 s | 0.081 s | 6.0 ns more for each call |
  | `keeps-loop`: 100,000,000 assignments of a field in one loop | 0.233 s | 0.001 s | 2.3 ns more for each assignment |
  | `keeps-given`: 100,000,000 calls of a method that assigns a field and then gives the list to another method | 1.394 s | 0.176 s | 12.2 ns more for each call, for two checks |

  A touched value goes into the list of the run, and the end of the method calls the condition. The condition of `keeps-made` is always true there, and the code generator can see it, so another program can pay the run of its
  condition. The limit for this fact is a cost, as for the other facts: at most 10 ns for each check of a value, and the run of the
  condition. The other facts have at most 3 ns, because their checks read one word.

- **Found, and not corrected here:** the random merges showed a fault of `main`. When one branch makes an abstract type or a constant of a struct, and the other one adds a constructor, the merge has no conflict, and no
  text can hold its result. It is a task of its own, which does not touch the conditions of a struct. [Decision 274](../../documentation/design/architecture-decisions.md#274-an-abstract-type-has-methods-and-a-constant-has-none) corrects it.

**The merge with the tasks (a4e879ee, 2026-12-23).** All points are proposals of the assistant.

- **Each task has its own list of touched values.** The end of a method takes its values from the end of the list, and two tasks end their methods in any order. The machine holds the list of the task that runs, and a
  switch changes it. **Rejected:** one list with the number of the task in each entry, because then each check walks over the entries of all tasks.
- **The numbers of the entries stay common to the run,** so a mark in a frame needs no change at a switch.
- **When an exception leaves the function of a task, the run checks the values of the task as a `catch` does.** The calls of the task are gone, and another task can still use the values. A broken value gives the task a
  `ConditionError` in place of its exception. **Rejected:** no check, as for an exception that leaves the program, because here the program goes on.
- **A wait with a broken value has no check, and the start of a task neither.** This is a limit of the check, and [decision 175](../../documentation/design/architecture-decisions.md#175-a-run-at-level-2-checks-the-condition-of-a-struct-where-a-method-ends-or-calls)
  has the reasons. A task that nobody can wake never ends its method, so its values have no check either.
- **The message can show the value after another task changed it,** because the run makes the text of a fault at its end.
- **The tests:** 17 steps in `StructCheckTest`, in which two tasks touch lists and stacks and wait between two steps, with and without copies, and with a search for free memory at each value and at each check of the code.
- **Fault trials:** 15 faults, one after another in the check, the switch and the search, each make `StructCheckTest` fail: 11 in the check before a call, and 4 with tasks (a switch that keeps the list, a search that leaves
  out the list of a waiting task or of the first task, and a task that fails without a check).
- **The test of the kept answers needed more memory than its limit** (3,600 MB against 3,500 MB), because each edit adds up to 80 MB to the kept questions of a round. So it frees the memory of a round at its end, and it
  has shorter rounds. The merge with the sets of functions below has the last form.

**The merge with the operations on open values (805b3988, 2026-12-23).** All points are proposals of the assistant.

- **An operation such as `push!(value.items, 1)` with `value::Any` is a call of the slot `select push!(Any, Int)`.** The facts of this slot say that it changes the array, so the step needed no new rule.
- **An operation that only the language can compute is no call for the check before a call.** Else `push!(lists, list)` with `lists::Any` ends a run in which the same line with a typed array goes on. When the program has a
  method that can take the values, and for each comparison, the check stays.
- **A `return` in the condition is an error now,** as `maintains(List, list -> return list.count > 0)`. The random programs of the comparison `reader` found that the reader took it and the model did not. A condition
  is an expression, and a `provides` refuses the `return` too.
- **The tests:** 7 more steps of a method that changes an array of an open value, and 3 of a method that gives a broken list to an operation, in `StructCheckTest`.

**The merge with the sets of functions (acaecc88, 2026-12-23).** All points are proposals of the assistant.

- **The set of a function counts for the check of an array.** `measure(list.items, unit)` with `unit::Any` selects its method in the run, so the compiler does not know whether the call changes the array, and the end of
  the method checks the condition. With `keeps(measure, reads_only)` outside of a function, each method of `measure` only reads, so this check goes away. It needed no new rule, because the question about the changed
  arrays reads the summary of the call. `StructCheckTest` has both cases.
- **`keeps(maintains, reads_only)` is an error,** as each other use of the name `maintains`.
- **The test of the kept answers has eight rounds of 10 edits, and a round starts with one of its programs.** Each merge changes the random programs, and three times the counts of the cases or the memory did not fit any
  more. Before, the first edits of a round worked on an empty program. Now each eight rounds that follow each other in a measure of 20 rounds have all cases. The memory of one round of the 20 was over the limit of
  3,500 MB, and the eight rounds of the test need 3,209 MB. A Julia process with the compiler needs 2,400 MB of this before the first question.

**The cost in the exact measures (2026-12-23).** The share of step 9 is the difference between an exact run of this branch and one of `function-restrictions` abce2b39, which it holds.

- **13 rows are more than 2 % worse.** Most of them follow the source of the compiler, which has 3.5 % more lines: the first build (+5.1 %), a build without an edit (+4.3 %) and after one (+3.9 %), the machine code (+5.1 %)
  and the size (+4.6 %) of the compiler as a file, and the functions of the first build (1,967 to 2,044).
- **The largest row is the compiler as a file, which compiles its own source: +10.3 %.** Both compilers on both sources show its three parts: the larger source needs 3.9 % more instructions, and the changed compiler 0.7 %
  more on the same source. The rest is one more search for free memory, because the run crosses the limit at which the next search starts. The largest memory is 3.0 % smaller for the same reason.
- **The first entry on GitHub was red in `servers`, `store`, `loads` and `queries`.** The random programs of these kinds showed three gaps. A function with a step that can break a condition did not ask for the result type of the
  condition, so the server in the language did not find this caller. `uses` gave no line for such a step. And the check of a condition that names an abstract type did not note the uses of fields with a number, so the saved text lost the
  number. Each one has a test now. These kinds did not run here on the merged code before the entry, and the list of the entry found it.
- **The seed in git is 4.4 % larger,** with 3,851 functions in place of 3,728. This has the share of the other changes since the last seed too, and nobody measured the shares apart.
- **Trials with wrong code:** 17 faults, one after another, each make `StructCheckTest` fail. Two of them are new: a check before an operation of the language, and a call that selects its method and does not take `reads_only`
  from the set of its function.

## 24. Step 10: the design

Fact 7 gives two numbers for a method: how many calls can wait inside a call of it, and how many bytes such a call can make. **That there is no bound of time is the decision of the owner (2026-12-24).**
Everything else below is a proposal of the assistant, inside section 8, **which the owner approved on 2026-12-24**, with its two main choices: the limit of the depth says how deep a method runs inside itself,
and the memory counts the bytes that a call makes.

```julia
function get_sum(node::Node)::Int
    declares(ends, depth = 50)                       # new: at most 50 calls of `get_sum` wait inside each other
    sum = node.value
    for child in node.children
        sum = sum + get_sum(child)
    end
    return sum
end

function get_double(node::Node)::Int                 # `explain`: at most 51 calls deep, this one and those of `get_sum`
    return 2 * get_sum(node)
end

function copy_items(items::Vector{Int})::Vector{Int}
    declares(makes, bytes = 8 * length(items) + 48)  # new: a call makes at most so many bytes
    return copy(items)
end
```

**Why there is no bound of time.** The decision of the owner, with the reasons that the assistant gave:

- **A time depends on the machine and on its load.** The same program then keeps its declaration on one machine and breaks it on another one. A result of a test must hold on each machine, and
  [decision 138](../../documentation/design/architecture-decisions.md#138-a-method-declares-that-it-ends-with-a-measure-and-a-condition-calls-only-methods-that-end) rejected a limit of the time for this reason.
- **The run has a limit already:** a test has 1 s of processor time, and a request gives its own limit.
- **The two other bounds hold on each machine,** because they count calls and bytes.

### The depth of the calls

**What the number says.** It is the largest number of calls of methods that can wait on one stack inside a call of the method, with this call. A method that calls no other one has the depth 1.

- A call in a condition counts, at each safety level, because a fact is data of the program. A call of a closure counts too. An operation of the language that needs no method, such as `+`, does not count.
- A C function does not count, because it is no method. The run keeps a reserve of the stack for it. *Changed at the build:* the first form of this section counted it as one call.
- The function of a new task does not count, because a task has a stack of its own.

**How the compiler finds it.** Without a cycle, the depth is 1 more than the largest depth of the called methods. It is unknown behind a call that selects its method when the program runs, and in a cycle of
calls that no limit cuts. The answer names the cause, as for each other fact.

**The declaration says how deep a method runs inside itself, and not the whole depth.** `declares(ends, depth = 50)` stands in a method of the cycle, in the place where `measure` stands today.

- **The compiler adds the rest itself.** When the methods with a limit cut each cycle of calls among the methods of the cycle, the depth of the cycle is known. With `n` as the sum of the limits, and `p` as the longest way through the
  other methods of the cycle, it is at most `n + (n + 1) * p`, and then the depth of the methods outside of the cycle. *Closer at the build:* a call of a method with a limit starts with this method, so it is `n + n * p`. For another
  method of the cycle, the way that starts at it comes before, and not the longest one.
- **It is a second way to say that a method ends.** A method that runs at most 50 times inside itself ends, when its loops end and each other call ends. So a tree without a number for its height needs no measure.
- **A method has a `measure` or a `depth`, and not both.** A measure depends on the arguments, so it gives no number to a caller. The limit is a number, or a constant of the program.
  *Added at the build, a proposal of the assistant:* the number is from 1 to 1,000,000, and each other one is an error. The depth 0 allows no call at all, and a stack of 8 MB is full long before 1,000,000 calls.
- **Level 2 checks it with the record of the measure.** The first call keeps the limit in its record, each call inside it keeps 1 less, and the run ends before the call number 51. So the 64 groups, the exceptions, the tasks and
  the check in stock Julia stay as they are, and only the text of the reason is new. The check also holds for a call that selects its method.
- **Rejected: a declaration of the whole depth,** which section 8 names with "a count of calls". Each method below the call must then count its calls, so a declaration changes the code of methods that declare nothing. Today
  the code of a method comes from its own text. And a new helper function, far below, would break the declaration.
- **Rejected: a limit for the bytes of the stack.** The size of a frame depends on the machine code and on the safety level. It can come later, from the depth and the frames.

### The memory

**What the number says.** It is the largest number of bytes that a call takes for new values until it comes back, also of those that a search gave back in the meantime. So it speaks about the bytes that a
call *makes*, and not about those that it *holds*.

- **`makes_nothing` is the same fact with 0 bytes.** So the word is `makes`, as `throws` stands beside `throws_nothing`, and the machine counts the bytes already.
- **An arena needs this number.** Nothing in an arena becomes free before its end, so the bytes that a block makes are the room that it needs
  ([memory without a search](../../documentation/design/memory-without-a-search.md#an-arena)).
- **Rejected: the largest number of bytes that live at one time.** The run knows it only after a search at each new value. It also depends on when a search starts.
- **The limit of this choice:** it does not show what stays after a call. The comparison `questions` showed on 2026-12-24 that a program keeps 25 to 32 MB for each edit, and no bound of this step finds such a fault. A bound for what
  stays is a fact that is not in the list of the owner, so this plan does not add it.

**How the compiler finds it.** It adds the bytes of each step that makes a value, and the bounds of the called methods. It adds both sides of an `if`, so the number can be too large and never too small. It is unknown when a step in a loop
makes a value, for `copy`, `push!`, a text and an array with a computed length, in a cycle of calls that makes a value, and behind a call that selects its method.

**The declaration:** `declares(makes, bytes = ...)` with an expression of the arguments, which follows the rule of a measure.

- **The run computes it at the start of the call,** and compares it with the bytes at each end of the method, as for `makes_nothing`. An exception that leaves the method skips the check.
- **A caller gets a number only when the expression is a number or a constant.** Else the bound of the caller is unknown, and the cause names the declaration. A proof of stage 4 can use the expression.
- **A declared number that is smaller than the computed one is no error,** because the computed one can be too large. When the declared number is larger, the declaration is not needed and gets a warning.
- **The bytes of other tasks count while the method waits,** because they run inside the call. So a wait makes the computed bound unknown, as it makes `makes_nothing` a no today.
- **The count must not depend on the place of an array.** Today `push!` takes less memory when the array is the last value in its page, and a traced run always moves the array. So the same call can count two different numbers. The machine
  must count an array that grows in its place as one that moves.
- **Rejected: only a number in the declaration.** `copy_items` has no such number.

### Where the numbers are

**The two numbers are no part of `ASK_SUMMARY`,** which changes P1 for this fact. The compiler computes them when somebody asks, from the local facts of each method that the method reaches.

- **The reason:** a yes or a no changes seldom, and a number changes with almost each edit. One new helper function would give a new summary to each method that reaches it, and each of these summaries would be solved again.
- **Rejected: two more fields in the summary.** Then the way of an edit does not stop at the first equal summary any more.
- **Rejected at the build: a question for each number,** as this section had it first. An edit gives a new answer to each kept question that it reaches. After one `explain`, each edit would then compute the numbers of all callers
  again, also when nobody asks for them any more. Without a question, the store needs no new form, and an edit costs nothing. A later use can get a question of its own.

### What the step can not give

Most methods with a computed depth or memory are small ones. On 2026-12-23, 424 of the 1,450 functions of the compiler were known to end, and each of them without a measure in its reach has a known depth. Of the others, 556 had a call that selects its method as the first cause,
and 311 a cycle of calls. So the first count of part 1 says how much the compiler finds itself.

### The parts

- [x] **Part 1: the depth without a declaration.** `explain --facts`, and the count for the methods of the compiler. *Done on 2026-12-24.*
  - **The compiler knows the depth of 1,220 of the 2,406 methods of its own program.** 314 of them call no other method, and the largest depth is 11.
  - **Each of the 1,186 others reaches a cycle of calls that nothing cuts,** and none has another reason. The program has 85 such cycles with 947 methods. The largest one has 707 methods, and 64 have one method, which calls itself.
    So one declared depth in a method gives a number to a few callers only: 117 of the 1,186 reach one cycle, and 1,001 reach more than three.
  - The numbers of all 2,406 methods take 0.013 s in stock Julia, when the store has the local facts.
- [x] **Part 2: `declares(ends, depth = 50)`.** The text, the rule, the fact `ends`, the check at level 2 in each kind of run, and the check in stock Julia. *Done on 2026-12-24.* The tests of the changed files pass, and
  16 rounds of `language` have no difference: 138,296 calls went as deep as the computed depth, none went deeper, and 91 calls ended their run because they were one too many.
  25 rounds of `questions` have no difference: 22 rounds with 40 edits, and 3 with 25 edits, because a process had only 3.8 GB. The second search gave the same depth for each method, 270 of them with a declared depth.
  The rounds with 75 edits run at the entry of the land.
  - The reason of a run is "`climb(Int)` declares `ends`, and more calls of it than its depth `MOST_CALLS` wait inside each other". It has the text of the depth, as the reason of a loop has the text of its measure.
  - A depth that rests on a declared one says so: `"from": "the declarations of the cycle of calls"`, and for a caller `"from": "a promise in what the method calls"`. The fact `ends` had "the measures of the cycle of calls",
    and it has the same new words, because a cycle can have both.
  - The way to the reason of an unknown depth goes through a cycle that a depth cuts, to the call outside of the cycle that is the reason.
  - The search for the cycles gives all sets of methods, each after the sets that it calls (`find_call_sets`). So one walk through the sets gives the depths, and no round starts again.
  - **Random faults in `compiler/Bound.gl` show what the tests find.** Of 49 different faults, QuestionTest found 34. The 15 others:
    - 36 and 51 had no test: a cycle in which the search comes to a method before the methods that it calls, so it needs a second walk. QuestionTest has such a cycle now, and finds both.
    - 2, 19, 37, 57 and 60 change nothing, because the numbers of the sets are only compared, a called set always has the smaller number, and a place is never negative.
    - 32 changes nothing, because the searched step always exists.
    - 22, 26, 28, 29, 43, 55 and 58 are in the two functions that only the server calls, and a random fault does not reach the process of the server. So NewServerTest ran in a
      copy of the project with each of them. Without a fault it passes, and it finds six of them. Fault 29 changes nothing: it removes a condition that each caller keeps.
    - *`test/run-faults.jl listed` can not show this today.* It takes the memory limit of a test file from a run in the project itself, and in a copy the test also builds its server. So each fault goes over the limit
      and counts as found, also fault 29, with which the test passes.
  - **A method with type parameters** came with the merge of `exact-types` (d838276b). *A proposal of the assistant:* each exact code has a depth of its own, in the answer and in the check of the run, as it has a measure of its
    own already. So `sum_parts` of a pair of pairs is no cycle of calls. The check in stock Julia counted all types of a method together, also for a measure, and ended a run that Giulia ends with a result. It has the types in
    its key now. *Rejected:* one count for all types of a method in both. Then the run ends calls that the compiler knows as correct.
- [x] **Part 3: the memory.** `explain --facts`, `declares(makes, bytes = ...)`, the check, and the count of an array that grows. *Done on 2026-12-24.* The changed test files pass. No difference in 9 rounds of `language`, 6 of
  `conditions`, 5 of `questions`, and one each of `queues` and `memory`. The rounds of `questions` had 25 or 40 edits, and five more went over the 3.8 GB of a process, so they say nothing. A process of the merged compiler has 2.8 GB before its
  first edit.
  - **The compiler knows the bytes of 664 of the 2,664 methods of its own program:** 603 make nothing, and 61 make up to 1,040 bytes. Of the 2,000 others, 1,435 come to a value that a loop makes, and 554 to a value whose size only the
    run knows. So a number for the callers needs a declaration in most cases, and a bound for the passes of a loop would give the most.
  - The numbers of all these methods take 0.02 s in stock Julia when the store has the facts, and 1.7 s with the summaries.

  *What the build decided, each one a proposal of the assistant:*
  - **A declared number counts only where the compiler finds no smaller one.** In a cycle of calls it cuts the cycle, and there it counts in each case. A cycle without one that makes a value is unknown.
    *Rejected:* the declared number in each case. Then a caller has a worse number than the compiler knows, and the number is a promise without a need.
  - **A number or a constant is above 0.** A 0 is the word `makes_nothing`, so it is an error with this hint. A sum above 2^48 bytes is unknown, so no sum is too large for an `Int`.
  - **The count starts before the boxes of the variables that a closure shares.** It started after them, so `makes_nothing` did not see these boxes at level 2, and only the compiler counted them.
  - **An array that uses the places of its dropped elements again counts 0 bytes.** A normal run takes no memory there. A traced run moves the array, so its machine leaves these bytes out.
  - **An array that grows in its place counts all bytes of its new room,** as an array that moves.
  - **These steps have unknown bytes:** the boxes of a `with`, a tuple whose open parts the run puts together, a tuple with names from the run, an array of a computed length, `copy`, `push!`, a text, a task and a `catch`.
  - **A method that keeps `makes_nothing` and breaks its set** has the number of its own steps, and its callers read 0, as for each other fact.
  - **The check of the machine code** (`find_memory_differences`) adds the sizes in the code of each method, and compares them with the bytes of its own steps. So a step that the compiler forgets is a difference, also when no run
    comes to it.
- [x] **Part 4: the proof and the measures 1 to 4,** the documents and the decision. *Done on 2026-12-24. The records of the measures come with the last merge of `main`.* The documents and [decision 191](../../documentation/design/architecture-decisions.md#191-a-method-declares-how-deep-its-calls-go-and-how-many-bytes-a-call-makes) are written.
  - **Measure 3** ([declaration-costs.jl](../../probe/declaration-costs.jl), median of 9 runs, on a machine with other jobs). The ratio is above 2 for a method with almost no work, as for the older declarations. The costs stay below the proposed
    limit of 3 ns for each call.

    | Program | Level 2 | Level 0 | Ratio, and the cost of a call |
    |---|---|---|---|
    | `depth-self`: 57,300,000 calls of a method that calls itself two times, with a depth | 0.094 s | 0.039 s | 2.43 times, 1.0 ns more for each call |
    | `ends-self`: the same method with a measure | 0.091 s | 0.037 s | 2.46 times, 0.9 ns more for each call |
    | `bytes-open`: 100,000,000 calls of a method with `makes` whose call selects its method | 0.435 s | 0.169 s | 2.57 times, 2.7 ns more for each call |
    | `makes-open`: the same method with `makes_nothing` | 0.432 s | 0.169 s | 2.55 times, 2.6 ns more for each call |
    | `bytes-copy`: 10,000,000 copies of an array of 100 numbers, whose bytes the declaration computes from its length | 0.414 s | 0.389 s | 1.07 times, 2.5 ns more for each call |
  - **Measure 1 holds:** the check of each definition of the compiler takes 0.87 s, the local facts 0.29 s and the summaries 1.47 s, the median of 3 rounds. This is 2.0 times the time of the check, and the limit is 3
    times. At d838276b it is 2.0 times too.
  - **Measure 4 holds:** the machine code of the 388 functions of the language tests, which declare nothing, is the same text as at d838276b at each of the three levels.
  - **The exact run** against d838276b, on which this branch stands. It found two costs that the step did not need, and both are corrected: the growth of an array did the work of a traced run too (`TextWork`, 3.1 % more
    instructions, now 1.9 %), and the search for the cycles kept a set for each function of the program at each edit (2.1 % more, now 1.3 %).
    - **An edit costs 0 to 1.3 % more instructions,** and a program 0 to 1.9 % more.
    - **Three rows are more than 2 % worse,** because the source of the compiler is larger: the compiler as a file compiles its own source with 2.7 % more instructions and 2.5 % more memory, and `CompilerRounds` has 2.1 % more
      instructions. For the source of an older commit it is 0.7 %.
  - **`questions` with 75 edits:** 6 rounds have no difference, and a process takes 4.3 GB at most. The second search gives the same depth and the same bytes for each method.
  - **93 random faults** in the 41 functions of this step. The tests found 72 at first, and 79 with the new tests. Two of the others were in conditions that no run needs, so the code does not have them any more. The 12 that no test finds:
    - 14, 15, 27, 30, 34, 35, 43, 50 and 86 change nothing: they compare with a number that no value has, or change a value that nothing reads there.
    - 76 and 94 remove a `requires` that each caller keeps.
    - 51 changes the text "declares `outside_effect`" of a way. NewServerTest checks this text, but a random fault does not reach the process of the server.
  - **The new tests from these faults:** a struct with a short last field, an array of mutable structs, a tuple with names in an open place, a condition and a measure that make a value, a sum of exactly 2^48 bytes and a larger
    one, a declared number with an error of another kind, and a kept `ends` that rests on a promise.
  - **Six faults by hand,** five in `runtime/Machine.c` and one in the search of `compiler/Bound.gl`. The tests find all six, but at first four of them had no test that could find them:
    - The tests start a search after each 100 values, and with this setting no array grows in its place. LanguageTest now also has the settings of a normal start.
    - `explain` runs a test again only when it failed. So the test of a run that keeps its history has a wrong test now, whose methods make exactly the bytes that they declare.
  - **A fault that the session of the SDL2 work found in this step, repaired in 2bb2207b:** `explain` gave no first difference when only one of the two programs dropped the first elements of an array. A traced run now gives an array the same
    room as another run, and this room depends on the number of the dropped elements. So after a changed call, the comparison of the two runs gives both arrays the smaller number of them, as it does for the room. ExplanationTest has
    the check, and nobody ran this file after the change of the machine. **Rejected: a room that does not depend on the dropped elements in a traced run,** because an array then grows at other calls than in another run, and its method counts
    other bytes also when no changed function used the array. One limit remains: an array that a changed function left with another room can grow earlier in the report.
  - **A fault that an adversarial test found, older than this step:** a call of a struct without the braces of its type parameters, such as `Box(counter)`, gave no step to the summary, because the question was about the name in the
    text, and `Box` alone has no layout. So a method that writes through the new value kept `reads_only`, a condition could change the program, and the bytes of a new object that can change were 0. Now `makes_struct` in
    `compiler/Selection.gl` asks for the type of the call, as the writer of the machine code does, and the steps of a function and the checks of a `maintains` both use it.
    - **The machine code of step 9 was wrong too.** At level 2, a function that gives the array of a struct to a method checks its `maintains` only when the facts say that the method can change the array. The run missed the check when the method changed the
      array through `Boxed(items)`. StructCheckTest has this case. The machine code of step 10 reads no computed fact.
    - The random programs of the held objects had no struct with type parameters, so `language` could not find this. They have one now, and LanguageTest finds the fault.
    - **Rejected: a question about the type family of the name.** A name can also be a constant such as `const Other = Box`, or a slot in a made tree.

**The proof.**

- **The depth:** the random programs of `language` count their waiting calls in stock Julia. The largest count is never above the computed depth. `questions` compares the depth of each method
  with that of a second search, which walks through the calls.
- **The memory:** each method of a random program with a computed bound declares it, so a run ends when the compiler was wrong. The bound is 0 exactly when `makes_nothing` is a yes.
- **The fault of 2026-12-24 shows why the proof needs the machine code too.** `makes_nothing` was a wrong yes for a tuple whose part gets a box in a field that only the run finds (repair 09a681f8). A forgotten step also makes a bound too
  small. So the check that compares the fact with the steps of the machine code compares the bytes of the steps with a known size too. Part 3 needs this repair, so the branch has the merge of d838276b, which holds it.

**Not in this step:** a bound of time, the bytes of the stack, the bytes that stay after a call, a limit for a request and for an executable, and `depth` and `bytes` as words of a `keeps`.

## 25. Step 12: the proof and the measures, the design

*Written on 2026-12-24, before the work. It is a proposal of the assistant, inside section 10.* Most of the proof exists, because each step added its checks to the random comparisons. So this step closes the
gaps, runs the comparisons on the final `main`, and writes the report.

**What exists.** GitHub runs all comparisons each night. The scheduled run of 2026-12-24 was on aa2bcbf3, which has the steps 1 to 9. `questions` and `again` had no difference there. `language` had 1 red seed, `memory` 1,
`conditions` 7, `structs` 2 and `tasks` 2. The commit d2abe1e2 says that three of the seeds of `conditions` were a fault of the test. Nobody checked yet which of the others are a fault of a fact.

**The gap.** A random comparison says nothing about a form that its programs do not have. This is how the fault of `Box(counter)` stayed hidden in step 9. The programs whose facts stock Julia checks
(`RandomLanguageProgram.jl` and the objects of `KeptObjects.jl`) have no `catch`, no `Ref`, no scoped value and no task. The comparisons `scopes` and `tasks` have such programs, but they compare only the results.

- [x] **Part 1: the four forms.** The random programs of objects get `catch`, `Ref`, scoped values and tasks, and stock Julia checks the facts of their methods. For each form, a fault on purpose shows that the check finds it.
- [ ] **Part 2: the rounds.** The night run on GitHub makes them on a commit with part 1: `questions`, `language`, `conditions`, `again`, `memory`, `structs` and `tasks`. Each red seed gets a cause. A fault of a fact is repaired here, and
  another one goes to the session of its part. *The 13 red seeds of the night run before part 1 have their causes, below. The night run on `main` makes the rounds with part 1 after the land.*
- [ ] **Part 3: the measures 1 to 3** on the final `main`, with the probes `fact-costs.jl` and `declaration-costs.jl` and the test of measure 2.
- [ ] **Part 4: the report** in this section. Then the plan moves to `plan/done/`.

**Measure 4 can not run again against the code before this plan,** because other plans changed the machine code since then. Each step from 7 to 10 compared the code with that of its own base. The report names these results.

**The change after the call (fact 11).** Section 10 wants a test that changes each fresh result. Step 8 replaced it: stock Julia counts the references to the result after each call, which also shows a second
reference that the program never reads. So this step adds no such test.

### Part 1: two faults of the facts, and one rule for the scoped values

The first programs with the four forms found two faults, which `main` has too (333bbd99):

1. **A task that a `with` makes keeps the values of the `with`,** and the facts said that nothing keeps them. In this method, `keeps_nothing` was a wrong yes:

   ```julia
   function make_task(item::Item)::Task
       return with(() -> Task(() -> nothing), CURRENT => item)
   end
   ```

2. **A method with a true `declares(reads_only)` can give the object of a scoped value.** A caller that changed this object got the fact "reads only", so a `requires` could call it. The condition then changed the
   object at the safety level 2, and not at the level 0, so the program had two results:

   ```julia
   function get_current()::Item
       declares(reads_only)
       item = CURRENT[]
       if item isa Item
           return item
       end
       return Item("new")
   end
   function rename_result!(item::Item)
       found = with(get_current, CURRENT => item)
       found.name = "other"
   end
   ```

**The cause of both:** a read of a scoped value gave an unknown object, and nothing in a summary said that a method can reach the values of a `with` of its callers.

**The rule, a proposal of the assistant:** the scoped values that are active at a call count as one more argument of each method. [Decision 159](../../documentation/design/architecture-decisions.md) has it with the
rejected alternative. A summary now knows 30 arguments in place of 31, and the 31st place belongs to the scoped values. Two results get more exact: a method that only reads the object of a scoped value has `reads_only`,
and one that changes it has a `no` in place of an unknown, with the text `an object of a scoped value` in `changes`.

A summary also names the scoped values that the method can reach. Without the names, a method that gives its own new array with a `with`, and whose callee changes this array, has a
`no`: the compiler can not say that the `with` hides the value of the caller. This `no` would refuse a true `declares(reads_only)`. With the names, the fact of this method is `yes`.

**The random programs.** Each program has each of the four forms with the chance 0.4: its methods, its types, and random statements with it, such as a `try` around random statements or a `with` whose block is random.
The check in stock Julia now also reads the arguments after a call that throws, the parts of a `Memory`, and what a task holds: its function, its result and its scoped values. A `fetch` or a `wait` makes the objects of a
method unknown, so only `run_objects` calls the methods with them. For each form, a summary that says too little about its methods gives a difference. The programs
have two scoped values with objects. A wrong rule in the compiler, where each `with` hides all scoped values and not only its own, gave a difference in 2 of 12 programs. 400 programs with the right rule had none.

**The checks of the merged code** (59dd4a76, with main a5975da4 and equal-and-hash bead666e): the test files of the change pass, but `CloneTest`, which needs a new seed. `questions` with 3 rounds and `conditions` with 3
rounds have no difference, and `comparison/compare.jl language` has none. Before the merge, `language` with 4 rounds, `scopes` with 6, `tasks` with 4, `memory` with 2 and `structs` with 4 had none. The check of each
definition of the compiler takes 1.05 s, the local facts 0.33 s and the summaries 1.84 s, the median of 3 rounds on a machine with other work. This is 2.06 times the time of the check, and the limit is 3 times. After step 10
it was 2.0 times.

**The rule refused true declarations, and `NewServerTest` found it** in the shared trial of 2026-12-25. `count_shape!(shape::Shape, counter::Counter)` declares `writes, counter` and calls a method that only the run selects. Its caller
was refused with a true `declares(writes, counter)`, and so was a method with its own new counter and `declares(reads_only)`:

```julia
function count_all(box::Box)::Int
    declares(reads_only)                     # true, and the compiler said: can change an object of a scoped value
    counter = Counter(0)
    return count_box!(box, counter)          # calls count_shape!(box, counter)
end
```

The compiler does not know what `count_shape!` puts into the counter, so after the call the counter can hold the object of a scoped value. The solution then counted this object as one that the same call changes. Three repairs,
proposals of the assistant, with their reasons in [decision 159](../../documentation/design/architecture-decisions.md):

- What a call itself puts into an object does not count for its own changes, but in a loop. This also makes the facts about arguments more exact: a method that gives a `mutable` argument and its own counter one time to `count_shape!`
  is known to keep `reads_only`.
- A second call, or a loop, can find the object there, so the first repair does not help it. The new input `ASK_SCOPED_VALUES` lists the scoped values of the program, and a method whose calls the compiler does not know reaches
  only those with an object that a write can change. So a program without such a scoped value has no refused declaration.
- **Fault 86, which `main` has too:** the steps in a loop that calls `iterate` had no mark that they repeat. So the compiler said that a call makes 16 bytes when the loop makes a value of 16 bytes in each pass. Now it says
  that no number is known.

**The cost,** for the source of the compiler with 2,992 methods, counted in instructions before and after the repair: the summaries need 41.59 G in place of 41.02 G (1.4 % more) and 395 MB in place of 384 MB. The check of the
definitions (10.20 G) and the local facts (3.54 G) stay the same.

**The checks:** the callers above are tests now, with one call, with two calls and in each kind of loop, in a program with and without such a scoped value. 150 new random object programs have no difference.

**What stays:** in a program with such a scoped value, a second call of `count_box!` with the own counter is refused with `declares(reads_only)`. The method can really change the object of the scoped value there.
A direct second call of `count_shape!` is accepted as a promise, by the rule of [decision 123](../../documentation/design/architecture-decisions.md) for a call of a method that declares.

**A limit that this part found.** At the safety level 2, the run compares the content of the arguments at the start and at the end of a method that declares `reads_only` or `writes`. It does not look at the scoped values.
So the run ends for the call `run_action(Action(() -> rename!(item)))` below, whose value changes an object of the argument, and not for `run_action(Action(rename_current!))`, whose value changes the object of `CURRENT`:

```julia
function run_action(action::Action)::Bool
    declares(reads_only)
    action.run()
    return true
end
```

A condition can not reach such a call, because the compiler can not say that a call of a value ends. **Proposal of the assistant, not built:** the check also takes the content of the scoped values with an object that are active
at the start of the method. This is a new check of the run, so it needs the word of the owner.

### Part 2: the red seeds of the night run on aa2bcbf3

The run 51536382228 had 13 red seeds in the seven kinds of this part. Each of them has a cause, and none is a fault of a fact. Each seed ran again with the comparison files of its night and the named repair, and then had
no difference. All repairs are on `main`.

| Kind | Seeds, after 202612240 | The cause | The repair |
| --- | --- | --- | --- |
| `language` | 041 | the test: the rule for two methods of which only Julia finds a winner did not know an exact named tuple | 31f1cc28 |
| `memory` | 011 | the test: the own `show` of an exception is newer than the function that calls it | 3eaae906 |
| `conditions` | 027, 039, 085, 091, 099, 100, 135 | the test: one of its two texts left out the set of a function, and a `requires` with a call that selects its method is valid only with this set | d2abe1e2 |
| `structs` | 284 | the run: a `catch` must end the error about a value with a broken condition | 2bbf4ee4 |
| `structs` | 720 | the test: the model counted the elements at the throw, and the run counts them at its end | d92a712d |
| `tasks` | 206, 395 | `explain`: a run that ends in a task without a call gave a fault in the server | 3870fc05 |
