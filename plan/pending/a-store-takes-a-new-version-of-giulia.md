# A store takes a new version of Giulia

> **Status (2026-12-23):** approved by the owner on 2026-12-22, with its proposals 1 to 13 and its eight tables ([section 9](#9-the-look-at-the-tables-that-somebody-made)). Step 1 is done. Step 2 waits for the word of the owner. Steps 1 and 2 must be done before step 2 of [the copy between two stores](a-store-copies-the-versions-of-another-store.md).

## 1. The goal

A store is a folder with a database, the machine code of its server, and the command `giulia`. The tables of the database have a number, which is 106 today
([Store.gl](../../server/Store.gl)). A server refuses a store with another number. At least five open plans change the tables again:
[the copy between two stores](a-store-copies-the-versions-of-another-store.md), [the common program](a-team-has-a-common-program.md),
[the small merge](a-merge-brings-single-definitions.md), [the test results](the-test-results-go-with-a-version.md) and
[the restrictions](a-function-keeps-a-set-of-restrictions.md).

Three things are missing today:

- **A store never gets a new server.** A store that a clone made has its server in its folder `server/`, and each start uses this one
  ([Server.c](../../runtime/Server.c)). A newer clone does not change it.
- **Another number means a new folder.** The programs go over git. The edits after the last save, and each branch that nobody saved, stay behind.
- **Two stores with different versions of Giulia** have no rule for what one of them does not know.

This plan answers one question:

**Can servers of different versions of Giulia use the same data, so that a new version, the way back and a copy between two stores need no conversion?**

| Goal | What this plan gives | Step |
|---|---|---|
| a new version throws away nothing that somebody made | tables that never change, and tables that the system computes again | 1 |
| an older version works with newer data | a server skips and keeps what it does not know | 2 |
| a new version comes only when somebody wants it, and it has a way back | two words at the start of a server | 3 |

## 2. What is decided

**A. The four rules.** The owner: "yes, write the plan again with the four rules", and "I like the rule that a definition never changes, we can always garbage
collect old stuff".

1. **The form of the data that somebody made only grows.** A new version of Giulia can add a table or a part of a definition. It never changes or removes one.
   `collect` deletes the rows that nobody needs, as today.
2. **Computed data has a number.** A server that finds another number throws it away and computes it again.
3. **A server skips what it does not know, and keeps it.** A definition with an unknown part gives an error only when somebody uses it.
4. **A store takes a new server only by a word.** The owner, before: "yes, a store takes a new server only by a word".

**B. A new version keeps all that somebody made,** and the system makes the rest again. The owner: "Yes".

**Replaced on the same day,** after the owner said "it starts to getting complicated": a step in the source for each change of the tables, the old database as the
way back, and a form of the stream for each version. All three came from the assumption that the tables with the data of people change. The four changes from 101 to
105 changed only computed tables.

All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| 1 | **Three tables change one last time, before the rules start** (section 3.2). A store of today goes over git for this, as at each change until now. | The tables of today stay as they are. An older server then does harm when it skips something. |
| 2 | **An addition is a new table or a new part, and never a column.** | A column with a default value. An older server that writes a row does not know it, and the newer one can not tell this from a real default. |
| 3 | **The number of a part says what an unknown one means.** A part below 100 gives the error of rule 3. A part from 100 on is skipped without a word. | The error for each unknown part. The store that made a thing is a planned part of each thing, so an older server could then use nothing. |
| 4 | **The value of each new part is a text.** | A text or a number, as today. A server that copies an unknown part to another store must know which of the two it is, because the number of a text differs between two stores. |
| 5 | **The number of the computed tables is 31 bits of the hash of their text.** | A number that a person counts up. Two branches of Giulia can both take 106 for different tables. |
| 6 | **The folder `server/` also has the program `giulia` that belongs to the code,** and the start uses it. | The program of the clone runs the code of the store, as today. Nobody tests that two versions of the two fit together. |
| 7 | **The new code is made in the folder `server-before/`.** When it is ready, `server/` and `server-before/` change their names in one call of the system (`renameat2` with `RENAME_EXCHANGE`). | The code goes into `server/`. A new server that does not compile then leaves a store without a server. |
| 8 | **The branches `server` and `tools` get the sources of the clone,** and their old programs stay as `server-before` and `tools-before`. | A merge. It can stop with a conflict. |

**Proposal 6 is built in another way** (2026-12-27, the branch `fault-232`). The owner said "yes" to "each store keeps its own `giulia`, and a warning when `giulia` is older than its source". [Section 3.6](#36-a-store-keeps-its-own-giulia)
has the way, which is a proposal of the assistant.

## 3. The design

### 3.1 The two kinds of tables

| Kind | Tables |
|---|---|
| **somebody made it** | `texts`, `programs`, `origins`, `branches`, `changes`, `saves`, `commits` |
| **the system computed it** | `contents`, `users`, `places`, `lists`, `checks`, `states`, `records`, `readers`, `compilers`, `slots`, `code`, `code_file`, `runs`, `results`, `libraries` |

`STORE_TABLES` becomes two texts, one for each kind. So each new table must say its kind.

**A definition is data that somebody made, and so is its text.** A newer reader must read each text that an older version wrote, with the same meaning.

**Computed data that goes** mostly fills itself, when a request needs an answer: the checks, the machine code and the results. Four tables must be complete before
the first request:

| Table | Where it comes from | The code today |
|---|---|---|
| `contents` | the text of each definition and of its side parts | `add_links!` in [Thing.gl](../../compiler/Thing.gl) finds what a text uses, and `write_content!` in [StoreWrite.gl](../../server/StoreWrite.gl) writes the row |
| `users` | `contents` | `collect_users!` in [Collect.gl](../../server/Collect.gl) |
| `places` | `changes` | `collect_places!` in the same file |
| `lists` | the groups and the open fields from `contents`; the errors, the warnings and the tests come with the answers | `add_to_list!` |

Each program also gets one empty check, because the server refuses a program without one. A check of another compiler already makes the server look at each
definition again (`check_again!` in [OpenProgram.gl](../../server/OpenProgram.gl)).

### 3.2 The last change of the tables that somebody made

An older server must do no harm when it skips something new. Three tables break this today:

| What an older server can do | The change |
|---|---|
| It takes [a small merge](a-merge-brings-single-definitions.md) for a full one. The definitions that the small merge left out then do not come with the next full merge. | `origins` has the column `definition` since step 2 of that plan. A server that does not know small merges skips each row with a definition. |
| Its `collect` deletes a version that only a new table names, such as a version that another store has. | A new table `kept` has a version and a reason. `collect` keeps each version in it, whatever the reason is. |
| It deletes the branch `main` and makes a new one. The settings of the old one in a new table then hold for the new one. | A branch gets a number that is never used again, as a program has. A new table names a branch by this number. |

One more thing is wrong in the code and not in a table: `collect` has room for the parts 1 to 7 only, and it would write a part 8 as the part of another thing
(`PART_ROOM` in [Collect.gl](../../server/Collect.gl)). It gets room for 256.

### 3.3 What an older server does with newer data

| What it finds | What it does |
|---|---|
| a table that it does not know | nothing. The rows stay. |
| a definition with an unknown part from 100 on | It uses the definition. Each edit, merge and `collect` keeps the part. |
| a definition with an unknown part below 100 | `show` and `list` name it. A use of it gives the error `wrap needs a newer version of Giulia: it has the part 8`. Each function that calls it has this error too, as with each other error. |
| a merge in which both sides changed an unknown part | a conflict |
| a definition whose text its reader can not read | an error of this definition, as a part below 100 |
| computed tables with another number | It throws them away and computes them again. |

Today, one definition that the server can not read stops each command that needs the program, and also `giulia branches`. The message names the definition and the reason (`read_source` in
[Question.gl](../../compiler/Question.gl)). It happened on 2027-01-02 in a store that took another server: a server of 2026-12-31 accepted `function Base.getindex(kind::Type)`, and the next one refuses it (fault 756).

**Each plan that adds a table or a part says in one sentence what an older server does when it skips it.** When this does harm, the plan needs another way.

**When the newer server comes back,** it finds versions that the older one wrote. They have no row in the new tables. This must mean "not known yet", and the server then
fills the row or goes on without it.

### 3.4 Two stores with different versions

The stream of [the copy](a-store-copies-the-versions-of-another-store.md) has the same rows as the tables that somebody made. So the same rules hold for it:

```
alice   the new version, and the method `wrap` with the part `keeps`
bob     the old version

giulia copy alice        bob gets each version, also those with `keeps`
giulia test alice:main   only the tests that reach `wrap` give the error
```

- **The name of a version** comes from the number of each part and its value. So Bob's store can check a name also with a part that it does not know.
- **A row of the stream says its kind and its length,** so a server skips a kind that it does not know. The stream needs no number for its form.

### 3.5 A new server, and the way back

```
./giulia start store --new-server            `giulia` is the program of the new clone

   1. the seed of the clone opens the store, and makes the tables that are missing
   2. it makes the code of the new server in server-before/, in rounds, as at the first start of a clone
   3. server/ and server-before/ change their names, and the branches `server` and `tools` get the new programs
```

- **The seed of the clone does this work,** and not the server of the store. So an old store needs no code for it. The old compiler can perhaps not compile the
  new source.
- **A fault in the parts 1 and 2** leaves the old server in its place, and a plain start uses it. It finds nothing that harms it: at most new tables, and computed tables with another number.
- **A plain start** uses the server of the store, as today.
- **All agents wait** while this runs, because the store has no server. Measure 1 has the time.

```
./giulia start store --server-before
```

- **The two folders change their names again.** The server that starts then does the same with the branches. A kill between the two is harmless, because a start looks at
  the folder `server/`. All edits stay, because both servers use the same data.
- **The part in C changes the names** before it loads code of the language. So the way back also works when the new server does not start.
- **The same word goes forward again.** A store keeps one server before the newest one.

| Command | What it does |
|---|---|
| `giulia start <folder>` | starts the server of the store, as today |
| `giulia start <folder> --new-server` | gives the store the server of this clone, and starts it |
| `giulia start <folder> --server-before` | goes back to the server before, and starts it |

When step 7 of [the plan of the compiler](the-compiler-compiles-itself.md#a-new-compiler-becomes-the-server) is built, a move of the branch `server` in the store
is one more word for a new server.

### 3.6 A store keeps its own `giulia`

Two faults on `main` need this before step 3:

- **Fault 232: a start with a newer `giulia` makes an older store useless.** A store of a clone of `e52d627f2` (2026-12-24 00:15) started with the `giulia` of `10a525f4c` (2026-12-27). The server said that it is ready,
  and then each command printed only the usage text. Since `e8e18d55d` (2026-12-24 08:18), the client sends the number of the texts of a request as a negative number, and an older server reads this as no arguments. The start
  also replaced the `giulia` of the store, so a new start with that file had the same fault. A store of `655f5f9b4` (2026-12-26 11:21) works with the `giulia` of `d31246dce`. No other pair was tried.
- **Fault 233: a compile of `giulia` in the clone stops a server that runs from this file.** The system removes the old file, and the server then can not start it for a test or an instance: `can not start …/giulia (deleted)`.
  The server works again after a new start.

**One file in the folder of the store,** and not a second one in `server/` as in proposal 6. The store has the file `giulia` already, and the client of an agent is the same file, so the two always have one version. Decision 273 and
[seed.md](../../documentation/package/server/seed.md#the-program-giulia-of-a-store) have the rules. What the work showed:

- **The C code of the start chooses the program,** because it runs before the server of the store. So the rule also holds for each store that exists.
- **The store also needs `tools/`,** because the first instance reads this folder beside the program that runs. The start from a clone copies it.
- **A store of today can not know which version it needs.** The line `maker` in `server/source` depends on the version, but a start with a newer `giulia` wrote this line again in a trial. So the start uses the file of the store,
  which is the one that ran last. This makes no store worse.
- **One case needs the hand of a person:** a store of today whose first start had a `giulia` that was too old. A start with a new one repaired it before, and now the person copies the file. The start prints the command. A store that
  is made from now on has `server/runtime-version`, and repairs itself.
- **A store that a newer `giulia` damaged before** needs one start with the older one, as before.

**What this means for step 3:** `giulia` and `tools/` do not go with the folder when `server/` and `server-before/` change their names. So `--new-server` and `--server-before` must also exchange these two. `server/runtime-version` is in the folder
and goes with it. One call of the system exchanges only one name, so a kill between two exchanges leaves a `giulia` that does not fit to the server. The start can see this, because `server/runtime-version` says which version the
server needs.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the design stops
the plan and asks the owner.

- [x] **Step 1: the two kinds of tables** (2026-12-23). Sections 3.1 and 3.2. Before the code, a last look at each table that somebody made, with the open plans beside it: the owner sees
  the result, because these tables stay.
  *Done when* the random comparison `forms` has no difference. It makes 300 random commands as the comparison `store` does, and throws the computed tables away in a
  copy of the store. Then it compares the four tables and each answer of the compiler with those of the store. The step stops the plan when the text of a definition
  does not give each column of `contents`.
- [ ] **Step 2: a server with newer data.** Section 3.3. The tests build a second server from the same source with four additions: a part 8, a part 100, a new table, and another
  computed table.
  *Done when* each row of the table of section 3.3 has a test, and the random comparison `versions` has no difference: the two servers take turns on one store, with 300 random
  commands, and the newer one finds each part and each row that it wrote.
- [ ] **Step 3: the two words.** Section 3.5.
  The two words also exchange `giulia` and `tools/` ([section 3.6](#36-a-store-keeps-its-own-giulia)).
  *Done when* a store with an edit that nobody saved takes a new server, goes back and goes forward again, and has all edits each time. 1,000 kills at random times during
  the two words leave a store that a plain start opens, with all edits. A clone whose server does not compile leaves the old server. Git keeps a small store of
  this commit as a text with SQL, and each later version must open it. The measures of section 5 are in this plan.

## 5. The measures

The limits are proposals. Each time is the median of 20 runs on a machine with a load below 2, with a store that has a program of 10,000 functions, 8 branches of it,
and the branch `server`.

| | Measure | Limit |
|---|---|---|
| 1 | from `--new-server` with other computed tables to the line that the server is ready, 8 cores | 20 s. The first start of a clone needs 4.2 to 4.7 s on 2 cores, without the program. |
| 2 | the way back, with equal computed tables | 1 s |
| 3 | the way back, with other computed tables | 10 s |
| 4 | what the look for unknown parts adds to an edit | 1 ms |
| 5 | differences in 1,000 stores of the comparison `forms`, and in 1,000 of `versions` | 0 |

If a limit does not hold, the report names the cause, and the owner decides.

## 6. What changes in other plans and documents

The other plans have these changes since 2026-12-22.

| Plan | What it adds under the rules |
|---|---|
| [the copy between two stores](a-store-copies-the-versions-of-another-store.md) | new tables for the identifier, the names of the versions, the other stores and their branches. The names are not columns of `programs`. The store that made a thing is a part from 100 on. The versions of `known` are also in `kept`. An old store keeps its folder: it draws its identifier, and an old version gets its name when somebody needs it. |
| [the small merge](a-merge-brings-single-definitions.md) | the column of `origins`. Its step 2 made this column on 2026-12-22, so step 1 of this plan finds it on `main`. |
| [the common program](a-team-has-a-common-program.md) | a table with a row for each setting of a branch, in place of columns of `branches`; its two new tables stay |
| [the test results](the-test-results-go-with-a-version.md) | a table with a row for each setting of another store, in place of a column. `results` and `brought_results` are computed tables, so they can change. What the store notes about the results that came is a computed table too, because it must go with them. |
| [the restrictions](a-function-keeps-a-set-of-restrictions.md) | the part `keeps`, below 100 |

- **[The changed struct](a-live-program-takes-a-changed-struct.md):** a program that a person started runs on when the server stops. Step 2 of that plan must say what a server of
  another version does with it.
- **[The roadmap](the-roadmap.md):** stage 7 needs steps 1 and 2 of this plan. Its decision 10, a server that starts with an older program of the branch `server`, gets
  its first part from section 3.5.
- **[The setup guide](../../documentation/guide/setup-guide.md#a-store-of-another-version)** says since 2026-12-22 what a store does today with a newer clone. Step 3 gives it the two words.
- **[store.md](../../documentation/package/server/store.md#limits-of-today)** loses the limit after step 1. The four rules become an invariant and a decision.

## 7. Not in this plan

- **A copy of the database before a new server.** A new server with a fault can write wrong data, as each server can. A person who wants this safety stops the server and copies the folder.
- **Another text for a definition that exists.** When a later version wants this, it adds a part, and the old text stays.
- **The store of the server in Julia.** It goes away with [the Julia package](the-system-needs-no-julia.md).
- **A new server without a pause** for the agents.

## 8. Risks

- **A mistake in a table that somebody made stays forever.** So step 1 starts with the look at these tables.
- **A plan can be wrong about the harm of a skip.** The comparison `versions` finds this only for the additions that it knows, so each plan adds its own to it.
- **An older server makes a small merge invisible.** The next full merge there starts from an older version. It can show a conflict that somebody decided before. When one side brought back an
  old value, it can lose a change without a word, as the copy can (section 3.4 of its plan).
- **The first run after a new number of the computed tables is slow,** because all machine code goes. A first run of a program of 10,000 functions needs about 100 s on one core.
- **The change of the names needs a file system that has this call.** The start says so before it does any work.

## 9. The look at the tables that somebody made

The assistant looked at each of these tables on 2026-12-22, with each function that writes or reads it, and with the open plans beside it. **The owner,
2026-12-22:** "yes, I approve the eight tables and the five proposals". So the tables of section 9.1 can only grow from step 1 on.

### 9.1 The tables in their last form

| Table | Columns | Against today |
|---|---|---|
| `texts` | `number`, `hash`, `text` | equal |
| `programs` | `number`, `parent`, `line` | equal |
| `origins` | `program`, `origin`, `definition` | `definition` is new. The branch `small-merge` has it. |
| `branches` | `number`, `name`, `program` | `number` is new, and never used again |
| `changes` | `thing`, `part`, `program`, `line`, `version` | equal |
| `saves` | `hash`, `program` | equal |
| `commits` | `folder`, `id`, `program` | equal |
| `kept` | `program`, `reason` | a new table. The reason is a text, so two plans can not take one number for two reasons. |

The indexes of these tables are not data. They belong to the text of the computed tables, so a later version can change them.

**The open plans need no other column.** The copy, the common program, the small merge, the test results and the restrictions add only new tables and new parts.
[The macros](the-macros-are-a-program-of-their-own.md) give a program one more part, the macro program that it names. Under the rules this is a new table, and the macro
program is also in `kept`.

### 9.2 What the look found

| | Found | Proposal |
|---|---|---|
| 9 | **Most of `texts` is computed.** It also holds each answer of the compiler, and `collect` deletes no text. A store with the example and 44 edits had 37.5 MB of texts, and the rows of `changes` name 2.1 MB of them. So the answers of each old compiler would stay forever. | When a server throws the computed tables away, it also deletes each text that `changes` and `origins` do not name. In a copy of this store, this took 0.1 s, and the database went from 51.2 MB to 3.9 MB. So a new table never names a text by its number: it holds the text. |
| 10 | **An origin can get a larger number than its program.** [The copy](a-store-copies-the-versions-of-another-store.md#35-the-copy) adds such rows. `collect` and `is_ancestor` rely on the order of today. With one such row, `collect` of today stops with `the index 7 is outside`, at each call. | Step 1 changes the code: no function relies on the order of the numbers in `origins`. The tests have rows in both orders. |
| 11 | **The number of the computed tables does not see each change** (proposal 5). A row also holds numbers that constants give, such as the kind of a question. On 2026-12-20, the room for the kinds went from 32 to 64. This change alone changes no text of a table. | The number comes from the text of the tables and from the constants whose values are in the rows. |
| 12 | **Three columns of these tables are computed:** `texts.hash`, `programs.line` and `changes.line`. | They stay, because each request uses them. Their two functions can then never change, and a test with fixed values says so. The hash also gives the long number of a group, so it must stay for this reason too. |
| 13 | **A small number comes back.** `late_one` had 3820. After its delete and a `collect`, the next new function got 3820 too. | Nothing changes. A thing that git or another store has stays in the store, and so does its number. |

**Rejected for 9:** two tables, one for the texts of people and one for the answers. The two kinds share their numbers today: a content is also the answer of a question.
**Rejected for 12:** the hash and the lines in computed tables. The search for a version of a part then needs one more row for each version that it looks at.

**The lines follow from the parents.** In the store of this look, the rule of `make_lines` gives the line of each program, before and after `collect`: 44 and 7 programs, no difference.

### 9.3 How step 1 is built

The code starts on the branch `two-kinds-of-tables` when the small merge is on `main`. These points are choices of the assistant. The step has three parts, and each one ends with its tests and one commit.

- [x] **Part 1: the last form of the tables** (2026-12-22). `STORE_TABLES` became `MADE_TABLES` and `COMPUTED_TABLES`, and the indexes of the first kind are in the second text. `branches` has its number,
  and `kept` is new. `collect` keeps the programs in `kept`, has room for 256 parts, and relies on no order of the numbers in `origins`, and `is_ancestor` does the same (proposal 10).
  [StoreFormTest.jl](../../test/StoreFormTest.jl) has the values that `compute_stored_hash`, `make_group_number!` and the rule of the lines must always give (proposal 12).
  - **`read_origin_graph!` puts each program after its origins,** also when an origin has a larger number. So the loops over the graph did not change. When no origin has a larger number, the order is
    that of the numbers, as before.
  - **The parent of a program always has a smaller number,** because the newest row of a part is the one with the largest number. When `collect` finds only origins with larger numbers, the program
    gets the parent 0 and all its changes.
  - **`is_ancestor` can not stop at the number of the program that it looks for.** It looks at the programs with the largest numbers first, so it finds a program of the branch as fast as before. Only an answer
    "no" reads the whole history, as the search for the start of a merge does.
  - **The comparison `small-merges` also gives a program an origin with a larger number.** 24 rounds with 35 of these had no difference.
- [x] **Part 2: the computed tables come again** (2026-12-22). When the number of the computed tables is another one, the start of the server does this in one transaction
  ([ComputedTables.gl](../../server/ComputedTables.gl)). A new store takes the same way.
  1. It drops each table and each index that `COMPUTED_TABLES` names, and makes them new.
  2. It deletes the texts that no row of `changes` and `origins` names (proposal 9).
  3. For each thing and each program that changed its content or a side part, it reads the whole definition of the thing in this program, and writes its row of `contents`. The row follows from
     the text alone, with `add_links!` and `write_content!`. The same function also writes `users`, the groups and the open fields of `lists`.
  4. It makes `places` with the function of `collect`.
  - **No program gets an empty check.** `open_program` takes a program without a check as one with the check of another compiler. So a program that comes by a copy needs no check either.
  - **The inputs of the compiler are answers in `states` too,** such as the text in a slot and the names of the things. They went away with the table, and the first request then failed. So
    `check_again!` gives the compiler all inputs from the things. The sentence of section 3.1 about `check_again!` was true only for a store that kept the old check.
  - **A test looks at the list of the constants** (proposal 11). A new kind of question or a new list without its place in `list_row_constants` fails there. A new kind of question changes the
    number, also at the end of the list, because an older server can not load a question of a kind that it does not know.
  - **The function that makes the rows takes each thing out of the program again.** A function with 2,000 methods showed why: the start needs 280 ms, and 1,616 ms when the things stay, because
    each method then goes through a list of all methods with its name.
  - **The restrictions came to `main` on 2026-12-23 with the part 8, `keeps`.** So `contents` has one more column, and no table that somebody made changed. The query for the side parts of a thing
    stops at the last part that this server knows. Without this, a part of a newer server stops each request.
  - **A field that a run finds by its name brought a new input of the compiler** on 2026-12-23: the structs that have a field with a name. `check_again!` gives it with the others in
    `give_all_inputs!`. A test in `StoreFormTest` fails without it. No table changed, and the number of the computed tables is another one, because two kinds of questions are new.
  - **The tests find 22 of 22 planted faults** that change a result, in the code of parts 1 and 2.
- [x] **Part 3: the comparison `forms`,** the documents, a new seed, and the measure of the time of part 2 with a program of 10,000 functions (2026-12-23).
  - **`forms` is the comparison `store` with spoiled tables.** The server starts about 15 times in 300 commands. Each time, the test first drops a table, renames a column, writes wrong rows and
    another number. After the start, the four tables must be equal to those before and to a slow reading of all programs. The comparison goes on with this store, so the server in Julia
    checks each later answer. This is stronger than a copy of the store at the end, which section 4 names. 8 rounds with 118 starts on spoiled tables had no difference. They take 47.9 s
    with a load of 23, and the 8 rounds of `store` take 50.0 s.
  - **The comparison `small-merges` found two faults of the small merge** in 2 of 28 rounds after the merge of `main` on 2026-12-23. Both come when a merge starts from two programs, of which only one has
    a function, and plain commands show both. The name of a function that came with `--with-used` got a conflict that no text answered. And `--only far` said that the source has no `far`, although the source
    deleted it. Both are repaired, with a test for each in [SmallMergeTest.jl](../../test/SmallMergeTest.jl). Then 50 rounds had no difference.
  - **The new seed** has 3,318 functions in 3,068,951 bytes, 0.6 % more than the seed before it. A second clone writes the same bytes. This change needs a new seed, because the server of the old one makes
    a store without `kept`, which the new server refuses.
  - **The checks on the last commit:** 22 test files with 24,468 checks pass, and the comparisons `servers`, `store`, `forms`, `again` and `proof` with 8 rounds each and `small-merges` with 40 rounds had no
    difference.

**The number of the computed tables** is 31 bits of the hash of `COMPUTED_TABLES` and of the constants whose values are in the rows: the kinds of questions, the room for them, the kinds of
definitions, the parts and the lists (proposal 11). A store of today has a number up to 106 and no table `kept`. The server refuses it, as it refuses each other form today.

**The time of the start,** on 2026-12-22, on a machine with much other work, with a program of 10,000 functions, 8 branches with one edit each and 20 edits of `main`. The store has 112,612 texts
and 45.6 MB. The starts are medians of 20 runs, and three series gave the range.

| | Time |
|---|---|
| the start with equal tables | 24 to 25 ms |
| the start that makes the tables again | 595 to 645 ms |
| then the first `show`, which checks the whole program again | 3.4 to 3.6 s, one run in each series |
| the second `show` | 2 ms |
| the first `test`, which compiles 7 functions and runs 4 tests | 70 to 114 ms |

**A name can have a number up to about 33.5 million.** The list of what an answer read has 4 bytes for each number, and the number of a question is 64 times the number of its name. A number of a text
never comes back, so an old store with much work could reach this. The lists are in computed tables, so a later version can give them more room.

**The code file gets a new number,** the largest one of a file `code-N` in the folder plus 1. With the number 1, the server would write over blocks that a process of the old server can still use.
