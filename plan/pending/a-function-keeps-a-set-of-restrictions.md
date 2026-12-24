# A function keeps a set of restrictions

> **Status (2026-12-24):** approved by the owner on 2026-12-22, with its proposals P1 to P7 (section 2), after a discussion on the same day. Step 1 is
> done: a method keeps a set ([section 15](#15-the-text-and-the-store-as-built) to [section 17](#17-the-proof-as-built)). Step 2 is done
> too: a function keeps a set, and a call that selects its method relies on it ([section 18](#18-step-2-as-designed)). Step 4 is done
> ([section 19](#19-step-4-as-designed)): the two sets of the language have their one rule. Step 3 is open, and it waits for part 2 of the closures.

## 1. The goal

An agent that writes a function often knows which part of the language is enough for it. A sort needs no file, no process and no call that selects
its method when the program runs. Today the agent can not say this in a form that the compiler holds:

- **The compiler computes a fact, and nothing keeps it.** A later edit makes the fact a no, and no error says so.
- **A `declares` is a promise.** It counts only where the compiler gives `unknown`. The levels 0 and 1 trust it, and a `declares` that the compiler
  does not need gets a warning.
- **A call that selects its method when the program runs is `unknown`** for each fact, whatever its methods do.

The idea of the owner: a program defines sets of restrictions, and each function says which set it uses. Each set is a smaller language. The compiler
refuses a function that leaves it, so nobody must find out later what the function can do.

This plan answers one question:

**Can a function name the part of the language that is enough for it, so that the compiler refuses each edit that leaves this part, and each caller
can rely on it without the body?**

## 2. What is decided

| Decision | Source |
|---|---|
| A program defines named sets of restrictions, and a function says which sets it keeps | the owner, 2026-12-22 |
| A violation is always an error. This includes a restriction that the compiler can not show | the owner, 2026-12-22 |
| A function has a set, and a method can have a larger one | the owner, 2026-12-22 |
| A function that comes in as an argument must keep the set too | the owner, 2026-12-22 |
| `exact_types` is a restriction. It is the one fact of this plan that is not among the eleven facts of the owner | the owner, 2026-12-22 |
| `ends` stays strict, and `Algorithm` leaves it out. An agent adds it where the end of a method matters ([section 14](#14-the-results-of-the-probe)) | the owner, 2026-12-22, after the probe |
| **P1.** A restriction only forbids. The same text gives the same result with and without its set, and the same machine code (section 4) | proposal |
| **P2.** One rule checks all restrictions, and it reads the facts of the summary. No other part of the compiler asks for a set (section 5) | proposal |
| **P3.** A fact that rests on a promise does not count for a set. So the summary says whether a yes rests on a `declares` in its reach (section 5) | proposal |
| **P4.** A callee without a set is accepted when the compiler shows the fact. So an agent writes a set where it wants a limit, and not on each function (section 5) | proposal |
| **P5.** A set is a constant, `const Algorithm = restrictions(...)`. The set of a method and of a function is a part `keeps` of its thing (section 6) | proposal |
| **P6.** A call that selects its method when the program runs has the facts of the set of the function, and no other facts (section 7) | proposal |
| **P7.** The rules for a condition and for a test become two sets of the language. These two accept a promise, as they do now (section 9) | proposal |

## 3. An example

```julia
const Algorithm = restrictions(no_outside_effect, exact_types)
const Query = restrictions(Algorithm, reads_only)      # a set can hold another one

function find_largest(items::Vector{Int})::Int
    keeps(Query, ends)                                 # the end of this method matters, so it adds a word to the set
    largest = items[1]
    for item in items
        if item > largest
            largest = item
        end
    end
    return largest
end
```

An agent then adds the line `write_line("a new largest item")` to the loop. The edit gives an error at this line: "`find_largest(Vector{Int})` keeps
`no_outside_effect` of `Query`, and this call has an effect outside of the program: `write_line(String)` calls the C function `write`".

A function with more than one method:

```julia
keeps(area, Algorithm)                                 # each method of `area`, also one that comes later

function area(shape::Circle)::Int
    return 3 * shape.radius * shape.radius
end
function area(shape::Square)::Int
    keeps(reads_only)                                  # this method keeps `Algorithm` and `reads_only`
    return shape.size * shape.size
end
```

## 4. The restrictions

A restriction is a fact of a method that must be a yes. Its word is the word that `declares` uses for the fact.

| Word | The method and all that it calls | From |
|---|---|---|
| `no_outside_effect` | reach no C function without the pure declaration | fact 5, on `main` |
| `reads_only` | change no object of the arguments, and not the memory of the run. A write to a value that the method made is allowed. | fact 2, on `main` |
| `ends` | end: each loop has a last pass, and no cycle of calls is left | fact 1, step 4 of the facts, on a branch |
| `exact_types` | have no step whose cost depends on a type that only the run knows | this plan |

**`exact_types`** is a no for a method with one of these steps, or with a call of a method that has one:

- a call that selects its method when the program runs
  ([decision 106](../../documentation/design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs));
- a value that gets a box, such as a number in a place of an open type
  ([decision 100](../../documentation/design/architecture-decisions.md#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box));
- a `hasmethod` that asks the run process, and, found while the assistant built it, a `===` of two values of open types and an `objectid` of a value whose type is open.

A method that keeps it can still have a value of an open type, test it with `isa` and use it after the test. The compiler sees each of these steps, so
the fact is `unknown` only for a method with an error, and no `declares` exists for it. Three plans add a step to the list: a call of a function value
([plan of the calls](a-call-selects-its-method-when-the-program-runs.md), step 3), general code for a type parameter (its step 4), and a field that is
found by its name ([fields by name](a-field-is-found-by-its-name.md)). The last one is built (2026-12-23): its step names the field that the run finds.

**The other facts.** Each later step of the plan of the facts brings its fact with a word: the same result, faults, allocation, bounds, shared state.
A word without a value is then a restriction too, with no more work than its line in the table of words. This plan waits for none of them.

**What is no restriction (P1).** A setting that changes what the same text does, such as an overflow with another result, an index without its check,
or a fault that ends the process. The same function then has two meanings, and a copy of a small function into its caller mixes them. The checks of a run
have their safety level ([decision 113](../../documentation/design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)).

## 5. The rule

**The set of a method** has each word of its own `keeps` and each word of the `keeps` of its function. For each word, the summary of the method must have
a yes that rests on no promise. The rule is one of the rules that need facts, so it runs in `ASK_FUNCTION`, after the check of the body
([decision 117](../../documentation/design/architecture-decisions.md#117-the-answer-about-a-method-has-two-layers-the-check-of-its-body-and-the-rules-that-need-facts)).

- **The error** stands at the step that is the cause. It names the word, the set that brought it, and the way to the last cause, as
  `explain --facts` shows it.
- **A caller reads the set of its callee.** For a word in the set of the callee, the caller has a yes. When the callee breaks its set, the error stands
  at the callee one time, and not at each caller too. A program with this error runs no test that reaches the callee.
- **A callee without the word** gives its own fact, as today (P4).
- **`ends` is different in a cycle of calls.** With the other words, a method can rely on each callee, because each step of a run belongs to one method that
  the rule checked. With `ends`, two methods that call each other could rely on each other and never end. So a call inside a cycle does not read
  the set of its callee for `ends`.
- **A promise does not count (P3).** Today a method that calls a method with `declares(no_outside_effect)` has a plain yes, and nothing says that it
  rests on a promise. The summary gets this mark for each fact. The mark goes up through the calls, and `explain --facts` shows it.
- **A measure is a promise too,** until stage 4 of the conditions proves it. So `declares(ends, measure = ...)` does not help a method that keeps `ends`.
  Its way out is a `for` over a range with a `break`.

**The reach of an edit.** A new body of a callee can change the summary of each caller, and the compiler computes these summaries again, as today. But a word
in the set of the callee stays a yes, so the rule of no caller runs again for it. An edit of a set runs the rule again for each method that keeps it.

**The cost of a program without a set.** The set of a method is a part of its local facts, and the summary holds it, as it holds a `declares`. So a caller asks no new
question for a callee. Only a method asks for the set of its function.

**Rejected:**

- **A compiler with parameters,** whose parts each ask whether a construct is allowed. One forgotten place makes a proof wrong, and each combination needs
  its tests. The rule over the facts sees the steps of the body after the compiler added its own, such as a box or the code for a keyword.
- **A set that each callee must name.** One set then spreads over each function that it reaches, as `const` does in C++.
- **`unknown` is a warning.** The owner decided that it is an error.

## 6. The text and the store

| Form | What it is |
|---|---|
| `const Algorithm = restrictions(no_outside_effect, exact_types)` | a set. Each value is a word of the language or the name of another set. A circle of sets is an error. |
| `keeps(Algorithm)`, `keeps(Algorithm, reads_only)` | a statement at the start of a body, after each `declares`. It is a side part of the method, as `requires` and `declares` are. |
| `keeps(area, Algorithm)` outside of a function | the part `keeps` of the thing of the function `area`. The text of a group shows it before the first method of `area` in this group. |

- **A set is a constant,** so its name, its place, a rename, `uses` and a merge need no new code. It has no value in the program, so an expression that
  reads it is an error.
- **A part of its own** means that a merge takes a new body from one branch and a new `keeps` from the other one, and that `compare` shows each change of
  a set. So a person sees when an agent took a restriction away.
- **A merge can break a set.** One branch adds a word, and the other one adds a method that breaks it. The check of the merged program gives the error at the
  method.
- **Stock Julia** runs a program without its sets. The three forms are correct Julia, and
  [ConditionChecks.jl](../../src/ConditionChecks.jl) takes them away, as it does with `declares`.
- **The words `keeps` and `restrictions`** can then be the name of no variable and no function, as `declares`.
- **The store** gets the part `keeps` and another computed table `contents`, and the seed is made again. The part has a number below 100, so an older server gives an
  error at the use of a method with a set ([the four rules](a-store-takes-a-new-version-of-giulia.md#2-what-is-decided)).
- **Limits:** a method with keywords has no `keeps` of its own, as it has no `declares`, but the set of its function covers it. A struct has no set for its
  methods, and each of these methods can have one.

## 7. A call that selects its method when the program runs

The call `area(shape)` with `shape::Shape` has the facts of the set of `area`, and `unknown` for each other fact (P6). A new method of `area` must keep the
set, so its error stands at the new method. The callers stay as they are.

- **Why not from the methods of today:** the compiler knows which methods can fit. But a new method then gives an error to a caller far away, and each caller
  is computed again.
- **`exact_types`** gets no yes from such a call, because the call itself is the step that breaks it.
- **The cycles of calls get an edge** from such a call to the function, and one from the function to each of its methods. Without them, a method of `area` that
  calls its own caller makes a cycle that `ends` does not see. The node of the function keeps the answer of each caller when a method comes.
- **The open question of step 4 of the facts** asks how a condition can call a method that makes such a call. The set of a function answers it for each function
  whose methods all keep one. Way C of that question, a declaration of a method that binds each more exact method, also covers a function such as `show`, whose
  methods have little in common. The owner decides that question there, and this plan does not need the answer.

## 8. A function as an argument

This step needs functions as values, which part 2 of
[the closures](a-call-selects-its-method-when-the-program-runs.md#the-parts) brings.

```julia
function sort_names(items::Vector{Item}, by::Function)
    return sort(items, by)                             # error when `sort` keeps `Algorithm`: nothing says that `by` keeps it
end
function sort_names(items::Vector{Item}, by::Function)
    keeps(by, Algorithm)                               # the argument keeps it, and the callers of `sort_names` must show it
    return sort(items, by)
end
```

- **In the method that gets the function:** a call of an argument with the type `Function` has the facts of the set of the method, and of the set that `keeps(by, ...)`
  gives to the argument.
- **At the call:** each function that goes into such an argument must keep these words. A closure has no `keeps`: the compiler shows its facts from its body. The
  name of a function has the facts of the set of the function, as in section 7. An argument of the caller has those of the first rule.
- **A function from a field, an array or an open type** is `unknown`, so it is an error in a method that keeps a set.
- **`ends`** needs one more edge in the cycles: from a method that gives a function away to this function. And a call of an argument that itself gets a function is
  `unknown` for `ends`. The two cases that this must refuse are a function that gives itself to `sort`, and `f(f)`.
- **`exact_types` and a function argument do not go together yet.** The call `by(item)` runs through the description of the closure, and a number in it gets a
  box. So a `sort` with `by::Function` can not keep `exact_types`. With a type parameter, `by::F` and `where {F}`, its exact code calls the closure directly.
  Step 4 of the plan of the calls brings this. Until then, the set of such a function leaves `exact_types` out.

## 9. The rules for a condition and for a test

The compiler has two such rules today. A condition only reads, has no effect outside, and after step 4 of the facts it ends. A test has no effect outside.
They become the words `condition` and `test`: sets of the language, which stand for these restrictions, and which the one rule checks.

- **They accept a promise,** as they do now
  ([decision 123](../../documentation/design/architecture-decisions.md#123-a-method-declares-what-it-changes-and-the-declaration-counts-where-the-compiler-can-not-say)), because level 2 checks it. So each
  program that is correct today stays correct.
- **`keeps(condition)`** in a method shows without a promise that each condition can call it, and an edit that breaks this gets its error at this method.
- **`declares(outside_effect)`** stays the way out for a test.

## 10. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and its commits.

- [x] **Step 1: a set on a method.** It needs step 4 of the facts. Four parts:
  1. *The probe,* before any other code. **Done on 2026-12-22, [section 14](#14-the-results-of-the-probe).** The assistant writes a set for 50 methods of the compiler, at random with a fixed seed, from their names, arguments and
     comments, without their bodies. The probe then compares each set with the facts, for each word: right, broken by the method, or true but not shown by the
     compiler. This measures the assumption that an agent knows which set is enough.
  2. *The text and the store:* the three forms, the part `keeps`, its merge, and the computed table `contents`. **Done on 2026-12-22, [section 15](#15-the-text-and-the-store-as-built).**
  3. *The rule:* the mark of a promise in the summary, the fact `exact_types`, the rule with its errors, and `explain --facts`. **Done on 2026-12-22, [section 16](#16-the-rule-as-built).**
  4. *The proof,* the measures and the seed. **Done on 2026-12-23, [section 17](#17-the-proof-as-built).**

  *Done when* each word has a test with an edit that breaks it, in the method itself and in a callee, a promise in the reach gives an error, and two methods that
  call each other can not keep `ends`.
- [x] **Step 2: a set on a function.** **Done on 2026-12-23, [section 18](#18-step-2-as-designed).** It needs step 1. The part `keeps` of a function, the facts of a call that selects its method, and the edges of the cycles.
  *Done when* a new method that breaks the set of its function gets the error and no caller is checked again, and a cycle through such a call does not keep `ends`.
- [ ] **Step 3: a function as an argument.** It needs step 2 and part 2 of the closures.
  *Done when* each rule of section 8 has a test, and the two cases for `ends` are refused.
- [x] **Step 4: the sets `condition` and `test`.** **Done on 2026-12-24, [section 19](#19-step-4-as-designed).** It needs step 1, and it can come before step 3.
  *Done when* the two old rules are gone from the compiler, and each program of the tests has the errors that it had before.

## 11. The proof and the measures

**The proof.** The random comparison `questions` gets sets, with edits that add and take away words, and compares each answer with an empty store. The comparison
`conditions` runs programs that the compiler accepted: for each word with a check at level 2, the method also gets this check. A run that ends there shows a wrong
proof. For `exact_types`, the comparison `questions` reads the machine code of each method: a method with the fact has no selection, no box but that of a throw, and no question
to the run about a type, and a method with such a step of its own has one in its code. This reads each path of the code, and the count of a run, which the plan had first, only the paths
that a test takes.

**The measures.** The limits are proposals of the assistant.

| | Measure | Limit |
|---|---|---|
| 1 | the 50 methods of the probe: the words other than `ends` that are true for the method, and that the compiler does not show | at most one third. With more, the plan stops for the owner. |
| 2 | the machine code of a program with sets, against the same program without them | equal. **Holds:** 4 random programs, where each method keeps each word that the compiler shows for it ("a method keeps each fact that the compiler shows, and its machine code stays the same" in QuestionTest). |
| 3 | an edit of a program of 10,000 functions without a set, in instructions | no more than the step of [the guard](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md). **Holds:** the six rows of the guard for an edit in this program grew by 0.3 % to 0.7 %, with a step of 0.5 % or 1 % (section 17). |
| 4 | an edit of the body of a method that keeps a set: the callers whose rule runs again for a word of this set | 0. **Holds:** 0 callers for three edits, of which two break the set (QuestionTest). |

Measure 1 counts `ends` apart, because its answer is partly known. Of the 1,212 methods of the compiler, 354 are known to end. A `while` is the last cause for
515 of the others, a cycle of calls for 270, and a `for` over an array that its body can change for 73.

## 12. Not in this plan

- **A use for faster machine code,** such as one call in place of many, or a value that stays in a register. A set gives such a use a fact that rests on no
  promise. Each use gets a plan of its own, as P7 of the plan of the facts says.
- **A permission,** which is off until a function asks for it. The plan that needs one decides its form.
- **A word with values,** such as "it writes only `counter`". A named set can not name the argument of a method.
- **A set for a group or for a whole program.** The text of a method would then not show what holds for it.
- **The proof of a measure,** and of an index. This is stage 4 of the conditions.

## 13. Risks

- **The compiler refuses a correct method.** This is the price of the rule "not shown is an error", and `ends` has it most. Measure 1 counts it before the rest
  of step 1.
- **An agent takes the word away in place of the fault.** The part `keeps` is in `compare`, so a person sees it. Nothing prevents it.
- **A function with methods that have little in common** gets a small set or none, because one method decides for all.
- **The facts already made edits slower.** An edit in a program of 10,000 functions needs 1,666 million instructions on `main`, against 32 million before the
  facts, and the branch `facts-cost` corrects this. Step 1 starts after this correction is on `main`, so that measure 3 has a good reference.

## 14. The results of the probe

[sets-of-50-methods.jl](../../probe/sets-of-50-methods.jl) has the 50 sets, and compares them with the facts. The sample comes from the 1,241 methods of the compiler at
6cd621e. The assistant wrote the sets from the comment, the name and the arguments of each method, and committed them (02147dd) before it looked at a body or a
fact. It put `no_outside_effect`, `ends` and `exact_types` into each set, and `reads_only` into the set of each method whose name has no `!`. The fact `ends` comes
from the compiler of the branch `facts` at 2ac7b5a, which checks the same source. The compiler of `main` gives the same values for the two other facts.

| Word | In how many sets | The compiler shows it | Broken by the method | True, but not shown |
|---|---|---|---|---|
| `no_outside_effect` | 50 | 50 | 0 | 0 |
| `exact_types` | 50 | 50 | 0 | 0 |
| `reads_only` | 24 | 15 | 9 | 0 |
| `ends` | 50 | 18 | 0 | 32 |

**Measure 1 holds.** Without `ends`, 115 words are true for their methods, and the compiler shows each of them. The limit was one third that it does not show.

**An agent knows most of the set, and not `reads_only`.** 41 of the 50 sets are right when `ends` is left out. The 9 others claim `reads_only`, and the method changes an
argument in a way that its name does not say. Five give a text its number in the table of names, two keep a layout in the checker, one asks a question, which
the program records, and one keeps the text of a thing. This is no accident of the sample: 248 of the 636 methods without `!` change an argument. Such a set gives an error at once,
and the agent takes the word away. No set was too weak: no method with `!` in the sample only reads.

**`ends` refuses 32 of 50 methods.** The assistant read the loop or the cycle that is the last cause of each one, and found none that can run without end. It did not
read all that each method reaches. This table says how many methods the compiler would know to end if it accepted an obstacle:

| Accepted | All 1,241 methods | The sample of 50 |
|---|---|---|
| nothing, as today | 359 | 18 |
| each `while` | 609 | 29 |
| each cycle of calls | 381 | 19 |
| each `for` whose body can change its array, as far as the compiler knows | 369 | 18 |
| each `while` and each cycle | 681 | 32 |
| all three | 1,241 | 50 |

So no single obstacle decides. A measure for a `while` and for a cycle, with a proof, still leaves 18 of the 50 refused, because the compiler does not know that two arrays
are apart.

**A wrong cause for `reads_only`.** All objects that a method makes are one object for the compiler. So a method that makes a value which holds an argument, and then writes
only to its own part of this value, gets a no:

```julia
function count_bytes(names::Names)
    printer = Printer(names, Int[])
    push!(printer.bytes, 1)              # the compiler says that this changes `names`
    return length(printer.bytes)
end
```

No method of the sample is refused for this reason alone. But for 2 of the 9 methods the compiler names such a step as the cause, and the real cause is another step. An error of a
set would then stand at the wrong line. Step 8 of the plan of the facts decides if each place that makes a value gets an object of its own.

**What the probe does not say.** No method of the compiler has an effect outside or a value of an open type. So the first two rows show only that the compiler refuses
nothing wrong there, and not that an agent knows when to leave these words out. The assistant also knew a part of `Summary.gl` before, with 1 of the 50 bodies.

**The place of `ends`: decided by the owner on 2026-12-22.** The word stays strict, and `Algorithm` leaves it out, as do the other sets that the documents propose. An agent
adds `ends` to a method where the end matters.

- **Rejected:** a measure counts for this one word, although only level 2 checks it. More methods can then keep `ends`, but the set rests on a promise, against P3.
- **Rejected:** the word comes only when stage 4 of the conditions can prove a measure. The methods whose end the compiler shows today then have no word for it.

## 15. The text and the store, as built

- **A `keeps` is the last part of the start of a body,** after each condition and each `declares`, and a method has at most one. A comment above it belongs to it.
- **A set has a layout, as a struct has.** The layout holds only its errors, so an error of a set stands at the set, and each set and each method that names it waits for it
  (`blocked_by`). The errors are an unknown name, a name of another kind, and a set that holds itself.
- **A word of the language wins over a name of the program** in a `keeps` and in a set, so no set can have the name of a word. The words are no uses of a thing, and the names of
  sets are, so `rename` changes them and `uses` finds them.
- **A set is no value.** An expression that reads one gets an error that names the `keeps`.
- **A method with keywords has no `keeps` yet,** as it has no condition and no `declares`.
- **The store** has one more column in `contents`, in its key too, and the version 107. The merge has the part `PART_KEEPS`: two branches that change the `keeps` of one method in
  two ways are a conflict in this part, and an edit of the body on one side comes together with an edit of the `keeps` on the other side.
- **Stock Julia** runs a program without its `keeps` and its sets, as it does without its `declares`.

## 16. The rule, as built

The rule is [decision 154](../../documentation/design/architecture-decisions.md#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it). The facts that the assistant found while it built the rule:

- **The summary has two more things for each method:** for each fact the first step whose part of the value rests on a promise, and the facts that its `keeps` names. A caller does
  not read the summary of a callee as it is. It reads a view of it, in which each word that the callee keeps is a yes without a promise. In a cycle of calls the view does not have
  `ends`.
- **`same_result` brings `no_outside_effect` in this view,** because the first fact includes the second one. The comparison `questions` found this gap: a caller of a method that
  keeps `same_result` had a yes for the first fact and an unknown for the second one.
- **The rule asks one question for each word,** and not for the whole summary. With the whole summary, an edit of a callee that changed another fact ran the rule of its caller
  again, against measure 4. The answer of each question about one fact now also says whether the value rests on a promise.
- **A yes with a promise** shows `"from": "a promise in what the method calls"` in `explain --facts`, with the way to the promise.
- **Three steps of `exact_types` were not in section 4 or are not as it says.** A `===` of two values of open types and an `objectid` of a value whose type is open ask the run about a
  type, so they count. A thrown value is in a box each time, so a throw does not count. A call with a value of an open type selects its method also when only one method fits, so it counts.
- **An error of a set hides no type.** The error stands one time, at the step, and a caller of the method has no error. The tests that reach the method do not run.
- **An error names the way** from the step to the last cause: the first two methods, "which calls more methods down to", and the last one.
- **A set has no question of its own.** The rule and the local facts read the trees of the sets, so an edit of a set reaches each method that names it.
- **An operation of a struct counts as each other call,** such as `a < b` and `stack[1] = value` with methods of the program. A value that it gives to an argument of an open type gets
  a box. The error names a method that the language makes as the program writes it: `<(Card, Card) calls isless(Card, Card)`.
- **A closure counts as the method that it is in the code.** `add = (value::Int) -> value + count` and then `add(1)` keeps each word that the code of the closure keeps. The call of
  a value whose code only the run finds, such as `compute(1)` with `compute::Function`, breaks each word: the first five are unknown, and `exact_types` is a no. Step 3 gives such an
  argument a set.
- **A value without data gets no box.** Since the closures, a value of a struct without fields is the address of a constant in a place of an open type. The fact counted a box
  for it, and the machine code had none. The comparison `questions` found this in the merge with the closures, with the seeds 16 and 17, and `CheckerTest` has a test for it.
- **A tuple counts where the run must find a part of it.** Four new steps came with the tuples: a tuple or a part of it that gets a box, a part that the run finds in a value of an open
  type, a part at a place that only the run knows when the parts have different types, and a test such as `x isa Tuple{Any,Tuple{Int}}`. Each follows the function that writes the code
  (`write_converted!`, `write_part_memory!`, `write_known_type_test!`), and `QuestionTest` compares each case with the machine code.
- **A scoped value counts by its own type.** The code of a `with` puts each value into a box, also for a scoped value of the type `Int`. This cost depends on no type of the run, as for a throw. So a `with`
  breaks `exact_types` only when the scoped value has an open type, such as `Union{Int, Nothing}`, and the new value gets a box in each other place of this type too. A read `DEPTH[]` breaks
  `same_result`, and a read that can give an object also breaks `reads_only`, because no argument reaches this object.
- **The promises of a circle of calls come after its values.** The solver of a circle repeats its rounds until no summary changes. A value that rests on a promise in one round can be
  unknown in a later one, and then the mark of the promise has no source. In a circle of three methods the mark went from method to method without an end, so the compiler did not stop.
  `KeptAnswerTest` found it in the merge with the scoped values, whose random programs are different. Now the values are solved first, and then each round only adds promises. So a mark
  always has a source, and the way in `explain --facts` always comes to the promise. `QuestionTest` has the three methods.
- **A small merge brings the `keeps` of a method.** `merge --only` came to main later than the part `PART_KEEPS`, and it had its own lists of the parts of a method. Now one function,
  `list_text_parts`, names them. `SmallMergeTest` shows that a used method can differ by its set alone, that a missing set is in the answer, and that `--replace` takes the set of the
  source. It fails when the list does not have the part.
- **A type parameter is as an argument for a `keeps`.** One with the name of a word changes nothing, and one with the name that the `keeps` gives as a set is an error. A method with
  type parameters can have a `keeps` in its text, and the compiler refuses the whole method until part 2 of the type parameters. The set `const Algorithm = restrictions(…)` is another thing than a
  constant that is a name for a type, and a `keeps` with such a name gives "is no set of restrictions".
- **The condition of a method with an unknown type is in the local facts.** A call in it that finds no method has no type. The first form of the rule asked for the fields of this type, and the compiler
  stopped. A seed of the random edits in `BinderTest` found the fault, and `CheckerTest` has a test for it.

## 17. The proof, as built

- **The comparison `questions`** gives the random functions sets and words, and edits the sets too. For each function it compares the rule with the facts, and the machine code with
  the fact `exact_types`: 0 differences in the rounds before the land.
- **The comparison `conditions`** gives methods and tests a `keeps` with words that `explain --facts` shows, and with random ones. After each edit, a second program has a `declares` for
  each word of each `keeps`, which the run checks at level 2, and each test must have the same outcome. A test that keeps `ends` must end. In 4 rounds with 28 edits, 67 times a method
  kept its set and 34 times a method broke it, with 0 differences.
- **The proof found three faults,** all in section 16. The random programs found the word `same_result` without its second fact. The test of measure 4 found the rule that read the whole
  summary. The machine code of random programs showed no box for a value without data, for which the fact counted one.
- **What the step costs.** The numbers are instructions against the branch of the scoped values, on 2026-12-23. The compiler needs 0.3 % more for the same source. Its own source grew by
  4.4 %, and a compile of this source needs 9.2 % more: the growth gives 4.4 %, and one more search for free memory, the fifth in place of the fourth, gives the rest. Each source that
  passes this limit pays this search one time.
- **One query reads the side parts of a method.** The part `keeps` made the read of a stored method one query longer, and the `load` of a commit and `compare` needed 2 % to 4 % more. Now
  one query gives the versions of the `requires`, the `provides`, the `declares` and the `keeps`, and the same commands need 3 % to 6 % less than before the step.

## 18. Step 2, as designed

Written on 2026-12-23, before the code. The points are decisions of the assistant inside the approved plan. The step has five parts, and this list does not grow.

**The set of a function is its line.** Each function has a content of its own today, `function area end`, with a place in a group. The line `keeps(area, Algorithm)` is this line with a set:

| Point | Decision |
|---|---|
| The text | `keeps(area, Algorithm)` is a definition of the function `area`, as `function area end` is. A text has one of the two for a function. A comment above it is the comment of the function. |
| The tree | a `NODE_FUNCTION_NAME` with one child, a `NODE_KEEPS` |
| The thing | the content stays `function area end`, and the part `keeps` has the set. So a merge, `compare`, `uses` and a rename of a set need no new code, and the store needs no new form. |
| The place | the line stands in one group, at the place of the function. A group shows it always, as a line with a comment. |
| An edit | a text with `function area end` takes the set away, and a new method does not. A whole text without the line takes the set away, as it takes the comment away. |
| The compiler | the definition stands in a slot of its own, `keeps area`. A caller of `area` reads its name and not this slot, so a new set runs the check of no caller again. |
| Refused | a set of a function of the language, such as `length`, because it is no part of a program; and a set of a struct, as section 6 says |

**The rule.** The set of a method has the words of its `keeps` and those of its function. The local facts of a method hold both, so the summary and the rule need no other
place. The error names what brought the word: "`no_outside_effect` of `Algorithm`, which the function `area` keeps". An error in the line itself stands at the line, and it is the obstacle of each
method. A method with keywords has the set of its function too.

**A call that selects its method.** The summary of the slot `select area(Shape)` is unknown today. Now four words of the set of `area` are a yes in it: `no_outside_effect`,
`reads_only`, `same_result` and `ends`. The other words are none:

- **`exact_types`:** the call itself is the step that breaks it (section 7).
- **`throws_nothing`:** the selection can find no method that fits, or two without a winner, and this is an exception
  ([decision 106](../../documentation/design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)). Section 7 did not say this. A method that
  needs the word tests the value with `isa` first.
- **`makes_nothing`, `keeps_nothing` and `fresh_result`:** steps 6 to 8 of the facts brought these words after the design. The call can put its result into a box, which is a new value. The two
  others are facts about objects: a caller needs to know which objects the result and the arguments hold, and a word does not say it. So a method that needs one of the three tests the value
  with `isa` first. A later step can pass on `keeps_nothing` and `fresh_result` for a function that also keeps `reads_only`.

**The cycles.** When the set of `area` has `ends`, a caller has a call of `select area(Shape)` in the graph, and this slot calls each method of `area`. A new method changes the answer of this slot alone,
so each caller keeps its answer. Without `ends` in the set, the call is unknown for `ends` in any case, so the graph stays as it is and costs nothing.

**The cost of a program without a set.** The local facts of a method ask one more input, the text of the slot `keeps area`. The rows of the guard for `load` and for an edit measure it.

- [x] **Part 1:** the text: the reader, the printer, the parts of the thing, the line in a group, a whole text, and the load from git.
  A whole text that takes the line away reports `changed area` and not `bound area`, also for a line with only a comment.
- [x] **Part 2:** the check of the line, and the rule of a method with the set of its function.
  A call can leave out an argument with a default value. The code of this call is made by the compiler, and a call that selects its method can reach it. So the rule
  also looks at each default value: "…, and in the default value of `count`, …". The own `keeps` of a method has this rule too, so there is one rule.
- [x] **Part 3:** the call that selects its method, and the cycles.
  The slot in the graph of the calls calls each method that the run can select for the types of the call, and not each method of the function: then a call whose types can not
  come back to the caller is in no cycle.
  The check of a caller read the list of the methods, because it looks for two methods without a winner, so a new method ran it again, also without a set. This search has its own
  answer now, `ASK_SELECTION` of the slot `select f(T)`, so a new method runs the check of a caller again only when the result type or the warning changes.
- [x] **Part 4:** the server and the tools: `show`, `explain --facts`, `compare`, a merge, and stock Julia.
  Four places did not know the line of a function: the errors in the answer of an edit, the merge of a set with an open name, the tests that wait for a method behind a call that
  selects, and the named definitions of a small merge. Stock Julia reads the line as `function area end`.
- [x] **Part 5:** the proof: the comparisons `questions` and `conditions` give sets to functions; the measures, the documents and the seed.
  - [x] *The comparisons.* The random texts give functions sets, so eleven kinds of comparisons test them. The rounds had no difference at the end: `questions` 5 rounds, with 1,152
    facts of calls that select their method; `merges` 20 rounds, with 2,789 merges; `conditions` 3 rounds, with 52 sets of functions; `queries` 60 rounds; and `binder`,
    `loads`, `texts`, `servers`, `store`, `exchange` and `small-merges`.
  - [x] *One fault that they found.* One branch deletes a function, and the other one changes its set. The conflict showed the line `function area end` without its set, so an agent that took this
    side lost the set. Now the conflict shows the whole line, and MergeTest has the case.
  - [x] *One gap in a comparison.* The comparison `texts` reads a text without the compiler, and it did not know the line of a function with a set: it took two lines with one set for one
    definition, and it did not see the number in the line. GitHub found it with 9 of 200 rounds. The compiler was right, and WholeTextTest has both cases.
  - [x] *One message.* A condition that calls a function through a selection did not say why the call can not end. Now the message names the word that the function can keep: "the function
    `area` can keep `ends` too".
  - [x] *The documents:* the language reference, the design documents, and [decision 167](../../documentation/design/architecture-decisions.md).
  - [x] *The cost, with a trial seed that is not in git.* Measured on 2026-12-23 at 882b3152 against `main` a5459ec6 on the same machine, and two times for the rows of the compiler. The
    source of the compiler has 1.2 % more functions, and this gives most of the rows. A program without a set pays for one more input of each function.

    | Row | Against `main` | Against the record |
    |---|---|---|
    | the largest memory of the compiler for its own source | +5.1 % | +4.4 % |
    | the store after an edit of 10,000 functions | +2.2 % | +2.1 % |
    | the `set` of an edit in the program of the compiler | +0.9 % | +3.0 % |
    | the instructions of `CompilerRounds` | +1.8 % | +1.8 % |
    | the `load` of 10,000 functions into an empty store | +1.5 % | +1.7 % |
    | the first build of the compiler | +1.3 % | +1.1 % |
    | the machine code of the compiler | +1.1 % | +1.6 % |
    | the `load` of one more commit | -4.5 % | -4.5 % |

    The largest memory moves in jumps, because a search for free memory starts after each 256 MB. For one and the same source, the compiler of `main` and the one of this branch need
    the same: 381.9 MB and 382.9 MB.

    The store grows by about 120 bytes for each function, one time and not with each edit: it keeps the name of the slot `keeps area` and who reads it, also for a function without a set.
    So a set that comes later runs the check of the methods of this function again. A store with 2,000 functions without a set has 2,000 of these names.
  - [x] *The records,* after the last merge of `main`. The owner approved the land and the push on 2026-12-23, with a limit for three rows: 8 % for the largest memory of the compiler, 3 % for
    the store, and 4 % for the `set` of an edit in the program of the compiler. When a row goes over its limit, or another row gets more than 2 % worse, the owner decides again.

    The exact run at 2fcdfafa, on the merge with `main` ff37c531 and with `print-parts`, against the records there:

    | Row | Against the record |
    |---|---|
    | the first `load` of 10,000 functions into an empty store | +3.4 % |
    | the store after an edit of 10,000 functions | +2.3 % |
    | the largest memory of the compiler for its own source | +1.8 % |
    | the first build of the compiler | +1.6 % |
    | the machine code of the compiler | +1.4 % |
    | the instructions of `CompilerRounds` | +1.2 % |
    | the `list` of 10,000 functions | +1.1 % |
    | the `set` of an edit in the program of the compiler | +0.5 % |
    | the `load` of one more commit | -4.1 % |

    The `load` into an empty store has a jump at 10,000 functions. Against the base alone, this branch gives 1.7 % at 7,000 functions, 1.4 % at 8,500, 3.1 % at 10,000, 1.4 % at 11,500 and
    2.0 % at 13,000. The check of a method asks one time whether its function has a set, and the store keeps this question.
    **The owner accepted this row on 2026-12-23,** up to 4 %.
    **The other way, not taken:** all methods share one question for the whole program. Then the first set in a program checks each method again.

    The `list` was 2.2 % worse at first, because it compared the set of each function with an empty text. Now it reads the length of the text.
  - [x] *No seed of its own.* The seed in git comes from `open-operations`, and the branch of the conditions of a struct, which lands next, makes a new one. A clone starts with the seed in
    git, and `CloneTest` needs 12.4 % of the budget of the tests, with a limit of 13 %.
  - [x] *The merges before the land.* `main` got the words `makes_nothing`, `keeps_nothing` and `fresh_result`, and a call that selects its method does not keep them (section 18, "A call that
    selects its method"). The kept answers of the compiler have eight short rounds with random programs in place of two long ones, because the sets of functions changed these programs.

**Done when, with its tests.** "a new method that breaks the set of its function gets the error and no caller is checked again, and a cycle through such a call does not keep `ends`": both are in
QuestionTest.

**What stays outside.** A method with keywords can not have a `keeps` of its own yet. The set of its function holds for it.

## 19. Step 4, as designed

Written on 2026-12-23, before the code. The points are decisions of the assistant inside the approved plan. The step has four parts, and this list does not grow. The branch stands on the branch of
the condition of a struct, because that branch changes the same rules.

**The two sets of the language.** They are words of the language, as `ends` is one, so a program can not give one of these names to a set of its own.

| Set | Its restrictions | Who keeps it without a word in the text |
|---|---|---|
| `condition` | `reads_only`, `no_outside_effect`, `ends` | the expression of a `requires`, of a `provides` and of a measure; that of a `maintains`, which keeps `same_result` too |
| `test` | `no_outside_effect` | a test without `declares(outside_effect)` |

- **A method names them as each other set:** `keeps(condition)`, `keeps(area, condition)` for a function, and `restrictions(condition, exact_types)`. A caller then relies on the words of the set.
- **Who keeps a set without a word accepts a promise,** as section 9 says. A `keeps` in the text does not, also in a test.
- **A test can print, and `keeps(test)` can not.** The run process takes the text of a test, so a print is no fault of a test. But a set stands for its words, and a method that prints does not have
  `no_outside_effect`. Rejected: a tenth fact, "no effect but a print", which each summary would hold for this one word.

**One rule for both.** The rule of the restrictions checks a method today: it reads the value of each fact, and an error names the word, the set, and the way to the cause. Now it also checks

- **an expression,** which has no slot. Its local facts have the variables that it reads as arguments, and the same solution and the same summary as those of a method give its values. The way to the cause
  starts at the step of the expression, and goes on through the summaries of the called methods;
- **a test,** by the question about its one fact.

The rule of a condition with its messages goes away, and so does the half of the rule of a declaration that looks at a test. The rule of a `declares` stays, and so does the rule that a `maintains` reads only
what its struct holds, which is no fact of a method.

**The messages** have the form of the rule, and name the user in place of the method:

| Before | Now |
|---|---|
| ``a `requires` only reads, add_zero!(Vector{Int}) can change values`` | ``a `requires` keeps `reads_only` of `condition`, and this call can change values: in add_zero!(Vector{Int}), `push!` changes a value`` |
| ``a `requires` ends, and the compiler can not say that walk(Int) ends`` | ``a `requires` keeps `ends` of `condition`, and the compiler can not say that this call ends: in walk(Int), a `while` has no known last pass`` |
| ``say() can have an effect outside of the program, and a test has none unless it declares `outside_effect` `` | ``a test keeps `no_outside_effect` of `test` unless it declares `outside_effect`, and this call can have an effect outside of the program: in say(), …`` |

- **What helps is in the message.** A call about which the compiler knows nothing names the word that the called method can declare, because a promise counts here. A call that selects its method names the word
  that its function can keep, and this holds for a `keeps` in the text too.
- **One step has one error.** A call can break three words of `condition`. The error then names the first one, and a word that a step breaks for sure comes before one that is only unknown. The old rule did the same.
- **One word has one error in an expression,** at its first step, as for a method. The old rule had one for each step. So the second of two such calls in one `requires` gets its error after the first one is right.

**The proof.** The two old rules are in the compiler of `main`. So the old and the new compiler check the same random programs, and each method must have an error in both or in none, at the same line for the first one.
The random comparisons get the two words.

- [x] **Part 1:** the two words, in a `keeps`, in the line of a function and in a set.
- [x] **Part 2:** the rule for an expression: conditions, measures and the condition of a struct.
  A call can change an argument and the memory of the run, and the error of a condition named both. The one rule names both too now, also for a method with a `keeps`. When the way to the cause ends at
  a call that selects its method, the message names two ways out for a condition: the set of the function, or a `declares` of the called method.
- [x] **Part 3:** the rule for a test.
  Only a sure effect breaks the set of a test, as before. A call about which the compiler can not say it has no error, because the run of level 2 stops at the effect. A `keeps` in the test asks for
  more, and it then gives the one error of the step. The rule asks the question about the one fact and not the summary, so a change of another fact of the test does not run the rule again.
- [x] **Part 4:** the proof against the old rules, the random comparisons, the documents, and the measures.
  - [x] The proof. The compiler of part 1, which has the two words and both old rules, and the compiler of now checked the same 6,000 random programs: 41,140 methods with a fault, of which about 31,500 break a
    rule of a condition, a measure or a test. It found one fault of the new rule: a call about which nothing is known hid a sure change that stands before it. The error of the sure change comes first now.
    After the repair, 3,000 programs had an error of the same methods, at the same line for the first one, but for two kinds. A called method that keeps `condition` and breaks it has its error
    alone now, because its caller relies on its word (one method). And a print that stands before a C function in one condition of more than one line gets its error after the other one is right,
    because a print is the weaker effect (one method).
  - [x] The random programs of the comparisons `binder`, `conditions`, `questions` and `texts` have the two words. These four and `again`, `language`, `library`, `loads`, `merges`,
    `operations`, `queries`, `servers` and `structs` give no difference. The
    model of a set took the new message of a condition for the one of a `keeps`, because both have the word "keeps". It reads the start of the message now.
  - [x] The documents: decision 186, the sets in [language.md](../../documentation/package/compiler/language.md#the-sets-of-the-language), the rows of the messages, the questions, and the agent guide.
  - [x] A first run of the exact measures: no count of instructions grows by more than 1.3 %. The compiler has 10 functions more (0.5 %), and a build without an edit needs 0.9 % more. The two are over
    the step of their row.
  - [x] All 37 kinds of comparisons on the branch, on 2026-12-24, each with the rounds of the short run of GitHub and the seeds from 730000 on. Three seeds have a difference: 730003 and 730007 of
    `forms`, and 730012 of `printer`. `main` has the same three differences without this step.
  - [x] Two repairs of comparisons. The model of `structs` counts the elements of an array at the end of the run, as the run does, so a `finally` that adds an element changes the number in the message.
    And `conditions` writes the type of its lists of words, because `intersect` of Julia 1.14.0-rc1 fails for lists of different types
    ([JuliaLang/julia#65994](https://github.com/JuliaLang/julia/issues/65994), repaired for the next version).
  - [x] A trial of the last merge, with the exact types and the tests of the compiler in Giulia. The new checks stand in `CheckerTest.gl` and `QuestionTest.gl` there, and 15 of 16 test files pass.
    `CloneTest` needs 13.8 % of the budget with the seed of `main`, over its limit of 13 %, and 11.5 % with a new seed. So the last merge measures it again, and gets a new seed when it is over the limit.
  - [x] The last merge, with the exact types, `--processor`, and the tests of the compiler in Giulia: 13 test files, the comparisons `binder`, `conditions`, `forms`, `proof`, `questions`,
    `servers`, `store` and `structs`, and the seeds 730003 and 730007 of `forms`, which are good now. The seed 740005 of `forms` has a difference that the base has too: the server in Julia names
    one conflict too many in the answer of a `merge`, for the name of a struct that one side does not have. The branch `small-merge-later` repairs it. The merge has a new seed for a clone:
    `CloneTest` needs 13.8 % of the budget without it and 11.5 % with it.
  - [x] The exact measures of the last merge against those of its base: no count of instructions grows by more than 0.5 %, and the machine code of the compiler gets 0.2 % smaller. `CompilerRounds` needs 1.4 %
    fewer instructions. The memory of `Fannkuch` jumps between 2,252 and 3,072 kB from run to run, on `main` too.
