# The documentation

> **Kind:** reference · **For:** developer · **Status:** current · **Stands on:** every document in this folder

This folder says why Giulia exists, what it must do, how it is built, and why not otherwise. This file is
the map. It lists each document and states the header that each document has.

## The folders

Each folder answers one question, and stands on the folder above it:

```
requirement/   what must the system do, and why
  └─ design/   how is it built, and why not otherwise
       └─ the code
```

The structure is that of the documentation of
[projectured-julia](https://github.com/projectured/projectured-julia/tree/main/documentation). More folders
of that structure come when there is something to put in them: `rule/` for what a change is checked
against, `guide/` for how to do a task, and `study/` for experiments that are not decisions.

## Each document

| Document | Kind | What it answers |
| --- | --- | --- |
| [accepted-requirements.md](requirement/accepted-requirements.md) | what | What must the system do, who asked for it, and how is it measured? |
| [architecture-decisions.md](design/architecture-decisions.md) | decision | Why is it built this way, which other way was rejected, and what shows that? |
| [system-anatomy.md](design/system-anatomy.md) | design | What is the system made of today, and how does an edit go through it? |
| [agent-tools.md](design/agent-tools.md) | design | How does an agent read, change and try a program, which of these tools are built, and how do the planned ones fit? |

## The header

Each document starts with its title, this line, and one paragraph that says what the document answers:

```markdown
> **Kind:** decision · **For:** developer · **Status:** current · **Stands on:** [accepted-requirements.md](requirement/accepted-requirements.md)
```

- **Kind** is `what`, `decision`, `rule`, `design`, `reference`, `procedure` or `study`.
- **Status** is `current`, or `superseded by <document>`.
- **Stands on** names the documents that this document depends on.

The test [DocumentationTest.jl](../test/DocumentationTest.jl) checks the header, the links, and that this map
lists each document.

## Three rules

1. **A document describes what is.** The plans in [plan/done/](../plan/done/) hold how it came to be. A thing
   that exists only in a plan is marked as planned.
2. **A change updates the documents in the same commit.** A new decision gets its entry, and a changed part
   gets its new description.
3. **Cite, do not repeat.** A fact is in one document, and the others link to it.
