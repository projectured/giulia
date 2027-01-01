# A sum without `init` needs less code

> **Status (2027-01-01):** complete on the branch `plain-sum-of-a-vector` (fault 662), for the sixth join. Nothing landed. The choices are the assistant's.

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
- `mapreduce(x -> x, +, Bool[true])` gives `true`, and Julia gives `1`. The method with `init` has the same difference, so it is older than this change. The test leaves out a list with one `Bool`.
