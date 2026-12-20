# Two stores share their programs

> **Status (2026-12-20):** a roadmap, approved by the owner on 2026-12-20. It is written after a discussion with the owner, who made its
> decisions 1 to 6 on the same day (section 2). It starts no work: each stage is a plan of its own, which this roadmap names. The owner decides
> when a stage starts. The plan of stage 1 is [a store copies the versions of another store](a-store-copies-the-versions-of-another-store.md),
> which the owner approved on 2026-12-20. It changed one rule of section 5.2, and the form of the name of a branch of another store.

## 1. The goal

Today the agents of one machine work in one store. Two persons with two stores exchange their work only through git
([git.md](../../documentation/package/server/git.md)). The owner asked on 2026-12-20:

- "how we are going to support collaboration between users using different computers. Imagine having two users Alice and Bob each having a
  number of libraries and programs in their stores, starting from a common ground, each adding their own changes, how do they collaborate?"
- "I envision the immutable nature of programs and definitions are kept and they can simply share the new ones with each other. So basically
  anything that is copied from one store to the other is not changed either."

This roadmap answers one question:

**Which stages lead to a system where two persons, each with a store on a computer of their own, work on the same programs, and a copy changes
nothing that it copies?**

| What the owner asked for | What the roadmap gives | Stage |
|---|---|---|
| "simply share the new ones", and a copy that changes nothing | A version of a program has a name that is equal in each store. A copy only adds versions. | 1 |
| "merged differently for Bob and Alice", and "use each others' programs ... any time" | A store has the branches of another store, and it never moves them. Each person merges in a branch of their own. | 1 |
| "a common understanding that's a separate program" | One more branch, which one store moves on the request of each member, by a rule. | 2 |
| "just like each others' definitions", and the libraries | A take: an edit that gives the things that it names the versions of another program. | 3 |
| no second compile and no second run of a test | The results go with a version, between stores that trust each other. | 4 |

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The goal of section 1: two persons with two stores, immutable programs and definitions, and a copy that changes nothing. | the owner, 2026-12-20 |
| 2 | A copy does not join the work. The merge and the branch carry the problem of the work together. | the owner, 2026-12-20: "agreed" |
| 3 | Machine code and the results of tests need trust, so they are a layer of their own. | the owner, 2026-12-20: "agreed" |
| 4 | A branch is the thing, a row of `programs` is its version, and each branch has one store that moves it. A program can be "merged differently for Bob and Alice". "If they want to have a common understanding that's a separate program or they can use each others' programs just like each others' definitions any time". | the owner, 2026-12-20: "yes, this is it" |
| 5 | The order: "direct copy first, then parts of a program, results later". | the owner, 2026-12-20 |
| 6 | The cases: "one person and a team now, the public later". | the owner, 2026-12-20 |

The other decisions are proposals of the assistant. The owner approved them with the roadmap on 2026-12-20.

| | Proposal | Rejected |
|---|---|---|
| 7 | A version has a name that is equal in each store. The name comes from the data of the store: the things of the program, the version of each of their parts, and the names of the versions that it was made from. | The number that the store gives a program. Two stores then name one version in two ways, and no store can check a copy. Also rejected: the hash of the files of `giulia save`. A new printer would then change the name of an old version. |
| 8 | A copy only adds. It adds versions, and the record of a branch of the other store. It changes nothing, it removes nothing, and it moves no branch of the store that gets it. | A copy that also merges. A merge is a new version, and it is the work of a person or of an agent. |
| 9 | Only the store of a branch moves it. Another store can ask for a move. The store accepts when the new version has all edits of the branch, which is the rule of `giulia load` today. | Two stores that move one branch. They can then name two versions for one branch, and a rule must choose between two persons. |
| 10 | The common program of a team is a branch in one store that each member reaches. This store compiles a version and runs its tests before the move. | A kind of its own for a common program. Also rejected: a move that trusts the results of the member. That is stage 4. |
| 11 | A program has no long number. A branch names a line of versions, and a version names the versions that it was made from. | A long number, as a function has it. A call names a function and not a version, so a function needs one. Nothing names a program in this way. With a long number, each fork and each merge of two programs needs a rule that says which program the result is. |
| 12 | A library is a program with a branch of its own, and a program that uses it merges it. Decisions [56](../../documentation/design/architecture-decisions.md#56-the-library-is-our-own-code-and-only-its-hard-parts-are-copies) and [87](../../documentation/design/architecture-decisions.md#87-the-tools-are-a-program-of-their-own) use this for the branches `library` and `tools`. | A library as a kind of thing inside a program. That is a module system, which decision 87 rejected. |
| 13 | A take is an edit. It gives the things that it names the versions that they have in another program, and it records no origin. | A merge of a part, with an origin. The next merge of the whole programs then reads the other program as known, and deletes each thing that the take left out. |
| 14 | One store reaches another one through the command `giulia` of that store. For another computer, `ssh` starts this command. | A server of Giulia that listens on the network. It needs accounts, a secret channel and a protocol of its own, and `ssh` has them. |
| 15 | A store has an identifier, and the small number of a thing has two parts: the identifier of the store that made the thing, and a count of that store. So no merge gives a thing a new number. A text shows the identifier only when two things with one name also have one count. | A number that is read relative to the store that shows it. `giulia save` writes the text into git, and two stores must write the same files for one version. Also rejected: only the rule of today, in which a merge gives one of two things a new number. With merges in both directions, each store then gives the thing of the other store a new number. |

Proposal 15 answers a question of the owner of 2026-12-20: "Would it help if there was a store identifier and short numbers would be understood
relative to that? So if two stores use 413 for wrap and they would conflict the system can still differentiate?" The owner approved the proposal
on the same day ("yes, add it and push").

## 3. Where the system stands

Git stays as it is. It has the program as text, which a person reads on a web page
([decision 70](../../documentation/design/architecture-decisions.md#70-git-has-the-program-as-text-with-the-numbers)). `giulia save` and
`giulia load` do not change, and they stay a second way between two stores. The random comparison `exchange` proves this way with two stores
([testing-guide.md](../../documentation/guide/testing-guide.md#the-random-comparisons)).

| Data | Has a name that is equal in each store | Goes to another store today |
|---|---|---|
| a version of a definition, which is a content | yes: the hash of its text | yes, as text. The other store reads it again. |
| a thing | yes: its long number, such as `~k3f9a2m7qd` | yes, in the file `numbers` |
| a program | no: its number comes from a counter of the store | as a commit of git. The load makes a new program for each commit. |
| the small number in `wrap₄₁₂` | no | yes. A merge gives a new one when two stores used one number. |
| the key of a place | no | no. The files have only the order of the things. |
| machine code, and the result of a test | yes: a hash of their inputs | no. The other store compiles and tests again. |
| a branch | a name that moves | as a branch of git |

What exists for the goal, and what does not:

| | Today | Not there |
|---|---|---|
| a version that never changes | A program is a row of `programs`. An edit or a merge adds a row, and a row names its origins ([store.md](../../documentation/package/server/store.md)). | A name of this row that holds in another store. |
| a merge in each store | A merge uses each last common program, so it accepts merges in both directions ([decision 12](../../documentation/design/architecture-decisions.md#12-a-merge-uses-each-last-common-program)). | A proof with two stores that both merge the same two versions. |
| a branch that loses no edit | `giulia load` moves a branch only to a program that has all its edits. | The same rule for a request of another store. |
| what a store keeps | `collect` keeps what the branches of its own store need ([store.md](../../documentation/package/server/store.md#what-collect-deletes)). | A record of what another store builds on. |
| a part of a program | A merge takes all edits since the last common program. | A way to take one function or one library. |
| a small number that stays | Two stores can give one number to two things, and a merge then gives one of them a new number. | A number that no merge changes. |

## 4. The model

The owner chose the model (decision 4). A program gets what a function already has, in the terms of the store:

| | A function | A program |
|---|---|---|
| a version, which never changes | a content, under its hash | a row of `programs` |
| the name of a version in each store | the hash | new: section 5.1 |
| what a version comes from | The content does not say it. | its origins: the parent, and the second program of a merge |
| the thing that has the versions | the thing, with its long number | a branch: a name that points to one version |
| who selects the version | a program | the store that has the branch |

```
the common ground    P0
Alice                P0 → A1 → MA = merge(A1, B1), with the decisions of Alice
Bob                  P0 → B1 → MB = merge(B1, A1), with the decisions of Bob
the common program   one more branch: P0 → ... → a version that both accept
```

- **MA and MB can differ.** Both are versions, and both stay. By the rule of decision 12, a difference that both persons keep gives one more
  conflict at the next merge, and then the decision holds. The probe of stage 1 runs this case.
- **Alice uses a program of Bob at any time.** She runs B1, she starts a branch from it, or she merges it. A version is complete, so it gives
  her the results that it gives Bob.
- **The common program is one more branch,** and no kind of its own.
- **A branch is the one part that moves.** A program selects the version of each function, and nothing above a program selects its version. So
  each branch has one store that moves it. A copy between two stores then never has a conflict. A conflict exists only inside a merge, and one
  store makes each merge.
- **A version has a fixed meaning, and a definition alone does not.** A content names the things that it uses, and the program selects their
  versions ([decision 2](../../documentation/design/architecture-decisions.md#2-the-program-is-in-a-database)). So the results of tests and the
  machine code belong to a version. A definition that goes into another program is an edit there, and that store checks and tests it.

## 5. The parts that are new

### 5.1 The name of a version

The name is a new part of a program, which is a row of `programs`. Two versions have one name exactly when they have the same things, the same
version of each part of each thing, and the same origins.

- **No number of the store is in the name.** The numbers of a program, of a text and of a slot differ between two stores.
- **The small number of a thing is in the name,** because it is a part of the thing
  ([decision 44](../../documentation/design/architecture-decisions.md#44-a-name-has-its-number-only-where-the-name-is-not-enough)). With the
  identifier of its store, it is equal in each store ([section 5.6](#56-the-identifier-of-a-store-and-the-small-numbers)).
- **The cost of a name follows the edit,** and not the size of the program.
- **`collect` joins programs.** The origins that a name was made from must stay true after it.

The plan of stage 1 decides the rest: which versions get a name, each one or each one that leaves the store; whether the key of a place is in
the name, which the files of git do not have; and the function that makes the name. Its design starts from the store.

### 5.2 The copy

A copy brings the versions that a store does not have from another store.

| Goes with a copy | Does not go |
|---|---|
| the things, and the versions of their parts | the answers of the compiler |
| the versions of the programs, with their origins | machine code, and the results of tests, until stage 4 |
| the branch of the other store, as a record | the numbers of the slots, of the texts and of the programs |

- **A copy only adds** (proposal 8). The store that gets a version makes its name again from the data, and refuses a version with another name.
- **The cost follows what is new.** The two stores compare names, and only the versions that are missing go.
- **The store that gets a version computes the rest at the first use,** as it does after a `giulia load` today.
- **A store gives only the branches that its person shares.** One person with two computers shares all of them.
- **The way** is the command `giulia` of the other store, which `ssh` starts on another computer (proposal 14). The answer is a stream of bytes
  with a form of its own, which has a number. So a file can carry it, and two stores of different forms can copy.
- **`collect` keeps** each version that another store also has, as it keeps the program of each commit of git. The version of each record
  alone is not enough: [the plan of stage 1](a-store-copies-the-versions-of-another-store.md#34-what-a-store-keeps) shows a merge that then
  starts from a wrong version.

### 5.3 The branch of another store, and the common program

A store records a branch of another store as the name of that store, the name of the branch, and the version that the last copy found. Only a
copy changes this record.

- **One person with two computers** needs no more. Each store has its own branches and the records of the other store.
- **A team** has a common program, in a store that each member reaches. A member asks this store to move the branch to a version (proposals 9
  and 10). The store copies the version, checks that it has all edits of the branch, compiles it and runs its tests. Then it moves the branch.
- **Two members ask at the same time.** One move passes. The other one is refused, because its version does not have the new edits. This member
  copies the new version, merges it and asks again.

### 5.4 The take

A take is an edit of my program (proposal 13). The names of the commands are a question of the plan.

```
Bob:    take wrap clamp from alice:main      # two definitions, without the rest of her program
Alice:  take from bob:main into library      # only the things that the branch `library` already has
```

- **It takes effect completely, or not at all,** and it runs the tests that it reaches, as each edit does.
- **A use of a thing that my program does not have** is in the answer, with the name of the thing. A take brings these things too on request.
- **The way back of a fix.** Alice changed a function of a library in her program. The second line gives the branch of the library this version,
  and no other thing of her program.
- **No conflict comes later.** Equal versions have one hash. So the next merge of the two programs finds the same version on both sides.
- **A take writes over my version of a thing.** The plan decides what a take does when my program also changed the thing.

### 5.5 The results and the trust

The key of machine code is a hash of its input, and two stores give one program the same bytes (decisions
[4](../../documentation/design/architecture-decisions.md#4-the-key-of-machine-code-is-the-hash-of-its-only-input) and
[81](../../documentation/design/architecture-decisions.md#81-a-seed-is-the-code-of-a-server-with-the-slots-of-the-store-that-wrote-it)). The result
of a test depends only on the code ([decision 14](../../documentation/design/architecture-decisions.md#14-a-test-result-depends-only-on-the-code)).
So a result of one store holds in another store. But the store that gets a result can not check it without the work that the result saves.

- **A store names the stores whose results it accepts.** For one person, these are the two stores. For a team, this is the store of the common
  program, which computed each result itself.
- **An answer of the compiler is a result too,** and it holds for one compiler.
- **A result of a store that is not named does not come in.**

### 5.6 The identifier of a store, and the small numbers

A store has an identifier, which is a new part of the store (proposal 15). Three parts of this roadmap use it:

| Use | Section |
|---|---|
| the small number of each thing that the store makes | this section |
| the record of a branch of another store | 5.3 |
| the stores whose results a store accepts | 5.5 |

The system never takes one thing for another one, because each thing has its long number, and each content uses only long numbers. The small
number is for the text that an agent reads and writes. Today a merge must change a small number when two stores used the same one:

```
today             Alice makes clamp → 413        Bob makes wrap → 413
                  after the merge of Alice, in her store:   clamp 413, wrap 414
                  after the merge of Bob, in his store:     wrap 413, clamp 414

with the store    Alice makes clamp → a·413      Bob makes wrap → b·413
                  after each merge, in both stores:         clamp a·413, wrap b·413
```

- **A number does not change after the thing is made.** So a merge of two stores with different identifiers has no work for the numbers.
- **The text follows the program, and not the store that shows it.** `giulia save` writes the text into git, so two stores must write the same
  files for one version. The rule has three cases:
  - A name stands without a number when one thing has the name. This is the normal case, and it does not change.
  - A name has the count, as in `wrap₄₁₃`, when more than one thing has the name.
  - A name also has the identifier of the store only when two things with one name have one count.
- **The form `a·413` is only the form of this example.** The form of the identifier in a text is a question of the plan, and it comes last.
- **Two stores with one identifier** keep the rule of today: the merge gives one of the two things a new number.

The plan of stage 1 decides the rest: how a store gets an identifier that no other store has, and what the things from before the identifier
get. A short random identifier can meet another one. The store that gives the first copy can also give the identifier, which is then the only
one in a family of stores.

## 6. The stages

The number of stages is fixed. A stage is done when its sentence *Done when* holds. Each stage is a new plan.

- [ ] **Stage 1: the copy of versions.** Sections 5.1, 5.2 and 5.6, and the record of section 5.3. It serves one person with two computers.
  *Plans:* [a store copies the versions of another store](a-store-copies-the-versions-of-another-store.md), approved by the owner on
  2026-12-20. It starts with a probe of the name of a version, and of two stores that both merge the same two versions.
  *Done when* two stores in two containers start from one program, make 100 random edits each, copy in both directions, and each one merges in
  its own way. Then each version has the same name and the same data in both stores, no copy changed what a store had, no merge gave a thing a
  new small number, each store runs a version of the other one with the same outcomes of the tests, the time of a copy follows what is new, and
  a merge finds its common versions after a `collect` in both stores.
- [ ] **Stage 2: the common program of a team.** Section 5.3: the branches that a store shares, and the request for a move.
  *Plans:* a new plan.
  *Done when* two members ask the store of the common program for a move at the same time. One move passes, and the other one passes after a
  copy and a merge. A version with a test that fails does not become the common program, and a member sees no branch that is not shared.
- [ ] **Stage 3: a part of a program.** Section 5.4.
  *Plans:* a new plan.
  *Done when* Bob takes two functions of Alice without the rest of her program, a take names each thing that is missing, a fix of a function of
  a library goes from a program into the branch of the library without another thing, and the next merge of the library into this program has
  no conflict.
- [ ] **Stage 4: the results go with a version.** Section 5.5.
  *Plans:* a new plan.
  *Done when* a store answers `giulia test` for a copied version without a compile and without a run of a test, after a copy from a store that
  it names. A store that it does not name gives it no result, and it refuses a block of machine code whose bytes do not have their hash.

## 7. The order

| Stage | Needs |
|---|---|
| 1 | step 6 of [the plan of the compiler](the-compiler-compiles-itself.md), after which the server in the language is the server of the agents. This is a choice and not a need: the name is a new form of the store, and two servers would need it two times. |
| 2 | stage 1 |
| 3 | stage 1 |
| 4 | stage 1, and for a team stage 2 |

Stages 2 and 3 do not need each other, so different agents can work on them at the same time.

[The roadmap of the system that is developed from within](the-system-and-its-programs-are-developed-from-within.md) makes the compiler, the server
and the tools branches of a store, in its stage 2. After that stage, a copy of this roadmap also carries the system between two computers.

## 8. Not in this roadmap

- **The public** (decision 6). Alice gives a library to persons that she does not know, and takes changes from them. This needs a place where a
  person finds a library, a proof of who made a version, and protection.
- **Live work.** The branch of Alice in the store of Bob follows her edits in seconds, without a command of Bob. The owner did not name it in
  decision 5.
- **Who made a version, when and why,** as data of a version. Git keeps these, and the store keeps no history
  ([decision 33](../../documentation/design/architecture-decisions.md#33-the-store-keeps-no-history)).
- **A long number of a program** (proposal 11).
- **A way from one form of a store to the next one.** Two stores of different forms can copy (section 5.2), but each store still needs this way
  for itself. No plan covers it.

## 9. Risks

- **The small numbers of two stores meet.** Today both stores count on from the common ground, so a new thing of Alice often has the number of
  a new thing of Bob, and a merge gives one of them a new number
  ([program.md](../../documentation/package/compiler/program.md#a-merge-and-an-edit-of-an-older-program)). Proposal 15 removes this cause: a
  number has the identifier of its store. Two stores with one identifier are the risk that stays, and the rule of today holds for them. The
  probe of stage 1 still runs two stores that both merge the same two versions, and it counts each conflict that no person made.
- **The function of the name can not change.** Another function gives each old version another name. So the name has the number of its form, and
  stage 1 fixes the function with a probe before a store shares its first version.
- **Two compilers.** A content that a newer compiler accepts can be an error in an older one. The store that gets the version says so at the
  first use.
- **A version that another store has does not go away.** A text that must not leave a store must not be in a version of a shared branch.
- **A copy brings code that can do all that the person can do.** A program calls C functions
  ([decision 35](../../documentation/design/architecture-decisions.md#35-a-c-function-has-a-slot-with-code-of-its-own)), and the safety level of
  a run limits no program. Inside a team, this is trust in persons. It is the reason why the public is not in this roadmap.
- **The first copy of a large program compiles all of it** in the store that gets it, until stage 4.
