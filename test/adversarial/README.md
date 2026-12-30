# The tests of the adversarial search

The adversarial search looks for programs that a person would write and that Giulia treats in a wrong way. Each case here keeps one result of this search as a test: a fault
that is repaired, or a part of the language where random programs and edits found no fault. A file has the cases of one subject. The comment above a case has its name and says what must hold,
and the report of a red test has the same name.

The expected result comes from stock Julia, from a new server with the same text, or from a rule of the documentation. Where the language does not have a form yet, a test also
takes the stop that no `catch` takes. A `MethodError` in its place is a fault, because the program would go on with another result than in Julia.

## Run a file

```
julia --project test/runtests.jl adversarial/SelectedMethods
```

A run without a name leaves these files to GitHub. [The testing guide](../../documentation/guide/testing-guide.md#the-files-that-only-github-runs) says when a branch runs one of
them before its land.

Some cases compare many programs. With `LOOK=<path>`, such a case writes each comparison into the file `<path>`. `FactsOfSelectedMethods` takes each fifth program, and with `STEP=1` it takes all.

## Add a case

- Put a case into the file of its subject. The start of a file costs more than most cases, so a new file needs a new subject. [TestFiles.jl](../TestFiles.jl) reads this folder, so a new file needs no other change.
- A small case uses `with_case` of [CaseServer.jl](../CaseServer.jl): all cases of a file share one server, and each case has the branches of its commands for itself. `with_library_case` and `compare_case` of
  [CaseComparison.jl](../CaseComparison.jl) compare calls of a program that uses the library with stock Julia.
- A case that needs a server of its own says why in a comment.
- A case is here only when it passes. The test of a fault that is open lands with the repair.
- A file stays below the limit of the instructions, and it repeats no test of `test/`.
- `programs/` has the texts and the programs that some cases share. No test runs from there.
