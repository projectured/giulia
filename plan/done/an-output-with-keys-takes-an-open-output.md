# An output with keys takes an output whose type only the run knows (fault 394)

`IOContext(io, :limit => true)` stopped the compiler with an exception when `io` had no type:

```julia
function show_short(io, value)
    show(IOContext(io, :limit => true), value)
    return nothing
end
```

The checker let `io` pass, because a value of an open type can be an `IO`. Then it looked for `%add_key(Any, Symbol, Bool)`, and `%add_key` takes only an `IO`. `IOContext(io)`, `IOContext(io, other)` and an `io` of the type `Union{Nothing,IO}` had the same fault.

The user said on 2026-12-30, 14:00 UTC: "Yes to all 3". Point 2 of the question was the repair on a branch, without a land.

## The design

- **Three more functions of the language test the value in the run:** `%make_open_output(io)`, `%take_open_keys(io, other)` and `%add_open_keys(io, key, value, …)`. The checker calls them only when it does not know that each value is an `IO`. So a program that works today keeps its code.
- **`%add_open_keys` has a method for each count of the keys,** which the compiler makes, as it makes a `print` with many values. So the call computes the value of each key before the test, as Julia does. A chain of calls, one for each key, would throw too early.
- **A value that is no `IO` throws the `MethodError` of Julia,** with the text `no method matching IOContext(::Int64, ::Pair{Symbol, Bool})`. The run process writes the `Pair{…}` from the types of the key and the value.
- **The text of such an exception names the types of the values in the run.** The machine wrote the names of the call in the text of the language, where each value has the type `Any`: `IOContext(::Any, ::Any)`. The same is true for
  the other functions of the language that throw for a value of an open type, so `nameof(value)` with a number says `nameof(::Int64)` now, as Julia does. A refused call with keywords keeps the types that the caller knows.

Two things are not as in Julia, and [language.md](../../documentation/package/compiler/language.md#the-keys-of-an-output) names them:

- The `args` of this exception hold each key and its value, and no pair. The struct `Pair` belongs to the library, and an output with keys needs no library.
- `IOContext(io, value)` ends the run when `value` is a pair. The compiler refuses a pair with a known type there already: the sign `=>` must stand in the brackets.

## The steps

- [x] **Step 1:** the checker, the three functions and the text of the exception.
- [x] **Step 2:** the tests beside stock Julia, in the run process and in an executable: 22 calls in `test/ShowErrorTest.jl` with an `IOBuffer`, an own output, a union, an output with keys and values that are no output, and the stop for a pair in
  `test/PairTest.jl`. A call that throws gives the first line of `showerror`, because the comparison of two exceptions compares only their types.
- [x] **Before the land:** a seed, the exact measures, and a word of the owner for the land: "I approve all lands and push" (2026-12-30, 17:00). It lands in the branch `joined-language-2`. No row of the exact run is more than 2 % worse than its record.
