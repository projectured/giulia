# The converter is a tool of Giulia

> **Status (2026-12-30):** written after a question of the owner, and approved by the owner on the same day. Section 2 says which decisions are the owner's. All others are proposals of the
> assistant, and the owner approved them with the plan. The probe of step 1 is done. No file moved, and steps 2 to 5 wait for the lands of section 6.

## 1. The goal

The converter reads the sources of a Julia program and writes each definition in the language of Giulia. It is a general program: it names no program that it reads, and a test
checks this. But it stands in the repository of the ProjecturEd editor, in the folder `tool/converter`, together with the rules for this editor.

This has three costs:

- **A user of Giulia does not find it.** A person who wants to move a Julia program must take a copy of an editor first.
- **The converter and the language change apart.** The converter fits one fixed commit of Giulia, which a person moves by hand. Between 2026-12-25 and 2026-12-29 this
  happened eight times. Between two moves, a form that the language got has no use in the converter.
- **The table of the converter gets old.** It says what Giulia refuses. Nothing in this repository shows that a change of the language makes a row of the table wrong.

This plan answers one question:

**Can a person take a clone of Giulia and a Julia program, and get a report and a store with that program, without a copy of ProjecturEd?**

The plan adds no feature to the converter, and it changes no text that the converter writes.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The general converter belongs to Giulia. | the owner, 2026-12-30: "I think it should be in Giulia, no? This is a generic program which is useful for any Giulia user who wants to port a Julia program, no?" |
| 2 | This plan describes the move of the general converter into this repository, as an optional tool that needs Julia, after the open converter branches are on `main` of ProjecturEd. | the owner, 2026-12-30, who said "Yes" to the question for such a plan |
| 3 | The converter gets the MIT License of Giulia. | the owner, 2026-12-30, who said "Yes" to the question for the approval of this plan with this licence |

The converter must be a Julia program, because it asks Julia for the names, the types and the macros of the program that it reads. The owner decided on 2026-12-17 that
[Giulia moves away from Julia completely](the-system-needs-no-julia.md#2-what-is-decided), with stock Julia as an optional check for some time. So the converter is one more optional use of Julia, and it stays
longer than the check. The goal of that plan does not change: a person can clone, start, change and test Giulia on a machine that has no Julia.

All other choices are proposals of the assistant:

| | Proposal | What it replaces, and why |
|---|---|---|
| 4 | The converter gets the folder `converter/` in the root folder, beside `comparison/`. | `tool/converter`, as in ProjecturEd. This repository has a folder `tools/` with a program of Giulia, and each part has a folder in the root. |
| 5 | It is a part of this repository. | A repository of its own. The converter and the language change together, and a third repository needs a fixed commit too. |
| 6 | No other part of Giulia uses a file of `converter/`, and a test checks this. | A rule in a document only. |
| 7 | The converter fits the Giulia of its own commit. | A file with a fixed commit in this repository. Then the converter could be older than the language beside it. |
| 8 | A land runs the tests of the converter only when it changes a file in `converter/`. Each night runs them on `main`. | The tests in each land. A change of the language then waits until somebody repairs the converter. |
| 9 | The tests of the converter stay in Julia. | The rule that a new test is a test in Giulia. These tests run Julia code and compare it with its converted text, so they can not run without Julia. |
| 10 | The history of the converter comes along. | One commit with all files. The reasons for the rules of the converter are in the messages of its commits. |
| 11 | The rules, the measurements and the daily run for the editor stay in ProjecturEd. | All files here. Giulia then needs the packages of the editor for its tests. |

## 3. What moves

Counted on 2026-12-30, on the branch `converter-connections` of ProjecturEd at 7bf32a067.

| Part in ProjecturEd | Files | Lines | Place after the move |
|---|---:|---:|---|
| `source/`, the program | 54 | 13,782 | `converter/source/` |
| `write-report.jl`, `write-program.jl`, `write-day.jl`, `write-method-list.jl` | 4 | 107 | `converter/` |
| `support/`, functions that a converted program gets | 12 | 3,889 | `converter/support/` |
| `library/`, replacements for the packages HTTP, URIs, JSON, StructUtils, ModelContextProtocol and AgentClientProtocol | 6 | 1,154 | `converter/library/` |
| `test/`, with the sample programs | 58 | 10,131 | `converter/test/` |
| `rule/`, the rules of the editor and its windows | 32 | 10,315 | stays |
| `measure/`, `measure-cycle.jl`, `measure-giulia.jl`, `measure-editor.jl` and `compare-cell-graphs.jl` | 50 | 5,600 | stays |
| `editor-report.md`, `editor-thin-chain.md`, `cells-report.md`, `giulia-commit` | 4 | | stays |

The program uses only the standard library of Julia, and no package. The tests of `test/package/` need the packages that they test, so they run only by hand, as today.

[The guide of the converter](https://github.com/projectured/projectured-julia/blob/main/documentation/guide/converter-guide.md) has 1,465 lines. It moves to `documentation/guide/converter-guide.md`, without
the sections about the editor: the pictures and the window of the JSON editor, its folder for another computer, the graphs of cells, and the part of the daily run that is
about the reports. These stay in ProjecturEd, with a link to the guide here.

## 4. How the two repositories work together after the move

ProjecturEd keeps its file `giulia-commit`. It names one commit of this repository, and the daily run of ProjecturEd takes the language and the converter from it:

```bash
julia --project=environment/all ../giulia/converter/write-day.jl tool/converter/rule/EditorRules.jl ../giulia/giulia day
```

Today a rule file gets the type `ProgramRules` from the command that includes it, so the rule files need no change. Six scripts of ProjecturEd include
`source/ConverterModule.jl` with a path: two measurements, and the four that build and test the windows. Step 2 gives them one place for this path.

**A change of the language with its change of the converter is one commit here.** The table of the converter then changes together with the language.

**A change of the converter for a rule of the editor needs two lands:** first the general part here, then the rule in ProjecturEd with the new commit in `giulia-commit`. This is the
largest cost of the move. From 2026-12-22 to 2026-12-30, 371 commits on `main` of ProjecturEd changed the converter: 227 only the general part, 87 only the part of the editor, and 57 both. So
about one commit of seven needs two lands.

## 5. What a land and a night run

| Change of a land | Today | After the move |
|---|---|---|
| only files in `converter/` | does not exist | the check of the documents, and one job with the tests of the converter. The four jobs with the tests of Giulia do not run. |
| files in `converter/` and others | does not exist | all jobs of today, and the job of the converter beside them |
| no file in `converter/` | all jobs of today | the same |

**The job of the converter** installs stock Julia, builds `giulia`, and runs `converter/test/run-tests.jl` with it. In four runs on GitHub from 2026-12-26 to 2026-12-29, these tests needed 510, 624, 915
and 1,146 s. The runs with 624 and 1,146 s had a test that did not pass. So the job needs 10 to 20 minutes with its preparation. The last two lands of Giulia with code needed 14 and 32 minutes, so a job beside the others
makes a land hardly longer. It takes one of the jobs that GitHub runs at a time.

**Each night** runs the same job on `main`. When the language changed and the converter did not follow, the job is red. It then makes an issue with the label `night`, as each other fault of the night. The session that
works on the converter repairs it. A land of the language does not wait for this.

## 6. The order

The move starts when these branches of ProjecturEd are on its `main`. They all change the general part, and the order is the one of their lands:

1. `converter-text-address`, `converter-base-functions`, `converter-package-forms`, `converter-read-only-lists`, `converter-macro-refusals`
2. `converter-connections`
3. `converter-loops-in-julia`

`converter-open-junctions`, the first of this row, is on `main` since 2026-12-30.

The branch `whole-executable` changes 32 files of the general part too, and it can stay open for longer. The move does not wait for it: its general part follows in step 5.

The probe shows that git can carry each open branch over (section 9). So the order is no need of git. It keeps the converter in one place while two sessions work on it, and each branch lands with the tests that it knows. No new long
branch starts on the general part before the move.

## 7. The steps

- [x] **Step 1: the probe.** Does a move keep the history, and can a branch that is still open follow? [Section 9](#9-what-the-probe-gave) has the answer.
- [ ] **Step 2: ProjecturEd finds the converter in one place.** A file in ProjecturEd gives the path of `ConverterModule.jl`, and the six scripts use it. The report writes the commit of the converter
  beside the commit of Giulia.
  *Done when* the tests of the windows and the daily run pass with no other change.
- [ ] **Step 3: the converter comes into this repository.** The script of the probe makes a branch with the history and the folder `converter/`. The branch also gets the job of the land and of the night, the test of proposal 6, the guide, the document
  `documentation/package/converter/converter.md`, and the entry in [architecture-decisions.md](../../documentation/design/architecture-decisions.md). The front page, [system-anatomy.md](../../documentation/design/system-anatomy.md), [setup-guide.md](../../documentation/guide/setup-guide.md),
  [testing-guide.md](../../documentation/guide/testing-guide.md) and [work-areas.md](../../documentation/guide/work-areas.md) name the converter. [THIRD-PARTY.md](../../THIRD-PARTY.md) names each file with code of another project (section 8).
  *Done when* four things hold: the tests of the converter pass with the `giulia` of the same commit; a clone starts on a machine without Julia, as before; the moved converter and the one of ProjecturEd write the same
  text for the whole editor, byte for byte; and the search for private names and home paths finds nothing, in the files and in the history that comes along.
- [ ] **Step 4: ProjecturEd uses the converter of Giulia.** The general part goes out of ProjecturEd, `giulia-commit` names the commit of step 3, and the workflow, the guide and the plan of the port follow.
  *Done when* the daily run is green, and its report has the counts of the run before.
- [ ] **Step 5: the open branches follow.** The script of the probe makes a branch of Giulia from each branch that still changes the general part. The rest of the branch, such as a rule of the
  editor, stays in ProjecturEd. A branch follows in this way only when the search of step 3 finds nothing in its whole history. `whole-executable` lands in ProjecturEd from a new
  branch with new commits, so its general part comes from that branch.
  *Done when* no open branch of ProjecturEd changes a file of the general part.

Steps 3 and 4 land on the same day. Between them, no other branch changes the converter.

**The way back:** until step 4 is on `main`, ProjecturEd has its own copy, and nothing depends on the new folder. After step 4, one revert in ProjecturEd brings the copy back.

## 8. The licences

Giulia has the MIT License, and ProjecturEd has the Mozilla Public License 2.0. All commits of the converter have one author, the owner. So the owner could decide alone, and
gave the converter the MIT License on 2026-12-30. With the other licence, a converted program would contain the files of `support/` under the Mozilla Public License, and each user who ports a program would have to follow it for
these files. The commit of the move in step 3 says that the files get the MIT License.

The files in `library/` replace functions of the packages HTTP, URIs, JSON, StructUtils and ModelContextProtocol, and some files in `support/` follow functions of Julia. All of these projects have the MIT License. Step 3 looks at each file,
and names it in `THIRD-PARTY.md` with its version when it follows the code of the other project.

## 9. What the probe gave

The script `probe/move-converter-history.py` writes the history of `tool/converter` again, with the new path in each commit and without the files that stay. It comes into this repository with step 3. The probe ran on 2026-12-30 with `main` of
ProjecturEd at 2c51de9b1, in copies of both repositories. A run needs about 45 s.

| Question | Answer |
|---|---|
| Which commits come along? | 372 of the 464 commits of the folder. The other 92 change only files that stay. |
| Are the files equal to those of ProjecturEd? | Yes, each one. |
| Does the log of a file have its history? | Yes. `git log` of `converter/source/ValueText.jl` has 159 commits, as in ProjecturEd. |
| Has the history a private name or a home path? | No. The search read all messages, authors and lines of the 372 commits. |
| Can an open branch follow? | Yes. The script gives an equal commit the same identifier in each run, so git finds the common commit of two branches. The merges of `converter-connections`, `converter-loops-in-julia` and `whole-executable` had no conflict, and each gave the same files as the merge in ProjecturEd. The last one was only a trial in a copy, because step 5 takes its general part from a new branch. |

**The first way was worse.** `git subtree add` alone keeps the old paths in the old commits. Then `git log` of a file shows only the commit of the move, and the files of the editor come along in the history.

**The guide does not come with its history,** because it is not in the folder `tool/converter`. The commit that brings it names its last commit in ProjecturEd.

## 10. What the plan leaves out

- **A command `giulia convert`.** The converter stays a set of Julia scripts. A command needs an answer to the question which Julia and which project it takes.
- **Fewer forms in the converter.** [The converter of ProjecturEd gets smaller](the-converter-of-projectured-gets-smaller.md) has this work.
- **A converter without Julia.** It needs the types and the macros of a program that only Julia can load.
