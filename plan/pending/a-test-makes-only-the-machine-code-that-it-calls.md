# A test makes only the machine code that it calls

> **Status (2026-12-29): opened again by the owner.** A test can wait at the first call of a function, which is question 1 of [section 7](#7-the-questions-for-the-owner). Steps 2 to 4 are not built. The reason is a measure with the whole editor: the first edit after its load needed 163.5 s, because two tests compiled 154,642 functions, and
> they used 445 of them. About 130 s of this time are the compile in three processes, which is calculated
> ([the measure](a-build-copies-what-did-not-change.md#6-the-first-edit-after-a-load)).
>
> **The state before, on 2026-12-26: stopped by the owner after step 1, the probe.** The words of the owner: "yes, stop the test plan and land the three plan files". The gain of the first `set` with 8 processors is just above the limit of the plan, and a small edit gains nothing. The price is a large change and another rule about machine code in decision 42. Steps 2 to 4 are not built.
>
> - **A small edit gains nothing.** An edit of one function gives one function new code in most cases, and LLVM has 2 % of the time of the `set`.
> - **The first `set` of a large program gains 2.4 to 2.6 s of 28 s with 8 processors,** at most 0.5 s with 16, and 7 s with 4. This is calculated from the measured order of the calls.
> - Section 3 has the numbers, and its last part says why the assistant recommended to stop, and what can change this. Sections 4 to 7 describe the design for that case.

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

## 2. The problem in numbers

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

## 3. The forms that are possible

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

**The assistant recommended to build no form now, and the owner stopped the plan.**

- **The gain is just above the limit of step 1.** This limit is 2 s of the first `set` with 8 processors and 15 s of the processor. Form 3 saves 2.4 to 2.6 s of 28 s, and 20 to 23 s of the processor. The cost of each question comes from this gain, and the calculation has none: with 8 processors, all tests together wait 2,100 to 2,200 times.
- **Each work that uses more processors makes the gain smaller.** With 16 processors it is 0.5 s or a loss.
- **A small edit gains nothing,** and a person waits for small edits all day.
- **The price is high.** The plan changes two sentences of decision 42, and a missing piece of data can give a wrong value without a clear error.

**What can change this recommendation:** a machine with few free processors. With 4 processors, form 3 saves 7 s of the first `set` for the key press. The same is true when many agents share one machine, because form 3 needs only half of the time of the processor. The whole editor has more codes: its first edit compiled 154,642 of them in about 130 s with 3 processors, and the tests used 445.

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

- **An answer does not depend on the time.** A function that the free processors made ahead can have a fault too. When no test called it, the answer does not name it, because in another run nobody would have made it.
- **The list of the compiled functions** in the answer has the functions that a test called and that had no code before. Today it has all that the tests can reach. The functions that were made ahead are not in it, for the same reason.
- **For the development of Giulia,** a fault in a function that no test calls must not hide. A random comparison makes all codes each night and compares.

## 5. An instance, a program and an executable never wait

| | What happens at the start | What stays |
|---|---|---|
| **An instance** (`giulia start`) | The request makes all code that the instance can reach before the function of the agent runs. The first start after a large `set` is longer one time: about 4 s with 8 processors for the program of section 2. | No request in it waits at a call. When the instance takes an edit, it takes the new functions only when all of their code is there. |
| **A program** (`giulia run`) | The same. | No call waits. So the first key press is not late. |
| **An executable** (`giulia build`) | The build makes the codes that are missing, and its answer says how many. | The file has all code that it can reach, and needs no compiler. Its bytes do not change. |
| **A profile and a report about a test** (`profile`, `explain`) | They get all their code before the run, as today, because they measure or compare a run. | |

### The part of decision 42 that changes

[Decision 42](../../documentation/design/architecture-decisions.md#42-a-type-that-the-compiler-did-not-know-runs-general-code) of the owner has two sentences that this plan touches:

| The sentence of today | With this plan |
|---|---|
| "a program never waits for the compiler, and it needs no compiler when a user gets it" | **Stays,** and gets one more sentence: *the run of a test can wait at the first call of a function.* |
| "Which codes exist depends only on the program and its tests." | **Changes.** Which codes *can* exist still depends only on them. Which ones the store has already also depends on what ran. No result depends on it. |

These parts of decision 42 do not change:

- A type that the compiler did not know runs general code. It never waits for an exact code.
- "Rejected: the program waits until the code exists, as in Julia. The first key press is then late." This holds for an instance, a program and an executable. Nobody presses a key in a test.

## 6. What each other promise becomes

| The promise | With form 3 |
|---|---|
| **The result of a test depends only on the code.** The limit counts processor time, and the test has a clock of its own. | Stays. The compile runs in other processes, so its time does not count, and the clock of the test does not move with it. |
| **A test that declares `outside_effect` has the clock of the system.** 125 of the 131 tests of section 2 declare it, also the test of the key press. | **Changes.** `time_ns()` stands still while the test waits for a function, so a test that measures a key press does not measure the compiler. `time()` is the time of the system as today. |
| **A stop in the middle, such as signal 9, leaves a good store.** | Stays. The codes go into the store at the end of the run, in one transaction. A stop loses the codes of this run and no other. |
| **Several agents work at the same time.** | Stays. A request looks into the store first. Two requests can make the same code at the same time. This is lost work and never a wrong result, because both codes have the same key. |
| **The store keeps machine code by the hash of its text.** | Stays. The place of a code in the code file then depends on the order of the calls. Its bytes do not. |

**How a call finds that the code is missing.** Each call goes through a table with one address for each function. The place of a missing function gets the address of a small entry that knows the number of the function. The entry stops the test and asks the process of the request, which still has the program in memory. This process
gives the function to the compile processes, and the entry writes the address into the table and goes on with the call. The code of the callers does not change.

**Data can not ask.** A list of methods or the description of a type is read and not called. So a function always comes together with all data that it names, also through other data. A missing piece would give a wrong value or a signal and no clear error. This is the largest risk of the plan, and the proof of step 2 looks at it.

## 7. The questions for the owner

The owner answered question 1 on 2026-12-29 with yes. Questions 2 and 3 are open, and step 2 needs their answers.

1. **Can a test wait for the compiler at the first call of a function, while a program, an instance and an executable never wait?** Section 5 has the two sentences of decision 42 that change. The assistant recommends yes: a test does not see the wait.
2. **Can the `set` say nothing about a function that LLVM can not compile, when no test calls it?** The assistant recommends yes. It is a fault of Giulia and not of the program, and `build`, `run` and `start` still name the function.
3. **Can `time_ns()` stand still while a test with `outside_effect` waits for a function?** The assistant recommends yes. Without it, such tests need all their code before the run, and then the plan saves nothing for the editor.

These points are proposals that the owner approves with the plan:

- The codes that no test called are made at the first `build`, `run` or `start` that needs them, and not in the background.
- When a step is built, it uses form 3.

## 8. The steps

Four steps. Each one lands alone, after its own word of the owner, and step 1 does not land.

- [x] **Step 1: the probe.** Done on 2026-12-26. The numbers are in sections 2 and 3. The gain is just above the limit below, and the owner stopped the plan after this step. The probe was a copy of the source, and no branch has it. It counts, without a change of the compiler, how many of the new codes run after an edit: 100 random edits of one function and 20 edits of a struct, in the program for one key press and in the compiler as a program. It also writes down the order in which each test calls its functions for the first time, and
  calculates section 3 again with this order.
  *Done when* the plan has these numbers. If the best form then saves less than 2 s of the first `set` with 8 processors, or less than 15 s of the processor, the plan goes back to the owner.
- [ ] **Step 2: a run of tests asks for a missing function.** The small entry, the question to the process of the request, and the data that comes with a function. Only a setting of the tests of Giulia uses it. *Done when* a random comparison finds no difference between a run with all code and a run that starts with no code: the results, the
  functions that ran, and the kept results. It also stops a run with signal 9 at random moments, and puts a fault into LLVM for one function.
- [ ] **Step 3: `set` and `test` use it, and the free processors work ahead.** The tests start at once. *Done when* the first `set` of the program for one key press needs at most 57 s of the processor and at most 26 s, both with 8 processors, the answer has the same bytes with 1, 4 and 16 processors, and an edit of one function is at
  most 2 % slower in the exact measures.
- [ ] **Step 4: the other commands make the rest.** `build`, `run` and `start` make the codes that are missing, and their answer says how many. A random comparison with all code runs each night. The documents and the decisions get the new rule. *Done when* the measure of the first `build` after a `set` is in the plan, and `executables` finds no
  difference.

## 9. The risks

- **The calculation of section 3 has no cost for a question.** All tests of the key press together ask 1,800 to 2,700 times, and one test has most of these questions, one after the other. With one millisecond for each question, most of the gain is lost.
- **A small edit gains nothing.** The entry and the question must not make it slower, and step 3 has a limit for that.
- **The gain depends on the free processors.** On a machine with one free processor, form 3 is form 1. It is then better than today, because 12 s of LLVM take the place of 48 s.
