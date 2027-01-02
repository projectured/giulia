# An instance

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [runtime.md](runtime.md), [agent-tools.md](../../design/agent-tools.md)

An instance is a run process that keeps the variables of an agent between its requests, as a REPL does. An agent makes a value one time and uses
it in many requests. This document says how the process works. [agent-tools.md](../../design/agent-tools.md#the-instances) says how an agent
uses it. Only the server in the language has instances.

## The parts

```
 agent ── giulia evaluate work '…' ──> server ──> a copy of the holder of the branch
                                                      │ 1. asks the instance for the types of its variables
                                                      │ 2. compiles the request as a function
                                                      │ 3. sends the request
                                                      ▼
                                       socket file instances/work ──> the instance (giulia run-instance)
                                                                          │ fork before the code runs
                                                                          ▼
                                                                      the backup, which waits on a pipe
```

| Part | File |
| --- | --- |
| the instance: its variables, its requests, its backup | [InstanceRun.c](../../../runtime/InstanceRun.c) |
| a request as a function: its reader, its check, its blocks in memory | [Request.gl](../../../compiler/Request.gl) |
| the commands `start`, `evaluate`, `copy-instance`, `exchange-instances`, `forget`, `stop` and `instances` | [Instance.gl](../../../server/Instance.gl) |
| the command `update`: the server compares the types of both programs, and the instance looks at its values | [InstanceUpdate.gl](../../../server/InstanceUpdate.gl), [OldValue.h](../../../runtime/OldValue.h) |
| the names of the instances, their socket files and their rows, and the change of places | [Holder.gl](../../../server/Holder.gl) |
| the answers to the questions of the code, and the edits of a request | [Tools.gl](../../../server/Tools.gl) |
| the tools of an agent, which the code calls | [Program.gl](../../../tools/Program.gl) |
| the print of a value as `repr` of Julia does, from the descriptions of the types in the program table and their names beside it | [Print.c](../../../runtime/Print.c), [Printable.h](../../../runtime/Printable.h) |

## A request is a function

The compiler makes a function from the text of a request
([decision 86](../../design/architecture-decisions.md#86-a-request-of-an-instance-is-a-function)). Its arguments are the variables that the text
reads. Its result is the value of the last expression, with each variable that the text gives a value. So the compiler checks a request as it
checks each other function, before the code runs, and a request with an error changes nothing.

The answer of the compiler names the slot of the type of the value, and the code of the request reaches this slot. The instance prints the
value from the description of the type in its table, and from the name of the type beside the table. The request gives the names of the types
that its code reaches, with the long numbers of the things. The server shows the answer with the names of now, so a rename needs no new names
in the instance. A value in a place of an open type has the number of its type before it, so the print reads its description there ([decision 114](../../design/architecture-decisions.md#114-the-print-reads-a-type-in-its-description-and-the-name-of-the-type-beside-the-table)).

A request can find a field by its name in a value of an open type, such as `items[1].size`, and by a name that is a value, such as `getfield(items[1], name)`. So each request also gives the names of the fields of
each type that its code reaches ([decision 158](../../design/architecture-decisions.md#158-a-run-gets-the-names-of-the-fields-beside-its-table)). A
variable can hold a value whose struct the code of a later request does not name, and a rename can change the name of its field in between. So a
request with such a use reaches the description of each struct that a run of the store had, and it gets their names of now. It leaves out a type such as
`Box{Card}` after an edit took `Card` away, because such a type has no description.

The instance keeps the bytes of each variable with the text of its type. The copy of the holder first asks the instance for these types, and then
sends the request, on one connection. The instance takes one connection at a time. So no other request changes a variable between the question
and the request, and a second request waits for the first one.

A request holds no definition. A new function or struct goes into the branch with `set`, and `update` gives it to the instance.

## What a request prints

The field `output` of the answer has the text of each `print` and `println` of the request, also of the functions that it calls:

```json
{"outcome": "passed", "output": "line 1\nline 2\n", "value": "2", …}
```

- **The field `error_output`** has the text for the standard error output in the same way. The answer does not say in which order the two texts came.
- **A request that prints nothing** has no field `output`.
- **A request that stops, crashes or runs too long** has the field too. The instance keeps the text in memory that it shares with its backup, so the backup sends it
  when the process of the request ended.
- **The bound** is that of a value: a text of more than 10,000 bytes shows its first 5,000 bytes, ` ⋯ n bytes ⋯ ` and its last 4,950 bytes.
- **The text is that of the program.** No name in it gets another form, and a byte that starts no UTF-8 character becomes U+FFFD, because the answer is JSON.
- **A test shows its output in a request,** such as `giulia evaluate work 'test_steps()'`. The answers of `set` and `test` do not show it, because a kept result has none.

## A request takes effect completely, or not at all

Before the code runs, the instance makes a copy of itself, the *backup*, which waits on a pipe
([decision 37](../../design/architecture-decisions.md#37-the-code-of-a-request-runs-in-the-instance-and-a-copy-is-the-backup)).

| What happens | What the instance does | What the backup does |
| --- | --- | --- |
| the code ends well | writes `d` into the pipe, waits for the end of the backup, and answers | ends |
| the code fails: an error, a limit, a full stack | writes `f` with the outcome, the time and the fault into the pipe, and ends | is the instance now, with the variables from before the request, and answers that the request failed |
| the instance dies | nothing | sees that the pipe closed, is the instance now, and answers that the instance crashed, with [the reason](#the-reason-of-a-crash) |
| the agent leaves during the code | nothing | sees that the connection closed, ends the instance, and is the instance now |

So each request gets one answer. A death after `d` loses the instance with no answer.

### The reason of a crash

The backup is a child of the instance, so the system does not tell it how the instance ended. It compares two counts of the file `memory.events` of its control group: how many processes the system
ended there for a full memory, at the start of the request and at the end. The field `reason` of the answer says only what these counts show:

| `reason` | When |
| --- | --- |
| `the memory was full, so the system ended the process of the request` | The count grew. The variables are those from before the request. Give the server more memory, or make the request smaller. |
| `a signal or a C function ended the process of the request` | The count is the same, or the system has no such count. The system says nothing more, so the answer names no cause. |

The count is that of the whole group. When the system ends another process of the group for a full memory in the same request, a crash with another cause gets the first reason too.

The fault holds the calls that waited, so the answer of a request that failed has them in the field `calls`, as the answer of a test ([runtime.md](runtime.md#the-calls-that-waited)).
A request whose value comes from `catch_backtrace()` has the calls of this value there, because its print is only `Base.Backtrace()`:

```text
get_calls(1)     {"outcome": "passed", "value": "Base.Backtrace()", …, "calls": [{"method": "count_down(Int)", "expression": "error(\"the end\")"}, …]}
```

`showerror` writes the same calls into a text, with the names of the methods. Such a value names a call by the method and by its place in the method. So after an update of the instance that changes this method, a value from before can show another expression.

While the code of a request runs, the instance tells the system to write no report of a crash (`prctl` with `PR_SET_DUMPABLE`). The system
closes the pipe only after it wrote the report, and on many systems this takes seconds. In this time, other processes of the user can not read
the instance in `/proc`. Between two requests they can.

A backup that takes the place of the instance has no parent in the server, because its parent ended. The system gives it another parent. It keeps
the control socket of the instance, so it ends with the server as the instance does, also after a `kill -9` of the server.

`giulia start <branch> <name> --no-backup` makes an instance without the copy. It is for many short requests in a large instance, and for a C
library with threads of its own. After a failure, its variables can be changed in part, and the answer says so in the field `note`. A crash ends
such an instance with all its variables.

`giulia start <branch> <name> --safety <level>` makes an instance whose code has the checks of the conditions of this safety level
([decision 113](../../design/architecture-decisions.md#113-a-request-runs-at-its-safety-level)). The instance keeps the level as a number of its start
message and of its state, so each `evaluate` and `update` compiles at this level, and `instances` shows it in the field `safety`.

## The tasks of a request

A request ends with its first task. When another task of it can still run or wait then, the request fails, and the reason has the number of these tasks:

```text
push!(tasks, @async sleep(60))     {"outcome": "stopped", "reason": "1 task of the request did not end", …}
```

- **Why:** a task between two requests has no process that runs it, and a variable could hold a task that never ends. So a request waits for its tasks, and calls `close(timer)` for a timer with an interval.
  Tasks that run between the requests are step 6 of [the plan of the tasks](../../../plan/pending/a-program-has-tasks-files-and-processes.md#10-background-tasks-in-an-instance).
- **A task that nobody can wake** does not count. When a task did not end, the instance searches its memory, and such a task goes away.
- **A task that no request started,** such as the value of `Task(f)`, stays in a variable, and a later request can start it. An update treats its function as each other closure. With scoped values of a `with`, it
  counts as a task that did not end, because its values are those of the request.
- **Without a backup,** a value that the failed request changed can hold such a task. Its `state` is then `:failed`, and its `exception` is `InterruptException()`.
- **The task of the request** itself, which `current_task()` gives, is `:done` in the next request.

## Where a request differs from the REPL of Julia

The comparison `instances` runs each request also in Julia, with the rules of the REPL, and compares the variables and the value. The first
eight differences come from the rules of the language, and the last two from the bounds of an answer
([decision 124](../../design/architecture-decisions.md#124-the-answer-of-a-request-shows-at-most-10000-bytes-of-the-print-of-its-value)):

| Case | The REPL of Julia | An instance |
| --- | --- | --- |
| the last statement is a call that gives no value, as `push!(a, 1)`, a call of a function without `return`, also with a list as in `draw(points...)`, or a call `cell.compute(1)` whose function the run finds and which gives none | shows the value of the call | gives no value |
| the request assigns a variable in a loop, and at its top level only in a branch of an `if` that did not run, before or after the loop | makes the variable of the loop local to the loop, because no global of the name exists when the loop starts, so the variable does not stay | keeps the variable, because the request is a function and the variable belongs to it, as in a function of Julia |
| a closure uses a variable of the instance, as `add = x::Int -> x + limit` | reads the variable again in each call, because it is a global | keeps the value that the variable has when the request makes the closure, as in a function of Julia |
| a closure assigns a variable of the instance, as `total = total + value` in a `do` block | makes a variable of the closure, and stops at the read of it | changes the variable, as in a function of Julia |
| a `let` of the request assigns a variable of the instance, as `let` … `total = 5` … `end` | makes a variable of the `let`, and the global keeps its value | changes the variable, as in a function of Julia |
| the request has a `local` outside of a `let`, a loop, a `try` and a closure | makes a variable that ends with the statement around it | refuses the request, because each variable of the request belongs to the instance |
| the text of an error has bytes that start no UTF-8 character | keeps the bytes | writes U+FFFD for each such byte, because the answer is JSON |
| the last value is `nothing`, and its type is open, such as `Union{Nothing,Mark}` | shows nothing | shows `nothing` and the type, because the agent asked which value it is |
| the print of the value has more than 10,000 bytes | shows the whole print, and on its screen only the start and the end of a long text | shows the first 5,000 bytes of the print, ` ⋯ n bytes ⋯ ` and the last 4,950 bytes, with whole UTF-8 characters |
| the print of the value does not end in the time of the request | prints until Ctrl-C | stops the request with `time_over`, and the request takes no effect |

The comparison prints at most 20 MB of a value in Julia, because Julia prints about 10 MB in a second and the instance about 240 MB. A longer print
is compared by its start, and the instance can stop it with `time_over`. The comparison counts such requests as `long_prints`.

The first difference changes no program: the checker refuses each use of a value of a call that gives no value, and the run stops at such a use when only the run finds the function. For a vector `a` of `Int`,
`b = push!(a, 1)` gives the error "push!(Vector{Int}, Int) gives no value". The second difference gives the agent one more variable, which
`forget` removes.

## The memory

The instance keeps its region of memory between its requests ([memory.md](memory.md)). A value lives while a variable reaches it:
before each run, the instance gives the bytes of all variables to the search for free memory, which reads them as it reads the words of the
stack. `forget` removes a variable, and the next search frees the pages that no other variable reaches.

## An update

`giulia update <name>` gives the instance the newest program of its branch. `giulia update <name> --branch <branch>` gives it the newest program of another
branch, and the instance belongs to this branch from then on. An update changes no value:

1. The copy of the holder asks the instance for its program, for the types of its variables, and for the types in its table. When the branch has no newer program, the
   answer has an empty list `changed`.
2. The server compares each of these types in both programs. When no value of a type can stay, or a type holds such a value in its own memory, the request `update` names it with its kind. The request also has
   the description of the type of each variable, because a value that lies in a variable has no number of its type before it.
3. The instance runs a search and looks at each value that is left ([OldValue.h](../../../runtime/OldValue.h)). When one can not stay, the update is refused and
   changes nothing. Without such a type, there is no search.
4. Else the instance takes the number of the new program, its branch, and the entry of each type of the instance that has another description now, for
   example because a struct has another supertype. The next request uses the new code. An `isa` reads the supertypes in the description, also when
   the request does not name the struct of the value. A type as a value, such as `type = Point`, names the new struct from then on.
   The server compares the place of the description that the instance has with the place of the one in the newer program. The one of the instance can be older than its program: a type whose call has an
   error keeps its description until an update in which the call can run.
5. When the branch is another one, the variable `program` gets the new branch, in a request on the same connection. The instance also tells the server the
   new branch on its control socket, so the next requests go to the holder of this branch.

Steps 3 and 4 are one request, so no other one makes a value between them.

**The value of a computed constant** goes away at an update when its computation can reach changed code: a function, another constant, a method that a call of the run can select now, or the shown name of a
type. The next use computes it again. The instance says in step 1 which constants have a value, and the server names those to forget in step 3
(`list_old_constants` of [InstanceUpdate.gl](../../../server/InstanceUpdate.gl)). An object of the old value that a variable holds stays as it is, so `names === NAMES` can be `false` after an update. A type inside of
such an object counts as each other value of a variable, also in the answer of a refused update.

**These values can not stay:**

- a value of a struct that is gone, or whose fields or word `mutable` changed;
- a value of a struct that can have [an empty field](../compiler/language.md#a-field-without-a-value) that each `new` of the newer program fills, because the new code
  reads this field without a check;
- a function that the newer program does not have;
- **a closure** by this rule. A closure has only its number in the text of its method, so the update compares the closures of both programs. A closure is an old value
  when its method is gone, when it uses other variables, when its text now has another number, as after a new closure before
  it, or when its number now belongs to a closure that had another number before. When its text is gone and the text at its number is new, the closure is
  still the same one as long as its method has as many closures as before and no other closure of the method changed: its variables stay, and it
  runs the new code. When two closures changed together, nothing says which new closure is which old one, so both are old values. An update after the
  change of each one has no such doubt. An edit of a closure inside of another one changes only the inner one, and the inner one is an old value when the one
  around it is. When the method has type parameters, and an edit changes its `where` or the types of its arguments, each closure of the method is
  an old value, because a closure has its types in the order of the `where` and not their names;
- a value in a place that can not hold it any more: a `Box` in a field `shape::Shape`, when the edit took `Box` away from `Shape`. The same `Box` in a place of `Any` stays;
- an array, a tuple or a struct in braces whose type names a type that is gone, also when it holds nothing old: `Row[]` or `Box{Row}(1)`. The same is true for
  a closure whose method has a type parameter: `() -> T` can give the type `Row` as long as the closure lives. A variable of the type `Union{Nothing,Shape}` can not stay
  without `Shape`, also when its value is `nothing`;
- an empty array of a struct that changed, when its elements lie in the array, such as `Point[]`: its memory has the size of the old struct.

An address of C, such as `Ptr{Point}`, always stays. A value that only a `WeakRef` names does not count.

**The answer of a refused update** says for each type how many old values it has, and where the first ones are:

```json
{"instance": "work", "branch": "main", "update": "refused", "program": 6, "newest": 8, "old_values": [
  {"struct": "Row", "count": 3, "places": ["table.rows[1]"]}]}
```

- A place starts at a variable, and each part is a field, an index, or a variable of a closure: `cells[1].compute.scale`. The nearest places come first.
- A type has at most 10 places. Places that differ only in the index of an array are one place, so `table.rows[2]` is not in the list.
- `an address that C keeps: Table.row` is a value that no variable reaches ([memory.md](memory.md)). `a word of count: Row` is a dead value that the search keeps, because a
  number in the variable `count` looks like its address. A search also keeps the dead value that lies right before a value. `forget` of the variable frees it.
- A place with more than 40 parts has a gap in its middle: ` ⋯ 61 parts ⋯ `.

An old value that is a closure of such a pair has the field `reason` too, with the number of the other closure and the way out.

A method with an error has no closures to compare. So when a value of its closures lives, the update is refused with this reason: `the update can not compare closure 1 of
make_cells(Scale, Int), because make_cells(Scale, Int) has an error`.

After a `set`, each answer of `evaluate` has the field `newer`, with the newest program of the branch and the functions that it changed.

**A function that a variable holds** always has the code of the program of now. The request `cell.compute(4)` does not say which function the field
holds, so the instance keeps a list of the types that a variable can hold in a place of an open type: the types of functions and the structs of the program that
the code of its requests reached. Its state has this list. The server names the new ones with each request: those that a variable of the request, or a value that it
gives back, can hold. When a variable of a request can hold a function, the request also brings the code of these functions, which costs nothing for each other
request. A request is refused when one of these functions has an error: `a variable of the request can hold typeof(triple), and triple(Int) has an error`.

**A function with an error** stops each request whose code reaches it, also through other functions, or through a struct whose call has the error. The answer names
the definition: `the request can not run, because compute_total(Vector{Item}) has an error`. The variables stay as they are, and other requests run.
This also holds for a method with type parameters when only the values of the request need its code: the program can call `weigh(box::Box{T})` with a `Box{Int}` only, and the request with a `Box{String}`.

**A struct with a method of its call** ([language.md](../compiler/language.md#a-struct-that-is-a-function)) is a function too. So a request that can hold the struct in such a place brings the description of the struct, with the
calls that the program of now has. The first method of a struct that a variable holds already works after the next update, and a method that is gone throws a
`MethodError`. The state of the instance says for each struct of its list whether the description in the process has calls. A struct that has none, there and in the
program of now, brings nothing.

**A type that a variable holds**, such as `types = [Label, Size]`, has the constructors of the program of now too. The code of the request that made the value names the type, or it takes the
type of a value. So the server knows each type that can stay in a variable, and its list in the state of the instance has the blocks of the constructors of these types too. A later request
brings these blocks only when its code calls a value that can be a type, and when one of its variables can hold a type.

## A closure in a request

The code of a request can have closures and local functions, as the body of a function can:

```
giulia evaluate a 'keep((x::Int) -> x > limit, values)'
giulia evaluate a 'add = (x::Int) -> x + limit'
giulia evaluate a 'add(1)'
```

A variable can keep such a closure. A local function, `function grow(x::Int) … end`, is a variable of the instance, and a later request can define it again. The
type of the closure holds the text of its request and the types of the variables that the request uses, so each later request can make the code of the closure
again, also after an update. An answer shows the type as `closure 1 of a request`.

- **A closure keeps values.** It keeps the value that a variable has when the request makes the closure. The next request can change the variable, and the closure
  still has the old value.
- **A shared variable** is one that the closure or the request changes after the closure was made. It lies in a box, which stays with the closure. The variable of the
  instance gets the value that is in the box at the end of the request. Later calls of the closure change the box and not the variable.
- **An update** is refused when a variable can hold a closure of a request whose text has an error in the newer program, for example because it calls a function that is gone.

## A copy

`giulia copy-instance <name> <new name>` makes a copy of an instance with all its variables: in 10 ms with 15 MB of values, and in 140 ms with 308 MB
([decision 125](../../design/architecture-decisions.md#125-a-copy-of-an-instance-is-an-instance)). The copy is an instance: `evaluate`, `update`, `forget`,
`stop` and `copy-instance` work on it as on each other one. So an agent can try an edit on the values of now, or run five versions of a program on
one table that took long to make:

```
giulia copy-instance work try                            all variables of `work`, with the same program
giulia update try --branch faster                        the program of another branch
giulia evaluate try 'sum_column(table, 2)'               `work` does not change
giulia stop try
```

```
 the copy of the holder                          work                                 try
 asks the server for the socket file
 instances/try and for a row
 ── copy, "try", with two files ──────────────> fork ─────────────────────────────> takes the two files
                                                takes its next connection            searches its memory
 <────────────────────────────────────────────────────────────────────────────────── 0 and its process
```

- **What the copy has:** the variables, their values, the program with its table, the branch, the safety level, and the backup before each request. Both
  processes share each page of memory until one of them writes into it.
- **What it gets new:** its name, its socket file, its control socket, its age, and the name of the instance that it is a copy of.
- **The instance does not wait** for the copy. It takes its next request right after the `fork`.
- **The copy searches its memory first,** and gives back each page without a live value. The instance writes into its own pages from then on, so
  each page that the copy keeps can cost the machine a page. A search moves no value out of a page, so a page with one live value stays.
- **The server knows the copy by its pair of sockets,** and not by its process, because the instance is the parent of the copy. When each process with the
  other end closed it, the server deletes the socket file. So a copy that never started, or an agent that left, leaves nothing behind.
- **A copy lives until `giulia stop`,** and has no pause of one hour. It also ends with its branch and with the server. The end of the instance does not
  reach it.
- **A copy is refused** when the machine has less free memory (`MemAvailable`) than the process of the instance uses (`Rss`), because the copy can need
  this much in time. The variable `GIULIA_COPY_RESERVE` of the server names megabytes that must stay free besides.
- **`giulia instances`** shows for a copy `copy_of`, the name of the instance that it is a copy of, and `own_memory`, the bytes that the copy does not share.

| Who dies | What is left |
| --- | --- |
| the copy, before it takes requests | the instance as it was. The answer says that there is no copy |
| the instance, before the `fork` | nothing, as at each death of an instance between two requests |
| the instance, after the `fork` | a whole copy, with all variables |

## A change of places

`giulia exchange-instances <name> <copy>` lets an instance and a copy of it change places
([decision 132](../../design/architecture-decisions.md#132-the-server-changes-the-places-of-two-instances-in-one-step)). Each process keeps its variables, its
program and its branch, and gets the name of the other one. So an agent can go back to the state from before an update, and the newer state stays as the
copy:

```
giulia copy-instance work before                         the way back
giulia update work                                       … and the result is wrong
giulia exchange-instances work before                    in 1 ms: `work` has the values from before the update
giulia evaluate before 'table.rows'                      the newer values, which the agent can bring over as text
giulia stop before
```

`--before <code>` runs code in the instance, and then `--then <code>` runs code in the copy. The answer has the answer of each code, as `evaluate` gives it.

1. The request takes both instances, in the order of their names. So other requests wait, and two changes of places never wait for each other.
2. It asks the server whether the two can change places. One of them must be a copy of the other one, directly or through other copies.
3. The code of `--before` runs, and then the code of `--then`. A code that fails ends the command, and no name changed. The code can not change the program.
4. The request asks the server to change the places. The server does it in one step, before it reads another message: it exchanges the names of the two socket
   files with one operation of the system (`renameat2` with `RENAME_EXCHANGE`), tells each instance its new place on the control socket, and changes the
   two rows. An instance reads such a message before its next request.

- **A place** is a name, the instance that it is a copy of, and the pause of one hour, which a copy does not have. The row of the server is the place, and the
  process goes from one row to the other one. So the process that was the copy has the pause after the change, and `copy_of` stays right for each
  other copy.
- **A request that waits** for an instance during the change goes to the process that has the name after it. The state of an instance has its name, and a request
  that finds another name connects again.
- **An instance that ended** can also give its place: `exchange-instances work before` gives the copy the name `work`, and no instance has the name `before`
  then. For this, the row of an instance that ended stays while a copy of it lives. A new instance with the same name is another one, and the copy can not
  take its place.
- **The branch does not change.** When the branch has a newer program than the process that has the name now, the next answer says so in the field `newer`.

| What happens | What is left |
| --- | --- |
| the code of `--before` or of `--then` fails | the names as they were, and no change of the code that failed. What the code of `--before` did before a fault in `--then` stays |
| the code of `--then` fails, and the instance ended | the copy has the place of the instance, and the answer has the fault, so a request can correct the values |
| the agent leaves before the server reads the request to change | the names as they were. The code that ran before stays, so an agent looks at the values before it gives the command again |
| the agent leaves after it | the change |
| one of the two processes dies | the other one, with the name that it has in the row of the server. The copy can then take the place of the instance |

## Code that reads and changes the program

An instance runs a merge of the program of its branch with the program of the tools, and its variable `program` names its branch
([agent-tools.md](../../design/agent-tools.md#code-that-changes-the-program)). A tool sends a *question*, the words of a command such as
`uses main sum_column --all`, on the connection of the request:

```
 code ── find_callers(program, "sum_column") ── ccall giulia_send_question ──> the copy of the holder
                                                                                   │ a read: a fork of the copy answers
                                                                                   │ an edit: the copy makes it in its memory
 code <── the JSON of the answer ── ccall giulia_read_answer <────────────────────┘
```

A question is `-2` in the place of the outcome, with the text. Its answer is `1` when the command was good or `0`, then `1` when the request has an
edit now or `0`, then the text. A command that the server refuses is an error of the code.

The edits of a request take effect only after its code ended well. So the end of a request with an edit has one more step, the *word* of the copy
of the holder:

| What happens | What the instance does | What the backup does |
| --- | --- | --- |
| the code ends well | writes `w` into the pipe, answers, and waits for the word | waits for `d` or `f` |
| the copy stored the edit, and says `KEEP` | writes `d` into the pipe, waits for the end of the backup, and answers `1` | ends |
| the edit is refused, and the copy says `DROP` | writes `f` with the reason `the edit of the request did not take effect`, and ends | is the instance now, with the variables from before the request, and answers that the request failed |
| the copy has a fault before the edit is stored, and says `DROP` | as for an edit that is refused | as for an edit that is refused |
| the copy of the holder dies before its word | ends | sees that the connection closed, and ends |
| the instance dies after `w` | nothing | sees that the pipe closed, and ends |

From `w` on, the edit can be stored. Nobody knows then whether it took effect, so a death before the word ends the instance with its backup.
An instance with `--no-backup` answers `0` to `DROP`, and keeps the variables that the request changed.

## The bounds

| Bound | Value |
| --- | --- |
| the name of an instance | 1 to 64 letters, digits, `-` and `_` |
| the memory | one region with at most 4 GB |
| the processor time of a request, with the print of its value | 10 s, or 1 to 3600 s with `evaluate --time` |
| the value in an answer | the whole print up to 10,000 bytes; else its first 5,000 bytes, ` ⋯ n bytes ⋯ ` and its last 4,950 bytes. The server cuts the print after it shows the names of now |
| the output in an answer | as the value |
| the print that the instance sends | its first and its last 55,022 bytes, with the long numbers of things, and how often it wrote each name of a type |
| requests that wait for one instance | 8 connections |
| the life | until `stop`, until the branch is deleted, until the server stops, or one hour after the last request (`GIULIA_INSTANCE_PAUSE`). A copy has no such hour |
| the memory for a copy | the free memory of the machine is at least the memory of the process of the instance, with `GIULIA_COPY_RESERVE` megabytes besides |
| the answer of `instances` | waits 200 ms for each instance; one that runs a request shows `"busy": true` |

The store keeps nothing of an instance. Its socket file is `instances/<name>` in the folder of the store. The server makes this file in one step with the row of
the instance in its table, and the instance gets the open socket. The server deletes the file when the last process of the instance ended, and it deletes all
of these files when it starts. So each file has a row at each time, also when the agent of a `start` or of a copy leaves in the middle.

## The tests

| Test | What it checks |
| --- | --- |
| [RequestTest.gl](../../../test/RequestTest.gl) | a request as a function: the variables that it reads and gives, their types, its layout, and its errors. The kind `types` of [comparison/](../../../comparison/compare.jl) compares the types with stock Julia |
| [RequestTest.jl](../../../test/RequestTest.jl) | LLVM compiles the code of each request |
| [InstanceTest.jl](../../../test/InstanceTest.jl) | the run process alone: the variables, the backup and the copy at each of the 24 test points, the searches, the update, the questions and the word |
| [OldValueTest.jl](../../../test/OldValueTest.jl) | the check before an update in the run process alone, for each place where a value can be, also in the middle of a run, and with random graphs |
| [InstanceCommandTest.jl](../../../test/InstanceCommandTest.jl) | the commands through the server in the language |
| [InstanceComparisonTest.jl](../../../test/InstanceComparisonTest.jl) | a small round of the comparison `instances`: random requests with edits, crashes and kills, against the REPL of Julia |

A build of `giulia` with `-DTEST_POINTS` stops the instance at the points that the variable `GIULIA_TEST_POINTS` names, as a kill from outside does.

## Limits of today

- The code of a request can send only the commands that read or change the program of a branch, and it changes only the branch of its instance.
- As long as an instance lives, the code file of the store keeps the code that `collect` deleted
  ([decision 213](../../design/architecture-decisions.md#213-collect-keeps-the-code-file-while-an-instance-lives)). Stop an instance that nobody needs.
- A value of a struct that changed refuses an update. The agent saves what it needs in numbers and texts, forgets the variable, and makes the value again.
  [A plan](../../../plan/pending/a-live-program-takes-a-changed-struct.md) converts such values.
- The server keeps a row of 344 bytes for each instance that ended while a copy of it lives, or a copy of this copy.
- An instance has one thread. A task of a request ends with its request, because an instance has no background tasks
  ([decision 60](../../design/architecture-decisions.md#60-an-instance-keeps-its-background-tasks) is planned).
- When the copy of the holder dies after its word `KEEP`, the edit is in the branch, but the answer of the request is lost. The agent gets "a
  fault in the server: the process of the request ended with …". The number of the program in `show` tells whether the edit took effect.
