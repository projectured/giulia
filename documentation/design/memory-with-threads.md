# Memory with threads

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [memory-without-a-search.md](memory-without-a-search.md), [memory.md](../package/runtime/memory.md), [tasks.md](../package/runtime/tasks.md)

This document says which memory the tasks of a program share, which memory belongs to one task, and how a value can go from one to the other. **The open arenas on one
thread are built** ([memory.md](../package/runtime/memory.md#the-open-arenas)), and nothing else of it. The owner ordered it, answered four questions and approved it with its plan, all on 2026-12-26. Each other choice is a proposal of the assistant, approved with
the plan. [The plan](../../plan/pending/a-task-has-a-memory-of-its-own.md) has the steps.

## The model in short

A program has one common memory, as in Julia. A piece of work can have a memory of its own, which only its task sees. References go only from the own memory to
the common one, and never back. So a task can search or free its own memory while the tasks on all other threads run.

| Memory | Who reaches it | How it becomes free | Which threads stop then |
| --- | --- | --- | --- |
| the common memory, the default | all tasks | a search | all |
| an [open arena](memory-without-a-search.md#an-open-arena): the own memory of a block or of a whole task | one task. Its values can refer to the common memory. | all at once at the end of the block, and a search of its own before | only the one of this task |
| a [closed arena](memory-without-a-search.md#an-arena): data with its lock | one task at a time, on any thread. It refers to nothing outside. | all at once with `close`, and a search of its own before | only the one of the task inside |
| an `Owned` value | one place | at its last use | none |
| a `Counted` value | each place that has a share, and only to read | when the last share goes | none |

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
| This design and its plan are the model for all programs of Giulia. The approval starts no step. | the owner, 2026-12-26 |
| The own memory on one thread comes before the check on all processors. The JSON editor and a new measurement come before both. | the owner, 2026-12-26 |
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
- **A search of an arena stops only its thread.** No other task can hold an address in the arena, so all tasks on other threads run on. The tasks that share the thread wait, as they do for any other work of this task.
- **A long task** puts its whole work into one arena, and smaller blocks inside of it. The inner blocks free their garbage at once. The outer arena has a search.
- **A task can wait inside its arena.** So a worker can keep one arena for its whole life, and its cache does not lie in the common memory:

```julia
Threads.@spawn run_in_arena() do
    cache = Dict{String,Int}()
    for job in jobs                  # waits for the next job
        run_job!(cache, job)
    end
end
```

A job that comes from a channel is a common value, and the arena can refer to it.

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
| a value that can not change is copied | nothing | a text, a number in a place of an open type, a small struct, or the function of a new task, when all its references lead out of the arena or to such values. All structs of one copy together have at most 64 bytes. Julia compares these values by their contents, so no program can see the copy. |
| the whole arena joins | nothing | the pages of the arena become common pages at the write. No value moves, so `===` and each reference stay right. The garbage of the arena then waits for a search. |
| a copy of a value that can change | `copy(entry)` in `make_beside` | a second value. The program can see the copy, so it says it itself. |

### The check

**Each write of a reference has a check, in all code of a program that has the word `run_in_arena`.** There is no proof that leaves a check out, but for one case: the first values of the fields of a new value. The new value is
the youngest one, so it can hold each older one. In a `make_beside`, it lies in an older memory. So the end of this block looks at each of its new values. The first value of a variable that a function shares has the check, because its cell can be older. A proof from the text of a block is wrong as soon as an arena can join in the middle:

```julia
run_in_arena() do
    node = Node()
    push!(table.nodes, node)      # the arena joins, so `node` is a common value now
    node.next = Node()            # this one lies in the new arena, so the write must have a check
end
```

In the compiler, a check at each write of a reference costs 0.05 % of the instructions ([the probe](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#99-the-probe-of-the-open-arenas)).

- **Code that C calls** has the check too, because C can call it while a block is open. The same holds for the code that a request of an instance runs.
- **The C code of the run process** writes references as well. It has the check in one function, which each such write uses.

### The join

**The arena joins before the write happens.** With one thread it was enough that the block frees nothing at its end (P15). With threads, another task can read the
value at once, so the arena must not search or move it from this moment on. The report of a run names the write. In a function that keeps `never_searches`, it is an error.

- **With blocks in each other,** each arena between the two values joins. A value of the inner arena can refer to the outer one, so the inner one can not join alone. When the
  container lies in an outer arena of the same task, the inner one joins this arena and not the common memory.
- **After a join, the task takes the memory that its arena joined,** the common one or an outer arena, until it took as much as the join gave away, and at least 1 MB. Then it opens a new arena. Without this rule, a loop that fills a common list would join in each pass and
  give away a page of 64 KB each time. The report names the first write as the cause.
- **A new arena opens only at a [check of the code](../package/compiler/machine-code.md#the-checks),** and never while the machine makes a value. An array and its block of elements are two parts, and both must lie in one memory.
- **Nothing stops a join in the middle,** also not the time limit of a run.
- **A join is one atomic write.** Each page names the record of its arena, and the record says which memory it joined. So a [helper](#a-loan-to-other-tasks) can join the arena of its parent while the parent runs. The parent sees it at its next check of the code.
- **An arena lies below the innermost one of its task,** also when it opens inside of `make_beside`. So a block can use each variable around it. The result of a block goes into the memory that takes the new values around the block, which in a `make_beside` is that of its owner.

### The copy of a text

- **The task remembers the common copy of each text.** A program can write one text into many places, and in Julia they all have one text. Here they have one copy. Each search, of an arena or of the common memory, and each end of a block empties this table, because it can move a text or
  its copy, and a new text can get the address of a dead one. So a text gets at most one more copy for each search.
- **The table holds only copies in the common memory.** For a container in an outer arena, a text of at most 64 bytes is copied each time, and with a longer one the inner arena joins.
- **A text of more than 16 KB has pages of its own.** These pages alone leave the arena and become common pages, without a copy and without a join of the rest, because a text refers to nothing.
- **A text whose address C has** is not copied, and neither is one with `fix_address!`. The arena joins.
- **A `WeakRef` to a value that was copied** keeps it (`COPIED_BIT`). Else it would become empty while the other copy lives, which can not occur in Julia.
- **A helper copies a lent text of each length.** Only the task of an arena takes pages out of it.

### The containers of the library

A `Dict` that grows makes a new list of its places. In an arena, this list would make the arena join, so the functions of the library make it with `place_beside(index, …)`, which is a `make_beside` for the code of one value. A program with the same pattern needs the same word.

### All ways to another task

Two sessions looked for them in the code on 2026-12-26:

| The way | What happens with a value of the arena |
| --- | --- |
| a write into a field or an element of a common value, also by `push!`, and also by the C functions that write a field | the arena joins |
| a variable that the block shares with the code around it, or with a function that is a value | the variable lies in a cell outside of the block, so a write is the first row |
| the function of a new task, with the variables that it uses | the function is copied. When one of its variables is a value of the arena that can change, the arena joins, but not for [a loan](#a-loan-to-other-tasks). The compiler gives a warning at a line where this always occurs. |
| the value or the exception that a task gives to another one, with `notify`, `schedule` or `close(channel, exception)` | the arena joins |
| `put!` into a channel, also without room | the arena joins |
| a scoped value that a new task gets | the arena joins |
| a `WeakRef` outside of the arena | the arena joins |
| an address that C has, by `ccall` or by `fix_address!` | a value that stays is never copied. The arena joins at the end of the block when the result reaches such a value, or when one is still fixed. |

A `Task`, a lock, a condition and a timer always lie in the common memory.

### The end of a block

1. The block ends, also with an exception. When a touched value (`maintains`, at the safety level 2) still waits for its check, the arena joins, and the check runs later.
2. The end waits for each open [loan](#a-loan-to-other-tasks).
3. The result, or the exception, is copied out. When the copy needs more than half of the bytes of the arena, and more than 64 KB, the arena joins. Nothing else holds a value of the arena, so no program can see the copy. It keeps shared parts, circles and the number of `objectid`. A `WeakRef` in the result gets the copy of its value, and the next search
   empties it when nothing else keeps this value.
4. The touched values and the last exception of the task do not name a value of the arena any more, and the table of the copied texts is empty.
5. All pages become free.

A run that ends without a `catch`, such as at its time limit, leaves its arenas open. Their pages join the common memory. In an instance, the next search frees them.

## When two tasks can use the same value

| The value | Two tasks at the same time | Who makes sure |
| --- | --- | --- |
| no part of it can change | safe | its type |
| it lies in the own memory of one task | no second task reaches it | the rule for references |
| it lies in a closed arena | one after the other: `enter` is the lock | the type `Arena` |
| it is an atomic field, or an atomic element of an array | safe, one step at a time | the language |
| it is [a table that only grows](#a-table-that-only-grows) | safe: a reader sees each entry complete or not at all | the library |
| a `Counted` value, or a lent one | safe, because each user only reads | the type `Counted`, and the rules of a loan |
| an `Owned` value that goes through a channel | the sender loses it, so one task has it. A loan must end before the move. | the move |
| a common value that can change, with a lock beside it | safe when each use takes the lock | the program, as in Julia |
| a common value that can change, without a lock | a race: a fault of the program, as in Julia | the program |

The last two rows stay, because a program from Julia must run without a change. For both, the compiler gives a warning at the start of a task on another thread, by
[fact 8](../../plan/pending/the-summary-of-a-method-holds-its-facts.md), no shared state (step 5 of the plan of the tasks). It can not see which lock belongs to which value, so the warning also comes for a
correct program with a lock.

The system also writes into a value: the number of `objectid`, and the sign that C has the address. With threads, these writes are atomic, because they can come from two readers at the same time.

### A table that only grows

An ordinary array is not safe while one task reads it and another one grows it. `push!` changes its address, its count and its room, and a reader can see a half change. A lock at each read is safe, but it can be slow for a table
that many tasks read all the time.

The library gets a type for this. Its entries lie in blocks that never move, and an atomic count says how many entries are complete. Only one task at a time adds an entry, under a lock. It writes the entry first, and then the count. So a reader needs no lock. The type needs no new
kind of memory, only atomic fields and atomic elements of an array.

### A function that never races

```julia
struct Row                        # no part of it can change
    name::String
    count::Int
end

function add_row!(table::Arena{Table}, row::Row)
    keeps(never_races)
    enter(table) do root          # one task at a time
        push!(root.rows, row)
    end
end
```

`never_races` is a word for [a set of restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md). As each restriction, it only forbids. It holds for the function, for each function that it calls, and for each task that it starts:

- **A use of a common value that can change** is an error, but for the rows of the table above that are safe without the program.
- **A value that the function made itself,** and that nothing else holds yet, is free to change (fact 11). A variable that a started task uses counts as shared.
- **A use of an argument that can change** is allowed, a read as well as a change, because functions such as `sum` and `sort!` need it. The compiler says "races only through its argument 1", and each caller must show that this argument is its own. The
  caller that can not show it gets the error.
- **A call that the compiler does not know** is an error, such as a function from a field. A C function is an error too, when no declaration says that it has no state.
- **The functions of a lock and of a channel** change common fields inside, and they are right. A fixed list in the language names them. A program can not add a name to this list.

So a function with an ordinary lock beside its value can not keep the word, also when it is correct. The value must go into a closed arena first. The word says nothing about two tasks that wait for each other.

## A loan to other tasks

The loan comes in a later step than the wait. A task can lend a value of its arena to tasks that end before the block:

```julia
run_in_arena() do
    index = build_index(folder)                       # lies in the own memory
    parts = @sync [Threads.@spawn(find_all(lend(index), word)) for word in words]
    return join_parts(parts)
end
```

- **A `@sync` with a `lend` inside waits for each lent task,** also after an exception in its own body and after a stop by a person. In Julia, `@sync` does not wait when its own body throws. So a program can wait here where Julia goes on, and the
  guide must say it. The arena also counts its open loans, and the end of the block waits for them as a second safety.
- **Everybody only reads a lent value,** also the task that lent it, from the start of the helper to the end of `@sync`. It can not give the variable another value either. So no two tasks can race on it.
- **A helper that gets a loan runs in an arena of its own,** below the one of its parent. So a list of the helper can hold lent values, and the rule for references stays right.
- **The arena and those around it have no search while a loan is open,** because the stacks of other tasks hold their addresses: a lent value can refer to an arena further out. The search of the common memory also frees no value of these arenas that a stack of a helper names.
  The lent values alone are not enough for this, because a helper can read a `WeakRef` in one of them.
- **The `@sync` stands in the innermost block around the `lend`.** Else the block could end before the helper.
- **A helper that writes a value of its own into a common one** makes its arena join, and with it the arena of its parent, because its arena can refer to it. The normal ways for a helper are its result and `make_beside`.
- **A variable of the block that a helper writes** is an error, because the helper would put a value of its own memory into the arena of its parent.
- **The result of a helper is copied one time,** at the end of the helper. So `fetch(task) === fetch(task)` stays true. It can hold a lent value that can not change, such as a text of `index`, and the copy takes this value along.
- **`make_beside` with a lent value is an error,** because the helper would take memory from the arena of its parent on another thread.
- **An exception of a helper can hold a lent value,** such as the array of a wrong index. When it does, the arena of the parent joins at the end of the helper.

The compiler refuses a helper that changes a lent value, or that keeps one that can change. The facts of a method already say both: fact 2, what it changes, and fact 6, what it keeps. When it does not know a call of the helper, it refuses the loan. This replaces P17, which
said that a block starts no task and does not wait. A task that can outlive the block gets no loan.

## A closed arena

[A closed arena](memory-without-a-search.md#an-arena) refers to nothing outside. With threads, this needs four rules more:

- A `Task`, a lock and a condition can not lie in it, because they always lie in the common memory. The compiler gives an error.
- The start of a task inside `enter` can not take a value of the arena, because the task would run without the lock. This is an error, and not a join.
- The value of a `with` is copied when the block reads it. A `Counted` value is copied with its contents.
- `enter` writes the end of the stack to a known place, as a call of a C function does. So a search of the common memory finds the values of the callers, also when the thread does not stop.

## Who searches, and who stops

| Search | It starts from | It reads | It stops |
| --- | --- | --- | --- |
| of an open arena | the words of its task | the live values of this arena | its thread |
| of a closed arena | the words of the task inside, and the first value of the arena | the live values of this arena | the thread inside |
| of the common memory | the words of each task that lives | the live values of the common memory and of the open arenas of these tasks | all threads, but not one that keeps `never_searches` in a closed arena |

**The words of a task** are its whole stack, its registers, the values of each open `with`, the touched values, the last exception, and the values with a fixed address. The live values of an inner block count for the arena around it, and a search
that moves a value of the outer arena corrects them. A `WeakRef` to a value of the inner block that this search did not reach becomes empty, because the search can free what the value refers to.

**A task that nobody can wake** does not live ([tasks.md](../package/runtime/tasks.md#the-search-for-free-memory)). The search of the common memory frees it together with its arena. When C can still use a value in it that has a fixed address, the arena joins first. So the arena of a task that waits can be read only after the search reached the task.

`GC.gc()` starts the search of the common memory, also in a block, because a program can expect that a `WeakRef` to a common value becomes empty. `search_arena()` starts only the search of the arena.

**The search of the common memory must read the open arenas,** because their values hold common values. The other way is a list of all references that go out of an arena.
Each write of such a reference would then pay for the list. The live values of an arena are few, because its garbage goes early. Each stopped thread can read its own
arenas, all at the same time, when it knows that the task lives. Then one thread reads the common memory.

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

An `Owned` value has no other reference. So nobody can see if it was copied, and a move into another memory can copy it, but for a value whose address C has. A channel of `Owned` values carries them between two own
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

**The model is enough for a parallel check, but the compiler must change first.** Two sessions that know the parallel check looked at this on 2026-12-26 and agree. The first two points are built:

- The state of one computation, such as `open_reads`, `circle` and `part_marks`, is in an object of its own, `Worker` ([Question.gl](../../compiler/Question.gl)). The mark of a question that says who read it last is there too. So each thread can have its own `Worker`, in its own memory.
- The rows of the store do not depend on the order of the work ([decision 290](architecture-decisions.md#290-the-store-does-not-depend-on-the-order-of-the-work)). One transaction still writes them.
- The tables of the names, the questions and the answers must become tables that only grow.
- No worker waits for an answer of another one without an end, because two workers in one circle of functions would wait for ever. The model does not solve this.

**The search of the common memory decides how much 8 threads can give,** because it runs on one thread and stops all. [The probe with processes](../../plan/pending/the-processors-share-the-answers-of-a-check.md#38-what-the-probe-measures)
measured both checks of the whole editor on 2026-12-26. One process needs 72 to 81 s, and the search takes 46 % of the processor cycles in the parts that can be divided. From a run of 73 s the times of 8 threads are calculated:

| What lies in arenas | Bytes that become free there | 8 threads | of it all threads stopped |
| --- | --- | --- | --- |
| nothing | 0 % | 40 s | 33 s |
| each question, when the share is that of the whole `set` | 63 % | 19 s | 12 s |
| each question, when the share is that of the checks | 84 % | 12 s | 5 s |
| and the list of the parts that a question used (`find_marked_parts!`) | 94 % | 9 s | 2 s |

- The three shares come from [another probe](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#99-the-probe-of-the-open-arenas), whose program was not the editor.
- The other work divides evenly, and each thread is 1.14 times slower beside 7 others. The factor is measured with processes that share nothing.
- The searches of the arenas, the locks of the tables and the time until all threads stop are not in the table. So the real times are longer.

**The model promises no speed.** In the probe, 8 processes checked the whole editor only 3.1 to 3.6 times faster than one, with 4.1 times its memory. The search is the largest part of the loss: 4.4 of 11 s, calculated from the cycles.
The computer is not the main limit. A thread with an own memory also searches it, so the loss becomes smaller only as far as the arenas make the searches rare. The owner dropped the copies in the form of the probe on 2026-12-26.
The choice between copies and threads comes after the same probe with the open arenas.

[A small C program](../../plan/pending/a-task-has-a-memory-of-its-own.md#93-the-result-of-the-measurement) with the same share of the search shows what the model can give: 8 threads with own memories are 4.66 times as fast as 8 threads with one memory.
It has no unequal questions and no joins, and its common search runs on one thread. So it is no time for the editor.

## What changes in earlier decisions

| Earlier | Now |
| --- | --- |
| The controlled common part is only for the compiler and the server ([decision 7](../../plan/pending/the-processors-share-the-answers-of-a-check.md#2-what-is-decided), the owner, 2026-12-26) | The rules are for all programs. The common memory stays the default. |
| A search stops all threads ([the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md#5-tasks-and-threads)) | Only the search of the common memory does. |
| After a write that breaks the rule, the block frees nothing at its end (P15) | The arena joins the common memory at the write. |
| A block starts no task and does not wait (P17) | It can wait. Later it can also lend values to tasks that end before it (the owner, 2026-12-26). |
| A search in a block reads the whole memory (section 10.4 of the plan) | It reads only the arena and those inside it. |
| Only a text that comes out of `make_beside` is copied (section 10.2 of the plan) | Texts and small values that can not change are copied at each write into an older value. |
| The compiler shows for a write that it follows the rule, and leaves the check out (P14) | Each write of a reference has the check. The decision of the owner in P14 stays: no word of a program turns a check off. |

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

Then the assistant asked two more questions in one message. The owner answered both with *"Yes to all"*:

5. Does the own memory on one thread come before the check on all processors, as the assistant recommends, or after it?
6. Are the design and the plan approved as the model for all programs of Giulia, with the other proposals of the assistant? This starts no step and allows no land.
