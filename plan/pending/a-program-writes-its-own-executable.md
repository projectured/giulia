# A program writes its own executable

> **Kind:** plan · **Branch:** `build-from-inside`, on `joined-language-4` e35a1f05a · **State on 2026-12-31:** built (`build_program`, and the branch of an edit). Local, not pushed

The user asked on 2026-12-31: "first, add the build_program function". A program that changed itself writes the executable of its new version from the store that built it, without a server. The first
use is an example: the first run prints 0 and changes `get_number`, and the next run prints 1.

## 1. The function

```julia
edit = edit_program("function get_number()\n    return 1\nend")
build_program(edit.branch, "main()", "/home/me/counter")
```

`build_program(branch::String, function_text::String, path::String)` does the work of `giulia build <branch> <function> <path>`: it builds the program that the branch has now, and writes the file. It gives no value.

- **`change_program` is not necessary before it.** The build reads the store and not the process. The process goes on with the version that it runs.
- **The compiler is that of the process.** So the program must have the compiler that made the store, as for `run_code`. The names for a program get `build_program` and `BuildException`.
- **The new file has the safety level of the store, and code for the processor of this computer.** The options `--small`, `--processor` and `--safety` of `giulia build` are not a part of this plan.

## 2. When the program can not be built

`build_program` throws a `BuildException` with the text of `giulia build` as its `message`: the branch does not exist, the function has another form, the function reaches an error, the store has the program of this process
no more, or the file can not be written.

- **The old file at the path stays as it was,** byte for byte, because the build writes a file `<path>.new` and gives it the name only at the end.
- **A wrong edit comes earlier:** `edit_program` throws its `EditException`, the branch does not change, and the program does not come to `build_program`.
- **A hook of `run_code` can not call it,** as with `edit_program`.

## 3. When the file is the executable that runs now

- **The process keeps its old file.** The new file gets the name in one step, so a start in this moment runs the old file or the new one, and never a half of one.
- **The new file has the run process of the old one, and only that.** A server copies its own file. An executable has a run process and behind it a program, and the place between them is in the last 16 bytes of the file. The
  build takes the bytes before this place. So the size does not grow from run to run.
- **The new file names the store of the old one.** The server writes its working folder into the file. A program has another working folder, so it writes the folder of its own store.
- **An interrupt** (`InterruptException`) can not come between the new file and its row in the store. A file without its row could not edit itself again.

## 4. The files that change

| File | Change |
| --- | --- |
| `parser/ProgramBuild.gl` (new) | `build_program` and `BuildException`, with a connection to the store as in `edit_program` |
| `server/Build.gl` | `try_write_build!`, the common part of `answer_build` and `build_program`; the folder of the store |
| `server/System.gl` | `try_replace_file`: a file that is written in one step, with a lock of the unfinished file |
| `server/OwnStoreBuild.gl` | the run process of an executable ends where its program starts |
| `server/ParserBranch.gl`, `parser/compiler-groups` | the two names, and the new file |
| `documentation/` | a document beside `program-edit.md`, the names in `run-code.md`, and one decision |
| `test/` | the tests of section 5 |

**Found while it was built:**

- **The build makes copies of the process** for the machine code that the store does not have. An exception in such a copy, also that of Ctrl-C, would go to a `catch` of the program, and the copy would go on as a second program.
  So `build_program` ends a copy with an exception itself.
- **Two processes can write one path at the same time.** Both wrote into `<path>.new` before, also two requests of `giulia build`, so a file could get the bytes of both. Now a build takes a lock of this file. The lock ends with the process, so the next build takes the file that a process with a signal 9 left.
- **A build makes its unfinished file itself.** It takes the file that a killed build of the same user left, and each other thing with this name ends the build. `write-seed` uses the same function,
  `try_replace_file` in `server/System.gl`. The name of a file in the store's own folder has no such check, because a person who can write there can also change the database.
- **A build that waits for another one stops at a Ctrl-C.** It tries the lock without a wait, and 10 ms later again. Between two tries it holds nothing.
- **Each failure with a reason is a `BuildException`,** also when the store is not at its place at the first call of a process, and in a hook of `edit_program`.
- **A new branch gets the name of the file that runs.** Two files with the same bytes have one number of the build, so the path of the process decides.
- **A build from inside does not keep its parts** for the next build (`keep_build_parts!`), because they hold only for the server that made them.
- **The path in the store is whole,** because `collect` looks from the folder of the store whether the file is there.

**Measured on 2026-12-31** with the program of the test (6,631 functions, 7 MB): a build from inside needs 0.55 s, and an edit with a build and the start of the program 0.6 s. 60 runs with a Ctrl-C at a random moment ended with the
exit code 0 or 1. No run left a broken file, an unfinished file or a process.

The seed does not change here. The fourth join gets its seed one time, later.

## 5. The tests

1. A program prints its number, edits itself, and writes its own file. Four runs in another folder than the store print 0, 1, 2 and 3, and all files after the first have the same size, but for the length of the numbers in them.
2. A wrong edit: the program catches the `EditException`, and its file has the same bytes as before.
3. A build that fails (no such branch, a function with an error, a folder that does not exist) throws a `BuildException`, and the file has the same bytes as before.
4. `giulia build` with the same branch, function and path gives the same bytes as the build from inside.
5. The file from inside takes `run_code`, `edit_program` and `change_program`.

## 6. The branches

**Decided by the user on 2026-12-31:** "go on in the branch that the file came from by default". This was A of three ways. B was that the program names the branch each time, and C was a new branch for each run, as before.

**Built** in `parser/ProgramEdit.gl` (`find_branch_of_file`), and decision 373 has the rules and which of them are proposals. The executable has the name of its branch already, so the store and the file did not change.

- **A changes a program that a person built too.** A file from `giulia build feature` goes on in `feature`, when nobody edited `feature` after the build. This holds for `main` too, as the user decided on 2027-01-01.
- **The take-back of a stopped edit changed:** it deletes a branch only when the edit made it.
