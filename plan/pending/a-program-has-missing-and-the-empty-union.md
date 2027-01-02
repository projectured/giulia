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
  - **The third join holds this step (`joined-language-3-next`, 2026-12-31).** The seed is equal in two rounds, and `CloneTest` passes with 94 % of its limit. MatrixPlaceTest passes as a whole file after its repair, with 26 checks.
  - [x] The load of the whole editor into an empty store, the join against its base 7d9b6f60e: no error and no blocked function on both sides. The join needs 2,150 G instructions (one run), and the base 2,184 and 2,186 G (two runs), so 1.6 % less.
    The largest memory without the pages of files is 4,507 MB with the join and 4,407 MB with the base, 2.3 % more. Nine warnings about an open call of `vcat` are gone.
    The program is a saved one of 2026-12-31 with 841 files. Two things in it needed a new form before the join took it, and each program that `main` saved needs the same:
    - The join prints `Missing` first in a union, so `Union{Bool,Missing}` stands in the file as `Union{Missing,Bool}`. Eight files had such a union, and `load` refuses a file that it would print in another way.
    - An own `vcat` is `Base.vcat` now. The program has a copy of the library in it, with `vcat` as a function of the program. Without the change, the 118 places with `vcat` were errors and blocked 29,168 functions.
  - [x] The loops over a range with a known type cost the same before and after the change of the library in caa14a02a (saved libraries of 5f8423e34 and caa14a02a, one `giulia`, three runs for each kind): 8,954 million instructions for `1:count`,
    9,953 for `1:3:count` and 8,752 for `OneTo(count)`, with less than 0.001 % between the two libraries.
  - [x] Three faults of the join that "Giulia adversarial" found on f5baff228 (2026-12-31), and two more that the search for their causes found. The compiler changes in two files, so the join needs a new seed.
    - Fault 503: `min`, `max` and the functions that call them compared with `missing` by a test that was `false`, so `min(1, missing)` was 1. They end the run now. `argmin` gives the place of the first `missing`, as in Julia.
    - Fault 504: `map` over two tuples with names, or over two numbers, gave a flat list. They give what Julia gives.
    - Fault 505: `Union{}[] == Int[]` was a fault in the server, because the code that selects a method for an element of the type `Union{}` had no instruction in it, and LLVM refuses such a function. No call has a value of this type, so the code
      is a stop now, as the one of the read of an element without a value.
    - A change of a value into `Union{}`, as in `push!(Union{}[], 1)`, threw a `MethodError`. It throws the `ArgumentError` of Julia now, `cannot convert a value to Union{} for assignment`, in the open code and in the exact code.
    - `sum(Union{}[])` was `0.0`, because `Union{}` stands below each type of numbers. `sum`, `prod`, `reduce`, `foldl`, `foldr` and `mapreduce` throw the `ArgumentError` of Julia now. 82 calls with `Union{}[]` and `Any[]`, with known and with open
      types, give what Julia gives, or the run ends. Four small differences stay: the text of the exception of `zero(Union{})`, the end of `one(Union{})`, the type of the empty list that `findall` gives, and `maximum(abs, Any[])`, which throws an
      `ArgumentError` where Julia throws a `MethodError`.
    - `"a" < missing` in the exact code of a method with type parameters threw a `MethodError`, which a `catch` takes. It ends the run now, as the same comparison in an open method.
    - `map` over two matrices or two characters gave a flat list too. Julia gives an array with their shape. The library has no such `map` yet, so the run ends and says it.
    - The random comparisons `library` and `operations` have `missing`, `Union{}[]`, and `map` over tuples with names, numbers, characters and matrices now, so they find such a value themselves.
    - Not done: `floor(missing)`, `any([missing])` and other functions throw a `MethodError` in place of an end. This is a part of fault 510, which has a plan of its own.
  - [x] Twelve calls of fault 510 end the run, on 2026-12-31. A join of two changes brought them: a called type that only the run knows finds its constructors, and the call of `Symbol`, `Set` or `Dict` with values that only Julia takes threw a
    `MethodError`, which a `catch` takes. For example, `make(Symbol, "a", 1)`, `make(Set, "aba")` and `make(Dict, 1 => 2, "a" => 4.5)`. They end the run now, as each other form that Giulia does not have.
    - The run knows `Symbol` by its kind, and `Set` and `Dict` by their names, because they are types of the library. So `Set(value)` by its name ends the run too when only the run knows the type of the value and the library has no constructor for it.
    - In a store, the long number of a thing stands in the place of its name, so the run process can not compare names. The compiler gives the block of methods a mark, as it does for `map`. The first form of this work compared the names in the run
      process, so it had no effect in a store. The test runs in a store with the library now.
    - The price is less than 400 bytes of code in `giulia` and in the run process of an executable.
    - Not chosen: the constructors that are missing, such as `Symbol(values...)` and a `Dict` from pairs of more than one type. They are the better answer and belong to the plan of fault 510.
  - [ ] The records of the exact measures. On 4f694f170, 38 rows are worse than their records by more than their step, and two are better. Three rows of them are more than 2 % worse than the record of the base:
    `DictionaryCopies` with 14.0 % (fault 489, by chance), the largest memory of the compiler as a file with 3.1 %, and one of the two rows for an edit of an older program with 3.9 %. This last measure has two values, about 157 and 163 million
    instructions: on 8c1c1d833 the row with 20 edits had the larger one, and on 4f694f170 the row with 1 edit. The records wait for the word of the owner, because many rows are more than 2 % worse than `main` with the two lands before.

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
  - *What it changes:* decision P8 of 2026-12-26, which decision 384 replaced on 2027-01-01, says that a variable with values of two types is an error, because the error shows a mistake. With `size::Any`, `first = size` and then `first = "none"` would lose this error. With a union, only the types that the text of `size` names join, so the form needs the limit: only for a union, and not for `Any`.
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
| `g(Dot(1), Union{})` with `g(x, ::Type{Union{}}) = 1` and `g(x::Dot, y) = 6` | 1 | the error "is ambiguous" |
| `h(Ring)` with `h(x::Type{T}) where {T} = g(T)` and only `g(x::Type{Dot}) = 1` | a `MethodError` | the end of the run, which a `catch` does not take: "there is no g(Type{Ring})" |

**What the question gives beside the rules:**

- *The count of the methods of ProjecturEd that the rule M7 refuses.* The load of 2026-12-28 found none. The second load comes with the final seed.
- *The rows of the measures.* On 2026-12-28, against the `main` of that day: `set --whole` +1.43 %, `DictionaryCopies` +0.99 %, the first build +0.58 %, and `giulia` 4,248 bytes more. No row was over 2 %. The final seed gives new numbers.
- *A fault of rule M6, repaired on 2026-12-30:* for a type parameter that only a keyword names, as in `f(item::Int; size::T) where {T}`, the branch took the method itself as the second method, and it gave no error. A new test of `main` showed it.
- *The attack of 2026-12-31 on the joined branch, repaired there:* 153 types of the library were called with 0 to 3 values of 12 kinds, and with one value of 40 other forms, as values that only the run knows, and each result was compared with Julia (13,088 and 6,120 calls). 38 types of the library take more values in Julia. Their call threw a
  `MethodError` that a `catch` takes, so a program could go on with a wrong answer. Now the run ends there (`FEWER_NAMES`). The rest of the differences: both throw, with another type of exception (`BitVector(1)`), or the text of the value is another one (`ComposedFunction`, `Ref`, `Event`).
- *Constructors that take each value and fail behind their first call, repaired there:* `BitVector(1)` and `Dict((1, 2))` with a type that only the run knows threw a `MethodError` about a function of the library. `BitVector`, `BitMatrix`, `SystemError`, `IOError` and the periods take only the values
  that they can use now, so the run ends for each other value. A `Dict` from a tuple with other entries, or with entries of more than one type, gives what Julia gives, or the `ArgumentError` of Julia. An entry is each value that gives two items, such as `"ab"`. A `BitVector` has a list of its own; before, it shared the list of its call.
- *An edit that takes a type away gave a fault in the server (fault 512), and it is on `main` too:* the program kept a question about an exact code for a closure and this type. The comparison `library` met it in its third round. The repair of the fourth join is here now, with its comparison `lost-types`.
- *`const A = ScopedValue(x::T)` took `T` as the type of the constant.* The comparison `reader` found it. The parser refuses the form now, as it did for a literal value.
- *29 calls of the attack end the run in place of the right `MethodError`,* because Julia has no constructor for them either, and the run process does not know which values the constructors of Julia take. With values that only the run knows: `Date` and `DateTime` with `("ab", 1)`, `(1, "a")` and `([1], 1)`; `Dict`
  with `(1, 2)`, `(1, 2.5)`, `("ab", 1)`, `(1, "a")` and `([1], 1)`; `Regex` with `(1, 2)`, `(1, 2.5)`, `("ab", 1)`, `(1, "a")` and `([1], 1)`; `SubString` with `(1, 2)`, `(1, 2.5)`, `(1, "a")` and `([1], 1)`. The end is loud and names the reason. The constructors of Julia in the library make these calls right,
  which is a part of the plan of fault 510.
- *Lists from collections without an element, repaired there:* `collect`, `unique` and `Set` of a rule, a `take`, an `enumerate` or a `zip` have the type of the items in Julia, also when they are empty. A list from a rule over a `Union{}[]` is a `Union{}[]`, as in Julia.
- *Differences that stay, from 1,280 calls with the iterators:* `collect(x for x in Union{}[])` is an `Any[]`; `pairs("ab")` gives a `Pair{Int,Char}` in place of a `Pair{<:Any,Char}`; the item type of `partition` is `Any`; a tuple gives the types of the items that it has; and `collect(enumerate(matrix))` is a
  list, where Julia makes a matrix. The last one gives another shape with no message, so it needs a check or the matrix.
- *Three faults that the test run of 2026-12-31 at GitHub and more seeds of the comparisons found, repaired there:* the comparison `printer`, seed 4000 (fault 530), `operations`, seeds 1004 and 1009 (fault 531), and `printer`, seed 41036 (fault 540).
  1. The parser took `items[a;] = 1` and `[a; b] = c`, which Julia refuses. A joined list has the form of a call since this branch, so the parser read the left side as the name of a new function. It refuses both forms now.
  2. A text with a `Union{}[]` as its places, as in `text[places]`, gave a `MethodError` that a `catch` takes. Julia gives the text `""`. The run ends there, as for the other lists of places that an open call of a text does not have, and also for a
     `SubString` and a type of the program below `AbstractString`.
  3. The printer wrote `-((b, a)[1;])` without the outer parentheses, and `-(b, a)[1;]` is another program.
- *A block before the `:` of a range lost its parentheses in code for a macro (fault 545, seeds 42005 and 42012 of the comparison `printer`), repaired there; `main` has it too:* `(if a … end):2` as a statement got the text `if a … end:2`, which the reader refuses. So a `save` wrote a file that no `load` takes.
- *A comment before the `)` of a macro call in parentheses left its definition (fault 549, seed 43033 of the comparison `printer`), repaired in the fourth join on 2026-12-31; `main` has it too:* in `(@n(b)`, a line with `# two` and a line with `)`, the comment went to the next definition, and behind the last definition it was lost.
  The call ends before its `)`, so the walk over the notes did not reach the comment. It stands above the call now, as a comment between the parts of the call.
- *An edit with a choice in a default value gave a fault in the server (faults 399, 514 and 544), repaired there on 2026-12-31:* a choice such as `size > 1 ? size : 5`, or a `&&`, in the default value of a local function, or of a method that has a closure, ended the request with "the index 0 is outside". The program stayed as it
  was. The search for the variables of a closure did not open a scope for the default value, in which the choice has a variable of its own. A quarter of the converted ProjecturEd met it. The repair of the fourth join is here now, with its tests in `DefaultClosureTest` and `adversarial/ChoiceInDefaultOfLocalFunction`.
- *An edit that takes a struct away gave a fault in the server (fault 536), repaired on 2026-12-31; `main` has it too:* the store kept an exact code whose type has a closure in the braces, such as `wrap` for a `Gone` with a closure, and the edit took the struct `Gone` away. The checker asked for the layout of the type before it knew that
  the type exists. It asks after this check now. The comparison `library` with the seeds 4002 and 7002 found it, and the repair comes from the branch of the macros.
- *A line `precompile` for a method that gives back a closure ended the run with signal 11 (fault 548), repaired on 2026-12-31; `main` has it too:* the exact code of the line makes a closure with a type and a layout of its own, and the result type of a call that selects its method in the run named only the closure of the general code. It names both now.
- *The code of an open call read the name of its type (fault 559), repaired on 2026-12-31; only the third join had it:* the mark for a type for which Julia has more constructors, such as `Set`, asked for the name of the type. So a new name of `Pack` computed each code with an open call of `Pack{Int}` again. No answer was wrong.
  The mark reads the role of the name now, which is `fewer` for these types. The comparison `binder` with the seed 1007 found it (2a1c75b90 in the third join, aef5d8ed8 in the fourth).
- *`eltype(pairs("ab"))` is `Pair{Int,Char}` in the third join, and Julia gives `Pair{<:Any,Char}`.* The fourth join has no method for it (3327601d2), so the value is right again when it lands.
- *A merge with what it uses was dear, repaired in the fourth join on 2026-12-31; `main` searches in the same way:* for each definition that comes, the merge read the block of each open call again, such as the block of `iterate(x::Any)` with an entry for each method. Hundreds of definitions reach the same blocks.
  The library of the fourth join has many more methods of `iterate`, `length` and `eltype`, so the merge of `startswith` needed 33.7 G instructions in place of 18.8 G in the third join. A merge keeps what each slot calls now (`KnownCalls`), and it needs 15.1 G (35f2a9f72).
- *A merge with what it uses left out a method with an array, a tuple or a function among its arguments; only the fourth join had it, for three hours on 2026-12-31:* c545d583e (1bd1513fb) gives `Vector`, `Tuple` and `Function` a list of names. The search of a merge took a list that is not empty as a type of the program,
  so `weigh(items::Vector{T}) where {T<:Own}` waited for a type that no search reaches. It asks for a struct or an abstract type of the program now (b20ce8cc9). `ReachedMethodMergeTest` found it. The other four readers of the list ask only if two names are apart, where an empty list means that all types are compared.
- *Two edits of one program at the same time gave their new definitions the same place in the file (fault 556), repaired in the fourth join on 2026-12-31; `main` has it too:* the start of an order key has more digits by chance. `set --whole` needs 0.75 % more instructions, and `show` of the whole program 0.69 % more.
- *Other repairs that came into the fourth join on 2026-12-31:* 533, 534 with 557 (`run_code`), 553 (a type below a union decides nothing between two methods) and 554 (two methods whose types have two texts of the same types are an error). 554 costs 0.9 % more instructions for the load of the library.
- *A `VersionNumber` from a text (fault 562), repaired in the fourth join on 2026-12-31:* Julia 1.14.0-rc2 reads a version in another way than 1.14.0-beta2, and the tests at GitHub have rc2. Giulia reads the text as rc2 does. The test has a fixed answer for the calls where the two versions of Julia differ (04e750740).
- *A constructor with a name for a type in its own braces (fault 561), repaired in the fourth join on 2026-12-31; `main` has it too:* with `const Name = Int`, no call found `Box{Name}(size::Int)`, and beside a method of `Box{Int}` there was no error. It is the constructor of `Box{Int}` now, and two such methods are an error (0716ddf11).
- *A closure in a later value of the head of a `let` (faults 537, 542, 543 and 563), repaired in the fourth join on 2026-12-31:* in `let size = 1, width = V`, a closure in `V` shared a variable with the block, and gave a wrong value with no message. A `let` with more than one variable is read as nested `let`s now, as in Julia.
  `LetValueTest` compares 11 forms with 10 kinds of values, and 120 random programs, with stock Julia (1745f4aa3).
- *A call in the run did not see a name for `Type{Dot}` (fault 564), repaired in the fourth join on 2026-12-31 (686ae60df); `main` refuses the constant, so it gives no wrong value:* with `const Kind = Type{Dot}`, `g(kind::Kind) = 1` and `g(kind) = 2`, the call `g(hide(Dot))` gave 2, and Julia gives 1. The constant had an error, and it blocked no method that uses the name.
  The constant is accepted now, and `can_name_selecting_type` reads the meaning of the names in a slot. The name has the error of the type itself at each place where the type can not stand.
- *`const Change = typeof(double)` is no name for a type yet (fault 567), open:*

  ```julia
  double(x) = 2 * x
  const Change = typeof(double)
  apply(change::Change) = 1        # there is no type Change
  apply(change) = 2
  apply(double)                    # Julia: 1; Giulia: 2, with the error above at the method
  ```

  The written type `change::typeof(double)` is right. The reader makes a computed constant of the value of `Change`, because it can not tell this from `const Change = typeof(SIZE)`, which is the type of the value of another constant and works as a value now. So the text
  alone does not decide it: the constant is a name for a type when `double` is a function, and an edit of `double` can change that.
- *An empty list from a rule has the type `Any[]` where only the call knows the type of the items (fault 568), open; it waits for a decision of the owner:* with `twice(l) = [x * 2 for x in l]`, `twice(Int[])` is an `Any[]`, and Julia gives an `Int[]`. It follows from decision 288. The question is on the local branch `empty-list-question`.
- *A constructor with a keyword for a type that only the run makes (fault 615), repaired on 2027-01-01 for the join after the fifth; the run stopped there before:* `Box{K,V}(value; size = 1)` in a general code calls the type as a value, so the entry of the type for keywords takes the call.
  Its result has the type `Any` for the compiler. A call in a loop needs 3,670 instructions, and the same call without a keyword 708, because the run puts the keywords into one list and looks for each of them by its name. An entry for each written list of names removes this. It needs a new kind of row in the store, so it is a later step, for the day when a real program has such a call in a hot loop.
- *A word at the start of a pattern that says what ends a line (fault 617), repaired on 2027-01-01 for the join after the fifth; the pattern was an error before:* `r"(*CRLF)^Cookie: .+$"m`, which HTTP.jl has. The library knows each word of PCRE2 for the end of a line, and the words that change no result.
  1,533 calls of `eachmatch` and `replace`, most of them at random, have the results of Julia. A word such as `(*SKIP)` stays an error that names it. With the words, the random patterns of `PatternTest` have another order, and they showed a second fault: a `-` behind a set by its name, as in `[[:alpha:]-z]`, was no error.
- *The same constructor with a list of values (fault 620), open; the run stops with a message:*

  ```julia
  struct Row{K,V}
      pairs::Any
      Row{K,V}(first::K, pairs::Pair{K,V}...; size = 1) where {K,V} = new{K,V}(pairs)
  end
  struct Item
      value::Any
  end
  make_row(first::Pair{K,V}, other) where {K,V} = Row{K,V}(first.first, first, other; size = 2)
  make_row(Item(1 => 'a').value, 1 => 'b')        # Giulia: a call of a type that only the run knows is not in the language yet when its constructor takes any number of values
  ```

  It is the same without the keyword. A constructor without `...` takes its values, also beside such a one.
- *`current_exceptions()` (fault 616), open:* the way and its price are in [a-program-knows-the-exceptions-of-its-catch-blocks.md](a-program-knows-the-exceptions-of-its-catch-blocks.md).
- *`explain` and an instance stop at a value of such a type (fault 618), open:* with `wrap(value::T) where {T} = Box{T}(value)`, a program runs `wrap(Item(1).value)` in a test and in an executable. `giulia explain` of the test and `giulia evaluate` in an instance stop with *a type that no code of this run names … is not in the language yet*.
  The half of the instance and of `giulia run` waits, as the owner decided on 2026-12-31 ([an-instance-asks-the-server-for-a-type.md](an-instance-asks-the-server-for-a-type.md)). For `explain`, the ways wait for an answer of the owner.
- *Small gaps that the tool server showed (fault 619), repaired on 2027-01-01 for the sixth join, each was an error of the edit or a message:* `isnumeric('1')`, `Vector{UInt8}("ab")`, `write(io, 1:2)`, and `eltype(1 => 'a')`, which is `Union{Char, Int64}`. `Lines(["a"])` with `const Lines = Vector{String}` works since the fifth join.
  Two gaps beside them stay open, each with a clear error: `write(io, ['a', 'b'])`, and `collect(1 => 'a')`, which has the type `Vector{Any}` and not `Vector{Union{Char, Int64}}`.
- *The attack of 2026-12-31 on the final code of the fourth join (8a637ea76) found no wrong value without a message:* 270 calls for 554 and 561, 261 heads of a `let` for 563, 2,111 calls for 564 (8 differ, all of them fault 567), 112 random edits with 6,022 tests, and 400 random sessions with 1,592 texts.
  It found the two differences with a message that the table above has. Random merges did not run on this code. The last 65 of them ran before the repairs 561 to 564, which change the compiler and not the merge.
- *The rename of a field with 1000 open uses costs 5.9 % more instructions than on `main`:* 80.7 M on `main`, 78.4 M in the third join and 85.4 M in the fourth. The repair of 554 is the cause: it reads what is inside of a union for each type of an argument. A short test before this read comes with the fifth join.
- *A gap that `main` has too:* an open call of `view`, `deleteat!`, `checkbounds`, `splice!` or `permute!` with places in a list of another whole type, such as `UInt8[1]`, throws a `MethodError`, and Julia has a method. The call with known types is an error of the edit. It belongs to the plan of fault 510.
- *A risk:* `CloneTest` used 94 % of its limit on 2026-12-28, and 94 to 95 % on 2026-12-30 on other branches. Its number after the merge with `main` comes first of all. When the lands before this one use the rest, the test does not pass, and only the owner changes the limit.
- *The place:* after `six-gaps` and `simple-spellings`, because the executable of ProjecturEd needs those first.

The land needs a word of the owner of its own.

**The next merge with `main`** comes after the lands of `memory-joined` and `ten-repairs`, so the branch needs only one seed. The local branch `union-merge-trial` has a trial of 2026-12-30 with `main` ed4a9c97b, where all conflicts but the numbers of the library are solved. The rule of `main` for a list from a rule
keeps `Missing` beside the nearest type there, as `Nothing`, and eight test files of `main` use the name `Absent` in place of `Missing`.

## 8. The state of the third and the fourth join on 2026-12-31

**Both joins are on `main` since 2027-01-01 18:51,** as parts of the fifth join (fa47fe0ff, 39 of 39 jobs green). They had no land of their own. The user said "yes, land and push the fifth join". The rest of this section is the state before that land.

Both joins are finished, and nothing of them is on `main`. The land of each one needs the word of the owner. The third join goes first, then the fourth.

| | Third join | Fourth join |
| --- | --- | --- |
| Branch | `joined-language-3-next` | `joined-language-4-next` |
| Commit with the tested code | 2e6213676 | bd46b0ca9, with the seed of 8a637ea76 |
| Complete run at GitHub, with 69 comparisons | 53032249412, all 39 jobs green | 53045885464, all 39 jobs green |
| `main` in it | ea2179d93 | ea2179d93 |

The runs tested a merge with `main`, and its content is equal to the content of the commit in the table. The later commits of the fourth join change only this plan and three rows of `measure/record.tsv`.

**The rows of the exact measures that are more than 5 % worse than on `main`.** The words of the owner on 2026-12-31 are "I accept 5% changes", so these 26 rows need an answer of their own. In the third join, 22 of them are above 5 %. The third join was measured on 2e6213676 and the fourth on 8a637ea76. The commits after 8a637ea76 change only tests, a helper of the tests and this plan.

| Row | Third join | Fourth join |
| --- | --- | --- |
| the size of `giulia` | +11.7 % | +14.1 % |
| the small run process in `giulia` | +10.1 % | +15.1 % |
| the files of the programs (15 rows; `DictionaryCopies` has its own row) | +9.1 to +10.7 % | +13.6 to +15.5 % |
| the file of `DictionaryCopies` | +6.9 % | +10.6 % |
| the compiler as a file (2 rows) | +7.1 % | +11.8 % |
| the machine code of the compiler as a file | +6.7 % | +11.5 % |
| the seed in git | +6.8 % | +10.9 % |
| functions that the first build of the compiler compiles | +4.8 % | +9.6 % |
| a build without an edit, instructions | +4.3 % | +9.0 % |
| a build after an edit of one function, instructions | +3.1 % | +6.5 % |
| a rename of a field with 1000 open uses, instructions | -2.8 % | +5.9 % |

**What is left for the lands:**

1. The third join: when `memory-joined` is on `main`, merge `main` once and keep the seed of the join, if the merge changes no source of the compiler, the server or the parser. If it changes one, the join needs a new seed. Then write the records.
2. The fourth join: it has the whole third join since the merge of 2e6213676, so the land of the third join gives no conflict in the seed. The merge keeps the seed of bd46b0ca9, because no source of the seed changed. It took three records of the third join.
   When `main` has more than the third join, merge `main` once, under the same condition for the seed. Then write the records.
3. The records of both joins come only at the land, with `--owner` and one reason for each group of rows. The rows of the table above need the word of the owner first, so the fourth join has the records of the third join until then.
4. The fourth join has fault 668, because aad672ae2 is in it: a server in Giulia stops when a program has an own `Base.xor` without a value beside `xor(list...)`. The repair 882f16fab is not in this join, because it changes a source of the compiler, so the join would need a new seed and a new complete run. The fifth and the sixth join have the repair. The text for the land of the fourth join names the fault. The third join does not have it.

## 9. The sixth join on 2027-01-01

**The sixth join is on `main` since 2027-01-02 00:35,** as 200e2a7c2. The user said "yes, land and push the sixth join when it's green" on 2027-01-01. The last complete run was red only because `reports` used more memory than its limit, and the user said
"yes, raise the limit to 8,000 MB and push now to main". So the push had no green complete run before it. The rest of this section is the state before that, and its end has the last four runs.

The branch `joined-language-6-next` has the fourth join and the parts of other sessions that came after it. The branch `joined-language-6-both` has the fifth join too, and it is the source of the seed and of the land. It has no seed of its own yet. The branch `joined-language-6-trial` has a seed of one round for runs at GitHub, and no measure comes from it.

**The first complete run at GitHub,** 53127245773, tested 87a64deb2 with the trial seed. 11 jobs were red. The last column names the test that finds the cause on this computer before a run.

| Job | Cause | Repair | The test here |
| --- | --- | --- | --- |
| `library`, seed 7003 | fault 668: the server stops with "the index 0 is outside" in `set program --whole --all`. The code for `xor(list...)` (aad672ae2) needs the value of each call, and an own `Base.xor` without a result gave none | the run stops at such a list with a reason of its own | `LanguageListTest` |
| `language`, seed 7001 | fault 668 | as for `library` | `LanguageListTest` |
| test files 1 of 15 | `GeneralAnswerServerTest`: fault 653, the count of the blocked functions after a load | bf05ae84c, the version of the trial run of the fifth join | `GeneralAnswerServerTest` |
| test files 2 of 15 | `LibraryOutsideTest` reads a group of the library that uses `range.gl`, and its list of groups did not have it | 42e385df6 | `LibraryOutsideTest` |
| test files 3 of 15 | `LoadTest.gl` expected a wrong number of a program, and `CollectTest.gl` counted rows of answers without a state, which `collect` deletes since fault 573 | 937249d70 | `ServerSaveProgramTest` |
| test files 6 of 15 | `ProcessTest`: the list of groups, as in job 2 | 42e385df6 | `ProcessTest` |
| the same job, `patterns`, seed 1006 | fault 669: PCRE2 10.50 finds no line start directly behind a line end where a search starts ([issue 1209](https://github.com/PCRE2Project/pcre2/issues/1209)). The Julia at GitHub has 10.50, and the one on this computer has 10.49 | 53d4a3bdb: the difference has a known cause, only for this version and only when stock Julia gives the answer of Giulia for the same pattern with its line starts in another form | `PatternTest`, which gives the version to the check |
| test files 7 of 15 | `ListConstructorTest`: a call of a type that only the run knows works now when its constructor takes a fixed number of values | 0985bf600, 937249d70: six of the seven calls are in the comparison with stock Julia, and the seventh still ends the run | `ListConstructorTest` |
| test files 9 of 15 | `PatternTest`: fault 669. `ReaderComparisonTest`: behind `...` in a row, a sign with a space on both sides starts the next value in Julia, so `[a... + c]` is `[a... +c]`, and here it did not | 53d4a3bdb, 8fbfad39a | `PatternTest`, `ReaderComparisonTest` |
| test files 14 of 15 | `StopTest`: `fetch` of a value that is no task gives the value since 086099fc0, and the test had it as an example of a stop | ac7961e7d | `StopTest` |
| test files 15 of 15 | `ParseCodeTest`: `is_same_tree` was in a file that the parser as a library does not have | e640f9f2e | `ParseCodeTest` |
| `reader` with `program-changes` | `[a... + c]`, as in test files 9 | 8fbfad39a | `ReaderComparisonTest` |

**Three more faults of 2027-01-01.**

| Fault | What occurs | State |
| --- | --- | --- |
| 671 | after a rename of a field of a struct with a type parameter, old code that still runs threw a `FieldError` for a value of an open type. The parts 051a94401 and c45f6b742 made it | b987671e7: each older version keeps the names of its fields. Test: `FieldNameChangeTest` |
| 674 | a call of a value, such as `f(7, 2)`, ends the run when an own method of the function with the same count of arguments gives no value, also when another method takes the values. It is the rule of decision 131 | a limit in `language.md`. Nothing is built |
| 675 | `xor(a, b, c)` was an error, and Julia computes `xor(xor(a, b), c)` | the checker joins the values when no own method takes all of them. Test: `LanguageListTest` |

**The parts that came after the trial seed of the sixth join.** None of them is in this seed.

| Part | Commit | State |
| --- | --- | --- |
| `forms-of-the-print-of-julia`: `haskey(io, key)`, `UnitRange(x)`, `printstyled`, a loop over `io.dict` | ef7ce5590 | merged, 163cc3e96 |
| `an-element-becomes-empty`: `_unsetindex!`, a longer `resize!`, `sizeof`, `sizehint!` of a dictionary, fault 681 | 32d059994 | merged, 1b120410d. Its helper keeps the number 150, because no other branch uses it |
| `forms-of-the-parser-of-julia`: `isgraphemebreak!`, faults 676, 678, 679 and 684 | 1542f327b | merged, 13b786b3c |
| `forms-of-the-tool-server`: `repr` with a context, the type `Text` | be337918e | merged, 1c172b191 |
| `editor-forms`: fault 673, `~` as a function with one value | 0c2d20a17 | merged, 95ebba98d. The parser changes, so the 42 rounds of `reader` belong to the final check |
| `gaps-of-the-last-stops`: fault 682, `$value` in a task, a type at the first assignment of an argument, `NTuple{4,UInt8}(values)`, small functions of the library | ba1ad75d5 | merged, 94376d27d |
| a call that leaves out a default value has the written result type of its method: fault 688 | 16081f3b6 | merged, ee3862d1d |
| `functions-beside-the-library`: `Text` has one method of `show` | 1fe21656d | merged, 7672f9e34. be337918e made an executable beside the library 29 functions larger, and `ExecutableSlotsTest` permits 25. Now it is exactly 25, so each new type of the library with a method of `show`, `==` or `hash` needs this test |
| `space-behind-a-dotted-sign`: no space stands before the list of `.-(a, b)`, fault 696 | 254959d1e | merged, f7d98a4c9 |
| `tilde-in-the-comparison`: the comparison of the readers knows `~` with one value, and `[a ~b]` and `[a -1 [b]]` are as in Julia, faults 694 and 695 | 9c284f4c6, 3dd8b333c | merged, 9537510ea and the merge after 0aed73ef4. The first state made `ReaderComparisonTest` and `ReaderProgramTest` red: the printer wrote `[a (-1) [b]]` without its parentheses, and two counts of the comparison were wrong. 42 rounds of `reader` are green on 3dd8b333c |
| `ProcessServerTest` has the programs that a server, an instance and an executable start | 0f558cdc3 | `ProcessTest` needed 97 % of its limit, and it needs 59 % now |
| the key of the prepared store has the server of the build | f3692d87e | A build keeps the numbers of its functions from the build before it. So the same files can give another compiler hash, and the tests took a store of the other one |
| `types-with-parts-of-the-run`: a tuple type, a union, a new list and a type behind a variable take a type that only the run knows, fault 670 | 9af67c941 | merged, 65e928138. `TupleTypeTest` needed 84 to 97 % of its limit, so `TupleTypeUseTest` has a part of its checks (0aed73ef4) |
| `editor-forms`: the guide and a test for `Vector{Pair{Symbol}}` | edabdd766 | merged, f20ccc817 |
| the comparison `program-changes` gives structs, fields and a function new names | 83ea143f8 | merged, a01fb4002 |
| `tests-after-a-collect`, fault 665 | | not ready |
| the last source of the fifth join, with the faults 653, 685, 668 and 597 | 3f30cb279, 7444a1c59, 4bef785ae | merged. `compiler/NeededSlots.gl` needs both sides: the rules of 653, and the walk of fault 631 that reads each answer one time. `LanguageListTest` keeps the text of the sixth join, although git shows no conflict there. 27 test files, `servers`, `store` and `program-changes` are green. An edit beside an error that stops 2,000 functions needs 0.7 % more instructions. The price in the complete editor is open |

**The second trial run at GitHub,** 53148104588, tests 2f425df40 with a new trial seed (e48064f6e). 34 of 39 jobs are green. `green` is red because four other jobs are red:

| Job | Cause | Repair | The test here |
| --- | --- | --- | --- |
| test files 5 of 17 | `CollectionSizeTest`: its table has each type of the library with a method of `Base.iterate`, and `SimpleVector` had no entry | 3ab473c13 | `CollectionSizeTest`, for each new type of the library with such a method |
| test files 3 of 17 | `FirstCallTest`: one of its 15 checks gave no "passed" (fault 687). On a slow machine, a check called the hook of `run_code` before its first call | e569e2be2, 1d86eca38 and 010dcd2a9, merged as 54f7d9f08, e91fb1d88 and 0a5e0ee90. The third commit is for three cases of an attack: the hook gets no first call in a `finally`, in `disable_sigint`, or after the end of its code | `FirstCallTest` |
| `reader`, seed 1011 | 897 of 1,000 random programs with macros were valid, and the comparison needs 900. The random programs had `@goto again` without a label, so both languages refused more of them | 0bf3eeab5: each random jump has its label. The 42 seeds have at least 922 valid programs now, and 935.6 in the mean | the 42 rounds of `reader`, for each change of `test/RandomMacro.jl` |
| `types` | a request of `RequestTest` ends with an `UndefVarError` in Julia, and the comparison takes only requests with a value | d082f3fd7: the request stands in the list that the comparison does not run, and one with the same jump has a value | `types`, for each change of `test/RequestTest.jl` |

**Two repairs of the merges after this seed:** `library/numbers` needs its lines in the order of the numbers, and a union of two versions does not keep it (35b8af15e). The reader calls `list_keywords` and `find_missing_keyword` since be337918e, so both functions are in `compiler/Node.gl`,
which the parser as a library has (09083dcb9).

Before the final seed, the `set` of one small function in the library needs a measure on the whole join. With 0aa833c10 alone it is 1.2 % slower. The small changes of all parts together must stay within 5 %.

**An old store can have a method that the reader refuses now.** The library before 7c191ec4f has `Base.getindex(kind::Type)`, and since e32c4fc2a (fault 645) the reader takes only the method of the new library. When a server of this join opens such a store, each request fails with "a fault in the server: the source of a slot is not one definition".
This occurs only with a store without its own server, such as one of the tests. A store that a clone made keeps its server, and a newer version needs a new store. The local branch `old-definitions-get-an-error` gives the method an error in its program instead. It is not part of the join yet.

**How the list of the near files of a change is made now.** Six of these files were red because no list of near files had them. So the list has each test file that names a changed function or a changed field of an answer. It has `ParseCodeTest` for each change of a file that the parser as a library uses. For each changed test in Giulia, such as `LoadTest.gl`, it has the file that runs this test, such as `ServerSaveProgramTest`. For each change of the library, it has the files that count the functions of an executable: `ExecutableSlotsTest`, `BuildTest` and `OpenFieldTest`.

**The last four complete runs at GitHub.** The first one has a trial seed. The other three have the seed of 0c68b19a5, which a clone of 887777f57 wrote.

| Run | Tested | What was red | Cause | Repair |
| --- | --- | --- | --- | --- |
| 53182483669 | ad416f9bb | `orders`, seeds 1000 and 1002 | fault 715: `round(x; digits = name)` with a name that has no type stopped the request with a fault in the server | 887777f57 |
| 53194960543 | f810217c6 | `FirstCallTest` | fault 687: a check called the hook of `run_code` while the compiler of another work was busy | dc53a2e45, 66b212ba2, e82f11777 and c58869ede |
| 53209078769 | c58869ede | `FieldPlaceTest` | the test read a number that the program never set, so the answer depends on what the memory had before | 310d73a43: each number has a value before a read |
| 53211970481 | 310d73a43 | `reports`, seed 1000 | 7,028 MB in a process, with a limit of 7,000 MB. 20 jobs were green, no round had a difference, and the workflow stopped the other 14 jobs | 200e2a7c2: the limit is 8,000 MB, and a runner has one process at a time |

**What the next joins do in another way.** One run tested all parts at once, and each of the four runs found one red job. So the next parts come in five groups, and each group has its own run and land. Before a run, the near files of all parts run here on the joined code, and also each file that was red in one of the last five
runs: one time at full speed, and one time on one processor beside other programs.
