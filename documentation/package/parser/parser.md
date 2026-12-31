# The parser as a function for a program

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [language.md](../compiler/language.md), [compiler.md](../compiler/compiler.md), [program.md](../compiler/program.md)

A program can read code of Giulia when it runs. Two functions take a text and give its code as a value of the type `Code`, and a third one changes such a value:

- **`parse_code` gives the meaning.** Two texts with one meaning mostly have one tree. A macro gets its code in the same form, and a program that runs code needs it.
- **`parse_written_code` gives the text as a person wrote it,** in the form of the parser of Julia. An editor for code needs this.
- **`convert_julia_code` gives the code of the language for a tree of the parser of Julia.** A program that runs a text of Julia needs this.

This document says what a `Code` is, how a program gets the functions, and why they work in this way. [run-code.md](run-code.md) says how a program runs a `Code`.

```julia
code = parse_code("limit + 1")
code.head           # :call
code.args           # Any[:+, :limit, 1]

parse_code("total += 1")              # Code(:(=), Any[:total, Code(:call, Any[:+, :total, 1])])
parse_written_code("total += 1")      # Code(:toplevel, Any[Code(:+=, Any[:total, 1])])
```

## What a Code is

`Code` is a struct with the two fields `head::Symbol` and `args::Vector{Any}`: the head says what the code is, and `args` has its parts. The value of `parse_code` and each part in `args` is one of these:

| Part | Example of the text | The value |
| --- | --- | --- |
| a construct | `limit + 1` | `Code(:call, Any[:+, :limit, 1])` |
| a name | `limit` | `:limit` |
| a number, a text without `$`, a character, `true` or `false` | `1.5`, `"a"`, `'a'` | the value itself |
| a symbol | `:size` | `Code(:quote, Any[:size])` |
| a command | `` `git log $name` `` | `Code(:macrocall, Any[Symbol("@cmd"), "git log $name"])`, with one space between two words |
| a pattern, or the text of a change | `r"[a-z]+"i`, `s"\1"` | `Code(:macrocall, Any[Symbol("@r_str"), "[a-z]+", "i"])`, `Code(:macrocall, Any[Symbol("@s_str"), "\\1"])` |

**The text** has expressions, statements and definitions. For more than one of them, the value is a `Code` with the head `:toplevel`, and each of them is a part. For one, it is the code of this one:

```julia
parse_code("limit = 1")                       # Code(:(=), Any[:limit, 1])
parse_code("limit = 1\nwrap(limit)")          # Code(:toplevel, Any[Code(:(=), Any[:limit, 1]), Code(:call, Any[:wrap, :limit])])
```

It can hold what [the code for a macro](../compiler/language.md#macros) can hold, and it can also be a `macro`. Each other text throws a `CodeException`, which has the
line and the message of the compiler. `parse_code` checks the forms of the text, and not what only a whole program shows, such as whether a name has a definition.

**One expression behind `->`, or behind the `=` of a function, is the value of the function, so its tree has a `return`.** A block of lines has only the `return` of its text:

```julia
parse_code("x -> f(x)")                       # Code(:->, Any[Code(:tuple, Any[:x]), Code(:block, Any[Code(:return, Any[Code(:call, Any[:f, :x])])])])
parse_code("x -> begin f(x) end")             # Code(:->, Any[Code(:tuple, Any[:x]), Code(:block, Any[Code(:call, Any[:f, :x])])])
```

**A tree has no numbers of lines, and mostly one form for one meaning:**

| Text | The one tree |
| --- | --- |
| `x -> x`, `(x,) -> x`, `function (x) return x end` | the head `:->`, a tuple with the arguments, and a block with the `return` |
| `(x; size = 2) -> x` | the tuple of the closure starts with a part `Code(:parameters, …)`, as for `(x, y; size = 2) -> x` |
| `map(list) do x … end` | the call with this closure as its first value |
| `f(x) = x` and `function f(x) return x end` | the head `:function` |
| `elseif` | an `:if` in the block of the `else`; an empty block of an `else` is not there |
| `a + b + c` | `(a + b) + c` |
| `(<:)(a, b)` | `a <: b`, with the head `:<:` |
| `a; b` in one line | the code of `a` and `b` in two lines: each one is a part of the one `:toplevel` |
| `f(; size)`, `(size = 1,)`, `(; size = 1)` | a part `Code(:parameters, …)` with a `Code(:kw, Any[:size, …])` for each name |
| `requires(x > 0, 1)` | `requires(x > 0)`, because 1 is the level of each `requires` without a number |
| a short form, such as `total += 1`, `a < b < c`, `2x`, `a ≤ b` and `for i in a, j in b` | its long form: `total = total + 1`, `a < b && b < c`, `2 * x`, `a <= b` and a loop in a loop |
| `@spawn x` and `Threads.@spawn x` | `Threads.@spawn x` |
| `@inline`, `@inbounds`, `@simd` and `@nospecialize` | the code without the mark, because Giulia does not use it |

**A value that a long form has two times, and that runs one time,** has the head `:kept`. The first use has a number and the value, and the second one has only the number. So `1 < f(x) < 3` is
`Code(:&&, Any[Code(:call, Any[:<, 1, Code(:kept, Any[1, Code(:call, Any[:f, :x])])]), Code(:call, Any[:<, Code(:kept, Any[1]), 3])])`. The numbers start at 1 in each text and in each `quote`. A name, a type and a literal
stand two times in the tree. A `break` that ends more than one loop has their count, as `Code(:break, Any[2])`.

**An update of a field with `@atomic` keeps its short form.** `@atomic item.count += 1` is `Code(:macrocall, Any[Symbol("@atomic"), Code(:+=, …)])`. Its read and its write are one step for the other tasks, and in
`@atomic item.count = @atomic(item.count) + 1` they are two. An order stands before the use, as in Julia: `Code(:macrocall, Any[Symbol("@atomic"), Code(:quote, …), …])`. `parse_code` leaves `:sequentially_consistent` out, because it is the usual one.

**Two values of the type `Code` are not equal with `==`,** as two values of another struct. `repr(code)` gives a text that a test can compare. The language has no symbol with the name of a keyword or of an operator, so write
`Symbol("if")` in the place of `:if`.

## The code of a text as it was written

`parse_written_code` gives the tree of `Meta.parseall` of Julia for the same text. It differs from that tree only in these points:

- It has no numbers of lines.
- A symbol such as `:size` is `Code(:quote, Any[:size])`, as in `parse_code`.
- `ccall(:jl_set_task_tid, …)` has the type `Cint`, also when the text has its other name `Int32`.
- The name of a macro is a symbol, such as `Symbol("@cmd")` for a command, `Symbol("@r_str")` for a pattern and `Symbol("@doc")` for a text above a definition. Julia has a `GlobalRef` there.
- The [comments](#comments) are in the tree, and also the [statements that are not in the language](#statements-that-are-not-in-the-language).

So each row of the table above has its own tree here: `x -> x` is another one than `(x,) -> x` and has no `return`, an `elseif` has the head `:elseif`, `a + b + c` is one call with three values, `a < b < c` has the head `:comparison`, and a mark such
as `@inbounds` is a call of a macro.

- **The value is always a `Code` with the head `:toplevel`,** also for one statement and for a text without code. The statements of a line with a `;` are a `:toplevel` of their own inside of it, as in Julia.
- **The definitions of the top level are here,** also those that `parse_code` refuses: a text above a definition, `f(x::T) where {T} = x`, and the lines `maintains(…)`, `precompile(…)` and `keeps(…)`, which are calls in the tree.
  In `parse_code`, `f(x) = x` is a local function, because a macro can put it into a function, and such a function has no `where`.
- **What the tree of Julia does not have is not there:** empty lines, spaces, parentheses that change nothing, and the spelling of a number such as `1_000`. Only the comments are there.

### From the form of Julia to the code of the language

`convert_julia_code` takes a tree of `parse_written_code`, or another one with the form of `Meta.parse` of Julia. It gives the code that `parse_code` gives for a text with the same meaning:

```julia
tree = parse_written_code("x -> begin\n    y = 2 * x\n    y + 1\nend")
convert_julia_code(tree)                      # the tree of parse_code("x -> begin\n    y = 2 * x\n    return y + 1\nend")
```

- **Each function gets a `return` before its last value,** in each path of an `if`, a `try` and a `let`, because in Julia a function gives the value of its last statement. Only `parse_written_code` and this function have a rule for the form of Julia.
  A last statement without a value, such as a loop or `println(x)`, gets none.
- **Each short form gets its long form,** as in the table above, and a comment and a mark such as `@inbounds` go away.
- **Convert a tree of Julia one time, and no other tree.** The tree itself does not say which form it has: `(x, y) -> f(x)` of Julia has the tree of `(x, y) -> begin f(x) end` of the language.
- **A form that is not in the language** throws a `CodeException`. For the head `:error` of `parse_written_code`, it has the line and the message of this part.

### Comments

A comment is a part of the list of statements where it stands:

```julia
# The area of a box.
area(box) = box.width * box.height  # in square meters

Code(:toplevel, Any[Code(:comment, Any[" The area of a box.", :line]), Code(:(=), …), Code(:comment, Any[" in square meters", :behind])])
```

- **The first part is the text** behind the `#`, with its first space. For `#= … =#`, the head is `:long_comment`. When such a comment is the first thing of its line, each line after the first one loses the spaces that stand before the `#=`.
- **The second part is the place:** `:line` for a comment in a line of its own, and `:behind` for one behind code. A comment with `:behind` can be the first part of a block. It then stands in the line of the head, as in `if a  # b`.
- **A comment between the parts of a statement,** such as one between two arguments, stands before this statement, with `:line`.
- **A line such as `a; b` holds no comment.** Each comment between its first and its last sign stands before the line, with `:line`.

### Statements that are not in the language

`parse_written_code` throws no error. A statement that it can not read is a part of the tree, and the statements around it are read:

```julia
using Dates
limit = 10

Code(:toplevel, Any[Code(:error, Any["using Dates", 1, "`using Dates`: this is not in the language"]), Code(:(=), Any[:limit, 10])])
```

- **The parts are the letters of the statement, the line of the error in the whole text, and the message** that the `CodeException` of `parse_code` has.
- **Such a statement is one of the top level.** An error in the body of a function makes the whole function such a part, with the comments in it.
- **It ends where the parser of Julia ends it.** When it has no end, as in a text with a missing `end`, it has the rest of the text.

## How a program gets it

One command brings a function and all that it uses into a branch. For the other function, write `--only parse_written_code`:

```
giulia merge giulia-parser main --only parse_code --with-used
```

- **The branch `giulia-parser` has the parser of the compiler itself.** Each merge from it first gives it the files beside the program `giulia`: the files of the compiler that read a text, [Code.gl](../../../parser/Code.gl),
  [WrittenCode.gl](../../../parser/WrittenCode.gl), [CodeWriter.gl](../../../parser/CodeWriter.gl) and [JuliaCode.gl](../../../parser/JuliaCode.gl).
  The file [parser/groups](../../../parser/groups) names them. A clone copies these files into its store at the first start, so the parser in a store always has the version of its server.
  The first merge in a store makes the branch, which needs about 2 seconds and 30 MB. An edit of this branch does not stay.
- **After a new version of Giulia,** `giulia merge giulia-parser main --known --with-used` brings the changes of the parser to the definitions that the program has.
  A definition that the new version does not have stays in the program, and the answer lists it in `deleted`.
- **The program gets 1,536 definitions,** or 1,544 with `parse_written_code`, in the groups `compiler/…`, `parser/Code.gl` and `parser/WrittenCode.gl`. Only `Code`, `CodeException`, `parse_code`, `parse_written_code`, `convert_julia_code` and `write_code_text` have
  a name that a program can meet. Each other name has a prefix, so the struct `Node` of the parser is `CompilerNode` in the branch, and a program can have a `Node` of its own
  ([the names of the compiler](run-code.md#the-names-of-the-compiler)).
- **An executable gets only what its function calls.** With the merge and without a call of `parse_code`, it has the size that it had before. A call of `parse_code` adds about 700 KB, one of `parse_written_code` about 750 KB.

## Why it works in this way

- **There is one parser.** A second one for programs would need each new form of the language a second time, and the two would soon differ.
- **There are two functions, and no option of one function.** An executable then holds only the code of the function that it calls. A program that runs code must also get one tree for one meaning, or it has to know the short forms a
  second time.
- **The written form comes from the text.** Each node of the parser has its first and its last byte, so the text and the tree together say how a person wrote it. The tree of the compiler has no mark for this. The functions that make a `Code`
  have a type parameter for the maker, [Code.gl](../../../parser/Code.gl) has what both trees share, and [WrittenCode.gl](../../../parser/WrittenCode.gl) has a method for each form that the text decides.
- **A merge makes the branch,** so a store without a program that reads code has nothing of it. The branch `tools` comes from files in the same way ([agent-tools.md](../../design/agent-tools.md#code-that-changes-the-program)).
- **A thing of a branch from files gets its long number from its name,** the kind of the definition and the name of the branch, and for a method from the types of its arguments. So the parser has the same things in each store. When two
  people take it in two stores and then exchange their programs with git, each definition is there one time.
- **`Code` is not named `Expr`,** because its trees differ from those of `Expr` in the cases of the table above. A program for `Expr` would give another result without an error.

## Limits of today

- An error in one statement is an error for the whole text of `parse_code`.
- Both functions know no code of Julia that Giulia does not know, such as `a ? b : c` or a `module`.
- For Julia, a text in parentheses, such as `("The size.")`, also describes the definition below it. `parse_written_code` gives two statements.
- `write_code_text(code)` in [CodeWriter.gl](../../../parser/CodeWriter.gl) gives a text of a `Code` of `parse_code` for the compiler, and `parse_code` of this text gives the same tree again. The text is for no person: each operation has
  its parentheses, and the comments and the lines are gone. Nothing gives the first text back.
  [CodeWriterTest.jl](../../../test/CodeWriterTest.jl) compares the trees.

[ParseCodeTest.jl](../../../test/ParseCodeTest.jl) and [WrittenCodeTest.jl](../../../test/WrittenCodeTest.jl) compare the trees with those of the parser of Julia, and [ParseCodeTest.gl](../../../test/ParseCodeTest.gl) calls the functions in a
program of Giulia. [ParserMergeTest.jl](../../../test/ParserMergeTest.jl) shows that a merge of the parser gives each store the same things.
