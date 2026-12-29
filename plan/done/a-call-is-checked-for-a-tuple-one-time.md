# A call is checked for a tuple one time

State: all steps are done, and the change lands with the joined land of the lists in brackets, the log and the memory profile. **The owner** approved the repair of `check_tuple_selection!` on a branch on 2026-12-28. On 2026-12-29 **the owner** approved the land and the push in this joined land, when all tests pass and no measure is more than 2 % worse because of it.

## 1. The problem

A call with a value of an open type, such as `getproperty(value, :size)` with `value::Any`, selects its method in the run. The run knows the type number of a value, and all tuples have one number. So the compiler
refuses a call when a tuple type of a method would decide the selection, as in `measure(pair::Tuple{Int,Int})`. For this it compares the call with each method that can fit it.

The time profile of the first check of the whole editor has 20.9 % of its time in this comparison (`check_tuple_selection!` with its calls). Nearly all of it comes from the uses of properties: the editor has about 1,100 own methods of
`getproperty`, and each body with a use of a property of an open value made the same comparison again.

## 2. The design

The error of a call, or an empty text, is the answer of a new question, `ASK_TUPLE_OBSTACLE`. Its name is the slot of the call. A body reads one answer in place of the types of each method.

- The question notes what it reads, as each question does: the list of the methods that can fit, their signatures and the names for types. So an edit computes the right answers again.
- The search for the callers of a function also goes through these answers, because a body with this error can read nothing else about the function.

Not taken: a table in the memory of the process with the types of each method. No record says which types a body used, so an edit does not know which bodies it must check again
([decision 284](../../documentation/design/architecture-decisions.md#284-the-methods-that-can-fit-a-call-are-an-answer-of-the-store) has the same reason). The functions of the compiler that ran for a value of the table would also be missing in the records of its later readers.

## 3. The steps

- [x] The count, for the first check of the whole editor: 378,018 checks for 23,442 different calls. They compared 29.6 million methods, and at least 35.5 million questions for the types of a method had 78,540 different methods.
- [x] The question, the search for the callers, the documents and a test in `QuestionTest`.
- [x] The near tests: 15 files. `QuestionTest` has new lists for two edits, because an edit of a method now checks fewer callers again: a body with a call of `measure(Any)` reads no list of methods, but only that the run can select one.
- [x] The comparisons: 16 rounds each of `questions`, `type-parameters` and `properties`, no difference.
- [x] The first check of the whole editor, three runs of each side in turns. The gain is 19 % of the instructions and 18 % of the time. Section 4.
- [x] The merge of `lists-and-log` 687ad5962, which the joined land starts from, and the near tests again: 16 files pass. `OperationServerTest` has new counts, because the result of a test that stopped now stays, so an edit runs only the
  test whose call takes the method. The new counts also hold for 687ad5962 without this change.
- [x] The comparisons again: 16 rounds each of `questions`, `type-parameters` and `properties`, no difference. A process of `questions` needs 6 GB, so a job for it needs 9 GB.
- [x] The exact measures against 687ad5962. No row is more than 1.0 % worse. Section 5.

## 4. The numbers

One processor, a job with 6 GB, a new store for each load, on 2026-12-28. The commit before the repair is 465d02797. The instructions of the runs of one side differ by less than 0.01 %.

| | before | with the repair |
| --- | --- | --- |
| the first check of the whole editor | 1,665 G instructions; 152.3, 155.9 and 149.9 s | 1,348 G instructions; 126.5, 124.3 and 125.1 s |
| the first edit of a body, which starts the holder | 77.7 G, 6.4 s | 77.8 G, 6.3 s |
| the next edit of a body | 0.87 G, 0.1 s | 0.87 G, 0.1 s |
| a new struct | 1.35 G, 0.2 s | 1.35 G, 0.2 s |
| a new method of `print_document` | 7.4 G, 0.8 s | 4.1 G, 0.5 s |
| a new own method of `getproperty` | 409 G, 38.5 s | 131 G, 14.9 s |
| states, records and readers in the store | 788,266, 599,304 and 5,298,296 | 811,708, 622,746 and 5,372,432 |
| the file of the store after the edits | 900 MB | 903 MB |

The answers of the load and of the five edits have the same bytes on both sides.

## 5. The exact measures

The branch e1029c923 against 687ad5962, on 2026-12-29. These rows of instructions and of counts moved by more than 0.5 %:

| Row | before | with the repair |
| --- | --- | --- |
| the check of 200 functions with 10 open calls each, 2000 methods, instructions | 2,533 million | 750 million, 70.4 % fewer |
| answers that the first edit writes, a program where the run selects much | 2,518 | 2,544, 1.0 % more, because the answers of the new question are among them |
| `list main --in main.gl`, 10000 functions, instructions | 22.34 million | 22.19 million, 0.7 % fewer |
| a rename of a function with 1000 callers, 10000 functions, instructions | 2.05 million | 2.03 million, 0.8 % fewer |

The row "from an edit of an older program to its results, 20 edits by others, instructions" has two values, about 157 and 163 million, on both sides. In one run of each side, the repair looked 3.5 % worse, because the run before it gave the low
value. Eight runs of each side in turns have 163.2 million before and 163.1 million with the repair in the middle.
