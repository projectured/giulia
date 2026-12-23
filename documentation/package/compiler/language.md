# The language of today

> **Kind:** reference · **For:** user, developer · **Status:** current · **Stands on:** [architecture-decisions.md](../../design/architecture-decisions.md)

The language is a part of Julia. A program that the compiler accepts is also a program of stock Julia, and it gives the same result there, also
when the run ends with an error ([decision 1](../../design/architecture-decisions.md#1-a-subset-of-julia-with-the-same-result)). This document
lists each construct that the compiler accepts today. The compiler itself uses nothing else.

## What a program holds

A program holds structs, abstract types, functions and constants. The top level of a text holds nothing else.

| Definition | Form |
| --- | --- |
| a struct that can not change | `struct Name` … `end` or `struct Name <: Supertype` … `end`, with one field in each line |
| a struct that can change | `mutable struct Name` … `end`, also with `<: Supertype` |
| an abstract type | `abstract type Name end`, or `abstract type Name <: Supertype end` |
| a method | `function name(argument::Type)` … `end`, with an optional `::Type` after the arguments. An argument without a type has the type `Any`. An argument can be without a name, as `::Label`. The last arguments can have a default value, as `b::Int = 2`. The arguments after a `;` are keywords, with a default value or without one, as `; color::Int = 0, size::Int`. |
| a method that no caller copies | `@noinline function name(argument::Type)` … `end`, in one line up to the `)`. The code of the method is then in no caller ([decision 18](../../design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)). It stands also before an inner method of a struct. |
| a method of a type | `function Name(argument::Type)` … `end`, where `Name` is a struct. A method that calls `new(...)` is an inner method, and it stands inside its struct, after the fields. |
| a method of a function of the language | `function Base.length(stack::Stack)` … `end`, and for an operator `function Base.:(==)(a::Color, b::Color)` … `end` ([below](#the-own-methods-of-an-operation)) |
| a function without a method | `function name end` |
| a constant | `const NAME = value`, where the value is an integer, `true`, `false` or a text. The value can also be a type, but then [the checker refuses it](#type-parameters-the-text-only). |
| a set of restrictions | `const Name = restrictions(no_outside_effect, exact_types)`, with words of the language and names of other sets. It has no value: only a `keeps` and another set can name it ([decision 154](../../design/architecture-decisions.md#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)). |
| a scoped value | `const NAME = ScopedValue(value)` or `const NAME = ScopedValue{Type}(value)`, with the first value ([below](#scoped-values)) |

A function can have many methods. A method fits a call when each type of the call is a subtype of the type of the method at its place. Of the
methods that fit, the one wins that accepts the fewest types. The compiler selects it before the program runs
([decision 101](../../design/architecture-decisions.md#101-a-call-with-exact-types-gets-its-method-from-the-compiler)). Two methods that fit without a winner are an error that names both, also when Julia selects one of them.

A default value can use the arguments before it, and its type must fit the type of its argument. A method with default values is also a method
for each shorter list of values: `f(a::Int, b::Int = 2)` is also the method `f(Int)`, whose code computes `b = 2` and calls `f(a, b)`. So
the call selects its method as in Julia, and the method with the fewest types wins. Such a method can not have the types of another method of
the function, because Julia keeps only the later one of the two.

A call gives a keyword as `draw(text; size = 14)`, as `draw(text, size = 14)` or as `draw(text; size)`, which gives the variable `size`. The
values before the `;` select the method, and the keywords do not, as in Julia. But a call with keywords selects only among the methods that have
a keyword, when one of them fits. A keyword that the call does not give gets its default value, which can use each argument before it. The order
of the keywords in a call changes nothing.

When the compiler knows the method, a call that gives a keyword that the method does not have, a value that never fits the type of its keyword, or no
value for a keyword without a default value is an error at the call. With a value of an open type before the `;`, the method is selected
when the program runs. Then the call is an error only when it can fit no method, and else the run throws the exception of Julia for each
of the three cases: a `MethodError`, a `TypeError` or an `UndefKeywordError`. A value of an open type for a keyword gets a test when the program runs
too ([decision 144](../../design/architecture-decisions.md#144-a-call-with-keywords-selects-its-method-when-the-program-runs)).

A struct without an inner method has a default constructor: a method with the types of the fields, as in Julia. A call of a struct selects from
its methods and the default constructor, as each other call does
([decision 109](../../design/architecture-decisions.md#109-a-method-of-a-type-is-a-method-of-its-struct-and-the-default-constructor-is-one-of-them)).
A method with exactly the types of the fields takes the place of the default constructor, so it must call `new`. The text of a struct holds its
inner methods after the fields, as Julia reads them, and a method inside a struct that does not call `new` stands after the struct
([decision 110](../../design/architecture-decisions.md#110-a-method-that-calls-new-stands-inside-its-struct-in-the-text)).

A function whose name starts with `test_` and that has no argument is a test. A test must give a `Bool`.

### Type parameters: the text only

The reader, the printer, the store, the merge and the queries know the forms of this table. The checker does not know them yet, so each definition with one has an
error that names the plan, and nothing that uses it can run. The other definitions of the program run as before
([decision 150](../../design/architecture-decisions.md#150-a-type-parameter-is-a-part-of-its-definition-and-a-type-with-braces-is-one-name)).

| Form | What it is |
| --- | --- |
| `struct Box{T}`, `mutable struct Box{K, V<:Item}`, `abstract type Base{T} end` | a type with type parameters. A limit such as `<:Item` says that each value of the parameter is a subtype of `Item`. It can name the parameters before it. |
| `struct Box{T} <: Base{T}` | a supertype with braces, whose types are all exact |
| `function f(a::T, b::Vector{T})::T where {T<:Item}` … `end` | a method with type parameters. `where T` without braces, and more than one `where`, give the same list. |
| `Box{Int}`, `Box{<:Item}`, `Vector{<:Item}`, `Type{Item}`, `Type{T}` | types with types or limits in braces. `Box`, `Vector`, `Type` and `Val` also stand alone. |
| `Val{:dark}`, `Val{3}`, `Val{true}`, `Val{K}` | the only type with a value in braces. `Val{:dark}()` makes its value, and so does `Val(name)`. |
| `Box{Int}(3)`, `T(value)`, `T[]`, `x isa Box{T}` | a type with braces, and a type parameter, in the body of a method |
| `new{T}(value)` | the call that makes the object in an inner method of a struct with type parameters |
| `const Cell = Box{Any}` | a name for a type |

- **One type has one text.** `Vector{<:Any}` is `Vector`, `Pair{Int,<:Any}` is `Pair{Int}`, `T<:Any` is `T`, and `where {S<:T} where {T}` is `where {T, S<:T}`.
- **A method has one slot, also when it has type parameters.** `f(a::Item)` and `f(a::A) where {A<:Item}` accept the same calls, so they are one method with the slot `f(Item)`. A parameter
  that a type of the text can not replace gets a number: `f(a::A, b::A) where {A<:Item}` has the slot `f(#1<:Item, #1)`, and a command can name the method by it.
- **An own method of an operation** can have type parameters. The argument that makes it a method of the program is then a type such as `Box{T}`, or a type parameter with a limit such as
  `T<:Item`. `function Base.length(x::T) where {T}` is an error, because it takes each value.

## The types

| Type | What it is |
| --- | --- |
| `Int`, `Int32`, `Int16`, `Int8`, `UInt64`, `UInt32`, `UInt16`, `UInt8` | the eight types of whole numbers. `Int8` and `Int16` print as a number, `UInt8` and `UInt16` as `0x05` and `0x0005`, as in Julia. |
| `Float64`, `Float32` | the two types of floats. A float has the bits that Julia gives it ([decision 58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia)). `Inf`, `NaN`, `Inf32` and `NaN32` are values of the language. |
| `Char` | a character, with the 32 bits of `Char` in Julia: the bytes of its UTF-8 from the highest byte on. So a character can hold bytes that are no UTF-8, as in Julia. It prints as `repr` of Julia, such as `'a'`, `'\n'` and `'\xff'`. |
| `Symbol` | a name as a value, such as `:size`. Two symbols are equal when their texts are equal. A symbol prints as `repr` of Julia, such as `:size`, `:(==)` and `Symbol("a b")`. |
| `Bool` | `true` or `false` |
| `String` | a text. Its bytes do not change. |
| `Ptr{T}` | an address of C, where `T` is a type of numbers, `Cvoid`, another `Ptr`, or a plain struct. A *plain struct* can not change, and each of its fields has one of these types or is a plain struct. It has the layout of C. An address prints as in Julia, such as `Ptr{Int32}(0x00007f12a4c81010)` ([decision 128](../../design/architecture-decisions.md#128-an-address-comes-only-from-c-and-ptrt-is-a-type-as-vectort-is)). |
| the name of a struct | a struct of the program |
| `Nothing` | the type of the value `nothing` |
| `DataType` | the type of a type, such as the value of `typeof(value)` |
| `Exception` | an abstract type, above each exception. A program can define its own, such as `struct NotFound <: Exception`. |
| `ErrorException` | the exception of `error(text)`, with the field `msg::String`, and of a C function that the system does not have |
| `BoundsError`, `StringIndexError`, `DivideError`, `InexactError`, `DomainError`, `ArgumentError`, `MethodError`, `TypeError`, `UndefKeywordError` | the exceptions of Julia, with their fields ([below](#the-exceptions-of-the-faults)) |
| `WeakRef` | a reference that does not keep its value, with the field `value::Any`, which can change. After a search for free memory, the field is `nothing` when nothing else holds the value ([memory.md](../runtime/memory.md#weak-references)). |
| `Task` | a task, with the fields `state`, which is `:runnable`, `:done` or `:failed`, `result` and `exception`. A program can read them and not change them ([below](#tasks)). `result` and `exception` are `nothing` until the task ends. In stock Julia they show before that a value that `schedule` or `notify` gave to the wait of the task. |
| `Base.Condition` | a list of tasks that wait. The name has the `Base.`, so a program can have a struct `Condition` of its own. |
| `TaskFailedException` | the exception of a wait for a task that failed, with the field `task::Task` |
| `InterruptException` | the exception of Ctrl-C ([below](#the-stop-by-a-person)) |
| the name of an abstract type | each value of a struct below it |
| `Any` | each value |
| `Union{A,B}` | each value of one of the types |
| `Vector{T}` | an array, where `T` is a type of the rows above or an array. An array of one type is no array of another one, as in Julia. |
| `Type{T}`, `Val{:name}`, `Box{T}`, `Box{<:Item}` | types with braces, which the checker refuses until its next step ([above](#type-parameters-the-text-only)) |
| `Cvoid` | the result type of a `ccall` without a result, and the target of an address without a type. `Ptr{Cvoid}` is `Ptr{Nothing}`, as in Julia, and the program shows it so. |
| `Cint`, `Cuint`, `Cshort`, `Cushort`, `Clong`, `Culong`, `Clonglong`, `Culonglong`, `Cchar`, `Cuchar`, `Csize_t`, `Cssize_t`, `Cfloat`, `Cdouble` | other names of the types of numbers, as Julia gives them on Linux with an x86-64 processor. The program holds the type itself, so it shows `Int32` for `Cint`. |

`Any`, an abstract type and a union are *open* types: their values can have more than one type. Each other type is *exact*. An operation, a
field need a value of an exact type. So a program tests a value of an open type before it uses it. A call with a value of an open type selects
its method when the program runs
([decision 106](../../design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)). When
such a call can fit two methods without a winner, the answer of an edit has a warning, and the run stops there for such values
([decision 112](../../design/architecture-decisions.md#112-a-call-that-can-stop-the-run-for-two-methods-without-a-winner-gets-a-warning)).
`===` compares two values of open types as Julia does
([decision 108](../../design/architecture-decisions.md#108--with-two-values-of-open-types-compares-them-by-the-descriptions-of-their-types)). The checker knows the type of a
variable behind a test: `isa`, `=== nothing`, `!`, `&&`, `||`, and a guard such as `x isa Label || return 0`
([decision 102](../../design/architecture-decisions.md#102-the-checker-knows-the-type-of-a-variable-behind-a-test)). A branch whose test can
never hold for the types of the values, such as `x isa Label` for `x::Int`, never runs. As in Julia, it gives no error, no result type and no code.

A variable that gets values of two types has the wider of the two types, or a union with `Nothing`, as in `best = nothing` and later
`best = label`. Two other types are an error.

A struct that can not change lies inside the value that holds it. A struct that can change, an array and a text is an address. A value in a
place of an open type is an address also, and a number there gets a box
([machine-code.md](machine-code.md#what-belongs-to-the-code), [decision 100](../../design/architecture-decisions.md#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box)).

## The statements

| Statement | Form |
| --- | --- |
| an assignment | `name = value`, `value.field = other`, `values[index] = other` |
| a condition | `if` … `elseif` … `else` … `end`. An `if` is a statement and gives no value. |
| a loop | `for name in first:last`, `for name in values`, `for character in text`, `while condition` |
| the measure of a `while` | `declares(ends, measure = high - low)` as the first statement of its body: an expression of the variables that have a value there, which gives an `Int` and follows the rule of a condition. The method then ends by this measure, as far as this loop goes. A `while` in a closure takes a measure too. At the safety level 2, the run ends when the measure at the start of a pass is not smaller than at the start of the pass before, with the reason ``… declares `ends` for a `while`, and its measure `high - low` is not smaller than at the pass before``, and when it is below 0, with ``… is less than 0``. The statement is a part of the content of the method. A request has no facts, so its run does not check the measure of a loop in its own text ([decision 139](../../design/architecture-decisions.md#139-a-while-has-a-measure-of-its-own-at-the-start-of-its-body)). |
| the end of a pass or of a loop | `continue`, `break` |
| the end of a function | `return value`, or a plain `return` in a function that gives no value |
| an exception | `try` … `catch exception` … `finally` … `end`, with `catch` or `finally` or both. The name after `catch` is optional, and its type is `Any`. A `try` is a statement and gives no value. |
| a throw | `throw(value)` with a value of each type, `rethrow()` in a `catch`, `error(text)` |
| a call | each call can be a statement, such as `push!(values, 1)` |
| a side statement of a method | `requires(part <= whole)`, then `provides(share -> share <= 100)`, then `declares(no_outside_effect)`, at the start of the body. Each one is a part of the method beside its content ([program.md](program.md#things-names-and-places)). No variable and no function can have one of the three names. A `declares` names a fact of the method: `no_outside_effect` says that the method has no effect outside of the program, and `outside_effect` says that it has one. `same_result` says that the method gives the same result each time, and it says `no_outside_effect` too ([decision 140](../../design/architecture-decisions.md#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one)). A test declares `no_outside_effect` without a statement. At the safety level 2, the run ends when a method or a test with this declaration reaches a C function without the pure declaration, with the reason ``… declares `no_outside_effect`, and its run called the function `getppid` `` ([decision 122](../../design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)). `reads_only` says that the method changes no object of its arguments, and `writes` names all that it can change, as in `declares(writes, counter, Shape.size)`: an argument, which is its object with each part, and a field of a `mutable struct`, which is this field in each object that the method reaches. The values of a `declares` follow its word: first each value without a name, then each value with a name. At the safety level 2, the run ends when a method with one of these two words changed an argument that its declaration keeps, with the reason ``… declares `reads_only`, and its run changed the argument `shapes` ``, or ``… declares `writes`, and its run changed the argument `shapes` at a place that the declaration does not name``. It also ends at `GC.gc`, `fix_address!`, `free_address!`, and `objectid` of a value that can change, with ``… changed the memory of the run with `GC.gc` ``. A declaration counts where the compiler can not say what the method changes ([decision 123](../../design/architecture-decisions.md#123-a-method-declares-what-it-changes-and-the-declaration-counts-where-the-compiler-can-not-say)). `ends` says that each call of the method ends, and it takes a measure, as in `declares(ends, measure = depth)`: an expression of the arguments that gives an `Int`, and that follows the rule of a condition. The measures count for a cycle of calls. When the methods that declare a measure cut each cycle of calls among the methods of a cycle, each method of the cycle ends by the measures, unless a step of its own says another thing: a `while` without a measure of its own, a `for` whose body can change its array, a C function without the pure declaration, or a call of a method that is not known to end. At the safety level 2, the run ends when the measure of a call is not smaller than the measure of the nearest call of the same method that did not end yet, with the reason ``… declares `ends`, and its measure is not smaller than the measure of the call of `count_nodes(Int)` that it runs in``, and when the measure is below 0, with ``… declares `ends`, and its measure is less than 0``. The compiler does not show that a measure gets smaller. A method in no cycle of calls needs no measure, and a `declares(ends, …)` there gets a warning. A method whose cycle of calls has a cycle without a measure gets the warning ``the measure does not show that the method ends: first(Int) is in a cycle of calls without a measure``. `throws_nothing` says that no exception leaves the method, and `throws` names the types of the exceptions that can leave it, as in `declares(throws, BoundsError, NotFound)`. A type stands for each type under it, so `declares(throws, Exception)` names each exception of the language. The exceptions of a `requires` and of a measure are a fault of the caller, so the declaration does not name them, and a full stack is no part of it either. A step that throws is no error in such a method, because the compiler can not say that the run comes to it. At the safety level 2, the run ends when an exception of another type leaves the method, with the reason ``… declares `throws, NotFound`, and its run threw `BoundsError` ``, and no `catch` takes this end ([decision 152](../../design/architecture-decisions.md#152-a-method-declares-which-exceptions-can-leave-it-and-the-run-ends-where-another-one-is-thrown)). |
| the restrictions of a method | `keeps(Algorithm, reads_only)`, one time, after each `declares`: words of the language and names of sets. Each word is a fact that must hold for the method and for all that it calls, and the compiler must show it without a promise: `no_outside_effect`, `reads_only`, `ends`, `same_result`, `throws_nothing` and `exact_types`. The last one says that no step has a cost that depends on a type that only the run knows: a call that selects its method, a call of a value whose code the run finds, a value that gets a box, a `===` of two values of open types, an `objectid` of a value whose type is open, a `hasmethod` that asks the run, and a part of a tuple that the run finds, as `pair[index]` with parts of different types. A set can not have the name of a word. The run has no check of a `keeps`, because the compiler shows it ([decision 154](../../design/architecture-decisions.md#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)). |

## The expressions

| Expression | Form |
| --- | --- |
| a number, a `Bool`, a text | `12`, `1_000`, `1.5`, `-1.5e3`, `1.5f0`, `true`, `"text"`. A number has decimal digits. A text has `\n`, `\t`, `\r`, `\\`, `\"` and `\$` as the only signs that start with `\`. |
| a character | `'a'`, `'é'`, `'\n'`. A character has one letter, or one of the signs of a text that start with `\`, or `\'`. `'''` is the quote too, as in Julia. |
| a symbol | `:name`, where the name is no keyword, and `Symbol(text)`. `==`, `!=`, `===` and `!==` compare two symbols, and `objectid` of a symbol comes from its text. |
| an operator | `+`, `-`, `-x`, `*`, `/`, `^`, `<`, `>`, `<=`, `>=`, `==`, `!=`, `===`, `!==`, `isa`, `&&`, `\|\|`, `!`, `&`, `\|`, `<<`, `>>>` |
| the order of two values | `isless(a, b)` of two numbers of one type, two characters or two `Bool`. It puts `-0.0` before `0.0`, and `NaN` after each other float, as in Julia. |
| a function for numbers | `div`, `rem`, `xor`; `sqrt(x)` and `round(x)` of a float; `round(T, x)`, which gives a whole number of the type `T`; `reinterpret(T, x)` with a number of the same size |
| a change of the type of a number | the type as a function, such as `Int(x)`, `UInt8(x)` and `Float64(x)`. A number that does not fit ends the run, as does a float with a fraction for a type of whole numbers. A character is its code point here: `Int(c)`, `UInt32(c)` and `Float64(c)` give it, and `Char(n)` gives the character of the code point `n`. |
| a new struct | the name of the struct with a value for each field, or with the values of one of its methods; `new(...)` with a value for each field in a method of the struct |
| a type | `value isa Label`, `typeof(value)`, and the value `nothing` with the test `value === nothing` |
| the question for a method | `hasmethod(f, Tuple{T...})` with the name of a function or of a struct with an inner method, and with written types or `typeof(x)` of a variable ([decision 111](../../design/architecture-decisions.md#111-hasmethod-asks-the-selection-of-the-compiler-or-the-run-process-with-the-block-has-ft)) |
| a call of the method of some types | `invoke(f, Tuple{T...}, values...)` with the function and the types of a `hasmethod`, and with keywords after a `;` ([decision 145](../../design/architecture-decisions.md#145-invoke-calls-the-method-that-the-written-types-select)) |
| a field | `value.field` |
| an array | `T[]`, `[a, b]`, `values[index]`, `length`, `push!`, `pop!`, `popfirst!`, `copy`. `==` and `!=` of two arrays of one type compare the lengths, and then each pair of elements with `==`. `===` asks if they are the same array. |
| a text | `codeunit`, `ncodeunits`, `==`, `String(copy(bytes))`, `text[index]`, which gives the character that starts at the byte `index`, and `for character in text` |
| an error | `error(text)` throws an `ErrorException` with the text |
| the calls that waited at a throw | `catch_backtrace()` in a `catch` |
| a scoped value | `DEPTH[]`, and `with(DEPTH => 1) do` … `end` or `with(f, DEPTH => 1)` ([below](#scoped-values)) |
| a task | `@async value`, `Task(f)`, `schedule(task)`, `wait(task)`, `fetch(task)`, `yield()`, `current_task()` ([below](#tasks)) |
| the clock | `sleep(seconds)`, `time()`, `time_ns()` ([below](#the-clock)) |
| a call that a stop does not end | `disable_sigint(f)` and `disable_sigint() do … end` ([below](#the-stop-by-a-person)) |
| a condition on which tasks wait | `Base.Condition()`, `wait(condition)`, `notify(condition)`, `Base.isempty(condition)` |
| the end of another task | `errormonitor(task)`, `Base._wait2(task, waiter)` ([below](#tasks)) |
| a call of C | `ccall((:name, LIBRARY), Result, (Type,), value)`, where `LIBRARY` is a constant with the name of the library |
| an index of a struct | `grid[]`, `grid[row]`, `grid[row, column]`, and the same with `= value` after it, for a struct with methods of `getindex` and `setindex!` |
| an address of C | `C_NULL`, a `Ptr{Cvoid}`; `address + n` and `address - n`, which is `n` bytes away for each type; `Ptr{T}(address)`, the same address with another type; `==` and `!=`, also of addresses of two types; `Int(address)` and `UInt64(address)` |
| the memory | `GC.gc()`, `objectid(value)`, `fix_address!(value)`, `free_address!(value)` ([memory.md](../runtime/memory.md)) |

A call of C takes and gives only numbers, `Bool` and addresses. An argument with the type `Ptr{T}` takes an address of each type and an array of
numbers, of addresses or of plain structs. A `Ptr{UInt8}` and a `Ptr{Int8}` also take a text. This is the rule of Julia. C gets a struct only by its
address, so a program gives C an array with this struct as its element, such as `[rectangle]`.

An address comes only from C. It is `C_NULL`, a result of a C function, a value in the memory of C, or another address with a number added. So a test
that depends on an address reached a C function, and the server keeps no result of it
([decision 128](../../design/architecture-decisions.md#128-an-address-comes-only-from-c-and-ptrt-is-a-type-as-vectort-is)).

`fix_address!` and `free_address!` are not functions of stock Julia. The file that gives a program to stock Julia defines them there, and
they only keep the value alive ([decision 93](../../design/architecture-decisions.md#93-fix_address-and-free_address-are-functions-that-the-compiler-knows)).

## The own methods of an operation

`a + b`, `grid[1, 2]` and `length(grid)` are calls of functions, as in Julia. A program writes methods of these functions for its own structs, and a
call selects from them as each other call does
([decision 143](../../design/architecture-decisions.md#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)):

```julia
function Base.getindex(grid::Grid, row::Int, column::Int)
    return grid.cells[(row - 1) * grid.width + column]
end
function Base.:(==)(a::Color, b::Color)
    return a.red == b.red
end
```

| What | Functions with own methods |
| --- | --- |
| an index | `getindex(object, parts...)` for `object[parts...]`, and `setindex!(object, value, parts...)` for `object[parts...] = value`. A program writes only the brackets. |
| an operator | `+`, `-`, `*`, `/`, `^`, `<`, `>`, `<=`, `>=`, `==`, `!=`, `!`, `&`, `\|`, `<<`, `>>>`, with as many arguments as the operator |
| a function | `length`, `push!`, `pop!`, `popfirst!`, `copy`, `isless`, `div`, `rem`, `xor`, `sqrt`, `round`, `codeunit`, `ncodeunits`, `wait`, `fetch`, `notify` |
| a change of a type | the name of a type of numbers, `Bool`, `Char`, `Symbol`, `String` |

- **A method needs a type of the program.** At one place or more, it takes only structs and abstract types of the program. So no edit changes what
  `1 + 2` or `values[1]` means. `Base.length(x::Any)`, `Base.length(x::Vector{Color})` and `Base.length(x::Union{Nothing, Color})` are refused.
- **The name has `Base.`** in a definition and not in a call. The printer writes an operator as `Base.:(==)`. The reader also takes `Base.:+`, as Julia does.
- **An operation without an own method** has the method of Julia. `a == b` is `a === b`, `a != b` is `!(a == b)`, `a < b` is `isless(a, b)`,
  `a > b` is `b < a`, `a <= b` is `(a < b) | (a == b)`, and `a >= b` is `b <= a`. So a struct with a method of `==` also has `!=`, and one with a method of
  `isless` has the four orders. Two arrays compare their elements with the `==` of these.
- **The other rules are those of each method:** default values, keywords, conditions, `declares`, the selection of the method with the fewest types, and an error for two methods
  without a winner.
- `===`, `!==`, `isa`, `&&` and `||` are no functions, as in Julia. The functions of the language that are not in the table take no method of a program.

## Closures and functions as values

| Construct | Form |
| --- | --- |
| a closure | `x -> value`, `(x, y::Int) -> value`, `() -> value`, `function (x)` … `end`, `x -> begin` … `end` |
| a closure as the first value of a call | `each(items) do item` … `end` |
| a function as a value | `width`, where no variable has this name |
| a call of a value | `action(x)` where `action` is a variable, `cell.compute(x)`, `make(1)(2)` |
| the type of a value | `value::Type` |
| a local function | `name(x) = value` or `function name(x)` … `end` inside a function, as a statement |

- **The value.** The value after `->` is the value of the closure. A block gives a value only with `return`, as a method does.
- **What stands after `->`.** An assignment, an `if`, a loop, a `try` and a call of a function without a value, such as `push!(values, x)`,
  are statements. A closure with such a statement gives no value. So does `x -> show!(x)` when no method of `show!` gives a value.
- **The variables.** A name that has a value around the closure is that variable. Each other name that the closure assigns is a variable of the
  closure. A closure reads only variables that have a value on each path to it.
- **The result type** is the type of all values that the closure gives, and `Any` when no exact type joins them. As in Julia, a closure can not write it:
  `function (x)::Int` is an error. `return value::Type` gives one value a type.
- **A closure and the function around it share a variable** that can get another value after the closure is made: behind the closure, in it, or in
  the next pass of a loop around both. Each of them sees the new value, as in Julia. A closure copies each other variable when it is made.
- **A variable that belongs to a pass of a loop** is a new one in each pass, and so is the variable of the loop. The closures of one pass share it.
- **A shared variable keeps the type of all its values**, also behind a test with `isa`, because each call can change it. Copy it into another
  variable and test this one: `found = box`, then `if found !== nothing`. A shared variable has a value on each path to the closure. Julia also takes
  a closure whose variable gets its first value later.
- **A local function** is a closure with a name. It has one method, and its uses stand after it. When it calls itself, it needs a written result
  type, as each method does: `function walk(part::Part)::Int`.
- **An argument** is `name`, `name::Type` or `::Type`. It is no keyword, and it has no default value. Without a type it is `Any`.
- **One closure has one printed form.** It is `x -> value` when the block is one short statement without a comment. A longer block is `do` when
  the closure is the first value of a call, and else it is `function (x)` … `end`. A local function is
  `name(x) = value` or `function name(x)` … `end` by the same rule.

**The types.** Each closure and each function has a type of its own below `Function`, and `Function` is below `Any`. A field, an argument or an
array takes any function with `Function`, `Vector{Function}` or `Union{Nothing, Function}`. A message names the type of a closure as
`closure 1 of make_adder(Int)`, and that of a function as `typeof(width)`. A program can not write these two types. Two closures are the same for `===`
when they are one closure of the text with the same values of its variables.

**The result of a call of a value:**

- **When the compiler knows the function,** the result has its type. This is so for `add = x -> x + 1` and then `add(1)`, or for `measure = width` and then `measure(box)`.
- **For each other value,** the run finds the code, and the result has the type `Any`. `value::Type` makes it exact again: `if is_match(item)::Bool`.
- **`value::Type`** gives the value the type `Type`. The run stops with a `TypeError` when the value has another type. The checker refuses a type that the
  value can never have.
- **A function passes on that a call gave no value.** A `return` does not use the value of its call, and neither does a call as a statement. So `return action()` in a function around a block is right for each
  block: when `action` gives no value, the function gives none either, and only a use of its result stops the run. A `provides` that names the result is such a use.

  ```julia
  function call_logged(action::Function, lines::Vector{String})
      push!(lines, "start")
      return action()                                 # a value, or none
  end
  call_logged(() -> push!(lines, "work"), lines)      # right: nobody uses a value
  count = call_logged(() -> length(lines), lines)     # right: the block gives one
  ```

**A call of a value stops the run** in these cases. Each one but the last throws the exception of Julia:

| Cause | Exception |
| --- | --- |
| the value is no function | `MethodError` |
| the function takes another number of values, or values of other types | `MethodError` |
| the value is a function of a method with a keyword that has no default value | `UndefKeywordError` |
| the program uses the result, and the function gave none | none: the run ends, and no `catch` takes it. In Julia the result is `nothing` or the value of the last statement |

**Not in the language yet:** a function of the language as a value, such as `length`, for which a program writes `text::String -> length(text)`; a type as a function,
as in `map(Label, texts)`, for which it writes `text -> Label(text)`; and keywords in a call of a value.

## Tuples

A tuple has a known number of parts, and each part has its own type
([part 6 of the plan of the values](../../../plan/pending/the-language-gets-the-values-of-julia.md#part-6-tuples-and-named-tuples)).

| Construct | Form |
| --- | --- |
| a tuple | `(a, b)`, `(a,)` with one part, `()` with none. After `return` and `=`, the parentheses can go: `return a, b` and `pair = a, b`. |
| the type of a tuple | `Tuple{Int,String}`, `Tuple{}`, and `NTuple{4,Int}` with a written number from 0 to 100, which is `Tuple{Int,Int,Int,Int}` |
| a value that is taken apart | `a, b = value`, `(a, b) = value`, `x[1], point.y = value`, and `a, = value` with the `=` in the line of the comma. A name of `_` only takes a part that nobody uses. |
| a loop that takes each element apart | `for (a, b) in pairs` |
| an argument of a closure that is taken apart | `((a, b),) -> a + b`, `((a, _)::Tuple{Int,Any}, c) -> a + c`, `do (a, b), c` … `end` |
| a part | `pair[2]`, `pair[place]`, `length(pair)`, and `for part in (1, "a")` |
| a comparison | `==`, `!=`, `===`, `!==`, `value isa Tuple{Int,Any}`, `typeof(pair)`, `objectid(pair)` |

- **`Tuple{Int,Any}` accepts `(1, "a")`,** because each part fits, as in Julia. So `Tuple{Int,String}` is below `Tuple{Int,Any}`, and two types with different counts never fit.
- **A written index names the part,** so `pair[2]` has the type of this part, and `pair[3]` of a pair is an error of the edit. `pair[place]` has the type that all parts have, or `Any`. So has the
  variable of a loop over a tuple.
- **`a, b = value` takes a tuple or an array.** The parts that are too many are lost, as in Julia. A tuple with too few parts is an error of the edit, and an array with too few elements throws a
  `BoundsError`. A value of an open type needs `isa` first, and so does each element of a loop.
- **The order of `a, b = value` is that of Julia.** With the values in the text, as in `x[i], i = 2, 9`, the code computes all values and then writes each place from left to right. With another
  value, each variable gets its part when the code reads it, and the fields and the elements get theirs after the last part.
- **`==` compares the parts** by the rules of `==` for their types, and two tuples with different counts are not equal. So a part that is an array is compared element by element, and a method of
  `==` of the program decides about a part that is a struct. `===` compares the parts by the rules of `===`.
- **A part can not change.** `pair[1] = 5` is an error of the edit.
- **In the place of a value of an open type,** a tuple keeps the types of its parts. `value isa Tuple{Int,String}` tests them, and then `value` is a tuple with these types.
- **`((a, b)) -> a` has two arguments,** as in Julia, and `((a, b),) -> a` has one. `function ((a, b))` … `end` has one, as in Julia too. An argument that is taken apart needs its type.
- **One printed form.** The printer writes `a, b = b, a` and `a, b = f()` without parentheses, and each other tuple with them, such as `return (a, b)`. One place alone has parentheses: `(a,) = f()`.
- **Not in the language yet:** `...` in a tuple or on the left side of `=`, a tuple with names such as `(width = 3, height = 4)`, the type `Tuple` without braces, names in names on the left side,
  and an argument of a method that is taken apart. A call selects no method by the types in a tuple that only the run knows: `use(value)` with `value::Any` is refused when a method of `use` has a
  tuple type at this place. With a keyword, as in `use(value; size = 2)`, only the methods that have a keyword count. `typeof` of such a tuple is refused too, and `typeof` of a value of an open
  type stops the run when the value is a tuple.
- **A keyword and a written type of an `invoke` take a tuple.** `add(1; pair = value)` with `pair::Tuple{Int,Int}`, and `invoke(use, Tuple{Tuple{Int,Int}}, value)`, test the count and each part when the
  program runs, and throw a `TypeError` for another value.
- **Three small differences from Julia.** `a, b = "xy"` is refused, and Julia gives the two characters. A loop over `()` is refused, because it never runs. `Tuple{Union{Int,Nothing}}` is not below
  `Union{Tuple{Int},Tuple{Nothing}}`.

## Scoped values

A scoped value is the only state that a program has beside its arguments. A `with` gives it a value for the time of one call:

```julia
const DEPTH = ScopedValue(0)
const LOG = ScopedValue{Union{Vector{String}, Nothing}}(nothing)

function get_depth()
    return DEPTH[]                                  # 0, and 1 while the `with` below runs
end

function test_depth()
    inside = with(DEPTH => DEPTH[] + 1, LOG => String[]) do
        return get_depth()
    end
    return inside == 1 && get_depth() == 0
end
```

- **`with(f, NAME => value, …)`** computes `f` and the values, and calls `f` without a value while each `NAME[]` gives its new value. It gives the result of `f`. The values from before are back
  after it, also when an exception leaves it. The function is a closure, a `do` block or the name of a function.
- **`NAME[]`** gives the value of the innermost `with` that waits, or the first value. A closure reads the value at the time of its call.
- **The type** is the written one, or the type of the first value. Each value of a `with` must fit it. The first value must have this type too: `ScopedValue{Float64}(1)` is an error here, and
  stock Julia makes the number a `Float64`.
- **The first value** is a number, `true`, `false`, a character, a symbol, a text or `nothing`. So no two runs share an object through a scoped value.
- **A scoped value is a definition and no value:** a program writes its name only in `NAME[]` and in the pairs of a `with`. A `with` has one pair or more, and names each scoped value one time.
- **An edit of the first value** also reaches a program that runs, and runs only the tests again that read the first value.
- **The facts of a method:** a read makes the fact "the same result each time" a no, because the result depends on more than the arguments. At the safety level 2, a run ends at a read inside
  of a method that declares `same_result`. So a method that keeps `same_result` can not read a scoped value. When the value can be an object, such as an array, the compiler does not know this object, and a
  method that reads the value can not keep `reads_only`. A `with` breaks `exact_types` only when a scoped value has an open type and its new value gets a box, such as a number for `Union{Int, Nothing}`.

The reasons are in [decision 159](../../design/architecture-decisions.md#159-a-scoped-value-has-its-first-value-in-a-method-and-the-run-takes-back-what-a-with-set).

## Tasks

A program can have many tasks. All of them share one thread: one task runs until it waits or ends, and then the next one runs.

```julia
function count_in_tasks(numbers::Vector{Int})::Int
    counts = Int[]
    tasks = Task[]
    for number in numbers
        push!(tasks, @async begin
            yield()                              # the other tasks run now
            push!(counts, number)                # no lock: a task stops only where it waits
        end)
    end
    for task in tasks
        wait(task)
    end
    return length(counts)
end
```

- **The order is that of stock Julia with one thread.** The tasks that can run stand in one line. `@async`, `schedule`, `yield`, a `notify` and the end of a task put tasks at the end of the line, and
  a wait takes the first one.
- **`@async value`** makes a task and puts it into the line. It gives the task. The value is the body of a closure, so it shares the variables around it. A block has the form `@async begin` … `end`, and it
  gives a value only with `return`. `fetch` of a task that gave no value, with a use of the result, ends the run.
- **`Task(f)`** makes a task that does not run yet, for a function without arguments. `schedule(task)` puts it into the line and gives the task.
- **`wait(task)`** goes on when the task ended. **`fetch(task)`** also gives the value of its function. The value has the type `Any`, so a program writes `fetch(task)::Int`.
- **`yield()`** lets each task that stands in the line run first. **`current_task()`** gives the task that runs.
- **`wait(condition)`** waits until another task calls `notify(condition, value)`, and gives this value. `notify` wakes all tasks that wait, or the first one with `all = false`, and gives their number.
  Without a value, the wait gives `nothing`. `wait(condition)` in a loop with a test is the way to wait for a state, because another task can change the state before the task runs again.
- **An exception** that no `catch` in the task takes ends this task, and the others go on. `task.state` is then `:failed`, and `task.exception` has the exception. Each `wait` and `fetch` of the task throws a
  `TaskFailedException`. When this exception ends the run, the reason of the run names the exception inside of the task and the calls that waited there. A failed task for which nobody waits says nothing, as in Julia.
- **`errormonitor(task)`** gives the task, and writes one line to the standard error when an exception ends it: `UNHANDLED TASK ERROR: ` and the exception. It is an effect outside of the program.
- **`Base.isempty(condition)`** says whether no task waits for the condition. **`Base._wait2(task, waiter)`** puts the task `waiter`, which did not start, into the line when `task` ends. The library uses both, and Julia
  has them with these names.
- **Locks, conditions with a lock, events, timers and channels** are functions of [the library](../library/library.md#the-tasks), such as `lock(owned) do` … `end` and `take!(channel)`.
- **`schedule(task, exception; error = true)`** ends the wait of a task with an exception, which its `try` can take. A task that did not start fails with it. `notify(condition, exception; error = true)` does
  the same for the tasks that wait for the condition.
- **What a new task gets:** the scoped values and the declarations that are active where the program makes it. It gets no `try`, no measure and no `throws` of its maker.
- **The end.** The run ends when its first task ends, which is the one that called the function of the run. The other tasks then go away without their `finally`, as at the end of a program in Julia. A request of an
  instance fails then ([instance.md](../runtime/instance.md#the-tasks-of-a-request)).
- **When each task waits,** the run ends with the reason `each task waits for another one`. No `catch` takes it. Stock Julia hangs there.
- **A task that nobody can wake** goes away at the next search for free memory, without its `finally`, as in Julia.
- **Own methods:** a program writes `Base.wait(event::Event)`, and the same for `fetch` and `notify`, for its own structs.
- **The facts of a method.** A start, a wait and a `notify` change the memory of the run, so the method can not keep `reads_only`, and the result can differ, so it can not keep `same_result`. While a task waits,
  another one can change each object and never wake it, so nothing is known about the end of a wait, and an exception of each type can come out of it. A method that starts a task has each outside effect of the
  body of the task, but the exceptions of the body do not leave the method. A program that only starts tasks can keep `ends`.

**Differences from Julia.** A `$` before a value in an `@async` is refused. So are `@spawn`, `@lock` and `@sync`, and the message names what to write now. `wait` of the task that runs throws an `ErrorException`
with the text of Julia, where Julia throws a type that it does not export. Julia gives a block without `return` the value of its last statement, and this language gives it no value.

### The clock

- **`sleep(seconds)`** lets the task wait for this time or a little longer, and the other tasks run. The number has any number type. When all tasks sleep, the process uses no processor time. A number below 0 and `NaN`
  throw an `ArgumentError`, and a number whose milliseconds do not fit into a `UInt64` throws an `InexactError`, as in Julia.
- **Tasks that sleep** go on in the order of their times. Two with the same time go on in the order of their calls.
- **`time()`** gives the seconds since 1970 as a `Float64`, and **`time_ns()`** the nanoseconds of a clock that nobody sets, as a `UInt64`.
- **The facts of a method.** What the three functions do depends on the machine, so each one is an effect outside of the program. A test that uses them needs `declares(outside_effect)`. `sleep` is also a wait for other
  tasks, as `yield()`.
- **The time limit** of a test and of a request counts the time in which all tasks sleep.

**Difference from Julia.** Julia sleeps for whole milliseconds and 1 ms more, and this language for the time that the program gives.

### The stop by a person

Ctrl-C stops the run of a program with an `InterruptException`, also in a loop without calls. A `catch` can take it, and each `finally` runs.

```julia
function run_steps(steps::Vector{Step})
    try
        for step in steps
            run_step(step)
        end
    catch exception
        exception isa InterruptException || rethrow()
        return "stopped"
    end
    return "ready"
end
```

- **The first task gets the exception,** at once when it runs, and else as the end of its wait. When another task computes at this moment, the first task runs before it. When the first task stands in the
  line already, its wait has its value, and the exception comes after the wait.
- **The place:** the start of a function that calls another one, a loop after at most 1,024 passes, and each wait. A C function comes to its end first.
- **During a `finally` and inside `disable_sigint`,** the stop waits until the end of the block. `disable_sigint(f)` calls `f`, a function without arguments, and gives its value, as in Julia:

  ```julia
  disable_sigint() do
      write_list(file, names)
      write_list(file, sizes)          # the file has both lists, or none
  end
  ```

- **A second Ctrl-C** ends the process when the first one did not arrive yet, without a `finally`.
- **When no `catch` takes the exception,** the run ends with the reason `InterruptException()`. An executable then has the exit code 1. `giulia run` prints the fault of its step and ends.
- **The facts of a method** do not name this exception, as they do not name a full stack. So a method that declares `throws_nothing` keeps its declaration.

**Differences from Julia.** A `finally` of Julia can end in its middle at a Ctrl-C, and here it runs to its end. A script of Julia ends at Ctrl-C without an exception, unless it calls `Base.exit_on_sigint(false)`, and here the
exception comes in each run.

The reasons are in [decision 169](../../design/architecture-decisions.md#169-the-tasks-of-a-program-share-one-thread-and-have-the-order-of-julia). [tasks.md](../runtime/tasks.md) says how the run process does it.

## The cases where the result of Julia needs care

- A throw that no `catch` takes ends the run in both systems. The reason is the text of an `ErrorException`, and the print of another value,
  such as `NotFound("the key")`.
- An index outside an array, a division by zero, a number that does not fit and each other fault of Julia throws the exception of Julia
  ([below](#the-exceptions-of-the-faults)). Without a `catch` it ends the run in both systems, and the reason is a text of Giulia, such as
  `the index 4 is outside, the number of elements is 3`.
- Each block of a `try` is a scope, as a loop is, so a variable that gets its first value inside a `try`, a `catch` or a `finally` has no value
  after the `try`. A `catch exception` with the name of a variable of the function gives the exception to this variable, as in Julia.
- A throw that leaves a method skips the check of its `provides` and of what it declares to change, because the method gives no result.
- A `return`, `break` or `continue` that leaves the block of a `finally` is an error, because it hides the exception that the `finally`
  throws again. Julia permits it.
- `/` of two whole numbers gives a `Float64`. So does `x ^ -2` of a whole number `x`, where the exponent is a written negative number, as
  `literal_pow` of Julia does. A negative exponent in a variable ends the run, but for the base 1 or -1.
- `sqrt` of a negative number ends the run in both systems.
- `text[index]` counts bytes, as in Julia. An index in the middle of a character ends the run, as `StringIndexError` does in Julia, and an
  index outside ends it as `BoundsError` does.
- A byte that continues no character, and the first bytes of a character without their end, are a character of their own in `text[index]`
  and in `for character in text`, as in Julia. Such a character has no code point, so `Int(c)` ends the run, as `InvalidCharError` does. An
  overlong form, such as `0xc0 0x80`, has a code point, as in Julia 1.14.
- `Char(n)` of a code point from 2,097,152 on ends the run, as `CodePointError` does. A negative number, or a float with a fraction, ends the
  run as a number that does not fit into `UInt32`.
- `<`, `<=`, `>` and `>=` compare two characters by their bits, so a character with more bytes comes later, as in Julia.
- `Symbol(text)` of a text with the byte 0 ends the run, as `ArgumentError` does in Julia. The message gives the place of the byte.
- A minus before a value takes the whole power, as in Julia: `-x ^ 2` is `-(x ^ 2)`, and `-2 ^ 2` is -4. `^` takes the rest first:
  `2 ^ 3 ^ 2` is `2 ^ (3 ^ 2)`.
- `^` of a float with an exponent outside of -4,096 to 24,576 ends the run. Julia computes this power with `log` and `exp`, which the language
  does not have.
- An operation that makes a `NaN` can give it other bits than Julia does. LLVM gives `0.0 / 0.0` a positive `NaN` and the processor a
  negative one. So `===` of two `NaN`s can differ from Julia, and a comparison with Julia takes two `NaN`s as equal
  ([decision 58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia)).
- A loop has its own variables, as in Julia. A name that the function or a loop around assigns outside its own loops is the variable of
  that scope, also when a loop assigns it first. Any other name that a loop assigns is a new variable in each pass, and the variable of a
  `for` is always a new one. The compiler rejects a read of a variable of a loop after the loop.
- `String(bytes)` empties the array in Julia. So the language accepts only `String(copy(bytes))`.
- A name has only ASCII letters, digits, `_` and `!`
  ([decision 30](../../design/architecture-decisions.md#30-names-have-only-ascii-letters-and-the-reader-is-our-own)).


## The exceptions of the faults

A `catch` takes the same exception as in stock Julia 1.14, with the same type and the same fields:

| Fault | Exception | Fields |
| --- | --- | --- |
| an index outside of an array or of a text | `BoundsError` | `a` is the array or the text |
| an index in the middle of a character | `StringIndexError` | `string`, `index` |
| a division by zero, and the smallest number divided by -1 | `DivideError` | |
| a number that does not fit into a type | `InexactError` | `func`: `:convert` when both types have the same number of bits, else `:trunc`, and for a float the name of the type, such as `:Int8` |
| `sqrt` of a negative number, a negative exponent of a whole number | `DomainError` | `val`, `msg` |
| `pop!` and `popfirst!` of an empty array, `Symbol` of a text with a byte 0 | `ArgumentError` | `msg` |
| `Char(n)` of a number that is no code point | `Base.CodePointError{UInt32}` | a program can not name this type |
| `Int(c)` of a character whose bytes are not UTF-8 | `Base.InvalidCharError{Char}` | a program can not name this type |
| a call that selects its method and finds none, or two without a winner; a keyword that the selected method does not have | `MethodError` | |
| a call of a value that is no function, or of a function that does not take these values | `MethodError` | |
| `value::Type` with a value of another type | `TypeError` | `func` is `:typeassert`, `context` is `""` |
| a value of a keyword that does not fit the type of the keyword | `TypeError` | `func` is `Symbol("keyword argument")`, `context` is the name of the keyword |
| a value of an `invoke` that has not the written type | `TypeError` | `func` is `Symbol("invoke: argument type error")`, `context` is `""` |
| a call that gives no value for a keyword without a default value, when the program selects the method | `UndefKeywordError` | `var` |
| a C function or its library that the system does not have | `ErrorException` | `msg` |
| a call that needs more than the stack of 8 MB | `StackOverflowError` | |
| a broken `requires` or `provides` | `ConditionError`, a type of the language that stock Julia does not have | `kind`: `:requires` when the caller is wrong, `:provides` when the method is wrong; `value`: what the method gave when the condition names it, else `nothing` |

- **Some fields are not in the language yet:** `i` of a `BoundsError` and `args` of an `InexactError` or a `MethodError` are tuples, `f` of a
  `MethodError` can be a type, which is no value of its own yet, and `expected` and `got` of a `TypeError` hold tuples for an `invoke`. The compiler refuses to
  read them and names the plan that gives them. A program can not make a value of the first three types itself. The print of such an exception shows what the
  field holds now: `BoundsError([5, 2, 3], 6)`, where Julia prints `BoundsError([5, 2, 3], (6,))`.
- **What no `catch` takes:** the limits of Giulia, which Julia does not have: full memory, the time limit, the exponent of a float outside of -4096 to 24576, a use
  of the result of a called value that gave none, and a run in which each task waits. A broken
  declaration ends the run too, because the program then states a wrong fact about itself. A full stack inside a function of a C library ends the run
  ([runtime.md](../runtime/runtime.md#a-full-stack)).
- **A `try` always takes a full stack of its body.** Stock Julia does not count a full stack as a throw of a function. So it removes the `catch` of a call
  that can throw nothing else, and the exception goes to the `try` before it. Stock Julia also warns that a full stack can damage its own state.
- **A `ConditionError`** has no text for the program. The reason of a run that it ends names the condition and the method with the names of now, also
  after a `rethrow()`. Only a broken condition makes one: a program can not call `ConditionError(...)`. A run checks the conditions of its safety level,
  so a program must not use this exception to find its way: at level 0 the same call throws nothing.
- **`catch_backtrace()`** gives the calls that waited at the throw that its `catch` took. A `rethrow()` and the end of a `finally` keep these calls. In stock Julia the value is a vector of
  machine addresses, which differ from run to run. Here it is closed: a program can keep it, pass it on, and print it as `Base.Backtrace()`, and it can not name its type. The answer of
  `giulia evaluate` shows the calls of such a value ([instance.md](../runtime/instance.md#a-request-takes-effect-completely-or-not-at-all)). No function makes a text of it yet.

## What the compiler says about a text that it rejects

The parser knows the syntax of Julia so far that it finds the end of each construct. So a construct outside the language gives a message at its
place, and the definitions after it are read. An error belongs to one definition. A definition that needs one with an error is *blocked*: it has
no error of its own, and it can not run. A call of a method with keywords or default values goes to a slot that the compiler makes from the
definition, and a function that makes such a call is blocked by the definition of the method. In the same way, a function whose call can select the
default constructor of a struct with an error is blocked by the struct.

| Message | When |
| --- | --- |
| `this is not in the language` | a construct of Julia that the language does not have, such as a second `;` in the arguments or a `;` with no keyword after it |
| ``the default value makes a second method f(Int)`` | a default value that gives a method with the types of another method of the function |
| ``draw(String) has no keyword weight`` | a keyword of a call that the method does not have |
| ``the keyword size of draw(String) needs Int, the call gives Float64`` | a value of a keyword that does not fit the type of the keyword |
| ``visit(Vector{Int}, Shape) gives no value; a method that can fit has no `return` with a value`` | a use of the result of a call with a value of an open type, when one of the methods that can fit comes back without a value |
| ``draw(String) needs the keyword size`` | a call that gives no value for a keyword without a default value |
| ``the keyword size needs Int, color gives Float64`` | a default value of a keyword that does not fit the type of the keyword |
| ``area(Box) has no keyword weight; area(Circle) has no keyword weight`` | a call that selects its method when the program runs, and that always throws for each method that can fit: the errors of all of them |
| ``a condition of a method with keywords is not in the language yet`` | a `requires` or a `provides` of a method with keywords; a `declares` there gets ``a `declares` of a method with keywords is not in the language yet`` |
| `` `terminates` is no fact that a method can declare`` | a `declares` with a word that names no fact with a declaration. The words are `same_result` ([decision 140](../../design/architecture-decisions.md#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one)), `no_outside_effect` and `outside_effect` ([decision 122](../../design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)), `reads_only` and `writes` ([decision 123](../../design/architecture-decisions.md#123-a-method-declares-what-it-changes-and-the-declaration-counts-where-the-compiler-can-not-say)), `ends` ([decision 138](../../design/architecture-decisions.md#138-a-method-declares-that-it-ends-with-a-measure-and-a-condition-calls-only-methods-that-end)), and `throws_nothing` and `throws` ([decision 152](../../design/architecture-decisions.md#152-a-method-declares-which-exceptions-can-leave-it-and-the-run-ends-where-another-one-is-thrown)) |
| `` `no_outside_effect` takes no value`` | a value after a word that is not `writes`, `ends` or `throws` |
| `` `ends` takes a measure, as in `declares(ends, measure = count)` `` | an `ends` without a value, with a value of another name, or with more than one value. A measure of another type gets ``the measure needs Int, the value gives Bool`` |
| ``a `while` declares only `ends` with a measure, as in `declares(ends, measure = count)` `` | a `declares` at the start of a `while` with another word, or without exactly one value with the name `measure` ([decision 139](../../design/architecture-decisions.md#139-a-while-has-a-measure-of-its-own-at-the-start-of-its-body)) |
| ``a measure can not call count_nodes(Int), which is in the cycle of calls of the method`` | a measure of a method that calls a method of the cycle of calls of its method. The run computes the measure before it compares it, so such a call does not end |
| ``a `requires` ends, and the compiler can not say that walk!(Vector{Int}, Int) ends`` | a condition that calls a method that is not known to end: a method with a `while` without a measure, with a `for` whose body can change its array, with a C function without the pure declaration, with a call that selects its method when the program runs, or in a cycle of calls that the measures do not cut. A measure gets ``a measure ends, and …``, and for a write ``a measure only reads, `pop!` changes values`` |
| ``a value of a `declares` without a name stands before each value with a name, as in `declares(writes, counter)` `` | a value without a name after a value with a name |
| `` `writes` names what the method can change, as in `declares(writes, counter)` `` | a `writes` without a value; a value with a name there gets ``a value of `writes` has no name`` |
| `` `writes` names an argument, or a field of a struct, as in `declares(writes, counter, Shape.size)` `` | a value of `writes` that is another expression, such as `counter.total` or `1 + 2` |
| `` `throws` names the types of the exceptions that can leave the method, as in `declares(throws, BoundsError)` `` | a `throws` without a type; a value with a name there gets ``a value of `throws` has no name`` |
| ``the argument limit holds no value that can change`` | an argument of `writes` with a type such as `Int` |
| ``Box is no `mutable struct`, so its fields can not change`` | a field of `writes` whose struct can not change |
| ``this assignment changes counter, and the method declares `reads_only` `` | a step that changes an object of an argument in a method that declares `reads_only`. A function of the language gets `` `push!` changes values, and … ``, and a call gets ``add_zero!(Vector{Int}) can change values, and …`` |
| ``this assignment changes counter, and the `writes` of the method does not have it`` | a step that changes an object or a field that the `writes` of the method does not name |
| `` `GC.gc` changes the memory of the run, and no `writes` can have it`` | a step that changes the memory of the run in a method that declares what it changes |
| ``a `requires` only reads, and the compiler can not say what get_total(Vector{Shape}, Counter) changes; the method can declare `reads_only` `` | a condition that calls a method about which the compiler can not say what it changes. For the other fact it is ``…, and the compiler can not say whether … has an effect outside of the program; the method can declare `no_outside_effect` `` |
| ``a `requires` only reads, and the call describe(Shape) selects its method when the program runs; test each value of an open type with `isa` first`` | a condition with a call that has a value of an open type |
| ``a `requires` only reads, and get_total(Vector{Shape}, Counter) declares `writes` `` | a condition that gives an object of an argument to a method that declares `writes` |
| ``the method declares the fact of `outside_effect` in a `declares` before this one`` | a second `declares` of one fact |
| ``a method that declares `same_result` has no effect outside of the program, so it can not declare `outside_effect` `` | the two words in one method |
| ``a `keeps` stands only at the start of the body of a method, one time, after each `declares` and before each other statement`` | a `keeps` at another place, or a second one |
| ``a `keeps` of a method with keywords is not in the language yet`` | a `keeps` in such a method |
| ``there is no restriction and no set Algorithms`` | a name in a `keeps` or in a set that is no word of the language and no set of the program |
| ``Algorithm holds itself`` | a set that holds a set with this set in it |
| ``Algorithm is a set of restrictions, which has no value; name it in a `keeps` `` | the name of a set in an expression |
| `` `f(Shape)` keeps `exact_types` of `Algorithm`, and this call …`` | a step that breaks a word of the set of its method, or for which the compiler can not show the word. The error stands at this step. When the cause is in a method that the step calls, the error has the way to it: ``… and this call can have an effect outside of the program: write_line(Int) calls write_byte(Int), where `ccall((:putchar, LIBC))` has an effect outside of the program`` |
| ``… and this call keeps it only by a promise: read(Shape) declares `reads_only` `` | a word that holds only by a `declares` in what the method calls. A `declares` of the method itself gets ``… and this `declares` is only a promise``, and a measure gets ``… and this `while` ends only by its measure, which is a promise`` |
| ``… and the compiler can not say that this call ends: odd(Int) is in the same cycle of calls`` | the word `ends` in a method of a cycle of calls |
| `` `objectid` of a value that can change can give another result each time, and the method declares `same_result` `` | a method that declares `same_result` and asks for the number of an array or of a `mutable struct`; a C function without the pure declaration, a read of the value of a `WeakRef`, and a call of a method that reaches one of the three get the same error |
| `` `ccall((:getppid, LIBC))` has an effect outside of the program, and the method declares `no_outside_effect` `` | a C function without the pure declaration in a method that declares no effect; a call of a method with an effect gets ``report() can have an effect outside of the program, and …`` |
| ``report() can have an effect outside of the program, and a test has none unless it declares `outside_effect` `` | a test that reaches a C function without the pure declaration, and has no `declares(outside_effect)` |
| ``write `*` between a number or a text and the value after it`` | a value right after a number or a text, which Julia reads as a product, such as `2x`, `1.5e` or `1e1_0` |
| ``write a number with decimal digits, such as `16` or `1.5` `` | a number such as `0x10`, `0b1` or `0x1p3` |
| ``write a digit after the point of a number, such as `1.0`, and no point right after a number`` | a point that Julia does not read as a part of the number, as in `1.+x` and `1.5.x` |
| ``the number does not fit into a `Float64` `` | a float that is too large for its type, such as `1e309`, and the same for `Float32` |
| ``a character has the form `'a'`, with one letter, or with one of …`` | another form of character, such as `''`, `'ab'`, `'\x41'` or `'\u41'` |
| ``a symbol has the form `:name`, where the name is no keyword, or `Symbol(text)` `` | another form of symbol, such as `:end`, `:+`, `:(a)` or `:1` |
| ``Inf is a value of the language`` | a definition with the name of a value of the language, such as `const NaN = 1.0`, and a variable with such a name |
| ``` `round` needs 1 or 2 values, …``` | `round` with no value or with more than 2 values |
| ``` `sqrt` needs a float, … gives …; write `Float64(x)` first``` | `sqrt` or `round` of a whole number |
| ``the characters of a text can not change; make a new text`` | `text[index] = character` |
| ``the top level holds only `struct`, `abstract type`, `function` and `const` `` | another construct at the top level |
| ``write a struct as `struct Name`, `struct Name{T}` or `struct Name <: Supertype`, …`` | another form of struct |
| ``write an abstract type as `abstract type Name end`, …`` | another form of abstract type |
| ``the type Box{Int} is not in the language yet: step 4 of …``, and the same for a name for a type, and for a struct, an abstract type or a method with type parameters | each use of [type parameters](#type-parameters-the-text-only). The definition is right, and the checker does not know it yet. |
| ``write a type parameter as `T`, or as `T<:Item` with the type above it`` | another form in the braces of a `where` or of a struct, such as `T>:Item`, `Int<:T<:Real` or `{}` |
| ``there are two type parameters with the name T`` | `where {T, T}` |
| ``the limit of S can name only the type parameters before it, and not T`` | `where {S<:T, T}` and `where {T<:Vector{T}}` |
| ``Int has a meaning here, so it can not be a type parameter`` | a type parameter with a name of the language |
| `` `T` is a type parameter here, so it can not be a variable`` | an argument, a variable or a loop with the name of a type parameter |
| ``T is a type parameter, so nothing stands in braces behind it`` | `T{Int}` |
| ``nothing stands in braces behind `Int` `` | braces behind another type or function of the language |
| `` `Val` takes a symbol, a whole number, `true`, `false` or a type parameter in its braces, …`` | `Val{Int}`, and a value in the braces of another type, such as `Box{:dark}` |
| ``write `Val{:dark}()` without a value, or `Val(name)` with one`` | `Val{:dark}(x)` |
| ``write each type in the braces here, and not a limit such as `<:Item` `` | `<:Item` in the braces of a supertype or of a call |
| ``only a method that starts with `function` has a `where`; …`` | a `where` of a closure or of a local function |
| ``a type has no `where` of its own: …`` | `Vector{Point{T}} where {T}` in the place of a type |
| ``a method of a type in braces, as `function Box{T}(value) where {T}`, is not in the language; …`` | such a method |
| `` `new{T}` takes no keyword`` | `new{T}(value; size = 1)` |
| ``an `if` is a statement and gives no value`` | an `if` in the place of a value |
| ``a `try` is a statement and gives no value`` | a `try` in the place of a value |
| ``a `try` needs a `catch` or a `finally` `` | a `try` with neither, which Julia does not read either |
| ``an `else` of a `try` is not in the language`` | `try` … `catch` … `else` … `end` |
| ``a `finally` block runs to its end, so that it does not hide an exception`` | a `return`, `break` or `continue` that leaves the block of a `finally` |
| ``` `rethrow()` is only in a `catch` block``` | `rethrow()` outside of a `catch` |
| ``` `rethrow` takes no value; write `throw(exception)` for a new exception``` | `rethrow(value)` |
| ``` `catch_backtrace()` is only in a `catch` block``` | `catch_backtrace()` outside of a `catch`, where Julia gives an empty vector |
| ``` `catch_backtrace` takes no value``` | `catch_backtrace(value)` |
| ``ErrorException is a type of the language`` | a definition with the name of a type of the language, such as `Exception`, `Int` or `Cint`, and a variable with a name of C such as `Cint` |
| ``the field i of BoundsError is not in the language yet, because …`` | a read of a field of an exception that needs a tuple or a function as a value |
| ``BoundsError takes no values yet: the field i …`` | `BoundsError(…)`, `InexactError(…)` or `MethodError(…)`, whose values need these fields |
| ``the operators are `+`, `-`, …`` | another operator |
| ``length is a function of the language; a method of it for a struct has the name `Base.length` `` | a definition with the name of a function, an operator or a type of the language, without `Base.` |
| ``write a method of a function of the language as `function Base.length(argument::Type)`, …`` | another form after `function Base.`, such as `Base.:==`, which Julia does not read either, or a function without a method |
| ``` `typeof` of Julia takes no method of a program here; a program can write methods of …``` | a method of another function of `Base`, such as `Base.show` |
| ``the method of `Base.length` needs an argument that takes only structs and abstract types of the program, …`` | an own method that a call with only types of the language can reach |
| ``a method of `Base.:(+)` has two arguments, as the operator`` | an own method of an operator with another number of arguments |
| ``a method of `Base.setindex!` has the object, the new value and then the parts of the index`` | an own method of `setindex!` with fewer than two arguments |
| ``write `object[index]` for `getindex`, …`` | a call of `getindex` or `setindex!` by its name |
| ``there is no getindex(Stack, Color); the methods for these values are getindex(Stack, Int)`` | an operation whose own methods for this struct do not fit the values |
| ``there is no method isless(Stack, Stack) for the order of two values; write `Base.isless` `` | an order of two structs without an own `isless` or `<` |
| ``an array and a text have one index`` | `values[1, 2]` and `values[]` |
| ``Julia calls `inv` for a written exponent below 0, and `inv` is not in the language`` | an own `^` with a written exponent such as `color ^ -1` |
| ``` `length` takes a keyword only with a method of the program``` | a keyword in a call of a function of the language without an own method for the struct |
| ``write a constant as `const NAME = value`, …`` | a constant with a computed value |
| `` `restrictions(…)` stands only as the value of a constant`` | a set of restrictions at another place |
| ``write a scoped value as `const NAME = ScopedValue(value)` or …`` | a scoped value with a computed first value, or a `ScopedValue(…)` inside a function |
| ``write `with(NAME => value) do … end` or `with(f, NAME => value)`, …`` | another form of `with`, such as one without a pair |
| ``the `with` gives DEPTH two values`` | two pairs with one name, where Julia takes the last one |
| ``DEPTH is a scoped value; `DEPTH[]` is its value`` | the name of a scoped value in another place |
| ``the scoped value DEPTH needs Int, the value gives String`` | a value of a `with` that does not fit |
| ``the scoped value DEPTH needs Int, its first value gives Float64`` | a first value that does not fit the written type |
| ``LIMIT is no scoped value`` | a `with` that names another constant |
| ``write a task as `@async value` or as `@async begin … end`, …`` | an `@async` without a value or with two values, such as `@async x -1` |
| ``a `$` before a value is not in the language; …`` | `@async show(\$x)`, where Julia copies the value into the task |
| `` `@spawn` is not in the language yet; …`` | `@spawn value` and `Threads.@spawn value`; `@lock` gets a message with `lock(name) do` |
| ``write `Task(f)`, where `f` is a function without arguments, …`` | a `Task` of another value, or of a function that takes values |
| ``write `schedule(task)`, …``, ``write `notify(condition)` or …`` | another number of values, or a keyword that Julia does not have there |
| ``write `errormonitor(task)` ``, ``write `Base.isempty(condition)` ``, ``write `Base._wait2(task, waiter)` `` | another number of values, or a keyword |
| ``write `sleep(seconds)` ``, ``sleep needs a number of seconds, …`` | a `sleep` without a value, with two values, or with a value that is no number |
| ``write `disable_sigint() do … end` or `disable_sigint(f)` `` | a `disable_sigint` without a function, or with two values |
| ``wait needs a Task or a Base.Condition, x gives Int`` | a `wait` for another value; `fetch`, `errormonitor` and `Base._wait2` need a task, `notify` and `Base.isempty` a condition |
| ``there is no type Condition; the condition on which tasks wait is `Base.Condition` `` | `Condition` without its `Base.` in a program that has no struct with this name |
| ``write a loop as `for name in first:last`, …`` | another form of loop |
| ``` `...` in a tuple is not in the language yet; …``` | `(a, items...)`, and `a, rest... = items` |
| ``a tuple with names is not in the language yet; …`` | `(width = 3, height = 4)`, `(; width)`, and `(; width, height) = size` |
| ``each part of a tuple goes to a variable, a field or an element, …`` | another form on the left side, such as `a, (b, c) = value` |
| ``write the number of the parts as a number from 0 to 100, …`` | `NTuple{Int}`, `NTuple{101,Int}` |
| ``get_pair() gives Tuple{Int,String}, which has no part 3`` | a written index outside of a tuple |
| ``get_pair() gives Tuple{Int,String}, which has fewer than 3 parts`` | `a, b, c = get_pair()` |
| ``only a tuple or an array gives its parts, value gives Any; …`` | `a, b = value` with another value, and `for (a, b) in values` with other elements |
| ``an argument in parentheses needs the type of a tuple or of an array, …`` | `((a, b), c) -> a + c` without a type of `(a, b)` |
| ``only the run knows whether use(Any) fits use(Tuple{Int,Int}), …`` | a call that would select its method by the types in a tuple |
| ``use has methods that differ only in the types of tuples, …`` | such a function as a value |
| ``the parts of a tuple can not change; …`` | `pair[1] = 5` |
| ``no space stands between an operator and the values of its call, …`` | `- (a, b)`, which Julia does not read either |
| ``write a call of C as `ccall((:name, LIBRARY), …)`, …`` | another form of `ccall` |
| ``write `hasmethod(f, Tuple{T...})` with the name of a function …`` | another form of `hasmethod` |
| ``write `invoke(f, Tuple{T...}, values...)` with the name of a function …`` | another form of `invoke` |
| ``the `Tuple` of `invoke` has 2 types, and the call has another number of values: 1`` | an `invoke` with more or fewer values than types |
| ``the `invoke` needs Box here, shape gives Circle`` | a value of an `invoke` whose type never fits the written type |
| ``the value for `typeof(x)` of a value of an open type is `x` itself in an `invoke` `` | `invoke(f, Tuple{typeof(x)}, y)`, where `x` has an open type |
| ``write `@noinline` right before the `function` of a method, in the same line`` | `@noinline` at another place: before a struct, a `function name end`, a call, a closure or a new line |
| ``write a function as `function name(argument::Type)`, …`` | a function without a name, or a name with another module than `Base` |
| ``write each argument as `name` or as `name::Type` `` | `...` or another value in the place of an argument |
| ``write the arguments with a default value after the others`` | an argument without a default value after one with a default value, as in `f(a::Int = 1, b::Int)` |
| ``write a keyword of a call as `name = value` `` | a typed name or another form after the `;` of a call, as in `f(a; b::Int = 1)` |
| ``` `typeof` takes no keyword``` | a keyword in a call of a function of the language that takes no own method |
| ``the call gives the keyword b two times`` | the same keyword two times in one call |
| ``write the keywords of a call after its other values`` | a value after a keyword, as in `f(b = 1, a)` |
| ``g calls itself and has no written result type`` | a local function that uses its own name, such as `g(n) = g(n - 1)` |
| ``…; a closure can change it at each call, so copy it into another variable, …`` | a use of a shared variable of an open type, also behind a test with `isa` |
| ``length is a function of the language, which is no value; …`` | a function of the language in the place of a value |
| ``a call needs a function, size gives Int`` | a call of a value that is never a function |
| ``closure 1 of f(Int) takes 1 values, the call gives 2`` | a call of a closure that the compiler knows, with another number of values. A value of a type that never fits gets ``the value 1 of closure 1 of f(Int) is Int, x gives String`` |
| ``x gives Int, which is never a String`` | `x::String` for a value that never has this type |
| ``Julia gives a function without a name no result type; …`` | `function (x)::Int` … `end` |
| ``write a function inside another one as `argument -> value`, …`` | another form of closure or local function |
| ``a function with a name is a statement; …`` | a local function in the place of a value |
| ``a path through the closure ends without `return` `` | a block of a closure that gives a value on another path |
| ``an argument of a closure has no default value and is no keyword`` | `(x = 1) -> x`, `(x; y) -> x` |
| ``a call of a value takes no keyword`` | `cell.compute(x; size = 1)` |
| ``a local function has one method, and g has one before this one`` | a second method of a local function |
| ``g is a local function here, so it gets no other value`` | an assignment to the name of a local function |
| ``a has a value before this place, so a local function needs another name`` | a local function with the name of a variable that has a value |
| ``a condition and a `declares` hold no closure; …`` | a closure in a `requires`, a `provides` or a `declares` |
| ``… needs a value of an exact type, … gives …; test it with `isa` first`` | a use of a value of an open type without a test |
| ``a type is `Int`, `UInt8`, …`` | another type |
| ``C takes and gives only numbers, `Bool` and addresses; …`` | another type in a `ccall` |
| ``C takes and gives a struct only by its address; …`` | a struct as a type in a `ccall`. A struct of at most 8 bytes can also go as a `UInt32` or a `UInt64`. |
| `` `Ptr{T}` is the address of a value of C: …`` | `Ptr{T}` with another `T`, such as `Ptr{String}`, `Ptr{Bool}` or a struct that is not plain. For a struct, the message starts with its name. |
| ``Ptr{UInt8} needs another address, x gives Int; …`` | `Ptr{T}(x)` with a number, an array or a text |
| `` `+` moves an address by a whole number of bytes, as in `address + 4`, …`` | an address with another value than a whole number after it, `n + address`, and `address - address` |
| `` `===` finds a Ptr{Int32} and a Ptr{Nothing} always different; write `==` …`` | `===` or `!==` of addresses of two types, such as `address === C_NULL` |

The messages are constants at the start of [Parser.gl](../../../compiler/Parser.gl) and in [Reader.gl](../../../compiler/Reader.gl). The
messages about types come from [Checker.gl](../../../compiler/Checker.gl).

## What the language does not have

The language has no macros but `@async`, `@noinline`, no global state but the scoped values, no type parameters that the checker knows, one thread and no `Dict`.
Each of them has a plan:

| Not in the language | Plan |
| --- | --- |
| type parameters | [a-call-selects-its-method-when-the-program-runs.md](../../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) |
| a field by its name on a value of an open type | [a-field-is-found-by-its-name.md](../../../plan/pending/a-field-is-found-by-its-name.md) |
| macros | [the-macros-are-a-program-of-their-own.md](../../../plan/pending/the-macros-are-a-program-of-their-own.md) |
| tuples with names or of each length, dictionaries, `...` in a call or a method, and the other values of Julia | [the-language-gets-the-values-of-julia.md](../../../plan/pending/the-language-gets-the-values-of-julia.md) |
| a read and a write of the memory of C, `Ref` | [a-program-opens-a-window.md](../../../plan/pending/a-program-opens-a-window.md) |
| the stop and the clock of a task, locks, channels, threads, files and processes | [a-program-has-tasks-files-and-processes.md](../../../plan/pending/a-program-has-tasks-files-and-processes.md) |
| `WeakKeyDict`, the text of an exception and of the calls that waited (`showerror`) | [the-program-gets-its-memory-back.md](../../../plan/pending/the-program-gets-its-memory-back.md) |

[delivery-roadmap.md](../../requirement/delivery-roadmap.md) gives the state of each plan.

## Limits of today

- An operation without a keyword needs values of exact types, also when the struct has an own method for it. Step 5 of
  [the plan of the operations](../../../plan/pending/an-operation-is-a-call-of-a-function.md) selects such a method when the program runs. So `==` of
  two arrays with elements of an open type is refused too.
- `1 == 1.0`, `1 + 1.5` and `[1] == [1.0]` need two values of one type. Step 4 of the same plan converts the numbers.
- `isless` has no method for two texts, two symbols, two arrays or two types of numbers. Julia has them.
- `NAME[]` with a constant `NAME` that is no scoped value is an empty array with elements of a type `NAME`, and not an index of the constant.
- A function of the language is no value: `hasmethod(length, Tuple{Stack})` and `invoke(length, Tuple{Stack}, stack)` are refused.
- A method with keywords has no conditions, and it is no test, also when it has no argument before the `;`.
- `f(items...)` and `draw(text; options...)` are not in the language yet, because they need tuples of each length and tuples with names.
- A default value that does not fit the type of its argument is an error, also when another method of the function takes it. Julia
  then calls the other method.
- `sqrt` and `round` take only a float. Julia also takes a whole number. `round` has no rounding mode and no digits.
- A float is written with decimal digits. Julia also reads `0x1p3`.
- A character is written with a letter or with the signs of a text that start with `\`. Julia also reads `'\x41'`, `'\u41'`, `'\0'`, `'\e'`
  and the other forms of `\`.
- A text has no `length`, and a character is no value of a call of C and of `reinterpret`.
- A symbol is written as `:name` with a name of the language, or as `Symbol(text)`. Julia also reads a keyword, an operator, a number and a
  value in brackets after `:`, such as `:end`, `:+`, `:1` and `:(a)`.
- Two symbols have no `<`, and a symbol has no `string` and no `hash`. Julia orders two symbols by their texts.
- An inner method in another group than its struct stands alone in the text of its group. The language reads this text, and Julia does not.
  Only a `move` or a merge puts an inner method there, because a new method of a struct goes into the group of the struct.
- A method inside a struct that does not call `new` is a method of the struct as one outside of it, so the struct keeps its default constructor.
  Julia gives such a struct no default constructor, so only a call that stops in Julia gives another result.
- A program can not have a function with the name `new`, because `new` is a function of the language. Julia allows it outside of a struct.
- The default constructor takes a value of an open type only when its type is that of the field. Julia converts such a value, such as an
  `Int32` for a field `Int`, and the run then stops, because no method fits.
- A call with values of open types calls the run process each time, also when its table has the row. Part 6 of
  [the plan of the calls](../../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) measures whether the code of the caller must
  read the table itself.
- An address has no `<`, a program can not write `n + address` or `address - address`, and `Ptr{T}(n)` of a number and `pointer(values)` do not exist.
  Julia has all of them.
- `WeakRef(value)` needs a value. Julia also has `WeakRef()`, which is empty from the start: `WeakRef(nothing)` is the same.
- Two `WeakRef` have `===` and no `==`. In Julia, `==` compares their values.
- The mark `@noinline` stands only before the `function` of a method. Julia also takes it before a call.
- `hasmethod` stops the run for two methods without a winner, where Julia gives `false`. The rule of the language finds no winner for some pairs
  where Julia finds one, so it does not give `false`. With written types, the compiler refuses such a question.
- `hasmethod` of a struct with the default constructor is refused. Julia gives `true` for each type that the default constructor converts.
- A `hasmethod` or an `invoke` with `typeof` of a value of an open type takes no union at another place.
- `invoke` of a struct with the default constructor is refused.
- In an `invoke`, the value at the place of `typeof(x)` is `x` itself, when `x` has an open type.
- A warning for two methods without a winner comes from the meets of the call and two methods. It can name meets where a third method wins
  for each list of exact types below them, as `Test.detect_ambiguities` of Julia does. A call gets warnings for at most 64 lists of meets.
- The print of a union names its members with `Nothing` first and the others in the order of their names. Julia puts the types without fields
  first, then the types whose values hold no pointer, and then the others, each group in the order of the names.
- The language takes no union that a variable makes from two types, except a union with `Nothing`.
