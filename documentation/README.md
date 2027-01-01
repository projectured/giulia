# The documentation

> **Kind:** reference · **For:** user, developer · **Status:** current · **Stands on:** every document in this folder

This folder says why Giulia exists, what it must do, how it is built, and why not otherwise. This file is the map. It lists each document with
the question that it answers.

## Where to start

| You want to | Read |
| --- | --- |
| know what Giulia is, in ten minutes | [concepts.md](design/concepts.md) |
| look up a word | [the glossary](design/concepts.md#the-words) |
| write a program with Giulia | [setup-guide.md](guide/setup-guide.md), then [command-reference.md](guide/command-reference.md) and [language.md](package/compiler/language.md) |
| keep a store running: service, backup, disk space, memory | [operation-guide.md](guide/operation-guide.md) |
| let an agent write a program with Giulia | [the front page](../README.md#set-up-your-agents), which gives your agent the [agent-guide.md](guide/agent-guide.md) |
| change Giulia | [orientation.md](guide/orientation.md) |
| start the agent of an area of Giulia, such as the memory or the tests | [work-areas.md](guide/work-areas.md) |
| know what is built and what comes next | [delivery-roadmap.md](requirement/delivery-roadmap.md), and [plan-map.md](requirement/plan-map.md) for the pictures |

## The folders

Each folder answers one question, and stands on the folder above it:

```
requirement/   why does the system exist, and what must it do
  └─ design/   how is the whole system built, and why not otherwise
       └─ package/   how does one part work
            └─ the code
rule/          what must a change keep
guide/         how do I do a task
```

The structure is that of the documentation of
[projectured-julia](https://github.com/projectured/projectured-julia/tree/main/documentation). The plans are not in this folder: a plan in
[plan/pending/](../plan/pending/) says what changes next, and a plan in [plan/done/](../plan/done/) says how a part came to be.

## Each document

### requirement/

| Document | Kind | What it answers |
| --- | --- | --- |
| [product-vision.md](requirement/product-vision.md) | why | Which problem does Giulia solve, and for whom? |
| [accepted-requirements.md](requirement/accepted-requirements.md) | what | What must the system do, who asked for it, and what is true today? |
| [delivery-roadmap.md](requirement/delivery-roadmap.md) | what | What is built, what is in work, and what comes next? |
| [plan-map.md](requirement/plan-map.md) | what | Which step of a plan needs which other step, and what can start now? |
| [work-state.md](requirement/work-state.md) | what | Which branch lands next, which branches are in work or at rest, which faults are open, and which numbers are free? |

### design/

| Document | Kind | What it answers |
| --- | --- | --- |
| [concepts.md](design/concepts.md) | design | What are a program, an edit, a check, a test and a run? Its last section is the glossary. |
| [system-anatomy.md](design/system-anatomy.md) | design | What is the system made of today, and how does an edit go through it? |
| [communication-anatomy.md](design/communication-anatomy.md) | design | Which processes are there, how do they talk, and which files do they share? |
| [architecture-decisions.md](design/architecture-decisions.md) | decision | Why is it built this way, which other way was rejected, and what shows that? |
| [agent-tools.md](design/agent-tools.md) | design | How does an agent read, change and try a program, and why do the tools have their form? |
| [names-and-versions.md](design/names-and-versions.md) | design | How does a name lead to a function, what are a namespace and a group, and what does a version of a function cover? The versions are built, and the namespaces are not. |
| [memory-without-a-search.md](design/memory-without-a-search.md) | design | How could a program get memory back before a search, and how could a part of it run without one? Not built. |
| [memory-with-threads.md](design/memory-with-threads.md) | design | Which memory do the tasks of a program share, which one belongs to one task, and how does a value go from one to the other? Nothing of it is built. |

The folder [design/diagrams/](design/diagrams/) holds the pictures of these documents, as files of Graphviz with their SVG files.

### package/

[package/README.md](package/README.md) is the index of the parts.

| Document | Kind | What it answers |
| --- | --- | --- |
| [compiler/compiler.md](package/compiler/compiler.md) | design | What does the compiler take and give, and which file does which step? |
| [compiler/language.md](package/compiler/language.md) | reference | Which texts does the compiler accept today, and what does the language not have? |
| [compiler/program.md](package/compiler/program.md) | design | What are things, names and places, and how do an edit and a merge change a program? |
| [compiler/questions.md](package/compiler/questions.md) | design | How does the compiler keep an answer, and what does it compute again after an edit? |
| [compiler/machine-code.md](package/compiler/machine-code.md) | design | What does the code of a function look like, and what does it need from its process? |
| [parser/parser.md](package/parser/parser.md) | design | How does a program read code of Giulia when it runs, and what does it get? |
| [parser/run-code.md](package/parser/run-code.md) | design | How does a program run new code in its own process, and what does it need for this? |
| [parser/program-edit.md](package/parser/program-edit.md) | design | How does a program read its definitions and write a new version of itself, and what happens when others edit it too? |
| [parser/program-change.md](package/parser/program-change.md) | design | How does a program that runs change to another version of itself, and what stays in the old one? |
| [parser/program-build.md](package/parser/program-build.md) | design | How does a program write the executable of its next version, and what happens when the build fails? |
| [runtime/runtime.md](package/runtime/runtime.md) | design | What are the forms of the program `giulia`, and how do a test and a program run? |
| [runtime/memory.md](package/runtime/memory.md) | design | Where do the values of a run lie, and how does the run get memory back? |
| [runtime/tasks.md](package/runtime/tasks.md) | design | How do many tasks share the thread of a run, and what keeps a task alive? |
| [runtime/fault-report.md](package/runtime/fault-report.md) | design | How does `explain` find the first call that gives something else? |
| [runtime/profile.md](package/runtime/profile.md) | design | Which functions of a program need its time, and through which calls? |
| [runtime/instance.md](package/runtime/instance.md) | design | How does a process keep the variables of an agent, so that a request takes effect completely or not at all? |
| [runtime/executable.md](package/runtime/executable.md) | design | What is in the file that `giulia build` writes, and how does its run start and end? |
| [server/server.md](package/server/server.md) | design | Which processes does the server in the language have, and how does a request go through them? |
| [server/store.md](package/server/store.md) | design | What does the folder of a store hold, what is each table, and what does `collect` delete? |
| [server/git.md](package/server/git.md) | design | Which files does a program have in git, and how does it come back from them? |
| [server/seed.md](package/server/seed.md) | design | How does a clone start without Julia, and how is a new seed made? |
| [library/library.md](package/library/library.md) | design | Which functions of Julia does the library have, how does a program take them, and what shows that they are right? |
| [julia/julia-package.md](package/julia/julia-package.md) | design | What does the Julia package do, and how does its server work? |

### rule/

| Document | Kind | What it answers |
| --- | --- | --- |
| [architecture-invariants.md](rule/architecture-invariants.md) | rule | Which rules must each change keep, and which test finds a change that breaks one? |
| [architecture-rules.md](rule/architecture-rules.md) | rule | Into which part does a new piece of code go, and what can each part use? |
| [code-quality-rules.md](rule/code-quality-rules.md) | rule | What holds for comments, messages, numbers, tests and copied code? |
| [naming-rules.md](rule/naming-rules.md) | rule | How is a function, a file, a constant, a command or a plan named? |
| [writing-rules.md](rule/writing-rules.md) | rule | How is a document written, and which document does a change update? |

### guide/

| Document | Kind | What it answers |
| --- | --- | --- |
| [orientation.md](guide/orientation.md) | procedure | I am new and want to change Giulia. What do I read, and in which order do I work? |
| [work-areas.md](guide/work-areas.md) | procedure | Which areas of Giulia need care all the time, what does the agent of each one do, and how does it start again? |
| [setup-guide.md](guide/setup-guide.md) | procedure | What does a machine need, and how do I start a server and give the first commands? |
| [operation-guide.md](guide/operation-guide.md) | procedure | How do I run a server for a long time, back up and restore its store, and limit its disk space and memory? |
| [agent-guide.md](guide/agent-guide.md) | procedure | I am an agent. How do I read, change, test and merge a program of Giulia, and what does the language not have? |
| [command-reference.md](guide/command-reference.md) | reference | Which commands are there, and what is the form of each answer? |
| [testing-guide.md](guide/testing-guide.md) | procedure | Which test do I run after a change, and what does each kind of test prove? |
| [debugging-guide.md](guide/debugging-guide.md) | procedure | Something does not work. Where do I look? |
| [build-guide.md](guide/build-guide.md) | procedure | How do I build the program `giulia`, the server for the tests, a new seed and an executable? |

## The rules of the documents

[writing-rules.md](rule/writing-rules.md) has the header that each document starts with, the kinds, and the rules. The three most important:

1. **A document describes what is.** A thing that exists only in a plan is marked as planned.
2. **A change updates the documents in the same commit.**
3. **Cite, do not repeat.** A fact is in one document, and the others link to it.

The test [DocumentationTest.jl](../test/DocumentationTest.jl) checks the header, the links, and that this map lists each document.
