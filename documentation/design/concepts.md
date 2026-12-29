# The concepts

> **Kind:** design · **For:** user, developer · **Status:** current · **Stands on:** [product-vision.md](../requirement/product-vision.md), [accepted-requirements.md](../requirement/accepted-requirements.md)

This document says what a program, an edit, a check, a test and a run are in Giulia. Read it first. It names no file and no function. The
documents of the parts say how each concept is built, and the last section is [the glossary](#the-words): it lists the words with the document of each one.

## A program is a set of things in a database

A program of Giulia is not a set of text files. It is a set of **things** in a **store**. A thing is a struct, a field, a function, a method, a
constant or a group. Each thing has a number that never changes, and up to eight parts: a name, a place, a content, a small number, and the `requires`, the
`provides`, the `declares` and the `keeps` of a method. The line of a function can have a `keeps` too.

```
 what an agent sees                            what the store has

 function wrap(position::Int)                  thing ~k3f9a2m7qd, a method
     if position < LIMIT                         content:  function ~k3f9a2m7qd(position::Int)
         return position                                       if position < ~m4t8x2c6wz
     end                                                       …
     return 0                                    place:    the group motion.gl, the key "g"
 end                                           thing ~p8w4c6t1xz, the function of the method
                                                 name:     wrap
                                               thing ~m4t8x2c6wz, a constant
                                                 name:     LIMIT
```

A name is stored one time. The content of each thing that uses `wrap` holds the number of `wrap`, and not its name. Three things follow:

- A new name changes one part of one thing. It compiles nothing. Only a test that finds a field by its name can need a new run after it.
- A use never means another thing because someone added a thing with the same name.
- A question such as "where is this used?" reads the numbers, and finds no comment and no part of a longer word.

An agent still reads and writes text. The system prints the things as a text with names, and it reads the names of a text one time, when the
text comes in. A text is one view of the things.

## A program is a version, and a branch points to one

Each edit makes a new **program**: a version of the whole set of things. A program has a number, and it never changes. The store keeps only
what a program changes against the program before it, so a new program costs the size of its edit.

A **branch** is a name that points to a program. An edit moves its branch to the new program. An agent works in a branch of its own, and a
**merge** brings its edits into another branch. The merge compares each part of each thing, so two agents that change two parts of one thing
make no conflict.

```
 main      ●──────●───────────────●   program 9: the merge
            \    program 4       /
 agent-a     ●────────●─────────●     programs 5, 6 and 8
```

An edit names the program in which the agent read the text. When the branch has a newer program, the system makes the edit in the older one
and merges it into the newer one. A name then keeps the meaning that it had where the agent read it.

## An edit costs what it reaches

After an edit, the system checks, compiles and tests only what the edit can reach. Three mechanisms give this:

| Mechanism | What it does |
| --- | --- |
| questions and records | The compiler is a set of questions, such as "which type does this function give?". Each answer has a record of what it read. After an edit, the compiler answers again only the questions whose record names something that changed, and it stops where a new answer is equal to the old one. |
| keys | The machine code of a function has a key: the hash of the text from which it is made. Two programs that give a function the same text share its machine code, and no function compiles two times. |
| marks | A function writes a mark when it starts. So the system knows which functions ran for a test. The result of the test holds in each program in which these functions have the same machine code. |

The rule above all others: **a kept answer is equal to a new one.** A kept type, a kept piece of machine code and a kept result of a test are
what a new computation gives now.

## The machine code has no address

A function calls another function through the **program table**: a list with one entry for each **slot**. The slot of a function has the same
number in each program of a store. So the machine code of a function holds no address, and the same bytes run in each process and in each
program. A process takes an edit when it gets new entries for its table.

The machine code of all programs of a store lies in one **code file**. Each process maps this file, so many processes share one copy of the
code in memory.

## A test, a run, an instance and an executable

Machine code runs in a small process in C, in four ways:

| Way | What it is | What it keeps |
| --- | --- | --- |
| a test | a function `test_…()` that gives `true` or `false`. Each test runs in a copy of a process, so a test that crashes ends alone. | nothing |
| a program that runs | a loop: one function gives the first state, and another one gives each next state. It takes each edit of its branch between two steps. | its state |
| an instance | a process that keeps the variables of an agent between requests, as a REPL does. A request that fails changes nothing, unless the instance has no backup. | its variables |
| an executable | one file that runs a function of a program on a machine without Giulia | nothing |

Each run has the same limits on each machine: a stack of one size, a limit of processor time, and one region of memory. So the result of a test
depends only on the code.

## The language is a part of Julia

A program of Giulia is also a program of stock Julia, and it gives the same result there. The compiler accepts a part of Julia, and it rejects
each other text with a message. The part grows with the plans. Today it has structs, texts, arrays, eight types of whole numbers, loops and calls of C.

The compiler is a program in this language. It compiles itself, and an agent changes it with the same commands as each other program.

## The server and the store

A **server** opens one store and answers the commands of many agents at the same time. Each store has a command of its own, the file `giulia` in
its folder. The store keeps no history of who changed what: git has the history. A program goes into git as text files with the numbers of its
things, and it comes back from them as the same things.

The server is a program of the language, and it needs no Julia. The project also has a second server in Julia, which serves only the tests and the
comparisons.

## The words

This is the glossary of Giulia. The words stand by their subject: the program, the compiler, the language, the checks of a run, the machine code, the runs, the server, and the work on Giulia.

| Word | What it means | Document |
| --- | --- | --- |
| thing | a struct, a field, a function, a method, a constant or a group, with a number that never changes | [program.md](../package/compiler/program.md) |
| long number | the number of a thing in the store, such as `~k3f9a2m7qd` | [program.md](../package/compiler/program.md) |
| small number | a number that an agent can write behind a name when the name alone is not enough, such as `wrap₄₁₂` | [program.md](../package/compiler/program.md) |
| part | the name, the place, the content or the small number of a thing. Each part has versions of its own. | [program.md](../package/compiler/program.md) |
| content | the text of a definition, with the long numbers of things in the place of their names | [program.md](../package/compiler/program.md) |
| group | a list of things with a name such as `motion.gl`. It is what a file is in git. | [program.md](../package/compiler/program.md) |
| place | a group, and a key that gives the order in it | [program.md](../package/compiler/program.md) |
| binder | the part of the compiler that finds the thing that each name of a text means | [program.md](../package/compiler/program.md) |
| program | one version of the whole set of things, with a number | [store.md](../package/server/store.md) |
| branch | a name that points to a program | [store.md](../package/server/store.md) |
| edit | a request that makes a new program and moves a branch to it | [command-reference.md](../guide/command-reference.md) |
| merge | brings the edits of one program into another one, part by part | [program.md](../package/compiler/program.md#a-merge-and-an-edit-of-an-older-program) |
| conflict | a part of a thing that two branches changed in two ways. A merge then changes nothing, and an agent decides which text holds. | [program.md](../package/compiler/program.md#a-merge-and-an-edit-of-an-older-program) |
| origin | the program of another branch from which a merge of single definitions brought a definition, so that the next merge starts there | [program.md](../package/compiler/program.md#a-merge-of-single-definitions) |
| store | the folder with the database, the code file and the command of one project | [store.md](../package/server/store.md) |
| question, answer | what the compiler computes about a program, and its result | [questions.md](../package/compiler/questions.md) |
| record | what an answer read, with the answers that it got | [questions.md](../package/compiler/questions.md) |
| check | the answers of one compiler about one program | [questions.md](../package/compiler/questions.md) |
| blocked | a definition that has no error of its own, but needs one with an error, so it can not run | [language.md](../package/compiler/language.md) |
| warning | a message of the compiler about a function that blocks nothing: a call with values of open types that can fit two methods without a winner, where the run stops | [language.md](../package/compiler/language.md#the-types) |
| open type, exact type | an open type is `Any`, an abstract type or a union: its values can have more than one type. Each other type is exact. | [language.md](../package/compiler/language.md#the-types) |
| box | the value of its own that a number gets in a place of an open type | [machine-code.md](../package/compiler/machine-code.md#what-belongs-to-the-code) |
| open use | a use of a field, as in `item.size`, when the compiler does not know the struct of the object. The run finds the field by its name. | [language.md](../package/compiler/language.md#a-field-of-a-value-of-an-open-type) |
| selection | the method that a call with values of open types calls, which the run process selects for the types of the values. A `hasmethod` with `typeof` of such a value makes a selection too, also when no method fits, and so does an `invoke` with `typeof` of such a value. The record of a test names each selection, so a new method runs again only the tests whose selection it changes. | [runtime.md](../package/runtime/runtime.md#the-table-of-selections) |
| default constructor, inner method | the method of a struct with the types of its fields, which the compiler makes, as in Julia. An inner method is a method of the struct that calls `new`, and a struct with one has no default constructor. The text of the struct holds its inner methods. | [language.md](../package/compiler/language.md#what-a-program-holds) |
| closure | a function in the text of a method, such as `x -> x + step`. It is a value, and it can use the variables of the method. | [language.md](../package/compiler/language.md#closures-and-functions-as-values) |
| type parameter | a name that stands for a type in a definition, such as `T` in `struct Box{T}`. Each use of the definition gives it a type. | [language.md](../package/compiler/language.md#type-parameters) |
| exact code, general code | the two kinds of code of a method with type parameters. An exact code holds for one list of types. The general code holds for each list, and a call that selects its method in the run uses it. | [machine-code.md](../package/compiler/machine-code.md#the-exact-codes-and-the-general-code-of-a-method) |
| computed constant | a constant whose value the program computes at the first use. The value never changes. | [language.md](../package/compiler/language.md#constants) |
| scoped value | a constant whose value is another one for the time of one call. It is the only state of a program beside its arguments. | [language.md](../package/compiler/language.md#scoped-values) |
| task | a function that runs beside the others of its program. All tasks share one thread: one runs until it waits or ends, and then the next one runs. | [language.md](../package/compiler/language.md#tasks), [tasks.md](../package/runtime/tasks.md) |
| condition | an expression that must be true, and that a run checks: the `requires` and the `provides` of a method, and the `maintains` of a struct | [language.md](../package/compiler/language.md#what-a-program-holds) |
| fact | what the compiler knows about a method, such as that it only reads its arguments, or that each run of it ends. The value is `yes`, `no` or `unknown`. | [server.md](../package/server/server.md#the-facts-of-a-method) |
| declaration | a `declares` of a method: the author promises a fact, and a run checks the promise. `declares(outside_effect)` of a test says that the test has an effect outside of the program. | [command-reference.md](../guide/command-reference.md#the-safety-level) |
| restriction | a fact that a `keeps` demands. A method for which the compiler can not show it is an error. | [language.md](../package/compiler/language.md#the-set-of-a-function) |
| safety level | 0, 1 or 2: which conditions and declarations a run checks. Without another word, it is 2. | [command-reference.md](../guide/command-reference.md#the-safety-level) |
| slot | the number of a function, of a C function or of a type in the program table. It is the same in each program of a store. | [machine-code.md](../package/compiler/machine-code.md) |
| program table | the list through which each call goes, with one entry for each slot | [machine-code.md](../package/compiler/machine-code.md) |
| key | the hash of the text from which a piece of machine code is made | [machine-code.md](../package/compiler/machine-code.md) |
| block | the machine code of one function, with its constants, as bytes without an address | [machine-code.md](../package/compiler/machine-code.md) |
| code file | the file of a store that holds the blocks | [store.md](../package/server/store.md) |
| mark | a byte that a function writes when it starts, so the system knows what ran | [machine-code.md](../package/compiler/machine-code.md) |
| machine | what the code of a program needs from its process: memory, and a way to end the run | [machine-code.md](../package/compiler/machine-code.md#the-machine) |
| run process | the process in C that runs machine code | [runtime.md](../package/runtime/runtime.md) |
| outcome | how a test ended: `passed`, `failed`, `stopped`, `stack_full`, `time_over` or `crashed` | [runtime.md](../package/runtime/runtime.md#the-run-of-a-test) |
| region | the memory of one run | [memory.md](../package/runtime/memory.md) |
| search | the work that finds the values that a run can still reach, and frees the others | [memory.md](../package/runtime/memory.md) |
| traced code | machine code that tells the process each call and each write, for the report of a fault | [fault-report.md](../package/runtime/fault-report.md) |
| instance | a run process that keeps the variables of an agent | [instance.md](../package/runtime/instance.md) |
| backup | the copy of an instance that takes its place when a request fails | [instance.md](../package/runtime/instance.md) |
| executable | a file that runs a function of a program without Giulia | [executable.md](../package/runtime/executable.md) |
| server | the process that opens a store and answers the commands | [server.md](../package/server/server.md), [julia-package.md](../package/julia/julia-package.md) |
| holder | a process of the server in the language that keeps the newest program of a branch in memory | [server.md](../package/server/server.md#a-holder) |
| keeper | a process of the server in the language that holds the store open | [server.md](../package/server/server.md#the-keeper) |
| seed | the machine code of a server in three files, from which a clone starts without Julia | [seed.md](../package/server/seed.md) |
| clone | a copy of the git repository of Giulia on a machine, from which a person starts a server | [setup-guide.md](../guide/setup-guide.md) |
| first start, round | the first start of a server on a new store, which compiles the server from the source of the clone. It does this in two or three rounds. | [seed.md](../package/server/seed.md#the-first-start-of-a-clone) |
| library | the program in the folder `library/` with functions of Julia that the language itself does not have. A library of C is another thing: a file such as `libc.so.6`, which a `ccall` names. | [library.md](../package/library/library.md) |
| stock Julia | Julia as its project gives it, which the tests compare each result with | [language.md](../package/compiler/language.md) |
| probe | a small script that measures a claim of a plan before the work on it | [code-quality-rules.md](../rule/code-quality-rules.md#measure-a-hard-decision) |
| random comparison | a test with random programs, edits or values, which compares each result with that of stock Julia or of a new computation | [testing-guide.md](../guide/testing-guide.md#the-random-comparisons) |
| land | the way of a branch into the branch `main` of the repository: GitHub tests the merge, and then `main` moves to it | [testing-guide.md](../guide/testing-guide.md#the-land-on-github) |
