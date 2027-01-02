# The program `giulia`

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [system-anatomy.md](../../design/system-anatomy.md), [machine-code.md](../compiler/machine-code.md)

The folder [runtime/](../../../runtime/) holds a program in C with the name `giulia`. It is the only program that a store needs: the command of an
agent, the process of each run, and the process that loads the server in the language. This document says what each of its forms does. The file
of a store is a copy of this program, so each store has a command of its own
([decision 17](../../design/architecture-decisions.md#17-the-command-lies-in-the-folder-of-its-store)).

## The forms of the program

The first argument selects the form. [Main.c](../../../runtime/Main.c) reads it.

| Command line | Who starts it | What the process does |
| --- | --- | --- |
| `giulia <command> …` | an agent | the client: it sends the command to the server of its store and prints the answer |
| `giulia help [<command>]`, `giulia --help`, `giulia <command> --help` | an agent, or a person | prints a page of the help, without a server ([below](#the-help)) |
| `giulia start <folder>` | a person, or a test | loads the server in the language from the store or from a seed, and is the server ([server.md](../server/server.md)) |
| `giulia run-tests <code file> <folder of the agent>` | a server | runs each test of a request in a copy of itself |
| `giulia run-functions <code file>` | the tests of the compiler | runs functions that get a text and give a text, each in a copy of itself |
| `giulia compare-test-runs <code file> <folder of the agent>` | a server, for `explain` | runs a test in two programs side by side ([fault-report.md](fault-report.md)) |
| `giulia run-profile <code file> <folder of the agent>` | a server, for `profile` | runs a function again and again, and takes samples of the calls that wait ([profile.md](profile.md)) |
| `giulia find-input-keys <folder of the agent>` | the server in Julia | reads questions of tests about files, and writes [the key of each answer](#the-inputs-of-a-test) |
| `giulia run-instance <code file>` | the server in the language | an instance, which keeps variables between its requests ([instance.md](instance.md)) |
| `giulia runtime-version` | a server | prints the hash of the sources of the program and of the options of its build |

A second program lies inside `giulia`: the small run process of an executable ([executable.md](executable.md)).

Each form reads its request from its input as 64-bit numbers and texts, and writes its answers to its output in the same form. A text is the number
of its bytes and then the bytes. The head of each C file gives the numbers of its request and of its answer.

The code of a program can call a C function that writes to the standard output or reads the standard input. Such a call must not reach the
answers or the request. So the forms that answer through the output move the answers to another file number before the first call:
`take_answer_file` in [Process.c](../../../runtime/Process.c) gives the new number and points the standard output to `/dev/null`. The copy
that runs a test closes the new number. A test and an instance also have an empty standard input. The text that a test writes is lost.

### The help

[Help.txt](../../../runtime/Help.txt) has one page for `giulia` and one for each command. `compile.sh` puts the file into the program, so the help needs no
server and no store ([decision 265](../../design/architecture-decisions.md#265-the-help-of-the-command-line-is-a-text-in-the-program-giulia)).

- **Who reads it:** `answer_help` of [Help.c](../../../runtime/Help.c) for a person or an agent, and `write_usage` of both servers. A server answers a wrong command with the page of this
  command. It answers a command that does not exist with the page of `giulia`, which lists all commands.
- **`--help` and `-h` count only directly behind the command.** At a later place, they can be a text of the program, as in `giulia list main --help`.
- **The exit code** is 0. It is 1 for `giulia` without a command, and for the help of a command that does not exist.
- **The small run process of an executable has no help.** An executable gives all words of its command line to its function.
- **The language** is the English of the manual pages of Linux ([writing-rules.md](../../rule/writing-rules.md#the-language)). A line has at most 80 characters.

`DocumentationTest` compares the pages with the list on the page of `giulia` and with [command-reference.md](../../guide/command-reference.md).

### The output of a program

`print` and `println` do not use the standard output of the process. The entry `print_parts` of the machine gives each text to the function that the form named with `set_output`:

| Form | What the function does with the text |
| --- | --- |
| `run-tests`, `run-functions` | the form names no function, so the text goes nowhere |
| `compare-test-runs` | keeps the start and the end of the text of the run in the program of now ([fault-report.md](fault-report.md)) |
| `run-instance` | keeps the start and the end of the text of the request ([instance.md](instance.md#what-a-request-prints)) |
| `run` | prints a line for the text ([below](#a-program-that-runs)) |
| an executable | writes the text to the standard output, with a buffer when it is no terminal ([executable.md](executable.md#the-output)) |

`KeptOutput` of [Runtime.h](../../../runtime/Runtime.h) holds the first 5,050 bytes and the last 4,950 bytes, in memory that a copy of the process shares. So a program can print
without end, and the text of a run that crashed is still there. The server cuts a text of more than 10,000 bytes as it cuts the value of a request
(`write_output_field!` in [ProgramOutput.gl](../../../server/ProgramOutput.gl)).

## The client

The client finds the socket of the server beside its own file. It sends the arguments of the command line, and it prints the answer
([Client.c](../../../runtime/Client.c)).

- It makes a whole path from the folder of `save`, `load`, `write-seed` and `build`, because the server has another folder of work. The file of `build` is its third word that is no
  part of the options `--safety`, `--processor` and `--small`.
- It reads its input only for `set`, for `evaluate` with the code `-`, and for `merge` with the option `-`, which can stand at each place after the two branches. In each other
  command, `-` is a name or a text.
- The first byte of an answer is `0` for a good request and `1` for another one. The exit code of the client is then 0 or 1.
- The first byte `r` says that this process must run a program. The client then is the program that runs.
- Without an answer, the client prints `the server gave no answer` and ends with the exit code 100.
- The path of a socket has at most 107 bytes. `giulia start` checks this with the same function (`check_store_path`), before it makes a file in the store, so no server runs that the client
  can not reach.

[command-reference.md](../../guide/command-reference.md) lists the commands with their answers.

## The run of a function

Each form calls a function of a program in the same way ([Call.c](../../../runtime/Call.c)). What the function does must not depend on the
machine ([decision 14](../../design/architecture-decisions.md#14-a-test-result-depends-only-on-the-code)):

- The stack always has 8 MB for the program. A reserve of 128 KB follows, for a function of the machine that starts near the end, and then one
  page without access ([A full stack](#a-full-stack)).
- The time limit counts the processor time of the thread of the call, without the helpers of [a search](memory.md#the-threads-of-a-search), and the time in which all its tasks sleep. The request gives it. Its signal only sets the mark `is_time_over`, and the call ends at its next
  [check](../compiler/machine-code.md#the-checks) or sleep ([decision 291](../../design/architecture-decisions.md#291-the-time-limit-of-a-run-ends-it-at-a-check)). So no function of the machine and no C function stays half done, and a call can use the time of one such function more than its limit.
  No `catch` takes this end, and no `finally` runs. A C function without an end never comes to a check, so the signal ends such a call itself after one more second of processor time.
- A test has a clock of its own, which jumps in place of a sleep ([tasks.md](tasks.md#the-line)). The request says for each test whether it declares `outside_effect`, and such a test has the clocks of the system.
- A test has [files of its own](#the-files-of-a-test), whose names, times and numbers are the same in each run. What it reads from other files is [an input of its result](#the-inputs-of-a-test).
- The memory is one region with the size of the limit ([memory.md](memory.md)).
- A function that breaks a limit stops, and the process continues after the call.

The process maps the code file one time, with a range of addresses that is much larger than the file, because a server puts new code at the end
of the file while the process lives ([Program.c](../../../runtime/Program.c)). The request gives a slot and a place in the code file for each
function. The process writes them into the program table ([machine-code.md](../compiler/machine-code.md#the-program-table)).

## A full stack

A call that needs more than the stack throws a `StackOverflowError`, and the run goes on at the last `try` that waits. Without a `try`, the run
ends as `stack_full`, with the reason `the stack is full`.

```text
| page without access | reserve 128 KB | 8 MB for the program                <- the calls start here, and go to the left
                                       ^ stack_limit
```

- **The code of the program** can use the 8 MB and the reserve. It touches each page of its frames, so it always reaches the page without access.
  The signal handler `handle_full_stack` of [Call.c](../../../runtime/Call.c) then writes the place and the stack pointer of the
  last handler into the registers of the signal, and returns. So the run continues at the `catch`, as after a `throw`.
- **A function of the machine** must not stop in the middle of its work, because a list or a table can then be wrong. So the code calls it through an
  entry that uses no stack: it compares the stack pointer with `stack_limit`, and below it, it reads the page without access. The same signal
  handler then throws the exception before the function starts ([machine-code.md](../compiler/machine-code.md#the-entries-of-the-machine)).
- **`===` and `objectid`** of a value go through the values in it, one call for each, so they make the same comparison at each call.
- **A function of a C library** starts with the reserve or more. When it needs more than that, the run ends as `stack_full`, also when a `try` waits.
  Such a function can hold a lock that a jump would never give back.
- **The exception** is one value for the process, outside of the region of memory, so a throw needs no memory and no stack. It has no
  fields. A `catch` and a `finally` get it also when the stack has no room for one more call.
- **A `catch` of a call near the end** can have too little stack for its own work. It then throws the next `StackOverflowError`, and a call before it gets
  that. So the last one or two `finally` of a recursion without end can miss a part of their work, as in stock Julia.
- **A task** has a stack of its own with 4 MB for the program, and the same reserve and page ([tasks.md](tasks.md#the-stack)).

How deep a program can call depends on the size of the frames in its machine code. So a run keeps the mark that its stack was full, also when a `catch` took
the exception and the test passed, and both servers keep no result of such a test
([decision 14](../../design/architecture-decisions.md#14-a-test-result-depends-only-on-the-code)).

## The table of selections

A call with values of open types asks the run process for the method that wins for the types of the values: `select_method` in
[Machine.c](../../../runtime/Machine.c). The process keeps a table of these selections outside the pages of the values. The key of a row is the
address of the block of `methods` of the call and the address of the description of the type at each place, and its value is the slot of the entry of the method. A
description has the supertypes of its type, so a program where a struct has another supertype gets rows of its own. On a miss, the
process reads the block that the compiler wrote: a method fits when it accepts the type at each place, and the method wins that accepts fewer
types than each other one that fits ([decision 106](../../design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)). When no method fits, or two fit without a winner, the process gives
a function of its own in place of the method. The code calls it with the values, as it calls a method, and the function throws the `MethodError` with these values and with a reason that
names the call and the methods. So a call that finds its method pays nothing for the values of the exception. Without a winner, these are all methods that fit and that no other method that fits beats, in the order of their names, as
the compiler names them for exact types. A block with the long numbers of the things has no names, so the reason has the marks of a list then, and the server makes the order when it writes the names. When the
names need more than about 3,800 bytes, the reason has the count of the methods that it does not name. The code of an executable asks for a selection only when its own tests of the types find no method
([decision 161](../../design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)). A run process that prints for the person itself keeps these names beside its table, as the program shows them
([decision 130](../../design/architecture-decisions.md#130-a-run-process-that-prints-for-the-person-itself-keeps-the-names-of-each-block-of-methods-beside-its-table)). A new code file empties the table, because it can put another block at the address of an old one.

A tuple in the place of an open type has the types of its parts in the value, and its type number is that of `Tuple` or of `NamedTuple`. When the types of the parts can decide which method wins, the code of the call asks `select_by_parts` in
place of `select_method`, with the address of each value ([decision 323](../../design/architecture-decisions.md#323-a-call-selects-by-the-types-in-a-tuple-that-only-the-run-knows)). The first search with some type numbers sorts the methods
of the block: a method fits, does not fit, or needs the parts. When a method wins against each one that needs the parts, the row has this method. Else the row has the entry `PARTS_DECIDE` and the list of the methods that are left, and each call
compares the parts of its tuples with the forms of these methods (`select_left_method`). So a run with 10,000 lists of types has one row for them. For `hasmethod`, the entry is `has_method_by_parts`.

A row has 24 bytes: the address of the block, the value, and the place and the length of its key. The keys lie in a second array. The table doubles its room when it is three quarters full.
The time limit can end a run in the middle of a new row, and the process of a program continues with the next step. So a new room is written after its memory, the key is counted before its row, and the address of the block is written
last: a row without it is empty.

### The near rows

Before the table of selections, a search looks at two places of a small table, the near rows ([decision 296](../../design/architecture-decisions.md#296-a-call-that-a-run-repeats-finds-its-row-with-numbers)). The key of a near row is two
words of numbers. The first word has the use (a call, a field, a called field or a property), the slot and the number of the first type. The second word has the numbers of the other types, or the address of the
name. So a call that finds its row there reads no description, no name and no block of methods.

- **The second search of a call writes its near row,** from the row of the table of selections. A call that runs one time writes nothing here. A call without a method, a property that is written and can reach an own
  method, and a call with more numbers than the key can hold always ask the table of selections.
- **Each key has two places,** which its hash gives. A new row takes its first place, and the old row there moves to its other one. A new row moves at most four others (`NEAR_MOVES`), and the last one is lost. With one
  place for each key, two calls of a loop could take it from each other in each round. The code of a call looks only at the first place. The rare functions that ask the table of selections look at the other one before.
- **No search sees a row in the middle of a move.** Only the thread of the run reads and writes its near rows, and a search copies its answer before other code runs. The time limit can end a move, but the next run
  empties all near rows first. A program with more threads gives each thread its own near rows.
- **The room grows.** There are 64 places of 32 bytes first, and at most 1,024: their count doubles when the table of selections doubles. They lie
  behind this table in the same memory, so a program with few calls writes into no more pages.
- **A type keeps its number when its description changes.** So each event that can change an answer empties all near rows: the start of a run, a new code file, a new name of a field, and the end of the types that a run
  made (`clear_near_rows` in [Machine.c](../../../runtime/Machine.c)).
- **They hold only for the program table of the run.** The two tables of a traced run have other code for the same slots, so a traced run asks only the table of selections.

### A test with a type that leaves a part open

`value isa Vector{<:Item}`, a method for `shapes::Vector{<:Shape}` and a field of the type `Box` accept types that no list names. `is_subtype` in [Machine.c](../../../runtime/Machine.c) says whether the type of a
value is below such a type. It reads the types in the braces of both descriptions and has the rules of [Subtype.gl](../../../compiler/Subtype.gl): `Box{Int}` is not below `Box{Any}`, and it is below `Box{<:Any}`. For
a type that leaves no part open, the list of the supertypes in the description gives the whole answer. Only the abstract types of the arrays are another case: the description of `Vector{Int}` does not list `AbstractVector{Int}`,
because each array type of each program would then need this type too. `is_type_below` finds it from the type of the elements.

The `1` of `AbstractArray{Int,1}` stands in the list of the types in braces as one word that is larger than each type number (`PART_VALUE_NUMBER_START` in [Runtime.h](../../../runtime/Runtime.h)).

Such an answer can change while the types at the places of the call stay the same: `Vector{Box}` is below `Vector{<:Shape}` until `Box` gets another supertype. So a row of the table also keeps each type that its
selection read, with the address of its description. The row counts only while each of these addresses is still in the table of the program. A selection without such a type reads no other type, so its row has no list.
In a run whose program never changes, such as an executable, a test, a call or a profile, no type gets another description, so no row has a list there. A type that the run makes and takes away again needs no list either: a row
gets only types that are complete, and the run takes away only a type that is not complete yet.

### A method with type parameters

`describe(values::Vector{T}) where {T}` accepts each array, so a list of types can not say what fits. When a method of a call has type parameters, the first word of the block of `methods` has the mark
`FORMS_MARK`, and the block has the types of each method as *forms*: a list of numbers for a type, for a type parameter, or for a name with other forms in its braces. The match in
[TypeMatch.h](../../../runtime/TypeMatch.h) compares the forms with the types of the values, finds a type for each type parameter and compares it with its limit. It has the rules of
[TypeMatch.gl](../../../compiler/TypeMatch.gl), which does the same for the types that the compiler knows. The types that it reads are kept in the row of the table, as for a type that leaves a part open.
A block without the mark is that of a call without such methods.

The entry of the method in the block is that of its [general code](../compiler/machine-code.md#the-exact-codes-and-the-general-code-of-a-method). A tuple in the place of an open type has its types in its value, and
not in its type number. When only these types say whether a method fits, the run stops with "not in the language yet".

### A type that selects a method

`describe(::Type{Label})` takes only the type `Label`, and all types as values have one type number, that of `DataType`. So when a method of a call has a `Type{…}`, the first word of the block has the mark `TYPES_MARK`, and the
key of a value that is a type is the address of its description with the mark `TYPE_VALUE_MARK`. This address is the value itself, so the code reads it from the value without a call. In a match and in the record of a test, such a
value has two numbers: that of `DataType`, which each `T` of `f(value::T)` gets, and that of the type itself, which stands in the braces of `Type{…}`. A block without the mark has one row for all types, so a function that
takes each `DataType` makes no row for each type.

A `Val` works in the same way. All values of `Val` have one type number, and their 8 bytes say what stands in the braces: the bit of `TYPE_VALUE_MARK`, 2 bits for a symbol, a whole number or a `Bool`, and 59 bits for the address of the
symbol or for the number. Bit 59 is 0. These 8 bytes are the key of the value, and the match compares them with the value in the braces of a method. The type parameter `K` of a `Val{K}` gets them too. In the record of a test, a symbol has the
count of its bytes in the place of its address, and the bytes follow.

### The types that only the run makes

`Box{T}(value)` in the general code of a method makes a value of a type that possibly no code of the run names. `make_type` in [MadeType.h](../../../runtime/MadeType.h) gives the number of this type. It gets the
form of the type, and the list of the types that the selection found for the type parameters. `select_method` leaves the address of this list in the machine, and the code of the method reads it before its
first instruction. The process has one list for the same types and keeps it until it ends. So two closures that hold the address of their list are the same value for `===` when their types are the same.

The process keeps a table of the types that its code names and of those that it made, by the name before the braces and the types in them. So a type of the program keeps its own number: the `Vector{T}` of a call with an `Int` is the
`Vector{Int}` of the program. A type that the table does not have gets the next number above those of all slots, a description and a name. The description has the words that
[Description.gl](../../../compiler/Description.gl) writes, so the search, the print, `===` and the selection work with such a type as with each other one. For a struct, the block `forms Box` says how each type
with the name `Box` looks: the calls of its values, the limits of the type parameters, the types above it, and the types of the fields.

- **`kind{V}` takes the same way** when only the run knows the type in `kind`. The question `%braces` of [TypeQuestion.h](../../../runtime/TypeQuestion.h) gets the type and an array with the values of the braces (`fill_braces`, and `fill_joined_braces` for a tuple type and a union). The search in the table of the known
  types comes first, and then the block `forms Box`, which the block `calls Box` names.
- **`make_type` keeps the last types that it gave,** by the address of the form and the address of the list, because equal lists have one address. A loop that makes the same types again reads no form, which takes about half of the
  instructions away. The list has 256 places with two types each, and the older one of the two goes away first. The place follows from an address, which is another one in each run. So two types of one loop can
  get the same place, and with one type in each place they push each other out at each turn. An update of an instance empties this list and the table of the known types, so the next use finds the types of the new program.
- **The first new type of a run reads all types of the program** into a table, because the program can have the same type already. Each test runs in a copy of the run process. When a copy read the types, the run process reads them too, and
  each copy after that has them from its start (`read_known_types`). A request whose tests make no type reads no types.
- **An element of a new array and a field that a `new` leaves out** are 0, or `nothing` when the type is a union with `Nothing` and no type of the union is or holds an address in Julia. Only the run knows the type, so
  `has_no_address` asks the descriptions, as the function with this name in [Checker.gl](../../../compiler/Checker.gl) asks the types.
- **`TypeMatch.h`, `MadeType.h`, `JoinedType.h` and `PromotedType.h` are compiled for a small size,** because each executable has them, also one that never needs them. A selection and a made type are kept, so this code
  runs one time for each list of types. Only a selection by the types in a tuple runs it at each call. The type of an array `[a, b]` is found again for each array with values of two types.
- **The table of the program has room** for 65,536 made types behind the slots. The system gives a page of this room only when the process writes it. The next type ends the run as a limit of the language.
- **The names of the made types have at most 16 MB together,** because the name of `Two{T,T}` is two times as long as that of `T`, and the memory of these names is outside of the memory limit of a run. The name that
  passes this limit ends the run in the same way. The reason says which of the two limits it is: "the run made more than 65536 types" or "the run made types whose names have more than 16 MB".
- **A type parameter outside of its limit** throws the `TypeError` of Julia (`throw_limit_error`). The new types of this work go before the throw, so a program that throws it again and again makes no more types. Julia puts
  a `TypeVar` into the field `expected`. Giulia has no `TypeVar`, and a program can not read this field. So a type that has only the name `T<:Item` stands there for the print, and equal names have one number. A new type in
  the field `got` is such a type too.
- **A made type stays** until the process ends. Only a run whose program never changes can make one: that of a test, of a call, of a profile and of an executable. The run of a program with `giulia run`
  and a request of an instance end there with "not in the language yet", and the request changes no variable.
- **A version of a program with [new code](../parser/run-code.md#how-it-works) can name a type that the run made before,** for example in a new method `(wrap::Wrap{Float64})(size)`. The type keeps its number and its first description, and
  a call of its values always takes the list of calls from the block `forms Box` of the version of the caller (`find_made_calls`).
- **The run for an explanation** makes no such type, because it holds two programs, and a type can have another layout in each one. The report of `explain` then has a `note` that says this.
- **The record of a test has a row for each made type,** which says what the type is, because the next process gives the number to another type. So the server can name the type in the rows of the selections.
- **A test has no record when the names of its made types have more than 256 KB together** (`KEPT_NAME_LIMIT`). The server describes each type of the record again when it asks whether a result still holds, and
  with 16 MB of names each request needed almost a minute for it. Without a record, the result holds for one run, and the test runs at each request
  ([decision 344](../../design/architecture-decisions.md#344-a-test-that-makes-types-with-very-long-names-runs-again)).

#### The exact type of a tuple

A tuple in the place of an open type holds the type of each part, and no number of its own type ([decision 151](../../design/architecture-decisions.md#151-a-tuple-in-the-place-of-an-open-type-carries-the-types-of-its-parts)). `find_exact_type` in
[MadeType.h](../../../runtime/MadeType.h) gives this number from the types of the parts, and makes the type when no text of the program names it. Three places ask for it:

- **`typeof(value)`** asks with the question `TYPE_QUESTION_OF_VALUE` when the value is a tuple.
- **A general code whose type parameter stands for such a tuple** asks at its start with `TYPE_QUESTION_SELECTED`. The address of its list has the lowest bit set (`TUPLE_LIST_MARK`). `complete_selected_types` takes the types of the selection and the
  values of the call, finds the exact types of the tuples, and gives the address of the list for these types. The process keeps this list like each other one.
- **A name that no part has** throws a `FieldError` with this type, when the program of the run can not change.

A made type of a struct or of a tuple with names has the names of its fields too, so `fieldnames(typeof(value))` and `hasfield(typeof(value), name)` find them (`find_made_fields`). A made type of an array has `ref` and `size`, the two
fields of an array in Julia.

A run process that is compiled with `-DCHECK_MADE_TYPES` also builds each type of the program that it finds in the table, and stops when a word or the name is not that of the compiler. The random rounds
`type-parameters` use it.

### The other questions about a type

`===` with two values of open types asks the process too, and so does `===` of two structs for each field of an open type: `is_same_value` compares the two values by the description of their type. All tuples have one type number in such a place, so
the process reads the types of the parts in the tuple itself (`Tuple` and `find_next_part` in [Runtime.h](../../../runtime/Runtime.h)). `===`, `objectid`, the print and the search use this one walk over the parts.
A loop asks for one part after the other. So `walk_to_part` keeps the end of its last walk, when the walk had more than 4 parts, and the next walk over the same tuple continues there. A search for free memory and the start of a
run forget this walk, because another tuple can then have the address.
All tuples with names have another number, and the first part of each one is a symbol with its names, so this walk compares the names too.

`hasmethod` with `typeof` of a value of an open type asks `has_method`, which reads the block `has f(T)` and the same table. When no method fits, it
gives `false`, and the row gets the entry 0, so a call with these types stops as on a miss ([decision 111](../../design/architecture-decisions.md#111-hasmethod-asks-the-selection-of-the-compiler-or-the-run-process-with-the-block-has-ft)).

`applicable`, a `hasmethod` about a function value and `which` ask `answer_type_question` with the array of the function and the values or the types. [MethodQuestion.h](../../../runtime/MethodQuestion.h) finds the block `asks typeof(f)`
in the description of the function, reads the entry for this count of values, and asks `has_method` with the types of the values. When no method of the program fits, the entry says whether the language takes the
values itself ([decision 361](../../design/architecture-decisions.md#361-a-question-about-the-methods-of-a-function-takes-each-function-that-is-a-value)).

`invoke` with `typeof` of such a value asks `select_method` as a call does. At the place of a written type, it gives this type in place of the type of the value.
When the method can have type parameters, the block has `WRITTEN_MARK`, and the types of the values stand behind these types: they give the type parameters of the method that the first ones select
([decision 145](../../design/architecture-decisions.md#145-invoke-calls-the-method-that-the-written-types-select)).

## The operations with open types

`a + b` with a value whose type only the run knows asks `compute_operation` in [OpenOperation.h](../../../runtime/OpenOperation.h), and a comparison asks `test_operation`. Both read
the kind of each value in the description of its type, and compute what stock Julia computes for these kinds. They give no value when a method of the program can take the values, so the code
then asks the table of selections. When also no method takes them, the code calls the function again with a mark, and the process ends the run:

- with a `MethodError`, or the other exception of Julia, when Julia has no method for these types,
- with the reason "Giulia has no `*` of `Int64` and `Vector{Int64}` yet, and Julia has one", when only Julia has a method. No `catch` takes this end.

`convert_value` changes a value of an open type for a field, an element, a variable or a result with a type, as `convert` in Julia. The code asks it only when the value has another type than the
place. A result can have a type that the code of the caller does not name, so the code gives these functions a list with the numbers of the types of numbers and characters
([decision 172](../../design/architecture-decisions.md#172-the-run-process-computes-an-operation-with-open-types)).

A value that `convert_value` can not change can still have a method of `convert` in the program or in the library. An entry that writes a field, an element or a new struct then writes nothing. It puts the type of the place into `needed_type` of the machine and the index of the value into `needed_value`, and returns. The code calls the method
and asks the entry again with the result ([machine-code.md](../compiler/machine-code.md)). When no method of `convert` can run at a place, the code does not ask, and the entry throws the `MethodError`.

## The fields that a run finds

The code of `item.size` for a value of an open type calls `find_field`, `read_field` or `write_field` in [Machine.c](../../../runtime/Machine.c). The process keeps two kinds of names
beside its table: for the slot `field size` the name of the field, and for the slot of each type the names of the fields of this type, in the order of its description. A request
gives the second kind with the negative number of the slot. Only a request whose code has a slot `field X` has these names. They are the names of now, so a new name of a field
changes no code ([decision 53](../../design/architecture-decisions.md#53-an-open-use-of-a-field-keeps-its-name)). In a program that changed while it runs, the code of an older version finds a field by the
name of its own version ([FieldNames.h](../../../runtime/FieldNames.h), [program-change.md](../parser/program-change.md#how-it-works)).

The first use of a name with a type compares the names, and puts the place and the type of the field into the table of selections. The key of this row is the address of the names of the
fields of the type, the slot of the use, and the description of the type. New names empty the table.

A type without the field gives a `FieldError`. A mark before a name says that only Julia has the field, such as `size` of an array: the run then stops, and no `catch` takes this end.
The same is so for a write into a struct that can not change, for a value that does not have the type of the field, for a tuple, and for a struct with more than one field of the name.
A read of the value of a `WeakRef` ends the run when a method declares
`same_result`, as the code of a method does when it knows the type.

`getfield`, `setfield!`, `hasfield` and the other functions that take a name read the same names, in `find_called_entry` and `read_field_names`. For a name that is a value, the key of the row has the symbol, and the slot is `field ()`. The
record of a test then holds the type and the bytes of the name, because a symbol is an address of this process: `found size(Label)`. A name that the struct does not have is in the record too, so a field with this name repeats the test.
`fieldnames` and `fieldcount` put the type alone into the record: `found (Label)`, whose key is the list of all names. A mark before each name says that a type of the language, such as `ArgumentError`, can have other types of its fields in Julia,
so `fieldtype` ends the run there. Another mark, without a name, stands for a field that only the language has, as the text of a `MethodError` for `showerror`: no name finds it, and `fieldcount` does not count it.

A closure has the names of the variables that it uses, sorted, because Julia has the fields of a closure in this order. Its description has the variables in the order of their first use. So one more line behind the names has the place of each one in the
description, such as `+2 1`, and `find_variable_place` reads it. A variable that Julia keeps in a `Core.Box` has the mark of a field that only Julia has: `fieldnames` gives its name, and a read ends the run. A local function that uses its own name is such a
field of itself, with the place 0. A closure with keywords has only the names of the variables that a default value uses. Before them stands the mark without a name, for the second function that Julia has as the first field. The names come from the text of the whole method, so the check of the method writes them into the answer about the closure (`ASK_CLOSURE`), and a request only reads them. A use with the name in the text, such as `item.size`, never takes a variable of a closure, because its code has the type of the fields of the structs with this name (`refuse_variable`).

A struct that leaves a type parameter open, such as `Box`, has the names of the fields of its definition. Its description has no places of fields, because no value has this type. Behind the types in the braces, it has the number of the
fields and the type number of each one, which the compiler finds with `list_open_field_types`. The number 0 stands for a type that has a `where` in Julia, and `fieldtype` ends the run there. A type of this form that the run made, such as
`Pair{Label}` that no text names, has only the names: `fieldtype` ends the run with a reason of its own.
A struct with an own `getproperty` or `setproperty!` has one more line behind its fields for each of them, `+getproperty` or `+setproperty!`. Their mark says that no name finds them, and `fieldcount` does not count them. Only `take_property` reads these lines, as the next section says.
`getproperty`, `setproperty!`, `hasproperty` and `propertynames` use the same entries for a value whose struct has no own method. `setproperty!` gives `write_called_field` the list of types for `convert_value`, so the entry changes the value as `write_field` does.
For a tuple with names, a use of the type `Any` gets the part from `take_named_part`, and `hasproperty` and `propertynames` read the names in the tuple. The run looks for the part at each read, because the names are in the value and not in its type.

Each kind of run gets the names in the same way: a test, a traced run, `giulia run`, an instance, a seed, and an executable, which has them in its file. The names
of an executable do not change.

The record of a test gets each new row, with the slot of the use and the type. A write also reads two descriptions: that of the struct, to know if it can change, and that of the
type of the new value, for the abstract types above it. So the write marks the slots of these types, and the record names them.

## The properties that a run finds

A struct can have an own `getproperty` or `setproperty!`. When only the run knows the struct of `item.size`, the use calls its slot `select getproperty(Item, Symbol) where {.size}`
([OpenProperty.gl](../../../compiler/OpenProperty.gl)). The code of this slot calls `take_property` in [Machine.c](../../../runtime/Machine.c), which gives one of two things:

- For a plain struct, it gives the value of the field, or writes it. It throws or ends the run as `read_field` and `write_field` do.
- For a struct with an own method, it puts the entry of a code into `property_method`. The code of the slot then calls this entry with the value of `property_name` as the name.

The block `properties getproperty(Item, Symbol) where {.size}` says what the process can select. It has the slot of the name of the field, the slot of the block `methods getproperty(Item, Symbol)`, and one code for each struct whose own method
always wins for this name. Such a code holds for one struct and one name, as the code that a use of a known struct calls. The ordinary code of a method gets the name as a value. It runs in the other cases:

- The name is a value, or the struct does not have a field of this name.
- The struct has type parameters.
- The type of the new value selects the method.

The first use with a struct and a name looks at the names of the fields, which say if the struct has an own method, and then selects the method as each other call does. One row of the table of selections keeps the result. Its key has the addresses of
the two blocks and of the description of the type, the symbol of a name that is a value, and the type of a new value. So a plain field costs one search in the table, as in `find_field`. A row for an own method keeps also the types that the
selection read, so it goes away with them.

The record of a test gets two rows. `found size(Label)` says which field and which own methods the struct has. `selected getproperty(Label, Symbol)` says which method won.

When no own `setproperty!` takes the new value, the process changes the field. Two methods without a winner throw a `MethodError`.

## The table of symbols

A symbol is the address of its record in the table of symbols of the process: `find_symbol` in [Machine.c](../../../runtime/Machine.c). The
record holds the text of the symbol, with 8 zero bytes before and after it, in the memory of C. It is never freed, and a new code file keeps
it. So a copy of the process keeps each symbol, and the number of a symbol never leaves the process. The table finds a record by the hash of
its text, and it doubles its room when it is half full. Most symbols are constants of the code. So the process also keeps the last symbol for each of 1,024 places, and the address of a text gives its place there. When the symbol
at this place has the content of the text, the process computes no hash.

[Print.c](../../../runtime/Print.c) prints a symbol as `repr` of Julia does: `:size` for a name, `:(==)` and `:+` for an operator, and
`Symbol("a b")` for each other text. The rules of a name and the list of the operators are the tables of
[SymbolText.h](../../../runtime/SymbolText.h), which [make-symbol-text.jl](../../../test/make-symbol-text.jl) makes from the parser of Julia.
They have 3,648 bytes, because each executable has them too, for a `Val{:dark}` in the text of a `MethodError`. The print in the language reads
the same tables.
The print of a program has the same rules in the language ([machine-code.md](../compiler/machine-code.md#the-print-of-a-value)), so an executable has no `Print.c`.

## The run of a test

The run process makes a copy of itself for each test, and some copies run at the same time. A test has six
outcomes:

| Outcome | What happened |
| --- | --- |
| `passed`, `failed` | The test gave `true` or `false`. |
| `stack_full` | The program calls too deep, and no `catch` takes the `StackOverflowError`. Each test has a stack of 8 MB. |
| `time_over` | The test used more processor time than the request gives, or it slept longer. Both servers give each test 1 s. |
| `stopped` | The program ended its run, such as with a throw that no `catch` takes, with an index outside of an array, with a call for which no method fits, with a broken condition, when a C function such as `exit` ended the process, or when a search left no free page in its 4 GB of memory. The answer has the fault: its kind, two numbers and a text. The reason of a throw is the text of an `ErrorException`, as for `error(text)`, the reason of the fault for an exception of a fault, and the print of another value. The answer of a server has the type of the exception in the field `exception`, such as `BoundsError`; a limit of the language, a broken condition and the end by a C function have none. The server writes the reason from the fault, with the names of now ([decision 104](../../design/architecture-decisions.md#104-a-broken-condition-is-data-until-something-shows-it)). |
| `crashed` | The test ended with a signal. The fault is in the compiler, in the machine or in a C function, or the program used a wrong address in the memory of C. |

The status of the copy says how the test ended only when the copy came to the end of its work, which it writes into memory that it shares with the run process. Without this, the status is that of a C function, and the
reason is `a C function ended the process of the test with the status 0`. So a test passes only when its own function gives `true`. A fault of the run process in the copy (`fail`) has a mark of its own there
(`mark_failure`), and ends the request. The runs of [a profile](profile.md) follow the same rule.

The marks lie in memory that the copy shares with the run process, so they are known after each outcome. Each new row of the table of selections
of the copy lies in such memory too. A test that needs more than 1,048,576 numbers for its rows stops.

```json
{"test": "test_last()", "outcome": "stopped", "exception": "BoundsError", "reason": "the index 4 is outside, the number of elements is 3",
 "calls": [{"method": "test_last()", "expression": "values[4]"}], "used": ["test_last()"]}
```

The store keeps the outcomes `passed` and `failed`, and `stopped` for an error of the program, with its reason. A kept result holds in each program in which the slots that ran
have the same keys, the questions of the test about files have [the same answers](#the-inputs-of-a-test), the calls with values of open types select the same methods, and the types whose abstract types the run read have the same descriptions ([decision 107](../../design/architecture-decisions.md#107-the-record-of-a-test-names-each-method-that-a-call-with-values-of-open-types-selected)). For a field that the run found by its
name, the compiler finds the same field, place and type in the struct ([decision 53](../../design/architecture-decisions.md#53-an-open-use-of-a-field-keeps-its-name)). The other ends come from the machine, so these tests run each time: a limit of the time or of the memory, a crash, a C function
that ends the process, such as `exit`, and a C function that the system does not have.
A test whose stack was full also runs each time, when it passed too, because its result depends on the size of the frames in the code. So does a test that made types whose names have more than 256 KB together, and a test that used something that its record can not name, such as a `Val` of a symbol with a comma.
The run process gives the reason with the answer of the test (`RESULT_OF_FULL_STACK` and the next ones in [TestRun.c](../../../runtime/TestRun.c)), and both servers write it in the field `runs_again`
([decision 344](../../design/architecture-decisions.md#344-a-test-that-makes-types-with-very-long-names-runs-again)).

A result can be old when the test used what the store does not see: a clock, the random numbers, a file or another program of the system, which only a test that declares `outside_effect` can reach, a C function, or a
[`WeakRef`](memory.md#weak-references) that a search made empty. The run process gives this with the answer of the test (`was_outside_used` in [Task.c](../../../runtime/Task.c)). The answer of the server has the number of these
results in `can_be_old_count`, and `giulia test <branch> --again-outside` runs exactly these tests again. The program can declare that a C function depends only on its arguments, with a constant
such as `const LIBC_strlen_is_pure = true`. In the server in the language, a kept result also holds on another kind of processor, but not when C got or gave a float
([decision 141](../../design/architecture-decisions.md#141-the-result-of-a-test-holds-on-each-kind-of-processor-but-not-when-c-gets-or-gives-a-float)).
`giulia test <branch> --again` runs each test, also one with a kept result, and names each outcome that is not the kept one
([decision 136](../../design/architecture-decisions.md#136-an-agent-can-run-a-test-again-although-a-result-is-there)).

The run process of the tests is in [TestRun.c](../../../runtime/TestRun.c). The server that starts it decides how many copies run at the same time, and
it gives the time limit: `TEST_TIME_LIMIT` in [TestRun.gl](../../../server/TestRun.gl), and the same number in the server in Julia.

### The late code of a test

The server can start the run process while some functions have no machine code ([decision 309](../../design/architecture-decisions.md#309-a-test-can-wait-for-the-machine-code-of-a-function-and-set-names-only-a-missing-function-that-a-test-calls)). Then `run-tests` gets two more arguments, the numbers of two
open files in memory: the exchange and the file with the late blocks ([LateCode.c](../../../runtime/LateCode.c)).

- **The table has an entry of 16 bytes for each late function** (`make_late_entries` in [Call.c](../../../runtime/Call.c)). It takes the number of the function to `enter_late_call`. This code waits for the block, writes its address into the table, and goes to its start with all registers of the call. All
  entries lie before the code, so the walk over the calls that wait never takes one for a block.
- **A wait uses no signal and no stack of the run.** A test can take each signal away with a C function. And a call at the end of the stack must need no byte more than one of a function that is there, because a test can see how deep it can call.
- **The exchange has a state for each late function:** missing, wished, in work, ready, or refused. A test changes the first one, and a compile process of the server the others. Each change is one instruction of the processor. A test waits with `futex` for the next state.
- **A list of the wishes is only the fast way to a compile process.** A process that signal 9 ends can leave a wish out of this list. A compile process without work looks at all states after a second, so it finds this function too.
- **The late file is the second half of the range of the code.** The first half is the code file of the store. So a late block is a block like each other one, also for the calls that wait.
- **Before each test, the run process takes the ready functions into its table.** So the next test does not ask for them. A process that a test makes has a table of its own and shares the exchange, so it can ask too.
- **A test that calls a refused function has the outcome `UNMADE`,** also when one of its processes made the call. The server then says which function blocks the test.
- **The steady clock stands still during a wait** ([decision 310](../../design/architecture-decisions.md#310-the-steady-clock-of-a-test-stands-still-while-the-test-waits-for-machine-code)).

### The files of a test

A run with the clock of a test makes each call of `call_system` for files with [TestFolder.c](../../../runtime/TestFolder.c) and not with [File.c](../../../runtime/File.c). [library.md](../library/library.md#the-files-of-a-test) says what the
test sees.

- **The real folder** has the name `giulia-` with 16 hexadecimal digits, in the folder of `TMPDIR` or in `/tmp`. The run process makes it at the first use, so a test without files pays nothing. It is the root of all paths of the
  test, and `tmp/giulia-test` stands in it. So the path `/tmp/giulia-test/jl_1` needs no change.
- **`find_place` follows the links and each `..` of a path** and gives the place that the path names. At a place outside of `/tmp/giulia-test`, a question goes to the machine as [an input](#the-inputs-of-a-test), and a change ends the run.
- **No path leaves the root,** also when `find_place` has a fault. `open_in_root` is the only place where the kernel follows a whole path, with `openat2` and `RESOLVE_IN_ROOT`: `..` and a link with an absolute name stay below the root.
  A call that makes, deletes or moves a name opens the folder of the name there, and gives the kernel the last name alone.
- **A rename of another process does not reach a test.** While any process of the machine renames a file, `openat2` can refuse a path with `..` with `EAGAIN`, because the kernel can not prove that the path stays below the root. So
  `open_in_root` tries again, 1,000 times at most. With a process that renames without a pause, about 6 % of the first tries of a test fail, and in 8.3 million opens no path needed more than two more.
- **The run process gives each change its time,** because the kernel gives a file the time of the system. A change of a file changes its time, and a change of a name changes that of its folder.
- **The numbers of the inodes** are the places of the files in a list of all files that the test asked about. The system can give the inode of a deleted file to a new one, so a delete takes the file out of the list.
- **The number of an open file** is the first free one from 3 on, of the test alone. So a test can not reach the files of the run process.
- **A small process deletes the folder.** It is a copy of the run process, and it waits at a pipe that closes when the run process ends in any way: also at a crash, at the time limit and at a kill. It ignores the signals
  that ask a group of processes to end, such as that of Ctrl+C. Only an end of the machine or a `SIGKILL` of all processes at one time leaves the folder.
- **The deletion has two folders open at a time,** for any depth, because a service can often have only 1,024 open files. A folder that is not empty moves up into the real folder, gets a number as its name, and waits there for
  its own turn. The work ends when a round takes nothing away, and each thing goes one time.
- **A change of another place, and more than 1 GB,** end the run with the fault `FAULT_FILE`, whose text the run process writes. It is no exception, so no `catch` takes it.
- **The traced run of a report** gives each of its two runs a folder of its own, and a new one for each pass. The report [compares the two folders](fault-report.md#a-test-with-files).
- **An executable has no code for this.** `Main.c` puts the function into `call_test_files`, and the start of an executable does not.

### The inputs of a test

A question of a test about a file of the machine is an input of its result. [Input.c](../../../runtime/Input.c) asks the machine, and writes the question and a key of the answer into memory that the copy of the test shares with the run process:

| The test calls | The question in the record | Its key |
| --- | --- | --- |
| `read("person.json", String)` | `openread person.json` | the hash of the bytes |
| `filesize("person.json")` | `getsize person.json` | `2` |
| `isfile("later.txt")` | `getmode later.txt` | `-2`, the number of the error |
| `readdir("examples")` | `scandir examples` | the hash of the names |
| `pwd()` | `getcwd ` | the hash of the path |

- **The key is the number of the answer, or a hash of its bytes:** BLAKE2b with 256 bits ([Hash.c](../../../runtime/Hash.c)). A read and a hash of 100 files with 100 KB each take 7 ms.
- **The answer of `run-tests` has the questions with their keys** behind the slots that ran. The server keeps a question as one more name beside them, such as `input getsize person.json`,
  and its key beside the keys of the code. So the store has no new table for it.
- **Before a kept result counts, the server asks each question again,** with the same function `ask_system`. The server in the language calls `find_input_key` in its own process. The server in Julia starts `giulia find-input-keys`.
- **The client sends the folder of the agent** as the last text of each request. The run process and the questions of the server start there. When the agent deleted this folder, they start at `/`.
- **A `giulia` that sends no folder gets an error.** The number of the texts in the header of a request is negative. A positive number comes from an older `giulia`, and its last
  argument is no folder. A server writes its own `giulia` into the folder of the store at each start, so only a copy that a person put there can be older. An older server reads no
  argument from a negative number, so it answers with its list of commands and changes nothing.
- **The path in the record is that of the program,** and not the whole path. So two agents with equal files in two folders share a result. A path that goes through the folder of the test, such as
  `/tmp/giulia-test/../../etc/hosts`, stands there as the place that it names, because the machine has no such folder.
- **`open` for a read takes all bytes of the file,** and the test reads this copy. So the key is that of what the test could see.
- **A question with two answers in one run** stands in the record with both keys. No later request can have both, so the test runs again.
- **What the record can not have:** `/proc`, `/sys` and `/dev`, a pipe, a socket, a file with more than 1 GB, and more than 16 MB of questions. The run then ends with the fault `FAULT_FILE`.
- **A test with `declares(outside_effect)`** has no such questions in its record. Its result [can be old](#the-run-of-a-test) when it used a file.
- **`run-functions`, the profile and a report** ask the machine in the same way, but they write nothing down.

## The calls that waited

A run that ends with an exception or with a full stack has a list of the calls that waited for its last call. The answers of `test`, `explain` and `evaluate` give it in the field `calls`, the
innermost call first:

```text
function check(x::Int)                      "calls": [{"method": "check(Int)", "expression": "throw(TooLarge(x))"},
    if x > 3                                          {"method": "outer(Int)", "expression": "check(x + 1)"},
        throw(TooLarge(x))                            {"method": "test_outer()", "expression": "outer(5)"}]
    …
```

- **The list belongs to the throw.** `rethrow()` and the end of a `finally` throw the exception with the list of its first throw, and `throw(exception)` starts a new one. A throw writes the calls
  up to the function with the `catch`. The calls that wait for this function follow when the exception goes on, or when the program calls `catch_backtrace()`
  ([machine-code.md](../compiler/machine-code.md#exceptions)). A throw that a `catch` 10 calls up takes needs 0.05 to 0.11 µs.
- **How the walk works.** The code of a call does nothing for the list. [WaitingCalls.c](../../../runtime/WaitingCalls.c) starts with a place in the code and the stack pointer there: that of the last entry of
  the machine, or that of the signal of a full stack. The [table of the block](../compiler/machine-code.md#the-table-of-the-calls) says where the frame ends. The word there is the place in the
  function before it, and so on until the start of the run.
- **The list has no name.** It gives each call as two numbers: the slot of the method, and the place of the call among the calls of the method. The server asks the compiler for the expression
  only when it writes an answer (`ASK_CALL_NODES`).
- **A program can write the list into a text,** with [`showerror`](../compiler/language.md#the-text-of-an-exception). A run whose code can do this gets the names of the methods from the server
  ([machine-code.md](../compiler/machine-code.md#the-print-of-a-value)). The text has the names and no expressions.
- **When each task waits for another one,** no throw is the cause, so the answer of `test` and `explain` has a list for each task in the field `tasks`: first the task of the test, and then the others, the oldest one
  first. Of more than 20 tasks, it has the first 20, and `more_tasks` is the number of the others:

  ```json
  {"test": "test_two()", "outcome": "stopped", "reason": "each task waits for another one",
   "tasks": [{"calls": [{"method": "test_two()", "expression": "wait(task)"}]},
             {"calls": [{"method": "wait_in_task(Base.Condition)", "expression": "wait(condition)"}, …]}], "used": […]}
  ```

- **A long list.** Of more than 20 calls, the answer has the first 15 and the last 5, and `more_calls` is the number of the others. The walk goes over all of them, but the list holds only
  these 20, so it has one size and needs no memory of the program. It remembers what the table says
  about 1,024 places, so a recursion reads the table one time for each of its calls in the text.
- **A closure and an operator of a program** are calls as each other one. A closure has the name that each answer gives it, such as `closure 1 of test_sum()(Int)`, and the expression comes from
  the text of its method. An expression with a `do` block of many lines ends after the first line with ` …`. The code between the call of a function as a value and the function has no line.
- **A call without an expression** is one in code that the compiler makes, such as the method of a default value, and one in a closure of a request, whose text is in no method.
- **No list** has a run that ends in another way: at a limit of the language, a broken declaration, the time limit or a crash. A full stack in a function of a C library has none either, because the
  walk knows no frame of such a function.
- **A call can be missing.** The call at the end of a function can be a jump, and then the function does not wait any more. The code of a request is in no list, because it is no method.
- **The server itself and a run for `explain`** have no tables, so a run there has no list, and `catch_backtrace()` gives a value without calls. **An executable** has only the sizes of the frames, and it writes the calls as numbers
  ([executable.md](executable.md#the-calls-that-waited-at-a-fault)). Its run process does not have the code of the walk here, because only `open_program` of the code file of a store names it.

## A program that runs

`make_state()` gives the first state, and each step gives the state to `advance` and gets the next one. A step starts
100 ms after the one before it, or after the pause that the agent gives; 0 is full speed. The process prints one line
of JSON for each of these events:

```
{"program": 2, "changed": ["advance(State)", "make_state()", "wrap(Int)"]}
{"step": 0, "state": {"position": 0, "speed": 2}}
{"step": 1, "state": {"position": 2, "speed": 2}}
{"step": 2, "output": "wrap 4\n"}                            the program printed this text in the step 2
{"step": 2, "error_output": "no file\n"}                     the same for the standard error output
{"program": 3, "changed": ["wrap(Int)"]}                     it took an edit; an empty list is an edit that it does not use
{"program": 4, "refused": "State, or a struct in it, changed; the program runs with the old one"}
{"step": 2, "fault": "stack_full"}                           it waits for an edit, and then it does step 2 again
{"step": 2, "fault": "stopped", "reason": "…"}               the same, for a program that ended its run
```

The state holds numbers, characters, symbols, `Bool` values and structs of them that can not change, and no tuple yet. The memory of a step is free after it.
A float in the state is a number of JSON in the form of `string` of Julia. JSON has no number for `NaN`, `Inf` and `-Inf`, so they
are the texts `"NaN"`, `"Inf"` and `"-Inf"`. A character in the state is a text of JSON with its `repr` of Julia, such as `"'a'"`, and so is a symbol, such as `":size"`.
An address of C is a text too, such as `"Ptr{Int32}(0x00007f12a4c81010)"`.

After an edit, the server compares the newest program of the branch with the one that the program that runs
has. When they differ, it compiles what `advance` reaches and sends the entries of the table that changed, with the
line to print. So the agent that edits does not wait for the programs. A program takes also an edit whose tests fail.
To give it only good code, let it follow a branch of its own, and merge into this branch after the tests pass.

A program refuses an edit when `advance` has an error, when it is missing or gives another type, or when a struct in
the state changed. It takes a new name of a struct or of a field, and prints the state with the names of its start. It stops when the command ends, when the server stops, or with exit code 1 when `make_state`
breaks a limit. Ctrl-C ends it: at once between two steps, and in a step with an `InterruptException` in the function that runs. It then prints the line of this step and ends with the signal `SIGINT`,
also when the step ended before the exception arrived. A program whose step takes the exception in a `catch` goes on. `SIGTERM` also ends the step, and no `catch`
sees it. Then [the functions of `atexit`](tasks.md#the-end-by-sigterm) run. The step gives a line only when
it ended before the check.

The process maps a range of 64 GB of addresses for the code file, so it sees code that comes later. One program has
0.12 MB of memory of its own, and 0.20 MB when the program has 10,000 functions.


## The variables of the environment

| Variable | Form | What it does |
| --- | --- | --- |
| `GIULIA_SEARCH_EACH`, `GIULIA_SEARCH_EACH_CHECKS`, `GIULIA_MOVE_ALL`, `GIULIA_CHECK_MEMORY` | each run of a function | the settings of the search for free memory for the tests ([memory.md](memory.md#the-settings-of-the-tests)) |
| `GIULIA_SEARCH_THREADS` | each run of a function | the largest number of the threads of a search for free memory, from 1 to 64 ([memory.md](memory.md#the-threads-of-a-search)). Another value is an error at the start |
| `GIULIA_ARENAS`, `GIULIA_JOIN_EACH` | each run of a function | the settings of the open arenas for the tests ([memory.md](memory.md#the-settings-of-the-tests)) |
| `GIULIA_SEARCH_REPORT` | an executable | the file to which the process adds a line about its searches and its arenas at its end ([memory.md](memory.md#the-report-about-the-searches)) |
| `GIULIA_MISSING_FORM` | an executable | with the value `stop`, a form that Giulia does not have yet ends the run, also when a `catch` waits ([executable.md](executable.md#a-form-that-giulia-does-not-have-yet)) |
| `TMPDIR`, `TMP`, `TEMP`, `TEMPDIR` | each run of a function | the first one that exists names the folder for files that nobody needs later: that of `tempdir()`, and the one in which [the folder of a test](#the-files-of-a-test) stands |
| `GIULIA_TEST_POINTS` | `run-instance`, only in a build with `-DTEST_POINTS` | stops the instance at the points that it names, as a kill from outside does |

The variables of the server in the language are in [server.md](../server/server.md#the-variables-of-the-environment).

## The programs that a program starts

[The library](../library/library.md#commands-and-programs) starts a program with functions of the C library ([decision 247](../../design/architecture-decisions.md#247-a-program-that-runs-has-a-task-of-the-library-which-waits-for-its-end)). The run process has only what a run of the
server adds, in [Command.c](../../../runtime/Command.c). An executable has no code of this file, because it comes only through `server_programs`, which `Main.c` sets.

- **The files 1 and 2 in a run of the server** are no output of the program. So `call_system(:outputfile, 1)` gives a pipe in the place of the file 1, and a program that writes there gets this pipe. The run process reads it in each wait for files, and gives the text to
  the output of the run. The library waits for the end of a program in this way, so the text of the program stands before the next print of the run. In a test, `/dev/null` stands there.
- **At the end of a test,** no program that it started goes on. A test that declares an outside effect runs in a copy of its process. The process itself is the subreaper of the copy (`PR_SET_CHILD_SUBREAPER`): the system gives it each program whose
  parent ended, also one with a session of its own, and one that another program started. After the end of the copy, it ends all of them with `SIGKILL`, and then it ends as the copy did. This also holds for a test that crashes, and for one whose run process ends by a signal.
  The process that deletes [the folder of a test](#the-files-of-a-test) has the name `giulia-cleaner` and stays until its work is done.
- **`SIGPIPE`** is off from the first `call_system(:write, …)` on. When nobody reads the output of an executable any more, `end_at_closed_pipe` turns it on again and ends the process with it.

## The build

`sh runtime/compile.sh <path of giulia>` compiles the program with the C compiler of the machine. It writes the new file beside the old one and then
gives it the name, so a process that runs the old file is safe. The script also computes the version that `giulia runtime-version` prints: the
hash of the files in `runtime/` and of the options that the command gives. So two C compilers give one version. The server in Julia calls the script at its start, when the store has no `giulia`
with the hash of these sources. The server in the language is this program itself: at its start it copies its own file into the store, when the
file `giulia` there is different. [build-guide.md](../../guide/build-guide.md) has the steps.

### The order of the fixed variables

The C runtime has about 240 small fixed variables, 8 kB together, and 27 large tables, 5.8 MB together. The system gives a process a page of 4 kB when the process first writes into
it. So the small variables must lie close together: a new instance writes many of them, and it touches almost no table.

Each fixed table of 2,000 bytes or more has the mark `LARGE_TABLE` of [Runtime.h](../../../runtime/Runtime.h), which puts it into the section `.lbss`, behind all small
variables. Without the mark, a table that lies between small variables splits them, and each new variable can move a group of them over the border of a page. On 2026-12-30, a new
instance had 220 kB alone with the marks, and 240 kB without them. `TestRunTest` finds a table without the mark.

## The files

| File | What it does |
| --- | --- |
| [compile.sh](../../../runtime/compile.sh) | compiles `giulia`, with the small run process of an executable inside it |
| [Main.c](../../../runtime/Main.c) | the start of `giulia` |
| [Runtime.h](../../../runtime/Runtime.h) | what the C files share: the program table, the layout of a value, the description of a type, the outcomes, and the functions of each file |
| [Process.c](../../../runtime/Process.c) | the helpers of each run process: reads, writes, the file number of the answers, the memory of C, and `fail`, which prints a line and ends the process with the exit code 100 |
| [Client.c](../../../runtime/Client.c) | sends a command and prints the answer |
| [Help.c](../../../runtime/Help.c), [Help.txt](../../../runtime/Help.txt), [HelpBytes.S](../../../runtime/HelpBytes.S) | prints a page of the help; the text of all pages; the text inside the program |
| [Program.c](../../../runtime/Program.c) | maps the code file, and holds the program table and the names of the types, of the fields and of the blocks of methods beside it |
| [Call.c](../../../runtime/Call.c) | calls a function on a stack of one size and with a time limit, and continues when the function breaks a limit; takes the signal of Ctrl-C ([tasks.md](tasks.md#the-stop-by-a-person)) and `SIGTERM` ([tasks.md](tasks.md#the-end-by-sigterm)) |
| [WaitingCalls.c](../../../runtime/WaitingCalls.c) | the list of the calls that waited when a run ended, and that of the calls that wait at a sample |
| [Samples.c](../../../runtime/Samples.c), [Samples.h](../../../runtime/Samples.h), [ProfileRun.c](../../../runtime/ProfileRun.c) | `giulia run-profile`: the samples of a run, and the runs of a function for its profile |
| [Machine.c](../../../runtime/Machine.c) | what the code of a program needs from its process: the region of memory, arrays and texts, C functions, the table of selections, `===` of two values of open types, and a way to end the run with a fault as data; the pages, the search for free memory, and the check of the memory |
| [TypeMatch.h](../../../runtime/TypeMatch.h) | the match of a call with a method with type parameters: a part of `Machine.c` in a file of its own |
| [Arena.h](../../../runtime/Arena.h), [ArenaValue.h](../../../runtime/ArenaValue.h) | two parts of `Machine.c`: the memories of a run with their pages, their searches and their blocks; the check of a write, the copies, the join and the end of a block ([memory.md](memory.md#the-open-arenas)) |
| [OpenOperation.h](../../../runtime/OpenOperation.h) | the operations of the language for values of open types, and `convert` for a place with a type |
| [ConstantValue.h](../../../runtime/ConstantValue.h) | the values of the computed constants: the copy into read-only memory, and the report of a write into it ([memory.md](memory.md#the-values-of-the-constants)) |
| [MadeType.h](../../../runtime/MadeType.h) | the types that only the run makes, with their descriptions and names, and the arrays and the structs of these types |
| [FieldNames.h](../../../runtime/FieldNames.h) | a part of `Machine.c`: the names by which code finds a field, with those of the older versions of a program that changed while it runs |
| [Random.c](../../../runtime/Random.c) | the random numbers: the generator, the ranges, the seeds and the state of a new task, with the rules of Julia ([tasks.md](tasks.md#the-line)) |
| [File.c](../../../runtime/File.c) | `call_system`: the functions of Linux for files and folders, with one place for each path and each answer ([language.md](../compiler/language.md#a-call-of-the-system)) |
| [Command.c](../../../runtime/Command.c) | what a run of the server adds for the programs that a program starts: where their output goes, and the end of those that a test leaves behind ([below](#the-programs-that-a-program-starts)) |
| [Task.c](../../../runtime/Task.c) | the tasks of a run: the line, the switch, the stacks, and the functions of the language for them ([tasks.md](tasks.md)) |
| [TestRun.c](../../../runtime/TestRun.c) | `giulia run-tests`: runs each test in a copy of the process, gives the fault of a stopped test as data: its kind, two numbers, a text and the calls that waited, and the rows that each test added to the table of selections |
| [LateCode.c](../../../runtime/LateCode.c) | the memory that the tests and the compile processes share, for the functions whose machine code comes at their first call ([above](#the-late-code-of-a-test)) |
| [Output.c](../../../runtime/Output.c) | keeps the first 5,050 and the last 4,950 bytes of what a program prints, for the answers of `evaluate` and `explain` |
| [File.h](../../../runtime/File.h) | the numbers of the functions of `call_system`, and what a test and each other run have in common |
| [TestFolder.c](../../../runtime/TestFolder.c) | `call_system` in a run with the clock of a test: the folder of the test, the paths in it, and the values that `stat` gives there |
| [Input.c](../../../runtime/Input.c) | the questions of a test about files of the machine, their answers, and the key of each answer |
| [Hash.c](../../../runtime/Hash.c) | BLAKE2b, the hash of the answers |
| [FunctionRun.c](../../../runtime/FunctionRun.c) | `giulia run-functions`: runs functions that get a text and give a text, for the tests of the compiler |
| [TracedRun.c](../../../runtime/TracedRun.c), [TracedRun.h](../../../runtime/TracedRun.h), [Comparison.c](../../../runtime/Comparison.c) | `giulia compare-test-runs`: runs a test in two programs side by side, and finds the first call that gives something else |
| [ProgramRun.c](../../../runtime/ProgramRun.c) | runs a program, and takes its edits between two steps |
| [InstanceRun.c](../../../runtime/InstanceRun.c) | `giulia run-instance`: an instance; `giulia_send_question` and `giulia_read_answer`, which the tools of an agent call to ask the server, and the word that keeps or drops the edit of a request |
| [FloatText.c](../../../runtime/FloatText.c) | the shortest text of a float that reads back as the same float, as `show` and `string` of Julia write it; the first 64 bits of a power of five |
| [DigitText.h](../../../runtime/DigitText.h) | the decimal digits of a whole number, for the text of a number in `Machine.c` and for the digits of a float |
| [NumberText.c](../../../runtime/NumberText.c) | reads the number in a text, for `parse` and `tryparse`, and makes the messages of the exceptions of Julia |
| [FloatArithmetic.c](../../../runtime/FloatArithmetic.c) | `^` of floats and of whole numbers as Julia computes it, and an exact `fma` and remainder, so that the run process needs no `libm` |
| [ShownValue.h](../../../runtime/ShownValue.h) | a part of `Machine.c`: what the print in the language asks about a value of an open type, and the names in a text ([The print of a value](../compiler/machine-code.md#the-print-of-a-value)) |
| [TypeQuestion.h](../../../runtime/TypeQuestion.h) | a part of `Machine.c`: the answers to the questions about a type that only the run knows, the names of types and functions as symbols, and the arrays of `subtypes` and `list_argument_types` ([A question about a type](../compiler/machine-code.md#a-question-about-a-type)) |
| [MethodQuestion.h](../../../runtime/MethodQuestion.h) | a part of `Machine.c`: the answers to `applicable`, to a `hasmethod` about a function value and to `which`, from the blocks `asks typeof(f)` and `signature f(Any)` |
| [JoinedType.h](../../../runtime/JoinedType.h) | a part of `Machine.c`: the nearest type above two types that only the run knows, as `typejoin` of Julia |
| [PromotedType.h](../../../runtime/PromotedType.h) | a part of `Machine.c`: the type of the elements of `[a, b]` for values whose types only the run knows, as `promote_type` of Julia, and that of a list from a rule, as `promote_typejoin` |
| [Print.c](../../../runtime/Print.c), [Printable.h](../../../runtime/Printable.h) | prints the value of a request, and the value that ends a run in `giulia`, as `repr` of Julia does, from the descriptions in the program table and the names of the types beside it, with the characters that `isprint` of Julia accepts; `write_character_text` writes a character as `show` of Julia does, and `make_symbol_text` a symbol; `is_space` says what `isspace` of Julia says |
| [SymbolText.h](../../../runtime/SymbolText.h) | the classes of the characters in a name and in an operator, and the operators with a sign of ASCII, from the parser of Julia, for the print of a symbol |
| [Server.c](../../../runtime/Server.c) | `giulia start`: loads the code of the server in the language from the store or from a seed, and runs it |
| [Executable.c](../../../runtime/Executable.c) | finds a program behind the end of its own file, and runs it with the arguments of the command line |
| [ExecutableMain.c](../../../runtime/ExecutableMain.c), [ExecutableBytes.S](../../../runtime/ExecutableBytes.S) | the start of the small run process, and its bytes inside `giulia` |

## Limits of today

- The program runs on Linux with an x86-64 processor only.
- Two requests that test the same new program at the same time both run its tests.
- A program that runs shows its state only as text, and it has no input.
- A program that runs does not see that the file of a C library changed.
- LLVM can make a loop of a recursion without end, such as `go_deep(depth) = go_deep(depth + 1) + 1`. The run then has no end, and stock Julia gives
  `StackOverflowError`.
- A request to an instance has at most 1 GB, its arguments and its result have at most 1 GB each, and it names at most 2^24 slots.
