# A holder keeps the program of a branch

> **Status (2026-12-18):** written after three answers of the owner (section 2), and approved by the owner on 2026-12-18, with its five new mechanisms (section 3). Its code starts after step 3 of
> [the system that needs no Julia](the-system-needs-no-julia.md) lands, because both change `runtime/Server.c`, `server/OpenProgram.gl` and
> `test/NewServerTest.jl`. That step changes the start of the server: the code comes from `open_code`, and the server can compile itself and start
> again with `execv` before it takes a request. The table of holders starts empty at each start, so step 2 builds on that code.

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

- [ ] **Step 1: the probe.** A probe in C and in the server, without the change of the server:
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

Not done yet.

## 8. Risks

- `list` can stay above 10 ms, because the print of each definition stays (step 1 measures it).
- The pass of a connection is a new way into a process. The server keeps its own copy of the connection until the copy that answers ends, as now, so it
  can still send the fault answer.
- A copy must not use a connection to SQLite that another process opened. Each copy connects again, as the copies for the tests and for a run message do.
- The server reads the arguments before a process exists. An agent that sends its arguments slowly holds a file of the server, but no process.
