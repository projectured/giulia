# A comparison of two branches is always complete

> **Status (2026-12-25):** done. All four steps are done, and section 6 says what the work found.
> The owner decided on 2026-12-23 how `compare` selects the form of its answer, and approved the plan on 2026-12-25: "Implement the plan".

## 1. The problem

The owner, 2026-12-23: "design the short form of compare next".

`giulia compare <branch> <branch>` gives each definition that differs, with its changed lines. The entries of an answer have at most 10,000 characters
([decision 133](../../documentation/design/architecture-decisions.md#133-the-lists-of-an-answer-share-its-room)). `compare` fills this room in the order of the names, and gives only a number for the rest,
such as `"left_out": 85`. **So when an answer is too large, the agent does not learn which definitions changed.** It must ask again with `--all`.

**This is the usual case for a branch.** The table counts the last 50 branches that landed until 2026-12-23 and changed the compiler or the server of Giulia:

| What the answer gives | Median | 90 % | Largest | Over 10,000 characters |
|---|---|---|---|---|
| the changed lines, as today | 54,376 | 147,752 | 564,695 | 38 of 50 |
| only the names, one entry for each definition | 5,899 | 18,469 | 63,998 | 15 of 50 |
| only the names, listed by group | 3,804 | 11,276 | 36,821 | 9 of 50 |
| only the number of changes in each group | 629 | | 2,070 | 0 of 50 |

In the 38 answers that are too large, the median is 122 changed definitions, and the answer shows 37 of them. For 231 single commits, 115 answers are too large with the changed lines, and 9 with only the names.

**These sizes are estimates.** A script read the definitions from the files of git and wrote the JSON of each form. The server did not make these answers. Section 6.4 has the sizes from the server, and they agree.

**The agents had this problem too.** In [the comparison with text files](the-tools-of-an-agent-are-functions.md#1015-the-design-of-the-comparison-in-a-large-program), task 2 asks which change moved the
total of an invoice. The whole answer of `compare` had 22 KB. The agents with text files asked git for the names of the changed files first, and then read the changes of 5 to 9 files. They read less than half of
the text: 17,780 characters against 39,644, as medians.

## 2. What is decided

| | Decision | Source |
|---|---|---|
| 1 | The size of the answer selects its form, and an option can name the form. | the owner, 2026-12-23: "Have both, automatic option and explicit" |
| 2 | `compare` takes names, `--in` and `--reached-by`, and `list` and `uses` take `--reached-by` too: the recommendation of section 4. | the owner, 2026-12-25: "Implement the plan" |

## 3. What the assistant proposes

| | Proposal | Rejected |
|---|---|---|
| P1 | Without an option, the answer has the most exact form that fits completely: the changed lines, then the names by group, then the number of changes in each group. | Lines for the first definitions and names for the others: which definitions have lines then depends on the order of their names. |
| P2 | `--names` and `--counts` name the short forms. | `--numbers` for the counts: `show --numbers` prints the numbers of the things. An option for the lines: it would give the cut answer of today. |
| P3 | `--all` takes the limit away. Alone, it gives all lines, as today. With `--names`, it gives all names. | |
| P4 | A form that the agent named stays, also when it does not fit. `left_out` then gives the number of the missing entries. | Another form than the one that the agent named. |

The names by group:

```
{"old_program": 2, "program": 9, "groups": [
  {"group": "price.gl", "changed": ["compute_line_net(OrderLine, Customer)", …]},
  {"group": "report.gl", "added": ["compute_sales_of_year(Shop, Int)"]}, …]}
```

Each group has a list for each kind of change that `compare` knows: `added`, `removed`, `changed`, `bound`, `renamed`, `moved` and `renumbered`. The counts have the same fields, with a number in place of each list.

## 4. The three ways to select definitions

The owner accepted the recommendation with the plan (decision 2).

**The question was: do we want all three ways to select definitions in `compare`, with `--reached-by` also in `list` and `uses`?**

**The problem:** after an answer with only names, the agent needs the lines of some of these definitions. `compare` takes two branches and nothing else, so the agent can not ask for them. `show` gives the whole text of a
definition in one branch. The agent must then ask two times, and find the difference itself.

| The agent knows | Command | Exists today in |
|---|---|---|
| the names | `giulia compare release main compute_line_net compute_tax` | `show`, `uses` |
| the group | `giulia compare release main --in price.gl` | `uses`, `list` |
| only which function gives another result | `giulia compare release main --reached-by print_invoice` | no command |

A function reaches the functions that it calls, the functions that these call, and so on. A changed definition is in the answer when the named function reaches it in one of the two programs.

**The recommendation of the assistant: all three.**

- **Names and `--in` add no new word.** The other queries have them already.
- **`--reached-by` answers the question of task 2 directly.** About 50 definitions differ there, and `print_invoice` reaches 9 of them. A script that follows the names in the text counted this.
- **It is one rule for each query that has `--in`,** and no special case of `compare`. `giulia list main --reached-by print_invoice` gives all that this function uses, and no command gives that today.
- **The server has the search already:** `find_reached_slots` in [TestRun.gl](../../server/TestRun.gl), for the tests, `build` and `profile`.

**The alternative: only names and `--in`.** It is smaller. An agent that knows only the wrong result must then follow the calls itself, with `show`. For a test that does not pass, `explain` finds the cause already, so
`--reached-by` helps only when no test shows the difference.

**Two points were not known before the work.** Another search of the server solves both: `list_used_things` in [MergeReport.gl](../../server/MergeReport.gl), which `merge --with-used` uses. It gives the
constants, the structs and the methods that a definition uses.

- **A changed constant, and the comment of a function:** a constant is a thing that the search follows. A method that is in the part brings the line of its function, which has the comment.
- **A function with an error:** the checker does not know each of its calls, so the function reaches each method of the functions that its text names. The part is then too large, but nothing is missing.

## 5. The steps

- [x] **Step 1: the three forms,** with `--names` and `--counts`, in [QueryAnswer.gl](../../server/QueryAnswer.gl).
- [x] **Step 2: names and `--in`** for `compare`, in [QueryPart.gl](../../server/QueryPart.gl).
- [x] **Step 3: `--reached-by`** for `compare`, `list` and `uses`.
- [x] **Step 4: the land,** with the exact measures (section 6.5). The branch lands in a shared entry with the identifiers of the stores, so both have one seed, and the last checks run on the joined commit.
  The order: the end of the general codes lands first, because it changes the lists of uses too. Then the merge of `main`, 60 rounds of `queries` (seeds 5000 to 5059) and `reached` once more, the measures, the seed and the land.

The first three steps changed the documents and the help text with the code: [the command reference](../../documentation/guide/command-reference.md#a-comparison-of-two-branches), the guide for agents,
[the tools of an agent](../../documentation/design/agent-tools.md#read-the-program) and [decision 225](../../documentation/design/architecture-decisions.md#225-a-comparison-of-two-branches-is-complete-in-the-form-that-fits).

## 6. What the work found

### 6.1 The decisions of the work

They are proposals of the assistant.

- **Only the server in the language has the new forms.** The server in Julia serves the tests and goes away. It refuses the new options with a text that says so.
- **"Without an option" means the first form that fits.** `compare --all` gives the lines, as before.
- **A type comes with its methods.** This holds for the names in a command and for `--reached-by`. A method of the call of a value, such as `(limit::AtLeast)(value::Int)`, belongs to its type too. The first version followed only the
  calls that the checker knows. The random comparison found programs in which a value was called at a place where the checker does not know its type.
- **The code of a method with type parameters needs no search of its own.** Each type and each function that an exact code can get is named by a definition that is in the part, and it brings its methods.
- **The change of a field is in the part when its struct is.** So `compare main agent-a State` gives the new name of a field of `State`.
- **A named field means its struct with its methods.** The first version took only the struct, so `compare main agent-a State.x` gave less than `compare main agent-a State`. The comparison `servers` found it with the seeds 3002 and 3004.

### 6.2 The checks

| Check | What it shows |
|---|---|
| [CompareTest.jl](../../test/CompareTest.jl), 81 checks | the forms, the selections, the refusals, and what a definition reaches |
| the comparison `servers`, 9 rounds | a plain model in Julia selects the changes of random names, groups and definitions from the whole answer, and the server gives the same changes in each form |
| the new comparison `reached`, 9 rounds with 326 calls | each function of a random program gives the same result in a program that has only the definitions that it reaches |
| the new comparison `reached-edits`, 24 rounds | each random edit that gives a test another result is in the part of `--reached-by` for this test |
| the comparisons `queries` 3 rounds, `store` 2, `forms` 2, `small-merges` 3, `program-merges` 2, `binder` 1 | the work for the parts and the correction in `merge` changed no other answer |

After the merge of `main` with the end of the general codes (4d6c58bf1), these checks ran again: six test files, 60 rounds of `queries` with the seeds 5000 to 5059, 4 rounds of `reached` and 3 of `servers`. All pass.

After the merge of `main` with the shared entry of repairs (a18ba6662), eight test files with 2,775 checks ran, and 8 rounds each of `servers` and `reached` with the seeds 1000 to 1007. All pass. Before that, `servers` with the seeds
3000 to 3007 found two differences in the answers of edits. `main` gives both for the same commands, so they are not from this work. They have the numbers 107 (the callers of a changed result) and 108 (the open uses in the answer of a `delete`).

The plan asked the comparison `queries` for the check of the forms. It uses the server in Julia, which does not have them, so the check is in `servers`.

### 6.3 A fault in `merge --with-used`

The comparison `reached` found a fault that was there before this work. `list_called_methods` asked for the body of a method with keywords also when the method has type parameters. There is no such answer, so `merge --with-used` stopped
with "a fault in the server: the index 1 is outside". The branch corrects it, and [SmallMergeTest.jl](../../test/SmallMergeTest.jl) has the case. It is the fault 81,
and `main` has it too: the new test stops there in the same way.

### 6.4 The real sizes

The server got the programs of the last 50 branches that landed until 2026-12-25 and changed the compiler or the server. Each program is the server of Giulia with its compiler, as a branch before and after the land.

| Characters of the answer | Median | 90 % | Largest | Over 10,000 characters |
|---|---|---|---|---|
| all lines, `--all` | 47,791 | 144,708 | 371,509 | 38 of 50 |
| the names, `--names --all` | 3,733 | 11,883 | 25,908 | 9 of 50 |
| the counts, `--counts` | 826 | 1,942 | 3,511 | 0 of 50 |
| **without an option** | 3,638 | 7,628 | 9,695 | 0 of 50 |

- **Without an option, no answer leaves something out.** 12 have the lines, 29 the names and 9 the counts.
- **The time:** `compare` without an option takes 66 ms as the median and 292 ms at most, and with all lines 101 ms and 333 ms.
- **`--reached-by` in this large program:** `answer_compare` reaches 3,965 definitions of the newest program. `list` needs 0.2 s for them, and `compare` 0.8 s, because it searches in both programs.

### 6.5 The cost of a complete answer

The guard of the measures stopped the first version. The row `compare main other` compares 100 changed functions in a program of 10,000, and their lines do not fit. `main` stops at the first one that does not fit, but the new `compare`
goes on and writes the 100 names. The table has the instructions of the request.

| Version | Instructions | Against the record |
|---|---|---|
| the record on `main` | 23.34 million | |
| the first version | 26.83 million | +15.0 % |
| the last version | 22.68 million | -2.9 % |

- **The check of the contents.** The names need to know if a definition has another text, or if only a name in it means another thing. The first version printed both texts for this. A content is the text with numbers in place of names, so
  it is enough to look at the first difference of the two contents. When the names or the signs there are different, the texts are different too. Only when they are the same, or when there is a space, `compare` prints the two texts.
- **Two wrong forms of this check.** The printer writes a number as `var"~k3f9a2m7qd"`, and as `$(var"~k3f9a2m7qd")` in a text with values. The first form of the check did not know this: a function that calls a name without a thing got
  "changed" when the name got one, and the lines say "bound". [CompareTest.jl](../../test/CompareTest.jl) found it. The second form printed the texts for each difference in a name, and the row was 6.6 % worse. The comparison `servers`
  counts the "bound" definitions now, about one in each round.
- **The search for a name of Julia.** The reader looks for each function name in the list of all names of Julia. In a content, the name is the number of a thing, which is never in the list. The reader now asks this first, so each read of a
  content is cheaper, and not only in `compare`. A `load` of one more commit needs 8.7 % less than its record,
  one of ten commits 10.3 % less, and one into an empty store 1.2 % less.
- **`list --in`** made a copy of the numbers of all definitions, 0.9 % of its instructions. It reads each group in turn now.
- A first repair kept the change that the pass for the lines found. It saved nothing, because the printer keeps its texts, so it is not in the code.
- **The other rows.** No row is more than 2 % worse than on `main`. `list main position` is 0.7 % over its record. `show main wrap` is 3.0 % and `show main wrap State work_1` 3.9 % over the record, but `main` and the other
  branches of the day have the same values, so this work is not the cause.

### 6.6 An error can come from a definition that no text names

An adversarial test on the shared entry found the fault 114: `compare --reached-by test_label` left out the change that blocked the test. The first version took all methods of each function that the text of a definition with an error
names. But `value[2]` does not name `getindex`, and `hash(value)` does not name `==`.

The list of the inputs of the compiler, `ASK_SOURCE` to `ASK_SUBTYPES` in [Question.gl](../../compiler/Question.gl), says which definitions can change an answer. The part now follows each input that a new definition anywhere in the
program changes:

| Input | Example | In the part |
|---|---|---|
| the methods of a name | `value[2]`, `hash(value)` | with an error: each own method of a function of the language |
| the structs that have a field | `value.size` with an open type | with an error: each of these structs |
| the scoped values | the message of an error: "`push!` changes an object of a scoped value" | with an error: each of them |
| the types below a type | `subtypes(Mark)` | also without an error: each of these types |

- **The random comparison `reached` could not find this,** because its programs have no errors. The new comparison `reached-edits` makes one edit at a time in a program with tests, and most edits block a test. It found the case with the
  field.
- **A first repair was too narrow.** It took an own method only when the part has the types of its arguments. But the checker looks at each method that an open value can select, also at one for a type that the test never makes.
- **The rule for the scoped values has no test of its own.** In the trials a new scoped value changed only the message of an error. No program is known in which it makes a valid method invalid. The rule can only add a
  definition to the part.
- **The price:** the part of a function with an error is larger. The part of a function without an error is the same as before, but for `subtypes`.

### 6.7 The merge with the `main` of 2026-12-29

The branch waited four days and was a part of a shared entry. It became a land of its own on 2026-12-29, with the repair of the fault 114. `main` had new kinds of definitions by then, and `--reached-by` follows them now:

| New on `main` | What `--reached-by` does |
|---|---|
| the call of a macro between the definitions, which defines structs and constants | the call has one text, so each definition in it brings the call, all that the call defines, the macro and what the text names |
| a constant with a computed value | its code calls methods as a method does, also a method of a function that it has as a value |
| an own `getproperty`, which `label.size` calls | nothing new: the rules of section 6.6 find it, also for a value of an open type, and the test has three cases |
| the methods of an abstract type, which are members of the type | the list of these methods is that of the program, so the search takes a copy before it adds the methods of the call of a value |

- **The help of the command line** has the options, and no longer a text in the server: [Help.txt](../../runtime/Help.txt).
- **The checks:** 22 test files with 5,647 checks, 4 rounds each of `reached` and `reached-edits`, 3 of `servers` and `queries`, and 2 of `small-merges`. One test failed, because two lists of the files of the server did not have
  `QueryPart.gl`.
- **Three corrections of other comparisons are in this land.** The reader of the tests took a line `$(list...)` in a struct for a statement of the loop around it. The comparison of the readers did not know that Julia reads
  `declares(writes, part; x = 1)` as a call. And the comparison `type-parameters` made a limit with a union and a type parameter, which the language refuses.

### 6.8 A definition behind a method with a type parameter (fault 333)

"Giulia adversarial" compared 158 pairs of branches before the land. In 64 of them, the answer of `--reached-by` missed the edit that gave the test another result. Each of these pairs has a method with a type parameter:

```julia
function use(x::T, y::T) where {T}
    return x == y
end
```

A test calls `use(Own(1), Own(2))`, and an edit changes the own `==` of `Own`. `merge --with-used` on `main` had the same gap, so a merge of the test left the own `==` behind. This is fault 333.

- **The cause:** both searches asked for the calls of the method in its own slot. This answer leaves out each call with a value of the type `T`, because the check of the method does not know the type. Only the code for the types of
  a call, `use(T, T) where {Own}`, names `==(Own, Own)`.
- **The repair:** the search also reads the codes that a definition calls. What such a code uses more than its method belongs to the caller. So the test uses `==(Own, Own)`, and `use` does not.
- **A method without a caller** comes with the code that a run selects. A command can name the method, a function can have it as a value, and a value of a type can call it.
- **A function as a value** brings what a call of it uses, also in a merge. For `apply(use, Own(1), Own(2))`, the slot of the type of `use` names the code that a call of the value runs.
- **A struct whose value is called** has the same rule (fault 338). A merge brought the struct `Adder` without its method `(adder::Adder)(number::Int)` when the test called the value from a field of the type `Any`. The owner
  approved this repair on 2026-12-30.
- **The types below a type** came only with `--reached-by`. They come with `merge --with-used` too now, because a test with `length(subtypes(Shape))` needs them.
- **A first repair gave the caller too much.** It took everything that the called code uses. A merge of `wrap` then said that `wrap` uses `double`, and only the default value of `add(x, y = double(x))` uses it.
- **The random comparison `reached-edits` could not find this,** because its programs had no type parameters. Now half of its tests call their function through a method with a type parameter for each argument.
  With the search before the repair, 8 rounds have 9 results without the edit in the part. With the repair, they have none.
- **The checks:** 12 test files, 18 rounds of `reached-edits`, 11 of `small-merges`, 4 each of `reached` and `servers`, and 2 of `queries`. [TypeParameterReachTest.jl](../../test/TypeParameterReachTest.jl) and
  [CallableStructMergeTest.jl](../../test/CallableStructMergeTest.jl) have 23 programs of "Giulia adversarial".
- **A gap that stays (fault 340):** a merge with `--with-used` does not look into a function that the target already has. When `order(a, b)` calls `isless(a, b)` in both branches and only the source has the own
  `isless(Own, Own)`, a merge of the test leaves this method behind, and the test fails. `sort` of the library is such a function. `main` had this gap before this branch too, so its repair is not a part of it.

### 6.9 The search for the lines ends early

The search of 6.8 made the row `compare main other` 4.4 % more expensive than on `main`. A profile showed a larger cost that `main` has too: when the lines of 100 changes do not fit, the server printed 60 to 90 definitions with their lines,
threw them away, and wrote the names.

- **The repair:** the server knows the fewest characters that the entry of each change needs. It stops as soon as the entries that are written and the smallest rest are together more than the answer can have. The form of the answer
  stays the same.
- **The numbers on 2026-12-30:** 16.54 million instructions, and 21.01 million on `main` 5e06518f8.
- **The checks:** [CompareTest.jl](../../test/CompareTest.jl) makes answers that have exactly 10,000 characters, and one more, with a change of each kind. Then 5 rounds of `queries` and 4 of `servers` ran without a difference.
