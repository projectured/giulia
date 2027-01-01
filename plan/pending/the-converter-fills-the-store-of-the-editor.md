# The converter fills the store of the editor

> **Status (2027-01-01):** the user said "agreed" to the goal, decision 388. Part 1 is built on the branch `numbers-of-a-name`, and part 2 on a branch of the converter. Each land needs a word of the user.

## 1. The goal

A conversion of ProjecturEd uses two stores today. Giulia checks the program in the first one. Then `giulia save` writes it into files, the converter puts its own long numbers into them, and a second server reads them with
`giulia load` into the store of the editor. The second store costs about 110 s, by an estimate from the last conversion. After this plan, there is one store and one server.

## 2. The way

1. The server runs on the store of the editor. An empty store gets the library of the converter in the branch `converter-library`. The branches of the converter have names with `converter-` in front, because a store can have branches of a person.
2. The branch `converter-trial` starts from the program that the branch `editor` has, or from `converter-library` when there is no `editor`.
3. `giulia set converter-trial --whole --numbers-of converter` gives the text. When Giulia refuses a definition, the next text goes into the same branch.
4. `giulia merge converter-trial editor` ends the conversion. The program of `converter-trial` was made from that of `editor`, so the branch takes it in one transaction: all or nothing, also when the process ends in the middle.

**A program that runs from the old version** gets this merge as it gets each other edit of its branch: with all changes together, or with a reason why it can not take them. When an agent changed `editor` during the conversion, the merge keeps
this change, or names the conflict. A change from before the conversion goes away, as today, because nobody edits a converted program.

**No place needs equal numbers in a store with a history and in an empty one.** No git repository has the converted program today. When one has it, a new store gets its program with `giulia load` before the first text, so its
numbers count.

**When the names change,** as with the namespaces, the things with new names are new things with new numbers, one time. Giulia has to check all of them again in any case, because a new version of Giulia needs a new store. A `rename` of
each of them would keep only the history of the versions, which nobody reads for a converted program.

## 3. The parts

- [x] **Part 1, Giulia:** the option `--numbers-of`, its tests, the guide and the decision.
- [x] **Part 2, the converter:** one store, the merge at the end. The files with the numbers, the second server and the `load` went away, with about 200 lines. Where no store has a name, as in a report, the store is a temporary one. A fact for each program
  that merges: the answer of a merge with conflicts has the key `program` too, with the number of the old program. So a program must look for the key `conflicts`.
- [ ] **Part 3, the measure:** the whole way from the Julia source to the start of the editor, before and after, with the load of the machine.

## 4. The proof

1. Two empty stores get the same text, and `save` gives equal files, also the file `hash`.
2. `save`, then `load` into an empty store: the same files and the same `hash`.
3. One more definition changes the number of no other one.
4. A thing whose number is in use gets the next number, and the same one in each store.
5. The editor starts from the store that the converter filled, and as many test samples pass as with two stores.
6. The files of the converted sample go into an empty store, and its tests give the same results there.
