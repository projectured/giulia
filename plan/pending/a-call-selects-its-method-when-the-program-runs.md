# A call selects its method when the program runs

> **Status (2026-12-17):** approved by the owner, who decided its main points in a discussion on the same day. No step is
> done. It is the second of five language plans for the port of the projectured editor. Step 1
> can start at any time. The other steps start after step 6 of
> [the compiler that compiles itself](the-compiler-compiles-itself.md), so the server and the run process are written one
> time.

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
| 5 | The compiler finds the type of a call that selects its method at run time. A promise is possible, and not necessary. | the owner, 2026-12-16 ([decision 22](../../documentation/design/design-decisions.md#22-the-compiler-finds-the-type-of-an-open-call-and-a-promise-is-possible)) |
| 6 | A call goes to a slot that is named by what the caller knows. A closure is named by its place. The use of a field reads only this field. | proposals of step 1 of the plan of the compiler (decisions 19 to 21) |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

## 3. What the two measures showed

Both measures used the projectured editor in Julia, because Giulia can not run it yet. The unit is one key press in the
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

- The general code is that of Julia. Giulia selects a method in another way, so its loss can be smaller or larger. Step 1 measures this.
- The probe itself makes the calls of general code slower, with and without exact codes. So only the difference counts. An earlier form of
  the probe gave 5 to 18 %.
- Five examples are not in the count. Julia crashed in the first of the four examples with formulas, and `json_file_view` did not end in 3
  minutes. Nobody looked for the causes.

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

**The rule stays:** each accepted program gives the result of stock Julia, also when a call finds no method.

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

**The rule.** A method fits when each argument is of its declared type. Of the methods that fit, the one that accepts the
fewest types wins: each call that fits it must also fit the others. When there is no such method, the run stops, as in Julia:

| Case | In the run | In the answer to the edit |
|---|---|---|
| no method fits | `stopped`: "no method `width` for `Image`" | an error, when no type that the caller can have fits |
| two methods fit, and none of them wins | `stopped`, with both methods | a message that names both. Julia finds 249 such pairs in the editor |

**The table is also the record of a test.** A new process starts with an empty table. When a test ends, the rows are the
selections that it made: "`width` for a `Label` is `width(::Label)`". The store keeps them with the result. After an edit, the
test runs again only when a row would be different now, or when a function that ran has changed. `hasmethod` adds a row too, also
when its answer is "no".

**Rejected:** a machine code for each slot that compares the types one after the other. `print_document` has several hundred methods, and
each new one would compile this code again.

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
  [the bound database](the-program-is-a-bound-database.md) says. This plan refuses such a use. [Plan D](a-field-is-found-by-its-name.md) adds it.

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

- [ ] **Step 1: the probe.** It has two parts, and no compiler.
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
- [ ] **Step 3: closures.** Section 8.
  *Done when* the rows of section 10 with closures hold, and each rule of section 8 has a test that compares with stock Julia.
- [ ] **Step 4: type parameters.** The last rows of section 4, the general code, and the exact codes that the text names.
  *Done when* each test gives the same result with exact codes and with only general codes, and the report has the new rows
  of section 10.
- [ ] **Step 5: the exact codes of the tests, and the command `codes`.**
  *Done when* a second run of each test uses no general code, the set of the exact codes does not depend on the order of the
  tests, and `codes` finds three slow methods that the test put into a program of 1,000 functions.
- [ ] **Step 6: the proof and the measures.** Section 13, with a report in this plan.

## 13. The proof and the measures

**The proof.** 10,000 random edits of random programs with all parts of section 4. After each edit, five things must hold:

1. each kept result is equal to one of an empty store;
2. each test gives the result of stock Julia, also when it stops;
3. each test gives the same result with only general codes;
4. each call selects the method that Julia selects;
5. the order of the tests and the number of the processes change no result and no set of codes.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Nobody measured them.

| | Measure | Limit |
|---|---|---|
| 1 | from an edit of one method to its test results, in a program with 10,000 functions, where one function has 400 methods; median of 100 | 100 ms |
| 2 | a call that selects one of 400 methods at run time, after its first time | the time of Julia |
| 3 | a program with abstract types, closures and type parameters, with exact codes where `codes` proposes them | 1.2 times the time of Julia |
| 4 | the same program with only general codes | a report |
| 5 | the compile of the compiler by itself, which uses no new part | 5 % slower than before this plan |
| 6 | memory that a test process has alone after 10,000 different selections | 1 MB more than today |
| 7 | the number and the size of the machine codes of the program of measure 3, against Julia | a report |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 14. Not in this plan

- **A garbage collector, dictionaries and `try`.** [Plan C](the-program-gets-its-memory-back.md). Until then a box stays in the region of its run.
- **Tuples, keyword arguments and a variable number of arguments.** Plan A. 1,483 methods of the editor have a variable number of
  arguments.
- **A type parameter that is no type,** such as the names of a `NamedTuple`. It comes with plan A.
- **A struct that is called as a function.** 12 methods of the editor do this, and their source can get another form.
- **`which`, `methods` and `invoke`.** They read the program or leave the rule of section 6. The port gives these places another form.
- **Two threads that use one table of selections.** [Plan E](a-program-has-tasks-files-and-processes.md).

## 15. Risks

- **The rule of Julia has special cases.** For types with parameters and unions, Julia selects some methods with rules that are not
  in its manual. The program must give the result of Julia, so each such case must be in the rule or be refused. Step 1
  counts them.
- **Two kinds of code.** A fault in the exact code only shows when a test runs with it. A kept result from the general code
  does not show it. So the proof runs both, but a fault in the compiler can still hide between two proofs.
- **A type parameter with too many types.** One method of the editor has 6,252 lists of types in Julia today. With one code as the normal case, only
  the methods with a type parameter can have this problem. Today these are 170. The answer of `codes` names the number of the codes of each method.
- **The fast places move.** The 200 methods of section 3 come from one key press in one example. Other work can need others,
  and an agent finds them only when it uses `codes`.
- **A test that runs in general code is slower.** After an edit of a method that runs very often, its tests can need several times
  longer, until the exact code exists. So a test can end with `time_over` only because its exact code does not exist yet. The store keeps no
  such result, and the next run uses the exact code.
