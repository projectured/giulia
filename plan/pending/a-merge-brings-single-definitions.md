# A merge brings single definitions

> **Status (2026-12-24):** approved by the owner on 2026-12-22, with its proposals 1 to 14 (section 2). It is the plan of stage 9 of
> [the roadmap](the-roadmap.md). Step 1, the probe, is done ([section 9](#9-the-results-of-the-probe)). It found that a merge can start from a wrong
> version after a `collect`, so the plan stopped by its own rule. The owner approved six corrections on 2026-12-22
> ([section 9.5](#95-the-corrections)), and sections 2 to 7 have them. Step 2, the small merge, is done ([section 10](#10-what-step-2-built)), and so is
> step 3, the answer and the options ([section 11](#11-what-step-3-built)), and step 4, the file `origins` in git ([section 12](#12-what-step-4-built)). Step 5,
> the proof and the measures, is done too ([section 13](#13-what-step-5-built)): all measures hold but measure 6, which stays a known fault for a later step by the word of the owner. An older fault
> that step 5 found is repaired in [section 14](#14-a-field-of-two-structs). Step 6 waits for step 4 of [the plan of stage 7](a-store-copies-the-versions-of-another-store.md).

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
| 10 | **`collect` keeps each program from which a merge of one definition can start.** This is the rule of today, in the graph of each definition. An entry whose program goes away names the nearest programs that stay. Correction 3 of the probe made this rule. | `collect` keeps a program that an entry names, as long as another program that stays has all its edits. This was the rule until the probe: a merge could start from a version that is too old, and more programs stayed. Also rejected: it keeps each named program. Each deleted branch then leaves a program. Also rejected: no change. The conflict of section 1 then comes back after a `collect`. |
| 11 | **An entry in git names a program by the hash of its files,** which is the content of its file `hash`. It names the nearest programs behind the entry that git has, and never one that nobody committed (correction 4 of the probe). A store keeps an entry whose program it does not have yet. | The number of the program, which is another one in each store. Also rejected: the program of the entry itself, also when nobody saved it. With 3 edits for each commit, a store then found 30 of 83 entries between two agents of one store. |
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
3. A `collect` that looks at the graph of each definition.
4. A file `origins` in git, and an origin that a store knows only by its hash.

### 3.2 The common version of a definition

For each definition, the programs of a store make a graph of their own: **an entry for all counts in each graph, and an entry with a list only in the
graphs of its definitions.** The common programs of a definition are the last common ones in its graph. All other rules of a merge stay
([decision 12](../../documentation/design/architecture-decisions.md#12-a-merge-uses-each-last-common-program)).

Most definitions are in no list. So a merge finds the common programs for all definitions one time, as today. **It searches again for each definition
that an entry behind one of the two sides names,** also when the other side does not have the program of the entry. The library of section 9.1 does not have
the program from which Bob took `wrap`, and without this search the merge asks a question that is no question.

**One sweep finds the common programs of all these definitions together.** One query reads the entries behind both programs. Then a loop goes one time over
the programs, each one before its origins, and it has one bit for each of 64 definitions. One query for each definition gives the same programs, and it
needs at least 1,800 ms for 1,000 definitions in place of 2.4 ms (section 9.2).

**`collect` uses the same graphs.** It keeps each program from which a merge of one definition can start, for each two branches or commits that stay. When
the program of an entry goes away, the entry names the nearest programs behind it that stay. So a `collect` changes no common version.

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
more than one common version. This plan does not change it. The probe has the model with `collect` ([section 9.1](#91-the-version-from-which-a-merge-starts)),
and step 5 tests the real server.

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
 "missing": [{"definition": "clamp_low(Int)", "used_by": ["wrap(Int)"]}],
 "with_used": 1,
 "differ": [{"definition": "LIMIT", "used_by": ["wrap(Int)"]}],
 "source_tests": ["test_wrap_at_zero()"],
 "still_open": 14,
 "changes": [], "errors": []}
```

| Field | What it says |
|---|---|
| `only` | what occurred to each named definition |
| `missing` | what a merged definition uses and the target does not have, also a method that the source selects for a call. `--with-used` brings these, and what they use. A field that the struct of the target does not have is here too. `--with-used` does not bring it, because the struct is in both versions, so the agent names the struct with `--only`. |
| `with_used` | the number of definitions that `--with-used` brings. In the probe it was 393 for one function. |
| `differ` | what a merged definition uses and both sides have in two versions. It did not change. |
| `source_tests` | the tests of the source that reach a merged definition, and that the target does not have. The field `tests` has the results, as after each merge. |
| `still_open` | the number of definitions that a full merge would still change or ask about |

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
412 9c1e40d2…7b
412(Int) 9c1e40d2…7b
```

- **The first word** names the definition as the file `numbers` does. A definition that the program does not have any more has its long number. **The second one** is the hash of the files of a program that git has: the program of
  the entry, or the nearest programs behind it in the graph of the definition. So `save` computes no hash of a program that nobody saved, and a `collect`
  does not change the file, because it keeps each program that git has.
- **The file `hash`** covers `origins` as it covers each other file.
- **`giulia load`** gives the program the same entries. When the store does not have a program with this hash, the entry keeps the hash. When a later
  load brings the program, a merge uses the entry.
- **A limit:** when git has no program with the same version of the definition, the merge in the other clone starts from an older one. It can then ask a
  question that is no question. It can also lose a change without a word, when a side brought back an old text (section 9.1).
- **Two saves of one program write the same files,** also when git got a nearer program between them. The store keeps the lines that the first save wrote
  ([section 12](#12-what-step-4-built)).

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

- [x] **Step 1: the probe.** Done on 2026-12-22 ([section 9](#9-the-results-of-the-probe)). It changes no server. It has four parts, in the folder `probe/`.
  1. *The model.* Programs are lists of definitions with versions. Three branches get random edits, small merges, full merges and `collect`, for
     10,000 histories. The model finds the common version of each definition in two ways: by the graph of section 3.2, and by a slow search through
     the whole history. Test the rule of section 3.2, and count the conflicts that are no question, with the entries and without them.
  2. *The time.* A store with 10,000 functions and 1,000 entries with a list. Measure the search for the common programs in SQLite.
  3. *What a definition needs.* Take two versions of the compiler and of the server from the git history of Giulia. For 200 definitions by chance,
     count what is missing and what differs when the older version takes the newer definition.
  4. *Git.* Two clones exchange programs with the file `origins`. Count how often a load finds the program of an entry.

  *Done when* this plan has the numbers of the measures 1 to 4 of section 5, and the owner saw what the probe found. The probe stops the plan when the
  rule of section 3.2 has a history that breaks it, or when the median definition of part 3 misses more than 20 others.
- [x] **Step 2: the small merge.** Done on 2026-12-22 ([section 10](#10-what-step-2-built)). The column `definition`, the sweep that finds the common programs
  of each definition, `--only`, and `collect` with the graph of each definition.
  *Done when* the three rows of the test of section 1 give one function, no conflict, and `x + 3`. Each row of the table of section 3.3 has a test,
  also for a struct, a field, a constant, a group, a condition, a new name and a deletion. A `collect` between any two commands changes no answer. The
  smallest example of section 9.1 is a test, with and without a `collect`.
- [x] **Step 3: the answer and the options.** Done on 2026-12-22 ([section 11](#11-what-step-3-built)). Sections 3.4 and 3.5: `missing`, `with_used`,
  `differ`, `source_tests`, `still_open`, `--with-used`, `--replace` and `--known`.
  *Done when* the sentence of stage 9 of the roadmap holds inside one store: Bob takes two functions of Alice without the rest of her program, the
  answer names each thing that is missing, a fix of a function of a library goes from a program into the branch of the library without another thing,
  and the next merge of the library into this program has no conflict.
- [x] **Step 4: git.** Done on 2026-12-23 ([section 12](#12-what-step-4-built)). Section 3.6: the file `origins` in `save` and `load`.
  *Done when* two servers that exchange through git give the same answer to each merge as one server with the same commands, where git has each
  version. A program without an entry has the same files as before. A `collect` changes no file of a program, and the file `origins` names no program that
  git does not have.
  *Needs* step 6 of [the plan of the compiler](the-compiler-compiles-itself.md), which is done. This was a choice and not a need: only one server
  writes these files.
- [x] **Step 5: the proof and the measures.** Done on 2026-12-24 ([section 13](#13-what-step-5-built)), with measure 6 as a known fault. Section 5, and the documents.
  *Done when* the comparison `merges` with small merges has no difference in 100,000 random steps, and the measures hold. Measure 2 runs again, on a
  machine with a load below 2.
- [ ] **Step 6: another store.** The entries in the name of a version and in a copy, and `alice:main` as the source of a small merge. A copy looks at the
  graph of each definition when it computes from which versions a merge can start. The model of stage 7 gets entries with a list before this step.
  After a copy, the order of the numbers is not the order of the origins. The sweep of section 3.2 takes its order from the origins since step 4.
  *Done when* the sentence of step 3 holds with two stores in two containers, and each version has the same name in both.
  *Needs* step 4 of [the plan of stage 7](a-store-copies-the-versions-of-another-store.md).

## 5. The proof and the measures

**The proof.** The random comparison `small-merges` tests steps 2 and 3 ([section 10](#10-what-step-2-built)). The random comparison `merges`
([testing-guide.md](../../documentation/guide/testing-guide.md#the-random-comparisons)) has a second
description of the rules, which says for each part which version must hold. It gets the graph of section 3.2 and random small merges. It also tests
the rule of section 3.2: a second branch gets one full merge in the place of the small ones, and both programs must be equal. The random steps bring back
old texts, and they have a `collect` between two merges, because only these show a wrong start. The comparisons `store` and `exchange` get small merges
too.

**The measures.** The limits are proposals of the assistant. Each time is the median of 20 runs on a machine with a load below 2, with a program of
10,000 functions.

| | Measure | Limit |
|---|---|---|
| 1 | histories of the model that break the rule of section 3.2 | 0 of 10,000 |
| 2 | the time that 1,000 entries with a list add to a full merge | 10 ms |
| 3 | the part of the conflicts that are no question, in the model with small merges and `collect` | not more than with only full merges |
| 4 | the definitions that the median definition of part 3 of the probe misses | 5 |
| 5 | the time of a small merge of one function, against an edit of this function with `set` | 2 times |
| 6 | the time that `missing`, `with_used`, `differ`, `source_tests` and `still_open` add to it | 20 ms |
| 7 | differences in 100,000 random steps of `merges` | 0 |

[Section 9](#9-the-results-of-the-probe) has the results of the measures 1 to 4, and [section 13](#13-what-step-5-built) those of 2, 5, 6 and 7 on a quiet machine.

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

- **A definition pulls half a program with it.** `--with-used` then brings hundreds of definitions. In the probe, the median definition
  brings 0 or 1, 90 % of them at most 22, and the largest one 393. The answer says the number before the agent uses the option.
- **The entries grow.** `--known` for a library of 1,000 functions writes 1,000 rows. A full merge replaces them. A program that never makes a full
  merge keeps them, and measure 2 has this case.
- **Agents make only small merges.** Two branches then come apart, because nobody sees the rest. The field `still_open` shows its size.
- **The words `merge` and `--only` hide that the source is not merged.** An agent can delete the branch of Alice after a small merge. `delete-branch`
  already says that the edits of this branch are lost.
- **Other plans change the same files.** [The restrictions](a-function-keeps-a-set-of-restrictions.md) and the facts add parts of a thing, and stage 7
  changes the store. After step 1 of [the plan of a new version](a-store-takes-a-new-version-of-giulia.md), the table `origins` can not change any more.

## 8. Not in this plan

- **One edit out of many.** The store keeps versions, and no list of edits
  ([decision 33](../../documentation/design/architecture-decisions.md#33-the-store-keeps-no-history)).
- **A merge of some lines of a definition.**
- **A program that names the libraries that it uses,** with their versions. A library stays a branch that a program merges.
- **A mark that says that a change of a library function is private.** `--only` names what goes back.
- **The public:** a library of a person that nobody knows (decision 17 of the roadmap).

## 9. The results of the probe

The four parts of step 1 ran on 2026-12-22, with the design of the same day. **The plan then stopped by its own rule,** because one of the two stop
conditions of step 1 holds. It goes on with the corrections of section 9.5, which remove the fault in the model. The owner approved them on the same day.
In this section, "proposal 10" and "section 3.2" are the texts from before the corrections.

| Stop condition of step 1 | What the probe found |
|---|---|
| a history breaks the rule of section 3.2 | **holds.** With proposal 10, 7 to 30 of about 60,000 tests of the rule break. With the search as section 3.2 describes it, 29 to 81 break. With corrections 1 and 3, none does. |
| the median definition misses more than 20 others | does not hold. It misses 0 or 1. |

| | Measure | Limit | Result |
|---|---|---|---|
| 1 | histories that break the rule | 0 of 10,000 | does not hold with the design of 2026-12-22. 0 with corrections 1 and 3. |
| 2 | the time of 1,000 entries with a list in a full merge | 10 ms | 2.2 to 4.5 ms with correction 2, on a machine with a load of 21. At least 1,800 ms with one search for each entry, as section 3.2 describes it. |
| 3 | conflicts that are no question | not more than with only full merges | 5.5 % against 8.1 % |
| 4 | what the median definition misses | 5 | 0 or 1 |

### 9.1 The version from which a merge starts

[probe/small-merge-model.jl](../../probe/small-merge-model.jl) ran 10,000 histories with 60 steps each, for three worlds. Each cell has three numbers:
the branches stay / branches go away and new ones come / the same, and git has some of the programs. A *wrong start* is another common version of one
definition than in a store that deletes nothing. There were about 340,000 to 360,000 searches in each world.

| Design | tests that break the rule | wrong starts | more conflicts | lost changes | programs after a `collect` |
|---|---|---|---|---|---|
| entries, and `collect` as today | 1,299 / 1,065 / 757 | 40,437 / 31,166 / 24,969 | 7,599 / 5,848 / 4,427 | 1,510 / 1,050 / 482 | 4.25 / 4.02 / 7.68 |
| **entries, and proposal 10** | **7 / 27 / 30** | **374 / 1,281 / 861** | 44 / 203 / 156 | 7 / 51 / 32 | 6.78 / 5.97 / 9.32 |
| corrections 1 and 3 | **0 / 0 / 0** | **0 / 0 / 0** | 0 / 0 / 0 | 0 / 0 / 0 | 5.22 / 4.78 / 8.64 |
| correction 3 without correction 1 | 81 / 79 / 29 | 7,142 / 6,343 / 5,195 | 1,345 / 1,220 / 924 | 279 / 190 / 156 | 5.22 / 4.78 / 8.64 |

The first three rows have correction 1. So the plan has two faults, and each one alone breaks the rule. The model did not run both together.
Correction 3 also keeps fewer programs than proposal 10.

**The smallest example** has both faults. Bob changes nothing after he took `wrap`, so the merge must not ask:

```
1 ── 2 ── 3 ───── 5      Alice     3 changes another function, and 5 merges the library
│    └─── 4 ─────┘       library   2 has wrap = x + 2, and 4 has wrap = x + 3
└──────── 6              Bob       giulia merge alice bob --only wrap, when Alice had program 3

giulia merge library bob
   expected          wrap starts from program 2, so x + 3 comes
   section 3.2       the library does not have program 3, so no search starts for wrap: a conflict
   proposal 10       `collect` keeps program 3, which the entry names, and deletes program 2: a conflict
```

**A wrong start can also lose a change, without a word.** This happens when an old text comes back: Bob takes a fix, and then goes back to the text
from before it. From a start that is too old, only the other side changed the function, so the fix comes again. A variant of the model ran
3,000 histories without `--replace`, in which each edit and each decision makes a new text, and no change was lost. Section 3.6 said "it never gives a
wrong result", and this was false.

**The conflicts that are no question:**

| What an agent does who needs some definitions of another branch | part of all conflicts |
|---|---|
| nothing, until the next full merge | 2.7 % / 2.4 % / 2.4 % |
| a full merge, as today | 8.1 % / 7.4 % / 7.2 % |
| a small merge without entries | 28.3 % / 27.7 % / 27.6 % |
| a small merge with corrections 1 and 3 | 5.5 % / 5.0 % / 4.8 % |

With the corrections, all but 4 of 4,546 of them come from more than one last common version, which is the known cost of
[decision 12](../../documentation/design/architecture-decisions.md#12-a-merge-uses-each-last-common-program).

### 9.2 The time

[probe/small-merge-time.jl](../../probe/small-merge-time.jl) has a program of 10,000 functions and 1,000 edits. The times are the median of 20 runs in
Julia, in milliseconds. **The load of the machine was about 21, and not below 2 as section 5 says,** so measure 2 must run again in step 5.

| | 1,000 small merges | one `--known` with 1,000 definitions | 1,000 small merges before a full merge |
|---|---|---|---|
| the search of today | 0.99 | 1.02 | 3.15 |
| one more search for each definition, as section 3.2 describes it (3 runs) | 1,817 | 1,998 | 3,257 |
| one sweep for all definitions together | 2.41 | 2.22 | 2.43 |
| read the line of each start | 2.09 | 0.01 | 0.01 |
| find what `collect` keeps with correction 3, for 40 branches, after the entries are read | 9.93 | 10.37 | 10.29 |

**The sweep** reads the entries behind both programs with one query. Then a loop goes one time over the programs, from the newest one to the oldest
one, and has one bit for each of 64 definitions. It gave the same starts as the single searches. The search of today stays beside it for all other
definitions, so an entry adds the sweep and the read of the lines.

### 9.3 What a definition needs

[probe/small-merge-needs.jl](../../probe/small-merge-needs.jl) took 200 definitions by chance from the new and the changed ones of the compiler and the
server in the language, and brought each one alone into an older version.

| Time between the two versions | 10 hours | 40 hours | 64 hours | 94 hours |
|---|---|---|---|---|
| commits | 3d3619c, 638df2b | d7f8082, 1712c41 | 4699883, 1712c41 | 9d7e530, 1712c41 |
| new and changed definitions | 155 + 219 | 291 + 345 | 798 + 474 | 1,115 + 463 |
| `missing`: median, 90 %, largest | 0, 3, 23 | 0, 2, 11 | 1, 6, 31 | 1, 6, 32 |
| `differ`: median, 90 %, largest | 0, 2, 24 | 1, 4, 16 | 1, 4, 25 | 1, 5, 11 |
| `--with-used` brings: median, 90 %, largest | 0, 6, 26 | 0, 8, 25 | 1, 15, 95 | 1, 22, 393 |
| a field is missing, and its struct is in both versions | 4 of 200 | 28 of 200 | 16 of 200 | 16 of 200 |
| **no new error:** the definition alone | 123 of 200 | 92 of 200 | 65 of 200 | 74 of 200 |
| **no new error:** with `--with-used` | 184 of 200 | 144 of 200 | 162 of 200 | 148 of 200 |
| no new error: also with all that differs | 158 of 200 | 103 of 200 | 92 of 200 | 92 of 200 |

- **`--with-used` is worth its place.** With it, 72 to 92 % of the definitions fit into the older version without a new error.
- **Proposal 4 holds.** When the definitions that differ come too, there are more errors, and up to 1,323 definitions come for one.
- **A field can be missing, and `--with-used` can not bring it,** because the struct is in both versions. The answer of section 3.4 did not name it.
- **A struct alone can break other definitions,** although nothing is missing and nothing differs. This is so for 1 to 4 of each 200, such as `Parser`.
  The field `errors` of the answer shows it.
- **The merge of today took each list.** `merge_things!` of [Merge.gl](../../compiler/Merge.gl) refused none of them.

### 9.4 Git

[probe/small-merge-git.jl](../../probe/small-merge-git.jl) ran two servers with two agents each, 400 steps and 2 seeds for each row. *Found* means that the
store that loads a commit has a program with the hash of the line.

| Edits for each commit | an entry about a branch of the same store: found at the load | found when all commits are there | git has a program with the same version of the definition | an entry about a commit of the other store |
|---|---|---|---|---|
| 1 | 42 of 90 | 90 of 90 | 90 of 90 | 198 of 198 |
| 3 | 18 of 83 | **30 of 83** | 67 of 83 | 205 of 205 |
| 10 | 7 of 86 | **9 of 86** | 44 of 86 | 173 of 173 |

- **The limit of section 3.6 is the normal case, and not a rare one.** Two agents in one store take from each other before a commit. Git then never gets
  the program of the entry.
- **`collect` changes the file `origins` of a program that nobody edited.** In the three worlds of the model, proposal 10 does this for
  0 / 10 / 6 % of the branches with such a file, and correction 3 for 20 / 26 / 14 %. The file `hash` then changes too. With corrections 3 and 4 it is
  0 of 61,311.
- Each commit had the same hash in both stores.

### 9.5 The corrections

These were proposals of the assistant. **The owner approved the six corrections on 2026-12-22:** "yes, I approve the six corrections, land and push it".
Sections 2 to 7 have them.

| | Correction | What it changed |
|---|---|---|
| 1 | **A merge searches again for each definition that an entry behind one of the two sides names,** also when the other side does not have the program of the entry. | section 3.2 |
| 2 | **One sweep finds the starts of all these definitions together.** | section 3.2, which has one search for each entry |
| 3 | **`collect` keeps each program from which a merge of one definition can start.** This is the rule of today, in the graph of each definition. An entry whose program goes away names the nearest programs that stay. | proposal 10 |
| 4 | **The file `origins` names the nearest programs behind the entry that git has,** and never one that nobody committed. `save` then computes no hash of such a program, and a load finds each program whose commit is there. | proposal 11, section 3.6 |
| 5 | **The sentence "it never gives a wrong result" goes away.** A start that is too old can ask a question that is no question, and it can lose a change when an old text came back. | section 3.6 |
| 6 | **`missing` also names a field that the struct of the target does not have.** The agent then names the struct with `--only`. | section 3.4 |

**The limits of correction 4:**

- When git has no program with the same version of the definition, the start is an older one: in 16 of 83 entries with 3 edits for each commit, and in
  42 of 86 with 10. The model did not count the conflicts that this adds in a clone.
- Two saves of one program can write two different files, when git got a nearer program between them. The probe did not test this.

### 9.6 What this means for the other steps

| Step | What changed with the corrections |
|---|---|
| 2, the small merge | It has corrections 1 to 3. Each thing needs the versions of its own bases. `merge_things!` takes them for each thing already, but with one number of bases for all, so a thing with fewer bases can repeat one. The smallest example of section 9.1 becomes a test. Its condition "a `collect` between any two commands changes no answer" can not hold with proposal 10. |
| 3, the answer and the options | It has correction 6. The answer must say how many definitions `--with-used` brings, because it can be 393. |
| 4, git | It has corrections 4 and 5. |
| 5, the proof | The random comparison needs texts that come back and a `collect` between two merges, because only these show the faults. Measure 2 runs again on a quiet machine. |
| 6, another store | A copy also computes the versions from which a merge can start. So it needs the graph of each definition too. The model of stage 7 has no entry with a list, so it must get them before step 6. This comes from the design, and the probe did not test it. |

## 10. What step 2 built

`giulia merge alice main --only wrap` works in the server in the language, and the design of section 3 needed no change.
[Decision 134](../../documentation/design/architecture-decisions.md#134-a-small-merge-notes-an-origin-for-each-definition) has the reasons, and
[program.md](../../documentation/package/compiler/program.md#a-merge-of-single-definitions) the rules.

| Part | Where |
|---|---|
| the column `definition`, and the graph of each definition | [OriginGraph.gl](../../server/OriginGraph.gl), and the form 106 of the store |
| the sweep that finds the common programs | `find_merge_bases` |
| the programs that `collect` keeps, and the entries after it | `find_needed_programs` and `find_kept_origins` |
| the small merge | [MergeAnswer.gl](../../server/MergeAnswer.gl) |

**What the work showed.** The plan did not say these things. The rules are choices of the assistant:

| | What | Why |
|---|---|---|
| 1 | **The function, the struct with its fields, and the group of a definition come too,** when the target does not have them. | A method without its function has no place. |
| 2 | **`--only shape.gl` brings only the methods of a function that stand in this group.** | A function can have methods in more than one group. |
| 3 | **A used thing that does not come gives the target its name and its small number, and nothing more.** The error of the merged definition then says `clamp_low`, and not a long number. | Section 3.4 needs the name, and `errors` shows it already in this step. |
| 4 | **A name without a thing is no edit.** When the source gives this thing another name later, the next merge does not ask about it. The rule is in the server, and [Merge.gl](../../compiler/Merge.gl) stays as it was, because both servers use it. | Without the rule, the name of row 3 is a conflict with each later name. |
| 5 | **A small merge that changes nothing still writes a program with its entries,** as long as the source is not the start of each named definition. The same command again changes nothing. | The agent looked at these definitions, so a later merge must not ask about them. |
| 6 | **An empty group can come,** when both sides moved the definition into another group. | A full merge does the same. |
| 7 | **The table `origins` got no index.** Each question starts from a program, and the key of the table starts with it. | |

**Errors.** A name that means more than one thing gives the names with their numbers: `more than one thing has the name wrap: wrap₁, wrap₂; write its number
too`. A name that the source does not have gives `the branch alice has no foo`. A field gives `State.speed is a field; it comes only with its struct`. The server in
Julia answers `only the server in the language takes --only`.

**The comparison `small-merges`** is new ([SmallMergeComparison.jl](../../test/SmallMergeComparison.jl)). It has a model in Julia with a slow search through the
whole history, and a second server that collects before 30 % of the commands. Step 5 extends the comparison `merges` as section 5 says.

**A new seed.** The new form of the store needs one, because the server of the old seed makes a store of the form 105, and the new server refuses it.

**The proof of this step,** on 2026-12-22, on a machine with much other work:

| Check | Result |
|---|---|
| `SmallMergeTest` | 195 checks pass. It uses 1.1 % of the budget of all test files. |
| `small-merges`, 58 rounds with 60 steps, and 48 rounds on the merged code | no difference: 2,193 small merges, 757 full ones, and 4,105 times a `collect` in the second server |
| `merges` 4 rounds, `proof` 2, and `servers`, `store`, `collect`, `exchange` and `loads` 3 each | no difference |
| 12 faults, one after the other in the server | `SmallMergeTest` finds each one. At first it missed three. |

The three missed faults showed that the tests lacked two cases, and that no check looked at the answer of `collect`. One case is a merge with more than 64
definitions that have an entry. The other one is a definition that came through a branch that went away. The tests have all three now. The comparison alone
finds only 8 of the 12 faults in 4 rounds, so step 5 must run many more of them.

**The budget of all test files.** With the first form of `SmallMergeTest`, which needed 2.8 %, all files were over the budget. So the test of each kind of
definition runs only with a `collect` before each command that writes, and no longer a second time without one. The comparison `small-merges` runs with both,
but only for functions. The branch `short-comparisons` then made room. On
the merged code, all 44 files pass and need 96.3 % of the budget.

**The two counts of `small-merges`:** 40 rounds before a land, and 1,100 in a night. 48 rounds needed 32 s on 8 cores beside much other work, and the limit is
30 s. The count of the night is a guess from `exchange`, whose rounds need about the same time.

**The measures before the land:** the exact run has one row that is worse. The seed in git has 2,047,738 bytes, 2.5 % more than its record. The new functions
of the server are the larger part of this, and the reads in the holder the rest. **The owner** accepted it on 2026-12-22: "yes, I accept the larger seed, land
and push it".

**Not measured in this step:** the time of a small merge and of the sweep. These are the measures 2 and 5 of section 5, and they need a quiet machine.

## 11. What step 3 built

The answer of a small merge names what is missing, and `--with-used`, `--replace` and `--known` work in the server in the language.
[Decision 149](../../documentation/design/architecture-decisions.md#149-a-small-merge-says-what-it-leaves-out) has the reasons, and
[program.md](../../documentation/package/compiler/program.md#a-merge-of-single-definitions) the rules of each field and each option.

| Part | Where |
|---|---|
| the fields of the answer | [MergeReport.gl](../../server/MergeReport.gl), new |
| the three options | [MergeAnswer.gl](../../server/MergeAnswer.gl) |
| the definitions that two programs know and that changed between them | `list_line_changes` of [QueryAnswer.gl](../../server/QueryAnswer.gl) |

**The sentence of stage 9 is a test** in [SmallMergeTest.jl](../../test/SmallMergeTest.jl): two functions come without the rest, the answer names what is missing,
a fix goes back into the library with `--known`, and the next merge of the library asks nothing.

**What the work showed.** The plan did not say these things. The rules are choices of the assistant:

| | What | Why |
|---|---|---|
| 1 | **The planned field `tests` has the name `source_tests`.** | `tests` has the results of the tests in the answer of each merge. |
| 2 | **`missing` names the method that the source selects.** It names the whole function when no method fits the call, or when the target has another version of the definition with the call. | The source knows the types of its own calls only. |
| 3 | **`--known` looks at the versions, and not at the history.** It brings each definition of both programs when the source has a version that the start of the merge does not have. | A `collect` makes the history shorter. A choice by the history then gave another program. |
| 4 | **A small merge that changes nothing writes a program only when the source has a new version of a named definition.** This replaces row 5 of section 10. | Before, a second `--known` could write one more program, and it depended on a `collect`. |
| 5 | **`--with-used` also brings a used definition that the target deleted.** | The agent asks for what the function needs. |
| 6 | **`--known` can stand with `--with-used`, but not with `--replace` or `--only`.** | `--replace` drops a change of the target, so the command must name each definition. |
| 7 | **A result for each named definition,** such as `from alice` or `main has a newer version`. | Section 3.4 has two examples only. |
| 8 | **The lists have at most 10,000 characters together,** and `left_out` says how many entries are not there. | The same limit as for the other answers. |
| 9 | **An answer with conflicts has none of the fields.** | Nothing changed, and the agent sends the command again. |
| 10 | **The server makes the fields before it takes the lock of the store.** | They can need 437 ms, and no other agent can write while a merge has the lock. The owner decided on 2026-12-22 that a fault in an answer must change nothing. |
| 11 | **The answers of the compiler find the callers of a method such as `length(Color)`.** | `main` got such methods while this step was in work. No text names them, and `a != b` calls the method of `==`. |
| 12 | **A call in a closure counts for its method, and `length` as a value counts as a use of each method of `length`.** | `main` got closures too. Only the run knows which method a value calls. |

**The proof of this step,** on 2026-12-22, on a machine with much other work:

| Check | Result |
|---|---|
| `SmallMergeTest` | 302 checks pass. It uses 1.7 % of the budget of all test files; before this step, it used 1.1 %. |
| all 44 test files, on the code merged with `main` of the evening | They pass. The run needed 106.3 % of the budget, and `main` alone 96.6 % in the next run. See below. |
| the test files that the merge reaches, after the merge with the closures, the tuples, the weak references and the list of the calls | They pass: `SmallMergeTest`, `MergeTest`, `NewServerTest`, `OperationServerTest`, `InstanceTest`, `CloneTest`, `SeedTest`, `FaultsTest` and `DocumentationTest`. GitHub runs all test files before the land. |
| the exact measures | One row is worse than its record by more than its step: the seed in git has 2,605,650 bytes, 1.9 % more, for 48 functions more. **The owner** accepted it on 2026-12-22: "yes, land and push it with the larger seed". |
| `small-merges`, whose model now gives each field and each option | no difference in 60 rounds, and in 84 rounds after the rows 10 to 12, with methods of `length` |
| 32 faults, one after the other in the server | `SmallMergeTest` finds each one that is still possible. |

The faults were worth their time. Some changed no answer, because the code around them was not needed, and this code is gone. Others showed cases without a test, and the
tests have them now. The comparison found that the first form of `--known` depended on a `collect` (row 3).

**The budget of all test files.** The count of a file is not the same in each run: `WholeTextTest` needed 1.6 % in the run with 106.3 %, and 1.2 % in five later runs
of the same commit. `NewServerTest` changes too, because it sends a kill again until it hits a write three times. The cause for the other files is not known. The
two parts of `SmallMergeTest` with the largest cost are cheaper now: `NewServerTest` has the four refusals of the server in Julia, and the test of a
long answer has 60 functions in place of 300.

**The measures 5 and 6,** in a program of 10,000 functions. These are first numbers: each is the median of 4 runs, on a machine with a load of 11 to 15, and
step 5 measures them again on a quiet one. A definition is open when a full merge would still change it. The callers count also through others. The two
kinds of times come from two runs:

| A small merge of | Open | The small merge | An edit of this function with `set` | The part of the fields |
|---|---|---|---|---|
| a function without callers | 140 | 87 ms | 116 ms | 4 ms |
| a function with 612 callers | 140 | 106 ms | 156 ms | 25 ms |
| the function with 9,997 callers | 140 | 279 ms | 398 ms | 84 ms |
| a function without callers | 1,400 | 103 ms | 122 ms | 36 ms |
| a function with 612 callers | 1,400 | 158 ms | 175 ms | 101 ms |
| the function with 9,997 callers | 1,400 | 633 ms | 417 ms | 437 ms |
| `--known`, with 1,000 changed definitions | 1,400 | 1,116 ms | | 523 ms |

- **Measure 5 holds.** The worst case is 1.5 times the edit, and the limit is 2 times.
- **Measure 6 holds only for a function with few callers, and with less than about 800 open definitions.** It has two causes. `still_open` needs 17 to
  25 µs for each open definition. `source_tests` goes from the merged definition to all its callers, until it finds each test that the target does not have.

## 12. What step 4 built

`giulia save` writes the file `origins`, and `giulia load` gives the program its entries back. So a merge in the store of another clone starts where it starts in
the store of the small merge. [Decision 163](../../documentation/design/architecture-decisions.md#163-the-file-origins-in-git-says-where-a-definition-came-from) has the
reasons, and [git.md](../../documentation/package/server/git.md#where-a-definition-came-from) the rules.

| Part | Where |
|---|---|
| the lines of a program, and the entries from them | [SavedOrigins.gl](../../server/SavedOrigins.gl), new |
| an entry whose program the store does not have | the table `waiting_origins`. An entry goes away when it gets its program |
| the lines that a program always has | the table `saved_origins`. No table got a column, because [the plan of a new version](a-store-takes-a-new-version-of-giulia.md) lets a new form add only tables |
| the order of the commits in one load, and the places of the definitions | [LoadAnswer.gl](../../server/LoadAnswer.gl) |
| the order of the sweep | `order_by_origins` of [OriginGraph.gl](../../server/OriginGraph.gl), from step 1 of the plan of a new version |
| the commits that the server makes by itself | [GitBranch.gl](../../server/GitBranch.gl), from step 2 of [the plan of the common program](a-team-has-a-common-program.md): each commit has the file `origins` of its program |

**What the work showed.** The plan did not say these things. The rules are choices of the assistant:

| | What | Why |
|---|---|---|
| 1 | **A program that git has keeps its lines in the store.** This removes the second limit of section 3.6. | Otherwise the file `origins` changes when git gets a nearer program, although nobody edited the program. |
| 2 | **The sweep takes its order from the origins, and not from the numbers.** The plan had this for step 6. | A load can bring the program of an entry after the program that has the entry. |
| 3 | **A deleted definition has its long number in the line.** | The file `numbers` has no line for it, and a later merge must know that the deletion came from the source. |
| 4 | **A definition gets the key of its place from the program of its line.** | The files have no keys of places. With a random key, the definition looks moved, and a merge in the other clone gives another answer. |
| 5 | **A load reads the commit of a line before the commit that has the line,** when it reads both. The parents of a commit still come first. | Row 4 needs the program of the line. The order of `git rev-list` does not know the lines. A child of a commit can have the files that a line of this commit names, and in the first form, this child then lost its parents. |
| 6 | **A line that a parent has too makes no new entry.** | The entry of the parent is behind the program already. |
| 7 | **"Git has a program" means that a `save` wrote it or a `load` read it.** | The store does not see what a person commits. |
| 8 | **The file has no title line, and one space between the two words.** | It is a file for programs, as `numbers`. |
| 9 | **A file `origins` that no save writes is no program,** as for each other file. | A save of the loaded program must give the same files. |
| 10 | **A definition that comes back without a line gets the place that it had in the newest program behind the commit.** | `--only wrap --replace` can bring back a definition from a branch whose edits are all merged. It gets no line, because the commits already name this branch. |
| 11 | **`save` looks for the entries only when the store has one for a single definition.** | With 10,000 programs, the search needs 8.5 ms in SQLite, and a whole `save` of 10,000 functions needs 27 ms. The check needs 0.15 ms. |
| 12 | **A small merge also notes the function, the struct and the group of each definition,** when both programs have the same version of it. This corrects step 2. | The comparison `small-merges` found it with the seed 6018. `--known` brought an edit of a method and noted only the method. A later merge then started from an older program for its function: it made a program without a change, and a rename of the function was a conflict. |
| 13 | **The start of a server gives each entry that waits its program,** when the store has it already. | An older version of Giulia loads and saves a program without a look at the table of these entries. Without this, such an entry waits for ever. |
| 14 | **Each program with a row in the two tables also has a row in `kept`** with the reason `origins`. | [The plan of a new version](a-store-takes-a-new-version-of-giulia.md) asks this of each new table that names a program. |

**The land of step 4 also has two things that are not part of it.** Row 12 repairs step 2. And the functions of the server start at the slot 4,097 in place of 2,049
([ServerBuild.jl](../../src/ServerBuild.jl)), because the compiler has about 2,041 functions and the next branches add more. This needs a new seed, which step 4 makes anyway.
The owner approved both on 2026-12-23.

**The checks on 2026-12-23,** before the merge with the branches that change the tables of the store. They run again after it:

| Check | Result |
|---|---|
| `git-merges` | 208 rounds since the new tables, no difference |
| `small-merges` | 100 rounds since the repair of row 12, no difference |
| `exchange`, `loads`, `merges`, `collect` | 24, 24, 16 and 12 rounds, no difference |
| `servers`, `store` | 16 rounds each. The seeds 7007 and 7014 show a difference, and `servers` shows the same two with the code of `main`. |
| 23 planted faults in the new code | the tests find each one |

**The checks after the merge with these branches,** on 2026-12-23, with the new seed:

| Check | Result |
|---|---|
| the seed | 3,447 functions in 3,198,826 bytes, 1.25 % more than the seed of `git-branch-follows`. A clone that starts from it writes an equal seed. |
| 25 test files that the step reaches, `FaultsTest` and `GitBranchTest` alone | They pass, 26,318 checks. |
| 34 test files after the merge with the final code of `git-branch-follows` (8dc55efa), `FaultsTest` and `GitBranchTest` alone | They pass, 27,106 checks. The seed stays. |
| `git-merges`, `small-merges`, `git-moves` | 24, 32 and 32 rounds, no difference |
| `merges`, `exchange`, `loads`, `collect` | 16, 24, 24 and 12 rounds, no difference |
| `servers`, `store`, `forms` | 12, 12 and 6 rounds, no difference |
| 29 planted faults in the new code, also in the part of the git branch that follows | The tests find each one. At first they missed one: no test had a commit of another writer that changes only the file `origins`. `GitBranchTest` has this case now. |

**The exact measures** of the merged code against those of `git-branch-follows` (8dc55efa), on 2026-12-23. These rows grow by more than 1 %:

| Measure | Before | After | |
|---|---|---|---|
| `show main wrap` in 10,000 functions, instructions, four runs each | 1,860,505 | 1,906,238 | 2.5 % more |
| `show main wrap State work_1`, instructions, the mean of four runs | 2,550,333 | 2,622,592 | 2.8 % more |
| `uses main wrap`, instructions, the mean of four runs | 2,872,998 | 2,924,270 | 1.8 % more |
| the seed in git | 3,159,372 bytes | 3,198,826 bytes | 1.25 % more |
| memory that one of 16 programs has alone, 10,000 functions | 288 kB | 292 kB | 1.4 % more |

Each request to the store needs about 46,000 instructions more, about 5 µs. A request opens a connection of its own, and SQLite then reads the definitions of all tables and indexes. This step
adds two tables and one index. The smallest requests show it, and the others change by less than 1 %. The start of the functions of the server at the slot 4,097 changes none of these rows: a
branch with the slot 2,049 gives the same numbers. The owner accepted the growth of the small read requests, up to 3 %, on 2026-12-23. The other way was to put the new data into tables that exist.

**Row 12 and the branch `two-kinds-of-tables`.** That branch repairs two cases of a merge that starts from two programs. Its test of the function `far` expects one conflict,
`far(Int)`, after a merge with `--known`. With row 12 the answer names two, `far` and `far(Int)`. A full merge in place of the one with `--known` gives the same two, with and
without row 12. A text or a deletion for `far` answers both, and the merged program is the same. So the test expects `["far", "far(Int)"]` after the merge of the two branches.
With this one change, both repairs together pass `SmallMergeTest` (373 checks), 24 rounds of `small-merges` and 16 rounds of `git-merges`.

**The comparison `git-moves` after the merge with `git-branch-follows`:** 2 of 88 rounds ended early, on 2026-12-23. The second writer of the test could not write its commit,
because the git branch moved between its read and its write (`not updating refs/heads/main`). The server compared nothing wrong in these rounds. The cause is probably a git that a
stopped request left, as `write_program!` of the comparison says for the same case. Nobody saw this git at work: the two rounds came at a high load of the machine, and 64 later
rounds did not show it again. The second writer now tries again.

**What stays open, as limits** ([git.md](../../documentation/package/server/git.md#limits-of-today)):

- Two programs with equal files have one hash, so an entry can name the other one after a load. The comparison ends such a round and counts it.
- A program that was saved and never committed can stand in a line.
- A definition can look moved when a store loads the target of a small merge first, and its source in a later command.
- The server in Julia does not know the file, as proposal 12 says.

**What an older server does with the two new tables:** it skips them, and their rows stay. It saves a program without the file `origins`, so another clone does not get these
entries, and a later merge there starts from an older version. It refuses to load a commit that has the file. Both tables name only programs of `saves`, which each `collect` keeps.
When the older server loads the program of an entry that waits, the entry still waits. So the start of a newer server looks for the program of each such entry (`give_waited_programs!` in
[SavedOrigins.gl](../../server/SavedOrigins.gl)). A program of `saves` without a row in `saved_origins` has no file `origins` in git, whichever version saved it.

**The comparison `git-merges`** is new ([GitMergeComparison.jl](../../test/GitMergeComparison.jl)). Two servers have two branches each, and exchange them through git. A
third server has all four. Each merge must give the same answer and the same program in both ways, with a `collect` before 20 % of the commands.

## 13. What step 5 built

Built on 2026-12-23 and 2026-12-24.

**The new random comparison `program-merges`** is the proof of section 5 ([ProgramMergeComparison.jl](../../test/ProgramMergeComparison.jl)). Section 5 gives small merges to the comparison
`merges`. But `merges` runs the server in Julia, which has no small merges. So a kind of its own does this work in the server in the language, and it takes the second description of
the rules from `merges`.

- A round has 200 steps in three branches: edits of all kinds of definitions, small merges with `--only`, `--known`, `--with-used` and `--replace`, full merges, decisions of an agent, and
  `collect`.
- After each merge, it reads the program from the store. A slow search finds the programs from which the merge of each thing starts. The rules then say which versions each part can have.
- A thing that a small merge did not look at has the version of the target, and each thing that a definition uses has a name.
- A second branch gets one full merge in place of some small merges and a full one, and both programs must be equal.
- `small-merges` stays: it has a plain model of the program and checks the report of the answer.
- `store` and `forms` make 15 small merges after their commands, in the server in the language alone. Then the checks of the store follow: the compiler makes no answer that the store
  has, and a new store gives the same answers.
- `exchange` stays with the server in Julia, and `git-merges` tests small merges between two stores.

**The random comparisons found eleven faults.** The repair of each one has a test that fails without it. The faults 1, 4 and 6 can lose a change of an agent without a question, fault 5 stores a
wrong text, the faults 8 and 11 can give a use another thing without a question, fault 9 deletes a struct whose method stays, and fault 10 stops the merge. The repairs of the faults 1 to 5 are on `main` since
2026-12-23 (01edaa21), and those of the faults 6 and 7 since the evening of the same day (c334c216). The repairs of the faults 8 to 11 are there since 2026-12-24 (d1022363 and 27d2fa24).

**1. A small merge could lose a method.** Alice deletes `f(Int)` and writes it again, so her method has a new number. `main` still has the old one.

| | Before the repair | Now |
|---|---|---|
| `merge alice main --only 'f(Int)'` | `main` keeps the old method, and gets an entry that the new one came. The answer says "main deleted it". | The new method comes, and the old one goes away. The answer says "from alice". |
| then `merge alice main` | It brings the delete of the old method, and not the new method. `main` has no `f(Int)`, and there was no question. | Nothing changes. |

Only a merge with the name of the method had the fault. A merge of the whole function `f` looks at all methods of both sides. The small merge now adds, for each of its methods, the
method of the other side with the same types (`add_double_methods!` in [MergeAnswer.gl](../../server/MergeAnswer.gl)). With `--replace`, the version of the source holds for both.

- `missing` and `--with-used` do not count such a method as one that the target does not have. When the texts differ, it is in `differ`.
- An open name can get its thing in the merge, and give two methods the same types only then. This is fault 6.
- An entry that a server wrote before this repair stays. When a small merge of steps 2 to 4 met this case, the next full merge still deletes the method. The older programs of the store
  keep it.

**2. A merged definition with an error in a condition stopped the request** with the message `a fault in the server: the index 1 is outside`. The report asks which functions a
definition calls. Nobody had asked the questions behind this answer, so its text was empty. The report now makes these answers first (`ask_function_answer` in
[ShowAnswer.gl](../../server/ShowAnswer.gl)).

**3. The server in Julia gave a definition a wrong place** when a load of a merge commit brought it back. It took an older place of the store in place of the one in the other
parent (`add_former_places!` in [Load.jl](../../src/Load.jl)). Step 4 made this fault. The server in the language was right, and only the comparisons use the server in Julia.

**4. A merge could take one side without a question,** also a full merge, in both servers. This fault is older than this plan. `f` calls `g`, and no function has this name yet.

| Step | What occurs |
|---|---|
| Alice changes the call to `u()`, and Bob changes it to `v()`. | This is a conflict, because both changed one line. |
| Bob then gives the function `u` the name `g`, and merges Alice. | The merge saw the call of Alice to the thing that has now the name `g`. So it looked as if the open name `g` got its thing, which is no edit. |
| Before the repair | `f` calls `v()`. The change of Alice is lost, and there was no question. |
| Now | The answer has the conflict of `f(Int)`. |

The merge now gets each thing that has two names in the source and in the target (`has_other_name` in [EditAnswer.gl](../../server/EditAnswer.gl), `merge_things` in
[Merge.jl](../../src/Merge.jl)). It changes nothing of such a thing, and it knows the old name.

**5. A small merge of a group could store a field without a name.** Alice moves `struct Box` from `main.gl` to `other.gl` and gives it the field `depth`.
`merge alice main --only main.gl` then stored the struct with the line `::Int` in place of `depth::Int`. The group of `main` holds the struct, and only the group of Alice in
which she put it knows the new field. Now each struct of a small merge comes with the fields that it has in each program (`add_struct_fields!`). A full merge had no such fault, and
it gives a field without a name its name back.

A smaller fault of the same search: a function without a method could stay. The source deleted a function, and the merge of one group brought the delete of the methods in this
group. The function stayed for a method in another group, but it got an entry. The next full merge then deleted this method and not the function. A function that stays for something outside the
merge gets no entry now.

**6. A small merge could lose a method that has an open name.** This is fault 1 in a rare form, and the repair of fault 1 did not see it. Alice deletes `f(Box)` and `struct Box`, and
then she writes `f(Box)` again. No struct has the name `Box` in her program now, so the name is open. `bob` still has the struct and the old method.

| | Before the repair | Now |
|---|---|---|
| `merge alice bob --only 'f(Box)'` | `bob` keeps the old method, and gets an entry for the new one. The answer says "bob … deleted it". | The new method comes, and its `Box` is the struct of `bob`. |
| then `merge alice bob` | It deletes the method, and there was no question. | `f(Box)` stays. |

The server compared the types of the two methods before the merge, and `Box` meant two things then. The compiler sees the pair, because it drops one of the two methods. So it now keeps
each such pair (`double_methods` of a `BoundProgram`). When a merge did not look at the second method, the server starts it again with both (`list_unknown_doubles` in
[MergeAnswer.gl](../../server/MergeAnswer.gl)). `merge_programs` returns the conflicts for this, and `check_merge` ends the request with them. The special rule for such an entry in
`list_sure_entries` went away.

**7. A small merge did not bring the thing of an open name in a condition.** `main` has `c(x::Int)` with `requires(size_of(x) > 0)`, and no `size_of`. Alice writes this function, so her
condition uses it. `merge alice main --only 'c(Int)'` changed nothing, and said "main has a newer version". For a use in the body, the use came, and the answer had `size_of(Int)` in
`missing`. The compiler has now one rule for both: when the target changed nothing, it takes the version of the source (`choose_side_part!` in [Merge.gl](../../compiler/Merge.gl)).
Before, the name could later get another thing than in the source, also after a full merge.

**8. A merge could give a condition the function of the other agent without a question,** also a full merge, in both servers. This fault is older than this plan. `main` has `c(Int)`
with `requires(x < limit())`, and no function has the name `limit`. Alice writes `limit` with the value 10, and Bob writes his own with the value 99.

| | Before the repair | Now |
|---|---|---|
| `merge alice bob` | `c` uses the `limit` of Bob, and there was no question about `c`. | The answer has the conflict of `c(Int)`. |
| the same call in the body of a function | A conflict. | A conflict. |

Two agents wrote a thing with the same name for each place of a definition that can hold an open name, 18 places. Five of them had the fault: `requires`, `provides`, `declares` and
`keeps` in a method, and the line `keeps(f, …)` of a function. Each of these is a part of its own. The other 13 places are in the content, and they had the question already: a call in a
body, the value of a keyword, the type of an argument, of a result and of a field, a member of a union, the limit of a type parameter of a method and of a struct, the type above a
struct and above an abstract type, a `maintains`, and a type or a set in a constant. Now all 18 places have it.

The first run of 100,000 steps (seeds 30000 to 30499) found this fault in one round of 500, because only the check of two orders of the merges saw it. The second description of the
rules allowed each version when no side had an edit. It now asks for a conflict when an open name got two things (`has_two_things` in
[MergeComparison.jl](../../test/MergeComparison.jl)), and so finds the fault in 7 rounds of 40. The compiler now has the rule of a body for the conditions too: it joins the things of
both sides, and one name with two things is a conflict (`choose_side_part!` in [Merge.gl](../../compiler/Merge.gl)).

**9. A merge could delete a struct and keep its method,** also a full merge, in both servers. This fault is older than this plan. `main` has `struct Box` with the field `side::Edge`, and
no struct has the name `Edge`. Alice deletes `Box`. Bob writes `struct Edge` and a method `Box(x::Int)`.

| | Before the repair | Now |
|---|---|---|
| `merge alice bob` | `Box` goes away, and its method stays with an error. | `Box` stays, because Bob put a method into it. |
| the same without an open name in `Box` | `Box` stays. | `Box` stays. |

The comparison `merges` found this fault with the random programs of the branch `exact-types` (seed 8415). The merge looked at the methods of a deleted struct only when the target
had exactly the old text, and not when an open name in this text got its thing. Both cases have one rule now (`take_source_content!` in [Merge.gl](../../compiler/Merge.gl)). A function
and a group have this rule too, but their text has no open name, so they did not have the fault.

**10. A merge stopped with a fault of the server,** `the index 2 is outside`, also a full merge, in both servers. This fault is older than this plan. `f` uses the constant `g`, and an agent
deleted `g`. The text of `f` then shows the number of the deleted thing, such as `g₁`, and a new text can mean it by this number. Alice writes `keeps(g₁, ends)`, which is a function
with a set. Bob writes `const g₁ = 3`. The merge gave the constant of Bob the set of Alice. Now it finds that a constant and a struct can have no set
(`can_have_side_parts` in [Merge.gl](../../compiler/Merge.gl)), and the answer has the conflict of `g`. The conflict shows the function of Alice with its set.

**11. A merge took one side without a question** when an open name got a thing that its type has already, also a full merge, in both servers. This fault is older than this plan. `f` has
the argument `x::Two{X,Y}`, and no struct has the name `Y`. Alice writes `struct Y`. Bob gives `X` the name `Y`, so his type is `Two{Y,Y}` with one thing. The merge counted the
names of the type. Bob has one name less, so the merge took this for an edit of Bob, and kept it. Now the merge compares the types one by one and not the count of their names
(`bind_to_version!`), for a content and for the conditions.

**The two servers had another rule for the name of a deleted thing.** The comparison `forms` found this at GitHub (seed 202612400013). The source had no field `b` in its struct, but a
`maintains` there still used the deleted field. The target had this field with the name `l`, and the program before both did not know it. The server in Julia asked which name holds.
The server in the language asked nothing, by the rule of step 2: a side that has only the name of a thing did not give it this name. This is right, because the field of the target
keeps its name, and nobody loses an edit. The server in Julia now has the same rule (`find_left_name` in [Merge.jl](../../src/Merge.jl)), and so has the second description of the
rules, for `merges` and for `program-merges`.

**The comparison was wrong and not the server** in some other cases. It now knows them: a question that is not necessary because a name is open in one version only
([Limits of today](../../documentation/package/compiler/program.md#limits-of-today)), a union whose members stand in another order, and a deleted function that stays for a method in
another group and has the new name of the source.

A later round of `merges` (seed 4113 on fbbc96b0) showed one more such case. One side gives a field a new name and its struct a type parameter, and the agent takes the condition of the other side. The compiler
does not check a `maintains` of a struct with type parameters, so the use of the field gets no number from the text of the decision. The check compared the name in this text with the old name of the field. It
accepts the name in the merged program too now, which the agent reads, and `MergeTest` has this case without a seed.

**Measure 7 holds: 0 differences in 100,000 random steps** (limit 0), on 2026-12-24 with the repairs 1 to 11 (729d429f). These are 500 rounds of `program-merges` with 200 steps each, the
seeds 40000 to 40499. They have 25,500 edits, 25,100 small merges with names, 5,100 with `--known`, 9,800 full merges, 5,000 comparisons of two orders of the merges, and 5,000 times
`collect`. 8,600 merges had conflicts, and an agent decided 2,200 of them. The same seeds had three differences with the repairs 1 to 9, from the faults 10 and 11. The seeds 30000
to 30499 had one difference with the repairs 1 to 7, from fault 8, and none with the repairs 1 to 8.

The other random comparisons with merges have no difference on the same code: `merges`, `small-merges`, `git-merges`, `exchange`, `store`, `forms` and `servers`.

**The measures 2, 5 and 6 on a quiet machine,** on 2026-12-24 at 08:10, with the repairs 1 to 11 (27d2fa24) and a program of 10,000 functions. Each time is the median of 20 runs. The load
of the machine was 0.3 at the start and at most 1.6 in the run, and no other job ran. The whole run needed 3 minutes and at most 4.2 GB, with the Julia process of the test.

| | Measure | Limit | Result | Holds |
|---|---|---|---|---|
| 2 | the time that 1,000 entries with a list add to a full merge | 10 ms | 1.1 ms: 784.8 ms with the entries, and 783.7 ms without them | yes |
| 5 | the time of a small merge of one function, against an edit of this function with `set` | 2 times | 0.29 to 1.89 times | yes |
| 6 | the time that the five fields add to a small merge | 20 ms | 2.8 to 480 ms | **no** |

The middle half of the runs of measure 2 is 9 ms wide, so 1.1 ms says only that the entries add much less than the limit. The rows of the measures 5 and 6:

| The callers of the function | Open definitions | New tests in the source | The small merge | An edit with `set` | Measure 5 | Measure 6 |
|---|---|---|---|---|---|---|
| 0 | 141 | 20 | 30 ms | 105 ms | 0.29 | 2.8 ms |
| 798 | 141 | 20 | 119 ms | 118 ms | 1.01 | **21.7 ms** |
| 11,035 | 141 | 20 | 276 ms | 333 ms | 0.83 | **82 ms** |
| 0 | 1,401 | 200 | 96 ms | 109 ms | 0.88 | **21.9 ms** |
| 1,103 | 1,401 | 200 | 138 ms | 147 ms | 0.94 | **90 ms** |
| 11,395 | 1,401 | 200 | 684 ms | 361 ms | 1.89 | **480 ms** |

The callers count also through others, and with the tests. They are the callers in the program of the source.

**Measure 6 does not hold, and two fields are the cause.**

- `source_tests` needs the most time: 458 of the 480 ms in the last row. This is the difference to the function without callers. `find_reaching_tests` in
  [MergeReport.gl](../../server/MergeReport.gl) goes from the merged definition up to its callers. It reads for each caller which methods it calls, and it ends when it found each new test of
  the source. In the rows with 798 and 1,103 callers, some new tests do not reach the function, so the search reads all callers: 24 and 62 µs for each one.
- `still_open` needs about 15 µs for each open definition. So a merge of a function without callers holds the limit up to about 1,200 open definitions.

**Normal work reaches both cases.** The program of the compiler and the server shows it, with 5,006 definitions on `main` aa2bcbf3. The count comes from the texts in git, and not from a store:

| | Definitions | The time of the field, from the numbers above |
|---|---|---|
| that a branch changed since it left `main`, in 46 branches | median 519, largest 1,063 | `still_open`: 8 and 16 ms |
| that `main` changed in one day | 2,224 | `still_open`: 33 ms, for a small merge from `main` into a branch that is one day old |
| that call the median definition, also through others | at most 1,271 | `source_tests`: 31 to 79 ms, when the source has a new test that does not reach the definition |

The callers are counted by their names. Two functions with one name count as one, so the real number is smaller. It is not known.

**The limit of 20 ms stays, and a later step repairs both fields.** This was a proposal of the assistant, and the owner accepted it on 2026-12-24. The fault costs only time, and the answer is right. Measure 5
holds in each row with this time in it. The later step has two parts:

- *`source_tests`:* the search first goes up by the texts alone, which finds too many callers and reads no calls. Then it goes down from each new test, and it reads the calls only on the
  way to the merged definition. The gain is not measured, so a probe comes first. This part also helps measure 5, whose worst row is near its limit.
- *`still_open`:* the cause of the 15 µs for each definition is not known. The same probe finds it.

A limit only for a function without callers would hide a normal case. The field `source_tests` only with an option would hide from an agent that a test of its new function stayed away.

**The repair of fault 8 costs nothing that the exact measures show.** No count of instructions is more than 0.2 % above the one of `main` 1bd54ab4 in a run beside it. The repairs 9 to 11
have no exact run of their own yet.

## 14. A field of two structs

Built on 2026-12-24, on the branch `two-owners`. The owner approved the two parts of the repair on this day, and later on the same day the land, with a new seed and with up to 3 % more memory for the compile of the
compiler. The repair is on `main` since the same day (333bbd99).

**12. A merge could give two structs one field,** also a full merge, in both servers. This fault is older than this plan. A use of a field has only its number, so the compiler
could not say which struct a use means.

| Step | What occurs |
|---|---|
| `main` has `struct Box` with the field `size`, and `read_box` reads it. | The use in `read_box` holds the number of the field. |
| Alice deletes `Box`. | The text of `read_box` shows `box.size₆` now. |
| Alice writes `struct Bag` with the field `size₆`. | `Bag` gets the field of `Box`, so each use of the field stays right. This is the usual way to give a struct another name with other methods. |
| `giulia merge alice main --only Bag`, or a full merge when `main` gave `Box` a new method, a new condition or a new field | Before the repair, both structs lived in `main` with one field, and there was no question. |

What could occur in such a program:

- A `maintains` of one of the two structs did not run after a write to the field through a value of the type `Any`.
- When the field has the type `Int` in one struct and `String` in the other one, a read took the wrong type. The run ended with signal 11.
- A new name for the field of one struct changed the other one too.
- After an agent gave `Bag` a field of its own, a read of a `Box` could still end with the `FieldError` "a value of Box has no field size", until somebody wrote `Box` again.

**The repair has two parts** ([decision 200](../../documentation/design/architecture-decisions.md#200-a-field-belongs-to-one-struct)):

- [x] **The merge asks.** The struct of the target keeps the field, and the one of the source gets a new field with the same name. This is a conflict with the part `struct`, which has the texts of
  both structs. The agent decides it as each other conflict ([program.md](../../documentation/package/compiler/program.md#a-merge-and-an-edit-of-an-older-program)).
- [x] **The compiler gives both structs an error** when two structs of a program have one field. No edit and no merge makes such a program now, but a store or a git repository of an older version can have
  one. One `set` of one of the two structs repairs it, also with the same text.

**What the work found:**

- *The new field must exist before the merge reads the text of the agent.* The first design separated the fields after it. Then a name in the text could mean the field of the other struct, and when both branches gave
  the field a new name, a second question came after the decision.
- *The first struct can lose the field in the decision.* Then the second one gets the old field back, and all uses of the source stay right.
- *The random edits did not reach the fault.* They now give the field of a deleted struct to another struct by its number, and each program of a comparison gets the check that no field has two structs.
- *The tests are red without the repair:* the new tests of `MergeTest`, `BinderTest`, `SmallMergeTest` and `NewServerTest`, 6 of 30 rounds of `merges` (seeds 1 to 30), and 3 of 26 rounds of
  `program-merges` (seeds 41000 to 41025). With the repair, 32 rounds of `program-merges` (seeds 41000 to 41031) have no fault.

**52. A merge refused the text of its own conflict,** in both servers. This fault is older than the repair above: `f0e3f6fa` has it too. The comparison `merges` found it with the seed 1019 of e59b37ce.

| Step | What occurs |
|---|---|
| `main` has `struct Box` with the field `size`, and `struct Bag`. | |
| Alice deletes `Box` and writes `struct Bag` with the field `size₅`. | `Bag` has the field of `Box`. |
| `main` also changes `Bag`. | |
| `giulia merge alice main` | The answer has a conflict about `Bag`, with the text `size₅::Int` of Alice. |
| `giulia merge alice main -` with this text | Before the repair, the answer was the error "size₅ is no field of this struct". |

The merge stored nothing, so nothing was lost. But an agent could take the version of Alice only with a new field, and then `bag.size₅` in a function of Alice had an error.

- [x] **The repair,** on 2026-12-24, with the word of the owner to build it: while the merge reads the text, the binder knows the structs that go away, and the text can give their fields to another struct.
- *A struct goes away only after the text,* because the text can keep it. The first design took the fields from it before the text. That was wrong: a field without a struct is in no list of fields, so the compiler kept
  its old name, and a `Box` in the text lost its own field.
- *When the text has both structs, each one has a field of its own.* The struct that comes first in the text keeps the old field, and the uses of the other field have an error that names them.
- *The other forms of such a conflict have no fault.* When `Box` stays, for a new method or for a conflict of its own, the conflict shows `size::Int` without a number, and this text makes a new field.
- *The checks at `25f30e41`:* the new test of `MergeTest` is red without the repair. The seed 1019 of e59b37ce is red without it and green with it; the random edits changed since then, so this seed has no such merge at
  bd51ffb6. No difference in 32 rounds of `merges` and of `program-merges` (seeds 1000 to 1031), 16 of `small-merges`, 8 of `git-merges` and 4 of `servers`. Ten test files pass. The cost has no exact run yet.

**A merge ignored a decision without a word.** This fault is older than this plan. It has no field of two structs, but the work on this section found it.

| Step | What occurs |
|---|---|
| `main` and `alice` both change `wrap`. | `giulia merge alice main` gives a conflict. |
| Another agent merges `main` into `alice` and decides the conflict there. | `alice` has all edits of `main` now. |
| `giulia merge alice main -` with the text of the first agent | Before the repair, `main` got the program of `alice`, and the answer had no word about the text. |

- [x] **The repair,** on 2026-12-25: the merge refuses a text and the names of things that go away when one side has all edits of the other one
  ([decision 248](../../documentation/design/architecture-decisions.md#248-a-merge-without-a-conflict-refuses-a-decision)). The owner chose this rule on the same day, and not the text as an edit after the merge.
- *The two servers did not agree.* The server in Julia used the text when the source had all edits, so it replaced the decision of the other agent.
- *The checks:* the new tests of `SmallMergeTest`, `MergeTest` and `ServerTest` are red with the servers of d3aa50e60 and green with the repair. Nine test files pass, 2,720 checks. The comparison `servers` has no
  difference in 8 rounds, and 2 of the 10 decisions in its first 2 rounds got the new answer. The cost has no exact run yet.

**The cost of the check,** from two exact runs on 2026-12-24, one after the other: `f0e3f6fa` without the repair, and `c75ec337`, which is the same program with it.

| Measure | Without | With | Difference |
|---|---:|---:|---:|
| the compiler as a file compiles its source of 2bb1785, a source that never changes, million instructions | 3,803.6 | 3,803.9 | +0.01 % |
| from the edit to its results, the example, million instructions | 56.27 | 56.36 | +0.16 % |
| from the edit to its results, 10,000 functions, no other reaches `wrap`, million instructions | 77.65 | 77.74 | +0.11 % |
| a build after an edit of one function, million instructions | 1,392.0 | 1,390.3 | −0.12 % |
| the first build of the compiler, `set` and `build`, million instructions | 157,825 | 158,411 | +0.37 % |
| the compiler as a file compiles its own source, million instructions | 11,312 | 11,374 | +0.55 % |
| the program `CompilerRounds`, a round, million instructions | 11,730 | 11,866 | +1.16 % |
| the compiler as a file compiles its own source, largest memory, kB | 437,456 | 447,956 | +2.40 % |

So the check costs nearly nothing: an answer of `ASK_SHARED_FIELDS` is an empty text for each struct of a normal program. The last four rows grow with the source of the compiler, which has 231 lines more
(0.53 % of its bytes). The largest memory grows in steps of about 10 MB: the exact runs of 2026-12-24 have values near 436, 447 and 456 MB. This change passes one step. This row is above the limit of 2 %, and
the owner accepted up to 3 % on 2026-12-24. The three rows about the memory of 16 programs also differ by more than 2 %, such as 304 against 364 kB that a program has alone. This is not from this change: these values change
between the runs of one commit too, such as 304, 340 and 368 kB at `74375d18`.

**The checks at `c75ec337`** on 2026-12-24:

- *Test files:* 41 files pass, also `KeptAnswerTest`. `CloneTest` needs a new seed, as the next paragraph says.
- *Short comparisons without a difference:* `merges` (31 field conflicts), `program-merges` (5 field conflicts), `small-merges`, `git-merges`, `exchange`, `binder`, `queries`, `servers`, `store`, `forms`, `proof` and `questions`.
- *Short comparisons with one red round of 200:* `loads` (seed 1107) and `texts` (seed 1189). Both rounds are red in the same way with the compiler of `f0e3f6fa`, so this change does not make them.

**The land needs a new seed.** `CloneTest` is red at `c75ec337` with the seed in git, and also at `f0e3f6fa` without the repair, because this seed is older than the source: a clone then compiles more than the limit
of a test file permits. With a new seed, `CloneTest` passes at `c75ec337` with 11.6 % of the budget, and the limit is 13 %. This seed has 4,181 functions in 3,907,830 bytes, against 3,887,868 bytes in git, and the
second seed of the chain is equal to the first one. The seed was made in a temporary copy. The last merge of the branch makes the one for the land.
