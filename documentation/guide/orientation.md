# Orientation

> **Kind:** procedure · **For:** developer · **Status:** current · **Stands on:** [README.md](../README.md)

This guide is for a person or an agent who is new and wants to change Giulia. It says what to read, in which order, and how a change goes from
its first line to `main`.

## Read these first

1. [concepts.md](../design/concepts.md): what a program, an edit, a check and a run are. It takes ten minutes.
2. [system-anatomy.md](../design/system-anatomy.md): the four parts, the two servers, and the way of an edit.
3. [architecture-invariants.md](../rule/architecture-invariants.md): the rules that each change must keep.
4. The plan in [plan/pending/](../../plan/pending/) that you work on, and the document of the part that you change in
   [package/](../package/README.md).

Read [architecture-decisions.md](../design/architecture-decisions.md) when you ask "why is it built this way?". It has an entry for each
decision, with the way that was rejected.

## Find your place

A name with `.gl` is a file of [the tests in Giulia](testing-guide.md#the-tests-in-giulia), and `julia --project test/runtests.jl TestProgramTest ReaderProgramTest LanguageProgramTest` runs all of these files. Each other name is
a test file in Julia.

| You change | Folder | Document | Tests to start with |
| --- | --- | --- | --- |
| what the language accepts | `compiler/Parser.gl`, `Reader.gl`, `Checker.gl` | [language.md](../package/compiler/language.md) | `ReaderTest.gl`, `CheckerTest.gl`, `LanguageTest` |
| names, edits, a merge, a query | `compiler/Binder.gl`, `Edit.gl`, `Merge.gl`, `Query.gl` | [program.md](../package/compiler/program.md) | `BinderTest`, `MergeTest`, `QueryTest` |
| what the compiler keeps after an edit | `compiler/Question.gl` | [questions.md](../package/compiler/questions.md) | `QuestionTest.gl`, `KeptAnswerTest`, `KeptBoundTest`, `KeptCycleTest`, `ProofTest` |
| the machine code | `compiler/Llvm*.gl`, `CodeText.gl` | [machine-code.md](../package/compiler/machine-code.md) | `CodeTest`, `CodeTextTest.gl`, `LanguageTest`, and [comparison/](../../comparison/compare.jl) |
| a run, the memory, a limit | `runtime/` | [runtime.md](../package/runtime/runtime.md), [memory.md](../package/runtime/memory.md) | `TestRunTest`, `LanguageTest`, `ProgramRunTest` |
| a command, the store, a process of the server | `server/`, and `src/` for the server in Julia | [server.md](../package/server/server.md), [store.md](../package/server/store.md) | `NewServerTest`, `ServerTest`, `StoreTest` |
| an instance | `runtime/InstanceRun.c`, `server/Instance.gl`, `compiler/Request.gl`; its update: `server/InstanceUpdate.gl`, `runtime/OldValue.h` | [instance.md](../package/runtime/instance.md) | `InstanceTest`, `OldValueTest`, `InstanceCommandTest`, `RequestTest.gl` |
| a function of the library | `library/` | [library.md](../package/library/library.md) | `LibraryFunctionTest` |
| an executable, the seed | `server/Build.gl`, `server/KeptBuild.gl`, `server/KeptSlots.gl`, `server/ExecutableSlots.gl`, `server/FaultPlace.gl`, `server/Seed.gl`, `server/SeedBlocks.gl`, `runtime/Executable.c` | [executable.md](../package/runtime/executable.md), [seed.md](../package/server/seed.md) | `BuildTest`, `ExecutableSlotsTest`, `ExecutableTaskTest`, `FaultPlaceTest`, `SeedTest`, `CloneTest`, `CloneErrorTest` |

[architecture-rules.md](../rule/architecture-rules.md) says into which part a new piece of code goes.

## The work of a change

1. **Start from a plan.** A change that is more than a fault has a plan in `plan/pending/`. The plan names the requirement that it serves, the
   decisions, the steps, and the proof.
2. **Measure a hard decision.** Write a small probe in `probe/`, and put the result into the plan and into the decision.
3. **Change the code.** A file of `compiler/` and of `server/` uses only the language of today. If it needs a feature more, stop and name it.
4. **Run the tests that the change reaches,** and then the random comparison of the part with much work
   ([testing-guide.md](testing-guide.md#which-command-after-which-change)).
5. **Update the documents in the same commit** ([writing-rules.md](../rule/writing-rules.md#which-document-a-change-updates)).
6. **Mark the step in the plan,** with the facts that the work found. Move the plan to `plan/done/` when each step is done.
7. **Run the test files that your change reaches before a commit:** `julia --project test/runtests.jl <Name>Test …`. GitHub runs all of them [for the land](testing-guide.md#the-land-on-github).

## The rules that are easy to break

- A kept answer is equal to a new one. A change that keeps a new kind of result needs a test with random edits.
- An answer of the compiler reads each input through a question.
- Both servers give the same answer to the same command, so a change of a command changes both.
- A number in a document says what it measures.
- "The owner" stands only for what the owner said or agreed to.

## Where the history is

Source and documents describe what is. How a part came to be is in its plan in [plan/done/](../../plan/done/) or
[plan/pending/](../../plan/pending/), and in the commit messages. [delivery-roadmap.md](../requirement/delivery-roadmap.md) lists the plans with
their state.
