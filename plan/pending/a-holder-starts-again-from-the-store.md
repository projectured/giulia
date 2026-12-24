# A holder starts again from the store

> **Status (2026-12-24):** a proposal of the assistant, **not approved**. The measure is done, which the owner asked for on 2026-12-24. No step starts before the owner approves this plan.

## 1. The goal

A holder keeps the newest program of a branch in memory ([server.md](../../documentation/package/server/server.md#a-holder)). On 2026-12-24 the owner said that the server probably must release the parts that nobody
needs soon, because the store keeps them and can give them back. This plan answers one question: **how much memory does a holder need less when it forgets what only the store must know?**

## 2. What the measure showed

The program is the compiler, with 2,211 functions that an edit can change. Each series has 300 edits of one function, and each edit gives the function a new body. In the series with a test, the test reaches
many functions, so the edits also make machine code. On 2026-12-24, beside other work:

| Series | After the first `set` | After 300 edits | After 200 more reads |
|---|---|---|---|
| no test, no pause | 121 MB | 127 MB | 168 MB |
| no test, a pause of 0.3 s | 121 MB | 128 MB | 168 MB |
| a test, no pause | 147 MB | 180 MB | 167 MB |
| a test, a pause of 0.3 s | 147 MB | 153 MB | 195 MB |

**A holder does not grow with the edits.** It goes up and down by about 30 MB between two searches for free memory. The values that live grew from 97.6 to 98.1 MB in 300 edits.

**A new holder is much smaller.** After each series, the server started again and read the same program from the store:

| | The old holder | A new holder |
|---|---|---|
| After the first read | – | 39 to 40 MB |
| After one more edit | 154 to 181 MB | 43 to 71 MB |
| After 200 reads | 167 to 195 MB | 61 to 87 MB |

The first read of the new holder took 213 to 250 ms. Its first edit without a test took 34 to 36 ms, and that of the old holder 39 to 48 ms. These two edits change different functions.

So about half of the memory of a holder is there because this process checked the whole program itself. Nobody measured yet which values these are.

**What the numbers do not say:** a busy machine can keep the next holder from its search, and then it grows with each edit. That is another fault, and the branch `holder-search` repairs it.

## 3. The proposal

| | Proposal | Rejected |
|---|---|---|
| P1 | After a large check, and above a limit, the next holder is a new process that reads the program from the store. | The holder drops the parts that nobody used for long. Then each part needs a note about its last use, and the values that stay lie between free places. |
| P2 | The start happens when no request waits, so no request pays the 250 ms. | At the next request: it is simpler, but an agent waits. |

## 4. The steps

- [ ] **Step 1: a probe.** Which values make the difference between the old and the new holder, and the same measure with 9,200 functions. When the difference is one kind of value that nobody needs, the holder
  only drops this kind, and P1 falls away.
- [ ] **Step 2: the design and the build,** after a word of the owner about the result of step 1.
