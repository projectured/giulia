# Names, groups and versions

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [concepts.md](concepts.md), [architecture-decisions.md](architecture-decisions.md)

This document says how a name leads to a function, what a group and a namespace are, and what a version of a function is. **The versions of the definitions are built. The namespaces, their versions and the versions of
the groups are planned.** [The plan](../../plan/pending/a-name-belongs-to-a-namespace.md) has the steps, and [program.md](../package/compiler/program.md#things-names-and-places) says how a name works today. The owner made this model on
2026-12-29 and 2026-12-30, one point at a time ([decision 322](architecture-decisions.md#322-a-name-belongs-to-a-namespace-and-each-definition-has-versions)).

## The model in one picture

```
program version 14
 ├─ functions         isspace-of-tokens, version 3
 │                      ├─ method (Char),   version 2
 │                      └─ method (Token),  version 5
 ├─ structs, constants                                     each one with a version
 ├─ namespaces        Tokens, version 5                    which word means which function
 └─ groups            tokens.gl, version 9                 in which order a person reads them
```

Three questions have three answers, and none of them depends on another one:

| Question | What answers it |
| --- | --- |
| What does the program do? | the functions, the methods, the structs and the constants |
| What does a word mean? | the namespaces |
| In which order does a person read the program? | the groups |

A call in the store refers to a function, and not to a word or to a place in a file. So a new word, a move to another namespace and a move to another group
change no function and compile nothing. They change only how the program is printed and read.

## Versions

Each function, method, struct, constant, namespace and group has versions. **A version never changes.**

| A version of | covers |
| --- | --- |
| a method | its body, its conditions, its declarations and its comment |
| a function | its own part, such as its comment, and the exact version of each of its methods |
| a struct | its fields, its comment, and the exact version of each of its own methods |
| a constant | its value and its comment |
| a call of a macro | its text, and the names of the fields that it defines. What it defines gets a new version with the call. |
| a namespace (planned) | its words, its links to other namespaces, and which words it exports |
| a group (planned) | its comment, and the ordered list of its definitions |
| a program | the exact version of each function, struct, constant, namespace and group |

**References go down with a version, and up without one.** A function version names the versions of its methods. A method names only its function, and a call names only
the function that it calls:

```
function isspace, version 3  ──►  method (Token), version 5       down: with a version
method (Token)               ──►  function isspace                up: without a version
a call in another function   ──►  function isspace                a call: without a version
```

With versions in both directions, a new comment of the function would need a new version of each method, and this one a new version of the function, without an end. The program version
says which versions work together.

**The number of a version** counts the versions of one thing in one store: `Tokens.isspace` version 1, 2, 3. It says which version it is. It does not say how two versions are related. Each version
also knows from which version it was made, and a merge makes a version from two:

```
main:        version 3
branch a:    version 3 → 4
branch b:    version 3 → 5
the merge:   version 6, made from 4 and 5
```

A merge gives a new number only when both sides changed the thing and its result is new. When one side changed it, its version holds.

### What is built

Methods, functions, structs, abstract types, constants and calls of macros have versions. An answer of an edit, a merge or `compare` names those that it changed, `giulia versions` lists where a version comes from, and
`giulia show --version` prints one ([the commands](../guide/command-reference.md#the-versions-of-a-definition)). [store.md](../package/server/store.md#the-versions-of-the-definitions) says how the store keeps them.
Until a namespace gives the functions of the language a place in the program, these functions have no version, and their own methods have one. A group has none before it has a list of its definitions.

## Namespaces

> **Planned.** Nothing of this section and of the sections after it is built.

**A function has no name of its own. A namespace gives it a word.** Two independent functions can have the same word in two namespaces, and one function can have a word in many namespaces:

```
namespace Library    isspace  → the space test for characters
namespace Tokens     isspace  → the space test for tokens
                     is_blank → the space test for characters
```

- **In one namespace, a word means one thing.** So `isspace` in `Tokens` never needs a number or another mark.
- **The long form** is the namespace, a dot and the word: `Library.isspace`. It works in each text.
- **A number is always a version.** Nothing else in the name of a thing is a number.
- **A namespace hides nothing.** Each function can call each other one in the long form.
- **The default namespace** of a definition gives the word for a text that belongs to no namespace, such as an error message or a list of changes.
- **A program with one namespace** needs no long form for its own functions. Nobody must think about namespaces there.
- **The library is a namespace as each other one.** No rule of this document names it.

### How a namespace gets words

A namespace gets the words of another one by an operation on the store. These operations have the names of Julia, but they are commands and no statements: a text of a program has no `module`, `using`, `import`
or `export`.

| Operation | What the namespace gets |
| --- | --- |
| `import` | one word for one function, also another word than in the first namespace |
| `using` | a link to a **version** of another namespace. Each word that this version exports has a meaning here. |
| `export` | a mark at a word: a link brings it. It hides no other word. |

- **A link copies nothing,** and its words change only when the link moves to a newer version. So no word changes its meaning without an edit.
- **An edit moves a link itself** when its text uses a word that is new in the other namespace, and each used word still means the same thing. The links are a part of the namespace, so the move makes a new version of it,
  and the old version keeps its links. The answer names each link that moved. When a used word would mean another thing, the edit is refused. The command `using` also moves a link.
- **A link fixes the words, and not the code.** Which version of a function runs, the program version says.
- **Two namespaces can link to each other,** because a link can stay at an older version.
- **An own word wins** over a word of a link. An imported word is an own word.
- **When two links give one word two meanings,** the text must have the long form. The same word for the same function is no problem.

### How a text is read and printed

**One rule holds in both directions: a text that is read again gives the same functions.** The printer can choose any form that keeps this rule, and so can an agent. A text comes with its namespace, and a
word without a prefix has the meaning that it has there.

**A definition with a plain word belongs to the namespace of the text,** as in Julia. A method for a function of another namespace needs the long form:

```julia
# in the namespace Tokens, which has a link to Library

function isspace(token::Token)              # the function of Tokens, new or not
    return token.kind == 3
end

function Library.isspace(token::Token)      # one more method for the function of Library
    return token.kind == 3
end
```

So an agent never changes a function of another namespace by accident, also when it does not know that the word exists there.

## Groups

**A group is a view: an ordered list of definitions with a comment.** A definition can stand in many groups, so a program can have more than one view, for example one by feature and one by layer.
An edit in one view changes the definition, and so it is in each view.

**The default group** of a definition is its place in the files that `giulia save` writes. So each definition stands in the files exactly one time.

## A program that asks for a name

A program can ask for a name while it runs: `println(Page)` prints the name of a struct, and `nameof(f)` gives that of a function. The command `giulia test` finds a test by the start `test_` of its word.
In these places the word of the default namespace counts, without the prefix. So a new word can change what such a program prints, and the tests that read it run again.

## What is different from Julia

| | Julia | Giulia |
| --- | --- | --- |
| Where a namespace is written | `module Tokens … end` around the code | in the store, beside the code |
| `using` | sees each word that the other module exports later | sees the words of one version |
| A function | has the name of the place where it was defined | has a word in each namespace that wants it, and one of them is the default |
| A file | is a part of a module | is a group, and has nothing to do with a namespace |
| Two versions of a function | only the newest one exists | each one stays as long as a program needs it |
