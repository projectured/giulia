# An edit of the editor has no wait

> **Status (2027-01-01):** in work. The coordinator of the sessions gave the order on this day, for the target of the user: "fast dynamic self modification with assistant in the editor".

## The goal

A person writes "make the circles red" in the Assistant tab of ProjecturEd, which runs as an executable of Giulia. The assistant changes the function that draws a circle, and the person sees red circles without a wait.

## The measure

The complete editor ran on a virtual screen, and a client sent fixed requests to its tool server. No model was there. The load of the computer was 11 to 17 of 32. The times are in ms, and each one is the mean of ten edits, except for the new field, which has three.

| Part | the draw function `_render_circle!` | `getindex(ImmutableList, Int)` , which 182,541 questions reach | a new field of `GraphicsCircle` |
|---|---|---|---|
| the call reaches the code | 4 to 17 | 5 | 10 |
| `edit_program` | 82, the first one 165 | 730 to 850, the first one 1,235 | 12,400 to 15,600 |
| `change_program` | 24 | 22 to 67 | refused |
| the new picture | 120 to 145 | 140 to 200 | |

What the time of `edit_program` has:

- **29 ms of each edit are one search.** `SELECT question FROM states WHERE line = ? …` reads all 1.35 million states to find the 9 of the edit.
- **About 20 ms are the list of the definitions with an error.** Each edit reads the program again, so nothing of the edit before is in the memory.
- **7,100 ms of a new field** prepare a version to which the program then can not change. 5,600 ms of them compare the readers of the struct.
- **The marks of the readers** need 800 ms in the first edit of a function with many users, and about 100 ms in a later one. Another session works on them.

## The steps

- [x] **1. The process keeps the states that its own edits wrote.** An index in the store would also repair the search, but each load and each edit would write it, and the file of the store would grow. A version
  of another agent still needs the search.
- [x] **2. A struct with other fields refuses the version first.** The comparison starts with the structs of the edit, and it ends there when the program can not have the version. The message names the struct that the
  edit changed. Before, it named a type that has the struct in place, such as `Vector`.
- [x] **3. `list` with a word makes only the texts that can have it.** The assistant must find the function before it changes it. Before, `list circle` made the text of each definition of the editor, in 4.9 to
  8.5 s. Now the store finds the things whose name or content has the longest word of the text. Their users and the things around them come with them, because a text shows a name where the content has a number.
  The answer is equal to the one of the complete search, with the same order and the same limits. A test compares both for many parts of the texts, also after a name changed in a branch.
- [ ] **4. The assistant of the tab can do it.** It gets a text that says how to change the editor, and a test with an agent without a model plays the requests. This part is in ProjecturEd.
- [ ] **5. The picture:** find which parts of the window a change makes again without need.
- [x] **6. An edit asks only what it must.** An edit of `_render_circle!` in the complete editor, median of 20 edits, load 19 to 20 of 32. The store of this trial has 6.5 million states and a list with 43,250
  questions that had an error at some time, because one definition of the conversion has an error:

  | Change | `edit_program` | from the request to the picture |
  |---|---|---|
  | before | 609 ms | 771 ms |
  | the edit reads the start slot from the head of the file, and not the names of all functions | 465 ms | 663 ms |
  | the edit reads the list of the errors one time after its write, and not three times | 408 ms | 614 ms |
  | the process keeps the questions with an error, and asks these and those that the edit wrote | 69 ms | 241 ms |

  The kept questions hold only for the program that the last edit made or started from, and only when nobody ran `collect` after it. Else the edit reads the list. The random comparison `own-edits` compares the
  kept questions with those of the complete list after each edit and after each refusal: edits from the last program and from an older one, edits of other agents, edits with errors, and edits after `collect`. The
  first edit of a process still reads the list. It takes 512 ms.
- [ ] **7. The look at the stacks.**

### Later: a shorter list of the errors

The store has one list of all functions and types whose answer had an error at some time. A second error of the same function adds nothing, but nothing removes an item. The store of the editor has 43,250 items. So
`collect` can remove an item when no program that stays has an answer with an error for it. The first edit of a process reads the list, and so does an edit from a program that another agent made.

