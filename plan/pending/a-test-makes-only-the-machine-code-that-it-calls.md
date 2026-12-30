# A test makes only the machine code that it calls

> **Status (2026-12-29): opened again by the owner, and changed for the server of today.** The owner answered all three questions of [section 7](#7-the-answers-of-the-owner) with yes. The owner approved the start of step 2 on a branch on 2026-12-29: "yes, repair fault 315 first, then start step 2". Step 2 is built, and only the variable `GIULIA_LATE_CODE` turns it on ([what step 2 found](#82-what-step-2-found)). With it, the first edit of the whole ProjecturEd needs 15 % of the time and 9 % of the processor time. Steps 3 and 4 are not built, and each one needs a word of the owner.
>
> - **The reason to open it again** is a measure with the whole ProjecturEd: the first edit after its load needed 163.5 s, because two tests compiled 154,641 codes, and 290 functions of them ran ([the measure](a-build-copies-what-did-not-change.md#6-the-first-edit-after-a-load)).
> - **[Section 1.1](#11-what-changed-on-2026-12-29) says what is different now.** The sections 5, 6, 8 and 9 have the new form.
>
> **The state before, on 2026-12-26: stopped by the owner after step 1, the probe.** The words of the owner: "yes, stop the test plan and land the three plan files". The gain of the first `set` with 8 processors is just above the limit of the plan, and a small edit gains nothing. The price is a large change and another rule about machine code in decision 42.
>
> - **A small edit gains nothing.** An edit of one function gives one function new code in most cases, and LLVM has 2 % of the time of the `set`.
> - **The first `set` of a large program gains 2.4 to 2.6 s of 28 s with 8 processors,** at most 0.5 s with 16, and 7 s with 4. This is calculated from the measured order of the calls.
> - [Section 3.3](#33-why-the-plan-was-stopped-and-why-it-is-open-again) says why the assistant recommended to stop, and why this reason does not hold for the whole ProjecturEd.

## 1. The goal

A program has many shapes, and a test uses one of them:

```julia
abstract type Shape end

struct Circle <: Shape
    radius::Int
end

struct Square <: Shape
    side::Int
end

get_size(shape::Circle) = 2 * shape.radius
get_size(shape::Square) = shape.side

function test_size_of_a_circle()
    shapes = Shape[Circle(2)]
    return get_size(shapes[1]) == 4
end
```

`shapes[1]` can be any shape as far as its type says. So `giulia set` makes the machine code of both methods before it runs the test. The run calls only the method for a circle. With 200 shapes, it makes 200 codes and calls one.

This plan answers one question:

**Can a test run with only the machine code that it calls, while each result stays the same and no program of a user ever waits for the compiler?**

### 1.1 What changed on 2026-12-29

The server changed since 2026-12-26, so some parts of the design were wrong. All points of this table are proposals of the assistant.

| The form of 2026-12-26 | The form of now | Why |
|---|---|---|
| A function comes together with the data that it names. | All data is ready before the tests start, and only functions come late. | The run searches a type among all types of the program ([section 6.2](#62-all-data-is-ready-before-the-tests-start)). |
| The store gets each finished code, in the order of the calls. | The store gets the late codes that a test called, in the order of the request. | The store does not depend on the order of the work ([section 6.3](#63-the-store-gets-only-the-codes-that-a-test-called)). |
| The test asks the process of the request, and this process gives the function to the compile processes. | The test writes its wish into common memory, and a compile process takes it from there. | No process stands between them, and a process that a test makes can ask too ([section 6.1](#61-how-a-call-finds-that-the-code-is-missing)). |
| Each edit uses the new way. | An edit with at most 16 missing functions makes all of them first, as today. | A small edit then costs nothing more ([section 6.5](#65-a-small-edit-stays-as-it-is)). |
| The limits come from the program for one key press. | The limits come from the whole ProjecturEd, and the key press must not get slower. | The whole ProjecturEd has 7 times more codes, and its tests call fewer of them. |

## 2. The problem in numbers

### The program for one key press

Measured on 2026-12-26 on main 21791fbb0, with the program of the editor for one key press as the converter writes it now: 5,527 definitions and 131 tests. All tests pass. The machine had 8 processors for the measure, and other work. A trap in the first byte of each function wrote down its first call.

- The first `set` needs 31 s and 76 s of the processor. LLVM has 10 s of the first number and 52 to 58 s of the second.
- With [one shared list for the compile processes](the-check-of-a-program-uses-all-processors.md), which is on `main` since then, the same `set` needs 28 s. This plan counts from there.

| Codes | Count | LLVM, processor |
|---|---|---|
| functions that ran | 3,265 | 12.6 s |
| functions that did not run | 10,387 | 36.1 s |
| data without a function | 6,687 | 2.7 s |
| small functions that the probe did not watch | 868 | 0.9 s |

**So 69 % of the time of LLVM is for functions that no test calls.** The compiler can not know them before the run:

| What the server makes before the run | Codes | LLVM, processor | Functions that ran and are not there |
|---|---|---|---|
| all that the tests can reach, as today | 21,207 | 52.2 s | 0 |
| what the rule of `giulia build` keeps: only methods for types that the tests can make | 17,613 | 47.6 s | not comparable, see below |
| what the tests reach by calls whose method the compiler knows, the *known calls* | 1,324 | 3.3 s | 2,571 of 3,265 |

- **The rule of `giulia build` does not help.** It saves 9 % of LLVM, and the rule itself needs 26 s for this program. An executable also calls the methods of an open value with another form of code than a test ([decision 161](../../documentation/design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)), so the last column has no number.
- **The known calls are not enough.** Four of five functions that run come behind an open call, as `get_size(shapes[1])` in the example.
- **One test has nearly all of them.** The test of the key press calls 2,551 of these 2,571 functions, one after the other. They need 10 s of LLVM. The test in the middle of the list calls 11 of them, with 0.04 s.

**The gain is in the first `set` of a large program,** and after each change that gives many functions new code, such as a new version of the compiler.

**In the compiler as a program, the compiler knows each call.** The probe also looked at the source of the compiler with 10 tests that compile small programs. Its first `set` makes 3,127 codes with 20.6 s of LLVM. The tests ran 774 functions, with 5.8 s. No function that ran comes behind an open call.

### A small edit

Measured on main 101245b2a with 3 or 4 processors, after a first `set` of the same program. Each edit was on a branch of its own. The edits of a function add a statement, and half of these statements can throw. The edits of a struct add a field. An edit counts here only when it reached a test.

| | Edits | New functions | Of them, a test called | LLVM of the time of the `set` | A `set` in the middle of the list |
|---|---|---|---|---|---|
| one function, the program for one key press | 100 | 130 | 70 (54 %) | 2.6 of 147 s (2 %) | 1.5 s |
| one function, the compiler as a program | 100 | 429 | 178 (41 %) | 5.9 of 279 s (2 %) | 3.2 s |
| one struct, the program for one key press | 20 | 211 | 76 (36 %) | 0.9 of 27 s (3 %) | 1.4 s |
| one struct, the compiler as a program | 20 | 2,244 | 693 (31 %) | 5.9 of 41 s (14 %) | 1.1 s |

- **An edit of a function gives new code to one function in most cases.** In the compiler, 98 of 100 edits have exactly one new function, and a test called it each time. The two others changed a function that its callers contain: 253 and 78 new functions.
- **In the program for one key press, 21 of the 100 edits have no new function, and in 37 others no test called a new one.** But LLVM needs only 0.03 s for such an edit.
- **The largest edit of a struct is a new field of `Node` in the compiler:** 1,156 new functions, 284 of them ran, and LLVM has 2.5 of 7.6 s. This plan can save at most 1.8 s of it. Of the 240 edits, only one other can save 1 s.

**The time of a small edit is in another place.** In the compiler, 61 of the 100 edits of a function need 3.1 to 6.1 s, and 38 need 0.2 to 0.8 s. A clock in the check found the cause for two of the slow ones, `fits_place` and `find_open_tree`: one question, `ASK_CYCLE_FACTS`. 1,245 functions of the compiler reach each other through calls, so they are one cycle. After an edit of one of them, the question solves the facts of all of them again, in 15 rounds: 18,675 solutions in 3.1 s, in one process. A repair is not a part of this plan.

### The whole ProjecturEd

The program has 2 tests now. The first edit after its load and its first build changed the body of one function, and both tests can reach this function. Measured two times on 2026-12-29 with the server a979845a0, 8 GB and 3 processors: 163.5 s and 430 s of the processor, and later 270.3 s and 759 s of the processor.
The second number is larger because more programs used the computer. All times below come from the second run, which had a clock in each part of the request.

| Codes | Count | Text for LLVM | LLVM, processor |
|---|---|---|---|
| functions that ran | 290 | 1.0 MB | 1.9 s |
| functions that did not run | 107,953 | 389.0 MB | 697.5 s |
| data: types, lists of methods and other tables | 46,398 | 53.6 MB | 28.2 s |
| together | 154,641 | 443.6 MB | 727.6 s |

| The parts of this `set` | Time | Processes |
|---|---|---|
| the check of the edit and the answer | 1.4 s | 1 |
| find all codes that the tests reach | 12.5 s | 1 |
| their numbers, keys and texts | 6.9 s | 1 |
| **machine code** | **247.0 s** | 3 |
| the codes into the store | 0.6 s | 1 |
| the table, the names, the run of both tests, and the results | 1.9 s | 1 or 2 |

- **The tests ran 0.3 % of the functions.** In the program for one key press, it was one of four.
- **The tests are the smallest part of ProjecturEd now.** Its test suites come later, and each one reaches a large part of the editor. So the first `set` with the first of them has the same problem.
- **The tests of the server in Giulia have it too:** the first edit with three tests compiles 5,783 functions in 24.8 s on two processors, and a test runs about 2,000 of them. This is measured on the branch `server-tests-frame`, which is not on `main`.

## 3. The forms that are possible

### 3.1 The two programs of 2026-12-26

Calculated from the measured time of each code and from the measured order in which each test calls its functions for the first time. The numbers are the time until the last test ends, without the check, and they count no time for a question of a test to the compile processes. The program for one key press had 21,199 codes with 48.0 s of LLVM in this measure, on main 101245b2a, and its tests ran 3,260 functions with 11.5 s.

- **Form 1:** a test waits at the first call, and nobody works ahead.
- **Form 2:** the compile processes make the known calls first. Then the tests start, and the free processors work ahead.
- **Form 3:** the tests start at once, and the free processors work ahead.

To work ahead means: when a test asks for a function, the free processes also make the functions that this one can call, and those that they can call, up to a depth of 2 or 4.

**The program for one key press:**

| | All codes before the run, as today | Form 1 | Form 2, depth 2 | Form 3, depth 2 | Form 3, depth 4 |
|---|---|---|---|---|---|
| 4 processors | 12.1 s | 8.5 s | 5.4 s | 4.8 s | 4.9 s |
| 8 processors | 6.1 s | **8.3 s** | 4.0 s | 3.7 s | 3.5 s |
| 16 processors | 3.1 s | **8.2 s** | **3.6 s** | **3.4 s** | 2.6 s |
| the time of the processor | 48 s | 12 s | 21 to 25 s | 19 to 25 s | 20 to 37 s |

**The compiler as a program:**

| | All codes before the run, as today | Form 1 | Form 2, depth 2 | Form 3, depth 2 | Form 3, depth 4 |
|---|---|---|---|---|---|
| 4 processors | 5.1 s | 3.0 s | **5.1 s** | 2.1 s | 2.1 s |
| 8 processors | 2.6 s | 2.4 s | **2.6 s** | 1.4 s | 1.4 s |
| 16 processors | 1.3 s | **2.3 s** | **1.3 s** | 0.9 s | 0.9 s |
| the time of the processor | 21 s | 6 s | 21 s | 8 to 13 s | 9 to 14 s |

The numbers in bold are no gain, or a loss.

- **Form 1 is too simple.** The test of the key press asks for 2,551 functions one after the other, while the other processors do nothing. With 8 processors it ends later than today.
- **Form 2 gives nothing for a program without open calls.** Each code of the compiler is a known call, so all of them come before the run, as today. The first version of this plan recommended this form.
- **Form 3 is the best one in both programs.** With 8 processors it saves 2.4 to 2.6 s for the key press and 1.2 s for the compiler.

Form 3:

1. The tests start at once.
2. A test waits only when it calls a function that is not ready. This function goes to the front of the list.
3. The free compile processes make the functions that a function of the list can call: its known calls, and the methods of its open calls.
4. When the last test ends, the compile processes stop. The codes that they finished go into the store, and nobody makes the others.

### 3.2 The whole ProjecturEd

The functions that the free processors would make ahead, counted in the same store. A depth of 2 means: the functions that a called function can call, and those that these can call.

| | Functions | LLVM, processor |
|---|---|---|
| form 1: only the functions that ran | 290 | 1.9 s |
| form 3, depth 1 | 584 | 3.5 s |
| form 3, depth 2 | 1,061 | 6.5 s |
| form 3, depth 4 | 2,181 | 12.5 s |
| all functions before the run, as today | 108,243 | 699.4 s |

The time of the first `set`, calculated from the times of [section 2](#the-whole-projectured). It has no cost for a wait:

| | All codes, as today | Form 1 | Form 3, depth 2 |
|---|---|---|---|
| 3 processors | 270 s (measured) | 35 s | 35 s |
| 8 processors | 114 s | 29 s | 28 s |
| the time of the processor | 759 s (measured) | 62 s | 66 s |

23 s of each number are the parts in one process, and the data has 28 s of the processor.

- **For this program, each form gives nearly the whole gain.** Form 3 can save at most the 1.9 s of the waits. Form 3 is necessary for programs whose tests call many functions, such as the key press.
- **So step 2 can show the gain alone,** with form 1. Step 3 adds the work ahead.

### 3.3 Why the plan was stopped, and why it is open again

**On 2026-12-26 the assistant recommended to build no form, and the owner stopped the plan.** The gain was 2.4 to 2.6 s of 28 s with 8 processors, just above the limit of step 1. A small edit gains nothing. The plan also changes two sentences of decision 42.

**The whole ProjecturEd is another case.** The gain there is about 235 of 270 s with 3 processors, and 92 % of the time of the processor (calculated). Three reasons from 2026-12-26 still hold:

- **Each work that uses more processors makes the gain smaller.** But many agents share this computer, so a `set` has 2 to 4 processors in most cases.
- **A small edit gains nothing,** and a person waits for small edits all day. So it must not lose anything ([section 6.5](#65-a-small-edit-stays-as-it-is)).
- **The cost of each question comes from the gain.** With 8 processors, all tests of the key press together wait 2,100 to 2,200 times.

**Only a test waits.** An instance, a program of `giulia run` and an executable get all code that they can reach before they start, as today. Section 5 says what this means for each of them.

**Rejected: the remaining codes in the background after the tests.** They cost 29 s of the processor, also for a program that nobody starts, and other agents need the processors of this machine.

**Rejected: cheap machine code for the functions that no known call reaches.** A test would then check another code than a person runs, and [decision 67](../../documentation/design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests) of the owner says the opposite.

## 4. What an agent sees when a function does not compile

LLVM can refuse the code of a function, or end in it. That is a fault of Giulia and not of the program. An error of the program is not in this section: the check looks at each function before all machine code, so the `set` shows it as today.

Two tests of the shapes, when LLVM refuses `get_size(Square)`:

| | Today | With this plan |
|---|---|---|
| `test_size_of_a_circle()`, which can reach it and does not call it | is in `blocked`, and has no result | **runs, and has its result** |
| `test_size_of_a_square()`, which calls it | is in `blocked` with `"error_in": "get_size(Square)"` | the same. The run stops at the call. |
| the field `error` of the answer about the tests | `a fault in the server: the machine code of get_size(Square): LLVM: …` | the same, when a test called the function |
| no test calls it | as in the first row | **the answer says nothing about it** |
| `build`, `run` and `start` | end with this fault | the same. They are the first ones that show it. |
| LLVM refuses a list of methods or another code without a function | each test that can reach it is in `blocked` | the same, because all data is made before the run |

- **An answer does not depend on the time.** A function that the free processors made ahead can have a fault too. When no test called it, the answer does not name it, because in another run nobody would have made it.
- **The list of the compiled functions** in the answer has the functions that a test called and that had no code before. Today it has all that the tests can reach. The functions that were made ahead are not in it, for the same reason.
- **For the development of Giulia,** a fault in a function that no test calls must not hide. A random comparison makes all codes each night and compares.

## 5. An instance, a program and an executable never wait

| | What happens at the start | What stays |
|---|---|---|
| **An instance** (`giulia start`) | The request makes all code that the instance can reach before the function of the agent runs. The first start after a large `set` is longer one time: about 4 s with 8 processors for the key press, and **about 230 s with 3 processors for the whole ProjecturEd.** Today the `set` needs this time. | No request in it waits at a call. When the instance takes an edit, it takes the new functions only when all of their code is there. |
| **A program** (`giulia run`) | The same. | No call waits. So the first key press is not late. |
| **An executable** (`giulia build`) | The build makes the codes that are missing, and its answer says how many. | The file has all code that it can reach, and needs no compiler. Its bytes do not change. |
| **A profile and a report about a test** (`profile`, `explain`) | They get all their code before the run, as today, because they measure or compare a run. | |

**The time does not go away for a person who starts the program after the `set`.** It moves from the `set` to the first `start` or `run`. It goes away only when nobody starts this program, or when an edit replaces a function before. A `build` for all x86-64 processors gains and loses nothing, because it has codes of its own.

**Tests that run in an instance gain nothing from this plan.** The comparisons with stock Julia run random programs in an instance or in an executable ([the plan without Julia](the-system-needs-no-julia.md)). These programs are small, so all their code is made fast. The tests of the server in Giulia are tests of a branch.
`set` and `test` run them, so they gain.

### The part of decision 42 that changes

[Decision 42](../../documentation/design/architecture-decisions.md#42-a-type-that-the-compiler-did-not-know-runs-general-code) of the owner has two sentences that this plan touches:

| The sentence of today | With this plan |
|---|---|
| "a program never waits for the compiler, and it needs no compiler when a user gets it" | **Stays,** and gets one more sentence: *the run of a test can wait at the first call of a function.* |
| "Which codes exist depends only on the program and its tests." | **Changes.** Which codes *can* exist still depends only on them. Which ones the store has already also depends on what ran. No result depends on it. |

These parts of decision 42 do not change:

- A type that the compiler did not know runs general code. It never waits for an exact code.
- "Rejected: the program waits until the code exists, as in Julia. The first key press is then late." This holds for an instance, a program and an executable. Nobody presses a key in a test.

## 6. How it works

```
   the process of the request           common memory                  the run process
   1. finds all codes that the          one word for each function:    4. has the address of each code
      tests reach, as today             missing, wished, in work,         that is ready
   2. makes all missing data            ready at a place, or a fault   5. a test calls a missing function:
   3. starts the compile processes ──►  ┌───────────────────────┐ ◄──     it writes the wish and waits
      and the tests                     │ wish: get_size(Circle)│
                                        └───────────┬───────────┘
   7. writes the called codes           the compile processes
      into the store, in the order      6. take a wish first, and else a function that a called one can call
      of the request
```

### 6.1 How a call finds that the code is missing

Each call goes through a table with one address for each function. The table also has all that a call needs to wait:

1. The place of a missing function gets the address of an entry. This is a machine code of 16 bytes, and each missing function has its own one.
2. The call goes to this entry, and the entry gives the number of the function to `enter_late_call` in [Call.c](../../runtime/Call.c). This code keeps the registers of the call and goes to a stack of its own.
3. It looks into the common memory. When the code is ready, it takes it. Else it writes the wish and waits.
4. It writes the address of the code into the table and goes to the start of the function. The next call finds the code itself.

- **The code of the callers does not change,** because the entry keeps all registers. So a test runs the same code as today, and as an executable ([decision 67](../../documentation/design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests)).
- **A process that a test makes can ask too.** The tests of the server do this. Each process waits for its word of the common memory, so two of them never mix their answers, as they could with one pipe. When the request ends, a process that still waits ends too.
- **The first process of the tests takes the ready codes into its table before it starts the next test.** So the next test does not ask for them.
- **`find_block` in [WaitingCalls.c](../../runtime/WaitingCalls.c) reads each address of the table as the start of a code.** So the entries must lie before the code, or this function must know them.

### 6.2 All data is ready before the tests start

A list of methods or the description of a type is read and not called, so it can not ask. The form of 2026-12-26 wanted to make each function together with the data that it names. This gives a wrong result:

```julia
struct Label
    text::String
end

function make_list(value::T) where {T}
    return T[value]
end

function is_label_list(list)
    return list isa Vector{Label}
end

function test_list_of_labels()
    values = Any[Label("a")]
    return is_label_list(make_list(values[1]))
end
```

- When general code runs `make_list(values[1])`, the run needs the type `Vector{Label}`. It searches it among the descriptions of all types in the table (`make_known_types` in [MadeType.h](../../runtime/MadeType.h)), and it reads this list one time.
- Only `is_label_list` names `Vector{Label}`, and nobody called it yet. So its data would not be there, and the run would make a new type with another number.
- Then `is_label_list` comes with the description of the program. The two numbers differ, so `isa` gives `false`. The test fails, and in Julia it passes.

**So the request makes all missing data before the tests, as today.** The data is 30 % of the codes of the whole ProjecturEd and 4 % of the time of LLVM. A code is data when its text for LLVM has no function.

**This was the largest risk of the plan.** One part of it stays as a guard: a place of the table that has neither a code nor data keeps the address 0, where nobody has access. So a mistake ends the test with a clear fault, and never with a wrong value.

### 6.3 The store gets only the codes that a test called

A code that comes late lies in a file in memory. The compile processes write it, and the tests run it from there. The file lies in the second half of the addresses that the run process keeps free for the code file (64 GB). So a walk over the calls that wait finds it as each other code.

After the last test, the request writes codes into the store: only those that a test called, in the order of the request, in one transaction. The codes that nobody called go away.

```
   one processor:     get_size(Circle) is called                       the store gets  get_size(Circle)
   16 processors:     get_size(Circle) is called,                      the store gets  get_size(Circle)
                      get_size(Square) was made ahead
```

- **Why:** the store does not depend on the order of the work ([decision 290](../../documentation/design/architecture-decisions.md#290-the-store-does-not-depend-on-the-order-of-the-work)), and one processor and many give the same bytes ([decision 258](../../documentation/design/architecture-decisions.md#258-the-compile-processes-take-their-work-from-one-list)). Which functions were made ahead depends on the time. Which ones a test called does not.
- **What it costs:** the work ahead is lost when a later edit calls such a function. In the whole ProjecturEd, this is at most 4.6 s of the processor with depth 2.
- **A test with `outside_effect` can call other functions in another run.** Then the store has other codes, as the table `runs` has other rows today.
- **A stop in the middle, such as signal 9, leaves a good store.** The late codes of this run are lost, and nothing else.

### 6.4 What the compile processes do

- **They start after the search for the reached codes,** as copies of the request. So each one has the program and the texts for LLVM in its memory. Today the request writes the numbers of the slots into each text before the copies start, in one process. In the new form, a compile process does this for the function that it takes.
- **The order of their work:** first a wish, then the functions that a called function can call, by their distance from it. The depth is 2. Step 3 measures 1, 2 and 4.
- **Each function has one process.** The shared list of today does not keep this promise: in the measure, 858 of 154,642 codes were made two times, which cost 5.8 s of the processor. The system call `lseek` does not move the place of a shared file in one step on Linux 7.0. The result stays correct, because both codes are equal.
  The common memory uses one instruction of the processor for this step. The shared list gets the lock of a file that a path opens (fault 315).
- **They stop when the last test ends.** So a program whose tests call few functions needs few codes, and not all.
- **The threads of the search for free memory change nothing.** They live only during one step of a search, so a copy of the request never misses one. The later threads of the check end before the copies start. This is a rule for [the plan of these threads](the-processors-share-the-answers-of-a-check.md).

### 6.5 A small edit stays as it is

When at most 16 functions are missing, the request makes all of them before the run, as today. The number does not depend on the processors, so the answer has the same bytes on each computer.

- 98 of 100 edits of a function in the compiler give one function new code. For such an edit, common memory and more processes cost more than they save.
- The answer follows the same rules in both ways. It names a function that LLVM can not compile only when a test called it.

### 6.6 What each other promise becomes

| The promise | With this plan |
|---|---|
| **The result of a test depends only on the code.** The limit counts processor time, and the test has a clock of its own. | Stays. The compile runs in other processes, so its time does not count, and the clock of the test does not move with it. |
| **A test that declares `outside_effect` has the clock of the system.** 125 of the 131 tests of the key press declare it, and both tests of ProjecturEd. | **Changes.** `time_ns()` stands still while the test waits for a function, so a test that measures a key press does not measure the compiler. `time()` is the time of the system as today. A limit for a sleep does not count the wait. |
| **Several agents work at the same time.** | Stays. A request looks into the store first. Two requests can make the same code at the same time. This is lost work and never a wrong result, because both codes have the same key. |
| **A `collect` beside the tests changes no result.** | Stays. The late codes are in the memory of the run, and the request holds the lock of the code file as today. |
| **The two servers give the same answers.** | The list of the compiled functions changes ([section 4](#4-what-an-agent-sees-when-a-function-does-not-compile)). The server in Julia must give the same list, or it is gone when step 3 lands. |
| **Each answer of the compiler stays in the store.** | Stays. The texts for LLVM of all functions that the tests reach go into the store as today. Only the machine code comes late. |

## 7. The answers of the owner

All three are decisions of the owner of 2026-12-29. The changes of [section 1.1](#11-what-changed-on-2026-12-29) do not change what they mean.

1. **A test can wait for the compiler at the first call of a function. A program, an instance and an executable never wait.** Section 5 has the two sentences of decision 42 that change.
2. **`set` says nothing about a function that LLVM can not compile, when no test calls it.** It is a fault of Giulia and not of the program. `build`, `run` and `start` still name the function. This becomes decision 309.
3. **`time_ns()` stands still while a test with `outside_effect` waits for a function.** So a test sees only its own time. This becomes decision 310.

The step that builds a decision writes it into [the document of the decisions](../../documentation/design/architecture-decisions.md).

These points are proposals of the assistant, which the owner approves with the plan:

- The codes that no test called are made at the first `build`, `run` or `start` that needs them, and not in the background.
- The final form is form 3. Step 2 has only the wait, and step 3 adds the work ahead.
- The changes of [section 1.1](#11-what-changed-on-2026-12-29): all data before the tests, only called codes in the store, common memory for the wishes, and the old way for at most 16 missing functions.

## 8. The steps

Four steps. Each one lands alone, after its own word of the owner, and step 1 does not land.

- [x] **Step 1: the probe.** Done on 2026-12-26. The numbers are in sections 2 and 3. The gain is just above the limit below, and the owner stopped the plan after this step. The probe was a copy of the source, and no branch has it. It counts, without a change of the compiler, how many of the new codes run after an edit: 100 random edits of one function and 20 edits of a struct, in the program for one key press and in the compiler as a program. It also writes down the order in which each test calls its functions for the first time, and
  calculates section 3 again with this order.
  *Done when* the plan has these numbers. If the best form then saves less than 2 s of the first `set` with 8 processors, or less than 15 s of the processor, the plan goes back to the owner.
- [x] **Step 2: a run of tests asks for a missing function.** The entry for each missing function, the common memory, the file in memory for the late codes, and all data before the run. The compile processes make only the wishes. Only a setting of the tests of Giulia uses it.
  *Done when:*
  - A random comparison finds no difference between a run with all code and a run that starts with no function: the results, the functions that ran, the selections, the kept results, and the bytes of the store. It also stops a run with signal 9 at random moments, and puts a fault into LLVM for one function.
  - The tests of the server in Giulia pass with the setting, because they make processes of their own.
  - The program of [section 6.2](#62-all-data-is-ready-before-the-tests-start) is a test.
  - The plan has the time of one wait, and the time of the first `set` of the whole ProjecturEd with the setting. When this `set` is above the limit of step 3, the plan goes back to the owner.
- [ ] **Step 3: `set` and `test` use it, and the free processors work ahead.** The tests start when the data is ready. *Done when* [the limits](#81-the-limits-of-step-3) hold.
- [ ] **Step 4: the other commands make the rest.** `build`, `run` and `start` make the codes that are missing, and their answer says how many. A random comparison with all code runs each night. The documents and the decisions get the new rule. *Done when* the measure of the first `build` and of the first `start` after a `set` is in the plan, and `executables` finds no
  difference.

### 8.1 The limits of step 3

**The whole ProjecturEd.** The first `set` after the load and the first build, with 8 GB and 3 processors. The numbers of `main` and of the branch come from one job, one after the other, because the speed of the computer changes.

| | `main` | Calculated | Limit |
|---|---|---|---|
| time | 270 s | 13 % of `main` | **at most 20 %** |
| time of the processor | 759 s | 9 % | **at most 12 %** |
| largest memory of all processes together | 7.4 GB | not known | **not more than `main`** |

**The program for one key press.** The old limits were 26 s with 8 processors, when `main` needed 28 s, and 57 s of the processor, when it needed 76 s. They stay as shares, because `main` changes:

| | Limit |
|---|---|
| time with 8 processors | at most 95 % of `main` |
| time with 4 processors | at most 85 % |
| time of the processor | at most 75 % |

**Each program:**

- An edit of one function is at most 2 % slower in the exact measures.
- The answer and the store have the same bytes with 1, 4 and 16 processors.
- The first edit of the tests of the server in Giulia is not slower. Its new time comes into this plan.

### 8.2 What step 2 found

The setting is the variable `GIULIA_LATE_CODE` of the server: the largest number of missing functions that a request makes before the tests. Without it, all is as before. The design of [section 6](#6-how-it-works) holds. These points are new, and they are proposals of the assistant:

- **The common memory is in C** ([LateCode.c](../../runtime/LateCode.c)), because the language has no operation that changes a number in one step for all processes. The server calls these functions like those of a library.
- **A late call uses no signal.** In the first form, the table had an address without access for a missing function, and the handler of `SIGSEGV` waited for the code. A test of the server in Giulia takes this signal away with a C function, and then its next late call ended the process. So each missing function has an entry of its own now ([section 6.1](#61-how-a-call-finds-that-the-code-is-missing)).
- **A wish is one change of the state of the function,** and not an entry in a list. In the first form, signal 9 between two steps of a list could lose a wish, and the test waited without an end. The list is there too, but only as the fast way: a compile process without work looks at all states after a second.
- **A test that calls a function without machine code has an outcome of its own,** and the server reports it as `blocked` by this function. This also holds when only a process that the test made called it.
- **The request collects the numbers of all slots that a late function names** when it writes them into the store. The compile processes take them from this list. The list of the reached functions is not enough by its construction.
- **The run process writes its answers into a file in memory** and not into a pipe. So the request can wait for the ends of all processes with one call.
- **The shared list of the compile processes had fault 315,** which is repaired on a branch of its own.

**The checks.** All of them use the setting 0, so each missing function comes late:

| Check | Result |
|---|---|
| random comparison `late-code`, 40 rounds with the seeds 3000 to 3039 | no difference. Signal 9 ended 14 runs of tests, 10 compile processes beside the tests and 91 other processes of a request. 104 times, LLVM could not make one function. In 165 builds, the executable had the same bytes |
| 40 rounds with the seeds 2000 to 2039, before a late call had an entry of its own | no difference |
| the 338 tests of the server in Giulia, on the branch `server-tests` together with this one | 332 pass. The 6 others compare the number of the compiled functions, which is smaller now |
| 23 test files of the server in Julia | 13 pass. 10 differ only in the number or the list of the compiled functions. One more check in `NewServerTest` ends a compile process that has no work yet |
| the program of [section 6.2](#62-all-data-is-ready-before-the-tests-start) | a test in [LateCodeTest.jl](../../test/LateCodeTest.jl) |

So step 3 must change the expected numbers in these 6 tests and in the 10 files. When `server-tests` is on `main`, the list `test/server-groups` also needs `server/LateCode.gl`.

**The time of one wait.** A test calls a chain of 400 functions, each one for the first time. One wait is the time from the call to the start of the function, and it has the work of LLVM in it:

| | 2 processors | 1 processor |
|---|---|---|
| a function with one call and one sum | 2.1 ms | 2.2 ms |
| a function with five more steps | 4.2 ms | 3.7 ms |
| the whole `set` of these 800 functions with late code | 2.20 s | 2.91 s |
| the same `set` with all code before the tests | 1.60 s | 2.81 s |

This chain is the worst case: the tests call all functions, and each one only after the one before it. So one compile process works, and the others wait. The functions that the free processors make ahead in step 3 are for this case.

**The whole ProjecturEd.** One job on 2026-12-29 with 8 GB and 3 processors loaded the program, made the first executable, and then made the first edit four times, each time from a copy of the same store. The order was late, all, all, late. The edit changes `get_document_title(TaskStream)`, and 2 tests reach it.
The computer was busy, so the time on the clock is rough. The numbers are the means of two runs:

| The first edit | All code before the tests | Late code | Share | Limit of step 3 |
|---|---|---|---|---|
| time | 164.7 s | 25.0 s | 15 % | 20 % |
| time of the processor | 454.6 s | 41.4 s | 9 % | 12 % |
| largest memory of all processes together | 7.5 GB | 4.0 GB | 53 % | 100 % |
| codes for the tests in the store after it | 154,643 | 46,619 | 30 % | |

So all three limits of step 3 hold, and the plan does not go back to the owner here.

**A point for step 3: a later edit must not pay for the functions that nobody called.** After the first edit, 108,024 functions still have no code. Then `giulia test application --again` needs 4.0 s in place of 2.8 s, and 4.4 s of the processor in place of 2.9 s, although the store has the code of each function that the tests call. The code of the server gives a cause: each request finds the texts of all functions without code again and prepares them. This cause is not measured, so step 3 starts with a measure of the parts of such a request.
The rule of [section 6.5](#65-a-small-edit-stays-as-it-is) does not help, because it counts all functions without code, and there are always more than 16 of them. A proposal of the assistant for step 3: the exchange gets only the slots, and a compile process reads the text of a function from the store when a test calls it. And step 3
gets one more limit: the second edit of the whole ProjecturEd is at most 2 % slower than with all code.
When a compile process reads a text itself, a name in it can be new for the table of names of this process. The work on one function runs in an arena then. A write from the arena into an older value keeps the result right, but the garbage of this function can then wait for the next search of the process. So a process that finds new names in most texts reads them before it enters the arena.

## 9. The risks

- **The one process that finds the codes stays.** The search for the codes, their keys and the store need 23 s of the 270 s, and this plan does not change them. They are then two thirds of the first `set` of the whole ProjecturEd. The threads of [the plan of the check](the-processors-share-the-answers-of-a-check.md) can help there later.
- **The calculation of section 3 has no cost for a wait.** All tests of the key press together ask 1,800 to 2,700 times, and one test has most of these questions, one after the other. With one millisecond for each question, most of the gain is lost. Step 2 measures it.
- **A small edit gains nothing.** The rule of section 6.5 keeps its old way, and step 3 has a limit for it.
- **The gain depends on the free processors.** On a machine with one free processor, form 3 is form 1. It is then better than today, because 12 s of LLVM take the place of 48 s in the key press.
- **More memory:** the compile processes live as long as the tests, and they are copies of the request. Each page that the request or a copy changes then exists two times. Step 3 has a limit for the memory.
- **A place that reads code as data.** The run process reads the size of a code before its start, for the calls that wait. A search in `runtime/` for each use of the table is a part of step 2.
