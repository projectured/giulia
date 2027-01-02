# A new field starts only what needs the fields

> **Status (2027-01-01):** the coordinator of the sessions said yes to part 1 and part 2 on 2027-01-01. Part 3 is a note, and no one decided it.

## 1. The problem

A person or an assistant adds a field to a struct in the editor that runs. The struct `GraphicsCircle` of ProjecturEd has about 1,500 answers that read its definition. After the new field, the compiler computes each of
them again, and nearly all of them give the same answer. So the edit takes about 10 s, and the window stands still for this time.

## 2. Part 1: the code of a function asks for all missing copies together

**Built**, [decision 119](../../documentation/design/architecture-decisions.md#119-a-computation-names-each-answer-that-it-needs-when-the-names-do-not-come-from-the-answers). After a new field, each function with a
copy of the struct code has another copy. The code of a function asked for these copies one after the other, and it started again after each one. Now it asks for all of them together.

## 3. Part 2: an answer that needs no field reads the definition without the fields

**Built**, [decision 21](../../documentation/design/architecture-decisions.md#21-the-use-of-a-field-reads-only-this-field). The question `ASK_SIGNATURE` has an answer for a type: the kind, the supertype, the type
parameters, and the bits of a `primitive type`. It reads the tree, and its answer stays equal after a new field. So each answer that reads only this one keeps its record.

**These read the definition without the fields:** `ask_type_kind`, `ask_supertype`, `list_type_parameters`, `takes_type_parts`, and the places that test the kind of a type.

**These still read the tree, and each one has a reason:**

| Place | Why |
| --- | --- |
| `compute_layout`, `make_braces_tree`, `is_memory_type`, `is_pair_type`, `MadeType.gl`, the functions of C in `CFunction.gl` | they need the types of the fields |
| `has_layout`, which reads the layout | a new supertype does not change the layout. With the signature, a body that only needs to know whether the struct exists would start again after such an edit |
| `has_inner_method`, `uses_default_constructor`, the constructors in `Selection.gl` and `TypeMatch.gl` | the methods and each `global` inside the struct decide which constructor exists, and the fields give it its arguments |
| `has_meaning`, `is_constant`, `ComputedConstant.gl`, `ScopedValue.gl`, `ClosureCheck.gl`, the messages of errors in `Checker.gl` | the name can be that of a constant, of a macro call or of a method, and the answer about a signature does not have these |
| `StructCondition.gl` and `StructStep.gl`, where they look into a method | they read a method and no type |

`fieldnames`, `fieldcount` and `hasfield` read the layout, and so does `ismutable`. The language has no default value for a field.

## 4. The measure

A new field `glow::Int` of `GraphicsCircle` in the complete editor, as the third edit of a server. The tests of the program did not run.

| | Before | After part 1 and part 2 |
| --- | --- | --- |
| the edit | 13.78 s, 156.97 G instructions | 5.16 s, 61.90 G instructions |
| checks of bodies | 950, of which 949 gave the same answer | 70, of which 69 the same |
| searches for the methods that can fit a call | 108, all the same | 20, all the same |
| selections | 65, all the same | 7, all the same |
| local facts | 60, of which 56 the same | 21, of which 17 the same |
| searches for a field by its name | 42, of which 41 the same | 42, of which 41 the same |

The bodies that the edit still checks are the constructors of `GraphicsCircle`, their callers, and the functions that list types. Each of them reads the fields.

## 5. Part 3: a note about the structs whose fields many functions use

**Not decided.** `TextTable` of the compiler is a `mutable struct` that 2,217 bodies read. After a new field of it, the compiler checks all of them again, because each one reads the layout, and 2,191 give the same answer.
This costs 0.4 s of 0.6 s. Two facts of the layout would be enough for most of them: whether the struct is right, and the number and the type of the one field that they use. Each fact would be a question of its own:

| Question | Its answer | Who reads it in place of the layout |
| --- | --- | --- |
| is this struct right | yes, or the definition that has the error | the check of each method that names the struct in its signature |
| this field of this struct | its place and its type | the check of each use of a field |

The cost is one more answer for each struct and for each field that a program uses, and one more read in each record. The store of the editor has 19,951 types. So this needs its own measure of the first build and of the
store before anyone builds it. In the editor, 32 of the 70 bodies that stay start by the layout, so the gain there is small.
