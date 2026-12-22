# A program in git

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [program.md](../compiler/program.md), [architecture-decisions.md](../../design/architecture-decisions.md)

The store keeps no history, and it is no place to share work between machines. Git does both
([decision 70](../../design/architecture-decisions.md#70-git-has-the-program-as-text-with-the-numbers)). This document says which files a program
has in git, and how a program comes back from them.

## From the store into git

A program goes into git as a few kinds of files. `giulia save` writes them, and the agent commits them with `git`.

| File | What it has |
| --- | --- |
| `motion.gl` | the text of the group `motion.gl`, in the order of its things. Each definition and each field has its number. A use has one only when `giulia show` writes it too. |
| `numbers` | the long number of each thing, so that another store has the same things |
| `hash` | the hash of all other files. `sha256sum model/*.gl *.gl numbers \| sort -k 2 \| sha256sum` gives it too, with the order of the bytes. |

```julia
# motion.gl
function wrap₄₁₂(position::Int)
    return rem(position, LIMIT)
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

- **The files say all about a program** but the keys of the places.
- **The line `function wrap₄₁₂ end`** is in a file only when the function has a comment or no method, or when it does not stand directly before its first method in the
  order of the files. Otherwise its place is there.
- **Two groups with one name** have their numbers in the names of their files, as in `motion₅₀.gl`.
- **Git stops at each merge where both sides changed the program,** because both changed the line in `hash`. So git never puts two texts together in a way that gives a name
  another meaning. `giulia merge` makes this merge.
- **A save writes only files with another text,** and deletes the files of groups that went away. After an edit of one definition these are the file of its group and `hash`.
- **A save does not destroy the work of a person.** It is refused when the folder has files that no save wrote, or that changed after the save. When `hash` has the marks of a conflict, git
  has both versions, so the save writes over the files.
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
- **A thing that did not move keeps its place.** The files have only the order. The load keeps the keys of the longest list of things in the right order, and the others get new
  ones.
- **A branch loses no edit.** It gets the program of the commit only when this has all edits of the branch. Otherwise the load is refused, and the agent loads the commit into another
  branch.
- **A commit whose files do not fit to `hash`** has no program, because somebody changed them by hand. The answer lists it under `skipped`, and the commits behind it are still good.
  When the command asks for this commit, it is refused.

## The files

| File | What it does |
| --- | --- |
| [SavedText.gl](../../../compiler/SavedText.gl) | the text of each thing and of each group, and the file `numbers` |
| [Load.gl](../../../compiler/Load.gl) | the way back from the files of one program to its things |
| [Save.jl](../../../src/Save.jl), [SaveAnswer.gl](../../../server/SaveAnswer.gl) | `save` in each server: the files in the folder, and the refusals |
| [Git.jl](../../../src/Git.jl), [Load.jl](../../../src/Load.jl), [LoadAnswer.gl](../../../server/LoadAnswer.gl) | `load` in each server: the commits and the files through the command `git`, and a program for each commit |

The tests are [SaveTest.jl](../../../test/SaveTest.jl) and [LoadTest.jl](../../../test/LoadTest.jl), and the random comparisons `loads` and
`exchange` ([testing-guide.md](../../guide/testing-guide.md#the-random-comparisons)).

## Limits of today

- A merge with conflicts names no program. When another agent changes one of the two branches before the decision comes, the decision is about
  the newer programs.
- A thing that comes back without its number is another thing. The definitions that used the old one keep their error until `giulia bind`.
- The system needs the commands `git` and `sh` for `load`.
