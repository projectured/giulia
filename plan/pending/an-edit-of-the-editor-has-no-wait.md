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
- [ ] **6. The list of the errors,** and the look at the stacks.

