# A call finds its row with numbers

**The owner** approved this work on 2026-12-28: "make the search for the row of a call faster", on a branch, without a land.

## The problem

A call with open values asks the table of selections for its method. A property and a field by its name ask it too. In three slow sets of the tests of the editor, `find_selection_row` in
[Machine.c](../../runtime/Machine.c) needs 14.8 % of the cycles alone.

I counted the searches of these three sets on 2026-12-28, with the run process of 8544676dd:

| What | Count |
| --- | ---: |
| searches | 136 million |
| for the method of a call, for a field, for a called field, for a property | 72.6, 23.2, 17.1 and 21.4 million |
| rows in the table at the end | 6,954 |
| searches that find their row at the first place | 77 % |
| searches whose row has types that its selection read | 0 |

So the walk through the table is short. The cost is the work for each search: the address of the description of each type, the hash of these addresses, the row, and the key of the row in a second array. A property
also reads the names of its type first.

## The way

The run process has a small table before the table of selections: the **near rows**. The key of a near row has the *numbers* of the slot and of the types. So a call that finds its row there reads no
description, no name and no block of methods.

- **Two words are the key.** The first one has the use, the slot and the first type. The second one has the other types, or the address of the name. A call with more than three types, or with a type as a
  value before its last place, uses only the table of selections.
- **Each row has one place.** A new row takes the place of the old one.
- **The near rows know nothing about a change.** The numbers stay when a type gets another description. So each new run, each new entry and each new name of a program empties them. They hold only for the program
  table of the run. A traced run has two tables with other code for the same slots, so it uses only the table of selections.
- **The room grows with the table of selections,** from 64 to 1,024 places of 32 bytes, and lies behind it in the same memory. A program with few rows writes into no more pages.
- **The slow ways are rare functions now,** so the C compiler makes them small, and an executable gets no page more.

- **The time limit can end a run at each instruction,** and the process of a program continues with the next step. So the mark that there are near rows is written before the row, and their place and their size
  fit together at each moment while they grow.

**Rejected:**
- *The key in the row of the table of selections.* It saves the read of the second array, but the hash and the descriptions stay.
- *The last row at the place of the call.* It needs other code for each call, so each executable gets larger.
- *One counter for the changes of all types.* No search of an executable checks a type now, so nothing can go away there.
- *2,048 places.* The three sets need 0.4 % fewer instructions, for two times the memory.

**More than one thread:** the code of a program runs on one thread, and a search for free memory does not read these rows. Step 5 of [the plan for tasks](a-program-has-tasks-files-and-processes.md) must give
each thread its own near rows, or write a row in one step.

## The steps

- [x] **1. Measure the ideas** in the three sets.
- [x] **2. Build the near rows** in the run process.
- [x] **3. Test the end of a row:** [NearRowTest.jl](../../test/NearRowTest.jl), 34 checks. A run process that never empties the near rows is the deliberate fault. The test then fails after new methods, a
  merge, another supertype and fields at other places. It passes after a deleted method and an own property, so for these two the test compares only the answers. In
  [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl), two older tests fail with this fault too: a new method that wins, and a value of a struct with another supertype.
- [x] **4. Test the seed in git.** The change is only in the C code of the run process, so no rule in [seed.md](../../documentation/package/server/seed.md#when-git-needs-a-new-seed) asks for a new seed.
  CloneTest and SeedTest pass with the seed that is there.
- [ ] **5. Measure each group exactly.** No row gets more than 2 % worse, and an executable gets less than 4 kB larger.
- [ ] **6. Report to the owner.** The land needs a word of its own.

## The measures

The three sets as one executable, with only the run process changed, on 2026-12-28. The instructions are the lowest and the cycles the middle of 4 runs, in turn, on a computer with other work.

| | Before | With the near rows |
| --- | ---: | ---: |
| instructions, in millions | 78,822 | 63,278 (−19.7 %) |
| cycles, in millions, the lowest | 21,783 | 19,862 (−8.8 %) |
| cycles, in millions, the middle | 26,597 | 22,981 (−13.6 %) |
| the small run process of `main` 6990641d9, in bytes | 346,496 | 347,200 (+704) |

The cycles change much with the other work of the computer. An earlier version, in 4 runs with less other work, needed 12.9 % fewer cycles at the lowest and 13.7 % fewer in the middle.

One call in a loop, as an executable with 12 structs and 4 methods, with the run process of `main` and with the near rows, on 2026-12-28. The numbers are for one call with its part of the loop.

| | Instructions before | now | Cycles before | now |
| --- | ---: | ---: | ---: | ---: |
| a call with 3 open values, 27 different calls | 436 | 309 | 78 | 53 |
| a field of an open value, 12 structs | 183 | 71 | 32 | 15 |
| a call with 3 open values, 1,728 different calls for 1,024 places | 441 | 373 | 94 | 83 |

## Found, and not repaired here

- `grow_selections` writes the new size of the table of selections before the new table is there. When the time limit ends a step of `giulia run` between these lines, the next step can read behind the end of the old table.
  I saw this in the text of the code on 2026-12-28, also on `main`. No run showed it. A repair can hold the time limit there with `hold_time_limit`.
