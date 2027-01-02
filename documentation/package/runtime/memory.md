# The memory of a run

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [machine-code.md](../compiler/machine-code.md)

This document says where the values of a program lie while it runs, and how the run gets memory back. The plan is
[the-program-gets-its-memory-back.md](../../../plan/pending/the-program-gets-its-memory-back.md): its steps 1 and 2 are built, and
parts of its steps 3 and 4 ([below](#limits-of-today)).

## The region and its two forms

A run keeps its structs that can change, its arrays and its texts in a region of memory. The region has the size of the limit of the run: 4 GB, or
less when the request says so. A process of the server has 8 GB, because it checks and compiles whole programs ([below](#the-memory-of-the-server)). In an executable, it has the size of the memory of the
machine, or the half of the addresses that a limit gives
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
that its variables reach live in each next run ([instance.md](instance.md)). A search gives pages back during the run too, in step 7 below.

## When a search starts

 In `allocate`, so only where the program makes a value: when the run took a limit of bytes since the last search, and when no free page
is left. The limit follows the values that live after the last search (`compute_search_size`,
[decision 162](../../design/architecture-decisions.md#162-the-next-search-starts-after-32-times-the-bytes-that-live-from-64-mb-to-256-mb)):

| Bytes that live after the last search | The next search starts after |
|---|---|
| up to 2 MB, and before the first search | 64 MB |
| 2 MB to 8 MB | 32 times as many |
| 8 MB to 256 MB | 256 MB |
| more | as many as live |

In a small region, a quarter of the region is the largest limit, so a move finds free pages. A run that needs less than 64 MB has no search.

The first search after 64 MB is for the runs with few live values. It gives up as soon as it finds that more than 2 MB live, 1/32 of the new bytes: it then changes
nothing, and the next search starts when the run took 256 MB. That one goes to its end. So a run with many live values does not pay for an early search that would
give almost nothing back. A program can also start a search with `GC.gc()`, as in Julia.

**A request of the server searches late.** Its process ends with its answer, and then all its memory goes back to the system. So the server calls `delay_searches` at the start of the process. A search that is
due then reads how much memory the process can still take (`read_free_memory`): the free memory of the machine, or less when the control group of the process or a group above it has a limit. With 8 GB or
more, the search waits for 256 MB more, and then it reads the free memory again. The last limit is 512 MB: `delay_searches` also gets the part of 1 GB, or of a quarter of a smaller region, and the server gives 50 %. The same part holds for the bytes that
live: when more than 1 GB lives, the next search starts after half as many new bytes. With less than 8 GB, the search starts at once.
The memory of files that the system can take back counts as free, for the machine and for a group.

The pages that such a search frees stay for the run, because a new page from the system costs more than a clear. A process that lives long goes back to the limits of the table with `end_search_delay`: the next
holder, and the request of a program that runs. An executable, an instance, a test and a program that runs never search late
([decision 187](../../design/architecture-decisions.md#187-a-request-of-the-server-searches-for-free-memory-late)).

In a traced run and in the compiler in the process of Julia, `GC.gc()` does nothing, because nothing becomes free during these runs
([decision 95](../../design/architecture-decisions.md#95-gcgc-starts-a-search-and-a-search-gives-free-pages-back-to-the-system)). With a setting of the tests, a
search also starts at a check of the code ([the settings of the tests](#the-settings-of-the-tests)).

### The memory of the server

A process of the server can use 8 GB (`SERVER_MEMORY_LIMIT`), and a small machine or a job can have less than this. So the server calls `watch_free_memory` when it starts, and its copies keep the setting. The first 4 GB are as in each other run. Behind
them, a run that needs new memory from the system first reads how much the process can still take (`has_system_memory`), and again after each 256 MB. When less than 512 MB would be left (`SYSTEM_RESERVE`), the run searches, and then it stops:
`the run used 4563402752 bytes of memory, and the system has only 498073600 more for it`. Without this, the system would end the process with a signal, and the agent would not know the reason. A page that the run wrote before needs no new memory, so it
needs no look ([decision 267](../../design/architecture-decisions.md#267-a-process-of-the-server-has-8-gb-of-memory)).

## The search

The search (`search_memory`) first clears 16 KB of the stack below its frame. Its frames lie where a function that returned had its frames, and an
old address there would keep a dead value alive.

1. It reads each word of the stack of the run, from its own frame to the start of the run, and the registers that the callers keep. The stack of another task counts
   only when a value that lives names this task ([tasks.md](tasks.md#the-search-for-free-memory)). In an instance,
   it also reads the words of the variables. The value of each `with` that waits counts as such a word. A word counts
   when it points into a value, with the 8 bytes before the value, or exactly to its end. The last mark up to the word says where the value starts
   (`find_mark_before`). In a page that got values after the last search, the values lie one after the other and have no marks. So the first word that
   points into such a page makes a walk through it, which writes a mark at the start of each value (`mark_starts`). A deep recursion with an array in
   each frame has many words for one page, and only the first one pays for the walk. In another page, only a value with a mark of the last search
   counts, because a value without one was dead then.
2. It clears the marks of the pages in use, because a page is free only with clear marks. Then it marks these values, each fixed value, and each
   value that a pointer of a marked value names. The description of the type says where the pointers are. A tuple in the place of an open type says it
   itself: its form holds the types of its parts, and the search reads the description of each one (`find_next_pointer`).
   The 8 bytes before a value tell if it is in the pages, and not its address: an array without room has a block of 16 bytes, so the address of its
   elements is the end of the block, and it can be the end of the used pages. A block of
   elements counts with all its room, because the code can hold the address of the elements without the array. A place behind the last element holds no
   address, because `pop!` clears the place of an address, as Julia does. So a value that left its array can become free. After `popfirst!`, the array starts at a
   later element of its block, and the search finds the start of the block from the number before this element
   ([An array that drops its first elements](#an-array-that-drops-its-first-elements)).
   The bytes of a value are mostly not in the cache of the processor. So the search asks for the first 128 bytes of the next 32 values, and follows the
   one that waited for the longest time (`take_work`,
   [decision 282](../../design/architecture-decisions.md#282-a-search-fetches-the-next-values-before-it-follows-them)).
3. It puts `nothing` into each marked weak reference whose value has no mark ([Weak references](#weak-references)).
4. It frees each page without a marked value. A large value frees all its pages.
5. It moves the values of each nearly empty page, with less than half of its bytes alive, into free pages, one after the other. The 8 bytes before an
   old value then hold its new address. A page that a word of the stack points into does not move, so a word of the stack never needs a correction.
   The page of a fixed value or of a value with the bit of C does not move, and for an array also the page of its block of elements, because C keeps
   the address of the elements. A page that the process still shares with a copy of itself, or with the process that it is a copy of, does not move.
   The system shares each 4 KB alone, so a page of 64 KB is shared when one of its 16 parts is. A value that a pointer in a shared part names does not
   move either. A pointer in another part of the same page does not hold its value, because this process wrote that part and has it alone.
   The search reads which parts are shared from `/proc/self/pagemap`. The page of zeros of the
   kernel, which it maps where the run read memory that it never wrote, does not count
   ([decision 97](../../design/architecture-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)).
   Only a new copy can make a page shared that was not. So the search reads all pages only when the process made a copy, or became one, since the last search. Else it reads
   only the pages that were shared then, and a process without copies reads nothing (`find_shared_pages`). The C library tells the machine of each copy that it makes, and the
   holder of the server, which asks the system directly, calls `note_copy`.
   A page moves only when its values fit into free memory, and a large value never moves.
   The last search before a run stops chooses its pages in another way ([The last search](#the-last-search)).
6. It corrects each pointer of each marked value, and the elements of each array, to the new address. It writes only where a pointer changes. Then it
   frees the emptied pages.
7. It gives the system back each free page that the run wrote, beyond as many as the run can take until the next search. The pages that stay cost
   only a clear when the run takes them again.

```
before:  page 1 | a . . . . . b |   page 2 | . . c . . . . |   page 3 (a word of the stack points to d) | d . . . |   free
after:   page 1 free             page 2 free                  page 3 | d . . . |                          | a b c |
```

The marks are one bit for each 8 bytes of the region, beside it. A walk over the marks of a page reads 64 bits at a time. The list of the pages, the marks and the lists of the search are mapped without memory
behind them, so a run uses only what it writes ([decision 91](../../design/architecture-decisions.md#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value),
[decision 92](../../design/architecture-decisions.md#92-a-search-moves-the-values-of-each-nearly-empty-page)).

The time limit of a run does not stop a search in the middle, because a run ends only at a check ([the run of a function](runtime.md#the-run-of-a-function)). An instance without a backup keeps its memory after a stop, and a half search would leave marks without their values and
pointers to old addresses.

A search clears the stack below its first function, because an old address there would keep a dead value alive. The frame of that function itself is not clear. So it holds only words that the function fills: no struct that the system
fills in part, such as a set of signals, and no single byte. [MemorySearchTest.jl](../../../test/MemorySearchTest.jl) leaves old addresses on the stack and counts the values that live after a search.

### The threads of a search

A search stops the program, so each millisecond of it counts. A long search shares its two long steps between threads: the marks (step 2) and the corrections (step 6).

- **One thread marks the first 4 MB alone** (`ALONE_SIZE`), because the other threads need about this time to start. Only when more values live, the search starts helpers (`follow_with_helpers`). So a search of a small program never starts a thread.
- **How many:** at most 8 threads with that of the run, and at most the processors that the process can use (`find_most_threads`). A person can set another limit with the variable `GIULIA_SEARCH_THREADS` or the option `--search-threads`.
- **Fewer when other programs work:** no file of the system says how many processors are free for this process, because other processes can have the same ones. So each shared step measures it: a thread of a step always has work or looks for some, so it waits only for a processor.
  The next step has as many threads as processors worked for this one, and one more when no thread waited (`propose_threads`). A search on one thread measures nothing, so after 8 of them, one search tries a helper (`find_thread_count`).
- **The marks.** Each thread has a list of its own. When another thread has no work, it takes up to 128 values from the shared place of this one (`offer_work`, `take_shared_work`). The mark of a value is one atomic operation, so exactly one thread follows the value.
  A block with more than 1,024 elements is divided into halves for two threads. The marks are complete when all threads look for work at the same time.
- **The corrections.** Each thread takes groups of 16 pages from one counter. A pointer lies in exactly one page, so no two threads write the same place.
- **The rest stays on one thread:** the words of the stack, the shared pages, the free pages and the moves. The new address of a value depends only on the order of the moves. So a search gives the same memory with each number of threads.
- **A helper lives only during a shared step.** So a copy of the process never misses a thread, and a program that waits has none. A helper blocks all signals, so the time limit and Ctrl-C come to the thread of the run. When the system gives no thread or no memory for a list, the search
  goes on with fewer.
- **The time limit of a run** counts the time of the thread of the run, and not that of the helpers.

One long chain of values, such as a linked list, has only one value to follow at each time, so the other threads can not help with it.

With `GIULIA_CHECK_MEMORY` and two threads or more, each search marks again on one thread and compares the marks, the pages and the count of the values. [SearchThreadsTest.jl](../../../test/SearchThreadsTest.jl) compares the places of random values after searches with
1, 2, 3 and 8 threads, and runs the search with the check of the C compiler for two threads that use one place of the memory without an order. The comparison `memory` has a setting with three threads.

### The last search

A large value needs free pages in a row, and a normal search can leave the free pages apart. So when the run has no row that is long enough, one more search starts before the run stops. This search empties one row for the value
(`choose_row`). It takes the row that costs the fewest free bytes: a page in use costs the bytes of its live values, because they go into other pages, and a free page costs all its bytes, because it can not take values then.

```
before:  | a a . . | free | b b b . | L L L L | c c . . | free | d d . . |     a large value needs two pages in a row
after:   | free           | b b b . | L L L L | c c . . | a a . . | d d . . |     L is a large value, which stays
```

A row has no large value, and no page that can not move. The run stops only when no row has a cost that the free pages can pay. A run that does not come to this point pays nothing
([decision 277](../../design/architecture-decisions.md#277-the-last-search-before-a-run-stops-empties-a-row-of-pages)).

## The values of the constants

The value of a [computed constant](../compiler/language.md#constants) lies outside of the region, in memory that belongs to the constants alone
([ConstantValue.h](../../../runtime/ConstantValue.h)). Its computation makes it in the region as each other value. At the end, the run process copies all that the value reaches:

- **The copies lie one after the other,** in the order of the computations. An array gets a block with the room of its elements, so each growth of it is a write into the array. Before the copies of a
  constant, an entry has its slot and the end of its copies, so an address says which constant it belongs to.
- **A copy needs no list of its own.** Each 8 bytes of the region have a place with the number of the copy of the value that starts there. The places lie in the memory that a search uses for its open
  work. The run process then walks through the new copies and copies what they point to.
- **The constants of a program can take a quarter of the memory of the run.** The run then ends at its memory limit. A program without constants reserves only the list of their addresses, with 8 bytes
  for each slot of the program.
- **The memory is read-only after the copy.** A write into it is a fault of the processor. The signal handler finds the constant of the address and ends the run. So a write costs no test in the code,
  and the run finds it at each safety level.
- **A search reads no constant,** because no copy has a pointer into the region. A program with large tables in constants has no longer searches.
- **A part of another constant and a symbol** stay where they are, so `const FIRST_BOX = BOXES[1]` is the same object as the element.
- **`objectid`** of a constant that can change writes its number into the word before the value. This is no change of the constant, so the run process opens the page for this write.
- **A task that did not end** can not be a part of a value, because its stack is no value that a copy can hold. The run ends with a reason that names the constant.

The time limit can end a run in the middle of a copy. The pages of this copy are not read-only then, and an instance without a backup goes on. So the start of each run closes the pages that are open.
The next copy starts at the end of the last complete constant.

A copy of the process, such as the backup of an instance, has the constants too. A process that runs a test forgets them before the next test, so each test computes the constants that it uses.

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
  that keeps its length keeps its block, and each element moves about once. When an element has a pointer, the old places get 0.
- **Elements whose size is no multiple of 8 bytes,** such as `Bool`, `UInt8`, `Int32` and `Char`, have no place for the number, so they move.
- **In a traced run,** a full array always gets a new block, with the room that it has in another run. Both runs must ask for the same memory, so after a changed call the comparison gives both arrays the smaller room and the
  smaller number of dropped elements ([decision 155](../../design/architecture-decisions.md#155-popfirst-leaves-the-other-elements-at-their-places)).

## Weak references

A `WeakRef` is a value in the pages with one field, `value`. Its description has the kind 6 in place of the kind of a struct, so the search
treats this field in its own way ([decision 49](../../design/architecture-decisions.md#49-a-weak-reference-does-not-keep-its-value)):

| Step of the search | What it does with a `WeakRef` |
| --- | --- |
| 2, the marks | It marks the `WeakRef`, but not its value. The page of the `WeakRef` gets a sign, so the next step finds it without a list. |
| 3, the empty references | It walks through the marked values of each page with the sign. When the value of a `WeakRef` has no mark, the field gets the address of a value `nothing` that lies outside of the pages. |
| 6, the correction | It writes the new address of a value that moved, as in each other struct. |

- **When a value goes:** when no variable, no fixed value and no marked value names it, also when it lies in a circle of values. A word of the stack that
  looks like its address keeps it.
- **A variable keeps its value up to its last use, and not up to the end of its function,** as in Julia. But the machine code can keep the address longer than Julia
  does. So a program that needs an empty reference drops the value in a function that ends before the search.
- **A number, or a struct that can not change, goes with the first search.** The field has the type `Any`, so such a value gets a box, and only the
  `WeakRef` names this box. In Julia, some of these values stay. So a weak reference is useful only for a value that can change, a text or an array.
- **A shared page:** a correction of a `WeakRef` would write into 4 KB that a copy of the process shares. So the page of its value does not move, as for each
  other pointer there. A `WeakRef` that becomes empty writes into its page.
- **The result of a test:** the run process notes that a search made a `WeakRef` empty, and the result of the test can then be old
  ([runtime.md](runtime.md#the-run-of-a-test)).
- **The fact "the same result each time"** is a no for a method that reads the value of a `WeakRef`, because the place of a search in the run decides what the read gives. It is unknown for a method
  with a use such as `item.value` of a value of an open type, which only can be a `WeakRef`, so this method can declare `same_result`. A run at the safety level 2 ends at such a read in a method that declares `same_result`
  ([decision 140](../../design/architecture-decisions.md#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one)).
- **`@noinline`** keeps the code of a method out of its callers. A test uses it for the function that makes the values, because the address of a value can
  stay in the frame of a function until the function ends.

## The open arenas

A block of [`run_in_arena`](../compiler/language.md#open-arenas) has a memory of its own, an arena. The end of the block frees all its pages at one time, without a look at a value.
[memory-with-threads.md](../../design/memory-with-threads.md) has the model, [Arena.h](../../../runtime/Arena.h) and [ArenaValue.h](../../../runtime/ArenaValue.h) have the code. The one rule is:

**A value never refers to a value of a younger arena,** which ends before it. So nothing outside of an arena leads into it, but the stack of its task. A search of an arena then needs no other page, and the end of a block needs none at all.

### The memories

- **Each page has the number of its memory** in a list with 2 bytes for each page (`page_memories`): 0 for the common memory, and another one for each open arena. A run without a block writes no number.
- **Each arena has a record:** the chain of its pages, its room for new values, its bytes since its last search, its live bytes, its limit, and its depth. An arena in another one has a larger depth. So the rule says: a reference goes only to a memory with the same depth or a smaller one.
- **The machine has the room of one memory,** that which takes the new values now. The start and the end of a block exchange the rooms (`enter_memory`), so the code that makes a value does not change.
- **With many open arenas,** a block has no arena and runs as a plain call. An open arena can hold a page of 64 KB for one small value, so all open arenas together can be at most one for each 8 pages of the memory limit: 2,048 with a limit of 1 GB, and never more than 65,535. Only a deep recursion comes so far.

### The check of a write

`keep_reference(table, owner, value)` gives what a write into `owner` puts there. When the memory of `value` has a larger depth than that of `owner`:

1. **A value that can not change is copied** into the memory of `owner`, when all that it reaches in younger memories can not change either, C has no address of it, and all copies together have at most 64 bytes. The copy keeps its number of `objectid`. Julia compares such values by their contents.
2. **A text that goes to the common memory** has no limit of its size. A text with pages of its own (more than 16 KB) gives these pages to the common memory, and nothing is copied. For the others, a small table remembers the last 64 copies, so a loop that writes one text many times makes one copy.
3. **Else the arena joins** the memory of `owner`, with each arena between the two. No value moves: the record says which memory it joined, and the pages get the new number at their next use or at the next search.

After a join, the block takes its new values from the memory that its arena joined. When it took there as many bytes as the join gave away, and at least 1 MB, it gets a new arena at its next check. Else a loop that joins in each pass would give away a page each time.

A copy starts no search. So no value moves between the check and the write.

### The loose values of a `make_beside`

The new values of `make_beside(owner) do … end` lie in the memory of `owner`, and the code writes their first references without a check. So they can refer to an arena around the block until the block ends. These values are **loose**:

- **The end of the block looks at each new value** (`check_loose_values`), from the first page of the block to the last one, and makes each reference right, as the check of a write does.
- **A search of an arena around the block waits** until this end, because it would not see these references.
- **Before a search of all memories and before another task runs,** these arenas join the memory of `owner` (`join_loose_blocks`).
- **An array does not grow in its place over the start of a block** (`starts_block`), because the end of the block walks from value to value.

### The search of an arena

It is the search of all pages, on fewer pages: it covers the pages of the arena and of the arenas inside it, and starts from the words of its task. It does not follow a reference to another page.

- **When it starts:** when all arenas without a limit of their own together took as many bytes as the table [above](#when-a-search-starts) says for their live bytes, and one of the task that runs took at least 1 MB and as many as live in it. The search starts at the one that took the most.
- **An arena with `search_after`** has its search after so many bytes, and after at least as many as live in it. It does not count for the others.
- **A search of the common memory** covers all pages, so it also frees the garbage of the open arenas. Its limit counts only the bytes of the common memory.

### The end of a block

1. The loose values of the block get their check.
2. The result, or the exception that leaves the block, is copied into the memory around the block with all that it reaches in the arena. It keeps circles and shared parts. The copy uses the list of work of the search and starts no search.
3. The chain of the pages goes to the ended pages. The next page that the run needs comes from there. Before a walk over all pages, `free_ended_pages` marks them as free.

The arena joins in place of the copy when the copies need more than 64 KB and more than half of the bytes of the arena, when C has the address of a value of the result, when `fix_address!` holds a value of the arena, and when one of its values still waits for the check of its condition.

An exception ends each block that it leaves, before the run goes on at the `catch` (`leave_blocks`). A run that ends leaves its blocks open. Their arenas then join the common memory, and in an instance the next search frees them.
Before the functions of [`atexit`](tasks.md#the-functions-of-atexit), only the arenas of the first task and of the task that ended the run join (`leave_ended_blocks`). Another task can go on while such a function waits, so its blocks stay open. An open block of a frame that is gone would free the values of these functions at their first `catch`.

### The tasks

A task has blocks of its own, and a switch exchanges them with the room (`switch_blocks`). A `Task`, a condition, and each value that one task gives to another one lie in the common memory. A search of the common memory reads the arenas of each task that lives.
When nothing can wake a task, its arenas join the common memory during the search, which then frees them.

## The settings of the tests

 [Setup.jl](../../../test/Setup.jl) sets three variables for each run process of the tests:

| Variable | What it does |
| --- | --- |
| `GIULIA_SEARCH_EACH=100` | A search after each 100 values, or after as many values as were alive after the last search when this is more. `end` of the machine is then `next`, so each value comes through `allocate`. |
| `GIULIA_MOVE_ALL` | Each search moves the values of each page that can move, also of a page that is not nearly empty. |
| `GIULIA_SEARCH_THREADS=n` | The largest number of the threads of a search ([The threads of a search](#the-threads-of-a-search)). With another setting of this table for the start of a search, helpers start at the first value, and without the variable never. |
| `GIULIA_CHECK_MEMORY` | A free page gets the byte `0xdb` in each place, so a read of it shows. After each call that ends with a result, a check walks through each value that can live: each value of a page that got values after the last search, and each marked value of another page. Each value needs a description that fits it, each array a block that fits it, and each pointer into the pages must name a value that can live. |
| `GIULIA_ARENAS=0` | Each block of `run_in_arena` runs as a plain call. |
| `GIULIA_JOIN_EACH=n` | Each n-th write that needs a copy or a join makes the arena join. With this setting or one of the searches, a block whose arena joined gets a new one at its next check. |

With a setting that starts the searches, the searches of the common memory and of each open arena take turns. The first block of a process reads the settings of the arenas.

`GIULIA_SEARCH_EACH_CHECKS=n` starts a search at each n-th check of the code, or after as many checks as values were alive after the last search
when this is more ([machine-code.md](../compiler/machine-code.md#the-checks)). So a search also runs in a loop without calls and without new values.
The test of the checks and the random comparison `memory` set it to 1. The tests do not set it for each run: a search costs as much time as many
thousand checks, and it reads the whole stack, so with 100 a deep recursion reaches its time limit before its stack is full. The tests of a full
stack set `GIULIA_SEARCH_EACH=1000000` for the same reason.

## The report about the searches

A search stops the program while it runs, and nothing outside of the process can see it. With `GIULIA_SEARCH_REPORT=<path>`, an executable adds one
line to this file at its end:

```
searches 14 longest_ns 1873201 threads 8
```

A program that ran a block of `run_in_arena` adds three numbers: its blocks, how many of their arenas joined another memory, and the bytes of these arenas. A block that joins gains nothing, and the program gives the same results, so only this number shows it:

```
searches 0 longest_ns 0 threads 0 blocks 300 joins 0 joined_bytes 0
```

[ArenaReportTest.jl](../../../test/ArenaReportTest.jl) compares these numbers for each kind of block.

The line has the count of the searches of the process, also of those of one arena, without those that gave up, the time of the longest one of all, and the largest number of the threads of one search. The time goes from the start of `search_memory` to its end. The
output, the error output and the exit code stay as they are, and a run that breaks writes the line too. When the process can not write the file, it
says so on the error output. A program that starts another executable gives it the variable, so the file then has a line for each of them. Without the
variable, the process reads no clock and writes nothing. The group `programs` of [run-measures.jl](../../../test/run-measures.jl) reads the report for
the rows "longest search for free memory".

## What a program sees of the memory

| Function of the language | What it does |
| --- | --- |
| `GC.gc()` | starts a search now ([decision 95](../../design/architecture-decisions.md#95-gcgc-starts-a-search-and-a-search-gives-free-pages-back-to-the-system)) |
| `search_arena()`, `set_search_limit!(size)` | start a search of the innermost arena; set the limit of the common memory ([the open arenas](#the-open-arenas)) |
| `WeakRef(value)` | makes a reference that does not keep its value. Its field `value` gives the value, or `nothing` after a search that freed the value ([above](#weak-references)). |
| `objectid(value)` | gives a number: from the contents of a value that can not change, and from the run at the first ask for a value that can change. The number stays when the value moves ([decision 98](../../design/architecture-decisions.md#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask)). A value of an open type has the number that it has with its exact type ([decision 114](../../design/architecture-decisions.md#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)). |
| `GC.@preserve items value` | keeps the values of the variables before the last part alive while the last part runs ([language.md](../compiler/language.md#the-address-of-an-array)) |
| `fix_address!(value)`, `free_address!(value)` | keeps a value alive and at its place while C holds its address in a way that the compiler does not see ([machine-code.md](../compiler/machine-code.md#what-belongs-to-the-code)) |

The memory of C is no part of the region. A search follows no address of C, so an address in the memory of C or in a variable keeps no value alive. A
program that uses the address of its own array needs `GC.@preserve` around the use, and a program that leaves this address in the memory of C needs `fix_address!`. A value that `unsafe_load` or `unsafe_string` gives is a copy in the region
([language.md](../compiler/language.md#the-expressions)).

A run that takes more memory than its region has ends with the outcome `stopped`, and the reason gives the bytes.

## Limits of today

- A page that a word of the stack points into does not move. A word of the stack that looks like an address keeps a dead value alive.
  The start of the memory of a value is also the end of the value before it, and the end of a value counts. So a variable can keep the dead value that lies
  right before its own value. In 428 random graphs of 400 values, with a search at each new value, this kept a dead array in two graphs, and a weak reference
  to a value that this array names was not empty.
- A traced run and the compiler in the process of Julia have no search, so no `WeakRef` becomes empty there. An `explain` of a test that needs an empty `WeakRef`
  can then show another result than the test has.
- `WeakKeyDict` is part 5 of step 4 of the plan.
- A value stays fixed only until the end of its run, because the memory of the run ends then.
- A large value never moves, so many large values of different sizes can leave free pages that no new large value fits into. The last search moves only the small values between them.
- When no page is free, no value can move, also when many pages have free places. A run can then stop although its live values need less than its region.
- The search runs in the thread of the program. A run has one thread, which its tasks share.
- A search with many waiting calls is slow: about 10 µs for each call that holds an address in a new page, so 0.4 s with 40,000 calls (2026-12-22). For each
  address in such a page, the search goes through the values of the page from its start.
- Step 3 of the plan has its parts 1 to 3: `try` and `throw`, the exceptions of the faults, and a full stack as an exception. Step 4 has its part 1:
  weak references and `@noinline`, and its part 2: scoped values. Step 5 is done: [the check before an update](instance.md#an-update). The rest is open: the list of the calls, the report of a fault with
  exceptions, a dictionary with weak keys, and the proof with its measures.
