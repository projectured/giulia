# The report of a fault

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [architecture-decisions.md](../../design/architecture-decisions.md)

A test that fails says only that it fails. The report says which call gives another value than before, so an agent does not search
([decision 8](../../design/architecture-decisions.md#8-the-fault-report-runs-the-test-again),
[decision 38](../../design/architecture-decisions.md#38-two-runs-go-side-by-side-and-only-the-calls-of-changed-functions-are-compared)).

## What the report holds

`giulia explain <branch> <test>` says why a test does not pass:

```json
{"test": "test_advance()", "outcome": "failed", "passed_in": 2,
 "first_difference": {"call": "wrap(7)", "place": "result", "before": "7", "now": "0",
                      "callers": [{"call": "advance(State(5, 2))", "expression": "wrap(state.position + state.speed)"},
                                  {"call": "test_advance()", "expression": "advance(State(5, 2))"}]}}
```

| Field | What it says |
| --- | --- |
| `calls` | the calls that waited when the run ended with an exception or a full stack, the innermost one first ([runtime.md](runtime.md#the-calls-that-waited)) |
| `passed_in` | the number of the last program of the branch where the test passed, or `null` |
| `first_difference` | the first call that gives something else than in that program. `place` is `result`, or a way such as `table.counts[2]` from an argument. |
| `callers` | the calls that wait for it, the innermost one first, with the expression that each one computes. The list ends after some calls, and `more_callers` is the number of the others. |
| `ended` | where the run ended, when it gave no result, with the reason, and with the type of the exception in the field `exception`. A fault in a condition names this condition. |
| `last_calls` | the calls of the test itself with their results, when no call in the test differs or the test never passed |
| `output` | what the test printed in the program of now, when it printed something. A text of more than 10,000 bytes shows its start and its end ([instance.md](instance.md#what-a-request-prints)). |
| `error_output` | the same for its text for the standard error output |
| `note` | why there is no difference, such as a C function that can give something else each time |

## How the report is made

The server finds the last program where the test passed in the history of the branch. It uses the kept results, and it runs the test where
there is none. Then the process `giulia compare-test-runs` runs the test in both programs side by side. Each run has a stack, a program
table and memory of its own.

```
     the last program where the test passed          the program of now
     ───────────────────────────────────────         ──────────────────
     normal code                                     normal code
     a call of a changed function starts     <──>    the same call starts: are the arguments equal?
       traced code                                     traced code
     the call ends                           <──>    the call ends: are the result and the written places equal?
```

- **Traced code** is code that tells the process the start and the end of each call, each place that it writes, and the number of the
  expression that it computes. It holds no copy of a small function. The compiler makes it only for a report. When the test gave `false`,
  only the changed functions, those that call them and those that they call need it. A run that gives no result can end in each
  function, so then each function that ran needs it.
- **Two tables.** The functions outside of the changed calls use normal code. A changed call and all calls in it use traced code.
  Their memory comes from a region of its own, so all other objects have the same place in both runs.
- **Partners.** An object of a changed call gets a partner in the other run when the comparison reaches it for the first time.
- **When two runs do not do the same**, each one goes on to the end of the innermost common call. If this call gives the same, the
  difference has no effect.
- **The second pass** uses all traced code, stops at the call that the first pass found, and writes down the calls that wait there.
- **The output** is that of the last run of the program of now. A comparison can stop a run at the difference that it found. When the test can print, which its fact `no_outside_effect`
  says, this run goes on to its end after the report is complete, so the text is that of the whole test.
- **A run without an end** stops when it uses much more time or memory than the old run until the same call.

## Values of open types and calls that select their method

A value of `Any`, of an abstract type or of a union can have another type in each run, and a call can select another method in each program
([decision 115](../../design/architecture-decisions.md#115-the-report-compares-a-value-of-an-open-type-by-its-type-and-its-value-and-a-call-that-selects-its-method-is-a-call-of-the-report)):

```json
{"call": "area(Ring(1))", "place": "result", "before": "3", "now": "5",
 "callers": [{"call": "total([Box(2), Ring(1)])", "expression": "area(shape)"},
             {"call": "test_total()", "expression": "total(make_shapes())"}]}
```

- **Two values of an open type are the same** when they have one type and the same value of this type. The comparison reads the number of the
  type in the 8 bytes before the value. A value of another type than before is a difference, and the report describes each value with its own
  type, such as `Ring(1)` before and `Box(2)` now. Two values of `DataType` are the same when they name the same type.
- **The way to a place** goes through a value of an open type with the type of the value, such as `result[2].size` in a `Vector{Shape}`.
- **A tuple is compared part by part,** and the way to a part has its place: `result[2]`, or `pairs[1][1].total` for a tuple in an array. A tuple in a place of an
  open type is compared with the types in it. Two such tuples with different counts of parts are a difference of the whole tuple.
- **A tuple with names** is described as `(width = 3, height = 6)`, and the way to a part has its name: `result.height`. Two tuples with other names, or with the same
  names in another order, are a difference of the whole tuple in a place of an open type.
- **Two values can show the same and have two types,** as the part `value` of `@NamedTuple{value}` and of `@NamedTuple{value::Int}`. The report then writes `1 of another type` for
  the new value. Two objects of one type that show the same are `[1, 2]` and `[1, 2] in another object`.
- **A call that selects and that only one of the two programs has** runs its normal code there. So the report does not name it, but it names the method that it selects.
- **A changed method that a call selects** runs its traced code, because the traced code of `open f(M)` and `boxed f(M)` holds no copy of it.
- **A new method that wins, or a method that is gone,** changes the block `methods f(T)`. The server then marks `select f(T)` as changed, so the
  call that selects gets traced code, and the report names it with the name of the function and the results of both methods. A place in its
  arguments starts with `argument 1`, such as `argument 1.item`, because the arguments of a call that selects have no names.
- **A new method that changes the answer of `hasmethod`** changes the block `has f(T)`. A function that asks `hasmethod` in the run and reads
  this block is then a changed call.
- **A new type or a new method that changes a list of types** changes the block `below Item` or `arguments f(1)`. A function that asks for this list with `subtypes` or `list_argument_types` is then a changed call.
- **A struct with another supertype** changes no text of a function. When a type of the runs is not below `Shape` any more, a function whose code names `Shape`
  is a changed call: one with an `isa`, or one with a `declares(throws)`. A call that selects its method and a function that asks `hasmethod` are changed when
  one of their methods names `Shape`. The report then names, for example, `read_shape(Box(2))`.
- **A function that finds a field by its name** is a changed call when the name finds another field in one of the types that both runs can have, although its
  code is the same. For a name that is a value, as in `getfield(item, name)`, each other list of the names of a type makes it a changed call. Each of the two programs has names of its own for its types and fields, because a field can have another name in each.
- **The names of fields are compared by type.** The server first finds the types whose fields, names or own property methods differ between the two programs, and looks up each name
  only in these. A name that has another text in each program, and the names that are values, are looked up in each type. So the work of a report grows with the names and
  with the types, and not with the names times the types.
- **An argument without a name,** such as the first one of `pick(::Int, y::Int)`, has a value in the call as each other one: `pick(1, 2)`. The way to a place in it starts with
  its number: `argument 1`.
- **An argument that selects its method by a type or by a value** is compared as the value that it holds: a `DataType` for `::Type{Label}`, and a `Val` for `::Val{:dark}`. The report shows
  them as `Label` and `Val{:dark}()`. Two values of `Val` are the same when the same symbol, number or `Bool` stands in the braces.
- **The callers** list a call that selects only once: its record and the record of the method that it selected are one call of the program.
- **The call of a closure** is a call of its own, such as `closure 1 of make_adder(Int)(4)`. A place in the variables of the closure is the name of the variable, such
  as `limit`, also when the closure and its method share it. The expression comes from the text of the method. A value whose type is that of a closure or of a
  function prints only this type.
- **The read of a first value** is a call of its own, `first DEPTH()`, so an edit of a first value is named as such. Two calls in a `with` belong together only when the scoped values
  that a `with` of one of the two runs gave a value are equal too. So after an edit of a value in a `with`, the report names the method with this `with`, and the calls below it have
  no partner.
- **The first use of a computed constant** is a call of its own with the name of the constant, such as `WHITE`.
  So the report names an edit of a function that computes the constant.
- **An expression with a closure of many lines**, such as a call with a `do` block, ends after the first line of the closure: `each(numbers) do number::Int …`.
- **A function that calls a value can call each value whose code ran.** The text of `cell.compute(2)` names no slot. So the server takes the functions with such a call from
  their local facts, and gives traced code to them and to the code of each value that the run called. The callers, the writes and the last calls are then complete.
- **The types that the server sends** are those that the code that ran reaches, with each type that they hold. A value can only have a type
  whose number this code writes.

## A test with tasks

Each of the two runs has its own line of [tasks](tasks.md), and each task has its own list of open calls. So the callers of a call in a task end at the function of
the task:

```json
{"call": "add_step!(Log(Int[]), 10)", "place": "log.steps[4]", "before": "11", "now": "12",
 "callers": [{"call": "closure 1 of run_steps()()", "expression": "add_step!(log, 10 * start)"}]}
```

- **A changed call that gives way** to another task is compared there as at its end, because the other task sees what the call did until then. So the report names a value that another
  task takes while the call waits, also when the call gives the same at its end. A difference at such a place is final: the calls around it are not compared.
- **When a changed call gets another value from a changed call and then gives way,** the memory can still be the same there. The two runs go on, and the report names the inner call when the outer one gives
  something else later.
- **A call that gives way in only one of the two runs** is a difference too, because the order of the tasks changes. The report then says `the call gives way to another task` for this run, and the
  result of the call for the other one.
- **The tasks that can run belong to the memory** that the two runs must have in common. Four places have no way from an argument:

| Place | What differs |
| --- | --- |
| `the number of the tasks that can run` | a call started another number of tasks, or woke another number of them |
| `the tasks that can run[2]` | another task is the second one that goes on. The values are the names of the functions of the two tasks. |
| `the values that the tasks get[1]` | the value or the exception that `notify` or `schedule` gives to the first task |
| `what the call waits for` | the call waits for another task or condition, or for something else, such as `a time` in place of `a condition` |

- **A task that a changed function makes** starts with normal code. The comparison of the task has its function with the variables of the closure, so a wrong variable is a difference of the call that made
  the task: `a Task in the memory.code.amount`.
- **When each task waits,** the field `ended` has the calls of the first task, because its wait holds the test. It also has them when the run ends in a task that has no call, before its function starts
  or after it ended.
- **A function that only one of the two runs reaches** has its normal code there, also when no changed function calls it. A changed value in the memory can lead to it, such as to the function of a task
  that the old run did not start.

## A test with files

Each of the two runs has [files of its own](runtime.md#the-files-of-a-test). They belong to what a call did, as the written places do. So the report names the call that wrote something else, and not the call that reads it later:

```json
{"call": "save_names(\"/tmp/giulia-test/jl_1\", [\"Ann\", \"Bob Smith\"])", "place": "/tmp/giulia-test/jl_1/names.txt, at byte 4",
 "before": "b\"Ann\\nBob Smith\"", "now": "b\"Ann;Bob Smith\""}
```

- **What the comparison looks at:** the names in each folder, the kind of each name, its rights, the bytes of a file and the text of a link. The first path in the order of the names that differs is the place. When only one run has it, the
  values are `a file`, `a folder` or `a link` for this run, and `nothing` for the other one.
- **What it leaves out:** the names in a folder that nobody can read, a name that nobody can open in both runs, and a path of 4,096 bytes or more, which no call of a test can name either.
- **It looks only when a run changed a file** since the last look, so a test that only reads pays nothing.
- **The time of a file is no difference.** It comes from the clock of the test, which moves with each read. The place in an open file is none either. The report then names the first call that gives another value because of it.

## Calls of functions that have no text in the program

The compiler makes some functions itself: `==` of two arrays, `!=` and `<=` of a struct, and the function that a call with fewer arguments
or with keywords calls ([decision 143](../../design/architecture-decisions.md#143-an-operation-is-a-call-of-a-function-and-a-program-writes-methods-of-it-for-its-structs)). The list of the callers has their calls with their names
and their arguments. The field `expression` of such a call is `null`, because the program has no text of it:

```json
{"call": "==(Color(1), Color(1))", "place": "result", "before": "true", "now": "false",
 "callers": [{"call": "==([Color(1)], [Color(1)])", "expression": null},
             {"call": "test_same()", "expression": "make_colors() == [Color(1)]"}]}
```

The function behind a call with keywords calls the one with the body of the method, such as `grow(1, 5, 0)` for `grow(size; by, more)`. This call has the
value of each keyword, and its expressions are those of the definition.

## The bounds of a traced run

| Bound | Value |
| --- | --- |
| the stack of each of the two runs | 64 MB, because traced code has larger frames |
| the time of a run | 20 times the time of the old run until the same call, and 120 s for the whole process |
| the search of the server for the last program where the test passed | at most 2 s in the server in the language |
| the callers in the report | the 10 innermost ones; `more_callers` counts the others |
| the calls of the test itself in `last_calls` | the last 10 |

[TracedRun.c](../../../runtime/TracedRun.c) has the constants.

## The files

| File | What it does |
| --- | --- |
| [TracedRun.c](../../../runtime/TracedRun.c), [TracedRun.h](../../../runtime/TracedRun.h) | the two runs, each with a stack, a program table and memory of its own, the switch between them at the start and at the end of a changed call and where it gives way to another task, and the fault of a stopped run as data |
| [Comparison.c](../../../runtime/Comparison.c) | compares the arguments, the result and the written places of a call, the tasks that can run and the files in both runs, and writes the way to the first place that differs |
| [TestFolder.c](../../../runtime/TestFolder.c) | finds the first path whose file differs between the two runs |
| [LlvmText.gl](../../../compiler/LlvmText.gl) | the traced code |
| [SelectionCode.gl](../../../compiler/SelectionCode.gl) | the traced code of `select f(T)`, `open f(M)` and `boxed f(M)` |
| [Explanation.gl](../../../server/Explanation.gl), [Explanation.jl](../../../src/Explanation.jl) | the command `explain` in each server: the search for the last program where the test passed, the request of the comparison, and the JSON |

## Limits of today

- The report names the first call that gives something else. When more than one edit gives something else, the others come after the first one is
  right. An object counts as another one when only its identity differs.
- `collect` deletes programs, so the report can find only an older program where the test passed, or none.
- A traced run has no search for free memory, so a test that needs the search to stay below 4 GB ends as `stopped` in the report.
- A full stack ends a traced run also when a `try` waits, because the two runs have stacks and signals of their own. So the report of a test that catches a
  `StackOverflowError` says that the run ended there. Part 5 of step 3 of the plan below changes this.
- A throw that a `catch` takes leaves each traced call between the throw and the `catch` without a comparison at its end. So the report can name the call with the `catch` in place of the one that threw. The machine for the changed functions has handlers of its own, so a throw in a changed function does not
  find the `try` of a function that did not change, and the traced run then ends with this exception. Part 5 of step 3 of [the-program-gets-its-memory-back.md](../../../plan/pending/the-program-gets-its-memory-back.md)
  ends each call that a throw leaves.
- **A test that ends its own process** with a C function such as `exit`, or with a signal such as `SIGKILL`, also ends the process of the traced run. A process that waits for it then writes a report without a call, and the
  answer has the outcome with its reason or its signal. With a program where the test passed, `first_difference` is `null`, and the `note` says that the process ended.
- A new name of a type or of a function changes no function. When a test wrote the name into a text and compares it, `first_difference` is `null` and the `note` says which name changed, such as `Point is now Label`.
- The two runs of a test have a clock each, which starts at the same time and moves with each read. The clock is no part of the comparison: the report names the first call that gives another value because of it.
- Two times of a `sleep` are no difference for the comparison. When an edit changes the time of a `sleep` and so the order of the tasks, the report can say only that the two runs differ.
