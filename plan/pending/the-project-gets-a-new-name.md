# The project gets a new name

> **Status (2027-01-02):** the owner decided the name and the ending, and step 2 is in work on the branch `one-script-renames-the-project`.
> The near tests passed with the old and with the new name, and so did a trial of the new seed with `CloneTest`. The seven `Server…ProgramTest` files and the other groups of the exact measures did not run with the new name yet.
> The name (decision 431), exact words: "I'd like to start an agent with the project rename plan, it's mostly automated. I accept the planned name Leia (leia)".
> The ending (decision 432), exact words: "use .leia".
> The land of step 3, each push and the rename on GitHub need a word of the owner.
> In this plan, `<name>` stands for the new name. [Section 8](#8-what-step-2-found) has what step 2 found.

## 1. The goal

"Giulia" and "Julia" sound the same when a person says them. The owner: "the original name sounds like Julia and cannot be differentiated when said out loud", and "The current name is clearly wrong".
The two languages are related and people compare them, so one sentence often has both names.

After this plan:

- the language, the command, the package, the files, the documents and the project on GitHub have the new name;
- the old name is nowhere in the files of `main`, except in one sentence of the README that says what the name was;
- no open branch lost work.

The project has no users outside of its team today: 0 stars and 0 forks. So the rename costs less now than at any later time.

## 2. Where the old name is

Counted on `main` 818b2872d, and on `main` 0a435ca20 of ProjecturEd.

| Where | How much |
|---|---|
| Giulia | 6,285 places in 648 of 1,270 files; 8 file names |
| of these: plans, tests, documents, probes, C code | 1,870 / 1,859 / 1,301 / 573 / 239 |
| ProjecturEd | 3,708 places in 169 files; 15 file names. About half of the places are in `tool/converter` |
| commit messages of Giulia | 269 of 6,121 |
| local branches with work | 113 |

Counted again on 2027-01-02, on `joined-7-group-4` d6fe313ff: 6,172 lines in 802 files have the name, and 8 file names. 437 files have the ending `.gl`. With the ending, the script changes
11,118 lines in 1,023 files and gives 444 files another name.

These places are more than text:

| Place | Why it needs care |
|---|---|
| the command `giulia`, and its copy in the folder of each store | Scripts, tests and the CI of ProjecturEd call it. |
| `giulia:1`, the last 8 bytes of an executable (`server/Build.gl`, `runtime/Executable.c`) | The mark must stay 8 bytes long. An executable of before is refused. |
| `giulia_…` and `__start_giulia_entries` in C | Machine code in the seed calls these names. So the C code, the server and the seed change together. |
| the variables `GIULIA_…` | The timers, the CI and the tests set them. |
| the package `Giulia` with its `uuid` | More than 1,000 places in the tests write `Giulia.`. |
| the branch `giulia-parser` of a store | A store of before has the branch with the old name. |
| the file ending `.gl` | It comes from the old name. 350 files have it. |
| the seed | It holds the texts and the source of the server, so it must be made again. |
| the length of the name | The printer breaks a line at a fixed length, and comments stand in columns. A name with six letters moves nothing. Another length can change the form of some lines. |

## 3. The name

### 3.1 What a good name must do

1. A person who hears it does not think of "Julia", in English and in other languages.
2. A person who hears it can write it, and a person who reads it can say it.
3. It has no other meaning that can offend.
4. No other programming language that people know has it, and no large project for developers.
5. It is short, because it is a command: at most six letters.
6. No command in Ubuntu has it.

### 3.2 The candidates

Checked on 2026-12-30 on GitHub (projects with exactly this name), PyPI, npm, crates.io, the packages of Ubuntu, and the language lists of GitHub, Wikipedia and esolangs.org.
No candidate is in one of the three language lists, and none is a package of Ubuntu.

| Name | For it | Against it |
|---|---|---|
| **Romeo** (from the owner) | Everybody can say and write it. It says at once that the language belongs beside Julia. The largest project with this name on GitHub is a keyboard with 148 stars. | A search for "Romeo and Julia" finds the play. The name depends on Julia: without Julia, the joke is gone. An old project for a language Juliet had an intermediate language Romeo, and a model checker is named Romeo. PyPI, npm and crates.io each have a small package. |
| **Leia** (from the owner) | Four letters, and it does not sound like "Julia". Everybody knows it from Star Wars. In Portuguese it means "read!". GitHub has only small projects with the name (155 and 33 stars). | An embedded scripting language for Go has the name (version 0.1.0; its page on GitHub was gone on 2026-12-30, and the module is still in the index of Go). Some people say "Lay-a" and others "Lee-a", and people write it Lea, Leah or Leia. A maker of displays, Leia Inc., has trademarks for software, and the owner of Star Wars has trademarks for "Princess Leia". PyPI and npm have it. |
| **Renata** | It means "born again": the system compiles itself, and a program changes itself while it runs. Nothing of note has the name (11 stars), and it is free on PyPI, npm and crates.io. Six letters. | It has three syllables, and nobody knows the meaning without a sentence. |
| **Petra** | It means "rock": a definition never changes. Short and easy to say. | npm and crates.io have it. A C++ library has 112 stars. |
| **Lia** | The end of "Giulia". Very short. | A small language that compiles to Rust has the name (342 stars, a post in the forum of Rust calls it abandoned), and an image tool (652 stars). In a sentence it is easy to miss. |
| **Marta** | Short and easy to say. Little uses it (18 stars). | It says nothing about the language. npm has it. |

**Not a candidate:**

| Name | Why |
|---|---|
| Giu | It is said like the first syllable of "Julia", and like the English word "Jew" (rules 1 and 3). A library for user interfaces in Go has the name (2,799 stars). |
| Serena, Cairn, Tessera, Magda, Greta | Larger projects have these names: 32,641, 7,891, 1,171, 610 and 612 stars. Serena is a tool for agents that write code, so people would mix up the two. |

**My recommendation is Romeo.** It passes the six rules, a person remembers it after one time, and it says what the project is: the partner of Julia, and not a copy.
Renata is the second choice, if the name must stand without Julia.

Before the name is final, the owner says it to some people, and one check of trademarks for software is made. This plan did not check trademarks: what it says about Leia is only from a web search. Leia needs this check most.

### 3.3 The question after the name: the file ending

**Decided:** the ending is `.leia` (decision 432). The list of the languages of GitHub does not have this ending, and the search of GitHub finds no file with it (2027-01-02).

A file of the language ends in `.gl` today. The proposal before the decision: the ending follows the name, with the first two letters (`.ro` for Romeo, `.re` for Renata).
The other way keeps `.gl`. It saves the rename of 350 files, but nobody can say later what `gl` means.

## 4. What is proposed

All points are proposals of the assistant.

| | Proposal | Rejected |
|---|---|---|
| 1 | **One script makes the whole rename.** It changes texts, names of files, names in C and the ending. It takes the old and the new name as arguments. | A rename by hand, or by several sessions. It is not possible to do that again on 113 branches. |
| 2 | **The commit of the rename on `main` has only what the script makes.** What can be prepared without the new name lands before it, such as the script. The seed and the other repairs by hand come in commits after it, in the same land. | One commit with all. Then the way of section 5 does not work for the open branches. |
| 3 | **No second name.** The old command, the old variables and stores of before do not work with the new version. The programs of a store go over git, as at each change of the tables until now. | The old names stay for some time. Nobody outside of the team uses them. |
| 4 | **All plans get the new name too,** also the ones that are done, and also inside of quoted sentences. | The old plans keep the name. Then a search finds one half of the documents with each name. |
| 5 | **The history of git stays.** Commit messages keep the old name. | A new history. It breaks each branch and each number of a commit in the plans. |
| 6 | **A test finds the old name.** It reads all files of `main`, and the only exceptions are the sentence of the README and the script. | A person looks for it. Branches that merge later bring the old name back. |

## 5. How an open branch gets the new name

A normal merge gives a conflict at each line that has the name and that the branch changed. The script makes this unnecessary:

```sh
git merge before-new-name                                   # 1. the last commit of main with the old name
python3 -I probe/rename-project.py giulia leia gl leia      # 2. the script, on the files of the branch
git commit -am "the new name"
git merge -s ours new-name                                  # 3. the commit of the rename on main
```

Step 3 takes over no text. This is right because of proposal 2: the branch has all of `before-new-name`, and the script made the same changes on it that `new-name` has.
After that the branch merges `main` as before. Each session does this one time for each branch that goes on.

## 6. The steps

| Step | What | Done when |
|---|---|---|
| 1 | The name and the file ending. | The owner decided both. |
| 2 | The script, on a branch. | The script runs on `main` two times, and the second run changes nothing. The seed is new, the near test files, `CloneTest` and the seven `Server…ProgramTest` files pass. No row of the exact measures is more than 0.5 % worse. A trial on three open branches with the way of section 5 gives the same files as the script on a normal merge. |
| 3 | The rename on `main`. No other land runs from the tag `before-new-name` until this land ends. | All tests pass at GitHub, and the test of proposal 6 is on `main`. |
| 4 | The project on GitHub. **The owner does this one**, because only the owner has the right. GitHub forwards the old address. | A clone with the new address works, a clone with the old address too, and the queue of the lands takes an entry. |
| 5 | The open branches, by the way of section 5. Each session does its own. | No branch that goes on has the old name. |
| 6 | ProjecturEd: the converter, its CI, the plans and the documents, in the same change that raises the commit of the language. Then the private programs that are built on it. | The CI of ProjecturEd is green with the new name. |
| 7 | The computer of the team: the main checkout, the two timers, the folder of the measures, the notes and the titles of the sessions. A folder of a branch keeps its name until the branch lands. | The timers ran one time with the new name. |
| 8 | The end: delete the script, and look for the old name in all repositories. | The test of proposal 6 has one exception. |

Step 2 can start at any time after step 1, because it changes nothing for the other sessions. **Step 3 comes when the lands that have a word now are on `main`**, and before the project is shown to more people.

## 7. What can go wrong

- **A name inside of another word.** The script changes whole names and parts between `_`, and it prints each other place. A person reads this list one time.
- **"Julia" changes by mistake.** The script counts the word "Julia" before and after, and stops when the numbers differ.
- **A test compares a text with a fixed length.** The near test files of step 2 find this.
- **Somebody makes a project with the old address on GitHub.** Then GitHub forwards no more. The account belongs to the owner, so only the owner can do this.

## 8. What step 2 found

### 8.1 The script

[rename-project.py](../../probe/rename-project.py) takes four words: the old and the new name, and the old and the new ending. With `--look` it changes nothing. It prints each place that a person must read.
It works in a checkout without changes, and it needs 5 seconds.

Leia has two letters less than the old name, and `.leia` has two letters more than `.gl`. So these places needed a rule:

| Place | The rule |
|---|---|
| the marks of 8 bytes in an executable | Zeros fill the place: `giulia:1` becomes `leia:001`, and `giulia:s` becomes `leia:00s`. |
| comments and drawings in columns | Lines that had a part in one column still have it in one column. A column moves only when a line has no room. |
| `library/hash` | The script computes it again. It stops when the old hash does not fit, as after a merge with a conflict in this file. |
| the last three bytes of the name of a group | The compiler cut them in `Edit.gl`, `Load.gl` and `ShownText.gl`. Two commits before the script give the ending one constant, and no code counts its bytes. `LoadTest` and `SaveTest` found the place in `ShownText.gl`, and only with the new ending: two groups with one name have a number before the ending. |
| `[gj]l` in two patterns of `test/Workers.jl` | The same commit writes both endings. |
| `seed/code` | It is no text, so the script does not change it. It needs a new build. |

At the end the script reads all files again with a search of its own, and it prints each place that has the old name or the old ending in any letters, with the reason why it stays. A place
without a reason gives the exit code 1. On 2027-01-02 three files are left, and each has a reason:

| File | Reason | Gone after |
|---|---|---|
| this plan | It compares the two names. | It stays. |
| `probe/repairs-after-the-new-name.patch` | It brings the sentence of the README about the old name. | the step that applies it |
| `seed/code` | It is no text. | the new seed |

After the repairs the README has its one sentence about the old name. The script knows this sentence, so a later run does not change it. The plans in `plan/done/` get the new name too, by proposal 4.
The history of git is no file: messages of commits keep the old name, by proposal 5.

### 8.2 The repairs by hand after the script

`probe/repairs-after-the-new-name.patch` has the first three. It fits to the files after the script, and the step that applies it deletes it.

1. **Texts that are not true after the script.** The table of the open decisions says that the name `giulia` is close to the name of another tool. Decision 64 says that the owner chose `.gl`. Decision 431 is new, and the
   README gets its sentence about the old name.
2. **The test of proposal 6:** "no file has the name of before" in `DocumentationTest.jl`. It reads each file of git and its path. It knows two exceptions: this plan, and one line of the README. A number of a commit
   has only the letters `a` to `f`, so it can not have the name. In a file that is no text, the test looks only for the name, so it is red until the seed is new.
3. **The numbers of the compiler in a program.** The things of the branches `giulia-parser` and `giulia-compiler` get their long numbers from the name of the branch. So they get other numbers, and two tests name one:
   `ParseCodeTest.jl` and `RunCodeProgramTest.jl`. `~mpczwxw0sc` becomes `~yilavimbbv`.
4. **The seed.** It comes last, because it holds the source of the server. **The seed of before can not start the renamed source:** its compiler takes only names of groups with `.gl`, and it gives the next start the
   variables `GIULIA_…`, which the renamed run process does not read. So `make-seed.sh` alone fails. Julia makes the first server, as for
   [a seed with a new form](../../documentation/guide/build-guide.md#a-new-seed), and this seed starts `make-seed.sh`.

**Do not merge the compiler into a program of before.** A program that took the compiler from `giulia-compiler` gets a second compiler from `leia-compiler`, because the numbers differ. No program in git on a local branch
of this repository or of ProjecturEd took it. Only stores on a disk did, such as the stores of the editor, and the converter fills its store from the beginning.

### 8.3 The open branches

The way of section 5 ran on copies of three branches: `namespaces-on-sixth-join`, `one-program-for-macros` and `struct-change-in-the-editor`. Each one merged `joined-7-group-4` in two ways: with the old names and
then the script, and with the script and then the merge.

| Branch | Files with a conflict, old names | Files with a conflict, new names | Other files that differ |
|---|---|---|---|
| `namespaces-on-sixth-join` | 10 | the same 10 | 0 |
| `one-program-for-macros` | 2 | the same 2 | 0 |
| `struct-change-in-the-editor` | 4 | the same 4 | 0 |

The files with a conflict have the same text too, without the lines of git around a conflict and without `library/hash`. So the rename adds no conflict, and it hides none.

Two things for each session:

- **Repair `library/hash` before the script,** when the merge with `before-new-name` changed the library.
- **Delete the program `giulia` in the checkout,** because git does not ignore this name any more. An old `Manifest.toml` still works, and the tests make the folder `build/` again.

### 8.4 The links to other repositories

| What | Broken from | Until |
|---|---|---|
| 14 links to files of ProjecturEd with the old name in the name of the file | the land of step 3 | the rename in ProjecturEd |
| 6 links to this project on GitHub | the land of step 3 | the owner renames the project there |

So the three things happen on one day, in this order: the land of step 3, the project on GitHub, ProjecturEd.

### 8.5 The trial on ProjecturEd

The same script ran on a clone of ProjecturEd, `main` 9986a9206. It changes 3,420 lines in 181 files and gives 57 files another name. A second run changes nothing. The CI needs two things by hand on the day of the rename:
`tool/converter/giulia-commit`, which the script renames, must name a commit with the new name, and a clone of the language must come from the new address.

### 8.6 The places outside of the two repositories

This is the state of 2027-01-02. Nobody changes a place before the day of the land. The last column is the step of section 9 that does it.

| Place | What | Step |
|---|---|---|
| GitHub: the project | its name and its address. The text of its description does not have the old name. | 13 |
| GitHub: assets and caches | No release and no asset is there. The two caches hold packages of Ubuntu, and their keys do not have the name. The artifacts of old runs end by themselves. | none |
| GitHub: issues | 43 issues and requests have the name in their texts. They are history. The night run finds its open issue by the title, and no title has the name. | none |
| the web site of ProjecturEd | No file has the name. | none |
| timers | `giulia-night` (02:17 each night) and `giulia-budget` (08:40 each day), two files each in `~/.config/systemd/user` | 16 |
| the history of the measures | `~/.local/state/giulia-measures/history.tsv`, 115,431 lines. 68 measures have the old name or the ending in their own names, so a report finds their older lines only after a change of the file. | 17 |
| folders in the workspace | the main checkout; `giulia-budget` with the checks of each day; `giulia-post` with a text of the owner and its measures, a repository of its own without an address | 15, 22 |
| worktrees | 359 beside the main checkout: 250 in the workspace, and most of the others in `/var/tmp`. A folder keeps its name until its branch lands. | none |
| folders in `/var/tmp` | 188 with the name. They end with their branches and jobs. | none |
| scripts of the coordinator | 624 programs in `/var/tmp/giulia-coordinator-scripts` have the name or the ending. Three are in use: `near-files.py`, `library-identities.py` and `check-merges.py`. Only `near-files.py` reads the ending. | 18 |
| scripts of the sessions | `keep.py`, `parts.sh` and others that the notes of the start name. Each session changes its own. | 19 |
| servers that run | programs with the name `giulia start`. Many have a folder that is deleted. They go on with their own program, and the rename does not touch them. | none |
| notes of the sessions | 231 of 1,101 files, and 164 of them in the name of the file | 23 |
| the folders of Claude Code | 4 in `~/.claude/projects`. Their names come from the path of the checkout, so a session in the new folder starts a new one. | none |
| the workspace file of VS Code | line 94 of `projectured.code-workspace`: `"path": "giulia"` | 24 |
| ProjecturEd | 174 files, 153 of them in the converter, and its CI | 20 |
| the private programs that are built on ProjecturEd | rules of the converter on 4 branches, and one file | 21 |

The tools in `~/workspace/bin`, the settings of the shell and of git, and the other projects of the owner do not have the name.

### 8.7 The trial of the new seed

It ran on 2027-01-02 in a fresh clone with the script and the patch, in a job with 4 GB and 4 cores. The peak was 2.9 GB.

| Part | Time | Result |
|---|---|---|
| `make-seed.sh` with the seed of before | 9 s | It stops, as expected: "`compiler/Text.leia` is no name of a group, such as `motion.gl`". |
| the server from Julia, `server/build.jl` | 171 s | It starts. Julia compiled the package in 140 s of this time. |
| `make-seed.sh` with the seed of this server | 91 s | Round 2 gave the seed that it started with: 7,574 functions, 8,572,102 bytes. |
| `make-seed.sh` again, with the new seed | 37 s | All four files are equal to the first seed, byte by byte. |
| `CloneTest`, `DocumentationTest`, `SeedTest`, `SeedBlocksTest` | 41 s | All passed, 492 checks. So a fresh clone starts with the new seed, and no file has the old name. |

**One fault came up beside it.** The exact measures compile the source of the old commit 2bb1785, and after the script they looked for files with the new ending there. The near tests and GitHub do not run these
measures. `test/run-measures.jl` finds the files of this commit with any ending now. The probe `conditions-of-50-methods.jl` reads files of an old commit by their ending too. Its work is done, so it
stays as it is.

**The new name changes almost no measure.** The group `executables` of the exact measures ran with both names on the same commit. Of its 17 rows that are no time, the largest difference is 0.13 %: 296,077,350
instructions became 296,455,778 for a build without an edit. The compiler as a file has 64 bytes more.

## 9. The day of the rename

The times are measured on 2026-12-31 to 2027-01-02. A time with "about" is an estimate. Steps 5 to 12 stop all other lands for 75 to 135 minutes, or for 50 to 110 minutes when steps 10 and 11 run at the same
time. This is the sum of their times, when the patch applies and no test is red. The owner has three things to do:
the word for the day (step 4), the name at GitHub (step 13), and the word for the land of ProjecturEd (step 20). Step 24 is optional.

"The session of the rename" is the one that wrote the script. It works in the worktree `../giulia-the-new-name`, if a step names no other place.

### 9.1 Before the day

1. **The branch `one-script-renames-the-project` lands**, in its group or alone.
   - Who: the land session, with the word of the owner. Time: a normal land.
   - Right when: `git merge-base --is-ancestor 917cc69f9 origin/main` gives 0, and `probe/rename-project.py` is on `main`.
   - Back: not necessary. It changes no behaviour.
2. **The script runs on the last head, in a clone.**
   - Who: the session of the rename. Time: 1 minute, and 10 minutes to read the report.
   - Right when: the exit code is 0, a second run changes 0 lines, and the patch applies.
   - Back: delete the clone.
3. **A trial of the new seed, in a fresh clone.** It passed on 2027-01-02, on the head of `joined-7-group-4` 04d1f848e with this branch. [Section 8.7](#87-the-trial-of-the-new-seed) has the results. It runs again
   only when the last head changes the seed, the start of a server or `make-seed.sh`.
   - Who: the session of the rename. Time: 6 minutes, with 4 GB.
   - Right when: `CloneTest` passes in the clone.
   - Back: delete the clone.
4. **The word for the day.**
   - Who: the owner. Time: one message to the coordinator: "Rename Giulia to Leia today. Land it and push it when the tests are green."
   - Right when: no branch with a word of the owner waits for its land.
   - Back: the message "Stop the rename." Until step 12 ends, `main` did not change.

### 9.2 The rename on `main`

5. **No other land runs.**
   - Who: the coordinator. Time: 1 minute.
   - Do: `git ls-remote origin 'refs/heads/queue/*'`
   - Right when: the list has no `queue/<number>-…`.
   - Back: tell the sessions that the lands go on.
6. **The last commit with the old name gets a tag.**
   - Who: the session of the rename. Time: 1 minute.
   - Do: `git fetch origin && git tag before-new-name origin/main`. The tag stays on this computer, and all worktrees see it.
   - Right when: `git merge-base --is-ancestor 917cc69f9 before-new-name` gives 0.
   - Back: `git tag -d before-new-name`
7. **The script makes its commit.**
   - Who: the session of the rename. Time: 1 minute, and 10 minutes to read the report.
   - Do: `git worktree add -b the-new-name ../giulia-the-new-name before-new-name`, there `python3 -I probe/rename-project.py giulia leia gl leia`, `git commit -am "the project has the name Leia"`, `git tag new-name`
   - Right when: the exit code is 0, and a second run changes 0 lines.
   - Back: `git worktree remove --force ../giulia-the-new-name`, `git branch -D the-new-name`, `git tag -d new-name`
8. **The repairs by hand.**
   - Who: the session of the rename. Time: 1 minute. When the patch does not apply, about 15 minutes.
   - Do: `git apply --index probe/repairs-after-the-new-name.patch`, `git rm -f probe/repairs-after-the-new-name.patch`, `git commit -m "the texts that the new name makes untrue"`
   - Right when: `DocumentationTest` names only `seed/code`.
   - Back: `git reset --hard new-name`
9. **The new seed**, with a first server from Julia.
   - Who: the session of the rename. Time: 5 minutes: 171 s for the server from Julia, 91 s for `make-seed.sh`, and 41 s for the tests.
   - Do:

     ```sh
     julia --project --threads auto server/build.jl
     rm seed/* && cp build/seed/* seed/ && sh server/make-seed.sh /var/tmp/leia-new-seed
     rm seed/* && cp /var/tmp/leia-new-seed/seed/* seed/ && git add seed && git commit -m "the first seed with the new name"
     ```
   - Right when: `DocumentationTest`, `CloneTest`, `SeedTest` and `SeedBlocksTest` are green.
   - Back: `git reset --hard HEAD~1`, and delete `/var/tmp/leia-new-seed`.
10. **The tests and the exact measures on this computer.**
    - Who: the session of the rename. Time: 18 minutes for 57 test files with 8 GB, and 6 minutes for the measures.
    - Do: the near tests with the seven `Server…ProgramTest` files, then `julia --project test/run-measures.jl exact`. Step 11 can start at the same time.
    - Right when: all pass, and no row is more than 0.5 % worse.
    - Back: as in step 9. Nothing left this computer until now.
11. **GitHub tests the branch, and nothing lands.**
    - Who: the session of the rename. Time: 30 to 75 minutes.
    - Do: `.github/test-branch.sh the-new-name`
    - Right when: the run is green. The CI takes the address of the project from GitHub, so it works before step 13.
    - Back: `git push origin --delete queue/test-the-new-name`
12. **The land.**
    - Who: the land session, when the owner gave the word of step 4. Time: 1 to 15 minutes after a green step 11, or else 30 to 75 minutes.
    - Do: `.github/land.sh the-new-name`
    - Right when: the exit code is 0.
    - Back, only before step 19: a land that brings the files of before. A trial in a clone gave exactly the tree of before. Time: 30 to 75 minutes.

      ```sh
      git fetch origin && git worktree add -b the-old-name ../giulia-the-old-name origin/main && cd ../giulia-the-old-name
      git read-tree -u --reset before-new-name && git commit -m "the project has the name Giulia again"
      .github/land.sh the-old-name
      ```
13. **The project at GitHub gets its name.** Until then the badge and three links of the README do not work.
    - Who: the owner. Time: 1 minute.
    - Do:
      1. Open <https://github.com/projectured/giulia/settings> in a browser, and sign in as `projectured`.
      2. In the field "Repository name" at the top of the page, write `leia` in place of `giulia`.
      3. Click "Rename".
      4. Do not make a new project with the name `giulia`. Then GitHub forwards the old address no more.
    - Right when: <https://github.com/projectured/leia> shows the project, and `git ls-remote https://github.com/projectured/giulia refs/heads/main` still gives the commit of step 12. On 2027-01-02 the name was free.
    - Back: the same clicks at <https://github.com/projectured/leia/settings>, with the name `giulia`.

Now the other lands can go on.

### 9.3 The same day, after the land

14. **The address in the main checkout.** All worktrees share it, and a clone has its own.
    - Who: the coordinator. Time: 1 minute.
    - Do: `git remote set-url origin git@github.com:projectured/leia.git`
    - Right when: `git fetch` works, and `gh repo view` names `projectured/leia`.
    - Back: the same command with `giulia.git`
15. **The main checkout gets its second name.** So each path with the new name works before step 22.
    - Who: the coordinator. Time: 1 minute.
    - Do: `cd ~/workspace && ln -s giulia leia && ln -s giulia-budget leia-budget`, then `git -C giulia merge --ff-only origin/main`
    - Right when: `ls ~/workspace/leia/compiler/Edit.leia` finds the file.
    - Back: `rm ~/workspace/leia ~/workspace/leia-budget`. Both are links, so nothing else goes.
16. **The timers**, before 02:17 of the next night.
    - Who: the coordinator. Time: 5 minutes.
    - Do:

      ```sh
      cd ~/.config/systemd/user && systemctl --user disable --now giulia-night.timer giulia-budget.timer
      for file in giulia-*.service giulia-*.timer; do sed 's/giulia/leia/g; s/Giulia/Leia/g' "$file" > "leia${file#giulia}"; done
      systemctl --user daemon-reload && systemctl --user enable --now leia-night.timer leia-budget.timer
      ```
    - Right when: `systemctl --user list-timers` shows both, and the next morning has a night run and a check of the limits. Then delete the four old files.
    - Back: `systemctl --user disable --now leia-night.timer leia-budget.timer && systemctl --user enable --now giulia-night.timer giulia-budget.timer`
17. **The history of the measures.** The names of 68 measures change too. The link lets a branch with the old name write into the same file.
    - Who: the coordinator, when no measure runs. Time: 2 minutes.
    - Do:

      ```sh
      cd ~/.local/state && cp giulia-measures/history.tsv history-before-the-new-name.tsv && mv giulia-measures leia-measures && ln -s leia-measures giulia-measures
      sed -i -E 's/giulia/leia/g; s/Giulia/Leia/g; s/\.gl([^A-Za-z0-9_]|$)/.leia\1/g' leia-measures/history.tsv
      ```
    - Right when: `julia --project test/run-measures.jl report` shows a value for the row "the highest minor version of the C library 2 that `leia` needs". On a copy of the file, 110 of 319 rows had no value
      without this step, and 42 with it. After a run of the renamed program, this row had the new value and the 778 older ones in one report.
    - Back: `rm giulia-measures && mv leia-measures giulia-measures && mv history-before-the-new-name.tsv giulia-measures/history.tsv`
18. **The scripts of the coordinator that are in use.**
    - Who: the coordinator. Time: about 15 minutes.
    - Do: first `cp near-files.py near-files-before.py`, and the same for the other two. Then `.gl` becomes `.leia`. A comparison with a commit before the rename needs the old script.
    - Right when: `near-files.py new-name origin/main` gives a list.
    - Back: the copies.
19. **The open branches.**
    - Who: the coordinator sends the message of section 9.5, and each session does its branch. Time: 5 minutes for a branch, and the time for the conflicts of its normal merge.
    - Right when: a second run of the script changes 0 lines.
    - Back: `git reset --hard <the commit of point 1 of the message>`. From here on, a fault on `main` gets a repair and no way back.
20. **ProjecturEd**, in one branch. Until this lands, its run of each day at 02:47 UTC can not build the newest commit of the language.
    - Who: the session of the converter, and the land needs the word of the owner. Time: 5 seconds for the script, and about 2 hours for the run of the converter at GitHub.
    - Do: `python3 -I ~/workspace/leia/probe/rename-project.py giulia leia gl leia`, then `git -C ~/workspace/leia rev-parse origin/main > tool/converter/leia-commit`
    - Right when: the run of the converter at GitHub is green.
    - Back: `git revert <the commit of the land>`. GitHub forwards the old address, so the old number of the commit still works.
21. **The private programs that are built on ProjecturEd.**
    - Who: their sessions. Time: 5 minutes for a branch.
    - Do, right when and back: as in step 19.

### 9.4 Later

22. **The folder of the main checkout.** The worktrees name its path, so a link with the old name stays until the last old worktree is gone.
    - Who: the coordinator, when no job and no session works there. Time: 1 minute.
    - Do: `cd ~/workspace && rm leia && mv giulia leia && ln -s leia giulia`, and the same for `giulia-budget`. The owner decides about `giulia-post`.
    - Right when: `git worktree list` has no line with `prunable`.
    - Back: `cd ~/workspace && rm giulia && mv leia giulia && ln -s giulia leia`
23. **The notes of the sessions.** One note says that Leia had the name Giulia. The old notes stay.
    - Who: the coordinator. Time: about 10 minutes.
    - Right when: a new session finds the project with both names.
    - Back: delete the note.
24. **The workspace of VS Code.** This is optional, because the link of step 22 keeps the old path right.
    - Who: the owner. Time: 1 minute. VS Code can start its extensions again, so do it when no session works in this window.
    - Do: open `~/workspace/projectured.code-workspace`, and in line 94 write `"path": "leia"` in place of `"path": "giulia"`. Save the file.
    - Right when: the list of folders shows `leia`.
    - Back: write `giulia` again.
25. **The end**, when no branch with the old name goes on.
    - Who: the session of the rename. Time: a normal land.
    - Do: delete `probe/rename-project.py`, the two tags, and the links `giulia`, `giulia-budget` and `giulia-measures`.
    - Right when: the test "no file has the name of before" is green, and no worktree needs a link.
    - Back: `git revert`, and the links again.

### 9.5 The message for each session

```
The project has the name Leia now: the command is `leia`, the package `Leia`, the variables `LEIA_…`, and a file of the language ends in `.leia`.
Do this one time for each branch that goes on. Do nothing for a branch that does not go on.
The way back at each point is `git reset --hard <your commit of point 1>`.

1. Commit your work. The script refuses a checkout with changes.
2. git merge before-new-name
   Solve the conflicts as always. If the merge changed `library/`, make `library/hash` right before you go on.
3. python3 -I probe/rename-project.py giulia leia gl leia
   Read its report. It names the places that need a person. The exit code 1 says that the old name stays at a place without a reason.
4. git commit -am "the new name"
5. git merge -s ours new-name
   Do this only after step 2, because it takes over no text. Check: git merge-base --is-ancestor before-new-name HEAD && echo right
6. git merge origin/main
   This brings the repairs and the new seed. A branch with its own seed makes it again.
7. Delete the file `giulia` in the checkout, and run your near tests.

Stores of before do not work with the new version. Save a program that you need as files, and load it again.
Do not merge the compiler (`leia-compiler`) into a program that took it from `giulia-compiler`.
Write no old name by hand: the test "no file has the name of before" is red then.
```
