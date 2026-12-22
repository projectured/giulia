# A holder keeps the program of a branch

> **Status (2026-12-18):** approved by the owner on 2026-12-18 after three answers (section 2). Step 1, the probe, stopped it
> ([section 7](#7-what-step-1-gave)). The owner then made decisions 4 and 5, and this is the new form of the plan for them, with new steps 2 to 5. The owner approved
> the new form on 2026-12-18. Step 2 stopped the plan again ([section 8](#8-what-step-2-gave)), and the owner took proposal 1 (decision 6). Step 3 is done ([section 9](#9-what-step-3-gave)). The code builds on the start of the server of step 3 of [the system that needs no Julia](../pending/the-system-needs-no-julia.md),
> which landed on 2026-12-18. Step 4 ([section 10](#10-what-step-4-gave)) and step 5 ([section 11](#11-what-step-5-gave)) are done on 2026-12-22, and with them the plan.

## 1. The goal

The server in the language gives each request a process of its own, which is a copy of the server ([decision 77](../../documentation/design/architecture-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store)).
The copy starts with an empty program, and reads from the store what it needs. When a request needs the whole program, this read takes most of its time.
Part 7 of step 6 of [the compiler plan](../pending/the-compiler-compiles-itself.md) measured it with 10,000 functions, with a load of the machine near 1.5:

| Request | Limit | Server in the language | Server in Julia |
|---|---|---|---|
| `list main`, `list main --in main.gl`, `list main position` | 10 ms | 78.9, 81.8, 171.6 ms | 1.2, 1.5, 3.8 ms |
| `save` after an edit | 50 ms | 245.4 ms | 33.8 ms |
| from a failed test to its report, `advance` reaches all | 100 ms | 174.5 ms | 55.5 ms |
| `set --whole` after a change of one function | 250 ms | 211.5 ms | 99.7 ms |
| an edit of `wrap`, all others reach it | 100 ms | 44.2 ms | 14.8 ms |
| `load`, for each of 100 commits | | 264.0 ms | 47.8 to 78.6 ms |

The profiles of part 7 show the work that each request does again: it loads each thing and its text, parses the stored text of each definition, and,
in an edit, loads each question that reads a changed answer. The server in Julia keeps the programs in one process. Decision 77 rejected this form:
it needs about 100 kB for each function, and a fault in one request stops all others.

This plan answers one question:

**Can each request of a branch start from the newest program of the branch in memory, while a fault still stops only its own request?**

## 2. What is decided

The owner answered three questions on 2026-12-18, made two more decisions after step 1, one after step 2, and two on 2026-12-22:

| | Decision |
|---|---|
| 1 | Each request of a branch starts from the newest program of the branch in a **holder**: a process that keeps this program in memory. Each request is a copy of the holder. This holds for edits and test reports too, and not only for the requests that read the whole program. Decision 5 changes it for the reads. |
| 2 | A holder ends after 10 minutes without a request, and at most N holders are there at one time. N is a setting of the server, such as 8. A new holder ends the holder that waited longest. |
| 3 | The owner: "We should go on the direction where garbage collection will be implemented soon." The question had three options for the change of a holder after an edit. This plan takes option 1, without the bound that the assistant proposed with it: the request that wrote the new program of a branch becomes its holder, and the old holder ends. The search for free memory of [plan C](../pending/the-program-gets-its-memory-back.md) gives the memory of a holder back. |
| 4 | After step 1, on 2026-12-18: a holder for each branch, and not the server. The owner asked whether the server can keep the programs, because another agent makes the garbage collector of plan C. A copy of the server would then copy the programs of all branches for each request: a copy of a process with 1,320 MB, which is 8 programs of 10,000 functions, takes 40 to 59 ms (section 7). |
| 5 | (Decision 8 changes it for `test` and `explain`.) After step 1, on 2026-12-18, the owner agreed with the proposal of the assistant: a holder answers each read itself, and an edit runs in a copy of the holder, which becomes the holder when it wrote the new program (decision 3). So a refused edit needs no undo: its copy ends. The other way was an edit in the holder itself, which must undo what it changed in memory when it is refused. |
| 6 | After step 2, on 2026-12-18: step 2 is done at 29 ms, and step 3 starts (proposal 1 of section 8). The copies of a large process for the compile and the tests get a plan of their own. |
| 7 | On 2026-12-22: the two limits of [the plan of the tools](../pending/the-tools-of-an-agent-are-functions.md#11-the-proof-and-the-measures) that do not hold stay as they are, and step 4 measures them again: `list` in 10 ms, and 100 edits by code in at most 20 ms more than `set`. They are goals: the server in the language becomes the one that agents use without them (the owner, on the same day). |
| 8 | After step 4, on 2026-12-22, the owner agreed to three proposals of the assistant: `test` and `explain` run in a copy of the holder; an agent that leaves during a read ends the holder; and a holder searches for free memory after a pause of 100 ms, or after an edit when it grew by 128 MB. |

All other choices in this plan are proposals of the assistant. Section 3 names each new mechanism.

## 3. The design

**New mechanisms** that this plan adds to the server and to the compiler:

1. The server reads the command and the branch of a request before a process gets it, with `MSG_PEEK`.
2. The server keeps a table of its holders. Until now it keeps only the numbers of files, in the events of `epoll`.
3. The server gives a connection to a holder through a socket pair, with `SCM_RIGHTS`.
4. A holder answers a read itself. For an edit it makes a copy with `clone` and the flags `CLONE_PARENT | CLONE_PIDFD`, so that the server is the parent of the copy.
5. A holder and its copies tell the server through the same socket pair: the end of a read, a copy that holds a new program now, and a holder that is old.
6. A read that the holder refuses ends with an exception, which the holder catches. Today a refused request ends its own process, at 38 places in 12 files.
7. Each answer of the compiler keeps the list of its readers in memory, and the marks of all answers are in one list of bytes.

**The path of a request.**

1. The server takes a connection, and waits with `epoll` until the connection has the arguments. A request is its size, the count of its arguments, the
   arguments, and then the input, so the first bytes have the command and the branch. `MSG_PEEK` leaves the bytes in the connection.
2. These commands go to the holder of their branch: the reads `show`, `test`, `uses`, `list`, `compare`, `explain` and `save`, and the edits `set`,
   `rename`, `delete`, `move`, `bind`, and `merge` with the holder of its target branch. `branch`, `delete-branch`, `load`, `collect` and a wrong command get a
   copy of the server, as now.
3. The server sends the connection to the holder, and keeps its own copy of the connection, as now. So it can still send the answer about a fault.
4. **A read:** the holder answers it with its own connection to the store, tells the server that the read ended, and waits for the next request. `test` and
   `explain` run in a copy of the holder (the form of step 4, below).
5. **An edit:** the holder makes a copy for it, and sends the `pidfd` of the copy to the server, which watches it as each request now. The copy connects to the
   store again and starts a transaction of its own, as the copies for the tests do now.

**A holder.**

- The server makes a holder as a copy of itself, when a request comes for a branch that has none. The holder opens the newest program of the branch,
  loads each thing with its text, and ends its transaction before it waits, so it does not stop a checkpoint of SQLite. The first request waits for it.
- A holder waits inside one call of the program of the server, because the runtime starts the memory of the server again at each event (section 7).
- What a read keeps in memory stays for the next read. The compiler already keeps the printed text of each definition in the program, so a second `save`
  or `list` prints only what changed. The search for free memory of plan C runs between two reads, as section 5 of plan C says for an instance.

**The change of a holder.**

- The copy of an edit that wrote the new program of its branch answers the agent and closes the connection. Then it tells the server that it holds this
  program, and waits as the holder. The server ends the old holder with the signal 9. A refused edit ends its copy, and the holder does not change.
- Two edits of one branch at the same time are two copies of one holder. The first one that writes becomes the holder. The second one merges into the new
  program, as decision 77 says, and becomes the holder after it. The server takes a holder only for a program with a larger number than that of the
  holder that it has.
- Each request checks that its branch still has the program of its holder. When another process moved the branch, for example a `load`, a read in the holder
  opens the newest program and keeps it in place of the old one, and a copy of an edit reads the newest program from the store, as now.

**The edit in a copy.** As a copy of a holder that an edit made, an edit of `wrap` that all others reach takes 35.2 ms, and 45.3 ms now
(section 7). A third of it is the marks. `update_program!` marks each answer in memory that reads the change, and the marks lie in the answers all over the
memory of the holder. So the copy writes 56 MB of pages that the system must copy first. Mechanism 7 removes this: the holder has the readers of its answers
in memory, and the copy of an edit writes its marks into a few pages.

**The ends of a holder.** The server ends a holder after 10 minutes without a request, with the timeout of `epoll_wait`, and the holder that waited longest
when a new one would be holder N + 1. A holder that ends with a fault while it answers a read gives the agent the answer about the fault, through the server.
The server removes it, and the next request of its branch makes a new one. When the server ends, each holder ends, because each one is a child of the server.

**Memory.** A copy for an edit shares the pages of its holder, and adds only the pages that it writes. The search for free memory of plan C gives back what
the reads and the edits leave. Decision 2 bounds the count of holders and their age.

**What the language gets:** nothing new from this plan. `clone`, `sendmsg` and `recvmsg` with `SCM_RIGHTS`, `recv` with `MSG_PEEK` and the timeout of
`epoll_wait` are calls of C, as the server makes now. `try` comes from plan C.

**Rejected:** a holder for each program in place of each branch. An agent asks mostly for the newest program of its branch, and each old program would
need memory. **Rejected:** a request process from the server that gives its connection to the holder, and waits. Each request would need two processes,
and the server could not see the fault of the one that answers. **Rejected:** a holder that reads the changes of each edit from the store. It reads
what the request of the edit had in memory already. **Rejected:** the server as the holder (decision 4). **Rejected:** each read in a copy of the holder, the form of
step 1. The copy costs 1.6 ms, and with the pages that it writes it has 70 % of `list main position`. **Rejected:** an edit in the holder itself (decision 5).

**The form of step 3, proposals of the assistant (2026-12-18).** The server keeps nothing in memory between two events, and step 3 keeps this:

- The table of holders is a file in memory of the server. Each row has the branch, the socket of the pair, the file of the process, the number of the
  process, the program and the time of the last request. A branch with a name of more than 200 bytes gets no holder, and its requests go as now.
- The server reads the arguments of a new connection with `MSG_PEEK` when the connection has them. The client writes the header and the arguments in two
  writes, so the server waits for each new byte with an edge of `epoll` (`EPOLLET`), and it does not loop while it waits.
- A request that waits in a holder has an event on a copy of the file of the holder process (`dup`). When the holder ends before it starts the copy for the
  request, the server first reads all messages of the holder, and then gives the agent the answer about the fault.
- The copy of an edit that wrote the new program of the branch makes a copy of itself as the new holder, before it sends the answer. The new holder sends
  `TAKEOVER` with the server end of its new pair through the pair of the old holder, and the copy of the edit ends as each request. The server finishes a
  request at the end of its process, as now, so it needs no row for a request. And a holder that waited inside the answer of an edit would make the stack
  deeper with each edit.
- The server ends an old holder with a message `END` after the requests that wait in its socket, and not with the signal 9. So a request that the server
  gave to the old holder before the change still gets its answer. The server keeps its end of a pair until each process that has the other end closed it,
  because a copy of an old holder can still send `TAKEOVER`.
- A copy that finds its branch moved by another process sends `STALE`, and the server ends the holder. The request reads from the store, as now.
- A holder names its process `holder`, so the tests and a person can find it.
- `run` goes to a copy of the server, as now. A run lasts long, and a copy of a holder would keep the memory of the program of the holder for that time. The
  run reads its program one time. `compare` reads two programs, so its copy of the holder reads both from the store.
- The settings `GIULIA_HOLDERS` (N, 8 if not set, 0 for no holders) and `GIULIA_HOLDER_PAUSE` (seconds, 600 if not set) come from the environment.

**The form of step 4 (2026-12-22).** The owner agreed to the points 1, 3 and 7 (decision 8). The others are proposals of the assistant:

1. **`test` and `explain` stay in a copy of the holder.** Decision 5 says that a holder answers each read itself, and these two are reads. But they run code
   of the program, which can run for a long time, and all other requests of the branch would wait for it. They also give the program of their process
   another safety level. So the holder answers `show`, `uses`, `list`, `compare` and `save` itself.
2. **The server watches the holder as the process of the read.** The holder sends `STARTED` with the process 0 when it takes a read, and `ANSWERED` when the
   answer went out. Between the two, the end of the holder is the end of the request.
3. **An agent that leaves during a read ends the holder,** as it ends each other process of a request. The next request of the branch makes a new holder. So a
   read without an end stops no other request for a longer time than its agent waits.
4. **A holder waits for no agent.** A read goes to the holder itself only when its header and its arguments came with the first 1,056 bytes. Else a copy
   answers it. When the agent takes no byte of the answer for 100 ms, a copy of the holder sends the rest.
5. **A refused read** throws `RequestRefusal`, and `answer_request` catches it. The holder keeps its program.
6. **A fault in a read** can leave the program half changed. A copy of the holder ends with the fault, so the agent gets the same answer as before. The holder
   itself drops its program, and the next request reads it from the store.
7. **The search for free memory.** A holder searches when no request came for 100 ms, no copy of it runs, and the requests took 64 MB since the last search.
   An agent that makes one edit after the other leaves no such pause. So the next holder of an edit searches before its first request, when it has 128 MB more
   than after the last search. After a search, the holder gives all its free pages back to the system.
8. **The texts of old answers.** Before a search, the holder drops each text of an answer that no question names. The table of the answers kept each text for
   all time. An edit by code makes such texts: the server checks the program after each change that the code makes, and the store gets only the last check.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the probe** (2026-12-18, [section 7](#7-what-step-1-gave)). It stopped the plan for a decision of the owner. A probe in C and in the server,
  without the change of the server:
  1. A process that holds a program of 10,000 functions, and the times of `list`, `show`, `save`, `set --whole`, the report of a failed test and an
     edit as copies of it, 20 times each.
  2. `clone` with `CLONE_PARENT` and the pass of a connection: the time from the connection of an agent to the first byte of the answer, with a
     holder and without it.
  3. The memory of a holder after 1, 10 and 100 changes of the holder by edits.
- [x] **Step 2: the edit in a copy** (2026-12-18, [section 8](#8-what-step-2-gave)). It stopped the plan, and decision 6 of the owner closed it at 29 ms. Mechanism 7 in the compiler and in the store.
  *Done when* an edit of `wrap` that all others reach takes at most 25 ms as a copy of a holder that an edit made, with
  [holder-server.patch](../../probe/holder-server.patch), and the whole suite passes. **If it takes more, the plan stops for a decision of the owner,** with a profile.
- [x] **Step 3: the holders** (2026-12-18, [section 9](#9-what-step-3-gave)). Mechanisms 1 to 5 in the server, with each read in a copy of the holder until step 4. Tests: the path of each command, the change of
  a holder, two edits at the same time, a branch that another process moved, the end after the pause and after N.
- [x] **Step 4: the reads in the holder itself** (2026-12-22, [section 10](#10-what-step-4-gave)). Mechanism 6, and the search for free memory between two reads. *Needs* steps 2 and 3 of plan C. Tests: a refused
  read and a fault in a read, each followed by another read of the same holder, and 1,000 reads with the memory of the holder.
  *Done when* `julia --project test/run-measures.jl --tools` ran again, and this plan has its results for the measures 1 and 7 of section 5 (decision 7).
  If one of these limits does not hold, the report names the cause, and the owner decides.
- [x] **Step 5: the faults, the proof and the measures** (2026-12-22, [section 11](#11-what-step-5-gave)). `SIGKILL` for a holder during a read, for the copy of an edit, and for a copy that becomes a holder. Section 5
  with a report in this plan, a new decision in `architecture-decisions.md`, and `system-anatomy.md`.

## 5. The proof and the measures

**The proof.** The kinds `servers` and `store` of `test/run-comparisons.jl` give the same answers as now. They run with N = 2, so that holders end
often, and with a pause of 1 s in place of 10 minutes. The tests set both with variables of the environment, as `GIULIA_SEED`.

**The measures** with 10,000 functions, for both servers, after step 4. The limits are proposals of the assistant.

| | Measure | Limit |
|---|---|---|
| 1 | the requests of section 1, without the report of a failed test | the limits of section 1 |
| 2 | the report of a failed test | for information: its time is in the traced runs (section 6) |
| 3 | from the connection of an agent to the first byte of the answer, more than now | 0.5 ms for a read, 2 ms for an edit |
| 4 | memory that the copy of a holder for an edit has alone at the first look | 512 kB |
| 5 | the start of a holder of 10,000 functions | the time of `show main` now |
| 6 | memory of a holder after 100 edits, and after 1,000 reads | two times the memory of a new holder |
| 7 | an edit of 100 definitions by code, against `set` with the same texts | 20 ms more |

**What the measures 1 and 7 give before step 4,** from [the measures of the tools](../pending/the-tools-of-an-agent-are-functions.md#108-what-step-7-gave)
of 2026-12-19, each the median of 100:

| Measure | Now | What step 4 can change |
|---|---|---|
| `list main`, `list main --in main.gl` | 17.8 to 21.8 ms | the copy of the holder for each read, which costs 5 to 13 ms |
| `list main position` | 105.6 to 108.7 ms | the same. The rest is the print of each of the 10,000 definitions, because the store keeps no text, so step 4 alone is probably not enough |
| an edit of 100 definitions by code, more than `set` | 118.9 to 122.4 ms; 37 to 68 ms with a new holder | the growth of the holder with each edit. The rest is in the end of a request with an edit, and nobody found its function yet |

## 6. Not in this plan

- The search for free memory and the exceptions: plan C.
- A holder for a program that is not the newest of its branch. A request with `--from` and an older program reads that program from the store, as now,
  and merges into the program of its holder.
- The report of a failed test. Step 1 found its time in the traced runs: the code of the traced program, SQLite, and copies of processes. It needs a plan of its own.
- The copies of a large process for the compile and the tests, which have 31 % of an edit after step 2 (decision 6). They need a plan of their own.
- A SHA-256 that is as fast as one in C. Step 1 gave the SHA-256 of the language 25 % of `save`.

## 7. What step 1 gave

Step 1 ran on 2026-12-18. The files are in `probe/`: [holder-server.patch](../../probe/holder-server.patch),
[holder-times.jl](../../probe/holder-times.jl), [holder-pass.c](../../probe/holder-pass.c) and [holder-profile.jl](../../probe/holder-profile.jl).

**A fault of the first run.** In the first run, each edit of the sample without a holder set the same text as the sample before it, so the edit changed nothing.
The first run gave 87.4 ms with a holder and 12.6 ms without it for an edit of `wrap`, and the decision of the owner (below) came from these numbers. The second
run gives each edit a new limit, so each edit changes the program. Table 1 has the numbers of the second run. The reads of both runs agree.

**A fact about the server.** The runtime starts the memory of the server again at each event (`start_run` in `runtime/Machine.c`). So the server itself can
not keep a program between two requests. The holder of the patch is a copy of the server that never returns from its call: it takes each connection itself,
and each request is a copy of it. This is the form of section 3, without the pass of the connection. A copy that writes a new program of the branch becomes
the holder, and the copy before it ends.

**1. The requests as copies of a holder,** with 10,000 functions and a load of the machine near 2.7 of 32 hardware threads. Each number is the median of 20
requests. For a read, the server starts again before each request after an edit, so each read is a copy of a holder that a load made. An edit is a copy of a
holder that a load made, or of one that an edit made: 21 edits after one start, in three rounds.

| Request | Limit | Copy of a holder | Now |
|---|---|---|---|
| the start of the server | the time of `show main` now | 198.2 ms | 25.7 ms |
| `show main` | | 15.1 ms | 176.3 ms |
| `list main` | 10 ms | 3.3 ms | 81.4 ms |
| `list main --in main.gl` | 10 ms | 3.4 ms | 83.5 ms |
| `list main position` | 10 ms | 9.3 ms | 172.7 ms |
| `show main wrap`, `uses main wrap` | | 2.1 ms, 2.1 ms | 1.4 ms, 1.3 ms |
| an edit of `wrap`, all others reach it, in a copy of a holder that an edit made | 25 ms (step 2) | 35.2 ms (30.6 to 45.9) | 45.3 ms |
| an edit of `wrap`, all others reach it, in a copy of a holder that a load made | 100 ms | 64.3 ms | 54.5 ms |
| `set --whole`, all others reach `wrap` | 250 ms | 148.4 ms | 212.6 ms |
| from a failed test to its report, `advance` reaches all | 100 ms | 175.2 ms | 199.4 ms |
| `save` after an edit, `advance` reaches all | 50 ms | 159.3 ms | 288.8 ms |

**2. The copy and the pass,** from the connection of an agent to the first byte of the answer, the median of 2,000 connections in each of three rounds:

| The way | Time |
|---|---|
| a copy of a server with little memory, as now | 0.04 ms |
| a copy of a process with 170 MB | 1.6 to 1.7 ms |
| a copy of a process with 1,320 MB, as a server with 8 programs of 10,000 functions | 40 to 59 ms, 300 connections in each round |
| `MSG_PEEK`, the pass with `SCM_RIGHTS`, and a copy of a holder with 170 MB by `clone3(CLONE_PARENT \| CLONE_PIDFD)` | 1.6 to 1.7 ms, and 2.5 ms for 90 % |

The pass costs no time that the probe can see. The copy of a large process costs 1.6 ms, because the system copies the table of its pages. `clone3` refuses an
exit signal with `CLONE_PARENT`: the copy gets the exit signal of the holder.

**3. The memory of a holder.** The command `probe-chain` of the patch makes 100 edits of `wrap` in one copy of a holder, as a holder that each edit changes.
The table has the anonymous memory, and the part of it that the copy wrote:

| | All others reach `wrap` | `advance` reaches all |
|---|---|---|
| the holder | 165 MB | 164 MB |
| after 1 edit | 178 MB, of it 56 MB written | 165 MB, 1 MB written |
| after 10 edits | 182 MB, 60 MB | 166 MB, 2 MB |
| after 100 edits | 221 MB, 100 MB | 179 MB, 15 MB |

**The profiles of the rest,** with 10 requests each:

- **An edit in a copy of a holder that an edit made, 53.3 ms in the profile,** 20 edits after one start. The tests and the compile of the changed code have
  52 % (`make_blocks` 36 %). `mark_readers!` has 34 %, nearly all of it in the system: the copy writes the marks into pages of the holder, which the system must
  copy first. `load_readers!` has 1.5 %, because the holder read the readers before. The copies of the process for the tests and the compile have 35 %.
- **An edit in a copy of a holder that a load made, 71 ms in the profile.** `update_program!` has 54 % of the time. The edit marks each question in memory that reads `wrap`, and in the holder these
  are the questions of all 10,000 functions. For each one, `load_readers!` reads its readers from SQLite (37 %). The copies for the tests and the compile copy a
  process of 180 MB (24 %). The marks are in the questions, so the first edit writes 56 MB of pages of the holder, which the system must copy first. Without a holder
  these questions are not in memory, so the edit marks none of them.
- **The report, 192 ms.** The traced runs have 77 % of the time: the code of the traced program (`use_code_of_kind!`, 27 %), SQLite (23 %), and the copies
  of processes (12 %). The program of a holder does not change this work.
- **`save`, 162 ms.** The print of each definition from its stored text has 68 % (`make_shown_definition` 44 %, and of it 33 % to read the stored text again),
  the SHA-256 of the files 25 %, and the check of the folder 13 %. The SHA-256 of the language needs about 40 ms for the text of 10,000 functions.
- **`list main position`, 16 ms.** The copy of the holder and the pages that the copy writes have about 70 % of the time, and the search through the texts the rest.

**The stop.** `save` and the report stay above their limits, and the first run gave an edit that many functions reach 7 times as long. So the plan stopped
for a decision of the owner, as step 1 says. `list main position` took 16.5 ms in the first run and 9.3 ms in the second.

**Proposals of the assistant for the decision:**

1. **A holder only for the requests that read:** `show`, `list`, `uses`, `compare`, `save`, `explain`, `run` and `test`. An edit starts from an empty program, as
   now. After it has sent its answer, its process loads the rest of the program and becomes the holder of its branch, which takes about 216 ms. This changes
   decision 1 of the owner. It is the recommendation of the assistant: the reads get 10 times faster, and an edit stays as fast as now.
2. **Each request in the holder, as decided,** with one more step that makes an edit in a holder cheap: the readers of each question in memory, and the marks
   of the questions in one list that a copy writes in a few pages. A probe must show the gain first. The copies for the tests and the compile stay large.
3. **No holder.** Each slow request gets faster where its profile shows the work. Decision 4 of the owner rejects it.

With each of the three, `save` and the report need work of their own, because a holder does not remove it: the printed text of each definition kept in the
store, a SHA-256 that is as fast as one in C, and the code of the traced program kept in the store.

**What the owner decided:** decision 4 rejects proposal 3. Decision 5 takes a form between proposals 1 and 2: each read in the holder itself, and each edit in a copy
of the holder, with the step of proposal 2 that makes the edit cheap. The printed texts need no work of their own, because a read in the holder keeps them.

## 8. What step 2 gave

Step 2 ran on 2026-12-18, with a load of the machine near 7.2 of 32 hardware threads.

**The change.** The state of each question, such as `STATE_MARKED`, moved from the question into one list of bytes of the program, `Program.states`, with the
functions `get_question_state` and `set_question_state!`. So the marks of 10,000 functions write a few pages, and not a page of each question. The readers
of a question stay in `Question.readers`: a holder reads them from the store at the first edit that reaches the question, and keeps them for the next edits.

**The measures,** with [holder-times.jl](../../probe/holder-times.jl) and `ONLY=edits`, 20 edits after one start in three rounds:

| An edit of `wrap`, all others reach it | Copy of a holder | Now |
|---|---|---|
| in a copy of a holder that an edit made, before step 2, load 2.7 | 35.2 ms (30.6 to 45.9) | 45.3 ms |
| the same after step 2, load 7.4 | 31.7 ms (25.7 to 55.3) | 52.0 ms |
| the same after step 2, load 7.2 | 29.1 ms (24.1 to 44.5) | 47.4 ms |
| the first edit after a start, after step 2, load 7.2 | 75.2 ms | 59.5 ms |

**The profile** of 20 edits in a chain gives 27.6 ms for each edit, and 53.3 ms before step 2:

- `update_program!` has 15 % of the time, and 36 % before. Nearly all of it is now the work of the processor: `mark_readers!` 7 % and `load_readers!` 6 %,
  which go through the readers of each question that the edit reaches. The time of the system under them, which was the copy of the pages that the marks wrote, is gone.
- The tests and the compile of the changed code have 66 %. Of it, the copies of a process of 180 MB have 31 %: the copies of `make_blocks` for the compile
  16 %, the copy for the tests in `find_test_answer` 11 %, and the copy before the start of a program in `start_program` 4 %. LLVM has 23 %.
- The rest is the parse of the edit, the write of the store and the commit.

**The stop.** 29.1 ms is more than the 25 ms of step 2. The rest of the time is not the marks: it is the copies of a large process for the compile and the
tests, which each edit has, with a holder or without it. So the plan stops for a decision of the owner, as step 2 says.

**Proposals of the assistant for the decision:**

1. **Step 2 is done at 29 ms, and step 3 starts.** The limit of 25 ms was a proposal of the assistant. An edit in a copy of a holder takes 0.6 times the time of
   an edit now. The copies of a large process get a plan of their own, because each edit and each test report has them. This is the recommendation of the
   assistant.
2. **Step 2 also makes the copies cheap.** Two new mechanisms: `start_program` starts a program with `posix_spawn`, which copies no table of pages, and the
   server keeps a small process for the compile, from which `make_blocks` makes its copies. The texts for LLVM go to it through a pipe. Together they have
   20 % of the profile, about 5 ms. The copy for the tests stays, because a fault in a test must end only its copy.

**What the owner decided:** proposal 1, as decision 6.

## 9. What step 3 gave

Step 3 ran on 2026-12-18. The server has the form of section 3: `server/Server.gl` has the table of the holders and the path of a request,
`server/Holder.gl` has the holder, its messages and its copies, and `open_held_program` in `server/OpenProgram.gl` gives a copy the program of its holder.

**What the tests found.** Four faults, each with its change. Changes 1, 3 and 4 are proposals of the assistant:

1. **The written program becomes the one in the store.** The memory of a program keeps what the store has for each thing and each question
   (`StoredThing`, `StoredQuestion`), as it was before the edit, because the answer of the edit reads it: the old result and the old callers. The next edit
   compares with it. In a holder, it then compared with the program before the last one. NewServerTest found a `delete` after a `move` that changed nothing,
   and a run that refused a change of `State` because the check of the new program kept the layout of the program before. Now `keep_written_parts!` in
   `server/StoreWrite.gl` takes, after the answer, the number and the check of the written program, each changed thing, and each state that the write
   stored. `write_state!` keeps these states in `ProgramStore.written_states`. The records of a written question are read again from the store when it needs
   them, as in a new request, and a name that the store did not have is looked up again.
2. **A fast-forward of `merge`** put the program of the source into the holder before it took the held program of the target, so it compared the source with
   itself. It takes the held program first now.
3. **A count of collects.** `collect` changes the lines and the records of the programs that stay. The comparison found `the store has no text 0` and a group
   without its name. `collect` now adds an item to the list `LIST_COLLECTS` of the table `lists` in its transaction, `open_program` keeps the count in
   `ProgramStore.collect_count`, and a copy takes the program of its holder only with the same count. Else it reads from the store, and sends `STALE`.
4. **The numbers of new texts.** The memory gives a new answer a number above `NEW_ANSWER`, and a holder kept it after the store got the text, from its own
   write or from another request. A new request gives the number of the store, so it finds the records that start with this answer. The comparison
   `store` found a record that the holder made again. Now `take_new_text_numbers!` in `server/ProgramStore.gl` reads the texts after the last one that the
   memory saw, after the write of an edit and at the start of each copy, and gives each such answer in memory the number of the store.

**What a review found.** A review of the change by an agent found five more faults. Each one has its change now, and changes 5, 8 and 9 are proposals of
the assistant:

5. Each copy for an edit opened a connection to the store and left it open, so each next holder had one more connection: about 500 edits would use all
   files of a process. And the copy that became the next holder was in a read transaction of SQLite, so the next copies had the counts of its locks in memory
   without the locks of the system. Now a holder closes its connection after it read its program, and the copy of an edit closes its own before it makes the
   next holder (`disconnect_store!` in `server/Store.gl`). HolderTest shows the files of a holder after 2 and after 12 edits.
6. The server ends the copy of a request when its connection closes. The copy of a read sent `STALE` after its answer, so the server could end it first.
   The copy sends `STALE` before its answer now.
7. A connection that closed before the start of its request had no event again, because the bytes stay in the connection with `MSG_PEEK`. The server now
   closes it when the event says that the agent left. HolderTest shows it.
8. After a new version of a library of C, `update_libraries!` writes a new check of the same program. Each copy of the holder would write one again. A copy
   now takes the program of its holder only with the newest check of the program, as a new request reads it. No test shows it: in the test of a library in
   NewServerTest, the store has no library in its lists and writes no new check, with holders and without them.
9. A holder that can not read its program gave each waiting request a general answer about a fault. A copy of the server now answers such a request, as
   without holders. And the server lowers its limit of open files to 16,384, because an event has 14 bits for the number of a file.

Two findings of the review stay, as proposals of the assistant. A request for a branch that does not exist ends the holder that waited longest when
N holders hold, because the server does not read the store and decision 2 bounds the holders at one time. The next request of the ended branch reads its
program again. And when an agent leaves while its edit makes the next holder, the server can end the copy before it sends `TAKEOVER`. The next holder then
ends, and stays a process that nobody waits for until the server ends.

**The measure of step 2** ran before change 1. In its chain each edit gave `wrap` a new limit, so each changed part and each changed state differed from the
old values and from the program before, and the edit wrote the same rows. Changes 1 and 4 add work to an edit and to each copy. Step 5 measures it.

**The tests.** [HolderTest.jl](../../test/HolderTest.jl), 77 checks: each command of a sequence with a `collect` gives the answer that it gives with
`GIULIA_HOLDERS=0`; a read keeps the holder, and an edit makes the next one while the old one ends; two edits of a branch at the same time both hold; a
request reads the program that a `load` gave the branch, and the old holder ends; a holder keeps no connection, and has as many files after 12 edits as
after 2; the server closes a connection that ends before its request; a holder ends after the pause of 1 s; with N = 2 the holder that waited longest ends. In NewServerTest, the test of `SIGKILL` leaves out the processes with the name `holder`, and `list_process_tree` moved to
`test/NewServerUse.jl` with the name of each process.

**The results,** with main merged (6ac3b5c) and changes 1 to 9: the whole suite passes, 34 files, 68,580 checks, 75.7 s. The kinds `servers` and `store` of
`test/run-comparisons.jl`, 10 rounds each, find no difference, with the settings of the server and with `GIULIA_HOLDERS=2` and `GIULIA_HOLDER_PAUSE=1`.

## 10. What step 4 gave

Step 4 ran on 2026-12-22, with the form of step 4 in [section 3](#3-the-design). `server/Holder.gl` answers a read (`serve_read!`) and searches for free
memory (`search_when_idle!`, `search_memory!`). `is_holder_read` in `server/Server.gl` names the reads.

**The measures 1 and 7.** The machine had other work during all measures. The load is the average count of busy tasks, and the machine has 32 hardware threads.
The first column of numbers is `main` before step 4, and the second one is step 4, both at the same time and with a load of 56. The last column has four runs of
the end of step 4 with a load of 70 to 138. Each number is the median of 100. In the run of `main` for measure 7, the holder grew over the memory limit of the
job, which ended three requests. The measure of 2026-12-19, on a machine with less work, gave a difference of 118.9 to 122.4 ms (section 5).

| | Request | Before step 4 | Step 4 | Four runs at the end | Limit |
|---|---|---|---|---|---|
| 1 | `list main` | 93.5 ms | 2.6 ms | 4.8 to 5.8 ms | 10 ms, holds |
| 1 | `list main --in main.gl` | 101.5 ms | 5.9 ms | 4.7 to 6.5 ms | 10 ms, holds |
| 1 | `list main position` | 339.6 ms | 12.5 ms | 13.1 to 19.0 ms | 10 ms, does not hold |
| 7 | an edit of 100 definitions by code | 1,751.5 ms | | 204.6 to 233.8 ms | |
| 7 | `set` with the same texts | 1,574.6 ms | | 123.2 to 131.7 ms | |
| 7 | the difference | 176.9 ms | | 81.4 to 102.1 ms | 20 ms, does not hold |

The other requests of measure 1, from `run-measures.jl 10000 --server language`, one run each:

| Request | Before step 4, load 56 | Step 4, load 129 | Limit |
|---|---|---|---|
| `save` after an edit | 474.9 ms | 81.1 ms | 50 ms, does not hold |
| `set --whole` after a change of one function | | 225.9 ms | 250 ms, holds |
| an edit of `wrap`, all others reach it | 140.4 ms | 94.0 ms | 100 ms, holds |
| `load`, for each of 100 commits | 493.9 ms | 462.2 ms | |

`save` does not hold. The SHA-256 of the language needs about 40 ms for the text of 10,000 functions ([section 7](#7-what-step-1-gave)). Nobody made a profile
of the rest again.

**Why `list main position` does not hold.** In 14 runs of the branch it took 8.4 to 21.2 ms, and two of them were below 10 ms. The time is the work of the
processor in the holder itself: no copy, and nearly no page that the system must give. About half of it checks, for each of the 10,000 definitions, whether its kept
text is still correct (`keep_thing_text!`). The rest loads each definition and sorts the members of its group. *A proposal of the assistant, not in this
plan:* one mark for the whole program says that no definition changed since the last read, and the edit takes it away.

**Why measure 7 does not hold.** The holder does not grow any more (below), so the times rise only a little from edit to edit. A profile gave the rest, in time of the
processor for one edit by code against one `set`:

| Part | By code | `set` |
|---|---|---|
| the copies for the compile, 32 one after the other | 135 ms | 99 ms |
| the end of the edit: the check and the write (`finish_edit!`) | 42 ms | 20 ms |
| the check, the compile and the run of the code of the request | 12 to 15 ms | 0 |

- The copies cost more by code, because the process has more memory after 100 questions. Section 6 gives these copies to a plan of their own.
- The server checks the program after each of the 100 changes. Each check makes the text for LLVM of `test_works` again, which calls all 100 functions. *A
  proposal of the assistant, not in this plan:* the check after a change leaves out the texts for LLVM until the end of the request.

**What it means for the open item of the compiler plan.** Item 4 of part 7 of step 6 makes the server in the language the one that agents use. The owner decided
on 2026-12-22 that it does not wait for these limits ([the plan of the compiler](../pending/the-compiler-compiles-itself.md)). So these results do not stop it.

**The memory of a holder (measures 5 and 6),** from [holder-memory.jl](../../probe/holder-memory.jl) with 10,000 functions:

| | Before step 4 | Step 4 |
|---|---|---|
| a new holder | 255 MB | 57 MB |
| after the edit that made the program | 403 MB | 158 MB |
| after 100 edits of one function | 257 MB | 59 MB |
| after 1,000 searches for a text | 257 MB | 60 MB |
| a second branch adds | 255 MB | 57 MB |
| the first request of a new holder | 405 ms | 326 to 402 ms |

Measure 6 holds. `show main` without a holder is the limit of measure 5, and step 5 measures it at the same load.

**What made the holder grow.** The measures and the tests found four causes. Each has its change now, and the changes are proposals of the assistant:

1. **SQLite saw the address of each text.** A value whose address C saw does not move
   ([decision 96](../../documentation/design/architecture-decisions.md#96-a-value-whose-address-c-saw-does-not-move)), so each text that the server gave to
   SQLite kept its page of 64 KB. SQLite copies the text during the call, so `bind_text!` ends this mark after it. After 100 edits of 100 definitions with `set`, a holder
   had 1,055 MB before the change, and 129 MB after it.
2. **The search ran while copies shared the memory.** A search moves no value out of a shared page, so it freed little. The holder now waits until no copy of it
   runs.
3. **The texts of old answers stayed in the table of the answers.** Each edit by code left 100 versions of the code text of `test_works`, 3.4 MB. The holder
   went from 144 MB to 562 MB over 210 edits, and `set` from 128 to 1,008 ms. Now the holder stays at 65 MB, and `set` goes from 97 to 140 ms.
   `drop_unused_answers!` in `server/ProgramStore.gl` drops these texts. A new answer now gets the next number of a count, and not the place of its text, so no number
   changes and none is used again.
4. **The machine keeps free pages for the run.** After 256 MB of new values it searches by itself, and keeps up to 256 MB of free pages. The holder looked only at
   the pages with values, so it kept 316 MB after 1,000 reads. It counts all pages that it wrote now (`get_written_memory`).

`update` of an instance still takes more time over the 210 edits, from 18 to 35 ms. Nobody looked for the cause yet.

**Other changes:** the holder looks up a name that the store did not have again after each new text of the store, also from another request. `save` frees its lock in a `finally`, because a refused `save`
no longer ends its process. `disconnect_store!` ends each statement of SQLite, because a holder opens and closes the store at each read.

**The tests.** HolderTest has 104 checks: a read after a refused read and after a fault; an agent that does not take its answer, and one that leaves; the memory after 15 edits
with `set`, after 5 edits by code and after 1,000 reads. The first test of the memory fails
on `main`, the second one without change 3, and the third one without change 4. A private build searched and dropped the texts at each edit and at each
pause: 18 rounds of `servers` and `store`, no difference.

**The results,** with `main` merged (761d704): the whole suite passes, 41 files, 29,069 checks, 74.5 s, 98.8 % of the budget. HolderTest needs 2.3 % of it, and 1.2 % before the tests of
the memory. The kinds `servers`, `store` and `instances` of `test/run-comparisons.jl` find no difference: 26 rounds before the last change of the search, and 8 after the merge.

## 11. What step 5 gave

Step 5 ran on 2026-12-22. All its mechanisms are proposals of the assistant, and
[decision 137](../../documentation/design/architecture-decisions.md#137-a-process-of-a-holder-can-end-at-each-place) has their reasons.

**The faults.** What a process gives to others goes through a call of the system. So a process of a holder got `SIGKILL` before each of its system calls, one in each
request. [KillAtCall.c](../../test/KillAtCall.c) follows the processes of a server with `ptrace` and sends the signal, and
[HolderKills.jl](../../test/HolderKills.jl) checks the agent, the store and the server after it. It has nine cases:

| Case | The process that ends | Kills, about |
|---|---|---|
| `read`, `list`, `save` | the holder, while it answers `show`, `list` and `save` | 49, 51 and 77 |
| `slow` | the holder, while it answers a large `show` for an agent that takes no bytes | 67 |
| `rest` | the copy that then gives this agent the rest of the answer | 5 |
| `copy` | the holder, while it makes the copy for an edit | 9 |
| `edit` | the copy of the holder for an edit | 234 |
| `next` | the holder that the copy of an edit makes | 9 |
| `start` | the holder that the server makes, for a `show` | 166 |

After each kill these rules must hold: the agent gets one answer; the store has the whole edit or nothing of it; it has the edit after a good answer; one process at most did the
request; the next request gets an answer; and the server has the files and the processes from before. The first run broke them in four ways:

1. **Two answers.** A process ended after the last byte of its answer and before its own end. Then the agent got the good answer, and the fault behind it in the same text. Now the
   server sends a zero byte before the fault, and the command `giulia` takes the fault alone. A program that runs with `giulia run` took the fault for a message, and ended with
   `cannot get memory`. It prints the fault now.
2. **An edit that ran two times.** A holder ended after it made the copy for an edit and before it told the server. Then the copy did the edit, and the server gave the same request
   to a copy of its own. Now the holder first writes a mark into the file that it shares with the server for the reason of a fault.
3. **A lost answer.** When the server closes a connection whose request it did not read to the end, the system gives the client an error after the last byte. The command then ended with
   `cannot read`, and printed nothing of the fault. This was so before the holders. Now it prints the answer.
4. **An answer without an end.** An agent that takes no bytes gets a part of the answer, and no fault, because the server waits for no agent. The command took this part for a good
   answer. Now each answer ends with a line end, and without it the command ends with `the server gave only a part of the answer` and the exit code 100.

One thing stays: a copy whose holder ended before it told the number of the copy has no watch. It ends its work, but the server does not end it when its agent leaves, and the system
keeps its number until the server ends.

**The tests.** The kind `kills` of `test/run-comparisons.jl` has about 90 kills in each round, in all nine cases. HolderTest runs the cases `read` and `copy` with a kill before each call, and
a server that sends an answer in parts and closes the connection early. NewServerTest ends the request of a program that runs. Without the zero byte the case `read` fails, and without
the mark before the copy the case `copy` fails.

**A correction on the same day.** The run on GitHub was red after the land: no kill of a case gave the agent a fault there. The tracer counted the calls of a holder from the
order. The holder can still have calls left from the read before, so the place of a kill moved from run to run. Now it counts from the `recvmsg` that gives the holder the
request to the next one. The new count reached a call of `save` that no kill had reached: a process that ended after it opened the file `hash` and before it wrote into it left
an empty file, and then each later `save` refused the folder. An empty `hash` now means a save that did not end.

**The proof.** The kinds `servers` and `store` found no difference in 10 rounds each with the normal settings, and in 10 rounds each with `GIULIA_HOLDERS=2` and `GIULIA_HOLDER_PAUSE=1`.
8 rounds of `kills`, with 682 kills, and 8 rounds of `instances` found none.

**The measures** with 10,000 functions. The requests of the measures 1, 2 and 7 come from `test/run-measures.jl times`, with a load of 7 to 12 on 32 hardware threads, and each number is the median of 20 or 100. The table
[record.tsv](../../measure/record.tsv) has a row for each of them, so [the plan of the measures](../pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md) carries the limits that do not hold.

| | Measure | Step 5 | Limit |
|---|---|---|---|
| 1 | `list main`, `list main --in main.gl`, `list main position` | 4.4, 4.5 and 9.2 ms | 10 ms, holds |
| 1 | `save` after an edit | 69.3 ms | 50 ms, does not hold |
| 1 | `set --whole` after a change of one function | 146.1 ms | 250 ms, holds |
| 1 | an edit of `wrap`, all others reach it | 43.6 ms | 100 ms, holds |
| 1 | `load` of 10 commits, for each commit | 449.6 ms | |
| 2 | the report of a failed test, `advance` reaches all | 551.4 ms | for information |
| 3 | a small read, `show main wrap` | 1.4 ms less than without a holder | 0.5 ms more, holds |
| 3 | a request in a copy of a holder of about 60 MB | 1.1 to 1.2 ms more | 2 ms more, holds |
| 3 | a request in a copy of a holder of about 160 MB | 3.5 to 3.9 ms more | 2 ms more, does not hold |
| 4 | the memory that the copy has alone at the first look | 24 kB | 512 kB, holds |
| 5 | the first `show main` of a new holder | 307 ms; without a holder 319 ms | the time without a holder, holds |
| 6 | the memory of a holder: new, after 100 edits, after 1,000 reads | 57, 59 and 60 MB | two times a new one, holds |
| 7 | an edit of 100 definitions by code | 139.2 ms, and `set` 78.4 ms: 60.6 ms more | 20 ms more, does not hold |

- **`list main position` holds only on a machine with little other work.** It took 13.1 to 19.0 ms with a load of 70 to 138 (section 10).
- **`save`** has the causes that section 10 names.
- **The report** took 175 ms on 2026-12-18. On 2026-12-22 it takes 482 to 764 ms on five other branches too, so its new time does not come from this step. Nobody looked for the cause.
- **Measure 3** comes from [holder-costs.jl](../../probe/holder-costs.jl). A server with holders and one without get the same small requests one after the other. The request in a copy is a
  `delete` that the server refuses at once. Its extra time is the copy of the table of the pages: `clone3` took 2.1 ms of it for 160 MB. A holder that read its program from the store has 57 MB. A holder has 158 MB only after one
  edit that wrote all 10,000 functions, because each part of them is still in use.
- **A holder that gets no request while another branch gets 200 edits** needs 0.6 to 1.9 ms for its next read, so the texts of other branches cost nearly nothing.

## 12. Risks

- `save` can stay above 50 ms because of the SHA-256 of the language, which needs about 40 ms for the text of 10,000 functions.
- The lists of readers in memory make a holder larger. Step 2 measures how much.
- The reads of a branch wait for each other, because its holder answers them one after the other. The longest one with 10,000 functions is `save`.
- A fault that is no exception, such as a signal in a C function, ends the holder during a read. The next request of its branch waits for a new holder.
- A holder and a next holder end their read of the store with `COMMIT`, without the write of the new versions of the libraries. This is correct only while a holder makes no
  code, as now: it answers the reads, and a copy runs `test` and `explain`.
- The pass of a connection is a new way into a process. The server keeps its own copy of the connection until the read or the copy ends, so it can still
  send the answer about a fault.
- A copy must not use a connection to SQLite that another process opened. Each copy of an edit connects again, as the copies for the tests do.
- The server reads the arguments before a process gets them. An agent that sends its arguments slowly holds a file of the server, but no process.
- Each copy reads the texts that the store got since its holder read the program. A holder that gets only reads for a long time, while other branches write,
  reads more texts for its next request. The pause of 10 minutes bounds it. After 200 edits of another branch, the next read of a program of 10,000 functions took 0.9 to 1.9 ms.
- A request that read its program before a `collect`, and writes after it, writes with the lines from before. This holds without holders too, and no test
  shows it. The count of collects can refuse such a write. This plan does not change it.
