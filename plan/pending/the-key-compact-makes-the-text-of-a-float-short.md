# The key `:compact` makes the text of a float short

`print(IOContext(io, :compact => true), 1.23456789)` writes `1.23457` in Julia and wrote `1.23456789` in the language. DataFrames prints its columns with this key, and so does the REPL of Julia for the elements of an array.

The user said on 2026-12-30, 19:14 UTC, "Yes" to way A of the question of the session "Giulia coordinator": as in Julia, at most 6 digits when the output asks for `:compact`. It is
[decision 348](../../documentation/design/architecture-decisions.md#348-the-key-compact-makes-the-text-of-a-float-short). The land needs a word of the user.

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
- [ ] **Step 5:** the measures: the print of 1,000,000 floats with the key and without it, the size of a small executable that prints one float, and the exact rows. The output without the key must not get slower, and a row that is more than 2 % worse goes to the session "Giulia coordinator".
- [ ] **Before the land:** a word of the user, the merge with `main`, the seed and the exact run.
