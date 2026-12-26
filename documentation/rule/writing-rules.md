# The documents

> **Kind:** rule · **For:** user, developer · **Status:** current · **Stands on:** [README.md](../README.md)

This document says how a document of Giulia is written: its header, its place, its words, and what the test of the documents checks.

## Three rules

1. **A document describes what is.** The plans in [plan/done/](../../plan/done/) hold how it came to be. A thing that exists only in a plan is
   marked as planned, with a link to the plan.
2. **A change updates the documents in the same commit.** [The table below](#which-document-a-change-updates) says which one.
3. **Cite, do not repeat.** A fact is in one document, and the others link to it.

## The header

Each document starts with its title, this line, and one paragraph that says what the document answers:

```markdown
> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [system-anatomy.md](../design/system-anatomy.md)
```

- **Kind** says what the reader can do with the document:

  | Kind | The document |
  | --- | --- |
  | `why` | says why the project exists |
  | `what` | says what the system must do |
  | `decision` | says why it is built this way, and which other way was rejected |
  | `design` | says how a part works |
  | `rule` | says what a change must keep |
  | `reference` | is a list to look something up in |
  | `procedure` | says how to do a task, in steps |
  | `study` | reports an experiment that is not a decision |

- **For** says who reads the document: `user`, `developer`, or `user, developer`. A user is an agent or a person who writes a program with
  Giulia. A developer changes Giulia itself.
- **Status** is `current`, or `superseded by <document>`.
- **Stands on** names the documents that this document depends on.

## The folders

| Folder | Question |
| --- | --- |
| [requirement/](../requirement/) | What must the system do, and why? |
| [design/](../design/) | How is the whole system built, and why not otherwise? |
| [package/](../package/README.md) | How does one part work? |
| [rule/](../rule/) | What must a change keep? |
| [guide/](../guide/) | How do I do a task? |

A document of a part describes one part. A design document describes what more than one part shares.

## Which document a change updates

| The change | The document |
| --- | --- |
| a new decision, or a decision that is built now | an entry in [architecture-decisions.md](../design/architecture-decisions.md), with the way that was rejected and what shows the claim |
| a new or changed part | the document of the part in [package/](../package/README.md) |
| a new process, or a new way in which two processes talk | [communication-anatomy.md](../design/communication-anatomy.md) |
| a new or changed command | [command-reference.md](../guide/command-reference.md), and its page in the help, [Help.txt](../../runtime/Help.txt) |
| a new command, a new form of the language, or a limit that went away, when an agent that writes a program must know it | [agent-guide.md](../guide/agent-guide.md), which stays short |
| a feature that the front page names as missing, or a number that it shows | [the front page](../../README.md). It names no plan step and no state of a plan. |
| a new or changed requirement, or a new state of one | [accepted-requirements.md](../requirement/accepted-requirements.md) |
| a step of a plan that is done | [delivery-roadmap.md](../requirement/delivery-roadmap.md), [plan-map.md](../requirement/plan-map.md#how-to-change-the-map) with the picture of the step, and the plan |
| a new rule that each change must keep | [architecture-invariants.md](architecture-invariants.md) |
| a new word | [concepts.md](../design/concepts.md#the-words) |
| a new limit, or a limit that went away | the section "Limits of today" of the document of the part |

## The language

- **A text for a user has the English of the manual pages of Linux.** These texts are the front page, the help of the command line, and the documents of [guide/](../guide/) for a
  user. Say first what a thing does, in natural sentences that are easy to read. Then give the options, the limits and an example. The owner decided this on 2026-12-26.
- Write each other text in plain technical English: short sentences, the active voice, simple tenses.
- Use one word for one thing, and the same word each time.
- Do not use an abbreviation that the reader can not know.
- Put a limit where a reader looks for the feature, and not in one list at the end of another document.
- A number says what it measures ([code-quality-rules.md](code-quality-rules.md#a-number-says-what-it-measures)).

## Diagrams

A diagram is in the text when a reader needs it in a terminal: use boxes and arrows of plain characters. A larger diagram is a file of
Graphviz in [design/diagrams/](../design/diagrams/), with its picture beside it. `sh documentation/design/diagrams/build.sh` makes each picture
again. A change of a `.dot` file commits the new `.svg` file too.

## The test of the documents

`julia test/DocumentationTest.jl` runs alone and needs no package. It checks:

- the title in line 1, and the header in line 3;
- that [README.md](../README.md) lists each document of this folder;
- each link to a file or to a heading, in the documents, in the plans, and in the two files at the root of the project;
- that the help of the command line and [command-reference.md](../guide/command-reference.md) have the same commands.

So a document that moves, and a heading that gets other words, need a search for their links first.
