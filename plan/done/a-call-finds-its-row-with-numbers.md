# A call finds its row with numbers

> **Status (2026-12-29):** done, and on `main` since 2026-12-28 (f33f847e8). **The owner** approved this work on 2026-12-28: "make the search for the row of a call faster".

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
- **Each row has one place.** A new row takes the place of the old one. *This changed with [fault 489](#fault-489-two-calls-of-a-loop-with-one-place): a row has two places.*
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

**More than one thread:** the code of a program runs on one thread, and a search for free memory does not read these rows. Step 5 of [the plan for tasks](../pending/a-program-has-tasks-files-and-processes.md) must give
each thread its own near rows, or write a row in one step.

## The steps

- [x] **1. Measure the ideas** in the three sets.
- [x] **2. Build the near rows** in the run process.
- [x] **3. Test the end of a row:** [NearRowTest.jl](../../test/NearRowTest.jl), 34 checks. A run process that never empties the near rows is the deliberate fault. The test then fails after new methods, a
  merge, another supertype and fields at other places. It passes after a deleted method and an own property, so for these two the test compares only the answers. In
  [InstanceCommandTest.jl](../../test/InstanceCommandTest.jl), two older tests fail with this fault too: a new method that wins, and a value of a struct with another supertype.
- [x] **4. Test the seed in git.** The change is only in the C code of the run process, so no rule in [seed.md](../../documentation/package/server/seed.md#when-git-needs-a-new-seed) asks for a new seed.
  CloneTest and SeedTest pass with the seed that is there.
- [x] **5. Measure each group exactly.** Against the values of `main`, no row for instructions, memory or size gets more than 1.2 % worse. These are the files of Bodies, GrownArray and Shapes with 4,096 bytes
  more: a file grows only by full pages, and the 704 bytes go over the end of a page there. The dictionary program needs 30 % fewer instructions.
- [x] **6. Report to the owner.** It is on `main`.

## The measures

The three sets as one executable, on 2026-12-28. Only the run process is different: before is that of 8544676dd, the commit of the three sets, and now is the same one with the near rows. The instructions are the lowest
of 8 runs, in turn.

| | Before | With the near rows |
| --- | ---: | ---: |
| instructions, in millions | 78,774 | 63,242 (−19.7 %) |
| cycles, in millions, the lowest | 21,755 | 18,416 (−15.3 %) |
| cycles, in millions, the middle | 21,961 | 18,498 (−15.8 %) |

The small run process, which each executable has, has 347,200 bytes in place of 346,496 on `main` 6990641d9 (+704).

One call in a loop, as an executable with 12 structs and 4 methods, with the run process of `main` and with the near rows, on 2026-12-28. The numbers are for one call with its part of the loop.

| | Instructions before | now | Cycles before | now |
| --- | ---: | ---: | ---: | ---: |
| a call with 3 open values, 27 different calls | 435 | 307 | 77 | 54 |
| a field of an open value, 12 structs | 183 | 71 | 33 | 15 |
| a call with 3 open values, 1,728 different calls for 1,024 places | 442 | 374 | 98 | 83 |

## Fault 282: an end in the middle of a new row

**The owner** approved the repair on this branch on 2026-12-28. The time limit can end a run between two instructions of C code, and the process of `giulia run` continues with the next step. Three places of the table of selections
left a wrong state then, also on `main`:

- `grow_selections` wrote the new room before the new table was there, so the next step read behind the end of the old table.
- `make_key_room` did the same with the keys.
- `add_selection_row` wrote the row before it counted its key. The next key took the place of this key, and a call could find the row of another call.

Now a room is written after its memory, the key is counted before the row, and the block of methods, without which a row is empty, is written last. An end between them loses at most rows, and a call selects its method again.

**The proof:** [SelectionEnds.c](../../test/SelectionEnds.c) has the code of `Machine.c` in it and stops the work after each count of instructions, 5,905 ends. Then it asks for each row. The code before the repair fails at the first new row.
The test fails too when only one of the places, or the order of the mark of the near rows, is taken back. It does not end the work in the middle of a function of the C library.

## Fault 489: two calls of a loop with one place

The program `DictionaryCopies` needed 14 % more instructions after a join of branches that did not touch its code. Two calls of its loop had the same place in the near rows, so none of them found its row in any round. The numbers
of the types decide which calls meet, and they come from the order in which the program got its types.

**The repair of 2026-12-31:** a row has two places, which its hash gives. A new row takes its first place, the old row there moves to its other one, and so on for at most four moves.

The numbers are from a simulation with 2,000 loops for each cell. It gives the share of the loops in which some call finds no row in each round.

| Calls in the loop, places | One place | The place beside it as the second one | Two places from the hash, 1 move | 4 moves | 16 moves |
| --- | ---: | ---: | ---: | ---: | ---: |
| 8 calls, 64 places | 34.6 % | 5.2 % | 3.9 % | 0.1 % | 0.1 % |
| 12 calls, 64 places | 66.7 % | 17.1 % | 14.9 % | 0.1 % | 0.1 % |
| 24 calls, 64 places | 99.0 % | 76.8 % | 70.8 % | 9.9 % | 1.1 % |
| 32 calls, 128 places | 98.5 % | 62.5 % | 54.9 % | 2.4 % | 0.1 % |
| 48 calls, 128 places | 100.0 % | 95.4 % | 93.7 % | 20.5 % | 1.7 % |

Sixteen moves are better only for a loop with many calls, and a program with more calls than places would pay for them at each new row.

**Where the second place is asked:** the code of a call looks only at the first place, as before. The five rare functions that ask the table of selections look at the other place before. When the code of each call looked at both places,
each call needed six instructions more.

**The proof:** `DictionaryCopies` in 26 orders of builds, each one after other small programs. The numbers are the instructions of one round of its loop.

| | 19 orders | 7 orders |
| --- | ---: | ---: |
| before | 343,247 | 381,132 to 389,532 |
| with the repair | 343,247 | 348,833 to 348,847 |

The run process `giulia` gets 384 bytes of code, which pass the end of a page, so its file gets 4,096 bytes larger. The run process of an executable keeps its size on the disk.

**The tests:** [SelectionEnds.c](../../test/SelectionEnds.c) has 200 loops with 12 random calls, and a model for 200,000 random searches: calls with one hash, new versions of the program and each room of the table. Six
deliberate faults make it fail: a move to another place, a key without its second word, a moved row with the answer of the new one, a row that stands two times, a row that a new version keeps, and only one move.
