# Requirements

> **Kind:** what · **For:** user, developer · **Status:** current · **Stands on:** [product-vision.md](product-vision.md), the goals that the owner gave on 2026-12-16

This document says what Giulia must do, as a person or an agent sees it from outside. Each requirement has
a permanent name, who gave it, and what is true today.

Giulia exists for one reason: many agents develop large programs on one machine, and the time and the
memory of their cycle of edit, compile and test limit the work. The long-term goal is that Giulia runs the
projectured editor and a simulation IDE that is built on it.

## How to read a requirement

- Most requirements give a direction: less time, less memory, more reuse. The plans hold the limits.
- One requirement is a rule: [GR-CORRECT-REUSE](#gr-correct-reuse). No other requirement is traded against it.
- The state is `built`, `in part` or `planned`. A plan names the requirements that it serves.
- Each requirement comes from the goals of the owner of 2026-12-16, unless its text names another source.

| Requirement | What it says | State |
| --- | --- | --- |
| [GR-EDIT-COSTS-ITS-REACH](#gr-edit-costs-its-reach) | An edit costs only what it reaches | in part |
| [GR-CORRECT-REUSE](#gr-correct-reuse) | A kept result equals a new one | in part |
| [GR-LIVE-UPDATE](#gr-live-update) | A running program takes an edit | in part |
| [GR-FAULT-REPORT](#gr-fault-report) | An agent learns where a fault is | built |
| [GR-AGENT-TOOLS](#gr-agent-tools) | An agent needs few commands, and has the same functions in code | in part |
| [GR-OWN-CYCLE](#gr-own-cycle) | The system is developed in itself | in part |
| [GR-BOUNDED-TESTS](#gr-bounded-tests) | Each test file has a limit, and an agent does not wait for more | in part |
| [GR-MANY-AGENTS](#gr-many-agents) | Agents do not disturb each other | built |
| [GR-SHARED-MEMORY](#gr-shared-memory) | Processes share what is equal | in part |
| [GR-MEMORY-BACK](#gr-memory-back) | A program that runs for days keeps its memory near its live data | in part |
| [GR-ALL-PROCESSORS](#gr-all-processors) | Work uses each processor that is free | in part |
| [GR-LOCAL-CRASH](#gr-local-crash) | A crash ends one task | in part |
| [GR-AGENTS-WRITE](#gr-agents-write) | Agents write the code, and people read it | in part |
| [GR-FIXED-MEANING](#gr-fixed-meaning) | A name keeps its meaning until somebody changes it | in part |
| [GR-ONLY-DEFINITIONS](#gr-only-definitions) | A program is a set of definitions | built |
| [GR-VERSIONS](#gr-versions) | A definition never changes | built |
| [GR-JULIA-SYNTAX](#gr-julia-syntax) | The syntax is a subset of Julia | built |
| [GR-JULIA-PROGRAMS](#gr-julia-programs) | A Julia program runs in Giulia, and a program of Giulia can have more | in part |
| [GR-CONDITIONS](#gr-conditions) | A method can say what it needs and what it gives | in part |
| [GR-FAST-CODE](#gr-fast-code) | Machine code from LLVM, as fast as Julia | in part |
| [GR-KEPT-GAIN](#gr-kept-gain) | A measured number does not get worse without a decision | in part |
| [GR-C-LIBRARIES](#gr-c-libraries) | A program uses C and C++ libraries | in part |
| [GR-EXECUTABLE](#gr-executable) | A program runs without Giulia | in part |

## The cycle

### GR-EDIT-COSTS-ITS-REACH

After an edit, the system compiles, tests and updates only what depends on the change. The size of the
program does not decide the time. Today the server compiles only changed functions and runs only the tests that an
edit reaches. It checks again only what the edit can reach. An edit with its tests takes 4 ms in the example, and 8 to 30 ms in a
program of 10,000 functions. A new name of a function with 1,000 callers takes 1.2 ms, compiles nothing and runs no test.

### GR-CORRECT-REUSE

A result that the system keeps is equal to the result that it would compute now. This holds for types,
machine code and test results. A plan that keeps a new kind of result proves this with random edits, against
a system with an empty store and against stock Julia. This is proved for the language of today:
10,000 random edits gave no difference. Tests with tasks, files and clocks are planned: each test is then
deterministic ([decision 61](../design/architecture-decisions.md#61-each-test-is-deterministic)). The one
exception is a test that uses something outside of the program, such as the clock of the system. Its kept result
can be old, and each answer says how many such results it has ([decision 180](../design/architecture-decisions.md#180-a-test-has-a-clock-of-its-own)).

### GR-LIVE-UPDATE

A program that runs takes a new version of a function, and keeps its data. When the new version does not fit
the data, the program continues with its old code and reports this. This is built for the language of today. Data
that can change is planned: the agent asks for the update, the system copies each field that stayed, and the agent writes an expression for
the rest. Without an expression that the update needs, it is refused, and nothing changes
([the plan](../../plan/pending/a-live-program-takes-a-changed-struct.md), [decision 51](../design/architecture-decisions.md#51-an-update-looks-at-the-real-values)). An instance takes the
newest program of its branch with `update`. This is refused when the type of a variable is or holds a struct that changed
([instance.md](../package/runtime/instance.md#an-update)).

### GR-FAULT-REPORT

No person uses a debugger. When a test fails, the system gives the agent what it needs to find the cause:
which call gave another value than before, with its arguments. The agent does not need to change the code to
see a value. This is built for the compiler in its own language: 2,000 random faults in the compiler each gave a report that names the changed
function, or one that calls it.

### GR-AGENT-TOOLS

An agent asks the program, changes it, and controls the instances that run it, with few commands. It can use the same functions in its own code. Text is always a fallback, also
for the whole program: print, edit, parse. A request takes effect completely, or not at all. The owner decided this on 2026-12-17. The queries, the edits by text, and the
results of the tests in the answer of an edit are built as commands. The command `giulia` explains each command with `giulia help`, without a server
([decision 265](../design/architecture-decisions.md#265-the-help-of-the-command-line-is-a-text-in-the-program-giulia)): the owner, 2026-12-26. The instances and the functions in code are built in the server in the language, by steps 4, 5 and 6 of
[the plan of the tools](../../plan/done/the-tools-of-an-agent-are-functions.md). [The tools of an agent](../design/agent-tools.md) says how the parts fit together.

### GR-OWN-CYCLE

The compiler and the server are programs of Giulia, so that each gain of the cycle also speeds up the work on
the system itself. Today the compiler and the server that agents use are programs of Giulia, and a clone starts this server from a seed, without Julia.
An agent that changes the compiler with `giulia set` is step 7 of
[the plan of the compiler](../../plan/pending/the-compiler-compiles-itself.md).

### GR-BOUNDED-TESTS

The tests of the system stay short while the system grows. An agent runs the test files that its change reaches, and each file has a limit of 429 G instructions, which is about 40 s. The random
comparison of its part needs at most 30 s with 8 free cores. The rest of the test work runs on GitHub: all test files for each land, with at most 10 minutes of tests in one job, and the heavy random work
each night. So a land does not wait for free cores of the machine of the agents. The sum of all test files has no limit, because nobody waits for it. This requirement comes from the owner, 2026-12-20: "guards to protect against the test
framework becoming so big and slow that the development cycle becomes slow". On 2026-12-24, the owner decided that a file and a job have a limit in place of the sum. The plans are
[the plan of the short tests](../../plan/done/the-tests-stay-short-and-github-does-the-heavy-work.md),
[the plan of the lands on GitHub](../../plan/pending/the-tests-of-a-land-run-on-github.md) and
[the plan of the limits](../../plan/pending/the-tests-have-a-limit-for-one-file-and-for-one-job.md).

## Many agents on one machine

### GR-MANY-AGENTS

Each agent works on its own version of a program. An edit of one agent changes nothing for another one. A
merge brings two versions together, and reports each place that both changed. A long work for one agent does not
hold another one.

### GR-SHARED-MEMORY

Memory is the limited resource, and the disk is cheap. Processes of different agents, versions and tasks
share equal code and equal data. One more process needs only the memory that it writes. This is built for machine code:
16 processes have it in memory one time, and each one has 0.2 MB alone with 10,000 functions. Data comes with the memory
of the language. For the program of a branch, a holder and the copies for its edits share it ([decision 94](../design/architecture-decisions.md#94-a-holder-keeps-the-newest-program-of-a-branch)).
A search keeps each page that a copy still shares at its place, so a search beside a copy gives the process 944 kB of its own, and not 4,860 kB
([decision 97](../design/architecture-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)).

### GR-MEMORY-BACK

A program that runs for days, such as the editor, gets back the memory of the data that it can not reach any more. Its memory stays near its live
data, and a short test pays almost nothing for this. The source is the goal of [the plan of the memory](../../plan/pending/the-program-gets-its-memory-back.md),
which the owner approved on 2026-12-17. On 2026-12-18 the owner put its search first, because other agents need it. Today a run of a test, of a
program that runs and of the server in the language frees each page without a live value: a function that makes 100 GB of short-lived values ends
in a run of 1 GB. A search also moves the values of each nearly empty page, so a function that keeps each 100th value of 20 MB ends in a run of 1 MB.
A search gives free pages back to the system during the run, and a program starts one with `GC.gc()`: a run of 256 MB that drops 160 MB gives 95 MB back.

### GR-ALL-PROCESSORS

Work that can be divided runs on all processors that are free. The result does not depend on how many there
are, or on their load. This is built for tests, for the machine code and for the checks of different agents. The check
of one program uses one processor.

### GR-LOCAL-CRASH

A test or a program that crashes, or that never ends, changes nothing for the others. The agent learns what
happened. This is built for tests and for programs that run. In the server in the language it is built for each request too, because each
request has a process of its own ([decision 77](../design/architecture-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store)).
In the server in Julia, a crash of the compiler ends the server.

## The language

### GR-AGENTS-WRITE

Agents read and write the code. People only read it. So an answer of the system is data, an error names its
definition, and the language needs no comfort for a person who types.

### GR-FIXED-MEANING

A name in a definition means one thing, and only a request changes this. Another agent that renames, deletes or writes a thing can not give the name
another meaning, also not through a merge. The owner decided on 2026-12-16 that each name is stored once, in the thing that has it, and that
names are read only when a text comes in. This is built for the commands, for a text from an older program, for a merge in the database, and for a program in git, whose files keep the
numbers of the things ([decision 70](../design/architecture-decisions.md#70-git-has-the-program-as-text-with-the-numbers)).

### GR-ONLY-DEFINITIONS

The top level of a program holds only definitions, and no code that runs. The definitions are in a database.
Text is a view of them, and git can hold this text.

### GR-VERSIONS

A definition never changes. An edit adds a new version. The system deletes a version that nobody uses, when an agent
sends the command `collect`.

### GR-JULIA-SYNTAX

Each program of Giulia has the syntax of Julia. A program of Julia that Giulia accepts also gives the result of stock Julia, with the exceptions of
[decision 1](../design/architecture-decisions.md#1-a-subset-of-julia-with-the-same-result). When the editor runs in Giulia, the owner decides whether this stays.

### GR-JULIA-PROGRAMS

A program that is written for stock Julia must run in Giulia with few changes. The owner gave this on 2026-12-18: "Eventually we will need to be able
to run Julia programs." The compatibility goes one way: "We don't want giulia programs to run on stock Julia, so it's ok to have extra stuff".

- For a feature that Julia has, Giulia takes the form of Julia, such as `GC.gc()`. It adds a new name only for a feature that Julia does not have,
  such as `fix_address!`.
- A program of Giulia can use these names, and it does not need to run in stock Julia. The tests give stock Julia the same names, so that the
  comparison stays.
- **The measure** is the share of the checks in the tests of Julia for the language that pass in Giulia with the text of Julia. A report of [each night](../guide/testing-guide.md#the-tests-of-julia-in-each-night)
  has it, with the checks that do not pass any more.
- Today Giulia accepts a part of Julia and rejects the rest with an error. A Julia program that Giulia accepts must give the result of stock Julia.
  The part has abstract types, `Any`, unions and `nothing`. A call with values of exact types gets its method as in Julia
  ([decision 101](../design/architecture-decisions.md#101-a-call-with-exact-types-gets-its-method-from-the-compiler)). A call with a value of an open type
  selects its method when the program runs, and stops with a fault where Julia gives a `MethodError`
  ([decision 106](../design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)).
  The use of a field of such a value finds the field by its name when the program runs, and gives the `FieldError` of Julia for a value without it
  ([decision 53](../design/architecture-decisions.md#53-an-open-use-of-a-field-keeps-its-name)).
  For example, a search does not move a value whose address C saw, because Julia never moves a value
  ([decision 96](../design/architecture-decisions.md#96-a-value-whose-address-c-saw-does-not-move)).

### GR-CONDITIONS

A method can say what it needs from its caller and what it gives back. The owner gave this on 2026-12-19: "I'd like to extend giulia functions with
requires/provides, dependent types, proofs, etc." Each of these is optional, and the compiler can use it for different purposes. The owner decided that
a condition is data of the store, a field of a thing, and that a method has it.

- Today a method has the parts `requires` and `provides`, and the checker gives the errors of a condition
  ([decision 103](../design/architecture-decisions.md#103-the-conditions-of-a-method-are-two-parts-of-its-thing)). Each run checks each condition, and a
  broken condition ends the run with a reason that has the names of now
  ([decision 104](../design/architecture-decisions.md#104-a-broken-condition-is-data-until-something-shows-it)). A condition only reads: the
  compiler refuses one that can change a value that existed before it or the memory of the run, or that can have an effect outside of the program
  ([decision 105](../design/architecture-decisions.md#105-a-condition-only-reads-and-the-summary-of-a-method-says-what-the-method-can-change)).
  These are the restrictions of the set `condition`, which a method can keep too
  ([decision 186](../design/architecture-decisions.md#186-a-condition-and-a-test-keep-a-set-of-the-language)).
  A run has a safety level from 0 to 2, and each condition has a level of its own: `test`, `explain`, `run`, `start` and `build` take
  `--safety <level>`, and an executable has the texts of its conditions
  ([decision 113](../design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)).
- A method declares that it has no effect outside of the program, and a test declares it without a statement. The compiler refuses a
  declaration against an effect that it finds, so a test with an effect does not run unless it declares `outside_effect`. At the safety level 2,
  the run ends when such a method or test reaches a C function without the pure declaration
  ([decision 122](../design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)).
- A method in a cycle of calls declares that it ends, with a measure that gets smaller at each call inside of a call, or with the most calls of it that
  can wait inside each other. A condition calls only methods that end, so it can not run without end. At the safety level 2, the run ends when a measure
  does not get smaller, and at a call that is one too many
  ([decision 138](../design/architecture-decisions.md#138-a-method-declares-that-it-ends-with-a-measure-and-a-condition-calls-only-methods-that-end)).
- A method declares that it gives the same result each time. The compiler refuses this against a step that can give another one, and at the safety
  level 2 the run ends at such a step
  ([decision 140](../design/architecture-decisions.md#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one)).
- A method keeps a set of restrictions, such as no effect outside of the program and exact types. The compiler shows each word of the set for the method
  and for all that it calls, or the method has an error. A promise does not count, and a caller relies on the set of its callee
  ([decision 154](../design/architecture-decisions.md#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)).
- The compiler checks 79 conditions of its own source
  ([decision 116](../design/architecture-decisions.md#116-the-compiler-checks-the-conditions-of-its-own-source)). The proof of stage 1 holds in
  10,000 random edits, and its measures are in
  [a method says what it requires and provides](../../plan/done/a-method-says-what-it-requires-and-provides.md). Speed, the reach of an edit, and
  proved programs are three more stages, without a plan yet.

### GR-FAST-CODE

LLVM makes the machine code, and a program is as fast as the same program in Julia. The owner named this on
2026-12-16 as a condition for the compiler in Giulia. The compiler is such a program. When it compiles its own source,
its code needs 0.6 to 0.7 times the time of Julia; see
[architecture-decisions.md](../design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers).
The programs of the measure ([decision 127](../design/architecture-decisions.md#127-the-programs-of-the-measure-run-in-giulia-and-in-stock-julia-and-a-round-costs-the-difference-of-two-runs))
compare Giulia with stock Julia for twelve kinds of work, and with C for the print of lines. The run of the times of
[the plan of the measures](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) gives each ratio.
In the quiet run of 2026-12-21, the compiler needs 0.57 times the processor time of Julia, four of the ten other programs
need at most 1.01 times, and the slowest one, `Shapes.gl`, needs 3.1 times.
`giulia profile` says which methods of a program need its time ([decision 166](../design/architecture-decisions.md#166-a-profile-is-a-walk-over-the-calls-that-wait-after-each-millisecond)). The owner chose this
command on 2026-12-23. The memory, an executable and the server are open, by steps 3 and 4 of
[a profile names the functions that cost time and memory](../../plan/pending/a-profile-names-the-functions-that-cost-time-and-memory.md).

### GR-KEPT-GAIN

A measured number does not get worse without a decision. The owner approved this requirement with the plan of the measures on 2026-12-20. A
number that a change makes worse needs a reason in its row of the table, and a loss of more than 2 % in one land needs the word of the owner
([decision 126](../design/architecture-decisions.md#126-a-measure-is-a-row-of-one-table-in-git-and-an-exact-row-keeps-its-record)).
The exact run before each land keeps the exact numbers. The run of the times of each day, which keeps the times, is open.

### GR-C-LIBRARIES

A program can call external C and C++ libraries, as Julia can. The owner named this as important on
2026-12-16. A program can call C functions with numbers, addresses, arrays, texts and a `Ref`, and with the types `Ptr{T}` and the names of the types of C, such as
`Cint`. It reads and writes the memory of C with `unsafe_load`, `unsafe_store!` and `unsafe_string`. C code that calls a function of Giulia, and structs that C takes by value, are open too.

### GR-EXECUTABLE

An agent can make one file from a program, and a person starts it on a Linux system that has no Giulia. The owner asked for this on 2026-12-17. The system must
have the C libraries that the program uses, or they lie in the folder `lib` beside the folder of the file. The owner approved this folder on 2026-12-26. `giulia build` of the server in the language makes such a file, by steps 2 to 4 of
[a program becomes an executable](../../plan/pending/a-program-becomes-an-executable.md), with each end of a run, the proof and the measures for
the language of today. The parts of the language that other plans add are open, in step 5.
