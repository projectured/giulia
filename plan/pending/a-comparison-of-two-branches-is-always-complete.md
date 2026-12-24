# A comparison of two branches is always complete

> **Status (2026-12-24):** a design that waits. Nothing is built. The owner decided on 2026-12-23 how `compare` selects the form of its answer (section 2). One question is open (section 4). On
> 2026-12-24 the owner agreed that it can wait, because the work for the JSON editor goes first. Do not start a step before the owner answered the question and approved the plan.

## 1. The problem

The owner, 2026-12-23: "design the short form of compare next".

`giulia compare <branch> <branch>` gives each definition that differs, with its changed lines. The entries of an answer have at most 10,000 characters
([decision 133](../../documentation/design/architecture-decisions.md#133-the-lists-of-an-answer-share-its-room)). `compare` fills this room in the order of the names, and gives only a number for the rest,
such as `"left_out": 85`. **So when an answer is too large, the agent does not learn which definitions changed.** It must ask again with `--all`.

**This is the usual case for a branch.** The table counts the last 50 branches that landed until 2026-12-23 and changed the compiler or the server of Giulia:

| What the answer gives | Median | 90 % | Largest | Over 10,000 characters |
|---|---|---|---|---|
| the changed lines, as today | 54,376 | 147,752 | 564,695 | 38 of 50 |
| only the names, one entry for each definition | 5,899 | 18,469 | 63,998 | 15 of 50 |
| only the names, listed by group | 3,804 | 11,276 | 36,821 | 9 of 50 |
| only the number of changes in each group | 629 | | 2,070 | 0 of 50 |

In the 38 answers that are too large, the median is 122 changed definitions, and the answer shows 37 of them. For 231 single commits, 115 answers are too large with the changed lines, and 9 with only the names.

**These sizes are estimates.** A script read the definitions from the files of git and wrote the JSON of each form. The server did not make these answers. Step 1 measures them with the server.

**The agents had this problem too.** In [the comparison with text files](../done/the-tools-of-an-agent-are-functions.md#1015-the-design-of-the-comparison-in-a-large-program), task 2 asks which change moved the
total of an invoice. The whole answer of `compare` had 22 KB. The agents with text files asked git for the names of the changed files first, and then read the changes of 5 to 9 files. They read less than half of
the text: 17,780 characters against 39,644, as medians.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The size of the answer selects its form, and an option can name the form. | the owner, 2026-12-23: "Have both, automatic option and explicit" |

## 3. What the assistant proposes

| | Proposal | Rejected |
|---|---|---|
| P1 | Without an option, the answer has the most exact form that fits completely: the changed lines, then the names by group, then the number of changes in each group. | Lines for the first definitions and names for the others: which definitions have lines then depends on the order of their names. |
| P2 | `--names` and `--counts` name the short forms. | `--numbers` for the counts: `show --numbers` prints the numbers of the things. An option for the lines: it would give the cut answer of today. |
| P3 | `--all` takes the limit away. Alone, it gives all lines, as today. With `--names`, it gives all names. | |
| P4 | A form that the agent named stays, also when it does not fit. `left_out` then gives the number of the missing entries. | Another form than the one that the agent named. |

The names by group:

```
{"old_program": 2, "program": 9, "groups": [
  {"group": "price.gl", "changed": ["compute_line_net(OrderLine, Customer)", …]},
  {"group": "report.gl", "added": ["compute_sales_of_year(Shop, Int)"]}, …]}
```

Each group has a list for each kind of change that `compare` knows: `added`, `removed`, `changed`, `bound`, `renamed`, `moved` and `renumbered`. The counts have the same fields, with a number in place of each list.

## 4. The open question

**Do we want all three ways to select definitions in `compare`, with `--reached-by` also in `list` and `uses`?**

**The problem:** after an answer with only names, the agent needs the lines of some of these definitions. `compare` takes two branches and nothing else, so the agent can not ask for them. `show` gives the whole text of a
definition in one branch. The agent must then ask two times, and find the difference itself.

| The agent knows | Command | Exists today in |
|---|---|---|
| the names | `giulia compare release main compute_line_net compute_tax` | `show`, `uses` |
| the group | `giulia compare release main --in price.gl` | `uses`, `list` |
| only which function gives another result | `giulia compare release main --reached-by print_invoice` | no command |

A function reaches the functions that it calls, the functions that these call, and so on. A changed definition is in the answer when the named function reaches it in one of the two programs.

**The recommendation of the assistant: all three.**

- **Names and `--in` add no new word.** The other queries have them already.
- **`--reached-by` answers the question of task 2 directly.** About 50 definitions differ there, and `print_invoice` reaches 9 of them. A script that follows the names in the text counted this.
- **It is one rule for each query that has `--in`,** and no special case of `compare`. `giulia list main --reached-by print_invoice` gives all that this function uses, and no command gives that today.
- **The server has the search already:** `find_reached_slots` in [TestRun.gl](../../server/TestRun.gl), for the tests, `build` and `profile`.

**The alternative: only names and `--in`.** It is smaller. An agent that knows only the wrong result must then follow the calls itself, with `show`. For a test that does not pass, `explain` finds the cause already, so
`--reached-by` helps only when no test shows the difference.

**What is not known yet:**

- `find_reached_slots` gives slots of functions and of types. A changed constant, and the comment of a function, need a rule.
- A function with an error has no list of its calls, so the answer must say that it is not complete.

## 5. The steps

They are a proposal, and none is started.

- [ ] **Step 1: the three forms,** with `--names` and `--counts`, in [QueryAnswer.gl](../../server/QueryAnswer.gl). It needs only decision 1 and the proposals of section 3.
  *Done when* the random comparison `queries` finds the same changed definitions in each form, and the sizes of section 1 are measured again with the server.
- [ ] **Step 2: names and `--in`** for `compare`.
  *Done when* an answer with a selection is the part of the whole answer that the selection names, in random programs.
- [ ] **Step 3: `--reached-by`** for `compare`, `list` and `uses`, if the owner wants it.
  *Done when* its definitions agree with a search over the calls of random programs.

Each step also changes [the command reference](../../documentation/guide/command-reference.md#the-queries), the help text in [Usage.gl](../../server/Usage.gl), and the text for the agents in
[tools.md](../../test/agent-tasks/ways/tools.md).
