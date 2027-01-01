# A program knows the exceptions of its `catch` blocks

> **Status (2027-01-01):** approved by the user as decision 401: "yes, add current_exceptions as in Julia", in the way of [section 3](#3-the-way). No step started. The work starts after the conversion of ProjecturEd in one round. It is fault 616.

## 1. The problem

`current_exceptions()` is missing. Only the text of a `catch` knows its exception, as `catch e`, `rethrow()` and `catch_backtrace()`. A function that this text calls has no way to ask for it:

```julia
function describe_problem()::String
    return sprint(showerror, current_exceptions())    # Giulia: `current_exceptions` is not in the program
end

try
    error("no row 3")
catch
    println(describe_problem())
end
```

The package HTTP writes its log in this way. Its function `current_exceptions_to_string` asks for the exceptions, and a server, a client and a web socket call it at 11 places, each in a `catch`. In the 137 packages that ProjecturEd can load, `current_exceptions(` stands at 6 places: 2 in HTTP, 2 in Compat and
2 in ExceptionUnwrapping. The source of ProjecturEd has none. The converter replaces `current_exceptions_to_string` by a text that says that the log does not have the exception. This is a text by hand, and it goes away with this plan.

## 2. What Julia does

Each task has a list of exceptions, and the newest is the last one. A run of stock Julia gave these lists:

| the program | the list |
| --- | --- |
| outside of each `catch`, and after the end of one | nothing |
| in a `catch` in the `catch` of `A` that takes `B` | `A`, `B`, and after its end `A` |
| `error("B")` in the `catch` of `A`, and an outer `catch` takes it | `A`, `B` |
| `rethrow()` in the `catch` of `A`, and an outer `catch` takes it | `A` |
| `throw(e)` in the `catch` of `A`, and an outer `catch` takes it | `A`, `A` |
| a `finally` while `A` leaves the `try` | `A` |
| `continue`, `break` or `return` in a `catch` | nothing after it |
| a task that starts in a `catch` | nothing, because it has a list of its own |
| a task that failed with `B` in the `catch` of `A`, as `current_exceptions(task)` | `A`, `B` |

So an exception that leaves a `catch` keeps the older one. This is how the text of an error can name its first cause, after the words `caused by:`.

## 3. The way

- **The run process keeps the list in each task:** the exceptions and the calls that waited at their throw. The search for garbage reads it.
- **A throw that a `catch` or a `finally` takes adds one entry.** A `rethrow()` adds none, because its exception is the last entry.
- **Each `try` keeps the count of the entries at its start in its frame.** Each way out of its `catch` but a throw sets the list back to this count: the end, a `return`, a `break` and a `continue`. A throw leaves the list as it is, which gives the third row of the table.
- **A task that fails keeps its list,** for `current_exceptions(task)` and for the text of a `TaskFailedException`.
- **The library gets** `ExceptionStack`, a list of `(exception, backtrace)`, with `current_exceptions(; backtrace)`, `current_exceptions(task; backtrace)`, `showerror` and `show`, as in Julia.

An alternative gives the exception of a `catch` to each function that can come to `current_exceptions()` as a hidden argument. Programs without this call pay nothing. But an edit that adds one such call changes the code of each caller, and a call through a closure or a value of an open type needs the argument always.
It does not fit an edit that compiles only what it changes.

## 4. What stays different from Julia

- The text of the calls: a list in Giulia has the methods of the program, and a list in Julia also has the functions of its start and the place of each call in a file. This difference exists already for `showerror(io, exception, catch_backtrace())`.
- `backtrace` has the closed value of `catch_backtrace()`, and Julia has a list of `StackFrame`. A program can print it, and it can not read its parts.

## 5. The price

These numbers are estimates. Nothing was built or measured.

| | |
| --- | --- |
| text | about 300 lines: 120 in the run process and in the writer of the machine code, 80 in the library, 100 tests and documents |
| machine code | about 2 more instructions for each `try` that throws nothing, and about 8 for each `catch` that runs |
| memory | 16 bytes for each exception that a `catch` holds, until the end of this `catch` |
| seed | a new one, because the code of each `try` changes |

The source of ProjecturEd has about 350 `try`, of which about 60 have a `finally`. So the cost in the editor is small. A `try` in a hot loop pays most. The step needs a measure of a loop with an empty `try` before and after.

## 6. The steps

1. The list in the run process, the count in each `try`, and the nine rows of the table in [section 2](#2-what-julia-does) as tests. A measure of the loop with a `try`, and of an edit.
2. The functions of the library and their texts, with a comparison against stock Julia without the lines of the calls.
3. The text of `TaskFailedException` uses the list of its task. The converter leaves out its text by hand for `current_exceptions_to_string`.
