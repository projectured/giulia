# The program is a bound database

> **Status (2026-12-16):** approved by the owner. The owner decided its main points in a discussion about the
> port of the projectured editor. No step started. It comes before step 6 of
> [the compiler that compiles itself](the-compiler-compiles-itself.md), which writes the server and the store
> again. Steps 2 to 5 of that plan do not change.

## 1. The goal

Today the store holds each definition as a text. The checker looks up each name in it, again and again. After
this plan, the store holds data: each name is in one place, and each use points to the thing that it means.

This plan answers one question:

**Can a program be data in which no name is looked up, and still go to git as text that a person can read?**

| Goal | What this plan gives |
|---|---|
| short cycle | A rename compiles nothing and runs no test. |
| many agents | A merge can not change the meaning of a call without a message. Today it can (section 7). |
| people read the code | Git holds readable text, and the database can be made again from it. |
| the port of the editor | A macro can make code that points to things, so its names can not clash with others. |

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | Each name is stored once, in the thing that has it. A use stores the thing. | the owner, 2026-12-16; for Julia code in projectured on 2026-10-09 |
| 2 | Names are read only when text comes in. | the owner, 2026-12-16 |
| 3 | Only a request breaks a binding. | the owner, 2026-10-09, about bound Julia code |
| 4 | A use points to a thing and not to a version of it. The program picks the version. | a proposal that the owner did not contradict, 2026-12-16; it follows from decision 7 of the first plan |
| 5 | A program lists only the versions that agents wrote. A made version is found by what it was made from. | the owner, 2026-12-16 |
| 6 | Git does the version control. The text is a form of the database in several files: git can handle it, people can see it, and the number of a thing is in it in a way that does not disturb. | the owner, 2026-12-16 |
| 7 | The database does each merge. | the owner, 2026-12-16 |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

## 3. The data

### A thing

A **thing** is what a name can mean: a struct, a field, a function, a method of a function, a constant, a
library, or a group. It has a **number** that never changes. The number has 10 characters, such as `k3f9a2m7qd`,
and it is random. Two stores that know nothing of each other then do not give one number to two things. The
chance of one clash among 100,000 things is about 1 in 200,000.

Arguments and variables are no things. They belong to one definition, which holds a list of their names.

### The three parts of a thing

A program gives each thing up to three parts, and each part has versions of its own:

| Part | What it is | Example |
|---|---|---|
| name | one text | `wrap` |
| place | a group, and a position in it | `motion.jl`, after `State` |
| content | the definition as a tree, without its own name | the arguments and the body |

So one agent can rename a struct while another one adds a field, and nothing is in conflict. A method has no
name, because its function has it.

A **group** is a list of things that belong together. It becomes one file. It gives a name no meaning: there are
no modules, and two things can have the same name.

### A use

```julia
function advance(state::State)
    return State(wrap(state.position + state.speed), state.speed)
end
```

The content of this method, with words in place of the numbers:

```
method of  function(advance)        arguments: 1 of type struct(State)
return  make struct(State) (
            call function(wrap) ( argument 1 . field(position)  +  argument 1 . field(speed) ),
            argument 1 . field(speed) )
names of the arguments: state
```

- **A call points to the function,** and not to the method. The method depends on the types at the call and on the
  program, so it stays a question of the compiler.
- **A use that nothing fits** holds its name and is *unbound*. Its definition has an error. This is the only use
  that holds a name.
- **A deleted thing keeps its name while something uses it.** The users then have the error "`wrap` was deleted".
- **Comments are a part of the tree,** each one at a definition, a field or a statement. Spaces and line ends are
  not stored.

A use of a field whose object has no known type can not be bound. The language of this plan knows each type. In
the language of the editor, such a use keeps the name of the field.

## 4. When text comes in

`giulia set` reads a text, as today. Then it finds the thing of each name, one time:

1. **Which thing does a definition define?** The one whose number is written with it. Without a number, the thing
   with this name; for a method, the one of this function with the same types of arguments. If there is none, it
   is a new thing.
2. **Which thing does a use mean?** The thing that the old version of the same definition used under this name.
   Otherwise the one thing with this name, in the program or in the same text.
3. **More than one thing has the name:** the text is refused. The error lists them with their numbers.
4. **No thing has the name:** the use stays unbound. It binds as soon as exactly one thing has the name. This
   breaks no binding, because there was none.

The number can be written in a name: `var"wrap~k3f9a2m7qd"`. Julia has this form for a name with any characters.

| Command | What it does |
|---|---|
| `giulia set <branch> [<group>]` | as today; new things go to the end of the group |
| `giulia rename <branch> <thing> <name>` | changes one name |
| `giulia bind <branch> <thing> <thing>` | lets each use of the first thing mean the second one |
| `giulia move <branch> <thing> <group> [<thing>]` | changes the place, to the end of a group or behind a thing |
| `giulia save <branch> <folder>` | writes the files of a program |
| `giulia load <folder> <branch>` | reads the commit that git has in this folder |

An agent names a thing as today: `wrap`, `wrap(Int)`, `State.speed`, `motion.jl`, or by its number.

`bind` is for two cases. An agent deleted a function and wrote another one with the same name. Or two agents wrote
the same helper, and one of the two must go.

## 5. The text in git

### The form

```julia
# The motion of one body.

struct State                                         # ~h5n2r9v3bk
    position::Int                                    # ~c6j3u8e5hf
    speed::Int                                       # ~z1y7d4g8sm
end

# Back to the start after 100 steps.
function wrap(position::Int)                         # ~k3f9a2m7qd p8w4c6t1xz
```

- **The number is the last thing in the first line.** A function with one method has one line for both, with two
  numbers: the function, then the method. A function with more methods, or with a comment of its own, has the line
  `function wrap end` with its number, and each method has one number.
- **A use is only a name.** It gets its number, as `var"wrap~k3f9a2m7qd"`, where the name would not lead back to
  the same thing: when two things have the name, or when a variable of the definition has it. The text is then
  still a correct program of Julia.
- **The answers of `giulia show` have no numbers,** except where a name needs one. An agent pays for each character.
- **A made thing is never written.**

How rare is a name that needs its number? In projectured, 2 of about 11,100 public names belong to more than one
module, and 207 of about 8,300 private ones (count of 2026-12-10).

### Save and load

- **One commit is one program,** and the store knows which one.
- **`save` writes only files that changed.** An agent makes the commit with git.
- **`load` reads each commit that the store does not know,** in the order of git, and makes one program from each.
  So the store knows the common programs that a later merge needs.
- **`load` reads only what `save` wrote.** It prints what it read, and each byte must be equal. If a person changed
  a file, the load stops and names the file. `giulia set` is the way for such a text.
- **If the store is lost,** the commits give each program back. The versions between two commits are lost, and
  the made things are made again.

### A merge that git made

A commit with two parents can come from a button on a web page. The load then makes the merge of the two programs
itself. If the files of the commit are equal to its result, the load goes on. If not, it stops and reports each
thing that differs. The agent then uses `giulia merge` and commits the result.

## 6. The merge

The merge compares each part of each thing with the last common programs, as today:

| What both sides did | Result |
|---|---|
| only one side changed the part | its version |
| both changed the name, or the content | a conflict, as today |
| both moved the thing | the place of the target branch |
| one side deleted the thing, the other one changed its content | a conflict, as today |
| one side deleted the thing, the other one wrote a new use of it | the use has an error, and the answer names it |
| both gave one function a method with the same types | a conflict |
| both made a thing with the same name | both stay, and the answer lists them |
| both put a thing at the same position | both stay, in the order of their numbers |

The last two rows are no conflict, because no call changes its meaning.

## 7. The cost of an edit

The column "today" was measured on 2026-12-16 with the server of step 6 of the first plan, on its example. The
column "bound" follows from this design. **Step 1 must give it.** Each cell has the new versions / the functions
that compile / the tests that run.

| Edit | Today | Bound |
|---|---|---|
| the function `wrap` gets another name | 3 / 3 / 3 | 1 / 0 / 0 |
| the field `speed` gets another name | 4 / 5 / 3 | 1 / 0 / 0 |
| an argument of `wrap` gets another name | 1 / 1 / 3 | 1 / 0 / 0 |
| a thing moves to another group | no groups | 1 / 0 / 0 |
| each edit of the table of the first plan | as there | as there |

Two merges, where agent A gave `wrap` another name and agent B wrote a new function that calls the old `wrap`:

| | Today | Bound |
|---|---|---|
| A did nothing else | the function of B has an error: "there is no function or struct wrap" | the function of B calls the same function as before |
| A also wrote another function with the name `wrap` | **the function of B calls the wrong `wrap`, and the answer has no error** | the function of B calls the same function as before |

A line merge of git gives the same wrong call without a conflict (tried on the same day).

## 8. What changes in the system

- **The store.** A definition is a tree under the hash of its content, in place of a text under its hash. A
  change has a program, a thing, a part and a version.
- **A slot** is a function with a list of types. It holds their numbers and not their names. It keeps its small
  number in the program table, which belongs to one store.
- **The questions of the compiler** ask for things. `kind(name)` becomes `kind(thing)`, `methods(name)` becomes
  `methods(function)`, and `definition(slot)` gives the content without names and comments.
- **One new question, `name(thing)`.** Only what needs a name reads it: the choice of the tests by `test_`, and the
  entry points `make_state` and `advance`. An error holds things, and `show` writes their names.
- **The printer** is new. It decides the lines and the spaces, with at most 100 characters in a line.

The binder, the printer and the merge are written in the language itself, beside the compiler. Step 6 of the plan
of the compiler then takes them without a change. The store stays in Julia until that step.

## 9. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. Step 1
can start at any time. The others start after step 5 of the plan of the compiler.

- [ ] **Step 1: the probe.** A small model in Julia of the things, the parts, the rules of sections 4 to 6 and the
  form of section 5, without a compiler.
  *Done when* it gives the column "bound" of section 7. 100,000 random edits and merges must show three things: a
  bound use never changes its thing without a request, save and load give the same program, and a name that is
  written without a number always leads back to its thing.
- [ ] **Step 2: the tree and the printer.** The reader keeps comments and the spelling of numbers, and the printer
  writes a tree as text.
  *Done when* text that the printer wrote gives the same tree and the same bytes again, for 10,000 random programs
  and for each source file of the compiler.
- [ ] **Step 3: the store and the binder.** Things, parts and programs on disk, and the commands `set`, `rename`,
  `bind`, `move` and `delete`.
  *Done when* each rule of section 4 has a test, and each command gives the edit that section 7 says.
- [ ] **Step 4: the compiler asks for things.** The questions of section 8.
  *Done when* the two tables of costs hold, and the tests of the compiler pass.
- [ ] **Step 5: the merge.**
  *Done when* each row of section 6 has a test, and both merges of section 7 give the column "bound".
- [ ] **Step 6: git.** The commands `save` and `load`, with a merge that git made.
  *Done when* two stores exchange 100 random edits through one git repository and have equal programs after each
  load, and the line merge of section 7 is refused.
- [ ] **Step 7: the proof and the measures.** Section 10, with a report in this plan.

A store of the old form is not converted. `giulia show` of the old version and `giulia set` of the new one bring
each branch over, without its history.

## 10. The proof and the measures

**The proof.** 10,000 random edits, with renames, moves, deletes and merges. After each edit, four things must hold:

1. each use that was bound before has the same thing, when the edit did not ask for another one;
2. `save` into an empty folder and `load` into an empty store give the same program and the same files;
3. the kept results are equal to those of an empty store;
4. the saved text gives the same test results in stock Julia.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Nobody measured them.

| | Measure, in a program with 10,000 functions | Limit |
|---|---|---|
| 1 | from a new body to its test results, median of 100 | 100 ms, as in the first plan |
| 2 | a rename of a function with 1,000 callers | 10 ms, and nothing compiles |
| 3 | `save` after one edit | 50 ms, and one file is written |
| 4 | `load` into an empty store | 5 s |
| 5 | the size of the store against the store of today | a report |
| 6 | the share of the numbers in the saved text | a report |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 11. Not in this plan

- **Macros.** The discussion gave their direction: a macro is a step that makes plain definitions from the written
  program, as a projection does. They get a plan of their own, which stands on this one.
- **Abstract types and the other features of the editor.** A function with many methods is already a thing here, so
  they fit into this form.
- **The converter from the Julia sources of the editor.** It can give each thing its number, because a text with
  numbers keeps them.

## 12. Risks

- **The printer decides how all code looks.** Text that an agent wrote with care comes back in another form. The
  sources of the compiler in step 2 show how good the form is.
- **Two things with one name.** After a merge, two equal helpers can stay side by side, and no error shows this. The
  answer of the merge lists them, and an agent must act on it.
- **A rename is small in the store and large in git.** The text of each caller changes, because it shows the name.
  This is the price of text that people can read.
- **Load reads the whole history.** The first load of a long history reads each commit. Step 6 measures it for
  1,000 commits.
