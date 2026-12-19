# The program is a bound database

> **Status (2026-12-16):** approved by the owner. The owner decided its main points in a discussion about the
> port of the projectured editor. Step 1 is done (2026-12-17). It found three rules of this plan that did not work. The
> owner agreed to a new rule for each one on the same day, and [section 13](#13-what-step-1-gave) has the reasons. Step 2 is done
> too (2026-12-17, [section 14](#14-what-step-2-gave)), and so are step 3 (2026-12-17, [section 16](#16-what-step-3-gave)), step 4
> (2026-12-17, [section 17](#17-what-step-4-gave)), step 5 (2026-12-17, [section 19](#19-what-step-5-gave)) and step 6
> (2026-12-17, [section 21](#21-what-step-6-gave)). Step 7 is done too (2026-12-17, [section 22](#22-what-step-7-gave)), so
> this plan is complete. The plan comes before step 6 of [the compiler that compiles itself](../pending/the-compiler-compiles-itself.md), which writes the server and the
> store again. Steps 2 to 5 of that plan do not change.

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
| 8 | A name without a number means the only thing that has this name. If two things have it, the text is refused. | a proposal after step 1; the owner agreed, 2026-12-17 |
| 9 | One more file holds the hash of all others. A load accepts files only when the hash is right. | a proposal after step 1; the owner agreed, 2026-12-17 |
| 10 | `set` says from which program the agent read the text. The server binds the names there, and merges the result into the branch. | a proposal after step 1; the owner agreed, 2026-12-17 |
| 11 | The number of a thing is a part of its name, and not a comment. The text for an agent shows it only where the name alone is not clear, in definitions and in uses. The files in git show it at each definition. The number has a form that no ordinary name can have. | the owner, 2026-12-17, in the session about the port of the editor, which sent it here |
| 12 | The number in a name is a small one: `wrap₄₁₂`. The long number `k3f9a2m7qd` stays inside the store, and one more file in git has the long number of each small one. | the owner, 2026-12-17, about the form `var"wrap~k3f9a2m7qd"`, which the owner did not like |

All other choices in this plan are proposals of the assistant, which the owner approved with the plan.

## 3. The data

### A thing

A **thing** is what a name can mean: a struct, a field, a function, a method of a function, a constant, a
library, or a group. It has a **long number** that never changes. The long number has 10 characters, such as `k3f9a2m7qd`,
and it is random. Two stores that know nothing of each other then do not give one long number to two things. The
chance of one clash among 100,000 things is about 1 in 200,000.

No person and no agent reads a long number. Each thing except a method has a small **number** too, such as 412, and a name with its number is `wrap₄₁₂`
([section 20](#20-the-design-of-step-6)).

Arguments and variables are no things. They belong to one definition, which holds a list of their names.

### The three parts of a thing

A program gives each thing up to three parts, and each part has versions of its own:

| Part | What it is | Example |
|---|---|---|
| name | one text | `wrap` |
| place | a group, and a position in it | `motion.gl`, after `State` |
| content | the definition as a tree, without its own name | the arguments and the body |

So one agent can rename a struct while another one adds a field, and nothing is in conflict. A method has no
name, because its function has it. A function and its method have a place each.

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
- **Comments stand beside the tree,** each one with the number of its definition, field or statement. So does the spelling of a number,
  such as `1_000`. Spaces and line ends are not stored.

**The type of the object decides the field.** If `advance` later gives another struct, the use in
`advance(state).speed` still means the field of `State`, and it has an error until an agent writes it again.

A use of a field whose object has no known type can not be bound. The language of this plan knows each type. In
the language of the editor, such a use keeps the name of the field.

## 4. When text comes in

`giulia set` reads a text, as today. Then it finds the thing of each name, one time:

1. **Which thing does a definition define?** The one whose number is written with it. Without a number, the thing
   with this name; for a method, the one of this function with the same types of arguments. If there is none, it
   is a new thing.
2. **Which thing does a use mean?** An argument or a variable of the definition, if one has this name. Otherwise the
   only thing with this name, in the program or in the same text. For a field, it is the only field with this name in the
   struct of the object.
3. **More than one thing has the name:** the text is refused. The error lists them with their numbers.
4. **No thing has the name:** the use stays unbound. It binds as soon as exactly one thing has the name. This
   breaks no binding, because there was none.

What the old version of the definition used under this name does not matter. If two things have the name, `show` writes the
number, so an agent that changes one line of the text keeps all the other uses.

The number can be written in a name: `wrap₄₁₂`. An ordinary name can not have this form, because a name in Giulia has only plain letters, digits, `_` and `!`.

| Command | What it does |
|---|---|
| `giulia set <branch> --from <program> [<group>]` | puts a text into a branch that was read in this program; new things go to the end of the group, in the order of the text |
| `giulia rename <branch> --from <program> <thing> <name>` | changes one name |
| `giulia bind <branch> --from <program> <thing> <thing>` | lets each use of the first thing mean the second one |
| `giulia move <branch> --from <program> <thing> <group> [<thing>]` | changes the place, to the end of a group or behind a thing |
| `giulia delete <branch> --from <program> <thing>` | removes a thing; a function goes with its methods |
| `giulia save <branch> <folder>` | writes the files of a program |
| `giulia load <folder> <branch>` | reads the commit that git has in this folder |

An agent names a thing as today: `wrap`, `wrap(Int)`, `State.speed`, `motion.gl`, or by its number.

`bind` is for two cases. An agent deleted a function and wrote another one with the same name. Or two agents wrote
the same helper, and one of the two must go. A method can not go over to a struct in this way, so such a request is
refused.

### A text from an older program

An agent reads a text, others change the program, and then the agent sends its text. A name in it can mean another thing by
then. So `set` gets the number of the program in which the agent read the text. Each answer of `show` and of `set` has this
number.

```
giulia show agent-a advance                       the answer names program 12
                                                  another agent gives `wrap` the name `wrap_position`, and writes another `wrap`
giulia set agent-a --from 12 < new-advance        `wrap` in this text still means the function from program 12
```

- **The server reads the text in program 12,** with the rules above. This gives an edit of program 12. Then it merges the edit
  into the newest program of the branch, with the rules of section 6.
- **If the newest program is still 12,** there is nothing to merge.
- **If another agent changed the same definition,** the text is refused, and the answer shows both versions. Nothing
  changed then.
- **The number is always necessary.** Without it, the server can not know that a text is old.
- **If `giulia collect` deleted program 12,** the text is refused, and the agent reads the definition again.

## 5. The text in git

### The form

```julia
# The motion of one body.

struct State₁₂
    position₁₃::Int
    speed₁₄::Int
end

# Back to the start after 100 steps.
function wrap₄₁₂(position::Int)
    return rem(position, 100)
end
```

- **The number is a part of the name** (decisions 11 and 12). So it stays with the name when a person or an agent moves or copies a line, and a definition and its uses have the
  same form. Another name with the old number is a rename: `function turn₄₁₂(position::Int)`.
- **An empty line after a comment** says that it belongs to the file and not to the first definition.
- **The order in the file is the place.** The text has no other mark for it.
- **A use is only a name.** It gets its number, as `wrap₄₁₂`, where the name would not lead back to
  the same thing: when two things have the name, when a variable of the definition has it, or when the thing was
  deleted. A field needs it when the struct of the object has no such field, or two.
- **Stock Julia can not run this text,** because two functions can have one name. To compare a program with stock Julia, a test takes the contents of the store, which have a
  long number in the place of each name.
- **The answers of `giulia show` have no numbers,** except where a name needs one, in a definition or in a use. An agent pays for each character. This is built
  ([decision 44](../../documentation/design/architecture-decisions.md#44-a-name-has-its-number-only-where-the-name-is-not-enough)).
- **A made thing is never written.**

How rare is a name that needs its number? In projectured, 2 of about 11,100 public names belong to more than one
module, and 207 of about 8,300 private ones (count of 2026-12-10).

### Save and load

- **One commit is one program,** and the store knows which one.
- **`save` writes only files that changed.** An agent makes the commit with git.
- **`save` also writes the file `numbers`.** It has one line for each thing: its number and its long number. No person has to read it.
- **`save` also writes the file `hash`.** It has one line: the SHA-256 of a list with the name and the SHA-256 of each other
  file. The folder `macro/` of the macro program has a file of its own.
- **`load` reads each commit that the store does not know,** in the order of git, and makes one program from each.
  So the store knows the common programs that a later merge needs.
- **`load` reads only what `save` wrote.** It accepts a commit only when the hash is right. Otherwise it stops, and names the
  files that this commit changed. `giulia set` is the way for a text that a person changed.
- **If the store is lost,** the commits give each program back. The versions between two commits are lost, and
  the made things are made again.

### A merge in git

When two sides change the program in different ways, both change the line in `hash`. So git always stops with a conflict in
this file, also when it can merge all other lines. Then the agent loads both commits, uses `giulia merge`, saves the result into the folder, and
ends the commit of git.

The load of a commit with two parents is the same as for each other one: the hash must be right. The store notes both
parents, because a later merge needs the last common programs. It does not make the merge again, because it does not know
how an agent decided a conflict.

When only one side changed the program, git takes the files of this side, and the hash is right.

## 6. The merge

The merge compares each part of each thing with the last common programs, as today. `giulia merge` uses it for two branches,
and `giulia set` for a text from an older program:

| What both sides did | Result |
|---|---|
| only one side changed the part | its version |
| both changed the name, or the content | a conflict, as today |
| both moved the thing | the place of the target branch |
| one side deleted the thing, the other one changed its content | a conflict, as today |
| one side deleted the thing, the other one wrote a new use of it | the use has an error, and the answer names it |
| one side deleted a group, the other one put a thing into it | the group stays |
| both gave one function a method with the same types | a conflict |
| both made a thing with the same name | both stay, and the answer lists them |
| both put a thing at the same position | both stay, in the order of their numbers |

The last two rows are no conflict, because no call changes its meaning.

The places are one list for each group, so the merge of the places is the merge of two lists: it keeps the longest common
part.

## 7. The cost of an edit

The column "today" was measured on 2026-12-16 with the server of step 6 of the first plan, on its example. The
column "bound" comes from the model of step 1 ([bound-database-costs.jl](../../probe/bound-database-costs.jl)), on the same
example. Each cell has the new versions / the functions that compile / the tests that run.

| Edit | Today | Bound |
|---|---|---|
| the function `wrap` gets another name | 3 / 3 / 3 | 1 / 0 / 0 |
| the field `speed` gets another name | 4 / 5 / 3 | 1 / 0 / 0 |
| an argument of `wrap` gets another name | 1 / 1 / 3 | 1 / 0 / 0 |
| a struct moves to another group | no groups | 1 / 0 / 0 |
| a function and its method move to another group | no groups | 2 / 0 / 0 |
| each edit of the table of the first plan, rows 1 to 9 | as there | the same functions compile and the same tests run |
| `wrap` is deleted, and comes back with its number | nothing compiles, no test runs | the same |
| `wrap` comes back without its number | nothing compiles, no test runs | it is another thing: the callers keep their error until `bind`, and then 3 tests run |

Two merges, where agent A gave `wrap` another name and agent B wrote a new function that calls the old `wrap`:

| | Today | Bound |
|---|---|---|
| A did nothing else | the function of B has an error: "there is no function or struct wrap" | the function of B calls the same function as before |
| A also wrote another function with the name `wrap` | **the function of B calls the wrong `wrap`, and the answer has no error** | the function of B calls the same function as before |

A line merge of git gives the same wrong call without a conflict. The model of step 1 shows this with the new form of the
text too.

## 8. What changes in the system

- **The store.** A definition is a text with numbers in the place of names, under its hash (section 15). A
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

- [x] **Step 1: the probe** (2026-12-17, section 13). A small model in Julia of the things, the parts, the rules of
  sections 4 to 6 and the form of section 5, without a compiler.
  *Done when* it gives the column "bound" of section 7. 100,000 random edits and merges must show three things: a
  bound use never changes its thing without a request, save and load give the same program, and a name that is
  written without a number always leads back to its thing.
- [x] **Step 2: the tree and the printer** (2026-12-17, section 14). The reader keeps comments and the spelling of numbers, and the printer
  writes a tree as text.
  *Done when* text that the printer wrote gives the same tree and the same bytes again, for 10,000 random programs
  and for each source file of the compiler.
- [x] **Step 3: the store and the binder** (2026-12-17, sections 15 and 16). Things, parts and programs on disk, and the commands `set`, `rename`,
  `bind`, `move` and `delete`.
  *Done when* each rule of section 4 has a test, and each command gives the edit that section 7 says. A `set` from an older
  program is refused until step 5 gives it the merge.
  The compiler of the prototype went away before this step.
- [x] **Step 4: the compiler asks for things** (2026-12-17, section 17). The questions of section 8.
  *Done when* the two tables of costs hold, and the tests of the compiler pass.
- [x] **Step 5: the merge** (2026-12-17, sections 18 and 19).
  *Done when* each row of section 6 has a test, and both merges of section 7 give the column "bound". 1,000 random texts from
  older programs give no use that means another thing than in the program of the text.
- [x] **Step 6: git** (2026-12-17, sections 20 and 21). The commands `save` and `load`, the small numbers (decisions 11 and 12), and the files `numbers` and `hash`.
  Step 1 of [the system that needs no Julia](../pending/the-system-needs-no-julia.md) comes before this step, because `save` writes the names of the
  groups as files into git, and they must then end in `.gl`.
  *Done when* two stores exchange 100 random edits through one git repository and have equal programs after each
  load. Git must stop at each merge where both sides changed the program, also at the one of section 7, and the load must
  refuse a file that a person changed.
  - [x] Part A: the small numbers (2026-12-17, section 21).
  - [x] Part B: `giulia save` (2026-12-17, section 21).
  - [x] Part C: `giulia load` (2026-12-17, section 21).
  - [x] Part D: the exchange of two stores through git, and the measures (2026-12-17, section 21).
- [x] **Step 7: the proof and the measures** (2026-12-17, section 22). Section 10, with a report in this plan.

A store of the old form is not converted. `giulia show` of the old version and `giulia set` of the new one bring
each branch over, without its history.

## 10. The proof and the measures

**The proof.** 10,000 random edits, with renames, moves, deletes, merges and texts from older programs.
After each edit, four things must hold:

1. each use that was bound before has the same thing, when the edit did not ask for another one;
2. `save` into an empty folder and `load` into an empty store give the same program and the same files;
3. the kept results are equal to those of an empty store;
4. the program, printed with the number in each name, gives the same test results in stock Julia.

One difference stops the plan until its cause is known.

**The measures.** The limits are proposals of the assistant. Nobody measured them.

| | Measure, in a program with 10,000 functions | Limit |
|---|---|---|
| 1 | from a new body to its test results, median of 100 | 100 ms, as in the first plan |
| 2 | a rename of a function with 1,000 callers | 10 ms, and nothing compiles |
| 3 | `save` after one edit | 50 ms, and two files are written: the one that changed, and `hash` |
| 4 | `load` into an empty store | 5 s |
| 5 | the size of the store against the store of today | a report |
| 6 | the share of the numbers in the saved text | a report |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 11. Not in this plan

- **Macros.** They have [a plan of their own](../pending/the-macros-are-a-program-of-their-own.md), which stands on this one.
- **Abstract types and the other features of the editor.** A function with many methods is already a thing here, so
  they fit into this form.
- **The converter from the Julia sources of the editor.** It can give each thing its number, because a text with
  numbers keeps them.

## 12. Risks

- **The printer decides how all code looks.** Text that an agent wrote with care comes back in another form. The
  sources of the compiler show how good the form is (section 14).
- **Two things with one name.** After a merge, two equal helpers can stay side by side, and no error shows this. The
  answer of the merge lists them, and an agent must act on it.
- **A rename is small in the store and large in git.** The text of each caller changes, because it shows the name.
  This is the price of text that people can read.
- **A button for a merge on a web page** works only when one side did not change the program. Two agents that work through git
  must use `giulia merge`.
- **Load reads the whole history.** The first load of a long history reads each commit. Step 6 measures it for
  1,000 commits.

## 13. What step 1 gave

Step 1 ran on 2026-12-17. It is a model in Julia with three files:

| File | What it does |
|---|---|
| [bound-database.jl](../../probe/bound-database.jl) | the things, the rules for names, the text for git, and the merge |
| [bound-database-edits.jl](../../probe/bound-database-edits.jl) | random edits and merges, with the checks |
| [bound-database-costs.jl](../../probe/bound-database-costs.jl) | a small compiler that asks for things; it gives the table and the two merges of section 7 |

### The design holds

The run had 88,375 random edits that changed a program, and 17,208 merges, in 700 separate histories with four branches
each. A program had 42 things in the median and 80 at most. All names came from a list of 14 words, so two things often
had the same name. Real programs have far fewer such cases.

| Claim | Wrong results |
|---|---|
| a bound use never changes its thing without a request | 0 |
| save and load give the same program | 0 |
| a name without a number leads back to its thing; a search that knows only the text found this for 123,709 names | 0 |

The checks can fail. Eight copies of the model have one deliberate fault each, and the checks found each fault within
10,000 steps. So 0 is a result.

### Three rules did not work

The owner agreed to the three new rules on 2026-12-17. They are in sections 4 and 5 now.

| | The old rule | What happened | The new rule |
|---|---|---|---|
| 1 | A name in a new text means the thing that the old version of the same definition used under this name. | `wrap` was deleted, and another agent wrote a new `wrap`. The caller is written again with the call `wrap`. The rule takes the deleted one. The checks found wrong results in each of 50 histories. | decision 8 |
| 2 | The load makes a merge of git again, and compares. | The load stopped at 11,665 of 17,208 correct merges. In 10,642 of them an agent had decided a conflict, and the load does not know the decision. | decision 9 |
| 3 | The text of `set` is read in the newest program of the branch. | An agent read a definition, others changed the program, and the agent sent the definition again. In 410 of 6,867 tries a name then meant another thing, and no error showed it. | decision 10 |

**Decision 8** is the rule of the model, so the 0 wrong results above are its test.

**Decision 9.** The probe made 1,470 of the merges with git, line by line:

| Result of git | Merges | With the file of the hash |
|---|---|---|
| a conflict | 1,311 | a conflict |
| clean, and both sides had changed the program in different ways | 137 | a conflict |
| clean, because only one side had changed it, or both in the same way | 22 | clean, and the hash is right |

Of the 159 clean merges, 25 gave another program than the database, and the form of the text did not show it. In one of these, a
use meant another thing. The hash also finds a text that a person changed in a correct form, such as `100` to `50`. With
the old rule, the load accepts such a text.

**Decision 10.** The probe tried the new rule for 6,864 of these texts: no name changed its meaning, and no text was refused. Code
of an agent in a request needs no number of a program, because [a request works with one
program](../pending/the-tools-of-an-agent-are-functions.md#5-a-request-takes-effect-completely-or-not-at-all).

### Smaller corrections

These are in the sections above now:

- the number of a group in its file, and two groups with one name (section 5);
- the line of a function whose method stands in another place (section 5);
- a deleted thing always has its number in a use, so a plain name never means it (section 5);
- a saved text has the syntax of Julia, but stock Julia can run only the form with a number in each name (sections 5 and 10);
- a deleted group stays when the other side put a thing into it (section 6).

### What step 1 did not show

- **The speed.** The model looks at the whole program after each edit. Step 7 measures the real one.
- **The other commands with an old name.** `rename`, `delete`, `bind` and `move` name a thing too. `giulia delete agent-a wrap`
  can delete the wrong `wrap`, when the agent read the name in an older program. Step 3 must settle this, for example with
  `--from` for these commands too.
- **How often a name needs its number** in a normal program. In the example of section 7, no use needs one.
- **One conflict too many.** A name that meant nothing gets its thing by itself when an agent writes this thing. If the other
  side changed the same definition, the merge calls this a conflict. It occurred in 210 merges. Step 5 must treat it as
  no change.

## 14. What step 2 gave

Step 2 ran on 2026-12-17. It added two files to the compiler, in its own language: [Note.gl](../../compiler/Note.gl) for the comments and the
spelling of the numbers, and [Printer.gl](../../compiler/Printer.gl). The server does not use the printer before step 3.

### The result

For each text of this table, the printed text gives the same tree, the same comments and the same bytes again. Julia also reads the same program
from both texts, and no comment is lost.

| Texts | Number | Faults |
|---|---|---|
| the source files of the compiler | 19 | 0 |
| random programs | 10,000 | 0 |
| random programs and definitions of the compiler, with random comments, lines and spaces | 59,415 | 0 |

The tests find 441 of 500 random faults in the two new files. The other 59 are 52 different ones. Most of them have no effect on the text, and some
only break a line one letter too early.

**The speed** with the machine code of the compiler, on one core: it reads its own source, 678 definitions in 6,554 lines, in 8.6 ms, and
prints it in 1.5 ms. One definition needs 0.004 ms in the median. The notes cost little: for 4,124 lines the reader needs 7.0 ms, and 5.4 to
6.0 ms without them. For one function of 34 lines, it needs about 0.05 ms in both cases. So the cycle of an edit does not change.

### The form

Of 6,546 lines of the compiler, 353 change. Nearly all of them were longer than 100 characters. The rules are
in [decision 40](../../documentation/design/architecture-decisions.md#40-the-tree-alone-decides-how-the-code-looks). Two examples:

```julia
    return parser.is_in_brackets && !is_adjacent(parser) &&
           token.last + 1 == parser.tokens[parser.place + 1].first &&
           parser.tokens[parser.place + 1].kind != TOKEN_NEW_LINE &&
           (is_prefix_operator(token.name) || token.name == NAME_COLON)

        add_check_error!(checker, node,
                         combine_texts([user, " needs an array, ", describe_value(checker, node),
                                        " gives ", get_text(names, type)]))
```

### What the work decided

- **A comment is no node of the tree.** Then a new comment changes no number of a node and no key
  ([decision 39](../../documentation/design/architecture-decisions.md#39-a-comment-stands-beside-the-tree)).
- **A long text with line ends in it** keeps them as line ends. With `\n` for each one, the helpers of the machine code became lines of up to 800
  characters.
- **The lines of a comment do not change.** Their spaces can have a meaning, as in a table. So a line with a comment can be longer than 100 characters.
- **Some comments move.** One in an expression goes above its statement. One behind an `end` becomes the last line of the block. A comment
  before an `else` becomes the last line of the block before it.
- **Empty lines in a function are lost,** as section 3 says. In the Julia sources of the editor, 569 of 8,160 functions have one. An empty line between
  two constants is lost too. A comment above the second one keeps them apart.

### For the next steps

- **The comment of a file.** `set` without the name of a group can get a text that starts with such a comment. Step 3 must say where it goes.
- **A printed text has the places of the nodes** after the reader reads it. So an error can name its line without the text that an agent wrote.

## 15. The design of step 3

All choices here are proposals of the assistant.

**One compiler.** The binder needs the reader and the printer of the compiler in our own language. So the compiler of the prototype went
away first, and `bridge/` became a part of the main package.

**A content is a text with numbers in the place of names.** The printer writes it, and it has one form for each tree with its comments:

```julia
# Back to the start after 100 steps.
function var"~k3f9a2m7qd"(position::Int)
    if position < var"~m4t8x2c6wz"
```

- A name in `var"…"` is bound. Each other name is a variable, a name of the language, or a name that nothing has. Section 8 wanted a
  tree in the store. This text is the same thing, the store can show it, and stock Julia can run it.
- **The compiler gets this text.** So it never sees a name, and a rename compiles nothing. This is the larger part of step 4.
- The content of a group is its comment. The content of a function is `function var"~k3f9a2m7qd" end` with its comment.

**A place is a group and a key.** The key is a text. Between two keys there is always another one. So a move is one version, and
two agents that add a function to one group change no common part.

**The binder finds the field of a use with the checker.** The answer about a function says which field an open use means, and which bound
use does not fit its object. The binder then writes the number into the content. The printer writes a number where the name alone does
not lead back.

**Each edit names its program.** `rename`, `bind`, `move` and `delete` also get `--from`. If the branch has another program now, the edit
is refused, until step 5 merges it.

**Two things wait for later steps.** The number at each definition comes with the form for git in step 6. The merge of this step works on
the three parts, and it has only the rules of section 6 that the tests of today need.

## 16. What step 3 gave

Step 3 ran on 2026-12-17. The store holds things with three parts, and the binder is written in the language of the compiler, in six files:
`Thing.gl`, `Use.gl`, `Place.gl`, `Binder.gl`, `Edit.gl` and `ShownText.gl`. The compiler sees no name of a program.

### The result

Each rule of section 4 has a test, and the real commands give each row of the column "bound" in section 7, also for the two merges.

| Check | Number | Faults |
|---|---|---|
| random edits with all commands, in a program where many things have one name: each use keeps its thing, the text of each definition leads back to it, and the checks are those of a new compiler | 20,000 | 0 |
| random edits: the server, an empty store and stock Julia give the same outcome of each test | 12,000 | 0 |
| random edits of a program and of the compiler: each kept answer is equal to a new one | 20,000 | 0 |
| states of programs that run while other agents edit: equal to those of Julia | 147,455 | 0 |
| rounds with 16 agents at the same time: the same answers as one after the other | 100 | 0 |

The tests find 440 of 500 random faults in the new files. I read the other 60. I found no effect on an answer: they do the same in another way, or they
change a random number, a key that keeps the same order, or a check that never fails.

**The speed,** the median of 100 edits, with the real commands on a machine with other work:

| | Before step 3 | Step 3 | Limit |
|---|---|---|---|
| from a new body to its results, the example | 4.1 ms | 3.6 ms | 50 ms |
| the same with 10,000 functions, `advance` reaches all | 41 ms | 30 ms | 100 ms |
| the same, all others reach `wrap` | 18 ms | 12 ms | 100 ms |
| the same, no other reaches `wrap` | 17 ms | 8 ms | 100 ms |
| from a failed test to its report, 10,000 functions | 35 to 68 ms | 10 to 53 ms | 100 ms |
| a rename of a function with 1,000 callers, 10,000 functions | not possible | 1.2 ms | 10 ms |

The first form of step 3 was slower than before. A profile showed two causes: the server visited each function after each edit, and it read whole
programs to compare two of them. Now the compiler lists the questions with another answer
([decision 16](../../documentation/design/architecture-decisions.md#16-after-an-edit-the-server-visits-only-the-slots-with-another-answer)), and the
store reads only the parts that differ.

**The memory of the compiler** grows by 0.1 to 0.6 MB for an edit of one function, and by 3 kB for a rename. It does not depend on the size of
the program. Before, it was 0.5 MB with 10,000 functions.

### What the work decided

All of these are proposals of the assistant.

- **The number of a new group comes from the hash of its name.** Two branches that make `motion.gl` then make one group.
- **A name has its number only where the name is not enough**
  ([decision 44](../../documentation/design/architecture-decisions.md#44-a-name-has-its-number-only-where-the-name-is-not-enough)).
- **The comment of a file** belongs to a group. `set` without the name of a group refuses a text that starts with such a comment.
- **The order of a text** is the order of its new things, also when structs, functions and constants are mixed.
- **A merge compares each part of each thing.** A name or a content that both sides changed is a conflict. For a place and for the comment of a group,
  the version of the second branch holds.
- **`show`** gives a whole program, one group, or one definition. The first line of a text is `# program 12`, and `set` does not read this line.

### What an agent must know

- A thing that comes back without its number is another thing. Its users keep their error until `bind`. After this `bind`, the old name goes away too.
- `delete 'wrap(Int)'` deletes one method, and `delete wrap` deletes the function with all its methods.
- A method can not go to another function with `bind`, and `set` can not make a constant of a struct.
- A program that runs prints the names of the fields that it had at its start. It takes a new name of a field, but it refuses a field that came back
  without its number.
- A new name of a library ends the declaration that its functions are pure, because this declaration is a name.
- `set` can change the comment of a group, but it can not remove it.
- A test that gets its old name again finds its kept result.

### For the next steps

- **Step 4 is smaller now.** The compiler gets only numbers, and it has the question for the name of a thing. Open are the tables of costs of both plans.
- **Step 5 writes the merge in the language.** The one in Julia works on parts. It does not merge an edit of an older program, and it does not give the
  longest common part of two lists of places.
- **An older version of a definition** comes back when an agent sends its text with the number of the newest program. With the number of its own program, the text changes
  nothing, because it is the text of this program.
- **The text of a whole program** is made again for each `show`. With 10,000 functions this takes 0.1 s and 110 MB of the memory of the compiler,
  which is free only when the compiler starts again. Step 6 of the plan of the compiler gives each request a region of its own.
- **The first request of each kind** waits 0.7 to 1.5 s, because Julia compiles the server at that moment. The server in Giulia has no such time.

## 17. What step 4 gave

Step 4 ran on 2026-12-17. Step 3 had done most of it: a slot, a call and an error hold numbers, and the server writes the names when an agent reads an answer. Both
tables of costs already had tests. Step 4 asked one more question: **which answers still read a name?**

### The result

Before step 4, a new name compiled nothing and ran no test. But the compiler checked some functions again, because their answers had read the name. This is what a new name made it
check in the example, with three functions more that have a wrong use:

| The new name is for | Before step 4 | Step 4 |
|---|---|---|
| a function with arguments, a struct or a field | nothing | nothing |
| a function without arguments, such as `make_state` | this function | nothing |
| a constant that two functions use wrongly | these two functions | nothing |
| a test that then is no test | this function | this function, because a test has a rule of its own |

**One new question gives this.** `ASK_NAME_ROLE` says two facts about a thing: if the program has it, and if its name starts with `test_`. A new name almost never changes these, so the
way of the edit ends there. Only two answers still read a name itself: the use of a field that has no number yet, and the code of a C function.

**Both tables of costs hold:**

| Table | Test |
|---|---|
| section 7 of this plan | [BinderTest.jl](../../test/BinderTest.jl), now with the number of the functions that the compiler checks again |
| section 5 of the first plan, rows 1 to 9 | [ServerTest.jl](../../test/ServerTest.jl) and [StoreTest.jl](../../test/StoreTest.jl) |
| section 3 of [the compiler that compiles itself](../pending/the-compiler-compiles-itself.md#3-the-compiler-records-what-it-reads), rows 1 to 14 | [QuestionTest.jl](../../test/QuestionTest.jl) |

| Check | Number | Faults |
|---|---|---|
| random edits with all commands; after each one, no other answer may read a name | 30,557 | 0 |
| answers after random edits of a program and of the compiler, each equal to a new one | 5,978,933 | 0 |
| faults that I put into the new question | 4 | all 4 found |

**The speed did not change in a way that I can see.** `main` and the branch ran five times in turn, with 10,000 functions, on a machine with other work. The table has the median of
the five runs, and the shortest and the longest one in parentheses:

| | `main` | Step 4 |
|---|---|---|
| from a new body to its results, `advance` reaches all | 34.6 ms (32.5 to 37.5) | 35.1 ms (31.8 to 36.7) |
| the same, all others reach `wrap` | 15.1 ms (12.7 to 16.8) | 15.6 ms (14.3 to 16.2) |
| from a failed test to its report, `advance` reaches all | 49.1 ms (42.2 to 55.8) | 50.6 ms (47.4 to 51.7) |
| the same, all others reach `wrap` | 18.8 ms (16.0 to 20.9) | 19.0 ms (18.6 to 21.8) |

A new name for a function with 1,000 callers takes 1.0 and 1.1 ms on `main`, and 1.1 and 1.2 ms with step 4, in two runs each. The limit is 10 ms.

### What the work decided

These are proposals of the assistant.

- **The names of arguments stay in the tree.** Section 8 says that a definition comes without names. But an error names a variable, and a variable is no thing. So a new name
  of an argument makes the compiler check its own function again, as row 10 of the table of the compiler says. Nothing compiles.
- **`kind(thing)` is no question of its own.** The questions for the layout of a struct, for the methods of a function and for the tree of a constant already get a thing. An
  error needs only to know if the thing exists.

### For the next steps

- **The declaration of a pure C function is still a name.** After `giulia rename main LIBC C`, the constant `LIBC_abs_is_pure` says nothing about `C`. The C function
  compiles again, and the tests that call it run each time. This is the one place where a new name does work. Plan E of the port adds
  a declaration for [a test that needs the outside](../pending/a-program-has-tasks-files-and-processes.md#a-test-that-needs-the-outside). It is a call in the code, and it needs no name. The
  owner can decide about both forms together.
- **A new text with a field is checked two times:** once to find the things that its fields mean, and once with their numbers. In the first text of the example, these are 4 of 7
  functions. The measures of step 3 have this cost already.

## 18. The design of step 5

All choices here are proposals of the assistant.

**One merge, in the language of the compiler.** `compiler/Merge.gl` gets the versions of the parts of each thing that differs, and changes the things of the
target. It replaces the merge in `src/Merge.jl`. The server still finds the last common programs, because they are rows of the store.

**An edit of an older program is a merge too.** The program of `--from` is the one base. The edit of this program is the source, and the newest program of the
branch is the target:

```
program 12 ── the request ──> program 12 with the edit        (no row in the store)
    │                                  │
    └── the edits of others ──> program 14 ── merge ──> program 15, made from 14
```

**A request takes effect completely, or not at all.** This is the rule of the owner for the agentic cycle. So the merge of one request is stricter than
`giulia merge`:

| What the request and another agent did | `giulia merge` | an edit of an older program |
|---|---|---|
| both moved the thing | the place of the target | refused |
| both changed the comment of a group | the comment of the target | refused |
| one changed the name or the place, the other one deleted the thing | it stays deleted | refused |
| one deleted a function or a group, the other one put something into it | it stays | refused |

**Both versions of a conflict have the names of the merged program.** Then an agent can change one of them and send it. Today each version has the names of its own
branch. An agent that sends the version of the target back as its decision can get an error, because the source gave a thing another name (a script showed this).

**A name that gets its thing by itself is no change of a side.** The model of step 1 had 210 conflicts of this kind in its random merges. When both sides did nothing else to a
definition, the merged one has the things of both. It is a conflict only when they gave one use two different things.

**An open name looks for its thing after a merge too.** Today, agent A writes `help`, agent B writes a caller of `help`, and after the merge the caller has the error "there
is no function or struct help" (a script showed this).

**The keys already keep the longest common part** of two lists of places. A thing that no side moved has the same key in all programs, so these things keep their order, and
a moved thing changes only its own key. So the merge needs no comparison of two lists.

**The answer lists the names that more than one thing has** since the edit, with their numbers.

**The program of `--from` must be in the history of the branch.** Otherwise the edit is refused, also when `giulia collect` deleted the program.

## 19. What step 5 gave

Step 5 ran on 2026-12-17. The merge is written in the language of the compiler, in `compiler/Merge.gl`. It serves `giulia merge` and each edit of an older program. `src/Merge.jl` only
finds the last common programs and the parts that differ.

### The result

Each row of section 6 has a test in [MergeTest.jl](../../test/MergeTest.jl), and both merges of section 7 give the column "bound".

**Edits from older programs.** 100 rounds of random work, 1,000 steps each, in three branches of one program. The comparison has a second description of the rules, written in Julia, which says for
each part which version must hold and where a conflict is.

| What | Number | Faults |
|---|---|---|
| edits from an older program that took effect: each use means what it meant in the program of its text | 13,871 | 0 |
| edits from an older program that another agent made impossible: nothing changed | 2,500 | 0 |
| merges of two branches: each part has the version that the rules say | 14,927 | 0 |
| conflicts in these merges, at the places that the rules say | 4,859 | 0 |

"Done when" asked for 1,000 texts. The other comparisons have no difference too: 40 rounds of `proof` with 4,000 edits, of which 511 came from an older program, and `binder`, `questions`, `agents`,
`collect` and `programs`.

**Two faults of the old merge went away.** A script showed both in the merge of step 3:

- After a merge, a name stayed without a thing although one branch had just brought this thing.
- The two texts of a conflict had the names of their own branches. An agent that sent the version of the target back could get an error.

**The tests find 121 of 133 random faults** in `Merge.gl`. I read the other 12. Two showed a missing test, which is there now. Nine change no answer. One changes the answer
in a rare case: a request deletes a function, and another agent changed one method of it and added another one.

**The speed did not change in a way that I can see.** Step 4 and step 5 ran five times in turn, with 10,000 functions, on a machine with other work. The table has the median of the five
runs, and the shortest and the longest one in parentheses:

| | Step 4 | Step 5 | Limit |
|---|---|---|---|
| from a new body to its results, `advance` reaches all | 36.6 ms (35.7 to 39.2) | 36.8 ms (36.3 to 40.0) | 100 ms |
| the same, all others reach `wrap` | 15.7 ms (15.2 to 16.1) | 15.6 ms (15.1 to 16.8) | 100 ms |
| from a failed test to its report, `advance` reaches all | 52.1 ms (50.8 to 54.2) | 54.8 ms (45.6 to 58.5) | 100 ms |
| a new name for a function with 1,000 callers | 1.2 ms (1.2 to 1.2) | 1.3 ms (1.1 to 1.6) | 10 ms |
| from an edit of an older program to its results, one edit by others | refused | 34.5 ms (31.6 to 40.6) | 100 ms |
| the same, 20 edits by others | refused | 32.9 ms (29.5 to 33.8) | 100 ms |

### What the work decided

These are proposals of the assistant, beside those of section 18.

- **The answer to a conflict names the program of the branch,** so the agent can send its decision with `--from` and this number. It does not have to read the program again.
- **The things that a decision removes go away last.** Until then, each name in the text of the decision means what it meant when the agent read the conflict.
- **A text that defines a thing which the same command removes is refused.**
- **A number of a deleted thing is valid in a text** while the thing has a name. So a text can bring back a field that only the other side still has.

### For the next steps

- **A decision about a merge names no program.** `giulia merge` gives the conflicts. When another agent changes one of the two branches before the decision comes, the decision is about
  another program than the agent read. The answer names the program of the second branch already, and it must name the one of the first branch too. The command needs a place for
  both numbers, and the owner decides its form.
- **A field that two branches add with the same name** is two fields, so the content of the struct is a conflict. For a group, the number comes from its name, and there is no conflict.
- **A merge can be refused with "the function has another method h(a) already".** A new name in one branch then gives two methods of the other branch the same types. This
  came 4 times in 14,927 merges. An agent must change one branch first. The same rule holds for a new name without a merge.
- **An open name with two possible things** has the error "there is no function …". It must say that there are two.

## 20. The design of step 6

The small numbers are the decision of the owner. All other choices here are proposals of the assistant.

### The small numbers

```
in the store          ~k3f9a2m7qd         never changes, random
in each program       412                 a part of the thing, like its name
what an agent reads   wrap                and wrap₄₁₂ where the name is not clear
what git has          wrap₄₁₂             at each definition
```

- **The number is the fourth part of a thing,** with versions of its own. A content still holds long numbers, so a new small number compiles nothing.
- **One counter for each store.** The server gives each new thing the next number. So in one store no two things get the same number, and the number of a thing never changes. Step 7 found one
  exception, the group ([section 22](#22-what-step-7-gave)).
- **A field takes its number from this counter too,** and not from its struct. A use shows the number of a field exactly when the object has another type by now. Then `x.speed₂` can
  not say whose second field it means, but `x.speed₁₄` can.
- **A method has no number.** It is `wrap₄₁₂(Int)`.
- **Two machines can give one number to two things.** They work on the same git repository, and both take 413. This shows only when `giulia merge` brings them together. The thing of
  the target keeps its number, and the other one gets a new one. This is the one case in which a number changes.
- **`var"wrap~k3f9a2m7qd"` goes away** in all answers and in all texts of an agent.

### The files

| File | What it has |
|---|---|
| `motion.gl`, one for each group | the definitions, in the order of their places |
| `numbers` | the long number of each small number, of each method, and of each group with the name of its file |
| `hash` | one line: the SHA-256 of the list that `sha256sum` gives for all other files, in the order of their names |

```
12 h5n2r9v3bk
13 c6j3u8e5hf
412 k3f9a2m7qd
412(Int) p8w4c6t1xz
50 a7w3k9p2ds motion.gl
```

- **A function has a line of its own,** `function wrap₄₁₂ end`, only when it has a comment or no method, or when it does not stand directly before its first method. Otherwise the load puts it there.
- **Two groups with one name** have their numbers in the names of their files, as in `motion₅₀.gl`.
- **The keys of the places are not in the files.** The load keeps the key of each thing that did not move, for the longest list of such things, and makes new ones for the others.

### `giulia save <branch> <folder>`

- It prints only the definitions whose text can be another one. The compiler keeps each text with what it was made from: the content and the shown names.
- It writes only files with other bytes, and deletes the files of groups that went away.
- **It must not destroy the work of a person.** When the folder has files that end in `.gl` and that `save` did not write, or that a person changed after `save`, the command is refused and names them.
  After a merge of git that stopped, `hash` has the marks of the conflict. Then `save` writes over the files, because git has both versions.

### `giulia load <folder> <branch> [<commit>]`

- Without a commit it takes the one that the folder has now. During a merge of git, the agent loads the other side with `MERGE_HEAD`.
- A new branch gets the program of the commit. A branch that exists gets it when its own program is empty, or when the commit was made from it. When the branch has the commit already, nothing
  changes. Otherwise the command is refused: the agent loads the commit into another branch, and uses `giulia merge`. So there is one way to merge.
- **The store knows the program of a commit** by the name of the commit. A commit that it did not load can still be a program that it saved: the one with the same hash that was made from the
  programs of the parents.
- **`giulia collect` keeps each program that `save` wrote or `load` read,** because a later commit can start from it.
- **One commit after the other.** The load gives the program of the first parent the files that changed. Then it prints the whole program again and compares it with all files of the commit. A file that
  is not equal is read too. So a name in a file that did not change can not keep a wrong thing.
- A commit that can not be read stops the load, and nothing changes in the store.

## 21. What step 6 gave

**Status (2026-12-17):** done.

### Part A: the small numbers

- **The store has the form 5.** The number is the part 4 of a thing. The counter is in the memory of the server, and it starts at the largest number that the store has.
- **A use needs the right name.** `warp₄₁₂` is an error when 412 is `wrap`, so a wrong number never gives another thing without a message. In a definition, another name before the
  number is a new name.
- **`var"…"` is an error in a text of an agent.** The form stays for the contents in the store, where only the long number stands in it.
- **A new number of a merge is larger than all numbers of the source.** So only the thing with the clash changes its number.

The random edits now give a definition the number of any thing, and they name methods. This found four faults that `main` has too:

| Fault | Now |
|---|---|
| A text could turn a deleted field, which something still used, into a function or a constant. | It is refused: "speed₁₄ is a field". |
| A text gave a deleted constant back, and the edit was then refused. The compiler kept the constant as if it lived. | The refused edit leaves nothing. |
| A thing was a struct in one branch and a function in another one. When the server went from one branch to the other, the function lost its methods. | It keeps them. |
| In a merge with two common programs, a method got other types on one side. The merge then lost it without a message. | It is a conflict. |

Checks: 67,372 in 26 files. Random comparisons without a difference: 120 rounds of merges (17,968 merges, 16,363 requests), 40 rounds of the binder with 29,077 edits, 20 rounds of the proof with
2,000 edits, and the comparisons `questions`, `agents`, `collect` and `programs`.

### Part B: `giulia save`

- **The line `function wrap₄₁₂ end`** goes by the order of all files, and not of one group. The first method of a function can stand in another group than the function.
- **A save that ends in the middle** leaves a text in `hash` that says so. The next save writes over these files.
- **The program of a save stays in the store,** in the table `saves`.
- **The client makes the folder a whole path,** because the server has another working folder.

Measures in the process of the server, without the client, in a program with 10,002 functions. One edit of one function comes before each save, and each save writes two files.

| What | With 100 groups | With one group |
|---|---|---|
| A save after one edit, the median (the limit is 50 ms) | 27 ms | 35 ms |
| The same, the longest of the saves | 31 ms | 48 ms |
| The first save | 0.33 s | 0.15 s |

All files have 2.27 MB. The file `numbers` has 371 kB of it (16 %), and the digits below the line have 117 kB (5 %).

Checks: 67,407 in 27 files. Random comparisons without a difference: 20 rounds of the binder with 14,753 edits, which compare the files of the kept compiler with those of a new one, and 20 rounds
of `collect`.

### Part C: `giulia load`

Four choices of section 20 changed. All are proposals of the assistant.

| Section 20 | Now |
|---|---|
| A commit that can not be read stops the load, and nothing changes in the store. | Each commit is one change of the store, and the branch moves at the end. A load that stops leaves the branch as it was, and the next load goes on from there. |
| The same rule for each commit. | A bad commit in the middle of the history is passed over, and the answer names it under `skipped`. A bad commit at the end refuses the load. Otherwise one bad commit would close the history for all later ones. |
| The load reads each file that changed. | It reads only the definitions with another text in these files. The comparison of all files at the end is the same. |
| A branch gets the program when the commit was made from its own. | It also gets it when a program with the same files as its own is before the commit. This occurs when an edit was made and taken back before the save. |

**A merge without a common program** starts from the empty program. Two repositories that begin apart can so come together, and each thing that both have in another form is a conflict.

**A thing that only gets another small number** after a merge is "renumbered" in the answer, with the old and the new number. This is a new word in the answers, and a proposal of the assistant.

The random comparisons and their tests found five faults in the first form of the load:

- A field that was deleted kept its old name when its struct stood in a later file.
- A load was refused after an edit that was made and taken back. The fourth row of the table comes from it.
- A load was refused when a method kept its text but not its types, and a new method got the old types. Now a load refuses a commit only after it has read all files completely.
- `giulia merge` failed when a group got only another small number.
- After a merge of git, each thing of the second parent got a new key for its place. So the next `giulia merge` said that it moved, and it could give a conflict that nobody made. Now the load
  takes the keys from all programs that the commit was made from.

Checks: 67,462 in 28 files. Random comparisons without a difference, with the last form of the code: 1,000 rounds of `loads` (224,682 loads of random programs into other ones), and 100 rounds of
`exchange` (12,201 edits, 2,434 exchanges, 891 stops of git). Random faults in `Load.gl`: the checks found 84 of 104 faults. The other 20 change no result, because the load then takes its slower way, or
the comparison at the end corrects it.

### Part D: the exchange and the measures

**The exchange** is the comparison `exchange`. Two servers edit one program in two copies of a git repository, and a third one loads all commits at the end. Each round has 60 steps with about 120 edits, 24
exchanges and 9 stops of git. After each exchange, both servers have equal programs. [LoadTest.jl](../../test/LoadTest.jl) has the merge of section 7 and the files that a person changed.

**The measures** are in `run-measures.jl` now, with real servers and the real command. The program has 10,000 functions in one file.

| | Measure | Limit | Result |
|---|---|---|---|
| 8 | `save` after one edit, the median | 50 ms | 28 ms |
| 9 | `load` into an empty store | 5 s | 1.9 s |
| | `load` of one more commit, the median | | 87 ms |
| | each commit when one `load` reads 100 | | 52 ms |

The other seven measures keep their limits too. From an edit to its results takes 13 to 37 ms.

In the process of the server, the same program with a comment at each function gives:

| What | With 100 groups | With one group |
|---|---|---|
| A load into an empty store | 2.1 s | 2.0 s |
| A load of a commit that the same store saved | 15 ms | 12 ms |
| A load of one more commit with one edit, the median | 74 ms | 96 ms |
| Each commit of a long history | 36 ms (1,000 commits) | 75 ms (100 commits) |
| What the store grows for each commit | 0.7 kB | 0.7 kB |

## 22. What step 7 gave

### The proof

The comparison `proof` now does all edits of section 10 in one sequence, in three branches of one server: new texts, renames, moves, deletes, merges, and texts from older programs. It checks all four
things after each edit, where step 4 compares with stock Julia the program with the number in each name.

| Check | Number | Differences |
|---|---|---|
| edits of the proof | 27,100 | 0 |
| outcomes of tests, each one in the server, in an empty store and in stock Julia | 733,474 | 0 |
| loads of random programs into other ones (`loads`) | 224,682 | 0 |
| edits of two servers that share a program through git (`exchange`) | 12,201 | 0 |

**Do the tests find a fault?** 113 random faults went into the files of the binder, the merge, `save` and `load`. The tests found 89 of them. I read the other 24:

- Three showed a missing test, which is there now: a thing that gets back a name it had before, a function that comes back in a merge and needs its deleted group, and a use such as `wrap₀`.
- Two are found by the long random comparisons `loads` and `merges`.
- One has an effect only in a text with more than 45,000 definitions. No test has such a text.
- The other 18 give the same answers: they make the work slower, change a random number, or are in code that no text of an agent reaches.

**One rule of section 20 was not exact.** Two branches can make the same group, such as `other.gl`, because its long number comes from its name. Each branch gives it a small number of its own, and a merge
takes one of them. So the small number of a group can change in one store. An agent sees this number only when two groups have one name. The answer of a merge does not say "renumbered" for a group.

### The measures

All limits of section 10 hold, in a program with 10,000 functions.

| | Measure | Limit | Result |
|---|---|---|---|
| 1 | from a new body to its test results, the median of 100 | 100 ms | 13 to 37 ms |
| 2 | a rename of a function with 1,000 callers | 10 ms | 1.0 ms, and nothing compiles |
| 3 | `save` after one edit | 50 ms | 28 ms, and two files are written |
| 4 | `load` into an empty store | 5 s | 1.9 s |
| 5 | the size of the store, against the store before step 3 | a report | 11.9 MB, against 6.4 MB |
| 6 | the share of the numbers in the saved text | a report | 16 % in the file `numbers`, and 5 % in the texts |

**The store is larger** because each part of a thing is a row of its own: a name, a place, a content and a number. A function with one method has six such rows. After the first text, the growth is the
same as before: 2 kB for each edit of one function. The code has 0.65 MB in both.
