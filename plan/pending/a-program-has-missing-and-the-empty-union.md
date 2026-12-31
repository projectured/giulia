# A program has `missing` and `Union{}`

This is step 4 of [the language takes more code of Julia as it is](the-language-takes-more-code-of-julia-as-it-is.md). The owner approved the step on 2026-12-27, on a branch, without a land and without a push. The branch is
`missing-and-empty-union`. It holds `main` of 2026-12-28 with `computed-constants`, because `missing` is a computed constant, and `fault-place`.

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
- [ ] **Step 4: the documents, the random programs and the measures.** *Open:* after the land of `simple-spellings` and a merge with it, a new seed, `CloneTest`, `SeedTest`, the exact measures, and the load of the whole editor, which must have no error. *Done when* the random programs have both forms, and no row of the exact measures is more than 2 % worse.
  - [x] The documents: the language, the library, decisions 275 and 276.
  - [x] The random programs have both forms, and show no difference from stock Julia: `type-parameters` (5 rounds), `executables` (3), `orders` (3), `memory` (8), `operations` (10) and `prints` (10).
    They found the case of a type parameter with a limit in section 7. They also found two methods for which `typeintersect` of stock Julia fills the stack, so the comparison leaves out such a pair.
  - [x] The machine code of an open `==`, `!=`, `<`, `+`, `===` and `isequal` is the same as on `computed-constants`, byte for byte, in nine functions.
  - [x] The comparison `questions`, one round on 2026-12-28: 583,496 answers for 10,090 functions, no difference. A process needs up to 4.9 GB.
  - [x] The seed, equal in two rounds. `CloneTest` passes with 94 % of its limit. `language` and `library` of the folder `comparison`, with the rounds of a land in one process, show no difference from stock Julia.
  - [x] The exact measures (2026-12-28): no row is more than 2 % worse than `main`. The largest real difference is `set --whole` with +1.4 %. `giulia` is 896,536 bytes, which is 4,248 more than with `fault-place`, and the compiler as a file has 8,448 bytes more.
    A round of `DictionaryCopies` needs 1.0 % more instructions. One run had +10.1 % and +9.4 % for an edit with its tests. Three more runs of this branch and of `fault-place` in turn gave equal numbers: these rows sometimes jump by 6 million instructions, also on other branches since 2026-12-28 at 02:00.
  - The merge with `main` found one fault: the print of a union has its order from the compiler since fault 157, and this rule did not know `Missing`. Now `Missing` stands before `Nothing` there too.
  - [x] The merge with `main` 04f3f14b3 (2026-12-29). `main` has now the type of Julia for `[a, b]` with values of two types, and a method of `convert` for each place. Both rules knew only `Nothing` beside another type, and Julia has the same rule for `Missing`:
    - `[1, missing]` is a `Vector{Union{Missing,Int}}`, also when only the run knows the types. The random arrays of [ArrayTypeTest.jl](../../test/ArrayTypeTest.jl) have `missing` now.
    - A place of the type `Union{Missing,Radius}` calls the method of `convert` for `Radius`, as one with `Nothing` does. [MissingTest.jl](../../test/MissingTest.jl) compares 77 calls with stock Julia.
    - The code of `main` that finds an exact code in the block of the methods had the old length of the block. The merge had no conflict there.
    - The library keeps the numbers of `main`. The things of this branch have the numbers from 9001 on.
    - `[Union{}, Int]` is a `Vector{Type}` now, as in Julia.
    - 33 near files pass, with 6,927 checks. The kinds of random comparisons, the seed and the exact measures wait for the land of `simple-spellings`.

- [ ] **Step 5, after the lands of the joined branches: `Union{}` as the type of a result.** The owner decided it on 2026-12-31: "refuse it for now, accept it later as Julia does". *Done when* these forms give the answers of Julia 1.14:
  - `stop_now(text::String)::Union{} = throw(ArgumentError(text))` is correct, and a call of it throws the `ArgumentError`. `Base.return_types` gives `Union{}` for it, so the code after a call never runs.
  - `wrong()::Union{} = 1` is correct for Julia too, and its call throws an `ArgumentError`: "cannot convert a value to Union{} for assignment".
  - A field, an argument, a keyword and a part of a tuple with this type stay errors, as in Julia.
  - Until then, the error of the edit is "`Union{}`: the result of take has the type `Union{}`, and no value has this type". It names the function and the cause. It does not say that a function that never returns is correct without the declaration. This step removes the error.

## 7. What the question for the land names

**The owner decided four things:**

- On 2026-12-26 at 09:12 local time: `missing` is only a mark, and an operation on it stops the program (M2). The words: "yes, missing is only a mark".
- On 2026-12-27 at 11:00 local time: this step, on a branch. The words: "3: yes".
- On 2026-12-30 at 13:20 local time: the rule M7. The words: "Yes, I agree with way A". Way A is the rule as it is on the branch: a test with `===` and the only value of a type tells the type of the variable. The question showed program 2 below, which `main` accepts and the branch refuses. The words do not cover the land.
- On 2026-12-31, in the window of the coordinator: the result type `Union{}` of E3. The words: "refuse it for now, accept it later as Julia does". So this land refuses it, and step 5 accepts it. The words do not cover the land.

M6 has no word of the owner. It is the same as Julia 1.14, checked on 2026-12-31, so it is no question of its own, and the question for the land names it. M6 and M7 also hold for programs without `missing`, so the examples use `Nothing` and an own struct. Each example ran on 2026-12-29 with `main` 04f3f14b3, with the
branch after its merge, and with stock Julia 1.14.

**M6: a second method takes the call that gives a type parameter no type.**

```julia
function get_inner(::Type{Union{Nothing,T}}) where {T}
    return T
end
function get_inner(::Type{Nothing})       # the only call that gives `T` no type comes here
    return Nothing
end
```

| Program | Stock Julia | `main` | The branch |
| --- | --- | --- | --- |
| both methods | `get_inner(Union{Nothing,Int})` is `Int` | an error of the edit: "a call can leave T without a type, and this place uses it" | as Julia |
| only the first method | the same, and `get_inner(Nothing)` throws an `UndefVarError` | the same error | the same error |

M6 only accepts more. No program that `main` accepts gets an error from it.

With both methods, the result is the same as in Julia 1.14, checked on 2026-12-31. With only the first method, Giulia gives the error at the edit, and Julia throws it in the run.

**M7: `===` with the only value of a type tells the type of the variable.** It is the rule that `=== nothing` has today. It goes in both directions:

```julia
struct Absent end

function get_size(size::Int)::Int         # 1
    if size === Absent()                  # never true
        return "a text"
    end
    return size
end

function read_size(size::Union{Absent,Int})::Int    # 2
    if size === Absent()
        first = size                      # `first` is an `Absent`
        first = 0
        return first
    end
    return size
end

function count_bytes(text::Union{Absent,String})::Int    # 3
    if text === Absent()
        return ncodeunits(text)           # no method takes an `Absent`
    end
    return ncodeunits(text)
end
```

| Program | Stock Julia | `main` | The branch |
| --- | --- | --- | --- |
| 1 | `get_size(3)` is `3` | an error of the edit: "the result of get_size(Int) is Int, the value gives String" | as Julia |
| 2 | `read_size(Absent())` is `0` | as Julia | an error of the edit: "first is Absent, the value gives Int; write `first::Any = …` at its first value" |
| 3 | `count_bytes("abc")` is `3`, and `count_bytes(Absent())` throws a `MethodError` | as Julia | an error of the edit: "ncodeunits needs String, text gives Absent" |

- *Program 2 is correct in Julia.* The branch refuses it because a variable with values of two types is an error, as the owner decided on 2026-12-26: "yes, keep it an error, with limit::Any = 1".
  - `main` refuses the same program today when its test is `size isa Absent`, with the same message. So M7 gives `=== Absent()` the effect that `isa Absent` has.
  - With `nothing` in place of `Absent()`, both accept it, because a type joins with `Nothing`.
  - `first::Any = size` and `first::Union{Absent,Int} = size` are correct on `main` and on the branch. The error names the first form.
- *Program 3 has a real mistake,* and the edit now shows it before the run.
- *In ProjecturEd, no method has the form of program 2 or 3* (2026-12-28). The text of the converter for the whole editor with the tests of the platform has 0 errors and 360 warnings with `main` 41dedcc6d. With the branch, it had the same warnings and 3 errors, all from the fault below.
  The struct `Missing` of the converter had another name in this check, because the branch defines `Missing`. The load took 714 s with 2 processors, and up to 5.3 GB.

**An alternative that keeps program 2 valid** (not built; a thought of the coordinator, 2026-12-29): the variable `first` can also hold what `size` can hold. The checker already has two types for each variable, the type of all its values and the type of its value now
([decision 102](../../documentation/design/architecture-decisions.md#102-the-checker-knows-the-type-of-a-variable-behind-a-test)). So `first = size` can give `first` the type `Union{Absent,Int}` for all its values and `Absent` for now, as `first::Union{Absent,Int} = size` does today. The same works for `isa`,
so the language would refuse less than `main`. There are two forms:

- *Form 1: each copy of a variable gets the wide type.* It refuses none of the programs that a trial had: a copy that a closure or a loop reads. But the types get wider in valid code. With `start::Any`, a function has `start isa Int || return 0`, `total = start` and a loop with `total = total + item`. Its result
  type is `Int`, and with the wide type it is `Any`. Then its callers get open calls too, and a number in `total` gets a box. How often ProjecturEd has this form is not counted. I do not propose it, because it makes valid code slower.
- *Form 2: the variable gets the wide type only when its values have two types that do not join,* where the error stands today. A program that is valid today keeps its types and its code. The checker must keep the type of `size` beside the type of the value, for each assignment from a variable.
  - *What it changes:* decision P8 of the owner says that a variable with values of two types is an error, because the error shows a mistake. With `size::Any`, `first = size` and then `first = "none"` would lose this error. With a union, only the types that the text of `size` names join, so the form needs the limit: only for a union, and not for `Any`.
  - *The price for a reader:* the text of `first = size` does not show that `first` is open. `first::Union{Absent,Int} = size` does.
- *The answer of the owner* on 2026-12-30 is the rule as it is, because the error names the form to write. Form 2 is a step of its own, with a word of the owner. It is worth its work when the second load of the whole editor, or a later program, has methods that M7 or `isa` refuses.

**A fault of the branch, repaired on 2026-12-28:** `===` with a local function was refused. Three tests of ProjecturEd have this form.

```julia
function test_same()
    callback() = "a"
    items = Any[callback]
    item = items[1]
    if item === callback      # "test_same() calls itself and has no written result type", also with a written result type
        return true
    end
    return false
end
```

- *Stock Julia* and `main` give `true`.
- *The cause:* `has_only_value` asks if the type of `callback` has only one value. This needs the variables that `callback` captures, and they are an answer about the method that makes it. Here this is the method that the checker checks at the moment, so the question went in a circle.
- *The repair:* a local function tells no type, and so does a struct or a tuple that holds one. Then `item === callback` works as on `main`. A function with a name still tells its type.
- *The tests:* "`===` with a local function" of [MissingTest.jl](../../test/MissingTest.jl) compares 13 calls with stock Julia. With the state before the repair, 7 of its functions are refused. The random programs of `operations` have the case too, as `compare_local(a)`: one round of
  4,000 actions shows no difference. 16 near files pass with 5,299 checks.
- *Not done yet:* the seed, `CloneTest`, `SeedTest`, the exact measures and the second load of the whole editor. They come one time, after the merge with `simple-spellings`.

**The result type `Union{}`.** Julia accepts `function stop_here()::Union{}` for a function that never returns, and the branch refuses it. `main` refuses it too, because it does not have the type. An argument, a keyword or a field with this type is an
error in Julia too: "Tuple field type cannot be Union{}". So the result type is the one difference of E3 from Julia 1.14, checked on 2026-12-31. The owner decided on 2026-12-31 to refuse it for now and to accept it later (step 5).

**How ProjecturEd needs the branch** (the runs of the converter up to 2026-12-28, which has replacements for both forms):

- *One test set of 656 of the kernel* does not pass because of this step alone: the text of `Union{}` is `Never` there. In the last run of the platform, 1,183 test sets of 1,485 pass, and none of the others stops because of this step.
- *What goes away in the converter:* its struct `Missing`, its type `Never` for the value `Union{}`, three replacements of methods for `nonmissingtype`, and one replacement for `Union{}` as a value. On 2026-12-27, before these replacements, 38 test sets of the platform
  stopped at `nonmissingtype`.
- *What gets correct:* with the struct of the converter, `missing == 1` gives `false`. In Julia, it gives `missing`. With this step, it stops with the name of the operation.
- 7 methods that stop today name `Union{}`. Only one of them, a helper of the tests, has no other cause.

**These programs give another result than in stock Julia,** and none of them gives a wrong value:

| Program | Stock Julia | Giulia |
| --- | --- | --- |
| `missing == 1`, `missing < 1`, `missing + 1`, `!missing` | `missing` | an error of the edit, or the end of the run, with the name of the operation |
| `f(Missing)` with `f(::Type{Union{Missing,T}}) where {T<:Item}` and a use of `T` | `T` is `Union{}` | an error of the edit |
| `label == missing` with only the own method `==(a::Label, b)` | a `MethodError`, because the call is ambiguous | calls the method |
| `hasmethod(f, Tuple{Type{Union{}}})` | `true` or `false` | an error of the edit |
| `first = missing` and then `first = 1` | works | an error of the edit, which names the form `first::Any = missing`; only `nothing` joins with another type |
| `return 3` and `return missing` in a function without a written result type | works | an error of the edit; `::Union{Missing,Int}` is correct |
| `min(missing, 1)`, and other functions of the library with `missing` | `missing` | no method |
| `skipmissing` of a tuple, a set or a dictionary, and `sum` of a `skipmissing` | works | no method |

**What the question gives beside the rules:**

- *The count of the methods of ProjecturEd that the rule M7 refuses.* The load of 2026-12-28 found none. The second load comes with the final seed.
- *The rows of the measures.* On 2026-12-28, against the `main` of that day: `set --whole` +1.43 %, `DictionaryCopies` +0.99 %, the first build +0.58 %, and `giulia` 4,248 bytes more. No row was over 2 %. The final seed gives new numbers.
- *A fault of rule M6, repaired on 2026-12-30:* for a type parameter that only a keyword names, as in `f(item::Int; size::T) where {T}`, the branch took the method itself as the second method, and it gave no error. A new test of `main` showed it.
- *A risk:* `CloneTest` used 94 % of its limit on 2026-12-28, and 94 to 95 % on 2026-12-30 on other branches. Its number after the merge with `main` comes first of all. When the lands before this one use the rest, the test does not pass, and only the owner changes the limit.
- *The place:* after `six-gaps` and `simple-spellings`, because the executable of ProjecturEd needs those first.

The land needs a word of the owner of its own.

**The next merge with `main`** comes after the lands of `memory-joined` and `ten-repairs`, so the branch needs only one seed. The local branch `union-merge-trial` has a trial of 2026-12-30 with `main` ed4a9c97b, where all conflicts but the numbers of the library are solved. The rule of `main` for a list from a rule
keeps `Missing` beside the nearest type there, as `Nothing`, and eight test files of `main` use the name `Absent` in place of `Missing`.
