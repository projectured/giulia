# Giulia

A programming language, a compiler and an environment for programs that agents write and people only read.

## Before you work

1. Read [documentation/README.md](documentation/README.md), the map of the documents. Then read
   [concepts.md](documentation/design/concepts.md),
   [system-anatomy.md](documentation/design/system-anatomy.md),
   [architecture-invariants.md](documentation/rule/architecture-invariants.md) and
   [accepted-requirements.md](documentation/requirement/accepted-requirements.md). Read
   [architecture-decisions.md](documentation/design/architecture-decisions.md) for why a part is built as it is, and the document of
   the part that you change in [documentation/package/](documentation/package/README.md).
2. Read the plan in [plan/pending/](plan/pending/) that you work on.

## Rules

- **Keep the documents up to date, in the same commit as the change.** A new decision gets an entry in
  `architecture-decisions.md`, with the way that was rejected and what shows the claim. A new or changed part gets
  its description in the document of its part in `documentation/package/`. A new or changed requirement, and a new state of one, goes into
  `accepted-requirements.md`. [writing-rules.md](documentation/rule/writing-rules.md#which-document-a-change-updates) has the table for each
  other kind of change.
- **Measure a hard decision.** Write a small probe in `probe/`, and put the result into the plan and into the
  decision. If the answer is still not clear, ask the owner.
- **Name the source of a decision.** Write "the owner" only for what the owner said or agreed to. Each other
  choice is a proposal.
- **A kept result must equal a new one.** A change that keeps a new kind of result needs a test with random
  edits, against an empty store or stock Julia.
- **A number says what it measures:** the program, the count of runs, and the median or the range.
- **Code from Julia or from another project** keeps its notice. Check the licence of each file first, and name
  the file and its version in `THIRD-PARTY.md`.
- **Source and documents describe what is.** How it came to be goes into the plan and the commit message.

## Language and names

- Write prose in plain technical English: short sentences, the active voice, one word for one thing.
- A file in the language of Giulia ends in `.gl`, and a file of Julia in `.jl`.
- A function name starts with a verb, a predicate with `is_` or `has_`, and a function that changes something
  ends with `!`. Do not shorten words. [naming-rules.md](documentation/rule/naming-rules.md) has the names of Giulia, and the full rules are the
  [naming rules of projectured](https://github.com/projectured/projectured-julia/blob/main/documentation/rule/naming-rules.md).

## Tests

`julia --project test/runtests.jl` runs all tests in many processes, and `julia --project test/runtests.jl StoreTest BinderTest` runs two files.
Run the files that your change reaches while you work, and all of them before a commit. A path runs a file of your own with all helpers, for
example `julia --project test/runtests.jl /tmp/try.jl`.
All test files have a budget, so that an agent waits at most 60 s for them with 8 free cores. Each file shows the share of the budget that its
instructions used, and a file can use 13 %. A run of all files over the budget ends with exit code 1. When the budget is nearly full, make
room before you add a test: make a test cheaper, move random rounds to the comparison of the part, or ask the owner. Only the owner changes
the budget, in a commit of its own. A test file has no check of a time: a time is a row of `test/run-measures.jl`.
A test file holds only tests and the functions that it alone uses. What two files need goes into a helper file, and the first line of a test
file names its helpers.
Before a land, a change also needs the short random comparison of its part, which takes at most 30 s: for example
`julia --project test/run-comparisons.jl proof` for what the server keeps. The [testing guide](documentation/guide/testing-guide.md#the-random-comparisons)
has the kinds. GitHub runs each kind with many rounds each night, so do no heavy run on this machine unless your plan asks for it.

Before a land, run `julia --project test/run-measures.jl exact` as you run the tests, in a job with 4 cores and 8 GB. It takes about one minute, and its exit
code must be 0. A gain beyond the step of a record needs `run-measures.jl record <measure>`. A loss needs
`record <measure> --reason <text>`, and a loss of more than 2 % against `main` also needs the word of the owner, and then `--owner`. The run lists the
records that the branch makes worse: name them in the report of the land. After a merge of `main` into a branch, run it again. A
conflict in `measure/record.tsv` says that two branches moved one number, so measure the merged code again.
After you write tests for a part of the compiler, look which faults they miss: `julia --project test/run-faults.jl random 20 --in Binder -- BinderTest`.
The report of the next night has more faults of each part.
`julia test/DocumentationTest.jl` runs the check of the documents alone, and needs no package.

After each push to `main`, GitHub runs all test files with the official Julia, in about 5 minutes. Do not wait for it, but read the result before your
session ends: `gh run list --commit <the full number of the commit>`. A red run on `main` is a fault of `main`: the session that pushed corrects it
before more work lands ([the run on GitHub](documentation/guide/testing-guide.md#the-run-on-github)). An open issue with the label `night` is a fault of
`main` too ([the run of each night](documentation/guide/testing-guide.md#the-run-of-each-night)).

The files in `compiler/` use only the part of Julia that the language has. The tests use the machine code that the compiler made of
itself. If the compiler needs a feature more, stop and name it. When a test fails and the cause can be this machine code,
read the results of `SelfCompileTest.jl` first: it compares the machine code with Julia, which runs the same source. `GIULIA_SETTINGS="copy limit=0"` is a setting for a test that must see
which functions an edit alone compiles: no function then holds a copy of another one.
