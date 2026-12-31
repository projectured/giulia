# The key `:compact` makes the text of a float short

`print(IOContext(io, :compact => true), 1.23456789)` writes `1.23457` in Julia and wrote `1.23456789` in the language. DataFrames prints its columns with this key, and so does the REPL of Julia for the elements of an array.

The user said on 2026-12-30, 19:14 UTC, "Yes" to way A of the question of the session "Giulia coordinator": as in Julia, at most 6 digits when the output asks for `:compact`. It is
[decision 348](../../documentation/design/architecture-decisions.md#348-the-key-compact-makes-the-text-of-a-float-short). The user approved the land with the push, together with the matrices, on 2026-12-30, 21:18 UTC, with its price: 4 kB more for some small programs, and about 8 kB for one of them together with the matrices.

## The rules of Julia

They come from `base/ryu/Ryu.jl` and `base/ryu/shortest.jl` of Julia 1.14, and from programs that print each kind of value.

- **A float has at most 6 digits.** Julia looks for the shortest digits that read back as the same float. When these are more than 6, it takes the last ones away and rounds. A half goes up, and to the even digit when the digits before it are the exact value of the float. Then it takes the zeros at the end away. So `9.999995` becomes `10.0`. The place of the point and the form with `e` follow from the digits after this step.
- **`show` of a `Float32` has no `f0`,** and `NaN32` and `Inf32` lose their `32`. A `Float32` with an exponent keeps its `f`, as in `1.0f10`. `print` of a `Float32` has neither of them, with the key and without it.
- **`:compact => false` is the same as no key.** The last key counts, as for each key.
- **Each kind of value gives the key to its parts:** an array, a tuple, a struct, a dictionary, a set, a matrix and a pair. None of the `show` methods with two arguments sets it. Only the forms with `MIME("text/plain")` do, and the language does not have them.
- **A text has no output,** so a float in `"$x"`, in `string(x)` and in `repr(x)` has all its digits, also in a `show` that has an output with the key.

## The design

- **`%short(value, is_compact(io))` is a part of a print,** as `%shown(value)` is. The library of the print writes it: `show(io, ::Float32)`, and the branches for a float in `show(io, ::Any)` and `print(io, ::Any)`. `is_compact(io)` reads the keys as `is_limited(io)` does.
- **The compiler decides which code needs the question.** A float that goes to an output with the type `IOBuffer`, to the standard output or into a text has the same code as before. Only an output that can be an `IOContext` needs the question. A `print` with many values asks one time for all of them.
- **The runtime makes the digits short** (`shorten_digits` in `runtime/FloatText.c`) between the search for the shortest digits and their text. So there is one place that writes a float, and it takes one more argument.
  The search leaves the facts that the short text needs (`DigitSearch`), so there is one search for both texts.
- **The digits of each float come from the function for whole numbers** (`write_digits`, now in `runtime/DigitText.h`). This is more than decision 348 asks: it changes the C code of each float, also without the key. The reason is the price.
  The question whether the output wants short floats made the print of a float to an `io::IO` 2.8 % slower. The old code found the count of the digits with one division for each digit and wrote them with a second one.
  The proof is a comparison with stock Julia: 16,000,000 texts of random floats have no difference, half of them short, and also the 4,900,000 texts of `probe/float-copies-against-julia.jl`.
  The random comparisons `prints` (12 rounds) and `numbers` (4 rounds) have no difference, and the 13 files of `test/adversarial` pass.

## What stays another in Julia

These things also depend on `:compact` in Julia, and the decision is not about them:

- The name of a function has its module only without the key: `Main.own` and `own`. The language has no modules in a print.
- A type whose name has an alias, such as `Vector{Int64}`, shows as `Array{Int64, 1}` with `:compact => false`.
- A key with a value that is no `Bool`, such as `:compact => 1`, throws a `TypeError`. In the language, only `true` has a meaning.

## The steps

- [x] **Step 1:** the digits in the runtime. A comparison of 3,000,000 random floats of each type with `Base.Ryu.writeshortest` of stock Julia has no difference, with the key and without it.
- [x] **Step 2:** the checker, the print of the language and the code.
- [x] **Step 3:** the tests beside stock Julia ([CompactPrintTest.jl](../../test/CompactPrintTest.jl)), and the key in the random comparison `prints`. 58 values, 12,000 lines with random floats and 4,800 random values have no difference.
  The test found a fault of this work: the machine takes each kind of a part from `PART_SHOWN_VALUE` on as a value of an open type, so the short forms stand before it.
- [x] **Step 4:** the documents.
- [x] **Step 5:** the measures. The instructions for one value, on `main` 818b2872d and here:

  | Print | `main` | here | |
  |---|---|---|---|
  | `print` to an `IOBuffer` | 889 | 693 | -22 % |
  | `print` to an `io::IO`, no key | 901 | 731 | -19 % |
  | `show` to an `io::IO`, no key | 824 | 649 | -21 % |
  | `string(x)` | 755 | 559 | -26 % |
  | a value of the type `Any` | 1,013 | 654 | -35 % |
  | a struct with two floats | 3,262 | 3,084 | -5 % |
  | a vector with three floats | 4,697 | 4,189 | -11 % |
  | an output with `:limit` | 925 | 844 | -9 % |
  | `print` to an output with `:compact` | 925 | 1,012 | +9 % |
  | `show` to an output with `:compact` | 848 | 934 | +10 % |
  | a vector to an output with `:compact` | 4,868 | 4,674 | -4 % |

  On `main` the key changes nothing, so the last three rows compare a short text with a full one. A small executable that prints one float has 344,609 bytes on both sides.
  The ten small programs and a round of the compiler: 35 of 45 rows are equal, a round needs 0.07 % more instructions, and the compiler has 0.12 % more bytes. `Fibonacci`, `Mandelbrot` and `TextWork` are one page of 4,096 bytes larger (1.2 %).
  They print no float. The table with the names of the C functions grew by 152 bytes, and their files stood just before the end of a page. `giulia build --small` leaves this table out.
- [x] The join with [the matrices](a-matrix-is-a-type-of-the-library.md): a matrix passes the key on to its elements, and the test has three of them.
- [ ] **Before the land:** the merge with `main`, the seed and the exact run of the joined branch.
