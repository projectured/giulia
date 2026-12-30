# Two equal closures are the same

> **Status (2026-12-29):** way B is built. The owner approved it on this day ("I agree with B now and later A if needed"), and then its land ("Land all and push"). Way A has no word yet.
> The details below are proposals of the assistant.

## 1. The goal

Two closures are the same for `===` when they are one closure of the text with the same values of its variables. The guide of the language says so, and stock Julia does it. Giulia
gives `false` when two machine codes of the method made them. This is fault 109.

```julia
function make(value::T) where {T}
    return other -> other + 1
end

make(1) === make("a")          # Julia: true, Giulia: false
```

The type of a closure names the code that makes it: `Closure {1, make(Any) where {Int}}` and `Closure {1, make(Any) where {String}}`. Two values of different types are never the same.

| Call | Julia | Today | After the work |
| --- | --- | --- | --- |
| `make(1) === make("a")` | `true` | `false` | `true` |
| `make(1) === make(hide(1))`, where `hide` gives an `Any` | `true` | `false` | `true` |
| `through_make(1) === through_make("a")`, where `through_make(value)` returns `make(value)` | `true` | `true` | `true` |
| `make(1) === through_make(1)` | `true` | `false` | `true` |

The branch `exact-codes-for-each-method` makes more exact codes, so a program sees the fault more often there. This work comes first, and the exact codes land on top of it.

## 2. What Julia does

The type of a closure in Julia names three things, tested with stock Julia:

- the method and the place of the closure in it,
- the type of each captured value **in the run**, also when the variable has the type `Any`,
- each type parameter that the body uses. `() -> T[]` has the type parameter `Int64` for `make(1)`, and `other -> other + 1` has none.

So two closures of one place are the same when the used type parameters and the captured values are the same.

## 3. The design of way B

The types stay as they are, and the comparison changes. So no name of a type, no selection of a method and no rule of an update of an instance changes.

- **The place of a closure.** The description of its type gets the number of its place in the text: the method without the types of its code, and the number of the closure. A type with
  a closure in its braces, such as `Held{F}`, has such a number too.
- **`===`, `==` and `isequal`** compare two values with different types when the two types have the same place. They then compare the used type parameters, and each pair of captured
  values with its own types, because one code can hold an `Int` and the other one an `Any` with an `Int`.
- **`objectid` and `hash`** start from the number of the place, and mix the used type parameters in place of the address of their list.
- **The machine code** gives `false` for two different exact types today. For two types with one place, it asks the run process.
- **`typeof`.** Two types of one place are the same when the types of all captured values are known and equal, and the used type parameters too. When the compiler and the run can not
  know it, because a variable has an open type, the comparison of the two types ends the run with a message, as `isbitstype` does for such a type today. It never gives a wrong answer.
- **What stays:** a method `f(a::F, b::F) where {F}` still sees two types. It is so on `main` too. A probe of 17 cases with stock Julia found three more places: `value isa F`, `S <: T` and the type of `[a, b]`.

**A value that is no closure must not get slower.** The new path starts only after the two type numbers differ.

## 4. The steps

- [x] 1. The tests: `test/adversarial/ClosureOfTwoCodes.jl` becomes a normal test, [ClosurePlaceTest.jl](../../test/ClosurePlaceTest.jl), with the table of section 1, and with a `Held{F}`, a tuple, a captured `Any`, a captured closure, a used type
  parameter, the keys of a `Dict` and of a `Set`, and `objectid`.
- [x] 2. The place in the description, and `===`, `==` and `isequal` in the run process and in the machine code.
- [x] 3. `objectid` and `hash`.
- [x] 4. The comparison of two types of closures. `typeof(a) === typeof(b)` has the two values, so the run process compares the types of the values in the variables and gives the answer of Julia. `S === T` of two type
  parameters has only the types. It ends the run with a message when a variable has an open type, also for two equal type numbers, because Julia can have two types there.
- [x] 5. A random comparison `closures` with stock Julia: `===`, `isequal`, `hash`, and the keys of a `Dict` and a `Set`, for closures from exact codes and from general ones.
- [x] 6. The documents: the guide of the language, the description of a type, and decision 314.
- [x] 7. The measures. The instructions of one comparison, `main` and then this branch: two numbers 30 and 17, two texts 61 and 49, two small structs 136 and 127, two tuples 322 and 301, two types 112 and 92,
  `typeof(a) === typeof(b)` 15 and 18, `objectid` of a small struct 244 and 249. Two closures of two codes need 340 to 726, and two structs with such closures 832. `main` gave a wrong answer there. The exact rows of the repository are those of the joined land.
- [x] 8. The merge of `main` with the common land. The owner gave the word for the land on 2026-12-29, together with the other branches of the language. They land as one branch, `language-joined`, with one seed.

**What the work found:**

- **A mark in the description** says that a type names a closure with a place. It is the lowest bit of the place of the types in the braces, so no description of another type grows. The comparison of two values with two type numbers reads only this mark.
- **A type as a value** is compared by the mark too. When both types are known and one of them has no mark, the code compares two addresses as before.
- **Two equal types can have one `objectid` with a third one:** the `objectid` of the type of a closure comes only from its place, because one code can know a type of a variable that another code does not know.
- **A type parameter that stands only in an argument, in the result or in a default of a closure** ends the run in a general code. The language does not have it yet, so no answer is wrong there.
- **Two closures that are not the same can have one `objectid`,** for the same reason. The comparison `closures` counts them: 8 of 14,400 comparisons. Each answer of `===`, `isequal`, a `Dict` and a `Set` was that of Julia.
- **A walk over a tuple in the function of `===`** cost each other comparison a frame of the stack. It has a function of its own now.
- **For the exact codes on top of it:** each method that can have an exact code then needs a place for its closures, also one without a written type parameter (`has_closure_place`). Then the rule "a method that makes a closure runs its general code" of decision 299 can go away.

## 5. Later: way A, the type of Julia

**This step has no word of the owner.** Its condition is a real program that compares the types of closures, or that selects a method by two equal ones.

The type of a closure then names what Julia names: `Closure {1, make(Any) where {*}; Int}`, with the captured types and the used type parameters. What it changes:

- **The checker:** the layout and the check of the body come from the type alone, and never from the exact code around it. A closure that captures a closure needs a limit for the depth of its type.
- **The general code** makes the type in the run, as it makes `Box{T}`, because only the run knows the types of the captured values. It reads the variables of the closure by the description.
- **The kept answers and the store:** all names of closure types change. An edit that changes the type of a captured variable changes the name, so each code with this name is made again.
- **The update of an instance** compares two closures by their type and their number, and **the builder of executables** finds the closures by their methods.
- **The size** is large. About 200 lines in 41 files know the form or the kind of the type of a closure, and about 20 of them read its method or its number. This is an estimate from reading.
