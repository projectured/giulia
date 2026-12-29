# `parse_code` gives the text as it was written

> **Status (2026-12-29):** the owner approved the plan and the start of its four steps in this order. The steps 1 to 3 are done. They land together with other branches as the common land, on the branch `common-land-final`, and the owner
> approved this land. Step 4 is open: the session "Giulia projectured" does it.

## 1. The problem

[`parse_code`](../../documentation/package/parser/parser.md) gives a program the code of a text as a value. An editor for code shows this value to a person. So it needs what the person wrote, and today it gets less. This text is an example:

```julia
# The area of a box.
area(box) = box.width * box.height   # in square meters

total += area(box)
```

| The text has | What `parse_code` gives today | What an editor needs |
|---|---|---|
| two statements | an error: `the text has more than one expression, statement or definition` | both, in their order |
| two comments | nothing | the text and the place of each one |
| `area(box) = …` | the tree of `function area(box) … end` | the short form |
| `total += area(box)` | an error, and after [the simple forms](a-program-keeps-the-simple-forms-of-julia.md) the tree of `total = total + area(box)` | `+=` |

**Nothing is wrong in the compiler.** It needs the meaning of a text, and two forms with one meaning have one tree on purpose. It keeps the comments and the written forms in a list beside the tree
([decision 39](../../documentation/design/architecture-decisions.md#39-a-comment-stands-beside-the-tree)). `parse_code` leaves this list out.

**Three programs read code,** and they need different things:

| Who reads | What it needs |
|---|---|
| a macro, and [new code in a program](a-program-runs-new-code-in-its-own-process.md) (`run_code`) | the meaning: one tree for one meaning, and no comments |
| the code tool of the assistant | the meaning, for a text with more than one statement |
| an editor that shows a file, a formula or an answer with code | the text as it was written |

## 2. What is decided

| | Decision | From |
|---|---|---|
| 1 | `Code` is a type of Giulia with the tree of `Expr`: "Yes, use our own type Code with the tree of Expr". | the owner, 2026-12-27 |
| 2 | `module`, `using`, `import` and `export` never come into the parser: "that is not part of the language". | the owner, 2026-12-28 |
| 3 | The package JuliaSyntax does not go into a program. | the owner, 2026-12-28 |
| 4 | A statement that Giulia does not know, such as `using Dates`, stays in the written tree as its text. All other statements are code ([section 4.5](#45-a-statement-that-is-not-in-the-language), way A). | the owner, 2026-12-29 |
| 5 | The parser takes only the forms that the language has. A local function with a `where` stays refused ([section 5](#5-the-five-formulas-and-the-forms-that-are-missing), way A). | the owner, 2026-12-29 |

All other choices in this plan are proposals of the assistant. The owner approved them with the plan on 2026-12-29.

## 3. What was measured

All numbers are of 2026-12-29. The parser is that of `main` 04f3f14b3, and the texts are from the source of ProjecturEd, which is code of Julia.

**The files of the editor.** 935 files with 257,885 lines have 20,293 statements at the top level. `parse_code` got each statement alone:

| `parse_code` gives | Statements | Share |
|---|---|---|
| the tree of Julia | 4,083 | 20 % |
| another form with the same meaning, such as `function` for `f(x) = x` | 5,729 | 28 % |
| an error | 10,479 | 52 % |
| another text in a command: `$(name)` becomes `$name` | 2 | |

- **Only 14 of the 935 files** have no refused statement. So with one error for the whole text, a person can open 14 files.
- **The most frequent reasons are known gaps** of the language: a text above a definition (4,273), an `if` or `?` as a value (2,999), a list from a rule or another form without a message of its own (1,011), and `Item[f(x) for x in items]` (462).
  [Section 5](#5-the-five-formulas-and-the-forms-that-are-missing) names the plan of each one.

**The comments.** The same files have 41,150 comments:

| Place | Comments |
|---|---|
| in a line of their own, in a list of statements | 39,621 |
| behind a statement or behind the head of a block | 1,196 |
| between the parts of a statement, such as two arguments | 333 |
| `#= … =#` | 0 |

**The formulas.** The session "Giulia projectured" took each text that the tests of formula and research give to the parser: 1,092 texts. For 1,085 of them, the document in the program is equal to the one in Julia. Two have another form, and five are
refused.

**The tests with Julia code.** 44 test sets of the domain for Julia code have a text of code in their source:

| What the texts of a set need | Sets |
|---|---|
| nothing new | 16 |
| only this plan: comments, more than one statement, or the written form | 11 |
| also a form that the language does not have yet | 11 |
| a module or an import, which never comes | 6 |

This count reads the source of the tests. It is no run, and a set can also fail for another reason.

## 4. The design

### 4.1 Two functions

```julia
code = parse_code("total += 1")               # the meaning: the tree of `total = total + 1`
code = parse_written_code("total += 1")       # the text:    Code(:(+=), Any[:total, 1])
```

`parse_code` stays the function for the meaning. The new function `parse_written_code` gives the text. Both use the parser of the compiler, and both stand in [Code.gl](../../parser/Code.gl).

| Way | For and against |
|---|---|
| **A: a second function** (the recommendation) | A program pays only for the function that it calls. `run_code` and the macros keep one tree for one meaning. |
| B: `parse_code` always gives the written tree | There is one function and one tree. But `run_code` must then bring `x += 1`, `a < b < c` and each other form back to its meaning. The parser does this already, so the rules would stand in two places. A new form of a macro call would also run the macro again. |
| C: a keyword, `parse_code(text; is_written = true)` | One name for two results. An executable that only runs formulas then also holds the code for the written tree. |

### 4.2 The written tree

**The rule: the tree is that of the parser of Julia for the same text.** `Meta.parseall` is the reference, with these differences only:

- It has no numbers of lines.
- A symbol is `Code(:quote, …)`, as in `parse_code`.
- The comments are in the tree ([section 4.3](#43-the-comments)).
- A statement that is not in the language is in the tree as its text ([section 4.5](#45-a-statement-that-is-not-in-the-language)).

So this function needs no table of exceptions, as `parse_code` has one, and a test can compare each tree with the one of Julia.

| The text | `parse_code` | `parse_written_code` |
|---|---|---|
| `f(x) = x` | `:function` | `:(=)` with a call and a block |
| `function f(x) x end` | `:function` | `:function` |
| `map(v) do x … end` | a closure as the first value of the call | `:do` with the call and the closure |
| `x -> x`, `(x,) -> x`, `function (x) x end` | `:->` with a tuple | `:->` with a name, `:->` with a tuple, `:function` with a tuple |
| `if a … elseif b … end` | an `:if` in the other block | `:elseif` |
| `a + b + c` | two calls of `+` | one call of `+` with three values |
| `x += 1`, `a < b < c`, `for i in a, j in b` | the long form | `:(+=)`, `:comparison`, `:for` with two parts |
| `` `ls $(name)` `` | the command `ls $name` | the text between the backticks, as it is |

**What the tree of Julia does not have is not there:** the empty lines, the spaces, the parentheses that change nothing, and the spelling of `1_000`. The editor makes them itself, as it does in Julia today.

**Where the form comes from.** Each node of the parser has its first and its last byte in the text. So the tree and the text together say how a person wrote it. [Note.gl](../../compiler/Note.gl) finds the written forms in the same way.
The step uses its functions and adds no mark to the tree of the compiler.

### 4.3 The comments

**A comment is a part of the list of statements where it stands.** The example of section 1 gives this list:

```julia
Code(:toplevel, Any[
    Code(:comment, Any[" The area of a box.", :line]),
    Code(:(=), …),                                          # area(box) = box.width * box.height
    Code(:comment, Any[" in square meters", :behind]),
    Code(:(+=), …)])
```

- **The text** is what stands behind the `#`, with its first space. For `#= … =#`, the head is `:long_comment`, and each line after the first one loses the spaces that stand before the `#=`.
- **The place** is `:line` for a comment in a line of its own, and `:behind` for one behind code. As the first part of a block, `:behind` means the line of the head, as in `function area(box)  # in square meters`.
- **A comment between the parts of a statement,** such as one between two arguments, stands before this statement. The editor and the printer of Giulia do this already.

| Way | For and against |
|---|---|
| **A: a part of the list** (the recommendation) | A program that walks over the statements meets each comment at its place. The document of the editor has the same form. |
| B: a list beside the tree, with places in the text | The tree stays that of Julia. But `Code` then needs two fields for its place, also in a macro. A name or a number as a statement has no `Code`, so it has no place. Each program must join both lists again. |
| C: the notes of the compiler | They exist. But they join the lines of two comments, drop the first space, and do not say whether it was `#` or `#=`. So the text is not the one that the person wrote. |

[Decision 39](../../documentation/design/architecture-decisions.md#39-a-comment-stands-beside-the-tree) stays. The tree of the compiler has no comments, and only the value for the program has them.

### 4.4 A text with more than one statement

- **`parse_code`** gives `Code(:toplevel, …)` for two statements or more. For one statement, it gives this one, as today. A text without code stays an error.
- **`parse_written_code`** always gives `Code(:toplevel, …)`, also for one statement and for an empty text. So an editor has one case.
- **`a; b` in one line** is a `:toplevel` of its own inside the outer one for `parse_written_code`, as in Julia. `parse_code` gives one list for `a; b` and for two lines, because both texts have one meaning.
- **A `macro` can stand at each place of the text.** The checks see all statements as one block, so `a = 1` and `b = () -> a` below it have one variable `a`.

What `run_code` does with a `:toplevel` belongs to [its plan](a-program-runs-new-code-in-its-own-process.md).

### 4.5 A statement that is not in the language

A file of Julia mostly has a statement that Giulia does not know, such as `using Dates`. Today the whole text is then an error, so a person sees no code at all.

```julia
using Dates
limit = 10
```

| Way | What `parse_written_code` gives |
|---|---|
| **A: the statement stays as its text** (the recommendation) | `Code(:toplevel, Any[Code(:error, Any["using Dates", 1, "…: this is not in the language"]), Code(:(=), Any[:limit, 10])])` |
| B: an error for the whole text, as today | `CodeException(1, "`using Dates`: this is not in the language")` |

- **The parser learns none of these forms,** so decision 2 holds. It only says: here stand these letters, and I can not read them.
- **When the parser finds no end of such a statement,** as in a text with a missing `end`, the rest of the text is one such part.
- **Julia does the same.** `Meta.parseall` puts an `Expr(:error, …)` into its tree.
- **The editor has a document for text that nobody read yet** (`JuliaInsertion`). It can show the part there, and it saves the same letters again.
- **`parse_code` stays strict.** Its text must run.

**Where such a statement ends.** The parser must find the end of a statement that it can not read. It has a rule for this (`skip_statement!` in [Parser.gl](../../compiler/Parser.gl)), but the rule is wrong for one statement in five.
The table compares its end with the one of the parser of Julia, for each of the 20,293 statements of the editor:

| The end | The rule of today | The rule of this plan |
|---|---|---|
| the same as in Julia | 16,463 | 20,293 |
| too early | 3,410 | 0 |
| none | 420 | 0 |

The rule of this plan ran as a test over the tokens of the parser of Giulia, and it is no part of the compiler yet. It keeps a stack of the open brackets and blocks, and it adds four things:

1. **A statement goes on in the next line** after an operator, a comma or a `:`, as in `f(x) =` with its value below. An operator that is a name, as in `import Base: +`, ends the line.
2. **A `for` or an `if` behind a value in a bracket belongs to a list,** as in `sum(x for x in items if x > 0)`, and needs no `end`. Today, this holds only in `[ ]`.
3. **A keyword in a symbol is a name,** as in `:end`. Behind a `.`, it is a name already.
4. **A name that Giulia refuses is one token, and the parser goes on behind it.** Such a name has a letter such as `∈`, or it is `var"…"`.

The compiler uses the same rule before it gives its message about a refused statement, so both get the repair.

### 4.6 Fault 288

A constant in a quote gets a line that is too long, when the quote stands deep in a line. The limit is 100 letters:

```julia
                                                  (x, y; size = 2, options...) -> :(const Entry = ScopedValue(
        $c))
```

**The cause.** `print_simple_statement!` in [Printer.gl](../../compiler/Printer.gl) prints the value of a plain constant with ` = ` before it and no place for a new line there. It also forgets the letters that must follow, such as the `)`.
An assignment and a constant with a type use `print_assigned_value!`, which can start a new line behind the `=`.

**The repair.** The plain constant uses `print_assigned_value!` too, with the letters that follow. The line above then ends behind the `=`, and has 97 letters.

**A second place has the same fault.** A new line behind the `=` is not enough for a long name:

| The quote at the place of the fault | Its longest line today |
|---|---|
| `:(const Entry = ScopedValue($c))` | 110 |
| `:(const Entry::Int = f1($c, 12345, 'x'))` | 102, with the new line behind the `=` |
| `:(Entry = f1($c, 12345, 'x'))` | 91 |

So the step also gives the printer a place for a new line behind the `->` of a closure, when the value does not fit behind it. This place is the last choice. When a value around the closure can start a new line, it does so, as before.

## 5. The five formulas, and the forms that are missing

**The proposal: the parser takes a form only when the language has it.** So no form is only for the parser. This is the reason that the owner gave for `module` and `using`. A formula must also run, and a tree that `run_code` refuses helps
nobody. With [section 4.5](#45-a-statement-that-is-not-in-the-language), a person still sees the text of such a formula.

| The text | Does the language get it? | Where |
|---|---|---|
| `s += i * A` | Yes. It is a part of the common land. | step 1 of [the simple forms](a-program-keeps-the-simple-forms-of-julia.md) |
| `let t = A + 1, u = t; u * B end` | Yes. The owner approved the design, and nobody started it. | step 3 of the simple forms |
| `(sleep(1.0); 2)` | Yes, with this plan's proposal: it is another spelling of `begin sleep(1.0); 2 end`, so it joins the same step. | step 3 of the simple forms |
| `V .* A` | Yes. The owner approved the design. | step 5 of [the matrices](a-matrix-is-a-type-of-the-library.md) |
| `h(x::T) where {T <: Real} = x` inside of a block | No, see below. | no plan |

**A local function with a `where`.** At the top level, `h(x::T) where {T <: Real} = x` comes with the simple forms. The formula has it inside of `begin … end`, where `h` is a local function:

```julia
begin
    h(x::T) where {T <: Real} = x             # refused
    h(x::Real) = x                            # accepted, with the same meaning
    h(A)
end
```

| Way | For and against |
|---|---|
| **A: it stays refused, and the message names the other form** (the recommendation) | The 257,885 lines of the editor have no local function with a `where`, and 1 of the 1,092 formulas has one. |
| B: the parser reads it as `h(x::Real) = x`, when each type parameter stands at one argument and not in the block | It is one more spelling, so the compiler learns nothing. But the next text, `h(x::T, y::T) where {T}`, is still refused, and a person does not see why. |
| C: a local function gets type parameters as a method has them | It is complete. It is a new design in the compiler, because a local function is a value and a method is none. |

**The forms that most statements wait for:**

| Refused statements of the editor | The form | Its plan |
|---|---|---|
| 4,273 | a text above a definition | step 1 of the simple forms, built |
| 2,999 | `a ? b : c`, or an `if` as a value | step 3 of the simple forms, not started |
| 462, and a part of the 1,011 without a message of their own | a list from a rule | [the values of Julia](the-language-gets-the-values-of-julia.md), built on the branch `lists-in-brackets` |
| 381 | `a < b < c` and `x += 1` | step 1 of the simple forms, built |

A statement counts one time, with its first reason. So these numbers do not say how many statements are accepted after a step. For the first row, a second run gave the parser each definition without the text above it: it takes 3,230 of 4,285.

## 6. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, this plan with its facts, and one commit. Each land needs its own word of the owner.

- [x] **Step 1: more than one statement, and fault 288.** `parse_code` gives a `:toplevel` for two statements or more ([4.4](#44-a-text-with-more-than-one-statement)). The printer gives a constant in a `quote` a new line behind its `=`, and
  a closure one behind its `->` ([4.6](#46-fault-288)). *Done when* 10,000 random texts with up to five statements give the same statements as the parser of Julia, the text of the fault is a test, 40 rounds of the comparison `printer` with new seeds find no line that is too long,
  and the text of each program without such a constant stays the same. *Needs* nothing. The printer is a part of the compiler, so this step needs a new seed. It can go with another land that makes one.
  **Done on 2026-12-29** on the branch `statements-in-a-text`. It is a part of the common land:
  - 10,000 random texts with one to five statements: 9,684 give the tree of Julia. Both refuse 49, and Giulia alone refuses 267, because they have a form that is not in the language. No tree is another one.
  - 40 rounds of `printer` with new seeds printed 47,254 texts, and none has a fault. The text of fault 288 is a test, and so are quotes with a name of each length from 2 to 41 letters.
  - The printer before the step and the one after it gave the same text for all 12,550 texts that the reader accepted, with the files of the compiler among them.
  - A call of `parse_code` adds 635,712 bytes to an executable, and a program with the parser gets 1,323 definitions.
- [x] **Step 2: the written tree** ([4.2](#42-the-written-tree)). *Done when* `parse_written_code` gives the tree of Julia, without a table of exceptions, for 10,000 random texts with each form of the language and for each statement of the 935 files that
  Giulia accepts; `parse_code` gives the same trees as before; and an executable that calls only `parse_code` is not larger. *Needs* `simple-spellings` on `main`, because `+=`, `a < b < c` and the text above a definition come from it.
  **Done on 2026-12-29** on the branch `written-tree`. It is a part of the common land. The branch starts from `simple-spellings` and step 1.
  - **No tree is another one than that of Julia** in the last run, which has new seeds:

    | The texts | Equal | Only Giulia refuses | Both refuse | Only Julia refuses |
    |---|---|---|---|---|
    | 10,000 random texts with one to five statements | 9,842 | 84 | 74 | 0 |
    | 5,636 definitions, those of the compiler among them | 5,636 | 0 | 0 | 0 |
    | 20,500 random programs, macros and definitions with another layout | 8,021 | 2,103 | 10,376 | 0 |
    | 100,000 texts that a random change broke | 16,130 | 8,231 | 75,638 | 1 |
    | 20,293 statements of the 935 files of the editor | 13,602 | 6,691 | 0 | 0 |
    | the 935 files as a whole | 104 | 831 | 0 | 0 |

  - **The text that only Julia refuses** has no space before the `for` of a list, as in `[f(x)for x in items]`. The reader of the compiler takes it for each program, so this is no fault of the written tree.
  - **The parser now takes 13,602 of the 20,293 statements,** against 9,812 before the simple forms and this step.
  - **The two makers share their functions.** Each function that makes a `Code` has a type parameter for the maker, `MeaningMaker` or `WrittenMaker`. A form that the text decides has one method for each of them. The written forms stand in a file
    of their own, `parser/WrittenCode.gl`.
  - **The definitions of the top level are in the written tree,** also `maintains(…)`, `precompile(…)`, `keeps(…)`, and `f(x::T) where {T} = x`. `parse_code` still refuses them, because it reads each statement as code for a macro.
    A program that runs new code needs them too, so [its plan](a-program-runs-new-code-in-its-own-process.md) must decide this.
  - **An executable that calls only `parse_code` is 4,992 bytes larger than before, 0.5 %.** So this part of *done when* is not fully reached. It had 1,044,321 bytes and has 1,049,313. The reason is about 20 small functions that have one
    method for each tree. To put them back into their callers would mix the rules of both trees again. A call of `parse_written_code` gives 1,085,857 bytes.
  - **An argument of the type `Any` made it 22,400 bytes larger first.** `make_signature_code(maker::M, name::Any, …)` had a type parameter and an argument of an open type. Such a call selects its method when the program runs, so the
    executable got the general code of eight functions beside their exact code. The function now gets a `Vector{Any}`.
  - **Julia accepts what Giulia refuses.** The comparison with the parser of Julia runs the file as code of Julia. Only the build of a program with the function found a loop over `_` and two functions that call themselves without a written result type.
    So a test builds such a program.
- [x] **Step 3: the comments, and the statements that are not in the language** ([4.3](#43-the-comments), [4.5](#45-a-statement-that-is-not-in-the-language)). *Done when* each of the 935 files gives all its comments with the same texts, in the same order and in the
  same lists as the reader of the editor in Julia; each refused statement is there with exactly its letters, and its end is the one of the parser of Julia for each of the 20,293 statements; and 10,000 texts that a random change broke keep all their letters. *Needs* step 2 and a new seed, because the rule for the end is in the parser of the compiler.
  **Done on 2026-12-29** on the branch `written-tree`. It is a part of the common land.
  - **The 935 files of the editor** have 41,150 comments. 35,570 of them stand in the tree, and 5,580 in the letters of the 6,691 refused statements. With a name in the place of each refused statement, the tree of each file is that of Julia.
  - **The lists of the comments are those of the reader of the editor** for 934 files. The reader of the editor can not read the other one, `BoundedSync.jl`, because of a comment in a block such as `(a; b)`. This is a fault of the editor.
  - **The end of each of the 20,293 statements is that of Julia,** with the new rule in the compiler. It replaces two functions with a rule each, `skip_block!` and `skip_statement!`.
  - **80,000 random texts** with two seeds, 20,000 of each kind. Each text keeps its letters, also when Julia refuses it:

    | The texts | Equal | Only Giulia refuses a part | Both refuse | Another tree |
    |---|---|---|---|---|
    | one to five statements, with comments | 19,694 | 155 | 151 | 0 |
    | the same with another layout | 8,065 | 2,494 | 9,440 | 1 |
    | definitions with another layout | 8,007 | 1,823 | 10,170 | 0 |
    | texts that a random change broke | 3,286 | 1,659 | 15,055 | 0 |

  - **The other tree** is that of `("text")` above a definition. For Julia, the text in parentheses describes the definition too. Nobody writes this, so it is a limit in [the document](../../documentation/package/parser/parser.md#limits-of-today).
  - **A comment in a line such as `a; b` stands before the line.** A `# …` can not stand between two statements of a line, and the reader of the editor puts it before the line too.
  - **Two places are better than those of the reader of the editor.** A `#= … =#` before the `end` in the same line stays in the block, and so does a comment behind a `do` without arguments. For the parser of Julia, both are outside, so a comment
    of the last line of a function would stand before the whole function. No file of the editor has them.
  - **A comment behind the head of a block is `:behind`,** as the plan says, and the reader of the editor makes a line of its own from it. Step 4 must do this too.
  - **`parse_written_code` throws no error.** The message of a refused statement is the one of `parse_code`, and its line is that of the error in the whole text.
  - **The random texts found a fault of `parse_code`:** `:(const A = ScopedValue{Int}(; b))` stopped with an internal error. The parser now refuses it with the message for scoped values.
  - **A second round of 40,000 random texts found a fault of this step:** in `@async for x in # a` with a second line, the task took the comment as its value and lost the loop. A `while` had the same fault, and a value such as `@async f(a, # b` had not. The statement behind `@async` is a list
    only with a `begin`.
    27 more fixed texts have a comment in a statement without an `end`, behind `@async`, `&&`, `||`, `->`, `=` and a macro.
  - **`TaskTest` found a fault in the new rule for the end:** in `if @async h(x) if true`, the second `if` counted as a part of a list, because the values of a macro call set the state of `[ ]`. Its `end` then ended the outer block, and the
    compiler gave up to three wrong messages beside the right one. The parser now knows whether this state is from the line of a macro call outside of brackets. For 31 such texts, the messages and the trees of
    `parse_written_code` are right now. With this repair, the parser also takes `@async @inbounds for … end`, a loop in a task, as Julia does.
  - **The checks of the meaning refuse 419 of the 6,691 refused statements,** and the parser refuses the others. For 406 of the 419, the tree is that of Julia. For the other 13 it is not: `(a = f(x)) !== nothing` is read as a call with a
    keyword, and `Base.f(x) = 1` as an assignment. So the checks also hold back wrong trees, and they stay. To take the 406 statements as code is a proposal for later, because each check must then say whether the tree is right.
  - **The sizes:** a call of `parse_code` adds 703,488 bytes to an executable, 6,976 more than after step 2, because of the new rule for the end. A call of `parse_written_code` adds 753,792 bytes. A program with the parser gets 1,531 definitions.
    In the common land, these numbers are 705,088 bytes, 746,752 bytes and 1,536 definitions.
- [ ] **Step 4: the editor uses it.** The replacement for `parse_julia` in the converter calls `parse_written_code`, and the source of the editor does not change. *Done when* the two formulas with another form give the document of Julia, the test sets with Julia
  code are counted again in a run, and this plan has the reason of each set that still fails. It also has the time and the memory for the largest file, against Julia. *Needs* step 3. The session "Giulia projectured" does this step.

## 7. What is not in this plan

- **`module`, `using`, `import` and `export`** in the parser, by decision 2. In a file, they are statements that stay as their text.
- **The new forms of the language** of section 5. Each one stays in its own plan.
- **The text of a `Code`.** Nothing prints one as code, and the editor has its own printer.
- **The place of each part in the text.** Only a refused statement has its line. An editor that marks a place in the text needs more, and nobody asked for it yet.
- **What the parser of Julia drops:** empty lines, spaces, and the spelling of numbers and texts.

**One rule comes from another land.** After `simple-spellings`, the tree of the compiler has a value that runs one time, as `read_size(file)` in `low <= read_size(file) < high`. `parse_code` must say how a `Code` shows it. That belongs to the merge of
that branch, and [the plan of the macros](the-macros-are-a-program-of-their-own.md#the-simple-forms-in-a-quote) has the cases. The written tree has `:comparison` there and does not need the rule.

## 8. Risks

- **A program calls the wrong function.** `run_code` gets the meaning, and an editor gets the text. So `run_code` must refuse a `Code` with a head of the written tree, with a message that names `parse_code`.
- **A new form of the language comes, and the written tree forgets it.** Then the tree is wrong without an error. The random texts of step 2 come from the same source as those of the comparison `language`, and they are compared with Julia. So the land
  of a new form finds the gap.
- **The document of a file changes with a version of Giulia.** A statement that is text today is code after the next step of the language. The saved file has the same letters in both cases.

## 9. The answers of the owner

The owner answered on 2026-12-29:

1. **What does a person see when a file has a statement that Giulia does not know?** Way A of [section 4.5](#45-a-statement-that-is-not-in-the-language): this statement stays as its text, and all others are code.
2. **Does the parser take only what the language has?** Yes, and a local function with a `where` stays refused ([section 5](#5-the-five-formulas-and-the-forms-that-are-missing)).
3. **Can the steps of this plan start, in this order?** Yes. Each land gets a question of its own.

**The start of step 3 of the simple forms is no part of these answers.** It brings `let`, `(a; b)`, and `a ? b : c`, the form that 2,999 statements of the editor wait for. Its own plan has its order.
