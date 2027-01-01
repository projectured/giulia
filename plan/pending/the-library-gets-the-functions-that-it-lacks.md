# The library gets the functions that it lacks

Status on 2026-12-28: **the first table is on `main` since f18521cf3, without three rows.** The owner said yes to about 275 lines of it, and to the land after the count of 331 lines.
The own dictionaries and sets (faults 257 and 260) are built on the local branch `own-dictionary`. Their land is a question of its own, and so are the second table and [the calls that the editor still lacks](#what-the-editor-still-lacks).
The counts of the methods come from `main` 66db71d8d.

- **What is built:** 331 lines more in `library/library`, with the comments and the empty lines: 359 new lines and 28 removed ones. Each function has a comparison with stock Julia in the tests.
- **What it costs:** one load of the whole library into a new store needs 11,871 million instructions, and 11,387 million with the library of `main` 444945075: 4.2 % more. The median time of 3 loads is 1.12 s against 1.09 s.
  A first small function on a branch of the library needs 978 million instructions against 969 million. The exact measure has no row that loads the library, so a script counted these numbers one time. No row of the exact measure is worse than its record beyond its step.
- **What is not built:** `IOBuffer(text)`. `atexit(action)` is a part of step 11 of [the plan of the language](the-language-takes-more-code-of-julia-as-it-is.md).

The program `projectured` calls functions of Julia that the library of Giulia does not have. This list names them, and says how many methods of the program each one stops.

- **How the stops were counted.** The session "Giulia projectured" gave the whole program to Giulia on 2026-12-27 (trial 4). The program had 26,772 methods, and Giulia accepted 26,510. The compiler was 804b17cf3 and the library was 408321fd8.
  Giulia names only the first error of most methods, so a method can need more than one row of the tables.
- **How the calls were tested.** [missing-library-functions.jl](../../probe/missing-library-functions.jl) gives 127 calls to Giulia beside the whole library and compares the values with stock Julia: 60 are equal, 62 are missing, 3 are refused by the
  reader, and 2 print a dictionary in another order. The probe runs again in about 20 seconds after the first build.
- **The lines are estimates of the assistant,** without the tests.

## The functions that stop a method

| Function | Methods | On `main` | Lines | Remark |
| --- | --- | --- | --- | --- |
| `split`, `findall` and `s"..."` with a regular expression | 6 | yes | 0 | not tried again with the program |
| `read(io, count)`, `read(io, Int32)`, `read(io, UInt8)` and `skip(io, count)` for an `io` of an open type | 3 | built | 65 | the only method for a type had the result `String` for each type, so the sizes of a GIF and a JPEG and the records of the search got the type `String` (fault 242) |
| `IOBuffer(text)` | 3 | no | not known | the checker refuses the form, so a method of the library alone is not enough |
| `addenv` with pairs or a dictionary | 2 | yes | 0 | not tried again with the program |
| `nonmissingtype(type)` | 2 | no | 0 | it is on the branch `missing-and-empty-union` |
| `escape_string(text)` | 1 | built | 20 | |
| `eachindex(text)` | 1 | built | 40 | |
| `first:last` of two `Int32` | 1 | built | 38 | the range has its own `length`, `getindex` and `iterate` |
| `range(first, last; length)` of two `Float64` | 1 | no | 120 | the exact numbers of Julia need a sum of two parts and an own type of range. The first estimate of 30 lines was wrong |
| `round(x; sigdigits = 6)` | 1 | no | not known | `round(x; digits)` is a part of the language, and `sigdigits` is not, so this is a change of the compiler |
| `write(stream, first, others...)` | 1 | built | 18 | only for a stream of the library. See below |
| `write(buffer, bytes)` for a list of the program | 1 | no | 0 | `write(buffer, collect(bytes))` works, so the converter can write it |
| `isvalid(Char, number)` of a `UInt32` | 1 | built | 4 | |
| `startswith(start)` with one value | 1 | built | 8 | it gives a function; `endswith` and `contains` have the same form |
| `contains(text, part)` as a value | a constant | built | 8 | the converter writes `occursin` for a call |
| `isprint(character)` | 1 | built | 5 | `repr` of a character knows it already |
| `tempname(folder; cleanup)` | 1 | built | 1 | |
| `strerror(number)` | 1 | built | 9 | |
| `expanduser(path)` | 1 | built | 45 | it shares the search for a user with `username()` |
| `getkey(table, key, default)` | 1 | built | 9 | the program writes its own method of it |
| `isoperator(name)`, `operator_precedence(name)` | 2 | built | 82 | `repr` of a symbol knows the operators already, and the classes need a table |
| `atexit(action)` | 1 | no | not known | the run process must call the action at its end |

This is 33 methods and one constant. `main` has the functions for 24 of them and for the constant. A method can need more than one row.

- **The reader refuses each own method of `write` that takes `IO` and only values of the language,** so that a call with only types of the language keeps its meaning. So the library can give `write` of a character and of several values only to its own streams.
  `write(buffer, Int32(4))` and `write(buffer, first, second)` for an `IOBuffer` need a change of the compiler or a form of the converter. `_append_meaning_records!` waits for one of them. It is the method of the row `write(buffer, bytes)`.
- **At the end of a stream, `read(stream, Int32)` takes no byte,** as in Julia: the bytes that are too few stay there for the next read.

## What the editor still lacks

The sessions "Giulia projectured" and "Giulia converter 2" sent these rows on 2026-12-27 and 2026-12-28, from the trials of the program and of its tests. None of them is built, and none has an estimate of its lines.

| Call | Where the editor needs it |
| --- | --- |
| `text ^ count` with an open text | a person who saves an `.rst` file ends the program |
| `nonmissingtype(type)` with a type that only the run knows | the pages "Open files" and "Workflows"; the branch `missing-and-empty-union` has the function |
| `applicable(action, value)` with an open function ([the design](#applicable-hasmethod-and-which-of-a-function-value)) | the page "Tasks" |
| `Matrix{T}(undef, 0, 0)`, `Array`, `CartesianIndices` | "Cell matrix"; the design of the matrices has them |
| `Dates` | a chart with an axis of time |
| `skip(io, count)` for an `IOBuffer` or an open `IO` | the size of a GIF or a JPEG |
| `Base.Fix1` and `Base.Fix2` as types with the fields `f` and `x` | the text of a filter |
| `atexit(action)` | the end of a program in a terminal |
| `isassigned(items, place)` of a view, a matrix and an own list; the library has it only for `Vector{T}` | the walk over a document; 6 test sets of the window stopped there, and the converter has a support function for it |
| the lines `@debug`, `@info`, `@warn` and `@error` as macros; [the log](#the-log) has the function that each one calls | the message log of the editor |

## `applicable`, `hasmethod` and `which` of a function value

Status on 2026-12-31: **written, and its tests are green, on the local branch `questions-green-2`** (17157afa6), for the fourth join of the branches of the language. The coordinator ordered the three functions for the conversion of the editor. It needs a new seed.
[Decision 361](../../documentation/design/architecture-decisions.md#361-a-question-about-the-methods-of-a-function-takes-each-function-that-is-a-value) says how it works.

- **The problem.** `hasmethod(f, Tuple{T...})` works only when the text names `f`, and it gives only `true` or `false`. Five texts of the editor need more:

  | Text | What it needs |
  | --- | --- |
  | `applicable(action, editor)` in `_make_action_button` and in the operation of a button | `action` is a value: a closure, a function or a struct with a call |
  | `which(apply_settings!, Tuple{typeof(target), typeof(group)}).sig != Tuple{typeof(apply_settings!), Any, SettingsGroup}` | the signature of the method that wins, and a signature in the text as a value |
  | `which(make_insertion_document, Tuple{Type{T}}).sig != (Tuple{typeof(make_insertion_document), Type{T}} where {T})` | the same with a `where` |
  | `hasmethod(T, Tuple{}, names)` in `make_pred_document` | `T` is a type that only the run knows, and `names` are the names of keywords |

- **The block `asks typeof(f)`** has an entry for each count of values that a method of `f` takes, and each entry names the slot `has f(Any, …)` that `hasmethod` has already. Its number stands behind the list of the calls in the description of
  a function, of a closure and of a struct with a call. The constructors of a type have the block `asks type Label`, and its number stands in the block `calls Label`.
- **The block enters a program only with a question.** A code that asks a function value names a fourth mark, `calls of questions`, beside the three marks of the calls of types. So a program without such a question keeps its size.
- **A signature is a value.** `Tuple{typeof(make),Type{Label}}` is a type of its own that stands only as a value. A type parameter at one place gives the same type as its limit: `Tuple{typeof(make),Type}` for `make(::Type{T}) where {T}`.
- **A `where` stands behind a type** when each type parameter stands one time and directly in the braces: `Tuple{typeof(make),Type{T}} where {T}` is `Tuple{typeof(make),Type}`, and `Vector{T} where {T<:Item}` is `Vector{<:Item}`.
  The third row of the table needs it. A parameter at two places, or deeper in the braces, is an error.
- **`which` gives a `Method`,** a struct of the library with the field `sig`, which can not change. So two values of the same method are `===`. `Sys.which(name)` is the method `Base.which(name)` of the same function.
- **`applicable` asks with the values and `hasmethod` with the types,** as in Julia: a value `Label` counts as `Type{Label}` in `applicable`, and `typeof(Label)` is `DataType` in `hasmethod`.
- **`hasmethod(f, types, names)`** gives `true` when the method that wins has each name as a keyword or has `keywords...`, as in Julia.
- **What stays open:**
  - A `which` of a type, of a method of the language itself, of a method with a `Val{:dark}`, and of one with a type parameter at two places.
  - `applicable(getindex, document, position)`: `getindex` is no value in the language.
  - `typeintersect(a, b)`. Both functions of the editor that call it need other things first: `_is_part_taken` needs `methods(f)`, and `_compute_subtypes` needs the names of all modules. So no work on it starts before these.
- *Done when* random methods and questions give the answers of stock Julia, for each of the four kinds of function values, in a server and in an executable.

## `range` and `Fix1`

Step 4 of the plan of the smaller converter, on the local branch `range-and-fix` above `own-dictionary`: 55 lines of the library, no change of the compiler and no seed.

- **`range` of whole numbers** with a stop, a step or a length, as in Julia. **`range(start, stop; length)` is not one of them:** Julia gives numbers of the type `Float64` for it, also for `range(1, 10; length = 4)`.
- **ProjecturEd has one `range` with a length,** in the chart of a function, and it is one of `Float64`. So this step helps no method of the program.
- **`Fix1(f, x)`,** beside `Fix2`, which the library had. `_get_comparison` of the arrangement asks `comparison isa Base.Fix1` and reads `f` and `x`.
- **What can go away in the converter:** its form for `Base.Fix1` and `Base.Fix2`, when it writes the names without the module.
- **The cost:** the load of the library needs 12,852 million instructions, where the commit before needs 12,817 million, so 0.3 % more. An edit of a program needs the same as before.

## `append!` and `prepend!` of each collection

Built on the local branch `own-append-and-float-ranges` above `main` 8e6fa6edb: 58 lines of the library, no change of the compiler and no seed. The user agreed to the build on 2026-12-28.

- **The gap:** `append!(items, others)` took only an `AbstractVector` or a tuple. ProjecturEd adds the items of its own list type, a `CellVector` with an own `iterate`. This gap stopped 18 parts of the tests of the program.
- **What is there now:** `append!` and `prepend!` take each value that a `for` loop takes, also more than one of them, and `pushfirst!` takes more than one item. The value and the array after the call are those of Julia, also after an item that does not fit.
- **`push!(items, a, b)` is not built.** A method of the library `push!(items, first, second, rest...)` gives an error, because `push!` of an array belongs to the language. No call of the editor is known that needs it.

## Ranges of `Float64`

Built on the local branch `own-append-and-float-ranges`, one commit after `append!`: 623 lines of the library, almost all in the new group `floatrange.gl`, no change of the compiler and no seed. The user agreed to the build on 2026-12-28.

- **Where ProjecturEd needs it:** the chart of a function calls `range(first, last; length)`, and three settings hold `start:step:stop`. The missing function stopped 10 parts of the tests of the program.
- **What is there now:** `first:step:last` and `first:last` with a `Float64` as the first value or as the step, and each form of `range` with the types `Int` and `Float64`, as a `StepRangeLen` with the names, the fields and the prints of Julia. `sum`, `in`, `==`, `reverse` and a part of the range came with
  them.
- **The way** (the choice of the session "Giulia coordinator" from three ways): the numbers with twice the precision of Julia, `TwicePrecision`, so that each item has the bits of Julia. The two shorter ways, `first + place * step` and a `Vector` with
  the items, give other bits or another type, so a program that prints or compares an item gets another answer.
- **Whole numbers with 128 bits** are functions of the group and no public type. `range(1, 10; length = 4)` needs them for the exact quotient.
- **The time:** a loop needs 13 ns for an item where Julia needs 3 ns, because the call of the item does not come into the loop.
- **The comparison:** 26,647 ranges, with random and with hard numbers, had the bits of stock Julia in two runs. The test in the repository has 7,512 of them, because it must stay inside the limit of a file.
- **One difference to Julia: `1:2.5` and `1:2:7.5` have no method,** so a program writes `1.0:2.5`. The first form had them. The session "Giulia projectured" then tried the branch with the editor: `1:count` with a `count` of an open type had an open type
  too, `list[place]` in such a loop lost its type, and 10 functions of the editor stopped. Now the editor keeps these types. The choice is that of the coordinator, and the user decides it with the land.
- **A method that only throws "write `1.0:2.5`" is no way out.** It keeps the types, but each program with a loop over `1:count` then gets the code for the text of an exception: 372,955 bytes in place of 354,715. Without it, the size is that of `main`. With
  known types, the edit has the error of `for` or "there is no method :(Int, Float64)". In the run, the reason is "Giulia has no range from `Int64` to `Float64` yet, and Julia has one". The next change of the compiler can say `1.0:2.5` in the two texts, in
  `Checker.gl` and in `OpenOperation.h`.
- **`1:step:9` with a `step` of an open type** had the type `StepRange{Int,Int}`, and now it has an open type, because `1:0.5:9` is a range of `Float64`.
- **An executable gets the code of these ranges only when it makes one.** The first form did not keep this: `reverse` of a range and a part of a range used the sign `:` in code for all types, and an open `:` reaches each method of it. So each
  program that prints an open value and has some range got 40 to 48 kB more. Both functions make a `StepRange` directly now, and `LibraryFunctionTest` looks into the file.
- **What stays for a program with open calls:** the names and the types of the new methods, because an open `==`, `length` or `show` compares with each of them. A program that calls `split`, `sort`, `println` and `items[2:end]` has 784,923 bytes, where it had
  776,347 bytes: 1.1 % more. `counts[key]` of a dictionary and `println` with seven values have open calls too, so a small program with them gets 0.8 % more.
- **A program with exact types only does not change:** the same 98 functions, the same instructions and the same 376,539 bytes. 136 of its bytes are other numbers of types and of definitions, because the store has more of them before the program.
  With `append!` and `prepend!` alone, both programs are equal byte by byte.
- **The cost of the load:** the load of the whole library into a new store needs 12,580 million instructions. `main` needs 11,693 million, and `append!` with `prepend!` 11,721 million. So the ranges cost 7.3 %. The median time of three loads is
  1.0 to 1.2 s for each of the three.
- **The cost of an edit:** the first small function after the load needs 752 million instructions, where `main` needs 711 million, so 5.8 % more. Each later edit costs the same: 24.9 million against 24.8 million, and 34.1 million against 33.9 million
  for a function with `1:4`.

## The log

Built: the group `log.gl` of the library with 431 lines, without a change of the compiler. The user agreed to the build, to its cost and to its land on 2026-12-28.

- **The gap:** ProjecturEd has 125 lines such as `@warn`, and its converter leaves them out. So the message log of the editor stays empty in Giulia, and about 24 sets of its tests stop at `with_logger`, `global_logger` or `@test_logs`.
- [x] The levels, `ConsoleLogger`, `SimpleLogger`, `NullLogger`, and the four functions that a logger of a program extends, with the names and the meaning of `Base.CoreLogging`.
- [x] `global_logger`, `with_logger` and `current_logger`.
- [x] `log_message`, the function that a line of the log calls.
- [x] The comparison with stock Julia: [LogTest.jl](../../test/LogTest.jl), with the logger of ProjecturEd (`MessageLogCapture.jl`) as one of its programs.
- [ ] The macros `@debug`, `@info`, `@warn` and `@error`, after the macros run (below).

**The global value.** Julia keeps the global logger in a variable of the process. Giulia has no such variable, and [decision 48](../../documentation/design/architecture-decisions.md#48-scoped-values-and-no-other-global-state) allows only scoped values. So the library has one
scoped value, `LOG_PLACE`, and the start of a program gives it an object that `global_logger` changes: `with(LOG_PLACE => make_log_place()) do … end`. `with_logger` uses the same scoped value, so a second one is not necessary
([decision 295](../../documentation/design/architecture-decisions.md#295-the-log-has-one-scoped-value-which-the-start-of-a-program-gives)). The user agreed to this line on 2026-12-28.

- **What follows:** a test starts with its own place, so it can not change the logger of another test. In Julia, a second test sees what the first one left.
- **What differs from Julia:** this one line at the start. Without it, a program writes its lines as in Julia, but `global_logger(logger)` and a line with `maxlog` throw an error that names the line to write.
- **Not chosen:** a scoped value whose first value each run computes for itself, as `const LOG_PLACE = ScopedValue(make_log_place())` in Julia. A program would then need no line at its start. It is a change of the language, because
  each program could keep state in this way.

**The call of a line.** `log_message(level, module, group, name, file, line) do … end` takes the message and the values from its block. The function asks the logger first, so a line that nobody reads computes nothing. An exception in the block becomes a line of the log.

- **With the macros, `@warn "text" value` can become this call.** The macros of the compiler can not do it yet, for two reasons: no macro runs, and the parser refuses a macro with the name `@warn`, `@info`, `@error` or `@debug`, because Julia has them. The macro
  needs three things: the rest of its arguments with their names, the file and the line of its call, and a name for each call that stays the same after an edit of another function.
  Its text is then `:(log_message(() -> ($message, (; $(values...))), Warn, $module, $group, $name, $file, $line))`.

**The cost.**

- **A program without a line of the log:** a program with exact types has the same size and the same functions. 8 to 63 of its 349,787 bytes are other numbers of types and of definitions. A program that prints a value of an open type has 256 bytes more, 418,587 in
  place of 418,331: the name and the type of the own `show` of a `LogLevel`, as for each own `show` of the library. `string(level)` needs this `show`.
- **A program with a line** has 728,859 bytes in place of 354,971, because the print of any value, a dictionary with keys of any type and the streams come into it. Each further line adds about 1.5 kB and 11 ms to a build.
- **A line that nobody reads** takes 51 to 65 ns, and in stock Julia 70 to 79 ns, on the same machine at the same time.
- **The load of the whole library** into a new store needs 13,189 million instructions, where the commit before needs 12,584 million: 4.8 % more. The first edit of a program needs 771 million in place of 753 million, 2.4 % more, and a later edit 25.1 million in
  place of 24.9 million.

**The trial with the editor** (the session "Giulia converter 2", 2026-12-28): the 16 sets of the platform tests that the log held back pass, and no set of the platform stops at the log. Of 28 sets that use the log, 26 pass. The two others belong to the kernel and stop at
`Base.loaded_modules` and at `eval`. The text of `log.gl` was a part of the program there, and not a part of the library.

- **What differs in the text:** a list, a dictionary, a set, a `Char` and a function have the print of `show`. Julia writes them as its REPL does, and this print depends on the free lines of the terminal: `a = 2-element Vector{Int64}: [1, 2]`. It needs `show(io, MIME("text/plain"), value)`, which is not in the language.
- **Not built, because ProjecturEd does not need it in the program:** `disable_logging`, the keyword `meta_formatter` and the variable `JULIA_DEBUG`.

## Own dictionaries and own sets

ProjecturEd has `ImmutableTable <: AbstractDict` and `ImmutableSet <: AbstractSet`. The library had a struct for the keys and one for the values of each `AbstractDict`, but their functions read the lists of a `Dict`.

- **Fault 260:** `==`, `isequal` and `hash` of an own dictionary or of an own set gave a wrong value without an error, because no method took them and the call compared the two structs. Now they compare the entries, as in Julia.
- **Fault 257:** `keys`, `values`, `pairs`, `collect`, `haskey`, `in`, `filter` and an index had no method or stopped. Now they use only the `iterate`, `length` and `get` of the program. `first` and `last` of a pair came with them, because a test of ProjecturEd calls `last(entry)`.
- **The keys of an own dictionary are an `IndexedSet`,** as those of a `Dict`. The functions of the sets read a list and an index, so for an own dictionary these come from a new set at each call. A function reads them one time before its loop.
- **What stays missing** stands in [the library](../../documentation/package/library/library.md#the-dictionaries): `merge`, `copy`, `intersect` with an own set, and `first`, `sum`, `maximum`, `any`, `all` of keys and values, also of a `Dict`. The checker refuses them, so no value is wrong. No method of the
  editor is known that needs one of them.

## Functions that stop no method

The converter writes its own functions for most of these calls, so the program does not wait for them. They help other programs, and each one makes the text of the converter shorter. "Calls" counts the calls by name in the sources of the editor. A name does
not show the types, so a number with a star is an upper limit.

| Entry | Functions | Calls | Lines |
| --- | --- | --- | --- |
| 2 | `map(f, list)` with one or more lists | 55* | 40 |
| 3 | `max` and `min` of Int32, UInt8, Float32, Char, String, of mixed types, and of 4 values; `maximum(codeunits(text))` waits for it | 1,139* | 30 |
| 4 | `get(items, key, default)` for a tuple with names, a list and a tuple | 732* | 20 |
| 5 | `collect(Type, items)`, and `collect` of a tuple | 83, and a part of 432* | 25 |
| 6 | `first`, `only`, `sum`, `maximum` and `collect` of a dictionary, its keys, its values, a set, `take`, `drop` and `flatten` | 6 or more | 60 |
| 7 | `clamp` with mixed types | 191* | 10 |
| 8 | `typemax` and `typemin` of the other number types, `Bool` and `Char`, and of a value; `floatmax`, `floatmin` and `eps` of Float32; `floor` and `ceil` to Int32 | 17 | 60 |
| 9 | `items[places] = values` | not known | 25 |
| 11 | `ismissing`, `minmax`, `isvalid(character)`, `mapreduce`, `axes`, `argmax(items)`, `symdiff` of two lists, `titlecase(text)`, `similar`, `trailing_zeros`, `count_ones`, `sincosd`, `iscntrl`, `extrema`, `findfirst`, `findlast` and `unique` of a tuple | 36 | 150 |
| 12 | `escape_raw_string(io, text)` | 0 | 5 |
| 13 | `abs` of `Bool` and `UInt8`, and `*` of two texts; found by the session "Giulia plain tuples", and not in the 127 calls of the probe | not counted | 15 |

- **Entry 11, `similar`:** built on the branch `similar-in-the-library` on 2027-01-01, in the file `library/similar.gl`, because the package OrderedCollections calls it. A view of a view, and a view of an own array type, give a result that the compiler knows only as `AbstractArray{T}`: such a method calls itself again, so its result type must be written.
- **Three functions that the package SHA calls,** built on the same branch: `copyto!` with two places and a count, and `map!` with one or two arrays, in the file `library/copying.gl`, and one method of `zeros` for each type with a `zero` in place of four.
- **Entry 13:** `*` of two texts is built on the branch `bytes-and-buffers` since 2026-12-28, as nine methods of the library for a text, a part of a text and a `Char`. No method for `*` of two texts was in the language, also not for exact types. `abs` waits.
- **Entry 1,** `Sys.username()`, is built on the local branch `user-name`. No method of the program calls it.
- **Entry 9 needs no change of the compiler.** This method takes a range and a list of places. Nine tests with exact, open and hidden types pass, and the whole library has no error. It needs the repair of fault 235, or each open write of an element is an
  error. Julia also checks that both sides have the same length, and it copies the values first when both sides share their memory. The 25 lines contain this.

  ```julia
  function Base.setindex!(items::Vector{T}, values::V, places::P)::Vector{T} where {T, V<:AbstractVector, P<:AbstractVector{Int}}
  ```

- **Entry 10,** `convert`, belongs to the branch `own-convert`, which gives the values of Julia for the calls of the probe. What stays open there is in its text of language.md.
- **`vcat(Pair{Int,Any}[1 => 2], [3 => 4])`** needs the change of a pair at a place, so it belongs to `own-convert` too.

## Bytes and buffers

Step 5 of the plan of the smaller converter, on the local branch `bytes-and-buffers`. It changes the compiler, the run process and the library, so its land needs a new seed.
[Decision 286](../../documentation/design/architecture-decisions.md#286-stringbytes-empties-the-array-and-an-iobuffer-knows-the-place-of-its-next-byte) has the reasons.

- [x] **`String(bytes)`** gives the text and empties the array, also for a value of an open type.
- [x] **`IOBuffer(text)` and `IOBuffer(bytes)`** with the reads of an open file. ProjecturEd has three such calls, each one `eachline(IOBuffer(text))` with a value of an open type.
- [x] **`write` of a character, a symbol, a number, a `Bool`, an array of numbers and several values** into each `IO`.
- [x] **`round(x; sigdigits)`** and **`parse(Bool, text)`** with `tryparse`.
- [x] **Found on the way:** the library printed an `EOFError` as `EOFError()`, and Julia prints `EOFError: read end of file`.
- [x] **`isuppercase` and `islowercase` of an ASCII character** compare it with two letters and search no table. A program that asks this for each character of a text needed 92 ms, and needs 17 ms now
  (stock Julia 14 ms). "Giulia converter 2" found the slow test, `test_letter_match` of ProjecturEd.
- [ ] **The new seed.** It comes after the merge of `main` before the land. `CloneTest` starts a clone with the old seed, but it needs 110 % of its instructions.
- **What can go away in the converter:** its form `:emptied_list` with `take_text!` for `String(bytes)`, and its forms for a `write` of another value and for a buffer of a text.

## Small functions of `Base`

On the local branch `small-functions` above `main` 5e06518f8: 267 new lines of the library, no change of the compiler and no seed. A list of the names that packages of Julia use and the library
lacks, with the number of methods that wait for each name, gave the order. These functions need no new form of the language.

- [x] **`zero`** for each type of numbers, and **`one`**, **`float`**, **`bswap`** and **`fld1`**. `ismalformed` of a character.
- [x] **`mapreduce`**, and the value of Julia for a list without items in `mapreduce`, `reduce`, `foldl` and `foldr`: `reduce(+, Int[])` is 0, and it threw an exception before.
- [x] **`extrema`**, **`ifelse`** and **`copymutable`**.
- [x] **`displaysize`** from the key of an `IOContext` and from the variables `LINES` and `COLUMNS`.
- [x] **The comparison with stock Julia:** 400 calls, with those of the next branch, in an instance and in an executable, also with lists without items, with own types and with the exceptions. The list below has the differences.

**What is not there:**

- **`zero` and `one` of an own type of numbers.** Julia calls its constructor. The language does not change an `Int` into an own type yet, so the run stops there. A program can write a method of `zero` for its type.
- **`mapreduce(abs, +, UInt8[])`** and its like, because `abs` has no method for a `UInt8`. `float(Number)`, `float(Real)` and `bswap` of a float throw a `MethodError`.
- **The size of a terminal.** `displaysize(stdout)` gives 24 and 80 when the variables are not set, also in a terminal.
- **`skipmissing` and `nonmissingtype`** wait for the branch with `missing`.
- **`escape_string` with an output and with its keywords, `isoverlong`, `'a' in "plan"`, `log2` and `sprint` with three values** stand on the next branch, in the section below. All together needed 1.41 % more for the load, which was too much for one branch.
- **`showable`, `HTML`, `display`, `RoundUp` and `BitSet`** need a decision, or each one is a larger part of its own.
- **`Unicode.normalize`** is built on the branch `normal-forms` ([decision 380](../../documentation/design/architecture-decisions.md#380-normalize-is-a-function-of-the-library-and-the-reader-of-giulia-does-not-use-it)): [The normal form of a text](#the-normal-form-of-a-text).

**The cost:** the load of the whole library into a new store needs 15,200 million instructions, where `main` needs 15,055 million: 0.97 % more. Of six small executables, five keep their size, and the one
with `reduce(+, items)` gets 384 bytes larger.

## The normal form of a text

78 source files of ProjecturEd reach `Unicode.normalize`. `library/normalform.gl` has `normalize` with the forms `:NFC` and `:NFD` and with the keywords of Julia.

- [x] **The tables** come from stock Julia by `test/make-character-tables.jl`: the parts of 2,081 characters, 961 pairs that are one character, and the order of the marks. They have 42,310 bytes. The Korean characters need no
  table, because a rule gives their parts.
- [x] **A text with only ASCII** comes back as it is, and the function reads no table.
- [x] **What is not there:** `:NFKC`, `:NFKD`, `compat = true` and `casefold = true` throw an `ArgumentError` that names the form. Their tables need 68 kB and 20 kB more.
- [x] **The comparison with stock Julia** (`GraphemeTest`): each character with parts, each pair, a sample of the Korean characters, 10,000 random texts with marks in a wrong order, and texts with broken UTF-8.
- **The cost:** the load of the whole library into a new store needs 20,710 M instructions in place of 20,509 M, which is 0.98 % more. An executable has a table only when its code calls `normalize`.

## `escape_string` with keywords, and four small functions

On the local branch `escape-keywords` above `small-functions`: 134 new lines of the library, no change of the compiler and no seed.

- [x] **`escape_string`** with an output, with the characters that get a `\` before them, and with the keywords `keep`, `ascii` and `fullhex`. `need_full_hex` and `escape_nul`, which Julia does not export.
- [x] **`isoverlong`** of a character, and `'a' in "plan"`.
- [x] **`log2`** of a `Float64` and of an `Int`, with the bits of Julia.
- [x] **`sprint`** with three values after its function.
- [x] **The comparison with stock Julia:** each form of the call of `escape_string` with each text of a list, as a result and into an `IOBuffer`. The list has broken UTF-8 too.

**What is not there:** `sprint` with more than three values, because the language has no call of a value with `others...` of an open count. `keep` takes a character, a text, a tuple, a list or a set, and no
other collection. `log2` of a `Float32`.

**The cost:** the load needs 15,292 million instructions, 0.60 % more than `small-functions`. Of six small executables, five keep their size. The one with `escape_string` gets 392 KB in place of 365 KB. An
open `in` for the values of `keep` cost at least 113 KB more there, so the search in a list looks only at the items that are characters.

## The folds of each value that a loop takes

On the local branch `own-iterators` above `escape-keywords`, for a program with a list of its own type that has only `iterate`. No change of the compiler and no seed.

- [x] **`any`, `all`, `count`, `minimum`, `maximum`, `extrema`, `sum`, `foldl`, `reduce` and `mapreduce`** take a set, the keys and the values of a dictionary, the parts of `eachsplit`, a range, a text, and a value of the program
  that has only a method of `iterate`. Each one has one general method beside those for a list and a tuple.
- [x] **A set, the values of a dictionary or a list without items** gives the value of Julia: `reduce(+, Set{Int}())` is 0, `reduce(*, "")` is an empty text, `sum(abs, Int[])` is 0, and `sum(())` throws an `ArgumentError`.
- [x] **`items[places]`, `collect(items)` and `asyncmap(f, items)`** take a list whose `length` has an open result type.
- [x] **`identity`** has no result type. Its general code checked the result, and this check brought the print of each exception into the executable. `sort` of a list calls `identity` for each item, so a small
  executable with `sort` has 405 KB in place of 551 KB.
- [x] **The comparison with stock Julia:** 801 calls with known and with open values, also of a number and of `nothing`, which no loop or no fold takes. The differences are in the list below.

**What is not there:** `foldr` takes a list or a tuple. A rule without items throws an `ArgumentError` in
`reduce(+, rule)`, `foldl(*, rule)` and `sum(abs, rule)`. The items of a dictionary have the order in which the program added them, so `foldl(-, keys(entries))` can differ from Julia.

**A call with a known wrong type is no error of the edit any more,** because each of these functions has a method for any value. The exact code of the call decides: `sum(person)` of a struct without `iterate`,
`maximum(nothing)`, `any(test, 5)`, `any(sizes)` and `count(sizes)` with a `Vector{Int}` get a warning. The warning names the place and says that the run stops there.

**The cost:** the load of the whole library into a new store needs 17,202 million instructions with the three branches of this plan, where `main` needs 16,882 million: 1.90 % more. A small executable with a value of a
known type keeps its size in each fold: it gets at most 0.8 % larger. An open value costs more, because each collection can come. The table has the bytes of a small executable with one call.

| Call with an open value | before | now | |
| --- | --- | --- | --- |
| `reduce(+, value)` | 440,097 | 580,257 | +31.8 % |
| `reduce(*, value)` | 446,881 | 585,441 | +31.0 % |
| `foldl(-, value)` | 434,273 | 568,225 | +30.8 % |
| `foldr(-, value)` | 434,081 | 439,201 | +1.2 % |
| `sum(value)` | 560,225 | 581,281 | +3.8 % |
| `sum(abs, value)` | 544,993 | 570,657 | +4.7 % |
| `minimum(value)`, `maximum(value)` | 546,401 | 566,305 | +3.6 % |
| `any(isodd, value)`, `all(isodd, value)` | 540,065 | 551,073 | +2.0 % |

The first three rows have the print of an exception of an unknown type, 107 KB, which each executable has one time. A `for` over an open value brings it too, because the loop of a `Channel` can throw such an exception. So
these rows cost 1 to 3.4 % in a program that has such a loop already.

## Eight functions that packages call

On the local branch `small-julia-functions` above `main` 92c80243e: 266 new lines of the library, no change of the compiler and no seed. The user said yes to the branch on 2026-12-30. The land needs a new word.
The converted packages and the tests of Giulia call these functions.

- [x] **`mktemp`**, alone, with a folder, and with a function. The system makes the file only when no other one has the name, with the permission `0o600`.
- [x] **`digits`**, also with a type before the number, with `base` and `pad`.
- [x] **`nextfloat`** and **`prevfloat`** of a `Float64` and of a `Float32`, also with a count of steps.
- [x] **`circshift`** of each list, and **`isdisjoint`** of two collections.
- [x] **`signed`** of a number and of a type, and **`isprimitivetype`**, which is a question that the library can answer with two others.
- [x] **`Iterators.product`** as a value with a loop, on the local branch `forms-next` since 2026-12-31: the loop, `length`, `size`, `first`, `last`, `eltype` and an array from a rule with an `if`, in the order of Julia.
- [ ] **The matrices of `product`.** `collect(product(a, b))` is a matrix in Julia, and an `ArgumentError` here. `[f(x, y) for (x, y) in product(a, b)]` is a matrix in Julia too, and a plain list here, which is a wrong value without an error.
  Both wait for the matrices of the library. The second one also needs a rule of the compiler, because an array from a rule asks a collection nothing about its dimensions.
- [x] **The comparison with stock Julia:** [NumberFunctionTest.jl](../../test/NumberFunctionTest.jl) runs 184 small programs with known and with open values: numbers at the limits of each type, wrong bases, `NaN`, `-0.0` and `Inf`, counts below 0 and
  at the limits of an `Int`, and pairs of collections. The random comparison `library` has `nextfloat` too. [StreamTest.jl](../../test/StreamTest.jl) has `mktemp` with a function that throws, with a folder that does not exist, and in a test.

**What is not there:**

- **`digits(T, number)` with a type `T` that only the run knows.** The run stops there, because the general code of a method can not make a list of such a type yet.
- **The end of the program does not delete the file of `mktemp()`,** as with the folder of `mktempdir()`. With a function, the file goes away after the call.
- **`isdisjoint("ab", [1])`,** because the library has no `in` of a number in a text. Julia gives `true`.
- **`ldexp` and `exp2`** are not in this job.

**The cost:** the load of the whole library into a new store needs 17,715 million instructions, where `main` needs 17,584 million: 0.75 % more. Each of twelve small executables without these functions keeps its size. The table has a small
executable with one call, beside the one that prints a number.

| Program | Bytes | |
| --- | --- | --- |
| `println(length(arguments))` | 344,545 | |
| `signed(x)`, `nextfloat(x)`, `isprimitivetype(T)` | 344,737 to 346,337 | up to +0.5 % |
| `isdisjoint(list, list)`, `isdisjoint(set, list)` | 363,361 | +5.5 % |
| `circshift(list, 1)` | 368,417 | +6.9 % |
| `digits(x)` | 434,913 | +26.2 %. An own function with a `throw` of a `DomainError` has 431,841: the print of this exception shows a value of an open type. |
| `mktemp(f)` | 465,121 | +35.0 %; `mktempdir(f)` has 450,209 |
| `digits`, `circshift` and `isdisjoint` with a value of an open type | 438,049, 541,153 and 664,545 | up to +92.9 % |

The best time of 12 rounds:

| Loop | Giulia | Julia |
| --- | --- | --- |
| `digits` of 2,000,000 numbers | 36 ms | 40 ms |
| 100,000,000 steps of `nextfloat` | 436 ms | 205 ms |
| 50 times `circshift` of 1,000,000 items | 44 ms | 38 ms |
| 20,000 times `isdisjoint` of two lists with 60 items | 14 ms | 15 ms |
| 10 times `isdisjoint` of two lists with 100,000 items, which makes a set of one | 51 ms | 20 ms |
| 5,000 files of `mktemp` | 27 ms | 34 ms |

## Outside of this list

- **Packages of Julia:** `Dates`, `TOML`, `Serialization`, the logs, and the reader JuliaSyntax. Each one is a question of its own.
- **Questions about the methods and the modules of the program,** `Expr`, `eval`, `MIME` and the documentation of a name.
- **The language:** a call of a value with keywords, `values...` in `push!`, a list from a rule, matrices, `enumerate(items)` and `zip(a, b)` as values, and the types `Int64`, `UInt`, `Int128`, `UInt128` and `Float16`.
- **A tuple with open parts in an array,** such as `Tuple{Any,Any}` in a `Vector{Tuple{Float64,Float64}}`, stops 5 methods of the graph. It belongs to the change of a value at its place, not to the library.
