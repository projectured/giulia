# The project gets a new name

> **Status (2027-01-02):** the owner decided the name and the ending, and step 2 is in work on the branch `one-script-renames-the-project`.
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

The script leaves the text of this plan as it is, because this plan compares the names.

### 8.2 The repairs by hand after the script

[repairs-after-the-new-name.patch](../../probe/repairs-after-the-new-name.patch) has the first three. It fits to the files after the script.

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

### 8.6 The places outside of the repositories

Nobody changes them before the day of the land.

| Place | What |
|---|---|
| timers | `giulia-night.timer` and `giulia-budget.timer` with their services in `~/.config/systemd/user` |
| folders | the main checkout, `giulia-budget` and `giulia-post` beside it, and `~/.local/state/giulia-measures` with the history of the measures |
| worktrees | 248 folders `giulia…` in the workspace. A folder keeps its name until its branch lands. |
| scripts of the coordinator | 85 scripts in `/var/tmp/giulia-coordinator-scripts` have the name or the ending, such as `near-files.py`, `library-identities.py` and `check-merges.py` |
| variables | `GIULIA_SETTINGS`, `GIULIA_SEED`, `GIULIA_SEARCH_EACH` and 24 more in the scripts of the coordinator and in the converter |
| notes of the sessions | 231 files |
| ProjecturEd | the converter, its CI, 15 file names |
| the private programs that are built on ProjecturEd | rules of the converter on 4 branches |

## 9. The day of the land

The owner gives the word for the day. Before this day, the branch with the script and with the constant for the ending is on `main`, and no branch with a word of the owner waits for its land.

| | Step | Who | Command | It worked when |
|---|---|---|---|---|
| 1 | No other land runs, until step 7 ends. | coordinator | `git ls-remote origin 'refs/heads/queue/*'` | The list has no `queue/<number>-…`. |
| 2 | The last commit with the old name gets a tag. | session of the rename | `git fetch origin && git tag before-new-name origin/main` | `git merge-base --is-ancestor <commit of the script> before-new-name` gives 0. |
| 3 | The script makes its commit, and the commit gets a tag. | session of the rename | `git worktree add -b the-new-name ../giulia-the-new-name before-new-name`, there `python3 -I probe/rename-project.py giulia leia gl leia`, `git commit -am "the project has the name Leia"`, `git tag new-name` | A second run changes 0 lines. A person read the report of the first run. |
| 4 | The repairs by hand. | session of the rename | `git apply --index probe/repairs-after-the-new-name.patch`, `git rm probe/repairs-after-the-new-name.patch`, `git commit` | `julia test/DocumentationTest.jl` names only `seed/code`. |
| 5 | The new seed, with a first server from Julia, because the seed of before can not start the renamed source. | session of the rename | [the three steps for a seed with a new form](../../documentation/guide/build-guide.md#a-new-seed): build the server with Julia, copy `build/seed/` into `seed/`, then `sh server/make-seed.sh <new folder>` and copy its seed | `DocumentationTest` is green, and `CloneTest` too. |
| 6 | The near tests and the exact measures. | session of the rename | the seven `Server…ProgramTest` files, `julia --project test/run-measures.jl exact` | All pass, and no row is more than 0.5 % worse. |
| 7 | The land. | session of the rename, with the word of the owner | `.github/land.sh the-new-name --compare <kinds>` | The exit code is 0. |
| 8 | The project at GitHub gets its name. | the owner | the settings of the project, field "Repository name": `leia` | `git ls-remote https://github.com/projectured/leia refs/heads/main` and the same with the old address give the commit of step 7. |
| 9 | The address in the main checkout. All worktrees share it, and a clone has its own. | coordinator | `git remote set-url origin git@github.com:projectured/leia.git` | `git fetch` works, and `gh repo view` names `projectured/leia`. |
| 10 | The timers. | coordinator | `systemctl --user disable --now giulia-night.timer giulia-budget.timer`; the four files get the names `leia-…` and the new name in their texts; `systemctl --user daemon-reload`; `systemctl --user enable --now leia-night.timer leia-budget.timer` | `systemctl --user list-timers` shows both, and the next morning has a night run and a check of the limits. |
| 11 | The history of the measures. | coordinator | `mv ~/.local/state/giulia-measures ~/.local/state/leia-measures` | `julia --project test/run-measures.jl report` shows the rows of before. |
| 12 | The scripts of the coordinator that are in use: `near-files.py`, `library-identities.py`, `check-merges.py` and the ones that wait for a land. They read `.gl`, and the old one is the state before the rename. | coordinator | by hand | `near-files.py new-name origin/main` gives a list. |
| 13 | The open branches. | each session | the message below | The second run changes 0 lines. |
| 14 | ProjecturEd, in one branch: the script, then the number of the commit. | session of the converter | `python3 -I <folder of leia>/probe/rename-project.py giulia leia gl leia`, `git -C ../leia rev-parse origin/main > tool/converter/leia-commit` | The run of the converter at GitHub is green. |
| 15 | The private programs that are built on ProjecturEd. | their sessions | the same script, on each open branch | as in step 13 |
| 16 | The folder of the main checkout. The worktrees name its path, so a link with the old name stays until the last old worktree is gone. | coordinator, when no job runs there | `mv giulia leia && ln -s leia giulia` | `git worktree list` has no line with `prunable`. |
| 17 | The notes of the sessions. One note says that Leia had the name Giulia. The old notes stay. | coordinator | by hand | A new session finds the project with both names. |

**The way back:** until step 7 ends, `main` did not change. Delete the branch `the-new-name` and the two tags, and the lands go on. After step 7, a fault gets a repair and no way back, because branches follow at once.

### The message for each session

```
The project has the name Leia now: the command is `leia`, the package `Leia`, the variables `LEIA_…`, and a file of the language ends in `.leia`.
Do this one time for each branch that goes on. Do nothing for a branch that does not go on.

1. Commit your work. The script refuses a checkout with changes.
2. git merge before-new-name
   Solve the conflicts as always. If the merge changed `library/`, make `library/hash` right before you go on.
3. python3 -I probe/rename-project.py giulia leia gl leia
   Read its report. It names the places that need a person.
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
