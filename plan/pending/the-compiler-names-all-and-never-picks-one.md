# The compiler names all, and never picks one

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with its proposals 1 to 6 (section 2). No step is started. Step 1 waits for nothing. Step 2 waits until the branch `open-types-proof` is on `main`, because that branch changes the same code.

## 1. The goal

Each new thing gets a long random number, such as `~k3f9a2m7qd`. The compiler knows the things only by these numbers, so it puts the methods of a function in
the order of the numbers. This order means nothing, and it is another one in each store. But at some places the compiler takes the first method of the list. So one
program can give different answers in two stores.

This plan answers one question:

**Does one program give the same answers in each store, whatever numbers its things have?**

It breaks [GAR-KEPT-EQUALS-NEW](../../documentation/rule/architecture-invariants.md#gar-kept-equals-new) today: a kept answer can differ from the one that a new
store gives.

### The first case: a call that waits for more than one method

```julia
function area(shape::Box)      # has an error
function area(shape::Ring)     # has an error

function show_area(shape::Union{Box,Ring})
    return area(shape)
end
```

| Store | The answer about `show_area` |
|---|---|
| first | it waits for `area(Box)` |
| second | it waits for `area(Ring)` |

`find_select_obstacle` of [Checker.gl](../../compiler/Checker.gl) returns the first method without a result type. The random comparison `proof` found this with the seed
1002, and [plan B](a-call-selects-its-method-when-the-program-runs.md) has it as an open fault of its part 6.2 on the branch `open-types-proof`.
The same comparison with `compare_three_systems(MersenneTwister(462), 24)` shows the fault with two methods that have an error:
the server names `f1(T2, S2, T2)` for `test_9_1()`, and an empty store names `f1(T2, S2, S2)`.

The run has the same fault. Three methods `pick(::Union{A1,Nothing})`, `pick(::Union{A2,Nothing})` and `pick(::Union{A3,Nothing})` fit a call with `nothing` from a
place of the type `Any`, and the error names two of them. The same program in 8 stores names 5 different pairs. The random comparison `executables` found it with the seed
5001: the code of the tests names one pair, and the file of `build` another one.

### The second case: methods that call each other

A method that calls itself needs a written result type. Here three methods call each other, and none has one:

```julia
function draw(shape::Union{Box,Ring})
    return draw_part(shape)
end
function draw_part(shape::Box)
    return draw(shape.inner)
end
function draw_part(shape::Ring)
    return draw(shape.inner)
end
```

`compute_select_result_type` of [Selection.gl](../../compiler/Selection.gl) asks for the type of one method of `draw_part` after the other. The first one leads back to
`draw`, and `answer_circle!` of [Question.gl](../../compiler/Question.gl) then gives the error to the methods of this loop only:

| Store | `draw` | `draw_part(Box)` | `draw_part(Ring)` |
|---|---|---|---|
| first | error | error | waits for `draw` |
| second | error | waits for `draw` | error |

**A run showed it on 2026-12-25:** the same text in 16 new branches of one store gave two different answers. It is probably the reason why the converter of the editor
counted 4,409 errors in one run and 4,428 in another one, for the same text. Step 1 finds out.

### The third case: a circle beside a method with an error

An adversarial test found this case on 2026-12-25. One method has an error, and the other one calls itself and has no written result type:

```julia
function get_part(x::Inner)
    missing_function(x)
    return 1
end
function get_part(x::Outer)
    return get_part(x.value)        # `value::Any`, so the run selects the method
end
```

| Branch | `get_part(Inner)` | `get_part(Outer)` | Blocked functions |
|---|---|---|---|
| in some branches | error | error: "calls itself and has no written result type" | 0 |
| in the other branches | error | no error, it waits for `get_part(Inner)` | 1 |

So the number of the errors and the number of the blocked functions change with the random numbers too. Of 24 branches, 14 gave one answer and 10 gave the other one. The
agent that repairs `get_part(Inner)` first sees a new error in some branches only. The rule of section 2 must hold here too: both facts are in the answer of each branch.

**`uses` and `callers` change too.** For a blocked function, these questions follow the name in `blocked_by`, and this name is another method in each store. The random
comparison of 2026-12-25 found 4 such programs. So the probe of step 1 also compares the answers of `uses` and `callers`.

A function with one method has no such choice. The tests `test_checker_gives_the_same_answers_in_each_order_…` of `CheckerTest.gl` show this for calls of functions with one
method each.

## 2. What is decided

**A. The compiler names all reasons and never picks one.** The owner, 2026-12-22: "yes, the compiler names all reasons and never picks one". This holds where the program gives
no order. The lines of a function have an order, so "the first call of the function that has no type" stays as it is.

- **Rejected:** the first one in the order of the names. A new name then changes an answer, so a rename must check the callers again.
- **Rejected:** the oldest one. Two stores can get the same methods in another order.

**B. Each method of a group that calls itself gets the error.** The owner, 2026-12-22: "yes, each method of the group gets the error". Each error names the group.

- **Rejected:** one error for the group. An error belongs to one definition and one line, so this needs a new form of an error.

All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| 1 | **An error shows the first ten names of a group** in the order of the alphabet, and the number of the others. The kept answer has all of them. | All names. A group of 300 methods then gives 300 errors with 300 names each. |
| 2 | **The server makes the order when it shows an answer.** The compiler does not know the names, and a kept answer needs no order. | An order of the names in the kept answer. A rename then changes it. |
| 3 | **`blocked_by` in the answer of `show` is a list,** and an empty one when nothing blocks the definition. Today it is one name or `null`. | Two fields, one for the first name and one for the others. |
| 4 | **A run that stops names each method that fits and that no other one beats.** Today it names two of them. | Two names and the count of the others: this picks two. |
| 5 | **A warning about a call without a winner names each list of types** for which no method wins, with the limit of proposal 1 when it is shown. Today it names the first list. | The first list. |
| 6 | **A test that can not run still names one definition with an error** in `error_in`: the first one in the alphabet that the test can reach. The server finds it when it shows the answer, so no kept answer has it, and it is the same one in each store. *Done* with the repair of fault 57 on 2026-12-30, before the steps. | All definitions with an error that the test can reach. After an edit of a base function, each of 1,000 tests then has a long list. |

## 3. The design

### 3.1 The places that pick one today

Found by reading the code. Step 1 adds what it finds.

| Place | What it picks | What it does after step 2 |
|---|---|---|
| `find_select_obstacle`, `Checker.gl` | the first method without a type | gives all of them. The field `obstacle` of the answer about a function becomes a list. |
| `compute_select_result_type`, `Selection.gl` | the first method without an answer, or with an error of the call | asks for the types of all methods with `ask_each`, and gives each error |
| `answer_circle!`, `Question.gl` | the first loop that the search closes | gives the answer to the whole group (section 3.2) |
| `find_slot_without_winner`, `Selection.gl` | the first list of types without a winner. It looks at 64 lists at most, so with more lists the order also decides which ones it sees. | gives all lists. With more than 64, the warning says that the compiler did not look at all of them, and names none. |
| `find_winner` and `stop_selection`, `Machine.c` | the first two methods without a winner | names all of them |
| the members of a `Union` in a shown text | nothing, but they come in the order of the numbers | **done** for each message, slot and explanation (fault 552, `NameWriter` in [ShownText.gl](../../compiler/ShownText.gl)). **Open:** the text of a stop inside an executable, which the code holds and which does not come from `write_names` |
| `add_missing_function!` and `add_missing_method!`, `Checker.gl`: the methods of a name that no call fits | nothing, but they come in the order of the numbers | the server puts them in the order of the alphabet |
| `add_read_box!`, `Summary.gl`: the box of an open read of a field | the type of the first field with this name, in the fact "puts a value of the type `T` into a box, because its place has an open type" | names the types of all fields with this name |

Where a function has one obstacle today, it has a list of one afterwards. "After its first obstacle, a function asks for no other result type" stays: a function waits
for one call, and this call can have many methods.

### 3.2 The group

The search for an answer has a list of open questions, and each one waits for the next one. Today, a question that waits for an open one closes a loop, and the loop gets its answers
at once. The new rule:

1. The questions from the open one to the last one become one group, and get no answer yet.
2. The search goes on with the other questions that a member of the group needs. One of them can close another loop, and the two groups become one.
3. When no member needs another question, the whole group gets its answers.

So the group is each method that waits for itself through the others, and no order changes it. Each answer from outside the group is known before the group gets its answers. Today a
check in a loop can meet an answer that is there only because another function asked for it before.

**The list of the group is an answer of its own.** Equal answers have one number
([decision 26](../../documentation/design/architecture-decisions.md#26-an-answer-is-a-text-and-equal-answers-have-one-number)), so a store keeps the list one time, and not one time for each
method.

### 3.3 What an agent sees

```
{"slot": "draw_part(Box)", "line": 2, "message": "draw_part(Box) calls itself through draw(Union{Box,Ring}), draw_part(Ring), and none of them has a written result type"}
```

With more than ten names, the message ends with `and 24 others, and none of them has a written result type`. A written result type for `draw` corrects all three errors here.

```
giulia show main show_area
{…, "blocked_by": ["area(Box)", "area(Ring)"]}
```

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the design stops the plan and asks
the owner.

- [ ] **Step 1: the probe.** It changes nothing in the compiler or in a server. A program in `probe/` gives one text to 20 new stores with other values of `GIULIA_SEED`, and compares
  each answer with its names: the errors, the warnings, the types, what blocks a function, the uses and the callers, the results of the tests, and the texts of the runs that stop. The texts are
  the three examples of section 1, 500 random programs, and random programs in which methods with open types call each other without a written type.
  *Done when* the table of section 3.1 has each place that makes a difference, each with a small program that shows it, and the reason for the 4,409 and 4,428 errors of the
  converter is known. When a reason does not fit the rule of section 2, the step stops the plan.
- [ ] **Step 2: each place names all.** Section 3. *Needs* step 1, and `open-types-proof` on `main`.
  *Done when* the 20 stores of step 1 give equal answers for each text, each place of section 3.1 has a test that fails without its change, and the report of the converter has
  the same numbers with three seeds. The measures of section 5 are in this plan.
- [ ] **Step 3: the guard.** The comparison of step 1 becomes the random comparison `numbers`, and the rule becomes the invariant `GAR-NO-ORDER-FROM-NUMBERS`: no answer depends on the order of
  the long numbers.
  *Done when* the function `sort_selection_names` of the tests, which hides such differences and comes with `open-types-proof`, is gone, all comparisons give no difference, and the comparison finds each of the
  places of section 3.1 when its change is taken back.

## 5. The measures

The limits are proposals.

| | Measure | Limit |
|---|---|---|
| 1 | the instructions of a first check of the source of the compiler, which has no error, against `main` | 1 % more |
| 2 | the instructions of an edit that no group can see, in a program of 10,000 functions | 1 % more |
| 3 | the check of a group of 1,000 methods that call each other, on one core | 1 s |
| 4 | the size of the kept answers of this group | 2 MB |
| 5 | differences in 1,000 programs of the comparison `numbers`, with 3 stores each | 0 |

If a limit does not hold, the report names the cause, and the owner decides.

## 6. What changes in other plans and documents

- **[Plan B](a-call-selects-its-method-when-the-program-runs.md):** the open fault of its part 6.2 belongs to this plan. The branch `open-types-proof` lands without a correction of it.
- **[The test results](the-test-results-go-with-a-version.md):** a store takes a result that another store made. This plan makes sure that the text of such a result is the one that the store would
  make itself.
- **The port of the editor,** a plan of another repository: its converter sets a fixed seed today, so that two reports have the same numbers. After step 2 it needs none.
- **[command-reference.md](../../documentation/guide/command-reference.md)** gets the list in `blocked_by`, and [questions.md](../../documentation/package/compiler/questions.md) the group. A new decision
  has the rule of section 2.

## 7. Not in this plan

- **The compiler finds the type of a method that calls itself,** as Julia does. This changes a rule of the language, and not only which methods get an error.
- **Two programs that stop a request** and leave a store that refuses each later edit. The converter found them. They have another cause, and an agent can correct them without a plan.

## 8. Risks

- **The first check of the editor can show more errors than today,** because each method of a group gets one. The groups of the editor can have hundreds of methods. One written type
  can correct many of them at once.
- **The search for the group changes the loop that finds each answer.** A fault there can give a wrong answer or a search without an end. The comparisons `questions` and `store` check each
  answer against a new store.
- **A place that nobody knows.** The comparison finds only what its programs reach, so each new feature of the language must come into its random programs.
