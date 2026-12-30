# The tools of an agent

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [accepted-requirements.md](../requirement/accepted-requirements.md), [architecture-decisions.md](architecture-decisions.md), [concepts.md](concepts.md)

This document says how an agent reads, changes and tries a program of Giulia, how the tools fit together, and why they have their form. It
names the parts that are built and the parts that are planned. [command-reference.md](../guide/command-reference.md) has the form of each command
and of its answer. [The plan of the tools](../../plan/done/the-tools-of-an-agent-are-functions.md) says how each part was tested and measured, and compares the tools with text files.

## The cycle of an agent

An agent repeats a few steps. Each step is one command, and no step needs a file or another program.

| | What the agent wants | Command | State |
| --- | --- | --- | --- |
| 1 | find the code that it must change | `uses`, `list`, `show` | built |
| 2 | change the code | `set`, `set --whole`, `rename`, `move`, `delete`, `bind` | built |
| 3 | know whether the change is good | the answer of the edit, which has the results of the tests | built |
| 4 | find why a test fails | `explain` | built |
| 5 | find why a program is slow | `profile` | built in the server in the language |
| 6 | try code on values that took long to make | `start`, `evaluate`, `copy-instance`, `exchange-instances`, `update`, `forget`, `stop`, `instances` | built in the server in the language |
| 7 | change many definitions with code | the functions of the tools, called from code in an instance | built in the server in the language |

`merge` brings the work of a branch into another one, and `compare` shows what changed. `save` writes the program into git, and `load` reads it back.

## The rules

The owner gave the rules of the tools on 2026-12-17, and [GR-AGENT-TOOLS](../requirement/accepted-requirements.md#gr-agent-tools) states them. For the tools,
they mean this:

- **Few commands, and the same functions in code.** Each command calls a function of the compiler. When the code of an agent can call the tools, it calls the
  same functions, so code can do each work of a command.
- **Text is always a fallback.** An agent can print the whole program, change the text with any tool, and send it back. The edits by name, such as
  `rename`, are shorter, but no work needs them.
- **A request takes effect completely, or not at all.** An edit gives one new program, or none. An error in the text, a refused edit and a conflict
  change nothing.
- **An instance is like a REPL.** The agent keeps values between two requests, and the system changes none of them without a request.

Giulia is for programs of any kind. The tools know nothing about a project.

## Read the program

The queries answer the questions that agents asked most often. In the records of agent sessions, 10,492 steps read something:

| What the agent wanted to know | Share | Command | Function of the compiler |
| --- | --- | --- | --- |
| Where is this used or defined? | 31 % | `uses` | `find_uses` |
| What does this code say? | 34 % | `show` | `show_program`, `show_group` |
| What changed? | 22 % | `compare` | `compare_texts`, for the lines of one definition |
| What is there, and where is this text? | 12 % | `list` | `list_definitions!`, `find_definitions` |

Of 300 random steps that read code, the four queries answer 90 to 91 %. Most of the others ask for an old commit, which git has, or for an include or the
size of a file, which do not exist in Giulia. Section 10.1 of the plan has the count.

- **A query reads the things, and not texts** ([decision 74](architecture-decisions.md#74-a-query-reads-the-things-and-not-files)). Each use points to its
  thing, so `uses` finds no comment, no other thing with the same name and no part of a longer word.
- **A line in an answer is the line that `show` prints.** So an agent finds it again in the text that it changes.
- **An answer is short.** The entries of an answer have at most 10,000 characters together, and the answer says how many entries it left
  out ([decision 133](architecture-decisions.md#133-the-lists-of-an-answer-share-its-room)). `compare` gives only the changed lines of a definition. When these do not fit, it gives the names of all changed definitions, and when
  the names do not fit, their number in each group ([decision 225](architecture-decisions.md#225-a-comparison-of-two-branches-is-complete-in-the-form-that-fits)). `show` has no limit, because an agent that changes a cut text and sends it back loses the
  rest.
- **A group limits a query.** A group is what a file is in git, so `--in motion.gl` asks what an agent asked of one file before.
- **A definition limits a query too.** `--reached-by print_invoice` takes the definitions that a run of `print_invoice` can need. So `compare` answers which changes can give a function another result.

## Change the program

An agent changes whole definitions, and not parts of them. In the records of the two sessions that built Giulia, agents sent 1,279 text replacements, and
half of the text that they sent was the old text. Such a replacement had 353 characters in the mean, and a whole function of the compiler has 499. So an
edit by whole definitions is not much longer, and it needs no old text. Giulia has no command that changes a part of a definition.

| The agent wants to | Command |
| --- | --- |
| change or add some definitions | `set` with these definitions |
| change many definitions, their order or their groups | `show`, a change of the text, and `set --whole` |
| give a thing another name in each use | `rename`, or `show --numbers` and `set --whole` |
| put a thing into another group | `move`, or `set` with the line of a group |
| remove a thing | `delete`, or `set --whole` with a text without it |
| let the uses of a deleted thing mean another thing | `bind` |
| bring the edits of another branch | `merge` |

- **A name is read one time,** when a text comes in. The binder writes the number of the thing that each name means
  ([program.md](../package/compiler/program.md#things-names-and-places)). So an agent writes a number such as `wrap₄₁₂` only when a name alone means more
  than one thing, and the answer then names each of them.
- **The whole text has a line for each group,** such as `# group motion.gl`. `set` reads these lines too, so one text can put definitions into many groups.
  [command-reference.md](../guide/command-reference.md#the-edits-by-text) has the rules of `set` and `set --whole`, and
  [decision 75](architecture-decisions.md#75-a-whole-text-makes-the-program-equal-to-it) says why.
- **Only `--whole` deletes.** The system can not know that a text is complete, so a text without `--whole` deletes nothing. An empty text, and a whole
  program without the lines of the groups, are refused, because a shell command that fails can make them.
- **An agent can edit a program that is not the newest one.** `--from` names the program in which it read the text. The server makes the edit there, and
  merges it into the newest program ([program.md](../package/compiler/program.md#a-merge-and-an-edit-of-an-older-program)). The answer gives the
  number of the older program with this edit alone, which is right for each other text that the agent read
  ([decision 45](architecture-decisions.md#45-each-edit-names-the-program-that-it-was-made-from)).

## The results of the tests

`set`, `delete`, `bind` and `merge` can change the result of a test. Each one stores the new program, runs the tests that the edit reaches, and puts their
results into its answer ([decision 76](architecture-decisions.md#76-an-edit-runs-the-tests)). So an agent needs one request for an edit and its results.

- **The program is stored first.** A test without an end, or an agent that ends the command, loses no edit. The exit code is 0 when the edit is stored,
  also when a test does not pass.
- **Only the tests that the edit reaches run.** The others keep their results. With 10,000 functions, an edit of one function with its tests takes 10 to
  30 ms in the server in Julia.
- **The answer counts and names.** It counts the tests that passed, and names each other one, with the functions that it used or with the error that
  stops it. It counts what compiled and what ran, and `giulia test` gives their names.
- **An agent that does not believe a result** runs the test again with `giulia test <branch> --again <test>`. The answer names under `changed` each outcome that is
  not the kept one ([decision 136](architecture-decisions.md#136-an-agent-can-run-a-test-again-although-a-result-is-there)).
- **`move` runs no test,** because it changes no code. A `rename` runs tests only when the run finds a field by the old or the new name, or by a name that is a value. A new name can also make a function a test, such as `test_wrap` for `check_wrap`. Then
  `giulia test` runs it.
- **An agent sees what a new name of a field leaves behind.** The answer lists the open uses of the old name, and the texts that are equal to it, each with the number of the tests that ran it
  ([decision 184](architecture-decisions.md#184-a-check-says-which-open-uses-can-mean-a-field)).
- **A test that fails** gets its cause from `explain`: the first call that gives another value than in the last program where the test passed
  ([fault-report.md](../package/runtime/fault-report.md)).

## The instances

**Built** in steps 4 and 5 of the plan, in the server in the language. An instance is a process with the program of a branch and the variables of an agent, as a REPL. An agent
makes values one time and uses them in many requests. [instance.md](../package/runtime/instance.md) says how the process works.

```
giulia start agent-a work                                       an instance with the name `work`
giulia evaluate work 'table = read_table("large.csv")'          3 s; the instance keeps `table`
giulia evaluate work 'sum_column(table, 2)'                     the wrong sum
giulia set agent-a < new-text                                   a new body, and the results of the tests
giulia update work                                              the instance takes the new body
giulia evaluate work 'sum_column(table, 2)'                     the correct sum; nobody read the file again
giulia stop work
```

- **A request is a function** ([decision 86](architecture-decisions.md#86-a-request-of-an-instance-is-a-function)). Its arguments are the variables of the
  instance, and its result is the value of the last expression with each new variable. The compiler checks it as each other function, before it runs.
- **A request holds no definition.** A new function or struct goes into the branch with `set`.
- **A copy of the instance is the backup** ([decision 37](architecture-decisions.md#37-the-code-of-a-request-runs-in-the-instance-and-a-copy-is-the-backup)).
  The code runs in the instance. When it fails, the instance ends, and the copy takes its place and answers. A probe killed each process at each point
  of a request: 66,591 kills in 65,334 requests left no half-done state. The test of the run process, `giulia run-instance`, stops it at each of its
  points. The backup also watches the connection of the request: when the agent leaves during the code, the backup ends the instance and takes its place.
  `giulia start --no-backup` makes an instance without the copy, for many short
  requests in a large instance, or for a C library with threads of its own. Its variables can then be changed in part after a failure, and the
  answer says so in the field `note`. A crash ends such an instance with all its variables.
- **A copy of an instance tries an edit on the values of now.** `copy-instance work try` makes an instance `try` with all variables of `work`, in
  milliseconds. `update try --branch <branch>` gives it the program of another branch. So five versions of a function run on one table that took 3 s to
  make, and `work` does not change ([instance.md](../package/runtime/instance.md#a-copy)). A copy lives until `giulia stop`.
- **A copy is also the way back.** An agent makes a copy `before` of `work` before an update. When the result is wrong, `exchange-instances work before` lets the two
  processes change places: `work` has the values from before the update again, and `before` has the newer ones, which the agent can read
  ([instance.md](../package/runtime/instance.md#a-change-of-places)). It also works when the update ended `work`.
- **An update changes no value.** `update` gives the instance the newest program of its branch. It is refused when a value of a struct that
  changed lives, and the answer says how many such values each struct has and where the first ones are, such as `table.rows[1]`. The agent then moves the data to the new struct with
  requests of its own. After a `set`, each answer of `evaluate` has the field `newer`, with the newest program of the branch and the functions that it
  changed. The instance looks at its real values, so a field of the type `Any` refuses nothing by its type
  ([instance.md](../package/runtime/instance.md#an-update)).
- **The limits are those of each run:** one region of memory with at most 4 GB, and 10 s of processor time for a request, or 1 to 3600 s with
  `evaluate --time`. `forget` removes a variable, and the next search for free memory frees what no other variable reaches
  ([memory.md](../package/runtime/memory.md)).
- **One request at a time** for each instance. A request reaches the instance through its socket file `instances/<name>` in the folder of the store, and
  the instance takes one connection at a time, so a second request waits for the first one. An instance ends one hour after its last request, when its
  branch is deleted, or when the server stops. The store keeps nothing of it.

### Three kinds of processes that keep state

| Process | What it keeps | What a request does | State |
| --- | --- | --- | --- |
| a program that runs, `giulia run` | the state of a program, which its own steps change | no request goes to it. It takes each new program of its branch between two steps ([decision 23](architecture-decisions.md#23-the-command-giulia-run-is-the-process-that-runs-the-program)). | built |
| a holder | the things of the newest program of a branch | the holder answers a read itself, and each edit is a copy of the holder. The request that writes a new program becomes the holder ([server.md](../package/server/server.md#a-holder)). | built in the server in the language |
| an instance | the variables of an agent | the code runs in the instance, and a copy of it waits as the backup | built in the server in the language |

## Code that changes the program

**Built** in step 6 of the plan, in the server in the language. Code in an instance can read and change the program of its branch with the same
functions as the commands. A change in many places is then one request. `replace_text` is a function of the program of the agent:

```julia
for caller in find_callers(program, "sum_column")
    text = get_text(program, caller)
    set_text!(program, replace_text(text, "sum_column(table, ", "sum_column(table, limit, "))
end
```

- **The tools are a program of their own** ([decision 87](architecture-decisions.md#87-the-tools-are-a-program-of-their-own)). **Built:** their files are in the
  folder [tools/](../../tools/), which the build puts beside the program `giulia`. A store keeps them as the branch `tools`, which it gets from these files
  at the first start of an instance, as it gets the branch `server`. So the program of an agent names no tool. When the branch has no `get_program`, `start`
  is refused, and the error names `giulia delete-branch tools`: the next start gives the branch these files again.
- **An instance runs a merge of the program of its branch with the program of the tools.** **Built:** the store keeps this merge as a program on no
  branch. Its parent is the program of the branch, and its origins are both. `start` and `update` find it or store it, and each answer shows the
  program of the branch. A name that both programs have is refused only in a request that uses it, and the request then writes the number of the thing.
- **`program` is a variable of each instance.** **Built:** the first request of `start` sets it with `get_program`, which it names by the number of its
  thing. When this request fails, the instance ends, so a `start` that fails leaves no instance. It is a `BranchProgram`, which holds only the name of the branch. `get_program("main")` gives the program of another branch, and a request can
  only read it.
- **The tools that read are the queries.** **Built:** `find_uses`, `find_callers`, `get_text`, `compare_programs`, `get_groups` and `find_definitions`.
  Each one sends the words of its command, such as `uses main sum_column --all`, as a question on the connection of the request. The copy of the holder
  answers it with the code of the command, as for an agent, and the tool reads the JSON of the answer into a small struct. So a command and code give the
  same answer. The reads see the program that the branch had at the start of the request. A command that the server refuses is an error of the code,
  with the reason of the server.
- **The tools that change are the edits.** **Built:** `set_text!`, `set_whole_text!`, `delete_thing!`, `rename_thing!`, `move_thing!` and
  `bind_thing!`, each with the words of its command. The copy of the holder makes each edit in its memory, so each later read of the request sees it. An
  edit that the program refuses is an error of the code, with the reason, and then no edit of the request takes effect. A request changes only the
  branch of its instance.
- **One table** that gives each command its function, with the help from this table, comes after this plan. It needs functions as values, which plan B
  adds, and the keyword arguments and a variable number of arguments of plan A.
- **A thing is a text,** such as `"sum_column"` or `"State.speed"`, as in the commands.
- **The edit waits for the end of the code** ([decision 88](architecture-decisions.md#88-an-edit-by-code-waits-for-the-end-of-the-code)). **Built:** the 40
  changes of the example are one edit, with one check, one compile and one run of the tests. When the code stops at caller 25, the branch is as it was.
  When the code ended well, the copy stores one program as `set` does. When another agent changed the branch in this time, the edit is merged into the
  newest program, and fails only on a conflict. The code read the program of the start of the request, and not one that the agent named. So this edit
  has no program without the edits of the others, and code must read a definition with `get_text` in the request that changes it. Then the copy tells the instance to keep its new variables, or the backup takes the place of the
  instance with the variables from before. The answer has the fields of `evaluate` and the field `edit` with the answer of `set`, or with the
  conflicts.
- **Text first, trees later.** `get_text` and `set_text!` need nothing new in the language. Functions that change a tree come with
  [the macros](../../plan/pending/the-macros-are-a-program-of-their-own.md). They can use the type `Code` of [the parser for a program](../package/parser/parser.md).

## Where the parts are

| Part | Compiler | Server in Julia | Server in the language |
| --- | --- | --- | --- |
| the limit of an answer | | [AnswerList.jl](../../src/AnswerList.jl) | [AnswerList.gl](../../server/AnswerList.gl) |
| the queries | [Query.gl](../../compiler/Query.gl) | [Query.jl](../../src/Query.jl) | [QueryAnswer.gl](../../server/QueryAnswer.gl) |
| the text of a program or a group | [WholeText.gl](../../compiler/WholeText.gl), [SavedText.gl](../../compiler/SavedText.gl) | [Commands.jl](../../src/Commands.jl) | [ShowAnswer.gl](../../server/ShowAnswer.gl) |
| the edits | [Binder.gl](../../compiler/Binder.gl), [Edit.gl](../../compiler/Edit.gl), [WholeText.gl](../../compiler/WholeText.gl) | [Commands.jl](../../src/Commands.jl), [Edit.jl](../../src/Edit.jl) | [EditAnswer.gl](../../server/EditAnswer.gl), [MergeAnswer.gl](../../server/MergeAnswer.gl) |
| the open uses and the texts that an edit leaves behind | [Query.gl](../../compiler/Query.gl) | [LostField.jl](../../src/LostField.jl) | [LostField.gl](../../server/LostField.gl) |
| the tests after an edit | | [Server.jl](../../src/Server.jl) | [TestRun.gl](../../server/TestRun.gl) |
| the instances, and the code that reads and changes the program | [Request.gl](../../compiler/Request.gl) | | [Instance.gl](../../server/Instance.gl), [InstanceUpdate.gl](../../server/InstanceUpdate.gl), [Tools.gl](../../server/Tools.gl), the tools in [Program.gl](../../tools/Program.gl), the run process in [InstanceRun.c](../../runtime/InstanceRun.c) |

The tests of the tools are [QueryTest.jl](../../test/QueryTest.jl), [WholeTextTest.jl](../../test/WholeTextTest.jl),
[RequestTest.gl](../../test/RequestTest.gl), [InstanceTest.jl](../../test/InstanceTest.jl), [OldValueTest.jl](../../test/OldValueTest.jl),
[InstanceCommandTest.jl](../../test/InstanceCommandTest.jl) and [InstanceComparisonTest.jl](../../test/InstanceComparisonTest.jl). The random comparisons
`queries`, `texts` and `instances` of [run-comparisons.jl](../../test/run-comparisons.jl) check them with random programs
([testing-guide.md](../guide/testing-guide.md#the-random-comparisons)).

## Limits of today

- Code in an instance can send only the commands that read or change the program of a branch. A test, a program of `giulia run` and an executable
  have no merge with the tools, so their code can not call a tool. When the instance or the copy of the holder dies after the code of a request with an
  edit ended and before the word of the copy, the instance ends, because nobody knows whether the edit took effect. Only the server in the language has instances. A
  request reads the program of its instance from the store, because a holder keeps only the newest program of its branch.
- The comment of a definition can not start with a line such as `# group motion.gl`, because such a line starts a group in the text of a program.
- The text of a whole program is a fallback, and it costs more than an edit of some definitions. With 10,000 functions, `set --whole` takes 100 ms and
  adds 70 MB to the memory of the compiler in the server in Julia. In the server in the language, such a request is a copy of the holder of the
  branch, which keeps the program in memory. The first request of a branch waits while a new holder reads the program from the store.
