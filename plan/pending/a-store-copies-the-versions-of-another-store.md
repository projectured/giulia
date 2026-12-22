# A store copies the versions of another store

> **Status (2026-12-20):** approved by the owner on 2026-12-20, with its proposals 1 to 15 (section 2). No step started. It is the plan of
> stage 7 of [the roadmap](the-roadmap.md), which the owner approved on the same day as a roadmap of two stores. Step 1 is a probe and needs
> no other plan. Steps 2 to 6 change the form of the store, so they start after step 6 of
> [the plan of the compiler](the-compiler-compiles-itself.md), as section 7 of the roadmap says.

## 1. The goal

One person has two computers, and a store on each one. Today the two stores exchange their work only through git
([git.md](../../documentation/package/server/git.md)). A program gets a new number in each store, so no store can say which versions the other
one has, and no store can check what it gets.

This plan answers one question:

**Can a store get the versions of another store, so that each version has the same name and the same data in both stores, the copy changes
nothing that the store had, and each store then merges in its own way?**

| What stage 7 of the roadmap asks for | What this plan gives | Step |
|---|---|---|
| a probe of the name of a version, and of two stores that both merge the same two versions | the function of the name, a model of two stores with `collect`, and a count of each conflict that no person made | 1 |
| a small number that no merge changes | A store has an identifier, and a thing has the store that made it as a part. | 2 |
| a name of a version that is equal in each store | Each row of `programs` gets its name when the store writes it. | 3 |
| a copy that only adds, and the branch of another store as a record | the commands `giulia copy` and `giulia give`, and the name `alice:main` in each command that reads a branch | 4 |
| a merge that finds its common versions after a `collect` in both stores | A version that two stores have stays in both. | 5 |
| the proof with two stores in two containers | the random comparison `copies`, and the measures | 6 |

## 2. What is decided

The roadmap has the decisions of the owner. These bind this plan:

| | Decision of the roadmap | Source |
|---|---|---|
| 15 | A branch is the thing, a row of `programs` is its version, and each branch has one store that moves it. | the owner, 2026-12-20: "yes, this is it" |
| 18 | A version has a name that is equal in each store. The name comes from the data of the store. | approved with the roadmap |
| 19 | A copy only adds. It moves no branch of the store that gets it, and it never merges. | approved with the roadmap |
| 22 | A program has no long number. | approved with the roadmap |
| 25 | One store reaches another one through the command `giulia` of that store. For another computer, `ssh` starts this command. | approved with the roadmap |
| 26 | A store has an identifier, and the small number of a thing has two parts: the identifier of the store that made the thing, and a count. | the owner, 2026-12-20: "yes, add it and push" |

All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-20.

| | Proposal | Rejected |
|---|---|---|
| 1 | **Each version gets its name when the store writes its row.** The name is the hash of three parts: the number of the form of the name, the hash of the state of the version, and the names of the versions that it was made from, in the order of their bytes. | A name only for a version that leaves the store. Its name needs the names of the versions that it was made from, and `collect` deleted some of them by then. |
| 2 | **The state of a version is a sum.** Each part of each thing gives one term: a hash of the long number of the thing, the number of the part and the value. An edit takes the old term away and adds the new one. So the cost of a name follows the edit, and a store that gets a version checks it with the cost of what came. | A tree of hashes, with one hash for each group. Its cost follows the size of the group, and the store that gets a version must hash each changed group again. Also rejected: one hash of the whole program for each edit. |
| 3 | **The sum is wide enough that no person can make two programs with one name.** The probe measures two forms: a sum of 32 bytes, and the published function LtHash, which is a sum of 1,024 numbers of 16 bits. My proposal is LtHash if it holds the limits of section 5. | Only the sum of 32 bytes. A person can make two sets with one such sum with moderate work. The function of a name can not change later, and a later exchange with the public needs this protection. |
| 4 | **The parent of a version is not in its name.** The parent is the program that the store counts the changes from, and `collect` gives a version another parent. The name has the origins as a set. | The origins in the order of the row. Then `merge(A1, B1)` and `merge(B1, A1)` with one result have two names. |
| 5 | **The key of a place is in the name,** because it is in the version of the part `place` of a thing. A copy brings it as it is. | A name from the order of the things only. Then two stores have one name for two sets of keys, and the next move of a thing gives two different versions of its place. |
| 6 | **The identifier of a store is a number below 10¹² that the store draws from chance** when it is made. | A number that the store of the first copy gives. Two stores that are not connected then give one number to two new stores. Also rejected: a longer number. Two stores with one identifier are no fault: the rule of today then holds for them (section 3.3). |
| 7 | **A thing has a new part: the store that made it.** The store writes it one time, with the thing. A thing from a file of git that names no store does not have this part. The count stays the part that it is today. | One part with both numbers. The value of a part is one number of SQLite, and the two numbers do not fit together. |
| 8 | **The text shows the identifier only where it must** (proposal 26 of the roadmap), and then only its first digits, below the line and between two marks: `wrap₄₁₃₍₈₀₂₎`. The reader accepts each count of first digits that fits one thing. | Letters, because a name is not allowed to look like a name with a number ([decision 44](../../documentation/design/architecture-decisions.md#44-a-name-has-its-number-only-where-the-name-is-not-enough)), and only the digits have a complete set of signs below the line. |
| 9 | **A branch of another store has the name `<store>:<branch>`,** such as `alice:main`. The person gives the name of the store with the first copy. | `alice/main`. The plan of [the macros](the-macros-are-a-program-of-their-own.md) uses `agent-a/macro` for the macro program of a branch, so `alice:agent-a/macro` must be possible. |
| 10 | **A copy is one request and one answer.** The request names the versions that the branches and the records of the store have. The answer is a stream with the number of its form. | A talk in more rounds, as git has it. It is more exact with three stores, and one round is exact with two. |
| 11 | **The stream has no version that only one store needs.** It has the version of each branch, and each version from which a merge can start. The changes of the versions between them are joined, as `collect` joins them ([store.md](../../documentation/package/server/store.md#what-collect-deletes)). | Each edit as a version of its own. One copy then brings thousands of versions that no merge needs, and all of them must stay (proposal 12). |
| 12 | **A version that two stores have stays in both,** as the program of a commit of git stays today. Each store records which versions another store has, and `collect` keeps them. | Only a rule that `collect` keeps the version of each record. Section 3.4 shows a merge that then starts from a wrong version, and gives a conflict that no person made. |
| 13 | **A store gives all its branches** in this plan. The branches that a person shares are a part of stage 8. | A list of shared branches now. One person with two computers shares all of them. |
| 14 | **A store that finds its own identifier in the answer of another store draws a new one.** The things that it made keep their numbers. | A refusal with a command for the person. The new identifier changes no version, so it needs no decision of a person. |
| 15 | **The variable `GIULIA_REMOTE_SHELL` names the program that stands for `ssh`.** The tests use it to reach a store in another container. | Tests with a real `ssh` server in each container. |

## 3. The design

### 3.1 The things and their new fields

The design starts from the store. The text of a command comes last (section 3.6).

| Thing | New field | Where it is in the store |
|---|---|---|
| the store | its identifier | a new table with one row |
| a thing | the store that made it | a new part of a thing in `changes`; its version is the identifier |
| a version | its name, the hash of its state, and the hash of the names that its name was made from | three new columns of `programs` |
| a line of versions | the sum of its newest version | a new table |
| another store | the name that the person gives, the address, and its identifier | a new table `stores` |
| a branch of another store | the store, the name of the branch, and the version that the last copy found | a new table |
| a version that another store has | the store and the version | a new table `known` |

**New mechanisms** that this plan adds:

1. A hash of the state of a program that follows each edit.
2. A part of a thing that never gets a second version.
3. A request that writes versions which no branch of the store has.
4. The server runs the command `giulia` of another store, as it runs `git` today
   ([LoadAnswer.gl](../../server/LoadAnswer.gl)).
5. A stream of bytes with a form of its own between two stores.
6. `collect` keeps versions for a reason outside of its own store.

The store gets a new form. A store has no way from one form to the next one, so each store starts in a new folder and loads its programs from
git ([store.md](../../documentation/package/server/store.md#limits-of-today)). So no old row needs a name or an identifier.

### 3.2 The name of a version

```
term(thing, part, value)  =  SHA-256(the long number of the thing, the number of the part, the value)
sum(version)              =  the sum of the terms of each part of each thing of the version
name(version)             =  SHA-256(the form of the name, SHA-256(sum), the names of its origins in the order of their bytes)

an edit of one part:         sum(new) = sum(old) - term(old value) + term(new value)
```

- **The value of a part** is its text, or its number for the count and for the store of a thing. The text of a place is the long number of the
  group and the key. No number of the store is in a term: not the number of a text, of a slot or of a program.
- **An origin can count for some definitions only,** after [a small merge](a-merge-brings-single-definitions.md#36-git-and-other-stores). Such an
  origin is in the name with the long numbers of these definitions, and it goes with a copy. A version without one has the name above.
- **Each way that writes a row of `programs` gives it a name:** an edit, a merge, a load of a commit, the merge of the tools, and a copy.
- **The origins of a name never change.** `collect` deletes versions and gives the rows that stay the nearest versions that stay as their
  origins ([Collect.gl](../../server/Collect.gl)). So a row keeps the hash of the names that its name was made from. The table `origins` stays
  what it is today: the way to the versions that the store has.
- **The store keeps the sum only for the newest version of each line,** and the hash of the sum for each version. It makes the sum of another
  version from the nearest sum and the changes between the two versions.
- **Two stores that make the same version have one name for it.** This holds for two merges with the same result, and for two loads of one
  commit when both loads give the same keys. The probe measures the second case.
- **An answer shows the name** beside the number of the program, as 64 digits of base 16.

### 3.3 The identifier of a store, and the small numbers

A new store draws its identifier (proposal 6). A new thing gets two parts: the store, and the count. The count goes on as today: it is the
largest count in any program of the store, plus 1 ([StoreWrite.gl](../../server/StoreWrite.gl)). So a store counts on from the things that it
got from another store.

| Case | What the merge does |
|---|---|
| two things with one name, from two stores | nothing. Both keep their numbers. |
| two things with one name and one count, from two stores | nothing. The text shows the first digits of the store for both (proposal 8). |
| two things with one count and one store, or both with no store | the rule of today: the thing of the source gets a new count ([Merge.gl](../../compiler/Merge.gl)). |

- **The third case stays** for two stores with one identifier, such as a copy of the folder of a store, and for the things from git that name
  no store.
- **The file `numbers` names the store of each thing that has one.** So a load from git gives the thing the same two numbers, and two stores
  write the same files for one version ([git.md](../../documentation/package/server/git.md)).
- **A change of the count compiles nothing,** as today.

### 3.4 What a store keeps

`collect` keeps the version of each branch, and each version from which a merge of two of them can start. It does not know the versions that
another store builds on. With only the records of the roadmap, this case goes wrong:

```
alice   h1 → h2 → x          bob copied h1, and merged it into his branch: MB
alice   collect              h1 is no branch, no record, and no start of a merge of two of them, so it goes away
alice   copy from bob        MB was made from h1. The stream brings h1 back, but nothing says now that h2 was made from h1.
alice   merge bob:main main  starts from the version before h1, and not from h1

a part of one thing:         before h1: v0     h1: v1     h2 and x: v2     MB: v1
from h1:                     only alice changed it, so the merge gives v2
from the version before:     both changed it, in two ways: a conflict that no person made
```

The rule of proposal 12 removes the cause. Each version that goes from one store to another one gets a row in `known`, in both stores, and
`collect` takes each such version as it takes the version of a branch. So alice keeps h1, and her store still says that h2 was made from it.

- **The store that gives writes its rows when it gives.** A copy that then fails leaves a row too many, and `collect` then keeps one version
  too many. The store that gives never reads these rows to decide what it sends. It reads only the request (section 3.5).
- **The cost** is one version for each branch that moved, for each copy. The store keeps one program for each commit of git in the same way.
- **The limit that stays:** two stores make the same version with no copy between them, and one of them deletes it. The next merge then starts
  from an older version. It can give one conflict more, and never a wrong program.

### 3.5 The copy

```
bob     giulia copy alice alice-laptop:work/store      # the first copy names the address

        the server of bob runs:   ssh alice-laptop work/store/giulia give
        the request:              the identifier of bob, and the names of the versions of his branches and of his records
        the answer:               the identifier of alice, her branches, and each version that bob needs, after its origins

        the server of bob makes each name again, and writes all in one transaction, or nothing

bob     giulia test alice:main
bob     giulia merge alice:main main
```

**What the store that gives does.** It goes back from the version of each of its branches, through the origins, to the versions that the
request names. It sends the version of each branch, and each version from which a merge of two of these versions can start (proposal 11).
The functions of `collect` find these versions and join the changes between them ([Collect.gl](../../server/Collect.gl)). With an empty
request, the stream has the whole program of each branch.

**What a version is in the stream:** its name, the hash of its state, the names that its name was made from, its origins in the stream, and
its changes against the first of these origins. A change is the long number of a thing, a part, and the value. Each text is in the stream one
time.

**What the store that gets the stream does.**

1. It reads the number of the form, and refuses a form that it does not know.
2. For each version that it does not have, it takes the sum of the first origin, applies the changes, and makes the name. A name that differs
   refuses the whole copy.
3. It writes the texts, the versions with numbers of its own, their origins and their changes, the record of each branch, and the rows of
   `known`. It writes what an edit of the same parts writes about a content. It writes no check, no machine code and no result of a test.
4. It writes no row of a version that it had, and it moves no branch.

The compiler answers for a copied version at its first use, as it does for a store with a new compiler.

### 3.6 The commands

| Command | What it does |
|---|---|
| `giulia copy <store> [<address>]` | brings the versions of another store. An address is a folder, or `<host>:<folder>`. The first copy needs it, and the store keeps it. |
| `giulia give` | answers the request of another store. A person does not use it. |
| `giulia stores` | lists the other stores: the name, the address, the identifier, and each branch with the name of its version |
| `<store>:<branch>` | stands for a branch in each command that reads one: `list`, `show`, `uses`, `compare`, `test`, `run`, `build`, `save`, as the source of `branch`, and as the source of `merge`. Each command that writes a branch refuses it. |

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the
design stops the plan and asks the owner.

- [ ] **Step 1: the probe.** It changes no server. It has three parts, in the folder `probe/`.
  1. *The name.* Compute the name of proposals 1 to 5 from the rows of a real store, for both forms of the sum. Measure the time for each
     changed part, the bytes for each version, and the time for a program of 10,000 functions. Make two stores from the same commands, and
     compare each name.
  2. *The model.* A model of two stores holds only the versions and their origins. It makes versions, merges, copies and runs `collect` at
     random times, for 10,000 histories. For each merge, it compares the common versions that the store finds with those of a store that
     deletes nothing. It runs with proposal 12, and without it.
  3. *Two real stores.* Two servers of today exchange through git, as the comparison `exchange` does. Both merge the same two versions, each
     in its own direction, for 100 rounds. Count each conflict that no person made, by the part that has it, and each thing that got a new
     small number. Load one commit in two stores, and compare the keys.

  *Done when* the plan has the numbers, the function of the name is fixed with its form 1, and the owner saw what the probe found. The probe
  stops the plan when no form of the sum holds its limits, when a term needs a number of the store, when the model finds a wrong common
  version with proposal 12, or when part 3 finds a conflict that no person made for another reason than the small numbers.
- [ ] **Step 2: the identifier of a store, and the store of a thing.** Section 3.3: the new form of the store, the identifier, the new part of
  a thing, the merge, the file `numbers`, and the text of proposal 8 with its reader.
  *Done when* the comparison `exchange` runs with two stores that have two identifiers, and no merge gives a thing a new small number. Both
  stores write the same files for one program. Two things with one name and one count have a text that the reader gives back to the right
  thing. Two stores with one identifier keep the rule of today.
- [ ] **Step 3: the name of a version.** Section 3.2, with the function that step 1 fixed.
  *Done when* two servers that get the same commands have the same name for each version, also after a merge, a load and a `collect` in one
  of them. A change of one part of one thing gives another name. The name that the store makes for a whole program from nothing is equal to
  the name that followed its edits, for each program of the random comparisons. The measures 1 and 2 of section 5 hold.
- [ ] **Step 4: the copy.** Sections 3.5 and 3.6: `giulia give`, `giulia copy`, `giulia stores`, the stream with its form 1, the check of each
  name, the records, and `<store>:<branch>` in the commands. The two stores are two folders of one machine.
  *Done when* a copy brings each version that the other store needs to give, with the same name and the same data. A second copy with no new
  version writes nothing. The rows that the store had are equal before and after each copy. A stream with one changed byte, at each place of
  a small stream, is refused, and the store is as before. A store tests, runs and merges `alice:main`, and no command moves it.
- [ ] **Step 5: what a store keeps, and the other computer.** Section 3.4: the table `known`, and `collect`. The address `<host>:<folder>`,
  `ssh`, and `GIULIA_REMOTE_SHELL`.
  *Done when* two stores copy, merge and run `collect` at random times, and each merge finds the common versions that a store finds which
  never ran `collect`. The case of section 3.4 has no conflict. A copy between two containers gives what a copy between two folders gives.
  A store that meets its own identifier draws a new one.
- [ ] **Step 6: the proof and the measures.** The random comparison `copies` in the list of the random comparisons
  ([testing-guide.md](../../documentation/guide/testing-guide.md#the-random-comparisons)), the measures of section 5 with 10,000 functions,
  and the documents: a document of the copy, the store, the command reference, the decisions, and the marks in the README and in the roadmap.
  *Done when* the sentence of stage 7 of the roadmap holds: two stores in two containers start from one program, make 100 random edits each,
  copy in both directions, and each one merges in its own way. Then each version has the same name and the same data in both stores, no copy
  changed what a store had, no merge gave a thing a new small number, each store runs a version of the other one with the same outcomes of
  the tests, the time of a copy follows what is new, and a merge finds its common versions after a `collect` in both stores.

## 5. The proof and the measures

The limits are proposals of the assistant. Each time is the median of 20 runs on a machine with a load below 2, with a program of 10,000
functions where the row names none.

| | Measure | Limit |
|---|---|---|
| 1 | the time that the name adds to an edit of one function | 2 ms |
| 2 | the bytes that the name adds to the store | 128 for each version, and 2,048 for each line |
| 3 | the time of a copy with nothing new, between two folders | 100 ms |
| 4 | the time of a copy after one edit of the other store, between two folders | 150 ms |
| 5 | the time and the bytes of measure 4 with 10,000 functions, against 1,000 functions | not more than 1.5 times |
| 6 | the first copy of a program, into an empty store | 20 s, and the report names the part that takes most of it |
| 7 | versions that a copy changed or removed | 0 |
| 8 | things with a new small number after a merge of two stores with two identifiers | 0 |
| 9 | merges that start from another version than in a store that never ran `collect` | 0 |
| 10 | conflicts that no person made, in 100 rounds of merges in both directions | 0, or a decision of the owner after step 1 |
| 11 | streams with a changed byte that a store accepted | 0 |

## 6. Not in this plan

- **The branches that a store shares, and the request for a move of a branch.** They are stage 8 of the roadmap.
- **A part of a program, and the results of another store.** They are stages 9 and 10. Stage 9 has
  [a plan of its own](a-merge-brings-single-definitions.md).
- **A way to forget the versions that another store no longer builds on,** and a store that is gone. The rows of `known` only grow in this plan.
- **A file as the way of a copy.** The stream has a form with a number, so a file can carry it. No command of this plan reads or writes one.
- **The name of a version as an argument of a command.** A command names a branch, or a branch of another store.
- **A talk in more rounds.** With three stores, a stream can describe a version that the store has from the third one. The store finds it by
  its name and writes nothing.
- **A way from one form of a store to the next one.**

## 7. Risks

- **The function of the name can not change.** Another function gives each old version another name. So step 1 fixes it before a store has a
  name, and the name and the stream both have the number of their form.
- **Two merges of the same two versions can differ** with no decision of a person, for example in the key of a place when both stores put a
  thing at one place. The next merge then has a conflict. Part 3 of the probe counts these cases before a step builds on them.
- **The table `known` only grows.** A store with one copy for each hour keeps about 9,000 versions more for each year and each branch that
  moved, each with its changes against the one before.
- **Another compiler.** A content that a newer compiler accepts can be an error in an older one. The store that gets the version says so at the
  first use.
- **`giulia give` gives each branch to each person that can start it.** With `ssh`, this is each person with an account that reaches the
  folder. Stage 8 limits the branches.
- **The first copy of a large program is one answer in memory,** because the server reads the whole output of a program that it runs
  ([System.gl](../../server/System.gl)).
- **Other plans change the same files.** The form of the store has one number, so each plan that changes it takes the next one.
  [The plan of the holder](a-holder-keeps-the-program-of-a-branch.md) gives each branch a process: step 4 must say what a record of another
  store gets.
