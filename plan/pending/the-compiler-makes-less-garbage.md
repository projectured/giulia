# The compiler makes less garbage

> **Status (2026-12-24):** a proposal of the assistant, **not approved**. The measure is done, which the owner asked for on 2026-12-24. No step starts before the owner approves this plan.

## 1. The goal

A `set` of a large program takes much memory that it never uses again. Each new page costs time, and the search for free memory costs more. This plan answers one question: **which garbage of the compiler
has a simple cause, and how much time does a `set` save without it?**

[The memory of a program](the-program-gets-its-memory-back.md) makes the search and the pages cheaper. This plan changes the compiler, so that it needs fewer of them. The two do not depend on each other.

## 2. What the measure showed

A `set` of 9,197 functions into an empty branch, on 2026-12-24, with the usual searches. The program is that of [large-check-times.jl](../../probe/large-check-times.jl) with four copies of the compiler.

| | 2,300 functions | 9,197 functions |
|---|---|---|
| Memory that the request took | 4.5 GB | 18.0 GB, about 2 MB for each function |
| Of it alive at the next search | 4.5 % | 3.9 % |
| Texts and bytes | not summed | 72 % |

**The work that took the memory,** for 9,197 functions:

| Work | Share |
|---|---|
| check the types of each function, and write its first text for LLVM | 17.5 % |
| read the source | 13.8 % |
| the marks: which functions of the compiler ran for an answer | 12.8 % |
| the text of the whole module for LLVM | 12.6 % |
| read the answer about a function again from its stored text | 10.8 % |
| read a tree again from its stored text | 9.7 % |
| write the store | 7.1 % |
| all other work | 15.7 % |

**The time:** the searches used 8.3 s of the 17.9 s of processor time of this `set`, in 58 searches. New pages used 0.6 s, without the time of the system at the first write into a page.

## 3. The five places

| | Place | Garbage | Cause | Change |
|---|---|---|---|---|
| 1 | `find_marked_parts!` and `copy_marks` | 2.3 GB | A copy of all marks after each computation, and often a text with all numbers, only to compare it with the last one | Compare the marks where they lie |
| 2 | `append_number!` | 1.3 GB | A new array for the digits of each number | Write the digits directly into the bytes |
| 3 | `find_stored_text` | 1.1 GB | A copy of a text of the store, only to compare it | Compare the bytes where SQLite has them |
| 4 | `find_call` | 0.7 GB | A new empty node with an empty array for each node that is not the call | Give the place of the call, or one shared empty node |
| 5 | `read_function_answer` in `has_warning`, `has_fault`, `list_changed_field_users` and `bind_open_fields!` | 0.6 GB | It reads the whole answer, and the caller needs one part | A reader that skips the other parts |

Together they are 5.1 GB, which is 28 %. 0.9 GB of the second place is inside of the first one, and counts one time.

**What it can save.** When 28 % less garbage gives 28 % fewer searches, a `set` of 9,197 functions saves about 2.3 s of 17.9 s. This is a calculation and not a measure. It leaves out the time that the five
places need to make the garbage. With the later search of [the check of a program](the-check-of-a-program-uses-all-processors.md), the searches of this `set` take 3.0 s in place of 8.5 s. The same calculation then
gives about 0.8 s of 12.9 s.

**Not in this plan:** to keep the trees in memory, so that nobody reads them again from their texts. It is 9.7 % of the garbage, but it is a larger change, and a tree that a caller changes needs a copy.

## 4. The steps

- [ ] **Step 1: a probe.** The five changes in a copy, and the time and the memory of a `set` of 2,300 and of 9,197 functions before and after, one after the other on the same processors. **When the `set` of 9,197
  functions gets less than 5 % faster, the plan stops for a decision of the owner.**
- [ ] **Step 2: the changes,** one commit for each place, with the same answers and the same stores in the comparisons `store`, `servers`, `loads` and `builds`.

## 5. How the measure worked

A copy of the machine wrote one line for each new page of 64 KB: its size, and the list of the calls that waited, from the tables of the calls. The build of this copy gave the compiler these tables, which the
seed does not have. At the next search, it wrote if the first value of the page still lived. The `set` of 9,197 functions gave 278,722 samples, each with a whole list. A page counts for the function that
took its first value, so the numbers are estimates from samples: 1.1 GB are about 17,000 samples, and 20 MB are only 300. For the time, a second copy read the clock before and after each search and each new page.
That run shared two processors with a second `set`.
