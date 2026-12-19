# System anatomy

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [design-decisions.md](design-decisions.md)

This document says what Giulia is made of today and how an edit goes through it. It describes only what is on
the branch `main`.

The system has three parts. The compiler is written in the language itself. A Julia package compiles it one time, and has the
store and the server. A small program in C, `giulia`, sends the commands of an agent to the server, and it also runs the
tests and the programs. The same program in C starts each executable that `giulia build` writes. An agent can edit a program, test it, merge branches, and run a program that takes each edit.

## The processes

```
agent ── giulia set, test, … ──> socket ──> server (Julia) ── request ──> run process (C) ── fork ──> one test
                                              │     <── answers and marks ──┘
                                            store: store.sqlite and the code file

agent ── giulia run ──> a program that runs  <── each change of its branch ── server
```

| Process | What it does |
| --- | --- |
| server | One for each store. It holds the compiler, and it is the only process that opens the store. It answers many requests at the same time. |
| client | `giulia <command>`. It finds the socket beside its own file, so each store has its own command. |
| run process | `giulia run-tests`, which the server starts for each request that must run a test. It maps the code file and fills a program table. |
| copy | One for each test, made with `fork`. |
| program that runs | `giulia run <branch>`. The process of the command runs the program itself. The server sends it each change of the branch. |
| executable | a file that `giulia build` writes: the small run process with one program behind its end. It runs without a server, a store, LLVM and SQLite. |

The server starts with `julia --threads=auto --project=<giulia> -m Giulia <folder of the store>`. Without `--threads=auto`,
it uses one processor for the checks and the machine code. It builds `giulia` with the C
compiler of the machine and puts it into the folder of the store. A command that has the hash of the same sources
stays.

### The server that is written in the language

The folder `server/` has a second server, which is in work. The agents do not use it yet. It is a program of the language: the files that
`server/groups` names, in `compiler/` and `server/`. For the tests, `julia --project --threads auto server/build.jl` builds it into the folder `build/`:
the executable `giulia`, the folder `seed/` with its machine code, and the folder `tools/` with the tools of an agent. `giulia start <folder>` opens the
store in a folder.

A clone starts it without Julia, from the seed in the folder `seed/` of the repository
([decision 82](design-decisions.md#82-a-clone-compiles-its-server-until-the-compiler-gives-its-own-code)):

```
sh runtime/compile.sh giulia
./giulia start store &
```

- `runtime/Server.c` takes the code from the folder `server` of the store, and else from the folder `seed` beside the program `giulia`. The first start of
  a clone compiles the server from the source of the clone, until the compiler gives its own code. `giulia write-seed` writes a new seed
  ([The seed and the start of a clone](#the-seed-and-the-start-of-a-clone)).
- `giulia build <branch> <function> <file>` writes an executable, which runs one function of a program without the server
  ([An executable](#an-executable)).

- `runtime/Server.c` loads the machine code, and calls `make_state` one time and then `advance` again and again. Each call of `advance`
  waits for one event with `epoll`.
- Each request gets a process of its own, which is a copy of the server or of the holder of its branch. A fault in a request ends only this process, and the server
  sends its reason to the agent, also for a `SIGKILL` of the system. When an agent does not wait for its answer, the server ends the process.
- The server itself keeps only the numbers of some files in its state, and the table of its holders in a file in memory. It gives the files of a request
  to `epoll`, which gives them back with the event. The runtime starts the memory of the server again at each event (`start_run` in `runtime/Machine.c`), so nothing else lives from one
  event to the next.
- A holder is a copy of the server, with the name `holder`, that keeps the newest program of a branch in memory (`server/Holder.gl`,
  [decision 94](design-decisions.md#94-a-holder-keeps-the-newest-program-of-a-branch)). The server reads the command and the branch of a request with `MSG_PEEK`, and gives the
  connection to the holder of the branch through a socket pair with `SCM_RIGHTS`. The reads `show`, `test`, `uses`, `list`, `compare`, `explain` and `save`,
  the edits, `merge` for its target, `start`, and `evaluate` and `update` for the branch of its instance go to a holder. Each other command, and `run`, goes to a copy of the server. A holder makes a copy for each
  request with `clone(CLONE_PARENT)`, so the server is the parent of the copy and watches it as each request. A plan moves the reads into the holder itself.
- The copy of an edit that wrote the new program of its branch makes a copy of itself as the next holder, and the server ends the old one with the message
  `END`. First the copy takes the written program as the one in the store (`keep_written_parts!` in `server/StoreWrite.gl`), because the answer of the edit
  reads the program before the edit.
- A holder keeps no connection to the store. It closes its connection after it read its program, and the copy of an edit that becomes the next holder
  closes its own first. Each copy connects again. A copy takes the program of its holder only when the branch still has it with its newest check, and no
  `collect` changed the store since (the list `LIST_COLLECTS`). Else it reads from the store, and the server ends the holder. An answer that the memory numbered above `NEW_ANSWER` gets the number of its text when the store got
  the text since (`take_new_text_numbers!` in `server/ProgramStore.gl`), as in a new request.
- A holder ends after 10 minutes without a request, and the holder that waited longest ends when a new one would be one more than 8. The variables
  `GIULIA_HOLDERS` and `GIULIA_HOLDER_PAUSE` (in seconds) change the two numbers, and `GIULIA_HOLDERS=0` gives no holders.
- The process of a request opens the store, and reads a thing or a question the first time that the compiler asks for it
  (`server/StoredThing.gl`, `server/StoredQuestion.gl`). The server in Julia has the same functions in `compiler/NoStore.gl`, which read memory.
- An edit writes its program, the check of the program and the move of the branch in one transaction (`server/StoreWrite.gl`). When another
  agent moved the branch first, the request merges its edit into the new program and writes again ([decision 77](design-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store)).
- A check names its compiler. A request that opens a program with another compiler checks it again ([decision 78](design-decisions.md#78-a-check-is-apart-from-its-program)).
- The keeper is a copy of the server that holds the store open. After each pause of 10 s it brings the log of SQLite into the database (`server/Keeper.gl`).
  When the keeper ends, the requests go on, and the last process that closes the store brings the log into the database.
- The environment variable `GIULIA_SEED` is for the tests: with it, the random keys and numbers of an edit are the same as those of the server in Julia. The seed
  of an edit is the variable plus the count of the programs that the store made, with those that `collect` deleted.

- The server opens the newest LLVM of the system with `RTLD_GLOBAL` before it makes copies, so its copies share it (`server/Llvm.gl`). A request that needs
  machine code makes a copy of itself for each processor, and each copy compiles a share of the functions (`server/Code.gl`). The blocks go into the code
  file behind the last one. The key of a block is the answer `ASK_CODE` of its slot, with the machine: the version of LLVM, the processor, the run process and
  the files that make a block.
- A copy of the request runs the tests with `giulia run-tests`, so a fault in the run ends only the copy, and the answer of the edit says why under `tests`
  (`server/TestRun.gl`). A result of a test that passed or failed holds for the answers `ASK_CODE` of the functions that ran.
- When a request opens a program, it compares the version of each library of C with the file of now. A new version gives the program a check of its own
  (`server/Library.gl`).
- `uses`, `list` and `compare` read the things of the programs from the store (`server/QueryAnswer.gl`). `merge` finds the bases with a recursive query of
  SQLite, and merges the things that changed since them (`server/MergeAnswer.gl`).
- The request of `run` stays with its client. It waits with `poll` for the client and for a change of the file `news`, and sends each new program of the
  branch. A request that adds or moves a branch writes one byte into `news` after its commit. A copy of the request makes each message, so a fault in it
  gives a refused line, and the program runs on. A run holds a shared lock of a file for its branch in `runs/`, so `delete-branch` refuses while a program
  runs with the branch (`server/ProgramRun.gl`, [decision 79](design-decisions.md#79-a-program-that-runs-learns-of-a-new-program-from-a-file)).
- `explain` makes the traced code of the functions that changed, and runs `giulia compare-test-runs` (`server/Explanation.gl`).
- `start` makes an instance in a copy of the holder of its branch. The program of the instance is a merge of the program of the branch with the program
  of the branch `tools`, which the store keeps on no branch (`server/Tools.gl`). A store gets the branch `tools` at the first start of an instance, from
  the files that `tools/groups` beside the executable names. The copy starts `giulia run-instance` with `CLONE_PARENT`, so the server is its parent,
  and gives the server its process and the end of a pair of sockets with the message `MESSAGE_INSTANCE`. The server keeps a row with the state
  `ROW_INSTANCE` in the table of the holders, which does not count in their number. The first request of the instance sets its variable `program`.
  The server sends `END` on the pair after one hour without a request
  (`GIULIA_INSTANCE_PAUSE`, in seconds), and deletes the socket file `instances/<name>` when each process of the instance closed its end of the pair.
  `evaluate` asks the instance for the types of its variables, puts the long number of its thing in the place of each name in the code, compiles the
  request with the program of the instance, and sends the code on the same connection. While the code runs, it can send questions on this
  connection: the words of a command. The copy answers a read in a copy of itself with a connection of its own to the store, so a refused command ends
  only that copy, and it makes an edit itself, in the program that the branch had at the start of the request (`RequestEdit` in
  `server/OpenProgram.gl`). When the code of a request with an edit ended well, the copy stores the edit with `store_edit!`, as `set` does, and says
  `keep` or `drop` to the instance, which waits for the word with its backup (`server/Tools.gl`, `server/EditAnswer.gl`). `update` walks the type of each variable in the program of the
  instance and in the merge of the newest one with the tools, runs `GC.gc()` in the instance, and then gives it the number of this merge. `forget`, `stop` and `instances`
  go to a copy of the server.
  `delete-branch` stops each instance of the branch through its socket file (`server/Instance.gl`).
- `save` reads the folder with `opendir` and `readdir`, and writes only the files that changed. A lock of the file `saves` in the store lets one save at
  a time write (`server/SaveAnswer.gl`).
- `load` runs `git rev-parse` and `git rev-list`, and reads the objects through one process of `git cat-file --batch`. Each new commit gets its program in
  a copy of the request, in a transaction of its own (`server/LoadAnswer.gl`). So the memory of the commit goes back at the end of the copy, as a whole and
  without a search. It gives back to the request what the next commit needs: the last program, its files, and the hashes of the objects of git.
- `collect` deletes the programs, contents, blocks and results that the server in Julia deletes (`server/Collect.gl`). The table `code_file` has the number
  of the code file: `code-1`, `code-2`, and so on. When a block went away, `collect` writes the blocks that stay into a new file. A request holds a shared
  lock of the file of its blocks until its end, and `collect` deletes an older file only when nobody holds its lock. A program that runs takes a new file
  with the next program of its branch ([decision 80](design-decisions.md#80-the-code-file-has-a-number-and-collect-writes-a-new-one)).

It now answers `branch`, `delete-branch`, `show`, `test`, `set`, `rename`, `delete`, `move`, `bind`, `merge`, `uses`, `list`, `compare`, `run`,
`explain`, `save`, `load` and `collect`, with the results of the tests.

## The commands

| Command | What it does |
| --- | --- |
| `giulia branch <new branch> <branch>` | makes a branch from another one |
| `giulia show <branch> [<thing>...] [--numbers]` | prints the program or one group as a text, or definitions with their result types and their callers; with `--numbers`, each definition and each field has its number |
| `giulia uses <branch> <thing>... [--in <group>...]` | gives each definition that uses a thing, with the lines of the uses |
| `giulia list <branch> [<text>] [--in <group>...]` | gives the groups, the definitions of some groups, or the definitions that contain a text |
| `giulia compare <branch> <branch>` | gives what the second branch has in another way than the first one, with the lines that changed |
| `giulia set <branch> --from <program> [<group>]` | puts the definitions of the input into a branch; new ones go to the end of the group |
| `giulia set <branch> --from <program> [<group>] --whole` | the same, but the input is the whole program or the whole group, so a definition that is not in it is deleted |
| `giulia rename <branch> --from <program> <thing> <name>` | gives a thing another name |
| `giulia move <branch> --from <program> <thing> <group> [<thing>]` | puts a thing at the end of a group, or behind another thing |
| `giulia delete <branch> --from <program> <thing>` | removes a thing; a function goes with its methods |
| `giulia bind <branch> --from <program> <thing> <thing>` | lets each use of the first thing mean the second one |
| `giulia delete-branch <branch>` | removes a branch, when no program runs with it, and stops its instances |
| `giulia test <branch>` | gives the result of each test, and says what compiled and what ran |
| `giulia explain <branch> <test>` | says why a test does not pass |
| `giulia run <branch> [<milliseconds>]` | runs the program until the command ends, and prints each state and each edit that it takes |
| `giulia merge <from> <into> [<thing>...] [-]` | brings the edits of one branch into another one |
| `giulia save <branch> <folder>` | writes the program as files into a folder of a git repository |
| `giulia load <folder> <branch> [<commit>]` | lets a branch have the program of a commit, which is `HEAD` when the command names none |
| `giulia collect` | deletes what no branch, no file in git and no process needs |
| `giulia write-seed <branch> <folder>` | writes the seed of a branch into a folder; only the server in the language |
| `giulia build <branch> <function> <file>` | writes a file that runs a function with the arguments of its command line; only the server in the language |

`--from` is the number of the program in which the agent read the names and the text. Each answer has this number. When the branch has
a newer program, the server makes the edit in the older one and merges it into the newer one ([Many agents](#many-agents)). The older program must be in the
history of the branch. When another agent changed the same part of a definition, the edit is refused and changes nothing, and the answer has both versions:

```
{"program": 14, "conflicts": [{"slot": "wrap(Int)", "part": "content", "from": "function wrap…", "into": "function wrap…"}]}
```

`from` is what the request wants, and `into` is what program 14 has. Both texts have the names of program 14, so the agent can change one of them and send it with
`--from 14`. `null` is a definition that is deleted. When an edit gives more than one thing the same name, the answer lists them under `same_names`.

An answer is JSON, but a whole program, a group and the help are text. The exit code is 0 when the request is good and each
test passes, 1 when something is wrong in the request or in the program, and 100 when there is no answer.

### The queries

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
  call with an error counts for each method, because the checker does not know which one it means. When a name means more than one thing, the answer has an entry for each one. Under `unbound` are
  the definitions where the same name has no thing yet.
- **`list`** with a text searches the definitions with their comments, and the comments of the groups. The text is a part of one line.
- **`compare`** says for each thing one of these: `added` and `removed`, with the whole text; `changed`, with the lines; `bound`, when the text is equal and a name in it means another thing;
  `renamed`, `moved` and `renumbered`. `line` is the line in the first branch. The definitions that only use a renamed thing are not in the answer. A removed
  thing has the name of the first branch.
- **The limit.** The entries of an answer of `uses`, `list` and `compare` have at most 10,000 characters together. `left_out` is the number of the entries that did not fit, and `--all` gives
  each entry. `show` has no limit, because an agent changes its text and sends it back.

The queries are functions of the compiler, in [Query.gl](../../compiler/Query.gl). They read the things of the program and their uses, so no query reads a text to find a name.

### The edits by text

`set`, `delete`, `bind` and `merge` store the program and then run the tests that the edit reaches. So the agent needs no other request for their results:

```
giulia set main --from 2 < new-text      # a `wrap` with another limit
{"program": 3, "changes": [{"slot": "wrap(Int)", "change": "changed", "result": {"old": "Int", "new": "Int"}}], "errors": [], "blocked_count": 0,
 "tests": {"passed": 3, "problems": [{"test": "test_advance()", "outcome": "failed", "signal": 0, "used": ["advance(State)", "test_advance()", "wrap(Int)"]}],
 "blocked": [], "compiled_count": 3, "ran_count": 3}}
```

The changes come in the order of their slots. Two changes with one slot, such as a method that went away and a new one, come in the order of the long numbers of their
things, so each server gives the same answer. `compiled_count` and `ran_count` are numbers, because an agent seldom needs the names. `giulia test` gives them. `rename` and `move` run no test, because they change no
result. A new name can make a function a test, such as `test_wrap` for `check_wrap`, and `giulia test` then runs it. The exit code is 0 when the edit is stored, also when a test does not pass. When an agent ends the command in a test, the edit stays.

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

- **With a group,** the text is about this group only, and has no line of a group. `show main motion.gl` prints such a text. With `--whole`, the other groups do not change, and a function
  stays when it has a method in one of them.
- **A whole text is refused** when it is empty, or when it is a whole program without the line of a group. So a lost text deletes no program. The line of a group with nothing below it empties this group.
- **The numbers.** `show --numbers` prints the form of the files in git. A definition in such a text that has another name is still the same thing, with the same uses.
  Without its number, it is a new thing, and the old one is deleted.
- **A text gives each thing one name.** `set` refuses a text that gives one thing two names, or that gives one name to two things. A number behind the name tells which one is meant.

[WholeText.gl](../../compiler/WholeText.gl) splits the text into its groups, and does what only a whole text does. The rest is the work of the binder.

[The tools of an agent](agent-tools.md) says how the queries, the edits and the results of the tests fit together in the work of an agent, and how
the instances and the code that changes the program fit to them.

## Things, names and places

A program is a set of things. A **thing** is a struct, a field, a function, a method of a function, a constant or a group. It has a
**long number** that never changes, such as `~k3f9a2m7qd`, and up to four parts. Each part has versions of its own:

| Part | What it is |
| --- | --- |
| name | one text. A method has none, because its function has it. |
| place | a group, and a key in it. A field has none. |
| content | the text of the definition, with the long numbers of things in the place of their names. A field has none. |
| number | a small one, such as 412, that an agent can write behind the name: `wrap₄₁₂`. A method has none, because its function has it. |

```julia
function var"~k3f9a2m7qd"(position::Int)            # the content of the method `wrap(Int)`
    if position < var"~m4t8x2c6wz"                  # the constant `LIMIT`
```

- **A name is read one time,** when a text comes in. The binder finds the thing that each name means, and writes its long number. So a new name
  changes only the thing that has it. The compiler reads contents, so it sees no name of the program.
- **A use that no thing fits** keeps its name, and its definition has an error. It gets its number as soon as exactly one thing has this name.
- **A deleted thing** stays an error in each use, also when another thing gets its name. `giulia bind` gives these uses the other thing.
- **The field of a use** depends on the type of its object. So the compiler checks the function first, and then the binder writes the number of
  the field. The number stays when the object gets another type, and then the use has an error.
- **What an agent sees** has names. A name has its number, as in `wrap₄₁₂`, only when the name alone does not lead back to the same thing: more than one
  thing has it, a variable hides it, the object of a field has another type, or the thing is deleted. An agent can always write the number. No long number
  is in an answer.
- **A use needs the name and the number of one thing.** `warp₄₁₂` is an error when 412 is `wrap`. In a definition, another name before the number is a new name.
- **The numbers of a store** come from one counter, so no two things of a store have the same one, and the number of a thing stays. Two stores can give one
  number to two things. When a merge brings these together, the one of the source gets a new number. Two branches can also make one group, such as
  `motion.gl`, and each gives it a number of its own. A merge then takes one of them.
- **A group** is a list of things, with a name such as `motion.gl` or `model/motion.gl`, and a comment. The name always ends in `.gl`. New things without a group go into `main.gl`. A
  new method goes to its function.
- **A key** is a text of letters and digits, and the order of the keys is the order of the things. Between two keys there is always another
  one, so a thing that moves changes no other thing.

## The way of an edit

```
text ── Binder ──> contents with numbers ── Store ──> a new program, and the branch moves
                                               │
                                           Questions ──> types, or errors, and the text for LLVM
                                               │
                                        CheckedProgram ──> the key
                                               │  the store has no code with this key
                                              Code ──> Llvm ──> CodeBlock ──> the code file
                                                                                  │
                                          TestResults ── no kept result ──> TestRun ──> the result
```

| File | What it does |
| --- | --- |
| [Definition.jl](../../src/Definition.jl), [Reader.jl](../../src/Reader.jl) | the head of a definition with its text; reads a text with the compiler, and rejects what is not in the language |
| [Program.jl](../../src/Program.jl) | a set of things with their parts, the check of each definition, and what follows from the checks, such as the functions that can not run |
| [Edit.jl](../../src/Edit.jl) | an edit of a checked program with the binder, and the names in what an agent reads |
| [Questions.jl](../../src/Questions.jl) | the questions of the compiler about a program, and its answers as checks |
| [CheckedProgram.jl](../../src/CheckedProgram.jl) | the checks and the keys of a whole program, and how an edit keeps most of them |
| [Library.jl](../../src/Library.jl) | finds the LLVM and the SQLite library of the system |
| [Llvm.jl](../../src/Llvm.jl) | makes an object file from a text for LLVM |
| [CodeBlock.jl](../../src/CodeBlock.jl) | takes the code and its constants out of the object file, as one block without an address |
| [Code.jl](../../src/Code.jl) | makes the code that the store does not have, on all processors, and puts each block into the code file, one time for each key |
| [Database.jl](../../src/Database.jl) | a thin layer over the SQLite library |
| [Store.jl](../../src/Store.jl) | contents, programs and branches |
| [Merge.jl](../../src/Merge.jl) | finds the last common programs of two branches, and gives the merge the parts that differ |
| [TestRun.jl](../../src/TestRun.jl) | starts the run process and reads its answers |
| [TestResults.jl](../../src/TestResults.jl) | keeps the results of tests in the store |
| [ProgramRun.jl](../../src/ProgramRun.jl) | what a program that runs gets at its start and after an edit |
| [Collect.jl](../../src/Collect.jl) | deletes what nobody needs |
| [Save.jl](../../src/Save.jl) | writes the files of a program into a folder of git |
| [Git.jl](../../src/Git.jl), [Load.jl](../../src/Load.jl) | reads commits and files with the command `git`; gives each commit its program |
| [Server.jl](../../src/Server.jl) | the state of each branch in memory, and the socket |
| [Commands.jl](../../src/Commands.jl), [Query.jl](../../src/Query.jl) | the answer to each command; the answers of `uses`, `list` and `compare` |
| [Json.jl](../../src/Json.jl) | writes an answer as JSON |
| [compile.sh](../../runtime/compile.sh) | compiles `giulia`, with the small run process of an executable inside it |
| [Main.c](../../runtime/Main.c) | the start of `giulia` |
| [Process.c](../../runtime/Process.c) | the helpers of each run process: reads, writes, the memory of C, and `fail` |
| [ExecutableMain.c](../../runtime/ExecutableMain.c), [ExecutableBytes.S](../../runtime/ExecutableBytes.S) | the start of the small run process, and its bytes inside `giulia` |
| [Client.c](../../runtime/Client.c) | sends a command and prints the answer |
| [Program.c](../../runtime/Program.c) | maps the code file and holds the program table |
| [Call.c](../../runtime/Call.c) | calls a function on a stack of one size and with a time limit, and continues when the function breaks a limit |
| [Machine.c](../../runtime/Machine.c) | what the code of a program needs from its process: the region of memory, arrays and texts, C functions, and a way to end the run; the pages, the search for free memory, and the check of the memory |
| [TestRun.c](../../runtime/TestRun.c) | runs each test in a copy of the process |
| [FunctionRun.c](../../runtime/FunctionRun.c) | `giulia run-functions`: runs functions that get a text and give a text, for the tests of the compiler |
| [TracedRun.c](../../runtime/TracedRun.c), [Comparison.c](../../runtime/Comparison.c) | `giulia compare-test-runs`: runs a test in two programs side by side, and finds the first call that gives something else |
| [ProgramRun.c](../../runtime/ProgramRun.c) | runs a program, and takes its edits between two steps |
| [InstanceRun.c](../../runtime/InstanceRun.c) | `giulia run-instance`: an instance, which keeps its variables with their types and its region between requests, listens on a socket file and takes one connection at a time, and makes a copy of itself before each request, so a request takes effect completely or not at all; `update` gives it the number of a newer program; `giulia_send_question` and `giulia_read_answer` send a question of the code of a request, and a request with an edit waits for the word `keep` or `drop` |
| [Print.c](../../runtime/Print.c), [Printable.h](../../runtime/Printable.h) | prints the value of a request as `repr` of Julia does, with the characters that `isprint` of Julia accepts |
| [Server.c](../../runtime/Server.c) | loads the code of the server in the language from the store or from a seed, and runs it |
| [Executable.c](../../runtime/Executable.c) | finds a program behind the end of its own file, and runs it with the arguments of the command line |

## The compiler

The folder [compiler/](../../compiler/) holds the compiler. It is written in its own language, so its files end in `.gl`, and it uses only the parts of Julia
that section 4 of [its plan](../../plan/pending/the-compiler-compiles-itself.md) lists. It compiles itself.

It answers questions about one program. A question has a kind and a name, and its answer is a text:

```
ASK_SOURCE ──> ASK_TREE ──> ASK_LAYOUT ──┐
                   │                     ├──> ASK_FUNCTION <──> ASK_RESULT_TYPE
                   ├─────────────────────┘      │      │
                   v                            │      │
ASK_METHODS ──> ASK_SELECTION ──────────────────┘      ├──> ASK_COPY ──> ASK_CODE
ASK_SETTING ───────────────────────────────────────────┘                    │
ASK_LIBRARY ────────────────────────────────────────────────────────────────┘
```

| Kind | Answer |
| --- | --- |
| `ASK_SOURCE`, `ASK_METHODS` | the text in a slot; the slots with a name. Both are inputs. |
| `ASK_NAME`, `ASK_CONSTANTS` | the name of a thing; the constants with a name. Both are inputs, and only two answers read them: the use of a field that has no number yet, and the code of a function of C, because a declaration about it is a name. |
| `ASK_NAME_ROLE` | what a name says to each other answer: if the program has the thing, and if it is the name of a test. Most new names change nothing here. |
| `ASK_SETTING`, `ASK_LIBRARY` | a setting of the compiler; the version of a library of C. Both are inputs. |
| `ASK_TREE` | the definition in a slot, without comments and places |
| `ASK_LAYOUT` | the fields of a struct and its type in LLVM, or its errors |
| `ASK_FUNCTION` | the result type, the called slots and the parts of the code of a function, or its errors |
| `ASK_RESULT_TYPE` | only the type that a function gives |
| `ASK_SELECTION` | the methods that fit the slot of a call best, such as `width(Label)`: one method that wins, none when no method fits, or two and more without a winner. A call asks it only when no method has its exact types, so a new method changes only the calls where it wins. |
| `ASK_COPY` | for a small function the answer of `ASK_FUNCTION`, and for each other function an empty text |
| `ASK_CODE` | the whole text for LLVM of a function, with the copies of the small functions that it calls |
| `ASK_TRACED_CODE` | the text of a function for the report of a fault, which tells each call and each write |
| `ASK_CALLER` | the text for LLVM of the code that calls a function of a signature from outside |
| `ASK_REQUEST` | the answer about the code of a request of an instance: the variables that it gets and gives back, its value with the description of its type for the print, the offsets in its blocks, and its text for LLVM, or its errors |
| `ASK_COMPILER_PART`, `ASK_COMPILER_PARTS` | the version of one function of the compiler, which is an input; the versions of a set of them |

Each answer has a record: the questions that it read, with their answers. `ask` writes it. After an edit,
`update_program!` marks what the edit can reach, and computes again only an answer whose record does not fit. The state of each question, such as
`STATE_MARKED`, is one byte in one list of the program, `states`. So the marks of an edit in a copy of a process write few pages of memory.

| File | What it does |
| --- | --- |
| [Text.gl](../../compiler/Text.gl), [TextTable.gl](../../compiler/TextTable.gl) | texts as bytes; a table that gives each text a number |
| [FixedNames.gl](../../compiler/FixedNames.gl), [JuliaNames.gl](../../compiler/JuliaNames.gl) | the names that the compiler knows; the names that Julia has already |
| [Token.gl](../../compiler/Token.gl), [Node.gl](../../compiler/Node.gl), [Parser.gl](../../compiler/Parser.gl) | a text to tokens; a tree and its text; tokens to trees |
| [Reader.gl](../../compiler/Reader.gl), [Note.gl](../../compiler/Note.gl) | the rules of one definition alone; the comments and the spelling of the numbers, which stand beside the tree |
| [Printer.gl](../../compiler/Printer.gl) | a tree and its notes to a text. It decides each line end and each space of a content. |
| [Thing.gl](../../compiler/Thing.gl), [Use.gl](../../compiler/Use.gl), [Place.gl](../../compiler/Place.gl) | the things of a program with their parts, and which thing uses which other one; the uses in a tree; the keys of the places |
| [Binder.gl](../../compiler/Binder.gl), [Edit.gl](../../compiler/Edit.gl) | puts a text into a program; the edits without a text, such as another name |
| [ShownText.gl](../../compiler/ShownText.gl) | the names that an agent sees |
| [SavedText.gl](../../compiler/SavedText.gl), [Load.gl](../../compiler/Load.gl) | the text of each thing and of each group, for an agent and for git, which is made again only when a part of it changed; the way back from the files to the things |
| [WholeText.gl](../../compiler/WholeText.gl) | the text of a whole program with a line for each group, and the edit that makes the program equal to such a text |
| [Query.gl](../../compiler/Query.gl) | where a thing is used, what the groups hold, where a text stands, and which lines of a text are new |
| [Merge.gl](../../compiler/Merge.gl) | brings the edits of one program into another one: of a branch, or of a request that names an older program |
| [Question.gl](../../compiler/Question.gl), [Field.gl](../../compiler/Field.gl) | the questions, the records, and the way of an edit; the parts of an answer |
| [Layout.gl](../../compiler/Layout.gl), [Checker.gl](../../compiler/Checker.gl) | the answers about structs, abstract types and the types of a function |
| [Subtype.gl](../../compiler/Subtype.gl), [Selection.gl](../../compiler/Selection.gl) | the open types, the boxes and the rule of the subtypes; the method that a call with exact types calls |
| [LlvmText.gl](../../compiler/LlvmText.gl), [LlvmOperation.gl](../../compiler/LlvmOperation.gl), [CFunction.gl](../../compiler/CFunction.gl) | the code of statements and calls; of operators and functions of the language; of C functions |
| [Description.gl](../../compiler/Description.gl) | the description of a type: its kind, its size, the place of each pointer in it, and the abstract types above it |
| [LlvmHelper.gl](../../compiler/LlvmHelper.gl), [CodeText.gl](../../compiler/CodeText.gl) | the code that each function can use, such as the check of an index; the whole text of a function, with its copies |
| [Request.gl](../../compiler/Request.gl) | a request of an instance as a function: its reader, its check, its blocks in memory, and the description of a type for the print |

The Julia package runs the compiler as machine code:

```
when Julia builds the package:   compiler/ ──> CompilerInJulia ──> CompilerCode ──> the machine code of the compiler
                                                                                             │
when the package runs:           the server ──> Reader, Questions, CheckedProgram ──> Compiler
```

| File | What it does |
| --- | --- |
| [CompilerInJulia.jl](../../src/CompilerInJulia.jl) | the source of the compiler as Julia functions, which run only to compile the compiler |
| [CompilerCode.jl](../../src/CompilerCode.jl) | compiles the compiler, with Julia or with its own machine code. The result runs on each x86-64 processor. |
| [Compiler.jl](../../src/Compiler.jl) | a Julia function for each function of the compiler, which calls the machine code |
| [CompilerMemory.jl](../../src/CompilerMemory.jl) | the regions of memory of the compiler, and its structs, arrays and texts as Julia sees them |
| [CompilerMachine.c](../../src/CompilerMachine.c) | calls the compiler, and gives a fault of it as an error |
| [Explanation.jl](../../src/Explanation.jl) | the command `giulia explain` |

Each function of the compiler marks its slot when it starts, as each function of a program. The compiler reads these marks
as an array, and so it knows which of its functions an answer used. The marks are in one place, so the compiler does the work of
one task at a time. The questions about a program have a region of memory, which grows with each edit. When it has two times the size of
the first check and 256 MB more, the questions start again in a new region.

## The language

A program has structs, functions and constants. The language has structs that can change, texts, arrays, five types of numbers, loops,
calls of C, and `error`. Section 4 of [the plan of the compiler](../../plan/pending/the-compiler-compiles-itself.md) has the table.
Each program that the compiler accepts gives the result of stock Julia, also when the run ends with an error.

The language also has abstract types, `Any`, `Union{...}` and `nothing`. A value of such an *open* type is an address. A text, an array and a struct that
can change are addresses already. A number, a `Bool`, a type and a struct that can not change get a *box*: a value of its own with the type before it. `nothing`
is a constant in the code of each function that uses it. The checker knows the type of a variable behind a test: `isa`, `=== nothing`, `!`, `&&`, `||` and a
guard such as `x isa Label || return 0`. An operation, a field and a call need a value of an exact type. A call with exact types calls the method that
accepts the fewest types, and the compiler selects it ([decision 101](design-decisions.md#101-a-call-with-exact-types-gets-its-method-from-the-compiler)).

An error belongs to one definition. A definition that needs one with an error is *blocked*: it has no error
of its own, and it can not run.

## The check after an edit

The server keeps the checked program of each branch. All branches share the questions of one compiler, which then have the program of
the last edit. The server gives them the things that differ, and the compiler answers again only what these can
reach. It lists the questions that got another answer, and the server visits only these slots. All other functions keep their check and their key.

## The store

The store is a folder with a SQLite database, the code file, the command `giulia` and the socket of the server. One
process at a time can open it.

| Table | What a row is |
| --- | --- |
| `slots` | the number of a slot, such as `~k3f9a2m7qd(Int)`. It is the same in each program and never changes. |
| `contents` | one content, under its hash |
| `programs` | a program, with its parent |
| `origins` | a program, and one program that it was made from: its parent, or the second program of a merge |
| `changes` | what a program changes against its parent: a thing, one of its parts, and the new version of it. This is a name, a place, the hash of a content, or nothing. |
| `branches` | a name, and the program that it points to |
| `saves` | the hash of the files that `giulia save` wrote or that `giulia load` read, and the program that they have |
| `commits` | a commit of git, a folder in its repository, and the program that it has there |
| `code` | a key, and the place, the size and the hash of its block in the code file |
| `libraries` | the path of a C library, the size and the time of its file, and its version, which is the hash of the file. A request that computes a version keeps it in memory, and writes it at the end of its next transaction that writes. So a request reads the file of a library again only when its size or its time changed. |
| `test_runs` | the key of a test, and one set of slots that ran for it |
| `results` | one such set, a hash of the keys in these slots and of the run process, and the outcome |

When the store opens, it removes each block whose bytes do not have their hash. The compiler makes such a
block again. The store has a number for its form. A server refuses a store with another number, because there is no
way yet to change an old store into the new form.

A program can come from any other one: the store reads only the parts that changed between the two. The two programs share all other parts in memory.

## Many agents

Each request has a task of its own. A task holds the one lock of the server while it reads or writes the store or the
states of the branches. An edit of a program with 10,000 functions holds it for 0.3 ms. A task does not hold the lock
during the three long works:

- **The check of a program** starts from the state of the branch before the edit.
- **The machine code** is made by one task for each processor. Such a task lets others work after each function, so a
  large compile does not hold a small one. When another request already makes a piece of code, a request waits for it.
- **The tests** run in processes of their own.

A merge compares each part of each thing with the last common programs. So one agent can rename a struct while another one adds a field. When both changed one
part, the merge is refused, and the answer has both versions.

Two agents can edit one branch. When one of them was faster, the server merges the edit of the other one, which names an older program. The older program is then the
one common program:

```
program 12 ── the request ──> program 12 with the edit        (not in the store)
    │                                  │
    └── the edits of others ──> program 14 ── merge ──> program 15, made from 14
```

A request takes effect completely, or not at all. So the merge of a request refuses some edits that a merge of two branches takes:

| What both did | `giulia merge` | an edit of an older program |
| --- | --- | --- |
| both changed the name or the content of a thing | refused | refused |
| both made a thing with the same name | both stay, and the answer lists them | the same |
| one deleted a thing, the other one wrote a new use of it | the use has an error | the same |
| both moved a thing, or changed the comment of a group | the version of the second branch holds | refused |
| one changed the name or the place of a thing, the other one deleted it | the thing stays deleted | refused |
| one deleted a function or a group, the other one put something into it | it stays | refused |
| a use got its thing by itself, because now one thing has the name | no change | no change |

## A program in git

A program goes into git as a few kinds of files. `giulia save` writes them, and the agent commits them with `git`.

| File | What it has |
| --- | --- |
| `motion.gl` | the text of the group `motion.gl`, in the order of its things. Each definition and each field has its number. A use has one only when `giulia show` writes it too. |
| `numbers` | the long number of each thing, so that another store has the same things |
| `hash` | the hash of all other files. `sha256sum model/*.gl *.gl numbers \| sort -k 2 \| sha256sum` gives it too, with the order of the bytes. |

```julia
# motion.gl
function wrap₄₁₂(position::Int)
    return rem(position, LIMIT)
end
```

```
# numbers
12 h5n2r9v3bk
50 a7w3k9p2ds motion.gl
412 k3f9a2m7qd
412(Int) p8w4c6t1xz
```

- **The files say all about a program** but the keys of the places.
- **The line `function wrap₄₁₂ end`** is in a file only when the function has a comment or no method, or when it does not stand directly before its first method in the
  order of the files. Otherwise its place is there.
- **Two groups with one name** have their numbers in the names of their files, as in `motion₅₀.gl`.
- **Git stops at each merge where both sides changed the program,** because both changed the line in `hash`. So git never puts two texts together in a way that gives a name
  another meaning. `giulia merge` makes this merge.
- **A save writes only files with another text,** and deletes the files of groups that went away. After an edit of one definition these are the file of its group and `hash`.
- **A save does not destroy the work of a person.** It is refused when the folder has files that no save wrote, or that changed after the save. When `hash` has the marks of a conflict, git
  has both versions, so the save writes over the files.
- **The compiler keeps the text of each thing** with the names that are in it. So a save after one edit prints one definition. In a program of 10,000 functions, it needs 27 ms.

`giulia load` goes the other way. When `git merge` stops, an agent brings both programs together in the store:

```
git merge other                        # stops at the file `hash`
store/giulia load . theirs MERGE_HEAD  # a new branch with the program of the other side
store/giulia merge theirs main
store/giulia save main .
git add -A && git commit
```

- **Each commit gets a program in the store,** made from those of its parents. So `giulia merge` finds the last common program, and `giulia explain` finds the edit that broke a test.
- **A commit can have a program that the store has already,** because it saved it. This is the one with the same hash that was made from the programs of all parents.
- **Only the files that differ are read.** Then the compiler prints the new program, and compares its files with those of the commit. When another file differs, because a name in it
  means another thing now, the load reads this file too. So each load ends with equal files, or it is refused.
- **A thing that did not move keeps its place.** The files have only the order. The load keeps the keys of the longest list of things in the right order, and the others get new
  ones.
- **A branch loses no edit.** It gets the program of the commit only when this has all edits of the branch. Otherwise the load is refused, and the agent loads the commit into another
  branch.
- **A commit whose files do not fit to `hash`** has no program, because somebody changed them by hand. The answer lists it under `skipped`, and the commits behind it are still good.
  When the command asks for this commit, it is refused.

## What `collect` deletes

| What | What stays |
| --- | --- |
| programs | the program of each branch, each program that git has, the program of each instance with the program of the branch from which it was made, and each program from which a merge of two of these can start. The changes of a program that goes are joined with those of the next one. |
| contents | those of these programs |
| machine code | the code of each function in the program of a branch or of an instance, and of each C function and the description of each type that it needs, for each machine; the code that calls a test or the start function of an executable; and all code that a process can call |
| results | each result that holds for a test of a branch |

The number of a slot and the number of a program are never used for another one.

The server in the language asks each instance for its program. An instance that runs a request does not answer, so `collect` is refused until the
request ends.

A process can call the code of its program table. The server keeps a list of these uses. A test run gives its code
free at its end. A program that runs answers each message with one byte after it took the new entries of its table.
Then the server gives the code of the old table free. The code file keeps its size, and new code goes into the
first free place that is large enough.

When a server stops, its programs stop too, but each one ends its step first. So each process holds a shared
lock of the code file (`flock`), and a new server waits up to 5 s until nobody has one.

## The machine code

Each function gets the address of the **program table** as a hidden first argument:

- The entry of slot `n` is the address of its function, at `table + 8n`.
- The mark of slot `n` is the byte at `table - n`. A function writes 1 there when it starts.
- A call loads the address from the entry of the slot.

A block starts at a multiple of 64 bytes in the code file. Other programs reach a function through a small
piece of code for its signature, which reads the arguments from memory and writes the result there.

Four more things belong to the code:

- **Copies.** A function holds a copy of each small function that it calls. The copy marks the slot of the small function.
- **The machine.** The entry of slot 0 holds the address of the machine of the process: the room, which is the free part of a page or of the
  region of memory, and some functions, such as the one that gives more memory and the one that ends the run with a reason.
- **Objects.** A struct that can change, an array and a text is the address of its data. The 8 bytes before the data start with the number of the
  type, in 4 bytes. The highest bit of the other 4 bytes says that C saw the address of the value, and the other 31 bits hold the number of
  `objectid`, or 0 ([decision 98](design-decisions.md#98-objectid-gives-a-value-its-number-as-julia-does-from-its-contents-or-from-the-run-at-the-first-ask)). The number of the type is the number of a slot with a name such as `type Vector{Int}`, so it is the same in each program of a store. The elements of an array lie in a
  block of their own. The 8 bytes before the block hold the number of the type of the array as a negative number, and the next 8 bytes how many elements have room.
- **Descriptions.** The entry of the slot of a type is its description: the kind, the size of a value or of one element, the place of each pointer in it, and
  the abstract types above it. A struct that can not change lies inside another value, so it adds its places to those of the value. Its own description is that
  of its box. An abstract type and `Any` have the kind 4, and no value has it. The compiler writes a description as a constant in a text for
  LLVM, so its block is made in the same way as the block of a C function. The search for free memory reads the descriptions, and `isa` reads the
  abstract types ([decision 90](design-decisions.md#90-the-slot-of-a-type-holds-the-description-of-the-type)).
- **Boxes.** A value in a place of an open type is an address with the number of its type before it
  ([decision 100](design-decisions.md#100-a-value-of-an-open-type-is-an-address-and-a-number-gets-a-box)). A box is a value of its own in a page, as a
  struct that can change. `nothing` is a constant outside the pages, and the search does not follow it. A value of `DataType` is the address of the description.
- **C functions.** A C function has a slot, such as `ccall((:strlen, LIBC))`. Its block gives the address of the function.
  The text of this block has the version of the library, so a new library gives it another key.
- **Fixed values.** A `ccall` that gives C the address of a text or of the elements of an array sets the bit of C in the value, so the value does not
  move any more, as in Julia ([decision 96](design-decisions.md#96-a-value-whose-address-c-saw-does-not-move)). A constant text lies in the block of the code, so it gets no bit, and it never
  moves. When C gets an address in another way, for example in a struct, the program calls `fix_address!(x)` before. `free_address!(x)` ends a fix or
  the bit, so the value can move again. Both are functions of the language. The machine keeps a list of the fixed values with a count for each, so two
  fixes need two frees, and `free_address!` of a value without a fix and without the bit ends the run. A search keeps each fixed value alive and at its
  place, and each value with the bit at its place. In stock Julia, both functions only keep the value alive
  ([decision 93](design-decisions.md#93-fix_address-and-free_address-are-functions-that-the-compiler-knows)).

Texts and other constants lie in the block, after the code.

The store keeps the code for two machines. The tests and the programs that run use the code of the processor of this machine. The server in the
language, a seed and an executable use the code of each x86-64 processor
([decision 83](design-decisions.md#83-the-server-and-a-seed-have-the-code-of-each-x86-64-processor)). LLVM makes both from the same text, and the key of a
block holds the machine.

## The memory of a run

A run keeps its structs that can change, its arrays and its texts in a region of memory. The region has the size of the limit of the run: 4 GB, or
less when the request says so. In an executable, it has the size of the memory of the machine, or the half of the addresses that a limit gives
([decision 89](design-decisions.md#89-an-executable-takes-the-half-of-the-addresses-that-a-limit-gives)). The pages also need addresses beside the region:
a sixty-fourth of its size for the marks, and a half for the list of the work of a search. [Machine.c](../../runtime/Machine.c) has two forms of it:

| Run | Where its values lie | When memory becomes free |
| --- | --- | --- |
| a run of `call_function`: a test, a function of `run-functions`, a step of a program that runs, an event of the server in the language, an executable | in pages of 64 KB | a search frees each page without a live value |
| a traced run of `compare-test-runs`, and the compiler in the process of Julia | one after the other | at the end of the run |

The function `allocate` of the machine chooses the form. The code of a program takes memory from the room, from `next` to `end` of the machine, and
calls `allocate` only when the room has no space. So the compiler writes the same code for both forms. A traced run pairs the values of its two runs
by their places, and the compiler in Julia gives its region back as a whole, so no search starts in these runs.

```
pages:   | a  b  c  d  ... free |  e  f  g ... |  h (20 KB, pages of its own) |  free  |  ...
          ^ room: next ... end   (the page of the room)
```

**The pages.** New values lie one after the other in the room of a page. A value larger than 16 KB gets pages of its own. A page is cleared before
its next use, so each part of a value that the code did not write yet is 0. Each run starts with all pages free. After a run, the process keeps
16 MB of pages, and gives the others back to the system. A search gives pages back during the run too, in step 6 below.

**When a search starts.** In `allocate`, so only where the program makes a value: when the run took 256 MB of pages since the last search, or as many
as were alive after it when this is more, and when no free page is left. In a region smaller than 1 GB, a quarter of the region takes the place of the
256 MB, so a move finds free pages. A run that needs less than 256 MB has no search. A program can also start a search with `GC.gc()`, as in Julia.
In a traced run and in the compiler in the process of Julia, `GC.gc()` does nothing, because nothing becomes free during these runs
([decision 95](design-decisions.md#95-gcgc-starts-a-search-and-a-search-gives-free-pages-back-to-the-system)).

**The search** (`search_memory`) first clears 16 KB of the stack below its frame. Its frames lie where a function that returned had its frames, and an
old address there would keep a dead value alive.

1. It reads each word of the stack of the run, from its own frame to the start of the run, and the registers that the callers keep. A word counts
   when it points into a value, with the 8 bytes before the value, or exactly to its end. In a page that got values after the last search, the values
   lie one after the other, so the search walks from the start of the page to the word. In another page, only a value with a mark of the last search
   counts, because a value without one was dead then.
2. It clears the marks of the pages in use, because a page is free only with clear marks. Then it marks these values, each fixed value, and each
   value that a pointer of a marked value names. The description of the type says where the pointers are.
   The 8 bytes before a value tell if it is in the pages, and not its address: an array without room has a block of 16 bytes, so the address of its
   elements is the end of the block, and it can be the end of the used pages. A block of
   elements counts with all its room, because the code can hold the address of the elements without the array. A place behind the last element holds 0,
   or a value that a search kept before.
3. It frees each page without a marked value. A large value frees all its pages.
4. It moves the values of each nearly empty page, with less than half of its bytes alive, into free pages, one after the other. The 8 bytes before an
   old value then hold its new address. A page that a word of the stack points into does not move, so a word of the stack never needs a correction.
   The page of a fixed value or of a value with the bit of C does not move, and for an array also the page of its block of elements, because C keeps
   the address of the elements. A page that the process still shares with a copy of itself, or with the process that it is a copy of, does not move,
   and neither does a page that such a page points into. The search reads which pages are shared from `/proc/self/pagemap`. The page of zeros of the
   kernel, which it maps where the run read memory that it never wrote, does not count
   ([decision 97](design-decisions.md#97-a-search-moves-no-value-out-of-a-page-that-a-copy-of-the-process-shares)).
   A page moves only when its values fit into free memory, and a large value never moves.
5. It corrects each pointer of each marked value, and the elements of each array, to the new address. It writes only where a pointer changes. Then it
   frees the emptied pages.
6. It gives the system back each free page that the run wrote, beyond as many as the run can take until the next search. The pages that stay cost
   only a clear when the run takes them again.

```
before:  page 1 | a . . . . . b |   page 2 | . . c . . . . |   page 3 (a word of the stack points to d) | d . . . |   free
after:   page 1 free             page 2 free                  page 3 | d . . . |                          | a b c |
```

The marks are one bit for each 8 bytes of the region, beside it. A walk over the marks of a page reads 64 bits at a time. The list of the pages, the marks and the lists of the search are mapped without memory
behind them, so a run uses only what it writes ([decision 91](design-decisions.md#91-a-run-keeps-its-values-in-pages-and-a-search-frees-each-page-without-a-live-value),
[decision 92](design-decisions.md#92-a-search-moves-the-values-of-each-nearly-empty-page)).

**The settings of the tests.** [Setup.jl](../../test/Setup.jl) sets three variables for each run process of the tests:

| Variable | What it does |
| --- | --- |
| `GIULIA_SEARCH_EACH=100` | A search after each 100 values, or after as many values as were alive after the last search when this is more. `end` of the machine is then `next`, so each value comes through `allocate`. |
| `GIULIA_MOVE_ALL` | Each search moves the values of each page that can move, also of a page that is not nearly empty. |
| `GIULIA_CHECK_MEMORY` | A free page gets the byte `0xdb` in each place, so a read of it shows. After each call that ends, a check walks through each value that can live: each value of a page that got values after the last search, and each marked value of another page. Each value needs a description that fits it, each array a block that fits it, and each pointer into the pages must name a value that can live. |

## The run of a test

The run process makes a copy of itself for each test, and some copies run at the same time. A test has six
outcomes:

| Outcome | What happened |
| --- | --- |
| `passed`, `failed` | The test gave `true` or `false`. |
| `stack_full` | The program calls too deep. Each test has a stack of 8 MB. |
| `time_over` | The test used more than 1 s of processor time. |
| `stopped` | The program ended its run, such as with `error`, with an index outside of an array, or when a search left no free page in its 4 GB of memory. The answer has the reason. |
| `crashed` | The test ended with a signal. The fault is in the compiler, in the machine or in a C function. |

The marks lie in memory that the copy shares with the run process, so they are known after each outcome.

The store keeps the outcomes `passed` and `failed`. A kept result holds in each program in which the slots that ran
have the same keys. The other outcomes can come from the machine, so these tests run each time. A test that called a C
function also runs each time. But the program can declare that the function depends only on its arguments, with a constant
such as `const LIBC_strlen_is_pure = true`.

## The report of a fault

`giulia explain <branch> <test>` says why a test does not pass:

```json
{"test": "test_advance()", "outcome": "failed", "passed_in": 2,
 "first_difference": {"call": "wrap(7)", "place": "result", "before": "7", "now": "0",
                      "callers": [{"call": "advance(State(5, 2))", "expression": "wrap(state.position + state.speed)"},
                                  {"call": "test_advance()", "expression": "advance(State(5, 2))"}]}}
```

| Field | What it says |
| --- | --- |
| `passed_in` | the number of the last program of the branch where the test passed, or `null` |
| `first_difference` | the first call that gives something else than in that program. `place` is `result`, or a way such as `table.counts[2]` from an argument. |
| `callers` | the calls that wait for it, the innermost one first, with the expression that each one computes. The list ends after some calls, and `more_callers` is the number of the others. |
| `ended` | where the run ended, when it gave no result, with the reason |
| `last_calls` | the calls of the test itself with their results, when no call in the test differs or the test never passed |
| `note` | why there is no difference, such as a C function that can give something else each time |

The server finds the last program where the test passed in the history of the branch. It uses the kept results, and it runs the test where
there is none. Then the process `giulia compare-test-runs` runs the test in both programs side by side. Each run has a stack, a program
table and memory of its own.

```
     the last program where the test passed          the program of now
     ───────────────────────────────────────         ──────────────────
     normal code                                     normal code
     a call of a changed function starts     <──>    the same call starts: are the arguments equal?
       traced code                                     traced code
     the call ends                           <──>    the call ends: are the result and the written places equal?
```

- **Traced code** is code that tells the process the start and the end of each call, each place that it writes, and the number of the
  expression that it computes. It holds no copy of a small function. The compiler makes it only for a report. When the test gave `false`,
  only the changed functions, those that call them and those that they call need it. A run that gives no result can end in each
  function, so then each function that ran needs it.
- **Two tables.** The functions outside of the changed calls use normal code. A changed call and all calls in it use traced code.
  Their memory comes from a region of its own, so all other objects have the same place in both runs.
- **Partners.** An object of a changed call gets a partner in the other run when the comparison reaches it for the first time.
- **When two runs do not do the same**, each one goes on to the end of the innermost common call. If this call gives the same, the
  difference has no effect.
- **The second pass** uses all traced code, stops at the call that the first pass found, and writes down the calls that wait there.
- **A run without an end** stops when it uses much more time or memory than the old run until the same call.

## A program that runs

`make_state()` gives the first state, and each step gives the state to `advance` and gets the next one. A step starts
100 ms after the one before it, or after the pause that the agent gives; 0 is full speed. The process prints one line
of JSON for each of these events:

```
{"program": 2, "changed": ["advance(State)", "make_state()", "wrap(Int)"]}
{"step": 0, "state": {"position": 0, "speed": 2}}
{"step": 1, "state": {"position": 2, "speed": 2}}
{"program": 3, "changed": ["wrap(Int)"]}                     it took an edit; an empty list is an edit that it does not use
{"program": 4, "refused": "State, or a struct in it, changed; the program runs with the old one"}
{"step": 2, "fault": "stack_full"}                           it waits for an edit, and then it does step 2 again
{"step": 2, "fault": "stopped", "reason": "…"}               the same, for a program that ended its run
```

The state holds numbers, `Bool` values and structs of them that can not change. The memory of a step is free after it.

After an edit, the server compares the newest program of the branch with the one that the program that runs
has. When they differ, it compiles what `advance` reaches and sends the entries of the table that changed, with the
line to print. So the agent that edits does not wait for the programs. A program takes also an edit whose tests fail.
To give it only good code, let it follow a branch of its own, and merge into this branch after the tests pass.

A program refuses an edit when `advance` has an error, when it is missing or gives another type, or when a struct in
the state changed. It takes a new name of a struct or of a field, and prints the state with the names of its start. It stops when the command ends, when the server stops, or with exit code 1 when `make_state`
breaks a limit.

The process maps a range of 64 GB of addresses for the code file, so it sees code that comes later. One program has
0.12 MB of memory of its own, and 0.20 MB when the program has 10,000 functions.

## The seed and the start of a clone

The server in the language is a program of the language. So a machine needs its machine code before it can compile anything. The folder
[seed/](../../seed/) of the repository holds this code. A seed is three files
([decision 81](design-decisions.md#81-a-seed-is-the-code-of-a-server-with-the-slots-of-the-store-that-wrote-it)):

| File | What it holds |
| --- | --- |
| `code` | a block for each function that `make_state()` and `advance` reach, in the order of their slots |
| `table` | the header, and the slot and the place of each block |
| `source` | the hash of the program, of the compiler and machine that made the code, and of the code that makes a block. Then a line for each function of the compiler: its name as `show` writes it, and the hash of its text for LLVM. |

A block holds the numbers of the slots that it calls. So a seed keeps the numbers of the store that wrote it, and its server has a program table of its own.

**The first start of a clone** goes in rounds ([decision 82](design-decisions.md#82-a-clone-compiles-its-server-until-the-compiler-gives-its-own-code)):

1. `runtime/Server.c` finds no folder `server` in the store, so it loads the seed beside the program `giulia`.
2. The folder of the program has `server/groups`. A copy of the server gives the branch `server` the files that this list names. It writes the code of
   this branch into the folder `server` of the store (`server/Seed.gl`).
3. The server starts again with this code. When the compiler that made the code has another hash than the new compiler, the new one compiles the branch again.
4. When the result has the bytes of the code before it, the server is ready. Else it starts one more time, and the third result must have the bytes of the second one.

A store that has its own server starts in 0.11 s. A clone of this commit is ready after two rounds: in 4.2 to 4.7 s on 2 cores, and in 22.9 s on 1 core of
a full machine. An error in the source stops the start, and the answer names the error.

**A new seed.** `giulia write-seed server seed` writes the seed of the branch `server` into a folder. When the server starts to use a new part of the
language, the old seed can not compile the server. Such a change needs two commits:

1. The compiler learns the new part, and no code uses it. A clone of this commit starts with the old seed, and its `write-seed` gives the new seed.
2. The server uses the new part, and the commit has the new seed.

The test "the seed in git starts a clone of this commit" in [SeedTest.jl](../../test/SeedTest.jl) fails for a commit that needs a new seed and has none. A probe
showed both commits with the operator `%`.

**The seed in git** has 1,338 functions in 782,785 bytes: `code` has 692,201 bytes, `table` 21,472 and `source` 69,112.

**The tests** start the server from the build of Julia. `julia --project --threads auto server/build.jl` writes `build/giulia` and `build/seed/`. The
folder `build/` has no `server/groups`, so a store of a test has no branch `server`, and starts with the code that Julia wrote.

## An executable

`giulia build main 'count_words(Vector{String})' count-words` writes the file `count-words`. A person runs it with `./count-words notes.txt` on a Linux
system with an x86-64 processor and the C libraries that the program uses. The system needs no Giulia, no LLVM and no SQLite
([decision 68](design-decisions.md#68-an-executable-is-the-run-process-with-a-program-behind-its-end)).

The file is the small run process with a program behind its end:

| Part | What it holds |
| --- | --- |
| the run process | the bytes of the small run process that `giulia` carries: only the code of a run |
| the list | eight 64-bit numbers: the highest slot, the number of blocks, the start slot, the place of the code that calls the start function, the form, the place and the size of the code, and the size of the source. Then a slot and a place for each block. |
| the source | the lines `branch main`, `program 12` and `function count_words(Vector{String})`, and the line `llvm` with the version of LLVM |
| the code | from the next full page: the blocks in the order of their slots, and then the code that calls the start function |
| the end | the place of the list, and the 8 bytes `giulia:1` |

**The build** is in `server/Build.gl`. It checks the command in this order. When a check fails, the answer names the problem, and the build writes no file:

1. The branch has exactly one function with this text.
2. No function that it reaches has an error. The answer names each one.
3. The function takes `Vector{String}` or nothing, and gives `Int` or `nothing`.

The errors come before the form, because the result type of a function with an error is not sure.

The file has the code of each x86-64 processor, and the calls go through the program table, as in a test
([decision 67](design-decisions.md#67-an-executable-has-the-same-form-of-code-as-the-tests)). The store keeps this code, also after `collect`, so a second build compiles
only the functions that changed. The blocks keep the numbers of their slots, and the table has empty places for the other slots. The file holds no time and no
path, so one program gives the same bytes. The answer gives the program, the count of the functions and of those that the build compiled, the size, and
the C libraries:

```
{"program": 2, "file": "/home/…/count-words", "functions": 10, "compiled": 10, "size": 87841, "libraries": ["libc.so.6"]}
```

**The small run process** comes from `runtime/compile.sh`, with the same object files as `giulia`
([decision 99](design-decisions.md#99-an-executable-carries-only-the-code-of-a-run)):

1. It compiles each C file of `runtime/` with `-ffunction-sections -fdata-sections`.
2. It links the small run process from `ExecutableMain.c` and each other file but `Main.c`, with `-Wl,--gc-sections` and without `-rdynamic`. The linker
   keeps only the code that `run_executable` reaches: 45,232 bytes, against 114,256 bytes for all the code.
3. `ExecutableBytes.S` puts these bytes into `giulia` with `.incbin`, between the names `executable_run_process` and `executable_run_process_end`.
4. It links `giulia` from `Main.c` and each other file but `ExecutableMain.c`, with `-rdynamic`, because the server calls functions of `giulia` by name.

`read_run_process` of the build gets the bytes with `get_executable_run_process` of `runtime/Server.c`.

**The start** is in `runtime/Executable.c`. The function `main` of the small run process, in `runtime/ExecutableMain.c`, looks at the end of its own file.
Without the mark, it writes `this file has no program` and ends with exit code 1. With the mark, it maps the code, fills the program table, and calls the start function with the arguments of the command line, without the name
of the file. The texts of the arguments lie outside of the region of memory. The region has the size of the memory of the machine, the stack has 8 MB,
and there is no time limit. When the system gives fewer addresses, because of `ulimit -v` or of `vm.overcommit_memory = 2`, the region gets the half of
the largest size that the system gives. The other half is for the stack, the C libraries and the memory of C.

| How the run ends | Exit code and lines |
| --- | --- |
| the function gives a number from 0 to 255 | this number |
| the function gives `nothing` | 0 |
| the function gives another number | 1, `count-words: the exit code 256 is not from 0 to 255` |
| a fault, such as `error` or an index outside of an array | 1, `count-words: the index 5 is outside, the number of elements is 1` |
| a full stack, or the end of the region | 1, `count-words: the stack is full`, or `count-words: the run used 268435456 bytes of memory` |
| a missing C library, at the first call that needs it | 1, `count-words: libSDL2-2.0.so.0: cannot open shared object file: No such file or directory` |
| a crash in a C library | the signal, such as `SIGSEGV`; the process has no control after it |

Each end with the exit code 1 has a second line that names the program, such as `count-words: made from program 12 of main`. So the output that a person
sends names the source. An agent can write a test that calls the start function with the same arguments, and then use `giulia explain`.

The file of `count_words` has 87,841 bytes. It loads only the C library. It runs in a container of `bwrap` that has only the file, the C library and its
loader, and in a container of Ubuntu 22.04 that has no LLVM and no SQLite. The files of 1,000 random programs give the same 6,000 results in Ubuntu
22.04 and in Debian 12 as on the machine that built them. The text of a fault goes to the error output with each of its bytes, also a 0 byte.

## The tests

`julia --project test/runtests.jl` runs them all, and `julia --project test/runtests.jl StoreTest BinderTest` runs two of the files.
`Pkg.test()` runs the same file. The answer has one line for each file that passed. For each other one, it has the tests that did not pass:

```
StoreTest            16,918 checks         3.2 s
MergeTest            failed                5.2 s
  a merge keeps both names: MergeTest.jl:96
    Expression: get_name(merged, thing) == "wrap"
     Evaluated: "warp" == "wrap"
BinderTest           over the limit of 60 s  62.1 s
  in the test: random edits keep the thing of each name
  at: Edit.jl:41, BinderTest.jl:489
2 of 3 files did not pass, 18,137 checks, 62.4 s
```

[TestFiles.jl](../../test/TestFiles.jl) has the list of the files, and says which ones need the setting `copy limit=0`. [runtests.jl](../../test/runtests.jl) gives each file a
process of its own. At most 8 run at the same time, and fewer on a machine with fewer free cores or less free memory. A file has limits: 60 s and
3,000 MB. The options `--processes`, `--limit` and `--memory` change these numbers. The memory of a process is `Pss_Anon` of
`/proc/<pid>/smaps_rollup`. A page that many processes share counts in each one only for its part, so a fork that only reads the memory of its parent
adds little. The runner reads this file only for the processes of the test files, because one read takes about 0.4 ms. [Workers.jl](../../test/Workers.jl) starts the processes. When one reaches
its limit, the answer says which test ran and in which lines. When the memory of the machine is
full, the system ends a process. Such a file runs again when there is room, at most two more times. Each process has a group of its own for the processes that it starts, such as a server. This group ends
with the file, and also when someone stops the command. A path in place of a name runs a file that is not a part of the tests, with all
the helpers.

A test file starts with the names of the helper files that it uses, for example
`load_helpers("Example", "StoreUse")`, and a process loads each helper one time. A helper can use other helpers, and no file uses a test file.

| Helper file | What it holds |
|---|---|
| `Setup.jl` | what each process loads first: the packages and `load_helpers` |
| `Example.jl`, `LanguageText.jl`, `LanguageProgram.gl` | the texts of programs, and pieces of text for each place of a definition |
| `NamedProgram.jl` | a program with the names that an agent sees, and a command to a server in this process |
| `StoreUse.jl` | a store for a test, the run process, and the check of the code file |
| `ServerUse.jl` | a server for a test, its commands, and a program that runs |
| `NewServerUse.jl` | the server in the language for a test: its build, and its start with a seed and with settings of the compiler |
| `JuliaComparison.jl`, `JuliaReader.jl` | the same program in stock Julia, and the same text with the parser of Julia |
| `LanguageRun.jl`, `MachineCode.jl` | the calls of compiled functions, in the run process and in the test process |
| `RandomProgram.jl`, `RandomLanguageProgram.jl`, `RandomEdit.jl` | random programs, and random changes of a text and of a definition |
| `LanguageComparison.jl`, `QuestionComparison.jl`, `BinderComparison.jl`, `MergeComparison.jl`, `QueryComparison.jl`, `WholeTextComparison.jl`, `SystemComparison.jl`, `ServerComparison.jl` | the random comparisons: of the language, of the kept answers of the compiler, of the names of things, of the merge, of the queries, of the edits with a whole text, of the whole system, and of the two servers |
| `CompilerFaults.jl` | random faults in the compiler, and the report of each one |
| `Workers.jl`, `TestFiles.jl` | not a helper of a test: the processes of the three commands, and the list of the test files |

Some kinds of tests are special:

- **Comparison with Julia:** random programs and random changes must get the types and the results of stock
  Julia.
- **The proof of reuse:** after each random edit, the server, a server with an empty store and stock Julia must give the
  same outcome of each test, and the same functions must run. The kept checks and keys must be equal to new ones.
- **Programs that run:** after random edits, each state is the one that Julia computes from the state before it, while
  another agent deletes old code and makes new code.
- **Many agents:** 16 agents at the same time get the answers that each one gets alone.
- **A store that deletes:** after random edits, merges and `collect`, the answers are those of a store that keeps all.
- **The table of costs:** the real commands give each row of section 5 of the first plan.
- **The compiler:** it runs with its own machine code in all tests. The reader agrees with the parser of Julia. Each part of the language, and random programs that use all
  parts, give the results of stock Julia. After random edits of a program and of the compiler, each answer and each record is
  equal to a new one. The machine code of the compiler gives the same texts as Julia, and compiles the compiler to the same bytes.
- **The printer:** the text that it makes of a definition gives the same tree, the same comments and the same bytes again, and Julia reads
  the same program. The test uses the sources of the compiler and random programs with random spaces, lines and comments.
- **The binder:** random edits with each command, in programs where many things have the same name. After each edit, each use that meant a
  thing before means the same one, the text that an agent sees gives the same program again, and each check is equal to a new one.
- **The merge:** random edits, merges of three branches, and edits from older programs. A second description of the rules in the test says for each part which version must
  hold and where a conflict is. Each use keeps the thing that it meant in the program of its text.
- **The queries:** after random edits, `uses` gives what a search in the contents of the whole program gives, and `list` finds each line with a random text. The
  lines of `compare` make each definition of one program from the one of the other program.
- **Random faults:** a program of the store holds the whole compiler with tests of its own. Each random fault that breaks a test gets a
  report, and the report must name the changed function or one that calls it.
- **The measures:** [run-measures.jl](../../test/run-measures.jl) measures the time of a cycle and the memory of the
  programs that run, and compares them with the limits of the first plan. With `--server language` it measures the server in the language, and also
  the memory of the server alone and of one more process of the tests and of the compiler.
- **The memory:** each run process searches for free memory after each 100 values, moves each page that can move, puts a pattern into each free page,
  and checks its values after each call. Two functions of [LanguageTest.jl](../../test/LanguageTest.jl) make 20 MB of short-lived values in a run of 1 MB.
  The first one ends only when the search gives their memory back. The second one keeps each 100th value, so it ends only when the moves empty the pages.
- **The seed:** the seed in git starts a clone of this commit, and the compiler of the clone compiles itself to the same bytes. A source with an
  error stops the start with the error ([SeedTest.jl](../../test/SeedTest.jl)).
- **An executable:** [BuildTest.jl](../../test/BuildTest.jl) builds a program and runs the file, also in a container of `bwrap` with only the C library
  and its loader. Two builds of one program give the same bytes, and a build after an edit of one function compiles one function. A machine where
  `bwrap` can not make a container skips this test. It also runs a small round of the comparisons `executables` and `builds`. With the variable
  `GIULIA_EXECUTABLES`, the comparison `executables` writes each file and each call into a folder, and
  [executables-in-container.sh](../../probe/executables-in-container.sh) runs these calls again in a container of `podman`.
  [executable-measures.jl](../../probe/executable-measures.jl) builds the compiler as a file and measures the build, the size and the speed.
- **The documents:** [DocumentationTest.jl](../../test/DocumentationTest.jl) checks the header and the links.

### The random comparisons

A test does a random comparison with little work. [run-comparisons.jl](../../test/run-comparisons.jl) does the same one with much work, in many
processes. `julia --project test/run-comparisons.jl proof 100` runs 100 rounds:

```
seed 1007: a difference
┌ Error: the three systems do not agree
…
seed 1031: over the limit of 120 s, at: Merge.jl:41, Edit.jl:92
proof: 100 rounds, 2 with a difference, 124.8 s
  blocked 84200, changed 5610, compiled 19410, different 1, edits 9900, …
```

A round has a seed of its own. `proof 1 --seed 1007` runs one round again alone. Only the first round with a difference shows
what it printed. The second line has the sum of what the rounds counted, so it also shows what the random work reached.

| Kind | One round | Run it after a change of |
|---|---|---|
| `proof` | 100 edits: the server, an empty store and stock Julia give the same outcome of each test | what the server keeps |
| `programs` | 50 edits: a program that runs has the states of Julia | the run process, the layout of values |
| `agents` | 16 agents at the same time get the answers that each one gets alone | the locks, the store |
| `collect` | 300 commands: a server that deletes gives the answers of one that keeps all | `collect`, the store |
| `servers` | 300 commands: the server in the language gives the answers and the programs of the server in Julia | the server in the language, the interface of the store in the compiler |
| `reader` | 11,000 texts: the reader agrees with the parser of Julia | the reader |
| `printer` | 60 programs and 1,260 other layouts: the printed text gives the same tree again | the printer |
| `language` | 20 programs give the results of stock Julia | the checker, the machine code |
| `memory` | 20 programs as `language`: each call gives the same with no search, with the settings of the tests, with a search after each value and with the normal start, and the result of stock Julia | the search, the moves, the run process |
| `questions` | 500 edits: each kept answer is equal to a new one | the questions of the compiler, what an answer reads |
| `binder` | 1,500 edits: each name keeps its thing | the binder, the commands |
| `merges` | 1,000 edits, merges and edits from older programs: each part has the version that the rules say | the merge, the binder |
| `queries` | 100 edits: `uses`, `list` and `compare` give what a search in all texts gives | the queries, the texts that an agent sees |
| `texts` | 60 edits: a whole text that did not change changes nothing, and a changed one gives the program of this text | the binder, the text of a program, `set --whole` |
| `reports` | 5 faults in the compiler: the report names the changed function, or one that calls it | `explain` |
| `executables` | 20 programs with a start function: each call of a file gives the output, the error output and the exit code of the same call with the code of the tests | the build, the run process, `runtime/Executable.c` |
| `builds` | 50 edits: a build after the delete of all code of the store gives the answer and the bytes of a build with kept code | the build, the code of the store, `collect` |

The seeds start at 1000, or at `--seed <number>`. A round can take 120 s (`--limit`), and a process ends after at most 5 rounds. When a
process ends in a round, this round has a fault, and another process does the rounds after it.

### The faults

A test is only worth something when it fails for a wrong program. [run-faults.jl](../../test/run-faults.jl) puts one fault after the other into
the code, runs the test files that you name, and shows each fault that none of them found:

```
fault 18 was missed: get_thing_name(BoundProgram, Int), compiler/Edit.gl:59
  -     if thing.name == 0
  +     if thing.name == 1
156 different faults: 131 found, 25 missed, 69.9 s with 7 processes
  BinderTest found 131: 130 failed, 1 over the limit of 2145 MB of memory
  StoreTest found 0
```

- **`random 200 --in Binder,Edit -- BinderTest StoreTest`** takes 200 random faults in two files of `compiler/`. A fault is another word, another number or a
  line less in a function. Its number is its seed, so the same command gives the same faults until the source changes. `random --only 18,44` with the same
  files runs two of them again.
- **`listed faults.txt -- TestRunTest`** takes the faults of a file, for the server and for the C program. The head of `run-faults.jl` shows its form. Each of these faults
  gets a copy of the project, which is built.

A random fault needs no build. The command compiles the changed functions once, and the process of a test gets their machine code in place of the real one. This
process does one test file with one fault and ends, so a fault can not change the result of the next one. A server that a test starts as
a process of its own does not have the fault.

First, the command runs the test files without a fault. This also gives their limits: with a fault, a file can take five times as long and 10 s more, and two times the
memory and 200 MB more. A fault that passes a limit, or ends its process, counts as found. Some faults change nothing that a program can
see, such as `> 0` in place of `!= 0` for a count. A missed fault is a question to the agent, and not always a missing test.

## Limits of today

- It runs on Linux with an x86-64 processor only.
- The server copies the tables of a program after an edit, and looks at each check for errors: about 1 ms for 10,000 functions.
- `collect` holds the lock until its end. With 15,000 functions in 18 branches, this takes 0.1 s, and 0.4 s after the first edit of a store.
- Two requests that test the same new program at the same time both run its tests.
- A program that runs shows its state only as text, and it has no input.
- Nobody calls `collect` but an agent, and the code file does not become smaller.
- The compiler keeps each answer in memory, also those of old programs, until it starts again. An edit of one function adds 0.1 to 0.6 MB, and a
  new name 3 kB. The text of a whole program with 10,000 functions adds 100 MB the first time, and 3.5 MB each other time. `set --whole` with this text adds 70 MB. The first check of such a program uses 470 to 1,030 MB.
- A thing that comes back without its number is another thing. The definitions that used the old one keep their error until `giulia bind`.
- A merge with conflicts names no program. When another agent changes one of the two branches before the decision comes, the decision is about the newer programs.
- A merge is refused when a new name in one branch gives two methods of the other branch the same types. An agent must change one of the branches first.
- When both branches add a field with the same name to a struct, these are two fields, so the content of the struct is a conflict.
- A declaration about a library, such as `LIBC_strlen_is_pure`, holds by the name of its constant. So a new name of the library ends it. Decision 9 plans the
  declaration as data of the program, which holds by the number of the library.
- The first request of a branch, and the first one after a `collect`, waits while a new holder reads each thing from the store: with 10,000 functions,
  `show main` takes 193 ms without a holder. Until step 4 of the plan of decision 94, each read is a copy of the holder.
- `set` can change the comment of a group, but only `set --whole` can remove it.
- The comment of a definition can not start with a line such as `# group motion.gl`, because this line starts a group in the text of a program.
- A crash of the compiler ends the server.
- The report of a fault names the first call that gives something else. When more than one edit gives something else, the others come
  after the first one is right. An object counts as another one when only its identity differs.
- `collect` deletes programs, so the report can find only an older program where the test passed, or none.
- A program that runs does not see that the file of a C library changed.
- A page that a word of the stack points into does not move. A word of the stack that looks like an address keeps a dead value alive.
- A call, `===` with two values, and `objectid` need values of exact types. The planned part 3 of
  [the plan of the calls](../../plan/pending/a-call-selects-its-method-when-the-program-runs.md) selects the method of a call with a value of an open type when
  the program runs. A request gives back no value of an open type, `Nothing` or `DataType`.
- A program has no weak references yet. A value stays fixed only until the end of its run, because the memory of the run ends then.
- LLVM can make a loop of a recursion without end, such as `go_deep(depth) = go_deep(depth + 1) + 1`. The run then has no end, and stock Julia gives
  `StackOverflowError`.
- `strip` removes the program from an executable.
- An executable needs the GNU C library 2.34 or newer and its loader. It does not start on a system with musl, such as Alpine.
- The line of an error in the source of a clone is the line in the text of all files of the server together, and not the line of its file.
