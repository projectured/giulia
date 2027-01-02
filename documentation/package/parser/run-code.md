# New code in a program that runs

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [parser.md](parser.md), [questions.md](../compiler/questions.md), [instance.md](../runtime/instance.md), [executable.md](../runtime/executable.md)

A program can run code that it gets while it runs, such as a formula in a document. `parse_code` makes a [`Code`](parser.md#what-a-code-is) of a text, and `run_code` runs it with some values of the program:

```julia
code = parse_code("principal * rate / 12")
run_code(code, (; principal = 1000.0, rate = 0.06))        # 5.0
```

The compiler of Giulia is a part of such a program. It makes machine code in the process of the program, so the new code calls the functions of the program and uses its values without a copy.
This document says what `run_code` does, how a program gets it, and how it works.

## What run_code does

| Call | Use it when |
| --- | --- |
| `run_code(code, (; principal, rate))` | the program knows the names |
| `run_code(code, [:principal, :rate], Any[1000.0, 0.06])` | only the run knows the names |
| `run_code(code)` | the code needs no value |

- **The code means what it means in the program itself.**
- **The value of the code:** a block and a `let` have the value of their last statement, an `if` that of its branch, an assignment that of its right side, and a loop has `nothing`. A call that gives no value, such as `println(1)`, has the value `nothing` too, also when only the run finds the function, as in `action(2)` with a function in the variable `action`.
  A `return` ends the code, and its value is the value of the code: `x > 3 && return x`. It must be a statement. For a `return` in the middle of a value, such as `y = x > 3 ? x : return 0`, `run_code` throws a `CodeException`, and also for a
  statement directly behind a `return`, because it can never run.
- **A given value wins over a name of the program and of the language.** With `pi = 3`, the code `pi * 2` gives 6. This is a rule of `run_code` only: in the text
  of a program, `println` always means the function of the language. A program can use it to catch what new code prints:

  ```julia
  lines = String[]
  run_code(parse_code("println(\"from the work\")\n40 + 2"), (; println = line -> push!(lines, line)))    # 42, and lines is ["from the work"]
  ```

  Finished code that the new code calls still prints as before. Each other name means what it means in the program: its functions, its structs and its constants. A program can give more values than the code names.
- **A given type and a given function are functions of the code.** With `kind = Point{Int}`, the code `kind(3, 4)` makes a point, and `point isa kind` is a question about it.
- **A given type can also stand in the text of a type,** as in `x::kind`, `Union{kind,Nothing}`, `kind[point]` or `Family{Int}(3, 4)` with `Family = Point`. When the code gives such a name a value of its own, as in `kind = 3`, the name is a variable
  in each place.
- **The code is one of `parse_code`,** or the program makes a `Code` of the same form. For another form, such as a tree of `parse_written_code`, call
  [`convert_julia_code`](parser.md#from-the-form-of-julia-to-the-code-of-the-language) first: `run_code(convert_julia_code(tree), names)`.
- **The compiler checks all of the code before a part of it runs.** So an error in the last line leaves nothing half done.
- **A variable of the code belongs to this one call.** The next `run_code` does not see it.
- **A function is a value too.** The code can get a closure, call it, and give one back. The program and later code can call it at any time:

  ```julia
  damp = run_code(parse_code("x -> x * sqrt(2 * x)"))
  damp(0.5)                                                  # 0.5
  run_code(parse_code("sum(damp, 1:3)"), (; damp))           # damp(1) + damp(2) + damp(3)
  ```

**A hook** keeps the program alive while the code runs. The program calls it about each 10 ms, in the middle of the code:

```julia
hook = () -> begin
    draw_frame()
    if is_escape_pressed()
        throw(InterruptException())
    end
end
run_code(code, (; rate); hook)
```

- **An exception of the hook stops the code,** also a loop without an end, and `run_code` throws it. Each `finally` of the code runs before. During a `finally` and inside `disable_sigint`, the program does not call the hook.
- **This also holds inside a finished function** that the code calls, inside a task that the code starts, and while the compiler works.
- **A call of a C function** comes to its end first, and so does LLVM in the compiler. While the task of the code waits, as in `sleep(1.0)`, the program does not call the hook, and its other tasks run.
- **After the end of the code, the hook gets no call,** also when a task that the code started goes on.
- **A hook is no part of a computation that it interrupts.** So it can draw while a constant computes its value, or while a method with `declares(!outside_effect)` runs. When such a method calls `run_code` itself, its run still ends,
  because `run_code` has effects outside of the program. The work of the compiler at a first call is no part of a computation either, and the
  values that it makes do not count for a method with `declares(!makes)` or `makes(...)`. The values of a hook do not count either, but for one case: when the hook throws and the
  method catches the exception, the values that the hook made before it count for the method.
- **The first call comes before the compiler starts,** when the process does not know the code yet. No check calls the hook earlier, also when `run_code` needs more than 10 ms to prepare the code. In this call, each function that the hook uses can still get its machine code. So a program that
  [changed itself](program-change.md) draws its next picture with the new functions. Later, a hook that takes a new way while the compiler works can need a function that only the last change or new code brought. This
  call throws an exception, which stops the code. The next try of the same code works, when the hook calls the function first. For a code that the process knows, there is no such call, because the compiler does not work for it.
  When the code itself runs new code or an edit without a hook, the hook of the code around it gets the first call there, but not in a `finally` or inside `disable_sigint`.
- **While the compiler works, the program calls the hook only when this work started with a first call of it.** These works start so: new code, `edit_program`, `build_program`, and the first `change_program` to a version
  of another program. The program does not call the hook while one function gets its machine code at its first call. It also does not call the hook while `change_program` changes to a version that the process prepared before.
  The next call comes after this work.
- **A hook must be short.** It must not wait, change what the code reads, or use the compiler while it works. For the last case, `run_code`, `edit_program` and `change_program` throw an exception.

**The exceptions** leave the program in work:

| Exception | When |
| --- | --- |
| `UndefVarError` | the code names something that is no given value and has no definition in the program. `scope` is `:global` |
| `CodeException` | each other error that the compiler finds, with its message. The line is always 1, because a `Code` has no lines. |
| `ErrorException` | new code can not run in this program. The message has the reason, for example that [the store is not there](../runtime/executable.md#the-own-store-of-a-program). |
| each other one | the code threw it |

**The text of an exception for a person,** as `sprint(showerror, exception)` or the end of a program gives it, is the message behind the name of the exception:

```
CodeException: there is no greet(Int); greet exists as greet(String)
EditException: {"errors": [{"slot": "draw()", "line": 2, "message": "there is no variable or constant missing_name"}]}
ChangeException: the function hold_gate(Gate) waits in the task 4
```

A `CodeException` of `parse_code` also has the line, when the error is not in the first one. [The command of the merge](#how-a-program-gets-it) says how a program gets these texts.

**The time** in a small program: 22 to 29 ms for the first code, 4 to 10 ms for each code after it, and 0.1 ms for a code that ran before with values of the same types.

## How a program gets it

One command brings the functions and all that they use into a branch:

```
giulia merge giulia-compiler main --only run_code parse_code --with-used
```

- **The text of an exception needs its name in the command,** because no call names it: `'showerror(IO, CodeException)'` after `--only`, and `'showerror(IO, EditException)'`, `'showerror(IO, ChangeException)'` and
  `'showerror(IO, BuildException)'` for the functions that throw these. Without it, the program writes the exception as a value: `CodeException(1, "there is no …")`.
- **The branch `giulia-compiler` has the whole compiler.** The server makes it as it makes [`giulia-parser`](parser.md#how-a-program-gets-it), from the files beside the program `giulia`. The file [parser/compiler-groups](../../../parser/compiler-groups) names them.
  The first merge needs about 11 seconds. A definition that is in both branches is the same thing in both, so a program can take things from both.
- **`giulia build` puts the compiler into the file** when the function of the executable reaches `run_code`. A small program then has about 5 MB, and its build needs about 14 seconds. An executable that does not call `run_code` gets nothing of it.
- **New code can call a function of the program that the finished code never calls.** Its machine code then comes at the first call. Only the functions that work with the compiler, such as `ask_program`, `edit_program` and
  `change_program`, can not wait for this. So a program that lets new code call them has its own code that **calls** them. A list with their names is not enough: the compiler replaces `length((ask_program, edit_program))` by 2, and the
  file has nothing of the two.
- **The program needs the store that built it,** at the same place, and the library of LLVM. It reads the store only at new code, and it writes nothing into it.
- **Only an executable of `giulia build` can run new code.** With `giulia test`, `giulia run` and `giulia evaluate`, `run_code` throws an exception that says so.
- **The compiler in the program must be that of the server.** The branch has the constant `COMPILER_HASH`. When it is not that of the server, `giulia build` writes no file, and its message names the command that brings the compiler of this version:

  ```
  giulia merge giulia-compiler main --known --with-used
  ```

- **A merge can not change a compiler that came into the branch as a text,** for example with the text of a program from another store. A merge compares the numbers of the things, and a text gives each thing a new number. The
  message of `giulia build` then names another way: give the branch its text without the groups of the compiler, and bring the compiler again. `giulia list giulia-compiler --all` names these groups.

  ```
  giulia set main --whole < text-without-these-groups
  giulia merge giulia-compiler main --only run_code parse_code --with-used
  ```

- **Each compiler in the program must be that of the server.** A program can have two, when a merge with `--only` brings one beside the other. The message names the constant with the wrong hash, such as `COMPILER_HASH₉₆₀₀`.

## The names of the compiler

The language has no modules, so the names of the compiler are names of the program. So that they do not meet the names of the program, the server gives each of them a prefix when it makes one of the two branches:

| In the files of the compiler | In the branch |
| --- | --- |
| `struct Node` | `CompilerNode` |
| `function add_text!` | `compiler_add_text!` |
| `const LIBC` | `COMPILER_LIBC` |

Only the names that a program uses have none: `Code`, `CodeException`, `parse_code`, `parse_written_code`, `convert_julia_code`, `write_code_text`, `run_code`, `open_own_store`, [`ask_program`, `edit_program`, `ProgramEdit`, `EditException`](program-edit.md), [`change_program`, `ChangeException`, `get_program_version`](program-change.md), [`build_program`, `BuildException`](program-build.md) and `COMPILER_HASH`. The list is `NAMES_FOR_PROGRAMS` in [ParserBranch.gl](../../../server/ParserBranch.gl).

- The prefix goes to **each** name that the files define, because a program can define any name. A list of the names that meet today is not enough.
- A field and a variable with the name of a definition get the prefix too. So the server needs no types to write the names, and each use still finds its own definition.
- A name of the language keeps its form, also when a file adds a method to it, as in `function Base.show(…)`. A symbol such as `:memcpy` keeps its form too.
- A name in a text of the source, as in `"add_waiting_code!(number, address)"`, gets no prefix. So the code writes `string(nameof(add_waiting_code!))` in this place.

## How it works

1. `run_code` writes the `Code` as a text ([CodeWriter.gl](../../../parser/CodeWriter.gl)), which puts its value into the first place of a list:

   ```julia
   given_values[1] = nothing
   given_values[1] = (((principal) * (rate)) / (12))
   ```

2. The compiler reads this text as the code of a request, as `giulia evaluate` does. So there is one way into the compiler, and new code means what finished code means.
   Each given value that the code names is a variable of the request, with the type that the value has now. Where the code writes a type, the text of a given type stands in the place of its name.
   A closure has its own type too, so the compiler knows what a call of it gives.
   The list `given_values` holds itself in its first place and then these values, so the machine code gets all its variables from this one list.
3. The program keeps the machine code under the text, the names and the types. The same code with other numbers compiles nothing.
4. A function that the file does not have waits for its first call. Then the program takes its machine code from the store, or compiles it.
   This also holds for a method that [the build left out](../runtime/executable.md#the-methods-in-the-file), because no value of the finished program could reach it. New code can make such a value, for example a range in a
   program without ranges, and a finished `string(value)` then selects the `show` of a range.
   The constructors of a type that only a value holds, as in `typeof(value)(3)`, wait in the same way: the run asks for the list of them at the first call.

- **The settings of the compiler,** such as `copy limit`, are those of the server that built the program. The environment of the process does not change them.
- **The compiler stays open in the process,** from the first new code to the end. It forgets the program that it read when the texts of its names and answers have more than 30 MB, which stands for about 50 MB of memory. The machine code stays.
- **The numbers of functions and types** are those of the store that built the program. What the store did not have at the first new code gets a number of the process ([executable.md](../runtime/executable.md#the-own-store-of-a-program)).
- **The type of a closure that new code made** has the text of this code in its name, and that of each closure that it uses. When the name has more than 2,000 bytes, the variable gets the type `Any`.
- **The hook** gets its time at [a check of the code](../../design/architecture-decisions.md#59-a-thread-stops-at-a-check). After 10 ms, a thread asks for a check by a write into the word that each check reads, and it asks
  again each millisecond until a check calls the hook. A signal would also end the wait of a C function. Without a hook, there is no such thread, and the code has no other cost.
- **A form that Giulia does not have yet** throws a `MissingFormError`, as in [each executable](../../design/architecture-decisions.md#317-a-missing-form-is-an-exception-in-an-executable), so new code does not end the program. An example is a call that gives no value in a place that uses it, as
  `y = action(2)`, when only the run finds the function. Julia has no exception there, so a `catch` could hide a wrong result. For this reason, the program also writes the text to the error output.

| File | What it does |
| --- | --- |
| [RunCode.gl](../../../parser/RunCode.gl) | `run_code`, the text with the given values, and the exceptions |
| [NewCode.gl](../../../parser/NewCode.gl) | the compiler of the process, the numbers, and the way of the machine code into the process |
| [CodeWriter.gl](../../../parser/CodeWriter.gl) | the text of a `Code` |
| [OwnStore.gl](../../../server/OwnStore.gl) | the store that built the program |

## Limits of today

- `run_code` refuses a definition: a `function`, a `macro`, a `struct`, an `abstract type` and a `const`. A closure, such as `x -> x + 1`, is no definition, and a function in a `let` is a local one.
- A `local` stands in a `let`, a loop, a `try` or a function, as in each [request](../runtime/instance.md), and not directly in the new code.
- A variable of the code can have no type, as in `x::Int = 3`.
- `y = println(x)` is an error, because the call gives no value.
- When only the run finds the called function, as in `cell.compute(3)`, and it gives no value, the code throws a `MissingFormError`
  ([decision 131](../../design/architecture-decisions.md#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none)).
- A keyword of a closure can not have the name of a given value that is also a name of the language, such as `length`: `run_code` throws a `CodeException`.
- A given type can not stand in the text of a type when a name in its own text has another value in the code, as in `Point = 3; x::T` with `T = Point{Int}`. The code then throws a `CodeException`. The same is true for a type in a `quote`.
- The code can call a function of [the library](../library/library.md) only when the store of the program has it.
- Without a hook, only Ctrl-C stops new code that does not end.

[RunCodeTest.jl](../../../test/RunCodeTest.jl) compares the values with those of stock Julia.
[RunCodeStoreTest.jl](../../../test/RunCodeStoreTest.jl) checks the exceptions, the hook, an edit and a `collect` of the store beside the program, and the refusal of another compiler.
[RunCodeProgramTest.jl](../../../test/RunCodeProgramTest.jl) checks how a program gets the compiler from the branch `giulia-compiler`.
[RunCodeBuildTest.jl](../../../test/RunCodeBuildTest.jl) builds this program, and checks the names that both have.
[NewValueTest.jl](../../../test/NewValueTest.jl) gives values whose types only new code makes to finished code, which shows, compares and hashes them.
