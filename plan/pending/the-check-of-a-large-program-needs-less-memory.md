# The check of a large program needs less memory

> **Status (2026-12-31):** sections 3 and 4 are built, as the faults 560 and 565, with the yes of the coordinator of the sessions. The ideas in section 5 are not decided, and nobody builds them now.

## 1. The problem

One process of the server can have 8 GB. The converter gives Giulia the editor ProjecturEd with 16 formats, about 42,000 definitions and 32 MB of text, and the check of this text stopped at 8 GB.

## 2. What lives in the process

The values that lived after a search for free memory, in one run each. A debug build listed them, with the way from the process to each value.

| Case | Living values | The largest parts |
| --- | --- | --- |
| three quarters of the text, before section 3 | 2,697 MB | reads of the answers 857 MB, readers 830 MB, texts of the answers 309 MB |
| 11 formats as a change of the 16 formats, after section 3 | 4,677 MB | the lists of the questions that wait 2,560 MB, texts of the answers 503 MB, reads and readers 401 MB |
| the first check of the 16 formats, after sections 3 and 4 | 2,134 MB | texts of the answers 470 MB, reads 201 MB, readers 193 MB, names 193 MB, `StoredQuestion` 97 MB, records 96 MB |

The pages of the process have 9 to 31 % more than the living values. The process itself can have two times the living values, because the next search comes after as many new bytes as live.

## 3. The names for types are one question (fault 560)

The layout of each struct read two lists for each name for a type of the program, to find an own `getproperty` or `setproperty!`. The editor has 4,213 such names. Now one answer has the methods under all these names
([decision 260](../../documentation/design/architecture-decisions.md#260-an-own-method-for-properties-stands-under-the-name-of-its-first-type)).

| 36,222 definitions, the first check | Before | After |
| --- | --- | --- |
| largest process | 7,072 MB | 3,375 MB |
| time, 4 processors, other jobs beside it | 294 s | 197 s |
| size of the store | 3,060 MB | 1,206 MB |

## 4. A question waits one time (fault 565)

Each answer that changed put all its readers into the list of the questions that wait, also when they stood there already. Now `Program.is_waiting` says whether a question waits.

| Case | Before | After |
| --- | --- | --- |
| 11 formats as a change of the 16 formats | 7,698 MB, 152 s | 4,174 MB, 134 s |
| a change of the 16 formats by the next round of the converter | 3,944 MB, 80 s | 3,952 MB, 68 s |
| the first check of the 16 formats | 3,687 MB, 234 s | 3,679 MB, 230 s |

The first check gets no smaller. These lists have their height after about 20 s, and the program has its own height at the end.

## 5. Ideas

| Idea | What it can save with the 16 formats | Price |
| --- | --- | --- |
| The text of an answer that the store has leaves the memory. The process compares the numbers of the answers, and reads a text only when a question asks for it. | up to 470 MB in the holder, so in each change. The first check saves nothing, because its texts are not in the store before its end. | each later read is a query, so an edit can get slower |
| All questions without a record share one empty list. A write gives each question a new empty list now. | about 80 MB in the holder, estimated from the sizes | some lines. A `push!` into the shared list would change each question, so each place that adds a record needs a list of its own first. |
| The readers of a question are not in the memory. The store has them, and the reads of a new answer give them again. | 193 MB in the first check | it changes the form of the readers, which waits for the user |
| The next search comes earlier in a process with much memory, such as after half of the living bytes. | about 1,000 MB of the process, estimated, and nothing of the living values | more searches. The time is not measured. |
