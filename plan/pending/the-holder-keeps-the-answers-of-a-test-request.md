# The holder keeps the answers of a test request

**State:** the owner approved step 1, the measure, on 2026-12-28, and step 2 with the limit of 2 GB on 2026-12-29, on the branch `holder-answers`. Step 1 is done. Step 2 is in work. The land needs a word of its own.

## The problem

`giulia test <branch> <test> --again` for one test of the navigator needs 9.6 to 15.8 s in the store with all platform tests, each time, and nothing compiles. 91 % of the time goes into the plan of the
request: it looks up the code of each name that the test reaches, reads 54 % from the store, and computes 23 % again. The run of the test needs about 5 %.

A `test` request runs in a copy of the holder. The copy finds the answers in its own memory, and this memory goes away with the copy. Only a `set` gives its memory to the next holder.

**The goal:** the second request for the same test needs at most 2.5 s, also on a computer with other work. The first request stays as slow as now. The first goal was 1.5 s, and the owner changed it on 2026-12-29
after [the numbers of step 2](#the-numbers-of-step-2): the rest of the time needs a new part of the server, and most of the gain is there without it.

## The three ways

| | Memory | Wait of other requests | A fault, a limit or a stop |
| --- | --- | --- | --- |
| **A. The copy becomes the holder,** as after a `set` | the answers stay: 0.5 to 0.7 GB more for this test, and 0.9 to 1.0 GB more for all tests, as [step 1](#the-numbers-of-step-1) measured | none: the old holder answers until the new one takes its place | the copy does not take the place, and the old holder stays |
| **B. The holder makes the plan** before it starts the copy | the same | each read of the branch waits for the plan, 9 s and more at the first time | a fault in the plan is a fault of the holder, which then reads its program again |
| **C. The copy sends its new answers** to the holder | the same, and the message | each read waits while the holder takes them in; the store already gives the same answers, and to read them is most of the time | an incomplete message must change nothing |

**A test can not damage the memory of the holder** in any of the three ways. It runs in the run process, which is a process of its own, and a limit of time or memory ends only that one.

## The recommendation: A

- The way exists for a `set` (`make_next_holder!` in `server/Holder.gl`). The copy gives itself to the server directly after the plan and before the tests run, so a long test delays nothing.
- **Two rules are new.** The server takes a holder with the same program as the one it has, and today it takes only a newer one or a new branch. When two requests plan at the same time, the first one wins, and
  the answers of the other one are lost. That costs time and no correctness. (The proposal said that the last one wins. Then a request with a long plan throws away what all shorter requests beside it added.)
- **The memory needs a limit.** The holder has 740 MB in this store. The copy must first search for free memory, and it does not take the place when it is then larger than the limit.
- **The search comes before the copy takes the place.** After an edit, the next holder takes the place first and searches then. Here the search needs 0.5 to 0.7 s, and each read of the branch would wait for it.

## The numbers of step 1

Measured on 2026-12-29 in the large store (branch with 1,448 tests), with 2 cores and 4 GB for the server. The process of the request made the plan, searched, made the same plan again from the answers that it kept, and
searched again. No test ran. Each row with two numbers has two measures or more. The memory is all that the process has, with the 738 MB of the holder.

| | Holder before | First plan | Memory after it | Search | **Memory that stays** | Second plan |
| --- | --- | --- | --- | --- | --- | --- |
| one navigator test, the holder only read the program | 738 MB | 9.1 to 9.4 s | 2,081 MB | 0.5 s | **1,254 MB** | **0.4 s** |
| all tests, the holder only read the program | 738 MB | 16.5 to 18.5 s | 2,777 MB | 0.7 s | **1,678 MB** | **1.3 to 1.5 s** |
| one navigator test, after a `set` | 621 MB | 8.7 s | 2,259 MB | 0.5 s | **1,313 MB** | **0.4 s** |
| all tests, after a `set` | 626 MB | 12.7 s | 2,728 MB | 0.6 s | **1,637 MB** | **1.2 s** |

- **About 60 % of the new memory of a plan is garbage:** 827 of 1,343 MB for one test, and 1,099 of 2,039 MB for all tests.
- **A `set` does not help enough.** The holder after a `set` has 257,000 answers in place of 35,000, but the plan of the navigator test still needs 8.7 s.
- The first plan after the start of the server needed 14.5 and 16.1 s for the navigator test. The table does not have these two measures.
- The time from the request to its answer was 10.4 to 10.8 s for the navigator test, with both plans and both searches.

**The limit: 2 GB for a holder, after the search, as a setting of the server.** All tests of the largest store then stay (1.7 GB), with about 20 % of room. With 1.5 GB, only one test or a few would stay. A
server has at most 8 holders and ends each one after 600 s without a request. So the holders need at most 16 GB, and that needs 8 branches whose tests all ran in the last 10 minutes. Without the change, 8 holders of
this store need about 6 GB. Above the limit nothing fails: the old holder stays, and the next request is as slow as now.

**Rejected:** a plan that the store keeps for each test. Each edit changes a part of it, and the store then writes 170,000 names again.

## The steps

1. ~~Measure how much memory stays after a search, for one test and for all tests~~ (done on 2026-12-29), and set the limit with the owner: 2 GB (done on 2026-12-29).
2. Build way A, with a test for a request that a person stops, for two requests at the same time, and for an edit during a test. (The code, the documents and the tests are written; [what the work decided](#what-step-2-decided).)
3. *Done when* the second request needs at most 2.5 s in the large store (reached: 1.9 to 2.4 s), a read never waits for a plan (reached), and the exact measures have a row for it. The row is in the group `repeated-tests`, and its record comes with the exact run before the land.

## What step 2 decided

- **The setting is `GIULIA_HOLDER_MEMORY`,** in megabytes, with 2048 as its default. It counts only for a holder that takes the answers of a `test` request. The next holder of an edit has no limit, as before.
- **A plan with fewer than 1,000 new answers makes no next holder.** To compute so many answers takes about 40 ms, and a repeated request has almost none.
- **The request searches for free memory before it makes the copy,** when it has 128 MB more than its holder had after its last search, or when it is over the limit. When its holder alone is over the limit, it does not search.
- **Named tests get their plan before the copy that runs them,** as all tests did already. Only another safety level still makes its plan in the copy, and keeps nothing.
- **A copy that becomes the holder leaves the request with an exception,** `HolderStart`, because the plan is deep in the calls of the request.
- **The tests:** four in [HolderTest.jl](../../test/HolderTest.jl) for the kept answers, the limit, a test that runs while other requests and an edit come, and two requests at the same time. The kills before
  a system call have the new holder too. A test that reaches 700 functions of one line has fewer than 1,000 new answers, so the programs of the tests have 1,000 functions for each test. The file is at 89 % of its limit.
- **The first build of the compiler in the exact measures waits up to 600 s,** because 30 s are not enough on a machine with much other work.

## The numbers of step 2

Measured on 2026-12-29, 15:28 to 15:42, with the commit 380d3c082, in the store that the server made its tables for itself. The job had 3 cores and 8 GB, and the machine had a load of 13 to 24. The compiler was new to the store, so the first request checked the program and compiled 155,718 functions in 392 s. It is not
in the table.

| The request | Time | Instructions | The holder after it |
| --- | --- | --- | --- |
| one navigator test, the first request with a new holder and all code in the store | 5.9 s | 18.8 G | |
| the same test again, three times | 2.2, 1.9 and 1.9 s | 10.3 G | 879 MB |
| the same test after a `set`, two times | 2.4 and 1.9 s | 8.9 and 10.4 G | |
| all tests (1,457 ran), the first request with a new holder | 63.1 s | | 1,245 MB |
| all tests again, two times | 54.5 and 52.4 s | 442 and 454 G | 1,245 MB |
| a `set` of a new test, the holder before it comes from a `set` | 15.2 s | 74.5 G | 409 MB when it reads the program again |
| the same, the holder before it comes from the navigator test | 13.3 s | 68.7 G | 1,041 MB |
| the same, the holder before it comes from all tests, and once more | 12.6 and 10.7 s | 59.6 and 67.1 G | 1,281 and 1,284 MB |

- **The goal of 2.5 s is reached under this load,** and the first goal of 1.5 s was not. The request needs about 2.0 s of the processor, in one process. An earlier measure with less other work gave 1.57 s.
- **The memory stays below the limit of 2 GB** in each case.
- **A `set` is not slower after many tests.**
- **A read does not wait:** 500 reads beside the first request for all tests had a median of 11 ms and at most 32 ms.
- **While the tests run, the garbage of the reads stays.** The holder can search only when no process shares its memory. All tests ran for 133 s, 1,103 reads came, and the holder had 2,450 MB at the end. It was so before for a holder
  whose request runs long. The limit counts when the holder takes its place.
- **A repeated request spends its time so,** from 2,604 samples of two requests with the commit 380d3c082, for a request of 2.0 s:

  | Part | Share | Time |
  | --- | --- | --- |
  | make the names of the 123,000 functions that the test reaches, for the text of an error (`make_run_names`) | 33 % | 0.7 s |
  | walk over these functions (`find_reached_slots`) | 23 % | 0.5 s |
  | ask the store for the place of the code of each one (`use_code_for!`) | 15 % | 0.3 s |
  | the rest, with the run of the test | 29 % | 0.6 s |

  30 % of all samples are in the system, spread over these parts. Without the names, the request needs about 1.3 s, which is calculated. **Not chosen now:** the owner decided on 2026-12-29 to finish this plan without more work on the time. The kept builds of
  the plan "a build copies what did not change" hold the same three lists for an executable.
- **Two rules for a trial with a copy of a large store,** after three wrong comparisons on 2026-12-29:
  - A trial does not write `user_version` with a number of its own choice, so that the server keeps rows of another form. To start without old answers, it writes a number that no server has, and the server makes its tables again.
  - A trial does not change the run process without a new seed. The start sees another maker of the seed and compiles the branch `server` of the store, which holds an older source, so the trial measures that server. The script compares `server/code` of
    the store with the seed of the commit before and after each request.
- **The random comparisons pass:** 16 kinds with 84 rounds and no difference, on 2026-12-29. The limit of 1,000 new answers was 1 in them, so each `test` request with a new answer made a next holder.
- **The near tests pass:** 42 files with 19,594 checks, with the merge of the build that sorts only its new records and the seed of both.
