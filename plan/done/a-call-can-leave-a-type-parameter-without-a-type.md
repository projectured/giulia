# A call can leave a type parameter without a type

**State:** the user decided for way B, "as in Julia", on 2027-01-01 (question 33). It is [decision 381](../../documentation/design/architecture-decisions.md#381-a-call-can-leave-a-type-parameter-without-a-type).
The code, the tests and the documents are complete.

## The problem

```julia
get_key_type(pairs::Pair{K,V}...) where {K, V} = K
```

Giulia refuses the method: "a call can leave K without a type, and this place uses it". Julia takes it: `get_key_type("a" => 1)` is `String`, and `get_key_type()` throws
``UndefVarError: `K` not defined in static parameter matching``. `OrderedDict`, `JSON.Object` and `DefaultDict` have this form.

## The proposal

The edit gives a warning, as decision 371 does for a variable without a value. Only the use of `K` in the run throws the `UndefVarError` of Julia, and a `catch` takes it.
`Holder(nothing)` for a field `value::Union{Nothing,T}` follows the same rule, so decision 308 has one rule and no exception.

## What exists already

- A call that leaves `K` without a type has an exact code of its own, because `@isdefined(K)` needs it.
- An exact code has no errors. Each error becomes a stop at its place ([Stop.gl](../../compiler/Stop.gl)). A use of `K` is such a stop today (`STOP_NOT_YET`), which no `catch` takes.
- The `UndefVarError` with `:static_parameter` and its text exist (`ShowErrorTest`).

## The steps

- [x] **The edit.** `check_general_method` in [GeneralCheck.gl](../../compiler/GeneralCheck.gl) gives the warning in the place of the error. The case "the value of a keyword gives K no type in the language yet" stays an error,
      because Julia gives `K` a type there.
- [x] **Exact code.** `STOP_PARAMETER` is a new kind of stop in `Stop.gl`. `make_error_stop` looks first for a lost type parameter in the stopped node, and `write_stop!` writes `FAULT_VARIABLE` with the name and the scope.
      The stop keeps the parts of the node that run before the use, as the table below says.
- [x] **Two places of their own.** `place_parameter_stops!` puts the use of a result type before the first statement. `ClosureCheck.gl` makes a closure that names `K` a stop at the place where the method makes it.
- [x] **General code.** `list_unsure_types` and `write_type_checks!` in [MadeType.gl](../../compiler/MadeType.gl) test the word before a use, only for a type parameter that a call can leave without a type. The test comes before the values of `K[f()]` and of
      `Vector{K}(undef, f())` (`write_first_checks!`), and a typed rule keeps the values of its loop first (`make_pushed_steps!`). `Val.gl` needs no change.
- [x] **The facts.** `Summary.gl` has `throws(UndefVarError)`.
- [x] **The run.** In [Machine.c](../../runtime/Machine.c) the second number 1 of `FAULT_VARIABLE` is the scope `:static_parameter`.
- [x] **`Holder(nothing)`** becomes a stop in `find_called_type!` of `Checker.gl`, and the edit gives the warning.
- [x] **The tests.** `TypeParameterListTest` compares the uses with stock Julia, in exact code and in general code, and `LateReadTest` has the warnings. The five old rows expect the warning in the place of the refusal.
- [x] **The guide:** the rows of `language.md`, the sentence in decision 308, and decision 381.
- [x] **The cost:** `exact` against the source without the change, in the section below.

## What stock Julia does

| the use | what runs before the exception |
| --- | --- |
| `string(f(), K, g())` | `f()`, and not `g()` |
| `f()::K`, `f() isa K`, `x::K = f()`, `K[f()...]` | `f()` |
| `K[f()]`, `Dict{K,V}(f())` | nothing |
| `Dict{V,K}()` | nothing, and the exception names `V` |
| a result type `::K` | nothing, also no statement of the body |
| a closure that names `K` | all before the closure. The exception comes when the method makes the closure, also when nobody calls it, and also when it has only `@isdefined(K)` |
| `@isdefined(K) ? K : "none"`, or a path without `K` | no exception |
| `catch problem` | `(problem.var, problem.scope)` is `(:K, :static_parameter)` |

## The cost

- **A right call pays nothing in exact code,** because the stop comes only into the code of a call that leaves `K` without a type.
- **A general code pays one comparison of a word with 0** for each use of such a `K`. LLVM can remove it behind `if @isdefined(K)`.
- **An executable** gets a few instructions in the run for the second scope. Only a general code with `@isdefined(K)` can get more, because all other programs with such a use are refused today.
- **`@isdefined(K)`** does not change.

`exact` measured the source with the change against the source without it on 2027-01-01. 126 rows have a count. The rows with the largest loss are:

| Row | Without | With | |
| --- | --- | --- | --- |
| from an edit of an older program to its results, 20 edits by others, instructions | 153.4 M | 159.1 M | +3.66 % |
| `set` of one small function in the branch with the library, instructions | 5.09 M | 5.17 M | +1.59 % |
| a new test that calls one of 200 types, after a start of the server, instructions | 1,907.5 M | 1,929.5 M | +1.15 % |
| `merge` of `startswith` of the library with all that it uses into an empty branch, instructions | 19,170 M | 19,362 M | +1.00 % |
| `load` of the library into an empty store, instructions | 20,949 M | 21,078 M | +0.62 % |
| the compiler as a file compiles its source, instructions | 18,723 M | 18,814 M | +0.49 % |
| the size of the compiler as a file, bytes | 4,808,097 | 4,820,513 | +0.26 % |

The same edit of an older program with 1 edit by others has 159.2 M without the change and 153.1 M with it, which is 3.80 % less. So both rows have the two values 153 M and 159 M, and the first row is no clear loss.
The measure with the change also had the code of fault 708, which is not in the source now.

## A limit that stays

A call with a list whose count only the run knows, such as `get_key_type(items...)`, is "not in the language yet" for a method with a type parameter. So the question of an empty list in the run does not come up.
