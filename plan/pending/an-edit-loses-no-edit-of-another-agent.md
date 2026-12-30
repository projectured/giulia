# An edit loses no edit of another agent

> **Status (2026-12-30):** The owner approved steps 1 to 3 on 2026-12-30: "Simple questions of other sessions: yes to all", to the question "approve steps 1 to 3 of the plan for fault 387 (an edit overwrites the edit of another agent), and land
> and push its file". Step 4 waits for a word of its own. The design is a proposal of the assistant, approved with the steps. Steps 1 to 3 are built and tested. The owner approved the repair of fault 392 and the land on 2026-12-30 with "Yes", to the question "Do you want me to repair
> fault 392 on the branch `edit-own-program`, and then land and push this branch to `main` when its tests pass?" The loss that this plan repairs is the
> fault 387.

## 1. The goal

**The rule:** when an agent sends a text, and another agent changed the same definition after the first one read it, the edit is a conflict. No edit goes away without a word.

[Decision 45](../../documentation/design/architecture-decisions.md#45-each-edit-names-the-program-that-it-was-made-from) gives this rule already, when `--from` has the number of the program in which the agent read the text. But the
number that the agent gets from its own edit, and that the guide tells it to use, is the number of another program.

### 1.1 The loss

Alice and Bob work in the branch `main`. Both read the program 5:

```julia
function wrap(position::Int)
    return position % 100
end

function advance(position::Int)
    return wrap(position + 1)
end
```

| | Command | Today |
|---|---|---|
| 1 | Bob changes `wrap` to `% 50`, with `--from 5` | the branch has the program 6 |
| 2 | Alice changes `advance`, with `--from 5` | The server merges both edits, and the branch has the program 7. The answer says `"program": 7` and names only the change of `advance`. |
| 3 | Alice changes her text of `wrap`, which has `% 100`, with `--from 7` | **The edit is stored, and the `% 50` of Bob is gone.** With `--from 5`, the answer is a conflict with both texts. |

The numbers in this table are simple ones. A real store counts all programs of all branches together, so they skip.

The guide for an agent says: "The numbers of a branch can skip, so take the number from the last answer instead of counting." Alice did this.

### 1.2 The proof

On 2026-12-30, a script ran these cases with the commands of a store, on `main` 9468ad347. It printed the text of the branch after the steps. In each case, Bob makes his edit after Alice read her text, and Alice sends this text with one change.

| | Alice takes the number from | What she sends | The program of her text | The number that she took |
|---|---|---|---|---|
| 1 | the answer of her own edit of `advance` | `wrap`, which Bob changed | a conflict, exit code 1 | **stored, exit code 0: the text of Bob is gone** |
| 2 | the answer of her own edit of another group | the group with `--whole`, to which Bob added `turn` | not run | **stored, exit code 0: `turn` is deleted.** The answer names it as removed. |
| 3 | the answer of `uses` | `wrap`, which Bob changed | not run | **stored, exit code 0: the text of Bob is gone** |
| 4 | the answer of `giulia merge`, which brought the change of Bob from the common branch into her own one | `wrap` | a conflict, exit code 1 | **stored, exit code 0: the text of Bob is gone** |

In the cases 1, 3 and 4, the answer of the edit is the same as when nobody else works in the branch:

```
{"program": 6, "changes": [{"slot": "wrap(Int)", "change": "changed", "result": {"old": "Int", "new": "Int"}}], "errors": [], …}
```

### 1.3 Why no test found it

- **[MergeTest.jl](../../test/MergeTest.jl)** has many edits of older programs. Each one names the program in which the test read its text.
- **The random comparison `merges`** does the same. So it checks the merge, and not the number that an agent takes.

## 2. Why the server can not see it alone

**A request says what `--from` says, and nothing else.** Each command is a process of its own, without a name of its agent. Many agents can use one branch, and one agent can use many. So the server does not know:

- who sent the edit, and if this agent saw the change of Bob,
- which text the agent had in mind. An agent can read the new `wrap` and still send its old text.

An edit that takes back the change of Bob on purpose looks the same as step 3. So the right number must come from the agent, and Giulia must make sure that the agent has it.

## 3. What this plan proposes

All of these are proposals of the assistant. The owner approved P1 to P3 with the steps 1 to 3. P4 is step 4.

| | Proposal | Rejected |
|---|---|---|
| P1 | **The answer of an edit gives the number of the program with the text of this agent.** When the server merged the edit, this is the program of `--from` with the edit, and without the edits of the others ([section 4.1](#41-the-program-of-the-agent)). | the ways B, C and D of [section 3.1](#31-the-ways) |
| P2 | **The answer also names the merged program,** in a field that is there only when the server merged the edit. | No word about it. The agent then does not know that somebody else works in the branch. |
| P3 | **The guide has one rule for `--from`: a text keeps the number of the answer that gave it.** This is an answer of `show`, or a conflict. After an edit with this number, the number in its answer takes its place. An answer of `list`, `uses`, `test`, `merge` or `evaluate` is not enough. | The sentence of today, "the number from the last answer". |
| P4 | **`show`, `list`, `uses` and `compare` take the number of a program in place of a branch** ([section 4.3](#43-a-number-in-place-of-a-branch)). This is a comfort, and not a part of the repair. | A command of its own for the edits of others. |

### 3.1 The ways

| | Way | What Alice must do | What it does not find | Price |
|---|---|---|---|---|
| A | **The answer gives the program of the agent.** (P1) | nothing: the number in the answer takes the place of the one in `--from`, for each text that had it | a number from `list`, `uses`, `test`, `merge` or `evaluate`, or from the edit of a text that she read later. The guide says this. | a merged edit writes two programs in place of one |
| B | The answer gives the merged program, and names the program that it was merged with. | read again each definition that she wants to change, before each next edit | the same, and each time when she does not do it | one field |
| C | The server refuses the edit until the agent reads the change. | give her name in each command, and read each change of the others | A `show` whose text she does not use counts as read. | a name of the agent in each command, and a table of what each agent read. An edit is refused also when nothing goes wrong. |
| D | `set` takes the number from the first line of the text, `# program 5`, which `show` writes and `set` skips today. | keep this line, and write its new number after each own edit | a text without this line, such as one definition | An agent that changes one file two times gets a conflict with its own first edit. |

**The recommendation of the assistant is A.** It is the only way in which the agent has to do nothing. In B, the loss of today stays when an agent does not read the field, and a field is easy to miss in a long answer.
C needs a new thing, the name of an agent, and it still can not know what the agent had in mind.

**A trial of A with the server of today,** in the same script. The edit of `advance` went into a branch of its own, and a merge brought it into the common branch. So the number of the answer was that of a program with the text of Alice only.
With this number, her old `wrap` gave the conflict. Her old group with `--whole` changed only her own function, and the new `wrap` and the new `turn` of Bob stayed.

**P1 repairs the cases 1 and 2, and P3 the cases 3 and 4.** In case 4, the answer of the merge names the change of `wrap`, so Alice can know that her text is old.

## 4. The design

### 4.1 The program of the agent

The merge of an edit has three programs today: that of `--from`, the same one with the edit, which is only in the memory, and the merged one. The store now gets the second one too:

```
program 5 ── the edit of Alice ──> program 7, the program of Alice
    │                                  │
    └── the edit of Bob ──> program 6 ─┴── merge ──> program 8, which the branch has
```

- **The merged program was made from both,** 6 and 7. So 7 is in the history of the branch, and `--from 7` is valid.
- **Her next edit starts from 7.** The text of `wrap` there is the one that she read. So the merge sees that both changed `wrap`, and the answer is the conflict of today, with both texts.
- **With `--whole`, nothing of Bob goes away.** A function that Bob added is not in 7, so the text of Alice does not delete it.
- **When she reads again with `show`,** she gets the program 8 and its number, and the next edit is no merge.
- **When nobody else changed the branch,** nothing changes: one program, and one number.
- **The program 7 stays until somebody runs `giulia collect`.** Nothing runs it by itself ([the guide for the operation](../../documentation/guide/operation-guide.md#disk-space)). Then 7 goes away, because no branch has it, and an edit with
  `--from 7` is refused with "read the program again". The same holds today for the program 5 of an agent whose branch got an edit of another one. So a `collect` costs an agent one more read, and it never costs an edit.
- **Rejected: `collect` keeps the programs from which the program of a branch was made directly.** This keeps 7 only until the next edit of anybody. After it, the program of the branch is made from 8 alone. So an agent can not rely on it.

### 4.2 The answer

```
giulia set main --from 5 < advance
{"program": 7, "merged": {"program": 8, "with": 6}, "changes": [{"slot": "advance(Int)", "change": "changed", …}], "errors": [], …}
```

- **`program`** is the number for the next `--from`.
- **`merged`** is there only when the server merged the edit. `program` in it is the program of the branch, and `with` is the one that the branch had before.
- **The errors and the results of the tests** are those of the program of the branch, as today.
- **A conflict** gives the number of the branch, as today, because its answer has both texts.

### 4.3 A number in place of a branch

`compare 7 8` then shows exactly what the others did, without the own edit. The four commands that change nothing take a number: `show`, `list`, `uses` and `compare`.

- **Other answers have such numbers already.** `explain` gives the last program in which a test passed, as `passed_in`. `compare <passed_in> main --reached-by <test>` then shows the changes that can be the reason.
- **A branch whose name has only digits** wins over the number, so no command of today changes its meaning. `giulia branch` refuses such a name for a new branch.
- **A program that is gone** gives an error that says this.
- **The number belongs to one store,** as today. A command to another store still names a branch.

### 4.4 What this does not change

- **An edit by the code of an instance** writes one program, as today. Its base is the program that the branch had at the start of the request, and not one that the agent read. So its number fits to no text of the agent, and a program of the
  agent would help nobody.
- **`giulia merge`** has no `--from`. Its answer names each changed definition, so an agent sees what came. The rule P3 says that its number does not fit to an older text.
- **The versions of the definitions** ([a name belongs to a namespace](a-name-belongs-to-a-namespace.md)) say which text a definition had. They do not say which one the agent read.

## 5. The steps

The number of the steps is fixed. Steps 1 to 3 are the repair and one land. Step 4 is a land of its own, and it can wait. Each land needs a word of the owner.

- [x] **Step 1: the test of the loss.** [MergedEditTest.jl](../../test/MergedEditTest.jl) has the cases 1 and 2 of section 1.2, for `set`, `rename`, `move`, `delete` and an edit that another agent made too. The random comparison `agent-texts` has three
  agents that take the number of their last answer, and a model that knows no numbers: each edit of another agent stays, or a conflict names it. It is a kind of its own, because `merges` runs in the server in Julia and names the program of each text.
  *Done:* on `main` c53c246b5, the first two test sets fail in all six cases, and 4 of 4 rounds of the comparison (seeds 1000 to 1003) have a difference.
- [x] **Step 2: the program of the agent.** Sections 4.1 and 4.2, for `set`, `rename`, `move`, `delete` and `bind`, in `store_edit!` and `store_own_program!` of [EditAnswer.gl](../../server/EditAnswer.gl). An edit by the code of an instance does not
  get it ([section 4.4](#44-what-this-does-not-change)). *Done when* step 1 finds no loss, and these questions have an answer:
  - **The loss:** the rounds of `agent-texts` that failed on `main` (seeds 1000 to 1003) have no difference now, with 222 merged edits and 77 conflicts.
  - **The cost of the second program:** about 0.3 % more instructions, or 0.5 million, from an edit of an older program to its results. This number has two values from run to run, on `main` too: 156.5 and 162.5 million before, and 157.0 and
    163.1 million now. So a difference of 4 % between two runs of the row "1 edits by others" is no change of the system, and its record stays as it is. No other row of the server gets worse by more than 1 %. The limit for this step was 2 %.
  - **The bytes in the store,** for 200 pairs of an edit and a merged edit: 3.5 kB for each pair in place of 3.4 kB in a program of 40 functions, and 6.1 kB in place of 5.6 kB in one of 10,000 functions. The merged program takes each text and each
    record of the program of the agent, so only one row of a program, one change and about 7 states come to each merged edit.
  - **The setting `git`** still makes one commit for each move: only the program that the branch gets is a move. 16 agents that edit one branch at the same time give 16 commits (`GitBranchTest`).
  - **A merge of two branches** finds the same start, also after a `collect`. `program-merges` now makes edits in older programs too, and its slow search through the whole history finds the same programs as the server.
- [x] **Step 3: the documents.** The rule P3 is in [the guide for an agent](../../documentation/guide/agent-guide.md), in [the command reference](../../documentation/guide/command-reference.md#an-edit-names-the-program-that-it-was-made-from) and in the
  help of `set`, to which the help of the other commands with `--from` points. The guide also says that code in an instance reads a definition with `get_text` in the same request in which it changes it.
  [Decision 45](../../documentation/design/architecture-decisions.md#45-each-edit-names-the-program-that-it-was-made-from) has the new part, and [program.md](../../documentation/package/compiler/program.md#a-merge-and-an-edit-of-an-older-program) has the
  picture with both programs. *Done:* no document says "the last answer" any more.
- [ ] **Step 4: a number in place of a branch.** Section 4.3. *Done when* the comparison `queries` gives the same for a number as for a branch with this program.

**The server in Julia** serves only the tests. The comparisons of the two servers compare the numbers of the programs. So step 2 either brings the program of the agent into it, or the comparisons leave the numbers out. **Decided:** the server in Julia stores it too. This is about ten lines, and `servers` then compares each program of an agent in both stores.

**Other work at the same code.** Both sessions answered on 2026-12-30:

- **The check of `set`** (`check-of-a-set`) changes the compiler and no file of the server, so there is no overlap.
- **The versions of the definitions** (`definition-versions`) change `store_edit!` and the call of `write_program!`. The version of a definition fits to this plan: the edited definition gets its version in the program of the agent, and the merged
  program has the same one. The order counts, because the merge reads the versions of its source from the store:
  1. Store the program of the agent.
  2. Let the program in the memory take its stored parts, with `keep_written_parts!`. This comes after `merge_edit!`, which compares the program with its stored parts.
  3. Write the merged program with both origins, and with the program of the agent as its source.

**An edit that changes nothing in the branch,** because another agent made the same one, stores no program. Its answer gives the number of `--from`, and not the one of the branch: with the number of the branch, the next edit has the loss again.
The text of the agent is newer than this program, so her next edit of the same definition is a conflict. This is one more read, and no loss.

**A `collect` that ends while an edit waits** for the tests of another one changes the numbers in the store. The program of the agent in the memory then does not fit to it, and can not be stored. The edit takes effect as today, and the answer also gives
the number of `--from`. The first version of step 2 refused such an edit, and `BranchRuleTest` found this.

**The fault 392, which this work found.** `compare --names` and `compare --counts` say "changed" for a definition of which `compare` says "bound". It occurs on `main` too, and the repair of fault 387 has no part in it.

- **The smallest example:** the branch `one` has `function size(x::Union{Box,Int})` and no type `Box`, and the branch `two` has the same function and `struct Box`. The text of `size` is the same in both, so "bound" is right.
- **The cause:** a union in a stored content has its types in another order when one of them gets its thing. A text has one order. The short forms compare the words at the first difference of the contents, which are `Box` and `Int` here, and print no text.
- **The repair:** at a difference inside `Union{…}` the short forms print the two texts, as they do in each other case that is not sure (`is_in_union` in [QueryAnswer.gl](../../server/QueryAnswer.gl)). The comparison `servers` found the fault with the
  seed 1007, and [CompareTest.jl](../../test/CompareTest.jl) has four definitions that are bound and two that change at or behind a union. Without the repair, both short forms fail there.

## 6. Not in this plan

- **A text in the code of a request to an instance.** `set_text!(program, "function wrap…")` has no place for the number of a program. So a text that an agent read before the request can overwrite an edit of another agent. This is read in
  [Instance.gl](../../server/Instance.gl) and [Program.gl](../../tools/Program.gl), and no run shows it yet. Code that reads the text with `get_text` in the same request is safe. A repair needs an argument for the number, which is a design of its own.
- **A name for each agent.** The plan of [the common program of a team](a-team-has-a-common-program.md) has the member as the author of a commit, and this is enough there.
- **A number for each branch that only its own edits move.** One program can be in two branches, because `giulia branch` gives the new branch the program of the old one. It would then have two numbers.
- **A search for an edit that looks like a loss.** The server would have to guess what the agent wanted.

## 7. Risks

- **An agent can still send a wrong number,** for example that of `uses` or of `merge`. P3 is a rule in a text. No part of Giulia checks it.
- **Two numbers in one answer** can confuse an agent. The first one, `program`, is the right one for each next edit, so an agent that ignores the other one makes no fault.
