# The language of today

> **Kind:** reference · **For:** user, developer · **Status:** current · **Stands on:** [architecture-decisions.md](../../design/architecture-decisions.md)

The language is a part of Julia. A program that the compiler accepts is also a program of stock Julia, and it gives the same result there, also
when the run ends with an error ([decision 1](../../design/architecture-decisions.md#1-a-subset-of-julia-with-the-same-result)). This document
lists each construct that the compiler accepts today. The compiler itself uses nothing else.

## What a program holds

A program holds structs, abstract types, primitive types, functions and constants. The top level of a text holds nothing else.

| Definition | Form |
| --- | --- |
| a struct that can not change | `struct Name` … `end` or `struct Name <: Supertype` … `end`, with one field in each line. A field can have the name `in`, as `process.in` of [a program](../library/library.md#commands-and-programs). |
| a struct that can change | `mutable struct Name` … `end`, also with `<: Supertype` |
| the condition of a struct | `maintains(List, list -> list.count <= length(list.items))`: what each value of the struct keeps. The name before `->` is that of the value, and the condition gives a `Bool`. It is a definition of its own with the name `maintains(List)`, and a struct has one: `&&` joins more conditions. For a struct with type parameters, `maintains(Box, box -> …)` is the condition of each type of the struct, and `maintains(Box{Int}, box -> …)` is that of one type. The condition can not name `T`. A value of an open type can be the condition, as in an `if`: the run throws a `TypeError` when it is no `Bool`. The condition only reads and it ends, as a `requires`, and it gives the same result each time. It reads only the value: its fields and its arrays, with the arrays and the structs that can not change in them. A struct that can change is another object: the condition can compare it with `===` and not read it. The value itself goes to no method. No method calls the condition, and stock Julia does not check it. The compiler checks these rules and finds the steps of the methods that can break the condition ([server.md](../server/server.md#the-steps-that-can-break-the-condition-of-a-struct)), and a run at the safety level 2 checks the values ([below](#the-check-of-the-condition-of-a-struct)). |
| an abstract type | `abstract type Name end`, or `abstract type Name <: Supertype end` |
| a primitive type | `primitive type Name 16 end`, or `primitive type Name <: Supertype 16 end`, with 8, 16, 32 or 64 bits ([below](#a-type-as-a-number-of-bits)) |
| a method | `function name(argument::Type)` … `end`, with an optional `::Type` after the arguments. An argument without a type has the type `Any`. An argument can be without a name, as `::Label`, and `_` is [an argument that nobody reads](#a-name-for-a-value-that-nobody-reads). The last arguments can have a default value, as `b::Int = 2`. The arguments after a `;` are keywords, with a default value or without one, as `; color::Int = 0, size::Int`. `cells::Cell...` before the `;` [takes each other value](#a-method-with-any-number-of-values-and-the-elements-of-a-list), and `options...` as the last keyword [takes each other keyword](#keywords-from-a-value). |
| a method with any number of values | `function name(first::Type, rest::Type...)` … `end` ([below](#a-method-with-any-number-of-values-and-the-elements-of-a-list)) |
| a method that no caller copies | `@noinline function name(argument::Type)` … `end`, in one line up to the `)`. The code of the method is then in no caller ([decision 18](../../design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)). It stands also before an inner method of a struct. |
| a method of a type | `function Name(argument::Type)` … `end`, where `Name` is a struct or an abstract type. A method of a struct that calls `new(...)` is an inner method, and it stands inside its struct, after the fields. |
| a method of a function of the language | `function Base.length(stack::Stack)` … `end`, and for an operator `function Base.:(==)(a::Color, b::Color)` … `end` ([below](#the-own-methods-of-an-operation)) |
| a short method | `area(box::Box) = box.width * box.height`, also with `where {T}`, with `Base.length(stack::Stack) = …` and with a block `begin` … `end` ([below](#the-short-forms)) |
| a mark before a method | `@inline` or `Base.@propagate_inbounds` right before a method, and `@nospecialize(argument::Type)` at an argument. They change nothing in Giulia ([below](#the-marks)). |
| a text above a definition or a field | `"The area of a box."` or `"""…"""` above a function, a struct, a type, a constant, `function name end` or a field. It holds no value ([below](#a-text-above-a-definition)). |
| a function without a method | `function name end` |
| the restrictions of a function | `keeps(area, Algorithm, ends)`: the name of the function, then words of the language and names of sets. Each method of the function keeps them, also a later one and one with keywords ([below](#the-set-of-a-function)). The line takes the place of `function area end`. |
| the types for which a method has a code of its own | `precompile(peek, (Cell{Int},))`: the function or the struct, and the types of the values of a call ([below](#the-line-precompile)). It is a definition of its own with the name `precompile(peek, Cell{Int})`. |
| a constant | `const NAME = value` or `const NAME::Type = value`. The value is any expression, such as `make_color(255, 255, 255)`, and it never changes ([below](#constants)). The value can also be a type, and the constant is then a name for this type, as `const Cell = Box{Any}`. |
| a set of restrictions | `const Name = restrictions(!outside_effect, exact_types)`, with words of the language and names of other sets. It has no value: only a `keeps`, of a method or of a function, and another set can name it ([decision 154](../../design/architecture-decisions.md#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)). |
| a scoped value | `const NAME = ScopedValue(value)` or `const NAME = ScopedValue{Type}(value)`, with the first value, which is a literal or computed as [the value of a constant](#constants) ([below](#scoped-values)) |

A function can have many methods. A method fits a call when each type of the call is a subtype of the type of the method at its place. Of the
methods that fit, the one wins that accepts the fewest types. The compiler selects it before the program runs
([decision 101](../../design/architecture-decisions.md#101-a-call-with-exact-types-gets-its-method-from-the-compiler)). Two methods that fit without a winner are an error that names both, also when Julia selects one of them.

### The set of a function

```julia
const Algorithm = restrictions(!outside_effect, ends)

keeps(area, Algorithm)

function area(shape::Box)
    return shape.width * shape.height
end

function find_total(shapes::Vector{Shape})
    keeps(Algorithm)
    total = 0
    for shape in shapes
        total = total + area(shape)          # the call selects its method when the program runs
    end
    return total
end
```

- **A method keeps the words of its function and those of its own `keeps`.** So a method can keep more than its function, and never less.
- **A call that selects its method keeps four words of the function:** `!outside_effect`, `!writes`, `same_result` and `ends`, because each method that it can select keeps them. A new
  method does not change this, so no caller gets a new check. The other words hold for each method and not for the call. The call never keeps `exact_types`. It throws when no method fits,
  so it does not keep `!throws`. It can put its result into a box, so it does not keep `!makes`. And the compiler does not know who holds an object after it, so it does not
  keep `keeps_nothing` and `fresh_result`.
- **The set of a method does not help such a call.** Only the line of the function says something about the methods that come later.
- **The line has one place in a program,** and a comment above it is the comment of the function. `function area end` takes the set away, and a new method does not.
- **A struct and a function of the language, such as `length`, have no such line.** Their methods can have a `keeps` of their own.
- **A default value is a part of the method.** The call `f(1)` of `f(a::Int, b::Int = g(a))` runs `g(a)`, so the rule of a set holds for each default value too, also for the own `keeps` of
  a method.

A default value can use the arguments before it, and its type must fit the type of its argument. When only the run knows the type of the value, as in
`f(items::Vector{Any}, size::Int = items[1])`, the call without this argument selects its method with the value, and it throws a `MethodError` when no method takes it. Such a value is an error when a later
default value names its argument and reads a field, as `size = first.size` in `f(items::Vector{Any}, first::Label = items[1], size = first.size)`, also for keywords. A method with default values is also a method
for each shorter list of values: `f(a::Int, b::Int = 2)` is also the method `f(Int)`, whose code computes `b = 2` and calls `f(a, b)`. So
the call selects its method as in Julia, and the method with the fewest types wins. Such a method can not have the types of another method of
the function, because Julia keeps only the later one of the two.

When `f(a, b)` can select only its own method, the method `f(Int)` has the written result type of this method. So a function can give a closure of
its own to `f(a::Int, b::Int = 2)::Int`, also when the call leaves out `b` and the closure calls the function again. When another method can fit too, as
`f(a::Int, b::String)` beside `f(a::Int, b = 2)::Int`, the result of `f(Int)` comes from the call `f(a, b)`, as in Julia. A function that calls itself through such a
method needs a written result type of its own.

A call gives a keyword as `draw(text; size = 14)`, as `draw(text, size = 14)` or as `draw(text; size)`, which gives the variable `size`. The
name of a keyword is no variable of the method that calls, so `draw(text, size = size)` can give the constant `size`. The
values before the `;` select the method, and the keywords do not, as in Julia. But a call with keywords selects only among the methods that have
a keyword, when one of them fits. A method without a keyword takes no call with one, also not when its default values lead to a method that has the keyword.
A keyword that the call does not give gets its default value, which can use each argument before it. When only the run knows the type of this value, as in `gap::Int = STYLE[:gap]`, the run tests it. The call computes each
default value first, and then it throws a `MethodError` for one that does not fit, as in Julia. The order of the keywords in a call changes nothing.

When the compiler knows the method, a call that gives a keyword that the method does not have, a value that never fits the type of its keyword, or no
value for a keyword without a default value is an error at the call. With a value of an open type before the `;`, the method is selected
when the program runs. Then the call is an error only when it can fit no method, and else the run throws the exception of Julia for each
of the three cases: a `MethodError`, a `TypeError` or an `UndefKeywordError`. A value of an open type for a keyword gets a test when the program runs
too ([decision 144](../../design/architecture-decisions.md#144-a-call-with-keywords-selects-its-method-when-the-program-runs)).

A struct without an inner method has a default constructor: a method with the types of the fields, as in Julia. Another one
[changes its values](#two-kinds-of-numbers). A call of a struct selects from its methods and the default constructors, as each other call does
([decision 109](../../design/architecture-decisions.md#109-a-method-of-a-type-is-a-method-of-its-struct-and-the-default-constructor-is-one-of-them)).
A method with exactly the types of the fields takes the place of the default constructor, so it must call `new`. The text of a struct holds its
inner methods after the fields, as Julia reads them, and a method inside a struct that does not call `new` stands after the struct
([decision 110](../../design/architecture-decisions.md#110-a-method-that-calls-new-stands-inside-its-struct-in-the-text)).

A method of another function can stand inside the struct too, when a line `global` names the function. `new` in it makes a value of this struct:

```julia
struct Raw
    size::Int

    Raw(size::Int) = new(size)

    global reset_size

    reset_size(raw::Raw, size) = new(size + 1)
end
```

`reset_size` is a function of the program, and it can have methods outside of the struct. `global make(size) = new(size)` in one line is possible too. A struct with a line `global` has no default constructor, as in Julia. The text of such
a method alone has the struct before its name: `Raw.reset_size(raw::Raw, size) = new(size + 1)`
([decision 363](../../design/architecture-decisions.md#363-global-name-in-a-struct-makes-a-function-of-the-program-whose-methods-can-call-new)).

An abstract type can have methods too, such as `function Shape(size::Int)` that gives a `Round <: Shape`. It has no default constructor and no `new`, because it has no value of its own
([decision 274](../../design/architecture-decisions.md#274-an-abstract-type-has-methods-and-a-constant-has-none)).

### A type as a number of bits

A `primitive type` gives a number a type of its own. Each value of the type is only its bits, without a field
([decision 357](../../design/architecture-decisions.md#357-a-primitive-type-is-a-struct-with-hidden-bits)):

```julia
primitive type Kind 16 end

function Kind(number::Integer)
    return reinterpret(Kind, convert(UInt16, number))
end

function Base.isless(a::Kind, b::Kind)
    return reinterpret(UInt16, a) < reinterpret(UInt16, b)
end
```

- **The size** is 8, 16, 32 or 64 bits. Julia takes each multiple of 8, but the language has no number with another size.
- **`reinterpret(Kind, number)` makes a value, and `reinterpret(UInt16, kind)` gives its bits.** Both sides have the same size. One primitive type changes into another one in the same way, and so does a `Char`. The type has no constructor of its own, so
  `Kind(5)` needs a method of the program, and `new` is an error in it.
- **What works without a method of the program:** `==`, `===`, `isequal`, `hash`, the print `Kind(0x0005)`, and a place in a field, an array, a tuple, a union and the braces of a type. A comparison with `<` needs a method of `isless`.
- **The questions about the type** have the answers of Julia: `isstructtype(Kind)` is `false`, `isbitstype(Kind)` is `true`, and `fieldnames(Kind)` is `()`.
- **What the type can not have:** a `maintains`, because `reinterpret` makes a value from each number, and a type below it.
- **`reinterpret(Place{T}, number)` needs a `T` that the compiler knows.** It is an error in a call that selects its method in the run, as for a variable that holds a type. `reinterpret` also gives no array of another type.
- **In code for a macro,** the number of the bits stands in the text. A value such as `$bits` can not take its place.

A function whose name starts with `test_` and that has no argument is a test. A test must give a `Bool`.

### The sets of the language

`condition` and `test` are words of the language too, and each stands for more than one use of the other words:

| Set | Its words | Who keeps it without a `keeps` |
|---|---|---|
| `condition` | `!writes`, `!outside_effect`, `ends` | the expression of each `requires`, `provides` and measure, and that of a `maintains`, which keeps `same_result` too |
| `test` | `!outside_effect` | each test without `declares(outside_effect)` |

```julia
function is_sorted(items::Vector{Int})
    keeps(condition)
    …
end
```

Each condition can call this method, and an edit that breaks it gets its error here and not at the conditions. A set and the line of a function can name the two words too, as `restrictions(condition, exact_types)` and
`keeps(area, condition)`. A program can not give one of the two names to a set of its own.

- **A condition, a measure and a test accept a promise,** such as a `declares(!writes)` in what they call, because the run checks it at level 2. A `keeps` in the text does not.
- **A test can print,** because the run process takes its text. A method that keeps `test` can not, because its word is `!outside_effect`.

### Type parameters

A struct, an abstract type and a method can have type parameters. A call gives them their types, and the compiler makes the code of the method for exactly these types
([decision 150](../../design/architecture-decisions.md#150-a-type-parameter-is-a-part-of-its-definition-and-a-type-with-braces-is-one-name),
[decision 174](../../design/architecture-decisions.md#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them)).

| Form | What it is |
| --- | --- |
| `struct Box{T}`, `mutable struct Box{K, V<:Item}`, `abstract type Base{T} end` | a type with type parameters. A limit such as `<:Item` says that each value of the parameter is a subtype of `Item`. It can name the parameters before it. |
| `struct Box{T} <: Base{T}` | a supertype with braces, whose types are all exact |
| `function f(a::T, b::Vector{T})::T where {T<:Item}` … `end` | a method with type parameters. `where T` without braces, and more than one `where`, give the same list. |
| `Box{Int}`, `Vector{Box{Int}}` | an exact type with braces. It has a layout of its own. |
| `Box`, `Box{<:Item}`, `Vector`, `Vector{<:Item}`, `AbstractVector{T}` | an open type: each value of a type below it |
| `Box{Int}(3)`, `T(value)`, `T[]`, `x isa Box{T}` | a type with braces, and a type parameter, in the body of a method |
| `Box(3)` | a call without braces. The values give the types of the type parameters, so it makes a `Box{Int}`. |
| `kind{V}`, `Box{typeof(value)}`, `type(value)`, `type[]`, `type[a, b]` | a type with a part that only the run knows, a type in a variable as a function, and a list with elements of such a type ([below](#a-type-as-a-function)) |
| `new{T}(value)` | the call that makes the object in an inner method of a struct with type parameters |
| `new{typeof(a), T}(a, b)` | the same with the type of a variable. For a variable of an open type, such as `a::Any`, the run finds the type, and the value has an open type such as `Pair2` for the checker. |
| `function Box{T}(size::Int) where {T}` … `end` | a method of a type in braces. `Box{Int}(3)` can call it, and `Box(3)` can not. `new(value)` means `new{T}(value)` there. |
| `const Cell = Box{Any}` | a name for a type. `Bin{String}` is `Slot{Int,String}` for `const Bin = Slot{Int}`. `Numbers(undef, 3)` with `const Numbers = Vector{Int}` and `Vector{Numbers}(undef, 3)` make an array. A method `Box{Name}(size::Int)` with `const Name = Int` is the constructor of `Box{Int}`. A call such as `Job(f)` needs the type itself, and not a name for `Task` |
| `f(::Type{Label})`, `f(::Type{<:Item})`, `f(::Type{T}) where {T}` | an argument that takes a type as its value ([below](#a-type-that-selects-a-method)) |
| `f(::Val{:dark})`, `f(::Val{3})`, `f(::Val{true})`, `f(::Val{K}) where {K}` | an argument that takes a `Val` with this value in its braces ([below](#a-value-that-selects-a-method)) |
| `f(::typeof(double))` | an argument that takes only the function `double` ([below](#a-function-that-selects-a-method)) |
| `Point{2,Int}`, `Tag{true}`, `parts::NTuple{N,T}` | a type with a number or a `Bool` as a part, and a tuple whose count of parts is a type parameter ([below](#a-number-as-a-part-of-a-type)) |

- **One type has one text.** `Vector{<:Any}` is `Vector`, `Pair{Int,<:Any}` is `Pair{Int}`, `T<:Any` is `T`, and `where {S<:T} where {T}` is `where {T, S<:T}`.
- **A type can have a `where` of its own,** at each place of a type and as a value: `Vector{T} where {T<:Item}` is `Vector{<:Item}`, and `Tuple{typeof(make),Type{T}} where {T}` is `Tuple{typeof(make),Type}`. Each type parameter must stand one
  time, directly in the braces, or in those of a part of a `Tuple`. Another type, such as `Vector{Box{T}} where {T}`, has no other text and is refused. `==` and `<:` see no difference between the two texts in Julia, and `===` does for the second one.
  The `where` has the place of Julia: in `x::Vector{T} where {T}` and in `x == Vector{T} where {T}` it belongs to the type, and `-Vector{T} where {T}` is an error.
- **A type with other types in its braces is another type,** as in Julia: `Box{Int}` is below `Box` and `Box{<:Real}`, and it is not below `Box{Real}` or `Box{Any}`.
- **A method has one slot, also when it has type parameters.** `f(a::Item)` and `f(a::A) where {A<:Item}` accept the same calls, so they are one method with the slot `f(Item)`. A parameter
  that a type of the text can not replace gets a number: `f(a::A, b::A) where {A<:Item}` has the slot `f(#1<:Item, #1)`, and a command can name the method by it.
- **A call finds the types as Julia does.** `f(a::T, b::T)` needs two values of one type, and `f(a::Vector{<:Tuple{T,T}})` takes no `[(1, "a")]`. A limit can use another type parameter. `T` gets a type from
  `Vector{Box{<:Vector{T}}}`, and none from `Vector{Box{<:T}}` alone. A call can leave a type parameter without a type: `pick(value::Union{Nothing,T}) where {T}` takes `nothing`, and the type of `value` is then `Nothing`. As in Julia, only a use of `T` in the run of such a call throws the exception ``UndefVarError: `T` not defined in static parameter matching``, and a closure that names `T` throws it where the method makes the closure. The edit gives a warning at the first use, and a method that asks `@isdefined(T)` gets none. A second method can also take exactly these calls. So
  `find_rest(::Type{Union{Missing,T}}) where {T}` can use `T` when the program has the method `find_rest(::Type{Missing})`. The same rule holds for a `T` with a limit, such as `T<:Item`. Julia
  gives this `T` the type `Union{}` for the call `find_rest(Missing)`, because no other type fits the limit. The value of a keyword gives no type yet. A list can be empty, so
  `Object(pairs::Pair{K,V}...) where {K,V}` with `Object{K,V}(…)` in its body has this warning, also when a method `Object()` takes the call without arguments. A first argument that gives the types takes it away:
  `Object(pair::Pair{K,V}, pairs::Pair{K,V}...) where {K,V}`.
- **The limit of a struct is a part of the type without braces.** For `struct Amount{T<:Real}`, `f(a::Amount)` accepts fewer types than `f(a::Amount{<:Number})`, as in Julia. So a call with an `Amount{Int}` goes to
  the first one.
- **The compiler checks a method two times.** The check of the definition says what is wrong for each type, such as a field that `Box{T}` does not have. The check of the code for exact types finds the
  places where these types do not fit. Such a place is no error: the run stops there with the exception of Julia, and each definition that leads to it gets a warning.
  With a tuple as the value, `value[3]` and `a, b = value` throw a `BoundsError` when the tuple has too few parts, and `value + 1` throws a `MethodError`. Before the exception, `a` gets its part, as in Julia.
  The default value of a keyword can be such a place. The call then computes each default value, and stops with a `MethodError`, as in Julia.
  When two parts of a value have such a place, the run stops at the one that Julia computes first, also when this place is in a closure that the part calls.
  The default value of an argument of a closure can be such a place too. Only a call that leaves out the argument stops there. When the value does not fit the written type of the argument, the call stops with a `MethodError`.
- **An own method of an operation** can have type parameters. The argument that makes it a method of the program is then a type such as `Box{T}`, or a type parameter with a limit such as
  `T<:Item`. `function Base.length(x::T) where {T}` is an error, because it takes each value.
- **The default constructor of `Box{Int}`** changes a number to the type of its field, as in `Box{Float64}(3)`. When the value has the type `Any`, the run changes it. `Box(3)` changes nothing, because the
  value gives the type.
- **An own method beside the default constructor,** such as `Box{T}(::Stop) where {T}` or `Box{Int}(text::String)`, takes the values for which it accepts fewer types, as in Julia. The default constructor takes the others. This is also
  true for `Box{T}(value)` in a call whose `T` only the run knows. A method that calls `Box{T}(…)` with a value of an open type can then select itself, so it needs
  a written result type, as each function that calls itself.
- **A call with values of open types** selects a method with type parameters when the program runs, with the rules of a call with exact types. The method then runs its
  [general code](machine-code.md#the-exact-codes-and-the-general-code-of-a-method). A type parameter can stand there as the type of an array, of a struct, of a test and of
  the result, as in `T[]`, `Box{T}(value)` and `value isa T`. It can be the type of a keyword and stand in the body of a closure, and `T` is a value, as in `type = T`, also when it is the type of a function. The [questions about a type](#the-questions-about-a-type) take it too, as in `T <: Number` and `T isa DataType`. This code does not have each form
  of the language yet: the run stops with "not in the language yet" at each other use of a type parameter, as in `string(T)` and `(other::T) -> other`, and where a form needs a value of an
  exact type.
- **The operations of an exact code** are those of its types. `total + value` with `T = Any` selects its method when the program runs, as in each other method.
- **The measure and the depth of `declares(ends(…))`, and the bytes of `declares(makes(…))`,** count for each exact code on its own. So `sum_parts(pair::Pair{T})` can call itself for the parts of a pair of pairs without one: the parts have another type,
  so this is no cycle of calls.

### A type that selects a method

`f(::Type{Label})` takes only the value `Label`, `f(::Type{<:Item})` takes each type below `Item`, and `f(::Type{T}) where {T}` gives `T` the type that is the value. The call `f(Label)` selects among them as in Julia.

- **A type in the text of the call** selects its method when the compiler runs. Each other value that is a type, such as `kind::DataType` or `typeof(value)`, selects its method when the program runs, but only when a method of `f` has a
  `Type{…}` that can take it.
- **The value is a `DataType` in the method, a `UnionAll` for a type such as `NamedTuple` or `Box`, or a `Union` for a union,** and a value of the type `Type` for `Type{<:Item}` and for a `Type{T}` whose `T` only the run knows. The `T` of `f(value::T) where {T}` is `DataType`
  for `f(Label)`, as in Julia.
- **`f(::DataType)` wins against `f(::Type{T}) where {T}`,** as in Julia, because the second one also takes a `UnionAll` and a `Union`.
- **A `T` that only the run knows can stand for a type such as `Box`, `Type` or `Val`, or for a union.** As a value it then has the type `UnionAll` or `Union`, as in Julia, so `make_cell(T, value)` selects a method for `Type{Box}` and `T isa DataType` is
  `false`. `Tuple` and `NamedTuple` can be such a `T` too, but not the type of a tuple that is a value of the call ([below](#tuples-of-each-length)).
- **`Type{…}` stands only as the type of an argument,** as a member of a union there, as in `f(theme::Union{Theme,Type{<:Theme}})`, and in the `Tuple{…}` of `hasmethod` and `invoke`. The checker refuses it as the type of a field, of an element, of a variable, of a keyword and of a
  result, behind `isa`, in the limit of a type parameter, and in a method of a function of the language, such as `Base.show`.
- **A constant can be a name for it,** as `const LabelType = Type{Label}`, also for a union with it and for `Val{:dark}`. A method `f(::LabelType)` is then the method `f(::Type{Label})`, and the name stands at the same places as the type.

### A function that selects a method

`typeof(double)` is the type of the function `double`. This function is the only value of it, so a method can select by a function
([decision 269](../../design/architecture-decisions.md#269-typeoff-is-the-type-of-a-function-at-each-place-of-a-type)):

```julia
function change(::typeof(double), value::Int)
    return 2 * value
end

function change(::typeof(half), value::Int)
    return div(value, 2)
end

change(double, 4)      # the first method
change(verb, 4)        # the method for the function in `verb`, which the run finds
```

- **The type is below `Function`.** So `change(::typeof(double), …)` wins against `change(::Function, …)` for `double`, as in Julia. A union can have it, as in `Union{typeof(double),typeof(half)}`.
- **It stands at each place of a type:** for an argument, a keyword, a result and a field, in braces, in a tuple, in the limit of a type parameter, behind `isa` and `::`, in the `Tuple{…}` of `hasmethod` and `invoke`, and
  in the list of a [`precompile`](#the-line-precompile). An array of such values without an element is `Vector{typeof(double)}(undef, 0)`, because `typeof(double)[]` reads as an index.
- **The name is that of a function that is a value:** a function of the program or of the library, also one without a method, or one of the language, such as `+` and `length`. For a struct, write `DataType` or `Type{Label}`, and for a constant the type of
  its value.
- **The types of the arguments see no argument.** So in `named(double, ::typeof(double))`, the second `double` is the function, as in Julia, and `giulia show` writes its number there, as in
  `typeof(double₁₂)`. In a body, a variable with the name of the function hides it, and `typeof(x)` of a variable is a type only in the
  braces of a call, such as `Box{typeof(x)}(x)`, and in the `Tuple{…}` of `hasmethod`, `invoke` and `which`.
- **The name is a use of the function.** A new name for the function changes the text and compiles nothing. When the function is deleted, the method stays with the error "`double` was deleted", and `giulia bind` gives it another function. A command names
  the method as `change(typeof(double), Int)`.
- **In [an own method of an operation](#the-own-methods-of-an-operation),** the type counts as `Function` does. So `Base.:(∘)(::typeof(double), other::Int)` is right.
- **The type of a closure and of a local function has no text.** A method of the call of a function, `function (::typeof(double))(x)`, is an error. Write `function double(x)`.

### A value that selects a method

`f(::Val{:dark})` takes only the value `Val(:dark)`, `f(::Val)` takes each `Val`, and `f(::Val{K}) where {K}` gives `K` the value in the braces. `Val(:dark)` and `Val{:dark}()` make the same value. The call `f(Val(:dark))` selects
among the methods as in Julia.

- **The value in the braces** is a symbol, a whole number from -288230376151711744 to 288230376151711743, or a `Bool`. Julia takes more: each `Int`, and other values that are only bits. The checker refuses them, and a run stops for
  such a value that only the run knows.
- **A symbol without a short form** stands there as `Val{Symbol("git+file")}`, as Julia prints it. `Val{Symbol("dark")}` is `Val{:dark}`, and `Val{Symbol("+")}` is `Val{:+}`. The text has no comma, no brace, no quote, no `\`, no `$` and no control character.
- **`Val(name)` with a variable** selects its method when the program runs, but only when `f` has a method with a `Val{…}`. `hasmethod(f, Tuple{Val{name}})` asks the same question. `hasmethod` takes each
  written `Val` too: `Tuple{Val{:dark},Int}`, and `Tuple{Val,Int}` for a method that takes each `Val`.
  An `invoke` takes a written `Val{:dark}` too, as in `invoke(f, Tuple{Page,Val{:type}}, page, name)`. When the value is another one, the run throws a `TypeError`, whose text names `Val` without the braces.
- **`K` is a value in the method,** as in `get_color(::Val{K}) where {K} = K`. It is no type there: the checker refuses `x::K`, and also a limit such as `where {K<:Symbol}`. In the code for a value that only the run knows, `K` has the type
  `Any`.
- **Each place that holds the value has the type `Val`.** The checker refuses `Val{:dark}` as the type of a field, of an element, of a variable, of a keyword and of a result, and behind `isa`. It also refuses `Val` and `Val{:dark}` as
  values, `typeof` of a `Val`, and an array such as `[Val(:a)]` without a written type, because Julia gives them the type with the value in its braces. Write `Val[Val(:a)]`.
- **A type parameter can not be the type of a `Val`.** The checker refuses the call `f(Val(:dark))` of `f(x::T) where {T}`, and `Box(Val(:dark))` for a `Box{T}`, because `T` is `Val{:dark}` in Julia. A run stops there when
  only the run knows the value. A method whose limit is not above the `Val`, such as `f(x::P) where {P<:Period}`, does not fit, so the call takes another method. In braces, as in `Vector{Val}`, `T` can be `Val`.

### A number as a part of a type

A struct and an abstract type of a program take a whole number, `true` or `false` in their braces, beside the types
([decision 308](../../design/architecture-decisions.md#308-a-number-is-a-part-of-the-type-of-a-struct-and-the-definitions-say-what-a-type-parameter-stands-for)):

```julia
struct Point{N,T}                        # N is a number, because it is the count of the parts
    parts::NTuple{N,T}
end
function add_parts(point::Point{N,Int}) where {N}
    total = 0
    for index in 1:N
        total = total + point.parts[index]
    end
    return total
end
```

`add_parts(Point((1, 2, 3)))` gives 6. The values give the types of the type parameters, so `Point((1, 2, 3))` makes a `Point{3,Int}`, and `string` gives `Point{3, Int64}((1, 2, 3))` for it.

- **The number is a value in the method.** `N + 1`, `N == 2`, `Point{N,T}(parts)`, `NTuple{N,T}`, `Val{N}()` and `x isa Point{N,T}` are right. In the code for a value that only the run knows, the count of `NTuple{N,T}` has the type `Int`, and the `K` of a
  `Tag{K}` has the type `Any`, because it can be a number, a `Bool` or a type.
- **A number selects a method,** as in `name(point::Point{2})` beside `name(point::Point{N}) where {N}`. `Tag{1}` and `Tag{true}` are two types, as in Julia.
- **The number is from -288230376151711744 to 288230376151711743.** The count of a tuple is from 0 to 100. The checker refuses each other number, and a run stops for one that only the run knows. A symbol stands only in a `Val`.
- **A computed number is no part of a type.** `Point{N + 1,T}` is refused.
- **`NTuple{N,T}` is a tuple with `N` parts of the type `T`.** `Vararg{T,N}` at the end of a `Tuple` is the same for the last parts. For `()`, no value gives `T` a type. So a method with `f(parts::NTuple{N,T}) where {N,T}` can use `N`, and the checker
  refuses each use of `T` in it. A second argument, such as `point::Point{N,T}`, gives `T` its type.
- **A call that leaves a type parameter without a type makes no struct.** `Point(())` throws an `UndefVarError` in the run, as in Julia, and the edit gives a warning. Write `Point{0,Int}(())`.
- **A limit takes a number only through `Any`.** `Tag{3}` fits `Tag{<:Any}` and `Tag`, and not `Tag{<:Real}`, as in Julia. For `f(x::Tag{<:T}, y::T) where {T}` and `Tag{3}`, `T` is `Any`. The run stops when only it knows such a value. A method such as
  `f(x::Tag{<:T}) where {T}` is an error of the call with `Tag{3}`, because `T` is then the number itself.
- **A number at the place of a type has no meaning.** Such places are `x::K`, `Box{K}(1)` and `Vector{K}(undef, 2)`. The run ends with a message for a `Tag{3}`, and no `catch` takes this end. Julia throws an exception there. The questions about a type, such as `nameof(K)`,
  do [what Julia does](#the-questions-about-a-type).
- **The count of a tuple can come from the run.** `f(parts::NTuple{N,T})` takes a value of the type `Any`, because [a call selects by the types in a tuple](#tuples).

## The types

| Type | What it is |
| --- | --- |
| `Int`, `Int32`, `Int16`, `Int8`, `UInt64`, `UInt32`, `UInt16`, `UInt8` | the eight types of whole numbers. `Int8` and `Int16` print as a number, `UInt8` and `UInt16` as `0x05` and `0x0005`, as in Julia. |
| `Float64`, `Float32` | the two types of floats. A float has the bits that Julia gives it ([decision 58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia)). `Inf`, `NaN`, `Inf32` and `NaN32` are values of the language. |
| `Char` | a character, with the 32 bits of `Char` in Julia: the bytes of its UTF-8 from the highest byte on. So a character can hold bytes that are no UTF-8, as in Julia. It prints as `repr` of Julia, such as `'a'`, `'\n'` and `'\xff'`. |
| `Symbol` | a name as a value, such as `:size`. Two symbols are equal when their texts are equal. A symbol prints as `repr` of Julia, such as `:size`, `:(==)` and `Symbol("a b")`. |
| `Bool` | `true` or `false` |
| `String` | a text. Its bytes do not change. |
| `Ptr{T}` | an address of C, where `T` is a type of numbers, `Cvoid`, another `Ptr`, or a plain struct. A *plain struct* can not change, and each of its fields has one of these types or is a plain struct. It has the layout of C. An address prints as in Julia, such as `Ptr{Int32}(0x00007f12a4c81010)` ([decision 128](../../design/architecture-decisions.md#128-ptrt-is-a-type-as-vectort-is-and-a-program-makes-no-address-from-a-number)). |
| the name of a struct | a struct of the program |
| `Nothing` | the type of the value `nothing` |
| `Missing` | the type of the value `missing` of the library ([below](#missing-a-value-that-is-not-known)) |
| `DataType` | the type of a type, such as the value of `typeof(value)` |
| `UnionAll` | the type of `NamedTuple`, `Vector` and `Box` as values, because each one stands for others |
| `Union` | the type of a union as a value, such as `Union{Nothing,Int}` |
| `Union{}` | the type below each other type, which no value has ([below](#the-type-without-a-value)) |
| `Type` | the abstract type above `DataType`, `UnionAll` and `Union`, and above the type of `Union{}`: each type as a value ([below](#a-type-as-a-value)) |
| `Number`, `Real`, `Integer`, `Signed`, `Unsigned`, `AbstractFloat`, `AbstractString`, `AbstractChar` | the abstract types of Julia above the numbers, the texts and the characters: `Int <: Signed <: Integer <: Real <: Number`, `UInt8 <: Unsigned <: Integer`, `Bool <: Integer`, `Float64 <: AbstractFloat <: Real`, `String <: AbstractString` and `Char <: AbstractChar`. A program can put its own struct or abstract type below them, such as `struct Money <: Number`. |
| `Exception` | an abstract type, above each exception. A program can define its own, such as `struct NotFound <: Exception`. |
| `ErrorException` | the exception of `error(text)`, with the field `msg::String`, and of a C function that the system does not have |
| `BoundsError`, `StringIndexError`, `DivideError`, `InexactError`, `DomainError`, `ArgumentError`, `MethodError`, `FieldError`, `TypeError`, `UndefKeywordError`, `UndefRefError`, `UndefVarError`, `OverflowError` | the exceptions of Julia, with their fields ([below](#the-exceptions-of-the-faults)) |
| `WeakRef` | a reference that does not keep its value, with the field `value::Any`, which can change. After a search for free memory, the field is `nothing` when nothing else holds the value ([memory.md](../runtime/memory.md#weak-references)). |
| `IO` | an abstract type: each value that takes bytes. A program can have own types below it ([below](#an-output)). |
| `IOBuffer` | an `IO` that keeps the bytes in memory |
| `Task` | a task, with the fields `state`, which is `:runnable`, `:done` or `:failed`, `result` and `exception`. A program can read them and not change them ([below](#tasks)). `result` and `exception` are `nothing` until the task ends. In stock Julia they show before that a value that `schedule` or `notify` gave to the wait of the task. |
| `Base.Condition` | a list of tasks that wait. The name has the `Base.`, so a program can have a struct `Condition` of its own. |
| `TaskFailedException` | the exception of a wait for a task that failed, with the field `task::Task` |
| `InterruptException` | the exception of Ctrl-C ([below](#the-stop-by-a-person)) |
| the name of an abstract type | each value of a struct below it |
| `Any` | each value |
| `Union{A,B}` | each value of one of the types |
| `Vector{T}` | an array, where `T` is a type of the rows above or an array. An array of one type is no array of another one, as in Julia. |
| `AbstractVector{T}`, `AbstractMatrix{T}`, `AbstractArray{T,N}` | the abstract types of the arrays ([below](#the-abstract-types-of-the-arrays)) |
| `Matrix{T}`, `Array{T,N}` | an array with two dimensions, and one with `N` dimensions ([below](#an-array-with-two-dimensions)) |
| `Box{Int}` | a struct or an abstract type of the program with types for its [type parameters](#type-parameters) |
| `Box`, `Box{<:Item}`, `Vector`, `Vector{<:Item}` | each value of a type with this name whose types in braces are below the limits |
| `Type{T}` | a type of an argument that takes a type as its value ([above](#a-type-that-selects-a-method)). `Type` without braces is a type of each place. |
| `Val` | the type of `Val(:dark)`, `Val(3)` and `Val(true)`, which hold a symbol, a whole number or a `Bool` ([above](#a-value-that-selects-a-method)). `Val{:dark}` is a type of an argument. |
| `Cvoid` | the result type of a `ccall` without a result, and the target of an address without a type. `Ptr{Cvoid}` is `Ptr{Nothing}`, as in Julia, and the program shows it so. |
| `Cint`, `Cuint`, `Cshort`, `Cushort`, `Clong`, `Culong`, `Clonglong`, `Culonglong`, `Cchar`, `Cuchar`, `Csize_t`, `Cssize_t`, `Cfloat`, `Cdouble`, `UInt` | other names of the types of numbers, as Julia gives them on Linux with an x86-64 processor: `UInt` is `UInt64`. The program holds the type itself, so it shows `Int32` for `Cint`. |

`Any`, an abstract type, a union, and a type such as `Box` or `Vector{<:Item}` are *open* types: their values can have more than one type. Each other type is *exact*. A field and an operation of
a value of an open type need no test ([a field](#a-field-of-a-value-of-an-open-type), [an operation](#operations-with-open-types)), and
neither does a loop over such a value. A range and a text from values need one. A call with a value of an open type selects its method when the program runs
([decision 106](../../design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)). When
such a call can fit two methods without a winner, the answer of an edit has a warning, and the run stops there for such values
([decision 112](../../design/architecture-decisions.md#112-a-call-that-can-stop-the-run-for-two-methods-without-a-winner-gets-a-warning)).
`===` compares two values of open types, and two structs with a field of an open type, as Julia does
([decision 108](../../design/architecture-decisions.md#108--with-two-values-of-open-types-compares-them-by-the-descriptions-of-their-types)). The checker knows the type of a
variable behind a test: `isa`, `=== nothing`, `!`, `&&`, `||`, and a guard such as `x isa Label || return 0`
([decision 102](../../design/architecture-decisions.md#102-the-checker-knows-the-type-of-a-variable-behind-a-test)). `===` with each other value that is the
only one of its type is such a test too, as in Julia: `=== missing`, and `=== ABSENT` after `struct Absent end` and `const ABSENT = Absent()`. A branch whose test can
never hold for the types of the values, such as `x isa Label` for `x::Int`, never runs. As in Julia, it gives no error, no result type and no code.

### The type of a variable

A variable that gets values of two types has the wider of the two types, or a union with `Nothing`, as in `best = nothing` and later
`best = label`. The wider type can come first or later: `sizes = [1]` and then `sizes = find_sizes(count)::Union{Nothing,Vector{Int}}` gives
`Union{Nothing,Vector{Int}}`. Two other types have the nearest type above both, as `typejoin` of Julia gives it ([decision 384](../../design/architecture-decisions.md#384-values-of-two-types-have-the-type-of-typejoin-and-a-warning)):

| Values | Type |
|---|---|
| `1` and `2.5` | `Real` |
| `Circle(1)` and `Square(1)` | `Shape` |
| `[1]` and `["a"]` | `Vector` |
| `(1, "a")` and `(2, 3)` | `Tuple{Int,Any}` |
| `1` and `"none"`, two addresses | `Any` |
| `nothing`, `1` and `2.5` | `Union{Nothing,Real}` |

No value changes: after `limit = 1` and then `limit = 2.5`, the value is `1` or `2.5`, and `typeof(limit)` is `Int` or `Float64`, as in Julia. The second value gives a warning, because it can be a mistake, and because the code of a call with such a
variable selects its method in the run. The warning names the two types, the type that comes out, and the form that says it in the text. This form has no warning:

```julia
limit = 1
limit = "none"                               # limit is Int, the value gives String, so its type is Any; write `limit::Any = …` at its first value
```

The result of a method without a written result type has the same rule for the values of its `return` lines, and so has [an `if` as a value](#a-block-with-a-value):

```julia
function make_shape(is_round)
    is_round && return Circle(1)
    return Square(2)                         # the result of make_shape(Any) is Circle, Square gives Square, so its type is Shape; write `::Shape` behind its arguments
end
```

A closure can have results of two types without a warning, and so can a method with type parameters, where a test such as `T === Int` can choose the result.

The value of `a && b` is `false` or the value of `b`, and that of `a || b` is `true` or the value of `b`, as in Julia. So `b` can have each type, and the whole value has the type of a `Bool` and of `b`:

```julia
function read_retry(stream, text)
    retry = tryparse(Int, text)
    return retry !== nothing && (stream.retry = retry)      # the result of read_retry(Any, Any) is Bool or Int, so its type is Integer; write `::Integer` behind its arguments
end
```

In a condition, such as `if a && b`, a `b` whose type is never `Bool` is an error, because Julia throws a `TypeError` there each time that `b` runs.

In a loop, a value can hold the value before it, as in `n = (n, 1)`. Each value then has another type. When the type of the variable has more than 6 types inside each other and still grows,
the variable gets a type without braces, such as `Tuple`. Julia widens earlier, at about 3 types inside each other. The run knows the type of each value, so `typeof(n)` is that of Julia.

`limit::Any = 1` gives the variable a type for all its values ([decision 285](../../design/architecture-decisions.md#the-variable)):

- **Each value changes into this type,** as `convert` of Julia does. After `size::Float64 = 1`, the variable has the value `1.0`. A method of `convert` of the program counts too, as at
  [each other place](#an-own-method-of-convert). A value that can not change is an error, or it throws when only the run knows its type.
- **The type stands at the first value of the variable** in the text. A second type for the same variable is an error, as in Julia. The variable of a `for` has its first value already.
- **An argument can get a type at its first assignment,** as in `value::Any = unwrap(value)`, also in a loop. Before it, the argument has the value of the call, in its own type. Each value that the method gives it then changes into
  the type. With another type than `Any`, no closure can use an argument that changes, no place of a tuple such as `value, rest = pair` can be the argument, and no scope can have another variable with its name.
  A new value of a union needs a `convert` for each member, as in the text `convert(Int, value)`.
- **The type can name a type parameter,** as in `best::Union{Nothing,T} = nothing`.
- **The checker still knows the type of the value that the variable has now.** So `limit + 1` right after `limit::Any = 1` is the sum of two values of the type `Int`.
- **A closure that changes the variable** changes its value into the type too.
- **A variable of a request has no written type,** because each request can give a variable of the instance another type.

### An array without a written type

`[a, b]` has the type of Julia for values of two types ([decision 285](../../design/architecture-decisions.md#285-the-array-and-the-variable-whose-values-have-two-types)). The array finds one type for all its values, from the first value to
the last one, and changes each value into it:

| Values | Example | Type |
| --- | --- | --- |
| two kinds of numbers | `[1, 2.5]` | `Vector{Float64}`, the type of the sum |
| two arrays | `[[1], [2.5]]`, `[[1], ["a"]]` | `Vector{Vector{Float64}}`; `Vector{Vector}` when none of the arrays has the type for both |
| two pairs | `[:a => 1, :b => "x"]` | `Vector{Pair{Symbol,Any}}`: each part has a type for both |
| `nothing` and another value | `[nothing, 1]` | `Vector{Union{Nothing,Int}}` |
| `missing` and another value | `[1, missing, nothing]` | `Vector{Union{Missing,Nothing,Int}}` |
| two structs | `[Circle(1), Square(2)]` | `Vector{Shape}`, the nearest type above both |
| two types with the same name before the braces | `[Box(1), Box("a")]` | `Vector{Box}` |
| the same with an equal part | `[Entry(1, "a"), Entry(2.5, "b")]` | `Vector{Entry{<:Any,String}}`: an equal part stays, and each other part has the limit of its type parameter |
| two tuples | `[(1, 2), (2.5, 2)]` | `Vector{Tuple{Real,Int}}`: the parts join one by one, and no number changes there |
| each other two types | `[1, "a"]` | `Vector{Any}` |

- **It is the same when only the run knows the types.** For the compiler, the array then has a type above each type that the run can find: `Vector{<:Shape}` for two values of the type `Shape`.
- **The text of a type with an open part has the limit:** `Node{<:Any, Nothing}`, where Julia prints `Node{T, Nothing} where T`.
- **Some arrays need a written type,** because Julia gives them a type that the language does not have: tuples with the same names and other types, as `[(a = 1,), (a = 2.5,)]`, and two ranges of different types. The error names the form to
  write, `Any[...]`. When only the run knows the types, `[a, b]` with a `Deep{Int,Int}` and a
  `Deep{String,Int}` of a `struct Deep{A,B} <: Holder{Vector{A}}` can be such an array too, and the run ends.

### A joined list

`[a; b]` joins its parts into one new list, as in Julia ([decision 353](../../design/architecture-decisions.md#353-a-joined-list-is-a-call-of-the-library-and-promote_type-is-a-function-of-the-language)). A list gives its items, and each other value is one item:

```julia
[[1, 2]; 3]                          # [1, 2, 3]
[title; split(text, "\n"); "end"]    # one Vector{AbstractString}
Any[first_step; steps]               # a list with a written type
[header
 rows]                               # a new line divides two parts as a `;` does
```

- **It is a call.** `[a; b]` is `vcat(a, b)`, and `T[a; b]` is `Base.typed_vcat(T, a, b)`. Both are functions with a `Base.` before the name, and the library has their methods. An own method has the name `Base.vcat` and takes the brackets too, as in Julia. The store
  keeps the form that you wrote.
- **The items have the type of `[x, y]`** for an item `x` of `a` and an item `y` of `b`, by the table above. The compiler knows this type for at most four parts whose types it knows. With more parts, only the run knows it.
- **A tuple, a text and a set are one item.** Write `[items...; b]` for their elements.
- **When the first part is a `BitVector`** and each item is a `Bool`, the result is a `BitVector`, as in Julia.
- **A matrix as a part** stands above or below the others, as in Julia: `[matrix; other]` for two or three parts, of which each is a matrix or a list. A list is a matrix with one column there, so `[matrix; list]` needs a matrix with one column.
- **Not in the language:** `[a;; b]`. An assignment as a part needs its `;`, as `[(a = 1;); b]`.

### A matrix in brackets

`[a b; c d]` is a matrix, as in Julia ([decision 364](../../design/architecture-decisions.md#364-a-matrix-in-brackets-and-a-list-with-two-loops-are-calls-of-the-library)). A space divides two values of a row, and a `;` or a new line divides two rows:

```julia
[1 2; 3 4]                           # a `Matrix{Int}`
["name" "age"
 "Alice" 30]                         # a `Matrix{Any}`
Any[1 2; 3 4]                        # a matrix with a written type
[column other]                       # two lists are two columns
[1 -2; 3 - 1 4]                      # a sign directly before a value starts this value: 1, -2, 2 and 4
```

- **The elements have the type of `[x, y]`** for an element `x` of the first value and an element `y` of the second one, by the table of [an array without a written type](#an-array-without-a-written-type).
- **A list is a column, and a matrix gives its rows and its columns.** Each other value is one element. The values of a row must have the same count of rows, and the rows the same count of columns. Else the run throws a `DimensionMismatch` with the text of Julia.
- **When the first value is a `BitVector` or a `BitMatrix`** and each element is a `Bool`, the result is a `BitMatrix`, as in Julia.
- **`[items... x]` takes the items as values of the row.** A matrix with two rows takes no `...`, because the count of the values in each row must stand in the text.
- **One row needs no `;` behind it:** write `[1 2]` and not `[1 2;]`.
- **The methods are in the library,** so a program with this form needs the group `library/matrix.gl`. No program calls or changes them. The store keeps the form that you wrote.
- **Not in the language:** `[a b;; c d]`, which has three dimensions in Julia.

### A call with a dot

`f.(items)` calls `f` for each element of `items`, and `a .+ b` adds each two elements, as in Julia ([decision 356](../../design/architecture-decisions.md#356-a-call-with-a-dot-is-one-loop-whose-parts-stand-in-the-library)):

```julia
uppercase.(names)                    # a new list with the result for each name
round.(offsets; digits = 2)          # a keyword has one value for all elements
"- " .* lines                        # a text is one value, which stands beside each line
in.(names, Ref(known_names))         # `Ref` makes a list one value
sizes .* 2 .+ 1                      # one loop, which makes one list
```

- **The calls with a dot that stand in each other are one loop,** as in Julia. The program computes each value without a dot one time before the loop. `f.(g.(items))` calls `g` and then `f` for the first element, and so on.
- **What gives elements:** a list, a range, a tuple, a matrix, a set, and the value in a `Ref`. A number, a character, a text, a symbol, `nothing`, `missing`, a pair, a function and a type are one value for all elements. A dictionary and a tuple with names
  throw an `ArgumentError`, as in Julia. For an own type, write a method such as `Base.broadcastable(point::Point) = Ref(point)`.
- **The shapes must fit.** A list with one element gives it for each place, and so does a matrix with one row or one column. Else the call throws a `DimensionMismatch`.
- **The result** is a new list, a tuple when each value is a tuple or a single value, a matrix when one is a matrix, and one value when no value has elements. When each element is a `Bool`, it is a `BitVector` or a `BitMatrix`. The type of the elements is
  the one of a [list from a rule](#a-list-from-a-rule).
- **Ranges stay ranges** for `.+` and `.-` with an `Int`, as `(1:3) .+ 1`, which is `2:4`. A range with the step 1 and a number can also have other types of whole numbers: `(0x01:0x02) .+ 0x03` is `0x04:0x05`. Some other operations with a range and a number, as `(1:3) .* 2` and `(1:3) .+ 0.5`, give a range in Julia that the language has not yet. There the run stops with this
  reason; write `collect(1:3) .* 2`. When a variable or another value is the operator, as in `operation.(1:2, 4)` with `operation = +`, the result is the list `[5, 6]`, and Julia gives the range `5:6`. The elements are
  the same, and `==` says so.
- **An operator can have another count of values,** in parentheses: `(+).(a, b, c)` adds the elements of three lists, as `a .+ b .+ c`, but for a range it gives a list, as in Julia. `(==).(names)` gives the function `==(name)` for each name.
- **`a .+ b` alone on a line is an error,** because nothing uses its value. `f.(items)` can stand there. It makes the list all the same, so a `for` is faster.
- **`items .= value` writes into a list that exists,** and gives this list. `items[2:3] .= 0` writes two elements of `items`, and `matrix[1:2, :] .= values` a part of a matrix. `items .+= 1` is `items .= items .+ 1`. For a call with a dot behind the `.=`,
  one loop computes each element and writes it at once, without a new list, as in Julia. A value with one element gives it for each place, and a value with another shape throws a `DimensionMismatch`.
  One value that is no list is converted one time before the first write, as in `fill!`. So `items[2:1] .= 2.5` throws the `InexactError` of Julia, although no place gets the value.
  `lists[1] .= 0` writes into the list that is the first element of `lists`, and `items[items .> 2] .= 0` writes each element whose flag is `true`. When the element is no list, the call throws, as in Julia.
- **Not in the language:** `@.`, `a .&& b` and `a .|| b`, a chain of comparisons such as `1 .< a .< 3`, `.+` as a value, a `...` or a `do` in a call with a dot, and own methods of `Base.broadcasted` and
  `Base.BroadcastStyle`.
- **The methods are in the library,** so a program with this form needs the group `library/dotted.gl`. The store keeps the form that you wrote.

A struct that can not change lies inside the value that holds it. A struct that can change, an array and a text is an address. A value in a
place of an open type is an address also, and a number there gets a box
([machine-code.md](machine-code.md#what-belongs-to-the-code), [decision 100](../../design/architecture-decisions.md#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box)).

**A struct can name itself in its fields** when a value of it can exist without another one, as in Julia:

```julia
struct Entry
    name::String
    others::Vector{Entry}            # an array can be empty
    children::Dict{Any,Entry}        # a dictionary too
    above::Union{Nothing,Entry}
end
```

`entry::Entry`, `pair::Tuple{Int,Entry}` and `box::Box{Entry}` with `struct Box{T} value::T end` are the error "Entry holds itself", because each value needs another one first. Two structs whose definitions name each other are the same error,
because Julia needs each of them before the other one: `struct A items::Vector{B} end` and `struct B items::Vector{A} end`. `Union{Nothing,B}` does not count there.

A number in the braces can decide it: with `struct Tree{N} trees::NTuple{N,Tree{N}} end`, `Tree{0}(())` is a value, and `Tree{2}` is the error "Tree{2} has no value: Tree{2} holds itself". In Julia the type `Tree{2}` exists,
but a value of it needs two other ones first.

### The abstract types of the arrays

`AbstractArray{T,N}` stands above each array with elements of the type `T` and `N` dimensions. `AbstractVector{T}` is a name for `AbstractArray{T,1}`, and `AbstractMatrix{T}` for `AbstractArray{T,2}`
([decision 236](../../design/architecture-decisions.md#236-a-whole-number-is-a-part-of-a-type-first-for-the-abstract-types-of-the-arrays)):

```julia
struct Steps <: AbstractVector{Int}      # an own array type
    last::Int
end
function count_items(items::AbstractVector{T}) where {T}
    return length(items)
end
```

- **`Vector{Int}` is below `AbstractVector{Int}`,** and not below `AbstractVector{Any}`, as in Julia. It is below `AbstractVector`, `AbstractVector{<:Integer}`, `AbstractArray{Int}` and `AbstractArray` too.
- **The number of the dimensions is a whole number in the text,** from 0 on, or a type parameter, as in `count_dimensions(items::AbstractArray{T,N}) where {T,N} = N`. `AbstractArray{Int}` has each number of dimensions.
  `AbstractArray{Int,0x01}` is refused, because it is another type than `AbstractArray{Int,1}` in Julia.
- **The program shows the name:** `AbstractArray{Int,1}` prints as `AbstractVector{Int64}`, as in Julia.
- **A program can have an own type below `AbstractMatrix{T}`,** beside the type `Matrix{T}` of the [arrays with two dimensions](#an-array-with-two-dimensions).
- **An own array type needs methods of the program.** [The library](../library/library.md#the-functions-for-each-list) has them for each type below `AbstractVector` that has a `size` and a `getindex`. Without the library, a program writes its own ones. Julia computes `length`, `==`, `isequal`, `hash`, `copy` and an index from the `size` and the `getindex` of the program. The language refuses `==`, `isequal` and `hash`
  of an own array type without a method, and the run ends when only it knows the type. No `catch` takes this end.

### An array with two dimensions

`Matrix{T}` is `Array{T,2}`, as in Julia. The language has the struct, and [the library](../library/library.md#the-matrices) has each function for it
([decision 327](../../design/architecture-decisions.md#327-arraytn-is-a-struct-that-the-compiler-defines-and-all-its-functions-are-in-the-library)):

```julia
matrix = Matrix{Int}(undef, 2, 3)        # 2 rows and 3 columns, without values
matrix[1, 2] = 5
matrix[:, 1] = [7, 8]                    # the first column
sizes = [sum(matrix[row, :]) for row in axes(matrix, 1)]
```

- **`Vector{Int}` is `Array{Int,1}`.** So `items isa Array`, `items isa Array{Int}` and a method with `items::Array{T,N}` take a list and a matrix.
- **The fields are `items` and `size`,** the elements column after column and the numbers of the rows and the columns. A program can read them, and only the library makes a matrix from them.
  `fieldcount(Matrix{Int})` is 2, and `propertynames(matrix)` is empty, as in Julia. `fieldnames` has no answer, because Julia has the elements in a field `ref`.
- **A program can say how a value of its own becomes a matrix,** as in Julia. `Base.Matrix{T}(rows::Rows) where {T}` is the method for `Matrix{Int}(rows)`, and `Base.Matrix(rows::Rows)` the one for `Matrix(rows)`.
  `Base.Array{T,2}(rows::Rows)` is another text for the first method, and the program shows it as `Base.Matrix{T}`. `Base.Array(rows::Rows)` and `Base.Array{T}(rows::Rows)` are methods of their own.
- **A call such as `Vector{Any}(items)` selects a method too.** `Base.Vector{T}(row::Row) where {T}` is the method of a program for `Vector{Int}(row)`, and `Base.Vector(row::Row)` the one for `Vector(row)`. The program shows
  `Base.Array{T,1}(row::Row)` as `Base.Vector{T}`. [The library](../library/library.md#the-functions-for-arrays) has the methods for a list, for no value, and for `nothing` or `missing` with a count.
- **An array type is a value that a program can call:** `map(Vector{Any}, lists)`, and `make(::Type{V}, items) where {V} = V(items)`. A type that the program makes in the run, such as `Vector{typeof(value)}`, is one too.
- **`undef` is a value of the library.** `Vector{T}(undef, count)` with a type in the text or a type parameter is a form of the language and needs no library. `Vector{typeof(value)}(undef, count)`, and `Vector{kind}(undef, count)` with a variable `kind`, call the
  method of the library.
- **A list with two arrays** follows the rule of two vectors: a list with a `Vector{Int}` and a `Matrix{Int}` is a `Vector{Array{Int}}`. For a `Matrix{Int}` and a `Matrix{Float64}`, Julia changes the first one, and the language refuses the list, as it does for two vectors.
- **A list from a rule over a matrix** is a matrix in Julia, and the language does not have it yet. So `[x + 1 for x in matrix]` is an error, and it ends the run when only the run knows that the values are a matrix. `collect(x + 1 for x in matrix)` of the library gives the matrix.
  A rule with an `if` or with a second `for` gives a list, as in Julia. [A `,` between two loops](#a-list-from-a-rule) gives a matrix.
- **`Array{Int,3}` is a type,** and no function makes an array with three dimensions yet.

### The last index of a value of the program

As in Julia, `items[end]` means `items[lastindex(items)]` for a value of a type of the program, and `grid[end, 1]` means `grid[lastindex(grid, 1), 1]`:

```julia
struct Shelf
    labels::Vector{Label}
end
function Base.getindex(shelf::Shelf, place::Int)::Label
    return shelf.labels[place]
end
function Base.lastindex(shelf::Shelf)::Int
    return length(shelf.labels)
end
function get_last_label(shelf::Shelf)
    return shelf[end]
end
```

- **The language gives `lastindex` no methods,** as the `in` of `item in items`. The name in a definition is `Base.lastindex`, and a method can take each type. [The library](../library/library.md#the-functions-for-each-list) has it for a list, a text and a tuple.
- **The object runs one time:** `make_shelf()[end]` calls `make_shelf` once.
- **The compiler has the last index of an array, of a text and of a tuple itself.** When only the run knows the type of the object, `end` calls `lastindex` if the program has a method that can take the object. Without one, the run process
  finds the last index. So an own method of `Base.lastindex` for an array, a text or a tuple changes `lastindex(items)`, and not `items[end]`. In Julia, it changes both.

### A type as a value

A field, an argument, a result, a variable and an element of an array can hold a type. The place has the type `DataType`, `UnionAll`, `Union` or `Type`:

```julia
struct ForeignWrite <: Exception
    name::Symbol
    cell_type::Type
end

function test_foreign_write()
    write = ForeignWrite(:first, typeof(Cell(1)))
    return write.cell_type === Cell && string(write.cell_type) == "Cell"
end
```

- **A type that stands for others is a `UnionAll`:** a struct or an abstract type with type parameters without its braces, such as `Box`, and `Vector` and `NamedTuple`. So `Box isa DataType` is `false`, and a call `pick(Box)`
  selects no method for a `DataType` ([decision 229](../../design/architecture-decisions.md#229-namedtuple-as-a-value-has-the-type-unionall)).
- **A union is a `Union`:** `typeof(Union{Nothing,Int}) === Union` ([decision 245](../../design/architecture-decisions.md#245-a-union-as-a-value-has-the-type-union)). `Union{Int}` is `Int`, so it is a `DataType`, and so is each other type
  that is a value of the language, also `Union` itself. A place of the type `Type` holds all of them.
- **A type parameter `T` that only the run knows** has the type `Type` as a value, and so has `Union{Nothing,T}`, which is `Nothing` when `T` is.
- **A value of the type `Type` is a value of an open type:** the write into the place makes a box. A field with the type `DataType`, `UnionAll` or `Union` needs none.
- **What a program can do with it:** `===`, `==`, `isa`, the print, a call that selects its method, and [the functions that find the fields](#the-functions-that-find-a-field-by-its-name).
- **A type with only its first types in braces is a `UnionAll` too,** such as `Pair{Int}` for a `Pair{T,S}`. It is no value when the limit of an open type parameter names one of these types, as in `struct Row{S,T<:Vector{S}}`.
- **`Type`, `AbstractVector` and `AbstractMatrix` are `UnionAll` values too,** as in Julia: `hide([1]) isa kind` is `true` when `kind` holds `AbstractVector`.
- **A type with a limit in its braces is no value,** such as `Box{<:Item}`, and neither is `Type{Label}`.
- **A type in braces that does not exist is an error,** such as `Label{Int}` when `Label` has no type parameters, also when the program has a constructor `Label{P}(size::P) where {P}`. Julia throws a `TypeError` there.
- **Nothing of a program stands below `Type`,** and no own method of `show` takes it.

### The type without a value

`Union{}` is the union without members. It is a mark for "no type", for example for a file format that holds no document:

```julia
function get_domain(::TextFormat)
    return Union{}
end

function has_domain(format::Format)
    return get_domain(format) !== Union{}
end
```

- **It stands below each type:** `Union{} <: Int` is `true`, and `Int <: Union{}` is `false`. `Union{Union{},Int}` is `Int`, and no value is an `isa` of it.
- **As a value, it is a `Type`,** and no `DataType`, `UnionAll` or `Union`. Its type has the name `Core.TypeofBottom` in Julia, and no text of a program can name it.
- **It fits each `::Type{<:Item}`.** Two methods for `Type{<:Item}` and `Type{<:Sheet}` have no winner for `Union{}`, so the call throws a `MethodError`. A method for `::Type{Union{}}` takes it.
- **`Vector{Union{}}` is an array that is always empty.** `Union{}[]` makes one, and a call `f(Union{}[])` of `f(items::Vector{T}) where {T}` has the type `Union{}` for `T`. This `f` can do each operation with an item, such as `item < 1`, because no run comes to it.
  A loop over it makes no pass, so a list from a rule without a written type is a `Union{}[]` too: `[(item, 1) for item in items]` for this `items`. An array with places, `Vector{Union{}}(undef, 2)`, throws an `UndefRefError` when
  a loop reads the first one, as in Julia.
- **No value has this type,** so it is an error as the type of a field, of an argument, of a keyword or of a result. A tuple type with such a part does not exist in Julia either. When only the run finds one, as `Tuple{T,Int}` for this `T`,
  the run ends ([decision 275](../../design/architecture-decisions.md#275-union-is-a-value-with-a-type-of-its-own)).

### `missing`: a value that is not known

`missing` says that a value is not known, such as an empty cell of a table. It is a constant of the library, and it is the only value of the type `Missing`. A program can also use it as a mark that no other value can be:

```julia
target = find_part(document, path, missing)
if target === missing
    return
end
```

- **These give `true` or `false`, as in Julia:** `===`, `isequal`, `isless`, `isa`, and `ismissing` of the library. In the order of `isless`, `missing` stands behind each other value.
- **Many operations of Julia give `missing` for `missing`,** such as `missing == 1`, `missing < 1`, `missing + 1` and `!missing`. The language does not have this result
  ([decision 276](../../design/architecture-decisions.md#276-an-operation-that-gives-missing-in-julia-ends-the-run)). When the compiler knows the types, it is an error of the edit. Else the run ends, and no `catch` takes this end:
  ``Giulia has no `==` of `Missing` and `Int64` yet, and Julia has one``.
- **An operation that Julia does not have throws,** as in Julia: `length(missing)` throws a `MethodError`, and `if missing` a `TypeError`.
- **A program can write own methods for it,** such as `Base.:(==)(first::Label, second::Missing)`. In Julia, a method such as `==(first::Label, second)` has no winner for the call with `missing`. Here, the method takes the call.
- **It is the first value of a union without an address:** `Vector{Union{Missing,Int}}(undef, 2)` has two times `missing`, as `Vector{Union{Nothing,Int}}(undef, 2)` has two times `nothing`.

## The statements

| Statement | Form |
| --- | --- |
| an assignment | `name = value`, `value.field = other`, `values[index] = other`; `name::Type = value` and `name, other::Type = value` at the [first value](#the-type-of-a-variable) of a variable |
| an update | `name += value`, `value.field *= other`, `values[index] -= other`, and the same with `/`, `÷`, `%`, `^`, `&`, `\|`, `<<`, `>>` and `>>>` ([below](#a-value-that-runs-one-time)) |
| a condition | `if` … `elseif` … `else` … `end`. In the place of a value, it gives [the value of its path](#a-block-with-a-value). |
| a new variable | `local name = value`, `local name`, `local name::Type`, and `let name = value` … `end` for the variables of one block ([below](#let-and-local)) |
| a loop | `for name in first:last`, `for name in first:step:last`, `for name in eachindex(values)` ([below](#the-places-of-an-array)), `for (index, name) in enumerate(values)` and `for (name, other) in zip(values, others)` ([below](#the-count-and-the-element-and-two-lists-together)), `for name in values`, `for character in text`, `while condition`. [`for _ in 1:3`](#a-name-for-a-value-that-nobody-reads) needs no name. `for name in object` with a struct of the program calls its [`iterate`](#a-loop-over-a-value-of-the-program-iterate). |
| the measure of a `while` | `declares(ends(measure = high - low))` as the first statement of its body: an expression of the variables that have a value there, which gives an `Int` and follows the rule of a condition. The method then ends by this measure, as far as this loop goes. A `while` in a closure takes a measure too. At the safety level 2, the run ends when the measure at the start of a pass is not smaller than at the start of the pass before, with the reason ``… declares `ends` for a `while`, and its measure `high - low` is not smaller than at the pass before``, and when it is below 0, with ``… is less than 0``. The statement is a part of the content of the method. A request has no facts, so its run does not check the measure of a loop in its own text ([decision 139](../../design/architecture-decisions.md#139-a-while-has-a-measure-of-its-own-at-the-start-of-its-body)). |
| the end of a pass or of a loop | `continue`, `break` |
| a jump to another place of the function | `@label name` and `@goto name` ([below](#a-label-and-a-jump)) |
| the end of a function | `return value`, or a plain `return` in a function that gives no value. `return print(…)` and `return println(…)` are the print and then a plain `return`. |
| an exception | `try` … `catch exception` … `finally` … `end`, with `catch` or `finally` or both. The name after `catch` is optional, and its type is `Any`. A statement in the line of a `catch` without a name needs a `;` before it. In the place of a value, it gives [the value of its path](#a-block-with-a-value). |
| a throw | `throw(value)` with a value of each type, `rethrow()` in a `catch`, `error(text)`, and `error("no row ", index)` with [the text of all values](#a-text-from-values). The call of a function that never comes back, because each of its paths throws, can stand in the place of a value too, as in `length(values) == 0 ? fail("empty") : values[1]` ([decision 330](../../design/architecture-decisions.md#330-a-call-that-never-comes-back-can-stand-in-the-place-of-a-value)). The compiler does not see it when the language makes the method for the call from such a method, and it then says that the call gives no value: `first != second` and `first >= second` with an own `==` or `isless` that only throws, `==` of two tuples with such a value, and `value = push!(item, 1)` for an `item` of an open type. |
| a call | each call can be a statement, such as `push!(values, 1)` |
| a side statement of a method | `requires(part <= whole)`, then `provides(share -> share <= 100)`, then `declares(!outside_effect)`, at the start of the body. A condition gives a `Bool`; for a value of an open type, the run tests this, as for an `if`. Each one is a part of the method beside its content ([program.md](program.md#things-names-and-places)). No variable and no function can have one of the three names. A `declares` names one fact of the method or more, with a `,` between two of them, and the values of a fact stand in parentheses after its word, as in `declares(!outside_effect, throws(NotFound), ends(measure = count))`. A `!` says that something can not happen, so it stands only before `outside_effect`, `writes`, `throws` and `makes`. A method can have more than one `declares`, and it names each fact one time ([decision 370](../../design/architecture-decisions.md#370-a-declares-holds-a-list-of-facts-and-a--says-that-something-can-not-happen)). `!outside_effect` says that the method has no effect outside of the program, and `outside_effect` says that it has one. `same_result` says that the method gives the same result each time, and it says `!outside_effect` too ([decision 140](../../design/architecture-decisions.md#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one)). A test declares `!outside_effect` without a statement. At the safety level 2, the run ends when a method or a test with this declaration reaches a C function without the pure declaration or `unsafe_store!`, with the reason ``… declares `!outside_effect`, and its run called the function `getppid` `` ([decision 122](../../design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)). `!writes` says that the method changes no object of its arguments, and `writes` names all that it can change, as in `declares(writes(counter, Shape.size))`: an argument, which is its object with each part, and a field of a `mutable struct`, which is this field in each object that the method reaches. In the parentheses of a fact, each value without a name stands before each value with a name. At the safety level 2, the run ends when a method with one of these two words changed an argument that its declaration keeps, with the reason ``… declares `!writes`, and its run changed the argument `shapes` ``, or ``… declares `writes`, and its run changed the argument `shapes` at a place that the declaration does not name``. It also ends at `GC.gc`, `fix_address!`, `free_address!`, and `objectid` of a value that can change, with ``… changed the memory of the run with `GC.gc` ``. A declaration counts where the compiler can not say what the method changes ([decision 123](../../design/architecture-decisions.md#123-a-method-declares-what-it-changes-and-the-declaration-counts-where-the-compiler-can-not-say)). `ends` says that each call of the method ends, and it takes a measure, as in `declares(ends(measure = depth))`: an expression of the arguments that gives an `Int`, and that follows the rule of a condition. The measures count for a cycle of calls. When the methods that declare a measure cut each cycle of calls among the methods of a cycle, each method of the cycle ends by the measures, unless a step of its own says another thing: a `while` without a measure of its own, a `for` whose body can change its array, a C function without the pure declaration, or a call of a method that is not known to end. At the safety level 2, the run ends when the measure of a call is not smaller than the measure of the nearest call of the same method that did not end yet, with the reason ``… declares `ends`, and its measure is not smaller than the measure of the call of `count_nodes(Int)` that it runs in``, and when the measure is below 0, with ``… declares `ends`, and its measure is less than 0``. The compiler does not show that a measure gets smaller. A method in no cycle of calls needs no measure, and a `declares(ends(…))` there gets a warning. In the place of the measure, `ends` takes a depth, as in `declares(ends(depth = 50))`: the most calls of this method that can wait inside each other. It is a number from 1 to 1,000,000, or a constant with such a number, and it counts for a cycle of calls as a measure does. At the safety level 2, the run ends at the call that is one too many, with the reason ``… declares `ends`, and more calls of it than its depth `50` wait inside each other``. A task starts with the whole depth, because it has a stack of its own. A method whose cycle of calls has a cycle without one of the two gets the warning ``the measure does not show that the method ends: first(Int) is in a cycle of calls without a measure or a depth``. `!throws` says that no exception leaves the method, and `throws` names the types of the exceptions that can leave it, as in `declares(throws(BoundsError, NotFound))`. A type stands for each type under it, so `declares(throws(Exception))` names each exception of the language. The exceptions of a `requires` and of a measure are a fault of the caller, so the declaration does not name them, and a full stack is no part of it either. A step that throws is no error in such a method, because the compiler can not say that the run comes to it. At the safety level 2, the run ends when an exception of another type leaves the method, with the reason ``… declares `throws(NotFound)`, and its run threw `BoundsError` ``, and no `catch` takes this end ([decision 152](../../design/architecture-decisions.md#152-a-method-declares-which-exceptions-can-leave-it-and-the-run-ends-where-another-one-is-thrown)). `!makes` says that a call which comes back makes no value in the memory of the program: no array, no struct that can change, no text, and no box for a value in a place of an open type. The values of its conditions count too, and a value that only an exception needs does not count. At the safety level 2, the run ends at the end of a method that made such a value, with the reason ``… declares `!makes`, and its run made a value`` ([decision 160](../../design/architecture-decisions.md#160-a-summary-says-whether-a-call-makes-a-value-and-what-keeps-an-object-of-an-argument)). A call that selects its method when the program runs gives each value of an exact type a box, and also the result when the methods that can fit give different types. `makes` says how many bytes a call that comes back can make at most, as in `declares(makes(bytes = 8 * length(items) + 48))`: an expression of the arguments that gives an `Int`, and that follows the rule of a condition. The run computes it at the start of the call. The bytes are those that the values take when the call makes them, so a value that the call frees counts too. A number is above 0. A number or a constant also counts for each caller, and it gives a method a number where the compiler finds none, such as a method in a cycle of calls. At the safety level 2, the run ends at the end of a method that made more bytes, with the reason ``… declares `makes`, and its run made more bytes than `8 * length(items) + 48` `` ([decision 191](../../design/architecture-decisions.md#191-a-method-declares-how-deep-its-calls-go-and-how-many-bytes-a-call-makes)). A declared number that is not smaller than the one that the compiler finds gets the warning ``the compiler finds that a call makes at most 72 bytes, so the fact `makes` is not needed``. In plain Julia, a `declares` is a call, so a program with facts [runs there with a few definitions](#a-program-with-facts-in-plain-julia). |
| the restrictions of a method | `keeps(Algorithm, !writes)`, one time, after each `declares`: words of the language and names of sets. Each word is a fact that must hold for the method, for its default values and for all that it calls, and the compiler must show it without a promise: `!outside_effect`, `!writes`, `ends`, `same_result`, `!throws`, `!makes`, `keeps_nothing`, `fresh_result` and `exact_types`. The last one says that no step has a cost that depends on a type that only the run knows: a call that selects its method, a call of a value whose code the run finds, a value that gets a box, a `===` of two values of open types, an `objectid` of a value whose type is open, a `hasmethod` that asks the run, a field that the run finds by its name, and a part of a tuple that the run finds, as `pair[index]` with parts of different types. A set can not have the name of a word. The run has no check of a `keeps`, because the compiler shows it ([decision 154](../../design/architecture-decisions.md#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)). |

### A program with facts in plain Julia

`declares`, `keeps` and `restrictions` are calls in the text, so a program with facts is a correct program of Julia. It runs in plain Julia behind these definitions, which check nothing:

```julia
declares(_...) = nothing
keeps(_...) = nothing
restrictions(_...) = nothing
writes(_...) = nothing
throws(_...) = nothing
makes(; _...) = nothing
ends(; _...) = nothing
const outside_effect, same_result, exact_types, keeps_nothing, fresh_result = true, true, true, true, true
```

In plain Julia, the line of a function, such as `keeps(area, Algorithm)`, must stand behind a method of the function. One form does not run there: a method that declares a field, as in `declares(writes(Shape.size))`, stops at its call with ``FieldError: type DataType has no field `size`, available fields: …``, because Julia evaluates the values of a call.

## The expressions

| Expression | Form |
| --- | --- |
| a number, a `Bool`, a text | `12`, `1_000`, `1.5`, `-1.5e3`, `1.5f0`, `true`, `"text"`. A whole number can have another base: `0x1f`, `0b101`, `0o17` ([below](#the-numbers-with-another-base)). A text has `\n`, `\t`, `\r`, `\e`, `\a`, `\b`, `\f`, `\v`, `\\`, `\'`, `\"`, `` \` `` and `\$`, a byte by its number, as `\x41`, and a character by its number, as `\u00e9` and `\U1F600`. |
| a text with more than one line | `"""…"""`, as in Julia: a new line right after the first quotes is no part of the text, and the lines after the first one lose the spaces and the tabs that all of them start with. A `"` needs no `\` there. It holds values as `"…"` does ([below](#a-text-from-values)), and the lines in the code of a value do not count for the common spaces. |
| a character | `'a'`, `'é'`, `'\n'`. A character has one letter, or one of the signs of a text that start with `\`, such as `'\x41'`, `'\u00e9'`, `'\e'` and `'\''`. `'''` is the quote too, as in Julia. |
| a symbol | `:name`, also for a keyword such as `:end`; `:+`, `:.` and `:->` for a sign, with parentheses when it starts with a `=` or a `:`, such as `:(==)` and `:(::)`; and `Symbol(text)` for each other text. As in Julia, `:true` is the value `true`. `Symbol("row_", index)` with two or more values has the text that `string` makes of them. `==`, `!=`, `===` and `!==` compare two symbols, and `objectid` of a symbol comes from its text. |
| a chain of comparisons | `low <= x < high`, which is `low <= x && x < high` with one `x` ([below](#a-value-that-runs-one-time)) |
| a product without a sign | `2x`, `2(x + 1)`, `2.5items[1]`: a number directly before a name or a bracket ([below](#the-product-without-a-sign)) |
| an operator | `+`, `-`, `-x`, `*`, `/`, `÷`, `%`, `^`, `<`, `>`, `<=`, `>=`, `==`, `!=`, `≤`, `≥`, `≠`, `===`, `!==`, `isa`, `&&`, `\|\|`, `!`, `&`, `\|`, `<<`, `>>`, `>>>`; `f ∘ g`, `x \|> f`, `a => b`, `item in items`, `first:last` and `first:step:last`, which need a method of the program or of the library ([below](#the-signs-without-a-meaning)); `~x`, `+x`, `*(x)`, `\|(x)` and `(&)(x)`, which need one too, and `\|(a, b, c)` for `a \| b \| c` ([below](#an-operator-with-one-value)) |
| the order of two values | `isless(a, b)` of two numbers, where a `Bool` counts as a number, or of two characters. It puts `-0.0` before `0.0`, and `NaN` after each other float, as in Julia. |
| a key | `isequal(a, b)` says whether two values are one key, and `hash(x)` and `hash(x, seed)` give a `UInt64` that two equal keys share ([below](#a-key-isequal-and-hash)) |
| a function for numbers | `div` and `rem`, whose signs are `÷` and `%` ([below](#the-signs-of-div-and-rem)); `xor`; `sqrt(x)`, which gives a `Float64` for a whole number, and `round(x)`, which gives a whole number itself; `round(x; digits = 2)` ([below](#a-number-with-a-base-and-a-count-of-digits)); `round(T, x)`, which gives a whole number of the type `T`; `reinterpret(T, x)` with a number, a `Char` or a [primitive type](#a-type-as-a-number-of-bits) of the same size |
| a change of the type of a number | the type as a function, such as `Int(x)`, `UInt8(x)` and `Float64(x)`. A number that does not fit ends the run, as does a float with a fraction for a type of whole numbers. A character is its code point here: `Int(c)`, `UInt32(c)` and `Float64(c)` give it, and `Char(n)` gives the character of the code point `n`. |
| a new struct | the name of the struct with a value for each field, [which changes a number into its type](#two-kinds-of-numbers), or with the values of one of its methods; `new(...)` in a method of the struct, with a value for each field or [for the first ones](#a-field-without-a-value) |
| a type | `value isa Label`, `typeof(value)`, and the value `nothing` with the test `value === nothing` |
| a question about the type of a value | `ismutable(value)`, `isbits(value)` ([below](#the-two-questions-about-the-type-of-a-value)) |
| a question about a type | `nameof(T)`, `nameof(f)`, `supertype(T)`, `get_type_without_braces(T)`, `S <: T`, `isabstracttype(T)`, `isconcretetype(T)`, `isstructtype(T)`, `ismutabletype(T)`, `isbitstype(T)`, `promote_type(S, T)`, `subtypes(T)`, `uniontypes(T)`, `list_argument_types(f, place)` ([below](#the-questions-about-a-type)) |
| the question for a method | `hasmethod(f, Tuple{T...})`, `hasmethod(f, Tuple{T...}, names)`, `applicable(f, values...)` and `which(f, Tuple{T...})` ([below](#the-questions-about-the-methods-of-a-function)) |
| a call of the method of some types | `invoke(f, Tuple{T...}, values...)` with the function and the types of a `hasmethod`, and with keywords after a `;` ([decision 145](../../design/architecture-decisions.md#145-invoke-calls-the-method-that-the-written-types-select)). Of the functions of the language it takes `invoke(hash, Tuple{Any,UInt64}, value, seed)` ([below](#a-key-isequal-and-hash)) |
| a field | `value.field` |
| a field by its name | `getfield(value, name)` and `getfield(value, 1)`, `setfield!(value, name, other)`, `isdefined(value, name)`, `hasfield(T, name)`, `fieldtype(T, name)`, `fieldnames(T)`, `fieldcount(T)` ([below](#the-functions-that-find-a-field-by-its-name)) |
| a property | `getproperty(value, name)`, `setproperty!(value, name, other)`, `hasproperty(value, name)`, `propertynames(value)` ([below](#the-functions-that-find-a-property)) |
| an array | `T[]`, `[]`, `[a, b]`, `T[a, b]`, `[a; b]` and `T[a; b]` ([below](#a-joined-list)), `values[index]` with an index of each type of whole numbers, `length`, `push!`, `pop!`, `popfirst!`, `copy`. `==` and `!=` of two arrays compare the lengths, and then each pair of elements with `==`, so `[1] == [1.0]` is `true`. `===` asks if they are the same array. `[]` is `Any[]`, an array of the type `Vector{Any}`, as in Julia. `[a, b]` has the type that Julia finds for its values ([below](#an-array-without-a-written-type)). When a value has an open type, the run finds this type, so `[x]` with `x::Any` is a `Vector` for the compiler. `T[a, b]` is an array with the type `T` of its elements, also when `T` is an open type such as `Any`, and it [changes each number into `T`](#two-kinds-of-numbers). |
| the value of one of two paths | `test ? value : other`, with a space on each side of the `?` and of the `:` ([below](#a-block-with-a-value)) |
| the value of a block | `(statement; value)`, `begin` … `end`, `let` … `end`, `if` … `else` … `end`, `try` … `catch` … `end`, and an assignment such as `(name = value)` ([below](#a-block-with-a-value)) |
| a list from a rule | `[f(x) for x in items if test]` and `T[f(x) for x in items]`, with one `for` or more, one after the other ([below](#a-list-from-a-rule)) |
| a rule without a list | `sum(f(x) for x in items if test)` and `rule = (f(x) for x in items)` ([below](#a-rule-without-brackets)) |
| the last index | `end` in an index, as in `values[end]` and `values[end - 1]`: the count of the elements of an array, the first byte of the last character of a text, and the count of the parts of a tuple. For a value of the program, it is a call of [`lastindex`](#the-last-index-of-a-value-of-the-program) |
| a new array | `Vector{T}(undef, count)`, with `count` elements without a value ([below](#the-cases-where-the-result-of-julia-needs-care)). `Vector{T}(items)` and `Vector{T}()` call a [method](#an-array-with-two-dimensions) of the library |
| a text | `length`, which counts the characters and so reads the whole text, `codeunit`, `ncodeunits`, which gives the count of the bytes at once, `==`, `String(bytes)`, which takes the bytes out of the array, `String(copy(bytes))`, `String(text)`, which is the text itself, `String(value)` of another value ([below](#the-methods-of-string)), `text[index]`, which gives the character that starts at the byte `index`, and `for character in text` |
| a text from values | `"$name of $(count + 1)"` and `string(a, b, …)` ([below](#a-text-from-values)); `string(number; base = 16, pad = 2)` ([below](#a-number-with-a-base-and-a-count-of-digits)) |
| a print | `print(a, b, …)` and `println(a, b, …)`, which give no value ([below](#a-print)) |
| an output of the program | `IOBuffer()`, `write(io, text)`, `print(io, a, b, …)`, `println(io, a, b, …)`, `Base.take!(io)` ([below](#an-output)) |
| a number from a text | `parse(Int, text)` and `tryparse(Int, text)` ([below](#a-number-from-a-text)) |
| an error | `error(text)` throws an `ErrorException` with the text. With other values, as in `error("no row ", index)` and `error(3)`, the text is that of `string` with these values, and `error()` has the text `""`. |
| a stop at a missing form | `stop_at_missing_form(text)`, which the converter writes ([below](#a-form-that-giulia-does-not-have-yet)). Stock Julia does not have it |
| the calls that waited at a throw | `catch_backtrace()` in a `catch` |
| a scoped value | `DEPTH[]`, and `with(DEPTH => 1) do` … `end` or `with(f, DEPTH => 1)` ([below](#scoped-values)) |
| a task | `@async value`, `Threads.@spawn value`, `$value` in both, `Task(f)`, `schedule(task)`, `wait(task)`, `fetch(task)`, `yield()`, `current_task()` ([below](#tasks)) |
| a field that many tasks write | `@atomic count::Int` in a `mutable struct`, and `@atomic item.count += 1` ([below](#atomic-fields)) |
| the clock | `sleep(seconds)`, `time()`, `time_ns()` ([below](#the-clock)) |
| random numbers | `rand()`, `rand(count)`, `rand(first:last)`, `rand(values)`, `rand(UInt32)`, `Random.seed!(number)` ([below](#random-numbers)) |
| a function of Linux for files | `call_system(:mkdir, path, mode)` ([below](#a-call-of-the-system)). A program uses the functions of the library, such as `mkdir(path)`. |
| a call that a stop does not end | `disable_sigint(f)` and `disable_sigint() do … end` ([below](#the-stop-by-a-person)) |
| a condition on which tasks wait | `Base.Condition()`, `wait(condition)`, `notify(condition)`, `Base.isempty(condition)` |
| the end of another task | `errormonitor(task)`, `Base._wait2(task, waiter)` ([below](#tasks)) |
| the end of the program | `Base._wait2(nothing, waiter)` ([below](#tasks)), for `atexit` of the library, and `call_system(:exit, code)` for `exit` |
| a call of C | `ccall((:name, LIBRARY), Result, (Type,), value)`, where `LIBRARY` is a constant with the name of the library |
| an index of a struct | `grid[]`, `grid[row]`, `grid[row, column]`, and the same with `= value` after it, for a struct with methods of `getindex` and `setindex!`. `request[]` can be [a statement](#the-own-methods-of-an-operation) too. |
| an address of C | `C_NULL`, a `Ptr{Cvoid}`; `address + n` and `address - n`, which is `n` bytes away for each type; `Ptr{T}(address)`, the same address with another type; `==` and `!=`, also of addresses of two types; `Int(address)` and `UInt64(address)` |
| the memory of C | `unsafe_load(address)`, which gives the value there, and `unsafe_load(address, place)`; `unsafe_store!(address, value)` and `unsafe_store!(address, value, place)`, which write it; `unsafe_string(address)`, a text with the bytes up to the first byte 0, and `unsafe_string(address, count)` |
| the memory | `GC.gc()`, `GC.@preserve items value` ([below](#the-address-of-an-array)), `objectid(value)`, `fix_address!(value)`, `free_address!(value)` ([memory.md](../runtime/memory.md)) |
| a memory of its own for a block | `run_in_arena() do … end`, `make_beside(owner) do … end`, `place_beside(owner, value)`, `search_arena()`, `set_search_limit!(size)` ([below](#open-arenas)) |

A call of C takes and gives only numbers, `Bool` and addresses. An argument with the type `Ptr{T}` takes an address of each type and an array of
numbers, of addresses or of plain structs. A `Ptr{UInt8}` and a `Ptr{Int8}` also take a text. A text that is no `String`, such as a `SubString{String}`, becomes one with a call of `String` before
the call of C. So C gets a copy of a part, with a zero byte behind it. Julia gives C the address of the part in the whole text, and there the other bytes of the text stand behind it.
A `Ptr{S}` and a `Ptr{Cvoid}` take a `Ref{S}` of [the library](../library/library.md#ref),
when `S` is a number, an address or a plain struct. This is the rule of Julia. C gets a struct only by its address, so a program gives C a `Ref` or an array:

```julia
exponent = Ref{Cint}(0)
fraction = ccall((:frexp, LIBM), Cdouble, (Cdouble, Ptr{Cint}), 40.0, exponent)
exponent[]                           # 6, which C wrote
ccall((:SDL_RenderFillRect, SDL), Cint, (Ptr{Cvoid}, Ptr{Rectangle}), renderer, Ref(rectangle))
```

- **The compiler knows a `Ref` by its name and its form:** a `mutable struct` with the name `Ref`, one type parameter, and one field of the type of this parameter. Each other struct that can
  change is an error there, as in Julia ([decision 179](../../design/architecture-decisions.md#179-the-compiler-knows-a-ref-by-its-name-and-its-form)).
- **C can write into a `Ref` and into an array.** So the call changes them, unless the C function has the pure declaration. `declares(writes(Ref{Int32}.x))` names the change of a `Ref`.

An address is `C_NULL`, a result of a C function, a value in the memory of C, [the address of an array](#the-address-of-an-array), or another address with a number added. No number becomes
an address. A test that depends on an address reached a C function, so its result can be old
([decision 128](../../design/architecture-decisions.md#128-ptrt-is-a-type-as-vectort-is-and-a-program-makes-no-address-from-a-number)).

The place of `unsafe_load` and `unsafe_store!` counts the values from 1, as an index does. So `unsafe_load(rows, 2)` reads the struct behind the first one:

```julia
struct Row
    count::Cint                      # at the byte 0
    next::Ptr{Row}                   # at the byte 8, as in C
end

row = unsafe_load(rows, 2)           # a value of the program: C can free its memory now
unsafe_store!(rows, Row(row.count + Cint(1), row.next), 2)
```

- **No check.** A read of a wrong address ends the run with the outcome `crashed`, as a fault in a C function does. Only `unsafe_string` of the null address is
  an exception, the `ArgumentError` of Julia. The address can be at each byte.
- **The result is a value of the program.** A text and a struct are copies, and they keep no memory of C alive.
- **A method can take each address,** with a type parameter as in `read_first(address::Ptr{T}) where {T}`. The check must know the type of the address. A call that selects such a method by an
  address in the place of an open type ends the run, because the process does not know the `T`. A plain `Ptr` is no type.
- **The result of a test that reached one of the three functions can be old,** as that of one that reached a C function without the pure declaration
  ([decision 147](../../design/architecture-decisions.md#147-a-read-of-the-memory-of-c-is-one-instruction-and-its-function-counts-as-a-c-function)).
- **The facts.** A read changes nothing and is no effect outside. `unsafe_store!` changes the memory of C, where a value of the program can be too. So a method
  with it has an effect outside, and it changes the memory of the run. A test with it needs `declares(outside_effect)`. `unsafe_string` makes a new text, so
  a method with it does not keep `!makes`. The other two make no value.

### The address of an array

`pointer(items)` of [the library](../library/library.md) gives the address of the first element of an array, and `pointer(items, index)` the address of the element at an index. The elements are numbers, addresses or plain
structs. `GC.@preserve items value` keeps the array alive while the value runs:

```julia
function keep_events!(events::Vector{Event}, is_kept)
    GC.@preserve events begin
        event = Ptr{UInt8}(pointer(events, 1))
        unsafe_store!(event + 4, 0x01)                    # one byte of the first struct
        return is_kept(unsafe_load(Ptr{UInt32}(event)))
    end
end

total = GC.@preserve items unsafe_load(pointer(items))    # one value in place of a block
```

- **An address keeps no array alive.** Without the `GC.@preserve`, the array can become free after the last line that names it, also when a later line uses its address. An array that a field of a living value holds needs no
  `GC.@preserve`.
- **An address holds until the array gets another length.** A `push!`, an `append!` or a `resize!` can give the elements another place, and a `popfirst!` moves the first element. Then the old address shows memory that belongs to nobody
  or to another value. An array whose address the program took does not move in another way.
- **No check.** An index outside of the array gives an address outside of it, as in Julia. A write through an address checks no condition of a struct that holds the array.
- **`GC.@preserve` takes the names of variables,** and then one value or one block. Each other value needs a variable first, as in Julia: `items = list.items; GC.@preserve items f(pointer(items))`. Without parentheses, the value goes on to the end of its
  line, so a call takes the form `f(GC.@preserve(items, g(pointer(items))), 2)`. The block is no scope of its own, and its last value is the value of the whole.
- **A test with `pointer` needs `declares(outside_effect)`,** because it calls a C function, and the store keeps no result of it.
- **The reasons** are in [decision 382](../../design/architecture-decisions.md#382-a-program-can-take-the-address-of-its-own-array-with-pointer-and-gcpreserve).

`fix_address!` and `free_address!` are not functions of stock Julia. The file that gives a program to stock Julia defines them there, and
they only keep the value alive ([decision 93](../../design/architecture-decisions.md#93-fix_address-and-free_address-are-functions-that-the-compiler-knows)).

## The short forms

Julia has a short form for many texts that Giulia also has in a long form. Both give the same tree, so the code, the checks and the messages are the same. The store keeps the form that the program was written in, and an edit
from one form to the other compiles nothing and runs no test ([decision 241](../../design/architecture-decisions.md#241-a-short-form-has-the-tree-of-the-long-one-and-a-note-keeps-it)).

| Short form | Long form |
| --- | --- |
| `double(x) = 2 * x` | `function double(x)` … `return 2 * x` … `end` |
| `total += x` | `total = total + x` |
| `low <= x < high` | `low <= x && x < high` |
| `for i in 1:3, j in 1:2` … `end` | a loop in a loop, where a `break` ends both |
| `for i = 1:3` | `for i in 1:3` |
| `a ≤ b`, `a ≥ b`, `a ≠ b` | `a <= b`, `a >= b`, `a != b` |
| `a ⊻ b`, `a ⊼ b`, `a ⊽ b` | `xor(a, b)`, `nand(a, b)`, `nor(a, b)` |
| `a ≈ b`, `a ∈ b`, `a ∉ b` | `isapprox(a, b)`, `a in b`, `!(a in b)` |
| `2x`, `2(x + 1)` | `2 * x`, `2 * (x + 1)` |
| `0x1f`, `0b101`, `0o17` | `UInt8(31)`, `UInt8(5)`, `UInt8(15)` |
| `@inbounds items[1]`, `@inline f(x)` | `items[1]`, `f(x)` |

- **A short method** gives the value after its `=`. An assignment or a call of a function without a value gives none, as in `reset!(box) = (box.count = 0)`, and a use of the result is then an error. A `where` behind a result type belongs to this type in Julia, so `f(x)::Int where {T} = x`
  is an error; write this method with `function`.
- **A letter for a function** has the rank of Julia: `⊻` and `⊽` bind as `+`, `⊼` as `*`, and `≈`, `∈` and `∉` are comparisons. Each one can have a dot, as in `bytes .⊻ 0x36`, and `total ⊻= x` is `total = total ⊻ x`.
  Only between two values does the text keep the letter: the store shows `reduce(⊻, items)` as `reduce(xor, items)`. An own method has the name of the function, as in `function Base.xor(a::Mark, b::Mark)`. `∉` is the name of its function.
  The library has the functions `Base.isapprox`, `Base.nand`, `Base.nor` and `∉`. Their names have no number, as that of `Base.vcat`, because the letter has no place for one.
- **A chain** can have each comparison: `<`, `<=`, `>`, `>=`, `==`, `!=`, `===`, `!==`, `<:`, `in`, `isa`, `≈`, `∈`, `∉`, and the three signs. A comparison after a wrong one does not run.
- **A loop with more variables** goes through the last list for each value of the first one. A `break` ends the whole loop, and a `continue` goes to the next value of the last variable. No statement and no `catch` can
  give the variable of a list before the last one a new value, because Julia gives it its value again in each pass.

### A value that runs one time

In `items[find(x)] += 1` and in `low <= read(file) < high`, the call runs one time, as in Julia, although the long form names its value two times. So these forms have no long text with the same tree, unless this value is a name or
a literal. Each step runs in the order of Julia:

- In a chain, the values run from left to right, and a value runs only when the comparison before it is right.
- In `items[find(x)] += next(x)`, first `items` and `find(x)` run, then the read of the element, then `next(x)`, and then the write.
- In `find(x).count += next(x)`, first `find(x)` runs, then the read of the field, then `next(x)`, and then the write.
- An own method of `getindex`, `setindex!`, `getproperty` or `setproperty!` runs one time for the read and one time for the write.

### The numbers with another base

`0x1f` has the base 16, `0b101` the base 2 and `0o17` the base 8. The number has the smallest type with a place for each digit, also for a 0 at the start, as in Julia: `0x1f` is a `UInt8`, and `0x001f` is a `UInt16`. A
number of more than 64 bits is an error. A float with the base 16 has an exponent of two, as `0x1.8p3`, which is `12.0`. A constant can have such a number too, as `const MASK = 0xff`. Its value is that of the call `UInt8(255)`. As in Julia, a `+` directly before the
number is a part of it, and `-0x1f` is the minus before the number. This counts for a macro, which gets `+0x1f` as the number and `-0x1f` as a call.

### The product without a sign

Only a number stands directly before a name or a bracket. The product joins its values before each other operator but `^`: `12 / 2x` is `12 / (2 * x)`, and `2x^2` is `2 * x^2`. `2e1` is the number 20, so the product
with the variable `e1` is `2(e1)`. `- 2x`, `!2x`, `2true` and `(a)b` are errors.

### The marks

A mark says something to the compiler of Julia. Giulia keeps it in the text and does nothing with it: an index is always checked, and the compiler itself decides what it copies into a caller.

| Mark | Place |
| --- | --- |
| `@inline`, `@inbounds` | right before a statement or a value, in the same line, as in `@inbounds return items[1]`, `total + @inbounds(items[1])`, `@inbounds(items[1] = 2)` and `@inbounds begin` … `end` |
| `@inline`, `Base.@propagate_inbounds` | right before a method |
| `@noinline` | right before a local function with a name, as in `@noinline stop(text) = error(text)` inside a method |
| `@simd`, `@simd ivdep` | right before a `for` with one name and without a `break` or a `continue`, also after `@inbounds` |
| `@nospecialize(x::Type)`, `@nospecialize x` | an argument of a method |

Before a method of the program, `@noinline` is no such mark: it [says that no caller copies the method](#what-a-program-holds). A mark stands before no other mark, and before no `requires`, `provides`, `declares` or `keeps`.

### A text above a definition

A text stands directly above its definition, with at most one new line between them, and in a struct also with empty lines. The store keeps it with the definition, and the program can not read it. A text with a value, such
as `"a $b"`, is an error, and so is a text above `maintains(…)` or `precompile(…)`.

## A block with a value

As in Julia, each of these forms can stand in the place of a value: behind a `=`, a `return` or a `->`, as a value of a call, in a text, and as the test of an `if` or of a `while`.

```julia
size = count > 9 ? "many" : "few"               # the value of the path that runs
price = begin
    base = find_cost(item)
    base - 1                                    # the last statement gives the value of the block
end
count = try
    parse(Int, text)
catch
    0
end
while (line = read_line!(source)) !== nothing   # an assignment gives the value behind its `=`
    push!(lines, line)
end
total = add(first, (reset!(box); box.count))    # `(a; b)` is `begin a; b end` in one line
```

- **The value of a block** is that of its last statement. A loop, a `println` and an empty block give `nothing`, and so does an `if` without an `else` whose test is `false`. A call of a function that gives no value is an error at the end of
  such a block, as at each other place of a value.
- **The paths give one type,** by the rule of [a variable](#the-type-of-a-variable). So `test ? 1 : 2.0` is a `Real`, `test ? 1 : "a"` is an `Any`, and each of the two gives a warning. `value::Real = test ? 1 : 2.0` says the type, and has no warning.
  A `return` with more than one path has the rule of the result of a function.
- **A path that ends with `return`, `break`, `continue` or an exception gives no type,** so `size = isempty(items) ? error("no items") : length(items)` is an `Int`.
- **A `return` in such a block leaves the function,** and a `break` leaves the loop around the block. The test of a `while` and the values of a `for` hold no `break` and no `continue`, because Julia ends the loop of this test or of these values there, and not the one around it.
- **The check of a test holds in its path,** as in an `if`: `label !== nothing ? label.name : ""`.
- **The steps run in the order of Julia,** and only one path runs.
- **An assignment as a value of a call, of a tuple, of an array or of an index** needs a `;` as in Julia: `add((count = 1;), 2)`. Without it, Julia reads a keyword or a name in a tuple, so `add((count = 1), 2)` is an error in both languages.
  Behind a `=`, a `return` and in a test, it needs none: `first = last = 0`.
- **A chain of assignments runs its value first, and then its places from the last one to the first.** `last = item().count = next!(source)` calls `next!`, then `item`, and then it changes `last`. So `last = last.next = item` gives the older `last`
  its `next`. In a single assignment such as `item().count = next!(source)`, the object of the field comes before the value.
- **`a ? b : c` as a statement** needs a statement in each path: `is_open ? close!(box) : open!(box)`.
- **Behind the `?`, a macro has its parentheses,** as in `is_large ? @async(sort(items)) : nothing`. Without them, the macro takes the `:` too, as in Julia, and the text is an error.
- **A condition of a method and the default value of an argument** are stricter. A `requires`, a `provides`, a `declares` and a `maintains` hold no block and no `?`. A default value assigns no variable.
  A closure and a list in it can have variables of their own, but they change no argument before this one.
- **A block behind `->` or `=` with lines of its own** is the block of the closure, so an `if`, a `try`, a `begin` or a `let` there needs a `return` for its value, as in `area(box) = let width = box.width` … `return width * box.height` … `end`. A mark before the block changes nothing.
  `x -> x > 0 ? x : -x` and `x -> (y = 2 * x; y + 1)` are one expression and give their value. A block that is a part of an expression keeps its last value, as in `x -> x > 0 && (let y = 2 * x; y > 9 end)`, `x -> x > 0 ? (let y = 2 * x; y end) : 0` and
  `f(x) = return let y = 2 * x; y end`.

### `let` and `local`

A `let` is a block with variables of its own, and a `local` makes a new variable of the block around it. A variable of a `let` or of a `local` hides another one with its name, and
a function or a constant of the program with its name.

```julia
total = let rate = find_rate(order), count = length(order.items)
    rate * count
end

for item in items
    local size::Float64 = item.size             # a new variable in each pass
    show_size(size)
end
```

- **The variables of a `let`** are `name = value`, `name`, `name::Type`, `name::Type = value`, `(name, other) = value` and a local function `name(x) = value`. Each one sees the ones before it. In `let count = count + 1`, the value names the older `count`,
  and in `let rate = rate(order)` it calls the function `rate`.
- **A `let` without a variable ends its line before its `end`,** so `let; end` is an empty block and `let end` is an error, as in Julia. The same rule holds for a `do` without an argument: `make() do; end`.
- **A name that the block of a `let` assigns** is the variable of the function when the function has one with this name, also when it gets its first value behind the `let`. Else it is a variable of the `let`.
- **Each value of a `let` is computed around its variable,** as in Julia: `let size = 1, width = V` … `end` is a `let width = V` … `end` in a `let size = 1`. So in `let width = (count = 3)`, the name `count` is a variable of the
  function, and it keeps its value behind the `let`. What a later value assigns belongs to the `let` of the variable before it. A value never sees a variable that only the block assigns: in `let read = () -> count` with
  `count = 2` in its block, `count` is no variable of the closure. A local function in the head, such as `let read() = count`, is a part of the block and sees it.
- **A `let`, a loop, each part of a `try`, a closure and a function are the blocks of a `local`.** A `begin`, an `(a; b)`, an `if` and a `?` are not, so a `local` in them makes a variable of the block around them.
- **A `local` stands before each use of its name in its block, and one time.** So a `local` behind an assignment of the same name, two of them with one name, and one with the name of an argument or of a variable of the `let` are errors. Julia takes some of them, and
  the variable then has two meanings in one block.
- **A variable without a value** has none until its first assignment, and a read of it before throws an `UndefVarError`, [as for each variable](#a-variable-that-has-a-value-only-on-some-paths). Each part of an `if` or of a `try` can give it one:

  ```julia
  function find_size(items::Vector{Int})::Int
      local size
      try
          size = items[1]
      catch
          size = 0
      end
      return size
  end
  ```

- **The second value of `&&` or `||` can give a variable its value.** The variable has a value where the test says that this second value ran: in the first block of `if is_open && (size = find_size(items); size > 0)`, in the second block of
  `if is_closed || (size = find_size(items); size > 0)`, and in the block of a `while` with such a test. A read at another place is a read that can come without a value.
- **A closure can give such a variable its first value.** The variable then has the type of the values that the closures give it, and each closure can read it behind its own assignment. A read behind the closure in the function itself
  gets the warning of [a variable that has a value only on some paths](#a-variable-that-has-a-value-only-on-some-paths), because the check does not know whether the closure ran.

- **`let` and `local` stand in no default value of an argument,** and a list from a rule and the top of [a request](../runtime/instance.md) hold no `local`.

### A variable that has a value only on some paths

A path can read a variable that got no value on it, as in Julia. The run then throws an `UndefVarError`:

```julia
function find_place(items::Vector{Int}, limit::Int)::Int
    for place in eachindex(items)
        if items[place] > limit
            found = place
        end
        @isdefined(found) && return found
    end
    return 0
end
```

- **`@isdefined(name)` says whether a variable has a value,** and the reads behind it need no other test: in `if @isdefined(found)` the variable has a value, and so it has behind `@isdefined(found) || return 0`.
- **The edit gets a warning at the first read that can come without a value:** ``a path reads found before it has a value, so the run can stop there; `@isdefined(found)` says whether it has one``. A program without such a read has no test in its code.
- **The name of `@isdefined` can also be another thing.** It is `true` for an argument, and for a name of the program, of the language or of Julia. For each other name it is `false`, and the block of an `if` with it never runs, so it gets no check. For a type parameter it says whether the call gives it a type: with `f(values::Union{Nothing,Vector{T}}) where {T}`, `@isdefined(T)` is `false` in the call `f(nothing)`.
  The compiler knows these answers, and a new definition of the name checks the function again.
- **A variable that belongs to a pass of a loop** has no value at the start of each pass, also when the last pass gave it one.
- **A read in a condition or in a `declares`** needs a variable that has a value on each path, and `@isdefined` does not stand there.
- **The value of a `local` can not read its own variable,** as in `local size = size`. Julia throws an `UndefVarError` at each run of it, and Giulia refuses the text.

## A label and a jump

`@label name` gives a place of a function a name, and `@goto name` continues the run there, as in Julia. A jump back is a loop, and a jump can go into another branch of an `if`:

```julia
function read_kind(kind::Int, leads::Bool)
    if kind == 1
        leads && @goto is_operator
        return "name"
    elseif kind == 2
        @label is_operator
        return string("operator ", kind)
    end
    return "none"
end
```

- **The label stands in the same function,** and a function has a name of a label one time. A closure has labels of its own, and no jump leaves it.
- **A jump leaves loops, `let` blocks and the parts of a `try` without a `finally`.** As in Julia, no jump leaves the `try` or the `catch` when a `finally` stands behind them, and no `@label` stands in the `finally`. A jump that leaves the block
  of a `finally`, or a list from a rule, is an error, as for a `break`.
- **No jump goes into a loop, a `let` or a part of a `try`.** The variables of such a scope have no value there, and Julia refuses only the `try`.
- **A label is a statement.** It stands in no block that gives a value, such as that of `size = begin … end`. A `@goto` can leave such a block.
- **A variable has a value behind a label when each path to the label gives it one,** also each jump from behind the label. Else a read there follows the rules of
  [a variable that has a value only on some paths](#a-variable-that-has-a-value-only-on-some-paths): the edit gets a warning, and a run without a value throws an `UndefVarError`.
- **The type of a variable behind a label is that of all these paths.** A jump back with another type counts too, as the end of a pass of a `while` does.
- **The compiler does not know whether a jump back ends,** so a method with one does not keep `ends`, and it has no measure. A person can stop the run at each jump back.
- **New code can hold the two forms too:** the text of `parse_code` and `run_code`, a `quote`, and the code of [a request](../runtime/instance.md), where a jump stays in the same request.

## A list from a rule

`[x * x for x in items if x > 1]` makes an array with one element for each pass of its loops. The compiler makes the loops themselves, and no closure.

```julia
[string(x) for x in items]                      # a `Vector{String}`
Any[x for x in items if x !== nothing]          # the written type of the elements
[(x, y) for x in items for y in 1:x if y != 2]  # the second loop runs for each pass of the first one
[r * c for r in 1:2, c in 1:3]                  # a matrix with 2 rows and 3 columns
```

- **Each loop is a `for`** with each form of values that a `for` takes, and with `(a, b)` for the parts of an element. Behind each one can stand an `if`.
- **A `,` between the first two loops makes a matrix,** as in Julia ([decision 364](../../design/architecture-decisions.md#364-a-matrix-in-brackets-and-a-list-with-two-loops-are-calls-of-the-library)). The first loop gives the rows, the second one the columns, and the first variable moves fastest.
  The values of both loops come one time, before the first element, so they do not see the variable of the other loop. With an `if` or with a `for` behind the two loops, the result is a list. It is also a list when a loop over a value finds the count only at its end, as for `eachsplit(text)`.
  Such a rule needs the group `library/matrix.gl`. Three loops with a `,` and no `if` make an array with three dimensions in Julia, and the language refuses them. Without brackets, as in `sum(r * c for r in 1:2, c in 1:3)`, the language refuses the `,`: write `sum([r * c for r in 1:2, c in 1:3])`.
- **The variables of the loops are new ones.** A variable around the list with the same name keeps its value. The values of the first loop see the variables around the list, so `[x + 1 for x in x]` reads the outer `x`, and the values of
  each other loop see the variables of the loops before it.
- **Only the element can change a variable of the list, and only the last one** ([decision 350](../../design/architecture-decisions.md#350-only-the-element-changes-a-variable-of-a-list-and-only-the-last-one)).
  `[(x = x + 1; x) for x in items]` is right. The language refuses `x = 9` in the element of `[… for x in items for y in others]` and in the test behind each `if`, also in a closure and by `catch x`. Julia gives each variable its value
  again for each element. Write a new variable, as in `[(next = x + 1; next + y) for x in items for y in others]`. The values of a later loop can change a variable of an earlier one, as in Julia.
- **A variable that a test makes is a variable of this test alone.** With the constant `limit = 100`, `[limit for x in items if (limit = x; limit > 1)]` gives `100` for each element, as in Julia. A test can change a variable of the function
  around the list.
- **No statement leaves the list.** A block in the list holds no `return`, and no `break` and no `continue` of a loop around the list, as in Julia. To leave a function or a loop there, write a loop with `push!`.
- **Before the `[` stands a type or nothing.** With a type, each element changes into it, as in `T[a, b]`. Without one, the list has the exact type of the element when the compiler knows it.
- **For an element of an open type, such as `Any`, the run finds the type of the list from its elements, as Julia does.** It is the nearest type above them all:

  | The elements | The type of the elements in the list |
  | --- | --- |
  | `1`, `2` | `Int` |
  | `1`, `nothing` | `Union{Nothing,Int}` |
  | `1`, `2.5` | `Real` |
  | `Label("a")`, `Mark(1)`, two structs below `Item` | `Item` |
  | `Box{Int}(1)`, `Box{String}("a")` | `Box` |
  | `(1, 2)`, `(1, 2.5)` | `Tuple{Int,Real}` |
  | `(1,)`, `(1, 2)` | `Tuple{Int,Vararg{Int}}` |
  | `[1]`, `["a"]` | `Vector` |
  | `[1]`, `1:2` | `AbstractVector{Int}` |
  | `1`, `"a"` | `Any` |

  Only the run knows the type of such a list, and the compiler knows a type above it: `Vector{<:Item}` for elements below `Item`, and `Vector` for elements of the type `Any`. So `list[1]` has the type `Item` or `Any`, and a call with the list
  selects its method in the run.
- **The nearest type can be one that the language does not have,** and then the run ends with the message of the limit. Two tuples with the same names and different types, or with different names and the same types, have such a type. Write the type before the
  `[`, as in `Any[x for x in items]`.
- **Two pairs such as `:a => 1` and `:a => "b"` have the type `Pair{Symbol}`,** so the list is a `Vector{Pair{Symbol}}`, as in Julia. A method with an argument of this type takes the list, and so does `Vector{<:Pair}`.
- **A tuple with names needs its type in a text of the program,** as at `typeof(value)`. Without it, the run ends with the message of the limit.
- **An empty list of an open type has the type that the compiler knows for the element** ([decision 288](../../design/architecture-decisions.md#288-an-empty-list-from-a-rule-has-the-type-that-the-compiler-knows)). Julia takes the type that its own
  compiler finds, and the two can be different: for an empty `numbers::Vector{Any}`, `[x + 0.5 for x in numbers]` is an `Any[]` in Julia and a `Float64[]` here. Write the type before the `[` when it is important.
- **`T[f(x) for x in items]` can have a `T` that only the run knows,** in a method `where {T}` that a call selects in the run. The code there is that of a `T[]` with a `push!` for each pass, so it changes each element into the type `T` and
  throws the exceptions of Julia. Before the `[` stands a type of the program or a type parameter, and not a variable ([below](#a-type-as-a-function)).
- **A test with `isa` behind the `if` says the type of the element,** as in each other `if`: `[x for x in items if x isa Int]` is a `Vector{Int}`, also when it is empty. Julia gives the same type for a list with one loop, and an `Any[]` for an
  empty list with two loops.
- **Do not change the length of the values while the list reads them.** In `[pop!(items) for item in items]`, Julia makes the array of the result before the first pass, with the length that `items` has there. The loop here reads the
  length in each pass, as each other `for` does.

## A rule without brackets

`(x * x for x in items if x > 1)` is a value that holds the rule, and it computes no element before a loop asks for one. As an argument of a call, it needs no parentheses of its own.

```julia
sum(x * x for x in items)                      # no array comes into the memory
any(name == "a" for (name, value) in fields)   # the elements after the first `true` are not computed
Dict(string(x) => x for x in items)            # an entry for each item
join((string(x) for x in items if x > 1), ", ")
```

- **It is a call of a method,** as in Julia: `Base.Generator(x -> x * x, items)`, with `Base.Filter(x -> x > 1, items)` around `items` for an `if`, and with `Base.Flatten` for a second `for`. The structs and their functions stand in
  [the library](../library/library.md#the-rules-without-brackets), so a program with such a rule needs the group `library/generator.gl`. `(x for x in items)` calls no function for its elements.
- **The forms are those of [a list from a rule](#a-list-from-a-rule):** more than one `for`, an `if` behind each one, and `(a, b)` for the parts of an element. The language refuses a `,` between two loops here, a `return`, a `break` or a `continue` that leaves the rule, and a new
  value for a variable of the rule at each place but one: the element can change the last variable.
- **`f(x) for x in items` stands in parentheses, or as an argument of a call.** `f(a, x for x in items)` has a rule as its second argument, and `f(x for x in items; key = 1)` a keyword behind it. `[a, x for x in items]` is an array
  with two elements, of which the second one is a rule.
- **The variable of the loop has the type of the items.** The functions of a rule are closures. The argument of another closure without a written type is `Any`, but here the compiler knows the list that gives the argument.
- **The rule reads the variables around it when a loop asks for an element,** and it computes each element again for each loop, as in Julia. `rule = (push!(log, x) for x in items)` changes `log` only when a loop goes through `rule`.
- **A `for` over a rule of the same method is refused:** `for y in (x + 1 for x in items)` needs the brackets `[x + 1 for x in items]`. A method that gives [a closure of its own](#closures-and-functions-as-values) to another one can call only
  a method with a written result type, and no `iterate` of the library has one, because its result has the type of the items. A `for` over a rule that is an argument of the method is in the language.
- **The run finds the types that the compiler does not know,** as for a list with brackets. An empty list, set or dictionary of such a rule has `Any` in its type, where Julia has the type that its own compiler finds.
- **`f(rule...)`, `[0, rule...]` and `Tuple(rule)`** take the elements of a rule, as [`...` takes each value that a loop takes](#tuples-of-each-length). `Tuple(f(x) for x in items)` is `((f(x) for x in items)...,)`.

## Two kinds of numbers

An operation takes two numbers of different types, and gives the type and the bits of Julia. A `Bool` counts as a number: `true` is 1 and `false` is 0. The compiler
knows both types and writes the change of a number into the code ([decision 165](../../design/architecture-decisions.md#165-the-compiler-changes-a-number-where-julia-does-and-a-comparison-compares-exact-values)).

| Operation | The type of the result | Example |
| --- | --- | --- |
| `+`, `-`, `*`, `&`, `\|`, `xor` of two whole numbers | the larger type; of two types of one size, the one without a sign | `Int32(1) + 1` is an `Int`, and `-1 + UInt64(1)` is `UInt64(0)` |
| `+`, `-`, `*`, `/`, `div`, `rem` with a float | the type of the float, and `Float64` for a `Float32` and a `Float64` | `1 + 1.5f0` is `2.5f0` |
| `+`, `-` of two `Bool` | `Int` | `true + true` is 2 |
| `/` of two whole numbers | `Float64` | `1 / UInt8(2)` is 0.5 |
| `div`, `rem` of two whole numbers | the size of the larger type and the sign of the first one | `div(UInt8(7), 2)` is a `UInt64` |
| `^`, `<<`, `>>`, `>>>` with a whole number behind the sign | the type of the first value, and `Int` for a shift of a `Bool`. `>>` keeps the sign of the number, and `>>>` fills the new bits with 0. | `Int32(2) ^ 3` is an `Int32`, and `-8 >> 1` is `-4` |
| `^` with a float as the exponent | `Float64`, by a method of the library ([library.md](../library/library.md#the-power-of-two-floats)) | `2 ^ 0.5` is 1.4142135623730951 |
| `'a' + 1`, `1 + 'a'`, `'b' - 1` | `Char` | `'a' + 1` is `'b'` |
| `'b' - 'a'` | `Int` | 1 |
| `==`, `!=`, `<`, `<=`, `>`, `>=`, `isless`, `isequal` | `Bool`. A comparison changes no number: it compares the exact values. | `2^53 + 1 == 2.0^53` is `false`, and `-1 < UInt64(1)` is `true` |

A `===` of two types stays `false`, and a character is never `==` to a number.

**A place with a type changes a number into its type,** as `convert` of Julia does. A number, a `Bool` and a `Char` change into each other there:

| Place | Example with the type `Float64` |
| --- | --- |
| a field, also in a call of the default constructor and of `new` | `point.x = 4`, `Point(1, 2)` |
| an element of an array | `sizes[1] = 3`, `push!(sizes, 2)`, `Float64[1, 2]` |
| [an array without a written type](#an-array-without-a-written-type) with two kinds of numbers, whose type is that of the sum | `[1, 2.5]` is a `Vector{Float64}` |
| the result of a method with a written type | `return 1` in `function f()::Float64` |
| a scoped value in a `with` | `with(f, SCALE => 2)` |

- A place with the type `Union{Nothing,Float64}`, `Union{Missing,Float64}` or `Union{Missing,Nothing,Float64}` changes a number into a `Float64`. A place with more than one type of numbers, such as `Union{Int,Float64}`, changes none.
- A number that does not fit throws an `InexactError`, such as 1.5 for a field `Int`. A whole number that a float can not hold gets the nearest float.
- **A variable, an argument and a keyword change nothing,** as in Julia: `f(1)` finds no method `f(::Float64)`.
- **An array, a dictionary, a set, a pair, a part of a text and a tuple of two or three parts** change by [a method of the library](../library/library.md#the-methods-of-convert), so a program that takes the library has `Row([1])` with a
  field `Vector{Float64}`. A struct changes only by [an own method](#an-own-method-of-convert).
- **A tuple changes part by part,** in the order of the parts: `(1, :a, 2, 3)` is `(1.0, :a, 2, 3.0)` in a field of the type `Tuple{Float64,Symbol,Int,Float64}`, and `(a = 1,)` is `(a = 1.0,)` in a field of the type
  `@NamedTuple{a::Float64}`. A part of an open type changes there or throws its `MethodError`. The value needs as many parts as the type, and the same names in the same order.
- **The default constructor that changes its values is a method with `Any` for each field,** as in Julia. An own method that accepts fewer types wins against it, such as `Row(count::Int)`. It wins
  against an own method such as `Row(items...)`: with the field `items::Vector{Any}`, `Row([1, 2])` changes the array, and `Row(1, 2)` calls `Row(items...)`. It also wins when it can not change the value. The call `Row(1)` is then an error,
  and for a value of an open type the run throws the `MethodError` of `convert`. A program with such a call has one more method, as in Julia: `Row(count::Int)`.
- **A struct below `AbstractChar` or `Number` with one field** changes fewer values, because Julia has a method of its own there: `Letter(Int8(1))` for a `Letter <: AbstractChar` with
  a field `Int`, and `Money('a')` for a `Money <: Number`. Julia finds no winner between the two methods, so the compiler refuses the call. `Letter(1)` is right.
- **A wrong type can hide.** An `Int` that meets a `UInt64` gives a `UInt64`, so `UInt64(1) - 2` is a large number and no error.

### An own method of `convert`

A program can say how a value changes into a type of its own:

```julia
struct Radius
    size::Float64
end
mutable struct Disc
    radius::Radius
    limit::Union{Nothing,Radius}
end
function Base.convert(::Type{Radius}, value::Real)
    return Radius(value)
end
```

The call `convert(Radius, 2)` then gives `Radius(2.0)`. A place with a type calls `convert` for a value that has not this type, as in Julia. So `disc.radius = 2` and `Disc(1, nothing)` are right, and so are
`push!(radii, 2)`, `Radius[1, 2]` and `return 2` in a method with the result type `Radius`.

- **`convert(T, value)` gives back a value that has the type `T`,** and changes a number or a character. The type can be a type parameter or a value that only the run knows, as in `convert(T, 1)` and `convert(typeof(x), y)`. A call that no method takes is an error of the edit, or throws the `MethodError` of Julia when only the run knows the types.
- **An abstract type of numbers changes nothing yet.** `convert(Integer, 2.0)` and `convert(Number, 'a')` are errors of the edit. For a type or a value that only the run knows, they end the run. Julia gives `2` and `0x00000061`.
- **A place with the type `Union{Nothing,Radius}` or `Union{Missing,Radius}`** calls the method for `Radius`, and never one for `nothing` or `missing`.
- **A value that fits calls no method.** Only a scoped value in a `with` asks `convert` for each value, as in Julia.
- **The result must fit in the place.** For another value, the place throws the `TypeError` of Julia.
- **A method with a type parameter can stop for the type of a place,** such as `T(value, value)` for a struct with one field. The place is then no error of the edit. As at a call by name, the run stops there, and the definition with the place gets a warning.
- **A method `convert(::Type{Radius}, value)` with an open value also takes a `Radius`.** The method of Julia for a value that has the type takes it too, and none of the two is more exact. So `convert(Radius, Radius(1.0))` is
  an ambiguous call, in Julia and here. Write `value::Real`, or another type without `Radius`.
- **A method between two types of the language is refused,** such as `convert(::Type{Int}, value::String)`, when the language computes a call that it takes.
- **The order is that of Julia.** An array and a call of a struct compute all their values before they change the first one. `new(a, b)` changes `a` before it computes `b`.
- **A part of a tuple** changes as each other value: `disc.radius, count = 1, 2` calls the method when the place gets its value.
- **Of a union, only the types that do not fit need a method.** A `radius::Radius` takes a value of the type `Union{Nothing,Int,Radius}`. For `nothing`, which no method takes, the run throws the `MethodError` of Julia.
- **One form is not in the language yet.** An array with `...`, such as `Radius[first, rest...]`, ends the run at a part that needs a method. No `catch` takes this end.

## A text from values

`"$name: $(count + 1)"` is a text with values in it, and `string(name, ": ", count + 1)` gives the same text. `string()` is the empty text. Each value has a text, also one of an open type. The text
of a value that is no number, character, text or symbol is that of [its own `print` or `show`](#the-print-of-a-value). The text is that of `string` in Julia, which is not always the print of an answer:

| Value | Its text | The print of an answer |
| --- | --- | --- |
| `UInt8(5)` | `5` | `0x05` |
| `1.5f0`, `Inf32` | `1.5`, `Inf` | `1.5f0`, `Inf32` |
| `1e16`, `NaN`, `-0.0`, `true`, `nothing` | `1.0e16`, `NaN`, `-0.0`, `true`, `nothing` | the same |
| `'a'`, `'\xff'` | the bytes of the character | `'a'`, `'\xff'` |
| `"a\"b"` | the text itself | `"a\"b"` |
| `:size`, `Symbol("a b")` | `size`, `a b` | `:size`, `Symbol("a b")` |

- **All values come first, and then the text of each one,** as in Julia. So a text shows what a later value changed: with a `counter` that prints its total, `string(counter, " ", add!(counter))` gives
  the total after the call of `add!`. An own `show` runs only when no value of the text throws. A text in the text, such as `string("$counter", add!(counter))`, is one value, so it shows the total before the
  call. The same holds for `print`, `println` and `repr`.
- **After `$` stands a name or `(`.** `$name` is the value of a variable or of a constant. `$(…)` holds one value, also one with a text in it, such as
  `"$(ncodeunits("$name") + 1)"`. So `"$a.b"` is the value of `a` and then the text `.b`.
- **A `!` belongs to the name,** as in Julia: `"$name!"` reads the variable `name!`. `"$(name)!"` is the value of `name` and then a `!`.
- **One text has one printed form.** It has `$name` when the next byte can not belong to the name, and `$(name)` else. The code in `$(…)` stays in its line, so a line with a long
  text can have more than 120 bytes. A part with a letter by its number, such as `\x41`, or with another sign that starts with `\`, such as `\e`, stays as it is written.
- **The names in a text are uses,** as each other name. So `rename`, `uses`, `move` and a merge know them.
- **A text can hold names of the program,** such as `Label(2)` for a struct without an own `show`. So a new name of `Label` changes it, and the tests that wrote the name into a text run again
  ([decision 181](../../design/architecture-decisions.md#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language)).
- The first value of a scoped value has no value in its text.
- `"$(DEPTH[])"` reads the scoped value `DEPTH` when the program makes the text. `"$DEPTH"` is an error, because `DEPTH` alone is no value.

### A number with a base and a count of digits

`string(number; base = 16, pad = 2)` is the text of a whole number in another base, with zeros before it up to `pad` digits. `round(x; digits = 2)` rounds to a count of digits behind the point, and to
tens or hundreds for a count below 0. `round(x; sigdigits = 3)` keeps the first 3 digits of the number. The results are those of Julia:

| Call | Its result |
| --- | --- |
| `string(255; base = 16)`, `string(-5; base = 2, pad = 4)`, `string(7; pad = 3)` | `ff`, `-0101`, `007` |
| `string(5; base = 1)` | a `DomainError`. A base is a number from 2 to 62, or from -62 to -2. |
| `round(2.675; digits = 2)`, `round(1234.5; digits = -2)` | `2.68`, `1200.0` |
| `round(1234.5; sigdigits = 2)`, `round(0.012345; sigdigits = 3)` | `1200.0`, `0.0123` |
| `round(15; digits = 1)` | `15.0`, a `Float64`, for each type of whole numbers. A `Float32` gives a `Float32`. |

- **A base below 0** gives the digits of a negative number without a sign, as in Julia. For a number above the largest one of the type with a sign, such as `UInt32(4294967295)`, Julia throws an
  `InexactError` there. Giulia throws it only for a `UInt64`, and gives the digits of each smaller number.
- **The value can have an open type.** A value that is no number then throws a `MethodError`. The type of `round(x; digits = 2)` is `Union{Float64,Float32}` there.
- **The count of the digits** of a `round` can have each type of whole numbers, and an open type. A value that is no whole number then throws the `TypeError` of Julia. Two cases differ: `digits = nothing` throws this
  `TypeError` too, where Julia throws a `MethodError`. And Julia gives `round(1234.5; sigdigits = UInt64(1))` without a change, because its difference `1 - 4` of two counts is a large number there. Giulia gives `1000.0`.
- **`round` steps over the point and back:** `round(x * 100.0) / 100.0`, as Julia does. So the result is not always the nearest number with two digits.

## A command

`` `git -C $folder log --format='%h %s'` `` is a command: the name of a program and its words. No shell reads it, so a value in it is safe with each sign that it has ([decision 246](../../design/architecture-decisions.md#246-a-command-is-a-literal-and-its-meaning-is-a-method-of-cmd_gen)).
[The library](../library/library.md#commands-and-programs) has the type `Cmd` and the functions that start the program. The words are those of stock Julia:

| In the text | What it gives |
| --- | --- |
| a space | the end of a word |
| `'a b'` | one word with the space in it. Nothing else has a meaning between two `'`. |
| `"a $name"` | one word with the value of `name` in it. A `\` stands before `"`, `$` and `\`. |
| `\` before a sign | the sign itself |
| `$name`, `$(value)` | the text of the value as a part of its word. It never ends a word, also when it has a space. |
| a value that is a `Vector` or a tuple | a word for each element, so `x$names` gives `xa` and `xb` for `["a", "b"]` |
| a value that is a `Cmd` | its words |
| ` `` ` | a command without a word |

- **The literal calls `Base.cmd_gen`,** as a `for` calls `iterate`. Its one argument is a tuple with a tuple for each word, which has the parts of the word: `(("git",), ("-C",), (folder,), …)`. Without a method of it, the literal is an error, and the message
  names the library.
- **A value can not have a backtick in its code,** also not in a text there. Write the value into a variable first.
- **Two forms of Julia are not in the language:** a `|` between two commands, and a `~` at the start of a word for the folder of the user. Write `pipeline(first, second)` and `$(homedir())`. The other signs of a shell, such as `*` and `>`, are errors in both.
- **A letter outside of ASCII is a part of a word.** A control byte and a wide space are errors, because nobody sees them in the text. Give such a letter as a value.
- **The store keeps the quotes and the `\` of the text.** Only the space between two words changes: it is one space in the printed form, also for a new line or a tab.

## A pattern

```julia
const WORD = r"\w+"

function list_words(line::String)
    return [found.match for found in eachmatch(WORD, replace(line, r"([a-z])([A-Z])" => s"\1 \2"))]
end
```

`r"[a-z]+"i` is a [regular expression](../library/library.md#regular-expressions) with the flag `i`, and `s"\1 \2"` is the text that `replace` puts in the place of a match. Both are literals, as in Julia
([decision 270](../../design/architecture-decisions.md#270-regular-expressions-have-an-own-engine-and-a-literal-has-machine-code-of-its-own)).

- **Each sign stands for itself between the quotes,** also `\` and `$`. Only `\"` is a `"`. A `\` before the last quote needs a second one: `r"\\"` finds one `\`.
- **A literal is a constant without a name.** The program computes it at the first use, one time in each process, as [a computed constant](#constants). So a literal in a loop costs only one read.
- **Two literals with the same text and the same flags are one value,** so `r"a" === r"a"` is `true`. In Julia it is `false`, and `==` gives `true` in both.
- **The literal calls `Base.r_str` or `Base.s_str`,** as a command calls `Base.cmd_gen`. The library has both. No other code can call them.
- **The flags are the letters of `Regex(text, flags)`:** `i`, `m`, `s` and `x`. The text of a change has no flags.
- **A wrong pattern is known at the edit.** Only the library can say that `r"[a-z"` is wrong, so a process of the tests reads each new pattern one time ([PatternCheck.gl](../../../server/PatternCheck.gl)). The answer of the edit has
  the literal in [`wrong_patterns`](../../guide/command-reference.md#faults-and-warnings), and `giulia build` refuses the program. In Julia, the macro `@r_str` throws the same reason when it reads the file.
- **A literal can have more than one line,** also between `"""`, as in Julia. Then the lines lose their common spaces, and the printer gives them the spaces of their place. With the flag `x` the
  pattern can have spaces and comments of its own. A carriage return in the text is a new line, as in Julia. Directly behind a `\` it is an error: write `\r` for it.
- **The other texts with a name before them,** such as `raw"…"` and `b"…"`, are not in the language.

## A print

`println("count: ", count)` writes the text of its values and a new line, and `print` writes no new line. The values are those of [a text](#a-text-from-values), and so are their
texts. `println()` writes only the new line. A call gives no value, so it is a statement, and it takes no keyword. Each call gives its whole text in one piece. Only an executable has a
[buffer](../runtime/executable.md#the-output), when no terminal reads its output.
`println("count: $count")` does the same work as the call above: it makes no `String`, also with many lines. For a value that needs [its own print](#the-print-of-a-value), the call makes the text of this value first, and all texts go out together.

| Where the program runs | Where the text goes |
| --- | --- |
| [an executable](../runtime/executable.md#the-output) | the standard output |
| `giulia evaluate` | the field `output` of the answer |
| `giulia explain` of a test that does not pass | the field `output` of the answer: the text of the run in the program of now |
| a test for `set`, `merge`, `test` or `build` | nowhere |
| `giulia run` | a line of its own, such as `{"step": 3, "output": "count: 1\n"}`, before the line of the state |

**A print is an effect outside of the program, but not in a test** ([decision 173](../../design/architecture-decisions.md#173-a-print-is-an-effect-of-a-method-and-not-of-a-test)):

| The method | reaches only a print | reaches a C function without the pure declaration |
| --- | --- | --- |
| a test without a `declares` | runs, and the server keeps its result | an error |
| a method with `declares(!outside_effect)` or `declares(same_result)`, a `keeps` with one of these words, a condition, a measure | an error | an error |
| each other method | its facts `!outside_effect` and `same_result` are a `no` | the same |

- A print changes no memory of the run, throws nothing and ends.
- **A print gives no other [task](#tasks) a turn.** This is the order of stock Julia with its output in a file. With a terminal or a pipe, a print of stock Julia lets the tasks
  that can run go on, so a program that needs one order says it with `wait` or `yield`. The text of one call stays whole in both.
- **A text for the standard error output** has the same rules. An executable writes it at once, without the buffer. The answers of `evaluate` and `explain` have it in the field `error_output`, and `giulia run` writes a line such as
  `{"step": 3, "error_output": "no color\n"}`. `stderr` is a value of [the library](../library/library.md#the-standard-streams).

## An output

An `IO` is a value that takes bytes. `IOBuffer()` keeps them in memory, and a program can write own types of `IO`
([decision 181](../../design/architecture-decisions.md#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language)):

```julia
mutable struct LetterCount <: IO
    count::Int
end

function Base.write(io::LetterCount, byte::UInt8)
    io.count = io.count + 1
    return 1
end

function show_size(io::IO, name::String, size::Int)
    return println(io, name, ": ", size)
end

function make_line(name::String, size::Int)
    io = IOBuffer()
    show_size(io, name, size)
    return String(Base.take!(io))
end
```

| Call | What it does |
| --- | --- |
| `write(io, text)`, `write(io, byte)`, `write(io, bytes)` | writes a `String`, a `UInt8` or a `Vector{UInt8}`, and gives the count of the bytes |
| `print(io, a, b, …)`, `println(io, a, b, …)` | writes the texts of the values, which are those of [a print](#a-print). It gives no value. |
| `Base.take!(io)` | gives the bytes of an `IOBuffer` as a `Vector{UInt8}`, and the buffer is empty after it |
| `String(Base.take!(io))` | gives the text. `String` of an array of bytes empties this array, as in Julia. |
| `IOBuffer(text)`, `IOBuffer(bytes)` | gives a buffer with these bytes for [the reads of the library](../library/library.md#the-reads-of-a-buffer). A write into it throws an `ArgumentError`. |

- **An own type of `IO` needs one method,** `Base.write(io::LetterCount, byte::UInt8)`. A text and an array then go to it byte for byte. With a method for a `String`, a text goes to it as a whole. A method for a value of another
  type, such as `Base.write(io::IO, label::Label)`, is possible too.
- **A `print(io, …)` of numbers, characters, texts and symbols is one call of `write(io, text)`** with the text of all its values. Julia calls `write` for each value. The bytes are the same, and only an own method of
  `write` sees the difference. With another value among them, it is one print after the other.
- **A write into a buffer is a change of this value,** as `push!` is, and no effect outside of the program. The facts of a print into another `IO` are those of the method of `write` that it calls.
- **The bytes that went out before an exception stay** in the output.
- **The library writes each other value:** a character, a number, a symbol, an array of numbers, and several values in one call ([library.md](../library/library.md#the-writes-of-other-values)). A program can add a method of `write` for each call that no method
  of the language takes, such as `Base.write(io::IO, label::Symbol)`.
- **A buffer has the fields `data` and `writable` of Julia,** when the compiler knows that the value is an `IOBuffer`. `length(io.data)` is the count of the bytes here, and Julia has more room there. In place of the field `ptr` of Julia, it has `place`, which is 0 at the end of a
  buffer that takes writes, and `tail`, the array for the next byte. Only the library reads them, and `position(io)` gives the place in both languages.
- **`IOBuffer(bytes)` reads the array itself,** so a change of an element shows in the buffer, as in Julia. A change of its length shows here too, and not in Julia.

## The print of a value

`show(io, value)` writes a value as the code that makes it, such as `Label("a")`, and `repr(value)` gives this text. `print(io, value)`, `string(value)` and `"$value"` write a text, a character and a symbol as they are, and each other
value as `show` does. The print of each value is that of stock Julia. A program changes the print of its own types with own methods:

```julia
struct Label
    name::String
end

function Base.show(io::IO, label::Label)
    return print(io, "<", label.name, ">")
end

function describe_labels()
    return string([Label("a"), Label("b")])        # Label[<a>, <b>]
end
```

- **An own `show` counts in each place:** in an array, in a tuple, in the field of another struct, in `"$label"` and in a value of the type `Any`. An own `print` counts only where a program prints the value itself, as in Julia.
- **A method has two arguments,** and the second one takes only structs and abstract types of the program. So a value of the language has one print in each program.
- **An own `string` is the text of one value,** as in `Base.string(label::Label) = label.name`. It has one argument and gives a `String`. `string(label)`, `"$label"`, `error(label)` and `map(string, labels)` call it. Each text
  with more values, such as `string(label, 1)` and `"the $label"`, has the print of each value, and so have `print(io, label)` and `join(labels)`. The rule is that of Julia.
- **An own `show`, `print` or `showerror` gives no value.** Each `return` in it computes its value, and the value goes away, as in `Base.show(io::IO, pair::Pair) = (print(io, "<"); show(io, pair.left))` and
  `return isempty(label.name) || print(io, label.name)`. So a `show` can call the `show` of its parts without a written result type. In Julia, no caller reads the value.
- **An own `show` can have type parameters,** as in `Base.show(io::IO, box::Box{T}) where {T}`. It takes the values that it takes in Julia, also a value of an open type, such as `Any`,
  whose type only the run knows.
- **An error in an own `show` or `print` blocks each function that can reach it,** and no other one. A function that prints a value of an open type can reach the own `show` of each type.
- **The names in a text are the names of now.** A rename of `Label` changes `repr` of a value without an own `show`. The tests that wrote this name into a text run again, and no other one.
- **An answer never uses an own `show`.** The value in the answer of `evaluate`, of `explain` and of a broken condition is [the print of the run process](../runtime/runtime.md), which shows each field. An agent then sees what the
  value holds, and no code of the program runs for the answer.
- **A value that holds itself** shows `#= circular reference @-1 =#` in the inner place, as in Julia. The number says how many values are around it. The print of a set, a dictionary or a matrix of the library counts only
  such values, so with a list between them the number is smaller than in Julia.
- **An own list prints as an array:** a value of a type below `AbstractVector` without an own `show` gives `[4, 5]`, with the items that its own `length` and `getindex` give
  ([decision 234](../../design/architecture-decisions.md#234-a-method-can-take-an-abstract-type-of-the-arrays-and-the-language-keeps-its-own-arrays)). An item whose read throws a `BoundsError` or an `UndefRefError` shows
  `#undef`, as in Julia. In an answer, such a value has the print of a struct, because no code of the program runs there.
- **A struct below `Integer`, `AbstractString` or `AbstractChar`** has the print of a struct, such as `Money(3)`. The print of stock Julia stops for it, because it reads the digits or the characters of the value. With an own `show` or
  `print`, each text that stock Julia gives is that of the language.
- `show` takes an output and a value. `show(value)` alone and `show(io, MIME("text/plain"), value)` are not in the language.
- **`show`, `print` and `showerror` are values too,** as in `sprint(show, label)`. Such a value takes an output and one value, and `showerror` also takes the calls that waited.

## The keys of an output

`IOContext(io, :key => value)` is an output that writes to `io` and has a key more. `Base.get(io, :key, default)` reads the key, or gives `default`. So a caller can tell each `show` below it how to print:

```julia
struct Folder
    name::String
    parts::Vector{Folder}
end

function Base.show(io::IO, folder::Folder)
    depth = Base.get(io, :depth, 0)::Int
    print(io, folder.name)
    for part in folder.parts
        print(io, "\n", depth + 1, " ")
        show(IOContext(io, :depth => depth + 1), part)
    end
end

function describe_start(numbers::Vector{Int})
    return repr(numbers; context = IOContext(IOBuffer(), :limit => true))        # the first and the last 10 numbers, with ` … ` between them
end
```

| Form | What it gives |
| --- | --- |
| `IOContext(io, :depth => 1, :limit => true)` | an output with these keys. The last one of two equal keys counts. |
| `IOContext(io, other)` | an output that writes to `io` and has the keys of `other` in place of its own |
| `IOContext(io)` | an output that writes to `io` and has its keys |
| `Base.get(io, key, default)` | the value of the key, with the type `Any`. An output without keys gives `default`. |
| `for (key, value) in io.dict` | each pair of an `IOContext`, the newest one first |
| `repr(value; context = io)` | the text of `show` with the keys of `io`. `nothing` stands for no keys. A pair such as `:limit => true`, or a tuple of pairs, needs the [library](../library/library.md#what-it-has). |

- **An output can have an open type,** as the `io` of `sprint(io -> show(IOContext(io, :limit => true), value))`. A value that is no `IO` then throws the `MethodError` of Julia, after the call computed the value of each key. The `args` of
  this exception have each key and its value, where Julia has the pair.
- **A loop over `io.dict` gives each pair that was added,** also the older ones of the same key. So `show_circular` of Julia finds each list around a value, which the key `:SHOWN_SET` holds. The output must have the type `IOContext`. Each other use
  of `io.dict` is an error, because the value is no dictionary here. The print of the language adds the key `:typeinfo` in some places where Julia adds none, so count the pairs of one key and not all of them.
- **Three keys have a meaning for the print of the language,** as in Julia. With `:limit => true`, an array shows only its first and its last elements. `:typeinfo` is the type that the reader of the text knows already, so
  `[1.5f0]` prints as `Float32[1.5]`. The print of an array sets it for its elements.
- **With `:compact => true`, a float has at most 6 digits,** as in Julia: `1.23456789` prints as `1.23457`, `1234567.0` as `1.23457e6`, and `1.0e10` stays as it is. `show` of a `Float32` then has no `f0`, so `1.5f0` shows as `1.5`.
  Each array, tuple, struct, dictionary, set and pair gives the key to its parts, and none sets it. A pair shows as `1=>2`. A text with `$`, `string(…)` and `repr(value)` have no output, so their floats always have all their digits.
  An own `show` can read the key, as each other key.
- **`get`, `take!` and `sprint` without the `Base.`** are functions of the [library](../library/library.md#what-it-has). So is `haskey(io, :compact)`, which is `false` for each output without the key, as in Julia.

## The text of an exception

`showerror(io, exception)` writes the text of an exception for a person. A program writes own methods, with the rules of an own `show`:

```julia
struct NoLabel <: Exception
    name::String
end

function Base.showerror(io::IO, exception::NoLabel)
    return print(io, "there is no label ", exception.name)
end

function describe_failure(work::Function)
    io = IOBuffer()
    try
        work()
    catch exception
        showerror(io, exception, catch_backtrace())
    end
    return String(Base.take!(io))
end
```

- **An exception of the language has the text of Julia,** such as `BoundsError: attempt to access 3-element Vector{Int64} at index [5]`. Three texts are shorter, as below.
- **Without an own method, the text is that of `show`,** with an own `show` too. This holds for each value that a program throws, and for a `ConditionError`.
- **A third value adds the calls that waited,** as `catch_backtrace()` gives them:

```text
too large
Stacktrace:
 [1] (::Adder)(::Int64)
 [2] (::closure 2 of run(String))(::Any)
 [3] call_later(::Any, ::Int64)
 [4] with_key(::Int64; width::Int64)
```

- **A line is the name of the method** with the types of its arguments. It has no file and no number of a line, because a method of a program has none. Of more than 20 calls, the list has the first 15 and the last 5, with a line `⋮` between them.
- **The list is that of [the calls that waited](../runtime/runtime.md#the-calls-that-waited).** So a call at the end of a function, or a recursion that is a loop in the machine code, can be missing. An executable and a run for `explain` have no
  names of calls, so the list is empty there, also that of a failed task, and the text of the exception stands alone. An empty `Vector{Any}` gives no list, as in Julia. Each other third value throws a `MethodError`.
- **The exception of a task** has the text and the list of the task after its own, in lines that start with four spaces more, as in Julia.
- **An executable that ends with an exception writes the text of its `showerror`,** also of an own method ([executable.md](../runtime/executable.md#the-text-of-a-value-that-ends-the-run)). The answer of a test, of `evaluate` and of `explain` shows the fields of
  the exception, and calls no `showerror`.
- **The names in a text are the names of now,** as in [the print of a value](#the-print-of-a-value). A test repeats when the name of a method or of a type in its text changes. A test that takes a `MethodError` and does not write its text
  does not depend on the names.

**What is different from Julia:**

| Text | In Giulia |
| --- | --- |
| a `FieldError` | has no list of the fields of the type: ``FieldError: type Point has no field `span` `` |
| a `MethodError` | has only its first line: `MethodError: no method matching area(::Float64)`. The methods with a similar name, and the reason why they do not fit, are not in it. |
| a tuple in the text of a `MethodError` | is `::Tuple` or `::NamedTuple`, without the types of its parts, when only the run knows its type |
| a type in the text of a `MethodError` | is `::DataType`, where Julia writes `::Type{Int64}`, when no method of the function has a [`Type{…}`](#a-type-that-selects-a-method) |
| a closure | has the name that each answer gives it, such as `closure 1 of run(String)` |
| two equal calls that follow each other in a list | each one has its line, where Julia writes one line with a count |

## A number from a text

`parse(T, text)` gives the number in a text, and `tryparse(T, text)` gives the same number, or `nothing` when `parse` throws
([decision 176](../../design/architecture-decisions.md#176-the-run-process-reads-a-number-from-a-text-as-julia-does)). `T` is one of the eight types of whole numbers,
`Float64`, `Float32` or `Bool`, or [a type with a method of its own](#a-number-from-a-text-of-an-open-type). Both read the text as Julia does:

| Text | `parse(Int, text)` |
| --- | --- |
| `"3"`, `"+3"`, `" 3 "`, `"\t3\n"`, `"00012"`, `"- 3"` | the number. A space is each character that `isspace` of Julia accepts. |
| `"0x10"`, `"0b11"`, `"0o17"` | 16, 3, 15 |
| `""`, `" "`, `"-"` | `ArgumentError("input string is empty or only contains whitespace")` |
| `"3x"` | `ArgumentError("invalid base 10 digit 'x' in \"3x\"")` |
| `"1 2"` | `ArgumentError("extra characters after whitespace in \"1 2\"")` |
| `"0x"` | `ArgumentError("premature end of integer: \"0x\"")` |
| `"9223372036854775808"` | `OverflowError("overflow parsing \"9223372036854775808\"")` |

- **An unsigned type** takes no sign: `parse(UInt8, "-1")` throws the `ArgumentError` of the digit `-`, and `parse(UInt8, "+1")` that of the digit `+`.
- **A float** takes `"1.5"`, `" 1e3 "`, `".5"`, `"5."`, `"inf"`, `"nan"` and `"0x1p3"`, and gives the nearest float. Another text, and a number that is too large or too small for the
  type, such as `"1e999"`, throw `ArgumentError("cannot parse \"1e999\" as Float64")`.
- **A `Bool`** is `"true"` or `"false"`, also with spaces around it, or a whole number that is 0 or 1. Another text throws `ArgumentError("invalid Bool representation: \"yes\"")`.
- **`tryparse` gives a `Union{Nothing,T}`,** so a program compares the value with `nothing` before it uses the number:

  ```julia
  count = tryparse(Int, text)
  if count === nothing
      return 0
  end
  return count + 1
  ```

- **Another text,** such as the part that `split` or `strip` gives, becomes a `String` first: `parse(Int, part)` means `parse(Int, String(part))`. So a value of the type `AbstractString` is a text of both too.
- **The facts.** Both have no effect, change no value, and give the same result for the same text. `parse` can throw an `ArgumentError`, and for a whole number an `OverflowError`.
  `tryparse` throws nothing, but it makes a value, because its number needs a box beside `nothing`.
- **Without a `catch`,** the reason of the run is the message of the exception, such as `invalid base 10 digit 'x' in "3x"`.

### A number from a text of an open type

When the compiler does not know the type or does not know that the value is a text, the run selects a method of `Base.parse` or `Base.tryparse`, as in Julia. The library has these methods in the group `library/parse.gl`:

```julia
read_number(value) = tryparse(UInt64, value)     # a text, or a `MethodError` for another value such as `nothing`

function read_kind(::Type{T}, text) where {T}    # each type that has a method
    return tryparse(T, text)
end
```

- **`parse(Int, 'a')`** with a character gives its digit, so `parse(Int, '7')` is 7. Another character throws an `ArgumentError`. `tryparse` takes no character.
- **`parse(Int, "ff"; base = 16)`** reads digits with a base from 2 to 62, and so does `tryparse(Int, "ff"; base = 16)`. A text with a base has no `0x`. Another base throws an `ArgumentError`, also in `tryparse`. These calls need the same group.
- **A program writes the method for its own type:**

  ```julia
  function Base.parse(::Type{Level}, text::AbstractString)::Level
      return Level(parse(Int, text))
  end
  ```

  `parse(Level, "3")` then calls it. A call with known types that no method takes is an error before the run.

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
| an operator | `+`, `-`, `*`, `/`, `^`, `<`, `>`, `<=`, `>=`, `==`, `!=`, `!`, `&`, `\|`, `<<`, `>>`, `>>>`, with as many arguments as the operator |
| a comparison with one value | `==`, `!=`, `<`, `<=`, `>`, `>=`, `isequal` and `in` with one argument, for a call such as `==(x)` or `in(items)` |
| an operator with one value | `~`, `+`, `*`, `\|`, `&` and `xor` with one argument, for a call such as `\|(x)` ([below](#an-operator-with-one-value)) |
| a sign without a meaning | `∘`, `\|>`, `=>` and `in` with two arguments, `:` with two or three |
| a key | `isequal(a, b)`, and `hash(value, seed::UInt64)`, which `hash(value)` calls ([below](#a-key-isequal-and-hash)) |
| the last index | `lastindex(items)` and `lastindex(items, dimension)`, which `items[end]` and `items[end, 1]` call ([more](#the-last-index-of-a-value-of-the-program)) |
| a loop | `iterate(items)` and `iterate(items, state)`, which `for item in items` calls ([below](#a-loop-over-a-value-of-the-program-iterate)) |
| the places of a value | `eachindex(items)`, which `for place in eachindex(items)` calls for a value of the program ([below](#the-places-of-an-array)) |
| a function | `length`, `push!`, `pop!`, `popfirst!`, `copy`, `isless`, `div`, `rem`, `xor`, `sqrt`, `round`, `codeunit`, `ncodeunits`, `wait`, `fetch`, `notify`, `write` |
| a change of a type | the name of a type of numbers, `Bool`, `Char`, `Symbol`, `String` |

- **An index can be a statement when it calls a method,** as in `request[]` and `page.width > 1 && page.request[]`, because the method can do something. An `items[1]` whose element the language
  computes does nothing, so it is an error there: "nothing uses this value; write `return` before it, or give it to a variable". Julia takes it.
- **Each other value alone in a line is an error too,** such as `a + 1`, and also a field such as `page.width`, where a method `getproperty` of the program could do something
  ([decision 392](../../design/architecture-decisions.md#392-a-value-alone-in-a-line-is-an-error)). Write `width = page.width` for such a read.
- **No method takes a call that the language computes.** So no edit changes what `1 + 2` or `values[1]` means. A method that takes only structs and abstract types of the program at one place or more always fits this rule.
  `Base.length(x::Any)`, `Base.length(x::Vector{Color})` and `Base.length(x::Union{Nothing, String})` are refused.
- **A method can take values of the language when the language computes nothing for them**
  ([decision 264](../../design/architecture-decisions.md#264-a-call-without-a-meaning-in-the-language-asks-for-a-method)), as in Julia: `Base.isless(a::Symbol, b::Symbol)`, `Base.getindex(items::Vector{T}, places::Vector{Int}) where {T}`,
  or `Base.length(x::Symbol)`. This also holds for each call with default values, and for each type of a union. The library has such methods for [the order of texts, symbols, lists and tuples](../library/library.md#the-order-of-values),
  for [`items[places]`](../library/library.md#the-ranges), for `String(symbol)` and for `x ^ 2.5`. A method of a program for fewer types than the one of the library is the one that a call selects, also inside `sort`.
- **An `AbstractVector{T}` counts too** for `length`, `getindex`, `copy`, `iterate`, `eachindex`, `==`, `isequal` and `hash`, and so do `AbstractArray` and `AbstractMatrix`
  ([decision 234](../../design/architecture-decisions.md#234-a-method-can-take-an-abstract-type-of-the-arrays-and-the-language-keeps-its-own-arrays)). The language keeps its own method for each `Vector{T}`, so only an own array
  type reaches the method of the program: `length([1, 2])` has the same meaning in each program. `write` has this rule too
  ([decision 415](../../design/architecture-decisions.md#415-write-takes-each-list)), when the first argument takes each `IO`.
- **`Function` is such a type too,** because each function that is a value comes from a program. The language has only `==` and `!=` for functions.
- **A comparison with one value** can take each type ([the functions that compare](#a-comparison-with-one-value-and-the-opposite-of-a-function)), and so can `∘`, `|>`, `=>`, `in` and `:`
  ([the signs without a meaning](#the-signs-without-a-meaning)), and `lastindex`.
- **A `write` of a program** can take each call that the language does not compute itself. The language writes a text, a byte and an array of bytes into an `IO`, and only in a call with two values. So a method can take a `String` first, which is the path
  of a file, another value behind an `IO`, or more than two values. `Base.write(io::IO, items::AbstractVector{T}) where {T}` is possible too, and `write(io, UInt8[1, 2])` stays the one of the language. With
  `io::IOContext` or `io::IOBuffer` it is refused, because both methods would then fit the call `write(io, UInt8[1, 2])` equally well.
- **The name has `Base.`** in a definition and not in a call. The printer writes an operator as `Base.:(==)`. The reader also takes `Base.:+`, as Julia does.
- **An operation without an own method** has the method of Julia. `a == b` is `a === b`, `a != b` is `!(a == b)`, `a < b` is `isless(a, b)`,
  `a > b` is `b < a`, `a <= b` is `(a < b) | (a == b)`, and `a >= b` is `b <= a`. So a struct with a method of `==` also has `!=`, and one with a method of
  `isless` has the four orders. Two arrays compare their elements with the `==` of these.
- **A struct below `Number`, `Real`, `AbstractString` or `AbstractChar`** gets fewer of these methods, because Julia has methods of its own for these types, and they stop for a
  struct. Without an own method, `==` compares two values of one type below `Number`, but not a `Money` with an `Int` or with another struct below `Number`. `==` of two values below
  `AbstractString`, below `AbstractChar` or below `AbstractArray`, and `<` and `<=` of two values below `Real`, always need an own method. In a method of an operator, of `isequal` or of `isless` for a type below `AbstractArray`, the other argument
  has an exact type, an abstract type of the program or an abstract type of the arrays.
- **An own method that takes such a struct** has an exact type or an abstract type of the program for each argument. For `Base.:(+)(a::Money, b)` and `Money(1) + 1`, Julia finds no
  winner between this method and its own `+(::Number, ::Number)`. This rule is only for the methods of a program. A print and `hash(value)` take a `Money` beside each other type: `string(value)` works for a `Union{Nothing,Money}`.
- **The other rules are those of each method:** default values, keywords, conditions, `declares`, the selection of the method with the fewest types, and an error for two methods
  without a winner.
- `===`, `!==`, `isa` and `<:` take no method of a program, as in Julia, and [each of them can be a value](#closures-and-functions-as-values). `&&` and `||` are no functions. The functions of the language that are not in the table take no method of a program.

### The signs of `div` and `rem`

`÷` is the function `div`, and `%` is the function `rem`, as in Julia. They are two names of one function, so the tree of a program has only the name of the function
([decision 185](../../design/architecture-decisions.md#185-the-signs-of-div-and-rem-are-other-names-of-these-functions)):

| The text of an agent | The text that the store shows |
| --- | --- |
| `div(a + b, 2)` or `(a + b) ÷ 2` | `(a + b) ÷ 2` |
| `rem(x, 10) == 3` or `x % 10 == 3` | `x % 10 == 3` |
| `reduce(÷, items)` or `reduce(div, items)` | `reduce(div, items)` |
| `function Base.:÷(a::Money, b::Int)` or `function Base.div(a::Money, b::Int)` | `function Base.div(a::Money, b::Int)` |

- **An own method of `div` holds for `a ÷ b` too,** and a command takes both names: `giulia show main '%'` shows the methods of `rem`.
- **A variable can have the name `div` or `rem`,** as in `rem = a % b`. The sign still means the function. Only where the store writes the name of the function, as for `÷` as a value, such a
  variable is an error.
- **`x % UInt8` gives the low bits of `x`** in the type at the right, as in Julia: `300 % UInt8` is `0x2c`, `-1 % UInt64` has 64 bits that are 1, and `3 % Bool` is `true`. The left side is a whole number, a `Bool` or a `Char`, and the right side is a type
  of whole numbers or `Bool`. Each other pair throws a `MethodError`, such as `2.5 % UInt8`. The type must stand in the text or be the value of a type parameter when the compiler knows `x`. The run finds it for a value of an open type
  ([decision 358](../../design/architecture-decisions.md#358-the-low-bits-of-a-number-the-members-of-a-union-and-map-with-names-that-only-the-run-knows)).

### A comparison with one value, and the opposite of a function

In Julia, `==(x)` is a function that compares each value with `x`, and `!test` is the opposite of the function `test`. The language has no method for them. [The library](../library/library.md) has
the methods, and a program can write them itself, as here for `==(x)`. The struct of the result is [a struct that is a function](#a-struct-that-is-a-function):

```julia
struct EqualTo <: Function
    x::Any
end
function (test::EqualTo)(value)
    return value == test.x
end
function Base.:(==)(value)
    return EqualTo(value)
end
function find_first(test::Function, names::Vector{String})
    for index in 1:length(names)
        if test(names[index])::Bool
            return index
        end
    end
    return 0
end
function find_name(names::Vector{String}, name::String)
    return find_first(==(name), names)       # the same as `value -> value == name` here
end
```

- **`==(x)` is a call of this method,** and `==`, `!=`, `<`, `<=`, `>`, `>=`, `isequal` and `in` have the form. `in(names)` tests whether a value is in `names`, as in `any(in(names), words)`. The method can take each type, because the language gives such a call no meaning. A method for fewer types wins for them, as in
  each other call. `isless(x)` is no such call, as in Julia.
- **`!test` is a call of a method of `!` with a `Function`,** such as `function Base.:!(test::Function)`. `!` of a `Bool` stays the one of the language.
- **Without such a method,** a call whose values have known types is an error. The message names the method and the closure that a program can write. For an open type, the run ends as at each operation that only Julia has.
- **The text** of a comparison with one value stands in parentheses directly behind another sign: `!(==(x))` and `-(<(x))`, but `!in(names)`. Julia reads `!==(x)` as the operator `!==`, and it
  refuses `1:<(x)`, `1:>(x)` and `1:==(x)`. In the text of an agent, a space behind the `:` is enough: `1: <(x)`.

### An operator with one value

In Julia, `|(x)`, `+x`, `*(x)`, `(&)(x)` and `xor(x)` give `x` itself. `+true` is the `Int` 1, and `*('a')` is a text. A macro can make such a call, as `|(test)` from a list of tests.

- **Each one is a call of a method with one argument,** as `==(x)` is. The library has the methods for the values that Julia takes, and a program can write one for its own type.
- **With more than two values,** the operator stands between them from left to right: `|(a, b, c)` is `(a | b) | c`. This also holds when the function is a value, as in `map(+, first, second, third)`.
- **`xor(a, b, c)`** is `xor(xor(a, b), c)`. An own method of `xor` with three arguments takes the call when the values fit.
- **`~x` changes each bit of a whole number,** so `~5` is `-6`, and `~0x0f` is `0xf0`. `~true` is `false`, and `~missing` is `missing`. The library has this method. `~` is a function as `+` is: `map(~, masks)`, `.~masks`,
  and `typeof(~)` as the type of an argument. So a package can take it as a mark in an index:

```julia
function Base.getindex(items::Items, ::typeof(~), name::Symbol)    # the method that `items[~, :name]` calls
    return find_deep(items, name)
end
```

- **`~` takes only the value behind it,** as `!` does, so `a & ~b` needs no parentheses. Before a power it takes the whole power: `~a ^ 2` is `~(a ^ 2)`. Julia reads `a ~ b` as a call with two values, for which it has no method. The
  language refuses this text. In `[a ~b]`, the `~` starts the next value, as the `-` in `[a -b]`.

### A key: `isequal` and `hash`

A dictionary finds a value by its key. It asks `isequal(a, b)` whether two values are one key, and `hash(x)` for the number that says where to look. So two values that are equal for `isequal` have one hash
([decision 190](../../design/architecture-decisions.md#190-hash-and-isequal-are-functions-of-the-language-and-a-struct-with-its-own-equality-has-no-hash)):

| The value | `isequal(a, b)` | Where `hash(x)` comes from |
| --- | --- | --- |
| a number, a `Bool` | `a == b`, but each `NaN` is equal to each other one, and `-0.0` is not equal to `0.0` | its value, so `1`, `1.0`, `UInt8(1)` and `true` have one hash |
| a character, a text, a symbol | `a == b` | its contents |
| an array, a tuple | the same length, and `isequal` of each two elements; for tuples with names also the same names | its elements in their order, with `hash` of each one |
| a struct with an own `==` or `isequal` | the own method | its own method of `hash`. Without one it has none. |
| another struct | `a === b` | `objectid` |
| a type, a function, an address, `nothing` | `a == b`, but two addresses of two types are not equal | `objectid` |
| `missing` | `b === missing` | `objectid` |
| a `WeakRef` | `isequal` of its value | the hash of its value |

```julia
struct Name
    text::String
    line::Int
end
function Base.:(==)(a::Name, b::Name)
    return a.text == b.text
end
function Base.hash(name::Name, seed::UInt64)
    return hash(name.text, seed)             # it uses only what `==` compares
end
```

- **A struct with an own equality and without an own `hash` has no hash.** Two equal values would have two hashes, and a dictionary would not find the key. The own `==` or `isequal` can also take an abstract type above
  the struct. `hash(name)` is then an error at the edit when the compiler knows the type, and else a `MethodError` in the run. Julia gives such a struct the hash of `objectid`. A struct whose own `==` takes only another
  type, such as `==(a::Name, b::String)`, keeps its hash.
- **An own `hash` has two arguments:** the value, and the seed with the type `UInt64`, which has the name `UInt` too. `hash(x)` always calls `hash(x, seed)` with one fixed number, and so does Julia. With an own `hash(name::Name)`, a value has two hashes in Julia: one alone, and another one in an array.
- **A method with a type parameter,** such as `==(a::Box{T}, b::Box{T}) where {T}`, works as each other method. For a value of an open type, the run finds the types and selects it, for `a == b`, for `isequal(a, b)`, which
  calls it, and for `hash(a)`, which asks whether the value has its own equality.
- **`invoke(hash, Tuple{Any,UInt64}, value, seed)` is the hash of the object,** as in Julia: `hash(objectid(value), seed)`, also for a value whose type has an own `hash` or an own `==`. An own `hash` uses it when its `==` compares a field with `===`.
- **The seed joins hashes:** `hash(point.x, hash(point.y, seed))` is the hash of two parts, and their order counts.
- **Each method of `hash` gives a `UInt64`, and each method of `isequal` with two values a `Bool`.** The compiler knows this before the body, so a method can call the function for a field of an open type, also when this call can select the method again. An own
  `==` needs a written result type there. The run tests a result of an open type, as `return value::UInt64` does, and throws a `TypeError` for a value of another type. Julia has no such test, and the call gives this value.
- **The numbers are not those of Julia,** so a program can not save a hash for Julia. Two processes of one store give one number for each value that can not change. A value that can change has the number of the run
  ([memory.md](../runtime/memory.md)).

### A loop over a value of the program: `iterate`

`for item in items` calls the two methods of `iterate` when the type of `items` is a type of the program, as in Julia
([decision 205](../../design/architecture-decisions.md#205-a-loop-over-a-value-of-the-program-calls-iterate-and-each-other-loop-stays-as-it-is)). `iterate(items)` gives the first element, and `iterate(items, state)` the next one. Each of them gives
a tuple with the element and the state, or `nothing` at the end. For a tuple whose count of parts only the run knows, such as `Tuple`, a value with fewer than two parts throws a `BoundsError`, as in Julia:

```julia
struct Countdown
    first::Int
end
function Base.iterate(countdown::Countdown, state::Int = countdown.first)
    if state == 0
        return nothing
    end
    return (state, state - 1)
end
function add_steps(countdown::Countdown)
    sum = 0
    for step in countdown
        sum = sum + step
    end
    return sum
end
```

The loop has the meaning of this text:

```julia
next = iterate(countdown)
while next !== nothing
    step, state = next
    sum = sum + step
    next = iterate(countdown, state)
end
```

- **An array, a range, a text and a tuple keep their own loops,** which call no function. No program can write an `iterate` for them.
- **The state is a value of each type:** a number, the rest of a list, or the state of another `iterate`. A struct with an array gives its loop to the array with `iterate(items.values)` and `iterate(items.values, state)`.
- **`iterate` of the language** takes an array, a text and a tuple, also when only the run knows the type of the elements or the count of the parts. The state is an `Int`. For a value of an open type, it also takes a number and a character, as in Julia. It is a function only at a call: `map(iterate, values)` is refused.
- **An abstract type or a union** works too: `for item in shape` with `shape::Shape` selects `iterate` in the run. When the methods give tuples of one size, each part of the element has the type that they agree on.
- **A value of the type `Any`, `AbstractVector{T}` or a union with an array** takes both ways. When a method of the program can take a value of this type, the run looks one time at the value before the first pass. It walks through an array, a
  tuple, a text, a number and a character, and it calls `iterate` for each other value. A value without an `iterate`, such as `nothing`, throws the `MethodError` of Julia. A type of the program below `Number`, `AbstractString` or
  `AbstractChar` needs a test with `isa` first, because Julia has methods of its own for it. So does `Union{Nothing,Stack}`, for which the language has no `iterate(nothing, state)`.
- **`a, b = items`, `for (a, b) in values` and `f(items...)` call `iterate` too** when only the run knows the type of the value. `a, b = items` asks for two elements and for no more, and `f(items...)` for all of them. Too few elements throw the `BoundsError` of Julia. The run looks one
  time at the value, as a loop does, so an array and a tuple go the way that they have without an own `iterate`. The elements of an own `iterate` first go into an array. So `!makes` does not hold for such a statement, and `ends` does not hold because of the rule below.
  For a value whose type the compiler knows as one of the program, `f(countdown...)` and `a, b = countdown` call `iterate` too, but `for (a, b) in countdowns` with a list of such values is an error of the edit.
- **An `iterate` with the result type `Any`** works too. A loop throws a `TypeError` when it gives another value than `nothing` or a tuple. Julia takes the fields of such a value.
- **The compiler does not know whether such a loop ends,** because no rule says that `iterate` gives `nothing` at some time. So its method can not keep `ends`, as with a `while` without a measure.
- **An `iterate` that can give `nothing` makes a tuple in memory of its own for each element,** because `Union{Nothing,Tuple{Int,Int}}` is an open type. So a method with such a loop can not keep `!makes` or `exact_types`.
- **Two small differences from Julia:** `iterate(text, state)` with a state inside of a character throws a `StringIndexError`. Julia gives a character with an error. When an own `iterate` throws at the second element of `a, b = items`, or has no second element, `a` keeps
  its old value. In Julia, `a` already has the first element.

### The methods of `String`

The language makes a text only from bytes, and `String(text)` is the text itself. Each other `String(value)` is a call of a method. The library has the methods for a symbol and for a `Vector{Char}`
([decision 231](../../design/architecture-decisions.md#231-stringvalue-calls-a-method-for-each-value-that-is-no-text-and-no-bytes)):

```julia
struct Path <: AbstractString
    text::String
end
function Base.String(path::Path)::String         # a method for a struct of the program
    return path.text
end
function show_name(name::Union{Symbol,AbstractString})
    return String(name)                          # the run selects: the text itself, the method of the library or the one of `Path`
end
```

- **`String(5)` is an error,** as in Julia. `string(value)` gives the text of each value.
- **A method for `String`, `Any`, `AbstractString`, `Vector{UInt8}` or `Vector{T}` is refused,** because a text or an array of bytes can be such a value, and their `String` is a part of the language.
- **The compiler refuses the call** when its value can be no text and no array of bytes, and no method can take it. For each other value of an open type the run decides, and it ends for a value that no method takes.
- **`String(bytes)` empties the array,** also for a value of an open type, as in Julia. `String(copy(bytes))` keeps it.

### The signs without a meaning

The language gives `f ∘ g`, `x |> f`, `a => b`, `item in items` and `first:last` no meaning. Each one is a call of a method of the program or of the library
([decision 189](../../design/architecture-decisions.md#189-two-signs-are-operators-without-a-meaning-in-the-language),
[decision 204](../../design/architecture-decisions.md#204-the-functions-for-arrays-are-code-of-the-library-and-two-forms-of-the-language),
[decision 223](../../design/architecture-decisions.md#223-a-pair-is-a-struct-of-the-library-and-the-language-only-takes-it-apart)):

```julia
function Base.:(∘)(first::Turn, second::Turn)    # a method for a struct of the program
    return Turn(first.angle + second.angle)
end
function Base.:(|>)(value, f)                    # the method of the library
    return f(value)
end
function show_size(name::String, log::Vector{Int})
    name |> ncodeunits |> size -> push!(log, size)
    return
end
function Base.in(number::Int, span::Span)
    return span.first <= number && number <= span.last
end
```

- **The ranks are those of Julia.** `∘` binds as `*`. `|>` binds less than `:` and more than `==`. Both join from the left. `=>` binds less than each other sign, so `x < 1 => y + 1` is a pair of two values, and it joins from the right. `in` has the rank of `==`, so `!(item in items)` needs its parentheses, and `a in b in c` is an error.
- **A method can take each type,** because no edit can change what the language means here. A method for fewer types wins, as in each other call.
- **`f ∘ g` with exact types is a direct call** of its method, and the compiler knows the type of the result. `x |> f` with the method of the library has the type `Any`, because only the run finds the code of `f`. `f(x)` is
  faster, and the compiler knows its type.
- **`x |> f` can be a statement,** also behind `&&` and `||`, because it calls `f`. `f ∘ g` and `a => b` alone are errors, as `a + b` is.
- **`=>` in the brackets of a `with` or an `IOContext`** is no call: `with(f, DEPTH => 1)` gives a scoped value its value, and needs no method.
- **Each sign is a value too,** as in `reduce(∘, turns)`. `∘(f)` and `∘(f, g, h)` are errors. Julia has them.
- **`in(item, items)` is the same call** as `item in items`, and the printer writes the second form. The name in a definition is `Base.in`. The methods of the library take an array or a tuple
  ([library.md](../library/library.md#the-functions-for-arrays)).
- **`first:last` and `first:step:last` are calls of `:`,** and [the library](../library/library.md#the-ranges) has the methods for whole numbers of each type, for `Float64` and for characters: `2:5` is a `UnitRange{Int}`, `'a':'e'` is a
  `StepRange{Char,Int}`, and `0.5:2.5` is a `StepRangeLen`. A method of a program has the name `Base.:(:)`. A `for` over `first:last` with two values of the type `Int` only counts, so it makes no range and needs no method.
- **Without a method,** a call is an error that names the method and the text without the sign. When only the run knows that no method takes the values, the run ends as at each operation that only Julia has.

### The places of an array

`eachindex(items)` behind the `in` of a `for` goes through the places from 1 to the number of elements:

```julia
function add_places(items::Vector{Int})
    total = 0
    for place in eachindex(items)
        total = total + place * items[place]
    end
    return total
end
```

- **The loop is the one of `1:length(items)`,** also in its time. It computes the array one time, before the first pass. When the body makes the array longer or shorter, the places stay the same, as in Julia.
- **Each other use is a call of a method:** `places = eachindex(items)`, `reverse(eachindex(items))` and a loop over the places of a value that is no array for the compiler. [The library](../library/library.md#the-ranges) has the
  method for each list and each tuple, which gives a `OneTo{Int}`. A text is refused. Julia has a meaning for it.
- **A program can write a method for its own types,** as `function Base.eachindex(shelf::Shelf)`. It gets no array: the loop over the places of an array has one meaning in each program.

### The count and the element, and two lists together

`enumerate(items)` and `zip(items, others)` stand behind the `in` of a `for`. The first one gives the number of the pass and the element, and the second one gives an element of each list:

```julia
function add_weights(items::Vector{Int}, weights::Vector{Int})
    total = 0
    for (item, weight) in zip(items, weights)
        total = total + item * weight
    end
    for (index, item) in enumerate(items)
        total = total + index * item
    end
    return total
end
```

- **The loop is a plain loop with a hidden count,** also in its time and in its facts. It makes no value in the memory for a pass. `for pair in enumerate(items)` gives the tuple itself.
- **`enumerate` takes each value that a `for` takes:** an array, a text, a tuple, a range, `eachindex(items)`, a value of an open type, and a struct with an [`iterate`](#a-loop-over-a-value-of-the-program-iterate).
- **`zip` takes two lists or more, and the shortest one ends the loop.** The first list is each value that a `for` takes. A range there is a value of the library. Each other list is an array, a tuple or a value of an open type. For an open type, the loop
  calls `iterate` in the run, so each list of Julia is right there, such as a text or a struct. A later list whose type the compiler knows, and which is a text or a struct, is an error of the check, and Julia takes it.
- **Both are values at each other place,** as in `map(f, enumerate(items))` and `pairs = zip(items, others)`: an `Enumerate` and a `Zip` of the [library](../library/library.md#loops-over-another-collection). A `for` over `enumerate(items)` or
  `zip(items, others)` never makes this value.
- **The value of a `zip` holds two or three collections,** and each one can be a text or a struct with an `iterate`. So `pairs = zip(items, "ab")` is right, and a `for` over `pairs` then has the elements of both.
- **A program has no method of its own for them,** because the loop calls none. The library has the methods, which take each value.

## Operations with open types

Each operation of the table above takes values of open types. The run looks at the types of the values, and gives the result or the exception of Julia
([decision 172](../../design/architecture-decisions.md#172-the-run-process-computes-an-operation-with-open-types)):

```julia
function add(a, b)
    return a + b                     # two numbers, a character and a number, two texts for `*`, or an own method of `+`
end
```

- **A value of the program** selects its own method, as in each other call. For each other value, no method of the program can take the call, because an own method needs a type
  of the program. So a new method changes no result for the values of the language.
- **The type of the result** is the one that the language and all methods that can fit give, and `Any` when they give more than one. `x + 1` with `x::Union{Nothing,Int}` is an `Int`,
  `length(x)` is an `Int` as long as each own method gives one, and `a + b` of two values of the type `Any` is `Any`.
- **An operation that Giulia does not have, and Julia has,** ends the run: "Giulia has no `*` of `Int64` and `Vector{Int64}` yet, and Julia has one". No `catch` takes this end. Where Julia
  has no method either, the operation throws the `MethodError` of Julia.
- **`wait`, `fetch` and `notify`** select their method when the program runs, as in `wait(event)` with `event::Any`: that of the language for a task or a condition, or one of the library or of the program. Each other value of a `fetch` is its result, as in Julia. A `notify` with
  a keyword needs a condition whose type the compiler knows, as in `notify(condition::Base.Condition; all = false)`.
- **An index** is a whole number of any type. Another number throws an `ArgumentError`, as in Julia. An `end` in the index is the last index of the value that the run has there
  ([more](#the-last-index-of-a-value-of-the-program)). For a value without one, such as a symbol, it throws the `MethodError` of `lastindex`.
- **A condition** with an open type, such as `if x`, `while x` and the left value of `&&`, tests for a `Bool`. Another value throws a `TypeError`. `a && b` with an open `b` gives the value of `b`
  without a test, as in Julia.
- **A place with a type** takes a value of an open type and changes a number, as for exact types. It calls [an own method of `convert`](#an-own-method-of-convert) when one takes the value. A value that does not fit throws the `MethodError` of `convert`, and a result of a method too.
- **The default constructor** changes the values of open types into the types of the fields. Beside own methods, a call selects it [as a call with exact types does](#two-kinds-of-numbers).
- **An own method of `==` whose body compares values of open types, or that uses `==` as a value,** needs a written result type, because each of the two results needs the other one: `function Base.:(==)(a::Node, b::Node)::Bool`.
- **An error of `==(Any, Any)` or of `isless(Any, Any)`,** such as an own `==` without a `return`, is also an error of each comparison that can reach it: of `a != b`, `a <= b`, `isequal(a, b)`, and of two arrays or tuples.
- **An own `push!`, `getindex` or `setindex!` that takes an array beside its struct,** such as `Base.push!(items, color::Color)`, is an error where a call can give it an array. Julia finds such a call
  ambiguous. A union with an array type, such as `items::Union{Color,Vector{Int}}`, is clear in Julia, so a call with it is no error. An own `setindex!` that also takes other indexes
  than whole numbers is ambiguous too, where the index is a whole number. *One such error is missing:* with an own `getindex(box::Any, index::Box)`, Julia finds the array
  `Box[Box(1)]` ambiguous, because it is a call `getindex(Box, Box(1))` there. Giulia makes the array.

## A name for a value that nobody reads

A name that has only the letter `_`, such as `_` and `__`, takes a value that no code can read, as in Julia:

```julia
function count_rows(tables::Vector{Table})
    count = 0
    for _ in tables
        count = count + 1
    end
    return count
end
make_rows(count::Int) = [Row() for _ in 1:count]
get_name(_, name) = name
```

- **It stands as the variable of a loop,** of a list from a rule and of a rule without brackets, as an argument of a method, of a closure and of a `do`, in [a value that is taken apart](#tuples), as `_, name = pair`, in `_ = value`, also behind a `let` or a `local`, and in `catch _`. An argument can have a type, a default value and `...`:
  `_::Int`, `_ = 2`, `_...`. As the last keyword, `_...` takes each other keyword and forgets it.
- **More than one such name can stand in one list,** as in `(_, _, name) -> name`. Each other name can stand there one time.
- **A read of such a name is an error,** also in a method that nobody calls. Julia has one exception, which the language does not have: `[_ for _ in items]` gives the items there.
- **`f(a, _ = 2, b = 3)`** is in the language, and an error in Julia, whose own method for `f(1, 2)` reads the `_`.
- **Each such name takes its own value,** so two of them in one method can have values of two types. `_ = open(file)` computes the value and drops it.
- **Not in the language yet:** `_::Int = value`, a keyword with the name `_`, and a field with this name. Julia permits them.

## The word `where` as a name

`where` starts the type parameters only behind a value, as in `area(box::T) where {T}`. At each other place it is a name, as in Julia: the name of a variable, of an argument, of a field, of a keyword or of a function.

```julia
struct Place
    where::Int
end

function move(place::Place, where::Int)
    return where + place.where
end
```

A new line ends the value before it, so `where = 3` in the next line is an assignment. In parentheses, `where` can start a line of a signature when a type parameter follows it. `in` and `isa` are operators at each place, and Julia takes them as names too.

## Closures and functions as values

| Construct | Form |
| --- | --- |
| a closure | `x -> value`, `(x, y::Int) -> value`, `() -> value`, `function (x)` … `end`, `x -> begin` … `end` |
| a closure as the first value of a call | `each(items) do item` … `end` |
| a function as a value | `width`, where no variable has this name. A function of the language with own methods is one too: `length` in `map(length, items)`, and `+` in `reduce(+, items)`. A `:` alone is the function `:`, as in `matrix[:, 1]` and `view(matrix, :, 1)`. Its type is `Colon`, `Colon()` gives it too, and `(:)(1, 3)` is `1:3`. `===`, `!==`, `isa` and `<:` are values too, as in `run(isa, value, Int)`, and so are [functions that take no own method](#a-function-of-the-language-as-a-value), such as `string` and `typeof`. |
| a call of a value | `action(x)` where `action` is a variable, `cell.compute(x)`, `make(1)(2)` |
| the type of a value | `value::Type` |
| a local function | `name(x) = value` or `function name(x)` … `end` inside a function, as a statement |

- **The value.** The value after `->` is the value of the closure. A block with lines of its own gives a value only with `return`, as a method does. A [`?` and `(a; b)`](#a-block-with-a-value) behind the `->` give their value.
- **What stands after `->`.** An assignment gives the value behind its `=`, as in `x -> cell.count = x` and `set_count!(cell, x) = (cell.count = x)`.
  An `if`, a loop, a `try` and a call of a function without a value, such as `push!(values, x)`, are statements. A closure with such a statement gives no value.
  So does `x -> show!(x)` when no method of `show!` gives a value.
- **The variables.** A name that the function around the closure gives a value is that variable. Each other name that the closure assigns is a variable of the
  closure. A closure reads only variables that have a value on each path to it, and it gives a value only to those that have one before it in the text.
- **The result type** is the type of all values that the closure gives, and `Any` when no exact type joins them. As in Julia, a closure can not write it:
  `function (x)::Int` is an error. `return value::Type` gives one value a type.
- **A closure and the function around it share a variable** that can get another value after the closure is made: behind the closure, in it, or in
  the next pass of a loop around both. Each of them sees the new value. A closure copies each other variable when it is made.
- **The closures of all passes of a loop share a variable of the function,** so each of them sees its last value. Julia gives another value in some forms, such as an argument that only the loop writes.
- **A variable that belongs to a pass of a loop** is a new one in each pass, and so is the variable of the loop. The closures of one pass share it.
- **A shared variable keeps the type of all its values**, also behind a test with `isa`, because each call can change it. Copy it into another
  variable and test this one: `found = box`, then `if found !== nothing`.
- **A closure can stand before the first value of a variable that it uses,** as in Julia. The closure reads the value that the variable has when it runs:

  ```julia
  function count_ticks(start!)
      stop_at = () -> timer.count >= 10    # `timer` has no value here
      timer = start!(stop_at)
      return timer
  end
  ```

  A closure that runs too early throws an `UndefVarError`, as in Julia, and the reason of a run that it ends names the variable: ``the program reads the variable `timer` before it has a value``. When the type of
  the value needs that of the closure, as here, the closure reads a value of the type `Any`. Write the type at the first value to give it another one: `timer::Timer = start!(stop_at)`.
  Two local functions can call each other in the same way.
- **A local function** is a closure with a name. It has one method, and its uses stand after it. When it calls itself, it needs a written result
  type, as each method does: `function walk(part::Part)::Int`.
- **An argument** is `name`, `name::Type` or `::Type`. Without a type it is `Any`. Only the variable of [a rule without brackets](#a-rule-without-brackets) has the type of the items.
- **A default value** stands after a named argument, as in `(text, place = Any) -> place`, and a call can leave this argument out. The value is computed at each call that does.
  It sees the variables around the closure and the arguments before it. It names no other argument, and no closure is in it.
- **An argument with `...`** is the last one before the `;`, as in `(first, rest...) -> length(rest)` and `join_all(title, texts::String...) = …`. The variable is a tuple with each other value of the call, and a call can give it no value. It follows
  the rules of [a method with `...`](#a-method-with-any-number-of-values-and-the-elements-of-a-list).
- **A keyword** stands behind a `;`, as in `(text; size = 1) -> size` and `draw(text; size::Int, options...) = …`. It has the rules of a keyword of a method, and its default value has the rules of the line above.
- **One closure has one printed form.** It is `x -> value` when the block is one short statement without a comment. A longer block is `do` when
  the closure is the first value of a call, and else it is `function (x)` … `end`. A local function is
  `name(x) = value` or `function name(x)` … `end` by the same rule. A comment behind the head of a local function stands behind the statement `name(x) = value`. In a value such as
  `(function name(x) … end;)`, it keeps the function in its lines. In [code for a macro](#macros), each function keeps the form of its text.

### A function of the language as a value

Each of these functions is a value, as in Julia. Only `string` takes [methods of a program](#the-print-of-a-value):

| Functions | The values of a call |
| --- | --- |
| `string`, `println`, `error` | each count |
| `repr`, `typeof`, `objectid`, `ismutable`, `isbits`, `throw` | 1 |
| `nameof`, `supertype`, `isabstracttype`, `isconcretetype`, `isstructtype`, `ismutabletype`, `isbitstype`, `subtypes`, `uniontypes`, `fieldnames`, `fieldcount` | 1 |
| `getfield`, `isdefined`, `hasfield`, `fieldtype` | 2 |
| `setfield!` | 3 |
| `time`, `time_ns`, `yield`, `current_task` | 0 |
| `promote_type` | 1 to 4 |

```julia
names = map(string, items)
sort!(items; by = string)
make_feed(; now = time) = Feed(now)
```

- **The call of such a value is the call of the function by its name,** with the same result and the same exceptions. A method such as `call(change, item) = change(item)` takes it, and so does a field `now::Function`.
- **Another count of values** is an error of the edit when the compiler knows the function, as in ``f = typeof`` and then `f(1, 2)`. Else the call throws a `MethodError`. For `typeof`, `throw`, `getfield`, `setfield!` and `isdefined`, Julia throws an `ArgumentError` there.
- **The call of such a value takes no keyword.** `string(number; base = 16)` needs the name of the function. Only `repr` takes its keyword there, as in `invokelatest(repr, value; context = :limit => true)`, when the
  program has the library. Another keyword then throws an `UndefKeywordError` for `context`, where Julia throws a `MethodError`.
- **A function that needs a value of an exact type is no value yet:** `schedule`, `sleep`, `errormonitor`, `rand`, `parse`, `tryparse`, `reinterpret`, `with`, `hasmethod`, `invoke`, and the functions for the memory of C. Write a closure, such as `task -> schedule(task)`
  or `text -> parse(Int, text)`.

**The types.** Each closure and each function has a type of its own below `Function`, and `Function` is below `Any`. A field, an argument or an
array takes any function with `Function`, `Vector{Function}` or `Union{Nothing, Function}`. A message names the type of a closure as
`closure 1 of make_adder(Int)`, and that of a function as `typeof(width)`. A program can write only [the second one](#a-function-that-selects-a-method). Two closures are the same for `===`
when they are one closure of the text with the same values of its variables and the same type parameters that its text uses, as in Julia. It does not matter which machine code of the method made them. So
`make(1) === make("a")` is `true` for `make(value::T) where {T}` that returns `other -> other + 1`, and `false` when it returns `() -> T[]`. A struct with a type parameter, such as `struct Held{F}` with the field `test::F`, takes the exact
type of a closure: `Held(value -> value < limit)` holds the variables of the closure in itself.

**A type that names a closure can be two types here and one in Julia.** Two machine codes of a method give its closures two types. `===` of two types knows that they are one, and these places do not:

- the selection of a method: `f(a::F, b::F) where {F}` does not take `make(1)` and `make("a")`;
- `value isa F`, `S <: T` and `typeof(a) <: typeof(b)` for two such types give `false`, and Julia gives `true`;
- `[make(1), make("a")]` is a `Vector{Function}`, and Julia gives an array of the type of the closure.

**A type that names a closure can also be one type here and two in Julia.** In Julia, the type of a closure names the type of the value in each variable. With `hold(value) = () -> value`, `typeof(hold(1)) === typeof(hold("a"))` is `false` in Julia and `true` here.
The same holds for each closure of a method without type parameters that has a variable of an open type, and `make(hold(1)) === make(hold("a"))` is `true` too
when `make(value::T) where {T}` returns `() -> T[]`.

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
| the value is no function, and no struct with a method of its call | `MethodError` |
| the function takes another number of values, or values of other types | `MethodError` |
| the function has a keyword without a default value, and the call does not give it | `UndefKeywordError` |
| the call gives a keyword that the function does not have | `MethodError` |
| the call gives a keyword a value of another type | `TypeError` |
| the program uses the result, and the function gave none | none: the run ends, and no `catch` takes it. In Julia the result is `nothing` or the value of the last statement |

**Not in the language yet:** as a value, `getindex`,
`setindex!` and each function of the language that takes no own method, such as `string`, for which it writes `item::Int -> string(item)`. A call of `+` as a value with three numbers ends the
run, and Julia adds them. A call of `===`, `!==`, `isa` or `<:` as a value with another count of values than two ends the run too, and Julia throws an exception.

## A type as a function

A type in a variable is a function, as in Julia. The run selects the constructor by the type and the values, as the call by the name does
([decision 335](../../design/architecture-decisions.md#335-a-type-that-only-the-run-knows-is-a-function)):

```julia
function make_item(type::Type{<:Item}, value)::Item
    return type(value)
end
make_item(Label, "a")                               # Label("a")
make_item(Size, 3.0)                                # Size(3)
map(Label, ("a", "b"))                              # (Label("a"), Label("b")), with the library

function wrap(kind, value)
    return kind{typeof(value)}(value)
end
wrap(Box, 1)                                        # Box{Int64}(1)
```

- **Each form of a call works:** `type(value)`, `type(; size = 3)`, `type(values...)`, and `T(value)` with a type parameter `T`. The result has the type `Any`, because a constructor can give each value. `type(value)::Item` makes it exact again.
- **The constructors and the exceptions are those of the call by the name:** an own constructor, the default one with its change of a value into the type of the field, the `MethodError` and the `InexactError`.
- **A type is no `Function`.** An argument `action::Function` refuses it, as in Julia, and an argument without a type takes it.
- **`kind{V}` is a type whose parts only the run knows.** Before the braces stands a variable, a type parameter or a type of the program. In them stand types, variables and other expressions, such as `typeof(value)`. It is a value, so
  `kind{V}(value)`, `value isa kind{V}` and `type = kind{V}` work. The braces can leave out the last types, as in `Grid{typeof(value)}(value)` for a `Grid{T,C}`, but not when the limit of a type that they leave out names one of
  those in them, as in `struct Row{S,T<:Vector{S}}`.
- **A tuple type, a union and a list type can have such parts too,** as in `Tuple{Int,keytype(items)}`, `Tuple{Vararg{typeof(value)}}`, `Union{Nothing,typeof(value)}` and `Vector{Tuple{Int,kind}}()`. The type is the same one as with the types in the text. `Matrix{…}`, `Array{…,1}` and
  `Type{…}` have only types of the text and type parameters in their braces.
- **`Box{T}(value; size = 1)` calls the type as a value** in a call whose `T` only the run knows. The run selects the same constructor as in Julia, and a call that none takes throws the same `MethodError`. The compiler does not know the result, so it has
  the type `Any`, and each read of a field of it is a read of [a value of an open type](#a-field-of-a-value-of-an-open-type). Write `Box{T}(value; size = 1)::Box{T}` to give it the type. In the code for the types of a call that the compiler knows, and
  without a keyword, the result has the type without this.
  Such a call with a keyword needs about 3,700 instructions, which is 5 times as many as the same call without one, because the run finds each keyword by its name. In a loop that runs very often, give the type a constructor that takes the value without a keyword. The written type behind the call changes only the reads
  of its result.
- **An abstract type in braces is a function too,** when the program has a constructor such as `Cover{T}(value) where {T}`. It can come from the text, as `Cover{Int}`, or from the run, as `supertype(typeof(sleeve))`.
- **`type[]` is an empty list with elements of the type,** as in `typeof(node)[]` and `Box{V}[]`. The list is a `Vector` for the compiler, and `push!` changes each new element into the type. For a `value::Any` before the brackets, a
  method of the library makes the list, `Base.getindex(kind::Type, values...)`.
- **`type[a, b]` is a list with these elements,** as in `typeof(node)[node, other]` and `kind[a, b]`. The same method of the library makes it: it takes the empty list and adds each value with `push!`, which changes the
  value into the type. A list with a type in the text, such as `Int[a, b]`, calls no method: the language computes it.
- **A program can not write a method of its own in this place,** such as `Base.getindex(kind::Type{Item}, values...)`, `Base.getindex(kind::Type, a, b)`, or the one of the library with another body. In Julia, `Item[a, b]` calls such a method, and here it would not. So the edit
  gives the error ``the method of `Base.getindex` needs an argument that takes only structs and abstract types of the program, …``.
- **Not in the language yet:** a list from a rule with a variable before the `[`, such as `kind[f(x) for x in items]` (``kind is a variable here``), or with a call there, such as `typeof(a)[f(x) for x in items]`
  (``only a type can stand before the `[` of a list from a rule``); a list with the elements of another one, such as `kind[values...]`; the call of a union and of a tuple type, such as `type((1, 2))` with `type = Tuple{Int,Int}`; `NamedTuple` and `Val` in the variable `kind` of `kind{V}`; a number or a `Bool` in the braces of `Tuple`, which only the run knows, as in `Tuple{Int,size}`; a part `Union{}` of a tuple type, for which Julia throws an `ErrorException`;
  a constructor of `kind{V}` with an argument such as `rest...`, when no text of the program names this type; and each constructor that the call by the
  name does not have, such as `Bool(2)`. The run stops there with a message.
- **`Symbol`, `Set`, `Dict` and other types of the library take more values in Julia,** such as `Symbol("a", 1)`, `Set("aba")`, `Dict(1 => 2, "a" => 4.5)`, `UnitRange(1, 2.5)` and `BoundsError([1])`. The run ends there too, and no `catch` takes the end.
  Two abstract types are such types only with their braces: `AbstractUnitRange{Int}(1:3)` and `OrdinalRange{Int,Int}(1:3)`, which give a range in Julia.
  This also holds for `Set(value)` and the other types by their names, when only the run knows the type of the value. `FEWER_NAMES` in `compiler/LanguageMethod.gl` has the names of these types.
- **What differs from Julia:** the run does not know which values these constructors take in Julia, so it also ends for `Set(nothing)`, where Julia throws a `MethodError`. And it knows these types only by their names, so an own type of the program
  with one of the names ends the run where Julia throws. This happens only for a call that no constructor takes, so no call gives another value. Each other type of the program throws the
  `MethodError`.

## A struct that is a function

A struct with a method of its call is a function, as in Julia. So a program can give a function a name, compare it and print it
([decision 168](../../design/architecture-decisions.md#168-the-call-of-a-struct-is-a-call-of-a-function-of-the-language-with-the-struct-as-its-first-value)):

```julia
struct AtLeast
    bound::Int
end
function (limit::AtLeast)(value::Int)
    return value >= limit.bound
end
function count_large(sizes::Vector{Int})
    return count_values(AtLeast(3), sizes)
end
```

- **The name before the type is the value itself.** It is an argument that stands before the others. `(::AtLeast)(value)` has no name for it.
- **The type is one struct or one abstract type of the program,** also with braces. `(shape::Shape)(factor)` holds for each struct below `Shape`. `Any`, `Function`, `Vector{Int}`
  and a union are refused.
- **A method for one type with braces** also takes a value whose type only the run made. With `(wrap::Wrap{Float64})(size::Int)`, the call `make_wrap(2.5)(3)` runs this method, also when `make_wrap(value::Any)` only
  gives `Wrap(value)`. `make_wrap('a')(3)` throws a `MethodError`, as in Julia.
- **The rest is a method as each other one:** default values, keywords, conditions, `declares`, `@noinline`, the selection of the method with the fewest types, and an error for two methods without a winner.
- **`struct AtLeast <: Function`** is allowed. Only such a struct fits an argument `test::Function`. Each struct with a method of its call fits an argument without a type.
- **The result.** When the compiler knows that the value is a struct, or a value of an abstract type of the program, the result has the type of the methods, and the check refuses a call that no method can take. A
  value that can also be a closure or a function with a name, such as one of the type `Any` or `Function`, gives a result of the type `Any`.
- **A tuple type selects such a method too,** as in `function (reader::Reader)(pair::Tuple{Int,Any})`. The run then compares [the types in the tuple](#tuples).
- **A command names the method as Julia does:** `show "(::AtLeast)(Int)"`. The method stands beside its struct, and a new name of the struct is the new name in the method.

## Tuples

A tuple is a list of values that can not change, and each part has its own type. Most often, the text says how many parts a tuple has.
[Tuples of each length](#tuples-of-each-length) has the types of the others
([part 6 of the plan of the values](../../../plan/pending/the-language-gets-the-values-of-julia.md#part-6-tuples-and-named-tuples)).

| Construct | Form |
| --- | --- |
| a tuple | `(a, b)`, `(a,)` with one part, `()` with none. After `return` and `=`, the parentheses can go: `return a, b` and `pair = a, b`. |
| the type of a tuple | `Tuple{Int,String}`, `Tuple{}`, and `NTuple{4,Int}` with a written number from 0 to 100, which is `Tuple{Int,Int,Int,Int}` |
| a tuple from a collection | `NTuple{4,UInt8}(values)` takes the first 4 values and converts each one, with the group `library/function.gl` of the library. A tuple must have 4 parts. |
| a value that is taken apart | `a, b = value` with a tuple, an array or [a pair](#pairs), `(a, b) = value`, `i, (a, b) = value`, `a, b::Int = value`, `x[1], point.y = value`, and `a, = value` with the `=` in the line of the comma. A name of `_` only takes a part that nobody uses. |
| a loop that takes each element apart | `for (a, b) in pairs`, `for (index, (name, value)) in enumerate(items)`, and so in a list from a rule and in a rule without brackets |
| an argument of a closure that is taken apart | `((a, b),) -> a + b`, `((a, _)::Tuple{Int,Any}, c) -> a + c`, `((i, (a, b)),) -> a + i`, `do (a, b), c` … `end` |
| an argument of a method that is taken apart | `add((a, b)) = a + b`, `get_place((_, place)::Tuple{Nothing,Any}) = place`, `add((a, (b, c)) = (1, (2, 3)), d = 4) = a + b + c + d`, and so in a constructor and in the call of a struct |
| a part | `pair[2]`, `pair[place]`, `length(pair)`, and `for part in (1, "a")` |
| a comparison | `==`, `!=`, `===`, `!==`, `value isa Tuple{Int,Any}`, `typeof(pair)`, `objectid(pair)` |

- **`Tuple{Int,Any}` accepts `(1, "a")`,** because each part fits, as in Julia. So `Tuple{Int,String}` is below `Tuple{Int,Any}`, and two types with different counts never fit.
- **A written index names the part,** so `pair[2]` has the type of this part, and `pair[3]` of a pair is an error of the edit. `pair[place]` has the type that all parts have, or `Any`. So has the
  variable of a loop over a tuple.
- **`a, b = value` takes a tuple or an array.** The parts that are too many are lost, as in Julia. A tuple with too few parts is an error of the edit, and an array with too few elements throws a
  `BoundsError`. A value of an open type can also be a tuple with names, a text or a number, which gives its parts, its characters or itself, as in Julia. A loop over a value of an open type
  takes the same values. A struct with an own [`iterate`](#a-loop-over-a-value-of-the-program-iterate) gives the elements of this method. Each other value, such as `nothing`, a symbol, a type or a struct without an `iterate`, throws a `MethodError`, as in Julia.
- **A name can have a written type,** as in `name, count::Int = parts`, also behind a `local` and in the head of a `let`. The variable then has this type for all its values, by the rules of
  [`count::Int = value`](#the-type-of-a-variable). Each place of such a tuple needs a name. Give a field, an element and a tuple in the tuple their values in a statement of their own.
- **The order of `a, b = value` is that of Julia.** With the values in the text, as in `x[i], i = 2, 9`, the code computes all values and then writes each place from left to right. With another
  value, each variable gets its part when the code reads it, and the fields and the elements get theirs after the last part.
- **`==` compares the parts** by the rules of `==` for their types, and two tuples with different counts are not equal. So a part that is an array is compared element by element, and a method of
  `==` of the program decides about a part that is a struct. `===` compares the parts by the rules of `===`.
- **A part can not change.** `pair[1] = 5` is an error of the edit.
- **In the place of a value of an open type,** a tuple keeps the types of its parts. `value isa Tuple{Int,String}` tests them, and then `value` is a tuple with these types.
- **The type of a tuple is the one of its value,** as in Julia, also when only the run knows the types of the parts
  ([decision 283](../../design/architecture-decisions.md#283-the-run-process-gives-the-exact-type-of-a-tuple-when-the-code-asks-for-it)):

  ```julia
  struct Box{T}
      value::T
  end
  make_box(value::T) where {T} = Box{T}(value)
  function show_types(part::Any)
      pair = (1, part)
      println(typeof(pair))
      println(typeof(make_box(pair)))
  end
  ```

  `show_types("a")` prints `Tuple{Int64, String}` and `Box{Tuple{Int64, String}}`. The compiler knows only `Tuple{Int,Any}` for `pair`. This rule also holds for a tuple with names, for [a tuple of each length](#tuples-of-each-length), and for an operator:
  `typeof((part, 1) => 2)` is `Pair{Tuple{String, Int64}, Int64}`.
- **Three types of a tuple end the run,** and no `catch` takes this end: the type of a tuple with a `Val` whose value only the run knows; in `giulia run` and in an instance, a type that no text of the program names; and the type of a
  tuple in a tuple, when the body of a method such as `first_type(pair::Tuple{T,Int}) where {T}` uses `T`, as for `first_type(((1, 2), 3))` with values of open types.
- **`((a, b)) -> a` has two arguments,** as in Julia, and `((a, b),) -> a` has one. `function ((a, b))` … `end` has one, as in Julia too.
- **One printed form.** The printer writes `a, b = b, a` and `a, b = f()` without parentheses, and each other tuple with them, such as `return (a, b)`. One place alone has parentheses: `(a,) = f()`.
- **A tuple in a tuple of names** is taken apart last, as in Julia: for `pair = ((1, 2), 3)`, `(a, b), a = pair` gives `a` the value 1. When the values stand in the text, as in `(a, b), a = (1, 2), 3`, each name gets its value from left to right, and `a` is 3.
- **Not in the language yet:** `...` on the left side of `=`, a field or an element beside a tuple of names, as in `i, (a, x.b) = value`, and `...` behind an argument that is taken apart.
- **A method that takes an argument apart** has the type of the whole argument in its slot: `add(Any)` for `add((a, b))`, and `add(Tuple{Int,Int})` for `add((a, b)::Tuple{Int,Int})`. So `[1, 2]` and `1 => 2` fit the first one, and a value with too few parts throws a `BoundsError` in the
  body, as in Julia. A default value does not see the names in the parentheses, as in Julia. A condition such as `requires(a > 0)` can not use them yet: give the argument a name there.
- **A call selects by the types in a tuple that only the run knows** ([decision 323](../../design/architecture-decisions.md#323-a-call-selects-by-the-types-in-a-tuple-that-only-the-run-knows)). For `(1, 2)`, `use(value)` with `value::Any` runs `use(pair::Tuple{Int,Int})`, and `use((value, 1))` does so too when `value` is
  an `Int`. The run compares the types of the parts at each such call, because no row of a table keeps them. It does this only when these types can decide which method wins: a method has a tuple type at this place, or a type parameter that
  another value decides too, as in `same(first::T, second::T) where {T}`. Two methods without a winner, such as `use(::Tuple{Int,Any})` and `use(::Tuple{Any,Int})` for `(1, 2)`, throw the `MethodError` of Julia.
- **`grid[(value, 1)]` and `grid[1] = (value, 1)` select so too,** with an own `getindex` or `setindex!`. Only `hasmethod` and `invoke` with `typeof(pair)` take no such tuple yet: for `pair = (value, 1)`, the edit refuses them. They take
  an argument `pair::Any`, whose value can be the same tuple.
- **The values of an `invoke` give the type parameters of its method,** and the written types select this method, as in Julia ([decision 145](../../design/architecture-decisions.md#145-invoke-calls-the-method-that-the-written-types-select)).
  With `describe(value::T) where {T}`, `invoke(describe, Tuple{Any}, (value, 2))` runs it with `T` as `Tuple{Int,Int}` when `value` is an `Int`, also when only the run knows this.
- **A keyword and a written type of an `invoke` take a tuple.** `add(1; pair = value)` with `pair::Tuple{Int,Int}`, and `invoke(use, Tuple{Tuple{Int,Int}}, value)`, test the count and each part when the
  program runs, and throw a `TypeError` for another value. A type parameter of the method gets the written type when this one is exact, as `Tuple{Int,Int}`.
- **A loop over `()` runs zero times.** The compiler knows this from the type, so the body gets no check and no code, as each other [code that never runs](#the-types).
- **Two small differences from Julia.** `a, b = "xy"` is refused, and Julia gives the two characters. `Tuple{Union{Int,Nothing}}` is not below
  `Union{Tuple{Int},Tuple{Nothing}}`.
- **A program can throw a tuple.** A run that `throw((1, "a"))` ends has the exception `Tuple{Int64, String}` in the answer, and `throw((width = 1,))` gives `@NamedTuple{width::Int64}`.

### Tuples of each length

Only the run knows how many parts some tuples have. A path that grows by one step at each level is one of them
([decision 194](../../design/architecture-decisions.md#194-a-tuple-of-each-length-has-an-open-type-and-the-form-of-a-tuple-in-an-open-place)):

```julia
struct Path
    steps::Tuple{Vararg{String}}
end
function add_step(path::Path, step::String)
    return Path((path.steps..., step))
end
```

| Construct | Form |
| --- | --- |
| the type of each tuple without names | `Tuple` |
| the type of a tuple whose parts all have one type | `Tuple{Vararg{Int}}`, and `NTuple{N,Int}` with `where {N}`, where [`N` is the count of the parts](#a-number-as-a-part-of-a-type) |
| the type of a tuple with some first parts | `Tuple{Int,Vararg{String}}`, and `Tuple{Int,Vararg}` when each type can follow |
| a tuple with the elements of a list | `(steps..., step)`, `(1, steps..., names...)`, and `(steps...,)`, which needs its `,`. `Tuple(steps)` is `(steps...,)`, and `Tuple(f(x) for x in steps)` takes a [rule](#a-rule-without-brackets) |
| a read | `steps[2]`, `steps[place]`, `steps[end]`, `length(steps)`, `for step in steps`, `first, second = steps` |
| a comparison | `==`, `!=`, `===`, `!==`, `value isa Tuple`, `value isa Tuple{Vararg{Int}}`, `objectid(steps)` |

- **These types are open types.** `Tuple{Int,Int}` is below `Tuple{Vararg{Int}}`, and each tuple type is below `Tuple`. A tuple with names is not below `Tuple`, as in Julia.
- **One type has one text.** `Tuple{Vararg{Any}}` is `Tuple`, and `Tuple{Vararg{Int,2}}` is `Tuple{Int,Int}`.
- **A list in a tuple is each value that a `for` loop takes** ([decision 311](../../design/architecture-decisions.md#311--takes-each-value-that-a-for-loop-takes)): a tuple, a tuple with names, a pair, an array, a text, a character or a number, and each value with an [`iterate`](#a-loop-over-a-value-of-the-program-iterate), such as a rule, a `Set`,
  a `Dict`, `take(items, 2)` and an own struct. A pair gives its two values, a text gives its characters, and a character or a number is one element, as in Julia. The code computes all values from left to right, and then it reads the lists. So `(items..., push!(items, 2))` has the new element, as in Julia.
- **The elements that an `iterate` gives have the type `Any` for the compiler,** and each element has its exact type in the run. They come in the order of the loop, also those of a `Set` and of a `Dict`. A value without an end, such as `countfrom()`, takes memory until a limit of the run stops it.
- **When the text gives the count of each list,** the result is a tuple with a known number of parts. So `(pair..., 'c')` with `pair::Tuple{Int,String}` or `pair::Pair{Int,String}` has the type `Tuple{Int,String,Char}`.
- **Else the parts from the first such list on have one type together:** the type that is above all others, or `Any`. `(steps..., walk)` with `steps::Tuple{Vararg{Step}}` and a struct `Walk <: Step` has the
  type `Tuple{Vararg{Step}}`. With a `String` in the place of `walk`, the type is `Tuple`.
- **`steps[2]` has the type of this part** when the type says it, as the `Int` of `Tuple{Int,Vararg{String}}[1]`. `steps[place]` and the variable of a loop have the type that all parts have, or `Any`.
- **An index outside of the tuple** throws a `BoundsError` with the tuple and the number, and so does `first, second = steps` with too few parts.
- **A variable can get tuples with different counts.** `()` and then `(steps..., 1)` give it the type `Tuple{Vararg{Int}}`, because all parts have one type. `(1, name)` and `(name,)` give it the type `Tuple{Any,Vararg{String}}`, as `typejoin` of Julia does.
- **A field, an element and a result with such a type take each tuple that fits,** and change no part. For `(1, 2.0)` in a field of the type `Tuple{Vararg{Int}}`, which Julia changes into `(1, 2)`, the run ends, and no
  `catch` takes this end.
- **A method can have the type `Tuple`,** as `pick(steps::Tuple)`, beside `pick(options::NamedTuple)` and `pick(value)`.
- **`==` of two such tuples** needs one exact type for all parts, as in `Tuple{Vararg{Int}}`. It is an operation with values of open types, so an own `==` that calls it needs a written result type. `===` takes each tuple.
- **`typeof(steps)`** gives the exact type, as `Tuple{Int64, Int64}` for `(1, 2)`, and so does a type parameter whose value is the type of such a tuple.
- **Not in the language yet:** a call that selects its method by the types in such a tuple. `(name..., 1)` with a struct `name` that has no `iterate` is an error of the edit, where Julia throws a `MethodError`.
- **A type parameter can be the written type `Tuple` or `NamedTuple`,** as in `Cell{NamedTuple}(options)`. In a method of `Cell{T}`, `new{T}(value)`, `value isa T` and `value::T` then hold for each such tuple, also when only the run knows
  the names of its parts. `convert` of Julia makes a tuple with names from `()`, `((:left, 1),)` or `(:left => 1,)`. Such a value in a place of the type `NamedTuple` ends the run
  here. Another tuple, such as `(1, 2)`, throws a `MethodError`, and Julia throws a `BoundsError` or a `TypeError`.

### Pairs

`a => b` is a `Pair` of the library, a struct with the fields `first` and `second` ([library.md](../library/library.md#pairs)). The language only knows how to take it apart:

```julia
function sum_values(prices::Vector{Pair{String,Int}})::Int
    total = 0
    for (name, price) in prices
        total = total + price
    end
    name, price = "all" => total
    return price
end
```

- **`a, b = pair` and `for (a, b) in pairs`** give the two values with their types. This also works when only the run knows that a value is a pair, or which types it has.
- **As in Julia, the condition of an `if` or a `while` and the values of a `for` hold no pair without parentheses:** `for part in (1 => 2)`.
- **`for part in pair` over one pair** calls the method of `iterate` that the library has for a pair. Without it, the loop works only when the run alone knows that the value is a pair.
- **A struct of a program with the name `Pair` and two type parameters** has the same rules, because the language looks at the name and the form of the struct. So a new name of the struct repeats the tests that took
  such a value apart, also when only the run knew that it was a pair.
- **An array of pairs** has one type for all its pairs, as [each other array](#an-array-without-a-written-type): `["a" => 1, "b" => 2]` is a `Vector{Pair{String,Int}}`, and `[:a => 1, :b => "x"]` a `Vector{Pair{Symbol,Any}}`. A pair changes its type in a place
  with another one, as in `Pair{String,Any}["a" => 1]`.

## Tuples with names

The parts of a tuple can have names. The type has the names and the types of the parts, in their order
([decision 164](../../design/architecture-decisions.md#164-a-tuple-with-names-has-the-type-of-julia)).

| Construct | Form |
| --- | --- |
| a tuple with names | `(width = 3, height = 4)`, `(width = 3,)` with one part, `(;)` with none |
| a part from the variable or the field with its name | `(; width, height = 4, point.x)`, which is `(width = width, height = 4, x = point.x)` |
| names that only the run knows | `NamedTuple{(name,)}((value,))` with a symbol in the variable `name`, and `NamedTuple{names}(values)`. `NamedTuple()` is `(;)` |
| the parts of two tuples | `(; size..., options...)`, and `merge(size, options)` of the library |
| the type | `@NamedTuple{width::Int, height::Int}`, `@NamedTuple{value}` with a part of the type `Any`, `@NamedTuple{}` |
| a part | `size.width`, and by its place as a tuple without names: `size[2]` with an `Int` as in Julia, `size[end]`, `length(size)`, `a, b = size`, `for part in size` |
| a part with a name that is a value | `size[name]` and `getfield(size, name)`, where `name` is a symbol. `size[:width]` is `size.width` |
| whether there is a part | `haskey(size, name)` of the library, and `isdefined(size, name)` |
| a part, or another value when there is none | `get(size, name, default)` and `get(make, size, name)` of the library |
| a function for each part | `map(f, size)`, a tuple with the same names |
| a comparison | `==`, `!=`, `===`, `!==`, `value isa @NamedTuple{width::Int}`, `typeof(size)`, `objectid(size)` |

- **The names are a part of the type.** `(width = 3, height = 4)` and `(height = 4, width = 3)` have two types and are not equal, and none of them is equal to `(3, 4)`.
- **The type does not grow with its parts,** as in Julia: `@NamedTuple{a::Int}` is not below `@NamedTuple{a::Any}`, although `Tuple{Int}` is below `Tuple{Any}`. So `(a = 1,) isa @NamedTuple{a}` is false.
  A method selects by the same rule, in the text and in the run: `f(size::@NamedTuple{a::Any, b::T}) where {T}` does not take `(a = 1, b = 2)`.
- **A field, an element, a result with a written type and `push!` convert the value,** as in Julia. `(a = 1,)` in a field of the type `@NamedTuple{a}` is a value of this type, so `typeof` gives
  `@NamedTuple{a}` for it, and it is not `===` to `(a = 1,)`. An argument of a method converts nothing.
- **Two values with other types in one variable:** with the same names, each part has the type that both parts have, as in `size = (a = 1,)` and then `size = (a = nothing,)`. Else the variable has the type
  `NamedTuple`.
- **In the place of a value of an open type,** a tuple with names keeps its type. `value isa @NamedTuple{width::Int}` tests the names and each type, and then `value` is a tuple with these types.
  `value isa NamedTuple` says that it has names, and a method, a field and an array can have this type.
- **With `options::NamedTuple`, the run finds the part by its name:** `options.width` and `getfield(options, name)` give a value of the type `Any`. `getfield(size, name)` of a tuple whose type the
  compiler knows has the type that all parts have, or `Any`. With a symbol in the text, `getfield(size, :width)` is `size.width`.
- **`map(f, size)` calls the function for each part from left to right,** and each new part has the type of its result, as in Julia. The compiler writes the new tuple when it knows the names: from the text, or from the
  result type of a function. With `size::NamedTuple`, the run makes it, and the result has the type `NamedTuple`. The types of the parts can be open. A method of `map` that takes only tuples with names, such as `map(change, size::NamedTuple)`, goes before this rule, and
  a method that also takes other values, such as `map(change, items)`, does not. With a closure, as in `map(part -> part + 1, size)`, the compiler knows
  only the names of the new parts: `map(part -> part + 1, size).width` has the type `Any`, and `typeof` in the run gives the type of its value. With a function that has a name, it knows the type of each part.
  An argument without a type and the parameter of a closure are open. `map(f, size)` of such a variable calls the same method when its value has names. An error in the call of the function, such as a closure that takes
  two values, is an error of the call of `map`.
- **A name that no part has** is an error of the edit when the compiler knows the type of the tuple and the name. Else it throws a `FieldError`, as in Julia, whose field `type` is the exact type of the tuple. In `giulia run` and in an
  instance, it ends the run, and no `catch` takes this end.
- **`NamedTuple{names}(values)` has the type `NamedTuple`,** also when the text has the names. So the compiler gives `options.width` of it the type `Any`. `names` is a tuple of symbols. `values` is a list as for `(values...,)`,
  such as a tuple or an array, or it is a tuple with names, which gives its parts with these names. Two equal names and another count of values throw the `ErrorException` of Julia. A name that is no symbol throws a
  `TypeError`, whose field `func` is `typeassert` and not `NamedTuple`. A name with a `,` ends the run, and so does a value with an own `iterate`, for which Julia also needs a `length`.
- **`(; b = 1, a = 2)` prints as `(b = 1, a = 2)`,** and `(; b, a)` keeps its form. The type prints as `@NamedTuple{width::Int,height::Int}`.
- **Not in the language yet:** `(; name => value)`, `(; width, height) = size`, `size[(:width, :height)]`, `NamedTuple(values)`, `NamedTuple{(:width,),Tuple{Int}}`, and a part of a written type
  with the type `NamedTuple` or with a tuple type which is not exact, such as `Tuple{Int,Any}`. In an `invoke` and a `hasmethod`, `typeof(options)` with `options::NamedTuple` selects as a call with this value does.

## A method with any number of values, and the elements of a list

```julia
function count_cells(title::String, cells::Cell...; width::Int = 80)
    return length(cells) * width
end
function show_row(title::String, row::Vector{Cell})
    return count_cells(title, row...; width = 40)
end
```

| Construct | Form |
| --- | --- |
| a method that takes each number of values | `cells::Cell...` or `cells...` as the last argument before the `;`. In the body, `cells` is a tuple. |
| the same method with a name for the count | `cells::Vararg{Cell,N}` with `where {N}`. In the body, `N` is the count of the values. `cells::Vararg{Cell}` is `cells::Cell...`. No other type and no condition can name `N` yet. |
| the same with a type parameter | `items::T...` with `where {T}`: all values have one type |
| an array with the elements of a list | `[title, row...]` or `Cell[cell, row...]`, with a list at each place |
| a call with the elements of a list | `count_cells(title, row...)`, `f(first..., 1, second...; width = 40)`, with a list at each place before the `;`. `+(pair...)` and `(+)(pair...)` are the same call, and `show` writes the second one. `===`, `!==`, `isa` and `<:` take no list. |

- **The method and its errors have the slot `count_cells(String, Vararg{Cell})`,** as Julia lowers the text.
- **Of two methods that fit, the one wins that wins in Julia,** as `f(a::Int, b::Int)` before `f(a::Int, b...)`, and `f(::Box...)` before `f(::Any)`. Julia compares the types from the
  first place on. When both methods have a part that repeats, a type that is a member of a union there does not win against the union. So `f(::Union{Int,String}...)` wins against `f(::Any, ::String...)` for `f("a")`. Against a method with
  `Any` at each place, `f(::Vector{T}...) where {T}` and `f(::T, ::T...) where {T}` win, and `f(::T...) where {T}` loses. In a method where no part repeats, a type parameter without a limit that stands in
  one argument counts as `Any`, so `f(::Int, ::Int...)` wins against `f(::A, ::B) where {A, B}`. A type that names a type parameter counts like each other type, when no other argument names
  this type parameter: `f(::Vector{T}, ::Any...) where {T<:Item}` wins against `f(::Vector{T}) where {T}`. A type below a union decides nothing, also when the union is the limit of a type
  parameter, so `f(::Int...)` and `f(::T) where {T<:Union{Int,String}}` have no winner for `f(1)`. The type in the braces of a constructor is the place before the first value, so
  `Table{K,V}(::Pair...) where {K,V}` wins against `Table{K,V}(::Any) where {K,V}`. When Julia needs another rule for a type parameter or for a union to find its winner, the call is an error that names both
  methods.
- **A union wins against a type that is above one of its members,** as in Julia, when the types at the other places do not say the opposite. So `f(::List, ::Union{Nothing,List})` wins against `f(::Doc, ::Doc)` and against `f(::Doc...)`
  for two lists, with `List <: Doc`. Each of the two types can name a type parameter that no other argument names: `f(::Union{Row,Nothing})` wins against `f(::AbstractVector{T}) where {T}` for a `Row <: AbstractVector{Int}`,
  and `f(::Union{Chain{T},Row}) where {T}` wins against `f(::AbstractVector)`. A member below another member does not count: with `Box{T} <: Holder{T}`, the union `Union{Box{Int},Holder{Int}}` is `Holder{Int}`, so
  `f(::Union{Box{Int},Holder{Int}})` does not win against `f(::Box)`. Julia takes `f(::Box)` for a `Box{Int}`, because the name `Box` is below `Holder`, and here the call is an error that names both methods. A member with the name of the other type counts by what stands in its braces, so `f(::Union{AbstractVector,Nothing})` wins against
  `f(::AbstractArray{String})`, because the number of its dimensions is known.
- **A method wins when its type at each place is the same as the other one or below it,** as in Julia, also when a type parameter of the other method names the types of two arguments. So
  `f(::Box{String,V}, ::AbstractString) where {V}` wins against `f(::Box{K,V}, ::K) where {K,V}` for `f(box, "a")`.
- **A method wins only when it wins against each other method that fits,** as in Julia. Three methods with a part that repeats can have no winner although one of them loses against none.
- **A list is what `(items...,)` takes:** each value that a `for` loop takes, such as a tuple, an array, a text, a [rule](#a-rule-without-brackets) or a value with an own [`iterate`](#a-loop-over-a-value-of-the-program-iterate). All values come from left to right, and then the code reads the lists.
- **When the compiler knows the count of each list,** the call is the call with the values, with the same errors. Else the call selects its method when the program runs, and a call that no method takes throws a `MethodError`.
  A function that the program does not have is an error of the edit in both cases.
- **`push!(list, values...)` adds each value, one after the other,** as in Julia. An own method such as `Base.push!(book::Book, pages...)` takes the whole list. When its body calls `push!` for a value of an open type, it
  needs a written result type, because this call can select the method again. The call gives no value, unless an own method surely takes the list. A list without a value changes no array, and
  for another first value it throws a `MethodError`. A `Vector{Int}` gets no value when one of them is no `Int`. When only the run knows the type of the array, it gets the values before the wrong one. Of a list that no method takes whole, Julia gives
  the first two values to one `push!`. So a list of three values or more ends the run when its first value has an own `push!` for two values, or one whose types do not take each value.
- **`|(flags...)` puts the operator between the values from left to right,** as in Julia, so three flags give `(a | b) | c`. The operators `+`, `*`, `|`, `&` and `xor` can stand there, with `(&)(flags...)` for `&` as in Julia, and each step selects its method for two values. A list of
  one number gives this number, and `*` takes one text too. A list without a value throws a `MethodError`. One value of another type, such as an array, ends the run.
- **`string(values...)`, `error("no row ", texts...)`, `print(io, values...)` and `println(io, values...)` write each value,** one after the other. The first value of `print(values...)` can be the
  output, as in Julia.
- **A function with `...` can be a value,** and each call of the value can have another number of values. [A closure and a local function](#closures-and-functions-as-values) can have an argument with `...` too.
- **An array with a list takes each element as an array without one does.** `Cell[cell, row...]` changes each value into a `Cell`, or throws the `MethodError` of Julia. Without a written type, the elements give the type: `[1, row...]` is a
  `Vector{Int}` for a `row::Vector{Int}`. When a list can be empty and no other element is there, the array has the open type `Vector`, because `[row...]` is `Any[]` for an empty list, as in Julia. A run that meets elements of two
  types, which are not both numbers, ends with a message, because the common type of Julia is not in the language.
- **Not in the language yet:** `items[places...]`, `new(items...)`, `items::Cell... = ()`, and `Vararg{Cell,3}`. A list whose count only the run knows can not go to a function of the language, except to `iterate`, `push!`, the five operators and the four functions above. A function or a type in a
  variable takes such a list with each count of values, as in `action(items...)`. The list can go to a method
  with `where` when the braces of the call give each type parameter, as in `Shelf{Int}(items...)`. It can not go to another method with `where`, or to one with an argument `::Type{Int}`. `f(a::T, b::T, items::Vector{T}...)` is refused, because a call without `items` has no `Vector{T}`.

## Keywords from a value

```julia
function draw(text::String; size::Int = 12, color::String = "black")
    return string(text, " ", size, " ", color)
end
function draw_title(text::String; size::Int = 20, options...)
    return draw(text; size, options...)
end
function show_titles(styles::NamedTuple)
    return draw_title("a"; styles..., color = "red")
end
```

| Construct | Form |
| --- | --- |
| a call with keywords from a value | `draw(text; options...)`, with other keywords and lists before and behind it. The value is a tuple with names, or a list of pairs such as `(name => 1 for name in names)...`. |
| a method that takes each other keyword | `options...` as the last keyword. In the body it stands for the keywords that have no name in the method. |
| a tuple with names from lists | `(; width = 3, options...)` |

- **A name keeps its first place, and the last value with it wins,** as in Julia. So in `draw(text; options..., size = 3)`, the call has the size 3. A name that the text writes two times is an error.
- **When the compiler knows the names,** as for the type `@NamedTuple{size::Int}`, the call is the call with these keywords, with the same errors.
- **For a value of the type `NamedTuple`,** the method takes each keyword out of the list when the program runs. A keyword that the method does not have throws a `MethodError`, a value that does not fit throws a `TypeError`, and a
  keyword without a value and without a default value throws an `UndefKeywordError`. An empty list is a call without keywords, which can select a method that has none, also through a
  default value: `pick(text; options...)` with `pick(text::String, size::Real = 5; scale::Int = 1)` is then `pick(text, 5)`, where a method `pick(::String, ::Int)` wins.
- **For a list of values whose count only the run knows,** as in `draw(items...; size = 3)`, the methods of the counts can have other keywords. The call is an error only when each method that can fit throws for its keywords. Else the
  run throws when the method that fits does not have the keyword, or when it needs one that the call does not give: with the methods `draw(; size)`
  and `draw(items::Cell...)`, the call `draw(cells...)` throws only for an empty list.
- **In the body, `options` is a `Base.Pairs`,** as in Julia: `options[:size]` and `get(options, :size, 12)` give the value of a name, and a loop goes through pairs of a name and a value. `(; options...)` gives the tuple with names.
  The variable keeps its value, so `options = 1` is an error. `options...` behind a `;` and `length(options)` are the quick uses, because they read the keywords and make no `Base.Pairs`.
- **A list of pairs behind the `;`** gives the keywords, as `merge(NamedTuple(), items)` of Julia does: an array, a tuple, a `Dict`, a [rule](#a-rule-without-brackets) or another value with an `iterate`, whose elements are pairs or tuples of a symbol and a value.
  The last value of a name wins, at the place of the first one. A name that is no symbol throws a `TypeError`. Only the run knows these names, so the keywords and the parts of `(; items...)` have the type `Any`.
- **Not in the language yet:** `name => value` behind the `;`, and a list of keywords in a call of a function of the language.

## Constants

A constant is a name for a value that never changes. A program computes it with the same functions as each other value:

```julia
const LIMIT = 20
const WHITE = make_color(255, 255, 255)
const NAMES::Vector{String} = String[]
const DOUBLE = x -> 2 * x

function is_white(color::Color)
    return color === WHITE || DOUBLE(color.red) > 2 * LIMIT
end
```

- **When:** a program computes the value at the first use, one time in each process. A constant that no code uses costs nothing. So the order of the definitions has no meaning, and a program has no work
  at its start. A literal, such as `20`, `"a"` or `:dark`, needs no computation: it stands in the code of each use.
- **The type** is the type of the value, or the written one. A constant with a written type is computed also when its value is a literal, and a number becomes a value of
  the written type, as in a method with a written result type.
- **Nothing can write into the value,** also not through a variable, a field or an argument that holds it. A write of the language that names the constant, such as `push!(NAMES, "a")`, is an error of the edit. Each other write, such as one in a method that the program calls, ends the run, and
  the reason names the constant: ``the run changed the value of the constant `NAMES` ``. No `catch` takes it. Stock Julia changes the value there.
  `copy(NAMES)` gives an array that a program can change.
- **The computation has no effect outside of the program and gives the same result each time,** because nothing says when it runs. When the compiler finds that it does not, this is an error of the edit
  with its cause. When the compiler can not say it, the constant counts as a method with `declares(same_result)`, and a run at the safety level 2 checks it.
- **A constant can use other constants.** A circle is an error that names each constant of it. Behind a call that selects its method in the run, the compiler does not see the circle, and the run ends with
  ``the value of the constant `FIRST` needs the constant itself``.
- **An exception** of the computation goes to the code that uses the constant. The constant has no value then, and the next use computes it again.
- **A constant with a closure** can be called, as `DOUBLE(4)`. A function can not be the value: `const RUN = walk` is refused, because `RUN` is then a second name for a definition.
- **An edit** of a function that the computation calls runs only the tests again that read the constant. The code of the readers stays as it is while the type of the constant stays.
  [An instance](../runtime/instance.md#an-update) and a program that runs compute the value again at its next use.
- **Another name:** `const TITLES = NAMES` is a second name for the same value.
- **A constant can name something of the outside,** as `ENV` and `stdin` of [the library](../library/library.md#the-standard-streams) do. It is no state of the program: the process of the system keeps the environment and the open files,
  and the struct only names them. So a test that uses `ENV` needs `declares(outside_effect)`: it runs in a copy of its process, its result can be old, and a change of `ENV` reaches no other test. A file that a test reads needs no such statement,
  because [the server records what the test read](../library/library.md#the-files-of-the-machine-in-a-test), and it does not record the environment.

The reasons are in [decision 266](../../design/architecture-decisions.md#266-a-program-computes-the-value-of-a-constant-at-its-first-use-and-nothing-can-change-it).
The value has its own memory, which the processor protects ([memory.md](../runtime/memory.md#the-values-of-the-constants)). So these writes are found at each safety level, and a read costs
no more than the read of a field.

## Scoped values

A scoped value is the only state that a program has beside its arguments. A `with` gives it a value for the time of one call:

```julia
const DEPTH = ScopedValue(0)
const LOG = ScopedValue{Union{Vector{String}, Nothing}}(nothing)
const SHAPE = ScopedValue{Shape}(make_shape())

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
- **The type** is the written one, or the type of the first value. Each value of a `with` must fit it, and a `with` [changes a number into this type](#two-kinds-of-numbers).
  The first value changes in the same way: `ScopedValue{Float64}(1)` has the first value `1.0`. A method of `convert` changes only a computed first value: `ScopedValue{Radius}(1)` is an error, and `ScopedValue{Radius}(Radius(1))` is right.
- **The first value** is a number, `true`, `false`, a character, a symbol, a text or `nothing`, or a value that the program computes, such as `make_shape()`. A computed one has the rules of [the value of a constant](#constants): the program computes it
  at the first read outside of each `with`, one time in each process, and nothing can write into it. So each such read gives the same object, and no run can leave something in it for the next one. Stock Julia computes it at the start, and there a program can change it.
  The computation can not read a scoped value.
- **A scoped value is a definition and no value:** a program writes its name only in `NAME[]` and in the pairs of a `with`. A `with` has one pair or more, and names each scoped value one time.
- **An edit of the first value** also reaches a program that runs, and runs only the tests again that read the first value.
- **The facts of a method:** a read makes the fact "the same result each time" a no, because the result depends on more than the arguments. At the safety level 2, a run ends at a read inside
  of a method that declares `same_result`. So a method that keeps `same_result` can not read a scoped value. The objects that the scoped values have, such as an array, count as the objects of one more
  argument: a method that changes one can not keep `!writes`, and a method that only reads them can. An object that the method itself makes and gives with a `with` is none of them. A method with a `declares` whose calls the compiler does not know can put the object of a scoped value into an argument that it changes. So after such a call, a second change of this argument counts as one of the scoped value, when the program has a scoped value with an object that can change. A `with` breaks `exact_types` only when a scoped value has an open type and its new value gets a box, such as a number that the method computes for `Union{Int, Nothing}`.

The reasons are in [decision 159](../../design/architecture-decisions.md#159-a-scoped-value-has-its-first-value-in-a-method-and-the-run-takes-back-what-a-with-set)
and [decision 354](../../design/architecture-decisions.md#354-a-computed-first-value-of-a-scoped-value-is-the-value-of-a-constant).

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
  a wait takes the first one. A print is not a wait ([A print](#a-print)).
- **`@async value`** makes a task and puts it into the line. It gives the task. The value is the body of a closure, so it shares the variables around it. A block has the form `@async begin` … `end`, and it
  gives a value only with `return`. `fetch` of a task that gave no value, with a use of the result, ends the run.
- **`Threads.@spawn value`** does the same, and says that the task can run on each thread. The program has one thread, so the order is that of `@async`. A pool can stand before the value: `:default`, `:interactive` or `:samepool`,
  as in `Threads.@spawn :default load(path)`. The reader also takes `@spawn` without `Threads.`, and the program shows the long form.
- **`$value` in the value of an `@async` or of a `Threads.@spawn`** runs once, before the task starts, and the task gets its result: `@async send!(link, $count)` sends the count of now, also when `count` changes before
  the task runs. It is the same as `let now = count; @async send!(link, now) end`. Each other value needs parentheses, as in `$(items[1])`, because `$f(x)` calls the value of `f`. As in Julia, a `$` in a task or in another
  macro inside the task belongs to this inner one.
- **`Task(f)`** makes a task that does not run yet, for a function without arguments, a closure, or a struct with a method such as `(step::Step)()`. `schedule(task)` puts it into the line and gives the task.
- **`wait(task)`** goes on when the task ended. **`fetch(task)`** also gives the value of its function. The value has the type `Any`, so a program writes `fetch(task)::Int`.
- **`yield()`** lets each task that stands in the line run first. **`current_task()`** gives the task that runs.
- **`wait(condition)`** waits until another task calls `notify(condition, value)`, and gives this value. `notify` wakes all tasks that wait, or the first one with `all = false`, and gives their number.
  Without a value, the wait gives `nothing`. `wait(condition)` in a loop with a test is the way to wait for a state, because another task can change the state before the task runs again.
- **An exception** that no `catch` in the task takes ends this task, and the others go on. `task.state` is then `:failed`, and `task.exception` has the exception. Each `wait` and `fetch` of the task throws a
  `TaskFailedException`. When this exception ends the run, the reason of the run names the exception inside of the task and the calls that waited there. A failed task for which nobody waits says nothing, as in Julia.
- **`errormonitor(task)`** gives the task, or throws a `MethodError` when a value of an open type is no task. It writes one line to the standard error when an exception ends it: `UNHANDLED TASK ERROR: ` and the exception, in an executable with the text of its `showerror`. It is an effect outside of the program.
- **`Base.isempty(condition)`** says whether no task waits for the condition. **`Base._wait2(task, waiter)`** puts the task `waiter`, which did not start, into the line when `task` ends. The library uses both, and Julia
  has them with these names. **`Base._wait2(seconds, waiter)`** puts such a task into the line after a number of seconds, as if it slept from now on. Julia does not have this form. The timers of the library use it.
- **`Base._wait2(nothing, waiter)`** keeps a task that did not start for the end of the program. Julia does not have this form. `atexit` of [the library](../library/library.md#the-end-of-a-program) uses it. The process calls the function
  of the last such task first, each one in the first task, so the function can wait and the other tasks go on.
- **Locks, conditions with a lock, events, timers and channels** are functions of [the library](../library/library.md#the-tasks), such as `lock(owned) do` … `end` and `take!(channel)`.
- **`schedule(task, exception; error = true)`** ends the wait of a task with an exception, which its `try` can take. A task that did not start fails with it. `notify(condition, exception; error = true)` does
  the same for the tasks that wait for the condition.
- **The fields of a task** that a program reads are `state`, `result`, `exception`, `storage` and `sticky`. It writes the last two. `storage` has the value that `task_local_storage()` of
  [the library](../library/library.md#the-storage-of-a-task) uses. `sticky` is `false` for a task of `Threads.@spawn`, and `true` for each other one.
- **`ccall(:jl_set_task_tid, Cint, (Any, Cint), task, number)`** gives a task that did not start to one thread. The first thread has the number 0 here, and 1 for `threadid()`. The answer is 1 when the thread exists, and else 0. `Int32` can stand in the place of `Cint`.
  It is the one function of the inside of Julia that a program can call, because Julia has no public function for it.
- **What a new task gets:** the scoped values and the declarations that are active where the program makes it. It gets no `try`, no measure and no `throws` of its maker.
  So the task keeps the objects of these scoped values, also when its function does not read them.
- **The end.** The run ends when its first task ends, which is the one that called the function of the run. The other tasks then go away without their `finally`, as at the end of a program in Julia. A request of an
  instance fails then ([instance.md](../runtime/instance.md#the-tasks-of-a-request)).
- **When each task waits,** the run ends with the reason `each task waits for another one`. No `catch` takes it. Stock Julia hangs there. The answer of a test lists the calls of each task
  ([runtime.md](../runtime/runtime.md#the-calls-that-waited)).
- **A task that nobody can wake** goes away at the next search for free memory, without its `finally`, as in Julia.
- **Own methods:** a program writes `Base.wait(event::Event)`, and the same for `fetch` and `notify`, for its own structs.
- **The facts of a method.** A start, a wait and a `notify` change the memory of the run, so the method can not keep `!writes`, and the result can differ, so it can not keep `same_result`. While a task waits,
  another one can change each object and never wake it, so nothing is known about the end of a wait, and an exception of each type can come out of it. A method that starts a task has each outside effect of the
  body of the task, but the exceptions of the body do not leave the method. A program that only starts tasks can keep `ends`.

**Differences from Julia.** `@lock` and `@sync` are refused, and the message names what to write now. `wait` of the task that runs throws an `ErrorException`
with the text of Julia, where Julia throws a type that it does not export. Julia gives a block without `return` the value of its last statement, and this language gives it no value.

### Atomic fields

A field with `@atomic` is for many tasks. Each read, write and update of it is one step for the other tasks:

```julia
mutable struct Progress
    @atomic count::Int
    @atomic work::Union{Work,Nothing}
end

function add_step(progress::Progress, work::Work)::Bool
    @atomic progress.count += 1
    before = @atomic progress.work
    @atomic progress.work = work
    return before === nothing
end
```

- **The mark stands at the field and at each write of it.** A plain write of an atomic field is an error, and so is an `@atomic` at a use of another field. A plain read of an atomic field is allowed, as in Julia.
- **An update is one step,** and `@atomic progress.count = @atomic(progress.count) + 1` is two: another task can write the field between its read and its write.
- **`@atomicswap object.field = value`** writes the field and gives the value from before, as one step: `before = @atomicswap progress.work = nothing`.
- **An order** stands before the object, as in `@atomic :monotonic progress.count += 1`. A read takes `:unordered`, `:monotonic`, `:acquire` and `:sequentially_consistent`, and a write has `:release` in place of `:acquire`. An update and an `@atomicswap` take
  `:monotonic`, `:acquire`, `:release`, `:acquire_release` and `:sequentially_consistent`. The last one is the order of a use without one. A program has one thread, so each order gives the same result.
- **`@atomic object.field`** goes to the end of its line. In a longer value it needs parentheses, as in `@atomic(progress.count) + 1` and `@atomic(:acquire, progress.count) + 1`. A write in a longer value has them around it: `(@atomicswap progress.count = 0) + 1`.
- **The value of an update** is a variable or a literal. A call there could let another task run between the read and the write, so give its result a variable first.
- **The field holds one number or one address,** because the processor writes at most 8 bytes in one step. So its type is no tuple and no struct that can not change.
- **Only a `mutable struct`** has atomic fields. The default constructor takes their values as those of the other fields.
- **An own method of `getproperty` or `setproperty!`** does not see a use with `@atomic`, because the one of Julia with an order is another method.

**Differences from Julia.** A use whose object has an open type is not checked: the run reads and writes the field with and without an `@atomic`. So is `setfield!` with a name or a number that only the run knows. An order that does not fit its use is an error of the edit, and an
exception of the run in Julia. These forms are refused: `@atomic object.field + value`, `@atomic max(object.field, value)`, `@atomicreplace` and `@atomiconce`.

### The clock

- **`sleep(seconds)`** lets the task wait for this time or a little longer, and the other tasks run. The number has any number type, and a value of an open type that is no number throws a `MethodError`. When all tasks sleep, the process uses no processor time. A number below 0 and `NaN`
  throw an `ArgumentError`, and a number whose milliseconds do not fit into a `UInt64` throws an `InexactError`, as in Julia.
- **Tasks that sleep** go on in the order of their times. Two with the same time go on in the order of their calls.
- **`time()`** gives the seconds since 1970 as a `Float64`, and **`time_ns()`** the nanoseconds of a clock that nobody sets, as a `UInt64`.
- **The facts of a method.** Each read of the clock gives another time, so a method with one of the three functions can keep neither `!writes` nor `same_result`. It is no effect outside of the program, because a test
  has a clock of its own. `sleep` is also a wait for other tasks, as `yield()`.
- **In a test,** the clock starts at 2026-01-01 00:00:00 UTC, and each read moves it by 1 µs. When no task can run, it jumps to the time of the next task that sleeps. So `sleep(3600)` takes no time, and the test gives
  the same result each time. A test with `declares(outside_effect)` has the clock of the machine
  ([decision 180](../../design/architecture-decisions.md#180-a-test-has-a-clock-of-its-own)).
- **The time limit** of a test and of a request counts the time in which all tasks sleep.

**Difference from Julia.** Julia sleeps for whole milliseconds and 1 ms more, and this language for the time that the program gives.

### Random numbers

```julia
rand()               # a Float64 from 0 to below 1
rand(3)              # a Vector{Float64} with 3 of them
rand(1:6)            # an Int from 1 to 6
rand(names)          # an element of an array
rand(UInt32)         # a number of a type, or a Bool
rand(1:6, 3)         # a Vector{Int} with 3 numbers
rand(names, 3)       # an array with 3 elements
Random.seed!(1234)   # starts the numbers again, and gives no value
```

- **The numbers are those of Julia** for the same seed, for each of these forms. An empty range, an array without elements and a negative count throw an `ArgumentError`.
- **Each task has its own numbers,** which come from those of the task that makes it. So they do not depend on the order of the tasks, and a new task does not change the numbers of its maker.
- **In a test,** the numbers start as after `Random.seed!(0)`, so the test gives the same result each time. A test with `declares(outside_effect)` and each other run start with numbers of the system. In an instance, a seed holds
  for the later requests too.
- **The facts of a method.** A random number is no effect outside of the program. But each one is another one, so a method with `rand` or `Random.seed!` can keep neither `!writes` nor `same_result`.

**Differences from Julia.** The numbers of a range have the type `Int`, and the range has no step. `rand(T)` takes each type of numbers and `Bool`, but no count behind it. There is no `randn`, `shuffle` or `Xoshiro`, and `Random.seed!` needs a number. A program writes no `using Random`.

### A call of the system

```julia
result = call_system(:mkdir, "results", 511)     # 0, or -17 when something with this name exists
bytes = Vector{UInt8}(undef, 4096)
count = call_system(:pread, file, bytes, 0)      # `bytes` has `count` elements after it
```

`call_system` calls a function of Linux for files, folders and the outside. A program does not need it: [the library](../library/library.md#files) has `mkdir`, `read`, `readdir` and the other functions of Julia, which are made from it. Julia has no such function
([decision 192](../../design/architecture-decisions.md#192-one-function-of-the-language-calls-the-system-for-files)).

- **The first value is the name of the function,** written as a symbol. The other values have these types:

| Name | Values |
| --- | --- |
| `:open` | the path, the flags and the mode of a new file. The result is the number of the open file. |
| `:close`, `:futimens`, `:ftruncate` | the number of the file, and for `:ftruncate` the new size. `:futimens` gives the file the time of now. |
| `:pread`, `:pwrite` | the number of the file, a `Vector{UInt8}`, and a place in the file, where the first byte has the place 0. A place below 0 means the place where the file stands. `:pwrite` also takes a `String`. |
| `:stat`, `:lstat`, `:fstat` | the path or the number of the file, and a `Vector{Int}` with room for 14 numbers: the device, the inode, the mode, the links, the user, the group, the device of a device file, the size, the size of a block, the blocks, and the seconds and the nanoseconds of the last change of the file and of its status |
| `:scandir`, `:readlink`, `:realpath`, `:getcwd` | the path, but not for `:getcwd`, and a `Vector{UInt8}` for the answer. `:scandir` gives the names in a folder in the order of their bytes, each one with a byte 0 after it. |
| `:openread` | the path of a file that the program only reads. The result is the number of the open file. |
| `:getmode`, `:getlinkmode`, `:getsize` | the path. The result is the mode, the mode of a link itself, or the size: one part of what `:stat` and `:lstat` give. A test that asks for one part [does not depend on the others](../library/library.md#the-files-of-the-machine-in-a-test). |
| `:mkdir`, `:chmod` | the path and the mode |
| `:rmdir`, `:unlink`, `:rename`, `:symlink` | the path, or the two paths |
| `:mkdtemp` | a path that ends with `XXXXXX`, and a `Vector{UInt8}` for the name of the new folder |
| `:getrandom` | a `Vector{UInt8}`, which gets random bytes of the system |
| `:tempdir` | a `Vector{UInt8}` for the name of the folder for files that nobody needs later: the value of the first environment variable of `TMPDIR`, `TMP`, `TEMP` and `TEMPDIR` that exists, or `/tmp` |
| `:poll` | the number of an open file, and the events of the C function `poll` that end the wait, such as 1 for bytes to read and 4 for room for more bytes. The result is the events that came ([below](#a-wait-for-an-open-file)). |
| `:write` | the number of an open file, a `String` or a `Vector{UInt8}`, and the place of the first byte to write, where 0 is the first one of the value. It writes what the file takes now and gives the count of these bytes, or -11 when a file that never waits has no room. |
| `:print_error` | a `String` for the standard error output. It goes where [a print](#a-print) goes, but to the other output. |
| `:peekinput` | a `Vector{UInt8}`, which gets the next bytes of the standard input. They stay the next ones. The result is their count, 0 at the end of the input, -11 when a read would wait, or -4 when a signal came during the look. |
| `:skipinput` | how many of these bytes the program used |
| `:fflush` | no value. The text of the prints that an executable holds in its [buffer](../runtime/executable.md#the-output) goes out. |
| `:outputfile` | 1 or 2. The result is the open file that a program gets as the output or the error output of this process: the same number in an executable, and a pipe to the output of the run in a run of the server. |
| `:lseek` | the number of an open file, and its new place, or -1 for no move. The result is the place where the file stands. |
| `:exit` | the exit code of the program, whose last 8 bits the system takes. The call does not return: the run ends, no `catch` and no `finally` takes this end, and then the functions of `atexit` run. |

- **The result** is a number that is not negative, or the number of an error of Linux below 0, such as -2 for a path that does not exist. A path with a byte 0 gives -4096.
- **An array for an answer** has exactly the bytes of the answer after the call. When it is too small, it does not change, and the result is the number of bytes that the answer needs.
- **A signal can end a call** that waits, with the result -4. The library then calls again.
- **The facts of a method.** Each call can give another result each time. A call that changes files or folders is an effect outside of the program. A call that only reads them is no such effect, but it changes the memory of the run, as a read of the
  clock does: `:openread`, `:close`, `:pread`, `:stat`, `:lstat`, `:fstat`, `:getmode`, `:getlinkmode`, `:getsize`, `:scandir`, `:readlink`, `:realpath`, `:getcwd`, `:getrandom`, `:tempdir` and `:lseek`. `:print_error` and `:fflush` are an effect as [a print](#a-print), and
  the other names of the outside are an effect as a C function: `:poll`, `:write`, `:peekinput`, `:skipinput`, `:outputfile` and `:exit`.
- **A test needs no statement for a call with files,** as for a print. It has [files of its own](../library/library.md#the-files-of-a-test), and what it reads from the machine is [an input of its result](../library/library.md#the-files-of-the-machine-in-a-test).
  It has no outside of its own, so a test that reaches one of the names of the outside needs `declares(outside_effect)`. `:print_error` and `:fflush` need no statement.

#### A wait for an open file

`call_system(:poll, file, 1)` lets the task wait until the open file has bytes to read or is at its end, and the other tasks run ([decision 220](../../design/architecture-decisions.md#220-a-task-waits-for-an-open-file-and-the-kernel-gets-the-list-at-each-wait)).

- **No other call of the system gives another task a turn.** So a program that must not wait with all its tasks calls `:poll` first, and then `:pread` or `:write`.
- **When no task can run,** the process waits until the first file is ready or the first sleep ends, and uses no processor time. A task that always has work must give the others a turn, as with `yield()`. The run then looks at the files at most
  once in a millisecond.
- **A `:close` of the file** wakes each task that waits for it. Its result is then -9, which is that of a number without an open file.
- **Ctrl-C and `schedule(task, exception; error = true)`** end the wait, as they end a `sleep`.
- **A wait that nothing ends** goes on, because no program can know what comes from the outside. A test with it ends at its time limit.
- **For the facts of a method,** it is an effect outside of the program and also a wait for other tasks, as `sleep`.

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
- **The facts of a method** do not name this exception, as they do not name a full stack. So a method that declares `!throws` keeps its declaration.

**Differences from Julia.** A `finally` of Julia can end in its middle at a Ctrl-C, and here it runs to its end. A script of Julia ends at Ctrl-C without an exception, unless it calls `Base.exit_on_sigint(false)`, and here the
exception comes in each run.

The reasons are in [decision 169](../../design/architecture-decisions.md#169-the-tasks-of-a-program-share-one-thread-and-have-the-order-of-julia). [tasks.md](../runtime/tasks.md) says how the run process does it.

## Open arenas

A search for free memory stops the program. A block of `run_in_arena` has a memory of its own for its new values, an **arena**. At its end, all of them become free at one time, without a search. Only the result goes into the memory around the block.

```julia
function count_words(counts::Counts, text::String)::Int
    return run_in_arena() do
        words = split_words(text)                # many new values, which nothing needs after the block
        for word in words
            add_count!(counts, word)
        end
        return length(words)
    end
end
```

| The call | What it does |
| --- | --- |
| `run_in_arena() do … end`, `run_in_arena(f)` | calls `f`, a function without arguments, with a new arena, and gives its value |
| `run_in_arena(search_after = size) do … end` | the same, and a search of the arena starts when the block took `size` bytes since the last one. Without the keyword, the run process decides. |
| `make_beside(owner) do … end`, `make_beside(f, owner)` | calls `f`, and its new values lie in the memory of the older value `owner` |
| `place_beside(owner, value)` | the same for the code of one value, without a function |
| `search_arena()` | searches the arena of the innermost block now. Without one, it does nothing. |
| `set_search_limit!(size)` | a search of the common memory, which each value outside of an arena has, starts when the run took `size` bytes since the last one. 0 gives the choice back to the run process. A number below 0 throws an `ArgumentError`. |

- **No result changes.** In stock Julia, a block is the plain call of its function, and here it gives the same. These words change only the time and the memory of a run.
- **A value of the arena can stand in an older value.** `push!(counts.words, word)` keeps `word` after the block. A text, and a value of at most 64 bytes that can not change, are copied at the write, and no program can see the copy. For each other value,
  the whole arena **joins** the memory of the older value: from then on, its values become free only by a search. So one such write takes the gain of the block away.
- **`make_beside` keeps the arena apart.** A value that must stay is made beside its owner from the start:

  ```julia
  run_in_arena() do
      entry = make_beside(() -> Entry(name, Int[]), table)     # lies in the memory of `table`
      push!(table.entries, entry)                              # so the arena does not join
  end
  ```

- **`place_beside` is for a new list of an older value.** The library uses it when a dictionary, a set or a file takes a new list of places or bytes. In a program without `run_in_arena`, it adds nothing to the code of `value`.
- **An array grows in its own memory,** so `push!(numbers, 5)` in a block never makes the arena join.
- **Blocks can stand in each other,** and each task has blocks of its own. A task can wait in a block. A task that starts in a block takes its function and its variables into the common memory.
- **The end of a block by an exception** frees the arena too. The exception is copied out, as a result is.
- **A result with more than half of the bytes of the arena,** and with more than 64 KB, is not copied. The arena joins, so no block needs the memory of its result two times.
- **The facts of a method** see a block as the call of its function: `run_in_arena(f)` can throw what `f` can throw. `search_arena()` and `set_search_limit!` change the memory of the run, so a method with one of them does not keep `!writes`.
- **Where a block helps:** a piece of work that makes many values and keeps few of them. An arena takes at least one page of 64 KB. A program with the word `run_in_arena` has a check at each write of a reference into a value, also outside of the blocks
  ([machine-code.md](machine-code.md#open-arenas)).
- **To see if a block helps,** build an executable and set `GIULIA_SEARCH_REPORT`. The report counts the blocks, those whose arena joined, and the searches ([memory.md](../runtime/memory.md#the-report-about-the-searches)).

[memory.md](../runtime/memory.md#the-open-arenas) says how the run process does it.

## The cases where the result of Julia needs care

- A throw that no `catch` takes ends the run in both systems. The reason is the text of an `ErrorException`, and the print of another value,
  such as `NotFound("the key")`.
- An index outside an array, a division by zero, a number that does not fit and each other fault of Julia throws the exception of Julia
  ([below](#the-exceptions-of-the-faults)). Without a `catch` it ends the run in both systems, and the reason is a text of Giulia, such as
  `the index 4 is outside, the number of elements is 3`.
- Each block of a `try` is a scope, as a loop is, so a name that only the parts of a `try` assign has no value after it. A `catch exception` with the name of a variable of the function gives the
  exception to this variable, as in Julia.
- A variable of a scope around a `try` has a value after it when each path that goes on there gives it one: the `finally`, or the `try` and the `catch` both. A part that ends with a `return`, a
  `throw`, a `break` or a `continue` needs none. The `catch` and the `finally` see only the values of before the `try`, because the `try` can stop at each place. In Julia, such a read is an error of the
  run only when the variable has no value there ([decision 325](../../design/architecture-decisions.md#325-a-variable-gets-its-first-value-in-each-part-of-a-try)).
- A throw that leaves a method skips the check of its `provides` and of what it declares to change, because the method gives no result.
- A `return`, `break`, `continue` or `@goto` that leaves the block of a `finally` is an error, because it hides the exception that the `finally`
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
- `Symbol(value)` with one value needs a text, or a method of the program or of the library, which has one for a `SubString`. Julia also takes each other value, as in `Symbol(1)`; write `Symbol(string(1))` here. With two or more values, each value can have any type.
- A minus before a value takes the whole power, as in Julia: `-x ^ 2` is `-(x ^ 2)`, and `-2 ^ 2` is -4. `^` takes the rest first:
  `2 ^ 3 ^ 2` is `2 ^ (3 ^ 2)`.
- `^` of a float with a whole number outside of -4,096 to 24,576 as the exponent ends the run. Julia computes this power as that of two floats, so write `x ^ Float64(n)`, which the library has.
- `x ^ y` with a float as the exponent has the bits of Julia on a processor that multiplies and adds in one operation (FMA). Julia on another processor gives other bits for about one power of a million.
- An operation that makes a `NaN` can give it other bits than Julia does. LLVM gives `0.0 / 0.0` a positive `NaN` and the processor a
  negative one. So `===` of two `NaN`s can differ from Julia, and a comparison with Julia takes two `NaN`s as equal
  ([decision 58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia)).
- A loop has its own variables, as in Julia. A name that the function or a loop around assigns outside its own loops is the variable of
  that scope, also when a loop assigns it first. Any other name that a loop assigns is a new variable in each pass, and the variable of a
  `for` is always a new one. The parts of a `try` have their own variables in the same way, with the variable of the `catch`.
- A variable of a loop or of a part of a `try` hides a constant, a function or a struct with its name only there. Before the block and after it, the name means the thing of the program, as in
  Julia. So `limit` after `for limit in 1:3 … end` is the constant `limit`. When the program has no thing with this name, the check gives the error `a path reads limit before it has a value`
  ([decision 324](../../design/architecture-decisions.md#324-a-variable-hides-a-thing-of-the-program-only-in-its-block)).
- An element of `Vector{T}(undef, count)` has no value before the first write. A number, a `Bool`, a character and an address are 0 then, where Julia gives any bits. Each other
  element throws an `UndefRefError` at a read, as in Julia, and so does a `for` over the array. It prints as `#undef`. In an array of a union with `Nothing` whose other
  members hold only numbers, each element is `nothing`, as in Julia. A struct that holds only numbers has 0 in each field. A tuple follows the same rules with its parts.
- The count of a new array is an `Int`, or a value of an open type. The run tests such a value: each `Integer` is a count, as in Julia, and another value throws a `MethodError`. Its text names `Vector` without the type of the elements. Julia also
  takes a tuple, such as `(3,)`, and the run throws a `MethodError` for it.
- `values[index] = value` computes the value first, then the array and the index, as Julia does. When the index has an `end`, the array comes first, as in Julia, also when
  the `end` belongs to an index inside of it, such as that of `values[places[end]] = value`.
- `values[find(x)] += 1` computes `find(x)` first, then it reads the array `values` and the old element, as Julia does.
- An `end` belongs to the array that the element comes from, as in Julia. So `values[change() + end]` asks the old array for its last index, when `change` is a closure that gives the variable `values` another array.
- `object.name = value` computes the value before it reads the variable `object`, as Julia does. An object that is no variable, such as the `outer.inner` of `outer.inner.name = value`, comes
  before the value. The order shows only when the value calls a closure that gives the variable or the field another object.
- A loop `for name in first:step:last` with the step 0 throws an `ArgumentError`, also when it has no pass, as in Julia.
- A name has only ASCII letters, digits, `_` and `!`
  ([decision 30](../../design/architecture-decisions.md#30-names-have-only-ascii-letters-and-the-reader-is-our-own)).


## A field without a value

`new` in a method of a `mutable struct` can give fewer values than the struct has fields. The values go to the first fields, as in Julia, and the others are empty
([decision 206](../../design/architecture-decisions.md#206-an-empty-field-is-the-address-0-and-only-a-field-that-a-new-leaves-empty-has-a-check)):

```julia
mutable struct Cell
    value::String
    is_valid::Bool

    function Cell()
        cell = new()                     # no field has a value
        cell.is_valid = false
        return cell
    end
end

function read_cell(cell::Cell)
    if !isdefined(cell, :value)          # `true` after the first write of the field
        cell.value = "a"
    end
    return cell.value                    # an `UndefRefError` before the first write
end
```

| The type of the empty field | A read | `isdefined` |
| --- | --- | --- |
| a number, `Bool`, `Char`, an address of C, a tuple or a struct with only these | 0, `false`, `'\0'` | `true` |
| a union of `Nothing` with types that hold only numbers, such as `Union{Nothing,Int}` | `nothing` | `true` |
| each type that is or holds an address, such as `String`, `Any`, `Union{Nothing,String}`, an array, a struct that can change, or a tuple with one of these | throws an `UndefRefError` | `false` |
| a union of numbers without `Nothing`, such as `Union{Int,Float64}`, and a struct or a tuple with a field that is a union of numbers, also with `Nothing` | throws an `UndefRefError` | `false` |

- **Two rows differ from Julia.** Julia gives any bits for a number that nobody wrote, and the language gives 0, as for [an element of a new array](#the-cases-where-the-result-of-julia-needs-care). For the last row, Julia
  gives a value with any bits, and `isdefined` is `true`.
- **A type parameter** counts with its type: `Slot{String}` has an empty field `value::T`, and in `Slot{Int}` the field is 0.
- **A run that such a read ends** names the field: ``the program reads the field `value` of Cell before its first write``.
- **Nothing makes a field empty again,** because no statement of the language takes a value away.
- **The print** shows `#undef`, as Julia: `Cell(#undef, false)`. `===`, `==`, `hash` and `objectid` do not read the fields of a struct that can change.
- **A `struct` that can not change** must fill each field of the last two rows. The value lies in the place that holds it, so an array could not tell an empty first field from an element without a value. A field of the first two
  rows can stay without a value there too.
- **The default constructor** needs a value for each field, as in Julia.
- **A `new` in a method of a function that a `global` names** counts too: after `global make_cell() = new()` in the struct, a read of `cell.value` has the check.
- **The facts.** A read of a field that a `new` can leave empty can throw an `UndefRefError`, also after a test with `isdefined`. So does `item.value` with `item::Any`, when a struct of the program has such a field with this name.

## A field of a value of an open type

`item.size` is an *open use* when more than one struct can be the type of `item`. The run finds the field of the value by its name, as Julia does
([decision 53](../../design/architecture-decisions.md#53-an-open-use-of-a-field-keeps-its-name)):

```julia
function get_size(item)              # `item` can be each value
    return item.size                 # the field `size` of the struct of this value, or a `FieldError`
end
```

- **A read gives `Any`** when the value can also be a tuple with names, as for `item` without a type, because a part of a tuple can have each type
  ([decision 336](../../design/architecture-decisions.md#336-a-read-of-a-field-gives-any-when-a-tuple-can-be-the-value)). Then the run selects each operation with the result, such as `item.size + 1`, and the read can take memory. In code that must be fast,
  and in a method with `declares(!makes)`, write a type for the argument, as in `item::Item`. The type of the result, as in `item.size::Int`, helps less, because the read still makes a box.
- **A condition can not compute with such a field.** `requires(item.size * 2 < 10)` is an error when the type of `item` is not known, as for each other open value: the run selects the method of `*`, and this method can change something. The same holds for
  `provides(…)` and for a method with `keeps(!writes)`, `keeps(!outside_effect)` or `keeps(same_result)`. Write `item::Item`, `item.size::Int`, or `item isa Item &&` before the use.
- **A place that needs a type that the compiler knows takes no such field.** Examples are the text of `parse`, the count of `rand`, a value for C, and the result of a test, of the start function of an executable and of `make_state()`. The run
  tests the value at each other place: the count in `Vector{Int}(undef, item.size)`, a later list of a `zip`, the time of a `sleep`, the task of an `errormonitor`, and a default value with a written type as in `count::Int = item.size`. The error says what to write: `item.size::Int` for a value, and `::Bool` or `::Int` behind the arguments for a result.
- **For each other type of the value,** such as an abstract type `Item` of the program or `Union{Label,Point}`, the result has the type that the fields with this name have, in the structs that the value can be. When these fields have
  two types, it is the same type as for a call that selects one of two methods with these results.
- **When no struct of the program has the field,** a use whose value can have each type gets a warning, because a tuple with names can have the name
  ([decision 340](../../design/architecture-decisions.md#340-a-field-that-no-struct-has-gets-a-warning-when-a-tuple-can-have-it)). A new struct with this field takes the warning away. For each other type, such as `Union{Label,Point}`, the use has an error when no struct
  and no tuple with names that the value can be has the name.
- **A value without the field** gives a `FieldError`, as in Julia.
- **A new name of the field does not change the use.** `giulia uses main Label.size` lists the open uses that can mean the field ([command-reference.md](../../guide/command-reference.md#the-queries)).
- **`item.size = 3`** writes the field, and changes a number into the type of the field, as in each other place. A value without the field gives its `FieldError` before this change, and a value
  that does not fit gives the `MethodError` of `convert`. A write has the type of the fields with this name, also for `item` without a type, because no tuple can change. So the edit finds `item.size = "a"` when each field `size` is an `Int`. [An own method of `convert`](#an-own-method-of-convert) changes a value here too. A struct that can not change ends the run.
- **A field that only Julia has,** such as `size` of an array, `hash` of a `DataType` or `body` of a `UnionAll`, ends the run. No `catch` takes these ends.
- **A closure with a variable of this name** ends the run too. A name that is a value finds [the variable](#the-variables-of-a-closure-as-its-fields).
- **A `Task`** gives its `state`, `result`, `exception`, `storage` and `sticky`, as when the compiler knows the type. A write into one of the first three ends the run.
- **A tuple** without names has no field with a name, so a use throws a `FieldError` with the type of the tuple, as in Julia. In `giulia run` and in an instance, it ends the run.
- **A tuple with names** gives its part with this name, as in Julia ([decision 252](../../design/architecture-decisions.md#252-a-use-of-the-type-any-takes-a-part-of-a-tuple-with-names)):

  ```julia
  function find_entry(layout, key)     # `layout` can be a struct and a tuple with names
      return get(layout.by_key, key, nothing)
  end
  ```

  - A name that the tuple does not have throws a `FieldError` with the type of the tuple, as in Julia. In `giulia run` and in an instance, it ends the run, with the names that the tuple has.
  - A write ends the run, because a tuple does not change.
- **A field that holds a tuple with names** gives the tuple with its written type. A write needs a tuple with the names and the written types of the field, because the run changes no part. When all fields with this
  name have one type, the code changes the tuple into it, as in each other place.
- **A struct with two fields of one name** can come from a new name or from a merge. A use by this name does not say which field it means, so the run ends there. When the
  compiler knows the struct, the use has an error.
- **`x.size` with `x::Union{Nothing,Label}`** means the field of `Label`, because no other member of the union has fields. With `nothing`, the run throws a `FieldError`.

## The two questions about the type of a value

`ismutable(value)` and `isbits(value)` give a `Bool`, as in Julia ([decision 203](../../design/architecture-decisions.md#203-ismutable-and-isbits-ask-for-the-type-of-a-value-and-give-the-answer-of-julia)):

```julia
function keep(scope)
    if ismutable(scope)
        return WeakRef(scope)
    end
    return scope
end
```

| Function | It is `true` for |
| --- | --- |
| `ismutable(value)` | a `mutable struct`, an array, a text, a symbol, a type, a `WeakRef`, an `IOBuffer` and a `Task` |
| `isbits(value)` | a number, a `Bool`, a character, an address, `nothing`, `Union{}`, a function, and a struct, a tuple or a closure whose parts are all of these kinds |

- **A field of a struct counts with its written type.** So `isbits(WithOpen(1))` is `false` for a field without a type or with a union, also when the value in it is a number.
- **A part of a tuple and a variable of a closure count with the type of their value,** because Julia gives a tuple and a closure this type: `isbits((get_open(1), 2))` is `true`. A tuple with a written type of its parts, such as
  `@NamedTuple{a}((1,))`, counts as a struct.
- **A closure in a field counts with the types of its values too.** Only a type parameter gives a field the type of a closure, and in Julia this type names the types of the values in the variables. So `isbits(Box(() -> x))` is `true`
  for a `Box{T}` with a field `value::T`, when the value in `x` is a number, also when the compiler knows no type of `x`.
- **For an exact type, the answer is a constant** in the code. For a value of an open type, the run process reads the type of the value, and such a use makes the fact `exact_types` a no.
- **Neither is a value:** `any(isbits, values)` needs a closure, such as `any(value -> isbits(value), values)`. A program can not write a method of them.

## The questions about a type

These functions take a type as a value, or give one ([decision 216](../../design/architecture-decisions.md#216-a-question-about-a-type-has-the-answer-of-julia-and-the-run-process-has-the-names-and-the-lists)). A type as a value has the type `DataType`, `UnionAll` for a type that stands for others, such as `Box` and `NamedTuple`, or `Union` for a union: it is the name of a type in the text, `typeof(value)`, or a variable.

```julia
function describe(type::DataType)::String
    if isabstracttype(type)
        return string(nameof(type), " has ", length(subtypes(type)), " types below it")
    end
    return string(nameof(type), " stands below ", nameof(supertype(type)))
end
```

| Function | What it gives |
| --- | --- |
| `nameof(T)`, `nameof(f)` | the name of a type without its braces, or the name of a function, as a symbol. The type of a function has a name with `#` |
| `supertype(T)` | the type right above |
| `get_type_without_braces(T)` | `Box` for `Box{Int}` and for `Box`, `Vector` for an array, and `T` itself for each other type, such as `Label` |
| `S <: T` | whether each value of `S` is a value of `T`. A side can be a value of an open type, such as `step.type <: Item` with `type::Any`. A value that is no type throws a `TypeError`. |
| `isabstracttype(T)`, `isconcretetype(T)` | whether `T` has the definition `abstract type`; whether a value can have the type `T` itself |
| `isstructtype(T)`, `ismutabletype(T)` | whether `T` is a struct in Julia, as a tuple and a text are; whether a value of it can change in Julia, as an array and a text |
| `isbitstype(T)` | whether each value of `T` is only bits, as a number and a struct that has only numbers in its fields. `isbitstype(typeof(value))` is `isbits(value)`. |
| `promote_type(S, T)` | the type of the items of `[x, y]` for an `x` of the type `S` and a `y` of the type `T`, [by this table](#an-array-without-a-written-type). It takes one type or more, from the first one to the last one. A written union beside `Nothing` or `Missing` keeps its members: `promote_type(Nothing, Union{Int,String})` is `Union{Nothing,Int,String}`. |
| `subtypes(T)` | a new `Vector{Any}` with the types right below an abstract type of the program, in the order of their names |
| `uniontypes(T)` | a new `Vector{Any}` with the members of a union, or with `T` itself. In Julia, a program writes `Base.uniontypes(T)`. |
| `list_argument_types(f, place)` | a new `Vector{DataType}` with the types that the methods of `f` have at a place, each one once, in the order of their names |
| `T.parameters` | a tuple with the types and the values in the braces of `T`, or with the types of the parts of a tuple type: `Dict{Int,String}.parameters` is `(Int, String)`, and `Label.parameters` is `()` |

- **Each answer is the one of Julia,** for a type in the text and for a type that only the run knows. Two of the functions are none of Julia: `list_argument_types` gives the methods that the program wrote, and
  `get_type_without_braces(T)` gives what `Base.typename(T).wrapper` gives in Julia for a struct, for an abstract type and for a tuple: `Tuple` or `NamedTuple`. So two values are of one struct when
  `get_type_without_braces(typeof(a)) === get_type_without_braces(typeof(b))`.
- **The value of a question can have an open type,** such as `value::Any` in `nameof(value)`, or the `K` of a `Tag{K}`, which can be a type and a number
  ([decision 316](../../design/architecture-decisions.md#316-a-question-about-a-type-takes-a-value-of-an-open-type-and-the-run-tests-it)). The run tests the value. When it is no type, the call does what Julia does: `isabstracttype`, `isconcretetype`, `isstructtype`,
  `ismutabletype` and `isbitstype` give `false`, `fieldcount` and `fieldtype` throw a `TypeError`, and `nameof`, `supertype`, `fieldnames`, `hasfield`, `subtypes` and `promote_type` throw a `MethodError`. `promote_type` takes at most four such values. `uniontypes` gives an array with the value itself. `nameof` also takes a function. A value whose known type is never one of a type, such as `nameof(5)`,
  is an error of the definition.
- **A side of `<:` in the text can be a type that is no value,** as after `isa`: `type <: Box{<:Item}`.
- **The type of `value isa T` can be a value,** such as an argument `type::Type`, `step.type`, `types[1]` or `typeof(other)`. The run tests the value, and throws a `TypeError` when the right side is no type. Such a test gives
  `value` no other type in the branch behind it, because the compiler does not know the type.
- **A union as a value has no member below another one,** because Julia leaves out such a member: `Union{Label,Item}` is `Item` there. The compiler refuses the longer text and gives the
  short one. When a union with a type parameter gets such a member in the run, as `Union{Item,T}` with `Label` for `T`, the run ends, and no `catch` takes this end. The braces of a type and
  a part of a tuple type as a value have the same rule. Behind `isa` and `<:` and as the type of a field, such a union has the answers of Julia, because the member changes no answer there.
- **A union can print its members in another order than Julia:** `Nothing` is the first one here, and the others have the order of their names. A tuple with names has its place at `NamedTuple`, and each other tuple at `Tuple`. A new name of a struct can change this order. `Union{Box{Int},Float64}` is `Union{Float64, Box{Int64}}` in Julia.
  `uniontypes(T)` has the order of Julia, because a program can depend on it: first the types with one value, then those whose values are only bits, then the other ones, and last the types with a type parameter. In each group, `Missing` stands first, then the other types of the language, and last those of the library and of the program, and then the names decide.
- **In a method with type parameters,** `T` can also be the type of a function, and `T <: Number` has its answer in each exact code. The branch for the other types is no code there. In the general code, the run gives the answer.
- **`T.parameters` is a tuple,** and a `Core.SimpleVector` in Julia. Both have the same elements, and a loop, `length`, an index, `only` and `isempty` give the same. `T` has the type `DataType` or `Type`, as behind `T isa DataType ||
  return`. Only a `DataType` has the field, so `Box.parameters` and a union throw a `FieldError`, as in Julia. `typeof(name).parameters` with `name::Val` has the value in the braces of the `Val`: `(:size,)` for `Val(:size)`.
  The run ends, and no `catch` takes the end, for a type whose parameters the language does not have: `Tuple` and a tuple type with a `Vararg`, a tuple with names, a closure with variables, a `Ptr`, an `IOBuffer`, an `IOContext`,
  a `Base.Condition`, a `Base.CodePointError` and a `Base.InvalidCharError`.
- **`nameof(T)` gives the name of now.** After a new name of `Label`, a test that asked for this name runs again, and no function compiles.
- **`nameof(typeof(f))` has a `#` before the name of the function,** as in Julia: `Symbol("#width")` for `width`. For a closure, it has the number of the closure in its method and the name of the function that holds it.

  ```julia
  function make_two(size)
      return Any[() -> size, () -> 1]
  end
  nameof(typeof(make_two(1)[2]))       # Giulia: Symbol("#closure 2 of make_two"), Julia: Symbol("#make_two##2#make_two##3")
  ```

  *This name is another one than in Julia.* The numbers of Julia depend on the definitions before the closure, so the name changes with an edit and with the order of the files. The name of Giulia is the same in each store, in an instance and in an executable. It
  changes when the function gets another name, or when a closure before this one comes or goes, and then a test that asked for it runs again. A local function such as `add(n) = n + size` counts as a closure too. `string(typeof(f))` has the same words with the types of the
  method: `closure 2 of make_two(Any)`. The closures of two methods of one function, and those of two exact codes, can have the same name.
- **`list_argument_types` finds the parts of a program that extend it.** A program can name its file formats in the methods of one function:

  ```julia
  function get_extensions(format::JsonFormat)
      return [".json"]
  end
  function get_extensions(format::YamlFormat)
      return [".yaml"]
  end

  list_argument_types(get_extensions, 1)            # [JsonFormat, YamlFormat]
  ```

  A new method compiles itself and no caller of `list_argument_types`. The tests that used the list run again. The same holds for a new type and `subtypes`.
- **The function must be known to the compiler,** and the place is a number in the text.
- **`supertype` of `DataType`, of `UnionAll`, of `Union` and of `Type`** is `Core.AnyType`, as in Julia 1.14. It is an abstract type below `Any`, and `Type` is below it and above it. A program can not write its name.
- **A type parameter that is a union** is neither abstract nor concrete, and no struct, as in Julia. So a method with `items::Vector{T}` can ask `isconcretetype(T)` for a `Vector{Union{Nothing,Int}}`.
- **What the language does not have is an error of the edit.** When only the run knows the type, it ends the run, and no `catch` takes the end:
  - `supertype` of an array, of an address and of an `IOContext`, because the type above it in Julia is no value in the language;
  - `supertype(Box)` when the type above has type parameters without types too, as in `struct Box{T} <: AbstractBox{T}`. In Julia, this type has the type parameters of `Box`, and it is `AbstractBox` itself only when their names are
    the same;
  - `isbitstype` of the type of a closure that uses a variable of an open type. In Julia, this type names the type of the value in the variable. `isbits(value)` gives the answer;
  - `S === T` of two types that name one closure of the text, when it uses a variable of an open type. `typeof(a) === typeof(b)` with the two values gives the answer, but for a closure in a struct that can change and in an array;
  - `a === b`, `a == b` and `isequal(a, b)` of two closures that use such a type as a type parameter, as `() -> T[]` does when `T` is the type of `() -> value` with a `value::Any`. A comparison of such a closure with itself can end the run too;
  - `nameof` and `supertype` of the type of a `catch_backtrace()`, and `nameof(f)` of a closure;
  - `nameof` and `supertype` of a union, which throw a `MethodError` in Julia, and `get_type_without_braces` of a union;
  - `get_type_without_braces` of a type such as `Tuple{Vararg{Int}}` that only the run knows, of a `Ptr{T}`, of the type of a `catch_backtrace()`, and of an abstract type of the arrays that only the run knows;
  - `subtypes` of a type of the language, such as `Real`, because Julia has other types below it;
  - `subtypes(T)` and `list_argument_types(f, place)` with a type in the list that is no value of the language: a type with a limit in its braces, or a type parameter of a method;
  - `list_argument_types(f, place)` with a `UnionAll` or a `Union` in the list, such as `NamedTuple`, `Box` or `Union{Label,Sheet}`, because it is no `DataType`.

## The questions about the methods of a function

These functions ask what a call would select, and run no method
([decision 361](../../design/architecture-decisions.md#361-a-question-about-the-methods-of-a-function-takes-each-function-that-is-a-value)):

```julia
function draw(value::Int; color = :red)
    return 1
end
function draw(value::String)
    return 2
end

function can_draw(action, value)
    return applicable(action, value)
end
can_draw(draw, 1)                                   # true
can_draw(draw, nothing)                             # false
can_draw(Label, "a")                                # true, for `struct Label name::String end`

hasmethod(draw, Tuple{Int}, (:color,))              # true
which(draw, Tuple{Int}).sig                         # Tuple{typeof(draw), Int64}
```

| Question | What it gives |
| --- | --- |
| `applicable(f, values...)` | whether one method of `f` takes these values and wins |
| `hasmethod(f, Tuple{T...})` | the same for types in place of values |
| `hasmethod(f, Tuple{T...}, names)` | the same, and whether this method takes the keywords with these names, as in `(:color, :width)` |
| `which(f, Tuple{T...})` | the method that wins, as a `Method`. Its field `sig` is the type of its signature: a tuple type with the type of the function and the types of the arguments. Without such a method, it throws an `ErrorException`. |

- **The function can be each value:** a function of the program or of the library, a closure, a struct that is a function, and a type, whose constructors answer. A value that is no function, such as `1`, has no methods. Only
  `which` needs the name of a function in the text.
- **A type in the `Tuple` can be one that only the run knows:** `typeof(value)`, a type parameter, or a variable, as in `hasmethod(f, Tuple{type, Int})`. `Type{type}` asks for the type itself as the argument, as in
  `hasmethod(make, Tuple{Type{type}})` for a method `make(::Type{Label})`.
- **The answers are those of Julia,** also for a type parameter, an argument with a default value, a method with `values...` and two methods without a winner.
- **The default constructor of a struct takes each value,** because it changes the value into the type of the field. So `applicable(Label, 1)` is `true`, and `Label(1)` throws a `MethodError`, as in Julia.
- **For a question with written types about the name of a function,** the answer is a constant of the code. In each other case, the run gives the answer. A new method changes it, and a test that asked the question runs again.
- **`Tuple{typeof(make),Type{Label}}` is a type that stands only as a value.** It is the signature of a method `make(::Type{Label})`. `==`, `===` and `<:` compare it as Julia does, and no value has it as its type: `(make, Label) isa T` with
  this type in `T` is `false`, because the type of the tuple is `Tuple{typeof(make),DataType}`.
- **What the language does not know ends the run,** and no `catch` takes this end: whether a function of the language, such as `sqrt`, takes a value for which the program has no method, and whether a closure takes a value for an argument with a
  tuple type or a `Type{…}`.

## The functions that find a field by its name

A name of a field is a symbol. These functions take one, as in Julia ([decision 54](../../design/architecture-decisions.md#54-a-field-as-a-value-is-its-name)):

```julia
function are_equal(value, other)::Bool
    for name in fieldnames(typeof(value))
        if getfield(value, name) !== getfield(other, name)
            return false
        end
    end
    return true
end
```

| Function | What it gives |
| --- | --- |
| `getfield(value, name)` | the field, or a `FieldError` when the struct of the value does not have it |
| `setfield!(value, name, other)` | `other`, after the write into the field |
| `isdefined(value, name)` | whether the struct of the value has a field with the name, and the field [has a value](#a-field-without-a-value) |
| `hasfield(T, name)` | whether the type has a field with the name |
| `fieldtype(T, name)` | the type of the field, or a `FieldError` |
| `fieldnames(T)`, `fieldcount(T)` | a tuple with the names of the fields in their order, and how many fields the type has, or an `ArgumentError` for an abstract type |

- **`T` is each value of the type `DataType`, `UnionAll`, `Union` or `Type`:** the name of a type, `typeof(value)`, a variable, or a field such as `write.cell_type`.
- **`T` can be a type parameter,** also when only the run knows its type: `fieldnames(T)` with `value::T`. A form stays open there: in `fieldtype(Box{T}, :value)`, the symbol holds the field of `Box`, and the run finds a field only by its name.
  The run then ends. `fieldtype(Box{T}, name)` with a name that is a value works.
- **What the compiler knows is an error before the run,** and no exception: `getfield(label, :depth)`, `fieldtype(Label, :depth)`, and `fieldnames(Item)` with the abstract type `Item`.
- **A struct without its type parameters has the fields of its definition,** as in Julia: `fieldnames(Box)`, `fieldcount(Box)` and `hasfield(Box, name)`, also for `Pair{Int}` of a `Pair{S,T}`. In `fieldtype(Box, name)`, a type parameter stands
  for its limit: `Any` for `value::T`, and `Item` for `value::A` with `A<:Item`. A type such as `Vector{T}` gives `Vector` when its open type parameters have the names, the limits and the order of the definition of `Vector`.
  Julia writes each other type of a field with a `where`, such as `Union{Nothing,T} where T`. This is no value in the language yet, so the call has an error, and a run ends when only it knows the type.
- **A symbol in the text beside its struct is a use of the field.** `getfield(label, :size)` with `label::Label` is `label.size`, and `hasfield(Label, :size)` is `true` already when the function compiles. A new name of the field is
  the new name in such a symbol, and `uses` finds it. When the struct loses the field, each such use has an error, also in `hasfield` and `isdefined`.
- **A symbol without a known struct,** as in `getfield(item, :size)` with `item::Item`, keeps its name, and finds the field as [`item.size`](#a-field-of-a-value-of-an-open-type) does. `hasfield(Label, :depth)` is `false` when `Label`
  never had such a field. The symbol becomes a use of the field when `Label` gets one.
- **A name that is a value,** as in `getfield(label, name)`, names no field in the text. The run looks for the name among the names of now. So a new name of a field compiles nothing, and repeats the tests that looked for a field in this
  struct by the old or by the new name, or asked for all names.
- **The type of `getfield(value, name)`** is the type that all fields of the struct have, or the one of their types that has the values of all others, or `Any`. When only the run knows the struct, it is `Any`.
- **`setfield!` changes no number.** `setfield!(counter, :total, 1.0)` throws a `TypeError` for a field of the type `Int`, and `counter.total = 1.0` writes `1`. When the compiler knows both types and they do not fit, the use has an error.
- **The names of the parts of a tuple are their numbers.** `fieldnames(Tuple{Int,String})` is `(1, 2)`, also when only the run knows the tuple.
- **`fieldnames(typeof(value))` with a value of an open type has the type `Tuple{Vararg{Union{Int,Symbol}}}`,** because only the run knows how many names there are, and whether they are symbols or numbers. So `name` in
  `for name in fieldnames(typeof(value))` has the type `Union{Int,Symbol}`, as in Julia, and the loop takes a tuple too. `propertynames(value)` has the type `Any`, because an own method can give another value.
- **A name can have an open type,** as `name` in this loop, or `step.name` with `name::Any`. Each function of this section and of the next one takes it. For another value than a name, and for a number where Julia takes only a symbol, the call throws the
  exception of Julia: a `TypeError` from `getfield`, `setfield!`, `isdefined` and `fieldtype`, and a `MethodError` from `hasfield`, `hasproperty`, `getproperty` and `setproperty!`.
- **What the language does not have ends the run,** and no `catch` takes the end, as for [a use of a field](#a-field-of-a-value-of-an-open-type): a field that only Julia has, such as `size` of an array; a `setfield!` of a struct that can not
  change, where Julia throws an `ErrorException`; and a struct with two fields of the name.
- **`getfield(value, name)` of a field without a value** throws an `UndefRefError`, as `value.size` does.
- **`getfield`, `isdefined` and `fieldtype` also take [the number of a field](#a-field-by-its-number).** So does `setfield!`, when the number has an open type.
- **A `Task`, a `Base.Condition`, an `IOBuffer` and an `IOContext` are refused,** because Julia has other fields there: `task.state` calls a method, and `hasfield(Task, :state)` is `false`.
- **`fieldtype(T, name)` has the type `Type`** when only the run knows the type of the field, because this type can be `NamedTuple` or a union.
- **`fieldtype` takes no exception of the language,** because some of their fields have another type in Julia: `msg` of an `ArgumentError` is an `AbstractString` there.
- **The condition of a struct** takes `list.count` and `isdefined(list, :count)`, and no `getfield(list, :count)`.

### The variables of a closure as its fields

A closure has a field for each variable from outside that it uses, as in Julia. The fields stand in the order of their names, and the text of the closure does not matter for this order:

```julia
function make_step(size::Int, title::String)
    return step -> string(title, size, step)
end
```

`fieldnames(typeof(make_step(3, "a")))` is `(:size, :title)`, and `getfield(make_step(3, "a"), name)` with the value `:size` of `name` is `3`. So a program that goes through the fields of each value also goes through a closure.

- **All functions of this section and of the next one take a closure,** but for `fieldtype` and `setfield!`. `getproperty(value, name)`, `propertynames` and `hasproperty` take one too. A function with a name has no field, and a type parameter is none.
- **When the compiler knows the closure,** `step.size` is the variable, with its type. `getfield(step, name)` has the type `Any`.
- **Julia keeps a variable in a `Core.Box` when it can get another value after the closure is made.** The field then has the box, which is no value of the language. The names and `isdefined` have such a variable, and a read of it ends the run. When the
  compiler knows the closure, `counter.count` is an error. Julia has a box for these variables:
  - more than one place of the text gives it a value, such as `x = 1` and later `x = 2`. The value that a call gives an argument does not count;
  - the only place is in a branch or in a loop, and the closure is outside of it;
  - it is a local function that uses its own name. This function is a field of itself.
- **Julia puts the block of a closure with keywords into a second function.** This function is the first field of the closure, and it has the variables that the block uses. So only a variable that a default value uses is a field of the closure
  itself: `(x; k = b) -> x + a + k` has two fields, the second function and `b`. The name of the second function has a number that Julia counts, and the language has no such name. So `fieldnames`, `propertynames` and a read of the first field end
  the run. `fieldcount`, `hasfield`, `hasproperty`, `isdefined` and a read of `b` give what Julia gives, and a read of `a` throws a `FieldError`.
- **A read of a variable that the closures of all passes of a loop [share](#closures-and-functions-as-values)** ends the run too, also where Julia has no box.
- **`fieldtype` takes no closure,** because the type of a field in Julia is that of the value, and here it is that of the variable. No `catch` takes the end of such a run.
- **No program can write a variable of a closure from outside.** In Julia, `setfield!` throws an `ErrorException`. Here the run ends.

### A field by its number

`getfield(value, 1)` gives the first field of a struct, and `isdefined(value, 1)` says whether it has a value. The number is an `Int`, and the fields count in the order of the struct:

```julia
function are_equal_parts(value::T, other::T)::Bool where {T}
    for index in 1:fieldcount(T)
        if getfield(value, index) !== getfield(other, index)
            return false
        end
    end
    return true
end
```

- **A number in the text beside its struct is the read of this field.** `getfield(label, 1)` with `label::Label` has the type of the first field and costs the same as `label.size`. Another order of the fields compiles the function again, and a new
  name does not. A number that the struct does not have is an error: ``Label has no field 3``.
- **For each other number, the run finds the field.** The result has the type that `getfield(value, name)` has. A wrong number throws a `BoundsError`, which a `catch` can take, and `isdefined` gives `false` for it.
- **A tuple gives its part:** `getfield(pair, 2)` is `pair[2]`, and `getfield(size, 1)` is the first part of a tuple with names.
- **A name of an open type can be a symbol or a number.** In `getfield(value, step.name)`, `isdefined(value, step.name)`, `setfield!(value, step.name, other)` and `fieldtype(T, step.name)` with `name::Any`, the run finds the field by its name for a
  symbol and by its number for an `Int`. Each other value throws a `TypeError`. The result of `getfield` has the type that a number gives.
- **A test that reads a field by a number that is a value** runs again after each new name and each new order of the fields of this struct.
- **What the language does not have ends the run,** as for a name: a field that only Julia has, such as the first one of an array.

## The functions that find a property

In Julia, `label.size` is the call `getproperty(label, :size)`. These functions take a value and never its type:

| Function | What it gives |
| --- | --- |
| `getproperty(value, name)` | what `value.name` gives |
| `setproperty!(value, name, other)` | the value that the field has after `value.name = other` |
| `hasproperty(value, name)` | whether `propertynames(value)` has the name |
| `propertynames(value)` | `fieldnames(typeof(value))`, but `()` for an array. A tuple with names gives its names, also when only the run knows them or the type of a part, and each other tuple gives the numbers of its parts |

All rules of [the section above](#the-functions-that-find-a-field-by-its-name) hold for them, with these differences:

- **`setproperty!` changes a number into the type of the field,** as an assignment does, and `setfield!` does not. `setproperty!(counter, :total, 1.0)` writes `1` and gives `1`. A value that does not change into this type throws a
  `MethodError`, and a number that does not fit throws an `InexactError`.
- **An array has no property.** `hasproperty(items, :size)` is `false` as in Julia, and `hasfield(Vector{Int}, :size)` is `true`.
- **A field without a value is a property.** `hasproperty(cell, :value)` is then `true`, and `isdefined(cell, :value)` is `false`.
- **`getproperty(task, :result)` is `task.result`.** With a name that is a value, a `Task` is refused.
- **Only a tuple without names has a property with a number,** as in Julia: `getproperty(pair, 1)` is `pair[1]`. For each other value, a number throws a `MethodError`, also when the struct has an own method, because that method takes a `Symbol`.
- **`propertynames(value, true)` also asks for the private names,** as in Julia. Only an own method can make a difference between the two.
- **A program can write methods of these four functions,** as the next section says.

## The own properties of a struct

A struct says with its own methods what `value.name` and `value.name = other` mean:

```julia
struct Document
    title::Cell
    size::Cell
end

function Base.getproperty(document::Document, name::Symbol)
    return getfield(document, name)[]
end

function Base.setproperty!(document::Document, name::Symbol, value)
    getfield(document, name)[] = value
    return value
end
```

`document.title` and `getproperty(document, :title)` then give what the cell holds.

- **The first argument has a struct or an abstract type of the program, and the second one the type `Symbol`.** Each other form is refused. In Julia, `getproperty(document::Document, name)` is ambiguous with the method of Julia, and each use of
  it throws a `MethodError`.
- **The method that fits best runs,** as in each call. So a struct can get its method from the abstract type above it.
- **The compiler makes a code of the method for each name that the text of a use has.** The name is a constant there. So `document.title` has the type that the method gives for `:title`, and code behind a test such as `name === :selection` costs
  nothing for another name. A small method and the small functions that it calls are copied into the function that has the use.
- **The written result type `Any` of a method** says only that different names give different types. `document.title` has the type of its own result all the same. A property that needs its own type first, such as `depth` with
  `return next.depth + 1`, has the type `Any`. Without a written result type, such a property is refused, as each function that calls itself.
- **A name that the struct does not have** can have a meaning, because the method decides it. When the method throws for this name in each case, the use is an error.
- **`setproperty!(document, :size, 5)` gives the result of the method,** as in Julia. The statement `document.size = 5` does not use it.
- **When no own `setproperty!` takes the new value,** the assignment changes the field itself.
- **These functions never use an own method:** `getfield`, `setfield!`, `isdefined`, `hasfield`, `fieldnames` and `show`.
- **`hasproperty` and `propertynames` have methods of their own.** An own `getproperty` does not change what they give: without an own method, they find the fields. `Base.propertynames(document::Document, private::Bool = false)` gives the names,
  as a tuple, an array or another value that a `for` takes. An own `propertynames` that asks a value inside it for its names needs no written result type. `hasproperty(document, name)` looks into what `propertynames(document)` gives, or calls an own `Base.hasproperty(document::Document, name::Symbol)`. Where only the run knows the
  struct, the run selects the method.
- **A `maintains` is refused** for a struct with one of these methods.
- **Where only the run knows the struct, the run selects the method,** as in each call with values of open types. `item.title` with `item::Item`, `getproperty(value, name)` and `value.title = other` call the own method of the struct. A plain struct
  gives its field, or changes it. Such a use has the type `Any`, because each struct can say something else about the name. A test such as `value isa Document` gives the use the type of its method again.
- **The run also selects the method of `setproperty!`** for a new value of an open type. When no own method takes the value, the assignment changes the field.
- **Two methods that fit such a use, where none accepts fewer types,** throw a `MethodError` in the run, and the compiler gives a warning at the use.
- **A test with such an open use runs again** when the method that it called changes, when its struct gets its first own method, and when it loses the last one.

## The exceptions of the faults

A `catch` takes the same exception as in stock Julia 1.14, with the same type and the same fields:

| Fault | Exception | Fields |
| --- | --- | --- |
| an index outside of an array, of a tuple or of a text | `BoundsError` | `a` is the array, the tuple or the text; `i` is `(6,)` for an array, and `6` for a tuple or a text |
| an index in the middle of a character | `StringIndexError` | `string`, `index` |
| a division by zero, and the smallest number divided by -1 | `DivideError` | |
| a number that does not fit into a type | `InexactError` | `func`: `:convert` when both types have the same number of bits, else `:trunc`, and for a float or for the type `Bool` the name of the type, such as `:Int8`; `args`: the type and the number, such as `(Int8, 300)` |
| `sqrt` of a negative number, a negative exponent of a whole number | `DomainError` | `val`, `msg` |
| `pop!` and `popfirst!` of an empty array, `Symbol` of a text with a byte 0, a loop with the step 0, a new array with a negative count, `fieldnames` and `fieldcount` of an abstract type | `ArgumentError` | `msg` |
| a read of an element without a value, in an array that `Vector{T}(undef, count)` made; a read of [a field without a value](#a-field-without-a-value) | `UndefRefError` | |
| a read of [a variable without a value](#a-variable-that-has-a-value-only-on-some-paths) | `UndefVarError` | `var`; `scope`: `:local` |
| `Char(n)` of a number that is no code point | `Base.CodePointError{UInt32}` | a program can not name this type |
| `Int(c)` of a character whose bytes are not UTF-8 | `Base.InvalidCharError{Char}` | a program can not name this type |
| a call that selects its method and finds none, or two without a winner; a keyword that the selected method does not have | `MethodError` | `args`: the values of the call |
| a call of a value that is no function, or of a function that does not take these values | `MethodError` | `args`: the values of the call |
| a value that does not change into the type of its place | `MethodError` | `args`: the type of the place and the value, such as `(Int64, "a")` |
| `value::Type` with a value of another type | `TypeError` | `func` is `:typeassert`, `context` is `""` |
| a `setfield!` with a value that has not the type of the field | `TypeError` | `func` is `:setfield!`, `context` is `""` |
| a value of a keyword that does not fit the type of the keyword | `TypeError` | `func` is `Symbol("keyword argument")`, `context` is the name of the keyword |
| a value of an `invoke` that has not the written type | `TypeError` | `func` is `Symbol("invoke: argument type error")`, `context` is `""` |
| a type in braces that is outside of the limit of its type parameter, such as `Bag{kind}` for `struct Bag{T<:Item}`, when only the run knows `kind` | `TypeError` | `func` is the name before the braces, such as `:Bag`, `context` is the name of the type parameter |
| a call that gives no value for a keyword without a default value, when the program selects the method | `UndefKeywordError` | `var` |
| a field that the type of the value does not have | `FieldError` | `type`, `field` |
| a C function or its library that the system does not have | `ErrorException` | `msg` |
| `parse` of a text without a number of the type | `ArgumentError` | `msg` |
| `parse` of a whole number that does not fit into the type | `OverflowError` | `msg` |
| a call that needs more than the stack of 8 MB | `StackOverflowError` | |
| a broken `requires` or `provides`, or a value of a struct that breaks its `maintains` | `ConditionError`, a type of the language that stock Julia does not have | `kind`: `:requires` when the caller is wrong, `:provides` when the method is wrong, `:maintains` when a method leaves a broken value; `value`: what the method gave when the condition names it, the broken value for `:maintains`, else `nothing` |

- **`i` and `args` hold the values of the program with their types:** `Int8(UInt32(300))` gives `(Int8, 0x0000012c)`. `a > b` gives `(b, a)`, because Julia calls `isless(b, a)`. So does `a >= b`.
- **Where `i` and `args` differ from Julia:**
  - The index of a text is always an `Int`. `text[0x09]` gives `9`, and Julia gives `0x09`.
  - A call with keywords gives the values before the `;`. `draw(1; size = 2)` gives `(1,)`, and Julia gives `((size = 2,), draw, 1)`.
  - `round`, `div`, `fld` and `cld` give the values of the program. Julia adds a `RoundingMode`.
  - A value of an open type for a place of the type `Union{Nothing,Int,String}` gives this type, and Julia gives `Union{Int64, String}`. A place of the type `Union{Nothing,Int}` gives `Int64`, as in Julia.
- **Some fields are not in the language yet:** `f` and `world` of a `MethodError`, because the exception does not hold the called function, and `expected` and `got` of a `TypeError`, which hold tuples for an
  `invoke`. The compiler refuses to read them. The print of a `MethodError` shows only `args`: `MethodError((1, "a"))`. `showerror` writes
  [the text of Julia](#the-text-of-an-exception) for all exceptions.
- **A program can make a `BoundsError`,** such as `BoundsError(items, (5,))`. It can not make an `InexactError`, whose method takes any number of values, or a `MethodError`.
- **The print of a `TypeError` can name the types of a `Union` in another order than Julia,** as each print of a union does, and it keeps a type below another one of them. The order of Julia depends on the names and the
  fields of the types, and a server shows a kept result with the names of now.
- **What no `catch` takes:** full memory, the time limit, and a run in which each task waits. A broken
  declaration ends the run too, because the program then states a wrong fact about itself. A full stack inside a function of a C library ends the run
  ([runtime.md](../runtime/runtime.md#a-full-stack)). In a test, [a form that Giulia does not have yet](#a-form-that-giulia-does-not-have-yet) also ends the run.
- **A `try` always takes a full stack of its body.** Stock Julia does not count a full stack as a throw of a function. So it removes the `catch` of a call
  that can throw nothing else, and the exception goes to the `try` before it. Stock Julia also warns that a full stack can damage its own state.
- **A `ConditionError`** has no `msg`, and `showerror` writes its two fields. The reason of a run that it ends names the condition and the method with the names of now, also
  after a `rethrow()`. Only a broken condition makes one: a program can not call `ConditionError(...)`. A run checks the conditions of its safety level,
  so a program must not use this exception to find its way: at level 0 the same call throws nothing.
- **`catch_backtrace()`** gives the calls that waited at the throw that its `catch` took. A `rethrow()` and the end of a `finally` keep these calls. In stock Julia the value is a vector of
  machine addresses, which differ from run to run. Here it is closed: a program can keep it, pass it on, and print it as `Base.Backtrace()`, and it can not name its type. The answer of
  `giulia evaluate` shows the calls of such a value ([instance.md](../runtime/instance.md#a-request-takes-effect-completely-or-not-at-all)), and [`showerror`](#the-text-of-an-exception) writes them into a text.

### A form that Giulia does not have yet

A run can come to a form that Julia has and that Giulia does not have yet. Some examples are an operation of two types that only Julia has, the exponent of a float outside of -4096 to 24576, a use of the result of a called value that gave none, some uses of
[a field of a value of an open type](#a-field-of-a-value-of-an-open-type) and of [the functions that find a field](#the-functions-that-find-a-field-by-its-name), and a name that no part of a tuple has ([Tuples with names](#tuples-with-names)).

- **In a test, in `giulia run`, and in a request to an instance, such a form ends the run,** and no `catch` takes the end. Otherwise the program could go another way than in Julia, and nobody would see it. Where this document says that no `catch` takes the end of a form that is not in the
  language, it means these runs.
- **In an executable, it throws a `MissingFormError`.** This is a type of the language that stock Julia does not have. A `catch` takes the exception, a `finally` runs, and `showerror` writes the text that ends a test. Without a `catch`, the program ends with this text and the exit code 1.
- **The field `msg`** has the text. A program can read it and can ask `exception isa MissingFormError`. It can not make such an exception as a value.
- **The text always goes to the error output of the program,** also when a `catch` takes the exception ([executable.md](../runtime/executable.md#a-form-that-giulia-does-not-have-yet)).
- **`stop_at_missing_form(text)` is for the converter.** The converter writes it as the body of a method of Julia that it can not write in the language. The call stops exactly as a missing form does, with the text as the reason: a test ends, and an executable
  throws a `MissingFormError` and writes the text to its error output. A program that a person writes uses `error(text)`, which a `catch` takes in a test too.
- **The facts of a method** do not name this exception, as they do not name a full stack. So a method that declares `!throws` keeps its declaration.

```julia
function run_operation(operation::Function)
    try
        operation()
    catch exception
        println("The operation failed: ", sprint(showerror, exception))     # the program goes on, also after a missing form
    end
end
```

## The line `precompile`

A line names the types of a call. The method that such a call selects is the one for which the line asks a code of its own
([decision 263](../../design/architecture-decisions.md#263-a-line-of-the-text-names-the-types-for-which-a-method-has-a-code-of-its-own)):

```julia
mutable struct Cell{T}
    value::T
end

function peek(cell::Cell{T}) where {T}
    return cell.value
end

precompile(peek, (Cell{Any},))           # one type in the list has a `,` after it
```

- **The line makes the program faster and changes no result.** A call whose types only the run knows selects `peek`. For a `Cell{Any}`, it then runs the code for this type, which does not ask for the type again. For
  each other type, it runs the general code of the method ([machine-code.md](machine-code.md#the-exact-codes-and-the-general-code-of-a-method)).
- **The type parameters choose the code.** For `put(cell::Cell{T}, value) where {T}`, the line `precompile(put, (Cell{Int}, String))` gives the code to each call with a `Cell{Int}`, whatever the type of `value` is.
- **At most 256 lines give one method a code.** The lines behind them, in the order of their names, get a warning and give none.
- **A line for a tuple in the place of a type parameter** gives one code for all tuples, as `precompile(wrap, (Tuple{Int,Int},))` for `wrap(value::T) where {T}`. When the program runs, the selection of a method knows a tuple
  only as `Tuple` or `NamedTuple`. So a method that uses `T` for more than the type of an argument, as in `T[value]`, runs its general code for the tuple, and the line has a warning. `precompile(peek, (Cell{Tuple{Int,Int}},))`
  gives the code for its type, because the types in the braces of a struct are known.
- **An error of the method** blocks the line, as it blocks each caller of the method.
- **A line for types with which a step of the method can not work** has a warning, as `precompile(measure, (Cell{Int},))` when `measure` calls `ncodeunits(cell.value)`. A call that selects its method in the run then keeps
  the general code, which throws the exception of Julia.
- **A line for a method without type parameters** is right and changes nothing, because such a method has only one code.
- **Each type is one that a value has itself,** such as `Int`, `Dot` or `Cell{Any}`, and no type above it, such as `Any`, an abstract type, a union or `Cell`. An argument that the method declares as `Any` needs
  such a type too: `precompile(put, (Cell{Int}, String))`.
- **The first value is a function of the program, a struct, or a function of the language whose methods a program can write,** such as `getindex`. A line without a method that fits is an error.
- **The printer keeps the line in one line,** also when it has more than 100 letters, so a changed list of types is one changed line.
- **In stock Julia** the same line compiles the method before its first call. For most lines that are an error here, Julia gives `false` and says nothing, or it stops because a name is missing.
- **Julia is less strict in one case.** It takes an open type such as `Any` when only one exact type fits the method there. Here, write this exact type. The error names it, and the line with it is right in both
  languages:

  ```julia
  function swap(cell::Cell{T}, value::T) where {T}
      return value
  end

  precompile(swap, (Cell{Int}, Any))     # Julia takes it. Here: no value has the type Any itself, so no call has this list; write Int, the only type that fits the method here
  precompile(swap, (Cell{Int}, Int))     # right in both languages
  ```

  So each line says the exact types of the call.
- **For an argument that is a function,** write `typeof(name)` with the name of a function that is a value, as in Julia. A method that declares `::Function` has one code for all functions, also for a closure:

  ```julia
  function increase(value::Int)
      return value + 1
  end

  function apply(compute::Function, cell::Cell{T}) where {T}
      return compute(cell.value)
  end

  precompile(apply, (typeof(increase), Cell{Int}))     # also for `apply(value -> value + 2, cell)` with a `Cell{Int}`
  ```

  When the function stands in the place of a type parameter, as in `show(compute::F) where {F}`, the code is only for this function. The line belongs to the method that wins for its types, so with a method
  `apply(::typeof(increase), …)` beside this one, the line is for that method.
- A list can not name the type of a closure, the type of a `Val`, such as `Val{1}`, or a keyword. So a method that needs a keyword can not have a line yet, and its error names the keyword.

## The check of the condition of a struct

A run at the safety level 2 checks each value that a method makes or changes against the `maintains` of its struct
([decision 175](../../design/architecture-decisions.md#175-a-run-at-level-2-checks-the-condition-of-a-struct-where-a-method-ends-or-calls)):

```julia
mutable struct List
    items::Vector{Int}
    count::Int
end
maintains(List, list -> list.count <= length(list.items))

function add!(list::List, item::Int)
    list.count = list.count + 1          # the condition is false here, and true again after the next line
    push!(list.items, item)
    return list.count                    # the check runs at the end of the method, before the `provides`
end

function drop!(list::List)
    pop!(list.items)                     # the run ends at the end of the method:
    return length(list.items)            # `drop!(List)` broke `list.count <= length(list.items)` of `List`, with list = List([1], 2)
end
```

- **A call that makes a value** checks it at once: `List([1], 2)` ends the run in the method that calls it. A `new` that [leaves a field empty](#a-field-without-a-value) counts as a change of the value: the check runs at the end
  of the method, after the method filled the field. A condition such as `!isdefined(list, :items) || list.count <= length(list.items)` holds for the empty value too.
- **Each other step** is one of those that [`explain --facts`](../server/server.md#the-steps-that-can-break-the-condition-of-a-struct) gives. The check runs at the end of the method with the step.
  A step through [a field that the run finds](#a-field-of-a-value-of-an-open-type), as `value.count = 5` with `value::Any`, counts too, for each struct whose condition reads a field with this name. A method that
  only gets the array, as `clear!(list.items)`, has no check, and the method that gave the array to it has one.
- **A call of a method also checks the values that the method before it changed,** because a method gets no value with a broken condition before the run named it. In `add!`, a call `show(list)` between the two
  steps ends the run: the value is broken there. The same holds for a call that gets the list inside another value, as `show((1, list))` or a closure that uses the list. A call that gets only `list.items` or
  another list can stand there, and so can an operation that the language computes, as `push!(lists, list)`.
- **A `catch` checks the values of the methods that the exception left,** because the program can still use them. A `finally` lets the exception through and checks nothing, so it can make a condition true again.
- **A `catch` ends the error about its value.** The run names a broken value one time. After a `catch` took the error, no later call and no end of a method says it again, until a method changes the value again. So
  a method can then get this value while its condition is false. A change counts when the method assigns a field of the value or reads the array from it again, as in `pop!(list.items)`. A change through a variable
  that got the array before the `catch` does not count.
- **A task checks its own values,** each at the end of its method. When an exception leaves the function of a task, the run checks the values as a `catch` does. A method that waits, as with `yield()`, `wait` or `fetch`,
  checks nothing there, and neither does the start of a task. So another task can read a value whose condition is false: a method must not wait while it breaks the condition of a value that another task uses.
- **The exception** is a `ConditionError` with the kind `:maintains` and the broken value. An exception of the condition itself, such as the `BoundsError` of `queue.items[queue.first] > 0`, goes out of the method as it is.

- **A method with type parameters has the same check for each type.** When only the run knows the type of the value, its [general code](machine-code.md#the-exact-codes-and-the-general-code-of-a-method) makes the check. The
  compiler does not show there that the condition only reads, because the methods that the condition calls are not known.

## Macros

A program can hold a macro, its calls and a `quote`. No macro runs yet. [The plan of the macros](../../../plan/pending/the-macros-are-a-program-of-their-own.md) says what comes next.

```julia
macro wrap_at end

macro wrap_at(limit, target)
    name = get_name(target)
    return quote
        function $name(position::Int)
            if position == $limit
                return 1
            end
            return position + 1
        end
    end
end

@wrap_at 100 function wrap end
```

| Form | What it is |
| --- | --- |
| `macro wrap_at end` | the line of a macro, as `function wrap end` for a function |
| `macro wrap_at(limit, target) … end` | a method of a macro. It has the arguments of a function, but no keywords and no result type. |
| `@wrap_at 100 wrap`, `@wrap_at(100, wrap)` | a call. It stands between the definitions, as a statement, or as a value. The two forms have one tree. The printer writes the first one for a definition and for a statement, and the second one for a value. |
| `quote … end`, `:( … )` | a piece of code as a value. As in Julia, `:(name)` is the symbol `:name`, `:(1)` is the number itself, and `:(begin … end)` and `:(a; b)` are `quote … end`. |
| `$name`, `$(f(x))`, `$(list...)` | in a `quote`: the code that a value of the macro holds, or each element of a list. It can stand at each place of a name, as in `function $name(x::$type)`. |

- **The name of a macro starts with `@`,** so a macro and a function can have one word. A macro can not have the name of a macro of Julia, such as `@show`.
- **The parts of a call and the code of a `quote` are code for a macro.** So they can hold what a function can not: a definition, a value as a statement, a constant whose value is an operator, a field with a default value,
  and a text before a field. The rules for the paths of a function, such as "a variable has a value on each path", do not hold there.
- **The value of a `$` is code of the function around the `quote`.** The rules of this function hold for it.
- **A form that a reader can misunderstand is an error,** and the error names the clear form. Examples are `@m a -b`, which has two parts in Julia, and `@m a, b`, which has one part there. A text above a statement is an error too,
  because Julia reads it as a call of its macro `@doc`.
- **A `quote` stands in no other `quote`,** and the code in a text of a `quote` holds no `$` with a value of the macro.
- **Code for a macro has the short forms of Julia too,** such as `a < b < c`, `total += 1`, `2x` and `for i in a, j in b`. The macro gets the long form. A value that this form uses two times runs one time, also when it is the value of
  a `$`. Two forms are errors, because only the macro knows what they do: an update whose place is a `$`, as `$name += 1`, and a `$` or a macro call as a statement in a loop with more than one variable.
- **A definition stands directly in the code for a macro,** as a part of a call, in the `begin` block that is a part, or in the code of a `quote`. In each block in this code, such as the one of
  `y = begin … end`, `function f(x) … end` is a function in another one, as in the code of a function, and a `struct` or a `const` is an error.
- **`f(x) = x` in code for a macro is a function in another one,** also directly in the code. Write a definition as `function f(x) … end`. In a struct, a method can have both forms.
  Julia gives a macro another tree for each form, so `show` and `save` keep the form of the text, also that of `f(x) = begin … end` with many lines.
- **A function without a name keeps its form there too:** `x -> value`, `x -> begin … end`, `function (x) … end` and a `do` block are four trees for a macro. `show` writes `x -> return value` in parentheses, because
  Julia reads `x -> return value, other` as the return of a tuple.
- **Some other forms do not stay as they were written.** `show` and `save` write them in another form with the same meaning, and Julia gives a macro another tree for it. So a macro that looks at the form can do something else in Julia
  after a `save`. This is a known difference:

  | Written | Printed |
  | --- | --- |
  | `@m f(x::Any) = x`, and a field `x::Any` | `@m f(x) = x`, and `x` |
  | `@m f(a, k = 1)` | `@m f(a; k = 1)` |
  | `@m (; a = 1)` | `@m (a = 1,)` |
  | `@m Union{Int,Nothing}` | `@m Union{Nothing,Int}` |
  | `@m div(x, 2)`, `@m rem(x, 2)` | `@m x ÷ 2`, `@m x % 2` |
  | `@m (a + 1) + b` | `@m a + 1 + b` |
  | `@m :(1)` | `@m 1` |
  | an `else` that holds only an `if` | `elseif` |
  | `@m @async let … end`, `@m @async g(x) = …` | the same code in `@async begin … end` |

- **A program can read code from a text** with [`parse_code`](../parser/parser.md), which gives the tree of the code as a value.

## What the compiler says about a text that it rejects

The parser knows the syntax of Julia so far that it finds the end of each construct. So a construct outside the language gives a message at its
place, and the definitions after it are read. An error belongs to one definition. A definition that needs one with an error is *blocked*: it has
no error of its own, and it can not run. A call of a method with keywords or default values goes to a slot that the compiler makes from the
definition, and a function that makes such a call is blocked by the definition of the method. A call that leaves out a default value can fit two
methods when the value is there. This error stands at the first line of the method with the default value, as `without scale: the call …`, and only
when a call leaves the value out. In the same way, a function whose call can select the default constructor of a struct with an error is blocked by
the struct. A function that has `f` as a value is blocked by each method of `f` with an error. An error in `(::AtLeast)(Int)` blocks each function
that puts an `AtLeast`, or a value that holds one such as a `Vector{AtLeast}`, into a place of an open type, because a call of the value there can
reach the method.

Nobody knows the types of the values behind a blocked call. So a blocked definition gets an error of its own only when the error holds for each type that
these values can have. In this text, only the line `take_name(1)` gets one, and `items[2:end]` can be a list for the checker, although it does not
know the type of `2:end` there:

```julia
function count_rest(items::Vector{Item})
    broken()                     # `broken` has an error
    take_name(1)                 # there is no take_name(Int); take_name exists as take_name(String)
    return count(items[2:end])   # no error
end
```

- **An error can come later.** When `broken` is right again, the definition can get errors that nobody could know before.
- **Code behind a call that never comes back** has the errors of code that runs while this call is blocked.

| Message | When |
| --- | --- |
| `this is not in the language` | a construct of Julia that the language does not have, such as a second `;` in the arguments or a `;` with no keyword after it |
| ``the default value makes a second method f(Int)`` | a default value that gives a method with the types of another method of the function |
| ``draw(String) has no keyword weight`` | a keyword of a call that the method does not have |
| ``the keyword size of draw(String) needs Int, the call gives Float64`` | a value of a keyword that does not fit the type of the keyword |
| ``add_line!(Shop) gives no value; a block of lines gives a value only with `return` `` | a use of the result of a function that gives none |
| ``visit(Vector{Int}, Shape) gives no value; a method that can fit has no `return` with a value`` | a use of the result of a call with a value of an open type, when one of the methods that can fit comes back without a value |
| ``draw(String) needs the keyword size`` | a call that gives no value for a keyword without a default value |
| ``the keyword size needs Int, color gives Float64`` | a default value of a keyword that does not fit the type of the keyword |
| ``area(Box) has no keyword weight; area(Circle) has no keyword weight`` | a call that selects its method when the program runs, and that always throws for each method that can fit: the errors of all of them |
| ``a condition of a method with keywords is not in the language yet`` | a `requires` or a `provides` of a method with keywords; a `declares` there gets ``a `declares` of a method with keywords is not in the language yet`` |
| `` `terminates` is no fact that a method can declare`` | a `declares` with a word that names no fact with a declaration. The words are `same_result` ([decision 140](../../design/architecture-decisions.md#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one)), `!outside_effect` and `outside_effect` ([decision 122](../../design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)), `!writes` and `writes` ([decision 123](../../design/architecture-decisions.md#123-a-method-declares-what-it-changes-and-the-declaration-counts-where-the-compiler-can-not-say)), `ends` ([decision 138](../../design/architecture-decisions.md#138-a-method-declares-that-it-ends-with-a-measure-and-a-condition-calls-only-methods-that-end)), `!throws` and `throws` ([decision 152](../../design/architecture-decisions.md#152-a-method-declares-which-exceptions-can-leave-it-and-the-run-ends-where-another-one-is-thrown)), `!makes` ([decision 160](../../design/architecture-decisions.md#160-a-summary-says-whether-a-call-makes-a-value-and-what-keeps-an-object-of-an-argument)), and `makes` ([decision 191](../../design/architecture-decisions.md#191-a-method-declares-how-deep-its-calls-go-and-how-many-bytes-a-call-makes)) |
| ``a method can not declare that its result is fresh, because a wrong declaration breaks the memory; the compiler finds this fact itself`` | `declares(fresh_result)` ([decision 170](../../design/architecture-decisions.md#170-a-summary-says-whether-the-result-of-a-call-is-new-and-whether-only-the-caller-has-it)) |
| `` `!outside_effect` takes no value`` | a value after a word that is not `writes`, `ends`, `throws` or `makes` |
| `` `ends` takes a measure or a depth, as in `declares(ends(measure = count))` and `declares(ends(depth = 50))` `` | an `ends` without a value, with a value of another name, or with more than one value. A measure of another type gets ``the measure needs Int, the value gives Bool`` |
| ``the depth is a number from 1 to 1000000, or a constant with such a number`` | another number, or an expression such as `depth = 2 * count`. A caller reads the depth, and a number that depends on an argument says nothing to it. A depth of another type gets ``the depth needs Int, the value gives Bool`` |
| `` `makes` takes the most bytes that a call can make, as in `declares(makes(bytes = 8 * length(items) + 48))` `` | a `makes` without a value, with a value of another name, or with more than one value. Bytes of another type get ``the number of bytes needs Int, the value gives Float64`` |
| ``the number of bytes is above 0; a method that makes no value declares `!makes` `` | a number or a constant that is 0 or less. The run compares the value of another expression, also when it is below 0 |
| ``a number of bytes keeps `!writes` of `condition`, and `pop!` changes items`` | bytes that break the rule of a condition. They can not call a method of the cycle of calls of their method, as a measure can not |
| ``a value of Shape can be no struct with a field width`` | a field of a value of an open type, when no struct below the type has it. For a value that can have each type, it is the warning ``no struct of the program has a field width, so only a tuple with names can have it`` |
| ``the use holds the field ~size of one struct, and shape gives Shape; test the value with `isa` first, or write the name without its number`` | a use of the field of one struct, when an edit gave its object an open type |
| ``a `while` declares only `ends` with a measure, as in `declares(ends(measure = count))` `` | a `declares` at the start of a `while` with another word, or without exactly one value with the name `measure` ([decision 139](../../design/architecture-decisions.md#139-a-while-has-a-measure-of-its-own-at-the-start-of-its-body)) |
| ``a measure can not call count_nodes(Int), which is in the cycle of calls of the method`` | a measure of a method that calls a method of the cycle of calls of its method. The run computes the measure before it compares it, so such a call does not end |
| ``a `requires` keeps `ends` of `condition`, and the compiler can not say that this call ends: in walk!(Vector{Int}, Int), a `while` has no known last pass`` | a condition that calls a method that is not known to end: a method with a `while` without a measure, with a `for` whose body can change its array, with a C function without the pure declaration, with a call that selects its method when the program runs, or in a cycle of calls that the measures and the depths do not cut. The error names this cause. A measure gets ``a measure keeps `ends` of `condition`, and …`` |
| ``a `declares` holds facts, and the values of a fact stand in parentheses after it, as in `declares(!outside_effect, throws(NotFound), ends(measure = count))` `` | another value in the place of a fact, such as `declares(a > 0)`, which can be a `requires`, and a value outside of the parentheses of its fact, such as `declares(ends, measure = count)` |
| ``a fact without a value has no parentheses, as in `declares(!writes)` `` | `declares(ends())` |
| `` `!ends`: a `!` says that something can not happen, so it stands only before `outside_effect`, `writes`, `throws` and `makes` `` | a `!` before another word, in a `declares`, in a `keeps` and in a set of restrictions |
| ``a value of a fact without a name stands before each value with a name, as in `declares(writes(counter))` `` | a value without a name after a value with a name |
| `` `writes` names what the method can change, as in `declares(writes(counter))` `` | a `writes` without a value; a value with a name there gets ``a value of `writes` has no name`` |
| `` `writes` names an argument, or a field of a struct, as in `declares(writes(counter, Shape.size))` `` | a value of `writes` that is another expression, such as `counter.total` or `1 + 2` |
| `` `throws` names the types of the exceptions that can leave the method, as in `declares(throws(BoundsError))` `` | a `throws` without a type; a value with a name there gets ``a value of `throws` has no name`` |
| ``the argument limit holds no value that can change`` | an argument of `writes` with a type such as `Int` |
| ``Box is no `mutable struct`, so its fields can not change`` | a field of `writes` whose struct can not change |
| ``this assignment changes counter, and the method declares `!writes` `` | a step that changes an object of an argument in a method that declares `!writes`. A function of the language gets `` `push!` changes values, and … ``, and a call gets ``add_zero!(Vector{Int}) can change values, and …`` |
| ``this assignment changes counter, and the `writes` of the method does not have it`` | a step that changes an object or a field that the `writes` of the method does not name |
| ``this call of C changes bytes, and the method declares `!writes` `` | a `ccall` that gives C an array or a `Ref` of an argument, in a method that declares what it changes |
| `` `GC.gc` changes the memory of the run, and no `writes` can have it`` | a step that changes the memory of the run in a method that declares what it changes |
| ``a `requires` keeps `!writes` of `condition`, and this call can change values: in add_zero!(Vector{Int}), `push!` changes a value`` | a condition with a step that writes, or that calls a method that writes. The step itself gets ``…, and `pop!` changes values`` |
| ``a `requires` keeps `!writes` of `condition`, and the compiler can not say what this call changes: …; the function `describe` can keep `!writes`, or get_total(Vector{Shape}, Counter) can declare `!writes` `` | a condition that calls a method about which the compiler can not say what it changes, because a call in it selects its method when the program runs. The end of the message says what helps: a word that the function of this call can keep, or one that the called method can declare. For the other fact it is ``… keeps `!outside_effect` of `condition`, and the compiler can not say whether this call has an effect outside of the program: …`` |
| ``…: it selects its method when the program runs; test each value of an open type with `isa` first, or write its type behind it`` | a condition, or a method with a `keeps`, with a call that has a value of an open type, and the function of the call is one of the language, which can have no set. For `a, b = value` and `f(value...)`, the text is ``…: it takes the elements with `iterate`, which selects its method when the program runs; …`` |
| ``a `requires` keeps `!writes` of `condition`, and this call can change counter: get_total(Vector{Shape}, Counter) declares `writes` `` | a condition that gives an object of an argument to a method that declares `writes` |
| ``the method declares the fact of `outside_effect` before this place already`` | a second declaration of one fact, in the same `declares` or in another one. `writes(counter)` and `!writes` are about one fact, and so are the two other pairs with a `!` |
| ``a method that declares `same_result` has no effect outside of the program, so it can not declare `outside_effect` `` | the two words in one method |
| ``a `keeps` stands only at the start of the body of a method, one time, after each `declares` and before each other statement, and outside of a function as the line of a function, `keeps(area, Algorithm)` `` | a `keeps` at another place, or a second one |
| ``write the restrictions of a function as `keeps(area, Algorithm, ends)`: its name first, …`` | a `keeps` at the top level without a name, or without a restriction |
| ``a `keeps` of a method with keywords is not in the language yet`` | a `keeps` in such a method |
| `` `condition` is a set of the language, so it can not be the name of a set`` | a set of the program with the name `condition` or `test`; a word such as `ends` gets ``… is a restriction of the language, …`` |
| ``there is no restriction and no set Algorithms`` | a name in a `keeps` or in a set that is no word of the language and no set of the program |
| ``Algorithm holds itself`` | a set that holds a set with this set in it |
| ``Algorithm is a set of restrictions, which has no value; name it in a `keeps` `` | the name of a set in an expression |
| `` `f(Shape)` keeps `exact_types` of `Algorithm`, and this call …`` | a step that breaks a word of the set of its method, or for which the compiler can not show the word. The error stands at this step. A word of the set of the function says so: ``… keeps `ends` of `Algorithm`, which the function `area` keeps, and …``, and a step of a default value too: ``…, and in the default value of `count`, …``. When the cause is in a method that the step calls, the error has the way to it: ``… and this call can have an effect outside of the program: write_line(Int) calls write_byte(Int), where `ccall((:putchar, LIBC))` has an effect outside of the program`` |
| ``… and this call keeps it only by a promise: read(Shape) declares `!writes` `` | a word that holds only by a `declares` in what the method calls. A `declares` of the method itself gets ``… and this `declares` is only a promise``, and a measure gets ``… and this `while` ends only by its measure, which is a promise`` |
| ``… and the compiler can not say that this call ends: odd(Int) is in the same cycle of calls`` | the word `ends` in a method of a cycle of calls |
| `` `objectid` of a value that can change can give another result each time, and the method declares `same_result` `` | a method that declares `same_result` and asks for the number of an array or of a `mutable struct`; a C function without the pure declaration, a read of the value of a `WeakRef`, and a call of a method that reaches one of the three get the same error |
| `` `ccall((:getppid, LIBC))` has an effect outside of the program, and the method declares `!outside_effect` `` | a C function without the pure declaration in a method that declares no effect; a call of a method with an effect gets ``report() can have an effect outside of the program, and …`` |
| ``this makes a value of the type `Vector{Int}`, and the method declares `!makes` `` | the first step that can make a value in a method that declares that it makes none. A value of an exact type in a place of an open type gets ``this puts a value of the type `Int` into a box, because its place has an open type, and …``, a shared variable gets ``this makes the box of a variable of the type `Int`, which a closure shares, and …``, a function of the language that takes memory gets `` `objectid` takes memory, and … ``, and a call gets ``get_parts(Page) can make a value, and …``. The read of a field of an open value gets ``the read of the field `size` can take memory, because the exact type of `item` is not known, and …; write the type of `item` `` |
| ``…, and the result can be or hold an object of an argument; when it is a number, write its type, as in `item.size::Int` `` | a method with `keeps(keeps_nothing)` whose result has an open type. The result of a variable gets no advice |
| ``a test keeps `!outside_effect` of `test` unless it declares `outside_effect`, and this call can have an effect outside of the program: in report(), `ccall((:getppid, LIBC))` has an effect outside of the program `` | a test that reaches a C function without the pure declaration, and has no `declares(outside_effect)`. A step of the test itself gets ``…, and `ccall((:getppid, LIBC))` has an effect outside of the program`` |
| ``write `*` between these two values; only a number stands directly before a name or a bracket, as in `2x` `` | a value right after a text, a bracket or a number with another sign before it, which Julia reads as a product, such as `(a)b`, `2true`, `- 2x` or `+(a, b)f(x)` |
| ``write a number with decimal digits, such as `16` or `1.5`, or a whole number of up to 64 bits as `0x1f`, `0b101` or `0o17` `` | a number such as `0x1.8`, `0b2`, `0x1fy` or one with more than 64 bits |
| ``write a digit after the point of a number, such as `1.0`, and no point right after a number`` | a point that Julia does not read as a part of the number, as in `1.+x` and `1.5.x` |
| ``write a digit behind `e-` or `f+` in a number, such as `1e-3`, or a space before the sign, as in `2f - x` `` | a number that ends with the sign of its exponent, as in `2e-x`. Julia refuses it too |
| ``the number does not fit into a `Float64` `` | a float that is too large for its type, such as `1e309`, and the same for `Float32` |
| ``a text has the form `"…"` or `"""…"""`, with …`` | a text with another sign after `\`, such as `"\0"` and `"\033"`, or with the character 0, such as `"\x00"` |
| ``write a space between `in` and the text after it`` | a text directly after `in` or after the name of a macro, as in `for letter in"$name"` and `@async"$name"`. Julia reads this text with the sign `$`, and not with the value of `name`. |
| ``write `\$` for the sign, or `$name` or `$(value)` for a value`` | a `$` in a text before another sign, such as `"5 $"`, `"$1"` or `"$end"` |
| ``write `$(name)` when another letter, a digit, …`` | a name in a text with a sign after it that Julia can read as a part of the name, such as `"$nameé"` |
| ``` `$(…)` holds one value``` | `"$()"`, `"$(a, b)"`, `"$(a; b)"` |
| ``write the comment outside of the text`` | a comment in the code of a text |
| ``no shell reads a command, so one of the signs `#{}()[]<>\|&*?;` needs quotes, …`` | such a sign in a command, as in `` `cat *` `` and `` `a \| b` `` |
| ``no shell reads a command, so write `$(homedir())` for the folder of the user, …`` | a `~` at the start of a word of a command |
| ``a quote in this command has no end`` | `` `echo 'a` `` |
| ``a command can not end with `\` `` | a `\` at the end of a command, also with a space behind it |
| ``a word of a command has no new line: …``, ``a command has only letters and spaces: …`` | a new line in quotes in a command, and a byte that nobody sees |
| ``the code of a value in a command has no backtick; …`` | a command in `$(…)` of a command |
| ``write one `\` before a backtick in a command`` | another count of `\` there, because Julia reads them in another way |
| ``a command has one backtick on each side`` | a command between three backticks |
| ``the text of a pattern holds no byte 0, …`` | a pattern with this byte in it, or with a `\` at the end of a line that ends with a carriage return |
| ``the flags of a pattern are letters behind the text, …``, ``the text of a change, such as `s"\1"`, has no flags`` | `r"a"I`, `r"a"2`, `s"a"i` |
| ``write a pattern as `r"[a-z]+"i` for `r_str` ``, ``write the text of a change as `s"\1"` for `s_str` `` | a call of the function of a literal |
| ``a pattern needs the method `Base.r_str(pattern::String, flags::String)`, …`` | a literal in a program without the library |
| `` `show` needs an `IO` first, as in `show(io, value)`, x gives Int`` | a value as the first value of `show` |
| ``a method of `Base.show` has two arguments, as in `Base.show(io::IO, label::Label)` `` | another count of arguments, or a keyword, in an own method of `show`, `print` or `showerror` |
| `` `showerror` needs 2 or 3 values, as in `showerror(io, exception)` and …`` | another count of values |
| ``write `IOContext(io, :key => value)` with one pair or more, …`` | another form of `IOContext`, such as a pair that is a value of its own |
| ``a key of an `IOContext` needs Symbol, the value gives String`` | a key that is no symbol, such as `IOContext(io, "limit" => true)` |
| ``the keys of an `IOContext` are pairs, as in `:limit => true`, or those of another `IO`, the value gives Int`` | a second value of `IOContext` that is no `IO` |
| `` `repr` takes only the keyword `context`, as in `repr(value; context = io)` `` | another keyword of `repr` |
| ``the `context` of a `repr` is an `IO`, as in …, or `nothing`, the value gives Bool`` | another value of this keyword |
| ``` `show` as a value takes an `IO` and one value, as in `show(io, value)`, and the call gives 3 values``` | another count of values in a call of `show` or `showerror` as a value |
| ``the second argument of a method of `Base.show` needs a struct or an abstract type of the program, …`` | a type of the language, `Function`, or a union with one of them at the second place |
| `` `println` has an effect outside of the program, and the method declares `!outside_effect` `` | a print in a method that declares `!outside_effect` or `same_result`; a call of a method that prints gets the error of a call of a method with an effect |
| ``a `requires` keeps `!outside_effect` of `condition`, and `println` has an effect outside of the program`` | a print in a condition |
| `` `print` gives no value, and another path or the type of the result needs one`` | `return print(…)` in a function that gives a value |
| `` `IOBuffer` takes a text or an array of bytes and no keyword `` | a keyword or two values in `IOBuffer(…)` |
| `` `parse` needs a type of numbers first, such as `parse(Int, x)` `` | another type, such as `Char`, a variable or a value as the first value of `parse` or `tryparse` in a program without the group `library/parse.gl` |
| ``a character has the form `'a'`, with one letter, with one of …`` | another form of character, such as `''`, `'ab'`, `'\0'` or `'\ud800'` |
| ``write an index as `values[index]`, …`` | another form of index, such as `values[1:2]` and `values[begin]` |
| `` `end` is the last index of the array or of the text right before the `[`, and …`` | an `end` in a closure in an index, or in `T[…]` |
| ``this array needs Int, "a" gives String`` | a value in `T[…]` that no number change and no [method of `convert`](#an-own-method-of-convert) brings to `T` |
| ``there is no method convert(Type{Label}, Int); the language changes only numbers, characters and values that have the type, …`` | a written call of `convert` that no method takes |
| `` `convert` needs a type and a value, …``, ``the first value of `convert` is a type, …`` | another form of the call |
| ``Int is a type, so this is an array with its elements, and no place for a value`` | `T[index] = value` with a type `T` |
| ``a symbol has the form `:name`, `:+` or `:(=)`, or `Symbol(text)` for each other text`` | another form of symbol, such as `:≤`, `:(.=)` or `:1` |
| ``the name of a field is no keyword and no sign: …`` | `getfield(value, :end)`, `setfield!(value, :+, 1)` |
| ``only a variable, a field or an element can get a value, as `name = value` `` | another place of an assignment or of an update, such as `f(a) += 1` and `(a, b) += (1, 2)` |
| ``write an assignment that gives its value here as `(name = value;)`, with a `;` `` | `f((a = 1))`, `[a = 1]`, `items[(a = 1)]` and `x = (a = 1), 2` |
| ``write `test ? value : other` with a space before and after the `?` and the `:` `` | `a? b : c` and `a ? b: c`, which Julia refuses too |
| ``the `:` of a `?` is missing`` | `a ? b` |
| ``one path gives Int, the other one gives String; …`` | `size = many ? 1 : "a"` |
| ``nothing uses this value; write `return` before it, or give it to a variable`` | `a + 1` or `page.width` in a line of its own, and `items[1]` there when it calls no method of the program |
| ``no path comes to the end of this block, so it gives no value`` | `x = begin … return 1 end`: the assignment never gets a value |
| ``this can never run, because no path before it continues`` | a statement behind a `return`, a `break`, a `@goto` or a throw, also in a block with a value; behind a `@label` with a jump, a path starts again |
| ``the function has no label again``, ``the function has another label again`` | a `@goto` without its `@label`, and two labels with one name |
| ``no loop, no `let` and no part of a `try` starts with a jump into it; …`` | a `@goto` in front of a loop, and its `@label` in the loop |
| ``no jump leaves a `try` or a `catch` with a `finally`; put the label into the same part`` | a `@goto` in such a `try`, and its `@label` behind the `end` |
| ``a `finally` block has no `@label`, as in Julia; write a loop`` | a `@label` in a `finally` |
| ``a `@label` is a statement of a function, and stands in no block that gives a value`` | `size = begin @label again; … end` |
| ``write `@label name` as a statement of its own, …``, ``write `@goto name` with the name of one label …`` | `@label(again)`, `@goto 1` |
| ``the test of a `while` holds no `break` and no `continue` of its loop; …``, ``the values of a `for` hold no `break` and no `continue`; …`` | `while (a && break; b)`, `for item in (a && break; items)` |
| ``a condition and a `declares` hold no block and no `?`; …`` | `requires((a; b))`, `provides(r -> a ? r : b)` |
| ``the default value of an argument assigns no variable, and this one assigns count; …`` | `area(box, size = (count = 1; count))`, and `box = other` in a closure or a list of the default value |
| ``the default value of an argument makes no variable; …`` | `area(box, size = let count = 1 … end)` |
| ``write a new variable of a `let` as `name = value`, …`` | `let items[1] = 2`, `let count += 1` |
| ``a new line or `;` is missing after the variables of a `let` `` | `let a = 1 b end` |
| ``write a new variable as `local name = value`, …`` | `local items[1] = 2`, `local count += 1` |
| ``the variable of the `local` is missing`` | `local` alone |
| ``a `local` is a statement, so write it in a line of its own`` | `x = local y = 1`, `f(local y = 1)` |
| `` `local x` makes a new variable of a function, a loop, a `let` or a `try`; …`` | a `local` behind an assignment of its name, a second one in the same block, one with the name of an argument, and one at the top of a request |
| ``a `local` without a value gives no value; …`` | `x = begin … local y end` |
| ``a name such as `_` keeps no value, so it has no type`` | `let _::Int = 1` |
| ``a loop with more than one variable gives `i` its value again in each pass; …`` | `i = 3` or `catch i` in `for i in 1:3, j in 1:2`, where `i` is not the last variable. A `local i` in the block makes a variable of its own, which can change |
| ``write `@inline` or `@inbounds` right before a method, a statement, a call or another operation, …`` | a mark at another place, such as before a struct, a field, a name, another mark or a `requires` |
| `` `@simd` stands only right before a `for` with one name, …`` | `@simd while`, `@simd for (a, b) in pairs`, and a loop with a `break` |
| ``write `Base.@propagate_inbounds` right before a method, in the same line`` | `@propagate_inbounds` without `Base.`, which Julia refuses too, and this mark at another place |
| ``write `@nospecialize` only at an argument of a method, …`` | `@nospecialize x` as a statement, at an argument of a closure or at a keyword in parentheses |
| ``a text stands only above a function, a struct, a type, a constant or a field, …`` | a text with a value, and a text above `maintains(…)` or `precompile(…)` |
| `` `≤`, `≥` and `≠` stand only between two values; …`` | `≤(a, b)`, `map(≥, items)` |
| ``write the value before `...` in parentheses, as `(a == b)...`; …`` | `(a == b...,)`, which Julia reads as `a == (b...)` |
| ``Julia takes a `where` behind the result type of a short method for a part of this type; …`` | `f(x)::Int where {T} = x` |
| ``Inf is a value of the language`` | a definition with the name of a value of the language, such as `const NaN = 1.0`, and a variable with such a name |
| ``` `round` needs 1 or 2 values, …``` | `round` with no value or with more than 2 values |
| ``` `round` takes only the keyword `digits` or `sigdigits` with one number, …``` | `round(x; base = 2)`, `round(Int, x; digits = 1)` |
| ``` `string` takes only the keywords `base` and `pad` with one value, …``` | `string(x; width = 2)`, `string(a, b; base = 2)` |
| ``` `string` takes the keywords `base` and `pad` only with a whole number, … gives …``` | `string(1.5; base = 2)` |
| ``the program has a method of `round`, so …`` | `round(x; digits = 2)` with an `x::Any`, in a program with a method `Base.round` that can take it |
| ``` `sqrt` needs a number, … gives …``` | `sqrt` or `round` of a character, a text or another value that is no number |
| ``` `+` needs two numbers, it gets Int and String``` | an operation with a value that is no number. `&`, `\|`, `xor`, `<<`, `>>` and `>>>` say ``needs two whole numbers`` |
| ``this is the function `div`, and `div` is a variable here; …`` | the sign `÷` or `%` as a value, such as `reduce(÷, items)`, in a function that has a variable with the name `div` or `rem` |
| ``the characters of a text can not change; make a new text`` | `text[index] = character` |
| ``write a macro as `macro name(argument) … end`, without a result type and without keywords, or its line as `macro name end` `` | a macro with a keyword or with a result type, or `macro name … end` without parentheses |
| ``write the call of a macro as `@name value other` or as `@name(value, other)` `` | a sign or a bracket behind the name of a macro or behind its last part, as in `@name[1]` and `@name - 1` |
| ``Julia gives a macro the values around this `,` as one tuple; write `@name(value, other)` for two values, or `@name (value, other)` for a tuple`` | a `,` in the line of a call without parentheses, as in `@name value, other` |
| ``a constant, a `return`, a `break` and a `continue` without parentheses are the last part of the call of a macro, because Julia reads no other part behind them`` | `@name const A = 1 other`, `@name return a b` and `@name continue a` |
| ``a function with a mark such as `@inline` is the last part of the call of a macro, because Julia gives the mark each part behind the function`` | `@name @inline function wrap(limit) … end other` |
| ``the place of an update is no `$`, because a call in this place would run two times; write the whole assignment, as `$place = $place + 1` `` | `:($name += 1)` |
| ``a `$` or the call of a macro is no statement in a loop with more than one variable, because a `break` from it would end only the inner loop; write a loop in a loop`` | `@name i` or `$code` as a statement in `for i in 1:2, j in 1:2 … end` |
| ``a space before this sign and none behind it start another value of the macro; write `value - other` for one value, or `(-other)` for another one`` | `@name value -other`, which gives the macro two values |
| ``a `quote` in a `quote` is not in the language; make the inner one in a function of its own`` | `:(f(:(a + 1)))` |
| ``write a value in a `quote` as `$name`, as `$(value)`, or as `$(list...)` for the elements of a list`` | `$1`, `$"text"` or `$(a, b)` in a `quote` |
| ``write the `$` in the line of the `.` or of the `::` before it, because Julia reads a `$` in the next line as an operator`` | `:([value.` or `:(@log value::` in one line, and `$name])` or `$name)` in the next one |
| ``the code in a text of a `quote` holds no value of the macro; write `string("a ", $name)`, or make the whole text outside of the `quote` `` | `:("$($name)")`. The text `"$name"` in a `quote` has the variable `name` of the made code. |
| ``Julia reads a text above a statement as a call of its macro `@doc`, which is not in the language; give the macro the text as a part of its call, or write a comment`` | a text above a statement in a `begin … end` of a call or in a `quote` |
| ``write the whole name as one value of the `quote`, as `function $name(value)`, where `name` has the value `:(Base.length)` `` | `function Base.$name(value) … end` in a `quote` |
| ``write the code of a macro call as `:(@name value)`, with parentheses behind the `:` `` | `:@name value` and `:@name(value)` |
| ``Julia gives this `$` to a `quote` that the `:` starts; write the symbol outside of the `quote`, and put it in with a `$` `` | `:$name` in a `quote` |
| ``a new line is missing before this `$` `` | a `$` behind the head of a construct in the same line, as in `if a $b`. Julia reads it as an operator. |
| ``a macro can not have the name @show, because Julia uses it`` | `macro show(value) … end` |
| ``the top level holds only `struct`, `abstract type`, `primitive type`, `maintains`, `function`, `macro`, `const`, `keeps`, `precompile` and the call of a macro `` | another construct at the top level |
| ``write a struct as `struct Name`, `struct Name{T}` or `struct Name <: Supertype`, …`` | another form of struct |
| ``write an abstract type as `abstract type Name end`, …`` | another form of abstract type |
| ``the type Type{Int} is not in the language yet: step 4 of …`` | each use of `Val{:dark}` or `Type{T}` at another place than [an argument](#a-type-that-selects-a-method), and of `Val`, or a type with a limit in its braces as a value. The definition is right, and the checker does not know it yet. |
| ``the selection of f(Tuple{#1,#1}) for a value of the type Any is not in the language yet: a later part of …``, and the same for an `invoke` | a value of an open type in a call that can reach a constructor of a struct with type parameters or a method of a type in braces, or a method that needs the types of the parts of a tuple for its type parameters |
| ``the `invoke` of f(Type), for a `Val` without its value or for the type of a type, such as `DataType`, is not in the language yet: a later part of …`` | an `invoke` whose `Tuple` has `Val` itself, when a method of `f` has a `Val{…}` at the same place; and one with `typeof(x)` of a value of an open type, when a method of `f` has a `Type{…}` at the same place and the value can be a type |
| ``a `new` that leaves a field of Row{T} without a value, in a code whose types only the run knows, is not in the language yet: a later part of …`` | `new{T}(1)` with fewer values than fields for a `struct` that can not change, in a method that a call with a value of an open type reaches |
| ``write a method of a type in braces as `function Box{T}(value) where {T}` or as `Box{T}(value) where {T} = …` `` | other braces behind the name of a method, such as `function Box{}(value)` |
| ``Box takes 1 type in its braces, and not 2`` | `Box{Int,Int}` for `struct Box{T}` |
| ``Label has no type parameters, so nothing stands in braces behind it`` | `Label{Int}` |
| ``T of Bag takes only a type below Item, and not Int`` | `Bag{Int}` for `struct Bag{T<:Item}` |
| ``Slot{<:Item}{Int} gives types to a type that has a limit in its braces; write all types of Slot here`` | `Low{Int}` for `const Low = Slot{<:Item}` |
| ``Numbers is a name for Vector{Int}, which a call can not have; write the type itself here`` | a call such as `Numbers(3)`, `Way(address)` and `Job(f)` for a name of a type of an array, a `Ptr`, a `Task`, a union or a tuple |
| ``write Item in place of Union{Item,Label} in braces, because Label is below Item`` | a union in braces, or as a value, with a member below another one. Julia makes one type of `Vector{Union{Item,Label}}` and `Vector{Item}`. |
| ``f(#1<:Int, #1) and f(Int, Int) accept the same calls, and Julia has one method for them; take one of them away`` | two methods with two slots that are one method in Julia. The slots can also have two texts of the same types: `f(Name)` and `f(Int)` for `const Name = Int`, `f(Union{Item,Label})` and `f(Item)` when `Label` is below `Item`, and `f(Bag{<:Item})` and `f(Bag)` for a `struct Bag{T<:Item}` |
| ``Box{#1}(Any) takes the same values as the default constructor of Box; this method makes the value with `new` `` | a method of a struct with type parameters that would be a second default constructor |
| ``Bag{Label}(Label) is the default constructor, so write the limits of Bag in the other method too: `where {T<:Item}` `` | a call that fits the default constructor and a method without its limits |
| ``area is no type, so nothing stands in braces behind the name of its method`` | `function area{T}(x) where {T}` |
| ``` `new` needs a type for each type parameter of Box, as in `new{T}(value)` ``` | `new(value)` in a method `Box(…)` of `struct Box{T}` |
| ``` `new` leaves the field text of Row without a value, which only a `mutable struct` permits``` | `new(1)` for `struct Row` with the fields `size::Int` and `text::String` |
| ``the value of a keyword gives T no type in the language yet, so name T in the type of an argument before the `;` `` | a type parameter that only a keyword names |
| ``with T = Label: …`` | an error of the method that only the code for this type has, such as a wrong `declares` |
| ``get_largest(Vector{T}) with T = Label, line 5: …, so the run stops there`` | a warning: this call leads to a place where the type does not fit |
| ``write a type parameter as `T`, or as `T<:Item` with the type above it`` | another form in the braces of a `where` or of a struct, such as `T>:Item`, `Int<:T<:Real` or `{}` |
| ``there are two type parameters with the name T`` | `where {T, T}` |
| ``the limit of S can name only the type parameters before it, and not T`` | `where {S<:T, T}` and `where {T<:Vector{T}}` |
| ``Int has a meaning here, so it can not be a type parameter`` | a type parameter with a name of the language |
| `` `T` is a type parameter here, so it can not be a variable`` | an argument, a variable or a loop with the name of a type parameter |
| ``T is a type parameter, so nothing stands in braces behind it`` | `T{Int}` |
| ``nothing stands in braces behind `Int` `` | braces behind another type or function of the language |
| `` `Val` takes a symbol, a whole number, `true`, `false` or a type parameter in its braces, …`` | `Val{Int}`, a symbol in the braces of another type, such as `Box{:dark}`, and a number in the braces of a type of the language, such as `Vector{3}` |
| ``a computed part of a type, as in `Point{N + 1}`, is not in the language yet; …`` | `Tag{K + 1}`, `Tag{size(3)}` |
| ``a whole number in the braces of a type is from -288230376151711744 to 288230376151711743 here`` | `Tag{288230376151711744}` |
| ``K is a value in braces, as in `Val{K}` or `NTuple{K,Int}`, and no type`` | the type parameter of a value at the place of a type, such as `x::K` |
| ``Point{Int,Int} has no value: the count of the parts of a tuple is Int, and no whole number from 0 to 100`` | the call of a struct whose field has a wrong count of parts |
| ``Box{3} has no value: 3 is a value in braces, and no type`` | the call of a struct whose field has a number as its type |
| ``a symbol in the braces of `Val` has no comma, no brace, no quote, …`` | `Val{Symbol("a,b")}` |
| ``write `Val{:dark}()` without a value, or `Val(name)` with one`` | `Val{:dark}(x)` |
| ``write each type in the braces here, and not a limit such as `<:Item` `` | `<:Item` in the braces of a supertype or of a call |
| ``only a method has a `where`; …`` | a `where` of a closure or of a local function |
| ``the `where` of a type takes only a type parameter that stands one time and directly in the braces, …`` | `Vector{Point{T}} where {T}` in the place of a type, or `Pair{T,T} where {T}` |
| `` `new{T}` takes no keyword`` and `` `new` takes no keyword`` | `new{T}(value; size = 1)` and `new{typeof(value)}(value; size = 1)` |
| ``write each type in the braces of `new` as a type or as `typeof` of a variable, as in `new{T, typeof(value)}(value)` `` | `new{typeof(1)}(1)`, `new{string(value)}(value)` |
| `` `typeof` of a variable is a type only in the braces of a call, such as `Box{typeof(value)}(value)`, and in the `Tuple{...}` of a `hasmethod`, an `invoke` or a `which`; …`` | `other::typeof(value)` in a body, with a variable `value` |
| ``T is a type parameter, and `typeof(T)` as a type names a function`` | `f(a::T, ::typeof(T)) where {T}` |
| `` `typeof` at the place of a type takes the name of a function, and Point is a type; …``, ``… LIMIT is another value; …``, ``… sleep is a function of the language that is no value`` | `::typeof(Point)`, `::typeof(LIMIT)`, `::typeof(sleep)` |
| ``there is no function first; no type sees an argument, and `first::T, second::T` with `where {T}` takes two values of one type`` | `f(first, second::typeof(first))` |
| ``a `try` needs a `catch` or a `finally` `` | a `try` with neither, which Julia does not read either |
| ``an `else` of a `try` is not in the language`` | `try` … `catch` … `else` … `end` |
| ``a `finally` block runs to its end, so that it does not hide an exception`` | a `return`, `break`, `continue` or `@goto` that leaves the block of a `finally` |
| ``a list from a rule holds no `return`, and no `break` and no `continue` of a loop around it; …`` | `[(x == 2 && return 5; x) for x in items]` |
| ``` `rethrow()` is only in a `catch` block``` | `rethrow()` outside of a `catch` |
| ``` `rethrow` takes no value; write `throw(exception)` for a new exception``` | `rethrow(value)` |
| ``` `catch_backtrace()` is only in a `catch` block``` | `catch_backtrace()` outside of a `catch`, where Julia gives an empty vector |
| ``` `catch_backtrace` takes no value``` | `catch_backtrace(value)` |
| ``ErrorException is a type of the language`` | a definition with the name of a type of the language, such as `Exception`, `Int` or `Cint`, and a variable with a name of C such as `Cint` |
| ``the field f of MethodError is not in the language yet, because …`` | a read of a field of an exception that the language does not have |
| ``InexactError takes no values yet: …`` | `InexactError(…)` and `MethodError(…)` |
| ``the operators are `+`, `-`, …`` | another operator |
| ``a function can not have the name Regex, because Julia uses it`` | a function with the name of a type of Julia, or with the name `eval` or `include`, when the program has no struct with this name. A constant can never have such a name |
| ``length is a function of the language; a method of it for a struct has the name `Base.length` `` | a definition with the name of a function, an operator or a type of the language, without `Base.` |
| ``write a method of a function of the language as `function Base.length(argument::Type)`, …`` | another form after `function Base.`, such as `Base.:==`, which Julia does not read either, or a function without a method |
| ``` `typeof` of Julia takes no method of a program here; a program can write methods of …``` | a method of another function of `Base`, such as `Base.sort` |
| ``` `==` of Missing and Int gives `missing` in Julia, and the language does not have this yet; ask first with `=== missing`, or compare with `isequal` ``` | a comparison of a value of the type [`Missing`](#missing-a-value-that-is-not-known) |
| `` `Union{}`: the argument value has the type `Union{}`, and no value has this type`` | [the type without a value](#the-type-without-a-value) as the type of an argument, of a field, of a keyword or of a result |
| ``a part of Tuple{Union{},Int} is `Union{}`, and Julia has no such type`` | the same type in a tuple type |
| ``there is no method ^(Float64, Float64); `x ^ y` with a float as the exponent needs a method of the program, …`` | a power with a float as the exponent, in a program without the group `library/power.gl` of the library |
| ``the method of `Base.length` needs an argument that takes only structs and abstract types of the program, or `Function`, …`` | an own method that takes a call that the language computes. For a function whose method can take an `AbstractVector{T}`, the text names this type too. |
| ``the number of the dimensions of an array is a whole number in the text, …`` | another value or type than a whole number or a type parameter at the second place of `AbstractArray` |
| ``a method of `Base.:(+)` has two arguments, as the operator`` | an own method of an operator with another number of arguments. A comparison and `-` have one or two. |
| ``there is no method ==(Int); the language compares two values, and `==(value)` needs a method of the program, …`` | a comparison with one value, without a method of the program for it |
| ``there is no method \|(Int); `\|` of one value needs a method of the program, …`` | `\|(x)`, `+x`, `*(x)` or `(&)(x)` without a method of the program for it. The library has the methods for the values that Julia takes. |
| ``there is no method hash(Name, UInt64), and two equal values need one hash: the program has the method ==(Name, Name); write `Base.hash`, …`` | the hash of a struct with its own `==` or `isequal` and without its own `hash`, also in an array or a tuple |
| ``there is no method hash(Money, UInt64), and Julia needs one for a value below Real; write `Base.hash` `` | the hash of a struct below `Real`, `AbstractString` or `AbstractChar`, where the method of Julia stops, or below `AbstractArray`, where it reads the elements. `isequal` has the same message for a value below `Real` and a float, and `==` and `isequal` for two arrays with an own array type. |
| ``a method of `Base.hash` has the value and then the seed with the type UInt64, …`` | an own `hash` with another number of arguments, with a default value, or with another type of the seed |
| ``a method of `Base.hash` gives a UInt64, the value gives Int`` | an own `hash` or `isequal` with a result of another type, also of an open type that holds no `UInt64` or no `Bool` |
| ``the seed of `hash` is a UInt64, the value gives Int`` | `hash(x, 1)` |
| ``there is no method iterate(Stack); `for` calls it for the first element, so write `Base.iterate` `` | a loop over a struct without an own `iterate`. For the second method, the text is ``there is no method iterate(Stack, Int); `for` calls it after each pass with the state of the pass, …``. |
| ``` `for` needs `nothing` or a tuple with the element and the state from `iterate`, which gives Int``` | an own `iterate` that a loop calls and that can give another value, such as `1` or `(1,)` |
| ``` `iterate` needs an array, a text or a tuple, or a method of the program, …``` | `iterate(5)` |
| ``the state of `iterate` needs Int, the value gives String`` | `iterate([1], "a")` |
| ``there is no method ∘(Turn, Int); `f ∘ g` needs a method of the program, …``, and the same for `\|>`, `=>`, `in`, `:`, `lastindex` and `eachindex` | one of these signs or functions, without a method of the program for its values |
| ``there is no method !(Function); the opposite of a function needs a method of the program, …`` | `!` of a function, without a method of the program for it |
| ``a method of `Base.string` has one argument, as in `Base.string(label::Label)::String`; …`` | an own method of `string` with another number of arguments, or with a keyword |
| ``a method of `Base.setindex!` has the object, the new value and then the parts of the index`` | an own method of `setindex!` with fewer than two arguments |
| ``a method of `Base.getproperty` has a struct or an abstract type of the program and then the type Symbol, …`` | an own method of `getproperty` or `setproperty!` with other arguments |
| ``Label has no field depth, and its `getproperty` always throws for this name`` | the use of a name for which the own method gives no value |
| ``write `object[index]` for `getindex`, …`` | a call of `getindex` or `setindex!` by its name |
| ``there is no getindex(Stack, Color); the methods for these values are getindex(Stack, Int)`` | an operation whose own methods for this struct do not fit the values |
| ``there is no method isless(Stack, Stack) for the order of two values; write `Base.isless` `` | an order of two structs without an own `isless` or `<` |
| ``there is no method ==(Money, Int), and Julia needs one for two values below Number; write `Base.:(==)` `` | a comparison of a struct below a type such as `Number`, where the method of Julia stops |
| ``Julia has methods of `Base.:(+)` for the types below Number, and Money is one, so the argument b needs …`` | an own method for such a struct, with an argument of the type `Any`, a union, or a type such as `Number` |
| ``an array and a text have one index`` | `values[1, 2]` and `values[]` |
| ``Julia calls `inv` for a written exponent below 0, and `inv` is not in the language`` | an own `^` with a written exponent such as `color ^ -1`. For a value of an open type, the message also has ``write the type of the value, such as `(x::Float64) ^ -1` `` |
| ``` `length` takes a keyword only with a method of the program``` | a keyword in a call of a function of the language without an own method for the struct |
| ``write a constant as `const NAME = value` or `const NAME::Type = value` `` | an assignment in parentheses, such as `const (LIMIT = 1)`, or two names, such as `const A, B = 1, 2` |
| ``the value of the constant NAMES never changes, so nothing can write into it`` | a write that names the constant, such as `push!(NAMES, "a")` or `NAMES[1] = "a"` |
| ``make_names() can have an effect outside of the program, and nothing says when a constant computes its value`` | a constant whose computation prints, or calls a function of C that is not pure |
| `` `time_ns` can give another result each time, and the value of a constant never changes`` | a constant whose computation reads the clock, a random number, a file or a scoped value |
| ``walk is a function, and a constant is no second name of one; write a closure, …`` | `const RUN = walk` |
| ``the value of the constant FIRST needs the constant itself through SECOND`` | a circle of constants with written types. Without a written type, the message is ``the constant FIRST needs itself through SECOND, and none of them has a written type``. |
| ``the type of the constant NAMES is Vector{Any}, make_names() gives Vector{String}`` | a value that does not fit the written type |
| `` `restrictions(…)` stands only as the value of a constant`` | a set of restrictions at another place |
| ``write what each value of a struct keeps as `maintains(List, list -> list.count <= length(list.items))`, …`` | another form of `maintains` at the top level, such as one without a condition, with two conditions or with a method |
| ``a `maintains` names a struct of the program``, ``a `maintains` names a struct, Shape is an abstract type`` | a `maintains` for a type of the language, such as `Vector{Int}`, for an abstract type or for a [primitive type](#a-type-as-a-number-of-bits) |
| ``a `maintains` names each type in the braces or none, as `maintains(Box, …)` `` | a `maintains` for `Box{<:Real}`, or for `Pair{Int}` with `struct Pair{A,B}` |
| ``a value has one condition, and `maintains(Box, …)` is that of each value of Box{Int}`` | a `maintains` for `Box{Int}` in a program that has one for `Box` |
| `` `maintains` can not be a name here; a `maintains` stands only at the top level`` | a `maintains` inside a function, or another thing with this name. A field can have it. |
| ``the text defines maintains(List) two times; write one `maintains` for a struct, with `&&` between its conditions`` | two conditions of one struct in one text |
| `` `maintains` needs Bool, the value gives Int`` | a condition that gives no `Bool` |
| ``write the types for which a method has a code of its own as `precompile(peek, (Cell{Int},))`: …`` | another form of `precompile`, such as one with `Tuple{Cell{Int}}`, or without the `,` after a single type |
| `no value has the type Any itself, so no call has this list; …` | a list with `Any`, an abstract type, a union, or a struct without its types in braces. The message names the type to write when only one fits the method there, and `typeof(name)` for `Function` |
| ``no value has the type Val itself, so no call has this list; a `precompile` can not name the value in the braces of a `Val` yet`` | a list with `Val`, or with a tuple that has a `Val` |
| ``there is no peek(Cell{Int}, Int); peek exists as peek(Cell)`` | a `precompile` whose types no method of the function takes. A call has the same message. |
| ``no method of the program fits getindex(Vector{Int}, Int), so this `precompile` does nothing`` | a `precompile` for a call that the language computes itself |
| ``more than one method fits join(Dot, Dot), and none wins, so this `precompile` does nothing`` | a `precompile` for a call that is an error too |
| ``a `precompile` names a function whose methods a program can write, and typeof is a function of the language`` | a `precompile` for a function that only the language has |
| `` `precompile` can not be a name here; a `precompile` stands only at the top level`` | a `precompile` inside a function, or another thing with this name. A field can have it. |
| `` `_` can not be a name here, because it only takes a value that nobody reads, …`` | a read of `_`, or a function, a keyword or a field [with this name](#a-name-for-a-value-that-nobody-reads) |
| ``a `maintains` keeps `!writes` of `condition`, and `pop!` changes list``, ``a `maintains` keeps `same_result`, and …`` | a condition that breaks a word that each condition of a struct keeps |
| ``a `maintains` gives the same result each time, and `DEPTH[]` can give another result each time`` | a condition that reads a scoped value, or that calls a method about which the compiler can not say it |
| ``a `maintains` reads only the fields and the arrays of list, and this reads a value of the type Owner, which can change without list`` | a condition that reads an object which another method can change, or that gives such an object to a method |
| ``a `maintains` reads only the fields and the arrays of list, and list itself can not go to is_good(List)`` | a condition that gives the value itself to a method, whose condition is not checked yet |
| ``write a scoped value as `const NAME = ScopedValue(value)` or …`` | a `ScopedValue` without a first value or with two, a keyword in it, a type at the value without a type in braces, as in `ScopedValue(0::Int)`, a type behind the name, or a `ScopedValue(…)` inside a function |
| ``write `with(NAME => value) do … end` or `with(f, NAME => value)`, …`` | another form of `with`, such as one without a pair |
| ``the `with` gives DEPTH two values`` | two pairs with one name, where Julia takes the last one |
| ``DEPTH is a scoped value; `DEPTH[]` is its value`` | the name of a scoped value in another place |
| ``the scoped value DEPTH needs Int, the value gives String`` | a value of a `with` that does not fit |
| ``the scoped value DEPTH needs Int, its first value gives Float64`` | a literal that does not fit the written type |
| ``LIMIT is no scoped value`` | a `with` that names another constant |
| ``write a task as `@async value` or as `@async begin … end`, …`` | an `@async` without a value or with two values, such as `@async x -1` |
| ``a `$` before a value is only in the language in the value of an `@async` or …`` | `show($x)` outside of a task, or in a mark such as `@inbounds` inside a task |
| ``write a task as `Threads.@spawn value` or as `Threads.@spawn begin … end`, …`` | a `Threads.@spawn` without a value, with two values, or with a pool that is no symbol of the text |
| ``write `GC.@preserve` with the names of variables and then one value or one block, …`` | a `GC.@preserve` without a value, with two values, or with another value than a variable before the last one, such as `GC.@preserve list.items f(x)` |
| ``write `ccall(:jl_set_task_tid, Cint, (Any, Cint), task, number)`; …`` | the call with other types or with another number of values |
| `` `@lock` is not in the language yet; …`` | `@lock owned value`; the message has the form `lock(name) do` |
| ``write `@atomic object.field`, …`` | an `@atomic` before another value, or with an update whose value is a call |
| ``write `@atomicswap object.field = value`; …`` | an `@atomicswap` before a read, an update or a variable |
| ``the order of a read is `:unordered`, …`` | `@atomic :release item.count`, whose order fits only a write |
| ``write `@atomic name::Type` as a field of a `mutable struct`, …`` | an atomic field in a `struct`, or one with a default value |
| ``the field count of Item has an `@atomic` in its struct; …`` | `item.count = 1`, without the mark |
| ``the field size of Item has no `@atomic` in its struct, …`` | `@atomic item.size` |
| ``an `@atomic` field holds one number or one address, …`` | an atomic field whose type is a tuple or a struct that can not change |
| ``write `Task(f)`, where `f` is a function without arguments, …`` | a `Task` of another value, or of a function that takes values |
| ``write `schedule(task)`, …``, ``write `notify(condition)` or …`` | another number of values, or a keyword that Julia does not have there |
| ``write `errormonitor(task)` ``, ``write `Base.isempty(condition)` ``, ``write `Base._wait2(task, waiter)` `` | another number of values, or a keyword |
| ``write `sleep(seconds)` ``, ``sleep needs a number of seconds, …`` | a `sleep` without a value, with two values, or with a value that is never a number. The run tests a value of an open type |
| ``write `call_system(:name, values...)` with a function of Linux for files, …`` | another name, or a first value that is no written symbol |
| ``write `rand()`, `rand(count)`, …``, ``write `Random.seed!(number)` `` | another number of values, a keyword, or a range with a step |
| ``rand needs an array, …`` | a `rand` of a text, of a type, or of a count with a second count |
| ``write `disable_sigint() do … end` or `disable_sigint(f)` `` | a `disable_sigint` without a function, or with two values |
| ``write `run_in_arena() do … end` or `run_in_arena(f)`, with the keyword `search_after` …`` | a `run_in_arena` without a function, with two values, or with another keyword |
| ``write `make_beside(owner) do … end` or `make_beside(f, owner)` ``, ``write `place_beside(owner, value)` `` | another number of values, or a keyword |
| `` `search_arena()` takes no value``, ``write `set_search_limit!(size)` `` | another number of values |
| ``wait needs a Task or a Base.Condition, x gives Int`` | a `wait` for another value; `errormonitor` and `Base._wait2` need a task, `notify` and `Base.isempty` a condition |
| ``there is no type Condition; the condition on which tasks wait is `Base.Condition` `` | `Condition` without its `Base.` in a program that has no struct with this name |
| ``only the library can call `Base._new_struct`, in its method of `deepcopy_internal` for each value`` | `Base._new_struct` in a program. `deepcopy(value)` makes [a copy of a struct](../library/library.md#a-copy-with-all-that-a-value-holds) |
| ``only the library can call `Base._empty_items!`, in its methods of `_unsetindex!` and `resize!` `` | `Base._empty_items!` in a program. `resize!(items, count)` and `_unsetindex!(items, place)` are the calls [for a program](../library/library.md#the-functions-for-arrays) |
| ``write a loop as `for name in first:last`, …`` | another form of loop |
| ``there is no method zip(Vector{Int}, Vector{Bool}); `zip(items, others)` as a value needs a method of the program, …`` | `zip(items, others)` outside of the `in` of a `for` in a program without the library, or a call with one value or with four |
| ``a method of `Base.zip` takes each value at each place, …`` | an own method such as `Base.zip(label::Label, others)` |
| ``there is no method enumerate(Vector{Int}); `enumerate(items)` as a value needs a method of the program, …`` | `enumerate(items)` outside of the `in` of a `for` in a program without the library, or a call with two values |
| ``a method of `Base.enumerate` has one argument for each value, …`` | an own method such as `Base.enumerate(label::Label)` |
| ``` `zip` takes an array or a tuple behind its first list, …``` | `zip(items, "text")`, where a later list is a text, a number or a struct |
| ``` write a list in a tuple with a `,`, …``` | `(items...)`, which has no `,` |
| ``` `...` needs a tuple, a pair, an array, a text, a character, a number or a value with an `iterate`, …``` | `(name..., 1)` and `f(name...)`, where `name` is a symbol, `nothing` or a struct |
| ``` `...` before the `=` is not in the language yet; …``` | `a, rest... = items` |
| ``each part of a tuple with names has a name, as in `(width = 3, height = 4)`, …`` | `(width = 3, 4)`, `(; f(x))` |
| ``` `=>` in a tuple with names is not in the language yet; …``` | `(; name => value)` |
| ``` write a list of names behind a `;`, …``` | `(width = 3, options...)` |
| ``` `...` behind a `;` needs a tuple with names or a list of pairs, x gives Int``` | `(; x...)` or `draw(text; x...)` with another value |
| ``the call of `length` with keywords from a value is not in the language yet; …`` | `length(items; options...)` |
| ``there are two parts with the name width`` | `(width = 3, width = 4)` |
| ``write the type of a tuple with names as `@NamedTuple{width::Int, height::Int}`, …`` | `NamedTuple{(:width,),Tuple{Int}}` |
| ``write a tuple with names as `(width = 3, height = 4)`, …`` | `NamedTuple(point)`, `@NamedTuple{width::Int}((3,))` |
| `` `NamedTuple{names}` needs one list with the values, …`` | `NamedTuple{names}(3, 4)` |
| `` `NamedTuple{names}` needs a tuple of symbols, …`` | `NamedTuple{name}((3,))`, where `name` is a symbol. The names of one part are `(name,)` |
| ``the list of `NamedTuple{names}` needs a tuple, a pair, …`` | `NamedTuple{(name,)}(nothing)` |
| ``a part of a tuple with the name `a,b` is not in the language yet, …`` | the reason of a run that ended at a name with a `,` |
| `` `nameof` needs a type, label gives Label`` | a value in the place of a type, also for the other [questions about a type](#the-questions-about-a-type) and for `label <: Item` |
| `` `nameof` has no name for a closure; …`` | `nameof(x -> x)` |
| `` `supertype` takes no Vector{Int}, because the type above it in Julia is a `DenseVector`, …`` | `supertype(Vector{Int})`, `supertype(Matrix{Int})`, `supertype(DataType)` |
| `` `promote_type` needs a type, as in `promote_type(S, T)` `` | `promote_type()` |
| `` `promote_type` of a value that can be another thing than a type takes at most 4 values; …`` | five or more values, when one of them has the type `Any` |
| `` `subtypes` needs an abstract type of the program, and Real is a type of the language, …`` | `subtypes(Real)`, `subtypes(Label)` |
| `` `list_argument_types` needs a function that the compiler knows, …`` | a variable of the type `Function` or `Any` |
| `` `list_argument_types` needs the place of an argument as a number in the text, …`` | `list_argument_types(width, place)` |
| `` `getfield` needs a value whose fields have names, …`` | `getfield((1, 2), name)`, `setfield!((1, 2), :a, 3)` |
| `` `getproperty` finds a field by its name; …`` | a number in a function that finds a field or a property, but for `getfield`, `isdefined` and `fieldtype`: `getproperty(label, 1)`, `setfield!(counter, 1, 5)` |
| `` `getfield` takes no Task, because Julia has other fields there than the language; …`` | `getfield(task, :state)`, `fieldnames(Base.Condition)` |
| ``limit is Int, the value gives String, so its type is Any; write `limit::Any = …` at its first value``, ``item is Int, text gives String, so its type is Any; give the new value another name`` | a warning: a second value of [a variable](#the-type-of-a-variable) has another type. An argument and the variable of a loop get the second message. The type of a loop variable is that of all items, also of those that the loop gets later in the function |
| ``the field total is Int, the value gives Float64; `setfield!` changes no value into the type of the field`` | `setfield!(counter, :total, 1.0)` |
| `` `hasfield` needs a type, label gives Label`` | a value in the place of a type; `typeof(label)` gives its type |
| ``Label has no field depth`` | `getfield(label, :depth)`, `fieldtype(Label, :depth)`, `fieldtype(Label, 3)`, and each symbol that held the number of a field which is gone |
| ``the language does not have the field count of closure 1 of f(Int), because Julia keeps the variable in a `Core.Box` `` | `counter.count` with [a closure](#the-variables-of-a-closure-as-its-fields) that changes its variable `count`. The reason of a run ends before the `,` |
| `` `fieldcount` needs the type of a struct, Item does not have a definite number of fields`` | `fieldnames` and `fieldcount` of an abstract type, of `Any` or of a union |
| ``no part of the tuple has the name depth, its names are width,height`` | the reason of a run that ended at `options.depth` or at `getfield(size, name)` |
| ``a part with the type Tuple{Int,Any} in the type of a tuple with names is not in the language yet; …`` | `@NamedTuple{pair::Tuple{Int,Any}}`, `@NamedTuple{size::NamedTuple}` |
| ``an array without a written type, such as `Any[...]`, for values of the types Deep{Int,Int} and Deep{String,Int} is not in the language yet`` | a message of the run: `[x for x in items]` with these two elements, where `Deep{A,B}` stands below `Holder{Vector{A}}`; `Any[x for x in items]` has the type |
| ``a `,` between three loops of a list makes an array with three dimensions, …`` | `[f(x, y, z) for x in a, y in b, z in c]` |
| ``a `,` between two loops needs a list in brackets, …`` | `sum(x + y for x in items, y in others)` |
| ``a `,` between two loops of a list can stand only behind the first `for`; …`` | `[z for x in a for y in b, z in c]` |
| ``the values behind a `,` come before the first element, …`` | `[y for x in lists, y in x]` |
| ``the values behind a `,` give a variable a value; …`` | `[x for x in a, y in (b = c;)]` |
| ``two loops with a `,` between them have the same variable; …`` | `[x for x in a, x in b]` |
| ``a matrix with one row needs no `;` behind the row`` | `[1 2;]` |
| ``` `...` can stand in `[a b]` only when the matrix has one row; …``` | `[items... 1; 2 3]` |
| ``` `end` is a place only in an index, as in `items[end]` ``` | `Int[1; end]`, `items[1 end]` |
| `` `...` can not stand behind the element of a list from a rule; …`` | `[x... for x in lists]` |
| ``a space must stand before the `for` of a list from a rule`` | `[1for x in items]` |
| ``no value can stand behind a list from a rule; …`` | `f(x for x in items if x > 1, y)` |
| ``only the element of a list can change a variable of the list, and only the last one; …`` | `x = 9` or `catch x` in the element of `[… for x in items for y in others]`, and in a test, as in `[x for x in items if (x = x + 5; true)]`; the same without brackets |
| ``only a type can stand before the `[` of a list from a rule, …`` | `items.values[x for x in others]` |
| ``no pass of this list gives an element; …`` | `[x for x in ()]` without a type before the `[` |
| ``each part of a tuple goes to a variable, a field or an element, …`` | another form on the left side, such as `a, 1 = value` |
| ``a tuple in the places before a `=` needs a name in each place, …`` | `a, (b, x.c) = value` |
| ``a written type in the places before a `=` needs a name in each place, …`` | `a::Int, x.c = value` and `a::Int, (b, c) = value` |
| ``write the number of the parts as a number from 0 to 100, …`` | `NTuple{Int}`, `NTuple{101,Int}` |
| ``get_pair() gives Tuple{Int,String}, which has no part 3`` | a written index outside of a tuple |
| ``get_pair() gives Tuple{Int,String}, which has fewer than 3 parts`` | `a, b, c = get_pair()` |
| ``only a tuple, a pair or an array gives its parts, value gives Int`` | `a, b = value` with another value, and `for (a, b) in values` with other elements |
| ``!= is no value here: ==(Any, Any) gives no value; …`` | a comparison as a value, when its call would be an error, here an own `==` without a `return` |
| ``the parts of a tuple can not change; …`` | `pair[1] = 5` |
| ``no space stands between an operator and the values of its call, …`` | `- (a, b)` and `.- (a, b)`, which Julia does not read either |
| ``write a call of C as `ccall((:name, LIBRARY), …)`, …`` | another form of `ccall` |
| ``write `hasmethod(f, Tuple{T...})` with a function, and with types …`` | another form of `hasmethod`, such as one with `Tuple{<:Item}` |
| ``write `applicable(f, values...)` with a function and its values, and without a keyword`` | `applicable()` |
| ``write `which(f, Tuple{T...})` with the name of a function …`` | another form of `which`, such as one with a function in a variable |
| ``write `invoke(f, Tuple{T...}, values...)` with the name of a function …`` | another form of `invoke` |
| ``the `Tuple` of `invoke` has 2 types, and the call has another number of values: 1`` | an `invoke` with more or fewer values than types |
| ``the `invoke` needs Box here, shape gives Circle`` | a value of an `invoke` whose type never fits the written type |
| ``the value for `typeof(x)` of a value of an open type is `x` itself in an `invoke` `` | `invoke(f, Tuple{typeof(x)}, y)`, where `x` has an open type |
| ``write `@noinline` right before the `function` of a method, in the same line`` | `@noinline` at another place: before a struct, a `function name end`, a call, a closure without a name or a new line |
| ``write a function as `function name(argument::Type)`, …`` | a function without a name, or a name with another module than `Base` |
| ``write each argument as `name` or as `name::Type` `` | another value in the place of an argument |
| ``an argument with `...` takes each other value of a call, …`` | `function f(items..., last)` and `(items..., last) -> last` |
| ``a keyword with `...` takes each other keyword of a call, …`` | `function f(; options..., last)` |
| ``options has the other keywords of the call and keeps them, …`` | `options = 1` in the body of `f(; options...)` |
| ``write the value before `...` in parentheses, …`` | `f(a == b...)`, where Julia reads `a == (b...)` |
| ``an index with the elements of a list, such as `items[places...]`, …`` | `items[places...]` |
| … ``with a list whose count only the run knows is not in the language yet`` | `div(items...)` and `-(items...)`, and `f(items...)` where a method of `f` has a type parameter |
| … ``with a list is not in the language yet when a method that can fit has no `return` with a value`` | `xor(items...)` with more than two values, when the program has an own method of `xor` such as `function Base.xor(mark::Mark, flag::Bool) … end` without a result. In Julia, this method gives `nothing`. The run stops there only when the types that the compiler knows can select this method. |
| ``the call of `new` with a list is not in the language yet; give it each value`` | `new(values...)`, `hasmethod(values...)`, `invoke(values...)`, `applicable(values...)`, `enumerate(values...)`, `zip(values...)` `===(values...)`, and the same for `!==`, `isa` and `<:` |
| ``a list fits rate(Any, Vararg{Int}) and rate(Int, Vararg{Any}), …`` | the end of a run of `rate(items...)` for `[1, 2]` |
| ``write the arguments with a default value after the others`` | an argument without a default value after one with a default value, as in `f(a::Int = 1, b::Int)` and `f(a::Int = 1, ::Int)` |
| ``write a keyword of a call as `name = value` `` | a typed name or another form after the `;` of a call, as in `f(a; b::Int = 1)` |
| ``` `typeof` takes no keyword``` | a keyword in a call of a function of the language that takes no own method |
| ``the call gives the keyword b two times`` | the same keyword two times in one call |
| ``write the keywords of a call after its other values`` | a value after a keyword, as in `f(b = 1, a)` |
| ``g calls itself and has no written result type`` | a local function that uses its own name, such as `g(n) = g(n - 1)` |
| ``…; a closure can change it at each call, so copy it into another variable, …`` | a use of a shared variable of an open type, also behind a test with `isa` |
| ``sleep is a function of the language, which is no value; …`` | a function of the language that needs a value of an exact type, in the place of a value |
| `` `typeof` as a value takes no 2 values`` | `kind = typeof` and then `kind(item, other)` |
| ``getindex is no value; write a closure with an index, …`` | the function of an index in the place of a value |
| ``the operator `-` as a value takes no 3 values in the language yet`` | a call of an operator as a value with a count of values that no operator takes |
| ``a call needs a function, size gives Int`` | a call of a value that is never a function |
| ``closure 1 of f(Int) takes 1 values, the call gives 2`` | a call of a closure that the compiler knows, with another number of values, or ``takes 1 or 2 values`` for a closure with a default value. A value of a type that never fits gets ``the value 1 of closure 1 of f(Int) is Int, x gives String`` |
| ``x gives Int, which is never a String`` | `x::String` for a value that never has this type |
| ``Julia gives a function without a name no result type; …`` | `function (x)::Int` … `end` |
| ``write a function inside another one as `argument -> value`, …`` | another form of closure or local function |
| ``a function with a name is a statement; …`` | a local function in the place of a value |
| ``a path through the closure ends without `return` `` | a block of a closure that gives a value on another path |
| ``the value of a `return` and of a `local` ends with its line, also in parentheses; …`` | `x > 1 \|\| (return a` with `+ b)` in the next line. Julia gives `a` there. |
| ``the default value of the argument y names y, which is no argument before it; …`` | `(x, y = y) -> x`, `(x, y = z, z = 1) -> x`. In Julia, the name is the variable around the closure |
| ``a closure in the default value of an argument of a closure is not in the language yet`` | `(x, y = z -> z) -> x` |
| ``the call of `length` as a value takes no keyword in the language yet`` | `count = length` and then `count(items; deep = true)` |
| ``closure 1 of f(Int) has no keyword size`` | a call of a closure that the compiler knows, with a keyword that it does not have |
| ``closure 1 of f(Int) needs the keyword size`` | a call of such a closure without a keyword that has no default value |
| ``the keyword size of closure 1 of f(Int) needs Int, the call gives String`` | a call of such a closure with a value whose type never fits |
| ``a local function has one method, and g has one before this one`` | a second method of a local function |
| ``g is a local function here, so it gets no other value`` | an assignment to the name of a local function |
| ``a has a value before this place, so a local function needs another name`` | a local function with the name of a variable that has a value |
| ``a condition and a `declares` hold no list from a rule; …`` | `requires length([x for x in items if x > 0]) > 0`; write a function, and call it there |
| ``a condition and a `declares` hold no closure; …`` | a closure in a `requires`, a `provides` or a `declares` |
| ``… needs a value of an exact type, … gives …; test it with `isa` first`` | a variable of an open type at a place that needs a type that the compiler knows |
| ``… needs a value of an exact type, … gives …; write its type, as in `item.size::Int` ``, ``…; write its type behind it with `::` ``, ``…; put it into parentheses, and write its type behind them with `::` `` | another value of an open type there, such as the read of a field. A test with `isa` before it does not help, because the next read can give another value. The second and the third text are for a place that takes more than one type, as in `zip([1], item.rows)`. A calculation gets ``…; write the type of `item.size` behind it with `::` ``, as in `item.size::Int + 1`, because a type behind the whole calculation is not enough in a condition or a measure. A default value with a written type gets the first text too: ``the argument count needs Int, the value gives Any; write its type, as in `item.size::Int` `` |
| ``a test gives a Bool, test_flag() gives Any; write `::Bool` behind its arguments`` | a test whose result has an open type. A result of another type gets the text without its end |
| ``C needs Int32, the value gives Any; change it into this type, as in `Int32(item.size)` `` | a value of an open type for a call of C that takes a number. For an address, the message asks for the type of the value, as in `item.name::String` |
| ``a type is `Int`, `UInt8`, …`` | another type |
| ``C takes and gives only numbers, `Bool` and addresses; …`` | another type in a `ccall` |
| ``C takes and gives a struct only by its address; …`` | a struct as a type in a `ccall`. A struct of at most 8 bytes can also go as a `UInt32` or a `UInt64`. |
| ``C needs Ptr{UInt8}, count gives Ref{Int32}; a `Ref{Int32}` goes only to a `Ptr{Int32}` or a `Ptr{Cvoid}` `` | a `Ref` for the address of a value of another type |
| ``C needs Ptr{Nothing}, value gives Ref{Any}; a `Ref{T}` goes to C when `T` is a type of numbers, …`` | a `Ref` of a value that C can not have, such as a text or a `Bool`. Julia takes it, and C then sees the memory of Julia. |
| `` `Ptr{T}` is the address of a value of C: …`` | `Ptr{T}` with another `T`, such as `Ptr{String}`, `Ptr{Bool}` or a struct that is not plain. For a struct, the message starts with its name. |
| ``Ptr{UInt8} needs another address, x gives Int; …`` | `Ptr{T}(x)` with a number, an array or a text |
| `` `+` moves an address by a whole number of bytes, as in `address + 4`, …`` | an address with another value than a whole number after it, `n + address`, and `address - address` |
| ``unsafe_load needs an address with the type of a value, n gives Ptr{Nothing}; …`` | `unsafe_load` or `unsafe_store!` of a `Ptr{Cvoid}` |
| ``unsafe_string needs an address of bytes, p gives Ptr{Int32}; …`` | `unsafe_string` of an address that is no `Ptr{UInt8}` and no `Ptr{Int8}` |
| ``this address needs Int32, x gives Int`` | `unsafe_store!` with a value of another type than that of the address |
| `` `unsafe_store!` changes the memory of C, and the method declares `!writes` `` | an `unsafe_store!` in a method that declares what it changes, or that it has no effect outside of the program |
| `` `===` finds a Ptr{Int32} and a Ptr{Nothing} always different; write `==` …`` | `===` or `!==` of addresses of two types, such as `address === C_NULL` |

The messages are constants at the start of [Parser.gl](../../../compiler/Parser.gl) and in [Reader.gl](../../../compiler/Reader.gl). The
messages about types come from [Checker.gl](../../../compiler/Checker.gl).

## The differences from Julia

A Julia program that Giulia accepts gives the result of stock Julia ([decision 1](../../design/architecture-decisions.md#1-a-subset-of-julia-with-the-same-result)). These tables have each difference that is known. A difference that is in no table is a fault. The last column has the decision that accepted the
difference, and "no decision yet" stands where nobody accepted it.

**A value:**

| The difference | Described in | Accepted by |
| --- | --- | --- |
| A `Dict`, an `IdDict` and a `Set` give their entries in the order in which the program put them in. Julia has the order of the hashes. | [library.md, the dictionaries](../library/library.md#the-dictionaries) | [52](../../design/architecture-decisions.md#52-a-dictionary-gives-its-entries-in-the-order-of-the-program) |
| `hash(x)` gives other numbers than Julia. | [A key: `isequal` and `hash`](#a-key-isequal-and-hash) | [190](../../design/architecture-decisions.md#190-hash-and-isequal-are-functions-of-the-language-and-a-struct-with-its-own-equality-has-no-hash) |
| `objectid(x)` gives other numbers than Julia. | [decision 98](../../design/architecture-decisions.md#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask) | [98](../../design/architecture-decisions.md#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask) |
| `r"a" === r"a"` is `true`, because two equal literals are one value. Julia gives `false`. | [A pattern](#a-pattern) | [270](../../design/architecture-decisions.md#270-regular-expressions-have-an-own-engine-and-a-literal-has-machine-code-of-its-own) |
| A `NaN` can have other bits. | [The cases where the result of Julia needs care](#the-cases-where-the-result-of-julia-needs-care) | [58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia) |
| The sum of 16 floats or more can have other last bits. | [library.md, the sum, the smallest item and the places](../library/library.md#the-sum-the-smallest-item-and-the-places) | [58](../../design/architecture-decisions.md#58-a-float-has-the-bits-that-it-has-in-julia) |
| `x ^ y` with a float as the exponent has the bits of Julia on a processor that multiplies and adds in one operation, also on a processor without it. | [The cases where the result of Julia needs care](#the-cases-where-the-result-of-julia-needs-care) | [255](../../design/architecture-decisions.md#255-a-power-with-a-float-as-the-exponent-is-a-method-of-the-library) |
| The last bit of a `cos` or of another function of angles differs for about 30 of a million values where Julia compiles the function into its caller. | [library.md, the angles](../library/library.md#the-angles) | no decision yet |
| A number that no code wrote is 0, in a new array, behind the old end after a `resize!` and in an empty field. Julia gives any bits. | [The cases where the result of Julia needs care](#the-cases-where-the-result-of-julia-needs-care) | [153](../../design/architecture-decisions.md#153-an-element-without-a-value-is-the-address-0-and-each-read-of-an-address-checks-it), [204](../../design/architecture-decisions.md#204-the-functions-for-arrays-are-code-of-the-library-and-two-forms-of-the-language), [206](../../design/architecture-decisions.md#206-an-empty-field-is-the-address-0-and-only-a-field-that-a-new-leaves-empty-has-a-check) |
| An empty field with a union of numbers, such as `Union{Int,Float64}`, throws an `UndefRefError`, and `isdefined` is `false`. Julia gives any bits and `true`. | [A field without a value](#a-field-without-a-value) | [206](../../design/architecture-decisions.md#206-an-empty-field-is-the-address-0-and-only-a-field-that-a-new-leaves-empty-has-a-check) |
| An empty list from a rule, whose element has an open type, has the type that the compiler of Giulia knows. An empty `collect(rule)`, `Set(rule)` and `Dict(rule)` has `Any` in its type there. | [A list from a rule](#a-list-from-a-rule), [A rule without brackets](#a-rule-without-brackets) | [288](../../design/architecture-decisions.md#288-an-empty-list-from-a-rule-has-the-type-that-the-compiler-knows), [307](../../design/architecture-decisions.md#307-a-list-from-a-rule-without-brackets-is-a-call-of-the-library) |
| A list from a rule reads the length of its values in each pass. Julia reads it one time. | [A list from a rule](#a-list-from-a-rule) | no decision yet |
| `last(rule)` with an `if` calls the test for the items from the first one on. Julia starts at the last one. | [library.md, the rules without brackets](../library/library.md#the-rules-without-brackets) | no decision yet |
| A struct with a method inside it that does not call `new` keeps its default constructor. | [Limits of today](#limits-of-today) | [110](../../design/architecture-decisions.md#110-a-method-that-calls-new-stands-inside-its-struct-in-the-text) |
| A default value of a method in a struct can call `new`. Julia throws an `UndefVarError` when the program needs the value. | [Limits of today](#limits-of-today) | no decision yet |
| `typeof(a) === typeof(b)` is `true` for two closures of a method without type parameters whose variable of an open type holds values of two types. | [Closures and functions as values](#closures-and-functions-as-values) | no decision yet |
| The closures of all passes of a loop share a variable of the function. Julia gives another value in some forms. | [Closures and functions as values](#closures-and-functions-as-values) | no decision yet |
| Two types that name closures of one place in the text, which two machine codes made, are two types for the selection of a method such as `f(a::F, b::F) where {F}`, for `value isa F`, for `S <: T` and for the type of `[a, b]`. | [Closures and functions as values](#closures-and-functions-as-values) | [314](../../design/architecture-decisions.md#314-two-closures-of-one-place-in-the-text-are-the-same) |
| In `a, b = items`, `a` keeps its old value when `iterate` throws at the second element or has none. | [A loop over a value of the program: `iterate`](#a-loop-over-a-value-of-the-program-iterate) | no decision yet |
| `promote_type(3)` throws a `MethodError`. Julia gives `3` back. | [The questions about a type](#the-questions-about-a-type) | no decision yet |
| In the code for a macro, `[a; b]` is the call `vcat(a, b)`. Julia gives a macro the expression `:vcat`. | [A joined list](#a-joined-list) | [353](../../design/architecture-decisions.md#353-a-joined-list-is-a-call-of-the-library-and-promote_type-is-a-function-of-the-language) |
| `!test` is an `OppositeFunction`, whose result is a `Bool`. Julia has a `ComposedFunction`, which can also give a `missing`. | [Limits of today](#limits-of-today) | no decision yet |
| `IOBuffer(bytes)` also shows a change of the length of `bytes`. | [An output](#an-output) | no decision yet |
| `sort`, `unique` and a `view` of a range of `Float64`, `Int32` or `UInt8`, and `reverse` and a part of a range of `Int32` or `UInt8`, give an array or a list. Julia gives a range. | [library.md, the ranges](../library/library.md#the-ranges) | no decision yet |
| `prevpow` near the largest `Int` gives the right power. Julia gives a wrong one. | [library.md, the functions for collections, and `something`](../library/library.md#the-functions-for-collections-and-something) | no decision yet |
| A search with a pattern has another result in nine cases. | [library.md, forms and results that differ from Julia](../library/library.md#forms-and-results-that-differ-from-julia) | [270](../../design/architecture-decisions.md#270-regular-expressions-have-an-own-engine-and-a-literal-has-machine-code-of-its-own) for the engine, no decision yet for the cases |
| `addenv` keeps the order of the variables. | [library.md, commands and programs](../library/library.md#commands-and-programs) | no decision yet |
| `readdir(path; sort = false)` gives the names in their order. | [library.md, files](../library/library.md#files) | no decision yet |
| `walkdir` and `eachline` read all before the loop starts, so the loop sees no later change of the files. | [library.md, files](../library/library.md#files) | no decision yet |
| A read after the end of a file asks the file again. Julia does it only after an `eof` or a `seek`. | [library.md, a file that stays open](../library/library.md#a-file-that-stays-open) | no decision yet |
| `mktempdir()` without a `do` leaves its folder at the end of the program. | [library.md, files](../library/library.md#files) | no decision yet |
| `isopen(stdin)` is always `true`, and `iswritable(stdin)` always `false`. | [library.md, the standard streams](../library/library.md#the-standard-streams) | no decision yet |
| A function of `atexit` does not run after the signal `SIGQUIT`, and the signal `SIGTERM` prints no report of the calls. | [library.md, the end of a program](../library/library.md#the-end-of-a-program) | [301](../../design/architecture-decisions.md#301-the-run-process-calls-the-actions-of-atexit-after-the-end-of-the-run) |
| A function of `atexit` takes no exit code, and it does not see the scoped values of the `atexit`. | [library.md, the end of a program](../library/library.md#the-end-of-a-program) | no decision yet |
| A `WeakRef` of a value that can not change names a box, which can go away while the program has the value. | [memory.md](../runtime/memory.md) | no decision yet |

**A text:**

| The difference | Described in | Accepted by |
| --- | --- | --- |
| The print of a union, also in the text of an exception, has its members in another order. | [The questions about a type](#the-questions-about-a-type) | no decision yet |
| A struct below `Integer`, `AbstractString` or `AbstractChar` has the print of a struct. The print of Julia stops there. | [The print of a value](#the-print-of-a-value) | [181](../../design/architecture-decisions.md#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language) |
| `print(a, b)` writes the texts of all values in one piece. So nothing goes out when the `show` of `b` throws, and a line that this `show` prints comes first. | [Limits of today](#limits-of-today) | [173](../../design/architecture-decisions.md#173-a-print-is-an-effect-of-a-method-and-not-of-a-test) |
| An own type of `IO` gets a text of the language as one `String`. Julia calls `write` for each value, and byte for byte for a character and a float. | [An output](#an-output) | [181](../../design/architecture-decisions.md#181-one-function-writes-the-bytes-and-its-methods-are-code-of-the-language) |
| `print` of a `Ref(3)` writes `Ref{Int64}(3)`. Julia writes `Base.RefValue{Int64}(3)`. | [Limits of today](#limits-of-today) | [179](../../design/architecture-decisions.md#179-the-compiler-knows-a-ref-by-its-name-and-its-form) |
| `nameof` of the type of a closure is a name that stays, such as `#closure 2 of make_page`. | [The questions about a type](#the-questions-about-a-type) | [216](../../design/architecture-decisions.md#216-a-question-about-a-type-has-the-answer-of-julia-and-the-run-process-has-the-names-and-the-lists) |
| The text of a `FieldError`, of a `MethodError` and of the list of the calls is shorter in some cases. | [The text of an exception](#the-text-of-an-exception) | no decision yet |
| The message of an exception that the library throws can be another one. | [library.md, what it has](../library/library.md#what-it-has) | no decision yet |
| A type of the library has no module before its name, such as `TwicePrecision{Float64}`. Julia writes `Base.TwicePrecision{Float64}`. | [library.md, the bytes of a text](../library/library.md#the-bytes-of-a-text) | no decision yet |
| The type of a `view` has three types in its braces, and not five. | [library.md, a part of a list without a copy](../library/library.md#a-part-of-a-list-without-a-copy) | no decision yet |
| A view of rows and columns has the type `SubMatrix`. Julia writes `SubArray`. | [library.md, the matrices](../library/library.md#the-matrices) | no decision yet |
| The text of a `BoundsError` has no size for a `BitMatrix`, for a view of a matrix and for an own type below `AbstractMatrix`: `attempt to access BitMatrix at index [3, 1]`. | [library.md, the matrices](../library/library.md#the-matrices) | no decision yet |
| A set, a dictionary or a matrix that holds itself inside of a list has a smaller number in `#= circular reference @-1 =#`. | [The print of a value](#the-print-of-a-value) | no decision yet |
| The print of a connection says `open`, where Julia can say `active` or `paused`. | [library.md, connections](../library/library.md#connections) | no decision yet |
| A line of the log has a list, a dictionary, a `Char` and a function as `show` prints them, whole and without colors. | [library.md, the log](../library/library.md#the-log) | no decision yet |
| The print of an array of days, moments or periods has the type before its bracket, such as `Date[Date("2026-11-24")]`. Julia leaves it out. | [library.md, days and moments](../library/library.md#days-and-moments) | no decision yet |

**An exception:**

| The difference | Described in | Accepted by |
| --- | --- | --- |
| In an executable, a form that Giulia does not have yet throws a `MissingFormError`, a type that Julia does not have. `stop_at_missing_form(text)`, which only the converter writes, throws it too. | [A form that Giulia does not have yet](#a-form-that-giulia-does-not-have-yet) | [317](../../design/architecture-decisions.md#317-a-missing-form-is-an-exception-in-an-executable) |
| A new key in a loop over its dictionary makes the next step of the loop throw. Julia goes on with a wrong list. | [library.md, the dictionaries](../library/library.md#the-dictionaries) | [52](../../design/architecture-decisions.md#52-a-dictionary-gives-its-entries-in-the-order-of-the-program) |
| `hash` of a struct with an own `==` and without an own `hash` throws a `MethodError`, also when the struct is a key. | [A key: `isequal` and `hash`](#a-key-isequal-and-hash) | [52](../../design/architecture-decisions.md#52-a-dictionary-gives-its-entries-in-the-order-of-the-program), [190](../../design/architecture-decisions.md#190-hash-and-isequal-are-functions-of-the-language-and-a-struct-with-its-own-equality-has-no-hash) |
| `args` of a `MethodError` has only the values of the program: no keywords, and no `RoundingMode`. | [The exceptions of the faults](#the-exceptions-of-the-faults) | [196](../../design/architecture-decisions.md#196-the-call-that-finds-no-method-gives-its-values-to-the-exception) |
| `i` of a `BoundsError` of a text is an `Int`, and `val` of a `DomainError` for a whole number too. Julia keeps the type, such as `Int8`. | [The exceptions of the faults](#the-exceptions-of-the-faults) | no decision yet |
| `==(1)()` throws a `MethodError`. Julia 1.14 throws an `ArgumentError`. | [Limits of today](#limits-of-today) | no decision yet |
| `iterate(text, state)` with a state inside of a character throws a `StringIndexError`. | [A loop over a value of the program: `iterate`](#a-loop-over-a-value-of-the-program-iterate) | no decision yet |
| `Tuple(items)` takes a value with an own `iterate` and no `length`. Julia throws a `MethodError`. | [Tuples of each length](#tuples-of-each-length) | no decision yet |
| `last` of a rule over a `take` or a `drop` gives the last item. Julia throws a `MethodError`. | [library.md, the rules without brackets](../library/library.md#the-rules-without-brackets) | no decision yet |
| A tuple in a place of the type `NamedTuple` throws a `MethodError`. Julia throws a `BoundsError` or a `TypeError`. | [Tuples of each length](#tuples-of-each-length) | no decision yet |
| `push!(list, values...)` for an array whose type only the run knows adds the values before one of a wrong type, and then throws. Julia adds none. | [The elements of a list](#a-method-with-any-number-of-values-and-the-elements-of-a-list) | no decision yet |
| A tuple such as `(3,)` as the count of a new array throws a `MethodError`, when only the run knows that it is a tuple. Julia makes the array. | [The cases where the result of Julia needs care](#the-cases-where-the-result-of-julia-needs-care) | no decision yet |
| `append!` of an array that has a place without a value throws an `UndefRefError`. Julia copies the place. | [library.md, the functions for collections, and `something`](../library/library.md#the-functions-for-collections-and-something) | no decision yet |
| `summary` of a function throws an `ArgumentError`. | [library.md, texts from other values](../library/library.md#texts-from-other-values) | no decision yet |
| `wait` of the task that runs throws an `ErrorException`. | [Tasks](#tasks) | no decision yet |
| At a Ctrl-C, a `finally` runs to its end, and the exception comes in each run. | [The stop by a person](#the-stop-by-a-person) | [169](../../design/architecture-decisions.md#169-the-tasks-of-a-program-share-one-thread-and-have-the-order-of-julia) |
| `global_logger(logger)` and a line of the log with `maxlog` throw in a program that does not set `LOG_PLACE` at its start. | [library.md, the log](../library/library.md#the-log) | [295](../../design/architecture-decisions.md#295-the-log-has-one-scoped-value-which-the-start-of-a-program-gives) |
| The codes `U`, `e`, `E`, `I`, `p` and `n` in the format of a day or a moment throw an `ArgumentError`. | [library.md, days and moments](../library/library.md#days-and-moments) | [312](../../design/architecture-decisions.md#312-the-days-and-the-moments-of-julia-are-a-group-of-the-library-without-a-module) |
| `format` of a `Date` with the code of an hour, and the order of a `Month` and a `Day`, throw an `ArgumentError`. Julia throws a `MethodError`. | [library.md, days and moments](../library/library.md#days-and-moments) | no decision yet |
| A period that is too long for a comparison throws an `OverflowError`. Julia throws an `InexactError`. | [library.md, days and moments](../library/library.md#days-and-moments) | no decision yet |

**An end of the run where Julia goes on.** In a test, no `catch` takes such an end, so a program never goes another way than in Julia. In an executable, [a form that Giulia does not have yet](#a-form-that-giulia-does-not-have-yet) throws a `MissingFormError`, which a
`catch` takes. Four rows end an executable too: the write into the value of a constant, the run in which each task waits, the full memory, and the output that takes no more bytes.

| The difference | Described in | Accepted by |
| --- | --- | --- |
| the use of the result of a method that has no `return` | [Closures and functions as values](#closures-and-functions-as-values) | [131](../../design/architecture-decisions.md#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none) |
| a call for which only Julia finds a winner among its methods | [Limits of today](#limits-of-today) | [106](../../design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs) |
| an operation with values of open types for which only Julia has a method, also of a sign that needs the library | [Operations with open types](#operations-with-open-types) | [172](../../design/architecture-decisions.md#172-the-run-process-computes-an-operation-with-open-types), [177](../../design/architecture-decisions.md#177-a-comparison-with-one-value-and-the-opposite-of-a-function-are-calls-of-methods-of-the-program), [189](../../design/architecture-decisions.md#189-two-signs-are-operators-without-a-meaning-in-the-language) |
| a field that only Julia has, and a variable of a closure that Julia keeps in a `Core.Box` | [A field of a value of an open type](#a-field-of-a-value-of-an-open-type) | [158](../../design/architecture-decisions.md#158-a-run-gets-the-names-of-the-fields-beside-its-table) |
| a question about a type whose answer is no value of the language, such as `supertype` of an array, and `subtypes` of a type that is not abstract | [The questions about a type](#the-questions-about-a-type) | [216](../../design/architecture-decisions.md#216-a-question-about-a-type-has-the-answer-of-julia-and-the-run-process-has-the-names-and-the-lists) |
| `S === T` of the types of two closures of one place in the text, when the closure uses a variable of an open type | [The questions about a type](#the-questions-about-a-type) | [314](../../design/architecture-decisions.md#314-two-closures-of-one-place-in-the-text-are-the-same) |
| a form that is "not in the language yet" for a type that only the run knows, and a type with more than 8 types inside each other | [Limits of today](#limits-of-today) | [174](../../design/architecture-decisions.md#174-a-call-gives-a-method-with-type-parameters-exact-types-and-the-compiler-makes-the-code-for-them) |
| a value that Julia changes for its place, such as `(1,)` for a field of the type `Tuple{Float64}` | [Limits of today](#limits-of-today) | no decision yet |
| `1:count` when only the run knows that `count` is a `Float64` | [Limits of today](#limits-of-today) | no decision yet |
| a list from a rule over a matrix, when only the run knows that the values are a matrix | [An array with two dimensions](#an-array-with-two-dimensions) | [327](../../design/architecture-decisions.md#327-arraytn-is-a-struct-that-the-compiler-defines-and-all-its-functions-are-in-the-library) |
| a write into the value of a constant | [Constants](#constants) | [266](../../design/architecture-decisions.md#266-a-program-computes-the-value-of-a-constant-at-its-first-use-and-nothing-can-change-it) |
| a run in which each task waits. Julia hangs there. | [Tasks](#tasks) | [169](../../design/architecture-decisions.md#169-the-tasks-of-a-program-share-one-thread-and-have-the-order-of-julia) |
| a full memory, and an array or a text that is larger than the memory of the run. Julia throws an `OutOfMemoryError`. | [Limits of today](#limits-of-today) | [50](../../design/architecture-decisions.md#50-a-fault-is-an-exception) |
| an output that takes no more bytes, such as a file on a full disk. Julia throws an `IOError`. | [A print](#a-print) | [173](../../design/architecture-decisions.md#173-a-print-is-an-effect-of-a-method-and-not-of-a-test) |
| a power of a float with a whole number outside of -4,096 to 24,576 as the exponent | [The cases where the result of Julia needs care](#the-cases-where-the-result-of-julia-needs-care) | no decision yet |

## What the language does not have

A program can hold [macros](#macros), but no macro runs yet. Of those of Julia, the language has only `@async`, `@noinline`, `@NamedTuple` and [the marks that change nothing](#the-marks). The language has no global state but the scoped values, and one thread. Its library has [the dictionaries and the sets](../library/library.md#the-dictionaries), and [the files](../library/library.md#files).
Each of them has a plan:

| Not in the language | Plan |
| --- | --- |
| `Val{:name}` and `Type{T}` as the type of a field or of an element | [a-call-selects-its-method-when-the-program-runs.md](../../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) |
| the run of a macro | [the-macros-are-a-program-of-their-own.md](../../../plan/pending/the-macros-are-a-program-of-their-own.md) |
| the other values of Julia | [the-language-gets-the-values-of-julia.md](../../../plan/pending/the-language-gets-the-values-of-julia.md) |
| `@lock` and `@sync`, a channel for one type, threads and processes | [a-program-has-tasks-files-and-processes.md](../../../plan/pending/a-program-has-tasks-files-and-processes.md) |
| `WeakKeyDict` | [the-program-gets-its-memory-back.md](../../../plan/pending/the-program-gets-its-memory-back.md) |

[delivery-roadmap.md](../../requirement/delivery-roadmap.md) gives the state of each plan.

## Limits of today

- In a call that selects its method in the run, only the run knows the type of a type parameter `T`. `T` is a value there, as in `(T, 1)`, `Any[T]`, `string(T)` and `T(size)`. These forms end the run there, and no `catch` takes this end:
  - a function that reads the type itself: `parse(T, text)`, `tryparse(T, text)`, `reinterpret(T, number)`, `round(T, number)`, `number % T`, `rand(T)`, and an `unsafe_load` of a `Ptr{T}`;
  - a closure with `T` as the type of an argument or of its result, or in a default value, and a `local name::T`;
  - `fieldtype(Box{T}, :value)` with the symbol in the text, and `invoke(f, Tuple{T}, value)`.

  In a call whose types the compiler knows, each of them has its value.
- In a call of a value such as `f(7, 2)`, only the run knows the function. When an own method of this function with the same count of arguments gives no value, the call gives none, also when
  another method takes the values. A use of the result then ends the run. Julia takes the value of the method that fits, which is 5 here:

  ```julia
  function Base.xor(mark::Mark, flag::Bool)     # no `return` with a value
      mark.bits == 99 && println("no")
  end
  compute_first(f) = f(7, 2)                    # with `xor` for `f`, as a value of an open type
  ```

- **A rule with one loop over a matrix** gives a matrix in Julia, and the language does not have it yet (fault 683):

```julia
mutable struct CellBox
    value::Any
end

function make_known(items::Matrix{Int})
    return [CellBox(item) for item in items]        # an error: the compiler knows that `items` is a matrix
end

function make_open(compute::Function)
    return [CellBox(item) for item in compute()]    # the run ends here when `compute()` gives a matrix
end
```

  For a known matrix, the compiler can give the list its shape as it does for [two loops with a `,`](#a-list-from-a-rule). The open value is a question of its own. The type of such a list is now `Vector{CellBox}`, which the compiler knows. With a
  matrix it is `Vector{CellBox}` or `Matrix{CellBox}`, so the type of each rule over an open value becomes open, and each use of such a list then selects its code in the run.
  `collect(CellBox(item) for item in items)` of the library gives the matrix today.
- The value of a keyword gives a type parameter no type. In Julia it does.
- When a limit leaves only `Union{}` for a type parameter, the parameter has no type, and its use is an error. Julia gives `Union{}`, for example for the `T` of `f(::Type{Union{Missing,T}}) where {T<:Item}` in the call `f(Missing)`.
- The types of an exact code have at most 8 types inside each other. A call above this limit stops the run. Without the limit, a method that calls itself with `Box(x)` needs codes without end.
  A method that calls itself with three or more larger types, such as `Box(x)`, `Bag(x)` and `Cup(x)`, has thousands of codes, and an edit with it takes half a minute or more. Write `value::Any` in place of `value::T` there: the
  method then has one code.
- For some pairs of methods where neither accepts fewer types, Julia finds a winner, such as for some pairs of two unions, for `Type{<:Item}` beside `DataType` or `UnionAll`, and for `Union{DataType,Type{<:Item}}` beside `Type{<:Union{Item,String}}`. A known call is then an error that names both methods and the method to write. An open call ends the run, and no `catch` takes this end.
- `invoke` takes no type in braces as the function.
- `list_argument_types` takes no function [that is no value](#closures-and-functions-as-values).
- Some values that Julia changes in a place do not change here: those that are no number, no `Bool` and no `Char`, and for which neither the program nor [the library](../library/library.md#the-methods-of-convert) has a method of `convert`. When only the
  run knows that the value is a tuple, `(1,)` for a field `Tuple{Float64}` ends the run, and no `catch` takes this end. A tuple with a part that needs a method of `convert`, such as `(a = [1],)` for a field
  `@NamedTuple{a::Vector{Float64}}`, and `C_NULL` for a field `Ptr{Int32}` are errors of the edit. Only `Ptr{Int32}[C_NULL]` changes an address.
- In an instance, `[a, b]` with a value of an open type ends the run when no code that ran names the type of the array. Write `Any[a, b]` there.
- `x ^ y` with a float as the exponent needs the library, which has it for two `Float64`, and for a `Float64` with an `Int` or a `Float32`. It also has `fma` of three `Float64`, [the angles](../library/library.md#the-angles) and
  [the logarithms](../library/library.md#the-logarithms-and-the-power-of-10). `Float32 ^ Float32` and `exp` are not there. `Bool(x)` of a number is not in the language.
- `exception.val` of a `DomainError` is an `Int` for each type of a whole number. Julia keeps the type, such as `Int8`.
- `isless` and `<` of two texts, two symbols, two arrays or two tuples need [the library](../library/library.md#the-order-of-values). `isless` of two tuples with the same names has no method. Julia has it.
- `push!(value, item)` gives no value when only the run knows the type of `value`.
- The sum of a list with 16 floats or more can differ from Julia in its last bits: Giulia always adds rows of 8 floats, and stock Julia has two orders, also on one computer.
- A `for` over `zip(items, others)` takes only arrays and tuples behind its first list, and `zip` as a value takes two or three collections
  ([the count and the element](#the-count-and-the-element-and-two-lists-together)).
- A range has items of the type `Int`, `Char`, `Int32`, `UInt8` or `Float64`. `Int8(1):Int8(3)` and `1:0x03` are errors of the edit. Julia has them.
- `1:2.5` and `1:2:7.5` are errors of the edit, and Julia has them. Write `1.0:2.5` and `1.0:2:7.5`: the start or the step says that the items are of the type `Float64`. The reason is a loop over `1:count`, where `count` has an open type. Such a
  range is a `UnitRange{Int}` here, so `items[place]` in the loop keeps the type of the items. With a method for `1:2.5`, `place` could be a `Float64`, and each such loop would lose its types. When `count` is a `Float64` in the run, the run ends with
  a reason, and no `catch` takes this end.
- `a <= b` of two values of one type below `Real` needs an own method, also when `<` and `==` have one. Julia then takes `(a == b) | (a < b)`.
- An own method for a struct below a type such as `Number` takes no union. In Julia, such a method can win over the one of Julia.
- `NAME[]` with a constant `NAME` that is no scoped value is an empty array with elements of a type `NAME`, and not an index of the constant.
- A default value of a method in a struct can call `new`, as in `Row(size::Int, other = new(size))`. Julia throws an `UndefVarError` when the program needs this value.
- `==(x)`, `isequal(x)` and `in(items)` without a second value, `!test` of a function, `f ∘ g` and `x |> f` need the methods of the group `library/function.gl`. Julia has them in `Base`. `!test` is an `OppositeFunction` there, whose result is a `Bool`. Julia gives a `ComposedFunction` with `!`, which can also give another value, such as `missing`. The method with the struct `Fix2` of Julia gives a `MethodError` for a call without a value, such as `==(1)()`. Julia 1.14
  throws an `ArgumentError` there.
- A struct whose loop has a first method of `iterate` and no second one is an error of the edit. Julia ends the run only after the first pass.
- `invoke` takes no function of the language: `invoke(length, Tuple{Stack}, stack)` is refused.
- The rule for `map(f, size)` with a tuple with names is no method, so `hasmethod(map, Tuple{Any, NamedTuple})` is `false`. An own method `map(change, items)` does not take such a tuple. In Julia, an own
  function `map` without the word `Base` is another function than the `map` of `Base`, so it takes the tuple.
- A method with keywords has no conditions, and it is no test, also when it has no argument before the `;`.
- A default value that does not fit the type of its argument is an error, also when another method of the function takes it. Julia
  then calls the other method.
- `round` has no rounding mode and no `base`. The values of `base` and `pad` of a `string` are of the type `Int`, and Julia takes each type of whole numbers.
- `round(x; digits = 2)` with a value of an open type is refused in a program with a method of `round` that can take the value.
- A whole number has at most 64 bits. The library has the types `Int128`, `UInt128` and `BigInt` of Julia [by their names only](../library/library.md#the-types-of-the-large-numbers): no value has one of them, and a call
  that would make one, such as `BigInt(5)`, stops with an error.
- `@nospecialize(x) = value` for an argument is an error, and Julia takes it. Write `@nospecialize(x = value)`.
- An `if`, a `try` or a `let` at the start of a statement is the whole statement, so `if a` … `end + 1` is refused. Julia reads a sum there.
- An `if`, a `try`, a `let` and a `begin` block behind the `->` of a closure or the `=` of a short function give no value without a `return`, also in parentheses and with a mark before them. In Julia, they do.
- [`test ? 1 : "a"`](#a-block-with-a-value) is refused, where Julia gives the value of the path with its own type.
- Two `local` with one name in one block, and a `local` with the name of a variable that has a value there, are refused. Julia takes the first form, and the second one in some places.
- A closure can not stand before the `local` of its variable in the same block, which Julia takes.
- A text and a character have no number with the base 8, such as `\0` and `\101`, and no `\` before the end of a line. A text can not hold the character 0. A character has at most one byte by its
  number, so `'\xc3\xa9'` is refused. Julia reads all of them.
- The count of `Vector{T}(undef, count)` can be so large that the array has no room. The run then ends at its memory limit, where Julia throws an `OutOfMemoryError`.
- `end` with two or more indexes, which only an own method of `Base.getindex` or `Base.setindex!` takes, needs a method of `Base.lastindex` for the object, or an array whose type the compiler knows. In `items[own, end]`, it is 1, because an array has one
  element in each dimension after the first, as in Julia. In `items[end, own]`, it is the count of the elements.
- A `for` over [a rule without brackets](#a-rule-without-brackets) of the same method needs the brackets, and so does `f(x for x in items)` with an `f` of the program that has no written result type.
- A rule without brackets that has three `for` and an `if` behind the last one passes the limit of 5 types inside each other.
- `Tuple()` and `Tuple(a, b)` are refused. Julia gives `()` for the first one and throws a `MethodError` for the second one.
- `Tuple(items)` is always `(items...,)`. For a value with an own `iterate`, Julia calls `length(items)` first, and throws a `MethodError` when it has none.
- `end` in an index in a closure in the same index is not in the language.
- A character is no value of a call of C and of `reinterpret`, and it has no `length`, which is 1 in Julia.
- A symbol is written as `:name`, as `:+` and `:(=)` with a sign of the language, or as `Symbol(text)`. Julia also reads a number and another sign after `:`, such as `:1` and `:≤`. A value in parentheses after `:` is
  [code for a macro](#macros).
- `"$aé"`, `"$a→b"`, `"$in"`, `"$isa"`, and a comment in `$(…)` are refused, and
  Julia reads them. A program writes `"$(a)é"`.
- A program can write no method of `repr` or `println`, and one of `string` takes one value and no keyword. In Julia, a method of `print` is the way to all of them.
- `x = println(a)` is refused, where Julia gives `nothing`.
- `print(a, b)` and `println(a, b)` without an output write all texts in one piece. So when an own `show` throws, nothing of the call goes out, and when it prints a line itself, this line comes before the
  whole text. Julia writes one value after the other. A `print(io, a, b)` does this too.
- `IOBuffer` takes no keyword, such as `read` or `sizehint`.
- A method of `repr` is refused, but for the one of the library, which takes each value and needs the keyword `context`. The language computes each `repr(value)`, so a method for one type would say nothing about these calls.
- `IOContext(io, pair)` and `with(f, pair)` need the sign `=>` in their brackets.
  When only the run knows that a value is a pair, `IOContext(io, value)` ends the run.
- `show` as a value takes an output and one value, so `f(value)` with `f = show` is refused. When only the run knows that `f` is `show`, such a call ends the run, and no `catch` takes this end.
- `print` and `println` as values give no value, as each call of them. So `map(println, items)` ends the run, where Julia gives a list of `nothing`. Write `foreach(println, items)`.
- An own method of `showerror` has two arguments. Julia also takes one with a third argument for the calls that waited.
- The print of a struct below `Integer`, `AbstractString` or `AbstractChar` works, where that of Julia stops ([The print of a value](#the-print-of-a-value)).
- For an own type of `IO` with a method for a `String` and none for a byte, `print(io, 'a', 1.5)` calls this method. Julia writes a character and a float byte for byte, so it throws there.
- An inner method in another group than its struct stands alone in the text of its group. The language reads this text, and Julia does not.
  Only a `move` or a merge puts an inner method there, because a new method of a struct goes into the group of the struct.
  A method of another function that calls `new` has the struct before its name there: `Raw.reset_size(raw::Raw, size) = new(size + 1)`.
- Inside a struct, `global` names functions only: `global limit = 3` is refused. A method of a function of the language, such as `Base.zero(::Type{Raw})`, can not call `new`.
- A method inside a struct that does not call `new` is a method of the struct as one outside of it, so a struct without a line `global` keeps its default constructor.
  Julia gives such a struct no default constructor, so only a call that stops in Julia gives another result.
- A program can not have a function with the name `new`, because `new` is a function of the language. Julia allows it outside of a struct.
- A program can not have an own `vcat`, `which` or `Missing`, or another definition with a name of the language. Julia allows it, and the own definition hides the one of `Base`. A method such as `Base.vcat(first::A) where {A}` is allowed ([decision 376](../../design/architecture-decisions.md#376-load-refuses-a-definition-with-a-name-of-the-language-and-later-an-own-definition-hides-it)).
- A `struct` that can not change has [no empty field](#a-field-without-a-value) that is or holds an address. Julia allows it.
- A `mutable struct` has no field with its own type: `next::Node` in `Node` gives the error `Node holds itself`. In Julia, `new()` can leave such a field empty and fill it later. `next::Union{Nothing,Node}` is possible.
- A call with values of open types calls the run process each time, also when its table has the row. Part 6 of
  [the plan of the calls](../../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) measures whether the code of the caller must
  read the table itself.
- An address has no `<`, a program can not write `n + address` or `address - address`, and `Ptr{T}(n)` of a number does not exist.
  Julia has all of them. `pointer` takes an array of numbers, of addresses or of plain structs, and no text, no part of an array (`view`) and no array of other values.
- `Ref` is a struct and no abstract type, so `string(Ref(3))` gives `Ref{Int64}(3)`,
  and an index of an array gives no `Ref`: `Ref(values, 2)` does not exist. An address is no `Ref` either: `C_NULL isa Ref` is false, and `f(value::Ref{T}) where {T}` takes no `Ptr{T}`. In Julia, `Ptr{T}` is below `Ref{T}`.
- `WeakRef(value)` needs a value. Julia also has `WeakRef()`, which is empty from the start: `WeakRef(nothing)` is the same.
- `==`, `isequal` and `hash` of a `WeakRef` need a value whose type the compiler knows. For a value of an open type, the run ends.
- `isequal` of a closure and `hash` of it are an error in the function that makes the closure, as `==` is, when that function has no written result type.
- The mark `@noinline` stands only before a method and before a local function with a name. Julia also takes it before a call. Before a local function, it changes nothing.
- In `function (limit::AtLeast)(value::Int)`, new lines and comments can stand before the first `)`. The parser of Julia 1.12 reads a function without a name there from the third new line on, also when a comment
  stands in the line. The printer writes no new line there.
- `unsafe_store!` gives no value and needs a value of the exact type. Julia gives the address back and converts the value. `unsafe_load` of a `Ptr{Cvoid}`
  is refused, where Julia gives `nothing`. `unsafe_string` with a count that no run has room for ends the run as a full memory does, where Julia throws an
  `OutOfMemoryError`.
- `hasmethod` ends the run for two methods without a winner where Julia can have one. For other pairs, it gives `false` as in Julia. With written types, the compiler refuses each question
  that two methods fit without a winner.
- A `which` of a type, such as `which(Label, Tuple{Int})`, and of a function in a variable is refused. The run ends when the method has a type parameter at two places, as `same(first::T, second::T) where {T}`, or in a part that repeats, as `join_all(items::T...) where {T}`. It also ends when the method has a `Val{:dark}`, or is one of the language itself, but for the `show` of a struct.
- A `hasmethod` or an `invoke` with `typeof` of a value of an open type takes no union and no `Type{<:Item}` at another place.
- An `invoke` with `Type{Label}` in its `Tuple{…}` throws a `TypeError` for another value, and the exception names `Type` without the braces.
- `invoke` of a struct with the default constructor is refused.
- In an `invoke`, the value at the place of `typeof(x)` is `x` itself, when `x` has an open type.
- A warning for two methods without a winner comes from the meets of the call and two methods. It can name meets where a third method wins
  for each list of exact types below them, as `Test.detect_ambiguities` of Julia does. A call with more than 64 lists of meets gets a warning that names none of them.
- The print of a union names its members with `Missing` and `Nothing` first and the others in the order of their names. Julia puts the types without fields
  first, then the types whose values hold no pointer, and then the others, each group in the order of the names.
- A variable with values of two types has the type of `typejoin`, such as `Real`, and no union, except one with `Nothing`. The compiler of Julia can know `Union{Float64,Int}` there. A program sees no difference in the values and their types. Only a place that
  needs an exact type refuses the variable. [`name::Union{Float64,Int} = value`](#the-type-of-a-variable) names the union.
- Julia takes the type of a variable at a later value too, such as `limit = 1` and then `limit::Any = "none"`, and at a part of `a::Int, b = pair`. Both are refused.
