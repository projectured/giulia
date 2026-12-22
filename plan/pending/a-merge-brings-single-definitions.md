# A merge brings single definitions

> **Status (2026-12-22):** approved by the owner on 2026-12-22, with its proposals 1 to 14 (section 2). No step started. It is the plan of stage 9 of [the roadmap](the-roadmap.md). Steps 1 to 3 need no other plan. Step 4 waits for step 6
> of [the plan of the compiler](the-compiler-compiles-itself.md), and step 6 for step 4 of
> [the plan of stage 7](a-store-copies-the-versions-of-another-store.md).

## 1. The goal

Two branches share their work only as a whole today: a merge brings all edits since the last common program. An agent that wants one function of
another branch has only its text. This plan answers one question:

**Can an agent bring single definitions from one branch into another one, so that the rest stays away, and a later merge knows where each one came
from?**

| What stage 9 of the roadmap asks for | What this plan gives | Step |
|---|---|---|
| Bob gets two functions of Alice without the rest of her program | `giulia merge alice main --only wrap clamp` | 2 |
| each thing that is missing is named | the answer, and an option that brings these things too | 3 |
| a fix goes from a program back into the branch of the library, without another thing | `giulia merge alice library --known` | 3 |
| the next merge of the library into this program has no conflict | an origin for each definition | 2 |
| a clone of the git repository knows the same | the file `origins` | 4 |
| the same from the store of another computer | `giulia merge alice:main main --only wrap` | 6 |

**What a merge does today.** A test on 2026-12-22, with the server in the language on `main` d7f6b3e and a temporary store:

| Steps | Result |
|---|---|
| Carol makes the function `clamp_low`. Bob gets the same text with `set`. Then Bob merges the branch of Carol. | Two functions, `clamp_low₃₆₇₃` and `clamp_low₃₆₇₄`. A text makes a new thing. |
| The library has `wrap` as `x + 1`. Alice changes it to `x + 2`. The library gets the same text. Then Alice merges the library. | no conflict |
| The same, but the library changes `wrap` to `x + 3` before Alice merges it. | **A conflict between `x + 3` and `x + 2`, although Alice changed nothing after her fix.** |

The cause of the last row: a merge compares both sides with the last common program, and there `wrap` was `x + 1`. So it looks as if both sides
changed it.

## 2. What is decided

The owner and the assistant made the design on 2026-12-22, one question at a time.

| | Decision | Source |
|---|---|---|
| A | **The origin is noted for each definition.** A later merge of this definition starts from the noted version. | the owner: "yes, the take notes the origin for each definition" |
| B | **To take a definition is a small merge, and there is one kind of origin.** An entry of a program names a program that it was made from, for all definitions or for some of them. | the owner: "yes, a take is a small merge, with one kind of origin", after the question "which is the more correct and more future proof solution that combines better with other features?" |
| C | **Git keeps these origins,** in the file `origins`. | the owner: "yes, git keeps the origins" |

These decisions of [the roadmap](the-roadmap.md) also bind this plan: a library is a program with a branch of its own (23), and only the store of a
branch moves it (20). Proposal 24 of the roadmap changes: a take is no edit of its own, and it records its origin.

All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| 1 | **The command is `giulia merge <from> <into> --only <definition>...`.** The conflicts, the decisions and the answer are those of a merge. | A command `take` that always gives the other version. When only Bob changed the definition, it deletes his change without a word. |
| 2 | **`--only wrap` means the function with all its methods,** and `--only 'wrap(Int)'` one method. A struct comes with its fields and its methods. The name of a group means all that is in it. A name means what it means in the source. When the source deleted the thing, it means the thing of the target, and the merge deletes it. | One command for each kind. |
| 3 | **A definition that the target does not have, but that a merged one uses, is named in the answer.** The merged definition is stored and has an error until the other one comes, as after a full merge. `--with-used` brings all of them. | A refusal. The order of two small merges then matters, and two definitions that use each other can come only together. |
| 4 | **A used definition that both sides have in two versions does not change.** The answer names it. | It comes too. A small merge then changes what nobody named. |
| 5 | **The answer names the tests of the source that reach a merged definition,** when the target does not have them. | Nothing. A function then comes without the tests that say what it must do. |
| 6 | **`--known` merges the definitions that both programs have now.** It brings no new definition, and it deletes none. The answer names the new methods of known functions, and the known definitions that the source deleted. | New methods come too. Then `show(MyType)` of a program goes into the library. Also rejected: deletions come too. A program that deletes a function that it does not use then deletes it for all. |
| 7 | **`--replace` lets the version of the source hold in each case,** only together with `--only`. | No such option. Bob then copies the old text by hand. |
| 8 | **An entry with a list counts only for its definitions.** Each rule that asks "has this program all edits of that one?" counts only the entries for all. | An entry with a list counts as a merge. The next full merge then finds nothing new, or deletes what the small merge left out. |
| 9 | **The table `origins` gets a column `definition`,** with 0 for all definitions. | A second table. The two then say the same thing in two ways, against decision B. |
| 10 | **`collect` keeps a program that an entry names, as long as another program that stays has all its edits.** Else no merge can start from it, and the entry goes away. | `collect` keeps each named program. Each deleted branch then leaves a program. Also rejected: no change. The conflict of section 1 then comes back after a `collect`. |
| 11 | **An entry in git names a program by the hash of its files,** which is the content of its file `hash`. A store keeps an entry whose program it does not have yet. | The number of the program, which is another one in each store. |
| 12 | **Only the server in the language gets this plan.** The part for git comes when it is the server of the agents. | Both servers. The server in Julia goes away. |
| 13 | **The name of a version in stage 7 has the entries with a list too** (section 3.6). | Only the entries for all. Two versions with one name then merge in two ways. |
| 14 | **The command `take` of [the macros](the-macros-are-a-program-of-their-own.md) becomes a small merge:** `giulia merge agent-a agent-a/macro --only get_document`. | Two commands that do the same. |

## 3. The design

### 3.1 The things and their flow

The design starts from the store. One table changes:

```
origins:   program | origin | definition
           L1      | P0     | 0                 L1 was made from P0, all definitions
           L1      | A1     | wrap              and from A1, only the definition wrap
```

The case of section 1, with this table:

```
           P0   wrap = x + 1
          /  \
         /    A1   Alice:    wrap = x + 2
        /    /
       L1 ···      library:  giulia merge alice library --only wrap     entry: A1, only wrap
       |
       L2          library:  wrap = x + 3

giulia merge library alice
   for wrap:                 L2 was made from A1       common version x + 2:   Alice did not change it, so x + 3 comes
   for each other definition: L2 was made from P0      common version of P0, as today
```

**New mechanisms** that this plan adds:

1. An origin that counts for some definitions.
2. A merge that starts from another common program for each definition.
3. A file `origins` in git, and an origin that a store knows only by its hash.

### 3.2 The common version of a definition

For each definition, the programs of a store make a graph of their own: **an entry for all counts in each graph, and an entry with a list only in the
graphs of its definitions.** The common programs of a definition are the last common ones in its graph. All other rules of a merge stay
([decision 12](../../documentation/design/architecture-decisions.md#12-a-merge-uses-each-last-common-program)).

Most definitions are in no list. So a merge finds the common programs for all definitions one time, as today, and then once more for each entry with a
list that one of the two sides has and the other one can reach.

**The rule that this gives:**

> Small merges of a source in any order, and then the full merge of the same source, give the same program as one full merge with the same decisions.

- After the small merge of `wrap`, the common version of `wrap` is that of the source. The source did not change it since then, so the version of the
  target stays, also when an agent decided a conflict.
- All other definitions have the common programs that they had before.
- `--replace` is the exception, because it drops a change of the target.

**A first model** tested this on 2026-12-22, before the plan was approved. It has three branches with four definitions, and random edits, small merges
and full merges, without `collect` and git. A conflict is *no question* when one of the two versions was made from the other one:

| 1,500 histories with 25 steps each | The rule was tested | It broke | Conflicts | Of them no question |
|---|---|---|---|---|
| only full merges, as today | 23,034 times | 0 | 5,708 | 555 (10 %) |
| small merges with their entries | 28,022 times | 0 | 5,205 | 379 (7 %) |
| small merges without entries | 28,022 times | 13,125 | 8,093 | 3,080 (38 %) |

So the entries remove the conflicts that the small merges add. The 7 to 10 % that stay are the known cost of
[decision 12](../../documentation/design/architecture-decisions.md#12-a-merge-uses-each-last-common-program): after merges in both directions, a definition has
more than one common version. This plan does not change it. Step 1 writes the model as a probe, with `collect`, and step 5 tests the real server.

### 3.3 What a small merge does

```
giulia merge alice main --only wrap
```

1. It finds the things that the names mean, with their members: the methods of a function, the fields of a struct, the things of a group.
2. It finds the common versions of each of them (section 3.2).
3. It calls the merge of today with this list ([Merge.gl](../../compiler/Merge.gl)). An edit of an older program already does the same with the things
   that the edit touched ([EditAnswer.gl](../../server/EditAnswer.gl)).
4. It writes the new program with two origins: the target for all definitions, and the source for each definition of the list. A definition whose
   version did not change is in the list too, because the merge looked at it.
5. It checks and tests what changed, as each merge does.

| Who changed `wrap` since the common version | The program gets | `--replace` gives |
|---|---|---|
| only Alice | her version | her version |
| only Bob | the version of Bob, and the answer says so | her version |
| both | a conflict, until the agent sends the definition that holds | her version |
| nobody | no change | no change |

- **A new definition** goes into the group that it has in the source. When the target does not have this group, it comes too.
- **A use keeps the thing that it means.** When Bob has a function `clamp_low` of his own, the `wrap` of Alice still means hers. `giulia bind` gives
  it the one of Bob.
- **A field** comes only with its struct. When the target has the struct, the struct is merged by the rules of the table above.
- **It takes effect completely, or not at all,** as each edit does.

### 3.4 The answer

```json
{"program": 9,
 "only": [{"definition": "wrap(Int)", "result": "from alice"}, {"definition": "scale(Int)", "result": "main has a newer version"}],
 "missing": [{"definition": "clamp_low", "used_by": ["wrap(Int)"]}],
 "differ": [{"definition": "LIMIT", "used_by": ["wrap(Int)"]}],
 "tests": ["test_wrap_at_zero()"],
 "still_open": 14,
 "changes": [], "errors": []}
```

| Field | What it says |
|---|---|
| `only` | what occurred to each named definition |
| `missing` | what a merged definition uses and the target does not have, also a method that the source selects for a call. `--with-used` brings these, and what they use. |
| `differ` | what a merged definition uses and both sides have in two versions. It did not change. |
| `tests` | the tests of the source that reach a merged definition, and that the target does not have |
| `still_open` | the number of definitions that a full merge would still change |

### 3.5 A library

```
giulia merge library main --only parse_number      # a program takes one function of a library
giulia merge library main --known                  # later: the newer versions of all that it has
giulia merge main library --known                  # the fixes of the program go back
```

- **`--known`** compares each definition that both programs have now.
- **What it leaves out is in the answer:** new methods of a known function under `new_methods`, and known definitions that the source deleted under
  `deleted`. The agent brings the right ones with `--only`.
- **A change that only this program needs** must not go back. The agent then names the fixes with `--only`.

### 3.6 Git, and other stores

**Git.** `giulia save` writes a file `origins` only when a program has an entry with a list that a later entry for all did not replace:

```
# origins
412       9c1e40d2…7b
412(Int)  9c1e40d2…7b
```

- **The first word** names the definition as the file `numbers` does. **The second one** is the hash of the files of the program from which it came.
  `save` computes this hash also when nobody saved that program.
- **The file `hash`** covers `origins` as it covers each other file.
- **`giulia load`** gives the program the same entries. When the store does not have a program with this hash, the entry keeps the hash. When a later
  load brings the program, a merge uses the entry.
- **A limit:** git must have this very version as a commit. If Alice made one more edit before her commit, no program has the hash. The merge then
  starts from an older common program, as today. It can ask a question that is no question, and it never gives a wrong result.

**The store of another computer.** The plan of stage 7 gives each version a name that is equal in each store. The name is computed from the origins,
so it must have the entries with a list too:

```
origins(version) = SHA-256(one line for each origin, in the order of the bytes: its name for all definitions,
                           or its name and the long numbers of the definitions in the order of their bytes)
name(version)    = SHA-256(the form of the name, SHA-256(sum), origins(version))
```

A version without such an entry has the name that the plan of stage 7 gives it. The entries go with a copy, and an entry names its program by this
name.

### 3.7 The commands

| Command | What it does |
|---|---|
| `giulia merge <from> <into> --only <definition>...` | merges only the named definitions |
| … `--with-used` | also brings each definition that they use and the target does not have |
| … `--replace` | the version of the source holds in each case |
| `giulia merge <from> <into> --known` | merges the definitions that both programs have |

The decision about a conflict stays as it is: the text of the definition that holds, after `-`. A thing to remove stands before `--only`, as today.

### 3.8 What it covers, and its limits

| Case | How |
|---|---|
| one function of another agent, before its branch is ready | `--only` |
| a fix back into a library, which then goes on | `--only` or `--known`, and the next merge asks nothing |
| a program that uses a small part of a library | `--only`, and later `--known` |
| a macro program that takes a newer helper function | `--only` |
| two programs without a common program | The first small merge brings the definitions as new ones, and each later one starts from it. |

These limits stay:

- **A definition can need more than it names.** `wrap` of Alice was tested with her version of `LIMIT`. The answer names the difference, and only the
  tests of the target find a wrong result.
- **`--known` can not know what is private.** A change of a library function that only one program needs goes back too.
- **A small merge takes the version of now.** One edit out of many edits of one definition can not be taken alone.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the design
stops the plan and asks the owner.

- [ ] **Step 1: the probe.** It changes no server. It has four parts, in the folder `probe/`.
  1. *The model.* Programs are lists of definitions with versions. Three branches get random edits, small merges, full merges and `collect`, for
     10,000 histories. The model finds the common version of each definition in two ways: by the graph of section 3.2, and by a slow search through
     the whole history. Test the rule of section 3.2, and count the conflicts that are no question, with the entries and without them.
  2. *The time.* A store with 10,000 functions and 1,000 entries with a list. Measure the search for the common programs in SQLite.
  3. *What a definition needs.* Take two versions of the compiler and of the server from the git history of Giulia. For 200 definitions by chance,
     count what is missing and what differs when the older version takes the newer definition.
  4. *Git.* Two clones exchange programs with the file `origins`. Count how often a load finds the program of an entry.

  *Done when* this plan has the numbers of the measures 1 to 4 of section 5, and the owner saw what the probe found. The probe stops the plan when the
  rule of section 3.2 has a history that breaks it, or when the median definition of part 3 misses more than 20 others.
- [ ] **Step 2: the small merge.** The column `definition`, the common programs of a definition, `--only`, and `collect`.
  *Done when* the three rows of the test of section 1 give one function, no conflict, and `x + 3`. Each row of the table of section 3.3 has a test,
  also for a struct, a field, a constant, a group, a condition, a new name and a deletion. A `collect` between any two commands changes no answer.
- [ ] **Step 3: the answer and the options.** Sections 3.4 and 3.5: `missing`, `differ`, `tests`, `still_open`, `--with-used`, `--replace` and
  `--known`.
  *Done when* the sentence of stage 9 of the roadmap holds inside one store: Bob takes two functions of Alice without the rest of her program, the
  answer names each thing that is missing, a fix of a function of a library goes from a program into the branch of the library without another thing,
  and the next merge of the library into this program has no conflict.
- [ ] **Step 4: git.** Section 3.6: the file `origins` in `save` and `load`.
  *Done when* two servers that exchange through git give the same answer to each merge as one server with the same commands, where git has each
  version. A program without an entry has the same files as before.
  *Needs* step 6 of [the plan of the compiler](the-compiler-compiles-itself.md). This is a choice and not a need: then only one server writes these
  files.
- [ ] **Step 5: the proof and the measures.** Section 5, and the documents.
  *Done when* the comparison `merges` with small merges has no difference in 100,000 random steps, and the measures hold.
- [ ] **Step 6: another store.** The entries in the name of a version and in a copy, and `alice:main` as the source of a small merge.
  *Done when* the sentence of step 3 holds with two stores in two containers, and each version has the same name in both.
  *Needs* step 4 of [the plan of stage 7](a-store-copies-the-versions-of-another-store.md).

## 5. The proof and the measures

**The proof.** The random comparison `merges` ([testing-guide.md](../../documentation/guide/testing-guide.md#the-random-comparisons)) has a second
description of the rules, which says for each part which version must hold. It gets the graph of section 3.2 and random small merges. It also tests
the rule of section 3.2: a second branch gets one full merge in the place of the small ones, and both programs must be equal. The comparisons `store`
and `exchange` get small merges too.

**The measures.** The limits are proposals of the assistant. Each time is the median of 20 runs on a machine with a load below 2, with a program of
10,000 functions.

| | Measure | Limit |
|---|---|---|
| 1 | histories of the model that break the rule of section 3.2 | 0 of 10,000 |
| 2 | the time that 1,000 entries with a list add to a full merge | 10 ms |
| 3 | the part of the conflicts that are no question, in the model with small merges and `collect` | not more than with only full merges |
| 4 | the definitions that the median definition of part 3 of the probe misses | 5 |
| 5 | the time of a small merge of one function, against an edit of this function with `set` | 2 times |
| 6 | the time that `missing`, `differ`, `tests` and `still_open` add to it | 20 ms |
| 7 | differences in 100,000 random steps of `merges` | 0 |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 6. What changes in other plans and documents

- **[The roadmap](the-roadmap.md):** since 2026-12-22, section 5.9 and proposal 24 have the decisions A to C, stage 9 names this plan, and section 7
  says that only step 6 needs stage 7.
- **[The plan of stage 7](a-store-copies-the-versions-of-another-store.md):** since 2026-12-22, its section 3.2 has the origins with a list in the name
  of a version (section 3.6). The function of the name can not change later.
- **[The plan of the macros](the-macros-are-a-program-of-their-own.md):** since 2026-12-22, a small merge stands in the place of its command `take`.
- **Stage 8 of the roadmap:** the rule "the new version has all edits of the branch" counts only the entries for all definitions.
- **The documents:** [program.md](../../documentation/package/compiler/program.md#a-merge-and-an-edit-of-an-older-program),
  [store.md](../../documentation/package/server/store.md), [git.md](../../documentation/package/server/git.md),
  [command-reference.md](../../documentation/guide/command-reference.md), and decision 12.

## 7. Risks

- **A definition pulls half a program with it.** `--with-used` then brings hundreds of definitions. Part 3 of the probe measures this on real
  programs.
- **The entries grow.** `--known` for a library of 1,000 functions writes 1,000 rows. A full merge replaces them. A program that never makes a full
  merge keeps them, and measure 2 has this case.
- **Agents make only small merges.** Two branches then come apart, because nobody sees the rest. The field `still_open` shows its size.
- **The words `merge` and `--only` hide that the source is not merged.** An agent can delete the branch of Alice after a small merge. `delete-branch`
  already says that the edits of this branch are lost.
- **Other plans change the same files.** [The restrictions](a-function-keeps-a-set-of-restrictions.md) and the facts add parts of a thing, and stage 7
  changes the store. The form of the store has one number, so each plan that changes it takes the next one.

## 8. Not in this plan

- **One edit out of many.** The store keeps versions, and no list of edits
  ([decision 33](../../documentation/design/architecture-decisions.md#33-the-store-keeps-no-history)).
- **A merge of some lines of a definition.**
- **A program that names the libraries that it uses,** with their versions. A library stays a branch that a program merges.
- **A mark that says that a change of a library function is private.** `--only` names what goes back.
- **The public:** a library of a person that nobody knows (decision 17 of the roadmap).
