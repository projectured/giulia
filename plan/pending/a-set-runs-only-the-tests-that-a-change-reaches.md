# A `set` runs only the tests that a change reaches

> **Status (2026-12-28): approved, step 1 is built, step 2 is in work.** The owner approved the plan with the change of the two sentences of [section 3](#3-the-rules) on 2026-12-28. The limits and the names of commands
> and fields are proposals of the assistant, approved with the plan. The land needs a word of the owner.

## 1. The goal

A `set` in a store with all platform tests of the editor needs 60 to 71 s, also when no test reaches the new function. An open session of Julia needs 3 to 5 s for one part of these
tests. After this plan, such a `set` needs at most 3 s with 4 processors, and a `set` of a function that some tests reach runs only these tests.

A change that almost all tests reach still runs almost all tests. [Step 3](#4-the-steps) makes this run cheaper.

## 2. The cause

Measured on 2026-12-28 with Giulia 26679f6fe, 54,946 definitions, 4 processors and 10 GB. Each `set` ran all 1,395 tests again.

| A part of a `set` of 71 s | Time |
| --- | --- |
| the server stores the change and plans the tests | 2.5 s |
| the tests run, 4 at a time | 42 s |
| one long test runs alone at the end | 12 s |
| the server reads the results, most of it in `read_selections` | 12 s |

The store keeps no result of these tests, for more than one reason. A test can have several of them:

| The reason | Tests |
| --- | --- |
| the test made a type that no text of the program names | 1,392 |
| the test declares `outside_effect` | 1,387 |
| the test stopped with an error | 100 |
| a search made a `WeakRef` of the test empty | 28 |
| a symbol without a plain name selected a method | 1 |

- **The made type is the first reason.** In all 1,392 tests, a made type also selects a method, such as `Vector{Dict{Symbol,Symbol}}`. The record of a selection has the number of a type,
  and the server has no number for a made type. So the run leaves the selection out, and a later method for this type would not start the test again.
- **Most tests with `outside_effect` need it not.** In their run, 766 of the 1,387 tests call no C function without the pure declaration, read no clock and no file, and wait for nothing.

These are the times of a `set` that no test reaches, calculated from the time of each test:

| What the store keeps | Tests that run | Time |
| --- | --- | --- |
| as today | 1,395 | 57 s |
| rule 1 alone | 1,392 | 57 s |
| rule 1, and the tests that touched nothing outside | 674 | 46 s |
| rule 1, and each test that passed or failed | 125 | 34 s |
| rules 1 and 2 | 1 | 2.5 s |

**The 2.5 s have a gap.** They do not have the time to find 1,395 kept results. A test can reach thousands of names, and `find_run_codes!` asks for the key of each one. Step 2 measures it.

## 3. The rules

**Rule 1. The record of a test names each made type.** The run already has a key for each made type (`write_made_key`): its kind, the type before the braces, and the parts. The record gets these
parts, and the server makes the name from them, as `read_type_slot` does for `Type{T}`. The record also says that the test read this type, so a change of its struct starts the test again.

**Rule 2. A test runs again only when a name of its record changed.** This also holds for a test with `outside_effect`, for one that stopped with an error of the program, and for one in which a
search made a `WeakRef` empty.

- The run notes if the test touched the outside: a C function without the pure declaration, a file or another program, a clock of the system or a wait for it, or the random numbers of the system.
  A result with this note, or with an emptied `WeakRef`, **can be old**. The answer has the number of these kept results in `can_be_old_count`. For the platform tests, it is at most 649.
- `giulia test <branch> --again-outside` runs exactly these tests again.
- A limit of time or memory, a full stack and a crash never count as a result, as now. A test that makes a type with a symbol that no type can hold, such as `Symbol("a,b")`, runs each time.
- The note is one flag of the runtime, `note_outside_use` in `runtime/Task.c`. A program that is no test pays one write of a byte beside each call of the system. **Changed while I built it:** the approved plan
  had functions with the note in the table of the machine, which only the run process of a test gets. The flag needs no second function for each call, and the exact measures show if it costs something.
- **The price:** a test that stopped because the machine was busy, for example at the end of a `timedwait`, keeps this result until its code changes or somebody runs it again.

**The sentences that change** in [architecture-decisions.md](../../documentation/design/architecture-decisions.md):

| Now | New |
| --- | --- |
| Decision 180: "**A test that declares `outside_effect` has the clocks of the system, and it runs each time.**" | "**A test that declares `outside_effect` has the clocks of the system. Its result stays until a name of its record changes, and it can be old when the run touched the outside.**" |
| Decision 49: "**The store keeps no result of a test** in which a search made a `WeakRef` empty." | "**A result of a test in which a search made a `WeakRef` empty can be old.**" |

**Three more texts follow from them.** The owner did not see these in the approved plan, so the report before the land names them:

- **The invariant "The result of a test depends only on the code"** in [architecture-invariants.md](../../documentation/rule/architecture-invariants.md): "A result that the machine can change is not kept." becomes "A
  result that ended at a limit of the machine is not kept, and an answer counts each kept result that something outside of the program can change."
- **The invariant `GAR-KEPT-EQUALS-NEW` and the requirement `GR-CORRECT-REUSE`** say that a kept result is equal to a new one. Both get one exception: the result of a test that used something outside of the program.

**Rejected: only the tests that touched nothing outside keep their result.** 674 tests still run, and a `set` needs 46 s.

## 4. The steps

Each step is a commit with its tests, on one branch. The land needs the word of the owner.

- [x] **Step 1: the record names a made type.** First the proof: a probe asks `ASK_SELECTION` for each of the 469 made types that selected a method in the measured run.
  **Stop:** when the server can not answer for a kind of type, the plan stops here, and the owner gets the facts. Then rule 1, with a random comparison: programs whose tests make types, a change, and
  each kept result against a new run.
  *Done when* the answers of the probe are the methods that the run took, 469 of 469; a new method for a made type and a change of its struct each start the test again; and the random comparison has
  no difference in 200 programs.
  **Done on 2026-12-28.** The facts:
  - **The proof:** a `set` with all 1,395 tests asked 933 different questions with a made type. For 908, the server gives the method that the run took. The other 25 are instructions of the language, such as
    `push!`, where the run has no method. No answer differs.
  - **The record** has a row with the slot 0 for each made type (`record_made_types` in `runtime/MadeType.h`), and both servers make the name from it (`read_made_types!`).
  - **A fault that the random comparison found:** a call such as `Wrap{T}(value)`, whose `T` only the run knows, stood in the record with the open type. So a new method `Wrap{T}(value::Vector{T})` did not start
    the test again. The record now has the type in the braces that the run gave (`make_selected_name`).
  - **The random comparison:** `again` with 10 rounds has 500 edited programs, 14,816 kept results and no difference. 206 of the edits change a program whose tests make types.
- [x] **Step 2: each result stays.** Rule 2, with the columns for the note and for the error of a stopped test, `can_be_old_count`, `--again-outside`, the help text and the sentences above. The step also
  measures the search for 1,395 kept results. When it needs more than 0.5 s, a `set` looks only at the tests with a name whose key changed.
  *Done when* a second `set` that no test reaches needs at most 3 s in the store with all platform tests, with 4 processors; `--again-outside` runs exactly the counted tests; and each kind of touch and
  each end without a result has a test.
  **Done on 2026-12-28.** In the store with all platform tests, with 4 processors, a `set` that no test reaches needs 1.7 s and then 1.3 s. It needed 60 to 71 s before. The first one after a start of the
  server needs 10.8 s. 1,346 tests pass, 636 of them have a result that can be old, and `--again-outside` ran exactly these 636 in 62 s. The facts:
  - **The key of a long tuple type was too large.** A record names each type that the run made, also a tuple with thousands of parts. The code of its description had the whole type of LLVM for each part, so
    its size grew with the square of the length: 164 MB for one tuple, and 336 MB for the 7,092 types in the records of the platform tests. The code now has the type one time, with a name (`DESCRIBED_TYPE` in
    `compiler/Description.gl`).
  - **A record that is not complete has no selections.** The rows that say what the made types are come at the end of a test. They were missing for a test that crashed, and for one whose record can not
    name a symbol. The other rows still had the numbers of these types, so the server stopped with a fault. Such an answer now has no selections and holds only for its run (`has_record` in
    `runtime/TestRun.c`).
  - **A kept reason depends on the names that it shows.** After a new name of a struct, the kept reason of a stopped test still had the old name. Each name of a type in a text of the run process now goes into
    the record (`name_type` in `runtime/Machine.c`, `put_name` in `runtime/Print.c`), so the test runs again after a new name.
  - **The save of the results** gives each name its key one time for each request, and not one time for each test: the 1,420 records have 9,963,807 names, and 170,081 of them are different.
  - **The search for the kept results** needed 1.6 s, more than the 0.5 s of this step. So it became cheaper, and a `set` still looks at each test. The server reads the names of a run as one block of memory
    (`read_words_column` in `server/Database.gl`), keeps the key of a name and its marks in pages by the number of the name (`NameKeys` in `server/TestRun.gl`), and makes no list of names for a test
    that passed.
  - **The record names each symbol that a type can hold.** One test of the platform ran at each `set`, because its type has a symbol with a `-`. The run process and the server now write it as
    `Val{Symbol("a-b")}`, as the compiler does.
  - **A missing type is no name.** On `main`, `fieldtype` stops for a type that the run made, "because no text of the program names this type". A new text can change this, and the record can not name it. So such a
    result holds only for its run (`has_unnamed_need` in `runtime/Machine.c`).
  - **The name of a field in a kept reason** is in the record too, as in "the program reads the field `value` of Cell before its first write". The random edits in `LanguageServerTest` found that the server
    could not read this row.
  - **The count of the tests of a lost field name** took only the tests that ran in the request. After a new name of a field, a test that stops at the old name can now have a kept result from another branch,
    and the answer then said that no test reaches the use. Both servers now count each test from its record, also one with a kept result, and decision 184 says so.
  - **The random comparison:** `again` with 10 rounds has 500 edited programs, 15,224 kept results and no difference. It compares the reasons too, and the count of `--again-outside`.
- [x] **Step 3: `read_selections` makes each name one time.** The server keeps the name of a row that it already read in the same answer.
  *Done when* the read of the 1,395 results needs at most 3 s in place of 12 s, with the same names, and the exact measures have a row for a `set` that no test reaches, in a program with 200 tests that make
  types and touch the outside.
  **Done on 2026-12-28.** The read of the results of all 1,448 tests needs 2.4 s of processor time in place of 12 s. `RowNames` in `server/TestRun.gl` gives the name of a row from the path of its numbers, so
  the server makes each name one time. The row of the exact measures is in the group `kept-tests` of `test/run-measures.jl`.

**Before the land:** the near tests, the random comparisons, the exact measures, and a new seed that is equal in two rounds. The computed tables change, so each store computes its answers again at the
first start.

**Done on 2026-12-28, with `main` 3ee12db40:** 32 near test files pass; 12 kinds of random comparisons have no difference; the seed is equal in two rounds. In the exact measures, one row is worse than on `main`:
from the edit to its results when no other test reaches `wrap`, with 1.4 % more instructions. Five rows are better, with 0.5 to 9 % less. The row with 1 edit by others has two values, 157 and 163 million
instructions, and it had two on `main` too, 172 and 178 million; the record is the higher one.

## 5. Not in this plan

- The two tests in `AssistantWakeTest` that wait 30 s each and then stop, and the word `outside_effect` that the converter writes.
- `test_task_group_table()`, which needs 12 s. Julia needs about 10 s for it without the time of its compiler, so the test itself is slow.
- The first `set` after a start with cold files, which needs about 15 s more for the load of the program.
