# The documents have the structure of projectured

> **Status (2026-12-19):** asked by the owner on 2026-12-19: "update the documentation to the current design. follow the documentation structure
> of projectured. you can use diagrams if that helps." All four steps are done, on the branch `documentation`. The owner said yes to the merge into `main` on
> 2026-12-19. The choices of section 2 are proposals of the assistant.

## 1. The goal

The folder `documentation/` had four documents. One of them, `system-anatomy.md`, had 1,073 lines and described each part of the system. Some
of its places, and some state marks of the decisions, were behind the code. The owner asked for two things:

1. The documents say what the design is today.
2. The folder has the structure of the documentation of projectured: `requirement/`, `design/`, `rule/`, `guide/` and `package/`, with a map
   that lists each document.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The documents follow the structure of projectured, and can have diagrams. | the owner, 2026-12-19 |
| 2 | `requirements.md` gets the name `accepted-requirements.md`, and `design-decisions.md` the name `architecture-decisions.md`, as in projectured. | a proposal of the assistant |
| 3 | The folder of the parts has the name `package/`, as in projectured, with one folder for each part: `compiler/`, `runtime/`, `server/` and `julia/`. Giulia has no packages, so the name is the one of the structure and not of the code. | a proposal of the assistant |
| 4 | The rules that each change must keep get names that start with `GAR-`, beside the `GR-` of the requirements. Each rule states what a decision or a requirement already says. No rule is new. | a proposal of the assistant |
| 5 | The readers in the header are `user` and `developer`, as in projectured. A user is an agent or a person who writes a program with Giulia. | a proposal of the assistant |
| 6 | A diagram is a file of Graphviz in `design/diagrams/` with its SVG file, as in CompilerServer.jl. The diagrams of plain characters stay in the text. | a proposal of the assistant |
| 7 | The limits of today stand at the end of the document of their part, and not in one list. | a proposal of the assistant |

## 3. The steps

- [x] **Step 1: the study.** The documents, the plans and the code, with four audits of the documents against the code: the compiler, the run
  process, the server in the language, and the Julia package with the tests.
- [x] **Step 2: the two names.** `accepted-requirements.md` and `architecture-decisions.md`, with each link to them.
- [x] **Step 3: the new documents.** Section 4 has the map. Each fact that an audit found was checked in the code before it went into a document.
- [x] **Step 4: the check.** `test/DocumentationTest.jl` knows the kind `why`, and passes: the header of each document, the map, and each link
  of the documents, of the plans and of the two files at the root.
  After the documents were written, two more audits read 18 of them against the code and the plans. They confirmed about 330 claims and
  gave ten corrections: the order of the table of files in `compiler.md`, which process builds `giulia`, the limits of a request to an
  instance, the text of a fault answer, one time of a copy, the state of step 6 in the roadmap, and four small ones.

**The merge of `main` before the land.** Between the report and the yes of the owner, `main` got the branch `abstract-types` (4699883):
abstract types, unions, `nothing`, the boxes and the question `ASK_SELECTION`. That branch wrote its new text into the old anatomy. The merge
keeps the short anatomy, and the text is in the documents of the parts: the types, the open types and the selection in `language.md`, the
question in `questions.md`, the descriptions and the boxes in `machine-code.md`, and the three new files in the table of `compiler.md`.

## 4. Where each section of the old anatomy is now

| Section of the old `system-anatomy.md` | Document |
|---|---|
| the introduction, The processes | [system-anatomy.md](../../documentation/design/system-anatomy.md), [communication-anatomy.md](../../documentation/design/communication-anatomy.md) |
| The server that is written in the language | [server.md](../../documentation/package/server/server.md) |
| The commands, The queries, The edits by text | [command-reference.md](../../documentation/guide/command-reference.md) |
| Things, names and places; the merge of Many agents | [program.md](../../documentation/package/compiler/program.md) |
| The way of an edit, The check after an edit, Many agents, the files of `src/` | [julia-package.md](../../documentation/package/julia/julia-package.md) |
| The compiler, its questions and its files | [compiler.md](../../documentation/package/compiler/compiler.md), [questions.md](../../documentation/package/compiler/questions.md) |
| The language | [language.md](../../documentation/package/compiler/language.md) |
| The store, What `collect` deletes | [store.md](../../documentation/package/server/store.md) |
| A program in git | [git.md](../../documentation/package/server/git.md) |
| The machine code | [machine-code.md](../../documentation/package/compiler/machine-code.md) |
| The memory of a run | [memory.md](../../documentation/package/runtime/memory.md) |
| The run of a test, A program that runs, the files of `runtime/` | [runtime.md](../../documentation/package/runtime/runtime.md) |
| The report of a fault | [fault-report.md](../../documentation/package/runtime/fault-report.md) |
| The seed and the start of a clone | [seed.md](../../documentation/package/server/seed.md) |
| An executable | [executable.md](../../documentation/package/runtime/executable.md) |
| The tests, The random comparisons, The faults | [testing-guide.md](../../documentation/guide/testing-guide.md) |
| Limits of today | the section "Limits of today" of each part |

New documents, which had no section before: [product-vision.md](../../documentation/requirement/product-vision.md),
[delivery-roadmap.md](../../documentation/requirement/delivery-roadmap.md), [concepts.md](../../documentation/design/concepts.md),
[instance.md](../../documentation/package/runtime/instance.md), the five documents of [rule/](../../documentation/rule/), and the guides
[orientation.md](../../documentation/guide/orientation.md), [setup-guide.md](../../documentation/guide/setup-guide.md),
[debugging-guide.md](../../documentation/guide/debugging-guide.md) and [build-guide.md](../../documentation/guide/build-guide.md).

## 5. What the study corrected

Each line was behind the code on `main` at 877a0ba.

- **The holders** were "planned" in `agent-tools.md`. They are built, and each read is a copy of the holder.
- **The state marks of nine decisions:** 5, 6, 7, 10, 37, 47, 69, 77 and 86. The instances, the search for free memory, the store that keeps
  all answers, and a process for each request are built.
- **The states of six requirements:** the instances, the own cycle, a local crash, a fixed meaning in git, an executable, and the update of an
  instance.
- **The commands of the instances** were in no table of commands: `start`, `evaluate`, `update`, `forget`, `stop` and `instances`.
- **The store of the server in the language** had no description: form 103, with 22 tables. The table `libraries` stood in the list of the
  server in Julia, which has 11 tables and no such table.
- **`forget`** frees memory at the next search. The document said that it gives none back.
- **The random comparisons** are 20 kinds. The table had 17, without `loads`, `store` and `exchange`, and `CLAUDE.md` said ten.
- **The files** `EmptyStore.gl`, `NoStore.gl`, `Runtime.h`, `TracedRun.h`, `Giulia.jl`, `Runtime.jl`, `ServerBuild.jl`, 13 files of `server/`
  and seven helper files of the tests were in no table.
- **The language** had no list of its own. The table of the plan lacks `Bool`, `if`, `return`, `function f end`, `GC.gc()`, `objectid`,
  `fix_address!` and `free_address!`.
- **The locks of the server in Julia** are three, and the document named one.
- **The exit code 100** of an executable, and the bounds of a traced run, were not in the documents.
- **Two sizes** were those of an older build. The file of the example `count_words` has 51,105 bytes, and not 87,841: a build on 2026-12-19 in
  the worktree of this plan, which also gave the 49,243 bytes of `give_zero` that the plan of the executable has. The seed in git has 1,452
  blocks in 880,342 bytes, and not 1,338 functions in 782,785 bytes.

## 6. What stays open

- The table of the requirements gives [GR-FIXED-MEANING](../../documentation/requirement/accepted-requirements.md#gr-fixed-meaning) the state
  `in part`. Its text names no part that is open now. The owner decides whether the state is `built`.
- Three branches change documents and plans that this work moved: `abstract-types`, `conditions` and `program-by-code`. The last one changes
  7 lines of the old `system-anatomy.md`. A merge of these branches needs these lines in the new documents.
