# A struct is a function, and a list drops its first item

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with its proposals P1 to P6. The owner asked for a plan for the two gaps that
> [part 5.2 of the library](the-language-gets-the-values-of-julia.md#what-the-first-half-of-part-52-found) found. Step 1 is on `main` since 2026-12-23
> ([what it found](#what-step-1-found)), and step 2 too ([its design in the code](#the-design-of-step-2-in-the-code), [what it found](#what-step-2-found)). The owner ordered step 3 on 2026-12-23. It is
> in work on the branch `short-forms`: the two additions to rule P1 are built ([what step 3 found](#what-step-3-found)), and the file of the library waits for part 3 of the type parameters.

## 1. The goal

The first half of the library for arrays found two forms of Julia that no plan has:

```julia
index = findfirst(==(name), names)            # refused: `==` with one value
shown = filter(!isempty, lines)               # refused: `!` of a function
waiting = popfirst!(queue)                    # moves each item of the queue by one place
```

- **`==(name)` makes a function** that waits for one more value and compares it with `name`. `!isempty` makes the function that gives the opposite of `isempty`. No program can write them:
  `==` and `!` are functions of the language, and [rule P1 of the operations](an-operation-is-a-call-of-a-function.md#2-what-is-decided) asks for a type of the program in each own method.
- **`popfirst!` can not be fast in the library.** The language can only take the last item out of an array. So a queue with 10,000 items moves 9,999 of them for each `popfirst!`. A loop that
  empties a queue with 100 times more items needs 10,000 times as long.

The search for the first gap found a third one below it. In Julia, `==(name)` is a struct with two fields that a program can call. The editor has such structs too, also in its cells:

```julia
struct AtLeast
    bound::Int
end
function (limit::AtLeast)(value::Int)         # refused: the name of a method is missing
    return value >= limit.bound
end
AtLeast(3)(5)                                 # true in Julia
```

This plan answers one question:

**Can a struct be a function, so that `==(name)` and `!isempty` are ordinary code of the library, and can a list drop its first item in the same time for each length, so that a program that does neither pays
nothing?**

| Goal | What this plan gives | Step |
|---|---|---|
| a fast queue | `popfirst!(items)` in 1 to 2 ns for each length | 1 |
| a struct that a program can call | `(limit::AtLeast)(value)`, as in Julia | 2 |
| the short forms of a test | `==(x)`, `!=(x)`, `<(x)`, `>(x)`, `<=(x)`, `>=(x)`, `isequal(x)`, `!test` and `f ∘ g` | 3 |

The first gap and the second one do not need each other. They are in one plan because each of them alone is small.

## 2. What is decided

All choices are proposals of the assistant, which the owner approved with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| P1 | **A struct is a function when it has a method `(limit::AtLeast)(value)`.** The method belongs to its struct, as a constructor does (section 4). **Changed in step 2:** the method belongs to the function `::` of the language, with the struct as its first value ([the reason](#the-design-of-step-2-in-the-code)). | No such form, and the converter writes a closure in its place. The cells ask such a value for its type, `computation isa _UntrackedValue`, and a closure has no type that a text can name. |
| P2 | **`==(x)` is a call of a method in the library,** and it gives a struct `Fix2` of the library, as in Julia (section 5). | A closure at each place. Each of the 98 places of the editor then has a type of its own, and a function such as `findfirst` gets one code for each place. **Also rejected:** a type that only the compiler knows. It needs a rule in each part of the system, and P1 makes it needless. |
| P3 | **Rule P1 of the operations gets two additions:** a comparison with one argument can accept each type, and `Function` counts as a type of the program (section 5). | An own rule for the library. It is a program as each other one ([decision 12 of the values](the-language-gets-the-values-of-julia.md#2-what-is-decided)). |
| P4 | **`popfirst!` is a function of the language, beside `pop!`.** The start of the array moves, and no item does (section 6). | The items move, with `memmove` in the run process. This needs 33 ns with 1,000 items, but 4,700 ns with 100,000. |
| P5 | **The dropped memory itself says where the block starts.** An array without a drop stays as it is, with no more memory and no other code. | A fourth number in each array. It costs 8 bytes and one more write for each array of each program. **Also rejected:** the start of the block moves too. A search walks from block to block in a page, so each gap then needs a value that fills it. |
| P6 | **Items whose size is no multiple of 8 bytes move,** as `Bool`, `UInt8`, `Int32` and `Char`. | One form for all sizes. The number of the dropped items needs 8 bytes, and a dropped `UInt8` has one. A move of 8,000 bytes needs 33 ns. |

## 3. What the editor needs, and what the measures showed

[count-short-functions.jl](../../probe/count-short-functions.jl) read the syntax of the 934 source files of the editor on 2026-12-22:

| Form | Places |
|---|---|
| a comparison with one value: `==(x)` / `!=(x)` / `isequal(x)` / `<=(x)`, `>(x)` and `>=(x)` | 98 / 12 / 8 / 6 |
| `!test` as the first argument of `filter`, `any` and the others | 25 |
| `f ∘ g` / `in(items)` | 7 / 6 |
| a struct that is a function | 16 methods, 2 of them in the cells |
| `popfirst!(items)` / `deleteat!(items, 1)` / `deleteat!(items, 1:n)` | 21 / 10 / 5 |

- **The first half of part 5.2 said "about 190" of the short forms.** That count also took each argument `!flag`, where `flag` is a `Bool`. The right number is 124 comparisons and 25 times `!test`.
- **One place of the editor reads the parts of the function:** `comparison isa Base.Fix2`, then `comparison.f` and `comparison.x`, in `platform/arrangement/ArrangementProgram.jl`. So the type must have the name
  and the fields of Julia.
- **The editor itself has no long queue.** Its largest list with a drop of the first item is the log, with 1,000 entries by default. There, the loop of the library needs about 0.3 us for each new entry. So
  the fast `popfirst!` is for the programs that come, and for the rule that a function of the library needs at most 1.5 times the time of Julia. Today it needs 990 to 1,520 times as long with 10,000 items.

**The drop.** [drop-first-items.c](../../probe/drop-first-items.c) has the form of section 6, and [drop-first-items.jl](../../probe/drop-first-items.jl) measures stock Julia 1.14. The numbers are ns for one `push!` and one
drop, the best of 15 runs, on a machine that did other work too:

| Items in the queue | Bytes of an item | Drop in the code of the caller | Drop as a call | All items move | Julia |
|---|---|---|---|---|---|
| 10 | 8 / 24 | 1.1 / 1.7 | 7.3 / 7.6 | 3.9 / 4.5 | 0.9 / 1.5 |
| 1,000 | 8 / 24 | 0.9 / 1.6 | 7.0 / 7.6 | 33 / 86 | 0.8 / 1.6 |
| 100,000 | 8 / 24 | 1.0 / 2.1 | 7.1 / 8.1 | 4,694 / 19,839 | 0.8 / 1.6 |

- **The drop belongs into the code of the caller,** as the code of `pop!` does. A call costs 6 ns more.
- **1,200 random series with 3,000 changes each** left each array right, with items of 8 to 32 bytes: its items, the place of its block, and no old value before its start.

## 4. A struct that is a function

```julia
struct AtLeast
    bound::Int
end
function (limit::AtLeast)(value::Int)
    return value >= limit.bound
end
function count_large(sizes::Vector{Int})
    return count(AtLeast(3), sizes)
end
```

**The text**

- **The name before the type is the value itself,** as an argument that stands first. `(::AtLeast)(value)` has no name, as in Julia.
- **The type is a struct or an abstract type of the program.** `(shape::Shape)(x)` holds for each struct below `Shape`. A method for `Function`, `Vector{Int}` or `Any` is refused, as rule P1 of the operations asks.
- **The rest is a method as each other:** default values, keywords, conditions and `declares`. The closures refuse keywords in a call of a value, and this stays so for a struct.
- **`struct AtLeast <: Function`** is allowed, as in Julia. Only such a struct fits an argument `test::Function`. Each struct with a method fits an argument without a type.

**In the store**

- **The method belongs to its struct,** as a constructor does. A slot has the text of Julia, `(::AtLeast)(Int)`. The constructor keeps `AtLeast(Int)`.
- **A new name for the struct** changes only its text. `uses AtLeast` finds the methods, and `uses (::AtLeast)(Int)` the calls.

**A call**

- **`limit(5)` is the call of a value** of [the closures](a-call-selects-its-method-when-the-program-runs.md#8-closures-and-functions-as-values), so the text of a call needs nothing new.
- **When the compiler knows the struct,** it selects the method, and the call is direct. A small method is copied into its caller. This is one more case of a call with exact types.
- **When it does not know the struct,** the call reads the description of the type, as it does for a closure. The description names an entry for each number of arguments, `called (::AtLeast)(Any)`. This entry selects
  between the methods, as `called width(Any)` does for a function as a value.
- **A struct without a fitting method** throws the `MethodError` that a value without a method throws today.

**The other parts of the system** treat the value as the struct that it is: its print, its hash, a comparison, a report of a fault, and an update of an instance. An update needs no rule for its code, because
the code belongs to a method of the program, and not to a place in a text as that of a closure.

### The design of step 2 in the code

Written on 2026-12-23, and changed on the same day when the code showed a simpler model. These choices are proposals of the assistant.

- **The call of a struct is a call of the function `::` of the language, and the struct is its first value.** So `limit(5)` has the slot `::(AtLeast, Int)`, and `function (limit::AtLeast)(value::Int)` is a method of `::`,
  as `function Base.length(stack::Stack)` is a method of `length`. Julia does the same: the called value is the first type of the signature of each method. The selection, the default values, the keywords, the conditions, the facts,
  the call with open values and the copy of a small method need no rule of their own.
- **Each answer shows `(::AtLeast)(Int)`,** and a command takes this form. No program can write the name `::`, so it meets no other function. A constructor keeps `AtLeast(Int)`.
- **Section 4 gave the method to its struct, and here it belongs to `::`.** What a person sees is the same: the method stands beside its struct, a new name of the struct changes only its text, `uses AtLeast` finds the methods, and
  `uses (::AtLeast)(Int)` finds the calls. What differs is the list of the methods: one list for `::`, and not one for each struct. So the first method of a struct asks again for the selection of each other call of a struct. The answers stay, so nothing
  else compiles. The functions of the language have the same cost since [decision 143](../../documentation/design/architecture-decisions.md#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs).
  **Rejected:** one list for each struct. A call of a `Shape` must then find the methods of each struct below `Shape`, and each rule of the selection gets a second form.
- **A value of an own abstract type selects as each other open value.** `shape(1)` of a `shape::Shape` calls `select ::(Shape, Int)`, so its result has a known type, and the check finds a call that no method can take. Section 4 wanted the
  description of the type there. Only a value that can also be a closure or a function with a name, such as one of the type `Any` or `Function`, uses the description.
- **The description of a struct with methods names its entries `called ::(AtLeast, Any)`,** one for each count of values, in the list that closures and functions have at the end of their descriptions. A struct without a method has the
  description of today, so a program without this form has the same code.
- **The type of the value is one struct or one abstract type of the program.** Stock Julia refuses `Any` and `Function` there: "cannot add methods to builtin function". It takes a union and `Vector{Int}`, and the language refuses both, by rule P1
  of the operations.

### What step 2 found

Measured and tested on 2026-12-23, on the branch `struct-functions`.

- **Measure 4 holds.** 100,000,000 rounds with two calls that are not copied: a call that the compiler knows takes 1.02 ns for a function and for a struct. A call of an element of a `Vector{Function}` takes 54.8 ns
  for a closure and 55.1 ns for a struct.
- **An error in a method of the call of a struct must block more than its callers.** The test of the form in both servers showed it: the server in the language compiled a test that could reach the method, and the compile failed.
  A function reaches the method also when it puts a value of the struct into a place of an open type, because the description of the struct names the entry. The server in the language now finds these functions in the answers
  about all functions of the program. It does so only while such a method can not run. In a program with 10,000 functions, an edit that makes the error takes 135 ms, and 60 ms for a plain function.
- **An instance must keep the structs too.** After an update, a request that calls the element `tests[1]` with 3 ran the method of the old program, because the code of the request does not name the struct in the array. The instance had a list of the
  types of functions for this case. The list now also has the structs that a place of an open type can hold ([instance.md](../../documentation/package/runtime/instance.md#an-update)).
- **480 random programs with 2,880 calls** give the results of stock Julia. They have methods of the call of structs and abstract types, with default values, and calls of a value
  in a place of the type `Any`.
- **Random edits give the results of an empty store and of stock Julia:** 24 rounds with 1,440 edits, and 70 more programs with 27 edits each. The random definitions have methods of the call of a struct now. The two servers give the
  same answers in 24 rounds.
- **A blocked test can name another error after a load of the same program.** A call that selects its method when the program runs asks its methods in the order of the long numbers of the store. When two of them have an error, the answer
  names one of the two. This holds for plain functions too, so it is a fault of `main` and not a part of this step. The comparison `proof` accepts each of the two errors.
- **An error after "calls itself" depended on the order of the questions.** The compiler can not read a result type after this error, and it took the empty answer as "a method can fit". So the call of a value without a method had the
  message `there is no function or struct ::` in one server and the correct one in the other. On `main`, `push!(shapes, shape)` with a value of an open type had a second error that is wrong. Both places now look at the methods, with
  `has_possible_method`.
- **The exact measures against `main`** (`98a46cec`, three runs): the compiler as a file compiles its source with 0.8 % more instructions, and its first build needs 0.6 % more, because the compiler has 11 functions more. The `set` of an
  edit of the compiler needs 0.9 % more, `list main --in main.gl` 2.0 %, and `uses main wrap` 3.8 %, which is 0.1 million instructions. An edit with its tests needs the same as before. No program without this form has another code.
- **The compiler keeps its seed.** It uses no method of this form itself.
- **The call of an open struct threw a wrong `MethodError` for a tuple,** when two methods take the same count of values and one of them has a tuple type. The random programs of step 3 showed it. The run process selects by the type number of a
  value, and all tuples have one, so no method did fit. The compiler refuses this selection for a function with a name and for a known struct, but it does not see which struct an open value holds. Such a call now ends the run with a reason
  that no `catch` takes. The selection by the types in a tuple is part 6.2 of [the values](the-language-gets-the-values-of-julia.md#part-6-tuples-and-named-tuples).
- **The printer has a fault that `main` has too,** which the new random programs showed: `S1(1, 1, Int32[])[copy(…), S3(1)]` gives a line that is longer than 100 bytes, when the first value in the brackets is long. It is not a part of this step.

## 5. The short forms

This text goes into the library, in `library/function.gl`:

```julia
struct Fix2{F,T} <: Function
    f::F
    x::T
end
function (waiting::Fix2)(value)
    return waiting.f(value, waiting.x)
end
function Base.:(==)(value)
    return Fix2(==, value)
end

struct ComposedFunction{O,I} <: Function
    outer::O
    inner::I
end
function (composed::ComposedFunction)(value)
    return composed.outer(composed.inner(value))
end
function Base.:!(test::Function)
    return ComposedFunction(!, test)
end
```

- **`!=`, `<`, `>`, `<=` and `>=`** have the same method as `==`. `in(items)`, `startswith(text)`, `endswith(text)` and `contains(text)` belong to functions of the library, so they need no rule.
  `in(items)` gives a closure in the first half of part 5.2, and it gets `Fix2` too. `isequal(x)` is like `==(x)` when [plan C](the-program-gets-its-memory-back.md#18-the-design-of-step-4) puts
  `isequal` into the language, and like `in(items)` when it goes into the library.
- **`f ∘ g` is a function of the library with this name,** as [the library is a program](the-language-gets-the-values-of-julia.md#the-library-is-a-program) says. It gives the same struct as `!test`.
- **`!(!test)` gives `test` back,** as in Julia: a method of `!` for a `ComposedFunction` looks if its `outer` is `!`.
- **More than one argument** for the function that `!test` gives waits for `f(items...)`, step 3 of [the values](the-language-gets-the-values-of-julia.md). Until then there is one method for one
  argument and one for two.

**The two additions to rule P1 of the operations.** The rule says that a method of an operation needs a type of the program, so that no edit changes what `1 + 2` means. Both additions keep this:

1. **A comparison with one argument can accept each type.** The language gives `==(x)` no meaning, so such a method takes no call away. This holds for the six comparisons and `isequal`, and not for `+x`, `-x` and `!x`,
   which the language has.
2. **`Function` counts as a type of the program.** A closure, a function as a value and a struct below `Function` come from a program. The language has `!` only for a `Bool`.

A program without the library gets a message at `==(x)`. **Changed in step 3:** it names the method that a program can write and the closure, and not the library, because the library is not on `main`.

**What an edit costs.** `Fix2{typeof(==), String}` is one type for all places that compare with a text. So a new `findfirst(==(name), names)` compiles its own method only, when the program has the same types
at another place. With a closure, each place brings one more code of `findfirst`.

### What step 3 found

- **The text above gives what stock Julia gives** (2026-12-23). [short-forms.jl](../../probe/short-forms.jl) has it in a module of stock Julia 1.14 and compares ten forms, such as `==(x)`, `!test`, `!(!test)`, `f ∘ g ∘ h`
  and `findfirst(==(x), items)`, 10,000 times each with random functions and values of 13 kinds. There is no difference, also in the type and the values of an exception. The values of `f` and `x` are equal too.
- **Each of the six comparisons has exactly one method with one argument in Julia,** which takes each value. So the first addition to P1 takes no method of Julia away.
- **One difference stays:** `==(1)()`, a call without a value, throws an `ArgumentError` in Julia 1.14 and a `MethodError` with this text. Julia has one struct `Fix` for `Fix1`, `Fix2` and the others there. A call with two values
  throws a `MethodError` in both.
- **The reader took a space in brackets for the end of a value also after the first comma,** so it refused `["a", b -c]`. Stock Julia reads `b - c` there, also when a new line stands before the `-`. It is corrected.
- **The two additions are built** on top of `open-operations`, as [decision 177](../../documentation/design/architecture-decisions.md#177-a-comparison-with-one-value-and-the-opposite-of-a-function-are-calls-of-methods-of-the-program). They
  need no new entry of the machine, no new kind of node and no new question. [ShortFormTest.jl](../../test/ShortFormTest.jl) has the text above without its type parameters, and each run agrees with stock Julia, also for values of open types.
- **`Function` can not be the type of the value in `function (f::Function)(y)`,** also with the second addition. Julia refuses it, and it would change each call of a closure.
- **A method `getindex(::Function, ::Int)` stops the tasks of stock Julia,** because Julia has a struct below `Function` that it reads with an index. So no test has it.
- **An edit of a comparison with one value** is measured in [OperationServerTest.jl](../../test/OperationServerTest.jl): a new method `==(value::Int)` runs the two of three tests that called `==` with an `Int`.
- **Julia refuses `for index in 1:<(x)`,** and the reader accepted it. The random comparison `reader` found it at the land. Julia takes `:<` and `:>` for a wrong `<:` and `>:`, and reads `:==` as `:=` and `=`. The reader now
  refuses the three forms, and it accepts them with a space behind the `:`. The first test of the forms had ranges behind `return`, where the language has none, so it showed nothing. A check of 4,032 texts with other pairs of signs
  found no difference.
- **`library/function.gl` has the text of this section since 2026-12-26,** with four differences. The compiler has no `typeof(==)` as a written type, so the methods of the comparisons have no written result. `in(items)` with one value is
  refused by the compiler, so it is not there. A `ComposedFunction` has a method for one value and one for two. `!test` gives an `OppositeFunction`.
- **`!test` is an `OppositeFunction` with a `Bool` as its result.** A library method that calls a closure of its caller needs a written result type, and the compiler refuses `!(n -> n > size)` without one. With the open result of a `ComposedFunction`, a call of
  `!test` needs 34 ns. With a `Bool` it needs 1.8 ns. The difference to Julia is the type of `!test`, and that its result can not be `missing`. The result of `f ∘ g` is open, and the editor calls it at two places.
- **A call of `Fix2` needs 1.0 ns,** and a call of a struct for `==` alone 0.7 ns. The library had this struct before, because a call of a function in a field was a call that the run selects. The type of the function is a type parameter now, so the compiler knows the call.
- **Measure 5 holds for texts and for long lists, and not for 10 numbers.** The struct is not the cause: with the struct for `==` alone, the same search needs 45 ns. A loop by hand needs 3 ns, so the time goes into `findfirst` itself. Its result has the type
  `Union{Nothing,Int}`, so the `Int` gets a box. [A value that can be nothing stays in registers](a-value-that-can-be-nothing-stays-in-registers.md) removes this box, and `findfirst` is in its step 1. The cost of the box alone is not measured. **The owner, 2026-12-26: "Yes to all"** to the recommendation that this time waits for that plan.
- **The sign `∘` between two values** is in the language since step 2 of [the language gets four more signs](../done/the-language-gets-four-more-signs.md): each `f ∘ g` calls a method of the program. The method of the library with
  `ComposedFunction` is in `library/function.gl`, beside the one of `|>`.

## 6. The first item of a list

An array is the address of its items, their number and their room. The items lie in a block. Before them, the block holds the type of the array as a negative number, and the room of the block. A drop moves the
address of the items by one item. The 8 bytes before the items then hold how many items were dropped, as a negative number:

```
                 block                                             array
[a, b, c]        | -type | room 4 |  a   |  b   |  c   |      |    items at a, count 3, room 4
popfirst!        | -type | room 4 |  -1  |  b   |  c   |      |    items at b, count 2, room 3
popfirst!        | -type | room 4 |  -1  |  -2  |  c   |      |    items at c, count 1, room 2
push!(…, d)      | -type | room 4 |  -1  |  -2  |  c   |  d   |    items at c, count 2, room 2
```

- **A room is never negative.** So the sign of the word before the items says if the array has a drop. The start of the block follows from the number.
- **The other operations stay as they are.** An index, `length`, `push!`, `pop!`, `copy` and a loop read the address, the number and the room of the array, and all three are right after a drop.
- **An item larger than 8 bytes** has other words before the last one. The drop clears them when the item has a pointer, so a dropped value does not stay alive. A small negative number is no address in the pages, so the search ignores it.
- **A full array with a drop.** When at least as many items were dropped as live, `push!` moves the items to the start of the block and takes no memory. Else it takes a new block with twice the room, as today. So a queue that
  keeps its length needs a fixed block, and each item moves about once.
- **The run process** finds the block of an array at five places in [Machine.c](../../runtime/Machine.c): the growth, the pages that do not move, the walk, the correction of a pointer, and the check of the tests.
  One function, `get_block`, takes the place of `elements - 8` there.
- **A report that compares two runs** says that each item of the array can have changed, because each one has another index now.
- **An empty array** throws an `ArgumentError`, as `pop!` does.
- **A program can write `Base.popfirst!(queue::Queue)`** for its own struct, as for `pop!`.

**The library.** Its own `popfirst!` goes away. `deleteat!(items, 1)` calls the one of the language. `deleteat!(items, 1:n)` calls it `n` times when fewer items go than stay, and else it moves those that stay, as today.

### What step 1 found

- **The code in the caller** is `write_popfirst!` of [LlvmOperation.gl](../../compiler/LlvmOperation.gl) and the helper `@drop_first` of [LlvmHelper.gl](../../compiler/LlvmHelper.gl). LLVM knows the size of an item, so only one of the
  two ways stays in the code: the drop, or the call that moves the items (P6). This call is a new entry of the machine, `move_bytes`, because the code can hold no address of `memmove`. The entry is `memmove` itself, as `compare` is `memcmp`.
- **A run that compares two programs never uses the dropped places again.** The two runs can drop at different calls, and they must ask for the same memory at the same places. Such a run already gives a full array a new block each time.
- **Only an item with a pointer needs a clear when it drops.** A dropped value must not stay alive. An item of 8 bytes needs none, because the number of the drops takes the place of the address itself.
- **The growth in place needs a setting of its own in the tests,** because each setting with a search turns it off. The comparison `queues` has six settings: the five of `memory`, and one with only the check of the memory.
- **An array that dropped items never grows in place.** The first form had this third way in `grow_array`, and each growth of each array paid for it: `TextWork` needed 4.3 % more instructions, and the compiler 1.3 % more for the same source. The measure 2
  of this plan compared only the code of the program, and the exact measures before the land found it. Now a growth asks one question more, and `grow_after_drops` has the two ways of the design. Both rows are less than 0.1 % worse.
- **Five faults on purpose** in a copy are all found: a drop that keeps the old value, a move that leaves the old places, a moved array that forgets its drop, a search that takes the first item as the block, and a growth
  that forgets the drop. [LanguageTest.jl](../../test/LanguageTest.jl) finds the first two, with a run of 1 MB, and `queues` the others.
- **`Base.popfirst!(queue::Queue)`** needed no code, because the operations of a struct are on `main`, and they hold for each function between `length` and `xor` in the list of the names.
- **An item whose size is no multiple of 8 bytes could drop too,** when the first drop moves the items so that 8 bytes are free before them, and each later one moves only the start. It needs a second way in the code, so it is not built. P6 stays.

| Measure | Limit | Result |
|---|---|---|
| 1: one `push!` and one `popfirst!`, for 10 / 100,000 items, against Julia | 1.5 times | `Int`: 1.39 / 1.37 times. 16 bytes with a pointer: 1.38 / 1.32 times. 32 bytes: 1.46 / 1.42 times. Each number is the largest of three runs on two free cores. One run beside much other work gave 1.53 for 32 bytes and 10 items |
| 2: a program without `popfirst!` | the same code, no worse row | the language program has the same bytes, with 550 functions, and no row of a time or of instructions of a program is more than 0.1 % worse. **The files are larger:** each executable has 8,192 bytes more, about 5.5 %. The run process has only about 650 bytes more, but its code and its constants each go over the end of a page |
| 3: a search with 1,000,000 small arrays, against `main` | 1.02 times | 15.09 against 15.14 ms |

- **Stock Julia must run in a plain process for this measure.** In the process of the tests, the same text needs 3 times as long there, so the first numbers were too good for Giulia.
- **The measure must compare two long calls.** The growth of the queue and the first search for free memory need 1 ns for each pair in Julia when a call has 10,000,000 pairs. A difference with a call without a pair has this time in it, or not, so the
  ratio for 32 bytes and 100,000 items went from 1.24 to 2.20 between two runs. [drop-first-items-times.jl](../../probe/drop-first-items-times.jl) now takes the difference of 50,000,000 and 10,000,000 pairs, and three runs agree within 10 %.
- **Two clears had no use, and they cost up to 0.4 ns for each pair.** The first form cleared the place of each dropped item, and all dropped places again when the items moved to the start of their block. Now only items with a pointer get a clear:
  the place of the dropped item (`has_pointer` of [Description.gl](../../compiler/Description.gl)), and the old places of the live items after the move.

## 7. What an edit costs

These rows come from the real server when their step is done. Those of step 2 are measured, and a test in [OperationServerTest.jl](../../test/OperationServerTest.jl) checks them.

| Edit | Looked at / compiled / tests that run |
|---|---|
| a new body of `(limit::AtLeast)(value::Int)` | the method / the method, its entry `called ::(AtLeast, Any)`, and each function that holds a copy of the method / those that ran it |
| the first method that makes a struct a function | the method / the method, its entry, and the description of the struct / those that stopped because the struct was no function |
| a new `findfirst(==(name), names)`, with types that the program compares already | 1 / 1 / those that ran the changed method. *Measured on 2026-12-26:* the method and its test compile |
| the same, with a new type of `name` | also one code of `findfirst` and one of the call of `Fix2`. *Measured:* four functions compile beside the method and its test. The answer gives their count and not their names |

## 8. The steps

The number of the steps is fixed. Each one ends with its tests green, the documents up to date, and one commit or more.

- [x] **Step 1: `popfirst!`.** Section 6, with a new seed.
  *Done when* 10,000 random series of `push!`, `pop!`, `popfirst!`, `copy` and writes give the arrays of stock Julia, for items of 1 to 32 bytes with and without pointers, and with a search at each check that moves each page it can; and
  measures 1 to 3 hold. *Needs* nothing that is open.
- [x] **Step 2: a struct that is a function.** Section 4: the parser, the reader, the printer, the store, the selection, the entry in the description, the facts, the record of a test, and a program with such a struct in an instance and in an
  executable.
  *Done when* each rule of section 4 has a test that compares with stock Julia, both servers give the same answers, the first two rows of section 7 come from the real server, and measure 4 holds. *Needs* step 3 of
  [the plan of the calls](a-call-selects-its-method-when-the-program-runs.md), the closures, on `main`.
- [ ] **Step 3: the short forms.** Section 5: the two additions to rule P1 of the operations, and the text of the library.
  *Done when* each short form agrees with stock Julia for 10,000 random arguments, also when the program calls the result with a wrong value; the place of the editor that reads `comparison.f` works; the last two rows of section 7
  come from the real server; and measure 5 holds. *Needs* step 2; part 3 of [the type parameters](a-call-selects-its-method-when-the-program-runs.md#the-parts-of-step-4), as the whole group `library/function.gl`; and a function of
  the language as a value, part 4 of step 5 of [the operations](an-operation-is-a-call-of-a-function.md#11-the-steps), which the branch `open-operations` has since 2026-12-23.

**The order.** The cells need step 2, for the two structs in `kernel/cell/CellFaultScope.jl` and `kernel/cell/UntrackedCell.jl`. They also call `popfirst!`, for a list with at most 64 cells, so any form of it is fast enough for them. Step 1 gives it
before the type parameters exist. Step 3 comes with the second half of part 5.2 of the library, because `findfirst` and `filter` wait for the same parts.

## 9. The measures

The limits are proposals of the assistant, which the owner approved with the plan. When a limit does not hold, the step stops for a decision of the owner.

| | Measure | Limit | Experiment |
|---|---|---|---|
| 1 | one `push!` and one `popfirst!` for a queue with 10 and with 100,000 items, against Julia | 1.5 times | 1.1 to 1.3 times in C |
| 2 | a program without `popfirst!`: its machine code, and the exact measures of the system | the same code, and no worse row | — |
| 3 | a search for free memory with 1,000,000 small arrays, against `main` before the step | 1.02 times | — |
| 4 | the call of a struct: known to the compiler / behind an open type | the time of a call of a function / of a closure | — |
| 5 | `findfirst(==(x), items)` with 10 and with 10,000 items, against Julia | 1.5 times | *Measured on 2026-12-26:* 0.4 times for 10,000 numbers, 0.3 times for 10,000 texts, 1.5 times for 10 texts, and **3.2 times for 10 numbers** (38 ns against 12 ns) |

## 10. Not in this plan

- **`pushfirst!` and `insert!` at the front without a move.** Julia keeps room before the items for them. The editor has 19 places with `pushfirst!`, all with short lists. The form of section 6 can use the dropped room for it later.
- **A fast `deleteat!` or `insert!` in the middle.** Each implementation of an array moves items there. A function of the run process with `memmove` makes it about 6 times as fast as the loop of the library, by the numbers above. This is a question for step 6 of the values.
- **`Fix1`.** It is the same struct with the first value. The library gets it when a program needs it.
- **Another call of a value with keywords,** as `limit(5; strict = true)`. The closures refuse it, and no struct of the editor needs it.

## 11. Risks

- **The search and the drop are both in the run process, and a fault there shows late.** So step 1 has the check `GIULIA_CHECK_MEMORY` after each run of its series. The check compares the block of each array with its drop.
- **Branches that wait to land change the same files:** `weak-references` in the run process, and `closures-shared` and `own-operations` in the compiler. Step 1 is small, so it can land after them with one merge.
- **`Fix2` needs three parts that are not on `main`.** If one of them comes late, step 2 is still of use alone, and the first comparison of step 3, in stock Julia, can be done at any time, as the first half of part 5.2 was.
