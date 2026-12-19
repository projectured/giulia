# The vision

> **Kind:** why · **For:** user, developer · **Status:** current · **Stands on:** the goals that the owner gave on 2026-12-16

This document says why Giulia exists: which problem it solves, for whom, and what it does in another way than a usual language. The
requirements in [accepted-requirements.md](accepted-requirements.md) state the same goals as rules that can be checked.

## The problem

Many agents develop large programs on one machine. Each agent repeats one cycle: it reads code, changes it, compiles it, and runs the tests. With
a usual language, the cost of this cycle follows the size of the program, and not the size of the edit:

- **Time.** A change of one function compiles a file or a package, loads a program, and runs a test suite. An agent waits, and many agents wait
  at the same time.
- **Memory.** Each agent has a copy of the program, of its compiled code and of its tools in memory. The memory of the machine limits how many
  agents can work.
- **Meaning.** Code is text. A name means what the files of that moment say. Another agent that adds, renames or deletes a thing can give a
  name in my text another meaning, and no tool says so.

These three limits come from one cause. The tools of a usual language were made for a person who types into files. An agent does not need
files. It needs short and exact answers, and a cycle whose cost is the cost of its own change.

## What Giulia does

Giulia is a programming language, a compiler and an environment for programs that agents write and people only read. Five ideas carry it:

| Idea | What it gives |
| --- | --- |
| A program is a set of definitions in a database, and not a set of text files. | The system knows each thing and each use. A name is stored one time, so a new name compiles nothing. |
| A definition never changes. An edit adds a new version. | Each agent has a version of its own, and versions share all that is equal. |
| After an edit, the system computes again only what the edit reaches. | The time of a cycle follows the edit. The size of the program does not decide it. |
| A kept result is equal to a new one. | The system can keep each type, each piece of machine code and each result of a test, and it is still correct. |
| Processes share what is equal. | One more agent, one more version and one more test need only the memory that they write. |

So the cycle of an agent is one command. `giulia set` takes a text, stores a new version of the program, compiles the functions that changed,
runs the tests that the edit reaches, and gives the results in its answer.

## For whom

- **Agents write the code.** An answer of the system is data, an error names its definition, and the language needs no comfort for a person who
  types.
- **People read the code.** The syntax is a subset of Julia, the program goes into git as text, and a person reads it on a web page of git.
- **A person runs a program.** An agent makes one file from a program, and a person starts it on a machine without Giulia.

## What stays as in Julia

A program of Giulia has the syntax of Julia, and a program that the compiler accepts gives the result of stock Julia. Agents write Julia well,
existing code can move one function at a time, and stock Julia checks the compiler. The compatibility goes one way: a Julia program must run in
Giulia with few changes, and a program of Giulia can use more than stock Julia has.

## The long-term goal

Giulia must run the projectured editor, and a simulation IDE that is built on it. These are large programs that many agents develop, and that
run for days. The plans of the language follow from what the editor needs.

The compiler and the server are programs of Giulia themselves. So each gain of the cycle also speeds up the work on the system.

## Where the project is

The project is at its start. [delivery-roadmap.md](delivery-roadmap.md) says what is built, what is in work and what comes next.
