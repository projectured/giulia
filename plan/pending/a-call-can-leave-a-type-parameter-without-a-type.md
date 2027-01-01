# A call can leave a type parameter without a type

**State:** a price, found by reading only on 2027-01-01. Nothing is built. It waits for the word of the user (question 33), because it changes
[decision 308](../../documentation/design/architecture-decisions.md#308-a-number-is-a-part-of-the-type-of-a-struct-and-the-definitions-say-what-a-type-parameter-stands-for).
The new decision gets its number after a yes.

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

- [ ] **The edit,** about 10 lines. `check_general_method` in [GeneralCheck.gl](../../compiler/GeneralCheck.gl) adds a warning in the place of the error. The case "the value of a keyword gives K no type in the language yet"
      of `describe_lost_parameter` stays an error, because Julia gives `K` a type there.
- [ ] **Exact code,** about 30 lines in `Stop.gl`. A new kind of stop beside `STOP_FIELD`: `make_error_stop` finds a lost type parameter in the stopped node, and `write_stop!` writes `FAULT_VARIABLE` with the name and the scope.
- [ ] **Two places of their own,** about 15 lines in [Checker.gl](../../compiler/Checker.gl): a result type `::K` stops before the first statement, and a closure that names `K` stops where the method makes it.
- [ ] **General code,** about 15 lines in `write_type_number!` of [MadeType.gl](../../compiler/MadeType.gl) and in [Val.gl](../../compiler/Val.gl): a test of the word with `write_has_type!` before the use, only for a type parameter that a call can leave
      without a type (`is_always_found`).
- [ ] **The facts,** about 5 lines in `Summary.gl`: `throws(UndefVarError)`.
- [ ] **The run,** about 10 lines in [Machine.c](../../runtime/Machine.c): `FAULT_VARIABLE` has the scope `:static_parameter` beside `:local` (the text, `make_exception`, and the way back from a thrown exception to the fault).
- [ ] **`Holder(nothing)`,** about 10 lines at `find_lost_name` in `Checker.gl`.
- [ ] **The tests.** Five rows expect the refusal now: BinderTest, GeneralAnswerServerTest, CheckerTest.gl, ListArgumentTest and LateReadTest. About 60 new lines compare the cases below with stock Julia.
- [ ] **The guide:** three rows of `language.md`, the sentence in decision 308, and the new decision.

## What stock Julia does

| the use | what runs before the exception |
| --- | --- |
| `string(f(), K, g())` | `f()`, and not `g()` |
| `f()::K`, `f() isa K`, `x::K = f()` | `f()` |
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

## Not sure

Whether an open call without a pair, such as `get_key_type(items...)` with an empty list that only the run knows, comes to the general code with the word 0. The same with `Union{Nothing,Vector{T}}` works and has a test.
