# The macros are a program of their own

> **Status (2026-12-17):** approved by the owner, who decided its main points on 2026-12-16. Step 1 is done. It found one
> rule that did not work, because ordinary code of the editor uses fields that only a macro makes. The owner agreed to a new
> rule and to seven smaller ones on the same day, and [section 15](#15-what-step-1-gave) has the reasons. The plan stands on
> [the bound database](../done/the-program-is-a-bound-database.md). The other steps start after step 6 of
> [the compiler that compiles itself](the-compiler-compiles-itself.md), so the server and the store are written one time, and after the JSON editor runs: [the order of the language plans](a-call-selects-its-method-when-the-program-runs.md#16-the-order-of-the-language-plans).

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

- **The language** gets `macro`, `quote … end`, `$` in a `quote`, the macro call, the default value of a field in a call,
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
- [ ] **Step 2: the language.** The reader, the printer and the binder know the new syntax, with the rule for a name in a
  `quote`.
  *Done when* text with macros gives the same tree and the same bytes again for 10,000 random programs, and each rule of
  section 5 has a test. The rules for a field that a macro adds need the macro step, so step 4 tests them.
- [ ] **Step 3: the macro program.** A program names its macro program. The path `/macro` works in each command, and in
  `merge`, `save`, `load` and `collect`. The small merge of
  [its plan](a-merge-brings-single-definitions.md) brings one function into a macro program.
  *Done when* the six programs of section 3 come from the real commands, two stores exchange them through git, and the
  table of `get_document` in section 4 holds with one stored copy of each version.
- [ ] **Step 4: the macro step.** The calls run in copies of a process, with their records. The binder finds the fields that
  a macro adds.
  *Done when* the real commands give the table of section 7, and each rule for a field that a macro adds has a test. So has a field in a macro call, such as
  `@reference ::SyntaxNode.children`: it holds the number of the field, as [plan D](a-field-is-found-by-its-name.md) says.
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
