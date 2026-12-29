# A build copies what did not change

> **Status (2026-12-29):** a proposal of the assistant. The owner asked for the plan and for the cause in [section 6](#6-the-first-edit-after-a-load). No step is started, and each step starts only with the word of the owner.

## 1. The goal

After a small change, `giulia build` of the whole editor needs 8 s. The file has 137,291 functions, and the change gives two of them new code. A person or an agent waits for these 8 s after each change.

**The goal:** a build after a change of a body, or after a new function, needs **at most 2 s**. The file has the same bytes as a file that is built without any help from an older one.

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

A copy of the old file in parts, with new data between the parts, needs 0.04 s for 10 parts and 0.09 s for 10,000 parts. This was measured with the real file and `copy_file_range`.

## 3. How it works

The store remembers the last build of each path. The next build to this path compares the two programs and makes only the parts that changed:

```
   the last file                              the new file
   ┌───────────────────────┐                  ┌───────────────────────┐
   │ list, names, texts    │ ── kept parts ─► │ list, names, texts    │ ◄── new parts of 2 functions
   ├───────────────────────┤                  ├───────────────────────┤
   │ code of 60,000        │ ───── copy ────► │ code of 60,000        │
   │ code of 1 (old)       │                  │ code of 1 (new)       │ ◄── from the store
   │ code of 77,290        │ ───── copy ────► │ code of 77,290        │
   └───────────────────────┘                  └───────────────────────┘
```

The new file never holds old code, because it is a new file and not a change of the old one. A program that runs from the old file goes on with it, as today.

### 3.1 What the store keeps

One row for each path, in the table `builds`, which the branch `new-code-in-a-program` adds:

- the program, the start function, the options, the compiler and the processor of the build,
- the size, the time and the inode of the file, as the table `libraries` has them for a library of C,
- for each function of the file: the number of its answer in the store, the size of each of its parts, and its *reason* ([section 3.2](#32-when-the-list-of-the-functions-stays)).

This is about 1.5 MB for the whole editor, calculated with 10 bytes for each function. The parts themselves stay in the file, so the store does not hold them a second time.

**A build uses the row only when everything in it fits:** the file is unchanged, the options are the same, and the program is a later one on the same line. In each other case, for example after the file was deleted, it makes a complete build. That needs 8 s and has the same result.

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

**A new search is also necessary** when the edit gives the program a value of a new type or a new open call, changes the result type of a function, or changes the code of something that is no function, such as the list of the methods of an open call. Then methods
that were left out can become necessary. A new search is the way of today, so a rule that is too careful costs time and never a wrong file.

### 3.3 When the texts and the names stay

The texts of the conditions and the names of a function are copied when the code of this function has the same answer, and when the edits since the last build
changed only bodies of functions or added definitions. After another name or an edit of a struct, a condition can show another text although no code changed, so the build then makes all texts again.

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
- **The first build of a path does not get faster.**

## 5. The steps

Each step lands alone, after its own word of the owner, and step 1 does not land.

- [ ] **Step 1: the probe.** Two numbers:
  how many edits keep the list or only add to it, for 100 edits of one function in the whole editor and for the last 150 commits of the compiler and the server, from the lists in the files that today's `build` makes; and the time to ask each of the 137,291 functions whether its answer changed.
  *Done when* the plan has both numbers. If less than half of the edits of one function keep or only extend the list, or if the question needs more than 1.5 s, the plan goes back to the owner.
- [ ] **Step 2: the row in the store, the new order, and the texts and names that stay.** *Done when* a build after another body needs at most 5.7 s in the measure of section 2.
- [ ] **Step 3: the list that stays or grows.** *Done when* a build after another body, and one after a new function, need at most 2 s, and a build with a new search is at most 2 % slower than after step 2.
- [ ] **Step 4: the copy in parts.** *Done when* the same builds need 0.3 s less than after step 3. If the gain is smaller, the step does not land.

**What each of the steps 2 to 4 must show:**

- **The same bytes.** After each random edit, the comparison `builds` makes the file two times: at the path of the last build, and at a new path, which is always a complete build. Both files must be equal. The edits also delete calls, rename things, add types and methods, and change a struct.
- **The whole editor:** 20 edits of different kinds, each with both files.
- **A file that does not fit:** the old file is deleted, cut, changed or replaced, another branch wrote it, a build was stopped with signal 9, or `collect` ran between two builds. The result is always the complete file.
- **A guard:** a new row of the exact measures, "a build after another body, 2000 methods behind open calls".
- **The cost:** an edit without a build does no more work than today, and the store of the whole editor grows by at most 3 MB for each path.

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

**The recommendation of the assistant: A, as work of its own and not as a part of this plan.** The owner stopped that plan because it saved only 2.4 to 2.6 s of 28 s. That number came from a program with 21,207 codes, and the plan says that nobody had measured the whole editor. Now there is a number, and it is about 50 times larger.
Until then, B helps each person who needs the file only on this computer.

## 7. What was not chosen

- **To change the old file in its place.** Linux refuses to write into a file that runs, and a stopped build leaves a broken file. Old code stays in the file as holes.
- **To share the blocks of the disk between both files.** The file system ext4 of this computer can not do it, and the copy needs only 0.04 s.
- **To keep all parts in the store.** Each path then needs about 80 MB more, and the old file has the same bytes.
- **To keep the list in the memory of the holder.** It goes away with each start of the server, and the memory of a holder has a limit of 2 GB.
- **To do the same work on more processors.** It helps each kind of edit, but it needs the same time of the processor, and many agents share this computer.
- **To continue the search after a new type.** The store must then keep each method that waits for a type. Step 1 shows how often it would help, and it is not a part of this plan.

## 8. The risks

- **A wrong rule for the list gives a file without a function that it needs.** The run then ends with an error at this call. The comparison of both files is the guard, and it runs each night.
- **The branch `new-code-in-a-program` changes the same files** (`Build.gl`, `Collect.gl`, `Store.gl`) and adds the table `builds`. Step 2 starts after its land, or both branches agree on the table first.
- **The numbers have an error.** Other programs used the computer at the same time, and the parts come from samples of one build.
