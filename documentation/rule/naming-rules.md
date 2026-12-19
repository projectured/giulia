# Names

> **Kind:** rule · **For:** user, developer · **Status:** current · **Stands on:** the [naming rules of projectured](https://github.com/projectured/projectured-julia/blob/main/documentation/rule/naming-rules.md)

Giulia uses the naming rules of projectured. This document repeats the rules that are broken most often, and adds the names that only Giulia has.

## The rules that are broken most often

- **A function name starts with a verb,** and the verb follows the nature of the work: `find_` searches and can give nothing, `get_` reads a
  value at a known place, `compute_` does real work, `make_` creates a new something.
- **A predicate is `is_…` or `has_…`.**
- **A function that changes something ends with `!`.**
- **Do not shorten words.** Write `operation`, `reference`, `column`, `context`, and not `op`, `ref`, `col`, `ctx`.
- **One word for one thing.** [concepts.md](../design/concepts.md#the-words) has the words of the project. Use them in the code, in a message and
  in a document.

## The names of Giulia

| What | Form | Example |
| --- | --- | --- |
| a file of the language | a noun in capitals at each word, with the ending `.gl` | `SavedText.gl` |
| a file of Julia or of C | the same, with `.jl`, `.c` or `.h` | `CheckedProgram.jl`, `TracedRun.c` |
| a test file | the part, and `Test.jl` | `BinderTest.jl` |
| a helper file of the random comparisons | the part, and `Comparison.jl` | `MergeComparison.jl` |
| a command of the tests | lower case with hyphens | `run-comparisons.jl` |
| a constant | capitals with `_` | `COPY_LIMIT` |
| a kind of question | `ASK_`, and what the answer is | `ASK_RESULT_TYPE` |
| a part of a thing | `PART_`, and the part | `PART_CONTENT` |
| a function that asks a question | `ask_`, and the answer | `ask_layout` |
| a function that answers a command | `answer_`, and the command | `answer_update` |
| a variable of the environment | `GIULIA_`, and the setting | `GIULIA_HOLDERS` |
| a command of an agent | one verb, or a verb and a noun with a hyphen | `rename`, `delete-branch` |
| a document | lower case with hyphens | `machine-code.md` |
| a plan | a sentence that says what is true after the plan | `the-compiler-compiles-itself.md` |
| a requirement, an invariant | `GR-` or `GAR-`, and a short phrase in capitals | `GR-CORRECT-REUSE` |

## A name of a program of an agent

The language accepts a name with ASCII letters, digits, `_` and `!`
([decision 30](../design/architecture-decisions.md#30-names-have-only-ascii-letters-and-the-reader-is-our-own)). A function whose name starts
with `test_` and that has no argument is a test. A group has the name of a file, such as `model/motion.gl`.
