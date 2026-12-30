# The tests of the adversarial search

The adversarial search looks for programs that a person would write and that Giulia treats in a wrong way. Each file here keeps one result of this search as a test: a fault
that is repaired, or a part of the language where random programs and edits found no fault. The first comment of a file says what must hold.

The expected result comes from stock Julia, from a new server with the same text, or from a rule of the documentation. Where the language does not have a form yet, a test also
takes the stop that no `catch` takes. A `MethodError` in its place is a fault, because the program would go on with another result than in Julia.

## Run a file

```
julia --project test/runtests.jl adversarial/InvokeSelectsByType
```

A run without a name leaves these files to GitHub. [The testing guide](../../documentation/guide/testing-guide.md#the-files-that-only-github-runs) says when a branch runs one of
them before its land.

Some files compare many programs. With `LOOK=<path>`, such a file writes each comparison into the file `<path>`. `FactsOfSelectedMethods` takes each fifth program, and with
`STEP=1` it takes all.

## Add a file

- [TestFiles.jl](../TestFiles.jl) reads this folder, so a new file needs no other change. The name says the subject, without `Test` at the end.
- A file is here only when it passes. The test of a fault that is open lands with the repair.
- A file stays below the limit of the instructions, and it repeats no test of `test/`.
- `programs/` has the texts and the programs that some files share. No test runs from there.
