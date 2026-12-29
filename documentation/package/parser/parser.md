# The parser as a function for a program

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [language.md](../compiler/language.md), [compiler.md](../compiler/compiler.md), [program.md](../compiler/program.md)

A program can read code of Giulia when it runs. The function `parse_code` takes a text and gives its code as a value of the type `Code`. An editor for code needs this, and a macro gets its code in the same form.
This document says what a `Code` is, how a program gets the function, and why it works in this way.

```julia
code = parse_code("limit + 1")
code.head           # :call
code.args           # Any[:+, :limit, 1]
```

## What a Code is

`Code` is a struct with the two fields `head::Symbol` and `args::Vector{Any}`. Its tree is that of an `Expr` of Julia. The value of `parse_code` and each part in `args` is one of these:

| Part | Example of the text | The value |
| --- | --- | --- |
| a construct | `limit + 1` | `Code(:call, Any[:+, :limit, 1])` |
| a name | `limit` | `:limit` |
| a number, a text without `$`, a character, `true` or `false` | `1.5`, `"a"`, `'a'` | the value itself |
| a symbol | `:size` | `Code(:quote, Any[:size])` |
| a command | `` `git log $name` `` | `Code(:macrocall, Any[Symbol("@cmd"), "git log $name"])`, with one space between two words |

**The text** has expressions, statements and definitions. For more than one of them, the value is a `Code` with the head `:toplevel`, and each of them is a part. For one, it is the code of this one:

```julia
parse_code("limit = 1")                       # Code(:(=), Any[:limit, 1])
parse_code("limit = 1\nwrap(limit)")          # Code(:toplevel, Any[Code(:(=), Any[:limit, 1]), Code(:call, Any[:wrap, :limit])])
```

It can hold what [the code for a macro](../compiler/language.md#macros) can hold, and it can also be a `macro`. Each other text throws a `CodeException`, which has the
line and the message of the compiler. `parse_code` checks the forms of the text, and not what only a whole program shows, such as whether a name has a definition.

**A tree has no numbers of lines, and mostly one form for one meaning.** Julia has more than one tree in these cases:

| Text | The one tree |
| --- | --- |
| `x -> x`, `(x,) -> x`, `function (x) x end` | the head `:->` and a tuple with the arguments |
| `(x; size = 2) -> x` | the tuple of the closure starts with a part `Code(:parameters, …)`, as for `(x, y; size = 2) -> x` |
| `map(list) do x … end` | the call with this closure as its first value |
| `f(x) = x` and `function f(x) x end` | the head `:function` |
| `elseif` | an `:if` in the block of the `else`; an empty block of an `else` is not there |
| `a + b + c` | `(a + b) + c` |
| `a; b` in one line | the code of `a` and `b` in two lines: each one is a part of the one `:toplevel` |
| `f(; size)`, `(size = 1,)`, `(; size = 1)` | a part `Code(:parameters, …)` with a `Code(:kw, Any[:size, …])` for each name |
| `requires(x > 0, 1)` | `requires(x > 0)`, because 1 is the level of each `requires` without a number |
| a short form, such as `total += 1`, `a < b < c`, `2x`, `a ≤ b` and `for i in a, j in b` | its long form: `total = total + 1`, `a < b && b < c`, `2 * x`, `a <= b` and a loop in a loop |
| `@inline`, `@inbounds`, `@simd` and `@nospecialize` | the code without the mark, because Giulia does not use it |

**A value that a long form has two times, and that runs one time,** has the head `:kept`. The first use has a number and the value, and the second one has only the number. So `1 < f(x) < 3` is
`Code(:&&, Any[Code(:call, Any[:<, 1, Code(:kept, Any[1, Code(:call, Any[:f, :x])])]), Code(:call, Any[:<, Code(:kept, Any[1]), 3])])`. The numbers start at 1 in each text and in each `quote`. A name, a type and a literal
stand two times in the tree. A `break` that ends more than one loop has their count, as `Code(:break, Any[2])`.

**Two values of the type `Code` are not equal with `==`,** as two values of another struct. `repr(code)` gives a text that a test can compare. The language has no symbol with the name of a keyword or of an operator, so write
`Symbol("if")` in the place of `:if`.

## How a program gets it

One command brings the function and all that it uses into a branch:

```
giulia merge giulia-parser main --only parse_code --with-used
```

- **The branch `giulia-parser` has the parser of the compiler itself.** Each merge from it first gives it the files beside the program `giulia`: the files of the compiler that read a text, and [Code.gl](../../../parser/Code.gl).
  The file [parser/groups](../../../parser/groups) names them. A clone copies these files into its store at the first start, so the parser in a store always has the version of its server.
  The first merge in a store makes the branch, which needs about 2 seconds and 30 MB. An edit of this branch does not stay.
- **After a new version of Giulia,** `giulia merge giulia-parser main --known --with-used` brings the changes of the parser to the definitions that the program has.
  A definition that the new version does not have stays in the program, and the answer lists it in `deleted`.
- **The program gets 1,323 definitions,** in the groups `compiler/…` and `parser/Code.gl`. Their names are names of the program then. When the program has a struct `Node` of its own, two things have this name, and each new use needs
  [the number of the thing](../compiler/program.md). When it has none, a text with `struct Node` changes the struct of the parser. So give your struct another name, or give the one of the parser another name with `giulia rename`.
- **An executable gets only what its function calls.** With the merge and without a call of `parse_code`, it has the size that it had before. A call adds about 640 KB.

## Why it works in this way

- **There is one parser.** A second one for programs would need each new form of the language a second time, and the two would soon differ.
- **A merge makes the branch,** so a store without a program that reads code has nothing of it. The branch `tools` comes from files in the same way ([agent-tools.md](../../design/agent-tools.md#code-that-changes-the-program)).
- **A thing of a branch from files gets its long number from its name,** the kind of the definition and the name of the branch, and for a method from the types of its arguments. So the parser has the same things in each store. When two
  people take it in two stores and then exchange their programs with git, each definition is there one time.
- **`Code` is not named `Expr`,** because its trees differ from those of `Expr` in the cases of the table above. A program for `Expr` would give another result without an error.

## Limits of today

- An error in one statement is an error for the whole text.
- `parse_code` knows no code of Julia that Giulia does not know, such as `a ? b : c` or a `module`.
- Nothing gives the text of a `Code` back.
- The names of the parser are names of the program, because the language has no modules.

[ParseCodeTest.jl](../../../test/ParseCodeTest.jl) compares the trees with those of the parser of Julia, and [ParseCodeTest.gl](../../../test/ParseCodeTest.gl) calls the function in a program of Giulia.
