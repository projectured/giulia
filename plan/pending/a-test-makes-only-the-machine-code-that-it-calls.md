# A test makes only the machine code that it calls

> **Status (2026-12-26): a proposal of the assistant.** The owner asked for this plan on 2026-12-26. The plan itself is not approved, and nothing of it is built. Section 7 has the questions for the owner. The numbers of section 2 are measured, and those of section 3 are calculated from them.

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
- With [one shared list for the compile processes](the-check-of-a-program-uses-all-processors.md), which is built on a branch and not on `main`, the same `set` needs 28 s. This plan counts from there.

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

**The gain is in the first `set` of a large program,** and after each change that gives many functions new code, such as a new version of the compiler. For a small edit nobody measured it. Step 1 does.

## 3. The forms that are possible

Calculated from the time of each code and from the functions that each test called. The order of the calls inside a test is not measured. The calculation takes the order of the calls in the texts. The first three rows count only LLVM, until the last test has its code.

| | All codes before the run, with the shared list | Form 1: a test waits at the first call | Form 2: form 1, and the free processors work ahead |
|---|---|---|---|
| 4 processors | 13.1 s | 12.0 s | 5.7 to 6.6 s |
| 8 processors | 6.5 s | **11.6 s** | 2.9 to 4.2 s |
| 16 processors | 3.3 s | **11.4 s** | 1.4 to 3.2 s |
| the time of the processor | 52 s | 15 s | 23 to 32 s |
| the first `set` with 8 processors | 28 s | 33 s | 24 to 26 s |
| the first `run`, `build` or `start` after it | no wait for old code | up to 38 s of the processor, about 5 s, one time | up to 29 s of the processor, about 4 s, one time |

**Form 1 is too simple.** The known calls are ready soon, and then the test of the key press asks for 2,551 functions one after the other, while 7 processors do nothing. So the `set` is later than today with 8 processors. Form 1 saves only the time of the processor.

**The assistant recommends form 2.**

1. The compile processes make the known calls first.
2. The tests start. The compile processes go on with the functions that the running tests can call next: the methods of the open calls in the functions that just ran, the newest ones first.
3. A test waits only when it calls a function that is not ready. This function goes to the front of the list.
4. When the last test ends, the compile processes stop. The codes that they finished go into the store, and nobody makes the others.

The lower number of form 2 needs the marks of the functions that ran, which the tests write already. The upper number needs only the questions for missing functions. Step 1 selects one.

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

| The promise | With form 2 |
|---|---|
| **The result of a test depends only on the code.** The limit counts processor time, and the test has a clock of its own. | Stays. The compile runs in other processes, so its time does not count, and the clock of the test does not move with it. |
| **A test that declares `outside_effect` has the clock of the system.** 125 of the 131 tests of section 2 declare it, also the test of the key press. | **Changes.** `time_ns()` stands still while the test waits for a function, so a test that measures a key press does not measure the compiler. `time()` is the time of the system as today. |
| **A stop in the middle, such as signal 9, leaves a good store.** | Stays. The codes of the known calls go into the store before the run, and the others at its end, each time in one transaction. A stop loses only the codes of the second group. |
| **Several agents work at the same time.** | Stays. A request looks into the store first. Two requests can make the same code at the same time. This is lost work and never a wrong result, because both codes have the same key. |
| **The store keeps machine code by the hash of its text.** | Stays. The place of a code in the code file then depends on the order of the calls. Its bytes do not. |

**How a call finds that the code is missing.** Each call goes through a table with one address for each function. The place of a missing function gets the address of a small entry that knows the number of the function. The entry stops the test and asks the process of the request, which still has the program in memory. This process
gives the function to the compile processes, and the entry writes the address into the table and goes on with the call. The code of the callers does not change.

**Data can not ask.** A list of methods or the description of a type is read and not called. So a function always comes together with all data that it names, also through other data. A missing piece would give a wrong value or a signal and no clear error. This is the largest risk of the plan, and the proof of step 2 looks at it.

## 7. The questions for the owner

1. **Can a test wait for the compiler at the first call of a function, while a program, an instance and an executable never wait?** Section 5 has the two sentences of decision 42 that change. The assistant recommends yes: a test does not see the wait.
2. **Can the `set` say nothing about a function that LLVM can not compile, when no test calls it?** The assistant recommends yes. It is a fault of Giulia and not of the program, and `build`, `run` and `start` still name the function.
3. **Can `time_ns()` stand still while a test with `outside_effect` waits for a function?** The assistant recommends yes. Without it, such tests need all their code before the run, and then the plan saves nothing for the editor.

These points are proposals that the owner approves with the plan:

- The codes that no test called are made at the first `build`, `run` or `start` that needs them, and not in the background.
- Step 1 starts after the shared list is on `main`, because this plan needs the list.

## 8. The steps

Four steps. Each one lands alone, after its own word of the owner, and step 1 does not land.

- [ ] **Step 1: the probe.** It counts, without a change of the compiler, how many of the new codes run after an edit: 100 random edits of one function and 20 edits of a struct, in the program for one key press and in the compiler as a program. It also writes down the order in which each test calls its functions for the first time, and
  calculates section 3 again with this order.
  *Done when* the plan has these numbers. If form 2 then saves less than 2 s of the first `set` with 8 processors, or less than 15 s of the processor, the plan goes back to the owner.
- [ ] **Step 2: a run of tests asks for a missing function.** The small entry, the question to the process of the request, and the data that comes with a function. Only a setting of the tests of Giulia uses it. *Done when* a random comparison finds no difference between a run with all code and a run that starts with no code: the results, the
  functions that ran, and the kept results. It also stops a run with signal 9 at random moments, and puts a fault into LLVM for one function.
- [ ] **Step 3: `set` and `test` use it, and the free processors work ahead.** The known calls first, then the run. *Done when* the first `set` of the program for one key press needs at most 57 s of the processor and at most 26 s, both with 8 processors, the answer has the same bytes with 1, 4 and 16 processors, and an edit of one function is at
  most 2 % slower in the exact measures.
- [ ] **Step 4: the other commands make the rest.** `build`, `run` and `start` make the codes that are missing, and their answer says how many. A random comparison with all code runs each night. The documents and the decisions get the new rule. *Done when* the measure of the first `build` after a `set` is in the plan, and `executables` finds no
  difference.

## 9. The risks

- **The order of the calls is a guess in section 3.** With another order, form 2 can wait more often. Step 1 measures it.
- **A small edit gains nothing or little.** It needs few codes. The entry and the question must not make it slower, and step 3 has a limit for that.
- **The gain depends on the free processors.** On a machine with one free processor, form 2 is form 1. It is then still better than today, because 15 s of LLVM take the place of 52 s.
