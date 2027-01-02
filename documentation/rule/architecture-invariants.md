# The invariants

> **Kind:** rule · **For:** user, developer · **Status:** current · **Stands on:** [accepted-requirements.md](../requirement/accepted-requirements.md), [architecture-decisions.md](../design/architecture-decisions.md)

This document lists the rules that each change must keep. A change that breaks one of them does not fail with a clear message at once: it gives
a wrong kept answer, a program that differs from Julia, or a fault in another process. So each rule names the test that finds such a change.

Each rule has a permanent name that starts with `GAR-`, to cite in a plan, in a review and in a commit message. A name is never used for another
rule. A product requirement has a name that starts with `GR-`, and stands in [accepted-requirements.md](../requirement/accepted-requirements.md).

This document adds no decision. Each rule states what a decision or a requirement already says, in the form of a check.

## Index

| Name | Rule |
| --- | --- |
| [GAR-KEPT-EQUALS-NEW](#gar-kept-equals-new) | A kept answer is equal to a new one |
| [GAR-READ-THROUGH-A-QUESTION](#gar-read-through-a-question) | An answer of the compiler reads each input through a question |
| [GAR-NO-GLOBAL-STATE](#gar-no-global-state) | The compiler and each program keep no state outside their arguments |
| [GAR-NAME-STORED-ONCE](#gar-name-stored-once) | A name is stored one time, and a use holds the number of its thing |
| [GAR-NUMBER-NEVER-USED-AGAIN](#gar-number-never-used-again) | The number of a thing, of a slot and of a program is never used for another one |
| [GAR-MADE-DATA-ONLY-GROWS](#gar-made-data-only-grows) | The form of the data that somebody made only grows |
| [GAR-ALL-OR-NOTHING](#gar-all-or-nothing) | An edit and a request take effect completely, or not at all |
| [GAR-CODE-HOLDS-NO-ADDRESS](#gar-code-holds-no-address) | A block of machine code holds no address |
| [GAR-CODE-STAYS-WHILE-CALLED](#gar-code-stays-while-called) | Machine code goes only when no process can call it |
| [GAR-RESULT-OF-JULIA](#gar-result-of-julia) | A program that the compiler accepts gives the result of stock Julia |
| [GAR-RESULT-DEPENDS-ON-CODE](#gar-result-depends-on-code) | The result of a test depends only on the code |
| [GAR-FAULT-ENDS-ONE-PROCESS](#gar-fault-ends-one-process) | A fault ends only the process of its own work |
| [GAR-COMPILER-IN-ITS-LANGUAGE](#gar-compiler-in-its-language) | The compiler uses only its own language, and it does no work with the outer world |
| [GAR-SERVERS-AGREE](#gar-servers-agree) | Both servers give the same answer to the same command |
| [GAR-TREE-DECIDES-TEXT](#gar-tree-decides-text) | The tree alone decides how the code looks |

## The compiler and its answers

### GAR-KEPT-EQUALS-NEW

**A kept answer is equal to a new one.** An answer is a check, a result type, the text for LLVM, a key, a block of machine code, the result of
a test. When the system uses a kept one, a new computation must give the same.

- **Stands on:** [GR-CORRECT-REUSE](../requirement/accepted-requirements.md#gr-correct-reuse), which no other requirement is traded against.
- **The one exception:** the result of a test that used something outside of the program, such as the clock of the system, because no record can hold what the system would give now. An answer counts
  each such result, and `giulia test <branch> --again-outside` runs these tests again ([decision 180](../design/architecture-decisions.md#180-a-test-has-a-clock-of-its-own)).
- **A change that keeps a new kind of answer** needs a test with random edits, against an empty store or stock Julia.
- **Kept by:** [ProofTest.jl](../../test/ProofTest.jl), [KeptAnswerTest.jl](../../test/KeptAnswerTest.jl), [KeptBoundTest.jl](../../test/KeptBoundTest.jl), [KeptCycleTest.jl](../../test/KeptCycleTest.jl),
  [QuestionTest.jl](../../test/QuestionTest.jl), and the random comparisons `proof`,
  `questions`, `store` and `builds` ([testing-guide.md](../guide/testing-guide.md#the-random-comparisons)).

### GAR-READ-THROUGH-A-QUESTION

**An answer of the compiler reads each input through a question.** The record of an answer lists what it read. A read that goes around the
questions is not in the record, so an edit of that input leaves a stale answer.

- **Stands on:** [decision 5](../design/architecture-decisions.md#5-the-compiler-records-what-it-reads),
  [decision 28](../design/architecture-decisions.md#28-a-record-holds-the-compiler-functions-that-made-the-answer-and-no-others).
- **In the code:** a function that computes an answer gets its inputs with `ask` and the functions `ask_…` of
  [Question.gl](../../compiler/Question.gl). A setting of the compiler and the version of a library are inputs too
  ([questions.md](../package/compiler/questions.md)).
- **Kept by:** the same tests as [GAR-KEPT-EQUALS-NEW](#gar-kept-equals-new).

### GAR-NO-GLOBAL-STATE

**The compiler and each program keep no state outside their arguments.** The language has no global variable. The value of a constant never changes.

- **Stands on:** [decision 11](../design/architecture-decisions.md#11-no-global-state-and-no-macros-for-now),
  [decision 48](../design/architecture-decisions.md#48-scoped-values-and-no-other-global-state),
  [decision 266](../design/architecture-decisions.md#266-a-program-computes-the-value-of-a-constant-at-its-first-use-and-nothing-can-change-it).
- **In the code:** a program computes the value of a constant at its first use, without an effect that the program can see, and puts it into read-only memory.
- **Why it matters:** a copy of a process, a holder and a kept result are all correct only because a function depends on its arguments alone.
- **Kept by:** the parser, which refuses each other form with the message ``the top level holds only `struct`, `abstract type`, `primitive type`, `maintains`, `function`, `macro`, `const`, `keeps`, `precompile` and the call of a macro ``
  ([Parser.gl](../../compiler/Parser.gl), [language.md](../package/compiler/language.md)).

### GAR-COMPILER-IN-ITS-LANGUAGE

**The compiler uses only its own language, and it does no work with the outer world.** The files of `compiler/` open no file, no socket and no
database, and they call neither LLVM nor git. A server does this work.

- **Stands on:** [decision 10](../design/architecture-decisions.md#10-the-compiler-is-written-in-giulia-and-julia-runs-it-first).
- **If the compiler needs a feature that the language does not have,** stop and name the feature. Do not use a feature of Julia.
- **Kept by:** the kind `compiler` of [comparison/](../../comparison/compare.jl), which compares the machine code of the compiler with its source in stock Julia. Each server of
  the tests runs this machine code too.

### GAR-TREE-DECIDES-TEXT

**The tree alone decides how the code looks.** The printer decides each space and each line end. A comment and the spelling of a number stand
beside the tree as notes.

- **Stands on:** [decision 39](../design/architecture-decisions.md#39-a-comment-stands-beside-the-tree),
  [decision 40](../design/architecture-decisions.md#40-the-tree-alone-decides-how-the-code-looks).
- **Kept by:** [PrinterTest.gl](../../test/PrinterTest.gl) and the kind `printer` of [comparison/](../../comparison/compare.jl): the printed text gives the same tree, the same
  notes and the same bytes again.

## The program and the store

### GAR-NAME-STORED-ONCE

**A name is stored one time, and a use holds the number of its thing.** A content is a text with numbers in the place of names. So a new name
changes no content and compiles nothing. Only a test that finds a field by its name can need a new run after it.

- **Stands on:** [GR-FIXED-MEANING](../requirement/accepted-requirements.md#gr-fixed-meaning),
  [decision 43](../design/architecture-decisions.md#43-a-content-is-a-text-with-numbers-in-the-place-of-names),
  [decision 44](../design/architecture-decisions.md#44-a-name-has-its-number-only-where-the-name-is-not-enough).
- **In the code:** a function that needs the name of a thing asks for it. It does not read a name out of a content
  ([program.md](../package/compiler/program.md)).
- **Kept by:** [BinderTest.jl](../../test/BinderTest.jl) and the random comparison `binder`: after each edit, each use that meant a thing before
  means the same one.

### GAR-NUMBER-NEVER-USED-AGAIN

**The number of a thing, of a slot and of a program is never used for another one.** A kept answer, a block of machine code and a file in git
name these numbers, and they can live longer than the thing. The numbers of the slots start again only when a server throws all computed tables and all
machine code away.

- **Stands on:** [decision 19](../design/architecture-decisions.md#19-a-slot-is-named-by-what-the-caller-knows),
  [decision 70](../design/architecture-decisions.md#70-git-has-the-program-as-text-with-the-numbers).
- **Kept by:** [CollectTest.jl](../../test/CollectTest.jl) and the random comparison `collect`: after `collect`, the answers are those of a store
  that keeps all.

### GAR-MADE-DATA-ONLY-GROWS

**The form of the data that somebody made only grows.** A new version of Giulia can add a table or a part of a thing. It never changes or removes one, and it
never adds a column. Each version must read what an older one wrote, with the same meaning.

- **Stands on:** [decision 148](../design/architecture-decisions.md#148-the-form-of-the-data-that-somebody-made-only-grows).
- **In the code:** `MADE_TABLES` in [Store.gl](../../server/Store.gl) has these tables, and `COMPUTED_TABLES` has the others. So each new table says its kind.
  A table that names a program also gives it a row in `kept`. It holds a text, and never the number of one.
- **It also holds for three functions:** the hash of a text, the line of a program and the long number of a group. Their values are in these tables.
- **Kept by:** [StoreFormTest.jl](../../test/StoreFormTest.jl) and the random comparison `forms`.

### GAR-ALL-OR-NOTHING

**An edit and a request take effect completely, or not at all.** A refused edit changes nothing. An edit that a signal ends leaves the program
before it or the program after it. A request of an instance that fails changes no variable.

**The only exception is a request without a backup.** When it fails, the changes that it made to the values of the instance stay, and the answer says so.
The agent chooses this, in one of two ways:

- It starts the instance with `giulia start --no-backup`.
- *Planned:* it sends a request without `--copy` to an instance that has a code for `--close`, such as a program with a window
  ([the plan](../../plan/pending/a-live-program-takes-a-changed-struct.md#37-a-program-that-a-person-starts)).

An edit of a branch has no exception, also when it belongs to such a request. An update has none.

**The answer comes before the store.** A request that changes a branch makes its answer before the change holds: what changed, the errors and the
warnings. So a fault of the server in the answer changes nothing. The tests run after the store, and a fault in their run is a part of the answer.

- **Stands on:** [decision 37](../design/architecture-decisions.md#37-the-code-of-a-request-runs-in-the-instance-and-a-copy-is-the-backup),
  [decision 45](../design/architecture-decisions.md#45-each-edit-names-the-program-that-it-was-made-from),
  [decision 77](../design/architecture-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store).
- **In the code:** an edit writes its program, its check and the move of its branch in one transaction, and makes its answer before the end of this
  transaction. An instance makes a copy of itself before the code of a request runs.
- **Kept by:** the tests "a process of the server that gets SIGKILL stops only its own work" and "a fault in the answer of a request changes no branch" of
  [NewServerTest.jl](../../test/NewServerTest.jl), the second one also of [ServerTest.jl](../../test/ServerTest.jl), and
  [InstanceTest.jl](../../test/InstanceTest.jl), which stops an instance at each of its 13 points.

## The machine code and the run

### GAR-CODE-HOLDS-NO-ADDRESS

**A block of machine code holds no address.** Each address comes from the program table when the code runs. So a block has the same bytes in
each process, and the hash of its text for LLVM can be its key.

- **Stands on:** [decision 3](../design/architecture-decisions.md#3-a-call-goes-through-a-table),
  [decision 4](../design/architecture-decisions.md#4-the-key-of-machine-code-is-the-hash-of-its-only-input),
  [decision 29](../design/architecture-decisions.md#29-the-text-for-llvm-is-the-key-of-the-machine-code).
- **In the code:** the text for LLVM must not name a function of the C library, and each thing in the text that can differ between two runs
  must be a part of the text ([machine-code.md](../package/compiler/machine-code.md)).
- **Kept by:** [CodeBlock.gl](../../server/CodeBlock.gl) in both servers, which refuses a block that needs something
  outside it, [Llvm.gl](../../server/Llvm.gl), which compiles a function with a table of addresses again without tables, and the kind `compiler` of [comparison/](../../comparison/compare.jl), which makes the same text for LLVM two times, as machine code and in stock Julia.

### GAR-CODE-STAYS-WHILE-CALLED

**Machine code goes only when no process can call it.** A test run, a program that runs, an instance and an executable can call the code of
their program table.

- **Stands on:** [decision 32](../design/architecture-decisions.md#32-machine-code-goes-only-when-no-process-can-call-it),
  [decision 80](../design/architecture-decisions.md#80-the-code-file-has-a-number-and-collect-writes-a-new-one).
- **In the code:** [store.md](../package/server/store.md#what-collect-deletes) says how each server keeps the rule.
- **Kept by:** [CollectTest.jl](../../test/CollectTest.jl), [ProgramRunTest.jl](../../test/ProgramRunTest.jl) and the random comparison `programs`.

### GAR-RESULT-OF-JULIA

**A program that the compiler accepts gives the result of stock Julia,** also when the run ends with an error. The compiler can reject a
program of Julia. It can not accept one and give another result. The only exceptions are the ones that
[decision 1](../design/architecture-decisions.md#1-a-subset-of-julia-with-the-same-result) lists.

- **Stands on:** [GR-JULIA-PROGRAMS](../requirement/accepted-requirements.md#gr-julia-programs),
  [decision 1](../design/architecture-decisions.md#1-a-subset-of-julia-with-the-same-result).
- **A new part of the language** needs a test that compares it with stock Julia, also at its limits.
- **Kept by:** [LanguageTest.gl](../../test/LanguageTest.gl) with the results of stock Julia, [LanguageTest.jl](../../test/LanguageTest.jl), [ReaderComparisonTest.jl](../../test/ReaderComparisonTest.jl),
  the kinds of [comparison/](../../comparison/compare.jl), and the random comparison `memory`.

### GAR-RESULT-DEPENDS-ON-CODE

**The result of a test depends only on the code.** The stack always has the same size, the time limit counts processor time, and the memory is
one region of a fixed size. A result that ended at a limit of the machine is not kept, and an answer counts each kept result that something outside of the program can change. A result that the kind of the processor can change holds only for this kind
([decision 141](../design/architecture-decisions.md#141-the-result-of-a-test-holds-on-each-kind-of-processor-but-not-when-c-gets-or-gives-a-float)). Planned: a file that a test reads is an input of its result, and the record holds its hash
([decision 62](../design/architecture-decisions.md#62-a-file-that-a-test-reads-is-an-input-of-its-result)).

- **Stands on:** [decision 14](../design/architecture-decisions.md#14-a-test-result-depends-only-on-the-code),
  [decision 61](../design/architecture-decisions.md#61-each-test-is-deterministic).
- **In the code:** the store keeps the outcomes `passed` and `failed`, and `stopped` for an error of the program. The result of a test that called a C function can be old, unless the program
  declares that the function depends only on its arguments ([runtime.md](../package/runtime/runtime.md#the-run-of-a-test)).
- **Kept by:** [TestRunTest.jl](../../test/TestRunTest.jl) and the random comparisons `proof` and `again`.

### GAR-FAULT-ENDS-ONE-PROCESS

**A fault ends only the process of its own work.** A test that crashes ends its copy. In the server in the language, a request that crashes
ends its process, and the agent gets the reason.

- **Stands on:** [GR-LOCAL-CRASH](../requirement/accepted-requirements.md#gr-local-crash),
  [decision 15](../design/architecture-decisions.md#15-a-test-runs-in-a-copy-of-a-process-in-c),
  [decision 77](../design/architecture-decisions.md#77-each-request-has-a-process-of-its-own-which-writes-the-store).
- **The exception of today:** in the server in Julia, a crash of the compiler ends the server.
- **Kept by:** [TestRunTest.jl](../../test/TestRunTest.jl) and [NewServerTest.jl](../../test/NewServerTest.jl).

## The two servers

### GAR-SERVERS-AGREE

**Both servers give the same answer to the same command,** while the project has two servers. The exceptions are the commands that only the
server in the language has.

- **Stands on:** [decision 10](../design/architecture-decisions.md#10-the-compiler-is-written-in-giulia-and-julia-runs-it-first),
  [decision 84](../design/architecture-decisions.md#84-only-the-server-in-the-language-writes-a-seed-or-an-executable).
- **A change of a command** changes both servers in the same commit.
- **Kept by:** the random comparisons `servers`, `store` and `exchange`.
