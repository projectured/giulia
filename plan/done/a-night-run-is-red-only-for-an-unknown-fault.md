# A night run is red only for an unknown fault

> **Status (2026-12-29):** done. The owner approved the work on 2026-12-27, and the lands on 2026-12-27 and 2026-12-28. The decisions of section 3 are the assistant's. The owner
> approved the file, its rule for a round without a cause, and the 30 days.

## 1. The problem

The night run of 2026-12-27 (run 52036897091, commit 99f4183c4) had 69 rounds with a difference, without those of `list-arguments`. Only 17 of the causes were new
faults of Giulia. 30 of the 69 rounds looked like faults of the comparisons themselves, and 22 rounds had a cause that a plan names already. So each kind with a known cause is red
each night, its issue gets a comment each night, and a new fault looks like the old ones. A person must read all rounds to find it.

## 2. The causes in the comparisons

Each cause has a commit of its own. "Before" is the night run. "After" is one round with the same seed on this branch.

| Kind, seeds | What the comparison does wrong | Repair | After |
|---|---|---|---|
| texts 270083, 272158, 273258, 274760, 275461, 275496 | it does not know the empty line that a method with `new` leaves, and a method without a number for a struct with a number | `format_blocks` follows both rules | green |
| reader 276003, 276047, 276097 | it does not know the name `precompile`, and the tree of `Val{values}` in a `Tuple` | `JuliaReader.jl` has both | green |
| memory 270016, 270037; language 273017 | a known limit of the language counts as a difference | `is_missing_operation` knows both messages | green |
| merges 270119, 270154 | `only(...)` stops when a refused decision has two errors | each error must be the expected one | green |
| field-renames 270106, 270758 | the first random program has an error of its own | the comparison takes the next program | green |
| type-parameters 270017, 270083 | it asks `which` of Julia with `Type{X}`, which does not know the type of the value | when the lookup finds no method, a real call in Julia decides | green |
| program-merges 270363 | a conflict about a name that gets its struct from the merge does not count as one about names | `has_new_slot` | green |
| binder 270176 | its list of the questions that read a name does not have `ASK_CHANGED_READS` | the list has it | green |
| structs 270694 | its model does not cut an array of more than 20 values, as Giulia does by rule | the model cuts it too | green |
| types 276151 | `nameof` stops for a union | a union has the name `Union` | green |
| faults | the job is red when its time ends before each part of the compiler has a result | the parts take turns in the first place, and only a run without a result is red | `FaultsTest` passes; a night must show it |

Some more rounds looked like faults of a comparison and are not:

- **servers and store 270081, 270197, store 2 275117, forms 2 275284:** the server in Julia stops with a `KeyError` in `find_error_slot`. This is a fault of `src/Program.jl`. It has a commit of its own.
- **memory 270100:** the random program is right. The checker gives an array with an item of an unknown type the type of its first item, so `[Int8(1), <unknown>]` is a `Vector{Int8}`, and a
  correct call gets a false error behind a blocked call. This is fault 187, and the branch `no-error-behind-an-error` repairs it.
- **numbers 270984:** Julia 1.14.0-rc1 computes `x ^ n` with an `n` of 2 that only the run knows as `x * x` (`n64 == 2 && return x * x` in `base/special/pow.jl`). `compute_float_power` in `runtime/FloatArithmetic.c`
  adds the error of the product, as an older Julia did. The results differ only near the smallest number: `2.6883278043121747e-154 ^ 2` is `7.227106383437918e-308` in Julia and `…919e-308` in Giulia. This is
  fault 223. A local Julia without this line does not show the difference.
  **The repair has two places.** `compute_float_power` in `runtime/FloatArithmetic.c` gives `x * x` for an `n` of 2. Julia has this line only for a whole exponent, so `x ^ 2.0` keeps the error of the product.
  `raise_to_float` in `library/library/power.gl` used the C function for each whole exponent, so it computes this square itself now. `PowerTest` has 20,000 squares near the smallest numbers for both: without the
  change of the library, 106 results of `x ^ 2.0` are wrong, and without the change in C, 106 of `x ^ 2`. The line `square-near-the-smallest-number` left the list with the repair.

## 3. The list of the known causes

`test/known-differences.tsv` has one line for each cause that a plan names and that no commit on `main` repairs. Its columns:

| Column | What it has |
|---|---|
| `cause` | a short name, such as `hole-in-a-table`. The output names it |
| `fault` | the number of the fault in the plans |
| `kinds` | the kinds of comparison in which it can show |
| `date` | the day on which the line came into the file |
| `pattern` | a regular expression that finds one place of the output for each difference |
| `example` | a short output with one difference of this cause |
| `other` | a similar output of another cause, in which the expression finds nothing |

The rules:

1. **The runner decides, not the workflow.** The runners `run-comparisons.jl` and `compare.jl` have the output of each round. A round has a known cause when the patterns of its kind find at
   least as many places as the round has differences. So one known difference in a round does not hide a second one.
2. **A round with a known cause is not red.** The runner prints `known cause <name>: <kind>, seed <seed>`. The issue names only the other seeds.
3. **A cause whose message says nothing gets no line,** such as "a difference after `show`". Its rounds stay red.
   The columns `example` and `other` prove for each line that the expression is narrow enough, and `LandTest` checks both. They stand in the line itself, so the repair of a fault takes everything
   away with one line.
4. **The land of a repair takes its line away.** Then a round that has the fault again is red.
5. **An old line shows.** The last job of the night counts the rounds of each cause from the files that the jobs give it. For a line that is older than 30 days, it also reads the logs of this job of the
   last 30 nights. When no round needed the line, the summary says so. The logs are the memory, so there is no file with a state.

## 4. The steps

- [x] 1. The repairs of section 2, one commit for each cause, each with its seeds green.
- [x] 2. The repair of the `KeyError`, with a test: `NewServerTest` compares both servers for such a struct. The six seeds are green.
- [x] 3. The list, its reader, both runners, and the test of the rules. The 8 lines fit 22 rounds of the night of 2026-12-27. One round of 6 of the lines ran here. The lines
  `facts-of-a-circle-of-calls` and `square-near-the-smallest-number` have only the log of the night as their proof: a process of `questions` needs up to 5.6 GB, and the local Julia does not show fault 223.
  Fault 220 (merges 202612270139) has no line: its message "… is no field of this struct" can also come from another fault of a merge, and the output does not have the decision that the merge refused.
- [x] 4. The workflow, the job with the summary, and the testing guide. The script of the issue needs no change: it looks for lines that start with `seed`, and a round with a known cause has no such line.
  The first entry of this branch at GitHub (run 52105199945) had 19 green comparisons and one red test, which `main` has too: `ExecutableSlotsTest` ran a program and wrote other bytes into its file, and
  the system refused this with "Text file busy". The watch of the memory in `Workers.jl` reads `smaps_rollup` of each process, and such a read holds the memory of the program with its file, also after its
  end. Beside two readers, 12 of 1,000 writes into the file of an executable failed, and 0 of 1,000 with `replace_program`, which makes a new file. `TestRunTest` had the same step.
  The line `text-of-a-type-in-a-message` asks for the two forms `NamedTuple{:…` and `@NamedTuple{…`. Without them, it also fitted a file that names another method. The order of the types in a union, which
  fault 157 is about, needs no line: the comparison sorts them. After the lands of 2026-12-27 the list has 5 lines, with the faults 174, 106, 156 and 216, and `executables` 202612270017 has only its known cause.
- [x] 5. The first night with the list, 2026-12-28 (run 52201083959, commit e62da4df0): 43 red rounds, after 69 the night before, and 13 more rounds had only a known cause. The runners and the issues
  were right. The table of the last job was wrong: it said 0 rounds for each line. The cause is not known, because the script hid the errors of `gh`. The same script gives the right numbers with the
  rights of a user, also for a job that ended while its run goes on. Now each job gives its lines `known cause …` to the last job as a file, and a log that the script can not read makes the job red.
- [x] 6. The red rounds of this night that are faults of a comparison:

  | Kind, seeds | What the comparison does wrong | Repair | After |
  |---|---|---|---|
  | patterns 280015, 280059, 280060, 280083, 280107, 280130, 280138, 280143, 280160, 280172, 280173, 280180, 280195, 280203, 280216 | repeats in repeats need very many steps: stock Julia needs 3 to 12 s for the texts of one such pattern and stops 14 of the 15 at its limit, and Giulia did not end after 25 s here. A call has 60 s | a call that reaches this limit is no difference when stock Julia needs more than 1 s; the output says how a call ended | 280143 alone: no difference |
  | field-renames 280026, 280093, 280678 | the repair of section 2 did not know the message "… calls itself through …, and none of them has a written result type" | both messages | green |
  | git-moves 280504 | `rm` of a lock file that the server removed at the same time | `rm` takes a file that is not there | green |
  | types 283036 | `only` of the results of two methods that fit the call | the result of the method that `which` gives | green |

  `instances` 280163 is a fault of the comparison too, and it stays: a function gives a value only with `return` ([decision 131](../../documentation/design/architecture-decisions.md)), and Julia gives the
  value of the last assignment. The line `count-of-blocked-definitions` left the list: with the repair of fault 237, eight rounds of `obstacles` with such differences are green.
- [x] 7. The first night run after the land has a table with the same numbers as the lines `known cause …` in the logs of its jobs. The night of 2026-12-29 (run 52423937700, commit 23eb9b662): the table
  has 3 rounds for `count-of-blocked-functions`, 2 for `type-without-a-name-in-the-program` and 0 for the other two lines, from the files of 59 jobs. The logs have the same rounds: `servers` 290255,
  `store` 290255 and `store 2` 295101, and `instances` 290193 and 290216.

This night had 125 red rounds. 92 of them are new false alarms of three comparisons, and no line of the list hides them:

| Rounds | Kinds | What the comparison does not know |
|---|---|---|
| 69 | own-errors | the warning at a `precompile` line whose function has an error: "the code for these types has a step that stops the run, …" |
| 19 | memory, own-errors, executables, language, library | the documented limit of a call that selects its method by the types in a tuple. The random programs have such calls since they call methods with lines |
| 4 | types | the types of the parts of a tuple: it writes each tuple as `Tuple` |

Their repairs are no part of this plan.
