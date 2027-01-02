# A program in git

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [program.md](../compiler/program.md), [architecture-decisions.md](../../design/architecture-decisions.md)

The store keeps no history, and it is no place to share work between machines. Git does both
([decision 70](../../design/architecture-decisions.md#70-git-has-the-program-as-text-with-the-numbers)). This document says which files a program
has in git, how a program comes back from them, and how a git branch follows a branch of the store.

## From the store into git

A program goes into git as a few kinds of files. `giulia save` writes them, and the agent commits them with `git`.

| File | What it has |
| --- | --- |
| `motion.gl` | the text of the group `motion.gl`, in the order of its things. Each definition and each field has its number. A use has one only when `giulia show` writes it too. |
| `numbers` | the long number of each thing, so that another store has the same things |
| `origins` | from which other program a single definition came. Only a program with a small merge has this file ([below](#where-a-definition-came-from)). |
| `hash` | the hash of all other files. `sha256sum model/*.gl *.gl numbers \| sort -k 2 \| sha256sum` gives it too, with the order of the bytes. When there is a file `origins`, it stands behind `numbers` in this command. |

```julia
# motion.gl
function wrap₄₁₂(position::Int)
    return position % LIMIT
end
```

```
# numbers
12 h5n2r9v3bk
50 a7w3k9p2ds motion.gl
412 k3f9a2m7qd
412(Int) p8w4c6t1xz
```

- **An own method of a function of the language** has a line that starts with the name of this function, such as `==(12, 12) v5t8q1x4zn` for
  `function Base.:(==)(a::Color₁₂, b::Color₁₂)`. The function has no number, because it is no thing of the program. These lines stand before all others,
  in the order of their texts.

- **A method of a type in braces** has these types in its line, such as `51{12}(Int) r4t8m2x6cv` for `function Box₅₁{Point₁₂}(value::Int)`. So it has another line than
  the method `function Box₅₁(value::Int)`.

- **A call of a macro** has its number behind the name of the macro in each file, as in `@wrap_at₆₀ 100 function wrap₄₁₂ end`. Its line in `numbers` ends with the number of the macro, as in
  `60 m2n6b4v8cx @21`, because more than one macro can have this name. A thing that the call defines has a line as each other one.
- **The files say all about a program** but the keys of the places, and the programs that it was made from as a whole. The commits say these.
- **The line `function wrap₄₁₂ end`** is in a file only when the function has a comment or no method, or when it does not stand directly before its first method in the
  order of the files. Otherwise its place is there.
- **Two groups with one name** have their numbers in the names of their files, as in `motion₅₀.gl`.
- **Git stops at each merge where both sides changed the program,** because both changed the line in `hash`. So git never puts two texts together in a way that gives a name
  another meaning. `giulia merge` makes this merge.
- **A save writes only files with another text,** and deletes the files of groups that went away. After an edit of one definition these are the file of its group and `hash`.
- **A save does not destroy the work of a person.** It is refused when the folder has files that no save wrote, or that changed after the save. When `hash` has the marks of a conflict, git
  has both versions, so the save writes over the files.
- **A save reads and writes only in its own folder.** The folder that you name can be a link. Below it, a file of a program must be a plain file. When it is a link, a pipe or a device, or when a folder that the save
  must write into is a link, the save is refused with the name, and no file changes.
- **A save writes only files that a load can read.** When a definition would get no line in `numbers`, the save is refused with the name of the definition, and no file changes. Only a program that an older version of Giulia
  merged can have such a definition ([decision 274](../../design/architecture-decisions.md#274-an-abstract-type-has-methods-and-a-constant-has-none)). A git branch that follows gets the commit, and a load skips it.
- **The compiler keeps the text of each thing** with the names that are in it. So a save after one edit prints one definition. In a program of 10,000 functions, it needs 27 ms.

## From git into the store

`giulia load` goes the other way. When `git merge` stops, an agent brings both programs together in the store:

```
git merge other                        # stops at the file `hash`
store/giulia load . theirs MERGE_HEAD  # a new branch with the program of the other side
store/giulia merge theirs main
store/giulia save main .
git add -A && git commit
```

- **Each commit gets a program in the store,** made from those of its parents. So `giulia merge` finds the last common program, and `giulia explain` finds the edit that broke a test.
- **A commit can have a program that the store has already,** because it saved it. This is the one with the same hash that was made from the programs of all parents.
- **Only the files that differ are read.** Then the compiler prints the new program, and compares its files with those of the commit. When another file differs, because a name in it
  means another thing now, the load reads this file too. So each load ends with equal files, or it is refused.
- **A commit with the files of its parent gets the program of this parent.** In a repository with other files, most commits are such ones. The load reads only the object of the folder from git for
  them, and needs no process of its own. A commit whose files are no program stays apart: each commit behind it with the same files is in `skipped` too, with the same reason. The load compiles such
  files again only after it made another program, because the files can be this program.
- **A long number can go to another thing.** Two stores can give the same long number to different things, such as a method and a field, and a merge of git then has a file `numbers` with it. The load
  reads all files of such a commit, and nothing of the old program stays but the places.
- **A long number belongs to one definition.** When the file `numbers` gives one to two definitions, the load is refused and names the number and both. It happens when two servers with the same
  `GIULIA_SEED` gave the numbers.
- **A thing that did not move keeps its place.** The files have only the order. The load keeps the keys of the longest list of things in the right order, and the others get new
  ones. A thing that comes back after it was deleted gets the key that it had before.
- **A branch loses no edit.** It gets the program of the commit only when this has all edits of the branch. Otherwise the load is refused, and the agent loads the commit into another
  branch.
- **A commit whose files do not fit to `hash`** has no program, because somebody changed them by hand. The answer lists it under `skipped`, and the commits behind it are still good.
  When the command asks for this commit, it is refused.
- **A definition with a name of the language refuses its commit,** as `set` and `rename` refuse such a name. An older version of Giulia can have saved a `struct Missing` before the language had one. One answer names each such
  definition with its file and its line, also when the file has the name with its number, as `Missing₄`. The store keeps nothing of the commit. Give each one another name with `giulia rename` in the store that saved the files.

## Where a definition came from

A small merge brings single definitions of another branch, and the store notes their origin
([store.md](store.md#the-graph-of-each-definition)). A commit can not say this: when it has the commit of the other branch as a parent, git takes all edits of this
branch as merged. So the program has a file `origins` ([decision 163](../../design/architecture-decisions.md#163-the-file-origins-in-git-says-where-a-definition-came-from)):

```
# origins
412 9c1e40d25a…7b
412(Int) 9c1e40d25a…7b
50 9c1e40d25a…7b
```

- **The first word** is the definition, with its name in the file `numbers`. A definition that the program does not have any more has its long number, such as
  `~k3f9a2m7qd`. The function, the struct and the group of a definition have a line too, when both programs had the same version of it.
- **The second word** is the hash of the files of the program from which the definition came. It is the text of the file `hash` of a commit.
- **The line names a program that git has:** the program of the small merge, or the nearest programs behind it that a `save` wrote, a `load` read or a commit of the server
  has. So commit the branch of the source before the small merge, or before the next save or commit of the target. A later merge in another clone then starts from the same program as in this store.
- **A definition has no line** when the merge of a whole branch brought the same program later, because the parents of the commit say this.
- **The file changes only with the program.** The second save of a program gives the same files, in each store, and a `collect` changes none of them.

A load gives the program the same entries. The program of a line can be in a branch that this store did not load yet. The entry then waits, and the load of this branch
gives it its place. Until then, a merge starts from an older program, and it can ask a question that an agent decided already. So load the branch of the source too,
when a merge asks about a definition that came from there.

## A git branch that follows

A branch of the store can have the setting `git`. Then the server makes a commit in a git branch for each move of the branch
([decision 156](../../design/architecture-decisions.md#156-a-git-branch-follows-a-branch-of-the-store)). A move is an edit, a merge, a `load`, or an edit by an instance.

```
$ git init --bare /srv/shop.git
$ giulia branch-settings main git=/srv/shop.git:main:program
{"branch": "main", "program": 12, "settings": {"git": "/srv/shop.git:main:program"}, "commit": "5b8e…"}
$ giulia set main --from 12 --message "round prices up, as the tax law says" < price.gl
{"program": 13, …, "commit": "c30f…", …}
$ git -C /srv/shop.git log -1 --format=%B
round prices up, as the tax law says

changed: compute_price(Int), test_compute_price()
```

- **The value is `<repository>:<branch>:<folder>`.** An empty folder is the whole repository. The server finds the whole path of the repository, and the value keeps it.
- **The commit has the files of `giulia save`** in this folder, also the file `origins`. The other files of the repository stay as they are.
- **The first commit** has the whole program. When the git branch has a program already, the branch of the store must have all its edits. Otherwise the setting is
  refused.
- **The text of a commit** starts with the text of `--message`. Without one, the first line says the command and the definitions, such as `set: wrap(Int)`. Below it are the
  source of a merge and the names of the definitions that the move changed or removed. With the setting `tests`, the lines `failed before:` and `removed tests:` name the tests that
  did not pass before too, and the tests that went away ([server.md](server.md#a-branch-whose-tests-must-pass)).
- **The author** is the person in the settings of git, as `git var GIT_AUTHOR_IDENT` says. The committer is `Giulia`.
- **Each commit has a row in `commits`.** So `giulia load` of a commit gives the program that the branch had.
- **A folder with files can not have the branch open.** The commit changes no file there, so git would show each file as changed.
- **The store pushes nothing.** A hook of git, such as `reference-transaction`, can send the commits to another place.

### A move and its commit

One request at a time moves a branch that has the setting. A branch without a setting has no lock and no cost. When the branch has also the setting `tests`, the tests run between the
steps 1 and 2, and step 2 occurs only when the setting holds ([server.md](server.md#a-branch-whose-tests-must-pass)).

| Step | What the request does |
| --- | --- |
| 1 | takes the lock of the branch, which is a file in the folder `moves`, reads the newest state of the store, and makes the edit in it |
| 2 | moves the branch, adds an entry to the table `waiting_commits`, and makes the answer without the commit and the tests, in one transaction. A fault in the answer changes nothing. |
| 3 | reads the newest commit of the git branch, and writes it into the entries. The log of the store then goes to the disk. |
| 4 | gives `git fast-import` one text with the commits of the first 50 entries. Git then moves its branch one time, so it has all these commits or none. |
| 5 | writes the folder of the git branch to the disk, deletes the entries, and adds the commits to `commits`, in one transaction |
| 6 | gives the lock free, writes the commit into the answer, runs the tests, and answers |

- **Only the files that changed go to git.** The server compares the numbers that git gives to the files. The holder keeps the text and the hashes of each file, so a move after an edit of
  one definition prints and hashes one file, and also the file `numbers` when a thing is new.
- **A process can end at each place.** The entry stays until git has the commit. The next move goes on with the list, and so does the next start of the server.
- **No commit comes two times.** Step 3 wrote the commit from which the try started. The next try looks at the commits behind this one. A commit with the author, the time and the text of
  the entry is the one of this entry, also when another writer has a commit on top of it.
- **A text for git that ends too early makes no commit.** It starts with `feature done`, so git waits for the line `done`.
- **The end of the server does not end git.** Git reads its text to the end, and leaves no lock file.
- **A loss of power loses no commit.** Git runs with `core.fsync=all`, and the steps 3 and 5 write the rest to the disk.

### When the commits wait

A fault of git refuses no move. The branch moves, its entry waits, and the answer says why:

```
{"program": 14, …, "waiting_commits": {"count": 1, "reason": "git finds the lock /srv/shop.git/refs/heads/main.lock; …"}, …}
```

`giulia branches` has the same field. The next move, the next start of the server, and the command `branch-settings` with the same value try again.

| Why the commits wait | What an agent or a person does |
| --- | --- |
| Another writer changed files of the program. | `giulia load <folder> <new branch> <commit>`, and then `giulia merge <new branch> main` |
| A lock file of git is there. | The server deletes a lock file that is older than the last start of the computer, on a disk of this computer. A person must delete each other one, when no git runs. |
| A folder has the branch open. | `git switch` to another branch in this folder |
| Git gives another fault, or its command is not there. | The reason has the message of git. |

- **A move that waits is short.** The server looks for a lock file before it prints a program. After another fault of git, it tries one commit, and goes on with the others when git takes it.
- **A commit of another writer that changed only other files** stops nothing. The next commit goes on from it.
- **A change of another writer comes into git with a merge commit.** The commits that waited before the merge in the store go on from the last commit of the store. The commit of the merge has the
  other commit as its second parent. So git has the work of both, and no commit takes the work of the other writer back.
- **`collect` keeps each program that waits,** by a row in the table `kept`.
- **`giulia delete-branch` is refused while commits wait.** The empty setting `git=` takes the setting away, and the answer has the number of these commits as `dropped_commits`.

## The files

| File | What it does |
| --- | --- |
| [SavedText.gl](../../../compiler/SavedText.gl) | the text of each thing and of each group, and the file `numbers` |
| [Load.gl](../../../compiler/Load.gl) | the way back from the files of one program to its things |
| [Save.jl](../../../src/Save.jl), [SaveAnswer.gl](../../../server/SaveAnswer.gl) | `save` in each server: the files in the folder, and the refusals |
| [SavedOrigins.gl](../../../server/SavedOrigins.gl) | the file `origins`: its lines from the entries of a program, and the entries from its lines |
| [Git.jl](../../../src/Git.jl), [Load.jl](../../../src/Load.jl), [LoadAnswer.gl](../../../server/LoadAnswer.gl) | `load` in each server: the commits and the files through the command `git`, and a program for each commit |
| [BranchMove.gl](../../../server/BranchMove.gl) | the lock of a branch, the list of the commits that wait, and the text of a commit |
| [GitBranch.gl](../../../server/GitBranch.gl) | the commits of the list in git, and the reasons why they wait |
| [BranchSetting.gl](../../../server/BranchSetting.gl) | `branch-settings` and `branches` |
| [Sha1.gl](../../../server/Sha1.gl) | the number that git gives to a file, so the server knows which files differ |

The tests are [SaveTest.jl](../../../test/SaveTest.jl), [LoadTest.jl](../../../test/LoadTest.jl), [LoadServerTest.jl](../../../test/LoadServerTest.jl), [SavedOriginsTest.jl](../../../test/SavedOriginsTest.jl) and
[GitBranchTest.jl](../../../test/GitBranchTest.jl), and the random comparisons `loads`, `exchange`, `git-merges` and `git-moves`
([testing-guide.md](../../guide/testing-guide.md#the-random-comparisons)).

## Limits of today

- A merge with conflicts names no program. When another agent changes one of the two branches before the decision comes, the decision is about
  the newer programs.
- A thing that comes back without its number is another thing. The definitions that used the old one keep their error until `giulia bind`.
- **Two programs with equal files have one hash.** For example, a branch changes a text and then changes it back, so its last program has the files of an older one. After a load, an
  entry about one of the two can name the other one. The texts are the same, but the next merge can start from another program.
- **"Git has a program" means that `save` wrote it,** or that the server made its commit. When nobody commits the files of a `save`, a line names a program that no other store can get. The entry then waits in the other store,
  and a merge there starts from an older program.
- **A commit that waits can be unknown to git.** The server prints a program for git when it starts to write the commit. When a save or a commit of the target comes before this, the line names an older
  program of the source, and this file does not change later. A merge in another store then starts from the older program. So look at `waiting_commits` of the source before a small merge from it.
- **A definition can look moved** when a store loads its small merge first and the branch of the source in a later command. The two programs then have two keys for its
  place.
- The server in Julia does not know the file `origins`, and refuses a commit that has it.
- The system needs the commands `git` and `sh` for `load`, and `git` for a git branch that follows.
- A git branch that follows makes the store larger: `collect` keeps each program that git has, so it keeps each move.
- An old program is not in memory, so each commit of a long list takes the time of a print of the whole program. In a program of 10,000 functions this is about 0.3 s, and the moves of the
  branch wait for the end of the list. A merge into a branch that did not move since the start of the other one takes this time too, because the server then reads the program of the other branch.
- A hook of git that does not end stops the moves of the branch.
- When somebody kills git in the middle, git can leave a file `fast_import_crash_<number>` in the repository. Nobody deletes it.
- **`load` takes only files with the text that this version of Giulia writes.** An older version can write a definition in another way, such as `div(a, b)` for `a ÷ b`. The new version then says that another program
  would come from the file, and it shows the first other line of each of the first three files, as the file has it and as this version writes it. To change such files, load them with the older version, and save the branch with the new one from the same store.
- The files `numbers` and `hash` change in many commits, so a person who reads a commit sees them beside the definitions.
