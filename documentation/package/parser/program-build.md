# A program writes its own executable

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [program-edit.md](program-edit.md), [run-code.md](run-code.md), [executable.md](../runtime/executable.md)

A program that has the compiler can write the executable of its next version, without a server. `build_program` does the work of `giulia build <branch> <function> <file>` with the store that built the program:

```julia
edit = edit_program("function get_number()\n    return 1\nend")
build_program(edit.branch, "main()", "/home/me/counter")
```

The path can be that of the file that runs now. Then the next start of `/home/me/counter` runs the new version.

## How a program gets it

```
giulia merge giulia-compiler main --only build_program BuildException edit_program EditException --with-used
```

The program needs the store that built it at the same place, as for [`run_code`](run-code.md#how-a-program-gets-it).

## What it builds

- **The program that the branch has now,** also with the edits of others. [`change_program`](program-change.md) is not necessary before, and the process goes on with the version that it runs.
- **Each function that `giulia build` takes:** one that takes a `Vector{String}` or nothing, and gives an `Int` or nothing. The branch can be any one of the store.
- **The bytes are those of `giulia build`** without options, for the same branch, function and program. So the file has the safety level of the server that built the program, and code for the processor of this machine.
- **A path without a `/` at its start** begins in the working folder of the process.

## When there is no new file

A `BuildException` has the reason as its `message`, which is the answer of `giulia build` in JSON. **The file at the path then has the same bytes as before.**

| Reason | What the caller can do |
| --- | --- |
| the store has no such branch, or its program has no such function | give another name |
| the function takes or gives another type | give a function with one of the four forms |
| the function reaches an error | repair the program with an edit |
| the file can not be written | give another path |
| the store is not at its place | give its folder the old name again |
| the store does not have the build of this program any more | build the program again with `giulia build` |

An edit with an error does not come so far: `edit_program` throws an `EditException`, and the branch keeps its program. A hook of `run_code` can call `build_program`. In a hook of `edit_program`, there is no new file: `a hook can not build a program while the compiler works`. When a code with a hook
calls `build_program`, the program calls the hook before the build starts and then about each 10 ms.

## How it works

1. `build_program` opens a second connection to the store, as [`edit_program`](program-edit.md#how-it-works) does.
2. It asks the compiler for the code of each function that the start function reaches. The store has the machine code of most of them. Copies of the process make the rest, one for each processor, and the store gets it
   ([Build.gl](../../../server/Build.gl)).
3. It writes the new file as `<path>.new` beside the old one, with a lock, and then gives it the name in one step. So the process keeps its old file, a start in this moment runs the old file or the new one, and two builds to one path do not mix their bytes.
   A build waits while another one writes the same path. It makes `<path>.new` itself, or takes the one that a killed build of the same user left, and each other thing with this name ends it with a `BuildException`.
   A link at the path itself goes away, and its target stays.
4. It writes [the row of the build](../runtime/executable.md#the-own-store-of-a-program) into the store, so that the new program can use `run_code`, `edit_program` and `build_program` too.

- **The part of `giulia` in the new file is that of the old one.** An executable has it at its start, and the program behind it. The last 16 bytes of the file say where it ends, so a file does not grow from build to build.
- **The new file names the store of the old one,** and not the working folder of the process.
- **Ctrl-C stops a build,** also while it waits for another one, but not between the write in step 3 and step 4. A file without its row could not edit itself.
- **An exception in a copy of the process ends the copy.** Without this rule, a `catch` around the call would let the copy go on as a second program.
- **The build of a program does not use the parts of the last build.** A server keeps them for its own next build ([executable.md](../runtime/executable.md)), and they hold only for the server that made them.

## The tests

[ProgramBuildTest.jl](../../../test/ProgramBuildTest.jl) runs [a program](../../../test/SelfBuildingProgram.gl) that adds 1 to its number and writes its own file: the runs print 0, 1, 2 and 3, and the file does not grow. The other checks are
the builds that fail, two builds in one run, the bytes of `giulia build`, and the new code, the edit and the change in a file that a program wrote. [ProgramBranchTest.jl](../../../test/ProgramBranchTest.jl) runs the same
program and checks the branch of each next version: after an edit of a person, for a file from `main`, after the delete of the branch, and for two files with the same bytes.
