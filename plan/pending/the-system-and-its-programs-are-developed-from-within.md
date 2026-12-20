# The system and its programs are developed from within

> **Status (2026-12-19):** a roadmap, approved by the owner on 2026-12-19. It is written after a discussion with the owner, who made its
> decisions 1 to 4 on the same day (section 2). It starts no work: each stage is a plan of its own, which exists or which this roadmap names. The
> owner decides when a stage starts.

## 1. The goal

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

The owner then named the use behind them: "I'd like to be able to develop projectured and omnet IDE from within using Claude through ACP", with
three examples:

- **Example 1:** "create a new domain, for example for JSON, write the projections and load a JSON file, without loosing any state in the editor"
- **Example 2:** "modify an existing projection to work in a different way, change the user interface on demand and continue work without loosing
  anything"
- **Example 3:** "update existing data for new versions of the data structures and code that process them"

This roadmap answers one question:

**Which stages lead to a system where agents develop the compiler, the server and a live program through the server, and the live program keeps
its state?**

| Goal of the owner | What the roadmap gives | Stage |
|---|---|---|
| 1. the compiler completely in Giulia | No Julia in the system. The plain parts of the run process are Giulia too. | 1, 3 |
| 2. the compiler developed through the server | The store is the source of the compiler, and the server takes a new compiler between two requests. | 2 |
| 3. live programs changed through the server | A program with tasks and a window takes new functions, new closures and new data structures. | 4, 5 |
| 4. many versions in one process | One update reads the old and the new layout of a struct. A copy of the process runs another version on the same data. | 4, 5 |
| the editor and the IDE developed from within | The three examples run in the live editor. | 6 |

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The four goals and the three examples of section 1. | the owner, 2026-12-19 |
| 2 | The examples are the measure of the goals: "Maybe the requirements are weaker than I thought." | the owner, 2026-12-19 |
| 3 | An update of a live program converts each value of an old struct with a function that the agent wrote: "the conversion pass". Without such a function, the update is refused. | the owner, 2026-12-19, to the question "the rule of today, or the conversion pass" |
| 4 | The plain parts of the run process move into Giulia. The memory and the start stay in C. The memory can follow later, with a probe first. | the owner, 2026-12-19: "agreed", to the question of the three ways of section 5.4 |
| 5 | An update is explicit work of the agent. The system makes no computed value again without a request. | the owner, 2026-12-17, section 6 of [the plan of the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md) |
| 6 | Each request, each test and each copy is a process of its own. | decisions [77](../../documentation/design/architecture-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store) and [94](../../documentation/design/architecture-decisions.md#94-a-holder-keeps-the-newest-program-of-a-branch) |

The other decisions are proposals of the assistant. The owner approved them with the roadmap on 2026-12-19.

| | Proposal | Rejected |
|---|---|---|
| 7 | Two program tables in one process are not a stage. No example needs two versions of a function that run in one process at the same time. | A stage for many programs in one process. Its code part is cheap, because each function gets its table as an argument. Its data part is hard: the number of a type is the same in each program, and two versions that write the same values disturb each other. |
| 8 | LLVM, SQLite, git, the C library and Linux stay outside of the system. | A replacement of one of them. It serves no goal of section 1. |
| 9 | A copy of a live program is a tool of the agent: for a try, for the way back after an update, and for a question. | A second version inside the process of the program. A copy shares each page until one side writes it, and a fault in a copy ends only the copy. |
| 10 | A server can start with an older program of the branch `server`, or with the seed. | Only the move of the branch back. A server whose newest program has a fault can not answer the command that moves the branch. |
| 11 | The proof in Giulia uses a small program with a window and a background task. The editor is the proof of the port. | The editor as the test program of Giulia. Giulia has no knowledge of the editor (the owner, 2026-12-17). |

## 3. Where the system stands

[delivery-roadmap.md](../../documentation/requirement/delivery-roadmap.md) has the state of each plan. For the goals of section 1:

| Goal | Today | Not there |
|---|---|---|
| 1 | The compiler (13,400 lines) and a server (12,000 lines) are programs of Giulia. The compiler compiles itself to the same bytes, and a clone starts from a seed without Julia. | The agents use the server in Julia (`src/`, 4,600 lines). The tests are files of Julia (14,800 lines). The run process is C (`runtime/`, 4,500 lines). |
| 2 | The design: the branch `server` names the compiler that answers, and it moves only after three conditions (section 6 of [the plan of the compiler](the-compiler-compiles-itself.md)). | The work. It is step 7 of that plan. |
| 3 | `giulia run` takes each edit between two steps. An instance takes the newest program with `update`. | Tasks, a window and input. A check of the real values. A program that a person started is no instance. |
| 4 | Each function gets the address of its program table as a hidden first argument. `giulia compare-test-runs` runs two programs in one process. | A way for the values of an old struct. |

The counts of lines are those of the files in git on 2026-12-19.

## 4. The three examples and the rule of today

The rule of today: the system applies an update when no value of an old struct exists, and no task is inside a function whose machine code changes
([decision 51](../../documentation/design/architecture-decisions.md#51-an-update-looks-at-the-real-values), and section 11 of
[plan E](a-program-has-tasks-files-and-processes.md)).

| Example | With the rule of today | What it needs |
|---|---|---|
| 1. a new domain | The edit only adds things. Both conditions hold while the editor waits for an event. | the tasks and the two checks, which plans C and E give |
| 2. a changed projection | A changed function passes while the editor waits, when the loop of the editor does not change. A cell holds a closure, and a closure that uses other variables is a value of an old struct. Then each open view stops the update. | the editor drops its computed state and makes it again from its documents (section 5.3) |
| 3. a new data structure | Each open document, the list for undo and the selection hold values of the old struct. To remove each of them is almost a new start of the editor. | the conversion pass (section 5.1) |

## 5. The parts that are new

### 5.1 The conversion pass

For a struct that changed, the agent writes a function in the new program. The function gets the fields of one old value by their names, and it
gives the new value.

1. The agent asks for the update. The system finds the old structs, as the check of plan C does.
2. A struct with live values and without a function refuses the update. The answer names the struct, the number of its values and the way to the
   first few.
3. The process makes a copy of itself as the backup, as an instance does before a request.
4. One search of the memory calls the function for each live old value, and puts the new value in the place of each reference to the old one.
5. When a function fails, the backup takes the place of the process. So the update takes effect completely, or not at all.

- **The system converts nothing by itself.** Decision 5 stays: the agent writes each function, and the agent asks for the update.
- **The process reads two layouts for the time of one update.** The description of the old struct stays until the pass ends. This is the only
  place where a process has two versions of one thing.
- **The search already moves values,** and it corrects each reference to them
  ([decision 92](../../documentation/design/architecture-decisions.md#92-a-search-moves-the-values-of-each-nearly-empty-page)). A value whose address C saw does not move
  ([decision 96](../../documentation/design/architecture-decisions.md#96-a-value-whose-address-c-saw-does-not-move)), so an old value of this kind refuses the update.
- **What it changes:** decision 51, and section 6 of the plan of the port, where the agent saves all data and makes it again.

The plan of the pass decides the rest: how a program names the function of a struct, a closure as an old value, a struct that is a key of a
`Dict`, and whether a field that did not change needs a line of the agent. Its design starts from the store: which thing holds the function, as
which part.

### 5.2 The copy of a live program

A copy of a process shares each page with it until one of them writes the page. Giulia uses this for a test, for a request and for the backup of
an instance. The same copy gives an agent three tools for a live program:

| Tool | What the agent does |
|---|---|
| a try | It applies an edit to a copy of the live program, with the data of now, and looks at the result. Then it applies the edit to the program itself. |
| the way back | The copy from before an update stays until the person accepts the update. It brings back the data too, which a move of a branch can not. |
| a question | It asks a copy with the code of a request, so the question changes nothing in the program. |

A copy with another program is also the answer to goal 4: two versions of a program run on the same data, and each one has only the pages that it
writes. For the simulation IDE, N copies of one simulation at one time run N versions of a model.

A copy does not own the window, and it keeps one thread. Section 10 of plan E says what each task does in a copy. The application gives the rest
(section 5.3).

### 5.3 What a live application gives

The system knows nothing about an application. Three duties make the examples possible, and each one is ordinary code of the application:

| Duty | Why |
|---|---|
| a loop that stays | An update passes only while no task is inside a changed function. So the loop that waits for an event is small, and an edit seldom changes it. |
| one function that makes the computed state again | After an update, a computed value can come from old code, and an old closure can stop the update. The agent calls this function, and the system does not. |
| one function that makes the outside again | The window, the watches of files and the connection to the agent do not go into a copy. A copy that takes the place of the program calls this function. |

For the editor, these duties belong to the plan of the port.

### 5.4 The run process

The run process is C code in [runtime/](../../runtime/), which no agent can change through the server. It has three parts:

| Part | Files | Lines | After this roadmap |
|---|---|---|---|
| the plain parts | `InstanceRun.c`, `Comparison.c`, `TracedRun.c`, `Print.c`, `ProgramRun.c`, `TestRun.c`, `FunctionRun.c` | 2,700 | Giulia |
| the memory and its search | `Machine.c` | 950 | C |
| the start and the client: the code file, the table, the stack, the limits, the signals, the command of an agent | the other files | 830 | C |

The owner chose this way of three (decision 4). The first way keeps all C code, as section 6 of the plan of the compiler says. The third way also
moves the memory. The search then must take no memory from itself, the compiler must check this, and a fault there breaks all data of a process. It
stays possible after stage 3, with a probe first.

The plain parts need reads and writes of raw memory in the language. Today `Ptr{UInt8}` is only an address for C. A new version of a plain part
takes effect in each new process.

### 5.5 The way back

Each version of each thing stays in the store, and a branch can move back. So a fault in new code has a way back, with three limits:

- **The data of a live program is not in the store.** The copy of section 5.2 brings it back.
- **A program that a faulty compiler stored stays.** Types and machine code are safe, because a check names its compiler
  ([decision 78](../../documentation/design/architecture-decisions.md#78-a-check-is-apart-from-its-program)). But the binder and the merge are parts of the compiler, and a
  fault in them stores a wrong program. The way back is the program before it, or a commit in git.
- **The start must not need the faulty version** (proposal 10).

Git holds the text of the program, and one binary: the seed. `giulia load` makes a store from the text.

## 6. The stages

The number of stages is fixed. A stage is done when its sentence *Done when* holds. Each stage names the plans that carry it.

- [ ] **Stage 1: one server, and no Julia.** The server in the language holds its limits and becomes the server of the agents. The tests of the
  compiler and of the server are programs of Giulia, and the Julia package goes away.
  *Plans:* step 6 of [the plan of the compiler](the-compiler-compiles-itself.md), steps 4 and 5 of
  [the plan of the holder](a-holder-keeps-the-program-of-a-branch.md), and steps 4 to 6 of [the system needs no Julia](the-system-needs-no-julia.md).
  *Done when* the proof of the last plan holds: a container without Julia clones, starts, and passes all tests.
- [ ] **Stage 2: the compiler in its own cycle.** The store is the source of the compiler, of the server and of the tools, and `giulia save` writes
  them for git. An agent changes the compiler with `giulia set`. The server takes a new compiler between two requests, and it can start with an older
  one.
  *Plans:* steps 7 and 8 of the plan of the compiler. Proposal 10 is new in it.
  *Done when* 8 agents change the compiler in 8 branches at the same time, a compiler with a fault can not become the server, and a server whose
  newest program fails at its start runs with the program before.
- [ ] **Stage 3: the plain parts of the run process.** Section 5.4.
  *Plans:* a new plan. It starts with a probe of the reads and writes of raw memory.
  *Done when* an agent changes the code of a request of an instance with `giulia set`, the next instance uses it, and `runtime/` holds only the
  memory, the start and the client.
- [ ] **Stage 4: a live program takes an update.** Tasks and threads, the check of the real values, the check of the stacks, the conversion pass,
  and a program that a person started as an instance of the server.
  *Plans:* step 5 of [plan C](the-program-gets-its-memory-back.md), steps 2, 5 and 6 of plan E, and a new plan for the pass and for the program
  that a person started.
  *Done when* a small program with a window and a background task takes three updates without a stop: a new function, a closure with other
  variables, and a changed struct with a conversion. A conversion that fails changes nothing.
- [ ] **Stage 5: the copy of a live program.** Section 5.2: the try, the way back and the question.
  *Plans:* a new plan. It builds on the backup of plan E.
  *Done when* an agent tries an edit on a copy of the program of stage 4, goes back to the copy after an update that gave a wrong result, and N
  copies of one program run N versions with only the memory of the pages that they write.
- [ ] **Stage 6: the editor is developed from within.** The three examples of section 1, in the live editor, with an agent that the editor
  reaches through ACP. Then the simulation IDE.
  *Plans:* the plan of the port, which needs the plans of the language: A, B, C, D, E and the macros.
  *Done when* each of the three examples runs in one session of the editor, and the session keeps its documents, its selection and its list for
  undo.

## 7. The order

| Stage | Needs |
|---|---|
| 1 | closures and dictionaries for the tests (plans B and C); the search and `try` for the reads in a holder (steps 2 and 3 of plan C) |
| 2 | stage 1; steps 2 to 7 of [the tools of an agent](the-tools-of-an-agent-are-functions.md) |
| 3 | stage 2. This is a choice and not a need: the first change of the run process then already goes through the server. |
| 4 | plans B, C and E as far as stage 4 names them; the instances, which only the server in the language has |
| 5 | stage 4 |
| 6 | stages 4 and 5; the plans of the language |

Stages 1 to 3 make the system its own program. Stages 4 to 6 make a live program change. The two lines need each other only where the table says
so, and different agents can work on them at the same time. The plans of the language keep the order of section 16 of
[plan B](a-call-selects-its-method-when-the-program-runs.md).

## 8. Not in this roadmap

- **Two program tables in one process** (proposal 7). `giulia compare-test-runs` keeps its two tables.
- **The memory and its search in Giulia** (decision 4).
- **A replacement of LLVM, SQLite or the C library** (proposal 8).
- **More uses of a copy:** a session that continues in a copy after a crash, the gestures of a session as a test of a new version, and the first
  call that differs between two live runs.
- **A task that continues in an old function** while new calls use the new one. Plan E rejected it.
- **Other systems.** Giulia runs on Linux with an x86-64 processor only.

## 9. Risks

- **A fault that hides.** A compiler with a fault can compile itself to equal bytes and pass its tests. After stage 1, stock Julia is only an
  optional check.
- **The pass writes many pages.** Each page with a reference to a converted value changes. So the backup of the pass can cost as much memory as
  these pages. The probe of the new plan measures it with the data of an editor.
- **A function of the agent is wrong, and it does not fail.** The pass then gives wrong data, and its backup ends with the pass. The way back of
  section 5.2 keeps the copy until the person accepts the update.
- **An application does not keep its duties.** Then each update is refused, and the answer says why. The examples then need a new start of the
  application.
- **The outside.** A copy can write a file again, or miss data that the program already read. Plan E has the rules, and they do not undo such
  work.
- **Raw memory in the language.** A read or a write of an address can break each promise of the language. Stage 3 must limit it to the plain parts.
