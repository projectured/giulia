# Giulia

[![tests](https://github.com/projectured/giulia/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/projectured/giulia/actions/workflows/tests.yml)

**A programming language and its environment, for programs that coding agents write and people read.**

An agent changes a function with one command, and the answer has the errors and the results of the tests that the change reaches. In a program of 10,000 functions, this takes
about 0.1 s. Many agents work on one program at the same time, each in a branch of its own. The syntax is a part of Julia, so an agent can already write it.

> **Status: experimental.** Agents can write, test and run small programs with Giulia today. The language is not complete, the commands can change, and it needs Linux on
> x86-64. Try it on a new program, not on work that you can not lose. If something fails, [open an issue](https://github.com/projectured/giulia/issues).

[Why](#why-giulia) · [An example](#an-example) · [What works today](#what-works-today) · [Quick start](#quick-start) · [Set up your agents](#set-up-your-agents) ·
[Measures](#measures) · [What is missing](#what-is-missing-and-what-comes-later) · [Documentation](#documentation)

## Why Giulia

A coding agent repeats one cycle: it reads code, changes it, compiles it and runs the tests. With text files, the cost of this cycle follows the size of the program, and not
the size of the change:

- **Time.** A change of one function compiles a file or a package again, loads the program again, and often runs all tests.
- **Memory.** Each agent has its own copy of the program, of the compiled code and of the tools. So the memory of a machine limits how many agents can work.
- **Meaning.** A name means what the files of that moment say. Another agent can change this meaning, and no tool tells you.

Giulia keeps a program as a database of definitions, and not as a set of files. It knows each use of each definition. After a change, it compiles and tests only what the change
reaches, and it keeps each other result. A kept result is equal to a new one: this is the first rule of the project, and random comparisons with stock Julia test it each night.

[The vision](documentation/requirement/product-vision.md) has the whole reason, and [the concepts](documentation/design/concepts.md) explain the design in ten minutes.

## An example

This is a part of [example/cart.gl](example/cart.gl):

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

An agent sends a new `get_total` and forgets `* item.count`. The answer of the edit already has the results of the tests. The answers here are shortened:

```
$ store/giulia set agent-a --from 4 < new-total.gl
{"program": 5, "changes": [{"slot": "get_total(Vector{Item})", "change": "changed", …}], "errors": [],
 "tests": {"passed": 1, "problems": [{"test": "test_get_total()", "outcome": "failed", …}], …}}
```

The agent asks for the cause. Giulia compares the run with the last program in which the test passed, and names the first call that gives another result:

```
$ store/giulia explain agent-a test_get_total
{"test": "test_get_total()", "outcome": "failed", "passed_in": 4,
 "first_difference": {"call": "get_total([Item(\"pen\", 2, 3), Item(\"book\", 10, 1)])",
                      "place": "result", "before": "16", "now": "12", …}}
```

The agent sends the correct text. Giulia knows this version, so it compiles nothing and runs no test again:

```
$ store/giulia set agent-a --from 5 < example/cart.gl
{"program": 6, …, "errors": [], "tests": {"passed": 2, "problems": [], …, "compiled_count": 0, "ran_count": 0}}
```

## What works today

| | |
| --- | --- |
| **One command for the whole cycle** | An agent sends a text. Giulia stores it, compiles what changed, runs the tests that the change reaches, and answers with data. |
| **Many agents at the same time** | Each agent has a branch. A merge works by definition and not by line, and a name keeps the meaning that it had where the agent read it. |
| **Questions about the code** | Who uses this, where is this text, what differs between two branches. A new name for a function changes one entry, and compiles nothing. |
| **The cause of a failed test** | `explain` names the first call that gives another result than before. A function can also say what it requires and what it provides, and a run checks it. |
| **Code on live values** | An agent keeps a process open as a REPL, tries code in it, copies it with all its values, and gives it a new version of the program. |
| **People read and run the result** | A git branch follows the program, with a commit for each change. `giulia build` makes one file that runs on Linux without Giulia. |

**The language** has structs, abstract types, methods, closures, tuples, keyword arguments, exceptions, texts, arrays, numbers with the results of Julia, and calls of C
libraries. The library adds dictionaries, sets, files, and tools for tasks on one thread. A Julia program that the compiler accepts gives the result of stock Julia, but for a few cases. LLVM makes the machine code.
[The language of today](documentation/package/compiler/language.md) lists each form and each of these cases.

**The system is written in its own language.** The compiler and the server are programs of Giulia, and you need no Julia to use them.

## Quick start

You need Linux on x86-64, git, a C compiler, SQLite 3, and LLVM with a version from 20 to 23. On Ubuntu 26.04:

```sh
sudo apt update
sudo apt install git build-essential libsqlite3-0 libllvm22
```

**1. Build the command.** This compiles a small program in C:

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

Wait for the line `The server is ready.` The first start compiles the server from its source. This took 13 s on a machine with 32 processors, and 20 to 27 s
on 4 cores of it. Each later start takes about 0.1 s.

**3. Put the example into a branch.** A new store has the branch `main` with an empty program, which is program 1:

```sh
store/giulia branch agent-a main
store/giulia set agent-a --from 1 < ~/giulia/example/cart.gl
```

**4. Merge it, make an executable, and run it:**

```sh
store/giulia merge agent-a main
store/giulia build main 'print_sample_total()' cart
./cart                                             # The cart costs 16.
```

`sh example/hanoi.sh <new folder>` shows the same way in one script, for [a program](example/hanoi.gl) that reads a number from the command line and prints lines.
`store/giulia` without a command prints its help. To stop the server, end its process. [The setup guide](documentation/guide/setup-guide.md) has more about both.

## Set up your agents

An agent needs no plugin. It uses the command `store/giulia` in a shell, as you do.

**1. Tell the agent where the program is.** Put these lines into the file with the instructions of your project. This is `CLAUDE.md` for Claude Code, and `AGENTS.md` for many
other agent programs:

```markdown
The program of this project is in a Giulia store, not in files.
Read ~/giulia/documentation/guide/agent-guide.md before you read or change code.
Work in a branch of your own. Merge it into `main` only when all tests pass.
```

[The guide for an agent](documentation/guide/agent-guide.md) has the cycle, the commands and the limits of the language.

**2. Allow the command.** An agent program that asks before each command needs a rule for `store/giulia`, and one to read the guide. For Claude Code, this is a part of
`.claude/settings.json`:

```json
{
  "permissions": {
    "allow": ["Bash(store/giulia *)", "Read(~/giulia/documentation/**)"]
  }
}
```

Claude Code uses these rules only in a folder that you trust. So start `claude` once in the folder of your project, and accept its question, before you let agents work alone.

If your agent program runs commands in a sandbox, the sandbox must allow a connection to the socket file `store/socket`.

**3. Start as many agents as you like, in the same folder.** Give each one a name for its branch, such as `agent-a`. The agents share no files, so they need no copies of the
project.

**4. Read the program in git.** One command lets a git branch follow `main`. Here it is the branch `program` of the repository in this folder:

```sh
git init                                           # if the folder is no repository yet
echo /store/ >> .gitignore                         # the store is no part of the repository
store/giulia branch-settings main git=.:program:
git log -p program
```

Each change of `main` is then a commit, with the reason that the agent gave. In git, each definition has a small number behind its name, such as `get_total₅₄₃₅`, so that the program can come
back from git with the same definitions. Giulia pushes nothing: `git push origin program` is your decision. Do not check this branch out, because then the commits wait.

> **Warning: Giulia has no sandbox.** The code of your agents runs with the rights of the user who started the server, also in a test, and it can call each C library. If you do
> not trust the code, run the server and the agents together in a container or in a virtual machine.

**Keep the clone and the store together.** A store keeps the server that it started with. After you update the clone, the guide can name a command that the store does not have.
[The setup guide](documentation/guide/setup-guide.md#a-store-of-another-version) says how to move a program into a new store.

## Measures

| What | Result |
| --- | --- |
| **An edit of one function,** from the command to the results of its tests, in a program of 10,000 functions | 77 to 91 ms, and 305 ms when the edit reaches all functions. The median of 100 edits on 6 processors. |
| **A task of an agent** in a program of 1.65 MB: 50 runs with Giulia and 50 with text files, git and Julia | 23 s against 54 s for a mean run. Each run solved its task. |
| **The text that the agent reads** in these runs | 21 % more with Giulia, because the agent must first read about Giulia |
| **The speed of the machine code** against stock Julia, as processor time on 2026-12-21 | 0.57 times for the compiler of Giulia. Of ten other programs, four need at most 1.01 times, and the slowest needs 3.1 times. |

The agents with text files had no Julia session that stays open. Such a session would save a part of their time.
[The comparison](plan/done/the-tools-of-an-agent-are-functions.md#1015-the-design-of-the-comparison-in-a-large-program) has the tasks and all numbers.

## What is missing, and what comes later

You can not move a usual Julia project to Giulia today, because the compiler accepts only a part of the language. These parts are planned:

- **The language:** macros, processes, threads, and a part of the type parameters. The library is still small.
- **Live programs:** a program that runs keeps its data when a struct changes.
- **Teams:** two stores share programs and the results of tests.
- **Updates:** a store takes a new version of Giulia.
- **The long-term goal:** [the projectured editor](https://github.com/projectured/projectured-julia) runs in Giulia, and agents develop it while it runs.

No plan covers another system than Linux or another processor than x86-64. [The state of the plans](documentation/requirement/delivery-roadmap.md) says what is built and what is in
work, and [the map of the plans](documentation/requirement/plan-map.md) shows the order in pictures.

## Documentation

| You want to | Read |
| --- | --- |
| understand the ideas | [concepts.md](documentation/design/concepts.md) |
| look up a word | [the glossary](documentation/design/concepts.md#the-words) |
| run a server for a long time: service, backup, disk space, memory | [operation-guide.md](documentation/guide/operation-guide.md) |
| look up a command, or a form of the language | [command-reference.md](documentation/guide/command-reference.md), [language.md](documentation/package/compiler/language.md) |
| know how an agent works with Giulia, and why so | [agent-tools.md](documentation/design/agent-tools.md) |
| know how the system is built | [system-anatomy.md](documentation/design/system-anatomy.md) |
| work on Giulia itself | [orientation.md](documentation/guide/orientation.md) |

[The map of the documents](documentation/README.md) lists all others.

## Report a problem

[Open an issue](https://github.com/projectured/giulia/issues) with the command, its whole answer, and the commit of your clone. A small program that shows the problem helps most. The issues with the
label `night` come from the random comparisons of each night, and not from users.

## Licence

Giulia has the [MIT License](LICENSE). [THIRD-PARTY.md](THIRD-PARTY.md) names the code from other projects.
