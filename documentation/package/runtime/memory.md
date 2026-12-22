# The memory of a run

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [machine-code.md](../compiler/machine-code.md)

This document says where the values of a program lie while it runs, and how the run gets memory back. The plan is
[the-program-gets-its-memory-back.md](../../../plan/pending/the-program-gets-its-memory-back.md): its steps 1 and 2 are built.

## The region and its two forms

A run keeps its structs that can change, its arrays and its texts in a region of memory. The region has the size of the limit of the run: 4 GB, or
less when the request says so. In an executable, it has the size of the memory of the machine, or the half of the addresses that a limit gives
([decision 89](../../design/architecture-decisions.md#89-an-executable-takes-the-half-of-the-addresses-that-a-limit-gives)). The pages also need addresses beside the region:
a sixty-fourth of its size for the marks, and a half for the list of the work of a search. [Machine.c](../../../runtime/Machine.c) has two forms of it:

| Run | Where its values lie | When memory becomes free |
| --- | --- | --- |
| a run of `call_function`: a test, a function of `run-functions`, a step of a program that runs, an event of the server in the language, an executable | in pages of 64 KB | a search frees each page without a live value |
| a traced run of `compare-test-runs`, and the compiler in the process of Julia | one after the other | at the end of the run |

The function `allocate` of the machine chooses the form. The code of a program takes memory from the room, from `next` to `end` of the machine, and
calls `allocate` only when the room has no space. So the compiler writes the same code for both forms. A traced run pairs the values of its two runs
by their places, and the compiler in Julia gives its region back as a whole, so no search starts in these runs.

```
pages:   | a  b  c  d  ... free |  e  f  g ... |  h (20 KB, pages of its own) |  free  |  ...
          ^ room: next ... end   (the page of the room)
```

## The pages

 New values lie one after the other in the room of a page. A value larger than 16 KB gets pages of its own. A page is cleared before
its next use, so each part of a value that the code did not write yet is 0. Each run starts with all pages free. After a run, the process keeps
16 MB of pages, and gives the others back to the system. An instance is the exception: it keeps its region between its requests, and the values
that its variables reach live in each next run ([instance.md](instance.md)). A search gives pages back during the run too, in step 6 below.

## When a search starts

 In `allocate`, so only where the program makes a value: when the run took 256 MB of pages since the last search, or as many
as were alive after it when this is more, and when no free page is left. In a region smaller than 1 GB, a quarter of the region takes the place of the
256 MB, so a move finds free pages. A run that needs less than 256 MB has no search. A program can also start a search with `GC.gc()`, as in Julia.
In a traced run and in the compiler in the process of Julia, `GC.gc()` does nothing, because nothing becomes free during these runs
([decision 95](../../design/architecture-decisions.md#95-gcgc-starts-a-search-and-a-search-gives-free-pages-back-to-the-system)). With a setting of the tests, a
search also starts at a check of the code ([the settings of the tests](#the-settings-of-the-tests)).

## The search

The search (`search_memory`) first clears 16 KB of the stack below its frame. Its frames lie where a function that returned had its frames, and an
old address there would keep a dead value alive.

1. It reads each word of the stack of the run, from its own frame to the start of the run, and the registers that the callers keep. In an instance,
   it also reads the words of the variables. A word counts
   when it points into a value, with the 8 bytes before the value, or exactly to its end. In a page that got values after the last search, the values
   lie one after the other, so the search walks from the start of the page to the word. In another page, only a value with a mark of the last search
   counts, because a value without one was dead then.
2. It clears the marks of the pages in use, because a page is free only with clear marks. Then it marks these values, each fixed value, and each
   value that a pointer of a marked value names. The description of the type says where the pointers are.
   The 8 bytes before a value tell if it is in the pages, and not its address: an array without room has a block of 16 bytes, so the address of its
   elements is the end of the block, and it can be the end of the used pages. A block of
   elements counts with all its room, because the code can hold the address of the elements without the array. A place behind the last element holds 0,
   or a value that a search kept before. After `popfirst!`, the array starts at a later element of its block, and the search finds the start of the block
   from the number before this element ([An array that drops its first elements](#an-array-that-drops-its-first-elements)).
3. It frees each page without a marked value. A large value frees all its pages.
4. It moves the values of each nearly empty page, with less than half of its bytes alive, into free pages, one after the other. The 8 bytes before an
   old value then hold its new address. A page that a word of the stack points into does not move, so a word of the stack never needs a correction.
   The page of a fixed value or of a value with the bit of C does not move, and for an array also the page of its block of elements, because C keeps
   the address of the elements. A page that the process still shares with a copy of itself, or with the process that it is a copy of, does not move,
   and neither does a page that such a page points into. The search reads which pages are shared from `/proc/self/pagemap`. The page of zeros of the
   kernel, which it maps where the run read memory that it never wrote, does not count
   ([decision 97](../../design/architecture-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)).
   A page moves only when its values fit into free memory, and a large value never moves.
5. It corrects each pointer of each marked value, and the elements of each array, to the new address. It writes only where a pointer changes. Then it
   frees the emptied pages.
6. It gives the system back each free page that the run wrote, beyond as many as the run can take until the next search. The pages that stay cost
   only a clear when the run takes them again.

```
before:  page 1 | a . . . . . b |   page 2 | . . c . . . . |   page 3 (a word of the stack points to d) | d . . . |   free
after:   page 1 free             page 2 free                  page 3 | d . . . |                          | a b c |
```

The marks are one bit for each 8 bytes of the region, beside it. A walk over the marks of a page reads 64 bits at a time. The list of the pages, the marks and the lists of the search are mapped without memory
behind them, so a run uses only what it writes ([decision 91](../../design/architecture-decisions.md#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value),
[decision 92](../../design/architecture-decisions.md#92-a-search-moves-the-values-of-each-nearly-empty-page)).

## An array that drops its first elements

An array is the address of its elements, their number and their room. The elements lie in a block of their own, after the type of the array and the
room of the block. `popfirst!` leaves the other elements at their places. It moves the address by one element, and it writes the number of
the dropped elements as a negative number into the 8 bytes before the new first element:

```
                 block                                             array
[a, b, c]        | -type | room 4 |  a   |  b   |  c   |      |    elements at a, count 3, room 4
popfirst!        | -type | room 4 |  -1  |  b   |  c   |      |    elements at b, count 2, room 3
popfirst!        | -type | room 4 |  -1  |  -2  |  c   |      |    elements at c, count 1, room 2
```

- **A room is never negative,** so the sign of the 8 bytes before the elements says if the array dropped some. `get_block` of [Machine.c](../../../runtime/Machine.c) gives the
  start of the block from this number. The code for an index, `length`, `push!`, `pop!` and a loop does not know about it.
- **The place of a dropped element holds no pointer,** so its value does not stay alive.
- **A `push!` into a full array that dropped as many elements as it has** moves the elements to the start of the block and takes no memory. So a queue
  that keeps its length keeps its block, and each element moves about once.
- **Elements whose size is no multiple of 8 bytes,** such as `Bool`, `UInt8`, `Int32` and `Char`, have no place for the number, so they move.
- **In a traced run,** a full array always gets a new block, because both runs must ask for the same memory
  ([decision 155](../../design/architecture-decisions.md#155-popfirst-leaves-the-other-elements-at-their-places)).

## The settings of the tests

 [Setup.jl](../../../test/Setup.jl) sets three variables for each run process of the tests:

| Variable | What it does |
| --- | --- |
| `GIULIA_SEARCH_EACH=100` | A search after each 100 values, or after as many values as were alive after the last search when this is more. `end` of the machine is then `next`, so each value comes through `allocate`. |
| `GIULIA_MOVE_ALL` | Each search moves the values of each page that can move, also of a page that is not nearly empty. |
| `GIULIA_CHECK_MEMORY` | A free page gets the byte `0xdb` in each place, so a read of it shows. After each call that ends with a result, a check walks through each value that can live: each value of a page that got values after the last search, and each marked value of another page. Each value needs a description that fits it, each array a block that fits it, and each pointer into the pages must name a value that can live. |

`GIULIA_SEARCH_EACH_CHECKS=n` starts a search at each n-th check of the code, or after as many checks as values were alive after the last search
when this is more ([machine-code.md](../compiler/machine-code.md#the-checks)). So a search also runs in a loop without calls and without new values.
The test of the checks and the random comparison `memory` set it to 1. The tests do not set it for each run: a search costs as much time as many
thousand checks, and it reads the whole stack, so with 100 a deep recursion reaches its time limit before its stack is full. The tests of a full
stack set `GIULIA_SEARCH_EACH=1000000` for the same reason.

## The report about the searches

A search stops the program while it runs, and nothing outside of the process can see it. With `GIULIA_SEARCH_REPORT=<path>`, an executable adds one
line to this file at its end:

```
searches 14 longest_ns 1873201
```

The line has the count of the searches of the process, and the time of the longest one. The time goes from the start of `search_memory` to its end. The
output, the error output and the exit code stay as they are, and a run that breaks writes the line too. When the process can not write the file, it
says so on the error output. A program that starts another executable gives it the variable, so the file then has a line for each of them. Without the
variable, the process reads no clock and writes nothing. The group `programs` of [run-measures.jl](../../../test/run-measures.jl) reads the report for
the rows "longest search for free memory".

## What a program sees of the memory

| Function of the language | What it does |
| --- | --- |
| `GC.gc()` | starts a search now ([decision 95](../../design/architecture-decisions.md#95-gcgc-starts-a-search-and-a-search-gives-free-pages-back-to-the-system)) |
| `objectid(value)` | gives a number: from the contents of a value that can not change, and from the run at the first ask for a value that can change. The number stays when the value moves ([decision 98](../../design/architecture-decisions.md#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask)). A value of an open type has the number that it has with its exact type ([decision 114](../../design/architecture-decisions.md#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)). |
| `fix_address!(value)`, `free_address!(value)` | keeps a value alive and at its place while C holds its address in a way that the compiler does not see ([machine-code.md](../compiler/machine-code.md#what-belongs-to-the-code)) |

A run that takes more memory than its region has ends with the outcome `stopped`, and the reason gives the bytes.

## Limits of today

- A page that a word of the stack points into does not move. A word of the stack that looks like an address keeps a dead value alive.
- A program has no weak references yet. A value stays fixed only until the end of its run, because the memory of the run ends then.
- A large value never moves, so many large values of different sizes can leave free pages that no new large value fits into.
- The search runs in the thread of the program. A run has one thread.
- A search with many waiting calls is slow: about 10 µs for each call that holds an address in a new page, so 0.4 s with 40,000 calls (2026-12-22). For each
  address in such a page, the search goes through the values of the page from its start.
- Step 3 of the plan has its parts 1 to 3: `try` and `throw`, the exceptions of the faults, and a full stack as an exception. The rest of step 3 and steps 4 to 6
  are open: the list of the calls, the report of a fault with exceptions, scoped values and dictionaries, the check before an update, and the proof with its measures.
