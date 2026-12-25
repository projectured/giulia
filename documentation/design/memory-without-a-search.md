# Memory without a search

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [memory.md](../package/runtime/memory.md), [architecture-invariants.md](../rule/architecture-invariants.md)

This document says how a program could get memory back before a search, and how a part of a program could run without any search. **Nothing of it is
built.** It is the result of a discussion with the owner on 2026-12-22. The owner approved [the
plan](../../plan/pending/a-part-of-a-program-runs-without-a-search.md) on the same day, with its proposals P1 to P11. The names of functions, types and
restrictions are those of the plan, and nobody used them yet. [The open arenas](#an-open-arena) came to this document on 2026-12-24, with the
proposals P12 to P18, which the owner approved on that day. On the same day the owner dropped the [early release](#early-release-at-the-end-of-a-call).

## The goals

Today a value becomes free only in a search ([memory.md](../package/runtime/memory.md#the-search)). A search starts after 256 MB of new pages, and it
stops the program. The owner gave two goals:

1. **A part of a program never pauses.** A stop of 10 to 20 µs is already too long for a simulation in real time.
2. **A program needs less memory,** because values become free earlier than at the next search.

The result must be a part of the language, and not a tool for one kind of program.

## What is decided

| Decision | Source |
| --- | --- |
| The two goals above | the owner |
| One program can use the search in one part, and other ways in another part | the owner asked for this |
| A part with memory of its own can have two variants: it can search this memory, or it can not | the owner |
| A free thread can take such a part over from another thread | the owner |
| The same type can be an ordinary shared value in one place and have one owner in another place | the owner |
| So a wrapper type says how a place holds a value, and not the type of the value | the owner proposed it, and the assistant agreed |
| Each loan is visible in the text | the owner |
| A loan is a call of a function, and not an operator | the owner asked for it, and the assistant agreed |
| Only the compiler decides that a write in an open arena needs no check, and no word of a program does | the owner |
| No early release at the end of a call: the facts for its proof cost more than the searches | the assistant proposed it, and the owner agreed on 2026-12-24 |

Everything else in this document is a proposal of the assistant. The owner approved P1 to P11 of the plan with the plan, and P12 to P18 on 2026-12-24.

## The words

| Word | What it means here |
| --- | --- |
| arena | memory with values of its own, which one task at a time can enter. Without another word, it is the closed one. |
| open arena | the memory of one block, whose values can refer to older values outside |
| place that owns a value | a variable, a field or an element of an array that keeps a value alive |
| loan | the use of a value by code that does not own it |
| fresh value | a value that nothing else holds. It is fact 11 of [the plan of the facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md). |

Two other words have a different meaning in Giulia ([concepts.md](concepts.md#the-words)): a region is the memory of one run, and a holder is a process
of the server.

## The parts

Each part is useful alone, and each one needs less from the programmer than the next one:

| Part | Who needs it | What the programmer writes |
| --- | --- | --- |
| [early release](#early-release-at-the-end-of-a-call) at the end of a call, which is dropped | each program | nothing |
| [arenas](#an-arena) | programs with tasks, or with data that dies together | `Arena`, `enter`, `try_enter`, `close` |
| [open arenas](#an-open-arena) | a piece of work that reads the rest of the program and leaves little behind | `run_in_arena`, `make_beside` |
| [wrappers](#the-wrappers) | code that must not search | `Owned`, `Counted`, `lend`, `share` |
| [restrictions](#a-function-that-never-searches) | code with a deadline | `keeps(never_searches, never_waits)` |

One rule is below all of them: **a reference can point only to a value that lives at least as long as the value that holds it.**

## Early release at the end of a call

**This part is dropped.** In the compiler, the facts for its proof cost about 20 times as much as all searches of the run
([the second probe](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#97-the-probe-again-on-the-main-of-2026-12-24)). [An open arena](#an-open-arena) aims at
the same memory and needs no proof for each value. The rest of this section says what the idea was.

```julia
function count_words(text::String)::Int
    words = split(text)              # nothing holds `words` after the call
    return length(words)             # so its memory becomes free here
end

function add_first_word!(index::Index, text::String)
    words = split(text)
    push!(index.words, words[1])     # `index` lives longer, so this word waits for a search
end
```

The compiler releases a value at the end of the call when it can show that nothing holds the value after the call. When it can not show this, the
value waits for a search, as today. So no program is refused, and no result changes.

**An early release alone does not lower the memory of a long run.** The values that stay still fill the 256 MB, only later. The memory goes down when
the limit for the start of a search goes down too. The editor in Julia makes 4.7 MB of new data for each key ([the plan of the
memory](../../plan/pending/the-program-gets-its-memory-back.md#3-what-the-measures-showed)), so:

| Computed for the editor | Limit | Keys between two searches |
| --- | --- | --- |
| today | 256 MB | 54 |
| 90 % of the bytes become free early, same limit | 256 MB | 540 |
| 90 % of the bytes become free early, lower limit | 26 MB | 54 |

The 90 % is an assumption for the editor. [The probe](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#9-the-results-of-the-probe) measured the
compiler: 90 to 95 % of its bytes die early, and with one object for each place that makes a value, the compiler can show it for 56 to 73 %.

- **A short run gains at once.** A run that makes less than 256 MB has no search, so it holds all its dead values until its end.
- **Large arrays are a simple first case.** When an array outgrows its room, its elements move to a new block, and the old block waits for a search.
  The old blocks of one array add up to almost the size of its last block. A block of more than 16 KB has pages of its own, so it could become free at
  once. This needs a check that no code, no other thread and no C function still uses its address.
- **A lower limit works without any proof** when few values are alive. In the probe of the plan, a search with one document takes about 4 ms. With a
  limit of 64 MB, 1,000 keys would need about 73 searches, so 0.3 s in all.

## An arena

```julia
index = Arena(() -> build_index(folder))    # makes its first value inside a new arena

count = enter(index) do root                # another task that enters waits
    add_file!(root, path)                   # new values lie in the arena
    length(root.names)                      # the result goes out as a copy
end

close(index)                                # all its memory becomes free at once
```

An arena is a value of the program. One task at a time can enter it, on any thread, and `try_enter` does not wait. So a free thread can take over the
work on an arena from another one. The room of the machine, from `next` to `end`, belongs to the arena that the task entered.

**No reference goes into an arena or out of it.** Giulia has no global state
([GAR-NO-GLOBAL-STATE](../rule/architecture-invariants.md#gar-no-global-state)), so code inside an arena reaches only what came through a door. The
compiler checks the doors, and not each write:

| Door | Rule |
| --- | --- |
| an argument, and a variable that the block uses | it is copied into the arena |
| a scoped value whose type can change | an error. The program gives the value as an argument. |
| the result, and an exception that leaves the block | it is copied out |
| the end of the arena | `close` frees it, or the arena becomes ordinary memory of the run without a copy. An arena that nobody closes becomes free when a search finds no reference to it. |
| another arena | an error. An arena does not lie in another one, and a block can not enter a second one. A mailbox of a fixed size carries copies between two arenas. |

This gives four things:

- **A search of the run does not read an arena,** and it does not wait for a thread that keeps `never_searches` inside one. The thread counts as
  stopped, as a thread inside a C function does ([the plan of the
  tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md#6-the-stop-of-a-thread)).
- **An arena can have a search of its own.** This search stops only the task inside, and `search_arena()` starts it at a moment that the program
  chooses.
- **The same machine code runs inside and outside.** The code takes memory from the room of the machine, and `enter` exchanges the room. So `sort` has
  one code, and no signature mentions memory.
- **A value that never changes can be common.** Tasks can read a common arena without a lock and without a count when all types in it can not change.

**The two variants** belong to the functions, and not to the arena. So one program can use both at different times:

```julia
function simulate(configuration::Configuration)   # runs inside an arena
    network = build_network(configuration)        # can search: ordinary code
    search_arena()                                # one search before the clock starts
    run_events!(network)                          # keeps `never_searches`
    return get_results(network)                   # can search again
end
```

A function that can search can call one that never searches. The compiler refuses the other direction.

## An open arena

A closed arena copies each argument in. A piece of work that reads a large program or a large document needs another form:

```julia
number = run_in_arena() do
    text = compute_text(program, question)     # reads `program` outside, without a copy
    return add_answer!(program.answers, text)  # the one text that stays is made outside
end                                            # all else that the block made becomes free here
```

- **A value of the arena can refer to each older value.** An older value can not refer to a value of the arena.
- **What stays is made outside.** The new block of an array that grows lies where the array lies, and `make_beside(container) do … end` makes new values where the container lies.
- **The compiler shows for a write that it follows the rule, or it gives the write a check.** A program can not turn this check off.
- **A write that breaks the rule stays, and memory stays safe.** The block then frees nothing early, and its values wait for a search as ordinary ones.
- **The end of the block reads no stack.** The block is a function that ended. Its result and an exception are copied out.
- **One task uses it.** The block starts no task and does not wait. Open arenas can lie in each other.

[Section 10 of the plan](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#10-the-open-arenas) has the rules and the end of a block.

**What the probe showed.** In a `set` of a large program, 63 % of the bytes that the compiler takes become free at the end of a question ([the probe](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#99-the-probe-of-the-open-arenas)).
The limit for a search decides whether the program gets less memory or fewer searches from this. An arena frees only garbage, so the memory that lives stays.

## The wrappers

A wrapper says how a place holds a value. The type of the value knows nothing about it.

```julia
shared = Packet(chunk)                    # an ordinary value, as today
packet = Owned(Packet(chunk))             # this place owns the packet
queue::Vector{Owned{Packet}}              # the queue owns its packets

if is_for_me(state, lend(packet))         # the function can use the packet only during the call
    state.count += 1
else
    push!(queue, packet)                  # no `lend`, so the queue owns it now
end                                       # in the first case, the packet becomes free here
```

| Type of a place | Places that own it | The value becomes free |
| --- | --- | --- |
| `Packet` | any number | in a search, or earlier with a proof |
| `Owned{Packet}` | one | at the last use, or when its place gets another value |
| `Counted{Chunk}` | counted | when the last place that owns it goes |

`is_for_me(state::Controller, packet::Packet)` works for all three, with one machine code. `lend` and `share` are small functions of the library, and
a small function is copied into its callers ([decision 18](architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)):

```julia
function lend(owned::Owned{T})::T where {T}
    return owned.value
end
```

### The rules

1. **A move ends the old name.** A wrapper that goes into a call, a field or an array without `lend` or `share` is given away. A later use of the old
   name is an error.
2. **A loan can not be kept.** The code that gets it can not store it where it lives longer than the loan. A result that is a part of a loan is a loan
   too. The [summary](../../compiler/Summary.gl) of a method says which arguments its result can be or hold, so the programmer writes no lifetime.
3. **`Owned(x)` and `Counted(x)` need a fresh value.** For another value, the program writes `Owned(copy(x))`, and the copy must include each part
   that `Owned` includes.
4. **`Owned` includes each value that its value reaches,** but stops at a `Counted`. So the parts of a packet become free with it, and a chunk that
   other packets share does not. A value that goes into an owned value must be fresh, or a wrapper.
5. **`share` adds a place that owns a `Counted`,** and a loan of a `Counted` only reads. So a counted value holds only values that existed before it,
   and no cycle can come into being, also with arrays. Each other use of a `Counted` moves it, as rule 1 says.
6. **While a loan is in use, nothing can release what it names.** The compiler refuses this program:

   ```julia
   tags = lend(packet).tags
   replace_tags!(lend(packet))         # nothing owns the old tags now, so they would become free
   print_tags(tags)                    # this would read free memory
   ```

   Only a write that releases a value is refused. A write such as `state.count += 1` is allowed during a loan. So the rule is weaker than the rule of
   Rust, in which a value with a writer has no other user.

The rule for a loan belongs to the field `value` of a wrapper, and not to the name `lend`. So a function of a program that gives a part of a loan
needs no new rule.

## A function that never searches

`never_searches` and `never_waits` are two words for a set of restrictions ([a function keeps a set of
restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md)). As each restriction, they only forbid, and they change no result.

| The compiler refuses in such a function | Why |
| --- | --- |
| a new ordinary value that something holds after the call | nothing says when it becomes free |
| a reference to a value outside of the arena | a search can move this value |
| a `Counted` in a new ordinary value | the count would never go down |
| with `never_waits`: a lock, `enter`, and each other wait | the wait can be long |
| a C function without a declaration | nothing says what it does |

A program can start with the search and get the restriction later. Each error then names a value without a known end.

**What remains is not a pause of Giulia, but it takes time:**

- The program must reserve the memory of the arena and write to it before the start, because Linux gives a new page slowly.
- An array that grows copies its elements. A deadline needs an array with enough room from the start.
- The release of a large structure takes time for each of its values. It must become free in small parts.
- A long loop is still long, and Linux can interrupt a thread.

## What stays as it is

- **[GAR-RESULT-OF-JULIA](../rule/architecture-invariants.md#gar-result-of-julia).** In stock Julia, `Owned` and `Counted` are structs with one field,
  `lend` reads the field, `share` gives its argument back, and `enter` is a lock with copies at the doors. So each accepted program gives the result
  of stock Julia.
- **A program without the new words** has no new error and no new rule.
- **The search stays the last way.** Each value that nothing else releases is found by a search, but for a function that forbids it.

## What was rejected

- **Lifetimes in the signature of a function,** as in Rust. The compiler has the summary of each method, so it computes them. A signature then says
  nothing about memory.
- **A word at the type,** such as "each `Packet` has one owner". The same type could then not be an ordinary shared value, not even in a test.
- **The operator `packet[]` for a loan.** It looks like the read of an array, `queue[1][]` is hard to read, and nobody can search for it.
- **A loan without a sign in the text.** It is shorter, but a reader does not see where a value is lent and where it is given away.
- **A release by hand.** A wrong one breaks memory.
- **Regions with a check at each write,** as in [JuliaLang/julia#63038](https://github.com/JuliaLang/julia/pull/63038). Each write of a
  pointer then has a check, and the end of a region reads the stacks of all threads. A fault shows only when the program runs. The compiler of Giulia
  can check the doors of a closed arena before the run. [The open arenas](#an-open-arena) take from these regions that a value can refer to an older one,
  and they need neither a check at each write nor a read of the stacks.

## What the regions of Julia show

The numbers are from [the measurements of this pull
request](https://github.com/levy/julia/blob/gc-regions-master-evidence/contrib/memory-regions/MEASUREMENTS.md), on one machine with 32 processors.
They show what a region can give, and nothing about Giulia.

| What | Without regions | With regions |
| --- | --- | --- |
| the longest of 20 million events, in `tail.jl` | 3.9 ms | 0.09 ms |
| a linked list that dies as a whole, 3 rounds | 2.19 s | 0.58 s |
| a tree of transactions with no work in each one, 80,000 keys, 4 threads | 28 ms | 64 ms |
| the search of one region, 5 million events, 50 searches | | 3.2 to 10.1 µs in the median, 18 µs at most |
| the check of the stacks at the end of a region, median | | 27 µs with 1 thread, 105 µs beside 29 other threads |

So regions take pauses away, but they do not make each program faster. The largest memory of a program was about the same with and without them. The
pages of a region never go back to the system.

## The costs and the limits

- **Data that points to itself everywhere stays with the search.** The cells and the documents of an editor have no known end. The wrappers fit values
  such as packets, events, layouts and the results of a parser.
- **The compiler must see that two values are apart.** Today all values that a method makes are one object for the summary. So one value that stays
  makes the others unproved too. Where the compiler can not see it, a loan must be shorter, or the program copies.
- **A call that selects its method when the program runs** is unknown, and so is a function from a field, until the function has a set of
  restrictions.
- **An edit reaches further.** When a method starts to keep its argument, each caller that relied on the proof needs new machine code. A restriction
  at the method stops this there.
- **The search of an arena is short only for a small arena.** Its time follows the live values. In the probe of the plan of the memory, a search with
  1.5 million of them took 59 to 87 ms.
- **An arena needs at least one page of 64 KB,** so 10,000 arenas need 655 MB. Small parts of a program must share an arena.
- **A `throw` cleans nothing on its way.** It jumps to the `catch`, so a function that holds a wrapper needs a hidden `finally`. In the same probe, to
  enter and leave a `try` took 1.2 ns.
- **One small value can not become free today.** New values lie one after the other in a page. The wrappers need places of equal size that a new value
  can use again.
- **General code can make a second owner.** `values[index]` in a `Vector{Owned{Packet}}` can only lend, and `pop!` must move. A library function that
  copies an element is refused for this type.
- **A count can be too high.** Giulia has no finalizers, so a search that frees an ordinary value does not lower the counts in it. This is safe,
  because the counted value then waits for a search too.
- **An exception can leave an arena with data that is half changed,** as with locks.
- **A request of an agent** stops all tasks and copies the process, and after the copy the first write to each page is slow. So a request must wait
  for the end of a part that never pauses.

## What it needs first

| What | Where | For |
| --- | --- | --- |
| facts 6 and 11: a method keeps no reference to an argument, and its result is fresh | [the plan of the facts](../../plan/pending/the-summary-of-a-method-holds-its-facts.md), steps 7 and 8, which are done | each part |
| type parameters, and functions as values | [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) | the wrappers, the block of `enter` |
| tasks, threads and locks | [the plan of the tasks](../../plan/pending/a-program-has-tasks-files-and-processes.md) | the arenas |
| a set of restrictions for a function | [the plan of the restrictions](../../plan/pending/a-function-keeps-a-set-of-restrictions.md) | `never_searches`, `never_waits` |

## Open questions

[The plan](../../plan/pending/a-part-of-a-program-runs-without-a-search.md#2-what-is-decided) answers each question that the discussion left open. Two
questions needed a measurement, which was step 1 of the plan. Its answers led to the decision to drop the early release:

1. **How much dies early?** The share of the bytes that die before the call that made them returns, and the part of this share that the compiler can
   show, decide the value of the early release. In the compiler, the proof reaches
   about one half of the bytes with a release of each value on its own, and almost none with a release of the whole memory of a call. But the
   facts for this proof cost about 20 times as much as all searches of the run.
2. **Two kinds of values in one call.** Values that end with the call and values that stay need different pages, or a copy of the values that stay.
   Which way is better? The probe proposes different pages. A copy of the result reaches 33 to 35 % of the bytes.
