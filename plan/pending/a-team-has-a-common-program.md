# A team has a common program

> **Status (2026-12-23):** approved by the owner on 2026-12-22, with its proposals 1 to 15 (section 2). Step 1, the probe, is done on 2026-12-22. Section 9 has its results. The owner
> approved its seven corrections on the same day, and sections 2 to 5 have them. Step 2, the git branch that follows, is done on 2026-12-23, and
> section 10 says how it is built and what it costs. Step 3, what the tests must show, is done on the same day, and section 11 says the same for it. It is the plan of stage 8 of [the roadmap](the-roadmap.md). Steps 1 to 3 need no other plan, and they help one store
> with many agents. Step 4 waits for step 4 of [the plan of stage 7](a-store-copies-the-versions-of-another-store.md), and step 5 for its step 5.

## 1. The goal

A team works on one program, and each member has a store on a computer of their own. This plan answers one question:

**Can the members move one common program without work for each other, so that it never gets worse, and a person can read it and its history at each
time?**

| What the owner asked for | What this plan gives | Step |
|---|---|---|
| "the person needs to be able to see the source code as a whole and a store is not visible for a person" | A branch declares a git branch, and the store commits each move there. `giulia branches` lists the branches. | 2 |
| the common program stays good, also when an agent on the same computer edits it | A branch declares what its tests must show before each move. | 3 |
| a member sees no branch that is not shared | A branch declares who can use it. | 4 |
| two members move the program at the same time, and nobody gets work | `giulia merge main team:main` asks the store of the team, which makes the merge | 5 |

**What occurs today.** `giulia set` and `giulia merge` first move the branch and then run the tests. When a test fails, the answer says so, and the branch
already has the fault. A program gets into git only when an agent runs `giulia save` and then `git commit`. So git can have an older program than the
store, and nothing says so. No command lists the branches of a store.

## 2. What is decided

The owner and the assistant made the design on 2026-12-22, one question at a time.

| | Decision | Source |
|---|---|---|
| A | **The store of the common program makes the merge.** A member asks for it, and gets work only for a conflict or for a test that fails. | the owner: "yes, the store of the common program makes the merge" |
| B | **The rule belongs to the branch.** Each command that moves the branch keeps it: an edit, a merge, a load, an instance, and a request of another store. | the owner: "yes, the rule belongs to the branch" |
| C | **The branch declares what must hold.** | the owner, to the question if all tests must pass or if nothing must get worse: "why not declare this on the branch?" |
| D | **The team agrees between persons on who reads a change. The store does not enforce it.** | the owner: "yes, the team agrees between persons, the store does not enforce it" |
| E | **The store commits each move to the git branch that the branch declares,** with the text of the request. The store keeps no history of its own. | the owner: "yes, the store commits each move to the declared git branch" |

These decisions of [the roadmap](the-roadmap.md) also bind this plan: a branch has one store that moves it (15), a copy moves no branch (19), and one store
reaches another one through its command `giulia`, with `ssh` for another computer (25). Decision A changes proposal 20 of the roadmap, in which the member
makes the merge and asks again.

All other choices are proposals of the assistant. The owner approved proposals 1 to 14 with the plan on 2026-12-22, and proposal 15 on the same day.
The owner also approved the seven corrections of the probe on 2026-12-22 ([section 9.4](#94-what-the-results-mean-for-the-next-steps)). Sections 2 to 5 have them.

| | Proposal | Rejected |
|---|---|---|
| 1 | **A branch has settings,** which `giulia branch-settings` shows and changes. No setting has a value that somebody did not choose, and a branch without settings works as today. Only a command in the store of the branch changes them. | One command for each setting. Also rejected: a setting that comes with a name such as `main`. |
| 2 | **The setting `tests` has two values.** `no-worse`: each test that passed before passes, each new test passes, and no definition has a new error. `all-pass`: each test passes, and there is no error. | Only `all-pass`. A new version of a C library on the computer of the team can then stop each member. Also rejected: a function of the program that decides. A fault in it closes the branch, and nothing needs it now. |
| 3 | **"Before" means the old version, tested now.** The server runs only the tests that do not pass in the new version, and only these, in the old version too. This run takes no kept result (correction 6 of the probe). It compares by the thing, and not by the name, so a renamed test is the same test. | The result that the old version had at its own move. A new library changes the result, and the member did not. |
| 4 | **A test that goes away stops no move, but the answer and the commit name it.** | A refusal. A definition and its tests often go together. Also rejected: no word about it, because an agent can delete a test to make its edit pass. |
| 5 | **One move at a time for each branch with the setting `tests` or `git`.** The requests wait at a lock file, which Linux gives free when a process ends. | Each request tests alone, and starts again when another one was faster, as a merge does today. A request with slow tests then never ends. Also rejected: a test of many requests together. One bad edit then stops the good ones. |
| 6 | **The commit comes after the move, from a list in the store.** The move and the entry of the list are one transaction. A commit is on the disk before the list loses its entry (correction 5 of the probe). | The commit first. A crash then leaves a commit of a version that the branch does not have. Also rejected: no list. A crash between the two loses the text of the member. |
| 7 | **The store writes with `git fast-import` into the repository,** without a folder of files. It refuses a git branch that a folder has open. | `giulia save` into a folder, and `git commit`. The folder is a place where a person changes files, and the save is then refused. |
| 8 | **The author of a commit is the member who asked,** with the name and the address from the settings of git on their computer. The committer is the store. | Only the store. `git blame` then names nobody. |
| 9 | **When a branch has a git branch, only the store commits to its files.** A commit of another writer stops the commits, and not the moves. The answer and `giulia branches` say so. | A refusal of the move. A commit of one person then stops the team. |
| 10 | **The setting `shared` has two values.** `read`: other stores can copy the branch. `write`: they can also ask for a move. Without it, no other store sees the branch, because a version that another store has can not come back. | Each branch is shared, and a setting hides it. An agent then gives its half-done work away without a decision. |
| 11 | **One person with two computers copies all branches with `giulia copy <store> --all`.** The option is a word of the command line that `ssh` starts, so an account with a fixed command does not have it. | A setting for each branch on both computers. Also rejected: the option as a part of the request. A member can then ask for hidden branches. |
| 12 | **A member can make a branch in the store of the team,** when this store allows it. The computers of two members often can not reach each other, so they show their work to each other there. | Only the store of the team makes branches. Each member then needs a person at that computer. |
| 13 | **The options of `merge` go with the request:** the text that decides a conflict, the things to remove, and the options of [a small merge](a-merge-brings-single-definitions.md). | A command of its own, such as `propose`. It does what `merge` does, with a second set of rules. |
| 14 | **Only the server in the language gets this plan.** | Both servers. The server in Julia goes away. |
| 15 | **A copy gives the data of a version only when a shared branch was made from it.** Of each other version that stage 7 sends, it gives only the name and the origins (section 3.5). | All versions that two other stores have, as stage 7 sends them. A member then gets half-done work of another member. Also rejected: no word about such a version. A merge then starts from a wrong version and does not know it. |

## 3. The design

### 3.1 The things and their new fields

The design starts from the store. The text of a command comes last (section 3.7).

| Thing | New field | Where it is in the store |
|---|---|---|
| a branch | what its tests must show: nothing, `no-worse` or `all-pass` | a row of a new table `branch_settings`, which names the branch by its number |
| a branch | the git branch that follows it: a repository, a branch, and a folder in it | rows of the same table |
| a branch | who can use it: only this store, `read` or `write` | a row of the same table |
| a branch | the other store that asked to make it, if one did | a row of the same table |
| the store | if another store can make a branch here | a row of the same table, with the number 0 for the store itself |
| a version that waits for its tests | the branch and the version | a new table `candidates` |
| a commit that waits | the branch, the version, the author, the time, the text, and the parent in git | a new table `waiting_commits` |

The tables that exist do not change ([the four rules](a-store-takes-a-new-version-of-giulia.md#2-what-is-decided)). A server that is older than this plan skips the settings, so it
moves a branch without its tests. A team therefore uses one version of Giulia for the store of its common program.

**New mechanisms** that this plan adds:

1. A version is in the store, and its tests run, before a branch has it.
2. A lock for each branch with the setting `tests` or `git`.
3. A list of commits that wait.
4. A request that brings versions into the store of the other side, and moves a branch there.

### 3.2 A move

```
giulia merge agent-a main --message "round prices up, as the tax law says"

1  take the lock of the branch main
2  merge into the newest version of main           a candidate, which no branch has
3  compile it, and run the tests that it reaches
4  the setting `tests` holds:   move main, and add the commit to the list, in one transaction
   it does not hold:            refuse; main stays
5  make the commits of the list
6  give the lock free, and answer
```

- **Each way to move a branch does this:** `set`, `delete`, `bind`, `rename`, `move`, `merge`, `load`, and an instance whose code edits the program. Today
  `move_branch!` is the one function that moves a branch ([OpenProgram.gl](../../server/OpenProgram.gl)).
- **A branch without the setting `tests`** moves first and runs its tests after it, as today.
- **`collect` keeps a candidate** as it keeps the version of a branch. A request that gets the lock deletes the candidates that a crash left, because no
  other request of this branch runs.
- **A program that runs from the branch** gets an edit only after the tests, because it follows the branch.
- **A refusal has the answer of an edit:** the tests with their problems, the errors, and the setting that did not hold. The agent then merges `main` into its
  own branch. It has the same fault there, and `giulia explain` works.

**The setting `no-worse`, for each test that does not pass in the candidate:**

| The test in the version before | What occurs |
|---|---|
| passes | refused |
| does not pass | no refusal; the answer has it under `failed_before` |
| is not there, or was no test | refused: a new test must pass |

**The run in the version before takes no kept result.** A test near the limit of the time can pass at a quiet moment, and get `time_over` beside other work. When both
versions run now, such a test refuses no good edit with `no-worse`.

The same table holds for an error of a definition. When each test passes and there is no error, the version before is not looked at.

### 3.3 The git branch that follows

```
giulia branch-settings main git=/srv/shop.git:main:program

store:   P1 ───→ P2 ───→ P3               each move of main
git:     c1 ───→ c2 ───→ c3               one commit for each move

commit c3
Author:  Bob <bob@example.com>
         round prices up, as the tax law says

         from: bob:main
         changed: compute_price(Int), test_compute_price()
         failed before: test_open_file()
```

- **The files are those of `giulia save`,** in the folder that the setting names. Other files of the repository, such as a text of a person, stay as they are.
- **The first commit** has the whole program. When the git branch has a program already, the branch of the store must have all its edits. Otherwise the setting
  is refused, and the agent uses `load` and `merge` first.
- **Without `--message`,** the first line names the source of a merge, or the command, and the definitions that changed.
- **The parent of a commit** is the newest commit of the git branch. When a person changed only other files there, the store goes on from this commit.
- **When another writer changed the files of the program,** the commits wait. The reason is in the answer of each move and in `giulia branches`. An agent brings
  the change in with `load` and `merge`, and the commits then go on.
- **A crash loses no commit.** The list keeps each commit until git has it. The next move of the branch and the next start of the server go on with the list. A
  second try gives the same commit, because its parent, its time and its text are in the list. The parent goes into the list before git starts.
- **When git refuses a second try, the store first looks if the git branch has the commit already.** Another writer can have a commit on top of it. Only when the
  branch does not have it, the store takes the newest commit as the new parent.
- **The text for git starts with `feature done` and ends with `done`.** So git makes no commit from a text that ends too early.
- **A stop of the server does not stop git.** Git reads the text to its end, or it finds that the text ends too early. It leaves no lock file in both cases.
- **A loss of power loses no commit.** The store writes its log to the disk before git starts. Git runs with `core.fsync=all`. After it, the store writes the folder
  of the git branch to the disk, and then the entry leaves the list.
- **The table `commits`** gets a row for each commit, so `load` of this commit finds the version that the store has.
- **The store pushes nothing.** The team lets git send the commits to another place, for example with the hook `reference-transaction`.

**A first test** of this way ran on 2026-12-22, before the plan was approved. It used git 2.53 with a program of 9,900 functions in 300 files, at a load of about 24:

| | Result |
|---|---|
| the first commit, with 660 kB | 22 ms |
| a commit after an edit of one function, median of 100 | 2.5 ms |
| the same, when the file `numbers` changes too, median of 30 | 15 ms |
| the same commit two times | one commit |
| a commit on an old parent | git refuses it, and the branch stays |
| a git branch that a folder has open | The folder then shows its files as changed. So the store refuses such a branch (proposal 7). |
| a hook that sends each commit to a second repository | works |
| 300 commits, each with a kill of git at a random time, and then a second try | 300 good commits. **13 kills left a lock file of git, and it must go away before the second try.** |

**A lock file of git** stays after a crash of the computer or a kill of git. Its name is `refs/heads/<branch>.lock` or `HEAD.lock`, and nothing in it says whose it is.

- **The store deletes it when it is older than the last start of the computer,** and the repository is on a disk of this computer. No process of that time runs.
- **Each other lock file stays,** because another git can hold it. The commits wait, and `giulia branches` names the file.

### 3.4 What a person sees

- **The common program** is in git after each move, with its history. A person reads it on a web page of git.
- **The work of an agent** is there too, when its branch has the setting `git`.
- **`giulia branches`** lists each branch of the store: its version, its settings, the number of its tests that do not pass, its newest commit, and the commits
  that wait, with the reason and the name of a lock file.

### 3.5 The branches that a store shares

| | Alice copies from the store of the team | Alice asks for a move there |
|---|---|---|
| a branch without `shared` | she does not see its name | refused, with the words for a branch that does not exist |
| `shared=read` | yes | refused |
| `shared=write` | yes | yes |

- **The data of a version goes with a copy only when a shared branch was made from it** (proposal 15). With three stores, the stream of stage 7 also has versions that
  two other stores have, because a merge can start from them. Of such a version, a member gets the name, which is a hash, and the names of its origins. So each store
  knows the right start of each merge.
- **When the data of the start is missing,** the merge is refused. The answer names the version and the stores that have it.
- **A version of a refused request** stays in the store of the team, and no other member gets its data.

**A model tested this rule** on 2026-12-22. It is [the model of stage 7](../../probe/two-stores-model.jl) with hidden branches and with requests
for a move. The table has 10,000 histories with three stores for each rule:

| What a copy gives | Merges | Wrong starts | Versions that a member got and nobody shared | Merges without the data of their start |
|---|---|---|---|---|
| all versions, as in stage 7 | 187,742 | 0 | 4,542 | 0 |
| nothing about the versions that are not shared | 187,746 | 10 | 0 | the store does not know it |
| **the name of each version, and the data by the rule** | 187,750 | 0 | 0 | 26 |

With four stores, the last row has 0 wrong starts, 0 such versions, and 48 of 177,933 merges without the data. A new copy from each store then brings it in 13 of the 26 cases,
and in 33 of the 48. These numbers are for versions that only one store makes. When two stores make the same version, the wrong starts that stage 7 already has stay.

- **`ssh` is the border, and not the setting.** A person with a full account on the computer can read the folder of the store. An account of a member gets a fixed
  command in the file `authorized_keys` of `ssh`, which is `giulia give`. The setup guide shows the line.
- **A branch that another store made** has `shared=write` and no other setting. Each member can delete such a branch, and no other one.

### 3.6 The request for a move

```
bob     giulia merge main team:main --message "round prices up, as the tax law says"

        ssh team …/giulia give
        1  a copy from team, as in stage 7               now the store of Bob knows each version that team has
        2  the versions that team does not have, and the request
        3  team makes each name again, and writes the versions
        4  team does what `merge` does (section 3.2)
        5  the answer of the merge, and the new version of main

        the store of Bob moves its record team:main
bob     giulia merge team:main main                      his own branch gets the result, when he wants it
```

- **The source is each branch that the store of Bob knows.** So Alice can ask for the move of `bob:main` after she read it. This is the check of decision D:
  `giulia compare team:main bob:main`, and then `giulia merge bob:main team:main`.
- **Two members at the same time:** the second request waits at the lock, and the store merges it into the result of the first one.
- **A conflict** gives the answer of a merge, with both texts. Bob sends the text that holds with the next request, as with each merge.
- **When the connection ends before the answer,** Bob asks again. If the move took effect, the branch has all his edits, and the answer says so.
- **The versions of a refused request stay in the table `known`** of stage 7, so the next request does not send them again.
- **A new branch:** `giulia branch team:bob-prices main` sends the version of `main` in the same way.

### 3.7 The commands

| Command | What it does |
|---|---|
| `giulia branches` | lists the branches of the store (section 3.4) |
| `giulia branch-settings <branch> [<setting>=<value>...]` | shows the settings of a branch, or changes them: `tests=no-worse`, `tests=all-pass`, `git=<repository>:<branch>:<folder>`, `shared=read`, `shared=write`; an empty value takes a setting away |
| `giulia store-settings [new-branches=yes]` | shows or changes if other stores can make a branch here |
| … `--message <text>` | the text of the commit, for each command that moves a branch. Without a git branch, the text goes nowhere, and the answer has no field `commit`. |
| `giulia merge <from> <store>:<branch>` | asks the other store for a move |
| `giulia branch <store>:<new branch> <branch>` | asks the other store to make a branch |
| `giulia delete-branch <store>:<branch>` | asks the other store to delete a branch that another store made |
| `giulia copy <store> --all` | copies the branches that are not shared too |

`giulia give` of stage 7 reads one request. A copy is its first kind, and this plan adds three: a merge, a new branch, and a branch that goes away.

### 3.8 What it covers, and its limits

| Case | How |
|---|---|
| ten agents on one computer with a common `main` | `tests=no-worse`, without a second store |
| a person who wants to read the program of now | `git=…`, and a web page of git |
| two members who edit two functions at the same time | both moves pass, and nobody has work |
| a member who shows half-done work | `giulia branch team:bob-prices main` |
| a second person who reads a change first | that person asks for the move (decision D) |
| a new C library breaks a test | `no-worse`: the others work on, and each commit names the test |

These limits stay:

- **Only the tests guard the program.** Two edits without a conflict can give a wrong program together. When no test reaches it, nobody knows.
- **With `no-worse`, a failed test protects nothing,** until somebody repairs it. `giulia branches` shows the number of these tests.
- **A git commit has one parent.** A person sees the move of Bob in git, and not the edits that he made on the way.
- **The branch `server`** needs more than its tests (section 6 of [the plan of the compiler](the-compiler-compiles-itself.md)). Its two other conditions stay
  in that plan.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the design stops the plan
and asks the owner.

- [x] **Step 1: the probe.** Done on 2026-12-22 ([section 9](#9-the-results-of-the-probe)). It changes no server. It has three parts, in the folder `probe/`.
  1. *Git.* A program of 10,000 functions of a real store goes into a repository with `git fast-import`, for 1,000 edits. Kill git, and kill the process that
     started it, at random times. Then go on from the list. Compare the program of each commit with the version of the store.
  2. *Tests with two outcomes.* Run each test of the programs of this repository 200 times, half of them beside other work. Count the tests that do not always
     have the same outcome. Such a test refuses good edits.
  3. *The time of a move.* With the commands of today, measure the merge and the tests of 10 requests, one after the other, in a program of 10,000 functions. This
     is the time that the last one of 10 members waits.

  *Done when* the plan has the numbers, and the owner saw what the probe found. The probe stops the plan when a history of git is wrong after a second try, or when
  a test of part 2 has two outcomes for a reason that is not in the test.
- [x] **Step 2: the git branch that follows.** Done on 2026-12-23 ([section 10](#10-how-step-2-is-built)). Section 3.3, the setting `git`, the lock, the list of commits, `--message`, `giulia branch-settings` and
  `giulia branches`. It comes first, because it answers the main concern of the owner.
  *Done when* 16 agents edit one branch at the same time, and git has one commit for each move, in the order of the moves, with its text. `giulia load` of each commit
  gives the version that the store had. Kills at random times lose no commit and make none two times, also a kill of git that leaves a lock file,
  a text for git that ends too early, and a commit of another writer between two tries. A commit of another writer to the files of the program stops the commits, and they go
  on after `load` and `merge`.
- [x] **Step 3: what the tests must show.** Done on 2026-12-23 ([section 11](#11-how-step-3-is-built)). Section 3.2: the candidates, `no-worse`, `all-pass`, and `collect`.
  *Done when* each command that moves a branch has a test with an edit that passes and with one that is refused, for both values. Each row of the table of section 3.2
  has a test, for a test and for an error. A refused edit changes nothing that a command shows. A crash between any two lines of section 3.2 leaves the branch at the
  version before or at the version after.
- [ ] **Step 4: the branches that a store shares.** Section 3.5: `shared`, `giulia copy --all`, and the fixed command of `ssh` in the setup guide.
  The model of proposal 15 goes into the probe of stage 7.
  *Done when* a store with shared and hidden branches gives another store no name of a hidden branch, and no data of a version from which no shared branch was made. With
  three stores, each merge starts from the right version, or it is refused with the name of the version. `--all` gives all branches, and an account with the fixed command
  does not get them.
  *Needs* step 4 of [the plan of stage 7](a-store-copies-the-versions-of-another-store.md).
- [ ] **Step 5: the request for a move.** Section 3.6: a merge, a new branch and a deleted branch in another store.
  *Done when* two members ask for a move at the same time, and both moves pass without work of a member. With a conflict, the second one gets both texts, and passes after
  the decision. A version with a new failed test does not become the common program. Alice reads the version of Bob and asks for its move. A connection that ends at a
  random time leaves both stores in a state from which the same command works.
  *Needs* step 5 of the plan of stage 7.
- [ ] **Step 6: the proof and the measures.** Section 5, and the documents.
  *Done when* the comparison `moves` has no difference in 10,000 random moves, the sentence of step 5 holds with three stores in three containers, and the measures hold.

## 5. The proof and the measures

**The proof.** A new random comparison `moves` ([testing-guide.md](../../documentation/guide/testing-guide.md#the-random-comparisons)). Some agents, and from step 5 on some
stores, make random edits and move one common branch at the same time. Some edits break a test, some have a conflict, and a C library changes at random times. Kills
leave lock files and texts that end too early, and another writer makes commits between two tries. After each
move, four things must hold:

1. the branch has all edits of each move that passed;
2. each test that passed before the move passes after it, unless the library changed;
3. git has one commit for each move, and its program is the version of the store;
4. a refused request gives the reason that a second description of the rules in the test gives.

**The measures.** The limits are proposals of the assistant. Each time is the median of 20 runs on a machine with a load below 2, with a program of 10,000 functions.

| | Measure | Limit |
|---|---|---|
| 1 | the time that a commit adds to a move | 60 ms |
| 2 | the time that `no-worse` adds to a merge, when each test passes | 10 ms |
| 3 | ten merges at the same time into one branch, each with one function and one test: the last answer | 15 times one merge alone |
| 4 | a request for a move from another store, between two folders | 300 ms more than the same merge in one store |
| 5 | edits that a move lost | 0 |
| 6 | moves without a commit after the last request, with kills | 0 |
| 7 | moves that made a test fail that passed before | 0 |
| 8 | tests of the programs of this repository with two outcomes in 200 runs | 0, as in step 1 |
| 9 | names of hidden branches, and data of versions that nobody shared, that another store got | 0 |

If a limit does not hold, the report names the cause. The owner then decides how to continue.

## 6. What changes in other plans and documents

- **[The roadmap](the-roadmap.md):** since 2026-12-22, proposal 20 has decision A, and proposal 21 decisions B, C and E. Section 5.8 and the "Done when" of stage 8 have the
  merge in the store of the team. Section 7 says that only steps 4 to 6 of stage 8 need stage 7.
- **[The plan of stage 7](a-store-copies-the-versions-of-another-store.md):** its command `giulia give` gets three more kinds of a request. A copy gives only the shared
  branches when step 4 of this plan is done. Proposal 15 answers its question which versions an answer can have.
- **Decision [70](../../documentation/design/architecture-decisions.md#70-git-has-the-program-as-text-with-the-numbers)** stays: git has the text. New is who writes it.
  Decision [33](../../documentation/design/architecture-decisions.md#33-the-store-keeps-no-history) stays: the store keeps no history.
- **The documents:** [git.md](../../documentation/package/server/git.md), [store.md](../../documentation/package/server/store.md),
  [server.md](../../documentation/package/server/server.md), [command-reference.md](../../documentation/guide/command-reference.md),
  [setup-guide.md](../../documentation/guide/setup-guide.md), and new decisions.

## 7. Risks

- **A slow edit stops the others.** One edit that reaches each test holds the lock until the tests end. Measure 3 has only small edits. With ten edits that
  each reach 1,000 tests, the last member waits 1 to 5 s (section 9.3).
- **A test with two outcomes** refuses a good edit, and a second try passes. Members then learn to try again, and they do not look at the cause.
- **A text that goes to git can not come back.** With the setting `git`, each edit of a branch goes there, also one with a secret in it.
- **Many commits.** An agent makes hundreds of edits in a day, so its branch gives hundreds of commits. Each commit makes about five small files in the repository, until
  `git gc` joins them.
- **The code of a member runs on the computer of the team,** because its tests run there. A test can call each C function. This is trust in persons (decision 17 of the roadmap).
- **Two clocks.** The time of a commit is that of the store of the team.
- **Other plans change the same files.** Stages 7 and 9 change the store, the merge and `collect`.

## 8. Not in this plan

- **Persons, accounts and rights,** and a request that waits for the yes of a person (decision D). They belong to the public.
- **A push to another place.** Git does it (section 3.3).
- **A change that a person makes in git, as a move without a command.** `giulia load` and `giulia merge` stay the way back.
- **A message to the members** when the common program moves. A member copies when they want the newest version.
- **A condition that is a function of the program.**
- **The results of the store of the team in the store of a member.** This is stage 10, which has [a plan of its own](the-test-results-go-with-a-version.md).


## 9. The results of the probe

Step 1 ran on 2026-12-22, parts 1 and 2 with `main` b1cddcc and part 3 with 7d50d33, on a machine with an AMD Ryzen AI MAX+ 395 with 32 processors, a disk with ext4, and git 2.53. **No stop condition of step 1 holds:**

| Stop condition of step 1 | What the probe found |
|---|---|
| a history of git is wrong after a second try | does not hold. 6,726 commits with 5,434 kills are right, and each one has the program that the store has. |
| a test has two outcomes for a reason that is not in the test | does not hold. Each of 2,974 tests had the same outcome in 200 runs. |

### 9.1 Git after a crash

[probe/git-after-a-kill.jl](../../probe/git-after-a-kill.jl) makes the commits of section 3.3, with a list, a recorded parent and a second try. Four stores of the server in the language have a program of
10,000 functions in 303 files, and 1,117 random edits together. A half of the edits change a text. The others are merges, new functions, moves, deletions and new names.

| 24 runs with two processors for each | |
|---|---|
| commits | 6,726 |
| kills of git, at a random time | 1,406 |
| kills of git, at the moment when it has a lock file | 1,336 |
| kills of the process that started git, which does not end this git | 1,348 |
| kills of both | 1,344 |
| commits that another writer made at random times, to a file outside of the program | 644 |
| commits with another text, author, time, order or file than the list | **0** |
| commits for which `giulia load` finds another version than the store had | **0** |
| repositories with a fault that `git fsck --full --strict` finds | **0** |

24 more runs with one processor for each had 5,642 kills, and also no wrong commit.

- **The second try must know the commits of another writer.** When a person commits another file on top of a commit of the store, git refuses the second try. The store must then see that the
  branch has its commit already, or it makes the commit two times. This was so 162 times.
- **A kill of git can leave a lock file, and not only a crash of the computer.** 279 of the second tries found one. It had to go away before git worked again.
- **A kill of the process that started git leaves no lock file,** when git goes on. This was tested apart in 8 of the runs: 75 lock files after a kill of git, and none after 450 kills of the starter alone.
- **A lock file does not say whose it is.** 279 of 280 were empty. Two names occurred: `refs/heads/main.lock`, and 5 times `HEAD.lock`.
- **1,964 files with the name `tmp_pack_*` stayed.** They change nothing. `git gc` deleted them when they were three weeks old.

**Each place where git can end.** One commit is made by two processes of git with 734 system calls. A place is a kind of call and its number in a process, for example the third `write`, which gives 484 places. Git died one time at each
place, before the call. Each second try gave the right commit.

| What the branch had after the kill | Kills |
|---|---|
| the commit before | 340 |
| the new commit | 8 |
| the new commit, because only the second process of git died, and git went on without it | 136 |

28 of the 484 kills left a lock file, and 16 of them had the name of the new commit in it.

**A text that ends too early.** A starter that dies can give git only the first part of a text. This did not occur in the runs above, because the texts are small. So the probe cut the text of a commit at 497 places:

| The text for git | wrong commits | no commit | right commits |
|---|---|---|---|
| with the commands `feature done` and `done` | **0** | 496 | 1 |
| without them | **5** | 489 | 3 |

A wrong commit had only some of the files of the version, and git ended with the exit code 0. With `done`, git ends with an error and leaves a file `fast_import_crash_*` in the repository.

**A loss of power.** The probe read the system calls, and did not test a real loss of power.

| | What is on the disk for sure when git or the store answers |
|---|---|
| git with its own settings | not the objects and not the branch |
| git with `core.fsync=all` | the objects and the content of the branch, but not the name of its file in its folder |
| the store | the code texts. The store writes its log to the disk 10 s after a change ([Keeper.gl](../../server/Keeper.gl)). |

So two things can go wrong. The list loses an entry whose commit git then loses too. Or the store loses the moves of the last 10 s, and git has their commits.

**The time of a commit.** 275 commits of one of the four stores went into a new repository, one after the other. Other work used 1 processor.

| Time of a commit in ms | git with its own settings | with `core.fsync=all` | and the folder of the branch goes to the disk too |
|---|---|---|---|
| the first commit, with the whole program | 36.0 | 34.5 | 34.1 |
| the 274 others, median | 2.9 | 5.5 | **6.0** |
| those of them that change the file `numbers`, median | 25.3 | 28.7 | 29.3 |
| the largest of the 274 | 30.3 | 31.0 | 40.4 |

- **The store writes its log to the disk in 0.5 ms,** the median of 100 writes with 100 kB each. The largest took 5.4 ms. The read of the parent takes 0.5 ms.
- **So a commit that no loss of power can take away stays below the 60 ms of measure 1,** also with the largest numbers of all three parts, which are 46 ms together.
- **The 275 commits made 1,762 files with 19 MB in the repository.** `git gc` made 6 files with 1 MB of them in 0.2 s.

### 9.2 Tests with two outcomes

[probe/tests-with-two-outcomes.jl](../../probe/tests-with-two-outcomes.jl) took each program with a test that the test files of this repository give to a server: 420 programs from 29 test files, and 377 of them have all
2,974 different tests. The other 12 test files run no test of a program. Each test ran 100 times alone, and 100 times beside two endless loops for each processor. The store kept no result between two runs.

| Outcome | Tests | with another outcome in one of the 200 runs |
|---|---|---|
| `passed` | 2,293 | 0 |
| `failed` | 505 | 0 |
| `stopped` | 47 | 0 |
| `stack_full` | 18 | 0 |
| `time_over` | 10 | 0 |
| `crashed` | 1 | 0 |
| `stack_full`, in one program of [TestRunTest.jl](../../test/TestRunTest.jl), with the setting of its test file | 100 | 0 |

- **A setting of the compiler changes the outcome of an endless recursion, and chance does not.** With the normal settings, the compiler makes a loop of `f(x) = f(x + 1) + x`, and the test ends with `time_over` after 1 s. A recursion that
  can not be a loop ends with `stack_full`. The program of `TestRunTest` has 100 such tests. Its test file has the setting `copy limit=0`, with which the stack becomes full in each run. 10 of the tests also ran in the server with the normal
  settings, 200 times each, and each run gave `time_over`. The store keeps neither of the two outcomes.
- **24 of the programs name a C function,** and their tests also had one outcome.
- **132 more functions have a name that starts with `test`, and no server runs them.** 111 of them reach code with an error, 13 have no method, and 8 are lines in a text.
- **The programs of this repository are small,** and their tests check the language. The probe says nothing about the tests of an editor, or about a program that reads a file or a clock.

**A test near the limit of the time can have two outcomes.** A test has 1 s of processor time. The probe made 13 tests that need a known part of it, and ran each one 10 times alone and 10 times beside
other work.

| The part of the limit that the test needs | alone | beside other work |
|---|---|---|
| 50 % to 90 % | `passed` | `passed` |
| 95 % | `passed` | **`time_over`** |
| 100 % to 110 % | `time_over` | `time_over` |

With other work, the same loop needs more processor time. No test of this repository is so near to the limit, so the stop condition does not hold.

### 9.3 The time of a move

[probe/move-times.jl](../../probe/move-times.jl) ran with `main` 7d50d33, 8 processors, and less than 2 processors of other work. A program has 10,000 functions, and 1,000 of them are tests. Ten
branches edit one function each, `main` gets an edit too, and then ten `giulia merge` run one after the other. Each row has 10 such rounds after a first one that does not count.

| What the edit of a member reaches | A merge compiles | A merge runs | One merge, median and largest | The last of the ten waits, median and range |
|---|---|---|---|---|
| one test | nothing | no test | 19 ms, 55 ms | **219 ms**, 212 to 235 ms |
| all 1,000 tests, through another function | nothing | 1,000 tests | 102 ms, 117 ms | **1.0 s**, 0.9 to 1.0 s |
| all 1,000 tests, and each one has a copy of the function in its machine code | 1,000 functions | 1,000 tests | 549 ms, 772 ms | **5.1 s**, 5.0 to 6.1 s |

- **The last member waits 9.3 to 11.4 times as long as one merge takes.** The first row has the largest number.
- **Two runs of the third row do not count,** because other work used 5 processors. The last member waited 5.9 s in both.
- **In the first row, no test runs again,** because the store has the result from the branch of the member.
- **The tests of this program do almost nothing.** 1,000 of them take about 80 ms. The tests of a real program add their own time to each merge, and the last member waits for ten times of it.
- **The edit that a member first makes in their own branch** takes longer than the merge: 324, 450 and 831 ms, the medians of the three rows.

### 9.4 What the results mean for the next steps

The corrections were proposals of the assistant. The owner approved all seven on 2026-12-22, and sections 2 to 5 have them. In this section, "section 3.3", "proposal 3" and
"measure 3" are the texts from before the corrections.

| | Correction | Step | Reason |
|---|---|---|---|
| 1 | **The text for git starts with `feature done` and ends with `done`.** Git then makes no commit from a text that ends too early. | 2 | 9.1. Without them, 5 of 497 cut texts gave a commit without some of its files, and git reported no fault. |
| 2 | **When git refuses a second try, the store first looks if the git branch has its commit already.** Only then it takes the newest commit as the new parent. The list gets the parent before git starts. | 2 | 9.1. 162 times, another writer made a commit on top of the commit of the store before the second try. The rules of section 3.3 would make the commit two times. |
| 3 | **The store deletes a lock file of git only when it is older than the last start of the computer,** and the repository is on a disk of this computer. No process of that time runs. Each other lock file stays, and `giulia branches` names it. The files are `refs/heads/<branch>.lock` and `HEAD.lock`. | 2 | 9.1. Section 3.3 says that only a crash of the computer leaves such a file, but a kill of git does it too. Rejected: delete each file that git finds. Another git can hold it. Also rejected: read whose it is. 279 of 280 were empty. |
| 4 | **A stop of the server does not stop git.** Git reads the text to its end, or it finds that the text ends too early, and it leaves no lock file. | 2 | 9.1. No lock file came after 450 kills of the starter alone. |
| 5 | **A commit is on the disk before the list loses its entry.** The store writes its log to the disk before git starts. Git runs with `core.fsync=all`. After it, the store writes the folder of the git branch to the disk. | 2 | 9.1. Without this, a loss of power can lose a commit that the list no longer has, or git has a commit of a move that the store lost. All of it takes about 4 ms more for a commit. |
| 6 | **The run in the version before takes no kept result.** Proposal 3 says "tested now", but the store has the result `passed` of the old version. | 3 | 9.2. A test near the limit of the time passed at a quiet moment, and gets `time_over` beside other work. With the kept result, `no-worse` refuses a good edit. When both versions run now, the test passes in neither of them, and `no-worse` refuses nothing. `all-pass` still refuses it. |
| 7 | **The limit of measure 3 is 15 times one merge alone,** and not 12 times. | 6 | 9.3. The commands of today take 11.4 times already, without a lock and without a commit. |

**What this means for each step:**

- **Step 2** can start. The list, the recorded parent and the second try of section 3.3 work. It has corrections 1 to 5, and its tests need a kill of git with a lock file, a cut text,
  and another writer between two tries.
- **Step 3** can use the results of the tests as they are. Measure 8 of section 5 has its limit, 0, so the owner has no decision to make about it. The store keeps only the outcomes `passed` and `failed`, and no result of a
  test that reaches a C function without the pure declaration. So all other tests run again at each move, also when the edit does not reach them. It has
  correction 6. The tests run while the branch has its lock, so ten small edits need 0.2 s, and ten edits that reach 1,000 tests need 1 to 5 s. Proposal 5, one move at a time, can stay.
- **Step 4** does not change.
- **Step 5** gets the times of section 9.3 for each member who waits, and the time of the connection. One thing is new there: the results of the tests do not go with a version before stage 10. So the
  store of the team compiles the edit and runs its tests, also in the case of the first row.
- **Step 6** has the corrected limit of measure 3. Its proof `moves` also has the three cases that step 2 tests: a lock file, a cut text, and another writer between two tries. Measure 1 has much
  room: the commit, the log and the read of the parent take 7 ms together, and the limit is 60 ms.

## 10. How step 2 is built

Step 2 started on 2026-12-22, with the word of the owner. Its branch has the branch `two-kinds-of-tables` in it, because the settings name a branch by its number, and only that
branch gives numbers to the branches. So step 2 lands after it. All that this section adds to section 3.3 is a choice of the assistant.

### 10.1 The tables

Somebody made this data, so the tables only grow. The start of a server makes each of these tables that a store does not have. An older server that skips them makes no commits. The next
commit of a newer server then has all edits of the time between.

| Table | A row | An older server that skips it |
|---|---|---|
| `branch_settings` | a setting of a branch, by the number of the branch: a name and a value | moves the branch without the setting |
| `git_branches` | the newest commit of the git branch that the store made or went on from, and the reason why commits wait, or "" | makes no commit |
| `waiting_commits` | a commit that git does not have yet: the branch, the version, the author, the time, the text, and the newest commit of the git branch when a try started | keeps the row |

Each version in `waiting_commits` also has a row in `kept`, so `collect` keeps it, also the one of an older server.

### 10.2 A move of a branch with a git branch

1. Take the lock of the branch, which is a file in the folder `moves`. Read the store again, and make the edit or the merge in the newest version.
2. Move the branch, and add the entry to the list, in one transaction. `move_branch!` does both, so no command can forget the entry. The answer without the commit and the tests comes in the
   same transaction.
3. Make the commits of the list.
4. Give the lock free. Write the commit into the answer, run the tests, and answer.

A branch without the setting takes no lock. When the setting comes between the steps 1 and 2 of a request, step 2 adds the entry, and the request takes the lock after it.

### 10.3 The commits of the list

One text for git has the first commits that wait, up to 50 of them. Git changes the branch at the end of the text, so it takes all of them or none. When an entry gets two parents (section 10.4), the
text has each entry up to it, because git can move the branch only to that commit. After a fault of git, a text has one entry until git takes one.

1. Read the newest commit of the git branch. If a folder has the branch open, the commits wait.
2. If the first entry has a commit from an earlier try, look for its commit behind this one. A commit with the same author, committer, time and text is the one of the entry.
3. Look at each commit that the store does not know. If one of them changed a file of the program, the rule of section 10.4 holds. If not, the store goes on from the newest commit. It notes the version of
   the commit before for each of them, so `load` works with them too.
4. Look for a lock file of git, and wait 100 ms for its end. Then write the newest commit into the entries, and the log of the store to the disk.
5. Give git the text: for each commit the files that differ from those of its parent. Then write the folder of the git branch to the disk.
6. Take the entries out of the list, and add the commits to the table `commits`, in one transaction.

- **The store finds the files that differ by their numbers in git,** which are SHA-1 or SHA-256 of their bytes. So the first commit and each later one work in the same way, and a file that
  somebody changed can not stay by mistake.
- **When git fails,** the store looks at the branch again. If another writer moved it, the store tries again. If a lock file is there, the rule of section 3.3 holds. Otherwise the commits wait, with the message of git as the reason.

### 10.4 A commit of another writer to the files of the program

The commits wait until the store knows the version of this commit, and the branch has all edits of it. An agent does this with `giulia load` into another branch, and `giulia merge`.

- **The entry that brings these edits becomes a merge commit of git.** Its first parent is the commit of the entry before it, and its second parent is the commit of the other writer. The entries
  before it were made without these edits. On top of the other commit, they would take the work of the person back.
- **When the first entry that waits has the edits,** no merge commit is needed. Its parent is the commit of the other writer.
- **When the version of an entry is the one of that commit,** the entry needs no commit. This occurs when an agent loads the commit into the branch itself.

### 10.5 The commands

- **`giulia branch-settings <branch> git=<repository>:<branch>:<folder>`** reads the value from its end, because a path can have a colon. An empty folder means the whole repository. The command makes the first commit.
  An empty value takes the setting away, and the answer has the number of the commits that waited. Two branches of a store can not have the same files of a git branch.
- **The answer of a move** has the field `commit` with the number of the commit in git. When commits wait, it has the field `waiting_commits` with their number and the reason.
- **`giulia branches`** gives each branch with its version, its settings, the number of its tests that do not pass, the number of its tests without a kept result, its newest commit, and the commits that wait. It runs
  no test.
- **`giulia delete-branch`** is refused while commits wait.
- **The server in Julia** refuses `branches`, `branch-settings` and `--message`, as it refuses each other new command.
- **The author** is what `git var GIT_AUTHOR_IDENT` says in the repository. Without a name in the settings of git, the store is the author too. The store has the name `Giulia`.
- **A server that starts** goes on with the lists of all branches, in a process of its own.

### 10.6 What the work found

- **A git that somebody kills can leave two lock files,** `refs/heads/main.lock` and `HEAD.lock`. The reason names both.
- **Git names a repository without files as the folder of its first branch.** The server compares this folder with the repository, so it does not refuse such a branch.
- **`git fast-import` runs without the signal that ends each other process of a request.** A kill of the server at a random time then leaves no lock file. Only a kill of git itself does.
- **A move that waits was slow at first.** Each try printed the program of each entry again, so with 50 entries and 10,000 functions one move took 14 s. The rules of section 10.3 about a lock file
  and about one entry after a fault come from this. Such a move now takes 30 ms.
- **A merge behind 50 entries was not found at first,** and the commits then waited for ever. The search now goes through the whole list, and a test has 53 entries.
- **The random comparison did not see a commit that came two times.** The first one stood behind the second parent of a merge commit. The comparison now counts each commit of the store in the whole history. A fault in the
  search for the commits of an earlier try, put in by hand, now ends the first round that reaches it.
- **`collect` can delete the program from which an agent edits,** because the branch moved. The edit is then refused. This is not new, but the random comparison meets it often.
- **The `git` with faults of the tests could end the service manager of the user.** It ended its parent without a look at which process this is. In a round that also stops clients and the server, the
  parent can be gone before the script starts, and the script then has the service manager as its parent. On 2026-12-23 at 12:56 the manager got a KILL while `git-moves` ran, and all jobs on the machine
  ended. No log names the sender of the signal, so this script is the probable cause and not a proved one. The script now ends its parent only when this is a process of the same test, and the comparison counts each fault that hit no process (`missed_faults`). The server itself never did this:
  it sends its signals with `pidfd`.

### 10.7 The time of a commit

[probe/commit-times.jl](../../probe/commit-times.jl) measures the time from the start of the command to its end, in a branch with a git branch and in one without. The program has 10,000 functions, and each number is the
median of 20 moves. **The load of the machine was 13, and the job had 4 processors, so these numbers are preliminary.** Step 6 measures them on a quiet machine, where the limit of 60 ms counts.

| Move | Without a commit | With a commit | The commit adds |
|---|---|---|---|
| an edit of one function | 24 ms | 86 ms | 62 ms |
| a new function, so the file `numbers` changes too | 21 ms | 122 ms | 101 ms |
| an edit from an older program | 22 ms | 65 ms | 43 ms |
| a merge of one function | 17 ms | 53 ms | 36 ms |
| **a merge into a branch that did not move** | 17 ms | 413 ms | **396 ms** |
| a move that waits, because another git has a lock | | 31 ms | |
| a move that makes 10 commits that waited | | 3.0 s | |

- **About half of the time is git:** four starts of the command, and the writes to the disk.
- **The merge into a branch that did not move is far over the limit.** The branch takes the program of the other one as it is, and the holder does not have this program in memory. So the server reads 10,000 things from
  the store and prints all of them. The texts of the old program could go over to the new one. The assistant expects that this takes away about half of the 396 ms, and needs about 40 lines. It is not built.
- **A list of many commits has the same cause.**
- **`giulia branches`** takes 9 ms for each branch of this size.

### 10.8 The parts of the step

- [x] **Part 1:** the tables, the settings, the lock, the list, the commits, `--message`, and the answers.
- [x] **Part 2:** `giulia branches`, the start of a server, and `delete-branch`.
- [x] **Part 3:** the tests, the random comparison `git-moves` with kills, the first measure of the time, the documents and [decision 156](../../documentation/design/architecture-decisions.md#156-a-git-branch-follows-a-branch-of-the-store).

`GitBranchTest` uses 0.7 % of the budget of all test files. Its second store, which reads the whole history of git, is one of the server in the language too: a store in the test process
compiled the reader of git in Julia, and the file then used about 0.5 % more.

**The merge with `two-kinds-of-tables` and `main` of 2026-12-23** had conflicts in seven files of the server and the compiler. A request there makes its answer before its transaction ends. Git makes the commit after the
transaction, so `end_change_answer` writes the commit into the answer, before the tests. 18 test files of the parts that the merge changed pass, and 16 rounds of `git-moves` with 547 commits have no difference.

**The cost, in the exact measures of 2026-12-23.** The seed in git is 2.9 % larger, because it has 97 more functions. The `set` in the code of the compiler needs 2.8 % more instructions, because an edit asks whether
a git branch follows its branch. Four small requests need 4 to 7 % more, about 100,000 instructions each, because SQLite reads the text of three more tables at the start of each request. The owner accepted
these costs on 2026-12-23. One query in place of two can make the `set` cheaper; it is not built. An edit of an older program needs 14 % fewer instructions.

## 11. How step 3 is built

Step 3 started on 2026-12-23, with the word of the owner, on the branch `branch-tests`. All that this section adds to section 3.2 is a choice of the assistant.

### 11.1 The data

- **The setting** is a row of `branch_settings` with the name `tests` and the value `no-worse` or `all-pass`.
- **A candidate has a row in the table `kept`,** with the reason `candidate <number of the branch>`. Section 3.1 has a new table `candidates` for it. The row in `kept` is needed in each case, because `collect` reads it, and it
  says all that the table would say. So no new table comes, and no request pays for the text of one more table.
- **Two small queries read a branch with its settings:** the one that each request has already, and one for the settings. One query with two joins needed about 90,000 instructions more in a rename, 4 %, because SQLite plans it in
  each request.

### 11.2 A move of a branch with the setting

1. Take the lock of the branch. Delete each candidate that a crash left.
2. Make the edit or the merge in the newest version. Write the new version and its row in `kept`, in one transaction. The branch does not move.
3. A copy of the process runs the tests of the candidate, and compares with the version before when `no-worse` needs it.
4. Move the branch, delete the row in `kept`, and add the commit to the list, in one transaction. When the setting does not hold, only the row goes away.
5. Make the commits of the list, give the lock free, and answer.

- **A request that began before the setting came** finds it in the transaction that would move the branch. It then cancels, takes the lock, and begins again.
- **Each command that moves the branch runs the tests,** also `rename` and `move`. A rename can make a function a test, and a new test must pass.
- **An instance waits for the tests** before it gets the word that the edit of its code holds.
- **When `delete-branch` takes the branch away during the tests,** the request is refused.
- **When the process of the tests has a fault,** the move is refused, because nobody knows if the setting holds.

### 11.3 What the setting compares

- **A test** is the same test when its function is the same thing, so also after a rename. **A definition with an error** is the same one when it is the same thing. When it had another error before, it does not count as a new error.
- **A test that can not run, because it reaches a definition with an error,** does not pass.

### 11.4 The answer

| Field | When | What it has |
|---|---|---|
| `refused` | the setting does not hold | the setting, the tests, and the definitions with an error that broke it. `program` is then the version that the branch keeps, and the exit code is 1. |
| `failed_before` | some tests pass neither before nor after the move | their names; the text of the commit has them too |
| `errors_before` | some definitions had an error before and have one now | their names |
| `removed_tests` | the version before has tests that the new one does not have | their names; the text of the commit has them too |

### 11.5 The parts of the step

- [x] **Part 1:** the setting, the candidate, the move after the tests, `no-worse`, `all-pass`, and `collect`.
- [x] **Part 2:** the tests: each command with both values, each row of the table of section 3.2, a refused edit that changes nothing, and the crashes.
- [x] **Part 3:** the documents, the exact measures, and the check that the old seed still passes `SeedTest` and `CloneTest`.

### 11.6 What the work found

- **A `collect` during a merge gave git a program without most of its definitions.** Step 2 had this fault, and the merges before it answered `"passed": 0` in the same case. The memory of a request reads a thing
  when it needs it, by the line of its program, and `collect` changes the lines. Without the setting `tests`, a `collect` had to end in the few milliseconds between the read and the commit. With it, the tests
  run in this time. In trials that force this order, 2 of 11 merges had a wrong commit before the repair, and none of 11 after it. An edit that
  brings an old text back could also write a state that names a deleted record, or end with `the store has no such record`. A request that finds a `collect` in its transaction now begins again.
  This repair is on `main` since 2026-12-23 as a branch of its own (merge 4f36507d), because each store without the setting needs it too.
- **The random comparison `git-moves`** ran 32 rounds in two runs. It checked 502 moves against the setting of their time, and 82 of them were refused. No answer, commit or program differs from the model, also with
  39 stopped servers and 65 stopped clients.
- **14 faults that were put into the new code** are all found by `BranchRuleTest`. Five of them were missed at first. Four got a case, and one was in a condition that could never decide anything, so the condition is gone.
- **With `no-worse`, no `move` of a definition is refused,** because it changes no result. The tests have a refused `move` only with `all-pass`, where a fault of before counts. Each other command has an edit that passes
  and one that is refused, for both values.
- **A branch without the setting pays nothing that the measures show.** In a program of 10,000 functions, a rename needs 2.09 to 2.16 million instructions, and 2.09 to 2.18 million without this step. The `show`, `uses` and `list` requests
  differ by less than two runs of one commit do. An edit of an older program with 20 edits by others needs 0.5 % more, and a build without an edit 0.4 to 1.0 % more. The `set` before a build needs the same.
- **The rounds after the last change of the code:** 12 rounds of `git-moves` checked 168 moves against the setting of their time, and 38 of them were refused. No round has a difference.
