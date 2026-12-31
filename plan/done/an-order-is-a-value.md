# An order is a value

Status on 2026-12-30: complete. The owner approved the work ("yes, Way 1", 12:49), and the land with the two larger sizes of step 4 ("Yes to both", 20:10). Decision [329](../../documentation/design/architecture-decisions.md#329-an-order-is-a-value-with-a-plain-name).

Julia has values that describe an order, in its module `Base.Order`. Giulia has only the keywords `lt`, `by` and `rev` of a sort:

```julia
sort(words; order = By(length, Reverse))    # the longest word first
```

Packages of Julia name such a value in their types and in their methods, for example a heap with a field `ordering::Ordering`. A count of the converter found 130 methods of packages that need only these names, and 192 that need them beside other things.

## The names

`Ordering`, `Forward`, `Reverse`, `By`, `Lt`, `Perm`, `ReverseOrdering`, `ForwardOrdering`, `DirectOrdering`, `lt`, `ord` and `ordtype` are plain names of the library now. In Julia, a program gets them with `using Base.Order`.

- **A program can not use these names for its own things** while it has the library. No Julia source of the owner does.
- **When Giulia gets [namespaces](../pending/a-name-belongs-to-a-namespace.md), they move to `Base.Order`.** The step that gives the library its namespaces must do it. The names stand together at the start of `library/order.gl`.

## Steps

- [x] **1. The values.** The types, the two constants, `reverse` of an order, `lt`, `ord` and `ordtype`, as in `base/ordering.jl` of Julia.
- [x] **2. The keyword `order`** of `sort`, `sort!`, `sortperm`, `issorted`, `searchsortedfirst` and `searchsortedlast`, and an order as the last argument of the last three. `rev` takes `nothing` too, as in Julia. The sorts compare with `lt(order, a, b)`, so a method of `lt` of the program decides.
- [x] **3. The comparison with stock Julia** in [OrderValueTest.jl](../../test/OrderValueTest.jl): each function with random lists, known and open types, and with `By` and `Perm` inside each other. *Done when* no result differs.
- [x] **4. The price:** the load of the library, the sizes of small executables with a sort, and the time of a sort. Measured on 2026-12-30 against 10aeb6a1b, the library before this branch:
  - *The load* of the library needs 17,497 M instructions in place of 17,206 M, 1.7 % more. This number has the four small functions of the branch in it.
  - *Three sorts of 20,000 numbers* in an executable need 48 M instructions in place of 283 M, and `sortperm` 87 M in place of 658 M. With `by` or `lt` the number stays (3 % less and 2.5 % more).
  - *An executable with a sort or a search is 13 kB larger* (404,513 to 417,825 bytes, 3.3 %), because an order of the keyword `order` can be each order, so each method of `lt` stands in it. With `sortperm` of a known list it is 125 kB smaller, and with `sortperm` of a list of an open type 4.5 % larger.
  - A sort of a known list is not larger only when the value of a keyword gives a type parameter its type. That is a change of the compiler.
- [x] **5. The count:** how many of the methods work. A new count of the converter on 2026-12-30, with DataFrames and the 17 packages below it, found 219 methods that need only these names. With this library, 214 of them get a text in Giulia: 4 of the others name the
  type `Reverse` of `Base.Iterators`, and 1 adds a method to `Perm`. The edit accepts 84 of the 214 texts, and no error is about the order values. 96 texts have no error of their own, but call something that is refused or missing. 30 name something of the package that has no text yet, 3 are refused for
  another cause, and 1 was not sent. No method ran.

## Facts of the implementation

- **`ReverseOrdering` of a `By` or a `Perm`, and `lt` of a `By`, call themselves for the order inside,** so they need a written result type: `By`, `Perm` and `Bool`. `By(f, Reverse)` has an exact type, and `ReverseOrdering(By(f))` has the type `By`.
- **`By(f)` has the written result type `By{T,ForwardOrdering}`,** because a method that takes a closure of its caller needs one. `ord` and `reverse` have none, so they take no order with a closure of the same method.
- **The body of a method with keywords knows no exact type of `lt`, `by` and `order`,** because the value of a keyword gives a type parameter no type. A sort that gave the combined order on as an open value needed 3.8 times the instructions of `main`, and each executable
  with a sort was 174 kB larger: the general code of the sort and of the constructors of the orders can throw an exception of an open type, whose print has 107 kB. So the keywords go into one struct with an exact type, `KeywordOrder`, and only the calls of its
  fields are open.
- **A sort by `isless` and `identity` gives `Forward` or `Reverse` on,** so its code is exact.
- **`ord` with `rev = true` gives the order `ReverseOrdering(order)` on before it makes a `By`,** so its result has an exact type and is the same value as in Julia.
- **The opposite of a `Perm` is no exchange of the two values:** two places with equal items keep the order of their numbers. So a sort with `rev = true` and an order calls `ReverseOrdering(order)`.
- **`lt` with an order** other than `Forward` and `Reverse` throws an `ErrorException`, as in Julia.
- **`combine_order` is one function with tests of the types,** such as `if lt isa typeof(isless)`. The compiler leaves a test of a known type out, so each call has the exact type of its order. The same code with one method for each pair of types cost
  0.3 % more for the load of the library.

## What the library does not have

These functions of Julia take an order too, and the library lacks the function itself: `searchsorted`, `insorted`, `partialsort`, `partialsort!`, `partialsortperm`, `partialsortperm!`, `sortperm!`, `sortslices`, `sort` of a tuple, `sort` of a matrix with `dims`, `sort!(items, algorithm, order)`,
`sort!(items, first, last, algorithm, order)`, and the keywords `alg` and `scratch` of each sort. `issorted` takes a list, and in Julia each collection.
