# An executable

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [server.md](../server/server.md)

An executable is one file that runs a program without Giulia. Only the server in the language writes one
([decision 84](../../design/architecture-decisions.md#84-only-the-server-in-the-language-writes-a-seed-or-an-executable)). The plan is
[a-program-becomes-an-executable.md](../../../plan/pending/a-program-becomes-an-executable.md): its steps 1 to 4 are built.

`giulia build main 'count_words(Vector{String})' count-words` writes the file `count-words`. A person runs it with `./count-words notes.txt` on a Linux
system with the processor of the build and the C libraries that the program uses. The system needs no Giulia, no LLVM and no SQLite
([decision 68](../../design/architecture-decisions.md#68-an-executable-is-the-run-process-with-a-program-behind-its-end)).

The executable looks for each C library first in the folder `lib` beside its own folder, and then in the system. So a program can come as one folder with its libraries, and the folder can lie at each place:

```
editor/bin/editor
editor/lib/libSDL2-2.0.so.0
```

Do not put `libc.so.6` into `lib`. The loader of the program comes from the system, and it must fit to this library.

## The file

The file is the small run process with a program behind its end:

| Part | What it holds |
| --- | --- |
| the run process | the bytes of the small run process that `giulia` carries: only the code of a run. A build with `--small` leaves out the names of its functions. |
| the list | fifteen 64-bit numbers: the highest slot, the number of blocks, the start slot, the place of the code that calls the start function, the form, the place and the size of the code, the size of the source, the size of the conditions, the numbers of the types `String` and `Vector{String}` for the arguments, or 0, the count of the texts at the end, the instruction sets that the code can use, the size of the part with the sizes of the frames, and the number of the option `--search-threads`, or 0. Then a slot and a place for each block. The highest 32 bits of a place in the code hold the first size of the frame ([below](#the-calls-that-waited-at-a-fault)). |
| the texts at the end | for each type whose value can end the run: the number of the type, or 0 for each type, and the slot of the function that gives the text of such a value ([below](#the-text-of-a-value-that-ends-the-run)) |
| the names | the count of the names, and for each its slot, its size and its bytes, as the program shows the name: the name of each type, and the names of the call and of its methods of each block `methods f(T)`, which a selection that stops writes ([decision 130](../../design/architecture-decisions.md#130-a-run-process-that-prints-for-the-person-itself-keeps-the-names-of-each-block-of-methods-beside-its-table)) |
| the source | the lines `branch main`, `program 12` and `function count_words(Vector{String})`, the line `llvm` with the version of LLVM, the line `safety` with the safety level, and the line `processor` with the name of the processor in LLVM |
| the conditions | each condition and each declaration that the code checks: the kind of its fault, its first number, the sizes of its reason and of the name of the result, and the two texts. The reason has the names of the program of the build, as the server writes it. The reason of a declaration that a call of a function breaks ends before the name of this function, which the run adds. A method that declares `!writes` or `writes` has one reason more for each argument, for a run that changed this argument. |
| the sizes of the frames | for each block whose frame has more than one size, and for the code that calls the start function: the other sizes, each with its place ([below](#the-calls-that-waited-at-a-fault)) |
| the code | from the next full page: the blocks in the order of their slots, and then the code that calls the start function |
| the own store | only in a program that compiles new code: the store that built it ([below](#the-own-store-of-a-program)) |
| the end | the place of the list, and the 8 bytes `giulia:1` |

## The build

The build is in [Build.gl](../../../server/Build.gl). It checks the command in this order. When a check fails, the answer names the problem, and the build writes no file:

1. The branch has exactly one function with this text.
2. No function that it reaches has an error. The answer names each one.
3. The function takes `Vector{String}` or nothing, and gives `Int` or `nothing`.

The errors come before the form, because the result type of a function with an error is not sure.

`--safety <level>` gives the safety level of the code ([decision 113](../../design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)).
A build below level 2 runs the tests at its level first, and its answer has their results under `tests`, in the form of the answer of `test`. It writes
the file also when a test does not pass, as an edit is stored then. The tests then check the form of code that people run.

`--small` makes the file smaller ([decision 171](../../design/architecture-decisions.md#171-a-small-build-leaves-out-the-names-for-a-debugger)).
`remove_debugger_names` ends the copy of the run process with its last loaded section, and leaves out the names of the C functions behind it. It keeps the headers of the
loaded sections, because `gdb` can not open a file without them. The loaded bytes stay the same, also the machine code of the program. On 2026-12-23, the file of a function that only gives a number had 135,259 bytes with the option, and
151,643 without it. The code starts at a full page, so the size changes in steps of 4,096 bytes.

`--search-threads <number>` puts the largest number of the threads of a search for free memory into the list ([memory.md](memory.md#the-threads-of-a-search)). The variable `GIULIA_SEARCH_THREADS` is stronger, so the person who runs the file
can change it. The file has no option for it, because the function of the program gets each argument of the command line.

The calls go through the program table, as in a test
([decision 67](../../design/architecture-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests)). One kind of code differs from that of a test: a call with a
value of an open type finds its method without the run process
([decision 161](../../design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)). The store keeps this code, also after `collect`, so a second build compiles
only the functions that changed. The blocks keep the numbers of their slots, and the table has empty places for the other slots. After the entries of the
table, the file holds the name of each type that the code reaches, because the print of a value writes it. The file holds no time and no
path, so one program gives the same bytes on each machine with the same processor. The answer gives the program, the count of the functions and of those that the
build compiled, the size, the C libraries, the safety level and the processor:

```
{"program": 2, "file": "/home/…/count-words", "functions": 17, "compiled": 17, "size": 229025, "libraries": ["libc.so.6"], "safety": 2, "processor": "znver5"}
```

### The parts of the last build

The whole editor has about 130,000 functions. The search for them needs more than 4 s, and the texts of their names and of their conditions need more than 2 s. So the store keeps three parts of a build: the list of the functions with a reason for each one, their names, and the texts of their
conditions. The next build makes only what changed ([KeptBuild.gl](../../../server/KeptBuild.gl), [decision 315](../../design/architecture-decisions.md#315-a-build-keeps-the-list-the-names-and-the-texts-of-its-functions-for-the-next-build)). The file has the same bytes as without them.

A kept build has the same start function, the same safety level and the same server. A build takes that of its own branch, or else the newest one of another branch. It compares the two programs, which can be any two programs of the store:

| What the comparison finds | The list | The texts |
| --- | --- | --- |
| a method with another body, and the same name and the same slot | stays, or grows | the build makes those of this method again |
| a new function with its methods | stays, or grows | the others stay |
| a new method of an old function, or another new definition whose name no other definition has | a new search | the others stay |
| a deleted definition whose name no other definition had | a new search | the others stay |
| any change of a group | stays | all stay |
| a new name of a definition, another content of a struct or of a constant, another slot of a method | a new search | the build makes all again |
| a name that two definitions have | as above | the build makes all again |

**The list** stays when each changed code still names what it brought ([KeptSlots.gl](../../../server/KeptSlots.gl)). The store has the reason of each slot and of each type in the list: the first slot whose code named it. The build asks for the code of each function of the list, and reads those that changed:

```julia
function show_title(stream)
    title = trim(stream.name)          # show_title is the reason of trim
    return write_title(title)          # write_title has another reason: show_window named it before
end
```

| What the edit does with `show_title` | The list |
| --- | --- |
| it does not call `write_title` any more | stays, because the reason of `write_title` is still there |
| it calls a new function `shorten` | gets `shorten`, and what the code of `shorten` calls |
| it does not call `trim` any more | a new search, because perhaps no other code needs `trim` |
| it makes a value of a type that is not in the list, or it has a new open call | a new search, because each open call can then need more methods |
| it gives a value of another type | a new search, because an open call of `show_title` counts the type of its result as made |

- **The code of an open call can change too.** It has a copy of each small method, so another body of such a method changes it. The methods of the call stay, because no method came or went. The list stays when the code names the same slots outside of the file as before.
- **A method that becomes too large for a copy** leaves the code of the open call. The names of its body were in this code, which can be their reason, so this edit can need a new search. The next edits of the method do not.
- **Another code of a block of methods or of the description of a type needs a new search.** They have rules of their own ([the methods in the file](#the-methods-in-the-file)).
- **Two lists never stay.** In the first one, the build left out the function for the text of a value, because it can reach an own `show` with an error: another body can repair this `show`. In the second one, the slot `ended Any` came after other slots `ended …`, whose functions the file then has too.
- **The reasons cost nothing in a search.** The maps that say whether a list has a slot hold them.

**The texts** of a function stay only with its code. The entry of a function has the number of the answer with its code, so a function whose code changed gets new texts. The kept functions have the order of the numbers of their slots, so a build walks one time through them and through its own.

- **Two more changes make all texts again:** the code looks for a field by its name, or it writes the names of calls, and the other program did not; or the file has the conditions of other structs.
- **Two kinds of functions get new texts in each build:** a function that can break the condition of a struct, because this text comes from another definition too, and a function that a macro defines, because its text is in the call of the macro.

**`collect` deletes the kept builds.** It moves the changes of a deleted program to a program that stays, so the comparison would miss them. The next build makes all parts again.

## The own store of a program

A program that compiles new code reads its definitions from the store that built it. The numbers of the functions and of the types in its file hold only in this store. So the file and
the store must prove that they fit. [OwnStore.gl](../../../server/OwnStore.gl) has the side of the program, and [OwnStoreBuild.gl](../../../server/OwnStoreBuild.gl) has the side of the build.

- **In the file,** the build writes a part between the code and the end: the path of the folder of the store, its size, the number of the build, and the 8 bytes `giulia:s`. The number is a
  hash of all bytes before the part. Only a program that calls `open_own_store` gets the part, and each other file has no byte more. The run process does not know the part: the program
  reads the last bytes of `/proc/self/exe`, which is its own file also after another file took its path.
- **In the store,** the table `builds` has a row with the same number, the path of the file, the program, the compiler, and what made the machine code. The program opens the version of LLVM that this row names
  ([decision 417](../../design/architecture-decisions.md#417-a-server-takes-the-version-of-llvm-that-made-its-code)), so it makes the same code as its server. The table goes away together with the table `slots`, because a new
  table `slots` gives other numbers.
- **`collect` keeps the program of the last build of each path,** with its answers and its machine code, while the path has a file. It deletes the other rows.

The program looks at the row before each new code. The look and all reads for this code are one read transaction, so a `collect` can not take the program away in the middle. The program must
end the transaction with the code: SQLite can not clean the log of the store while a read is open.

| What happened | What the program finds |
| --- | --- |
| edits, tests and a `collect` after the build | its program |
| a new build at the same path, while the old process runs | its program, until the next `collect` |
| the file moved | its program, until the next `collect` |
| the folder of the store is not there | no store, and the reason names the folder |
| another store is in the folder, or a server of a version with other tables made them again | no store, and the reason says to build the program again |

The program remembers the largest number in the table `slots` at its first look. It gives its own new slots larger numbers, and it uses no larger number of the store. An edit can add slots to
the store while the program runs, and without this rule one number can mean two functions.

## The methods in the file

An open call such as `print(shape)` can reach each `show` of the program and of the library, but a program makes only values of some types. So the file has a method of an open call only when the program can make a value for each open place of this call. A program without a
dictionary has no `show` of a dictionary. `find_executable_slots` of [ExecutableSlots.gl](../../../server/ExecutableSlots.gl) finds these methods with two lists, the slots whose code the program can run and the types of the values that it can make. They grow until no
rule adds a slot or a type:

1. The start function is in the first list. `Vector{String}` is in the second list when the function takes the arguments.
2. A slot that the code of a method calls comes into the first list, and a type that this code names comes into the second list. The code that makes a value in an open place names its type.
3. A method that an open call can select comes into the first list when the second list has a type for each open place that the method takes. The code of the open call names the types of all its methods, only to compare them, so these names add no type.
   The own `getproperty` or `setproperty!` of a struct, which `item.size` with an open `item` can select, has the same rule: it is in the file when the program can make a value of this struct.
4. The types that stand in a made type are made types too: the fields of a struct, the elements of an array, the parts of a tuple, and the types in braces, also in the braces of the type above it.

| A value that the code of a method does not name | The rule |
| --- | --- |
| a tuple | `Tuple` stands for each tuple, also with names |
| an array of a type that the run makes, such as `T[a, b]` | arrays of all types count as made when the program has the code of a method for all types of its type parameters |
| an array of values whose types only the run knows, such as `[value]` | the code names the open type of the array, `Vector` or `Vector{<:Item}`, and each array type below it counts as made |
| a struct of a type that the run makes, such as `Held{typeof(x)}` | the name of the struct stands for each type with this name |
| an element or a field that no code wrote: `Vector{T}(undef, 1)[1]`, or the field that `new{T}(size)` leaves out, where `T` comes from a value `Kind{Point}()` | rule 4: `Point` stands in the braces of a made type |
| a type as a value that only the run knows, such as `fieldtype(typeof(x), name)` | a code that names `Type` can make a `DataType`, a `UnionAll` and a `Union` |
| a value of a type from a list, such as `make_value(subtypes(Shape)[1])` with `make_value(kind::Type{T}) where {T}` | each type of the list counts as made, and so do those of the lists that it names |
| the result of an operation with open values, such as `a + b` | the numbers, `Char`, `Symbol`, `Bool` and `String` count as made |
| the result of a method that an open call selects | its type counts as made when the call has an open result |

- **A type that a code only names can be the type of a value.** A code that makes a `Held{T}` for a `T` that only the run knows makes a `Held{Float64}` too, and the process gives this value the description of `Held{Float64}` when
  the file has one. The list of the methods of a call names such a type and makes no value of it. So when the program can make a `Held{T}`, it needs the entries for the calls of a value in the description of each type `Held{…}` that the
  file has (`add_named_entries!`).
- **The builder keeps a method when it is not sure.** A test such as `x isa Circle` names the type, so `Circle` counts as made.
- **A build refuses the same programs as a run.** An error in a method that the file does not have still stops the build. Without this, an edit in another place could bring an old error.
- **A list method of the library needs a value for which the language computes nothing.** The language computes `length`, `==`, `iterate` and five other functions itself for each array
  ([the own methods](../compiler/language.md#the-own-methods-of-an-operation)). So a method of them for `AbstractVector` is in the file only when the program can make a value that needs the method: one of its own types, or one for which the
  language computes nothing. For example, the run process computes `items[2]` for an array, but it computes no `items[]` and no `items[[1, 3]]`. The builder asks the same function as the
  check of a program, `has_language_meaning`.
- **The entry for calls with keywords needs such a call.** A function or a closure with keywords that is a value has one entry for all calls with keywords, and the code behind it is large ([decision 287](../../design/architecture-decisions.md#287-the-call-of-a-value-with-keywords-gives-them-as-one-tuple-with-names)).
  So the entries are in the file only when a code of the file has a call with keywords of a function that only the run knows. This code names the type of an empty tuple with names, and the builder reads this name (`add_keyword_entries!`).
- **The constructors of a type need a call of a type that only the run knows,** such as `type(value)`. Each program that has `Label` as a value names the block `calls Label` with the entries of its constructors
  ([machine-code.md](../compiler/machine-code.md)), and few of them call a type. So the block waits until a code of the file has such a call. When a code also gets a type that only the run knows, such as `typeof(value)` or `fieldtype(kind, :small)`, each type that a value can
  have can come to the call, and each one gets its block (`add_each_type!`): the types of the values that the program can make, the types that a code of a function names, the types in a list such as `subtypes(Shape)`, and the types that the descriptions of these name. So the builder leaves out only
  a type that has its description for the list of the methods of a call, such as `print(value)`, and for no other reason. The run can also make such a type, as `Box{Small}` in `Box(value)`, and it then takes the description of the file. So a type with the name of a made type gets its block too. The prints of the language take the type of a value only to show it, so they do not count. The block `forms Box` of `kind{V}(value)` waits
  for a type before braces that only the run knows. The run of a test has the same rules (`add_reached_slots!` in [TestRun.gl](../../../server/TestRun.gl)), but there each type with a description in the process gets its block.
- **An entry of a type needs a call with its count of values.** With only `type(value)` in the program, the file has the entry `called Label(Any)`, and not `called Label(Any, Any)`. The code of a call names its count, as in
  `calls of types with 2 values`. A list `type(values...)` has a branch for each count, so it names each one.
- **`hasmethod` and the texts of the errors do not change.** The list of the methods of a call stays whole, and only the code of the methods is not there.
- **An empty place of the table has code that ends the run.** `fill_empty_places` of [Executable.c](../../../runtime/Executable.c) puts it there, and the build counts the
  methods that it leaves out in the size of the table. No program comes there when the lists are right. When a run does, a value has a source that the builder does not know, and the run ends
  with ``internal error: this file has no code for a method that the program selected. Please report it, and use `giulia run` for this program.``
  In a program with [new code](../parser/run-code.md#how-it-works), a new value can select such a method. So the first new code gives each empty place an entry that takes the machine code from the store at the first call (`add_missing_entries`).
- **The text does not cover a missing block of data.** The run process reads some slots as data, such as the lists of types and the blocks `forms`. When one of them is not in the file, the run can end with a signal and no text.
- **An open `getindex` or `setindex!` keeps the text of its index.** The error of an index that is no number shows the index, such as `invalid index: Level(2, "b") of type Level`. So the code names a slot `ended T` (`find_index_end`), and the builder keeps it.

### The time of the search

The whole editor has about 130,000 functions, and its open calls can select many thousands of methods. A comparison of each of these methods with each made type would need most of the time of the build. So the builder compares as few pairs as it can:

- **Methods that wait for the same thing share one search.** A `PlaceSearch` stands for a pair of types: that of a place in the call, and that of the method at this place. It compares each made type one time, and each `WaitingMethod` has the numbers of its searches.
- **A search looks only at the made types with the names of its place.** A value can be at a place only when the name of its type, or of a type above it, is the name of the type of the place. So `MadeTypes` has a list of made types for each name. A place for `Shape` never
  meets a `String`. A union has the names of its members, all tuples share one name, and a place of the type `Any` meets each made type. `list_place_names` gives the names of a place, and `list_made_names` those of a made type.
  **A new rule of `can_meet` needs a look at these two functions:** when a value fits a place and the two have no name in common, the builder leaves out a method that a run needs.
- **A build takes the answers of the last build.** Only a build asks for the code of a selection for a file, so it writes these answers into the store as records, and the next build makes only those that changed
  ([decision 292](../../design/architecture-decisions.md#292-a-build-keeps-its-answers-as-records)).
- **The lists keep what they read.** `list_direct_names!` reads the slots of a code one time, and `can_write_end!` keeps the slots whose code it knows.

The row "a build without an edit, 2000 methods behind open calls" of [run-measures.jl](../../../test/run-measures.jl) guards this. Two times as many methods need 2.1 to 2.3 times as many instructions:

| Methods behind open calls | 1,000 | 2,000 | 4,000 |
| --- | --- | --- | --- |
| Instructions of a build without an edit, on 2026-12-27 | 0.56 G | 1.20 G | 2.79 G |

A new form of the language needs a rule here and a program in [ExecutableSlotsTest.jl](../../../test/ExecutableSlotsTest.jl) in two cases: it makes a value in an open place and its code does not name the type, or the code of an open call names a new kind of slot.

## The processor

The code of a file is for the processor of the machine that builds it
([decision 183](../../design/architecture-decisions.md#183-a-build-makes-code-for-the-processor-of-the-machine)). It is the code that the tests run, so a build takes the blocks of the
tests from the store. `--processor x86-64` makes code for each x86-64 processor.

| `--processor` | The code | The file runs on |
| --- | --- | --- |
| `native`, and without the option | for the processor of this machine | each processor with the same instruction sets, or with more |
| `x86-64` | with the instructions that each x86-64 processor has | each x86-64 processor |

The list of the file has a word with a bit for each instruction set that LLVM can use in this code. [Processor.c](../../../runtime/Processor.c) has the table of these sets, and asks the
processor with `cpuid`. The run process compares the word with its own processor before it runs the code. When a set is missing, the run ends with the exit code 1 and names it:

```
count-words: this processor does not have avx512f, avx512dq, and the code of this file is for the processor of the machine that built it; `giulia build` with `--processor x86-64` makes a file for each x86-64 processor
```

The check asks for each set of the building processor, also when the code of this program does not use it.

## The small run process

The small run process comes from [compile.sh](../../../runtime/compile.sh), with the same object files as `giulia`
([decision 99](../../design/architecture-decisions.md#99-an-executable-carries-only-the-code-of-a-run)):

1. It compiles each C file of `runtime/` with `-ffunction-sections -fdata-sections`.
2. It links the small run process from `ExecutableMain.c` and each other file but `Main.c`, `Samples.c` and `ProfileRun.c`, with `-Wl,--gc-sections` and without `-rdynamic`. The linker
   keeps only the code that `run_executable` reaches: 318,304 bytes on 2026-12-26. The print of a value in C is not in it, because only `Main.c` names it. The
   print of a symbol is in it, with 3,648 bytes of tables, because the text of a `MethodError` can have a type such as `Val{:dark}`. The row "the small run process that `giulia` carries" of [run-measures.jl](../../../test/run-measures.jl) has
   the size.
3. `ExecutableBytes.S` puts these bytes into `giulia` with `.incbin`, between the names `executable_run_process` and `executable_run_process_end`.
4. It puts the text of the [help](runtime.md#the-help) into an object file, with `HelpBytes.S`.
5. It links `giulia` from `Main.c` and each other file but `ExecutableMain.c`, with `-rdynamic`, because the server calls functions of `giulia` by name.

`read_run_process` of the build gets the bytes with `get_executable_run_process` of `runtime/Server.c`.

## The start and the end of a run

The start is in [Executable.c](../../../runtime/Executable.c). The function `main` of the small run process, in `runtime/ExecutableMain.c`, looks at the end of its own file.
Without the mark, it writes `this file has no program` and ends with exit code 1. With the mark, it asks the system to read the code, maps it, fills the program table, and calls the start function with the arguments of the command line, without the name
of the file. The array and the texts of the arguments lie outside of the region of memory. They have the numbers of their types before them, as each value of the program, so `isa`, the print and a call with values of open types know them. The region has the size of the memory of the machine, the stack has 8 MB,
and there is no time limit. When the system gives fewer addresses, because of `ulimit -v` or of `vm.overcommit_memory = 2`, the region gets the half of
the largest size that the system gives. The other half is for the stack, the C libraries and the memory of C.

**The request for the code** (`request_file_part` in [Program.c](../../../runtime/Program.c)) makes the first start after a while as fast as the next ones. The file is then only on the disk. A start of a large program uses code from each part of the
file, and without the request it waits for the disk at each such page. The system reads at most its own read ahead for one request, which is 128 kB as a rule, so there is a request for each piece of this size. The run process does not wait for the pieces. A piece
that is in the memory already costs only a look at its pages.

| How the run ends | Exit code and lines |
| --- | --- |
| the function gives a number from 0 to 255 | this number |
| the function gives `nothing` | 0 |
| the function gives another number | 1, `count-words: the exit code 256 is not from 0 to 255` |
| a fault, such as `error` or an index outside of an array | 1, `count-words: the index 5 is outside, the number of elements is 1` |
| an exception of `parse` | 1, `hanoi: invalid base 10 digit 'x' in "3x"`, which is the message of the exception |
| an exception or another value that the program throws | 1, `label: there is no label b`, which is the text of [`showerror`](../compiler/language.md#the-text-of-an-exception), also of an own method. When `showerror` itself throws, the line is `label: NoLabel, and its text failed with DomainError`. |
| a broken condition | 1, ``share: the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)` ``, with the names of the program of the build, and for a `provides` with a value, ``share: `get_share(Int, Int)` broke its `0 <= share && share <= 100`, with share = 500``. The value has the text of `show`, also of an own method. |
| a broken declaration, at the safety level 2 | 1, ``sum: `sum_sources(Vector{Source})` declares `!outside_effect`, and its run called the function `getppid` ``, with the names of the program of the build. A method that declares `same_result` gives ``… declares `same_result`, and its run called the function `objectid` ``, or `` `getproperty(WeakRef, :value)` `` for a read of the value of a `WeakRef`. A method that declares what it changes gives ``… declares `!writes`, and its run changed the argument `sources` ``, or ``… changed the memory of the run with `GC.gc` ``. A method that declares `!makes` gives ``… declares `!makes`, and its run made a value``. A method with a measure gives ``… declares `ends`, and its measure is less than 0``, or ``… is not smaller than the measure of the call of `count_down(Int, Int)` that it runs in``. A method with a depth gives ``… declares `ends`, and more calls of it than its depth `50` wait inside each other``. A `while` with a measure gives ``… declares `ends` for a `while`, and its measure `high - low` is less than 0``, or ``… is not smaller than at the pass before``. A method that declares its exceptions gives ``… declares `throws, DivideError`, and its run threw `Refused` `` |
| a form that Giulia does not have yet, when no `catch` takes the `MissingFormError` | 1, ``editor: Giulia has no `getindex` of `Int64` and `Int64` yet, and Julia has one`` ([below](#a-form-that-giulia-does-not-have-yet)) |
| a wait for a task that failed, when no `catch` takes the exception | 1, `modes: no file`, which is the text of the exception inside of the task |
| no task can ever run again | 1, `modes: each task waits for another one` ([tasks.md](tasks.md#the-line)) |
| a full stack that no `catch` takes, or the end of the region | 1, `count-words: the stack is full`, or `count-words: the run used 268435456 bytes of memory` |
| Ctrl-C, when no `catch` takes the exception | 1, `count-words: InterruptException()` ([language.md](../compiler/language.md#the-stop-by-a-person)) |
| a second Ctrl-C before the first one arrived | the signal `SIGINT` |
| a missing C library, at the first call that needs it | 1, `count-words: libSDL2-2.0.so.0: cannot open shared object file: No such file or directory` |
| a crash in a C library | the signal, such as `SIGSEGV`; the process has no control after it |
| a fault of the run process itself, such as a file that it can not read | 100, with one line such as `cannot read the program of this executable` |

With the variable `GIULIA_SEARCH_REPORT`, each end but a crash also adds a line about the searches for free memory to a file
([memory.md](memory.md#the-report-about-the-searches)).

Each end with the exit code 1 has a second line that names the program, such as `count-words: made from program 12 of main`. So the output that a person
sends names the source. After a fault, the line also has [the calls that waited](#the-calls-that-waited-at-a-fault). An agent can write a test that calls the start function with the same arguments, and then use `giulia explain`.

An executable has the clock and the random numbers of the system, and a test has those of a test ([tasks.md](tasks.md#the-line)). The run ends when the start
function ends, also while other tasks sleep or wait. A task that fails says nothing when no task waits for it, as in Julia.
[ExecutableTaskTest.jl](../../../test/ExecutableTaskTest.jl) shows both.

## A form that Giulia does not have yet

A run can come to a form that Julia has and that Giulia does not have yet. In a test, this ends the run, and no `catch` takes the end. In an executable, it throws a
[`MissingFormError`](../compiler/language.md#a-form-that-giulia-does-not-have-yet), so a program with a `catch` goes on ([decision 317](../../design/architecture-decisions.md#317-a-missing-form-is-an-exception-in-an-executable)).

When a `catch`, a `finally` or a task takes the exception, the process writes the text and the calls that waited to its error output, and the program goes on:

```text
editor: a missing form: Giulia has no `getindex` of `Int64` and `Int64` yet, and Julia has one
editor: made from program 12 of main; calls 512:1a 77:3f 3:120
```

- **`giulia explain-fault` gives the names of these calls** and their expressions, as for a fault that ended the run. When the input has several faults, the command takes the last one.
- **The process writes each place one time.** A place is the call that came to the form, together with the text. After 1,000 places, one more line says that the process writes no more of them.
- **An end behind a `finally` or a `rethrow()`** has the lines of the end too, so the text is there two times.
- **With the variable `GIULIA_MISSING_FORM=stop`,** a missing form ends the run as in a test. The random comparisons with stock Julia set it. Without it, a program could go another way than in stock Julia, and the comparison would show a false difference.

The run process has one switch for this rule: `throw_missing_forms` of [Machine.c](../../../runtime/Machine.c), which only [Executable.c](../../../runtime/Executable.c) calls. The code of the program is the same as in a test. When a missing form or a full stack comes in the
middle of the work on [new types](runtime.md), the process first takes away the types that are not complete.

## The calls that waited at a fault

After a fault, the second line has the calls that waited, as numbers, and `giulia explain-fault` gives their names ([decision 279](../../design/architecture-decisions.md#279-an-executable-writes-the-places-of-the-calls-and-the-store-names-them)):

```text
$ ./editor 2> errors.txt; cat errors.txt
editor: the index 5 is outside, the number of elements is 4
editor: made from program 12 of main; calls 512:1a 77:3f 3:120
$ giulia explain-fault editor < errors.txt
{"program": 12, "calls": [{"method": "find_label(Vector{Label}, Int)", "expression": "items[place]"}, {"method": "draw(Window)", "expression": "find_label(items, 5)"}, …]}
```

- **A call is a slot and a place.** `512:1a` is the function with the slot 512, and the byte 26 of its code, in hexadecimal digits, is the first one behind the call. The innermost call comes first. A line has the first 15 calls and the last 5, and `(of 130)` at
  its end is the count of all calls. When each task waits for another one, ` |` stands between the calls of two tasks.
- **The file has the size of each frame and no other table** ([FrameSizes.gl](../../../server/FrameSizes.gl)). The run process goes from a return address to the next one with it ([FrameSizes.h](../../../runtime/FrameSizes.h)), so the list has only calls that wait. A size is the count of the words
  between the stack pointer and the return address. The first size of a block lies in unused bits of its entry in the list, so a function with only one size needs no byte. Each other size needs one or two bytes: behind an instruction that pushes an argument, behind the call that
  takes such arguments, and at a small function that LLVM puts behind the function of the block. In the instructions at the start of a function that push registers, the run process counts the pushes. So the size is exact at each instruction, also when the stack gets full between two
  pushes. The run process reads the sizes at the first fault, so a start does not pay for them. The server makes the sizes of a block when it compiles the block, and the store keeps them behind the code
  ([CodeBlock.gl](../../../server/CodeBlock.gl)). So a build only copies them.
- **The command compares the code.** `explain-fault` opens the program of the file and gets the code of each function in the line. When the code in the file has other bytes, it gives no names ([FaultPlace.gl](../../../server/FaultPlace.gl)). This comes when another
  store built the file, or another version of Giulia.
- **A throw that a `catch` takes keeps only the first four words of the stack,** because a program can throw often. When the `catch` throws the exception again and the run ends, these words give the first call, and the second one when the first frame is small. Then two points stand for the calls that nobody
  knows, and the calls from the function with the `catch` on follow: `calls 512:1a ..98:41 3:120`. The answer then has the field `unknown_calls_after`, which is the number of the calls before the gap. After a full stack, it is 0. `catch_backtrace()` gives a value without calls.
- **A `finally` does not lose a call.** The code marks the handler of a `finally` in the list of the handlers. When only such handlers wait, no `catch` can take the exception, so the throw makes the complete list.
- **A task that fails** also keeps its complete list. So the line of a wait for this task has the calls of the task.
- **A call can be missing.** The call at the end of a function can be a jump, and then the function does not wait any more ([runtime.md](runtime.md#the-calls-that-waited)). So a task whose only call is `wait(condition)` at its end has no calls in the line: `calls 511:8a 504:599 |`.

## The text of a value that ends the run

The print of a value is code of the language ([machine-code.md](../compiler/machine-code.md#the-print-of-a-value)), and an own `show` or `showerror` is code of the program. So the file has a function for the text of each type whose value can end its run
([decision 181](../../design/architecture-decisions.md#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language)):

1. **The code of a function names the types.** A `throw` of a value, a `provides` with a value, an index of an open type and an `errormonitor` add the slot `ended NoLabel` to the slots of their code, or `ended Any` when only the run knows the type. A number, a
   `Bool`, a character, `nothing` and an `ErrorException` need no slot, because the run process writes their texts itself.
2. **The build finds the functions.** `find_executable_slots` of [ExecutableSlots.gl](../../../server/ExecutableSlots.gl) finds the slots that the run reaches. For each slot `ended NoLabel` it adds `language %end_text(NoLabel)`, and goes on from there, because a `showerror` can throw a value of one more type. One `ended Any`
   stands for all types, and the file then has no other of these functions.
3. **The run process calls the function** before the run leaves its stack, so the value is still in memory. `write_end_text` of [Executable.c](../../../runtime/Executable.c) finds it by the type of the value. The function calls `showerror` with a buffer. When
   `showerror` throws, a `catch` in the function gives the name of the type and the type of the second exception.
4. **Without the function, the text is the name of the type.** The build leaves the function out when it can reach an own `show` with an error (`can_write_end!`). The program itself does not call this `show`, so
   the build does not stop for it.

A run in `giulia` prints such a value in C, so a test compiles nothing for the slot `ended NoLabel`. A file that can end only with a fault, or with the text of an `error`, has no print of a value.

| The file of a function that | Bytes on 2026-12-23 | Functions |
| --- | --- | --- |
| gives a number | 197,089 | 4 |
| ends with an `error` | 197,464 | 6 |
| prints a text | 197,153 | 4 |
| prints a struct with a number | 202,785 | 32 |
| prints a struct with a number and a text | 207,009 | 42 |
| throws an exception of its own with a text | 207,122 | 60 |
| prints a value of an open type | 226,913 | 83 |
| throws a value of an open type | 254,808 | 140 |

The last one has the texts of all exceptions of the language, because only the run knows the type. The code starts at a full page, so a size changes in steps of 4,096 bytes.

## The output

A terminal gets the text of each `print` and `println` at once. A file or a pipe gets it from a buffer of 64 kB (`write_output` in
[Executable.c](../../../runtime/Executable.c)). So a program with a million short lines needs 700 calls of the system and not a million.

The buffer is the one of `stdout` of the C library. The run process gives the C library the memory of this buffer. So the lines of the program and of a C function such as `puts` come in the order of
their calls. `fflush` of the C library also writes the text of the program, as `call_system(:fflush)` does.

A text for the standard error output, `call_system(:print_error, text)`, goes out at once (`write_error_output`), as `stderr` of C and of Julia. The buffer of the output does not move for it. So in a file that gets both
outputs, an error text can come before an older `print`. When the system does not take an error text, the program goes on, because no other place can say it.

| When | What the process does |
| --- | --- |
| the buffer has no room for the next text | writes the buffer. A text of 64 kB or more goes out alone. |
| the program sleeps, or all its tasks wait for a time or for an open file | writes the buffer first, so a reader sees all lines |
| the program ends, also with an error, with `exit` or with `exit` of C | writes the buffer, and then the reason of the error. Then it runs [the functions of `atexit`](tasks.md#the-functions-of-atexit), and writes the buffer again. |
| a signal ends the process: `SIGTERM`, as the command `timeout` sends it, after [the functions of `atexit`](tasks.md#the-end-by-sigterm), or `SIGHUP`, a second Ctrl-C, `abort` or a crash | writes what the reader takes without a wait. When the signal comes during a write, the rest of this text is lost. |
| `SIGKILL` | the text in the buffer is lost |
| the system takes only a part of the text | writes the rest |
| the output is a pipe that does not wait, and it is full | waits with `poll` until there is room |
| nobody reads the pipe any more, as in `./hanoi 20 \| head` | ends with the signal `SIGPIPE`, as a program in C. Julia throws an `IOError`. |
| another error, such as a full disk | ends with exit code 1 and the line `hanoi: cannot write the output: No space left on device`; no `catch` of the program takes it |

A C function that calls `write` for the standard output itself does not use this buffer, so its text can come before an older one of the program. This is as in C.

## What was measured

The file of `count_words` has 51,105 bytes, and the file of a function that only gives a number has 49,243 bytes: one build of each, on
2026-12-19. The file of `count_words` loads only the C library. It runs in a container of `bwrap` that has only the file, the C library and its
loader, and in a container of Ubuntu 22.04 that has no LLVM and no SQLite. The files of 1,000 random programs give the same 6,000 results in Ubuntu
22.04 and in Debian 12 as on the machine that built them. The text of a fault goes to the error output with each of its bytes, also a 0 byte.

## Limits of today

- `strip` removes the program from an executable, because the program lies behind the end of the file that the linker wrote. `giulia build --small` gives a
  small file that runs.
- An executable needs the GNU C library 2.34 or newer and its loader. It does not start on a system with musl, such as Alpine.
- The start function takes `Vector{String}` or nothing. It reads no input and no file by itself: the program does that through C functions.
- A start function that ends with `return nothing` is refused: the message says that it gives `Nothing`. A function that ends with `return` or without a `return` is accepted.
- The region of memory, the stack of 8 MB with its reserve and the search for free memory are those of each run ([memory.md](memory.md)).
- Step 5 of the plan is open: the editor as an executable. Tasks on one thread and files work. Processes, sockets and threads wait for the parts of the language.
