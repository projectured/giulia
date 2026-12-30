# A build of the whole editor is fast

> **Status (2026-12-28): done.** The owner approved the search for the cause and the repair on 2026-12-27, and the two lands on 2026-12-28: 32ba3d406 and 768e5dd6e. The targets of section 1 and the steps are proposals of the assistant. With 4 processors, the first load and the first
> build of the whole editor need 4 minutes 22 s together (149 s and 113 s, [section 8](#8-a-build-after-a-small-change)), and a build after a change of one function needs 8.0 s.

## 1. The goal

The file `projectured` is the whole editor as an executable, with about 130,000 functions. The owner wants its numbers to be those of Julia for the first build and the start, and far below them after a small change.

| What a person waits for | Before this work | The target | Now, with 4 processors |
| --- | --- | --- | --- |
| the first build, 8 processors | 40 minutes 44 s, with 4 processors | under 5 minutes | 4 minutes 22 s |
| a build after a change of one function | 20 minutes for 12 functions | under 10 s | 8.0 s |

## 2. The cause

`giulia build` follows the calls from the start function and makes the list of the methods that the file needs. A method behind an open call goes into the file only when the program can make a value for each open place
([an-executable-has-only-the-methods-that-its-values-can-reach.md](../pending/an-executable-has-only-the-methods-that-its-values-can-reach.md)). The builder compared each of these methods with each made type. Both counts grow with the program, so the work grew with
their product. LLVM needs only about 2.1 ms for each function.

The numbers are from one processor and 4 GB, with all machine code in the store, on 2026-12-27:

| The builder | The time of a build of the editor | The file |
| --- | --- | --- |
| before | more than 593 s, then stopped | |
| methods with the same types at a place share one search, and a search looks only at the types with the names of its place | 49.7 s | the same bytes as the file of the old builder |
| the lists also keep the names of a code | 42.2 s | the same bytes |
| one pass finds the entries of the methods of a block | 31.1 s | the same bytes |

A program with many methods behind open calls shows the growth. These are the instructions of a build without an edit:

| Methods | 1,000 | 2,000 | 4,000 |
| --- | --- | --- | --- |
| before | 1.34 G | 4.37 G | 15.58 G |
| now | 0.56 G | 1.20 G | 2.79 G |

[executable.md](../../documentation/package/runtime/executable.md#the-time-of-the-search) describes the search.

## 3. The steps

- [x] **Step 1: the repair of the search.** The table above has its numbers.
- [x] **Step 2: a guard.** The row "a build without an edit, 2000 methods behind open calls" of the exact measures, in the group `open-builds`.
- [x] **Step 3: the proof that the list is the same.** A method that is missing in the file ends the program in the run. So a second server makes the list in the old way and in the new way in each build, and stops when the two differ.
  - [x] `ExecutableSlotsTest` and `BuildTest`: 764 checks.
  - [x] Random programs, 8 rounds of the comparison `executables`: 160 programs with 960 calls, no difference.
  - [x] The whole editor: both ways give the same list for 129,774 functions, and the file has the same bytes. The build with both ways needed 62 minutes.
- [x] **Step 4: the first build** in a new store, with 8 processors and 14 GB. It shows how much time the check, the text for LLVM, LLVM and the list need. A first run with one processor and 8 GB is done
  ([section 4](#4-the-first-build-with-one-processor)).
- [x] **Step 5: the check is fast.** 53 % of the check of the bodies is `find_possible_methods`, and 53 % of a build without a change too. The branch `possible-methods-kept` keeps its answer in the store
  ([decision 284](../../documentation/design/architecture-decisions.md#284-the-methods-that-can-fit-a-call-are-an-answer-of-the-store)).
  - [x] The question `ASK_POSSIBLE_METHODS`, the search for the callers through it, the documents and the tests.
  - [x] A guard: the row "the check of 200 functions with 10 open calls each, 2000 methods" of the exact measures, in the group `open-builds`.
  - [x] The near tests: 15 files with 25,320 checks.
  - [x] The random comparisons: 42 rounds of 12 kinds, no difference.
  - [x] The proof for the whole editor: each of the 570,744 answers that both checks have is equal, for the older text. The check with the list has 22,243 more questions, the lists.
    Each check also has 9 questions `ASK_SIGNATURE` that the other one does not have. No kept answer reads them: the first try of a function that waits for another one asks them, so the order of the work decides which ones a store has.
  - [x] The numbers of the first check and of the small edits ([section 5](#5-the-stored-list-of-the-methods)).
  - [x] The numbers of a build, with 8 processors and with 1. Section 7.
- [x] **Step 6: a build after a change of one function.** Section 8 has the cause, the repair and the numbers.
- [x] **Step 7: the lands** on 2026-12-28: steps 1 to 5 with the open tuples and the repair of fault 249 as 32ba3d406, and step 6 as 768e5dd6e.

A later table compares the whole editor in both languages, when the editor runs in both: the first build, a change of an agent, the start, the memory, a key and a draw.

## 4. The first build with one processor

The commit a465eb3ff, a new store, a job with 8 GB, code for x86-64, on 2026-12-27. The text has 473,299 lines with 45 tests. The parts come from samples, so they have an error of about 5 %.
The processor ran at about 2.2 GHz in place of 5.2 GHz in this evening, because another program used the common power of the chip. So the times are too long, perhaps two times. The table needs one more run at the full clock.

| The step | The time | What it does |
| --- | --- | --- |
| the start of the store | 96 s | it compiles the changed server with the older seed |
| the first `set`: the check of the bodies | 605 s | 53 % is `find_possible_methods`. 46 % is the search for free memory, which is also a part of the other numbers |
| the first `set`: the rest without the tests | about 200 s | 72 % is `answer_made_slots!`, which answers the functions that the compiler makes itself |
| the first `set`: the code of the 45 tests | more than 200 s | then the memory of the job was full: 5 GB for the request and 3.9 GB for the holder |
| the first build | 409 s | 129,714 functions |
| a build without a change | 31.7 s | the file has the same bytes |
| `set` of one function, with the 45 tests | 51 s | |
| the build after it | 36.6 s | |

- **The text of the program counts most.** An older text of the editor with 22,401 definitions in place of 31,554 needs 307 s for the complete `load` in the same job.
- **8 GB are too small** for the first `set` of a text with tests. Without the tests, the peak was 6.4 GB.

## 5. The stored list of the methods

- **The first probe,** on 2026-12-27 at 2.2 GHz, with one processor and 8 GB, for the newer text without its tests: the check of the bodies needs 286 s in place of 605 s, and the complete `set` 397 s in place of about 800 s. The largest
  memory was 6.2 GB.
- **What the store holds:** 34,565 lists with 13,756 different texts, 1.8 MB together. The store is still 22 MB smaller, because the bodies read fewer questions: 6.63 million rows for the readers in place of 8.51 million.
- **A fault of the probe:** the search for the callers of a function did not go through the lists, so it did not find `draw(value; size = 2)` as a call of `draw`. A test now has this case.
- **The states of the first pair of branches** (decision 281 and the repair of fault 177) are 577,366 for the older text of the editor, and those of `main` 3c4f28fe9 are 448,786. All of the difference comes from the repair of fault 177: the check asks for the code of each
  slot that the compiler makes itself. About 73 % of the codes of the check are in the executable. The own `convert` methods add 2 questions. A small edit costs 0 to 0.45 s more.
- **The older text with and without the list,** on 2026-12-28 at 4.9 to 5.0 GHz, one processor, each side in a new store, one run directly after the other. The instructions are those of the user code of all processes of the server. An earlier table had other work on
  the machine beside one side only, so it is not here.

| The step | Without the list | With the list | Fewer instructions |
| --- | --- | --- | --- |
| the first check, complete `load` | 1,456 G, 176 s | 862 G, 108 s | 41 % |
| the deletion of the 44 tests | 60.5 G, 5.31 s | 60.3 G, 5.41 s | none |
| the body of a function | 0.42 G, 0.22 s | 0.23 G, 0.14 s | 45 % |
| a new struct below `Projection` | 0.81 G, 0.15 s | 0.46 G, 0.11 s | 43 % |
| a method of `print_document` | 12.60 G, 1.26 s | 4.54 G, 0.55 s | 64 % |
| a method for another argument | 12.11 G, 1.15 s | 4.45 G, 0.50 s | 63 % |
| a method of `get_document_family` | 2.68 G, 0.41 s | 1.09 G, 0.18 s | 59 % |
| another type above the struct | 8.18 G, 0.85 s | 2.04 G, 0.26 s | 75 % |

- **The memory:** the largest memory of the first check is 3.92 GB with the list and 3.77 GB without it, 4 % more. The file of the store is 886 MB in place of 896 MB, because the bodies read fewer questions.
- **An edit beside an error that stops 2000 functions** needed 3.2 million instructions more with the list, 4.5 % more than its record. The search for the stopped functions reads one question more for each function, and it made one more map of
  numbers for it, with two lists of 64 places. Now a map of numbers starts with 16 places, and the edit needs 61.8 million instructions in place of 68.0 million. The record is 65.1 million.
- **The changed answers of the small edits** are the same with and without the list. Only the order of some lists differs, because it follows the random identity of a new definition. Two stores without the list differ in the same way.

## 6. The whole text without a change

`giulia set --whole` with the text that the program has already needs 46.0 s, on 2026-12-28 at 5.0 GHz, with one processor, for the older text without its tests and a server without the stored list. It adds no state and no record.

- **The cause:** the store has the number of a field, and the text has only its name, as in `circle.size`. So a function with such a field gets another content, is checked, and then gets its number and its old content back. In a program with four
  functions, a second and a third edit with the same text change exactly the two functions that read a field. The editor has 1,573 such functions of 21,005. Their methods leave and come back, so the check also looks at each function that reads the
  lists of these methods.
- **The parts:** 86 % of the time is the work after the read of the text. The rest is about 6 s, which is an estimate of the time without this fault.
- **The repair:** `keep_fields!` in [Binder.gl](../../compiler/Binder.gl) compares each definition of a whole text with the content of its thing. When they differ only in fields that have a number in the content and only the name in the text, the
  thing keeps its content, so the edit does not check it. After the check, `open_kept_fields!` takes the number from each kept use that the text of the program shows with its number now: the object has no such field, its type is not
  known, or the struct has two fields with this name. The use then gets its field by the type of its object, as each use without a number.
- **Another way than `load`:** `load` compares the text of a definition with the text of its file, and does not read an equal one. A whole text of a person can have other spaces and other lines, so the edit reads it, and compares the
  contents. The read of the whole text stays.
- **Why this rule is enough:** a use keeps its number only when the program shows it without a number, and then the name finds the same field. A test compares 15 edits, such as another struct, a union of two structs, `Any`, a new field with
  the old name and an own `getproperty`, with the same text in an empty program: the contents, the types and the errors are the same. The random comparison of whole texts compares the errors with those of an empty program too.
- **The cost for a program without such fields is none:** the first form of the repair walked through each definition one more time for its fields, and `set --whole` after a change of one of 10,000 functions needed 2.5 % more instructions. Now the
  binder keeps the fields from its own walk, and the row is at its record: 1,005.3 M in place of 1,030.8 M.
- **State:** built on the branch `whole-text-keeps-fields`, which the owner approved on 2026-12-28 without a land.
- **Proof:** WholeTextTest, BinderTest, StoreTest and DocumentationTest passed. The random comparisons had no difference: 60 rounds of whole texts with 2,696 changed texts, 2 rounds of servers and 6 rounds of new names for fields.
- **What it gives,** for the newest text of the editor, one processor, 4.9 GHz, a job of 5 GB, one run each on 2026-12-28:

  | Edit | Before | After |
  | --- | --- | --- |
  | `set --whole` of the same text | 35.2 s, 304 G instructions | 7.5 s, 75 G |
  | `set --whole` with another body of one function | not measured | 7.8 s, 76 G |

  The first load of the text needs the same with and without the repair: 1,855.4 G instructions and 1,855.3 G, both with a limit of 5 GB. The commit without the repair needs 1,694.9 G with 14 GB, so a limit of 5 GB costs 9.5 %. A
  comparison needs the same limit on both sides.

## 7. The whole editor with 8 processors, with the list and without it

The night of 2026-12-28, 00:40 to 01:08, one run after the other in a job of 14 GB. The text is the newest one: 476,562 lines, 132,212 functions, no tests. The clock was 4.9 to 5.1 GHz, the
load of the machine 6 to 12.5. Each cell has the time and the instructions of the user mode. Two cells have no count, because the counter found no process.

| Step | With the list, 8 processors | Without the list, 8 processors | With the list, 1 processor |
| --- | --- | --- | --- |
| Start of a new store | 26.4 s | 16.4 s, 384 G | 81.6 s, 658 G |
| First load of the text, with the check | 179.4 s | 359.2 s, 3,397 G | 185.3 s, 1,706 G |
| First build, a file of 80 MB | 64.4 s | 74.1 s, 2,658 G | 330.2 s, 2,517 G |
| Build without a change | 12.2 s, 106 G | 23.9 s, 232 G | 12.4 s, 106 G |
| Build after a change of a body | 16.6 s, 109 G | 24.0 s, 234 G | 12.7 s, 109 G |
| New method of `print_document` | 1.2 s | 2.5 s | 1.1 s |
| Build after it, 9 functions compiled | 12.9 s, 106 G | 24.1 s, 236 G | 13.0 s, 110 G |
| `set --whole` of the same text | 36.0 s, 304 G | 94.0 s, 925 G | 35.2 s, 304 G |

- **A new store to the first file needs 270 s with 8 processors.** The goal is 5 minutes. The first load is 179 s of it, and more processors do not make it faster.
- **A build after a small change needs 13 to 17 s.** The goal is 10 s, so step 6 stays open.
- **Memory:** the first load took 3.8 GB with the list and 3.9 GB without it. The job of the first build took 5.7 GB in both runs with 8 processors, and 3.9 GB with 1 processor.
- **The answers are equal.** All 865,468 answers that both stores have are the same. The store with the list has 35,062 lists more. Six questions `ASK_SIGNATURE` stand in one store only.
- **The two files are not equal, and only by numbers.** The file holds for each name the number that the compiler gave to it in memory. With the list, two names come earlier, so 11,913 of the
  11,972 numbers are 2 higher, and the file is 64 bytes shorter. The files of 8 processors and of 1 processor are equal byte for byte.

## 8. A build after a small change

The goal is 10 s, and it needs 13 to 17 s. The samples are from 2026-12-28, for the build after another body of `get_document_title`, one processor, 4 GB, commit b158d0969 with the stored list: 14.6 s, 114 G instructions, 881 samples. A part
of a sample can have an error of about 3 %, and the parts lie in each other.

| Part | Share | What it does |
| --- | --- | --- |
| `find_executable_slots` | 77 % | the search for the 132,213 functions of the file |
| `compute_record!`, mostly in this search | 47 % | it makes answers that the store does not have |
| `load_records!` | 35 % | it reads what the stored answers depend on |
| `accept_methods!` | 10 % | it compares the methods with the types of the values |
| `make_code_image` | 4 % | it joins the machine code, which is stored |

- **The cause:** the executable needs the direct code of each selection, `ASK_DIRECT_CODE`. A check does not ask for it, and a build writes no answer into the store. The store has 29,034 slots of selections and no direct code. So each build makes
  these codes again, also when nothing changed.
- **The repair, approved on 2026-12-28 for a branch:** a build writes the answers that it made into the store. The branch is `build-answers-kept`, from `main` 32ba3d406. Two forms were measured with `main`, for the same steps in a new store, with 4 processors
  and a limit of 8 GB, at the same time of the day. The instructions are those of the user code of all processes of the server:

  | The step, whole editor | `main` | a new check with states | records without a state |
  | --- | --- | --- | --- |
  | the first load | 150.6 s, 1,662 G | 144.7 s, 1,662 G | 149.4 s, 1,662 G |
  | the first build | 108.5 s | 106.2 s | 112.6 s |
  | a build without a change | 23.3 s, 229 G | 7.2 s, 56 G | 8.0 s, 65 G |
  | a build after another body | 22.0 s, 228 G | 6.7 s, 55 G | 8.0 s, 64 G |
  | a build after a new method of `print_document` | 22.0 s, 228 G | 7.0 s, 55 G | 8.1 s, 65 G |
  | the edit of a body after a build | 0.10 s, 0.4 G | 0.36 s, 2.7 G | 0.09 s, 0.4 G |
  | the edit with a new method of `print_document` | 0.79 s, 6.9 G | 1.01 s, 10.9 G | 0.78 s, 6.9 G |
  | what the first build adds to the database | 256 MB | 317 MB | 291 MB |

- **The decision:** records without a state. The goal of 10 s holds, an edit costs nothing more, and the database grows by 36 MB, 2.8 %. The limit for the size was 10 %. The reasons are in
  [decision 292](../../documentation/design/architecture-decisions.md#292-a-build-keeps-its-answers-as-records).
- **The build of `main` became slower meanwhile:** 22.0 s and 228 G in place of the 14.6 s and 114 G above. The check of an edit does not ask for the codes behind an open call any more (the repair of fault 177), so each build made about 61,600 codes and
  36,500 trees again too. The records hold them as well.
- **The steps:**
  - [x] The size of the store and the time, for both forms.
  - [x] The repair in `keep_build_answers!` and `write_records!`, with a test in BuildTest and the documents.
  - [x] The near tests, and the random comparisons `builds` (20 rounds), `executables` (6), `collect` (4) and `servers` (1), without a difference. The exact measures of the groups with a build: "a build without an edit, 2000 methods behind open calls" needs 308 M
    instructions in place of 1,027 M, a build of the compiler without an edit 8.2 % less and after an edit 7.6 % less. No row is more than 2 % worse than its record.
  - [x] The merge of `main` 93fbf6ff8, a new seed, equal in two rounds, 14 near files with SeedTest and CloneTest (95 % of its limit), and all exact measures. Four rows are better by more than their step and have new records. The memory that one of 16 programs has
    alone was 168 kB, and its record is 160 kB. Five more runs gave 164 to 188 kB for the branch (median 164) and 164 to 180 kB for `main` (median 168), so the branch does not cause it.
  - [x] The land, as 768e5dd6e.
- **An open observation:** in the night, one build in a server that was started again got no answer for 5 minutes, and the server used no processor time. The same store answered a build in 22 s after another start. The cause is not known.
