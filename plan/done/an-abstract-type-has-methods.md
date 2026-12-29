# An abstract type has methods

> State: complete on 2026-12-27. It lands with the other repairs of the branch `bundle-repairs`, which have one seed and one exact run together.

## 1. The problem

`giulia save` can write files that no store can load, and it says nothing (fault 209). A merge makes such a program:

1. `main` has `struct Shape` with the field `size::Int`, and `function get_shape(shape::Shape)`. The branch `agent` starts from it.
2. `agent` deletes `Shape` and writes `abstract type Shape₁ end`. The number says that this is the next version of the same thing.
3. `main` gets the method `function Shape(good::Bool) return 1 end`.
4. The merge takes the version of each thing by itself, so the method belongs to an abstract type now. It says nothing.
5. `save` writes no line for the method in the file `numbers`, and `load` stops: "numbers has no line for the method Shape(Bool)".

`set` refuses the same program. In stock Julia, a method of an abstract type is usual, and a method of a constant is an error. ProjecturEd has two methods of an
abstract type: `Reference(steps...)` and `ListDocument(items)`.

## 2. The decision

**The owner** decided on 2026-12-27: "ok, allow methods on abstract types like Julia does". The other points are proposals of the assistant.

| | What | Why |
|---|---|---|
| P1 | An abstract type owns its methods, as a struct does. It has no default constructor and no `new`. | Stock Julia does the same. The compiler can call such methods already: 8 forms gave the results of Julia. |
| P2 | A merge that puts a method under a constant has a conflict about the method. | Julia refuses a method of a constant, so no rule can keep both edits. |
| P3 | `save` checks that each definition has its line in `numbers`, and writes no file when one is missing. | A save that no store can load destroys work without a word. |

**Rejected:** a conflict of the merge for an abstract type too. Julia accepts the program, so an agent must answer a question that Julia does not have.

**Rejected:** a `save` that loads its own files. A first load of 10,000 functions has 36.7 G instructions, and a save after an edit 1.15 G. The random comparisons
of the load test this part.

### Found while the work ran

- **The methods must come from the store before the kind of a thing changes.** The store gives the methods only of a thing that can have them. A struct got them by accident, because the search of its fields
  loads all members. `set_definition_parts!` loads them now for each kind that has methods.
- **A program of an older version can have a method of a constant.** `load_members!` of the store gives it, and `delete` finds it. So an agent can repair such a program after the refusal of `save`.
- **A git branch that follows does not stop at such a program.** Its commits come in the order of the programs, so one program without a commit would hold back all later ones. A load skips the commit and says so.
- **15 of the 33 places that ask for a struct stay,** because they are about fields, conditions or `new`.

- **A struct and an abstract type can have one name.** A method without a number in a whole text could then belong to both, so the edit is refused, as for two structs.

### What the checks gave (2026-12-27)

| Check | Before | After |
|---|---|---|
| a plain merge, `merge --only --replace` and an inner method, each with a save and a load in a new store | the load is refused | the new store has the program |
| the merge of a constant with a new method | no conflict, and the load is refused | a conflict about the method |
| a store that a server without this change merged | | `save` is refused, and after `delete` of the method it saves and loads |
| the seeds forms 270209 and forms 2 275036 | the load is refused | no difference |

Random comparisons with methods of abstract types and with no difference: 12,000 edits of `binder`, 16,000 steps of `merges`, 4,406 loads, 1,440 steps of `texts`, and short rounds of `queries`, `forms`, `program-merges`, `exchange` and `git-merges`.
On the joined state of the bundle, the 14 near test files pass with 4,777 checks, and short rounds of `binder`, `merges`, `loads`, `texts`, `forms` and `program-merges` have no difference.

## 3. The steps

- [x] **Step 1: the owner of a method.** `set`, `set --whole`, `load`, `save`, `delete`, `move`, `show`, `uses`, the merge and the store take a method of an abstract
  type. 18 of the 33 places that ask for a struct want its methods, and the binder has two more.
- [x] **Step 2: the constant.** The merge has a conflict when a method gets a constant as its owner.
- [x] **Step 3: the check in `save`.**
- [x] **Step 4: the proof.** Tests for each step, with stock Julia for the results, and the random comparisons `forms`, `loads`, `merges` and `binder` with such methods.
  The two seeds of the night run, forms 270209 and forms 2 275036, pass.
- [x] **Step 5: the documents.** The decision, `program.md`, `language.md`, and the guide for agents.
