# A program keeps the simple forms of Julia

> **Status (2026-12-24):** approved by the owner, with four decisions, which have the numbers 241 to 244 now. The owner started step 1 on 2026-12-25: "yes, start step 1 of the simple forms plan". Its details are in
> section 4.6, which are proposals of the assistant, and its code waits until the fourth shared entry is on `main`. Each other step needs a word of the owner. The session "Giulia coordinator" says when a step can start.

## 1. The goal

[The tests of Julia](the-tests-of-julia-measure-the-language.md#51-the-answers-of-step-1) showed the forms that stop most checks. Two of them, `let` and `f(x) = x`, had no plan. The owner, 2026-12-24: "we should
create plan to support the simple cases".

**The problem.** Giulia refuses code that needs nothing new from it. Each value and each step of this program is in the language, and only the way to write it is not:

```julia
area(box::Box) = box.width * box.height       # write the function with `function`, `return` and `end`

function find_price(items::Vector{Item}, name::String)
    for item in items
        item.name == name && return item.price
    end
end                                           # a path through find_price ends without `return`

function describe(count::Int)
    size = count > 9 ? "many" : "few"         # an `if` is a statement and gives no value
    "$count, $size"                           # nothing uses this value; write `return` before it
end
```

**This is most of the code that people write.** Only 31 % of the functions in the installed packages of Julia have no such form ([section 3](#3-what-was-measured)). So a person or an agent
writes almost each function again when a program of Julia comes to Giulia. [GR-JULIA-PROGRAMS](../../documentation/requirement/accepted-requirements.md#gr-julia-programs) asks for few changes.

**A form is simple** when Giulia has all the values and types that it needs, and no other plan has the form. The finished [small forms](the-language-gets-the-values-of-julia.md#the-small-forms), such as `items[end]`,
are other ones. This plan answers one question: **can Giulia take the simple forms, so that a program keeps the
text that its author wrote, and a program without them pays nothing?**

## 2. What is decided

**The owner,** 2026-12-24:

- The simple cases get a plan.
- A program of Giulia can have the short function `f(x) = x`, which the guide of the agent forbids today (P3).

**The owner,** 2026-12-29, about step 1:

- `parse_code` gives a kept value as `Code(:kept, …)`, and a `break` that ends two loops as `Code(:break, Any[2])` ([section 4.6](#46-the-details-of-step-1)).
- A function with a mark such as `@inline` must be the last part of the call of a macro. Each other place is an error.
- Step 1 lands with rows of the exact measures that are up to about 3 % worse, because the source of the compiler is larger. A row over 3.2 % needs a new question.

**The owner,** 2026-12-29, about steps 2 and 3:

- Steps 2 and 3 are built on a branch. The machine code of the compiler with step 2 and each row of the measures get at most 2 % worse. Above it, the work stops, and the other way goes to the owner.
- Step 3 lands with the other branches of the language when all tests pass, the random comparisons have no difference, no measure is more than 2 % worse, and the branch refuses no right program that `main` takes.

The session "Giulia coordinator" put step 3 before step 2, and no code of step 2 is written before the owner saw its design.

All other rows are proposals of the assistant, which the owner approved with the plan.

| | Proposal | Rejected |
|---|---|---|
| P1 | **The store keeps the form that the author wrote.** The tree is that of the long form, and a note beside it names the written one, as for `1_000` and `"""…"""` today ([decision 39](../../documentation/design/architecture-decisions.md#39-a-comment-stands-beside-the-tree)). So `area(box) = …` and its long form have one key, and a change of the form alone compiles nothing and repeats no test. | **Only the long form.** `show` then gives another text than the author wrote, and half of the functions of the editor get longer. **Also rejected:** a tree for each form. Each part of the compiler then needs a second rule. |
| P2 | **`show` and the files in git have the written form,** with the spaces and the line ends of the printer. | The printer chooses the form, as it does for a closure. Then the text of each function with one `return` changes, in each program. |
| P3 | **Both forms are right, and the guide of the agent prefers none.** Today [the guide](../../documentation/guide/agent-guide.md) says to write `function` … `end` with `return`. This rule goes away with step 1. | The rule stays, and only code of Julia uses the forms. An agent then writes one style and reads two. |
| P4 | **The last value is the result of a function, as in Julia,** also when it is a call, and also at the end of a loop, which gives `nothing`. This removes one exception of [decision 1](../../documentation/design/architecture-decisions.md#1-a-subset-of-julia-with-the-same-result). | Only a value that is no call. `double(box) = area(box)` then works, and its long form `function double(box)` … `area(box)` … `end` does not. |
| P5 | **A result without a written `return` never makes a definition wrong.** When its paths have types that do not join, the function gives no value, as today, and only a use of the result is an error. A call of itself in the last place adds no type. | An error at the definition. Then `flag && push!(items, 1)` at the end of a function, which gives `false` or an array, stops a program that works today. |
| P6 | **One rule for `?`, `if`, `begin`, `let` and `try` as a value, and for an assignment:** its paths write their last value into a variable without a name ([section 4.3](#43-a-block-with-a-value)). | **A closure for each block.** It costs an object, and a `return` in the block then leaves only the closure. **Also rejected:** lines in front of the statement, as the converter writes them. The values before the block then need variables too. |
| P7 | **The value of more than one path has the type that a variable has today:** the wider type, or a union with `Nothing`, and else an error that names both types. | `Any` for each other pair. A wrong value in one path is then no error at the edit. When the rule of the variables changes, this one changes with it. |
| P8 | **A mark such as `@inline` or `@inbounds` is accepted, and it changes nothing.** The program keeps it. The check of each index stays. | Giulia obeys the mark. The compiler finds itself which function it copies, and an index without a check can crash the run. |
| P9 | **The files of the compiler keep their forms in this plan.** | A new text for 46,000 lines. The compiler of the seed can not read it, and it helps no program. |

## 3. What was measured

All numbers are of 2026-12-24, by [simple-forms-of-julia.jl](../../probe/simple-forms-of-julia.jl). It counts the functions at the top level of a folder, and the forms in each one.

| | The editor | `base/` of Julia 1.12.7 | The installed packages |
|---|---|---|---|
| functions at the top level | 15,797 | 10,763 | 134,353 |
| **with only forms of today** | **13.5 %** | **17.8 %** | **30.9 %** |
| with a short function | 50.5 % | 62.7 % | 45.6 % |
| with another spelling, such as `x += 1` (section 4.1) | 7.0 % | 17.5 % | 14.0 % |
| with a last value without `return` that is no call | 30.9 % | 8.5 % | 12.5 % |
| with a block as a value | 27.0 % | 10.2 % | 13.7 % |
| **with only forms of today and of step 1** | **56.8 %** | **83.7 %** | **78.3 %** |
| **and of step 2** | **73.0 %** | **89.8 %** | **86.3 %** |
| **and of step 3** | **100 %** | **100 %** | **100 %** |

- **A row says nothing about other reasons.** A function can also need a dictionary, or a function of the library. So the last row does not say that Giulia accepts each function.
- **A function that ends with a call** counts as a form of today, because Giulia accepts it. It refuses only a use of the result. These are 20.9 %, 10.5 % and 9.7 % of the functions.
- **The packages** are the folder `~/.julia/packages` of the owner's machine, without the made packages `_jll`. Some packages are there in more than one version.
- **`let` is rare in programs:** 72 times in the 257,364 lines of the editor. It is the first reason only in the tests of Julia, where 866 of 4,892 checks have it.

**What the tests of Julia gain.** The probe wrote the forms of each step as forms that Giulia has, and asked Giulia again. The 4,892 checks are those that count in the 27 files of the language. The commit is 446afa66, which
has the branches of the next land.

| | Checks that pass | Share |
|---|---|---|
| today | 104 | 2.1 % |
| after step 1 | 154 | 3.1 % |
| after step 2 | 167 | 3.4 % |
| after step 3 | 247 | 5.0 % |

**So this plan is for programs, and it moves the number of the tests only a little.** A check of a language test needs rare forms, and after these steps it still waits for others. The most frequent reasons that remain are a type with
its own `where`, `missing`, `<:` as an operator, `@atomic` and `a...` in a method. Five checks go back in step 2 of this measure: `nth_with` in `scopedvalues.jl` ends with a call of itself. P5 has the rule for this case.

**What the compiler has already:**

- **The parser reads each form of this plan to its end,** and then gives a message. Only a few tokens, such as `≤` and `0x1f`, are new.
- **A closure has two of the rules.** `x -> show!(x)` returns the value of its call, also when this call gives none, and `width(box) = box.width` in a method is a local function.
- **`a && b` is a value with two paths,** and a guard such as `x > 0 || return 0` is an `if` in the tree that keeps its written form.
- **A loop and a `try` are scopes,** so the checker knows two variables with one name.

## 4. The design

### 4.1 Another spelling of the same tree

The parser makes the tree of the second column, and a note keeps the first one. No other part of the compiler learns a new form.

| Written | The tree | What needs care |
|---|---|---|
| `area(box::Box) = value`, also with `where`, with `::Type`, as an inner method and after `@noinline` | `function area(box::Box)` … `return value` … `end` | A block `begin` … `end` behind the `=` needs step 2. |
| `total += x`, and each other operator | `total = total + x` | Julia computes the place one time. In 98.6 % of the places in the packages, and in all 733 of the editor, the place is a variable, a field of one, or an element with simple parts, so the tree can hold it two times. For `items[find(x)] += 1`, the parts get variables without a name. |
| `low <= x < high` | `low <= x && x < high` | `x` runs one time, so a call there gets a variable without a name. |
| `for i in 1:3, j in 1:2`, and `for i = 1:3` | a loop in a loop | A `break` leaves both loops, so its node gets the count of the loops. |
| `0x1f`, `0b101`, `0o17` | `UInt8(31)`, `UInt8(5)`, `UInt8(15)` | The count of the digits gives the type, as in Julia. |
| `2x` | `2 * x` | `2x^2` is `2 * x^2`, and `1 / 2x` is `1 / (2 * x)`. |
| `a ≤ b`, `a ≥ b`, `a ≠ b` | `a <= b`, `a >= b`, `a != b` | |
| `:+`, `:end` | the symbol | |
| `"""text"""` or `"text"` in the line above a definition or a field | the comment there | A text with a `$` stays refused. The packages have 27,923 such texts above a definition, and the editor has 4,283. |
| `@inline`, `@inbounds`, `@simd`, `@nospecialize`, `@propagate_inbounds`, before a method or a statement | the method or the statement | P8 |

The note has the number of its node and the written form, so a new name, a merge and a move keep it. A comment works in the same way today.

### 4.2 The last value is the result

The reader puts the `return` in front of the last value, and a note says that nobody wrote it. For a call, it is the `return` that a short closure has today, whose call can give no value.

| The last statement | The result |
|---|---|
| a value, or a call | its value |
| an `if` | the same rule for each branch, and `nothing` for an `else` that is not there |
| a `try` | the same rule for its block and for the `catch` |
| a `for` or a `while`, or no statement | `nothing` |
| an assignment, also `x += 1` | the value that it gives |

- **The rule holds for each block with statements:** a method, a closure, a `do`, and an `@async begin` … `end`.
- **`return` without a value** gives `nothing`, also when another path gives a value. So `find_price` of section 1 has the type `Union{Nothing,Int}`.
- **A value in the middle of a block** stays an error, because nothing can use it.
- **The facts** of a method do not change, because the calls are the same. The compiler finds one result type more for each function that ends with a call. The compiler itself has 542 such places in 2,631 functions, and 10 of them
  call their own function.

**What the assistant found on 2026-12-29, before any code of step 2.** The rule above needs a decision of the owner, because it refuses programs that Giulia takes today.

- **A circle of calls** (the counts are by the text of the compiler). `add_left!` ends with a call of `add_right!`, which ends with a call of `add_left!`, and nobody uses a value. Today both functions give nothing. With a `return` before each last call, the check says "add_left!(Tree) calls itself through
  add_right!(Tree), and none of them has a written result type". In the compiler, 34 of the 505 functions that end with a call are in such a circle, and 9 of them call themselves there.
- **`push!` and the other changes of an array** give no value in Giulia, and their array in Julia. With this value, about 390 of the 505 functions of the compiler get a result that they do not have today.
- **Today, `add_two!(shop) = add_line!(shop, "a")` is an error** when `add_line!` gives nothing, because a short function needs a value. Each way below repairs it.

| | A: a `return` before each last value, as above | B: A, and a circle without a written type gives no value | C: a second code only for a use of the value |
|---|---|---|---|
| a circle of calls for the effect | refused | as today; only a use of the value is an error | as today; only a use of the value is an error |
| what a person writes when the value of a circle is needed | a result type at one of its functions, and also when nobody needs the value | a result type at one of its functions, only when the value is needed | as B |
| the codes of a function that ends with a call | one, and it gives the value | one, and it gives the value | the one of today, and one more when a caller uses the value |
| a program that Giulia takes today | gets other machine code, or is refused | gets other machine code | keeps its machine code |
| more codes in the compiler | none | none | none, because no function uses a value that does not exist |
| more codes in ProjecturEd | none | none | at most 440 for 16,519 methods, counted by the names in its text |
| what an agent sees | one result type | one result type; "no value" for a circle | "no value" until a caller uses it, then a second line |

**The value of a circle.** One written result type is enough for the whole circle, and it can stand at any of its functions: with `function add_left!(tree::Tree)::Int`, the check finds `Int` for `add_right!` too. This works today for functions with a written `return`.
Today, a use of a value that does not exist says "add_left!(Tree) gives no value". For B, the proposal of the assistant is a message that names the reason and the repair: "add_left!(Tree) gives no value, because it calls itself through add_right!(Tree); write the
result type of one of them, as in `function add_left!(tree::Tree)::Int`".

Nobody measured how much larger the machine code of the compiler gets with A or B. This needs a build of the compiler with a trial of B.

### 4.3 A block with a value

```julia
size = count > 9 ? "many" : "few"

price = if item.is_free
    0
else
    base = item.price                         # the last statement of a branch is its value
    base - item.discount
end

next = let count = counter.count + 1          # `count` is a new variable, and the one outside keeps its value
    () -> count
end

value = try parse_price(text) catch; 0 end
while (line = read_line!(source)) !== nothing # an assignment gives its value
```

- **The code.** A block in the place of a value runs as the statement that it is today. Each path writes its last value into a variable without a name, and the value around it reads this variable. The code writes the values of a call from left
  to right, so `f(a, begin a = 2; a end)` gives the old `a` and then 2, as in Julia.
- **The types.** Each path knows what its test says, as in an `if` of today: `x isa Int ? x + 1 : 0`. A path that ends with `return`, `throw` or `break` adds no type.
- **The jumps.** A `return` in a block leaves the method, and a `break` leaves its loop, because the block is no closure.
- **The scopes.** `let` and `try` are scopes, and `begin`, `if` and `?` are none. A closure in a `let` keeps the variable of this pass. `local x` makes a new variable in its scope, so it comes with this step.

**The details that the work on step 3 added** ([decision 243](../../documentation/design/architecture-decisions.md#243-a-block-as-a-value-is-some-steps-before-a-hidden-variable)):

- **Two trees.** The tree of the text keeps a block at its place. The check changes its own copy: a node `NODE_STEPS` holds the statements and then the value, and the variable without a name has the name `value 1`, which no text can write.
- **`return` with an `if` or a block** needs no hidden variable: each path gets a `return` of its own. A `try` keeps the variable, because the change of the value into the type of the result stands outside of it.
- **An assignment in a call, a tuple, an array and an index is written `(name = value;)`.** `f((a = 1))` is an error, because without one pair of the parentheses it is a keyword.
- **An index runs after the value of its assignment.** In `items[(place = 2;)] = place + 1`, the value does not see the new `place`, so the reader refuses a variable that has no value there.
- **`let` and `local` came with it.** For the check, a `let` is a block with the name `let` and with a `NODE_LOCAL` for each new variable. The value of `let count = count + 1` goes into a hidden variable first. A `local` stands before each use of its name in its
  scope, one time. In a request, a `let` changes a variable of the instance that it assigns, and a `local` at the top is an error.
- **A block behind `->` or `=` with lines of its own is the block of the closure or of the method,** so its last value is no result before step 2. A `let`, a `?`, `(a; b)` and a block with a mark are values there.
- **A mark can stand before a block:** `@inbounds begin` … `end` and `@inline (a; b)`. Step 1 refused both.
- **Two forms are read as in Julia, and not as they look.** `f(a ? b : x...)` is an error that asks for parentheses, because Julia reads `x...` first. Behind a `?`, a macro without parentheses takes the `:` too, so `a ? @async(f(b)) : c` needs them.
- **Stricter than Julia:** an `if`, a `try` or a `let` at the start of a statement is the whole statement, so `if a` … `end + 1` is an error. An empty `(;;)` has no value. A condition such as `requires` holds no block, and a default value of an argument makes no variable.
- **Where a jump is refused.** Julia ends the inner loop with a `break` in the test of a `while` or in the values of a `for`, though the loop around it looks like the one that ends. The reader refuses a `break` and a `continue` there. It also refuses a `return`, a
  `break` and a `continue` that leave a list from a rule, as Julia does. The random programs found both: their loops and blocks run in Giulia and in Julia with a log of the steps.
- **What it costs without the forms.** The check has one more walk over the tree of a function, which looks only at the nodes with children. The reader looks for a `local` in a scope only when the text has one.

### 4.4 A field that keeps its value

`const name::String` in a `mutable struct` says that no step gives the field another value. The editor has 40 such fields in 13 files, and the packages have 330 in 44.

- **A write is an error at the edit** when the compiler knows the struct. With an open type, the run throws the `ErrorException` of Julia.
- **The mark is a part of the field,** as its type is. So it is no note: an edit of it checks each user of the field again.
- **Two plans change the fields now:** the lists of [the fields by name](a-field-is-found-by-its-name.md), on the branch `field-lists`, and the fields without a value. This part starts after both.

### 4.5 The message for a form that is still missing

**The message stands at the innermost form that Giulia does not have,** and never at a form around it that it has:

| The text | After step 1 | After step 3 |
|---|---|---|
| `f(x) = x > 0 ? 1 : 2` | at the `?`: ``an `if` is a statement and gives no value`` | accepted |
| `f(items) = [item.size for item in items]` | at the list: `this is not in the language` | the same |
| `function f(flag)` … `x = flag ? 1 : "a"` | at the `?`: the same as in the first row | at the `?`: `one path gives Int, the other one gives String` |
| a use of a result that P5 leaves out | today's message: `f(Bool) gives no value` | the same, and why: `its last statement gives a Bool or a Vector{Int}` |

### 4.6 The details of step 1

These are proposals of the assistant, written on 2026-12-25 from the code of `main` at 60f6fe3d9.

**The parser gives the tree no new mark.** It makes the tree of the long form, and each made node has the places of the text that it comes from. So the note reader ([Note.gl](../../compiler/Note.gl)) finds the written form from the
tree and the text alone, as it finds `1_000` today. One new kind of note holds the written form of a node, and one holds a text above a definition.

| Form | How the note reader knows it | The note |
|---|---|---|
| `area(box) = value` | The text of the method does not start with `function`, or it does not after `@noinline`. | `=` at the method |
| `total += x` | The first value of the operation starts at the same place as the variable. | `+=` at the assignment |
| `low <= x < high` | The two comparisons of a `&&` have one value at the same place, or the kept value of this section. | `<` at the `&&` |
| `for i in 1:3, j in 1:2` | The inner loop starts behind the head of the outer one, and not in its block. | `,` at the inner loop |
| `for i = 1:3` | The sign between the name and the values. | `=` at the loop |
| `0x1f` | The text of a call `UInt8(31)` starts with a digit. | the digits, as for `1_000` |
| `2x` | No sign stands between the number and the value of the product. | a space at the product, because an empty text is no note |
| `a ≤ b` | The sign between the two values. | `≤` at the comparison |
| `:+`, `:end` | It is a symbol as `:size` is, so it needs no note. `Symbol("+")` stays a call, as `Symbol("size")` is. | none |
| `"""text"""` above a definition or a field | The node of the definition starts at the text, and no definition starts with a `"`. | the written text with its quotes, in its own kind |
| `@inline`, `@inbounds` and the other marks | The node starts at the mark, and its first value does not. | the words of the marks, in their own kind |

**A value that runs one time.** `low <= read_size(file) < high` calls `read_size` one time in Julia, and the long form has the value two times. A count on 2026-12-25 says how often the value in the middle is what:

| The value in the middle of `a < x < b` | The editor | Each fourth file of the packages |
|---|---|---|
| a name or a literal | 470 | 600 |
| a field or an element | 50 | 184 |
| an operation, such as `x + 1` | 0 | 49 |
| a call | 6 | 687 |

For `x += 1`, the place holds a call in 25 of 3,336 cases of the same files of the packages, and in none of the 731 of the editor. So a rule that refuses a call in the middle leaves out almost half of the chains that people write.

- **A name or a literal stands two times in the tree.** The key is then that of the long form.
- **Each other value is a node `NODE_KEPT`,** also a field, because a struct can have its own `getproperty`. The first use has the value as its child, and the second use has the same number and no child. The tree is
  `low <= (kept 1 read_size(file)) && (kept 1) < high`. The first use runs the value, so the order of the steps is that of Julia.
- **For `items[find(x)] += 1`,** the tree is `items[(kept 1)] = items[(kept 1 find(x))] + 1`, because the value of an assignment runs before its place.
- **For `items[end] += 1`,** the list is a `NODE_KEPT` too, because Julia reads the variable `items` one time when the index has an `end`.
- **For `find(x).count += 1`,** the first use stands in the place: `(kept 1 find(x)).count = (kept 1).count + 1`. Julia and Giulia compute the object of a field before the value, so `(find(x)).count = …` runs `find(x)` first in the long form too.
- **For `items[place...] += 1`,** the list keeps its `...`, and the value in it is kept.
- **The value is no hidden variable,** as the first text of this section said. That is changed on 2026-12-27, when the code was written. A `provides` has a table of variables of its own, the default value of an argument has no
  variables, and a keyword such as `f(x = (hidden = g()))` has the form of an assignment. The object of an index with an `end` has the same mechanism already: a later part of the code names a value that ran before it.
  The machine code needs no memory for it. An assignment still gives no value, so step 3 decides how a written assignment gives one.

**A `break` in a loop with more heads** leaves all loops of the head. `NODE_BREAK` has the count of the loops as its child, and one without a child leaves one loop. The machine code reads the count, and also the handlers of
each `try` between the `break` and the outermost loop end. A `continue` goes to the next value of the last head, as today. In each fourth file of the packages, 7 of the 366 loops with more heads have a `break`.

**A new value for the variable of an outer loop in the same head is refused.** Found on 2026-12-25: a loop with two variables is no loop in a loop when its block changes the first one. Julia gives `i` its
value again in each pass:

```julia
for i in 1:2, j in 3:4                        # the pairs (1, 3), (1, 4), (2, 3), (2, 4)
    println((i, j))
    i = 0
end
```

The loop in a loop gives (1, 3), (0, 4), (2, 3), (0, 4). So the reader refuses `i = 0` there with its own message, also in a closure of the block. The variable of the last loop can get a new value.

**The head of a loop has one function,** which reads one part `x in items`, `x = items` or `(a, b) in pairs` and stops before a `,` or a second `for`. The lists from a rule in [the values of Julia](the-language-gets-the-values-of-julia.md)
need the same function, so the branch that lands second takes the one of the other. It is `parse_loop_head!` in [Parser.gl](../../compiler/Parser.gl).

**The marks.**

- **Before a method,** Giulia takes one mark: `@inline`, `@noinline` or `Base.@propagate_inbounds`. The name `@propagate_inbounds` alone is an error in Julia, so it is refused. The packages have two marks before a
  method in 76 places, against 6,043 lines that start with `@inline`, so two stay refused.
- **Before a statement or a value,** it takes `@inline` or `@inbounds`. A mark takes the rest of the line, as in Julia. The printer writes `@inbounds items[1]`, and `@inbounds(items[1])` where something follows the
  value or where the value is an operand.
- **`@simd` and `@simd ivdep`** stand only before a `for` with one name and without a `break` or a `continue`, as in Julia. Only `@inbounds` can stand before them.
- **`@nospecialize(x)`, `@nospecialize(x::Type = value)` and `@nospecialize x::Type` at an argument** are a note of the argument, and the printer writes the parentheses. Julia takes `@nospecialize(x) = value` too. It
  stays refused, because the packages have it in 3 places.
- **Refused as in Julia:** a mark before a field, and before the place of an assignment, as in `@inbounds(items[1]) = 2`.
- **Refused by the choice of this plan, because the mark says nothing there:** `@inline` alone in a line, and a mark before a struct, a constant, `function area end`, a name, a literal, `@async` or another mark.
  Julia takes these.
- **`@inbounds begin` … `end`** waits for step 3, because its block can give a value. In each fourth file of the packages, 39 of the 1,124 places with `@inbounds` have this form.
- **A `@nospecialize` alone in its line** has no node, so it stays refused with its own message.

**The numbers with another base.** The smallest type with a place for each digit counts, also for a 0 at the start: `0x01f` is `UInt16(31)`. A number with bit 64, such as `0xffffffffffffffff`, is
`reinterpret(UInt64, -1)`, because no `Int` holds it. More than 64 bits stay refused, and so does `0x1p3`. `const MASK = 0xff` is a constant with a computed value, as `const MASK = UInt8(255)` is.

**The product without a sign.** Only a number stands before a name or a bracket: `2x`, `2(x + 1)`, `-2f(x)`, `items[2end]`. Julia reads `- 2x` and `!2x` as `(-2) * x` and `(!2) * x`, so both stay refused, as
`2true`, `(a)b` and `"a"b` do. When a new name would go on with the number, as in `2e1`, the printer writes `2(e1)`.

**The signs `≤`, `≥` and `≠`** stand only between two values. `≤(x, y)`, `f(≤)`, `:≤` and `Base.:≤(x, y)` stay refused, because the tree has only the name `<=`.

**The symbols of signs and keywords.** `:+`, `:in`, `:end` and `:if` are symbols. `:==` is an error in Julia, so the text is `:(==)`, and the printer writes it for each sign that starts with `=`. `:true` is no
symbol. `getfield(x, :end)` is refused, because no field has the name of a keyword or of a sign.

**A symbol in the braces of a type** has the same forms: `Val{:+}`, `Val{:(==)}` and `Val{:end}`, as Julia prints them. `Val{Symbol("git+file")}` is the form of a symbol without a short one.

**The text above a definition or a field.** Julia takes a text with at most one new line behind it, and in a struct also with empty lines. A comment between the text and its definition goes above the text.
A text with a value, such as `"a $b"`, stays refused. So does a text above `maintains(…)`: Julia takes a call behind a text as a signature and does not run it. Stock Julia gives the same values for a type, a
struct, a field, a method in a struct, a constant, a method of `Base` and `function name end` with a text above them.

- [x] `join_function_set` in [Condition.gl](../../compiler/Condition.gl) puts the set of a function into the line `function area end`, and it keeps a text above this line.

**The short forms in a condition.** The store keeps each side part of a method, such as its `requires`, as a text of its own with a mark in the place of each argument. Four rules follow, found on 2026-12-27:

- The printer writes a side part with the notes of the definition, so `requires(0 < size <= 0x1f)` keeps its form.
- The form around a mark can depend on the letters of the name: `2x` is `2(e1)` for the name `e1`. When a definition gets its side parts back and a name has such a place, the printer writes the text of the whole definition again.
- The compiler finds the marks with its own lexer. The older search went through the bytes, and it failed on `main` for a condition with the character `'"'` or with a text such as `"$x"`.
- No mark such as `@inline` stands before a `requires`, a `provides`, a `declares` or a `keeps`.

**A fault of the parser of Julia 1.14.** After `x in'≤'`, with no space and a letter of three bytes, it reads the next text as a name: `x in'≤' + 1` gives `'≤' * var" + 1"`. Letters of one, two and four bytes
are right. Giulia reads the text as `x in '≤' + 1`, and the printer always writes the space.

**Faults of `main` that the comparison found,** and that this step corrects: `try break catch` and `2._1` are errors in Julia; `(a == b...,)` is `a == (b...)` there; and a task with a block in an index has no
text that Julia can read, because a `begin` is the first index there.

**Two of these faults stand in the side parts of a method.** They have the numbers 225 (a condition with the character `'"'` stops the join) and 226 (the mark of an argument stays in a text such as `"$x"`), and tests of their own in
[PrinterTest.gl](../../test/PrinterTest.gl).

**When an assignment reads its place (fault 228 of `main`).** The place of an assignment and the new value can meet: the value calls a closure `change` that gives the variable of the place another value. The order of Julia, measured with 63 forms:

| The place | Julia | Giulia before the repair |
|---|---|---|
| `box.count = change()` | reads the variable `box` after the value | read it before the value, so the old object got the value |
| `outer.inner.count = change()` | computes `outer.inner` before the value | the same |
| `items[1] = change()`, `items[i + 0] = change()` | reads the list and the index after the value | the same |
| `items[end] = change()` | reads the list one time, before the value, and computes the index after it | read the variable `items` after the value, so the new list got it |
| `items[items[end] - 2] = change()` | reads the outer list before the value too: an `end` at any depth has this effect | read the variable `items` after the value |
| `n = items[change() - 9 + end]` (fault 229 of `main`) | takes the `end` from the list that gives the element | read the variable `items` again for the `end`, so it took the last index of the new list |
| `items[change() - 8] += 8` | computes the index, and then reads the variable `items` | read the old list, and wrote the sum into the new one |

The user approved the repairs on this branch on 2026-12-27: "Yes, repair" for the first row and the one with `items[end]`, and "yes to both, the joined land and the fault 229 repair" for the deeper `end` and the read. The last row was a fault of this step,
because `+=` is new here. The repairs:

- The code of a field computes the value first when the object is a variable (`computes_object_first`). The stops of an exact code have the same order.
- An index with an `end` at any depth keeps its list, and each of its own `end`s asks this list. Before, only an index of a value that is no variable did this, so the special case for a variable is gone. In an update, the list is a `NODE_KEPT`,
  also when it is a variable.
- The code of an old value such as `items[f(x)]` computes `f(x)` before it reads the variable `items` (`write_indexed!`).
- The place `f(x)[end] = g(y)` for a tuple `f(x)` runs `f(x)` first, and then it throws the `MethodError` of Julia. Before, `g(y)` ran first, because the `end` of a tuple is a number for the checker.

[PlaceOrderTest.jl](../../test/PlaceOrderTest.jl) runs 62 of these forms in Giulia and in stock Julia.

**What the repairs change in the code of a program that exists.** The count is over 41 functions of a library program and the 3,761 functions of the compiler. No function has another machine code.

| The repair | Library: another LLVM text | Compiler: another LLVM text | Another machine code |
|---|---|---|---|
| The order of the place and the value, and the index of an update | 1 of 41 | 491 of 3,761, with the same number of lines | 0 |
| The `end` at any depth, and the `end` of a read | 6 of 41 | 0 of 3,761 | 0 |

A function with another LLVM text compiles one time again after the land.

**How often a program has these forms.** The 1,064 files of the editor have 529 indexes with an `end`. An `end` only in an inner index stands in 1 place of an assignment, and its value has no call. 70 indexes have a call before an `end`, such as
`steps[length(lead) + 1:end]`, and none of these calls changes the list. The files of `Base` have 203 indexes with an `end`, and none has the first form.

**The constants.** The merge of 2026-12-28 with `main` 41dedcc6d brought the constants with a computed value, so `const MASK = 0xff` and `const WIDE = 2LIMIT` are right. `const LIMIT += 1` stays an error, as in Julia.

**The short forms in code for a macro.** The merge of 2026-12-29 with `main` d882775dc brought the macros, the lists from a rule and `parse_code`. `NODE_KEPT` has the number 72 since then. Four rules were agreed with the plan
[the macros](the-macros-are-a-program-of-their-own.md) on 2026-12-27:

1. The value of a `$` in a chain or in an index is kept, because it can be a call.
2. An update whose place is a `$`, as `$name += 1`, is an error.
3. The code of a `quote` counts its kept values for itself, because it stands in another function. The value of a `$` in it belongs to the function of the `quote`.
4. A `$` or a macro call as a statement in a loop with more than one variable is an error, because a `break` from it would end only the inner loop.

These rules are proposals of the assistant, from the merge. The owner approved the first and the third one on 2026-12-29:

- **A function with a mark is the last part of a macro call.** In `@name @inline function f(x) … end other`, Julia gives `other` to the `@inline`. `main` has this fault for `@noinline`.
- **`f(x) = x` in code for a macro is a function in another one,** as on `main`. A method in a struct of such code can have this form.
- **`parse_code` gives the long form.** A kept value is `Code(:kept, Any[1, value])` at its first use and `Code(:kept, Any[1])` at its second one. A `break` that ends two loops is `Code(:break, Any[2])`. A mark is not in the code.
- **A mark or an `@async` that ends a part of a macro call** has parentheses when another part follows, as `@name (x = @inline f(a)) b`. The same holds for the values of a loop in a list from a rule.

[RandomMacro.jl](../../test/RandomMacro.jl) makes random programs with these forms. The parser of Julia agrees with the reader and with `parse_code`.

**What an edit costs.** The key of the code comes from the tree without its notes, so an edit of the form alone compiles nothing. This holds when the value that stands two times in the long form is a name or a literal. For another value, no long text
has the same tree. The content of the definition has the form, so the history shows the edit and a merge keeps it.

**The tests of step 1**

| Test | What it shows |
|---|---|
| the table of the forms, in Giulia | Each form and its long form give the same tree, and the print gives the written form again. One row for each form, and one for each form in another one, such as `f(x)::Int where {T} = x += 1` with its message. |
| the random texts of the comparisons `reader` and `printer` | They get the forms. The parser of Julia gives the same tree, after both trees are written in the long form. |
| the comparison `language` | The random programs get the forms, and each value with a call in the middle writes into a log. So a value that runs two times gives another log than in stock Julia. |
| the order of the steps | `items[log!(1)] += log!(2)`, `log!(1) < log!(2) < log!(3)` with a wrong first comparison, and a chain of four values |
| the loops | `break` and `continue` in a loop with two heads, in a `try`, and in a loop inside of it |
| the form alone | An edit from `f(x) = x` to the long form compiles no function and runs no test. |
| the numbers | `0x1f`, `0x001f`, `0b1`, `0o17` and the largest number of each type; one digit more is an error as in Julia |
| the messages of section 4.5 | the row "after step 1" |

## 5. The steps

The count of the steps is fixed. Each step ends with its measures in this file, the documents up to date, and one land with the word of the owner. [The document of the language](../../documentation/package/compiler/language.md), the guide of the agent and the
report of the tests of Julia belong to each step.

**What each step must show:**

- Each form has a test that compares its result with stock Julia, and the random programs of the comparison `language` have the form too.
- For 10,000 random texts with the forms, the reader and the parser of Julia give the same tree, and the print gives the same text again.
- `run-measures.jl exact` ends with 0. A program without the forms gives the same machine code as before, but for the results of step 2.

- [x] **Step 1: another spelling** (section 4.1, decision 241). It is on `main` since 2026-12-29, in the common land 2f92d6ba2 with the macros. The steps:
  - [x] the parser, the notes, the printer, the side parts of a method and the messages
  - [x] the documents: the language, the guide of the agent, decision 241, and the lists of the report of the tests of Julia
  - [x] the forms in the random programs of the comparison `language` ([RandomShortForm.jl](../../test/RandomShortForm.jl)). They found that the printer lost a mark in a chain and in the place of an update, which is corrected.
  - [x] the build of the package with `ReaderTest`, `PrinterTest`, `SimpleFormTest` and `ShortFormServerTest`; 300 random programs of only the short forms, and 30 of the comparison `language`: 0 differences
  - [x] the merge with `main` 41dedcc6d of 2026-12-28, which has the own methods of `convert` and the constants with a computed value
  - [x] the near test files after this merge: 44 files pass
  - [x] `run-measures.jl exact` at 05c509093, with the seed of `main`, and `SelfCompileTest` and `QuestionTest`, which pass. The programs of the measures keep their records. The table below has each row that is worse
    by more than 2 %. These rows need the word of the owner before a land.
  - [x] the merge with `main` b988fa84b of 2026-12-29, which has the macros, `parse_code` and the lists from rules. Section 4.6 says how the short forms work in code for a macro
  - [x] the near test files after this merge, at 9a71f5079: 43 files pass, also `ReaderProgramTest` and `TestProgramTest`, which run the tests in Giulia
  - [x] the faster notes, after a profile of `set --whole`: see below the table
  - [x] the exact measures again, the seed, and the complete tests on GitHub, all in the common land

    These are the rows at 05c509093, before the merge and before the faster notes:

    | Row of the exact measures | more than the record |
    | --- | --- |
    | `set --whole` after a change of one function, 10,000 functions | 3.5 % |
    | the compiler as a file compiles its source | 3.2 % |
    | functions that the first build of the compiler compiles: 3,456 for 3,358 | 2.9 % |
    | the first build of the compiler, `set` and `build` | 2.8 % |
    | a build without an edit | 2.7 % |
    | a build after an edit of one function, and the `set` of this edit | 2.5 % |
    | `CompilerRounds`: a round in Giulia | 2.3 % |
    | the machine code of the compiler as a file: 3,214,481 bytes for 3,148,689 | 2.1 % |

    All of them but the first one measure the compiler with its own source, which has 98 more functions now. With a source that stays the same (2bb1785), the compiler needs 1.5 % more. `set --whole` had 6.5 % more
    at first: the notes compared three words at each node of the tree. They read one byte first now.

    **The cause of the 3.5 %** is the walk that finds the notes, which asked up to nine questions at each node. A profile showed it on 2026-12-29. Now it goes by the kind of the node, it makes no text for an integer with usual
    digits, and the tokenizer looks for `≤`, `≥` and `≠` only behind the first byte of these letters. A profile of 20 edits then has 27,274 samples for 26,978 on `main`, 1.1 % more, with the start of the server. A sample is a million instructions.
    The exact measure did not run again yet.

    **The other rows compile the source of the compiler itself,** which has 2.07 % more code than on `main`, without its comments. This part goes away only with less code. For the source of `main`, the `set` and the `build` of the
    branch have 0.7 % more samples than those of `main`, and both executables have the same bytes. So a program without a short form keeps its machine code.

    **The compiler has 4,105 functions after the merge,** and `main` has 4,000. The build of the server had room for 4,096, so the functions of the server start at the slot 8,193 now ([ServerBuild.jl](../../src/ServerBuild.jl)).
  *Done when* the points above hold, and an edit that changes only the form compiles no function and runs no test. *Needs* the four signs `÷`, `%`, `∘` and `|>` on `main`, because both change the operators in the parser.
- [ ] **Step 2: the last value is the result** (section 4.2, decision 242).
  *Done when* the points above hold, each program of the tests that Giulia accepts today is still accepted, and `nth_with` works. *The work goes back to the owner* when the machine code of the compiler gets more than 2 % larger. The other way is then
  that a call in the last place gives no result, as today, and that the message names the missing `return`. *Needs* the note of step 1.
  *Open point, before the step starts:* what a function gives when its last value is `push!(items, x)`. Julia gives the array, and `push!` of Giulia gives no value. So a use of the result is an error in Giulia. The editor has
  52 such places ([section 6](#6-what-the-converter-no-longer-needs)). No rule for it is decided.
- [ ] **Step 3: a block with a value** (section 4.3, decision 243). The state on 2026-12-29:
  - [x] `? :`, `if`, `try`, `begin`, `(a; b)` and an assignment as a value: the parser, the reader, the printer, the check, `parse_code` and `parse_written_code`
  - [x] `let` and `local`, a mark before a block, and a request with these forms
  - [x] the documents: the language, the guide of the agent, the requests, decision 243
  - [x] 12,000 random texts with the forms in macros, where the reader and the parser of Julia give the same tree and the print gives the same text again
  - [x] the merge with the common land 071be2024
  *Done when* the points above hold, the order of the steps is right for 10,000 random calls with a block as an argument, and `a > b ? a : b` in a loop needs at most 1.1 times the time of stock Julia. *Needs* step 1. It can come before step 2.
- [ ] **Step 4: a field that keeps its value, and the proof** (section 4.4, decision 244).
  *Done when* the points above hold for the field, the probe counts again, and an agent brings one file of a public package into Giulia with no change of a form of this plan. The report names each other change that it needed. *Needs* steps 1 to 3,
  and the two plans of section 4.4.

**The place of this work.** It serves no step to the JSON editor, because the converter writes each of these forms in another way today. So it comes behind that work, and the session "Giulia coordinator" says when.

## 6. What the converter no longer needs

The [converter of the editor](https://github.com/projectured/projectured-julia/blob/main/documentation/guide/converter-guide.md) writes these forms out. After a step, it can write the form of the source, so a person finds the code of the editor
in Giulia again. This changes no count of the accepted methods. Each row is a land of its own in the repository of the editor, and it needs a word of the owner there.

| After | Rules that can go |
|---|---|
| step 1 | the `return` of a short function; `write_comparison!`; `make_simple_place!` for `+=`; the inner loops of `write_loop!` |
| step 2 | the goal `return` of the last statement (`write_goal!`) |
| step 3 | the variables such as `temporary_1` in front of a statement (`keep_value!`, `write_in_order!`, `write_block_value!`); the closure around a `try` (`write_try_value!`); the names such as `x_2` for a `let` (`write_let!`); `while true` with a `break` for a condition with lines (`write_while!`); `write_chain!` |
| step 4 | the converter drops the `const` of a field |

**What can go away after step 1,** read in the source of the converter on 2026-12-28. Nothing in the converter is changed:

| The form | The code of the converter | After step 1 |
|---|---|---|
| `f(x) = value` | `write_method!` writes `function` … `return value` … `end` | It can write the form of the source when the method has one line. |
| `x += value` | `COMPOUND_OPERATORS`, `make_simple_place!`, `is_simple_index` | All three can go. A `+=` whose value is used, as in `y = (x += 1)`, keeps its line in front until step 3. |
| `a < b < c` | `write_comparison!`, with its two variables | It can go. |
| `for x in a, y in b` | `write_loop_part!`, which calls itself for each list | It stays for one case: a block that gives the variable of an outer list a new value, because Giulia refuses this text. |
| a `break` in such a loop | the reason `break_of_two_loops`, which refuses the method | The reason can go, so these methods get accepted. |
| `0x1f`, `2x`, `≤`, `@inbounds` and a text above a definition | none, because the converter reads the values and the calls that Julia makes of them | nothing |

**How often the converter writes the `return` of step 2.** The count is of 2026-12-27, over the 1,065 files of `source/` and `package/` of the editor. It reads the lines and their indents and not the tree, so it is no exact number. It has the 8,231
functions with `function` and the 682 closures with more than one line, and each branch of a last `if` or `try` counts alone. 415 places end with a `return` of the author, and 79 with a `throw`. The converter writes the end of the others:

| The last statement in the source | Places | What the converter writes today |
|---|---|---|
| a call | 3,465 | `return` before it; for `push!(items, x)` (52 places) the call and then `return items`; for `print` and `show` (71) the call and then `return nothing` |
| a name, a literal, an operation or a tuple | 2,711 | `return` before it |
| `a ? b : c` | 1,135 | an `if` with a `return` in each branch, which needs step 3 too |
| `nothing` | 877 | `return nothing` |
| a macro, such as `@reference_case` | 183 | the code that the macro makes, with a `return` in each path |
| `a && b`, `a \|\| b` | 173 | `return a && b`, or an `if` with a `return` in each branch when `b` has an effect |
| a loop | 119 | a line `return nothing` behind it |
| an assignment | 62 | a line `return name` behind it |
| an `if` without `else` | 18 | an `else` with `return nothing` |

A `return` without a value stands in 227 other places, and the converter writes `return nothing`.

**The open point of step 2** is `push!`, which gives no value in Giulia, and its array in Julia. Without a rule for it, a function that ends with `push!(items, x)` gives no value after step 2 either, and the converter keeps its `return items`.

## 7. What is not in this plan

| Form | Why | Where |
|---|---|---|
| code at the top level | a decision of the owner, 2026-12-16 | [the smallest language](../done/the-smallest-language-runs-the-whole-cycle.md) |
| a type with its own `where`, such as `Vector{T} where {T<:Item}` | It is a new kind of type, and the operators `<:` and `==` of types need it. The editor does not have it, and the packages have it 752 times. `Vector{<:Item}` works. | no plan |
| `[f(x) for x in items]`, `1:3` as a value, `f(items...)`, `Dict`, `f.(items)`, `=>` | They need new values. | [the values of Julia](the-language-gets-the-values-of-julia.md) |
| `@assert`, `@isdefined`, a default value of a field | A macro makes them. | [the macros](the-macros-are-a-program-of-their-own.md) for a macro of a program and for the default value; no plan for the macros of `Base` |
| `@atomic` before a field | It has an effect with threads. | step 5 of [the tasks](a-program-has-tasks-files-and-processes.md) |
| a name with other letters, such as `α` or `x₀` | It needs the table of the letters of Unicode, and a rule for two texts of one name. The editor has no such name, and 2,850 of the 16,651 files of the packages use such a letter. | no plan |
| a closure with a keyword | A closure has a code for each set of keywords. | step 10 of [more code of Julia](the-language-takes-more-code-of-julia-as-it-is.md) |
| `missing`, `Some` | They are values of the library. | no plan names `missing` |

## 8. Risks

- **Two ways to write one thing.** An agent now chooses, and two agents can write one function in two forms. A merge then sees a conflict when both changed the function, as for a comment today. The note keeps the rest of the system out of it.
- **An agent forgets a `return` and gets no message.** Today `nothing uses this value` and `a path ends without return` find this mistake. After step 2, a wrong result type or a test finds it, as in Julia. A written result type makes it an error at the edit again.
- **A result that nobody asked for.** A function that ends with a call then depends on the result type of this call. So an edit of that type checks the function again.
- **The branches of today.** Many open branches change the parser, the checker or the fields. So each step starts from a `main` that has them.
