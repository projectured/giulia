# The compiler names all, and never picks one

> **Status (2026-12-31):** approved by the owner on 2026-12-22, with its proposals 1 to 6 (section 2), and with the decisions C to F of 2026-12-25. The work is on the local branch `names-all`, which holds the work of `names-all-probe`. Of step 1, some random programs are missing. Of step 2, the parts 2.1 to 2.3 are built, and the decisions C, D and F are open (the list of the steps says what is missing). No land without the word of the coordinator.

## 1. The goal

Each new thing gets a long random number, such as `~k3f9a2m7qd`. The compiler knows the things only by these numbers, so it puts the methods of a function in
the order of the numbers. This order means nothing, and it is another one in each store. But at some places the compiler takes the first method of the list. So one
program can give different answers in two stores.

This plan answers one question:

**Does one program give the same answers in each store, whatever numbers its things have?**

It breaks [GAR-KEPT-EQUALS-NEW](../../documentation/rule/architecture-invariants.md#gar-kept-equals-new) today: a kept answer can differ from the one that a new
store gives.

### The first case: a call that waits for more than one method

```julia
function area(shape::Box)      # has an error
function area(shape::Ring)     # has an error

function show_area(shape::Union{Box,Ring})
    return area(shape)
end
```

| Store | The answer about `show_area` |
|---|---|
| first | it waits for `area(Box)` |
| second | it waits for `area(Ring)` |

`find_select_obstacle` of [Checker.gl](../../compiler/Checker.gl) returns the first method without a result type. The random comparison `proof` found this with the seed
1002, and [plan B](a-call-selects-its-method-when-the-program-runs.md) has it as an open fault of its part 6.2 on the branch `open-types-proof`.
The same comparison with `compare_three_systems(MersenneTwister(462), 24)` shows the fault with two methods that have an error:
the server names `f1(T2, S2, T2)` for `test_9_1()`, and an empty store names `f1(T2, S2, S2)`.

The run has the same fault. Three methods `pick(::Union{A1,Nothing})`, `pick(::Union{A2,Nothing})` and `pick(::Union{A3,Nothing})` fit a call with `nothing` from a
place of the type `Any`, and the error names two of them. The same program in 8 stores names 5 different pairs. The random comparison `executables` found it with the seed
5001: the code of the tests names one pair, and the file of `build` another one.

### The second case: methods that call each other

A method that calls itself needs a written result type. Here three methods call each other, and none has one:

```julia
function draw(shape::Union{Box,Ring})
    return draw_part(shape)
end
function draw_part(shape::Box)
    return draw(shape.inner)
end
function draw_part(shape::Ring)
    return draw(shape.inner)
end
```

`compute_select_result_type` of [Selection.gl](../../compiler/Selection.gl) asks for the type of one method of `draw_part` after the other. The first one leads back to
`draw`, and `answer_circle!` of [Question.gl](../../compiler/Question.gl) then gives the error to the methods of this loop only:

| Store | `draw` | `draw_part(Box)` | `draw_part(Ring)` |
|---|---|---|---|
| first | error | error | waits for `draw` |
| second | error | waits for `draw` | error |

**A run showed it on 2026-12-25:** the same text in 16 new branches of one store gave two different answers.

**This is the reason why the converter of the editor counted 4,409 errors in one run and 4,428 in another one,** for the same text. The probe gave the whole editor, 124,113 lines, to two
new stores. Each store has 12,833 errors in 5,257 definitions, and 57 of them say `… calls itself …`. Eight definitions have an error in one of the two stores only, four in each store, and
all eight errors are errors of a circle. No other error differs. The two totals are equal here by chance. The text of the two old runs is another one, and the probe did not repeat them.

| Only the first store has the error | Only the second store has it |
|---|---|
| `_content_to_string(TextBlock)`, `_text_to_string(Any)` | `_encode_appearance_value(ThemeLength)`, `evaluate_operation(Any, ReplaceViewStateOperation)` |
| `retarget_held_row_open(WrappingOperation, Any, FieldReferenceStep)` | `_has_item_operation(WidgetMenu, Any)` |
| `print_document(TooltipWindowProjection, Any, TooltipWindowState, PrinterContext)` | `_open_context_menu(ContextMenuWindowProjection, Any, ContextMenuWindowIoMap, RecordPopupOpenerOperation)` |

Three lists of `callers` in the answer of the edit differ with these errors, and the warnings about a call without a winner name another list of types.

### The third case: a circle beside a method with an error

An adversarial test found this case on 2026-12-25. One method has an error, and the other one calls itself and has no written result type:

```julia
function get_part(x::Inner)
    missing_function(x)
    return 1
end
function get_part(x::Outer)
    return get_part(x.value)        # `value::Any`, so the run selects the method
end
```

| Branch | `get_part(Inner)` | `get_part(Outer)` | Blocked functions |
|---|---|---|---|
| in some branches | error | error: "calls itself and has no written result type" | 0 |
| in the other branches | error | no error, it waits for `get_part(Inner)` | 1 |

So the number of the errors and the number of the blocked functions change with the random numbers too. Of 24 branches, 14 gave one answer and 10 gave the other one. The
agent that repairs `get_part(Inner)` first sees a new error in some branches only. The rule of section 2 must hold here too: both facts are in the answer of each branch.

**`uses` and `callers` change too.** For a blocked function, these questions follow the name in `blocked_by`, and this name is another method in each store. The random
comparison of 2026-12-25 found 4 such programs. So the probe of step 1 also compares the answers of `uses` and `callers`.

A function with one method has no such choice. The tests `test_checker_gives_the_same_answers_in_each_order_…` of `CheckerTest.gl` show this for calls of functions with one
method each.

## 2. What is decided

**A. The compiler names all reasons and never picks one.** The owner, 2026-12-22: "yes, the compiler names all reasons and never picks one". This holds where the program gives
no order. The lines of a function have an order, so "the first call of the function that has no type" stays as it is.

- **Rejected:** the first one in the order of the names. A new name then changes an answer, so a rename must check the callers again.
- **Rejected:** the oldest one. Two stores can get the same methods in another order.

**B. Each method of a group that calls itself gets the error.** The owner, 2026-12-22: "yes, each method of the group gets the error". Each error names the group.

- **Rejected:** one error for the group. An error belongs to one definition and one line, so this needs a new form of an error.

**C. A call is an error when a type parameter can get two types only because of the order of the numbers** (fault 89, point 1 of section 3.4). The owner, 2026-12-25: "yes, make it an error that names both
types".

- **Rejected:** the order of stock Julia. It comes from the names of the types, so a rename can change the result of a run.

**C also holds when two members of the method's union fit with different types** (the second place of fault 89, point 6 of section 3.4). The owner, 2026-12-25: "yes, the same error that names both types".

- **Rejected:** the order in the text of the method. Stock Julia does not follow it for `Type{…}`, and two unions with the same members are one type.

**D. A call has the type that is above all results of its methods, and `Any` when there is no such type** (fault 88, point 2 of section 3.4). The owner, 2026-12-25: "yes, use the type above all results,
otherwise Any".

- **Rejected:** always `Any` when the types differ. The checker then finds fewer errors, and more calls need a selection in the run.

**E. The text of a union has `Nothing` first, and then the other types in the order of their names,** in a run and in each answer (fault 85, point 3 of section 3.4). The owner, 2026-12-25: "yes, Nothing first,
then the order of the names".

- **Rejected:** the order of stock Julia. A run must then know the fields of each type when it writes a text. The difference stays in the list of `language.md`.

**F. The cause of a fact is the first call in the text of the method that leads to it, and the first name in the alphabet where the text gives no order** (points 4 and 5 of section 3.4). The owner,
2026-12-25: "yes, the first call in the text, otherwise the first name".

- **Rejected:** all causes. Each cause is a way through many methods, so the list has no limit.

All other choices are proposals of the assistant. The owner approved the proposals 1 to 6 with the plan on 2026-12-22.

| | Proposal | Rejected |
|---|---|---|
| 1 | **An error shows the first ten names of a group** in the order of the alphabet, and the number of the others. The kept answer has all of them. | All names. A group of 300 methods then gives 300 errors with 300 names each. |
| 2 | **The server makes the order when it shows an answer.** The compiler does not know the names, and a kept answer needs no order. | An order of the names in the kept answer. A rename then changes it. |
| 3 | **`blocked_by` in the answer of `show` is a list,** and an empty one when nothing blocks the definition. Today it is one name or `null`. | Two fields, one for the first name and one for the others. |
| 4 | **A run that stops names each method that fits and that no other one beats.** Today it names two of them. | Two names and the count of the others: this picks two. |
| 5 | **A warning about a call without a winner names each list of types** for which no method wins, with the limit of proposal 1 when it is shown. Today it names the first list. | The first list. |
| 6 | **A test that can not run still names one definition with an error** in `error_in`: the first one in the alphabet that the test can reach. The server finds it when it shows the answer, so no kept answer has it, and it is the same one in each store. *Done* with the repair of fault 57 on 2026-12-30, before the steps. | All definitions with an error that the test can reach. After an edit of a base function, each of 1,000 tests then has a long list. |

## 3. The design

### 3.1 The places that pick one today

The probe of step 1 found them ([same-answers.jl](../../probe/same-answers.jl)). Each place has a small program there with the name in the second column. The third column has the counts of 20 new stores.
`12 / 8` says that 12 stores gave one answer and 8 stores gave another one.

**Places where the content of an answer changes.** The rule of section 2 fits all of them. Section 3.4 has five other places, which it does not fit.

| Place | The small program | Stores | What it picks | What it does after step 2 |
|---|---|---|---|---|
| `find_select_obstacle`, `Checker.gl`, and through it `==` and `isequal` | a call that waits for two methods with an error | 13 / 7 | the first method without a type. In a circle it takes the first method of the circle, or the first one that can fit. | gives all of them. The field `obstacle` of the answer about a function becomes a list. |
| `compute_select_result_type`, `Selection.gl` | a circle beside a method with an error | 11 / 9 | the first method without an answer, or with an error of the call | asks for the types of all methods with `ask_each`, and gives each error |
| `answer_circle!`, `Question.gl` | three methods in a circle | 11 / 9 | the first loop that the search closes | gives the answer to the whole group (section 3.2) |
| `find_slot_without_winner`, `Selection.gl` | two lists of types without a winner | 11 / 9 | the first list of types without a winner | gives all lists |
| the same place, with more than 64 lists | more lists of types than the search looks at | 17 / 3 | the 64 lists that it looks at. In 3 stores the warning is missing. | the warning says that the compiler did not look at all lists, and names none |
| `find_winner` and `is_named_before`, `Machine.c` | a run with three methods without a winner | 11 / 5 / 4 | the two methods with the first names. In a test, these names are the long numbers. In the file of `build`, they are the shown names, so its text is the same one in each store. | names all of them |
| `find_call_obstacle`, `Instance.gl` | an instance with a function that has two methods with an error | 15 / 5 | the first method that can not run | the refused request names all of them |
| `find_type!` of a union, `Checker.gl` | a union of two structs with an error | 10 / 10 | the first struct with an error | gives all of them |
| `find_refused_method`, `Selection.gl` | two methods with a type that the checker refuses | 12 / 8 | the first method with such a type | gives all of them |
| `find_question_type!`, `Checker.gl` | a question about two methods with a type that the checker refuses | 12 / 8 | the first refused method of a `hasmethod` | gives all of them |
| `find_question_obstacle`, `SelectionCode.gl` | a question about two methods with a type that does not exist | 11 / 9 | the first method with an error | gives all of them |
| `check_tuple_selection!`, `TupleCheck.gl` | a tuple that selects between two methods | 12 / 8 | the first method with a tuple | the error names all of them |
| `find_tuple_method`, `TupleCheck.gl` | a function of the language with two methods for tuples as a value | 12 / 8 | the first method with a tuple | the error names all of them |
| `find_ambiguous_method`, `OpenOperation.gl` | two methods of push! that Julia finds ambiguous | 13 / 7 | the first method that Julia finds ambiguous | the error names all of them |
| `find_own_equality`, `LanguageMethod.gl` | a hash of a type with two methods of == | 15 / 5 | the first method of `==` | the error names all of them |
| `describe_inner_union`, `BracesType.gl` | a union in braces with two types below a third one | 13 / 7 | the first type that is below another one. The advice `write Union{Ring,Shape}` then leads to a second error. | the advice leaves out each type that is below another one: `write Shape` |
| `check_open_places!`, `Checker.gl` | a union of two types below a type of the language | 15 / 5 | the last type below a type of the language | the error names all of them |

**The names since step 2.** These functions of the table have another name now, because each of them gives a list:

| Before | Now |
|---|---|
| `find_select_obstacle` | `list_select_obstacles` |
| `find_slot_without_winner` | `compute_slots_without_winner` |
| `find_refused_method` | `list_refused_methods` |
| `find_question_obstacle` | `list_question_obstacles` |
| `find_ambiguous_method` | `list_ambiguous_methods` |
| `find_own_equality` | `list_own_equalities` |
| `find_winner` of `Machine.c` | `choose_winner` and `write_winner_reason` |
| `find_tuple_method` | gone: `check_tuple_selection!` does its work |

**Places where only the order changes.** The server puts these names in the order of the alphabet when it shows an answer:

- the methods in `there is no area(Int); area exists as …` (`add_missing_function!` and `add_missing_method!`, `Checker.gl`)
- the methods in `… fits … and …, and none of them accepts fewer types` (`select_method!` and `add_winner_warning!`, `Checker.gl`)
- the methods in `the methods for this value are …` (`add_missing_value_method!`, `ClosureCheck.gl`)
- the errors of the keywords, joined with `; ` (`compute_select_result_type`, `Selection.gl`)
- the methods in the text of a stop, `the language does not know which method Julia takes: … fits … and …` (`make_winner_stop`, `ListCall.gl`), which the probe did not find
- the members of a union in each shown text, also in the name of a method: `show_area(Union{Ring,Box})`. Two such names are one method. The lists of `show`, `uses` and `callers` stand in another
  order with them.
  **Done** for each message, slot and explanation (fault 552, `NameWriter` in [ShownText.gl](../../compiler/ShownText.gl)).
- the type in the fact "puts a value of the type `T` into a box, because its place has an open type" (`add_read_box!`, `Summary.gl`): it is the type of the first field with the name. The fact must
  name the types of all fields with this name.

**Places without a difference.** The probe also has a program for each of these: two circles with one method in both, circles of structs, abstract types, constants and names of types, `subtypes`,
`list_argument_types`, two methods of `show`, `hash` and `iterate` with an error, two methods with the same default values, and `error_in` of a test that reaches two errors.
So proposal 6 is on `main` in part: the server already takes the first name in the alphabet. `error_in` changes only when it follows a `blocked_by` of the first table.

Where a function has one obstacle today, it has a list of one afterwards. "After its first obstacle, a function asks for no other result type" stays: a function waits
for one call, and this call can have many methods.

### 3.2 The group

The search for an answer has a list of open questions, and each one waits for the next one. Today, a question that waits for an open one closes a loop, and the loop gets its answers
at once. The new rule:

1. The questions from the open one to the last one become one group, and get no answer yet.
2. The search goes on with the other questions that a member of the group needs. One of them can close another loop, and the two groups become one.
3. When no member needs another question, the whole group gets its answers.

So the group is each method that waits for itself through the others, and no order changes it. Each answer from outside the group is known before the group gets its answers. Today a
check in a loop can meet an answer that is there only because another function asked for it before.

**The list of the group stands in one answer.** The answer of the first function of the group has it, and the error of each method has a mark that names this function. So a store keeps the list one time, and not one
time for each method. The server puts the names into the place of the mark when it shows the error.

- **Rejected: an answer of its own,** as the first text of this plan said. The answers of a group come from one computation and have no record, so nothing would say when this answer is old.
- **Rejected: a list in each error,** as the first build had it. A group of 1,000 methods then has a million names in the store, about 16 MB, and the limit of section 5 is 2 MB.

### 3.3 What an agent sees

```
{"slot": "draw_part(Box)", "line": 2, "message": "draw_part(Box) calls itself through draw(Union{Box,Ring}), draw_part(Ring), and none of them has a written result type"}
```

With more than ten names, the message ends with `and 24 others, and none of them has a written result type`. A written result type for `draw` corrects all three errors here.

```
giulia show main show_area
{…, "blocked_by": ["area(Box)", "area(Ring)"]}
```

**How the server makes the order.** The compiler puts the names of a list between marks, and the server sorts them when it puts the names into the message
([decision 375](../../documentation/design/architecture-decisions.md#375-a-message-names-each-thing-of-a-list-and-the-server-makes-the-order)). The run process does the same with the names that it has.

### 3.4 Six reasons that the rule does not fit

At these places the compiler does not choose between reasons that an answer can name. So "name all" gives no answer here. The plan stopped at them, and the owner decided about each one on 2026-12-25 (decisions C to F of section 2). The rest of each point is the text of the assistant.

**1. The type that a type parameter gets (fault 89).** This is the worst one, because the run itself gives another value. Two computers can get different results from one program. A kept result of a
test is then not the one that another store would get, and [GAR-RESULT-OF-JULIA](../../documentation/rule/architecture-invariants.md#gar-result-of-julia) does not hold.

```julia
function get_first(parts::Vector{Union{Vector{T},Vector{S}}}) where {T,S}
    return T
end
function test_first()
    return get_first(Union{Vector{Box},Vector{Ring}}[]) === Box
end
```

Stock Julia gives `Box` for both orders in which a program writes the union. In Giulia the test passed in 13 of 20 stores and failed in 7. `equal_union!` of `TypeMatch.gl` gives `T` the first member of the
union that fits, and the members have the order of the long numbers. The compiler can not take the first name in place of this, because it does not know the names, and a rename must change no answer.

- **Decided (C):** the call is an error when two choices give a type parameter two types. The error names both: `get_first(…) can give T the type Box and the type Ring`. This is the rule of section 2: name all,
  and never pick one. Stock Julia then runs a program that Giulia refuses, so `language.md` needs one more line in its list of differences. The error is only for a choice between the members of the
  union of the call, because only their order comes from the numbers. `f([1])` with `f(x::Union{T,Vector{S}}) where {T,S}` stays as it is: the members of the method have a fixed order.
- *Rejected:* the order of stock Julia. Each program then runs as in Julia. But this order comes from the names of the types. So a rename of `Box` can change the result of
  a run, and each kept answer must know the names that it used.
- *The cost:* `find_parameter_types` of `TypeMatch.gl` must look for a second fit after the first one, and the checker and the run need the text of the error. Only a method with two such members in one
  union pays for it. `main` has no error for this case today. Some tests have a method with two such members (`TypeParameterFormTest.jl`), but no call in them has this choice.
- *The editor:* none of its 618 method heads with `where` has two members with a type parameter in one union, and neither has the library. So nothing waits for the repair.
- **In the run:** a call with values of open types selects its method when the program runs, so `equal_union` of [TypeMatch.h](../../runtime/TypeMatch.h) needs the same rule. `fits_method` goes on after the
  first fit when it gives the types of the type parameters. A second fit with other types ends the run with a text that names both types, as `stop_match` does it for other forms. No `catch` takes this
  end, as for a call where no method wins. A question that needs only a yes or no, such as `hasmethod`, needs no second fit.
- *Rejected:* the order in which the program writes the union. A union has one form for each order, as in Julia, so the order of the text is not in the type.

**2. The type of a call (fault 88).** It changes which programs have an error. Stock Julia has no such error: it runs the program, and stops only when `take_number` gets a `Box`.

```julia
function make_part(shape::Box)::Box … end
function make_part(shape::Ring)::Ring … end
function make_part(shape::Tube)::Shape … end          # Box, Ring and Tube are below Shape

function copy_part(shape)
    return make_part(shape)
end
```

| Stores | The type of `copy_part(Any)` |
|---|---|
| 16 of 20 | `Shape` |
| 4 of 20 | `Any` |

`compute_select_result_type` joins the types of the methods one after the other with `join_results`. `Box` and `Shape` give `Shape`, and then `Ring` changes nothing. But `Box` and `Ring` give `Any`, and
then `Shape` changes nothing. A tuple has the same fault in each part: `Tuple{Shape,Int}` in 12 stores, and `Tuple{Any,Int}` in 8. The results `Box`, `Nothing` and `Shape` give `Union{Nothing,Shape}` in
15 stores, and `Any` in 5.

So one program has errors in 12 of 20 stores, and none in the other 8:

```julia
function count_part(shape)
    return take_number(copy_part(shape))              # take_number(count::Int)
end
function add_part(shape)
    return copy_part(shape) + 1
end
```

The errors are `there is no take_number(Shape); take_number exists as take_number(Int)` and `` `+` needs a value of an exact type, copy_part(Any) gives Shape; test it with `isa` first ``. With the type
`Any`, the run selects the method, and the program has no error.

- **Decided (D):** the type of the call is the type of the results that has the values of all others, and `Any` when there is none. `find_widest_type` of `OpenField.gl` does this for the type of
  a field, and no order changes it. The parts of tuples follow the same rule. So each store gives `Shape`, and `count_part` has its error in each store.
- *Rejected:* `Any` when the types differ. The checker then finds fewer errors, and a use of the result is an open one more often.
- *The cost:* `compute_select_result_type` of `Selection.gl` collects the types first, and `join_results` of `OpenOperation.gl` gets a list. The types of some calls in the tests can change from `Any` to a
  narrower type.
- *The editor:* `map_operation_backward`, which most readers use, has methods with the results `EndSplitterDragOperation`, `InvokeActionOperation` and `Operation`, and the first two are below the third
  one. So a call that can reach these three can have the fault. It is the only function with this form among those with a known result type in the first store of the editor.

**3. The text of a union in a run (fault 85).**

```julia
function test_text()
    return string(typeof(Union{Tube,Box,Ring}[Box(1)])) == "Vector{Union{Box, Ring, Tube}}"
end
```

Stock Julia gives `true`, for each order in which the program writes the three types. In Giulia the test passed in 2 of 20 stores in one run of the probe, and in 5 of 20 in another one. With three
members, one order of six is the right one.

[language.md](../../documentation/package/compiler/language.md) promises `Nothing` first and the others in the order of their names. `make_union_type` of `Type.gl` sorts the members by their
texts, and these texts have the long numbers. The names of the language have no number, so `Union{Int,String}` is right. The same order shows in a value that `show` or `print` writes, in the name of a method
in an error text of a run, and in each answer of the server.

- **Decided (E):** the promise of `language.md` holds. The run and the server put the members in the order of the names when they make a text. A program that prints a union can then still differ from
  Julia, as the document says. `subtypes(T)` already works so: the run puts the types in the order of their names of now, and the record of the test has the names, so a test runs again after a rename.
- *Rejected:* the order of Julia. It is `Nothing` and the other types without fields, then the types whose values hold no pointer, and then the others. Each group has the order of the names. The
  comparisons with Julia then need no exception for unions: today `sort_unions` of [LanguageRun.jl](../../test/LanguageRun.jl) hides the order in the comparisons of the language, of the
  executables and of the instances. It needs more work, because a run must know the group of each type. Stock Julia writes `Union{Nothing, Empty, Small, Box, Tube}` for
  a struct without fields, one with an `Int`, and two with a field of the type `Any`.
- *The cost:* the names come into a text at one place, `write_names` of `ShownText.gl`, for the answers and for the runs. This place must sort the members of a union. Some texts in the tests with a union
  of two types of the program change.
- *The editor:* it writes the text of a type only into error messages and into a tooltip, and no code or test of it compares such a text. So nothing waits for the repair.

**4. The cause of a fact in a cycle of calls.** `giulia explain main visit --facts` names one step as the cause of a fact. The program is "the facts of a cycle of exact calls":

| Stores | The cause of `no_outside_effect` for `visit(Box)` |
|---|---|
| 18 of 20 | calls `visit_left(Box)` |
| 2 of 20 | calls `visit_right(Box)` |

`compute_cycle_facts` of `Cycle.gl` solves the methods of the cycle in the order of the long numbers, and keeps the first step that it finds. The decision about the cause in
[architecture-decisions.md](../../documentation/design/architecture-decisions.md) says "The methods of a cycle have the order of their names, so the same program gives the same cause". This is not right:
the names in the compiler are the long numbers.

- **Decided (F):** the text of a function is an order of the program, so the cause is the first call in the text that leads to the effect. After the values are known, one more walk finds this call for
  each method of the cycle. A way that comes back to the method before it reaches the effect does not count.
- *Rejected:* a list of all causes. A cause is a way through many methods, and all ways together are a tree without a limit.

**5. The cause of the depth of the calls.** `set_depths!` of `Bound.gl` keeps the first call with the largest depth. With two conditions, `calls maintains(List)` stands in 10 of 20 stores and
`calls maintains(Stack)` in the other 10. The conditions of two types have no order in the program.

- **Decided (F):** the cause is the first call in the text. Where the text gives no order, the server takes the first name in the alphabet when it shows the way, as in proposal 6 of section 2.

The same decision fits a third place, which the random programs found. A read of a field of a value with an open type puts the value of the field into a box when the types of the field differ.
`giulia explain main read_width --facts` names one of these types as the cause of `made_bytes`. Three structs with the field `width` of the types `Int`, `Float64` and `Bool` gave these counts:

| Stores | The cause of `made_bytes` for `read_width(Any)` |
|---|---|
| 9 of 20 | puts a value of the type `Bool` into a box |
| 9 of 20 | puts a value of the type `Int` into a box |
| 2 of 20 | puts a value of the type `Float64` into a box |

The text of the function gives no order here, so the cause is the one of the struct with the first name. The small program is "the facts of a read of a field that three structs have".

**6. The text of the method's union decides.** This is a second place of fault 89. The session "Giulia type parameters" found it. Here the random numbers decide nothing: each store gives the same answer, but `main` gives another value than stock Julia, without an error:

| The type of `x` in the method | The call | `T` in Giulia | `T` in stock Julia |
|---|---|---|---|
| `Union{Vector{T},Vector{Vector{T}}}` | `[[1]]` | `Vector{Int}` | `Vector{Int}` |
| `Union{Vector{Z},Vector{Vector{Z}}}` | `[[1]]` | `Int` | `Vector{Int}` |
| `Union{Vector{Vector{T}},Vector{T}}` | `[[1]]` | `Vector{Int}` | `Int` |
| `Union{Tuple{T,Any},Tuple{Any,T}}` | `(1, "a")` | `String` | `Int` |
| `Union{Tuple{Any,T},Tuple{T,Any}}` | `(1, "a")` | `String` | `String` |

`fit_member!` of `TypeMatch.gl` and `fit_member` of `TypeMatch.h` take the first member of the method's union that fits, and a union keeps its members in the order of their texts. So the name of the type parameter
decides. In stock Julia, the first member in the text of the method wins in these five calls. But this is no rule for all: `f(::Union{Type{T},Type{Vector{T}}}) where {T}` gives `Int` for `f(Vector{Int})`, which
is the second member. The branch `types-that-select` brings this form into Giulia.

- **Decided (C):** the same error, when two members that have a type parameter in their braces fit with different types. A type parameter that is a member itself comes last, as in Julia, so
  `f([1])` with `f(x::Union{T,Vector{S}}) where {T,S}` stays as it is.
- *Rejected:* the order in the text of the method. A union must then keep this order, although two unions with the same members are one type. For `Type{…}`, the answer is then still another one than in Julia.
- *The editor:* none of its 618 method heads with `where` has two such members in one union.
- *The order of the work:* the repair lands after `types-that-select`.

## 4. The steps

The number of steps is fixed. Each step ends with its tests green, the documents up to date, and one commit. A step that finds a fault of the design stops the plan and asks
the owner.

- [ ] **Step 1: the probe.** It changes nothing in the compiler or in a server. A program in `probe/` gives one text to 20 new stores with other values of `GIULIA_SEED`, and compares
  each answer with its names: the errors, the warnings, the types, what blocks a function, the uses and the callers, the results of the tests, and the texts of the runs that stop. The texts are
  the three examples of section 1, 500 random programs, and random programs in which methods with open types call each other without a written type.
  *Done when* the table of section 3.1 has each place that makes a difference, each with a small program that shows it, and the reason for the 4,409 and 4,428 errors of the
  converter is known. When a reason does not fit the rule of section 2, the step stops the plan.

  **Done:** the small programs in 20 stores each, two stores of the editor with the reason for the numbers of the converter, 80 of the 500 random programs (seeds 1 to 80), and 125 random programs with
  circles (seeds 1 to 125), in 3 stores each. The content of an answer differed in 33 of the 80 programs and in 17 of the 125. By their form, all these differences belong to places of section 3.1 or 3.4;
  nobody made a small program of each one. Two of the 80
  programs, those with the seeds 18 and 33, stopped a request in each store. This was a fault of its own (fault 91), and its repair goes to `main` with an entry of the session "Giulia team".

  **Missing:** the other 420 programs, `julia --project probe/same-answers.jl language 40 --seed 81 --stores 3 --by-program yes` and so on, about 7 minutes and 3 GB for each 40 programs; and the
  other 375 programs with circles, `circles 125 --seed 126`, one minute for each 125 programs. The step is then done.
- [ ] **Step 2: each place names all.** Section 3, with the decisions C to F for the places of section 3.4. *Needs* step 1. `open-types-proof` is on `main`. The part for
  decision C also needs `types-that-select` on `main`, because this branch changes the same code.

  - [x] **2.1** the group of the methods that call each other (section 3.2, [decision 360](../../documentation/design/architecture-decisions.md#360-a-circle-of-questions-gets-its-answers-when-it-is-complete)).
    The near test files pass, and the measures 3 and 4 hold (section 5).
  - [x] **2.2** the obstacles as a list, the messages with all names, and `blocked_by` as a list
    ([decision 375](../../documentation/design/architecture-decisions.md#375-a-message-names-each-thing-of-a-list-and-the-server-makes-the-order)). The near test files pass.
    - **What blocks a call with open values stands one time,** in the answer about the selection (`write_blocked_selection`), and each caller has only the slot of the selection. With the list in
      each caller, a new method of a function with 300 methods with an error cost 301.8 M instructions, against 172.0 M without the lists. It costs 130.4 M now.
    - **An edit that makes a circle gave the error to a part of it only (fault 601).** A question that compared its old record named one missing answer, and a circle did not know the functions that it
      had skipped. The comparison `circles` found 143 of 800 random programs with this fault, and it finds none of 4,000 now. On the join without this plan, 287 of 800 programs change their errors when the types get other
      names. The complete ProjecturEd has this case too: an error in `map_reference_forward(MtmContactsToWidgets, …)` hides the circle of `map_reference_forward(NavigatorToWidget, …)` in some stores.
    - **The cause of a fact names each method with an error (fault 658).** `giulia explain main weigh_all --facts` said "because weigh(Bee) has an error" in 7 of 12 new stores, and `weigh(Ant)` in the other
      5. It says "because weigh(Ant) and weigh(Bee) have an error" in all 12 now.
    - **The fault 546 never made a valid program a refused one.** Of 800 random programs, each with six other orders of its types, 370 have other errors on the join without this plan, and 260 another number of
      functions with an error, such as 1 and 3. None is refused in one order only, and in each order the same functions can run. So a person sees other errors, and never another program.
    - **The comparison `orders` changed in two directions.**
      - *It compares more:* the errors that a person reads for each function of a circle. It skipped each error with "calls itself" before, because fault 546 gave these errors to other functions in
        each branch. With this plan they are the same in each order, so a difference is a fault.
      - *It compares less:* which function of a circle keeps the list of its functions, also for the value of a constant, and the order of the methods in the kept answer about what blocks a call
        with an open value. Both follow the long numbers. The list stands one time in the store, because a circle can have thousands of functions, and `show` and the messages put the names into
        their order. So no person sees these two differences. The comparison still sees a method that is missing in such a list.
      - [OrderComparisonTest.jl](../../test/OrderComparisonTest.jl) keeps the planted faults: a function that names one function of its circle less, a function without its error of the circle, and a
        kept answer with one blocking method less. The comparison must report each one.
    - **The test of a fault in an answer (`ServerTest`) plants its fault in a check that the server keeps,** because the server makes the check of each blocked function again.
    - **The message "the selection of … for a value of the type …" stays in the compiler** (`check_tuple_selection!`), and no program is known that can give it. Each call opens its tuples before the
      selection, so this check finds only a call for which the compiler forgot it. Without the check, such a call would take a wrong method with no message. The test of its list of methods is gone,
      because its program is a valid program now.
  - [x] **2.3** the run process, which names each method that no other one beats (`ProgramRunTest`, `BuildTest` and `BuildFileTest`).
  - [ ] **2.4** decision C: an error when a type parameter can get two types.
  - [ ] **2.5** decision D: the type above all results.
  - [ ] **2.6** decision F: the cause of a fact.
  - [x] **2.7** decision E: the text of a union. The print of a run has this order since the repair of fault 157. The messages, the slots of an answer and the explanations have it since the repair
    of fault 552 (`NameWriter` in [ShownText.gl](../../compiler/ShownText.gl)), and the text of a stop in an executable has it by the same writer (`put_shown_names`). The part for the text of a stop
    has no test of its own yet.

  *Done when* the 20 stores of step 1 give equal answers for each text, each place of section 3.1 has a test that fails without its change, and the report of the converter has
  the same numbers with three seeds. The measures of section 5 are in this plan.
- [ ] **Step 3: the guard.** The comparison of step 1 becomes the random comparison `numbers`, and the rule becomes the invariant `GAR-NO-ORDER-FROM-NUMBERS`: no answer depends on the order of
  the long numbers.
  *Done when* the function `sort_selection_names` of [ServerUse.jl](../../test/ServerUse.jl), which hides such differences, is gone, all comparisons give no difference, and the comparison finds each of the
  places of section 3.1 when its change is taken back. `sort_unions` of [LanguageRun.jl](../../test/LanguageRun.jl) then hides only the order of Julia, or it is gone too (point 3 of section 3.4).

## 5. The measures

The limits are proposals.

| | Measure | Limit |
|---|---|---|
| 1 | the instructions of a first check of the source of the compiler, which has no error, against `main` | 1 % more |
| 2 | the instructions of an edit that no group can see, in a program of 10,000 functions | 1 % more |
| 3 | the check of a group of 1,000 methods that call each other, on one core | 1 s |
| 4 | the size of the kept answers of this group | 2 MB |
| 5 | differences in 1,000 programs of the comparison `numbers`, with 3 stores each | 0 |

If a limit does not hold, the report names the cause, and the owner decides.

**Measures 3 and 4 hold** (2026-12-31, commit `24ca894b2`, one core). `chain` is a circle of functions in which each one calls the next one. `open` is one function with a method for each of
many structs, and each method calls the function with a value of an unknown type, so each method can call each other one. *Before* is the state with a list in each error (`29ce98fa6`).

| Circle | Methods | Time of the check | Kept answers | Before: time | Before: kept answers |
|---|---:|---:|---:|---:|---:|
| `chain` | 1,000 | 0.02 s | 0.18 MB | 0.27 s | 8.0 MB |
| `chain` | 2,000 | 0.05 s | 0.36 MB | 1.55 s | 34 MB |
| `chain` | 6,000 | 0.14 s | 1.1 MB | stopped at 4 GB of memory | |
| `open` | 1,000 | 0.27 s | 0.24 MB | not measured | |
| `open` | 2,000 | 0.94 s | 0.50 MB | not measured | |

The kept answers grow with the number of the methods. The time of `open` grows with its square, because each of the calls has each method as an obstacle: 2,000 methods took 2.7 GB of memory at most.
A circle of this kind in the converted editor has at most 5,851 names by the names of the functions, and its real size is not known: count the circles there before the land.

## 6. What changes in other plans and documents

- **[Plan B](a-call-selects-its-method-when-the-program-runs.md):** the open fault of its part 6.2 belongs to this plan. The branch `open-types-proof` lands without a correction of it.
- **[The test results](the-test-results-go-with-a-version.md):** a store takes a result that another store made. This plan makes sure that the text of such a result is the one that the store would
  make itself.
- **The port of the editor,** a plan of another repository: its converter sets a fixed seed today, so that two reports have the same numbers. After step 2 it needs none.
- **[command-reference.md](../../documentation/guide/command-reference.md)** gets the list in `blocked_by`, and [questions.md](../../documentation/package/compiler/questions.md) the group. A new decision
  has the rule of section 2.
- **[architecture-decisions.md](../../documentation/design/architecture-decisions.md):** the decision about the cause of a fact says that the methods of a cycle have the order of their names, and that the
  same program so gives the same cause. This is not right today (point 4 of section 3.4).

## 7. Not in this plan

- **The compiler finds the type of a method that calls itself,** as Julia does. This changes a rule of the language, and not only which methods get an error.
- **Two programs that stopped a request** and left a store that refused each later edit. The converter found them. They had another cause, and `main` has the repair.

## 8. Risks

- **The first check of the editor can show more errors than today,** because each method of a group gets one. The groups of the editor can have hundreds of methods. One written type
  can correct many of them at once.
- **The search for the group changes the loop that finds each answer.** A fault there can give a wrong answer or a search without an end. The comparisons `questions` and `store` check each
  answer against a new store.
- **A place that nobody knows.** The comparison finds only what its programs reach, so each new feature of the language must come into its random programs.
