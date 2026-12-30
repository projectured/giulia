# The areas of the work

> **Kind:** procedure · **For:** developer · **Status:** current · **Stands on:** [orientation.md](orientation.md), [testing-guide.md](testing-guide.md), [accepted-requirements.md](../requirement/accepted-requirements.md)

This document lists the areas of Giulia that need care all the time, and it says what the agent of each area does. With it, the owner can start the agent of an area again at any
moment, also when its session is lost.

An area is not a plan. A plan has steps, and it ends. An area keeps one property of the system good while all plans change the system, so it has no end. The macros or the matrices
are plans: they belong to the area [Compiler](#compiler) or [Library](#library) while they are in work, and they need no area of their own.

## Start an agent

Give a new session this text, with the name of the area:

```
You are the agent "Giulia memory management". Work in the repository giulia.
Read documentation/guide/work-areas.md, take this area, and do its first round.
```

The first round is the same in each area, and it changes nothing:

1. **Read** [CLAUDE.md](../../CLAUDE.md), [the rules for each area](#the-rules-for-each-area), the section of your area, and the documents that it names.
2. **Find the open work of your area.** The names of the plans in [plan/pending/](../../plan/pending/) are sentences, so the list of the files is enough to find yours.
   [The plan map](../requirement/plan-map.md) has their state. `git worktree list` and `git branch --no-merged main` show the work that is not on `main`. The plan on such a branch is
   newer than the one on `main`.
3. **Look at the signals of your area.** Each section names them.
4. **Report to the owner** in at most 15 lines: what is good, what is open, and the one thing that you propose to do first.
5. **Tell the coordinator** that the area has an agent again. Then wait for the word of the owner.

### One session can hold more than one area

Name all of them in the text for the session. With these eight sessions, each area has an agent:

| Session | Areas |
| --- | --- |
| Giulia coordinator | Coordination |
| Giulia plans | Plans, Documentation |
| Giulia adversarial | Adversary, Security and licences |
| Giulia simplify | Simplification |
| Giulia compiler | Compiler, Compatibility, Library |
| Giulia optimization | Performance, Memory management |
| Giulia server | Server and store, Tests and CI, Agent tools, Live programs, Versions and teams |
| Giulia projectured | The first large program, Executables, Releases and platforms |

The Adversary never shares a session with an area that builds, because nobody finds the holes in their own work. Simplification has a session of its own for the same reason: the author of a
part sees why each special case is there, and a fresh reader sees that one rule could cover them.

## The rules for each area

- **The owner decides** about the start of a step, a land, a push, a new limit, and a change of a written rule. A "yes" holds only for what the question named.
- **One step has one session.** Ask the coordinator before you start, so that two agents do not change the same part.
- **Answer the Adversary.** For each point, repair the work or give the reason why it is right. Do not leave a point open.
- **The one who finds a fault does not repair it in another area.** Give that area the smallest program that shows the fault, the expected result, and the commit.
- **The repository holds the state, and not the session.** Write each decision, number and open point into the plan, and commit it on your branch. A session can end at any moment, and
  the next one knows only what is written.
- **Work in a worktree of your own,** and give each long run a limit of time and memory. The heavy tests run on GitHub.
- **Stop when nothing is open.** When the signals are good and no step has the word of the owner, report this in two lines and end the round. An area does not look for work to stay busy.

## The areas

| Area | Name of the session | The question that it keeps answered | When it works |
| --- | --- | --- | --- |
| [Coordination](#coordination) | Giulia coordinator | Who does what now, and what lands next? | always |
| [Plans](#plans) | Giulia plans | Do all plans together lead to the goal, without an overlap and without a contradiction? | always |
| [Adversary](#adversary) | Giulia adversarial | Where is the system wrong, where is the work of an agent wrong, and which requirement or decision is not right any more? | always |
| [Simplification](#simplification) | Giulia simplify | Can the same behavior come from less code, with fewer special cases and with parts that combine? | always |
| [Compatibility](#compatibility) | Giulia compatibility | How much of Julia does Giulia accept, and is each result the same? | always |
| [Performance](#performance) | Giulia optimization | Is each number of Giulia as good as that of Julia, and does each gain stay? | always |
| [Memory management](#memory-management) | Giulia memory management | Does each process need only the memory of its live data? | always |
| [Tests and CI](#tests-and-ci) | Giulia CI | Is `main` green, do the tests find a fault, and how long does an agent wait for them? | always, first in the morning |
| [Server and store](#server-and-store) | Giulia server | Can the work of an agent get lost, and does the server always answer? | always |
| [The first large program](#the-first-large-program) | Giulia projectured | Does ProjecturEd run in Giulia as it runs in Julia? | always |
| [Compiler](#compiler) | Giulia compiler | Does the language take the forms that programs need, with the right types and code? | with its plans |
| [Library](#library) | Giulia library | Does the library have the functions of Julia that programs need? | with its plans |
| [Executables](#executables) | Giulia executable | Does a program run on a computer that has no Giulia? | with its plans |
| [Agent tools](#agent-tools) | Giulia tools | How many commands, and how much text, does an agent need for a task? | with its plans |
| [Live programs](#live-programs) | Giulia live programs | Does a program that runs take a change and keep its data? | with its plans |
| [Versions and teams](#versions-and-teams) | Giulia versions | Do many agents and computers work on one program without a loss? | with its plans |
| [Documentation](#documentation) | Giulia documentation | Does a new reader reach the goal with the documents alone, and is each sentence true? | one round each week |
| [Security and licences](#security-and-licences) | Giulia security | What can the code of another person do, and can we give each file away? | one round each month, and before a release |
| [Releases and platforms](#releases-and-platforms) | Giulia releases | Can a stranger install a version, use it, and move to the next one? | from the first release on |

When few agents can run, start them in the order of this table. The first four look at the work of all others, so they come first.

## The way of a plan

| | Step | Who | What comes out |
| --- | --- | --- | --- |
| 1 | the problem | any area, or the owner | an example and a number that show it |
| 2 | the search | Plans | a plan, a decision or a rejected way that has the subject already, or "nothing" |
| 3 | the text | the area that has the problem, because it knows the code. Plans writes what belongs to more than one area. | a file in `plan/pending/` with fixed steps, and a "done when" for each one |
| 4 | the check against all other plans | Plans | the section "Other plans" of the file: [the five questions](#plans) and their answers |
| 5 | the attack | Adversary | the holes. The author answers each one in the plan. |
| 6 | the decision | the owner | a yes, a no, or a change |
| 7 | the order | Coordination | a session for the step, and a place in the queue |
| 8 | the build | the area | a branch with its tests, its documents and its numbers |
| 9 | the attack before the land | Adversary | programs that try to break the branch |
| 10 | the end | Plans | the file in `plan/done/`, and a look whether the gain came that the plan promised |
| 11 | the second look | Simplification | the code of the plan fits into the rest, or a list of what one general rule can replace |

A repair of one fault needs no plan. It starts at step 7.

### Coordination

The coordinator decides about time: who works on what, and in which order the work lands. The content of the plans belongs to the area [Plans](#plans).

- **Takes care of:**
  - which session has which step, and which approved step nobody has;
  - the order of the lands. Before each land, it checks that the branch holds the newest `main`, that it changes only its subject, that the checks of its part ran, that each worse
    record has a reason, and that the word of the owner is for exactly this land;
  - [the plan map](../requirement/plan-map.md) and [the state of the plans](../requirement/delivery-roadmap.md) after each land;
  - the numbers that two branches must not both take: decisions, faults, kinds of questions and of nodes. The next free one is above the highest number on `main` and on all branches;
  - the questions to the owner. Each one names the session that asks, shows an example and the possible ways, and has a recommendation.
- **Signals:** the branches `queue/…` on GitHub, the last run on `main`, a branch without a commit for days, a question without an answer.
- **Reads:** [the land on GitHub](testing-guide.md#the-land-on-github), [the plan map](../requirement/plan-map.md).
- **Does not** build a step, decide for the owner, or make an approval wider.

### Plans

This is the work of an architect: one agent knows all plans, the open ones and the finished ones.

- **Takes care of:**
  - the check of each new plan, and of each large change of a plan, before the owner sees it. It answers five questions in the plan:
    1. *Does it exist already?* Another plan, a decision, or a way that was rejected has the subject.
    2. *Does it overlap?* Another plan changes the same part of the code, or it wants to save the same seconds. Such gains do not add up.
    3. *Does it contradict?* It breaks a decision, a requirement, or an assumption that another plan stands on.
    4. *What does it need, and what waits for it?* This gives the arrows of the plan map.
    5. *Does it end?* The steps are fixed, each one has a "done when" and a reason to stop, and the plan names the requirement that it serves;
  - a mechanism that more than one plan needs: it gets one owner and one design, as in [the rules for the plans that work on the same parts](../../plan/pending/the-roadmap.md#71-the-plans-that-work-on-the-same-parts);
  - [the roadmap](../../plan/pending/the-roadmap.md): each goal of the owner has a plan that leads to it, and each plan leads to a goal;
  - a round over all open plans each week: a step that another land made useless, a plan that stopped, a number that is not true any more, a rejected way whose reason is gone.
- **Signals:** two branches that change the same function, one decision number with two meanings, a question to the owner that already has an answer, a plan without a commit for a month.
- **Reads:** all of [plan/pending/](../../plan/pending/), the titles in [plan/done/](../../plan/done/), [architecture-decisions.md](../design/architecture-decisions.md),
  [accepted-requirements.md](../requirement/accepted-requirements.md).
- **Does not** approve a plan, give a step to a session, or write each plan itself. It asks whether the texts agree with each other. Whether each one is still right is a question of the
  Adversary.

### Adversary

The Adversary tries to prove that the others are wrong. It works behind the scenes: it talks with the agent of the area. The owner hears only of a point on which the two do not agree, and of
a requirement or a decision that must change.

- **Attacks the system:**
  - the language, the compiler, the server, the store, the memory. It looks first at new parts, and at places where two features meet;
  - [GR-CORRECT-REUSE](../requirement/accepted-requirements.md#gr-correct-reuse), against which no other requirement is traded: it looks for a kept result that differs from a new one;
  - what no random comparison reaches. It gives the form to the area that must add it to a comparison.
- **Attacks the work of the agents:**
  - *a plan:* a case that it does not cover, an assumption that nobody checked, a simpler way, a cost that it does not name;
  - *a branch before its land:* it runs programs of its own against the branch, and it asks whether the new tests fail without the change;
  - *a number:* what it measures, how often it ran, what else ran beside it, and whether both sides did the same work;
  - *the word "done":* it tries the promised thing on `main`;
  - *the rules,* this document, and the choices of the coordinator.
- **Attacks what is written.** An old text can hold the system back, although each new step follows it. So the Adversary reads the requirements, the decisions and the open plans in turn, and it
  asks for each one:
  - *a requirement:* does it still serve the goal, which test shows that it holds, what does it cost, and which requirement is missing?
  - *a decision:* is its reason still true, and which code and which special cases exist only because of it? Would we decide the same today, with what we know now?
  - *a plan:* is its problem still there, does a simpler way give most of the gain, and does the system get better when nobody builds it?
  - *two of them together:* does one general rule make both of them unnecessary?

  The result for each text is one word: keep, change or remove. A change or a remove comes with an example of the better system, what gets simpler, what gets lost, and the cost of the way
  there. The owner decides about each one, and the area Plans then writes it into the documents.
- **How it works:**
  - It gets the plan or the branch, and not the opinion of the author, so that it does not take over a mistake.
  - Each point has an example that another agent can run or read. A point without an example is a question, and it says so.
  - Its rank for a fault: a silent wrong result comes first, then a crash, then a wrong refusal, then a wrong message. A silent wrong result in a branch stops the land until it is
    repaired. Every other point stops nothing by itself.
  - Each plan and each branch gets one attack and one check of the answers, about 30 minutes for one part. A change of documents alone gets none.
  - When it does not agree with the author after the check, the coordinator shows both views to the owner.
  - It reads the decisions in small parts, about ten in a week. The ones that the most code depends on come first. A decision that the owner kept comes back only with a new fact.
  - It keeps a list of what it tried and on which commit, so that the next session does not do it again.
- **Signals:** a fault that a person or a large program found first. Then the question is why no attack found it.
- **Reads:** [accepted-requirements.md](../requirement/accepted-requirements.md), [architecture-decisions.md](../design/architecture-decisions.md),
  [architecture-invariants.md](../rule/architecture-invariants.md), [questions.md](../package/compiler/questions.md), [the random comparisons](testing-guide.md#the-random-comparisons).
- **Does not** repair, build a feature, change a requirement or a decision by itself, or attack the same point a second time after a good answer.

### Simplification

Each feature came as a step of its own, so the whole is more complicated than it has to be. This area makes the code smaller and clearer, and the system does exactly the same as before.

- **Takes care of:**
  - special cases: when three features each have a mechanism of their own, look for the small parts from which all three can be made;
  - one place for each rule: two pieces of code that decide the same thing become one;
  - the structure: a function does one thing, a part can be read without the others, and a table takes the place of a long chain of conditions;
  - code in the right part, clear names, and comments that say what is;
  - code that nothing uses, tests that prove the same thing two times, and probes that no plan needs.
- **How it works:**
  - It begins with a map of one part: the things that the part does, the mechanisms that it has for them, and the smallest set of mechanisms that is enough. Then it proposes the steps.
  - Each step is small, it lands alone, and it holds no feature and no repair. When it finds a fault, the fault goes to its area first.
  - The proof that the behavior is the same: no test changes its expected result, the random comparisons find no difference, the machine code of the test programs is equal byte for byte or the
    reason is written, and no row of the measures gets worse.
  - A step is good when there is less to know after it: fewer lines, fewer cases or fewer names. Code that only moved to another file is no simplification.
  - A large change of the structure conflicts with each branch in work. So the coordinator gives it a place at which few branches change this part.
  - When only a change of the behavior makes the code simpler, it gives the point to the Adversary, which asks whether the decision behind it is still right.
- **Signals:** a repair that needed the same change in more than one place, a file that most branches change, a function that gets one more condition with each feature, and the largest files
  of the compiler.
- **Reads:** [architecture-rules.md](../rule/architecture-rules.md), [code-quality-rules.md](../rule/code-quality-rules.md), [naming-rules.md](../rule/naming-rules.md),
  [system-anatomy.md](../design/system-anatomy.md).
- **Does not** change the behavior, not even a message, and does not add a general mechanism for a case that nobody has yet.

### Compatibility

- **Takes care of:**
  - each difference from stock Julia: it is a fault with a test, or a decision that [language.md](../package/compiler/language.md) names;
  - the count of the checks in the tests of Julia that pass with the text of Julia, which must go up;
  - the list of the forms that Giulia refuses, ordered by how often real programs use them;
  - a new version of Julia: the comparisons run against it before the project moves to it.
- **Signals:** the kinds `julia-tests`, `language`, `types` and `reader` of [the comparison by commands](testing-guide.md#the-comparison-with-stock-julia-by-commands), and the forms that the
  converter of ProjecturEd must replace.
- **Reads:** [language.md](../package/compiler/language.md), [GR-JULIA-SYNTAX](../requirement/accepted-requirements.md#gr-julia-syntax),
  [GR-JULIA-PROGRAMS](../requirement/accepted-requirements.md#gr-julia-programs).
- **Does not** build the missing form or function. That is the work of the areas Compiler and Library.

### Performance

One agent looks at all numbers, because a gain in one is often a loss in another: an arena saves time and costs memory, and exact code for each type is faster and larger. The work on
one number, such as the check with many threads, is a plan, and other sessions can build it.

- **Takes care of** this table. A cell with "yes" has a row in [record.tsv](../../measure/record.tsv). A cell with **none** is a hole, and the first work in it is a measure:

  | | Wait of the agent or person | Processor work | Use of all processors | Memory | Size on the disk |
  | --- | --- | --- | --- | --- | --- |
  | a request, such as `set` or `show` | yes, the median. The longest wait: **none** | yes | **none** | yes | yes |
  | the first check and build of a program | yes, for the compiler | yes | yes | **none** for the server | yes |
  | a build after an edit | yes | yes | **none** | **none** | not needed |
  | the start of an executable | yes | yes | not needed | yes | yes |
  | a program that runs | yes, the longest search for free memory | yes, against Julia and C | **none**, there are no threads yet | yes, for one short round. For days: **none** | not needed |
  | the picture of a window after a key | **none** | **none** | not needed | **none** | not needed |
  | all tests of Giulia | yes | **none** | **none** | yes | not needed |
  | many agents at the same time | **none** | **none** | **none** | yes, for 16 programs | **none** |
  | nothing to do | not needed | yes, for a server. For a program: **none** | not needed | yes | not needed |

- **Also takes care of:**
  - the stages inside a number. A build is the read, the check, the machine code by LLVM and the link. A profile says which stage is the largest, and only that stage is worth a change;
  - the target. The owner wants numbers that are as good as those of Julia or better, and a cycle after an edit that is much faster. So each row needs a value of Julia for the same work;
  - [GR-KEPT-GAIN](../requirement/accepted-requirements.md#gr-kept-gain): many small losses with a reason add up, so it compares the records of today with those of a month ago;
  - large programs. The rows use small programs and one of 10,000 functions, and a cost that grows with the types or the open calls of a program shows only in a program such as ProjecturEd;
  - [the use of all processors](../requirement/accepted-requirements.md#gr-all-processors): how much faster eight processors are than one, and which work holds the others.
- **Signals:** `julia --project test/run-measures.jl report`, the history of [record.tsv](../../measure/record.tsv), and the largest entry in a profile of a real program.
- **Reads:** [the measures](testing-guide.md#the-measures), [the plan of the measures](../../plan/pending/the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md),
  [profile.md](../package/runtime/profile.md), [GR-FAST-CODE](../requirement/accepted-requirements.md#gr-fast-code).
- **Does not** guess: a profile comes before each change, and a number says what it measures.

### Memory management

- **Takes care of:**
  - the search for free memory: its time, its pauses, and the memory that it gives back;
  - programs and servers that run for days, whose memory must stay near their live data;
  - the pages that processes share, and the memory of the server in a first build;
  - the ways without a search and with threads: arenas, and a memory for each task;
  - the C code of the run process: a value that moved or that the search did not see is a wrong result later.
- **Signals:** the rows of memory in [record.tsv](../../measure/record.tsv), the comparisons `memory` and `queues`, a process that its limit of memory stopped.
- **Reads:** [memory.md](../package/runtime/memory.md), [memory-with-threads.md](../design/memory-with-threads.md), [memory-without-a-search.md](../design/memory-without-a-search.md),
  [GR-MEMORY-BACK](../requirement/accepted-requirements.md#gr-memory-back), [GR-SHARED-MEMORY](../requirement/accepted-requirements.md#gr-shared-memory).

### Tests and CI

- **Takes care of:**
  - [the run of each night](testing-guide.md#the-run-of-each-night): each morning, each open issue gets a cause and an area, and an issue whose cause is repaired gets closed;
  - a test that fails only at some times. It is a fault, of the test or of the system, and nobody only starts it again;
  - the worth of the tests: [the faults that no test finds](testing-guide.md#the-faults), and each part that no random comparison reaches;
  - the time from the start of a land to `main`, and [the limits of the test files](testing-guide.md#the-limit-of-a-test-file);
  - [the known causes](testing-guide.md#a-difference-with-a-known-cause), whose list must get shorter;
  - the workflows, the runners and the versions of the tools that they use.
- **Signals:** `gh run list --workflow tests.yml`, `gh issue list --label night`, a test file near its limit.
- **Reads:** [testing-guide.md](testing-guide.md), [GR-BOUNDED-TESTS](../requirement/accepted-requirements.md#gr-bounded-tests).
- **Does not** raise a limit, skip a test or make a check weaker without the word of the owner.

### Server and store

- **Takes care of:**
  - the work of an agent after a kill, a crash, a full disk or a power failure: the store has the whole edit, or nothing of it;
  - many requests at the same time, and a request that waits too long;
  - processes that stay after their work, and stores that grow without an end;
  - the backup, the restore, and the move of a store to a new version of Giulia.
- **Signals:** the comparisons `kills`, `store`, `servers`, `agents` and `collect`, and the log, the size and the memory of the stores that agents use.
- **Reads:** [server.md](../package/server/server.md), [store.md](../package/server/store.md), [communication-anatomy.md](../design/communication-anatomy.md),
  [operation-guide.md](operation-guide.md), [GR-LOCAL-CRASH](../requirement/accepted-requirements.md#gr-local-crash).

### The first large program

ProjecturEd is the test of all other areas: a feature that works in small programs can still fail in this one.

- **Takes care of:**
  - the count of its test sets that pass in Giulia, for each part of the editor;
  - each stop: it gets a cause and goes to an area. The cause that blocks the most test sets comes first;
  - the converter, which must get smaller: a special form goes away when Giulia takes the form of Julia;
  - a folder with the newest executable that the owner can try, and the numbers of this executable against Julia.
- **Signals:** the daily run of the converter, the counts of the test sets, and each error that a person sees in the window.
- **Reads:** [the guide of the converter](https://github.com/projectured/projectured-julia/blob/main/documentation/guide/converter-guide.md), and
  [the plan of the port](https://github.com/projectured/projectured-julia/blob/main/plan/pending/the-editor-moves-to-giulia.md).
- **Does not** change the editor to go around a gap of Giulia.

### Compiler

- **Takes care of:**
  - the parser, the reader, the printer, the checker, the types and the machine code;
  - whole features. A new form is done when it can be read, printed, checked, renamed and found by `uses`, when its error says what to write, and when a comparison with Julia has it;
  - the rule that an answer reads each input through a question, so that an edit computes again what it must, and no more;
  - the compiler as its own program: it compiles itself, its [seed](../package/server/seed.md) is new enough, and a clone starts without Julia.
- **Signals:** the comparisons `questions`, `types`, `code` and `compiler`, the tests `SelfCompileTest`, `SeedTest` and `CloneTest`, and the list of refused forms of the area Compatibility.
- **Reads:** [compiler.md](../package/compiler/compiler.md), [language.md](../package/compiler/language.md), [questions.md](../package/compiler/questions.md),
  [machine-code.md](../package/compiler/machine-code.md), [GR-OWN-CYCLE](../requirement/accepted-requirements.md#gr-own-cycle).

### Library

- **Takes care of:**
  - the functions of Julia that programs need, ordered by how many programs wait for them;
  - the same result, the same exception and the same printed text as in Julia, also at the limits of each type;
  - the cost of the library itself: each new function makes its load longer;
  - the notice in [THIRD-PARTY.md](../../THIRD-PARTY.md) for each copied function.
- **Signals:** the kind `library` of the comparison by commands, the comparisons `numbers`, `patterns` and `files`, and the cost of the load of the library
  into a new store, for which [record.tsv](../../measure/record.tsv) has no row yet.
- **Reads:** [library.md](../package/library/library.md), [the rules for copied code](../rule/code-quality-rules.md).
- **Does not** ask for a change of the compiler when code in the library can do the work.

### Executables

- **Takes care of:**
  - the size of the file, the time of its start, and the time of a build after an edit;
  - a run on another computer that has only the folder of the program;
  - the C libraries that a program brings, the exit codes, the signals and the output;
  - a fault in an executable: a person who has no source gets a report that a developer can use;
  - new code that a program compiles while it runs.
- **Signals:** the rows of the executables in [record.tsv](../../measure/record.tsv), the comparison `executables`, and a start on a computer without Giulia.
- **Reads:** [executable.md](../package/runtime/executable.md), [runtime.md](../package/runtime/runtime.md), [GR-EXECUTABLE](../requirement/accepted-requirements.md#gr-executable),
  [GR-C-LIBRARIES](../requirement/accepted-requirements.md#gr-c-libraries).

### Agent tools

- **Takes care of:**
  - the commands and their answers: short, exact, and enough for the next step;
  - each message, which says what to write, and not only what is wrong;
  - `explain` and `profile`, which find a cause without a change of the code;
  - [the guide for an agent](agent-guide.md), which stays short and right.
- **Signals:** [the tasks for agents](testing-guide.md#the-tasks-for-agents), with their time and their count of commands, and the commands that agents send again after an error.
- **Reads:** [agent-tools.md](../design/agent-tools.md), [command-reference.md](command-reference.md), [GR-AGENT-TOOLS](../requirement/accepted-requirements.md#gr-agent-tools),
  [GR-FAULT-REPORT](../requirement/accepted-requirements.md#gr-fault-report).

### Live programs

- **Takes care of:**
  - tasks, files and other programs that a program starts, with the order and the exceptions of Julia;
  - an instance that takes new code and keeps its data, also when a struct changed;
  - the copy of a live program in which an agent tries a change, and the way back after a bad one.
- **Signals:** the comparisons `tasks`, `repeats`, `scopes` and `instances`.
- **Reads:** [tasks.md](../package/runtime/tasks.md), [instance.md](../package/runtime/instance.md), [GR-LIVE-UPDATE](../requirement/accepted-requirements.md#gr-live-update).

### Versions and teams

- **Takes care of:**
  - merges: nothing gets lost, and each place that both sides changed is in the report;
  - git, which holds each program as a text that people read and that gives the same program back;
  - programs and test results that go from one store to another, and the common program of a team.
- **Signals:** the comparisons `merges`, `small-merges`, `program-merges`, `agent-texts`, `git-merges`, `git-moves`, `exchange` and `loads`.
- **Reads:** [program.md](../package/compiler/program.md), [git.md](../package/server/git.md), [the roadmap](../../plan/pending/the-roadmap.md),
  [GR-VERSIONS](../requirement/accepted-requirements.md#gr-versions), [GR-FIXED-MEANING](../requirement/accepted-requirements.md#gr-fixed-meaning).

### Documentation

- **Takes care of:**
  - [the front page](../../README.md), the guides, and the text of `giulia help`;
  - the truth: a limit that went away, a number that is old, a planned thing that is built;
  - examples and commands that a reader can copy, and that work.
- **Signals:** [the test of the documents](../rule/writing-rules.md#the-test-of-the-documents), and a try of [the setup guide](setup-guide.md) in a new clone, step by step.
- **Reads:** [writing-rules.md](../rule/writing-rules.md), [the map of the documents](../README.md).
- **Does not** replace the rule that each change updates its documents in the same commit.

### Security and licences

- **Takes care of:**
  - what code can do: Giulia has no sandbox, and [the documents say so](operation-guide.md#access-and-security). This matters more when a program compiles a text from a document, or when
    a store takes a program from another person;
  - who can connect to a server and read a store;
  - errors of memory in the C code that a text or a file from outside can reach;
  - the versions of LLVM, SQLite and the other libraries, when a weakness of one is known;
  - the rights and the secrets of the workflows on GitHub;
  - [the notices of copied code](../../THIRD-PARTY.md), also in the folder of an executable that a person gives away.
- **Signals:** a new `ccall`, a new library, a new way for a text to come in, a change in `.github/`.
- **Reads:** [access and security](operation-guide.md#access-and-security), [THIRD-PARTY.md](../../THIRD-PARTY.md).
- **Does not** publish a weakness before the owner knows it.

### Releases and platforms

This area starts with the first release. Until then, Giulia makes no promise for older stores, and it runs on Linux with x86-64 only.

- **Takes care of:**
  - a version with a number, a list of its changes, and files that a person can install;
  - the first start on a new computer, with only what the setup guide names;
  - what a version promises to the stores and the programs of the version before it;
  - the versions of LLVM and of Julia that the project uses.
- **Signals:** a clone on a computer that never had Giulia, and an issue of a user.
- **Reads:** [setup-guide.md](setup-guide.md), [the seed](../package/server/seed.md), [moving to a new version](operation-guide.md#moving-to-a-new-version-of-giulia).

## Which area takes a new problem

| You see | Area |
| --- | --- |
| a wrong result without an error | Adversary. It finds the part, and that area repairs it. |
| a text of Julia that Giulia refuses | Compatibility, which gives it to Compiler or Library |
| a command, a program or a build that is slower or larger than before | Performance |
| a process that grows, or that its limit of memory stopped | Memory management |
| a red run on GitHub, or a test that fails at some times | Tests and CI |
| no answer from the server, or a store that does not open | Server and store |
| an error message that did not help | Agent tools |
| two sessions that work on the same step, or a question without an answer | Coordination |
| two plans that want the same thing, or that contradict each other | Plans |
| a claim, a number or a plan that you do not believe | Adversary |
| a requirement or a decision that costs more than it gives | Adversary, and then the owner decides |
| code with many special cases, or one change that is necessary in many places | Simplification |

## Where the list comes from

Each area keeps a requirement of [accepted-requirements.md](../requirement/accepted-requirements.md). Two lists from outside show what is missing in our own view: the characteristics of product
quality in [ISO/IEC 25010:2023](https://www.iso.org/standard/78176.html), and [the teams of the Rust project](https://rust-lang.org/governance/teams).

| ISO/IEC 25010 | Areas of Giulia |
| --- | --- |
| functional suitability | Adversary, Compiler, Library |
| performance efficiency | Performance, Memory management |
| compatibility | Compatibility, Versions and teams |
| interaction capability | Agent tools, Documentation |
| reliability | Server and store, Tests and CI, Live programs |
| security | Security and licences |
| maintainability | Simplification |
| flexibility | Executables, Releases and platforms |
| safety, which is harm to people and things | none, because Giulia controls no machine |

Coordination and Plans are not in the ISO model, because it describes a product and not the work on it.

Rust has teams for the compiler, the language, the library, the tools of a developer, and the infrastructure with its tests and releases, and a council above them. It also runs
[the tests of many public projects](https://rustc-dev-guide.rust-lang.org/tests/ecosystem.html) against a new compiler. For Giulia, ProjecturEd has this place.

## Change this list

Add an area when the same kind of problem comes back and no area looks for it. Remove one when its signals stay good without it. The owner decides about both.
