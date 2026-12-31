# The marks of an edit stay in the store

> **Status (2026-12-31):** the coordinator of the sessions said yes to way A on 2026-12-31, for the time in which the owner lets the sessions do small repairs. Way B has only a profile: its cause and a
> proposal go to the coordinator before a build. Way C changes a promise, so it waits for the owner.

## 1. The problem

A live editor changes itself with `edit_program`. In the complete editor of ProjecturEd, some edits take many seconds, and the window stands still for this time (fault 499). The cause is the walk that marks
the questions which an edit can reach: it loads each of them from the store, and nearly all of them keep their answer.

## 2. The three ways

| Way | What changes | State |
| --- | --- | --- |
| A | the walk marks a question that is only in the store by its number, and loads it only when a computation asks for it | built, section 3 |
| B | a new field of a struct answers 70,716 questions again; find the changed answer that causes this, and cut there | profile |
| C | the edit only marks, the new code runs at once, and the check of the rest comes after it, as in Julia | waits for the owner: an edit could be accepted before its errors are known |

## 3. Way A

- `ProgramStore.marks` has the numbers of the marked questions that were not in the memory. `mark_readers!` in `server/StoredQuestion.gl` walks over the table `readers`, and `load_question!` gives the mark
  to a question when it comes into the memory. `Program.marked` has the marked questions in the memory. Both are empty at the end of each layer.
- The walk reads the state of each question that it reaches. A state says whether this check has the question, and whether its answer is from a circle. Such an answer has no record to compare, so its question
  comes into the memory at once, and `answer_layer!` finds its answer again.
- The table of the readers can have a question that does not read the other one any more. The walk does not look at the record, because a mark too many costs only a comparison.

**Why a number of the store is a good name for a mark:**

| Case | Why it holds |
| --- | --- |
| a question that is not in the store yet | it is in the memory, so it gets its mark there. Its reads are in the memory too, so the walk finds it through the list `readers` of each one |
| a question that a branch or a merge brings | the walk reads the state for the line of this check. A question of another branch has no state there, so it gets no mark, and the walk does not go on through it |
| a number that the store gives again after a `collect` | the store never does: `texts.number` is `AUTOINCREMENT`, and the number of a question comes from it. Also, the marks live only inside one `answer_layer!`, which reads one state of the store |
| a check of another compiler (`is_checked` is false) | each question with a record comes into the memory with a mark, as before, so the walk stops there |

## 4. The measure

The complete editor, with one new process for each edit. `perf stat` counts the instructions. The machine had other work, so the times are rough.

| Edit | Questions in the memory, before | After | Instructions, before | After | Time with the store in the page cache, before | After | Time with a cold store, before | After |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| the body of `_render_circle!` | 14,980 | 13,239 | 0.85 G | 0.83 G | 0.2 s | 0.2 s | 1.5 s | 1.4 s |
| `getindex(ImmutableList)` | 285,995 | 4,552 | 18.9 G | 6.2 G | 2.65 s | 0.8 s | 14.8 to 16.8 s | 2.4 to 6.4 s |
| a new field of `GraphicsCircle` | 469,554 | 289,946 | 281.9 G | 237.8 G | 22 to 27 s | 18 to 20 s | not measured | not measured |

Before and after, the same number of questions has a mark (145,202 in the second edit) and gets a new answer (858 and then 1,008).

## 5. The proof

| Check | State |
| --- | --- |
| a test that counts the loaded questions, red before | done: `test_marked_questions_stay_in_store` in `test/StoreTest.gl`. The walk from before loaded 72 questions for 20 callers and 27 for 5; now both numbers are equal |
| the random runs `binder`, `questions`, `queries`, `own-edits`, `repeats`, `program-changes` | open |
| a planted fault "one mark is missing" that one of them finds | open |
| `exact`: no row more than 2 % worse | open, in the join |
