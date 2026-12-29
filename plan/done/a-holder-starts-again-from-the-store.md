# A holder starts again from the store

> **Status (2026-12-29):** closed, and not built. The measure is done, which the owner asked for on 2026-12-24. The last measure of section 5 shows that a new holder is no repair of a stop at the limit of the memory. For the memory of a holder that waits, **the owner** approved another way on
> 2026-12-29: each holder has a limit of 2 GB ([the holder keeps the answers of a test request](../pending/the-holder-keeps-the-answers-of-a-test-request.md)).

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

## 5. What a program with 36,356 definitions showed

On 2026-12-26 a second `set` of a whole program with 36,356 definitions stopped at the limit of 4 GB, in a store where the first one ended. The text is that of an editor with its library, 21 MB. The numbers are
of one run each, with 2 processors and beside other work.

**The live memory of the server at the end of each part,** on `main` (7e2a2de20):

| Part | First `set` | Second `set`, by a copy of the holder | Second `set`, after a new start |
|---|---|---|---|
| the program is open | 41 MB | 1,070 MB | 268 MB |
| the text is read | 391 MB | 1,089 MB | 310 MB |
| the first check ends | 783 MB | stopped, at 1,169 MB | 665 MB |
| the edit is checked | 811 MB | | 675 MB |
| the program is written | 886 MB | | 681 MB |
| the answer is made | 1,189 MB | | 1,055 MB |
| most pages in use at a search | 2,806 MB | 4,096 MB, the limit | 4,031 MB |

**The cause was not the size of the program in memory.** At the stop, 1,169 MB lived. 2,464 MB were pages with only 72 MB of live values, which the search could not empty: an old object of the holder pointed to each of these
values, and a part of the page of this object was still shared with the holder. After a new start, 1,569 MB of pages with 48 MB of live values stayed for the same reason.

**The repair** is in the search, and it changes no rule of a holder: a pointer keeps its value in place only while the 4 KB with the pointer are shared, and not the page of 64 KB
([decision 97](../../documentation/design/architecture-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)). Three `set` requests in one store then end, and the first two answers have the same
bytes as without the repair:

| | Time | Most pages in use at a search | Most pages that stay after a search | Live in the next holder |
|---|---|---|---|---|
| first `set` | 199 s | 2,679 MB | 1,464 MB | 1,050 MB |
| second `set` | 81 s | 3,071 MB | 1,710 MB, before 4,094 MB | 1,188 MB |
| third `set`, back to the first text | 34 s | 3,430 MB | 1,928 MB | 1,134 MB |

The repair does not make the first `set` faster. Four more runs in turn took 244 and 239 s before it, and 254 and 224 s with it. A server that starts, reads the library and does this `set` runs 2,244 billion instructions
before it and 2,228 billion with it, 0.7 % fewer.

A search starts when the run took as many bytes as lived after the last one, so the pages in use before a search are about the sum of the two.

**What this says about P1.** A holder that starts again has 268 MB of live values in place of 1,070 MB. But its next large `set` took 151 s, and a copy of the old holder needs 81 s, because the new one reads its answers from
the store. It came as near to the limit as before the repair. So P1 saves memory while the holder waits, and it is no repair of this stop.
