# The marks of an edit stay in the store

> **Status (2026-12-31):** the coordinator of the sessions said yes to way A on 2026-12-31, for the time in which the owner lets the sessions do small repairs. The coordinator also said yes to the
> repair of way B, after the profile. Way C changes a promise, so it waits for the owner.

## 1. The problem

A live editor changes itself with `edit_program`. In the complete editor of ProjecturEd, some edits take many seconds, and the window stands still for this time (fault 499). The cause is the walk that marks
the questions which an edit can reach: it loads each of them from the store, and nearly all of them keep their answer.

## 2. The three ways

| Way | What changes | State |
| --- | --- | --- |
| A | the walk marks a question that is only in the store by its number, and loads it only when a computation asks for it | built, section 3 |
| B | an edit of a program computes marked answers of the server again that did not change; the search trusts the answers of the same compiler | built, section 4 |
| C | the edit only marks, the new code runs at once, and the check of the rest comes after it, as in Julia | waits for the owner: an edit could be accepted before its errors are known |

## 3. Way A

- `ProgramStore.marks` has the numbers of the marked questions that were not in the memory. `mark_readers!` in `server/StoredQuestion.gl` walks over the table `readers`, and `load_question!` gives the mark
  to a question when it comes into the memory. `Program.marked` has the marked questions in the memory. Both are empty at the end of each layer.
- The memory keeps the readers that the store has of each marked question, as a list of numbers (`list_stored_readers!`), and also what the walk knows about each reader that is not in the memory. So the
  first edit of a process asks the store, and the next ones do not. The list stays right, because a reader that comes later reads the question in the memory and stands in `Question.readers`. Without these
  lists, each edit asked the store again: `set --whole` with 10,000 functions did 1,338 M instructions in place of 1,120 M, and a new own `getproperty` beside 1000 open uses 83.6 M in place of 70.2 M.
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

## 4. Way B

**The cause.** A record of the server names the functions of the compiler that made the answer, and the search compares their versions first. A program that edits itself knows only the version of the whole compiler.
So the versions never fitted. When a function with a new answer asked for a marked answer of the server, the program computed this one again, also when no fact of it changed, and so on down the chain of the calls. In the
edit "a new field of `GraphicsCircle`", all 70,164 records that did not fit failed at the versions. Without this comparison 14,636 records do not fit, and these have a real reason.

**The repair.** A check names its compiler. A program starts new code only with the compiler of the server that built it, so its check has only records that fitted this compiler.

- `compare_reads!` does not compare the versions for the record that a question has now, when `is_from_this_compiler` says that the check is from the compiler that runs. It compares them for each other record.
- `open_stored_program` (`parser/NewCode.gl`) sets `is_checked` to false when only another compiler checked the version. Before, it took each answer of such a check as good.
- `open_program` checks a program of another compiler again, as before, and gives the new check a line of its own. So no record of another compiler comes into a check of this one.

**A possible later step.** The program could get a table with the version of each function of the compiler. Then it could also use a record of an older version of the program, for example after an undo. Each program that
edits itself would get larger, and the branch `giulia-compiler` would change.

## 5. The measure

**Way A:**

The complete editor, with one new process for each edit. `perf stat` counts the instructions. The machine had other work, so the times are rough.

| Edit | Questions in the memory, before | After | Instructions, before | After | Time with the store in the page cache, before | After | Time with a cold store, before | After |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| the body of `_render_circle!` | 14,980 | 13,239 | 0.85 G | 0.83 G | 0.2 s | 0.2 s | 1.5 s | 1.4 s |
| `getindex(ImmutableList)` | 285,995 | 4,552 | 18.9 G | 6.2 G | 2.65 s | 0.8 s | 14.8 to 16.8 s | 2.4 to 6.4 s |
| a new field of `GraphicsCircle` | 469,554 | 289,946 | 281.9 G | 237.8 G | 22 to 27 s | 18 to 20 s | not measured | not measured |

Before and after, the same number of questions has a mark (145,202 in the second edit) and gets a new answer (858 and then 1,008).

**Way B, on top of way A:**

| Edit | New answers, before | After | Instructions, before | After | The whole edit, before | After |
| --- | --- | --- | --- | --- | --- | --- |
| the body of `_render_circle!` | 59 | 39 | 0.83 G | 0.83 G | 0.13 s | 0.13 s |
| `getindex(ImmutableList)` | 1,008 | 272 | 6.2 G | 2.4 G | 1.9 s | 0.33 s |
| a new field of `GraphicsCircle` | 80,204 | 16,945 | 239.6 G | 108.9 G | 22.1 s | 7.2 s |

Both runs give the same errors. An edit of one function whose facts stay the same gains nothing: the program computed no more than the server there. The extra answers come when a function with a new answer asks for facts that
did not change. What stays for the new field is real work: 5,331 functions get other machine code.

## 6. The proof

| Check | State |
| --- | --- |
| a test that counts the loaded questions, red before | done: `test_marked_questions_stay_in_store` in `test/StoreTest.gl`. The walk from before loaded 72 questions for 20 callers and 27 for 5; now both numbers are equal |
| the random runs for way A | `queries`, `binder`, `own-edits`, `program-changes`, `repeats`, `store`, `forms`, `work-orders`, `collect`, `small-merges`, `histories` and 15 of 16 rounds of `questions`: no difference |
| the seed 1015 of `questions` | no difference, with the limit of 900 s for this one run. With 3 processors beside other work it goes over the normal limit of 120 s, also without this plan: 978 G instructions before, 940 G with both ways |
| way B: a program computes what the server computes | done: `test_program_computes_what_the_server_computes` (a chain of 20 functions: 47 answers before, 11 in the server) and `ProgramEditTest.jl` with a real program (28 before, 14 in the server) |
| way B: a check of another compiler, such as that of a newer server on the same store, with wrong answers in it | done: `test_program_keeps_no_answer_of_another_compiler` for an edit and `RunCodeStoreTest.jl` for new code. Both find the planted fault "each check counts as one of this compiler" |
| the random runs for both ways | `own-edits`, `program-changes`, `store`, `forms`, `queries`, `binder`, `collect` and `histories`: no difference |
| a planted fault "one mark is missing", here 1 of 16 marks in the store | `store` finds it in 6 of 8 rounds and `own-edits` in 3 of 4. `queries` and `binder` do not find it |
| `exact`: no row more than 2 % worse | open, in the join |
