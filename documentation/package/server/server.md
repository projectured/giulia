# The server in the language

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [system-anatomy.md](../../design/system-anatomy.md), [compiler.md](../compiler/compiler.md)

The folder [server/](../../../server/) holds a server that is a program of the language: the files that [server/groups](../../../server/groups)
names, in `compiler/` and `server/`. It needs no Julia. This document says which processes it has, how a request goes through them, and what
each file does.

This is the server that agents use. The Julia package has a second one, which serves only the tests and the comparisons
([julia-package.md](../julia/julia-package.md)).

## The processes

```
                        giulia start <folder>
                                 │ loads the code of the server from the store, or from a seed
                                 ▼
 client ── socket ──>         server  ───────────── keeper: holds the store open, writes the log of SQLite into it
                              │    │
          a command of a      │    │  each other command
          branch              ▼    ▼
                 holder of the branch     a copy of the server ── one request
                    │  keeps the newest program in memory, and answers each read
                    ▼
               a copy of the holder ── one edit ──> copies for the machine code, one for each processor
                    │                           └─> a copy for the tests ──> giulia run-tests ──> a copy for each test
                    └─ an edit that wrote the new program is the next holder
```

| Process | What it does | File |
| --- | --- | --- |
| the server | waits for events, and gives each request to a holder or to a copy of itself. It keeps no program. | [Server.gl](../../../server/Server.gl), [Server.c](../../../runtime/Server.c) |
| the keeper | holds the store open while the server runs, so a request opens it in 0.1 ms | [Keeper.gl](../../../server/Keeper.gl) |
| a holder | keeps the newest program of one branch in memory, and answers the reads of the branch | [Holder.gl](../../../server/Holder.gl) |
| a request that is no such read | a copy of the server or of a holder. It opens the store, answers, and ends. | [Command.gl](../../../server/Command.gl) |
| a compile process | a copy of a request that takes functions from one list and compiles them | [Code.gl](../../../server/Code.gl) |
| a test process | a copy of a request that starts `giulia run-tests` | [AnswerList.gl](../../../server/AnswerList.gl) | the limit of an answer, and how its lists share the room ([decision 133](../../design/architecture-decisions.md#133-the-lists-of-an-answer-share-its-room)) |
| [TestRun.gl](../../../server/TestRun.gl) |
| an instance | `giulia run-instance`, with the variables of an agent | [Instance.gl](../../../server/Instance.gl), [instance.md](../runtime/instance.md) |

Each request that is no read of a holder has a process of its own
([decision 77](../../design/architecture-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store)). So a fault in a request,
or a request without an end, stops nothing else. When a read in a holder has a fault or its agent leaves, only this branch gets a new holder. The server sends the reason of the fault to the agent, also for a `SIGKILL` of the system. When
an agent does not wait for its answer, the server ends the process.

A process can end at each place of its work
([decision 137](../../design/architecture-decisions.md#137-a-process-of-a-holder-can-end-at-each-place)):

- **The agent gets one answer.** The process can have sent a part of its answer before its end, or all of it. So the server sends a zero byte before the fault, and
  the command `giulia` takes only the fault.
- **Each request has an end.** The server knows the end of each process from the system. When it fails at a step of its own work, for example because the system gives it no process, the agent
  gets the reason, and the server ends what belongs to the request (`UnwatchedWork` in [Server.gl](../../../server/Server.gl)). The output of the server for its errors can be a pipe that nobody reads: the
  server first ends the connection of the agent, and then it writes as much as the pipe takes at once.
- **An answer has an end.** The last byte of each answer is a line end. The server does not wait for an agent, so an agent that takes no bytes can lose the
  fault. The command then ends with `the server gave only a part of the answer` and the exit code 100.
- **An edit is in the store as a whole, or not at all.** The process writes it in one transaction before it sends its answer. So an edit can be in the store
  although its agent got a fault, and `show` tells which program the branch has.
- **A git that writes commits runs to its end.** Each other process of a request ends with the server. This one gets no signal, so it leaves no lock file
  ([git.md](git.md#a-move-and-its-commit)).
- **One process at most does a request.** A holder writes a mark into the file of the fault before it makes the copy for a request, and it tells the server the number of the
  copy after it. When the holder ends between the two, the server gives the agent the fault, and the copy ends its work without a watch.

## The server is a loop

[Server.c](../../../runtime/Server.c) goes on in the file `giulia` of the store when the store has its own server ([seed.md](seed.md#the-program-giulia-of-a-store)), and loads the machine code of the server. It calls `make_state` one time and then `advance` again and again. Each
call of `advance` waits for one event with `epoll`.

`make_state` does this work in this order:

1. It takes a limit of at most 16,384 open files, because an event has 14 bits for the number of a file, and opens [the LLVM that made its code](seed.md#the-version-of-llvm) with `RTLD_GLOBAL`, so each copy shares the library.
2. It takes the lock file `lock` of the folder. When another server has the store open, it ends with a message that says so.
3. It copies its own program to the file `giulia` of the folder, through `giulia.new`, when the folder has another one.
4. It makes the store ready ([OpenProgram.gl](../../../server/OpenProgram.gl)), and it does the rounds of a first start of a clone ([seed.md](seed.md)). Then it removes the variables of the start from its environment, because a program that it runs gets this environment. It writes a warning when the server needs another version of `giulia`.
5. It starts the keeper, opens the socket file `socket`, and deletes the socket files of old instances.
6. It prints `The server is ready. Its command is …`.

The server itself keeps only the numbers of some files in its state, and the table of its holders in a file in memory. It gives the files of a
request to `epoll`, which gives them back with the event. The run process starts the memory of the server again at each event, so nothing else
lives from one event to the next.

## A holder

A holder is a copy of the server that keeps the newest program of a branch in memory
([decision 94](../../design/architecture-decisions.md#94-a-holder-keeps-the-newest-program-of-a-branch)). A request of the branch then starts from
this program, and reads from the store only what the holder does not have.

- **The way of a request.** The server reads the command and the branch of a request with `MSG_PEEK`, and gives the connection to the holder of the
  branch through a socket pair with `SCM_RIGHTS`. The holder answers `show`, `uses`, `list`, `compare` and `save` itself, one after the other. For each
  other request it makes a copy with `clone(CLONE_PARENT)`, so the server is the parent of the copy and watches it as each request.
- **A read in the holder.** What the read brings into the memory stays for the next one. After a refused read the holder goes on. After a fault in a
  read, a copy of the holder ends with the fault, so the agent gets the usual answer, and the holder reads its program again. When the agent leaves,
  the server ends the holder with the signal 9, and the next request makes a new one.
- **A holder waits for no agent.** A copy answers a read whose arguments did not come with its first 1,056 bytes. And a copy sends the rest of an
  answer when the agent takes no byte for 100 ms.
- **`test`, `explain` and `profile` run in a copy,** because they run code of the program, which can take long.
- **Which commands go to a holder.** `show`, `test`, `uses`, `list`, `compare`, `explain`, `profile`, `save`, each edit, `start`, `merge` for its target, and
  `evaluate`, `copy-instance`, `update` and `exchange-instances` for the branch of their instance, which is the copy for `exchange-instances`. `branch` goes to the holder of the source of
  the new branch, when the source has one, and `delete-branch` to the holder of its branch, when it has one. Each other command goes to a copy of the server: `run`,
  `load`, `collect`, `forget`, `stop`, `instances`, `write-seed` and `build`.
- **After an edit.** The copy of an edit that wrote the new program of its branch makes a copy of itself as the next holder, and the server ends the
  old one. First the copy takes the written program as the one in the store (`keep_written_parts!` in
  [StoreWrite.gl](../../../server/StoreWrite.gl)), because the answer of the edit reads the program before the edit.
  The tests of the edit run before this. When another request deleted or moved the branch in this time, the copy makes no next holder.
- **After the plan of a `test`.** The copy of a `test` request makes the plan of the tests, and then a copy of itself as the next holder, before a test runs (`keep_planned_answers!` in
  [Holder.gl](../../../server/Holder.gl)). So the answers of the compiler that the plan needs stay, and the next request for the same tests computes none of them again. The program is the same, so
  the server takes this holder only in the place of the one that made the copy: of two such requests at the same time, the first one keeps its answers, and an edit that ended before it wins.
  The copy searches for free memory first. It makes no next holder when it is then larger than `GIULIA_HOLDER_MEMORY`, or when the plan gave fewer than 1,000 new answers.
- **The warnings after an edit.** The answer to an edit lists all warnings of the program, and most of their functions did not change. So the next holder keeps the shown text of each of these
  definitions with the line of each of its nodes (`lines` of `SavedText` in [Thing.gl](../../../compiler/Thing.gl)), and an edit reads only a text that is new. It also reads only the warnings from the
  answer about a function, and not its code (`read_function_warnings` in [Checker.gl](../../../compiler/Checker.gl)).
- **A new branch.** The copy that made a branch of the program of its holder makes a copy of itself as the first holder of the new branch (`answer_branch` in
  [BranchAnswer.gl](../../../server/BranchAnswer.gl)). So the first request of the branch reads nothing again, and has the answers that only the memory of the source has. The holder of the
  source stays, and both share the memory that none of them writes. A holder that still has the name of the new branch is from a deleted branch, so the server ends it. When the source has no holder, or another program than its holder, the first request of the new branch starts a holder.
- **A holder keeps no connection to the store.** It closes its connection after it read its program. Each copy connects again. A copy takes the
  program of its holder only when the branch still has it with its newest check, and no `collect` changed the store since. Else it reads from the
  store, and the server ends the holder. For a read, the holder takes the newest program itself, and stays.
- **Its memory.** A holder searches for free memory when no request came for 100 ms, no copy of it runs, and the requests took 64 MB since the last
  search. The next holder of an edit also searches before its first request, when it has 128 MB more than after the last search. The holder before it
  and the process of the edit share its memory, so it first waits up to 1 s for the end of each one. The agent has its answer then. Before the search the
  holder drops the texts of the answers that no question names, and after it the holder gives its free pages back to the system.
- **What can not run.** The program in the memory keeps the functions that can not run because of an error, with the error that stops each one. The next request of the branch uses them again, until an answer of the
  compiler changes ([decision 254](../../design/architecture-decisions.md#254-the-memory-of-a-program-keeps-the-functions-that-can-not-run)).
- **How many.** A holder ends after 10 minutes without a request. The holder that waited longest ends when a new one would be one more than 8. A holder without a request ends before each other one,
  and that of a new branch does not begin when each of the 8 had a request. Then the first request of the branch starts a holder.
  A branch with a name longer than 200 bytes gets no holder.

## A request

- **The store.** The process of a request opens the store, and reads a thing or a question the first time that the compiler asks for it
  ([StoredThing.gl](../../../server/StoredThing.gl), [StoredQuestion.gl](../../../server/StoredQuestion.gl)). [store.md](store.md) has the tables.
- **An edit** writes its program, the check of the program and the move of the branch in one transaction
  ([StoreWrite.gl](../../../server/StoreWrite.gl)). When another agent moved the branch first, the request merges its edit into the new program and
  writes again.
- **A request reads its programs in one state of the store.** A `collect` can end at each moment of a request. It changes the lines of the programs that stay, and it deletes records. The memory
  of a program can not read a state after it: a thing that the memory did not read before would look as if the program did not have it. So a request holds one transaction open for its reads, from
  its first read on ([decision 230](../../design/architecture-decisions.md#230-a-request-keeps-its-state-of-the-store-and-writes-code-and-results-beside-it)).
- **A request writes machine code and results beside its state.** The tables `texts`, `slots`, `code`, `code_file`, `runs`, `results` and `libraries` belong to no program. The connection
  of the request writes them and keeps its state, while no other connection wrote after this state began. Else a second connection of the process writes them, and from then on it reads them too
  (`start_shared_writing!`, `end_shared_writing!` and `prepare_shared_query!` in [Store.gl](../../../server/Store.gl)). So the request sees the code that it made, and the places of the blocks come from
  the newest code file.
- **Three things give a request a newer state:** a write of a program or of a check, `take_newest_state!`, and a copy of the process, which opens a connection of its own. Then the request asks
  whether the memory of its program can read this state (`is_program_current` in [OpenProgram.gl](../../../server/OpenProgram.gl)). A write asks in its transaction, and begins again. The process of the tests, the
  print for a commit in git and `explain` open the program again.
- **The answer of an edit** is made in two parts ([EditAnswer.gl](../../../server/EditAnswer.gl)). `start_change_answer` says what changed and what is wrong now,
  before the end of the transaction. So a fault in it changes nothing. It looks for the callers of each changed method. The callers of many methods with one name read the same questions about this
  name, so the search goes over them once for each name, and writes down what each one calls ([decision 320](../../design/architecture-decisions.md#320-the-search-for-callers-goes-over-the-readers-of-a-name-once)). `ReachedLists` in
  [Query.gl](../../../compiler/Query.gl) has the callers of now, and `OldReachedLists` in [ShowAnswer.gl](../../../server/ShowAnswer.gl) those from before the edit. `end_change_answer` runs the tests after the transaction, because a process of its own
  reads the program from the store. This process also counts the tests of each open use that the change leaves behind. `merge` works in the same way. `merge` and `load` make the answer before their transaction when the branch only moves
  to a program that the store has.
- **A check names its compiler.** A request that opens a program with another compiler checks it again
  ([decision 78](../../design/architecture-decisions.md#78-a-check-is-apart-from-its-program)). The new check has only the answers that this
  request brings into the memory. So each thing brings its inputs: its name, its source, and for a method the list of the methods of its name.
  A method of a type has no thing of a function name, and without this step a later call of the type would read an empty list.
- **The libraries of C.** When a request opens a program, it compares the version of each library with the file of now. A new version gives the
  program a check of its own ([Library.gl](../../../server/Library.gl)).
- **The machine code.** A request that needs machine code makes a copy of itself for each processor. The copies share one list of the functions, with the
  longest text first, and each copy takes the next function when it is ready
  ([decision 258](../../design/architecture-decisions.md#258-the-compile-processes-take-their-work-from-one-list)). The blocks go into the code file behind the last one, in the order of the request ([Code.gl](../../../server/Code.gl), [Llvm.gl](../../../server/Llvm.gl),
  [CodeBlock.gl](../../../server/CodeBlock.gl), [CallTable.gl](../../../server/CallTable.gl), [FrameSizes.gl](../../../server/FrameSizes.gl)).
- **The memory of a request with copies.** A request that waits for its copies does no search for free memory. So a request with 128 MB or more of garbage and free pages searches and gives them
  back before it makes the copies for the machine code or for the tests (`prepare_copies` in [Holder.gl](../../../server/Holder.gl)). The living values of a large program do not count, so a small request does no search. A copy compiles each function in an arena of its own, so the garbage of a function
  ends with the function.
- **The late code of the tests.** With the variable [`GIULIA_LATE_CODE`](#the-variables-of-the-environment), a request makes only the data before the tests, and a test waits for a function at its first call
  ([runtime.md](../runtime/runtime.md#the-late-code-of-a-test), [decision 309](../../design/architecture-decisions.md#309-a-test-can-wait-for-the-machine-code-of-a-function-and-set-names-only-a-missing-function-that-a-test-calls)). The request makes the compile processes before the run process. Each one
  takes the next function that a test called, and writes its block into a file in memory. The request waits for the end of all these processes with one call of `poll`. When a compile process ends in a function, the request says that nobody can make this function, and starts another process. After the
  last test, it writes the blocks into the code file, in its own order ([LateCode.gl](../../../server/LateCode.gl)).
- **A function without machine code.** When LLVM refuses the code of a function, or the process of a copy ends in it, the copy ends. It wrote the place of
  each function before it compiled it, so the request knows the function with the fault. A new copy continues with the list. The good blocks stay in the store. A test that reaches the function is in `blocked`, the
  other tests run, and the first field of the answer about the tests is `error` with the name of the function. When the tests reach the function only together and none of them reaches it alone, they run
  in two halves (`run_halves!` in [TestRun.gl](../../../server/TestRun.gl)), and no test is in `blocked`. Each other request that needs the function ends with this fault
  ([decision 210](../../design/architecture-decisions.md#210-one-function-without-machine-code-takes-the-result-only-from-the-tests-that-reach-it)).
- **The tests.** A copy of the request runs the tests with `giulia run-tests`, so a fault in the run ends only the copy, and the answer of the edit
  says why under `tests`. The request itself finds which tests must run and what they reach, before it makes the copy (`keep_test_plan!`), and which own methods for properties
  the types have that the run can make (`ask_run_names!`), because the names of their fields depend on them. The answers of the compiler for this stay
  in the next holder, and the next edit answers only what it changed. The store has one list of the possible tests of all branches, and the search records no answer about a test that
  the program does not have. After a fault in this search, the copy and each later request read the program from the store again, so
  the edit and its answer hold. For another safety level, the copy makes the search. A result of a test that passed, that failed or that an error of the program stopped holds for the answers `ASK_CODE` of the functions that ran, and for the answers of the machine to [the questions about files](../runtime/runtime.md#the-inputs-of-a-test) that
  the test asked. Each request asks such a question at most one time, in the folder of its agent. With `--again`, the copy runs
  also the tests with a kept result, and with `--again-outside` only those whose kept result can be old. It reads the old outcome of each one before the run. Then one transaction deletes each old result that holds in the program and
  writes the new ones ([TestRun.gl](../../../server/TestRun.gl)).

## The commands that need more than one request

| Command | How it works | File |
| --- | --- | --- |
| `uses`, `list`, `compare` | read the things of the programs from the store | [QueryAnswer.gl](../../../server/QueryAnswer.gl) |
| `versions`, `show --version` | follow the versions of a definition through the origins of its programs; merge an older version into the program of the branch, only in the memory of the request ([store.md](store.md#the-versions-of-the-definitions)) | [VersionAnswer.gl](../../../server/VersionAnswer.gl) |
| `merge` | reads the programs behind both branches with one query of SQLite, finds the last common programs of each definition, and merges the things that changed since them. With `--only`, it merges the things of the named definitions, and with `--known` those that both programs have. The answer of these two says what they left out. | [MergeAnswer.gl](../../../server/MergeAnswer.gl), [MergeReport.gl](../../../server/MergeReport.gl), [OriginGraph.gl](../../../server/OriginGraph.gl) |
| `run` | The request stays with its client. It waits with `poll` for the client and for a change of the file `news`, and sends each new program of the branch. A request that adds or moves a branch writes one byte into `news` after its commit. A copy of the request makes each message, so a fault in it gives a refused line, and the program runs on. A run holds a shared lock of a file for its branch in `runs/`, so `delete-branch` refuses while a program runs with the branch ([decision 79](../../design/architecture-decisions.md#79-a-program-that-runs-learns-of-a-new-program-from-a-file)). | [ProgramRun.gl](../../../server/ProgramRun.gl) |
| `explain` | makes the traced code of the functions that changed, and runs `giulia compare-test-runs` | [Explanation.gl](../../../server/Explanation.gl) |
| `profile` | compiles what the function reaches, runs `giulia run-profile`, and gives the lists of the calls their names | [Profile.gl](../../../server/Profile.gl) |
| `explain --facts` | reads the summary of each method that the name gives, and follows the cause of a fact through the summaries of the called methods | [FactsAnswer.gl](../../../server/FactsAnswer.gl) |
| `start`, `evaluate`, `update` | A copy of the holder starts `giulia run-instance` with `CLONE_PARENT`, so the server is its parent. The server keeps a row of the instance in the table of the holders, which does not count in their number. The instance runs a merge of the program of its branch with the branch `tools`, which the store keeps as a program on no branch: `start` and `update` find it or store it, and the first request of `start` sets the variable `program`. `evaluate` asks the instance for the types of its variables, compiles the request with the program of the instance, and sends the code on the same connection. During the code, the copy answers the questions of the tools: a read in a copy of itself, and an edit in its memory (`RequestEdit` in [OpenProgram.gl](../../../server/OpenProgram.gl)), which each later read of the request sees. When the code ended well, the copy stores the edit as `set` does, with `store_edit!` of [EditAnswer.gl](../../../server/EditAnswer.gl), and tells the instance to keep or to drop its new variables ([instance.md](../runtime/instance.md#code-that-reads-and-changes-the-program)). | [Instance.gl](../../../server/Instance.gl), [Tools.gl](../../../server/Tools.gl) |
| `save` | reads the folder, and writes only the files that changed. A lock of the file `saves` in the store lets one save at a time write. | [SaveAnswer.gl](../../../server/SaveAnswer.gl) |
| `branch-settings`, `branches` | write and read the settings of a branch: `git` ([git.md](git.md#a-git-branch-that-follows)) and `tests` ([below](#a-branch-whose-tests-must-pass)). `branches` also counts the kept results of the tests, and runs none. It reads the tests that an error stops from the store ([store.md](store.md#the-tests-that-an-error-stops)). | [BranchSetting.gl](../../../server/BranchSetting.gl) |
| `load` | runs `git rev-parse` and `git rev-list`, and reads the objects through one process of `git cat-file --batch`. Each new commit gets its program in a copy of the request, in a transaction of its own. So the memory of the commit goes back at the end of the copy. | [LoadAnswer.gl](../../../server/LoadAnswer.gl) |
| `collect` | deletes what no branch needs, and writes a new code file when the old one has unused bytes and no instance lives | [Collect.gl](../../../server/Collect.gl), [store.md](store.md#what-collect-deletes) |
| `write-seed`, `build` | write the code of a server, or of one function with all that it reaches, into files | [Seed.gl](../../../server/Seed.gl), [Build.gl](../../../server/Build.gl) |
| `explain-fault` | gives the names of the calls that waited when an executable ended with a fault | [FaultPlace.gl](../../../server/FaultPlace.gl) |

## A branch whose tests must pass

A branch can have the setting `tests` ([decision 178](../../design/architecture-decisions.md#178-a-branch-says-what-its-tests-must-show-and-a-program-is-a-candidate-until-then)).
Then a request that would move the branch runs the tests first:

```
$ giulia branch-settings main tests=no-worse
{"branch": "main", "program": 12, "settings": {"tests": "no-worse"}}
$ giulia merge agent-a main
{"program": 12, "refused": {"setting": "tests=no-worse", "tests": ["test_wrap()"], "errors_in": []}, "changes": […], …, "tests": {"passed": 30, "problems": [{"test": "test_wrap()", …}], …}}
```

| Value | The branch gets the new program when |
| --- | --- |
| `no-worse` | each test that does not pass, and each definition with an error, is one that did not pass or had an error in the program before |
| `all-pass` | each test passes, and no definition has an error |

A test that has no result because the server could not make some machine code breaks both settings, because nobody knows its outcome.

| Step | What the request does |
| --- | --- |
| 1 | takes the lock of the branch, as for [a git branch that follows](git.md#a-move-and-its-commit), and deletes each candidate that a crash left |
| 2 | makes the edit in the newest program. One transaction writes the new program and its row in `kept`. The program is now a candidate: no branch has it, and `collect` keeps it. |
| 3 | runs the tests of the candidate in the process of the tests. With `no-worse`, this process runs each test that does not pass also in the program before. |
| 4 | moves the branch, deletes the row, and adds the commit for git to its list, in one transaction. When the setting does not hold, only the row goes away. |
| 5 | makes the commits, gives the lock free, and answers |

- **A move is each change of the branch:** `set`, `delete`, `bind`, `rename`, `move`, `merge`, `load`, and an edit by the code of an instance. The instance waits for the tests. When the
  setting does not hold, its variables also stay as they were.
- **The other requests see the program before,** also a program that runs with the branch. The other requests that move this branch wait for the end of the tests.
- **A refused edit changes nothing** that a command shows. `program` in the answer is the program that the branch keeps, and the exit code is 1.
- **A request that began before the setting came** finds the setting in the transaction of step 2. It cancels, takes the lock, and begins again.
- **When `delete-branch` takes the branch away during the tests,** the request is refused.

The answer of a move has more fields with the setting:

| Field | What it has |
| --- | --- |
| `refused` | the setting that does not hold, and the tests and the definitions with an error that are the reason |
| `failed_before` | the tests that pass neither in the program before nor in the new one; only with `no-worse` |
| `errors_before` | the definitions with an error in both programs; only with `no-worse` |
| `removed_tests` | the tests that only the program before has. A rename that takes `test_` away removes a test too. |

The text of a commit in git has `failed_before` and `removed_tests` too, in the lines `failed before:` and `removed tests:`.

## The facts of a method

`giulia explain <branch> <method> --facts` gives the facts that the compiler has about a method
([decision 120](../../design/architecture-decisions.md#120-a-fact-of-a-method-is-yes-no-or-unknown-and-its-summary-names-the-step-of-the-method-that-is-the-cause)).
The name can be a method, such as `'add(Vector{Int}, Int)'`, a function, which gives each of its methods, or a struct, which gives the methods that
make it. The methods have the order of the text. The codes of a method and the names in a fact have the order of their names, so two stores with the same text give the same answer. A method with type parameters has an entry for each code that a run can reach now: `pass(Any) where {String}` when a call gives it a text, and `pass(Any) where {*}`, the
[general code](../compiler/machine-code.md), when a call selects the method while the program runs. A fact has the value `yes`, `no` or `unknown`:

| Fact | What a `yes` says |
| --- | --- |
| `!writes` | The method changes no object of its arguments and of the scoped values, and not the memory of the run. With a `no`, `changes` has what the method can change: the name of an argument for the object of the argument, `the parts of` with the name for the objects that the argument holds, `an object of a scoped value`, and `the memory of the run` when the method reaches `GC.gc`, `fix_address!`, `free_address!`, `unsafe_store!`, `objectid` of a value that can change, a read of a file, or a start, a wait or a `notify` of a task. `fields` has each field that the method can change in these objects, as `Counter.total`. An assignment to a field gives a field. A write of an array gives none: an assignment to an element, `push!`, `pop!`, `popfirst!`, and a C function without the pure declaration, which can change each array that it gets. Where the compiler can not say and the method declares `!writes` or `writes`, the fact has the declared changes and `"from": "the declaration"`. A declared field can be in each object that the method reaches, so `changes` then has each argument that holds an object, and `an object of a scoped value` when the program has a scoped value with an object that can change. |
| `!outside_effect` | The method has no effect outside of the program: it reaches no C function without the pure declaration, no `unsafe_store!`, no `print`, and no `call_system` that changes files, as `mkdir` and `write` do, or that reaches the outside, as a read of the environment. A read of a file is no such effect. A test without a `declares` can print and change its own files, and its fact is then a `no` too. A call that shows an effect makes the fact a `no`, also when nothing more is known about the method. Where the compiler can not say and the method has a `declares`, the value is that of the declaration. The fact then has `"from": "the declaration"`, and its `cause` says why the compiler can not find the value. |
| `ends` | A run of the method ends. A fault ends the run too. The compiler gives `yes` or `unknown`, and never `no`. The fact is `unknown` when the method has a `while` without a measure, a `for` over an array whose body can change the array, or a C function without the pure declaration, which can wait for the outside. It is also `unknown` when the method waits for another task, when it calls a method that is not known to end, also in a condition, and when it is in a cycle of calls that the measures and the depths do not cut. A method of a cycle of calls that they cut has `yes` with `"from": "the declarations of the cycle of calls"`, and its `cause` is its call of a method of the cycle. A method that ends by the measure of a `while` has `yes` with `"from": "the measure of a loop"`, and its `cause` is this `while`. A `for` over a range ends. The body of a `for` can change its array when it writes an array that can be the same one: both are arrays that the method made, or both come from outside of the method. So `add_all!(target, items)`, which pushes each element of `items` into `target`, is `unknown`: a caller can give one array two times. |
| `same_result` | The method gives the same result each time: its result and what it changes in its arguments depend only on the values of the arguments. The fact is `no` when the method reaches a C function without the pure declaration, a function for the memory of C such as `unsafe_load`, a `print`, a function for files, `objectid` of a value that can change, which gives a number of the run, a read of the value of a `WeakRef`, which a search for free memory can make empty, or a function of the tasks, whose result depends on the other tasks. So a method with this `yes` has the `yes` of `!outside_effect` too. Where the compiler can not say, `same_result` in a `declares` gives both facts a `yes`, and `outside_effect` gives both a `no`, each with `"from": "the declaration"`. |
| `!throws` | No exception leaves the method. The compiler gives `yes` or `unknown`, and never `no`. With an `unknown`, `types` has the types of the exceptions that can leave the method, and `Any` when nothing is known. A wait for a task gives `Any`, and the exceptions of a task that the method only starts do not leave the method. The exceptions of the `requires` and of the measure of the method are the fault of its caller, so `types` of the caller has them. A full stack is no part of the fact. Where the compiler finds a type that the declaration does not have, `!throws` in a `declares` gives a `yes`, and `throws` gives a `no` with its types, each with `"from": "the declaration"`. |
| `exact_types` | No step of the method, and none of what it calls, has a cost that depends on a type that only the run knows. The fact is `no` when the method has a call that selects its method when the program runs, a value that gets a box, a `===` of two values of open types, an `objectid` of a value whose type is open, a `typeof` of a value that can be a tuple whose type only the run knows, or a `hasmethod` that asks the run. A throw is no such step, and neither is a `with` whose scoped values have exact types. |
| `!makes` | A call that comes back makes no value in the memory of the program. The first step that makes one is the cause of a `no`: an array, a struct that can change, `copy`, `push!`, which can grow the array, a text, a symbol, a value that gets a box because its place has an open type, the box of a variable that a closure shares, a tuple with parts of more than one type whose part the run chooses, a `catch`, which gets an exception, a task, or a wait, while which other tasks can make values. A value that only an exception needs, such as that of a `throw`, is no such step. Where the compiler can not say, `!makes` in a `declares` gives a `yes` with `"from": "the declaration"`. A caller of such a method has a `yes` with `"from": "a promise in what the method calls"`, and its `cause` leads to this method. |
| `keeps_nothing` | After a call that comes back, nothing new holds an object of an argument. With a `no`, `keeps` says who keeps what: `groups keeps group`, `the result keeps the parts of page`, `C keeps bytes`, or `a task keeps job`. A task keeps its function, the objects of the scoped values, the value of a `schedule` or a `notify`, and a task that waits for it, and the line of the tasks that can run keeps each task in it. An exception that leaves the call can hold each object of the arguments, and the fact says nothing about it. An object of a scoped value is no argument: the fact of the method with the `with` says who keeps it. |
| `fresh_result` | After a call that comes back, each object that the result gives is new, and nothing else refers to it, so the caller can free it. A result that is no object, such as an `Int` or `nothing`, is a `yes` too. A tuple and a struct that can not change stand for their parts. What an object of the result holds is no part of the fact: `keeps_nothing` says it. The fact is `no` when the result can be an argument, a part of an argument, or a written text, and when an argument, C, a task, or another object of the result can hold it after the call. It is `unknown` when the compiler can not tell two values of the method apart, as in a list of nodes, where each node holds the one before, and when nothing is known about a called method or after a wait for another task. No declaration gives this fact, because a wrong one would break the memory. |

`call_depth` is a number and no `yes`: the most calls of methods that can wait on one stack inside a call of the method, with this call. A method that calls no other one has 1. Its `cause` is the way of the calls
that goes deepest. A call in a condition or in a measure counts, and so does the check of the condition of a struct, also where a run leaves it out. The function of a new task does not count, because a task has a
stack of its own. A C function does not count either, because it is no method. The value is `unknown` when the method reaches a cycle of calls that no declared depth cuts, a call that selects its method when the
program runs, or a call of a value whose code the run finds. The `cause` is then the way to this call. The compiler computes the number for the answer, and keeps it nowhere ([Bound.gl](../../../compiler/Bound.gl)).

A `declares(ends(depth = 50))` gives a cycle of calls a number, and a measure gives none. When the methods with a depth cut each cycle of calls among the methods of a cycle, `n` is the sum of their depths, and `p` is the
longest way through the other methods. Then at most `n + n * p` calls of the cycle can wait inside a call of a method with a depth, and the way that starts at another method of the cycle comes before them. The depth of the
methods that the cycle calls comes after them. Such a number has `"from": "the declarations of the cycle of calls"`, and that of a caller has `"from": "a promise in what the method calls"`. The way in `cause` ends at the cycle.

`made_bytes` is a number too: the most bytes that a call which comes back can take for its values, also when it frees them before its end. It is 0 when `!makes` is a `yes`. An object has 8 bytes and those of its
fields, an array has 48 bytes and those of its elements, and each size goes up to a multiple of 8. Both sides of an `if` count, so a call can make less. The value is `unknown`, with a `cause`, in these places:

- a step whose bytes depend on a value: `copy`, `push!`, a text, `Vector{Int}(undef, count)`, a `with`, a task, a tuple whose parts only the run knows;
- a step or a call in a loop that makes a value;
- a cycle of calls that makes a value, a call that selects its method when the program runs, and a call of a value whose code the run finds.

A `declares(makes(bytes = 1000))` gives such a method a number, also in a cycle of calls. The fact then has `"from": "the declaration"`, and that of a caller has `"from": "a promise in what the method calls"`. Where the
compiler finds a smaller number itself, this one counts. An expression of the arguments, as in `declares(makes(bytes = 8 * length(items) + 48))`, gives a caller no number: the `cause` of the caller names this declaration.

A `no` and an `unknown` have a `cause`: the steps from the method down to the method whose own code is the cause. Each step has its method, its
line in the text of the method that `show` prints, and what it does. A step in code that the compiler makes, such as the code for a call without
keywords, has no line. The answer is one line of JSON, and this example shows it in more lines:

```
$ giulia explain main add_two --facts
{"methods": [{"method": "add_two(Vector{Int}, Vector{Int})", "facts": {
  "!writes": {"value": "no", "changes": ["values"], "cause": [
    {"method": "add_two(Vector{Int}, Vector{Int})", "line": 3, "step": "calls add(Vector{Int}, Int)"},
    {"method": "add(Vector{Int}, Int)", "line": 3, "step": "`push!` changes a value"}]},
  "!outside_effect": {"value": "yes"},
  "ends": {"value": "yes"},
  "same_result": {"value": "yes"},
  "!throws": {"value": "yes"},
  "exact_types": {"value": "yes"},
  "!makes": {"value": "no", "cause": [
    {"method": "add_two(Vector{Int}, Vector{Int})", "line": 3, "step": "calls add(Vector{Int}, Int)"},
    {"method": "add(Vector{Int}, Int)", "line": 3, "step": "makes a value of the type `Vector{Int}`"}]},
  "keeps_nothing": {"value": "yes"},
  "fresh_result": {"value": "yes"},
  "call_depth": {"value": 2, "cause": [
    {"method": "add_two(Vector{Int}, Vector{Int})", "line": 3, "step": "calls add(Vector{Int}, Int)"}]},
  "made_bytes": {"value": "unknown", "cause": [
    {"method": "add_two(Vector{Int}, Vector{Int})", "line": 3, "step": "calls add(Vector{Int}, Int)"},
    {"method": "add(Vector{Int}, Int)", "line": 3, "step": "makes a value of the type `Vector{Int}`, and the compiler does not know how many bytes"}]}}}]}
```

Nothing is known about a method with an error, about a method that the compiler can not check because another definition has an error, and about
a method that calls one of them. The last step of the cause says which one. The summary of a method names only the first step of the method
itself that made a fact so. The server follows the calls from one summary to the next one (`find_cause_parts!`), and a method that it saw already ends
the way. The parts of this way come from the compiler (`list_cause_parts` in [Cause.gl](../../../compiler/Cause.gl)), because an error of a `keeps` has them too.
For `ends`, a call of a method of the same cycle of calls is the cause itself, so the way ends there: "calls step(Vector{Int}, Int),
which is in the same cycle of calls".

A `yes` can rest on a promise in what the method calls: on a `declares`, or on the measure of a loop. The fact then has `"from": "a promise in what the method calls"`, and its `cause` is
the way to this promise. No `keeps` accepts such a `yes`. The facts of a method that keeps a set are those of its own steps, also when it breaks the set. Its callers read each word of the
set as a `yes` ([decision 154](../../design/architecture-decisions.md#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)).

### The steps that can break the condition of a struct

A struct can have a condition, as `maintains(List, list -> list.count <= length(list.items))`. For such a struct, `explain --facts` also gives `conditions`: the condition,
and each step of a method that can break it, with its method and its line. A method that has such a step gives the same steps in `can_break`, with the condition of each one.
This example shows the answer in more lines, and without the facts of `add!`:

```
$ giulia explain main List --facts
{"conditions": [{"condition": "maintains(List)", "can_break": [
  {"method": "make_list()", "line": 2, "step": "makes a value of the type List"},
  {"method": "add!(List, Int)", "line": 2, "step": "`push!` changes an array of List"},
  {"method": "add!(List, Int)", "line": 3, "step": "an assignment changes a value of the type List"},
  {"method": "clear_list!(List)", "line": 3, "step": "gives an array of List to clear!(Vector{Int})"}]}], "methods": []}
$ giulia explain main add! --facts
{"methods": [{"method": "add!(List, Int)", "facts": {…}, "can_break": [
  {"condition": "maintains(List)", "line": 2, "step": "`push!` changes an array of List"},
  {"condition": "maintains(List)", "line": 3, "step": "an assignment changes a value of the type List"}]}]}
```

Four steps can break a condition:

- **A call that makes a value of the struct:** `List(items, 0)`, or `new(items, 0)` in an inner method. A `new` that [leaves a field empty](../compiler/language.md#a-field-without-a-value) is such a step too.
- **An assignment to a field that the condition reads.** An assignment to another field can not break it.
- **A change of an array that the method read out of the value:** `push!(list.items, 1)`, or the same through a variable, as after `items = list.items`. An array in an array and an
  array of a struct that can not change belong to the value too.
- **A call that gets such an array and can change it.** The summary of the called method says whether it can. The called method itself has no such step, because it does not know the list.

For a struct with type parameters, the answer has `maintains(Box)`, or one entry for each type that has a condition of its own, as `maintains(Box{Int})`. A method with type parameters has its steps in each code
that a run can reach, as `add!(Box, Any) where {Int}`.

The compiler does not follow an array that another method gives as its result, nor an array that a tuple, a closure or another struct holds. So the list of the steps can miss one that
goes through such a value. The facts of a method count the condition: a method with such a step calls the condition, and `!throws` has a `ConditionError` in its `types`. A run at the
safety level 2 checks the values of these steps ([language.md](../compiler/language.md#the-check-of-the-condition-of-a-struct)).

## The keeper

The keeper is a copy of the server that holds the store open. It waits for a change of the log of SQLite, `store.sqlite-wal`. Then it waits 10 s
and brings the log into the database. A loss of power can take the changes of this time away. When the keeper ends, the requests go on, and the
last process that closes the store brings the log into the database.

**The size of the log.** SQLite starts the log again when a write finds all of it in the database. While edits come without a pause, there is always
a newer one. So from 64 MB on, the keeper does not wait for the end of the 10 s. It brings the log into the database, then keeps the writers out for the
few pages that came meanwhile, and makes the log empty. A request that reads an old state still needs the log, for example while its tests run. The keeper
waits for it at most 0.1 s, so no edit waits for a long test. It tries again when the log has 64 MB more, so the log can grow as long as such a request
runs.

At the start of the server, a copy of the keeper makes the commits that wait for each git branch ([git.md](git.md#a-move-and-its-commit)), and then ends.

## The variables of the environment

| Variable | Default | What it does |
| --- | --- | --- |
| `GIULIA_HOLDERS` | 8 | the largest number of holders; 0 gives no holders, and then no instance can start |
| `GIULIA_HOLDER_PAUSE` | 600 | the seconds without a request after which a holder ends |
| `GIULIA_HOLDER_MEMORY` | 2048 | the megabytes that a holder can have when it takes the answers of a `test` request; with 0 none does. The holder after an edit has no such limit. |
| `GIULIA_INSTANCE_PAUSE` | 3600 | the seconds without a request after which an instance ends; a copy of an instance has no such pause |
| `GIULIA_SEARCH_RESERVE` | 8192 | the megabytes of memory that must be free, so that a request searches for free memory late ([memory.md](../runtime/memory.md#when-a-search-starts)). 0 is always, also when the memory is not enough. |
| `GIULIA_COPY_RESERVE` | 0 | the megabytes of free memory that a new copy of an instance must leave to the machine |
| `GIULIA_LLVM` | the LLVM that made the code of the server or of the program ([seed.md](seed.md#the-version-of-llvm)), else the newest one of the system, version 20 to 23 | the path of the library of LLVM |
| `GIULIA_SETTINGS` | none | the settings of the compiler, such as `copy limit=0` ([questions.md](../compiler/questions.md#the-settings-of-the-compiler)) |
| `GIULIA_PROFILE`, `GIULIA_MEMORY_PROFILE` | none | the whole path of a new folder for the samples of the time or of the memory of a server from `write-seed --profile` ([profile.md](../runtime/profile.md#the-profile-of-the-server)) |
| `GIULIA_SEED` | random | for the tests: the random keys and numbers of an edit then are those of the server in Julia. The seed of an edit is the variable plus the count of the programs that the store made. |
| `GIULIA_ORDER_SEED` | 0 | for the tests: a number above 0 mixes the order in which a request finds its answers. The answers and the store stay the same ([store.md](store.md)). |
| `GIULIA_LATE_CODE` | none | for the tests: the largest number of missing functions that a request makes before the tests. With more, a test waits for each function at its first call, and the store gets only the functions that a test called. 0 gives each missing function late. Without the variable, a request makes all of them before the tests. |
| `GIULIA_START_ROUND` | set by the server | the round of the first start of a clone. A person does not set it. |
| `GIULIA_CLONE` | set by the start | the number of the process of the server, and the folder of the `giulia` that the person started. A value with another number has no effect. |

## The files

| File | What it does |
| --- | --- |
| [System.gl](../../../server/System.gl) | the calls of the system: files, processes, sockets and times |
| [Sha256.gl](../../../server/Sha256.gl), [Sha1.gl](../../../server/Sha1.gl), [Json.gl](../../../server/Json.gl), [Sort.gl](../../../server/Sort.gl) | the hash functions SHA-256 and SHA-1; an answer as JSON; the order of some texts |
| [Database.gl](../../../server/Database.gl) | a thin layer over the SQLite library |
| [Store.gl](../../../server/Store.gl) | the tables of a store, and the texts in it |
| [ProgramStore.gl](../../../server/ProgramStore.gl) | a program in the store, as the compiler uses it, and the lines of the programs and the checks |
| [StoredQuestion.gl](../../../server/StoredQuestion.gl), [StoredThing.gl](../../../server/StoredThing.gl) | the questions and the things of a program in the store, which a request reads at the first ask |
| [StoreWrite.gl](../../../server/StoreWrite.gl) | writes an edited program into the store, as one change, with the answers of the slots with keywords and of default values that its functions call |
| [Version.gl](../../../server/Version.gl) | the versions of the definitions: which ones an edit changes, and their numbers |
| [StateOrder.gl](../../../server/StateOrder.gl) | the order in which a check writes its states |
| [BuildReaders.gl](../../../server/BuildReaders.gl) | the table `build_readers`: on what the code of a program with the compiler depends |
| [OpenProgram.gl](../../../server/OpenProgram.gl) | makes the store ready when the server starts, and opens a program of it for a request |
| [Library.gl](../../../server/Library.gl) | the libraries of C that a program calls, and their versions |
| [Llvm.gl](../../../server/Llvm.gl), [CodeBlock.gl](../../../server/CodeBlock.gl), [CallTable.gl](../../../server/CallTable.gl), [FrameSizes.gl](../../../server/FrameSizes.gl), [Code.gl](../../../server/Code.gl) | the library of LLVM; the block of machine code out of an object file; the table of its calls; the sizes of its frames for an executable; the machine code of the functions of a program in the code file |
| [LateCode.gl](../../../server/LateCode.gl) | the machine code that the server makes only when a test calls its function |
| [WaitingCalls.gl](../../../server/WaitingCalls.gl) | the calls that waited when a run ended, with the expression of each one, for the answers |
| [TestRun.gl](../../../server/TestRun.gl) | runs the tests of a program with the run process, and keeps their results |
| [PatternCheck.gl](../../../server/PatternCheck.gl) | reads each pattern of a program such as `r"[a-z]+"` one time, as a test runs, and reports a wrong one |
| [ShowAnswer.gl](../../../server/ShowAnswer.gl) | what the answers say about the definitions of a program: their names, their errors, what calls them, and which can not run |
| [VersionAnswer.gl](../../../server/VersionAnswer.gl) | the versions in the changes of an answer; `versions`; `show --version` |
| [OriginGraph.gl](../../../server/OriginGraph.gl) | the graph of the programs for each definition: where a merge starts, and which programs `collect` keeps |
| [EditAnswer.gl](../../../server/EditAnswer.gl), [MergeAnswer.gl](../../../server/MergeAnswer.gl), [MergeReport.gl](../../../server/MergeReport.gl) | the edits of a branch; `merge` |
| [QueryPart.gl](../../../server/QueryPart.gl), [QueryAnswer.gl](../../../server/QueryAnswer.gl) | the part of a program that a query is about: names, groups, and what a definition reaches; the answers of `uses`, `list` and `compare` |
| [LostField.gl](../../../server/LostField.gl) | the open uses, the texts and the symbols that an edit or a merge leaves behind when a struct loses the name of a field, with the number of their tests |
| [ProgramRun.gl](../../../server/ProgramRun.gl), [Explanation.gl](../../../server/Explanation.gl) | the programs that run; `explain` |
| [FactsAnswer.gl](../../../server/FactsAnswer.gl) | `explain --facts`: the facts of a method, each with its cause, and the steps that can break the condition of a struct |
| [Profile.gl](../../../server/Profile.gl), [LiveProfile.gl](../../../server/LiveProfile.gl) | `profile`: the methods that need the time of a function or make its values; the values that stay alive ([profile.md](../runtime/profile.md)) |
| [SaveAnswer.gl](../../../server/SaveAnswer.gl), [SavedOrigins.gl](../../../server/SavedOrigins.gl), [LoadAnswer.gl](../../../server/LoadAnswer.gl) | the files of a program in a folder of git; its file `origins`; the programs of the commits of a repository |
| [BranchMove.gl](../../../server/BranchMove.gl), [GitBranch.gl](../../../server/GitBranch.gl), [BranchSetting.gl](../../../server/BranchSetting.gl) | the lock and the list of the moves of a branch; the commits of the git branch that follows; `branch-settings` and `branches` |
| [TestObstacle.gl](../../../server/TestObstacle.gl) | the tests that an error stops, which the store keeps |
| [BranchRule.gl](../../../server/BranchRule.gl) | the setting `tests`: the candidate, and what its tests must show |
| [Collect.gl](../../../server/Collect.gl), [ComputedTables.gl](../../../server/ComputedTables.gl) | `collect`; the computed tables of a store, in a new store and after another version of Giulia |
| [Seed.gl](../../../server/Seed.gl), [SeedBlocks.gl](../../../server/SeedBlocks.gl), [Build.gl](../../../server/Build.gl), [KeptBuild.gl](../../../server/KeptBuild.gl), [KeptSlots.gl](../../../server/KeptSlots.gl), [ExecutableSlots.gl](../../../server/ExecutableSlots.gl) | the seed; the blocks that the first start of a clone takes from it; an executable; the parts that a build takes from an earlier one; when the list of the slots stays; which slots an executable has |
| [OwnStore.gl](../../../server/OwnStore.gl), [OwnStoreBuild.gl](../../../server/OwnStoreBuild.gl) | the store of a program that compiles new code: how the program finds it, and which builds `collect` keeps ([executable.md](../runtime/executable.md#the-own-store-of-a-program)) |
| [FaultPlace.gl](../../../server/FaultPlace.gl) | the names of the calls that waited at its fault, for `explain-fault` |
| [BranchAnswer.gl](../../../server/BranchAnswer.gl) | `branch` and `delete-branch` |
| [Keeper.gl](../../../server/Keeper.gl), [Server.gl](../../../server/Server.gl), [Holder.gl](../../../server/Holder.gl), [Instance.gl](../../../server/Instance.gl), [InstanceUpdate.gl](../../../server/InstanceUpdate.gl) | the keeper; the loop of the server; the holders; the instances; an update of an instance |
| [Tools.gl](../../../server/Tools.gl) | the branch `tools`, the merge of an instance, and the answers to the questions of the code of a request |
| [ParserBranch.gl](../../../server/ParserBranch.gl) | the branches `giulia-parser` and `giulia-compiler`, with a prefix on each name of the compiler ([run-code.md](../parser/run-code.md#the-names-of-the-compiler)) |
| [Usage.gl](../../../server/Usage.gl), [Command.gl](../../../server/Command.gl) | the page of the [help](../runtime/runtime.md#the-help) that an agent reads after a wrong command; the answer to each command |
| [groups](../../../server/groups) | the files of the server in their order. A file uses only the files above it. |
| [build.jl](../../../server/build.jl) | builds the server with the Julia package, for the tests ([build-guide.md](../../guide/build-guide.md)) |

## The tests

| Test | What it checks |
| --- | --- |
| [NewServerTest.jl](../../../test/NewServerTest.jl) | each command, the facts of a method with their causes, the faults of each kind of process, and the files of a store |
| [KeeperTest.jl](../../../test/KeeperTest.jl) | the log of the store gets small while edits come without a pause, and a request that reads an old state stops no edit |
| [HolderTest.jl](../../../test/HolderTest.jl) | the path of each command through a holder, the next holder of a `test`, the pause and the number of the holders, the end of a holder at each place, and an answer that the command gets in parts |
| [RequestEndTest.jl](../../../test/RequestEndTest.jl) | each agent gets an answer when the system gives the server no process or no file, and when the error output of the server is closed or full |
| [InstanceCommandTest.jl](../../../test/InstanceCommandTest.jl) | the commands of the instances, and the code that reads and changes the program |
| [HashTest.gl](../../../test/HashTest.gl) | SHA-256 and SHA-1 of the texts of the standard, and of one list of bytes for each length from 0 to 200, with the answers of stock Julia |
| [SeedBlocksTest.gl](../../../test/SeedBlocksTest.gl), [SeedBlocksTest.jl](../../../test/SeedBlocksTest.jl) | the first start of a clone takes a block of the seed only when the text for LLVM, LLVM, the code that makes a block, the processor and the safety level are the same and no byte of the file is another one |
| [GitBranchTest.jl](../../../test/GitBranchTest.jl) | a git branch that follows: the commits of 16 agents, another writer, faults of git, and kills of git and of the server |
| [CollectBesideRunTest.jl](../../../test/CollectBesideRunTest.jl) | `build`, `test`, `profile` and `explain` give the right answer when a `collect` ends in the middle of them, and the store keeps no wrong result |
| [RunCodeTest.jl](../../../test/RunCodeTest.jl) | a program runs new code: the values are those of stock Julia |
| [RunCodeProgramTest.jl](../../../test/RunCodeProgramTest.jl) | a program takes the compiler from the branch `giulia-compiler` with a merge |
| [RunCodeBuildTest.jl](../../../test/RunCodeBuildTest.jl) | the build of this program: the names of the compiler do not meet those of the program |
| [RunCodeStoreTest.jl](../../../test/RunCodeStoreTest.jl) | an error in new code leaves the program in work, its hook stops new code, an edit and a `collect` of the store do not hurt it, and `build` refuses the compiler of another version |
| [NewValueTest.jl](../../../test/NewValueTest.jl) | finished code shows, compares and hashes a value whose type only new code makes, as stock Julia does, and no such value ends the program |
| [OwnStoreTest.jl](../../../test/OwnStoreTest.jl) | a program finds the store that built it, also after an edit, a new build and a `collect`, and it gives the reason when there is no store or another one |
| [BranchRuleTest.jl](../../../test/BranchRuleTest.jl) | the setting `tests`: each command that moves a branch with an edit that passes and one that is refused, what the program before decides, and other requests, a `collect` and the end of the server during the tests |
| [BuildTest.jl](../../../test/BuildTest.jl), [KeptBuildTest.jl](../../../test/KeptBuildTest.jl), [ExecutableSlotsTest.jl](../../../test/ExecutableSlotsTest.jl), [ExecutableTaskTest.jl](../../../test/ExecutableTaskTest.jl), [FaultPlaceTest.jl](../../../test/FaultPlaceTest.jl), [SeedTest.jl](../../../test/SeedTest.jl), [CloneTest.jl](../../../test/CloneTest.jl), [CloneErrorTest.jl](../../../test/CloneErrorTest.jl) | an executable; the parts of the last build that the next one takes; the functions that an executable has; an executable with tasks and files; the seed; the start of a clone; a clone whose server has an error, or whose first start ends early |

The random comparison `kills` ends the processes of a holder at each place, alone or two at the same time. The random comparisons `servers`, `store` and `exchange` compare this server with the server in Julia
([testing-guide.md](../../guide/testing-guide.md#the-random-comparisons)).

## Limits of today

- **The tests of a branch with the setting `tests` hold its lock.** A test that does not end holds it until the limit of its time. Two merges into one branch run their tests one after the other.
- The first request of a branch without a holder, and the first one after a `collect`, waits while a new holder reads each thing from the store: with 10,000
  functions, `show main` takes 193 ms without a holder.
- The reads of one branch wait for each other. An edit waits for the reads before it, and then runs beside them.
- `list main <text>` with 10,000 functions takes 8 to 21 ms, and its goal is 10 ms.
- A `collect` can delete the program of a request while the request has no state that holds it, for example before the process of its tests opens the store, when another agent moved the branch
  meanwhile. The answer then says so, and the same request after it gives the right answer.
- The code of a request in an instance can not read the program after its own edit when a `collect` ended since this edit. The question of the code gets a refusal that says so.
- The server does not start a new keeper when the keeper ends, as it does on a full disk. A new start of the server gives it one.
- The line of an error in the source of a clone is the line in the text of all files of the server together, and not the line of its file.
- The server holds some limits of the measures only in part. Section 8.6 of
  [the plan of the compiler](../../../plan/pending/the-compiler-compiles-itself.md) and the plan of the holder have the numbers.
