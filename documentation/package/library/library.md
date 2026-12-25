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
| [library/set.gl](../../../library/library/set.gl) | `IdSet{T}()`, `push!(set, key)`, `key in set`, `length`, `isempty`, `==` | a set that asks "is it the same object?" with `===` |
| [library/reference.gl](../../../library/library/reference.gl) | `Ref(value)`, `Ref{T}(value)`, `Ref{T}()`, `reference[]`, `reference[] = value` | an object that holds one value, also [for a call of C](#ref) |
| [library/task.gl](../../../library/library/task.gl) | `istaskdone`, `istaskfailed` | a `Task` |
| | `ReentrantLock()`, `lock`, `unlock`, `trylock`, `islocked` | a lock; `lock(action, owned)` calls a function while the task has the lock |
| | `LockedCondition()`, `LockedCondition(owned)` | the `Threads.Condition` of Julia, with the functions of a lock, `wait` and `notify` |
| | `Event()`, `Event(autoreset)`, `reset` | the `Base.Event` of Julia, with `wait` and `notify` |
| | `Timer(delay; interval)`, `Timer(callback, delay; interval)`, `isopen`, `close` | a timer, with `wait` |
| | `timedwait(test, timeout; pollint)` | a wait for a function that gives `true` |
| [library/channel.gl](../../../library/library/channel.gl) | `Channel(size)`, `Channel()` | a line of values from task to task, the `Channel{Any}` of Julia, with `wait` and `fetch` |
| | `put!`, `take!`, `isready`, `isempty`, `isopen`, `close`, `bind` | a `Channel` |

| [library/path.gl](../../../library/library/path.gl) | `joinpath` | two to six names, or a `Vector{String}` |
| | `dirname`, `basename`, `splitdir`, `splitext`, `splitpath`, `normpath`, `isabspath`, `isdirpath` | the name of a file or a folder |
| [library/file.gl](../../../library/library/file.gl) | `isfile`, `isdir`, `islink`, `ispath`, `filesize`, `filemode`, `mtime`, `ctime`, `stat`, `lstat`, `samefile` | a path, or a `StatStruct` that `stat` gives |
| | `readdir`, `walkdir`, `realpath`, `readlink`, `pwd`, `abspath`, `relpath` | a path |
| | `read(path)`, `read(path, String)`, `readlines`, `eachline`, `write(path, text)`, `write(path, bytes)` | a whole file |
| | `mkdir`, `mkpath`, `rm`, `cp`, `mv`, `rename`, `touch`, `chmod`, `symlink` | the changes of files and folders, with the keywords of Julia |
| | `tempdir`, `tempname`, `mktempdir` | a file or a folder that nobody needs later |
| [library/stream.gl](../../../library/library/stream.gl) | `open(path, mode)`, `open(path; read, write, create, truncate, append)`, also with a function first, `close`, `isopen`, `isreadable`, `iswritable`, `flush` | a file that stays open, an `IOStream` |
| | `eof`, `peek`, `read(file)`, `read(file, count)`, `read(file, String)`, `readline`, `readlines`, `eachline`, `readuntil` | its bytes from the position on |
| | `write` of a text, a byte or bytes, `print(file, …)`, `println(file, …)` | what goes into it |
| | `position`, `seek`, `seekstart`, `seekend`, `skip`, `mark`, `reset`, `unmark`, `ismarked`, `filesize`, `truncate` | its position and its size |
| [library/standard.gl](../../../library/library/standard.gl) | `stdout`, `stderr`, `devnull` with `write`, `print`, `println`, `show`, `flush` | the output of the process |
| | `stdin` with `eof`, `peek`, `read`, `readline`, `readlines`, `eachline`, `readuntil`, `readavailable`, `bytesavailable`; `readline()`, `readlines()`, `eachline()` | the input of the process |
| [library/command.gl](../../../library/library/command.gl) | `Cmd` with the keywords `dir`, `env`, `ignorestatus` and `detach`, `ignorestatus`, `detach`, `setenv`, `addenv` | a command, and an environment as a `Vector{String}` with texts such as `A=1` |
| [library/process.gl](../../../library/library/process.gl) | `pipeline` with the keywords `stdin`, `stdout`, `stderr` and `append`, `run`, `open`, `success`, `read`, `readchomp`, `readlines`, `eachline` | a command, or commands that are connected |
| | `wait`, `kill`, `getpid`, `process_running`, `process_exited`, `process_signaled`, and each read and write of a stream | a `Process` or a `ProcessChain` |
| | `Pipe()`, `closewrite`, `RawFD` | a stream between two programs, and the number of an open file |
| [library/environment.gl](../../../library/library/environment.gl) | `ENV` with `ENV[name]`, `ENV[name] = value`, `get`, `haskey`, `delete!`, `keys`; `homedir`, `getpid` | the environment of the process |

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

## The sets

An `IdSet{T}` holds keys of the type `T`, each one time. Two keys are the same one when `===` says it. The cells of the editor use it to find a cell that stands in a list two times:

```julia
function drop_repeats(cells::Vector{AbstractCell})::Vector{AbstractCell}
    seen = IdSet{AbstractCell}()
    first_ones = AbstractCell[]
    for cell in cells
        if !(cell in seen)
            push!(seen, cell)
            push!(first_ones, cell)
        end
    end
    return first_ones
end
```

- **An object that can change is a key of its own,** also when another object has equal fields. Two numbers, texts or structs that can not change are one key when they have the same type and contents: `1` and `1.0` are two keys, a `NaN` is one,
  and `0.0` and `-0.0` are two. A set never calls an own `==`.
- **`push!` with a key of another type throws a `TypeError`,** and the set stays as it was. The compiler does not find this before the run.
- **Two sets are equal** when they have the same keys, in any order. The types of their keys can differ.
- **The keys stand in the order in which the program put them in,** in an array of the set. Beside it, a `KeyIndex` holds a hash of 31 bits of each key, and the places for the search. It has no type parameter, so its code is exact also when only the run
  knows the type of a key ([decision 218](../../design/architecture-decisions.md#218-a-set-holds-its-keys-and-an-index-without-a-type-parameter-holds-their-hashes)).
- **A key with a field of an open type can stop the run.** This holds for a struct that can not change, such as `struct Opt a::Union{Nothing,Int} end`, when the compiler knows the type of the key at the call. The first `push!` of `Opt(1)` passes. The next
  `push!` or `in` with an equal key stops the run with the text "`===` compares no struct with a field of an open type". The answer of the edit has a warning for each such call. It is a limit of `===` and not of the set, and stock Julia has no such limit. A key whose type only the run knows, and an object that
  can change, have no limit.
- **The hash comes from `objectid`.** So a method that uses a set of objects can not declare `same_result`, because an object can have another number in each run.
- **What is missing:** a loop over a set, `delete!`, `pop!`, `empty!`, `IdSet()`, `IdSet{T}(items)`, `union!`, `copy`, `hash` of a set, and `Set`, `Dict` and `IdDict`. Each of them is an error at the edit when the compiler knows that the value is a set. When only the
  run knows it, `copy`, `empty!` and `hash` throw a `MethodError`, which a `catch` takes. The print of a set shows its fields.
  They come with [part 4.2 of the plan](../../../plan/pending/the-program-gets-its-memory-back.md#the-parts-of-step-4).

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
  the call throws an `UndefRefError`. Julia throws it at the first read. The library does not use [a field without a value](../compiler/language.md#a-field-without-a-value) yet.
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

## Files

The groups `library/path.gl` and `library/file.gl` have the functions of Julia for the names of files and for files. Each one that reaches a file is ordinary code on [`call_system`](../compiler/language.md#a-call-of-the-system):

```julia
function copy_results(from::String, to::String)
    mkpath(to)
    for name in readdir(from)
        if endswith(name, ".txt") && isfile(joinpath(from, name))
            cp(joinpath(from, name), joinpath(to, name); force = true)
        end
    end
end
```

- **An error is the exception of Julia with its text:** `SystemError` for a file that does not open, `IOError` for the other calls, and `ArgumentError` for a name with a byte 0, for a wrong mode, and for a copy onto itself.
  `IOError` is the `Base.IOError` of Julia. In the text of an error, a byte 0 in a name is `\0`, and another
  byte that Julia writes as `\x` or `\u` stays as it is.
- **`readdir` always gives the names in their order,** also with `sort = false`.
- **`walkdir` and `eachline` give an array** with all values. Julia finds the values while the loop runs, so a program that changes the files in the loop can see another result there.
  An `ArgumentError` of `walkdir` comes directly, and Julia puts it into a `TaskFailedException`.
- **`read(path, String)`** takes no other type than `String`.
- **`mktempdir()` without a `do` leaves its folder,** where Julia deletes it at the end of the program. In a test, nothing stays.
- **What is missing:** `cd`, `expanduser`, `mktemp`, `chown`, `hardlink`, `diskstat`, the keyword `onerror` of `walkdir`, the keyword `cleanup`, and the forms of `stat` and of its
  questions with more than one name.

### A file that stays open

`open` gives an `IOStream`, which is an [`IO`](../compiler/language.md#an-output). So `print(file, …)`, `show(file, value)` and each function that takes an `IO` can write into it:

```julia
function copy_long_lines(from::String, to::String)
    open(to, "w") do output
        open(from) do input
            while !eof(input)
                line = readline(input)
                if ncodeunits(line) > 80
                    println(output, line)
                end
            end
        end
    end
end
```

- **A write goes to the file at once** ([decision 212](../../design/architecture-decisions.md#212-a-write-to-an-open-file-goes-to-the-file-at-once)). So `flush` does nothing, and a file that nobody closes loses nothing. Julia
  collects up to 32,768 bytes first. For many short parts, write them into an `IOBuffer`, and then write its bytes in one call.
- **A file that nobody closes stays open** until the end of the run. Julia closes it when nothing in the program holds it any more.
- **A read takes 32,768 bytes** and keeps the rest for the next read. When another open file changes the same bytes, a `seek` forgets the rest.
- **After the end of a file, each read asks the file again,** and finds bytes that came later. In Julia, `readline`, `readuntil` and `peek` find them only after an `eof` or a `seek`.
- **`peek(file)`** gives the next byte. A program can add a method for a type of its own, such as `function peek(shelf::Shelf)`.
- **`read(file, String)`** takes no other type than `String`. `read(file, UInt8)` and `read(file, Char)` wait for [`Type{T}`](../compiler/language.md#type-parameters).
- **A pipe and a terminal** have no position, so `position` and `seek` throw a `SystemError`.
- **Where stock Julia is wrong, Giulia gives the right bytes.** After a read, `truncate` of Julia to a size before the position leaves a wrong size of its buffer, so later reads give other bytes or end Julia. And `readuntil(file, byte)`
  keeps a byte from 128 on when the buffer did not have it yet. The random comparison leaves out both cases, and [StreamTest.jl](../../../test/StreamTest.jl) has them with fixed values.
- **What is missing:** `readbytes!`, `read!`, `readavailable`, `countlines`, `fd`, a number as in `read(file, Int32)`, and the keyword `lock` of `open`.

### The standard streams

`stdout`, `stderr`, `stdin` and `devnull` are values, as in Julia, so a function can take one of them as its `IO`:

```julia
function greet(output::IO = stdout)
    println(stderr, "write a name")
    for name in eachline(stdin)
        println(output, "hello ", name)           # before the next name comes
    end
end
```

- **`println(stdout, value)` is `println(value)`,** and a text for `stderr` goes out at once ([a print](../compiler/language.md#a-print)). Both are no effect of a test. `flush(stdout)` writes what an executable holds in its buffer.
- **A read of `stdin` lets the other tasks run** until the next bytes come. A read takes only the bytes of its result, and the process holds the others for the next read.
- **`eachline(stdin)` finds each line when the loop asks for it.** So a program can answer a person line by line. `eachline` of a file gives an array.
- **In a run of the server,** `stdin` is empty, so `readline()` gives `""`. A test that reads it needs `declares(outside_effect)`.
- **`devnull`** takes each text and gives none.
- **What is different:** `isopen(stdin)` is always `true` and `iswritable(stdin)` always `false`, where Julia gives `true` for a file as the input. The types have other names than in Julia, where they depend on the terminal. `readavailable` and `bytesavailable` work for `stdin` only.
- **What is missing:** `redirect_stdout`, `redirect_stderr`, `close` of a standard stream, `displaysize`, and `read(stdin, Char)`.

### Commands and programs

[A command](../compiler/language.md#a-command) is a value of the type `Cmd`. The groups `library/command.gl` and `library/process.gl` have the functions of Julia that change it, connect it and start its program:

```julia
function read_branch(folder::String)::String
    command = Cmd(`git branch --show-current`; dir = folder)
    return readchomp(pipeline(command; stderr = devnull))   # the other tasks run while git runs
end

function follow_log(path::String)
    process = open(`tail -f $path`, "r")
    for line in eachline(process)                           # each line when it comes
        println(stderr, "log: ", line)
    end
end
```

- **Each program that runs has a task,** which waits for its end and notes the exit code ([decision 247](../../design/architecture-decisions.md#247-a-program-that-runs-has-a-task-of-the-library-which-waits-for-its-end)). So `process_running` asks nobody, and many tasks can
  `wait` for one program.
- **A program gets three files and nothing else** of the process that starts it. `run(command)` gives it the standard streams of this process. `run(command; wait = false)` gives it none, as in Julia, so its text goes nowhere.
- **A stream without an open file,** such as an `IOBuffer`, gets its bytes from a task that reads a pipe. `run` waits for this task too, so the buffer is complete after it.
- **An `IOStream` writes the bytes that it holds before a program gets its file.** So the text of the program stands behind them. A program that reads from it starts at its position.
  In stock Julia, both hold only after a `flush` or before the first read.
- **An error at the start** is the `IOError` of Julia, such as `could not spawn` with the command for a program that does not exist. A program that ends with another code than 0 gives a `ProcessFailedException`.
- **A write into a program that ended** throws an `IOError`, and no signal ends the process.
- **In a run of the server,** the text of a program goes where a print goes: into the output of `evaluate`, `explain` or `giulia run`. Its standard input is empty.
- **A test** that starts a program needs `declares(outside_effect)`. At its end, each program that it left behind ends with `SIGKILL`.
- **The print of a command hides the value of a variable** whose name says that it is a secret, such as `GITHUB_TOKEN`, as in Julia.
- **`addenv` keeps the variables in the order in which each name came first.** Julia gives them in the order of a hash table.
- **`eachline(command)` ends with a wait** for the program, so a loop over the lines of a program that fails throws at its end.
- **What is missing:** `&` between two commands, `cpus`, `uid` and `gid` of a `Cmd`, `addenv` and `setenv` with pairs, `run` with a number of a file above 2, and the signal of a group of programs.

### The environment

```julia
function find_editor()::String
    return get(ENV, "EDITOR", "vi")
end
```

- **`ENV`** has `ENV[name]`, `ENV[name] = value`, `get`, `haskey`, `delete!` and `keys`. A name that does not exist throws the `KeyError` of Julia, and a wrong name such as `""` a `SystemError`. A value gets its text as with `string`.
- **It is the environment of the process:** for an executable that of the person who starts it, and for a run of the server that of the server.
- **A change holds for this process** and for the programs that it starts.
- **`homedir()`** gives the value of `HOME`. Without it, Julia asks the list of the users of the system, and this library throws an `IOError`.
- **`getpid()`** gives the number of the process.
- **A test** that uses one of them needs `declares(outside_effect)`.
- **What is missing:** `withenv`, a loop over `ENV`, `pop!`, and `length`. The first two wait for the type `Pair`.

### The files of a test

A test can use files without a statement. It has a folder of its own, and `tempdir()` gives its name, `/tmp/giulia-test`:

```julia
function test_copy()
    from = mktempdir()                               # "/tmp/giulia-test/jl_1", in each run
    to = mktempdir()                                 # "/tmp/giulia-test/jl_2"
    write(joinpath(from, "a.txt"), "text")
    copy_results(from, to)
    return read(joinpath(to, "a.txt"), String) == "text"
end
```

- **The folder is empty at the start of the test,** and all in it goes away at the end, however the test ends. Two tests that run at the same time have two folders with one name.
- **All that a test sees is the same in each run:** the names of `mktempdir` and `tempname`, and what `stat` gives. The times come from [the clock of the test](../runtime/tasks.md#the-line), the inodes are 1, 2 and 3 in the order in
  which the test asks for them, a folder has 4,096 bytes, and the rights of a new file do not depend on the `umask` of the agent.
- **A change of another place ends the test,** with a reason that names the function of the system and the path: ``a test has no effect outside of the program unless it declares `outside_effect`, and its run called `mkdir` with the path /home/agent/results``.
  No `catch` takes this end. A link and a `..` can name another place too.
- **The folders above,** `/tmp` and `/`, exist for `stat` and its questions, such as `isdir`, and for `realpath`, so that `mkpath` and `cp` work.
- **A test can write 1 GB,** and the write that comes above it ends the test. The folder can lie in the memory of the machine.
- **A test that declares `outside_effect`** uses the files of the machine. It runs each time.

### The files of the machine in a test

A test can read each file of the machine, also without a statement:

```julia
function test_person()
    return find_name("person.json") == "Ada"         # it runs again when the bytes of person.json change
end
```

- **What a test asks about a file is an input of its result,** as the code that ran is. The store keeps each question and a hash of its answer. An old result holds as long as each question has the same answer. So an edit of
  `person.json` runs `test_person` again, and no other test.
- **Ask only for what the test needs.** `isfile`, `isdir`, `ispath`, `filesize`, `filemode` and `read` ask for one thing each. `stat` and `mtime` also ask for the time of the file, so such a test runs again after each write of the file, also of
  the same bytes. `readdir` asks for the names in a folder.
- **A path that does not start with `/` starts at the folder in which the agent gave the command `giulia`.** Two agents with equal files in two folders share the results. A test that asks for the folder itself, with `pwd()`, `abspath` or
  `realpath`, has a result for one folder.
- **A read gives a copy of the file** at the time of its `open`. When another process changes the file while the test runs, the result has two answers for one question, and it holds for no later request.
- **What ends the test:** a file in `/proc`, `/sys` or `/dev`, a pipe and a socket, because they give something else at each read, and more than 1 GB from all files that it reads.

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
5. Run `julia --project test/runtests.jl LibraryFunctionTest` and `julia --project=comparison comparison/compare.jl library 4`.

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

[SetLibraryTest.jl](../../../test/SetLibraryTest.jl) makes 10,000 random series of `push!`, `in`, `length`, `isempty` and `==` with ten kinds of keys, and compares them with the `IdSet` of stock Julia. It has different keys with one hash, the use of the
cells, and searches of the memory at each new value. It also compares the machine code of a program without a set, with and without the group in the program.

[FileTest.jl](../../../test/FileTest.jl) compares the group `library/file.gl` in the three ways: random actions change and read a small tree of files in a new folder, and the three logs must be equal, also the texts of the exceptions.
[StreamTest.jl](../../../test/StreamTest.jl) does the same for the group `library/stream.gl`, with random actions on two files that open and close again and again.
[LibraryOutsideTest.jl](../../../test/LibraryOutsideTest.jl) compares the standard streams and the environment with those of stock Julia. An executable and a script of Julia get the same input, from a file or from a pipe that waits in the middle.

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
