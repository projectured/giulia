# The options decide the code, and the facts make it faster

> **Status (2026-12-28):** written after a discussion with the owner, and approved by the owner on the same day. Section 2 says which decisions are the owner's. All others are proposals of the
> assistant, which the owner approved with the plan. Each step starts only with the word of the owner. Step 4 is started, on the local branch `compiler-says-what-it-needs`.
>
> **The proofs (2026-12-28):** the owner asked for [section 4.4](#44-factschecks-the-compiler-proves-a-condition), for steps 10 and 11, and for their measures and risks. The owner approved this part on the same day. The approval starts no step.

## 1. The goal

The owner, 2026-12-28: "Let's create a plan to use requires and provides and also facts more in the compiler and in the server for correctness, safety and performance. Compiling the compiler
doesn't have to be fast, it's rarely done, but the resulting compiler should be fast, small footprint and correct. The compilation of the server doesn't have to be super fast, again it's rarely done, the
running server should be fast and correct and safe. Compilig an executable can be slower than compiling for the agents when they work. The resulting binary executable should be fast and small and footprint small,etc."

**The problem.** The compiler has one kind of code, and it is made for the edits of an agent:

- LLVM sees one function at a time. Each call of a larger function goes through a table, and LLVM knows nothing about what is behind it.
- The compiler computes facts about each method, such as "it only reads" and "it throws nothing". Only the errors and `explain` use them. The code of a method uses no fact.
- The source of the compiler and of the server says little about itself. The counts of 2026-12-28, on `main` 3ee12db40:

| | `compiler/` | `server/` |
|---|---|---|
| methods | 3,823 | 1,398 |
| with a `requires` | 112 | 3 |
| with a `provides` | 36 | 0 |
| with a `declares` or a `keeps` | 0 | 0 |
| methods that read a list at a slot, a place or an index that the caller gives | 114 | 33 |
| of these, with a `requires` | 3 | 0 |
| structs with a `maintains`, of all structs | 0 of 102 | 0 of 151 |
| structs with two lists or more | 57 | 69 |

This plan answers two questions:

1. **Which options does the compiler have, so that an agent gets quick code and a finished program gets fast and small code?**
2. **What do we write into the source of the compiler and of the server, so that a fault shows early and the code can be faster?**

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | Several options control the code, and not one word such as `--optimize`. | the owner, 2026-12-28: "We can have multiple dimensions to configure the compiler if that's helps, one optimize isn't very good." |
| 2 | Equal options give equal code, for a test and for an executable. This replaces [decision 67](../../documentation/design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests). | the owner, 2026-12-28: "We can have the same llvm text for executable and test etc. with the same compiler options" |
| 3 | The store keeps the code and the answers of each set of options apart, so each variant has its cache. | the owner, 2026-12-28: "The store can store the different compilation parameters and their resulting code separately, so the caching still works for the variants." |
| 4 | The first eight options are `safety`, `processor`, `copies`, `calls`, `facts`, `record`, `passes` and `unit` (section 3). | proposed by the assistant, and approved by the owner on 2026-12-28 |
| 5 | The option `facts` names the uses of the facts, and not single facts. | the same |
| 6 | "Prove or promise" is no option. The source says `keeps` for a proof and `declares` for a promise. Faster code uses only what the compiler has shown. | the same |
| 7 | One module of LLVM for the whole program is an option, and it comes last. | the same |
| 8 | An option turns off the checks of the language, such as the check of an index. | the owner, 2026-12-28: "Shouldn't there be an option to eliminate all runtime checks including requires, bound checks, etc?" The form `checks=all` or `none`, apart from `safety`, is a proposal of the assistant, and the owner answered "I would add these options". |
| 9 | An option turns off the check for Ctrl-C. | the owner, 2026-12-28: "and also the loop check for ctrl-c, some programs don't need that" |
| 10 | The compiler proves a condition or the check of an index when it can, and the code then leaves the check out. Without a proof, the check stays, and this is no error. The edits of an agent do not pay for it. | the owner, 2026-12-28: "so that a program can leave out a check that is always true". The use `facts=checks` in place of a new option is the preference of the owner. |

The other decisions are proposals of the assistant.

| | Proposal | Rejected |
|---|---|---|
| P1 | An option is a word of the command, as `--safety` is today: `giulia build main 'run(Vector{String})' editor --calls direct --facts calls`. Without a word, it has the value of today. | A file with options in the program. An edit of it would then be an edit of the program. |
| P2 | A set of options that breaks a rule of section 3.3 is refused with a reason. | A command that changes an option without a word. |
| P3 | Before a build writes a file, the tests of the program run with the same options. This holds today for `--safety` below 2. | Tests only with the options of today. They do not see a fault of another form of code. |
| P4 | The random comparisons take random values of the options in each round. | A comparison for each set of options: ten options have too many sets. |
| P5 | The code with the options of today keeps its bytes in each step but step 4 and 5, which change the source. A test compares them. | A review by eye. |
| P6 | An internal setting can turn off one fact, as `copy limit` does for copies today. It finds the fact that causes a fault. | An option for each fact. One fact alone often gives nothing, and seven facts have 128 sets. |

## 3. The options

### 3.1 The list

| Option | Values | Today | What it changes |
|---|---|---|---|
| `safety` | 0, 1, 2 | exists, 2 | which conditions and declarations a run checks |
| `checks` | `all`, `none` | `all` | whether the code has the checks of the language (section 3.5) |
| `interrupts` | `on`, `off` | `on` | whether the code looks for Ctrl-C (section 3.5) |
| `processor` | `native`, `x86-64` | exists, `native` | the instructions that LLVM can use |
| `copies` | a count of nodes | the internal setting `copy limit`, 20 | how large a function can be so that its callers hold a copy of it |
| `calls` | `table`, `direct` | `table` | whether a call reads the address of the function from the table |
| `facts` | `none`, or a list of `calls`, `stack` and `checks` | `none` | what the code does with the facts (section 4) |
| `record` | `on`, `off` | `on`; `off` only for the slots `select f(T)` | the marks that say which functions a test ran |
| `passes` | `speed`, `size` | `speed`, the passes `default<O2>` of LLVM | what LLVM optimizes for |
| `unit` | `function`, `program` | `function` | how much LLVM sees at one time |

`--small` stays as it is: it changes the file and not the code.

**What is measured already:**

- **`calls=direct`:** 5 to 6 % fewer cycles in the compiler as a program with 392 functions, and 5 % less code. `record=off` saves about 1 % more. One module for the whole program saves 2 to 3 % more, and
  the code is again 5 % smaller ([the probe of 2026-12-17](a-program-becomes-an-executable.md#13-what-step-1-gave)).
- **`copies=40`:** the reader was 7 % faster, and its code 1.5 times as large ([decision 18](../../documentation/design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)).
- **`interrupts=off`:** a small call costs 0.07 ns less, a pass of a loop over an array that calls a small function 0.19 ns less, and some `while` loops need half the time. Other loops cost the same
  ([the checks](../../documentation/package/compiler/machine-code.md#the-checks)).
- **`checks` and `facts`:** nobody has measured what they give for a whole program.

### 3.2 Who uses which options

| | `safety` | `calls` | `facts` | `record` | `unit` |
|---|---|---|---|---|---|
| the tests and the edits of an agent, a running instance | 2 | `table` | `none` | `on` | `function` |
| the server with its compiler | 2 | `direct` | `calls`, then `stack` and `checks` | `off` | `function`, `program` after step 9 |
| an executable that somebody gives to others | as the author wants, 2 without a word | `direct` | `calls,stack,checks` | `off` | `function` |

The rows are a proposal for the use, and no new default of a command. Each row has `checks=all` and `interrupts=on`. Only the author of an executable can choose another value of these two.

### 3.3 The rules between the options

- **A running instance** has `calls=table`, `facts=none`, `unit=function`, `checks=all` and `interrupts=on`. It takes edits, and a person must be able to stop a request. An edit writes one entry of the table, and a direct call does not read it. The same holds for
  `giulia run`.
- **`facts=calls` needs `record=off`.** LLVM can then leave out a call whose result nobody uses. The mark of the called function would be missing, and an edit of it would not run the test again.
- **The server** always has `checks=all`, because a wrong index could write wrong bytes into the store. It keeps `interrupts=on`. With `facts=checks`, it leaves out only a check that the compiler has proven.
- **`facts=checks` does not need `record=off`.** It leaves out comparisons of whole numbers and lengths, and no call of a method of the program.
- **`interrupts=off` is refused for a program that needs the places of the check for something else.** `run_code` calls its hook there, and stops long code there. When threads come, a search for free memory stops them there.
- **A program with `run_code`** ([a program runs new code in its own process](a-program-runs-new-code-in-its-own-process.md)) can have `calls=direct` and `facts`, because new code never replaces a finished
  function. Three rules hold for it:
  1. Each function keeps its entry in the table, because new code calls through it.
  2. A call that selects its method in the run uses no fact and no list of all types, because new code can bring a new type.
  3. New code itself has `calls=table`.

  When a later plan lets new code replace a finished function, these rules must change first.

### 3.4 The store

**The machine code** is apart already. The key of a block is the number of its text for LLVM with the number of its machine. An option that changes the text gives another key without any work. `passes` changes no text, so its
value joins the description of the machine, beside the processor and the version of LLVM.

**The answers of the compiler** are not apart. The store keeps them only for the settings of the server process. A request with another `--safety` makes them again in its copy of the holder, and writes none
([decision 113](../../documentation/design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)). The owner chose this on 2026-12-20, when an option concerned only the methods with a condition. It costs about 112 µs for each
such method in each request. `copies`, `calls`, `facts` and `record` concern nearly every method.

**The proposal:** a check names the set of options, beside its program and its compiler. A check of another set has the check of today of the same program as its parent. So it writes only the answers that differ:

```
program 812, options of today        ── check 4001: each answer
program 812, --safety 1              ── check 4002, parent 4001: the code of the methods with a condition
program 812, --calls direct …        ── check 4003, parent 4001: the code of each method; the types, the errors and the facts are those of 4001
```

- **The size.** In the store of the whole editor, 1,028 of 1,583 MB are the texts for LLVM and the answers with such a text. A second set that changes each text could add as much. So a check of another set keeps the hash of a text and not
  the text. A build that needs the text makes it again.
- **`collect`** keeps the checks of another set only for the program of the last build of each file.
- **Not checked:** that a check can have a parent of the same program. Step 1 looks at this in the code, before step 3 has its design.

### 3.5 The checks that an option removes

| Kind | Examples | When the check is missing and its rule is broken | Option |
|---|---|---|---|
| written by the author | `requires`, `provides`, `maintains`, the check of a `declares` | The program goes on with a wrong value. | `safety` |
| of the language | an index outside of an array, a division by zero, a number that does not fit, `value::Type`, an element without a value | The program can read or write the memory of another value, or the system ends it. | `checks` |
| for a stop | the counter at the start of a function and after each 1,024 passes of a loop | Ctrl-C ends the process at once, as in a program without a handler. No `finally` runs, and no `catch` sees an `InterruptException`. | `interrupts` |
| of the run process | a full stack, a write from an arena | The memory breaks. | none: these always stay |

`--safety 0 --checks none --interrupts off` removes each check that can go. `--safety 1 --checks none` is useful too: the `requires` at the entrance of a part guards the code inside of it.

- **`checks` is no level of `safety`,** because the danger is another one. A program without its `requires` gives a wrong value at worst. A program without the check of an index can break its memory.
- **`checks=none` changes what some programs do.** A `catch` never sees a `BoundsError` or a `DivideError`. So the build runs the tests with `checks=all` first, and its answer names each test in which a check of the language failed. Then it
  runs the other tests with `checks=none`.
- **What the option does not touch:** a call that finds no method, and an error of a function of the library such as `parse`. These are results of the program and no checks beside its work.
- **The counter does not change the task.** Tasks change only at a wait, so a program with tasks can have `interrupts=off`.
- **Better ways first.** For loops over arrays, notes about the memory give most of the speed, and each check stays: a sum of `Int` needs 1.64 times the time of Julia with them, and 9.95 times today
  ([the probe of the loops](a-loop-over-an-array-is-as-fast-as-in-julia.md#121-the-ten-loops-with-1000-elements)).

## 4. What the code does with a fact

### 4.1 `facts=calls`: a call says what the called function does not do

```julia
for item in items
    total = total + get_width(style)
end
```

```llvm
%w = call i64 %f(ptr %table, ptr %style)                            ; today: the call stays in the loop
%w = call i64 %f(ptr %table, ptr %style) memory(read) willreturn    ; facts=calls: one call before the loop can be enough
```

| What LLVM learns | The facts that the call needs |
|---|---|
| `memory(read)` | reads only, no effect outside of the program, and makes nothing, because a new value moves the free place of the page |
| `willreturn` | ends, and throws nothing |

LLVM needs both to move or to leave out a call. Each word stands at the call, so it is a part of the text of the caller. When an edit changes the fact, the caller gets another text and another key. No other rule is necessary for the store.

**Two open points for step 1:**

- **A method with a `requires` can throw,** so its call never has `willreturn`. More conditions in the source then make `facts=calls` weaker. A way out: the caller checks the `requires` before the call, and the call itself then
  throws nothing. The step counts how many calls this concerns.
- **A full stack** can end a run at another place when LLVM moves a call. The assistant proposes to accept this: a run that does not end with a full stack gives the same result.

### 4.2 `facts=stack`: a new value stays in the stack

A value needs no memory of the heap when nothing holds it after the method ends. The compiler knows this from `keeps_nothing` of each called method and from the steps of the method itself. In the probe of the early release, the facts showed
for 25 ± 3 % of the bytes of the compiler that they end in the method that makes them ([section 9.7](a-part-of-a-program-runs-without-a-search.md#97-the-probe-again-on-the-main-of-2026-12-24)).
Some of them have no fixed size, so the stack can take less.

- **Which values:** a struct that can change, a box and a closure, each with a size that the compiler knows. An array stays in the heap, because it can grow.
- **The search for free memory** looks at each word of a stack, so it finds what a value in the stack holds. The step must show this with the settings of the tests that search often and fill free memory with a pattern.
- **A wrong fact breaks memory here.** So this use has a step of its own, after `facts=calls`.

### 4.3 The cost of the facts

One compile of the compiler needed 13.1 · 10⁹ instructions, and 48.1 · 10⁹ with the summary of each method. The time was 1.20 s and 2.95 s, on 2026-12-24. Only a set of options with `facts` asks for them, so the edits of an agent do not pay.

**The early release of memory stays dropped.** The owner dropped it on 2026-12-24, mostly for this cost. The open arenas have the same goal and need no proof for each value.

### 4.4 `facts=checks`: the compiler proves a condition

The owner asked for this section on 2026-12-28. **(P)** marks a proposal of the assistant, which the owner approved with the section on the same day.

**The problem.** A run makes a check each time, also when it can only be true.

| Check | What it costs today |
|---|---|
| the conditions of the compiler: `requires` at level 1, `provides` and `maintains` at level 2 | 0.3 % of the instructions with 79 conditions, on 2026-12-20. On the branch of step 4, on 2026-12-28, 1.6 % in the first round of a run and 0.6 % for two rounds; the searches for free memory alone move these numbers by about 1.3 %. The file of the compiler has 4,024,673 bytes at level 2 and 3,602,913 at level 0. |
| an index, at each level | a comparison and a jump for each use. The jump is a second way out of a loop, so LLVM often makes no vector instructions there. A sum of `Int` needs 9.95 times the time of Julia. With the notes about the memory it needs 1.64 times ([the probe of the loops](a-loop-over-an-array-is-as-fast-as-in-julia.md#121-the-ten-loops-with-1000-elements)). |

**Missing numbers:** what the index checks cost in a whole program, how many checks a run makes, what one `maintains` costs, and how many checks LLVM already takes out. Step 1 measures only all checks of the language together.

**What the compiler can prove:** a comparison of whole numbers and lengths. The known facts at a place come from the loop, from an `if` or a `while`, from the `requires` of the method, and from the `provides` of a method that it called. A `maintains` gives one too (P).
**The rule (P)** joins such comparisons to a chain: `index <= length(slots)` and `length(slots) == length(messages)` give `index <= length(messages)`. It adds constants, and it does not multiply. The examples use methods and structs of the compiler:

```julia
number = get_number!(table, text)            # provides(result -> result >= 1 && result <= length(table.texts))
return get_text(table, number)               # requires(number >= 1 && number <= length(table.texts)): the `provides` proves it
```

```julia
function find_number_place(numbers::Vector{Int}, number::Int)
    provides(result -> result >= 0 && result <= length(numbers))
    for index in 1:length(numbers)
        if numbers[index] == number
            return index                     # proven by the loop
        end
    end
    return 0                                 # proven: no length is below 0
end
```

```julia
push!(errors.slots, slot)                    # maintains(LanguageErrors, errors -> length(errors.messages) == length(errors.slots))
push!(errors.messages, message)              # proven: each list has one element more
```

```julia
for index in 1:length(errors.slots)
    slot = errors.slots[index]               # this index is proven by the loop
    message = errors.messages[index]         # and this one by the loop and the `maintains`
end
```

The check of a `requires` stands at the start of the called method. So a method with a `requires` gets a second entry behind its check, and only a call with a proof uses it (P).

**What a proof needs from the facts.** Between the known fact and its use, nothing makes the list shorter, and nothing puts another list into the field:

- **The method itself:** no `pop!`, no `popfirst!` and no assignment to the field, also not through another name of the same list.
- **A called method:** its summary says that it changes no such list. The summary does not say whether a list gets longer or shorter, so a `push!` in a called method ends the proof too. The probe counts how often this happens (P).
- **Another task:** tasks change only at a wait. After a call that can wait, the length of a list that another task can reach is unknown. With real threads, the length of such a list is never known.
- **A list that two values share (P):** the check of a `maintains` does not follow it. So a `maintains` proves nothing for a struct whose list can also be in another value.

**The traps:**

- **A sum can overflow.** `first + last` can be too large for an `Int`, and then it is negative. The rule uses a sum only when a known fact gives its limit. For example, `index < length(list)` shows that `index + 1` is no overflow.
- **A cycle of calls.** A method can use its own `provides` for the result of a call that came back, and not for the `return` that it proves. When the options do not check the `provides`, the methods of a cycle would only rest on each other. Then it counts as unknown (P).
- **An edit of a called method.** The answer about a caller names the `requires`, the `provides` and the summary that it read. So an edit of one of them makes the code of the caller again, and the check comes back.
- **A condition that nobody checks (P).** With `--safety 1`, no run checks a `provides`. A proof uses a condition only when the same options check it, or when it is proven itself. Without this rule, a wrong `provides` could take out the check of an index, and the program would
  read the memory of another value.

**Without a proof, the check stays.** This is no error. The answer of a build says how many checks are proven and how many stay (P).

**A condition that is always false at a call is no error at the edit (P),** for example `get_text(table, 0)`. A build with `facts=checks` gives a warning with the line. An edit computes no proof, a test can break a condition on purpose, and the call can stand in a branch that never runs.
*Rejected:* an error at the edit. The edit would pay for the proofs, and Giulia would refuse a program that Julia runs.

**The option.** `facts=checks` is one more use of the facts, as the owner prefers, and no new option is necessary. Nothing speaks against it: a right proof changes no result. Only the word is close to the option `checks`: `--checks none` takes out each check of the language, and `--facts checks` only a proven one.

- **The edits and the tests of an agent have `facts=none`.** They ask for no proof, and each check runs at level 2.
- **These tests find a wrong proof only when they reach the wrong case,** and the finished program has no check there. So a build with `facts=checks` runs the tests with each check first, and then with its own options, as section 3.5 says for `checks=none` (P).
- **An internal setting keeps each proven check (P),** as P6 does for the other facts. When such a check fails, the run ends with a fault of the compiler. The probe and the random comparisons use this setting.
- **`facts=calls` gets stronger.** A call with a proven `requires` throws no `ConditionError`, which is the first open point of section 4.1.

**Rejected (P):**

| Alternative | Reason |
|---|---|
| an external solver, such as Z3 | The compiler is a program of its own language and needs no such library. A solver stops after a time, so a slower computer could give other code for the same source. |
| proofs that the author writes, as in Dafny or Lean | Each loop needs more lines, and Julia does not have them. |
| the length in the type of a list | It is another language than Julia. |
| only a note for LLVM, `llvm.assume`, after a call with a `provides` | LLVM sees one function, and does not know that a called method keeps the length. This way needs less work, so the probe measures it beside the rule. |

## 5. What we write into the source

| Word | Where | What it gives |
|---|---|---|
| `requires` | the 147 methods that read a list at a slot, a place or an index of the caller, then each method that a repair of a fault touches | The error names the caller. After the check, LLVM can leave out the check of the index. |
| `provides` | a result that many callers trust, such as a slot or a place in a list | A wrong result stops at its source. |
| `maintains` | the structs with lists that must fit together, of the 126 with two lists or more | No broken table goes on. |
| `keeps(reads_only)` | methods whose name starts with `is_`, `has_` or `can_`: 765 | An edit that makes such a method change something is an error. |
| `keeps(no_outside_effect)` | the functions that compute a stored answer | A stored answer can not come from a file, a clock or another process. |
| `keeps(makes_nothing, exact_types)` | the functions at the top of a profile of the compiler and of the server | An edit that makes a hot function slower in this way is an error. |

```julia
function get_text(table::TextTable, number::Int)
    requires(number >= 1 && number <= length(table.texts))
    keeps(reads_only, makes_nothing)
    return table.texts[number]
end
```

**The rules:**

- **A word must say something that a reader does not see at once,** or guard something that an edit can break. A condition that repeats the next line gives nothing.
- **The source has no `declares`.** The compiler and the server have none today, and a test keeps it so. The test has a list of exceptions with a written reason, for example a call of a C function.
- **Not each method can say `keeps`.** On 2026-12-19, 81 % of the methods of the compiler with `is_` or `has_` passed the rule for a condition. The others get no word, and the plan notes the most common reason.
- **What the conditions gave until now:** 39 of 1,186 planted faults ended at one of 79 conditions, and 32 of these 39 named the faulty function or one next to it. One condition found a real fault of the lexer
  ([the results](../done/a-method-says-what-it-requires-and-provides.md#25-the-results-of-step-6)).

## 6. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and its commits. A land and a push need the word of the owner each time. Steps 4 and 5 need no other step, so they can come first. The owner added steps 10 and 11 on 2026-12-28.

- [ ] **Step 1: the measurement, on a branch without a land.** [direct-calls.jl](../../probe/direct-calls.jl) measures the compiler and the server of today in these forms: `table`, `direct`, `direct` with `record=off`, the same with `interrupts=off`, with `facts=calls`, with `--safety 0 --checks none`, and one module.
  It also counts:
  1. the calls of a run whose called method has all facts of section 4.1, with and without its `requires`,
  2. the bytes of a run that could stay in the stack,
  3. the cost of `safety=2` against 0 for the compiler of today,
  4. what a check of a second set of options adds to the store of the whole editor.

  | Result | What it means |
  |---|---|
  | `facts=calls` saves less than 1 % of the cycles | Step 7 is not built, and the owner decides about step 8. |
  | less than 10 % of the bytes can stay in the stack | Step 8 is not built. |
  | one module saves less than 3 % against `direct` in the server, and makes the code less than 5 % smaller | Step 9 is not built. |
  | `--safety 0 --checks none` saves less than 3 % of the cycles | The owner decides whether `checks` is worth its risk, before step 6 builds it. |
  | `safety=2` costs more than 3 % | The report names the conditions that cost most, before step 4 adds more. |

  *Done when* this plan has the numbers and the design of step 3.
- [ ] **Step 2: the options as data.** One list has each option, its values, its value of today and the rules of section 3.3. The commands `test`, `explain`, `profile`, `run`, `start` and `build` read it, and the answer of a build shows each option. `copies`,
  `passes` and `interrupts` are the first three that work, because they need little. *Done when* each refused set has a test with its reason, the comparisons `language` and `executables` pick random values, and the code with the options of today has the same bytes. *Needs* nothing.
- [ ] **Step 3: the store keeps each set of options** (section 3.4). *Done when* a second `test --safety 1` needs at most 10 % more time than a second `test`, with 10,000 functions of which 1,000 have a condition (149 ms against 34 ms on
  2026-12-20). Random edits with random options must give the same answers as an empty store, also after a `collect`. *Needs* step 2, and the count 4 of step 1.
- [ ] **Step 4: the words in the source of the compiler** (section 5). *Done when* each of the 114 methods has a `requires` or a reason in the plan, the structs and the predicates have their words, the test about `declares` exists, and M6 holds. The run of planted faults of
  2026-12-20 runs again, and the plan has both numbers. *Needs* nothing.
- [ ] **Step 5: the words in the source of the server.** The same for its 33 methods, its structs and its predicates. In addition, a request that ends with an exception must leave the store as it was: the step looks at which exceptions can leave each command, with `explain --facts`.
  *Needs* nothing.
- [ ] **Step 6: `calls=direct`, `record=off` and `checks`.** The build writes the distance to the called function into the code. The store keeps the block without the distance, so an edit of one function still compiles one function. The tests with these options run from a file that
  the build puts together. The store keeps their results under the hash of all its blocks, because they have no record. *Done when* the comparisons pass with random options, a fault still names its places, and `giulia profile` works with both values. For `checks=none`, the random programs in which no check fails give the results of `checks=all`, and the
  build names the tests of section 3.5. *Needs* step 3.
- [ ] **Step 7: `facts=calls`** (section 4.1). *Done when* the comparisons pass, a planted wrong fact is found by them, and an edit that changes a fact compiles each caller that used it. *Needs* step 6.
- [ ] **Step 8: `facts=stack`** (section 4.2). *Done when* the comparison `memory` passes with a search at each new value and with the pattern in free memory, and a planted wrong fact is found. *Needs* step 7.
- [ ] **Step 9: `unit=program`.** One module of LLVM for the program, with each function that `run_code` needs. *Done when* the comparison `executables` passes with it, and a fault names its places. *Needs* step 6.
- [ ] **Step 10: the probe of the proofs, on a branch without a land** (section 4.4). The rule for whole numbers runs over the compiler and the server, and changes no code of `main`. It counts:
  1. how many conditions and index checks the rule proves, by their places in the source and by the checks of a run,
  2. how many of these LLVM already takes out, and how many it takes out with `llvm.assume` alone,
  3. how much time the proofs need, apart from the summaries,
  4. how many instructions a run saves, and how much smaller the code is: the compiler compiles its source, and the server takes an edit,
  5. the most common reasons why the rule proves nothing.

  Each proven check stays in the code of a second run, and none of them can fail there. **The limit (P):** when the proven checks save less than 2 % of the instructions in both runs, step 11 is not built. The conditions alone cost 0.6 to 1.6 %, so the index checks decide.
  *Done when* this plan has the numbers, and the owner has decided about step 11. *Needs* steps 4 and 5.
- [ ] **Step 11: `facts=checks`,** only when step 10 reaches its limit. *Done when* random programs with conditions, loops, lists that get longer and shorter, cycles of calls and tasks give equal results with and without the proofs, and the comparisons find a planted wrong proof. An edit that
  takes a `provides` away brings the check back in each caller. The code with `facts=none` has the same bytes, and the edits of an agent need the same instructions. *Needs* step 3 and step 10.
- [ ] **Step 12: the server gets its options, the proof and the measures.** The seed has the options that the measures choose. All tests and comparisons run against this server. The build guide says how to choose the options of an executable. The report has each number of section 7, and
  the plan moves to `plan/done/`. *Needs* the steps before it that are built.

## 7. The measures

The limits are proposals of the assistant. Each number is a row of [record.tsv](../../measure/record.tsv) or gets one in its step.

| | Measure | Today | Limit |
|---|---|---|---|
| M1 | the compiler as a file compiles its source, cycles, with the options of section 3.2 | step 1 measures it | 8 % fewer |
| M2 | the machine code of the compiler as a file | 3,224,145 bytes | not larger |
| M3 | the largest memory of this compile | 553,420 kB | not larger |
| M4 | each row about the edits and the tests of an agent, with the options of today | the record | 1 % |
| M5 | the code with the options of today, before and after each step but 4 and 5 | | the same bytes |
| M6 | the compiler compiles its source at `safety=2` against 0 | 0.3 % with 79 conditions, on 2026-12-20 | 3 % |
| M7 | the build of the server with its options, with 8 cores | step 1 measures it | none: the plan shows the number |
| M8 | the share of the conditions and of the index checks that the compiler proves, by places and by the checks of a run | step 10 measures it | none: the plan shows the number |
| M9 | the instructions of a run that `facts=checks` saves, for the compiler and for the server | step 10 measures it | 2 % fewer in one of the two, or step 11 is not built |
| M10 | the instructions of the proofs, for a compile of the compiler with `facts=checks` | step 10 measures it | none with `facts=checks`: the plan shows the number. With `facts=none`, M4 and M5 hold. |

If a limit does not hold, the report names the cause, and the owner decides.

## 8. The earlier decisions

| Decision | What this plan does with it |
|---|---|
| [3](../../documentation/design/architecture-decisions.md#3-a-call-goes-through-a-table): a call goes through a table | stays the default. `calls=direct` is an option. |
| [18](../../documentation/design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers): copies up to 20 nodes, and no second kind of code | 20 stays the default. `copies` is an option. |
| [29](../../documentation/design/architecture-decisions.md#29-the-text-for-llvm-is-the-key-of-the-machine-code): the text for LLVM is the key of the code | stays. `passes` joins the description of the machine. |
| [59](../../documentation/design/architecture-decisions.md#59-a-thread-stops-at-a-check): a thread stops at a check | stays the default. `interrupts=off` leaves the check out. |
| [67](../../documentation/design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests): an executable has the form of code of the tests | changes to "equal options give equal code". |
| [113](../../documentation/design/architecture-decisions.md#113-a-request-runs-at-its-safety-level): a request with another level writes no answer | changes: the store keeps the answers of each set. |
| [161](../../documentation/design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process): an executable selects open calls itself | becomes a part of `record=off`. |
| P14 of [the open arenas](a-part-of-a-program-runs-without-a-search.md), the owner, 2026-12-24: "No word of a program and no level of safety turns a check off." | stays for the writes from an arena. It does not hold for the checks of the language. |
| P7 of [the loops](a-loop-over-an-array-is-as-fast-as-in-julia.md): a wrong index gives an error, and the language has no `@inbounds` | The promise holds with `checks=all`. `@inbounds` still changes nothing: the option holds for a whole build, and no line of a program can turn a check off. |

## 9. The other plans

- **[A program runs new code in its own process](a-program-runs-new-code-in-its-own-process.md):** its section 10 says that decision 67 makes new code possible. What it needs is the entry of each function in the table, and rule 1 of section 3.3 keeps it. Its step 1 is
  not touched.
- **The exact codes for each method** (branch `exact-codes-for-each-method`) and **the open arenas** (branch `open-arenas`) change the same files of the compiler. Steps 6 to 8 and step 11 start after both are on `main`. Exact codes make more calls exact, so step 1 gives better numbers after them.
- **[An executable has only the methods that its values can reach](an-executable-has-only-the-methods-that-its-values-can-reach.md):** the size of a file. This plan changes the size of the code of a method, and not which methods are in the file.
- **[The measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md):** the rows of section 7 go into its table.

- **[A loop over an array is as fast as in Julia](a-loop-over-an-array-is-as-fast-as-in-julia.md):** its notes let LLVM join the check of an index with the end of a loop. So step 10 measures with these notes when they are on `main`. Without them, the proofs seem to save more than they do.

## 10. Risks

- **A form of code that only a finished program has.** A fault in it does not show in the daily work of the agents. P3 and P4 are the answer. When the server itself uses these options, each request of each agent also tests them.
- **A wrong fact.** Today it gives a wrong error or a wrong line of `explain`. With `facts`, it gives a wrong result or broken memory. So steps 7 and 8 each plant wrong facts, and the comparisons must find them.
- **A wrong proof.** A wrong proof of a condition lets a wrong value go on. A wrong proof of an index lets the program read or write the memory of another value, also in the server, and no message shows it. The tests of an agent keep each check, so a build runs them first with each check.
  Step 11 plants a wrong proof, and the comparisons must find it. If a wrong proof reaches a user, the internal setting of section 4.4 finds it.
- **More conditions make the server slower.** M6 is the limit, and a condition can get level 2, so that a build with `--safety 1` leaves it out.
- **`checks=none` hides a fault.** A wrong index then gives a wrong result in another place, or a crash. The default is `all`, the server never has another value, and the tests run with `all` first.
- **Too many sets of options in the store.** `collect` keeps only the sets of the last builds.

## 11. Not in this plan

- The early release of memory (section 4.3).
- A call that the compiler computes itself when its arguments are constants.
- Another default for a command of an agent.

## 12. Open points

- **The order of the exception types of `!throws`.** The comparison of the answers of `explain --facts` before and after [decision 370](../done/a-declares-holds-a-list-of-facts.md) has 6 of 1,118 answers with the same types in another order, such as `Other` and
  `NotFound`. The types are the same, so no fact is wrong. The cause is not known.
