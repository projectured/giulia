# System anatomy

> **Kind:** design · **For:** developer · **Status:** current · **Stands on:** [design-decisions.md](design-decisions.md)

This document says what Giulia is made of today and how an edit goes through it. It describes only what is on
the branch `main`.

The system is a Julia package. It reads a program, keeps it in a store on disk, checks its types, and makes
machine code for it. No part runs the machine code for an agent yet; the tests call it directly. There is no
server and no command.

## The way of an edit

```
text ── Reader ──> definitions ── Store ──> a new program, and the branch moves
                                               │
                                            Checker ──> types, or errors
                                               │
                                          CompileInput ──> the key
                                               │  the store has no code with this key
                                            LlvmText ──> Llvm ──> CodeBlock ──> the code file
```

| File | What it does |
| --- | --- |
| [Definition.jl](../../src/Definition.jl) | the parts of a program: definitions, statements, expressions |
| [Reader.jl](../../src/Reader.jl) | makes definitions from a text, with the parser in `Base` of Julia, and rejects what is not in the language |
| [Checker.jl](../../src/Checker.jl) | finds the type of each expression and the result type of each function |
| [CompileInput.jl](../../src/CompileInput.jl) | the only input of the step that makes machine code, and its hash, the key |
| [LlvmText.jl](../../src/LlvmText.jl) | writes the LLVM text of a function |
| [Llvm.jl](../../src/Llvm.jl) | makes an object file from the text, with the LLVM library of Julia |
| [CodeBlock.jl](../../src/CodeBlock.jl) | takes the code and its constants out of the object file, as one block without an address |
| [Code.jl](../../src/Code.jl) | puts each block into the code file, one time for each key |
| [Database.jl](../../src/Database.jl) | a thin layer over the SQLite library |
| [Store.jl](../../src/Store.jl) | definitions, programs and branches |
| [Merge.jl](../../src/Merge.jl) | brings the edits of one branch into another one |

## The language

A program has `struct` and `function` definitions. The types are `Int`, `Bool` and structs that can not
change. Section 3 of [the first plan](../../plan/pending/the-smallest-language-runs-the-whole-cycle.md) has the
full table.

An error belongs to one definition. A definition that needs one with an error is *blocked*: it has no error
of its own, and it can not run.

## The store

The store is a folder with a SQLite database and the code file. One process at a time writes it.

| Table | What a row is |
| --- | --- |
| `slots` | the number of a slot, such as `wrap(Int)`. It is the same in each program and never changes. |
| `definitions` | the text of one version, under the hash of the text |
| `programs` | a program, with its parent, and with the second program of a merge |
| `changes` | what a program changes against its parent: a slot and its new definition, or none |
| `branches` | a name, and the program that it points to |
| `code` | a key, and the place, the size and the hash of its block in the code file |

When the store opens, it removes each block whose bytes do not have their hash. The compiler makes such a
block again.

## The machine code

Each function gets the address of the **program table** as a hidden first argument:

- The entry of slot `n` is the address of its function, at `table + 8n`.
- The mark of slot `n` is the byte at `table - n`. A function writes 1 there when it starts.
- A call loads the address from the entry of the slot.

A block starts at a multiple of 64 bytes in the code file. Other programs reach a function through a small
piece of code for its signature, which reads the arguments from memory and writes the result there.

## The tests

`julia --project -e 'using Pkg; Pkg.test()'` runs them. Three kinds are special:

- **Comparison with Julia:** random programs and random changes must get the types and the results of stock
  Julia.
- **The table of costs:** each row of section 5 of the first plan compiles the expected functions.
- **The documents:** [DocumentationTest.jl](../../test/DocumentationTest.jl) checks the header and the links.

## Limits of today

- It runs on Linux with an x86-64 processor only.
- The check looks at all functions of a program after each edit.
- The parser is an internal part of Julia, so a new version of Julia can change it.
