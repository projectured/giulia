# A matrix is a type of the library

> **Status (2026-12-30):** step 1 is on `main` since 10d9e584c. Step 2 is in work on the local branch `matrix-of-the-library`: the owner said "yes to all" on 2026-12-30 to the build of step 2 on a branch with no land. The land and each later step need a word of
> their own. The owner approved the design on 2026-12-27. The words of the owner are "yes to all three, matrices in the library" for way A with the two additions for the speed and the limit of
> [section 5](#5-the-recommendation), and "yes to all four, matrices as in Julia" for the types, the forms and the six steps of this text. The answers are in [section 8](#8-the-questions-to-the-owner). This plan is part 4.5 of [the plan of the values](the-language-gets-the-values-of-julia.md), for the matrices alone.

## 1. The problem

Giulia has lists, and it has no matrix. The type `AbstractMatrix{T}` exists, and no type of the language or of the library is below it. A program that makes a matrix is refused:

```julia
cell_values = zeros(length(categories), length(series))      # the editor, PivotChartView.jl
cell_values[k, s] = Float64(value)
ChartBarSeries(label, cell_values[:, s])
```

ProjecturEd has such code in seven files. The converter from Julia to Giulia has a form of its own for one of them, `CellMatrix`. The goal of this plan is that this code runs in Giulia as it is, with the results of Julia.

**The code of the editor does not change for this plan.** The owner on 2026-12-27: "we don't change the projectured editor just for fun, things are there for a reason, compatibility with Julia is beneficial on the long term for other programs." So the use in the editor decides the order of the steps,
and Julia decides what each form means.

## 2. What the editor needs

This is each use of a matrix in the source of the editor, on 2026-12-27:

| File | What it does | Forms |
| --- | --- | --- |
| `domain/pivot/PivotChartView.jl` | the values of small charts in the cells of a table | `Matrix{Float64}` and `Matrix{Bool}` as types in a dictionary, `zeros(m, n)`, `falses(m, n)`, `values[k, s]`, `values[k, s] = x`, `values[:, s]`, `values[places, s]` |
| `platform/collection/CellMatrix.jl` | a document with rows and columns of cells | `Matrix{Cell}(undef, m, n)`, `[f(r, c) for r in …, c in …]`, `size`, `copy`, `new[1:r-1, :] = @view old[1:r-1, :]`, `new[r, :] = cells`, `CartesianIndices` |
| `platform/collection/CellTable.jl` | a table from a matrix | `AbstractMatrix` as an argument, `size`, `items[r, c]` |
| `domain/chart/ChartDocument.jl` | the rows of a matrix | `values[r, :]`, `axes(values, 1)` |
| `kernel/tool/MeaningSearch.jl` | the columns of a matrix from a model | `matrix isa AbstractMatrix{<:Real}`, `size(matrix, 2)`, `view(matrix, :, column)` |
| `adapter/ollama/OllamaLlm.jl` | one matrix from many lists | `Matrix{Float32}(undef, 0, 0)`, `reduce(hcat, columns)` |
| `backend/sdl/SdlBackend.jl`, 3 functions | the pixels of a mouse cursor | the list from a rule with two `for`, `zeros(UInt8, m, n)`, `padded[a:b, c:d] .= ink`, `falses(size(pixels))`, `CartesianIndices`, `CartesianIndex`, `view` with two of them, `map` over them, `axes` |

Three facts follow from the table:

- **The common forms are few.** A new matrix, one element, one row, one column and the size are nearly all that five of the seven files need. `reduce(hcat, columns)` and one `view` of a column come with them.
- **The hard forms are in one place.** `CartesianIndices`, `CartesianIndex` and `.=` with a matrix are only in the pixels of the cursor. `CellMatrix` has one `CartesianIndices` too, in its `eachindex`.
- **`CellMatrix` is a document type of the editor for its users.** No other file of the source calls it. The list of the exported names, the union `CollectionDocument`, and one test name it. So its test shows if it runs.

The text `["name" "age"; "Alice" 30]` makes a matrix too. In the source, only the document of `CellTable` has such a text. A search found it in one example and in three test files.

**The own array types of the editor need nothing from this plan.** The editor has eight, such as `ImmutableList{T}`. All eight are below `AbstractVector`, and the library has the functions for them. No type of the editor is below `AbstractMatrix`.

## 3. What Giulia can do today

A trial on 2026-12-27 shows that way A of section 4 is possible: a matrix as a struct of the library, written with the language of today. The struct had the name `Grid`, two sizes and one list, and 9 functions. It ran on the local
branch `bundle-repairs`, and stock Julia ran the same calls with its own matrix.

**These nine calls gave the result of stock Julia:**

- an element, its size, and a loop over all elements, also with a type that only the run knows
- `grid[end, end]`, and the `BoundsError` for a place outside
- a part with two ranges, `grid[2:3, 1:2]`
- a new matrix with one row more, with elements of the type `Any`
- a matrix without rows
- `===` of two names for one matrix, of two matrices, and of two empty matrices, also as values of the type `Any`

**What does not run, with the reason:**

| Form | Today | What it needs |
| --- | --- | --- |
| `grid[:, 1]`, `grid[1:2, :]`, `grid[1, :] = items` | the reader refuses the `:` | the language |
| `[r * c for r in 1:2, c in 1:3]` | the reader refuses the second `for` | the language |
| `[2 * x for x in grid]`, one `for` over a matrix, which gives a matrix in Julia | the reader refuses it, as each list from a rule | the language: the work on lists from a rule, and then the size |
| `Matrix{Int}(undef, 2, 3)` | the reader knows `undef` only for a list | the language |
| `[1 2; 3 4]` | the reader refuses it | the language |
| `grid .+ 1`, `grid .= 1` | the reader refuses it | the language: this is the work on operators with a dot |
| `@view grid[1:2, 1]` | the reader refuses it | the work on ranges and lists |
| `zeros(2, 3)`, `axes(grid, 1)`, `copy(grid)`, `grid == grid` | no method takes the call | a function of the library |
| `CartesianIndices(grid)` | no such function | section 5 |
| `grid isa Matrix` | no such type | the name of the struct |
| `string(grid)` | gives the text of a struct, which is not that of Julia | a `show` in the library |

The trial measured no time.

## 4. The ways

### Way A: a matrix is a struct of the library

```julia
struct Array{T,N} <: AbstractArray{T,N}
    items::Vector{T}          # column after column, as in Julia
    sizes::NTuple{N,Int}
end
const Matrix{T} = Array{T,2}
function Base.getindex(matrix::Matrix{T}, row::Int, column::Int)::T where {T}
    checkbounds(matrix, row, column)
    return matrix.items[(column - 1) * matrix.sizes[1] + row]
end
```

- **One struct has all numbers of dimensions,** as in Julia: `Matrix{Float64}` and `Array{Float64,2}` are the same type, and `Array{Float64,3}` needs no other struct. So a struct must take a number as a type parameter. Today a number stands only in `Val{…}`, and in
  `NTuple{N,Int}` where nothing else uses `N`. This is step 1, and other programs get it too, for example `struct Point{N,T}`.
- **`Array{T,1}` is another name for `Vector{T}`.** `Vector{T}` stays the type of the language that it is today, because it can grow and the compiler knows it.
- **The language gets small forms,** and each one calls a function of the library: `Matrix{T}(undef, m, n)`, `:` as an index, the list from a rule with two `for`, the text `[1 2; 3 4]`, and the operators with a dot.
- **Everything else is library code:** `size`, `axes`, `zeros(m, n)`, `matrix[:, s]`, `==`, `copy`, `hash`, the loop, `print`, `reduce(hcat, columns)`.
- **The run process learns nothing.** It has no new kind of value, and neither do the store, the image of a program and the reclaim of memory.
- **A program without a matrix pays nothing,** because an executable has only the functions that it can reach.

**The struct can not change, and that is on purpose.** A program can never change the size of a matrix, only its elements, and these are in `items`. Two such structs are the same value (`===`) only when they hold the same `items`. This is the answer
of Julia for a matrix, whose `===` asks for the same object. Such a struct also lies directly in the variable, so an element needs one read from memory less than with an object of its own.

### Way B: a matrix is a type of the language

`Matrix{T}` becomes a kind of value beside `Vector{T}`. The compiler has the code for `matrix[r, c]`, and the run process has the print, the comparison, the hash and the copy.

- **Better:** the compiler knows that an index with two parts is inside, so it can take the check out of a loop.
- **Worse:** each place of the compiler and of the run process that knows an array must know a matrix too: the types, the layout, the machine code, the operations with open types, the print, the reclaim of memory, and the merge of a changed
  struct. The rule that new functions go into the library speaks against it.

### Way C: the editor uses no matrix

Each of the seven files changes to a list of lists, or to a list with a computed place.

- **Better:** Giulia needs no change.
- **Worse:** the text of the editor changes for a gap of Giulia. `ChartMatrixSeries` and `CellTable` take a matrix from a user of the editor, so their methods can not go. Other Julia programs have matrices too, and Giulia must take Julia code as it is.

### The comparison

| | Way A, library | Way B, language | Way C, the editor changes |
| --- | --- | --- | --- |
| Code of the compiler | a number as a type parameter, and the small forms | the same, and about each file that knows an array | none |
| Code of the run process | none | print, `==`, hash, copy, reclaim | none |
| Code of the library | one new file | little | none |
| Changed files of the editor | none | none | seven |
| New seed | yes, for the forms | yes, more than one time | no |
| Speed of an element in a loop | can be equal to way B with the additions of section 5; not measured | a little better in the first version | like a list |

## 5. The recommendation

**Way A,** and the owner chose it on 2026-12-27. The question of the owner was which way is more correct, more future-proof, combines better, and is faster on the long run.

- **Correct:** one text says what a matrix does, and an agent can read and test it. With way B, the rules are in each place of the compiler and of the run process that knows an array.
- **Future:** an array with three dimensions is the same struct with another number. With way B, it is again work in all these places.
- **It combines:** the type parameters, the open types, the tests, the merge of a changed struct and the instances take a struct as it is.
- **Julia does the same since version 1.11:** its language has only a block of memory with a fixed size, `Memory{T}`, and `Array` with its size is a struct over it, written in Julia.

**Two additions make the speed equal to way B on the long run:**

1. **One check for each element.** `matrix[r, c]` checks the row and the column. After that, the place in `items` is always inside, so the read and the write of `items` have no second check. The library needs a read and a write without a check for this, and no program outside of the library can call them. The
   sizes can not change, so LLVM can take the check of the row out of a loop over all rows. This is a part of step 2.
2. **A block that can not grow,** like `Memory{T}` of Julia, in place of the `Vector{T}` in `items`. Today a program can call `push!(matrix.items, x)` and break the matrix, and a loop must read the place of the elements again after a write. This is step 6, because no program changes with it.

**The limit:** the sum over all elements of a large matrix is at most 10 % slower than in Julia. If it is slower, step 2 stops and asks the owner. It was slower, and the owner chose the copy of the read and of the write on 2026-12-30
([decision 343](../../documentation/design/architecture-decisions.md#343-a-loop-over-an-array-holds-a-copy-of-the-read-and-of-the-write-of-an-item)). With it, the sum of a `Matrix{Float64}` needs 0.5 to 1.0 ns for one item, and Julia needs 0.41 ns. [The speed of step 2](#the-design-of-step-2) has each number.

**The types are those of Julia,** because a program can see each of them:

- **The hand cursor of the editor runs as it is.** Its file uses `CartesianIndices`, `CartesianIndex` and `.=` with a part of a matrix. `CartesianIndex{2}` has the count of its parts in its type, which step 1 makes possible.
- **`falses(m, n)` gives a `BitMatrix`,** with the print, the type and the results of Julia, as `falses(n)` gives a `BitVector`. A `Matrix{Bool}` in its place is a wrong result, because `typeof` and `print` show the difference.
- **`CellMatrix` stays,** and it runs after step 4.

## 6. What a program writes, and what happens

| Text | Meaning |
| --- | --- |
| `Matrix{T}(undef, m, n)`, `Array{T,N}(undef, sizes...)` | a function of the library, with `Vector{T}(undef, m * n)`. A number is 0, and another element has no value before the first write. |
| `[f(r, c) for r in rows, c in columns]` | a matrix with the size of `rows` and `columns`. Both run one time before the first element. `r` moves fastest, as in Julia. The type of the elements follows the rule of the list with one `for`. |
| `matrix[r, c]`, `matrix[r, c] = x` | an element. A place outside throws a `BoundsError` with `(r, c)`. |
| `matrix[place]` | the element at the place, column after column |
| `matrix[r, :]`, `matrix[:, c]`, `matrix[places, c]` | a new `Vector{T}` |
| `matrix[a:b, :]`, `matrix[a:b, c:d]` | a new `Matrix{T}` |
| `matrix[r, :] = items`, `matrix[a:b, :] = other` | a write of each element. A wrong size throws a `DimensionMismatch`. |
| `matrix[end, 1]` | the last row. The language has this form already for own types. |
| `Matrix`, `Matrix{Float64}`, `Array{Float64,2}`, `Array{Float64,3}` | types. `Matrix{T}` is another name for `Array{T,2}`, and `Vector{T}` for `Array{T,1}`. |
| `falses(m, n)`, `trues(m, n)` | a `BitMatrix` |
| `CartesianIndex(r, c)`, `CartesianIndices(matrix)` | a place with a type that has the count of its parts, and all places of a matrix. `+`, `-`, `min`, `max` and a range from one place to another work as in Julia. |
| `[1 2; 3 4]` | a matrix. A space divides two values of a row, and `;` or a new line divides two rows. |
| `matrix .+ 1`, `matrix .= x`, `matrix[a:b, c:d] .= x` | the operation for each element. `.=` writes into the matrix that exists. |

**`:` as an index is a value of the type `Colon`,** a struct without fields in the library. So `matrix[r, :]` is a call of `getindex` with this value, and an own type of a program can have such a method too, as a data frame does in Julia.

**A form that a later step brings** is refused with a clear message until that step. Three forms come last: `matrix * matrix`, `matrix'` and `reshape`. The editor does not use them, and other programs do. `permutedims` comes with them.

## 7. The steps

The number of steps is fixed. Each step lands alone, and each start and each land need the word of the owner. All steps except step 3 need a new seed.

- [x] **Step 1: a struct takes a number as a type parameter.** `struct Point{N,T}` with a field `parts::NTuple{N,T}`, `Point{2,Int}` as a type, and methods with `where {N}` that read `N` as a value. *Done when* 10,000 random structs and calls agree with stock Julia, also with a value whose
  type only the run knows, and the print of such a type is that of Julia. [What it costs](#what-step-1-costs) stands below.
- [ ] **Step 2: the matrix.** The library gets `Array{T,N}` with `Matrix`, and `BitMatrix`: `size`, `length`, `axes`, `getindex`, `setindex!`, the loop, `==`, `isequal`, `hash`, `copy`, `print`, `show`, `zeros`, `fill`, `falses` and `trues` with two sizes, `hcat`, and `reduce(hcat, lists)`. The
  language gets `Matrix{T}(undef, m, n)` and `:` as an index. *Done when* 10,000 random calls agree with stock Julia, the matrix code of `PivotChartView.jl`, `CellTable.jl`, `ChartDocument.jl` and `OllamaLlm.jl` runs with the results of Julia, and the sum over all elements of a large matrix is at
  most 10 % slower than in Julia, with one check for each element. The last point changed: the measure gave 0.5 to 1.0 ns for one item against 0.41 ns in Julia, and the owner took this with decision 343. *Needs* step 1.
- [x] **Step 3: `CartesianIndex` and `CartesianIndices`,** as code of the library. *Done when* random calls with one, two and three dimensions agree with stock Julia. *Needs* step 2.
  [What steps 3 and 4 gave](#what-steps-3-and-4-gave) stands below.
- [x] **Step 4: the list from a rule with two `for`, and the text of a matrix,** `["name" "age"; "Alice" 30]`. The parser, the printer and the notes learn both. *Done when* random rules and texts give the result of stock Julia, also with an empty list and with values of two types, `CellMatrix.jl`
  runs, and the example and the three test files with a text of a matrix run as they are. *Needs* steps 2 and 3.
- [ ] **Step 5: the operators with a dot,** `.+`, `.==`, `.=` and a call `f.(items)`, for lists and matrices, in one loop without a list between two operations. *Done when* random texts agree with stock Julia, also for two sizes that do not fit, and the three functions of the hand cursor run as they
  are. The replacement by hand in the converter then goes away. *Needs* steps 3 and 4.
- [ ] **Step 6: a block of memory with a fixed size** holds the elements of a matrix, and `matrix * matrix`, `matrix'`, `reshape` and `permutedims` come after it. *Done when* no program can change the length of `items`, the sum of step 2 is not slower than before, a loop that writes elements reads
  their place in memory one time, and random calls of the four functions agree with stock Julia. *Needs* step 2.
  - **Decision 408** (the user, 2027-01-01: "yes, add Memory as in Julia"): the library gets the public type `Memory{T}` of Julia, with `Memory{T}(undef, n)`, the read, the write, `length` and the loop. `push!` is an error, as in Julia.
    This is only the small type. A matrix over this block is not in this decision, and it gets a question of its own.
  - The build starts after the conversion of ProjecturEd in one round, the namespaces and decision 401, or earlier when a part that the editor reaches needs it. Three facts come before the build: the count of the lines, the forms of `Memory`
    that the packages StructUtils and JSON use, and whether the seed or the speed of `Vector` changes.

### What step 1 costs

This is from a read of the compiler on 2026-12-27, without a build. The counts of lines are estimates.

- **The size:** about 900 to 1,300 lines with tests, in about 15 files of the compiler and 3 of the run process, with one land and one seed. The first commit of `Val` had 980 lines.
- **The base is `AbstractArray{T,2}`,** which has a number in its braces today. `Val` is no base, because all its values have one type, and `Point{2,Int}` must be a type of its own with its own layout.
- **The large part is `NTuple{N,T}`** with a type parameter as its count. A tuple with `N` parts needs a form of its own until `N` is known. The number in the braces is the small part.
- **`N` as a value costs nothing** when the compiler knows the type, because it becomes a number in the code. When only the run knows the type, the code reads it from the selection of the method, as for `Val{K}`.
- **The store has no new form.** The name of the type is its text, `Point{2,Int}`. A rename, the uses and the change of old values skip a number today already.
- **The largest risk** is the order of two methods, such as `f(::NTuple{N,T})` and `f(::Tuple{Int,Int})`. The compiler and the run process each have this rule, and both must agree with Julia. So the random comparison has such pairs from the first day.

**The scope of step 1,** as a proposal of the assistant:

- The braces take whole numbers and `Bool`, and a tuple has at most 100 parts, as a written `NTuple` today.
- Three forms of Julia come later, each with a clear message until then: a symbol in the braces, as in `Tagged{:meter}`; `Point(values)` with a tuple whose type only the run knows; and a type that no text names, in a program that can change. The last two are limits of each type with parameters today.
  No step of the matrices needs one of the three.

**The order with other work:** after the short codes of the line numbers and after the type of a function in an argument, because both change the same files. The simple forms of the texts need no order.

### The design of step 1

This is a proposal of the assistant of 2026-12-29, from the code of the branch and from 110 small calls in stock Julia 1.14. It adds no rule to the language: each case follows Julia or a rule that Giulia has today.

**The key of a type.** The name of the type is its text, `Point{2,Int}`, as today for `AbstractArray{Int,3}`. A whole number and a `Bool` are different parts: `Tag{1}`, `Tag{true}` and `Tag{0x01}` are three types in Julia. The first two are types here, and `Tag{0x01}` stays refused.
A number has 59 bits, from -288230376151711744 to 288230376151711743, as in a `Val`, because the run process keeps it in one word with a mark. The word exists already: the 3 of `AbstractArray{Int,3}` has it.

**What can stand at a type parameter.** Julia takes a number at each type parameter without a limit. The definition of the struct says what it is good for:

| Struct | `Tag{3}` | `Tag{Int}` |
| --- | --- | --- |
| `struct Tag{K} value::Int end`: no field uses `K` | a type with values | a type with values |
| `struct Point{N,T} parts::NTuple{N,T} end`: `N` is a count | a type with values | no value can exist: refused |
| `struct Box{T} value::T end`: `T` is the type of a field | no value can exist: refused | a type with values |
| `struct Low{T<:Real} … end`: `T` has a limit | refused, as in Julia | a type with values |

Julia accepts the names `Box{3}` and `Point{Int,Int}` and gives an error at the first value. Giulia refuses a type that can have no value where its name stands, with "`Box{3}` has no value: …". This is the rule of today for each type in braces, and no new one.

**`NTuple{N,T}` with a type parameter as its count** is `Tuple{Vararg{T,N}}`, as in Julia. It stands in the type of a field, of an argument, of a variable and of a result, also behind other parts, as in `Tuple{String,Vararg{T,N}}`. When `N` gets a number, the type becomes `Tuple{Int,Int}`, so the layout, the code and the
description of an exact type know nothing of the count. When `N` stays open, the type is `Tuple{Vararg{T}}`. The count is from 0 to 100, as in a written `NTuple` today.

**`where {N}`.** The match of a call gives `N` its number from two places:

- *From the braces:* `f(p::Point{N,T}) where {N,T}` takes the 2 of `Point{2,Int}`. This match exists, and today it takes only types there.
- *From a tuple:* `f(x::NTuple{N,T}) where {N,T}` counts the parts of the value. Each other place of `N` must have the same number, so `f(::NTuple{N,Int}, ::NTuple{N,Int})` takes only two tuples of one length.

`N` in the body is a value. In the code for exact types it is the literal, so `N + 1` costs nothing. In the code for a type that only the run knows, `N` is read from the selection of the method: as an `Int` when `N` is the count of a tuple, and else as a value of the type `Any`, as the `K` of a `Val{K}` today.
For `f(::Tag{K}) where {K} = K`, the value is 3 for `Tag{3}` and the type `Int` for `Tag{Int}`, as in Julia.

**Two texts can define one method.** `f(x::NTuple{N,Int}) where {N}` takes the same calls as `f(x::Tuple{Vararg{Int}})`, so both have the slot `f(Tuple{Vararg{Int}})`. This is so today when the body does not name `N`, and step 1 keeps the slot when it does.

**A type that only the run knows.** The run process finds `Point{2,Int}` among the types of the program, or makes it, as it does for `Box{T}` today. The form of a type gets one new kind, the counted part, with the form of `T` and the place of `N`. The match in the run counts the parts of the tuple in the same way as the compiler.
A made type needs a program that can not change, as each made type today.

**The print** is that of Julia: `Point{2, Int64}((1, 2))`.

**The order of two methods** follows the rule of today
([decision 106](../../documentation/design/architecture-decisions.md)): the method that accepts fewer types wins. So `f(::Tuple{Int,Int})` wins against `f(::NTuple{N,T})`, and `f(::Tag{3})` against `f(::Tag{K})`. Julia has an order also for some pairs where none accepts fewer types:

```julia
f(x::NTuple{N,T}) where {N,T<:Real} = "real"
f(x::NTuple{3,T}) where {T} = "three"
f((1, 2, 3))                    # Julia: "real"
```

Giulia refuses this call, or ends the run with "the language does not know which method Julia takes". It never gives another result than Julia. Each call that such a rule refuses counts in the random comparison.

**What stays out of step 1,** each with a clear message: a symbol, a type of number other than `Int`, and a tuple in the braces of an own type; `Point(values)` with a tuple whose types only the run knows; `items::Vararg{T,N}` as an argument; a computed number, below.

**The build** has four parts, each with a commit:

- [x] *Part 1:* a number in the braces of an own struct and of an own abstract type: the reader, the check, the match, the value `K` in exact code, the description and the print.
- [x] *Part 2:* `NTuple{N,T}` in fields, arguments, variables and results, for exact types.
- [x] *Part 3:* the same for types that only the run knows: the value `N` in a general code, the match and the made types in the run process.
- [x] *Part 4:* the random comparison with 10,000 structs and calls, with pairs of methods from its first day; the documents and the decision. On 2026-12-29, 46 random programs with 920 structs and 12,426 calls had no difference from stock Julia. The run
  stopped in 842 of these calls with "is not in the language yet". The compiler refused 2,294 more calls: 1,724 of them throw in Julia too, and 570 have a limit that the next list names. The kind `type-parameters` makes 10 more such structs in each round.
- [x] *Part 5:* the questions about a type, such as `nameof(kind(x))`, take a value that only the run knows ([decision 316](../../documentation/design/architecture-decisions.md#316-a-question-about-a-type-takes-a-value-of-an-open-type-and-the-run-tests-it)). On 2026-12-29, 40 more random
  programs with 800 structs and 10,797 calls had no difference from stock Julia, also with uses of a `K` that can be a type and a number. Of 87 texts that use the `K` of a `Tag{K}` in a general code, none is worse than before step 1.
- [x] *Before the land:* the merge of `main`, the near tests, the seed, `CloneTest`, `SeedTest`, the exact measures, the kinds, and the word of the owner. It landed on 2026-12-30 with the joined branch `language-joined`.

**What the build showed,** beside the design:

- *What a type parameter stands for* is a question of its own: a type, a count, the value of a `Val`, or nothing certain. The compiler finds it from the limits, the fields and the supertypes of the structs that a method names, and no text writes it
  ([decision 308](../../documentation/design/architecture-decisions.md#308-a-number-is-a-part-of-the-type-of-a-struct-and-the-definitions-say-what-a-type-parameter-stands-for)).
- *`T` of `NTuple{N,T}` has no type for `()`.* So a method that takes only `x::NTuple{N,T}` and uses `T` in its body is refused at the definition, with "a call can leave T without a type, and this place uses it". This is the rule of today for each type parameter. It
  refuses a common text: `make(x::NTuple{N,T}) where {N,T} = Point{N,T}(x)`. The text `Point(x)` works.
- *`Point(())` was a fault of the server before step 1 too,* in the forms `Row(())` for `items::Tuple{Vararg{T}}` and `Holder(nothing)` for `value::Union{Nothing,T}`. All three are an error of the call now. Julia throws an `UndefVarError`.
- *A number below a type parameter,* as `Tag{3}` for `f(x::Tag{<:T}, y::T) where {T}`, gives `T` the type `Any`, because nothing else is above a number and above a type. Stock Julia 1.14 selects the same method and then ends with "Unreachable reached" when the method reads
  `T`. The run process stops for such a call, and `f(x::Tag{<:T}) where {T}` alone is an error of the call.
- *A type parameter that no field uses, such as the `K` of `struct Tag{K}`, can be a type and a number,* so its value has the type `Any`. The questions about a type, such as `nameof` and `isconcretetype`, took no value of the type `Any` before this step, so `nameof(K)` in a general code and
  `nameof(kind(x))` for `kind(x::Tag{K}) where {K} = K` stopped to work. The owner approved on 2026-12-29 that these questions take such a value, and that the run tests it
  ([decision 316](../../documentation/design/architecture-decisions.md#316-a-question-about-a-type-takes-a-value-of-an-open-type-and-the-run-tests-it)). So each form that worked before step 1 works again, and more forms work, such as `nameof(value)` for a `value::Any`.
- *A number at the place of a type,* as in `x::K` and `Box{K}(1)`, stops the run with a message, in the exact code and in the general code. Julia throws a `TypeError` or an `ArgumentError` there.
- *The known limits in the random comparison* are those of each type with parameters today: a call that selects its method by the types in a tuple, two methods without an order by their types, and a tuple or an array that Julia changes into one of another type.
- *The print of a list with points of two lengths* is `Point{<:Any, Int64}[…]`, and Julia writes `Point{N, Int64} where N[…]`. The language has this difference for each struct with two type parameters today, such as `Duo{<:Any, Int64}`. Step 1 does not change it.

### The design of step 2

This is a proposal of the assistant of 2026-12-30, from the code of `main` and from about 150 small calls in stock Julia. It adds no rule to the language: each case follows Julia. It is [decision 327](../../documentation/design/architecture-decisions.md#327-arraytn-is-a-struct-that-the-compiler-defines-and-all-its-functions-are-in-the-library).

**The struct has a definition from the compiler, and all its functions are in the library.** `Vector{T}` is a type of the language, and Julia says that it is `Array{T,1}`. So the compiler must know the name `Array` in any case:

- *The texts of a type:* `Array{Int,1}` is `Vector{Int}`, `Array{Int,2}` is `Matrix{Int}`, and `Array{Int,3}` stays. `Matrix{T}` is no name of its own, as `AbstractMatrix{T}` today.
- *An open number of dimensions:* `value isa Array`, `f(items::Array{T,N}) where {T,N}` and `Array{Int}` take a `Vector` too, as in Julia. The editor has four places with `value isa Array`. The compiler and the run process have this rule for `AbstractArray` today,
  so `Array` gets it at the same places.
- *The tree of the struct* comes from the function that makes the trees of `IOBuffer` and of the exceptions, as `Core` of Julia has `Array`. It is `struct Array{T,N} <: AbstractArray{T,N}` with the fields `items::Vector{T}` and `size::NTuple{N,Int}`. A program reads `matrix.size` in Julia too.
- *The library has the rest,* also `Matrix{T}(undef, m, n)`: a method `Base.Array{T,N}(::UndefInitializer, sizes::Int...)`, as it has methods of `IOBuffer` today.
- *Only the library makes an array from its fields.* The two methods of `Base.Array` for `undef` use `new{T,N}(items, sizes)`, as an inner method of a struct does. So there is no `Matrix{Int}([1, 2], (1, 2))`, as in Julia, and the count of the elements always fits the sizes.
  A later read without a check needs this.
- *A list with two arrays* follows the rule of two vectors: `[ints, texts]` of a `Vector{Int}` and a `Matrix{Int}` is a `Vector{Array{Int}}`. For a `Matrix{Int}` and a `Matrix{Float64}`, Julia changes the first one, and Giulia refuses it, as it does for two vectors today.

**`undef` is a value,** `UndefInitializer()`, as in Julia. The editor needs this too: `CellVector(undef, 3)` calls a method of `CellVector` with an argument of this type. `Vector{T}(undef, count)` stays the form of the language that it is today.

**`:` as an index is the function `:`,** and its type `typeof(:)` has the name `Colon`, as in Julia. So `matrix[:, 1]` is `getindex(matrix, :, 1)`, and a method takes it with `::Colon`. This replaces the struct without fields of [section 6](#6-what-a-program-writes-and-what-happens): in Julia, `:` is a `Function`,
and `(:)(1, 3)` is `1:3`. The parser takes a `:` alone before `,`, `)`, `]` and `;`, so also in a call, as `view(matrix, :, 1)`, and as `(:)`. The printer writes `(:)` where no list is around it. `DataFrames` has the type `Colon` in 49 lines, and the editor has it in none.

**What stock Julia does, and the library copies:**

| Case | Result |
| --- | --- |
| `print` and `repr` | `[1 2 3; 4 5 6]`, `Float32[0.0 0.0]`, `Any[1 "a"; :b nothing]`, `Bool[0 0 0; 0 0 0]` for a `BitMatrix`, `[1; 2;;]` for one column, `Matrix{Float64}(undef, 0, 3)` without elements, `0×2 BitMatrix`, and `[1 3; 2 4;;; 5 7; 6 8]` for three dimensions |
| `matrix[3, 1]` outside | `BoundsError: attempt to access 2×3 Matrix{Int64} at index [3, 1]` |
| `matrix[1, 1, 1]` | the element: a place 1 behind the last dimension is right |
| `matrix[4]`, `matrix[1:3]`, `matrix[:]` | the places column after column |
| `matrix[1, :] = [7, 8]` with a wrong size | `DimensionMismatch: tried to assign 2 elements to 3 destinations` |
| `matrix[:, 1] = 5` | an `ArgumentError` that names `.=` |
| `size(matrix, 3)`, `axes(matrix, 3)` | 1 and `Base.OneTo(1)` |
| `[1 2] == [1.0 2.0]`, `matrix == [1, 4, 2]` | `true`, and `false` for another number of dimensions |
| `hash(matrix)` | not the hash of the list with the same elements. Whether it has the bits of Julia follows the hash of a list in Giulia today. |
| `reduce(hcat, [[1, 2], [3]])` | a `DimensionMismatch` |
| `zeros(-1, 2)` | `ArgumentError: invalid Array dimensions` |

**What stays out of step 2,** each with a clear message or a missing method: a vector of `Bool` as an index, `CartesianIndex` (step 3), `[1 2; 3 4]` and two `for` (step 4), `.=` (step 5), `reshape` and `matrix'` (step 6), and `sum(matrix; dims = 1)`.

**The speed comes first.** A probe measures a sum over the rows, over the columns and a write of each element, with a struct of the program as it can be today and with a `Matrix` of stock Julia. If the second check of `items` costs more than 10 %, the library gets a read and a write without a check.
If the sum is still more than 10 % slower, the work stops, and the owner decides.

**The build** has five parts, each with a commit:

- [x] *Part 1:* `Array{T,N}` and `Matrix{T}` as types, above `Vector{T}` where the number is open; `undef` as a value; the methods of `Base.Array`.
- [x] *Part 2:* the file `matrix.gl` of the library: the size, the index with numbers, the loop, `==`, `isequal`, `hash`, `copy`, the print, `zeros`, `ones`, `fill`, `hcat` and `reduce(hcat, lists)`, and `BitMatrix` with `falses` and `trues`.
- [x] *Part 3:* `:` and lists of places as an index, for the read and the write, in the parser, the printer and the library.
- [x] *Part 4:* the measure against Julia, and the copy of the read and of the write (decision 343). The second check stays, because the code without it was not faster.
- [x] *Part 5:* the random comparison with 10,000 calls, the code of the four files of the editor, the documents and the decision. On 2026-12-30, 120,000 random reads, writes and views had no difference from stock Julia, with the seeds 1 to 6 and 11 to 16.

**What the build decided and found:**

- **An array with three or more dimensions is a type, and no function makes one.** `Array{Int,3}` stands in a text and in a method, and `zeros(2, 3, 4)` has no method. No code of the editor needs one, and each function of the library would need a second form.
- **The fields of a matrix have a fixed place** in each `Array{T,N}`. So the run process finds the size of a matrix for its print, for a `BoundsError` and for `ismutable` without a function of the library.
- **A list from a rule over a matrix stays out,** as `[x + 1 for x in matrix]`, because it is a matrix in Julia. The compiler refuses it, and the run stops when it alone knows the type of the values. Step 4 has the list with two `for`, so it can take this one too.
- **`@view` belongs to other work.** It is a macro for each array, and not for matrices alone. The function `view(matrix, rows, columns)` is in the library.
- **A view of rows and columns has the type `SubMatrix`,** where Julia writes `SubArray`. The struct `SubArray` of the library has one dimension.
- **The printer writes a `Base.` in front of a method of an array.** It wrote `Matrix{T}(…)`, which the reader does not take, so the server could not store the constructors of the library. `main` does not have this fault: its reader refuses each method of `Array` with an error.
- **`Array` has no default constructor,** also in a program without the library. Before this rule, `Matrix{Int}([1, 2], (1, 2))` made a matrix in such a program, and in Julia it is a `MethodError`. The general code of this constructor also had a stop and no method.
  So the server could not load a commit that takes `library/matrix.gl` away: "a fault in the server: the index 0 is outside". An own struct does not reach this fault: eight forms of structs with type parameters compile on `main`.
- **`Base.Matrix{T}(rows::Rows)` and `Base.Array{T,2}(rows::Rows)` are two texts for one method,** as in Julia, and both have the tree of the second one. So a program has no second definition of the same method, and a merge finds the conflict. The printer writes `Base.Matrix{T}`, as it writes `Matrix{T}` for each type `Array{T,2}`.
  `Base.Matrix(rows::Rows)` is a method of its own, as `Base.Array(rows::Rows)`. DataFrames has these four forms.
  They cost the ten small programs nothing: each file has the same size and each round the same instructions. A round of the compiler needs 0.52 % more, and `load` of one more commit 0.00 %.
- **`Base.Array{T}(rows::Rows) where {T} = Matrix{T}(rows)` calls the method for two dimensions, and not itself,** also when only the run knows the type of `rows`. For this, a call of a type in braces compares each part of the braces
  that it knows (fault 413). The user approved on 2026-12-30, 20:59 UTC, that this repair lands together with the matrices.
- **The braces of a method of an array follow the rules of the type.** `Base.Array{T,2,3}(rows::Rows)` came through the reader and stopped the checker with an exception. Now it is an error with a message.
- **`Vector{Int}(rows)` of a value of the program is no call yet.** The reader takes only `Vector{T}(undef, count)`, so a method `Base.Vector{T}(rows::Rows)` would have no caller. DataFrames writes this method for a row and for the key of a group.
- **One exact row is more than 2 % worse than its record: `load` of one more commit, +2.04 %.** The cause is the searches for free memory, and not more work of the compiler. The searches cost 0.072 G instructions on `main` and 0.211 G here. This fits one more search in the load, but no count of the searches shows it.
  When the searches wait, the same load needs 6,717,120,078 instructions, and 6,709,412,298 on `main` 32b635df9, which is +0.11 %. The other rows of `load` are at most 0.23 % worse than on `main`.

**A fault of `main` that the tests of this step found.** Fault 394: the compiler ends with an exception for an `IOContext` around an output whose type nobody knows.

```julia
function show_short(io, x::Int)
    show(IOContext(io, :limit => true), x)         # the print of the language has no function %add_key(Any, Symbol, Bool)
    return nothing
end
```

With `io::IO` the function compiles, and in Julia both work. `sprint(io -> show(IOContext(io, :limit => true), x))` has the same fault. The code of the editor has the form at four places. The repair is on the branch `context-of-open-output`. The tests of this
step use `repr(x; context = IOContext(IOBuffer(), :limit => true))`.

**The speed of step 2, on 2026-12-30.** Each number is the time for one item in ns, in a loop over 200,000 items. The computer had other work, so a number can change by a third. Stock Julia ran in a process of its own, because the process of the tests has no optimization.

| Loop | Copy limit 20 | With a copy | Stock Julia |
| --- | --- | --- | --- |
| the sum of a `Matrix{Float64}` | 4.4 | 0.5 to 1.0 | 0.41 |
| the write into a `Matrix{Float64}` | 5.1 | 0.4 to 1.1 | 0.07 |
| the sum of a `Matrix{Int}` | 1.6 to 4 | 0.7 to 1.3 | 0.06 |
| `for item in matrix`, `for place in eachindex(matrix)` | 10 to 17 | the same | 0.43 |
| for comparison: the sum of a `Vector{Float64}` | 0.45 | the same | 0.41 |
| for comparison: the sum of a `Vector{Int}` | 0.2 to 0.4 | the same | 0.05 |

- **The call is the cost, not the matrix.** `getindex` of a matrix has 51 nodes with its test of the place, and the compiler copies a function into its callers only up to 20 nodes. With the copy, the loop is near the same loop over a list.
- **`setindex!` has two methods for this:** one takes an item of the type `T`, and the other one takes each other item, which the list converts. A copy with a call in it counts down for each item, which costs 1 ns more.
- **The second check gives little.** The machine code without it has no other instructions for many items at once, so the read without a check, the first addition of section 5, is not built.
- **The limit of 10 % is not reached.** For `Int`, Julia adds many items with one instruction, and Giulia does this for no list. The owner chose the copy on 2026-12-30: the limit is 64 nodes for a `getindex` or a `setindex!` of an array with an `Int` for each dimension
  ([decision 343](../../documentation/design/architecture-decisions.md#343-a-loop-over-an-array-holds-a-copy-of-the-read-and-of-the-write-of-an-item)).
  Its price against `main`: 448 bytes more in the file of the compiler, 0.04 % more instructions in a round of the compiler, and 7,104 bytes more in an executable with one loop over a matrix (1.1 %).

**Two subjects of their own came out, and no part of step 2 waits for them:**

1. **A loop over an array or a range that is a value** (`for item in matrix`, `for place in eachindex(matrix)`) needs 10 to 17 ns for each step, and stock Julia 0.43. The loop calls `iterate` for each step, which gives a tuple or `nothing`. A loop over `1:n`, and one over the
   places of a `Vector`, make no such call. The code of the compiler shows the same call for each `UnitRange` and `OneTo` in a variable, also without a matrix.
2. **Many items with one instruction.** Julia adds the items of a `Vector{Int}` in 0.05 ns for each one, and Giulia needs 0.2 to 0.4 ns. The test of the place and the count-down in each block of 1,024 steps stand between the additions. It is the same for a list and for a matrix.

**A read of a value whose type only the run knows** costs 54 to 88 ns in Giulia: 57 for a `Vector`, 54 for an own struct, 77 to 84 with type parameters, 84 to 88 below `AbstractArray{T,N}`. Stock Julia needs 12 to 13 ns for the read alone, and 19 to 20 ns with the
sum of an open value. But Julia compiles such a loop for the type of its argument, and then a read needs 0.4 ns.

### What steps 3 and 4 gave

The branch `matrix-forms` has both steps. They came before the dots, because the editor needs them: `[r + c for r in a, c in b]` in 3 places, and a loop over `CartesianIndices(table)` in 4 places. The design is [decision 364](../../documentation/design/architecture-decisions.md#364-a-matrix-in-brackets-and-a-list-with-two-loops-are-calls-of-the-library).

- **`[x + 1 for x in matrix]` stays refused.** Julia gives a matrix there. No use in the editor needs it, and `map(f, matrix)` gives this matrix now.
- **A place can have three parts, and an array can not.** `CartesianIndex(1, 2, 3)` and its calculations work. `CartesianIndices` takes one or two ranges.
- **`sum(f(r, c) for r in a, c in b)` waits for `Iterators.product`.** Its loop needs one value for each pair, and this value is the item of a `product`.
- **A loop over one place gives its parts.** Julia throws an exception there. `Tuple(place)` needs this loop, because the language has one `Tuple` for all values and a program adds no method to it.
- **The function that finds the shape of a list asks each kind of value.** An own type of a program with `Base.IteratorSize` has the shape of a list, because the language has no `IteratorSize`.

### A computed number in a type

An own package for units needs a type that a method computes from two others:

```julia
struct Unit{L}                                     # L is the power of the length
    value::Float64
end
function divide(a::Unit{L}, b::Unit{M}) where {L,M}
    return Unit{L - M}(a.value / b.value)          # Julia: Unit{2} / Unit{3} is a Unit{-1}
end
```

**Today** (a trial on 2026-12-29 with the base of the branch): the reader refuses `Unit{L - 1}`, with "a type is `Int`, …", and `Val{L - 1}()` too. It refuses `Unit{3}` already. Only `Val(L - 1)` works, because it is a call with a value, and its result has the type `Val`.

**After step 1,** `Unit{3}`, `where {L}` and `L - 1` as a value work, and `Unit{L - 1}` is still refused, with a message of its own.

**What it would cost,** as an estimate from the code and without a build:

- *For exact types, about 300 lines with tests.* `L` and `M` are numbers in the code for `Unit{2}` and `Unit{3}`, so the compiler computes `L - M` one time, and the program has no work for it. The type in braces must keep the expression until then, in the tree, in the printer and in the rename. The
  operations are `+`, `-` and `*` of whole numbers. A result outside of the 59 bits is an error.
- *For types that only the run knows, about 150 lines more.* `new{typeof(a), T}(a, b)` computes a type before the values today, and gives the run process a list with it. A computed number can go into this list.
- *A limit stays:* the run makes a type that no text names only in a program that can not change. For units this is common, because `Unit{-1}` can stand nowhere in the text. In exact code the compiler makes the type, so this limit does not hold there.

It is not a part of step 1, and it needs a word of the owner.

**Parts of other work:** `falses(n)`, `BitVector` and `view` belong to the work on ranges and lists. A dictionary with the element type `Matrix{Bool}` that gets a `BitMatrix` converts it, as in Julia. This needs [the own `convert` of a type](the-language-takes-more-code-of-julia-as-it-is.md).

## 8. The questions to the owner

The owner answered all of them on 2026-12-27.

1. **Is way A right,** a matrix as a struct of the library? "yes to all three, matrices in the library", for way A with the read without a second check, the block of a fixed size as a later step, and the limit of 10 % against Julia.
2. **Does the picture of the hand cursor change in the editor?** No. The first text of this plan proposed two loops in place of `CartesianIndices`, and the owner did not agree, for the reason in [section 1](#1-the-problem). Until step 5, the converter has a replacement by hand
   for this picture in its file `WindowReplacements.gl`, so the pointer stays the arrow of the system where the editor in Julia shows a hand.
3. **Does `CellMatrix` go out of the editor?** No, for the same reason.
4. **What does `falses(m, n)` give?** A `BitMatrix`, as in Julia: "yes to all four, matrices as in Julia".
5. **Which steps?** The six steps of section 7, in this order, with the same words. Their start is open.

## 9. The risks

| Risk | What shows it | What then |
| --- | --- | --- |
| The struct is much slower than a matrix of Julia, also with one check for each element | the sum over all elements, in step 2, with the limit of 10 % | step 2 stops and asks the owner; step 6 can come first |
| A number as a type parameter touches more files of the compiler than expected | the count of the changed files against [the estimate](#what-step-1-costs) | the step stops and asks the owner |
| `===` of two matrices differs from Julia for an empty matrix | a test with two empty matrices | each new matrix has its own `items`, also when it is empty |
| `:` as an index is read as the start of a symbol, as in `matrix[:a]` | the comparison of the reader with Julia | `:` is the value `Colon()` only before `,`, `]` and `)` |
| The library grows, and so does the load into a new store | the exact measures | the load of today and the new one stand in this plan |
