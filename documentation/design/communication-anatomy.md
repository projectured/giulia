# The processes and how they talk

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [system-anatomy.md](system-anatomy.md)

Giulia is many small processes. This document lists each way in which two of them talk: who starts whom, through what they send, and in which
form. It also lists the files that more than one process uses, with their locks. Read it before you add a process, a message or a file.

![The processes of the server in the language and how they talk](diagrams/processes.svg)

## The form of a message

Two forms cover each message:

| Form | Where | What it is |
| --- | --- | --- |
| text | between an agent and a server | The request is the arguments of the command line, the input when the command reads it, and the working folder of the agent. The number of these texts is negative, and a server refuses a request with a positive number: it comes from an older `giulia`, which sends no folder. The answer is one byte, `0`, `1` or `r`, and then JSON or a text, which ends with a line end. When the process of a request ends too early, the server sends a zero byte and the answer with the fault, which takes the place of all before it. |
| numbers | between a server and a run process, and between the processes of a server | 64-bit numbers. A text is the number of its bytes and then the bytes. The head of the C file or of the `.gl` file of the receiver lists the numbers. |

## Who talks to whom

| From | To | Through | What goes |
| --- | --- | --- | --- |
| client | server | the socket file `socket` in the folder of the store | a command, and its answer ([Client.c](../../runtime/Client.c)) |
| server in Julia | compiler | a call of machine code in the same process | the arguments and the result of a function of the compiler ([CompilerMachine.c](../../src/CompilerMachine.c)) |
| a server | LLVM, SQLite | the library, in the process | a text for LLVM and an object file; queries |
| a server | `giulia run-tests`, `run-functions`, `compare-test-runs` | the input and the output of the new process | the header, a slot and a place for each entry of the program table, the tests; then an answer for each test, with its [questions about files](../package/runtime/runtime.md#the-inputs-of-a-test) and their keys. The folder of the agent is an argument of the command line. The standard output of the program that runs there goes to `/dev/null`. |
| run process | a copy for each test | `fork`, and memory that both share | the marks of the functions that ran, and the new rows of the table of selections, which are known after each outcome |
| a server | a program that runs | the connection of the command `giulia run`, which stays open | at the start the state and the code file; then a message for each new program, with the entries that changed. The program answers each message with one byte. |
| a server | git | processes of the command `git` | commits and files, for `load` |

Only the server in the language has the next ways:

| From | To | Through | What goes |
| --- | --- | --- | --- |
| server | holder of a branch | a pair of sockets | `MESSAGE_REQUEST` with the connection of the agent, which goes with `SCM_RIGHTS`; `MESSAGE_END` |
| holder, or a copy of it | server | the same pair | `MESSAGE_READY`, `MESSAGE_STARTED`, `MESSAGE_ANSWERED`, `MESSAGE_TAKEOVER`, `MESSAGE_STALE`, `MESSAGE_INSTANCE`, `MESSAGE_EXCHANGE` ([Holder.gl](../../server/Holder.gl)) |
| server | instance | the control socket of the instance, a pair of sockets | `MESSAGE_END`, and `MESSAGE_PLACE` with the new name of the instance |
| instance | server | the same pair | `MESSAGE_BRANCH` after an update to another branch. The server also sees the end of the instance here |
| server | the process of a request | a file that stands for the process (`pidfd`), in `epoll` | the end of the process. A second file holds the reason of a fault. |
| request | compile processes | `fork`, and a file in memory whose place all of them share | the list of the functions. The place of the file is the count of the functions that a process took. |
| compile process | request | a file in memory for each process | the place of each function in the list, and its block. The blocks go into the code file. |
| request | instance | the socket file `instances/<name>` | a request of the instance, and its answer. One connection at a time. ([InstanceRun.c](../../runtime/InstanceRun.c)) |
| instance | the copy of the holder of the request | the same connection | during the code, a question of a tool with the words of a command, and its answer with JSON; after the answer of a request with an edit, the word `KEEP` or `DROP` of the copy ([instance.md](../package/runtime/instance.md#code-that-reads-and-changes-the-program)) |
| instance | its backup | `fork`, and a pipe | `d` when the code ended well, or `f` with the outcome, the time and the fault: its kind, two numbers and a text; `w` before the answer of a request with an edit |
| instance | a copy of it | `fork` | all its variables and its program. The copy gets its two sockets, which the request gave the instance as files, and answers the request |
| server | instance | a pair of sockets | the end of the instance |
| a request that adds or moves a branch | each request of `run` | the file `news`, which the requests watch | one byte: "look at your branch" |
| keeper | the store | a watch of the file `store.sqlite-wal` | 10 s after a change, or when the log has 64 MB, the keeper brings the log into the database |

## The files that processes share

| File | Who writes | Who reads | Lock |
| --- | --- | --- | --- |
| `store.sqlite` and its log | each request, in one transaction | each request, from one state | the locks of SQLite. The server in Julia has one lock in its process for the store. |
| the code file | a process that compiles puts a block behind the last one | each run process maps it | a shared lock (`flock`) by each process that can call its code. `collect` deletes or writes over code only when nobody can call it. |
| `lock` | the server in the language | | an exclusive lock: one server for each store |
| `saves` | | | an exclusive lock: one `save` at a time writes into folders |
| `runs/<hash of the branch>` | | | a shared lock by each program that runs with the branch. `delete-branch` refuses while one holds it. |
| the table of the holders | the server in the language | the server | none. It is a file in memory that only the server uses. |

[store.md](../package/server/store.md#the-folder-of-a-store) lists each file of the folder of a store.

## What a process shares with its copy

Most processes of Giulia are copies of another one, made with `fork` or `clone`. A copy shares each page of memory that neither of the two
writes. The design uses this in five places:

| Copy | What it shares | Why |
| --- | --- | --- |
| a request of the server in the language | the loaded LLVM and SQLite, and the program of the holder | a request loads no library and reads from the store only what the holder does not have. The copy of a holder with 170 MB takes 1.6 to 1.7 ms. |
| a test | the program table and the mapped code | a test that crashes ends alone, and the next test starts from the same state |
| the backup of an instance | the variables before the request | a request that fails changes nothing |
| a copy of an instance that lives on | the variables, the program table and the mapped code | an agent tries an edit, or many versions, on values that took long to make |
| the next holder | the program that the edit wrote | the next request of the branch does not read the store |

A search for free memory moves no value out of a page that a copy still shares, so the copy costs little memory
([decision 97](architecture-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)).

## A new way to talk

A new process, a new message and a new file that two processes use get a row in the tables of this document, in the same commit as the code.
The head of the file of the receiver lists the numbers of a new message.
