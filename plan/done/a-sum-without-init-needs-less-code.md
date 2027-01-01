# A sum without `init` needs less code

> **Status (2027-01-01):** complete on the branch `plain-sum-of-a-vector` (faults 662 and 666), for the sixth join. Nothing landed. The choices are the assistant's.

## The problem

`println(sum([3, 1, 2]))` as an executable had 813 kB, and 550 kB on `main`. Nobody wrote `init` there, but the method of `sum` has this keyword, and its body does not know the type of the value. So the file had the constructors of each type that a value can have.

## What changed

Only the library. A call without `init` selects a method without this keyword, as `sort` does ([decision 329](../../documentation/design/architecture-decisions.md#329-an-order-is-a-value-with-a-plain-name)).

- [x] `sum` of a `Vector`, alone and with a function before it; `sum` of a `Vector{Float64}`, of a range and of a matrix.
- [x] `mapreduce` of a `Vector`; `sum`, `maximum` and `minimum` of a generator.
- [x] The results and the exceptions beside stock Julia ([FoldTest.jl](../../test/FoldTest.jl)): empty lists of `Int`, `Float64`, `Any`, `Bool`, `String` and of a struct, small whole numbers, a struct with its own `+`, ranges, and floats whose sum depends on the order.

| The program | `main` ea2179d93 | before | after |
|---|---:|---:|---:|
| `sum([3, 1, 2])` | 550 kB | 813 kB | 497 kB |
| `sum(length, words)` | 547 kB | 804 kB | 498 kB |
| `mapreduce(length, +, words)` | 438 kB | 805 kB | 498 kB |
| `sum(length(word) for word in words)` | 631 kB | 1,175 kB | 821 kB |
| `sum([0.5, 1.5])` | not measured | 807 kB | 500 kB |
| `sum(1:length(words))` | not measured | 957 kB | 495 kB |
| `maximum(length(word) for word in words)` | not measured | 824 kB | 651 kB |

## What stays open

- `sum` with `init`, and `sort` with `by` or `rev`, stay at 813 kB. They wait for the exact type of a keyword value.
- A sum of a generator stays larger than on `main`, because the closure has no exact code (fault 568).
- A program can not write `Base.zero(::Type{Weight})` for its own struct (664). So a sum of an empty list of such a struct throws, also when the program has a 0 for it in Julia.
- `reduce`, `foldl` and `mapreduce(identity, …)` with `+` or `*` of a generator without items throw. Julia gives the 0 or the 1 of the type when the generator changes no item, as in `reduce(+, (x for x in Int[]))`. `sum` of such a generator is right.
- `prod` takes only a list of whole numbers and a tuple. In Julia it takes each collection, such as a generator, a set, a matrix, or a list of `Float32`.
- `sum(['a']; init = 'b')` throws a `TypeError`, and Julia a `MethodError`, because `init` of `sum` takes only a number here.

## A fold of one item (fault 666)

Julia makes the first value of a fold from the first item: `+` makes an `Int` of a `Bool`, and `*` makes a `String` of a `Char`. The folds took the item as it is, so a collection with exactly one such item kept its type: `mapreduce(x -> x, +, [true])` gave `true`, and Julia gives `1`. `main` has this fault too.

- [x] `reduce_first` of `library/sum.gl` makes the first value, with the name that Julia has. `foldl`, `foldr`, `reduce` and `mapreduce` call it for a list, a tuple, a set, a generator and a matrix. `prod` of a tuple with one `Char` gives a `String`.
- [x] FoldTest has 12 folds of 53 collections beside stock Julia: one item of each small type, no item, and a range. MatrixLibraryTest has a matrix with one `Bool`. Both were red before.
