# A holder keeps the program of a branch

> **Status (2026-12-18):** written after three answers of the owner (section 2), and approved by the owner on 2026-12-18, with its five new mechanisms (section 3). Its code starts after step 3 of
> [the system that needs no Julia](the-system-needs-no-julia.md) lands, because both change `runtime/Server.c`, `server/OpenProgram.gl` and
> `test/NewServerTest.jl`. That step changes the start of the server: the code comes from `open_code`, and the server can compile itself and start
> again with `execv` before it takes a request. The table of holders starts empty at each start, so step 2 builds on that code.
>
> **Step 1 is done (2026-12-18), and it stopped the plan** ([section 7](#7-what-step-1-gave)): `list main position`, `save` and the report stay above their
> limits as copies of a holder, and an edit that many functions reach takes 7 times as long. The owner then chose a holder for each branch, and not the server (decision 4). The plan waits for a decision between the proposals 1 and 2 of section 7.

## 1. The goal

The server in the language gives each request a process of its own, which is a copy of the server ([decision 77](../../documentation/design/design-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store)).
The copy starts with an empty program, and reads from the store what it needs. When a request needs the whole program, this read takes most of its time.
Part 7 of step 6 of [the compiler plan](the-compiler-compiles-itself.md) measured it with 10,000 functions, with a load of the machine near 1.5:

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

The owner answered three questions on 2026-12-18:

| | Decision |
|---|---|
| 1 | Each request of a branch starts from the newest program of the branch in a **holder**: a process that keeps this program in memory. Each request is a copy of the holder. This holds for edits and test reports too, and not only for the requests that read the whole program. |
| 2 | A holder ends after 10 minutes without a request, and at most N holders are there at one time. N is a setting of the server, such as 8. A new holder ends the holder that waited longest. |
| 3 | The owner: "We should go on the direction where garbage collection will be implemented soon." The question had three options for the change of a holder after an edit. This plan takes option 1, without the bound that the assistant proposed with it: the request that wrote the new program of a branch becomes its holder, and the old holder ends. The search for free memory of [plan C](the-program-gets-its-memory-back.md) gives the memory of a holder back. |
| 4 | After step 1, on 2026-12-18: a holder for each branch, and not the server. The owner asked whether the server can keep the programs, because another agent makes the garbage collector of plan C. A copy of the server would then copy the programs of all branches for each request: a copy of a process with 1,320 MB, which is 8 programs of 10,000 functions, takes 40 to 59 ms (section 7). |

All other choices in this plan are proposals of the assistant. Section 3 names each new mechanism.

## 3. The design

**New mechanisms** that this plan adds to the server:

1. The server reads the command of a request before a process exists, with `MSG_PEEK`.
2. The server keeps a table of its holders. Until now it keeps only the numbers of files, in the events of `epoll`.
3. A holder makes the copy for a request with `clone` and the flag `CLONE_PARENT`, so the parent of the copy is the server.
4. The server gives a connection to a holder through a socket pair, with `SCM_RIGHTS`.
5. A request tells the server through the same socket pair that it holds a program now, or that a holder is old.

**The path of a request.**

1. The server takes a connection, and waits with `epoll` until the connection has the arguments. A request is its size, the count of its arguments, the
   arguments, and then the input, so the first bytes have the command and the branch. `MSG_PEEK` leaves the bytes in the connection for the process that
   answers.
2. These commands go to the holder of their branch: `set`, `rename`, `delete`, `move`, `bind`, `show`, `test`, `uses`, `list`, `compare`, `run`, `explain`,
   `save`, and `merge` with the holder of its target branch. `branch`, `delete-branch`, `load`, `collect` and a wrong command get a copy of the server,
   as now.
3. The server sends the connection and the file for the fault to the holder. The holder makes the copy with `clone(CLONE_PARENT | CLONE_PIDFD)`, and sends
   the `pidfd` of the copy back. So the copy shares the pages of the holder, and the server watches it as each request now: its end with a fault gives the
   fault answer, and an agent that leaves gives it the signal 9.
4. The copy connects to the store again and starts a transaction of its own, as the copies for the tests and for a run message do now. It answers with
   the program of the holder in place of an empty one.

**A holder.**

- The server makes a holder as a copy of itself, when a request comes for a branch that has none. The holder opens the newest program of the branch,
  loads each thing with its text, and ends its transaction before it waits, so it does not stop a checkpoint of SQLite. The first request waits for it.
- A holder that an edit made also has each question and record that its edit read. So the questions that edits need come with the edits.
- Between two requests, a holder only waits for its socket. A copy writes only into its own pages, so a request does not change its holder.

**The change of a holder.**

- A request that wrote the new program of its branch answers the agent and closes the connection. Then it tells the server that it holds this program,
  and waits as the holder. The server ends the old holder with the signal 9.
- Two edits of one branch at the same time are two copies of one holder. The first one that writes becomes the holder. The second one merges into the new
  program, as decision 77 says, and becomes the holder after it. The server takes a holder only for a program with a larger number than that of the
  holder that it has.
- Each request checks that its branch still has the program of its holder. When another process moved the branch, for example a `load`, the request reads
  the newest program from the store, as now, and tells the server, which ends the old holder.

**The ends of a holder.** The server ends a holder after 10 minutes without a request, with the timeout of `epoll_wait`, and the holder that waited longest
when a new one would be holder N + 1. A holder that ends with a fault gives no answer to anyone. The server removes it, and the next request of its branch
makes a new one. When the server ends, each holder ends, because each one is a child of the server.

**Memory.** A copy shares the pages of its holder, and adds only the pages that it writes. Until plan C, a holder keeps the work memory of each edit
that made it. Decision 2 bounds the count of holders and their age. With plan C, a holder searches for free memory between two requests, as section 5
of plan C says for an instance, and the copies share the pages that the search moved.

**What the language gets:** nothing new. `clone`, `sendmsg` and `recvmsg` with `SCM_RIGHTS`, `recv` with `MSG_PEEK` and the timeout of `epoll_wait` are
calls of C, as the server makes now.

**Rejected:** a holder for each program in place of each branch. An agent asks mostly for the newest program of its branch, and each old program would
need memory. **Rejected:** a request process from the server that gives its connection to the holder, and waits. Each request would need two processes,
and the server could not see the fault of the one that answers. **Rejected:** a holder that reads the changes of each edit from the store. It reads
what the request of the edit had in memory already.

## 4. The steps

- [x] **Step 1: the probe** (2026-12-18, [section 7](#7-what-step-1-gave)). It stopped the plan for a decision of the owner. A probe in C and in the server,
  without the change of the server:
  1. A process that holds a program of 10,000 functions, and the times of `list`, `show`, `save`, `set --whole`, the report of a failed test and an
     edit as copies of it, 20 times each.
  2. `clone` with `CLONE_PARENT` and the pass of a connection: the time from the connection of an agent to the first byte of the answer, with a
     holder and without it.
  3. The memory of a holder after 1, 10 and 100 changes of the holder by edits.

  *Done when* section 7 has the numbers. **If a holder does not bring `list`, `save` and the report under their limits, the plan stops for a decision of the
  owner**, with a profile of the rest. Part 7 found that `make_shown_definition`, which prints each definition, has 33 % of `list main position`, and a
  holder does not remove it.
- [ ] **Step 2: the holders.** Section 3 in the server, with tests: the path of each command, the change of a holder, two edits at the same time, a branch
  that another process moved, the end after the pause and after N.
- [ ] **Step 3: the faults, the proof and the measures.** `SIGKILL` for a holder, for its copy, and for a request that becomes a holder. Section 5 with a
  report in this plan, a new decision in `design-decisions.md`, and `system-anatomy.md`.

## 5. The proof and the measures

**The proof.** The kinds `servers` and `store` of `test/run-comparisons.jl` give the same answers as now. They run with N = 2, so that holders end
often, and with a pause of 1 s in place of 10 minutes. The tests set both with variables of the environment, as `GIULIA_SEED`.

**The measures** with 10,000 functions, for both servers. The limits are proposals of the assistant.

| | Measure | Limit |
|---|---|---|
| 1 | the requests of section 1 | the limits of section 1 |
| 2 | from the connection of an agent to the first byte of the answer, more than without a holder | 2 ms |
| 3 | memory that one copy of a holder has alone at the first look | 512 kB |
| 4 | the start of a holder of 10,000 functions | the time of `show main` now |
| 5 | memory of a holder after 100 changes of the holder by edits | information, until plan C |

## 6. Not in this plan

- The search for free memory: plan C.
- A holder for a program that is not the newest of its branch. A request with `--from` and an older program reads that program from the store, as now,
  and merges into the program of its holder.
- A holder that keeps printed texts, such as each definition for `list`, unless step 1 shows that the limits need it. Then it is a decision of the owner.

## 7. What step 1 gave

Step 1 ran on 2026-12-18, with a load of the machine near 5.6 of 32 hardware threads. The files are in `probe/`: [holder-server.patch](../../probe/holder-server.patch),
[holder-times.jl](../../probe/holder-times.jl), [holder-pass.c](../../probe/holder-pass.c) and [holder-profile.jl](../../probe/holder-profile.jl).

**A fact about the server.** The runtime starts the memory of the server again at each event (`start_run` in `runtime/Machine.c`). So the server itself can
not keep a program between two requests. The holder of the patch is a copy of the server that never returns from its call: it takes each connection itself,
and each request is a copy of it. This is the form of section 3, without the pass of the connection.

**1. The requests as copies of a holder,** with 10,000 functions. Each number is the median of 20 requests. The server starts again before each request after
an edit, so each one is a copy of a holder of the newest program.

| Request | Limit | Copy of a holder | Now |
|---|---|---|---|
| the start of the server | the time of `show main` now | 216.1 ms | 29.3 ms |
| `show main` | | 18.7 ms | 192.9 ms |
| `list main` | 10 ms | 8.6 ms | 90.3 ms |
| `list main --in main.gl` | 10 ms | 10.0 ms | 92.8 ms |
| `list main position` | 10 ms | 16.5 ms | 190.1 ms |
| `show main wrap`, `uses main wrap` | | 3.1 ms, 2.5 ms | 1.3 ms, 1.4 ms |
| an edit of `wrap`, all others reach it | 100 ms | 87.4 ms | 12.6 ms |
| `set --whole`, all others reach `wrap` | 250 ms | 183.5 ms | 192.4 ms |
| from a failed test to its report, `advance` reaches all | 100 ms | 205.5 ms | 198.2 ms |
| `save` after an edit, `advance` reaches all | 50 ms | 149.1 ms | 269.8 ms |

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

- **The edit, 71 ms in the profile.** `update_program!` has 54 % of the time. The edit marks each question in memory that reads `wrap`, and in the holder these
  are the questions of all 10,000 functions. For each one, `load_readers!` reads its readers from SQLite (37 %). The copies for the tests and the compile copy a
  process of 180 MB (24 %). The marks are in the questions, so the first edit writes 56 MB of pages of the holder, which the system must copy first. Without a holder
  these questions are not in memory, so the edit marks none of them.
- **The report, 192 ms.** The traced runs have 77 % of the time: the code of the traced program (`use_code_of_kind!`, 27 %), SQLite (23 %), and the copies
  of processes (12 %). The program of a holder does not change this work.
- **`save`, 162 ms.** The print of each definition from its stored text has 68 % (`make_shown_definition` 44 %, and of it 33 % to read the stored text again),
  the SHA-256 of the files 25 %, and the check of the folder 13 %. The SHA-256 of the language needs about 40 ms for the text of 10,000 functions.
- **`list main position`, 16 ms.** The copy of the holder and the pages that the copy writes have about 70 % of the time, and the search through the texts the rest.

**The stop.** `list main position`, `save` and the report stay above their limits, and an edit that many functions reach takes 7 times as long. So the plan stops
for a decision of the owner, as step 1 says.

**Proposals of the assistant for the decision:**

1. **A holder only for the requests that read:** `show`, `list`, `uses`, `compare`, `save`, `explain`, `run` and `test`. An edit starts from an empty program, as
   now. After it has sent its answer, its process loads the rest of the program and becomes the holder of its branch, which takes about 216 ms. This changes
   decision 1 of the owner. It is the recommendation of the assistant: the reads get 10 times faster, and an edit stays as fast as now.
2. **Each request in the holder, as decided,** with one more step that makes an edit in a holder cheap: the readers of each question in memory, and the marks
   of the questions in one list that a copy writes in a few pages. A probe must show the gain first. The copies for the tests and the compile stay large.
3. **No holder.** Each slow request gets faster where its profile shows the work. Decision 4 of the owner rejects it.

With each of the three, `save` and the report need work of their own, because a holder does not remove it: the printed text of each definition kept in the
store, a SHA-256 that is as fast as one in C, and the code of the traced program kept in the store.

## 8. Risks

- `list` can stay above 10 ms, because the print of each definition stays (step 1 measures it).
- The pass of a connection is a new way into a process. The server keeps its own copy of the connection until the copy that answers ends, as now, so it
  can still send the fault answer.
- A copy must not use a connection to SQLite that another process opened. Each copy connects again, as the copies for the tests and for a run message do.
- The server reads the arguments before a process exists. An agent that sends its arguments slowly holds a file of the server, but no process.
