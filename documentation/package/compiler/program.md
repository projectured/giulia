# The program: things, names and places

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [concepts.md](../../design/concepts.md), [architecture-decisions.md](../../design/architecture-decisions.md)

This document says what a program is made of in the compiler: things with their parts, the names that an agent sees, and the places of the things
in their groups. It also says how a text, an edit without a text and a merge change a program. [The commands](../../guide/command-reference.md)
has the form of each request, and [the store](../server/store.md) says where the parts are kept.

## Things, names and places

A program is a set of things. A **thing** is a struct, a field, a function, a method of a function or of a struct, a constant, a call of a macro or a group. It has a
**long number** that never changes, such as `~k3f9a2m7qd`, and up to eight parts. Each part has versions of its own:

| Part | What it is |
| --- | --- |
| name | one text. A method has none, because its function or its struct has it. A call of a macro has none. |
| place | a group, and a key in it. A field has none, and a thing that a call of a macro defines has none. |
| content | the text of the definition, with the long numbers of things in the place of their names. A field has none, and a thing that a call of a macro defines has none. |
| number | a small one, such as 412, that an agent can write behind the name: `wrap₄₁₂`. A method has none, because its function or its struct has it. |
| requires | the conditions that a method needs from its caller, as the first lines of its body. An argument has its place, as `var"#2"`, in the place of its name. A level that is not the default is a second argument, as in `requires(is_sorted(values), 2)`. Only a method has it. |
| provides | the conditions that a method gives back, after the lines of `requires`, in the same form. Only a method has it. |
| declares | the facts that a method declares, after the lines of `provides`, as in `declares(terminates(decreases = var"#2"))`. A value without a name is a use as each other one: `declares(writes(var"#1", var"~h7c2p9x4ab".var"~t5w8n3k6ye"))` names the first argument, and a field with its struct by their numbers. Only a method has it. |
| keeps | the restrictions that a method keeps, as one statement after the lines of `declares`: words of the language, and sets by their long numbers, as in `keeps(var"~d6r1m8b3zu", !writes)`. A method has it, and the line of a function. |

```julia
function var"~k3f9a2m7qd"(position::Int)            # the content of the method `wrap(Int)`
    if position < var"~m4t8x2c6wz"                  # the constant `LIMIT`
```

- **A name is read one time,** when a text comes in. The binder finds the thing that each name means, and writes its long number. So a new name
  changes only the thing that has it. The compiler reads contents, so most of its answers read no name of the program.
  [The questions](questions.md#the-kinds-of-questions) list the answers that read one, under `ASK_NAME`.
- **A use that no thing fits** keeps its name, and its definition has an error. It gets its number as soon as exactly one thing has this name.
- **A method can come before the struct of its argument.** `read_size(box::Box)` then waits for `Box`. When an edit brings the struct and this method in one text, the waiting names get their numbers before the edit
  looks for its methods. So the text changes the method that waits, and makes no second one with the same types. A merge does the same.
- **A deleted thing** stays an error in each use, also when another thing gets its name. `giulia bind` gives these uses the other thing.
- **A method is one definition with five parts:** its content, and the **side parts** `requires`, `provides`, `declares` and `keeps`. The binder takes the
  side parts out of its tree, and `read_content` joins the five parts into one text again
  ([decision 103](../../design/architecture-decisions.md#103-the-conditions-of-a-method-are-two-parts-of-its-thing),
  [decision 121](../../design/architecture-decisions.md#121-a-method-declares-a-fact-with-a-statement-and-its-declarations-are-a-third-side-part-of-its-thing),
  [decision 154](../../design/architecture-decisions.md#154-a-method-keeps-a-set-of-restrictions-and-each-caller-can-rely-on-it)).
  So the checker and the uses see one definition, and a merge takes a new body, a new condition and a new declaration together.
- **The text that the store keeps means the same as the text that came in.** The binder prints the tree of each new definition and reads the printed text again. When the two trees differ, the printer or the reader of Giulia
  has a fault, and the edit is refused with the line. The comparison covers the kind and the name of each node, and the count of its children
  ([decision 326](../../design/architecture-decisions.md#326-an-edit-is-refused-when-its-kept-text-gives-another-tree)).
- **The line of a function is a definition with two parts:** the content `function area end`, and the side part `keeps` with the set of the function. An agent reads and writes the two as
  `keeps(area, Algorithm)`. The compiler has the line in a slot of its own, `keeps area`, so a caller that only reads the name `area` does not read the set.
- **The field of a use** depends on the type of its object. So the compiler checks the function first, and then the binder writes the number of
  the field. The number stays when the object gets another type, and then the use has an error. A use whose object can be of more than one struct keeps its name:
  it is an *open use*. It gets its number when the compiler knows the struct of its object after a later edit. The binder keeps the definitions with an open use by the name of the field, so
  `giulia uses main Label.size` finds those that can mean this field ([decision 184](../../design/architecture-decisions.md#184-a-check-says-which-open-uses-can-mean-a-field)).
- **What an agent sees** has names. A name has its number, as in `wrap₄₁₂`, only when the name alone does not lead back to the same thing: more than one
  thing has it, a variable hides it, the object of a field has another type, or the thing is deleted. An agent can always write the number. No long number
  is in an answer.
- **A use needs the name and the number of one thing.** `warp₄₁₂` is an error when 412 is `wrap`. In a definition, another name before the number is a new name.
- **The numbers of a store** come from one counter, so no two things of a store have the same one, and the number of a thing stays. Two stores can give one
  number to two things. When a merge brings these together, the one of the source gets a new number.
- **A long number** comes by chance, with three exceptions. In a branch that the server makes from its own files, such as `giulia-parser` and `giulia-compiler`, the number of each thing comes from the names of the branch and
  of the thing (`make_named_number!` in [Thing.gl](../../../compiler/Thing.gl)). So two stores have the same things there. The option `--numbers-of <name>` of `set --whole` does the same for the new things of a text
  ([decision 388](../../design/architecture-decisions.md#388-a-program-that-makes-the-text-of-another-one-names-its-numbers)).
- **The long number of a group** comes from its name in the same way. So two branches that make a group
  with one name, such as `motion.gl`, make the same group. Each branch gives it a small number of its own, and a merge then takes one of them.
- **A group** is a list of things, with a name such as `motion.gl` or `model/motion.gl`, and a comment. The name always ends in `.gl`. New things without a group go into `main.gl`. A
  new method goes to its function.
- **A method of a type,** such as `function Row(item::Label)`, belongs to the thing of the type `Row`, which is a struct or an abstract type. A struct has its fields and its methods
  as members, and its content names only the fields. `delete` and `move` of a type take its methods with it. In a whole text, such a method
  belongs to the type when the text defines it, or when the text does not cover the group of the type. Two types can have one name, so a method
  with a number belongs only to the type with this number, or to one that the text writes without a number. When a whole text or a load drops the
  type, its thing is a function now, with its name, its number and the methods. This is also so for the text of one group, when a method stays in
  another group: the function goes directly before the first of these methods
  ([decision 109](../../design/architecture-decisions.md#109-a-method-of-a-type-is-a-method-of-its-struct-and-the-default-constructor-is-one-of-them)).
- **A constant has no methods,** as in Julia. When one branch writes a constant in the place of a function, and another branch writes a method of it, the merge has a conflict for the method
  ([decision 274](../../design/architecture-decisions.md#274-an-abstract-type-has-methods-and-a-constant-has-none)).
- **The text of a struct** holds its inner methods of the same group, after the fields, and the text of the group does not write them again
  ([decision 110](../../design/architecture-decisions.md#110-a-method-that-calls-new-stands-inside-its-struct-in-the-text)). The reader makes a
  definition of each method inside a struct, so the store does not change.
- **A method of another function inside a struct,** such as `reset_size` behind a line `global reset_size`, belongs to the thing of its function. Its content names the struct whose value `new` makes, and the content of the struct has the
  lines `global`. A new method of this kind goes into the group of the struct
  ([decision 363](../../design/architecture-decisions.md#363-global-name-in-a-struct-makes-a-function-of-the-program-whose-methods-can-call-new)).
- **An own method of a function of the language,** such as `Base.length(stack::Stack)`, is a thing as each other method. Its owner is the function
  `length`, whose number is its name, because this name never changes. The function itself has no content, no place and no small number, it is in no store, and no
  edit can change it. So two branches that write different methods of `length` have no conflict
  ([decision 143](../../design/architecture-decisions.md#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)).
  A content does not name such a method, because `a + b` has only the operator. So `uses` finds its callers in the answers of the checker.
- **The condition of a struct,** `maintains(List, list -> …)`, is a method of the function `maintains` of the language, with one argument of the type of the struct. So it is a thing of its own beside the
  struct: it has its own place and comment, `move` and `delete` take it alone, and a new condition is no edit of the struct. Two branches that write a condition for one struct have a conflict.
  The methods that can break the condition are its callers, so `show` names them, and `uses` gives the lines of their steps.
- **A line `precompile(peek, (Cell{Int},))`** is a method of the function `precompile` of the language, whose arguments are the function and each type of the list. So each list is a thing of its own: two
  branches can add lines for one function without a conflict, and `delete` takes one line. The line names the function and the types, so a new name of one of them changes the line, and `uses` finds it.
- **A call of a macro** between the definitions, such as `@wrap_at 100 function wrap end`, is a thing with a small number and without a name. The definitions of functions, structs, abstract types
  and constants in it define things of the program: `wrap` has a name, a number and methods as each other function. But its definition stands in the content of the call, which is its owner, so an edit
  of the definition is an edit of the call.
  - **A method with a body in a call** defines no function, because only the macro knows what becomes of it. So a call that makes a new function also has the line `function wrap end`.
  - **Which call a text means:** the call whose number stands behind the name of the macro, as in `@wrap_at₄₁₃ 100 …`. Without this number, it is the call that defined one of its things before, then a call
    with the same content, and else a new one. An agent sees the number at each call that defines nothing.
  - **A definition can move** from the program into a call, out of it, or into another call of the same text, and it keeps its number, its methods and its fields. A thing has one definition, so a second one is
    refused.
  - **A deleted call** takes with it what it defines. When a function or a struct of it still has a method, the function gets a line of its own before the first of these methods.
  - **`rename`** works for each thing that a call defines, and it changes no content of the call. `delete` and `move` need the call itself.
- **A name in a `quote`** of a macro means a thing of the program that gets the code, and not of the program of the macro. The program of the macro holds the other one in `quoted_programs`, and the content
  of the macro has the number of the thing. So a new name of the thing changes only the text that `show` writes. A variable or a definition of the `quote` itself, the value of a `$`, a field and a macro are
  no such names. In the server, no program has a second one yet, so there each name in a `quote` stays as it is written.
- **A merge keeps a struct** that one side deleted while the other side gives it a method, as it keeps such a function. It also keeps the call of a macro that defines such a struct or function.
- **A key** is a text of letters and digits, and the order of the keys is the order of the things. Between two keys there is always another
  one, so a thing that moves changes no other thing. The keys of new things have two digits by chance. When a thing of the group has such a key
  already, the new things go behind it, so an edit gives no two things one key. Only a merge can do this.

## The files that change a program

Each edit of a program is a function of the compiler, so both servers call the same code.

| File | What it does to a program |
| --- | --- |
| [Thing.gl](../../../compiler/Thing.gl) | holds the things with their parts, the things that use each thing, and what the last edit changed (`BoundProgram`) |
| [Binder.gl](../../../compiler/Binder.gl) | puts a text into a program (`set`): it finds the thing of each name one time, and writes the contents with the long numbers |
| [Use.gl](../../../compiler/Use.gl) | finds the names in a tree that can mean a thing |
| [Condition.gl](../../../compiler/Condition.gl) | splits a definition into its content and its side parts, joins them again, and writes the reason of a fault that names a method: a broken condition, or a broken declaration |
| [Edit.gl](../../../compiler/Edit.gl) | the edits without a text: `rename`, `move`, `delete` and `bind`, and the groups |
| [Place.gl](../../../compiler/Place.gl) | makes the key of a place between two others |
| [WholeText.gl](../../../compiler/WholeText.gl) | splits the text of a whole program into its groups, and makes the program equal to such a text (`set --whole`) |
| [ShownText.gl](../../../compiler/ShownText.gl) | writes the names that an agent sees, with a number only where the name is not enough |
| [SavedText.gl](../../../compiler/SavedText.gl), [Load.gl](../../../compiler/Load.gl) | the text of each thing and of each group for an agent and for git, and the way back from the files ([A program in git](../server/git.md)) |
| [Query.gl](../../../compiler/Query.gl) | the queries `uses`, `list` and `compare`, which read the things and their uses |
| [Merge.gl](../../../compiler/Merge.gl) | brings the edits of one program into another one |

An edit can be refused in the middle of its work, and the program in the memory of the compiler is then changed in part. In the server in the
language, the edit runs in a copy of a process, and the copy ends. In the server in Julia, the next use of the program before the edit gives the
compiler its things back (`edit_program` in [Edit.jl](../../../src/Edit.jl)). So
[a request takes effect completely, or not at all](../../rule/architecture-invariants.md#gar-all-or-nothing).

## A merge, and an edit of an older program

A merge compares each part of each thing with the last common programs. So one agent can rename a struct while another one adds a field. When both changed one
part, the merge is refused, and the answer has both versions.

Two agents can edit one branch. When one of them was faster, the server merges the edit of the other one, which names an older program. The older program is then the
one common program:

```
program 12 ── the request ──> program 15, the one of the agent
    │                                  │
    └── the edits of others ──> program 14 ── merge ──> program 16, made from 14 and 15
```

The branch gets the program 16, and the answer gives the agent the number 15 for her next edit
([decision 45](../../design/architecture-decisions.md#45-each-edit-names-the-program-that-it-was-made-from)). The other texts that she read are those of 15. So when she changes one that another agent changed too, the
merge finds the conflict. No branch has 15, so `collect` deletes it. An edit by the code of an instance stores only the merged program, because the agent named no program for it.

A request takes effect completely, or not at all. So the merge of a request refuses some edits that a merge of two branches takes:

| What both did | `giulia merge` | an edit of an older program |
| --- | --- | --- |
| both changed the name or the content of a thing | refused | refused |
| both made a thing with the same name | both stay, and the answer lists them | the same |
| one deleted a thing, the other one wrote a new use of it | the use has an error | the same |
| both moved a thing, or changed the comment of a group | the version of the second branch holds | refused |
| one changed the name or the place of a thing, the other one deleted it | the thing stays deleted | refused |
| one deleted a function, a struct or a group, the other one put something into it | it stays | refused |
| a use got its thing by itself, because now one thing has the name | no change | no change |
| both did this for one use, and each side has another thing with the name | refused | refused |

**A decision about a method means the method with the conflict.** One branch can bring a struct back whose name is open in a method of the other branch. In the merge, this method can then have the types of another method of the function. A delete in the decision takes the method with the conflict away. A text for it is refused, because a function can not have two methods with the same types.

**The text of a decision can have the types of each side.** Both branches can add a struct for the same open name, so a method `take(x::D)` has other types in each of them. The conflict shows `take(x::D₁)` and `take(x::D₂)`, and each of the two texts decides it. When the decision deletes the method with the conflict, a text with the types of the source is a new method. A text with the name `D` and no number is refused, because the merged program has two structs with this name.

**Two conflicts can have one name,** when the source changed two methods, and a new name of the target gives both the same types. Each conflict has its own line in the answer. A delete takes one method away for each time that the command has the name, so `giulia merge agent-a main 'take(D)' 'take(D)'` takes both away. A text with one delete keeps the text and takes the other method away.

**A merge refuses a decision that it does not use** ([decision 248](../../design/architecture-decisions.md#248-a-merge-without-a-conflict-refuses-a-decision)). Another agent can decide a conflict of `alice` and `main`
in the branch `alice`, before the first agent sends its text. Then `alice` has all edits of `main`, and there is no conflict left. A text, or a thing that goes away, gives this answer, and nothing changes:

```
{"error": "alice has all edits of main already, so there is no conflict to decide; send the merge without a text and without things that go away"}
```

The same holds when `main` has all edits of `alice`, or in a [merge of single definitions](#a-merge-of-single-definitions) all edits of these definitions. When both branches have edits of their own, the merge uses the
whole text, also for a definition without a conflict.

A field belongs to one struct ([decision 200](../../design/architecture-decisions.md#200-a-field-belongs-to-one-struct)). One branch can delete `Box` and give its field `size` to a new struct `Bag`, while
the other one keeps `Box`. The merge then asks:

```
{"program": 14, "conflicts": [{"slot": "Bag.size", "part": "struct", "from": "struct Bag…", "into": "struct Box…"}]}
```

| What the agent sends | What the program has |
| --- | --- |
| the definition of `Bag`, or that of `Box` with the field | `Box` keeps the field, and `Bag` has a new one with the same name. A definition that uses the old field for a `Bag` has an error until an agent writes it again, which the same text can do. |
| `Bag` as a thing that goes away | `Box` with its field |
| `Box` as a thing that goes away, or its definition without the field | `Bag` with the field |

When nothing in the other branch keeps `Box`, it goes away, and `Bag` has the field. If the other branch changed `Bag`, there is a conflict about the content of `Bag`. It shows the field with its number,
such as `size₅`, and the text of the decision can have this number. When this text also brings `Box` back, each of the two structs has a field of its own.

A method that comes into a program without its struct or its function brings this owner back. The owner comes with all that its text names: a struct with the
names of its fields, and both with the names of the things that they use. A used thing itself stays deleted, and the use has an error.

The source of a merge can have a thing with the small number of another thing of the target, because the two came from two stores. This is never a
conflict: the thing of the source gets a new small number ([Merge.gl](../../../compiler/Merge.gl)).

## A merge of single definitions

`giulia merge alice main --only wrap` brings only the edits of `wrap`. The rest of the branch `alice` stays away
([decision 134](../../design/architecture-decisions.md#134-a-small-merge-notes-an-origin-for-each-definition)). The rules for each part are those of
the full merge, and so are the answer and the decision of a conflict.

| A name after `--only` | What comes |
| --- | --- |
| `wrap`, a function | the function and all its methods |
| `'wrap(Int)'`, a method | this method |
| `State`, a struct | the struct with its fields and its methods |
| `wrap`, which a call of a macro defines | the call, with all that it defines and the methods of these things |
| `LIMIT`, a constant | the constant |
| `motion.gl`, a group | all that stands in it in one of the two programs: its comment, its methods, and its structs with their fields |
| `State.speed`, a field | nothing: a field comes only with its struct, so the command is refused |

- **A name means what it means in the source.** The members come from both programs, so the merge also deletes a method that the source deleted. When the
  source deleted the thing itself, the name means the thing of the target, and the merge deletes it there. The command is refused when the source never had it.
- **The function, the struct and the group of a definition come too** when the target does not have them. The function brings no other method, and the
  group nothing else.
- **A method that one side deleted and wrote again** has the same types and another number. When the merge looks at one of the two methods, it looks at the other
  one too. So the new method comes and the old one goes away, as in a full merge, and the answer has one result for both. The same holds when an open name gets its thing
  in the merge, and only then the two methods have the same types.
- **What a definition uses does not come,** but the answer names it. A name that means nothing in the target gives an error in the definition, as after a delete.
  The error has the name that the thing has in the source. `--with-used` brings these things too.
- **A later merge starts from what came.** The new program notes that `wrap` was made from the program of `alice`. So the next merge of the two, or
  of another branch that took the same version, asks no question about `wrap` that an agent decided already. The same holds in the store of another clone, because the file
  `origins` says this in git ([git.md](../server/git.md#where-a-definition-came-from)).
- **Small merges and then a full merge** give the program that one full merge gives with the same decisions, in any order. Only the questions can differ, because
  an open name gets its thing as soon as one thing has the name. After a small merge brought this thing, a later merge can have one question less. Or it asks which of
  two things the use means, when the source has another one.
- **A definition that already has all edits of the source** changes nothing. The program stays when the source has no version of a named definition that is
  new since the start of its merge. Otherwise the server writes a program also when no part changed, because it notes the new start of the next merge.

**The options:**

| Option | What it does |
| --- | --- |
| `--with-used` | The merge also takes each definition that the merged ones use and that the target does not have, what these use, and so on. It takes such a definition also when the target deleted it. It also takes [what a definition of both programs reaches](#what-a-definition-of-both-programs-reaches). |
| `--replace` | The version of the source holds for each named definition, also when the target changed it, so there is no question about it. A definition that the source never had stays. |
| `--known` | It stands in place of `--only`. The merge brings the edits of each definition that both programs have, and no new definition. When both sides changed one, it asks. |

So a program takes a function of a library with `--only`, and later the newer versions of all that it has with `--known`. A fix goes back in the same way:
`giulia merge main library --known`. An agent that changed a function only for this program names the fixes with `--only`.

**The answer** has these fields before `changes`:

```
$ giulia merge alice main --only wrap scale
{"program": 9, "only": [{"definition": "scale(Int)", "result": "main has a newer version"}, {"definition": "wrap(Int)", "result": "from alice"}],
 "missing": [{"definition": "clamp_low(Int)", "used_by": ["wrap(Int)"]}], "differ": [{"definition": "LIMIT", "used_by": ["wrap(Int)"]}],
 "source_tests": ["test_wrap_at_zero()"], "with_used": 2, "still_open": 14, "changes": …}
```

| Field | What it says |
| --- | --- |
| `only` | what occurred to each named definition: `from alice`, `main has a newer version`, `the same in both`, `from both` for a definition with parts of each side, `from the text` of the request, `alice deleted it`, `main deleted it`, or `removed` by the request. With `--known`, the field is not there. |
| `missing` | what a merged definition uses, and the source has, and the target does not. For a call, it is the method that the source selects. It is the whole function when no method fits the call, or when the target has another version of the definition with the call. It can also be [what a definition of both programs reaches](#what-a-definition-of-both-programs-reaches), and then `used_by` names that definition. |
| `with_used` | the number of definitions that `--with-used` would bring |
| `differ` | what a merged definition uses, and both programs have in two versions. A method with the same types under another number is such a version too, and it is not in `missing`. |
| `source_tests` | the tests of the source that call a merged definition, also through others, and that the target does not have |
| `new_methods`, `deleted` | only with `--known`: the new methods of functions that both programs have, and the definitions of the target that the source deleted. They did not come, and `--only` brings them. |
| `still_open` | the number of definitions that a full merge would still change or ask about. A group or a field with a new name counts too. |
| `left_out` | how many entries of each list did not fit into the answer ([the limit of an answer](../../guide/command-reference.md#the-limit-of-an-answer)). `--all` gives all of them. |

A field such as `State.speed` can be in `missing`, when the struct of the target does not have it. `--with-used` does not bring it, because both programs have
the struct. `--only State` does. An answer with conflicts has none of these fields, because nothing changed.

### What a definition of both programs reaches

Both programs have `order`, and only the source has the own `isless` and the test:

```julia
function order(a, b)
    return isless(a, b)
end

function Base.isless(a::Own, b::Own)
    return a.size > b.size
end

function test_order()
    return order(Own(3), Own(1))
end
```

No text and no call of the test names `isless(Own, Own)`. The test reaches it only through `order`, which the target has already. So the merge follows the uses of the merged definitions through the source, as
[`--reached-by`](../../guide/command-reference.md#a-part-of-the-program) does, also through what both programs have ([decision 334](../../design/architecture-decisions.md#334-a-merge-follows-the-uses-through-what-both-programs-have)).

- **A method comes only when the search reaches the types of its arguments.** The call `isless(a, b)` can select each `isless` of the source. The test reaches `Own`, so `isless(Own, Own)` comes. It reaches no `Other`, so
  `isless(Other, Other)` stays away. One type of a union is enough, a type parameter counts with its limit, and a type of the language is always there.
- **A definition that a text of the target names** and that only the source has comes too, when the search reaches it.
- **The name of a function without a call counts too,** as in `hasmethod(weigh, Tuple{Own})`. No code calls the method there, but without the method the answer is another one.
- **The own `showerror` of an exception that the code throws does not come,** because no call names it. The program then prints the exception as a value when it ends the run. The command brings the method by its name, as
  `--only stop_at 'showerror(IO, SizeError)'`.
- **It can bring a method that the test never calls:** the search reaches a type and a call with open values, and the run never brings the two together. The answer lists each such method under `changes`.
- **For the text of a decision, the answer names only what the text of the source reaches too** (fault 419). An agent decides a conflict with `weigh(Own(1))`. The target has `weigh(Any)`, and only the source has `weigh(Own)`. The program then calls `weigh(Any)`, and `missing` does not
  name `weigh(Own)`. When no method fits in the target, an error of the definition or of a test shows it.
- **The search runs only when the source has a definition that can come in this way.** It then needs 3 to 370 ms in a program of 10,000 functions, by the number of the functions that the test reaches.

[MergeAnswer.gl](../../../server/MergeAnswer.gl) finds the things of a small merge, [Merge.gl](../../../compiler/Merge.gl) merges them, and
[MergeReport.gl](../../../server/MergeReport.gl) writes these fields. Only the server in the language has this command.

A merge finds what a definition uses, and what the code of a method for some types uses, only one time (`KnownUses` in [MergeReport.gl](../../../server/MergeReport.gl)). Through an open call such as `x == y`,
many definitions reach the same codes. In the library, some hundreds of definitions reach the same group of about 900 codes. The definitions with an open call, such as the one of a loop over a value of any
type, also reach the same blocks of methods, so a merge reads the calls of each slot only one time (`KnownCalls`). The row `merge` of `startswith` of the group `library` in
[record.tsv](../../../measure/record.tsv) counts the instructions of such a merge.

## Limits of today

- A thing that comes back without its number is another thing. The definitions that used the old one keep their error until `giulia bind`.
- A merge with conflicts names no program. When another agent changes one of the two branches before the decision comes, the decision is about
  the newer programs.
- A merge is refused when a new name in one branch gives two methods of the other branch the same types. An agent must change one of the
  branches first.
- When both branches add a field with the same name to a struct, these are two fields, so the content of the struct is a conflict.
- A store or a git repository of an older version can hold a program with one field in two structs. Both structs have an error then, and no test that needs one of them runs. A new definition of one of
  them, also with the same text, gives it a field of its own.
- A merge can ask a question about an open name that is not necessary. It loses no edit then:
  - Both sides wrote the same text, and the name is open on one side only. The conflict then shows two equal texts.
  - One side deleted a definition. The other side has its old text, but a name in it became open, because an agent deleted the thing and wrote the text again.
  - An open name got its thing, and later this thing got another name. No program says which name the thing had before, so the merge takes the use for an edit.
- A decision about a conflict puts no constant in the place of a struct with the same name, because a name keeps its kind in an edit. An agent
  deletes the struct in the target first, and merges again.
- The files for git say from which program a definition came only when git has this program or an older one of its branch
  ([git.md](../server/git.md#where-a-definition-came-from)). So commit the source of a small merge too. Otherwise a later merge in the store of another clone can
  ask a question about this definition that an agent decided already.
- `set` can change the comment of a group, but only `set --whole` can remove it.
- The comment of a definition can not start with a line such as `# group motion.gl`, because this line starts a group in the text of a program.
