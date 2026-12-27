# A fault in an executable names its place

**State:** in work on the branch `fault-place` (2026-12-27). **The owner** approved way A on 2026-12-27 at 16:31 local time ("Yes to question 1 and 2"), and the sizes of the frames in each file at 17:00 ("yes to both, the four new records and the exact fault message").
The land and the push need a word of their own, with the measured numbers.

**In short:** the executable writes the calls that waited, as numbers, and `giulia explain-fault <file>` gives their names from the store. Each file has the size of the frame of each function, 1 or 2 bytes for each one, and no other table.

## The problem

A fault in an executable says only what went wrong, and not where:

```text
editor: the index 5 is outside, the number of elements is 4
editor: made from program 12 of main
```

A test names the calls that waited, with their expressions. The whole editor becomes an executable, so each fault there needs a search today. Stock Julia, and an app of PackageCompiler, write a `Stacktrace` with the function, the types of its arguments, the file and the line.

## What a list of the calls needs

1. **The size of each frame,** to go from one return address to the next one.
2. **The number of each call,** and the functions whose copies lie around it.
3. **The names and the expressions.**

The store has all three. [The table of the calls](../../documentation/package/compiler/machine-code.md#the-table-of-the-calls) holds the first two, about 96 bytes for each 1,000 bytes of code.

## The ways

| | A: the file writes places, and the store names them | B: `giulia build … --profile` | C: tables and names in each file |
|---|---|---|---|
| What the person sees | numbers at the end of the second line | the list, with the functions by number or by name | the list |
| Who can read it | the store that made the file, with `giulia explain-fault <file>` | without names: the same store | each person |
| `giulia`, 5.3 MB of code, 5,424 functions | see the measures | + 0.5 MB | + 0.5 MB, and about 0.2 MB of names |
| The whole editor, about 48 MB of code | see the measures | + 4.6 MB | + 4.6 MB, and about 5 MB of names |

- *Against C:* P7 of [the plan of the profile](a-profile-names-the-functions-that-cost-time-and-memory.md) already rejected tables in each executable. *Against B alone:* a fault comes when nobody expects it, and the person did not build with the option.
- **Way A has two forms.** The first proposal was a scan: the file writes each word of the stack that is a place in the code, and the store takes the true ones. A trial showed that the store can not do this with certainty, because an old word often leads to a true one.
  So the second form has the size of each frame in the file.

The design is in [executable.md](../../documentation/package/runtime/executable.md#the-calls-that-waited-at-a-fault) and in [decision 279](../../documentation/design/architecture-decisions.md#279-an-executable-writes-the-places-of-the-calls-and-the-store-names-them).

## What the work found

- **A list at each throw is too slow.** The first form made the list at each throw. A throw that a `catch` takes went from 172 to 225 cycles, which is 30 % more. So such a throw keeps only the first four words of the stack. The words are read one by one: a copy with reads of 16 bytes needed 10 to 14 % more cycles, with only 1 % more
  instructions, because the code wrote these words just before.
- **The first place alone does not help enough.** With only this place, a `finally` lost the calls between the throw and its function, and the main loop of the editor can lie in a `finally`. So the handler of a `finally` has a mark, and a throw makes the complete list when no `catch` waits.
  Only the machine code of a function with a `finally` changes.
- **The small run process has little room.** The code of the walk is a part of `Executable.c`, because each separate C function costs 50 to 70 bytes in the read-only pages, and a new page costs 4,096 bytes in each file.

## The steps

- [ ] **Step 1:** the run process writes the calls. *Done when* the size of the smallest file is measured, and each fault of [the table of the ends](../../documentation/package/runtime/executable.md#the-start-and-the-end-of-a-run) has the line.
- [ ] **Step 2:** `giulia explain-fault <file>` names them. *Done when* the list is equal to the list of a test with the same fault, for random programs with small functions that lie in others, and for a call with a value of an open type.
- [ ] **Step 3:** the measures for the question of the land: the smallest file, `giulia`, the sizes of the frames for the whole editor, and the time of a throw that a `catch` takes. *Stop* when the whole editor needs more than 0.3 MB, when such a throw is more than 2 % slower, or when the
  smallest file grows by more than one page.

## The measures

**The time of a throw** that a `catch` takes, in the instructions and the cycles of one throw (run 2, the median of 11 rounds, load 9 to 11). The number behind the name is the depth of the calls. The cycles come from two runs at different speeds of the processor, so compare them only in one row.

| Row | Instructions, `main` | Instructions, branch | Difference | Cycles, `main` | Cycles, branch |
| --- | --- | --- | --- | --- | --- |
| `catch 1` | 615.2 | 626.2 | +1.8 % | 272 to 275 | 277 to 278 |
| `catch 10` | 687.2 | 698.2 | +1.6 % | 297 to 299 | 293 to 299 |
| `catch 100` | 1407.7 | 1418.7 | +0.8 % | 560 to 567 | 551 to 557 |
| `finally 10` | 1282.3 | 1306.3 | +1.9 % | 598 to 614 | 588 to 594 |

Each word more costs 2 instructions. Five words gave +2.1 % and +2.2 % in the first and the last row, so the number of the words is four: the limit is 2 %.

The other measures come with the runs 3 to 6.
