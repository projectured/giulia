# A call selects its method when the program runs

> **Status (2026-12-22):** approved by the owner, who decided its main points in a discussion on 2026-12-17. Step 1, the probe, is
> done. Parts 1 to 3 of step 2 are done: abstract types, unions, `nothing`, the boxes, the selection of a method in the compiler, and the calls
> that select their method when the program runs, with the record of a test and `===` of two values of open types. Part 4 is done: the methods of a type, the default
> constructor as a method, and a method inside its struct. Part 5.1, `hasmethod`, and part 5.2, the warning for two methods without a
> winner, are done, and main is merged in (2026-12-20). Part 5.3, an instance with open values, is done with option B, which the owner chose on 2026-12-20, and each run process has the names of the types beside its table. Main is merged in again after 5.3. Part 5.4, the report of a fault with open values, is done (decision 115), so part 5 is done. Part 6.1, the random programs of the language with open types, is done: it found four faults, and a selection that stops in an executable or in the run of a program names the methods as the program shows them (decision 130). Part 6.2, the programs with tests and the edits of the servers, is done. It corrected the fault of seed 1003, a fault of the functions with keywords in the server in the language, the names of a selection that stops, the narrowing to a struct with an error, and the obstacles behind a call with open values in both servers. A branch whose test can never hold now has no check and no code, which the owner chose on 2026-12-22 (decision 102). A call by name gives no value when a method that can fit comes back without one (decision 131). The method that a call with open values names as its obstacle depends on the long numbers of the store, and [a plan of its own](the-compiler-names-all-and-never-picks-one.md) corrects this. The obstacle of a default constructor is its struct. Part 6 is on `main` up to here since 2026-12-22. Part 6.3, the rows of section 10 from the real server, is done. Part 6.4, the measures on a quiet machine, is done, and [section 13](#13-the-proof-and-the-measures) has the report: a call holds its limit against Julia, and the time of an edit, the time of the compiler and the memory of the selections do not hold theirs. The same section has what the owner decided about these three. A selection is faster than in Julia, except for functions with two or three methods. The first rule did not fit some methods of the editor, so the owner approved a better one. It is the second of five language plans for the port of the projectured editor. Step 2 starts now, and not
> after the server is a Giulia program. [Section 16](#16-the-order-of-the-language-plans) has the reason and the order of all language plans.

## 1. The goal

Today each call in Giulia knows its method before the program runs, because no type is abstract. The editor is
not like that. Without abstract types, the language can hold only 18 % of its methods. After this plan, the language has abstract types, closures
and type parameters, and a call can select its method while the program runs.

This plan answers one question:

**Can a program select its methods while it runs, be as fast as in Julia where it matters, and still never wait for the
compiler?**

| Goal | What this plan gives |
|---|---|
| short cycle | A new method or a new type compiles only itself, and repeats no test that did not use it. |
| memory | A method normally has one machine code, for all types. Julia has 65,840 codes for 15,214 methods of the editor. |
| speed | An agent asks for one code for each type where it matters. A command finds these places with a measure. |
| the port of the editor | With plan A and this plan, the language has the features of about 79 % of the methods of the editor. |

**The five language plans for the port:** A. [values](the-language-gets-the-values-of-julia.md), such as tuples, symbols and keyword arguments;
B. this plan; C. [memory and
faults](the-program-gets-its-memory-back.md); D. [fields by
name](a-field-is-found-by-its-name.md); E. [the outside](a-program-has-tasks-files-and-processes.md), such as files, tasks and threads.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | One machine code for each method is the normal case. | the owner, 2026-12-17, after the first measure of section 3 |
| 2 | An agent asks for one code for each type with a type parameter. No rule of the compiler selects methods for this. | the owner, 2026-12-17 |
| 3 | Each method with a type parameter also has one general code, which works for all types. So no program waits for the compiler. | the owner, 2026-12-17, after the second measure of section 3 |
| 4 | The exact codes come from the text of the program and from its tests. An earlier run of the program changes nothing. | the owner, 2026-12-17 |
| 5 | The compiler finds the type of a call that selects its method at run time. A promise is possible, and not necessary. | the owner, 2026-12-16 ([decision 22](../../documentation/design/architecture-decisions.md#22-the-compiler-finds-the-type-of-an-open-call-and-a-promise-is-possible)) |
| 6 | A call goes to a slot that is named by what the caller knows. A closure is named by its place. The use of a field reads only this field. | proposals of step 1 of the plan of the compiler (decisions 19 to 21) |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan. The probe of step 1 added the four points at the end
of section 3, which the owner approved on 2026-12-17.

## 3. What the measures showed

The first two measures used the projectured editor in Julia, because Giulia can not run it yet. The unit is one key press in the
JSON example: from the key to the complete new print, without the window. The instructions are exact to 1 %, and other work
on the machine does not change them.

**Is one code for each method fast enough? No, but a few methods cause most of the loss.**
[one-code-costs.jl](../../probe/one-code-costs.jl) gave each method of the editor one code for its declared types. The
library of Julia and the methods with a type parameter kept their exact codes.

| Methods that have exact codes | Key press | Against Julia | Print of the XML example, against Julia |
|---|---|---|---|
| all, as in Julia | 4.5 to 4.7 ms, 66 M instructions | 1 | 1 |
| none | 20.9 ms, 352 M instructions | 4.5 | 4.7 |
| the 10 most important of 1,600 | 9.4 ms | 2.1 | 2.0 |
| the 20 most important | 8.0 ms | 1.8 | 1.7 |
| the 50 most important | 6.0 ms | 1.3 | 1.4 |
| the 200 most important | 5.8 ms | 1.3 | 1.3 |

The comparisons use processor cycles, which differ by up to 8 % from run to run. The search did not see the XML example. The first 50 methods have
no common sign: 18 have an argument with an abstract type, 17 have one without a type, and 15 have both. So the compiler can not guess them.

**Is the general code fast enough? Yes, because it runs rarely.**
[general-code-costs.jl](../../probe/general-code-costs.jl) ran 53 example documents, each with a print and many keys. One
document needs about 1,400 lists of types, with those of the library. How many of them did no document before it use?

| Documents that ran before | New lists of types, median | Their share of the calls, median and most |
|---|---|---|
| 1 | 571 | 1.2 %, 6.8 % |
| 8 | 145 | 0.05 %, 4.5 % |
| 32 | 32 | 0.006 %, 1.1 % |
| 52 | 16 | 0.001 %, 0.9 % |

When only one other document ran before, about 500 of the 1,431 lists of the JSON example are new. With general code for them, a key press
needs 5 to 9 M instructions more, in three cases. This is 6 to 11 % of the key press with 200 exact methods. When all other types of documents
ran before, no list is new.

**Limits of the measures:**

- The general code is that of Julia. Giulia selects a method in another way, and its general code is faster, as the next measure shows.
- The probe itself makes the calls of general code slower, with and without exact codes. So only the difference counts. An earlier form of
  the probe gave 5 to 18 %.
- Five examples are not in the count. Julia crashed in the first of the four examples with formulas, and `json_file_view` did not end in 3
  minutes. Nobody looked for the causes.

### What the probe of step 1 showed

The first form of the rule in section 6 was: *of the methods that fit, the one that accepts the fewest types wins: each call that fits it must also fit the others.*

**Does the first rule select the method of Julia? Not always: it finds no winner for some calls of 84 functions of the editor.**
[select-methods.jl](../../probe/select-methods.jl) took the 3,959 functions of the loaded editor that have two or more methods, with one or more of the editor. They have 31,555 methods. These
numbers also contain the functions that make a value of a type, such as `Label(...)`. The lists of types come from two places: the lists for which Julia compiled a method when one of four groups of 18
example documents ran, and lists that the probe made by chance so that they fit the methods.

| | Compiled lists, for each group of examples | Lists by chance |
|---|---|---|
| lists for which Julia selects a method | 35,437 to 38,021 | 696,812 |
| the first rule finds no winner | 651 to 678 | 7,499 |
| the better rule below finds no winner | 604 to 625 | 362 |
| one of the two rules selects another method than Julia | 0 | 0 |

The cause is a method that accepts any number of arguments, beside one that accepts each type. 84 functions of the editor have both, and most of them make a document. The editor also adds 120
such methods to `push!`, `firstindex`, `lastindex` and `isempty` of Julia. The 72 examples use only one kind of these calls, `isempty` of a list of cells.

```julia
PaneGroup(items::Document...)         # any number of documents
PaneGroup(items)                      # one value of any type

PaneGroup(page)                       # both methods fit. Julia takes the first one.
```

The first method also accepts calls with two or three documents, so neither of the two accepts fewer calls than the other one.

**A better rule.** A call has a fixed number of arguments. So the rule looks only at calls with this number: *of the methods that fit, the one wins that accepts the fewest types for this
number of arguments.* For one argument, the first method accepts a `Document` and the second one accepts `Any`, so the first one wins. If two methods accept the same of these calls, the one that
accepts fewer of all calls wins.

**What remains is in the library of Julia, with one method of the editor.** For 67 pairs of methods, only Julia finds a winner. They are in 16 functions: `convert` (22), `*` and `==` (7 each), `in` (6),
`-` (5), `vcat` (4), `+` and `peek` (3 each), `copy` and `iterate` (2 each), and `eachindex`, `eltype`, `getindex`, `length`, `show` and `summary`. The causes:

| Cause | Example |
|---|---|
| each of the two methods has the narrower type at another place | `getindex(::Array, ::AbstractUnitRange)` and `getindex(::Array, ::AbstractRange{Int64})` |
| one method asks for a type, and the other one for two equal types | `*(::Complex, ::Complex)` and `*(::T, ::T) where {T<:Number}` |
| a union, of which one part is not below the other type | `eachindex(::IndexLinear, ::Union{Array,Memory})` and `eachindex(::IndexLinear, ::AbstractVector)` |
| a type parameter whose limit stands only in the definition of the struct | `in(x, ::KeySet{<:Any,<:Dict})` and `in(x, ::KeySet)` |
| the type without values | `convert(::Type{Union{}}, x...)` and `convert(::Type{T}, ::Number) where {T<:AbstractChar}` |

The method of the editor is `convert(::Type{ImmutableList{T}}, ::AbstractVector)`, beside `convert(::Type{T}, ::T) where {T<:AbstractArray}` of Julia. No example calls it with a value that is an
`ImmutableList{T}` already. One more method for this value gives it a winner. Giulia has its own library (plan A), so the methods there get a form with a winner. In all these cases the run stops and
names both methods. The rule never selected another method than Julia.

**The two questions of the rule need no type system of Julia.** Does a type fit, and does a method accept fewer types than another one? [fit-types.jl](../../probe/fit-types.jl) answers both in 89 lines. For
1.7 million pairs of a list and a method, each answer is that of Julia. For 9.3 million pairs of two methods, 33 answers differ, because the form of a type has rare cases. With these answers, the
better rule selects the same method for each list, and it also finds the method of Julia for 3 of the 362 lists without a winner.

**Is a selection as fast as in Julia? Yes: it needs 0.13 to 0.63 of the time.** [selection-costs.c](../../probe/selection-costs.c) has the form of sections 5 to 7, and
[selection-costs.jl](../../probe/selection-costs.jl) does the same work in Julia. The numbers are ns for each call, with 10,000 calls in a row and types in an order by chance:

| | C, in the form of this plan | Julia 1.14 |
|---|---|---|
| the first call for a list of types, with 401 methods | 340 to 440 | 990 to 1,045 |
| a direct call through the program table | 1.2 | 1.2 to 1.4 |
| a call that selects, with values of 1 / 2 / 16 / 400 types | 1.6 / 6.5 / 10 to 11 / 12 | 5.5 / 10 to 11 / 38 / 69 to 76 |
| the same, with an `Int` as one more argument | 1.6 / 6.6 / 10 to 11 / 12 | 12 / 17 / 51 / 86 to 97 |
| the same, and the caller does not know the type of the result | 2.0 / 6.6 / 10 to 11 / 11 to 12 | 8.2 / 13 / 46 / 76 to 83 |
| two arguments without a known type, with values of 1 / 2 / 16 types | 1.7 to 2.2 / 7 to 9 / 11 to 12 | 6.1 / 12 / 76 |
| `isa` with an abstract type | 0.4 | 7 to 8 |
| a very small method with a type parameter: exact code / general code | 0.3 to 0.4 / 2.0 to 3.3 | 0.04 / 12 to 16 |

- **Measure 2 of section 13 holds:** 12 ns against 69 to 76 ns.
- **Memory:** a row needs 32 bytes. A table for 10,000 selections has 16,384 rows and 0.5 MB, so it fits into the limit of measure 6. This is a computed number.
- **One case is slower.** For a function with two or three methods, Julia tests the types in the caller and needs no selection. With two types this takes 1.5 ns, and the
  selection takes 6.5 ns. With 100,000 calls in a row, the processor can not learn the order of the types, and the two need 4.7 and 6.7 ns.
- **General code** needs about 0.2 of the time of the general code of Julia, and 5 to 10 times that of exact code for this very small method.

**Four proposals of the assistant, which the owner approved on 2026-12-17:**

1. **The better rule** replaces the first one. Section 6 has it.
2. **A pair of methods without a winner stays an error,** also when Julia selects one. The message names both methods, and an agent adds a third one or makes one of them narrower.
   The rule of section 4, that each accepted program gives the result of stock Julia, then has this limit, and point 4 of the proof in section 13 too.
3. **A call that selects passes each argument as a pointer,** so a small value gets a box. Each method gets a small second entry, which reads the values from the pointers. The C program works in this way.
4. **No test of the types in the caller,** also for two or three methods. Such a test is a list of methods in the machine code, and each new method would compile each caller again. An agent that
   needs these 2 to 5 ns writes `if x isa Label` itself.

## 4. What the language gets

The last column says how often the editor uses a part. It was counted on 2026-12-17 in its loaded packages, with 50,580
methods. The methods that macros make are in this number.

| Part | Syntax | In the editor |
|---|---|---|
| an abstract type | `abstract type Item end`, `struct Label <: Item`, `Any` | 803 abstract types, 2,881 structs |
| one of several types | `Union{Nothing,Label}`, `nothing` | 1,401 places in `source/` |
| the type of a value | `x isa Label`, `x === nothing`, `typeof(x)` | about 5,800 places with `isa` |
| a method of a type | `function Row(item) ... end`, `new(...)` in a struct | 12,411 methods make a value of a type, and 9,329 have a type as an argument |
| a closure, and a function as a value | `x -> x.size + limit`, `map(get_width, items)` | with this row and plan A, the language holds 72 % of the methods |
| a type parameter | `struct Box{T}`, `function get(box::Box{T}) where {T}`, `T` as a value | 170 methods, 721 structs |
| a name for a type | `const Cell = ReactiveCell{Any}` | |
| the question for a method | `hasmethod(width, Tuple{Label})` | 19 places |

**The rule stays:** each accepted program gives the result of stock Julia, also when a call finds no method. It has one limit: for some pairs of methods, only Julia finds a winner, and
the run stops (section 6).

## 5. A value whose type the caller does not know

A value of an exact type stays as it is today: an `Int` in a register, a small struct in registers, and a pointer for data that can
change. A variable or a field without an exact type, such as `item::Item`, holds **one pointer**. The memory behind it
starts with the number of the type:

```
struct Row                      Row             Label
    item::Item        ──>       type: Row       type: Label
end                             item: ─────>    size: 2
```

- **Each struct and each array behind a pointer has this number,** in the 8 bytes before its data. Four of these bytes are
  free for plan C.
- **A small value gets a box** when it goes to such a place. `nothing` is one fixed place in memory. `===` compares
  the contents of two boxes, as in Julia.
- **The number of a type belongs to the store,** as the number of a slot. So the machine code is the same in all
  processes. A type that only the program makes, such as `Box{typeof(x)}`, gets a number of the process.
- **A description of each type is data** that all processes share: its struct, the values of its parameters, the abstract
  types above it, and the place and the type of each field. `isa`, the general code and plan C read it.

**Rejected:** two words for such a place, the type and the value. An `Int` then needs no box, but each field and each element of a
`Vector{Any}` has the double size, and a thread can read one word before the other one is written. **Rejected:** all fields of type `T` as
pointers, so that a struct has one layout for all `T`. A `Vector{Int}` then needs a box for each number.

## 6. How a call selects its method

```julia
function get_total_width(row::Row)
    return width(row.item) + 1                      # `width` has a method for `Label` and one for `Icon`
end
```

The caller knows only `Item`. So it calls the slot "`width` for an `Item`". Behind this slot is a small code, which looks into
the **table of selections** of its process:

| Slot | Types of the arguments | Method | Code |
|---|---|---|---|
| `width` for an `Item` | `Label` | `width(::Label)` | its machine code |
| `width` for an `Item` | `Icon` | `width(::Icon)` | its machine code |

- **The first call** for a list of types finds no row. A function of the system then selects the method with the rule
  below and adds the row. Each later call finds the row.
- **The key has only the arguments that the caller does not know.** In the editor, 1,134 of the 1,317 functions with
  many methods differ in the type of one argument only.
- **No machine code holds a list of the methods or of the types.** So a new method compiles only itself, and a new type compiles
  nothing.

**The rule.** A method fits when each argument is of its declared type. Of the methods that fit, the one wins that accepts the
fewest types for the number of arguments of the call: each call with this number that fits it must also fit the others. If two methods accept the same of these calls, the one that
accepts fewer of all calls wins. When there is no such method, the run stops:

| Case | In the run | In the answer to the edit |
|---|---|---|
| no method fits | `stopped`: "no method `width` for `Image`" | an error, when no type that the caller can have fits |
| two methods fit, and none of them wins | `stopped`, with both methods | a message that names both. Julia finds 249 such pairs in the editor |

In the second case, Julia selects a method for some pairs. The run stops for them too, and an agent adds a third method or makes one of the two narrower. Section 3 has the pairs that the
probe found.

**How the arguments reach the method.** The caller does not know which method runs, so it passes each argument as one pointer, and a small value gets a box (section 5). Each
method gets a second small entry, which reads the values from the pointers and then goes to its machine code. A caller that knows its method uses the first entry, as today.

**The table is also the record of a test.** A new process starts with an empty table. When a test ends, the rows are the
selections that it made: "`width` for a `Label` is `width(::Label)`". The store keeps them with the result. After an edit, the
test runs again only when a row would be different now, or when a function that ran has changed. `hasmethod` adds a row too, also
when its answer is "no".

**Rejected:** a machine code for each slot that compares the types one after the other. `print_document` has several hundred methods, and
each new one would compile this code again. **Rejected:** a test of the types in the caller when a function has two or three methods, as in Julia. It saves 2 to 5 ns, and each new method compiles
each caller again. An agent that needs this time writes `if x isa Label`.

## 7. The machine codes of a method

```julia
function is_same_family(a::AbstractString, b::AbstractString)                         # one code
function is_same_family(a::A, b::B) where {A<:AbstractString, B<:AbstractString}      # one code for each list of types
```

**Both lines define the same method.** They accept the same types, and Julia replaces the first one with the second. So an agent
that adds a type parameter makes a new version of the same thing, and no caller changes.

| The method has | Its codes |
|---|---|
| only exact types | one, as today |
| an argument without an exact type | one. It reads what it needs from the description of the type. |
| a type parameter | one general code, and one exact code for each list of types that the program is known to use |

**The general code** gets the values of the type parameters as one more argument, a pointer to a list of types. The row in the table of
selections holds this pointer, so the values are found one time for each list of types. An exact code holds its types, so it needs
no such argument.

**Which exact codes exist?** Two places name the lists of types:

1. **The text.** When a caller knows the types, it calls the slot for them, as `get` for a `Box{Int}`. This code is compiled
   before the tests run, as today.
2. **The tests.** The record of a test has each list of types for which a method with a type parameter ran. The server
   compiles these codes after the tests, when no other work waits. A process takes such a code as soon as it exists.

So the program and its tests decide, and nothing else. If an agent wants an exact code for one more type, it writes a test
that uses it.

**A result stays valid when the exact code comes later.** Both codes come from the same definition, so they must give the same
result. The proof of section 13 checks this. The record names the method and not the code, and a program that differs only in
its exact codes repeats no test.

**The command `giulia codes <branch> <test>`** finds where a type parameter helps. It runs the test and takes its record. Then it gives
one method after the other exact codes for the lists of types in the record, and runs the test again. The answer names the
methods that save the most:

```json
{"test": "test_key_press", "instructions": 352000000, "methods": [
  {"method": "is_same_family(AbstractString, AbstractString)", "saves": 33000000, "codes": 1}]}
```

It changes nothing in the program. It counts instructions, and processor time when the system does not permit this.

## 8. Closures and functions as values

```julia
function count_wide(items::Vector{Item}, limit::Int)
    return count_matches(item -> limit < width(item), items)
end
```

- **A closure is a value** with a type, as a struct. Its fields are the variables that it uses from outside, here `limit`.
  Its type is "closure 1 of `count_wide`", and not its text. So a new body of the closure changes no other function.
- **A call of a value** goes to the slot that stands in the description of its type.
- **A function as a value,** such as `width` in `map(width, items)`, is a closure without fields. A call of it selects its
  method as each other call.
- **A variable that changes after the closure was made** is shared, as in Julia. It gets a place of its own in memory. 124
  methods of the editor have one. The compiler finds its type from all assignments, where Julia takes `Any`.
- **`count_matches` has one code for all closures.** With `function count_matches(is_match::F, ...) where {F}`, it has one for each
  closure, and the call of the closure is then direct.

## 9. What the compiler knows about a value

- **After a test of the type,** the compiler knows more. Behind `x isa Label || return 0`, `x` is a `Label`, and `x.size` is
  a direct read. The same holds for `x === nothing`. The variable must not change between the test and the use.
- **The result of a call that selects its method** is the type that all methods give. If they give one type or `nothing`, it is the
  union of both. Otherwise it is `Any`. In the editor, the methods of 571 of 1,261 functions give one type, or one type and
  `nothing`.
- **A use of a field of an object without a known type** keeps the name of the field, as the plan of
  [the bound database](../done/the-program-is-a-bound-database.md) says. This plan refuses such a use. [Plan D](a-field-is-found-by-its-name.md) adds it.

## 10. The cost of an edit

The column is the design "declared" of [count-hard-features.jl](../../probe/count-hard-features.jl), with 100 callers of each
thing. Each cell has the functions that the compiler looks at again / that compile / the tests that run.

| Edit | Cost |
|---|---|
| a method gets a new body | 1 / 1 / 400. Each of the 400 tests runs this method. |
| a new type, with its method and a test | 2 / 1 / 1 |
| a new type without a method | 0 / 0 / 0 |
| a second method for a function that had one | 1 / 0 / 0 |
| a method for a type that a general method served | 1 / 1 / 100 |
| a new method gives another type than the others | 402 / 402 / 300 |
| the same, when the function promises its type | 1 / 1 / 0 |
| a closure gets a new body | 2 / 1 / 1 |
| the function that takes 200 closures gets a new body | 200 / 1 / 100 |

**The real server** gives these numbers for the rows without closures ([run-selection-measures.jl](../../test/run-selection-measures.jl), 2026-12-22, part 6.3),
with the program and the edits of the probe and 100 callers of each kind. "Other blocks" are not functions of the program: the entry of a method for a call that
selects, the list of the methods of such a call, and the description of a type.

| Edit | Probe | Checked again | Compiled functions | Other blocks | Tests that run | Tests that wait for a repair |
|---|---|---|---|---|---|---|
| a method gets a new body | 1 / 1 / 400 | 1 | 101 | 1 | 400 | 0 |
| a new type, with its method and a test | 2 / 1 / 1 | 2 | 2 | 3 | 1 | 0 |
| a new type without a method | 0 / 0 / 0 | 0 | 0 | 0 | 0 | 0 |
| a second method for a function that had one | 1 / 0 / 0 | 1 | 0 | 0 | 0 | 0 |
| a method for a type that a general method served | 1 / 1 / 100 | 1 | 1 | 2 | 100 | 0 |
| a new method gives another type than the others | 402 / 402 / 300 | 602 | 0 | 0 | 0 | 300 |
| the same, when each caller tests the type of the value | not in the probe | 202 | 202 | 7 | 300 | 0 |
| the same, when the function promises its type | 1 / 1 / 0 | 1 | 0 | 0 | 0 | 300 |

The causes of the differences:

- **101 compiled functions for a new body.** `width(Label)` is small, and 100 callers know the type of their value, so each of them has a copy of it
  ([decision 18](../../documentation/design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)). The probe made no copies. A
  caller with an open value compiles nothing.
- **2 compiled functions for a new type.** The probe counted equal texts for LLVM one time, and `width(Image)` had the text of another function. The
  code of the server has the slot of its function, so no two functions share it.
- **Another type is an error in each caller.** `+` and `<` of the probe took each value. In the language they take only values of an exact type, so the
  callers of `width` have an error, and nothing compiles or runs. 602 functions get a check, because `is_wide` has an error too, and this reaches its 100 callers and their
  tests. The next row is a program without these errors: its callers write `if value isa Int`. The type then stops at the caller, so no test function gets a new check, which makes 202 in place of
  402.
- **A broken promise makes tests wait.** No caller gets a check. But a call of `width` with an open value can select the wrong method, so its error blocks the 300 tests that can reach it
  ([decision 106](../../documentation/design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)). After a repair of this one method, the tests have their kept results, and none runs.

This probe has no general code. With it, an edit of a method with a type parameter also compiles the general code. The exact codes from the
tests come after the results of the tests, so they do not make the cycle longer. Step 4 adds these rows to the table.

## 11. What changes in the system

- **The compiler** gets questions for the types above a type, the signature of a method, the selection of a method, the description of
  a type, and a closure. The question for a function gets the list of its types.
- **The run process** gets the table of selections, the boxes, and the types that only the program makes.
- **The record of a test** holds the selections and the lists of types.
- **The server** compiles the exact codes of the tests when no other work waits.
- **The report of a fault** runs a test two times. Both runs use only general codes and the codes of the text, so they take the same way.
- **A running program** takes an edit as today. The process then empties its table of selections, and the next calls fill it again.
- **`collect`** keeps the exact codes that a record of a living program names.
- **The documents** get the new parts in the anatomy. Decisions 19 to 22, 41 and 42 become "built".

The compiler itself uses the old language until the end of this plan.

## 12. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the probe.** It has two parts, and no compiler. Done on 2026-12-17. Section 3 has the results. Some methods of the editor did not fit the first rule,
  so the plan stopped here, and the owner approved the four points of section 3.
  *The rule:* the rule of section 6 in Julia, for all functions of the editor with many methods, and for the lists of types that the 53
  examples use.
  *The speed:* a small C program with boxes, the table of selections, a general code and an exact code, beside the same program in Julia.
  *Done when* the rule selects the method of Julia for each list of types, or a list names each difference with its cause. The
  report says what a selection and a general code cost. **If a selection needs more than the time of Julia, or a method of the editor does
  not fit the rule, the plan stops for a decision of the owner.**
- [ ] **Step 2: abstract types and the selection.** The first four rows of section 4, `hasmethod`, the descriptions, the boxes, the table and
  the records of section 6, and section 9.
  *Done when* the rows of section 10 without closures come from the real server, and each rule of sections 5, 6 and 9 has a test that
  compares with stock Julia.
  Section 17 has the design of this step and its six parts.
- [ ] **Step 3: closures.** Section 8.
  *Done when* the rows of section 10 with closures hold, and each rule of section 8 has a test that compares with stock Julia.
  [Section 18](#18-the-design-of-step-3) has the design of this step and its five parts. Parts 1 to 4 are done (2026-12-22). Part 5, the proof and the measures, comes after the
  JSON editor.
- [ ] **Step 4: type parameters.** The last rows of section 4, the general code, and the exact codes that the text names.
  *Done when* each test gives the same result with exact codes and with only general codes, and the report has the new rows
  of section 10.
  [Section 19](#19-the-design-of-step-4) has the design of this step and its six parts.
- [ ] **Step 5: the exact codes of the tests, and the command `codes`.** It comes after the JSON editor, because it gives only speed (the owner, 2026-12-22).
  *Done when* a second run of each test, with the option that takes the codes of the records (question 3 of section 21), uses no general code, the set of the exact codes does not depend on the order of the
  tests, and `codes` finds three slow methods that the test put into a program of 1,000 functions.
- [ ] **Step 6: the proof and the measures.** Section 13, with a report in this plan.

## 13. The proof and the measures

**The proof.** 10,000 random edits of random programs with all parts of section 4. After each edit, five things must hold:

1. each kept result is equal to one of an empty store;
2. each test gives the result of stock Julia, also when it stops;
3. each test gives the same result with only general codes;
4. each call selects the method that Julia selects, or stops with the names of two methods;
5. the order of the tests and the number of the processes change no result and no set of codes.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Nobody measured them.

| | Measure | Limit |
|---|---|---|
| 1 | from an edit of one method to its test results, in a program with 10,000 functions, where one function has 400 methods; median of 100 | 100 ms |
| 2 | a call that selects one of 400 methods at run time, after its first time | the time of Julia. The probe of step 1: 0.17 of it |
| 3 | a program with abstract types, closures and type parameters, with exact codes where `codes` proposes them | 1.2 times the time of Julia |
| 4 | the same program with only general codes | a report |
| 5 | the compile of the compiler by itself, which uses no new part | no limit since 2026-12-24. Before, 5 % slower than before this plan |
| 6 | memory that a test process has alone after 10,000 different selections | 1 MB more than today |
| 7 | the number and the size of the machine codes of the program of measure 3, against Julia | a report |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

### The report of the measures 1, 2, 5 and 6

Measured on 2026-12-24 from 06:30 to 06:35, on `main` 1bd54ab4, with four cores of a machine on which no other program used more than 0.3 cores while a time was measured. The
command is `julia --project test/run-selection-measures.jl limits`, which also had measure 5 then. The measures 3, 4 and 7 wait for steps 4 and 5.

| | Measure | Limit | Result | |
|---|---|---|---|---|
| 1 | from an edit of one of 400 methods to its result, 10,000 functions, median of 100 | 100 ms | 531 ms, from 503 to 548 ms | does not hold |
| 2 | a call that selects one of 400 methods, for values of 1 / 2 / 16 / 400 types | Julia: 16.6 / 21.6 / 58.1 / 90.3 ns | 6.5 / 13.1 / 18.3 / 18.8 ns | holds |
| 5 | the compiler of today compiles the source of 877a0ba, processor time | 1.05 times 129.5 ms | 171.3 ms, 1.32 times | does not hold |
| 6 | memory of 10,000 different selections | 1,024 kB | 1,572 kB | does not hold |

**Measure 2 holds, so a call needs no lookup in its own code.** This was the open point of part 3 of step 2.

**The cause of measure 1** is work that the server does again at each edit. The tests run in a copy of the process, and the answers that only this copy computes end with it. For the program
of the measure, these are the selection of each of the 400 tests, which looks at 400 methods, and the block of the methods of `width`, which compares each pair of them. The edit
changes none of these answers. The time grows with the count of the methods: with 10 methods an edit needed 16 ms, and with 100 methods 49 ms, both before the repair of part 6.4. A profile
from before the repair gave the block 25 % of the time and the selections 19 %. The shares of today are not measured. The case is real: in the source of the editor, `print_document` has 348
methods.

**The cause of measure 5** has two parts. The machine code of today makes the old compiler 3 % slower, with 11 % more instructions. The rest is work that the compiler of 877a0ba did not have,
such as the facts about a method and the conditions of a struct. The compiler of today needs 2.349 * 10^9 instructions for this source, and the old one 1.753 * 10^9.

**The cause of measure 6** is the size of the table. It grows when it is half full, so 10,000 rows of 32 bytes need 32,768 places, which are 1,024 kB. The keys of the rows need 156 kB, and the
list of the selections that the test gives to the server 313 kB. These three come from the sizes in the code, and about 80 kB have no known cause. A row had 40 bytes until 2026-12-23, and the
result was 1,820 kB then.

**How to continue.** The owner agreed on 2026-12-24 to these three proposals of the assistant:

1. *Measure 1:* a request finds the answers for its tests before it makes the copy, so the next request of the branch has them in its memory. The owner decided on 2026-12-24, after a probe, to build
   this change ([decision 94](../../documentation/design/architecture-decisions.md#94-a-holder-keeps-the-newest-program-of-a-branch)).
   The probe of 2026-12-24 has this change in `find_test_answer`, on `main` fe293417. An edit in the program of the measure then needs 75 ms in place of 464 ms, as the median of 25 edits for each
   version, one version after the other on a machine with other jobs. So the change reaches the limit. With 1,000 functions, the median is 53 ms in place of 287 ms with 400 methods, 25 ms in place of
   45 ms with 100, and 19 ms in place of 16 ms with 10. The second edit after a load still needs 286 ms.

   Built on 2026-12-25 in `keep_test_plan!` of [TestRun.gl](../../server/TestRun.gl). The proposals of the assistant in it:
   - The request makes the whole plan of the tests: which tests must run, and what they reach. The copy takes this plan, so no search runs two times. This removes the loss of the probe with 10 methods.
   - The next edit writes the new answers into the store. Nothing new was necessary for this, because the answers of a read go the same way.
   - The search records no answer about a test that the program does not have, because the list of the possible tests belongs to the store and not to a program. The first form recorded an empty
     answer for each one, and the next edit wrote them: 3,007 rows in place of 7 for a new branch beside a branch with 3,000 tests. A check of the session "Giulia adversarial" found this.
   - The answer about the version of a library of C can be only in the memory of the holder now, so `update_libraries!` compares it too. The test "a new version of a library of C runs the tests that
     call it again" found this.
   - `list_tests` reads only the start of the tree of each test, and `find_kept_result` makes one result and not two. Before, each edit of a program with 1,000 tests left 4.4 MB of garbage in the
     holder. Now it leaves 2.6 MB, and 0.4 MB without the change. The holder removes it in a search when no request comes for 100 ms.
   - After a fault in the search, the memory counts as one from before a `collect`. So the copy for the tests, a commit of git that waits, and each later request open the program again.

   The same machine with other jobs, one version after the other, the median of 25 edits, the third edit after a load, the own memory of the holder and the size of the store after 30 edits:

   | Methods, functions | Edit | Third edit | Holder | Store |
   |---|---|---|---|---|
   | 400, 10,000 | 484 → 59 ms | 466 → 46 ms | 219 → 215 MB | 56.0 → 51.5 MB |
   | 400, 1,200 | 324 → 31 ms | 309 → 32 ms | 68 → 66 MB | 20.6 → 15.1 MB |
   | 100, 1,000 | 40 → 16 ms | 39 → 16 ms | 45 → 31 MB | 9.6 → 10.3 MB |
   | 10, 1,000 | 13.3 → 13.1 ms | 12.9 → 11.9 ms | 44 → 49 MB | 8.3 → 8.6 MB |

   **Measure 1 holds.** On 2026-12-25 at 09:30, with `main` 316024ac5 in the branch and no other work on the machine, the median of 100 edits was 34 to 35 ms in five rounds. The limit is 100 ms, and
   the result of 2026-12-24 was 531 ms. The slowest edit of each round took 213 to 222 ms. The cause is the search for free memory: an edit of this program leaves about 4 MB of garbage in the
   holder, and the next holder searches after 128 MB. So in a series without a pause, each 31st edit waits about 180 ms for this search. With a pause of 0.6 s between the edits, the search runs in
   the pause, and none of 51 edits was slow. The server without the change needed 414 ms for each edit in the same hour. It had no such edit in 60, because the garbage ended with the copy.

   The exact measures of this state, against those of `main`: no count of instructions is worse by more than its step, and six rows are better. Two of them are the edit of an older program, with
   29 % less.

   The owner approved the land on 2026-12-25 with four conditions: the edit stays below 100 ms on a quiet machine, all test files pass after the merge, the random comparisons find no difference, and
   no measure gets more than 2 % worse. After the quiet measure, the owner accepted that an edit in a quick series can wait for the search for free memory.

   With 400 methods and 10,000 functions, the first edit after a load needs 657 ms in place of 798 ms, and the second 279 ms in place of 456 ms: it writes the answers of the first search into the store.
2. *Measure 5:* the limit goes away. It compares with a compiler that has fewer features, so each new part of the language makes the number worse. The row "the compiler as a file compiles its
   source of 2bb1785, instructions" of `measure/record.tsv` already finds each change that makes the compiler slower, because its source stays the same. Done on 2026-12-24.
3. *Measure 6:* a row gets 24 bytes, and the table grows when it is three quarters full. 10,000 rows then need 16,384 places, which are 384 kB, so the result is about 930 kB. One of the two changes
   alone does not reach the limit. Done on 2026-12-24: the measure gives 952 kB, so the limit holds.

## 14. Not in this plan

- **A garbage collector, dictionaries and `try`.** [Plan C](the-program-gets-its-memory-back.md). Until then a box stays in the region of its run.
- **Tuples, keyword arguments and a variable number of arguments.** Plan A. 1,483 methods of the editor have a variable number of
  arguments.
- **The names of a `NamedTuple` as a type parameter.** They come with the tuples of plan A. A symbol or a number as a type parameter, such as `Val{:dark}`, is in step 4
  ([section 19](#types-and-symbols-that-select-a-method)).
- **A struct that is called as a function.** 12 methods of the editor do this, and their source can get another form.
- **`which` and `methods`.** They read the program. The port gives the places with `which` another form. In place of `methods`,
  [an operation is a call of a function](an-operation-is-a-call-of-a-function.md#9-questions-about-types) has a function that gives the types for which a function has a method.
- **`invoke`.** The owner decided on 2026-12-22 that Giulia gets it. [The same plan](an-operation-is-a-call-of-a-function.md#8-invoke) has it.
- **Two threads that use one table of selections.** [Plan E](a-program-has-tasks-files-and-processes.md).

## 15. Risks

- **The rule of Julia has special cases.** For types with parameters and unions, Julia selects some methods with rules that are not
  in its manual. Step 1 found them only in the library of Julia, for lists of types that Julia compiled or that the probe made by chance. A list that the probe did
  not make can have one more case. The run then stops, and no other method runs.
- **A mark in a loop.** Each call sets the mark of its function, also when the function is copied into a loop. LLVM then does not work on many elements at a time: 0.39 ns for each element in place
  of 0.03 ns, in the C program with the instructions of the machine. Measure 3 can fail because of this. The compiler can write the mark one time, before the loop. Step 4 tries this.
- **Two kinds of code.** A fault in the exact code only shows when a test runs with it. A kept result from the general code
  does not show it. So the proof runs both, but a fault in the compiler can still hide between two proofs.
- **A type parameter with too many types.** One method of the editor has 6,252 lists of types in Julia today. With one code as the normal case, only
  the methods with a type parameter can have this problem. Today these are 170. The answer of `codes` names the number of the codes of each method.
- **The fast places move.** The 200 methods of section 3 come from one key press in one example. Other work can need others,
  and an agent finds them only when it uses `codes`.
- **A test that runs in general code is slower.** After an edit of a method that runs very often, its tests can need several times
  longer, and a normal run ignores the exact codes of the records (question 3 of section 21). So a test can end with `time_over` only because it runs in general code. The store keeps no
  such result, and a run with the option takes the exact codes.

## 16. The order of the language plans

**The owner, 2026-12-17:** the work takes the shortest way to two goals. The first goal is the tests of the cells of projectured. The second goal is its simple JSON editor. The owner agreed to the order and to
the three rules below on the same day.

The tests of the cells have 459 checks:

| Checks | What they need |
|---|---|
| 350 | only the steps 1 to 7 below |
| 47 | also the print of values |
| 23 | also the search for free memory |
| 26 | also tasks |
| 13 | new code while the test runs, a docstring, or a measure of time |

| | Step | What it gives to the cells |
|---|---|---|
| 1 | step 2 of this plan | `AbstractCell`, `Union`, `isa`, and calls that select their method |
| 2 | step 3 of this plan | each computation is a closure |
| 3 | step 4 of this plan | `ReactiveCell{T}` |
| 4 | step 3 of [plan C](the-program-gets-its-memory-back.md) | a computation that throws |
| 5 | symbols, plain tuples and keyword arguments of [plan A](the-language-gets-the-values-of-julia.md) | the small values that the cells use |
| 6 | weak references, scoped values and sets, which are parts 1, 2 and 4 of [step 4 of plan C](the-program-gets-its-memory-back.md#18-the-design-of-step-4) | the scope of a fault, and the list of the readers |
| 7 | a small converter in the repository of projectured | the cells and their tests as a Giulia program |

The report of the converter found on 2026-12-22 that this table misses two parts: the brackets of a cell, `c[]`, and a method with a default value for a keyword and an argument of an
open type. They are steps 2 and 3 of [an operation is a call of a function](an-operation-is-a-call-of-a-function.md#11-the-steps).

After that, the JSON editor needs steps 2 to 4 of [plan D](a-field-is-found-by-its-name.md), more of the library, the print, the search for free memory, and a window through C libraries.

**The owner, 2026-12-18:** "let's have a GC first, other agents will need it". So step 2 of [plan C](the-program-gets-its-memory-back.md), the search for free memory, comes
before the rest of step 2 of this plan. It takes from this step only the description of each type, which part 2 of section 17 named. Part 2 continues after it, on its branch
`abstract-types`.

Three rules make the way short:

1. **The language plans do not wait for the server in Giulia.** They waited so that nothing is written two times. But the compiler is already in Giulia, and the run process stays in C. Only
   the record of a test is in Julia, in two files with 123 lines, and it changes again with the server.
2. **The converter expands the macros with Julia,** so it gives plain code. [The plan of the macros](the-macros-are-a-program-of-their-own.md) comes after the JSON editor.
3. **The large proofs come later.** The last step of each plan has 10,000 random edits and the measures. It comes after the JSON editor. Each other step has its own tests, which compare with stock Julia.
   **The owner, 2026-12-22:** this holds for the branch `open-types-proof` too. It lands without its parts 6.3, the rows of section 10 from the real server, and 6.4, the limits of
   section 13. The closures need neither, so both parts come later, on a branch of their own.

### What goes first while many sessions work

One chain decides when the JSON editor is ready, and each step of it needs the one before it: abstract types, closures, type parameters, dictionaries, the cells, the JSON
editor. The plain tuples, the weak references and the scoped values, which the cells need too, go on beside this chain. More sessions can not make this chain shorter, but they can slow it: on 2026-12-22 at 14:55, the tests of the exceptions waited for free processors while seven jobs of other
plans ran.

**The owner, 2026-12-22,** agreed to three more rules. No session stops because of them:

1. **Processors.** A job for the JSON editor goes first. Each other session runs one job at a time during the day. Its large proofs run in the evening or on GitHub, and not from 02:00 to
   08:00, when the quiet measures run.
2. **Lands.** When two branches change the same code, the one for the JSON editor lands first, and the other one merges it.
3. **Proofs.** The last parts of the closures, of the type parameters and of the exceptions, which are proofs and reports, come after the JSON editor: part 5 of
   [step 3 of this plan](#the-parts), part 6 of [step 4](#the-parts-of-step-4), and parts 5 and 6 of [step 3 of plan C](the-program-gets-its-memory-back.md#17-the-design-of-step-3).

**The steps for the JSON editor** are those that lead to "Port 4" in
[the picture of the language plans](../../documentation/requirement/plan-map.md#the-language-up-to-the-json-editor): steps 2 to 4 of this plan, steps 3 and 4 of plan C, steps 2 to 5 of
[plan A](the-language-gets-the-values-of-julia.md), steps 2 to 4 of [plan D](a-field-is-found-by-its-name.md), steps 2 to 6 of
[the operations](an-operation-is-a-call-of-a-function.md), steps 3 and 4 of [the window](../done/a-program-opens-a-window.md), and part 2 of the converter in the repository of projectured.

## 17. The design of step 2

These points are proposals of the assistant. The sections above do not decide them.

**One mechanism for all that has a number.** A function has a slot: a number in the store, an entry in the program table, a mark, a key, and the slots that it needs.
Step 2 gives the same to five other things. So the record of a test, the code file and the search for what a test can reach stay as they are.

| Slot | What its entry points to | Who makes it |
|---|---|---|
| `type Label` | the description of the type, as data | the first function that needs the number or the description |
| `nothing` | the one value `nothing` | a function that uses it |
| `select width(Item)` | the small code behind a call whose caller knows only `Item` | such a caller |
| `methods width(Item)` | the list of the methods that can fit this call, as data | the code above |
| `open width(Label)`, `boxed width(Label)` | the second entry of a method. The second form also puts the result into a box. | the list above |

- **The number of a type is the number of its slot.** The text for LLVM holds `$1`, as for a function. A description is a value of `DataType`, so
  `typeof(x)` and `Label` as a value give its address.
- **A row of the table of selections is also a slot in the record of the test:** `selected width(Label)`. Its key is the answer of the compiler: the method, that none fits, or the two
  without a winner. So the store needs no new table, and a result holds when each key is the same.
- **The method with exactly the types of the call** wins always. So a call with exact types reads the list of the methods only when no such method exists.

**The types.**

| | Types | In memory |
|---|---|---|
| exact | numbers, `Bool`, `String`, `Ptr{UInt8}`, structs, `Vector{T}`, `Nothing`, `DataType` | as today |
| open | `Any`, abstract types, `Union{...}` | one pointer |

- A union has one form: without double members, with `Nothing` first, and then in the order of the text.
- An argument or a field without a type means `Any`. The printer writes it without a type.
- A variable has the type of all its values: one type, or this type and `nothing`, or an open type. Two different exact types stay an error, as today.
- Behind a test, an assignment or a statement that always leaves, the compiler knows the type of now. At the start of a loop it forgets this for each
  variable that the loop changes.

**What the checker refuses,** with a message that says what to write in its place:

- an operation on a value of an open type. `isa` gives the type. The owner decided on 2026-12-22 that such an operation selects its method when the program runs.
  [An operation is a call of a function](an-operation-is-a-call-of-a-function.md) has the design.
- `[x]` with such a value, because Julia takes the type of the array from the value. `Item[]` and `push!` do the same.
- `new` outside of a struct, and a method with the types of the default constructor outside of its struct.
- an argument of a default constructor that Julia would convert.

**The parts.** Each one ends with its tests green, the documents up to date, and one commit.

- [x] **Part 1:** the 8 bytes with the number of the type before each struct that can change, array and text. The language does not change. Done on 2026-12-17.
- [x] **Part 2:** abstract types, `<:`, `Any`, `Union`, `nothing`, the boxes, `isa`, `===`, `typeof`, `x isa Label || return 0`, and what the compiler knows behind a test. A call
  with exact types selects its method in the compiler. The description of each type comes from step 2 of plan C, which comes first (section 16). This part adds the types above a
  type to it.
  The design is below, in "The design of part 2".
  - [x] The reader, the printer, the uses and the merge take the new forms: `abstract type`, `<: Supertype`, `Union{...}`, a guard, a name without a type, an argument
    without a name. Done on 2026-12-19, with the merge of the search for free memory.
  - [x] The checker and the layout: the open types, the rule of the subtypes, the type of a variable, what the compiler knows behind a test, and the refusals.
    Written on 2026-12-19. The tests of the language for these rules come with the last point.
  - [x] The code: the boxes, `nothing`, `isa`, `===` and `typeof`. Written on 2026-12-19, with the same note. The random texts of the comparison of the readers
    found two gaps, which this point closes: a variable can not have the name `Vector`, `Ptr`, `Union` or `Cvoid`, and the test reader takes only a name as an argument.
  - [x] The selection of a method in the compiler, and the tests that compare with stock Julia. Done on 2026-12-19. The question `ASK_SELECTION` has the
    number 19, and its answer is the methods that fit best, one in each line. Six new functions of `LanguageProgram.gl` give the texts of stock Julia: the
    selection, open values, `nothing`, `===` and `typeof`, arrays of open types, and boxes through 200 values and two searches. The checker tests have the
    refusals, two methods without a winner, and a new method that makes the compiler check again only `f()`, whose call it wins, and not `g()`.
    Decisions 100 to 102 hold the design.
  - Facts that the work found:
    - `Base.return_types` of Julia gives one type for each method that can fit, so for a method with an abstract argument it gives more than one. The
      checker test of the selection compares with written types.
    - A struct of the Julia side of the tests names its supertype, so the helpers of the tests find each name in the text of a type, also in a union.
- [x] **Part 3:** the calls that select when the program runs: the table, the lists, the entries, and the record of a test. Done on 2026-12-19.
  The design is below, in "The design of part 3".
  - [x] The compiler: the methods that can fit a call with open values, the result type of such a call, and the code of the four slots. Done on 2026-12-19.
    - `compiler/SelectionCode.gl` makes the code of the four slots. The block of `methods` is a constant: the number of the methods, the number of the open
      places, the place of the names; then for each method its entry and, for each open place, the number of the accepted types (0 is `Any`) and their type
      numbers; then one row of bits for each method, which says which other methods it accepts fewer types than; then the names, the call first.
    - A message about the result of such a call names the call, `g(Shape) gives Any`, and not its slot.
  - [x] The run process: the table of selections, `select_method`, and the faults. A run of a function and an executable use them. Done on 2026-12-19.
    - The code is in `runtime/Machine.c`, because the machine of the compiler in Julia includes this file too.
    - The key of a row is the address of the block of `methods` and the types. An edit puts a new block at a new address, so a row of an old block is not used
      again. A new code file can put a block at an old address, so `replace_code` empties the table.
    - The messages are "no method fits the call f(Shape) with the types of its values" and "the call f(Shape, Shape) fits f(Shape, Box) and f(Box, Shape)
      with the types of its values, and none of them accepts fewer types". The test of the language maps a `MethodError` of stock Julia to these two.
    - The language has no `T[a, b]`, so the new functions of `test/LanguageProgram.gl` fill their arrays with `push!`.
  - [x] `===` with two values of open types, which part 2 gave to this part: the run process compares two values by their descriptions. Done on
    2026-12-19.
    - A box comes from memory that can hold old bytes, and a store of a struct does not write its padding. So the run process can not compare a whole
      box byte by byte. A description has two more parts after its supertypes: how `===` compares two values of the type, by their addresses or by
      their contents, and the place and the size of each part that is no pointer. The new function `is_same_value` of the run process compares the
      parts byte by byte, and the values at the pointers with itself.
    - The search for free memory reads nothing after the places, so it does not change.
    - In the compiler, `Any` and `String` are plain types too, so the parts test for a pointer first. The test of the language found this: a struct
      with a field of type `Any` was not the same as its copy.
  - [x] The record of a test in both servers: the rows of a run, their names, and their keys. Done on 2026-12-19.
    - The code of `select` gives the run process the types of all places of the call: the type in each open value, and the type of the call at each
      other place. So a row holds the whole call, and each server makes the name `selected f(M)` from the texts of the slots alone. The block of
      `methods` has the accepted types for each place.
    - A copy of a test writes each new row into memory that it shares with the process of the tests, after the marks. A test that needs more than
      1,048,576 numbers stops with "the test selected more methods than its record holds".
    - The store keeps the names of the rows with the used slots of a run, so its tables do not change. In the memory, a result has a field
      `selections` of its own, so the code that reads the used slots as code stays as it is.
    - The key of `selected f(M)` is the answer of `ASK_SELECTION` for `f(M)`: in the server in Julia the hash of the name and the answer, in the server
      in the language the number of the answer in the store. An edit in the server in Julia compares these keys of the kept results in both programs.
    - The slots `select`, `open` and `boxed` write their marks, so they are used slots of a test. The server in Julia gives a slot without a definition
      a check with the called slots of its code, so the slots behind `select` get keys and code. The collect of the server in the language keeps the
      code of these slots, and the results whose runs name them.
  - [x] Tests that compare with stock Julia, a test that a new method runs again only the tests whose selection it changes, and the documents. Done on
    2026-12-19: decisions 106 to 108, and the documents of the parts in the structure that `main` has now.
    - The key of a row by the address of its block also covers an edit of a program that runs: its new block has a new address. Part 5 keeps the
      other half of that point: the program that runs takes the new entries.
  - A fact found on 2026-12-19: `ExplanationTest` is at the memory limit of the runner, 3000 MB, on `main` too. At its end its process holds 3026 MB on
    `main` (Pss_Anon, the count of the runner) and 3081 MB on this branch. The runner passes `main` because its samples miss the end. With 8 files at the
    same time, the branch goes over the limit in each run. The number of test copies does not change it: 12 copies in place of 32 give the same memory.
- [x] **Part 4:** methods of a type, and `new`. The design is below, in "The design of part 4". Done on 2026-12-19 (decisions 109 and 110).
- [x] **Part 5:** `hasmethod`, the message for two methods without a winner, a program that runs, and the report of a fault with open values.
  The design is below, in "The design of part 5". Done on 2026-12-20 (decisions 111, 112, 114 and 115).
- [ ] **Part 6:** random programs and the comparisons with stock Julia, the rows of section 10 from the real server, and the limits of section 13 that step 2 can reach.
  The design is below, in "The design of part 6".

### The design of part 2

These points are proposals of the assistant, written on 2026-12-19 before the code. They add to the points above, and they change two of them, which the
list says.

**The kinds of types.**

| Kind | Types | In LLVM | A value in a place of an open type |
|---|---|---|---|
| open | `Any`, an abstract type, `Union{...}` | `ptr` | itself |
| a pointer | `String`, `Vector{T}`, a struct that can change | `ptr` | itself: the 8 bytes before its data hold its type |
| a box | the numbers, `Bool`, `Ptr{UInt8}`, `DataType`, a struct that can not change | as today | a new box: the 8 bytes with its type, and the value |
| none | `Nothing` | no data | the address of a constant `nothing` in the block of the function |

- **A value of `DataType` is the address of the description of its type,** which is the entry of the slot `type X`. So `typeof(x)` of an open value reads the number
  of the type before its data and takes this entry. A description has no type number before it, so a `DataType` in an open place gets a box. This changes the point
  "a description is a value of `DataType`" above only in this way.
- **`nothing` is a constant of each function that uses it,** and not a slot. `x === nothing` tests the type of `x`, and not its address, so two copies
  give the same answer. This replaces the slot `nothing` of the table above.
- **Each type that a value can have gets a description:** also the numbers, a struct that can not change, and `Nothing`. A box needs it for the search. An abstract
  type gets one too, with the kind 4, because `Item` as a value is its address.
- **A description ends with the supertypes of its type,** their number and then their type numbers, from the next one up to `Any`. `x isa Item` reads them. The
  C side reads only the parts before them, so it does not change.

**The rule of the subtypes.** `A <: B` holds when `B` is `Any`, when `A` is `B`, when each member of the union `A` is a subtype of `B`, when `A` is a subtype of a
member of the union `B`, or when `B` is a supertype of `A` up to `Any`. `Vector{A}` is a subtype only of `Vector{A}`, as in Julia. A number is a subtype only of `Any`,
because the language has no `Integer` yet.

**An abstract type has a layout answer** without fields, with a flag. So its errors reach the store as those of a struct: a supertype that is no abstract type, and a type
that is its own supertype. A struct or an abstract type whose supertype has an error has this supertype as its obstacle. `has_layout` stays "is a struct".

**The type of a variable** is the type of all its values, as above. The checker also knows the type of now:

- an assignment gives the variable the type of its value now;
- in the branch where `x isa T` holds, `x` has the type `T`, or its own type when that is narrower. In the other branch, a union loses the members that are subtypes
  of `T`. `x === nothing` and `x !== nothing` are `x isa Nothing` and its opposite;
- `!`, `&&` and `||` combine these, so `x isa Label && x.size > 1` reads a field of a `Label`;
- after an `if`, the type of now is the type of all branches that reach the end. A guard is an `if`;
- at the start of a loop and after it, each variable that the loop assigns has its whole type.

The checker runs again when the whole type of a variable grew after a read, so that a loop sees the type of all its passes. A type only grows, so this ends. Part 6.2
removed a limit of four checks, which gave a wrong type for a chain of variables in a loop.

**What the checker refuses in part 2,** with a message that says what to write:

- an operation, a field, an index, `length` and the other functions of the language on a value of an open type. `isa` gives the type;
- a call with a value of an open type. Part 3 selects these methods when the program runs;
- `===` with two values of open types. Part 3 adds it with the code of the run process, which compares two boxes by their descriptions;
- `objectid` of a value of an open type, and a request that gives a value of an open type or of `DataType`. Part 5 adds the print of these values;
- `[x]` with a value of an open type, and `Union{...}` as a value.

**A call with exact types** asks the new question `ASK_SELECTION` for its slot, such as `width(Label)`. The answer is the slot of the method, or an error. So a new method of
`width` changes the answer only for the slots where it wins, and the callers of the other slots do not compile again (the row "a second method" of section 10). The method
with exactly the types of the call wins without the question. The caller gives each argument the type of the method, so a value gets a box where the method has an open type.

### The design of part 3

These points are proposals of the assistant, written on 2026-12-19 before the code. They follow section 6 and section 17.

**A call with a value of an open type.** `width(row.item)` with `item::Item` calls the slot `select width(Item)`, which holds the types that the caller knows.
Four kinds of slots without a definition stand behind it:

| Slot | What it is | Its answer reads |
|---|---|---|
| `select width(Item)` | the code behind the call: it reads the type of each open value, asks the table of selections, and calls the entry that the table gives | the number of the arguments, which of them are open, and the result type |
| `methods width(Item)` | data: the methods that can fit the call, the types that each method accepts at each place, which method accepts fewer types than which other one, and the entry of each method | the methods of `width`, the types above each type, and the result types of these methods |
| `open width(Label)` | the second entry of the method `width(Label)`: it gets each argument as a pointer, reads the values, calls the method, and gives its result as it is | the types of the method |
| `boxed width(Label)` | the same entry, but it gives its result in a box when the result is no address | the types of the method |

- **A method can fit a call** when, at each place, an exact type is below the type of the call and below the type of the method. When no method can fit, the
  checker gives an error, as for a call with exact types.
- **The result type of the call** is the join of the result types of the methods that can fit. Two different exact types give `Any`. When all methods give the
  same exact type, the block of `methods` names the `open` entries, and else the `boxed` entries. A method without a value takes the value of the call away (decision 131).
- **The caller gives each argument as one pointer,** as section 6 says. A value that is no address gets a box.
- **A new method** changes the block of `methods width(Item)`, and no caller, while the result type of the call stays.

**The table of selections** lies in the memory of the run process, outside the pages of the values, so the search does not see it. A row holds the slot of
`select`, the types of the open values, and the slot of the entry. A test runs in a new copy of the process of the tests, which calls no function, so its
table starts empty.

- **On a miss,** the new function `select_method` of the run process reads the block of `methods`. A method fits when each open value has a type that the method
  accepts at its place: the type itself, a type above it, or `Any`. Of the methods that fit, the one wins that accepts fewer types than each other one. The compiler writes
  this order into the block, so the run process does not compare the types of two methods.
- **When no method fits, or two fit without a winner,** the run stops with the outcome `stopped` and a message that names the call and the methods, as the table
  of section 6 says.
- **The rule is that of `ASK_SELECTION`.** Part 6 compares the two with random programs.

**The record of a test.** A copy of a test writes each new row into memory that it shares with the process of the tests, as it does with the marks. The answer of
the run gives the rows after the used slots. The server names a row `selected width(Label)`: the name of the function and the types of the call when it ran. The
key of this name is the answer of `ASK_SELECTION` for `width(Label)`. The store keeps the names with the used slots, so a result holds when each slot and each row
has its key. A new method then runs again only the tests whose selection it changes.

**Not in part 3:** the traced code of the report of a fault and `hasmethod` (part 5), an edit of a program that runs, which must empty its table (part 5), and a
lookup in the code of the caller, which saves the call of `select_method` (part 6 measures if it is needed).

### The design of part 4

These points are proposals of the assistant, written on 2026-12-19 before the code. They start from the store, as the owner asked on 2026-12-19:
first the fields of the things, then the questions, and the text last.

**In the store.**

- **A method of a type is a method of the struct.** `function Row(item::Label)` is a method thing whose owner is the struct thing `Row`, as a field
  is. So the name `Row` stays in one thing, and the struct thing has its fields and its methods as members. The error "Row is also the name of a
  struct" goes away.
- **A method that calls `new` is an inner method.** In Julia, only a method inside its struct can call `new`, and each such method makes the value
  with `new` or calls another one that does. So the content says which method is inner, and the store needs no new field. A first design gave
  the method thing a new field. It was changed before the code, because the content already holds the fact.
- **The default constructor** has no thing. A struct without an inner method has it: one method with the types of the fields, as in Julia.

**In the compiler.**

- **The slot `new Row(String, Int)`** is the default constructor. It is a made slot, as `select f(T)` is. Its tree is
  `function Row(text::String, count::Int) return new(text, count) end`, which the compiler makes from the fields. So the checker, the code, the
  selection and the record of a test treat it as each other method.
- **The methods of `Row`** are those of `ASK_METHODS` and the default constructor. A call `Row(x)` selects its method from them, as each other
  call does: the compiler for exact types, and the run process for values of open types. When the compiler selects the default constructor,
  the code makes the value in place, as today.
- **`new(...)`** is a function of the language. In a method of a struct, it makes the value from the fields, with the checks of the default
  constructor today.
- **The refusals** of section 17 stay: `new` outside of a method of a struct, a method with exactly the types of the fields that does not call
  `new`, and an argument of exact type that Julia would convert for the default constructor, such as an `Int32` for a field `Int`.

**In the text.** Julia writes an inner method inside its struct. The parser reads a method inside a struct, and the reader makes a definition
of it. The printer writes each method that calls `new` inside its struct, after the fields. A method inside a struct that does not call `new`
goes after the struct, where Julia gives it the same meaning.

**Two sub-parts:**

- [x] **4.1:** a method of a type outside of its struct, the default constructor as a method, `new` in the checker and the code, and the
  method of a struct in the store. Julia already reads this text, so the parser and the printer do not change. Done on 2026-12-19
  (decision 109). Facts of the work:
    - `new` is a fixed name before `ccall`, so the numbers of the names after it grew by one. A program can not have a function `new`. Julia
      allows one outside of a struct, so this is a limit in [language.md](../../documentation/package/compiler/language.md). The program of the
      test "how two programs differ" of `QueryTest.jl` had a function `new()`, which is `other()` now.
    - A call of a struct finds the types of its values first. With a value of an open type, it goes to `select Row(T)`, also when the struct has no
      method of its own. Without such a value and without a method, it keeps the checks of the fields and their messages.
    - The store needs two lists: `list_struct_fields` and `list_thing_methods`. The database store writes only the fields with the content of a
      struct, and it loads the methods of a struct from the users of its number, as for a function.
    - The binder takes a method of a struct that the text defines after all other definitions, so that it finds the struct. A text of a whole
      program has one part for each group, so the names of the structs come from all parts. In a whole text, a method belongs to the struct of
      the text, or to a function, or to a struct in a group that the text does not cover.
    - The load gives names to the types first and to the methods after them. A struct has its own text, so it gets no line of a function.
    - The random merges of `MergeTest.jl` found that a merge made the line `function Row end` of a struct that one side deleted and to which the other
      side gave a method. A struct now stays while it has a method, as a function does, and the rule of the comparison says it too.
    - The new test of a whole text found that a struct moved into the group of its first method at each whole text, as the line of a function does.
      Only a function has such a line now.
    - The random comparisons `servers` and `store` found a fault of the compiler: while more than one thing changed, two methods of a struct had
      the same types for a moment, and the delete of one of them also took the fields, which have no slot, as such methods. The functions that
      compare slots or names of members now take only the methods or only the fields of a struct.
    - The random comparison `queries` found two more faults. A method of a struct said the change of its struct in `compare`, as a method says
      that of its function; but a struct has a text of its own, so it is in the answer now. And `uses` of a method of a struct counted the name of
      the struct as a type and each call of the default constructor; now only a call that selects the method counts.
- [x] **4.2:** the text: a method inside a struct in the parser, the reader, the comments and the printer. The points below are proposals
  of the assistant, written on 2026-12-19 before the code. The store does not change. Done on 2026-12-19 (decision 110).
    - **The parser** reads `function ... end` in the body of a struct as a method. Each other statement stays a field or an error. A function
      inside a function stays "not in the language".
    - **The reader** keeps the methods in the tree of the struct while it reads the comments, so each comment goes to its node in the order of the
      text. Then it makes a definition of each method, after the definition of the struct. The nodes of a method have one range of numbers, so
      its notes go with it, and the notes of the struct after a method move down by the size of the method. A comment above a method belongs to
      the method; a comment after the last method belongs to the last lines of the struct.
    - **The text of a struct** has its inner methods inside it: the fields, an empty line and each method that calls `new` and lies in the group
      of the struct, and then the comment of the last lines. This holds for `show`, for the text of a group and for the files of a program. The
      text of a group does not write such a method again at its own place.
    - **An inner method in another group than its struct** stays alone in its group, so each file gives each thing its group again. The language
      reads this text, and Julia does not: a limit. A new method of a struct goes into the group of the struct, so only a `move` or a merge
      makes such a method.
    - **A method inside a struct that does not call `new`** is read as each other method of the struct. The printer writes it after the struct.
    - Facts of the work: the code of the tests, the build of the compiler and the build of the server took the text of a definition as a part of
      the text, which holds the methods of a struct. The new function `get_read_definition_text` of the reader gives the print for such a definition,
      and the seven places use it. A function of the compiler that calls itself needs a written result type, so `make_shown_definition` and
      `keep_thing_text!` have one now. Julia gives a struct with any method inside it no default constructor; the language keeps it for a
      struct whose methods inside do not call `new`. This is a limit in [language.md](../../documentation/package/compiler/language.md).

**A limit that stays:** a value of an open type that Julia would convert for the default constructor stops the run, because no method fits.

### The design of part 5

These points are proposals of the assistant, written on 2026-12-19 before the code. Part 5 has four sub-parts, and each one ends with its tests
green, the documents up to date, and one commit.

**What stock Julia does,** in a probe with Julia 1.14 on 2026-12-19:

| Question | Julia |
|---|---|
| `hasmethod(width, Tuple{Label})` with `width(::Label)` | `true` |
| `hasmethod(width, Tuple{Item})` with `width(::Label)` and `width(::Icon)` | `false`: no one method takes each `Item` |
| `hasmethod(width, Tuple{Union{Label,Icon}})` with the same methods | `false` |
| `hasmethod(f, Tuple{Label, Label})` with `f(::Item, ::Label)` and `f(::Label, ::Item)` | `false`: none of the two wins |
| `hasmethod(g, Tuple{Item})` with `g(::Any)` | `true` |
| `hasmethod(Label, Tuple{String})` for `struct Label size::Int end` | `true`: the default constructor converts each value |

So `hasmethod(f, Tuple{T...})` is true when the methods whose types are above `T` at each place have one that wins. This is the answer of
`ASK_SELECTION` for the slot `f(T...)`: one line.

- [x] **5.1: `hasmethod`.** Done on 2026-12-19 (decision 111).
  - **The form** is `hasmethod(f, Tuple{T1, ..., Tn})`. `f` is the name of a function, or of a struct with an inner method. Each `Ti` is a written
    type or `typeof(x)` of a variable. The reader refuses each other form with a message. A function as a value comes with step 3, and a type as a
    value with step 4. `hasmethod` is a function of the language; `Tuple` is a name only in this place, as `GC` is in `GC.gc()`.
  - **A struct with the default constructor** is refused: Julia gives `true` for each type that the default constructor converts, and the
    language has no conversion. A limit in [language.md](../../documentation/package/compiler/language.md).
  - **The name `f`** is a use of the function with the role `USE_NAME`, as a type as a value is. So the binder, `rename` and `uses` see it.
  - **When the compiler knows each type** (a written type, or `typeof(x)` of a value of an exact type), the checker asks `ASK_SELECTION`. One line
    gives `true`, and no line gives `false`. Two lines give an error that names both methods, as for a call with exact types. The value is a
    constant, so a new method changes the code of the caller only where it changes the answer.
  - **With `typeof(x)` of a value of an open type,** the run process answers. The code reads the type of each such value as `select` does, and calls
    the new function `has_method` of the run process with the block of `methods f(T)`, which a call `f(x)` also uses. `has_method` finds the
    winner as `select_method` does. When no method fits, it gives `false`, and the table gets a row without an entry. A later call with these
    types finds this row and stops with "no method fits". Two methods without a winner stop the run with the message of a call.
  - **The record of a test** gets each new row of `has_method` too, also a row without an entry. So a new method runs the test again when it
    changes the answer, as section 6 says.
  - **A limit:** for two methods without a winner, stock Julia gives `false`, and the language stops the run. The rule of the language finds no
    winner for some pairs where Julia finds one (section 3), so it can not give `false` there.
  - **The tests:** functions of `LanguageProgram.gl` that compare with stock Julia (written types, open types, `typeof` of open values, a struct
    with an inner method), the refusals in the tests of the reader and of the checker, and a test that a new method runs again a test whose
    `hasmethod` it changes.
  - Facts of the work:
    - **The block is `has f(T)`, and not `methods f(T)`.** The point above was changed in the code: the code of `methods f(T)` needs the result
      type of each method and makes the entries `open` and `boxed`, and a question needs neither. `has f(T)` has the same form, with the place
      of each method in place of its entry, so `has_method` and `select_method` share the table and the search for the winner. A fifth kind of
      made slot follows from this.
    - The types of a question that the run process answers lie in memory at the start of the function, `%question`, because an `alloca` in a
      loop grows the stack at each pass. The checker counts the most types of such a question in the new field `question_size`.
    - `find_call` of the code of the callers skips a `hasmethod`, which names the block in its slot but calls nothing.
    - `hasmethod` is a fixed name after `objectid`, so the numbers of `new` and of each later name grew by one.
    - The test of the language found that the message of a `MethodError` of stock Julia read the functions of the program in the world of the
      test set, which is older than them. Julia 1.12 warns about this, so the test helper reads the message in the newest world.
- [x] **5.2: the message for two methods without a winner,** the second row of the table in section 6, in the answer to an edit. Done on
  2026-12-19 (decision 112).
  - **Where:** at a call that selects when the program runs. A list of exact types that the caller can have can fit two methods, and none of
    the methods that fit accepts fewer types than each other one. The run stops for such values, so the agent gets the message before a test
    runs into it.
  - **How the checker finds it:** for each pair of methods that can fit the call and of which none accepts fewer types than the other, the meet
    of the three types at each place: the call, the first method and the second one. A type has one chain of supertypes, so the meet of two
    types is the lower one, and a union gives the meets of its members. The meets at the places make lists of types in a fixed order, and the
    checker asks `ASK_SELECTION` for each list. The first list with two or more lines gives the message. At most 64 lists for each call, so the
    check has a bound: a limit.
  - **The message** names the call, the methods and the list: "the call `width(Item)` fits `width(A)` and `width(B)` for values of the types
    `(C)`, and none of them accepts fewer types". It does not block the function: the program runs.
  - **In the store:** the answer of `ASK_FUNCTION` gets the list of these warnings beside the errors, with their nodes. The answer of an edit gets a
    field `warnings` beside `errors`, with the slot, the line and the message of each warning, in both servers. This is a new field, which the plan
    asks for ("a message that names both"). The word of these messages is **warning**, as a fact below says.
  - Facts found before the code, on 2026-12-19:
    - **The list is the meets, and not the exact types below them.** The first text of the point above made lists of the exact types below the
      meets. The store has no question for the exact types below an abstract type, and such a question would check each caller again at each
      new struct. The meets find each list of exact types without a winner: when such a list fits two methods `A` and `B` and none of the
      methods that fit it accepts fewer types than `A` or `B`, the meets of the call, `A` and `B` are above the list, `A` and `B` fit them, and
      no method that fits them accepts fewer types than `A` or `B`. So `ASK_SELECTION` of the meets has two lines or more. A warning can also name
      meets where a third method wins for each list of exact types below them. Julia does the same: `Test.detect_ambiguities` reports a pair
      when no one method covers the meet of the two, as the 249 pairs of section 3 show.
    - **A `hasmethod` that the run process answers** gets the warning too, because `has_method` stops the run for two methods without a winner
      as a call does.
    - **The server in the language** finds the functions with warnings in a new list of the store, `LIST_WARNINGS`, as it finds those with
      errors in `LIST_ERRORS`. The list holds each question whose answer has a warning.
    - **The answers with `warnings`** are the ones with `errors` of the whole program: `edit`, and `load`. The field is there only when the
      program has a warning, as `same_names` and `skipped`. The answer of `show` keeps the errors of one thing only.
  - Facts of the work:
    - **The word is "warning", and not "note".** A note is a comment or the spelling of a number beside the tree (`Note.gl`), and `note` is
      a field of the answer of an instance and of a fault report. A warning is a message of the compiler that blocks nothing, as for a
      compiler of C.
    - **The order of the methods in a message** is the order of the texts of their slots, and in a server these texts hold the long numbers
      of the things, which a new store draws by chance. So the order is the same in one store, and it can differ in another one. The messages
      of part 2 have the same order. The tests of the servers take both orders.
    - The random programs of the comparisons have no abstract type yet, so the comparison of the two servers does not reach a warning. Part 6
      adds random programs with open types.
- [x] **The merge of main, after part 5.2** (2026-12-20). **The owner** said yes to the merge. Main brought the conditions of a method and the
  summary of a method. Facts of the work:
  - Main has decisions 103 to 105, so the decisions of this plan are now 106 to 112. `requires` and `provides` are the fixed names 68 and 69.
  - Main and this plan each made a function `get_definition_text` of two arguments, with two meanings. The compiler in Julia makes one function
    for each name and count of arguments, so the function of the reader is now `get_read_definition_text`.
  - The random programs of main have conditions, so the random comparisons made other programs. They found gaps that are older than the
    merge:
    - A whole text that drops a struct and keeps a method with the number of the struct kept the struct, and a load of such files kept it too.
      A whole text that keeps the method without the number made a new function, so the method lost its number. Now the thing of the struct
      is a function in each of these cases, with its name, its number and the methods (decision 109).
    - A method without a number in a whole text that defines a struct with its name belongs to the struct, also when another thing is a
      function with this name. The check of numbers of `WholeTextComparison.jl` was older than decision 109, and it knows this rule now.
    - A condition asks the summary of the methods that it calls, so `ASK_LOCAL_FACTS` runs the checker again. It reads the name of a field
      that a use names without its number, as `ASK_FUNCTION` does. The test of `BinderTest.jl` now lets both questions do it.
    - The parser of Julia reads `global` as the type of a field. The reader comparison counts this text as one where the reader is stricter,
      as it counts `break` and the other keywords.
- [x] **5.3: a program that runs,** which is an instance. Done on 2026-12-20 (decision 114).
  - A request can give back a value of an open type, `nothing` and a value of `DataType`, and `objectid` takes a value of an open type. The
    print reads the type in the 8 bytes before the value. The details of the print come before the code of 5.3.
  - A variable of an open type can hold each struct below its type, so `update` is refused when one of these structs changed.
  - After `update`, a call that selects uses the methods of the new program. A new block of `methods` has a new address, so it gets new rows,
    and a row of a block that stays names the slot of its entry, which the program table of the new program gives. A test of an instance shows
    it: a new method that wins changes the answer of the next request.
  - **The details of the print.** **The owner** chose on 2026-12-19 that the description of each type in the run process holds what the
    print needs (option A). The other option was a list of all the types of the program in the description of each request, from a new
    question. The points below are proposals of the assistant. Option B of 2026-12-20, below, takes the names out of the part for Julia.
    - **The part for Julia** comes after the parts of `===` in the description that `Description.gl` writes: the kind of the value for the
      print, with three new kinds (`nothing`, a type, an open type); the number with which `objectid` starts for the type; the place and the
      size of the name that Julia prints; for an array the type number of its elements; for a struct the count of its fields, and for each
      field its offset, the type number of its type, and the place and the size of its name. The bytes of the names follow. A place counts
      from the start of the description. The description names the slots of the types of its fields and of its elements, so the code of a
      request that reaches a type reaches each type that the print can meet.
    - **A union** gets a description of the kind of an abstract type, with its name, so that a field and an array of a union type have the
      type number of a description.
    - **The print** reads only these descriptions, through the program table. It reads the type number of a value in a place of an open type
      in the 8 bytes before the value. The text of the description of a request goes away: the answer of a request names the slot of the type
      of its value, and the request sends its number to the instance. The names in a stored program are the long numbers of the things, and
      the server shows the names, as before.
    - **`nothing`** prints `nothing`, and a type prints its name, as `repr` of Julia.
    - **`objectid` of a value of an open type** calls the new function `compute_open_object_id` of the run process. It reads the description of
      the type of the value and gives the number that the code of the exact type gives: the hash of a text, the number of an array or of a
      struct that can change, and for each other value the mix of its parts with the number of its type. A field of an open type in a struct
      that can not change uses it too.
    - **`update`** goes into each struct of the program of the instance that is below the type of a variable, or of a field, of an open type.
    - **The owner chose option B on 2026-12-20** ("I agree with your option B suggestion"). The first code of 5.3 put the names of the types
      into the descriptions. These names are the long numbers of the things, and `objectid` started from the hash of such a name. So two
      stores gave one program other bytes, against decision 81, and `SeedTest.jl` failed. The other choices were: (A) the print writes a mark
      of the slot, and the server writes the name there; (C) the descriptions keep the long numbers, and decision 81 changes.
    - The design of option B (proposals of the assistant):
      - The part for Julia of a description holds the kind of the value, its own type number, the seed of `objectid`, and then the type number of
        the elements of an array, or the count of the fields of a struct and the offset and the type number of each field. It holds no name.
      - The seed is the number of the name of a plain type, the own type number of a struct that can not change, or 0. So `objectid` of a struct
        starts from the number of its slot, in the code (`write_object_id!`) and in the machine (`compute_open_object_id`) alike. The number of
        a slot can be other in another store, and the bytes of the code stay the same, because the link writes the numbers of the slots.
      - The program of a run process has a name for each slot of a type, beside its table. The machine reaches them, so the print reads the
        name of a type by its slot. A name is the one that Julia prints.
      - The server writes the names after the table entries: a count, then the slot, the size and the bytes of each name. The instance gets
        them with each request, for the types that the code of the request reaches.
      - The server shows the answer of the instance with `show_names`, which changes each long number of a thing into its name of now. So
        the instance gets the names with the long numbers. A rename changes no long number, so `update` gives no names.
      - `update` goes from each variable through the fields and below each open type, and refuses an update when a struct changed that a value
        can be.
      - The record of a broken `provides` holds the type number of the type of the value, so the machine prints the value from the table.
    - Facts of the work so far:
      - The layout of a request in memory gave `Nothing` 8 bytes and asked for the layout of an open type, which has none. LLVM gives `Nothing`
        no bytes and a value of an open type 8 bytes. So a request whose value was a struct with a field of an open type stopped the compiler.
        `compute_memory_layout` now follows LLVM.
      - `objectid` of a type and of `nothing` wrote a text that LLVM refuses (`zext` of `ptr` and of `{}`). A type now gives the address of its
        description as its bits, and `nothing` gives no bits, as `compute_open_object_id` does.
      - The descriptions name the slots of the types of their fields and of their elements, so a program reaches more slots of types. The
        checker test of the types of arrays now reaches `type UInt32` through `Vector{UInt32}`.
      - The machine has 21 addresses, and the code has 28 helpers. The table of the machine in `machine-code.md` lacked the rows of
        `select_method`, `is_same_value` and `has_method`; it has them now.
      - The walk of `update` loads all things of the program of the instance when it meets `Any` or an abstract type, because a struct below it
        can be in each group.
      - The language has no array literal with a type and values, such as `Shape[Box(1)]`. The tests make such arrays with `push!`.
      - Option B was built for the instance first, and its tests passed. Then a fact: each other run process prints the value of a broken
        `provides` too, and it had no names of the types. These are the run of tests, of a program, of functions, the server in the language,
        an executable, the machine of the compiler in Julia, and the traced run of an explanation. The traced run also had no entries for the
        slots of the types, because the server gives it only the functions that ran. So `ExplanationTest.jl` failed: the record of a broken
        `provides` holds a type number now, and the traced run stopped with a segmentation fault when it read the description.
      - **The owner chose on 2026-12-20** that each run process gets the names beside its table ("yes, give each run process the names
        beside its table"). The other way was the names only in the instance, and a mark of the slot in the print of the other processes,
        which the server changes into the name. Each sender writes the names of the types among its entries after the entries, in the same
        form as for the instance. The traced run also gets the entries of the types that the code of its functions reaches.
      - Which names each run process gets (a proposal of the assistant): the server shows the output of the instance, of a run of tests and
        of a traced run with `show_names`, so these get the names with the long numbers, which `get_julia_type_name` gives. A kept test result
        then stays right after a rename. The run of a program, an executable and the seed of the server print for the person, so they get the
        names that the person sees (`show_type_names` in `Code.gl`, `show_type_names` in `ProgramRun.jl`).
      - A fact: the first code of this way gave the instance new names at `update`. The test "the print of an instance names each type as the
        program names it now" passed with it and failed without it. Then the server showed the answer with `show_names`, and the test passed
        without the names at `update`, so they are not in the code.
      - The Julia server gives the names with `find_type_names` and `write_type_names` of `Questions.jl`. Its program names are the long numbers
        too, so its test run and its traced run send the names as `get_julia_type_name` gives them, and its run of a program shows them first.
        The build of the server for the tests writes the names of the source into the seed table.
      - A fact: the table of the seed has a new form, so the run process of this commit can not read the old seed in git, and `SeedTest.jl`
        failed. A clone started from the seed of the build, and its `write-seed server` gave the new seed, the same in two writes. The seed
        and the build guide now describe this case: one commit has the change and the new seed.
      - A fact: a walk that follows only the slots of types misses a description that a block of a selection reads. So the traced program of
        the server in the language takes the types among all the slots that the functions that ran reach, as the server in Julia does.
      - Tests of a broken `provides` with a struct value: the run of functions against stock Julia without its module names, `test` and
        `explain` of both servers before and after a rename, the run of a program of both servers, an executable, and a request of an
        instance before and after a rename.
      - The checks before the commit: all 37 test files, the documents and the 20 comparisons pass. Of 60 random faults in `Description.gl`,
        the tests missed 8. Two are in the code of 5.3, and a program can see neither: a slot that `add_type_slot!` adds again gives the same
        `$n` slot, and nothing reads the seed of a struct that can change, because its `objectid` is the number of its address.
      - The merge of main after 5.3 (2026-12-20) brought the values of step 2 of the plan of the values (floats, characters, symbols, and whole
        numbers of 8 and 16 bits), the safety levels and the checks of the thread. What the merge decided (proposals of the assistant):
        - The kinds of the part for Julia follow the list of `main`: the plain types 1 to 15 by their place in `get_value_kind`, then an array,
          a struct and a struct that can change, and the three kinds of 5.3 after them. The print of `main` for the new kinds reads the part.
        - `objectid` of an open value reads the bits of a new kind as the code for the exact type does: a float by its bits, and a symbol by
          the hash of its text.
        - `compute_open_object_id` is entry 27 of the machine and helper 43, after the entries and the helpers of `main`.
        - `main` has a decision 113 of its own, so the decision of 5.3 is 114.
        - The executable has the names after its entries, then the source and the conditions of `main`. Its reason of a broken `provides` now
          has the names of the program, so the test of the executable takes that form.
        - The start of an instance has the level of `main` as its eighth word, and then the count of the names.
        - A new seed from a clone of the merged build: 2,000 functions.
- [x] **5.4: the report of a fault with open values.** Done on 2026-12-20 (decision 115).
  - The traced code of `select`, `open` and `boxed`, and the comparison and the description of a value of an open type: two values are the same
    when they have one type and the same value of this type. The server gives the comparison the type of each slot `type X` of the program,
    because a value of an open type can have each of them. The details come before the code of 5.4.
  - **What the report does now** (a probe on 2026-12-20 with `abstract type Shape`, `area(::Box)`, `area(::Ring)`, and a call `area(shape)` in a
    loop): the server in Julia stops with "type AbstractTypeDefinition has no field `fields`", and the server in the language gives a segmentation
    fault in the traced run. Three gaps cause it:
    - The code of `open f(M)` and of `boxed f(M)` holds a copy of a small method. A traced run uses this code, so a changed method that a call
      selects runs without its trace, and the comparison does not see its call.
    - A call that selects is no changed call. So a new method that wins, or a method that is gone, changes the run, and the report says only
      "the two runs differ, and no changed function did it".
    - The comparison has no kind for a value of an open type, and the servers send no type for it.
  - **The details** (proposals of the assistant, written on 2026-12-20 before the code):
    - **The traced code of `open f(M)` and of `boxed f(M)`** calls the method through the table, with no copy. So the traced code of the method
      runs in the traced table, and it tells the machine the start and the end of its call.
    - **The traced code of `select f(T)`** tells the machine the start and the end of the call, as a function does: its arguments are the
      pointers that it gets, and its result is the result of the entry. It notes no expression.
    - **A changed block makes its call a changed call.** When the block of `methods f(T)` is not the same in both programs, the server marks
      `select f(T)` as changed. Only then does `select f(T)` get its traced code. Else its normal code serves both tables, because it holds no
      copy. So the report names a call `area(Circle(1))` that selects another method than before, with both results.
    - **A call of `select f(T)` is a call of `f`.** The report names it with the name of the function and the values of its arguments. When a
      list of calls has the call of the method right after the call of `select f(T)` that called it, with the same arguments, it is one call of
      the program, so the list shows it once. The arguments of `select f(T)` have no names, so a place in them starts with `argument 1`.
    - **The kind `TYPE_OPEN`** in the comparison is the kind of `Any`, of an abstract type and of a union, with no fields and a size of 8
      bytes. **`TYPE_DATA_TYPE`** is the kind of `DataType`.
    - **Two values of an open type are the same** when the 8 bytes before each value have the same type number and the values are the same as
      values of this type. The comparison reads a value as the print does (`read_open_value` of `runtime/Print.c`): a text, an array and a
      struct that can change are the address in the place, and each other value is in a box at this address. Two values of other types are a
      difference, and the description of each value uses its own type. Two values of `DataType` are the same when their descriptions have the
      same own type number.
    - **The way to a place** goes through a value of an open type with the type of the value.
    - **The types that the server sends** are the types that the functions that ran reach, with each type that they hold, and not each slot
      `type X` of the program. A value can only have a type whose number the code that ran writes, when it makes the value or puts it in a box,
      so these are all the types that a value can have. The server knows them already for the descriptions in the tables of the traced run.
    - **The walk of the callers** goes through `select`, `methods`, `open` and `boxed` in both servers, so a function that calls a changed method
      through a selection gets its traced code, and the report lists it among the callers.
    - **Tests** with both servers: a changed method that a call selects; a result of an open type with another type and with another value
      of the same type; a field of an open type that the call writes; a new method that wins; a method that is gone; the callers of a call that
      selects. The answers of the two servers must be the same.
  - **What the code showed** (2026-12-20):
    - The block `methods f(T)` is no used slot, because its call marks no slot. A traced run gave it no code, and `select f(T)` read
      nothing: a segmentation fault. So the slots of types and the blocks `methods f(T)` and `has f(T)` that the code that ran reaches are the
      data of a traced run, and they get their normal code in both tables.
    - The server in the language numbered a type by the slot of its name, but the 8 bytes before a value hold the number of the slot `type X`.
      The descriptions of the comparison now have the numbers of the slots `type X`.
    - A fault of C: a call `compare_value(type, read_open_value(..., &other), value, other)` read `other` before the call to
      `read_open_value` set it, because C does not fix the order of the arguments. The comparison now reads both values before it compares them.
    - `runtime/Comparison.c` has a `read_open_value` of its own, with the rule of `runtime/Print.c`. It reads the kind of a type in the list of
      types of the request, and the print reads it in the description in the table.
    - `set` without `--whole` keeps a method that the text does not name, so the test of a method that is gone uses `delete area(Ring)`.
    - A probe showed one more gap, which the details did not name: a new method that changes the answer of `hasmethod` in the run changed no
      function, and the report said "the two runs differ, and no changed function did it". The same rule as for `select f(T)` closes it
      (proposal of the assistant): a function whose block `has f(T)` is not the same in both programs is a changed call.
    - A test for a place in an argument of a call that selects: a new method that wins writes another value into its argument, and the
      report gives `argument 1.item`.
    - The tests: "a value of an open type, and a call that selects its method" of `ExplanationTest.jl` with 12 cases, and the same 12 cases in
      both servers in `NewServerTest.jl`, whose answers are the same. The cases are in the helper `test/OpenValueProgram.jl`.
    - The checks before the commit: all 39 test files (70,568 checks) and the documents pass, and 18 of the 20 comparisons. Of 12 random faults
      in `SelectionCode.gl`, `LlvmText.gl` and `CodeText.gl`, the tests missed 2, in lines that 5.4 does not change (`make_value_name!` and
      `write_request_code`).
    - The comparisons `servers` and `store` give a difference with seed 1003, also on `main` 638df2b and on d8cb361, the `main` before the
      merge of 5.3. So the fault came to `main` before 5.4. After `set main --from 107`, the server in the language checks a call `f(m, l)` of a
      struct `f` with 3 fields as a call of the default constructor ("f has 3 fields, it gets 2 values"). The server in Julia knows the methods
      `f(Int)` and `f(C)` of the struct and says "there is no f(Int, Int); f exists as f(Int), f(C), f(Int, Int, C)". So the question
      `ASK_METHODS` of `f` gives "" in the server in the language. Two things have the name `f` in this program, because the answer names one of
      them `f₂₃`. The cause is not found yet.

### The design of part 6

These points are proposals of the assistant, written on 2026-12-20 before the code. Part 6 ends step 2. Its done-when is that of step 2:
the rows of section 10 without closures come from the real server, and each rule of sections 5, 6 and 9 has a test that compares with stock
Julia. Rule 3 of section 16 holds: the proof with 10,000 random edits is step 6, after the JSON editor. So part 6 puts the open types into the
random programs that the comparisons have now, and it measures what step 2 can reach.

**What exists on 2026-12-20.** Each rule of sections 5, 6 and 9 has a function of `test/LanguageProgram.gl` that `LanguageTest` compares
with stock Julia: `run_selection`, `run_open_values`, `run_nothing`, `run_identity`, `run_open_arrays`, `run_boxes`, `run_open_calls`,
`run_type_methods`, `run_open_identity`, `run_open_object_ids`, `run_inner_methods` and `run_hasmethod`. These are written cases. No random
program has an open type yet, so no comparison reaches a selection when the program runs, a block `methods f(T)`, a row of the table, or a
warning. Three generators make the random programs:

| Generator | Comparisons that use it |
|---|---|
| `make_language_program` of `RandomLanguageProgram.jl` | `language`, `memory`, `printer`, `executables`, `questions` |
| `make_random_program` of `RandomProgram.jl`, with the edits of `RandomEdit.jl` | `proof`, `programs`, `agents`, `collect` |
| `make_random_text` of `BinderComparison.jl` | `servers`, `store`, `binder`, `merges`, `queries`, `texts`, `loads`, `exchange` |

**The open types go into the three generators,** and not behind an option. They are a part of the language now, as the floats and the
keywords are, which plan A put into the same generators. So each comparison gets them, and a round with a seed makes another program than
before. The branches `conditions` and `proof-of-the-tools` change the same files, so part 6 adds functions and changes few lines.

**The parts.** Each one ends with its tests green, the documents up to date, and one commit.

- [x] **6.1: the random programs of the language.** Done on 2026-12-20, with decision 130. `make_language_program` gets:
  - zero to two abstract types, the second one sometimes below the first, and a supertype for some structs;
  - the types `Any`, each abstract type, `Union{Nothing,S}` and `Union{S1,S2}` for structs, and arrays of these, for fields, arguments,
    results, elements and keywords;
  - values of an open type: a value of a type below it, `nothing` for a union with `Nothing`, and each variable, field, argument, element and
    result of the open type. A variable gets an open type only from a value of an open type, because two exact types stay an error;
  - the uses of an open value that the checker takes: a call of a function with more than one method, which selects its method when the
    program runs, `isa`, `===`, `x === nothing`, `typeof(x) === S`, a guard `x isa S || return ...` and the use of `x` as an `S` behind it,
    and `hasmethod(f, Tuple{T})`. The generator makes no use that the checker refuses;
  - a `describe` for `Any` and one for `Nothing`, so `describe(x, 4)` of an open value selects one of all methods of `describe`.

  The comparison `language` also compares the selection of the compiler with stock Julia. For each function with more than one method and
  some lists of exact types of its arguments, the answer of `ASK_SELECTION` must name the method that `which` of Julia gives, or none when
  Julia finds none. Where Julia finds a winner and the language finds two methods without one, the comparison counts a `no_winner`, which is
  the limit of section 4, and no difference. The same holds for a run that stops with the names of two methods. This is point 4 of the proof
  of section 13 for the random programs.

  **What 6.1 made and found (2026-12-20).** The choices are proposals of the assistant, except the names of a selection that stops, below.
  - **The rules of the checker that the generator follows.** The first programs of the generator showed each of them:
    - A variable gets a value of an open type only through a function `as_<type>(value::T)::T`, which the generator writes for each open type.
      The checker narrows a variable behind a test, so a test of `nothing` with a variable of an exact type narrows it to `Nothing`.
    - An array of an open type starts as `T[]` and gets its values with `push!`, because an array literal takes the type of its values.
    - A function with keywords takes only exact types, because a call with keywords needs values of exact types.
    - A call of a function with more than one method gives each argument of an open type through `as_<type>`. An exact call with two
      methods and no winner is an error of the checker.
    - `hasmethod` asks with the types of a method of the function, or with another count of types. With known types and two methods without
      a winner, it is an error of the checker (decision 111), where Julia gives `false`.
    - A test of a type reads a variable, because the checker narrows a variable and not a field.
  - **The comparison of the selection** is `compare_selections` of `LanguageComparison.jl`. A fact of stock Julia 1.14: `methods(f, Tuple{…})`
    gives no method when the call fits two methods without a winner, and `which` throws an `ErrorException` with "is ambiguous". So
    `find_julia_selection` finds the methods that fit with the subtype test of their signatures. A stop without a winner counts as the limit
    of section 4 when a list of exact types fits the types of the call and the two methods that the stop names, and `which` of Julia finds a
    winner for this list. The winner can be a third method. Two first rules were wrong: the outcome of Julia tells nothing, because Julia can
    select a method and stop at a later call with "no method fits" (seed 1217), and a winner between the two named methods misses a third
    method that wins in Julia (seeds 1078, 1091 and 1296).
  - **Four faults, each corrected, with a test that fails without its correction:**
    1. *A fault of part 3 in the run process.* A text that the run process makes outside of the pages, the argument of `giulia run-functions`
       and each text of the command line of an executable, had no number of its type before it. A value of the type `Any` that held it read a
       wrong type. `make_outside_text` and `make_outside_value` of `Program.c` now write the number, which `find_type_number` finds by the
       name of the type. Tests: `run_open_argument` of `LanguageProgram.gl`, and "the arguments of an executable know their types as values of
       an open type" of `BuildTest.jl`.
    2. *A fault of the default values of step 3 of the plan of the values, in the code of a function.* The method with all values names the
       slot of a call in a default value, and its code does not call it. The module of `CodeText.gl` gave a slot the caller of the first
       function that named it, so a later copy that called the slot called a function that the text for LLVM did not define (seed 1171). A
       slot now gets the caller of the first function that calls it, and the callers come after the copies, because a copy can give a caller to
       a slot that the loop passed. Only the slots that the first function calls get a copy, as before. Test: `run_default_and_copy`.
    3. *A fault of part 4 in the tree of a default constructor.* A call with a value of an open type selects among the methods of a struct and
       its default constructor, and a kept program then still asks for the tree of `new Point(…)` after an edit took `Point` away. The read of
       the empty layout stopped the compiler (`questions`, seeds 1010 and 1022). The slot now has no tree then, as a method of default values
       whose method is gone. Test: "a kept program asks about the default constructor of a struct that an edit took away" of `QuestionTest.jl`.
    4. *A fault of part 2 in the narrowing.* `x isa S` narrowed `x` to `S` also when `S` does not exist, and a field read of `x` then stopped
       the compiler (`questions`, seeds 1028 and 1029). A type that does not exist now narrows nothing, and the check of `isa` gives its
       error. Test: in "a type exists, and a struct does not hold itself" of `CheckerTest.jl`.

    `make_random_definition` of `RandomEdit.jl` now calls only functions, because a definition of an abstract type has no arguments.
  - **A known fault of LLVM 23, in a new form.** In the seed 1051, `1.7976931348623157e308 * (round(Int, C5) / f1())`, where `f1` gives 0, is
    `+0.0` in Giulia and `NaN` in Julia. InstCombine of LLVM 23 changes `fdiv double 0.0, (sitofp i64 %x)` into `copysign(0.0, …)` and gives
    the product the flags `nnan ninf`. This is the fault of part 5 of the plan of the values (llvm/llvm-project#246503), there with a product of
    two such quotients, here with a constant and one quotient. Stock Julia 1.14 gives `0.0` too when it compiles the function; the
    comparison runs the program of Julia in the interpreter, which gives `NaN`. No marker and no filter: the owner keeps this fault open.
  - **The names in a selection that stops (decision 130).** A test run shows `the call h1(Any) fits h1(Any) and h1(Union{S2,S3})`, because the
    server changes each stored name with `show_names`. An executable and the run of a program write the reason themselves, from the texts of
    the block of the selection, so they showed `the call ~uq8bt2p1xw(Any) fits ~uq8bt2p1xw(Any) and ~uq8bt2p1xw(Union{~gh0hy4ltps,~rdhc61ws9j})`.
    Their files had the names of the types only (part 5.3). All 85 differences of `executables` in 20 rounds had this cause. **The owner**
    chose on 2026-12-20 that these two run processes get the names of the called function and of its methods. So each run process that prints
    for the person itself gets, beside the names of the types, the name of each block `methods f(T)` that its code reaches: the text of the
    names in the block, as the program shows it. `stop_selection` of `Machine.c` writes these names when the process has them. The seed of the
    server gets them too, in both servers, because the server prints for the person itself. The struct `TypeNames` of `server/Code.gl` is
    `SlotNames` now, because it holds names of blocks too. The tests found one more fact: the methods of a block have the order of the long
    numbers of the things in their slots, which a new store draws by chance, so a test puts the two methods of the text in one order, as the
    tests of the warning did already. Tests: "each end of a run has its exit code and its lines" of `BuildTest.jl`, with a call that two
    methods fit and one that no method fits, and a run of a program in each server. Each new check fails when `stop_selection` does not read
    the kept names.
  - **The check before the commit of 6.1.** All 39 test files pass with 70,615 checks, and the documents with 167. Of the 20 comparisons with 4
    rounds, 17 give no difference: `servers` and `store` give the difference of the seed 1003 of `main` (6.2), and `executables` the names
    above. More rounds with the new generator: `language` 300 rounds with 36,000 calls, 266 stops at the limit of section 4 and 47,472
    selections compared with `which`, where only the seed 1051 of LLVM differs; `questions` 40 rounds with 23,744,599 answers, `memory` 20 rounds with 2,400 calls and
    `printer` 20 rounds give no difference. Of 12 random faults in `CodeText.gl`, `Checker.gl`, `Selection.gl` and `Question.gl`, the tests
    find 9. One missed fault was a gap: `x !== y` with two variables narrowed `x`, and a case of `CheckerTest.jl` now finds it. The other two
    change no result: `fits_types` gets only lists of one length, and `find_node` never meets a first child with a larger number.
- [x] **6.2: the programs with tests and the edits of the servers.** Done on 2026-12-22, with one open fault that has a plan of its own. `make_random_program` gets an abstract type, supertypes, and arguments
  and fields of open types. `make_random_definition` sometimes adds a method of a function for a type below the type of a method that it has,
  so the edit changes a selection, and `make_tested_program` calls the functions with open values. `make_random_text` gets `abstract type`,
  `<:`, `Any`, `Union` and `nothing`, so the comparisons of the servers reach the slots `select`, `methods`, `open`, `boxed` and `has`, the
  rows of the tables, and the warnings. The comparison `proof` then shows points 1 and 2 of section 13 with selections: each kept result is
  equal to one of an empty store, and each test gives the result of stock Julia. The difference of seed 1003 in `servers` and `store`, which
  part 5.4 found on `main`, is a fault of the methods of a struct of part 4, so 6.2 finds its cause and corrects it.

  **What 6.2 found so far (2026-12-20).** The choices are proposals of the assistant.
  - **Three faults, each corrected, with a test that fails without its correction:**
    1. *The methods of a struct after a check with other settings (seed 1003 of `servers` and `store`).* When the server opens a program
       whose check had other settings of the compiler, `check_again!` of `OpenProgram.gl` starts a line of its own and writes into it each
       question that the memory has. `find_thing_answers!` brought the methods of each function into the memory, but not those of a struct,
       which has methods since part 4. When no check of the program asked for them, the new line had none, and the next call of a method of
       the struct found only the fields: "f has 3 fields, it gets 2 values", where the server in Julia names the methods. A struct now gets
       its methods there too. The round 1003 then runs its 300 commands with 6 restarts and no difference. Test: "a struct keeps its methods
       when the server checks a program again with other settings" of `NewServerTest.jl`, with a method of `Span` whose body calls no `Span`.
    2. *An error in a function with keywords (`executables`, seeds 1008, 1014 and 1015, also on 749393f).* A function with keywords has a
       slot that the compiler makes for the call with keywords, and its question has the errors of the body too. `list_errors` and
       `write_warnings!` of `ShowAnswer.gl` looked for the thing of each slot with errors, found none for the made slot, and read the thing
       0: "the index 0 is outside". These two now skip a slot without a thing. The definition of the method gives the error, as in the
       server in Julia. Test: "an error in a function with keywords is an error of its method, as in the server in Julia" of
       `NewServerTest.jl`.
    3. *A fault of part 3 in the names of a selection that stops (`executables`, seed 1006).* `find_winner` of `Machine.c` named the first
       two methods that fit, in the order of the block. With `h1(Any)`, `h1(Union{S2,S3})` and `h1(Union{S3,S4})` and a value of the type
       `S3`, it named `h1(Any)`, which loses to both unions, and the second name depended on the long numbers. The stop now names the first
       two methods that fit and that no other method that fits beats, as `list_best_methods` of `Selection.gl` does for exact types. Test: "a
       selection that stops names two methods without a winner, and no method that one of them beats" of `LanguageTest.jl`.
  - **The order of the names in the comparison `executables`.** The code of the tests orders the methods of a block and the members of a union
    by the names, and the file by the long numbers of the things. So the two methods of a selection that stops can have the other order
    (seed 1006: `fits h1(A1, Union{S2,S3}) and h1(Any, S3)` against `fits h1(Any, S3) and h1(A1, Union{S3,S2})`), and so can the members of
    a union. The comparison puts both in the order of their texts, with `sort_selection_names` of `ServerUse.jl`, which the tests of the
    warnings and of the runs use too.
  - **The check before the commit of the names and the three faults.** All 39 test files pass with 70,622 checks, and the documents with
    167. The 20 comparisons with 4 rounds and `executables` with 20 rounds give no difference.

  **The generators of 6.2, and what they found (2026-12-20).** The choices are proposals of the assistant.
  - **`make_random_program`** of `RandomProgram.jl` writes the abstract types `T1` and `T2`, gives half of the structs one of them as supertype,
    and gives a field a union of earlier types at 15 %. An argument of a function has an open type at 25 %: `Any`, an abstract type, or a
    union of two structs or of `Nothing` and a struct. A call to a function of the same name is written only when the types of the two
    methods do not meet, so that no call fits two methods without a winner. For each open type that an argument has, the program gets a
    function `as_<type>` that returns its argument, so that a test can give an open value. A result has one type for each name, as a
    caller needs it. The keyword `open_types = false` gives the programs of before: `CodeTest.jl` compares the code without pages, where a
    box has no room, and a state of the layout test of `ProgramRunTest.jl` holds values of exact types only.
  - **`make_tested_program`** of `RandomEdit.jl` gives an open value through `as_<type>` at 70 %, and tests an open result with `isa`
    before it reads its fields. A test whose call stock Julia can not select (a `MethodError`) is left out.
  - **`make_random_definition`** adds a method for a narrower type at 10 % (`make_narrower_method`), and `make_function_edit` of
    `SystemComparison.jl` at 36 %, so that an edit changes a selection.
  - **`make_random_text`** of `BinderComparison.jl` writes `abstract type`, `<:`, `Any`, `Union`, `nothing` and a test with `isa`.
  - **Facts that the comparisons needed.** These are no faults of the servers:
    - The used slots of a test in a server hold the slots that the compiler makes (`select`, `boxed`, `new`, `open new`), and Julia runs
      only the methods of the program. The comparison with stock Julia compares only the slots of the definitions.
    - The members of a union have the order of their texts, and the text of a name that has its thing is its long number. So the order
      differs between two stores, between a store and the program that stock Julia runs, and before and after a name gets its thing or
      `bind` changes it. The comparisons `proof`, `agents`, `binder`, `merges` and `texts` sort the members of each union by their names
      before they compare.
    - The text of a binder `T::Any` is `T`, and the abstract type and the supertype of a struct are names that the models of `queries`
      and `texts` must know.
  - **A fourth fault, corrected, with a test that fails without its correction (`merges`, seed 1002).** In the branch where `x isa Box`
    holds, `set_tested_type!` of `Checker.gl` gave `x` the type `Box`, also when `Box` has an error, such as a field whose type names no
    thing. `find_type!` gives 0 for such a type, because no value of it can exist, and the check of `isa` gives its obstacle. But two checks
    then read the fields of `Box`: `can_compare_identity` for `x === x`, and `can_hold_object` for a condition. They read the layout of the
    field type, which has none: "the index 1 is outside, the number of elements is 0". A type of which no value can exist now narrows
    nothing, as a type that does not exist does since 6.1, with `can_have_values` beside `find_type!`. Decision 102 says both now. The
    fault was on `main` since the narrowing of part 2 of step 2. Test: two cases in "a type exists, and a struct does not hold itself" of
    `CheckerTest.jl`.
  - **A fifth fault, corrected, with a test that fails without each of its three corrections (`proof`, all four rounds).** A method with an
    error and a written result type, `f(x::Int)::Union{Nothing,Int}`, and a call `f(x)` with an open value in `g(x)`. The written type keeps
    the result of `select f(Any)` known, so the block `methods f(Any)` holds the entries `open f(Int)` and `boxed f(Int)`, and the
    error of `f(Int)` reaches them.
    - The server in Julia asked `is_test` about each slot with an obstacle, and `is_test` read the entry in the definitions: a `KeyError`.
      A slot without a definition is no test now, as `is_test_slot` of the server in the language says already.
    - The server in Julia counted the made slots in `blocked_count`: 5 in the place of 2. It counts only definitions now.
    - The server in the language did not block `g` and `test_g`, because no question of the made slots leads back to `g`:
      `compute_select_code` reads no question of the block, and the name of the function of `boxed f(Int)` is `boxed f`. So the tests
      compiled `test_g` and stopped: "the machine code has no function". `find_obstacles` of `ShowAnswer.gl` now takes, beside each caller, each
      function that calls `select f(T)` for a call that the method can fit (`list_reaching_callers`). The field `callers` of an answer keeps
      the direct callers. Decision 106 says it. Test: "a call with an open value that can reach a method with an error blocks its
      function, as in the server in Julia" of `NewServerTest.jl`.
  - **More facts of the comparisons**, no faults of the servers: `bind` can move the new thing in a union, so `binder` orders the members by
    the names after the edit, where the old thing has the name of the new one; `get_head` of `merges` reads a union with its members; `texts`
    accepts the refusal "is an abstract type, and the text has a struct"; `agents` sorts the members of a union in each answer.
  - **The program that stock Julia runs in `proof` (seed 1001)**, no fault of the servers. A field of an open type needs only the names of its
    types, so a valid struct `S4` with a field `Union{S3,S1}` can name a struct `S3` that holds a struct that holds itself. Julia accepts
    both, but the comparison gave Julia only the valid definitions, so Julia did not know `S3`. `make_julia_program` of
    `SystemComparison.jl` now also keeps each type whose only errors are that it holds itself.
  - **A narrower method that always reads (`questions`, seeds 1002 and 1007).** `make_narrower_method` used `make_edit`, which can swap
    the tokens of the body, so `-x` became `*(x)`, and a number could grow past the largest `Int`. It now makes the first number of one to
    three digits one larger, and leaves out a method with a default value, because the narrower method has none.
  - **Two seeds changed, as in commit 13ebf34.** The generators changed the random walk of each seed, so two counts of the old seeds came
    under their limits. `CollectTest.jl` uses seed 40 (deleted 47, conflicts 4, kept work 44) in the place of 34, and the test of the runs in
    `ProgramRunTest.jl` seed 33 (taken 37, refused 13, equal 3,680) in the place of 27.
  - **A fault with a rule of the owner (`proof`, seed 1000).** A test `if value isa S` of a value of an exact type that can never be an `S`:

    ```julia
    function f()
        return 1
    end

    function test_f()
        value = f()
        if value isa S              # value is an Int
            return value.a == 1
        end
        return false
    end
    ```

    Julia never runs the branch, and the test gives `false`. The checker gives `value` the type `S` in the branch (decision 102), the code
    has `br i1 false` there but writes the branch all the same, and reads a field of `S` from an `Int`. LLVM refuses the text, so the tests
    give "a fault in the server". With `return value` in the branch, the method gets an error that Julia does not give, because its result
    is `S` there. The fault is on `main` since part 2 of step 2. The generators make such a test after an edit changes the result type
    of a function to an exact one.

    **The rule: the owner, 2026-12-22.** The checker does not check a branch whose test can never hold, the function has no code for it, and its
    results add nothing to the result type. Julia does the same. The rejected choices were an error for such a test, which a Julia program
    can have, and a check of the branch as before with code that never runs. The form in the compiler is a proposal of the assistant:
    - `can_hold` of `Checker.gl` finds from the types of a condition whether it can be true, and whether it can be false. `check_branch!` skips a
      block that can never run, and `check_statements!` skips the statements after one whose end no path reaches.
    - A skipped part reserves the places of its variables, because the next check of the function can find that the part runs.
    - After the last check, `cut_block!` takes the skipped parts out of the tree. So the writer of the code, the facts and the conditions see only
      what runs, and no new kind of node is necessary. A condition that the types decide stays as a statement, for the effects of its calls.
    - A made function, such as the small code of a method with keywords, ends with `return f(…)`, and `f` can now give no value although its text has
      a result. The `return` of a made function has a mark, and it accepts such a call.
    - Decision 102 has the rule and its cost.
    Tests: "a branch whose test can never hold has no check and no result" of `CheckerTest.jl`, which compares the result types with those of
    Julia, "a use in code that never runs" of `BinderTest.jl`, and `run_decided_tests` of `LanguageProgram.gl`. The random programs of the
    language have such tests too (`make_dead_test`).
  - **Two more faults of part 2 of step 2, corrected,** each with a test that fails without its correction:
    1. *The narrowing to a union.* For `x::Union{Int,Shape}`, the test `x isa Union{Int,Box}` narrowed `x` to `Int`, because `narrow_type` kept only
       the members of `x` that are whole in the type of the test. The value can also be a `Box`. `narrow_type` now takes the lower type of each two
       members that meet.
    2. *The limit of four checks.* In a loop with `a = b`, `b = c` and so on through six variables, each check gives one more variable its whole
       type. After four checks the first variables kept the type `Nothing`, so a test of them gave a wrong result. The checks now end when no type
       grows.
  - **Wider programs, and the faults that they found.** A call of `make_random_program` now sometimes gives a value of a wider open type to an
    argument, so 60 random programs have 197 slots `select`, 122 `open` and 12 `boxed` in the place of 123, 92 and 1. The comparison `questions` now also
    asks for the code of the slots that the compiler makes, as the servers do. They found six faults of the compiler and the servers, all
    corrected, each with a test that fails without its correction:
    1. *A method with an error in an argument type* (`proof`, seed 1001). With a written result type, the result of `select f(Any)` is known, so the
       compiler made the entry `open f(Wrong)` and broke a condition of its own. The entry has the body `unreachable` now, and it still
       calls the method, so the error reaches each function that can select it.
    2. *The `callers` of a method whose result changed.* The server in Julia named the slot `select f(Any)` or `open f(Int)` there. It
       leaves out the slots that the compiler makes, as the server in the language does.
    3. *`===` with a struct that has an open field* (`memory`, seed 1002). `x === nothing` gave an error for such a struct, and Julia gives `false`.
       Two values of different exact types are never the same, and the comparison needs no rule for their fields.
    4. *An array of a struct that an edit took away* (`questions`, seed 1000). The kept question about the description of `Vector{Point}` stopped the
       compiler, so an agent that deleted `Point` got "a fault in the server". This fault is on `main`. The code of a slot whose type is gone is "" now.
    5. *The kept code of `select f(Union{Mark,Point})`* stopped in the same way after the correction of point 1.
    6. *A valid struct that names a type with an error.* A field that is an address needs only the names of its types, so `struct Holder` with the
       field `items::Vector{Wrong}` is valid, and `x isa Holder` needs its description, which names the one of `Wrong`. There was none, so the test gave
       "a fault in the server: there is no function". This fault is on `main` too. A type with an error has the description of an abstract type now:
       no value of it can exist (decision 90).
  - **Corrections of the comparisons.** Stock Julia can not define two structs that name each other, so `load_in_julia` gives the type `Any` to a field whose
    type comes later. The reader of the test programs knows that Julia refuses a line that starts with `/`, `^` or `%`. `compare_questions`
    puts the compiler back with new questions, because the memory of the old ones is not complete after a fault. Four tests have other seeds, because the
    generators changed and the old seeds reached fewer cases than the tests ask for: `QuestionTest.jl` 5, `ProofTest.jl` 61, `ProgramRunTest.jl`
    42 and `CollectTest.jl` 43. No round of about 30 other seeds gave a difference.
  - **One fault of the reader, corrected** (`reader`, seed 1000). Julia reads `a *==(b)` as `a * ==(b)`, because an assignment such as `*=` has no `=` after
    it. The reader read `*=` there. The fault is on `main`.
  - **An open fault (`proof`, seed 1002). It has [a plan of its own](the-compiler-names-all-and-never-picks-one.md).** A call with open values that two methods with an error can fit:
    `f4(S2, Union{Bool,S2}, Union{S1,S2})` and `f4(S2, Union{Bool,S2}, S1)`. `find_select_obstacle` of `Checker.gl` names the first
    method with an error in the order of `ASK_METHODS`, and that is the order of the texts of the slots, which hold the long numbers of the
    types. So the store named the first method, and a new store with the same program the second. Both servers order the other obstacles
    by the names (`find_obstacles`), but the compiler does not know the names. The fault is on `main` since part 3 of step 2 (c7e34be).
  - **A second fault, corrected,** which the session of the closures found. A call with open values can reach a method without a `return` and
    another one with a value:

    ```julia
    function visit(sizes::Vector{Int}, shape::Box)
        push!(sizes, shape.size)
    end
    function visit(sizes::Vector{Int}, shape::Ring)
        return shape.size
    end
    ```

    For `shape::Union{Box,Ring}` with a `Box` in it, `visit(sizes, shape) === nothing` was `true`, because the selection gave `nothing` for the first
    method (`compute_select_result_type`). Julia gives the value of the last statement, so it is `false` there. **The owner, 2026-12-22:** the checker refuses
    the use of the result, as it does for `shape::Box` (section 18, "The text"). A call whose result nobody uses stays right. A method that always ends with an
    error adds nothing to the result type now, so a call with such a method for all other values gives the type of the other methods, as in Julia.
    Decision 131 has the rule. Tests: "a function that gives no value" of `CheckerTest.jl`, and `run_methods_without_value` of `LanguageProgram.gl`.
    - [ ] **Open, fault 252: the result of a call can not be used when each method that can fit always throws.** Found on 2026-12-27, not repaired.

      ```julia
      function refuse(shape::Dot)
          shape isa Dot && throw(ArgumentError("no dot"))
          return shape.size
      end
      function use(shape::Shape)
          return refuse(shape)
      end
      ```

      The checker refuses `use`: "refuse(Shape) gives no value; a method that can fit has no `return` with a value". The text is wrong too, because the method has a `return`. Stock Julia accepts the program, and
      `use(Dot(3))` throws `ArgumentError("no dot")`. The last lines of `compute_select_result_type` give `nothing` when no method adds a type. The same program is accepted with `shape::Dot`, with one more method that
      returns, and with the call as a statement. A method without a `return`, whose body only throws, is refused for `shape::Dot` too: "refuse(Dot) gives no value".

      The way out is a written result type: `function refuse(shape::Dot)::Any`. The converter of ProjecturEd writes it for a function that only throws, such as the default method of `make_unsynced_placeholder`, so
      no definition of the editor is known that stops for this reason.
  - **The check before the commit of the generators.** 38 of 39 test files pass with 70,632 checks, and the documents with 167. `ProofTest.jl`
    fails with the open fault of seed 1000. Of the 20 comparisons with 4 rounds, `proof` gives a difference for seeds 1000 and 1002, the two
    open faults, and the other 19 give none; `executables` with 20 rounds gives none.
  - **The check at the end of 6.2** (2026-12-22). All 39 test files pass with 70,835 checks, and the documents with 171. All 21 comparisons give no difference, with
    2 to 20 rounds each; `proof` has seeds 1000 to 1003. `QuestionTest.jl` needs 3,200 MB, before the change too, so it ran with the limit of
    3,500 MB that `main` has.
  - **The merge of `main` f65125c** (2026-12-22), with the exceptions and the text of the closures. Decision 124 of this branch is decision 130 now, because
    `main` has a decision 124 of its own and another branch uses 125 to 127. The merge joined three things:
    1. *The rule for a branch that never runs, with a `try`.* Each block of a `try` can hold such a branch, a `throw` and a `rethrow` end a path, and a
       `try` whose blocks all leave ends the path too. Tests: "a branch whose test can never hold has no check and no result" of `CheckerTest.jl`, and
       `run_without_dead_code` of `LanguageProgram.gl`.
    2. *The comparison `instances`* of `main` gets programs with open types now. It counts a call that no method fits as a stop, and a
       call where only Julia finds a winner as a `no_winner`.
    3. *The round of `conditions`* has 30 edits in place of 100. With the programs of both branches, a round of 100 edits took 46 to 192 s, and a round can
       take 120 s. Of this time, 52 % is the run of the tests in stock Julia, and 36 % the start of servers with an empty store.
  - **One more fault of `main`, corrected.** In a `finally`, the checker kept the narrow type of a variable that the block of the `try` changed. After
    `x === nothing && return 0`, a `try` with `x = nothing` and a `finally` with `x + 1` had no error, and the code read `nothing` as an `Int`. The checker
    now gives such a variable its whole type there. Test: "a value of an open type needs a test with `isa`" of `CheckerTest.jl`.
  - **The check of the merge.** All 41 test files pass with 28,718 checks. All 22 comparisons give no difference, with 2 to 20 rounds each. `main` made the
    rounds of three tests smaller, so two of them have other seeds: `QuestionTest.jl` 148 and `ProgramRunTest.jl` 41.
  - **The merge of `main` fd266c9** (2026-12-22), with part 2 of the exceptions: a call that no method fits, or that two fit without a winner, throws a
    `MethodError` with the names of the methods that the process keeps (decision 130). Both branches had corrected the types of the arguments of an
    executable, and the form of `main` stays: the build writes the numbers of the two types into the file. The seed is new, with 2,295 functions. All 41
    test files pass with 28,784 checks, and all 22 comparisons give no difference.
  - **The merge of `main` c790301** (2026-12-22), with the copy of an instance and the addresses of C. The random programs have values of open types and addresses
    now, also an address in an `Any`. The merge joined two rules for `===`:
    1. *Two addresses of two types,* such as `address === C_NULL`, are an error of the checker, which is the rule of `main`.
    2. *Two values of other different exact types* are never the same, so no code compares them, which is the rule of this branch.

    `can_have_values` and `is_wrong_type` of this branch know the address types too.
  - **The check of this merge.** All 41 test files pass, and all 22 comparisons give no difference, `reader` with 20 rounds and `instances` with 8. The seed is new, with
    2,324 functions, and `QuestionTest.jl` has the seed 64. Five places of the comparisons did not know a new part of the language, and they know it now:
    1. *`reader`:* `C_NULL` as the name of a function, a keyword as a type after a new line, and a text after a condition in its line. The language refuses each one.
    2. *`instances`:* a program that throws a value that is no exception, and a last value `nothing` of an open type, which the answer shows
       ([instance.md](../../documentation/package/runtime/instance.md) has this difference from the REPL of Julia).
  - **The merge of `main` 7636742** (2026-12-22), with the measures and the reads in the holder. All 43 test files pass, and 13 comparisons that use the server give no
    difference, with 2 to 8 rounds each.
  - **The merge of `main` ed14cc9** (2026-12-22), with the short comparisons before a land. They run more rounds than the checks before, and found four more differences:
    1. *A build that reaches a method with an error* (`builds`, seed 1020). When only a call with values of open types selects the method, `giulia build` did not see
       the error, and the answer was "the machine code has no function". The build now goes from the method to each function that can select it, as the tests do. Test:
       "a function that can not start an executable gives the reason, and no file" of `BuildTest.jl`.
    2. *A call in code that never runs* (`queries`, 3 of 120 rounds). It calls no method, so `uses f(Int)` does not give it when `f` has more methods. With one method,
       both names mean the same, and the answer has it. The comparison did not know this, and [the guide](../../documentation/guide/command-reference.md) says it now.
       240 rounds give no difference.
    3. *A merge with a decision that puts a constant in the place of a struct* (`merges`, seed 1011). A name keeps its kind in an edit, so the server refuses it. The
       comparison counts this as `unclear`, and the documents say the limit.
    4. *A method that loses the name of its struct* (`texts`, 3 of 200 rounds). This fault is on `main` too, as an open fault of
       [the plan of the short tests](../done/the-tests-stay-short-and-github-does-the-heavy-work.md), and the owner approved a land with it open. Its cause: the whole text of a group removes a
       struct, and a method of the struct stands in another group. Corrected on 2026-12-23: the struct is a function then, as after a load. Test: "a method of
       a struct" of `WholeTextTest.jl`.
  - **The merges before the land** (2026-12-22). `main` came in at 90ec3dc, dad8fde, d106fcb, ec9aaac, 865bb0e and 4465401: the reports of the exceptions, the short
    tests, the proof of the holder, the small merge and the measures. The seed is new, with 2,408 functions. The last checks found three more things:
    1. *The obstacle of a default constructor.* When a struct has an error, a call of its default constructor that selects its method when the program runs gave
       `new Box(…)` as its obstacle. This slot has no definition and no check, so the server in Julia stopped with a fault. The obstacle is now the struct, as for
       a call with exact types. The fault was on `main` too. Test: "a slot without a definition that is not valid is blocked by the definition that it comes from"
       of `CheckedProgramTest.jl`.
    2. *A race of `HolderTest.jl`,* on `main` too. The test read the open files of a holder before the holder had read its program and closed the store. It now
       waits until the holder waits for a request. 2,100 rounds of this case show no failure; before, 3 of 1,000 did.
    3. *The budget of the test files.* A program with open types has more methods and more tests, so a random round costs up to two times as much as on `main`,
       and all files needed 103.9 % of the budget. Seven test files have fewer random rounds now: `ProofTest.jl` 24 edits in place of
       60, `BinderTest.jl` 600 in place of 1,800, `LanguageServerTest.jl` 10 in place of 40, `MergeTest.jl` 200 in place of 300, `ReaderComparisonTest.jl` 500
       texts in place of 1,000, `PrinterTest.jl` 40 in place of 60, and `InstanceComparisonTest.jl` 8 in place of 12. `CollectTest.jl` has a cheaper seed. The
       random comparisons before a land keep their number of rounds.
  - **A second case of the open fault of `texts`** (seed 1027). A whole text removes the struct `Row` with its methods and gives a function `Row`. The function gets
    a new number, and the comparison expects the number of the struct. With a method of `Row` in the text beside the line `function Row end`, the method loses its
    number too, against decision 109. `main` gives the same answers. **The owner, 2026-12-22,** approved
    the land with this case open.
  - **The checks before the land** (2026-12-22, with `main` 4465401). All 44 test files pass with 29,454 checks and 96.3 % of the budget. Of the 26 random
    comparisons, 25 find no difference, and `texts` finds the 3 rounds of its open fault in 200.
  - **The measures.** The compiler has 1,063 functions in place of 1,044, and this makes nine rows worse. Eight of them are 1.0 % to 3.9 % worse, and the owner accepted
    up to 5 % for this reason. The largest memory while the compiler compiles its source is 5.8 % more, 338,576 kB in place of 319,880 kB. A search for free
    memory starts after each 256 MB, so this row jumps: the branch with 0.6 % more source needs 329,872 kB, and `main` with 1.9 % more source needs
    331,400 kB. The owner accepted this row too. `GrownArray` is 1.0 % better and `Shapes` 1.5 %.

- [x] **6.3: the rows of section 10 from the real server.** Done on 2026-12-22. [EditCost.jl](../../test/EditCost.jl) has the program and the edits of the probe, with a count of callers, and
  the names that each edit must check, compile and run. It reads them from the store after each edit: a function that was checked has a new record of its question, a compiled block has a new row
  in `code`, and a test that ran has a new result. The test "an edit of a program with selections checks, compiles and runs only what it reaches" of
  `NewServerTest.jl` compares the names with 3 callers of each kind, and `test/run-selection-measures.jl` does it with 100 and prints the table of
  [section 10](#10-the-cost-of-an-edit), which also has the cause of each difference. Two points differ from the text of this part before the code:
  - The table has one row more, "the same, when each caller tests the type of the value". In the row of the probe, each caller has an error in the
    language, so this row alone does not show what the edit compiles and runs.
  - The compiled blocks that are no functions have a column of their own, because `compiled_count` of an answer counts them.
- [x] **6.4: the limits of section 13 that step 2 can reach.** Done on 2026-12-24, with the report in [section 13](#13-the-proof-and-the-measures). The same script measures:
  - measure 1, from an edit of one method to its test results, in a program with 10,000 functions where one function has 400 methods;
  - measure 2, a call that selects one of 400 methods after its first time, against the same program in stock Julia. Its result decides
    the open point of part 3: a lookup in the code of the caller is needed only when this limit does not hold;
  - measure 5, the compile of the compiler by itself, against `main` 877a0ba, the last `main` before the merge of the branch `abstract-types`;
  - measure 6, the memory of a test process after 10,000 different selections, against a process with none.

  Measures 3, 4 and 7 need closures, type parameters and `codes`, which come with steps 3 to 5. The results go into section 13 as a report.
  When a limit does not hold, the report names its cause, and the owner decides how to continue.

  - [x] **The script** measures the four limits: `julia --project test/run-selection-measures.jl limits`, written on 2026-12-22 on the branch `selection-limits`.
  - **The first numbers** (2026-12-23, on `main` 4cbf9e21, before the closures). Other jobs ran on the machine, so the times are too long, and the report needs a quiet machine. The counts of
    instructions and the memory do not depend on other jobs.

    | | Measure | Limit | First number |
    |---|---|---|---|
    | 1 | from an edit of one of 400 methods to its result, 10,000 functions | 100 ms | 710 ms |
    | 2 | a call that selects one of 400 methods, values of 1 / 2 / 16 / 400 types | Julia: 16 / 24 / 65 / 98 ns | 7 / 13 / 18 / 21 ns |
    | 5 | the compiler of today compiles the source of the compiler of 877a0ba | 1.05 times 1.753 * 10^9 instructions | 3.175 * 10^9, 1.81 times |
    | 6 | memory of 10,000 selections | 1,024 kB | 1,812 kB |

  - **The causes, found with profiles:**
    - *Measure 5.* The merge of the abstract types alone (46998836) took the count from 1.753 to 2.666 * 10^9. Both compilers ask the same 8,750 questions, but `is_abstract_type` reads the
      whole tree of a type from its text to look at its kind, which is the first byte of the text. This is 137 of the 152 ms that came in addition in stock Julia. `has_layout` reads the
      whole layout of a struct in the same way. The machine code of today makes the old compiler 11 % slower in instructions.
    - *Measure 1.* The time grows with the count of the methods and not of the functions: 16 ms with 10 methods, 49 ms with 100. The server runs the tests in a copy of its process
      (`find_test_answer`), and the answers that this copy computes end with it. So each edit computes again the selection of each of the 400 tests, which looks at 400 methods, and
      the block of the methods of `width`, which compares each pair of them. Each look at the supertypes of a type also reads its whole tree.
    - *Measure 6.* The table grows when it is half full, and a row has 40 bytes. So 10,000 rows need 32,768 places, which are 1,280 kB, and not the 16,384 places of 32 bytes of section 3.
      The types of the rows need 160 kB more.
  - [x] **The repair of the causes in the compiler**, which the owner approved on 2026-12-23. `ask_tree_kind` and `ask_supertype` of [Question.gl](../../compiler/Question.gl) read only the
    start of the text of a tree, and `has_layout` reads a layout only up to its fields. `is_abstract_type` and `find_supertypes` use them, and so does
    `add_part_type!` of [Tuple.gl](../../compiler/Tuple.gl), which needs only the kind of the type of a field. The test "the kind and the supertype of a definition are the ones of its whole tree" of
    `QuestionTest.jl` compares both ways. The numbers with the repair:

    | | Measure | Limit | Before | With the repair |
    |---|---|---|---|---|
    | 1 | from an edit of one of 400 methods to its result, on a machine with other jobs | 100 ms | 710 ms | 525 ms |
    | 5 | the compiler of today compiles the source of 877a0ba | 1.05 times 1.753 * 10^9 instructions | 3.175 * 10^9, 1.81 times | 2.248 * 10^9, 1.28 times |
    | | the compiler compiles its own source of today (`CompilerRounds`) | | 9.69 * 10^9 instructions | 6.12 * 10^9 |

    After the merge with the plain tuples and the calls with keywords, measure 5 needs 2.26 * 10^9 instructions, 1.29 times, and `CompilerRounds` 6.95 * 10^9 in place of 10.94 * 10^9.

    So measures 1 and 5 do not hold yet. The rest of measure 5 comes from the facts about a method and from the conditions, which the compiler of 877a0ba did not have, and from the machine
    code of today, which needs 11 % more instructions for the old compiler. The rest of measure 1 is the work that the copy of the process does again at each edit.

## 18. The design of step 3

Written on 2026-12-22, before the code. These points are proposals of the assistant, but for one decision of the owner in [the type of a value](#the-type-of-a-value). They follow section 8 and
[decision 20](../../documentation/design/architecture-decisions.md#20-a-closure-is-named-by-its-place).

### What the editor uses

[count-closures.jl](../../probe/count-closures.jl) read the 934 source files of the editor on 2026-12-22. It reads the text, so the closures that the macros make are not in
these numbers.

| Form | Count |
|---|---|
| closures: `x -> ...` / a `do` block | 3,060 / 406 |
| local functions: `name(x) = ...` / `function name(x) ... end` inside a function | 391 / 270 |
| of these 4,127, without an argument | 1,976 |
| of the 2,151 with arguments: no argument has a type / some have one / each has one | 2,118 / 5 / 28 |
| use no variable from outside / one or two / three or more | 508 / 2,685 / 934 |
| assign a variable from outside | 164 |
| have keywords / default values / a variable number of arguments / a tuple of names as an argument | 9 / 3 / 3 / 14 |
| local functions that name themselves / that have two methods | 22 / 2 |
| a call of a variable / of a field of a variable, as `cell.compute(x)` / of another expression, as `make(1)(2)` | 2,264 / 190 / 25 |
| a function of the editor as an argument / a function of Julia | 457 / 320 |
| `value::Type` with a value, as in `is_match(item)::Bool` | 648 |

**The main result: 98 % of the closures with arguments write no type.** Such an argument has the type `Any`, as each argument without a type. So its closure can give it to a
method, and `item.size` in it waits for [plan D](a-field-is-found-by-its-name.md).

### How a call finds the code of a value

[closure-costs.c](../../probe/closure-costs.c) and [closure-costs.jl](../../probe/closure-costs.jl) call 10,000 closures `item -> item.size + limit` from an array, in an order by
chance. The numbers are ns for each call, the best of 300 rounds, on a machine that did other work too:

| Closures in the array | 1 | 2 | 16 | 400 |
|---|---|---|---|---|
| by the description of the type of the closure | 2.5 | 8.4 | 13.1 | 15.3 |
| by the table of selections | 2.6 | 8.5 | 13.1 | 15.4 |
| Julia 1.14, an array of `Function` | 6.3 | 6.4 | 32.9 | 63.0 |

A direct call needs 0.9 ns in the C program. A call in Julia that knows the type of the closure needs 0.2 ns, because Julia copies the closure into the loop. **The two ways cost the
same, so the cost of an edit decides,** and the description wins: a new closure adds a description and changes no list. As with methods, two closures in one array are slower than in Julia.

### The text

| Form | In the tree |
|---|---|
| `x -> value`, `(x, y::Int) -> value`, `() -> value` | a new kind of node, a *closure*: its arguments and its block |
| `function (x) ... end`, `x -> begin ... end` | the same, without a written result type. The printer writes a block that is not one short statement as `function (x) ... end`. |
| `map(items) do item ... end` | the call with the closure as its first argument. The printer writes `do` for such a longer block. |
| `function name(x) ... end` and `name(x) = value` inside a function | a *local function*: a closure with a name |
| `f(x)` where `f` is a variable, `cell.compute(x)`, `make(1)(2)` | a new kind of node, the *call of a value*: the value, and its arguments |
| `value::Type` | a new kind of node: the value, and the type |
| `width` in the place of a value, where no variable has this name | the name, as today. It is a use of the function, so a rename and `uses` find it. |

- **The numbers of the new kinds of nodes** are 41 for a closure, 42 for the call of a value and 43 for the type of a value.
- **The variables of a closure** follow Julia: a name that the function around it assigns or has as an argument is that variable. Each other name that the closure assigns is its own.
- **A block needs a `return` to give a value,** as a method does. The value after `->` needs none. **The owner, 2026-12-22:** "ok, I agree, keep the Giulia way". So the last
  statement of a method or of a block does not become its value, as it does in Julia. Two results follow, which the assistant recommended and the owner agreed to:
  - **A call by name:** the checker refuses the use of the result when a method that can fit gives no value. This is found before the run. The branch `open-types-proof` corrects it:
    on `main`, with `visit(sizes, shape::Box)`, whose only statement is `push!(sizes, shape.size)`, and `visit(sizes, shape::Label)`, which returns 3, the test
    `visit(sizes, shape) === nothing` is `true` for a `Box`. In stock Julia it is `false`.
  - **A call of a value:** the compiler does not know the methods behind it, so the run stops with a message when the caller uses the result of a function without one. So `select width(Any)`
    must tell `called width(Any)` that the method gave no value.
- **Why the owner's rule is good for the compiler:** a method that runs only for its effect has no result. With the rule of Julia, `if n > 0 push!(a, n) else pop!(a) end` at the end of a
  method gives an array or a number, and the checker refuses such a result. The cost is the `return` in a Julia program. The converter of the editor writes it: 379 of the 8,135 methods of
  the editor that are written as `function ... end` end each path with a `return` or an error.
- **Refused, with a message:** keywords, default values, `...` and a tuple of names as arguments of a closure; two methods of one local function; a use of a local function before its
  definition; a second assignment to its name; `requires`, `provides` and `declares` in a closure.
- **In the store,** nothing changes. A closure is a part of the content of its method.

### The types

- **`Function`** is a new abstract type of the language, below `Any`. The type of each closure and of each function is below it. So `compute::Function`, `Vector{Function}`,
  `Union{Nothing,Function}` and `f isa Function` need no other rule.
- **The type of a closure** is `Closure{1, count_wide(Vector{Item}, Int)}`: its number in the text of its method, and the slot of the method. An answer shows it as "closure 1 of
  `count_wide(Vector{Item}, Int)`". The braces hide the parentheses and commas of the slot from the functions that read the types in a slot. So these functions must skip what stands in
  braces also when they look for the first `(` and for the `;` of the keywords.
- **It is an exact type,** a struct that can not change. Its fields are the variables that it uses, in the order of their first use. A place of an open type gets it in a box. A
  closure that uses no variable is a constant, as `nothing` is, and makes no value in memory.
- **The type of `width` as a value** is a struct without fields. Its text is `Typeof{width}`, for the same reason, and an answer shows it as `typeof(width)`, as Julia does.

### The compiler

1. **The check of the method checks the body of each closure in place,** with the types that the variables have there. So the result type of a closure is known at once when the method calls
   it, and no two questions wait for each other. When the type of a variable grows later, the check runs again, as it does today for a loop. An error in a closure is an error of the method.
2. **A new question, `ASK_CLOSURES`,** gives for each closure of a method the variables that it uses, their types, and which of them are shared. It is a part of the answer about the body.
3. **The code of a closure has a slot of its own,** `Closure{1, f(Int)}(Any)`. Its tree is that part of the tree of the method, and its first argument is the closure itself. It reads
   only its own tree and `ASK_CLOSURES`. So a new body of a closure is looked at in two functions and compiles one, as section 10 says.
4. **A direct call,** where the compiler knows the closure, calls this slot, and a small closure is copied into its caller, as a small function is.

**A call of a value of an open type.** The description of a type gets a list of its calls: for each number of arguments, the slot of an entry.

| Slot | What it does | Who names it |
|---|---|---|
| `called Closure{1, f(Int)}(Any)` | gets the closure and each argument as a pointer, tests the types that the closure writes, reads the values, calls the closure, and gives the result in a box | the description of the closure |
| `called width(Any)` | gives its arguments to `select width(Any)`, and gives the result in a box | the description of `Typeof{width}`, one for each number of arguments that a method of `width` takes |

- **The result of such a call is `Any`,** as in Julia. `is_match(item)::Bool` makes it a `Bool` again ([the type of a value](#the-type-of-a-value)).
- **Faults:** a value that is no function, a wrong number of arguments, and an argument that does not fit its written type stop the run with a message. Julia gives a `MethodError` in each case.
- **The record of a test** needs no new kind of row. The entry and the closure set their marks, and `select width(Any)` adds its rows. A call that finds no entry marks the slot of the type, so
  a new method with this number of arguments runs the test again.
- **A function as a value reaches all its methods.** So they compile before a test that uses `map(width, items)` runs, and an executable holds them.
- **The facts of a method** are unknown after a call of a value of an open type, as after a call that selects. A direct call reads the summary of the closure.

**Rejected:** a slot for each type of a function that gets a closure. Each new closure then changes the list of the methods behind it. **Rejected:** the check of a closure as a question of
its own, which asks for the types of the variables. The method asks for the result of the closure, so the two wait for each other in the most common form of a local function.
**Rejected:** a type for an argument without one, from the calls of the closure. The closure then has more than one code, against point 1 of section 2. Step 4 gives the exact codes.

### A variable that changes after the closure was made

- **A closure copies each variable** that gets no value after the closure was made. In all other cases the variable is *shared*: it lies in a small value of its own that can change,
  `Shared{Int}`, and the function and its closures hold its address.
- **The compiler decides from the text:** a variable is shared when a closure assigns it, when an assignment stands after the closure, or when a loop around both can run the assignment
  again. A variable that belongs to one pass of a loop is a new one in each pass, as in Julia.
- **Its type** comes from all its assignments, also those in closures. Behind a test with `isa`, a shared variable keeps its whole type, because a call can change it. The message then says
  to copy it into another variable first.
- **It has a value on each path** at the place where a closure that uses it is made. Julia also takes a later first assignment. This is a limit.
- **A local function that names itself** calls its own slot with its own value, so it needs no shared variable. It needs a written result type, as each method that calls itself.

### An instance

- **An update** compares the closures of both programs, as it compares the structs. A closure is an old type when it uses other variables, or when it is gone.
- **The numbers of the closures can move.** With a new closure before two others, a value of closure 1 would run the code of the new one. So a closure also counts as old when its text
  now has another number, and the update is refused when a variable can hold it.
- **A closure whose text is gone** counts as old too when its method has another number of closures now. Without this rule, closure 1 with the text `() -> a(x)` runs the code of a new
  closure 1, `() -> log(x)`, and no error says so, because both use `x`. When the number of closures stays, closure 1 with an edited text is still closure 1, as a method with an edited
  body is the same method. **A limit:** an edit that changes the places of two closures and the text of both looks like two edited texts.
- **A request with a closure** is refused until part 4. The value can stay in a variable after the request, so part 4 must first keep its code. If this does not work, the refusal stays.

### The parts

The number of the parts is fixed. Each one ends with its tests green, the documents up to date, and one commit or more.

- [x] **Part 1: the text.** Done on 2026-12-22, see [what part 1 decided](#what-part-1-decided). The parser, the reader with the variables of a closure, the printer, the uses, the merge, and the messages. *Done when* each form of the table above comes back from the
  printer with the same tree, and the comparison of the readers has closures.
- [x] **Part 2: closures and functions as values.** Done on 2026-12-22, see [what part 2 decided](#what-part-2-decided). `Function`, the check in place, `ASK_CLOSURES`, the slots, the descriptions, a direct call, a call of a value of an open type, and
  `value::Type`. *Done when* each rule above without shared variables has a test that compares with stock Julia, also for the faults.
- [x] **Part 3: shared variables and local functions.** Done on 2026-12-22, see [what part 3 decided](#what-part-3-decided). *Done when* closures that change one variable, closures from a loop, and a local function that calls itself give the result of stock Julia.
- [x] **Part 4: the servers.** Done on 2026-12-22, see [what part 4 decided](#what-part-4-decided). The record of a test, the facts, the report of a fault, an instance with its update, a request, and an executable. *Done when* both servers give the same answers, and an
  update with a moved closure is refused.
- [ ] **Part 5: the proof and the measures.** After the JSON editor ([section 16](#what-goes-first-while-many-sessions-work)). Closures in the random programs, the two rows of section 10 with closures from the real server, the cost of a call against the table above, and a new seed.

**The order with the other branches.** Part 2 lands after `open-types-proof`, because both change the same places of `Checker.gl`, `Selection.gl` and `SelectionCode.gl`. The session
that works on `open-types-proof` asked for this on 2026-12-22. The owner said on the same day to start part 2 on top of that branch, before its land. In part 1, the checker only refuses
each new kind of node with a message.

### What part 1 decided

The owner said on 2026-12-22 to start part 1. The branch took `exceptions` in before it was on `main`. These points are decisions of the assistant.

**The tree**

- **A closure has the children of a function:** the list of its arguments, its result type and its block. A closure with a name is a local function, and it is a statement.
- **The parser does not know the variables.** It makes `f(x)` a call, and the reader turns it into a call of a value when `f` is a variable there. In the same way, the reader turns the
  `name::Type` of the parser into the type of a value where a value stands.
- **`x -> value` is a block with `return value`.** So `function (x) return x end` prints as `x -> x`. Julia has one tree for `x -> f(x)` and `x -> begin f(x) end`, and the language has
  two, because the second one gives no value. The comparison of the readers takes the two as equal.
- **Statements behind `->`:** an assignment, `if`, `for`, `while`, `try`, a function of the language without a value, such as `push!` and `throw`, and a guard that ends in one of them.
- **A program of before can get an error.** On `main`, `f(x)` in a method with a variable `f` called the function `f`. In stock Julia it calls the variable, and so it does here. Until part 2,
  the checker refuses it.
- **For part 2:** a closure `x -> show!(x)` returns a call of a method that gives no value. The checker must take it as a closure without a value.

**The print**

- **A short block** is one short statement without a comment. An assignment there stands in parentheses: `() -> (a = 1)`. A block whose one statement is another call is a long one,
  because `x -> f(x)` gives the value of the call.
- **A comment** in the block of a closure stays there. The comment behind its head belongs to the closure, and the comment behind its `end` belongs to the statement around it.

**What the reader refuses, beyond the list above**

- **A closure in a `requires`, a `provides` or a `declares`.** A merge gives new names to the arguments there, and the names in a closure could then mean other variables.
- **A local function with the name of a variable that has a value**, also in two loops of one function that do not touch each other.
- **`rethrow()` in a closure** inside a `catch`, because the closure can run after the `catch`.
- **Keywords in a call of a value,** a named function in the place of a value, and a use of a variable that has no value at the place of the closure.

**The names that an agent sees.** A thing gets its number in a text when one closure of the method has a variable with its name, also at a use outside of this closure. The rule is simple, and
the text always leads back to the same things.

**The checks.** Each form of the table comes back from the printer with the same tree. The comparison of our reader with that of Julia has closures in its random texts, and four seeds
of 15,000 texts gave no difference. The tests of the binder and the merge rename a function that a closure calls. The reader of the tests also takes a method inside a struct now. Before, it
gave no answer about the program of the language, so the comparison of the printer said nothing about it.

**The cost for a text without closures,** counted in instructions over the 916 KB of the compiler of `main`, by the compiled compiler of each side: the read needs 631 M against 618 M,
and the print 115 M against 109 M. The first version of the printer looked for a closure in each value that it tried in one line. Now it looks one time for each definition.

### What part 2 decided

These points are decisions of the assistant. They change or complete the design above.

**The types and the check**

- **A closure without a name has no written result type.** Stock Julia reads `function (x)::Int … end` and then refuses it, in 1.12.7 and in 1.14. So the reader refuses it too, with a
  message that names `return value::Type`. When the values of a closure have two types that no exact type joins, the closure gives `Any`. For a method this stays an error, because a
  method can write its type.
- **Two functions of different types join to `Function`**, as in `[x -> 1, x -> 2]`, whose type is `Vector{Function}`.
- **The question is `ASK_CLOSURE`, with the type of one closure as its name,** and not one question for all closures of a method. So a change of one closure reaches no function that uses
  another closure of the same method.
- **`f(1)` with `f = width` is a call by name for the checker.** It selects, it reads the summary, and it gives the errors of a call of `width`.
- **`length` as a value is an error,** and so is a type as a function, `Box`. Both messages say what to write.

**The run**

- **`called width(Any)` has no `select width(Any)` behind it.** It has the code of the selection in itself. For a function with one method of this number of arguments, it only tests the
  types and calls the method.
- **The description of a type holds the list of its calls:** the place of the list, then for each number of arguments the slot of the entry. A type that is no function has the place 0.
  This number stands in each description, so the run process can not read the code of an older seed. The branch has a new seed, made from the seed of the build.
- **A function that gives no value gives the address 0 to its entry.** The caller stops the run only when it uses the result. This stop is no exception, because no program of Julia has it,
  so a `catch` does not take it.
- **The call of a value that fits no method, or that is no function, throws a `MethodError`,** with a reason that names the function and the types.
- **`value::Type` throws a `TypeError`** with the four fields of Julia: `func`, `context`, `expected` and `got`.
- **A function as a value whose method has a keyword without a default value** throws an `UndefKeywordError`, as in Julia. This is so since step 3 of the
  [plan of the operations](an-operation-is-a-call-of-a-function.md), because the method itself looks at its keywords when it runs.
- **A copy of a small closure into its caller** counts only the nodes of its text, and not the assignments that take its variables out of its value.

**The answers to an agent**

- **A call in a closure is a call of its method.** So `callers` names the method, and the answer about the body of a method has the slots that its closures call.
- **A method that has a function as a value can reach all its methods.** So it can not run while one of them has an error, as it can not when it calls it.
- **The cause of an unknown fact** ends at the step "calls a value, whose code the run finds".
- **The facts of the plan [the summary of a method holds its facts](the-summary-of-a-method-holds-its-facts.md)** came to `main` before the closures: a method ends, it gives the same result
  each time, and the types of the exceptions that can leave it. Each of them holds for closures too. [QuestionTest.jl](../../test/QuestionTest.jl) has a table with 32 methods: a method that
  only makes a closure, one that calls it, one that calls a function in a field, a cycle of calls through a closure, and a loop whose array a closure changes.
  [ClosureTest.jl](../../test/ClosureTest.jl) runs each declaration at the safety level 2 with closures, with stock Julia. `value::Type` adds a `TypeError` to the exceptions.
- **The merge with these facts had five faults**, which the new tests found:
  a closure did not take a variable that only the measure of a loop uses; the check of such a measure read the list of the calls of the method in place of that of the closure;
  the error of a declaration could be at a wrong line in a method with a shared variable; a declaration of `throws` did not know the `TypeError`; and the reason of a broken measure in a closure
  looked for its loop in the method.
- **The own methods of an operation** ([the plan of the operations](an-operation-is-a-call-of-a-function.md), step 2) came to `main` before the closures too. `x -> x == wanted` in a closure
  calls the own method of `==`, and the method that has the closure is the caller. A closure such as `() -> pop!(stack)` gives no value when the own `pop!` gives none, as `x -> show!(x)` does.
- **`uses f(Int)` had a fault,** which the merge with the own operations showed: it read the slot of a call in a closure from the list of the calls of the method. Now the checker keeps the
  list of each closure. [QueryTest.jl](../../test/QueryTest.jl) has the case.
- **`explain`** compares the calls of closures too. The text of an expression in a closure is missing until part 4.
- **`explain` follows the call of a value.** The first form followed only the calls that the text of a function names. So the callers of a closure left out a function such as `apply(cell, 2)`,
  a write in the code of a value was no difference of the changed function that called it, and `last_calls` had no call of a value. Both servers had this fault, so their comparison did not
  find it. Now the local facts say which functions call a value, and each of these can call each value whose code ran. The last calls also have the method of a call that selects.

**A request** calls the closure or the function that a variable of the instance holds, as `add(1)`, and keeps a closure that a function made. When its last statement is
the call of a value and the function gives none, the request gives no value. A closure in the text of a request is refused until part 4.

**An instance, until part 4.** An update is refused when a variable can hold a closure: when its type is that of a closure, or `Function` or `Any` while the instance has seen a closure. So no
old value can run the code of another closure. Part 4 compares the closures of the two programs and refuses only what the design above names.

**A function that a variable of an instance holds** needs the code of the program of now. In the first form of this part, `cell.compute(4)` ran the old code of `double` after an edit and an
update, because the request says nothing about the function in the field. No test had this case; the work on part 4 found it. Now the instance keeps the types of the functions that its code
reached. A request whose variables can hold a function brings the code of these functions, and is refused when one of them has an error. An update is refused when a variable can hold a
function that is gone. A program that runs has no such case: its state holds only numbers, addresses and structs of them.

**The checks.** [ClosureTest.jl](../../test/ClosureTest.jl) compares each rule without shared variables with stock Julia, also the faults, with and without copies of small functions. The
tests of the new server give the same program with closures to both servers and compare each answer. [BuildTest.jl](../../test/BuildTest.jl) has an executable with closures, and
[InstanceCommandTest.jl](../../test/InstanceCommandTest.jl) has the requests and the refused update. So part 4 has less to do: the facts, the record of a test, the calls of closures in
a report, and an executable work.

**Left for part 4:** the comparison of the closures of two programs in an update, a closure in the text of a request, and the text of an expression in a closure in a report. A report also
writes a call with a `do` block of many lines in one line, which is hard to read. All of these are done, see [what part 4 decided](#what-part-4-decided).

### What part 3 decided

These points are decisions of the assistant. They complete the design above.

- **The box.** The type `Shared{Int}` is a struct that can change, with one field, `value`. The run process, the search for free memory and the report of a fault read it as each
  other struct, so none of them has a rule for it.
- **The text of a method alone says which variables are shared,** as the design asks. The check of a body starts without them. When its pass finds the first shared variables, it starts
  again with them. So a method without such a variable has no second pass.
- **The place of the box.** The method makes it at the start of the function, of the pass of a loop, or of the block of a `try` that the variable belongs to. The box starts with
  zeros, because a search for free memory can read it before the variable has its first value.
- **In a method with a `try`, each shared variable has its box in memory that LLVM does not keep in a register,** because a call can throw after it changed the variable.
- **The closure that is a local function** gets its own value as its first argument. So a call of itself needs no box, as the design says.
- **The facts.** An assignment to a shared variable changes the box, and no object of an argument. The summary of a closure names it as the changed field `Shared{Int}.value`, and the
  summary of a method leaves it out: only a closure can change a box that existed before the call. In the first form, `count = count + length(values)` in a closure made "changes
  `values`" out of a method that only reads, because the closure holds both.
- **A loop variable** can have a wider type than the elements when the loop also assigns it. The code converts the element now.
- **A limit that the rule for a value has:** `() -> (count = count + 1)` gives no value, because a value comes only with `return`. Julia gives the number.

**The checks.** [ClosureTest.jl](../../test/ClosureTest.jl) compares 15 functions with shared variables and local functions with stock Julia, with and without copies of small functions:
each kind of value, closures of a loop, of a `try` and of a closure, calls after the end of the method, and searches for free memory between them.
[QuestionTest.jl](../../test/QuestionTest.jl) has the facts, [CheckerTest.jl](../../test/CheckerTest.jl) the messages, and [NewServerTest.jl](../../test/NewServerTest.jl) the
answers of both servers. This comparison found that the server in Julia told the run process that a box is an array.

### What part 4 decided

These points are decisions of the assistant.

**The comparison of the closures** follows the design above. The text of a closure is its tree, so a comment is no change. An update also walks into the variables of a closure that stays,
because one of them can hold a struct that changed. A method with an error in the newer program has no closures to compare. The update is then refused with this reason, and not with the
list of the old values: the agent must correct the error, and not forget its variables.

**A closure in the text of a request.** The design left open whether this works, because the closure can stay in a variable after its request. It works without a new table and without a new
input: the closures of a request belong to a method whose name is the text of the request, with two letters for each byte. So `ASK_TREE` and `ASK_BODY` can answer for this method in each
later request and in each newer program. Only a request with a closure gets such a name. The name has the variables that the request uses, and not the other ones of the instance. A closure whose
variable is a closure of an older request holds the text of both, and each such level doubles the letters of the levels in it. So a name has at most 200,000 bytes, and a longer one is an
error of the request. A chain of about ten closures, each one from a request of its own, reaches this limit.

**The instance keeps fewer functions.** Each request with a closure makes a new type. When the instance keeps each one, a request with a variable of an open type brings the code of
all of them. So a request adds its functions only when a variable that it uses or gives back can hold one. `keep((x::Int) -> x > 2, values)` adds none.

**A report** names the call of a closure without the closure in its arguments: `closure 1 of make_adder(Int)(4)`. The way to a variable of a closure is the name of the variable, also for a
shared one. The nodes of the code of a closure have other numbers than those of its method, so `find_method_node` finds the node in the text of the method. An expression that has a closure
of many lines ends after the first line of the closure.

**A fault in part 2** came up here: when a test stopped in the code of a closure, `explain` looked for a condition of the closure and gave a fault of the server. No test had this case. The
correction is a commit of part 2.

**A survey of all commands** followed, with programs that have closures, in both servers: `set` with the shown text, `rename`, `move`, `delete`, `uses`, `list`, `compare`, `merge` with a
conflict and with `--only`, `test` with a run that stops, throws, takes too long or fills the stack, `explain`, the facts, conditions, `declares`, the safety levels, `save`, `load`,
`collect`, `build`, `run`, an instance with a copy, and a server that starts again. It found one more fault, which is in part 2: `explain` did not follow the call of a value. All other
answers were right. A state of `giulia run` can hold no function, and both servers refuse it with the same words. The cases without a test got one in
[NewServerTest.jl](../../test/NewServerTest.jl).

**Two differences from the REPL of Julia** come from the rule that a request is a function: a closure keeps the value of a variable, and an assignment in a closure changes the variable of the
request. [instance.md](../../documentation/package/runtime/instance.md) names them.

### What the merge with the other branches changed

The three parts land together, after the own methods of the operations (decision 143) and the change of places in a live program. These points are decisions of the assistant.

- **An own method of an operation in a closure** is a call as each other one: `orders -> orders[1] == wanted` calls the method `==(Order, Order)` of the program. The rule for a short closure whose last call gives no value holds
  also for `push!` and `setindex!` of the program.
- **`uses` finds a call in a closure** in the method that has the closure. The calls of a closure have their slots in a list of their own, so the search first puts the slot of each call at the number of
  its node. A closure is never in the list of the callers, because no text of the program has its slot.
- **A fault that `queries` found:** the check of a method takes the code that never runs out of the tree, and the other nodes keep their numbers. The search counted the nodes after the check, so its list
  was too short, and `uses` of an operation stopped with an index error. It counts them before the check now. [QueryTest.jl](../../test/QueryTest.jl) has this case.
- **The memory of the tests.** The compiler as a program holds 1.9 GB in a test process, and this grows with the compiler. `QuestionTest.jl` was 2 MB below its limit of 3,500 MB. So the comparison of the kept
  answers has the file [KeptAnswerTest.jl](../../test/KeptAnswerTest.jl), and the edits of the compiler are in [SelfCompileTest.jl](../../test/SelfCompileTest.jl), which needs no machine code of the compiler for them. The three files pass with a
  limit of 3,300 MB.

### The land of parts 2 to 4

**The owner, 2026-12-22,** approved one land for the three parts, and the records below ("yes, accept the records, land and push").

**The checks,** on the branch with `live-copy` merged. All 48 test files pass, with 30,950 checks and 103.3 % of the budget; the bound of the owner for this land is 110 %. The seed has 2,688 functions, and a clone
writes the same seed again. All 27 kinds of the short comparisons ran. `texts` (seed 1127) and `reader` (seed 1005, a `-` at the end of a line in `[ ]`) show one difference each, and `main` without this
branch gives the same two. The other kinds have no difference.

**The cost of the feature is the size of the compiler.** The source has 8.5 % more text, and a build of the compiler has 110 functions more:

| The compiler as the program | More than before |
|---|---|
| its file | 9.9 % |
| its first build, instructions | 10.7 % |
| a build after an edit of one function, instructions | 9.3 % |
| a build without an edit, instructions | 10.4 % |
| it compiles its own source, instructions | 14.5 % |
| the largest memory of this work | 3.0 % |
| the seed in git | 6.4 % |

A probe separated the causes of the largest row. The new compiler needs 0.9 % more instructions than the old one for the source without closures. For its own source it needs 13.5 % more than for this older one: the
text is longer, and the work has 7 searches for free memory in place of 6. In a program of 10,000 functions, the measured requests need at most 1.8 % more.

### The type of a value

**The owner, 2026-12-22:** step 3 also adds `value::Type`. Section 4 did not name it. The result of `is_match(item)` is `Any`, and the language refuses a value of an open type as a
condition. So a program writes `if is_match(item)::Bool`. The editor writes a type behind a value in 648 places. Without this form, a program must write:

```julia
is_wide = is_match(item)
is_wide isa Bool || error("no Bool")
if is_wide
```

These points are proposals of the assistant:

- **`value::Type` has the type `Type`,** and it is an expression of its own kind in the tree. When the compiler knows that the value fits, it makes no code.
- **For a value of an open type,** the code tests the type as `isa` does. When the value does not fit, the run stops with a message that names both types. Julia gives a `TypeError`.
- **A type that no such value can have** is an error in the answer to the edit.
- **`name::Type = value`,** which gives a variable a type for all its values, is another form of Julia. It is not in step 3.

### Not in step 3

- **`map`, `filter`, `any` and the other functions of Julia that take a function.** They come with the library, step 5 of
  [plan A](the-language-gets-the-values-of-julia.md). Until then a program has its own.
- **A function of the language as a value,** such as `length`. The message says to write `text::String -> length(text)`.
- **A type as a function,** as in `map(Label, texts)`. It comes with the types as values in step 4. Until then, a program writes `text -> Label(text)`.
- **The names that Julia gives to closures.** They hold a counter, so the print and `objectid` of a closure differ from Julia.

## 19. The design of step 4

Written on 2026-12-22, before the code. It follows section 7 and decisions [41](../../documentation/design/architecture-decisions.md#41-one-machine-code-for-each-method-and-more-only-where-the-program-asks)
and [42](../../documentation/design/architecture-decisions.md#42-a-type-that-the-compiler-did-not-know-runs-general-code). **The owner decided two points on 2026-12-22:**

| | Decision | The words of the owner |
|---|---|---|
| 1 | A problem that a method with a type parameter has only for some types gives a warning at the call, and not an error. | "yes, a warning at the call, not an error" |
| 2 | Step 5, the exact codes of the tests and the command `codes`, comes after the JSON editor. | "yes, step 5 comes after the JSON editor" |

All other points are proposals of the assistant, which the owner approved with the design on the same day.

**A third decision of the owner, 2026-12-24:** `new` also takes type parameters that the run computes from its values. The words of the owner: "Giulia gets new{typeof(a), typeof(b)}(a, b) with step 4 of its plan for
types." The macro of the documents of the editor writes this form in each constructor:

```julia
struct Pair2{A,B}
    first::A
    second::B
    Pair2(a, b) = new{typeof(a), typeof(b)}(a, b)
end
```

The session of the converter counted on 2026-12-24 that 691 structs of the documents of the editor wait only for this form and for `getfield`. The cells do not need it. On that day, the reader refuses the form,
because only a written type stands in braces. These points are proposals of the assistant:

- *The part:* part 4, where a type is a value. Part 3 gives it the types that only the run makes, and its steps do not change.
- *What stands in the braces:* a written type, the name of a type parameter, or `typeof` of a value. Each other computed type stays an error.

No code of this form starts before the word of the owner.

**One rule follows from the first two decisions: an exact code changes only the speed.** It never changes a result, and never which program is accepted.

### What the editor uses in its text

A count in the text of the 934 source files, on 2026-12-22, without comments and docstrings. It searches for patterns in the text, so the numbers are not exact. For example, `.parameters` can
also be a field of another struct. The code that the macros make is not in it, so the 721 structs of section 4 are not here.

| Form | Count |
|---|---|
| a type as an argument: `::Type{Label}` / `::Type{<:Item}` / `::Type{T}` | 209 / 152 / 36 |
| a symbol or a number as a parameter: `::Val{:dark}` / `::Val{K}` / `Val(name)` | 293 / 11 / 65 |
| `Vector{…}` / `Dict{…}` | 1,073 / 636 |
| a method with `where` / with two or more names / with a limit such as `T<:Item` | 101 / 14 / 10 |
| a struct with parameters | 34 |
| `Box{<:Item}`, for other types than `Type` | 54 |
| a variable that holds a type and gets a parameter, as `K{Int}` | 6 |
| a type that is taken apart: `typename` / `unwrap_unionall` / `.parameters` | 20 / 27 / 77 |

**The main result: the most frequent form is a type or a symbol that selects a method,** and not `where {T}`. No step had `Val{:dark}`: section 14 sent it to plan A, and plan A does not
name it. So it is a part of this step.

### The types

```julia
struct Box{T}
    value::T
end
```

| Type | What it accepts | Kind (section 17) |
|---|---|---|
| `Box{Int}` | the boxes that hold an `Int`. It has a layout and a number of its own. | exact |
| `Box{Any}` | the boxes whose field can hold each value | exact |
| `Box`, `Box{<:Item}`, `Vector`, `Vector{<:Item}` | each box; each box whose `T` is below `Item` | open, so one pointer |
| `AbstractCell{Int}` | each type below it, such as `ReactiveCell{Int}` | open |

- **The rules are those of Julia.** `Box{Int}` is not below `Box{Any}`. In `f(a::T, b::T) where {T}`, both values must have one exact type, so `f(1, "a")` finds no method. `Box(3)` makes a
  `Box{Int}`, and `Box{Float64}(3)` converts the number.
- **A name for a type,** `const Cell = ReactiveCell{Any}`, is a thing of the store, and its content is a type. `Cell(5)` is `ReactiveCell{Any}(5)`.
- **A type parameter that a call can leave without a value,** as `T` in `f(x::Union{Nothing,T}) where {T}` for `f(nothing)`, is an error of the method when its body uses `T`. Julia throws an
  `UndefVarError` in the run.

### In the store

- **A type parameter is a part of the content of its definition,** as an argument is, and not a thing. A method, a struct and an abstract type can have them.
- **A field names a parameter of its struct by its place.** So another name for `T` changes only the text of the struct.
- **Two texts define one method when they accept the same calls.** `f(a::Item)` and `f(a::A) where {A<:Item}` have one slot: a parameter that stands alone at one argument becomes its limit
  there, a parameter that stands once in braces becomes `<:` and its limit, and the others get numbers in the order of their first use. So a new type parameter is an edit of the same
  method, and a merge sees it so.

### The two checks of a method

1. **The check of the method itself** takes `T` as a type that is not known, below its limit. Its errors are errors of the method, as today. An operation that some `T` can have is no error.
2. **The check for a list of types** gives the result type and the called slots. A caller that knows its types asks for it. So the type of `get_largest([3, 5, 4])` is `Int`.

**The warning.** The second check can find a call that no method fits:

```julia
function get_largest(items::Vector{T}) where {T}
    largest = items[1]
    for place in 2:length(items)
        if largest < items[place]
            largest = items[place]
        end
    end
    return largest
end
function find_label()
    return get_largest([Label(5)])
end
```

```
"warnings": [{"slot": "find_label()", "line": 2, "message": "get_largest(Vector{T}) with T = Label, line 4: no method fits the call isless(Label, Label), so the run stops there"}]
```

- **The code for `Label` stops at this place** with the `MethodError` of Julia. For one label the loop does not run, so the call gives the label, as in Julia.
- **It stands at the call where the types are known.** When the caller has a type parameter too, the warning goes to the caller of the caller, and it names each step of the way.
- **It is an answer of its own,** beside the check. So a new body of `get_largest` that brings a warning compiles no caller.
- **All that depends on the type gives a warning,** also a field that the struct does not have, and two methods without a winner. A branch whose test can never hold, such as
  `if T === Int` for `Label`, is not checked.
- **What stays an error:** a line that works for no `T`, and each line outside of a method with a type parameter.

**Rejected, by the owner:** an error at the call. The compiler then refuses `find_label()`, which is right in Julia, and the same call runs when the type is known only in the run.
**Rejected:** no message before the run. The compiler has this knowledge in any case.

### The exact codes

- **A code has a slot of its own:** the method and the list of its types. The definition is the content for each of them.
- **The text names the lists.** A call with known types names one, and the check for this list names the lists behind it. The codes that a test reaches are compiled before it runs, as today.
- **A list with a type that is nested too deep gets no exact code,** because a method can call itself with `Box(x)`, then with `Box(Box(x))`, without an end. The general code does the work
  there. The limit is 8 types inside each other (step 4.8). It depends only on the type. So an edit at another place never changes it.
- **A call that selects its method in the run** takes the exact code when the test reaches this code by its text, and else the general code. So the codes of a test never depend on what
  ran before it.

**Rejected:** a limit for a circle of calls, as Julia has one. The compiler must then know the calls of all methods in the circle, and an edit in one of them changes the codes of the others.

### The general code

- **It gets one more argument,** the list of the types. The row in the table of selections holds it. A value of type `T` is one pointer, as each value of an open type.
- **A field of a `Box{T}`** has its place in the description of the type. In a struct that can change, each field whose size does not depend on a type parameter has a fixed place. In another struct, only the fields before the
  first one that depends on it have a fixed place. (Changed on 2026-12-26. The owner approved the sentence at 09:13: "yes, build both changes on a branch with the new sentence".)
- **An array of `T`** has the size of its elements in its description. A read puts a small element into a box, and a write copies it from the box. The index of an array of unknown
  elements, which step 5 of [the operations](an-operation-is-a-call-of-a-function.md) needs, is this code.
- **A closure in such a method** holds the list too, as one more field.
- **`[x]` with a value of an open type** makes an array of the type of the value, as in Julia. Section 17 refuses it until this step. `[x, y]` stays refused.
- **An operation with a value of type `T`,** as `largest < items[place]`, selects its method in the run. This is step 5 of the operations. Before that step is on `main`, the general code stops there with the
  message that Giulia does not have this yet, and no `catch` takes this stop. So the two steps do not wait for each other. The same holds for a field of a value of type `T`, as `item.size`, until step 2
  of [plan D](a-field-is-found-by-its-name.md) is on `main`.

**The types that only the run makes.** `Box(x)` with `x::Any` can need a type that no code has. The run process then makes its description from the description of the struct and the list of
the types, and keeps it in a table of the process. Its number is above those of the program table, as section 5 says. The record of a test holds the text of such a type, and not its number.
The rule for the layout is then in the compiler and in C, so a test compares the two for random types.

**The selection** compares the form of a type with the type of a value: does `Vector{Label}` fit `Vector{T}` with `T<:Item`? The block of the methods holds these forms as data. The
run process walks through the form and the description, and it finds the value of each type parameter at the same time.

### Types and symbols that select a method

```julia
get_extension(::Type{Text}) = ".txt"
get_extension(::Type{Image}) = ".png"
get_color(::Val{:dark}) = 0
```

- **A type as an argument** has the type `Type{Text}` in the selection. So the key of the row is the type itself, and not `DataType`.
- **`Val{:dark}`** is a struct without fields. Its parameter is a symbol, a whole number or a `Bool`. The names of a `NamedTuple` come with the tuples of plan A.
- **`T` as a value** is the description of the type, from the exact code or from the list. `K{Int}`, where `K` is a variable, gives the type `Box{Int}` when `K` is `Box`.
- **A type as a function,** as in `map(Label, texts)`, calls the constructor. Section 18 left this to this step.
- **`get_type_without_braces(Box{Int})` gives `Box`.** It takes the place of `Base.typename(T).wrapper`, and stock Julia gets a function with this name for the comparisons. The type of `Box` as a value
  is `UnionAll`, as in Julia.
- **`typename` and `unwrap_unionall` stay out.** This answers proposal P8 of [the operations](an-operation-is-a-call-of-a-function.md#2-what-is-decided). The converter lists each
  place that has one, and the port gives it another form. `T.parameters` was a part of this answer until the types had parameters. The branch `parameters-of-a-type` adds it: a tuple with the types and the
  values, where Julia has a `Core.SimpleVector`. The coordinator gave the work to the session "Giulia operation functions" on 2026-12-31, because 5 functions of the editor read the field.

### The cost of an edit with type parameters

These rows go into the table of section 10. A method has 20 lists of types in the text, and 100 functions call it.

| Edit | Looked at / compiled / tests that run |
|---|---|
| the method gets a new body, and no result type changes | 21 / 21 / those that ran the method |
| a caller uses one more list | 2 / 2 / those that ran the caller |
| the new body brings a warning at 5 callers | the same as the first row, and the answers of the 5 warnings |
| `f(a::Item)` becomes `f(a::A) where {A<:Item}` | the text of the callers stays, but those with exact types compile too, because they now call an exact code |
| `Box` gets one more field | the functions that use this field or make a `Box`, for each list |

One function needs about 1 ms in LLVM, and the codes compile at the same time in all processors.

### The parts of step 4

The number of the parts is fixed. Each one ends with its tests green, the documents up to date, and one commit or more.

- [x] **Part 1: the text.** `{T}` behind the name of a struct and of an abstract type, `where`, `<:` in braces, `Type{T}`, `Val{:dark}`, `Box{Int}(3)`, `new{T}(…)`, and a name for a type. The parser, the reader, the printer, the
  uses, the merge, and the one slot for two texts. The checker refuses each new form with a message. *Done when* each form comes back from the printer with the same tree, and the
  comparison of the readers has them. *Needs* `open-types-proof` on `main`. **Done** on 2026-12-22, [below](#what-part-1-of-step-4-decided).
- [x] **Part 2: the exact types and the exact codes.** The rules of the subtypes, the layouts, the selection, the two checks, the warning, and the limit for a deep type. Also a method of a type in braces,
  `function Box{T}(value) where {T}`, from its text to its code. *Done when* each rule of "The types" and "The exact codes" has a test that compares with stock Julia, a method of a type in braces has one too,
  and a warning compiles no caller. *Needs* part 2 of the closures on `main`, because both change the checker and the selection. **Done** and on `main` since
  2026-12-24 (`bad99904`), with the repair of the text that `show` and `save` give for a struct with type parameters and a method inside.
- [ ] **Part 3: the general code,** with the types that only the run makes. *Done when* each test of part 2 gives the same result with only general codes, or stops with the message of an operation that
  Giulia does not have yet, and the layouts of 10,000 random types are equal in the compiler and in the run process.
- [ ] **Part 4: types and symbols that select a method.** *Done when* each rule of that section has a test that compares with stock Julia. By the proposal above, also `new{typeof(a), typeof(b)}(a, b)`: it is done when
  a struct with this constructor gives the same value and the same type as stock Julia, with exact values and with values of an open type.
  **`Type` without braces came before this part** (built on 2026-12-24, on the branch `a-type-in-a-field`, ordered by the owner), because the field `cell_type::Type` of an exception of the cells of the editor needs it. It is an abstract type above
  `DataType` ([decision 215](../../documentation/design/architecture-decisions.md#215-type-is-an-abstract-type-above-datatype-and-as-a-value-it-is-a-unionall)). `Type{T}` as the type of an argument, and `Type`, `Vector` and `Box` as values, stay in this part.
  **`NamedTuple` as a value has the type `UnionAll`** (built on 2026-12-25 on the branch `union-all`, ordered by the owner), for fault 54
  ([decision 229](../../documentation/design/architecture-decisions.md#229-namedtuple-as-a-value-has-the-type-unionall)). `Vector`, `Box` and `Type` as values get this type here, in the two functions that decision 229 names.
- [ ] **Part 5: the servers.** The record of a test, a request, an instance with its update, the report of a fault, and an executable. *Done when* both servers give the same answers, and an update that changes the
  layout of a `Box{Old}` that a variable can hold is refused.
- [ ] **Part 6: the proof and the measures.** After the JSON editor ([section 16](#what-goes-first-while-many-sessions-work)). Type parameters in the random programs, each test with exact codes and with only general
  codes, the rows above from the real server, the limit of 5, and the mark in a loop of section 15.

**What the other plans can start, and when:**

| Part on `main` | What can start |
|---|---|
| 2 | `Ref`, step 4 of [the window](../done/a-program-opens-a-window.md) |
| 3 | the dictionaries, step 4 of [plan C](the-program-gets-its-memory-back.md); the index of an array of unknown elements in step 5 of the operations; the tuples of each length, part 6.2 of step 2 of [plan A](the-language-gets-the-values-of-julia.md#part-6-tuples-and-named-tuples) |
| 4 | `Type{T}` and `Val{key}` in step 6 of the operations |
| 5 | the cells, step 3 of the port, when the other steps that they need are ready too |

**The plain tuples do not wait for this step.** Part 6.1 of step 2 of plan A needs only `open-types-proof` on `main`.

**The order with the closures.** Part 1 touches the text only, so it can go on beside part 2 of the closures.

### What part 1 of step 4 decided

The owner said on 2026-12-22 to do part 1 only. These points are decisions of the assistant, and
[decision 150](../../documentation/design/architecture-decisions.md#150-a-type-parameter-is-a-part-of-its-definition-and-a-type-with-braces-is-one-name) has the main ones.

**The tree**

- **The type parameters are the last child of a definition,** as typed names whose type is the limit. A type with braces is one name with the whole type as its text, as `Vector{Int}` was before.
- **One type has one text.** `Vector{<:Any}` is `Vector`, `Pair{Int,<:Any}` is `Pair{Int}`, `T<:Any` is `T`, and `where {S<:T} where {T}` is `where {T, S<:T}`.
- **The marks of the side parts.** A `requires`, a `provides` and a `declares` name a type parameter by its place, as `#T1`, and an argument as `#1`. So a merge can put a condition of one branch
  below the head of the other branch, which has another name for `T`.
- **A type parameter can have the name of its definition,** as in `struct Box{Box}`. Julia accepts it, and a new name for a struct can make such a text.

**The slot.** The design said that a parameter alone at one argument becomes its limit, and one that stands once in braces becomes `<:` and its limit. A comparison of random signatures with the types
of stock Julia showed that this is not enough: `f(a::A, b::B) where {A<:Item, B<:A}` accepts the calls of `f(Item, Item)`, and `f(a::A, b::A) where {A<:Item}` does not. The rule is now:

1. A parameter that nothing uses goes away.
2. When each use is a bound from above, and at most one use is the type of an argument itself, the limit takes the place of the parameter.
3. A parameter with one use in all, in the braces of the type of an argument, becomes `<:` and its limit.
4. The first three rules run until none of them changes a type. Each parameter that is left gets a number with its limit at the first use, as `f(#1<:Item, #1)`.

Twelve runs with 1,500 random signatures each gave no slot for two types of Julia. **Some pairs have one type in Julia and two slots,** and part 2 must give an error for them:

- a parameter that must be one exact type and has a limit such as `Vector{S}`, against the limit `Vector`;
- a parameter at two arguments whose limit is an exact type, as `f(a::A, b::A) where {A<:Int}` against `f(Int, Int)`;
- `f(a::Box)` against `f(a::Box{T}) where {T<:Item}`, when `Item` is the limit of the struct;
- two types that only the rules of Julia for unions find equal.

**What the reader refuses, with a message for each one**

- `Ptr` and `Union` without braces, a limit in the braces of `Ptr` and of `Union`, and braces behind another type of the language, such as `Int{T}`. `Vector`, `Type` and `Val` stand alone as in Julia.
- A value in the braces of another type than `Val`, and a type in those of `Val`.
- A limit in the braces of a supertype or of a call, and `Vector{Int}(…)`, `Union{…}(…)` and `Type{…}(…)` as calls.
- A `where` in the type of a value. The editor has one such place, `const Points = Vector{Point{T}} where {T}` in `domain/julia/JuliaModule.jl`.
- A `where` of a closure and of a local function. Its text can name the type parameters of the method around it.
- A keyword in a call of `new{T}`.

**What the checker does**

- **Each definition with a new form has one error,** where the form stands, and the other definitions run as before. A name for a type has a check of its own, and each use of it has it as its obstacle.
- **A refused method is the obstacle of each call with as many values,** when no other method has exactly the types of the call. Else the call could run a method that Julia does not select.
  One case is not covered: a method whose argument has a name for a type, as `f(cell::Cell)`, blocks no call that another method fits. A method with a type that the program does not have is the same today.

**Beside the closures and the own operations,** which came to `main` before this part

- **A type that only the compiler makes has a space before its brace:** `Closure {1, f(Int)}`, `Typeof {width}`, `Shared {Int}`. Section 18 writes them without the space. The compiler knows these types by the
  start of their text, so a struct `Shared{T}` of a program gave a type with the same start. The other way was an error for a struct with one of the three names.
- **A type with braces belongs to the program when the name before the braces does,** and a type parameter when its limit does. The rule for an own method of an operation needs this: `Base.length(x::Box{T}) where {T}`
  is right, and `Base.length(x::T) where {T}` is an error.
- **A refused own method blocks each call that it can take,** as another refused method does. A call with only types of the language never runs an own method, so it has no obstacle.
- **A type parameter with a wrong limit leaves the tree,** as each other wrong one does. Before, `where {T<:T}` stopped the reader with an index outside of an array.

**For the next parts**

- **A closure in a method with type parameters** needs the types of the caller in its type. The slot in `Closure {1, f(Int)}` can hold types with braces and commas, so only `split_type_list` cuts such a text.
- **A type parameter that a call finds from a function** gets the type of this one closure or function, and not `Function`. Two different functions in an array give `Vector{Function}`.
- **`function Box{T}(value) where {T}`,** a method of a type in braces, is not in part 1. The editor has it in `CellVector`, `PlaceBlocks`, `ImmutableTable`, `ImmutableList`, `ImmutableSet` and `UntrackedCell`.
  The reader refuses it with a message. The owner decided on 2026-12-22 that part 2 gets it. Part 2 then also needs the text of this form: the parser, the reader, the printer, the uses, the merge and its slot.
- **`K{Int}`, where `K` is a variable,** is a type in braces for the parser, so part 4 must tell a variable from a type there.
- **The text of the editor again,** counted for `where` only: `{T}` 66 times, `{K}` 7, `{K,V}` 4 and `{n}` 3 times, and about 11 limits. About 20 constants are a name for a type.

**The checks.** Each form comes back from the printer with the same tree, and 80 rounds of the comparison of the readers, with 10,000 random texts each, had two differences at the end. Both are older forms without a
type parameter: `"a"(boxes) do box`, and a text directly behind `false`. The random programs of the comparisons of the binder, the
merges, the queries, the whole texts, the files and both servers have type parameters, types with braces and names for types now. The random comparisons found four faults that the
fixed tests did not have: the slot above, a text that could not be read again after a rename, a stop of the reader for `where {T, Any}`, and spaces and new lines in braces.

**What the checks before the land found,** on 2026-12-23, after the merge with the tuples, the calls that waited, the small merges and `keyword-calls`:

- **The limit in `#1<:Item` lost its start.** The compiler looks for the type of a keyword after `::`, and took the `:` of `<:` for it. So it read `tem` in place of `#1<:Item`, and an empty type in place of `#1<:T`,
  which stopped the compiler. The random comparison `texts` found it. A test now reads the types of each slot and makes the slot from them again.
- **The checker made a list of the types in braces two times** for each `Vector{T}`. The compile of the fixed old source cost 0.52 % more for this reason, and 0.24 % more after the correction.
- **The table of the parts of the compiler did not name the new file `TypeParameter.gl`,** so the command of the faults stopped. Only `FaultsTest` finds this, and the run on GitHub found it. A new file of the compiler needs
  its part in `test/run-faults.jl`.
- **Three faults of `main`** are not corrected here, because they have no type parameter. A line `function g end` that a text does not name can get the same place as a new thing, in 1 of 1,296 cases. A struct that a
  text of one group removes leaves its methods in other groups without an owner, and `show` writes `function ₀(x)`. And the printer does not break one form of a line of 100 letters and more.
- **The frame of a function keeps its alignment on a processor with AVX-512.** LLVM keeps a register of 64 bytes over a call there, and the function then has a frame pointer, so the list of the calls that waited has no
  count of its frame. The attribute `no-realign-stack` corrects it. It has nothing to do with type parameters: it comes from the plan of the small forms, and the owner said on 2026-12-23 that it lands with this part.

**The measures of part 1,** against `main` b650c912 on 2026-12-22:

| Row of the exact measures | Change | Bound of the owner for the land |
|---|---|---|
| `set --whole` with 10,000 functions | -0.8 % | |
| the first `load` of 10,000 functions | +1.4 % | +1.4 % |
| `load` of 10 commits | +0.1 % | +0.1 % |
| the compiler as a program: its size, its build, the compile of its own source | +2.6 % to +4.6 % | +2.0 % to +5.7 %, by the row |

- **The compiler has 52 functions more.** The compile of a fixed old source costs the same as before.
- **A definition without type parameters makes no list for them,** and one without a condition and without a `declares` makes no marks. Without these two rules, `set --whole` was 0.8 % worse.
- **The first `load` jumps by a step.** Its instructions stayed the same when the work for each definition got less. A profile shows as many large searches for free memory as on `main`, but one of them falls just before the
  server frees a large part of its memory, and not after it, so this search costs two times as much.

**The measures before the land,** against the records of `main` with `selection-limits` on 2026-12-23. That change made the compile of the compiler 36 % cheaper, so the same number of instructions is now a larger share:

| Row of the exact measures | Change | Bound of the owner |
|---|---|---|
| the compiler as a program: 8 rows about its size, its build and the compile of its own source | +2.4 % to +3.7 % | +3.1 % to +5.7 %, by the row |
| the instructions of a round of `CompilerRounds` | +2.6 % | +2.55 %, and the owner accepted 2.58 % on 2026-12-23 |
| the seed in git | +1.8 % | none, below 2 % |
| `load` of 10 commits | +0.6 %, of which 0.4 % was there before | +0.1 %; by the later rule, less than 2 % needs only a reason |
| the first `load` of 10,000 functions | +0.4 % | +1.4 % |
| `set --whole` with 10,000 functions | -0.6 % | |

- **The source of the compiler is 3.2 % larger,** with 53 functions more. The compile of a fixed old source costs 0.3 % more.
- **No single function gives the rest of the `load`.** The reader makes fewer calls for each definition than before, and a `load` differs by 0.1 % from run to run.

### The steps of part 2

Written on 2026-12-23, before the code. The owner said on that day to go on with the next parts. The points here are decisions of the assistant.

**The main idea: a type with braces and an exact code are made things.** A closure and a default constructor work this way today. The tree of `Box{Int}` is the tree of `Box` with `Int` in the place of `T`, and the
tree of an exact code is the tree of its method with the types in the place of the type parameters. So the layout, the description, the checker and the code for LLVM see only trees without type parameters, and
the questions keep an answer for each made thing.

| Name | Text | What it is |
|---|---|---|
| an exact type | `Box{Int}` | a made type with a layout and a number of its own |
| an open type | `Box`, `Box{<:Item}`, `Vector`, `Vector{<:Item}` | no layout; a value is one pointer |
| an exact code | `get_largest(Vector) where {Int}` | the slot of the method, and the type of each type parameter in the order of the definition; `_` stands for a type parameter without a type |
| an unknown type | `#T {Item}` | the type parameter `T` with its limit, only in the check of the method itself. The space before the brace says that only the compiler makes it. |

- [x] **Step 2.1: the types.** The tree of a type with braces, the rule of the subtypes with parts in braces, the types that two types join to and meet in, the layouts, `Box{Int}(3)`, `new{T}(…)`, and a name for a type. *Done when*
  random pairs of types have the same answer for `<:` as in stock Julia, and programs with exact types give the same results.
- [x] **Step 2.2: the methods.** A call finds the types of the type parameters, the selection compares methods with type parameters, and the call goes to the exact code. `Box(3)` makes a `Box{Int}`. Also methods with keywords, default
  values and closures. *Done when* random calls select the method that stock Julia selects, with the same types.
- [x] **Step 2.3: the two checks and the warning.** The check of the method itself has the unknown types, and an exact code with a fault stops at its place with the exception of Julia. *Done when* a warning compiles no caller.
- [x] **Step 2.4: a method of a type in braces,** `function Box{T}(value) where {T}`, from its text to its code.
- [x] **Step 2.5: the ends.** The limit of the types inside each other, the errors for two slots with one type in Julia, the random comparisons, the documents and the decision.

**The numbers for the last merge,** from the session "Giulia coordinator" on 2026-12-23. They change one time, at this merge, after one more question to that session: node kinds 55 and 56, `FAULT_NOT_YET` 34 as
the last kind, question kinds 44 and 45 with their place in `list_row_constants()` of `server/ComputedTables.gl`, and decision 174.

**What the last merge must check in the operations with open values,** from the session "Giulia operation functions" on 2026-12-23:

- An operation with an open value goes through `find_select_type!`. When a method with type parameters can take the values, the obstacle `NOT_IN_RUN_YET` must reach the operation too.
- The new check of `push!` and of `object[index] = value` reads the types of each possible method. It needs `get_method_types` in place of `get_slot_types`.
- Only a struct without type parameters gets the second default constructor `new Row(Any, Any)`.

**The merge of `6827aca3`,** on 2026-12-23, brought the open fields, the tuples with names, the call of a struct value and the print of values. Each rule below is a decision of the assistant.

- *An open field of a struct with type parameters.* The search for the type of the field takes the type that the struct shares with the type of the object, and puts an unknown type into each open part. So
  `value::T` of `box::Box` gives `Any`, `values::Vector{T}` gives `Vector`, and `both::Tuple{T,Int}` gives `Tuple{Any,Int}`. A field that holds its own struct, such as `next::Union{Nothing,Node{T}}`, has an end.
- *A write into an open field.* The run compares the type number of the value with the names in the description of the field. A field such as `items::Vector` needs more than this, so the check refuses a write
  into it with `NOT_IN_RUN_YET`. As in the base, the run converts no value: a value that does not fit stops the run, where Julia looks for a method of `convert`.
- *A tuple with names is a type in braces.* `@NamedTuple{a::T}` does not grow with `T`. A match compares the names, and then each part as it compares the parts in the braces of a struct. When a part is open, the
  type is `NamedTuple{:a,<:Tuple{Any}}`, because `@NamedTuple{a::Any}` is another type in Julia. The same rule makes `Vector{<:Tuple{Any,Int}}` of the field `rows::Vector{Tuple{T,Int}}`.
- *A part that cannot stand in a written tuple with names.* With `T = Tuple{Any,Int}`, the type `@NamedTuple{a::T}` is not in the language yet. This is a stop of the exact code, and no error of the method.
- *The call of a struct value.* A method `function (shape::Shape{T})(count::Int) where {T}` takes part as each other method with type parameters. The own check of a method says that a value such as `box::Box{T}`
  is no function, for each `T`.
- *A call of a value from code that does not know it.* `action(1)` with `action` of the type `Any` reaches the code `called f(Any)`. When a method with type parameters can take the values, this code stops the run
  with a message that names part 3. The check gives no error, because `call(f)` with `call(value::T) where {T}` works.
- *The exceptions of an exact code.* A read of a field that the value does not have throws the `FieldError` of Julia now, and the call of a value that is no function throws the `MethodError`. Only an array, a
  tuple and a tuple with names still stop the run at a missing field, as in the base.

- *The conditions and the declarations.* The reason of a broken one names the method with the types of its exact code: ``the caller broke `length(queue.values) > 0` of `take!(Queue{T}) with T = Label` ``. Both
  servers use the function `describe_run_method` for it. Stock Julia makes the text of a condition at its definition, so the package names the method without the types: `take!(Queue{T})`.

**A limit that this merge did not change:** the result type of a closure needs the check of the whole method around it. So `call(1, (value::Int) -> value)` with `call(value::T, action::S) where {T, S}` needs a written
result type of `call`, and the message says so. With `action` without a type parameter, the call gives `Any` and needs none.

**The checks of this merge,** on 2026-12-23: 22 test files of the types, the checker, the readers and the servers pass, and 8 rounds of `type-parameters` have no difference. The random types and methods of this
comparison have tuples with names now. `test/TypeParameterFormTest.jl` compares the reads and the writes of open fields, the tuples with names and the calls of values with stock Julia. The large rounds and the other
test files did not run yet. The check of the objects in stock Julia, which the base brought (`test/KeptObjects.jl`), reads the exact codes too: it makes the slot from the types that Julia gives to the type parameters. An
error of the check itself is a fault of the round now, and no result of the program. `compile_program` of the tests refuses a program with an error in an exact code.

**What the rounds found after the merge:** a call that left out a value was refused without a message, when the default value has no method for the exact type, as `added::Int = measure(texts[1])` for a
`Vector{Float64}`. `stops_by_own_error` asked about the slot `default count_all(Vector)`, which has no text of its own, and took its answer for an error of the method. It asks about the method now, and the run
stops with the `MethodError` of Julia. The random methods have tuples with names in the types of their arguments and results now. The generator knows that a field `x::T` of a value of the type `A1` has the type
`Any`, because each `P1{T}` can be below `A1`.

**The memory of the compiler,** measured on 2026-12-23 with the random programs of the base, where no method has a type parameter: a call with a value of an open type compares each pair of methods, and each
comparison made the signatures of both methods again. For 45 methods this took 5.1 MB in place of 2.8 MB. Each list of methods gives its signatures one time now (`list_compared_signatures`), and the call
takes 2.6 MB. A program takes 172 MB for all of its answers, and 163 MB in the base; it was 196 MB. *A known cost that stays:* a check that needs the result type of a function without an answer starts again
after this answer. So a method that calls ten exact codes is checked up to ten times the first time, as in the base for ten functions. A random program with 88 exact codes takes about 500 MB of memory and 0.15 s.
`test/QuestionComparison.jl` starts with a new memory when the old one has more than 1 GB, because the memory of a program in Julia only grows.

**Small rounds of all kinds of comparisons,** on 2026-12-23 with the seed 7300, found two faults of the compiler:

- *The file `numbers` left out the types in braces behind the name of a method.* So `Box(value::Int)` and `Box{Point}(value::Int)` had the same line up to the long number, and a load could not know which
  method is which. It refused the files, or gave a method the number of the other one. The line is `51{12}(Int) r4t8m2x6cv` now, and all other lines stay as they are (`append_short_types!`, `read_number_line`).
- *A field of a struct lost its place in the list of the fields,* when one edit changed the struct and a method of its name, such as `bind` of a type that both use. This fault is on `main` too, and needs no type
  parameter. Only the row of the table `contents` has the wrong order. A member that goes away keeps the order of the others now (`remove_in_order!`).

The model of `texts` took `C{A}` as the name of the method `C{A}(value)`; the name is `C`.

**The start of a clone with an old seed,** measured on 2026-12-23: `CloneTest` uses 17.9 % of the budget, over the 13 % of one file, until the branch has a seed of its own. The two new kinds of questions change
the number of the computed tables, so the second round of the start computes everything again: 222 G instructions in place of 37 G. With a seed of this branch, the start costs 242 G instructions and 226 G in the
base with its own seed, which is 7 % more for 6 % more functions. A seed of an older code is enough when its number of the computed tables is the same: a seed of the base with only the two constants of the new
kinds gives 280 G instructions. So the branch `struct-conditions`, which lands before this one and adds the kind 46, takes the kinds 44 and 45 into its list and makes the seed for both (session "Giulia coordinator",
2026-12-23). The order is `ASK_FRESH_RESULT`, `ASK_TYPE_NAMES`, `ASK_SIGNATURE`, `ASK_CHANGED_READS`, `LIST_GROUPS`. No other constant of the list changes in this branch.

**The order of the last lands,** from the session "Giulia coordinator" on 2026-12-23: open-operations, tests-cost, function-restrictions, struct-conditions with the seed, and then this branch. The last merge is the
commit of struct-conditions; the one of function-restrictions can come before it. At the last merge, `CheckedProgramTest` and `FaultsTest` go into `FILES_ONLY_ON_GITHUB` of `test/TestFiles.jl`, each one with a row
in the testing guide, "The files that only GitHub runs". The owner decided it for this branch in [the plan of the short tests](../done/the-tests-stay-short-and-github-does-the-heavy-work.md). They need about 6 % of
the budget.

**The seeds of `KeptAnswerTest`** are 3041 and 3053. With the random methods of this branch, the two rounds of the base (3031 and 3036) had only 6 functions that keep their set. Both compilers give the same count for
the same 96 programs, so this is chance: the 50 programs of one round are nearly the same. After the last merge the counts are others again, and another pair of seeds can be necessary.

**The documents at the last merge,** from the session "Giulia coordinator" on 2026-12-23: `README.md` is the one of `main`, without the line of this branch. The state of the plan stands only in
`documentation/requirement/delivery-roadmap.md`. The section "The language" of `documentation/guide/agent-guide.md` says that there are no type parameters; one or two sentences there say what works. `KeptAnswerTest`
adds the counts of two rounds, so it needs no search for a count.

**The merge of `cc5f6f25`,** on 2026-12-23, brought the operations with open values, the set of restrictions of a function, the tasks and the faster tests. Each rule below is a decision of the assistant.

- *An operation in an exact code.* `total + values[index]` with `T = Any` selects its method when the program runs, as in a method without type parameters. When a method with type parameters can take the values, such
  as `+(box::Box{T}, other::T)`, the check refuses the operation, and the code of an operation as a value, such as `copy` in `action(1)`, stops the run with the message about part 3.
- *The own check of a method leaves an open value to the exact codes.* `items[place]` with `items::Vector{T}` and `place::Any` is a call that only the exact code can check, so it has no error there (`has_open_value`).
- *A value of an open type in a narrower place.* The run changes it as `convert` of Julia does: `Box{T}(other)`, `values[1] = other` and a result `::T` with `other::Any`. The run can not test a type such as `Vector`
  or `Vector{<:Item}`, so the check refuses such a place (`check_run_change!`) until part 3.
- *The second default constructor,* with `Any` for each field, exists for `Box{Int}` too, because `Box{Int}(value)` of Julia changes its value. `Box(value)` has none, as in Julia. This is other than the note of the
  session "Giulia operation functions" above; the calls of stock Julia in `test/TypeParameterFormTest.jl` show it.
- *A method that Julia finds ambiguous for an array.* The check reads the limits of the type parameters: `push!(items::T, label::Label) where {T}` takes other values than arrays, and `getindex(items::Vector{T},
  place::Label) where {T}` does not (`find_limit_types`).
- *The words of a function count for its exact codes,* also in a default value that leaves a type parameter without a type. An error of an exact code names the method, as `measure(Vector)`, and the servers put the
  types before it.
- *Why the run can not select a method* is a part of the answer `ASK_SELECTION` for `select f(T)`. So a new method checks its callers again only when it changes this answer, as in the base.

**The checks of this merge,** on 2026-12-23: 66 of 70 test files pass. `CloneTest` is over its limit without a new seed (18.9 %), `KeptAnswerTest` needs more than 3,700 MB in its old form, one count of the random
round of `MergeTest` is too small by chance, and `HolderTest` gave another memory for a holder in this run. `GitBranchTest` did not run. The new calls in `test/TypeParameterFormTest.jl` agree with stock Julia.

**The memory of a holder in `HolderTest`** goes up with each edit by code and falls after 128 MB of new values. The test read it one time, after the fifth edit, and with this branch the fall comes one edit earlier. The
test now reads it after each of ten edits: it stays under 180 MB, and it falls under 50 MB again.

**The merge of `510e8466`** (print-parts, holder-table, short-forms and `main`), on 2026-12-23, brought `==(x)` with one value, `!test` for a function, and a print that takes the parts of its texts. New calls with type
parameters showed four faults that came before this merge. Each rule below is a decision of the assistant.

- *A name with a `(` is a slot only when the `(` stands outside of braces* (`find_slot_byte`). `Held{Closure {1, run(String)}}(test)` counted as the call of a slot, and the run stopped with the text "there is no type -".
- *The stored layout of a struct leaves out the type of LLVM when a field names a closure* (`lacks_closures`). The variables of a closure come from the check of the method around it, and this check can make a value of
  the struct, so the answer about the struct must not wait for them. `ask_layout` adds them for each other method, and `get_layout!` adds them from the closures of the checker, as for a tuple. Before, the compiler
  stopped with "the index 0 is outside".
- *The rule for an element without a value reads the layouts of the checker.* A method that reads its own closure from an array, such as `test = [x -> x < limit][1]` and then `test(2)`, had no code and no error.
  This fault is on `main` too. `run_arrays` in `test/ClosureTest.jl` tests it.
- *The own check knows no result of an operation on a value such as `Box{T}` or a closure* (`has_hidden_value`), because a method of the program can take it. `!inner` counted as a `Bool`.

The checks of this merge, on 2026-12-23: 67 of 69 test files pass (43,257 checks). `MergeTest` has the count that is too small by chance, and `DocumentationTest` had a wrong link in this plan. `CloneTest` and
`KeptAnswerTest` wait for the seed.

**The merge of `73cb804b`** (struct-conditions with the seed, short-forms, print-parts, the restrictions of a function and `main`), on 2026-12-23, brought `maintains(List, list -> list.count <= length(list.items))`: the
condition that each value of a struct keeps. Each rule below is a decision of the assistant.

- *A struct with type parameters has no `maintains` in part 2.* Both `maintains(Pile, …)` and `maintains(Pile{Int}, …)` get the error "a `maintains` of a struct with type parameters is not in the language yet". The
  condition of one type needs the names of the things, the facts and the open uses, and the condition of all types needs general code. So step 3.4 adds both.
- *A use of a field on an open value looks at the conditions of the structs without type parameters only* (`list_condition_structs`). A struct with type parameters is an open type itself, so the question about its
  field asked itself again and never ended.
- *The own check of a method with type parameters looks for no step that can break a condition.* Each exact code finds its steps, with the types of the call.
- *The fault of a condition names the method as the servers do* (`describe_run_method`): `add_with!(List)` for a call with keywords.

- *The checker finds an inner method in the text of a tree* (`has_call_of_new`) and makes no tree. It looks for one at each call of a struct with type parameters. Before, the trees were 64 % of the memory that one
  random program of 40 KB needs: 492 MB, and now 182 MB. `QuestionTest` went over its limit of memory with this program.

The checks of this merge, on 2026-12-23: 69 of 71 test files pass (42,575 checks), `KeptAnswerTest` in its new form too. `QuestionTest` passes after the correction above, and the small round of `MergeTest` has another
number, because its counts were too small by chance. For four programs without type parameters, the compiler of this branch needs as much memory as `73cb804b`: 93 and 89 MB for the largest one. The start of the
server of a clone costs 9.3 % of the budget with the seed of `73cb804b`. But all of `CloneTest` costs 13.5 %, and its limit is 13 % (`73cb804b` alone: 10.7 %). With a seed of this branch, the start costs 8.0 %. So this branch
makes one seed of its own, after its last merge and before its exact run.

**Two faults that the rounds of `language` found after this merge,** both corrected and with a test:

- *`P1{Symbol}(value, 2)` with `value::Any` stopped with "none of them accepts fewer types".* The call had two default constructors, `P1{Symbol}(Symbol, Int)` and `P1{Symbol}(Any, Any)`, and both have the signature of the one
  that Julia has. Now only the second one takes part when a value has an open type (`find_possible_methods`).
- *The check of the kept objects counted the arguments of a method of a struct value without the called value.* The compiler was right. `main` has no check of such a method, because the check does not find its slot there.

Eight rounds of `language` then had no difference.

**A known point, not repaired** (seen on 2026-12-24, also on `main` and for a struct without type parameters): when another definition stands between a struct and its method in the order of a group, `load`, or the whole
text put back, gives these definitions other places in the order. The text stays equal, so this is not urgent.

**The merge of `d0061adb`** (the repair of the conditions and the setting `tests` of a branch), on 2026-12-23, brought the callers of the condition of a struct. `show` and `uses` find the steps of each exact code of a method
(`steps` of `CodeCalls` and `DefinitionCalls`). The 18 test files that the merge reaches pass (11,352 checks).

**The merge of `a604cfa3`** (`steady-random`: the random numbers of Julia, and a clock of its own for each test), on 2026-12-23, had conflicts only in two lists of files. 24 test files pass (15,510 checks). A round of
`queries` then found a rule of the comparison that was too strict, and `main` has the same rule: a function with one method finds each use of its name, also a call that selects its method in the run. The comparison
knows this now, and 56 rounds have no difference.

**A fault that the work on part 3 found,** on 2026-12-23: a call with a tuple such as `(value, 1)`, where only the run knows the type of `value`, gave a type parameter the type `Tuple{Any,Int}`. In Julia it is the
type of the tuple, such as `Tuple{Int,Int}`. So `T[]` made another array, and `is_pair((value, 1), (1, 1))` selected another method for `is_pair(value::T, other::T)`, both without a message. Such a call is now "not in
the language yet" when something beside the place itself names the type parameter: another place, a limit, the result or the body. A method such as `show(value::T) where {T}`, whose body does not name `T`, still
takes the tuple. This is a decision of the assistant.

**A fault that the random values of part 3 found,** on 2026-12-23: a call by a name for a type of the language, such as `Numbers()` for `const Numbers = Vector{Int}`, stopped the compiler, because the reader knows the
forms of such a call only by the written name. The checker now refuses each such call with a message. *Decisions of the assistant:* `Bin{String}` is `Slot{Int,String}` for `const Bin = Slot{Int}`, as in Julia, and
`Low{Int}` for `const Low = Slot{<:Item}` is an error, because the language then needs a rule for the limit.

**The faults that the random rounds before the land found,** in the night to 2026-12-24. Each one is corrected, and each repair of the compiler or the server has a test that failed before it:

- **A wrong set of a function did not block its methods with type parameters.** With an error in the line `keeps(f, SET)`, an exact code of `f` counted as right, and the servers disagreed about it.
  `write_general_function` gives such a method the error of the line as its obstacle.
- **After a load, a field in a method of a type in braces did not find its struct,** as in `Box{Int}(place::Place)`. So a rename of the field left the use in the method with the old name.
- **The place of the error "calls itself" depended on the questions asked before,** when the run can not select the method of the call that closes the circle. The place is now always this call.
- **A gap of `main`: a holder did not see an answer that another branch stored,** and computed it again. A holder now reads the records of a question again in a later turn. The cost is inside the noise of the
  measures: 0.53 % for the largest row, which varies by 3 % in one run.
- **A fault of the helper of the random merges:** it took two methods of a type in braces for the same one.
- **After a call that never comes back, the check of a function used a number of the check before.** The checker puts a stop after such a call and checks the tree again. A name in a `provides` could then have
  the number of a variable that the second check does not know, and the compiler stopped with "the index 3 is outside". Each check of a value now starts without this number (`find_value_type!`).
- **A test of a value that the own check does not know gave the value the tested type.** With `pair = (b = value, c = 3)` and `value::T`, the branch of `pair isa Tuple{NamedTuple,Int}` never runs, and a call
  in it that fits no method was an error. A hidden type now stays hidden behind a test (`set_tested_type!`), so the own check reports no error there that is not sure. The check of an exact code finds each real one.
- **A gap of `main`: `show` left out a caller,** when each caller of a method has an error before its call and the call goes to a slot that the compiler makes, as `default add_size(Int)` or
  `count_items(Vector) where {Int}`. No question leads from the method to such a slot, so the answers about the callers name it now (`list_code_slots`).
- **A gap of `main`: a new check lost the answers about some slots that the compiler makes.** With another compiler or other settings, the server checks a program again. It listed the questions for the store before
  it asked for the answers about the made slots, so an answer that the store confirmed there got no row. A warning about an exact code that only a function with an error calls was then missing. The list comes now
  after these answers (`answer_all_made_slots!`).
- **A gap of `main`: `collect` deleted code that the server in Julia keeps:** that of the default values, the exact codes and the selections that only a function with an error calls. Such a function has no code, so
  its slots come now from the answer about it (`add_made_slots!`). The code stays for the edit that repairs the function.
- **A fault of the merge on `main`,** which the random programs of this branch reached first: one side deleted a struct, the other side wrote a method of it, and an open name in the struct got its thing. The merge
  deleted the struct and kept the method. The branch `small-merge-proof` has the repair and its test.
- **Five faults of the helpers of the tests:** the random signatures of the slots made a limit that the reader refuses, the check of the objects did not read a tuple type that Julia writes with `Vararg{Int, 5}`,
  the comparison of the executables did not order the types of a union with braces, and the comparison of the selections wrote `Tuple{}` as `Tuple` and knew no winner for a call with an open `NamedTuple`.
- **The helpers of two more comparisons did not know a struct or a code with type parameters:** `binder` did not find the definition of an exact code, and the model of `instances` had no print for a struct with
  type parameters below `AbstractString`.

**The faults of the stops that the tests after the land found,** on 2026-12-24, on the branch `stops-in-exact-codes`. A session that searches for faults found the first three, and two probes with
many small programs found the others:

- **A stop in a value of a `with` lost the edit.** The pair `DEPTH => value` became the stop, and the check then wrote the slot of the scoped value into the kind of this stop. The values of a pair are now parts of the
  call around it (`list_strict_parts` of `Stop.gl`), as those of a keyword are.
- **A stop behind an `end` lost the edit** when the object of the index has no name, as in `[1, 2, 3][end - length(value)]`. The stop took the place of the index, and the code of `end` did not find the object. The stop
  now keeps the object for the `end`, as the index does. The same fault came when the object itself has no last index, such as a struct or `nothing`. The stop now stands at the `end`, where Julia throws.
- **`T(1)` with an array type for `T` made an array with one element.** The node of `Vector{Int}(undef, count)` keeps only the count, so both calls looked the same. The call is now a `MethodError`, as in Julia. `T()`
  and `T([1])` with an array type stop the run with a message about what to write.
- **`setfield!(slot, :value, value)` with a stop in the last value** was an error of the check, because the name of the field counted as a value.
- **`T()` with a number, a character, an array or an address for `T`** stopped the compiler. It is a `MethodError` for a number and a character.
- **A default value that has no method for the type of the call was an error of each exact code of the method,** also for a call that gives the value itself, as `f(:a, 2)` for `f(x::T, y::Int = length(x)) where {T}`. The
  code that computes the default value has a check of its own, so an exact code does not check it again.
- **Six stops say now that Julia throws a `MethodError`:** a value of a `with` and an element of `Int[value]` that has no change to the type of the place, a call of a value that is no function in `with` and in
  `disable_sigint`, and a call of a type of the language with a wrong count of values.

A table of about 135 forms in `test/TypeParameterFormTest.jl` puts a stop into each form of the language and compares with stock Julia. It fails when a new kind of node or a new function of the language has no form
in it, so each new form gets its test.

**Seven faults after the merge with the tuples,** on 2026-12-24, on the branch `exact-codes-land`. `KeptAnswerTest`, the matrix of operations and types, the new forms in the two tables, and the tests of
`CheckerTest.gl` found them:

- **An index whose object has an error of its own stopped the compiler,** such as `T(other)[1]`. The object has no type then, so the search for its last index gives no answer (`lacks_methods`).
- **An assignment to an element of a value that is no array** gave the text of `convert`, or a message that no `catch` takes. It is now a `MethodError` of `setindex!`, as in Julia, also for a text, a tuple and a
  number (`has_no_element_change`).
- **`[1, 2][end] = "a"` stopped the compiler.** The `end` asks for the object of the index, and the stop of an assignment did not keep it. Julia computes such an object before the new element, and each other one
  after it. `list_strict_parts` has both orders now, so the calls before a stop are those of Julia.
- **`a < b` and `a <= b` name `isless`** in the text of the error, as in Julia. Before, only `a > b` and `a >= b` did.
- **`round(value, other)` without a type as its first value** lost this value in the text of the error.
- **The `return` of a stop behind a call without a value stopped the compiler,** as in `return push!(nothing, 1)[1]`. The facts of the method read the slot in the stop as a type.
- **An argument whose type is not in the language, such as `x::Type{Int}`,** blocked no caller any more, because an exact code with an error answers for itself. But this error is one of the definition in each of its
  codes, so `find_blocking_method` gives the definition for it (`names_unchecked_argument`).

**A known value beside an open one,** on 2026-12-24, on the branch `exact-codes-land`. The fault is on `main`. For `f(rows::Vector, other::Int)`, the call `f([1, 2], other)` threw a `MethodError` when only the run knows
the type of `other`. A place of a method accepts a list of type numbers in the run, and this list has no number for a type that leaves a part open, such as `Vector` or `Box{<:Real}`. But the compiler knows the type of
the known value, so the types of the call now decide each place where all the values fit (`compute_methods_block`). The run compares numbers only for the other places. One rule replaces the one for tuples alone. A table of
about 900 calls with 27 types of a parameter compares it with stock Julia, and the random programs with type parameters have such calls too (`make_known_calls`).

**A type parameter with two places in one limit,** on 2026-12-24, on the branch `exact-codes-land`. The fault is on `main`. `f(rows::Vector{<:Tuple{T,T}}) where {T}` accepted a `Vector{Tuple{Int,String}}`, and stock
Julia has no method for this call. The slot of the method already lost the fact: it was `f(Vector{<:Tuple{Any,Any}})`. A table with 29 heads and about 80 calls shows the rule of Julia:

- The places of `T` as the type of a value, a part of a tuple or a member of a union form groups. The arguments are one group. Each limit is a group of its own: a limit in braces, and that of another type parameter.
- `T` must be one exact type when one group has two places of it or more, and `T` stands nowhere in braces. `Vararg{T}` counts as two, and a union counts as its member with the most places.
- Two groups do not add up. `f(a::T, b::Vector{<:Tuple{T}})` takes `f(1, [("a",)])`, with a union for `T`.

The slot of the method, the match of a call and the comparison of two methods now use this one rule (`count_group_uses`, `fit_limit!`). The random methods and the random pairs of equal methods have such types too. The
general code of part 3 needs the same rule in the run.

**A question beside a type that does not exist,** on 2026-12-24, on the branch `exact-codes-land`. The fault is on `main`. An edit deletes the struct `Circle`, a method `area(circle::Circle)` stays, and a function has
`hasmethod(area, Tuple{typeof(value)})`. Then each test of the branch stopped with "the machine code has no function", also a test without the question. The block `has area(Any)` needs the number of `Circle`, which no
code gives. The method now blocks the function that asks, as it blocks a function that calls it (`find_question_obstacle`). One function names the types whose numbers the block needs, for the check and for the block
(`list_numbered_types`). An error in the body of a method blocks no question. The errors behind the print functions (`LanguageError.gl`) are another case: they are errors of the caller, and this one has its error
at the method.

**A call that leaves a type parameter without a type,** on 2026-12-24, on the branch `union-without-a-type`. The fault is on `main` since part 2. For `pick(value::Union{Nothing,T}) where {T}`, the call `pick(nothing)` was
refused with "there is no type T", and stock Julia runs the method. The exact code kept `T` in the type of its argument. The type of the argument is now the one without the parts that no value of the call has
(`put_argument_types`, `remove_lost_parts`), as stock Julia shows it in about 50 calls:

- A member of a union that names `T` goes away: `Union{Nothing,T}` is `Nothing`, and `Vector{Union{Nothing,T}}` is `Vector{Nothing}`.
- A part of a tuple that repeats goes away: `Tuple{Int,Vararg{T}}` is `Tuple{Int}`.
- A use of `T` in the body stays an error at its place, because Julia throws an `UndefVarError` there.

`take(value::Union{Nothing,T}, count::Int = 3) where {T}` with the call `take(1)` is still refused, because its short form passes on a value of the type `Union{Nothing,Int}`. Part 3 gives it.

**The limit of a struct in the order of two methods,** on 2026-12-24, on the branch `union-without-a-type`. The session of the tuples found the fault, which is on `main`. Julia compares two methods by the types as
they are written. `Box` has the limit of its struct, and a limit in the text stands in its place, also when no value is in only one of the two. The compiler put the limit of the struct into no type, so it saw `Box` as
`Box{<:Any}`. The comparison now writes the limits of the structs into the types of both methods (`write_struct_limits`). For `struct Box{T<:Union{Int,String}}` and `struct Item{T<:Real}`:

| Methods | Stock Julia | The compiler before | The compiler now |
|---|---|---|---|
| `take(::Item{<:Number})` and `take(::Item)` | the second method | the first method | the second method |
| `take(::Item{T}) where {T<:Number}` and `take(::Item)` | the second method | the first method | the second method |
| `take(::Item{<:Integer})` and `take(::Item)` | the first method | the first method | the first method |
| `take(::Box{<:Union{Int,Float64}})` and `take(::Box)` | a `MethodError`, because no method wins | the first method | an error of the call |
| `take(::Box{<:Real})` and `take(::Box)` | the second method, by a rule for two types where none is below the other | the first method | an error of the call |

The last row is the rule of the language: when no method accepts fewer types, the call has an error. A limit that names another open type parameter of the same struct stays away, as in
`struct Chain{K,V<:Vector{K}}` for `Chain`. `Item{T} where {T}` and `Item` are one slot in the language, and two methods in Julia.

**The limit of a type parameter in the order of two methods,** on 2026-12-24, on the same branch. The table of the point above found it, and it is on `main`. For `f(x::T, y::Int) where {T<:Vector}` beside
`f(x::Vector{S}, y::Integer) where {S}`, the call `f([1], 2)` had the error that none of the two accepts fewer types, and stock Julia runs the first one. The value for `T` has one exact type below `Vector`, so it fits
`Vector{S}`. The comparison now gives each open part of such a limit an unknown type of its own (`close_unknown_limit!`). A limit in braces and a part that repeats are not the type of one value, so they stay open there.
Two tables with 61 and 38 heads of methods compare each pair with `<:` of stock Julia (`compare_method_orders`).

**Two methods that take the same calls, and Julia has two of them,** found on 2026-12-24 by the same tables. It is fault 26 of the coordinator, on `main`, and the branch `general-codes` repairs it:

| Methods | Stock Julia | The compiler before | The compiler now |
|---|---|---|---|
| `f(::T, ::T) where {T<:Box}` and `f(::Box{S}, ::Box{S}) where {S}` | the first one, also when it is the first definition | the second one | no winner |
| `f(::T, ::T) where {T<:Union{Box,Int}}` and `f(::Box{S}, ::Box{S}) where {S}` | a `MethodError`, because no method wins | the second one | no winner |
| `f(::T, ::T) where {T}` and `f(::Box{S}, ::Box{S}) where {S}` | the second one | the second one | the second one |

For Julia, a `Box{S}` with a free `S` is no exact type, so the second method is not below the first one. The compiler took the unknown type of `S` for an exact one. Now a type parameter with two places takes such a type only
when its limit is no union and accepts more types than `Box` (`is_below_open_limit`). Without a winner, a call with exact types has an error, and an open call ends the run with the text that Julia can prefer one of the two. No
program gets the wrong method. The text of such an end names the two methods whose names come first, and not those with the first numbers of the slots (`is_named_before`). The winner of the first line belongs to the later step with the order of Julia for unions. Shown by "the method that wins in the compiler wins in Julia" of `TypeParameterTest`, which
compares the methods with a winner here with `Base.morespecific`. Before the repair, 5 of 1,324 were wrong.

**An error that is missing,** which another session found on 2026-12-24: for `struct Money{T} <: Number`, Julia finds the calls `Money('a')` and `Money{Char}('a')` ambiguous, because it has a method of its own that makes a
number from a character. The language has this check for a struct without type parameters (`check_single_value!`), and not for one with them.

**A `MethodError` only where Julia has no method,** on 2026-12-24, on the branch `stops-as-julia`. An exact code threw a `MethodError`, which a `catch` takes, where stock Julia gives a value or throws another exception.
`has_no_method` of `Stop.gl` looked only whether a type is one of the program. A matrix of about 190 operations and 30 types, with 43,420 calls, compared each such stop with stock Julia. It found these cases, and now no other:

- **A type of the program below `Number`, `AbstractString`, `AbstractChar`, `IO` or `Function`** has the methods of Julia for this supertype: `length(Money(1))` is 1, `Money(1) + 1` throws an `ErrorException`, and
  `push!(Money[], 1)` calls the constructor (`has_methods_above`). For the change of a type, such a type is in the group of the numbers or of the texts (`get_conversion_group`).
- **Operations that take all values:** `fetch(x)`, `f ∘ g`, `x |> f` and `<(x)`. Two symbols have an order, and a change to `Nothing` throws an `ErrorException`.
- **An own method of a function of the language,** such as `Base.length`, whose value does not fit the place: `true && length(row)`.
- **A value of an `invoke` that has not the written type:** Julia throws a `TypeError`.

Each of these places is a stop now that no `catch` takes, as for each other thing that Julia has and the language does not have yet. The price: for a type below one of the five supertypes, the code stops also where Julia
does throw a `MethodError`, as for `Money(1) + Compute(1)`. A type without such a supertype keeps its `MethodError`. `Int("a")` is a `MethodError` now too.

**A method in a circle with its own exact code,** on 2026-12-24, on the branch `circle-of-exact-codes`. For `g(x::P) where {P}` with only `return g(nothing)`, the edit had no error and one blocked function, and before the
repair of the walk to an error the server never answered. The check of `g(Any)` asked what blocks `g(Any) where {Nothing}`, and this question asked for the check of `g(Any)` again, so the method blocked itself. An exact code
answers for itself now (`find_blocking_method`), and a method that an exact code blocks does not hide the error of this code (`write_blocked_code`). The error is `with P = Nothing: g(Any) calls itself and has no written result
type`. The same repair names the real reason when the exact code is blocked by the error of another function.

**The obstacle of an exact code that did not depend only on the program,** on 2026-12-24 (fault 49), on the branch `blocked-exact-codes`. When the method has an error, the answer about the
function of the exact code names the method and does not ask for the body of the exact code. `find_blocking_method` asked for this body also outside of the questions. So the obstacle was the
method, or none when an earlier question had asked for the body. Both servers take the obstacle from the answer about the function first now (`find_answered_obstacle`). *Rejected:* a question
for the body in each case, because it costs a check of a code that no call can run.

**The circle of two methods that hid its error,** on 2026-12-24 (fault 53), on the same branch. In `f(x::T)` with `a = f(x)` and `return s(1)`, and `s(x::Int)` with `return f(Box(1))`, the exact
code `f(Any) where {Box{Int}}` calls itself and has the error. `s(Int)` is blocked by this code, and `f(Any)` by `s(Int)`. The rule of `write_blocked_code` said that a method that is not valid
blocks its exact codes. So the exact code named `f(Any)`, and nobody had an error. A method without an error of its own blocks only an exact code with a valid body now. The error stands at the
call `f(x)`, and `s(Int)` is blocked by the exact code. After the repair of this call, the circle through `s` has its error. *Checked:* 5,100 random programs with up to four functions in
circles. Each blocked function leads to a message, and each order of the edits gives the same checks. The package also got a check for an exact code that only an obstacle names, because the walk
to the error stopped with a fault there.

**The circle through a call that selects its method when the program runs,** on 2026-12-24 (fault 50), on the branch `obstacle-of-a-selection`. `g(x::Any)` returns `h(1)`, and `h(x::T)` calls `g(y)`
with a value `y` of the type `Any` and returns `h(Box(x))`. The compiler closes the circle with an answer for each function of it. In that answer, the obstacle of the call `g(y)` was the slot
`select g(Any)`, as while a method waits for an answer. But no later check replaced it. This slot has no definition and no answer about a function, so `set` in the new server ended with a fault.
The obstacle is a method now, first one of the circle (`find_select_obstacle`).

**An exact code with deep types after an edit,** on 2026-12-24, on the same branch. `h(x::T)` returns `h(Box(x))`, so the check stops at a type above the limit of the depth. When an edit takes the
type parameter away, the question about the result type of this exact code has no reader, but the server computes its answer again. The text of the error named the type parameter, and `set` ended
with a fault. The slot has no function then (`compute_deep_result_type`), as each other exact code of a method that changed so. The fault is on `main` since part 2. *Checked:* 3,714 random
programs with circles, one after the other in one server, without a fault and without a blocked function that has no message.

**The checks before the land,** on 2026-12-24. The short number of each kind passes with the seeds from 1000, which GitHub runs, and the kinds also passed with seeds from 8500 or 8600. All 75 test files pass, with 44,029
checks. The local files cost 145 % of the budget on the busy machine of that night. Six of the largest files, measured one after the other on a quieter machine, cost less than on `main`, but `SelfCompileTest` costs 5.4 %
in place of 4.3 %. The new test files cost about 7 %.

**The default value of a keyword that does not fit an exact code,** on 2026-12-24 (fault 56), on the branch `default-of-a-keyword`. In `scale(x::T; factor::Int = x)`, the call `scale(Box(1))` gives a box
for a number. An exact code has no error of types, so the check said nothing. But the code of the keywords passed the box to the code with the body, which takes a number. The result was code that
LLVM refuses, or a run that crashed or gave a wrong value, as for `y::Vector{T} = [1]`. For the refused code, the edit had no error, and only the blocked test had the message of LLVM. The code of the keywords tests each default value of an exact code
now. Stock Julia computes all default values first, and then its hidden method with the body does not take them. So the exception is a `MethodError`, and not the `TypeError` for a wrong value that the
call gives. The machine code has no such test when the value always fits. When the value never fits, each definition that leads to the call gets the warning `the keyword factor needs Int, x gives Box,
so the run stops there`. A general code has the same test, so its `MethodError` can be caught too. *Rejected:* an error in the check, because the types of an exact code give no error at any other place. *Checked:* random methods with default values of arguments and keywords,
beside stock Julia. In 1,440 programs, 4,959 calls do the same, or end in both. *Open:* a call with keywords that leaves out an argument whose default value does not fit still ends without an
exception, with the text `there is no …`.

**A closure as the value of a keyword, when the call leaves out a default value,** on 2026-12-24 (fault 60), on the branch `closure-keywords`. For `f(a::Int, b::Int = 1; c = 2)`, the call
`f(4; c = x -> x + 9)` in `run()` had the error `run() calls itself through f(Int)`. No method calls `run()`: the slot `default f(Int; c::Closure {1, run()})` needs the layout of the closure, which is a
part of the check of `run()`, and `run()` waits for the result type of the slot. A written result type did not help. The slot has the type `Function` for a closure and `Any` for a value that holds one
now, and each other value keeps its type. The source of the editor has 13 such calls, one of them of an inner constructor. *Rejected:* the written type of the keyword for each value. It costs 188
instructions in place of 33 for a number when a second method with `c::Int` takes the call, and a wrong type there is then no error of the edit. *Checked:* 26 forms of the call beside stock Julia. The ten
forms of a call that had no error before need the same instructions and the same memory as before.

**A keyword that only the method with all values has,** on 2026-12-25 (fault 67), on the branch `keyword-of-another-method`. For `f(a::Int, b = 1)` and `f(a::Int, b::Int; scale::Int = 3)`, the call
`f(1; scale = 4)` gave the value of the second method. Stock Julia throws a `MethodError`, because a definition without a keyword takes no call with one. With an open value, such a call could also block a
test without a message: one method that could fit had an error and no code, and the method of default values had none, because its second call could select a method with the keyword. The method of default
values of a definition without a keyword gives the error `f(Int) has no keyword scale` now. A definition with another keyword keeps the rule of the second call, as in stock Julia. *Checked:* 29 forms of the
call beside stock Julia.

**The memory of the kinds:** `harmless` needs 6,275 MB in a process with four rounds from the seed 1000, and 5,672 MB with `main`. So its number in `MEMORY_OF_KINDS` is 6.5 now. `questions` needs up to 4,541 MB with 75
edits for each round, which is not more than with `main` (5,307 MB with other seeds). `reports` needs 5,677 MB, `instances` 4,281 MB, `builds` 3,837 MB and `executables` 3,770 MB.

**A union with a type parameter can not be a limit,** as `S<:Union{Nothing,T}` or `Vector{<:Union{Nothing,T}}`. The round 8011 of `type-parameters` found that stock Julia 1.14.0-beta2.37 contradicts itself there
for a type that leaves its braces open, such as `Vector`:

| A call of a method with `S<:Union{Nothing,T}` for a type `Vector{Vector}` | Julia | The compiler before |
|---|---|---|
| `f(::Vector{S}) where {T, S<:Union{Nothing,T}}`: no argument says what `T` is | no method | the method |
| `f(::Vector{T}, ::Vector{S})`, where `T` is `Any` | the method | no method |
| `f(::Vector{T}, ::Vector{S})`, where `T` is `Vector` | no method | no method |

An accepted program must give the result of Julia, so the reader refuses such a limit, and its message names the form to write. `Vector{Union{Nothing,T}}`, `S<:T` and `S<:Union{Nothing,Vector{T}}` stay, and about 1,000
calls of 15 forms have no other difference. The source of the editor has no limit of the refused form. This is a decision of the assistant. *The other way,* which only the owner can choose: accept the difference by name.
*Rejected:* the exact rule of Julia. The slot of such a method then needs a form of its own, and the general code of part 3 the same rule again.

**The form of `KeptAnswerTest`** is that of `struct-conditions`: eight rounds of 10 edits, numbers 7501 to 7508, and a round starts with a program. A call that selects its method takes `reads_only` from the set of its function there, so the run does not check the condition of a struct after it.

**What step 2.1 decided:**

- **The name of a type is above it in its description:** the list of `Box{Int}` is `Box`, `AbstractBox{Int}`, `AbstractBox`. So `value isa Box` and a call of `f(box::Box)` work in the run today. Only a type
  with a limit in its braces, and the name `Vector`, wait for part 3, and the checker says so at the test or at the call.
- **A subtype question about an open type fills its open parts with unknown types.** `Box{<:Item}` is below another type when `Box{#1 {Item}}` is.
- **A definition with type parameters is checked one time with unknown types.** An error that one type alone brings stands where the program names this type: `Row{Int} has no value: T of Bag takes only a type
  below Item, and not Int`.
- **The compiler knows the names for types of a program,** as an input `ASK_TYPE_NAMES`. The tree of each definition has the meaning in the place of the name, so no later step sees `Cell`. The slot of
  a method keeps the name, as its text has it, and the selection reads its meaning. Rejected: a look at each name when the checker meets it. Then each reader of a tree needs the same step.
- **A union with a member below another one,** as `Union{Label,Item}`, is another type than `Item` inside of braces. Julia makes one type of the two. Step 2.5 looks at it again.

**What step 2.2 decided:**

- **The slot of an exact code ends with its types:** `f(Vector) where {Int}`, and so also `default f(Vector) where {Int}` for a call that leaves out a value, `f(Vector; k::Int) where {Int}` for a call with a
  keyword, and `Closure {1, f(Vector) where {Int}}(Any)` for a closure in the method. The text has the form that the `MethodError` of Julia has, and only one function reads it.
- **The question `ASK_SIGNATURE` gives the types of the arguments of a method and its type parameters with their limits.** A selection reads it for each method that can take the call. So an edit of the body of a
  method checks no caller again.
- **The match of a call follows Julia.** An argument gives a type parameter its type; two arguments of one `T` need equal types; a union in braces and a limit that names another type parameter work as in
  Julia. A type parameter that no argument names has no type, and a use of it is an error in the method.
- **One difference to Julia is known.** For some pairs of methods where neither accepts fewer types, Julia still finds a winner, and Giulia gives the error for two equal methods. The message names both methods.
- **`Box(3)` uses the match too.** The fields of the struct give the types of its type parameters, and the call goes to the default constructor of `Box{Int}`.
- **`Box{Float64}(3)` converts the number,** as Julia does. Each other conversion of a number to the type of a field is not in the language yet.
- **Two results without a common type give `Any`** in a method with type parameters, as they do in a closure. Each exact code has its own result type.
- **`T === Int` and `typeof(x) === Int` have their answer in the exact code,** so the branch that does not run has no check.
- **The value of a keyword gives no type parameter its type yet.** In Julia it does. The message says: name `T` in the type of an argument before the `;`.
- **A caller of a definition is a definition whose text calls it.** An exact code is no caller, because no agent can edit it.

**What step 2.3 decided:**

- **The own check of a method uses unknown types, and it says only what holds for each type.** A value whose type names an unknown type has no type for the code around it, so no second error follows. A message
  whose text names an unknown type is dropped, but the errors that are sure for each type stay, such as `Box{T} has no field size`.
- **A closure in a method with type parameters has an unknown type too,** because each exact code has a closure of its own.
- **A place of an exact code that its types make wrong is a stop, and no error.** It has one of four kinds: a `MethodError`, a `TypeError`, "not in the language yet", or the call of a function that never comes back. The
  first two stand only where the types make the exception of Julia sure. No `catch` takes a stop of the third kind, so a program can not hide it.
- **A call that never comes back is a stop at its place in each function,** so such a call can stand in a value.
- **An error of the method itself blocks its callers,** as for each other method. These errors of an exact code stay errors: a wrong `declares` or `keeps`, a wrong type in the signature, and a circle of calls
  without a written result type. They stand at the method and start with `with T = Int: `.
- **`show` gives the errors of the exact codes of a method too,** because the answer of `explain` and the field `blocked_by` name the exact code.
- **The warning comes from a walk from the exact code up to its callers.** Each definition that leads to the stop gets one warning at its first call, and the message has each step of the way. So a warning needs
  no question of its own, and it compiles no caller. An exact code that no definition reaches gives no warning.
- **The facts of a method with type parameters are those of each exact code** that a call reaches.
- **An exact code has at most 8 types inside each other,** and had at most 5 before step 4.8. The limit stands here, because `grow(Box(x))` in `grow` else gives exact codes without end. The braces count, also those in the type of a closure. A
  call above the limit is a stop "not in the language yet", and the slot has no tree, so no question goes deeper.

**The checks of steps 2.2 and 2.3:** 727 calls of methods with type parameters gave the results and the exceptions of stock Julia, with 66 differences. Each difference is a stop "not in the language yet", such as
`+` of two types of numbers. 16 random rounds of the two servers had no difference. The checks found one fault of `main`: the traced run of the server in Julia took `Box{Box{Int}}` for an array and crashed.

**What step 2.4 decided:**

- **The slot of the method has the braces:** `Box{#1}(Any)` for `function Box{T}(value) where {T}`, and `Box{Int}(String)` for `function Box{Int}(text::String)`. All methods with braces behind `Box` are in one list
  of methods with the name `Box{}`.
- **A call without braces reaches no method with braces, and the other way round,** as in Julia. `Box(3, 4)` calls a method `Box(…)`, and `Box{Int}(3, 4)` a method `Box{…}(…)`. When a call finds nothing, the
  message names the methods of the other list.
- **The called type is one more value of the call.** It stands at the end of the signature, so the match and the comparison of the methods are the ones of step 2.2. So the method can name fewer types than the struct
  has, or a type with braces inside, as in Julia.
- **The default constructor of `Box{Int}` takes part in the selection with the signature that it has in Julia:** `Box{T}(Any)` with the limits of the struct. So a method without these limits accepts no fewer types,
  and the message says which limits to write.
- **A method with the types of a default constructor and without `new` is an error,** because Julia refuses such a second method when it precompiles a package. An inner method, one with `new`, takes both default
  constructors away.
- **`new(value)` in a method of `Box{T}` means `new{T}(value)`.** Julia converts the value to the type of the field there. Giulia does not, so a value of type `Any` needs `new(value::T)`.
- **`T(value)` is a call of the type** that `T` stands for in the exact code.
- **A program can use a name of Julia for such a struct,** as `Channel`.
- **`invoke` and `hasmethod` refuse a type in braces,** with the message that they need the name of a function.
- **A test whose exact code always stops runs,** and shows the exception. It has a warning and no error.
- **`uses` of a method looks at each exact code of the caller,** as `callers` does. This also corrects the uses of a method of step 2.2 when its function has a second method.
- **`f(::Type{T})` waits for part 4,** and the method itself says so.

**The checks of step 2.4:** 36,000 calls of random constructors and 28,000 calls of random methods selected the method that stock Julia selects. Eight programs with methods of types in braces gave the results of stock
Julia, and the three programs below are among them. Both servers give the same answers about such methods, and a merge keeps the edits of both branches in one method.

**What step 2.5 decided:**

- **Two methods that accept the same calls are an error** at the method with type parameters, such as `f(#1<:Int, #1)` and `f(Int, Int)`. Julia keeps only the later one of them.
- **A union in braces with a member below another one is an error,** and the message has the type to write. In an exact code, where only the types of the call make such a union, the code stops with "not in the
  language yet".
- **The default constructor of a type in braces changes a number also beside own methods,** and also when another value has an open type that no own method takes. The random programs found this fault.
- **An unknown type meets a tuple type when its limit does.** Without this rule, `h((1, x))` with `x::T` had a wrong error. The random programs found this fault too.
- **The random programs have type parameters:** structs with one or two of them, methods whose first value selects among up to four, functions that give a `T`, and methods of a type in braces. Their calls give
  such a method only values of exact types, because the others wait for part 3. The edits for the binder, the merges, the queries and the servers have methods of types in braces and calls of such types.
- **The random rules have a kind of their own,** `type-parameters` of `run-comparisons.jl`, as each other random comparison has. So the comparison of the night also covers them. One
  round takes about 10 s on one core.

**The faults that the random comparisons found in step 2.5,** each one corrected and with a test:

- A call that does not fit a method with a type of a later step, such as `Type{B}`, still has this method as its obstacle. The slot of the exact code then had no place for each type parameter, and the check of
  this code stopped the compiler. Each type parameter now has the mark of one without a type.
- A type with more types in its braces than its definition takes, such as `Plain{Vector{P}}`, stopped the compiler at the comparison with `Plain`. It now fits no value. The error stands where the type stands.
- The limit of a type parameter of a method had no check. `where {T<:Missing}` now gives the error `there is no type Missing`.
- `uses` did not find a call that only the own check of a method knows, such as one in a condition of a method whose exact code has an error. It now reads the own check too.

**The checks of step 2.5, on 2026-12-23.** `queries` and `servers` ran after the corrections, and no round of them has a difference. `memory`, `questions` and a part of the other rounds ran before the last
corrections, also without a difference:

| Check | Result |
|---|---|
| random methods with a small set of types | 40,000 methods, of which 711 have an equal method |
| `type-parameters` | 10 rounds: 15,000 pairs of types, 11,825 selected methods, 4,321 values from a method of a type in braces |
| `language` | 17 rounds that ended: 340 programs. One more round went over its limit of 1,900 MB |
| `memory`, `binder`, `merges` | 4, 8 and 10 rounds |
| `queries` | 120 rounds: 577,000 uses |
| `servers` | 4 rounds with 1,200 commands |
| `questions` | 3 rounds: 1,681,447 answers |
| the test files that the change reaches | 21 files pass |

The model of `queries` had two gaps for the types in braces, and one that `main` has too: it did not follow `a < b` to the own method of `isless`.

**What the land still needs:** the merge of `main` with the points above, all test files, the seed, the exact measures and the records, and the plan map.

**What a call without exact types does until part 3:** a call that can reach a method with type parameters by a value of an open type has this method as its obstacle, with a message that names part 3.

**Three programs that this part must run,** because the channels of [plan E](a-program-has-tasks-files-and-processes.md) need them: a struct `Channel{T}` with a field `values::Vector{T}`, a method
`function Channel{T}(size::Int) where {T}`, and a method `take!(channel::Channel{T})::T where {T}`.

### The steps of part 3

Written on 2026-12-23, before the code. It follows "The general code" above. The number of the steps is fixed. Each point here is a decision of the assistant.

**A general code is the method with its open types.** In the general code of `f(values::Vector{T}, value::T)`, `values` has the type `Vector` and `value` has the limit of `T`, so each one is one pointer.
What the language has for open values then does the work: a field by its name, an operation that selects its method, and a call that selects. Only a place that uses `T` as a type reads the list of the types:
`Box{T}(value)`, `T[]`, `value isa T`, a result `::T`.

- *Why the result is the same as in the exact code:* the value of a `T` that stands alone has exactly the type `T`, so a call that selects by the type of the value selects the same method. A `T` in braces
  can be an open type, as in `Any[1, 2]`. The element of such an array is an open value in the exact code too.
- *Rejected:* a third check with unknown types that gives each value the type `#T {Item}`. It needs a rule for `T` in each place of the checker and of the writer of the code, and gives the same machine code.

**What the run process gets**

- *The parts of a type:* the description of `Box{Int}` names its family `Box` and the type numbers of its parts.
- *The form of a type as data:* a type number, the number of a type parameter, a family with forms in its braces, a limit, a union, a tuple. The tests of a value, the places of a value and the blocks of the methods
  hold forms. One function of the run process compares a form with a type and finds the types of the type parameters. It has the rules of `TypeMatch.gl`.
- *The types that only the run makes:* a table of the process from a family and its parts to a type number. It starts with the types of the program that the process has. A number above the table of the program
  gets a description that the run process makes from the forms of the fields of the struct.

- [x] **Step 3.1: a test with a form.** `value isa Vector`, `value isa Box{<:Item}`, a call that selects a method with such a type, and a value that goes into such a place. Done on 2026-12-23: the checks of part 2 that
  refused them are gone, and 172,800 random pairs of a value and a type, 12 seeds of 120 types and 120 values, give the answer of stock Julia, each one with `isa` and with a call that selects.
  - *The parts of a type are in its description,* after the words that it had: the number of the name, and for each place in the braces a type number and whether it is a limit. The place of these words is the upper half
    of the word that held only the place of the list of calls. So no word moved, and the machine code of an older seed runs with the new run process.
  - *A row of the table of selections keeps the types that its selection read,* with the address of each description. `Vector{Box}` is below `Vector{<:Shape}` until `Box` gets another supertype, and the type of the
    array has the same description before and after. A test of the update of an instance found the old row.
  - *Rejected:* an empty table after each new description. A program with selections would make each row again after each edit of a struct.
  - A test asks `is_subtype` of the run process: helper 93, and the entry 141 of the machine.
- [x] **Step 3.2: the selection and the first general codes.** The block of the methods has the forms, and the general code of a method is a slot. *Done when* a call with open values reaches each method with type
  parameters whose body does not use `T` as a type. Done on 2026-12-23: 14,400 calls of random methods with values of the type `Any`, 30 seeds of 60 functions, have no difference from stock Julia. In 56 of
  them only Julia finds a winner, and 125 stop because only the types in a tuple decide. The test of a written program has 468 calls more, and that of operations and of struct values 576.
  - *The slot of a general code is that of an exact code with the mark `*` for each type parameter,* such as `f(Vector) where {*}`. So the search for the method of a slot, the messages and `uses` need no other rule.
  - *The types of its places are the opened ones:* `values::Vector{T}` with `T<:Item` has the type `Vector{<:Item}`, and `value::T` has the type `Item`.
  - *What a general code can not do yet is a stop, and no error of the compiler:* a use of `T` as a type, and a written result type with `T`, until step 3.3; a form of the language that needs an exact type, until step 3.4. The run
    then ends with "not in the language yet" (`FAULT_NOT_YET`), and no `catch` takes this end. So `describe_form_problem` and its message go away.
  - *The block of `methods` has a mark for its new form,* in its first word. A block without the mark is that of a program without such methods, and also that of the machine code of an older seed. With the mark, each method has the
    count of its type parameters, the limit of each one as a form, whether it stands in braces, and one form for each place.
  - *The match in the run process has the rules of `TypeMatch.gl`,* as a C file of its own. Random methods and values compare it with stock Julia.
  - *The list of the types* that the match found comes with step 3.3, because nothing reads it before.
  - *A selection by the types in a tuple* stays "not in the language yet", as for a method without type parameters.
  - *Two methods where none accepts fewer types* give a `MethodError` in the run only when it is sure that stock Julia prefers none of them. Else the run ends, and no `catch` takes this end. The
    compiler refuses the same call with exact types. This is fault 24, which the session "Giulia adversarial" found: the `MethodError` went into a `catch`, and the program ran on with a wrong result.
    The rule and its table with 2,090,532 pairs are in decision 106. The bit 36 of the first word of a block belongs to this rule.
  - *A tuple as the value of a type parameter* stops the run only when its types decide: `f(x::T, y::T)` with two tuples. A tuple and a number are never one type, so this call needs no stop.
  - *An error in a general code is a stop too:* `values[1]` with `values::Vector{T}` has an array of open elements, which step 3.4 brings. The message is that of the checker for the open type.
  - *The random programs* give a method with type parameters only values of exact types until step 3.3, because their bodies use `T` as a type.
  - *A fault of part 2 that this work found:* a stop of an exact code inside a value in a text, such as the text `"$(helper(values[1] + 1))"` with a `String` in the array, stopped the compiler. It is corrected in part 2,
    with a test of a stop inside each form of the language.
- [x] **Step 3.3: `T` as a type in a general code,** and the types that only the run makes. *Done when* the layouts of 10,000 random types are equal in the compiler and in the run process. Done on 2026-12-24:
  10,530 random types in 36 seeds have equal words and equal names in both, and all 67 local test files pass.
  - *The types of a selection:* the match keeps a list with the type number of each type parameter, or a 0 for one without a type. A row of the table of selections has the address of its list, and a list stays until the
    process ends. `select_method` writes the address into a word of the machine, and the general code reads this word as its first instruction, before a call or a check can change it. So no signature of a function changes.
  - *A form in a general code:* `Vector{T}` is a constant with the form of the type, as in a block of methods. The run process gives the type number of this form for the list of the call. It looks in a table of all types first:
    the types of the program, and those that it made.
  - *A made type has a number above the numbers of all slots* (`SLOT_LIMIT`), so a slot that an update of an instance adds never gets the number of a made type. The table, the marks and the names have a second range for
    65,536 made types. The memory of this range costs nothing before its first use. A run that makes more types ends with the reason.
  - *The block `forms Box`* has the forms of the limits, of the supertypes and of the fields of a struct or of an abstract type. Only a general code that makes such a type reaches this block, so a program without general code
    gets no block more, and an edit of a struct makes no block more. *Rejected:* these forms at the end of the description of `Box`, because each program with a `Box{Int}` would have them.
  - *The run process computes the layout* from the descriptions of the types of the fields, with the rule of C for the places. A test makes each type of a program again and compares the words with those of the compiler.
  - *A test that makes a type* is not kept until part 5, so it runs at each request. The record of a run can hold only the slots of the program. This replaces the text of the type in the record, which "What part 3 does not do"
    names. The branch `own-show` writes a row for the name of a type that a test prints, and this row has no slot for a made type either.
  - *The uses that have code:* `T[]`, `T[a, b]`, `Vector{T}(undef, count)`, `Box{T}(value)`, `new{T}(value)` and `new(value)`, `value isa Box{T}`, `value::Box{T}`, `T === Int`, and a written type of the result.
    Each other use of a type parameter stays a stop: `T(value)`, the text of the type itself, a closure that names one, and the type of a keyword. Step 3.5 has the closures and the keywords.
  - *For the checker, a value of such a type has the open type of all values that it can be:* `Vector{<:Item}` for `Vector{T}` with `T<:Item`. So each rule for open values holds without a change. `isa` narrows a
    variable to this type where the test holds, and it narrows nothing where the test does not hold.
  - *A value changes in the run process* when it goes into a new array, a new struct or the result, with `convert_value`, which the places of open types use already. The facts say each exception that such a change can throw.
  - *`return value` with a written result type `T`* is a node for `value::T` with a mark: the value changes into the type in place of the test. So a `return` in a `try` throws there, as in Julia.
  - *The entry 169 of the machine* and the helper 120 are for the test of a value. `is_subtype` does not do it alone, because the number of a tuple says nothing about its parts.
  - *A type outside of the limit of its type parameter* stops the run, where Julia throws a `TypeError`.
  - *An exception of a made type* has the name before its braces in the data of a fault, because the server knows no slot for the type.
  - *The proof of the layouts:* the run process with `-DCHECK_MADE_TYPES` also builds each type of the program that it finds, and compares the words and the name with those of the compiler. The random rounds
    `type-parameters` make types with this process.
  - *A tuple as the value of a type parameter is a stop* where the code uses the type parameter as a type. The selection only finds `Tuple` for such a value.
  - *`[a, b]` in a general code* takes its type from the values: they have one type, or they are numbers, which change to one type as in Julia. Other values are a stop.
  - *The members of a union have one order,* that of the texts of the compiler, with `Nothing` first. So a union that the run makes has the name and the number that the compiler gives it.
  - *The names of the fields of a made type* come from the slot of its block `forms Box`, so both servers show its values and find a field by its name.
  - *A circle of calls through a general code* needs a written result type, as one through an exact code. The error stands at the method and names "a call that selects in the run".
- [x] **Step 3.4: the forms of the language on open values,** which a general code needs where the exact code has exact types: `for value in values`, a tuple with an open part, a text with a value in it, and `[value]`.
  It also adds `maintains(Box, …)` for each type of a struct with type parameters, and `maintains(Box{Int}, …)` for one type. Done on 2026-12-24.
  - *The first half stands before step 3.3,* because the run process already had these operations for a value of the type `Any`. `length`, an index, `push!`, `pop!`, `copy`, the comparisons and `for` take an array
    with open elements. `[value]` needs a type that the run makes, so it follows step 3.3.
  - *A text and a `print` with an open value* come with the own `show` methods of the branch `own-show` ([the language gets the values of Julia](the-language-gets-the-values-of-julia.md)): there, `"$value"` with an open
    `value` selects the method of `show` in the run. *Rejected:* a kind of a part here that takes the text by the type of the value. It would be a second way to the same text, and it would not find an own `show`.
  - *What the merge with `own-show` must do,* from its session on 2026-12-24 (`1121c18a`, not on `main`): a text of an open value calls `language %text(Any)`, and `print`, `show` and `showerror` call their selections
    for `(IO, Any)`. Code that can end a run with a value calls `add_ended_slot!(writer, type)`, and `find_ended_slot` must give `ended Any` for a value of a type parameter. A value in a general code has an open type,
    which `is_open_type` accepts, so a test must show this and no new rule is expected. The branch that merges second also does `find_run_code(program, method)`, and `record_slot_name` for a type above `SLOT_LIMIT`.
  - *`for` over an open array* reads each element with the index operation of the run process. The loop keeps its blocks of passes, and it reads the length before each pass, as a loop over an exact array does.
  - *An open value gives its elements one after the other.* `for value in values` and `first, second = value` take a value of an open type. The run process gives the next element with
    one function, `iterate_value`, for an array, a tuple, a tuple with names, a text and a number, as `iterate` of Julia does. This holds in each function, and not only in a general code, because a general code is
    the method with its open types. A value of another type ends the run with "not in the language yet" until the language has `iterate`, as the design of part 6.2 of plan A says.
    *Rejected:* the index operation for each element. A call `value[1]` can select a method `Base.getindex` of the program, and Julia does not call it here.
    Done on 2026-12-24: 594 calls of 11 bodies, each one in a function with `value::Any` and in a general code, give the results of stock Julia. Only the values without elements stop.
  - *An argument of a closure that is taken apart needs no type any more:* `((first, second), other) -> first` takes an open value, as `first, second = value` does.
  - *`[(value, 1)]` in a general code* has the type that the parts of the tuple give it, such as `Vector{Tuple{Int,Int}}`. The run process makes this type and keeps it, as part 6.2b of plan A says for `typeof` of a
    tuple. An array of tuples whose names only the run knows stays a stop, because the description of such a type needs a type of the program with the same names.
  - *`Box(value)` with an open value* moves to step 3.5, because it needs the general code of the default constructor, as the methods of a type in braces do.
  - *A tuple as the value of a type parameter stays a stop* where the code uses the type parameter as a type. Decision 11 of plan A says that such a tuple makes no new type, and part 6.2b of that plan gives the
    comparison of its parts at each call. So this row belongs to part 6.2b.
  - *The condition of a struct with type parameters is a method with the type parameters of the struct.* The tree of `maintains(Box, box -> …)` is that of `maintains(box::Box{T}) where {T}`: the
    compiler takes the type parameters from the definition of the struct, at the place where a tree gets the meaning of its type names. So the signature, the exact codes and the general code need no other rule.
  - *`maintains(Box{Int}, …)` is the condition of one type.* It names a type with each type parameter written. A struct with a condition for all its types and one for `Box{Int}` gets an error, because the
    language has one condition for a value.
  - *A general code runs a condition without the check that it only reads and that it ends.* **The owner** decided this on 2026-12-24: "Run a condition without the check when only the run knows the type." It holds for `requires`,
    `provides` and `maintains`. In a general code, a condition such as `length(values) > 0` selects its method in the run, so the compiler can not check it. Each exact code keeps the check. *Rejected:* a stop of the run at
    such a condition. Done on 2026-12-24: 32 calls with values of exact types and with values of the type `Any` come to the same end in `GeneralConditionTest`. The points below are decisions of the assistant.
  - *A step that breaks the rule for each type stays an error in a general code,* such as `requires(change!(others))` with `others::Vector{Int}`. Each exact code has this error too.
  - *Nothing is known about what a condition changes when only the run finds its method.* So the facts of the general code say "unknown" and not "only reads".
  - *`requires`, `provides` and `maintains` take a value of an open type,* as `if` does, in each function: `requires(test(value))` with a function that only the run knows. The run throws a `TypeError` when the value is no
    `Bool`. *Rejected:* a stop, because the exact code of the same method runs.
  - *Two faults of the first general code of a `maintains`:* it put its own value into the list of the changed values, so the check called itself without an end. And `Box{T}(items)` had no check.
  - *Agreed with the session of the tuples (2026-12-24):* the branch that comes to `main` first brings the function for the elements of an open value, and the other one uses it. `(values..., x)` of part 6.2a takes a
    tuple, a tuple with names and an array, but no text and no number, so its caller looks at the kind of the value first.
  - *A part of a tuple type that repeats* has a form of its own, `TYPE_FORM_REPEATED`. It stands only as the last part of `TYPE_FORM_TUPLE` and of `TYPE_FORM_MADE_TUPLE`. The match in the run has the rule of the compiler: such a
    part counts as two parts, so `T` in `Vector{<:Tuple{Vararg{T}}}` takes only one exact type. The run process can make a type such as `Tuple{Int,Vararg{Label}}`, and `Tuple{Vararg{Any}}` is `Tuple`. The description of `Tuple` has
    the type number of `Any` at its end, because the run compares it with other tuple types.
  - *The number of `Tuple` has two meanings in the match of the run:* the type `Tuple` in braces, as in `Vector{Tuple}`, and a tuple in the place of an open type, whose types only its value has. The match uses a negative number for
    the second one. So `Vector{Tuple}` gets an answer, and only a tuple that is a value of the call can be a stop.
  - *The match in the run counts the places of a type parameter as the compiler does:* each limit is a group of its own (`fit_limit`), so `Vector{<:Tuple{T,T}}` takes no `Vector{Tuple{Int,String}}`. About 60 calls with hidden
    values in the table of `TypeParameterFormTest` give the results of stock Julia. `Tuple{Any}` is no exact type there, because no value has it.
  - *A refused call of a type in braces,* such as `Held{T}(other)`, ended the run with signal 11: the run process counted the type `Held{T}` as one more value. The block has `MADE_MARK` for such a call now, and the text of the
    `MethodError` names the type of the run, such as `Held{Int64}`.
- [x] **Step 3.5: the other ways to a method:** a closure in such a method, keywords, default values, a method of a type in braces, the call of a struct value, a function as a value, `invoke` and `hasmethod`.
  Done on 2026-12-24: 945 calls of 15 functions, with 23 kinds of values, give the results of stock Julia. `invoke` stays a stop.
  The decisions below are those of the assistant.
  - *A general code gives its types to another part of itself* with the word of the machine that the selection uses: the small code of a method with keywords writes the address of the list there, directly before it
    calls the body. So no signature of a function changes.
  - *A keyword whose type names a type parameter* keeps this type in the small code, which tests the value with the type of the run and throws the `TypeError` of Julia. The slot of the body has the type as the text
    of the method writes it, `keep(T; other::T) where {*}`. No value has the type `T`, so a call never reaches the body without the test.
  - *A default value of a keyword without the declared type* throws the `MethodError` of Julia after all default values are computed, in the exact code and in the general code (fault 56).
  - *`T` as a value* is the type of the run: `type = T`, `return T`, `T == Int`, and an argument of a call. `T(value)`, `string(T)` and `sizeof(T)` stay a stop.
  - *A closure that names a type parameter* has one more field, behind its variables: the address of the list of the types. The closure can run after the method, so the word of the machine does not have its types any
    more. The same types have one list, so two such closures are the same value for `===` where their variables are. A closure that names a type parameter in its arguments or in its written result stays a stop,
    because these types stand in its slot.
  - *`Box(value)` with an open value* runs the general code `new Box(Any) where {*}`, whose tree is `return new{T}(value)`. It takes the types from the selection, as a written method does.
  - *A function as a value* that has methods with type parameters selects in the run at each call, also when it has one method, because the selection finds the types.
  - *A struct whose type only the run makes* takes the calls of its name: the block `forms Box` has the list of the calls, and the run process copies this list into the description that it writes.
  - *A method of a type in braces,* such as `Held{T}(value, 1)`, selects with one more type behind those of the values: `Vector{Held{T}}`, as the signature of such a method has it. When only the run knows this type, the
    caller gives its number to `select Held{T}(Any, Int)` in the word of the machine. A call that both a method and the default constructor can take stays a stop.
  - *`hasmethod(f, Tuple{T})`* gives the number of the type to the question of the run process. *`invoke(f, Tuple{T}, value)`* stays a stop.
- [x] **Step 3.5b: the calls that the language makes by itself.** Done on 2026-12-24. No text of the program shows such a call, so each one needs its own look: an own method with type parameters must win there for a value of an open type, or the
  check must refuse it with "not in the language yet". The session of the lands asked for this list on 2026-12-24, after an own `show` with a type parameter stopped each test of a branch. The list comes from the source of
  the compiler. A row without a branch has no test of its own yet.

  | The function | What calls it | Where it stands |
  |---|---|---|
  | `==` | `a != b`, `==` of two arrays and of two tuples for their parts, and the tree of an order | done: `HiddenComparisonTest` compares own methods for each `T` and for some types with stock Julia; the trees of an open call are in `find_open_tree` |
  | `isless` | `a < b`, and by it `a > b`, `a <= b` and `a >= b` | done: the same test, `can_compute_open_call` |
  | `isequal`, `hash` | each other, an own `==`, and the parts of arrays, tuples and structs | done since the merge of `equal-and-hash`: `HiddenComparisonTest` has 240 calls beside own methods for each `T` and for some types, and all 3,750 calls of these values gave the result of stock Julia |
  | `show` | `print`, `string`, a text with a value in it, `repr`, and the parts of a shown value | in this branch since the merge of `own-show`: `OwnPrintTest` compares 18 forms with stock Julia beside an own method for `Box{T}` |
  | `print` | `string`, `println` and a text with a value in it | the same |
  | `showerror` | the report of an exception that ends the run | the same, and an executable writes its last value with such an own `show` |
  | `iterate` | `for value in values` | done: `IterateTest` has 124 calls beside own methods for each `T` and for some types, for values whose types only the run knows. A loop over a value of the type `Any` with an own `iterate` stays a stop, and `first, second = values` with such a value an error of the edit; the language has no `f(values...)` for it |
  | `convert` | a place with a type, a field and a result | the language has no own `convert` yet |
  | the default constructor and `maintains` | `Box(value)`, `Box{T}(value)` and `new(value)` | steps 3.4 and 3.5 |
  | the call of a value | `f(x)` for a function or a struct value, `f ∘ g` and `x \|> f` | step 3.5 |

  All 3,200 calls of the two finished rows gave the result of stock Julia on 2026-12-24, except 19 stops that name a comparison which the language does not have yet: `<` and `isless` of two texts or of two arrays whose types
  only the run knows. The test keeps 480 of these calls.

  What the merge with `own-show` and with the tuples of each length decided, on 2026-12-24:

  - *The name of a selection in the record of a test* gives a tuple the type that the call knows (`find_selected_type`). This holds here too, because a method takes all these tuples or none: a call whose method the types in a
    tuple decide stops the run. The step that selects by these types must give the name the types of the parts.
  - *A question for a method with type parameters* also waits for the limit of each type parameter when a type in it does not exist (`list_block_types`). The block of such a method has all its limits, also behind a value that
    always fits.
- [ ] **Step 3.6: the ends.** A call that selects in the run takes the exact code when the test reaches this code by its text. The random comparisons run each program with exact codes and with only general codes, and the
  measures and the documents follow. State on 2026-12-24: the random programs, the measures and the documents are done. *Open, for after the land:* the exact code in place of the general code. It changes the cost of a call and
  no value.
  - *The random programs of `language` call general codes:* a call of a function with type parameters gets a value of an open type at some places, so the run selects the method, and the run tests the type of the
    result. The program without these values is the one with exact codes. A function with a tuple as an argument gets no such call, because a call selects no method by the types in a tuple yet.
  - *A call such as `P1{T}(value)` in a general code* is one of the default constructor when no method of the program takes this count of values, also when the struct has a method for another count.
  - *The size of an executable,* on 2026-12-24: the small run process has 241,112 bytes with `equal-and-hash` and had 285,440 with this part. 39.5 kB are the match of the types and the types that only the run makes, and
    a program without a general code needs none of them. The two files are compiled for a small size now, which gives 273,432 bytes. To make a type then cost 12 to 17 % more instructions, so `make_type`
    keeps the last types that it gave. Now `Box{T}(value)` costs 596 instructions in place of 1,118, `T[]` 537 in place of 1,044 and `value isa Box{T}` 416 in place of 940. A call that the run selects
    costs the same as before, 216. With the struct fields that a `new` leaves empty and the limit for the names of the made types,
    the process has 273,688 bytes. It has 236,784 on `main`, and the struct fields alone make it 241,200.
    **Decision of the owner, 2026-12-24:** part 3 lands with this size, and a later plan moves the part that makes types (`runtime/MadeType.h`, about 23 kB) into functions of Giulia. *Rejected:* two small run processes in
    `giulia`, one without this code. A small program would grow by about 4 %, but `giulia` by about 245 kB, and each build would have to choose one of the two.
  - *`Type` is not below `DataType`,* found by the session of the converter on 2026-12-24. The description of `Type` is that of a union with the one member `DataType`, and the run process took each union apart. So
    `value isa Box{<:DataType}` was true for a `Box{Type}`, and `Union{Nothing,T}` with `Type` as `T` became `Union{Nothing,DataType}`. Now only a union with two members or more is taken apart.
  - *`new{T}(value)` with fewer values than fields* runs in a general code too. `make_struct` gets the count of the values, and behind them the value `nothing` for the fields that start with it. Only a `mutable struct`
    permits it there: for another struct the compiler refuses the code, because only the run knows whether the empty field holds an address.
  - *An empty `T[]` beside a change of a struct with a `maintains`* ended each test of the branch (fault 61, found by the session "Giulia adversarial"). The facts of the general code asked for the size of an element of
    `Vector`, which has no type in braces. An array without elements needs no size. `GeneralCodeTest` and `MadeTypeTest` ask for
    the facts and for the traced code of each general code in their programs.
  - *An element without a value in a new array* was `nothing` in a general code for each union with `Nothing` as its first member, also for `Union{Nothing,Vector{Int}}`, where Julia throws an `UndefRefError` for the read. The run
    process now asks whether a type of the union has an address, as the checker does.
  - *An instance did not find a new type after an update,* because the table of the known types stayed that of the first program. The update empties it now.
  - *The call of a value whose method has a type such as `Vector` or `Box{<:Real}`* (fault 40) selects the right method with this part. On `main` such a call gives the value of a wider method, or a wrong `MethodError`.
    `GeneralCodeTest` compares 109 such calls with stock Julia. *Rejected:* a stop of the run at such a call on `main` before this part (`dce3f211f`). This part comes first, so the stop would only cost a seed.
  - *`iterate` of the language takes an array whose type of the elements only the run knows,* as `for` does. An own `iterate(items::Wrap{T}) where {T}` often gives the loop to the array in the struct with
    `iterate(items.values)`, and its general code stopped there. The tree of the language is the same one as for an exact array.
  - *The text of a stop names "a later part of step 4",* because part 3 does not bring `T(value)`, `string(T)`, `invoke` and a type parameter whose value is a tuple.
  - *A type parameter as a value in a general code,* such as `(T, 1)`, `Any[T]`, `string(T)`, `typeof(T)` and `T(size)`, came later, with the branch `type-parameter-as-a-value` (2026-12-31). The code of these forms
    could ask the run for the type before that. Only the list of the places in `names_run_type` of `compiler/Stop.gl` did not have them. `TypeValueTest` compares them with stock Julia. The functions that read the
    type itself, such as `parse(T, text)` and `round(T, number)`, still stop, and so does a closure with `T` as the type of an argument.
  - *The names of the types that a run makes had no limit* (fault 62, found by the session "Giulia adversarial"). A method that gives `Two{T,T}(value, value)` in a loop makes a name that is two times as long in each step:
    2.8 GB after 25 steps, outside of the memory limit of a run, so an executable could take the memory of the machine. Now all these names have at most 16 MB together, which is 256 bytes for each of the 65,536 types.
    The number of 16 MB is a proposal of the assistant. The run counts the bytes before it writes a name. Stock Julia has no such limit. An instance makes no type, so it stops at the first one and answers the next request.
  - *An older slot of a method blocked the functions that select the method* (fault 63, found by the session "Giulia adversarial"). An edit gives `get_item(row::Row, place::Int = 1)` a type parameter. The slot
    `default get_item(Row)` of the old text has a fault from then on, because the general code answers for it now. The slot stays in the store, and no call reaches it. The server looked for the functions behind a selection
    by the types of the call only, so this slot blocked each function that selects `get_item`, and no error said why. Slots with keywords and codes for type parameters did the same, also for a function that is a
    value. Now a slot that the compiler makes from a method blocks a caller only when the selection can call exactly this code (`list_value_slots` and `can_select` in `server/ShowAnswer.gl`), and the tree and the
    result type of a slot whose method changed its form are empty. *Rejected:* a removal of the old slots from the store at each edit. Another branch or an older program can use them, and `collect` removes them.
    *Rejected:* only an error text for the old slot. The message would then name a method that the program does not have. The random comparison `histories` compares a branch after edits, new names and merges with a
    new branch. With the old rule, it finds the fault after 6 edits. In about half of the states, a test is blocked rightly by an error of another function, and two wrong rules that block too little fail there.
  - *The last call of a default slot wrote code for a type that does not exist* (fault 64, found by the comparison `histories`). `struct Row` has no type parameters, and the method is
    `get_item(row::Row{T}, place::Int = 1) where {T}`. With a written result type, or with a keyword that the method does not have, the check of `default get_item(Row)` had no error, and the compiler ended at the layout of
    `Row{T}`. The method is the obstacle of such a slot now.
  - *An error in a default value, after the method lost its type parameter,* ended the edit with a fault in the server (fault 65, found by the session "Giulia adversarial", also on `main`). The cause is that of fault 63:
    the default slot of the old text asked for the types of a method that has no type parameters now. The repair of fault 63 repairs it too.
  - *A struct that the run makes, inside another one,* ended the run with a signal (fault 70). The run writes the description of a type before those of the types behind an address in it, because a struct can hold itself
    through a union or an array. For an outer struct, it read the alignment of the inner struct field by field, and also from a type behind an address that had no description yet. It needs no description there: an
    address has 8 bytes (`find_alignment` in `runtime/MadeType.h`). *Rejected:* write all inner descriptions first. A struct that holds itself has no such order. The other places of `runtime/MadeType.h` and
    `runtime/TypeMatch.h` that walk over the fields read complete descriptions, or ask for the kind first.
  - *A struct that holds itself through a union,* such as `next::Union{Nothing,Link{T}}`, made the search for an address in a type endless, in the compiler and in the run (fault 68, found by the comparison `queries`). A
    type that is around itself is behind an address, so the search ends there (`has_no_address`, which has the same rule in `compiler/Checker.gl` and `runtime/MadeType.h`). *Rejected:* a list of all types that the
    search saw. A type that stands two times beside itself, such as in `Tuple{Label,Label}`, is not inside itself.
  - *`Vector{Union{Nothing,Tuple{Int,Union{Nothing,Int}}}}(undef, 2)[1]` was `nothing`,* and stock Julia throws `UndefRefError` (fault 72). A tuple type without names is exact only when each part is, so Julia keeps such a
    tuple behind an address. A tuple with names is exact with each type of its parts, so `@NamedTuple{a::Union{Nothing,Int}}` had the right value. The comparison `type-parameters` now makes arrays and fields without a
    value of random structs. With the run process before these repairs, 7 of 10 rounds fail.
  - *A tuple with names whose part has a type that only the run knows,* such as `(name = value,)` with `value::T` for `T` = `Any` or `Tuple{Int,Any}`, had a type that no other text of the program can name (fault 73,
    found by the session "Giulia adversarial"). An exact code refuses these types, because the language has no text for them yet. The run now refuses the same types, with the message "a part with the type … in the type
    of a tuple with names is not in the language yet" (`find_refused_part` in `runtime/MadeType.h`). The full support is a later step. *Rejected:* a second rule for exact types in this file. `is_exact_type` of
    `runtime/TypeMatch.h` is the rule of the selection, so the two places agree.
  - *The questions about uses ended with a fault, or left out a use,* in 12 of 60 rounds of the comparison `queries` from the seed 5000 (fault 74, only on this branch). It had three causes:
    1. The condition of a struct with type parameters, such as `limit <= 3` in `Row{T}`, gets nodes for the parameters that its text does not have. The question about uses counts the nodes of the text, so its index
       was outside the list. `ask_written_tree` in `compiler/Question.gl` reads such a condition from the source again.
    2. A call that selects its method in the run waits for the general code of a method, and that code can have an error. The slot of this code has no node in the text of the call, so the answer had no caller for it.
       The checker now writes down the call and the code at the moment when it adds this slot (`blocked_nodes` and `blocking_codes`). *Rejected:* the place that the checker keeps for the obstacle, because a method with an
       error of its own has none: 4 of 120 rounds still failed. *Rejected:* a search for the code after the check, because the answers in a circle of methods can be other ones then: 5 of 300 rounds failed. *Rejected:*
       no caller for a code that only blocks the call. The user then sees an error without the way to it.
    3. The comparison itself: `new(…)` in a struct with type parameters runs the condition of the struct, and the model of the test did not follow this call. It also did not know that such a condition has type
       parameters, so that each method that can fit is a use.
    4. The request for the errors of a code that the compiler makes read the answer about the code, and did not search for it. After the server used another program, the answer was not ready, and the request ended
       with a fault. `find_function_answer!` in `compiler/ExactMessage.gl` does the search, as the requests about the other definitions do.
  - *An element or a field without a value, whose type is the one of a closure with variables,* ended the run with a signal at the first call, and `isdefined` gave `true` (fault 78, found by the session "Giulia
    adversarial"). A closure holds its variables as a struct holds its fields. Each place of the run process that asks for such parts had a list of the kinds of its own, and
    five lists had no closure: `find_undefined`, `is_assigned`, `has_no_address`, and `is_undefined` of the print and of the comparison. `has_inline_parts` in `runtime/Runtime.h` is now the one rule for the run process. The search for free memory and the copy of a value
    read the places of the addresses in the description, so they had no such gap. A closure that holds only numbers has a value in each place, as in Julia.
  - *`new` that leaves a field empty,* whose type is a union with a struct that has a field of an unknown type, ended the edit with a fault in the server (fault 80, found by the comparison `queries` with the seed
    6138, also on `main`). `has_no_address` in `compiler/Checker.gl` asked for the fields of a type that the program does not have. Such a type counts as one behind an address now, and the struct has its error.
  - *A test was blocked, and no error said why,* when a general code that only a selection reaches breaks the set of its function (fault 79, found by the comparison `histories` with sets of functions). The checker names a general
    code in the answer about a caller only when the code has no result type (`blocking_codes`), and an error of a set takes no result type away. So the search for the callers of the code found none, and `list_made_errors` took the code for
    one that an edit left in the store. For a general code, `is_needed_general_code` in `compiler/ExactMessage.gl` now also follows the kept reads from the answers about the code to the function or the code of a definition. *Rejected:* name each
    general code in the answers of its callers. A new method would then change the answer about each function that can select it. *Rejected:* ask which calls of now can select the code. A new program asks for no general code of a method that has
    an error, and the store can still have one, so `histories` found 9 of 900 states where a branch with a history listed one error more than a new one. *Rejected:* the same rule for exact codes. Their errors wait while another definition blocks
    their callers.
  - *The same for a function that is a value (fault 97),* as in `chosen = open_it(get_item)` and `chosen(row)`, when no other call reaches the general code. The repair of fault 177 on 2026-12-27 covers it: a check asks for the errors behind a
    call that the run selects.
  - *The same for a value of a struct with a call (fault 100),* as in `chosen = open_it(Taker(2))` and `chosen(row)`. The repair of fault 177 covers it, except for a closure that makes the value, as in `chosen = () -> open_it(Taker(2))`. The
    search for the functions that reach an error stopped at the code of the closure, so the answer to the edit counted no blocked function, and the test ended with "a fault in the server". The code of a closure is a part of its function, so the
    search in the server (`list_made_callers`) goes on through it.
  - *The name in `error_in` (fault 57)* was that of a code that the compiler makes, as in `"error_in": "default get_item(Row) where {_}"`, or that of a method without an error, when the method calls itself. Now both servers follow
    proposal 6 of `the-compiler-names-all-and-never-picks-one.md`: the name is the first definition in the alphabet that has an error and that the test can reach. The list of the errors in the same answer has this name.
    `find_error_definition` gives the definition for a slot, and `compute_obstacles` in the server and `find_obstacles` in `src/Program.jl` search from the definitions in the order of their names. The search from another definition ends at
    a function with an error of its own, because no run passes this function. *Rejected:* search through such a function too. The compiler does not know each call of it, so the comparison `obstacles` found a branch that named another
    definition than a new branch with the same text (seed 2009). The comparison now also checks that each name is in the list of the errors.
  - *The cost of the repairs of the faults 100 and 57,* measured on 2026-12-30 with the source of the compiler, 1,000 more tests and 1,000 functions with a closure. An edit with an error in `combine_texts`, which blocks 3,627 functions,
    needs 495.7 million instructions before, the same with the repair of fault 100, and 480.5 million with both. An edit with an error in the call of a struct, which blocks 2 functions, needs 794.5, 805.1 and 805.1 million. `CloneTest` needs
    110 % of its limit in place of 94 % with the repair of fault 100, and the same with both, until git has a new seed.
  - *The source of the compiler calls no function that the compiler makes,* such as `==` of two arrays, because its own build knows only the slots of definitions. The build names such a call now.
  - *What the merge with the branch `tuples-of-each-length` must do,* from its session on 2026-12-24: `select_method` gives a function that throws the `MethodError` when no method fits, so `find_winner` gives -2 for
    two methods without a winner, and `stop_selection` is `write_selection_reason`. The number of the methods in a block is `methods[0] & (LANGUAGE_MARK - 1)`, and the bit 34 is `CALLED_MARK`. `Tuple` is an abstract
    type for `is_abstract_type` and `is_open_type`, so a place that asks `is_open_type` asks `is_open_tuple_type` first. The branch that comes to `main` second does the merge.
    The session of the lands decided on 2026-12-24 that this is `general-codes`. A trial shows conflicts in 29 files. So this branch takes the trial merge of the tuples as soon as it is green, and before that it
    changes `runtime/Machine.c`, `Selection.gl` and `LlvmTuple.gl` only where part 3 needs it.
  - *The speed of a general code,* measured on 2026-12-24 on `804caf6d` with 3,000,000 steps and with the normal search for free memory: 14 ns for each element of a `for` with `+`, 14 ns for each index with `==`, 19 ns
    for a call of a method that gives its argument, 80 ns for a `Box{T}`, and 55 ns for a `put!` that adds to a list and counts. A sort of 1,000 numbers needs 8.5 ms, and 0.12 ms with exact codes. The two codes gave the
    same results. The tests set `GIULIA_SEARCH_EACH=100`, so a time that a test measures is many times larger and grows with the memory that lives.
  - *The cost of a build that part 2 left,* measured on 2026-12-24 with `perf` on `aa2bcbf3` and `cfcf3a96`: a build of the compiler without an edit needs 1,285 million instructions, and 1,093 million before. The same program
    needs only 0.6 % more. About 100 million come from 10 % more functions, and about 85 million from one search for free memory, which the process did not reach before. 539 of the 1,285 million lie in `make_bytes` and
    `get_text_part`, which add each byte with `push!`. The plan `the-compiler-makes-less-garbage.md` of another session repairs these two functions, so this plan does not.

  Three faults of this branch, found and repaired on 2026-12-24:

  - *The cost of the search for the functions that can not run,* measured on 2026-12-25 with the first load of a converted editor with 11,873 definitions and 10,042 errors, one core, each
    time with the same answer: 425 G instructions on `bd51ffb6f`, before this step, and 644 G on `4d6c58bf1` with it, because `can_select` made a second list, that of the codes. One list of the
    slots for each open call in a search gives 142 G ([decision 226](../../documentation/design/architecture-decisions.md#226-a-search-for-callers-computes-the-slots-of-an-open-call-once)).
  - *The time of the check of the whole editor,* measured on 2026-12-25 on 3bea26ccc with a quarter and a half of the text of the converted editor. Three searches grow with the square of the text: the own methods for
    properties, the pairs of methods for the warning about a call without a winner, and the callers of the functions with an error. The first one is a question for each type now, and the type parameters of a struct come from the
    end of its text ([decision 253](../../documentation/design/architecture-decisions.md#253-each-type-asks-one-time-whether-an-own-method-for-properties-can-take-it)). The other two are open: the pairs are the same for
    each call of a function, so one list for each function is enough, and the search for the callers reads the body of each function again for each error. The next point repairs the second one.
  - *A small edit beside an error,* measured on 2026-12-26 with the program of the first key press of the converted editor, 3.0 MB with 3,000 functions that can not run. A `set` of one method needed 10.3 s and a `test` with no change
    5.0 s, because each request looked for the functions that can not run and read the same answers again for each of them. The memory of the program now keeps the slots of the open calls and the result of the search, until an answer of the
    compiler changes ([decision 254](../../documentation/design/architecture-decisions.md#254-the-memory-of-a-program-keeps-the-functions-that-can-not-run)). The owner approved the repair with the condition that each answer stays the
    same. Two cases stay slow, and the session of the lands accepted them for this land:
    - *The first edit that brings an error of a function that most functions call:* 10.2 s, and 16.7 s before. The search needs what each code of a selection calls, so it computes the codes that no request needed yet, and the request
      searches for free memory while it does so. It comes one time: the same edit after a repair needs 0.27 s. The slots of the call can be enough in the place of the code, but the two are not equal: the
      slots also have each general code of a method. So another way can change an answer.
    - *The first `test` after a new start of the holder:* 2.9 s, and 4.5 s before, and so each `test` until the first edit, because a `test` runs in a copy of the holder. The store does not have the slots of the 4,568 open calls. A
      table for them is new data in the store, and each new method would write it.
  - *The first `set` of the program of the key press,* measured on 2026-12-26 with 4 processors on a machine with other work, two times each. It needs 51.2 s and 51.0 s, and 48.3 s and 46.2 s with two repairs:
    - *The list of the changes: 4.3 s, and 1.7 s after the repair.* The answer of an edit names the callers of each changed method. The callers of all methods with one name are the same functions, and the search read the
      answer about each of them again for each method. Now it reads each answer one time for the whole list (`ReachedLists` in `compiler/Query.gl`).
    - *The write of the states: 3.1 s, and 1.9 s after the repair.* A new answer is in the state of its question and in the records of its readers, and the store looked for its text each time. Now the write keeps the number of
      each text that it stored (`StateWrite` in `server/StoreWrite.gl`).
    - *What the numbers of a write can not do:* live longer than the write, because they are in the struct of the write. No request of today cancels a write of states and then writes again in the same process, so no test
      can show the fault. The test in `BranchRuleTest` proves that the store is whole after a write that the branch refused and after writes that broke in their middle.
    - *The proof:* a server with a switch between the old way and the new one gave each answer byte for byte equal, and the rows of the `set` were equal with their numbers. Two servers without the switch gave equal rows by
      their texts, also with an edit of an older program, a merge, and a new start after signal 9.
    - *The exact measures:* a `load` of 10,000 functions into an empty store needs 10.8 % fewer instructions, a new statement in a test with 110 closures 7.2 %, a new own `getproperty` beside 1,000 open uses 1.9 %, and the first
      build of the compiler 0.8 %. No row is worse by more than its step.
    - **Rejected: one hash in the place of two for each stored text.** It gave no gain that the measure could show.
    - *Not repaired:* the plan of the tests needs 5.6 s, most of it for the order of the methods, which another branch repairs. The first edit that brings a central error and the first `test` after a new start get no gain.
    - `NumberMap.gl` moved from `server/` to `compiler/`, because the search for callers is a part of the compiler, which also runs in Julia.
  - *The types of a key press and of a draw,* measured on 2026-12-26 with the converted editor as an executable. One draw of the whole editor asks the run process for 45,400 types, and one key press for 2,000. Only 2,030
    questions of the draw need work, because the last types answer the others. 239 of them read the list of all types. So another table for the made types gains nothing.
    - *Two types at each place of the last types.* Two groups of runs of one executable needed 2.45 to 2.47 G and 2.54 G instructions for the same 8 draws and 50 keys. The slow runs, 6 of 12, made 176,000 to 186,000 types, and
      the fast ones 17,000 to 23,500. A place follows from an address, and the system gives other addresses to each run. In the slow runs two types of one loop had the same place, and each one pushed the other one out. With two
      types at each place, 12 of 12 runs need 2.43 to 2.45 G and make 941 to 1,992 types. The table has 10,240 bytes more, which are empty at the start, and a file does not grow by them.
    - *The table of the selections is not the cause.* It had 0.16 to 0.47 further steps for each look up in 7 runs, which is less than 1 % of the instructions.
    - *For the exact measures:* they run with fixed addresses, so each one gives the same number each time. But a change of the code can move an address. With one type at each place, a program that makes types could need 3.5 %
      more after a change that has nothing to do with it.
  - *What remains of a draw,* measured on 2026-12-26 with the hash of decision 218, a direct read of a field in the converter and two types at each place. The editor needs 7.5 ms and stock Julia 4.0 ms, without the walk of the measure.
    2.4 ms are fields whose place only the run finds, 0.9 ms are methods that the run selects, 1.2 ms are the code of the program, 0.6 ms operations on open values, 0.6 ms tuples and structs, and 0.5 ms types.
    - *How often a type stays the same:* a draw asks the common table 288,636 times from 877 places of the code, and 94.9 % of these look ups find the same types at the place as the last time. For a key press these are 15,452 look ups, 594 places
      and 94.2 %. The look up itself is about 1.7 ms of a draw. So one remembered type for each place would answer almost all of them, which gives about 1.6 ms.
    - *What exact codes would give,* counted on 2026-12-26 in stock Julia, which has exact codes for its arguments. The same draw still finds 28,557 calls and 11,549 reads of a field in the run, so about 86 % of the look ups of Giulia go away.
      In the run of 1,000 keys and 200 draws, 1,625 of the 7,241 methods of the converted program have a code, with about 3,800 lists of argument types together, and 902 of them have one list. Julia compiled 1,913 codes, and the others are
      inside their callers. The executable has 17,174 functions, so the lists are at most 22 % more. Estimates with the walk of the measure, not measured: a draw needs 8.0 ms today, about 6.4 ms with a remembered type, and about 4 to 4.5 ms with
      exact codes, and 4.3 ms in stock Julia. The estimate for the exact codes holds only when each method can have them, also one without a type parameter. By decision 2 of section 2 it can not
      ([section 20](#20-what-the-design-of-step-5-starts-from)).
    - *A remembered type is no question of this plan any more.* The exact codes of step 5 take its place. With them it helps only the 40,000 look ups that stay, about 0.2 ms of a draw. **The owner** approved on 2026-12-26 that the design of step 5
      starts after the lands of the converter, of the JSON window and of the comparison command.
    - **Rejected: the size and the alignment of the parts of a tuple in a table.** One draw computes them 163,000 times. A table with 1,024 types saves 0.7 % of the instructions of a draw, and one with 128 types nothing, because each eighth look up
      misses it. No run shows a shorter time.
    - **Rejected: short ways for the frequent operations on open values.** Of 55,000 operations of a draw, 48,000 are the read of an element, `length`, `ncodeunits` or `push!`. A short way for each one saves 1.2 % of the instructions, and no run shows a
      shorter time. Most of the work is the type of the value and the memory for the result, which each way needs.
  - *A field of a struct with type parameters,* from the session of the compatibility: a server refused `holder.size` with `holder::Holder{T}` in a general code. The text knows the struct, so the use has the number of
    the field, and the general code knows only the open type `Holder`. A program without numbers does not have the fault, so only a test with a server shows it. The use keeps its number, and the run finds the field by its
    name of now (`names_open_field`). **Rejected: the name in the place of the number in a general code.** The code then has the old name after a new name of the field, and each run of it ends.
  - *A name that is a value,* as in `getfield(item, name)`, had no row in the record of a test. A row with a number above the limit of the slots stays away, because such a number is a type that the run made. The bytes of a
    name are such numbers too. So a kept result stayed after a new name of the field. `FieldNameServerTest` shows it, and it was not in the list of the near tests of this branch.
  - *`new(value)` in a method `Box{Int}(value)` of a struct without type parameters* ended the compiler, because it asked for the fields of a type that does not exist. It now asks first if the types in the braces fit the
    struct, and the head of the method has the error. The random programs of `QueryTest` found it.

  Since these faults, the near tests of this branch are all test files without `CloneTest`, `SelfCompileTest`, `ManyAgentsTest`, `SeedTest` and `LandTest`, which the large runs have.

  The session of the coordinator asked for one more form on 2026-12-24, because about 400 structs of the editor wait for it: a constructor that calls `Held{T}(value)` with a value of the type `Any`. "A constructor calls a type in
  braces with a value whose type only the run knows" of `MadeTypeTest` compares 456 such calls with stock Julia, for the `T` of the constructor, the `T` of the method around the call, and an exact type.

**What part 3 does not do:** the record of a test with a type that only the run made, and an instance and its update, are part 5. Until then, a test that makes
a type is not kept, and it runs again at each request.

**Each kind of run says what it can not do,** checked on 2026-12-24. The points are decisions of the assistant:

| The run | A type that no code of the run names |
|---|---|
| a test, a call, a profile, an executable | the run makes it, because the program never changes in this process |
| a request of an instance, a program of `giulia run` | the run ends with "not in the language yet"; a request changes no variable, and a program keeps its last state |
| the run for `explain` | it ends there too, and the `note` of the report says that the run stopped before the end of the test. This run holds two programs, and a type can have another layout in each one. Part 5 has the full report |

- *An executable was planned for part 5.* Only one line of the run process refused the types, so it comes now. *Rejected:* a message at the build, because the values of the command line decide which types the run makes.
- *The reason of the end of an executable named an exact code with its slot,* such as `put!(Queue{#1}, #1) where {Int}`. It has the text of the servers now: `put!(Queue{T}, T) with T = Int`.

### The steps of part 4

Written on 2026-12-25, before the code. It follows "Types and symbols that select a method" above. The number of the steps is fixed: six, and step 4.7, which the owner added on the same day. The owner said on that day to start this part, and that the rest of
step 3.6 waits until after the JSON editor. Each point here is a decision of the assistant.

**What the editor needs,** counted in its text on 2026-12-25 without the code that the macros make. The converter counts the methods that wait for a form.

| Step | The form | In the text | What waits for it |
|---|---|---:|---|
| 4.1 | `new{typeof(a), typeof(b)}(a, b)` | 1, in the macro of the documents | 691 of the 2,980 structs: each document of the editor, so also the JSON document |
| 4.2 | `::Type{Label}`, `::Type{<:Item}`, `::Type{T}` as the type of an argument | about 400 | 589 methods, 316 of them only for this form: the insertion of a document, the backends, the settings |
| 4.3 | `::Val{:dark}`, `::Val{K}`, `Val(name)`, `Val{:dark}()` | 309, 48 and 70 | the wrappers of an editor, the marks of a document, the steps of a reference, the icons |
| 4.4 | `Vector`, `Box` and `Type` as values, `K{Int}` with a variable `K`, `get_type_without_braces` | 51, 7 and 21 | the copy of a document, the types of the cells |
| 4.5 | a type as a function: `T(value)`, `type(value)`, `map(Label, texts)` | 33, 12 and about 10 | the change of a value into the type of a field, the insertion of a document |

- [x] **Step 4.1: `new` with types that the run computes.** *Done when* a struct with the constructor `Pair2(a, b) = new{typeof(a), typeof(b)}(a, b)` gives the same value and the same type as stock Julia, with exact values and
  with values of an open type, and each place of the text (the printer, the uses, a new name, a merge) knows the form.
  - *What stands in the braces:* a written type, the name of a type parameter, or `typeof` of a variable. Each other computed type stays an error, as the design says, and only `new` takes `typeof` there.
  - *No new kind of node:* the parser makes a `NODE_VALUE_CALL` of a `NODE_PARAMETERS` for `new{typeof(a), T}(a, b)`, and the tree keeps it. So a variable in the braces is a name in the tree, and a new name of the variable
    changes it. *Rejected:* the text `new{typeof(a)}` as a name, as `new{T}` is one, because no name of a variable may hide in a text. *Also rejected:* a kind of its own, because the two kinds together already say the form.
  - *With exact types there is no new code:* where the checker knows the type of each variable, `new{typeof(a)}(a)` is `new{Int}(a)`.
  - *With an open value,* the code writes the type of the value into a list, and the form of the type names the places of this list, as the form `Vector{T}` names the types of a selection in a general code. For the checker, the type
    in the braces is an unknown type such as `#typeof:a {Any}`, and a message shows it as `typeof(a)`.
  - *The run process has one new entry,* `make_computed_type`, which takes the count of the types. The entry of the general codes reads 8 types, and 96 of the 605 documents of the editor have more than 8 fields (33 at most).
  - *The type for the checker* is the open type of all values that it can be: `Pair2`, or `Pair2{Int}` when only the second type is open.
- [x] **Step 4.2: a type that selects.** *Done when* random methods with `Type{…}` at their arguments select the same method as stock Julia, with a type in the text and with a type that only the run knows.
  - *The type of a type in the text is `Type{Label}` in the slot of a call,* and each place that holds the value has the type `DataType`, as now. So `f(Label)` asks for the selection of `f(Type{Label})`, and a method `f(type::DataType)` keeps
    its one code. The functions of the language get `DataType`, as now.
  - *A variable of the type `DataType` leaves the selection to the run only when it must:* the selection of `f(DataType)` gets one more last line, `select f(DataType)`, when a method with a `Type{…}` can take the value. The call is then
    `select f(DataType)`. The line is part of the answer of the question for the selection, so a new method of `f` checks a caller again only when this answer changes. `hasmethod` and `invoke` with the type `DataType` do not read the line.
  - *A type parameter gets the type itself:* `f(::Type{T}) where {T}` has the exact code `f(Type) where {Label}` for `f(Label)`. A type parameter that is the type of the argument gets `DataType`, as in Julia: `f(x::T) where {T}` for `f(Label)`.
  - *In the body,* an argument with the type `Type{Label}` has the type `DataType`, and one with the type `Type{<:Item}` the open type `Type`, because its value can also be a type without its braces.
  - *In the run,* the key of a value that is a type is the address of its description with a mark, but only when a method of the function has a `Type{…}`. The code reads the address from the value itself, so this key needs no entry of the
    run process and no branch. A function without such a method makes no row for each type. The match and the record have the own number of the type with the same mark, and read it as `Type{…}` with this type in the braces, below
    `DataType` and `Type`. *Rejected:* a type `Type{Label}` with a number and a description of its own, because a run whose program can change makes no type.
  - *`Type{…}` is the type of an argument, and also a part of a union there.* As the type of a field, of an element, of a variable, of a keyword and of a result, and behind `isa`, it stays refused, because the editor has none.
  - *The random comparison* `type-parameters` compares these calls with stock Julia: 6 rounds with the seeds 1000 to 1005 have 1,437 selections in the run with a type among the values, and no difference.
- [x] **Step 4.3: `Val`.** *Done when* each form in the table gives the result of stock Julia, with a symbol in the text and with a symbol that only the run knows.
  - *All values of `Val` have one type with one layout,* 8 bytes that hold the symbol, the whole number or the `Bool`. `Val{:dark}` is the type of such a value only in the slot of a call and at an argument of a method, as `Type{Label}`
    is in step 4.2, and each place that holds the value has the type `Val`. So `Val(name)` with a symbol that only the run knows makes no type, and a run whose program can change needs no exception. *Rejected:* a type with a number and a
    description for each `Val{:dark}`, because about 60 of the 70 calls of `Val` in the editor have a symbol that only the run knows, and the methods with `::Val` exist for the symbols without a method of their own.
  - *The 8 bytes are the key of the selection:* the mark of step 4.2, two bits for the kind, and the address of the symbol, the number or the `Bool`. A number that does not fit in the 59 bits that stay stops with a message.
  - *A type parameter with such a value* is this value in the body: `get_color(::Val{K}) where {K} = K` gives the symbol. An exact code has it as a literal. A general code gets the 8 bytes from the selection and gives a value of the type `Any`.
  - *`hasmethod(f, Tuple{Val{name}})` with a variable* asks for the value `Val(name)` in the run. The editor has 5 of them.
    - *A written `Val{:dark}` beside `typeof(x)` of an open value* ended the process (fault 142): the code read the value from the types that the selection of the code found, also for a literal. `write_val_in_braces!` gives the 8 bytes for
      both, and a function without a method with `Val{…}` gets the type number of `Val`.
    - *`Val`, `Type` and `DataType` in the `Tuple`* fit `::Val{K}` or `::Type{T}` only when nothing else says something about `K` or `T`, as in Julia (fault 144). The match in the run knows it, and the compiler sends such a question there.
      The same rule holds for `typeof(x)` when `x` is a type (fault 146). The comparison with stock Julia has 1,820 questions with an open value and 765 with known types, without a difference.
    - *Limit: an `invoke` with `Val` itself or with the type of a type* (fault 145). The run process selects an `invoke` by the value, so `invoke(f, Tuple{Val}, theme)` took the method for `Val{:dark}`, and Julia takes the method for `Val`.
      The checker refuses such an `invoke` when only the run can select and a method has a `Val{…}` or a `Type{…}`. The selection by the written type comes with the `invoke` of a value of an open type, after the JSON editor.
  - *Refused:* `Val{…}` as the type of a field, of an element, of a variable and of a result, `Val{:dark}` and `typeof` of a `Val` as a value, and `Val` of a value of another type. The editor has none of these.
  - *Also refused:* a type parameter that is the type of a `Val`, as `T` of `f(x::T)` for `f(Val(:dark))`. It is `Val{:dark}` in Julia, and the type of the value is `Val` here. So two different values would fit `f(x::T, y::T)`.
  - *The random comparison* `type-parameters` has random methods with `Val` too. `compare_val_selections` gives no difference for 1,136 calls with the seeds 1 to 3. [Decision 228](../../documentation/design/architecture-decisions.md#228-all-values-of-val-have-one-type-with-8-bytes-and-these-bytes-are-the-key-of-the-selection)
    has the design, and `test/ValTest.jl` compares each form with stock Julia.
  - *Cost for the compiler* against the step for a union: 0.31 % more instructions for the fixed source, 0.41 % for its own source, and 0.58 % for a round over its own source.
  - *Fault 127 is repaired with this step:* a tuple type as a value kept a member of a union below another one, so `string(Tuple{Union{Item,Label},Int})` had another text than in Julia. The compiler refuses such a value now with the type to
    write, and the run ends when only it knows the member.
- [ ] **Step 4.4: a type without its braces as a value.** `Vector`, `Box`, `Type` and `NamedTuple` as values have the type `UnionAll`, as in Julia (fault 54). `K{Int}` gives the type `Box{Int}` when the variable `K` is `Box`, and
  `get_type_without_braces(Box{Int})` gives `Box`. *Done when* the questions about a type, `isa`, `===` and the print give the results of stock Julia for these values.
  - *The first part, before step 4.3:* `Box`, `AbstractBox` and `Vector` as values, because the cells of the editor need them for `_get_cell_kind(::Type{<:ReactiveCell}) = ReactiveCell`. `NamedTuple` came with fault 54
    ([decision 229](../../documentation/design/architecture-decisions.md#229-namedtuple-as-a-value-has-the-type-unionall)).
  - *No new form of a value:* such a type has a description already, for `isa` and for the selection, and the value is its address. The description says now also whether the type is a struct and whether its values can change.
  - *`supertype(Box)` with a type above that leaves a type parameter open too* ends the run or is an error of the edit, because Julia compares two such types by the names of their type parameters. The editor reads the types above a document type
    without its types in braces in two places, `is_domain_placeholder` and `_format_help_supertypes`, and there `Base.unwrap_unionall` comes before `supertype`. So this question belongs to the second part.
  - *The fields of `Box`* (`fieldnames`, `fieldcount`, `hasfield`, `fieldtype`) are refused, because the type of a field can be a type parameter there. The macro that declares the views of a document
    asks `fieldnames` of a document type without its types in braces (`_find_child_view_fields`), so the names and the count belong to the second part.
  - *The second part, after step 4.3,* has first only the forms that a key press in the JSON editor uses. The converter named them: `Base.typename(T).wrapper` in 4 methods, and `K{T}(value)` with a type parameter `K` that stands for
    the name of a cell type, also in 4 methods.
    - *A type parameter as a value in a general code has the type `Type`,* and not `DataType`, because it can stand for `Label`, for `ReactiveCell` or for a union. So `make_cell(K, value)` selects the method for `Type{ReactiveCell}`, and
      `T isa DataType` has its answer. Before, the run ended for `ReactiveCell`.
    - *`K{T}(value)` gets no form of its own yet.* The converted text calls a function with one method for each cell type, such as `make_cell(::Type{ReactiveCell}, ::Type{T}, value) where {T} = ReactiveCell{T}(value)`. A probe with
      3 cell types and 156 calls gives the results of stock Julia. A type in a variable with braces behind it belongs to step 4.5, because its main use is the call.
    - *`get_type_without_braces(T)`* gives `Box` for `Box{Int}`. The name `get_type_family` of the table is a function of the compiler, which is a program of the language, so the language can not have it. A tuple type, a `Ptr{T}` and a
      union have no answer yet.
    - *A call of a type in an untyped variable,* such as `type(value)`, ends the run until step 4.5 gives it. Before, it threw a `MethodError` that a `catch` takes, and Julia makes the struct.
    - *The merge with the own lists and the ranges:* a value in braces has one word in the compiler and in the run process, for `Val{3}` and for the number of dimensions of `AbstractArray{T,1}`: `make_val_word` writes it and
      `is_part_value` tests it. An executable counts `Symbol`, `Int` and `Bool` as made when the program makes a `Val`, because a method with `::Val{K}` gets the value as `K`. In such a method, `getproperty(value, K::Symbol)`
      needs the `::Symbol`: the check of the method alone does not know what `K` is.
    - *The merge with the lists in a call:* `f(items...)` takes a `Val` and a type as elements, and a `MethodError` of such a call names them as Julia does, such as `::Val{:dark}`. A list whose count only the run knows still
      has no call of a method with a type parameter or with an argument for one type, and the compiler says so.
    - *A type parameter that stands for `Type` or for `Val`* (fault 139) has the type `UnionAll` as a value. Before, `T isa DataType` gave `true`. `supertype(T)` and `get_type_without_braces(T)` end the run for `Type`, because the answer
      of Julia is `Core.AnyType`, which the language does not have. `Type` as a value in a text still waits for the part after the JSON editor.
    - *Two files that only GitHub runs* had an old text about `Val`: `TestProgramTest` expected that `hasmethod(f, Tuple{Val{:a}})` is refused, and the fixed text of `ReaderProgramTest` used the `K` of `Val{K}` as a type. Both have
      the rule of step 4.3 now. A branch that changes the checker or the reader runs these two files before its land.
    - *Cost for the compiler* against step 4.3: 0.38 % more instructions for the fixed source, 0.00 % for its own source, and 0.04 % fewer for a round over its own source.
    - *A type with only its first types in braces,* such as `CellList{Int}` for a `CellList{T,C}`, is a value too. The owner decided it on 2026-12-25, because 6 tests of a key press in the JSON editor stop at it: a document checks its
      fields against such types. Decision 229 said that the editor has none, and that was wrong. The value is the address of the description that `isa` uses, so only the check changed (`gives_first_types`). Refused are a type with a limit in
      its braces, and one whose open type parameter has a limit that names a given type. A comparison with stock Julia has 1,072 calls. The run now skips the name `CellList` in the types above `CellList{Int}`, so
      `supertype(CellList{Int})` gives `AbstractList{Int}`.
    - *A crash that this comparison found:* `get_type_without_braces(T)` with `AbstractVector{Int}` as `T` ended the process with signal 11, because the name of the abstract types of the arrays has no description at its number. The run
      ends with a message now.
    - *Each executable grew by 32,768 bytes,* 10 to 12 %, because the text of a `MethodError` can have `Val{:dark}`, and the print of a symbol brought its tables of 26,896 bytes along. The run process reads the small tables of the print in the
      language now, 3,648 bytes, so an executable grows by 8,192 bytes. A comparison of the old and the new functions with 150.9 million texts has no difference.
    - *Known limit: a kept type after an edit of the type parameters* (fault 162). An instance keeps `kept = CellList`, an edit gives the struct `CellList` one type parameter more or less, and `giulia update` accepts it. Then `kept == CellList`
      is `false`, and a call with `kept` selects another method than one with `CellList`. `main` has this fault for a struct that gets its first type parameter. A type with only its first types in braces adds two forms of it. The owner
      decided on 2026-12-26 that this work lands with the known fault.
  - *`Type`, `AbstractVector` and `AbstractMatrix` as values* have the type `UnionAll`, after step 4.5. The value is the address of the description that `isa` uses, as for `Box`. They also stand in the
    `Tuple{…}` of a `hasmethod` and of an `invoke`, together with `Type{Label}` and `Type{<:Item}`. The type of a field with the type `Type` is `Type`, so `fieldtype(Mark, :kind)` has its answer. `Type{Label}` and `Box{<:Item}` as values
    stay refused, because no number of a type stands for them ([decision 227](../../documentation/design/architecture-decisions.md#227-a-type-in-the-text-of-a-call-has-the-type-typelabel-and-only-a-function-with-such-a-method-selects-by-a-type-in-the-run)).
  - *After the JSON editor:* the repair of fault 162, `fieldnames`, `fieldcount` and `hasfield` of `Box`, the types above `Box`, and `string(T)`, `typeof(T)` and `Any[T]` in a general code.
- [x] **Step 4.5: a type as a function.** `T(value)`, `type(value)` for a variable, and a type as an argument that is called, as in `map(Label, texts)`. *Done when* each one gives the result of stock Julia for a struct with own methods, for a
  struct with only its default constructor, and for a type of numbers.
  - *Way of the user on 2026-12-30: the run selects the constructor by the type and its arguments.* [The design](#the-design-of-step-45-a-type-is-a-function) stands below.
  - *Built on 2026-12-30 on the branch `type-as-a-function`,* after the word of the user about the size of an executable. The user approved the land and the push
    on 2026-12-30 at 21:59, together with the branch `invoke-as-in-julia`, with the sizes and the measures [below](#what-the-build-found).
  - *Proposal of the assistant on 2026-12-25: after the JSON editor.* The converter found 6 methods of the 950 of a key press that call a type in a variable, and each one has a spelling without this step. Four make a cell, with one method
    for each cell type, as in step 4.4. Two copy a document with `base(arguments...)`, where the converter writes `make_from_values(::Type{<:TextLeaf}, values::Vector{Any})` beside the constructors of each document, and one makes an empty
    document with `T()`. One method stands in two of these groups. A probe with 507 calls of such methods gives the results of stock Julia.
  - *`base(arguments...)` also needs a call with a list,* `f(items...)`. The session "Giulia plain tuples" built it on a branch of its own, which lands before this step ([the values of Julia](the-language-gets-the-values-of-julia.md)).
- [x] **Step 4.7: a union as a value, before step 4.3.** The owner decided on 2026-12-25 to add this step and to do it before `Val`. *Done when* `Union{Nothing,Int}` as a value gives the results of stock Julia in the text and in the run:
  the value itself, `typeof`, `===`, `<:` on both sides, `value isa T` with such a `T`, the print, and the selection of `f(::Type{T}) where {T}`, `f(::Type{<:Item})` and `f(::Type)`.
  - *Why:* each constructor of a document checks its fields against a declared type, which is often a union: `_check_constructed_field(document, :selection, cell, _get_cell_layout_value_type(Union{Nothing,Reference}))`. The converter counted
    the definitions that one key press in a JSON document needs: 23 of the 127 structs wait for this form alone. 213 methods of the whole editor name a union, a computed type or a type without its braces as a value.
    Only 2 of the 556 methods of the key press wait for `Val`.
  - *One method of the editor* reads the parts `T.a` and `T.b` of a union and makes a union of two types that only the run knows (`_get_cell_layout_value_type(T::Union)` in `DocumentMacro.jl`). `Base.uniontypes(T)` and `x isa Union` stand
    in the help tree, in the list of the domains and in the memory graph, which no key press needs.
  - *Built* with [decision 245](../../documentation/design/architecture-decisions.md#245-a-union-as-a-value-has-the-type-union), the language document and `test/UnionValueTest.jl`, which compares about 1,600 calls with stock Julia. It is
    on `main` since 2026-12-25.
  - *A union with a member below another one,* such as `Union{Item,Label}` with `Label <: Item`, is refused as a value, in the text and in the run. Julia leaves out the
    member below, and Giulia does not do this yet. The message gives the type to write.
  - *`Union` is a plain type now,* right behind `UnionAll` in the list of the fixed names, so `Any`, `Vector` and `Ptr` have the next numbers. A block that selects by a type has three numbers before its methods.
  - *`Union{Nothing,T}` in a general code has the type `Type`,* because it is `Nothing` when `T` is.
- [x] **Step 4.8: at most 8 types inside each other, in place of 5.** The owner decided it on 2026-12-25: "yes, raise the limit to 8 and land it after entry 5". *Done when* a dictionary such as the field `recent_repaints` of the window
  gives the results of stock Julia. The changes:
  - **The reason:** this field has 6 types inside each other, so `delete!(backend.recent_repaints, id)` was refused, and with it the function that draws each frame. It is the deepest of about 3,350 written types in the source of the
    editor. The library puts such a type into 2 more: `keys` of a dictionary of these dictionaries makes `KeySet{Int,Dict{Int,Dict{Symbol,…}}}` with 8.
  - **The cost:** nothing for a program without a method that calls itself with a larger type. With such a method, the count of the codes at the limits 5 and 8 is 5 and 8 for one call, 31 and 255 for two calls, and 121 and 3,280 for three.
    Two type parameters with three calls, of which one changes their places, give 682 and 43,690, which no normal program has. 255 codes need 1.1 s with one type parameter and 1.6 s with two, with their machine code.
  - **Known limit: the count of the exact codes of a method has no bound** (fault 169). It grows with the power of the depth. The times are single runs of `set` with one method that calls itself with larger types:

    | Limit | Such calls in the method | Exact codes | Time of `set` |
    | --- | --- | --- | --- |
    | 5 | 3 | 121 | 0.6 s |
    | 5 | 6 | 1,555 | 19.9 s |
    | 5 | 9 | 7,381 | more than 100 s |
    | 8 | 2 | 255 | 0.7 s |
    | 8 | 3 | 3,280 | 31.7 s |

    With two arguments and four such calls, the limit 8 gives 65,025 codes, and the process of the request ends at 4.4 GB. Only this process ends: the branch and the store stay, and the next `set` works. So the fault is older than the
    limit 8, which makes it easier to reach.
    **The place of the time:** for the last row of the table, one process of the request works for the first 12 s on one processor. After that, processes make the machine code, and 91 % of the samples of the busiest one are in LLVM. The
    compiler alone, which checks the same program from a file, needs 4.7 s. So most of the time belongs to the machine code of each exact code, and a smaller part to the server. No sample of the first 12 s was taken.
  - **How far real programs are from it:** in the key press program of the editor with its library, `Dict{K,V}()` has the most exact codes, 27. 650 methods have about 1,400 exact codes together, and 3 of these have 6 types inside each
    other. The compiler has no type parameters. The owner decided on 2026-12-26 that this work lands with the known fault.
  - **For after the JSON editor, with the rest of step 3.6:** a call above a smaller depth goes to the general code of the method, and a method that calls itself gets a wider type, as in Julia. Only the second one bounds the count. Today a
    call reaches a general code only when it selects its method in the run, and a general code still refuses some forms.
  - **For after the JSON editor:** a warning at the definition of a method with many exact codes, which names the count and the largest type.
- [x] **Step 4.9: `===` of two structs with a field of an open type (fault 161).** The owner decided it on 2026-12-26: "yes, build 161 and land it with entry 6". *Done when* such a struct is a key of a dictionary with the
  results of stock Julia. The changes:
  - **The reason:** the window of the JSON editor has dictionaries whose key is `PaintKey(text::String, paint::Paint)` with an abstract type `Paint`. The search for a key asks `===`, and the compiler refused it for each struct with a field
    of an open type. The first new key passed, and the next one with the same hash stopped the run.
  - **The machine code** calls `is_same_value` of the run process for a field of an open type, as it does for two values of open types. The run process had this function, so it does not change. `hash` has the number of such a field from
    `objectid`, which also asked the run process already.
  - **The fact `exact_types`** is a no for such a comparison, because its cost depends on a type that only the run knows.
  - **The random programs** compare such structs now. They left them out before.
  - **The checks** on 2026-12-26: [StructIdentityTest.jl](../../test/StructIdentityTest.jl) compares each two values of 8 kinds of structs with stock Julia, and uses such structs as keys. 34 near files pass, and 6 rounds of `language` give
    no difference.
  - **Two differences that the comparisons did not expect.** The new form in the random programs gives each seed another series of edits, and the first run on GitHub found two programs that `main` can make too:
    - `proof` seed 1003: a field that a `new` leaves empty, whose type is a struct with a field `Union{Nothing,Int}`. The language throws an `UndefRefError` for a read, and Julia gives a value, as
      ["A field without a value"](../../documentation/package/compiler/language.md#a-field-without-a-value) says. `keep_empty_fields!` of [JuliaComparison.jl](../../test/JuliaComparison.jl) now loads such a field
      into Julia as a union with a type without a value. Julia then keeps an address and throws too, so no test is left out.
    - `programs` seed 1019: an edit changes `1:ncodeunits(text)` to `0:ncodeunits(text)`, and a step throws a `BoundsError`. The comparison now asks that the process names the fault `stopped` for the same step.
  - **`ProofTest`** has the seed 3364, because its old seed made no move of a function and no start of the server any more.
- **The measures of steps 4.8 and 4.9,** with the dictionaries whose keys are tuples, on 2026-12-26: the exact run of 8faf19209 has 103 rows.
  - Two rows are beyond their step, and both are below 1 %. A round of `CompilerRounds` needs 0.70 % more instructions, and the report of a failed test with 10,000 functions 0.51 %. The rows have the reasons.
  - One row is better: the first build of the compiler compiles 3,186 functions in place of 3,189.
  - Two counts of `main` are 3 to 4 % above their records and below their steps: `show main wrap` with 1,849,268 instructions (3.27 %) and `show main wrap State work_1` with 2,636,781 (4.33 %). Ten exact runs of other commits on
    2026-12-25 have 1,830,798 to 1,852,769 and 2,610,904 to 2,633,012, so these two steps did not make the difference.
  - Three rows of memory are 24 to 264 kB above their records and below their steps. They had these values on 2026-12-25 too, or they move by this much between two runs of nearly the same code.
- [x] **Step 4.10: the fields with a fixed size stand first in a struct that can change** ([decision 259](../../documentation/design/architecture-decisions.md#259-the-fields-with-a-fixed-size-stand-first-in-a-struct-that-can-change)). It is
  built on the branch `fixed-field-places`. The owner approved the build on 2026-12-26 at 09:13, and the land at 10:10 ("yes, land the field order when all conditions hold"):
  all tests and all 52 random comparisons pass, and no exact number is more than 2 % worse than on `main`. It does not depend on the steps 4.5 and 4.6.
  - [x] The compiler, the server and the run process have the order. The rule is in `list_last_fields` of `compiler/Layout.gl` only.
  - [x] An open use reads and writes a field with a fixed place without the run process.
  - [x] The tests, with the update of an instance whose struct gets other places. Seven planted faults, one for each place that uses the order, are all found: in the compiler, in the run process, in the comparison of two runs and in the
    update of an instance. The first run missed the size of an object for the bytes of a call, and a test for it came after that.
  - [x] The draw before and after, with the same walk as for the 8.0 ms, and the count of the look ups again. Two executables of the same text, one with the compiler before the change and one after it, ran on 2026-12-26
    in turn on one machine with other work. The least time of 9 runs of a draw is 7.15 ms in place of 8.23 ms, and in a second trial 7.07 ms in place of 8.36 ms. Stock Julia needs 4.3 ms.

    | What a draw asks for | Before | After |
    |---|---:|---:|
    | all look ups | 288,636 | 177,904 |
    | a field of an object of a known struct or abstract type | 142,298 | 31,566 |
    | a field of an object of the type `Any`: 32,462 of them in the two closures of the converter | 43,388 | 43,388 |
    | a method | 86,013 | 86,013 |
    | the others | 16,937 | 16,937 |

    Of the 31,566 look ups that are left, 13,048 ask for the `value::T` of a cell and 14,952 for the fields `index`, `keys` and `values` of a set or of a dictionary. The functions of the library take a `StoredSet` or a
    `StoredDict`, and `index` stands first in an `IdSet` and second in a `Set`. So a fixed place in each struct does not give one place for the abstract type.
  - [x] The exact measure against the record of `main`. 19 rows have a new record: 16 files are 4 kB larger, at most 1.5 %, because the code of the run process goes over one more page. The rename of a field with 1,000 open uses has 1.6 %
    more instructions than on `main`, a round of the compiler in the language 0.6 %, and the first build of the compiler has ten more functions.
  - **The row "an edit of an older program, 1 edits by others" has two values,** about 173.5 and 179.5 million, and the exact run gave the higher one, 3.5 % over the record. Three more runs on each tree gave both values on `main` (173.4,
    179.5 and 179.4) and on the branch (173.7, 173.5 and 179.5). So the branch does not make it worse, and the record stays. What decides between the two values is not known.
  - [x] The size of each struct of the editor that changes. Of its 132 structs that can change, 11 have type parameters, and only `ReactiveCell` gets another order: `value` goes behind the seven other fields. `compute_fields_size` of
    the compiler gives 40 bytes for the fields of a `ReactiveCell{Any}` in both orders. The ten others keep the order of the text.
  - **An instance ends with its server,** so no instance meets the compiler of another version of Giulia. The danger is in one version: `has_same_fields` compared only the names and the types of the fields. After an edit from `value::T` to
    `value::Int`, a `Cell{Int}` has the same names and types and other places. The update now compares the places too.
  - **The comparison of two runs** (`runtime/Comparison.c`) computes the places itself, so the server sends it the order.
  - **The code of a traced run writes at the fixed place too,** and tells the comparison about the write with the type number of the object. The first version let the run process write in this code only. Then `explain` ended with
    "the process does not have the names of the fields", because the server takes the names from the normal code, which names no field. The new test of `explain` found it.
  - **The server in Julia took a struct type without its type parameters,** such as `Cell`, as an exact struct, and each `explain` with such an argument ended with a crash of the run process. This fault does not come from this
    step. `src/Explanation.jl` now has the rule of the server in the language, because the new test runs with it.
  - **The second change of this approval,** the type `_Dependency` in two closures of `_remove_repeated_dependencies!`, is a change of projectured-julia. It takes away 32,461 look ups and 0.42 to 0.50 ms of a draw, and only these two lines of the converted text differ. The owner approved its land on 2026-12-26.
  - **What the tests of the kernel of projectured-julia wait for,** measured by the session of the converter on 2026-12-26 with `main` 19dfe50c1. 456 of the 656 test sets of its goal pass, and 30 of the others name first a
    call that selects its method in the run. A second cause can stand behind the first message.

    | Tests | The form | An example |
    |---|---|---|
    | 9 | a struct that leaves a type parameter open, as the type of an argument | `_declared_value_types(Type{<:…})`, `copy_fields_by_kind` |
    | 7 | `T(value)` with the type parameter `T` in a call that selects its method in the run | `_make_limit(::Type{T}, limit::Real) where {T} = T(limit)` |
    | 7 | a tuple in the place of an open type, when the type parameter is a type in the method | `append!(Vector{NamedTuple}, Vector)` |
    | 5 | a constructor of a struct with type parameters, selected in the run | `ImmutableCell{V}` from `make_typed_cell` |
    | 2 | one message each | |
- [ ] **Step 4.6: the proof, after all other steps.** The forms of steps 4.1 to 4.5 and 4.7 in the random programs of `type-parameters`, `library` and `queries`, the documents, and the measures against `main`.

**What part 4 does not do.** `convert(::Type{T}, value)` as a method of the program is step 6 of [the operations](an-operation-is-a-call-of-a-function.md). `Type{T}` as the type of a field or of an element, and `where` in the
type of a value stay out. The exact code in place of the general code (the rest of step 3.6) comes after the JSON editor.

### The design of step 4.5: a type is a function

Written on 2026-12-30, before the code. The user agreed on that day to this way, with a text first: **the run selects the constructor by the type and its arguments, as it selects a method today.** Each other point is a proposal of the assistant. [Decision 335](../../documentation/design/architecture-decisions.md#335-a-type-that-only-the-run-knows-is-a-function) has the short form.

#### The problem

```julia
abstract type Item end
struct Label <: Item
    text::String
end
struct Size <: Item
    count::Int
end
function make_item(type::Type{<:Item}, value)::Item
    return type(value)
end
make_item(Label, "a")
make_item(Size, 3.0)
```

Julia gives `Label("a")` and `Size(3)`. `Label(value)` and `Size(value)` with the type in the text and an open `value` work in Giulia today. So only the way from the type to its constructors is missing. What Giulia says today, on `main` 3bbc29b29:

| The form | Today |
|---|---|
| `type(value)` and `type(; field = value)` with an untyped `type` | the run ends: "Giulia has no call of a type that only the run knows yet, and Julia has one" |
| `type(value)` with `type::Type{<:Item}` | the edit refuses it: "a call needs a function, type gives Type" |
| `T(value)` in the general code of a method | the run ends: "the type T in a call that selects its method in the run is not in the language yet". In an exact code it is right |
| `type(values...)` with a list, also when `type` is a function | the edit refuses it: "the call of a value with a list whose count only the run knows is not in the language yet" |
| `kind{V}(value)` with a type in the variable `kind` | the edit refuses it: "kind is a variable here" |

#### The forms

A call through `make(type, values...) = type(values...)` in stock Julia. The complete list has 105 calls, and the test of the build compares each one that the step has.

```julia
struct Title <: Item                        # own constructors
    text::String
    level::Int
    Title(text) = new(text, 1)
    Title(text, level) = new(text, level)
end
struct Entry <: Item                        # an own constructor beside the default one
    name::String
    size::Int
end
Entry(name::String) = Entry(name, 0)
struct Loose <: Item
    text::String
end
Loose(value::Int) = "no Loose: $value"      # a constructor that gives a value of another type
struct Box{T}
    value::T
end
Base.@kwdef struct Mark
    field::Symbol = :none
    level::Int = 0
end
```

| The type in the variable | The call | Stock Julia |
|---|---|---|
| with only the default constructor | `make(Label, "a")`, `make(Size, 3.0)` | `Label("a")`, `Size(3)` |
| the same, and a value that does not fit | `make(Label, 1)`, `make(Size, 3.5)`, `make(Label)` | `MethodError` of `convert`, `InexactError`, `MethodError` of `Label` |
| with own constructors | `make(Title, "a")`, `make(Entry, "a")`, `make(Entry, "a", 2)` | `Title("a", 1)`, `Entry("a", 0)`, `Entry("a", 2)` |
| with a constructor that gives another value | `make(Loose, 1)` | the text `"no Loose: 1"` |
| with type parameters, without its braces | `make(Box, 1)` | `Box{Int64}(1)` |
| with its braces | `make(Box{Int}, 1)`, `make(Box{Float64}, 1)`, `make(Box{Int}, 1.5)` | `Box{Int64}(1)`, `Box{Float64}(1.0)`, `InexactError` |
| a type of numbers | `make(Int, 2.0)`, `make(Int, 'a')`, `make(Int, "2")`, `make(Bool, 2)` | `2`, `97`, `MethodError` of `Int64`, `InexactError` |
| another type of the language | `make(String, UInt8[97])`, `make(Symbol, "a", 1)`, `make(Vector{Int})`, `make(Dict)` | `"a"`, `:a1`, `Int64[]`, an empty `Dict{Any,Any}` |
| an abstract type | `make(Item, "a")` | `MethodError` of `Item` |
| an abstract type of numbers | `make(Real, 1)`, `make(AbstractFloat, 1)` | `1`, `1.0` |
| a union | `make(Union{Nothing,Int}, 1)` | `MethodError` of the union |
| with keywords | `type(; field = :a)`, `type(; (field => mark,)...)` with `Mark` | `Mark(:a, 0)`; a wrong name gives a `MethodError` |
| with a list | `make(Label, ["a"]...)`, `make(Entry, (name = "a", size = 2)...)` | `Label("a")`, `Entry("a", 2)` |
| a type parameter | `T(value)` for `T` = `Float64` and `T` = `Label`, also in a method that has one code for all types | `1.0`, `Label("a")` |
| in a function that takes a function | `map(Label, ["a", "b"])`, `foldl(Pair, [1, 2, 3])`, `"a" \|> Label`, `(Label ∘ string)(1)` | `Label[Label("a"), Label("b")]`, `(1 => 2) => 3`, `Label("a")`, `Label("1")` |

A type is no `Function` in Julia either: `Label isa Function` is `false`. So an argument `action::Function` still refuses a type.

#### How a call finds the constructor

1. **The check changes little.** A called value can be a type when its open type holds `DataType`, `UnionAll` or `Type`: `Any`, `Type{<:Item}`, `Type`, and a type parameter `T` in a general code. The call is a `NODE_VALUE_CALL` as today, and its result has the type `Any`.
2. **A type gets the entries of a function with a name** ([decision 142](../../documentation/design/architecture-decisions.md#142-the-call-of-a-value-finds-its-code-in-the-description-of-the-type-of-the-value)): `called Label(Any)` for each count of values that a method of `Label` or
   its default constructor takes, one for `...`, and one for keywords ([decision 287](../../documentation/design/architecture-decisions.md#287-the-call-of-a-value-with-keywords-gives-them-as-one-tuple-with-names)). The code of an entry is that of the call `Label(value)` with an open `value`,
   which the language has today. So the choice of the method, the `convert` of the default constructor, the conditions of the struct and the text of a `MethodError` need no new rule.
3. **The entries stand in a block of their own, `calls Label`,** and not in the description of `Label`. Each program that holds a `Label` in an open place has the description, and few of them call the type. So a program without such a call keeps its code.
4. **The run process finds the block.** The call looks at the description of the called value, as today. The one of `DataType` has no list of calls, so the call goes to the run process, which refuses it today. There, a called type now finds its block, and the run process keeps the
   answer for the next call.
5. **A type in braces** such as `Box{Int}` in a variable has the entries of the family, `called Box{…}(Any)`. They get the type as one more value, as the call of a method of a type in braces does ([decision 174](../../documentation/design/architecture-decisions.md#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them)).
   So a type that only the run made, such as `Box{typeof(x)}`, has them too.
6. **A type of the language** such as `Int`, `Float64`, `String` and `Symbol` has one entry, the call `Int(value)` with an open `value`.
7. **An abstract type** has the entries of its own methods, such as `function Item(text::String)`. Without one, the call throws the `MethodError` of Julia. The abstract types of the numbers have a constructor in Julia, and `Real(1)` gives `1`. This step has it only where the language has the
   call by the name. Each other call ends the run with a clear text, as today, and never gives another value than Julia.
8. **A library function takes a type where it takes a function:** `map(Label, texts)`, `filter`, `foldr` and the others. The library has 25 arguments with `::Function`, and Julia refuses a type at some of them too. The build compares each one with stock Julia.

#### Which constructors a program needs

A run never waits for machine code, so each constructor that a call can reach is there before the start ([decision 309](../../documentation/design/architecture-decisions.md#309-a-test-can-wait-for-the-machine-code-of-a-function-and-set-names-only-a-missing-function-that-a-test-calls)). Without a call of an open
value that can be a type, no constructor comes in. With one, these come in:

| Where the type comes from | The constructors in the file |
|---|---|
| a type in the text as a value, such as `make_item(Label, "a")` and `Any[Label, Size]` | those of these types |
| `typeof(x)` and `get_type_without_braces(typeof(x))` with an open `x` | those of each type whose values the program can make |
| `fieldtype`, `supertype`, `subtypes` and each other type that only the run knows | those of each type with a description in the file |

- **The first row is a narrower rule than the one of [the plan of the executables](an-executable-has-only-the-methods-that-its-values-can-reach.md)** (section 4.2), which counts each struct with a description from the first such call on.
- **A test** has the same rule: it compiles the constructors of a type only when it can also reach such a call. The editor uses types as values at about 400 places, and most of them only select a method.

#### The size of an executable

The measure before the build has a small program with N types in its text as values, one call `type(value)` with an open `value`, and a stand-in for the new call that Giulia has today: a function value for each type, such as `value -> Label(value)`. It
needs the same entry and the same constructors. The column shows how many bytes more the executable has than the same program without the call, which has 343 to 366 kB.

| Types that can come | One field, only the default constructor | Two own constructors | A document with 5 fields and a check for 3 of them | A call with a keyword |
|---:|---:|---:|---:|---:|
| 1 | 2.4 kB (0.7 %) | 1.0 kB (0.3 %) | 17.0 kB (5.0 %) | 9.9 kB (2.9 %) |
| 2 | 3.2 kB (0.9 %) | 2.8 kB (0.8 %) | 18.7 kB (5.4 %) | |
| 10 | 12.8 kB (3.7 %) | 20.0 kB (5.8 %) | 31.4 kB (9.0 %) | 32.8 kB (9.5 %) |
| 50 | 40.3 kB (11.2 %) | 94.1 kB (26.0 %) | 98.8 kB (27.0 %) | 142.7 kB (39.4 %) |

- **Each type costs 0.8 to 2 kB more,** and 2.9 kB for a call with keywords. In the third column, 13 to 16 kB come one time: the text of an `ArgumentError`, which this program prints nowhere else. A type of numbers such as `Float64` costs 0.9 kB.
- **The branches that the converter writes today are not free either.** A function with one branch for each type costs 7.9 kB for 10 types of the first column, and 17.5 kB for 10 of the second one. So the new call costs 2.5 to 5 kB more there.
- **Not measured:** the run process gets the code that finds the block. My estimate is 1 kB. Each file has whole pages, so each executable can grow by 4 kB (1.2 %) one time, also without such a call.

**What keeps it small:**

1. **Only the types that can come,** as the table of the constructors above says. The numbers here have this rule already. Without it, each struct with a description would count.
2. **Only the entries that a call can use.** A call `type(value)` brings the entry for one value, and only a call with keywords brings the one for keywords. The description of a function has all entries, so this is better than today.
3. **A written limit** such as `Type{<:Item}` leaves out each type that is not below `Item`.

#### The type of the result

- **The result has the type `Any`,** also for `type::Type{<:Item}`. A constructor of Julia can give each value: `function Loose(value::Int) return value end` is a method of `Loose` and gives an `Int`. A better answer would need the results of all methods of all types below
  `Item`, and then each new type below `Item` checks each such call again.
- **`type(value)::Item` makes the type exact again,** and so does `::Item` as the result of the function around the call. The converter writes the second one already.
- **In an exact code, `T` is known.** `T(value)` is then the call by the name, with the type of its method and at the price of a normal call. It works today.

#### What the converter can delete

31 replacement methods wait for a type that only the run knows. "Giulia converter" counted them on 2026-12-30 on the branch `whole-executable`:

| What they wait for | Methods | After this step |
|---|---:|---|
| a call of a type | 15 | 13 go. `make_pred_document` also asks `hasmethod(T, Tuple{}, names)`, and `copy_fields_by_kind` stays until the check knows the names of the fields of a type without its braces |
| `K{V}` with a `K` that only the run knows | 6 | all go, when the step has `K{V}(value)` |
| `convert(type, value)` with a type that only the run knows | 10 | they stay. It is a form of its own |

- **The larger gain is the code that the converter generates.** The program of trial 3 has 895 methods of `make_from_values` and 544 of `make_from_names`, one for each document. Each one is a branch to the constructor of one type, and all of them go.
- **Trial 3 stopped at one such call.** Julia has `gutter_type(; (field => mark,)...)` in `_make_filled_gutter`. The converter writes two branches: the first one calls the generated method when `gutter_type` is a type, and the second one calls it as a function. Giulia f51725dbb refused the second branch: "(::Any)(; ...::NamedTuple) gives no value". A small program with the same
  two branches passes on `main` 3bbc29b29, so the cause of that refusal is not known. The build takes this method from the program of trial 3 as a test. Only one type comes to this
  call, `TextGutter`, the default value of both projections. After this step, the converter writes the line as Julia has it. Fault 158, `kind(a, b)` with a type in the variable `kind`, is the same gap.

#### The decisions of the user that this step touches

None of them changes.

- [131](../../documentation/design/architecture-decisions.md#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none): a used result needs a `return`. A constructor without one ends the run at the use, as a function in a variable does.
- [174](../../documentation/design/architecture-decisions.md#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them): a call above 8 types inside each other ends the run. It holds for `type(value)` too.
- [309](../../documentation/design/architecture-decisions.md#309-a-test-can-wait-for-the-machine-code-of-a-function-and-set-names-only-a-missing-function-that-a-test-calls): a program, an instance and an executable never wait for the compiler. So the constructors must be there before the start.
- [317](../../documentation/design/architecture-decisions.md#317-a-missing-form-is-an-exception-in-an-executable): a missing form is an exception in an executable. This call leaves the list of the missing forms.

#### The steps, and what is not in this step

- [x] **1. The entries and the block `calls Label`,** for a struct, a type of the language and an abstract type, also with keywords. *Done when* each row of the table above gives the result of stock Julia. `CalledTypeTest.jl` compares the calls, and
  [the list of the calls that Giulia still refuses](#what-the-build-found) stands below.
- [x] **2. A type in braces, `T(value)` in a general code, and `K{V}(value)` with a type `K` that only the run knows.** Step 4.4 left the last form for this step.
- [x] **3. A list, `type(values...)`,** which the call of a function in a variable gets too, because both use the entry that takes each count. Four methods of the converter wait for it.
- [x] **4. The rule for executables,** with one program for each row of the table of the constructors in `ExecutableSlotsTest.jl`.
- [x] **5. The proof:** a type as a function in the random programs of `type-parameters` and `executables`, an edit of a constructor in an instance that runs, and the measures against `main`.

Not in this step: `convert(type, value)` with a type that only the run knows, and `hasmethod(type, …)` with the names of keywords.

#### What the user decides

The user agreed on 2026-12-30 to the build on a branch, with [the size of an executable](#the-size-of-an-executable) as the measure showed it: a program with 10 types that can come grows by 3.7 to 9.5 %, and one with 50 types by 11 to 39 %. The user approved the land and the push on 2026-12-30 at 21:59.

#### What the build found

The build is on the branch `type-as-a-function`, since 2026-12-30. The points are choices of the assistant.

- **The number of the slot `calls Label` stands in the first word of the description of `Label`,** in a half that was always 0. So no description is longer, and the run process finds the constructors of a type with one read.
- **A type in braces that only the run makes** has the block `calls Box{#T {Any}}`, which the block `forms Box` names. Its entries give the type to the selection, as a call `Box{T}(value)` in a general code does.
- **A list, `type(values...)` or `action(values...)`,** has a branch for each count up to 12. A longer list ends the run with a clear text.
- **`kind{V}` is a value.** The check makes the call `%braces(kind, Any[V])` of it, and the run process answers it as each other question about a type. So `value isa kind{V}` works too, and each part in the braces can be an expression, as in `kind{typeof(value)}(value)`.
  The block `calls Box` ends with the slot of the block `forms Box`, which comes into a file only with such a type.
- **A running instance keeps the numbers of the blocks** of the types that its variables can hold. So a request that calls `type(2)` for a type of the list `types` calls the constructors of the program of now, also after an update that adds the first constructor with this count.
- **The prints of the language do not count as code that takes the type of a value.** They take it only to show it. Without this rule, a program that writes the text of an `ArgumentError` had the constructors of each type with a description, 28 kB for one document.
- **An error in a constructor counts for a type as a value only when the program calls a type that only the run knows.** `is_label(type) = type === Label` runs when `Label(value::Int)` has an error. With a call `type(value)` in the program, a test that has `Label` as a value does not
  run, and the answer names the constructor. Each walk of the two servers over the slots of a program has the same rule: a block `calls Label` waits until the walk finds the mark of such a call.
- **The store has no answer about a block that waits.** A first form asked for the constructors of each type with a description after each edit: 470 answers for a program of 12 lines, and 145 with the rule. The store keeps the questions whose answer had a mark in three lists (`LIST_TYPE_MARKS`).
  An edit that brings the first call walks one time over the whole program.
- **A type with an error has no block.** No value of such a type exists.
- **The library takes a type where Julia takes one,** in 43 calls of 21 functions that the test compares, such as `foldl(Pair, items)`, `sum(Float64, items)`, `get(Empty, entries, key)` and `Label ∘ show_count`. Only the two methods of `get` with a function needed another
  written type. `withenv`, `lock`, `acquire`, `timedwait` and `accept` keep `::Function`, which is a choice of the assistant: a call of them with a type only makes a value. The library has `map` for tuples and not for arrays,
  so `map(Label, texts)` with an array needs a `map` of the program, also for a function.

**The size of an executable after the build,** measured on 2026-12-30 with the programs of [the table above](#the-size-of-an-executable), on `main` 818b2872d and on the branch bd201c0aa. *Before* is the program without a call on `main`. The three
numbers of the branch are the program without a call, with one call `type(value)`, and with a function that has one branch for each type, as the converter writes it today. All numbers are kB.

| Types that can come | One field: before; no call, call, branches | Two own constructors: before; no call, call, branches | A document with checks: before; no call, call, branches |
|---:|---:|---:|---:|
| 1 | 351.6; 355.7, 358.9, 367.5 | 351.7; 355.8, 357.5, 368.7 | 351.9; 356.0, 369.6, 368.7 |
| 10 | 353.6; 357.7, 366.6, 370.7 | 354.3; 358.4, 374.5, 383.1 | 355.0; 359.1, 386.6, 383.3 |
| 50 | 363.1; 367.2, 405.8, 390.1 | 366.3; 370.4, 458.7, 457.1 | 369.6; 373.7, 470.8, 453.3 |

Each program is 4.1 kB larger than on `main`, also without a call, because the code of the run process passes the end of a page. The call costs 2 to 14 kB for one type and 39 to 97 kB for 50, which is what the measure before the build said.
Against the branches, it is between 11 kB smaller and 18 kB larger.

**The exact measures,** on 2026-12-30, of the branch 8615edf34 against its base, `main` 818b2872d. The run has 175 rows. The first two rows stand with the numbers of bd201c0aa, which corrects two losses that this run found.

| Row | Before | After | |
|---|---:|---:|---:|
| from the edit to its results, 10,000 functions, `advance` reaches all | 267.2 million | 267.9 million | +0.3 % |
| an edit beside an error that stops 2,000 functions | 62.2 million | 62.4 million | +0.3 % |
| memory of the program `Bodies` | 21,248 kB | 21,760 kB | +2.4 % |
| the size of `Mandelbrot` | 348,129 | 356,321 | +2.4 % |
| the size of each other small program, such as the one that only gives a number | 344,155 | 348,251 | +1.2 % |
| the same with `--small` | 299,099 | 303,195 | +1.4 % |
| the small run process that `giulia` carries | 343,224 | 347,352 | +1.2 % |
| from a failed test to its report, 10,000 functions | 1,506.8 million | 1,523.1 million | +1.1 % |
| the report of a failed test with 100 names of fields in 100 types | 216.5 million | 218.7 million | +1.0 % |
| the size of the compiler as a file | 4,056,097 | 4,094,817 | +1.0 % |
| a build without an edit | 250.0 million | 252.3 million | +0.9 % |
| the seed in git | 6,204,247 | 6,259,550 | +0.9 % |
| the first build of the compiler | 270.75 billion | 273.12 billion | +0.9 % |
| the size of `DictionaryCopies` | 556,193 | 560,417 | +0.8 % |
| a build after an edit of one function | 349.3 million | 351.6 million | +0.7 % |
| functions that the first build of the compiler compiles | 3,924 | 3,951 | +0.7 % |
| `list main --in main.gl`, 10,000 functions | 22.34 million | 22.50 million | +0.7 % |
| the compiler as a file compiles its source | 19.50 billion | 19.63 billion | +0.6 % |
| the `set` of this edit | 10.57 million | 10.63 million | +0.6 % |

- *The small programs grow by one page of 4,096 bytes.* The run process is in each executable. Its code has 2 kB more, which passes the end of a page.
- *The two losses* were +2.9 % and +4.9 %. The walk over the slots of a program compared each name with the blocks of types, and made one more list for each slot. Now it looks at the first letter of the name first. The search for the callers
  of a constructor read all calls of types, also in a program without one. Now it asks for them only when the store had a program with such a call.
- *The two rows with edits by others* move between 157 and 163 million on `main` too, so they say nothing about this step.
- *A row that the table above does not have:* "answers that the first edit writes, a program where the run selects much" went from 2,397 to 2,641, 10.2 % more. The list for the approval did not name it, because the script that compared the runs
  left it out. The program calls a function in a field, and this value can be a type too, so the store has about 6 answers about the constructors of each of its 40 types. The coordinator of the lands accepted it on 2026-12-31, on the word of the user
  for this night: "Typical losses which are acceptable but a bit higher can go in". It is a count, and the instructions of the edits are at most 0.3 % more.

**On the joined branch `types-and-invoke`,** with `invoke-as-in-julia` and `joined-language-2`, two more rows are worse: the check of 200 functions with 10 open calls each (+1.7 %), and a ring of 300 functions without written result types (+1.3 %). Both come from
the branch of `invoke`. The check of each call that the run selects asks more than one time whether it is an `invoke` with written types (`find_known_method` and `binds_by_values`). Both could ask first whether the call has a written type at all, which
almost no call has. Nobody measured this saving yet.

*A test with a large program needs more memory:* the general code of `By` in the library calls a function that only the run knows, so the program of `OrderValueTest` has the constructors of all its types, 3,019 codes in place of 2,399. The file came over the
limit of 3,500 MB, so it is two files now.

**The calls that Giulia still refuses,** with the text that the user sees. A *gap* is a form that a later step closes, and a *rule* is a decision of Giulia.

| The call | The text | Why |
|---|---|---|
| `make(Bool, 2)` | "Giulia has no call of this type that only the run knows yet, and Julia has one" | rule: `Bool(x)` of a number is not in the language by its name either, which says "write `x != 0`" |
| `make(String, :a)` | "Giulia has no `String` of `Symbol` yet, and Julia has one" | gap: the call by the name has the same one |
| `make(Symbol, 1)` | "Giulia has no `Symbol` of `Int64` yet, and Julia has one" | gap: the call by the name has the same one |
| `Any[T, Box{T}, Two{T,Int}]` in a code for all types, four calls of the test | "the type T in a call that selects its method in the run is not in the language yet: a later part of step 4 of the plan `a call selects its method when the program runs`" | gap: a type parameter as an element of an array. `list = Any[]` and `push!(list, T)` have it too |
| `make(Vector, [1.0])`, `make(Vector{Int})`, `make(Vector{Int}, undef, 2)` | "Giulia has no call of this type that only the run knows yet, and Julia has one" | gap: an array type as a function |
| `make(Union{Nothing,Int}, 1)`, `make(Tuple{Int,Int}, (1, 2))`, `make(Nothing)`, `make(Real, 1)`, `make(Number, 1)`, `make(Any, 1)`, `make(DataType, 1)` | the same | gap: the call by the name is not in the language either |
| `kind{V}` with `Tuple`, `Union` or `NamedTuple` in `kind` | "types in the braces of Tuple, when only the run knows this name, are not in the language yet" | gap |
| `kind{V}` with a struct that takes no types | "the type Label takes no types in braces, as in Julia" | rule: the run ends, and Julia throws a `TypeError`. This is a choice of the assistant |
| `kind{1}`, `kind{true}` | "the value 1 in braces at the place of a type is not in the language yet" | gap: `Box{1}` by its name has it too |
| `type(values...)` and `action(values...)` with more than 12 values | the same as Julia, by the entry for each count of values ([decision 335](../../documentation/design/architecture-decisions.md#335-a-type-that-only-the-run-knows-is-a-function)) | repaired, fault 611 |
| `kind{V}` with fewer types than `kind` takes, such as `Two{Int}` | "Two with fewer types in its braces than it takes, when only the run knows them, is not in the language yet" | gap: `Two{Int}` by its name is a value |
| `result = action(values...)` with a function that gives no value | "the called function gives no value, and the place of its call needs one" | rule: [decision 131](../../documentation/design/architecture-decisions.md#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none) |

### Two designs for the test sets of ProjecturEd

The owner approved on 2026-12-28 that both are built on a branch, in this order, without a land. The counts come from the fifth run of the platform tests of ProjecturEd and from the kernel tests. Stock Julia gives the results
in the two examples. The branch is `fields-of-open-types`, made from `editor-build-group` 7289091e0.

- [x] Design 1: `fieldnames`, `fieldcount`, `hasfield` and `fieldtype`.
- [x] Design 2: `Box{V}(value)`.

**Design 1: the fields of a type that leaves a type parameter open** (a part of step 4.4)

    struct Page{A<:Item,B}  title::A;  size::Int;  list::Vector{B}  end
    type = Page
    fieldnames(type), hasfield(type, :size), fieldtype(type, :title)     # Julia: (:title, :size, :list), true, Item

- *Before:* the check refused the call with `Page` in the text, and the run stopped: "the language does not find the fields of Page, which leaves a type parameter open".
- *The run:* `fieldnames`, `fieldcount` and `hasfield` read only the names of the definition. The compiler has them for a type that the run makes (`make_made_field_names`), and gives them to the run for `Page` too.
- *`fieldtype` belongs to it,* because `convert_document_to_object` asks it for each name. An open type parameter gives its limit: `Item` for `title::A`, and `Any` without a limit.
- *Stays a stop:* `fieldtype` where Julia gives a type with a `where` that the language has not, such as `Tuple{A,Int} where {A<:Item}`, and the fields of `Vector`, `UnionAll` and `DataType`, which only Julia has.
- *Time:* as for `Box{Int}`: one row for each type at the first question, then one look up.
- *Gain:* 34 test sets of the platform and 23 of the formats stop at this message, by the count of 2026-12-28. A second stop can stand behind it, so the number of the sets that pass is not known.

**What the build of design 1 decided** (choices of the assistant):

- *Where the types stand:* the description of `Page` has the number of its fields and the type number of each one behind the types in the braces. The names stand where the names of `Page{Int,Int}` stand.
- *Which types `fieldtype` gives:* a type parameter gives its limit. Julia puts a `where` around each other type that names one, such as `Union{Nothing,B} where B`. The check refuses it, and a run ends there. `Vector{T}` gives `Vector`,
  because `Vector{T} where T` is the type `Vector` itself. The name must be the one of the definition of `Vector`: for `list::Vector{B}` of `Page`, Julia gives a type that prints as `Vector` and is not `===` to it, so this is a stop.
- *A type that the run made and no text names,* such as `Couple{Label}`, has its names, and `fieldtype` ends the run with its own reason.
- *Size:* the descriptions name the types of the fields, so an executable reaches them. A program beside the library has 142 functions in place of 139 and 512 bytes more. A program with a dictionary has 541 as before and 64 bytes
  more. The bound in `ExecutableSlotsTest` is 25 in place of 20. No measure of the whole editor exists.
- *A fault of `main` that this step repairs* (269): an array type that the run made had no fields. `fieldcount(Vector{T})` gave 0 for such a type, and Julia gives 2.
- *Stays open:* `Dict`, `Set` and other types of the library have other fields in Julia, for `Dict` as for `Dict{String,Int}`.

**Design 2: `Box{V}(value)` when an own method and the default constructor can both take the call** (the stop that step 3.5 left)

    Box{T}(::Computation) where {T} = throw(ArgumentError("a box takes no computation"))
    make_box(::Type{V}, value) where {V} = Box{V}(value)
    make_box(Float64, 3)                 # Julia: Box{Float64}(3.0)
    make_box(Any, Computation(1))        # Julia: ArgumentError: a box takes no computation

- *Before:* the run stopped at `Box{V}(value)`: "a method of Box{V} in a call that selects its method in the run is not in the language yet". With a type in the text, such as `Box{Float64}(3)`, the call has the result of Julia.
- *The run:* the default constructor becomes the last method of this selection, `new Box{T}(Any) where {T}`, as in Julia. Each own method is more specific, because it can not have the same signature (the check refuses
  that). So the run takes an own method when one fits, and `new{T}(value)` if not, which changes the value into the type of the field or throws the `MethodError` of Julia.
- *An edit:* the first own method of a struct changes a direct call into a selection, and the deletion of the last one changes it back. The check asks for the list of the methods already, so I expect only a test here.
- *Time:* one selection in the run for a call of such a struct, 6 to 20 ns, beside about 80 ns for the box itself (both measured before). A struct without own methods, and each call with a known type, stay as they are.
  *Size:* one general code for each such struct that a program reaches. The complete test program has 322 structs with a type parameter and an own method of the type in braces.
- *Gain:* 11 test sets stop first at this message, 7 of the kernel with `ImmutableCell{V}(value)` and 4 of the platform with `MutableCell{V}(value)`. A second stop can stand behind it.

**What the build of design 2 decided** (choices of the assistant):

- *The slot of the constructor* is `new Box{#1}(Any)`, with the signature of `Box{T}(value) where {T}`. It stands only in the list of the methods of a call whose type in the braces only the run knows (`find_braces_constructor`). So the
  selection, its order and its table are those of each other method, and no new rule exists in the run process.
- *A method that takes each number of values,* such as `Box{T}(items...) where {T}`, loses against the constructor when the call has one value for each field, as in Julia. In code that knows `T`, a call with a value of an open type had only the
  method with the list, so the value could be wrong (fault 272). This has the same repair. A direct call with known values stays an error of the check, as before.
- *A method can now select itself.* `Box{T}(list::Vector{T}) where {T}` with the body `return Box{T}(list[1])` needs a written result type, as each function that calls itself. Before, only the run stopped at this place. In the converted
  program of 2026-12-28 with 2,926 own methods of a type in braces, 20 methods with a type parameter call the same name with a fitting count of values, and the converter writes the result type of all 20. A longer circle through
  another function can exist, and only a check of the whole program shows it.
- *Stays open:* a method with a default value, such as `Box{T}(value, count = 2) where {T}`, takes the place of the constructor `Box{T}(value)` in Julia. In code that knows `T`, the check still says that none of the two accepts fewer types (fault 273).
  This waits for a word of the owner.
- *Stays a stop:* a call with a keyword, `Box{V}(value; size = 1)`.
- *The time of a call* on 2026-12-28: 5 million calls of `make_box(type, value)` with the body `return Box{V}(value)`, in an executable, where the code of the caller knows neither the type nor the value. One call takes 28 ns for a struct
  without an own method, and 41 ns with one own method beside the constructor. The same program in stock Julia 1.12.7 takes 84 ns and 73 ns. Other programs ran on the computer at the same time.

### The names of the parts of a tuple

The session that coordinates the work gave this step on 2026-12-28, as a part of design 1. 13 test sets of the seventh run of the platform tests stop at `fieldnames(typeof((10, 20)))`: "the parts of Tuple{Int64, Int64} have numbers and no names".
In 12 of them it is `walk_document` of the editor, and in one it is a loop over the call itself (measured by the session "Giulia converter 2"). The branch is `names-of-tuple-parts`, on top of `fields-of-open-types` b41548fae.

- [x] `fieldnames(Tuple{Int,Int})`, `fieldnames(typeof(item))`, `propertynames((1, 2))` and `propertynames(item)` give the numbers of the parts, `(1, 2)`, also when only the run knows the tuple.
- [x] `isdefined(item, name)` takes a name of an open type, a symbol or a number, as `getfield` does. Each other value throws the `TypeError` of Julia.
- [x] `isdefined(item, :a)` and `hasproperty(item, :a)` are `false` for a tuple that only the run knows. They ended the run before.
- [x] A loop over the call itself, `for name in fieldnames(typeof(item))`. It is way B below. The branch is `open-field-names`, from `main` 008e6057b.

**The type of `name` in a loop over the call itself. The owner chose way B on 2026-12-30** ([decision 341](../../documentation/design/architecture-decisions.md#341-a-name-of-a-field-in-a-loop-is-a-symbol-or-a-number)).

```julia
for name in fieldnames(typeof(item))      # item::Any
    push!(values, getfield(item, name))
end
```

The rule of 2026-12-23 gave `name` the type `Symbol`. It was a part of an answer of the owner. In Julia, `name` has the type `Union{Int,Symbol}`.

| | A: the rule of 2026-12-23 | B: `name` has an open type (chosen) |
|---|---|---|
| A tuple in `item` | the run ends, and no `catch` takes the end | the loop gets the numbers, as in Julia |
| The 59 such loops of the converted editor | compile as today | the name goes to `setproperty!`, `getproperty`, `fieldtype` or `hasfield` in at least 12 of them. These functions refuse a name of an open type today |
| The time of a loop with `getfield` over a struct with 3 fields, in an executable | 120 ns | 180 ns |

Stock Julia 1.12.7 takes 70 to 140 ns when it knows the struct, and 400 ns when it knows neither the struct nor the names. The times are from 2026-12-28, while other programs ran on the computer.

Where the compiler knows the type of `item`, as in the exact code of a method, `name` is a `Symbol` or an `Int` again, and the time of A stays.

What the step has, with choices of the assistant:

- *The call `fieldnames(typeof(item))` has the type `Tuple{Vararg{Union{Int,Symbol}}}`.* It had the type `Any`. The loop is then a loop over an open tuple, and `write_names_loop!` is gone.
- *Each function that finds a field or a property takes a name of an open type.* A function with a `T` that only the run knows has the methods `hasfield(value::Any, name::Any)` and `fieldtype(value::Any, name::Any)` of the language.
- *`hasfield`, `hasproperty`, `getproperty` and `setproperty!` throw a `MethodError` for a value that is no symbol,* as Julia does. The question to the owner named the `TypeError` for all functions. Only `getfield`, `setfield!`, `isdefined` and
  `fieldtype` throw it in Julia.
- *`getproperty(pair, 1)` is `pair[1]`,* and `fieldtype(T, 1)` is the type of the first field.
- *A place changes each part of a tuple.* `push!(found, (name = name, list_view = nothing))` of the editor has a `name` of an open type and rows of the type `@NamedTuple{name::Symbol,list_view::Union{Nothing,Symbol}}`. The place took
  only a tuple whose parts all have the types of the row. Now it changes each part, as `convert` of Julia does (`changes_parts` in `compiler/Subtype.gl`). A part that needs a method of `convert` stays an error of the edit.
- *42 loops of the converted editor can lose a form of the converter:* it writes `names = fieldnames(typeof(value))` before the loop. The converter is the work of another session.

**A type parameter that only the run knows.** `fieldcount(T)`, `fieldnames(T)`, `hasfield(T, name)` and `fieldtype(T, name)` with `value::T` ended the run when only the run knew `T`, also for a plain struct: "the type T in a call that selects its method in
the run is not in the language yet". `return T` and `isabstracttype(T)` worked there. The converted editor has such a call at 14 places. The session that coordinates the work agreed to this step on 2026-12-28.

- [x] The general code asks the run process for `T`, as it does for `isabstracttype(T)` (`names_run_type`, `get_asked_type`).
- *Stays a stop:* `fieldtype(Box{T}, :value)` and `hasfield(Box{T}, :value)` with a symbol in the text. This symbol holds the number of the field of `Box`, and the run process finds a field only by its name. `fieldtype(Box{T}, name)` works.
- [x] `fieldtype(T, fieldnames(T)[1])`, whose name has an open type. It works since way B above.
- *Stays a stop:* `compute(T, name)` with a function value `compute` and a `T` that only the run knows. `is_field(T, name)` with the name of a function works.
- *Two small differences to Julia, also with `type::Type` in place of `T`:* `fieldnames(Union{Int,Label})` of a type that only the run knows gives an `ArgumentError`, and in Julia a `MethodError`. The `FieldError` of `fieldtype(Pack, :size)` holds the type `Pack`, and
  in Julia `Pack{T}`, the struct without its `where`.

### The fields of a closure

**The problem.** The converted editor walks through the fields of values whose types it does not know. The variables of a closure are fields in Julia, and in Giulia such a walk ended at the first closure with a variable. Eight sets of the platform tests stop there.

```julia
closure = make_step(3, "a")          # step -> string(title, size, step)
fieldnames(typeof(closure))          # Julia: (:size, :title); Giulia before: the end of the run
```

**The owner** decided on 2026-12-28 that Giulia gives these fields as Julia does, that a variable in a box and `fieldtype` stay a stop, and that a program that does not ask must not change ("I agree, it's A").

- [x] `getfield`, `isdefined`, `hasfield`, `fieldnames`, `fieldcount`, `getproperty`, `hasproperty` and `propertynames` take a closure, with a known type and with one that only the run knows. The compiler gives the names (`list_closure_names`).
- [x] *The order is that of the names.* Julia 1.14 sorts the fields of a closure (`closure_conversion.jl` of `JuliaLowering`). Julia 1.12.7 has another order, which comes from its older lowering: the first version of this step followed it, and the
  comparison with Julia 1.14 in the test showed the difference. Julia 1.14 is the reference of Giulia.
- [x] *The object of a closure did not change.* It has the variables in the order of their first use. One more line for the run process has the place of each name. The other way, to sort the object too, needs no such line, but it changes the code of each program with a closure.
- [x] *A variable in a box.* `is_boxed` has the rule of Julia: more than one place of the text gives the variable a value, or the only place is in a branch without the closure, or it is a local function that uses its own name. The names have such a variable, and a
  read of it ends the run. With a known closure, `counter.count` is an error now. Before, it gave the program an inner struct of the compiler.
- *Stays a stop:* `item.size` and `getfield(item, :size)` with a closure in `item` that only the run knows. The type of the use comes from the structs with a field `size`, and the variable can have another type. A name that is a value works.
- *Stays a stop:* `fieldtype`, and `setfield!`, which throws an `ErrorException` in Julia.
- [x] *A closure with keywords.* Julia 1.14 gives `(x; k = b) -> x + a + k` the fields `##->##kw_body#1` and `b`: a second function with the variables of the block, and the variables that a default value uses. Giulia has the count and the names of the
  other fields. The number in the name of the second function comes from a count of Julia, so `fieldnames`, `propertynames` and a read of the first field end the run. So a walk through the fields of each value stops at such a closure.

**Checked against Julia 1.14.0-beta2.37:** the calls of [ClosureFieldTest.jl](../../test/ClosureFieldTest.jl) with three settings, and by hand 59 written functions and 960 random ones in an executable. All are equal but one written function and two random ones. These three have the cause that the next section names.

**A test kept an old result.** A test that found a variable of a closure by a name that is a value did not run again when the variable got another name. `giulia test` said that it passed, and only `--again` showed the difference:

```julia
function read_field(value, name::Symbol)
    return getfield(value, name)
end
function test_size()
    return read_field(make_step(3, "a"), :size) === 3     # after `make_step(width, title)`: still "passed"
end
```

The key of such a use in the record of a test is the answer of `ASK_FIELD`, and this answer was the same for each name in a closure. It has now the mark and the place of the variable (`find_closure_field`). A test that read all names, with `fieldnames`, had the right key before. Held
by "a closure has the names of its variables of now" in [FieldNameServerTest.jl](../../test/FieldNameServerTest.jl), with both servers.

**The cost.** An executable of a program with four closures and without a question about fields has the same code for the program. The C runtime in it has 696 more bytes of code, and the file is one page of 4,096 bytes larger.

**The names are in the answer about the closure.** The first version made the names of each closure again at each run request that asks for fields, and one request can reach thousands of closures. The check of a method knows the variables of its closures, so
`ASK_CLOSURE` has the names now, and a request only reads them. Measured with 10 tests that reach 6,000 small closures and run again with nothing changed, two requests for each server, processor time of the server under the load of other work:

| The server | One request |
| --- | --- |
| before the fields of closures (d5aef2097) | 180 and 190 ms |
| names made at each request (3c6b0d529) | 650 and 700 ms |
| names in the answer | 180 and 170 ms |

A store of an older Giulia needs no step: a request checks a program again when its check names another compiler.

*In the converted editor, the effect is not measured.* The program has 10,210 closures, and the names of one needed 0.27 ms on average in a sample of 1,308. So the names in the answer save 2.8 s for each request at most, and a run reaches only a part of the closures. A
repeated run of one navigator test needs 16 to 27 s with the names in the answer, while other work used the computer. The same store with a server without this step needed a new check of the whole program, which took more than the 4 GB of the job.

### The name of the type of a function

**The problem.** The converted editor prints a value whose type it does not know as the name of its type and then its fields: `string(nameof(typeof(value)))`. Two navigator sets of the platform stopped there, because a field of the value held a closure.

```julia
nameof(typeof(width))                # Julia and Giulia: Symbol("#width"); Giulia before: the end of the run
nameof(typeof(make_two(1)[2]))       # Julia: Symbol("#make_two##2#make_two##3"); Giulia: Symbol("#closure 2 of make_two")
```

**The owner** decided on 2026-12-28 ("Yes to all", on a proposal of the assistant): a named function gives the name of Julia, and a closure gives a stable name of Giulia.

- [x] The run process makes the name from the shown name of the type (`find_function_name` in `TypeQuestion.h`), which each run and each executable has. So no block of code holds the name, and a test that asked for it runs again when the function gets another name.
- [x] Both navigator sets of the platform pass with it. The session that converts the editor ran them, and 20 other sets, on a store of the whole platform program.
- [x] Checked beside Julia 1.14: 8 named functions, with a known type, an open type and a type parameter. Checked for Giulia alone: 17 closures of each kind of function, two stores with other numbers for the things, an instance and an executable.
- *Two closures can have one name:* those of two methods of one function, and those of two exact codes. `typeof(f) === typeof(g)` compares the types.
- *Stays a stop:* `nameof(f)` of a closure. Julia gives another made name there, such as `Symbol("#make_two##2")`, and `:add` for a local function `add`.
- **The cost for a program that does not ask:** its code is the same, and the file has the same size. The C runtime in it has 152 more bytes of code.

### A fault of Julia: closures in a loop

```julia
function loop_values(z)
    out = Any[]
    for i in 1:2
        z = i
        push!(out, () -> z)
    end
    return [closure() for closure in out]
end
```

`z` is one variable for the whole function, and its value after the loop is 2. So `[2, 2]` is right, and Giulia gives it for the argument and for `z = 0` before the loop. Julia gives `[1, 2]` in some forms. Measured on 2026-12-28 with the official 1.12.7 and with the build
1.14.0-beta2.37 of this project (62c0006b64):

| The form of `z` | Julia 1.12.7 | Julia 1.14 |
| --- | --- | --- |
| an argument | `[1, 2]` | `[1, 2]` |
| an argument, with `z = 0` before the loop | `[2, 2]` | `[2, 2]` |
| `z = 0` before the loop | `[2, 2]` | `[2, 2]` |
| `local z` before the loop | `[2, 2]` | `[1, 2]` |
| `local z`, and `last = z` after the loop | `[2, 2]` | `[2, 2]` |

Where Julia gives `[1, 2]`, the field of the closure is an `Int64`, and else a `Core.Box`.

**The cause, read in the source and not tested:** `_analyze_lambda_vars!` in `JuliaLowering/src/binding_analysis.jl` of Julia 1.14 leaves the box out when nothing writes the variable after a closure takes it. A variable that is declared outside of a loop, and written and then used by a
closure in the loop, passes this check, and the next pass writes it again. `lambda-optimize-vars!` in `src/julia-syntax.scm` is the older form of the same analysis.

**Giulia stays as it is, and this gets no fault number.** The session that coordinates the work chose this on 2026-12-28 on a proposal of the assistant, and the owner can change it. The reason is the table: a read after the loop, or a first value before it, changes what the
closures give, so a person can know no rule. A test of Giulia alone holds `[2, 2]`. No report went to Julia: that needs a word of the owner.

### The whole editor on 2026-12-28: the choice of a method in the start, and the values of a key

Measured with the fourth build of the whole ProjecturEd as an executable (Giulia ed57a2ff6), in a hidden window where the processor draws. Other jobs ran beside it, so differences below 10 % say nothing. A copy of the run process with
counters stood in front of the same program, so no new build was necessary.

**The start.** The first picture comes after 719 ms, the middle of 10 starts. Until then the run makes 2.3 million choices in 1,762 kinds of calls, and 3.0 million look ups in the table. 67 % of the look ups ask the same as the look up
before for this call. 7,304 rows are new. All choices together need about 130 ms. Two ways make them cheaper, and both together save less than 10 % of the start, so none is built:

| Way | It saves in the start |
|---|---|
| the executable keeps the rows of a trial start | at most 30 ms, the time of the new rows |
| each call keeps its last row | about 15 to 25 ms, an estimate |

**A key press** in a JSON file of 1,004 lines, with the caret in a text:

| | letter | back | right | left |
|---|---:|---:|---:|---:|
| from the key to the new picture, the middle | 22 ms | 35 ms | 30 ms | 23 ms |
| memory for new values, the mean of 10 | 39 MB | 52 MB | 46 MB | 39 MB |

A search for free memory starts after 256 MB of new values, so about each seventh key waits for one. It needs 242 ms, the middle of 14. In a file of 14 lines on the screen, a key needs 16 to 18 ms and a wait 44 to 74 ms.

**One function makes about half of the memory of a letter:** `compute_font_path`, which finds the file of a font (52 % of the bytes and 23 % of the time of a key without a search). It compares the name of the family with that of each font
of the editor:

```julia
function _is_same_family(a::AbstractString, b::AbstractString)
    ncodeunits(a) == ncodeunits(b) || return false
    for (x, y) in zip(a, b)
        lowercase(x) == lowercase(y) || return false
    end
    true
end
```

In Julia it allocates nothing, and `test/platform/document/FontFaceTest.jl` of ProjecturEd checks this. Julia compiles it for two values of the type `String`. Giulia has one code for each `AbstractString`, so each character, each place and each
pair of them is a value in a box: 462,000 characters, 446,000 numbers and 197,000 tuples in one key, for the whole key. The converter also writes `zip(collect(a), collect(b))`, because a `zip` takes only an array or a tuple behind its first list.

- **The exact code for each method makes no box here.** The owner decided on 2026-12-28 that each method gets such code without a mark in the text, as in Julia, and the branch `exact-codes-for-each-method` builds it. So this function needs no
  change of its own. At most, it saves the 52 % of the bytes and the 23 % of the time, and the waits come half as often. This is a bound and not a measure.
- **`zip` with a text behind its first list** saves only the arrays of `collect`, about 11 % of the bytes.
- **Not measured:** the bytes of the same key in Julia, a computer with a graphics card, and other kinds of files.

### Not in step 4

- **`where` in the type of a value,** as in `Vector{Point{T}} where {T}`. `Vector{<:Point}` accepts other arrays, so the reader does not write the one for the other. The message says so.
- **A type with a variable number of parameters,** such as `Tuple`. It comes with the tuples of plan A.
- **The exact codes that only a test names,** and the command `codes`: step 5.
- **The part of the run process that makes types, as functions of Giulia.** It is in C now, in `runtime/MadeType.h`, and each executable has it. As functions of Giulia, only a program that makes types has them. It gets a
  plan of its own after the land of part 3 (decision of the owner, 2026-12-24).
- **A struct whose type grows inside itself,** such as `Long{T}` with a field `Union{Nothing,Long{Tuple{T}}}` (fault 71). Stock Julia takes it, and the compiler refuses it. When the
  run makes the type, the program ends with "the stack is full". There is no wrong value.
- **Two more forms for the random comparison `histories`,** from the session of the plain tuples: a second definition of the same name with a keyword beside a definition with a default value, and an open value of an
  abstract type of the program that this second definition can not take. Both reach fault 67 (a keyword of another method), so they wait for its repair.
- **The type of a keyword in the default value of another keyword,** also on `main` (fault 75). The small code of a method with keywords knows each earlier keyword with the type of its default value. So the compiler
  refuses `take(; steps::Tuple = (), first::Any = steps[1])` with "`()` has no part", and `take(; n::Union{Nothing,Int} = nothing, m::Int = n + 1)`, also when each call gives the first keyword. Stock Julia takes both
  methods, and only a call without the first keyword throws. The repair needs a code for the default values that knows the written types of the keywords, or an error of the run in place of the refusal: a design step.
  The random programs do not read a keyword with an open tuple type in a later default value (`make_arguments_text` in `test/RandomLanguageProgram.jl`).
- **The values of a tuple in a call of a type in braces, in a general code.** `Grid{T}(rows::Rows, others::Tuple{Int,Int}) where {T} = Grid{T,2}(rows, others...)` works when the call knows the type of `rows`. When only the
  run knows it, the run stops with "the type T in a call that selects its method in the run is not in the language yet". The same call with the values one by one works.

## 20. What the design of step 5 starts from

Written on 2026-12-26, before the design. The owner approved on this day that the design starts after the lands of the converter, of the JSON window and of the comparison command. This section has no new decision. It says what is
decided, what the numbers of today change, and which decisions are open.

### Decided

| | Decision | Source |
|---|---|---|
| 1 | One machine code for each method is the normal case. An agent asks for exact codes with a type parameter, and no rule of the compiler selects methods. | the owner, 2026-12-17, [decision 41](../../documentation/design/architecture-decisions.md#41-one-machine-code-for-each-method-and-more-only-where-the-program-asks) |
| 2 | Each method with a type parameter has a general code too, so no program waits for the compiler. | the owner, 2026-12-17, [decision 42](../../documentation/design/architecture-decisions.md#42-a-type-that-the-compiler-did-not-know-runs-general-code) |
| 3 | The exact codes come from the text and from the tests. An earlier run changes nothing. | the owner, 2026-12-17 |
| 4 | A type has at most 8 types inside each other in an exact code. | the owner, 2026-12-25 |
| 5 | An exact code changes only the speed, and never a result or which program is accepted. | proposal, approved with section 19 |
| 6 | The server compiles the codes of the tests after the tests, when no other work waits. The command `codes` finds the methods that gain the most. | proposals, approved with the plan |
| 7 | No remembered type at each place before the exact codes. | proposal of the assistant, 2026-12-26 |

### What the numbers of today change

All numbers are of the converted JSON editor, one core.

| What the plan said on 2026-12-17 | What the count says on 2026-12-26 |
|---|---|
| With one code for each method, a key press needs 4.5 times the time of Julia. This was a probe in Julia. | Giulia needs about 2 times: 0.50 against 0.24 to 0.29 ms for a key press, and 8.0 against 4.3 ms for a draw. So there is less to gain. |
| Julia has 65,840 codes for 15,214 methods of the whole editor. | 1,625 of 7,241 methods have a code in Julia after 1,000 keys and 200 draws, with 3,755 lists of exact types. The executable of Giulia has 17,174 functions, so all these lists are at most 22 % more. |
| 170 methods of the editor have a type parameter. | 168 of the 7,241 have one. Only 62 of them ran. |

**The 1,625 methods by the types in their text:**

| The method has | Methods | With a code | Lists of exact types | With more than 5 lists |
|---|---:|---:|---:|---:|
| only exact types | 1,505 | 393 | 511 | 14 |
| an open type, and no type parameter | 5,568 | 1,170 | 2,822 | 111 |
| a type parameter | 168 | 62 | 422 | 14 |

The first row has more lists than methods because the type of a closure in Julia also has the types of the values that it holds.

**So the exact codes of the tests alone reach little of the editor.** By decision 1, only the 62 methods with a type parameter can have them, with 422 of the 3,755 lists. The look ups in the run come down by 86 % only when the
1,170 methods without a type parameter have exact codes too.

**The look ups of one draw by method,** counted on 2026-12-26 with the walk of the measure left out: 288,636 look ups in 499 methods and entries. 12 of these have 50 %, 38 have 80 % and 140 have 95 %. 202,624 look ups ask for the
place of a field, and 86,013 for a method.

| What the look up asks for | Look ups | Share | What removes it |
|---|---:|---:|---|
| a field of a `ReactiveCell` | 104,418 | 36 % | A fixed place of the field. The program has only `ReactiveCell{Any}`, but the methods take `c::ReactiveCell`, and `value::T` stands before all other fields. |
| the fields `place` and `cell` of a dependency | 32,462 | 11 % | A type in the text of two closures: `(d::_Dependency) -> d.place`. The first one is the `by` of a `sort!`. |
| a field of a set or of a dictionary of the library | 37,482 | 13 % | A fixed place, when the text names the struct. For a `StoredSet` or a `StoredDict`, the structs below it also need the same order. |
| other fields | 28,262 | 10 % | exact codes |
| a method | 86,013 | 30 % | exact codes, when the caller knows the types |

**So the largest part needs no exact code.** Before [step 4.10](#the-steps-of-part-4), section 19 gave a fixed place only to a field before the first field with a `T`, and the code asked the run for each field of a `ReactiveCell` with an open `T`. The first three rows are 174,362 look ups, or 60 %.
They need three changes: the fixed place in the compiler, `value` as the last field of `ReactiveCell`, and the types in the two closures.

| Way | Look ups that go away | A draw, 8.0 ms today | New codes |
|---|---:|---:|---:|
| the three changes | 174,362 | 5.9 to 7.0 ms | 0 |
| type parameters in the 30 methods with the most look ups for fields | 70,000 to 145,000 | 6.3 to 7.6 ms | about 200 |
| in 50 methods | 74,000 to 154,000 | 6.2 to 7.6 ms | about 360 |
| in 200 methods | 76,000 to 159,000 | 6.1 to 7.6 ms | about 1,200 |
| in 50 methods, after the three changes | 8,500 to 17,000 | at most 0.2 ms less | about 600 |

**The first change is built and measured** ([step 4.10](#the-steps-of-part-4)): it takes away 110,732 look ups and 1.1 to 1.3 ms, so a look up with its read needs about 10 to 12 ns. The types in the two closures were then estimated to take away 32,462 more, or about 0.3 ms.

The rows of the table are estimates from the counts, and no build shows them. A look up counts as 5.9 ns, the time of the search alone, or as 11.8 ns, with the read of the field. The low count of the look ups holds when each caller knows only open types, because its call
then needs a look up of its own. The estimates leave out the look ups for a method: with exact codes for all methods, 28,557 calls and 11,549 reads of a field stay in Julia.

**The look ups after both changes,** counted on 2026-12-26 with the compiler of `main` 655f5f9b4 and the types in the two closures: 145,443 in a draw, in 344 methods and entries. The types in the closures took away 32,461 look ups and 0.42 to 0.50 ms. The least time
of nine runs is now 6.52 to 6.53 ms, and stock Julia needs 4.3 ms. A counter in the runtime of a worktree gave the numbers, and the breakpoints of the processor give the same sum. For a method, the counter searches the caller on the stack, so the caller can be wrong at some places.

| What the program does | Look ups | Share | Can another change than exact codes remove it? |
|---|---:|---:|---|
| methods of the sets and dictionaries of the library | 37,600 | 26 % | 30,100 of them come from one line of the cells, see below |
| the check of the fields of a new document | 29,814 | 20 % | none is known |
| a property by its name | 20,462 | 14 % | none is known. A code for the types alone does not remove `getfield(self, name)`: the caller must also have a copy of the method for the name. |
| the field `value` of a cell | 15,885 | 11 % | none is known. The place of the field needs no look up, but its type does. |
| fields of the sets and dictionaries | 14,952 | 10 % | the methods of the library name the struct and not `StoredSet` or `StoredDict` |
| a new cell | 8,552 | 6 % | none is known |
| `peek`, `getindex` and `is_computed_cell` outside of the check | 7,526 | 5 % | none is known |
| other calls and fields | 10,652 | 7 % | none is known |

**One set of the cells has 28 % of all look ups.** `_remove_repeated_dependencies!` puts the cells of a list with more than 32 dependencies into an `IdSet{AbstractCell}`. In a draw, it asks this set 5,643 times and adds 3,300 cells. That is about 40,600 look ups, of which
10,509 are fields of the set. The method knows the exact type of the set, so exact codes remove these look ups. A mark in each cell in place of the set can also remove them, and then Julia has less work too. This is a change of the editor, and nobody tried it.

**The share that only exact codes can remove is 57 % to 78 %.**

| Part of the 145,443 look ups | Look ups | Share |
|---|---:|---:|
| stay also with exact codes, because stock Julia does them in the run too: at most 5,230 calls and 11,549 reads of a field | 16,779 | 12 % |
| go away with exact codes for all methods | 128,664 | 88 % |
| of these: fields of the sets and dictionaries, which a fixed place can remove too | 14,952 | 10 % |
| of these: the other look ups of the one set of the cells, which a mark in the cell can remove too | 30,129 | 21 % |
| only exact codes, when the set stays | 113,712 | 78 % |
| only exact codes, when the set goes away | 83,583 | 57 % |

The 88 % are an upper limit. Julia also copies small methods into their callers and knows a constant name there. The calls that stay are compared by the name of the function: for each name, the smaller count of both languages stays.

**What this is worth in time, as an estimate:** the two changes took away 10 to 15 ns for each look up, with the read or the call after it. So 83,583 look ups are 0.8 to 1.3 ms of a draw of 6.5 ms, and 113,712 are 1.1 to 1.7 ms. No build shows these numbers.

**An example that has type parameters already: the copy of a dictionary into another type.** `Dict{Any,Any}(table)` with 56 entries of the type `Dict{Tuple{Symbol,Symbol},Symbol}` needs 28.1 µs when only the run knows the type of
`table`, 16.7 µs when the text knows it, and 0.86 µs in stock Julia. The first difference is the general code of `merge!`, which an exact code replaces. The rest stays with an exact code of `merge!` too: each key becomes an `Any`, and
then the run selects `hash` and the comparison for it. In a profile of the second case, 23 % is in the operations on open values, 15 % in the table of the selections and 7 % in the check for a part without a value.

### Open

The decisions are in the order of the questions, because each one needs the one before it. The recommendations are those of the assistant. [Section 21](#21-the-design-of-step-5-exact-codes-from-the-tests) has the newest
recommendations and the order in which the owner answers.

1. ~~**Do the three changes come first?**~~ Yes: the owner approved both builds and both lands on 2026-12-26 ([step 4.10](#the-steps-of-part-4)). The rule of the fixed place needs no other order in the text of `ReactiveCell`, so two changes were enough. The count after them is above.
2. **Which methods can have exact codes?**
   - *Only those with a type parameter,* as decided. The editor then needs type parameters in the text of its slow methods. The converter can write them for the methods that `codes` names. Decision 1 stays as it is, and the text says
     where the codes are.
   - *Each method, for each list of types of the tests,* as in Julia. The editor needs no change of its text. A new body of one method then compiles up to 185 codes, which is the largest count in this editor.
   - *Recommended:* no answer before the count after the three changes. Before them, type parameters in the 50 first methods give about as much as the three changes. After them, they give at most 0.2 ms.
3. **Where does an executable get its lists?** It has no tests, so the lists come from the text and from the records of the tests of its branch. Open is whether `build` first runs the tests that have no kept result, or whether it
   takes only the records that exist. The second way gives two different files for one program, so *recommended* is the first one.
4. **When does a test take the exact codes of its record?** Two places of this plan differ. Section 7 says that a process takes such a code as soon as it exists. Section 19 says that the codes of a test never depend on what ran
   before it. The result is the same in both cases, but the time and the count of instructions are not. A test that ends with `time_over` in general code makes this visible.
5. **What bounds the count of the codes of one method?** The limit 8 of the depth is not enough for a method that calls itself with two or more larger types (fault 169). The proposals of step 4.8 wait for this design: a wider type
   in a method that calls itself, and a warning that names the count.
6. **How does `codes` search?** Section 7 lets it run the test one time for each method. With 1,625 methods this is slow. It can count the look ups in each method first, and then try only the first ones.

7. **Do `Set` and `IdSet`, and `Dict` and `IdDict`, get their fields in one order?** 14,952 look ups of a draw ask for `index`, `keys` or `values` of a `StoredSet` or a `StoredDict`, after step 4.10. One order in the library does not take
   them away alone: the compiler also needs a rule for a field that has one place in all structs below an abstract type. Then a new struct below the type can take this place away, and the functions that read the field compile again.
   Nothing is built for it. The count of the look ups after the land of step 4.10 says how large this share is, and which share only exact codes can remove.

**No decision is necessary for the rest of step 3.6:** a call that selects in the run takes the exact code when the text already has it. It is the smallest step, and it helps the 62 methods with a type parameter.

### Open: does `uses` name a call that selects its method in the run?

A question for later, found on 2026-12-29 with the repair of the faults 292 and 293. Nothing is built for it. The program:

```julia
function wrap(value::Int)
    return 1
end
function wrap(value::String)
    return 2
end
function pass(value::P) where {P}
    return wrap(value)                 # the general code of `pass` selects `wrap` in the run
end
function pass_all(values::Vector{Any})
    return pass(values[1])
end
function pass_text()
    return pass("a")                   # an exact code of `pass`, which calls `wrap(String)`
end
```

What the commands say now:

- `uses wrap(Int)` names no definition, also when the run calls this method. The guide does not say so. The random comparison `queries` takes this answer on purpose.
- Without `pass_text`, the same query names `pass(Any)`. So a new call of `pass` takes a use of `wrap(Int)` away.
- `delete wrap(Int)` has no error and names no caller. The next run of `pass_all(Any[1])` stops with a `MethodError`.

The two ways:

1. **`uses` names such a call as open.** The answer for a method gets the list `open_uses`, as the answer for a field has it: the definitions with a call that can select the method in the run. `delete` of a method gives the
   same list, each definition with the number of its tests. The methods that can fit a call are an answer of the store already (`ASK_POSSIBLE_METHODS`), so no new search of all methods is necessary. A method of a function
   such as `print_document` then has a long list, because each open call of the function can select it.
2. **The guide says that `uses` leaves these calls out.** The answers stay short. An agent must then ask for the name of the function, `uses wrap`, before it deletes a method. The answer that changes with `pass_text` still
   needs a rule.

*Recommended* by the assistant: the first way. The strongest reason is `delete`: today it gives a program that stops, and no answer names the call. A field has the same rule since [step 5 of the plan of the
fields](a-field-is-found-by-its-name.md#17-the-design-of-step-5), so an agent has one rule for both.

## 21. The design of step 5: exact codes from the tests

Written on 2026-12-26. The owner decided questions 1 to 4 on this day, and approved only trials, which land nothing. [The questions](#the-questions) holds the answers. Each number about the editor comes from [section 20](#20-what-the-design-of-step-5-starts-from) or from the
comparison of the JSON editor with Julia of the same day, in the repository projectured-julia. Each recommendation is a proposal of the assistant.

### The problem

```julia
struct Label
    size::Int
end
struct Image
    pixels::Int
end
width(item::Label) = item.size
width(item::Image) = item.pixels
is_wide(item, limit::Int) = width(item) > limit
```

**Today `is_wide` has one machine code for all values.** Only the run knows the type of `item`. So the code asks a table for the method `width` that fits, calls it through an address, and then compares the result with `limit`. The question and what follows it need 10
to 15 ns. In one draw, the JSON editor asks 145,443 times, after the two changes of 2026-12-26. The draw needs 6.5 ms, and in stock Julia 4.3 ms.

**With exact codes, one line changes:** `is_wide(item::T, limit::Int) where {T} = width(item) > limit`. The method means the same in both languages. The compiler makes:

| Code | For which values | What it does |
|---|---|---|
| the general code | each type without an exact code | the same as today |
| the exact code for `Label` | `item::Label` | reads `size` at its fixed place and compares. It asks no table. |

**What exists and what is new.** A method with a type parameter has exact codes today, but only for the types that the text of a caller knows, as in `is_wide(Label(3), 2)`. Most calls of the editor get their values from a field or a list with open types. For them, step 5 adds two things: the record of a
test names the types that came, and a call that selects its method in the run takes the exact code when there is one.

### What is decided

The table in [section 20](#decided) has the seven points. In short: one code for each method is the normal case, and a type parameter asks for more (1). Each such method also has a general code, so nothing waits for the compiler (2). The lists come from the text and the tests, and
never from an earlier run (3). A type has at most 8 types inside each other (4). An exact code never changes a result (5). The server compiles the codes of the tests after the tests (6). No remembered type at each place comes before them (7).

### Three ways

| | A: each call whose text knows the types | B: only the methods that the text names with a type parameter | C: each method, as in Julia |
|---|---|---|---|
| Where the lists come from | the text | the text and the tests | the text and the tests |
| Decision 41 | changes | stays | changes |
| Look ups of a draw that go away, of 145,443 | 28 % from the one set of the cells, and up to 36 % with all sets and dictionaries. Other calls are not counted. | 68 % with the first 20 names of functions, 83 % with 50 | 88 % |
| The same after a mark in the cell takes the place of the set, of 104,805 | up to 11 % from the sets and dictionaries | 62 % with 20 names, 79 % with 50 | 86 % |
| New codes | not counted | about 460 with 20 names, 730 with 50 | about 3,200 |
| The executable, 9.1 MB today | not counted | 0.3 to 0.5 MB more | about 2.2 MB more |
| The compile from nothing with all tests, 22.9 s today, Julia 16.2 s | longer, because the codes of the text come before the tests | about the same until the tests have a result; then 2 to 4 s of processor time | longer, as in A; after the tests up to 17 s of processor time |
| A small edit, 0.5 to 0.6 s today | one code more for each list in the text | the same until the tests have a result; then the lists of the method, 1 to 181 | the lists of the text as in A; after the tests the lists of each method that compiles again |

**How the numbers were made.** The shares are upper limits: a look up counts for the method that makes it, and it goes away when this method has exact codes and stock Julia does not make it in the run. No build shows them. The counts of codes are the lists of exact types that stock Julia made in 1,000
keys and 200 draws. The size takes 0.7 kB for each code, which is the mean of today. The processor time takes 5.1 ms for each code. This is the time of the whole compile from nothing divided by its 13,311 functions, with the check and the tests, so it is too high.

**Not known:** the memory of the compile. It is 2,251 MB today for 13,311 functions, and Julia needs 1,031 MB. If it grows with the count of codes, B adds about 5 % and C about 24 %.

**Way A reaches little,** because most values of the editor come from fields and lists with open types, and the text of the caller does not know more. When the mark takes the place of the one set, the known part is up to 11 %.

**Way C gives 5 to 7 % more than B with 50 names,** or 0.1 ms of a draw. It needs four times the codes. Each edit of a struct or of a method with many lists also has more work after its tests. The method `_check_constructed_value` has 181 lists in Julia.

**The owner decided for way B** (2026-12-26). It keeps decision 41, and the text shows where the codes are. The converter writes the type parameters for the methods that a count names, at most 50. A count of the look ups finds these methods in one run. So the command `codes`
does not need to run a test one time for each method.

**The order.** First the trial of the mark in the cell, which the owner approved on 2026-12-26 without a land: it changes which methods are the first ones. In the list of today, the set makes most of the look ups of 5 of the first 6 names. Then a trial with 20 names, and a measure of all rows of the table above. Only then the other names, after a new word of the owner.

### The trial of the mark in the cell

Written before the build. The owner approved the trial on 2026-12-26 ("yes, build the mark"). A land needs a new word of the owner.

**The problem.** A computation can read one cell more than one time, and each read adds an entry to the list of its dependencies. At the end of the run, `_remove_repeated_dependencies!` of projectured-julia keeps the first entry of each cell. It has two ways to find a repeat:

```julia
if length(deps) <= 32
    # compare each entry with all entries that were kept
else
    seen = Base.IdSet{AbstractCell}()
    for i in eachindex(deps)
        d = deps[i]
        if d.cell in seen
            push!(repeats, d)
        else
            push!(seen, d.cell)
            kept += 1
            deps[kept] = d
        end
    end
end
```

The set asks for the hash of each cell and grows its table. In a draw, Giulia does this for 5,643 entries, and it makes about 40,600 of the 145,443 look ups.

**With the mark,** `ReactiveCell` has one more field, `is_met::Bool`, which is `false` outside of this function. One way takes the place of both:

```julia
for i in eachindex(deps)
    d = deps[i]
    cell = d.cell::ReactiveCell
    if cell.is_met
        push!(repeats, d)
    else
        cell.is_met = true
        kept += 1
        deps[kept] = d
    end
end
# a second loop over the entries that were kept sets `is_met` back to `false`
```

- **The memory of a cell stays the same.** One byte is free beside `state`, `is_provisional` and `is_asking_again`.
- **Two tasks:** the rule of the cells is that one task writes and reads a set of cells. A read already adds the reader to the list of the other cell without a lock. So the mark needs no new rule.
- **The risk is a mark that stays.** If an exception comes between the two loops, such as an interrupt from the keyboard, a cell keeps `true`. The next computation then takes its first entry for a repeat, and it does not run again when this cell changes. So the second loop must
  be in a `finally`, and a test must break the function in its middle.
- **Rejected:** a number of the run in each cell, in place of the `Bool`. It needs no second loop, but a cell gets 8 bytes larger.
- **It is no change of what a program does.** The kept entries, their order and the repeats are the same as today.

The trial is a success when all of these hold. The base is the state with the types in the two closures, and both programs of a pair run in turn on the same core.

| What | Today | Success |
|---|---:|---|
| look ups of one draw in Giulia | 145,443 | at most 107,000 |
| one draw in Giulia, the least of 9 runs, two times | 6.5 ms | at least 0.3 ms less in both |
| one key press in Giulia | measured with the trial | not more than 1 % slower |
| one draw and one key press in stock Julia | 4.3 ms and 0.24 to 0.29 ms, measured again with the trial | not more than 1 % slower, by the instructions |
| the size of a `ReactiveCell{Any}` in both languages | measured with the trial | the same |
| the suite of the kernel, the tests of the converter, the 1,000 inputs of the window | pass | pass, with equal output in both languages |
| 10,000 random graphs of cells in both languages | equal | equal, with the same counts of computations |

If one does not hold, the change does not land, and this section gets the numbers and the reason. The trial ends then: it gets no second form without a new word of the owner.

**The result, on 2026-12-26: each condition holds.** The change is on the branch `mark-in-a-cell` of projectured-julia, 6b58c8447. It does not land without a new word of the owner.

| What | Before | With the mark | Holds |
|---|---:|---:|---|
| look ups of one draw in Giulia | 145,443 | 104,602 | yes |
| one draw in Giulia, the least of 9 runs, two times | 6.58 and 6.53 ms | 5.84 and 5.78 ms | yes, 0.74 and 0.75 ms less |
| one key press in Giulia, in the same way | 0.817 and 0.819 ms | 0.764 and 0.768 ms | yes, 6 % faster |
| the instructions of a draw and of a key press in Giulia | 117.8 and 17.24 million | 102.4 and 16.14 million | |
| the instructions of a draw and of a key press in stock Julia, the mean of 5 processes | 64.7 and 10.34 million | 60.1 and 10.13 million | yes, 7.1 % and 2.0 % less |
| 4,000,000 cells of the type `ReactiveCell{Any}` in Giulia | 263,096 kB | 263,096 kB | yes |
| the fields of a `ReactiveCell{Any}` in Julia | 40 bytes | 40 bytes | yes |
| the suite of the kernel | | 5,783 pass, 0 fail, 0 error, 5 known faults | yes |
| the tests of the converter and of the window, with the 1,000 inputs | | all pass, one check is skipped because the system hides no folder | yes |
| the 131 tests of the program of the measure in Giulia | 131 pass | 131 pass | yes |
| 10,000 random graphs of cells in both languages | equal | equal, 0 differ. A control with four broken rules found all four. | yes |

- **A draw and a key press hold a walk through the picture in both programs,** as in the comparison with Julia. So the share that the mark saves is larger without the walk.
- **The scan for up to 32 entries stays.** The design above took it away. In stock Julia, a read or a write of `is_met` finds the place of the field in the run, because the type of the value in the cell is not known there. A mark for each entry then needs 35 ns, and the end of a run with 10 entries 381 ns in place of 70 ns.
  Above 32 entries, the mark takes the place of the set only:

  | Entries | With the set | With the mark |
  |---:|---:|---:|
  | 33 | 3.5 µs | 1.2 µs |
  | 100 | 11.4 µs | 3.5 µs |
  | 1,000 | 110 µs | 36 µs |

- **The random graphs ran two times.** With the scan up to 32 entries, few graphs reach the mark. So Giulia ran 10,000 graphs again with the mark for each list, against the scan in Julia: 0 differ.
- **In Giulia, both forms cost the same:** 102.4 and 102.5 million instructions for a draw, with equal look ups.
- **The converted text of the editor differs in four places:** the field, its value in the two constructors, and the loop.
- **On the way, a fault of a test came up.** A cell does not keep its readers alive, and a test of the writer check kept no reader itself. A garbage collection before the write then took the reader away: 0 of 100 cases found the write, and 100 of 100 when the test keeps the reader. The repair of the test is a commit of
  its own on the same branch, de666a701.

### The trial with 20 names

The owner approved this trial on 2026-12-26 ("start the exact codes trial after the mark"), and read its parts and its two numbers for a success. It lands nothing. It shows if the shares of the table above are real, and what the codes cost.

**What exists.** `open f(M)` gets each argument as a pointer and calls the method `f(M)`, and `M` can have the types of an exact code. The record of a test holds the types of each call that selected its method in the run. So a list needs no new record, and an exact code needs no new way in.

**The parts, in their order:**

1. *The lists.* The program of the measure writes the types of each call that selected one of the 20 names in 1,000 keys and 200 draws. A small tool makes the lists of the type parameters from them, in a file.
2. *The text.* The methods of the 20 names get type parameters, such as `f(item::T, limit::Int) where {T}` for `f(item, limit::Int)`. A script commits them into the store of the measure.
3. *The compiler.* The block of `methods f(T)` gets, for each method with type parameters, its lists and the slot of the exact code of each list. A build compiles the codes of the file.
4. *The run process.* When the selection found the method and the types of its type parameters, it looks for these types in the list of the block. With a hit, the row in the table names the exact code, and else the general code. This happens one time for each row, so a call costs the same as today.
5. *The proof.* The written documents and pictures of the program are equal to those of Julia, and each of the 20 methods runs also in its general code.
6. *The measure.* The look ups and the time of a draw and of a key, the count of the codes, the size of the executable, the time and the memory of the build, and the largest count of the lists of one method, which gives the number of question 4.

**Left out:** the server that compiles the codes after the tests, the options of `build` and of a run of a test, the limit with its warning and its error, an open instance, the command `codes`, `collect`, the rule of the converter that writes the type parameters, and the random programs. These come after the trial, when it is a success.

**A success needs a number before the build:** at least half of the share that the table gives for 20 names after the mark, so at most 72,000 look ups in a draw, and at least 0.5 ms less for a draw in both of two runs. If one of them does not hold, this section gets the numbers and the work stops there.

**The first result, on 2026-12-26: copies in the text, with no change of the compiler.** An exact copy of a method, such as `peek(c::ReactiveCell{Any})` beside `peek(c::ReactiveCell{T}) where {T}`, does in the run what an exact code for this type does. So copies show what exact codes save, before the compiler
knows them. They do not show the cost of the parts 1, 3 and 4. The copies are only in the store of the measure.

The base holds the mark in the cell and the direct form of `getfield(document, 1)`, so the exact codes get no credit for these two changes. Each form writes the same documents and pictures as Julia. A draw and a key hold the walk through the picture, but the look ups do not hold it.

| | Base | 5 copies for the type `ReactiveCell{Any}` | 58 more copies for seven types of dictionaries and one of sets | Condition |
|---|---:|---:|---:|---|
| names of functions | 0 | 5 | 15 | at most 20 |
| look ups of one draw | 98,262 | 70,798 | 66,245 | at most 72,000 |
| one draw, the least of 9 runs, two times | 5.83 and 5.80 ms | 5.31 and 5.34 ms | 5.25 and 5.25 ms | |
| less than the base | | 0.52 and 0.45 ms | 0.57 and 0.55 ms | at least 0.5 ms in both |
| one key press, in the same way | 0.799 and 0.804 ms | 0.759 and 0.762 ms | 0.754 and 0.757 ms | |
| the instructions of a draw and of a key press, in million | 110.0 and 16.09 | 99.4 and 15.01 | 98.4 and 14.99 | |
| the executable | 8.35 MB | 8.36 MB | 8.43 MB | |

- **With all 63 copies, both conditions hold.** With the 5 copies for the cell alone, the look ups hold and the time misses in one of the two runs.
- **The 5 copies give most of it:** 86 % of the look ups that go away, and 0.45 to 0.52 ms of the 0.55 to 0.57 ms.
- **One look up costs 16 to 19 ns,** the time that goes away divided by the look ups that go away. So the 66,245 look ups that are left cost about 1.2 ms of a draw. More exact codes can not save more than this from look ups.
- **The 5 methods have type parameters or need one on one argument only.** A type parameter on each argument, as in the lists of Julia, gives up to 181 lists for `_check_constructed_value`. One type parameter on the argument `cell` gives one list in the whole draw.
- **A dictionary with a tuple as its key got no copy.** The checker refuses it, because a call selects no method by the types in a tuple yet.

**The lists of the measure, on 2026-12-26.** A copy can take a key of each type (`key::Any`). An exact code can not, because each type parameter gets the type that came. So a method of a dictionary has one list for each type of key and of value. In 1,000 keys and 300 draws:

| | Count |
|---|---:|
| methods with type parameters whose types only the run knew | 100 |
| their lists, together | 437 |
| the most lists of one method, `add_entry!` of a dictionary | 24 |
| the lists of the methods with the 15 names of the trial, without 30 with an open tuple and 3 with a closure | 97 |

The text of the program does not change for 98 of the 100 methods. Only `_recompute!` and `_check_constructed_value` got a type parameter for the trial.

**The result with exact codes from the compiler, on 2026-12-26: the time holds its condition, and the look ups miss theirs by 413.** The compiler is that of `main` db4a1665 with the parts 3 and 4 on the branch `exact-codes-trial`. It takes the lists from a file. The block of the methods has the
entry of each exact code with its types, and the run process takes it when it makes the row of a call. The base is the same as for the copies. The first form has the 97 lists above. The second one also has the lists where the type of a key is the open type `Tuple`, 122 together.

| | Base | 97 lists | 122 lists | Condition |
|---|---:|---:|---:|---|
| look ups of one draw | 98,262 | 75,192 | 72,413 | at most 72,000: **missed by 413** |
| one draw, the least of 9 runs, two times, with 97 lists | 5.82 and 5.76 ms | 5.25 and 5.26 ms | | 0.58 and 0.50 ms less: holds |
| the same in another run, with 122 lists | 5.58 and 5.59 ms | | 5.01 and 5.02 ms | 0.58 and 0.57 ms less: holds |
| one key press, in the first run | 0.804 and 0.790 ms | 0.662 and 0.657 ms | | |
| one key press, in the other run | 0.766 and 0.767 ms | | 0.638 and 0.639 ms | 17 % less |
| the instructions of a draw and of a key press, in million | 110.0 and 16.09 | 100.2 and 13.16 | 97.6 and 13.16 | |
| the documents and the pictures | | equal to Julia | equal to Julia | |
| the 131 tests of the program | pass | | pass | |

What the 122 lists cost, with 8 processors, for the text and all its tests:

| | Base | 122 lists |
|---|---:|---:|
| the compile from nothing until all tests have a result, two runs | 25.6 and 25.5 s | 25.5 and 26.0 s |
| its processor time, two runs | 68.3 and 67.8 s | 67.1 and 68.9 s |
| the most memory of all processes together, one run | 3,045 MB | 3,125 MB |
| compiled functions | 20,217 | 20,522 |
| the executable | 8.35 MB, 16,272 functions | 8.47 MB, 16,585 functions |
| an edit of a method without lists, with all tests, the third of three | 0.66 s | 0.64 s |
| an edit of `peek`, 1 list, the mean of three | 0.58 s | 0.57 s |
| an edit of `_check_constructed_value`, 1 list, the mean of three | 0.56 s | 0.56 s |
| an edit of `add_entry!`, the method with the most lists, the mean of three | 0.56 s | 0.60 s |
| its processor time | 0.88 s | 1.01 s |

- **The codes cost little.** No difference of the compile from nothing is larger than the difference between two runs. The memory is 3 % and the executable 1.5 % larger. Here the exact codes compile before the tests, and the design lets them wait until after the tests.
- **A key press gains more than with the copies:** 0.66 against 0.76 ms in the same run, with 97 lists. An exact code knows the type of the key, and a copy with `key::Any` does not.
- **Why the look ups miss their condition.** One method alone fits a call of `_check_constructed_value` or of `_recompute!`, so the call needs no look up today. With a type parameter, the general code needs its types, so each call asks the run process: 6,850 look ups in a draw. The copies do not have
  this cost, because the call tests the type of the value itself. The same test in front of the exact code would take these look ups away, for a call with few lists. It is not built.
- **The number for question 4:** 24 is the most lists that the run brought for one method. But the text of the callers already gives more: `_check_constructed_field` has 69 exact codes in the JSON editor today, and `add_entry!` 29. So a limit of 64 would take codes away that exist now.
- **An executable needs its own change:** its builder keeps only the methods that the program can select, so it must also know the exact codes.
- **Not measured:** the 437 lists of all 100 methods, the largest programs, and a program whose lists the tests do not reach.

By the rule of this section, the work stops here, because one of the two conditions does not hold. The owner decides if the time is enough.

### An idea: the text names the lists

This is a proposal of the assistant of 2026-12-26. Nothing is built or decided. The owner can decide it after the trial.

Few lists give most of the gain, so the text could name them itself, with the form that Julia has for this:

```julia
precompile(peek, (ReactiveCell{Any},))
```

| Source of the lists | What it needs | What it can not do |
|---|---|---|
| the text of a caller, as today | nothing new | it does not see a value of an open type |
| the tests | the record of each test, a run of the tests before a build, and the rules of the questions 2, 3 and 4 | it misses what no test does |
| `precompile` in the text | the lists in the block of the methods, which the trial builds | nobody names a new type by itself, and a list can become old: a type that no call has any more keeps its code |

With `precompile`, the answer of `build` never depends on a test, so the questions 2 and 3 have no subject for these lists. The limit of question 4 is then only for the lists of the text. A command could show which lists the record of a run has and the text does not name. In Julia the same line
is correct and compiles the method before its first call.

### A small edit stays small

- No edit waits for an exact code that only a test names. The tests run before the server compiles these codes.
- A new body of a method makes its exact codes old. An open instance then takes the general code until the server has new ones.
- The codes compile when no other work waits, and a new edit goes before them.
- With the answer to question 3, each test runs the same codes as today, so its time does not change.

### Where the other time of a draw goes

An older profile of 2026-12-26 divides a draw of 7.5 ms, when Julia needed 4.0 ms: 2.4 ms for fields that the run finds, 0.9 ms for methods that the run selects, 1.2 ms for the code of the program, 0.6 ms for operations on open values, 0.6 ms for tuples and
structs, and 0.5 ms for types. The other 1.3 ms have no name in this profile. The two changes of the same day took 1.5 to 1.8 ms from the first two parts. Exact codes can also make the operations on open values, the tuples and the types cheaper, but
no measure shows how much. So it is not known if exact codes alone reach the time of Julia.

### Risks

- The general code still refuses some forms. A method that gets a type parameter can then stop in the run where it works today. The converter must test each such method, and the comparison of the 1,000 keys must stay equal.
- A method that calls itself with larger and larger types can have thousands of codes (fault 169). The answer to question 4 stops it.

### The questions

The owner answers them one at a time, in this order. Questions 1 to 4 have their answers. Question 5 waits for the trial.

1. **Which methods can have exact codes?** Way B, only those that the text names with a type parameter. The owner decided this on 2026-12-26 ("yes, only methods with a type parameter"). The converter writes it for at most 50 methods of the editor.
2. **Where does an executable get its lists?** `build` first runs the tests that have no kept result, so one program always gives one file. An option of `build` takes only the lists that exist at that moment. The owner decided this on 2026-12-26 ("It should be an option of the build with the default being
   the recommendation"). *Proposed:*
   - The option has the name `--skip-tests`. The answer of such a build says how many tests have no result, so the reader knows that the file can be slower than that of a normal build.
   - A test that fails does not stop the build. Its record counts up to the place where it failed, because each run of the same program comes to the same place.
   - A test that passes its time limit does not stop the build, and its record gives no list. The limit counts processor time, so the place where the test ends differs from run to run, and the same program would give two files. The answer of the build names the test.
3. **When does a test take the exact codes of its record?** Sections 7 and 19 differed. A run of a test takes only the exact codes that the text shows, and ignores those of the records. An option of the run takes all. An executable and an open instance always take all. The owner decided this on
   2026-12-26 ("yes, ignore them by default, with an option"). So the count of instructions of a test never depends on what ran before. The price: a slow test stays as slow as today.
4. **What bounds the count of the codes of one method?** A fixed limit for each method, with a warning when a method reaches it. The owner decided this on 2026-12-26 ("yes, a fixed limit with a warning"), and read two rules with it: the choice of the codes that stay never depends on the order of the tests, and
   the number is the same for all programs until a real program needs another one. The trial shows the number, which is probably some hundreds. *Proposed:*
   - *The codes of the tests.* The lists of the text come first, then those of the tests by how often they came, and for the same count by their names. The general code does the work for the others. The warning names the method, the count of its lists and the limit.
   - *The codes of the text* (fault 169). When the text alone names more lists than the limit, the method has an error, which names the method, the limit and the largest type. The server stops at the limit and does not make the other codes, so it does not fill its memory. An error needs no choice of codes, so it
     does not depend on an order. When the general code knows all forms, these calls can go to it, and the error becomes the warning.
5. **Do `Set` and `IdSet`, and `Dict` and `IdDict`, get their fields in one order?** *Recommended:* no answer before the trial, because exact codes and the mark in the cell can take most of these look ups away.

## 22. The exact codes: the design for the owner

Written on 2026-12-26, after the trial of [section 21](#21-the-design-of-step-5-exact-codes-from-the-tests). **The owner** made the four decisions on 2026-12-26, each as recommended, and agreed to the start of step 1. The steps 2, 3 and 4 each start with a word of the owner.

### What it is about

```julia
mutable struct Cell{T}
    value::T
end

peek(cell::Cell{T}) where {T} = cell.value
is_dark(cell) = peek(cell) > 128
```

The text of `is_dark` does not say which type `cell` has. In the editor, whose cell has the name `ReactiveCell`, it is the type with `Any` almost each time.

| | What `is_dark` does |
|---|---|
| today | It asks a table: "which method fits this type?" The answer is one code of `peek` for all cells. This code asks the table again for each thing that depends on the type. |
| after | It asks the table one time. The answer is the *exact code* of `peek` for `Cell{Any}`, which knows the type and asks nothing more. |

A question to the table is a *look up*. It costs 16 to 19 ns, and one draw of the editor makes about 98,000 of them. A *list* is the types for which a method gets an exact code, here `Cell{Any}`. An exact code never changes a result. Without one, the program is slower and still correct.

**The trial on 2026-12-26,** with 122 lists for the methods with 15 names:

| | Without | With 122 lists |
|---|---:|---:|
| one draw | 5.6 ms | 5.0 ms |
| one key press | 0.77 ms | 0.64 ms |
| look ups in one draw | 98,262 | 72,413 |
| the compile from nothing with all tests | 25.5 s | 25.5 to 26.0 s |
| the most memory of the compile | 3,045 MB | 3,125 MB |
| the executable | 8.35 MB | 8.47 MB |

### Decision 1, made by the owner: the lists come from a line in the text

**The owner** chose way B on 2026-12-26: `precompile(peek, (Cell{Any},))`. The table has the ways that were compared.

| | A: the tests | B: a line in the text | C: both |
|---|---|---|---|
| Who writes a list | nobody: the server takes the types that came in a test | an agent or the converter: `precompile(peek, (Cell{Any},))` | both |
| Before `build` | each test without a result must run | nothing | as A |
| A run of a test | does not take these codes, so it does not show the speed of the program | has the same codes as the executable | as A for some codes, as B for the others |
| A new type | gets its codes after a test used it | gets none until somebody writes the line | as A |
| An old list | goes away by itself | stays until somebody deletes the line. It is an error when its type is gone. | as A and B |
| In the text | nothing | one line for each list: 122 for the trial. The line of a type with many type parameters is long, up to 1,500 characters. | fewer lines than B |
| Work in the compiler | each block of methods in two forms, with and without these codes, and an order of tests and compile | one new line of the language | both |

**The reasons for B.** A can come later, when the lines become too many. The same text then always gives the same program, and no test must run before a build. 5 copies of methods for the one type `ReactiveCell{Any}` gave 27,464 of the 32,017 look ups that the copies in section 21 took away.
A command shows the lists that came in the tests and that no line names, the most frequent first. So nobody must guess, and the converter can write the lines for the editor.

- In stock Julia the line is correct too: it compiles the method before the first call. When a place of the list is an open type such as `Any`, Julia does nothing and gives `false`.
- The line belongs to its function, as `keeps(area, Algorithm)` does today.
- The owner decided two rules for lists from tests: `build` runs the tests first, and a test ignores such codes. With B they have no case now. They hold again if A comes later.

### Decision 2, made by the owner: the call tests the type itself, with at most 4 lists

**The owner** chose way B on 2026-12-26.

In the trial, two methods, `_recompute!` and `_check_constructed_value`, became a little worse. Only one method fits their calls, so the calls needed no look up. With exact codes, each call must ask which code fits. This makes about 6,850 look ups in one draw.

| | What the call does | Look ups of a draw |
|---|---|---:|
| A: nothing new | It asks the table each time. | 72,413 |
| B: a test in the call | It compares the type of the value with the types of the lists, when there are at most 4. With a hit it calls the exact code directly, and else it asks the table. | about 65,600 or less |
| C: no exact codes for such methods | It calls the one code for all types, as today. | not measured |

**The reasons for B.** The compiler already does this for methods without type parameters, with up to 32 lists of types. The expected gain is 0.11 to 0.13 ms of a draw, computed from the cost of a look up. `peek` and `getindex` make up to 7,077 more such look ups, and no measure shows how many of them B takes away.

### Decision 3, made by the owner: at most 256 lines give one method an exact code

**The owner** decided on 2026-12-26 for a fixed limit for each method with a warning, then for the number 256 and for the codes that stay.

- **The number is 256.** The method with the most exact codes has 69 today, and they all come from the text of its callers. A limit of 64 would make this method slower than now. At 256, one method needs at most about 1.3 s of processor time for all its codes. The other choice was 128.
- **The limit counts only the lines `precompile` of the method.** The owner decided this on 2026-12-26 at 19:35 ("I agree with all", to the question "A or B for the limit"). It takes the place of the first
  decision of the same day, by which the codes of the callers came first and the lines filled the rest up to 256. The compiler can count the lines of one method without a look at the whole program, and an agent
  sees from the lines alone which ones give a code. A new caller in another place then never takes the code of a line away.
- **The codes that stay:** each code that the text of a caller needs, and those of the first 256 lines in the order of the names. So the order of the lines and of the tests changes nothing. The general code does the work for each other type.
- **The warning** stands at each line that gives no code. It names the method, the count of its lines and the limit.
- **One case stays an error,** as section 21 proposes: a method that calls itself with larger and larger types, until the general code knows all forms (fault 169).

### Decision 4, made by the owner: an edit compiles the new exact codes at once

**The owner** chose way A on 2026-12-26.

An edit of `peek` makes its exact codes old. An edit of a struct can take away a type that a line names.

| | When the new exact codes compile | What the agent sees |
|---|---|---|
| A: at once | before the tests, with the other changed code | one state: the tests run the same codes as the program |
| B: later | after the tests, when no other work waits. Until then the general code runs. | the tests start earlier, and the program is slower for a short time |

**The reasons for A.** In the trial, the edit of the method with the most lists needed 0.60 s in place of 0.56 s, with all tests. The edit of `peek` needed the same time as before. For a method at the limit, A costs up to 1.3 s of processor time, divided over the processors.
The approved plan had B for lists from tests, so B comes back if lists from tests come later. A line whose type is gone gives an error in the answer of the edit, as each other text with this type does.

### The steps

Each step is a branch of its own, and it starts and lands only with a word of the owner. The steps are written for the decisions above.

| Step | What it builds | The check |
|---|---|---|
| 1 | the line `precompile(…)` in the language: the reader, the printer, the merge, the uses and the errors | the same lines run in stock Julia; a line with a missing type or without a fitting method gives an error; a save and a load keep the text |
| 2 | the lists in the block of the methods, in the run process and in an executable, from the code of the trial, with the limit and its warning | the 122 lists give at most 72,413 look ups and at least 0.5 ms less for a draw; documents and pictures equal to Julia; a method above the limit gives the warning and correct results |
| 3 | the test of the type in the call | at most 65,600 look ups; a draw and a key press not slower |
| 4 | the command that shows the missing lists, and the converter writes the lines for the editor | 1,000 keys equal to Julia; the compile from nothing at most 2 % more processor time |

### Step 1, built on the branch `precompile-lines`: the places that must know the line

**The owner** agreed to the start of this step on 2026-12-26, and decided that a line that does nothing is an error: when no method fits, or when a type of the list is one that no value has as its own. The other points are choices of the assistant. The branch is `precompile-lines`.

**Decided by the assistant: the line is a method of a function `precompile` of the language,** as `maintains(List, …)` is one of `maintains` ([decision 175](../../documentation/design/architecture-decisions.md#175-a-run-at-level-2-checks-the-condition-of-a-struct-where-a-method-ends-or-calls)). Its slot is `precompile(peek, Cell{Any})`, one for each list, so it has the same words as the line.

| Way | What follows |
|---|---|
| a method of `precompile` (chosen) | Each line is a thing of its own with its own place and comment. The store, the load, the merge and the history know it without a new form. Two branches can add lines for one function without a conflict. |
| a part of the line of the function, as `keeps(area, Algorithm)` | All lists of a function are one text, so two branches that add a list have a conflict. The place of the function can come before a type of the list, and then stock Julia stops with an `UndefVarError`. |
| a new kind of definition | 167 lines in 52 files of `compiler` and `server` ask for the kind of a method, and each one needs a look. |

| Part | The places | What changes |
|---|---|---|
| names | [FixedNames.gl](../../compiler/FixedNames.gl) | `precompile` gets a fixed number. No number is free before the signs, so the numbers of the signs move by one. |
| parser | `parse_definition!` and `parse_function!` in [Parser.gl](../../compiler/Parser.gl) | It reads the line, makes the tree of the method, and refuses `function precompile(…)`. |
| reader | `continue_after_fault!`, `check_definition_parts!`, `get_method_name`, `takes_methods`, `check_condition_name!` and `describe_condition_place` in [Reader.gl](../../compiler/Reader.gl) | The line can start a definition after a fault. The name `precompile` stands only at the top level. |
| printer | `print_statement!` and a function beside `print_maintained_condition!` in [Printer.gl](../../compiler/Printer.gl), and the notes in [Note.gl](../../compiler/Note.gl) | One line, also for a long list. |
| uses | `collect_uses` in [Use.gl](../../compiler/Use.gl) | The line has the function and the types as uses, so a new name of one of them also changes the line. The function is a use of its own, because it is no type. |
| load of a file | `find_language_function!` in [Load.gl](../../compiler/Load.gl) | It knows the start `precompile(`, as it knows `maintains(`. |
| merge, save, whole text | [Merge.gl](../../compiler/Merge.gl), [SavedText.gl](../../compiler/SavedText.gl), [WholeText.gl](../../compiler/WholeText.gl) | No change is expected. Only tests. |
| checker | `compute_body` in [Checker.gl](../../compiler/Checker.gl) and the new file `compiler/PrecompileLine.gl` | It checks the list and gives an answer without code and without calls. In step 1 the line has no effect on the program. |
| answers of the server | `show`, `uses`, `compare`, `explain --facts` | The line has its own name in them, and it is no method that a test or a build must compile. |
| documents | the table of the forms and the messages in [language.md](../../documentation/package/compiler/language.md), [program.md](../../documentation/package/compiler/program.md), one line in [agent-guide.md](../../documentation/guide/agent-guide.md), a new decision | |
| tests | ReaderTest, PrinterTest, BinderTest, LoadTest, MergeTest, SaveTest, WholeTextTest, CheckerTest, and the comparison with stock Julia | |

**The errors.** The middle column is from a run of Julia on 2026-12-26.

| The line | Stock Julia | Giulia |
|---|---|---|
| `precompile(peek, (Cell{Any},))` | `true` | correct |
| the function or a type is missing | `UndefVarError` | an error, as in each other text |
| no method fits, or the count of the types is wrong | `false`, without a message | an error that names the methods of the function |
| a type that no value has as its own: `Any`, an abstract type, a union, `Cell` without its braces | `false`, without a message; `true` when the method has only one exact type there, as `(Cell{Int}, Any)` for `swap(cell::Cell{T}, value::T)` | an error: "write the type that a value has" |
| `precompile(peek, Tuple{Cell{Any}})` or another form | `MethodError` | an error that shows the correct form |
| the same list two times in one text | `true` | an error, as for two equal methods |
| a list for a method without a type parameter | `true` | correct, without an effect: such a method has its code before the run |

**What the step found.**

- **Julia is less strict in one case.** It first cuts the list with the types of the method, so `(Cell{Int}, Any)` is right for `swap(cell::Cell{T}, value::T)`. **The owner** decided on 2026-12-26 that Giulia
  refuses this line, and that the error names the exact type, here `Int`. The error names a type for 6 of the lists with an open type, and these are the ones that Julia compiles. The test in [CheckerTest.jl](../../test/CheckerTest.jl) gives 3,991 lines to
  both: each of the 96 lines that Giulia takes compiles a method in Julia. Giulia refuses more lines only when a type is open, when only the language has the method (`getindex(Vector{Int}, Int)`), or when a
  call of the struct always throws (`Dot("a")`).
- **A line has no facts.** `explain --facts` gave a wrong answer about the line, and now it says that the line is no code.
- **`uses peek(Cell)` names each line of the function `peek`,** also one whose list selects another method of `peek`. Step 2 needs the selected method of each line, and `uses` can then say it exactly.
- **The random programs of the binder have such lines too,** so the comparisons `binder`, `merges`, `loads`, `texts`, `queries` and `histories` check them. Three tests have another seed, because the random programs are others now.
- **Fault 190, a fault that `main` had too, is repaired with this step.** GitHub found it in the round 1006 of `store` and of `servers`, because the random programs are others now. A struct loses the field `size`, and a use
  such as `label.size` keeps the number and the name of the field. No part of the field changes then, so the server did not refresh the owner of the field in the program that it keeps in its memory. When the last such
  use went away later, the answer to this edit, or to its merge, said a second time that the struct lost the field, with a wrong entry in `open_uses` or `texts`. Nothing is refused or accepted by these lists. Now a field
  counts as changed when it gets another owner (`add_field_owner!` and `remove_field_owner!` in [Thing.gl](../../compiler/Thing.gl)). The test is in [FieldNameServerTest.jl](../../test/FieldNameServerTest.jl).
- **The checks at bad4e7c2e and before it, on this computer:** 14 near test files pass. The random comparisons `binder` (8 rounds), `merges` (16), `texts` (200), `queries` (120), `histories` (8), `loads` (200),
  `git-merges` (24), `program-merges` (16) and `field-renames` (24) show no difference. With a seed from the branch that was thrown away after it, `reader` (8 rounds, 80,000 texts), `printer` (2) and
  `language` (2) show no difference to stock Julia. The exact measures and the seed for the land are open.

**Two facts about the lists.**

- An argument that a method declares as `Any` needs an exact type in the line too. For `put(cell::Cell{T}, value)`, Julia refuses `(Cell{Int}, Any)` and takes `(Cell{Int}, Int)`. The exact code depends only on `T`, so the lines with `Int` and with `Float64` for `value` mean one code. Both lines are correct.
- The 122 lists of the trial name only functions. Julia also takes a struct as the first value, as `precompile(Cell{Any}, (Int,))`. Step 1 can leave it out. Step 4 shows whether the other lists need it.

### Step 2, built on the branch `line-codes`: a call takes the exact code of a line

**The owner** agreed to the start of this step on 2026-12-26 ("yes, refuse the inexact line and start step 2"). The branch starts from `precompile-lines`. The points below are choices of the assistant
([decision 268](../../documentation/design/architecture-decisions.md#268-a-call-that-selects-its-method-in-the-run-takes-the-exact-code-of-a-line)).

| Part | The places | What changes |
|---|---|---|
| the codes of the lines | [PrecompileLine.gl](../../compiler/PrecompileLine.gl), `ASK_LINE_CALLS` in [Question.gl](../../compiler/Question.gl) | The question gives the calls that the lines name for one method. `list_line_codes` finds the exact codes that one call can run, and `write_line_function` writes the warning above the limit. |
| the block of a call | `compute_methods_block` and `has_boxed_results` in [SelectionCode.gl](../../compiler/SelectionCode.gl), `add_possible_slots!` in [Selection.gl](../../compiler/Selection.gl) | The exact codes stand behind the rows of the methods, with a bit in the first word. |
| the run | `find_exact_entry` in [Machine.c](../../runtime/Machine.c) | At the first call with some types, it compares the types of the type parameters with each list, and keeps the entry in the table. |
| an executable | `add_block_methods!` in [ExecutableSlots.gl](../../server/ExecutableSlots.gl) | The file has an exact code only when the program makes a value of the type. |

**What the step found.**

- **The run knows a tuple only as `Tuple` or `NamedTuple`** when it selects a method. The first form of this step gave the code with `T` as `Tuple` to such a call. Then `string(T)` was `Tuple`, and in Julia it is
  `Tuple{Int64, Int64}`. So a line for a tuple in the place of `T` gives such a call the code for `Tuple` only when the method does not use `T` itself, and else the line has a warning. The place of the method decides
  it: `T` in `Cell{T}` keeps the whole type, and a tuple in the place of `key` of `get(dictionary::Dict{K,V}, key, default)` is no type parameter.
- **The first measure of the JSON editor, at 1af99cf06 on 2026-12-26: 77,942 look ups for a draw,** and the aim is at most 72,413. Documents and pictures are equal to Julia. A draw takes 86.4 M instructions in place of
  95.1 M, a key 13.1 M in place of 15.9 M, and the executable has 8,422,552 bytes in place of 8,346,072. The other 5,529 look ups had three causes:
  - *A call compared each type of the list,* also at a place that names no type parameter. So the line for `_check_constructed_value` with `DataType` served no call with a `Union`: 1,780 look ups. Only the places with a
    type parameter count now.
  - *A line for a tuple gave no code:* 24 lists, most of them for the dictionaries. The rule for the code for `Tuple` above comes from this.
  - *A line can not name a function:* 6 lists, see below.
- **The second measure, with the repairs of the first two causes: 73,573 look ups.** The executable has an exact code for 116 of the 122 lists. A draw takes 85.5 M instructions in place of
  95.4 M, a key 13.0 M in place of 15.9 M, and the executable has 8,458,584 bytes in place of 8,346,072. Documents and pictures are equal to Julia. The 1,160 look ups above the aim are the
  third cause: a trial copy that takes a line with `Function` has all 122 lines and **72,413 look ups**, the number of the trial of [section 21](#21-the-design-of-step-5-exact-codes-from-the-tests).
- **The third measure, with `typeof(name)` in the last 6 lines, at 8791eb647 on 2026-12-27: 72,413 look ups,** the aim. All 122 lines are in the program and in the executable. Against `main` 80c05cd08, a draw takes 85.1 M
  instructions in place of 95.7 M, a draw with its walk 93.2 M in place of 106.2 M, a key 13.0 M in place of 15.9 M, and the executable has 8,471,576 bytes in place of 8,350,296. Documents and pictures are equal to Julia.
- **The comparisons with stock Julia know the lines, at 15d0c1f41 on 2026-12-27.** `printer`, `language`, `names`, `library`, `types`, `code` and `compiler` found no difference, and `reader` found none before. The random
  programs of `printer` and `language` have lines `precompile` since this step. Two checks did not know them and are corrected: the printer keeps a long line in one line, and a line has no code whose memory a check can count.
- **The code for `Tuple` has the results of Julia.** 76 kinds of steps with 9 types of values, 7 of them tuples, ran with a line and without it: in 684 pairs, 11 are better with the line and none is worse. In 300 random programs
  whose lines have tuples, none is worse and 5 are better. The random programs of [RandomTypeParameter.jl](../../test/RandomTypeParameter.jl) now have such lines.
- **Step 1 accepted a line with `Val`,** as `precompile(choose, (Val,))`. No value has this type itself, so the line did nothing. It is an error now, as each other list with an open type.
- **An exact code can stop where the general code goes on.** 76 kinds of steps with 17 types of values ran with a line and without it. In 185 of the 1,292 pairs, the call without a line gave the result of Julia, most
  often a `MethodError` that a `catch` takes, and the call with the line ended the run. Calls with known types have this gap on `main` too. So a call takes no exact code with a step that stops the run, and the line has a
  warning. After this, no pair is worse with a line, and 12 are better.
- **Open: the same gap in a method that the exact code calls.** The general code of `outer` selects `inner` in the run, and the exact code of `outer` calls the exact code of `inner`, which can have such a step. The
  repair at the root is a step that behaves the same in both codes: the exact code gives the values of the step to the run as values of open types. It changes calls with known types too, so it is no part of this step.
- **An open type beside a struct with an error stopped the compiler,** as `precompile(put, (Cell, Wrong))` when the definition of `Wrong` names a missing type. The first form of this step had this fault, and `main` never had it.
  The random comparisons `loads`, `merges` and `binder` found it, and the near tests did not. The line gets its errors now, and [CheckerTest.gl](../../test/CheckerTest.gl) has the case.
- **Fault 192, a fault that `main` had too, is repaired with this step.** The random comparison `loads` found it in its round 1017, because the random programs are others now. A program has `Cell{Vector{Int}}(value)` and an own method
  of `Cell`, and an edit gives the type parameter of `Cell` the limit `Real`. The kept program answers the question about the default constructor of `Cell{Vector{Int}}` again, and the compiler stopped with "the index 0 is
  outside" in place of the errors about the limit. Now this constructor has no tree, as one of a struct that is gone (`make_constructor_tree` in [Selection.gl](../../compiler/Selection.gl)). The test is in
  [BinderTest.jl](../../test/BinderTest.jl).
- [x] **A list names a function with `typeof(name)`,** as in Julia. **The owner** agreed to this form on 2026-12-27. 6 of the 122 lists of the trial have a value of the type `Function`: five of
  `get!(default::Function, dictionary, key)` and one of `set_cell_computation!(cell, compute::Function)`. For an argument `::Function`, the code is the same for each function, so the line can name any function that is a
  value. With the type `Function` itself, Julia compiles the method only when its text does not call the function. So such a line stays an error, and the error names the form with `typeof`. Each of the 104 lines of the test in
  [CheckerTest.jl](../../test/CheckerTest.jl) that Giulia takes compiles a method in Julia, and 8 of them name a function.

### What stays open

- The run brought 437 lists for all 100 methods with type parameters. The trial had 122 of them. Step 4 measures all.
- Up to 1.2 ms of a draw goes into the look ups that are left. Most of them are in methods without a type parameter, which the exact codes of this design do not reach.
- The whole editor has more types than the JSON editor. Its count of codes is not known.

## 23. A type that only the run knows: the forms after step 4.5

Written on 2026-12-30. The packages that a table needs have texts that compute a type and use it. "Giulia converter" sent five of them, and each one ran on the branch of [step 4.5](#the-design-of-step-45-a-type-is-a-function) against stock Julia. One of them works:
`K = keytype(inner)`, `V = valtype(inner)` and then `Kept{K, V, F, D}(default, inner)`. The others need the forms below. This section has no decision and no design. The work needs a word of the user first.

| Nr. | The form | What Giulia says on the branch |
|---|---|---|
| 1 | `promote_type(S, T)` as a function, also as a value, as in `mapreduce(eltype, promote_type, columns)` and `promote_type(S, T) <: T` | "there is no function or struct promote_type". The same text with an own function of two types works |
| 2 | an array of a type that only the run knows: `Vector{S}(undef, count)` with `S = typeof(value)`. The text has `similar(Vector{S}, count)`, and the language has no `similar` | "`undef`: write `Vector{T}(undef, count)` for an array with `count` elements, and `T[]` for an empty array" |
| 3 | a type of an array as a value that is called: `make_array_type(T, 1)(undef, count)`, where the function gives `Array{T, N}` | the same text |
| 4 | a computed type in the braces of a type that `convert` takes: `convert(AbstractArray{nonmissingtype(T)}, x)` | "`nonmissingtype(T)`: a type is `Int`, …". With a variable `S` in the braces: "S is a variable here" |

Forms 2 and 3 need the same thing: the run makes an array from a type value, as `T[]` does in a general code. Form 4 needs `convert` with a type that only the run knows, which step 4.5 left out.
