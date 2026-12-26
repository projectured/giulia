# A `collect` changes no program that stays

> **Status (2026-12-26):** approved by the owner on 2026-12-25 ("Yes, I approve the plan. Yes to question 1 and yes to question 2."). Step 1 is on `main` since
> 2026-12-26 (122120b7a). Steps 2 to 4 wait until the JSON editor is an executable. The design and the proposals of section 3 are the assistant's, and the owner approved them with the plan. "Giulia coordinator" checked the plan against the roadmap, the decisions and the
> other plans on the same day. Each land needs a word of the owner.

## 1. The goal

On 2026-12-25 the owner said: "a program is also immutable". An edit and a merge keep this rule: each one writes a new program and changes no old one. **`collect` breaks it.** It writes
rows of programs that stay again, so a request that read a part of such a program before can not read the rest of it after.

Fault 87 came from this. A test read a function while a `collect` ran, and the server gave a wrong result and kept it. The branch `collect-beside-request` repairs that fault: a request
keeps its state of the store until its end. The rule itself stays broken, and the code around it stays complicated.

This plan gives the store one rule:

> **A program never changes. A `collect` only deletes rows, and only rows that no program that stays reads.**

## 2. What `collect` does today

Alice changes `wrap` three times, and `main` is the third program. Nobody needs the programs 1 and 2:

```
programs:  number | parent | line          changes:  thing | program | line | version
           1      | 0      | 1                       wrap  | 1       | 1    | "x + 1"
           2      | 1      | 1                       clamp | 1       | 1    | "min(x, 9)"
           3      | 2      | 1                       wrap  | 2       | 1    | "x + 2"
                                                     wrap  | 3       | 1    | "x + 3"
```

The changes of a program are only what differs from its parent. A **line** is a row of programs that follow each other. To read `clamp` in the program 3, the server takes the newest row
of `clamp` in the line 1, up to the number 3.

| | Today | With this plan |
|---|---|---|
| `programs` | the row of 3 gets the parent 0 and the line 3 | the rows of 1 and 2 go away, and the row of 3 stays as it is |
| `changes` | the rows of 3 are deleted, and `clamp` and `wrap` are written again for 3 | the two old rows of `wrap` go away. `clamp` of the program 1 stays, because 3 reads it. |
| a request that read `wrap` of 3 before and reads `clamp` now | It looks in the line 1, which has no row any more, so `clamp` does not exist. | It finds `clamp`. |

**All places that break the rule today** ([Collect.gl](../../server/Collect.gl) and [SavedOrigins.gl](../../server/SavedOrigins.gl), at 4dcc9c27e):

| | What changes in a program or a check that stays | Where |
|---|---|---|
| 1 | its rows of `changes`: deleted, and written again as joined ones | Collect.gl:485 to 498 |
| 2 | its `parent` and its `line`, and the line in its `changes` | Collect.gl:503 to 512 |
| 3 | its rows of `origins`: they name the nearest programs that stay | Collect.gl:519 to 528 |
| 4 | the same for a check: its `states`, its `parent` and its `line` | Collect.gl:689 to 714 |
| 5 | a new row of `origins`, when the store gets a program that an older entry waits for | SavedOrigins.gl:300 to 318 |
| 6 | the line of a new program, which it gets one command after its row, in the same transaction. Nobody can see this, but it is an `UPDATE`. | StoreWrite.gl:47 and 60 |

## 3. What this plan proposes

All of these are proposals of the assistant, which the owner approved with the plan on 2026-12-25. They change only the server in the language.

| | Proposal | Rejected |
|---|---|---|
| P1 | **`collect` only deletes** in `programs`, `changes`, `origins`, `checks` and `states`. It has no `UPDATE` and no `INSERT` there. | Each request holds its program with a lock. Then a `collect` waits for long tests, or a test waits for a `collect`. |
| P2 | **A program that is gone has no row in `programs`.** Some of its rows in `changes` and `origins` can stay, because a program that stays reads them ([section 4.1](#41-which-rows-stay)). | A mark for a program that is gone. Each query about programs must then look at the mark, and the `collect` of an older server does not know it. |
| P3 | **A new table `lines` says where each line starts:** the line, the program from which it goes on, and the line of that program. Its row comes with the first program of the line and never changes. | `read_line` finds this in the rows of `programs`, as today. When the first program of a line is gone, all older changes then disappear without an error. |
| P4 | **A row of `changes` goes when no program that stays, and no start of a line that stays, is between it and the next row of the same part in its line.** | Only rows that no program can see in any way. The model kept 27 % more rows than today with the simple rule, in programs of only 6 definitions. Step 2 measures a real store. |
| P5 | **A new line also takes the rows of the small lines before it,** up to the last line that has at most 2 times the rows of the lines after it. The program that starts the line is new, so this changes no old one ([section 4.2](#42-the-number-of-the-lines)). | No rule: only a `collect` makes fewer lines today, so their number would then grow for ever. Also rejected: only the oldest branch goes on with a line. With one agent, `main` then gets a line for each merge. |
| P6 | **The entries of `origins` never change.** The entries of a program that is gone stay, as long as a program that stays was made from it. | An entry names the nearest programs that stay, as today. The owner decided it ([section 8](#8-what-the-owner-decided)). |
| P7 | **A computed table `near_origins` makes the search for the start of a merge fast.** It has what `origins` has after a `collect` of today. The write of a program adds its entries to both tables, and `collect` computes this one again, as it does with `users` and `places`. | No such table. The search then reads the whole history, also after a `collect` ([section 5](#5-what-is-measured)). |
| P8 | **What the store learns later about a program goes into a table of its own,** `found_origins`. It only grows. | `origins` can grow for a program that exists. The owner decided it ([section 8](#8-what-the-owner-decided)). |
| P9 | **The rule for checks is the same as for programs,** with a computed table `check_lines`. | Only programs keep the rule. A holder then still starts again after each `collect`, because it reads the checks too. |
| P10 | **SQLite itself refuses a change:** a trigger on `programs`, `changes`, `origins`, `lines` and `found_origins` stops each `UPDATE`. | Only a test that reads the text of the server. It does not see a query that the code puts together. |
| P11 | **A request keeps its state of the store,** as `collect-beside-request` built it. | Only this plan. A `collect` can still delete the program that a running request reads, when its branch moved. |

## 4. The design

### 4.1 Which rows stay

`collect` finds the programs that stay as today: the program of each branch, of each instance and of each commit of git, each program in `kept`, and each program from which a merge of two
of these can start. Then it deletes:

| Table | A row stays when |
|---|---|
| `programs` | the program stays |
| `lines` | a program that stays reads this line |
| `changes` | a program that stays, or the start of a line that stays, is between this row and the next one of the same thing and part in its line. A row that says "the thing is deleted" has the same rule. |
| `origins`, `found_origins` | the program stays, or a program that stays was made from it |
| `checks`, `check_lines`, `states` | as the tables above, for the checks of the programs that stay |

**The new tables are in two groups** ([store.md](../../documentation/package/server/store.md#the-two-kinds-of-tables)):

| Table | Group | Why |
|---|---|---|
| `lines` | data | The parents of a line can be gone, so nobody can compute it again. A new version of Giulia must never throw it away. |
| `found_origins` | data | Nobody can find out again what came later. It holds the long number of the definition as a text, and not the number of a text, because a new version deletes texts. |
| `near_origins`, `check_lines` | computed | They come from `origins`, `found_origins` and `programs`, and from the checks. |

**A number that comes back does no harm.** The number of a deleted program is never used again. The small number of a deleted function can come back, but an entry names a definition by its long number.

**A person sees that a program is gone** as today: a command that names it says that the store does not have it.

**A new program never goes on with a line behind another start.** Two programs can read one line up to different numbers. When the program with the larger number is gone, the other one looks
like the last one of the line, but the start of another line can still need the rows behind it. So `add_to_line!` also looks at the starts in `lines`. The model shows that this is necessary:
without it, 1 of 400 random histories gave a wrong program.

### 4.2 The number of the lines

A read looks through the lines of a program one after the other. A program goes on with the line of its parent when the parent is the last one there, as today. Otherwise it starts a new line. This
happens when two agents work at the same time:

```
main    1 ─ 2 ─ 3 ─ 4      Alice edits first, so her programs 3 and 4 go on with the line 1
            └── 5 ─ 6      Bob also starts from 2, so his program 5 starts a line, with the row in `lines`: 5 goes on from the program 2 in the line 1
                           Bob merges first, so main is 5. The merge of Alice is 6, and main now has 2 lines
```

Today only a `collect` makes fewer lines again, because it writes the programs again. P5 does this in a new program, at the moment when it starts a line:

```
the lines before:            1,000 rows  ←  12 rows  ←  5 rows  ←  the new program with 3 rows
the new line takes           5 rows, because 5 ≤ 2 × 3, and 12 rows, because 12 ≤ 2 × 8
the lines after:             1,000 rows  ←  20 rows
```

So each line has more than 2 times the rows of the one after it when the line starts, and the number of the lines stays small. Some programs copy many rows, and most copy none.

**The count of a line stops at the limit** (a decision of the assistant during step 1). `start_line!` counts rows of `changes`, and not different things. It stops one row above 2 times the rows after the
line, and it goes on with this smaller count. So an edit never counts a whole program, and the number of the lines has the same bound: each line that stays has more than 2 times the counted rows after it. The
model showed a second reason, in a program that grows from nothing. There a large new line often stands on a small old one. With exact counts, each new branch then copies the large line again:

| 2,000 merges, a program that grows from 5 functions to about 5,000 | Most lines of a branch | Copied rows for each row of an edit |
|---|---|---|
| 4 agents, exact counts | 8 | 4.4 |
| 4 agents, counts that stop | 9 | 2.9 |
| 16 agents, exact counts | 7 | 9.4 |
| 16 agents, counts that stop | 9 | 3.4 |

- **A comparison of two programs** looks at each thing that can differ, and then compares the versions. A copied row gives it one more thing to look at, and no other answer.
- **A check goes on with a line** when its parent is the last check of the line, by the same rule.
- **A copied row is no edit.** `find_former_place` looks for the newest program that gave a thing its place, so it leaves out a row whose version the parent has too. No other function of the server reads a row of
  `changes` as an edit.

### 4.3 The start of a merge

`origins` has the whole history of the programs that stay, as git has all commits. So the start of a merge is the one that a store without any `collect` finds, by the same rows. Three things
become simpler or safer:

- **The names of versions** ([stage 7](a-store-copies-the-versions-of-another-store.md)) come from the names of their origins, and these entries stay true.
- **The file `origins` of git** stays the same, because its search passes each program that no commit has.
- **`near_origins` can not lose anything.** It is computed from `origins`, so a new server can make it again, and a comparison can check it.

`collect` keeps the changes only of a program from which a merge can start today. When a search finds a start whose changes are gone, the merge stops with an error, and it never takes an older start.

### 4.4 What becomes simpler

| Today | After this plan |
|---|---|
| `is_program_current` compares the count of all `collect` commands. After any `collect`, the memory of a request or of a holder is too old. | The memory stays good as long as the store has a row for its program. |
| A holder reads its program again after each `collect`. | It goes on. Only the numbers of records and contents that it found and did not write get a new look. |
| An edit begins again when a `collect` ended meanwhile. | It begins again only when its own program is gone. |
| `collect` computes joined changes and lines, and `find_kept_origins` writes entries into programs. | It deletes rows, and it computes `near_origins`. |
| `make_lines` computes the line of each program again, so three functions must agree. | A line is written one time. |

**What stays:**

- **The count of the `collect` commands,** for one case: an edit that brings an old text back can name a record or a content that a `collect` deleted meanwhile. It looks for this row again.
- **The lock between `collect` and the instances.** It covers the time in which a request gives a program to an instance, and it says that a request ended, also after a kill.
- **The rules for machine code.** An instance knows its functions by their places in the code file. This is no part of a program, and `collect-keeps-instances` decides it.

### 4.5 A store from before, and an older server

- **A store from before** gets `lines` from its rows in `programs`, at the first start of the new server. All parents are still there, so nothing is lost.
- **An older server** can not `collect` in this store, because the triggers stop it before it changed anything. The owner said on 2026-12-24 that older versions need no support now.

## 5. What is measured

**The model.** [only-delete.py](../../probe/only-delete.py) has random edits, merges, small merges, deleted branches and `collect`, beside a store that deletes nothing (2026-12-25):

| 400 histories with 60 steps each | |
|---|---|
| programs read after each step | 153,221, all as in the store that deletes nothing |
| starts of merges compared | 7,544, all the same, and the changes of each start were there |
| rows of `changes` that stay after a `collect` | 48,081, and the rule of today has 37,868 (27 % more) |

**The lines, in a model** ([line-model.py](../../probe/line-model.py)) with 2,000 merges into `main`, about 5 edits for each branch, 1,000 functions and no `collect`:

| Agents at the same time | Lines of `main`, rule of today | Lines of `main`, only the oldest branch goes on | Lines of `main`, P5 | Most lines of a branch, P5 | Copied rows for each program, P5 |
|---|---|---|---|---|---|
| 1 | 1 | 2,001 | 1 | 1 | 0 |
| 4 | 1,058 | 221 | 4 | 6 | 4.4 |
| 16 | 515 | 25 | 5 | 7 | 9.8 |

With 10,000 merges, P5 gave at most 7 lines too. The most rows that one program copied were 999, which is the whole program.

**The real server of today** ([line-counts.jl](../../probe/line-counts.jl)), with 1,000 functions, no `collect` before the last row, and no holder, so each request opens its program from the store:

| 4 agents | Lines of `main` | `show` | `list` | `set` | `merge` |
|---|---|---|---|---|---|
| after 0 merges | 1 | 4.3 ms | 37.3 ms | 45.8 ms | 5.6 ms |
| after 150 merges | 41 | 4.0 ms | 38.2 ms | 39.7 ms | 6.8 ms |
| after 600 merges | 136 | 3.3 ms | 33.2 ms | 46.1 ms | 8.6 ms |
| after a `collect`, which took 253 ms | 1 | 3.2 ms | 34.2 ms | 43.6 ms | 6.8 ms |

- **136 lines cost no time that this measure shows.** So P5 is not urgent. It is there because nothing else makes fewer lines after this plan.
- **With one agent, `main` keeps 1 line** after 2,000 merges, because a merge writes no program when `main` did not move. But `merge` went from 4.8 to 7.7 ms with the 2,122 programs of this history, and a
  `collect` brought it back to 5.1 ms. This is the search through the history, and P7 is for it.

**The size and the time of the kept entries,** in SQLite alone, with two programs for each merge:

| Programs | Size of `origins` | The search through all of them |
|---|---|---|
| 4,000 | 0.07 MB | 4 ms |
| 10,000 | 0.19 MB | 10 ms |
| 100,000 | 2.13 MB | 113 ms |

So one program costs about 20 bytes for ever. The time is the reason for `near_origins`: 16 agents with one edit in a minute write 100,000 programs in about 13 days of 8 hours.

**Not measured:** the real server with this design, the time of a `collect` with it, the time of an edit that copies a whole program (P5), and more than 136 lines in the real server.

## 6. The steps

Each step ends on `main` with all its tests, and the store is good after each one.

- [x] **Step 1: the lines.** The table `lines` with P3 and P5, and the line of a new program in the command that writes its row.
  *Done when* no branch has more than 10 lines after 2,000 merges of 4 agents in the real server without a `collect`, `show` and `set` take the time that they take now after a `collect`, and the time of an
  edit that copies a whole program is measured. When this time is over 200 ms with 10,000 functions, the plan stops and asks the owner.
  - [x] The table `lines`, P5, and the line of a new program or check in the command that writes its row. `collect` still writes programs again, and it writes `lines` with them. So the start of each line is a
    program that stays, and a new program needs no look at the starts yet.
  - [x] The proof (2026-12-25). 15 near test files pass. The short comparisons `small-merges`, `program-merges`, `servers`, `forms`, `exchange`, `git-merges`, `histories`, `store`, `loads` and `collect` have no
    difference. `StoreFormTest` finds each of five planted faults: a copy with an older version, a line that says that it took changes and did not, a line that takes nothing, and two wrong starts after a `collect`.
    `git-merges` does not find a server that counts a copied place as a given one, because this needs a merge in git whose two parents deleted a definition that comes back. `SavedOriginsTest` has this case and finds
    the fault.
  - [x] The measures of the *done when*, in the real server ([line-counts.jl](../../probe/line-counts.jl), [copy-costs.jl](../../probe/copy-costs.jl), 2026-12-25).

    | 2,000 merges of 4 agents, 1,000 functions, no holder | Pieces of `main` | Pieces of its check | `show` | `set` | `merge` |
    |---|---|---|---|---|---|
    | before the merges | 1 | 1 | 2.5 ms | 37.1 ms | 4.4 ms |
    | after them, without a `collect` | 6 | 506 | 3.3 ms | 40.4 ms | 11.3 ms |
    | after a `collect` | 1 | 1 | 2.8 ms | 39.6 ms | 4.9 ms |

    No branch had more than 7 pieces after any command. The time of `merge` is the search through the history (P7, step 2), and the check has many pieces until step 3.

    | A program with 10,000 functions, measured on 2026-12-26 | `main` | With step 1 |
    |---|---|---|
    | an edit; the branch is ready in a holder, and nothing is copied | 23 ms | 24 ms |
    | the same, and the edit copies the whole program, 60,309 rows | 23 ms | 136 ms, at most 147 ms |
    | an edit; the branch has no holder, and nothing is copied | 380 ms | 377 ms |
    | the same, and the edit copies the whole program | 384 ms | 488 ms |
    | `collect` with 38 branches | 20.4 s | 24.2 s |
    | the store before this `collect`, after 18 copies of the whole program | 25 MB | 75 MB |

    So the limit of 200 ms holds for a branch that is ready. Without a holder the edit reads the whole program first, and this takes more than 200 ms on `main` too. A copy of a whole program needs a small line below
    a large one, or a very large edit. Each one makes the store 2.8 MB larger until the next `collect`.
  - [x] The seed and the exact measures (2026-12-26). The faster write alone made the report of a failed test in a program where a call reaches 10,000 functions 2.7 % worse, because all statements of a request then
    share the pool of one connection. The larger pool repairs this ([decision 230](../../documentation/design/architecture-decisions.md)). 19 records are better by 1.4 to 5.7 %, and `evaluate` is one of them. The first
    edit of an older program is above its record by 2.7 %, but `main` has 0.7 % more there: this measure has two values.
  - **For the next change of the server:** `CloneTest` needed 89 % of its limit of instructions in the last run before the land, so a small loss in the first start of a clone can stop a land.
- [ ] **Step 2: `collect` only deletes programs.** P1, P2, P4, P6, P7, P8 and P10. `explain` skips a program that is gone. Four functions of step 1 rely on the rows of all programs of a line, and must change:
  `find_new_line` looks at the starts in `lines` too (section 4.1), `start_line!`, `take_changes!` and `add_line_things!` find the changes of a line without the table `programs` (an index of `changes` by its line),
  `has_parent_place` can get a parent that is gone, and `add_missing_lines!` runs only for a store that has no table `lines`.
  *Done when* the comparison `servers` takes a hash of all rows that each program reads, before and after each `collect`, and finds no difference. Each start of a merge is the one of a store that never ran `collect`.
  The store of the compiler is measured after a `collect`, before and after this change: the rows of `changes` and the size of the store. When one of them grows by more than 10 %, the owner decides. This limit is a
  proposal of "Giulia coordinator".
- [ ] **Step 3: the checks, and the memory of a request.** P9, and the new meaning of `is_program_current`.
  *Done when* a holder goes on after a `collect`, with a test that counts its reads, and `kills`, `again` and `servers` find no difference. The tests of fault 87 stay green.
- [ ] **Step 4: the documents.** [store.md](../../documentation/package/server/store.md), a new decision, the plans of section 7, and the decisions whose text is wrong then:
  [33](../../documentation/design/architecture-decisions.md#33-the-store-keeps-no-history) (`collect` joins programs), 134 (an entry moves to the nearest programs that stay, and a second table is rejected),
  230 (what a request asks after a `collect`), and the decision that has the count of the `collect` commands.

**The order.** Step 1 starts after `collect-beside-request` is on `main`, because both change the same files. This plan comes before the step of stage 7 that writes the names of versions.

**The guard, from step 2 on:** a test is red when the text of the server has an `UPDATE`, a `DELETE` or a `REPLACE` on one of these tables outside of the one function that deletes. The triggers are the
second guard, because they also see a query that the code puts together.

## 7. What changes in other plans and tests

| Where | What changes |
|---|---|
| [stage 7, copies of versions](a-store-copies-the-versions-of-another-store.md) | **Section 3.2:** `collect` gives no version other origins any more. The row of a name has the hash of the names of its origins only for this reason. Without it, the names of deleted versions must stay, so stage 7 chooses one of the two. **Proposal 4** stays, but its reason is now that two stores count one version from different parents. **Section 3.5 and proposal 11:** the stream joins the changes of the versions between two versions with the functions of `collect`. Step 2 takes this join out of `collect`, so the functions stay for the stream, which only reads. The origins in the stream are the nearest versions that stay, so they come from `near_origins`. **Section 3.5, point 4:** the new entry goes into `found_origins`. |
| [stage 8, the common program](a-team-has-a-common-program.md) | A request begins again only when its program is gone, or when it names a deleted record. The candidates do not change. |
| [a new version of Giulia](a-store-takes-a-new-version-of-giulia.md) | Section 9: "the lines follow from the parents" is true only for a store from before, and `lines` is data from then on. The rule in store.md that the line of a program is computed changes too. `make_contents!` takes the line from `changes`, because the program can be gone. |
| `StoreFormTest.jl` | the rule of the lines, and the numbers that a `collect` gives |
| `store-identifier` | nothing: it reads its part as each other part of `changes` |

## 8. What the owner decided

Both answers are from 2026-12-25.

1. **The store keeps the entries of deleted programs for ever, as git keeps its commits** (P6). The question was: "Does the store keep the entries of deleted programs for ever?" The answer: "Yes to question 1".
   An entry costs about 20 bytes for each program, and 2 MB for 100,000 of them. The rule of section 1 then has no exception. The decision that versions which nobody uses are deleted (decision 33) stays true for
   their text and their changes. Only the entry stays.
2. **A fact that the store learns later about an old program goes into a table of its own** (P8). The answer: "yes to question 2". An example: Bob loads the program 5 from git. Its file says that `wrap` came from a
   version that Bob does not have. A week later he loads that version, and then the store knows the entry. `origins` has only what the program had from its start, so the guard needs no exception.
