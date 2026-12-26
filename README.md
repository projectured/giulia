# Giulia

[![tests](https://github.com/projectured/giulia/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/projectured/giulia/actions/workflows/tests.yml)

**A programming language and environment for programs that are written by coding agents and read by people.**

An agent changes a function with a single command, and the answer already contains the compiler errors and the results of the affected tests. In a program of 10,000 functions,
this takes about 0.1 seconds. Many agents can work on the same program at once, each in its own branch. The syntax is a subset of Julia, so agents already know how to write it.

> **Status: experimental.** Agents can write, test and run small programs with Giulia today. The language is incomplete, commands may change, and only Linux on x86-64 is
> supported. Try it on a new program, not on work that you cannot afford to lose. If something fails, please [open an issue](https://github.com/projectured/giulia/issues).

[Why](#why-giulia) · [Example](#an-example) · [What works today](#what-works-today) · [Quick start](#quick-start) · [Set up your agents](#set-up-your-agents) ·
[Measurements](#measurements) · [What is missing](#what-is-missing-and-what-comes-later) · [Documentation](#documentation)

## Why Giulia

Coding agents spend their time in a loop: read code, change it, compile it, run the tests. When a program is a set of text files, the cost of this loop depends on the size of
the program rather than the size of the change:

- **Time.** Changing one function recompiles a file or a package, reloads the program, and often reruns every test.
- **Memory.** Every agent needs its own copy of the program, the compiled code and the tools, so the memory of the machine limits how many agents can work.
- **Meaning.** A name refers to whatever the files contain at that moment. Another agent can change what it means, and no tool will tell you.

Giulia stores a program as a database of definitions instead of a set of files. It knows every use of every definition. After a change, it compiles and tests only what the
change affects, and reuses all other results. A reused result is always the same as a fresh one: this is the most important rule of the project, and random comparisons with
stock Julia test it every night.

For the full reasoning, see [the vision](documentation/requirement/product-vision.md). For a ten-minute introduction to the design, see [the concepts](documentation/design/concepts.md).

## An example

This is part of [example/cart.gl](example/cart.gl):

```julia
struct Item
    name::String
    price::Int
    count::Int
end

function get_total(items::Vector{Item})::Int
    total = 0
    for item in items
        total = total + item.price * item.count
    end
    return total
end

function make_sample_cart()
    return [Item("pen", 2, 3), Item("book", 10, 1)]
end

function test_get_total()
    return get_total(make_sample_cart()) == 16
end
```

An agent sends a new version of `get_total` but forgets `* item.count`. The answer to the edit already contains the test results (the answers shown here are shortened):

```
$ store/giulia set agent-a --from 4 < new-total.gl
{"program": 5, "changes": [{"slot": "get_total(Vector{Item})", "change": "changed", …}], "errors": [],
 "tests": {"passed": 1, "problems": [{"test": "test_get_total()", "outcome": "failed", …}], …}}
```

The agent asks why the test fails. Giulia compares the run with the last program in which the test passed, and reports the first call that returned something different:

```
$ store/giulia explain agent-a test_get_total
{"test": "test_get_total()", "outcome": "failed", "passed_in": 4,
 "first_difference": {"call": "get_total([Item(\"pen\", 2, 3), Item(\"book\", 10, 1)])",
                      "place": "result", "before": "16", "now": "12", …}}
```

The agent sends the corrected text. Giulia has seen this version before, so it compiles nothing and runs no tests:

```
$ store/giulia set agent-a --from 5 < example/cart.gl
{"program": 6, …, "errors": [], "tests": {"passed": 2, "problems": [], …, "compiled_count": 0, "ran_count": 0}}
```

## What works today

| | |
| --- | --- |
| **One command for the whole loop** | An agent sends new code. Giulia stores it, compiles what changed, runs the affected tests, and answers with structured data. |
| **Many agents at once** | Every agent has its own branch. Merging works on definitions rather than lines, and a name keeps the meaning that it had when the agent read it. |
| **Questions about the code** | Find who uses a definition, search for a text, or compare two branches. Renaming a function changes a single entry and recompiles nothing. |
| **The cause of a failing test** | `explain` finds the first call that returns something different than before. Functions can also state what they require and what they guarantee, and Giulia checks this as they run. |
| **Code on live values** | An agent can keep a process open like a REPL, try code in it, copy it with all its values, and give it a new version of the program. |
| **Results that people can read and run** | A git branch can follow the program, with one commit per change. `giulia build` writes a single executable file that runs on Linux without Giulia. |

**The language** has structs, abstract types, methods, closures, tuples, keyword arguments, exceptions, strings, arrays, numbers that behave as in Julia, and calls to C libraries.
The library adds dictionaries, sets, files, and tools for tasks on a single thread. With few exceptions, a Julia program that the compiler accepts gives the same result as in
stock Julia. Machine code is generated by LLVM. [The language of today](documentation/package/compiler/language.md) describes everything that is supported, and the exceptions.

**The system is written in its own language.** The compiler and the server are Giulia programs. You do not need Julia to use them.

## Quick start

You need Linux on x86-64, git, a C compiler, SQLite 3, and LLVM 20 to 23. On Ubuntu 26.04:

```sh
sudo apt update
sudo apt install git build-essential libsqlite3-0 libllvm22
```

**1. Build the command.** This compiles a small C program:

```sh
git clone https://github.com/projectured/giulia ~/giulia
cd ~/giulia
sh runtime/compile.sh giulia
```

**2. Start a server** in the folder of your project. It keeps your program in the folder `store`:

```sh
mkdir ~/shop
cd ~/shop
~/giulia/giulia start store &
```

Wait until it prints `The server is ready.` The first start compiles the server from source. This took 13 seconds on a machine with 32 processors, and 20 to 27 seconds on four of
its cores. Later starts take about 0.1 seconds.

**3. Put the example into a branch.** A new store has a branch called `main` with an empty program, which is program 1:

```sh
store/giulia branch agent-a main
store/giulia set agent-a --from 1 < ~/giulia/example/cart.gl
```

**4. Merge it, build an executable, and run it:**

```sh
store/giulia merge agent-a main
store/giulia build main 'print_sample_total()' cart
./cart                                             # The cart costs 16.
```

`store/giulia help` lists all commands, and `store/giulia help merge` explains one of them. To stop the server, end its process. For a second example, run
`sh example/hanoi.sh <new folder>`: it goes through the same steps in one script, with [a program](example/hanoi.gl) that reads a number from the command line. For more details, see
[the setup guide](documentation/guide/setup-guide.md).

## Set up your agents

Agents need no plugin. Like you, they run the command `store/giulia` in a shell.

**1. Tell the agent where the program is.** Add these lines to the file that holds the instructions for agents in your project. This is `CLAUDE.md` for Claude Code, and
`AGENTS.md` for many other agents:

```markdown
The program of this project is in a Giulia store, not in files.
Read ~/giulia/documentation/guide/agent-guide.md before you read or change code.
Work in a branch of your own. Merge it into `main` only when all tests pass.
```

[The guide for agents](documentation/guide/agent-guide.md) explains the workflow, the commands and the limits of the language.

**2. Allow the command.** If your agent asks before it runs a command, add one rule for `store/giulia` and one for reading the guide. For Claude Code, put this into
`.claude/settings.json`:

```json
{
  "permissions": {
    "allow": ["Bash(store/giulia *)", "Read(~/giulia/documentation/**)"]
  }
}
```

Claude Code applies these rules only in folders that you trust. Start `claude` once in the folder of your project and accept its question before you let agents work on their own.

If your agent runs commands in a sandbox, the sandbox must allow connections to the socket `store/socket`.

**3. Start as many agents as you like in the same folder.** Give each one a name for its branch, such as `agent-a`. Agents share no files, so they do not need separate copies of the
project.

**4. Read the program in git.** With one command, a git branch follows `main`. Here it is the branch `program` of the repository in the current folder:

```sh
git init                                           # if the folder is not a repository yet
echo /store/ >> .gitignore                         # keep the store out of the repository
store/giulia branch-settings main git=.:program:
git log -p program
```

From then on, every change of `main` becomes a commit, with the reason that the agent gave. In git, every definition has a small number after its name, such as `get_total₅₄₃₅`, so that the
program can be loaded from git with the same definitions. Giulia never pushes; run `git push origin program` when you want to. Do not check out this branch: while it is checked out,
Giulia cannot commit to it, and the commits wait.

> **Warning: Giulia has no sandbox.** The code of your agents runs with the rights of the user who started the server, even in tests, and it can call any C library. If you do not
> trust the code, run the server and the agents together in a container or a virtual machine.

**Keep the clone and the store together.** A store keeps the server that it was created with. After you update the clone, the guide may describe commands that an older store does not
have. [The setup guide](documentation/guide/setup-guide.md#a-store-of-another-version) explains how to move a program into a new store.

## Measurements

| What | Result |
| --- | --- |
| **Editing one function** in a program of 10,000 functions, from the command to the test results | 77 to 91 ms, or 305 ms if the edit affects every function (median of 100 edits on 6 processors) |
| **A task for an agent** in a program of 1.65 MB: 50 runs with Giulia, and 50 with text files, git and Julia | 23 s on average with Giulia, 54 s with text files. Every run solved its task. |
| **Text read by the agent** in these runs | 21 % more with Giulia, because the agent has to read about Giulia first |
| **Speed of the machine code** compared with stock Julia (processor time, 2026-12-21) | The compiler of Giulia takes 0.57 times as long. Of ten other programs, four take at most 1.01 times as long, and the slowest takes 3.1 times as long. |

The agents with text files did not have a Julia session that stays open, which would have saved part of their time.
[The comparison](plan/done/the-tools-of-an-agent-are-functions.md#1015-the-design-of-the-comparison-in-a-large-program) describes the tasks and gives all numbers.

## What is missing, and what comes later

You cannot move an ordinary Julia project to Giulia today, because the compiler supports only part of the language. The following is planned:

- **The language:** macros, processes, threads, and more of the type parameters. The library is still small.
- **Live programs:** a running program keeps its data when a struct changes.
- **Teams:** stores exchange programs and test results.
- **Updates:** a store can move to a new version of Giulia.
- **The long-term goal:** [the ProjecturEd editor](https://github.com/projectured/projectured-julia) runs in Giulia, and agents develop it while it is running.

There are no plans to support operating systems other than Linux or processors other than x86-64. [The state of the plans](documentation/requirement/delivery-roadmap.md) shows what is
finished and what is in progress, and [the map of the plans](documentation/requirement/plan-map.md) shows the order in pictures.

## Documentation

| To | Read |
| --- | --- |
| understand the ideas | [concepts.md](documentation/design/concepts.md) |
| look up a word | [the glossary](documentation/design/concepts.md#the-words) |
| look up a command | `giulia help`, or [command-reference.md](documentation/guide/command-reference.md) for all details |
| find out what the language supports | [language.md](documentation/package/compiler/language.md) |
| run a server for a long time, with backups and limits | [operation-guide.md](documentation/guide/operation-guide.md) |
| find out why something fails | [debugging-guide.md](documentation/guide/debugging-guide.md) |
| see how agents work with Giulia, and why | [agent-tools.md](documentation/design/agent-tools.md) |
| see how the system is built | [system-anatomy.md](documentation/design/system-anatomy.md) |
| work on Giulia itself | [orientation.md](documentation/guide/orientation.md) |

[The map of the documents](documentation/README.md) lists everything else.

## Reporting problems

[Open an issue](https://github.com/projectured/giulia/issues) with the command, its complete answer, and the commit of your clone. A small program that shows the problem helps most. Issues with the
label `night` are created by the nightly random comparisons, not by users.

## License

Giulia is released under the [MIT License](LICENSE). [THIRD-PARTY.md](THIRD-PARTY.md) lists code from other projects.
