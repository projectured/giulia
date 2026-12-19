# The quality of the code

> **Kind:** rule · **For:** user, developer · **Status:** current · **Stands on:** [architecture-invariants.md](architecture-invariants.md)

This document lists the rules for the form of the code: comments, messages, numbers, tests and copied code. Each rule is short, and holds for the
three languages of the project: Giulia, C and Julia.

## A comment says what is, never what was

Source and documents describe the code as it stands. How it came to be goes into the plan and into the commit message.

- A file starts with a comment that says what the file is, and what it promises.
- A struct has a comment for each field that is not clear from its name.
- A constant has a comment with its unit, such as `# microseconds of processor time for each test`.
- A comment names no plan step, no date and no earlier form of the code.

## A message says what to do

A message for an agent or a person names the problem in the words of the user, and the next step when there is one.

| Do not write | Write |
| --- | --- |
| `invalid input` | ``write a loop as `for name in first:last`, as `for name in values`, or with `while` `` |
| `version mismatch` | `the store has the form 5, and this version of Giulia needs the form 103; use the version that made it, or a new folder` |

A message that many places use is a constant, so a test can compare it.

## A number says what it measures

A number in a document, in a plan or in a commit message names the program, the count of runs, and the median or the range. A time also names
the load of the machine when other work ran. A number without these is not a measure.

## Measure a hard decision

Write a small probe in [probe/](../../probe/) before a decision that depends on a cost. Put the result into the plan and into the decision. If the
answer is still not clear, ask the owner.

## Name the source of a decision

Write "the owner" only for what the owner said or agreed to. Each other choice is a proposal, and the text says so.

## Tests

- A test file holds only tests and the functions that it alone uses. What two files need goes into a helper file. The first line of a test file
  names its helpers.
- A change that keeps a new kind of result needs a test with random edits, against an empty store or stock Julia.
- A new part of the language needs a comparison with stock Julia, also where a run ends with an error.
- After you write tests for a part of the compiler, look which faults they miss: `julia --project test/run-faults.jl random 200 --in Binder -- BinderTest`.
- A test is deterministic. A wait for a result has a bound that holds on a full machine.

[testing-guide.md](../guide/testing-guide.md) has the commands.

## Code from another project

Code from Julia or from another project keeps its notice. Check the licence of each file first, and name the file and its version in the file
`THIRD-PARTY.md` at the root of the project. The project has no such file today, so the first copied file makes it.

## The language of the compiler

The files in `compiler/` and `server/` use only the constructs of [language.md](../package/compiler/language.md). If the code needs a feature
more, stop and name it. The language grows by a plan, and not by the need of one function.

## C

- The program compiles with `-std=c11 -Wall -Wextra`. Leave no warning.
- A function that can not go on calls `fail` with a line that says what the system answered.
- A number that the compiler and the run process share stands in both files with a comment that names the other file.
