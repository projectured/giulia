# The library gets the functions that it lacks

Status on 2026-12-27: **the first table is built on the local branch `library-gaps`, without three rows. It is not landed.** The owner said yes to about 275 lines of the first table on a branch. The land is a question of its own, and so is the second table.
The counts of the methods come from `main` 66db71d8d, and the branch stands on 444945075.

- **What is built:** 331 lines more in `library/library`, with the comments and the empty lines: 359 new lines and 28 removed ones. Each function has a comparison with stock Julia in the tests.
- **What it costs:** one load of the whole library into a new store needs 11,871 million instructions, and 11,387 million with the library of `main` 444945075: 4.2 % more. The median time of 3 loads is 1.12 s against 1.09 s.
  A first small function on a branch of the library needs 978 million instructions against 969 million. The exact measure has no row that loads the library, so a script counted these numbers one time. No row of the exact measure is worse than its record beyond its step.
- **What is not built:** `range(first, last; length)`, because it needs about 120 lines more, which is above what the owner agreed to; `IOBuffer(text)`; and `atexit(action)`.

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

This is 33 methods and one constant. `main` has the functions for 8 of them. The branch has the functions for 16 more and for the constant. The program did not run with them yet, and a method can need more than one row.

- **The reader refuses each own method of `write` that takes `IO` and only values of the language,** so that a call with only types of the language keeps its meaning. So the library can give `write` of a character and of several values only to its own streams.
  `write(buffer, Int32(4))` and `write(buffer, first, second)` for an `IOBuffer` need a change of the compiler or a form of the converter. `_append_meaning_records!` waits for one of them. It is the method of the row `write(buffer, bytes)`.
- **At the end of a stream, `read(stream, Int32)` takes no byte,** as in Julia: the bytes that are too few stay there for the next read.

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
| 11 | `ismissing`, `minmax`, `isvalid(character)`, `mapreduce`, `axes`, `prepend!`, `argmax(items)`, `symdiff` of two lists, `titlecase(text)`, `similar`, `trailing_zeros`, `count_ones`, `sincosd`, `iscntrl`, `extrema`, `findfirst`, `findlast` and `unique` of a tuple | 36 | 150 |
| 12 | `escape_raw_string(io, text)` | 0 | 5 |
| 13 | `abs` of `Bool` and `UInt8`, and `*` of two texts; found by the session "Giulia plain tuples", and not in the 127 calls of the probe | not counted | 15 |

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

## Outside of this list

- **Packages of Julia:** `Dates`, `TOML`, `Serialization`, the logs, and the reader JuliaSyntax. Each one is a question of its own.
- **Questions about the methods and the modules of the program,** `Expr`, `eval`, `MIME` and the documentation of a name.
- **The language:** a call of a value with keywords, `values...` in `push!`, a list from a rule, matrices, `enumerate(items)` and `zip(a, b)` as values, and the types `Int64`, `UInt`, `Int128`, `UInt128` and `Float16`.
- **A tuple with open parts in an array,** such as `Tuple{Any,Any}` in a `Vector{Tuple{Float64,Float64}}`, stops 5 methods of the graph. It belongs to the change of a value at its place, not to the library.
