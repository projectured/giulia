# An instance takes new code after a `collect`

> **Status (2026-12-24):** in work on the branch `collect-keeps-instances`. The owner agreed on 2026-12-24 to the work on a branch. The design is a proposal of the
> assistant. The land needs the word of the owner.

## 1. The goal

An instance is a process with variables that an agent built up, sometimes for minutes. Today, one `giulia collect` of any agent makes each instance of the store useless:

```
giulia start main work
giulia evaluate work "table = make_table(20)"
giulia collect
giulia evaluate work "length(table.rows)"
    today:    collect wrote a new code file after the start of the instance, so the instance can not take new code; start a new instance
    expected: 20
```

`start` of a new instance loses the variables. After this plan, `evaluate`, `update` and `copy-instance` work after each `collect`.

## 2. The cause

The code of all functions of a store is in one file, `code-1`. An instance has this file in its memory, and the numbers of the places in it. When `collect` deletes a block, it writes the blocks
that stay into a new file, `code-2`, where each block has another place. The old file stays for the processes that use it, but the store has only the places of the new one. So new code for
the instance would have places in a file that the instance does not have.

## 3. The design

**While an instance lives, `collect` keeps the code file.** It deletes the rows of the blocks that nobody needs, as before. The bytes of these blocks stay in the file. The first `collect`
without an instance writes the new file, also when it deletes no row itself.

1. **Which `collect` keeps the file:** one whose list of kept programs has a program of an instance. The list has the program of each instance that answered, and the program of each row of
   `kept` with the reason `instance`. The transaction of `collect` checks the rows again ([decision 202](../../documentation/design/architecture-decisions.md#202-a-request-that-gives-a-program-to-an-instance-gives-it-a-row-first)). So an instance
   that starts beside a `collect` has its row in this list, or it reads the number of the file after the transaction.
2. **Which `collect` writes a new file:** one without such a program, when the file is larger than the blocks of the store need. Today the condition is that this `collect` deleted a
   block. With the old condition, the space of a `collect` beside an instance would stay until another block goes away.
3. **New code goes to the end of the file,** and not behind the last block that the store knows. A request can start in an instance after the instance answered `collect`. Then `collect` deletes the
   rows of the code that this request runs, and a write to its places would change the code while it runs. A test shows it: with the old place, the request ends with a crash. The code
   of a closure in a variable is not such a case, because each request that calls it makes this code again.
4. **The answer says what waits:** `"unused_code": {"bytes": 8192, "instances": ["work"]}`. The field comes only when `collect` kept a file with unused space because of an instance. So an agent
   sees which instances keep the space.
5. **The refusal in `evaluate` and `update` stays,** as a check that costs nothing. No order of the commands reaches it.

| Case | What happens |
|---|---|
| An instance gets SIGKILL. | Its socket has no process, so it does not answer, and the next `collect` writes the new file. |
| The server stops. | Its instances end with it. The next `collect` writes the new file. |
| A request that starts an instance dies after its row. | The next `collect` that has the lock of the folder alone deletes the row and writes the new file. |
| A request dies while it writes blocks. | The file has bytes without a row. New code goes behind them, and the next `collect` without an instance removes them. |
| An instance runs a request. | `collect` is refused, as today. |
| `giulia run` runs a program. | No change: it takes the new file with the next program of its branch. |

**What it costs:** the unused blocks use disk space as long as an instance lives. An instance that lives for days, with many edits and collects, keeps all of them.

| Rejected | Why |
|---|---|
| The instance takes the new file beside the old one. | This is decision 14 of [the plan of the live program](a-live-program-takes-a-changed-struct.md), for an instance that lives for days. It changes the run process: each entry of its table then needs the file of its place. This plan does not prevent it. |
| `collect` keeps the old places in the new file. | The new file is as large as the old one, and a request must still know that both files agree. |
| A free place in the file takes new code. | The store can not know whether an instance still runs the code there. |
| `collect` is refused while an instance lives. | An agent that forgets an instance then stops the deletion of the programs for all others. |
| The lock of the code file says whether to keep it. | A test and each request have this lock too, so a `collect` beside them would keep the file without a need. |

## 4. The steps

1. **Done.** The code, with a test for each row of the table of the cases, and for a write behind the last block of the store.
2. **Done.** The random comparison `instances` makes a `collect` before a third of its requests. The rules of the next request hold too: 10 rounds with 150 requests and 58 collects have no difference.
3. **Done.** The documents: decision 213 with a line in decision 80, `store.md`, `server.md`, `instance.md`, `agent-tools.md`, `debugging-guide.md`, `testing-guide.md`.
4. The checks:
   - **Done:** all test files without `KeptAnswerTest`, which needs 6 GB, and the comparisons `collect` with 6 rounds and `servers` with 2 rounds, without a difference.
   - `CloneTest` uses 15.2 % of the budget, which is over its limit, because the server is another one than that of the seed. So the branch goes into the next entry that makes a seed.
   - With this entry: the seed, `CloneTest`, `KeptAnswerTest` and the exact measures.
