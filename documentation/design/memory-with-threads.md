# Memory with threads

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [memory-without-a-search.md](memory-without-a-search.md), [memory.md](../package/runtime/memory.md), [tasks.md](../package/runtime/tasks.md)

This document says which memory the tasks of a program share, which memory belongs to one task, and how a value can go from one to the other. **Nothing of
it is built.** The owner ordered it on 2026-12-26 and answered four questions on the same day. Each other choice is a proposal of the assistant, which the owner did not approve
yet. [The plan](../../plan/pending/a-task-has-a-memory-of-its-own.md) has the steps.

## The model in short

A program has one common memory, as in Julia. A piece of work can have a memory of its own, which only its task sees. References go only from the own memory to
the common one, and never back. So a task can search or free its own memory while all other tasks run.

| Memory | Who reaches it | How it becomes free | Who waits then |
| --- | --- | --- | --- |
| the common memory, the default | all tasks | a search | all tasks |
| an [open arena](memory-without-a-search.md#an-open-arena): the own memory of a block or of a whole task | one task. Its values can refer to the common memory. | all at once at the end of the block, and a search of its own before | only this task |
| a [closed arena](memory-without-a-search.md#an-arena): data with its lock | one task at a time, on any thread. It refers to nothing outside. | all at once with `close`, and a search of its own before | only the task inside |
| an `Owned` value | one place | at its last use | nobody |
| a `Counted` value | each place that has a share, and only to read | when the last share goes | nobody |

The model has no new kind of memory beside those that the owner approved for [memory without a search](memory-without-a-search.md). New is what they mean when a
program has many threads.

```julia
function count_words(files::Vector{String})::Dict{String,Int}
    counts = Dict{String,Int}()                      # the common memory: all tasks see it
    counts_lock = ReentrantLock()
    @sync for file in files
        Threads.@spawn run_in_arena() do             # an own memory for this task
            words = split(read(file, String))        # much garbage, which only this task sees
            @lock counts_lock for word in words
                add_count!(counts, word)             # only the words that stay go into the common memory
            end
        end                                          # all else of this task becomes free here
    end
    return counts
end
```

## What is decided

| Decision | Source |
| --- | --- |
| The compiler and the programs go the way of threads. The form is open. | the owner, 2026-12-26 |
| The memory model has separate and shared memory, arenas that become free in a time that does not depend on their size, searches that are shared or private, and values with a proved life and loans. All of them work together. | the owner, 2026-12-26 |
| The rules are general rules of Giulia. The compiler is only one program that uses them. | the owner, 2026-12-26 |
| A task has an own memory only where the program says `run_in_arena`. An own memory for each task by itself comes later, after a measurement. | the owner, 2026-12-26 |
| A task can compute, wait and lend values inside its own memory. The wait comes first, and the loan later. | the owner, 2026-12-26 |
| A race is a fault of the program, as in Julia, and the compiler gives a warning. A function can promise with `never_races` that it has none. | the owner, 2026-12-26 |
| The system sets the limit of each memory, and a program can give its own number. | the owner, 2026-12-26 |
| Tasks run as in Julia, with shared memory. | the owner, 2026-12-17 ([the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md#2-what-is-decided)) |
| The arenas, the wrappers and their rules, P1 to P18 | the owner, 2026-12-22 and 2026-12-24 ([the plan of the memory without a search](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#2-what-is-decided)) |

## One rule for all references

**A reference can point only to a value that lives at least as long as the value that holds it.** With threads, the rule has a second effect: what no reference
from outside can reach, no other thread can see.

| The value that holds | A value of the common memory | A value of the own open arena | A value of the open arena of another task | A value in a closed arena |
| --- | --- | --- | --- | --- |
| in the common memory | yes | no: [the arena joins](#a-write-that-breaks-the-rule) | can not occur | no, only the `Arena` itself |
| in an open arena | yes | yes, also of the blocks around it | only as [a loan](#a-loan-to-other-tasks) | no, only the `Arena` itself |
| in a closed arena | no, a copy | no, a copy | no, a copy | yes, in the same one |

The memories of a program are a tree. The common memory is the root. The arena of a task lies below it, and the arena of a block inside this task lies below that
one. Each reference goes toward the root. A closed arena stands alone, so it can go from one thread to another.

## The own memory of a task

An open arena belongs to a task, and not to a thread. A task that waits can go on with another thread, and it takes its arena along. The record of a task already
holds what belongs to a task ([tasks.md](../package/runtime/tasks.md#the-task-and-its-record)), and the room for new values moves there.

- **The same machine code** runs in each memory. The code takes memory from the room of the machine, and the start of a block exchanges the room.
- **A search of an arena stops only its task.** It starts from the stack of this task, from the start of the block on, and from the other words that belong to the task: its exception, its scoped values, and its fixed
  values. The live values of the blocks inside count too. It marks and moves only values of the arena, and it stops at each reference that goes out. No other task can hold an address in the arena, so all others run on.
- **A long task** puts its whole work into one arena, and smaller blocks inside of it. The inner blocks free their garbage at once. The outer arena has a search.

This is the first change of an approved text: today [the plan](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#104-the-end-of-a-block) says
that a search in a block reads the whole memory.

### An own memory for each task by itself

This is a later step of its own, after a measurement with real programs such as the editor. A task would then start in an arena without a word of the program. The results of a program stay the
same, because a write that breaks the rule joins the arena. So no program must change when this step comes. The measurement must show how often such tasks join, and
what the check at each write of a reference costs a program that gains nothing.

## A write that breaks the rule

```julia
run_in_arena() do
    entry = Entry("a")            # a value of the arena
    push!(table.entries, entry)   # `table` is common, so `entry` must stay
end
```

There are four ways for a value to go into the common memory:

| Way | What the program writes | What it does |
| --- | --- | --- |
| made outside | `make_beside(table) do … end` | the value lies in the common memory from its start. This is the normal way. |
| a small value that can not change is copied | nothing | a value of at most 64 bytes whose references all lead out of the arena: a short text, a number in a place of an open type, a small struct, or the function of a new task. Julia compares such values by their contents, so no program can see the copy. |
| the whole arena joins | nothing | the pages of the arena become common pages at the write. No value moves, so `===` and each reference stay right. The garbage of the arena then waits for a search. |
| a copy of a value that can change | `copy(entry)` in `make_beside` | a second value. The program can see the copy, so it says it itself. |

**The arena joins before the write happens.** With one thread it was enough that the block frees nothing at its end (P15). With threads, another task can read the
value at once, so the arena must not search or move it from this moment on. After it, the task goes on with a new and empty arena. The report of a run names
the write, and in a function that keeps `never_searches` it is an error.

- **With blocks in each other,** each arena between the two values joins. A value of the inner arena can refer to the outer one, so the inner one can not join alone. When the
  container lies in an outer arena of the same task, the inner one joins this arena and not the common memory.
- **Inside `make_beside`,** the first values of the fields count as writes too. `make_beside(table) do; Entry(name) end` copies the text `name`, also a large one, because the program names the place. It joins
  the arena when `name` is an array of the arena.
- **A container that gives itself a new array** writes such a value too. A `Dict` that grows makes a new list of its places. In an arena, this list would make the arena join, so the functions of the library
  make it with `make_beside(index)`. A program with the same pattern needs the same word.
- **Why only 64 bytes without a word:** a program can write the same text into many places. In Julia they all have one text. Copies of a large text could then need many times the memory.

**Each way to another task is such a write.** These are all ways in the language of today (from the session that builds the tasks, 2026-12-26):

| The way | What happens with a value of the arena |
| --- | --- |
| a write into a field or an element of a common value, also by `push!` | the arena joins |
| the function of a new task, with the variables that it uses | the function is a small value that can not change, so it is copied. When one of its variables is a larger value of the arena, the arena joins, but not for [a loan](#a-loan-to-other-tasks). The compiler gives a warning at a line where this always occurs. |
| a variable that the block shares with the code around it, or with a function that is a value | the variable lies in a cell outside of the block, so a write is the first row |
| the result or the exception of a task that ends | it leaves the block first, so it is copied out. Nothing else holds a value of the arena then, so no program can see the copy. The copy keeps the number of `objectid`. |
| the value or the exception that a task gives to another one, with `notify`, `schedule` or `close(channel, exception)` | the arena joins |
| `put!` into a channel, also without room | the arena joins |
| a scoped value that a new task gets | the arena joins |
| a `WeakRef` outside of the arena | the arena joins |
| an address that C keeps, with `fix_address!` | when the value is still fixed at the end of the block, the arena joins |

Some of these writes are in the C code of the run process, which must have the same check. The `Task` itself, a lock, a condition and a timer always lie in the common memory.

**No copy without a word of the program.** A hidden copy of a value that can change gives two values. A change of one does not reach the other, and Julia has only one.
A text can not change, so `make_beside` copies it without a word.

## When two tasks can use the same value

| The value | Two tasks at the same time | Who makes sure |
| --- | --- | --- |
| no part of it can change | safe | its type |
| it lies in the own memory of one task | no second task reaches it | the rule for references |
| it lies in a closed arena | one after the other: `enter` is the lock | the type `Arena` |
| it is an atomic field, or an atomic element of an array | safe, one step at a time | the language |
| it is [a table that only grows](#a-table-that-only-grows) | safe: a reader sees each entry complete or not at all | the library |
| a `Counted` value | safe, because each share only reads | the type `Counted` |
| an `Owned` value that goes through a channel | the sender loses it, so one task has it | the move |
| a common value that can change, with a lock beside it | safe when each use takes the lock | the program, as in Julia |
| a common value that can change, without a lock | a race: a fault of the program, as in Julia | the program |

The last two rows stay, because a program from Julia must run without a change. For both, the compiler gives a warning at the start of a task on another thread, by
[fact 8](../../plan/pending/the-summary-of-a-method-holds-its-facts.md), no shared state (step 5 of the plan of the tasks). It can not see which lock belongs to which value, so the warning also comes for a
correct program with a lock.

### A table that only grows

An ordinary array is not safe while one task reads it and another one grows it. `push!` changes its address, its count and its room, and a reader can see a half change. A lock at each read is safe, but it can be slow for a table
that many tasks read all the time.

The library gets a type for this. Its entries lie in blocks that never move, and an atomic count says how many entries are complete. A task writes the entry first, and then the count. So a reader needs no lock. The type needs no new
kind of memory, only atomic fields and atomic elements of an array.

### A function that never races

```julia
function add_row!(table::Arena{Table}, row::Row)
    keeps(never_races)
    enter(table) do root          # one task at a time
        push!(root.rows, row)     # `row` goes in as a copy
    end
end
```

`never_races` is a word for [a set of restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md). As each restriction, it only forbids. In such a function, and in each function that it calls:

- a use of a common value that can change is an error, but for the rows of the table above that are safe without the program;
- a call that the compiler does not know is an error, such as a function from a field;
- a value that the function made itself, and that nothing else holds yet, is free to change (fact 11).

So a function with an ordinary lock beside its value can not keep the word, also when it is correct. The value must go into a closed arena first. The word says nothing about two tasks that wait for each other.

A task can wait inside its arena. So a worker can keep one arena for its whole life, and its cache does not lie in the common memory:

```julia
Threads.@spawn run_in_arena() do
    cache = Dict{String,Int}()
    for job in jobs                  # waits for the next job
        run_job!(cache, job)
    end
end
```

A job that comes from a channel is a common value, and the arena can refer to it.

## A loan to other tasks

The loan comes in a later step than the wait. A task can lend a value of its arena to tasks that end before the block:

```julia
run_in_arena() do
    index = build_index(folder)                       # lies in the own memory
    parts = @sync [Threads.@spawn(find_all(lend(index), word)) for word in words]
    return join_parts(parts)
end
```

- The loan ends with `@sync`, which waits for each task, also after an exception. So the value lives longer than each reader.
- A lent value is only read, as a `Counted`. So no two tasks can race on it.
- The arena has no search while the loan is open, because the stacks of other tasks hold its addresses.
- A variable of the block that such a task writes is an error, because the task would put a value of its own memory into the arena of its parent.
- The result of each task is copied into the memory of the task that waits.

The compiler refuses a helper that changes a lent value or keeps it. The facts of a method already say both: fact 2, what it changes, and fact 6, what it keeps. When it does not know a call of the helper, it refuses the loan. This replaces P17, which
said that a block starts no task and does not wait. A task that can outlive the block gets no loan.

## Who searches, and who stops

| Search | It starts from | It reads | It stops |
| --- | --- | --- | --- |
| of an open arena | the stack of its task | the live values of this arena | its task |
| of a closed arena | the stack of the task inside, and the first value | the live values of this arena | the task inside |
| of the common memory | all stacks | the live values of the common memory and of all open arenas | all tasks, but not one that keeps `never_searches` in a closed arena |

**The search of the common memory must read the open arenas,** because their values hold common values. The other way is a list of all references that go out of an arena.
Each write of such a reference would then pay for the list. The live values of an arena are few, because its garbage goes early. Each stopped thread can read its own
arenas, all at the same time. Then one thread reads the common memory.

**The stop of all tasks waits for each search of an arena.** Such a search moves values, so it must end first. This holds for the search of the common memory, for a copy of the process and for the check before an update. So
the longest stop of all tasks contains the longest search of an arena. A worker with a very large limit makes this stop longer for everyone.

**The search of the common memory also frees the garbage of the open arenas.** It marked their live values already. So the arena of a task that waits for a long time does not keep its garbage for ever.

### The limits

Each memory has a limit of its own: the bytes that it can take until its next search. A limit changes no result, only the time and the memory of a run.

| Memory | The limit that the system sets |
| --- | --- |
| common | the rule of today ([memory.md](../package/runtime/memory.md#when-a-search-starts)), with only the bytes of the common memory. So a common memory that only gets finished results grows slowly, and all tasks stop rarely. |
| all arenas together | the garbage that one memory can have today. Each of 8 tasks then searches after about 32 MB, and not after 256 MB. |
| one arena | at least 1 MB, and at least as much as lives in it. So very many arenas can go over the common number. |

A program can give its own number, which then counts in place of the one of the system:

```julia
run_in_arena(search_after = 512 * 2^20) do      # a worker with a large cache
    run_jobs!(jobs)
end
```

The closed arena takes the same word: `Arena(make_index; search_after = 64 * 2^20)`. For the common memory, a program calls `set_search_limit!(bytes)`. In stock Julia, these words do nothing.

The memory of the whole run still has one limit. When the pages are short, the search of the common memory comes early, also when a program gave a larger number.

## What becomes free in the same time for each size

The pages of an arena are a chain. The end of the block hangs the chain into the chain of the free pages. This takes the same few steps for 64 KB and for 1 GB.

- **A page is cleared when it is used again,** as today. So the cost comes later, and only for pages that are used again.
- **Linux gets pages back later,** in large pieces, and this time follows the size.
- **An arena takes at least one page of 64 KB,** from its first value on. 10,000 tasks that wait with an arena need 655 MB, so an arena does not fit very many small tasks.
- **A count does not go down.** A value of the arena can have a share of a `Counted` value outside. The end of the arena reads no value, so this count stays too high, and
  the counted value waits for a search.

## One value with one owner, between two memories

An `Owned` value has no other reference. So nobody can see if it was copied, and a move into another memory can copy it. A channel of `Owned` values carries them between two own
memories without a common value. A `Counted` value lies in the common memory when tasks share it, and its count is atomic.

## A copy of the process, and a program with one thread

- **`fork` copies only one thread.** The arenas belong to the tasks, and the tasks stop before the copy (decisions 5 and 6 of the plan of the tasks). So the copy
  makes new threads, and each task goes on with its stack and its arena. While both processes share a page, a search moves no value to which this page points.
- **An update of a running program** reads all open and closed arenas too, because they can hold values of a struct that changes.
- **A program without `run_in_arena`** has no check at a write, and the same machine code as today. With threads, the word of the machine belongs to a thread. Nobody measured this cost.

## The compiler as one user of the model

```julia
function answer_question!(program::Program, number::Int)
    return run_in_arena() do                              # the work of one question
        text = compute_text(program, number)              # reads the common program, without a copy
        @lock program.answers_lock add_answer!(program.answers, number, text)     # `make_beside` puts the text into the common memory
    end
end
```

The program and the finished answers are common. The work of one question is in an arena. When a question misses the answer of another one, its computation stops and starts again later, so nothing of its arena must stay.
The compiler needs no rule that another program does not have. If it gets threads at all is a decision of [another plan](../../plan/pending/the-processors-share-the-answers-of-a-check.md).

**The model is enough for a parallel check, but the compiler must change first.** Two sessions that know the parallel check looked at this on 2026-12-26 and agree:

- `Program` mixes the common tables with the state of one computation, such as `open_reads`, `circle` and `part_marks`. This state must go into an object of the worker, in its own memory. The mark of a question that says who read it last must go there too.
- The tables of the names, the questions and the answers must become tables that only grow.
- No worker waits for an answer of another one without an end, because two workers in one circle of functions would wait for ever. The model does not solve this.
- One transaction writes the store, and its rows must not depend on the order of the threads.

**The search of the common memory decides how much 8 threads can give,** because it runs on one thread and stops all. Calculated for the checks of the whole editor, after the repair of
[section 3.5 of that plan](../../plan/pending/the-processors-share-the-answers-of-a-check.md#35-what-the-large-program-needs-before-any-helper), without any loss between the processors:

| What lies in arenas | Bytes that become free there | 8 threads |
| --- | --- | --- |
| nothing | 0 % | 41 s |
| each question | 84 % of the bytes of the checks | 12 s |
| and the list of the parts that a question used (`find_marked_parts!`) | 94 % | 8 s |

One processor needs 85 s, and 8 copies of the process need 13 s by the same kind of calculation. The two shares come from [the probe](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#99-the-probe-of-the-open-arenas), whose
program was not the editor. In the probe, 63 % of all bytes of the `set` became free, but the other bytes come mostly from parts outside of the checks, such as the read of the text.

**The model promises no speed.** In the trial with processes, 8 processes checked the whole editor 3.6 times faster, where the calculation said 6.7 times. Work done two times is not the
cause: the 8 processes need about 156 s of processor time in the parallel parts, in place of 75 s. Nobody knows the reason yet. If it is the memory that all processors share, threads have the same limit.

## What changes in earlier decisions

| Earlier | Now |
| --- | --- |
| The controlled common part is only for the compiler and the server ([decision 7](../../plan/pending/the-processors-share-the-answers-of-a-check.md#2-what-is-decided), the owner, 2026-12-26) | The rules are for all programs. The common memory stays the default. |
| A search stops all threads ([the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md#5-tasks-and-threads)) | Only the search of the common memory does. |
| After a write that breaks the rule, the block frees nothing at its end (P15) | The arena joins the common memory at the write. |
| A block starts no task and does not wait (P17) | It can wait. Later it can also lend values to tasks that end before it (the owner, 2026-12-26). |
| A search in a block reads the whole memory (section 10.4 of the plan) | It reads only the arena. |
| Only a text that comes out of `make_beside` is copied (section 10.2 of the plan) | Small values that can not change are copied at each write into an older value. |

## What was rejected

- **A memory for each thread in place of each task.** A task that waits can go on with another thread. Its values would then lie in the memory of a thread that does not run it any more.
- **An own memory for each task by itself from the start.** Each write of a reference then pays for a check also in programs that gain nothing. It comes later, after a measurement.
- **A hidden copy at each write into a common value.** A value that can change would exist two times, and `===` would give another answer than in Julia.
- **A list of all references from the arenas into the common memory.** The search of the common memory would then not read the arenas, but each such write would pay for it.
- **An error for each race.** The editor has 257 lines with locks and 51 with atomic values on common values, and each of them would need a new form.

## The answers of the owner

All are from 2026-12-26:

1. Does each task get an own memory by itself, or only where the program says it? *"run_in_arena first, automatic own memory later after a measurement"*
2. What can a task do inside its own memory? *"compute, wait and lend, with the wait first and the loan later"*
3. How does a program make sure that it has no race? *"the warning, and never_races as a word for a promise"*
4. Who sets the limit of each memory? *"both, the system sets limits and a program can override"*
