# The commands

> **Kind:** reference · **For:** user, developer · **Status:** current · **Stands on:** [concepts.md](../design/concepts.md), [agent-tools.md](../design/agent-tools.md)

You and your agents work with a program through the command `giulia` in the folder of its store. This document lists every command and describes the answers, the rules for editing, and the
options that several commands share.

For a short description of a single command, run `giulia help <command>`. It works without a server. `giulia help` lists all commands, and `giulia help --all` prints every page.

## The list

| Command | Description |
| --- | --- |
| **Read a program** | |
| `giulia list <branch> [<text>] [--in <group>...] [--reached-by <definition>...] [--all]` | List the groups, the definitions in some groups, or the definitions that contain a text. |
| `giulia show <branch> [<thing>...] [--numbers]` | Print the whole program, a group, or single definitions with their result types and callers. With `--numbers`, print the number of every definition and field. |
| `giulia show <branch> <definition> --version <number>` | Print an older version of a definition, with the names that everything has now ([details](#the-versions-of-a-definition)). |
| `giulia uses <branch> <thing>... [--in <group>...] [--reached-by <definition>...] [--all]` | List every definition that uses a thing, with the lines of the uses. |
| `giulia compare <branch> <branch> [<thing>...] [--in <group>...] [--reached-by <definition>...] [--names\|--counts] [--all]` | Show how the second branch differs from the first, in the whole program or in a part of it: with the lines that changed, with only the names, or with only the counts ([details](#a-comparison-of-two-branches)). |
| `giulia versions <branch> <definition> [--all]` | List the versions of a definition, with the versions that each one was made from ([details](#the-versions-of-a-definition)). |
| **Change a program** | |
| `giulia set <branch> --from <program> [<group>] [--all]` | Store the definitions from standard input in a branch. New definitions go to the end of their group. |
| `giulia set <branch> --from <program> [<group>] --whole [--numbers-of <name>] [--all]` | The same, but the input is the whole program or the whole group: definitions that are not in it are deleted. |
| `giulia rename <branch> --from <program> <thing> <name> [--all]` | Rename a definition, a field or a group. |
| `giulia move <branch> --from <program> <thing> <group> [<thing>] [--all]` | Move a thing to the end of a group, or behind another thing. |
| `giulia delete <branch> --from <program> <thing> [--all]` | Delete a thing. A function is deleted with all its methods. |
| `giulia bind <branch> --from <program> <thing> <thing> [--all]` | Make every use of the first thing mean the second one. A field can replace only a field, and a macro only a macro. |
| **Test and debug** | |
| `giulia test <branch> [--safety <level>] [--all]` | Print the result of every test, with what was compiled and run. |
| `giulia test <branch> --again [<test>...] [--safety <level>] [--all]` | Run all tests, or the given ones, even if they have a result, and list every outcome that changed ([details](#a-test-runs-again)). |
| `giulia test <branch> --again-outside [--safety <level>] [--all]` | Run only the tests again whose [result can be old](#the-results-that-can-be-old). |
| `giulia explain <branch> <test> [--safety <level>]` | Explain why a test does not pass, and show what it printed. |
| `giulia explain <branch> <method> --facts` | List the facts about a method, or about the computation of a constant, each with its cause: whether it only reads its arguments, whether it has effects outside the program, whether it always ends, whether it always gives the same result, and which exceptions it can throw. For a struct with a condition, also list the steps in methods that can break the condition. |
| `giulia profile <branch> <function> [--memory \| --live] [--time <seconds>] [--all] [--safety <level>]` | Show which methods and calls take the time of a test, or of another function without arguments; with `--memory`, which ones allocate the memory; with `--live`, which values stay alive and what holds them ([details](#the-profile-of-a-function)). |
| `giulia profile <instance> --live [--all]` | Show which values an instance holds, and through which variable. |
| `giulia run <branch> [<milliseconds>] [--safety <level>] [--search-threads <number>]` | Run the program until you stop the command. Print every state, everything that the program prints, and every edit that it picks up. |
| **Run code in an instance** | |
| `giulia start <branch> <name> [--no-backup] [--safety <level>] [--search-threads <number>]` | Start an instance: a process that runs the program of the branch and keeps variables between requests. |
| `giulia evaluate <name> <code> [--time <seconds>]` | Run code in an instance, or read the code from standard input if it is `-`. The answer has the value of the last expression under `value`, and what the code printed under `output`. The code is stopped after 10 seconds of processor time, or after the seconds given with `--time`, from 1 to 3600. |
| `giulia update <name> [--branch <branch>]` | Give an instance the newest program of its branch, or of another branch, to which it then belongs. |
| `giulia forget <name> <variable>...` | Delete variables from an instance. |
| `giulia copy-instance <name> <new name>` | Copy an instance with all its variables. The copy is itself an instance, and lives until `giulia stop`. |
| `giulia exchange-instances <name> <copy> [--before <code>] [--then <code>]` | Let an instance and a copy of it change places, so that the copy has the name from then on. The code of `--before` runs first, in the instance; the code of `--then` runs after that, in the copy. If something fails, no name changes, unless the instance has ended by then. A copy can also take the place of an instance that has ended. |
| `giulia stop <name>` | End an instance. |
| `giulia instances` | List the instances with their branch, program, memory and variables. For a copy, also show its origin and the memory that it does not share. |
| **Work with branches and git** | |
| `giulia branch <new branch> <branch>` | Create a branch from another one. |
| `giulia branches` | List the branches with their program, their settings, the known results of their tests, their newest commit, and the commits that are waiting. |
| `giulia merge <from> <into> [<thing>...] [-] [--all]` | Bring the changes of one branch into another. |
| `giulia merge <from> <into> [<thing>...] --only <definition>... [--with-used] [--replace] [-] [--all]` | Bring only the changes to the named definitions. With `--with-used`, also bring what they use, and the methods that they reach through functions that both branches have. With `--replace`, overwrite changes made in the other branch. |
| `giulia merge <from> <into> [<thing>...] --known [--with-used] [-] [--all]` | Bring only the changes to definitions that both branches have. |
| `giulia branch-settings <branch> [git=<repository>:<branch>:<folder>]` | Show the settings of a branch, or let a git branch follow it ([details](#a-git-branch-that-follows)). `git=` removes the setting. |
| `giulia branch-settings <branch> tests=no-worse\|all-pass` | Set what the tests must show before the branch accepts a change ([details](#a-branch-whose-tests-must-pass)). `tests=` removes the setting. |
| `giulia delete-branch <branch>` | Delete a branch and stop its instances. Refused if the branch is the only one, or if a program is running with it. |
| `giulia save <branch> <folder>` | Write the program as files into a folder of a git repository. For definitions that came from a small merge, also record the commit they came from. |
| `giulia load <folder> <branch> [<commit>]` | Give a branch the program of a commit (default `HEAD`). |
| **Build and maintain** | |
| `giulia build <branch> <function> <file> [--processor native\|x86-64] [--small] [--safety <level>] [--search-threads <number>]` | Write an executable that runs a function with the arguments of its command line. It is built for the processor of this machine, or with `--processor x86-64` for every x86-64 processor. With `--small`, it is smaller but has no names for a debugger. |
| `giulia explain-fault <file> < <output>` | Name the calls that were active when an executable stopped with an error ([details](#where-an-executable-stopped)). |
| `giulia collect` | Delete everything that no branch, no commit in git and no process needs. |
| `giulia write-seed <branch> <folder>` | Write the seed of a branch into a folder. |

The commands `set`, `rename`, `move`, `delete`, `bind`, `merge`, `load` and `evaluate` also take [`--message <text>`](#a-git-branch-that-follows).

A merge from the branch `giulia-parser` works in every store. It brings [the parser of Giulia](../package/parser/parser.md) as a function that a program can call:
`giulia merge giulia-parser main --only parse_code --with-used`. The functions `parse_written_code` and `convert_julia_code` come in the same way.
A merge from the branch `giulia-compiler` brings the whole compiler, so that a program can [run new code](../package/parser/run-code.md):
`giulia merge giulia-compiler main --only run_code parse_code --with-used`.

The server in Julia, which only the tests and comparisons use, gives the same answers but does not support a call of a macro, the branches `giulia-parser` and `giulia-compiler`, `explain --facts`, `explain-fault`, `profile`, `write-seed`, `build`, `branches`,
`branch-settings`, `test --again`, `test --again-outside`, `merge --only`, `merge --known`, the commands for instances, or the options `--safety` and `--message`.

## Names of things

A thing in a command is a name such as `wrap`, `'wrap(Int)'` or `State.speed`. If several things have the name, the answer lists them with their small numbers, such as `wrap₄₁₂`. Repeat the command
with one of these ([program.md](../package/compiler/program.md#things-names-and-places)).

If your program adds a method to a function of the language, the method has a name such as `'length(Stack)'` or `'==(Color, Color)'`. The name from its definition, `'Base.length(Stack)'`, works too. The
function itself belongs to the language, so `length` alone refers to the methods in your program: `giulia show main length` prints the method if there is only one, and lists them if there are several.

## The answers

Answers are JSON, except for the text of a whole program or group, and the help. If a command is not used correctly, the answer is its page of the help.

| Exit status | Meaning |
| --- | --- |
| 0 | Success. For an edit: the edit was stored, even if a test does not pass, unless the branch has the setting `tests`. For `test`: every test passed. |
| 1 | Something is wrong with the request or the program, or the setting `tests` of the branch refused the edit. |
| 100 | There is no answer, for example because no server has the store open. |

### The limit of an answer

The entries of an answer are limited to 10,000 characters in total, so that an agent can read all of it ([decision 133](../design/architecture-decisions.md#133-the-lists-of-an-answer-share-its-room)). To
get every entry, use `--all`. The field `left_out` tells you how many entries are missing:

- **For a query,** which has only one kind of entry, `left_out` is a number: `"left_out": 418`. `compare` switches to a shorter [form](#a-comparison-of-two-branches) before it leaves anything out.
- **For an edit, a merge or `test`,** including `--only` and `--again`, which have several lists, `left_out` has a number for each incomplete list: `"left_out": {"problems": 57}`.

In the answer to an edit that can run tests, one half of the space is for the changes, errors, warnings, equal names, open uses and texts, and the other half is for the test results. For a merge with
`--only` or `--known`, lists such as `missing` share the first half as well. A list that needs less than an equal share of its half is complete; the others share what is left. In an incomplete list,
long lists of names are replaced by numbers:

| Instead of | The answer has | In |
| --- | --- | --- |
| `callers` | `caller_count` | a change to a function or a computed constant whose result type changed |
| `used`, `calls`, `tasks` | `used_count`, `call_count`, `task_count` | a problem of a test |
| `compiled`, `ran` | `compiled_count`, `ran_count` | the answer of `test` |

The limit also applies to edits made by code in an instance. `evaluate` has no `--all`; use `test --all` and `compare --all` to see the rest. There is no limit for text that an agent sends back, which is
the output of `show` and the `conflicts` of a merge, nor for the errors of `load`.

## The queries

`uses`, `list`, `compare` and `show` change nothing. Agents use them instead of searching in files. Lines are quoted exactly as `show` prints them, and a call that spans several lines is quoted as a whole:

```
giulia uses main State.speed --in motion.gl
{"program": 2, "uses": [{"thing": "State.speed", "definitions": [{"slot": "advance(State)", "lines": ["return State(wrap(state.position + state.speed), state.speed)"]}, …]}]}
giulia list main
{"program": 2, "groups": [{"group": "motion.gl", "definitions": 8, "comment": "A point that moves."}]}
giulia list main --in motion.gl
{"program": 2, "definitions": [{"slot": "State", "kind": "struct"}, {"slot": "make_state()", "result": "State"}, {"slot": "wrap(Int)", "result": "Int", "comment": "The point stays on the screen."}, …]}
giulia list main screen
{"program": 2, "definitions": [{"slot": "wrap(Int)", "lines": ["# The point stays on the screen."]}]}
giulia compare main agent-a
{"old_program": 2, "program": 3, "changes": [{"slot": "wrap(Int)", "change": "changed", "version": {"old": 1, "new": 2}, "function_version": {"old": 1, "new": 2},
 "lines": [{"line": 3, "old": ["    if position < 100"], "new": ["    if position < 640"]}]}]}
```

The queries are functions of the compiler, in [Query.gl](../../compiler/Query.gl). They read the things of the program and their uses, so they never have to search text to find a name.

### `list`

With a text, `list` searches the definitions, their comments, and the comments of the groups. The text must be part of a single line. Put `--in` last, because everything after it is the name of a group.

### `uses`

- **Functions and methods.** The name of a function stands for all its methods. `wrap(Int)` stands for one method, and then only calls to this method count. A call with an error counts for every
  method, because the checker cannot tell which one is meant. A call in code that never runs calls no method, so only the name of the function finds it. If a function has only one method, both names
  mean the same.
- **Structs and abstract types.** A method of a type, such as `Row(String)`, counts only the calls that select it. The name `Row` as a type, and calls to the default constructor, are uses of the type.
- **Special forms.** The name of a function in `hasmethod` is a use of the function, not of one of its methods. `invoke` is a use of the method that its types select, just like a call.
- **Several things with one name.** The answer has an entry for each of them. The definitions where the name does not refer to anything yet are listed under `unbound`.
- **Fields.** The answer also has the list `open_uses`: the definitions where [the field is only found while the program runs](../package/compiler/language.md#a-field-of-a-value-of-an-open-type) and the
  object can have this type.

  ```
  giulia uses main Label.size
  {"program": 2, "uses": [{"thing": "Label.size", "definitions": [{"slot": "get_label_size(Label)", "lines": ["return label.size"]}]}], "open_uses": [{"field": "Label.size", "definitions": [{"slot": "get_size(Item)", "lines": ["return item.size"]}]}]}
  ```

  - This includes `getfield(item, :size)`, `setfield!`, `hasfield`, `fieldtype` and `isdefined` with a symbol. It also includes structs whose
    [own `getproperty`](../package/compiler/language.md#the-own-properties-of-a-struct) passes the name on to such an object: with `return getproperty(getfield(barrier, :inner), name)`, `barrier.size`
    can mean `Label.size`.
  - Giulia follows a name through functions that receive it as an argument. It does not follow a name that a method stores in another variable, a keyword, a text or a struct, or passes to a function
    that is a value.
  - A method with type parameters counts for the types that its calls give it. If it is never called, the limit of the type parameter counts.
  - `unbound` lists uses on an object that the compiler knows nothing about, because it has an error or its code never runs.
  - For an abstract type, `Item.size` means the field of every struct below it. After a `rename`, the old name of a field still finds the places that have it.

### `compare`

For each thing, `compare` reports one of the following:

| Change | Meaning |
| --- | --- |
| `added`, `removed` | The thing exists in only one branch. The answer has its whole text. A removed thing has the name from the first branch. |
| `changed` | The text differs. The answer has the lines; `line` is the line number in the first branch. |
| `bound` | The text is the same, but a name in it means another thing. |
| `renamed`, `moved`, `renumbered` | Only the name, the place or the small number differs. |

Definitions that merely use a renamed thing are not listed. A function is listed only if its methods do not already show the same change, or if its comment changed. A struct has a text of its own, so it is
listed even if its methods changed in the same way.

### `show`

`show` has no limit, because its output is meant to be changed and sent back. See [the edits by text](#the-edits-by-text) for its form.

For a single definition, the answer has the fields `errors` and `blocked_by`. `errors` lists the errors of the definition itself. If it has none but cannot run because of an error elsewhere, `blocked_by`
lists every definition with such an error, sorted by name. Otherwise the list is empty.

```
$ giulia show main draw_all
{"program": 4, "slot": "draw_all(Shape)", "group": "main.gl", "text": "…", "result": null, "callers": [], "errors": [], "blocked_by": ["draw(Ball)", "draw(Box)"]}
```

### The versions of a definition

A method, a function, a struct, an abstract type, a constant and the call of a macro have versions: 1, 2, 3 and so on. An edit gives a definition a new version when it changes what the definition says:

| The version of | changes with |
| --- | --- |
| a method, a constant, the call of a macro | its text |
| a function | the comment on its own line, and its methods: a new one, a deleted one, or a new version of one |
| a struct, an abstract type | its text, the names of its fields, and its own methods |

A new name, another place and another group make no new version, and neither does a change in a function that the definition calls. What the call of a macro defines gets a new version with the call.
A group has no version, and neither has a function of the language, such as `length`; your own methods of it do.

The answers of `compare`, `merge` and the edits have the versions in their `changes`:

| Field | Meaning |
| --- | --- |
| `version` | The version of an added definition, or the `old` and the `new` version of a changed one. |
| `function_version` | In the entry of a method, the versions of its function. |
| `type_version` | In the entry of a renamed field, the versions of its struct. |

`versions` lists where the version of a branch comes from. `made_from` names the versions before it: one after an edit, two after a merge of two changes, and none for the first version. `program` is the
first program with the version:

```
giulia versions main wrap
{"program": 7, "thing": "wrap", "versions": [{"version": 6, "made_from": [5, 4], "program": 7}, {"version": 5, "made_from": [3], "program": 6}, …]}
giulia show main wrap --version 4
{"program": 7, "slot": "wrap", "version": 4, "text": "function wrap(position::Int)\n    return position % 100\nend"}
```

- **One number never means two texts.** Two branches that change the same definition get different numbers, so a larger number is not always the newer one. `made_from` says which version came after which.
- **A merge keeps the version of the source** if only the source changed the definition. If both branches changed it, your decision makes a new version, unless it is the text of the source.
- **`show --version`** also finds the versions of other branches. The text of a function has all methods of that version. Everything has the name that it has in the branch now, but the version of a struct
  has the names that its fields had. The command is refused when the version does not fit into the program any more.
- **To bring a version back,** send its text to `giulia set`. This makes a new version. Methods that the function got later stay until you delete them.
- **A definition that you delete and write again is a new one,** so it starts with version 1.
- **`collect` deletes old versions** together with their programs, and `versions` then lists only the others. The numbers go on after the largest one.
- **The numbers belong to one store.** After `save` and `load`, the other store counts for itself.

The server in Julia, which serves only the tests of Giulia, has no versions.

## An edit names the program that it was made from

`set`, `rename`, `move`, `delete` and `bind` need the option `--from`, which takes the number of the program that you read. If the branch has a newer program by now, the server applies the edit to the older
program and merges the result into the newer one ([program.md](../package/compiler/program.md#a-merge-and-an-edit-of-an-older-program)). The older program must be in the history of the branch.

**A text keeps the number of the answer that gave it:**

- `show` gives the number in its first line, or in the field `program`.
- After an edit, the number `program` in its answer takes the place of the one that you sent, for everything that you read with that number.
- A conflict gives the number of the program that has the text `into`.
- `list`, `uses`, `test`, `merge` and `evaluate` give the number of the program that the branch has at that moment. It does not fit text that you read before: the edit would overwrite what someone else changed since then, and nobody would see a conflict.

If someone else changed the branch after you read it, the answer of the edit has the field `merged`:

```
{"program": 7, "merged": {"program": 8, "with": 6}, "changes": [{"slot": "advance(State)", "change": "changed", …}], "errors": [], …}
```

- `program` is the program that you read, with your edit and without the changes of the others. Use its number for your next edit. If that edit changes a definition that someone else changed too, you get a conflict.
- `merged` names the program that the branch has now, which contains all changes, and the program that the branch had before your edit. The errors and the tests in the answer are those of the branch.
- If the branch had the same change already, no new program is stored. `program` is then the number that you sent. The same happens if a `giulia collect` ends while the edit is made.
- `giulia collect` deletes a program such as 7. An edit from it is then refused, and you have to read the program again.

If someone else changed the same part of a definition in the meantime, the edit is refused, nothing changes, and the answer shows both versions:

```
{"program": 14, "conflicts": [{"slot": "wrap(Int)", "part": "content", "from": "function wrap…", "into": "function wrap…"}]}
```

- `from` is what you sent, and `into` is what program 14 contains. Both use the names of program 14, so you can edit either of them and send it with `--from 14`. A definition that was deleted is `null`.
- `part` is the part that both sides changed: `name`, `place`, `content`, `requires`, `provides`, `declares`, `keeps`, or `struct`. `struct` means that one field is in two different structs; the texts are
  then those of the structs.
- A new name in one branch can give two methods of the other branch the same argument types. Then two conflicts have the same `slot`, and the answer has a `note` that says so. Write the slot in the `merge` command once for each
  method to delete: `giulia merge agent-a main 'take(D)' 'take(D)'` deletes both, and `giulia merge agent-a main 'take(D)' -` with a text for `take(D)` keeps the text and deletes the other method.
- If an edit would give several things the same name, the answer lists them under `same_names`. This includes two fields of one struct, such as `["Point.top₁₂", "Point.top₁₃"]`.

### A part of the program

`uses`, `list` and `compare` take a part of the program. With both options, the part has what is in both:

- **`--in <group>...`** takes the definitions of some groups.
- **`--reached-by <definition>...`** takes the definitions that a run of these definitions can need: they, what they use, what this uses, and so on. This holds for functions, structs, fields and constants. Only the server
  in the language has this option.

```
giulia list main --reached-by advance
{"program": 2, "definitions": [{"slot": "State", "kind": "struct"}, {"slot": "wrap(Int)", "result": "Int", "comment": "The point stays on the screen."}, {"slot": "advance(State)", "result": "State"}]}
```

No definition that a run can need is missing, but for one: **the text that an exception prints when it ends the program.** No call names the own `showerror` of an exception that the code throws, so neither `--reached-by` nor
`giulia merge … --with-used` finds it. A program without this method prints the exception as a value. To bring it, name it too: `--only read_size 'showerror(IO, SizeError)' --with-used`.

The part can have more than one run uses:

- A call whose method only the run selects reaches each method that it can select.
- A function that is a value, as `measure` in `map(measure, items)`, comes with all its methods, because the code that gets the value can call each one.
- A struct and an abstract type come with their methods, also those of the call of a value, such as `(limit::AtLeast)(value::Int)`.
- A function that asks for `subtypes(T)` reaches the types below `T`.
- The name of a function without a call, as `measure` in `hasmethod(measure, Tuple{T})`, reaches all its methods, because the answer can be another one when a method is not there.
- A definition with an error, or one that calls such a definition, reaches all methods of each function that its text names. It also reaches each definition that can be the reason of the error although no text names it: each own
  method of a function of the language, because `value[2]` does not name `getindex`; each struct with a field that the part reads from a value of an open type; and each scoped value.

The name of a function means all its methods, and a field means its struct. A name in a comment is no use.

### A comparison of two branches

`compare` says for each thing one of these changes: `added` and `removed`, with the whole text; `changed`, with the lines; `bound`, when the text is equal and a name in it means another thing;
`renamed`, `moved` and `renumbered`. `line` is the line in the first branch. The definitions that only use a renamed thing are not in the answer. A removed
thing has the name of the first branch. The line of a function is in the answer only when its methods do not say the same change, or when its comment changed. A struct
has a text of its own, so it is in the answer also when its methods changed in the same way.

**The answer has one of three forms** ([decision 225](../design/architecture-decisions.md#225-a-comparison-of-two-branches-is-complete-in-the-form-that-fits)). Without an option, it is the first one that fits into
[the limit](#the-limit-of-an-answer) completely:

| Form | The answer has | Named by |
| --- | --- | --- |
| the lines | `changes`: an entry for each change, with its lines | |
| the names | `groups`: for each group the names of the changed things under `added`, `removed`, `changed`, `bound`, `renamed`, `moved` and `renumbered` | `--names` |
| the counts | `groups` with the same fields, and a number in place of each list | `--counts` |

```
giulia compare main agent-a --names
{"old_program": 2, "program": 3, "groups": [{"group": "motion.gl", "added": ["test_wrap()"], "changed": ["wrap(Int)"]}]}
giulia compare main agent-a --counts
{"old_program": 2, "program": 3, "groups": [{"group": "motion.gl", "added": 1, "changed": 1}]}
```

A thing is in its group of the second branch, and a removed one in its group of the first branch. A form that a command names stays, also when it does not fit. Then `left_out` says how many names or groups are missing.
`--all` takes the limit away: alone, it gives all lines, and with `--names` all names.

**A command can ask for a part of the changes.** The answer has a change when one of the two branches has the thing in the part:

| The agent knows | Command |
| --- | --- |
| the names | `giulia compare main agent-a wrap State.speed` |
| the group | `giulia compare main agent-a --in motion.gl` |
| the function that gives another result | `giulia compare main agent-a --reached-by advance` |

So an agent that gets only names or counts asks again for the lines of the part that it needs. A moved thing is in both of its groups, and a renamed one has both of its names. The server in Julia gives only the lines, for all things.

## The edits by text

`set`, `delete`, `bind` and `merge` store the program and then run the tests that the edit affects, so you do not need another request for the results:

```
giulia set main --from 2 < new-text      # a `wrap` with another limit
{"program": 3, "changes": [{"slot": "wrap(Int)", "change": "changed", "version": {"old": 1, "new": 2}, "function_version": {"old": 1, "new": 2},
 "result": {"old": "Int", "new": "Int"}}], "errors": [], "blocked_count": 0,
 "tests": {"passed": 3, "problems": [{"test": "test_advance()", "outcome": "failed", "signal": 0, "used": ["advance(State)", "test_advance()", "wrap(Int)"]}],
 "blocked": [], "compiled_count": 3, "ran_count": 3}}
```

- **Exit status.** It is 0 if the edit was stored, even if a test does not pass. If you interrupt the command while a test is running, the edit stays.
- **`changes`** is sorted by slot. If two changes have the same slot, such as a method that was deleted and written again, they are sorted by the long numbers of their things, so every server gives the same
  answer.
- **`version`** and **`function_version`** say which [versions](#the-versions-of-a-definition) the edit made.
- **`result`** has the result type of a function before and after the edit, or `null` where there is none. A constant with a computed value, such as `const WHITE = make_color(255, 255, 255)`, has it too;
  one with a written value, such as `const LIMIT = 640`, does not. If the type changed, `callers` lists the definitions that use the function or the constant.
- **`errors`** has every error in the program, and `blocked_count` is the number of other functions that cannot run because of them. `load` reports both as well. The list also has an error in a method that
  no call names, if a call can select the method while the program runs: for example, a method that the program stores as a function in a field of type `Any`.
- **A message that lists names** lists them alphabetically. A long list stops after ten names and ends with the number of names left out, such as `and 24 others`.
- **`compiled_count` and `ran_count`** are only numbers, because agents seldom need the names. `giulia test` prints them.
- **`move`** runs no tests, because it changes no code.
- **`rename`** runs tests only if [a field is found while the program runs](../package/compiler/language.md#a-field-of-a-value-of-an-open-type), by the old or new name or by a name that is a value. A new name
  can also turn a function into a test, such as `test_wrap` instead of `check_wrap`, or change a text that a test compares, such as `string(Label(1)) == "Label(1)"`. `giulia test` runs these tests.

### The form of a text

`show` prints a whole program as one text. The first line is `# program 3, groups: …`, with the number for `--from`; `set` ignores this line. Each group starts with a line of its own, followed directly by the
comment of the group:

```julia
# group model/motion.gl
# A point that moves.

const LIMIT = 640

struct State
    position::Int
end

# group screen.gl

function draw(state::State)
    return state.position
end
```

You can change this text and send it back. What `set` does with it depends on `--whole`:

| | `set` | `set --whole` |
| --- | --- | --- |
| a definition that is not in the text | stays | is deleted |
| a new definition | goes to the end of the group named above it | goes where it is in the text |
| an existing definition | keeps its place | moves to where it is in the text |
| the comment of a group | changes if the text has one | becomes the one in the text, or none |
| a name with a new kind, such as a constant that becomes a function | is refused | replaces the old thing |

- **The line of a group** consists of `# group `, the name of the group, and optional spaces. Windows line endings are accepted. If the first line has something that is not the name of a group, such as
  `# group motion`, or starts with a space, it is refused unless a definition follows directly below it; in that case, it is part of the comment of the definition.
- **With `<group>` in the command,** the text covers only this group and has no group lines, like the output of `show main motion.gl`. With `--whole`, the other groups do not change, and a function stays if
  one of them has a method of it. If the text leaves out a struct that still has methods elsewhere, the struct becomes the function of these methods, and the answer lists it as `changed`.
- **A whole text is refused** if it is empty, or if it is a whole program without a group line, so an accidentally lost text cannot delete your program. A group line with nothing below it empties the group.
- **Numbers.** `show --numbers` prints the text in the form that the files in git have. A definition with a number can be renamed in the text and is still the same thing, with the same uses. Without the number, it
  is a new thing, and the old one is deleted.
- **`--numbers-of <name>`** is for a program that makes the whole text, such as a converter. In a store, each definition also has a long number, which a merge and git use to find it in another store. A new definition gets it by
  chance. With this option, the number comes from the name behind it, and from the kind, the owner and the name of the definition. So two empty stores get the same numbers from the same text. A definition that exists keeps its
  number, so a store with a history can have other numbers than an empty one: a renamed definition has the number of its old name. When another definition has the number, the next one from the same name is taken.
  `giulia set main --from 1 --whole --numbers-of editor < all.txt` is an example. The option needs `--whole`.
- **Each thing has one name.** `set` refuses a text that gives one thing two names, or two things the same name. Use the number behind a name to say which one you mean.

[WholeText.gl](../../compiler/WholeText.gl) splits the text into groups and does everything that only a whole text needs. The binder does the rest.

### Fields that are found while the program runs

When a struct loses a field name, the uses that the compiler knows get the new name, or an error. A use such as `item.size` on a value of an open type keeps the old name, and the running program looks for it.
The answers of `rename`, `set` and `merge` therefore list these uses under `open_uses`, if the value can have this struct:

```
giulia rename main --from 2 Label.size height
{"program": 3, "changes": [{"slot": "Label", "change": "changed", "version": {"old": 1, "new": 2}, "caller_count": 2}], "errors": [], "blocked_count": 0,
 "open_uses": [{"field": "Label.size", "definitions": [{"slot": "get_size(Item)", "lines": ["return item.size"], "tests": 2}, {"slot": "print_size(Item)", "lines": ["return string(item.size)"], "tests": 0}]}],
 "tests": {"passed": 1, "problems": […], "blocked": [], "compiled_count": 0, "ran_count": 2}}
```

- **`tests`** is the number of tests run by this command that used the definition and looked for the name in the struct. Tests that kept their result did not run and do not count. Definitions with such tests come
  first. `0` means that no test of this command shows what the use does now.
- **Uses that are in `errors` or `warnings`** are not listed again, and they do not hide any other use. In a function that calls one with an error, the list can contain a use that means another struct, because the
  compiler does not know the type of the object there.
- **`texts`.** Code can also find a field by a name that is a value, as in `getfield(item, name)`, or go through `fieldnames`. If the program has such code, the answer also has the list `texts`, in the same form: the
  definitions with a text or symbol equal to the old name, such as `"size"` or `:size`. Not all of them mean the field, so read them. A test that went through all names of the struct counts here too. For a constant,
  the tests of the definitions that use it count.
- **What the lists miss.** A name that the code puts together, such as `Symbol("si", part)`, and a text with an escaped letter, such as `"\x73ize"`, are not in any list. If a test looks for such a name, it runs again,
  so the test results show the problem.
- **`delete` of a struct** has no such list, because no value has the struct any more.
- **A merge can bring only half of the change.** If it brings the new name into the branch, the answer lists all uses of the old one. If the branch already had the new name, its author has seen these uses before, so the
  answer lists only definitions that the merge brought or changed. An edit with `--from` an older program is a merge as well.

### Faults and warnings

If the server cannot generate the machine code of a function, `tests` starts with the field `error`, and the tests that need the function are listed under `blocked`. This is a fault in the server, not in your program.
All other tests have their results:

```
"tests": {"error": "a fault in the server: the machine code of wrap(Int): …", "passed": 2, "problems": [], "blocked": [{"test": "test_wrap()", "error_in": "wrap(Int)"}], …}
```

If `error` starts with `Giulia can not make the machine code of`, the function is correct, but Giulia does not support the machine code that LLVM generates for it. Write the function in another form.

If a literal such as `r"[a-z"` is not a valid regular expression, `tests` has the field `wrong_patterns`, which lists every definition that contains the literal, with the reason:

```
"tests": {"passed": 2, "problems": [], "blocked": [], "wrong_patterns": [{"slot": "read_name(String)",
 "message": "the pattern r\"[a-z\" is wrong: missing terminating ] for character class at offset 4"}], …}
```

The definition still compiles, but the program stops when it reaches the literal. `giulia build` refuses a program whose function can reach one. Each pattern is checked once, and the field exists only if a
pattern is wrong.

If a call with values of open types can match two methods and neither is more specific, the answer has the field `warnings` after `blocked_count`, in the same form as `errors`. A warning blocks nothing, but the program
stops if it reaches the call with such values:

```
"warnings": [{"slot": "combine_all(Shape, Shape)", "line": 2, "message": "the call combine(Shape, Shape) fits combine(Box, Shape) and combine(Shape, Box) for values
 of the types (Box, Box), and none of them accepts fewer types, so the run stops for them; write a method for combine(Box, Box), or make one of them narrower"}]
```

## The results that can be old

`giulia test` runs only tests that have no result yet, or whose test ended at a limit of time or memory, with a full stack or in a crash. A test whose stack was full runs each time also when it caught the exception and passed.
So does a test that makes types whose names have more than 256 KB together, such as a `Pair{T,T}` that holds itself again in each of 14 steps, and a test that uses a type that a kept result can not name, such as
`Val(Symbol("a,b"))`. The answer names these tests in `runs_again`, each with its reason. It has this field only when there is such a test, and so has the answer of an edit:

```
$ giulia test main
{"passed": 31, "problems": [], "blocked": [], "runs_again": [{"test": "test_long()", "reason": "its types have names of more than 256 KB"}], "compiled": [], "ran": ["test_long()"]}
```

| reason | what you can do |
|---|---|
| `its calls filled the whole stack` | make the recursion of the test less deep, or keep one such test alone |
| `its types have names of more than 256 KB` | put fewer types into each other |
| `its run used a type that a kept result can not name` | the cause is mostly a `Val` of a symbol: use a symbol without a comma, a brace, a quote, a backslash, a dollar sign or a control character, and with at most 1,024 bytes |

A test that ended at a limit or in a crash is not in `runs_again`, because its entry in `problems` says how it ended. A result stays valid as long as the code that ran and
[every file that the test read](../package/library/library.md#the-files-of-the-machine-in-a-test) are unchanged.

A test can also use something that the store does not see: the real clock, the random numbers of the system, or a file or program outside of the test, which only a test that declares `outside_effect` can
reach; a C function that is not declared as pure; or a `WeakRef` that the garbage collector cleared. Its result stays valid by the same rule, but it can be old. The answer has the number of such results after
`passed`: `{"passed": 31, "can_be_old_count": 2, "problems": [], …}`. A test in `problems` whose result can be old has `"can_be_old": true`. To run exactly these tests again, use `--again-outside`:

```
$ giulia test main --again-outside
{"passed": 2, "changed": [], "problems": [], "blocked": [], "compiled": [], "ran": ["test_clock()", "test_copy_file()"]}
```

All other tests have a clock of their own ([decision 180](../design/architecture-decisions.md#180-a-test-has-a-clock-of-its-own)).

## A test runs again

If you do not trust a result, run the test again:

```
$ giulia test main --again test_round_price
{"passed": 0, "changed": [{"test": "test_round_price()", "before": "passed", "now": "failed"}], "problems": [...], "blocked": [], "compiled": [], "ran": ["test_round_price()"]}
```

- **`changed`** lists every test whose new outcome differs from the old one. Since the code is the same, there are only two causes: something outside of the program changed, or there is a fault, such as a C function that is wrongly
  declared as pure, or a wrong entry in the store. The field is always present with `--again`, and empty if all is well.
- **The new result replaces the old one.** If the new outcome is one that the store does not keep, such as `time_over`, the old result is removed.
- **The answer covers only the tests that ran again:** all tests of the branch, or the ones that you named, as for `giulia explain`.
- **The exit status is 0** if all these tests passed and `changed` is empty.
- **Only missing code is compiled.**

## The profile of a function

`giulia profile` runs a function repeatedly until it has 1,000 samples, or for 10 seconds. `--time` sets another limit, from 1 to 3600 seconds. For a function that keeps the processor busy, the answer comes after about
2 seconds.

```
$ giulia profile main test_report
{"program": 2, "function": "test_report()", "runs": 3170, "samples": 1000, "processor_ms": 1756, "waiting_ms": 7, "where": {"code": 99, …},
 "methods": [{"method": "find_word(String, String)", "own": 97, "with_calls": 97}, …], "calls": [{"share": 97, "calls": [{"method": "find_word(String, String)"}, …]}, …]}
```

- **Start with `methods`.** The method with the largest `own` uses the time itself. A method with a large `with_calls` but a small `own` calls it.
- **Then look at `calls`.** It shows which expression calls the slow method. It is often better to call it less than to make it faster.
- **The function may fail or never end.** The answer still has the samples, and the field `end`.
- **For a program that needs too much memory, use `--memory` and `--live`.** `--memory` names the methods that create the values. `--live` lists what is still alive when the program needs the most memory, and the path to it, such as `Table.rows[…].text`.
  If few values are alive, create fewer of them. If many are alive, remove what holds them.
- **Nothing in the store changes** except for newly compiled code. Every run is a new process and sees no values from earlier runs. If the function writes a file, it does so in every run.

[profile.md](../package/runtime/profile.md) explains every field, and the limits.

## The safety level

`--safety <level>` selects which conditions and declarations are checked while the code runs ([decision 113](../design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)). `test`, `explain`, `profile`,
`run`, `start` and `build` accept it anywhere after the command. The default is 2.

| Level | Conditions | Declarations | Use it for |
|---|---|---|---|
| 2 | all, including the `maintains` of every struct | checked, see below | normal work; this is the default |
| 1 | conditions of level 1 | not checked | a program that you give to users |
| 0 | none | not checked | measuring speed |

A `requires` has level 1 and a `provides` has level 2, unless the code says otherwise, as in `requires(is_sorted(values), 2)`. The condition of a struct has level 2. The checks of the language itself, such as for an array
index out of range or a division by zero, run at every level.

At level 2, the run stops in the following cases:

- a method that declares `!outside_effect`, or a test, reaches a C function without the pure declaration;
- a method that declares `!outside_effect` reaches a `print` or a function that changes files (a test may do this);
- a method that declares `same_result` reaches one of these, reads a file, or uses `objectid` of a value that can change or the value of a `WeakRef`;
- a method changes an argument that its `!writes` or `writes` protects;
- the measure of an `ends` does not get smaller in a nested call, or in the next pass of a `while`;
- more calls of a method are waiting inside each other than the depth of its `ends` allows;
- an exception leaves a method whose `!throws` or `throws` does not allow its type;
- a method that declares `!makes` returns after it made a value, or a method made more bytes than its `makes` allows.

Results are stored under the code that ran, so each level has results of its own. An instance keeps the level that it was started with, and `instances` shows it. A build below level 2 first runs the tests at this level and
reports the results under `tests`. An executable contains the texts of the conditions and declarations that its code checks, with the names that the program had when it was built:

```
$ giulia build main 'show_share(Vector{String})' share --safety 1
$ ./share x
share: the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)`
share: made from program 2 of main
```

The server in Julia uses the setting `safety level` in `GIULIA_SETTINGS` instead of the option.

## The threads of a search

A program stops while Giulia searches for memory that it can reuse. In a program with many live values, a search uses several threads, so that the stop is short: up to 8, and fewer when other programs keep the processors busy. A search in a small program uses one thread.

`--search-threads <number>` sets another limit, from 1 to 64. `run`, `start` and `build` accept it anywhere after the command. Use 1 to keep the other processors free, for example when you run many programs at the same time. The number changes only the speed, never a result.

The environment variable `GIULIA_SEARCH_THREADS` sets the limit for every process that sees it. Set it when you start the server, and it applies to the server, its tests and its instances. For `run` and `start`, the option overrides the variable. An
executable uses the number that it was built with, unless the variable is set when it runs:

```
$ giulia build main 'main(Vector{String})' shop --search-threads 2
$ GIULIA_SEARCH_THREADS=1 ./shop
```

`instances` shows the limit of an instance that has one.

## A git branch that follows

With `giulia branch-settings main git=/srv/shop.git:main:program`, the server commits every change of the branch `main` to git ([git.md](../package/server/git.md#a-git-branch-that-follows)). A change is an edit, a merge, a
`load`, or an edit made by code in an instance.

- **`--message <text>`** is the commit message. The commands `set`, `rename`, `move`, `delete`, `bind`, `merge`, `load` and `evaluate` accept it anywhere after the command. If git does not follow the branch, the text is
  not used.
- **`commit`** in the answer to a change is the ID of the commit in git. If git does not accept the commit, the change is kept anyway, and the answer has `waiting_commits`, with their number and the reason.

```
giulia branches
{"branches": [{"branch": "main", "program": 14, "settings": {"git": "/srv/shop.git:main:program"}, "commit": "c30f…", "tests": {"passed": 31, "not_passed": 0, "without_result": 2}}, …]}
```

`branches` runs no tests; `without_result` is the number of tests that `giulia test` would still have to run. `commit` is the newest commit in the git branch that the store knows about.

## A branch whose tests must pass

With `giulia branch-settings main tests=no-worse`, the server runs the tests before every change of `main`, and refuses the change if it breaks something
([server.md](../package/server/server.md#a-branch-whose-tests-must-pass)).

- **`no-worse`** refuses the change if a test that passed before does not pass now, if a new test does not pass, or if a definition has a new error.
- **`all-pass`** refuses the change if any test does not pass, or if there is any error.

```
giulia merge agent-a main
{"program": 12, "refused": {"setting": "tests=no-worse", "tests": ["test_wrap()"], "errors_in": []}, "changes": […], …, "tests": {"passed": 30, "problems": [{"test": "test_wrap()", …}], …}}
```

When a change is refused, the branch keeps its program, and the exit status is 1. The number `program` in the answer is right for your next edit, as [after every edit](#an-edit-names-the-program-that-it-was-made-from). To find the cause, merge `main` into your own branch, where the same problem then appears, and use
`giulia explain`. When a change is accepted, `failed_before` and `errors_before` list what was already broken, and `removed_tests` lists the tests that were deleted.

## The executables

`giulia build` writes an executable that needs neither Giulia nor a server ([executable.md](../package/runtime/executable.md)). Giulia adds no options of its own to it: the function receives every argument of the command
line, including `--help`.

### The processor of an executable

By default, an executable is built for the processor of the machine that builds it; `--processor native` means the same. For a file that you give to others, use `--processor x86-64`, which works on every x86-64 processor.
The option can be anywhere after the command.

```
$ giulia build main 'count_words(Vector{String})' count-words --processor x86-64
{"program": 2, "file": "/home/…/count-words", "functions": 17, "compiled": 17, "size": 229025, "libraries": ["libc.so.6"], "safety": 2, "processor": "x86-64"}
```

If the processor lacks an instruction set that the code needs, the executable exits with status 1 and names what is missing ([details](../package/runtime/executable.md#the-processor)).

### A small executable

An executable contains the names of the C functions of its run process. Debuggers and profilers show them, for example after a crash in a C library. An executable has no
unwind tables (`.eh_frame`), so a debugger or a profiler may not show the callers of such a function ([how to add them](debugging-guide.md#a-debugger-shows-no-callers-of-a-c-function)). `--small` also leaves
out the names, which makes the file smaller. Use it for files that you release:

```
$ giulia build main 'count_words(Vector{String})' count-words
{"program": 2, "file": "/home/…/count-words", "functions": 17, "compiled": 17, "size": 229025, "libraries": ["libc.so.6"], "safety": 2, "processor": "znver5"}
$ giulia build main 'count_words(Vector{String})' count-words --small
{"program": 2, "file": "/home/…/count-words", "functions": 17, "compiled": 0, "size": 204449, "libraries": ["libc.so.6"], "safety": 2, "processor": "znver5"}
```

Both files run the same code and print the same error messages. The option can be anywhere after the command. Do not use the command `strip` instead: it removes your program from the file.

### Where an executable stopped

If an executable stops with an error, the last line on its standard error lists the active calls as numbers. `explain-fault` reads that output from its standard input and names them, the innermost call first:

```
$ ./count-words notes.txt 2> error.txt
$ cat error.txt
count-words: the index 5 is outside, the number of elements is 4
count-words: made from program 12 of main; calls 512:1a 77:3f 3:120
$ giulia explain-fault count-words < error.txt
{"program": 12, "calls": [{"method": "read_word(Vector{String}, Int)", "expression": "words[place]"}, …]}
```

The names come from the store, so use the store that built the file. If its program was deleted by `giulia collect`, or if another version of Giulia built the file, the command is refused: build the program again. Keep the
file that you give to others, because the command needs it.

If the program caught the error and threw it again, the calls between the first one and the `catch` are unknown; `unknown_calls_after` is the number of calls before that gap.

If the program needs something that Julia has and Giulia does not have yet, a `MissingFormError` is thrown there. The program can catch it and continue, but the message is written to standard error in any case, once for each place:

```
$ ./editor 2> error.txt
$ cat error.txt
editor: a missing form: Giulia has no `getindex` of `Int64` and `Int64` yet, and Julia has one
editor: made from program 12 of main; calls 512:1a 77:3f 3:120
```

`explain-fault` explains the last message of its input. To explain an earlier one, give it only the two lines of that message. In a test, the same place ends the run, and no `catch` takes the error. To end the executable there as well, set the environment variable
`GIULIA_MISSING_FORM` to `stop`.

A function whose last action is a call may be missing, because it is no longer active during that call. In this program, `run_editor` is not listed when `open_window` stops:

```
function run_editor(arguments::Vector{String})::Int
    return open_window(arguments)
end
```

If every task waits for another one, the answer has `tasks` instead of `calls`, with the calls of each task. A task whose last action is to wait has no calls, so its entry is empty:

```
{"program": 12, "tasks": [{"calls": [{"method": "wait_for_window(Base.Condition)", "expression": "fetch(task)"}, …]}, {}]}
```

## More about each command

| Command | Document |
| --- | --- |
| `test`, and the outcomes of a test | [runtime.md](../package/runtime/runtime.md#the-run-of-a-test) |
| `explain` | [fault-report.md](../package/runtime/fault-report.md) |
| `explain --facts` | [server.md](../package/server/server.md#the-facts-of-a-method) |
| `profile` | [profile.md](../package/runtime/profile.md) |
| `run` | [runtime.md](../package/runtime/runtime.md#a-program-that-runs) |
| `start`, `evaluate`, `update`, `forget`, `copy-instance`, `exchange-instances`, `stop`, `instances` | [instance.md](../package/runtime/instance.md) |
| `merge` | [program.md](../package/compiler/program.md#a-merge-and-an-edit-of-an-older-program) |
| `merge --only`, `merge --known` | [program.md](../package/compiler/program.md#a-merge-of-single-definitions) |
| `save`, `load`, `branch-settings`, `branches` | [git.md](../package/server/git.md) |
| `collect` | [store.md](../package/server/store.md#what-collect-deletes) |
| `write-seed` | [seed.md](../package/server/seed.md) |
| `build` | [executable.md](../package/runtime/executable.md) |
| `explain-fault` | [executable.md](../package/runtime/executable.md#the-calls-that-waited-at-a-fault) |

[agent-tools.md](../design/agent-tools.md) describes how the queries, edits, test results and instances fit together in the work of an agent.

## Limits of today

- `set` can change the comment of a group, but only `set --whole` can remove it.
- The comment of a definition cannot start with a line such as `# group motion.gl`, because this line starts a group.
- A merge is refused if a new name in one branch gives two methods of the other branch the same types. Change one of the branches first.
- If both branches add a field with the same name to a struct, these are two different fields, so the content of the struct is a conflict.
- When you decide a conflict, you cannot replace a struct with a constant of the same name, because a name keeps its kind in an edit. Delete the struct in the target branch first, and merge again.
- If one branch replaces a function with a constant and the other branch adds a method to the function, the method is a conflict, because a constant has no methods. Delete the method with the merge, as in
  `giulia merge agent-a main 'limit(Bool)'`. To keep the function instead, delete the constant in the other branch first, and merge again.
- A declaration about a library, such as `LIBC_strlen_is_pure`, is tied to the name of its constant, so renaming the library ends it.
  [Decision 9](../design/architecture-decisions.md#9-a-library-is-a-definition) plans to store the declaration as data of the program, tied to the number of the library.
