# A call is checked for a tuple one time

State: built on the branch `method-types-once`, not landed. **The owner** approved the repair of `check_tuple_selection!` on a branch on 2026-12-28, without a land.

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

- [ ] Count how often the check asks for the types of the same method.
- [x] The question, the search for the callers, the documents and a test in `QuestionTest`.
- [x] The near tests: 15 files. `QuestionTest` has new lists for two edits, because an edit of a method now checks fewer callers again: a body with a call of `measure(Any)` reads no list of methods, but only that the run can select one.
- [x] The comparisons: 16 rounds each of `questions`, `type-parameters` and `properties`, no difference.
- [ ] The first check of the whole editor, three runs of each side in turns. When the gain is under 5 %, the work stops.
- [ ] The land. It needs the word of the owner.
