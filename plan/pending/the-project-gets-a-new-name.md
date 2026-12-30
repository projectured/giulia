# The project gets a new name

> **Status (2026-12-30):** proposed and deferred. The owner asked for the plan, read the candidates of [section 3](#3-the-name), and said: "Let's keep the plan and I will think about the name more, defer now."
> No step starts before the owner names the new name and approves the plan.
> In this plan, `<name>` stands for the new name.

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

These places are more than text:

| Place | Why it needs care |
|---|---|
| the command `giulia`, and its copy in the folder of each store | Scripts, tests and the CI of ProjecturEd call it. |
| `giulia:1`, the last 8 bytes of an executable ([Build.gl](../../server/Build.gl), [Executable.c](../../runtime/Executable.c)) | The mark must stay 8 bytes long. An executable of before is refused. |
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

A file of the language ends in `.gl` today. My proposal: the ending follows the name, with the first two letters (`.ro` for Romeo, `.re` for Renata).
The other way keeps `.gl`. It saves the rename of 350 files, but nobody can say later what `gl` means.

## 4. What is proposed

All points are proposals of the assistant.

| | Proposal | Rejected |
|---|---|---|
| 1 | **One script makes the whole rename.** It changes texts, names of files, names in C and the ending. It takes the old and the new name as arguments. | A rename by hand, or by several sessions. It is not possible to do that again on 113 branches. |
| 2 | **The commit of the rename on `main` has only what the script makes.** The seed and repairs by hand come in commits after it, in the same land. | One commit with all. Then the way of section 5 does not work for the open branches. |
| 3 | **No second name.** The old command, the old variables and stores of before do not work with the new version. The programs of a store go over git, as at each change of the tables until now. | The old names stay for some time. Nobody outside of the team uses them. |
| 4 | **All plans get the new name too,** also the ones that are done, and also inside of quoted sentences. | The old plans keep the name. Then a search finds one half of the documents with each name. |
| 5 | **The history of git stays.** Commit messages keep the old name. | A new history. It breaks each branch and each number of a commit in the plans. |
| 6 | **A test finds the old name.** It reads all files of `main`, and the only exceptions are the sentence of the README and the script. | A person looks for it. Branches that merge later bring the old name back. |

## 5. How an open branch gets the new name

A normal merge gives a conflict at each line that has the name and that the branch changed. The script makes this unnecessary:

```sh
git merge before-new-name              # 1. the last commit of main with the old name
sh probe/new-name.sh <old> <new>       # 2. the script, on the files of the branch
git commit -am "the new name"
git merge -s ours new-name             # 3. the commit of the rename on main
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
