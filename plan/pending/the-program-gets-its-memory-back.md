# The program gets its memory back, and goes on after a fault

> **Status (2026-12-17):** approved by the owner, who decided its main points in a discussion on the same day. Step 1, the probe, is done: measures 1 to 9 hold, and
> section 12 has their numbers. It is the third of five language plans for the port of the projectured editor. The other steps start after the steps of
> [the calls that select their method](a-call-selects-its-method-when-the-program-runs.md) that section 11 names. Exceptions, scoped
> values and sets come before the search: [the order of the language plans](a-call-selects-its-method-when-the-program-runs.md#16-the-order-of-the-language-plans).
>
> **The owner, 2026-12-18:** "let's have a GC first, other agents will need it". Step 2, the search, starts now. It takes the description of each type from step 2 of
> the plan of the calls. [Section 16](#16-the-design-of-step-2) has its design and its parts.
>
> **Step 2 is done on 2026-12-19,** without weak references and `@noinline`, which come after part 2 of step 2 of the plan of the calls. The proof holds for
> 1,000 random programs. Measures 1, 9 and 10 hold, and measure 4 takes 22 % more in place of 5 %, as part 5 of section 16 says.
>
> **Step 3, the exceptions, starts on 2026-12-20,** as the owner said. [Section 17](#17-the-design-of-step-3) has its design, its parts and the four questions that the owner answered.
> Part 1, `try`, `catch`, `finally`, `throw` and `rethrow()`, is done on 2026-12-20. Parts 2 to 4, the exceptions of the faults, the full stack and the list of the calls that waited, are
> done on 2026-12-22. Measures 5 and 6 hold.
>
> **The design of step 4, the scoped values and the dictionaries, is written and approved by the owner on 2026-12-22,** in [section 18](#18-the-design-of-step-4), with the weak references as its part 1.
> Part 1, `WeakRef` and `@noinline`, is done on 2026-12-22.
>
> **`IdSet` comes before the dictionaries,** as part 4.1 of step 4. The owner approved [its design](#idset-comes-first) on 2026-12-24.

## 1. The goal

A Giulia program never gives memory back before its end, and each fault ends it. This is enough for a test and for a compile, because
they end soon. The editor does not end. One key press in its JSON example makes 4.7 MB of new data in Julia, so in Giulia it would
stop after about 870 keys. And one wrong index in one part of the picture would close the window.

This plan answers one question:

**Can a program run for days, with memory that stays near its live data, and go on after a fault, while a short test pays almost
nothing for this?**

| Goal | What this plan gives |
|---|---|
| memory | The system finds the data that the program can not reach any more, and gives its memory back. A few live values do not keep many pages. |
| shared memory | The search writes nothing into the data, so processes still share their equal pages. |
| short cycle | A test that needs less than 256 MB has no search. |
| the port of the editor | Exceptions, dictionaries, weak references and scoped values, and the check that the update of a running editor needs. |

**The five language plans for the port:** A. [values](the-language-gets-the-values-of-julia.md), such as tuples, symbols and keyword arguments;
B. [types and functions](a-call-selects-its-method-when-the-program-runs.md); C. this plan; D. [fields by name](a-field-is-found-by-its-name.md); E. [the outside](a-program-has-tasks-files-and-processes.md), such as files, tasks and threads.

## 2. What is decided

The owner agreed to each of these points on 2026-12-17.

| | Decision |
|---|---|
| 1 | All tasks stop while the system searches for free memory, as in Julia. |
| 2 | The marks of the search are beside the data, and not in it. |
| 3 | The search starts late, only after a process used a set amount of memory, such as 256 MB. |
| 4 | After a search, the system moves live values out of nearly empty pages. Four rules: a value that a running function can point to stays; the program declares a value as fixed when C keeps its address after a call; `objectid` is a stored number and not the address; a page that the process shares with its parent stays. |
| 5 | Scoped values, and no other global state. Three rules: the program declares each one with its type and its first value; only `with` sets it, only for the call inside; a new task gets the values of the task that started it. |
| 6 | `WeakRef` as in Julia. The start of a search depends only on how much memory the program used, and never on time. There are no finalizers. |
| 7 | Exceptions as in Julia. Three rules: each fault with a reason becomes an exception with this reason; a full stack is an exception, and full memory ends the process; an exception holds the list of the calls that waited, each with its function and the text of its expression. |
| 8 | The update of a running program looks at the real values. Three rules: only values that the program can reach count, and not one that only a `WeakRef` names; a refusal names each old struct, the number of its values and the way to the first few; a value on the stack of a task counts too. |
| 9 | `Dict`, `IdDict` and `Set` give their entries in the order in which the program put them in. A new value for a key keeps the place of the key. `==` ignores the order. |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

**Step 1 added four proposals, which the owner approved on 2026-12-17:** the process keeps pages for the next 256 MB (section 5); the list of an exception ends at the
`catch` (section 7); the exact form of a dictionary (section 9); and a way to say that a function is never copied into its caller (section 15).

## 3. What the measures showed

All numbers come from Julia 1.14, because Giulia can not run the editor yet.

**The heap of the editor.** [editor-memory.jl](../../probe/editor-memory.jl) compares the live data with the heap, which is the memory that the collector
holds after a full search:

| State | Live data | Heap | A full search, median of 7 |
|---|---|---|---|
| packages loaded, no document | 134 MB | 545 MB | 211 ms |
| one JSON document, 100 keys | 152 MB | 717 MB | 255 ms |
| 50 more documents | 251 MB | 768 MB | 358 ms |
| 1,000 more keys | 251 MB | 769 MB | 359 ms |
| the 50 documents are closed | 153 MB | 718 MB | 254 ms |

- **The 50 documents and the later keys left almost no waste.** Most of it was there before the first document. It probably comes from the load of the
  packages and from the compiler. The probe does not measure the two apart. The compiler of Giulia has memory of its own, which becomes
  free as a whole.
- **A program can still make such waste.** A page is free only when no value in it is alive. The issue
  [#65763](https://github.com/JuliaLang/julia/issues/65763) of Julia describes this. Our own example makes 80 million small values, of which 1 % stay alive. The
  heap has 41 MB when the live values lie together, and 696 MB when each one lies alone. This is why point 4 of section 2 moves values.

**The pauses.** 1,000 key presses with 51 documents had 14 quick searches with 632 ms in all, and no full one. With one document they had 21, with 595 ms. A
quick search looks mostly at new data. A full search takes 211 ms with no document, because it goes through the loaded packages. Giulia keeps its code outside of this memory, so its full search
has only the documents to look at.

**The documents are small.** [write-live-values.jl](../../probe/write-live-values.jl) walks through the memory of the editor and writes each live value into a file, in the
form that it has in Giulia, with 8 bytes before each value:

| State | Values | Memory | Pointers |
|---|---|---|---|
| one JSON document with its print | 38,488 | 2.3 MB | 68,958 |
| the same, and the 1,471 constants of the packages of the editor | 104,931 | 9.1 MB | 148,507 |
| 51 documents | 1.5 million | 97 MB | 3.1 million |

The first document added 18 MB to the live data of Julia, but only 2 MB of it are the document. The rest is probably machine code that its first keys compiled.

**What this means for Giulia.** A key makes 4.7 MB in 63,000 values, so a search starts after about 54 keys, and 18 times in 1,000 keys. Section 12 has the time of
one search.

**Exceptions and dictionaries.** [exception-and-dictionary-costs.jl](../../probe/exception-and-dictionary-costs.jl), three runs:

| In Julia | Time |
|---|---|
| enter and leave a `try` | 5 ns |
| throw and catch, 1 / 10 / 100 / 1,000 calls deep | 2.9 / 3.5 / 9.3 / 65 µs |
| look up a text among 100 / 10,000, in a `Dict` | 4.2 / 5.8 ns |
| the same in an `OrderedDict`, a package with the order of point 9 | 4.7 / 12.3 ns |
| delete an entry and put it again, `Dict` / `OrderedDict`, 100 texts | 14 / 83 ns |
| memory for each entry without the text of its key, `Dict` / `OrderedDict`, 10,000 entries | 28 / 64 bytes |

A `Dict` with six objects as keys gave another order in each of the three runs, because the hash of an object comes from its address.

## 4. What the language gets

The last column says how often the editor uses a part. It is a text count in its sources on 2026-12-17.

| Part | Syntax | In the editor |
|---|---|---|
| exceptions | `try`, `catch exception`, `finally`, `throw(...)`, `rethrow()`, `error(...)` | about 370 `try`, 365 `throw`, 467 `error` |
| the calls that waited | `catch_backtrace()` | 35 |
| dictionaries | `Dict`, `IdDict`, `Set`, `IdSet`, `hash`, `isequal`, `objectid` | about 750 places with `Dict`, 190 with `IdDict`, 240 with `Set` |
| scoped values | `const DEPTH = ScopedValue(0)`, `DEPTH[]`, `with(DEPTH => 1) do ... end` | 12 values, and 2 that are in the storage of a task now |
| weak references | `WeakRef(x)`, `reference.value`, `WeakKeyDict` | 4 uses |
| a fixed value | `fix_address!(x)`, `free_address!(x)` | the window and the font library |
| a search that the program asks for | `GC.gc()` | 22 places in its tests |

**Where a program gives something else than in stock Julia.** The rule "each accepted program gives the result of stock Julia" has these
limits, and no other one from this plan:

- the order of the entries of a dictionary, and the values of `hash` and `objectid`;
- the moment when a `WeakRef` becomes empty;
- the form of the list from `catch_backtrace()`;
- full memory, which no `catch` sees.

## 5. The search for free memory

**The memory of a run is a list of pages** of 64 KB in its region. New values lie one after the other in a free page, as today. A large value gets pages of
its own.

**The search has three parts:**

1. **Mark.** It starts at the places from which the program can reach data: the stacks of the tasks, the scoped values, the variables of an
   instance, and the fixed values. It follows each pointer and marks each value that it finds. The marks are one bit for each 8 bytes,
   in memory beside the region.
2. **Move.** A page with less than half of its bytes alive is nearly empty. The search copies its live values into free pages, one after the other, and
   then corrects each pointer to them. It skips a page that a stack can point into, that holds a fixed value, or that the process
   shares with its parent.
3. **Free.** A page without a live value is free. It is cleared before its next use. The process keeps pages for the next 256 MB, and gives the others back to the
   system. A clear costs 8 ms for 256 MB, and new pages from the system cost 51 ms.

So after a search, the pages in use hold at most two times the live data, without the pages that can not move. Step 1 measured one quarter and three quarters
too. With one quarter, the time and the memory are almost the same. With three quarters, a search of 51 documents takes 85 ms in place of 59 ms.

**How the search knows the pointers.** The plan of the calls puts the number of the type before each value, and a description of the type
says where its pointers are. For the stack there is no description. So each word of a stack and of the registers that could be an address in the region
counts as a pointer, also when it points into the middle of a value. This is never wrong, but it can keep a dead value alive. A word that points
to a value that was dead at the last search counts for nothing.

**When it starts.** A search starts when the program took 256 MB since the last one, or as much as was alive after the last one when this is more. An
instance also does this between two requests. No function runs then, so nothing on a stack stops a move.

**Processes that share memory.** When a process makes a copy of itself, both share each page until one of them writes it, gives it back, or ends. The
search asks the kernel which pages are still shared, and moves no value out of such a page. So a copy that lives long stops the moves only in the pages
that both processes still have unchanged. **The owner chose this on 2026-12-18**, in place of a rule for all pages until the copy ends, after the question
what happens when a copy lives long. Part 4 of section 16 has the details.

**`objectid`** is a number that a value gets when the program asks for the first time. It is in the 4 bytes that the plan of the calls keeps free before
each value. The highest bit of these 4 bytes marks a value whose address C saw (part 4 of section 16), so after 2 billion values the numbers start
again. This does no harm, because an `IdDict` compares the values too. A small value without an
address gets its number from its contents, as in Julia.

**C functions.** During a call of C, its arguments are on the stack of the caller, so they stay. When C keeps an address after the call, the program
calls `fix_address!(x)` first and `free_address!(x)` later. In stock Julia, both do nothing but keep the value alive.

**One task.** The search can start only where the program makes a value. Plan E adds tasks, and with them the places where a thread stops for the
search of another one.

**What keeps the shared pages equal.** The marks of a free page stay empty and cost no memory. A page has a sign when a weak reference lies in it, so the search needs no list of
them. The search writes into a weak reference only when its value is gone or moved. The first form of the probe had a list of the 262,000 weak references of 51 documents,
wrote into each one, and cleared the marks of all pages. It added 16 MB to a copy of the process, and the form above adds 2.3 MB.

**Rejected:** to move each value at the moment when the mark reaches it, so that one pass does the work of the three. The search must then choose the pages before it knows
what lives in them. It takes 51 ms in place of 62 ms for 51 documents. But it takes 63 ms in place of 46 ms when the program just built these values, and it then needs
room for a copy of them. **Rejected:** to count the users of each value, because two values that point to each other never become free. **Rejected:** a search beside the
program that runs. Each write then costs time, and the proof is hard. **Rejected:** to move all values at each search. It copies all live data, and processes
share less. **Rejected:** to move nothing, as Julia does, because of the issue of section 3.

## 6. Weak references

```julia
mutable struct Source
    value::Int
    readers::Vector{WeakRef}                        # a reader that nobody else holds can go
end
```

- **After a search, a `WeakRef` of a dead value gives `nothing`.** When the value moves, the `WeakRef` follows it.
- **`WeakKeyDict` is ordinary code** in the library.
- **A result of a test is not kept** when a search made a `WeakRef` empty in this test. The general code and the exact code of a method can use
  different amounts of memory, so their searches start at other places. Such a test runs each time. The other tests keep their results.

## 7. Exceptions

```julia
function print_part(part)
    try
        return print_document(part)                 # reads element 4 of 3
    catch exception
        return make_fault_mark(exception)           # only this part shows a mark
    end
end
```

- **Each fault that ends a run with a reason now** throws the exception that Julia throws, such as `BoundsError` or `DivideError`, with the same
  fields. `error(text)` throws an `ErrorException`.
- **Without a `catch`,** the run ends with the outcome `stopped` and the reason, as now. The answer also names the type of the
  exception.
- **A full stack** throws a `StackOverflowError`. When this occurs inside a C function, the run ends as today, because the C library is then in an unknown
  state. The store keeps no result of a test whose stack was full, because the size of a stack depends on the machine code.
- **Full memory and the limit of time** end the run. No `catch` sees them.
- **`try` saves a few registers, and `throw` goes back to them.** Between the two, no function has anything to clean, but for `finally`, which is a `try`
  too.

**The list of the calls that waited.** Each function keeps the address of the call before it at a fixed place of its stack. So `throw` follows a
chain, and it needs no search in tables. It stores only addresses, and only those of the calls up to the `catch`. The calls below the `catch` still wait there, so
`catch_backtrace()` adds them when the program asks. With 200 calls below the `catch`, this saves 0.2 µs for each throw. The text is made when somebody reads the list:

```json
[{"function": "print_document", "expression": "items[index]"},
 {"function": "print_part", "expression": "print_document(part)"}]
```

For this, the store has a small table beside each block of machine code: which call in the block is which expression. A process loads it only when it
reads a list. The table has no lines and no files, so
[decision 8](../../documentation/design/architecture-decisions.md#8-the-fault-report-runs-the-test-again) stays.

**The report of a fault** compares how each call ended: with a value, or with an exception. An exception that only one of the two runs has is a difference, and
the report shows its type and its reason.

**Rejected:** each function tells its caller if it failed, as in Rust. Each call then has one more test. **Rejected:** tables that say how to leave each
function, as in C++. `try` then costs nothing, but a throw is slow, and the editor throws in its normal work.

## 8. Scoped values

```julia
const COMPUTING_CELL = ScopedValue{Union{Cell,Nothing}}(nothing)

with(COMPUTING_CELL => label) do
    make_label(document)                            # each function below sees `label`
end                                                 # here it is `nothing` again, also after an exception
```

- **A scoped value is a definition with a slot.** A read marks the slot, as a call does. So the record of a test names each scoped value that it read, and a
  new first value repeats only these tests.
- **The rule "no global state" keeps its purpose.** A test starts with the first values, and only code of the same run can set them. So a second run
  does the same as the first.
- **Each scoped value has a fixed place in the memory of its task,** so a read needs no search.
- **The report of a fault** compares the scoped values that a `with` sets, as it compares the arguments of a call. An unchanged function can now give another
  result for the same arguments.
- **The seven facts of the process** in the editor, such as the density of the display, become one value that `main` makes and gives to the
  backend. They need nothing new.

**Rejected:** one more argument for each function that can reach the read of a cell. **Rejected:** a global variable, because a test could then depend on
what ran before it.

## 9. Dictionaries

They are ordinary code in the library of Giulia, with type parameters.

- **The form:** a list of the entries in their order, the hash of each one, and a table of numbers of 4 bytes that says where each key is in this list. A walk reads
  only the list. A delete leaves a gap in the list and none in the table. When the list is full, the dictionary closes the gaps, or takes two times the room when less
  than a quarter are gaps.
- **`hash` is a function of the contents,** and it is the same in each process of one store. For a value that can change, it comes from `objectid`.
- **The comparison with stock Julia** uses a dictionary with the same order there, so that the proof also covers the order.

**Rejected:** the order of Julia. It comes from the hash and the growth of the table, so it says nothing to a reader, and one more entry can change all of it.
For objects, it differs from process to process. The editor sorts the entries first in 44 places.

## 10. The check before an update

An update of an instance gives it new versions of structs and functions. [The tools of an agent](../done/the-tools-of-an-agent-are-functions.md) looks at the
types of the variables. In the editor, most fields can hold a value of any type, so this check would refuse each update of a struct. This plan replaces it:

1. **Which types are old?** A struct whose fields or their types changed, and each type that holds it in its own memory. A closure that uses other variables is
   such a struct too. If no type is old, there is no search.
2. **Count.** The update starts one full search. It counts the live values of the old types.
3. **Refuse or update.** If there is one, the update is refused, and nothing changes. A second search finds the ways to the first few:

```json
{"update": "refused", "old_values": [
  {"struct": "Label", "count": 214, "places": ["editor.tabs[3].document.title", "editor.clipboard"]}]}
```

A word on the stack of a task that could point to an old value counts too. The answer then names the task, and the agent stops it. The check
that no task runs a changed function comes with the tasks, in plan E.

**The number of a type stays the same in the new version,** because no old value exists. So a type that the program keeps as a value, such as a key of a
`Dict`, means the new struct after the update.

**This step converts nothing.** The agent saves what it needs in numbers and texts, removes the old values, updates, and makes the new ones.
[The plan of the changed structs](a-live-program-takes-a-changed-struct.md) then converts them: its steps 3 and 4 put a list and a pass in the place of the refusal. So
the answer above has the form of its list from the start ([its section 3.8](a-live-program-takes-a-changed-struct.md#38-the-commands)), and only the search must be complete here.

## 11. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the probe.** Small C programs beside the same programs in Julia, and no compiler. Done on 2026-12-17.
  *The search:* [search-memory.c](../../probe/search-memory.c) has pages, marks, stacks and moves. It runs with the example of section 3, and with the live values of the
  editor. After each search, it compares all live values with the file.
  *The exceptions:* [exception-costs.c](../../probe/exception-costs.c), and [new-part-costs.jl](../../probe/new-part-costs.jl) for code that throws nothing.
  *The others:* [dictionary-in-order.c](../../probe/dictionary-in-order.c), and [stack-words.c](../../probe/stack-words.c) for two tests of the editor that check that a
  value is gone.
  *Done when* this plan has the numbers for measures 1 to 8 of section 12. **If measure 1, 2 or 3 does not hold, the plan stops for a decision of the owner.**
- [x] **Step 2: the search.** Sections 5 and 6, with `GC.gc()`, `objectid`, the fixed values, and `@noinline` for a function that is never copied into its caller.
  **Done on 2026-12-19, without weak references and `@noinline`,** which come later, as the owner agreed on
  2026-12-18. They are part 1 of step 4. [Section 16](#16-the-design-of-step-2) has its parts and the numbers of the proof.
  *Done when* the proof of section 12 holds for 1,000 random programs, and a program that makes 100 GB of short-lived values ends with the right result.
  *Needs* the description of each type, which this step makes itself (section 16).
- [ ] **Step 3: exceptions.** Section 7, with the report of a fault. **Started on 2026-12-20; parts 1 to 4 of 6 are done.** Parts 5 and 6 come after the JSON editor. [Section 17](#17-the-design-of-step-3) has its parts.
  *Done when* each fault that ends a run today has a test that compares the exception with stock Julia, and a random fault that throws in one of two runs gives
  a report that names the changed function or one that calls it, 100 of 100 times.
  *Needs* step 2 of the plan of the calls.
- [ ] **Step 4: weak references, scoped values and dictionaries.** Sections 6, 8 and 9. **Started on 2026-12-22; parts 1 to 4 of 5 are done.** Part 5 comes after the JSON editor. [Section 18](#18-the-design-of-step-4) has its design and its parts.
  *Done when* 10,000 random series of edits of a dictionary give the result of Julia with the same order, and an edit of the first value of a scoped value repeats only
  the tests that read it.
  *Needs* steps 3 and 4 of the plan of the calls for its parts 2 to 4.
- [ ] **Step 5: the check before an update.** Section 10. **Started on 2026-12-24.** [Section 19](#19-the-design-of-step-5) has its design and its parts.
  *Done when* an old value is found in each place where a value can be: a variable, a field, an array, a dictionary, a closure, a scoped value and the stack; and
  an old value that only a `WeakRef` names does not stop the update.
  *Needs* step 5 of the plan of the tools.
- [ ] **Step 6: the proof and the measures.** Section 12, with a report in this plan.

## 12. The proof and the measures

**The proof.** 10,000 random programs with all parts of section 4, and 10,000 random edits of them. Five things must hold:

1. a program gives the same result with no search, with a search after each 100 new values, and with the normal start;
2. the same, when each page that can move moves at each search. Free memory is filled with a fixed pattern, so a read of it shows;
3. each program gives the result of stock Julia, but for the limits of section 4;
4. each kept result is equal to one of an empty store;
5. two runs of one program have their searches at the same places, and the same values live after each one.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. The last column has the numbers of step 1, from its small programs and not from Giulia.

| | Measure | Limit | Step 1 |
|---|---|---|---|
| 1 | memory after a search, for the example of section 3 with each live value alone (32 MB live) | 80 MB | 37 MB |
| 2 | the pause of one search with the live values of the editor, with one JSON document | 50 ms | 3.4 to 4.0 ms; with the constants of the packages 6.2 to 8.1 ms |
| 3 | all pauses of 1,000 key presses, from the new data of a key and measure 2 | 630 ms, the time of Julia | 18 searches, 72 ms |
| 4 | a program without new parts: the number before each value, and the chain of the calls | 5 % slower than before this plan | 3.7 to 4.3 % |
| 5 | throw and catch, 10 calls deep | 1 µs | 0.03 µs |
| 6 | enter and leave a `try` | the time of Julia, 5 ns | 1.2 ns |
| 7 | the read of a scoped value | 2 ns | 0.4 ns |
| 8 | a dictionary with 10,000 texts, against the `Dict` of Julia: look up / delete and put / memory | 1.2 / 2 / 1.5 times | 0.8 / 0.6 / 1.0 times |
| 9 | memory that a search adds to a process that shares 100 MB of live data with its parent | 3 MB | 2.3 MB |
| 10 | the compile of the compiler by itself | 5 % slower than before this plan | not measured |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

**What the numbers of step 1 say:**

- **With 51 documents, a search takes 59 to 87 ms,** as the other work on the machine changes. 18 of them take 1.1 to 1.6 s for 1,000 keys, and Julia needs 0.63 s. A pause
  then comes once in 54 keys. Section 14 names the quick search that shortens it, and plan E the search with more threads.
- **Measure 4** is the compiler that compiles itself, with a changed LLVM text. The chain alone costs nothing that the probe can show. The 8 bytes before each value cost 5 to 6 %,
  probably because the compiler then takes 209 MB of new pages in place of 187 MB. A program that uses its pages again pays less.
- **Measure 8** compares a C program with Julia, and each has its own hash function.
- **The tests with a dead value** are two tests of `CellTest.jl`. They hold in each of 10 builds, by two C compilers with and without optimization. This needs the rule that the test
  already has: a function of its own makes the values that must go. When the test itself makes them, all 100 values stay in 6 of the 10 builds.

## 13. What changes in the system

- **The machine of the process** gets the pages, the marks and the search. `Machine.c` does not have its one free end of the region any more.
- **The compiler** writes the place of each call into a table beside the code, keeps the chain of the calls, and gets `try`, scoped values and a question for the types
  that an update makes old.
- **The store** keeps the table of the calls beside the machine code. It keeps no result of a test that section 6 or 7 excludes.
- **The report of a fault** compares exceptions and scoped values. During its two runs, the search moves nothing, because the comparison pairs the values by their places.
- **The documents** get the new parts in the anatomy. Decisions 47 to 52 become "built", and decisions 11, 34 and 36 change.

## 14. Not in this plan

- **Tasks and threads:** the places where a running thread stops, a search with more than one thread, the scoped values of a new task, and the check that no task runs a changed
  function. [Plan E](a-program-has-tasks-files-and-processes.md).
- **A stop by a person** of code that computes. Julia can not do this safely. [Plan E](a-program-has-tasks-files-and-processes.md) does it, with the same places.
- **A quick search that looks mostly at new data,** as Julia has. It needs more work at each write. Measures 2 and 3 show if the editor needs it.
- **More than 4 GB** for one process.

## 15. Risks

- **The pauses.** This plan has only full searches. One million live values with 65 MB cost 40 to 60 ms. So a pause is visible to the user when somebody opens very many
  documents.
- **The address that LLVM keeps.** LLVM can keep only an address behind the end of a value, and then the search does not see that the value is alive. The
  second point of the proof looks for this. If it occurs, each value gets some unused bytes at its end.
- **An old address on a stack** keeps a dead value alive. A test that checks that a value is gone can then fail. This occurs when the compiler copies the function that made
  the value into the test. So the language needs a way to say that a function is never copied, as `@noinline` in Julia. Step 2 adds it.
- **A value that C keeps, and that nobody declared as fixed.** The program then crashes, and only sometimes. A run of the tests in which each page moves at each search finds such a
  place more often.
- **Other orders in the port.** A test of the editor that depends on the order of a `Dict` gives another result than in Julia. Each one needs a look.

## 16. The design of step 2

These points are proposals of the assistant. The sections above do not decide them.

**What the search reads in a value.** The 8 bytes before each value hold the number of its type in the first 4 bytes, and its `objectid` in the other 4 bytes, which
stay 0 until the program asks for it. Part 1 of step 2 of the plan of the calls put the number there for each struct that can change, each array and each text. Two more
things get it:

- **The elements of an array** lie in a block of their own. The 8 bytes before the block hold the number of the type of the array as a negative number. The next 8 bytes
  hold how many elements have room, and the elements follow. So the search knows the size of each block in a page.
- **The type of each slot `type X`** gets an entry in the program table: the description of the type. It is a list of numbers of 8 bytes: the kind (a struct that can
  change, an array, or a text), the size of a value or of one element, the count of the pointers, and the place of each pointer in it. A struct that can not change lies
  inside another value, so it adds its places to those of the value, and it needs no description of its own. The compiler writes a description as a constant in a text for LLVM, so both servers make its block in the same way as the code of a C
  function, and no new kind of block exists. The server in the language and the compiled compiler get real numbers of types too, because they search too.

A pointer can point to a value, to the elements of an array, to a text in the code file, or to the elements of an empty array. Only an address in the region counts.

**The roots.**

- **The stack of the run,** from the frame of the search to the start of the run, and the registers. A word counts when it points into a value, or exactly to its end. So an
  address that LLVM keeps behind the end of a value keeps it alive, and the risk of section 15 does not occur.
- **The fixed values** of `fix_address!`.

**Where no search starts:** in a traced run, because the report of a fault pairs values by their places, and in the compiler that runs in the process of Julia, which
gives its memory back as a whole.

**Three settings for the tests:** a search after each 100 new values; each page that can move moves at each search; free memory gets a fixed pattern, so a read of it
shows. Without a setting, a search starts as section 5 says.

**The parts.** Each one ends with its tests green, the documents up to date, and one commit.

- [x] **Part 1: the descriptions.** The description of each type, and the 8 bytes before each block of elements. *Done when* a check after each test of the test files walks
  from the result through each value that it reaches, and finds a description that fits each one.
  **Done.** [Description.gl](../../compiler/Description.gl) writes the description; LLVM computes each offset with `getelementptr` on `null`. The servers treat a type slot as
  a slot without a definition, as a C slot (`is_made_slot`), so no new question and no new kind of block exists. The check `check_memory` in
  [Machine.c](../../runtime/Machine.c) is stronger than the condition above: it walks the whole region, not only what the result reaches. For each value it finds a
  description, checks that each array fits its block of elements, and that each pointer into the region points to the start of a value. `call_function` runs it after
  each call that ends when `GIULIA_CHECK_MEMORY` is set, and [Setup.jl](../../test/Setup.jl) sets it, so each run process of the tests checks: the tests, the programs
  that run, the server in the language and the functions of `run-functions`. The traced run does not use `call_function`, so it does not check. The first run of the
  check found one place without descriptions: the code that `LanguageRun.jl` builds took only the C slots, and not the type slots. The C type has the name
  `TypeDescription`, because the traced run has a type `Description` for the text of its report. The comparisons `servers` and `store` then found that `collect` of
  the server in the language deleted a description that the server in Julia kept: it kept only the code of each function, and the slots that a test run used, and a
  description is never called. Now it also keeps the code of each C function and type in the `called_slots` of the answer about each function, as the server in Julia
  does with `made_callers`. The C functions had the same gap, but the random programs have none. All 31 test files pass (68,417 checks), and the comparisons
  `language` 6, `programs` 4, `reports` 2, `servers` 16, `store` 6, `collect` 4, `proof` 4 and `questions` 8 rounds show no difference.
  [Decision 90](../../documentation/design/architecture-decisions.md#90-the-slot-of-a-type-holds-the-description-of-the-type).
- [x] **Part 2: the pages, the marks and the free pages.** *Done when* all tests pass with a search after each 100 values, and a program that makes 100 GB of short-lived values
  ends with the right result.
  **Done.** All 31 test files pass with the setting `GIULIA_SEARCH_EACH=100` and the check (68,410 checks, 93.9 s in 2 processes). The comparisons
  `language` 6, `programs` 4, `reports` 2, `servers` 8, `store` 4, `collect` 4, `proof` 4 and `questions` 4 rounds show no difference with the settings. NewServerTest,
  SelfCompileTest and ProgramRunTest made 14,740 searches in 1,050 run processes; one process made 371. A function that makes 420 million steps of 240 bytes
  of short-lived values (8 boxes and their array) in a run of 1 GB, without the settings, gives the right sum in 6.1 s with its compile: 375 searches
  freed 1,535,999 pages, that is 100.7 GB, with 18 live values at each search. What the work found:
  - The machine chooses the form of the memory by its function `allocate`: the runs of `call_function` get the pages, and the traced run and the compiler
    in the process of Julia keep one region. The compiler needs no change, because its code calls `allocate` only when the room has no space.
  - The code makes the block of elements before the array, so a search can see a block whose elements are not written yet. So each page is cleared before
    its use, and a block counts with all its room: the code can hold the address of the elements without the array.
  - The setting of the tests sets `end` of the machine to `next`, so each value comes through `allocate` and the count of values is exact. A search after
    each 100 values costs as much as the live data, so the setting searches after as many values as were alive after the last search when this is
    more, as the bytes do outside of the tests.
  - A word of the stack counts for the value that holds its byte and for the value that holds the byte before it, so an address of the end of a value counts.
  - A search closes the room, so a page never gets new values after a search, and the marks of the last search find each value of an old page.
  - A function that keeps each 100th of 200,000 boxes in a run of 1 MB ends with full memory: each page holds a kept box, so no page becomes free. This is
    the case of part 3, which adds this test.
  - The free pages get the pattern with the setting `GIULIA_CHECK_MEMORY`, and the check after each call walks each value that can live.
  - The server in the language gave SQLite its texts and lists of numbers with `SQLITE_STATIC`, so SQLite read them in their place when the statement ran.
    The list of `bind_numbers!` dies when the function returns, so a search before the statement could free it. Both binds now use `SQLITE_TRANSIENT`, and
    SQLite copies the bytes. No other C function of the server keeps an address after its call. The comparisons `servers`, `store`, `loads` and `exchange`
    show no difference after the change. In one of 4 runs of NewServerTest, the check that kills a process in its write found no write of one kind in
    40 tries; the other 3 runs passed. The count of its checks changes with the tries, from 169 to 195, so the check depends on time.
  - [Decision 91](../../documentation/design/architecture-decisions.md#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value),
    the section "The memory of a run" of the anatomy, which is [memory.md](../../documentation/package/runtime/memory.md) now, and the requirement
    [GR-MEMORY-BACK](../../documentation/requirement/accepted-requirements.md#gr-memory-back) describe it.
- [x] **Part 3: the moves,** with `fix_address!` and `free_address!`. *Done when* all tests pass while each page that can move moves at each search.
  **The moves: done.** All 31 test files pass with the three settings (68,443 checks, 98.5 s in 2 processes,
  against 93.9 s without the moves). The comparisons `language` 6, `programs` 4, `reports` 2, `servers` 6, `store` 4, `collect` 4, `proof` 4, `questions` 4,
  `loads` 10 and `exchange` 4 rounds show no difference. The function that keeps each 100th of 200,000 boxes now ends in a run of 1 MB, also without the
  settings, and [LanguageTest.jl](../../test/LanguageTest.jl) tests it. The function of 100.7 GB still takes 6.1 s. With `GIULIA_MOVE_ALL`, NewServerTest,
  SelfCompileTest and ProgramRunTest made 27,137 searches in 1,235 run processes; one process emptied 11,311 pages, one search had at most 18 pages that
  did not move, and one search had at most 202,756 live values. What the work found:
  - A word of the stack can be a number, so the search can not change it. So a page that a word points into is fixed for the search, and never moves.
  - The frees come first, so the moves take free pages, and a dead page never moves. A page moves only when its values fit into the room of the moved
    values and one free page.
  - The new address goes into the 8 bytes before the old value. The correction walks the marked values of each page that did not move, and each large
    value, and writes only where a pointer changes, so a page without a moved value stays clean.
  - A page that the frees give back can take moved values in the same search. The correction and the next search find these values by the marks, so
    the frees clear the marks of each page that they free.
  - With the limit of 256 MB, a run of 1 MB is full before its first search, and no page is free for the moves. So a region smaller than 1 GB searches
    after a quarter of it.
  - [Decision 92](../../documentation/design/architecture-decisions.md#92-a-search-moves-the-values-of-each-nearly-empty-page) and the anatomy describe it.

  **`fix_address!` and `free_address!`: done.** A value of any type has no form in the language before part 2 of step 2 of the plan of the calls. The
  assistant proposed a function of the library with `x::Any` after that part. On the question which way is more correct and combines better, the
  assistant named the other way, and **the owner agreed on 2026-12-18**: both are functions that the compiler knows, with a helper in the machine.
  What the work found:
  - The two names come before `ccall` in the fixed names, so the numbers of the names after them change by 2. A store keeps its slots by their text,
    so no store changes.
  - The checker accepts a text, an array and a struct that can change, and refuses each other value. C gets the address of the elements of an array,
    so a search also fixes the page of the block of a fixed array.
  - The machine keeps a list of the fixed values with a count for each. Each machine has the two functions, and only the search of the pages reads
    the list. A run starts with an empty list, because the memory of the run ends with it. Part 4 makes a run that keeps its memory, and its list
    must stay too.
  - `free_address!` of a value that is not fixed ends the run with the fault "`free_address!` of a value that is not fixed". Stock Julia gives the same
    message with `error`. Each module of a program in stock Julia gets both functions from [StockJulia.jl](../../test/StockJulia.jl).
  - The merge of `main` brought `server/groups` and the executable. The list got `compiler/Description.gl`. An executable runs with
    `call_function`, so it gets the pages and the search; its build holds the descriptions of the two types of its program too.
  - The machine got another form in parts 1 and 2, so the old seed failed: "the value at 0x7a83000a0008 has the type 0, which has no description".
    A clone of the build seed wrote the new seed with `write-seed server`, and a second write gave the same bytes.
  - A probe without `fix_address!` gave the right sum too. A word of the stack pointed to the block of the bytes at each of the 1,600 searches, so
    the page did not move. So the test shows that a fixed value keeps its place and lives, but not that a value without a fix moves. Part 5 looks at it.
  - All 33 test files pass with the three settings and the new seed (68,470 checks, 145.4 s in 2 processes). The comparisons `language` 6,
    `programs` 4, `reports` 2, `servers` 6, `store` 4, `collect` 4, `proof` 4, `questions` 4, `loads` 10 and `exchange` 4 rounds show no difference.
    [Decision 93](../../documentation/design/architecture-decisions.md#93-fix_address-and-free_address-are-functions-that-the-compiler-knows) describes it.

  **A fault of the moves, fixed on 2026-12-18.** A random fault in the compiler on the branch `instances` ended the run process with "the array at …
  does not fit its elements at 0xffffffffffffffdd", only with `GIULIA_MOVE_ALL`. What the work found:
  - An array without room has a block of 16 bytes, so the address of its elements is the end of the block. When this block ended the last used page,
    the address was the end of the used pages, and the search did not follow it, so the block got no mark.
  - A search that then emptied the page moved the array but not the block. The correction read the 8 bytes before the block, which hold the number
    of the type as a negative number, as the new address. So the array got the address -35, which is -43 + 8.
  - The check after each call, and a check at the start and at the end of each search, found it at the end of search 91. Pages that stayed without
    access until the next search showed that no code read an old place.
  - Now the 8 bytes before a value tell if it is in the pages, in the marks, the fixed values, the correction and the check. A test in
    [LanguageTest.jl](../../test/LanguageTest.jl) fills three pages so that such a block ends the third, and it fails without the fix.
- [x] **Part 4: what a program and the server use.** `GC.gc()`, the address that C saw, the pages that a copy of the process shares with its parent,
  and `objectid`, in this order. **The owner agreed on 2026-12-18** to this part in place of the first form, which also had a run that keeps its memory
  and a search between two runs with the roots that its caller gives. The plan of the holder changed after section 16 was written: a holder waits inside
  one call, so it needs none of the two. It needs `GC.gc()` for a search between two reads, and pages that a copy for an edit shares with it. The two
  parts come back only when a program needs them.
  - [x] **`GC.gc()`.** Done on 2026-12-18. What the work found:
    - `GC.gc()` and `GC.gc(full::Bool)` are the form of Julia. The owner asked on the same day not to move away from the syntax of Julia. Giulia has
      no modules, so the parser reads `GC.gc(...)` as one name that the compiler knows, before `ccall` in the fixed names. `full` changes nothing,
      because Giulia has one kind of search. The helper `@search` reads field 15 of the machine.
    - Section 5 says that the process keeps pages for the next 256 MB and gives the others back. Part 2 gave pages back only at the start of a run,
      which a holder does not reach. So each search now gives back each free page that the run wrote, beyond the room for the next search. This room
      is as many bytes as are alive, and at least 256 MB, because the next search starts only then. A first form kept pages for 256 MB only. Then
      a run with more live data gave pages back at each search and took them again, and `SeedTest` went over its limit of 60 s two times.
    - Each search first clears 16 KB of the stack below its frame, so that an old address of a function that returned keeps no dead value alive.
      This is for all searches, and not only for `GC.gc()`.
    - The seed stays: the source of the compiler and of the server does not call `GC.gc()`, and the seed reads only fields 1 to 14 of the machine.
    - A run of 256 MB that drops 160 MB of arrays gives 95 MB back. The test allows 80 to 112 MB.
    - `SeedTest` is near its limit of 60 s on `main` too: 58.2 s in a run of all files with 2 processes.
    [Decision 95](../../documentation/design/architecture-decisions.md#95-gcgc-starts-a-search-and-a-search-gives-free-pages-back-to-the-system) describes it.
  - [x] **The address that C saw (rule B). The owner agreed on 2026-12-18.** When the address of a value goes to C through `ccall`, the value does not
    move any more. It still becomes free when nothing holds it. Why: Julia never moves a value, so a Julia program has no `fix_address!`. Without
    rule B, a search can move the bytes that C keeps, and the program gives another result with no error. This breaks
    [GR-JULIA-PROGRAMS](../../documentation/requirement/accepted-requirements.md#gr-julia-programs), which the owner gave on the same day: a Julia program
    must run in Giulia, and a program of Giulia can have more than stock Julia. So `fix_address!` and `free_address!` stay. `fix_address!` fixes a
    value whose address C gets in another way, for example in a struct. `free_address!` ends the fix, so the page can move again.
  - **Proposals of the assistant for rule B:** one bit in the high 4 bytes of the header marks a value that C saw, so a `ccall` writes one bit for
    each argument with an address, and `objectid` gets the other 31 bits. For an array, the bit goes on the block of its elements. A search does not
    move a value with the bit. `free_address!` lowers the count of the list, and clears the bit when the count is 0. `free_address!` of a value
    without a count and without the bit ends the run, as now.
  - *Done when* the test "C functions" also has a copy of `keep_address` without `fix_address!`, which gives the same sum while each page that can
    move moves at each search, and all test files pass with the three settings.
  - **Rule B is done, on 2026-12-18.** What the work found:
    - The first copy without `fix_address!` passed without rule B too. The array and its elements lay in one page, and the program held the array,
      so a word of the stack kept this page at its place. A Julia program must hold the array while C uses the elements, so the copy uses the array
      at its end, and 400 KB of short-lived values come between the array and its elements. Then Giulia gave the sum 0 without rule B, and stock
      Julia 99500. With rule B both give 99500.
    - The bit goes on the array, and not on its block of elements, because the 8 bytes before a block hold a negative number. The search keeps the
      page of the block of an array with the bit, as for a fixed array.
    - A constant text lies in the block of the code, which can not change. So the code calls a helper of the machine, field 16, which writes the bit
      only into the memory of the run: the pages, the region, or the two regions of a traced run. `free_address!` writes only a bit that is set.
    - The bit is set in a region too, where nothing moves, so that `free_address!` gives the same outcome in a traced run.
    - The seed stays. All 34 test files pass with the three settings (68,656 checks, 145.0 s in 2 processes), and the ten kinds of comparisons show
      no difference. [Decision 96](../../documentation/design/architecture-decisions.md#96-a-value-whose-address-c-saw-does-not-move) describes it.
  - [x] **The pages that a copy shares (way C). The owner agreed on 2026-12-18.** When a process makes a copy of itself, both processes share each page
    until one of them writes it. A move writes into the page, and the kernel then makes a second copy of it. The machine does not learn that a copy
    was made: the holder makes each copy with `clone3` through a `ccall`. So the search asks the kernel about each page. `/proc/self/pagemap` has 8
    bytes for each page of 4 KB, and bit 56 says that only this process maps the page.
    - **What the probe showed.** [shared-pages.c](../../probe/shared-pages.c), two runs in each form, on Linux 7.0:

      | Moment | Page 0 | Page 1 | Page 2 |
      | --- | --- | --- | --- |
      | parent, before the copy | only here | only here | only here |
      | parent and copy, after the copy | shared | shared | shared |
      | copy, after it wrote page 0 and gave page 2 back | only here | shared | absent |
      | parent, then | only here | shared | only here |
      | parent, after the copy ended | only here | only here | only here |

      In a huge page of 2 MB, the parent read "only here" for page 1, which the copy still mapped. A move then copies a page that is still shared.
      This costs memory, and never gives a wrong result. One read of the bits of 256 MB of pages in use took 2.9 to 3.4 ms.
    - **Rejected:** way A, in which each search compares the process id with that of the last search. Only the copy learns of the copy, and nothing
      learns when it ends. Way B, a function of the language that makes the copy and tells the machine in both processes. It is a new name, a copy
      that a program makes through a `ccall` still gets moves, and a copy that lives long, such as the next holder, stops the moves of all older pages
      for its whole life.
    - **Proposals of the assistant:** each search reads the bits of all pages in use. A page of 64 KB counts as shared when one of its 16 pages of
      4 KB is shared. The search moves no value out of a shared page. A value in a shared page also fixes each page that its pointers point into,
      because the correction of such a pointer would write into the shared page. Without the file, each page counts as only here, and the search
      moves as now.
    - *Done when* a test makes a copy of its process with `fork` and calls `GC.gc()` while the copy lives, and the private memory of the process
      (`Private_Dirty` of `/proc/self/smaps_rollup`) grows by less than 1 MB, the values stay right, and all test files pass with the three settings.
    - **Way C is done, on 2026-12-18.** What the work found:
      - The test keeps 100,000 boxes of 2.4 MB. Before way C its own memory grew by 4,860 kB, and with way C by 944 kB in three runs. 800 kB of this is
        the list of the work of the search, 8 bytes for each box. The test allows 2 MB, less than half of the growth without way C.
      - The first build of way C changed nothing. The copy of a test or of a call is not dumpable, so that the system writes no report of its crash,
        and Linux then gives the files of `/proc/self` to root. So the open of the pagemap failed, and each page counted as only here. The copy is now
        dumpable for the open only, and a file that is open reads its pages also after the flag goes back. The holder and the server are dumpable.
      - The file is opened at each search, because a file that the parent opened reads the pages of the parent in a copy.
      - All 34 test files pass with the three settings (68,642 checks, 151.1 s in 2 processes), and the ten kinds of comparisons show no difference.
        [Decision 97](../../documentation/design/architecture-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares) describes it.
  - [x] **`objectid`.** Section 5 gives the form: a value gets its number at the first ask, in the 4 bytes before it, and a small value without an
    address gets its number from its contents, as in Julia. **Proposals of the assistant:**
    - The result is a `UInt64`, as in Julia. `objectid` is a name that the compiler knows, after `GC.gc` in the fixed names.
    - The compiler knows the type of each value, so it writes the code for the type:

      | Type | The number | Where |
      | --- | --- | --- |
      | text | the hash of its bytes, as in Julia, where two texts with the same bytes have the same `objectid` | a helper in LLVM; it writes nothing, so a constant text works too |
      | array, struct that can change | the next number of the run at the first ask, in the 31 low bits of the 4 bytes | field 17 of the machine, in C |
      | number, `Bool`, `Ptr{UInt8}` | a mix of its bits and its type, so `1` and `UInt64(1)` differ, as in Julia | a helper in LLVM |
      | struct that can not change | the hash of its name, mixed with the number of each field, as in Julia | the code of the compiler for this type |

    - A move copies the 8 bytes before a value, so the number stays. The machine keeps the counter, so each run of a traced run counts from 1, and
      the two runs give the same numbers. After 2^31 - 1 numbers the counter starts again at 1.
    - The hash of a text is the hash of the text table of the compiler, and since part 4.2 of step 4 one that mixes 16 bytes in a step. The mix is the last step of SplitMix64.
    - *Done when* a function of [LanguageProgram.gl](../../test/LanguageProgram.gl) gives the same answers as stock Julia to these questions: does
      a value keep its number while the searches move it, do two arrays with the same elements differ, do two texts with the same bytes agree, do
      `1` and `UInt64(1)` differ, do two structs that can not change with the same fields agree; and all test files pass with the three settings.
    - **`objectid` is done, on 2026-12-18.** What the work found:
      - The function of the compiler for a struct that can not change calls itself for each field, so it needs a written result type.
      - The first test moved no value with a number. The stack held the arrays that keep the two values, and an old word of the function that made
        them held their page. A search reads the stack only from its own frame up, so the test now makes them 200 calls deep. Then the array and the
        struct moved 1,398 times each in one run, and both kept their numbers.
      - The function asks 17 questions, and Giulia and stock Julia give "yes" to each. The name `objectid` moves the numbers of the fixed names after
        it by 1. The seed stays.
      - All 34 test files pass with the three settings (68,607 checks, 123.0 s in 2 processes), and the ten kinds of comparisons show no difference.
        [Decision 98](../../documentation/design/architecture-decisions.md#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask) describes it.
- [x] **Part 5: the proof and the measures.** The proof of section 12 for 1,000 random programs, and the measures that this step can reach.
  The points of this part are proposals of the assistant.
  - **Points 1 to 3 of the proof:** a kind of comparison `memory`. A round makes 20 programs, as the kind `language` does, and runs each call in
    four settings: no search, the three settings of the tests, the same with a search after each value, and the normal start. "No search" is a
    search after each 2^62 values, so a search starts only when the memory is full, and the random programs do not fill it. A search after each
    value is a search after as many values as were alive after the last search, as in the tests. It makes 18 times as many searches as the
    settings of the tests, because most calls of the random programs make fewer than 100 values. The four results must be equal, and equal to
    the result of stock Julia. A call that reaches a limit of its run in one setting is not compared, and the round counts it. 50 rounds are
    1,000 programs.
  - **Point 4:** the comparison `store` proves it with the settings of the tests. At the end, a new store gives each answer of the kept one, and the
    server in the language searches and moves while it works. 10 rounds are 3,000 commands.
  - **Point 5, and the count of the searches:** a probe. [search-report.patch](../../probe/search-report.patch) makes the run process write one line
    after each search and one at the end of each call. [memory-proof.jl](../../probe/memory-proof.jl) runs each call of the 1,000 programs two times
    in each setting that searches, and compares the lines of the two runs. It also counts the searches in each setting, so the proof shows that the
    programs search. The patch is not a part of the system, because only this probe reads the lines.
  - **The measures that this step can reach:** 1, 4, 9 and 10. Measures 2 and 3 need the editor in Giulia, and measures 5 to 8 belong to steps 3 and 4.
    "Before this plan" is the commit 27c014c, the parent of the commit that put the number of the type before each value.
    - Measure 1: the example of section 3 as a program of the language, in a run of 2 GB with the normal start. The patch gives the pages in use
      after the last search.
    - Measure 4: one program without new parts, the compiler of 27c014c with the function `compile_text` of
      [SelfCompileTest.jl](../../test/SelfCompileTest.jl). Giulia of 27c014c and Giulia now compile it, and both runs compile the same text in a run
      process with the normal start. The median of 7 runs.
    - Measure 9: a tree of 100 MB of live values with few children for each value, as the documents of the editor have, in a process that a copy
      of it shares. The memory of its own that a search adds, as `search_beside_copy` of [LanguageTest.jl](../../test/LanguageTest.jl) measures it.
    - Measure 10: `compile_compiler` with the source of 27c014c, by the compiler of 27c014c and by the compiler now. The median of 7 runs.
  - *Done when* the five points hold for 1,000 programs, and this plan has the numbers of the four measures. If a limit does not hold, the report names
    its cause, and the owner decides.
  - **What the proof and the measures showed, on 2026-12-19:**
    - **Points 1 to 3 hold.** The comparison `memory` ran 50 rounds, the 1,000 programs of the seeds 1000 to 1049: 6,000 calls, each with the
      same result in the four settings and in stock Julia, and no call at a limit (76.1 s in 2 processes).
    - **Point 4 holds.** The comparison `store` ran 10 rounds, 3,000 commands, with the settings of the tests: no difference, and a new store
      gave each of the 5,214 answers that it compared as the kept store (39.0 s in 2 processes).
    - **Point 5 holds.** The probe ran the same 1,000 programs: two runs of each call in each setting that searches, 12,000 pairs, and each pair
      has the same lines. The setting of the tests made 4,246 searches, and the search after each value 75,669. No search and the normal start
      made none, because no call fills 256 MB.
    - **Measure 1 holds.** The example of section 3 ends with 524 pages of 64 KB in use after its last search, 34.3 MB, for 800,005 live values
      of 34.0 MB. It takes 1.3 s with 10 searches. Step 1 had 37 MB.
    - **Measure 9 does not hold.** A copy of the process shares a tree of 142.6 MB, 4.2 million live values with two children for each node. Its
      search gives it 6,260 kB of its own, that is 4.4 MB for 100 MB, and the limit is 3 MB. The cause: the search clears the marks of each page up
      to `page_count`, also of the free pages, and `page_count` includes the room of 256 MB that the run takes before its next search. So the marks
      of the copy take 1,507 pages of 4 KB. The marks of a free page are already clear, because `free_pages` clears them when it frees the page.
      With a clear of the marks of the pages in use only, the copy gets 2,424 kB, that is 1.7 MB for 100 MB: 546 pages of 4 KB for the marks of
      the 2,179 pages in use, and 36 for the table of the pages.
    - **Way C counts memory that the run read but never wrote as shared.** The kernel maps its zero page there, and `/proc/self/pagemap` gives
      "in memory, not only here" for it, as for a page that a copy shares. A small C program showed this on this machine. The search reads such
      memory itself: `follow_values` reads each slot of the room of a block of elements, also the slots that the array did not write yet. At the
      next search, the page of the block is shared, so each value that the block points to stays in its page. With a search after each 100 values,
      the example of measure 1 ends with 13,702 pages in use for 34.0 MB of live values, because the block of the array of the kept values is
      shared, and no value moves. The results stay right. The normal start searches more rarely, and measure 1 does not show it there. The ioctl
      `PAGEMAP_SCAN` of the kernel, from Linux 6.7 on, names the zero page (`PAGE_IS_PFNZERO`); the same C program showed it.
    - **Measure 10 holds.** `compile_compiler` with the source of 27c014c takes 2.83 and 2.89 s with the compiler of 27c014c, and 2.97 and
      2.91 s with the compiler now, the medians of 7 in two rounds: 0.7 to 4.9 % more. The compiler runs in the process of Julia, in one region
      without a search. [memory-before-and-after.jl](../../probe/memory-before-and-after.jl) measures it.
    - **Measure 4 does not hold.** The run of `compile_text` with the compiler of 27c014c as the program takes 0.106 and 0.107 s with Giulia of
      27c014c, and 0.138 and 0.139 s now, the medians in two rounds: 29 % more, and the limit is 5 %. Both runs give the same bytes. The start of
      the run process takes less than 1 ms. `perf stat` and `perf record` of the run process alone, the median of 15 runs, give the parts:

      | | 27c014c | now |
      |---|---|---|
      | time | 105.6 ms | 137.4 ms |
      | instructions of the program | 905 million | 999 million |
      | instructions of the run process in C | 50 million | 224 million |
      | page faults | 50,221 | 63,321 |
      | bytes of values | 207 MB | 301 MB with the count of values, 5.0 million values |

      - **The search, 18 ms.** The run makes one search after 256 MB of new pages, with 162,052 live values of 16.6 MB. Two loops of the search,
        `empty_pages` and `correct_pointers`, test each of the 8,192 bits of the marks of each page, one bit at a time: 184 million instructions.
        A walk by words of 64 bits, which visits only the bits that are set, gives the same result and takes 6 ms less. The rest of the search
        takes about 42 million cycles, 12 ms.
      - **The 8 bytes before each value,** and the marks and the list of the work of the search: 13,100 more page faults, that is 51 MB more
        memory, and about 45 million more cycles in the kernel, 13 ms.
      - **The code of the program:** 7 % more cycles, 6 ms. The number before each value is one more write in each new value.
      - Step 1 found 3.7 to 4.3 % with its changed text for LLVM. This program makes many small values, so the 8 bytes cost more here.
  - **Three proposals of the assistant. The owner, 2026-12-19: "Yes, make the three changes",** the answer to a question that also asked to record the
    rest of measure 4 as the cost of the search and of the 8 bytes before each value:
    1. The search clears the marks of the pages in use only. Measure 9 then holds: 1.7 MB for 100 MB.
    2. `empty_pages`, `correct_pointers` and the check walk the marks by words of 64 bits. Measure 4 then takes 25 % more in place of 29 %.
    3. A part of a page that is the zero page of the kernel does not count as shared. The search asks the kernel with `PAGEMAP_SCAN`; a kernel
       older than 6.7 does not know it, and then the search counts as now.

    The rest of measure 4 is the cost of the search and of the 8 bytes before each value. The 8 bytes come from part 1 of step 2 of the plan of the
    calls, so a change of them is not a part of this plan.
  - **The three changes are done, on 2026-12-19.** [Decision 91](../../documentation/design/architecture-decisions.md#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value)
    has the marks, and [decision 97](../../documentation/design/architecture-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)
    the page of zeros. What the work found:
    - `PAGEMAP_SCAN` runs only for the 2 MB of 32 pages that hold a part that `/proc/self/pagemap` gives as shared, so a process without a copy
      makes no call of it. A build with headers older than Linux 6.7 leaves it out, and an older kernel refuses it; then the search counts as before.
    - Two new checks in the test "a search on request" of [LanguageTest.jl](../../test/LanguageTest.jl) fail without the changes. A process makes
      48 MB of short-lived boxes and one box that C keeps, and then a copy of itself: its search gives it 116 kB of its own, and 840 kB without the
      first change. A function keeps each 100th of 4 million boxes: its run grows by 2 MB, and by 29 MB without the third change.
    - All 34 test files pass with the three settings (68,612 checks, 131.1 s in 2 processes), and the comparisons `memory` 50, `language` 6,
      `programs` 4, `reports` 2, `servers` 6, `store` 10, `collect` 4, `proof` 4, `questions` 4, `loads` 10 and `exchange` 4 rounds show no
      difference.
    - The probe again: point 5 holds for the 12,000 pairs, with 4,246 and 75,664 searches.

      | Measure | Limit | Before the changes | With the changes |
      |---|---|---|---|
      | 1, normal start | 80 MB | 524 pages, 34.3 MB | 524 pages, 34.3 MB |
      | 1, settings of the tests | | 13,702 pages, 898 MB | 523 pages, 34.3 MB |
      | 9, for 100 MB of live values | 3 MB | 4.4 MB | 1.7 MB (2,416 kB for 142.6 MB) |
      | 4, processor time of the run, `perf stat` of 21 runs | +5 % | 129.2 ms against 99.2 ms, +30 % | 118.8 ms against 97.7 ms, +22 % |
      | 10, `compile_compiler`, medians of 5 in three rounds | +5 % | +1 to +5 % | 2.93 to 2.96 s against 2.87 to 2.90 s, +2 % |

    - The time of measure 4 changes with the load of the machine: three rounds of 21 runs gave +17 to +27 % in time. Its parts with the changes:
      the search about 12 ms, the page faults about 14 ms (193 against 142 million cycles in the kernel), and the code of the program 6 % more
      cycles. **Measure 4 does not hold, and the plan records the rest as the cost of the search and of the 8 bytes before each value, as the owner
      agreed on 2026-12-19.**

**Weak references and `@noinline` come later, after part 2 of step 2 of the plan of the calls.** `reference.value` has the type `Any`, and the language gets `Any` there.
`@noinline` serves only the tests that check that a value is gone, and these tests need weak references. **The owner agreed on 2026-12-18.**
They are part 1 of step 4 ([section 18](#18-the-design-of-step-4)), which is done.

## 17. The design of step 3

These points are proposals of the assistant. The sections above do not decide them. The owner said yes to the start of step 3 on 2026-12-20. The owner answered
the four questions at the end of this section.

**The map of the faults now.** A check of the code calls `@stop` of [LlvmHelper.gl](../../compiler/LlvmHelper.gl) with the kind of the fault and two numbers. `stop` of
[Machine.c](../../runtime/Machine.c) writes the reason, and the run goes back to its caller with `setcontext` and the outcome `stopped`. Some C functions of the machine call
`stop` too: the power of a number, the symbol of a text, more memory, the address of a C function, and `free_address!`. A full stack and the time limit come as signals, on a
stack of their own. The parser skips `try` as a text that is not in the language. No function keeps a frame pointer.

**A handler in the frame.** `try` writes a handler into the frame of its function, as the probe does: the frame pointer, the place to continue and the stack pointer, which
`llvm.eh.sjlj.setjmp` saves; the handler before it; and the frame of the function. The machine gets one more entry, the last handler. At the end of the `try`, the handler before
it becomes the last again. LLVM keeps no value in a register across the `setjmp`, so the jump back needs no more registers.

**A variable that the `try` changes.** It lives in the frame, and each read and write of it in the `try` is volatile, as in Julia. So the `catch` and the code after it see
its last value.

**`throw`.** The machine entry `throw(table, exception)` keeps the exception in the machine and jumps to the last handler, as `llvm.eh.sjlj.longjmp` does. From part 4
on, it also writes the return address of each frame, from its own frame to the frame of the handler, into a list in the machine. Without a handler, the run ends
`stopped`, and the type of the exception gives the reason: the text of an `ErrorException`, as for `error(text)` now, and the print of another value, with the fault 20 of
the run process. `error(text)` makes its `ErrorException` and calls `throw`. So `rethrow()` and `throw(exception)` give the reason of the first throw. From part 2 on,
the reason of each exception of a fault comes from its type and its fields in the same way. The search for free memory keeps the exception in the machine alive and at its
place. `stop` stays for the limits of Giulia.

**Frame pointers.** Only a function with a `try` keeps its frame pointer, because its handler holds the address of the frame. Part 1 first gave each function a frame
pointer, so that part 4 can follow the frames. The session of the measures found on 2026-12-22 that this costs programs without a `try` up to 14 % more
instructions: Fibonacci +14.3 %, BinaryTree +12.1 %, Mandelbrot +10.3 %, Shapes +4.9 %, Fannkuch +2.1 %. Measures 4 and 10 showed only the compiler, where it costs 2 %. So no
other function keeps one. Part 4 starts with a design that costs a call nothing. A candidate is the size of the frame of each block, which LLVM can write for the server
(`stack-size-section`) and which the server keeps beside the table of the calls.

**`finally`.** The compiler writes the body of `finally` at each way out of the `try` and of the `catch`: at their end, at each `return`, `break` and `continue` that leaves
them, and in a handler of its own, which runs the body and throws the exception again. This is the form of Julia. A `return`, `break` or `continue` that leaves the body of a
`finally` is an error, because it would hide the exception. Julia permits it.

**The types.** The compiler makes the trees of `Exception`, an abstract type, and of `ErrorException`, a struct with the field `msg::String`, as it makes the tree of a
default constructor. Their names are fixed names, so a program can not define them.

**`try` as a statement.** `x = try ... end` is an error, as `x = if ... end` is now.

**The checker.** `catch exception` gives `exception` the type `Any`. `throw(x)` takes a value of each type, and puts it into a box when the value needs one. `rethrow()` is
only in a `catch`. `error(text)` is `throw(ErrorException(text))`. A program can define its own exception, such as `struct NotFound <: Exception`.

**Each fault of Julia throws the exception of Julia.** Stock Julia 1.14 gives these, also the fields:

| Fault now | Exception | Fields in Julia |
|---|---|---|
| `error(text)` | `ErrorException` | `msg` |
| a keyword without a value | `UndefKeywordError` | `var`, the symbol of the keyword |
| an index outside of an array | `BoundsError` | `a`, the array; `i`, the tuple `(4,)` |
| an index outside of a text | `BoundsError` | `a`, the text; `i`, the index |
| a byte in the middle of a character | `StringIndexError` | `string`, `index` |
| a division by zero | `DivideError` | none |
| a number that does not fit | `InexactError` | `func`, a symbol such as `:trunc`; `args`, the tuple `(Int8, 300)` |
| `sqrt` of a negative number, a negative exponent of a whole number | `DomainError` | `val`, `msg` with the text of Julia |
| `pop!` of an empty array, a symbol with the byte 0 | `ArgumentError` | `msg` with the text of Julia |
| a code point that is too large | `Base.CodePointError{UInt32}` | `code` |
| a character without a code point | `Base.InvalidCharError{Char}` | `char` |
| no method fits, two methods without a winner | `MethodError` | `f`, the function; `args`, the tuple of the values; `world` |
| a C function that does not exist | `ErrorException` | `msg` with the text of Julia |
| a full stack | `StackOverflowError` | none |

**The limits of Giulia end the run, and no `catch` sees them.** Julia has none of these faults: full memory, the time limit, a function that the record of the test does not
have, a record with too many selections, an exponent of a float that Julia computes with `log` and `exp`, and `free_address!` of a value without a fix.

**The reason without a `catch`.** The text of the reason stays as now. From part 2, the answer of a run that stopped also names the type of the exception, in a field of
its own.

**A full stack.** The handler of the signal throws a `StackOverflowError` when the instruction of the fault is in a block of the code file, or in the entry of a function of the
machine. In a function of a C library, the run ends as now. Part 3 below has the design as it was built. The run keeps a mark that its stack was full, and the store keeps
no result of a test with this mark, also when a `catch` took the exception.

**The table of the calls.** Each call that can throw gets the number of its expression as the line of its place in the text for LLVM. The server reads the line table of the
object file, and keeps beside the block the return address of each call and the text of its expression. The table that the store keeps has no lines and no files, so decision
8 stays. Part 4 checks that the line table does not change the machine code.

**`catch_backtrace()`** gives the return addresses of the list of the throw, and of the frames from the `catch` to the start of the run. Its form is a limit of section 4. Part
4 reads the 35 places of the editor first, and names the form that they need.

**The report of a fault.** The traced run notes for each call how it ended: with a value, or with an exception. A handler keeps the depth of the trace, so a throw ends each
call that it leaves. An exception that only one of the two runs has is a difference. The report shows its type and its reason.

**The parts.** Each one ends with its tests green, the documents up to date, and one commit.

- [x] **Part 1: `try`, `catch`, `finally`, `throw`, `rethrow()`, and `error` as a throw.** The parser, the reader and the printer; the checker; the handler, `throw` and
  the frame pointers; `Exception` and `ErrorException`; the end of a run without a `catch`, in the tests, in `giulia run` and in an executable. *Done when* programs with
  each form give the result of stock Julia, also with `return`, `break` and `continue` that leave a `try` with a `finally`, and measures 5 and 6 hold. The report names measures 4 and 10
  for the frame pointers alone, against the commit before step 3.
  - **Done on 2026-12-20.** What the work found and decided:
    - **The tests.** The section "exceptions" of [LanguageProgram.gl](../../test/LanguageProgram.gl) has 12 functions, which
      [LanguageTest.jl](../../test/LanguageTest.jl) calls with 4 texts each and with both copy limits: `catch` with a type test, a variable that the `try` changes,
      `finally` after a `catch`, `finally` with a `return`, `break` and `continue` in a loop, `rethrow()`, a throw in a `finally`, a throw without a `catch`,
      `rethrow()` and `throw(exception)` after another throw and `catch`, `throw(ErrorException(text))`, and a `catch` 10 calls up. Each gives the result of
      stock Julia. [ReaderTest.jl](../../test/ReaderTest.jl) checks the forms that the reader refuses and the scopes, [BuildTest.jl](../../test/BuildTest.jl) an
      executable that ends with a throw, and [ProgramRunTest.jl](../../test/ProgramRunTest.jl) `giulia run`. [JuliaReader.jl](../../test/JuliaReader.jl) knows
      `try`, so [PrinterTest.jl](../../test/PrinterTest.jl) compares the print of each `try` with the parser of Julia.
    - **The type of the exception gives the reason.** The design first kept the data of the fault of the last throw in the machine, and a throw of the
      same value took this data again. The test `run_rethrow_after_throw` showed the fault of this rule: a second throw and its `catch` between the
      `catch` and `rethrow()` replace the data, and the reason became `ErrorException("a reason")` in place of `a reason`. `throw(ErrorException(text))`
      had the same fault. Now the type of the value gives the reason, so `throw` needs no data of a fault: the machine entry is `throw(table, exception)`,
      and the fault 20 belongs only to the run process. The run process finds an `ErrorException` by the name of its type, which no program can define.
    - **The parser.** `try` … `catch` … `else` … `end` is syntax of Julia, so it gives a `NODE_OTHER` with its message, as each other form outside the
      language does. A `try` without `catch` and `finally` is no syntax of Julia, so it is a fault of the parser, at the line of its `end`.
    - **A new seed.** `error` makes an `ErrorException`, so the code of each `error` needs the slots of `ErrorException` and `Exception`. The old seed
      makes a store in which these two slots get the last numbers. A store that the new code makes gives them their numbers at the first `error` that it
      compiles. So a clone from the old seed writes a seed with other slot numbers than a clone from that seed, and
      [CloneTest.jl](../../test/CloneTest.jl) failed. A chain of three clones showed it: the code of the first two seeds differs only in the slot numbers,
      with the same length, and the second and the third seed are equal. The seed in git is the second seed of such a chain.
    - **Measures 5 and 6 hold,** from [exception-measures.jl](../../probe/exception-measures.jl), the least of 7 rounds: a throw that a `catch` 10 calls up
      takes needs 21.7 ns, and the limit is 1 µs; stock Julia needs 3,364 ns. The entry and the exit of a `try` take 2.6 ns, and the limit is 5 ns; stock
      Julia needs 6.4 ns.
    - **Measures 4 and 10 for the frame pointers,** with [memory-before-and-after.jl](../../probe/memory-before-and-after.jl), against 84cadab, with the
      compiler of 84cadab as the program. Both give the same result bytes. Four rounds of 7 runs each, at a load of about 11 on 32 cores: measure 4 takes
      +7.5, +4.5, +2.6 and 0.0 % in the medians of the rounds, and +4.0 % in the least of the 28 runs (0.427 s and 0.444 s). Measure 10 takes −2.5, +9.6,
      +1.4 and +10.0 %, and +2.0 % in the least (8.39 s and 8.56 s).
    - **The tests and the comparisons.** All 39 test files pass, with 70,662 checks. The comparisons language 100, memory 20, executables 10, printer
      20 and proof 10 give no difference. Reader 20 gives one of the known gaps, an operator in the place of a field. Servers 10 gives two differences,
      the seeds 1003 and 1009, where the server in the language ends an edit with `a shown text is not a definition` of
      [ShownText.gl](../../compiler/ShownText.gl). 84cadab gives the same two, so they are a fault of main and not of this part.
    - **The merge with the facts of a method,** on 2026-12-22, with main 87a3c8f. Main gave a method the statement `declares` and its checks at the
      safety level 2. These points of this part changed. They are proposals of the assistant:
      - A throw jumps over the end of a method that declares a fact, so the words of the active declarations of the machine kept a wrong value
        after a `catch`. Now a handler has 8 words. At the level 2, its last two keep these words at the start of the `try`, and the `catch` and the `finally`
        write them back. The levels 1 and 0 pay nothing.
      - The first form of the summary said that nothing is known about a method that names the exception of its `catch`, or that throws an object.
        Now a `catch` is a step of the local facts, `STEP_CATCH`: the exception can be or hold each object that the method reaches. So the
        facts stay known, and a method that only reads an exception reads only. A throw is no step, because it changes nothing.
      - A throw that leaves a method skips the check of what the method declares to change, as it skips its `provides`. So a method that changes a
        kept argument and then throws breaks its `reads_only`, and the run does not see it.
      - Main 114ce67 gave the variables of a loop the scope rule of Julia. Each block of a `try` is a scope too, so the checker uses the same rule for it: a
        name that a scope around assigns outside its own scopes is the variable of that scope.
      - **A fault that the work found, also on main:** an argument that gets a value of another type, such as `x = nothing` for `x::Int`, or `catch x`,
        crashed the run. The code gave the parameter the type of all values of the variable, and the caller gives the type of the signature. Now
        the checker keeps the two types apart, and the code converts the argument at the start of the method.
      - A request of an instance now gives back the variable of a `catch`, and keeps what it assigned before a throw.
      - `ExplanationTest` lost its 5 random faults here, as cut b of [the short tests](../done/the-tests-stay-short-and-github-does-the-heavy-work.md) says,
        which the owner chose on 2026-12-21. The file went over its 3,500 MB on this branch. The memory of one check did not grow: each question
        about the same program takes as much as on main. The questions start again when their region is over `2 * first size + 256 MB`. On
        main this came just before the last part of the file (2,573 MB, the limit was 2,458 MB), and here one part earlier, so the last part
        added its memory to the old region. The comparison `reports` makes the same faults.
      - **The frame pointers are gone,** on 2026-12-22, after the land of this part: the instructions of each program of the measures are the same as before the exceptions,
        such as 501,497 for a round of Fibonacci. Measure 5 is 21.4 ns and measure 6 is 2.3 ns.
      The fault of an uncaught value has the number 20 now, because main took 19. The seed in git is again the second seed of a chain of two clones.
    - **A limit until part 5.** The two machines of a traced run have handlers of their own, so a throw in a changed function finds no `try` of a function
      that did not change, and the report then says that the run ended with this exception. A throw that a `catch` takes jumps over the end of each traced call between them, so the report of a fault can name a
      wrong call in a test that catches an exception, or end with a signal, because the chain of the open calls then names frames that are gone. [fault-report.md](../../documentation/package/runtime/fault-report.md) names it.
- [x] **Part 2: each fault of Julia throws its exception,** as in the table above, also the faults that C functions of the machine find. The limits of Giulia end the
  run. The answer of a run that stopped names the type of the exception. *Done when* each fault that ends a run today has a test that compares the exception with stock Julia, with its type and its fields.
  - **The design of part 2, proposals of the assistant (2026-12-22):**
    - **The `catch` makes the exception, not the check.** A check gives the kind of its fault and its numbers to `stop`, as now. When a `try` waits, `stop` keeps
      them in the machine and jumps to its handler. The code there calls the machine entry `take_exception(table, types)`, which makes the value for a
      fault and gives the value of a `throw` as it is. `types` is a constant of the function with the numbers of the types that the machine needs. So only a function
      with a `try` uses these types, a run without a `catch` makes no value, and a check costs what it costs now.
    - **The array or the text of a `BoundsError`** is the second number of the fault, in place of the number of the elements, which the machine reads from it.
    - **A field that is not ready holds what the reason needs,** and the checker refuses to read it: `i` of `BoundsError` the index, `args` of `InexactError` the
      number, and `f` of `MethodError` the text of the call. The checker refuses the constructors of these three types too, because their values need these fields.
    - **The reason of an exception that a `rethrow()` or a `throw` gives on** comes from its type and its fields, with the function that writes the reason of the fault.
    - **`Base.CodePointError{UInt32}` and `Base.InvalidCharError{Char}`** have their whole text as their name, so no program can name them. Stock Julia does not export
      these two names either.
    - **What stock Julia 1.14 gives beyond the table above:** `func` of an `InexactError` is `:convert` when both types have the same number of bits, else `:trunc`, and for a
      float the name of the type, such as `:Int8`. An index of a text gives `i` as a number and an index of an array as a tuple. The `val` of a negative exponent is the
      exponent.
  - **Built on 2026-12-22.** What the work found:
    - **Each fault gives the type, the fields and the texts of stock Julia 1.14.** The language program has 32 faults, in a `catch`, without one and after a `rethrow()`, and
      each comparison with stock Julia now compares the type of the exception too. The print of an exception with a field that is not ready differs, as planned.
    - **A text from outside had no type.** The arguments of the command line and those of the tests lie outside of the region, and nothing wrote the number of their type before them. So
      `isa` and the print of such a text in a place of an open type read a wrong number, and a run could crash. This was also so on main. The build and the tests now give
      the numbers of the types to the run process, and `collect` keeps the code of these two types.
    - **No fault gives an `UndefKeywordError`.** The checker refuses each call that can reach a method without its keyword, also a call that selects its method when the program runs.
      So only a `throw` of the program gives this exception.
    - **The exponent of a float has a fault kind of its own,** 23, because it is a limit of Giulia, and the kind then says the exception. A thrown value of the kind 20 has the
      number of its type as the first number.
    - **The answers name the type in the field `exception`,** in both servers: `test`, `explain` with its `ended`, and `evaluate`. Proposals of the assistant: a limit and a broken
      declaration have no such field, and `giulia run` and an executable write only the reason.
    - **Two reasons changed.** The text of a symbol with a byte 0 no longer gives the place of the byte, because the `ArgumentError` of Julia does not hold it, and a `rethrow()` must
      give the same reason. A missing C function has the text of Julia, with the name of the function or of the library.
    - **The measures.** A throw that a `catch` 10 calls up takes needs 21.9 ns, and a `try` 1.9 ns. Of the 12 programs of `run-measures.jl` of the branch `measures`, five need
      0.5 to 4.5 % fewer instructions, `GrownArray` needs 1.3 % more and `Shapes` 1.8 % more, because a check of an index now names the array. An executable
      has one or two pages more, for the code that makes the exceptions.
    - **The search for free memory** can run while the machine makes an exception. A test runs all faults with a search and a move at each new value.
    - **A broken condition throws a `ConditionError`,** as the owner decided in question 3. Proposals of the assistant for its form:
      - The code of a `provides` gives the machine its result as a value of an open type. Before, it gave a record in the stack of the method, which is gone after the jump to
        the `catch`. The print of the reason reads the same value, so `print_value` is gone.
      - A third field, `condition`, holds the slot of the method and the place of the condition, for the reason of a `rethrow()`. The compiler refuses to read it and to make a
        `ConditionError`. The print, `objectid` and the report of a fault do not show it.
      - The tests give stock Julia the same type, with the text of the condition as its hidden field. So each comparison with stock Julia compares the type, `kind`, `value`, the
        print and the reason.
    - **The report of a fault in the server in Julia did not know the types of the compiler.** An exception as an argument of a changed call was an array for it, and the run process ended with a
      signal. This was so since part 1. It now takes their fields from the compiler.
- [x] **Part 3: a full stack throws a `StackOverflowError`.** *Done when* a test catches it and goes on, a full stack in a C function ends the run, and the store keeps no
  result of either test.
  - **Built on 2026-12-22.** What the work decided and found, all proposals of the assistant:
    - **The signal handler changes the registers of the signal and returns,** in place of a jump out of the handler. So the system gives the signal mask back itself, and the
      handler unblocks nothing. The processor then continues at the last handler, as after a `throw`.
    - **A function of the machine starts only with 128 KB of stack or more.** The section above says that a full stack in a C function ends the run. With this rule alone,
      a recursion that makes an array or a text can end its run, because the stack can become full in such a function. Now the code calls each function of the
      machine through an entry in assembler that uses no stack. Near the end of the stack, the entry throws the exception before the function starts. So "a full stack
      in a C function" stays only for a C library that needs more than the reserve, such as `regcomp` with 100,000 parentheses in the test.
    - **Rejected:** a page that opens for the functions of the machine and closes after them. The innermost `catch` left it open, and the next recursion then ended inside a C
      function.
    - **The exception is one value for the process,** outside of the region. So a throw needs no memory. A program can not see that two full stacks give the same value, but for
      `===`, which gives `true` for two values without fields in stock Julia too.
    - **The mark of a full stack** goes with the result of a test to both servers, as a tenth number of the answer of `run-tests`.
    - **A fault of the exceptions, also on main since part 1:** the call of `llvm.eh.sjlj.setjmp` had no attribute `returns_twice`. So LLVM could give one place of the frame to two
      values, and the body of a `try` in a loop changed a value that the code after the throw reads: the address of an array moved by 8 bytes at each exception. The run then
      crashed, or the exception held a wrong array. The random programs have no `try` yet, so no comparison found it. The test "the values of a function are the same after each
      throw" fails without the attribute.
    - **Stock Julia is no guide here.** It infers that an endless recursion throws nothing, because it does not count a full stack, and then it removes the `catch`. It also warns that a full
      stack can damage its state, and one run of the comparison ended the test process with the signal 11. So the tests of a full stack have fixed results and run no stock Julia.
      By hand, stock Julia 1.14 gives the same for a `catch` and a `finally` in each call of a recursion, and it throws the exception from `===` and `objectid` of a chain of
      1,000,000 values too.
    - **The tests.** 14 ways to a full stack, such as an array, a text, a power, a call that selects its method, a search and a C function, each three times in one run;
      `===` and `objectid` of a long chain; a `catch` and a `finally` in each call; the end of a run without a `catch` and after a `rethrow()`; and both servers.
    - **A cost that the work found, not of this part:** a search with a deep stack needs about 10 µs for each waiting call that holds an address in a new page, 0.4 s with 40,000 calls,
      because it goes through the values of the page from its start for each address. The search could write the starts of the values of such a page one time. Part 6
      measures it first.
    - **Measures 5 and 6 hold:** a throw that a `catch` 10 calls up takes needs 22.9 ns, and a `try` 2.5 ns. Before this part they were 21.9 ns and 1.9 ns. The attribute
      `returns_twice` keeps more values apart in the frame, and `throw` and `take_exception` have an entry now.
    - **The exact measures found two costs before the land,** and both are corrected. The slow path of `allocate_memory` had two calls, so the C compiler no longer put this function
      into `grow_array`, `make_text` and `copy_array`. The slow path is a function of its own now. And an entry had three instructions, with one jump to the function and one to the
      end. Now it has two: the comparison, and one conditional jump to the function. Before the corrections, the program `TextWork` had 5.0 % more instructions and the compiler
      2.1 %. After them, `TextWork` has 0.9 % more, and the compiler less than 0.5 %. The two instructions for each call of the machine stay: they are the price of the rule that such a
      function never stops in the middle.
    - **A limit until part 5:** a full stack ends a traced run also when a `try` waits. [fault-report.md](../../documentation/package/runtime/fault-report.md) names it.
- [x] **Part 4: the list of the calls that waited, on 2026-12-22.** The table beside each block, `catch_backtrace()`, and the list in the answer of a run that ended with an exception.
  *Done when* the list names the function and the expression of each call, in both servers.
  - **The merge with the closures, the operations of a struct, the tuples and the weak references, on 2026-12-23** (0f1e215d and 09f4f803):
    - The three entries of the machine for the lists come after the words of the measures, of the declared exceptions and of the tuples: 103 to 105. A throw first takes away the records of the calls that it leaves,
      and then writes its list. A `rethrow()` and the end of a `finally` take the records away too, and a test shows it.
    - The list names the call in a closure, in an operator of the program and in a function as a value, in both servers. A call that gives or takes a tuple has its place in the list too.
    - A request that ends with a function without a value gives the address 0, and the search for a `Base.Backtrace` in the value checks this.
    - **The exact measures after the merge:** 29 rows are worse, each inside the bounds of the owner (14 % for the code file of a store, 6 % for the compiler and `giulia`, 3 % for the
      others). The code file of a store has 12.5 % more bytes, the rows of the compiler and of `giulia` are at most 4.1 % worse, and all others at most 2.9 %.
    - **The files of two programs were 5.7 % larger first,** because the code of the small run process went over the end of a page by 209 bytes. One function writes each fault now, and
      one continues a kept list, and both are cold code for the C compiler. So the small run process has 138,680 bytes, 840 more than before this part, in place of 142,456.
    - **A fault of `main`, corrected here:** a `return`, `break` or `continue` out of a `try` made no boxes for the shared variables of its `finally` block, so the run crashed. `ClosureTest` has a test.
  - **What the probe found on 2026-12-22,** with [frame-table.jl](../../probe/frame-table.jl): 1,328 functions of the compiler, 193 of the language test and 20 of the
    measures.
    - **The stack pointer is enough.** LLVM writes the distance from the stack pointer to the return address for each instruction, with the attribute `uwtable`. All 18,123
      calls of the compiler have a fixed distance, and so has each other place, also at the start of a function. So the list needs no frame pointer.
    - **A `try` needs no frame pointer either.** LLVM keeps no value in a register across the `setjmp`, so the handler does not need the address of the frame. Without it,
      the code of the 19 functions with a `try` of the language test is 56 bytes smaller together, and the distance is fixed there too.
    - **The numbers of the calls do not change the machine code.** Each of the 1,541 blocks has the same bytes with them and without them. LLVM 20, 21 and 23 give the same
      result for the 193 functions.
    - **LLVM joins two calls that end in the same way,** such as the stops of two checks. Then 835 of 17,085 calls of the compiler, 4.9 %, have no expression. With the
      attribute `nomerge`, 3 calls have none, and the code is 2.1 % larger. The new code runs only at a fault.
    - **The cost of a compile is 4.0 % more instructions in LLVM,** 0.3 % for the distances and 3.7 % for the numbers. This needs an option of LLVM that turns a pass for
      debuggers off. With this pass it is 7.5 %.
    - **The table has 109 bytes for 1,000 bytes of code.**
    - **A call at the end of a function does not wait.** LLVM makes a jump of it, so the list has no line for its function. This is so for at least 762 places in the
      compiler.
  - **The design of part 4, proposals of the assistant (2026-12-22):**
    - **The table lies behind the code of its block in the code file.** It has a row for each call: its place, the distance, and its number. For each number it has the
      chain of the calls: the function, and the place of the call among the calls of the text of this function. The 8 bytes before a block give the size of its code, so the
      run process finds the table. The compile writes the table, because only LLVM knows both facts.
    - **The list does not depend on the copies of small functions.** LLVM keeps the chain of the calls of each instruction that it copies. The server reads the chains
      between the optimizer and the code generator, and gives each chain one number. So a call in a copied function has a line of its own, as it has with the copy limit 0.
    - **The expression comes late.** The table names a call only by its place among the calls of the function. When somebody reads a list, the server writes the text for
      LLVM of the function again and notes the node of each call. So the texts in the store do not change, and no test runs again because of this part.
    - **A throw always writes the list,** from its place to the frame of the handler. It keeps return addresses only, in memory of the machine and not in the region, so a
      throw still needs no memory of the program. A small table in the run process keeps the distance of each return address that a walk met, so that a deep recursion stays
      cheap. The goal is 3 ns for each call. The limit of measure 5 stays: at most 1 µs for 10 calls.
    - **The start of the list.** The entries of the functions of the machine that can throw keep the stack pointer of their caller, one more instruction for such a call. A
      full stack has it in the signal.
    - **A `finally` and a `catch` with `rethrow()` or `catch_backtrace()` keep their list** while their block runs, also when the block throws and catches something else.
      `rethrow()` and the end of a `finally` make this list longer. The lists lie on each other in the memory of the machine, and a `try` keeps the height at its start, two
      more instructions.
    - **The answers `test`, `explain` and `evaluate` give the list of a run that ended with an exception,** in a new field `calls`, the inner call first, each as the method
      and the expression. A list of more than 20 calls shows the first 15 and the last 5, and how many are between them.
    - **An executable has the tables only when its program contains `catch_backtrace()`.** An uncaught exception in it writes the reason alone, as now.
    - **Rejected: numbers only when somebody reads a list,** with a second compile of the function. It saves the 3.7 %, but it needs two ways to compile, and a program
      could never write its own list later.
    - **Rejected: no jump at the end of a function.** The list then has each function, but each such call costs more, and a chain of such calls fills the stack.
    - **The order of the work,** one commit for each step: the table beside each block in both servers; the walk and the list in the answers; `catch_backtrace()`, and the
      lists that a `finally` and a `rethrow()` keep.
  - [x] **Step 1: the table beside each block, in both servers, on 2026-12-22.** [machine-code.md](../../documentation/package/compiler/machine-code.md#the-table-of-the-calls)
    describes the result. What the work decided and found, all by the assistant:
    - **The numbers go to LLVM through its C interface, and not in the text.** The compiler marks each function that has expressions with the attribute `expressions`. The
      server gives each call a line before the optimizer, and after it the place of its chain. So a text has one form for both servers, and its key stays the text.
    - **The table has 95.7 bytes for 1,000 bytes of code,** and not 109. It names a chain at its call and has no row for an instruction that pops a register at the end of a
      function. The 18,418 call rows of the compiler have no call without a number.
    - **One implementation.** The Julia package includes `server/CodeBlock.gl` and `server/CallTable.gl`, so `src/CodeBlock.jl` is gone.
    - **A function must not have an `alloca` after its first call.** At the safety level 2, the check of a declared `writes` made its memory in the middle of the function, and
      LLVM took a frame pointer. The memory now stands in the start block, and a block with a frame pointer is an error of the server.
    - **The question `ASK_CALL_NODES` gives the expression of each call.** Its numbers are right for all 13,843 calls of the compiler. 1,109 of them have no
      expression: the first call of a function, which looks whether its test must stop.
    - **The form of the store** does not change in the server in the language, because an old block has another key. The store of the server in Julia has the version 7.
  - [x] **Step 2: the walk, and the list in the answers of both servers, on 2026-12-22.** [runtime.md](../../documentation/package/runtime/runtime.md#the-calls-that-waited)
    describes the result. What the work decided and found, all by the assistant:
    - **The form of the answer:** `"calls": [{"method": "check(Int)", "expression": "throw(Oops(x))"}, …]` after the reason, and `"more_calls": n` for the calls that the answer leaves out. A
      method has the same name as in `used`. A call in the code of a tree that the compiler made has no expression.
    - **A full stack has the list too.** A limit of the language, a broken declaration and the time limit have none, because they are no exceptions.
    - **The start of the walk costs one instruction for each call of a function of the machine,** because the entry keeps the stack pointer.
    - **A copy that calls itself stays a function of its own.** LLVM can not copy a recursion into its caller to the end, so the block has this function behind the main one. The first form of
      the table left it out, and then the list missed these calls. The table now has the rows of each function of the block.
    - **A chain has the inner copy first.** The first form had the outer one first, and the walk turned it around in an array for 8 copies. A chain of 9 small functions ended the process. Now the walk
      reads the chain in its order, and there is no limit. The test has 11 functions in one another.
    - **The list depends on the copies at one point.** The call at the end of a function is a jump, so the function is not in the list. When the function is a copy, it is there.
    - **A frame of more than 32 KB** changes the stack pointer page by page at its start, and the table says there that the distance is not known. A full stack at this place has no list.
    - **The check of the table against the machine code:** at each of the 18,149 calls of the compiler, the distance is an odd number of words, as the alignment of the stack needs, and the call has an
      expression or belongs to a helper.
    - **A fault of `explain`, also on main:** the expression of a call in a function with keywords ended the request with `the index 0 is outside`, because its slot has no definition. The branch
      `keyword-calls` found it too. Both branches have the same function `find_code_thing` for it.
  - [x] **Step 3: `catch_backtrace()`, and the lists that a `finally` and a `rethrow()` keep, on 2026-12-22.**
    [machine-code.md](../../documentation/package/compiler/machine-code.md#exceptions) and [language.md](../../documentation/package/compiler/language.md#the-exceptions-of-the-faults)
    describe the result. What the work decided and found, all by the assistant:
    - **A list has a fixed size, and not the size of its calls.** The design above has complete lists that lie on each other in the memory of the machine. But no reader sees more than the first 15
      calls and the last 5. So a list is a count and these 20 calls, 168 bytes, and the last 5 go around in their part. A `finally`, and a `catch` with `rethrow()` or `catch_backtrace()`, keep a
      copy in the frame of their function. So a `try` costs nothing for the list, no memory can become full, and no way out of a block must clean up. The reader sees the same.
    - **A list ends with the function that has the handler.** `rethrow()`, the end of a `finally` and `catch_backtrace()` add the calls that wait for this function, and not the function again.
    - **The entry `take_exception` did not change,** because the seed is code of the compiler before it. The machine has three new entries: the list of the last throw, `rethrow` and
      `make_backtrace`. The code copies the list without a call, so it needs no stack, also near the end of the stack.
    - **The type of the value is `Base.Backtrace`,** a struct that can change, with one hidden field: an array of the numbers of the calls. No program can name the type, the compiler refuses to read
      the field, and the print is `Base.Backtrace()`. Each call of `catch_backtrace()` gives a new object, as in Julia.
    - **The answer of `evaluate` has the field `calls` for such a value.** The design does not have this point. Without it, nobody can see what the value holds before `showerror` exists, and no test
      can check it.
    - **An executable has no tables yet.** The design gives them to a program with `catch_backtrace()`. But no function of the language reads the value now, so the tables would only make the file
      larger. **Open for the step of the library that brings `showerror`.** Until then, the value in an executable has no calls.
    - **Measure 5 did not measure 10 calls before.** Its function added 1 to its own result, and LLVM made a loop of it. The function now subtracts its result, so 10 frames wait. With the list, a
      throw that a `catch` 10 calls up takes needs 51 and 109 ns in two runs, and the limit is 1 µs. A `try` needs 2.3 ns, and its limit is 5 ns.
    - **The first run of the exact measures on 9ca69e3 had 38 rows that were worse than their record. Two corrections took away 17 of them.** The code for a traced run had a table that nobody reads, because
      the list in a report comes from the normal run: without it, a report of a failed test needs 0.1 to 0.3 % more instructions, and not 5.5 to 5.9 %. And each executable had the code that reads
      the tables, one page of 4,096 bytes: `open_program` of the code file of a store now names this code, so the linker leaves it out of an executable.
    - **The 21 other rows have two reasons.** LLVM works 4 % more in each compile, as measured in step 1: an edit needs 1.0 to 2.5 % more instructions, `evaluate` with a new expression 1.2 to 1.5 %, and
      the code file of a store with 10,000 small functions is 12.5 % larger. And the compiler has more source: `giulia` and the seed are 2.7 % larger, and the compiler compiles its own
      source with 4.5 % more instructions. For the fixed source of 2bb1785 it needs 0.3 % fewer than the record.
- [ ] **Part 5: the report of a fault compares exceptions.** After the JSON editor ([the order](a-call-selects-its-method-when-the-program-runs.md#what-goes-first-while-many-sessions-work)). *Done when* a random fault that throws in one of two runs gives a report that names the changed function or
  one that calls it, 100 of 100 times.
- [ ] **Part 6: the proof and the measures.** After the JSON editor ([the order](a-call-selects-its-method-when-the-program-runs.md#what-goes-first-while-many-sessions-work)). Random programs with `try`, `catch`, `finally` and `throw` in the comparisons with stock Julia, and measures 4, 5, 6 and 10.

**Open questions.** The owner answers them one at a time, before the part that needs the answer.

1. **Where the types of the exceptions come from** (part 1). The library of [plan A](the-language-gets-the-values-of-julia.md#7-the-library) is a branch of the store,
   and it comes in step 5 of plan A. A fault must throw its type in each program, also in a program without this branch.
   **The owner, 2026-12-20: "I agree, the compiler knows the exception types".** The compiler knows `Exception` and the exception types of Julia with their fields, as it
   knows `Symbol` and `DataType`. Each program has them, and a program can not change them, as `Core` in Julia. The library can add more types later as definitions.
2. **The fields that need later parts** (part 2).
   **The owner, 2026-12-22: "yes"** to this proposal: part 2 throws each exception now, with the type name of Julia and the fields that exist today. The checker
   refuses a read of a field that is not ready, such as `e.i` of a `BoundsError`, with a message that names the plan.
   The tuple of `BoundsError`, `InexactError` and `MethodError` comes with step 4 of the plan of the calls, and the function
   in `MethodError` with step 3 of that plan. `CodePointError{UInt32}` and `InvalidCharError{Char}` need type parameters, from step 4 of that plan.
3. **The text of a broken condition** (part 2). In Julia, the check of a condition is an `error` with a text that names the method and the condition. The code of
   Giulia holds no name, so the run process can not write this text now.
   **The owner, 2026-12-22: "yes"** to this proposal: a broken `requires` or `provides` throws a `ConditionError` with the fields `kind`, `:requires` or `:provides`, which says
   who is wrong, and `value`, what the method gave. A broken `declares` still ends the run: it is a wrong fact about the program, and no end that a program can expect. The text
   comes later with `showerror(io, exception)`, when the language has its own print
   ([plan A](the-language-gets-the-values-of-julia.md)). **Rejected:** an `ErrorException` with the text. The run process then needs a table with the names, and a rename must
   run each test again that can read such a text.
   **The record of the names:** a text with names makes a kept result of a test depend on names, also the print of a struct in the program. One solution serves both: the record of a test holds each name that a print gave,
   in [the design of the print](the-language-gets-the-values-of-julia.md#print), part 4.4 of plan A.
4. **The value of `catch_backtrace()`** (part 4). In Julia, it is a vector of machine addresses, which differ from run to run. The editor calls it at 32 places. Each one
   passes the value on, and 31 of them stand in the text of a `catch` block. Only `showerror`, `CapturedException` and the log make a text from it, and Giulia does not have
   them yet. Proposal of the assistant: the value is closed. A program can keep it, pass it on and print it, and nothing else. It holds the function and the call of each
   entry, and no address, so each run gives the same value. The call is only allowed in the text of a `catch`, as `rethrow()`. The text comes with `showerror`, in the
   library.
   **The owner, 2026-12-22: "yes, the closed value, build part 4".**

## 18. The design of step 4

Written on 2026-12-22, before the code. It follows sections 6, 8 and 9. **The owner decided two points on 2026-12-22:**

| | Decision | The words of the owner |
|---|---|---|
| 1 | A loop can remove entries from its dictionary or set. After a new key, the next step of the loop throws an exception. | "yes, removes are allowed, a new key throws an exception" |
| 2 | A struct with its own `==` and without its own `hash` can not be a key. | "yes, a struct with its own == needs its own hash" |

All other points are proposals of the assistant, which the owner approved with the design on the same day.

**The weak references are a part of this step.** Step 2 left them and `@noinline` for later, and no step had them. What they waited for is on `main`, and the cells of the editor need them for the list of
their readers. So they are part 1, and they wait for nothing.

### What the editor uses in its text

A count in the text of its 934 source files on 2026-12-22, without comments and docstrings. It searches for patterns in the text, so the numbers are not exact.

| Form | In the editor | In its cells |
|---|---|---|
| `Dict` / `IdDict` / `Set` / `IdSet` | 732 / 208 / 235 / 25 | 0 / 0 / 0 / 1 |
| `haskey` / `keys` / `get!` / `delete!` / `values` | 243 / 85 / 83 / 73 / 51 | 0 / 0 / 1 / 0 / 0 |
| `a => b` | 3,629 | 2, both in a `with` |
| a loop with two variables, `for (a, b) in items` | 797 | 0 |
| the definition of a scoped value / a call of `with` | 14 / 14 | 2 / 2 |
| `WeakRef` / `WeakKeyDict` | 10 / 2 | 6 / 0 |
| an own `hash` / an own `iterate` | 23 / 19 | 0 / 0 |

**The cells need few of these:** weak references, scoped values, and one `IdSet`.

### Weak references

- **`WeakRef` is a type that the compiler knows,** with one field `value::Any` that can change. The search for free memory does not follow this field. After the marks, it writes `nothing` into the field when
  nothing else holds the value, and the new address when the value moved.
- **A number behind a `WeakRef` can also go,** because an open place holds it in memory of its own, which nothing else holds. As in Julia, a weak reference is useful only for a value that can change.
- **A search that makes a `WeakRef` empty in a test** sets a sign in the run process, and the store does not keep the result of this test. A test with a full stack has this rule already.
- **`@noinline function f() … end`** is a part of the content of the method. The code of `f` is then never copied into a caller
  ([decision 18](../../documentation/design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)).

### Scoped values

```julia
const DEPTH = ScopedValue(0)                        # the type is `Int`
const LOG = ScopedValue{Union{Log,Nothing}}(nothing)

with(DEPTH => DEPTH[] + 1, LOG => Log()) do
    print_tree(tree)
end
```

- **The first value is written in the text:** a number, `true`, `false`, a text or `nothing`, as for each other constant. `ScopedValue(Int[])` is refused. All runs of a process would share this array, and a test could
  then depend on what ran before it. The 14 scoped values of the editor start with `nothing`, `true` or `false`.
- **A list for one task,** which the editor keeps in the storage of the task in two places, becomes a scoped value with the first value `nothing`. The outermost call sets it: `with(STACK => Cell[]) do … end`.
- **A scoped value is a definition and not a value.** A program writes its name only in `DEPTH[]` and in a `with`, and the message for each other place says so. So the compiler knows from the text which ones a method can
  read. The editor uses no other form.
- **`with` is known by the compiler, and its pairs are written in the call.** So it needs no `Pair` and no type parameters. The compiler checks each value against the type of its scoped value.
- **In memory,** each task has a table with one pointer for each scoped value, in the form of an open type. The place is empty until a `with` sets it, and a read of an empty place gives the first value of the
  definition. So an edit of the first value also reaches a program that runs. The process gives a scoped value its number in the table when it first loads code that names it.
- **The end of a `with`** writes the old pointers back, also when an exception leaves it. It is a `finally` of section 17.
- **The record of a test** holds the slot of each scoped value that it read. The content of this slot is the type and the first value.
- **The facts of a method:** a read of a scoped value makes the fact "the same result each time" a no, because the result depends on more than the arguments. A `with` changes nothing outside of its call, so it changes no other fact.

**How it is built.** Written on 2026-12-23, before the code. These points are proposals of the assistant, inside of the approved design. They become decision 159.

- **The first value is a method that the compiler makes:** the slot `first DEPTH()`, with the first value as its result. So the record of a test, the edit of a first value in a running program and the traced
  run need nothing new. No code holds a copy of it, so an edit of the first value compiles only this method, and a test whose `with` always sets the value does not run again. The read of a first value takes 0.9 ns
  in this form, and nothing that can be measured with a copy.
- **The errors of the definition** are in the layout of the scoped value, as those of a struct are: a type that the program does not have, and a first value of another type. The stock language changes the first value
  into the written type, as in `ScopedValue{Float64}(1)`. Here this is an error.
- **`=>` stays a sign of the text.** The reader takes it only in a `with`. Part 3 makes it a value.
- **A `with` has one pair or more,** and names each scoped value one time.
- **The run process** has a list with one address for each slot, and a scoped value has the place of its slot `first DEPTH()`. So it needs no numbers of its own. The list is mapped without memory behind it, and only the
  pages of the slots of scoped values use memory. A second list has the changes: the slot, the address from before, and the place of the `with` in the stack.
- **A change of the approved design: the end of a `with` is no `finally`.** A `with` writes the old pointers back at its end. A throw takes back each change whose place in the stack is below the stack pointer of the
  handler, as for the records of the measures, so a handler notes nothing. A `finally` needs a handler of its own for each `with`, it makes each variable around it volatile, and its function has no copies. The result for a program is the same.
- **`with` and `ScopedValue` are names of the language,** as `hasmethod` is. A variable can have the name `with`, and a function of the program can not.

### Loops, pairs and `hash`

~~These functions are ordinary code. The branch `library` of section 7 of [plan A](the-language-gets-the-values-of-julia.md#7-the-library) starts with them.~~ **Changed on 2026-12-24 by the owner:** `hash` and `isequal` are
functions of the language, with the mechanism of `==`. A probe showed that ordinary code can not know whether a struct in an array has its own `==`. Part 3 below has the reasons and what was built.

- **`for item in items`** calls `iterate(items)` and `iterate(items, state)`, as in Julia, when `items` is no array, no range, no text and no tuple. Plan A had this in its step 4. It comes here, because no program can walk over a
  dictionary without it. `enumerate`, `zip` and `pairs` stay in plan A, in part 4.3 of [its step 4](the-language-gets-the-values-of-julia.md#the-parts-of-steps-4-and-5).
- **`Pair{A,B}`** is a struct with the fields `first` and `second`, and `a => b` is a call of a function. No plan named it before.
- **`hash(x, h::UInt)`** has a method for each kind of value of the language, and a program adds methods for its structs. `hash(x)` calls it with a fixed number.

  | The value | Where its hash comes from |
  |---|---|
  | a number | its value, so `1`, `1.0` and `true` have one hash, because `isequal` says that they are equal |
  | a text, a symbol, a character | its characters |
  | an array, a tuple, a pair | all its elements in their order |
  | a dictionary, a set | all its entries, without their order, as its `==` |
  | a struct with the `==` of the language | `objectid`: from the contents, or for a struct that can change, the number of the run |
  | a type, a function | the number of its slot, so it is the same in each process of one store |

**A key needs a `hash` that agrees with its `==`** (decision 2):

```julia
struct Name
    text::String
end

Base.:(==)(a::Name, b::Name) = lowercase(a.text) == lowercase(b.text)

prices = Dict(Name("Pear") => 3)                    # Julia then does not find Name("pear"). Giulia throws an exception here.
```

- **The rule:** the language gives a struct its `hash` only when it also gives it its `==` and its `isequal`. An own method for an abstract type above the struct counts too.
- **No method fits then,** so nothing new is necessary. When the compiler knows the type of the key, the edit shows the warning of
  [decision 1 of section 19 of plan B](a-call-selects-its-method-when-the-program-runs.md#19-the-design-of-step-4) at the call. When only the run knows it, the first use of the key throws a
  `MethodError` for `hash`.
- **The answer "this struct has its own `==`" has a key in the store,** as each other question. So a new `==` for `Name` repeats the tests that used a `Name` as a key.
- **The editor needs two more methods,** at least: a `hash` for `RegionReferenceStep`, and one for the abstract type `ReferenceStep`. Both have their own `==`.

### Dictionaries

- **`Dict{K,V}` and `IdDict{K,V}`** have the form of section 9. `Set{T}` and `IdSet{T}` hold only the keys and their index, and no dictionary ([changed on 2026-12-24](#idset-comes-first)). The abstract types are `AbstractDict{K,V}` and `AbstractSet{T}`.
- **Each entry keeps its hash.** So a larger table calls no function of the program.
- **An exception in an own `hash` or `==`** leaves the dictionary as it was, because the dictionary first looks for the key and then changes.
- **`get!(make, dictionary, key)`** looks for the key again after the call of `make`, because `make` can change the dictionary.
- **A key that changes after the program put it in** is lost for a look-up, as in Julia. A loop still shows it. This is a limit, and nothing reports it.

**A loop that changes its dictionary** (decision 1):

```julia
for (name, count) in stock
    count == 0 && delete!(stock, name)              # allowed
    stock["old " * name] = count                    # the next step of the loop throws an exception
end
```

- **A remove moves no entry.** Only a new key can close the gaps or make the list larger. So a loop with removes sees each entry that stays one time.
- **The dictionary counts its new keys,** and the state of a loop holds the place and this count. Each step compares the two counts. So the exception comes with two entries too, and not only when the list moves.
- **A new value for a key that exists** is no new key. After a `break` or a `return`, no step follows, so no exception comes.
- **Stock Julia** gives no exception here: the loop can skip an entry or see one two times. The five loops of the editor that a look found make a list of the keys first, so they do not change.

**Rejected:** an exception also for a remove, as in Python. This would stop programs that work in Julia. **Rejected:** a loop that also sees the new entries, as a loop over an array does. The entries can move in memory, so the
place of the loop would need a correction at each move.

**The first functions:** `haskey`, `get`, `get!`, `delete!`, `pop!`, `empty!`, `keys`, `values`, `length`, `isempty`, `in`, `push!`, `merge`, `merge!`, `filter`, `filter!`, `union`, `union!`, `setdiff`, `intersect`, `issubset`,
`copy`, `==`, and the brackets. `Dict(name => length(name) for name in names)` waits for the lists from a rule, step 4 of plan A.

### `IdSet` comes first

> **Status (2026-12-24):** the owner asked for this design and approved it on the same day. The points are proposals of the assistant, which the owner approved with it. After the second run of the probe,
> the owner also approved the index without a type parameter in place of a table with one, and its limit of the time.
>
> **Built on 2026-12-25** on the branch `identity-set-library`, as the owner ordered on 2026-12-24, before part 3 of the type parameters was on `main`. [Part 4.1](#the-parts-of-step-4) says what is open.

**The problem.** The next goal is that the tests of the cells of the editor run in Giulia ([the roadmap](../../documentation/requirement/delivery-roadmap.md)). They need `IdSet`, a set that asks "is it the
same object?" with `===`. The cells use it at one place, when a cell has more than 32 dependencies:

```julia
seen = IdSet{AbstractCell}()
for dependency in dependencies
    dependency.cell in seen && continue               # the same cell stands in the list two times
    push!(seen, dependency.cell)
end
```

`IdSet` is in part 4 with `Dict`, `IdDict` and `Set`. This part is large, and it waits for `Pair`. **Can `IdSet` come first and alone, in a form that the three others keep?**

**The answer: yes, as plain code of the library, with no change of the compiler.** It needs `===`, `objectid` and own methods of `push!` and `in`, which exist. For the cells, it also needs part 3 of
[the type parameters](a-call-selects-its-method-when-the-program-runs.md#the-parts-of-step-4), as the probe below shows.

**The index** is the one form that all four share. It is the form of section 9 without the keys and the values, so it has no type parameter:

```julia
mutable struct KeyIndex
    hashes::Vector{UInt32}          # the hash of each key, in the order of the keys; 0 says that the key was removed
    places::Vector{UInt32}          # for a hash, the number of its key; 0 says that the place is empty
    count::Int                      # the keys that are there
    added::Int                      # the new keys since the start, for the exception of a loop (decision 1 above)
end

mutable struct IdSet{T} <: AbstractSet{T}
    keys::Vector{T}                 # in the order in which the program put them in
    index::KeyIndex
end

# in `in` and in `push!`, with the hash of the key:
place = find_place(set.index, hash, 0)              # the first place with this hash, or 0
while place != 0
    set.keys[Int(set.index.places[place])] === key && return true
    place = find_place(set.index, hash, place)      # goes on behind the last place
end
```

| Type | What it holds | How it finds a key |
|---|---|---|
| `IdSet{T}` | a `Vector{T}` with the keys, and an index | `objectid` and `===` |
| `Set{T}` | the same | `hash` and `isequal` |
| `IdDict{K,V}` | a `Vector{K}` with the keys, a `Vector{V}` with the values in the same order, and an index | `objectid` and `===` |
| `Dict{K,V}` | the same | `hash` and `isequal` |

- **The search in the index has only exact types,** also when only the run knows the type of the key. Then only the comparison of two keys has open types.
- **The loop over the keys with one hash stands in the text of `in` and `push!`,** because one more call with an open key costs about 18 ns.
- **The search goes on from its last place.** A search that starts again for each key with the same hash costs the same for `IdSet`. But a program can write a bad own `hash` for a `Dict`, and then it needs about n²/2 steps for n keys with one hash.
- **No key has the hash 0,** because 0 marks a removed key. The hash has 31 bits of the number of the key, and the highest of its 32 bits is always 1. This holds for `objectid` and for an own `hash`.
- **Part 4.2 adds to the index:** the remove, the function that closes the gaps, and the loop. A growth in part 4.1 moves no key. The session of part 4.2 decides the form of each one, and it named these points:
  - The function that closes the gaps moves the hashes and gives the old number of each key that stays. One function then moves the keys and the values by these numbers.
  - A comparison asks `===` first and then `isequal`, as in Julia.
  - An own `isequal` can throw or change the same dictionary. So `push!` changes nothing before the search ends, and a method reads `index.places` again after each comparison.
  - A test with 2,000 keys and a constant own `hash` has a limit of the time.

**The points:**

| Point | Proposal | Rejected |
|---|---|---|
| The set and the dictionary | A set has no values. The first design of the dictionaries said that a set holds a dictionary whose values are `nothing`. | A set that holds a dictionary. `IdSet` then needs `IdDict` first, and that is most of part 4. The `IdSet` of Julia holds no dictionary either. |
| The shared form | An index without a type parameter. Its code is made one time and not for each type of the keys. | A table with a type parameter that holds the keys too. It was the first form. With open keys, each step of its search has open types, and it needs about 4 times the time of Julia. |
| The order | The order in which the program put the keys in, as decision 9 says for the others. The `IdSet` of Julia 1.14 has this order too, so the tests compare it directly. | |
| The growth | 8 places at first, and two times the places when two thirds are full. The hashes stay, so a growth asks no `objectid` again. | |
| `==` of two sets | It is in this part: two sets with the same keys are equal, as in Julia. | Without it, `==` compares two sets as objects and gives `false`, where Julia gives `true`. No message says so. |
| A key of another type | `push!(IdSet{Float64}(), 1)` throws an exception and leaves the set as it was. Julia 1.14 throws a `TypeError`. | A change of the number to `1.0`, as an array does. The key would then not be `===` to the value of the program. |
| The type of the key in a method | `Base.in(key::S, set::IdSet{T}) where {T, S}`. A key of an exact type then has exact code. | `Base.in(key, set::IdSet{T}) where {T}`. The code sees each key as an `Any`, also an `Int`. In the probe, each search for a key then waited for part 3 of the type parameters. |

**What this part has:** `IdSet{T}()`, `push!(set, key)`, `key in set`, `length`, `isempty` and `==`. **What stays in part 4:** `delete!`, `pop!`, `empty!`, the loop over a set, `IdSet()`,
`IdSet{T}(items)`, `union!`, `copy`, `hash` of a set and the print. The probe asked for each of them: until then, each one is an error at the edit and never another result, but for the print, which shows the fields of the set. The one of Julia does this too.

**What `objectid` gives for each kind of key** ([decision 98](../../documentation/design/architecture-decisions.md#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask)):

| The key | Its number | So in a set |
|---|---|---|
| a struct that can change, an array | the next number of the run, at the first ask; it stays when a search moves the object | each object is a key of its own |
| a number, a text, a struct that can not change | a mix of its contents and its type | two values with the same contents are one key, and `1` and `1.0` are two |

After 2^31 objects, the numbers start again. This does no harm, because the set also compares with `===`.

**What the probe showed.** [identity-set.jl](../../probe/identity-set.jl) has 14 tests. The `IdSet` of Julia passes each one but the control, which must fail. The probe ran on a6d062ec, and on 0f91af28 of the branch
`general-codes`, which has the most of part 3 of the type parameters. That branch has no operator `in` and no own `iterate` yet. So `item in set` was the call of a plain function there, and the test with a loop did not run.

| | An index, as above | A table with type parameters | A table with keys of the type `Any` |
|---|---|---|---|
| exact keys: numbers, texts, both kinds of structs, 10,000 objects with searches of the memory between | pass | pass | pass |
| keys of an abstract type, as in the cells, without part 3 | not tried | refused | pass |
| the same with part 3 | pass | pass | pass |
| a key of another type; two equal sets | pass | pass | **wrong** |
| one `push!` or `in` with exact keys; Julia needs 27 to 33 ns | 9 to 13 ns | 5 to 17 ns | 39 to 54 ns |
| the same with keys of an abstract type; Julia needs 30 to 36 ns | 68 to 72 ns | **132 to 144 ns** | 50 to 58 ns |

The times come from six runs at a load average of 10 to 16, and those of the index from the last two. One run gave 57 ns for Julia, and the table leaves this number out.

- **The cells wait for part 3 in any case.** They also need a field with the type `Type{T}`, which is part 4 of the type parameters. So `IdSet` makes them wait for nothing new.
- **If part 3 comes late,** the table with keys of the type `Any` can run the cells before it. It gives up the check of the type of a key, and `==` with it, and `Dict` can not keep it. So this plan does not take it, unless the owner says that the cells
  can not wait.

**Limits:**

- **A method that uses a set of objects can not declare `same_result`,** because `objectid` of an object can give another number each time. The result of the set does not depend on the number, but the compiler does not know this.
- **A remove needs one more thing from the language.** An array has no way to empty one element. A removed key, and a removed value of a `Dict`, stays alive until the index closes its gaps. Part 4.2 keeps this limit.
- **The probe has no two keys with the same hash.** The numbers of objects count up from 1, so their hashes differ. The test of part 4.1 looks for such keys: among 200,000 whole numbers, it can expect about 9 pairs.

### The size of a program that makes no dictionary

**The answer: [the smaller executables](an-executable-has-only-the-methods-that-its-values-can-reach.md) solve this question.** Their builder leaves out each method that no value of the program can reach. Measured on 2026-12-25 on the branch `dictionaries` with this builder, against
`main` (26a20f31f) without the dictionaries, with the library in both. The builder is the one that keeps the text of a wrong index (b9be9e030):

| The program | `main` | With the dictionaries and the new builder | A repeated build |
|---|---|---|---|
| exact types only | 296,024 | 296,024 | the same |
| a `print` of a value of an open type | 341,793 | 331,745 | 43 → 38 ms |
| `push!`, `length` and `==` with values of an open type | 310,497 | 305,697 | 21 → 18 ms |
| 40 random programs, the mean | 433,180 (324 functions) | 419,345 (292 functions) | 5 of them: 125 → 94 ms |
| the compiler as a program | 3,071,649 | 3,059,617 | 561 → 487 ms |

The outputs of the 480 runs of the random programs are equal. Four of the 40 files are larger, by at most 0.8 %. The cause is not measured; the descriptions of the new types alone have 3,520 bytes. The times are those of the builder before b9be9e030, against `main` 5d3e31b6d. Against a build without a library, the two programs with an open type have 3,520 bytes more, and the program with exact types has 0 more. The goal of the plan of the smaller executables is at most 4,096.
The times show only a direction: the time of the compiler without a library, an equal build, was 533 ms in one run and 481 ms in the other.

**The state before this builder,** measured on 2026-12-25 on the branch `dictionaries`. An executable took each method that one of its calls can reach. A call with a value of an open type reaches each method that takes such a value, also when the program never makes one. So the sets and the
dictionaries come into programs that do not use them. The numbers are the bytes of the machine code of all functions that a small program reaches:

| What the program does with a value of an open type | Without sets | With `IdSet` of part 4.1 | With all of part 4.2 |
|---|---|---|---|
| nothing: all types are exact | 2,291 | 2,291 | 2,291 |
| a loop over it | 3,568 | 3,568 | 3,568 |
| `string(value)` | 30,240 | 30,240 | 58,156 |
| `length`, `isempty`, `in`, `push!` and `==` | 8,094 | 15,465 | 49,563 |
| `value[index]` and `value[index] = item` | 4,624 | 4,624 | 45,959 |
| `hash`, `copy` and `pop!` | 6,153 | 6,673 | 40,251 |

The whole files of three programs, in bytes, as `giulia build` writes them. The number of the functions is in parentheses:

| The program | Without a library | With the library before part 4.2 | With all of part 4.2 | Growth by part 4.2 |
|---|---|---|---|---|
| the towers of Hanoi, exact types only | 283,736 | 283,736 | 287,832 | 1 %, one page |
| a `print` of a value of an open type | 319,777 (84) | 329,185 (123) | 370,145 (262) | 12 % |
| `push!`, `length` and `==` with values of an open type | 293,985 (38) | 302,305 (69) | 412,001 (399) | 36 % |

With `--small`, the three files have 250,968, 337,377 and 379,233 bytes with all of part 4.2, and 250,968, 296,417 and 269,537 bytes before it. So the growth is the same in bytes, 41 to 110 kB. The machine code of a program with exact types only does not change. Its file has one page of
4,096 bytes more without `--small`, because the new hash of a text adds less than 100 bytes to the run process and passes the end of a page.

**Which open calls reach which methods:**

| The call | What it reaches |
|---|---|
| `print`, `string`, `repr`, `show` | `show` of `Pair`, `Dict`, `IdDict`, `Set`, `IdSet`, `KeySet` and `ValueIterator`, and with them the test for a cycle |
| `length`, `isempty`, `in` | the methods of the sets, of the dictionaries, of `KeySet` and of `ValueIterator`; `in` also takes `hash` and `isequal` of each key |
| `value[index]` | `getindex` of a dictionary, with the search and `KeyError` |
| `value[index] = item`, `push!` | the change of a key and of a value to its type, the search, the growth and the gaps |
| `==`, `isequal`, `hash` | those of a pair, of a set and of a dictionary, which call each other for the entries |
| `copy`, `pop!` | those of the sets and the dictionaries |

**The way out holds for all own methods, not only for these:** the builder of an executable leaves out a method when the program makes no value of a type that the method takes. The plan of the smaller executables has the exact rules. The builder can know that a program makes no
value of a type `T`, because a value of a struct comes only from these places:

- a `new`, or a call of the default constructor, in a method that the program reaches. For the sets and the dictionaries, these are the inner constructors;
- a request to an executable whose argument is a text with a value, such as `Dict{String,Int}(…)`. The arguments of `main` have no such text;
- a store or a file from which the program reads values of the language. An executable has none;
- a library of C that gives an address, which the program loads as a `T`.

So the search is a loop with two lists: the methods that the program reaches, and the structs that these methods make. A method with an argument of the type `T` counts when the call is reached **and** a type below `T` is in the second list. Each new struct can bring new methods, and
the loop ends when both lists stay. The code of an open call must then have an answer for a method that the builder left out. No value can reach it, so the end of the run is right there. **The run in a server does not change,** because an edit can make a value of each type.

### A loop over a value about which the text says nothing

**An open design question, with no decision.** A `for` over a value with the type `Any`, or with a type parameter without a limit, takes an array, a range, a text, a tuple and a pair. For a value with an own `iterate`, the run ends:

```julia
function count_items(items)::Int
    count = 0
    for item in items                               # ends the run for a Dict: "not in the language yet"
        count = count + 1
    end
    return count
end
```

- **What works today:** `items::AbstractDict`, `items::D` with `D<:AbstractDict`, and a test such as `items isa AbstractDict` before the loop. The functions of the library take a set, a dictionary and an array with a method for each one, and they need no such loop.
- **What the general form costs:** each loop over an open value then can call an own `iterate`. So the compiler can not know that the loop ends, and a method with `declares(ends)` that has such a loop is refused. Its type of the item stays `Any`. And each such loop reaches all own
  methods of `iterate` in an executable, as the table above shows for the other functions.
- **The proposal of the assistant:** leave it as it is until the port of the editor needs it, and decide it with the question of the size above.

### The parts of step 4

The number of the parts is fixed. Each one ends with its tests green, the documents up to date, and one commit or more.

- [x] **Part 1: weak references and `@noinline`.** *Done when* a program that drops its values and calls `GC.gc()` gives the result of stock Julia, also when each page moves at each search; the store keeps no result of a test
  whose search made a `WeakRef` empty; and a method with `@noinline` is in no caller. *Needs* nothing that is open.
  - **Built on 2026-12-22.** What the work decided and found, all proposals of the assistant:
    - **`WeakRef` has a description of its own,** with a kind of its own, the place of its field and the type number of `Nothing`. The search marks a `WeakRef` as each value, does not follow
      its field, and notes its page. After the marks it reads only the pages with such a note, and writes `nothing` where the value has no mark.
    - **`@noinline` is a node of its own,** with a kind of its own, as the last part of the node of the method. So it is a part of the content of the method, and the edit that adds it compiles the callers again and not the method.
      It stands only before `function name(…) … end`, at the top level or in a struct. The short form, a call and a closure get a message, also where Julia accepts them.
    - **`pop!` kept the value alive.** The search reads the whole room of an array and not only the elements up to its length, so a value that `pop!` took stayed in its old place. Stock Julia clears this place, and
      now the machine code clears it too, when the element holds an address. An array of numbers has no new instruction.
    - **A value goes after the last use of its variable, and not at the end of its function,** in Julia and in Giulia. So a program that keeps a value must use it after the search. The tests do this. The searches
      of the tests also start earlier than those of Julia, so a program can compare an empty reference only after `GC.gc()`.
    - **The value behind a `WeakRef` in a shared page does not move,** because the correction would write into the page. The rule of section 16 for the other addresses is the same.
    - **The store keeps no result** when a search of the test made a `WeakRef` empty. The sign goes with the answer of `run-tests`, and both servers read it.
    - **The report of a broken condition skips the value of a `WeakRef`.** The number that says whether a value changed follows it only for an argument that a `declares` names. So a search in a method that declares
      `reads_only` gives no false report.
    - **A read of the value makes the fact "the same result each time" a no,** because the place of a search in the run decides what the read gives. The facts of a method came to `main` during this
      part. The step has a kind of its own, `STEP_RUN_READ`, and the read of a scoped value can use it too. At the safety level 2, the run ends at such a read in a method that declares `same_result`, and the
      reason names the read as Julia does: `getproperty(WeakRef, :value)`. Stock Julia has the same check from `read_value` of `ConditionChecks.jl`. A method that reads no `WeakRef` has no new instruction.
    - **Refused, with a message:** `WeakRef()` without a value, and `==` of two `WeakRef`. `===`, `objectid`, `typeof`, `isa` and the print give what stock Julia gives.
    - **The tests.** Lists, rings, kinds of values, changes of the field and random graphs of 400 values, against stock Julia, with a search at each place. Four rules were broken by hand in the C code, one at a time:
      the number of the content, the search that empties, the sign for the store, and the correction. The tests found each of them. A fifth rule, the one for a shared page, breaks no result. It costs memory,
      976 kB with it and 4,268 kB without it, and a test has a limit of 2,048 kB.
    - **A limit that the random graphs found:** the start of the memory of a value is also the end of the value before it, and the end of a value counts. So a variable can keep the dead value right before its own.
      With a search at each new value, this occurred in 2 of 428 graphs, and with the settings of the tests in none of 400. [memory.md](../../documentation/package/runtime/memory.md) names it.
- [x] **Part 2: scoped values.** *Done when* random programs with nested `with`s, exceptions and closures give the result of stock Julia, an edit of a first value repeats only the tests that read it, both servers give the same answers,
  and measure 7 holds. *Needs* part 2 of [the closures](a-call-selects-its-method-when-the-program-runs.md#the-parts).
  - **Built on 2026-12-23,** as "How it is built" of section 18 says, with [decision 159](../../documentation/design/architecture-decisions.md#159-a-scoped-value-has-its-first-value-in-a-method-and-the-run-takes-back-what-a-with-set).
    What the work found:
    - **A copy of the first value in the code of a reader was the first form, and it broke "repeats only the tests that read it".** A test whose `with` always sets the value ran again, because the code of its
      reader changed. Now no code holds a copy. This costs about 0.6 ns for each read of a first value.
    - **Measure 7 holds:** a read in a `with` takes 0.24 to 0.66 ns, a read of the first value 0.85 to 1.19 ns, and a `with` with one value about 6 ns. Stock Julia needs about 18 to 22 ns, 7 ns and 16 to 22 ns
      ([scoped-value-measures.jl](../../probe/scoped-value-measures.jl)).
    - **What it costs the compiler:** 23 functions and 1.1 % of the seed. The same source needs 0.3 % more instructions, the source of the compiler 1.9 %, and three small executables are one page larger.
    - **The comparison `scopes`** has random programs with nested `with`s, exceptions and closures, at two safety levels, with a frequent and a rare search.
      134 rounds with 2,680 programs and 8,040 calls gave no difference from stock Julia. The random edits of the comparison `questions` have scoped values too.
    - **Five lines of the run process were broken by hand,** one at a time: the list goes back at a handler, at the end of a run in an instance, before the next run of an instance without a backup, and by each
      pair of a `with`, and the search marks the value of each `with` that waits. The two test files find each one. The first memory test did not find the last one, because the closure of the `with` still held the
      value, so the test makes the value in a function of its own.
    - **The list has room for the 2^24 slots that a program can have,** so it never moves, and a program in a file has now the limit that an instance had before. A list that grows needs more code
      in the small run process, and then more executables pass the end of a page of 4,096 bytes. With the fixed room, 7 of the 10 programs of the measures keep their size, and 3 are one page larger.
    - **The report of a fault** compares the values that a `with` gave, so it names the method whose `with` changed. An edit of a first value is named as the call `first DEPTH()`.
    - **A program that runs, an instance and an executable** need no rule of their own. A program takes an edit of a first value and of its type between two steps.
    - **A fact of a method:** the array or the struct of a scoped value can also be an argument of the method, and the compiler does not know whether it is. So the fact "reads only" of a method that changes such a
      value is unknown, and a method can still declare it.
- [x] **Part 3: `iterate`, `Pair`, `hash` and `isequal`.** *Done when* each rule of "Loops, pairs and `hash`" has a test, and equal values have equal hashes for 10,000 random pairs of values. *Needs* part 3 of
  [the type parameters](a-call-selects-its-method-when-the-program-runs.md#the-parts-of-step-4), the plain tuples, which are part 6.1 of step 2 of [plan A](the-language-gets-the-values-of-julia.md), and the own methods of
  `==`, which are step 2 of [the operations](an-operation-is-a-call-of-a-function.md).
  - [x] **`hash` and `isequal`,** built on 2026-12-24 as [decision 190](../../documentation/design/architecture-decisions.md#190-hash-and-isequal-are-functions-of-the-language-and-a-struct-with-its-own-equality-has-no-hash)
    says. What the work decided and found, all proposals of the assistant where the decision does not name the owner:
    - **The probe that changed the plan:** `hash` and `isequal` as plain code of the library agreed with Julia for 2,401 pairs of values. But they gave a struct with its own `==` the hash of `objectid`, and
      `isequal([NaN], [NaN])` was `false`, because no code of a library can ask whether a type has its own `==`.
    - **An own `hash` has a value and a seed with the type `UInt64`,** and no default value. An own `hash` gives a `UInt64`, and an own `isequal` with two values a `Bool`. The compiler knows this before the bodies.
    - **`isequal(x)` with one value** needs a method of the program, as `==(x)` does. The editor has nine such calls.
    - **`objectid` of a type** comes now from the number of its slot, so the hash of a type is the same in each process of a store, as the table above says.
    - **`==` of two `WeakRef`** compares their values now, as in Julia, when the compiler knows the type.
    - **The first form of the question "has its own equality"** was in the code only when the program had such a method. The first own `==` then ran each test that hashed a value of any struct. Now the code always asks, and the
      edit runs only the tests that hashed a value of this struct.
    - **A fault of before that this part reached:** the direct code of an executable read the result type of an own `==` without a wait for the answer. Before, a call in a body always asked first. An `==` that only `isequal` calls stopped the compiler.
    - **A fault that another session found after the merge:** beside an own `==` with a type parameter, `isequal` of an open value lost the edit, and `hash` stopped all tests. The check asked only for the own methods of `isequal` and `hash`, but
      their code calls `==`. The table of the forms has these three functions now, with 15 lists of arguments and 6 sets of own methods.
      The wider form had the same cause: each error in an own `==`, such as a wrong field name, lost the edit when the program has `isequal(a, b)` with open values. The edit now shows the error of the `==`.
    - **The general rule for the errors behind a print does not hold here.** [LanguageError.gl](../../compiler/LanguageError.gl) looks behind each call of a print, because an own `show` that prints an open value would wait for itself.
      An error of `==`, `isequal` and `hash` already comes to the caller with the result type of the call. A table of 52 forms showed this: with own methods that an edit adds, changes, breaks and deletes, each form gives what stock Julia gives,
      or it has the error at its place. The table is [OwnComparisonTest.jl](../../test/OwnComparisonTest.jl), and it finds the fault of the point above. It has 12 forms for an own `iterate` too.
    - **A fault that the table found:** a test with `==` as a value was blocked by an error in an own `isequal`, when the program compared two weak references, or when it did so before an edit. The value `==` gets values of open types, and the
      run compares no weak reference of an open type. So the search for the blocked functions ([ShowAnswer.gl](../../server/ShowAnswer.gl)) does not go this way now.
    - **A fault that the search of another session found:** an own `==` with `::Bool` and an error in its body stopped all tests of the branch when one test called `isequal` with open values. The table had no written result types. The type of the call was then
      known, so no error came with it, and the search for the blocked functions did not know that `isequal` calls `==`. The table has each own method with and without a written result type now, and an own `iterate`, `show`, `print` and `showerror` too.
    - **A fault of before that this work found:** beside an own `==` or `isless` with an error, a request with a value such as `!=` or `>=` got "a fault in the server" as its answer. The code of the call of this value named only the methods of its own
      function, and not the `==` that hides its type ([SelectionCode.gl](../../compiler/SelectionCode.gl)). The value `isequal` had the same fault. The answer names the method with the error now.
    - **A type that does not exist in an own `==`** blocks each test that calls `hash` with a value of an open type, because the code of `hash` asks for this method, as a `hasmethod` does. A patch of the session of the type parameters, with a test for
      both servers.
    - **The edit shows an error and not a warning** when the compiler knows the type of the key, as at each other call without a method.
  - [x] **The loop with `iterate`,** built on 2026-12-24 as [decision 205](../../documentation/design/architecture-decisions.md#205-a-loop-over-a-value-of-the-program-calls-iterate-and-each-other-loop-stays-as-it-is)
    says. What the work decided and found, all proposals of the assistant:
    - **The type of the value decides,** so an array, a range, a text and a tuple keep their loops. A value of the type `Any` needs `isa` first.
    - **The language has its own `iterate`** for an array, a text and a tuple, because methods of the editor such as `iterate(table::ImmutableTable, state)` call `iterate(table.entries, state)`. It is no function value.
    - **An own method such as `Base.iterate(r::ReferenceRules, state...)`** needs arguments of each count, which are part 5 of [step 3 of plan A](the-language-gets-the-values-of-julia.md#14-the-design-of-step-3). Six of the 19 methods of the editor have this form.
    - **The results of an open call join part by part** when they are tuples of one size. The first form gave `Any` for a loop over an abstract type whose structs have states of different types, and the loop was refused.
    - **The parts of the loop stood at the end of its node first.** The search for a node by its number then found the wrong one, and an error in the body stopped the compiler. They stand now in the place of the values, so the numbers grow from child to child.
    - **The command `uses` kept one call for each node.** A loop has two, so the list of the calls can have more than one list now.
    - **A fault of before that this part reached:** a later pass of the check gave the types of the pass before to the variables by their places. A hidden variable, such as the array of an `end` in an index, then moved them, and a correct
      program got an error about another type. Only a variable with a name takes its type from the pass before now.
    - **The merge with the tuples whose count only the run knows** ([decision 194](../../documentation/design/architecture-decisions.md#194-a-tuple-of-each-length-has-an-open-type-and-the-form-of-a-tuple-in-an-open-place)):
      an own `iterate` can give such a tuple, and `iterate` of the language takes one. A program with a tuple of one part showed that the loop read the state after the body, and Julia reads it before. The state has a hidden variable now.
  - **The checks before the land of these two parts,** on 2026-12-24, in one entry with the type parameters and the functions of arrays and texts. A complete run at `e5812f06`: 94 of 96 files pass in both rounds. The two others had
    no difference between the systems, and both pass now:
    - `ProofTest` did not reach each case any more, because the random programs use `isequal` now. It has another seed, 3337.
    - `KeptAnswerTest` used more than its 4,500 MB. The program of the compiler grew by about 50 MB, and the rest is the chance of the random edits. A round has nine edits in place of ten and starts again at 768 MB,
      and the limit is 5,000 MB. The file needs up to 4,600 MB and 12.1 % of the budget.
    - The comparisons found two faults of the random programs, and none of the language: a request with a struct that its program does not have, and a new method of `iterate` without `Base.`.
  - **The first entry was red,** on 2026-12-24 with the state `befe816a`: 7 of its 25 jobs on GitHub failed, and nothing came to `main`. The comparisons found more than the local rounds, because they have more seeds:
    - **Fault 47, also on `main`:** a `requires`, a `provides` and a measure that make a struct with a `maintains` had no step for it ([StructStep.gl](../../compiler/StructStep.gl)). The command `uses` did not name their function, and at the
      safety level 2 the function did not compile. They have the step now.
    - **Fault 48, also on `main`:** the reader accepted a bracket in the line of a `do`, after its arguments, as in `do box (f(x))`. Julia refuses it, and the reader does so now.
    - **Fault 35, also on `main`:** the types of a shown union can have another order than in Julia. The comparison `instances` accepts that now, as the comparison `language` does. The fault stays open.
    - **Fault 49, only on this branch:** the obstacle of an exact code whose method has an error depended on earlier questions. The session of the type parameters repaired it.
    - **Fault 53, only on this branch,** found after the entry: a circle of a method with a type parameter and another method had no error, and its tests were blocked without a reason. The session of the type parameters repaired it.
    - **Fault 56, only on this branch,** found after the entry: a default value of a keyword that does not fit blocked a test without a message in the answer of the edit. The call stops with a `MethodError` now, as in Julia. The same session
      repaired it.
    - **Two limits of the machine:** a test with 300,000 exceptions probably needed more than its second of processor time on the slow machine, and it needs only 17,000 now. The comparison `harmless` used more than its 7,000 MB. The session of the
      facts made it smaller, and it needs 4,884 MB here.
    - **One cost of the repairs:** the compiler compiles its own source with 9 searches for free memory in place of 8, because the source is larger and passes a step. This costs 4.6 % more instructions, and the largest memory is
      4 % smaller. A fixed source costs the same as before.
  - **The local test files need 159.2 % of the budget** at the commit `befe816a`, and 241.3 % with the files that run only on GitHub. The session that orders the lands reports that the owner agreed on 2026-12-24 to land this entry without a limit from this budget.
  - **The costs** are in the reasons of [record.tsv](../../measure/record.tsv). For a fixed source, the compiler needs 0.1 % more. The rows grow with the source of the compiler, and each executable has one or two pages more. The two rows of the memory of
    16 programs move by up to 50 kB from run to run, because they are the maximum of 16 processes. Three rounds show no increase from these two parts, so their records stay.
  - [x] **`Pair` and `a => b`,** built on 2026-12-25 on the branch `dictionaries` as [decision 223](../../documentation/design/architecture-decisions.md#223-a-pair-is-a-struct-of-the-library-and-the-language-only-takes-it-apart) says. What the work decided and found, all
    proposals of the assistant:
    - **`=>` had a meaning in two places before,** in a `with` and in an `IOContext`. It was a call with a hidden rule. These pairs have a kind of node of their own now, and each other `a => b` is a call of a method.
    - **A pair in a value of an open type** gives its two parts in `a, b = value` and in a loop, so the run process knows the form of a pair.
    - **A question about a type parameter that is a union** stopped the exact code, and the general code answered `false`. Both answer `false` now. The print of a `Pair{Int,Union{Nothing,Int}}` needed it.
    - **What a program with pairs still needs:** `isless` of two texts and of two tuples, and a pair in a place with another type of pairs, such as `Pair{String,Any}["a" => 1]`.
- [x] **Part 4: `Dict`, `IdDict`, `Set` and `IdSet`.** Two parts since 2026-12-24: part 4.1 is [`IdSet` alone](#idset-comes-first), and part 4.2 is the rest.
  - [x] **Part 4.1: `IdSet`.** *Done when* 10,000 random series of `push!`, `in`, `length`, `isempty` and `==` give the result of the `IdSet` of stock Julia, with exact and with open keys, over at least three growths, and with a search of
    the memory at each place; two different keys with the same hash are both found, and one of them alone does not stand for the other; `_remove_repeated_dependencies!` of the editor gives the result of Julia for lists with more than 32 dependencies; a `push!` or an `in` needs at most the time of Julia with exact keys, and at most 2.5 times this time with keys of an open type; and a program without a set has the
    same machine code as before. *Needs* part 3 of [the type parameters](a-call-selects-its-method-when-the-program-runs.md#the-parts-of-step-4), and the own methods of `in` on `main`. It does not need `Pair`, `hash` or `iterate`.
    - **Built** as the group [set.gl](../../library/library/set.gl) of the library, with [decision 218](../../documentation/design/architecture-decisions.md#218-a-set-holds-its-keys-and-an-index-without-a-type-parameter-holds-their-hashes).
      What the work decided and found, all proposals of the assistant:
    - **The time of one `push!` or `in`** with 10,000 keys, on 2026-12-25 at 01:56 with a load of 3 to 7, the least of 11 turns of [identity-set-times.jl](../../probe/identity-set-times.jl):

      | | exact keys | keys of an abstract type |
      |---|---|---|
      | stock Julia | 27 ns | 30 ns |
      | an executable of Giulia | 11 ns | 65 ns, 2.2 times the time of Julia |
      | a test of Giulia, one turn of the probe | 15 ns | 72 ns, 2.4 times |

      The turns of Giulia differ by 1 ns, and the ones of Julia go from 27 to 32 ns and from 30 to 35 ns.
    - **The memory:** a set with 1,000,000 keys makes the largest memory of an executable 51 to 67 bytes larger for each key, and of stock Julia 18 to 22 bytes, in two runs. Each growth leaves its old arrays until the next search of the memory.
    - **The exact measures** on 2026-12-25, on the end of part 3 of the type parameters: each program of the measure has the same size with and without the group, to the byte, and each row is within its step of its record.
    - **`count` and `added` are not in the index yet.** No function of this part removes a key, so the count is the length of the array of the keys. Part 4.2 adds both fields with the remove and with the exception of the loop.
    - **The constructors of both structs take no values,** so no program makes a set whose array and index do not fit together.
    - **A wrong key gives a `TypeError` from `key::T`,** also when the compiler knows both types. The edit then shows no error.
    - **The general code of the type parameters has all that the set needs.** Each test passes with keys of an exact type, of an abstract type and of the type `Any`, also when only the run knows the type parameter of the set.
    - **The size of a program:** an executable with exact types only keeps its size. One that calls `==`, `in`, `push!` and `length` with open values takes 31 functions of the set, about 8.6 KB, although it makes no set. The same holds for each own method of a
      function of the language. [The plan of the smaller executables](an-executable-has-only-the-methods-that-its-values-can-reach.md) leaves out the methods that no value of the program can reach, and it brings the row of the measures for such a program.
    - **A limit of `===` reaches the set:** a key of an exact type that is a struct with a field of an open type stops the run when an equal key comes. A key of an open type passes, because the comparison of two open values compares such structs. The four
      places of the editor with an `IdSet` have open keys, so none of them meets it. An `IdDict` has the same limit. A search for faults found it on 2026-12-25. A repair belongs to `===` in the compiler, and no plan has it.
    - **The names of the helpers are names of the program,** such as `make_empty_places` and `KeyIndex`, as in each other group of the library. A program with an own struct `KeyIndex` gets an error at the edit.
    - **Two different keys with one hash:** among the whole numbers from 1 to 200,000 there are 6 pairs, and the test has four of them.
    - **What the editor needs next:** outside of the cells, `IdSet{T}(items)` stands at 7 places of its sources, in three of them with a generator. A search of the session of the converter found this. It is a part of part 4.2.
  - [x] **Part 4.2: `Dict`, `IdDict`, `Set` and the rest of `IdSet`,** built on 2026-12-25 on the branch `dictionaries` as [decision 224](../../documentation/design/architecture-decisions.md#224-a-dictionary-holds-two-lists-and-the-index-of-the-sets-and-a-loop-ends-at-a-new-key)
    says. It lands together with step 2 of the smaller executables, which answers the question about [the size of a program](#the-size-of-a-program-that-makes-no-dictionary). What the work decided and found, all proposals of the assistant:
    - **10,080 random series of edits, also in loops,** give the results of a model with the same order in stock Julia, with exact code and with general code. The model is written for the test, because the `Dict` of Julia has another order.
    - **Measure 8 holds in a first run** beside other work, with [dictionary.jl](../../probe/dictionary.jl): look up 13.8 ns against 12.2 ns of Julia, 1.13 times; delete and put 39.5 ns against 26.9 ns, 1.47 times; memory 289 kB against 273 kB, 1.06 times. Three runs of the last code, also beside other work (a load of 17 to 20 on 32 threads), gave 1.10 to 1.13, 1.46 to 1.48 and at most 1.06; the limits are 1.2, 2 and 1.5. The first form
      needed 21 ns for a look up. Three changes brought it down: the hash of a text mixes 16 bytes in a step and not 1 (2 to 4 ns), a place holds a part of the hash, so a search does not read the list of the hashes (3 ns), and `dictionary[key]` calls the search directly (1.5 ns).
      The hash is a part of the compiler and of the run process, so each program that uses the hash of a text gets it.
    - **The first form of the new hash was wrong,** and a test found it: the length of a text and its first letter changed the same low bits, so `"10"` and `"101"` had one hash. The length is now a product. No two of about 600,000 texts have one hash.
    - **A remove shifts the places behind it.** A mark for a removed key in the table is not necessary, so many removes make no search slower.
    - **The methods read the lists by number.** A `for` over the dictionary in a method with type parameters does not run in the general code ([above](#a-loop-over-a-value-about-which-the-text-says-nothing)).
    - **A program can write its own `function Set(items::Basket)`.** The reader refused it, because Julia uses the name. The server saves each constructor without `new` as such a function, so the text of the saved library without its numbers was refused too. Now the program
      decides: with a struct of this name, the function is a method of the struct, and without one, the edit is refused as before. The line `function Set end` stays refused.
    - **A fault of part 3 that the save found:** the printer did not know the node of a pair, so a server could not take a text with `=>`. It is repaired, and the comparison of the printer with stock Julia reads pairs.
    - **A cycle in the print** has the text of Julia, `#= circular reference @-1 =#`. The number counts only the sets and the dictionaries of the cycle. When an array or a struct stands between them, Julia has a larger number.
    - **One pair as the argument of the constructor,** as in `Dict{Symbol,Any}(:i => 2)`, has a method of its own, as in stock Julia. Two tests of the key press of the JSON editor use it. Two pairs or more, as in `Dict("a" => 1, "b" => 2)`, wait for the arguments of each count, part 5 of [step 3 of plan A](the-language-gets-the-values-of-julia.md#14-the-design-of-step-3).
    - **A dictionary in a request or an answer** shows its fields, and not its `show`.
    - **`giulia load` refused the history of the library,** found by the session of the open properties on 2026-12-25: "the function has another method `keys₇₁₅₃(AbstractDict)` already". In the commit `dfb63c503`, the long number of the old method of `keys` went to the field
      `dict` of a struct, and the loader kept the old method. The fault is older than the dictionaries, and only a history with such a number shows it. The loader now takes each commit as a whole: when a thing in the file `numbers` is of another kind than before, it reads all files
      and keeps nothing of the old program but the places. The comparison `loads` exchanges long numbers by chance, and 2,820 such loads are equal to a load into an empty store. The history of the library with 3,530 commits loads.
      Two more cases came from the seeds of this comparison: a deleted thing that something uses keeps its name, and a method has no name, so it is of another kind too; and a constant with the long number of a field takes the field out of the fields with
      its name, also when the constant comes before the struct that loses the field.
    - **A kept result of a test did not know that it needs the name `Pair`,** fault 122, found by the session of the adversarial tests. When only the run knew that a value is a pair, a test stayed `passed` after `rename Pair Couple`. Now the record of the test has the name
      at each place where the run process looks at it: `a, b = value`, `(value..., c)`, `for part in value`, and the text of an array.
  - *Part 4.2, and the whole part, are done when* 10,000 random series of edits, also in loops, give the result of a dictionary with the same order in stock Julia, and measure 8 holds. *Needs* part 3.
- [ ] **Part 5: the rest and the proof.** After the JSON editor ([the order](a-call-selects-its-method-when-the-program-runs.md#what-goes-first-while-many-sessions-work)). `WeakKeyDict`, which the editor uses for one field;
  and all parts of this step in the random programs of the comparisons.

**What waits for which part:**

| Part on `main` | What can start |
|---|---|
| 2 and 4, with part 1, which is done | the cells, step 3 of the port, when the other steps that they need are ready too |
| 2 | part 2 of step 2 of [the tasks](a-program-has-tasks-files-and-processes.md), with the closures and the exceptions |
| 3 | part 4.3 of plan A: lists from a rule, `enumerate`, `zip` and `pairs` |
| 4 | the functions of the library that take a dictionary, in part 5.3 of plan A |

## 19. The design of step 5

Started on 2026-12-24. The owner asked for the step on this day. Section 10 says what the check does, and this section says how. All choices here are proposals of the assistant.

### The things and their flow

```
 the server                                                     the instance
 the types that the instance has  <───── types ───────────────  the names in its table
 compare each type in both programs
   no type is old ────────────────────── update ─────────────>  takes the program, without a search
   else: the kinds of the types,
   the pairs, the variables ──────────── update ─────────────>  1. one full search
                                                                2. count: look at each marked value once
                                                                   none is old: take the program
 the names of the fields       <──────── the old values ──────  3. else walk from the variables, and note the first ways
 the answer for the agent
```

The check and the change are one request, so nothing can run between them.

**The server knows the programs, and the instance knows the values.** The server gives each type of the instance one of three kinds. The instance gives numbers: the slot of a type and the number of
a field. The server writes the names.

| Kind of a type | Which types |
|---|---|
| it stays | each other one |
| old | a struct that is gone or whose fields or word `mutable` changed; a function that is gone; a closure by [the rule of plan B](a-call-selects-its-method-when-the-program-runs.md#an-instance) |
| it holds an old value | an array, a tuple, a struct or a closure with an old type in its own memory, in the old program or in the new one, and a type that names a type that is gone |

**A pair** is the type of a place and a struct that this place can not hold any more, because the struct has other supertypes now. An example is a field `shape::Shape` with a `Box`, after the edit took
`<: Shape` away from `Box`.

### What the count sees

- **A marked value** has the number of its type before it. A struct that can not change lies in another value without this number, so the count reads the fields and the elements of each value whose
  type holds an old value.
- **A constant** lies outside the pages: an empty struct, a function with a name, and a closure that uses no variable. No mark names it. When such a type is old, the count also looks at each address in each
  marked value. Each place counts as one value.
- **A value that holds nothing old** can still be old: an array `Point[]` without an element has its memory in the size of the old `Point`. The answer names it as `Vector{Point}`.
- **A `WeakRef`** keeps nothing alive, so its value has no mark.

### The ways

The walk starts at the variables and goes to the nearest values first, so the first way to a value is a shortest one. After the variables come the values of each `with`, the values whose address C keeps, the tasks and their stacks. A
word of a stack has no name, so its way starts with the task: `the stack of the task closure 1 of start_work(): Table.rows[3]`.

Each struct gets at most 10 places. Two places that differ only in the index of an array count as one, so `points[1]` and `points[2]` do not fill the list.

### The answer

```json
{"instance": "work", "branch": "main", "update": "refused", "program": 2, "newest": 3, "old_values": [
  {"struct": "Row", "count": 3, "places": ["table.rows[1]"]}]}
```

### What else changes

- **C keeps an address.** Before this step, each such address refused the update, because nobody knew the type of the value. Now only an old value does, as
  [section 3.6 of the plan of the changed structs](a-live-program-takes-a-changed-struct.md#36-the-tasks-and-c) says.
- **A type as a value** is the address of the description of the type. The description of a changed struct has a new address. So after the check the instance writes the new address into each place with
  the kind `DataType`, and `T === Point` stays true.
- **A closure whose method has an error** in the newer program refuses the update only when a value of it lives.

**For the dictionaries (part 4 of step 4):** `objectid` of a type comes from the address of its description, and this address changes when the type gets a new description. So a `Dict` with a type as a key needs
another number for it, or a new order after an update. Section 10 says that such a key means the new struct after the update.

### The parts

- [x] **Part 1: the instance counts, and finds the ways.** `runtime/OldValue.h`, and the request `update` of the run process, with the tests of the process alone. Done on 2026-12-24 on the branch
  `check-before-update`.
  - `test/OldValueTest.jl` has one test for each place where a value can be, and 12 random graphs. The test runs each way of a random graph as code and gets the value there. It also counts the values of
    each graph with a program, and the check gives the same count.
  - A build for the tests has the function `giulia_send_old_values`, which makes the check in the middle of a run. Without it, no test can see a value on a stack, because an update waits for the end of
    a run.
  - The machine keeps the last exception until the next run. No variable names it, so the check forgets it first.
- [x] **Part 2: the server compares the types.** `server/InstanceUpdate.gl` has the whole command `update`, with the answer above and the tests of the command. Done on 2026-12-24.
  - The server asks the instance for the types in its table. A value that lies in a variable has no number before it, so the table can lack its type. It can also have an older entry: a struct
    whose call has an error keeps the entry from before the update, and a variable can hold a value of the new struct. So the server sends the entry of the type of each variable in the same request.
  - **Two old values are visible only to the server.** A variable has the type `Union{Nothing,Shape}` and the value `nothing`, and `Shape` is gone. Or the description of the type of a variable needs
    code with an error, so the table has no entry for it. The request then has a flag: the instance names the other old values and does not take the program. The server adds its own.
  - A type that the program of the instance does not have any more has no value, because the update before found none. So it needs no search. Without this rule, each update after a deleted struct
    makes a full search.
  - The update does not run `GC.gc()` as a request any more. The search of the check does the same work.
  - Some updates pass now that an earlier version refused. An example is `holder.item::Any` with a `Box` in it, when the edit changed `Round`.
  - **A type has other supertypes also when a type in its braces has them.** A place of the type `Held{<:Shape}` has a `Held{Box}`, and an edit takes `Box` away from `Shape`. The instance can have no
    entry for `Box`, so a look at the types of its table alone found no change, and the update passed. Found and corrected on 2026-12-24, with a test.
  - **The closures of a method with type parameters had no check at all.** `has_function` looked for the method `make_adder(Any) where {Card}` in the list of the methods, which has only `make_adder(Any)`.
    So the server knew no such closure. An update passed when the method was gone or when the closure had other variables, and a later call ran the old code. `main` has this fault too. A closure in a default
    value, as in `f(count::Int, g::Function = () -> 40)`, was worse: the search for its method stopped each request with a variable of this closure, with a fault in the server. Now the answer about the
    closure itself says whether the program has it. A test has a closure of each kind of method: with type parameters, an inner constructor, a default value and a keyword. Found on 2026-12-24, corrected on 2026-12-25.
  - **A closure keeps the types in its name.** `reader = make_reader(Card(1))` with `return () -> T` has the type `closure 1 of make_reader(Any) where {Card}`, and `reader()` gives `Card`. When `Card` is gone, the
    closure refuses the update, as a `Box{Card}` does. Another layout or another name of `Card` lets it stay, because the closure has no value of `Card`. The same rule holds for a function that is gone and
    whose type is in braces, as `Held{typeof(double)}`.
  - **Open until the general codes are on `main`:** the closure of a general code has no types in its name, `closure 1 of make_reader(Any) where {*}`. Its last field is the address of the list of the types. A trial
    with both branches showed the gap: the update passes when `Card` is gone, and then `reader()` prints the inner name of the type, `~iercpfqb38`. The instance does not crash. *Proposal:* the server
    marks each type that is gone in the kinds of the request, and the walk of the instance looks into the list of such a closure. A marked type there makes the closure old.
  - **The instance can have an older description than its program (fault 90).** `kind = Small` is in the instance. An edit gives `Small` a method for its call that has an error, the next edit corrects the method, and the
    instance takes both updates. Then `kind === Small` was false. The first update sent no description, because the call can not run. At the second one, the server compared the descriptions of the last two
    programs, and they were equal. The same occurred for `typeof(plus)` when the new method of `plus` had the error. Now the answer to the request `types` also has the place of each entry in the code file,
    and the server compares this place with the place of the description in the newer program. Found and corrected on 2026-12-25 on the branch `fault-90`, with nine cases in one test set.
    - Rejected: a second look at the program of the instance, for the types whose call can not run there. The server would still guess what the instance has. This variant did not run.
    - An update also got faster. The program has 200 structs with a method of their call, only another function changed, and the instance has values of 10, 50 or 200 of these structs. The least time from the
      command to its answer, in two rounds of both versions in turn on the same cores: 29, 55 and 146 ms before, and 26, 41 and 85 ms now. The reason by reading, without a profile: the server does not read the
      description of each type in the older program any more.
    - Between the two updates, `kind <: Shape` gives the answer of the older description, and `kind === Small` is refused, because the call of `Small` has an error. This stays.
- [ ] **Part 3: the documents, the measures and the search for missed faults.** The documents are done.
  - **38 faults in the C code of the check,** one after the other: the first round missed 14. One of these lines was superfluous, and it is gone. The other 13 showed places without a test: a constant
    in a `with`, a task that waits, an address that C keeps, the elements of an array without the array, and a tuple in a place of an open type. After the new tests, the second round found all 13.
  - **29 faults in the server part.** The first round missed 16. Four of them change only the time of an update. Three lines were superfluous, and they are gone. One of these was a rule for an open
    type whose name belongs to a struct now. A type keeps its identity over an edit, so an open type never becomes a struct. A test set outside the first round finds one more. The other eight have
    new tests, and the second round found them. The important ones are an empty array whose struct gets or loses `mutable`, a variable that only the server can refuse, and a variable that a closure shares
    and that has no value yet. In the last case the box has the size of the old struct, and the new code would write past its end.
  - **The time of an update,** from the command to its answer, for an instance with 1,000, 1 million and 5 million values on the heap:

    | update | 1,000 | 1 million | 5 million |
    |---|---|---|---|
    | only a function changed, so no search | 9 ms | 9 ms | 15 ms |
    | a struct changed, and the search finds no old value | 5 ms | 20 ms | 89 ms |
    | refused: one value is old | 3 ms | 45 ms | 214 ms |
    | refused: each value is old | 3 ms | 52 ms | 265 ms |

    The values of the rows "refused" are the best of 3 runs, and the others are one run.
  - **`CloneTest` needs a new seed.** Its 10 checks pass, but it uses 15.3 % of the budget, and its limit is 13 %.
  - **The exact measures** hold but for one row: `giulia` has 671,352 bytes, 2.1 % more than its record. `main` c15bc21c has 657,688 bytes, so the code of the check has 13,664 bytes. This row needs the word of
    the owner. The first run had 14 more rows over their steps: each built file was 4 or 8 kB larger. The C compiler made one constant of two functions of a walk and put it into the data that all
    functions of the file share, so the linker kept the check in the small run process. Now each walk has its functions in a constant of its own, and the small run process has the same size as on `main`.
    One of 16 programs has 164 kB of memory alone and 328 kB with 10,000 functions, and `main` has 156 kB and 316 kB. This is inside the step of the table, and its cause is not measured.

**A proposal for later: an empty field refuses an update only when a value has it.** The plan of the fields without a value adds a rule to `has_same_fields`: a struct changed when an old value can have a
field empty and each `new` of the newer program fills it, because the new code reads the field without a check. So one value of this struct refuses the update, also when its field has a value. The check sees the
values, so it can be exact. The server gives such a type a kind of its own, with the numbers of these fields. The instance counts a value of the type only when one of these fields has the address 0. The update
then takes the program when each value has its fields. *Done when* the update is refused for `Cell(1, #undef)` with the place of the value, and passes when each `Cell` has its `text`. Nothing of it is built.

**The test with a dictionary** comes with part 4 of step 4, because `Dict` is not in the language yet. A dictionary is a struct of the library with arrays, so the check needs no rule for it.
