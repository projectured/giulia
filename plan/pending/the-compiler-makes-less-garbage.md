# The compiler makes less garbage

> **Status (2026-12-24):** the owner approved step 1 on 2026-12-24, together with the land of the later search, and only when all checks pass. Step 1 is built. Steps 2 and 3 are a proposal of the assistant, **not approved**:
> they do not start before the owner approves them. The measure of section 2 is done, which the owner asked for, and the probe of section 4 too.
>
> **The order with the other plans (the owner, 2026-12-27):** the agent of the memory does steps 2 and 3 after a word of the owner, and measures them with the same program as the other changes of the memory. [section 7.1 of the roadmap](the-roadmap.md#71-the-plans-that-work-on-the-same-parts) has the rules.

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

## 4. Two functions that do needless work

Another work on the compiler found on 2026-12-24 that `make_bytes` and `get_text_part` do much of the work of a build without an edit. Both make an array with one `push!` for each byte. A probe in copies of aa2bcbf3 changed them, and then looked for
the caller of the work that stayed. The numbers are millions of instructions, on 2 processors and with fixed addresses. The first row is the state of `main`, and each other row has the changes of the rows above it.

| Copy | A build without an edit | A build after an edit | The first `set` of 2,300 functions | The compiler as a file, with the source of 2bb1785 | with the source of aa2bcbf3 |
|---|---|---|---|---|---|
| aa2bcbf3 | 1,099 | 1,183 | 34,552 | 3,714 | 10,436 |
| `make_bytes` with `Vector{UInt8}(undef, count)` | 874 | 952 | 33,315 | 3,714 | 10,436 |
| and `get_text_part` with an array that has its size first | 862 | 946 | 32,982 | 3,689 | 9,834 |
| and `read_memory` with `unsafe_string` | 859 | 942 | 32,724 | 3,689 | 9,834 |
| **and the readers of slots skip the text of the code** | **640** | **723** | 32,711 | 3,689 | 9,834 |
| all changes together | **−42 %** | **−39 %** | −5.3 % | −0.7 % | −5.8 % |

Each copy of the compiler as a file wrote the same bytes for the two sources.

- **`make_bytes`** in [System.gl](../../server/System.gl) gives 20 % of a build without an edit. The language has the form that it needs: `Vector{UInt8}(undef, count)` gives an array whose bytes are 0. No new function is necessary.
- **`read_code`** in [CodeText.gl](../../compiler/CodeText.gl) gives 20 % too. It copies the whole text for LLVM of a function. Four of its six callers use only the list of the slots, and a build calls one of them, `list_called_slots`, for each
  function of the program. A reader of the slots alone is 7 lines.
- **`get_text_part`** in [Text.gl](../../compiler/Text.gl) gives only 1 % when its array has its size first. It stays as it is. The 5.8 % in the last column come with 22 MB more memory, so the likely cause is another time of a search and not
  less work. An earlier probe, section 22.8 of [the plan of the measures](the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md), found no gain for the compiler either.
- **A function of the language that copies a part of a text in one step** is not in this plan. A copy that did the work of `get_text_part` two times shows its upper limit: 4,400 of the 32,724 million instructions of the `set`, which is 13 %. In a build
  without an edit it was 305 million, but 264 million of them came from the reader of whole fields, most of it in `read_code`, whose text the new reader skips.

## 5. The steps

- [x] **Step 1: the two functions of section 4.** `make_bytes` with `Vector{UInt8}(undef, count)`, and a reader of the slots for the four callers of `read_code`. The same answers and the same stores in the comparisons `servers`, `store` and
  `builds`. **When a build without an edit needs less than 35 % fewer instructions, the step stops for a decision of the owner.** This step does not depend on the others.
  - `collect` had a reader of the slots already. It is now `read_code_slots` beside `read_code`, and all callers use this one. So the step adds no reader.
  - An array from `undef` has only zeros in Giulia, because the run process clears a page before its first use. So no caller of `make_bytes` can read a byte without a value. `SmallFormTest` checks the zeros in memory that a search made
    free, with a search at each value, with the searches of the tests, and with a memory limit of 1 MB.
  - **The exact run on 2026-12-24,** against the base 99356157: a build without an edit needs 691 in place of 1,296 million instructions (−46.7 %), and a build after an edit 787 in place of 1,389 (−43.3 %). An edit whose results many functions
    reach needs 40 % fewer, an edit of an older program 34 %, and a report about it 28 %. The first `set` and build of the compiler needs 1.2 % fewer. No row is worse by more than its step.
  - The comparisons `store`, `servers`, `builds`, `programs`, `language`, `executables`, `questions` and `again` found no difference from the seed 1000 on.
  - `KeptAnswerTest` used 9.6 to 16.7 % of the budget of the tests with this change, and 9.0 to 12.1 % without it. The largest count comes from a job whose memory was nearly full, because Julia then searches more often.
- [ ] **Step 2: a probe.** The five changes of section 3 in a copy, and the time and the memory of a `set` of 2,300 and of 9,197 functions before and after, one after the other on the same processors. **When the `set` of 9,197
  functions gets less than 5 % faster, the plan stops for a decision of the owner.**
- [ ] **Step 3: the five changes,** one commit for each place, with the same answers and the same stores in the comparisons `store`, `servers`, `loads` and `builds`.

## 6. How the measure of the garbage worked

A copy of the machine wrote one line for each new page of 64 KB: its size, and the list of the calls that waited, from the tables of the calls. The build of this copy gave the compiler these tables, which the
seed does not have. At the next search, it wrote if the first value of the page still lived. The `set` of 9,197 functions gave 278,722 samples, each with a whole list. A page counts for the function that
took its first value, so the numbers are estimates from samples: 1.1 GB are about 17,000 samples, and 20 MB are only 300. For the time, a second copy read the clock before and after each search and each new page.
That run shared two processors with a second `set`.
