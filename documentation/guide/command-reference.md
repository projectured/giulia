# The commands

> **Kind:** reference · **For:** user, developer · **Status:** current · **Stands on:** [concepts.md](../design/concepts.md), [agent-tools.md](../design/agent-tools.md)

An agent works with a program through the command `giulia` of its store. This document lists each command, the form of its answer, and the rules
of the edits by text. The server in Julia, which serves only the tests and the comparisons, answers in the same way, and it refuses
`explain --facts`, `profile`, `write-seed`, `build`, `branches`, `branch-settings`, the commands of the instances and the options `--safety` and `--message`.

## The list


| Command | What it does |
| --- | --- |
| `giulia branch <new branch> <branch>` | makes a branch from another one |
| `giulia show <branch> [<thing>...] [--numbers]` | prints the program or one group as a text, or definitions with their result types and their callers; with `--numbers`, each definition and each field has its number |
| `giulia uses <branch> <thing>... [--in <group>...] [--reached-by <definition>...] [--all]` | gives each definition that uses a thing, with the lines of the uses |
| `giulia list <branch> [<text>] [--in <group>...] [--reached-by <definition>...] [--all]` | gives the groups, the definitions of a part of the program, or the definitions that contain a text |
| `giulia compare <branch> <branch> [<thing>...] [--in <group>...] [--reached-by <definition>...] [--names\|--counts] [--all]` | gives what the second branch has in another way than the first one, or a part of it: with the lines that changed, only the names, or only their number |
| `giulia set <branch> --from <program> [<group>] [--all]` | puts the definitions of the input into a branch; new ones go to the end of the group |
| `giulia set <branch> --from <program> [<group>] --whole [--all]` | the same, but the input is the whole program or the whole group, so a definition that is not in it is deleted |
| `giulia rename <branch> --from <program> <thing> <name> [--all]` | gives a thing another name |
| `giulia move <branch> --from <program> <thing> <group> [<thing>] [--all]` | puts a thing at the end of a group, or behind another thing |
| `giulia delete <branch> --from <program> <thing> [--all]` | removes a thing; a function goes with its methods |
| `giulia bind <branch> --from <program> <thing> <thing> [--all]` | lets each use of the first thing mean the second one |
| `giulia delete-branch <branch>` | removes a branch, when no program runs with it and it is not the only branch, and stops its instances |
| `giulia test <branch> [--safety <level>] [--all]` | gives the result of each test, and says what compiled and what ran |
| `giulia test <branch> --again [<test>...] [--safety <level>] [--all]` | runs each test, or only the named ones, also when there is a kept result, and names each outcome that is not the kept one ([below](#a-test-runs-again)); only the server in the language |
| `giulia explain <branch> <test> [--safety <level>]` | says why a test does not pass, and shows what the test printed |
| `giulia explain <branch> <method> --facts` | gives the facts of a method: whether it only reads, whether it has no effect outside of the program, whether a run of it ends, whether it gives the same result each time, and which exceptions can leave it, each with its cause; for a struct with a condition, also the steps of the methods that can break the condition; only the server in the language |
| `giulia profile <branch> <function> [--time <seconds>] [--all] [--safety <level>]` | says which methods need the time of a test, or of another function without arguments, and through which calls ([below](#the-profile-of-a-function)); only the server in the language |
| `giulia run <branch> [<milliseconds>] [--safety <level>]` | runs the program until the command ends, and prints each state, each text that the program prints, and each edit that it takes |
| `giulia start <branch> <name> [--no-backup] [--safety <level>]` | starts an instance: a process with the program of the branch that keeps variables between requests |
| `giulia evaluate <name> <code> [--time <seconds>]` | runs code in an instance, with `-` for the input as the code; the field `value` has the value of the last expression, and `output` what the code printed; the code stops after 10 s of processor time, or after the seconds of `--time` |
| `giulia copy-instance <name> <new name>` | makes a copy of an instance with all its variables; the copy is an instance, and lives until `giulia stop` |
| `giulia exchange-instances <name> <copy> [--before <code>] [--then <code>]` | lets an instance and a copy of it change places, so the copy has the name from then on; first the code of `--before` runs in the instance, and then the code of `--then` in the copy; a fault changes no name. A copy can also take the place of an instance that ended |
| `giulia update <name> [--branch <branch>]` | gives an instance the newest program of its branch, or of another branch, to which it belongs then |
| `giulia forget <name> <variable>...` | removes variables from an instance |
| `giulia stop <name>` | ends an instance |
| `giulia instances` | gives the state of each instance: its branch, program, memory and variables, and for a copy its origin and its own memory |
| `giulia merge <from> <into> [<thing>...] [-] [--all]` | brings the edits of one branch into another one |
| `giulia merge <from> <into> [<thing>...] --only <definition>... [--with-used] [--replace] [-] [--all]` | brings only the edits of the named definitions; with `--with-used` also what they use, and with `--replace` also over an edit of the other branch; only the server in the language |
| `giulia merge <from> <into> [<thing>...] --known [--with-used] [-] [--all]` | brings only the edits of the definitions that both branches have; only the server in the language |
| `giulia save <branch> <folder>` | writes the program as files into a folder of a git repository, and also from which commit a definition of a small merge came |
| `giulia load <folder> <branch> [<commit>]` | lets a branch have the program of a commit, which is `HEAD` when the command names none |
| `giulia branches` | gives the state of each branch: its program, its settings, the kept results of its tests, its newest commit and the commits that wait |
| `giulia branch-settings <branch> [git=<repository>:<branch>:<folder>]` | shows the settings of a branch, or lets a git branch follow it ([below](#a-git-branch-that-follows)); `git=` takes the setting away |
| `giulia branch-settings <branch> tests=no-worse\|all-pass` | says what the tests must show before the branch gets a new program ([below](#a-branch-whose-tests-must-pass)); `tests=` takes the setting away |
| `giulia collect` | deletes what no branch, no file in git and no process needs |
| `giulia write-seed <branch> <folder>` | writes the seed of a branch into a folder |
| `giulia build <branch> <function> <file> [--processor x86-64] [--small] [--safety <level>]` | writes a file that runs a function with the arguments of its command line, for the processor of this machine; with `--processor x86-64`, it runs on each x86-64 processor; with `--small`, it is smaller and has no names for a debugger |

## The safety level

`--safety <level>` says which checks of the conditions and of the declarations run
([decision 113](../design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)).
The option can stand at each place after the command. Without it, the level is 2. Only the server in the language takes it; the server in Julia
runs at the level of the setting `safety level` in `GIULIA_SETTINGS`.

| Level | The conditions that run | The declarations | Use |
|---|---|---|---|
| 2 | each condition, also the `maintains` of each struct | the run ends when a method that declares `no_outside_effect`, or a test, reaches a C function without the pure declaration, when such a method, but not a test, reaches a `print` or a function that changes files, when a method that declares `same_result` reaches such a function, a read of a file, `objectid` of a value that can change or a read of the value of a `WeakRef`, when a method changes an argument that its `reads_only` or `writes` keeps, when the measure of an `ends` is not smaller in a call inside of a call, or in the next pass of a `while`, when more calls of a method than the depth of its `ends` wait inside each other, when an exception leaves a method whose `throws_nothing` or `throws` does not have its type, and when a method comes back that declares `makes_nothing` and made a value, or that made more bytes than its `makes` says | the default of each run |
| 1 | each condition with the level 1 | no check | a program for a user |
| 0 | none | no check | a measure of speed |

A condition has the level 1 for a `requires` and 2 for a `provides`, unless the text gives another one: `requires(is_sorted(values), 2)`. The condition of a struct has the level 2. The checks
of the language, such as an index outside of an array or a division by zero, run at each level. A test result is kept under the keys of the code that
ran, so the results of two levels are apart. An instance keeps the level of its start, and `instances` shows it. A build below level 2 runs the tests
at its level first, and its answer has their results under `tests`. An executable has the texts of the conditions and of the declarations that its
code checks, with the names of the program of its build:

```
$ giulia build main 'show_share(Vector{String})' share --safety 1
$ ./share x
share: the caller broke `0 <= part && part <= whole` of `get_share(Int, Int)`
share: made from program 2 of main
```

## The processor of an executable

An executable has code for the processor of the machine that builds it. `--processor x86-64` makes code for each x86-64 processor. Use it for a file that other
people get. `--processor native` is the same as no option. The option can stand at each place after the command.

```
$ giulia build main 'count_words(Vector{String})' count-words --processor x86-64
{"program": 2, "file": "/home/…/count-words", "functions": 17, "compiled": 17, "size": 229025, "libraries": ["libc.so.6"], "safety": 2, "processor": "x86-64"}
```

A file on a processor that does not have the instructions of its code ends with the exit code 1, and names what is missing
([executable.md](../package/runtime/executable.md#the-processor)).

## A small executable

An executable has the names of the C functions of its run process. A debugger and a profiler show these names, for example after a crash in a C library.
`--small` leaves them out, and the file gets smaller. Use it for a file that a person gets, such as a release:

```
$ giulia build main 'count_words(Vector{String})' count-words
{"program": 2, "file": "/home/…/count-words", "functions": 17, "compiled": 17, "size": 229025, "libraries": ["libc.so.6"], "safety": 2, "processor": "znver5"}
$ giulia build main 'count_words(Vector{String})' count-words --small
{"program": 2, "file": "/home/…/count-words", "functions": 17, "compiled": 0, "size": 204449, "libraries": ["libc.so.6"], "safety": 2, "processor": "znver5"}
```

Both files run the same code, and each run ends with the same lines. The option can stand at each place after the command.
Do not use the command `strip` for this: it removes the program from the file. Only the server in the language builds an executable.

## The tests that run each time

`giulia test` runs only the tests without a kept result. A result holds as long as the code that ran is the same and [each file that the test read](../package/library/library.md#the-files-of-the-machine-in-a-test) has the same bytes. A test that declares `outside_effect` has the clock of the machine and can reach what the store does not see, so it runs each time. The answer has the number of these tests
after `passed`, when it is not 0: `{"passed": 31, "outside_count": 2, "problems": [], …}`. Each other test has a clock of its own
([decision 180](../design/architecture-decisions.md#180-a-test-has-a-clock-of-its-own)).

## A test runs again

`giulia test` runs only the tests without a kept result. An agent that does not believe a result asks for a new run:

```
$ giulia test main --again test_round_price
{"passed": 0, "changed": [{"test": "test_round_price()", "before": "passed", "now": "failed"}], "problems": [...], "blocked": [], "compiled": [], "ran": ["test_round_price()"]}
```

- **`changed`** names each test whose new outcome is not the kept one. The code that ran is the same, so this is a fault: a C function has a wrong pure declaration,
  the test gives two outcomes, or the store has a wrong row. The field is always there with `--again`, and it is empty in a good answer.
- **The new result takes the place of the old one.** When the store does not keep the new outcome, such as `stopped`, the old result goes away too.
- **The answer has only the tests that ran again:** all tests of the branch, or the named ones. A name is that of `giulia explain`.
- **The exit code is 0** when each of these tests passed and `changed` is empty.
- **It compiles only the code that is missing.**

## The profile of a function

`giulia profile` runs a function until it has 1,000 samples, or for 10 s. `--time` gives another number of seconds, from 1 to 9999. The answer comes after about 2 s for a function that needs the processor all the time.

```
$ giulia profile main test_report
{"program": 2, "function": "test_report()", "runs": 3170, "samples": 1000, "processor_ms": 1756, "waiting_ms": 7, "where": {"code": 99, …},
 "methods": [{"method": "find_word(String, String)", "own": 97, "with_calls": 97}, …], "calls": [{"share": 97, "calls": [{"method": "find_word(String, String)"}, …]}, …]}
```

- **Look at `methods` first.** The method with the largest `own` needs the time itself. A method with a large `with_calls` and a small `own` calls it.
- **Look at `calls` next.** It says which expression calls the slow method. Often the better change is there: fewer calls, and not a faster method.
- **The function can end with a fault, or run without end.** The answer has the samples and the field `end`.
- **It changes nothing in the store** but the code that it compiled. Each run is a new process, so a run sees no value of the run before it. A file that the function writes is written in each run.

[profile.md](../package/runtime/profile.md) has the meaning of each field and the limits.

## An edit names the program that it was made from

`--from` is the number of the program in which the agent read the names and the text. Each answer has this number. When the branch has
a newer program, the server makes the edit in the older one and merges it into the newer one ([program.md](../package/compiler/program.md#a-merge-and-an-edit-of-an-older-program)). The older program must be in the
history of the branch. When another agent changed the same part of a definition, the edit is refused and changes nothing, and the answer has both versions:

```
{"program": 14, "conflicts": [{"slot": "wrap(Int)", "part": "content", "from": "function wrap…", "into": "function wrap…"}]}
```

`from` is what the request wants, and `into` is what program 14 has. Both texts have the names of program 14, so the agent can change one of them and send it with
`--from 14`. `null` is a definition that is deleted. `part` says what the two sides changed: `name`, `place`, `content`, `requires`, `provides`, `declares` or `keeps`. With the part `struct`, the two
sides have one field in two structs, and the texts are those of the structs ([program.md](../package/compiler/program.md#a-merge-and-an-edit-of-an-older-program)). When an edit gives more
than one thing the same name, the answer lists them under `same_names`. Two fields of one struct with the same name are there too, such as `["Point.top₁₂", "Point.top₁₃"]`.

## A git branch that follows

`giulia branch-settings main git=/srv/shop.git:main:program` lets the server make a commit in git for each move of `main`
([git.md](../package/server/git.md#a-git-branch-that-follows)). A move is an edit, a merge, a `load`, or an edit by code in an instance. Two words come with it:

- **`--message <text>`** gives the text of the commit. The option can stand at each place after the commands `set`, `rename`, `move`, `delete`, `bind`, `merge`, `load` and
  `evaluate`. When no git branch follows the branch, the text goes nowhere.
- **The answer of a move** has `commit` with the number of the commit in git. When git does not take the commit, the move stays, and the answer has `waiting_commits` with their count and
  the reason.

```
giulia branches
{"branches": [{"branch": "main", "program": 14, "settings": {"git": "/srv/shop.git:main:program"}, "commit": "c30f…", "tests": {"passed": 31, "not_passed": 0, "without_result": 2}}, …]}
```

`branches` runs no test, so `without_result` counts the tests that `giulia test` must run first. `commit` is the newest commit that the store knows in the git branch.

## A branch whose tests must pass

`giulia branch-settings main tests=no-worse` lets the server run the tests before each move of `main`, and refuse the move when the edit breaks something
([server.md](../package/server/server.md#a-branch-whose-tests-must-pass)).

- **`no-worse`** refuses a test that does not pass now and passed before, a new test that does not pass, and a new error of a definition.
- **`all-pass`** refuses each test that does not pass, and each error.

```
giulia merge agent-a main
{"program": 12, "refused": {"setting": "tests=no-worse", "tests": ["test_wrap()"], "errors_in": []}, "changes": […], …, "tests": {"passed": 30, "problems": [{"test": "test_wrap()", …}], …}}
```

The branch keeps its program, which is `program` in the answer, and the exit code is 1. To find the fault, merge `main` into your own branch, which has the same fault then, and ask
`giulia explain`. An edit that is stored names under `failed_before` and `errors_before` what did not pass before too, and under `removed_tests` the tests that went away.

## The answers

An answer is JSON, but a whole program, a group and the help are text. A wrong command gives the help.

| Exit code | When |
| --- | --- |
| 0 | the request is good. For an edit: the edit is stored, also when a test does not pass and the branch has no setting `tests`. For `test`: each test passes. |
| 1 | something is wrong in the request or in the program, or the setting `tests` of the branch refused the edit |
| 100 | there is no answer, for example because no server has the store open |

A thing in a command is a name, such as `wrap`, `'wrap(Int)'` or `State.speed`. When more than one thing has the name, the answer lists them with
their small numbers, such as `wrap₄₁₂`, and the agent sends the command again with one of them
([program.md](../package/compiler/program.md#things-names-and-places)).

An own method of a function of the language has a name such as `'length(Stack)'` or `'==(Color, Color)'`, and the name in its definition is right too:
`'Base.length(Stack)'`. The function itself belongs to the language, so `length` alone means its own methods in the program. `giulia show main length`
prints the only one, or lists all of them when there are more.

### The limit of an answer

The entries of an answer have at most 10,000 characters together, so that an agent reads the whole answer
([decision 133](../design/architecture-decisions.md#133-the-lists-of-an-answer-share-its-room)). `--all` gives each entry. `left_out` says how many
entries are not in the answer:

- **A query** has entries of one kind, so `left_out` is a number: `"left_out": 418`. `compare` takes a shorter [form](#a-comparison-of-two-branches) before it leaves something out.
- **An edit, a merge and `test`,** also with `--only` and `--again`, have more than one list, so `left_out` has a number for each list that is not complete: `"left_out": {"problems": 57}`.

In the answer of an edit that can run tests, the changes, the errors, the warnings, the equal names, the open uses and the texts have one half of the room, and the results of the tests
have the other half. The lists of a merge with `--only` or `--known`, such as `missing`, share the first half too. A list that needs less than an equal part of its
half is complete, and the others share the rest. A list that is not complete has numbers in place of long lists of names:

| In place of | The answer has | In |
| --- | --- | --- |
| `callers` | `caller_count` | a change of a function whose result type changed |
| `used`, `calls`, `tasks` | `used_count`, `call_count`, `task_count` | a problem of a test |
| `compiled`, `ran` | `compiled_count`, `ran_count` | the answer of `test` |

The edits of the code of an instance have the limit too. `evaluate` has no `--all`, and `test --all` and `compare --all` give the rest. A text that an agent
sends back has no limit: the answers of `show`, and the `conflicts` of a merge. The errors of `load` have none either.

## The queries

`uses`, `list`, `compare` and `show` change nothing. An agent asks them in place of a search in files. The text of a line is the one that `show` prints:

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
{"old_program": 2, "program": 3, "changes": [{"slot": "wrap(Int)", "change": "changed", "lines": [{"line": 3, "old": ["    if position < 100"], "new": ["    if position < 640"]}]}]}
```

- **`uses`** gives a call with all its lines. The name of a function means all its methods. `wrap(Int)` means one method, and then only the calls of this method count. A
  call with an error counts for each method, because the checker does not know which one it means. A call in code that never runs calls no method, so the name of the function finds
  it. When the function has only one method, both names mean the same. A method of a struct, such as `Row(String)`, counts only the calls that
  select it: the name `Row` as a type and a call of the default constructor use the struct. The name of a function in `hasmethod` uses the function, and no method of it. An `invoke` uses the method that its types select, as a call does. When a name means more than one thing, the answer has an entry for each one. Under `unbound` are
  the definitions where the same name has no thing yet.
- **`uses` of a field** also has the list `open_uses`: the definitions where [only the run finds the field](../package/compiler/language.md#a-field-of-a-value-of-an-open-type), and where the object can have this type.

  ```
  giulia uses main Label.size
  {"program": 2, "uses": [{"thing": "Label.size", "definitions": [{"slot": "get_label_size(Label)", "lines": ["return label.size"]}]}], "open_uses": [{"field": "Label.size", "definitions": [{"slot": "get_size(Item)", "lines": ["return item.size"]}]}]}
  ```

  `getfield(item, :size)`, `setfield!`, `hasfield`, `fieldtype` and `isdefined` with a symbol count too. A method with type parameters counts for the types that its calls give it. Without a call, the limit of the type parameter
  counts. Under `unbound` are the uses with an object about which the compiler knows nothing: it has an error, or its code never runs. `Item.size` with an abstract type asks for each struct below it. The name of a
  field from before a `rename` still finds the places that have it.
- **`list`** with a text searches the definitions with their comments, and the comments of the groups. The text is a part of one line.
- **The limit** is that of [each answer](#the-limit-of-an-answer). `show` has none, because an agent changes its text and sends it back.

The queries are functions of the compiler, in [Query.gl](../../compiler/Query.gl). They read the things of the program and their uses, so no query reads a text to find a name.

### A part of the program

`uses`, `list` and `compare` take a part of the program. With both options, the part has what is in both:

- **`--in <group>...`** takes the definitions of some groups.
- **`--reached-by <definition>...`** takes the definitions that a run of these definitions can need: they, what they use, what this uses, and so on. This holds for functions, structs, fields and constants. Only the server
  in the language has this option.

```
giulia list main --reached-by advance
{"program": 2, "definitions": [{"slot": "State", "kind": "struct"}, {"slot": "wrap(Int)", "result": "Int", "comment": "The point stays on the screen."}, {"slot": "advance(State)", "result": "State"}]}
```

No definition that a run can need is missing. So the part can have more than one run uses:

- A call whose method only the run selects reaches each method that it can select.
- A function that is a value, as `measure` in `map(measure, items)`, comes with all its methods, because the code that gets the value can call each one.
- A struct and an abstract type come with their methods, also those of the call of a value, such as `(limit::AtLeast)(value::Int)`.
- A definition with an error, or one that calls such a definition, reaches all methods of each function that its text names.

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

`set`, `delete`, `bind` and `merge` store the program and then run the tests that the edit reaches. So the agent needs no other request for their results:

```
giulia set main --from 2 < new-text      # a `wrap` with another limit
{"program": 3, "changes": [{"slot": "wrap(Int)", "change": "changed", "result": {"old": "Int", "new": "Int"}}], "errors": [], "blocked_count": 0,
 "tests": {"passed": 3, "problems": [{"test": "test_advance()", "outcome": "failed", "signal": 0, "used": ["advance(State)", "test_advance()", "wrap(Int)"]}],
 "blocked": [], "compiled_count": 3, "ran_count": 3}}
```

The changes come in the order of their slots. Two changes with one slot, such as a method that went away and a new one, come in the order of the long numbers of their
things, so each server gives the same answer. `compiled_count` and `ran_count` are numbers, because an agent seldom needs the names. `giulia test` gives them. `move` runs no test, because it changes no code. A
`rename` runs tests only when [the run finds a field](../package/compiler/language.md#a-field-of-a-value-of-an-open-type) by the old or the new name, or by a name that is a value. A new name can make a function a test, such as `test_wrap` for `check_wrap`, or change a text that a test compares, such as
`string(Label(1)) == "Label(1)"`. `giulia test` then runs this test. The exit code is 0 when the edit is stored, also when a test does not pass. When an agent ends the command in a test, the edit stays.

When a struct loses the name of a field, the uses that the compiler knows get the new name, or have an error. A use such as `item.size` with a value of an open type keeps the old name, and the
run looks for it. So the answer to `rename`, `set` and `merge` lists these uses under `open_uses`, when the value can have the struct:

```
giulia rename main --from 2 Label.size height
{"program": 3, "changes": [{"slot": "Label", "change": "changed", "caller_count": 2}], "errors": [], "blocked_count": 0,
 "open_uses": [{"field": "Label.size", "definitions": [{"slot": "get_size(Item)", "lines": ["return item.size"], "tests": 2}, {"slot": "print_size(Item)", "lines": ["return string(item.size)"], "tests": 0}]}],
 "tests": {"passed": 1, "problems": […], "blocked": [], "compiled_count": 0, "ran_count": 2}}
```

`tests` in an entry is the number of the tests that this command ran, that used the definition, and that looked for the name in the struct. A test with a kept result did not run, so it does not count.
The definitions with such a test come first. `0` says that no test of this command shows what the use does now. A use that `errors` or `warnings` has is not in the list, and such a use takes no other one out of
it. In a function that calls one with an error, the list can have a use that means another struct, because the compiler does not know the type of the object there. `delete` of a struct has no such
list, because no value has the struct any more.

Code can also get a field by a name that is a value, as `getfield(item, name)` does, or go through `fieldnames`. When the program has such code, the answer has the list `texts` too, in the same form:
the definitions with a text or a symbol that is equal to the old name, such as `"size"` and `:size`. Not each of them means the field, so the agent reads them. For a text, a test that went through all
names of the struct counts too. The entry of a constant counts the tests of the definitions that use it. A name that the code makes from parts, such as `Symbol("si", part)`, is in no list, and neither is a
text that writes a letter of the name as an escape, such as `"\x73ize"`. A test that looks for such a name runs again, so the results of the tests show it when a test covers it.

A merge can bring only one half of the change. When it brings the new name into the branch, the answer lists all uses of the old one. When the branch got the new name before, its agent saw these uses then. So the
answer lists only the definitions that the merge brought or changed. An edit with `--from` an older program is a merge too.

When the server can not make the machine code of a function, `tests` starts with the field `error`, and the tests that reach the function are in `blocked`. This is a fault of the server and
not of the program. The other tests have their results:

```
"tests": {"error": "a fault in the server: the machine code of wrap(Int): …", "passed": 2, "problems": [], "blocked": [{"test": "test_wrap()", "error_in": "wrap(Int)"}], …}
```

`errors` holds each error of the program, and `blocked_count` is the number of the other functions that can not run because of them. `load` gives both too. When a
call with values of open types can fit two methods without a winner, the answer has the field `warnings` after `blocked_count`, in the form of `errors`. A warning
blocks nothing, but the run stops at such a call for such values:

```
"warnings": [{"slot": "combine_all(Shape, Shape)", "line": 2, "message": "the call combine(Shape, Shape) fits combine(Box, Shape) and combine(Shape, Box) for values
 of the types (Box, Box), and none of them accepts fewer types, so the run stops for them; write a method for combine(Box, Box), or make one of them narrower"}]
```

`show` prints a whole program as one text. Its first line is `# program 3, groups: …` with the number for `--from`, and `set` ignores this line. Then each group starts with a line of its own, and
the comment of the group is directly below it:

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

An agent can change this text and send it back. What `set` does with it depends on `--whole`:

| | `set` | `set --whole` |
| --- | --- | --- |
| a definition that is not in the text | stays | is deleted |
| a new definition | goes to the end of the group that its line names | stands where the text has it |
| a definition that exists | keeps its place | gets the place that the text gives it |
| the comment of a group | changes when the text has one | is the one of the text, or none |
| a name that gets another kind, such as a constant that becomes a function | is refused | the old thing is deleted |

- **The line of a group** is `# group `, the name of the group, and any spaces. A text with the line ends of Windows is the same text. A first line with a name that is no name of a group, such as
  `# group motion`, is refused when no definition is directly below it, and so is a first line with a space in front of it. Directly above a definition, it is a line of its comment.
- **With a group,** the text is about this group only, and has no line of a group. `show main motion.gl` prints such a text. With `--whole`, the other groups do not change, and a function
  stays when it has a method in one of them. A struct that the text leaves out is then the function of these methods, and the answer names it with `changed`.
- **A whole text is refused** when it is empty, or when it is a whole program without the line of a group. So a lost text deletes no program. The line of a group with nothing below it empties this group.
- **The numbers.** `show --numbers` prints the form of the files in git. A definition in such a text that has another name is still the same thing, with the same uses.
  Without its number, it is a new thing, and the old one is deleted.
- **A text gives each thing one name.** `set` refuses a text that gives one thing two names, or that gives one name to two things. A number behind the name tells which one is meant.

[WholeText.gl](../../compiler/WholeText.gl) splits the text into its groups, and does what only a whole text does. The rest is the work of the binder.

[agent-tools.md](../design/agent-tools.md) says how the queries, the edits, the results of the tests and the instances fit together in the work
of an agent.

## The other commands

| Command | Document |
| --- | --- |
| `test`, and the outcomes of a test | [runtime.md](../package/runtime/runtime.md#the-run-of-a-test) |
| `explain` | [fault-report.md](../package/runtime/fault-report.md) |
| `explain --facts` | [server.md](../package/server/server.md#the-facts-of-a-method) |
| `profile` | [profile.md](../package/runtime/profile.md) |
| `run` | [runtime.md](../package/runtime/runtime.md#a-program-that-runs) |
| `start`, `evaluate`, `update`, `forget`, `stop`, `instances` | [instance.md](../package/runtime/instance.md) |
| `merge` | [program.md](../package/compiler/program.md#a-merge-and-an-edit-of-an-older-program) |
| `merge --only`, `merge --known` | [program.md](../package/compiler/program.md#a-merge-of-single-definitions) |
| `save`, `load`, `branch-settings`, `branches` | [git.md](../package/server/git.md) |
| `collect` | [store.md](../package/server/store.md#what-collect-deletes) |
| `write-seed` | [seed.md](../package/server/seed.md) |
| `build` | [executable.md](../package/runtime/executable.md) |

## Limits of today

- `set` can change the comment of a group, but only `set --whole` can remove it.
- The comment of a definition can not start with a line such as `# group motion.gl`, because this line starts a group in the text of a program.
- A merge is refused when a new name in one branch gives two methods of the other branch the same types. An agent must change one of the
  branches first.
- When both branches add a field with the same name to a struct, these are two fields, so the content of the struct is a conflict.
- A decision about a conflict puts no constant in the place of a struct with the same name, because a name keeps its kind in an edit. An agent
  deletes the struct in the target first, and merges again.
- A declaration about a library, such as `LIBC_strlen_is_pure`, holds by the name of its constant. So a new name of the library ends it.
  [Decision 9](../design/architecture-decisions.md#9-a-library-is-a-definition) plans the declaration as data of the program, which holds by
  the number of the library.
