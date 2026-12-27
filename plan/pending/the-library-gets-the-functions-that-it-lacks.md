# The library gets the functions that it lacks

Status on 2026-12-27: **a list for a decision of the owner. Nothing here is approved or built.** The numbers come from `main` 66db71d8d.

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
| `read(io, count)`, `read(io, Int32)` and `skip(io, count)` for an `io` of an open type | 3 | no | 40 | the only method for a type has the result `String` for each type, so the sizes of a GIF and a JPEG and the records of the search get the type `String` |
| `IOBuffer(text)` | 3 | no | not known | the checker refuses the form, so a method of the library alone is not enough |
| `addenv` with pairs or a dictionary | 2 | yes | 0 | not tried again with the program |
| `nonmissingtype(type)` | 2 | no | 5 | |
| `escape_string(text)` | 1 | no | 25 | |
| `eachindex(text)` | 1 | no | 9 | tried as a method of the library: two tests pass, also with a hidden type |
| `first:last` of two `Int32` | 1 | no | 30 | the range also needs its own `getindex` and `iterate`; a try with `:` alone ran without an end |
| `range(first, last; length)` of two `Float64` | 1 | no | 30 | the exact numbers of Julia need a sum of two parts |
| `round(x; digits)` | 1 | no | 15 | |
| `write(io, first, others...)` | 1 | no | 8 | |
| `write(io, bytes)` for a list of the program | 1 | no | 8 | |
| `isvalid(Char, number)` of a `UInt32` | 1 | no | 3 | |
| `startswith(start)` with one value | 1 | no | 3 | it gives a function; `endswith` and `contains` have the same form |
| `contains(text, part)` as a value | a constant | no | 4 | the converter writes `occursin` for a call |
| `isprint(character)` | 1 | no | 10 | it needs the kinds of the characters |
| `tempname(folder; cleanup)` | 1 | no | 3 | |
| `strerror(number)` | 1 | no | 4 | |
| `expanduser(path)` | 1 | no | 10 | |
| `getkey(table, key, default)` | 1 | no | 8 | the program writes its own method of it |
| `isoperator(name)`, `operator_precedence(name)` | 2 | no | 60 | a table of the operators of Julia |
| `atexit(action)` | 1 | no | not known | the run process must call the action at its end |

This is 33 methods and one constant. `main` has the functions for 8 of them, and 25 wait. About 275 lines of the library are for 21 of these 25 and for the constant. The other 4 wait for `IOBuffer(text)` and `atexit`.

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

## Outside of this list

- **Packages of Julia:** `Dates`, `TOML`, `Serialization`, the logs, and the reader JuliaSyntax. Each one is a question of its own.
- **Questions about the methods and the modules of the program,** `Expr`, `eval`, `MIME` and the documentation of a name.
- **The language:** a call of a value with keywords, `values...` in `push!`, a list from a rule, matrices, `enumerate(items)` and `zip(a, b)` as values, and the types `Int64`, `UInt`, `Int128`, `UInt128` and `Float16`.
- **A tuple with open parts in an array,** such as `Tuple{Any,Any}` in a `Vector{Tuple{Float64,Float64}}`, stops 5 methods of the graph. It belongs to the change of a value at its place, not to the library.
