# A matrix is a type of the library

> **Status (2026-12-27):** a design, and nothing is built. The owner approved the work on this design on 2026-12-27, and not its build. On the same day the owner chose way A, "matrices in the library",
> with the two additions for the speed and the limit of [section 5](#5-the-recommendation). All other proposals here are the assistant's, and the questions 2 to 5 of [section 8](#8-the-questions-to-the-owner) are open. This plan is part 4.5 of [the plan of the values](the-language-gets-the-values-of-julia.md), for the matrices alone.

## 1. The problem

Giulia has lists, and it has no matrix. The type `AbstractMatrix{T}` exists, and no type of the language or of the library is below it. A program that makes a matrix is refused:

```julia
cell_values = zeros(length(categories), length(series))      # the editor, PivotChartView.jl
cell_values[k, s] = Float64(value)
ChartBarSeries(label, cell_values[:, s])
```

ProjecturEd has such code in seven files. The converter from Julia to Giulia has a form of its own for one of them, `CellMatrix`. The goal of this plan is that this code runs in Giulia as it is, or with a change that the
owner chose.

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
- **`CellMatrix` has no user.** No other file of the source calls it. Only the list of the exported names, the union `CollectionDocument`, and one test name it.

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
struct Matrix{T} <: AbstractMatrix{T}
    items::Vector{T}          # column after column, as in Julia
    row_count::Int
    column_count::Int
end
function Base.getindex(matrix::Matrix{T}, row::Int, column::Int)::T where {T}
    checkbounds(matrix, row, column)
    return matrix.items[(column - 1) * matrix.row_count + row]
end
```

- **The language gets three small forms,** and each one calls a function of the library: `Matrix{T}(undef, m, n)`, the list from a rule with two `for` in brackets, and `:` as an index.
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
| Code of the compiler | three forms | about each file that knows an array | none |
| Code of the run process | none | print, `==`, hash, copy, reclaim | none |
| Code of the library | one new file | little | none |
| Changed files of the editor | none, or one with question 2 | none, or one | seven |
| New seed | yes, for the three forms | yes, more than one time | no |
| Speed of an element in a loop | can be equal to way B with the additions of section 5; not measured | a little better in the first version | like a list |

## 5. The recommendation

**Way A,** and the owner chose it on 2026-12-27. The question of the owner was which way is more correct, more future-proof, combines better, and is faster on the long run.

- **Correct:** one text says what a matrix does, and an agent can read and test it. With way B, the rules are in each place of the compiler and of the run process that knows an array.
- **Future:** an array with three dimensions is one more struct. With way B, it is again work in all these places.
- **It combines:** the type parameters, the open types, the tests, the merge of a changed struct and the instances take a struct as it is.
- **Julia does the same since version 1.11:** its language has only a block of memory with a fixed size, `Memory{T}`, and `Array` with its size is a struct over it, written in Julia.

**Two additions make the speed equal to way B on the long run:**

1. **One check for each element.** `matrix[r, c]` checks the row and the column. After that, the place in `items` is always inside, so the read and the write of `items` have no second check. The library needs a read and a write without a check for this, and no program outside of the library can call them. The
   sizes can not change, so LLVM can take the check of the row out of a loop over all rows. This is a part of step 1.
2. **A block that can not grow,** like `Memory{T}` of Julia, in place of the `Vector{T}` in `items`. Today a program can call `push!(matrix.items, x)` and break the matrix, and a loop must read the place of the elements again after a write. This is step 4, because no program changes with it.

**The limit:** the sum over all elements of a large matrix is at most 10 % slower than in Julia. Nobody measured it before step 1. If it is slower, step 1 stops and asks the owner.

**Two parts of the editor need another answer than a matrix:**

- **The pixels of the cursor.** `CartesianIndex` has the count of its parts in its type, and it needs `+`, `-`, `min`, `max`, a range from one index to another, a `view` with such a range, and `.=`. No other code of the editor uses them. Two loops over rows and columns say the same
  in this file. So the change of one function in the editor is cheaper than all these types. The build in Julia stays the same, because the loops are Julia code too.
- **`CellMatrix`.** It has no user. The converter does not need its own form for it when the file goes away, or when way A is there.

## 6. What a program writes, and what happens

| Text | Meaning |
| --- | --- |
| `Matrix{T}(undef, m, n)` | the function `Matrix{T}` of the library, with `Vector{T}(undef, m * n)`. A number is 0, and another element has no value before the first write. |
| `[f(r, c) for r in rows, c in columns]` | a matrix with the size of `rows` and `columns`. Both run one time before the first element. `r` moves fastest, as in Julia. The type of the elements follows the rule of the list with one `for`. |
| `matrix[r, c]`, `matrix[r, c] = x` | an element. A place outside throws a `BoundsError` with `(r, c)`. |
| `matrix[place]` | the element at the place, column after column |
| `matrix[r, :]`, `matrix[:, c]`, `matrix[places, c]` | a new `Vector{T}` |
| `matrix[a:b, :]`, `matrix[a:b, c:d]` | a new `Matrix{T}` |
| `matrix[r, :] = items`, `matrix[a:b, :] = other` | a write of each element. A wrong size throws a `DimensionMismatch`. |
| `matrix[end, 1]` | the last row. The language has this form already for own types. |
| `Matrix`, `Matrix{Float64}`, `Array{Float64,2}` | types. `Array{T,2}` is another name for `Matrix{T}`, and `Array{T,1}` for `Vector{T}`. |

**`:` as an index is a value of the type `Colon`,** a struct without fields in the library. So `matrix[r, :]` is a call of `getindex` with this value, and an own type of a program can have such a method too, as a data frame does in Julia.

**What stays refused, with a clear message:** an array with three dimensions or more, `matrix * matrix`, `matrix'`, `reshape`, `permutedims`, `CartesianIndices`, and the text `[1 2; 3 4]` until step 3.

## 7. The steps

The number of steps is fixed. Each step lands alone, and each start and each land need the word of the owner.

- [ ] **Step 1: the type and its functions.** The library gets the file `matrix.gl` with the struct, `size`, `length`, `axes`, `getindex`, `setindex!`, the loop, `==`, `isequal`, `hash`, `copy`, `print`, `show`, `zeros` and `fill` with two sizes, `hcat`, and
  `reduce(hcat, lists)`. The language gets `Matrix{T}(undef, m, n)` and `:` as an index. *Done when* 10,000 random calls agree with stock Julia, the matrix code of `PivotChartView.jl`, `CellTable.jl`, `ChartDocument.jl` and `OllamaLlm.jl` runs with the results of
  Julia, and the sum over all elements of a large matrix is at most 10 % slower than in Julia, with one check for each element. *Needs* a new seed.
- [ ] **Step 2: the list from a rule with two `for`.** *Done when* random rules with two lists give the result of stock Julia, also with an empty list and with values of two types, and `CellMatrix.jl` runs if it stays. *Needs* step 1 and a new seed.
- [ ] **Step 3: the text of a matrix,** `["name" "age"; "Alice" 30]`. A space then divides two values, so the parser, the printer and the notes learn it. *Done when* the example and the three test files of the editor run as they are. *Needs* step 1 and a new seed.

- [ ] **Step 4: a block of memory with a fixed size** holds the elements of a matrix. *Done when* no program can change the length of `items`, the sum of step 1 is not slower than before, and a loop that writes elements reads their place in memory one time.
  *Needs* step 1 and a new seed.

**Parts of other work:** `falses` and `BitVector` belong to the work on ranges and lists, and so does `view`. When `falses(m, n)` is a matrix of bits as in Julia, a dictionary with the element type `Matrix{Bool}` converts it. This needs [the own
`convert` of a type](the-language-takes-more-code-of-julia-as-it-is.md). Until then, `falses(m, n)` is refused, or it gives a `Matrix{Bool}` (question 4).

## 8. The questions to the owner

1. **Is way A right,** a matrix as a struct of the library? The owner on 2026-12-27: "yes to all three, matrices in the library", for way A with the read without a second check, the block of a fixed size as a later step, and the limit of 10 % against Julia.
2. **Can the function that paints the pixels of the mouse cursor change in the editor,** from `CartesianIndices` to two loops? The recommendation is yes. The other answer is a step 4 with `CartesianIndex`, `CartesianIndices`, and `.=` for a part of a matrix.
   Today the converter has a replacement by hand for this picture, in its file `WindowReplacements.gl`: `make_glyph_cursor_pixels` returns `nothing`. So the pointer stays the arrow of the system where the editor in Julia shows a hand, for example on a tab that the user can drag and on a chart that the user moves.
   The quick test of the whole editor draws no pointer, so it does not show this loss. With step 1, step 2 and the two loops, the replacement goes away. The three functions of the picture then use no other matrix form than those of this plan: `fill(false, m, n)` stands in place of `falses`.
3. **Can `CellMatrix` go out of the editor?** It has no user, but its name is exported. The recommendation is yes. If it stays, step 2 makes it run.
4. **What does `falses(m, n)` give before the own `convert` is there?** The recommendation is a clear refusal, because `falses` gives a `BitMatrix` in Julia, and a program can see the difference. The other answer is a `Matrix{Bool}`: it lets the charts of the pivot table run earlier, with a wrong
   type in `typeof`.
5. **Which steps, and when?** The recommendation is step 1 when the converter reaches the pivot charts, step 2 with the first program that needs it, step 3 with the tests of the editor, and step 4 with the first program that has loops over large matrices.

## 9. The risks

| Risk | What shows it | What then |
| --- | --- | --- |
| The struct is much slower than a matrix of Julia, also with one check for each element | the sum over all elements, in step 1, with the limit of 10 % | step 1 stops and asks the owner; step 4 can come first |
| `===` of two matrices differs from Julia for an empty matrix | a test with two empty matrices | each new matrix has its own `items`, also when it is empty |
| `:` as an index is read as the start of a symbol, as in `matrix[:a]` | the comparison of the reader with Julia | `:` is the value `Colon()` only before `,`, `]` and `)` |
| The library grows, and so does the load into a new store | the exact measures | the load of today and the new one stand in this plan |
