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

- **The value is that of the code in Julia.** A block has the value of its last statement, an `if` that of its branch, an assignment that of its right side, and a loop has `nothing`. A call that gives no value, such as `println(1)`, has the value `nothing` too.
- **A given value wins over a name of the program.** With `pi = 3`, the code `pi * 2` gives 6. Each other name means what it means in the program: its functions, its structs and its constants. A program can give more values than the code names.
- **The compiler checks all of the code before a part of it runs.** So an error in the last line leaves nothing half done.
- **A variable of the code belongs to this one call.** The next `run_code` does not see it.

**The exceptions** leave the program in work:

| Exception | When |
| --- | --- |
| `UndefVarError` | the code names something that is no given value and has no definition in the program |
| `CodeException` | each other error that the compiler finds, with its message. The line is always 1, because a `Code` has no lines. |
| `ErrorException` | new code can not run in this program. The message has the reason, for example that [the store is not there](../runtime/executable.md#the-own-store-of-a-program). |
| each other one | the code threw it |

**The time** in a small program: 22 to 29 ms for the first code, 4 to 10 ms for each code after it, and 0.1 ms for a code that ran before with values of the same types.

## How a program gets it

One command brings the functions and all that they use into a branch:

```
giulia merge giulia-compiler main --only run_code parse_code showerror --with-used
```

`showerror` is in the list because no definition uses it: `run_code` works without it, but then an `UndefVarError` prints as `UndefVarError(:foo)`.

- **The branch `giulia-compiler` has the whole compiler.** The server makes it as it makes [`giulia-parser`](parser.md#how-a-program-gets-it), from the files beside the program `giulia`. The file [parser/compiler-groups](../../../parser/compiler-groups) names them.
  The first merge needs about 11 seconds. A definition that is in both branches is the same thing in both, so a program can take things from both.
- **`giulia build` puts the compiler into the file** when the function of the executable reaches `run_code`. A small program then has about 5 MB, and its build needs about 14 seconds. An executable that does not call `run_code` gets nothing of it.
- **The program needs the store that built it,** at the same place, and the library of LLVM. It reads the store only at new code, and it writes nothing into it.
- **The compiler in the program must be that of the server.** The branch has the constant `COMPILER_HASH`. When it is not that of the server, `giulia build` writes no file, and its message names the command that brings the compiler of this version:

  ```
  giulia merge giulia-compiler main --known --with-used
  ```

## The names of the compiler

The language has no modules, so the names of the compiler are names of the program. So that they do not meet the names of the program, the server gives each of them a prefix when it makes one of the two branches:

| In the files of the compiler | In the branch |
| --- | --- |
| `struct Node` | `CompilerNode` |
| `function add_text!` | `compiler_add_text!` |
| `const LIBC` | `COMPILER_LIBC` |

Only the names that a program uses have none: `Code`, `CodeException`, `UndefVarError`, `parse_code`, `write_code_text`, `run_code`, `open_own_store` and `COMPILER_HASH`. The list is `NAMES_FOR_PROGRAMS` in [ParserBranch.gl](../../../server/ParserBranch.gl).

- The prefix goes to **each** name that the files define, because a program can define any name. A list of the names that meet today is not enough.
- A field and a variable with the name of a definition get the prefix too. So the server needs no types to write the names, and each use still finds its own definition.
- A name of the language keeps its form, also when a file adds a method to it, as in `function Base.show(…)`. A symbol such as `:memcpy` keeps its form too.
- A name in a text of the source, as in `"take_given_values()"`, gets no prefix. So the code writes `string(nameof(take_given_values))` in this place.

## How it works

1. `run_code` writes the `Code` as a text ([CodeWriter.gl](../../../parser/CodeWriter.gl)). Before it stands one variable for each given value that the code names, with the type of the value:

   ```julia
   given_values = take_given_values()
   principal = given_values[2]::Float64
   rate = given_values[3]::Float64
   given_values[1] = (((principal) * (rate)) / (12))
   ```

2. The compiler reads this text as the code of a request, as `giulia evaluate` does. So there is one way into the compiler, and new code means what finished code means.
3. The program keeps the machine code under the text, the names and the types. The same code with other numbers compiles nothing.
4. A function that the file does not have waits for its first call. Then the program takes its machine code from the store, or compiles it.

- **The compiler stays open in the process,** from the first new code to the end. It forgets the program that it read when the texts of its names and answers have more than 30 MB, which stands for about 50 MB of memory. The machine code stays.
- **The numbers of functions and types** are those of the store that built the program. What the store did not have at the first new code gets a number of the process ([executable.md](../runtime/executable.md#the-own-store-of-a-program)).
- **A type that no text can name,** such as that of a closure, gives its variable the type `Any`.

| File | What it does |
| --- | --- |
| [RunCode.gl](../../../parser/RunCode.gl) | `run_code`, the text with the given values, and the exceptions |
| [NewCode.gl](../../../parser/NewCode.gl) | the compiler of the process, the numbers, and the way of the machine code into the process |
| [CodeWriter.gl](../../../parser/CodeWriter.gl) | the text of a `Code` |
| [OwnStore.gl](../../../server/OwnStore.gl) | the store that built the program |

## Limits of today

- `run_code` refuses a definition: a `function`, a `macro`, a `struct`, an `abstract type` and a `const`. A closure, such as `x -> x + 1`, is no definition.
- A variable of the code can have no type, as in `x::Int = 3`.
- `y = println(x)` is an error, because the call gives no value. In Julia, `y` is `nothing`.
- A given closure that gives no value ends the program when the code needs its value. This is a limit of the language and no exception
  ([decision 131](../../design/architecture-decisions.md#131-a-call-by-name-gives-no-value-when-a-method-that-can-fit-gives-none)).
- Nothing stops new code that does not end.

[RunCodeTest.jl](../../../test/RunCodeTest.jl) compares the values with those of stock Julia. It also checks the exceptions, an edit and a `collect` of the store beside the program, and the refusal of another compiler.
