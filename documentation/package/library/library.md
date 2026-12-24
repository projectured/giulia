# The library

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [language.md](../compiler/language.md), [git.md](../server/git.md), [architecture-decisions.md](../../design/architecture-decisions.md)

The language itself has only a few functions, such as `length`, `push!` and `codeunit`. The library has the functions of Julia that a program needs beside them,
such as `startswith` and `clamp`. It is a program of Giulia in the folder [library/](../../../library/). This document says what the library has, how a program takes
it, how a person or an agent adds a function, and what shows that a function gives the result of Julia.

## What it has

| Group | Function | For |
| --- | --- | --- |
| [library/text.gl](../../../library/library/text.gl) | `isempty`, `nextind`, `prevind`, `thisind` | a `String` |
| | `startswith`, `endswith`, `occursin` | a `String` with a `String` or a `Char` |
| | `join` | a `Vector{String}` with no separator, with a `String` or a `Char`, or with two `String`s, of which the second one stands before the last text |
| | `repeat` | a `String` or a `Char` with an `Int` |
| | `lowercase`, `uppercase`, `textwidth` | a `String` |
| | `lpad`, `rpad` | a `String` and the number of columns, with no pad, with a `String` or with a `Char` |
| [library/character.gl](../../../library/library/character.gl) | `isdigit`, `isletter`, `lowercase`, `uppercase`, `textwidth` | a `Char` |
| [library/number.gl](../../../library/library/number.gl) | `max`, `min` | two or three values of the type `Int`, or of the type `Float64` |
| | `clamp`, `abs`, `sign`, `mod` | `Int`, or `Float64` |
| | `floor`, `ceil` | `Float64` |
| | `fld`, `cld`, `mod1`, `isodd`, `iseven` | `Int` |
| [library/output.gl](../../../library/library/output.gl) | `take!` | an `IOBuffer` |
| | `get` | an output, a key and the value for an output without the key |
| | `sprint` | a function that takes an output and no, one or two values more, with the keywords `context` and `sizehint`. `context` is an output with keys, or `nothing`. |
| [library/array.gl](../../../library/library/array.gl) | `isempty`, `item in items`, `resize!`, `empty!` | a `Vector` |
| [library/function.gl](../../../library/library/function.gl) | `x \|> f` | a value and a function that takes it |
| | `any`, `foreach`, `findfirst` | a function and a `Vector` |
| | `identity` | each value |
| [library/order.gl](../../../library/library/order.gl) | `sort!` | a `Vector`, with the keywords `lt`, `by` and `rev` |
| [library/reference.gl](../../../library/library/reference.gl) | `Ref(value)`, `Ref{T}(value)`, `Ref{T}()`, `reference[]`, `reference[] = value` | an object that holds one value, also [for a call of C](#ref) |
| [library/task.gl](../../../library/library/task.gl) | `istaskdone`, `istaskfailed` | a `Task` |
| | `ReentrantLock()`, `lock`, `unlock`, `trylock`, `islocked` | a lock; `lock(action, owned)` calls a function while the task has the lock |
| | `LockedCondition()`, `LockedCondition(owned)` | the `Threads.Condition` of Julia, with the functions of a lock, `wait` and `notify` |
| | `Event()`, `Event(autoreset)`, `reset` | the `Base.Event` of Julia, with `wait` and `notify` |
| | `Timer(delay; interval)`, `Timer(callback, delay; interval)`, `isopen`, `close` | a timer, with `wait` |
| | `timedwait(test, timeout; pollint)` | a wait for a function that gives `true` |
| [library/channel.gl](../../../library/library/channel.gl) | `Channel(size)`, `Channel()` | a line of values from task to task, the `Channel{Any}` of Julia, with `wait` and `fetch` |
| | `put!`, `take!`, `isready`, `isempty`, `isopen`, `close`, `bind` | a `Channel` |

The other functions of the files, such as `append_bytes!` and `throw_bounds_error`, are parts of these. Julia has no function with their names.

A function throws the exception of Julia in each case where the one of Julia throws. The text of a message can be another one.

## The tables of characters

Which character is a letter, which other case it has and how many columns it takes comes from Unicode. Julia has this in its own copy of the C library utf8proc. The library has it in five
constants of `library/character.gl`, which are texts of 18 KB together. [make-character-tables.jl](../../../test/make-character-tables.jl) writes them from the functions of Julia.

- **Why no C library:** each machine and each executable would need utf8proc, and another version of it knows other characters. So a result would depend on the machine
  ([decision 56](../../design/architecture-decisions.md#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies)).
- **The form:** a table is a list of ranges in their order, and each number has five digits. So `find_table_entry` halves the table until one entry is left, and it reads the text in its place. ASCII needs no table.
- **The test** compares each number up to 2,097,151 with Julia. The last code point of Unicode is 1,114,111, and Julia answers for the numbers above it too. When a new version of Julia knows more characters, the
  test fails, and the script writes the tables again.

## The functions for arrays

The groups `library/array.gl`, `library/function.gl` and `library/order.gl` have the functions for arrays that the cells of the editor call:

```julia
function drop_reader!(readers::Vector{WeakRef}, reader)
    place = findfirst(entry -> entry.value === reader, readers)
    place === nothing && return false
    readers[place] = readers[length(readers)]
    resize!(readers, length(readers) - 1)
    return true
end
```

- **The compiler must know the type of the array,** because each function has a type parameter for the items. The type of the items can be open: `isempty(items::Vector{Any})` works, and `isempty(value)` with a `value::Any` is an error.
- **`item in items` compares with `other == item`,** as Julia does. So it calls the `==` of the program for its structs, two values without such a method are equal when `===` says it, `1 in [1.0]` is `true`, and a `NaN` is
  in no array. The language has no `missing`, so the answer is always a `Bool`. The compiler must know the type of `item` too. When it does not, `any(other -> other === item, items)` works.
- **`sort!` keeps the places of two items that are equal in the order,** also with `rev = true`, as in Julia. How often it calls `lt` and `by` differs from Julia.
- **An argument with a type makes a closure faster:** `any((entry::Entry) -> entry.place > 3, entries)` takes no measurable time beside the loop. Without the type, each item gets a box.
- **What is missing:** `resize!` to a longer array, which is an `ErrorException`; the order of two texts, which [the language](../compiler/language.md#limits-of-today) does not have; `any(items)` without a function; `in(items)`; and all these functions for a tuple, a range, a set or a dictionary.

## `Ref`

A `Ref{T}` holds one value of the type `T`, which can change. A program uses it for a value that a closure or another method changes, and for a value that C reads or writes:

```julia
width = Ref{Cint}(0)
height = Ref{Cint}(0)
ccall((:SDL_GetWindowSize, SDL), Cvoid, (Ptr{Cvoid}, Ptr{Cint}, Ptr{Cint}), window, width, height)
width[] + height[]                           # what C wrote
```

- **It is ordinary code:** a struct with one field and three methods. Only the call of C is a rule of the compiler ([language.md](../compiler/language.md)), and it knows the struct by its name and its form.
  So a rename of `Ref` gives an error at each call of C that takes one.
- **`Ref{T}()` starts with zeros** when `T` is a type of numbers, an address, or a struct with only such fields. In Julia its bytes can be of any value. For another type, such as `String`,
  the call throws an `UndefRefError`. Julia throws it at the first read.
- **What is missing:** `Ref(values, 2)`, the `Ref` of an element of an array, `isassigned`, and `Ref` as an abstract type with structs of the program below it.

## The tasks

The groups `library/task.gl` and `library/channel.gl` have what tasks use to wait for each other. Each part is ordinary code on `Base.Condition`, the list of tasks that [the language](../compiler/language.md#tasks) has:

```julia
function add_all(names::Vector{String}, owned::ReentrantLock, added::Event)
    for name in names
        lock(owned) do
            write_name(name)                     # no other task that takes the lock is here
        end
    end
    notify(added)                                # each `wait(added)` goes on
end
```

- **The order is that of Julia with one thread.** A task that wants a lock first lets the other tasks run 40 times, and then it waits in the list. So the task that gets the lock is the same one as in Julia, and a
  comparison of random programs shows it.
- **Two names differ,** because a definition has no module: `LockedCondition` is `Threads.Condition`, and `Event` is `Base.Event`. A program that has a struct `Event` of its own keeps it beside the one of the library.
- **An exception from outside** (`schedule(task, exception; error = true)`) ends the wait for a lock, for an event or for a timer. A task that waits for a condition takes its lock again before it gets the exception.
  A stop by a person does the same, and a lock that `lock(owned) do` took always goes back.
- **A timer has a task of its own,** which starts at its first time. The time counts from the moment when the program makes the timer, so late timers call their functions in the order of their times, as in Julia. So a run with an open timer is no run in which each task waits. `close(timer)` ends the waits for it with an `EOFError`, and lets the other tasks run, as in Julia.
  The function of a timer runs in one more task, and an exception in it is one line on the standard error.
- **A channel holds values of each type.** So `take!(channel)` has the type `Any`, and a program writes `take!(channel)::Int`. `Channel{T}` comes with the type parameters. A channel has no lock, because its functions stop
  only where they wait.
- **What is missing:** the keyword `first` of `wait(condition)`, `trylock(action, owned)`, `lock` of a timer or of a channel, `Channel(f)` with the function of a task, `for value in channel`, `isfull`, and `push!`, `popfirst!`
  and `empty!` of a channel.

## A program takes the library

The library is a branch with the name `library` in a store. Git brings it there, from the folder of a clone of Giulia:

```
giulia load library library                  # the folder `library`, into the branch `library`
giulia branch hanoi library                  # a new program that starts with the whole library
giulia merge library main                    # the library, or its newer version, for a program that exists
giulia merge library main --only min         # one function
```

- **Its definitions are things as all others.** A use holds the number of its thing and not its name. So a program can have a `max` of its own beside the one of the library, and each
  use keeps its own one. The answer of the merge names both under `same_names`, and the text shows them with their numbers, as `max₁` and `max₂₃`.
- **An unused function costs nothing in a run.** The server compiles a function when a test or a program calls it.
- **A program changes a function of the library** as each other function, and it can add a method to one. The next merge keeps this change.
- **One function comes without what it calls.** `--only min` is enough, because `min` calls only itself. `startswith` calls `nextind`, and `nextind` calls others. The answer names what is missing
  under `errors`, one step at a time, and the next merge can name it. [Step 3 of the plan of the small merge](../../../plan/pending/a-merge-brings-single-definitions.md#4-the-steps) gives one option for all of them.

## Add or change a function

1. Load the library into a store, and change the branch `library` with `giulia set`, as each other program. A new function goes into the group of its kind of value. `giulia load` reads the last commit of
   the clone and not its files, so commit a change before you load again.
2. Write our own simple code for the kinds of values that a program needs now ([decision 56](../../design/architecture-decisions.md#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies)). A kind that is missing is an error. It must never give a wrong
   result. Code that follows a file of Julia line by line needs a row in [THIRD-PARTY.md](../../../THIRD-PARTY.md).
3. Write the program back with `giulia save library <clone>/library`. Do not change the files with an editor: the numbers of the definitions and the file `hash` must fit to the text ([git.md](../server/git.md)).
4. Add the kind of call to `LIBRARY_CALLS` in [LibraryComparison.jl](../../../test/LibraryComparison.jl), with a function that draws random arguments. Draw the arguments that are hard: the ends of the range, an empty text, a byte
   that belongs to no character, `-0.0`, `NaN`. The test fails when a function has no kind of call.
5. Run `julia --project test/runtests.jl LibraryFunctionTest` and `julia --project test/run-comparisons.jl library`.

## What shows that a function is right

Each kind of call of a text or of a number gets the same random arguments in three ways, and the three results must be equal:

| Way | A difference means |
| --- | --- |
| stock Julia with its own function | this is the expected result |
| stock Julia with the code of the library | the code of the library is wrong |
| Giulia with the code of the library | the compiler or the run process of Giulia is wrong |

- **A result is** the value with its bits, or the type of the exception, and the index of a `StringIndexError`. Two `NaN`s are equal, and the comparison counts those with other bits
  ([decision 58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia)).
- **Random programs of the whole language** also call the functions of the library, so each function is copied into other code and runs beside it.
- **The short comparison** before a land gives each kind of call 20,000 random arguments ([testing-guide.md](../../guide/testing-guide.md#the-random-comparisons)).

[LibraryFunctionTest.jl](../../../test/LibraryFunctionTest.jl) makes 100 calls of each kind in the three ways, without the random programs. It compares each character with Julia. It also loads the folder into a new store, writes it
again and compares the files, and merges the library into a program that has a `max` of its own. A program with each use of a `Ref`, also in calls of C, gives what it gives with the `Ref` of Julia.

[ArrayLibraryTest.jl](../../../test/ArrayLibraryTest.jl) runs the functions for arrays with random arrays of numbers, texts, symbols, tuples, structs, arrays and open values, in Giulia and in stock Julia with its own functions. It has the
calls that the cells of the editor make, and functions that change the array while the library reads it.

[TaskLibraryTest.jl](../../../test/TaskLibraryTest.jl) compares both groups of the tasks. A random program has up to 12 tasks with two locks, two conditions and two events, or with four channels. Each task takes its next action from one list, so a task that
runs too early changes each action after it. The three ways of the table above must give one log. A program with timers looks at the clock before each wait, and tries again with longer pauses when the machine was too slow for its order.

## Limits of today

- **Only the functions for arrays that the cells call.** The text of the others is in [probe/library-of-arrays/](../../../probe/library-of-arrays/), and stock Julia gives the right results with it. They wait for the
  ranges, `AbstractVector{T}` and the lists from a rule ([the plan](../../../plan/pending/the-language-gets-the-values-of-julia.md#what-the-first-half-of-part-52-found)).
- **Functions that wait for the language:** `strip`, `rstrip` and `split` give a part of a text, `replace` takes `a => b`, and `divrem` gives a tuple. The language has none of these three.
- **Kinds of values that are missing:** other numbers than `Int` and `Float64`, an `Int` together with a `Float64`, more than three values for `max` and `min`, `floor(Int, number)` and `ceil(Int, number)`,
  `join` of a list that has other values than texts, and `lpad` and `rpad` of a number or a character. The compiler names the methods that exist.
- **A `Char` whose bytes are not the UTF-8 of its code point** throws an error in `join`, `repeat`, `lpad` and `rpad` when it is the separator, the text or the pad, because the language has no way to read its bytes.
- **Time:** `join`, `repeat`, `lpad`, `rpad` and the functions for the case of a text write one byte after the other and copy the result once, and `endswith` compares one byte after the other. [The plan](../../../plan/pending/the-language-gets-the-values-of-julia.md#what-part-51-found) has the
  time of each function beside that of Julia.
