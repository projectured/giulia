# The holder keeps the answers of a test request

A proposal. Nothing of it is built, and the owner did not decide it yet.

## The problem

`giulia test <branch> <test> --again` for one test of the navigator needs 9.6 to 15.8 s in the store with all platform tests, each time, and nothing compiles. 91 % of the time goes into the plan of the
request: it looks up the code of each name that the test reaches, reads 54 % from the store, and computes 23 % again. The run of the test needs about 5 %.

A `test` request runs in a copy of the holder. The copy finds the answers in its own memory, and this memory goes away with the copy. Only a `set` gives its memory to the next holder.

**The goal:** the second request for the same test needs about 1 s. This is an estimate: the parts of the profile outside of the plan need about 1.1 s. The first request stays as slow as now.

## The three ways

| | Memory | Wait of other requests | A fault, a limit or a stop |
| --- | --- | --- | --- |
| **A. The copy becomes the holder,** as after a `set` | the answers stay: at most 1.0 GB more for this test, measured with the garbage of the request | none: the old holder answers until the new one takes its place | the copy does not take the place, and the old holder stays |
| **B. The holder makes the plan** before it starts the copy | the same | each read of the branch waits for the plan, 9 s and more at the first time | a fault in the plan is a fault of the holder, which then reads its program again |
| **C. The copy sends its new answers** to the holder | the same, and the message | each read waits while the holder takes them in; the store already gives the same answers, and to read them is most of the time | an incomplete message must change nothing |

**A test can not damage the memory of the holder** in any of the three ways. It runs in the run process, which is a process of its own, and a limit of time or memory ends only that one.

## The recommendation: A

- The way exists for a `set` (`make_next_holder!` in `server/Holder.gl`). The copy gives itself to the server directly after the plan and before the tests run, so a long test delays nothing.
- **Two rules are new.** The server takes a holder with the same program as the one it has, and today it takes only a newer one or a new branch. When two requests end at the same time, the last one wins, and
  the answers of the other one are lost. That costs time and no correctness.
- **The memory needs a limit.** The holder has 740 MB in this store. It must first search for free memory, as after an edit, and it does not take the place when it is then larger than a limit. The limit
  needs a measure: how much of the 1.0 GB is garbage.

**Rejected:** a plan that the store keeps for each test. Each edit changes a part of it, and the store then writes 170,000 names again.

## The steps

1. Measure how much memory stays after a search, for one test and for all tests, and set the limit with the owner.
2. Build way A, with a test for a request that a person stops, for two requests at the same time, and for an edit during a test.
3. *Done when* the second request needs at most 1.5 s in the large store, a read never waits for a plan, and the exact measures have a row for it.
