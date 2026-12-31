# An operation is a call of a function

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with its proposals P1 to P8. The owner decided its main points on the same day, one after the other
> (section 2). Step 1, the probe, is done (2026-12-22): [what it showed](#what-the-probe-of-step-1-showed). The owner approved its seven
> corrections C1 to C7 on the same day, and the rules below have them. Steps 2 and 3 are done (2026-12-22): [what step 2 gave](#what-step-2-gave). Steps 4 and 5 are done
> (2026-12-23). The questions about types (step 6) are on `main` (2026-12-25). `UnionAll` for the value `NamedTuple` is built on the branch `union-all`, before its land. The proof with the measures (step 7) is open. This is one more language plan for the port of the projectured editor, beside the five plans A to E.

## 1. The goal

In Julia, `c[]`, `a + b` and `length(items)` are calls of functions. A program writes methods of these functions for its own structs, and a call selects its
method as each other call does. In Giulia they are fixed parts of the language. Each one takes a few exact types, and a program can not add to them:

```julia
mutable struct MutableCell
    value::Any
end
Base.getindex(c::MutableCell) = c.value           # refused: a method of a function of the language

function get_title(label::Label)
    return label.title_cell[]                     # refused: an index needs an array
end
function compute_limit(source)
    return length(source)                         # refused: `length` needs a value of an exact type, source gives Any
end
```

[The report of the converter](https://github.com/projectured/projectured-julia/blob/main/tool/converter/editor-report.md) read all methods of the editor. After the plans A to
E and the plan of the macros, Giulia accepts 77.6 % of them. Four features that no plan has stop most of the others. This plan has these features. It answers one
question:

**Can each operation of the language be a call that selects its method, so that a program without this pays nothing, and an edit still compiles and tests only what
it reaches?**

| Goal | What this plan gives | Step |
|---|---|---|
| a struct with brackets and operations of its own | methods of `getindex`, `setindex!`, `length`, `==`, `+` and the others | 2 |
| a call with keywords as each other call | it selects its method when the program runs | 3 |
| the default method from a special one | `invoke` | 3 |
| the numbers of Julia | `1.5 + 1` gives `2.5`, and `sizes[1] = 3` stores `3.0` in a `Vector{Float64}` | 4 |
| code that takes more than one type | an operation with values of open types | 5 |
| questions about types | `nameof`, `supertype`, `<:`, `subtypes`, and the types for which a function has a method | 6 |

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | Brackets on a struct call `getindex` and `setindex!`, and a program can write these methods. | the owner, 2026-12-22 |
| 2 | A call with keywords selects its method when the program runs. When some of the methods that can fit do not have the keyword, the run stops with a `MethodError` for their values, as in Julia. When none of them has it, the edit is refused. | the owner, 2026-12-22 |
| 3 | The operations of the language are functions with methods, and they select their method when the program runs. | the owner, 2026-12-22 |
| 4 | Giulia converts two kinds of numbers as Julia does, with exact types and with open types. | the owner, 2026-12-22 |
| 5 | A program can ask a type for its name, the type above it and its kind, as in Julia. | the owner, 2026-12-22 |
| 6 | One function gives the types for which a function has a method. It takes the place of `methods(f)`. | the owner, 2026-12-22 |
| 7 | Giulia gets `invoke`, as in Julia. | the owner, 2026-12-22 |
| 8 | `invokelatest(f, x)` is not in Giulia. The converter writes `f(x)`, because each call goes through the program table and so runs the newest code. | the owner, 2026-12-22 |
| 9 | A number also converts when it goes into a place with a type, such as a field or an element of an array, as in Julia. | the owner, 2026-12-22 |

All other choices are proposals of the assistant, which the owner approved with the plan:

| | Proposal | Rejected |
|---|---|---|
| P1 | **A method of an operation needs a type of the program.** At one place or more, it accepts only structs or abstract types of the program (section 4). **Two additions,** which the owner approved on 2026-12-22 with [the short forms](a-struct-is-a-function-and-a-list-drops-its-first-item.md#5-the-short-forms): `Function` counts as a type of the program, and a comparison with one argument, for `==(x)`, accepts each type ([decision 177](../../documentation/design/architecture-decisions.md#177-a-comparison-with-one-value-and-the-opposite-of-a-function-are-calls-of-methods-of-the-program)). | A method for each type, as in Julia. One edit can then change what `values[1]` means for an array in the whole program. |
| P2 | **The language has the methods of Julia for its own types, and a list shows what is missing.** For a pair of types that only Julia accepts, such as `2 * [1, 2]`, the run stops with a message of its own, and not with a `MethodError` (section 6). | A `MethodError`. A `catch` can take it, and the program then goes on in another way than in Julia. |
| P3 | **An operation without its own method has the fallback of Julia:** `a == b` is `a === b` for two structs, `a != b` is `!(a == b)`, `a < b` is `isless(a, b)`, `a > b` is `b < a`, `a <= b` is `(a < b) \| (a == b)`, and `a >= b` is `b <= a` (with correction C4). | An error at `==` of two structs. The editor needs the fallback, and an edit with an open type can not know it. |
| P4 | **`Bool` and `Char` calculate as in Julia:** `true + 1` is `2`, and `'a' + 1` is `'b'`. | They stay errors. With an open type, the run then stops where Julia goes on. |
| P5 | **The code that fills in the default values of keywords calls the body of its own method,** and selects nothing (section 7). | It calls the function as any caller does. A method with an open argument then selects a second time, and it can reach another method. |
| P6 | **A test that asked for the name of a type runs again when the type gets another name** (section 9). | The name in the machine code. A new name then compiles functions again. |
| P7 | **The function of decision 6 is `list_argument_types(f, place)`.** It gives the types as the program wrote them, in the order of their texts (section 9). | It takes `Type{T}` and `Val{key}` apart. Its result then does not say if a method takes a value or a type. |
| P8 | **`typename` and `unwrap_unionall` stay out** until the type parameters exist. [Their design](a-call-selects-its-method-when-the-program-runs.md#types-and-symbols-that-select-a-method) has `get_type_family` in their place. | Now. The editor uses them mostly to remove the parameters of a type, and Giulia has none yet. |

## 3. What the editor needs

The numbers of this table come from the report of the converter (projectured-julia c08179864, Giulia 90bac91). It counts written methods. "Only this" means that no
other reason stays after all plans.

| Feature | Methods that need it | Only this | Places |
|---|---|---|---|
| `object[]` | 1,096 | 997 | 2,973 |
| a keyword with a default value, and an argument of an open type | 987 | 821 | 987 |
| an operation, an index or `length` of a value of an open type | 977 | 857 | 2,562 |
| a question about types or methods | 531 | 412 | 738 |
| a method of an operation or of an index | 125 | 114 | 125 |

The column "Only this" has 3,201 methods, 20.2 % of the 15,812. So **after this plan Giulia can accept about 98 % of the methods.** This is a sum from the report, and not
a measure. It also counts the places that get another form in the port, such as questions about modules.

**The operations with an open type.** The converter counted 2,529 places in the written methods. It sees only arguments that no code tests or changes, and no local
variables. So the real number is larger.

| Operation | Places |
|---|---|
| an index | 1,141 |
| arithmetic: `+`, `-`, `*`, `/`, `^`, `div`, `rem` | 566 |
| `length` | 322 |
| `push!` and `pop!` | 251 |
| comparisons | 208 |
| others | 41 |

**The keywords.** A count of the sources with the parser of Julia: of 1,416 pairs of a function with keywords and a number of arguments, 1,321 have one method. The
others have up to 193. In 57 of these 95 pairs, the methods do not all have the same keywords.

**`invoke`.** 160 places. 150 of them stand in a method of the same function, and call its default method. 140 write all types.

**`methods(f)`.** 16 loops. 14 of them only collect the types or keys of one argument, such as all file formats.

**The numbers of Julia.** A run of stock Julia 1.14 with one value of each of the ten types of numbers: `+`, `-`, `*`, `/`, `<` and `==` accept all 90 pairs of two different types, and
`&`, `|`, `xor` and `<<` accept the 56 pairs of whole numbers. Today Giulia accepts none of these pairs, but for a shift by an `Int`. Julia also accepts `length(5)`, which gives `1`.

**The cells come first.** Each cell of the editor is read as `c[]`. So steps 2 and 3 come before step 3 of
[the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md), the tests of the cells. Section 16 of
[the plan of the calls](a-call-selects-its-method-when-the-program-runs.md#16-the-order-of-the-language-plans) has the order of the other steps.

### What the probe of step 1 showed

**The rule P1 holds for the whole editor, and Giulia selects the methods of Julia.** [operation-methods.jl](../../probe/operation-methods.jl) read the loaded editor without its adapters (projectured-julia 51c97d7f6).
It has 269 methods for the functions of section 4: 65 of `getindex`, 53 of `setindex!`, 46 of `length`, 34 of `push!`, 32 of `pop!`, 29 of `==`, 7 of `+`, `-` and `*`, 2 of `isless` and 1 of `copy`.

- **P1:** each one has a type of the editor at one place or more.
- **The selection:** the probe made 21,899 lists of types with a type of the editor. For 15,053 of them a method of the editor wins, and it is always the same one as in Julia. No list stays without a
  winner. The 26 pairs without a winner that the plan of the calls names are pairs of two methods of Julia, for its own types.
- **154 of the 269 methods take any number of arguments.** The macro `@forward_protocol` writes them. They need step 3 of [plan A](the-language-gets-the-values-of-julia.md) too.
- **Seven types of the editor lie below a collection of Julia,** such as `ImmutableList <: AbstractVector`, `ImmutableTable <: AbstractDict` and `ImmutableSet <: AbstractSet`. The library of Julia gives them `==`, `copy`,
  `length`, `isless` and an index with a range. Giulia has no such type above them, so [the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md) must write these methods.
  The same holds for `isless` of the 3 enums.

**What Julia does with the values of the language.** [operations-of-julia.jl](../../probe/operations-of-julia.jl) ran 42 forms, such as `a + b` and `a[b]`, with 25 types: 45,450 lists of types, with up to five values for each
type. It also asked the compiler of Giulia what it accepts today. Each of the 373 lists that Giulia accepts gives the type of Julia. The lists that only Julia accepts:

| Lists | What they are | Where they come |
|---|---|---|
| 2,182 | an operation of two numbers (1,593) or of one (40), a number for an array of another type (402), and an index of another type of whole numbers, such as `items[Int8(1)]` (147) | step 4 |
| 1,214 | `==` and `!=` of two numbers (264), of two arrays (50), and of two other values, where `===` decides, such as `:a == 1` (900) | steps 2 and 4 |
| 2,238 | the list of P2, below | the run stops |

The list of P2 has eleven rules, so a table of kinds is enough for its messages:

| Rule | Example |
|---|---|
| an index with two parts, or with none, on an array | `items[1, 1]`, `items[]` |
| an array as an index | `items[[1, 2]]` |
| a `Bool` as the index of a text | `"ab"[true]` |
| an index of a type, which makes an array | `T[1, 2]` with `T::Any` |
| a number as a collection | `5[1]`, `length(5)`, `copy(5)` |
| arithmetic of arrays | `2 * [1, 2]`, `[1] + [2]`, `-[1]` |
| the order of two arrays, texts, symbols or addresses | `"a" < "b"` |
| a text from an operation | `"a" * "b"`, `'a' * 'b'`, `"ab"^3` |
| the difference of two addresses, an address after a number, and an address with a `Bool` | `p - q`, `4 + p` |
| a power with a float as the exponent | `2.0^0.5` |
| a change of a type that only Julia has | `Symbol(1)`, `reinterpret(Int, items)`, an address in a `Vector{Int}` |

Step 4 of plan A brings the operations of texts, and each part of its library makes the list shorter.

**The speed.** [operation-costs.c](../../probe/operation-costs.c) has the boxes, the arrays, the descriptions and the table of selections of the run process, and
[operation-costs.jl](../../probe/operation-costs.jl) does the same work in Julia with the same values. Each result is that of Julia. The numbers are ns for one operation: the least of three runs with 300 rounds of 10,000
operations each, on a computer that other work used too.

| | The table of today | Types in the row | Test in the slot | Test in the caller | Julia 1.14 |
|---|---|---|---|---|---|
| `a + b`, two `Int` | 8.7 | 6.9 | 2.1 | 1.1 | 9.7 |
| `a < b`, two `Int` | 8.3 | 6.0 | 1.2 | 0.5 | 5.9 |
| `a + b`, `Int` or `Float64`, by chance | 14.6 | 12.4 | 4.6 | 4.2 | 14.0 |
| `a + b`, ten types of numbers, by chance | 21.9 | 17.3 | 15.1 | 15.4 | 67.8 |
| `a + b`, a struct of the program | 7.3 | 4.5 | 5.2 | 5.2 | 7.7 |
| `a < b`, a struct of the program | 7.3 | 4.1 | 5.0 | 5.0 | 5.4 |
| `length(x)`, an array | 6.8 | 3.5 | 1.3 | | 5.8 |
| `length(x)`, a struct of the program | 6.9 | 3.6 | 3.7 | | 6.4 |
| `items[i]`, a `Vector{Int}` | 8.1 | 5.3 | 3.2 | | 9.8 |
| `items[i]`, a `Vector{Any}` | 7.5 | 4.7 | 2.2 | | 7.3 |
| `row(x)`, with values of 1 / 2 / 16 types | 6.8 / 11.1 / 15.1 | 3.5 / 10.4 / 15.1 | | | 6.2 / 11.7 / 49.4 |
| `row(x; indent = i)`, the same | 7.3 / 11.6 / 15.5 | 4.2 / 10.5 / 16.4 | | | 11.5 / 17.5 / 53.3 |
| `invoke` with written types / a call with exact types | 1.2 / 1.3 | | | | 1.2 / 1.4 |

*Today:* the code of the slot asks the table of selections for each call. *Types in the row:* a row of this table holds the types itself. *Test in the slot:* the code of the slot first tests for values of the language, and only
a value of the program goes to the table with the types in the row. *Test in the caller:* the caller also tests for two `Int`.

- **Measure 2** does not hold with the table of today: `a < b` needs 7.3 to 8.3 ns, and Julia 5.4 to 5.9. It holds for each row with the corrections C1 and C2.
- **Measure 3 holds:** a keyword costs 0.1 to 1.3 ns more. The limit is 2 ns.
- **Measure 4 holds:** both calls are the same direct call.

**Seven corrections, proposals of the assistant, which the owner approved on 2026-12-22.** Sections 4 to 6 have them as rules. The column "Why" speaks about the text before the corrections.

| | Correction | Why |
|---|---|---|
| C1 | **The code of the slot tests for values of the language, before it asks the table.** The caller tests nothing. | P1 makes it right: no method of a program takes only types of the language. `a + b` of two `Int` needs 2.1 ns in place of 8.7. A test in the caller saves 1 ns more, but only for two `Int`, and it adds 33 to 64 bytes to each operation. |
| C2 | **A row of the table of selections holds up to four types itself.** A call with more types uses the table of today. | Today the types lie in a second array, and `memcmp` compares them. With values of one type, each call with open types then needs about half the time, and not only an operation. With 16 types by chance, it gains nothing. |
| C3 | **`==` of two arrays compares their elements with `==`,** as in Julia. | The fallback `===` of P3 is wrong for them: `[1] == [1]` would be `false`. The editor compares arrays in the own `==` of its structs. |
| C4 | **`isless` is one of the functions with methods, and two more fallbacks are those of Julia:** `a <= b` is `(a < b) \| (a == b)`, and `a >= b` is `b <= a`. | The editor orders its structs with 2 methods of `isless`, and has no method of `<`. P3 names only `<` and `>`. |
| C5 | **At a place with a type, a `Bool` and a `Char` convert too, and an index can have each type of whole numbers.** Where Julia converts another value, such as a `Vector{Int}` for a field `Vector{Any}`, the run stops with the message of P2. | Section 5 says that each value that is no number throws a `MethodError`. But Julia makes a new `Vector{Any}` there, and a `catch` would then go on in another way than in Julia. |
| C6 | **An index that is no whole number throws the `ArgumentError` of Julia.** | Section 6 has no rule for `items[key]` with a text in `key::Any`. |
| C7 | **A change of a type, such as `Int(x)` with `x::Any`, is an operation as the others.** An own method of an operator has one or two arguments, as the operator. | Section 4 does not name the first one. For the second one, `a + b + c` is one call with three arguments in Julia. No method of the editor has three. |

## 4. The rule

**A form of the language is a call of a function:**

| Form | Call |
|---|---|
| `x[]`, `x[i]`, `x[i, j]` | `getindex(x)`, `getindex(x, i)`, `getindex(x, i, j)` |
| `x[] = v`, `x[i] = v` | `setindex!(x, v)`, `setindex!(x, v, i)` |
| `a + b`, `-x`, `a == b`, `a < b`, `!x` and the other operators | the function with the name of the operator |
| `length(x)`, `push!(x, v)`, `pop!(x)`, `copy(x)`, `isless(a, b)`, `div(a, b)`, `sqrt(x)`, `round(x)` and the other functions of the language | the function |
| `Int(x)`, `Float64(x)` and the other changes of a type | the function with the name of the type |

`===`, `!==`, `isa`, `&&` and `||` stay forms of the language. In Julia, a program can not add a method to them either.

**The methods of such a function come from two places.** The language has the methods for its own types. The program adds methods for its structs:

```julia
function Base.getindex(table::CellTable, row::Int)
    return table.rows[row]
end
function Base.:(==)(a::Color, b::Color)
    return a.red == b.red && a.green == b.green && a.blue == b.blue
end
```

- **The name has `Base.` in the text,** as in Julia. In the store, the method belongs to the function of the language, as a method of the program belongs to its
  function. So `show`, `uses`, a merge and the answer to an edit need nothing new for it.
- **A method needs a type of the program (P1).** At one place or more, each type that it accepts is a struct or an abstract type of the program. `Base.length(x::CellTable)` is right.
  `Base.length(x::Any)`, `Base.length(x::Vector{Color})` and `Base.length(x::Union{Nothing,CellTable})` are refused, with a message that says why. In the
  loaded editor, each of the 269 methods of these functions has such a place.
- **An own method of an operator has one or two arguments,** as the operator (C7). In Julia, `a + b + c` is one call with three arguments. In Giulia it is `(a + b) + c`, and a
  method of `+` with three arguments is refused.
- **So a call with only types of the language never changes.** No edit can give `1 + 2` or `values[1]` another method. The compiler asks no question for such a call, the
  record of a test gets no row for it, and its machine code stays as it is today.

**A call with exact types** gets its method from the compiler, as each other call
([decision 101](../../documentation/design/architecture-decisions.md#101-a-call-with-exact-types-gets-its-method-from-the-compiler)). So `c[]` with `c::MutableCell` is a direct
call. The compiler copies a small method into its caller, so `c[]` becomes one read of the field.

**The fallbacks of Julia (P3)** are methods of the language with the type `Any`. When a program adds `==` for `Color`, the callers that compare two colors
compile again, as for each new method that wins.

- **The order of two structs** comes from one method of `isless` (C4): `<`, `>`, `<=` and `>=` reach it. Without a method of `isless` or `<`, `a < b` throws the `MethodError` of Julia.
- **`==` of two arrays** has its own method in the language, for all types of elements (C3). It compares the lengths, and then each pair of elements with `==`. So `[1] == [1.0]` is `true`, and
  `[Color(1, 2, 3)] == [Color(1, 2, 3)]` calls the own `==` of `Color`. `===` of two arrays still asks if they are the same array.

**Rejected:** a special form for each type that needs brackets. Four plans need brackets on a value that is no array: a dictionary and a scoped value of
[plan C](the-program-gets-its-memory-back.md), `Ref` of [the window](../done/a-program-opens-a-window.md), and the cells of [plan D](a-field-is-found-by-its-name.md). With this rule,
each of the four types is ordinary code of the library. **Rejected:** no brackets for a struct. The converter then writes `read_cell(c)` at about 2,900 places, and a dictionary has no
`table[key]`.

## 5. Two kinds of numbers

The result of `+`, `-`, `*`, `&`, `|` and `xor` has the type that Julia gives it:

| The two values | The type of the result | Example |
|---|---|---|
| two whole numbers of different sizes | the larger one | `Int32(1) + 1` is an `Int` |
| two whole numbers of one size, one of them without a sign | the one without a sign | `-1 + UInt64(1)` is `UInt64(0)` |
| a whole number and a float | the type of the float, also for `Float32` | `1 + 1.5f0` is `2.5f0` |
| `Float32` and `Float64` | `Float64` | |
| `Bool` and a number | the type of the number | `true + 1` is `2` |
| two `Bool` | `Int` for `+` and `-`, and `Bool` for the others | `true + true` is `2` |
| `Char` and a whole number or a `Bool` | `Char`, for `+` in both orders and for `-` with the `Char` first | `'a' + 1` is `'b'` |
| two `Char` | `Int`, for `-` only | `'b' - 'a'` is `1` |

- **`/`** of two whole numbers gives a `Float64`, as today.
- **`^`, `<<` and `>>>`** of two whole numbers give the type of the first one: `Int32(2)^3` is an `Int32`. A shift of a `Bool` gives an `Int`.
- **`div` and `rem`** have more rules, when one type has a sign and the other one has none: `div(UInt8(7), 2)` is a `UInt64`. The size is that of the larger
  type, and the sign is that of the first one. [operations-of-julia.jl](../../probe/operations-of-julia.jl) prints the type for each pair and each operation.
- **A comparison converts nothing.** It compares the exact values: `2^53 + 1 == 2.0^53` is `false`, `-1 < UInt64(1)` is `true`, and `1 == 1.0` is `true`. A `Char` is
  never `==` to a number, and `'a' < 97` has no method.
- **`===`** of two types stays `false`.
- **With exact types,** the compiler knows both types and writes the conversion into the code. It needs no call.

**The cost for an agent:** a mistake such as an `Int` that meets a `UInt64` gives a wrong number, and no error. Today the edit is refused. The owner decided for the result of Julia
with this cost in view.

**A place with a type converts too** (decision 9):

| Place | Example, with `Float64` as the type of the place |
|---|---|
| a field, also of a value that the default constructor makes | `point.x = 4`, `Point(1, 2)` |
| an element of an array | `sizes[1] = 3`, `push!(sizes, 2)`, `Float64[1, 2]` |
| an array of more than one kind of number | `[1, 2.5]` is a `Vector{Float64}` |
| the result of a method with a written type | `return 1` in `function f()::Float64` |

- **A number that does not fit** throws the `InexactError` of Julia, such as `1.5` for a field `Int`. A whole number that a float can not hold exactly gets the nearest float, as in Julia.
- **A `Bool` and a `Char` convert too,** as in Julia (C5): `true` goes into a `Float64` as `1.0`, `'a'` into an `Int` as `97`, and `1` into a `Bool` as `true`.
- **A place with `Union{Nothing,Float64}`** converts a number to a `Float64`.
- **A value of an open type** is tested and then converted. So `sizes[1] = value` with `value::Any` is accepted.
- **A value that Julia converts and Giulia does not** stops the run with the message of P2 (C5), such as a `Vector{Int}` for a field `Vector{Any}`. No `catch` takes this stop. A value that Julia does
  not convert either, such as a text for an `Int`, throws the `MethodError` of Julia. With exact types, the edit is refused in both cases.
- **An index of an array** can have each type of whole numbers (C5), such as `items[Int8(1)]`. Each other value of the language, and each struct, throws the `ArgumentError` of Julia (C6), also a `Bool`:
  `items["a"]`, `items[1.0]`, `items[true]`. An array as the index is on the list of P2. With exact types, the edit is refused.
- **An argument and a keyword convert nothing,** as in Julia. The type of an argument selects the method, and a keyword of another type throws a `TypeError`.

A variable that gets an `Int` and later a `Float64` stays an error, as today, because it has no written type.

## 6. An operation with a value of an open type

`length(source)` with `source::Any` calls the slot `select length(Any)`, as each other call with such a value
([decision 106](../../documentation/design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)). The block of the methods that
can fit also has the methods of the language:

| The value | The method |
|---|---|
| a struct of the program | its own method, or the fallback |
| an array | one method for all arrays. It reads the type of the elements in the description of the array. An element goes into a box when it is no address. An index follows the rules of section 5. |
| two numbers | one method for all numbers, with the table of section 5 |
| a text, a character, a symbol, `nothing` | the method of the language for this type |

- **The type of the result** is the type that all methods give, as for each call. So `length(x)` is an `Int` as long as each method that can fit gives one, and `a + b` is `Any`.
- **A new method compiles no caller,** unless it changes the type of the result.
- **A condition with an open type,** as in `if x`, `while x` and `x && y`, tests that the value is a `Bool`. Another value throws the `TypeError` of Julia.
- **The record of a test** gets a row when a value of the program was at a place of the call. For other values, no edit can change the answer (P1).
- **A pair that Giulia does not have (P2).** Julia accepts some pairs that the language does not need, such as `2 * [1, 2]`. With exact types, the edit is refused. With open types, the run stops with
  "Giulia has no `*` of `Int` and `Vector{Int}` yet, and Julia has one". No `catch` takes this stop. A test compares the list of these pairs with stock Julia, so it can not get old.
- **A function of the language as a value,** as in `map(length, items)`, is then a function as each other. Step 3 of
  [the plan of the calls](a-call-selects-its-method-when-the-program-runs.md) refuses it today.

**The speed.** An addition with open types needs a test of two types, and a box for its result. Step 1 measured two rules:

- **The code of the slot tests for values of the language, before it asks the table of selections** (C1). So `select +(Any, Any)` first tests for two `Int`, then for two other numbers, and asks the table only for a value
  of the program. The caller tests nothing. P1 makes this right for each program.
- **A row of the table of selections holds up to four types itself** (C2). A call with more types uses the second array of types, as today. This rule is for each call with open types, and not only for an operation.

**Rejected:** a test for two `Int` in the caller. It saves 1 ns more, but only for two `Int`, and it adds 33 to 64 bytes to each operation.

**The strict rule stays available.** A reader does not see that `a + b` is slow. A method that keeps the restriction `exact_types` of
[the plan of the restrictions](a-function-keeps-a-set-of-restrictions.md) gets an error at each such operation, because it is a call that selects its method when the program runs.

## 7. A call with keywords

```julia
function show_row(item; indent::Int = 2)
    return indent
end
function show_all(items::Vector{Any})
    total = 0
    for item in items
        total = total + show_row(item; indent = 4)
    end
    return total
end
```

Today both are refused: the call, because only the compiler can select a method with keywords, and the definition, because the small code for `show_row(item)` makes
such a call itself.

- **The definition.** The small code for the default values belongs to one method. It calls the body of this method, and selects nothing (P5). So 987 methods of the editor need no selection at all.
- **The call.** `show_row(item; indent = 4)` calls the slot `select show_row(Any; indent::Int)`. The values before the `;` select the method, as in Julia. The block of the methods has the
  small code of each method for exactly these keywords.
- **A method without the keyword** has an entry that throws the `MethodError` of Julia. When no method that can fit has the keyword, the edit is refused (decision 2).
  **This holds only for a method with other keywords.** Step 3 found that stock Julia selects a call with keywords only among the methods that have a keyword. A method without any keyword
  does not take part, so `show_row(:name; indent = 7)` runs the method of `Any` and throws nothing, also when `show_row(::Symbol)` exists. Giulia does the same, because an accepted program gives
  the result of Julia. When no method that fits has a keyword, all of them stay, and each gives its error. The owner approved this rule on 2026-12-22, which changes decision 2.
- **A method with another type for the keyword.** The value must fit the type that the selected method declares. When it does not, the run throws the `TypeError` of Julia. When it fits no method, the edit is refused.
- **A keyword without a default value** that the call does not give throws the `UndefKeywordError` of Julia.
- **A value of an open type for a keyword** is tested in the entry of the method.
- **The order** of Julia, found in step 3: the method looks at its keywords in the order of the definition. Each one gets its test, its default value or the `UndefKeywordError`. A keyword that the
  method does not have throws the `MethodError` after them, so the default values run before it.

**Rejected:** only a function with one method takes such a call. It covers 1,321 of the 1,416 pairs, but a second method then breaks callers that worked before.

## 8. `invoke`

```julia
function read_gesture(p::EscapeQuitting, iomap, gesture)
    is_escape(gesture) && return QuitEditor()
    return invoke(read_gesture, Tuple{Any,Any,Any}, p, iomap, gesture)      # the default method
end
```

- **With written types,** the compiler selects the method, with the same rule as for a call. The call is then direct, as a call with exact types. The code of the caller names the slot of the types, so a
  new method that wins for these types compiles the caller again.
- **The form of the types** is that of [`hasmethod`](../../documentation/design/architecture-decisions.md#111-hasmethod-asks-the-selection-of-the-compiler-or-the-run-process-with-the-block-has-ft): a written
  type, or `typeof(x)` of a variable. With `typeof(x)` of an open value, the run process selects. The converter gives this form to the 20 places with `@invoke`.
- **Each value must have the written type.** An exact type that does not fit is an error in the edit. A value of an open type is tested, and the run throws the `TypeError` of Julia.
- **Keywords** come after the `;`, as in each other call.

**What step 3 found and decided** ([decision 145](../../documentation/design/architecture-decisions.md#145-invoke-calls-the-method-that-the-written-types-select), proposals of the assistant):

- *A written type beside `typeof(x)`.* The slot of such a call is `select read_gesture(Editor, ::Any)`. The `::` says that this type selects itself. At this place a method fits only when it accepts
  each value of the type. So the default method that `invoke` calls is not in a cycle with the method that calls it, and it needs no written result type for this.
- *The order* of Julia: all values run first, and then the types of the values are tested. The `TypeError` has the `func` of Julia. Its `expected` and `got` hold the first wrong type and value, where
  Julia has two tuples, so a program can not read them.
- *Limits:* at the place of `typeof(x)` of an open value stands `x` itself, a union has no place beside it, and `invoke` calls no default constructor and no function of the language. `@invoke f(x::T, y)`
  of the editor always gives this form, because Julia writes `typeof(y)` for `y` itself.

**A type parameter that only the run knows (2026-12-30, on the branch `invoke-as-in-julia`).** The owner agreed on 2026-12-30 that `invoke` has the form of Julia here too: with `describe(value::T) where {T}`,
`use(value) = invoke(describe, Tuple{Any}, (value, 2))` gives `Tuple{Int64, Int64}` for `use(1)`. The edit refused this call before.
The user approved the land and the push on 2026-12-30 at 21:59, together with a type as a function.

- *Built:* the call takes the general code of the method, and the types of its values give the type parameters. The last point of
  [decision 145](../../documentation/design/architecture-decisions.md#145-invoke-calls-the-method-that-the-written-types-select) about type parameters has the two ways of the block.
- *Fault 414, a wrong value without a message, which this repairs:* with `name_first(a::T, b::Int) where {T}` and `f(x, y) = invoke(name_first, Tuple{Any,typeof(y)}, x, y)`, the method got `Any` for `T` in `f(1, 2)`, and Julia gives `Int64`.
  The history says that it came with the general codes of 2026-12-24. No run of an older commit shows it.
- *Shown by* [InvokeParameterTest.jl](../../test/InvokeParameterTest.jl): 44 calls against stock Julia in a server and in an executable, and 21 programs one after the other whose methods change below the same
  calls. About 12,000 random calls gave the result of Julia too, but for the two differences below.
- *Two known differences from Julia,* which each call has and not only an `invoke`:
  - A type parameter whose value is a tuple inside a tuple stops the run. With `name_last(pair::S) where {S}`, `invoke(name_last, Tuple{Any}, ((1, 2), 2))` in a function with the open value `(1, 2)` ends with
    "a type parameter as a type, when its value is a tuple in the place of an open type, is not in the language yet". Julia gives `Tuple{Tuple{Int64, Int64}, Int64}`. It waits until a program needs it.
  - Julia prefers one of two methods where none accepts fewer types. With `pick(a::T, b::Box{S}) where {T<:Real, S<:Union{Int,String}}` and `pick(a::S, b::Box{S}) where {S<:Union{Int,String}}`, `pick(1, Box(1))` runs the
    second one in Julia. Giulia ends with "none of them accepts fewer types; Julia can prefer one of them, and the language does not know which one".
- *Refused by the edit, as before:* a written union beside `typeof(x)` of an open value, a written `Val` or `DataType` when a method has `Val{…}` or `Type{…}`, a struct with the default constructor, and a function of the language.

The plan of the calls left `invoke` out, because the method that runs is not the one that wins for the values. But one rule still selects it: the written types take the place of the
types of the values.

**Rejected:** a name for each default method, such as `read_gesture_by_default`. It is good code too, but it changes 160 places of the editor. **Rejected:** a form "call the next method". Julia does not have it.

## 9. Questions about types

| Function | Result |
|---|---|
| `nameof(T)`, `nameof(f)` | the name as a symbol |
| `supertype(T)`, `S <: T` | the type above, and the test |
| `isabstracttype`, `isconcretetype`, `isstructtype`, `ismutabletype`, `isbitstype`, `ismutable` | a `Bool`. The owner ordered `isbitstype` on 2026-12-25 for the test "ImmutableCell" of the cells. `ismutable` is built, with `isbits` ([decision 203](../../documentation/design/architecture-decisions.md#203-ismutable-and-isbits-ask-for-the-type-of-a-value-and-give-the-answer-of-julia)). |
| `subtypes(T)` | the types directly below an abstract type of the program, in the order of their texts, as in Julia |
| `list_argument_types(f, place)` | the types that the methods of `f` have at a place, each one once, in the order of their texts |

The run process has most of this today: the types above a type are in its description, and the names lie beside the program table
([decision 114](../../documentation/design/architecture-decisions.md#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)).

**A name as a value (P6).** A test process has the long numbers of the types in place of their names, and the server writes the names into the shown text. This is not enough for `nameof`: a program
compares its result with `:Label`. So a run whose code reaches `nameof` gets the names of now, and the record gets a row `name Label` with this name. After a rename, a test with such a row runs again, and no function
compiles. [Plan D](a-field-is-found-by-its-name.md) has the same rule for the name of a field.

*The same holds for `string(x)`,* which step 4 of [plan A](the-language-gets-the-values-of-julia.md) brings: its text is a value that can hold the name of a type. That step must use these rows.

**The list of the extensions (P7).** The editor finds its file formats in the methods of one function:

```julia
get_extensions(::JsonFormat) = [".json"]
get_extensions(::YamlFormat) = [".yaml"]

list_argument_types(get_extensions, 1)            # [JsonFormat, YamlFormat]
```

- **It gives only the methods that the program wrote,** also the type of a fallback such as `Any`.
- **`Type{JsonFormat}` and `Val{:dark}` come as they are written.** A method such as `get_key(::Type{Val{K}}) where {K} = K` takes the key out, in Julia too.
- **The record** gets a row with the list. So a test that used it runs again when the list changes: a new method, a method that goes away, or a new name of a type.
- **Stock Julia** gets a function with this name from the file that also defines `fix_address!`. Its body is the loop over `methods(f)`.

**What step 6 built** (2026-12-24, [decision 216](../../documentation/design/architecture-decisions.md#216-a-question-about-a-type-has-the-answer-of-julia-and-the-run-process-has-the-names-and-the-lists)).
The points here are proposals of the assistant.

- *Two new data slots:* `below Item` and `arguments get_extensions(1)`. Each one is a list of types that only the run process reads. So a new type or a new method compiles its own code and the list, and no caller.
- *One new input of the compiler,* `ASK_SUBTYPES`: the types whose definition names a type as the one above it. Without it, each new struct computes each list again.
- *A type of the run for `subtypes`.* The process starts at the list `below Any` and goes along the types above the asked one. The code of the function names no other list.
- *The limits.* Each one is an error of the edit, or ends the run when only the run knows the type:
  - A list with a type that is no value of the language ends the run: `Box` without its braces, a union, or a type parameter of a method. `Type{JsonFormat}` and `Val{:dark}` in a list wait for the types of Julia for types.
  - `supertype` of an array, an address, `DataType` and an `IOContext` has no answer, because the type above it in Julia is no value in the language.
  - `subtypes(Holder{Int})` has an answer for a type in the text. When only the run knows `Holder{Int}`, it ends the run.
  - `list_argument_types` takes no function that is no value, such as one with methods that differ only in the types of tuples.

- *With the general code for type parameters* (branch `general-codes`), the run process compares two types with the same function for `<:`, for `isa` and for the selection of a method. A description says which types stand in the braces. So
  `type <: Vector` and `type <: Box{<:Integer}` have an answer also for a type of the run, and so has each question about a type parameter `T` in a general code.

- *The proof.* Each question has the answer of stock Julia for 60 types: in the text, for `typeof` of a value, and for a type of the run. 26 rounds of the comparison `prints`, with 1,300 pairs of random types, gave no difference.
  120 random faults in `TypeQuestion.gl` gave 99 different ones, and the tests found 85. Three of the other 14 led to new tests, ten change no result, and one makes one list too many, which the count of the blocks in the server test
  shows. Twelve faults by hand in `TypeQuestion.h` gave 11 found ones. The last one was in code that no program can reach, and this code is gone.

**`NamedTuple` as a value has the type `UnionAll`, built on 2026-12-25.** The adversarial tests found the fault (fault 54). `NamedTuple isa DataType` was `true` in Giulia and is `false` in Julia, because this value has the type `UnionAll` in
Julia, and Giulia had no such type. Five forms gave a wrong answer without an error:

```julia
NamedTuple isa DataType          # Julia: false
typeof(NamedTuple)               # Julia: UnionAll
f(type::DataType) = 1; f(NamedTuple)     # Julia: a MethodError
DataType[NamedTuple]             # Julia: a MethodError
ismutable(NamedTuple)            # Julia: false
```

The owner ordered the type `UnionAll` below `Type`, first only for the value `NamedTuple`, on 2026-12-25 ([decision 229](../../documentation/design/architecture-decisions.md#229-namedtuple-as-a-value-has-the-type-unionall)). [The plan of the calls](a-call-selects-its-method-when-the-program-runs.md) says already that `Box` as a value has the type `UnionAll`. It needs the
abstract type `Type`, which the language has ([decision 215](../../documentation/design/architecture-decisions.md#215-type-is-an-abstract-type-above-datatype-and-as-a-value-it-is-a-unionall)). So it is a small step. The cells of the editor and their tests use no such value. Its documents and references do, for a document type with a parameter: `ReferenceEvaluation.jl` and `DocumentCopy.jl`
make a new document from the type without its braces. So `Box` as a value comes after `NamedTuple`, in part 4 of step 4 of the plan of the calls.

## 10. The cost of an edit

This table says what must occur. Step 7 compares it with the real server. 100 functions use the operation with exact types, 100 with open types, and 100 tests run the open ones with a `Color`.

| Edit | Functions that compile | Tests that run |
|---|---|---|
| a new struct with its own `length` | 1 | 0 |
| the first own `==` of `Color` | 1, and the 100 with two exact colors | those that compared two colors |
| a new body of the own `==` of `Color` | 1, and those that hold a copy of it | the same |
| a new keyword with a default value for one method of `show_row` | its body and its small codes | those that ran this method |
| a new method of `show_row` | 1 | those whose selection changes |
| `Color` gets another name | 0 | those that asked for the name |
| a new method of `get_extensions` | 1 | those that used the list |

The last two rows come from both real servers ([TypeQuestionServerTest.jl](../../test/TypeQuestionServerTest.jl), 2026-12-24). The new name of `Color` compiled nothing, and repeated the two of ten tests that asked for the name.
The new method of `get_extensions` was the one of `TextFormat`. It compiled one block, which is the new list, and no function, because no test calls the new method. It repeated the one test that used the list.

## 11. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and its commits.

- [x] **Step 1: the probe** (2026-12-22). No compiler. Three parts:
  1. *The list of Julia:* for each function of section 4 and each list of types of the language, whether stock Julia has a method, and the type of the result.
  2. *The speed:* a small C program beside the same program in Julia, for measures 2 to 4 of section 12.
  3. *The rule:* the selection rule of the plan of the calls and the rule P1, for each method of an operation in the loaded editor. The probe of that plan found 67 pairs of methods for which only Julia finds a winner. 26 of
     them are in `*`, `==`, `-`, `+`, `copy`, `getindex` and `length`.

  *Done when* this plan has the list and the numbers. **If a limit does not hold, or a method of the editor does not fit a rule, the plan stops for a decision of the owner.**
- [x] **Step 2: brackets and operations of a struct, with exact types** (2026-12-22). Section 4: the names with `Base.`, the methods in the store, P1, the fallbacks, and `==` of two arrays with the same type of elements.
  *Done when* each form of section 4 has a test with a struct that compares with stock Julia, a program without such a method has the machine code of today, and the first two rows of section 10 come from the real server.
- [x] **Step 3: keywords and `invoke`** (2026-12-22). Sections 7 and 8. The owner approved the land and the push on 2026-12-22.
  - [x] *Part 1: the keywords* (2026-12-22), with [decision 144](../../documentation/design/architecture-decisions.md#144-a-call-with-keywords-selects-its-method-when-the-program-runs).
    The tests found a fault of `main` in `giulia explain`: a call with keywords that differs ended the server in the language with an index of 0, and the server in Julia named no function. Step 2
    found the same fault for the calls of the language and corrected it in the branch `own-operations`. This branch has the same lines, and three things more: the server in Julia takes a keyword with a
    default value, an expression in the body of a function with keywords has its text, and a run can end there.
  - [x] *Part 2: `invoke`* (2026-12-22), with [decision 145](../../documentation/design/architecture-decisions.md#145-invoke-calls-the-method-that-the-written-types-select).
  - *The tests.* Each rule has a function of [LanguageProgram.gl](../../test/LanguageProgram.gl) that stock Julia runs too, also the ones that throw. 60 rounds of the comparison `language`, with 7,200 calls of random programs
    that have both forms, gave no difference. Ten planted faults showed one missing test, which is there now.
  - *With closures* (2026-12-22), which came to `main` at the same time. A call of a value gives no keyword, so each keyword gets its default value or the method throws an `UndefKeywordError`, as
    in Julia; the closures had a `MethodError` there before. The type of a closure has the slot of its method in braces, with the `;` and the `::` of its keywords, so each search in a slot reads
    outside of braces. A program can not read `expected` and `got` of a `TypeError`, also for `value::Type`, because one type of the field must hold for an `invoke` too. The function
    `run_called_keywords` of [LanguageProgram.gl](../../test/LanguageProgram.gl) has each of these cases.
  - *With tuples* (2026-12-23), which came to `main` at the same time too. A call selects no method by the types in a tuple that only the run knows. For a call with keywords, only the methods that have a
    keyword count for this rule, and for an `invoke`, a written type such as `Tuple{Any,Int}` selects itself. So the check of this rule reads the slot of the call, which has the keywords and the written
    types. A keyword and a value of an `invoke` can be a tuple, and the code tests its parts. The program `TUPLES_AND_KEYWORDS` of [TupleTest.jl](../../test/TupleTest.jl) has these cases.
  - *With the small merge* (2026-12-23). The answer of `giulia merge --only` names each definition that the merged one calls. It missed the calls in the body of a method that has a keyword without a
    default value, because the code of the definition only throws there. Now it reads the body too, and [SmallMergeTest.jl](../../test/SmallMergeTest.jl) has this case, a call with keywords that selects
    when the program runs, and an `invoke`.
  - *The measures* (2026-12-23). The step makes 12 exact rows worse, 7 of them by 2.1 to 2.9 %, and the owner accepted them. The source of the compiler is 1.7 % larger, and the same
    source as before costs 0.02 % more. The first `load` of 10,000 functions has one more search of the memory, 14 in place of 13, which is 1.7 % of its 2.1 %.
  - *The first numbers* of measures 3 and 4 of section 12, on a machine that did other work too. A loop over 1,000 values of an open type calls a method of a small body; the best of 7 runs:

    | Call | ns for each call |
    |---|---|
    | `size_of(shape)` | 9.3 |
    | `size_by(shape)`, where the keyword has its default value | 9.6 |
    | `size_named(shape; name = "a")` | 9.6 |
    | `size_by(shape; times = 2)` | 26.8 |
    | `size_with(shape, 2)`, the same number without a keyword | 27.2 |
    | `invoke(weigh, Tuple{Shape, Int, Int}, shape, round, 2)`, a direct call | 2.9 |

    So the limit of measure 3, 2 ns more, holds for a value that is a pointer, and it does not hold for a number. The cause is no part of the keywords: a call that selects when the program runs gives
    each value as one pointer, so a number gets a box, 17 ns, also as an argument without a keyword. **For the owner, with step 7:** an entry can take the number itself when it has the types of the
    call in its slot, and not the declared types. Then two calls with other types of one keyword do not share an entry.
  *Done when* each rule of the two sections has a test that compares with stock Julia, also the ones that throw. *Needs* no more than `main` has.
- [x] **Step 4: two kinds of numbers, with exact types** (2026-12-23). Section 5: the operations, the places with a type, the index, and `==` of two arrays with
  different numbers, such as `[1] == [1.0]`. The owner approved the land and the push on 2026-12-23, when all tests pass. The design is
  [decision 165](../../documentation/design/architecture-decisions.md#165-the-compiler-changes-a-number-where-julia-does-and-a-comparison-compares-exact-values).
  - *The proof.* The comparison `numbers` of [run-comparisons.jl](../../test/run-comparisons.jl) has 3,887 cases: 18 operations with each pair of the 11 types of numbers with `Bool`, the operations of whole
    numbers, of characters and with one number, and each place with each pair of types. One text runs in stock Julia and in Giulia. It makes its random pairs itself, with the limits of each type among them. Each
    case gave the bits, the type and the type of the exception of Julia for 10,000 pairs. The comparison also checks that the compiler knows each type of an exception that a case threw.
  - *A made fault is found.* Eight faults in the compiler, one after the other, were all found: a comparison that is not turned, a float taken as exact, the type of `div`, the distance of a shift, and others.
  - *The random programs* of `language`, `memory` and six more kinds mix the types of numbers in operations, comparisons, indexes and places.
  - *One row more than section 5:* `rem` of two floats. The instruction of LLVM calls the C library, which the code can not do. So the run process computes it, as it computes `^`.
  - *A call of the default constructor* with a value of an open type that its field takes makes the value in place, when the struct has no method of its own. Before, the run process selected the constructor each time.
    Without this, a number beside such a value did not change. **For step 5:** a struct with methods of its own, and a number in a value of an open type. For `S1(x, 1)` with
    `x::Union{Bool,Int}` and a field `Bool`, the run stops now and Julia changes the number. The comparison `proof` counts such a stop as `limited`: 15 of 43,368 outcomes on 2026-12-23. Step 5 takes this exception out.
  - *A fault of `main` that the work found and corrected:* a `Char` that becomes a float can throw a `Base.InvalidCharError`, and the fact of a method did not name it. So `throws_nothing` got a yes for such a method.
  - *The merge with the scoped values* (2026-12-23): a `with` is a place with a type too. It computes all its values, then changes each number into the type of its scoped value, and then calls the
    function. A run of stock Julia showed this order. The first value of a scoped value changes nothing, as before.
  - *The merge with the small forms* (2026-12-23): `T[a, b]` has the rule of each other place, so `Union{Nothing,Int}[1.0]` holds the `Int` 1. It was refused before. Only there, an address becomes one of
    another type, which the small forms brought.
  - *A call of the default constructor with an open value has exact types,* because it selects no method when the program runs. The word `exact_types` accepts it.
  - *A constructor that Julia finds ambiguous* (2026-12-23, found by the random programs): Julia has methods of its own that make a value of a type below `AbstractChar` or `Number`. For a `Letter <: AbstractChar` with a
    field `Int`, Julia refuses `Letter(Int8(1))`. The compiler has no such methods, so it refuses the call at the edit. The rule comes from runs of stock Julia with about 20 structs.
  - *Two older faults that the random programs found.* A line with a range, such as `for index in f(a, b):3`, could have more than 100 letters, because the print did not count what follows the `:`. It is corrected.
    The text of a `TypeError` names the types of a union in another order than Julia. This stays, and [language.md](../../documentation/package/compiler/language.md) names it: Julia puts the types with one value
    first, then those without a pointer, then the others, each by its name. A server keeps the text of a result with the numbers of the things and shows it with the names of now, and the old types of an
    explanation can be gone. So the compiler can not know this order for each text. The tests compare the types of a union as a set.
  - *What stays refused:* `Bool(x)` of a number, a float as an exponent, `for i in Int8(1):3`, `['a', 1]`, and an array or a tuple for a place with other numbers.
    [language.md](../../documentation/package/compiler/language.md#limits-of-today) has the list.
  *Done when* each pair of types and each operation gives the bits and the type of stock Julia for 10,000 random pairs of values, with the limits of each type among them. *Needs* no other step.
- [x] **Step 5: operations with open types** (2026-12-23). Section 6 with the two rules for the speed, and a value of an open type that goes into a place with a type.
  *Done when* the random programs of the language use operations with open types, and 3,000 of them give the result of stock Julia or stop with the message of P2. *Needs* steps 2 and 4. A function of the
  language as a value needs step 3 of [the plan of the calls](a-call-selects-its-method-when-the-program-runs.md).
  - *The design* (2026-12-23), a proposal of the assistant inside the rules of section 6:
    1. **An operation with an open value calls the slot `select +(Any, Int)`,** as each other call with such a value. The node of the operation holds the call, so each part of the system that knows a
       call that selects its method knows this one.
    2. **The code of the slot has three ways.** Two values with the type `Int` have their instructions in the slot. Then the run process computes the operation, when no value has a type of the program.
       Else the table of selections gives the method, as today. A slot whose types can have no value of the program has no third way, and asks for no method.
    3. **The run process has two functions for it:** `compute_operation` gives a value of an open type, and `test_operation` gives a comparison. A third one, `convert_value`, changes a value for a place
       with a type. They read the kind of a value in the description of its type, so one function does the work for all types of arrays.
    4. **The fallbacks of Julia are trees of the language:** `language !=(Any, Any)` is `!(a == b)`, with the trees of step 2. The code of the slot calls the tree when no own method takes the values.
       Two arrays and two tuples take the tree of `==` too, because the comparison of their elements can call an own method.
    5. **The type of the result** is the join of the types of the own methods and of the type that the language gives for the types of the call: `x + 1` with `x::Union{Nothing,Int}` is an `Int`.
    6. **P2** has the kind of fault that the use of a field already has: the run process has the text, and no `catch` takes it.
    7. **A condition** with an open type tests for a `Bool` in the code, without a call. `x && y` with an open `y` has the type of `y`, because Julia gives `y` without a test.
    8. **A struct with own methods** gets a second default constructor in the block of its methods, `new Row(Any, Any)`, as in Julia. It changes the values into the types of the fields.
  - *What the work found:*
    - *A bit in the block of the methods* says that the language has the operation too. The design had a row for the language in the block. But a row has an entry, and the entry can not say "no method of
      the program": the run process must then compute the operation, or throw the `MethodError` with the types of the values.
    - *An operation with a written exponent* has a slot of its own, `select ^(Any, ::Int)`. Julia computes `x ^ 2` as `x * x`, and `x ^ n` with a power function, and the bits of a float can differ.
    - *A constructor with type parameters* has only the first default constructor, `Box{T}(Any)` for a type in braces. The second one is for a struct without type parameters, as in Julia.
    - *A function of the language as a value* is also an operator, such as `+` in `reduce(+, items)`. The reader takes an operator before a `,` or a `)` as a name. `getindex` and `setindex!` are no values,
      because `object[index]` is their only call. `push!` gives no value, also as a value, and Julia gives the array.
    - *The index of an array whose element type only the run knows* came with this step, because `compute_operation` reads the type of the elements in the description of the array. So it needs no last part
      after the type parameters. The action `a[b]` of [OperationComparison.jl](../../test/OperationComparison.jl) shows it: it reads a `Vector{Any}`, a `Vector{Int}` and a `Vector{Tuple{Any,Int}}` through a
      variable of the type `Any`, and [OpenOperationTest.jl](../../test/OpenOperationTest.jl) runs a part of these reads.
    - *The proof of all pairs* is the comparison `operations`: 58,995 actions with 45 values. In 16 of its forms, the compiler knows the type of one value, as in `a < Color(2)`.
    - *The box of a number of the text is a constant of the code.* `items[1] = 2` and `a + 1` take no memory for the `2` and the `1`. So the facts `makes_nothing` and `exact_types` do not count such a box.
      A number that changes its type in its place, as in `Union{Float64,Nothing}[1]`, counts, because it is a new value.
    - *A comparison such as `a < b` with a struct of the program at one place* uses the tree `isless(a, b)` also when the language itself computes nothing for the types. The call is an error only when no
      method of the program can fit a call of the tree.
    - *An own `getindex`, `setindex!` or `push!` that takes an array* wins in Julia when it names a type of an array, as `Union{Color,Vector{Int}}` does, and it is ambiguous with `Any` there. The compiler has
      the same rule for exact and for open types, and a test asks stock Julia about each form.
    - *A written exponent below 0 with a value of an open type, such as `x ^ -1`,* is an error. Julia calls `inv` there, and the type of the result depends on the sign of the exponent.
    - *After the error "calls itself and has no written result type", an operation asks no result type.* The question whether a method or the language takes a call has its own function,
      `has_possible_method`. With the result type of `select …`, a second error depended on the order of the questions. The plan of the functions of a struct found this fault for `push!`.
    - *`wait`, `fetch` and `notify` stay calls with exact types.* A wait with an open value would need a wait inside of `compute_operation`. The program writes `x::Task`, and the compiler says so. The value
      of a `notify` can have an open type, as before. A task and a `Base.Condition` are two of the values of the comparison `operations`.
    - *The tree `language ==(Any, Any)` reads its two arrays with a written type,* `select length(::Any)` and `select getindex(::Any, Int)`. Without it, an own `length` that gives no value took the code of
      each open `==` away. Random programs found it.
    - *A measure of the time takes the memory settings of the tests away first.* [Setup.jl](../../test/Setup.jl) sets a search for free memory after each 100 values, a move of all values, and a check of each
      value. With them, `a + b` of two `Int` seemed to need 40 ns, because each result is a new box. The names are `GIULIA_CHECK_MEMORY`, `GIULIA_SEARCH_EACH`, `GIULIA_SEARCH_EACH_CHECKS` and
      `GIULIA_MOVE_ALL`, and [run-measures.jl](../../test/run-measures.jl) deletes them at its start.
    - *The instructions* (2026-12-23), for one round of a loop that reads two values from a `Vector{Any}`, does the operation, and puts the result into a `Vector{Any}`. Other work on the machine does not
      change them. The last two columns are without the loop, which needs 21 in Giulia and 55 in Julia:

      | Operation | Giulia | Julia 1.14 | Giulia, only the operation | Julia, only the operation |
      |---|---|---|---|---|
      | `a + b`, two `Int` | 54 | 247 | 33 | 192 |
      | `a + b`, two `Float64` | 166 | 297 | 145 | 242 |
      | `a < b`, two `Int` | 58 | 240 | 37 | 185 |
      | `a < b`, two `Float64` | 163 | 233 | 142 | 178 |
      | `a == b`, two `Int` | 58 | 235 | 37 | 180 |
      | `a == b`, two texts | 201 | 231 | 180 | 176 |
      | `length(a)`, an array | 156 | 227 | 135 | 172 |
      | `a[2]`, a `Vector{Int}` | 196 | 245 | 175 | 190 |
      | `a[2]`, a `Vector{Any}` | 180 | 230 | 159 | 175 |
      | `a + 1`, with an own `+` of a struct | 291 | 293 | 270 | 238 |
      | `Float64(a)`, an `Int` | 234 | 1,710 | 213 | 1,655 |

      Each operation of measure 2 needs fewer instructions than Julia, also without the loop. Two others need more there: `==` of two texts 2 %, and an own `+` 14 %, whose call goes through the table of selections.
      The first form needed 333 and 280 for the two indexes, more than Julia. So the run process has a short way for an element that is an address, an `Int` or a `Float64`, and one for two `Float64`.
  - *The times of measure 2* (2026-12-24 at 08:00, two runs in a quiet machine, 5 x 20 million rounds, the smaller time; ns for one round of the loop):

      | One round | Giulia | Julia |
      |---|---|---|
      | the loop alone | 0.5 | 2.0 |
      | `a + b`, two `Int` | 3.1 | 8.8 |
      | `a + b`, two `Float64` | 8.0 | 10.7 |
      | `a < b`, two `Int` | 3.2 | 8.0 |
      | `a < b`, two `Float64` | 7.4 | 7.9 |
      | `length(a)`, an array | 7.8 | 8.5 |
      | `a[2]`, a `Vector{Any}` | 7.1 | 7.6 |
      | `a[2]`, a `Vector{Float64}` | 9.3 | 10.6 |
      | `a[2]`, a `Vector{Int}` with numbers over 1000 | 9.2 | 11.9 |
      | `a[2]`, a `Vector{Int}` with the numbers 1 to 3 | **9.1** | **8.6** |
      | not in measure 2: `a == b`, two texts | **9.0** | **7.8** |
      | not in measure 2: `a + 1`, with an own `+` of a struct | **12.1** | **10.5** |

      The rows with a `Vector{Float64}` and with numbers over 1000 come from one run. The limit holds for each row of measure 2 but one: an index that gives a small `Int` needs 0.5 ns more. Julia has a ready box
      for each number from -512 to 511, and Giulia makes a new one. The loop alone needs 1.4 ns less in Giulia. Without the loop, three more rows need more time than Julia: `a < b` of two `Float64` 1.0 ns,
      `length` 0.7 ns and `a[2]` of a `Vector{Any}` 0.9 ns. This difference is not exact, because the processor does a part of the loop and of the operation at the same time. Giulia needs fewer instructions
      there, but it finds the kind of each value with six reads, one after the other: the type, the place of its description, three counts in it, and the kind behind them. The two rows outside of measure 2
      have more instructions than Julia without the loop, as the list above says. **The owner accepted these times on 2026-12-24.**
  - *The parts:*
    - [x] Part 1: the operators and the comparisons, with the fallbacks and the message of P2 (2026-12-23).
    - [x] Part 2: `length`, `copy`, `pop!`, `push!`, an index, `sqrt`, `round` and the changes of a type (2026-12-23).
    - [x] Part 3: the conditions, the places with a type, and the constructors (2026-12-23).
    - [x] Part 4: a function of the language as a value (2026-12-23): each one that takes methods of a program, such as `==`, `<`, `!`, `+`, `isless`, `length` and `push!`, as in `reduce(+, items)`.
      These stay out, and a program writes a closure for them: `getindex` and `setindex!`; each function that takes no own method, such as `string`; `===` and `isa`; a type as a function, as in
      `map(Label, texts)`; and keywords in a call of a value.
    - [x] Part 5: the comparison of each pair of types with stock Julia, the random programs, both servers, the documents and the measures (2026-12-23). The times of measure 2 are in the table above (2026-12-24).
  - *The first run of all tests* (2026-12-23) found these points:
    - *One fault of the run process.* `2 * String[]` threw a `MethodError`, and Julia gives an empty array. Julia has a method for a number and each array, and only an element can have none.
    - *One gap of the random programs.* They asked `===` about a tuple that can hold a struct with a field of an open type, and the compiler refuses this question.
    - *Four tests had the results from before this step.* A width that is an `Int` or `nothing` goes into `+` and `<` without an error now, so its callers compile and run. A struct without a method of its
      own changes a value in the code of the caller, so its first method changes this code, and a field type with an error does not block the caller. The run says that no method changes a `Box` into a
      `Shape`. For `wrap == 0`, Julia finds a wider type than the compiler, because it counts `missing`.
    - *Two faults about an own `==` or `isless` with an error.* `a <= b` and `a != b` reach it through a tree of the language, and both servers said "a fault in the server". `find_select_obstacle` names
      now the tree without a result, and the own method behind it. And the new server ran a test that reaches an own `==(Color, Color)` through the comparison of two arrays, though its compiler refused
      this method. `can_select` in [ShowAnswer.gl](../../server/ShowAnswer.gl) counts these methods too. A test in [OperationServerTest.jl](../../test/OperationServerTest.jl) has ten such comparisons.
    - *The same fault with a comparison as a value* (2026-12-24, round 202612240266 of `builds`). `hide(>=)` reaches an own `<`, `<=`, `==` or `isless` through the tree of `>=`, and the answer about the function
      named only the type of `>=`. So an error in the own `<` did not count as an obstacle, and both servers and `build` then failed at the missing code. `find_function_value_type!` in
      [Checker.gl](../../compiler/Checker.gl) names the tree of the comparison too. A check of 555 pairs of a function as a value and an own method with an error finds no other gap.
    - *A comparison with a value that is no array and no tuple needs no tree.* `a == 1` compiles also when the tree of the arrays has an error, because `test_operation` gives a comparison to the tree only
      for two arrays or two tuples.
    - *Two more gaps of the random programs.* `(x)::S2(1)` is a test of the type `S2` in Julia and not a call, so the text has one more pair of brackets. And a call whose value nobody uses has no test of
      a type.
    - *One gap of the comparison `questions`.* It asks the machine code of each function about the steps of the fact `exact_types`, and it did not know `convert_value`. The fact was right.
    - *A tree of the language can have an error.* With an own `==` that takes a tuple type, or that gives no value, the tree of `a != b` has an error, and so has the tree of two arrays. The compiler took
      this result for `nothing` and stopped, and both servers said "a fault in the server". Now `select !=(Any, Any)` has the error of its tree as its result type, as a call with exact types has it, so
      each call shows the reason. `==` and `!=` as values have the same check. The comparison `questions` found this with round 1005.
    - *`String[] / [1, 2]`* threw a `MethodError` too, and Julia has a method for two arrays. The complete comparison of all pairs found it.
    - *A struct below `Integer` is a whole number of Julia.* `round(count)` of a `struct Count <: Signed` threw a `MethodError`, and Julia has a method. The session of the numbers in texts found it. No value of the
      comparison of all pairs had this supertype. With one, it showed the same fault in `&`, `|`, `xor`, the shifts, `'b' + count`, `"ab" ^ count` and `items[count]`.
    - *`push!(a, b)::T` as a value* is an error when `a` can be an array, because `push!` of an array gives no value. The random programs do not write this form.
    - *`tryparse(Int, text) + 1` is no error now.* The program stops with a `MethodError` when the text has no number, as in Julia.
    - *An own method that misses a keyword* has code, also when its function is a value. With `Base.xor(mark::Mark; level::Int)`, the call `action(mark)` with `action = xor` throws the `UndefKeywordError` of
      Julia. The compiler gave the slot no code, because it took each error of the result type for an error in the tree of a comparison. Round 21086 of `language` found it.
  - *The proof against stock Julia* (2026-12-23):
    - The complete comparison of all pairs has 58,995 operations with 45 values. None is wrong, and 3,411 stop with the message of P2.
    - 3,300 random programs of `language` with 19,800 calls use operations with open types: 165 rounds with the seeds 21000 to 21149 and 22000 to 22014. Each call gives the result of stock Julia, or stops with
      the message of P2, as 96 calls do. The round 21086 first found the fault with the keyword above. 149 of the rounds ran before its correction, which changes only programs that had this fault.
    - The rounds of `operations`, `servers`, `instances`, `memory`, `questions`, `reader`, `executables`, `texts` and `programs` show no difference. They ran before this correction too.
  - *What stays refused with a value of an open type:* a loop over it, a range with it, a text with it, `x ^ -1`, a wait, and `getindex` and `setindex!` as values.
    [language.md](../../documentation/package/compiler/language.md#limits-of-today) has the list. The pairs that stop with the message of P2 are operations of arrays, of tuples and of texts that Julia has, such as
    `2 * [1, 2]`, and the numbers that a program defines below `Integer` or `Real`.
  - *`end` in the index of a value of an open type, a proposal of the assistant* (2026-12-24): it gives the last index of the value that the run has there. The first form of this step wanted to refuse it, but the
    checker never did. `value[end]` with a variable that holds a vector gave the element of Julia, and programs can use it, so a refusal would break them. The other forms were wrong:
    - *A value that is no variable,* such as `f(x)[end]`, stopped with "the index 0 is outside". The index is a call there, and its code did not keep the value for the `end`.
    - *A text or a tuple,* also in a variable, had its first bytes or a type as the last index.
    - *`f(x)[end] = 1` called `f` two times, without an error.*
    - *`f(x)[end]` in a default value or in a condition* stopped the compiler, also when `f` gives an exact type.

    One cause was common: the object of such an index went into a variable of the method, and only some places wrote it there. A default value and a `provides` have no such variables. The code now computes
    the object one time and gives its value to each `end` of the index, without a variable. For a value of an open type, the run process gives the last index with an operation of its own, number 39.
    A symbol, `nothing` and a struct throw the `MethodError` of `lastindex`, as in Julia, and the facts of a method know this exception. A random program with type parameters found the first fault. The
    random programs of `language` left out an `end` in the index of an open value, and now they write it. They found the fault of the default values.

    With an own `getindex` of two indexes, the `end` in `items[own, end]` was the count of the elements of `items`, without an error. In Julia it is the last index of the second dimension, which is 1 for a
    vector. It is 1 now, and `items[end, own]` stays the count. For each other object with two or more indexes, the checker refuses an `end`: Julia throws a `MethodError` for a text and for a tuple, and a
    program that needs this form for a value of an open type can test the type first.
  - *The cost in bytes:* the run process holds the code of the operations with open types, 35 KB. Each executable has a copy of it, also when its program has no
    such operation, so a small program needs 229,000 bytes in place of 192,000. The build knows which definitions a program reaches, so a later step can leave this code out. A compile of it for size and not for
    speed would save 8 KB. It is not done, because the operations would become slower.
  - *The records that got worse:* the owner accepted them on 2026-12-23, with these limits: 20 % for the size of an executable, 19 % for the small run process, 14 % for `giulia`, 10 % for one row of the command
    `show`, 7 % for the seed, and 6 % for the rows of the compiler and the builds. The owner accepted 2.1 % for `show main wrap` after an edit of 100 functions apart. For its older source of 2bb1785, the compiler needs 0.4 % more instructions, inside measure 6.
  - *The cost in memory of the tests:* a process of the comparison `questions` needs more memory: 6,119 MB for the round 1022, and up to 5,947 MB for the other
    rounds. The branches before this one needed 4,997 to 5,244 MB. The cause is not measured. The compiler, which this comparison holds as a program, has 73 functions more. The runner gives such a process 6.5 GB now.
- [x] **Step 6: questions about types.** Section 9. `ismutable` and `isbits` came first, on 2026-12-24, because the cells of the editor use them. The other functions landed on 2026-12-25 (entry 3188): [what step 6 built](#9-questions-about-types).
  *Done when* each function of section 9 has a test that compares with stock Julia, and the last two rows of section 10 come from the real server. *Needs* functions as values, step 3 of the plan of the calls, for
  `list_argument_types` and `nameof(f)`. `Type{T}` and `Val{key}` need its step 4.
- [ ] **Step 7: the proof and the measures.** Section 12, with a report in this plan. It comes after the JSON editor, as the last step of each language plan.

**The order after step 4, a proposal of the assistant** (2026-12-23), which the session of the type parameters needs too: step 5 comes next, and part 3 of the type parameters comes after it, in
[the plan of the calls](a-call-selects-its-method-when-the-program-runs.md). Step 5 has the index `items[1]` of an array whose element type only the run knows, so nothing of it stays for a later part.

**The order.** Steps 2 and 3 come first, because the tests of the cells need them. Steps 2, 3 and 4 do not need each other. The JSON editor needs steps 5 and 6 too: the kernel finds the wrappers and
the backends of an editor in the methods of a function.

### What step 2 gave

**A program writes methods of brackets, of 16 operators, of 12 functions of the language and of its types of plain values for its structs,** as in Julia. [language.md](../../documentation/package/compiler/language.md#the-own-methods-of-an-operation) has the
list, the rules and the messages, and [decision 143](../../documentation/design/architecture-decisions.md#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs) the design.

**A program without such a method has the machine code of before.** The compiler of `main` and that of the branch compiled the same 302 programs with 18,793 functions: the compiler itself, the program of the language tests, and 300 random
programs. The texts for LLVM of 300 programs are equal. In the other two, a function that only a default value calls has no number in the code any more, so each later number is one lower. This is the
correction of a fault of `main`, below. Without the numbers, the code of these two is equal too.

**The cost of an edit,** from the server in the language, in a program with 401 functions, where 100 functions compare two colors and 100 tests reach them:

| Edit | Functions that compile | Tests that run |
|---|---|---|
| a new struct with its own `length` | 0, because no test reaches it | 0 of 200 |
| the first own `==` of `Color` | 101 | 100 of 201 |
| a new body of it, of which each caller holds a copy | 101 | 100 of 201 |
| a new body of it that is too large for a copy | 1 | 100 of 201 |

Section 10 expected 1 function for the first edit. The server compiles a function only when a test needs it.

**The cost for a program without such a method,** from `run-measures.jl exact` on 2026-12-22, against the records of `main` (4465401):

| What | Instructions |
|---|---|
| an edit with its tests, 10,000 functions | the same, inside the step of the row |
| the compiler compiles its source of 2bb1785, which has no new part | 0.46 % more; measure 6 allows 2 % |
| `load` of 10,000 functions into an empty store, and `load` of one commit of ten | 0.72 % and 0.67 % more; the step of the rows is 0.5 % |
| the first build of the compiler, which has 1,082 functions in place of 1,044 | 3.4 % more, and its file has 3.1 % more bytes |

The first form cost 0.93 % in the second row. It made the text of the slot, such as `+(Int, Int)`, for each operation, also when no method of the program could take the values. After the third row was measured, three parts of a load
became smaller: the question if a name is a function of the language, the look at each expression for `x[]`, and the walk over all things for the file `numbers`. The run before the land measures this row again.

**The proof against stock Julia.** The random programs have up to eight own operations each. In the last 52 rounds of `language`, all 6,240 calls gave the result of stock Julia. The other kinds of random comparisons have own
operations in their programs too, where the kind makes programs, and none of them found a difference at the end.

**What the assistant decided in the work.** These are proposals, and the owner can change each one:

1. *The function of the language is a thing that no program has.* Its number is its name. So a method of `length` can belong to it, and an edit of the function itself stops with an error.
2. *The name alone means its own methods.* `giulia show main length` shows the one own method, or the answer lists all and asks for the types.
3. *The fallbacks are trees of the language,* in made slots such as `language !=(Color, Color)`. So the first own `==` compiles the callers of `!=` again without a rule of its own.
4. *Only brackets call `getindex` and `setindex!`.* A call by the name is refused, because one meaning has one form. The editor has one such call, `setindex!(get_document(x), get_document(value), key)` in `ReferencedDocument.jl`, and
   the converter can write it with brackets.
5. *`isless` of two numbers of one type, two characters and two `Bool`* came with this step, because an own `isless` of a struct compares its fields with it.
6. *An operator with a written negative exponent,* `color ^ -1`, is refused. Julia calls `inv` there, and Giulia has no `inv`.
7. *In git,* the line of an own method in the file `numbers` starts with the name of the function: `==(12, 12) v5t8q1x4zn`.
8. *`uses` and the callers of an own method* come from the answers of the checker, because the text `a + b` names no method. They go through the methods that the compiler makes, so `uses` of `==(Color, Color)` finds `a != b`. The field
   `callers` names no function that selects the method only when it runs, as before this step.
9. *A small merge* of an own method, `giulia merge alice main --only '==(Color, Color)'`, brings its group and not the function, which each program has.

**Faults of `main` that the work found, and that are corrected:**

- The reader took `2true` for two values, where Julia reads a product.
- A default value that calls a function, such as `f(x::Int = large(2))`, gave code that LLVM refused, when another function with a copy of its body called `large` too.
- The server in Julia did not name a function that calls itself as one of its callers.
- `giulia explain` stopped with an error when the way to the difference goes through a function that the compiler makes, such as that of a default value.
- A call that selects the default constructor of a struct when it runs, such as `Row(a)` with a value of an open type, named the struct as the obstacle. When the error is in the type of a field, such as `Union{Paint,Oil}` with a
  wrong `Paint`, the struct itself has no error, and the answer was "a fault in the server". Now the obstacle is `Paint`.
- The reader took `Base.:==(a, b)` for the function `==`, where Julia reads `:=` and `=`.
- The printer wrote `(!a) ^ 2` as `!a ^ 2`, which Julia and the reader take for `!(a ^ 2)`. Without an own `!`, no program without an error has this form. The random comparison `printer` found it before the land.

**The merge with the open types of [plan B](a-call-selects-its-method-when-the-program-runs.md)** gave the random programs own operations and open types together. The arguments of an own operation have exact types, because an operation with a
value of an open type waits for step 5. The random edits can make a function that calls itself again, and this found two faults: the one with the default constructor above, and a circle of calls that goes through an operator of the language,
such as an `isless` that uses `a > b`. The error of such a circle now belongs to `isless`, and each caller of `a > b` names `isless` as its obstacle. One seed of 70 shows a limit that `main` has too: of two methods with an error that a call can
select, the compiler names the first one in the order of the random numbers. The plan [the compiler names all](the-compiler-names-all-and-never-picks-one.md) corrects it.

**What stays out until a later step:** an operation with a value of an open type (step 5), two kinds of numbers (step 4), `hasmethod(length, …)`, which needs a function as a value, and `NAME[]` with a constant.

## 12. The proof and the measures

**The proof.** 10,000 random edits of random programs with all parts of this plan. Four things must hold:

1. each kept result is equal to one of an empty store;
2. each test gives the result of stock Julia, also when it throws, or stops with the message of P2;
3. each call selects the method that Julia selects, or stops with the names of two methods;
4. a program without the parts of this plan has the machine code that it had before.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Step 1 measured 2 to 4 with a C program that has the rules C1 and C2 of section 6, and they hold.

| | Measure | Limit |
|---|---|---|
| 1 | `c[]` with a known struct, against the read of its field | the same time, and the mark of the method |
| 2 | `a + b`, `a < b`, `length(x)` and `items[i]` with open types | the time of Julia |
| 3 | a call with one keyword that selects its method when the program runs, against the same call without a keyword | 2 ns more |
| 4 | `invoke` with written types, against a call with exact types | the same time |
| 5 | from a new method of `==` to its test results, in a program with 10,000 functions; median of 100 | 100 ms |
| 6 | the compile of the compiler by itself, which uses no new part | 2 % slower than before this plan |
| 7 | the share of the methods of the editor that the converter can write and Giulia accepts | a report after each step |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 13. What changes in the system

- **The compiler:** the names of the operations become functions with methods in [Reader.gl](../../compiler/Reader.gl), [Checker.gl](../../compiler/Checker.gl) and
  [Selection.gl](../../compiler/Selection.gl). [Keyword.gl](../../compiler/Keyword.gl) gives the entries of a block, and [LlvmOperation.gl](../../compiler/LlvmOperation.gl) the methods of the language for open types.
- **The run process:** the table of selections with the types in its rows, the operations of two numbers and of an array whose types only the run knows, the names of now, and the stop of P2.
- **The record of a test:** the rows `name T` and the rows with a list.
- **The store:** a method can belong to a function of the language. The old seed starts a clone of step 2, so this step has no new seed.
- **The documents:** [language.md](../../documentation/package/compiler/language.md) gets the forms, and three of its limits go away: a call with keywords, a function that only takes a float, and a value of an open type for the default constructor. Decision 1 gets P2 as an exception: a program can stop where Julia goes on.
- **Two other plans change with this one.** A row of the design of [plan A](the-language-gets-the-values-of-julia.md) says that `1.5 + 1` stays an error, and [the plan of the
  calls](a-call-selects-its-method-when-the-program-runs.md) refuses operations with open types and leaves `invoke` and `methods` out. Both say now that this plan changes it.

## 14. Not in this plan

- **`isempty`, `string` and each other function of the library.** They are ordinary functions, so a program can add a method already when the library has them (step 5 of plan A). `iterate`, `hash` and `isequal` stood here too. They are functions of
  the language with own methods since 2026-12-24, by part 3 of [step 4 of plan C](the-program-gets-its-memory-back.md#18-the-design-of-step-4).
- **Methods of `convert`.** The editor has 10, such as one from a number to a `Spacing`. A place with a type converts only a number, a `Bool` and a `Char`. Step 3 of the port needs none of them, and the owner decides about them before the JSON editor.
- **`x[end]`.** Step 4 of plan A brings it. On a struct it calls `lastindex(x)`, with the rule of section 4.
- **Arithmetic of arrays,** such as `[1, 2] + [3, 4]`. It comes into the library when a program needs it.
- **`which`, modules, and the documentation of the Julia program.** These places of the editor get another form in the port.
- **Conditions of a method with keywords.** The limit stays.

## 15. Risks

- **The machine code of today changes by accident.** Each operation of each program goes through the changed parts of the compiler. The fourth point of the proof guards this, from step 2 on.
- **Other branches change the same files.** The branch `open-types-proof` changes `Checker.gl`, `Keyword.gl`, `Selection.gl` and `SelectionCode.gl`, and the closures will change them too. Each step starts
  from the newest `main`, and lands before the next one starts.
- **An operation is slow, and nobody sees it.** `exact_types` and the command `giulia codes` find such places. Neither exists yet.
- **An own `==` or `getindex` can do everything,** for example write a file. So a reader can not know from `c[]` alone that it only reads. This is the same in Julia, and the facts of the method say it.
