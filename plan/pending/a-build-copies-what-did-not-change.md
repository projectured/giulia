# A build copies what did not change

> **Status (2026-12-29):** approved by the owner on the same day: the plan, step 1, and the store as the only source of a build. Step 1 is done, and both of its limits hold. Steps 2 to 4 each start and land only with the word of the owner. **On 2026-12-30** the owner decided that step 4 does not start now.
> The owner approved step 2 on its branch on the same day (18:22, in the window of the coordinator), without a land.
> The details below are proposals of the assistant. Those of [section 3.1](#31-what-the-store-keeps) came after the approval.

## 1. The goal

After a small change, `giulia build` of the whole editor needs 8 s. The file has 137,291 functions, and the change gives two of them new code. A person or an agent waits for these 8 s after each change.

**The goal:** a build after a change of a body, or after a new function, needs **at most 2 s**. The file has the same bytes as that of a complete build.

## 2. Where the time goes

Measured on 2026-12-29 with the server a979845a0, for x86-64 with `--small`, in a job with 8 GB and 3 processors, on a computer with other work. Three builds after a small change needed 7.8 to 8.5 s. The parts come from 1,578 samples of a fourth one.
All of its work is in one process.

| Step | Time | The work repeats for |
| --- | --- | --- |
| find the functions that belong in the file (`find_executable_slots`) | 4.6 s | each function |
| make the texts of the conditions (`make_condition_table`) | 1.7 s | each function |
| make the names (`make_shown_names`) | 1.1 s | each function |
| ask the store for the place of each code (`use_code_for!`) | 0.3 s | each function |
| join the code (`add_block!`) | 0.2 s | each function |
| other small steps | 0.3 s | |
| write 83 MB (`write_executable`) | 0.06 s | |

**So the write is fast, and a file that is only written in another way saves nearly nothing.** Two functions changed, and the build does the work of all others again.

**The store has the code of each function already.** To join all blocks of code from the store and to write them needs 0.08 s, measured with 143,180 blocks and 74 MB. The list, the names and the texts are not in the store, so each build makes them again. They have 16 MB in the file.

## 3. How it works

The store keeps the parts of the last builds. The next build compares its program with the program of a kept build and makes only the parts that changed:

```
   the store                                             the new file
   ┌──────────────────────────────┐                     ┌──────────────────────────────┐
   │ kept build: the list,        │ ── kept parts ────► │ the list, the names,         │ ◄── new parts of 2 functions
   │ the names, the texts         │                     │ the texts                    │
   ├──────────────────────────────┤                     ├──────────────────────────────┤
   │ the code of each function,   │ ── each block ────► │ the code of 137,291          │
   │ as today                     │                     │ functions                    │
   └──────────────────────────────┘                     └──────────────────────────────┘
```

A build never reads an older executable. So it makes no difference whether a person deletes, moves or changes such a file. The new file never holds old code.

### 3.1 What the store keeps

One row for each kept build, in a new table:

- the program, the start function, the safety level, the processor and the compiler of the build,
- for each function of the file: the number of its answer, the place of its code, its names and texts, and its *reason* ([section 3.2](#32-when-the-list-of-the-functions-stays)).

**The size** is about 16 MB for the whole editor. The store of the editor has 1.5 GB, so this is 1 %. SQLite needs 0.07 s to write such a row and 0.01 s to read it, measured with a small script.

**Which rows stay:** a new build takes the place of the kept build of the same branch, start function and options. The store has at most 8 rows, and the oldest one goes away first. `collect` deletes all rows, because it gives the programs other numbers. The next build is then a complete one.

**Which row a build uses:** that of its own branch with the same start function, safety level and compiler, or else the newest one of another branch. So the first build of a new branch uses the row of the branch that it comes from. The names and the texts do not depend on the processor or on `--small`, so these options have no row of their own. Without such a row, the build is a complete one. It needs 8 s and
gives the same file.

### 3.2 When the list of the functions stays

Each function is in the list for a reason: the function that named it first. The search goes from the start function outward, so each reason is itself in the list for an earlier reason. The type of a value has a reason too: the function that makes such a value first.

```julia
function show_title(stream)
    title = trim(stream.name)          # show_title is the reason of trim
    return write_title(title)          # write_title has another reason: show_window named it before
end
```

| What the edit does with `show_title` | The list |
| --- | --- |
| other text or numbers, the same calls | stays |
| it calls one more function that is in the list | stays |
| it does not call `write_title` any more | stays: the reason of `write_title` is still there |
| it calls a new function `shorten` | `shorten` is added, and what it calls |
| it does not call `trim` any more | **a new search:** perhaps nothing else needs `trim`, and then the file must not have it |

**A new search is also necessary** when the edit gives the program a value of a new type or a new open call, changes the result type of a function, or changes the list of the methods of an open call. Then methods
that were left out can become necessary. The code of an open call itself can change: it has a copy of each small method, and another body of such a method changes only this copy. A new search is the way of today, so a rule that is too careful costs time and never a wrong file.

### 3.3 When the texts and the names stay

The build compares its program with the program of the kept build. The store lists the definitions that differ between two programs, also of two branches.

**The build copies the names and the texts of a function** when the code of the function has the same answer, and when its own definition did not change. This holds only when each difference between the two programs is one of these:

- another body of a method, with the same name and the same types of the arguments,
- a new or a deleted definition whose name no other definition has,
- any change of a group, because no text of the file names a group.

After any other difference, the build makes all names and texts again. Examples are another name, an edit of a struct, or a change of a macro.

**The second rule is necessary** because a name is shown with its number when two definitions have it. A second function `split` in another group changes the shown name of the first one from `split` to `split₁₂`, and also each text with this name, although no code of the first one changed.
The first form of this plan did not see this case (found on 2026-12-29, before the code).

**Always made again:** the texts of the conditions of a struct, and those of a function that a macro defines. Their text comes from another definition than that of the function.

This rule does not depend on the list. So a build with a new search saves these 2.7 s too, for example after a new type.

### 3.4 The order in the file

Today the texts and the names lie in the order in which the search found the functions. This order depends on the way of the search. In the new form they lie in the order of the numbers of the functions, as the code does already. So both ways give the same bytes. All files change one time.

## 4. What it gives

Calculated from the table in section 2, not measured:

| The change | Today | With this plan | Share of the last 400 commits of ProjecturEd |
| --- | --- | --- | --- |
| only bodies | 8 s | 1.0 to 1.3 s | 28 % |
| new functions | 8 s | 1.0 to 1.3 s when they make no new type and no new open call | 24 % |
| a function is deleted | 8 s | about 5 s | 15 % |
| a new type or constant | 8 s | about 5 s | 28 % |
| a type or constant is deleted | 8 s | about 8 s | 5 % |

- **Most of the rest is one question for each function:** did its answer change? This needs 0.6 to 0.9 s of the 4.6 s of the search. So the first estimate of the assistant, 0.4 s, was too low.
- **The shares are rough.** They come from the text of the changes. A commit of ProjecturEd changes 71 lines in the median, and one `set` of an agent changes less, so its share of simple edits is larger. Step 1 measures it.
- **The first build of a start function in a store does not get faster.**

## 5. The steps

Each step lands after its own word of the owner, and step 1 does not land. **Steps 2 and 3 land together** (the owner, 2026-12-29), so the long proofs and the measure in a quiet place run one time, after step 3.

- [x] **Step 1: the probe.** Two numbers:
  how many edits keep the list or only add to it, for 100 edits of one function in the whole editor and for the last 150 commits of the compiler and the server, from the lists in the files that today's `build` makes; and the time to ask each of the 137,291 functions whether its answer changed.
  *Done when* the plan has both numbers. If less than half of the edits of one function keep or only extend the list, or if the question needs more than 1.5 s, the plan goes back to the owner.
  - **Changed on 2026-12-29:** the commits of the compiler and the server are sorted by their text, and not loaded. The server is not an executable of `build`, so it has no list of its own to compare. The edits of the whole editor give the exact check of the rule.
  - **Done: the real edits.** The last 120 commits of ProjecturEd and the last 150 commits of the compiler and the server, without merges. The table counts each function whose body changed and whose head stayed. A script compares the names of the calls before and after:

    | What the edit does with the calls of the function | ProjecturEd, 627 bodies | Compiler and server, 966 bodies |
    | --- | --- | --- |
    | the same calls | 38 % | 38 % |
    | only more calls | 12 % | 38 % |
    | removes a call of a function that has other uses | 14 % | 18 % |
    | calls a new constructor | 7 % | 1 % |
    | removes a call of a function that the same commit renames or deletes | 29 % | 5 % |
    | removes the last call of a function that stays | 0 % | 0.3 % |

    106 of the 184 edits with a renamed or deleted function are in one commit of ProjecturEd. The script sees only names. It does not see a new open call, a new type of a result, or which function is the reason of another one.
  - **Done: 100 edits in the whole editor**, 20 of each kind, each in one function that a script chose with a fixed seed, and a longer function more often. After each edit the server searched the 124,480 entries of the list again, and a script
    compared the result with the rule of [section 3.2](#32-when-the-list-of-the-functions-stays).

    | The edit | The list stays | The list only grows | A new search |
    | --- | --- | --- | --- |
    | another text or number | 20 | 0 | 0 |
    | a new function and a call of it | 0 | 20 | 0 |
    | one more call, with the arguments of the function | 16 | 1 | 3 |
    | a call less | 13 | 0 | 7 |
    | a call replaced by one of a random function | 5 | 0 | 15 |
    | **all** | **54** | **21** | **25** |

    **The rule was right each time:** in all 75 edits without a new search, the list of the rule and that of the complete search had the same entries. 45 more edits of a random call had an error, and the server refused them.
  - **The causes of the 25 new searches:** the edit removed the only reason of an entry (10), it added a new open call (9), or both (6). In 24 of them the new list differs by one to eight entries, and no type is new or gone. In the last one, 997 entries differ.
    In only 1 of the 16 edits that removed a reason, the entry stayed in the list, because another function names it too. So a second reason for each entry would save almost no search.
  - **With the shares of the real edits:** about 55 % of the edits of ProjecturEd and about 80 % of those of the compiler and the server keep or only extend the list. This is calculated: each edit with a new constructor or a renamed function counts as a new search. A replaced call
    of a real edit is less harsh than one of a random function, so these shares are more likely too low.
  - **Done: the time of the question.** The server asks each of the 136,229 entries whether its answer changed in **0.67 s**: 0.2 s to load the names of the entries, and 0.47 s for the answers. The whole request needs 0.8 s. Seven runs gave nearly the same times, three of them after a new function,
    in a job with 3 processors on a computer with other work. The store had the answers of a usual build with the same compiler. Without them, after a change of the compiler, the question needs 16 to 18 s.
  - **Both limits hold:** 75 of 100 edits need no new search, and the question needs less than 1.5 s. The numbers of [section 4](#4-what-it-gives) stay as they are.
- [ ] **Step 2: the table of the kept builds, the new order, and the texts and names that stay.** *Done when* a build after another body needs at most 5.7 s in the measure of section 2.
  - **The code is written** ([KeptBuild.gl](../../server/KeptBuild.gl), decision 315). A row of the whole editor has 16.3 MB: 13.4 MB of names, 0.2 MB of conditions and 2.7 MB for the entries.
  - **The proof of the comparison itself:** five rules of the code were broken on purpose, one at a time, and the comparison `build-texts` must show a difference for each one. The first form of the comparison found three of them. It had no merge that brings a second definition of a name, and the
    condition of its struct was so short that the compiler copied it into its callers, which changes their code.
    The second form had the branches of the merge in the wrong order, so it merged into the branch that no build took next.
  - **Rough numbers, on a computer with much other work (load 19):** a build after another body needs 8.9 s in the median of 4 builds, before the step 13.2 s. The names and the texts need 0.7 s in place of 4.1 s.
  - **Found in the whole editor:** a `set` without the name of a group puts a new function into a new group. The first rule took this group for a definition that can change other texts, so the build made all texts again. A group does not count now.
- [ ] **Step 3: the list that stays or grows.** Started on 2026-12-29 with the word of the owner, on the branch `build-copies-parts`. *Done when* a build after another body, and one after a new function, need at most 2 s, and a build with a new search is at most 2 % slower than after step 2.
  - **The code is written** ([KeptSlots.gl](../../server/KeptSlots.gl), decision 315, which covers steps 2 and 3 now). The search notes the reason of each entry in the maps that it had already, so it has no new list.
  - **The rule of step 1 had a small hole:** it took a type as known when the list had only an open form of it, such as `Vector{<:Item}` in the braces of another type. The code asks the functions of the search itself what a changed code needs, and compares this with the lists.
  - **More careful than step 1:** a new method of an old function, a deleted definition, a new name and each change of a struct or a constant lead to a new search. Step 1 changed only bodies and added functions, so its numbers stay.
  - **Two lists never stay,** because their size depends on more than the reasons: a build that left out the function for the text of a value, and one in which `ended Any` came after other slots `ended …`.
  - **A fault of step 2, found while step 3 was written:** a row of a kept build named only the compiler. The rules for the texts and for the list are code of the server, so a new server with the same compiler would have taken the parts of an old row. A row names the program of the server now.
  - **The tests on 2026-12-29:** the comparisons `build-texts` with 24 rounds (647 files) and `builds` with 12 rounds (175 files) found no difference. `BuildTest` and `ExecutableSlotsTest` passed.
  - **The proof of the tests:** each rule of the list was broken on purpose, and a test must find it. The tests found 7 of 10. New edits in [KeptBuildTest.jl](../../test/KeptBuildTest.jl) are for the others: a method behind an open call that gives another type, a text for the end of a run that
    becomes valid, and two such texts that a search finds in the other order. With them and with the edits of small methods behind an open call, the tests find each of the 13 rules of the list and of the texts.
  - **An edit of a small method behind an open call kept no list at first,** because the open call has a copy of the method. In the whole editor, `get_document_title` of the measures is such a method. The code of an open call can change now. One more rule came with it: the code must name the same slots
    outside of the file as before, because the table of the file has a place for each of them.
  - **The functions that compute constants keep their texts too.** The build made the texts of 854 constants again each time, 0.5 s of 2.1 s.
  - **The first edit that makes a small method larger than 20 nodes can need a new search:** the copy in the open call goes away, and this copy was the reason of the names in it. A second reason would save this one search, and the plan does not have it. The next edits of the method keep the list.
  - **The whole editor against step 2, on 2026-12-30 with other work on the computer (load 11 to 14),** in one job with two fresh copies of the same store:

    | The build | After step 2 | After step 3 |
    | --- | --- | --- |
    | after another body | 6.29 s, 47.6 G instructions | 1.79 s, 14.0 G |
    | after a new function | 5.88 s, 47.6 G | 2.19 s, 14.4 G |
    | with a new search | as above | 5.99 s, 46.3 G |
    | without an edit | 5.71 s, 47.6 G | 1.67 s, 13.5 G |
    | the first one of a store | 262 s | 268 s |

  - **An earlier comparison said that a new search is 4 to 9 % slower, and it was wrong.** Its store had the answers of two versions of the server, so the search read twice as many rows. Both servers must have a fresh copy of the same store.
  - **One of four builds after a new function needed 9.7 s.** The edit made `get_document_title` larger than 20 nodes, which is the case above.
  - **The size of a row** is 18.2 MB.
  - **The first exact run showed a cost in each request:** 42,000 to 95,000 instructions more than on `main` (40c4241c7), so `show main wrap` was 2.3 % worse and the tests with no change beside an error 3.9 %. The cause was the text of the new table with its 16 columns, which each process reads when it opens
    the store. The table has six columns now, and the cost is half: `show main wrap` is 1.2 % worse, and the tests beside an error 2.1 %, from 2,449,000 to 2,500,000 instructions. This row is over the limit of 2 %. **The owner approved the land with this row on 2026-12-30.** If another row is more than 2 % worse after the merge with `main`, the owner decides again.
  - **The gain in the exact rows:** a build of the compiler after an edit of one function needs 339 M instructions in place of 1,326 M, one without an edit 240 M in place of 1,228 M, and one with 2000 methods behind open calls 149 M in place of 307 M.
  - **The whole editor against `main` (40c4241c7), on 2026-12-30 with load 13 to 17,** in one job, the median of 4 builds each:

    | The build | `main` | The branch |
    | --- | --- | --- |
    | after another body | 8.20 s, 67.5 G instructions | 2.01 s, 13.9 G |
    | after a new function | 8.30 s, 67.7 G | 2.27 s, 13.7 G |
    | after a new function, when the search starts again (1 of the 4) | as above | 12.4 s, 44.9 G |
    | with a new search | as above | 6.20 s, 44.8 G |
    | without an edit | 8.10 s, 67.1 G | 1.72 s, 13.6 G |
    | the largest memory of the server with its request | 3,423 MB | 3,225 MB |

    The build of 12.4 s was the first search after the start of the server, so it read its data from the disk. Its processor time was 8.3 s.
  - **The first build of a store needs the same time as on `main`:** 245 and 240 s on `main`, 234 and 242 s on the branch, with 505, 485, 482 and 504 s of the processors. Both servers started with empty tables of answers. An earlier measure gave 249 and 254 s against 270 and 276 s. There, the server of the branch had
    dropped the old answers because the form of the store is new, and that of `main` had kept them, so it wrote fewer texts. So the first build after the land needs up to 27 s more, one time for each store.
  - **20 random edits of the whole editor,** each with a complete build beside it, with the last form of the table (c2cb0951f, load about 15): all files have the same bytes. Three pairs of builds at the same time on two branches gave the same bytes too: each build wrote a new file and ended with exit code 0. The build of a program with an error (a tuple type with 5 numbers in the place of 4)
    ends with the same text as on `main`, and it writes no file.

    | The edits | Builds | The time |
    | --- | --- | --- |
    | the list stays: 3 with another value, 3 with a new function, 2 with a call less, 2 with a call more | 10 | 1.97 s in the median, from 1.75 to 2.17 s |
    | a new search: 3 with another call in the place of one, 1 with a call less, 1 with a call more | 5 | 5.2 to 5.8 s |
    | a new search and all texts again: 3 new names, 2 new structs | 5 | 8.1 to 8.5 s |
    | a complete build beside each one | 20 | 8.4 to 9.6 s |

    The two edits with a new struct came directly after an edit that took a new name away, so their builds had to make all texts again. A run of 20 other edits before the change of the table gave the same bytes and the same count. The first script counted 11 there, because it read an old file when its second build failed.
  - **Stopped builds of the whole editor:** signal 9 stopped 10 builds, from 0.10 to 1.58 s after their start. The agent got "the process of the request ended with the signal 9". Each next build needed 1.6 to 2.0 s and gave the bytes of a complete build. The first form of this proof stopped no build, because it
    looked for a process with the name `request`, and a build has the name `giulia`.
  - **Two faults that these edits showed.** The code did not have the rule of [section 3.2](#32-when-the-list-of-the-functions-stays) for the result type of a function. And the type of the result of a method had this method as its reason, so each later edit of the method led to a new search. Both are
    corrected. No comparison found a file with other bytes.
  - **The functions for the texts of values** lie in the order of the numbers of their types in the file. Before, they had the order of the search.
  - **On top of the joined land of the language (c8574b3c6), 2026-12-30.** The merge had conflicts only in the list of the decisions and in that of the test files. The seed grew by 0.7 % to 6,181,975 bytes. 24 rounds of `build-texts` and 12 of `builds` found no difference, and 7 test files with 2,174 checks pass.
    - 20 new edits of the whole editor, at a load of 22: all files have the same bytes. 11 kept the list, with 3.0 s in the median (2.3 to 4.2 s). 9 searched again, 6.5 to 12.8 s. A complete build needed 12.4 s. The computer was busier than in the run above, so the two runs can not be compared; a build that keeps
      the list needs 24 % of a complete one here and 22 % there.
    - The exact rows, in instructions: a build after an edit of one function 1,371 M → 349 M, without an edit 1,273 M → 249 M, without an edit and with 2000 methods behind open calls 308 M → 149 M.
    - The short requests need 0.9 to 1.8 % more than on c8574b3c6. Against the records on `main`, which are from 2026-12-25 to 12-27, `show main wrap` is 2.2 % worse, `show main wrap State work_1` 2.2 % and `uses main wrap` 2.3 %, because c8574b3c6 itself is 0.9 to 1.5 % over them. **The owner approved
      the land and the push with these three rows and the one above on 2026-12-30.** Another row over 2 % needs a new question.
- [ ] **Step 4: the known places of the code.** The kept build knows the place of each block, so the build does not ask the store for each one, and it reads the blocks together. *Done when* the same builds need 0.3 s less than after step 3. If the gain is smaller, the step does not land.

- [ ] **Step 5: the log of the store stays small,** on the branch `log-of-the-store` ([section 5.1](#51-the-builds-of-the-converted-editor)). *Done when* the log is below 64 MB a few seconds after a `load`, and after the end of a request that reads an old state. **It waits:** the proof run did not show that a large log makes a build slow. Its sure gain is the space on the disk: 1.5 GB after a `load` of the editor, until the next edit.
  - The keeper tried to make the log empty only after 64 MB more. A `load` writes its program in one transaction, so each try before its end failed, and no try came after it.
  - Now the keeper tries again after each second while the log has 64 MB. Such a try waits for nobody, and it comes only when the database has all of the log.
- [x] **Step 6: a build writes only the rows that changed,** on the branch `rows-of-a-build`. The coordinator gave the order on 2027-01-02. *Done when* a build after an edit gives the same bytes as a complete build and no row is missing, also after an edit that leaves a function out, after a merge and on another branch.
  - The row of the last build says whether its rows of `build_readers` are in the store. `collect` deletes both together. So a build reads the closures only from the codes that the last build did not have.
  - A second build of the same program writes no row.
  - **Shown on 2027-01-02:** `build-texts` with 60 rounds and 1,603 builds, and `builds` with 20 rounds and 413 builds, found no difference. In the editor, a build after an edit needs about a third fewer instructions ([section 5.1](#51-the-builds-of-the-converted-editor)). It waits for its land.
  - A build that uses the last one can write a few rows more than a complete build: it asks for the code of each function of the last build and compares the result types of the changed ones (`find_kept_slots!`), and a function can have left the program. The builds before this step wrote these rows too. Such a row can only make an edit compute one answer more.
- [ ] **Step 7: the search starts from what the edits changed.** Only a design ([section 5.2](#52-a-design-the-search-starts-from-what-the-edits-changed)). It needs the word of the user.

**What each of the steps 2 to 4 must show:**

- **The same bytes.** After each random edit, the comparison `builds` makes the file two times: with the kept builds, and then as a complete build, after it deleted the rows of the table. Both files must be equal. The edits also delete calls, rename things, add types and methods, and change a struct.
- **The whole editor:** 20 edits of different kinds, each with both files.
- **A row that does not fit:** a row of another branch, of a program that a branch left again, of another compiler or other options, a build that signal 9 stopped, two builds at the same time, and `collect` between two builds. The result is always the file of the complete build.
- **A guard:** a new row of the exact measures, "a build after another body, 2000 methods behind open calls".
- **The exact run starts with fresh numbers of the functions.** Delete `build/slots` before it. The build of the server keeps the old numbers in this file, and the server copies one mark for each number at each question. On another branch this gave 4.7 % for a build with 2000 open calls without a change of the code. When the branch takes `main` with the repair of `src/ServerBuild.jl` (4f020615b), this step is not necessary.
- **The cost:** an edit without a build does no more work than today, and the store of the whole editor grows by at most 20 MB for each kept build.

### 5.1 The builds of the converted editor

*Measured on 2027-01-02 with `main` 0b9c4b060, 4 processors, one run, and other work on the computer.* The editor of ProjecturEd after the conversion has about 160,000 codes in its file of 174 MB, and its store has 3 GB.

| The build | Time |
| --- | --- |
| a build after an edit of one function, in one run | 10.6 to 11.2 s |
| the same, in two other runs | 5.7 to 7.3 s |
| a build without an edit, behind a complete build | 15.1 s |

**Why one run is twice as slow as another one,** measured on 2027-01-02:

- **The server.** In the fast run, the server had loaded the program itself, so the holder of the branch had the records of all codes in its memory. A server that opened the store again reads them in each build: 3.2 s in place of 0.8 s for the numbers of the codes. Each such build pays this again, because its process ends.
- **The other work on the computer.** `write_code_rows!` does the same work in both runs, and it needed 3.3 s at a load of 21 and 1.8 s at a load of 7.
- **Not the log of the store,** and not the limit of the memory: with a limit of 12 GB the builds needed 10.2 to 13.1 s, and with 8 GB 11.6 to 13.1 s when no page came back from the disk.

So the instructions of the programs are the measure here. A server that opened the store again needs:

| The build | Without step 6 | With step 6 |
| --- | --- | --- |
| after an edit | 100 and 104 G | 68 and 69 G |
| without an edit | 102 G | 51 G |

Both servers had `main` 0b9c4b060 and the same store. The first build of a new version of the server makes all parts again, because the kept build has the number of its server.

**The parts of a build after an edit** in such a server, without step 6, as shares of the processor time:

| The part | Share | The step that makes it smaller |
| --- | --- | --- |
| the search for free memory | 34 % | a work of its own |
| the number of each code (`find_question_answer!`) and the names (`load_names!`) | 22 % | step 7 |
| the rows of `build_readers` | 21 % | step 6 |
| the places and the join of the codes | 7 % | step 4 |
| the system for the other threads | 6 % | |
| the records of the answers | 3 % | |
| all others | 7 % | |

The parts of a build of 5.65 s after an edit, from a profile of one of the fast runs:

| The part | Time | The step that makes it smaller |
| --- | --- | --- |
| the rows of `build_readers` for the closures and the constants (`write_code_rows!`) | 1.81 s | step 6 |
| the list of the functions (`find_kept_slots!`): the number of each code 0.80 s, the names of the slots 0.40 s | 1.28 s | step 7 |
| the places of the codes, and the join of the codes | 0.87 s | step 4 |
| the sizes of the frames, the number of the build and small steps | 0.74 s | |
| the records of the answers and what they read | 0.27 s | |
| the names and the texts of the functions | 0.21 s | |
| the row of the last build, and the write of the file | 0.2 s | |
| the start and the end of the request | 0.2 s | |
| LLVM | below 0.05 s | |

**Calculated from this table:** with step 6, this build needs about 4 s in place of 5.65 s. With step 7 it needs about 3 s. The goal of 2 s needs step 4 too.

### 5.2 A design: the search starts from what the edits changed

*A proposal of 2027-01-02. Nothing is built.*

**The problem.** A build after an edit asks the store for the number of each of the 160,000 codes of the file, and compares it with the number of the last build. Mostly one to five of them are other ones. In a server that loaded the program itself, this needs 0.80 s. In a server that opened the store again, it is 18 % of the build, about 18 G instructions, because the build reads the records of all codes. It grows with the program.

**A small example.** The program has `area(square::Square)`, and 159,999 other functions. An edit changes its body. The check of the edit writes a new state for the answers about `area`, and for no other function. So the store knows already where the search can start.

**What the build would do:**

1. It reads which questions got a state between the program of the last build and the new one. `list_changed_states` in [ProgramVersion.gl](../../parser/ProgramVersion.gl) does this for a program that changes itself.
2. It goes from each answer that is another one to its readers in `build_readers`, and it stops at each answer that is the same (`walk_changed_answers!` in [BuildReaders.gl](../../server/BuildReaders.gl)).
3. The codes that it finds are the changed ones. Each other function keeps the number of its code from the last build.

**What it must read:**

- **The states of the checks between the two programs.** The table `states` has the question first in its key, so this search reads all states of the store. SQLite read the 1,242,470 states of the editor in 0.05 to 0.06 s, so the store needs no new list and no index.
- **The rows of `build_readers`.** Only a program with the compiler has them. Each other program keeps the search of today, or its builds must write the rows too: 1,656,079 rows with 26 MB for the editor of ProjecturEd.

**What can go wrong:**

- **A missing row gives a wrong file.** Today a missing row costs a build nothing, because it compares each code. With this design, the file would hold old code, and nobody would see it. This is the largest risk. The comparison `build-texts` checks the rows after each build since step 6, and the bytes of the file against a complete build.
- **A change that no edit made.** The file of a C library can change between two builds, and the version of the compiler or a setting too. A kept build belongs to one server, so the compiler and its settings are safe. The libraries need a test of their own before the search starts.
- **A last build that is far away,** such as that of another branch or from before a large merge. Then the list of the states is long. From some number of states on, the search of today is faster, so it must stay as the second way. Two ways for one result need a comparison for each.
- **The number of the states that an edit writes.** The search compares one answer for each of them, also when the answer stays the same. Two changes of the compiler matter here. With fault 413, all functions that call each other in a circle take their answers together, and the largest circle of the editor can have thousands of functions.
  Fault 786 is that an edit of a method of `::` asks for the description of 6,389 types again. Both make the list longer, and not the walk: the answers stay the same, so it stops at once.

**The price:** an edit writes nothing more, and the store gets no new table, because the rows are there since [decision 347](../../documentation/design/architecture-decisions.md#347-a-program-with-the-compiler-has-a-list-of-what-its-code-read). This holds only for a program with the compiler.

**What it saves:** about 18 G of the 68 G that a build after an edit needs with step 6, so about 50 G stay. This is calculated from the profile. The names of the slots (4 % of the build) stay, because the next steps of the build need them.

**Another way for the same work:** the holder of the branch keeps the records that a build read, as it keeps those of a plan of tests. This saves the read from the store, 2.3 s of the 15 s on processors in the profile, and it can not give a wrong file. It costs memory: a holder that had all records had 2.9 GB, and one without them 0.7 GB.

**The recommendation:** build it only after step 6 and after step 4. Step 4 is smaller, 7 % of the build, but a fault in it can not give a file with old code. When a build after an edit then still needs more than 2 s, this design is the next one.

## 6. The first edit after a load

The first `set` after the load and the first build of the whole editor needed **163.5 s** and 430 s of the processor. The next edits needed 2.7 s, 0.25 s and 0.19 s.

**The cause: this edit reached two tests, and it compiled all 154,642 functions that these tests could reach.** The store shows it:

- The first build put 137,230 blocks of code into the code file, all for x86-64. The next 154,642 blocks are for the processor of this machine, which the tests use. Then come the blocks of the later builds.
- `load` runs no test, so this edit was the first request that needed code for this processor.
- **The two tests used 445 of these 154,642 codes,** which is 0.3 %.
- The next edit needed 2.7 s because it wrote 185,971 answers into the store, 111,950 of them texts of code, which the tests had asked for. This also happens one time.

About 130 s of the 163 s are the compile in three processes, and about 30 s are work in one process. This is calculated from both times above, for a compile that uses all three processors.

**It comes back** in each new store, and after each new version of Giulia that gives the functions other code.

| The way | What it gives | What it costs |
| --- | --- | --- |
| **A. A test gets only the code that it calls** | about 130 s of the 163 s, calculated | the work and the changed rule of [the plan that the owner stopped](a-test-makes-only-the-machine-code-that-it-calls.md): a test can wait at the first call of a function |
| **B. The file is for this processor,** so the build and the tests share code | 103,277 of the 154,642 codes, so about 55 s stay, calculated | nothing to build, but the file does not run on each computer |
| **C. No change** | | 163 s, one time for each store and version |

**The owner chose A on 2026-12-29, as work of its own and not as a part of this plan.** The owner had stopped that plan because it saved only 2.4 to 2.6 s of 28 s. That number came from a program with 21,207 codes, and the plan says that nobody had measured the whole editor. Now there is a number, and it is about 50 times larger.
Until then, B helps each person who needs the file only on this computer.

## 7. What was not chosen

- **To take the parts from the last executable.** This was the first form of the plan. The owner asked whether the store is the better source, and it is. The code from the last file needs 0.04 s in place of 0.08 s, but the build must then check that nobody changed the file, a build to another path finds nothing, and there are two
  sources in place of one.
- **To change the old file in its place.** Linux refuses to write into a file that runs, and a stopped build leaves a broken file. Old code stays in the file as holes.
- **To share the blocks of the disk between two files.** The file system ext4 of this computer can not do it, and the write needs only 0.06 s.
- **To keep a row for each function.** Branches could then share the names, and a build writes only the changed rows. But a name can change without a change of the code, so each row needs a rule for the names that it shows. The first write needs 0.13 s and each read 0.03 s in SQLite.
- **To keep the list in the memory of the holder.** It goes away with each start of the server, and the memory of a holder has a limit of 2 GB.
- **To do the same work on more processors.** It helps each kind of edit, but it needs the same time of the processor, and many agents share this computer.
- **To continue the search after a new type.** The store must then keep each method that waits for a type. Step 1 shows how often it would help, and it is not a part of this plan.

## 8. The risks

- **A wrong rule for the list gives a file without a function that it needs.** The run then ends with an error at this call. The comparison with the complete build is the guard, and it runs each night.
- **The branch `new-code-in-a-program` changes the same files** (`Build.gl`, `Collect.gl`, `Store.gl`), and both change the form of the store. The two sessions agree on the tables before the first of them lands, so that the form changes one time.
  - Agreed on 2026-12-29: each branch has a table of its own, `builds` there and the kept builds here. A program that compiles new code reads no list of the file, so the new order in the file does not matter to it.
  - **A rule for step 2:** the number of a build in `builds` is a hash of the bytes of the file. The build computes it after all parts are in place, and never takes it from a kept build.
- **The numbers have an error.** Other programs used the computer at the same time, and the parts come from samples of one build.
