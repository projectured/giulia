# The language of today

> **Kind:** reference · **For:** user, developer · **Status:** current · **Stands on:** [architecture-decisions.md](../../design/architecture-decisions.md)

The language is a part of Julia. A program that the compiler accepts is also a program of stock Julia, and it gives the same result there, also
when the run ends with an error ([decision 1](../../design/architecture-decisions.md#1-a-subset-of-julia-with-the-same-result)). This document
lists each construct that the compiler accepts today. The compiler itself uses nothing else.

## What a program holds

A program holds structs, functions and constants. The top level of a text holds nothing else.

| Definition | Form |
| --- | --- |
| a struct that can not change | `struct Name` … `end`, with a type for each field |
| a struct that can change | `mutable struct Name` … `end` |
| a method | `function name(argument::Type)` … `end`, with an optional `::Type` after the arguments |
| a function without a method | `function name end` |
| a constant | `const NAME = value`, where the value is an integer, `true`, `false` or a text |

A function can have many methods. A call selects the method whose argument types are exactly the types of the values, and the compiler
selects it before the program runs.

A function whose name starts with `test_` and that has no argument is a test. A test must give a `Bool`.

## The types

| Type | What it is |
| --- | --- |
| `Int`, `UInt8`, `Int32`, `UInt32`, `UInt64` | the five types of numbers |
| `Bool` | `true` or `false` |
| `String` | a text. Its bytes do not change. |
| `Ptr{UInt8}` | an address for C |
| `Vector{T}` | an array, where `T` is each of these types or a struct |
| the name of a struct | a struct of the program |
| `Cvoid` | only as the result type of a `ccall` |

A struct that can not change lies inside the value that holds it. A struct that can change, an array and a text is an address
([machine-code.md](machine-code.md#what-belongs-to-the-code)).

## The statements

| Statement | Form |
| --- | --- |
| an assignment | `name = value`, `value.field = other`, `values[index] = other` |
| a condition | `if` … `elseif` … `else` … `end`. An `if` is a statement and gives no value. |
| a loop | `for name in first:last`, `for name in values`, `while condition` |
| the end of a pass or of a loop | `continue`, `break` |
| the end of a function | `return value`, or a plain `return` in a function that gives no value |
| a call | each call can be a statement, such as `push!(values, 1)` |

## The expressions

| Expression | Form |
| --- | --- |
| a number, a `Bool`, a text | `12`, `1_000`, `true`, `"text"`. A text has `\n`, `\t`, `\r`, `\\`, `\"` and `\$` as the only signs that start with `\`. |
| an operator | `+`, `-`, `*`, `<`, `>`, `<=`, `>=`, `==`, `!=`, `&&`, `\|\|`, `!`, `&`, `\|`, `<<`, `>>>` |
| a function for numbers | `div`, `rem`, `xor` |
| a change of the type of a number | the type as a function, such as `Int(x)` and `UInt8(x)`. A number that does not fit ends the run. |
| a new struct | the name of the struct with a value for each field |
| a field | `value.field` |
| an array | `T[]`, `[a, b]`, `values[index]`, `length`, `push!`, `pop!`, `copy` |
| a text | `codeunit`, `ncodeunits`, `==`, and `String(copy(bytes))` |
| an error | `error(text)` ends the run |
| a call of C | `ccall((:name, LIBRARY), Result, (Type,), value)`, where `LIBRARY` is a constant with the name of the library |
| the memory | `GC.gc()`, `objectid(value)`, `fix_address!(value)`, `free_address!(value)` ([memory.md](../runtime/memory.md)) |

A call of C takes and gives only numbers, `Bool` and `Ptr{UInt8}`. A text or an array goes to C as `Ptr{UInt8}`.

`fix_address!` and `free_address!` are not functions of stock Julia. The file that gives a program to stock Julia defines them there, and
they only keep the value alive ([decision 93](../../design/architecture-decisions.md#93-fix_address-and-free_address-are-functions-that-the-compiler-knows)).

## The cases where the result of Julia needs care

- An index outside an array, a division by zero, a number that does not fit and a `pop!` of an empty array end the run in both systems.
- Julia makes a new variable in each pass of a loop when the first assignment is in the loop. The compiler rejects a read of such a variable
  after the loop.
- `String(bytes)` empties the array in Julia. So the language accepts only `String(copy(bytes))`.
- A name has only ASCII letters, digits, `_` and `!`
  ([decision 30](../../design/architecture-decisions.md#30-names-have-only-ascii-letters-and-the-reader-is-our-own)).

## What the compiler says about a text that it rejects

The parser knows the syntax of Julia so far that it finds the end of each construct. So a construct outside the language gives a message at its
place, and the definitions after it are read. An error belongs to one definition. A definition that needs one with an error is *blocked*: it has
no error of its own, and it can not run.

| Message | When |
| --- | --- |
| `this is not in the language` | a construct of Julia that the language does not have |
| ``the top level holds only `struct`, `function` and `const` `` | another construct at the top level |
| ``an `if` is a statement and gives no value`` | an `if` in the place of a value |
| ``the operators are `+`, `-`, …`` | another operator |
| ``write a constant as `const NAME = value`, …`` | a constant with a computed value |
| ``write a loop as `for name in first:last`, …`` | another form of loop |
| ``write a call of C as `ccall((:name, LIBRARY), …)`, …`` | another form of `ccall` |
| ``write a function as `function name(argument::Type)`, …`` | the short form `f(x) = …`, or an argument without a type |
| ``a type is `Int`, `UInt8`, …`` | another type |
| ``C takes and gives only numbers, `Bool` and `Ptr{UInt8}`; …`` | another type in a `ccall` |

The messages are constants at the start of [Parser.gl](../../../compiler/Parser.gl) and in [Reader.gl](../../../compiler/Reader.gl).

## What the language does not have

The language has no macros, no global state, no closures, no abstract types, no type parameters of the program, no `try`, no tasks, no floats
and no `Dict`. Each of them has a plan:

| Not in the language | Plan |
| --- | --- |
| abstract types, type parameters, a call that selects its method in the run | [a-call-selects-its-method-when-the-program-runs.md](../../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) |
| a field by its name on a value of an open type | [a-field-is-found-by-its-name.md](../../../plan/pending/a-field-is-found-by-its-name.md) |
| macros | [the-macros-are-a-program-of-their-own.md](../../../plan/pending/the-macros-are-a-program-of-their-own.md) |
| floats, dictionaries, exceptions, closures, keywords and the other values of Julia | [the-language-gets-the-values-of-julia.md](../../../plan/pending/the-language-gets-the-values-of-julia.md) |
| tasks, files and processes | [a-program-has-tasks-files-and-processes.md](../../../plan/pending/a-program-has-tasks-files-and-processes.md) |
| weak references | [the-program-gets-its-memory-back.md](../../../plan/pending/the-program-gets-its-memory-back.md) |

[delivery-roadmap.md](../../requirement/delivery-roadmap.md) gives the state of each plan.
