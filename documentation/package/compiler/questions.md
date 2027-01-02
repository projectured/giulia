# The questions of the compiler

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [concepts.md](../../design/concepts.md), [architecture-decisions.md](../../design/architecture-decisions.md)

This document says how the compiler answers a question about a program, what the record of an answer holds, and what the compiler computes
again after an edit. It is the mechanism behind the rule that [a kept result equals a new one](../../rule/architecture-invariants.md#gar-kept-equals-new).

## A question, an answer and a record

The compiler is a set of questions about one program ([Question.gl](../../../compiler/Question.gl)). A **question** has a kind and a name, such as
`ASK_FUNCTION` of the slot `wrap(Int)`. Its **answer** is a text. A table gives each different text a number, so two answers are equal exactly
when their numbers are equal ([decision 26](../../design/architecture-decisions.md#26-an-answer-is-a-text-and-equal-answers-have-one-number)).

A question gets each fact through one function, `ask`, which writes down what it read. The questions that an answer read, each with its answer,
are the **record** of the answer. A known answer holds in a program when each question of its record has the same answer there
([decision 5](../../design/architecture-decisions.md#5-the-compiler-records-what-it-reads)). The language has no global state, so a function of the
compiler has no other way to read a fact.

Each function of the compiler writes a mark when it starts, as each function of a program does. So a record also holds the versions of the
functions of the compiler that made the answer (`ASK_COMPILER_PARTS`), and an edit of one function of the compiler computes again only the answers
that used it ([decision 28](../../design/architecture-decisions.md#28-a-record-holds-the-compiler-functions-that-made-the-answer-and-no-others)).

The comparison of a record looks at these versions first, and then at the other questions of the record in their order (`compare_reads!`). The
same functions with the same answers ask the same questions, so the comparison asks nothing that a new computation does not ask. A record of
another compiler can name a question that this compiler does not ask. Such a question can wait for the question of the record, and the questions
then see a circle that the program does not have.

The record that a question has now comes from the check of the program, and a check names its compiler. When this compiler made the check, the comparison does not look at the versions
(`is_from_this_compiler`), because each record in such a check is of this compiler. The comparison of any other record looks at them.

## The kinds of questions

The graph shows the main reads. The table says what each answer is.

```
ASK_SOURCE ──> ASK_TREE ──> ASK_LAYOUT ──┐
                   │                     ├──> ASK_BODY <──> ASK_RESULT_TYPE
                   ├─────────────────────┘      │   │
                   v                            │   v
ASK_METHODS ──> ASK_SELECTION ──────────────────┘  ASK_FUNCTION ──┐
ASK_SETTING ──────────────────────────────────────────────────────┴──> ASK_COPY ──> ASK_CODE
ASK_LIBRARY ───────────────────────────────────────────────────────────────────────────┘

ASK_BODY ──> ASK_CLOSURE ──> ASK_BODY of the code of the closure
ASK_BODY ──> ASK_CALLS ───┐
ASK_GROUP_METHODS ────────┴──> ASK_GROUP_CALLS ──┐
ASK_METHOD_GROUPS ───────────────────────────────┴──> ASK_CYCLES ──> ASK_CYCLE ──┐
ASK_TREE, ASK_LAYOUT, ASK_SELECTION ──> ASK_LOCAL_FACTS ─────────────────────────┴──> ASK_SUMMARY <──> ASK_CYCLE_FACTS
                                                                                           │
                                                                                           ├──> ASK_READS_ONLY, ASK_NO_OUTSIDE_EFFECT, ASK_ENDS, ASK_SAME_RESULT
                                                                                           ├──> ASK_THROWS_NOTHING, ASK_MAKES_NOTHING, ASK_KEEPS_NOTHING, ASK_FRESH_RESULT
                                                                                           v
                                                                       ASK_FUNCTION of a method with a condition
```

The answer about a method has two layers ([decision 117](../../design/architecture-decisions.md#117-the-answer-about-a-method-has-two-layers-the-check-of-its-body-and-the-rules-that-need-facts)).
`ASK_BODY` is the check of the body, and it reads no fact about a method. The result type, the local facts and the summary of a method read this
layer. `ASK_FUNCTION` adds the errors of the rules that need facts, and each reader of the errors or of the code of a method asks it.

| Kind | Answer |
| --- | --- |
| `ASK_SOURCE`, `ASK_METHODS` | the text in a slot; the slots with a name. Both are inputs. |
| `ASK_NAME` | the name of a thing. It is an input. Four answers read it: the use of a field that has no number yet, `ASK_FIELD`, the code of a function of C, because a declaration about it is a name, and `ASK_NAME_ROLE`. |
| `ASK_CONSTANTS` | the constants with a name. It is an input, and only the code of a function of C reads it. |
| `ASK_NAME_ROLE` | what a name says to each other answer: if the program has the thing, if it is the name of a test, if it is `map`, and if it is the name of a type for which Julia has more constructors, such as `Set`. Most new names change nothing here. |
| `ASK_TYPE_NAMES` | the constants that are names for types, such as `Cell` of `const Cell = Box{Any}`. It is an input. The tree of each definition has the type in the place of the name, so no other answer reads the name. |
| `ASK_SCOPED_VALUES` | the scoped values of the program. It is an input. Only a new task and a summary that rests on a `declares` read it, because such a method can reach each of them ([decision 159](../../design/architecture-decisions.md#159-a-scoped-value-has-its-first-value-in-a-method-and-the-run-takes-back-what-a-with-set)). |
| `ASK_ARENA_USES` | the methods that call `run_in_arena`. It is an input. The code of each method that writes a reference asks only if there is one, so a second use of the word gives no method other code ([machine-code.md](machine-code.md#open-arenas)). |
| `ASK_SIGNATURE` | the types of the arguments of a method and its type parameters with their limits, or an empty text for a method without type parameters. A selection reads it for each method that can take the call, so an edit of the body of a method checks no caller again. For a type, it is the definition without the fields: the kind, the supertype, the type parameters, and the bits of a `primitive type`. An answer that needs only these, such as a selection or the test of a subtype, reads no tree of the type, so a new field of a struct does not start it again. Most names that such an answer asks about are functions. For each name that is no type, the answer reads the tree (`ask_type_text`), which is empty for a function, and neither a function nor a constant gets an answer of this kind. Only an answer whose first read this is reads the definition without the fields for each name, because the store finds a record by its first read. |
| `ASK_SETTING`, `ASK_LIBRARY` | a setting of the compiler; the version of a library of C. Both are inputs. |
| `ASK_TREE` | the definition in a slot, without comments and places. The compiler makes the tree of a default constructor `new Row(String, Int)` from the fields of its struct, and the tree of a method of default values `default f(Int)` and of a slot with keywords `draw(String; size::Int)` from the definition of its method. The tree of a method of the language, such as `language !=(Color, Color)`, comes from its text in [LanguageMethod.gl](../../../compiler/LanguageMethod.gl). The tree of the body of a method with keywords is the definition. |
| `ASK_LAYOUT` | the fields of a struct, its type in LLVM, which fields stand last in memory because their size depends on a type parameter, how many of the first fields always have a value, and whether the program has a `maintains` for it, or its errors. Each function that uses the struct reads this answer, so a new condition starts these functions again, and an edit of the condition starts only the condition and the functions that assign a field or change an array of the struct. When a field names a closure, the answer has no type in LLVM, and `ask_layout` makes it from `ASK_CLOSURE`: the method around the closure can make a value of the struct before the variables of the closure are known. |
| `ASK_FIELD_STRUCTS` | the structs that have a field with a name. It is an input. The binder gives it only for the names of the open uses of fields, so a program without such a use has none. The question about a field of a type with one struct, such as `size(Box)` for `Box{T}`, looks into this struct and does not read the list, because each value of the type has this struct. Such a question can also come from a run, for a name that no use has. |
| `ASK_SHARED_FIELDS` | the fields of a struct that another struct of the program has too, each with the other struct. It is an input, and it is empty in each program that an edit or a merge makes. The layout of a struct reads it, and such a field is an error in both structs ([decision 200](../../design/architecture-decisions.md#200-a-field-belongs-to-one-struct)). |
| `ASK_SUBTYPES` | the types whose definition names a type as the one above it, one in each line. For `Any`, it has only the abstract types, because no program can ask for the other ones. It is an input. The list `below Item` reads it ([A question about a type](machine-code.md#a-question-about-a-type)), so a new struct below `Item` changes this list and no caller. The search for the own methods of a property reads it too, because it can be quick only for a type with no other type below it. |
| `ASK_PROPERTY_METHODS` | the own methods of `getproperty`, `setproperty!`, `hasproperty` and `propertynames` whose first type has a name, one in each line: under `Box` stands `getproperty(Box{Int}, Symbol)`. Under `Any` stands each method that its name alone does not find, as that for `Union{Circle,Square}`. It is an input. The layout of `Circle` reads the lists for `Circle`, for the types above it and for `Any`, and one answer of `ASK_TAKES_PROPERTY` for all names for types, so a new method for `Square` starts no other layout again ([decision 260](../../design/architecture-decisions.md#260-an-own-method-for-properties-stands-under-the-name-of-its-first-type)). |
| `ASK_FIELD` | what the use of a field by its name finds in a value of a type, such as `size(Item)`: the type of the result. For a struct also the field and its place, and then the answer says what a run finds. For a closure it has the mark and the place of the variable, because two variables that take the names of each other change no code. For the number of a field it is the name of now of the field. For a type alone, such as `(Item)`, it is the list of the names of its fields: the key that a test holds when it asked for all names. The question about an open type asks the question about each struct that a value of the type can be, so a new struct with a field of the same type gives the same answer, and the compiler checks no method again. For an open type, the structs follow whose `maintains` reads the field, so a new condition starts the uses of its fields again. The last part says whether one of the fields can be without a value, for the facts of the method. |
| `ASK_LINE_CALLS` | the calls that the lines `precompile` name for a method with type parameters, such as `peek(Cell{Int})`. A line with an error is not there. The code of a call that selects the method when the program runs asks it, so a new line for `peek` changes only the calls that can select this method. |
| `ASK_BODY` | the result type, the called slots, the slots that its closures call, and the parts of the code of a function, or the errors of the check of its body; and its warnings, which block nothing: a call that can stop the run for two methods without a winner ([decision 112](../../design/architecture-decisions.md#112-a-call-that-can-stop-the-run-for-two-methods-without-a-winner-gets-a-warning)). The definition of a method with keywords, such as `draw(String)`, asks the answer of its body `draw(String; color::Int, size::Int)`, whose check finds the errors of the definition, so it is checked once. When the body is valid, the answer of the definition has the code of the small code for a call without keywords, and the warnings of the body. For a selection such as `select area(Shape)` that has no result type because methods with an error hide it, the answer has these methods (`write_blocked_selection`). The answer of a caller then has only the slot of the selection, so a function with 300 methods and an error in each one adds no list to each caller. For each other selection the answer is empty. |
| `ASK_PROPERTY_BODY` | for the code of an own `getproperty` or `setproperty!` for one name, whose method has the written result type `Any`: the answer of `ASK_BODY` without this type, so that `document.title` has the type of its own result. It is empty when it waits for itself, as for a `depth` with `return next.depth + 1`. Then the written `Any` counts. It is also empty for each other slot. |
| `ASK_TAKES_PROPERTY` | whether an own method can take a value of a type, for a slot such as `getproperty(Item)`: `1`, or an empty text for no. The other names are `setproperty!`, `hasproperty` and `propertynames`. The answer about a union is that of its members. For the function itself, such as `getproperty`, the answer has its own methods that stand under a name for a type, one in each line, or `1` when a type has such a name as the type above it. Only this question compares the type with the own methods, so a new `getproperty` for `Label` checks `item.size` again only when the answer for the type of `item` changes ([decision 253](../../design/architecture-decisions.md#253-each-type-asks-one-time-whether-an-own-method-for-properties-can-take-it)). |
| `ASK_FUNCTION` | the answer of `ASK_BODY`, or, when a rule that needs facts finds an error, an answer with the errors of the body and of the rule, and without code. A method with a condition has such a rule: a condition keeps the set `condition` ([decision 186](../../design/architecture-decisions.md#186-a-condition-and-a-test-keep-a-set-of-the-language)). The rule solves the facts of the expression as those of a method whose arguments are the variables that it reads, and it accepts a promise. A test keeps the set `test` unless it declares `outside_effect`, and its rule reads the question about this one fact. A method with a `declares` has the rule of a declaration ([decision 122](../../design/architecture-decisions.md#122-a-method-declares-that-it-has-no-effect-outside-of-the-program-and-a-test-declares-it-without-a-statement)): a declared `!outside_effect` against an effect that the compiler finds is an error, and a `declares` that the compiler does not need adds a warning to the answer of the body. A method that declares `!writes` or `writes` has the same rule for what it changes ([decision 123](../../design/architecture-decisions.md#123-a-method-declares-what-it-changes-and-the-declaration-counts-where-the-compiler-can-not-say)): a step that changes what the declaration does not have is an error. A method that declares `ends` has the rule of its measure: the measure keeps the set `condition` too, and it calls no method of the cycle of calls of its method. A measure of a method in no cycle of calls adds a warning, and so does a measure in a cycle of calls that has a cycle without a measure. The measure of a `while` keeps this set too. So the answer about a method without an argument reads `ASK_NAME_ROLE`, and the answer about a test reads its `ASK_NO_OUTSIDE_EFFECT`. The definition of a method with keywords has the answer of the slot of its body when a rule finds an error there. A method with a `keeps` has the rule of its set, after the other rules: it asks the question of each fact of the set, and reads the summary only for the text of an error ([decision 154](../../design/architecture-decisions.md#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)). |
| `ASK_RESULT_TYPE` | only the type that a function gives, from the written type or from `ASK_BODY`. The condition of a struct always gives a `Bool`, so its answer needs no check of its body, which can call a method that makes a value of the struct. A method with an argument whose type has no layout gives no type, also when it has a written result type, so the method blocks each call of it. Such a type is one that the compiler does not have yet, as `::Val{:dark}`, or one whose braces do not fit, as `::Row{T}` for a struct `Row` without type parameters. A function that can break the condition reads this answer, as each caller does, so the condition finds it. The answer is `-` for a slot without a function, and empty when an error hides the type. An answer that starts with `error: ` is the error of each call of the slot, such as `error: draw(String) has no keyword weight`, and the caller gives it at its call. A slot `select f(T; k::K)` has such an answer when the call always throws for each method that can fit, and it gives all their errors. For a slot with keywords whose values have other types that always fit, the answer is `-`, and the caller asks `ASK_SELECTION`. |
| `ASK_CLOSURE` | for the type of one closure, such as `Closure {1, f(Int)}`, the slot of its code with the types of its arguments and its keywords, how many values a call must give, the keywords without a default value, [the names of its fields in Julia](../runtime/runtime.md#the-fields-that-a-run-finds), and its layout: the variables that it uses, with their types. It comes from `ASK_BODY` of the method, whose check also checks the body of each closure in place. The answer is empty for a closure in code that never runs. An edit of one closure of a method gives the other ones the same answers, so their code stays ([decision 20](../../design/architecture-decisions.md#20-a-closure-is-named-by-its-place)). The check of the method can not wait for this answer. So for a struct that holds the closure, it asks `ask_fields`, which has the fields without their type in LLVM. |
| `ASK_SELECTION` | the methods that fit the slot of a call best, such as `width(Label)`: one method that wins, none when no method fits, or two and more without a winner. A call asks it only when no method has its exact types, so a new method changes only the calls where it wins ([decision 101](../../design/architecture-decisions.md#101-a-call-with-exact-types-gets-its-method-from-the-compiler)). A `hasmethod` asks it when the compiler knows each type, and the search for a warning asks it for the meets of a call with two methods. For a slot with keywords, the values before the `;` select the method, among the methods with a keyword when one of them fits, and the answer is the slot of this method with the declared type of each keyword whose value always fits it. For the slot of a call with open values, `select width(Shape)`, the answer is the first list of types without a winner, or empty. For a slot with the type `DataType`, such as `width(DataType)`, one more line, `select width(DataType)`, says that a method with a `Type{Label}` can take the value, so the call selects its method when the program runs. So a new method runs the check of a caller again only when it changes this list or the result type of the call. Its answer is also the key of a name `selected width(Label)` in the record of a test ([decision 107](../../design/architecture-decisions.md#107-the-record-of-a-test-names-each-method-that-a-call-with-values-of-open-types-selected)). |
| `ASK_POSSIBLE_SLOTS` | the slots that a call with values of open types can call, such as `measure(Any)`, one in each line: each method that can fit it and its general code, the codes of the own methods for the name of a property, the tree of the language for a comparison or a `hash`, and what these call. The call of a property with a name, `getproperty(Item, Symbol) where {.size}`, reads the answer for the call without the name. Only the server asks it, when it looks for the functions that can not run. So the store does not keep the answer, and an edit does not compute it again before the next search ([decision 254](../../design/architecture-decisions.md#254-the-memory-of-a-program-keeps-the-functions-that-can-not-run)). |
| `ASK_POSSIBLE_METHODS` | the methods that can fit a call with values of open types, such as `measure(Any)`, one in each line. For a call with keywords, each line is the slot of the method for these keywords, and the answer reads that for the call without them. The body of each function with such a call reads this answer and not the list of all methods. So an edit of a method of `measure` makes only the lists for calls of `measure` again, and it checks the body of a caller only when the list of its call changed ([decision 284](../../design/architecture-decisions.md#284-the-methods-that-can-fit-a-call-are-an-answer-of-the-store)). The search for the callers of a function goes through these answers (`list_name_questions!`). |
| `ASK_LOCAL_FACTS` | the steps of the body of a method over its values, without the methods that it calls: what a value can be and hold, the changes, the calls, the result, and each function of the language with an effect: a C function without the pure declaration, which is an effect outside of the program, and `GC.gc`, `fix_address!`, `free_address!` and `objectid` of a value that can change, which change the memory of the run. `unsafe_store!` is an effect of both kinds. A read that can give another value each time is a step too, such as `unsafe_load` and `unsafe_string`, which read the memory of C, and a read of the value of a `WeakRef`. So is each loop: a `for` over an array, with the array and the last step of its body, and a `while`, with whether it has a measure. A `for` over a range is no step, because it has a last pass. Each call of a method in a condition and in a measure is a step after those of the body (`STEP_SIDE_CALL`): it changes nothing, and the fact that the method ends reads it, because the run of the method makes this call too. The call of the condition of a struct after a step that can break it is such a step too (`STEP_CONDITION`), with the exception of a broken condition. For a call that gets an array of the struct, it names this call and the array, and it counts only when the called method can change the array (`runs_step`). Each type of an exception that the body can throw is a step, at the first place that throws it, and so are a `try` with a `catch`, with the last step of its body, and a `rethrow()`. The exceptions of the conditions and of the measure are a list of their own. The answer also has what the method declares about each fact: nothing, a yes or a no, and for `writes` the objects of the arguments and the fields that it names. A `declares` of the method is in its tree, and a test declares `!outside_effect` without a statement, so an edit of a declaration and a new name that makes a test compute this answer again. A change is an assignment to a field, whose step holds the struct and the field as `Counter.total`, or a write of an array: an assignment to an element, `push!`, `pop!`, `popfirst!`, and a C function without the pure declaration, which can change each array that it gets. The steps of the fact `exact_types` are a call that selects its method, a call of a value whose code the run finds, a value that gets a box, a `===`, an `objectid`, a `hasmethod` or a test of a type that asks the run about a type, and a part of a tuple that the run finds. A method has at most one of them, the first one, because one makes the fact a no. The answer also has the facts that the `keeps` of the method names. |
| `ASK_METHOD_GROUPS`, `ASK_GROUP_METHODS` | the methods of the program, in 256 groups (`METHOD_GROUP_COUNT`): the groups that have a method, and the slots of the methods of one group. Both are inputs. The value of a [computed constant](language.md#constants) is such a method, with the slot `value WHITE()`. The name of the first one is the fixed name `module`, and the name of a group is its number. The hash of the text of a slot gives the group of a method, so an edit of another method does not move it. `update_program!` gives each group with a method that came or went one new text. A server that checks a stored program again with another compiler gives the groups from the things of the program. |
| `ASK_CALLS` | the methods that a function calls, from its `ASK_BODY`: the called slots that have a body of their own. A slot whose code the compiler makes from the slot itself, such as that of a C function or of a type, is no call. A slot `select area(Shape)` is a call when the set of `area` has `ends`: then it calls each method that the run can select, so a cycle of calls can go through it. |
| `ASK_GROUP_CALLS` | the calls of each method of a group, from `ASK_CALLS` of these methods. An edit that changes the calls of a method gives only its group another answer. |
| `ASK_CYCLES` | the cycles of calls of the program: each set of methods that reach each other through calls, and each method that calls itself. Its name is the fixed name `module`. It reads the calls of each group of `ASK_METHOD_GROUPS`, and the calls of each slot without a definition that a method reaches, such as a method of default values. A method in no cycle is not in the answer, so the answer changes only when a cycle comes, goes, grows or gets smaller. |
| `ASK_CYCLE` | the methods of the cycle of calls of one method, or an empty text. The answer of a method stays when a cycle of other methods changes. |
| `ASK_CYCLE_FACTS` | the summary of each method of one cycle of calls, and its name is the first method of the cycle. With the name of another method, the answer is an empty text, so an edit that joins many cycles solves the new one only one time. It solves the local facts of the methods of the cycle together, with the summary of each method that they call outside of the cycle: first the objects of all methods, then the values of the facts with their reasons, and then the promises, each until no summary changes. No part of the answer depends on the names of the methods ([decision 261](../../design/architecture-decisions.md#261-the-facts-of-a-cycle-of-calls-do-not-depend-on-the-names-of-its-methods)). At the start, a method of the cycle is not known to end, so each method of a cycle stays so through its call of another one. When the methods that declare a measure cut each cycle of calls among the methods (`find_method_without_measure`), each method starts as one that ends, and a yes at the end is a "yes by the declaration", with the first call of a method of the cycle as its cause. |
| `ASK_SUMMARY` | which objects of its arguments and of the scoped values a method can change, which of them a write of an array can change, the fields that it can change in an object of an argument, which objects its result can be, which ones a new result can hold, whether a new result is fresh, the scoped values that the method can reach, and its facts. A field is a pair of a struct and a field, as `Counter.total`. It comes from an assignment to a field of an object that can be an object of an argument, and from each call that changes an object of an argument. A field of an object that the method made is none of the summary. A fact is yes, no or unknown, and a no and an unknown name the first step of the method itself that made the fact so: a write, an effect, or a call ([decision 120](../../design/architecture-decisions.md#120-a-fact-of-a-method-is-yes-no-or-unknown-and-its-summary-names-the-step-of-the-method-that-is-the-cause)). A method in no cycle of calls solves its local facts one time, with the summary of each method that it calls. A method in a cycle has its part of `ASK_CYCLE_FACTS`. So a summary reads only summaries of methods that can not reach its own method ([decision 118](../../design/architecture-decisions.md#118-the-cycles-of-calls-are-data-and-a-summary-reads-the-summaries-of-the-methods-that-its-method-calls)). The summary of a method that declares `!writes` or `writes` has the declared changes where the compiler can not say: where the objects are unknown, and where the compiler finds more changes than the declared ones. Its objects are then known, so the objects of its callers are known too ([decision 123](../../design/architecture-decisions.md#123-a-method-declares-what-it-changes-and-the-declaration-counts-where-the-compiler-can-not-say)). For each fact, the summary also has the first step whose part of the value rests on a promise: a call of a method with a value by its declaration or with such a mark of its own. It also has the facts that the method keeps. A caller reads such a fact as a yes without a promise, also when the method breaks it (`make_called_summary`). A call inside a cycle of calls does not read `ends` so. |
| `ASK_READS_ONLY` | the fact that a method changes no object of its arguments and not the memory of the run: yes, no or unknown, the objects that it can change, whether it can change the memory of the run, which of the objects a write of an array can change, and the fields that it can change. It is unknown when the objects are not known. Where the changes come from a `declares` of the method, the value is "yes by the declaration" or "no by the declaration". It comes from `ASK_SUMMARY` and has no cause, so it stays when only a step moves or when only the other fact changes. |
| `ASK_NO_OUTSIDE_EFFECT` | the fact that a method has no effect outside of the program, which is that it reaches no C function without the pure declaration and no `unsafe_store!`: yes, no or unknown, from `ASK_SUMMARY`, without the cause. A call that shows an effect makes it a no, also when another call is unknown. Where the compiler gives unknown and the method declares the fact, the value is "yes by the declaration" or "no by the declaration", and a caller reads it as a yes or a no. |
| `ASK_ENDS` | the fact that a run of a method ends: yes, "yes by the declaration" for a method with a `while` with a measure and for a method of a cycle of calls that the measures and the depths cut, or unknown, from `ASK_SUMMARY`, without the cause. The compiler never gives a no. A fault ends the run, so a step that can stop the run is no cause. It is unknown for a method with a `while` without a measure, with a `for` over an array whose body can change the array with a write of an array, with a C function without the pure declaration, which can wait for the outside, with a call of a method that is not known to end, also in a condition or in a measure, and for a method in a cycle of calls that they do not cut. The body of a `for` is the steps after the step of the loop to its last step, with the summary of each method that they call. The compiler can not tell two arrays apart when one step of the method made both, as in two passes of a loop, because all values of one step are one object. It can not tell them apart when both come from outside of the method, because a caller can give one array for two arguments (`can_change_array`). |
| `ASK_SAME_RESULT` | the fact that a method gives the same result each time: its result and what it changes in its arguments depend only on the values of the arguments. It is yes, no or unknown, from `ASK_SUMMARY`, without the cause. A C function without the pure declaration, the functions for the memory of C, `objectid` of a value that can change, and a read of the value of a `WeakRef` make it a no, and so does a call of a method with a no. A use such as `item.value` of a value that only can be a `WeakRef` makes it unknown. Where the compiler gives unknown, `same_result` gives "yes by the declaration", and `outside_effect` gives "no by the declaration". A yes of this fact is a yes of `ASK_NO_OUTSIDE_EFFECT`, and a no of that one is a no here ([decision 140](../../design/architecture-decisions.md#140-a-method-declares-that-it-gives-the-same-result-each-time-and-the-run-ends-at-the-first-step-that-can-give-another-one)). |
| `ASK_THROWS_NOTHING` | the fact that no exception leaves a method: yes, or unknown with the types of the exceptions that can leave it, from `ASK_SUMMARY`, without the cause. The compiler never gives a no, because it can not say that the run comes to a step that throws. `Any` in the list says that nothing is known. A `try` with a `catch` takes each exception of its body, and `rethrow()` throws them again. The exceptions of the `requires` and of the measure of a method are no part of its fact, and they are a part of the facts of its callers. Where the compiler finds a type that `!throws` or `throws` does not have, the value is "yes by the declaration" or "no by the declaration", with the declared types, and a caller reads these ([decision 152](../../design/architecture-decisions.md#152-a-method-declares-which-exceptions-can-leave-it-and-the-run-ends-where-another-one-is-thrown)). |
| `ASK_EXACT_TYPES` | the fact that no step of a method and of what it calls has a cost that depends on a type that only the run knows: yes or no, from `ASK_SUMMARY`, without the cause. It is unknown only for a method about which nothing is known. No method can declare it, and a `keeps` can name it. An exception is in a box each time, so a throw is no such step. The answer of each question about one fact also says whether the value rests on a promise. |
| `ASK_MAKES_NOTHING` | the fact that a call of a method that comes back makes no value in the memory of the program: yes, no or unknown, from `ASK_SUMMARY`, without the cause. The local facts have at most one step for it, `STEP_MAKE` or `STEP_MAKE_BOX`, because the fact is about the whole method. Where the compiler gives unknown and the method declares `!makes`, the value is "yes by the declaration", and the yes of a caller of such a method rests on a promise. So only a yes without a promise is one that the compiler found. A method that declares `makes` has "no by the declaration" there. |
| `ASK_KEEPS_NOTHING` | the fact that nothing new holds an object of an argument after a call of a method that comes back: yes, no or unknown, the objects that the result can be or hold, and for each keeper the objects that it can hold. A keeper is an object of an argument, or C. `KEPT_NEW_VALUES` among the objects says that the keeper holds new values of the call ([decision 160](../../design/architecture-decisions.md#160-a-summary-says-whether-a-call-makes-a-value-and-what-keeps-an-object-of-an-argument)). |
| `ASK_FRESH_RESULT` | the fact that each object that the result of a method gives is new, and that nothing else refers to it: yes, no or unknown, from `ASK_SUMMARY`, without the cause. No declaration gives it ([decision 170](../../design/architecture-decisions.md#170-a-summary-says-whether-the-result-of-a-call-is-new-and-whether-only-the-caller-has-it)). |
| `ASK_CHANGED_READS` | for a function that gives an array of a struct with a `maintains` only to methods, a flag for each read of such an array: 1 when one of these methods can change the array. The first flag says whether one of them is 1. It comes from the local facts and the summaries of the called methods. Only `ASK_CODE` at the safety level 2 asks it, because the answer about the body reads no facts. For each other function the answer is empty ([decision 175](../../design/architecture-decisions.md#175-a-run-at-level-2-checks-the-condition-of-a-struct-where-a-method-ends-or-calls)). |
| `ASK_COPY` | for a small function the answer of `ASK_FUNCTION`, and for each other function an empty text |
| `ASK_CODE` | the slots whose numbers the code needs, and the whole text for LLVM of a function, with the copies of the small functions that it calls. For the definition of a method with keywords, the small code for a call without keywords. For the slot of a C function, the text of the block that gives its address. For a slot of the memory of C, such as `unsafe_store!`, the code that ends the run while a declaration is active. For the slot of a type, the description of the type. For the four slots behind a call with values of open types and the block `has f(T)` of a `hasmethod`, their code or their block ([decision 106](../../design/architecture-decisions.md#106-a-call-with-values-of-open-types-selects-its-method-when-the-program-runs)). |
| `ASK_DIRECT_CODE` | the code of a slot `select f(T)` for a run that records no selection, such as that of an executable: it calls the methods itself. Each other slot has only the code of `ASK_CODE` ([decision 161](../../design/architecture-decisions.md#161-an-executable-calls-the-methods-of-a-value-of-an-open-type-without-the-run-process)). |
| `ASK_TRACED_CODE` | the text of a function for the report of a fault, which tells each call and each write |
| `ASK_CALL_NODES` | the number of the expression of each call in the text of `ASK_CODE` of a function, one in each line. Nobody asks it before somebody reads a list of calls ([The table of the calls](machine-code.md#the-table-of-the-calls)). It is empty for a function whose tree the compiler makes: a method of default values, and the small code of a method with keywords. |
| `ASK_CALLER` | the text for LLVM of the code that calls a function of a signature from outside |
| `ASK_REQUEST` | the answer about the code of a request of an instance: the variables that it gets and gives back, its value with the slot of its type, whose description the print reads, the offsets in its blocks, and its text for LLVM, or its errors |
| `ASK_COMPILER_PART`, `ASK_COMPILER_PARTS` | the version of one function of the compiler, which is an input; the versions of a set of them. An answer that [a program made](../parser/program-edit.md) names the whole compiler as its one part. |

The slot of a method has the name of its function and the types of its arguments, such as `wrap(Int)`. A method with type parameters has one
slot for its definition, such as `wrap(#1, #1)`, and one for each of its exact codes, such as `wrap(#1, #1) where {Int}`. The compiler makes the tree of an exact code from the definition. `ASK_BODY` of
the definition is a check of its own, with an unknown type in the place of each type parameter, and gives no code. The methods of a type in braces, such as `Box{#1}(Any)`, are in the list of the name `Box{}`. A C function has a slot such as
`ccall((:strlen, LIBC))`, a type has a slot such as `type Vector{Int}`, and the code of a closure has a slot such as `Closure {1, wrap(Int)}(Any)`
([The machine code](machine-code.md)).

## How the compiler finds an answer

`try_answer!` tries four ways, in this order:

1. **An input** has the value that the program gave it. An input that nobody gave comes from `find_input`: the version of a library, or a setting.
2. **A marked question** compares its own record with the answers of now. When they fit, the old answer holds.
3. **The records of other programs** are tried from the newest one. The first one that fits gives its answer. With a store, the compiler loads
   the 8 newest records that start with the first read of the question and the answer of that read (`LARGEST_RECORD_COUNT` in
   [StoredQuestion.gl](../../../server/StoredQuestion.gl)). It takes this first read from any record of the question, so a question must read the same question
   first in each program.
4. **A computation** makes a new answer with a new record (`compute_record!`).

The type of a function can depend on the next function, and so on. So the questions from `ASK_RESULT_TYPE` to `ASK_CODE`, `ASK_LOCAL_FACTS`,
`ASK_SUMMARY`, `ASK_BODY`, `ASK_PROPERTY_BODY`, `ASK_CLOSURE`, `ASK_GROUP_CALLS` and those from `ASK_CALLS` to `ASK_NO_OUTSIDE_EFFECT` and from `ASK_ENDS` to `ASK_FRESH_RESULT` do not call each other. When such an answer is missing, the computation stops. A loop, `search_answer!`, computes the missing answer and then starts the computation
again ([decision 27](../../design/architecture-decisions.md#27-a-question-that-waits-stops-and-a-loop-continues)).

When the missing question waits already, the two are in one circle, with each question on the way between them. The circle gets its answers only when
it is complete ([decision 360](../../design/architecture-decisions.md#360-a-circle-of-questions-gets-its-answers-when-it-is-complete)):

1. The loop goes on with each other answer that a question of the circle needs. Such an answer can wait for the circle too, and then its question is in the circle.
2. `OpenQuestion.first` says how far back in the list of the open questions a question waits. This is the search of Tarjan for the sets of points that reach each other, as `find_call_sets` has it.
3. When a question waits for no question before it, and no question behind it can come further, all questions from its place on are the circle. `answer_circle!` gives each one its answer.

So a circle has each question that waits for itself through the others, and the question that is the first one does not change it. Each answer from outside of the circle is there before.
Each function of the circle gets the error, and the error names all others in the order of their names. Only the answer of the first function has the list of them (`FunctionAnswer.circle`),
and each error names this function in a mark. The reader of an error puts the list in the place of the mark (`write_circle_lists`, `show_circle_lists!`).

An answer from a circle of functions that call each other has no record, so the compiler computes it again each
time that an edit can reach it. Each answer from a circle is a text that its readers can read: the answer about a method is that of the check of
its body in the circle, and a summary says that nothing is known. A circle with an `ASK_PROPERTY_BODY` is no error: this question
gets its empty answer, and the other questions of the circle try again (`answer_property_circle!`). A circle with the result type of an exact code
that stops is no error either. In a method `f(x::T)` that calls `f(1.5)`, this result type waits for the body of the method only to find an error
there, and the body waits for the result type. So the code gives the type that it has, and the body of the method tries again
(`answer_stop_circle!`). Without this answer, the method is blocked by a code that has no error. A circle with a method without type parameters, or through
the general code of a method, keeps its error, because a method of the circle names it. A computation of a circle does not stop at a missing answer, but `ask` gives it no other answer of
a question that can be in a circle: the order of the work decides which of them are known, and the answer must not depend on it (`Worker.is_in_circle`).

The check of a body and the search for a result type do not stop at each missing answer: `find_inside!` starts the loop for this answer inside the
computation, and the computation continues with the answer ([decision 256](../../design/architecture-decisions.md#256-the-check-of-a-body-finds-a-missing-answer-inside-itself)).
In these cases the computation stops as described above, and the loop around it takes the same way:

- At most 16 loops run inside each other (`INSIDE_LIMIT`), so a long chain of calls needs no deep stack.
- One loop must answer all questions of a circle. A loop that meets an open question of a loop around it ends without an answer (`Worker.is_handed`). All loops share one list, `Worker.open`, so the open questions
  of this loop stay there. The computation around it stops, and its loop goes on with them. The list is then the same as without loops inside of computations, and no loop goes over the circle again.
- A list of questions from `ask_each` goes to the loop, which chooses their order.

A computation that reads many answers asks them with `ask_each`, which takes a list of names of one kind. When answers are missing, the
computation gives the loop all of their questions, and the loop finds each of them before the computation starts again. So the question of the
cycles, which reads the calls of each group of methods, starts a few times, and not one time for each group. The local facts of a method ask in the
same way for the closures of the method, and the code of a function for the copies of the functions that it calls
([decision 119](../../design/architecture-decisions.md#119-a-computation-names-each-answer-that-it-needs-when-the-names-do-not-come-from-the-answers)).
The names of such a list do not come from the answers, because a computation that continues after a missing answer can ask what the real
computation never asks.

Some questions read hundreds of answers, so no step looks through a list of reads for each read:

- **The comparison of a record continues where it stopped.** An open question (`OpenQuestion`) keeps the record that it compares and the place in
  it, because an answer that was found stays until the next edit.
- **A question has a mark** (`Question.mark`), which is a number. Each computation and each walk takes a new number from `start_mark!`. So
  `add_read!` knows in one step whether the computation read a question before, and `set_answer!` finds the readers that differ in one walk.
- **The name of the functions that ran** is the text of their numbers. The computations of one kind of question often run the same functions. So
  the compiler keeps the last marks of each kind (`known_marks`), and writes the text only when the marks differ.

A large program has hundreds of thousands of questions, so what each question keeps is small
([decision 257](../../design/architecture-decisions.md#257-the-memory-of-a-check-has-no-replaced-texts-and-no-spare-room)):

- **The questions about one name are a list.** `newest_questions` has the last question about each name, and `older_questions` has the kind of each question
  and the question about the same name before it. `find_question` walks over this list. In a large program, 99 % of the names have fewer than ten questions.
- **The first record of a question** has a list with room for one record, and the reads of a record have exactly their room.
- **An input that gets another text** leaves the old one behind (`count_replaced_answer!`). When these old texts have 16 MB together (`REPLACED_SIZE_LIMIT`), the next `update_program!` drops each text that no
  question names (`drop_unused_answers!` in [ProgramStore.gl](../../../server/ProgramStore.gl)). A program without a store keeps all texts.

A computation makes many values, and only its text stays. So the computations of the five kinds that make most of the garbage, `ASK_TREE`, `ASK_RESULT_TYPE`, `ASK_BODY`, `ASK_COPY` and
`ASK_CODE`, each run in an [arena](../runtime/memory.md#the-open-arenas) (`makes_much_garbage` and `compute_record!`). All their values become free together at the end, without a search. Two rules keep
this right and fast:

- **A value that stays in the tables of the program** lies beside them: `place_beside(program, …)` makes a new question, a list of reads or a list of open questions there. Without it, the program still gives
  the same answers, but the arena joins the common memory at this write, and its values wait for a search. With `GIULIA_SEARCH_REPORT`, a check of the compiler as a file says how many arenas joined.
- **A text needs no `place_beside`.** The write copies it out of the arena.

**The first 1,000 answers of a request run without an arena** (`ANSWERS_WITHOUT_ARENA`). While a block is open, each write of a reference runs the whole check, and a request with few answers never needs a search. So
it would pay and gain nothing. `program.computed` counts the answers, and a holder empties it for each request.

Such an arena can hold others inside it, because `find_inside!` finds a missing answer in the middle of a computation. The compiler in Julia has no arenas: there, `run_in_arena(f)` is `f()`
([CompilerInJulia.jl](../../../src/CompilerInJulia.jl)).

## After an edit

`update_program!` marks first and then goes up
([decision 6](../../design/architecture-decisions.md#6-after-an-edit-mark-first-and-then-go-up)). It does this for one layer of questions after
the other (`get_layer`). A question reads no question of a later layer:

| Layer | Questions |
| --- | --- |
| 1 | the questions before the cycles of calls: the bodies, the result types, the local facts, the calls |
| 2 | `ASK_CYCLES` |
| 3 | the questions that can read the cycles: the summaries, the facts, `ASK_FUNCTION`, and the code |

First it gives the inputs of the groups their new texts, when a method came or went. The readers of each changed input wait. Then it does these
steps for each layer:

1. It marks each question of the layer that waits, and each question of the layer that reads a marked one.
2. The questions of the layer that wait look at their record. An equal answer stops the way. The readers of a changed answer wait, in the layer or
   in a later one. A question waits one time, although many answers that it read can change (`Program.is_waiting`). Without this, one edit of 36,000 definitions made a list with more than
   100 million numbers for 1.5 million questions.
3. It computes again each marked answer from a circle.
4. Each question of the layer that still has its mark is valid again.

At the end it answers `ASK_LAYOUT`, or `ASK_FUNCTION` and `ASK_CODE`, for each slot that changed.

A mark goes much further than a changed answer. Each method reads the cycles, and most edits change the body of a method and not the cycles. So
without the layers, each edit marks a question of each method of the program, and the walk reads the state of each one from the store.

**A marked question that is only in the store stays there.** An edit of `getindex` for one type can reach 145,000 questions of a large program, and nearly all of them keep their answer. So
`mark_readers!` walks over the numbers of the store, and keeps the number of each question that it reaches (`ProgramStore.marks`). `load_question!` gives the mark to the question when a computation
asks for it. The memory keeps the numbers of the readers of a marked question (`get_kept_readers!`), so only the first edit of a process reads them from the store. An answer from a circle has no
record to compare, so its question comes into the memory at once. The marks of a layer go away at its end.

The state of a question is `STATE_NEW`, `STATE_MARKED` or `STATE_VALID`. It is one byte in one list of the program, `states`. So the marks of
an edit in a copy of a process write few pages of memory
([decision 94](../../design/architecture-decisions.md#94-a-holder-keeps-the-newest-program-of-a-branch)).

`Program` has the questions and their answers. The state of the computations that run now, one inside the other, is in an object of its own, `Worker` (`Program.worker`): what they read, the questions that wait for an answer, the first question without an answer, the functions of a circle, and the marks of a
walk over many questions. So an answer does not depend on the worker, and a second worker needs only a second object.

The compiler lists the questions that it computed, those that got another record or another input, and those that its caller asked and no computation (`computed`, `answered` and `asked`). A question whose answer is not newer than the last write is not in `asked`. A question is there one time, also when the caller asks it again before the next walk of a write: the check of a whole program asks each question about 13 times. A server
visits only the slots of these questions
([decision 16](../../design/architecture-decisions.md#16-after-an-edit-the-server-visits-only-the-slots-with-another-answer)).

## A program with a store and without one

A program has a `ProgramStore` behind its questions and its things. The compiler calls a small set of functions for it, such as `load_question!`,
`load_reads!`, `load_readers!`, `mark_readers!` and `load_records!`. Two sets of files define them:

| Files | Where the program is | Who uses them |
| --- | --- | --- |
| [EmptyStore.gl](../../../compiler/EmptyStore.gl), [NoStore.gl](../../../compiler/NoStore.gl) | all of it is in memory | the server in Julia, and the tests of the compiler |
| [ProgramStore.gl](../../../server/ProgramStore.gl), [StoredQuestion.gl](../../../server/StoredQuestion.gl), [StoredThing.gl](../../../server/StoredThing.gl) | in the store. A question or a thing comes into memory the first time that the compiler asks for it. | the server in the language |

So the list [server/groups](../../../server/groups) names the files of the server in the language, and it leaves out the two files that are only
for a program without a store.

## The check of a program in each server

- **The server in Julia** keeps the checked program of each branch in memory. All branches share the questions of one compiler, which then have
  the program of the last edit. The server gives them the things that differ, and the compiler answers again only what these can reach
  ([The Julia package](../julia/julia-package.md)).
- **The server in the language** keeps a check in the store, apart from its program. A check names its compiler, as a hash of the versions of
  the functions of the compiler and of its settings. The store keeps the state of each question, each record, and the readers of each question
  ([The store](../server/store.md), decisions [69](../../design/architecture-decisions.md#69-the-store-keeps-all-answers-of-the-compiler) and
  [78](../../design/architecture-decisions.md#78-a-check-is-apart-from-its-program)).

## The settings of the compiler

A setting is an input, `ASK_SETTING`, so an answer that read it has it in its record. Both servers take the settings from the environment
variable `GIULIA_SETTINGS`, as `name=value`, with a `,` between two settings. A request of the server in the language can give the setting
`safety level` another value with `--safety`, in the program of its own copy of the holder. The store keeps the readers of a setting, so that the
input finds each stored answer that read it, and the request writes no answer of the check. The first answer to a setting in a process looks for no
reader: the stored answers read the value that the process has
([decision 113](../../design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)).

| Setting | Default | What it does |
| --- | --- | --- |
| `copy limit` | 20 | A function is small when its tree has at most this many nodes. A caller holds a copy of each small function that it calls ([decision 18](../../design/architecture-decisions.md#18-a-small-function-is-copied-into-its-callers)). With `copy limit=0`, no function holds a copy of another one, so a test can see which functions an edit alone compiles. Without the setting, the limit is 64 for the read and the write of one item of an array ([decision 343](../../design/architecture-decisions.md#343-a-loop-over-an-array-holds-a-copy-of-the-read-and-of-the-write-of-an-item)). |
| `safety level` | 2 | The checks of the conditions that the code has: at 2 each one, at 1 each one with the level 1, and at 0 none. A method with a condition reads it: `write_conditions!` for its checks, and `compute_copy`, which does not count the nodes of a side statement without code. So a method at level 0 has the code of the same method without its conditions. At level 2, the run also checks the declaration `!outside_effect` ([machine-code.md](machine-code.md#the-declaration-that-is-active)): a method that declares it, a test and a C function without the pure declaration read the setting for this code. |

## The files

| File | What it does |
| --- | --- |
| [Question.gl](../../../compiler/Question.gl) | the questions, the records, the states, the way of an edit, and the answers `ASK_TREE` and `ASK_NAME_ROLE` |
| [Field.gl](../../../compiler/Field.gl) | the parts of an answer, each as its size and its bytes |
| [Layout.gl](../../../compiler/Layout.gl) | `ASK_LAYOUT`: the fields of a struct |
| [Selection.gl](../../../compiler/Selection.gl) | `ASK_SELECTION`: the methods that fit a call best |
| [OpenField.gl](../../../compiler/OpenField.gl) | `ASK_FIELD`: what the use of a field by its name finds. [FieldName.gl](../../../compiler/FieldName.gl) asks it for `getfield` and the other functions that take a name. |
| [Checker.gl](../../../compiler/Checker.gl) | `ASK_BODY`, `ASK_FUNCTION` and `ASK_RESULT_TYPE`: the types and the errors of a function |
| [StructStep.gl](../../../compiler/StructStep.gl) | the steps of a function that can break the condition of a struct |
| [Summary.gl](../../../compiler/Summary.gl) | `ASK_LOCAL_FACTS`, `ASK_SUMMARY`, the question of each fact, and the rule of each `declares` |
| [Cycle.gl](../../../compiler/Cycle.gl) | `ASK_CALLS`, `ASK_GROUP_CALLS`, `ASK_CYCLES`, `ASK_CYCLE` and `ASK_CYCLE_FACTS`: the cycles of calls as data |
| [Bound.gl](../../../compiler/Bound.gl) | the depth of the calls of a method, and the most bytes that a call makes, from the local facts of each method that it reaches and the numbers that they declare. No question keeps them. |
| [Cause.gl](../../../compiler/Cause.gl) | the way from a method to the step that is the cause of a fact, and the text of each step of the way. An error of a set and `explain --facts` show it. It also has the text of each step that can break the condition of a struct. |
| [Restriction.gl](../../../compiler/Restriction.gl) | the words and the sets of a `keeps`, the line of a function with its set, the two sets of the language, and the one rule of a set: for a method that keeps it, and for a condition and a measure, which keep `condition` without a `keeps` |
| [StructCondition.gl](../../../compiler/StructCondition.gl) | the rule of a `maintains`: its type, and what it reads |
| [PrecompileLine.gl](../../../compiler/PrecompileLine.gl) | the rule of a line `precompile`: each type is one that a value has, and a method fits; and the exact codes that the lines give to a call |
| [StructCheck.gl](../../../compiler/StructCheck.gl) | the code that checks the condition of a struct, and `ASK_CHANGED_READS` |
| [CodeText.gl](../../../compiler/CodeText.gl) | `ASK_COPY`, `ASK_CODE` and `ASK_TRACED_CODE` |
| [Request.gl](../../../compiler/Request.gl) | `ASK_REQUEST` |

[KeptAnswerTest.jl](../../../test/KeptAnswerTest.jl), [KeptBoundTest.jl](../../../test/KeptBoundTest.jl) and [KeptCycleTest.jl](../../../test/KeptCycleTest.jl) compare each kept answer and each record with a new one, after random edits of a program and of
the compiler. The random comparison `questions` does the same with more work ([The tests](../../guide/testing-guide.md#the-random-comparisons)).
