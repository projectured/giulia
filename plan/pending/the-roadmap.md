# The roadmap

> **Status (2026-12-22):** the one roadmap of Giulia. The owner approved stages 1 to 6 with decisions 1 to 11 on 2026-12-19, and stages 7 to 10
> with decisions 12 to 26 on 2026-12-20. On 2026-12-22 the owner took stage 3 out, and on 2026-12-23 the owner gave a rule for its parts (section 5.4). Until 2026-12-22, stages 7 to 10 were stages 1 to 4
> of a roadmap of their own, with decisions 1 to 15; the owner then said "we should only have one roadmap, no?". It starts no work: each stage is a
> plan of its own, which exists or which this roadmap names. The owner decides when a stage starts. [delivery-roadmap.md](../../documentation/requirement/delivery-roadmap.md) says how far each plan
> is.

## 1. The goal

### 1.1 The system and its programs are developed from within

Today an agent changes a program of Giulia through the server, and a new process runs the result. Three things do not work in this way yet:

- The agents change the compiler, the server and the run process as files, and a build with Julia or with the C compiler makes them.
- A program that runs for days, such as an editor with its open documents, takes an edit only in two small forms (section 3).
- An edit of a data structure needs a program without a value of the old structure. For an editor, that is a new start.

The owner gave four goals on 2026-12-19:

1. "compiler completely written in giulia"
2. "compiler developed through the giulia runtime (server)"
3. "live programs modifiable through the giulia runtime, e.g. a running projectured GUI using a Claude ACP agent would be able to modify the
   running application"
4. "allow having multiple versions or multiple programs loaded in the same process"

The owner then named the use behind them: "I'd like to be able to develop projectured and [the simulation] IDE from within using Claude through ACP", with
three examples:

- **Example 1:** "create a new domain, for example for JSON, write the projections and load a JSON file, without loosing any state in the editor"
- **Example 2:** "modify an existing projection to work in a different way, change the user interface on demand and continue work without loosing
  anything"
- **Example 3:** "update existing data for new versions of the data structures and code that process them"

The first question of this roadmap:

**Which stages lead to a system where agents develop the compiler, the server and a live program through the server, and the live program keeps
its state?**

| Goal of the owner | What the roadmap gives | Stage |
|---|---|---|
| 1. the compiler completely in Giulia | No Julia in the system. The run process stays in C (section 5.4). | 1 |
| 2. the compiler developed through the server | The store is the source of the compiler, and the server takes a new compiler between two requests. | 2 |
| 3. live programs changed through the server | A program with tasks and a window takes new functions, new closures and new data structures. | 4, 5 |
| 4. many versions in one process | One update reads the old and the new layout of a struct. A copy of the process runs another version on the same data. | 4, 5 |
| the editor and the IDE developed from within | The three examples run in the live editor. | 6 |

### 1.2 Two stores share their programs

Today the agents of one machine work in one store. Two persons with two stores exchange their work only through git
([git.md](../../documentation/package/server/git.md)). The owner asked on 2026-12-20:

- "how we are going to support collaboration between users using different computers. Imagine having two users Alice and Bob each having a
  number of libraries and programs in their stores, starting from a common ground, each adding their own changes, how do they collaborate?"
- "I envision the immutable nature of programs and definitions are kept and they can simply share the new ones with each other. So basically
  anything that is copied from one store to the other is not changed either."

The second question of this roadmap:

**Which stages lead to a system where two persons, each with a store on a computer of their own, work on the same programs, and a copy changes
nothing that it copies?**

| What the owner asked for | What the roadmap gives | Stage |
|---|---|---|
| "simply share the new ones", and a copy that changes nothing | A version of a program has a name that is equal in each store. A copy only adds versions. | 7 |
| "merged differently for Bob and Alice", and "use each others' programs ... any time" | A store has the branches of another store, and it never moves them. Each person merges in a branch of their own. | 7 |
| "a common understanding that's a separate program" | One more branch, which one store moves on the request of each member, by a rule. | 8 |
| "just like each others' definitions", and the libraries | A take: a small merge, which merges only the definitions that it names. | 9 |
| no second run of a test, and no compile for it | The results of the tests go with a version, from a store that the person names. | 10 |

## 2. What is decided

### 2.1 The system and its programs

| | Decision | Source |
|---|---|---|
| 1 | The four goals and the three examples of section 1.1. | the owner, 2026-12-19 |
| 2 | The examples are the measure of the goals: "Maybe the requirements are weaker than I thought." | the owner, 2026-12-19 |
| 3 | An update of a live program converts each value of an old struct: "the conversion pass". The system copies each field that stayed, and the agent writes an expression for the rest. Without an expression that the update needs, it is refused. | the owner, 2026-12-19, to the question "the rule of today, or the conversion pass"; the owner, 2026-12-22, for the system that copies, in place of a function for each struct |
| 4 | The run process stays in C, and no stage moves it. But a plain part of it moves into Giulia when a step of another plan changes this part. The print is first. Section 5.4 has the rule. | the owner, 2026-12-22: "yes, move stage 3 to that list", to the reasons of section 5.4; the owner, 2026-12-23: "yes, write the rule into the roadmap and push" |
| 5 | An update is explicit work of the agent. The system makes no computed value again without a request. | the owner, 2026-12-17, section 6 of [the plan of the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md) |
| 6 | Each request, each test and each copy is a process of its own. | decisions [77](../../documentation/design/architecture-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store) and [94](../../documentation/design/architecture-decisions.md#94-a-holder-keeps-the-newest-program-of-a-branch) |

Decisions 7 to 11 are proposals of the assistant. The owner approved them on 2026-12-19.

| | Proposal | Rejected |
|---|---|---|
| 7 | Two program tables in one process are not a stage. No example needs two versions of a function that run in one process at the same time. | A stage for many programs in one process. Its code part is cheap, because each function gets its table as an argument. Its data part is hard: the number of a type is the same in each program, and two versions that write the same values disturb each other. |
| 8 | LLVM, SQLite, git, the C library and Linux stay outside of the system. | A replacement of one of them. It serves no goal of section 1. |
| 9 | A copy of a live program is a tool of the agent: for a try, for the way back after an update, and for a question. | A second version inside the process of the program. A copy shares each page until one side writes it, and a fault in a copy ends only the copy. |
| 10 | A server can start with an older program of the branch `server`, or with the seed. | Only the move of the branch back. A server whose newest program has a fault can not answer the command that moves the branch. [The plan of a new version](a-store-takes-a-new-version-of-giulia.md#35-a-new-server-and-the-way-back) gives the first part: the server before the last one. |
| 11 | The proof in Giulia uses a small program with a window and a background task. The editor is the proof of the port. | The editor as the test program of Giulia. Giulia has no knowledge of the editor (the owner, 2026-12-17). |

### 2.2 Two stores

| | Decision | Source |
|---|---|---|
| 12 | The goal of section 1.2: two persons with two stores, immutable programs and definitions, and a copy that changes nothing. | the owner, 2026-12-20 |
| 13 | A copy does not join the work. The merge and the branch carry the problem of the work together. | the owner, 2026-12-20: "agreed" |
| 14 | Machine code and the results of tests need trust, so they are a layer of their own. | the owner, 2026-12-20: "agreed" |
| 15 | A branch is the thing, a row of `programs` is its version, and each branch has one store that moves it. A program can be "merged differently for Bob and Alice". "If they want to have a common understanding that's a separate program or they can use each others' programs just like each others' definitions any time". | the owner, 2026-12-20: "yes, this is it" |
| 16 | The order: "direct copy first, then parts of a program, results later". | the owner, 2026-12-20 |
| 17 | The cases: "one person and a team now, the public later". | the owner, 2026-12-20 |

Decisions 18 to 26 are proposals of the assistant. The owner approved them on 2026-12-20.

| | Proposal | Rejected |
|---|---|---|
| 18 | A version has a name that is equal in each store. The name comes from the data of the store: the things of the program, the version of each of their parts, and the names of the versions that it was made from. | The number that the store gives a program. Two stores then name one version in two ways, and no store can check a copy. Also rejected: the hash of the files of `giulia save`. A new printer would then change the name of an old version. |
| 19 | A copy only adds. It adds versions, and the record of a branch of the other store. It changes nothing, it removes nothing, and it moves no branch of the store that gets it. | A copy that also merges. A merge is a new version, and it is the work of a person or of an agent. |
| 20 | Only the store of a branch moves it. Another store can ask for a move. The store of the branch then merges the version into the branch. The owner decided this on 2026-12-22. Until then, the store accepted only a version with all edits of the branch, and the member made the merge. | Two stores that move one branch. They can then name two versions for one branch, and a rule must choose between two persons. |
| 21 | The common program of a team is a branch in one store that each member reaches. This store compiles a version and runs its tests before the move. The branch declares what the tests must show, for each command that moves it, and which git branch follows it. The owner decided this on 2026-12-22. | A kind of its own for a common program. Also rejected: a move that trusts the results of the member. That is stage 10. |
| 22 | A program has no long number. A branch names a line of versions, and a version names the versions that it was made from. | A long number, as a function has it. A call names a function and not a version, so a function needs one. Nothing names a program in this way. With a long number, each fork and each merge of two programs needs a rule that says which program the result is. |
| 23 | A library is a program with a branch of its own, and a program that uses it merges it. Decisions [56](../../documentation/design/architecture-decisions.md#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies) and [87](../../documentation/design/architecture-decisions.md#87-the-tools-are-a-program-of-their-own) use this for the branches `library` and `tools`. | A library as a kind of thing inside a program. That is a module system, which decision 87 rejected. |
| 24 | A take is a small merge: it merges only the definitions that it names. The new program notes the other one as an origin of these definitions. The owner decided this on 2026-12-22. Until then, the proposal was an edit that records no origin. | A merge of a part that notes an origin of the whole program. The next merge of the whole programs then reads the other program as known, and deletes each thing that the take left out. |
| 25 | One store reaches another one through the command `giulia` of that store. For another computer, `ssh` starts this command. | A server of Giulia that listens on the network. It needs accounts, a secret channel and a protocol of its own, and `ssh` has them. |
| 26 | A store has an identifier, and the small number of a thing has two parts: the identifier of the store that made the thing, and a count of that store. So no merge gives a thing a new number. A text shows the identifier only when two things with one name also have one count. | A number that is read relative to the store that shows it. `giulia save` writes the text into git, and two stores must write the same files for one version. Also rejected: only the rule of today, in which a merge gives one of two things a new number. With merges in both directions, each store then gives the thing of the other store a new number. |

Proposal 26 answers a question of the owner of 2026-12-20: "Would it help if there was a store identifier and short numbers would be understood
relative to that? So if two stores use 413 for wrap and they would conflict the system can still differentiate?" The owner approved the proposal
on the same day ("yes, add it and push").

## 3. Where the system stands

### 3.1 The system and its programs

[delivery-roadmap.md](../../documentation/requirement/delivery-roadmap.md) has the state of each plan. For the goals of section 1.1:

| Goal | Today | Not there |
|---|---|---|
| 1 | The compiler (13,400 lines) and the server of the agents (12,000 lines) are programs of Giulia. The compiler compiles itself to the same bytes, and a clone starts from a seed without Julia. | The tests are files of Julia (14,800 lines), and they use the Julia package (`src/`, 4,600 lines), which also has a second server. |
| 2 | The design: the branch `server` names the compiler that answers, and it moves only after three conditions (section 6 of [the plan of the compiler](the-compiler-compiles-itself.md)). | The work. It is step 7 of that plan. |
| 3 | `giulia run` takes each edit between two steps. An instance takes the newest program with `update`. | Tasks, a window and input. A check of the real values. A program that a person started is no instance. |
| 4 | Each function gets the address of its program table as a hidden first argument. `giulia compare-test-runs` runs two programs in one process. | A way for the values of an old struct. |

The counts of lines are those of the files in git on 2026-12-19.

### 3.2 Two stores

Git stays as it is. It has the program as text, which a person reads on a web page
([decision 70](../../documentation/design/architecture-decisions.md#70-git-has-the-program-as-text-with-the-numbers)). `giulia save` and
`giulia load` do not change, and they stay a second way between two stores. The random comparison `exchange` proves this way with two stores
([testing-guide.md](../../documentation/guide/testing-guide.md#the-random-comparisons)).

| Data | Has a name that is equal in each store | Goes to another store today |
|---|---|---|
| a version of a definition, which is a content | yes: the hash of its text | yes, as text. The other store reads it again. |
| a thing | yes: its long number, such as `~k3f9a2m7qd` | yes, in the file `numbers` |
| a program | no: its number comes from a counter of the store | as a commit of git. The load makes a new program for each commit. |
| the small number in `wrap₄₁₂` | no | yes. A merge gives a new one when two stores used one number. |
| the key of a place | no | no. The files have only the order of the things. |
| machine code, and the result of a test | yes: a hash of their inputs | no. The other store compiles and tests again. |
| a branch | a name that moves | as a branch of git |

What exists for the goal, and what does not:

| | Today | Not there |
|---|---|---|
| a version that never changes | A program is a row of `programs`. An edit or a merge adds a row, and a row names its origins ([store.md](../../documentation/package/server/store.md)). | A name of this row that holds in another store. |
| a merge in each store | A merge uses each last common program, so it accepts merges in both directions ([decision 12](../../documentation/design/architecture-decisions.md#12-a-merge-uses-each-last-common-program)). | A proof with two stores that both merge the same two versions. |
| a branch that loses no edit | `giulia load` moves a branch only to a program that has all its edits. | The same rule for a request of another store. |
| what a store keeps | `collect` keeps what the branches of its own store need ([store.md](../../documentation/package/server/store.md#what-collect-deletes)). | A record of what another store builds on. |
| a part of a program | A merge takes all edits since the last common program. | A way to take one function or one library. |
| a small number that stays | Two stores can give one number to two things, and a merge then gives one of them a new number. | A number that no merge changes. |

## 4. The rules that the stages build on

### 4.1 The three examples and the rule without a conversion

The rule of plans C and E, without the conversion pass: the system applies an update when no value of an old struct exists, and no task is inside a function whose machine code changes
([decision 51](../../documentation/design/architecture-decisions.md#51-an-update-looks-at-the-real-values), and section 11 of
[plan E](a-program-has-tasks-files-and-processes.md)).

| Example | With this rule alone | What it needs |
|---|---|---|
| 1. a new domain | The edit only adds things. Both conditions hold while the editor waits for an event. | the tasks and the two checks, which plans C and E give |
| 2. a changed projection | A changed function passes while the editor waits, when the loop of the editor does not change. A cell holds a closure, and a closure that uses other variables is a value of an old struct. Then each open view stops the update. | the editor drops its computed state and makes it again from its documents (section 5.3) |
| 3. a new data structure | Each open document, the list for undo and the selection hold values of the old struct. To remove each of them is almost a new start of the editor. | the conversion pass (section 5.1) |

### 4.2 A program has versions, as a function has

The owner chose the model (decision 15). A program gets what a function already has, in the terms of the store:

| | A function | A program |
|---|---|---|
| a version, which never changes | a content, under its hash | a row of `programs` |
| the name of a version in each store | the hash | new: section 5.6 |
| what a version comes from | The content does not say it. | its origins: the parent, and the second program of a merge |
| the thing that has the versions | the thing, with its long number | a branch: a name that points to one version |
| who selects the version | a program | the store that has the branch |

```
the common ground    P0
Alice                P0 → A1 → MA = merge(A1, B1), with the decisions of Alice
Bob                  P0 → B1 → MB = merge(B1, A1), with the decisions of Bob
the common program   one more branch: P0 → ... → a version that both accept
```

- **MA and MB can differ.** Both are versions, and both stay. By the rule of
  [decision 12](../../documentation/design/architecture-decisions.md#12-a-merge-uses-each-last-common-program), a difference that both persons
  keep gives one more conflict at the next merge, and then the decision holds. The probe of stage 7 runs this case.
- **Alice uses a program of Bob at any time.** She runs B1, she starts a branch from it, or she merges it. A version is complete, so it gives
  her the results that it gives Bob.
- **The common program is one more branch,** and no kind of its own.
- **A branch is the one part that moves.** A program selects the version of each function, and nothing above a program selects its version. So
  each branch has one store that moves it. A copy between two stores then never has a conflict. A conflict exists only inside a merge, and one
  store makes each merge.
- **A version has a fixed meaning, and a definition alone does not.** A content names the things that it uses, and the program selects their
  versions ([decision 2](../../documentation/design/architecture-decisions.md#2-the-program-is-in-a-database)). So the results of tests and the
  machine code belong to a version. A definition that goes into another program is an edit there, and that store checks and tests it.

## 5. The parts that are new

Sections 5.1 to 5.5 belong to stages 1 to 6, and sections 5.6 to 5.11 to stages 7 to 10.

### 5.1 The conversion pass

An update has two phases, and the code changes between them. Phase 1 shows each old value as a record with its fields by name, and writes nothing.
Phase 2 makes the new values. [The plan of the pass](a-live-program-takes-a-changed-struct.md) has the design.

1. The agent asks for the update. A copy of the process gives a list: which fields the system copies, which it drops, which need a value, which
   tasks must end, and what C keeps. Nothing changes.
2. The agent asks again, with an expression for each field that needs a value, such as `Label.font = Font("Sans", old.size)`. The compiler checks
   the expressions before anything stops.
3. The process makes a copy of itself as the backup, as an instance does before a request. The tasks that block the update end.
4. The new code takes its place. The system copies each field that stayed, and the expressions give the rest.
5. Each reference to an old value gets the new one, ordinary code of the application runs, and the tasks that ended start again.
6. When a part fails, the backup takes the place of the process. So the update takes effect completely, or not at all.

- **The system copies only what stayed.** Decision 5 stays: the agent asks for the update, and it sees first what the system copies and drops.
- **An expression reads only old data.** Ordinary code computes what needs finished new values, in step 5. So two expressions never wait for each
  other.
- **The process reads two layouts for the time of one update.** This is the only place where a process has two versions of one thing.
- **The search already moves values,** and it corrects each reference to them
  ([decision 92](../../documentation/design/architecture-decisions.md#92-a-search-moves-the-values-of-each-nearly-empty-page)). A value whose address C saw does not move
  ([decision 96](../../documentation/design/architecture-decisions.md#96-a-value-whose-address-c-saw-does-not-move)), so the application closes what C holds before the
  pass.
- **What it changes:** decision 51, and section 6 of the plan of the port, where the agent saves all data and makes it again.

### 5.2 The copy of a live program

A copy of a process shares each page with it until one of them writes the page. Giulia uses this for a test, for a request and for the backup of
an instance. The same copy gives an agent three tools for a live program:

| Tool | What the agent does |
|---|---|
| a try | It applies an edit to a copy of the live program, with the data of now, and looks at the result. Then it applies the edit to the program itself. |
| the way back | The copy from before an update stays until the person accepts the update. On a command, the two processes change places. This brings back the data too, which a move of a branch can not, and the newer process stays as a copy. |
| a question | It asks a copy with the code of a request, so the question changes nothing in the program. |

A copy with another program is also the answer to goal 4: two versions of a program run on the same data, and each one has only the pages that it
writes. For the simulation IDE, N copies of one simulation at one time run N versions of a model.

A copy of an instance is an instance, so an agent uses it with the same commands. All its tasks stand still, and the agent controls all of it: it changes
state, it starts and stops tasks, and it calls each function. A copy does not own the window. The application gives the rest (section 5.3).
[The plan of the copy](an-agent-works-on-a-copy-of-a-live-program.md) has the design.

### 5.3 What a live application gives

The system knows nothing about an application. Three duties make the examples possible, and each one is ordinary code of the application:

| Duty | Why |
|---|---|
| a loop that stays | An update passes only while no task is inside a changed function. So the loop that waits for an event is small, and an edit seldom changes it. |
| one function that makes the computed state again | After an update, a computed value can come from old code, and an old closure can stop the update. The agent calls this function, and the system does not. |
| one function that makes the outside again | The window, the watches of files and the connection to the agent do not go into a copy. A copy that takes the place of the program calls this function. |

For the editor, these duties belong to the plan of the port.

### 5.4 The run process

The run process is C code in [runtime/](../../runtime/), which no agent can change through the server. It stays in C, but for the plain parts that move with the rule at the end of this section. The numbers are those of 2026-12-22:

| Part | Files | Lines |
|---|---|---|
| the plain parts | `InstanceRun.c`, `Comparison.c`, `TracedRun.c`, `Print.c`, `ProgramRun.c`, `TestRun.c`, `FunctionRun.c` | 2,999 |
| the print of a float, a character and a symbol | `FloatText.c`, `Printable.h`, `SymbolText.h` | 1,057 |
| the memory and the exceptions | `Machine.c` | 1,908 |
| the start and the client: the code file, the table, the stack, the limits, the signals, the command of an agent | the other files | 1,430 |

Until 2026-12-22, stage 3 of this roadmap moved the plain parts into Giulia, so that an agent changes them with `giulia set`. The owner took the stage out:

- **It covers a small part of the C work.** From 2026-12-16 to 2026-12-22, 66 commits changed `runtime/`. 50 of them changed the memory or the C files that all parts
  share, which stay in C, and only 6 changed nothing but the plain parts.
- **None of the three examples needs it,** and stage 6 does not wait for it.
- **Goal 1 holds without it.** The compiler is a program of Giulia, and stage 1 removes Julia.
- **Its price is high.** 3,000 lines that work must be written again, and the memory in C must handle two programs in one process.

**A part of it occurs anyway.** `FunctionRun.c` serves only the tests of the compiler, so it goes away when they are programs of Giulia (step 4 of [the system needs no Julia](the-system-needs-no-julia.md)).

**What brings the stage back:** agents that often need a change of a plain part, and wait for a build in C.

**The rule for the plain parts** (the owner, 2026-12-23). The size of an executable is a reason that the list above does not have. A build leaves out each function of Giulia that
the program does not reach, but each executable holds the complete run process: 221,528 bytes on 2026-12-23. The owner asked: "would it work out of the box without extra code if the
c part would by bootstrapped? Those functions would be just like any other, no?" So this holds now:

1. **When a step of a plan changes a plain part, this part becomes functions in Giulia, of the language or of the library,** and its C code leaves the executables. The print is first. The C code can stay in `giulia` itself
   when a request needs it. The owner approved this on 2026-12-23 with the design of the print, which stays in C for the answers of `evaluate` and `explain`.
2. **No step moves a part alone,** without another reason to change it. So stage 3 does not come back.

*Two proposals of the assistant for each move:* the design of the step gives the size of an executable, the time of a run and the count of the functions that a program compiles, for the C code and for the code
in Giulia. When the code in Giulia is slower or gives more bytes, the owner decides before a build.

| Part | Bytes in the run process | What its move needs |
|---|---|---|
| the print of symbols and of values | 37,700, measured | It is first: the own `show` methods, part 4.4 of step 4 of [plan A](the-language-gets-the-values-of-julia.md), change it. |
| the operations with values of open types | about 35,000 | A design for the methods of one open `a + b`, which can take each kind of number. |
| the print of a float | about 13,000 | Numbers with 128 bits, which the language does not have. |
| the search for free memory, the tasks, the exceptions, the signals and the start | most of the rest | It stays in C: nearly each program needs all of it. |

An executable of a small program has about 226 kB today. A probe of the print in Giulia gives 188 kB for a program that prints only texts, and 221 to 231 kB for one that prints any
value. With the open operations and the floats in Giulia too, a small program has about 140 kB. This last number is an estimate of the assistant from the sizes of the C functions, and
not a measure. **Rejected:** a build that copies only the groups of C functions that a program calls. It gives about the same size, but it needs special code in the build, and the code
stays in C.

### 5.5 The way back

Each version of each thing stays in the store, and a branch can move back. So a fault in new code has a way back, with three limits:

- **The data of a live program is not in the store.** The copy of section 5.2 brings it back.
- **A program that a faulty compiler stored stays.** Types and machine code are safe, because a check names its compiler
  ([decision 78](../../documentation/design/architecture-decisions.md#78-a-check-is-apart-from-its-program)). But the binder and the merge are parts of the compiler, and a
  fault in them stores a wrong program. The way back is the program before it, or a commit in git.
- **The start must not need the faulty version** (proposal 10).

Git holds the text of the program, and one binary: the seed. `giulia load` makes a store from the text.

### 5.6 The name of a version

The name is a new part of a program, which is a row of `programs`. Two versions have one name exactly when they have the same things, the same
version of each part of each thing, and the same origins.

- **No number of the store is in the name.** The numbers of a program, of a text and of a slot differ between two stores.
- **The small number of a thing is in the name,** because it is a part of the thing
  ([decision 44](../../documentation/design/architecture-decisions.md#44-a-name-has-its-number-only-where-the-name-is-not-enough)). With the
  identifier of its store, it is equal in each store ([section 5.11](#511-the-identifier-of-a-store-and-the-small-numbers)).
- **The cost of a name follows the edit,** and not the size of the program.
- **`collect` joins programs.** The origins that a name was made from must stay true after it.

[The plan of stage 7](a-store-copies-the-versions-of-another-store.md) decides the rest: which versions get a name, whether the key of a place
is in the name, and the function that makes the name.

### 5.7 The copy

A copy brings the versions that a store does not have from another store.

| Goes with a copy | Does not go |
|---|---|
| the things, and the versions of their parts | the answers of the compiler |
| the versions of the programs, with their origins | machine code; the results of tests, until stage 10 |
| the branch of the other store, as a record | the numbers of the slots, of the texts and of the programs |

- **A copy only adds** (proposal 19). The store that gets a version makes its name again from the data, and refuses a version with another name.
- **The cost follows what is new.** The two stores compare names, and only the versions that are missing go.
- **The store that gets a version computes the rest at the first use,** as it does after a `giulia load` today.
- **A store gives only the branches that its person shares.** One person with two computers shares all of them.
- **The way** is the command `giulia` of the other store, which `ssh` starts on another computer (proposal 25). The answer is a stream of bytes
  with the rows that somebody made. Each row says its kind, and a store skips a kind that it does not know. So a file can carry it, and two stores with different
  versions of Giulia can copy.
- **`collect` keeps** each version that another store also has, as it keeps the program of each commit of git. The version of each record
  alone is not enough: [the plan of stage 7](a-store-copies-the-versions-of-another-store.md#34-what-a-store-keeps) shows a merge that then
  starts from a wrong version.

### 5.8 The branch of another store, and the common program

A store records a branch of another store as the name of that store, the name of the branch, and the version that the last copy found. Only a
copy changes this record.

- **One person with two computers** needs no more. Each store has its own branches and the records of the other store.
- **A team** has a common program, in a store that each member reaches. A member asks this store for a move (proposals 20 and 21). The store
  copies the version of the member, merges it into the branch, compiles the result and runs its tests. Then it moves the branch, and commits the
  program to the git branch that follows it.
- **Two members ask at the same time.** Both moves pass, one after the other. A member gets work only for a conflict or for a test that fails.

[The plan of stage 8](a-team-has-a-common-program.md) has the design.

### 5.9 The take

A take is a small merge (proposal 24). [Its plan](a-merge-brings-single-definitions.md) has the design.

```
Bob:    giulia merge alice:main main --only wrap clamp      # two definitions, without the rest of her program
Alice:  giulia merge main library --known                   # only the definitions that the branch `library` already has
```

- **It takes effect completely, or not at all,** and it runs the tests that it reaches, as each edit does.
- **A use of a thing that my program does not have** is in the answer, with the name of the thing. The take brings these things too on request.
- **The way back of a fix.** Alice changed a function of a library in her program. The second line gives the branch of the library this version,
  and no other thing of her program.
- **The origin is noted for each definition.** So a later merge of this definition starts from the version that came, and it asks nothing when only one
  side went on.
- **When my program also changed the thing,** there is a conflict, as in each merge.

### 5.10 The results and the trust

The result of a test depends only on the code ([decision 14](../../documentation/design/architecture-decisions.md#14-a-test-result-depends-only-on-the-code)),
and two stores give one version the same code text. So a result of one store holds in another store. But the store that gets a result can not check it without
the work that the result saves.

- **A person names the stores whose results count.** For one person, these are the two stores. For a team, this is the store of the common program.
- **A store gives only the results of tests that it ran itself.** So trust goes over one step.
- **A result counts on each kind of processor,** when the versions of LLVM and of Giulia are equal.
- **An agent can run a test again** although a result is there.
- **Machine code stays out.** A block has the slot numbers of its store in it, and it is made for one kind of processor. A compile takes about 10 ms for a function.

The owner decided this on 2026-12-22. [The plan of stage 10](the-test-results-go-with-a-version.md) has the design.

### 5.11 The identifier of a store, and the small numbers

A store has an identifier, which is a new part of the store (proposal 26). Three parts of this roadmap use it:

| Use | Section |
|---|---|
| the small number of each thing that the store makes | this section |
| the record of a branch of another store | 5.8 |
| the stores whose results a store accepts | 5.10 |

The system never takes one thing for another one, because each thing has its long number, and each content uses only long numbers. The small
number is for the text that an agent reads and writes. Today a merge must change a small number when two stores used the same one:

```
today             Alice makes clamp → 413        Bob makes wrap → 413
                  after the merge of Alice, in her store:   clamp 413, wrap 414
                  after the merge of Bob, in his store:     wrap 413, clamp 414

with the store    Alice makes clamp → a·413      Bob makes wrap → b·413
                  after each merge, in both stores:         clamp a·413, wrap b·413
```

- **A number does not change after the thing is made.** So a merge of two stores with different identifiers has no work for the numbers.
- **The text follows the program, and not the store that shows it.** `giulia save` writes the text into git, so two stores must write the same
  files for one version. The rule has three cases:
  - A name stands without a number when one thing has the name. This is the normal case, and it does not change.
  - A name has the count, as in `wrap₄₁₃`, when more than one thing has the name.
  - A name also has the identifier of the store only when two things with one name have one count.
- **The form `a·413` is only the form of this example.** The form of the identifier in a text is a question of the plan, and it comes last.
- **Two stores with one identifier** keep the rule of today: the merge gives one of the two things a new number.

[The plan of stage 7](a-store-copies-the-versions-of-another-store.md) decides the rest: how a store gets an identifier, and what the things
from before the identifier get.

## 6. The stages

The number of stages is fixed: nine, with the numbers 1, 2 and 4 to 10. A stage is done when its sentence *Done when* holds. Each stage names the
plans that carry it.

**The system becomes its own program**

- [ ] **Stage 1: one server, and no Julia.** The server in the language is the server of the agents since 2026-12-22. Its limits of time
  stay goals, and the switch did not wait for them (the owner, 2026-12-22). The tests of the
  compiler and of the server are programs of Giulia, and the Julia package goes away.
  *Plans:* step 6 of [the plan of the compiler](the-compiler-compiles-itself.md) and
  [the plan of the holder](../done/a-holder-keeps-the-program-of-a-branch.md), which are both done, and steps 4 to 6 of [the system needs no Julia](the-system-needs-no-julia.md).
  *Done when* the proof of the last plan holds: a container without Julia clones, starts, and passes all tests.
- [ ] **Stage 2: the compiler in its own cycle.** The store is the source of the compiler, of the server and of the tools, and `giulia save` writes
  them for git. An agent changes the compiler with `giulia set`. The server takes a new compiler between two requests, and it can start with an older
  one.
  *Plans:* steps 7 and 8 of the plan of the compiler. Proposal 10 is new in it.
  *Done when* 8 agents change the compiler in 8 branches at the same time, a compiler with a fault can not become the server, and a server whose
  newest program fails at its start runs with the program before.

The owner took stage 3, the plain parts of the run process as a program of Giulia, out of this roadmap on 2026-12-22
([section 5.4](#54-the-run-process)). A plain part moves only when a step of another plan changes it. The other stages keep their numbers, because the plans name them.

**A live program changes and keeps its state**

- [ ] **Stage 4: a live program takes an update.** Tasks and threads, the check of the real values, the check of the stacks, the conversion pass,
  and a program that a person started as an instance of the server.
  *Plans:* step 5 of [plan C](the-program-gets-its-memory-back.md), steps 2, 5 and 6 of plan E, and, for the pass and for the program that a
  person started, [a live program takes a changed struct](a-live-program-takes-a-changed-struct.md), approved by the owner on 2026-12-22. It starts with
  a probe of the pass and of 50 real changes of structs.
  *Done when* a small program with a window and a background task takes three updates without a stop: a new function, a closure with other
  variables, and a changed struct with a conversion. A conversion that fails changes nothing.
- [ ] **Stage 5: the copy of a live program.** Section 5.2: the try, the way back and the question.
  *Plans:* [an agent works on a copy of a live program](an-agent-works-on-a-copy-of-a-live-program.md), approved by the owner on 2026-12-22. Its
  probe is done: the change of places works, and a window opens in a copy when the program closed its own before. Steps 2 and 3 are done too: an agent
  copies an instance, gives the copy the program of another branch, and lets the two change places.
  *Done when* an agent tries an edit on a copy of the program of stage 4, goes back to the copy after an update that gave a wrong result, and N
  copies of one program run N versions with only the memory of the pages that they write.
- [ ] **Stage 6: the editor is developed from within.** The three examples of section 1.1, in the live editor, with an agent that the
  editor reaches through ACP. Then the simulation IDE.
  *Plans:* the plan of the port, which needs the plans of the language: A, B, C, D, E and the macros. It also needs the last step of the port, the switch. Until
  then, the Julia sources are the only source, and the converter makes the program again each day, so an edit from within would be lost.
  *Done when* each of the three examples runs in one session of the editor, and the session keeps its documents, its selection and its list for
  undo.

**Two persons with two stores**

- [ ] **Stage 7: the copy of versions.** Sections 5.6, 5.7 and 5.11, and the record of section 5.8. It serves one person with two computers.
  *Plans:* [a store copies the versions of another store](a-store-copies-the-versions-of-another-store.md), approved by the owner on
  2026-12-20. Its probe is done: the function of the name is fixed, and the plan has nine corrections, which the owner approved on 2026-12-22.
  Before its step 2 come steps 1 and 2 of [a store takes a new version of Giulia](a-store-takes-a-new-version-of-giulia.md), approved by the owner on 2026-12-22.
  *Done when* two stores in two containers start from one program, make 100 random edits each, copy in both directions, and each one merges in
  its own way. Then each version has the same name and the same data in both stores, no copy changed what a store had, no merge gave a thing a
  new small number, each store runs a version of the other one with the same outcomes of the tests, the time of a copy follows what is new, and
  a merge finds its common versions after a `collect` in both stores.
- [ ] **Stage 8: the common program of a team.** Section 5.8: the git branch that follows a branch, what the tests must show before a move, the
  branches that a store shares, and the request for a move.
  *Plans:* [a team has a common program](a-team-has-a-common-program.md), approved by the owner on 2026-12-22. Its probe is done: git loses no commit
  after a kill, no test has two outcomes, and the plan has seven corrections, which the owner approved on 2026-12-22.
  *Done when* two members ask the store of the common program for a move at the same time, and both moves pass without work of a member. With a
  conflict, the second one passes after a decision. A version with a new failed test does not become the common program, git has one commit for
  each move, and a member sees no branch that is not shared.
- [ ] **Stage 9: a part of a program.** Section 5.9.
  *Plans:* [a merge brings single definitions](a-merge-brings-single-definitions.md), approved by the owner on 2026-12-22. Its probe is done: the
  median definition misses 0 or 1 others, and the plan has six corrections, which the owner approved on 2026-12-22. Its steps 2 to 4 are done
  too: a merge brings single definitions with `--only` and `--known`, the answer names what is missing, and the file `origins` in git tells another clone where each
  definition came from. So the sentence below holds inside one store, and between two clones. The rest is another store.
  *Done when* Bob takes two functions of Alice without the rest of her program, a take names each thing that is missing, a fix of a function of
  a library goes from a program into the branch of the library without another thing, and the next merge of the library into this program has
  no conflict.
- [ ] **Stage 10: the test results go with a version.** Section 5.10.
  *Plans:* [the test results go with a version](the-test-results-go-with-a-version.md), approved by the owner on 2026-12-22. Its probe is done: a result is
  equal on four kinds of processors, and the plan has six corrections, which the owner approved on 2026-12-22. Steps 2 and 3 are done too: a test runs again with
  `--again`, and the key of a result has no processor, but not for a test that gives C a float or takes one from it. Steps 4 and 5 wait for stage 7.
  *Done when* a store answers `giulia test` for a copied version without a compile and without a run of a test, after a copy from a store that
  it names. A store that it does not name gives it no result, and no result goes over two stores.

## 7. The order

| Stage | Needs |
|---|---|
| 1 | closures and dictionaries for the tests (plans B and C); the search and `try` for the reads in a holder (steps 2 and 3 of plan C) |
| 2 | stage 1; steps 2 to 7 of [the tools of an agent](../done/the-tools-of-an-agent-are-functions.md) |
| 4 | plans B, C and E as far as stage 4 names them; the instances, which only the server in the language has |
| 5 | stage 4 and step 6 of plan E, for steps 4 to 6 of its plan. Steps 1 to 3 need no other plan: the copy of an instance of an agent, and the change of places. |
| 6 | stages 4 and 5; the plans of the language; the switch, the last step of the plan of the port |
| 7 | step 6 of [the plan of the compiler](the-compiler-compiles-itself.md), after which the server in the language is the server of the agents. This is a choice and not a need: two servers would need the new tables two times. Also steps 1 and 2 of [the plan of a new version](a-store-takes-a-new-version-of-giulia.md): the tables that somebody made only grow, and a server skips what it does not know. |
| 8 | stage 7, only for steps 4 to 6 of its plan: the shared branches, the request of another store, and the proof. Steps 1 to 3 need no other plan. |
| 9 | stage 7, only for the last step of its plan, the store of another computer. The part for git waits for step 6 of the plan of the compiler. This is a choice and not a need. |
| 10 | stage 7, only for the last two steps of its plan: the results in a copy, and the proof. For a team also stage 8. Steps 1 to 3 need no other plan. |

The stages stand in three lines. Stages 1 and 2 make the system its own program. Stages 4 to 6 make a live program change. Stages 7 to 10 let two
stores share their programs. The lines need each other only where the table says so, and different agents can work on them at the same time.
Stages 8 and 9 do not need each other. The plans of the language keep the order of section 16 of
[plan B](a-call-selects-its-method-when-the-program-runs.md).

Stage 2 makes the compiler, the server and the tools branches of a store. After it, the copy of stage 7 also carries the system between two
computers.

### 7.1 The plans that work on the same parts

Five plans want to remove the same time: the search for free memory, and the check of the types that waits for it. In the first check of a program with 13,763 definitions, the search needs 13.5 of 44.5 seconds of processor time
(one run on 2026-12-27, beside other work). So the gains of these plans do not add up. Other plans change the same files. The owner approved these five rules on 2026-12-27, as a proposal of the assistant. They approve no step and no land.

| | Rule | Plans |
|---|---|---|
| 1 | **The memory has one owner.** One agent does all work on the search, the arenas and the garbage of the compiler. The open arenas are step 2 of the first plan, and nobody builds them as step 7 of the second one. | [a task has a memory of its own](a-task-has-a-memory-of-its-own.md), [a part of a program runs without a search](a-part-of-a-program-runs-without-a-search.md), [the compiler makes less garbage](the-compiler-makes-less-garbage.md) |
| 2 | **The check on all processors waits for the memory.** Its agent builds nothing for the memory. Its measure with 32 processors is done. It goes on when the first change of the memory is on `main`: first the parts that need no thread. | [the check of a program uses all processors](the-check-of-a-program-uses-all-processors.md), [the processors share the answers of a check](the-processors-share-the-answers-of-a-check.md) |
| 3 | **One measurement decides.** All five plans use the same program and one table of times, so each second counts one time. The owner then chooses which change of the memory comes first: the open arenas, a search on many threads, or a search of only the new values. | the five plans of rules 1 and 2 |
| 4 | **Branches that need a new seed land in pairs,** so that one seed and one run of the tests serve both. The first pair is `computed-constants` with `own-convert`, and the second is `line-codes` with `function-types`. When one branch of a pair is red, both wait. Each land needs its own word of the owner. | the branches that change `compiler/` or `server/` |
| 5 | **What a thread owns has one design,** [memory with threads](../../documentation/design/memory-with-threads.md). Step 5 of the plan of the tasks uses it and makes no other. **The write of a reference has one change at a time:** step 2 of the plan of the loops waits until the owner chose under rule 3, because a search of only the new values needs a check at the same writes. | [the tasks](a-program-has-tasks-files-and-processes.md), [the loops](a-loop-over-an-array-is-as-fast-as-in-julia.md) |

**The order of the memory,** decided by the owner on 2026-12-27 after the measurement (*"Ok, do 1 and 2, but I guess 3 and 4 also makes sense"*): first the search fetches the next values before their use, then the design of a search on many threads. The open arenas stay step 2
of [their plan](a-task-has-a-memory-of-its-own.md) and come after both. A search of only the new values is not decided, and it needs a new measurement. The check on all processors does not wait for the open arenas. The owner decided on the same day (*"Yes"*)
that its workers are threads with one memory, and not copies of the process. So the order is: the search that fetches ahead, the search on many threads, the threads of step 5 of [the plan of the tasks](a-program-has-tasks-files-and-processes.md), and then the check with threads.
The two parts of the check that need no thread start when the first change is on `main`.

### 7.2 The numbers come next

When the whole ProjecturEd runs as an executable, its numbers must reach those of Julia, and a build after a small change must need much less. The owner asked for this order on 2026-12-27 and approved the proposal of the assistant on the same day (*"I approve"*).
It approves no land.

| Row | Giulia, whole ProjecturEd | Julia |
|---|---|---|
| first build of the executable | 41 minutes with one processor, 6.5 GB | 17 minutes, 16 GB |
| build after a change of 12 functions | 20 minutes | 17 minutes, and 8 to 9 s with a changed Julia that keeps its compiled code |
| the whole program is ready from nothing | 7 minutes for the load into a new store | 12 to 17 minutes for the packages, with 8 processors |
| start | 0.5 to 1.0 s | 0.9 to 1.2 s |
| folder | 99 MB | 1.2 GB |
| key press and draw, only in the JSON editor | 1.4 and 1.5 times the time of Julia | 1 |

The numbers are rough. Each one is one run or a few of 2026-11 or 2026-12, and the rows of the build do not do exactly the same work in both languages.

| | Work | When |
|---|---|---|
| 1 | **The build of an executable.** 20 minutes of it are not in the compiler of single functions. First the cause, then the repair. The target, a proposal: less than 5 minutes for a first build with 8 processors, and less than 10 s after a small change. | now |
| 2 | **The first check of a program:** the memory, as above, and then [all processors](the-check-of-a-program-uses-all-processors.md). | now |
| 3 | **A key press and a draw:** the [exact codes](a-call-selects-its-method-when-the-program-runs.md), and then a profile of the whole ProjecturEd against Julia, the largest cost first. | after the second pair of rule 4 |
| 4 | **One table for the whole ProjecturEd in both languages,** with a real change of an agent, the start, the memory, a key and a draw. An exact comparison needs a word of the owner. | when the program opens each kind of file |
| 5 | **The speedup for real commits:** 30 past commits of ProjecturEd, chosen by a fixed rule, and the time after each one until its errors, its tests and a new executable are there, in both languages. The owner named the idea on 2026-12-28, *"Not right now"*. [Its plan](https://github.com/projectured/projectured-julia/blob/main/plan/pending/real-commits-are-measured-in-giulia-and-in-julia.md) is in the repository of ProjecturEd. | after row 4, with a word of the owner |

**What changes in the order of the lands:** work on the numbers lands before new work on the language. These wait, if ProjecturEd does not need them: the third step of the macros and those after it, the matrices, the ranges, and the simple forms of Julia.

## 8. Not in this roadmap

- **Two program tables in one process** (proposal 7). `giulia compare-test-runs` keeps its two tables.
- **The run process in Giulia as work of its own** (decision 4): its plain parts, which were stage 3, and the memory with its search. [Section 5.4](#54-the-run-process) has the reasons,
  and the rule for a plain part that a step of another plan changes.
- **A replacement of LLVM, SQLite or the C library** (proposal 8).
- **More uses of a copy:** a session that continues in a copy after a crash, the gestures of a session as a test of a new version, and the first
  call that differs between two live runs.
- **A task that continues in an old function** while new calls use the new one. Plan E rejected it.
- **Other systems.** Giulia runs on Linux with an x86-64 processor only.
- **The public** (decision 17). Alice gives a library to persons that she does not know, and takes changes from them. This needs a place where a
  person finds a library, a proof of who made a version, and protection.
- **Live work.** The branch of Alice in the store of Bob follows her edits in seconds, without a command of Bob. The owner did not name it in
  decision 16.
- **Who made a version, when and why,** as data of a version. Git keeps these, and the store keeps no history
  ([decision 33](../../documentation/design/architecture-decisions.md#33-the-store-keeps-no-history)).
- **A long number of a program** (proposal 22).

## 9. Risks

- **A fault that hides.** A compiler with a fault can compile itself to equal bytes and pass its tests. After stage 1, stock Julia is only an
  optional check.
- **The pass writes many pages.** Each page with a reference to a converted value changes. So the backup of the pass can cost as much memory as
  these pages. The probe of [its plan](a-live-program-takes-a-changed-struct.md) measures it with the data of an editor.
- **An expression of the agent is wrong, and it does not fail.** The pass then gives wrong data, and its backup ends with the pass. The way back of
  section 5.2 keeps the copy until the person accepts the update.
- **An application does not keep its duties.** Then each update is refused, and the answer says why. The examples then need a new start of the
  application.
- **The outside.** A copy can write a file again, or miss data that the program already read. Plan E has the rules, and they do not undo such
  work.
- **The small numbers of two stores meet.** Today both stores count on from the common ground, so a new thing of Alice often has the number of
  a new thing of Bob, and a merge gives one of them a new number
  ([program.md](../../documentation/package/compiler/program.md#a-merge-and-an-edit-of-an-older-program)). Proposal 26 removes this cause: a
  number has the identifier of its store. Two stores with one identifier are the risk that stays, and the rule of today holds for them. In the
  probe of stage 7, numbers that never meet gave no conflict that no person made, in 419 pairs of merges in both directions.
- **The function of the name can not change.** Another function gives each old version another name. So the name has the number of its form, and
  stage 7 fixes the function with a probe before a store shares its first version.
- **Two compilers.** A content that a newer compiler accepts can be an error in an older one. The store that gets the version says so at the
  first use.
- **A version that another store has does not go away.** A text that must not leave a store must not be in a version of a shared branch.
- **A copy brings code that can do all that the person can do.** A program calls C functions
  ([decision 35](../../documentation/design/architecture-decisions.md#35-a-c-function-has-a-slot-with-code-of-its-own)), and the safety level of
  a run limits no program. Inside a team, this is trust in persons. It is the reason why the public is not in this roadmap.
- **The first run of a large program after its first copy compiles all that it reaches,** because machine code stays in its store. With the results of stage 10,
  `giulia test` does not wait for this.
