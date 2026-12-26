# A test makes only the machine code that it calls

> **Status (2026-12-26): a proposal of the assistant.** The owner did not approve it, and nothing of it is built. Section 6 has the questions for the owner. The numbers of section 2 are measured, and those of section 3 are calculated from them.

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

Measured on 2026-12-26 with the program of the editor for one key press: 5,515 definitions and 130 tests, 8 processors, a machine with other work. [Section 5.9 of the plan of the parallel check](the-check-of-a-program-uses-all-processors.md#59-the-parts-after-the-two-repairs-and-what-llvm-does) has the way of the measure.

- The first `set` needs 28.3 s and 70.4 s of the processor. LLVM has 9.4 s of the first number and 51.0 s of the second.
- 12,192 of the functions never run. They need 42.5 s of LLVM, which is 83 %.
- 1,119 functions run. They need 4.9 s of LLVM.

**The compiler can not know the 1,119 before the run.** Two ways were tried on the same program:

| What the server makes before the run | Codes | LLVM, processor | Functions that ran and are not there |
|---|---|---|---|
| all that the tests can reach, as today | 20,706 | 51.9 s | 0 |
| what the rule of `giulia build` keeps: only methods for types that the tests can make | 16,921 | 46.3 s | not comparable, see below |
| what the tests reach by calls whose method the compiler knows | 1,220 | 3.1 s | 545 of 1,119 |

- **The rule of `giulia build` does not help.** It saves 11 % of LLVM, and the rule itself needed 24 s for this program. An executable calls the methods of an open value with another form of code than a test ([decision 161](../../documentation/design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)), so the last column has no number.
- **The known calls are not enough.** They reach about one half of the functions that run. The other half comes behind an open call, as `get_size(shapes[1])` in the example.

**The gain is in the first `set` of a large program,** and after each change that gives many functions new code, such as a new version of the compiler. For a small edit nobody measured it. Step 1 does.

## 3. The forms that are possible

| | Today | Form 1: the first call waits | Form 2: known calls first, the rest in the background | Form 3: known calls first, the rest at the first call |
|---|---|---|---|---|
| the `set` with its test results | 28 s | 19 to 27 s | 28 s; the answer about the errors after 16 s | 19 to 25 s |
| the processor time of this `set` | 70 s | 24 to 28 s | 70 s, a part of it later | 25 to 28 s |
| a `test` directly after it | kept results | kept results | waits for the end of the background | kept results |
| the first `run`, `build` or `start` after it | no wait for old code | up to 43 s of the processor, about 6 to 8 s, one time | no wait after the end of the background | as form 1 |
| the largest wait at one call | none | 0.6 s | none | 0.6 s |
| all waits of one test, at most | none | 4.9 s | none | 2.6 s |

The lower number of a form is the best case. The upper number is for one test that calls all missing functions one after the other, and that also needs all data.

**Form 2 does not do what its name says.** Its idea is that the tests start early and never wait. But 545 of the 1,119 functions are not there after the known calls. So the tests must wait until the background made all codes, and the results come as late as today. Form 2 also saves nothing of the processor. It gives only an earlier
answer about the errors.

**The assistant recommends form 3, without a background.** The known calls use all processors before the run, so a test waits only at an open call. The codes that no test calls are not made at all. Work in the background would spend the same 42 s of the processor, and other agents need the processors of this machine.

**Only a test waits.** [Decision 42](../../documentation/design/architecture-decisions.md#42-a-type-that-the-compiler-did-not-know-runs-general-code) of the owner says that a program never waits for the compiler, because the first key press is then late. It stays for `giulia run`, for an instance and for an executable. They get all code that they can reach
before they start, as today. Nobody presses a key in a test, and the test does not see the wait (section 4).

**Rejected: cheap machine code for the functions that no known call reaches.** A test would then check another code than a person runs, and [decision 67](../../documentation/design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests) of the owner says the opposite.

## 4. What each promise becomes with form 3

| The promise | With form 3 |
|---|---|
| **An executable has all code that it can reach,** and needs no compiler. | Stays. The first `build` makes the codes that no test called. It is longer one time. |
| **An instance keeps its values, and no request waits at a call.** | Stays. A request gets all code that it can reach before it runs, as today. The first request with a large open call is longer one time. |
| **The result of a test depends only on the code.** The limit counts processor time, and the test has a clock of its own. | Stays. The compile runs in another process, so its time does not count, and the clock of the test does not move with it. |
| **A test that declares `outside_effect` has the clock of the system,** so it can measure time. | Such a test gets all its code before the run, as today. |
| **A stop in the middle, such as signal 9, leaves a good store.** | Stays. The codes of the known calls go into the store before the run, and the others at its end, each time in one transaction. A stop loses only the codes of the second group. |
| **Several agents work at the same time.** | Stays. A request looks into the store first. Two requests can make the same code at the same time. This is lost work and never a wrong result, because both codes have the same key. |
| **The store keeps machine code by the hash of its text.** | Stays. The place of a code in the code file then depends on the order of the calls. Its bytes do not. |
| **An error inside LLVM shows at the `set`,** also in a function that no test calls. | **Changes.** The `set` shows it only for a function that a test calls. `build`, `run` and `start` show the others. A random comparison with all code finds them for the development of Giulia. |
| **An error of the program shows at the `set`.** | Stays. The check looks at each function, and it runs before all machine code. |

**How a call finds that the code is missing.** Each call goes through a table with one address for each function. The place of a missing function gets the address of a small entry that knows the number of the function. The entry stops the test and asks the process of the request, which still has the program in memory. This process
makes the code, and the entry writes the address into the table and goes on with the call. The code of the callers does not change.

**Data can not ask.** A list of methods or the description of a type is read and not called. So a function always comes together with all data that it names, also through other data. A missing piece would give a wrong value or a signal and no clear error. This is the largest risk of the plan, and the proof of step 2 looks at it.

## 5. The steps

Four steps. Each one lands alone, after its own word of the owner, and step 1 does not land.

- [ ] **Step 1: the probe.** It counts, without a change of the compiler, how many of the new codes run after an edit: 100 random edits of one function and 20 edits of a struct, in the program for one key press and in the compiler as a program. It also writes down for each test which functions it calls first, and calculates its waits.
  *Done when* the plan has these numbers. If form 3 saves less than 20 % of the processor time of the first `set` in the second program too, the plan goes back to the owner.
- [ ] **Step 2: a run of tests asks for a missing function.** The small entry, the question to the process of the request, and the data that comes with a function. Only a setting of the tests of Giulia uses it. *Done when* a random comparison finds no difference between a run with all code and a run that starts with no code: the results, the
  functions that ran, and the kept results. It also stops a run with signal 9 at random moments, and puts a fault into LLVM for one function.
- [ ] **Step 3: `set` and `test` use it.** The known calls first, then the run. *Done when* the first `set` of the program for one key press needs at most 32 s of the processor and at most 25 s, both on 8 processors, and an edit of one function is at most 2 % slower in the exact measures.
- [ ] **Step 4: the other commands make the rest.** `build`, `run` and `start` make the codes that are missing, and their answer says how many. A random comparison with all code runs each night. The documents and the decisions get the new rule. *Done when* the measure of the first `build` after a `set` is in the plan, and `executables` finds no
  difference.

## 6. The questions for the owner

1. **Can a test wait for the compiler at the first call of a function, while a program, an instance and an executable never wait?** Decision 42 speaks of a program. The assistant recommends yes: a test does not see the wait, and this rule is what saves the 42 s.
2. **When are the codes made that no test called?** Either at the first `build`, `run` or `start` that needs them, or in the background after each `set`. The assistant recommends the first one. The background spends the processor time also for programs that nobody starts.
3. **Can the `set` say nothing about a function that LLVM can not compile, when no test calls it?** The assistant recommends yes. It is a fault of Giulia and not of the program, and `build`, `run` and `start` still name the function.
4. **When does step 1 start?** The assistant recommends to start it after the JSON editor runs. No step on the way to the editor needs this plan, and the probe needs the machine for measures.
