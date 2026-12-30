# An order is a value

Status on 2026-12-30: approved by the owner ("yes, Way 1", 12:49) for a branch. A land needs a new word. Decision [329](../../documentation/design/architecture-decisions.md#329-an-order-is-a-value-with-a-plain-name).

Julia has values that describe an order, in its module `Base.Order`. Giulia has only the keywords `lt`, `by` and `rev` of a sort:

```julia
sort(words; order = By(length, Reverse))    # the longest word first
```

Packages of Julia name such a value in their types and in their methods, for example a heap with a field `ordering::Ordering`. A count of the converter found 130 methods of packages that need only these names, and 192 that need them beside other things.

## The names

`Ordering`, `Forward`, `Reverse`, `By`, `Lt`, `Perm`, `ReverseOrdering`, `ForwardOrdering`, `DirectOrdering`, `lt`, `ord` and `ordtype` are plain names of the library now. In Julia, a program gets them with `using Base.Order`.

- **A program can not use these names for its own things** while it has the library. No Julia source of the owner does.
- **When Giulia gets [namespaces](a-name-belongs-to-a-namespace.md), they move to `Base.Order`.** The step that gives the library its namespaces must do it. The names stand together at the start of `library/order.gl`.

## Steps

- [ ] **1. The values.** The types, the two constants, `reverse` of an order, `lt`, `ord` and `ordtype`, as in `base/ordering.jl` of Julia.
- [ ] **2. The keyword `order`** of `sort`, `sort!`, `sortperm`, `issorted`, `searchsortedfirst` and `searchsortedlast`, and an order as the last argument of the last three. `rev` takes `nothing` too, as in Julia. The sorts compare with `lt(order, a, b)`, so a method of `lt` of the program decides.
- [ ] **3. The comparison with stock Julia** in [OrderValueTest.jl](../../test/OrderValueTest.jl): each function with random lists, known and open types, and with `By` and `Perm` inside each other. *Done when* no result differs.
- [ ] **4. The price:** the load of the library, the sizes of small executables with a sort, and the time of a sort. *Done when* a sort of a known list is not slower and not larger than on `main`.
- [ ] **5. The count:** how many of the 130 methods work.

## Facts of the implementation

- **`ReverseOrdering` of a `By` or a `Perm`, and `lt` of a `By`, call themselves for the order inside,** so they need a written result type: `By`, `Perm` and `Bool`. The compiler then does not know the exact type of `ReverseOrdering(By(f, By(g)))`, and a
  sort with this order selects its methods in the run. The opposite of `By(f)` has a method with an exact type.
- **`By(f)` has the written result type `By{T,ForwardOrdering}`,** because a method that takes a closure of its caller needs one. `ord` and `reverse` have none, so they take no order with a closure of the same method.
- **A sort with `rev = true` keeps the exact type.** The function `combine_reversed` puts the opposite order into the `By` from the start, which gives the same value as Julia.
- **`lt` with an order** other than `Forward` and `Reverse` throws an `ErrorException`, as in Julia.
- **`ord` is three functions with tests of the types,** such as `if lt isa typeof(isless)`. The compiler leaves a test of a known type out, so each call has the exact type of its order. The same code with one method for each pair of types cost
  0.3 % more for the load of the library.

## What the library does not have

These functions of Julia take an order too, and the library lacks the function itself: `searchsorted`, `insorted`, `partialsort`, `partialsort!`, `partialsortperm`, `partialsortperm!`, `sortperm!`, `sortslices`, `sort` of a tuple, `sort` of a matrix with `dims`, `sort!(items, algorithm, order)`,
`sort!(items, first, last, algorithm, order)`, and the keywords `alg` and `scratch` of each sort. `issorted` takes a list, and in Julia each collection.
