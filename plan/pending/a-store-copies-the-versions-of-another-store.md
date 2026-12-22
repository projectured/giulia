# A store copies the versions of another store

> **Status (2026-12-22):** approved by the owner on 2026-12-20, with its proposals 1 to 15 (section 2). It is the plan of stage 7 of
> [the roadmap](the-roadmap.md), which the owner approved on the same day as a roadmap of two stores. Step 1, the probe, is done
> ([section 8](#8-the-results-of-the-probe)). It found that a merge could start from a wrong version, and the owner approved nine corrections on
> 2026-12-22 ([section 8.5](#85-the-corrections)). Sections 2 to 7 have them. Steps 2 to 6 add tables to the store, so they start after step 6
> of [the plan of the compiler](the-compiler-compiles-itself.md), as section 7 of the roadmap says, and after steps 1 and 2 of
> [the plan of a new version](a-store-takes-a-new-version-of-giulia.md). The owner approved that plan on 2026-12-22, and its four rules changed sections 3.1 and 3.5 here.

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

All other choices are proposals of the assistant. The owner approved them with the plan on 2026-12-20. On 2026-12-22, after the probe, the owner
approved the corrections of [section 8.5](#85-the-corrections). They are in the proposals 1, 3, 10 and 12, and the proposals 16 and 17 are new.

| | Proposal | Rejected |
|---|---|---|
| 1 | **Each version gets its name when the store writes its row.** The name is the hash of three parts: the number of the form of the name, the hash of the state of the version, and the hash of the names of the versions that it was made from, in the order of their bytes. | A name only for a version that leaves the store. Its name needs the names of the versions that it was made from, and `collect` deleted some of them by then. |
| 2 | **The state of a version is a sum.** Each part of each thing gives one term: a hash of the long number of the thing, the number of the part and the value. An edit takes the old term away and adds the new one. So the cost of a name follows the edit, and a store that gets a version checks it with the cost of what came. | A tree of hashes, with one hash for each group. Its cost follows the size of the group, and the store that gets a version must hash each changed group again. Also rejected: one hash of the whole program for each edit. |
| 3 | **The sum is wide enough that no person can make two programs with one name.** It is the published function LtHash, a sum of 1,024 numbers of 16 bits, and BLAKE2Xb makes the 2,048 bytes of each term. | A sum of 32 bytes. It is about 7 times faster for a small part, and it needs 49 bytes for each line in place of 4,112. A person can make two sets with one such sum with moderate work. The function of a name can not change later, and a later exchange with the public needs this protection. |
| 4 | **The parent of a version is not in its name.** The parent is the program that the store counts the changes from, and `collect` gives a version another parent. The name has the origins as a set. | The origins in the order of the row. Then `merge(A1, B1)` and `merge(B1, A1)` with one result have two names. |
| 5 | **The key of a place is in the name,** because it is in the version of the part `place` of a thing. A copy brings it as it is. | A name from the order of the things only. Then two stores have one name for two sets of keys, and the next move of a thing gives two different versions of its place. |
| 6 | **The identifier of a store is a number below 10¹² that the store draws from chance** when it is made. | A number that the store of the first copy gives. Two stores that are not connected then give one number to two new stores. Also rejected: a longer number. Two stores with one identifier are no fault: the rule of today then holds for them (section 3.3). |
| 7 | **A thing has a new part: the store that made it.** The store writes it one time, with the thing. A thing from a file of git that names no store does not have this part. The count stays the part that it is today. | One part with both numbers. The value of a part is one number of SQLite, and the two numbers do not fit together. |
| 8 | **The text shows the identifier only where it must** (proposal 26 of the roadmap), and then only its first digits, below the line and between two marks: `wrap₄₁₃₍₈₀₂₎`. The reader accepts each count of first digits that fits one thing. | Letters, because a name is not allowed to look like a name with a number ([decision 44](../../documentation/design/architecture-decisions.md#44-a-name-has-its-number-only-where-the-name-is-not-enough)), and only the digits have a complete set of signs below the line. |
| 9 | **A branch of another store has the name `<store>:<branch>`,** such as `alice:main`. The person gives the name of the store with the first copy. | `alice/main`. The plan of [the macros](the-macros-are-a-program-of-their-own.md) uses `agent-a/macro` for the macro program of a branch, so `alice:agent-a/macro` must be possible. |
| 10 | **A copy is one request and one answer.** The request names the version of each branch and of each record of the store, and each version that the store has in common with any other store. The answer is a stream whose rows say their kind. It also has the origins of the versions that the request named. | A request with only the versions of the branches and of the records: 7 of 100 merges of the model then start from a wrong version. Also rejected: a request with only the newest common versions. It is equally exact, but an answer has 4.7 versions in place of 1.3. Also rejected: a talk in more rounds, as git has it. One round is exact with two stores and with three. |
| 11 | **The stream has no version that only one store needs.** It has the version of each branch, and each version from which a merge can start. The changes of the versions between them are joined, as `collect` joins them ([store.md](../../documentation/package/server/store.md#what-collect-deletes)). | Each edit as a version of its own. One copy then brings thousands of versions that no merge needs, and all of them must stay (proposal 12). |
| 12 | **A version that two stores have stays in both,** as the program of a commit of git stays today. Each store records which versions another store has, and `collect` keeps them. A merge whose origins are all such versions counts as one of them, because the other store can make it too. | Only a rule that `collect` keeps the version of each record. Section 3.4 shows a merge that then starts from a wrong version, and gives a conflict that no person made. Also rejected: each edit of such a version counts too. A request then names 14.1 versions in place of 6.6. |
| 13 | **A store gives all its branches** in this plan. The branches that a person shares are a part of [stage 8](a-team-has-a-common-program.md#35-the-branches-that-a-store-shares). | A list of shared branches now. One person with two computers shares all of them. |
| 14 | **A store that finds its own identifier in the answer of another store draws a new one.** The things that it made keep their numbers. | A refusal with a command for the person. The new identifier changes no version, so it needs no decision of a person. |
| 15 | **The variable `GIULIA_REMOTE_SHELL` names the program that stands for `ssh`.** The tests use it to reach a store in another container. | Tests with a real `ssh` server in each container. |
| 16 | **The empty program is an older version of each other version.** It is a start of a merge only when there is no other one. | The empty program as one more start. A merge then has a conflict on a part that only one side changed. |
| 17 | **When both sides of a merge made the same thing, a rule that is equal in both directions says which one holds** (section 3.3). | The thing of the target holds, as today. Two stores that merge in both directions then keep two programs, and no conflict says so. |

## 3. The design

### 3.1 The things and their new fields

The design starts from the store. The text of a command comes last (section 3.6).

| Thing | New field | Where it is in the store |
|---|---|---|
| the store | its identifier | a new table with one row |
| a thing | the store that made it | a new part of a thing in `changes`, with a number from 100 on, so an older server skips it; its value is the identifier as a text |
| a version | its name, the hash of its state, and the hash of the names that its name was made from | a new table with a row for each version |
| a line of versions | the sum of its newest version | a new table |
| another store | the name that the person gives, the address, and its identifier | a new table `stores` |
| a branch of another store | the store, the name of the branch, and the version that the last copy found | a new table |
| a version that another store has | the store and the version | a new table `known`, and a row of `kept`, so the `collect` of an older server keeps the version too |
| a version that the store had | an origin that another store knows | a new row of `origins` |

**New mechanisms** that this plan adds:

1. A hash of the state of a program that follows each edit.
2. A part of a thing that never gets a second version.
3. A request that writes versions which no branch of the store has.
4. The server runs the command `giulia` of another store, as it runs `git` today
   ([LoadAnswer.gl](../../server/LoadAnswer.gl)).
5. A stream of bytes between two stores. It has the rows of the tables that somebody made, and each row says its kind and its length.
6. `collect` keeps versions for a reason outside of its own store, and it goes through the versions in the order of their origins. Today it goes from the largest number
   to the smallest one, because an origin always has a smaller number ([Collect.gl](../../server/Collect.gl)). A copy ends this: an origin that comes later has a larger
   number than the version that was made from it.
7. A version gets a new origin after its row is written. Its name does not change (section 3.2).

**A store that exists keeps its folder** ([the four rules](a-store-takes-a-new-version-of-giulia.md#2-what-is-decided)). Its new tables are empty first, and an
empty place means "not known yet":

- The store draws its identifier when the table has none.
- A version gets its name when somebody needs it, after the versions that it was made from. An older server also writes versions without a name.
- A thing that is older than the identifier has no store that made it, as a thing from a file of git that names no store (proposal 7).

### 3.2 The name of a version

```
term(thing, part, value)  =  BLAKE2Xb("<the long number of the thing> <the number of the part> <the value>"), 2,048 bytes
sum(version)              =  the sum of the terms of each part of each thing: 1,024 numbers of 16 bits, each one without a carry to the next one
state(version)            =  SHA-256(sum)
origins(version)          =  SHA-256(the names of its origins in the order of their bytes, one on each line)
name(version)             =  SHA-256("1", state, origins: one on each line)

an edit of one part:         sum(new) = sum(old) - term(old value) + term(new value)
```

- **This is form 1 of the name.** `compute_version_name` of [probe/VersionName.gl](../../probe/VersionName.gl) is this function, and
  [probe/version-names.jl](../../probe/version-names.jl) tests it. The two hashes go into the name as 64 digits of base 16.
- **The value of a part** is its text, or its number for the count and for the store of a thing. The text of a place is the long number of the
  group and the key. No number of the store is in a term: not the number of a text, of a slot or of a program.
- **An origin can count for some definitions only,** after [a small merge](a-merge-brings-single-definitions.md#36-git-and-other-stores). Such an
  origin is one more line of the same text: its name, and the long numbers of these definitions in the order of their bytes, with a space between two
  of them. It goes with a copy. A version without one has the name above.
- **Each way that writes a row of `programs` gives it a name:** an edit, a merge, a load of a commit, the merge of the tools, and a copy.
- **The origins of a name never change.** `collect` deletes versions and gives the rows that stay the nearest versions that stay as their
  origins ([Collect.gl](../../server/Collect.gl)). So the row of a name keeps the hash of the names that it was made from, and the name comes from this
  hash. The table `origins` stays what it is today: the way to the versions that the store has. A copy can add a row to it (section 3.5).
- **The index on the names** has only the first 8 bytes of a name. The three hashes of a version then need 117 bytes, and with an index on the whole
  name 142.
- **The store keeps the sum only for the newest version of each line,** and the hash of the sum for each version. It makes the sum of another
  version from the nearest sum and the changes between the two versions.
- **Two stores that make the same version have one name for it.** This holds for two merges with the same result, and for two loads of one
  commit when both loads give the same keys, as they did for each of the 50 commits of the probe.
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

**When both sides made the same thing,** the merge can not keep both. The thing that holds is the same one in both directions (proposal 17):

| The same thing | Which one holds |
|---|---|
| a group with one name. Its long number comes from its name, so it is one thing with two small numbers. | the smaller pair of identifier and count. A pair without an identifier comes first. |
| two methods of one function with the same types | the thing whose long number comes first in the order of the bytes |

The text of the method follows the decision of the person, as today. The rule says only which thing has it. The probe did not run this rule.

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

- **Both stores write the same rows:** each version that the answer has, and each version of the request that the store that gives also has.
- **The store that gives writes its rows when it gives.** A copy that then fails leaves a row too many, and `collect` then keeps one version
  too many. No version is missing for this reason: the store that gives skips a version only when the request names it (section 3.5).
- **A merge counts too.** When all origins of a merge are in `known`, the other store can make the same merge. So `collect` and a copy take it as a
  version of `known`. The store computes this from its rows, and writes no row for it.
- **The empty program is an older version of each other version** (proposal 16). A merge starts from it only when the two sides have no other common
  version. So a new branch from the empty program gives no second start.
- **The cost** is one version for each branch that moved, for each copy. The store keeps one program for each commit of git in the same way.
- **The limit that stays:** two agents write the same edit of the same version in two stores, with no copy between them, and one store deletes its
  version. The next merge can then start from an older version. It can give one conflict more. It can also lose a change without a word, when one side
  brought back an old value. In the model, 21 of 182,543 merges had such a start, and 1 of them lost a change (section 8.1).

### 3.5 The copy

```
bob     giulia copy alice alice-laptop:work/store      # the first copy names the address

        the server of bob runs:   ssh alice-laptop work/store/giulia give
        the request:              the identifier of bob, and the names of the versions of his branches, of his records and of `known`
        the answer:               the identifier of alice, her branches, each version that bob needs, after its origins,
                                  and the origins of the versions that the request named

        the server of bob makes each name again, and writes all in one transaction, or nothing

bob     giulia test alice:main
bob     giulia merge alice:main main
```

**Why the request names the versions of `known`.** Bob copied h1 of Alice and edited it to b, and Alice edited h1 to x. A request of Alice with only
x says nothing to Bob, because he does not know x. He then sends b and can not say that b was made from h1, and the merge of Alice starts from the
empty program. Both stores have h1 in `known`, so the request names h1, and the stream has b with the origin h1.

**What the store that gives does.** It starts from three groups of versions: the version of each of its branches, the versions of the request that
it has, and the versions that it has in common with any other store. It takes these versions, and each version from which a merge of two of them can
start (proposal 11). It sends those that the request does not name. For those that the request names, it sends only their origins. The functions of
`collect` find these versions and join the changes between them ([Collect.gl](../../server/Collect.gl)). With an empty request, the stream has the
whole program of each branch.

**What a version is in the stream:** its name, the hash of its state, the names that its name was made from, its origins in the stream, and
its changes against the first of these origins. A change is the long number of a thing, a part, and the value. Each text is in the stream one
time.

**What the store that gets the stream does.**

1. It skips each row of a kind that it does not know. A definition with a part that it does not know comes too, and gives an error at its use.
2. For each version that it does not have, it takes the sum of the first origin, applies the changes, and makes the name. A name that differs
   refuses the whole copy.
3. It writes the texts, the versions with numbers of its own, their origins and their changes, the record of each branch, and the rows of
   `known`. It writes what an edit of the same parts writes about a content. It writes no check, no machine code and no result of a test.
4. For each version of the stream, and for each version that its request named, it adds the origins that the stream has, but only an origin that the
   version does not reach already. So a version that the store had can get a new row of `origins`.
   The number of such an origin can be larger than the number of the version, so no code can take the order of the numbers for the order of the origins.
5. It changes nothing else of a version that it had, and it moves no branch.

The compiler answers for a copied version at its first use, as it does for a store with a new compiler.

**A program that goes by git and by a copy** gets two names, because git has no keys of the places (section 8.2). Without a rule, the merge of these two versions starts from
an older version. It can give a conflict that no person made, and it can bring back an old value without a word. The correction of 2026-12-22 is a proposal of the
assistant, and nobody tested it:

- The stream gives the hash of the files of a version, when the store has it from a `save` or a `load`. The store that gets it writes this hash too, so a later `load` of the
  commit finds the copied version and makes no second one.
- When the `load` came first, the store has two versions with one hash. A merge then takes them as one version. The store writes no origin between them, because two
  stores could write it in two directions, and a version would then be made from itself.
- **Before step 4,** the model of the probe gets programs that go both ways in one history, and a number of its own for each version in each store. It must show no wrong
  start but those of section 3.4.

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

- [x] **Step 1: the probe.** It changes no server. It has three parts, in the folder `probe/`.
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

  *Done on 2026-12-22.* [Section 8](#8-the-results-of-the-probe) has the numbers. The function of the name is fixed (section 3.2). Two of the stop
  conditions held, and the owner approved the corrections of section 8.5.
- [ ] **Step 2: the identifier of a store, and the store of a thing.** Section 3.3: the new tables, the identifier, the new part of
  a thing, the merge with the rule of proposal 17, the file `numbers`, and the text of proposal 8 with its reader.
  *Done when* the comparison `exchange` runs with two stores that have two identifiers, and no merge gives a thing a new small number, but for a group
  that both sides made. Two merges of the same two versions in both directions, with no decision or with the same decisions, keep the same thing
  where both sides made one. Both stores write the same files for one program. Two things with one name and one count have a text that the reader
  gives back to the right thing. Two stores with one identifier keep the rule of today.
- [ ] **Step 3: the name of a version.** Section 3.2, with the function that step 1 fixed.
  *Done when* two servers that get the same commands have the same name for each version, also after a merge, a load and a `collect` in one
  of them. A change of one part of one thing gives another name. The name that the store makes for a whole program from nothing is equal to
  the name that followed its edits, for each program of the random comparisons. The measures 1 and 2 of section 5 hold.
- [ ] **Step 4: the copy.** Sections 3.5 and 3.6: `giulia give`, `giulia copy`, `giulia stores`, the stream, the check of each
  name, the records, the table `known`, and `<store>:<branch>` in the commands. The two stores are two folders of one machine.
  *Done when* a copy brings each version that the other store needs to give, with the same name and the same data. A second copy with no new
  version writes nothing. The rows that the store had are equal before and after each copy, and a version that it had has only more origins. A program that came by git and by a copy counts as one version in a merge. The case
  of Bob and Alice in section 3.5 starts from h1. A stream with one changed byte, at each place of a small stream, is refused, and the store is as
  before. A store tests, runs and merges `alice:main`, and no command moves it.
- [ ] **Step 5: what a store keeps, and the other computer.** Section 3.4: `collect` with the table `known`, the merges that count as versions of
  it, and proposal 16. The address `<host>:<folder>`, `ssh`, and `GIULIA_REMOTE_SHELL`.
  *Done when* two stores, and then three, copy, merge and run `collect` at random times, and each merge finds the common versions that a store finds
  which never ran `collect`, also when an origin has a larger number than its version. The case of section 3.4 has no conflict. A copy between two containers gives what a copy between two folders gives.
  A store that meets its own identifier draws a new one.
- [ ] **Step 6: the proof and the measures.** The random comparison `copies` in the list of the random comparisons
  ([testing-guide.md](../../documentation/guide/testing-guide.md#the-random-comparisons)), the measures of section 5 with 10,000 functions,
  and the documents: a document of the copy, the store, the command reference, the decisions, and the marks in the README and in the roadmap.
  *Done when* the sentence of stage 7 of the roadmap holds: two stores in two containers start from one program, make 100 random edits each,
  copy in both directions, and each one merges in its own way. Then each version has the same name and the same data in both stores, no copy
  changed what a store had, no merge gave a thing a new small number but for a group that both made, each store runs a version of the other one with
  the same outcomes of the tests, the time of a copy follows what is new, and a merge finds its common versions after a `collect` in both stores.

## 5. The proof and the measures

The limits are proposals of the assistant. Each time is the median of 20 runs on a machine with a load below 2, with a program of 10,000
functions where the row names none.

| | Measure | Limit |
|---|---|---|
| 1 | the time that the name adds to an edit of one function | 2 ms |
| 2 | the bytes that the name adds to the store | 128 for each version, and 4,200 for each line |
| 3 | the time of a copy with nothing new, between two folders | 100 ms |
| 4 | the time of a copy after one edit of the other store, between two folders | 150 ms |
| 5 | the time and the bytes of measure 4 with 10,000 functions, against 1,000 functions | not more than 1.5 times |
| 6 | the first copy of a program, into an empty store | 20 s, and the report names the part that takes most of it |
| 7 | versions that a copy changed or removed. A new origin is no change. | 0 |
| 8 | things with a new small number after a merge of two stores with two identifiers | 0, and the things that both sides made count apart |
| 9 | merges that start from another version than in a store that never ran `collect` | 0, and the merges after two stores made the same version on their own count apart |
| 10 | conflicts that no person made, in 100 rounds of merges in both directions | 0. The probe found one cause, a fault of the merge of today (section 8.4), and it must be gone before. |
| 11 | streams with a changed byte that a store accepted | 0 |

## 6. Not in this plan

- **The branches that a store shares, and the request for a move of a branch.** They are stage 8 of the roadmap, which has
  [a plan of its own](a-team-has-a-common-program.md).
- **A part of a program, and the results of another store.** They are stages 9 and 10, and each has a plan of its own:
  [the small merge](a-merge-brings-single-definitions.md) and [the test results](the-test-results-go-with-a-version.md).
- **A way to forget the versions that another store no longer builds on,** and a store that is gone. The rows of `known` only grow in this plan.
- **A file as the way of a copy.** Each row of the stream says its kind, so a file can carry it. No command of this plan reads or writes one.
- **The name of a version as an argument of a command.** A command names a branch, or a branch of another store.
- **A talk in more rounds.** With three stores, a stream can describe a version that the store has from the third one. The store finds it by
  its name, and adds only the origins that it does not have.
- **What a store does with a new version of Giulia.** It has [a plan of its own](a-store-takes-a-new-version-of-giulia.md).

## 7. Risks

- **The function of the name can not change.** Another function gives each old version another name. So step 1 fixed it before a store has a
  name, and the name has the number of its form.
- **Two merges of the same two versions can differ** with no decision of a person. After proposal 17, the probe leaves 3 of 419 pairs. In 1 of them, both
  sides moved one thing to two places, and each store keeps its own place without a conflict.
- **The names do not cover the origins in a stream, and not the branches.** The origins of a stream are the nearest versions that stay, and the hash of
  a version has the first ones. So a changed byte there changes no name, but measure 11 refuses each changed byte. Step 4 must decide how. My
  proposal is a hash of the whole stream at its end.
- **With three stores, an answer has versions of the third one.** This makes the merges exact. In a team, a person can then get a version of a branch
  that its owner did not share with them. Proposal 15 of [the plan of stage 8](a-team-has-a-common-program.md) says which
  versions of `known` an answer can have with their data.
- **The table `known` only grows.** A store with one copy for each hour keeps about 9,000 versions more for each year and each branch that
  moved, each with its changes against the one before.
- **Another compiler.** A content that a newer compiler accepts can be an error in an older one. The store that gets the version says so at the
  first use.
- **`giulia give` gives each branch to each person that can start it.** With `ssh`, this is each person with an account that reaches the
  folder. Stage 8 limits the branches.
- **The first copy of a large program is one answer in memory,** because the server reads the whole output of a program that it runs
  ([System.gl](../../server/System.gl)).
- **Other plans change the same files.**
  [The plan of the holder](a-holder-keeps-the-program-of-a-branch.md) gives each branch a process: step 4 must say what a record of another
  store gets.

## 8. The results of the probe

The three parts of step 1 ran on 2026-12-22, with the design of 2026-12-20. **The plan then stopped by its own rule,** because two of the four stop
conditions of step 1 held. It goes on with the corrections of section 8.5, which the owner approved on the same day.

| Stop condition of step 1 | What the probe found |
|---|---|
| no form of the sum holds its limits | does not hold. The short sum holds each limit. LtHash holds the limit of the time, and not the limit of that day, 2,048 bytes for each line. |
| a term needs a number of the store | does not hold |
| the model finds a wrong common version with proposal 12 | **holds.** 7 of 100 merges start from a wrong version. |
| a conflict that no person made, for another reason than the small numbers | **holds.** 1 of 839 rounds without a decision has one. |

Four corrections of the design remove the first fault in the model, for two stores and for three. The second fault is in the merge of today, and
not in the copy.

A third result stops nothing: after a decision, two stores can keep two different programs, and no conflict says so (section 8.2).

### 8.1 The versions from which a merge starts

[probe/two-stores-model.jl](../../probe/two-stores-model.jl) ran 10,000 histories with 80 steps each. The table has the merges that started from
another version than in a store that deletes nothing. Each row adds one correction to the row above it.

| Design | two stores | three stores |
|---|---|---|
| without proposal 12 | 20,113 of 182,596 | 10,543 of 167,080 |
| **the plan of 2026-12-20, with proposal 12** | **13,185 of 182,455** | **8,231 of 167,052** |
| 1. a request also names the versions of `known` | 324 of 182,633 | 3,223 of 167,012 |
| 2. the empty program is an older version of each other one | 173 of 182,627 | 3,068 of 167,006 |
| 3. the answer has the origins of the versions that the request named | 0 of 182,635 | 2,723 of 166,988 |
| 4. the request and the answer have the versions of `known` of each other store | 0 of 182,591 | 0 of 166,897 |

**The main fault, as an example:**

```
bob     copies h1 of alice, and edits it: h1 → b
alice   edits her branch: h1 → x
alice   copies from bob. The request names only the versions of her branches and records: x
        the store of bob does not know x, so it can not say that the ground of b is h1
alice   gets b without the way to h1, and her merge starts from the empty program
```

A wrong start is worse than one conflict more. In 3,198 merges of the plan of 2026-12-20, the merge lost a change and said nothing. This happens when
one side brought back an old value. That plan said "never a wrong program", and this was false.

**The limit that stays.** Two stores can make the same version with no copy between them: two agents write the same edit of the same version.
With all corrections, 21 of 182,543 merges then have a wrong start, 3 of them have one more conflict, and 1 loses a change. The model makes this
case far more often than two agents do, because its program has 4 parts.

**The cost.** A request names 6.6 versions in place of 2.6, and an answer has 1.3 versions, as before. A request that names only the newest
versions of `known` is equally exact, but its answer has 4.7 versions.

### 8.2 Merges of the same two versions in both directions

[probe/merges-in-both-directions.jl](../../probe/merges-in-both-directions.jl) ran three ways in which two stores exchange:

| | Pairs of merges without a decision | with the same result | conflicts that no person made |
|---|---|---|---|
| through git, with the two servers of today | 86 | 0 | 0 |
| the programs go over as they are, with the small numbers of today | 420 | 394 | 1 |
| the same, with numbers that never meet (proposals 6 and 7) | 419 | 410 | 0 |

- **The identifier of a store does what the plan needs, but for a group that both sides made.** With the numbers of today, 80 things got a new
  number, and 24 rounds still had two programs after 3 merges in each direction, because each side keeps its own number. With numbers that never
  meet, only 6 groups have two numbers.
- **Git loses the keys of the places,** so no pair is equal through git. This is the reason for proposal 5.
- **The load of one commit in two stores** gives equal keys for each of 50 commits. The store that made the commit has other keys than a store that
  loaded it, for each of the 50. So a program that goes through git and through a copy has two names. The probe did not
  test a merge of the two, and section 3.5 has the rule for it.
- **The 9 pairs that differ** with numbers that never meet:
  - 6 times, both sides made the same group, 5 times `main.gl`. Its long number comes from its name, so it is one thing with two small numbers.
  - 1 time, both sides moved one thing to two places, and each one keeps its place.
  - 2 times, a condition has a name that one direction binds and the other one leaves open. The second merge makes the two equal.
- **After a decision of a person, two stores can keep two programs.** With numbers that never meet, 71 rounds needed a decision. 52 of them had one
  program after 1 merge in each direction, and 7 after 2 merges. In 5 of the 7, the second merge asked again, because the merge shows the version of the
  source without the conditions that only the target has. So one decision was two texts.
- **12 of the 71 rounds still had two programs after 3 merges,** and no conflict said so. In each of the 12, both sides made a method with the same types.
  After the decision, both programs have the method with one text, but each one has it in the thing that its own side made. Correction 9 is for this.
- **2 more rounds of each kind stopped,** because the agent of the probe did not find its decision in the text.

### 8.3 The name

[probe/VersionName.gl](../../probe/VersionName.gl) has the function in the language of Giulia. [probe/version-names.jl](../../probe/version-names.jl)
tests and measures it. The SHA-256 is equal to the package `SHA`, and the BLAKE2Xb is equal to the public test vectors that have whole blocks.

- **Two stores have equal names.** Two servers got the same 150 random commands, with 4 seeds. The second one had other programs before them and
  other settings of the compiler, so its numbers differ. All 270 programs, with 22 merges, have equal names.
- **The sum that follows the edits is equal to the sum from nothing,** also after a `collect`, for each of the 13 programs that stayed.

| | Limit of 2026-12-20 | short sum | LtHash with BLAKE2Xb | LtHash with SHA-256 |
|---|---|---|---|---|
| one term of a part with 100 bytes | | 2 µs | 14 µs | 78 µs |
| an edit of one function: two terms and the name | 2 ms | about 0.02 ms | about 0.1 ms | about 0.2 ms |
| a program of 10,000 functions from nothing: 60,003 terms | | about 0.1 s | about 0.9 s | about 4 s |
| the three hashes of a version, in the store | 128 bytes | 117 bytes | 117 bytes | 117 bytes |
| the sum of a line, in the store | 2,048 bytes | 49 bytes | **4,112 bytes** | **4,112 bytes** |

- The times are the median of 9 rounds on a machine with a load of about 26, and not below 2 as section 5 says. The load makes a time longer, and
  the limit is still 20 times away. The times of an edit and of a program are computed from the terms.
- 117 bytes need an index on the first 8 bytes of the name. An index on the whole name needs 142 bytes.
- The sum of LtHash alone has 2,048 bytes, so no form of the row can hold the limit. One page of SQLite holds one such row.

### 8.4 Two faults of the merge of today

They are in `main` now, without a copy between stores. Proposal 16 removes the first one in step 5. The second one needs a change of its own before
step 5, because measure 10 allows no conflict that no person made.

1. **The empty program counts as a common version beside a better one.** A new store makes a branch before its first load. A later merge then has the
   empty program as one more start, and it gives a conflict on a function that only one side changed. Both servers do this
   (`find_merge_bases` of [MergeAnswer.gl](../../server/MergeAnswer.gl)). Correction 2 below is the same rule.
2. **A merge binds an open name to a thing that the same merge deletes.** `merge_things!` of [Merge.gl](../../compiler/Merge.gl) binds the open names
   before it removes the things that have no content. So one direction binds the name, the other one leaves it open, and the next merge has a
   conflict that no person made. This is the 1 round of 839.

### 8.5 The corrections

These were proposals of the assistant. **The owner approved the nine corrections on 2026-12-22:** "yes, I approve the nine corrections, write them into
the plan". Sections 2 to 7 have them.

| | Correction | What it changed |
|---|---|---|
| 1 | **A request names the version of each branch and of each record, and each version of `known`.** | proposal 10, section 3.5. The table `known` moved from step 5 to step 4, because the request needs it. |
| 2 | **The empty program is an older version of each other version.** It is a start of a merge only when there is no other one. | proposal 16, section 3.4, and the merge of today |
| 3 | **The answer also has the origins of the versions that the request named.** The store that gets them adds the origins that it does not have, also to a version that it had. | section 3.5: a copy writes no row of `programs` and no change of a version that it had, but it can add a row of `origins` |
| 4 | **The request and the answer have the versions of `known` of each other store.** Both stores record what one gave the other, and what both have. | proposals 10 and 12, sections 3.4 and 3.5. It makes three stores exact, which stage 8 needs. |
| 5 | **A merge whose origins are all in `known` counts as a version of `known`,** because the other store can make it too. | proposal 12, section 3.4. With it, 21 wrong starts stay, and without it 119. |
| 6 | **The sentence "never a wrong program" goes away.** Measure 9 of section 5 counts the merges after two equal versions of two stores apart. | sections 3.4 and 5 |
| 7 | **The name comes from the hash of the names of its origins,** and not from the names. The row keeps only this hash after a `collect`. An origin with a list of definitions is a line of the same text. | proposal 1, section 3.2 |
| 8 | **Form 1 of the name is LtHash with BLAKE2Xb,** with an index on the first 8 bytes of the name. The limit for each line is 4,200 bytes in place of 2,048. | proposal 3, measure 2. A store with 100 lines has 0.4 MB for them. |
| 9 | **When both sides made the same thing, a rule that is equal in both directions says which one holds.** For a group with one long number, it is the smaller pair of identifier and count. For two methods with the same types, it is the thing with the smaller long number. The probe did not run this rule. | proposal 17, section 3.3, and the merge. The thing of one store then gives way, so measure 8 counts these things apart. |

- **Rejected for 8:** the short sum. It holds each limit, but a person can make two programs with one name with moderate work, and the function can not
  change later.
