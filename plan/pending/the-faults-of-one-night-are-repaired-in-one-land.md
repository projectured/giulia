# The faults of one night are repaired in one land

> **Status (2026-12-30):** the repairs are built and have their tests. Ten are of the faults that the night of 2026-12-30 and the tests of the converted programs found. The repairs of the faults 100, 381 and 57 joined later. The land waits for the branches before it. The user approved the repairs, the land and the push, with the conditions of section 1.

## 1. The words of the user

- **2026-12-30, 09:14, "Yes to both":** the faults can be repaired, and all ten repairs land and are pushed together, when all tests pass, no measure is more than 2 % worse, and Giulia refuses no correct program that it
  takes today.
- **2026-12-30, 10:22, "Way A":** one exception to the last condition. The repair of fault 377 lands as it is, although it blocks a call that has the right result today:

  ```julia
  Base.getindex(registry::Registry, type::DataType) = 1
  Base.getindex(registry::Registry, type::Type{Int}) = 2     # Giulia refuses this method today, with an error of its own
  registry[Int]       # Julia: 2. Before the repair: 1, a wrong result. After it: blocked by the refused method.
  registry[String]    # Julia: 1. Before the repair: 1. After it: blocked too.
  ```

  It holds only for the functions of the language, with a type or a `Val` as an argument, and only while the program has the error. The user rejected way B (block only the calls that can be `Int`: the call does not say which
  type it has) and way C (leave this repair out: `registry[Int]` stays wrong with no message).

- **2026-12-30, 10:36, "Lands: yes":** the repair of fault 100 of the session "Giulia restrictions" joins this land, with the same conditions and one push.
- **2026-12-30, 10:46, "Land all and push":** the repair of fault 381 joins this land when its tests pass.
- **2026-12-30, 12:49, "Lands: yes":** the repair of fault 57 of the session "Giulia restrictions" joins this land.

## 2. The faults

Each repair is one commit with a test that fails without it.

| Fault | What went wrong | The repair |
|---|---|---|
| 57 | the answer about a blocked test named a definition without an error, or none | `error_in` names the first definition with an error that the test can reach |
| 100 | a test behind `chosen = () -> open_it(Taker(2))` ended with "a fault in the server", because the edit counted no blocked function | the search for the functions that reach an error goes on through the code of a closure |
| 345 | `one, other = pair` with `pair::Pair{<:Integer,Int}` gave `one` the type `<:Integer`, and the server ended with "the index 1 is outside" | `is_pair_type`: a pair with a limit in its braces gives its parts as a pair without all its types |
| 352 | a test that ended because two methods fit and none wins did not run again when the function got a method that wins | `select_row` in `runtime/Machine.c` writes the selection into the record before it looks for the winner |
| 353 | after a start of the server, a field that a struct got did not reach the open uses of its name: a correct program had an error | `update_field_structs!` asks for the uses in the store too |
| 355 | an edit stopped with "the index 0 is outside" when a function took the long number of a struct, and its method that of a field | `remove_links!` compares only slots that are there |
| 362 | `Union{Nothing,Box{<:Item}}` won against `Box{<:Union{Item,String}}`, where Julia has no winner | `is_preferred_union` looks into the braces of each type, and not only into those of `Type{…}` |
| 368 | `show` named a caller that lost its last call | `find_method_callers!` leaves out a made code that no definition needs now |
| 369 | `C{Vector{Int}}` was a function value when `C` has no type parameters and a constructor `C{P}(x)`. A test then ended with "a fault in the server". | the value has an error that names the reason |
| 374 | a call with a list had no value when a method of another callable struct only throws | the made tree counts a method that never comes back as one with a value |
| 377 | a refused method for `Type{Int}` did not block the call `registry[Int]`, which then ran another method | a refused method that can take the values blocks the call |
| 381 | `giulia compare --names` called a definition changed when only the order of the types in a stored union differs | the land of `edit-own-program` has the same repair with the number 392 and its own test, so this land leaves its text as it is |
| 379 | `pair isa Tuple{Int,Int}` with a part `Union{Int,Nothing}` stopped the server with "the index 0 is outside" | an open part has only the test for an open type |

## 3. The checks

- [x] Each test fails without its repair (345, 352, 353, 355, 362, 368, 369).
- [x] The 20 rounds of the random comparisons that found the faults in the night: 19 have no difference. `forms` 202612300008 has 2, and the base has the same two: `compare --names` calls a definition changed that
  the full answer calls bound. It is not one of the ten faults.
- [x] The rule of 362 against `Base.morespecific` of stock Julia: 1,164 pairs of a union and a type, all equal.
- [x] The near files of the eleven repairs together: 21 files with the first ten, 5,419 checks, and the 10 files that the repair of fault 100 reaches, 4,268 checks. The comparisons `obstacles` with seeds 1 to 3 and
  `histories` with seeds 1 and 2 have no difference.
- [x] `main` 6c3318cea with the repair of fault 382 is merged, and the repairs of 374 (77e73f9ff), 381 (2bd535854) and 57 (7d0ce6b70).
- [x] The last correction of fault 374 (6060a81c2) is merged. An earlier state refused 34 of 6,000 random programs with calls of lists that `main` takes. All 34 run now, with the results of stock Julia.
- [x] The 6,000 random programs with calls of lists on 6060a81c2: no program is refused that `main` runs, and 936 run that `main` refuses. One gives another result than stock Julia, on `main` too (fault 384). Of 2,400 programs with default values, none is lost and 14 are new. 1,200 states after an edit are equal to those of a new server.
- [x] The near files after these merges: 17 files with 5,087 checks before the last correction of 374, and 12 files with 1,901 checks after it.
- [x] `main` 008e6057b and `choose-by-tuple-parts` ee157fbb7 are merged. Both sides changed `select_row` in `runtime/Machine.c`. The function still writes the selection into the record before it looks for the winner (fault 352), and it writes only a selection that the table does not have yet.
- [x] The near files on this state, with the tests of 352 and 362: 26 files, 5,507 checks.
- [x] A new seed, which is the same in two rounds. The repair of fault 100 adds a function to the server, so `CloneTest` uses 110 % of its limit with the old seed, and 94 % before the repair.
- [x] The commit 433507abf, which holds `edit-own-program` and `choose-by-tuple-parts` as they go to `main`, and the new records of `choose-by-tuple-parts` are merged. The one conflict was the repair of 381, which both sides had: `server/QueryAnswer.gl` and `test/CompareTest.jl` are those of `main`.
- [x] `CloneTest` uses 96 % of its limit of 490 G instructions, and 94 % on `main` 008e6057b. The part that grew is the compile of the whole server in the two rounds of the clone. `choose-by-tuple-parts` alone uses 96 % too, so the growth comes from it, and these repairs add less than 1 %. A branch above this one that comes over 98 % needs a look first.
- [x] A new seed on this state, the same in two rounds (code 5,642,628 bytes). `jobs-share-one-build` is merged above it; it changes no file of the compiler or of the server.
- [x] The first complete exact run had three rows that were more than 2 % worse than their records. `main` was within 0.7 % of the records, so these repairs added the rest. Two searches in the server did needless work, and they are shorter now:

  | Row, in instructions | `main` | before | now |
  |---|---|---|---|
  | an edit beside an error that stops 2000 functions | 0.41 % worse | 5.36 % worse | 0.66 % worse |
  | a new method of a function with 300 methods that have an error | 0.66 % worse | 2.38 % worse | 0.36 % better |
  | `show main wrap State work_1`, 10000 functions | 0.19 % worse | 2.88 % worse | 1.27 % better |

  The search for the functions that an error stops (fault 57) looked at a function again for each method with the error that it calls, and it walked from a function to its own error. The search for the callers (fault 368) asked two times for the kind of each caller.
- [x] The repair of 368 left out a caller behind a default value, when the definition with the default value also calls the method in its text. `note_caller!` follows such a slot now, and `test/GeneralAnswerServerTest.jl` has a test for it.
- [x] The end of the entries before this land, 82ac155c5, is merged, and the seed is new again, the same in two rounds (code 5,643,908 bytes).
- [x] The first form of the repair of 368 made one edit slow that no row measured. After an edit that gives a method a new result type, the server asked for each caller that the compiler made whether a function still needs it. When only an older edit had left this code in the store, `find_needed_slots!` looked at each function of the program. In a program of 10,000 functions, the edit took 92 ms in place of 22 ms.
  - `is_needed_caller` looks only at the codes that lead to this code, and at the questions that read the answers about them. A new row measures this edit: 4,317,861 instructions on `main`, 187,253,464 with the first form, and 4,372,022 now, which is 1.3 % more than on `main`.
  - Only the search for the callers uses this short search. `is_needed_slot`, which decides about the list of the errors, is the one of `main`: the first try had the short search there too, and the list lost the error of a computed constant that no function reads. The program always needs the value of such a constant.
  - The proof: a build ran the complete search beside each short answer and stopped the request at a difference. 13 kinds of random comparisons (21 rounds) and the near files found none. `main` gave the callers for 27 programs, one for each kind of use, and this branch gives the same. `test/GeneralAnswerServerTest.jl` has 17 of these kinds, for both servers.
- [ ] One seed on `main` with the branches before this land, all tests, and the exact measures against the record of `main`.
- [x] The converted ProjecturEd and IDE: `main` and this branch both load the text with 0 errors and 0 blocked calls, and the 5,469 warnings about two methods that fit are equal line for line. So the repairs of 362, 374 and 377 stop
  no call there. The converter already wrote other forms for the calls that an older Giulia refused, so this program does not show such calls.
