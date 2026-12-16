# The macros are a program of their own

> **Status (2026-12-16):** the owner decided the main points and asked for this plan. Its other choices are
> proposals that the owner did not approve yet. No step started. It stands on
> [the bound database](the-program-is-a-bound-database.md). Step 1 can start at any time. The other steps start after
> step 6 of [the compiler that compiles itself](the-compiler-compiles-itself.md), so the server and the store are
> written one time.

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

All other choices in this plan are proposals of the assistant.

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
  program names the result.
- **In git, it is the folder `macro/`** of the same commit. So a commit still holds all that its program needs. A thing
  that both programs list has the same number in both places. The code that a macro made is never in git.

**A function that both programs use is one thing.** Each version of it is stored once, and equal machine code is stored
once too. Both programs can list the same version, or two different ones:

| | The macro program lists | The main program lists |
|---|---|---|
| at the start | `get_document` version 1 | `get_document` version 1 |
| after a fix in the main program | version 1 | version 2 |
| after `giulia take agent-a/macro get_document` | version 2 | version 2 |

The macro program takes the fix only when an agent asks for it, because the main program names an exact version of its
macro program. The answer to the fix says that the macro program lists another version. A function can call a thing that
the macro program does not list. This is then an error that names the thing, and the agent takes it too.

| Command | What it does |
|---|---|
| `giulia set agent-a/macro` | puts definitions into the macro program, and makes it when there is none |
| `giulia take agent-a/macro <thing>...` | lets the macro program list the version that the program above it lists |
| `giulia show agent-a wrap` | prints what the agent wrote, so the call |
| `giulia plain agent-a wrap` | prints the code that the compiler gets, and which macro made each part |
| `giulia test agent-a` | as today, and it also gives the results of the tests of the macro program |

## 5. A macro call

- **It is data in the main program.** A call between the definitions is a thing, with a number and a place, and
  without a name. A call in a body is an expression of this body.
- **It contains only ordinary code.** So the binder of the bound database binds each name in it, with no new rule. A
  new name comes from a definition in the call, such as `function wrap end`, or from a variable of a closure.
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
  its place in the made code.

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
  has a number there, as in the bound database.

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
3. It compares each result with the old one. Equal code is no edit for the compiler.

**A call runs as a test runs.** It runs in a copy of a process, with marks for the functions that ran, 1 s of processor
time and a stack of 8 MB. A test gives `passed` or `failed`, and a macro call gives code.

**The record of a result** has three parts. The result fits each program in which all three are the same:

1. the content of the call;
2. the functions of the macro program that ran, each with the hash of its bytes;
3. the questions about the main program, with their answers.

The number of the macro program is not in the record. So a new macro program repeats only the calls that used a changed
function. This is the rule that the compiler has for its own functions.

**The links are an answer of their own.** For each node of the made code, they hold the written node that it comes from,
or the place in the macro. They are not in the plain code. So new links compile nothing.

### The cost of an edit

The example of the first plan, with `wrap` from `@wrap_at`. The table follows from the design. **Step 1 must give it.**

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
- **An error in made code** names the written part through the link. When the part came from the macro itself, the error
  names the call and the place in the macro.
- **The limit of the depth is 100.** A call that a macro made is one level deeper than the call that made it.
- **Two methods with the same function and types** are an error at both, when at least one is made. So the result does
  not depend on an order.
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

**The four macros that read other definitions:**

- `@gestures`, `@gesture_set` and `@gesture_case` read the fields of an event or a gesture. All 50 of these structs are
  plain written structs, so decision 4 holds.
- `@content_view` reads the fields of a document struct. It has 20 uses. 18 of these structs are written in a call of
  `@document`, and `@domain` makes the other two. They are then written in the call of `@domain`.
- `@content_view` also runs a function of the editor, `is_child_view_field`. Decision 4 does not permit this. One
  document gives a special answer there, so the port writes this answer into the call.

## 10. What changes in the system

- **The language** gets `macro`, `quote … end`, `$` in a `quote`, the macro call, and the type `Code`. The syntax is that
  of Julia.
- **The store.** A program has one more part: the macro program that it names, or none. The results of macro calls
  are kept in the same database with their records, as the results of tests.
- **The server** does the macro step before the check. The compiler does not change.
- **`collect`** also keeps each program that a kept program names.
- **Stock Julia** can not run the main program, because the macro does not work on the trees of Julia. The comparison
  takes the plain program. The macro program is compared as each other program.

## 11. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit.

- [ ] **Step 1: the probe.** It has two parts, and no compiler.
  *The rules:* a model in Julia of written programs, macro programs, records and merges.
  *The real macros:* one real use of each of the 32 macros of projectured in the new form, with what it reads and which
  names it makes.
  *Done when* the model gives the table of section 7. After 100,000 random edits and merges, each kept plain program is
  equal to a new one, and the order of the calls changes nothing. Copies of the model with a deliberate fault must fail. If
  a real macro does not fit the rules, the plan stops for a decision of the owner.
- [ ] **Step 2: the language.** The reader, the printer and the binder know the new syntax, with the rule for a name in a
  `quote`.
  *Done when* text with macros gives the same tree and the same bytes again for 10,000 random programs, and each rule of
  section 5 has a test.
- [ ] **Step 3: the macro program.** A program names its macro program. The path `/macro` works in each command, and in
  `merge`, `save`, `load` and `collect`. The command `take` is new.
  *Done when* the six programs of section 3 come from the real commands, two stores exchange them through git, and the
  table of `get_document` in section 4 holds with one stored copy of each version.
- [ ] **Step 4: the macro step.** The calls run in copies of a process, with their records.
  *Done when* the real commands give the table of section 7.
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
- **A macro with a syntax of its own.** Decision 6 does not permit it. About 700 of the 3,500 uses in projectured need a
  new form for this reason, such as those of `@gestures`.
- **One macro program for two projects.** This needs a design for libraries.

## 14. Risks

- **An edit of a macro with many calls.** `@document` has 613 uses, and each one makes about 15 methods. If an edit
  changes each result, about 9,200 methods compile. With 1 ms for each, this is 9 s of processor time. In the 30 days
  before this plan, no commit of projectured changed `@document`.
- **An old version in the macro program.** After a fix of a function that both programs use, the macro program lists the
  old version until an agent takes the new one. In projectured, this concerns at most 36 functions.
- **A macro that needs a made field.** `@document` adds the fields `selection` and `mouse_target`, which no agent wrote.
  No other macro can see them. `@content_view` leaves out both today, and step 1 checks each macro.
- **The form of the store is a promise.** When it changes, each macro program that reads trees must change too.
