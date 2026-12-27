# A fault in an executable names its place

**State:** a proposal of the assistant (2026-12-27). Nothing is built. The owner decides.

**In short:** the executable writes the places of the calls that waited, as numbers, and `giulia explain-fault <file>` gives their names from the store. Each file gets about 0.5 kB of code and no table.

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

The store has all three. [The table of the calls](../../documentation/package/compiler/machine-code.md#the-table-of-the-calls) holds the first two, about 96 bytes for each 1,000 bytes of code. The executable has none of them.

## The three ways

| | A: the file writes places, and the store names them | B: `giulia build … --profile` | C: tables and names in each file |
|---|---|---|---|
| What the person sees | one more line with numbers | the list, with the functions by number or by name | the list |
| Who can read it | the store that made the file, with `giulia explain-fault <file>` | without names: the same store | each person |
| A file that only gives a number, 0.29 MB | about 0.5 kB of code: no page or one page of 4 kB (1.4 %) | the whole `giulia` as the run process: + 0.6 MB | one or two pages |
| `giulia`, 5.3 MB of code, 5,424 functions | the same | + 0.5 MB | + 0.5 MB, and about 0.2 MB of names |
| The whole editor, about 48 MB of code | the same | + 4.6 MB | + 4.6 MB, and about 5 MB of names |

The two numbers of the whole editor are estimates: the JSON editor has 8.1 MB of code for 5,517 definitions, and the whole editor has 32,599. A name counts as 40 bytes.

**Way A in detail.** At a fault, the run process looks at each word of the stack, from the stack pointer that each entry of the machine keeps. When the word is an address in the code of the program, it writes the place of the word in the stack and the place of the address in the code. Some of these words are old and belong to no call that waits. The store finds them: it knows the size of each frame, so it goes from the first return address to the next one and takes only those. The answer is exact, and the file has no table.

The command reads the file too. The file has its program, its processor, its safety level, and the slot, the place and the code of each function. So the store compares the code of each function in the list with its own, and never gives a wrong name.

The same fault, after this change:

```text
editor: the index 5 is outside, the number of elements is 4
editor: made from program 12 of main; its calls are 0:1f3a0 6:20c14 9:44e10 31:0a2f8
$ giulia explain-fault editor < output.txt
the index 5 is outside, the number of elements is 4
  items[place]            find_label(Vector{Label}, Int), line 7
  find_label(items, 5)    draw(Window), line 31
```

## The recommendation: way A

- **It costs almost nothing in each file,** so it needs no option, and it also works for a file that a person already has.
- **It is the same rule as P7 and section 5.4 of [the plan of the profile](a-profile-names-the-functions-that-cost-time-and-memory.md):** the file has numbers, and the store has the names. A file with `--profile` can write the list from its own table later, and it needs the same command for the names.
- **Its limits:**
  - The names need the store and the file. After a `collect` of the program, or when another version of `giulia` made other code, the answer says that there are no names. The person then builds the program again.
  - An exception that goes through a `catch` or a `finally` has lost the calls of its first throw. The line has the calls that wait for the function with the `catch`. A list at each throw would cost time in each program that catches exceptions.
  - A long stack gives a long line, so the line has the first 200 and the last 50 places.
- *Against C:* P7 already rejected tables in each executable. *Against B alone:* a fault comes when nobody expects it, and the person did not build with the option.

## The steps

- [ ] **Step 1:** the small run process writes the places. *Done when* the size of the smallest file is measured, and each fault of [the table of the ends](../../documentation/package/runtime/executable.md#the-start-and-the-end-of-a-run) has the line.
- [ ] **Step 2:** `giulia explain-fault <file>` names them. *Done when* the list is equal to the list of a test with the same fault, for random programs with small functions that lie in others, and for a call with a value of an open type.

## The question for the owner

Way A, B or C? And if A: can the line stand in each output, or only with an option of `giulia build`?
