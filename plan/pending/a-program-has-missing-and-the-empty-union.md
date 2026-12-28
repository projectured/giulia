# A program has `missing` and `Union{}`

This is step 4 of [the language takes more code of Julia as it is](the-language-takes-more-code-of-julia-as-it-is.md). The owner approved the step on 2026-12-27, on a branch, without a land and without a push. The branch is
`missing-and-empty-union`. It holds `main` with `computed-constants`, because `missing` is a computed constant, and `fault-place`.

## 1. The problem

The editor uses two forms of Julia that the language does not have. A method with such a form stops the conversion of the editor.

**`Union{}` is the type that no value has.** The editor uses it as a mark for "no document type":

```julia
get_file_format_domain(::TextFileFormat) = Union{}                     # a text file holds no document
make_document_seed(::Type{Union{}}) = ""                               # so its seed is an empty text
make_document_seed(type::Type{<:Document}) = make_default(type)

if get_file_format_domain(format) === Union{}
    ...
end
```

`write_document_file!`, which saves a file, stops for this form.

**`missing` is a value that says "nothing is here".** The editor uses it as a default value that no document can hold:

```julia
target = evaluate_reference(document, path, missing)
if target === missing
    return
end
```

## 2. What stock Julia answers

A script asked stock Julia 1.14 for each line on 2026-12-27. These answers decide the design:

| Question | Answer of Julia |
| --- | --- |
| `typeof(Union{})` | `Core.TypeofBottom` |
| `Union{} isa DataType`, `isa UnionAll`, `isa Union` | `false`, each one |
| `Union{} isa Type` | `true` |
| `Union{} <: Int`, `Int <: Union{}` | `true`, `false` |
| `f(Union{})` with `f(::Type{<:Item})` | calls it |
| the same with a second method `f(::Type{<:Sheet})` | `MethodError`: the call is ambiguous |
| the same with a third method `f(::Type{Union{}})` | calls the third one |
| `f(Union{})` with `f(::Type{T}) where {T}` and `T[]` in it | `Union{}[]` |
| `Tuple{T,Int}` there | an error: a part of a tuple can not be `Union{}` |
| `isabstracttype`, `isconcretetype`, `isstructtype`, `ismutabletype`, `isbitstype` of it | `false`, each one |
| `ismutable(Union{})`, `isbits(Union{})` | `false`, `true` |
| `nameof(Union{})`, `supertype(Union{})` | `MethodError` |
| `missing === Missing()`, `isequal(missing, missing)`, `isequal(missing, 1)` | `true`, `true`, `false` |
| `string(missing)`, `string(Any[missing, 1])` | `missing`, `Any[missing, 1]` |
| `missing == 1`, `missing < 1`, `!missing`, `missing + 1` | `missing` |
| `length(missing)`, `missing[1]` | `MethodError` |
| `if missing` | `TypeError` |
| `Union{Missing,Float64}[1]` | the element is `1.0` |

## 3. The design of `Union{}`

**E1. `Union{}` is the union without members.** The compiler already has unions, and its rules for them hold: each member of `Union{}` stands below each type, so `Union{} <: T` is `true`. `T <: Union{}` is `true` only for `Union{}`.
`Union{Union{},Int}` is `Int`.

**E2. As a value, it has a type of its own below `Type`:** `Core.TypeofBottom`, beside `DataType`, `UnionAll` and `Union`. No program can write this name, as it can not write `Base.CodePointError{UInt32}`.

- *The other way:* the type `Union`. It needs no new type, but `Union{} isa Union` is then `true`, and a method `pick(::Union)` takes it. Both are wrong answers.

**E3. In the text, it stands as a value, in `Type{Union{}}`, and in the braces of an array or of a struct,** such as `Union{}[]` and `Box{Union{}}`. The checker refuses it as the type of a field, of an argument, of a keyword and of a result, and as a part of a
tuple type. No value has this type, so such a place can never hold one. When only the run knows that a `T` is `Union{}`, `Vector{T}` and `Box{T}` have the answers of Julia, and `Tuple{T,Int}` ends the run.

- *The first design* refused it in the braces of each other type too. But a method with `T[]` makes a `Vector{Union{}}` for this `T`, so the compiler has this type in each case, and two rules for one type are harder to learn.

**E4. A call with it selects its method as in Julia.** `Type{Union{}}` accepts fewer types than each `Type{<:Item}`, so it wins. Two methods for `Type{<:Item}` and `Type{<:Sheet}` stay correct, as in Julia: only the call with `Union{}` has no winner, and
it throws a `MethodError`.

**E5. A limit gives no type.** `Vector{<:T}` gives `T` no type for a `Vector{Union{}}`, as in Julia. So `f(items::Vector{<:T}, value::T) where {T}` takes `f(Union{}[], 1)` with `Int` for `T`.

These rules are [decision 275](../../documentation/design/architecture-decisions.md#275-union-is-a-value-with-a-type-of-its-own).

## 4. The design of `missing`

**M1. `Missing` is a struct without fields that the compiler defines,** as it defines `WeakRef`. The run process then knows its description. `missing` is a constant of the library: `const missing = Missing()`.

- *The other way:* a struct of the library with own methods of `==`, `<` and `!`. Their only work is to end the run, and the library has no call that ends the run where no `catch` takes it. It would also need new methods in the direct code of each open `==`.

**M2. An operation that gives `missing` in Julia ends the run,** as the owner decided (P11): "Giulia has no `==` of `Missing` and `Int64` yet, and Julia has one". No `catch` takes this end. When the compiler knows the types, it is an error of the edit.

- This is the way that `==` of a `WeakRef` with an open type has today. An open `==` asks the run process only after it found no method of the program. So the code of an open `==` does not change.
- An operation that Julia does not have either, such as `length(missing)`, throws the `MethodError` of Julia.

**M3. These have the answer of Julia:** `===`, `!==`, `isequal`, `hash` (with another number, as for each value), `isa`, the print, `if missing`, and the change of a number in a place such as `Union{Missing,Float64}`.

**M4. The library gets** `missing`, `ismissing(x)`, `nonmissingtype(T)`, `skipmissing(items)` and `coalesce(values...)`.

**M5. `Missing` is the first type of a union,** and `Nothing` the next one, as in Julia. So `Vector{Union{Missing,Int}}(undef, 2)` holds `missing` two times, and so does an empty field of such a type.

**M6. A second method can take the calls that give a type parameter no type.** Julia writes `nonmissingtype` with these two methods:

```julia
nonmissingtype(::Type{Union{Missing,T}}) where {T} = T
nonmissingtype(::Type{Missing}) = Union{}
```

- *Today,* the compiler refuses the first one: "a call can leave T without a type, and this place uses it". Only the call with `Missing` leaves `T` without a type, and the second method takes this call.
- *With this step,* the first method is correct when the program has a method for exactly this call. An edit that takes the second method away gives the first one the error again. The rule holds for each function and for each union.
- *Stock Julia:* with both methods, `nonmissingtype(Missing)` is `Union{}`. With only the first one, the call reaches it, and the use of `T` throws an `UndefVarError`.
- *The rule stands in no decision of the owner,* only in [language.md](../../documentation/package/compiler/language.md). It changes what the compiler refuses, so the question for the land names it.

**M7. `===` with the only value of a type tells the type of a variable,** as `=== nothing` does today. After `item === missing || return item`, the compiler knows that the result is an `Int` for a `Vector{Union{Missing,Int}}`.

- *Without it,* a loop over `skipmissing(sizes)` gives items of the type `Union{Missing,Int}`, and each value behind `value !== missing` stays open. Step 3 found this.
- *Stock Julia* does the same for each type with one value: `Nothing`, `Missing`, a struct without fields that can not change, and a function. The editor compares 18 times with `missing`, and it has marks of its own, such as `_NOT_REACHED`.
- *It is no new mechanism.* The rule of [decision 102](../../documentation/design/architecture-decisions.md#102-the-checker-knows-the-type-of-a-variable-behind-a-test) asks if the type has only one value, and not if the text has the word `nothing`.

These rules are [decision 276](../../documentation/design/architecture-decisions.md#276-an-operation-that-gives-missing-in-julia-ends-the-run).

## 5. `MethodError(f, args)`

No source file of the editor makes a `MethodError`. Only one test of its kernel does, and this test is about the world age of Julia, which Giulia does not have. So this part has no user now. It needs a field with the called function in each `MethodError`. The
proposal is to leave it out until a program needs it.

## 6. The steps

- [x] **Step 1: `Union{}` in the compiler and in the run process** (E1 to E4). *Done when* each line of the first part of section 2 gives the answer of Julia, with `Union{}` in the text and as a value that only the run knows.
- [x] **Step 2: `Missing` in the compiler and in the run process** (M1 to M3). *Done when* each line of the second part gives the answer of Julia or ends the run, and the code of an open `==` is the same as before.
  - `isequal` of an open value and `missing` needs one more test in the code of an open `isequal`, and only in a program that has own methods of `==` or `isequal`: the run process answers it itself, and does not call the `==` of the program.
- [x] **Step 3: the functions of the library** (M4). *Done when* each one gives the results of stock Julia for random lists.
  - The state of a loop over `skipmissing(items)` is the place of the next item, as in a loop over a vector.
  - `coalesce` of a value of a union has an open result, because the run selects its method, as for `something`. `collect(skipmissing(sizes))` has the type `Vector`, because the run finds the type of the items.
  - Left out, because the editor does not need them: `skipmissing` of a tuple, a set or a dictionary, `sum`, `minimum` and `maximum` of a `skipmissing`, and `coalesce` with more than four values.
- [ ] **Step 4: the documents, the random programs and the measures.** *Done when* the random programs have both forms, and no row of the exact measures is more than 2 % worse.
  - [x] The documents: the language, the library, decisions 275 and 276.
  - [x] The random programs have both forms, and show no difference from stock Julia: `type-parameters` (5 rounds), `executables` (3), `orders` (3), `memory` (8), `operations` (10) and `prints` (10).
    They found the case of a type parameter with a limit in section 7. They also found two methods for which `typeintersect` of stock Julia fills the stack, so the comparison leaves out such a pair.
  - [x] The machine code of an open `==`, `!=`, `<`, `+`, `===` and `isequal` is the same as on `computed-constants`, byte for byte, in nine functions.
  - [ ] The comparison `questions`. It needs 6.5 GB for a process.
  - [x] The seed, equal in two rounds. `CloneTest` passes with 94 % of its limit. `language` and `library` of the folder `comparison`, with the rounds of a land in one process, show no difference from stock Julia.
  - [x] The exact measures (2026-12-28): no row is more than 2 % worse than `main`. The largest real difference is `set --whole` with +1.4 %. `giulia` is 896,536 bytes, which is 4,248 more than with `fault-place`, and the compiler as a file has 8,448 bytes more.
    A round of `DictionaryCopies` needs 1.0 % more instructions. One run had +10.1 % and +9.4 % for an edit with its tests. Three more runs of this branch and of `fault-place` in turn gave equal numbers: these rows sometimes jump by 6 million instructions, also on other branches since 2026-12-28 at 02:00.
  - The merge with `main` found one fault: the print of a union has its order from the compiler since fault 157, and this rule did not know `Missing`. Now `Missing` stands before `Nothing` there too.

## 7. What the question for the land names

Two rules change what the compiler accepts: M6 and M7 of section 4. These programs give another result than in stock Julia, and none of them gives a wrong value:

| Program | Stock Julia | Giulia |
| --- | --- | --- |
| `missing == 1`, `missing < 1`, `missing + 1`, `!missing` | `missing` | an error of the edit, or the end of the run, with the name of the operation |
| `f(Missing)` with `f(::Type{Union{Missing,T}}) where {T<:Item}` and a use of `T` | `T` is `Union{}` | an error of the edit |
| `label == missing` with only the own method `==(a::Label, b)` | a `MethodError`, because the call is ambiguous | calls the method |
| `hasmethod(f, Tuple{Type{Union{}}})` | `true` or `false` | an error of the edit |
| `[Union{}, Int]` | an array of types | an error of the edit; `Type[Union{}, Int]` is correct |
| `min(missing, 1)`, and other functions of the library with `missing` | `missing` | no method |
| `skipmissing` of a tuple, a set or a dictionary, and `sum` of a `skipmissing` | works | no method |

The seed and the land come after the land of `computed-constants`. The land needs a word of the owner of its own.
