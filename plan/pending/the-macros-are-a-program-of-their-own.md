# The macros are a program of their own

> **Status (2026-12-17):** approved by the owner, who decided its main points on 2026-12-16. Step 1 is done. It found one
> rule that did not work, because ordinary code of the editor uses fields that only a macro makes. The owner agreed to a new
> rule and to seven smaller ones on the same day, and [section 15](#15-what-step-1-gave) has the reasons. The plan stands on
> [the bound database](../done/the-program-is-a-bound-database.md). The two conditions for the other steps hold: the server and the store
> are programs of Giulia, and the JSON editor runs. **Step 2 is done on 2026-12-27,** on the word of the owner.
> [Section 16](#16-the-design-of-step-2) has its design and its parts. The order of the plans is in
> [the order of the language plans](a-call-selects-its-method-when-the-program-runs.md#16-the-order-of-the-language-plans).

## 1. The goal

The language has no macros now. The projectured editor has 32 of them, with about 3,500 uses. After this plan, an
agent can write a macro, and an edit of it repeats only the work that used it.

This plan answers one question:

**Can macros raise the level of a program, and still leave the compiler, the records and the short cycle as they are?**

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | A macro is a function without side effects. It makes simpler code from code in the database, as a projection does. | the owner, 2026-12-16 |
| 2 | The code of the macros is a program of its own, and it extends the compiler. It can have its own older macro program. The chain ends at a program without macros. | the owner, 2026-12-16 |
| 3 | Each main program names the version of its macro program. It does not name its compiler. | the owner, 2026-12-16 |
| 4 | A macro runs code from the macro program, and reads data from the main program. It reads only what agents wrote there. | the owner, 2026-12-16 |
| 5 | A macro only adds a step before the compiler. It can not change the steps for types or machine code. | the owner, 2026-12-16 |
| 6 | A macro call contains only ordinary code, and a new name comes only from an ordinary part. | the owner, 2026-12-16 |
| 7 | A made part keeps a link to the written part that it comes from. A limit of the depth stops a macro that never ends. | the owner, 2026-12-16 |
| 8 | A program lists only the versions that agents wrote. A made version is found by what it was made from. | the owner, 2026-12-16, for the bound database |
| 9 | The macro program, the main program and the code that macros make are in one database. | the owner, 2026-12-17 |
| 10 | A field that a macro adds is a thing of the macro program, with one number. All structs that get this field share it (section 5). | a proposal after step 1; the owner agreed, 2026-12-17 |
| 11 | The seven smaller rules that the model of step 1 needed (section 15 lists them). | a proposal after step 1; the owner agreed, 2026-12-17 |
| 12 | `Code` is a type of our own with the tree of `Expr` of Julia: `head` and `args`. A program can call the parser of Giulia with `parse_code` (section 16). | the owner, 2026-12-27 |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

**What the decisions replaced.** For some hours, the design had one program with the macros in it. A macro could use
what another macro made, and a circle was an error. Each macro then had to state for which functions it makes
methods. Without this, the code of a macro that calls `print_document` must wait for each macro that can add one of its
382 methods. With decisions 2 and 4, no macro can need the result of a macro of the same program. So a macro states
nothing, and there is no circle to report.

## 3. An example

The macro program of the example holds this macro:

```julia
macro wrap_at(limit, target)
    name = get_defined_function(target)
    return quote
        function $name(position::Int)
            if position < $limit
                return position
            end
            return 0
        end
    end
end
```

The main program holds the call `@wrap_at 100 function wrap end`, and `advance` calls `wrap`. Agent A changes the call
from `100` to `50`. At the same time, agent B changes the macro from `<` to `<=`.

| Program | What it is | Versions in it | Its macro program |
|---|---|---|---|
| 1 | a macro program | macro 1 (`<`) | none |
| 2 | the main program | call 1 (`100`), `advance` 1 | 1 |
| 3 | the edit of agent A | call 2 (`50`), `advance` 1 | 1 |
| 4 | the edit of agent B | macro 2 (`<=`) | none |
| 5 | the main program of agent B | call 1 (`100`), `advance` 1 | 4 |
| 6 | the merge of 3 and 5 | call 2 (`50`), `advance` 1 | 4 |

No program lists the function `wrap` that the macro made. It is found by what it was made from:

| | macro 1 (`<`) | macro 2 (`<=`) |
|---|---|---|
| call 1 (`100`) | `position < 100`, in program 2 | `position <= 100`, in program 5 |
| call 2 (`50`) | `position < 50`, in program 3 | `position <= 50`, in program 6 |

`advance` has one version in all four main programs. It calls the thing `wrap`, and it never names a version.

## 4. The macro program

**There is one database.** A program is a list of versions in it, and the macro program is a second list. The example has
this in the database:

| In the database | Who made it | Who lists it |
|---|---|---|
| the macro `wrap_at` with `<` | an agent | the macro program |
| the call `@wrap_at 100 function wrap end` | an agent | the main program |
| `advance` | an agent | the main program |
| the function `wrap` with `position < 100` | the macro | no program; it is found by the call and the macro functions that made it |
| the machine code of `wrap` | the compiler | no program; it is found by the code that it was made from |

- **It is a normal program.** It has things, versions, tests, merges and machine code, as each other one. It can also
  have functions that are not macros, such as `get_defined_function`.
- **A circle is not possible.** A program can name only a program that exists already, and a program never changes. So
  each macro program is older than the program that names it.
- **Why a program does not name its compiler.** Each compiler must give a program the same meaning, so the server
  chooses it. A macro decides the meaning, and two branches can need two versions of it at the same time.
- **An agent reaches it through the branch.** `agent-a/macro` means the macro program of the branch `agent-a`, in each
  command. `agent-a/macro/macro` means the older one. So no branch can have a name that ends with `/macro`.
- **An edit of `agent-a/macro` makes two programs:** the new macro program, and a main program that names it. So the
  new macro is in use at once, in this branch only.
- **The merge goes up the chain.** It merges the two macro programs first, with the normal rules. The merged main
  program names the result. Each level has its own last common programs, because a branch can take only the macro program
  of another branch.
- **A program keeps the name of each thing that a `quote` of its macro program uses,** also after the thing is deleted. A
  merge of only the macro programs takes these names from the main program of the other branch.
- **In git, it is the folder `macro/`** of the same commit. So a commit still holds all that its program needs. A thing
  that both programs list has the same number in both places. The code that a macro made is never in git.

**A function that both programs use is one thing.** Each version of it is stored once, and equal machine code is stored
once too. Both programs can list the same version, or two different ones:

| | The macro program lists | The main program lists |
|---|---|---|
| at the start | `get_document` version 1 | `get_document` version 1 |
| after a fix in the main program | version 1 | version 2 |
| after `giulia merge agent-a agent-a/macro --only get_document` | version 2 | version 2 |

The macro program takes the fix only when an agent asks for it, because the main program names an exact version of its
macro program. The answer to the fix says that the macro program lists another version. A function can call a thing that
the macro program does not list. This is then an error that names the thing, and the agent takes it too.

| Command | What it does |
|---|---|
| `giulia set agent-a/macro` | puts definitions into the macro program, and makes it when there is none |
| `giulia merge agent-a agent-a/macro --only <thing>...` | brings the version that the program above it lists into the macro program ([a small merge](a-merge-brings-single-definitions.md)) |
| `giulia show agent-a wrap` | prints what the agent wrote, so the call |
| `giulia plain agent-a wrap` | prints the code that the compiler gets, and which macro made each part |
| `giulia test agent-a` | as today, and it also gives the results of the tests of the macro program |

## 5. A macro call

- **It is data in the main program.** A call between the definitions is a thing, with a number and a place, and
  without a name. A call in a body is an expression of this body.
- **It contains only ordinary code.** So the binder of the bound database binds each name in it. A new name comes from a
  definition in the call, such as `function wrap end`, or from a variable of a closure.
- **A struct in a call can give a field a default value,** as in `undo_capacity::Int = 100`. The macro reads this value.
- **What the call defines is a thing of the main program.** `wrap` has its number from the call. The macro gives it its
  content, so a new name for `wrap` runs no macro.
- **Names that other code uses are written in the call.** An example is a macro that makes the two structs that each
  domain of the editor needs:

```julia
@domain begin
    abstract type JsonDocument <: Document end
    struct JsonInsertion <: JsonDocument end
    struct JsonNothing <: JsonDocument end
end
```

- **A made thing that has no written name** can be used only by the code of the same call. It is found by the call and
  its place in the made code. A field is the exception.

### A field that a macro adds

```julia
@document struct JsonBool <: JsonDocument
    value::Bool
end

function get_caret(document::JsonBool)
    return document.selection
end
```

No agent wrote the field `selection` of `JsonBool`. It is in a `quote` of the macro `@document`.

- **The field is a thing of the macro program.** It has one number there, and all structs that `@document` makes share it.
  `document.selection` holds this number.
- **A field that a macro copies keeps its number.** The view of a document has the field `children` of the document, and
  both are one thing.
- **Another name for the field is one edit of the macro program.** A use that holds the number stays the same, so nothing
  compiles.
- **A use whose object has no known type** keeps the name of the field, as in the bound database. After the field gets
  another name, an agent must change such a use too.

**How the binder finds the field.** Only the result of the macro tells which fields a struct has:

1. The binder uses the types that agents wrote, as in the bound database.
2. If a field is still open, the binder looks at the plain program after the macro step. There it finds the type of the
   object, and it follows the field back to the text. If the copies of one use mean different fields, the use stays open.
3. The binder repeats step 2 while it finds a field, because one field can give the type for the next one.

When a macro call contains such a field, its content changes when the field gets its number. So the call runs again. The
compiler still starts after the last call.

## 6. What a macro gets, reads and gives

- **Code has the form of the store.** The type `Code` holds a tree in the form in which the store holds a content. The
  compiler and the macros share this form and nothing else. So a new compiler needs no change of a macro program.
- **The arguments are the parts of the call, as they are written.** When an argument contains another macro call, the
  macro gets this call and not its result.
- **A macro gets the tree of the parser of Giulia, with the rules of Giulia, and gives such a tree back.** The owner, 2026-12-30: "The rules of return in Giulia is simple, ignore Julia for the
  implementation of the parser and the macro and the compiler. Make it simple and straightforward. The conversion to and from Julia is a different problem and it needs the rules for return
  handling." So the body of `x -> g(x)` is `return g(x)` for a macro too. A macro that comes from Julia is the work of the converter.
- **A macro can ask two questions** about the main program. Both give only what agents wrote. The count in section 9 found
  no macro that needs more:

| Question | Answer |
|---|---|
| `content(thing)` | the written tree. For a struct in a macro call, it is the struct as it is in the call. |
| `name(thing)` | its name. Only a macro that writes a name into a text needs it. |

- **The result is code for the place of the call:** definitions, or one expression. It can contain calls of macros of
  the same macro program, and these run next. `@content_view` of projectured makes a call of `@document` today.
- **A name in a `quote` means a thing of the program that uses the macro.** The macro does not call this thing. It only
  makes code that calls it. So the binder looks up such a name in the program that names this macro program. The macro
  stores the number, and a rename of the thing does not touch the macro.
- **A variable that a `quote` makes** can not clash with a variable in the call. A variable belongs to one definition and
  has a number there, as in the bound database. The same name in two quotes of one call means one variable.

## 7. The step before the compiler

```
written program ──┐
                  ├──> macro step ──> plain program ──> types ──> text for LLVM ──> machine code
macro program ────┘
```

**The macro step ends before the compiler starts.** This is possible because no macro reads a made thing or a type. The
compiler gets an edit of a plain program, as today. It does not know that macros exist. The plain program is no list of its
own in the database. It is the written definitions of the main program, with the made ones that fit them. After an edit,
the macro step does this:

1. It finds the calls that the edit reaches: a new call, a call whose macro functions changed, and a call that read a
   changed thing.
2. It runs these calls, in any order and on all processors.
3. If a field is still open, the binder looks for it in the result (section 5). The calls that contain it run again.
4. It compares each result with the old one. Equal code is no edit for the compiler.

**A call runs as a test runs.** It runs in a copy of a process, with marks for the functions that ran, 1 s of processor
time and a stack of 8 MB. A test gives `passed` or `failed`, and a macro call gives code.

**The record of a result** has three parts. The result fits each program in which all three are the same:

1. the content of the call;
2. the functions of the macro program that ran, each with the hash of its bytes, and also each function or constant that
   the macro used and that did not exist, because a later edit can add it;
3. the questions about the main program, with their answers.

The number of the macro program is not in the record. So a new macro program repeats only the calls that used a changed
function. This is the rule that the compiler has for its own functions.

**The links are an answer of their own.** For each node of the made code, they hold the written node that it comes from,
or the place in the macro. They are not in the plain code. So new links compile nothing.

### The cost of an edit

The example of the first plan, with `wrap` from `@wrap_at`. The model of step 1
([macro-program-costs.jl](../../probe/macro-program-costs.jl)) gives this table.

| | Edit | Macro calls that run | Functions that compile | Tests that run |
|---|---|---|---|---|
| 1 | agent A: `50` in the call | 1 | `wrap` | `test_wrap`, `test_advance`, `test_second_step` |
| 2 | agent B: `<=` in the macro | 1 | `wrap_at`, `wrap` | as row 1 |
| 3 | the merge of A and B | 1 | `wrap` | as row 1 |
| 4 | agent B undoes the edit | 0 | none | none |
| 5 | a comment in the macro | 0 | none | none |
| 6 | the macro gets another text that makes equal code | 1 | `wrap_at` | none |
| 7 | a new macro without a call | 0 | none | none |
| 8 | `make_state` gets a new body | 0 | `make_state` | `test_make_state`, `test_second_step` |
| 9 | `wrap` or the macro gets another name | 0 | none | none |

## 8. Errors

- **A macro that fails.** It calls `error(text)`, crashes, or breaks a limit. The call then has this error and makes
  nothing. What the call defines is blocked.
- **A call makes all its definitions or none.** When a call that a macro made fails, the outer call fails too.
- **An error in made code** names the written part through the link. When the part came from the macro itself, the error
  names the call and the place in the macro.
- **The limit of the depth is 100.** A call that a macro made is one level deeper than the call that made it.
- **Two methods with the same function and types, or two definitions of one thing,** are an error at both, when at least
  one is made. So the result does not depend on an order.
- **A thing that is not in the main program.** When made code uses it, the call has an error, with the name of the thing.
- **Each answer names the calls that failed first.** A missing method can change which method another call selects, so an
  agent must see this before the results of the tests.

## 9. What the macros of projectured need

Counted on 2026-12-16 in `source/` of projectured. The counts read the syntax and follow functions by name, so they
have false hits.

| Fact | Number | What it means here |
|---|---|---|
| code of the 32 macros | 513 lines | |
| functions that they run | 197, with 2,742 lines | The macro program has about 3,300 lines. |
| of these, functions that other code uses too | at most 36, with 376 lines | Both programs list these things. Each version is stored once. |
| macros whose code uses a macro of projectured | 0 of 32 | One macro program is enough. The chain has no second one. |
| things of the editor that made code names | about 110 | The rule for a name in a `quote` (section 6) is necessary. |
| macros that read other definitions | 4 of 32 | See below. |
| names that `@domain` and `@document` make and other code uses | 39, in 366 places | They are written in the call (section 5). |
| fields that a macro adds and ordinary code uses, counted in step 1 | 3, in 260 places | They are things of the macro program (section 5). |

**The four macros that read other definitions:**

- `@gestures`, `@gesture_set` and `@gesture_case` read the fields of an event or a gesture. All 50 of these structs are
  plain written structs, so decision 4 holds.
- `@content_view` reads the fields of a document struct. It has 20 uses. 18 of these structs are written in a call of
  `@document`, and `@domain` makes the other two. They are then written in the call of `@domain`.
- `@content_view` also runs a function of the editor, `is_child_view_field`. Decision 4 does not permit this. One
  document gives a special answer there, so the port writes this answer into the call.

## 10. What changes in the system

- **The language** gets `macro`, `quote … end`, `:( … )`, `$` in a `quote`, the macro call, the default value of a field in a call,
  and the type `Code`. The syntax is that of Julia.
- **The binder** can look at the plain program to find a field (section 5).
- **The store.** A program has one more part: the macro program that it names, or none. The results of macro calls
  are kept in the same database with their records, as the results of tests.
- **The server** does the macro step before the check. The compiler does not change.
- **`collect`** also keeps each program that a kept program names.
- **Stock Julia** can not run the main program, because the macro does not work on the trees of Julia. The comparison
  takes the plain program. The macro program is compared as each other program.

## 11. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [x] **Step 1: the probe** (2026-12-17, section 15). It has two parts, and no compiler.
  *The rules:* a model in Julia of written programs, macro programs, records and merges.
  *The real macros:* one real use of each of the 32 macros of projectured in the new form, with what it reads and which
  names it makes.
  *Done when* the model gives the table of section 7. After 100,000 random edits and merges, each kept plain program is
  equal to a new one, and the order of the calls changes nothing. Copies of the model with a deliberate fault must fail. If
  a real macro does not fit the rules, the plan stops for a decision of the owner. *It stopped:* `@document`, `@settings`,
  `@theme` and `@content_view` make fields that ordinary code uses. The owner agreed to decisions 10 and 11.
- [x] **Step 2: the language.** The reader, the printer and the binder know the new syntax, with the rule for a name in a
  `quote`. A program can call the parser of Giulia and gets a `Code`. Section 16 has the design.
  *Done when* text with macros gives the same tree and the same bytes again for 10,000 random programs, and each rule of
  section 5 has a test. The rules for a field that a macro adds need the macro step, so step 4 tests them. A program that
  does not call the parser is not larger than before, shown with a number.
- [ ] **Step 3: the macro program.** A program names its macro program. The path `/macro` works in each command, and in
  `merge`, `save`, `load` and `collect`. The small merge of
  [its plan](a-merge-brings-single-definitions.md) brings one function into a macro program.
  *Done when* the six programs of section 3 come from the real commands, two stores exchange them through git, and the
  table of `get_document` in section 4 holds with one stored copy of each version.
- [ ] **Step 4: the macro step.** The calls run in copies of a process, with their records. The binder finds the fields that
  a macro adds.
  *Done when* the real commands give the table of section 7, and each rule for a field that a macro adds has a test. So has a field in a macro call, such as
  `@reference ::SyntaxNode.children`: it holds the number of the field, as [plan D](a-field-is-found-by-its-name.md) says.
  *A label:* the code of a macro can hold `@label name` and `@goto name`. Julia gives such a label a new name in each call, so that two calls in one function do not meet, but not in the parts that `esc` marks. The step
  does the same, with a test against stock Julia.
- [ ] **Step 5: the errors.** The links, the limits, and the command `plain`.
  *Done when* each rule of section 8 has a test, and 100 random faults in macros and in calls each give an error that
  names the faulty part.
- [ ] **Step 6: the proof and the measures.** Section 12, with a report in this plan.

## 12. The proof and the measures

**The proof.** 10,000 random edits of main programs, of macro programs and of their older macro programs, with merges.
After each edit, four things must hold:

1. each kept result of a macro call is equal to a new one in an empty store, and also its links;
2. each record holds only written things of the main program;
3. the plain program gives the same test results in stock Julia;
4. `save` into an empty folder and `load` into an empty store give the same chain of programs.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Nobody measured them. The program has 10,000 functions and
2,000 macro calls.

| | Measure | Limit |
|---|---|---|
| 1 | from an edit of one macro call to its test results, median of 100 | 100 ms, as in the first plan |
| 2 | the time that the macro step adds to an edit that reaches no macro call, median of 100 | 1 ms |
| 3 | an edit of a macro with 1,000 calls, when each result stays equal | 500 ms, and only the macro compiles |
| 4 | the same edit, when each result changes | a report |
| 5 | the size of the store for each macro call | a report |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 13. Not in this plan

- **The port of the 32 macros.** They need closures, abstract types and more of the language of the editor. Step 1 only
  shows that they fit the rules.
- **A macro that reads types.** Decision 5 does not permit it.
- **A macro with a syntax of its own.** Decision 6 does not permit it. In projectured, 1,112 of the 3,465 uses need a
  new form for this reason, such as those of `@gestures` (section 15).
- **One macro program for two projects.** This needs a design for libraries.

## 14. Risks

- **An edit of a macro with many calls.** `@document` has 613 uses, and each one makes about 15 methods. If an edit
  changes each result, about 9,200 methods compile. With 1 ms for each, this is 9 s of processor time. In the 30 days
  before this plan, no commit of projectured changed `@document`.
- **An old version in the macro program.** After a fix of a function that both programs use, the macro program lists the
  old version until an agent takes the new one. In projectured, this concerns at most 36 functions.
- **A macro that needs a made field.** `@document` adds the fields `selection` and `mouse_target`, which no agent wrote.
  No other macro can see them. Step 1 found no macro that needs them.
- **Many uses have no type today.** In 77 of the 225 uses of `selection`, the code says the struct. Most of the others keep
  the name of the field. So another name for `selection` is one edit only after the port gives types to these functions.
- **The form of the store is a promise.** When it changes, each macro program that reads trees must change too.

## 15. What step 1 gave

Step 1 ran on 2026-12-17. It has four files:

| File | What it does |
|---|---|
| [macro-programs.jl](../../probe/macro-programs.jl) | the model: programs that name a macro program, a small interpreter for macros, the records, the macro step and the merge |
| [macro-program-costs.jl](../../probe/macro-program-costs.jl) | the example of section 3 and the table of section 7 |
| [macro-program-edits.jl](../../probe/macro-program-edits.jl) | random edits and merges, with the checks |
| [real-macros.jl](../../probe/real-macros.jl) | one real use of each of the 32 macros, as it is today and in the new form, with a check of its names |

### The design holds

The run had 94,182 random edits that changed a program, and 18,377 merges, in 700 separate histories with four branches
each. Each branch had a main program, its macro program, and an older macro program of that one. At the end, a main
program had 35 things in the median and 72 at most.

| Claim | Wrong results |
|---|---|
| the plain program from kept results is equal to a new one from an empty store, with the calls in another order | 0 |
| a new name, a new comment, another name of a variable and an undo run no macro, and the compiler gets no edit | 0 |
| no variable of a macro is a variable of the call | 0 |
| a merge loses no edit and gives no false conflict, at each level of the chain | 0 |
| a field that an agent writes as a name is the field that it meant | 0 |

With the kept results, 39,520 macro calls ran. Without them, 1,011,815 calls run for the same programs.

The checks can fail. 13 copies of the model have one deliberate fault each, and the checks found each fault within 10,000
steps. So 0 is a result.

### One rule did not work: a field that a macro makes

```julia
@document struct JsonBool <: JsonDocument
    value::Bool
end

function get_caret(document::JsonBool)
    return document.selection
end
```

No agent wrote the field `selection` of `JsonBool`: `@document` adds it. Section 5 permitted the use of a made thing only in
the code of the same call. But ordinary code of the editor uses this field 225 times, in 79 files. In 77 of these uses, the
code says a struct whose macro makes the field. It also uses `mouse_target` 32 times, and `is_used` 3 times.

There were three ways, all proposals of the assistant:

| | Way | What it means |
|---|---|---|
| A | The field is a thing of the macro program, and it has one number there. All structs that `@document` makes share it. | `document.selection` holds this number. Another name for the field changes no use that holds the number. The binder gets a new rule. |
| B | Each call writes the field. | Section 5 stays. About 680 calls of `@document`, `@theme`, `@content_view` and `@settings` each get two or three more lines. |
| C | The use keeps only the name `selection`. | No new rule. Another name for the field breaks each use, and the error comes only after the edit. |

**The owner agreed to A on 2026-12-17.** The rule is in section 5. The model works with it: it bound 716 names of such
fields, and all were right. A copy of the model in which the binder does not look at the plain program left clear names
open in 34 of 50 histories.

### Smaller rules that the model needed

The owner agreed to these seven rules on 2026-12-17 too. Each one is in the section that it names.

- **The record also holds what was not there.** A macro called a function that did not exist. A later edit adds the
  function, so the record must name it (section 7).
- **A call makes all its definitions or none.** When a call that a macro made fails, the outer call fails too (section 8).
- **Two definitions of one thing** are an error at both, as two methods with the same types (section 8).
- **The same name in two quotes of one call is one variable.** `@gesture_case` needs this (section 6).
- **Each level of a merge has its own last common programs.** A branch can take only the macro program of another branch.
  The two macro programs then have a newer common program than the two main programs (section 4).
- **A program keeps the name of each thing that a quote of its macro program uses,** also when the thing is deleted. A
  merge of only the macro programs takes these names from the main program of the other branch (section 4).
- **A struct in a call can give a field a default value,** as in `undo_capacity::Int = 100`. Seven macros read it
  (section 5).

### The real macros

| | Macros | Uses in `source/` |
|---|---|---|
| the text stays the same | 9, such as `@document`, `@projection` and `@iomap` | 1,222 |
| the form stays the same | 1: `@computation` with an expression | 1,131 |
| the call gets a new form | 19 | 1,112 |
| no macro any more | 3: `@compile_ahead`, `@document_preset` and the text form of `@reference_pattern` | 0 |

Except for the made fields, each macro fits the rules. The check found a thing, a variable or a definition of the call for
each name in the new forms. Each of the 33 fields in them has an object whose type is written there. Seven macros ask about
the main program: four ask for a content and three for a name. Agents wrote each thing that they ask about.

| Today | The new form |
|---|---|
| `@forward_vector_protocol on JsonArray to elements` | `@forward_vector_protocol (array::JsonArray) -> array.elements` |
| `@selected JsonString("") value{0}` | `@selected JsonString("") (string::JsonString) -> get_position(string.value, 0)` |
| `@projection_template JsonNullToSyntaxLeaf JsonNull (prj, doc) -> …` | `@projection_template (projection::JsonNullToSyntaxLeaf, document::JsonNull) -> …` |
| `when(KeyPress(c), isdigit(c)) => "Replace with a number" => …` | `(event::KeyPress) -> if isdigit(event.char) "Replace with a number" => … end` |
| `[j].rest... => …` in `@reference_case` | `(list, j, rest) -> at(list[j], rest) => …` |

So a closure takes the place of each special syntax. Its arguments have types, and a new name of a field reaches the call.
The forms need four functions that the editor has only as syntax today: `at`, `get_position`, `get_field` and
`get_printed_part`.

### What step 1 did not show

- **The speed.** The model makes the whole plain program again after each edit. Step 6 measures the real one.
- **The links and the errors.** The model has no links from made code to written code. Step 5 does them.
- **The code of the 32 macros.** Only their calls have a new form. The port writes the 3,300 lines of the macro program.
- **Fields whose object has no type in the code.** They keep their name, as the plan of the bound database says. Most of
  the 225 uses of `selection` are of this kind today.

## 16. The design of step 2

Written on 2026-12-27, before the code. All of it is a proposal, except where the text names the owner. The owner decided the form of
`Code` on the same day ([below](#what-code-is-for-a-program)).

### What is different from the day of the plan

- **The conditions hold.** Step 6 of [the compiler that compiles itself](the-compiler-compiles-itself.md) is done, and the JSON editor runs since 2026-12-27.
- **The parser is a program of Giulia now.** So a program can use it. **The owner, 2026-12-27:** "Why not make the parser of Giulia available to programs. If a program uses it it
  stays in the executable, it works the same way as the Julia parser? What's the downside?" The owner decided on the same day: "small reader now, parser of Giulia later with the macros". The
  small reader is the one that the editor has for its own files. The function for the parser is a part of step 2.
- **A tree has one form for one meaning.** `x += 1` gets the tree of `x = x + 1`, and `0x1f` that of `UInt8(31)` ([the plan of the simple forms](a-program-keeps-the-simple-forms-of-julia.md)).
  A note beside the tree keeps the spelling. A macro gets the tree, so it has fewer cases than in Julia.
- **The editor writes `:( … )` more often than `quote`.** A count of the text found about 486 places with `:( … )` and 35 with `quote … end`, and none inside another one. So step 2 has both forms.

### The forms of the tree

Three new kinds of nodes are enough: 67, 68 and 69.

| Form | The tree |
|---|---|
| `macro wrap_at(limit, target) … end` | a `NODE_FUNCTION` with the name `@wrap_at` and a `NODE_MACRO` as its last child |
| `@wrap_at 100 function wrap end` | a `NODE_MACRO_CALL` with the name `@wrap_at`; its children are the parts of the call, as they are written |
| `quote … end`, `:( … )` | a `NODE_QUOTE`: its first child is the code, and the others are the values of its `$`, in the order of the text; `name` says which form it is |
| `$name`, `$(f(x))`, `$(items...)` in a `quote` | in the code, the name `$11`, `$12`, …; the value stands behind the code |

**A macro is a function whose name starts with `@`, as in Julia.** Decision 1 calls it a function. So it has methods, a line `macro wrap_at end`, tests and a group with no second mechanism. `@reference` of the
editor has three methods today. A macro and a function can have the same word, such as `@document` and `document`. Rejected: a kind of thing of its own, because each part that
handles a function and its methods then needs a second case.

**A `$` is a name with a number.** The language holds a type such as `Vector{Int}` as one name, and the name of a function, a struct or a field is a number in its node. With `$11` as a name, a
`$` can stand in each of these places, and no other kind of node changes. Rejected: a node for `$`. It has no place in `function $name(position::Int)` or in `Vector{$type}`.

The first digit is the count of the digits that follow: `$11` is value 1, and `$210` is value 10. Without it, the text `$1` with a `0` behind it is not different from `$10`. The same variable has the same number
in one `quote`, so `$name` is `$11` at each place.

**A default value of a field** in a call has the tree of a default value of an argument: a typed name with two children. A text before a field stays in the tree of a
call, because `@settings` of the editor reads it.

### What a call and a `quote` can hold

Ordinary code refuses some code that a macro needs. In the parts of a call and in a `quote`, the reader takes it:

| Code | Example |
|---|---|
| a definition, also in a `begin` block of the call | `@domain begin struct JsonNothing <: JsonDocument end end` |
| a value as a statement | `KeyPress('n') => "Replace with null" => value` |
| a field with a default value | `undo_capacity::Int = 100` |

- **The rules for the paths of a function do not apply there,** such as "a variable has a value on each path". They hold for the code that the macro makes, and step 4 checks it.
- **A call has two forms, as in Julia:** `@wrap_at 100 wrap` and `@wrap_at(100, wrap)`. The printer writes the first one for a call between the definitions, and the second one in an expression.
- **Two texts are an error, because they are easy to read in a wrong way:** `@wrap_at a -b`, which has two parts in Julia, and `@wrap_at a, b`, which has one part there. The error names the clear forms.
- **A `quote` in a `quote`** is an error. The editor has none.
- **`@async`, `@noinline`, `@NamedTuple` and the other words of the language** stay what they are. A macro can not have such a name.

### The simple forms in a `quote`

[The simple forms](a-program-keeps-the-simple-forms-of-julia.md) are on a branch of their own, which lands later. Its session and this one agreed on 2026-12-27: one meaning has one
tree, also in a `quote` and in a call. The parser itself makes the hidden variable of a form such as `low <= f(x) < high`. After the merge of the two branches, four cases need a rule:

| Case | The rule |
|---|---|
| `low <= $x < high` and `items[$i] += 1` | The value of a `$` also gets a hidden variable, else it stands two times in the tree. |
| `$place += 1` | An error. The parser does not know the parts of the place, so a call in it would run two times. |
| the numbers of the hidden variables | A `quote` counts for itself. Step 4 gives each hidden variable of the made code a new number, because two texts come into one method. |
| a `$` or a macro call as a statement in the block of `for i in a, j in b` | An error. A `break` that comes from it would leave only the inner loop. |

### A call is a thing

- **What it defines.** `function wrap end`, a struct, an abstract type and a constant in a call are things of the main program, and the call is their owner, as a struct is the owner of its fields. They have a
  number and a name, and their text is in the call. A method with a body defines no function. Its name is a use, so the call also needs `function wrap end` for a new name.
- **Which call an edit means.** A call has no name, so the binder needs a rule:
  1. A call with the number of a call behind its name, such as `@gestures₄₁₃ …`, is this call. `giulia show` writes this number for each call that defines nothing.
  2. A call that defines something is the call that defined it before, when no other call of the text is it.
  3. A call with the same content as a call in the program is this call.
  4. Each other call is new.
- **A name in a call** is a use, as in ordinary code. A new name for `wrap` or for a used thing changes no content of a call.

### A name in a `quote`

- **It means a thing of the main program.** The binder gets two programs: the one of the macro, and the one that names it. It looks up the name in the second one. In step 2, only a test gives it a second
  program. The server does it from step 3 on.
- **Three names are different:** a variable that the `quote` itself makes, the value of a `$`, which is code of the macro, and the name of a macro call, which is a macro of the same macro program.
- **The number stays in the content of the macro,** so a rename of the thing does not touch the macro.

### What `Code` is for a program

**The owner, 2026-12-27: way B.** "Yes, use our own type Code with the tree of Expr". The question was open because it decides what each macro looks like. The smallest example is a program
that reads the text `limit + 1`:

| | Way | The program writes | For and against |
|---|---|---|---|
| A | A type with our own words | `code.kind === :call`, `code.name === :+`, `code.parts[1]` | Each part is a `Code`, so the compiler knows its type. But each macro of the editor needs new words. |
| B | A type `Code` with the tree of `Expr` | `code.head === :call`, `code.args[1] === :+`, `code.args[2] === :limit` | The words of Julia stay. `code.args` is a `Vector{Any}`, as in Julia, so the program asks for the type of a part when it runs. |
| C | The `Expr` of Julia and `Meta.parse` | as B | Code of the editor needs no change. But the result must then be equal to that of Julia in each case, and it can not be. |

**The reasons for B.** The macros of the editor use `head` and `args` everywhere, and the parser of Julia can check each tree of a random text. C breaks the first rule of the language, "the same result as Julia, or an error", in two places:

- `Meta.parse("x += 1")` gives a tree with the head `:+=` in Julia. The tree of Giulia is that of `x = x + 1`.
- Julia puts the number of the line before each statement of a block. A macro with one more empty line then makes other code, and each of its calls gives a new result.

With B, the name `Code` shows that it is not the `Expr` of Julia. **What a part is:** a `Code`, a number, a text, a character, a `Bool`, `nothing`, or a `Symbol` for a name. The symbol `:size` in the text is
`Code(:quote, [:size])`. In a macro, a name that is bound is not a `Symbol` but the thing, for `content(thing)` and `name(thing)` of section 6. Step 4 makes this value.

`Code` is an ordinary struct in the file `parser/Code.gl`, beside `parse_code`. Step 4 lets the compiler know it by its name and its form, as `Ref`. So a program without `Code` has nothing of it.

### The reader of Julia code in the editor

The whole editor reads code of Julia when it runs: a file that a person opens, and the text in a hole for Julia code. The question was whether it can use `parse_code`. The count is of 2026-12-27, with
the fourth trial of the converted editor, where 177 methods stop with a message.

| What the methods need | They stop in the trial | They are not in the trial, because `Expr` or `GlobalRef` is in their first line |
|---|---|---|
| only the tree: `head`, `args`, `QuoteNode`, `isexpr` | 13 | 49 |
| the tokens of a text, with the comments | 3 | |
| a tree with the place of each node in the text | 4 | |
| a whole file of Julia as a tree | 2 | |
| the operators of Julia and their order (`isoperator`, `operator_precedence`) | 2 | |
| a compiler in the executable, because they run the code | 10 | 5 |

- **No method runs with `parse_code` as it is.** With `Code` in the place of `Expr`, the 62 methods of the first row have what they need, but nobody tried it. They get their tree
  from `parse_julia`, a method of the fourth row.
- **`parse_code` reads another language.** It got each of the 24,121 definitions and statements in the source of the editor. It gives the tree of Julia for 31 %, another tree for 24 %, such as that of a long
  function for `f(x) = x`, and an error for 45 %. With another tree, the editor would show other code than the person wrote, without an error.
- **A proposal, not decided: the converter takes the parser of Julia itself.** `JuliaSyntax` is Julia code with 11,137 lines in 18 files, and it uses only `Base`. Then the 71 methods of the first four
  rows keep their text, and the result is that of Julia. `Expr`, `QuoteNode` and `GlobalRef` are then structs of the library of the converter. The parser has a `primitive type` of 16 bits, 6 lines
  with `ccall` and 30 with `unsafe_…`. Nobody counted yet how many of its functions Giulia accepts.
- **The library has `GlobalRef` with the two parts of Julia,** `mod` and `name`, in `library/core.gl`. When the library of the macros comes, its `GlobalRef` with one part becomes this one.
- **`parse_code` and `Code` stay for the macros of Giulia** and for a program that reads code of Giulia.
- **The names of the parser of Giulia meet five names of the editor:** `Parser`, `parse_statement!`, `peek`, `is_before` and `find_shared_type`. The parser has 2,930 names in its 41 files, and the editor has
  11,995. `Node` meets none. A merge keeps both things with one name, because each has its own number. Only a text that is read later needs the number. The converter already writes `peek_SqlModule` when two
  modules have one name, so it can count the parser as one more module.

### The parser as a function for a program

```julia
code = parse_code("limit + 1")
```

- **It takes a text with one expression, one statement or one definition,** as `Meta.parse`. The text is in the language of Giulia. For another text it throws a `CodeException` with the line and the message of the
  compiler, so an editor can show the error beside the text. Not in this step: a text with many definitions, and code of Julia that Giulia does not know.
- **It is the parser of the compiler itself, and no copy.** The branch `giulia-parser` of a store holds the files of the compiler that read a text, and `parser/Code.gl`, which makes a `Code` from the tree. The
  server gives this branch the files beside `giulia` when a merge names it, as it makes the branch `tools`. A program takes the function with a command that exists:

  ```
  giulia merge giulia-parser main --only parse_code --with-used
  ```

  Rejected: a second parser in the library, because each new form of the language then needs two changes. Rejected: a copy in the folder `library/`, because each change of the parser must then write it again.
- **Its things have the same numbers in each store,** or a second merge brings each of them twice. The number of a thing in a branch from files comes from the name of the branch, the kind and the name of the thing.
- **An agent does not need to know the command.** When a program calls `parse_code` and does not have it, the error names this command.
- **A program that does not call the parser does not get larger,** because an executable has only the methods that it can reach.

### What a program with a macro does before step 4

The store takes the program, and `show`, `merge`, `save` and `load` work with it. But no macro runs, so these places have an error, and all that uses them is blocked:

| Place | The error |
|---|---|
| a macro, such as `@wrap_at` | `` the macro `@wrap_at` can not run yet: Giulia has no macro programs `` |
| a call | `` `@wrap_at` is a macro, and Giulia can not run a macro call yet `` |
| a use of `wrap` | `` `wrap` comes from a call of the macro `@wrap_at`, which can not run yet `` |

Rejected: to refuse the edit. Step 3 needs programs with macros in a store, and the test of the same bytes needs the way through the store.

### What the parts showed

**Part 1, the forms.** The parser of Julia is the measure, so the reader refuses each text that Julia reads in a way that is easy to misread, or that Giulia does not know:

- **The last part of a call:** `@m a -b` has two parts, `@m - 1` is a call with `-1`, and `@m a, b` is one tuple. Each is an error that names the clear form.
- **A constant, a `return`, a `break` or a `continue` before another part** is an error, because Julia then reads the rest as a part of it, or stops. The printer writes `@m (continue) a`.
- **A text above a statement** in a `begin` block or in a `quote` is `@doc` in Julia. It is an error there.
- **A `$` behind the head of a construct** in the same line, as in `while $x`, is an operator for Julia. It is an error, and `while ($x)` is the clear form.
- **A `$` in a text of a `quote`** is an error. In Julia it is a value of the code and not of the macro.
- **`:(name)`** is a symbol and `:(1)` a number, as in Julia. They are no `quote`. `:(a; b)` is an error that names `quote … end`, and `:(; a = 1)` is a tuple with names.
- **A `$` in the line behind its `.` or its `::`** is an error, because Julia reads `[a.` and `$b]` in two lines as the operator `a.$`, and `@m a::` and `$b` as two parts, `a::$` and `b`.
- **A comment behind the `end` of a `quote`** goes into the last line of its block when the `quote` is a statement, as behind the `end` of an `if`.
- **A command in a `quote`** has its text as the name of its node, as a text has. So a `$` in it, such as the one in `` `awk '$1'` ``, is no value of the `quote`.
- **The random programs agree with Julia.** On the final code, the reader gave the tree of Julia for 40,989 random programs with macros in 41 rounds, and the printer gave the same tree and the same bytes again for 7,893 in 10 rounds.
  Earlier rounds, with 40 seeds each, found the rare faults that ten rounds did not show. One text ended the reader.
  After the last changes, 40 rounds of the printer and 10 of the reader found no difference. They followed the repair of three rare faults: a line of more than 100 letters between two long parts of a call, a `$` in the line behind a `::`,
  and the message for a list before an operator, as in `a == b... && c`.
- **The random programs also found faults of the reader without macros.** They have one number, 238, and this branch corrects them:
  - `ready && add_item(values...)` was no guard, although `add_item(values...)` alone is a statement.
  - The reader took `with(values..., NAME => 1)`, `hasmethod(values...)` and `invoke(values...)`, which the checker refuses. Now the reader refuses them, with a message that says what to write.
  - `giulia show` printed `(+)(values...)` as `+(values...)`, and the parser refuses this text. Now the printer writes the parentheses.

  **None of them gives a wrong result.** 76 calls with the compiler of `main` (046972585) showed it: the checker refuses all 18 with `with`, `hasmethod` and `invoke`. It takes 40 calls of an operator: 39 give the value or the
  exception of Julia, and one stops at a limit that `a * b` has too. So `(+)(values...)` stays in the language.
  **Built on 2026-12-30, on the word of the owner:** the parser also takes `+(values...)`, which has the same tree in Julia. `show` writes `(+)(values...)` for both. `&(values...)` stays refused, because Julia reads it as `&` before a value.
- **Fault 327 is repaired on the same day, on the word of the owner.** The printer wrote `@wrap g(x) = begin … end` as `@wrap (function g(x) … end)`. Both are the same local function for Giulia, but Julia gives a macro another tree. A note now keeps the
  form in all code for a macro, in both directions. A script printed 15 forms of a function at 11 places: 150 of the 165 texts keep their form and their tree, and the language refuses the other 15.
- **Fault 383 is the same for a function without a name, and the owner chose on 2026-12-30 that it keeps its form too:** `->`, `function` or `do` ([decision 328](../../documentation/design/architecture-decisions.md#328-a-function-in-code-for-a-macro-keeps-its-written-form)).
  A script printed about 300 closures at 43 places. The reader accepts 13,173 of these texts. After the print, 13,167 have the same notes and the same tree in Julia. The other six are `@async` before a function with a name (fault 390).
- **Fault 390 is open: some other forms do not stay as they were written,** such as `f(x::Any)` and `f(a, k = 1)`. The trees of 11,504 random texts were compared, and 334 differ. **Proposal of the assistant:** they stay a known difference, and step 3
  decides whether each one gets a note, because step 3 fixes which tree a macro gets.
- **A definition in a call inside of a function** is an error, because a function can not define things of the program.
- **29 of the 32 real macros go through the reader and the printer** in their new form. Two wait for the simple forms of the other branch: `gesture_case` and `reference_case`. The new form of the last one,
  `reference_pattern_str`, is a call of the function `parse_reference_pattern` and no macro.

**Part 2, a call is a thing:**

- **A definition keeps its number, its methods and its fields** when it goes from the program into a call, out of it, or from one call to another one. Two definitions of one thing are an error that names both.
- **A merge keeps a deleted call** while something that only this call defines has a method. This is the rule of a function that one side deleted. When the other side took the function out of the call, the
  function gets a line of its own directly before the method.
- **In the store, a call has members,** as a struct has its fields. No table of the store changed.
- **The server in Julia, which only tests use, knows no call.** It refuses such a program with an error. The work for a second form of these rules has no use, because step 4 needs the server in Giulia.
- **`giulia bind` gives the uses of a macro only to another macro,** also when the first one was deleted, and a macro takes no other uses. A call has a `@` before the name, so a function in its place gave the text
  `@ouble 1` for the function `double`, and `save` wrote this text into git. This was fault 248, only on this branch.
- **The errors before step 4 came in this part,** because the compiler stopped with a fault at a program with a call.
- **One thing looks strange until step 4:** `giulia show` writes `line.size₁₆` with the number for a field of a struct in a call. The compiler knows no layout of this struct yet, so it can not say that
  `line.size` means the same.
- **The order of the text has no effect** when a struct leaves a call: its fields keep their numbers also when the struct stands behind the call.

**Part 3, a name in a `quote`:**

- **A program of macros holds the program that it writes code for,** in the field `quoted_programs`. The list has one program or none. In step 2 only a test fills it. The
  server fills it from step 3 on, and until then a name in a `quote` stays as it is written.
- **The names that the second program does not see:** a variable and a definition of the `quote` itself, the value of a `$`, a field after a dot, and a macro. A macro is a thing of the macro program.
- **A new name in the other program** changes only the text that `show` writes, because the content of the macro has the number. When a variable of the `quote` has the shown name, the thing gets its number
  behind its name, as `position₄`.
- **A name that means nothing** stays open and is no error, because the macro can come before the function. It does not bind later by itself. Step 3 decides when it does.
- **Three questions for step 3:** what the program says when somebody deletes a thing that a macro names, what a check of the shown names costs in a large program, and how `uses` answers for two programs.
- **Code for a macro takes each constant** that Julia takes, such as `const PLUS = +` and `const DEPTH = ScopedValue($value)`. In a program, the name of an operator as a value and a first value that needs a call stay
  errors.
- **The comparison with the parser of Julia found one old fault:** the parser took `catch x:y`, where Julia reads one value and stops with an error. It is an error now.

**Part 4, `Code` and `parse_code`.** All of it is a proposal of this session, except the type `Code` itself:

- **`parse_code` reads what a `quote` can hold, and a `macro`,** with the checks of the reader. Rejected: only the parser without these checks, which needs about half of the 1,321 definitions. It takes texts that no program can
  have, such as a struct with two equal fields, and then an editor shows no error for them.
- **`Code` stands beside `parse_code` and not in the library.** So it has one definition with one number, also in a program without the library.
- **The branch has the name `giulia-parser`.** The design had the name `parser`, but agents name a branch after their work, and `parser` is then a likely name.
- **The branch has 41 files and not the whole compiler,** which has 89 with the parser. It then needs 1.9 s and 32 MB in a store, against 5.7 s and 94 MB. Definitions of these files that `parse_code` does not use name things that the branch does not have.
  They have errors in the branch, and no merge of `parse_code` brings them.
- **The numbers come from a hash,** in the way that a group has its number. Rejected: a file with the numbers beside the files, as the library has one, because each change of the compiler must then write it again. A renamed
  definition of the parser is a new thing for a program that has the old one.
- **Each merge from the branch first gives it the files of the server.** So after a new version of Giulia, the branch gets a second program, and a merge with `--known` starts from the version that the main program has. Rejected: an
  agent deletes the branch and merges again. Then the two versions have no common one, and each changed definition is a question.
- **The names of the parser are names of the program that takes it.** A text with `struct Node` in such a program changes the struct of the parser. This is the largest cost of the function today, and only modules or a
  program of its own can end it. A macro does not have this problem, because it calls the parser in the macro program.
- **Two stores with two versions of the parser** can exchange their programs. A test by hand with one changed, one new and one renamed function gave one question in each direction.
- **The sizes** of an executable that prints one line, at level 2:

  | The program | Bytes | Functions |
  | --- | --- | --- |
  | without the merge | 332,321 | 4 |
  | with the merge, without a call | 332,321 | 4 |
  | with a call of `parse_code` | 929,057 | 879 |

  The first two files differ in one byte: the number of the program in the text "made from program 3 of main". The build of the third one compiled 876 functions in 7.2 s.
- **The trees agree with the parser of Julia:** in 4,863 random texts with macros, in 1,076 definitions of the compiler, and in 682 texts that a random change made from a program with each form. No tree was different. Julia
  has two trees for one meaning in some cases, and [the document of the parser](../../documentation/package/parser/parser.md#what-a-code-is) has the list.
- **One limit for the macros of step 4:** the language has no symbol with the name of a keyword or of an operator. A macro that asks for `:if` or `:(=)` must write `Symbol("if")` and `Symbol("=")`.

### The merge with the work of other branches

The branch got the changes of the branches that land before it (2026-12-28). Two of these changes are about a form that the code for a macro has too:

- **A constant can have each value and a written type** ([decision 266](../../documentation/design/architecture-decisions.md#266-a-program-computes-the-value-of-a-constant-at-its-first-use-and-nothing-can-change-it)). So `const NAME = f(1)` has
  one tree in a program, in a `quote` and with a macro call as its value, and the tree of a `Code` has the written type. Rejected: the shorter tree that this branch had in a `quote`, because one meaning has one tree.
- **`name::Type = value` is an assignment with a type.** So a field with a default value reads its type from there.
- **The random programs found a third effect:** a comment in a macro call that is the value of a constant moved, because the new tree of a constant has a block of its own.
- **A definition in the call of a macro has no slot,** and the search for the code of a constant now knows this. Before, `giulia collect` stopped with a fault for a store with such a constant.
- **A list in the line of a head is no start of a block.** The random programs of the comparison of the readers found `function f(x) [1]` in a `quote`, which Julia refuses. Outside of a `quote` another rule refused it: nothing uses the
  value. A check of 2,584 texts, each kind of head with each start of a block, found the same for the variable of a `catch`, and `catch return 1` in each program (fault 274). The three are errors now, and a small form of this check is a test.
- **The code for a macro has the keywords of a closure and the types of functions,** as in `(x; size = $a) -> x`, `f(1)(2; b = 3)` and `x::typeof($f)`. Where Julia gives `(x; size = 2) -> x` as a block of two statements, `parse_code` gives the
  tuple with keywords that `(x, y; size = 2) -> x` has.
- **The question about the braces of a `where` has a bound.** The rule above looks back from a `}` to its `{`. After an error the parser is at the end of the text, where a `}` can stand without a `{`, as in `function f(a b)` with a `}`
  behind it, and the compiler stopped with a fault. Now the parser asks only when a list follows. A random program found this. A check of 45,962 texts, each definition of the test programs cut or changed at each token with a bracket at its
  end, finds nothing more.
- **The value of a `return` ends with its line, also in parentheses.** In `a || (return b` with `+ c)` in the next line, Julia returns `b`, and Giulia returned `b + c`, in each program (fault 277). A random program of the comparison of the
  printer found this in a `quote`. The text is an error now, whose message says the rule. A check of 7,920 texts, each jump in each kind of brackets with each start of the next line, found 1,463 differences before the repair and none after
  it. A small form of this check is a test. No source of the compiler, of the server, of the library, of the tests or of the converted editor has such a text.
- **All 55 kinds of random comparisons before the land found three faults of this work,** which the test files did not find:
  - **A struct with methods inside its text.** A definition with an empty line inside is one part of a file. A load took such a part with the old text as only the struct, and the methods that
    call `new` inside it kept their old places and their old long numbers. The load reads the text of such a struct again. `LoadTest` exchanges the long numbers of such methods, and the kind
    `loads` compares their places.
  - **An operator alone as a part of a line.** The printer wrote `@m ! (a, b)` for `@m (!) (a, b)`, which both readers refuse. Each operator alone now stands in parentheses, as `(+)` did.
  - **A name that starts like a keyword,** such as `importé`. No name of a program has the letter `é`, but the error was about a missing value before `import`. It is about the letter now.
- **A store of a clone did not find the files of the parser** (fault 285). The server reads them from the folder of the program that runs, and after its first start a store runs its own copy of
  this program. The first start now copies the files into the store, as it copies the tools. The tests did not see it, because the server of the tests runs from the folder of its build, which has
  the files. `CloneTest` compares the files, and merges a constant of the parser in the store of a clone.
- **`@spawn` and `@threads` are macros of Julia too.** `Threads` exports them and `Base` does not, so they were not in the list of names that no macro can have. `@spawn f(x)` then got the error of
  a macro that can not run yet, in place of the one that names `@async`.
- **The comparison `own-errors` found an old fault, 283,** which `main` has too and which waits for its repair. A line `precompile` gets the warning "the code for these types has a step that
  stops the run" when its own method has an error and a written result type, as `precompile(describe, (Cell{Int},))` for a `describe(cell::Cell{T})::String` that calls a missing function. The
  question `is_line_code_blocked` looks only at errors in other functions. The fault has a line in [known-differences.tsv](../../test/known-differences.tsv), because the fixed seeds of a land
  show it with the random programs of this branch.
- **`KeptBoundTest` went over its 5,000 MB at GitHub.** `main` needed 4,891 MB, and the compiler has 2.5 % more functions. The calls of the compiler left 2,580 MB in the region of its own program, which holds
  86 MB. The tests now give this memory back, so the peak is 2,881 MB with the same seeds and the same edits
  ([the limits of the tests](the-tests-have-a-limit-for-one-file-and-for-one-job.md)).
- **A program without a macro does not pay for the macros.** The first exact run had 2.5 to 3.8 % more instructions for `list`, `show`, `load` and `set --whole` of 10,000 functions. The causes: a search through all names of Julia for each
  definition, which is a binary search now, and walks through each definition for what only a call of a macro has. After the repair, the compiler needs 0.8 % fewer instructions for the same source than the compiler without the macros.
  With the other branches of the land, `set --whole` still needed 2.1 % more. Three more questions ran for each node or each definition: whether a node defines a thing, which compared more than one time, whether a block
  starts with a `$`, and whether the call of a macro has the group of a thing. The first two compare one number now, and the third one asks only for a thing without a group. `set --whole` needs 0.5 to 1.7 % more than before
  the land. Two builds of nearly the same code differ by 0.6 % in this row, because the addresses in the memory change.
- **The compiler with its own source needs 7.1 % more,** because the source is 3 % longer and starts an 11th search for free memory, where the shorter source has 10. Without any search it needs 2.4 % more. The search needs the rest.
- **The memory of the compiler with its own source grows only with the source.** It is 583,700 kB for three rounds of `CompilerRounds`, 3.3 % more than on `main` before the land, and 12.0 % more than the record of `functions-and-keywords`, which
  lands just before. The source is 3.3 % longer than that of this branch, and the moment of a search for free memory decides the number, so it moves in steps. For one source, the two compilers need the same memory: 521,772 and 522,116 kB for
  the source of `functions-and-keywords`, and 584,208 and 583,968 kB for that of this branch. The largest memory of the compile, 563,180 kB, has the same cause. On 2026-12-28, the owner accepted 583,956 and 562,412 kB
  as new records. The repairs after this answer brought 768 kB, which is 0.14 %.
- **The other measures that compile the source of the compiler** are 2.0 to 3.6 % worse than the records of `functions-and-keywords`, as the owner accepted on 2026-12-27. For the old source of 2bb1785, the compiler needs 1.2 % fewer instructions.
  No other row is 2 % worse. These are the rows of 486dfabe4. The faster search for the row of a call, which lands together with the macros, makes a round of `DictionaryCopies` 30 % cheaper.
- **The seed has 5,719,748 bytes,** 2.4 % more than the seed without the macros, the texts and the buffers, which land together. The parser for a program has 1,345 definitions, and an executable that calls it gets 621,440 bytes larger.

### The parts

The number of parts is fixed. Each one ends with its near tests green, the documents up to date, and one commit.

- [x] **Part 1: the parser, the reader and the printer** know the forms. *Done when* 10,000 random programs with macros give the same tree and the same bytes again, the reader with the parser of Julia gives the
  same trees, and the new form of each of the 32 macros of [real-macros.jl](../../probe/real-macros.jl) goes through both.
- [x] **Part 2: a call is a thing,** with what it defines, its uses, its number in an edit, a rename, a merge, and `save` and `load`. *Done when* each rule of section 5 has a test, except for the fields that a
  macro adds.
- [x] **Part 3: a name in a `quote`,** with two programs, and the errors before step 4. *Done when* each rule for a name and each of the three errors has a test.
- [x] **Part 4: `Code` and `parse_code`.** *Done when* random texts give the tree that the parser of Julia gives, without the lines and with one form for one meaning, and the three sizes are in this section.
- [x] **Part 5: the documents,** with decision 273. *Done when* no document says that the language has no macros.
